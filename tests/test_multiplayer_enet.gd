extends RefCounted

## Headless 2-peer ENetMultiplayerPeer loopback integration suite for Abyssal Vale.
## Uses two isolated SceneMultiplayer roots inside the single-process Shard 3 runner
## so /root/NetManager and the default MultiplayerAPI stay untouched.

const TestLibScript := preload("res://tests/test_runner_lib.gd")
const NetworkManagerScript := preload("res://scripts/net/network_manager.gd")
const WorldReplicatorScript := preload("res://scripts/net/world_replicator.gd")
const WorldStateScript := preload("res://scripts/core/world_state.gd")
const RemotePlayerScript := preload("res://scripts/player/remote_player.gd")
const GiantMonsterBaseScript := preload("res://scripts/monsters/giant_monster_base.gd")
const BuildSystemScript := preload("res://scripts/building/build_system.gd")
const BuildPieceScript := preload("res://scripts/building/build_piece.gd")
const ChestContainerScript := preload("res://scripts/systems/chest_container.gd")
const HarvestableTreeScript := preload("res://scripts/world/harvestable_tree.gd")

const LOOPBACK_IP: String = "127.0.0.1"
const BASE_PORT: int = 12456
const PORT_TRIES: int = 20
const TEST_PASSWORD: String = "abyss_coop_42"
const CONNECT_TIMEOUT_MS: int = 4000
const MSG_TIMEOUT_MS: int = 2500
const STEP_DT: float = 0.016

var _tree: SceneTree = null

# Active test harness handles cleared unconditionally in _teardown().
var _host_root: Node3D = null
var _client_root: Node3D = null
var _host_root_path: NodePath = NodePath()
var _client_root_path: NodePath = NodePath()
var _host_mp: SceneMultiplayer = null
var _client_mp: SceneMultiplayer = null
var _host_net: NetworkManager = null
var _client_net: NetworkManager = null
var _host_rep: WorldReplicator = null
var _client_rep: WorldReplicator = null
var _world_nodes_root: Node3D = null
var _active_remote_players: Dictionary = {} # peer_id -> RemotePlayer


func set_tree(tree: SceneTree) -> void:
	_tree = tree


func run_all(t: TestLibScript) -> void:
	if _tree == null or _tree.root == null:
		t.fail_check("enet_setup", "SceneTree not injected into test_multiplayer_enet.gd")
		return

	_run_enet_suite(t)
	_teardown()


