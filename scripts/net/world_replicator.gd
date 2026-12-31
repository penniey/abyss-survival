class_name WorldReplicator
extends Node

## Host-authoritative interest-radius delta replicator and chunked late-join snapshot sender.
## Filters monster/projectile/drop updates within INTEREST_RADIUS_M (bosses within 450 m) and
## splits late-join world deltas into ENet-safe batches with full peer disconnect cleanup.

const _NetManagerScript := preload("res://scripts/net/network_manager.gd")

const INTEREST_RADIUS_M: float = 220.0
const BOSS_INTEREST_RADIUS_M: float = 450.0
const DEFAULT_CHUNK_SIZE: int = 32
const MAX_CHUNK_BYTES: int = 12288
const MAX_DELTA_BYTES: int = 4096
const MAX_SNAPSHOT_CHUNKS: int = 512
const MAX_PENDING_SNAPSHOTS: int = 2
const MAX_CHUNKS_PER_TICK: int = 8
const SNAPSHOT_TIMEOUT_S: float = 30.0
const MAX_COORD_ABS: float = 5000.0

const SNAPSHOT_ARRAY_CATEGORIES: Array[String] = [
	"harvested_ids",
	"build_pieces",
	"defeated_bosses",
	"chest_summaries",
]

signal entity_delta_received(category: String, entity_id: String, origin: Vector3, state: Dictionary)
signal snapshot_started(snapshot_id: int, total_chunks: int, world_time: float)
signal snapshot_chunk_received(snapshot_id: int, category: String, chunk_index: int, total_chunks: int, items: Array)
signal snapshot_completed(snapshot_id: int, snapshot: Dictionary)
signal peer_position_updated(peer_id: int, pos: Vector3)

var dropped_packets: int = 0

var _net: _NetManagerScript = null
var _peer_positions: Dictionary = {} # peer_id: int -> Vector3
var _outbound_queue: Array[Dictionary] = [] # queued chunk/end jobs for paced late-join send
var _incoming_snapshots: Dictionary = {} # snapshot_id: int -> reassembly state dict
var _next_snapshot_id: int = 1


func _ready() -> void:
	set_process(true)
	if _net == null and is_inside_tree():
		var candidate: Node = get_node_or_null("/root/NetManager")
		if candidate != null and is_instance_of(candidate, _NetManagerScript):
			bind_network_manager(candidate as _NetManagerScript)


func _exit_tree() -> void:
	clear_all_peers()
	_unbind_network_manager()


func _process(delta: float) -> void:
	_drain_outbound_queue()
	_expire_stale_snapshots(maxf(0.0, delta))


# ---------------------------------------------------------------------------
# Setup & peer tracking
# ---------------------------------------------------------------------------

func bind_network_manager(net: _NetManagerScript) -> void:
	if _net == net:
		return
	_unbind_network_manager()
	_net = net
	if _net == null:
		return
	if not _net.peer_left.is_connected(_on_net_peer_left):
		_net.peer_left.connect(_on_net_peer_left)
	if not _net.player_state_received.is_connected(_on_net_player_state):
		_net.player_state_received.connect(_on_net_player_state)
	if not _net.session_ended.is_connected(_on_net_session_ended):
		_net.session_ended.connect(_on_net_session_ended)


func update_peer_position(peer_id: int, pos: Vector3) -> bool:
	if peer_id < 1 or not _is_vec3_in_bounds(pos):
		return false
	_peer_positions[peer_id] = pos
	peer_position_updated.emit(peer_id, pos)
	return true


func remove_peer(peer_id: int) -> void:
	_peer_positions.erase(peer_id)
	# Drop any queued late-join snapshot packets targeting this departed peer.
	if not _outbound_queue.is_empty():
		var kept: Array[Dictionary] = []
		for job in _outbound_queue:
			if int(job.get("peer_id", -1)) != peer_id:
				kept.append(job)
		_outbound_queue = kept


func clear_all_peers() -> void:
	_peer_positions.clear()
	_outbound_queue.clear()
	_incoming_snapshots.clear()


func get_peer_positions() -> Dictionary:
	return _peer_positions.duplicate()


func get_tracked_peer_count() -> int:
	return _peer_positions.size()


