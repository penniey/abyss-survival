class_name NetworkManager
extends Node

## Rock-solid, host-authoritative ENet co-op manager for 2-8 player Abyssal Vale sessions.
## Supports LAN, Tailscale/ZeroTier/Radmin VPN, port-forwarded hosting, and offline
## singleplayer authority mode. Autoload-safe and standalone-instantiable in headless tests.

const DEFAULT_PORT: int = 2456
const MAX_PLAYERS: int = 8
const PROTOCOL_VERSION: int = 1

const CH_CONTROL: int = 0
const CH_STATE: int = 1
const CH_ACTION: int = 2
const CH_CHAT: int = 3
const MAX_CHANNELS: int = 4

const STATE_SEND_INTERVAL_MS: int = 50 # 20 Hz unreliable_ordered player state
const MAX_STATE_PACKETS_PER_SEC: int = 60
const MAX_ACTION_RPCS_PER_SEC: int = 25
const MAX_CHAT_PER_SEC: int = 6
const HANDSHAKE_TIMEOUT_S: float = 10.0
const KICK_DELAY_S: float = 0.25

const MAX_PASSWORD_LEN: int = 64
const MAX_IP_LEN: int = 253
const MAX_NAME_LEN: int = 32
const MAX_CHAT_LEN: int = 240
const MAX_ACTION_LEN: int = 48
const MAX_PAYLOAD_STRING_LEN: int = 256
const MAX_PAYLOAD_DEPTH: int = 4
const MAX_STATE_KEYS: int = 24
const MAX_ACTION_KEYS: int = 32
const MAX_CONTAINER_ITEMS: int = 64
const MAX_BYTES_VALUE: int = 2048
const MAX_STATE_BYTES: int = 2048
const MAX_ACTION_BYTES: int = 8192
const MAX_COORD_ABS: float = 5000.0
const MAX_SPEED_MAG: float = 250.0
const MAX_STAT_VALUE: float = 100000.0

## Documented co-op action names routed via send_action(). Any valid lowercase snake_case
## action (1..48 chars matching [a-z0-9_]) is accepted so Wave 2/3 systems integrate cleanly.
const KNOWN_ACTIONS: Array[String] = [
	"tree_chop",
	"ore_hit",
	"build_place",
	"build_remove",
	"chest_update",
	"monster_hit",
	"ping",
	"boss_summon",
]

signal session_started(is_host: bool)
signal session_ended(reason: String)
signal peer_joined(peer_id: int, info: Dictionary)
signal peer_left(peer_id: int)
signal connection_failed(reason: String)
signal player_state_received(peer_id: int, state: Dictionary)
signal action_received(sender_id: int, action: String, payload: Dictionary)
signal chat_received(sender_id: int, name: String, text: String)

var last_error: String = ""
var dropped_packets: int = 0

var _is_online: bool = false
var _is_host: bool = false
var _connecting: bool = false
var _session_active: bool = false
var _my_peer_id: int = 1
var _max_players: int = MAX_PLAYERS
var _server_password: String = ""
var _client_password: String = ""
var _local_info: Dictionary = {}

var _enet_peer: ENetMultiplayerPeer = null
var _peers: Dictionary = {} # peer_id: int -> sanitized info Dictionary
var _pending_peers: Dictionary = {} # peer_id: int -> age_s: float
var _kick_queue: Dictionary = {} # peer_id: int -> remaining_s: float
var _rate_state: Dictionary = {} # peer_id: int -> {"tokens": float, "last_ms": int}
var _rate_action: Dictionary = {}
var _rate_chat: Dictionary = {}
var _last_state_send_ms: int = 0
var _mp_signals_bound: MultiplayerAPI = null


func _ready() -> void:
	set_process(true)
	_bind_multiplayer_signals()


func _exit_tree() -> void:
	if _session_active or _connecting or _enet_peer != null:
		leave_game("Exited scene tree")
	_unbind_multiplayer_signals()


func _process(delta: float) -> void:
	if not _is_host or not _is_online:
		return

	# Expire peers that connected via ENet but never completed _rpc_hello.
	if not _pending_peers.is_empty():
		var expired: Array[int] = []
		for pid_var in _pending_peers.keys():
			var pid: int = int(pid_var)
			var age: float = float(_pending_peers[pid]) + maxf(0.0, delta)
			_pending_peers[pid] = age
			if age >= HANDSHAKE_TIMEOUT_S:
				expired.append(pid)
		for pid in expired:
			_pending_peers.erase(pid)
			if _has_active_enet():
				_safe_reject_and_kick(pid, "Handshake timed out")

	# Drain delayed kicks so _rpc_reject packets flush cleanly over ENet.
	if not _kick_queue.is_empty():
		var to_disconnect: Array[int] = []
		for pid_var in _kick_queue.keys():
			var pid: int = int(pid_var)
			var rem: float = float(_kick_queue[pid]) - maxf(0.0, delta)
			_kick_queue[pid] = rem
			if rem <= 0.0:
				to_disconnect.append(pid)
		for pid in to_disconnect:
			_kick_queue.erase(pid)
			_disconnect_enet_peer(pid)