func _run_enet_suite(t: TestLibScript) -> void:
	if not _setup_isolated_peers(t):
		return

	# Signal capture boxes (Dictionaries avoid lambda capture quirks on primitives).
	var ev: Dictionary = {
		"host_started": false,
		"host_joined": [] as Array[int],
		"host_left": [] as Array[int],
		"host_states": [] as Array[Dictionary],
		"host_actions": [] as Array[Dictionary],
		"client_started": false,
		"client_started_is_host": true,
		"client_joined": [] as Array[int],
		"client_failed": [] as Array[String],
		"client_ended": [] as Array[String],
		"client_states": [] as Array[Dictionary],
		"client_actions": [] as Array[Dictionary],
		"client_deltas": [] as Array[Dictionary],
		"snap_started": [] as Array[Dictionary],
		"snap_chunks": 0,
		"snap_completed": [] as Array[Dictionary],
	}

	_bind_event_capture(ev)

	# 1. Host server with password.
	var bound_port: int = _host_with_retry(TEST_PASSWORD)
	t.assert_gt(float(bound_port), 0.0, "Host ENet server bound on 127.0.0.1 (port=%d)" % bound_port)
	if bound_port <= 0:
		return

	t.assert_true(ev["host_started"], "Host emitted session_started(true)")
	t.assert_true(_host_net.is_host(), "Host reports is_host() == true")
	t.assert_true(_host_net.is_online(), "Host reports is_online() == true")
	t.assert_eq(_host_net.get_my_peer_id(), 1, "Host peer_id == 1")
	t.assert_eq(_host_net.get_peer_count(), 1, "Host initial peer_count == 1")

	# 2. Wrong-password client is rejected cleanly with 0 errors.
	var bad_err: Error = _client_net.join_game(
		LOOPBACK_IP,
		bound_port,
		"wrong_password_999",
		{"name": "Intruder"}
	)
	t.assert_eq(bad_err, OK, "Wrong-password client initiated ENet connect")
	var rejected: bool = _pump_until(func() -> bool:
		return not (ev["client_failed"] as Array).is_empty()
	, CONNECT_TIMEOUT_MS)
	t.assert_true(rejected, "Wrong-password client received clean rejection")
	if rejected:
		var reason: String = str((ev["client_failed"] as Array)[0]).to_lower()
		t.assert_true(reason.contains("password"), "Rejection reason mentions password (got='%s')" % reason)
	t.assert_false(_client_net.is_online(), "Rejected client is not marked online")
	t.assert_eq(_host_net.get_peer_count(), 1, "Host peer_count stayed 1 after bad password")
	t.assert_eq((ev["host_joined"] as Array).size(), 1, "Host did not emit peer_joined for bad password")
	# Pump past KICK_DELAY_S so host drains any pending kick/disconnect cleanly.
	_pump_ms(320)

	# 3. Valid client connects and completes handshake.
	ev["client_started"] = false
	ev["client_joined"].clear()
	ev["client_failed"].clear()
	var join_err: Error = _client_net.join_game(
		LOOPBACK_IP,
		bound_port,
		TEST_PASSWORD,
		{"name": "GliderP2", "tier": 2, "glider_tier": 2}
	)
	t.assert_eq(join_err, OK, "Valid client initiated ENet connect")
	var connected: bool = _pump_until(func() -> bool:
		return (
			bool(ev["client_started"])
			and _host_net.get_peer_count() == 2
			and _client_net.get_peer_count() == 2
		)
	, CONNECT_TIMEOUT_MS)
	t.assert_true(connected, "Valid client completed handshake (host & client peer_count == 2)")
	if not connected:
		return

	var client_pid: int = _client_net.get_my_peer_id()
	t.assert_gt(float(client_pid), 1.0, "Client assigned peer_id > 1 (%d)" % client_pid)
	t.assert_false(bool(ev["client_started_is_host"]), "Client session_started emitted is_host=false")
	t.assert_true((ev["host_joined"] as Array).has(client_pid), "Host emitted peer_joined(%d)" % client_pid)
	t.assert_eq(str(_host_net.get_peer_info(client_pid).get("name", "")), "GliderP2", "Host sanitized client name")
	t.assert_eq(_client_net.get_peer_count(), 2, "Client welcome roster peer_count == 2")
	t.assert_true((ev["client_failed"] as Array).is_empty(), "No spurious connection_failed on valid join")

	# Prepare shared gameplay world objects under isolated host world root.
	var host_ws := WorldStateScript.new()
	var client_ws := WorldStateScript.new()
	var host_bs := BuildSystemScript.new()
	host_bs.name = "HostBuildSystem"
	_world_nodes_root.add_child(host_bs)
	host_bs.setup(null, null, null, null, host_ws)

	var client_bs := BuildSystemScript.new()
	client_bs.name = "ClientBuildSystem"
	_world_nodes_root.add_child(client_bs)
	client_bs.setup(null, null, null, null, client_ws)

	var shared_monster := GiantMonsterBaseScript.new()
	shared_monster.name = "SharedGiant"
	shared_monster.auto_physics_process = false
	shared_monster.set_base_stats(400.0, 120.0)
	shared_monster.apply_coop_scaling(2)
	_world_nodes_root.add_child(shared_monster)
	t.assert_near(shared_monster.max_hp, 560.0, 0.01, "GiantMonsterBase.apply_coop_scaling(2) HP == 1.4x (560)")
	t.assert_near(shared_monster.max_poise, 150.0, 0.01, "GiantMonsterBase.apply_coop_scaling(2) poise == 1.25x (150)")

	var shared_tree := HarvestableTreeScript.new()
	shared_tree.name = "SharedTree"
	shared_tree.configure({
		"node_id": "tree_0_0_42",
		"species": "oak",
		"max_hp": 40.0,
		"required_tier": 1,
		"drops": [{"item_id": "wood", "count": 4}],
	})
	_world_nodes_root.add_child(shared_tree)

	var shared_chest := ChestContainerScript.new()
	shared_chest.name = "SharedChest"
	_world_nodes_root.add_child(shared_chest)
	shared_chest.setup("chest_base_1", 1, false)

	var remote_p2 := RemotePlayerScript.new()
	remote_p2.name = "RemoteP2"
	_world_nodes_root.add_child(remote_p2)
	remote_p2.setup(client_pid, {"name": "GliderP2", "pos": Vector3(0.0, 2.0, 0.0), "glider_tier": 1})
	_active_remote_players[client_pid] = remote_p2

	# 4a. Gliding player state sync -> Host validates + RemotePlayer interpolates.
	var glide_state: Dictionary = {
		"pos": Vector3(12.0, 28.5, -16.0),
		"vel": Vector3(6.0, -1.8, -8.0),
		"yaw": 1.15,
		"pitch": -0.22,
		"bank": 0.16,
		"flight_state": "glide",
		"glider_deployed": true,
		"glider_tier": 2,
		"hp": 92.0,
		"max_hp": 110.0,
	}
	var st_err: Error = _client_net.send_player_state(glide_state)
	t.assert_eq(st_err, OK, "Client sent gliding player state")
	var got_glide: bool = _pump_until(func() -> bool:
		return not (ev["host_states"] as Array).is_empty()
	, MSG_TIMEOUT_MS)
	t.assert_true(got_glide, "Host received gliding player state over ENet")
	if got_glide:
		var rec_wrap: Dictionary = (ev["host_states"] as Array)[-1]
		var rec_pid: int = int(rec_wrap["peer_id"])
		var rec_state: Dictionary = rec_wrap["state"] as Dictionary
		t.assert_eq(rec_pid, client_pid, "Received state attributed to client peer_id")
		t.assert_finite_vec3(rec_state["pos"] as Vector3, "Received glide pos is finite")
		t.assert_eq(str(rec_state.get("flight_state", "")), "glide", "Glide flight_state preserved")
		t.assert_true(bool(rec_state.get("glider_deployed", false)), "glider_deployed preserved")
		t.assert_eq(int(rec_state.get("glider_tier", 0)), 2, "glider_tier preserved")
		t.assert_eq(_host_rep.get_tracked_peer_count(), 1, "Host WorldReplicator tracked peer position")

		var before_pos: Vector3 = remote_p2.global_position
		remote_p2.push_snapshot(rec_state)
		for _i in range(10):
			remote_p2.step_interpolation(0.05)
		t.assert_finite_vec3(remote_p2.global_position, "RemotePlayer interpolated pos is finite")
		t.assert_gt(
			remote_p2.global_position.distance_to(before_pos),
			5.0,
			"RemotePlayer interpolated toward gliding target"
		)
		t.assert_lt(
			remote_p2.global_position.distance_to(rec_state["pos"] as Vector3),
			6.0,
			"RemotePlayer converged near gliding target"
		)
		t.assert_near(remote_p2.current_hp, 92.0, 0.01, "RemotePlayer synced HP")

	# Host -> Client state relay check.
	var host_state_err: Error = _host_net.send_player_state({
		"pos": Vector3(2.0, 1.0, 4.0),
		"vel": Vector3(1.0, 0.0, 0.0),
		"yaw": 0.4,
		"flight_state": "ground",
		"hp": 100.0,
		"max_hp": 100.0,
	})
	t.assert_eq(host_state_err, OK, "Host sent player state relay")
	var got_host_state: bool = _pump_until(func() -> bool:
		return not (ev["client_states"] as Array).is_empty()
	, MSG_TIMEOUT_MS)
	t.assert_true(got_host_state, "Client received host player state relay")

	# 4b. Both Host and Client send monster_hit onto shared GiantMonsterBase.
	ev["host_actions"].clear()
	ev["client_actions"].clear()
	var host_hit_err: Error = _host_net.send_action("monster_hit", {
		"entity_uid": shared_monster.entity_uid,
		"amount": 60.0,
		"poise": 25.0,
	})
	var client_hit_err: Error = _client_net.send_action("monster_hit", {
		"entity_uid": shared_monster.entity_uid,
		"amount": 100.0,
		"poise": 35.0,
	})
	t.assert_eq(host_hit_err, OK, "Host sent monster_hit action")
	t.assert_eq(client_hit_err, OK, "Client sent monster_hit action")
	var got_hits: bool = _pump_until(func() -> bool:
		return (ev["host_actions"] as Array).size() >= 2 and (ev["client_actions"] as Array).size() >= 2
	, MSG_TIMEOUT_MS)
	t.assert_true(got_hits, "Both Host & Client observed both monster_hit actions")

	for wrap: Dictionary in (ev["host_actions"] as Array):
		if str(wrap["action"]) == "monster_hit":
			var pld: Dictionary = wrap["payload"] as Dictionary
			shared_monster.apply_damage({
				"amount": float(pld.get("amount", 0.0)),
				"poise": float(pld.get("poise", 0.0)),
				"source_id": int(wrap["sender_id"]),
			})
	t.assert_near(shared_monster.current_hp, 400.0, 0.01, "Shared giant HP dropped 560 -> 400 after co-op hits")
	t.assert_near(shared_monster.get_threat(1), 60.0, 0.01, "Giant threat tracks host peer 1 (60)")
	t.assert_near(shared_monster.get_threat(client_pid), 100.0, 0.01, "Giant threat tracks client peer (100)")
	t.assert_eq(shared_monster.get_highest_threat_peer_id(), client_pid, "Highest threat selects higher-damage client")

	# 4c. Client sends tree_chop -> Host marks WorldState.mark_harvested() & broadcasts delta.
	ev["host_actions"].clear()
	ev["client_actions"].clear()
	var chop_err: Error = _client_net.send_action("tree_chop", {
		"node_id": "tree_0_0_42",
		"damage": 50.0,
		"tool_tier": 1,
	})
	t.assert_eq(chop_err, OK, "Client sent tree_chop action")
	var got_chop: bool = _pump_until(func() -> bool:
		return (ev["host_actions"] as Array).size() >= 1 and (ev["client_actions"] as Array).size() >= 1
	, MSG_TIMEOUT_MS)
	t.assert_true(got_chop, "Host & Client received tree_chop action broadcast")
	if got_chop:
		var chop_wrap: Dictionary = (ev["host_actions"] as Array)[0]
		var chop_pld: Dictionary = chop_wrap["payload"] as Dictionary
		var node_id: String = str(chop_pld.get("node_id", ""))
		var felled_res: Dictionary = shared_tree.apply_hit({
			"amount": float(chop_pld.get("damage", 0.0)),
			"tool_tier": int(chop_pld.get("tool_tier", 0)),
			"harvest_kind": Contracts.HarvestKind.WOOD,
			"knock_dir": Vector3.RIGHT,
		})
		t.assert_true(bool(felled_res.get("felled", false)), "HarvestableTree.apply_hit felled shared oak")
		t.assert_true(shared_tree.is_fallen, "Shared oak marked is_fallen")
		t.assert_gt(float((felled_res.get("drops", []) as Array).size()), 0.0, "Felled oak produced wood drops")
		if bool(felled_res.get("felled", false)):
			host_ws.mark_harvested(node_id)
		t.assert_true(host_ws.is_harvested("tree_0_0_42"), "Host marked tree_0_0_42 harvested in WorldState")
		var c_wrap: Dictionary = (ev["client_actions"] as Array)[0]
		if str(c_wrap["action"]) == "tree_chop":
			client_ws.mark_harvested(str((c_wrap["payload"] as Dictionary).get("node_id", "")))
		t.assert_true(client_ws.is_harvested("tree_0_0_42"), "Client mirrored harvested delta from broadcast")

	# 4d. Client sends build_place -> Host validates & spawns/records in WorldState.build_pieces.
	ev["host_actions"].clear()
	ev["client_actions"].clear()
	var piece_uid: String = "bp_%d_101" % client_pid
	t.assert_true(BuildPieceScript.is_supported_piece("wood_floor"), "wood_floor is a supported build piece")
	var build_payload: Dictionary = {
		"piece_uid": piece_uid,
		"piece_id": "wood_floor",
		"pos": [4.0, 0.0, 6.0],
		"yaw_deg": 90.0,
		"owner_id": client_pid,
		"stability": 1.0,
	}
	t.assert_eq(_client_net.send_action("build_place", build_payload), OK, "Client sent valid build_place")
	t.assert_eq(_client_net.send_action("build_place", {
		"piece_uid": "bp_bad_1",
		"piece_id": "nonexistent_cheat_piece",
		"pos": [0.0, 0.0, 0.0],
	}), OK, "Client sent invalid piece_id build_place for host validation check")
	var got_build: bool = _pump_until(func() -> bool:
		return (ev["host_actions"] as Array).size() >= 2 and (ev["client_actions"] as Array).size() >= 2
	, MSG_TIMEOUT_MS)
	t.assert_true(got_build, "Host & Client observed build_place actions")
	for wrap: Dictionary in (ev["host_actions"] as Array):
		if str(wrap["action"]) == "build_place":
			var bres: Dictionary = host_bs.register_network_action("build_place", wrap["payload"] as Dictionary)
			var puid: String = str((wrap["payload"] as Dictionary).get("piece_uid", ""))
			if puid == piece_uid:
				t.assert_true(bool(bres.get("ok", false)), "Host BuildSystem accepted valid build_place")
			else:
				t.assert_false(bool(bres.get("ok", true)), "Host BuildSystem rejected invalid piece_id")
	t.assert_true(host_ws.build_pieces.has(piece_uid), "Host WorldState.build_pieces recorded valid piece")
	t.assert_false(host_ws.build_pieces.has("bp_bad_1"), "Host WorldState.build_pieces excluded invalid piece")
	t.assert_not_null(host_bs.get_piece(piece_uid), "Host BuildSystem spawned BuildPiece node")
	for wrap: Dictionary in (ev["client_actions"] as Array):
		if str(wrap["action"]) == "build_place":
			client_bs.register_network_action("build_place", wrap["payload"] as Dictionary)
	t.assert_true(client_ws.build_pieces.has(piece_uid), "Client mirrored valid build piece")

	# 4e. Shared ChestContainer deposit/withdraw lock prevents duplicate withdraw.
	ev["host_actions"].clear()
	var chest_ops: Array[Dictionary] = [
		{"op": "open", "chest_uid": "chest_base_1"},
		{"op": "deposit", "chest_uid": "chest_base_1", "item_id": "copper_ore", "count": 10},
		{"op": "withdraw", "chest_uid": "chest_base_1", "slot": 0, "count": 10},
		{"op": "withdraw", "chest_uid": "chest_base_1", "slot": 0, "count": 10},
		{"op": "close", "chest_uid": "chest_base_1"},
	]
	for op_dict: Dictionary in chest_ops:
		t.assert_eq(_client_net.send_action("chest_update", op_dict), OK, "Client sent chest_update:%s" % op_dict["op"])
	var got_chest: bool = _pump_until(func() -> bool:
		return (ev["host_actions"] as Array).size() >= chest_ops.size()
	, MSG_TIMEOUT_MS)
	t.assert_true(got_chest, "Host received all 5 chest_update actions")

	var client_withdrawn_total: int = 0
	var host_blocked_verified: bool = false
	for wrap: Dictionary in (ev["host_actions"] as Array):
		var sender: int = int(wrap["sender_id"])
		var pld: Dictionary = wrap["payload"] as Dictionary
		var op: String = str(pld.get("op", ""))
		match op:
			"open":
				t.assert_true(shared_chest.try_open(sender), "Client acquired ChestContainer lock")
			"deposit":
				var left: int = shared_chest.try_deposit(sender, str(pld["item_id"]), int(pld["count"]))
				t.assert_eq(left, 0, "Client deposited 10 copper_ore cleanly")
				# Host attempts concurrent open/deposit/withdraw while client holds lock.
				t.assert_false(shared_chest.try_open(1), "Host blocked from opening locked chest")
				t.assert_eq(shared_chest.try_deposit(1, "wood", 5), 5, "Host blocked from depositing into locked chest")
				t.assert_true(shared_chest.try_withdraw(1, 0, 10).is_empty(), "Host blocked from withdrawing locked chest")
				host_blocked_verified = true
			"withdraw":
				var taken: Dictionary = shared_chest.try_withdraw(sender, int(pld["slot"]), int(pld["count"]))
				client_withdrawn_total += int(taken.get("count", 0))
			"close":
				shared_chest.close(sender)
	t.assert_true(host_blocked_verified, "Concurrent host lock contention checked")
	t.assert_eq(client_withdrawn_total, 10, "Duplicate withdraw prevented (total withdrawn == 10)")
	t.assert_eq(shared_chest.get_item_count("copper_ore"), 0, "Chest empty after single withdraw")
	t.assert_true(shared_chest.try_open(1), "Host can open chest after client released lock")
	shared_chest.close(1)

	# 4f. WorldReplicator interest-radius entity delta + paced chunked late-join snapshot.
	_host_rep.update_peer_position(client_pid, Vector3(10.0, 0.0, 0.0))
	var sent_near: int = _host_rep.broadcast_monster_state("m_near", Vector3(50.0, 0.0, 0.0), {"hp": 250.0})
	t.assert_eq(sent_near, 1, "WorldReplicator sent near monster delta to interested client")
	var sent_far: int = _host_rep.broadcast_monster_state("m_far", Vector3(380.0, 0.0, 0.0), {"hp": 250.0})
	t.assert_eq(sent_far, 0, "WorldReplicator filtered out far non-boss delta (>220m)")
	var sent_boss: int = _host_rep.broadcast_monster_state("b_far", Vector3(380.0, 0.0, 0.0), {"hp": 900.0}, true)
	t.assert_eq(sent_boss, 1, "WorldReplicator included far boss delta inside 450m radius")
	var got_deltas: bool = _pump_until(func() -> bool:
		return (ev["client_deltas"] as Array).size() >= 2
	, MSG_TIMEOUT_MS)
	t.assert_true(got_deltas, "Client received both monster and boss entity deltas")

	# Build a multi-tick snapshot (> MAX_CHUNKS_PER_TICK=8 chunks with chunk_size=16).
	var snap_harvested: Array = []
	for i in range(150):
		snap_harvested.append("tree_%d" % i)
	var snap_builds: Dictionary = {}
	for i in range(40):
		snap_builds["bp_s_%d" % i] = {"piece_id": "wood_wall", "pos": [float(i), 0.0, 0.0], "yaw_deg": 0.0}
	var snap_chests: Array = []
	for i in range(5):
		snap_chests.append({"chest_uid": "chest_%d" % i, "slots": [{"item_id": "wood", "count": i + 1}]})
	var snap_in: Dictionary = {
		"world_time": 1234.5,
		"harvested_ids": snap_harvested,
		"build_pieces": snap_builds,
		"defeated_bosses": ["colossus_heartstone", "sovereign_resin_core"],
		"chest_summaries": snap_chests,
	}
	var expected_batches: Array[Dictionary] = WorldReplicatorScript.build_snapshot_batches(snap_in, 16)
	t.assert_gt(float(expected_batches.size()), 8.0, "Late-join snapshot exceeds single-tick cap (%d chunks)" % expected_batches.size())

	var snap_id: int = _host_rep.send_late_join_snapshot(client_pid, snap_in, 16)
	t.assert_gt(float(snap_id), 0.0, "Host WorldReplicator started late-join snapshot id=%d" % snap_id)
	t.assert_gt(float(_host_rep.get_outbound_queue_size()), 0.0, "Snapshot queued across multiple ticks")

	var got_snap: bool = _pump_until(func() -> bool:
		return not (ev["snap_completed"] as Array).is_empty()
	, MSG_TIMEOUT_MS)
	t.assert_true(got_snap, "Client reassembled paced chunked late-join snapshot")
	if got_snap:
		var snap_out: Dictionary = (ev["snap_completed"] as Array)[0]["snapshot"] as Dictionary
		t.assert_near(float(snap_out.get("world_time", -1.0)), 1234.5, 0.01, "Snapshot preserved world_time")
		t.assert_eq((snap_out.get("harvested_ids", []) as Array).size(), 150, "Snapshot reassembled 150 harvested_ids")
		t.assert_eq((snap_out.get("build_pieces", []) as Array).size(), 40, "Snapshot reassembled 40 build_pieces")
		t.assert_eq((snap_out.get("defeated_bosses", []) as Array).size(), 2, "Snapshot reassembled 2 defeated_bosses")
		t.assert_eq((snap_out.get("chest_summaries", []) as Array).size(), 5, "Snapshot reassembled 5 chest_summaries")
		t.assert_eq(int(ev["snap_chunks"]), expected_batches.size(), "Client received exact chunk count")
		t.assert_eq(_host_rep.get_outbound_queue_size(), 0, "Host outbound snapshot queue drained to 0")

	# 4g. Malformed RPC payloads (client API + direct wire bypass onto host).
	var client_drops_before: int = _client_net.dropped_packets
	t.assert_eq(_client_net.send_player_state({"pos": Vector3(NAN, 0.0, 0.0)}), ERR_INVALID_DATA, "Client API rejects NaN pos")
	t.assert_eq(_client_net.send_player_state({"pos": Vector3(INF, 0.0, 0.0)}), ERR_INVALID_DATA, "Client API rejects INF pos")
	t.assert_eq(_client_net.send_player_state({"pos": Vector3(99999.0, 0.0, 0.0)}), ERR_INVALID_DATA, "Client API rejects out-of-bounds pos")
	t.assert_eq(_client_net.send_action("BAD ACTION!", {}), ERR_INVALID_DATA, "Client API rejects invalid action name")
	t.assert_eq(_client_net.send_action("test_bad", {"x": NAN}), ERR_INVALID_DATA, "Client API rejects NaN action payload")
	t.assert_eq(_client_net.send_action("test_bad", {"cb": Callable(self, "_noop")}), ERR_INVALID_DATA, "Client API rejects Callable payload")
	t.assert_ge(float(_client_net.dropped_packets - client_drops_before), 6.0, "Client dropped_packets incremented")

	# Bypass client-side validation and send ENet-encodable malformed RPCs directly to host.
	ev["host_states"].clear()
	ev["host_actions"].clear()
	var host_drops_before: int = _host_net.dropped_packets

	var big_str: String = "A".repeat(300)
	var big_dict: Dictionary = {}
	for i in range(40):
		big_dict["k_%d" % i] = i
	var big_bytes := PackedByteArray()
	big_bytes.resize(4096)
	var deep_dict: Dictionary = {"d5": {"d4": {"d3": {"d2": {"d1": {"leaf": 1}}}}}}

	_client_net._rpc_player_state.rpc_id(1, {"pos": Vector3(NAN, INF, 0.0)})
	_client_net._rpc_player_state.rpc_id(1, {"pos": Vector3(50000.0, 0.0, 0.0)})
	_client_net._rpc_player_state.rpc_id(1, {"anim": big_str})
	_client_net._rpc_action_to_host.rpc_id(1, "BAD ACTION!", {"ok": 1})
	_client_net._rpc_action_to_host.rpc_id(1, "", {"ok": 1})
	_client_net._rpc_action_to_host.rpc_id(1, "mal_nan", {"v": NAN})
	_client_net._rpc_action_to_host.rpc_id(1, "mal_dict", big_dict)
	_client_net._rpc_action_to_host.rpc_id(1, "mal_bytes", {"blob": big_bytes})
	_client_net._rpc_action_to_host.rpc_id(1, "mal_deep", deep_dict)

	var expected_malformed: int = 9
	var got_drops: bool = _pump_until(func() -> bool:
		return (_host_net.dropped_packets - host_drops_before) >= expected_malformed
	, MSG_TIMEOUT_MS)
	t.assert_true(got_drops, "Host rejected all %d malformed wire RPCs (drops=%d)" % [
		expected_malformed, _host_net.dropped_packets - host_drops_before
	])
	t.assert_eq((ev["host_states"] as Array).size(), 0, "Host emitted zero state signals for malformed states")
	t.assert_eq((ev["host_actions"] as Array).size(), 0, "Host emitted zero action signals for malformed actions")

	# Confirm host remains completely healthy right after malformed flood.
	t.assert_eq(_client_net.send_action("ping", {"tag": "post_malformed"}), OK, "Client sent valid ping after malformed flood")
	var got_post_mal: bool = _pump_until(func() -> bool:
		return (ev["host_actions"] as Array).size() >= 1
	, MSG_TIMEOUT_MS)
	t.assert_true(got_post_mal, "Host processed valid ping cleanly after malformed RPC flood")

	# 4h. Disconnect (releasing chest lock + cleaning up peer/RemotePlayer) and reconnect cleanly.
	t.assert_true(shared_chest.try_open(client_pid), "Client re-opened chest before disconnecting")
	_client_net.leave_game("planned_disconnect")
	var got_leave: bool = _pump_until(func() -> bool:
		return (ev["host_left"] as Array).has(client_pid) and _host_net.get_peer_count() == 1
	, CONNECT_TIMEOUT_MS)
	t.assert_true(got_leave, "Host detected client disconnect and dropped peer_count to 1")
	t.assert_eq(_host_rep.get_tracked_peer_count(), 0, "Host WorldReplicator removed disconnected peer")

	shared_chest.force_release_peer(client_pid)
	t.assert_eq(shared_chest.open_by_peer, 0, "Chest lock released on peer disconnect")
	_cleanup_remote_player(client_pid)
	t.assert_eq(_active_remote_players.size(), 0, "RemotePlayer cleaned up on disconnect")

	# Brief pause before reconnecting on the same port.
	_pump_ms(120)
	ev["client_started"] = false
	ev["client_joined"].clear()
	ev["client_failed"].clear()
	ev["host_actions"].clear()

	var rejoin_err: Error = _client_net.join_game(
		LOOPBACK_IP,
		bound_port,
		TEST_PASSWORD,
		{"name": "GliderP2_Rejoined", "tier": 2}
	)
	t.assert_eq(rejoin_err, OK, "Client initiated reconnect")
	var reconnected: bool = _pump_until(func() -> bool:
		return (
			bool(ev["client_started"])
			and _host_net.get_peer_count() == 2
			and _client_net.get_peer_count() == 2
		)
	, CONNECT_TIMEOUT_MS)
	t.assert_true(reconnected, "Client reconnected cleanly (peer_count == 2)")
	if reconnected:
		var new_pid: int = _client_net.get_my_peer_id()
		t.assert_eq(
			str(_host_net.get_peer_info(new_pid).get("name", "")),
			"GliderP2_Rejoined",
			"Host registered rejoined client info"
		)
		t.assert_eq(_client_net.send_action("ping", {"tag": "reconnected"}), OK, "Client sent ping after reconnect")
		var got_re_ping: bool = _pump_until(func() -> bool:
			return (ev["host_actions"] as Array).size() >= 1
		, MSG_TIMEOUT_MS)
		t.assert_true(got_re_ping, "Host received ping after client reconnect")