func get_outbound_queue_size() -> int:
	return _outbound_queue.size()


func get_interest_radius(category: String) -> float:
	if category == "boss" or category == "boss_monster":
		return BOSS_INTEREST_RADIUS_M
	return INTEREST_RADIUS_M


func get_interested_peers(
	origin: Vector3,
	is_boss: bool = false,
	exclude_peer_id: int = -1
) -> Array[int]:
	var radius: float = BOSS_INTEREST_RADIUS_M if is_boss else INTEREST_RADIUS_M
	var peers: Array[int] = filter_peers_in_radius(origin, radius, _peer_positions)
	if exclude_peer_id >= 0:
		var filtered: Array[int] = []
		for pid in peers:
			if pid != exclude_peer_id:
				filtered.append(pid)
		return filtered
	return peers


# ---------------------------------------------------------------------------
# Pure/static helpers
# ---------------------------------------------------------------------------

static func filter_peers_in_radius(
	origin: Vector3,
	radius: float,
	peer_positions: Dictionary
) -> Array[int]:
	var result: Array[int] = []
	if not origin.is_finite() or not is_finite(radius) or radius < 0.0:
		return result
	if typeof(peer_positions) != TYPE_DICTIONARY:
		return result

	var radius_sq: float = radius * radius
	for pid_var in peer_positions.keys():
		if typeof(pid_var) != TYPE_INT:
			continue
		var pos_var: Variant = peer_positions[pid_var]
		if typeof(pos_var) != TYPE_VECTOR3:
			continue
		var pos: Vector3 = pos_var as Vector3
		if not pos.is_finite():
			continue
		if origin.distance_squared_to(pos) <= radius_sq:
			result.append(int(pid_var))

	result.sort()
	return result


static func chunk_array(items: Array, chunk_size: int = DEFAULT_CHUNK_SIZE) -> Array:
	var chunks: Array = []
	if typeof(items) != TYPE_ARRAY or items.is_empty():
		return chunks
	var step: int = maxi(1, chunk_size)
	var total: int = items.size()
	var i: int = 0
	while i < total:
		chunks.append(items.slice(i, mini(i + step, total)))
		i += step
	return chunks


## Converts a late-join world snapshot dict into ENet-safe chunk descriptors.
## Supports harvested_ids, build_pieces (Array or Dictionary), defeated_bosses,
## chest_summaries (Array or Dictionary), and world_time.
static func build_snapshot_batches(
	snapshot_data: Dictionary,
	chunk_size: int = DEFAULT_CHUNK_SIZE
) -> Array[Dictionary]:
	var batches: Array[Dictionary] = []
	if typeof(snapshot_data) != TYPE_DICTIONARY:
		return batches

	var safe_chunk_size: int = maxi(1, chunk_size)
	for category in SNAPSHOT_ARRAY_CATEGORIES:
		if not snapshot_data.has(category):
			continue
		var items: Array = _normalize_snapshot_category(snapshot_data[category])
		if items.is_empty():
			continue

		var cat_chunks: Array = _chunk_with_byte_cap(items, safe_chunk_size, MAX_CHUNK_BYTES)
		var total_chunks: int = cat_chunks.size()
		for idx in total_chunks:
			batches.append({
				"category": category,
				"chunk_index": idx,
				"total_chunks": total_chunks,
				"items": cat_chunks[idx],
			})
	return batches


# ---------------------------------------------------------------------------
# Host-authoritative replication senders
# ---------------------------------------------------------------------------