# ---------------------------------------------------------------------------
# Public session lifecycle API
# ---------------------------------------------------------------------------

func start_singleplayer(player_info: Dictionary = {}) -> Error:
	_reset_state_internal(false)
	last_error = ""

	if is_inside_tree():
		_bind_multiplayer_signals()
		if _is_multiplayer_valid():
			multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

	_is_online = false
	_is_host = true
	_connecting = false
	_session_active = true
	_my_peer_id = 1
	_max_players = 1
	_local_info = sanitize_player_info(player_info, 1)
	_peers[1] = _local_info.duplicate(true)

	session_started.emit(true)
	peer_joined.emit(1, _local_info.duplicate(true))
	return OK


func host_game(
	port: int = DEFAULT_PORT,
	max_players: int = MAX_PLAYERS,
	password: String = "",
	player_info: Dictionary = {}
) -> Error:
	if port < 1 or port > 65535:
		return _fail_start("Invalid port: %d" % port, ERR_INVALID_PARAMETER)
	if password.length() > MAX_PASSWORD_LEN:
		return _fail_start("Password exceeds %d characters" % MAX_PASSWORD_LEN, ERR_INVALID_PARAMETER)
	if not is_inside_tree() or not _is_multiplayer_valid():
		return _fail_start("NetworkManager must be inside SceneTree to host", ERR_UNCONFIGURED)

	_reset_state_internal(false)
	last_error = ""

	var clamped_max: int = clampi(max_players, 1, MAX_PLAYERS)
	var enet_clients: int = maxi(1, clamped_max - 1)
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, enet_clients, MAX_CHANNELS)
	if err != OK:
		return _fail_start("Failed to bind server on port %d (err %d)" % [port, err], err)

	_enet_peer = peer
	_bind_multiplayer_signals()
	multiplayer.multiplayer_peer = peer

	_is_online = true
	_is_host = true
	_connecting = false
	_session_active = true
	_my_peer_id = 1
	_max_players = clamped_max
	_server_password = password
	_local_info = sanitize_player_info(player_info, 1)
	_peers[1] = _local_info.duplicate(true)

	session_started.emit(true)
	peer_joined.emit(1, _local_info.duplicate(true))
	return OK


func join_game(
	ip: String,
	port: int = DEFAULT_PORT,
	password: String = "",
	player_info: Dictionary = {}
) -> Error:
	var clean_ip: String = ip.strip_edges()
	if not _is_valid_host_address(clean_ip):
		return _fail_start("Invalid host address", ERR_INVALID_PARAMETER)
	if port < 1 or port > 65535:
		return _fail_start("Invalid port: %d" % port, ERR_INVALID_PARAMETER)
	if password.length() > MAX_PASSWORD_LEN:
		return _fail_start("Password exceeds %d characters" % MAX_PASSWORD_LEN, ERR_INVALID_PARAMETER)
	if not is_inside_tree() or not _is_multiplayer_valid():
		return _fail_start("NetworkManager must be inside SceneTree to join", ERR_UNCONFIGURED)

	_reset_state_internal(false)
	last_error = ""

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(clean_ip, port, MAX_CHANNELS)
	if err != OK:
		return _fail_start("Failed to connect to %s:%d (err %d)" % [clean_ip, port, err], err)

	_enet_peer = peer
	_bind_multiplayer_signals()
	multiplayer.multiplayer_peer = peer

	_is_online = false
	_is_host = false
	_connecting = true
	_session_active = false
	_my_peer_id = 0
	_client_password = password
	_local_info = sanitize_player_info(player_info, 0)
	return OK


func leave_game(reason: String = "Disconnected") -> void:
	var was_active: bool = _session_active or _connecting
	var safe_reason: String = _sanitize_short_text(reason, 128, "Disconnected")
	_reset_state_internal(true)
	if was_active:
		session_ended.emit(safe_reason)


# ---------------------------------------------------------------------------
# Outbound gameplay traffic
# ---------------------------------------------------------------------------