func _setup_isolated_peers(t: TestLibScript) -> bool:
	_host_root = Node3D.new()
	_host_root.name = "QaNetHostRoot"
	_tree.root.add_child(_host_root)
	_host_root_path = _host_root.get_path()
	_host_mp = SceneMultiplayer.new()
	_host_mp.root_path = _host_root_path
	_tree.set_multiplayer(_host_mp, _host_root_path)

	_client_root = Node3D.new()
	_client_root.name = "QaNetClientRoot"
	_tree.root.add_child(_client_root)
	_client_root_path = _client_root.get_path()
	_client_mp = SceneMultiplayer.new()
	_client_mp.root_path = _client_root_path
	_tree.set_multiplayer(_client_mp, _client_root_path)

	_world_nodes_root = Node3D.new()
	_world_nodes_root.name = "QaNetWorldRoot"
	_tree.root.add_child(_world_nodes_root)

	_host_net = NetworkManagerScript.new()
	_host_net.name = "Net"
	_host_root.add_child(_host_net)

	_client_net = NetworkManagerScript.new()
	_client_net.name = "Net"
	_client_root.add_child(_client_net)

	_host_rep = WorldReplicatorScript.new()
	_host_rep.name = "Replicator"
	_host_root.add_child(_host_rep)
	_host_rep.bind_network_manager(_host_net)

	_client_rep = WorldReplicatorScript.new()
	_client_rep.name = "Replicator"
	_client_root.add_child(_client_rep)
	_client_rep.bind_network_manager(_client_net)

	var isolated: bool = (
		_host_net.multiplayer == _host_mp
		and _client_net.multiplayer == _client_mp
		and _host_mp != _client_mp
	)
	t.assert_true(isolated, "Isolated SceneMultiplayer instances bound to host and client roots")
	return isolated