## Sends an entity delta only to authenticated remote peers within interest radius.
## Returns the number of remote peers the packet was dispatched to.
func broadcast_entity_delta(
	category: String,
	entity_id: String,
	origin: Vector3,
	state: Dictionary,
	is_boss: bool = false,
	reliable: bool = false
) -> int:
	if _net == null or not _net.is_host() or not _net.is_online():
		return 0
	if not is_inside_tree() or multiplayer == null or not multiplayer.has_multiplayer_peer():
		return 0
	if not _NetManagerScript.is_valid_action_name(category):
		return 0
	if entity_id.is_empty() or entity_id.length() > 64 or not _is_vec3_in_bounds(origin):
		return 0
	if typeof(state) != TYPE_DICTIONARY or not _NetManagerScript.validate_variant_safe(state, 0):
		return 0
	if var_to_bytes(state).size() > MAX_DELTA_BYTES:
		return 0

	var effective_boss: bool = is_boss or category == "boss" or category == "boss_monster"
	var targets: Array[int] = get_interested_peers(origin, effective_boss, _net.get_my_peer_id())
	var online_ids: Array[int] = _net.get_peer_ids()
	var sent: int = 0
	var payload: Dictionary = state.duplicate(true)

	for pid in targets:
		if pid <= 1 or not online_ids.has(pid):
			continue
		if reliable:
			_rpc_entity_delta_reliable.rpc_id(pid, category, entity_id, origin, payload)
		else:
			_rpc_entity_delta.rpc_id(pid, category, entity_id, origin, payload)
		sent += 1
	return sent


func broadcast_monster_state(
	entity_id: String,
	origin: Vector3,
	state: Dictionary,
	is_boss: bool = false
) -> int:
	var cat: String = "boss" if is_boss else "monster"
	return broadcast_entity_delta(cat, entity_id, origin, state, is_boss, false)


func broadcast_projectile_state(
	entity_id: String,
	origin: Vector3,
	state: Dictionary,
	reliable: bool = false
) -> int:
	return broadcast_entity_delta("projectile", entity_id, origin, state, false, reliable)


func broadcast_drop_state(
	entity_id: String,
	origin: Vector3,
	state: Dictionary,
	reliable: bool = true
) -> int:
	return broadcast_entity_delta("drop", entity_id, origin, state, false, reliable)


## Sends a chunked late-join world snapshot to a specific connected peer.
## Returns the assigned snapshot_id, or -1 if rejected/unavailable.
func send_late_join_snapshot(
	target_peer_id: int,
	snapshot_data: Dictionary,
	chunk_size: int = DEFAULT_CHUNK_SIZE
) -> int:
	if _net == null or not _net.is_host() or not _net.is_online():
		return -1
	if not is_inside_tree() or multiplayer == null or not multiplayer.has_multiplayer_peer():
		return -1
	if target_peer_id <= 1 or not _net.get_peer_ids().has(target_peer_id):
		return -1
	if typeof(snapshot_data) != TYPE_DICTIONARY:
		return -1

	var world_time: float = 0.0
	if snapshot_data.has("world_time"):
		var wt_var: Variant = snapshot_data["world_time"]
		if (typeof(wt_var) == TYPE_FLOAT or typeof(wt_var) == TYPE_INT) and is_finite(float(wt_var)):
			world_time = maxf(0.0, float(wt_var))

	var batches: Array[Dictionary] = build_snapshot_batches(snapshot_data, chunk_size)
	if batches.size() > MAX_SNAPSHOT_CHUNKS:
		return -1

	var snapshot_id: int = _next_snapshot_id
	_next_snapshot_id += 1

	_rpc_snapshot_begin.rpc_id(target_peer_id, snapshot_id, batches.size(), world_time)
	if batches.size() <= MAX_CHUNKS_PER_TICK:
		for batch in batches:
			_rpc_snapshot_chunk.rpc_id(
				target_peer_id,
				snapshot_id,
				str(batch["category"]),
				int(batch["chunk_index"]),
				int(batch["total_chunks"]),
				batch["items"]
			)
		_rpc_snapshot_end.rpc_id(target_peer_id, snapshot_id)
	else:
		for batch in batches:
			_outbound_queue.append({
				"kind": "chunk",
				"peer_id": target_peer_id,
				"snapshot_id": snapshot_id,
				"category": str(batch["category"]),
				"chunk_index": int(batch["chunk_index"]),
				"total_chunks": int(batch["total_chunks"]),
				"items": batch["items"],
			})
		_outbound_queue.append({
			"kind": "end",
			"peer_id": target_peer_id,
			"snapshot_id": snapshot_id,
		})
	return snapshot_id


# ---------------------------------------------------------------------------
# Client RPC receivers (host authority only, strictly validated)
# ---------------------------------------------------------------------------

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _rpc_entity_delta(category: String, entity_id: String, origin: Vector3, state: Dictionary) -> void:
	_handle_incoming_entity_delta(category, entity_id, origin, state)