## Sends local player transform/animation state at 20 Hz over unreliable_ordered channel.
## Always validates bounds and finite floats even in singleplayer.
func send_player_state(state: Dictionary) -> Error:
	var clean_state: Dictionary = validate_player_state(state)
	if clean_state.is_empty():
		dropped_packets += 1
		return ERR_INVALID_DATA

	if not _is_online:
		return OK

	var now_ms: int = Time.get_ticks_msec()
	if _last_state_send_ms > 0 and (now_ms - _last_state_send_ms) < STATE_SEND_INTERVAL_MS:
		return OK

	if not _has_active_enet() or not _is_multiplayer_valid():
		return ERR_UNAVAILABLE

	_last_state_send_ms = now_ms
	if _is_host:
		for pid in _get_remote_authenticated_peers():
			_rpc_player_state_relay.rpc_id(pid, 1, clean_state)
	else:
		_rpc_player_state.rpc_id(1, clean_state)
	return OK


## Routes a reliable gameplay action through the host and broadcasts to all authenticated peers.
## On the host, emits action_received(1, ...) once directly and sends to remote peers.
## From a client, sends to host; host validates, emits locally, and relays to all remote peers
## (including sender so callers see host-approved ordering; callers predicting locally can check sender_id).
func send_action(action: String, payload: Dictionary) -> Error:
	if not validate_action(action, payload):
		dropped_packets += 1
		return ERR_INVALID_DATA

	var safe_payload: Dictionary = payload.duplicate(true)
	if not _is_online:
		if not _session_active:
			return ERR_UNAVAILABLE
		action_received.emit(_my_peer_id, action, safe_payload)
		return OK

	if not _has_active_enet() or not _is_multiplayer_valid():
		return ERR_UNAVAILABLE

	if _is_host:
		action_received.emit(1, action, safe_payload.duplicate(true))
		for pid in _get_remote_authenticated_peers():
			_rpc_action_broadcast.rpc_id(pid, 1, action, safe_payload)
	else:
		_rpc_action_to_host.rpc_id(1, action, safe_payload)
	return OK


func send_chat(text: String) -> Error:
	var clean_text: String = sanitize_chat_text(text)
	if clean_text.is_empty():
		return ERR_INVALID_DATA

	if not _is_online:
		if not _session_active:
			return ERR_UNAVAILABLE
		var local_name: String = str(_local_info.get("name", "Player 1"))
		chat_received.emit(_my_peer_id, local_name, clean_text)
		return OK

	if not _has_active_enet() or not _is_multiplayer_valid():
		return ERR_UNAVAILABLE

	if _is_host:
		var host_name: String = _get_peer_display_name(1)
		chat_received.emit(1, host_name, clean_text)
		for pid in _get_remote_authenticated_peers():
			_rpc_chat_broadcast.rpc_id(pid, 1, host_name, clean_text)
	else:
		_rpc_chat_to_host.rpc_id(1, clean_text)
	return OK


# ---------------------------------------------------------------------------
# Query helpers
# ---------------------------------------------------------------------------

func is_host() -> bool:
	return _is_host


func is_online() -> bool:
	return _is_online


func is_connecting() -> bool:
	return _connecting


func get_my_peer_id() -> int:
	return _my_peer_id


func get_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for pid_var in _peers.keys():
		ids.append(int(pid_var))
	ids.sort()
	return ids


func get_peer_info(peer_id: int) -> Dictionary:
	if not _peers.has(peer_id):
		return {}
	var info: Variant = _peers[peer_id]
	if info is Dictionary:
		return (info as Dictionary).duplicate(true)
	return {}


func get_peer_count() -> int:
	return _peers.size()


func get_max_players() -> int:
	return _max_players


func check_rate_limit(kind: String, peer_id: int, now_ms: int = -1) -> bool:
	var ts: int = now_ms if now_ms >= 0 else Time.get_ticks_msec()
	match kind:
		"state":
			return _consume_token(_rate_state, peer_id, MAX_STATE_PACKETS_PER_SEC, ts)
		"action":
			return _consume_token(_rate_action, peer_id, MAX_ACTION_RPCS_PER_SEC, ts)
		"chat":
			return _consume_token(_rate_chat, peer_id, MAX_CHAT_PER_SEC, ts)
		_:
			return false