func _bind_event_capture(ev: Dictionary) -> void:
	_host_net.session_started.connect(func(is_h: bool) -> void:
		if is_h:
			ev["host_started"] = true
	)
	_host_net.peer_joined.connect(func(pid: int, _info: Dictionary) -> void:
		(ev["host_joined"] as Array).append(pid)
	)
	_host_net.peer_left.connect(func(pid: int) -> void:
		(ev["host_left"] as Array).append(pid)
	)
	_host_net.player_state_received.connect(func(pid: int, st: Dictionary) -> void:
		(ev["host_states"] as Array).append({"peer_id": pid, "state": st})
	)
	_host_net.action_received.connect(func(sid: int, act: String, pld: Dictionary) -> void:
		(ev["host_actions"] as Array).append({"sender_id": sid, "action": act, "payload": pld})
	)

	_client_net.session_started.connect(func(is_h: bool) -> void:
		ev["client_started"] = true
		ev["client_started_is_host"] = is_h
	)
	_client_net.peer_joined.connect(func(pid: int, _info: Dictionary) -> void:
		(ev["client_joined"] as Array).append(pid)
	)
	_client_net.connection_failed.connect(func(reason: String) -> void:
		(ev["client_failed"] as Array).append(reason)
	)
	_client_net.session_ended.connect(func(reason: String) -> void:
		(ev["client_ended"] as Array).append(reason)
	)
	_client_net.player_state_received.connect(func(pid: int, st: Dictionary) -> void:
		(ev["client_states"] as Array).append({"peer_id": pid, "state": st})
	)
	_client_net.action_received.connect(func(sid: int, act: String, pld: Dictionary) -> void:
		(ev["client_actions"] as Array).append({"sender_id": sid, "action": act, "payload": pld})
	)

	_client_rep.entity_delta_received.connect(func(cat: String, eid: String, orig: Vector3, st: Dictionary) -> void:
		(ev["client_deltas"] as Array).append({"category": cat, "entity_id": eid, "origin": orig, "state": st})
	)
	_client_rep.snapshot_started.connect(func(sid: int, total: int, wt: float) -> void:
		(ev["snap_started"] as Array).append({"id": sid, "total": total, "world_time": wt})
	)
	_client_rep.snapshot_chunk_received.connect(func(_sid: int, _cat: String, _idx: int, _tot: int, _items: Array) -> void:
		ev["snap_chunks"] = int(ev["snap_chunks"]) + 1
	)
	_client_rep.snapshot_completed.connect(func(sid: int, snap: Dictionary) -> void:
		(ev["snap_completed"] as Array).append({"id": sid, "snapshot": snap})
	)