@rpc("authority", "call_remote", "reliable", 3)
func _rpc_entity_delta_reliable(category: String, entity_id: String, origin: Vector3, state: Dictionary) -> void:
	_handle_incoming_entity_delta(category, entity_id, origin, state)


@rpc("authority", "call_remote", "reliable", 3)
func _rpc_snapshot_begin(snapshot_id: int, total_chunks: int, world_time: float) -> void:
	if not _is_valid_host_rpc():
		return
	if snapshot_id < 1 or total_chunks < 0 or total_chunks > MAX_SNAPSHOT_CHUNKS:
		dropped_packets += 1
		return
	if not is_finite(world_time) or world_time < 0.0:
		dropped_packets += 1
		return
	if _incoming_snapshots.size() >= MAX_PENDING_SNAPSHOTS and not _incoming_snapshots.has(snapshot_id):
		dropped_packets += 1
		return

	_incoming_snapshots[snapshot_id] = {
		"age_s": 0.0,
		"expected_chunks": total_chunks,
		"received_chunks": 0,
		"data": {
			"world_time": world_time,
			"harvested_ids": [],
			"build_pieces": [],
			"defeated_bosses": [],
			"chest_summaries": [],
		},
	}
	snapshot_started.emit(snapshot_id, total_chunks, world_time)


@rpc("authority", "call_remote", "reliable", 3)
func _rpc_snapshot_chunk(
	snapshot_id: int,
	category: String,
	chunk_index: int,
	total_chunks: int,
	items: Array
) -> void:
	if not _is_valid_host_rpc():
		return
	if not _incoming_snapshots.has(snapshot_id):
		dropped_packets += 1
		return
	if not SNAPSHOT_ARRAY_CATEGORIES.has(category):
		dropped_packets += 1
		return
	if chunk_index < 0 or total_chunks < 1 or total_chunks > MAX_SNAPSHOT_CHUNKS or chunk_index >= total_chunks:
		dropped_packets += 1
		return
	if typeof(items) != TYPE_ARRAY or not _NetManagerScript.validate_variant_safe(items, 0):
		dropped_packets += 1
		return
	if var_to_bytes(items).size() > MAX_CHUNK_BYTES:
		dropped_packets += 1
		return

	var entry: Dictionary = _incoming_snapshots[snapshot_id] as Dictionary
	entry["age_s"] = 0.0
	entry["received_chunks"] = int(entry["received_chunks"]) + 1
	var data: Dictionary = entry["data"] as Dictionary
	var target: Array = data[category] as Array
	for item in items:
		target.append(item)

	snapshot_chunk_received.emit(snapshot_id, category, chunk_index, total_chunks, items.duplicate(true))


@rpc("authority", "call_remote", "reliable", 3)
func _rpc_snapshot_end(snapshot_id: int) -> void:
	if not _is_valid_host_rpc():
		return
	if not _incoming_snapshots.has(snapshot_id):
		dropped_packets += 1
		return
	var entry: Dictionary = _incoming_snapshots[snapshot_id] as Dictionary
	var assembled: Dictionary = (entry["data"] as Dictionary).duplicate(true)
	_incoming_snapshots.erase(snapshot_id)
	snapshot_completed.emit(snapshot_id, assembled)


# ---------------------------------------------------------------------------
# Internal helpers & network callbacks
# ---------------------------------------------------------------------------

func _handle_incoming_entity_delta(
	category: String,
	entity_id: String,
	origin: Vector3,
	state: Dictionary
) -> void:
	if not _is_valid_host_rpc():
		return
	if not _NetManagerScript.is_valid_action_name(category):
		dropped_packets += 1
		return
	if entity_id.is_empty() or entity_id.length() > 64 or not _is_vec3_in_bounds(origin):
		dropped_packets += 1
		return
	if typeof(state) != TYPE_DICTIONARY or not _NetManagerScript.validate_variant_safe(state, 0):
		dropped_packets += 1
		return
	if var_to_bytes(state).size() > MAX_DELTA_BYTES:
		dropped_packets += 1
		return
	entity_delta_received.emit(category, entity_id, origin, state.duplicate(true))