# ---------------------------------------------------------------------------
# RPC endpoints (strictly validated; never crash host or emit push_error)
# ---------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_hello(protocol_version: int, password: String, client_info: Dictionary) -> void:
	if not _is_host or not _is_online or not _is_multiplayer_valid():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or _kick_queue.has(sender_id):
		return
	if _peers.has(sender_id):
		dropped_packets += 1
		return
	if protocol_version != PROTOCOL_VERSION:
		_safe_reject_and_kick(
			sender_id,
			"Protocol mismatch (server v%d, client v%d)" % [PROTOCOL_VERSION, protocol_version]
		)
		return
	if _peers.size() >= _max_players:
		_safe_reject_and_kick(sender_id, "Server is full (%d/%d)" % [_peers.size(), _max_players])
		return
	if password.length() > MAX_PASSWORD_LEN:
		_safe_reject_and_kick(sender_id, "Invalid password")
		return
	if not _server_password.is_empty() and not _constant_time_eq(password, _server_password):
		_safe_reject_and_kick(sender_id, "Invalid password")
		return
	if typeof(client_info) != TYPE_DICTIONARY or client_info.size() > 16:
		_safe_reject_and_kick(sender_id, "Invalid player profile")
		return

	var clean_info: Dictionary = sanitize_player_info(client_info, sender_id)
	_pending_peers.erase(sender_id)
	_peers[sender_id] = clean_info

	# Send full roster to joining peer, notify existing peers of newcomer.
	var roster: Dictionary = {}
	for pid_var in _peers.keys():
		var pid: int = int(pid_var)
		roster[pid] = (_peers[pid] as Dictionary).duplicate(true)
	_rpc_welcome.rpc_id(sender_id, sender_id, roster)

	for other_id in _get_remote_authenticated_peers():
		if other_id != sender_id:
			_rpc_peer_joined.rpc_id(other_id, sender_id, clean_info.duplicate(true))

	peer_joined.emit(sender_id, clean_info.duplicate(true))


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_welcome(assigned_id: int, peer_map: Dictionary) -> void:
	if _is_host or not _is_multiplayer_valid():
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	if assigned_id <= 1 or assigned_id != multiplayer.get_unique_id():
		dropped_packets += 1
		return
	if typeof(peer_map) != TYPE_DICTIONARY or peer_map.size() < 1 or peer_map.size() > MAX_PLAYERS + 1:
		dropped_packets += 1
		_fail_disconnect("Malformed welcome packet")
		return

	var clean_map: Dictionary = {}
	for pid_var in peer_map.keys():
		if typeof(pid_var) != TYPE_INT:
			continue
		var pid: int = int(pid_var)
		if pid < 1:
			continue
		var raw_info: Variant = peer_map[pid_var]
		if typeof(raw_info) != TYPE_DICTIONARY:
			continue
		clean_map[pid] = sanitize_player_info(raw_info as Dictionary, pid)

	if not clean_map.has(assigned_id):
		clean_map[assigned_id] = sanitize_player_info(_local_info, assigned_id)

	_my_peer_id = assigned_id
	_is_online = true
	_connecting = false
	_session_active = true
	_client_password = ""
	_peers = clean_map

	session_started.emit(false)
	var ids: Array[int] = get_peer_ids()
	for pid in ids:
		peer_joined.emit(pid, (_peers[pid] as Dictionary).duplicate(true))


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_reject(reason: String) -> void:
	if _is_host or not _is_multiplayer_valid():
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	var safe_reason: String = _sanitize_short_text(reason, 128, "Connection rejected")
	_fail_disconnect(safe_reason)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_peer_joined(peer_id: int, info: Dictionary) -> void:
	if _is_host or not _is_online or not _is_multiplayer_valid():
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	if peer_id < 1 or typeof(info) != TYPE_DICTIONARY:
		dropped_packets += 1
		return
	if not _peers.has(peer_id) and _peers.size() >= MAX_PLAYERS + 1:
		dropped_packets += 1
		return

	var clean_info: Dictionary = sanitize_player_info(info, peer_id)
	_peers[peer_id] = clean_info
	peer_joined.emit(peer_id, clean_info.duplicate(true))


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_peer_left(peer_id: int) -> void:
	if _is_host or not _is_online or not _is_multiplayer_valid():
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	if peer_id < 1:
		return
	_erase_peer_tracking(peer_id)
	if _peers.has(peer_id):
		_peers.erase(peer_id)
		peer_left.emit(peer_id)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _rpc_player_state(state: Dictionary) -> void:
	if not _is_host or not _is_online or not _is_multiplayer_valid():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not _peers.has(sender_id) or sender_id <= 1 or _kick_queue.has(sender_id):
		dropped_packets += 1
		return
	if not _consume_token(_rate_state, sender_id, MAX_STATE_PACKETS_PER_SEC, Time.get_ticks_msec()):
		dropped_packets += 1
		return
	var clean_state: Dictionary = validate_player_state(state)
	if clean_state.is_empty():
		dropped_packets += 1
		return

	player_state_received.emit(sender_id, clean_state.duplicate(true))
	for other_id in _get_remote_authenticated_peers():
		if other_id != sender_id:
			_rpc_player_state_relay.rpc_id(other_id, sender_id, clean_state)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _rpc_player_state_relay(peer_id: int, state: Dictionary) -> void:
	if _is_host or not _is_online or not _is_multiplayer_valid():
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	if peer_id < 1 or peer_id == _my_peer_id or not _peers.has(peer_id):
		dropped_packets += 1
		return
	var clean_state: Dictionary = validate_player_state(state)
	if clean_state.is_empty():
		dropped_packets += 1
		return
	player_state_received.emit(peer_id, clean_state)


