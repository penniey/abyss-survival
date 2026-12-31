class_name BuildSystem
extends Node3D

## Hammer build mode, Valheim snap-socket placement, stability integration,
## 100%-refund dismantling, station-level queries, WorldState persistence,
## foliage exclusion syncing, and co-op network action handling.

signal piece_placed(piece_uid: String, piece_id: String, pos: Vector3, yaw_deg: float, owner_id: int)
signal piece_removed(piece_uid: String, refund_items: Array)
signal pieces_collapsed(piece_uids: Array)
signal build_mode_changed(active: bool, piece_id: String)
signal network_action_requested(action: String, payload: Dictionary)

const RECIPE_DB_PATH: String = "res://scripts/data/recipe_db.gd"
const MAX_COORD_ABS: float = 5000.0
const SAME_PIECE_OVERLAP_M: float = 0.45
const DIFF_PIECE_OVERLAP_M: float = 0.25

const GHOST_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform vec4 ghost_color : source_color = vec4(0.24, 0.84, 0.72, 1.0);
uniform float ghost_alpha : hint_range(0.0, 1.0) = 0.46;

void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 2.0);
	float pulse = 0.90 + 0.10 * sin(TIME * 4.5);
	ALBEDO = mix(ghost_color.rgb * 0.88, ghost_color.rgb * 1.25, rim) * pulse;
	ALPHA = clamp(ghost_alpha + rim * 0.28, 0.0, 0.88);
}
"""

const STATION_UPGRADES: Dictionary = {
	"workbench": ["chopping_block", "tanning_rack"],
	"forge": ["bellows", "aether_anvil"],
}

var world_gen: Variant = null
var foliage_gen: Variant = null
var light_budget: Variant = null
var world_state: WorldState = null
var recipe_db: Variant = null

var max_place_distance: float = 12.0
var snap_distance: float = 0.85
var snap_enabled: bool = true
var show_stability_overlay: bool = false

var _pieces: Dictionary = {} # piece_uid: String -> BuildPiece
var _build_mode: bool = false
var _selected_piece_id: String = ""
var _ghost_node: Node3D = null
var _ghost_mat: ShaderMaterial = null
var _ghost_shader: Shader = null
var _ghost_pos: Vector3 = Vector3.ZERO
var _ghost_yaw_deg: float = 0.0
var _ghost_snapped: bool = false
var _ghost_valid: bool = false
var _ghost_reason: String = ""
var _ghost_stability: float = 1.0
var _uid_counter: int = 0
var _owns_recipe_db: bool = false
var _network_callback: Callable = Callable()


func _exit_tree() -> void:
	_clear_ghost()
	if _owns_recipe_db and recipe_db is Node:
		var n: Node = recipe_db
		if is_instance_valid(n) and not n.is_inside_tree():
			n.free()
	recipe_db = null
	_owns_recipe_db = false


func setup(
	p_world_gen: Variant = null,
	p_foliage_gen: Variant = null,
	p_light_budget: Variant = null,
	p_recipe_db: Variant = null,
	p_world_state: WorldState = null
) -> void:
	world_gen = p_world_gen
	foliage_gen = p_foliage_gen
	light_budget = p_light_budget
	if p_recipe_db != null:
		set_recipe_db(p_recipe_db)
	if p_world_state != null:
		world_state = p_world_state


func set_recipe_db(p_recipe_db: Variant) -> void:
	if _owns_recipe_db and recipe_db is Node and recipe_db != p_recipe_db:
		var old_n: Node = recipe_db
		if is_instance_valid(old_n) and not old_n.is_inside_tree():
			old_n.free()
	_owns_recipe_db = false
	recipe_db = p_recipe_db


func set_network_callback(cb: Callable) -> void:
	_network_callback = cb


# ---------------------------------------------------------------------------
# Hammer build mode & ghost preview
# ---------------------------------------------------------------------------

func enter_build_mode(piece_id: String) -> bool:
	var clean_id: String = piece_id.strip_edges()
	if not BuildPiece.is_supported_piece(clean_id):
		return false
	_build_mode = true
	_selected_piece_id = clean_id
	_rebuild_ghost()
	build_mode_changed.emit(true, _selected_piece_id)
	return true


func exit_build_mode() -> void:
	if not _build_mode and _ghost_node == null:
		return
	_build_mode = false
	_selected_piece_id = ""
	_ghost_valid = false
	_ghost_snapped = false
	_ghost_reason = ""
	_clear_ghost()
	build_mode_changed.emit(false, "")


func is_in_build_mode() -> bool:
	return _build_mode


func get_selected_piece_id() -> String:
	return _selected_piece_id


func rotate_ghost(step_deg: float = 22.5) -> float:
	_ghost_yaw_deg = wrapf(_ghost_yaw_deg + step_deg, -180.0, 180.0)
	if _ghost_node != null and is_instance_valid(_ghost_node):
		_ghost_node.rotation_degrees.y = _ghost_yaw_deg
	return _ghost_yaw_deg


func update_ghost(
	cam_origin: Vector3,
	cam_dir: Vector3,
	player_pos: Vector3,
	inv: Variant = null,
	defeated_keys: Array = []
) -> Dictionary:
	if not _build_mode or _selected_piece_id.is_empty():
		return {
			"pos": _ghost_pos,
			"yaw_deg": _ghost_yaw_deg,
			"snapped": false,
			"valid": false,
			"reason": "not_in_build_mode",
			"stability": 0.0,
		}

	var raw_dir: Vector3 = cam_dir.normalized() if cam_dir.length_squared() > 1.0e-6 else Vector3.FORWARD
	var target_pos: Vector3 = _compute_aim_point(cam_origin, raw_dir, player_pos)
	var snapped: bool = false

	if snap_enabled and not _pieces.is_empty():
		var snap_res: Dictionary = _find_best_socket_snap(_selected_piece_id, target_pos, _ghost_yaw_deg)
		if bool(snap_res.get("snapped", false)):
			target_pos = snap_res["pos"]
			snapped = true

	var reason: String = ""
	var valid: bool = true

	if player_pos.distance_to(target_pos) > max_place_distance + 1.5:
		valid = false
		reason = "too_far"
	elif not _check_overlap_valid(_selected_piece_id, target_pos, _ghost_yaw_deg):
		valid = false
		reason = "blocked_overlap"

	var pred_stab: float = StabilitySolver.predict_piece_stability(
		_selected_piece_id,
		target_pos,
		_ghost_yaw_deg,
		_pieces,
		_get_height_callable()
	)
	if valid and pred_stab < StabilitySolver.COLLAPSE_THRESHOLD - StabilitySolver.COLLAPSE_EPS:
		valid = false
		reason = "no_support"

	if valid and (inv != null or not defeated_keys.is_empty()):
		var gate_reason: String = _validate_recipe_gate(_selected_piece_id, inv, defeated_keys)
		if not gate_reason.is_empty():
			valid = false
			reason = gate_reason

	_ghost_pos = target_pos
	_ghost_snapped = snapped
	_ghost_valid = valid
	_ghost_reason = reason
	_ghost_stability = pred_stab

	if _ghost_node != null and is_instance_valid(_ghost_node):
		if _ghost_node.is_inside_tree():
			_ghost_node.global_position = _ghost_pos
		else:
			_ghost_node.position = _ghost_pos
		_ghost_node.rotation_degrees.y = _ghost_yaw_deg
		_update_ghost_color(valid, pred_stab)

	return {
		"pos": _ghost_pos,
		"yaw_deg": _ghost_yaw_deg,
		"snapped": _ghost_snapped,
		"valid": _ghost_valid,
		"reason": _ghost_reason,
		"stability": _ghost_stability,
	}


# ---------------------------------------------------------------------------
# Placement, dismantling (100% refund), and persistence
# ---------------------------------------------------------------------------

func try_place_piece(
	piece_id: String,
	pos: Vector3,
	yaw_deg: float,
	owner_id: int,
	inv: Variant = null,
	defeated_keys: Array = [],
	ws: WorldState = null
) -> Dictionary:
	var clean_id: String = piece_id.strip_edges()
	if not BuildPiece.is_supported_piece(clean_id):
		return _place_fail("unknown_piece")
	if not _is_finite_vec3(pos) or not is_finite(yaw_deg):
		return _place_fail("invalid_transform")
	if absf(pos.x) > MAX_COORD_ABS or absf(pos.y) > MAX_COORD_ABS or absf(pos.z) > MAX_COORD_ABS:
		return _place_fail("out_of_bounds")

	if not _check_overlap_valid(clean_id, pos, yaw_deg):
		return _place_fail("blocked_overlap")

	var gate_reason: String = _validate_recipe_gate(clean_id, inv, defeated_keys)
	if not gate_reason.is_empty():
		return _place_fail(gate_reason)

	var pred_stab: float = StabilitySolver.predict_piece_stability(
		clean_id,
		pos,
		yaw_deg,
		_pieces,
		_get_height_callable()
	)
	if pred_stab < StabilitySolver.COLLAPSE_THRESHOLD - StabilitySolver.COLLAPSE_EPS:
		return _place_fail("no_support")

	var cost_map: Dictionary = _get_recipe_cost_map(clean_id)
	if inv != null and not cost_map.is_empty():
		if not inv.has_method("consume_items") or not bool(inv.call("consume_items", cost_map)):
			return _place_fail("missing_ingredients")

	var target_ws: WorldState = ws if ws != null else world_state
	var uid: String = _allocate_uid(owner_id, target_ws)
	var extra: Dictionary = {}
	if not cost_map.is_empty():
		extra["cost"] = _cost_map_to_array(cost_map)

	var piece: BuildPiece = _spawn_piece_internal(uid, clean_id, pos, yaw_deg, owner_id, pred_stab, extra)
	var collapsed: Array[String] = _recalc_and_collapse(target_ws, inv)

	if target_ws != null and _pieces.has(uid):
		target_ws.add_build_piece(uid, piece.to_data())
		if clean_id == "storage_chest" and not target_ws.chests.has(uid):
			target_ws.chests[uid] = []
		if clean_id == "waystone_portal" and not target_ws.portals.has(uid):
			target_ws.portals[uid] = {
				"tag": str(piece.extra.get("tag", "")),
				"pos": [pos.x, pos.y, pos.z],
				"yaw": yaw_deg,
			}

	piece_placed.emit(uid, clean_id, pos, yaw_deg, owner_id)
	_emit_network_action("build_place", {
		"piece_uid": uid,
		"piece_id": clean_id,
		"pos": [pos.x, pos.y, pos.z],
		"yaw_deg": yaw_deg,
		"owner_id": owner_id,
		"stability": piece.stability,
		"extra": extra,
	})

	return {
		"ok": true,
		"piece_uid": uid,
		"piece": piece,
		"reason": "",
		"stability": piece.stability,
		"collapsed": collapsed,
	}


## Dismantles a placed piece with 100% resource refund and collapses any newly unsupported pieces.
func try_dismantle(
	piece_uid: String,
	inv: Variant = null,
	ws: WorldState = null
) -> Dictionary:
	var uid: String = piece_uid.strip_edges()
	if not _pieces.has(uid):
		return {
			"ok": false,
			"piece_uid": uid,
			"reason": "not_found",
			"refund": [],
			"leftovers": [],
			"collapsed": [] as Array[String],
			"collapsed_refund": [],
		}

	var piece: BuildPiece = _pieces[uid]
	var refund: Array[Dictionary] = _get_piece_refund_list(piece)
	var leftovers: Array[Dictionary] = _grant_refund(refund, inv)
	var target_ws: WorldState = ws if ws != null else world_state

	_remove_piece_internal(uid, refund, target_ws)
	piece_removed.emit(uid, refund)
	_emit_network_action("build_remove", {"piece_uid": uid})

	var collapsed_refund: Array[Dictionary] = []
	var collapsed: Array[String] = _recalc_and_collapse(target_ws, inv, collapsed_refund)

	return {
		"ok": true,
		"piece_uid": uid,
		"reason": "",
		"refund": refund,
		"leftovers": leftovers,
		"collapsed": collapsed,
		"collapsed_refund": collapsed_refund,
	}


func load_from_world_state(ws: WorldState) -> int:
	clear_all_pieces()
	world_state = ws
	if ws == null:
		return 0

	var count: int = 0
	for raw_uid: Variant in ws.build_pieces.keys():
		var uid: String = str(raw_uid).strip_edges()
		if uid.is_empty():
			continue
		var entry_var: Variant = ws.build_pieces[raw_uid]
		if not (entry_var is Dictionary):
			continue
		var d: Dictionary = entry_var
		var pid: String = str(d.get("piece_id", "")).strip_edges()
		if not BuildPiece.is_supported_piece(pid):
			continue
		var pos: Vector3 = _parse_vec3(d.get("pos", [0.0, 0.0, 0.0]))
		var yaw_deg: float = WorldState.sanitize_finite_float(d.get("yaw_deg", 0.0), 0.0, -36000.0, 36000.0)
		var stab: float = WorldState.sanitize_finite_float(d.get("stability", 1.0), 1.0, 0.0, 1.0)
		var p_owner: int = WorldState.sanitize_int(d.get("owner_id", 0), 0)
		var extra: Dictionary = {}
		if d.has("extra") and d["extra"] is Dictionary:
			extra = (d["extra"] as Dictionary).duplicate(true)
		_spawn_piece_internal(uid, pid, pos, yaw_deg, p_owner, stab, extra)
		_bump_counter_from_uid(uid)
		count += 1

	# Only collapse on load when a height generator is attached; otherwise trust persisted stability.
	if world_gen != null:
		StabilitySolver.recalculate_stability(_pieces, _get_height_callable())
		_refresh_stability_overlay()
	return count


## Applies an incoming co-op action (matches NetManager KNOWN_ACTIONS "build_place"/"build_remove"
## plus repair/interact/extra sync). Safe against malformed payloads.
func register_network_action(action: String, payload: Dictionary) -> Dictionary:
	var clean_action: String = action.strip_edges().to_lower()
	match clean_action:
		"build_place":
			var uid: String = str(payload.get("piece_uid", "")).strip_edges()
			var pid: String = str(payload.get("piece_id", "")).strip_edges()
			if uid.is_empty() or not BuildPiece.is_supported_piece(pid):
				return {"ok": false, "reason": "invalid_payload"}
			if _pieces.has(uid):
				return {"ok": true, "piece_uid": uid, "duplicate": true}
			var pos: Vector3 = _parse_vec3(payload.get("pos", [0.0, 0.0, 0.0]))
			if not _is_finite_vec3(pos):
				return {"ok": false, "reason": "invalid_pos"}
			var yaw_deg: float = WorldState.sanitize_finite_float(payload.get("yaw_deg", 0.0), 0.0, -36000.0, 36000.0)
			var stab: float = WorldState.sanitize_finite_float(payload.get("stability", 1.0), 1.0, 0.0, 1.0)
			var p_owner: int = WorldState.sanitize_int(payload.get("owner_id", 0), 0)
			var extra: Dictionary = {}
			if payload.has("extra") and payload["extra"] is Dictionary:
				extra = (payload["extra"] as Dictionary).duplicate(true)
			var piece: BuildPiece = _spawn_piece_internal(uid, pid, pos, yaw_deg, p_owner, stab, extra)
			_bump_counter_from_uid(uid)
			if world_state != null:
				world_state.add_build_piece(uid, piece.to_data())
			if world_gen != null:
				StabilitySolver.recalculate_stability(_pieces, _get_height_callable())
				_refresh_stability_overlay()
			piece_placed.emit(uid, pid, pos, yaw_deg, p_owner)
			return {"ok": true, "piece_uid": uid, "piece": piece}

		"build_remove":
			var uid: String = str(payload.get("piece_uid", "")).strip_edges()
			if uid.is_empty() or not _pieces.has(uid):
				return {"ok": false, "reason": "not_found"}
			var piece: BuildPiece = _pieces[uid]
			var refund: Array[Dictionary] = _get_piece_refund_list(piece)
			_remove_piece_internal(uid, refund, world_state)
			piece_removed.emit(uid, refund)
			var collapsed: Array[String] = _recalc_and_collapse(world_state, null)
			return {"ok": true, "piece_uid": uid, "collapsed": collapsed}

		"build_repair":
			var uid: String = str(payload.get("piece_uid", "")).strip_edges()
			if not _pieces.has(uid):
				return {"ok": false, "reason": "not_found"}
			var amt: float = maxf(0.0, WorldState.sanitize_finite_float(payload.get("amount", 0.0), 0.0, 0.0, 10000.0))
			var new_hp: float = (_pieces[uid] as BuildPiece).repair(amt)
			if world_state != null:
				world_state.add_build_piece(uid, (_pieces[uid] as BuildPiece).to_data())
			return {"ok": true, "piece_uid": uid, "hp": new_hp}

		"build_interact":
			var uid: String = str(payload.get("piece_uid", "")).strip_edges()
			if not _pieces.has(uid):
				return {"ok": false, "reason": "not_found"}
			var res: Dictionary = (_pieces[uid] as BuildPiece).interact(null)
			if world_state != null:
				world_state.add_build_piece(uid, (_pieces[uid] as BuildPiece).to_data())
			return res

		"build_set_extra":
			var uid: String = str(payload.get("piece_uid", "")).strip_edges()
			if not _pieces.has(uid):
				return {"ok": false, "reason": "not_found"}
			var piece: BuildPiece = _pieces[uid]
			if payload.has("extra") and payload["extra"] is Dictionary:
				var incoming: Dictionary = payload["extra"]
				for k: Variant in incoming.keys():
					piece.extra[str(k)] = incoming[k]
				if world_state != null:
					world_state.add_build_piece(uid, piece.to_data())
				return {"ok": true, "piece_uid": uid}
			return {"ok": false, "reason": "missing_extra"}

		_:
			return {"ok": false, "reason": "unsupported_action"}


# ---------------------------------------------------------------------------
# Queries
# ---------------------------------------------------------------------------

func get_all_pieces() -> Dictionary:
	return _pieces.duplicate()


func get_piece(piece_uid: String) -> BuildPiece:
	if _pieces.has(piece_uid):
		var bp: Variant = _pieces[piece_uid]
		if bp is BuildPiece and is_instance_valid(bp):
			return bp as BuildPiece
	return null


func get_piece_count() -> int:
	return _pieces.size()


func is_sheltered(pos: Vector3) -> bool:
	var space_state: PhysicsDirectSpaceState3D = null
	if is_inside_tree() and get_world_3d() != null:
		space_state = get_world_3d().direct_space_state
	return StabilitySolver.is_sheltered(pos, _pieces, space_state)


## Returns effective station level near `pos` (0 = absent, 1 = base, 2..3 = with upgrade pieces).
func has_station_near(pos: Vector3, station_name: String, radius: float = 8.0) -> int:
	var target: String = station_name.strip_edges().to_lower()
	if target == "hand":
		return 1
	if target == "artisan_bench":
		target = "artisan"
	if target.is_empty():
		return 0

	var r_sq: float = maxf(0.0, radius) * maxf(0.0, radius)
	var upgrade_ids: Array = STATION_UPGRADES.get(target, [])
	var best_level: int = 0

	for raw_uid: Variant in _pieces.keys():
		var bp: BuildPiece = _pieces[raw_uid]
		if not is_instance_valid(bp):
			continue
		if bp.station_kind != target:
			continue
		var st_pos: Vector3 = bp.global_position if bp.is_inside_tree() else bp.position
		if st_pos.distance_squared_to(pos) > r_sq:
			continue

		var level: int = 1
		if not upgrade_ids.is_empty():
			var found_upgrades: Dictionary = {}
			for upg_uid: Variant in _pieces.keys():
				var upg_bp: BuildPiece = _pieces[upg_uid]
				if not is_instance_valid(upg_bp):
					continue
				if not upgrade_ids.has(upg_bp.piece_id):
					continue
				var upg_pos: Vector3 = upg_bp.global_position if upg_bp.is_inside_tree() else upg_bp.position
				if st_pos.distance_squared_to(upg_pos) <= r_sq or pos.distance_squared_to(upg_pos) <= r_sq:
					found_upgrades[upg_bp.piece_id] = true
			level += found_upgrades.size()

		if level > best_level:
			best_level = level

	return best_level


func get_nearby_comfort_items(pos: Vector3, radius: float = 10.0) -> Array[String]:
	var r_sq: float = maxf(0.0, radius) * maxf(0.0, radius)
	var seen: Dictionary = {}
	var out: Array[String] = []
	for raw_uid: Variant in _pieces.keys():
		var bp: BuildPiece = _pieces[raw_uid]
		if not is_instance_valid(bp) or bp.comfort_value <= 0:
			continue
		if bp.is_light and not bp.is_lit:
			continue
		var bp_pos: Vector3 = bp.global_position if bp.is_inside_tree() else bp.position
		if bp_pos.distance_squared_to(pos) <= r_sq and not seen.has(bp.piece_id):
			seen[bp.piece_id] = true
			out.append(bp.piece_id)
	return out


func has_lit_fire_near(pos: Vector3, radius: float = 8.0) -> bool:
	var r_sq: float = maxf(0.0, radius) * maxf(0.0, radius)
	for raw_uid: Variant in _pieces.keys():
		var bp: BuildPiece = _pieces[raw_uid]
		if not is_instance_valid(bp):
			continue
		if not bp.is_light or not bp.is_lit:
			continue
		if bp.piece_id == "wall_torch":
			continue
		var bp_pos: Vector3 = bp.global_position if bp.is_inside_tree() else bp.position
		if bp_pos.distance_squared_to(pos) <= r_sq:
			return true
	return false


func set_stability_overlay(enabled: bool) -> void:
	show_stability_overlay = enabled
	_refresh_stability_overlay()


func recalculate_all_stability() -> Array[String]:
	return _recalc_and_collapse(world_state, null)


func clear_all_pieces() -> void:
	var uids: Array = _pieces.keys()
	for raw_uid: Variant in uids:
		var bp: BuildPiece = _pieces[raw_uid]
		if is_instance_valid(bp):
			_unregister_piece_lights(bp)
			if bp.get_parent() == self:
				remove_child(bp)
			bp.free()
	_pieces.clear()


# ---------------------------------------------------------------------------
# Internal helpers
# ---------------------------------------------------------------------------

func _spawn_piece_internal(
	uid: String,
	piece_id: String,
	pos: Vector3,
	yaw_deg: float,
	owner_id: int,
	stab: float,
	extra: Dictionary
) -> BuildPiece:
	var piece := BuildPiece.new()
	piece.configure(uid, piece_id, owner_id, stab, extra, true, true)
	add_child(piece)
	if piece.is_inside_tree():
		piece.global_position = pos
	else:
		piece.position = pos
	piece.rotation_degrees.y = yaw_deg
	_pieces[uid] = piece

	piece.piece_destroyed.connect(_on_piece_destroyed_signal)

	if foliage_gen != null and is_instance_valid(foliage_gen) and foliage_gen.has_method("add_build_exclusion"):
		foliage_gen.call("add_build_exclusion", pos, piece.exclusion_radius)

	if light_budget != null and is_instance_valid(light_budget) and light_budget.has_method("register_light"):
		for l: OmniLight3D in piece.get_lights():
			light_budget.call("register_light", l, 2, false)

	if show_stability_overlay:
		piece.set_stability_visual(true, StabilitySolver.get_stability_color(piece.stability))

	return piece


func _remove_piece_internal(uid: String, refund: Array, target_ws: WorldState) -> void:
	if not _pieces.has(uid):
		return
	var piece: BuildPiece = _pieces[uid]
	_pieces.erase(uid)
	if target_ws != null:
		target_ws.remove_build_piece(uid)
	if is_instance_valid(piece):
		if piece.piece_destroyed.is_connected(_on_piece_destroyed_signal):
			piece.piece_destroyed.disconnect(_on_piece_destroyed_signal)
		_unregister_piece_lights(piece)
		piece.collapse(refund)
		if not piece.is_inside_tree():
			piece.free()


func _on_piece_destroyed_signal(destroyed_uid: String, refund_items: Array) -> void:
	if not _pieces.has(destroyed_uid):
		return
	var piece: BuildPiece = _pieces[destroyed_uid]
	_pieces.erase(destroyed_uid)
	if world_state != null:
		world_state.remove_build_piece(destroyed_uid)
	if is_instance_valid(piece):
		_unregister_piece_lights(piece)
	piece_removed.emit(destroyed_uid, refund_items)
	_recalc_and_collapse(world_state, null)


func _recalc_and_collapse(
	target_ws: WorldState,
	inv: Variant,
	out_collapsed_refund: Array = []
) -> Array[String]:
	var collapsed: Array[String] = StabilitySolver.recalculate_stability(_pieces, _get_height_callable())
	if not collapsed.is_empty():
		var actually_collapsed: Array[String] = []
		for cuid: String in collapsed:
			if not _pieces.has(cuid):
				continue
			var c_piece: BuildPiece = _pieces[cuid]
			var c_refund: Array[Dictionary] = _get_piece_refund_list(c_piece)
			if inv != null:
				_grant_refund(c_refund, inv)
			for entry: Dictionary in c_refund:
				out_collapsed_refund.append(entry)
			_remove_piece_internal(cuid, c_refund, target_ws)
			piece_removed.emit(cuid, c_refund)
			actually_collapsed.append(cuid)
		if not actually_collapsed.is_empty():
			pieces_collapsed.emit(actually_collapsed)
		collapsed = actually_collapsed

	_refresh_stability_overlay()
	return collapsed


func _refresh_stability_overlay() -> void:
	for raw_uid: Variant in _pieces.keys():
		var bp: BuildPiece = _pieces[raw_uid]
		if is_instance_valid(bp):
			bp.set_stability_visual(show_stability_overlay, StabilitySolver.get_stability_color(bp.stability))


func _unregister_piece_lights(piece: BuildPiece) -> void:
	if light_budget == null or not is_instance_valid(light_budget) or not light_budget.has_method("unregister_light"):
		return
	for l: OmniLight3D in piece.get_lights():
		light_budget.call("unregister_light", l)


func _compute_aim_point(cam_origin: Vector3, cam_dir: Vector3, player_pos: Vector3) -> Vector3:
	if is_inside_tree() and get_world_3d() != null:
		var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space_state != null:
			var query := PhysicsRayQueryParameters3D.create(cam_origin, cam_origin + cam_dir * (max_place_distance + 6.0))
			var hit: Dictionary = space_state.intersect_ray(query)
			if not hit.is_empty():
				var hp: Vector3 = hit["position"]
				return _clamp_to_range(hp, player_pos)

	# Headless / open-air fallback: march ray onto terrain height or y=0 plane.
	var height_fn: Callable = _get_height_callable()
	var step_m: float = 0.5
	var max_t: float = max_place_distance + 6.0
	var prev_p: Vector3 = cam_origin
	var t: float = 0.5
	while t <= max_t:
		var p: Vector3 = cam_origin + cam_dir * t
		var ground_y: float = float(height_fn.call(p.x, p.z)) if height_fn.is_valid() else 0.0
		if p.y <= ground_y:
			var denom: float = (prev_p.y - p.y)
			var frac: float = clampf((prev_p.y - ground_y) / maxf(denom, 1.0e-5), 0.0, 1.0)
			var exact: Vector3 = prev_p.lerp(p, frac)
			exact.y = float(height_fn.call(exact.x, exact.z)) if height_fn.is_valid() else 0.0
			return _clamp_to_range(exact, player_pos)
		prev_p = p
		t += step_m

	var flat: Vector3 = cam_origin + cam_dir * minf(6.0, max_place_distance)
	flat = _clamp_to_range(flat, player_pos)
	if height_fn.is_valid():
		flat.y = float(height_fn.call(flat.x, flat.z))
	return flat


func _clamp_to_range(pt: Vector3, player_pos: Vector3) -> Vector3:
	var offset: Vector3 = pt - player_pos
	var dist: float = offset.length()
	if dist > max_place_distance and dist > 1.0e-5:
		return player_pos + offset.normalized() * max_place_distance
	return pt


func _find_best_socket_snap(piece_id: String, raw_pos: Vector3, yaw_deg: float) -> Dictionary:
	var spec: Dictionary = BuildPiece.get_piece_spec(piece_id)
	var local_sockets: Array = spec.get("snap_sockets", [])
	if local_sockets.is_empty():
		return {"snapped": false, "pos": raw_pos}

	var basis_y := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var best_dist_sq: float = snap_distance * snap_distance
	var best_pos: Vector3 = raw_pos
	var found: bool = false

	var search_rad_sq: float = (snap_distance + 4.5) * (snap_distance + 4.5)
	for raw_uid: Variant in _pieces.keys():
		var nb: BuildPiece = _pieces[raw_uid]
		if not is_instance_valid(nb):
			continue
		var nb_pos: Vector3 = nb.global_position if nb.is_inside_tree() else nb.position
		if nb_pos.distance_squared_to(raw_pos) > search_rad_sq:
			continue
		var nb_sockets: Array[Vector3] = nb.get_world_snap_sockets()
		for ws_pt: Vector3 in nb_sockets:
			for ls_var: Variant in local_sockets:
				if not (ls_var is Vector3):
					continue
				var cand_pos: Vector3 = ws_pt - (basis_y * (ls_var as Vector3))
				var d_sq: float = cand_pos.distance_squared_to(raw_pos)
				if d_sq < best_dist_sq:
					# Avoid collapsing onto the exact same piece slot when snapping identical types.
					if _check_overlap_valid(piece_id, cand_pos, yaw_deg):
						best_dist_sq = d_sq
						best_pos = cand_pos
						found = true

	return {"snapped": found, "pos": best_pos}


func _check_overlap_valid(piece_id: String, pos: Vector3, yaw_deg: float) -> bool:
	var spec: Dictionary = BuildPiece.get_piece_spec(piece_id)
	var bcenter: Vector3 = spec.get("bounds_center", Vector3.ZERO)
	var cand_center: Vector3 = pos + Basis(Vector3.UP, deg_to_rad(yaw_deg)) * bcenter
	var same_sq: float = SAME_PIECE_OVERLAP_M * SAME_PIECE_OVERLAP_M
	var diff_sq: float = DIFF_PIECE_OVERLAP_M * DIFF_PIECE_OVERLAP_M

	for raw_uid: Variant in _pieces.keys():
		var bp: BuildPiece = _pieces[raw_uid]
		if not is_instance_valid(bp):
			continue
		var other_center: Vector3 = bp.get_world_center()
		var d_sq: float = cand_center.distance_squared_to(other_center)
		if bp.piece_id == piece_id and d_sq < same_sq:
			return false
		if d_sq < diff_sq:
			return false
	return true


func _validate_recipe_gate(piece_id: String, inv: Variant, defeated_keys: Array) -> String:
	var rec: Dictionary = _get_recipe_by_piece(piece_id)
	if rec.is_empty():
		return ""
	var req_keys: Variant = rec.get("boss_keys_required", [])
	if req_keys is Array:
		for bk: Variant in (req_keys as Array):
			var key_id: String = str(bk).strip_edges()
			if not key_id.is_empty() and not defeated_keys.has(key_id):
				return "boss_key:%s" % key_id
	if inv != null:
		var cost_map: Dictionary = _get_recipe_cost_map(piece_id)
		if not cost_map.is_empty() and inv.has_method("has_items"):
			if not bool(inv.call("has_items", cost_map)):
				return "missing_ingredients"
	return ""


func _get_recipe_db() -> Variant:
	if recipe_db != null and is_instance_valid(recipe_db):
		return recipe_db
	_owns_recipe_db = false
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var st: SceneTree = ml
		if st.root != null:
			var auto: Node = st.root.get_node_or_null(Contracts.AUTOLOAD_RECIPES)
			if auto == null:
				auto = st.root.get_node_or_null("Recipes")
			if auto != null:
				recipe_db = auto
				return recipe_db
	if ResourceLoader.exists(RECIPE_DB_PATH):
		var scr: Resource = load(RECIPE_DB_PATH)
		if scr is GDScript:
			var inst: Variant = (scr as GDScript).new()
			if inst != null:
				if inst.has_method("ensure_loaded"):
					inst.call("ensure_loaded")
				recipe_db = inst
				_owns_recipe_db = inst is Node
				return recipe_db
	return null


func _get_recipe_by_piece(piece_id: String) -> Dictionary:
	var db: Variant = _get_recipe_db()
	if db != null and db.has_method("get_recipe_by_piece_id"):
		var raw: Variant = db.call("get_recipe_by_piece_id", piece_id)
		if raw is Dictionary:
			return raw as Dictionary
	return {}


func _get_recipe_cost_map(piece_id: String) -> Dictionary:
	var rec: Dictionary = _get_recipe_by_piece(piece_id)
	var out: Dictionary = {}
	var ings: Variant = rec.get("ingredients", [])
	if ings is Array:
		for item: Variant in (ings as Array):
			if item is Dictionary:
				var d: Dictionary = item
				var iid: String = str(d.get("id", "")).strip_edges()
				var cnt: int = int(d.get("count", 0))
				if not iid.is_empty() and cnt > 0:
					out[iid] = int(out.get(iid, 0)) + cnt
	return out


func _cost_map_to_array(cost_map: Dictionary) -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for k: Variant in cost_map.keys():
		var cnt: int = int(cost_map[k])
		if cnt > 0:
			arr.append({"id": str(k), "count": cnt})
	return arr


func _get_piece_refund_list(piece: BuildPiece) -> Array[Dictionary]:
	var refund: Array[Dictionary] = piece.get_refund_items()
	if not refund.is_empty():
		return refund
	return _cost_map_to_array(_get_recipe_cost_map(piece.piece_id))


func _grant_refund(refund: Array[Dictionary], inv: Variant) -> Array[Dictionary]:
	var leftovers: Array[Dictionary] = []
	if inv == null or not inv.has_method("add_item"):
		return leftovers
	for entry: Dictionary in refund:
		var iid: String = str(entry.get("id", "")).strip_edges()
		var cnt: int = int(entry.get("count", 0))
		if iid.is_empty() or cnt <= 0:
			continue
		var rem: int = int(inv.call("add_item", iid, cnt))
		if rem > 0:
			leftovers.append({"id": iid, "count": rem})
	return leftovers


func _get_height_callable() -> Callable:
	if world_gen != null and is_instance_valid(world_gen) and world_gen.has_method("sample_height"):
		return Callable(world_gen, "sample_height")
	return Callable()


func _rebuild_ghost() -> void:
	_clear_ghost()
	if _selected_piece_id.is_empty():
		return
	if _ghost_shader == null:
		_ghost_shader = Shader.new()
		_ghost_shader.code = GHOST_SHADER_CODE
	if _ghost_mat == null:
		_ghost_mat = ShaderMaterial.new()
		_ghost_mat.shader = _ghost_shader
		_ghost_mat.next_pass = null
	_ghost_node = BuildPiece.build_ghost_visual(_selected_piece_id, _ghost_mat)
	_ghost_node.rotation_degrees.y = _ghost_yaw_deg
	add_child(_ghost_node)


func _clear_ghost() -> void:
	if _ghost_node != null and is_instance_valid(_ghost_node):
		if _ghost_node.get_parent() == self:
			remove_child(_ghost_node)
		_ghost_node.free()
	_ghost_node = null


func _update_ghost_color(valid: bool, pred_stab: float) -> void:
	if _ghost_mat == null:
		return
	var col: Color = StabilitySolver.get_stability_color(pred_stab) if valid else Color(0.88, 0.20, 0.18, 1.0)
	_ghost_mat.set_shader_parameter("ghost_color", col)
	_ghost_mat.set_shader_parameter("ghost_alpha", 0.44 if valid else 0.52)


func _allocate_uid(owner_id: int, target_ws: WorldState) -> String:
	while true:
		_uid_counter += 1
		var cand: String = "bp_%d_%d" % [owner_id, _uid_counter]
		var taken: bool = _pieces.has(cand) or (target_ws != null and target_ws.build_pieces.has(cand))
		if not taken:
			return cand
	return "bp_%d_%d" % [owner_id, _uid_counter]


func _bump_counter_from_uid(uid: String) -> void:
	var parts: PackedStringArray = uid.split("_")
	if parts.size() >= 3 and parts[parts.size() - 1].is_valid_int():
		var num: int = parts[parts.size() - 1].to_int()
		if num > _uid_counter:
			_uid_counter = num


func _emit_network_action(action: String, payload: Dictionary) -> void:
	network_action_requested.emit(action, payload)
	if _network_callback.is_valid():
		_network_callback.call(action, payload)


func _parse_vec3(raw: Variant) -> Vector3:
	if raw is Vector3:
		return raw as Vector3
	if raw is Array:
		var arr: Array = raw
		if arr.size() >= 3:
			return Vector3(
				WorldState.sanitize_finite_float(arr[0], 0.0, -MAX_COORD_ABS, MAX_COORD_ABS),
				WorldState.sanitize_finite_float(arr[1], 0.0, -MAX_COORD_ABS, MAX_COORD_ABS),
				WorldState.sanitize_finite_float(arr[2], 0.0, -MAX_COORD_ABS, MAX_COORD_ABS)
			)
	return Vector3.ZERO


func _is_finite_vec3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _place_fail(reason: String) -> Dictionary:
	return {
		"ok": false,
		"piece_uid": "",
		"piece": null,
		"reason": reason,
		"stability": 0.0,
		"collapsed": [] as Array[String],
	}