func _is_valid_host_rpc() -> bool:
	if _net == null or _net.is_host() or not _net.is_online():
		return false
	if not is_inside_tree() or multiplayer == null or not multiplayer.has_multiplayer_peer():
		return false
	return multiplayer.get_remote_sender_id() == 1


func _drain_outbound_queue() -> void:
	if _outbound_queue.is_empty():
		return
	if _net == null or not _net.is_host() or not _net.is_online():
		_outbound_queue.clear()
		return
	if not is_inside_tree() or multiplayer == null or not multiplayer.has_multiplayer_peer():
		_outbound_queue.clear()
		return

	var peer_ids: Array[int] = _net.get_peer_ids()
	var processed: int = 0
	while not _outbound_queue.is_empty() and processed < MAX_CHUNKS_PER_TICK:
		var job: Dictionary = _outbound_queue.pop_front() as Dictionary
		var pid: int = int(job.get("peer_id", -1))
		if pid <= 1 or not peer_ids.has(pid):
			continue
		var kind: String = str(job.get("kind", ""))
		var snapshot_id: int = int(job.get("snapshot_id", -1))
		if kind == "chunk":
			_rpc_snapshot_chunk.rpc_id(
				pid,
				snapshot_id,
				str(job["category"]),
				int(job["chunk_index"]),
				int(job["total_chunks"]),
				job["items"]
			)
		elif kind == "end":
			_rpc_snapshot_end.rpc_id(pid, snapshot_id)
		processed += 1


func _expire_stale_snapshots(delta: float) -> void:
	if _incoming_snapshots.is_empty() or delta <= 0.0:
		return
	var stale_ids: Array[int] = []
	for sid_var in _incoming_snapshots.keys():
		var sid: int = int(sid_var)
		var entry: Dictionary = _incoming_snapshots[sid] as Dictionary
		var age: float = float(entry.get("age_s", 0.0)) + delta
		entry["age_s"] = age
		if age >= SNAPSHOT_TIMEOUT_S:
			stale_ids.append(sid)
	for sid in stale_ids:
		_incoming_snapshots.erase(sid)


func _on_net_peer_left(peer_id: int) -> void:
	remove_peer(peer_id)


func _on_net_player_state(peer_id: int, state: Dictionary) -> void:
	if state.has("pos") and typeof(state["pos"]) == TYPE_VECTOR3:
		update_peer_position(peer_id, state["pos"] as Vector3)
	elif state.has("position") and typeof(state["position"]) == TYPE_VECTOR3:
		update_peer_position(peer_id, state["position"] as Vector3)


func _on_net_session_ended(_reason: String) -> void:
	clear_all_peers()


func _unbind_network_manager() -> void:
	if _net == null or not is_instance_valid(_net):
		_net = null
		return
	if _net.peer_left.is_connected(_on_net_peer_left):
		_net.peer_left.disconnect(_on_net_peer_left)
	if _net.player_state_received.is_connected(_on_net_player_state):
		_net.player_state_received.disconnect(_on_net_player_state)
	if _net.session_ended.is_connected(_on_net_session_ended):
		_net.session_ended.disconnect(_on_net_session_ended)
	_net = null


static func _normalize_snapshot_category(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) == TYPE_ARRAY:
		return (raw as Array).duplicate(true)
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw as Dictionary
		for key in d.keys():
			out.append({"uid": str(key), "data": d[key]})
	return out


static func _chunk_with_byte_cap(items: Array, chunk_size: int, max_bytes: int) -> Array:
	var chunks: Array = []
	var initial_chunks: Array = chunk_array(items, chunk_size)
	for batch in initial_chunks:
		var current: Array = []
		for item in batch:
			var item_bytes: int = var_to_bytes([item]).size()
			if item_bytes > max_bytes:
				continue
			var candidate: Array = current.duplicate()
			candidate.append(item)
			if not current.is_empty() and var_to_bytes(candidate).size() > max_bytes:
				chunks.append(current)
				current = [item]
			else:
				current = candidate
		if not current.is_empty():
			chunks.append(current)
	return chunks


static func _is_vec3_in_bounds(v: Vector3) -> bool:
	return v.is_finite() and absf(v.x) <= MAX_COORD_ABS and absf(v.y) <= MAX_COORD_ABS and absf(v.z) <= MAX_COORD_ABS