@rpc("any_peer", "call_remote", "reliable", 2)
func _rpc_action_to_host(action: String, payload: Dictionary) -> void:
	if not _is_host or not _is_online or not _is_multiplayer_valid():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not _peers.has(sender_id) or sender_id <= 1 or _kick_queue.has(sender_id):
		dropped_packets += 1
		return
	if not _consume_token(_rate_action, sender_id, MAX_ACTION_RPCS_PER_SEC, Time.get_ticks_msec()):
		dropped_packets += 1
		return
	if not validate_action(action, payload):
		dropped_packets += 1
		return

	var safe_payload: Dictionary = payload.duplicate(true)
	action_received.emit(sender_id, action, safe_payload.duplicate(true))
	for other_id in _get_remote_authenticated_peers():
		_rpc_action_broadcast.rpc_id(other_id, sender_id, action, safe_payload)


@rpc("authority", "call_remote", "reliable", 2)
func _rpc_action_broadcast(sender_id: int, action: String, payload: Dictionary) -> void:
	if _is_host or not _is_online or not _is_multiplayer_valid():
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	if sender_id < 1 or not validate_action(action, payload):
		dropped_packets += 1
		return
	action_received.emit(sender_id, action, payload.duplicate(true))


@rpc("any_peer", "call_remote", "reliable", 3)
func _rpc_chat_to_host(text: String) -> void:
	if not _is_host or not _is_online or not _is_multiplayer_valid():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not _peers.has(sender_id) or sender_id <= 1 or _kick_queue.has(sender_id):
		dropped_packets += 1
		return
	if not _consume_token(_rate_chat, sender_id, MAX_CHAT_PER_SEC, Time.get_ticks_msec()):
		dropped_packets += 1
		return
	var clean_text: String = sanitize_chat_text(text)
	if clean_text.is_empty():
		dropped_packets += 1
		return

	var sender_name: String = _get_peer_display_name(sender_id)
	chat_received.emit(sender_id, sender_name, clean_text)
	for other_id in _get_remote_authenticated_peers():
		_rpc_chat_broadcast.rpc_id(other_id, sender_id, sender_name, clean_text)


@rpc("authority", "call_remote", "reliable", 3)
func _rpc_chat_broadcast(sender_id: int, sender_name: String, text: String) -> void:
	if _is_host or not _is_online or not _is_multiplayer_valid():
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	if sender_id < 1:
		dropped_packets += 1
		return
	var clean_text: String = sanitize_chat_text(text)
	if clean_text.is_empty():
		dropped_packets += 1
		return
	var clean_name: String = _sanitize_short_text(sender_name, MAX_NAME_LEN, "Player %d" % sender_id)
	chat_received.emit(sender_id, clean_name, clean_text)


# ---------------------------------------------------------------------------
# MultiplayerAPI signal handlers
# ---------------------------------------------------------------------------

func _on_mp_peer_connected(peer_id: int) -> void:
	if not _is_host or not _is_online:
		return
	if peer_id <= 1:
		return
	# Peer stays in pending until _rpc_hello verifies version, capacity, and password.
	_pending_peers[peer_id] = 0.0


func _on_mp_peer_disconnected(peer_id: int) -> void:
	_pending_peers.erase(peer_id)
	_kick_queue.erase(peer_id)
	_erase_peer_tracking(peer_id)

	if not _is_host:
		return
	if not _peers.has(peer_id):
		return

	_peers.erase(peer_id)
	for other_id in _get_remote_authenticated_peers():
		_rpc_peer_left.rpc_id(other_id, peer_id)
	peer_left.emit(peer_id)


func _on_mp_connected_to_server() -> void:
	if _is_host or not _connecting or not _is_multiplayer_valid():
		return
	_rpc_hello.rpc_id(1, PROTOCOL_VERSION, _client_password, _local_info.duplicate(true))


func _on_mp_connection_failed() -> void:
	if _is_host:
		return
	_fail_disconnect("Could not reach host")


func _on_mp_server_disconnected() -> void:
	if _is_host:
		return
	leave_game("Host disconnected")


# ---------------------------------------------------------------------------
# Validation & sanitization (public static so tests and replicator reuse them)
# ---------------------------------------------------------------------------