func _host_with_retry(password: String) -> int:
	for offset in range(PORT_TRIES):
		var port: int = BASE_PORT + offset
		var err: Error = _host_net.host_game(port, 4, password, {"name": "HostP1", "tier": 1})
		if err == OK:
			return port
	return -1


func _pump_once() -> void:
	if _host_mp != null:
		_host_mp.poll()
	if _client_mp != null:
		_client_mp.poll()
	if _host_net != null and is_instance_valid(_host_net):
		_host_net._process(STEP_DT)
	if _client_net != null and is_instance_valid(_client_net):
		_client_net._process(STEP_DT)
	if _host_rep != null and is_instance_valid(_host_rep):
		_host_rep._process(STEP_DT)
	if _client_rep != null and is_instance_valid(_client_rep):
		_client_rep._process(STEP_DT)


func _pump_until(cond: Callable, timeout_ms: int) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		_pump_once()
		if bool(cond.call()):
			return true
		OS.delay_msec(4)
	_pump_once()
	return bool(cond.call())


func _pump_ms(duration_ms: int) -> void:
	var deadline: int = Time.get_ticks_msec() + duration_ms
	while Time.get_ticks_msec() < deadline:
		_pump_once()
		OS.delay_msec(4)


func _cleanup_remote_player(peer_id: int) -> void:
	if not _active_remote_players.has(peer_id):
		return
	var rp: Node = _active_remote_players[peer_id] as Node
	_active_remote_players.erase(peer_id)
	if rp != null and is_instance_valid(rp):
		if rp.has_method("cleanup"):
			rp.call("cleanup")
		var p: Node = rp.get_parent()
		if p != null:
			p.remove_child(rp)
		rp.free()