static func sanitize_player_info(raw: Dictionary, peer_id: int) -> Dictionary:
	var default_name: String = "Host" if peer_id == 1 else ("Player %d" % maxi(1, peer_id))
	var out: Dictionary = {"name": default_name}
	if typeof(raw) != TYPE_DICTIONARY:
		return out

	if raw.has("name") and typeof(raw["name"]) == TYPE_STRING:
		out["name"] = _sanitize_short_text(str(raw["name"]), MAX_NAME_LEN, default_name)

	if raw.has("dye_colors"):
		var dyes: Variant = raw["dye_colors"]
		if typeof(dyes) == TYPE_ARRAY and (dyes as Array).size() <= 8:
			var clean_dyes: Array = []
			for c in (dyes as Array):
				if typeof(c) == TYPE_COLOR and _is_color_finite(c as Color):
					clean_dyes.append(c)
				elif typeof(c) == TYPE_STRING and (c as String).length() <= 16:
					clean_dyes.append(c)
			out["dye_colors"] = clean_dyes

	if raw.has("tier") and (typeof(raw["tier"]) == TYPE_INT or typeof(raw["tier"]) == TYPE_FLOAT):
		var t: float = float(raw["tier"])
		if is_finite(t):
			out["tier"] = clampi(int(t), 0, 10)

	if raw.has("armor_set") and typeof(raw["armor_set"]) == TYPE_STRING:
		out["armor_set"] = _sanitize_short_text(str(raw["armor_set"]), 32, "")

	if raw.has("glider_tier") and typeof(raw["glider_tier"]) == TYPE_INT:
		out["glider_tier"] = clampi(int(raw["glider_tier"]), 0, 5)

	return out


static func sanitize_chat_text(raw: String) -> String:
	if typeof(raw) != TYPE_STRING:
		return ""
	var stripped: String = _strip_control_chars(raw).strip_edges()
	if stripped.length() > MAX_CHAT_LEN:
		stripped = stripped.substr(0, MAX_CHAT_LEN)
	return stripped


static func is_valid_action_name(action: String) -> bool:
	if typeof(action) != TYPE_STRING:
		return false
	var length: int = action.length()
	if length < 1 or length > MAX_ACTION_LEN:
		return false
	for i in length:
		var code: int = action.unicode_at(i)
		var is_lower: bool = code >= 97 and code <= 122
		var is_digit: bool = code >= 48 and code <= 57
		var is_underscore: bool = code == 95
		if not (is_lower or is_digit or is_underscore):
			return false
	return true


static func validate_action(action: String, payload: Dictionary) -> bool:
	if not is_valid_action_name(action):
		return false
	if typeof(payload) != TYPE_DICTIONARY:
		return false
	if payload.size() > MAX_ACTION_KEYS:
		return false
	if not validate_variant_safe(payload, 0):
		return false
	var encoded_size: int = var_to_bytes(payload).size()
	return encoded_size <= MAX_ACTION_BYTES


## Validates and copies a player state dictionary. Returns an empty Dictionary on invalid input.
static func validate_player_state(state: Dictionary) -> Dictionary:
	if typeof(state) != TYPE_DICTIONARY:
		return {}
	if state.is_empty() or state.size() > MAX_STATE_KEYS:
		return {}
	if not validate_variant_safe(state, 0):
		return {}

	var clean: Dictionary = {}
	for key_var in state.keys():
		if typeof(key_var) != TYPE_STRING:
			return {}
		var key: String = str(key_var)
		if key.is_empty() or key.length() > 32:
			return {}
		var val: Variant = state[key_var]

		match key:
			"pos", "position":
				if typeof(val) != TYPE_VECTOR3:
					return {}
				var v: Vector3 = val as Vector3
				if not _is_vec3_in_bounds(v, MAX_COORD_ABS):
					return {}
				clean[key] = v
			"vel", "velocity":
				if typeof(val) != TYPE_VECTOR3:
					return {}
				var vv: Vector3 = val as Vector3
				if not vv.is_finite() or vv.length() > MAX_SPEED_MAG:
					return {}
				clean[key] = vv
			"yaw", "pitch", "roll":
				if typeof(val) != TYPE_FLOAT and typeof(val) != TYPE_INT:
					return {}
				var ang: float = float(val)
				if not is_finite(ang) or absf(ang) > 1000.0:
					return {}
				clean[key] = ang
			"hp", "max_hp", "stamina", "max_stamina":
				if typeof(val) != TYPE_FLOAT and typeof(val) != TYPE_INT:
					return {}
				var stat: float = float(val)
				if not is_finite(stat) or stat < 0.0 or stat > MAX_STAT_VALUE:
					return {}
				clean[key] = stat
			"anim", "state", "weapon", "glider":
				if typeof(val) != TYPE_STRING:
					return {}
				var s: String = str(val)
				if s.length() > 48:
					return {}
				clean[key] = _strip_control_chars(s)
			_:
				clean[key] = val.duplicate(true) if (val is Dictionary or val is Array) else val

	if var_to_bytes(clean).size() > MAX_STATE_BYTES:
		return {}
	return clean


static func validate_variant_safe(value: Variant, depth: int = 0) -> bool:
	if depth > MAX_PAYLOAD_DEPTH:
		return false

	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT:
			return true
		TYPE_FLOAT:
			return is_finite(value as float)
		TYPE_STRING:
			return (value as String).length() <= MAX_PAYLOAD_STRING_LEN
		TYPE_STRING_NAME:
			return String(value).length() <= MAX_PAYLOAD_STRING_LEN
		TYPE_VECTOR2:
			return (value as Vector2).is_finite()
		TYPE_VECTOR2I:
			return true
		TYPE_VECTOR3:
			return (value as Vector3).is_finite()
		TYPE_VECTOR3I:
			return true
		TYPE_VECTOR4:
			return (value as Vector4).is_finite()
		TYPE_QUATERNION:
			return (value as Quaternion).is_finite()
		TYPE_COLOR:
			return _is_color_finite(value as Color)
		TYPE_BASIS:
			var b: Basis = value as Basis
			return b.x.is_finite() and b.y.is_finite() and b.z.is_finite()
		TYPE_TRANSFORM3D:
			var t: Transform3D = value as Transform3D
			return t.origin.is_finite() and t.basis.x.is_finite() and t.basis.y.is_finite() and t.basis.z.is_finite()
		TYPE_PACKED_BYTE_ARRAY:
			return (value as PackedByteArray).size() <= MAX_BYTES_VALUE
		TYPE_PACKED_INT32_ARRAY:
			return (value as PackedInt32Array).size() <= MAX_CONTAINER_ITEMS
		TYPE_PACKED_FLOAT32_ARRAY:
			var pf: PackedFloat32Array = value as PackedFloat32Array
			if pf.size() > MAX_CONTAINER_ITEMS:
				return false
			for f in pf:
				if not is_finite(f):
					return false
			return true
		TYPE_PACKED_VECTOR3_ARRAY:
			var pv: PackedVector3Array = value as PackedVector3Array
			if pv.size() > MAX_CONTAINER_ITEMS:
				return false
			for v in pv:
				if not v.is_finite():
					return false
			return true
		TYPE_ARRAY:
			var arr: Array = value as Array
			if arr.size() > MAX_CONTAINER_ITEMS:
				return false
			for item in arr:
				if not validate_variant_safe(item, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			var d: Dictionary = value as Dictionary
			if d.size() > MAX_CONTAINER_ITEMS:
				return false
			for k in d.keys():
				if typeof(k) != TYPE_STRING and typeof(k) != TYPE_INT:
					return false
				if typeof(k) == TYPE_STRING and (k as String).length() > MAX_PAYLOAD_STRING_LEN:
					return false
				if not validate_variant_safe(d[k], depth + 1):
					return false
			return true
		_:
			# Reject Object, Callable, Signal, RID, and any other unsafe types.
			return false


# ---------------------------------------------------------------------------
# Internal helpers
# ---------------------------------------------------------------------------

func _bind_multiplayer_signals() -> void:
	if not _is_multiplayer_valid():
		return
	var mp: MultiplayerAPI = multiplayer
	if _mp_signals_bound == mp:
		return
	_unbind_multiplayer_signals()

	if not mp.peer_connected.is_connected(_on_mp_peer_connected):
		mp.peer_connected.connect(_on_mp_peer_connected)
	if not mp.peer_disconnected.is_connected(_on_mp_peer_disconnected):
		mp.peer_disconnected.connect(_on_mp_peer_disconnected)
	if not mp.connected_to_server.is_connected(_on_mp_connected_to_server):
		mp.connected_to_server.connect(_on_mp_connected_to_server)
	if not mp.connection_failed.is_connected(_on_mp_connection_failed):
		mp.connection_failed.connect(_on_mp_connection_failed)
	if not mp.server_disconnected.is_connected(_on_mp_server_disconnected):
		mp.server_disconnected.connect(_on_mp_server_disconnected)
	_mp_signals_bound = mp


func _unbind_multiplayer_signals() -> void:
	if _mp_signals_bound == null or not is_instance_valid(_mp_signals_bound):
		_mp_signals_bound = null
		return
	var mp: MultiplayerAPI = _mp_signals_bound
	if mp.peer_connected.is_connected(_on_mp_peer_connected):
		mp.peer_connected.disconnect(_on_mp_peer_connected)
	if mp.peer_disconnected.is_connected(_on_mp_peer_disconnected):
		mp.peer_disconnected.disconnect(_on_mp_peer_disconnected)
	if mp.connected_to_server.is_connected(_on_mp_connected_to_server):
		mp.connected_to_server.disconnect(_on_mp_connected_to_server)
	if mp.connection_failed.is_connected(_on_mp_connection_failed):
		mp.connection_failed.disconnect(_on_mp_connection_failed)
	if mp.server_disconnected.is_connected(_on_mp_server_disconnected):
		mp.server_disconnected.disconnect(_on_mp_server_disconnected)
	_mp_signals_bound = null


func _is_multiplayer_valid() -> bool:
	return is_inside_tree() and multiplayer != null and is_instance_valid(multiplayer)


func _has_active_enet() -> bool:
	return (
		_enet_peer != null
		and is_instance_valid(_enet_peer)
		and _enet_peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED
	)


func _get_remote_authenticated_peers() -> Array[int]:
	var ids: Array[int] = []
	for pid_var in _peers.keys():
		var pid: int = int(pid_var)
		if pid > 1 and not _kick_queue.has(pid):
			ids.append(pid)
	return ids


func _get_peer_display_name(peer_id: int) -> String:
	if _peers.has(peer_id):
		var info: Variant = _peers[peer_id]
		if info is Dictionary and (info as Dictionary).has("name"):
			return str((info as Dictionary)["name"])
	return "Host" if peer_id == 1 else ("Player %d" % peer_id)


func _safe_reject_and_kick(peer_id: int, reason: String) -> void:
	if _kick_queue.has(peer_id):
		return
	var safe_reason: String = _sanitize_short_text(reason, 128, "Connection rejected")
	if _has_active_enet() and _is_multiplayer_valid():
		_rpc_reject.rpc_id(peer_id, safe_reason)
	_kick_queue[peer_id] = KICK_DELAY_S


func _disconnect_enet_peer(peer_id: int) -> void:
	if _enet_peer != null and is_instance_valid(_enet_peer):
		if _enet_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_enet_peer.disconnect_peer(peer_id)


func _fail_start(reason: String, err: Error) -> Error:
	last_error = reason
	connection_failed.emit(reason)
	return err


func _fail_disconnect(reason: String) -> void:
	last_error = reason
	_reset_state_internal(true)
	connection_failed.emit(reason)


func _reset_state_internal(reset_peer_to_offline: bool) -> void:
	if _enet_peer != null and is_instance_valid(_enet_peer):
		_enet_peer.close()
	_enet_peer = null

	if reset_peer_to_offline and _is_multiplayer_valid():
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

	_is_online = false
	_is_host = false
	_connecting = false
	_session_active = false
	_my_peer_id = 1
	_max_players = MAX_PLAYERS
	_server_password = ""
	_client_password = ""
	_local_info = {}
	_last_state_send_ms = 0
	_peers.clear()
	_pending_peers.clear()
	_kick_queue.clear()
	_rate_state.clear()
	_rate_action.clear()
	_rate_chat.clear()


func _erase_peer_tracking(peer_id: int) -> void:
	_rate_state.erase(peer_id)
	_rate_action.erase(peer_id)
	_rate_chat.erase(peer_id)


func _consume_token(buckets: Dictionary, peer_id: int, rate_per_sec: int, now_ms: int) -> bool:
	var cap: float = float(maxi(1, rate_per_sec))
	if not buckets.has(peer_id):
		buckets[peer_id] = {"tokens": cap - 1.0, "last_ms": now_ms}
		return true

	var entry: Dictionary = buckets[peer_id] as Dictionary
	var last_ms: int = int(entry.get("last_ms", now_ms))
	var elapsed_s: float = maxf(0.0, float(now_ms - last_ms) * 0.001)
	var tokens: float = minf(cap, float(entry.get("tokens", cap)) + elapsed_s * cap)
	entry["last_ms"] = now_ms
	if tokens < 1.0:
		entry["tokens"] = tokens
		return false
	entry["tokens"] = tokens - 1.0
	return true


static func _constant_time_eq(a: String, b: String) -> bool:
	var ab: PackedByteArray = a.to_utf8_buffer()
	var bb: PackedByteArray = b.to_utf8_buffer()
	if ab.size() != bb.size():
		return false
	var diff: int = 0
	for i in ab.size():
		diff |= (ab[i] ^ bb[i])
	return diff == 0


static func _is_valid_host_address(host: String) -> bool:
	if host.is_empty() or host.length() > MAX_IP_LEN:
		return false
	for i in host.length():
		var code: int = host.unicode_at(i)
		if code <= 32 or code >= 127:
			return false
	return true


static func _is_vec3_in_bounds(v: Vector3, max_abs: float) -> bool:
	return v.is_finite() and absf(v.x) <= max_abs and absf(v.y) <= max_abs and absf(v.z) <= max_abs


static func _is_color_finite(c: Color) -> bool:
	return is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a)


static func _strip_control_chars(raw: String) -> String:
	var out: String = ""
	for i in raw.length():
		var code: int = raw.unicode_at(i)
		if code >= 32 and code != 127:
			out += raw[i]
	return out


static func _sanitize_short_text(raw: String, max_len: int, fallback: String) -> String:
	var clean: String = _strip_control_chars(raw).strip_edges()
	if clean.is_empty():
		return fallback
	if clean.length() > max_len:
		return clean.substr(0, max_len)
	return clean