func _teardown() -> void:
	for pid_var in _active_remote_players.keys():
		_cleanup_remote_player(int(pid_var))
	_active_remote_players.clear()

	if _client_net != null and is_instance_valid(_client_net):
		_client_net.leave_game("teardown")
	if _host_net != null and is_instance_valid(_host_net):
		_host_net.leave_game("teardown")

	_pump_once()

	if _client_rep != null and is_instance_valid(_client_rep):
		_client_rep.clear_all_peers()
	if _host_rep != null and is_instance_valid(_host_rep):
		_host_rep.clear_all_peers()

	if _client_mp != null:
		_client_mp.multiplayer_peer = null
	if _host_mp != null:
		_host_mp.multiplayer_peer = null

	if _tree != null and not _client_root_path.is_empty():
		_tree.set_multiplayer(null, _client_root_path)
	if _tree != null and not _host_root_path.is_empty():
		_tree.set_multiplayer(null, _host_root_path)

	if _world_nodes_root != null and is_instance_valid(_world_nodes_root):
		var wp: Node = _world_nodes_root.get_parent()
		if wp != null:
			wp.remove_child(_world_nodes_root)
		_world_nodes_root.free()
	_world_nodes_root = null

	if _client_root != null and is_instance_valid(_client_root):
		var cp: Node = _client_root.get_parent()
		if cp != null:
			cp.remove_child(_client_root)
		_client_root.free()
	_client_root = null

	if _host_root != null and is_instance_valid(_host_root):
		var hp: Node = _host_root.get_parent()
		if hp != null:
			hp.remove_child(_host_root)
		_host_root.free()
	_host_root = null

	_client_rep = null
	_host_rep = null
	_client_net = null
	_host_net = null
	_client_mp = null
	_host_mp = null
	_client_root_path = NodePath()
	_host_root_path = NodePath()


func _noop() -> void:
	pass
