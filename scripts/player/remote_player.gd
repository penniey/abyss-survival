class_name RemotePlayer
extends Node3D

## Co-op visual proxy for connected remote peers (2-8 players).
## Smoothly interpolates ENet state snapshots, syncs equipped gear/lantern/glider/dye,
## renders a crisp floating Label3D nametag, and cleans up safely on disconnect.

const INTERP_RATE: float = 14.0
const ROT_INTERP_RATE: float = 16.0
const TELEPORT_SNAP_DIST: float = 18.0
const MAX_EXTRAPOLATION_S: float = 0.15
const NAMETAG_HEIGHT_M: float = 2.28

var peer_id: int = 0
var display_name: String = "Explorer"
var rig: PlayerRig = null
var nametag: Label3D = null

var current_hp: float = 100.0
var max_hp: float = 100.0

var _target_pos: Vector3 = Vector3.ZERO
var _target_vel: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _flight_state: String = "ground"
var _pitch: float = 0.0
var _bank: float = 0.0
var _combat_state: String = "idle"
var _attack_key: String = ""
var _is_blocking: bool = false
var _is_sliding: bool = false
var _glider_tier: int = 1
var _glider_deployed: bool = false
var _lantern_tier: int = 1
var _weapon_id: String = "copper_sword"
var _shield_id: String = "wood_buckler"
var _time_since_snapshot: float = 0.0
var _has_snapshot: bool = false
var _is_setup: bool = false
var _cleaned_up: bool = false
var _cloth_color: Color = Color(0.24, 0.44, 0.68, 1.0)


func _init() -> void:
	add_to_group(Contracts.GRP_REMOTE)


func _ready() -> void:
	if not is_in_group(Contracts.GRP_REMOTE):
		add_to_group(Contracts.GRP_REMOTE)
	_ensure_nodes()


func _process(delta: float) -> void:
	if _cleaned_up:
		return
	step_interpolation(delta)


func setup(p_peer_id: int, info: Dictionary = {}) -> void:
	peer_id = p_peer_id
	_cleaned_up = false
	_ensure_nodes()

	var raw_name: String = str(info.get("name", "Explorer %d" % p_peer_id)).strip_edges()
	display_name = raw_name.left(24) if not raw_name.is_empty() else "Explorer %d" % p_peer_id
	if nametag != null:
		nametag.text = display_name

	# Apply custom dye dictionary if valid, otherwise assign distinct peer palette.
	var pal: Dictionary = PlayerRig.get_palette_for_peer(p_peer_id)
	if info.get("dye") is Dictionary:
		var custom: Dictionary = info["dye"] as Dictionary
		pal["cloth"] = _parse_color(custom.get("cloth"), pal["cloth"] as Color)
		pal["cream"] = _parse_color(custom.get("cream"), pal["cream"] as Color)
		pal["leather"] = _parse_color(custom.get("leather"), pal["leather"] as Color)
		pal["steel"] = _parse_color(custom.get("steel"), pal["steel"] as Color)
	_apply_dye_dict(pal)

	if info.has("pos"):
		var start_pos: Vector3 = _parse_vec3(info["pos"], global_position)
		if start_pos.is_finite():
			global_position = start_pos
			_target_pos = start_pos
			_has_snapshot = true

	if info.has("weapon_id"):
		_weapon_id = str(info["weapon_id"])
	if info.has("shield_id"):
		_shield_id = str(info["shield_id"])
	if info.has("lantern_tier"):
		_lantern_tier = clampi(int(info["lantern_tier"]), 0, 3)
	if info.has("glider_tier"):
		_glider_tier = clampi(int(info["glider_tier"]), 0, 3)

	if rig != null:
		rig.set_equipped_weapon_visual(_weapon_id)
		rig.set_equipped_shield_visual(_shield_id)
		rig.set_hip_lantern(_lantern_tier)
		rig.set_glider_visual(_glider_tier, _glider_deployed)
	_is_setup = true


func set_light_budget_manager(mgr: Node) -> void:
	_ensure_nodes()
	if rig != null:
		rig.set_light_budget_manager(mgr, 2)


func push_snapshot(state: Dictionary) -> void:
	if _cleaned_up or state.is_empty():
		return
	_ensure_nodes()

	if state.has("pos"):
		var next_pos: Vector3 = _parse_vec3(state["pos"], _target_pos)
		if next_pos.is_finite():
			if not _has_snapshot or global_position.distance_to(next_pos) > TELEPORT_SNAP_DIST:
				global_position = next_pos
			_target_pos = next_pos
			_has_snapshot = true

	if state.has("vel"):
		var next_vel: Vector3 = _parse_vec3(state["vel"], _target_vel)
		if next_vel.is_finite():
			_target_vel = next_vel.limit_length(85.0)

	if state.has("yaw") or state.has("yaw_rad"):
		var raw_yaw: Variant = state.get("yaw", state.get("yaw_rad", _target_yaw))
		if raw_yaw is float or raw_yaw is int:
			var yf: float = float(raw_yaw)
			if is_finite(yf):
				_target_yaw = yf

	if state.has("flight_state"):
		_flight_state = str(state["flight_state"]).left(24)
	if state.has("pitch") and (state["pitch"] is float or state["pitch"] is int):
		var pf: float = float(state["pitch"])
		if is_finite(pf):
			_pitch = clampf(pf, -1.5, 1.5)
	if state.has("bank") and (state["bank"] is float or state["bank"] is int):
		var bf: float = float(state["bank"])
		if is_finite(bf):
			_bank = clampf(bf, -1.5, 1.5)
	if state.has("combat_state"):
		_combat_state = str(state["combat_state"]).left(24)
	if state.has("attack_key"):
		_attack_key = str(state["attack_key"]).left(32)
	if state.has("is_blocking"):
		_is_blocking = bool(state["is_blocking"])
	if state.has("is_sliding"):
		_is_sliding = bool(state["is_sliding"])

	if state.has("hp") and (state["hp"] is float or state["hp"] is int):
		var hpf: float = float(state["hp"])
		if is_finite(hpf):
			current_hp = maxf(0.0, hpf)
	if state.has("max_hp") and (state["max_hp"] is float or state["max_hp"] is int):
		var mhpf: float = float(state["max_hp"])
		if is_finite(mhpf) and mhpf > 0.0:
			max_hp = mhpf

	if state.has("name"):
		var next_name: String = str(state["name"]).strip_edges().left(24)
		if not next_name.is_empty() and next_name != display_name:
			display_name = next_name
			if nametag != null:
				nametag.text = display_name

	if state.get("dye") is Dictionary:
		var pal: Dictionary = PlayerRig.get_palette_for_peer(peer_id)
		var custom: Dictionary = state["dye"] as Dictionary
		pal["cloth"] = _parse_color(custom.get("cloth"), pal["cloth"] as Color)
		pal["cream"] = _parse_color(custom.get("cream"), pal["cream"] as Color)
		pal["leather"] = _parse_color(custom.get("leather"), pal["leather"] as Color)
		pal["steel"] = _parse_color(custom.get("steel"), pal["steel"] as Color)
		_apply_dye_dict(pal)

	# Sync gear visuals only when changed.
	if state.has("weapon_id"):
		var next_wpn: String = str(state["weapon_id"]).left(48)
		if next_wpn != _weapon_id:
			_weapon_id = next_wpn
			rig.set_equipped_weapon_visual(_weapon_id)

	if state.has("shield_id"):
		var next_sh: String = str(state["shield_id"]).left(48)
		if next_sh != _shield_id:
			_shield_id = next_sh
			rig.set_equipped_shield_visual(_shield_id)

	var gear_glider_dirty: bool = false
	if state.has("glider_tier"):
		var next_gt: int = clampi(int(state["glider_tier"]), 0, 3)
		if next_gt != _glider_tier:
			_glider_tier = next_gt
			gear_glider_dirty = true
	if state.has("glider_deployed"):
		var next_gd: bool = bool(state["glider_deployed"])
		if next_gd != _glider_deployed:
			_glider_deployed = next_gd
			gear_glider_dirty = true
	if gear_glider_dirty:
		rig.set_glider_visual(_glider_tier, _glider_deployed)

	if state.has("lantern_tier"):
		var next_lt: int = clampi(int(state["lantern_tier"]), 0, 3)
		if next_lt != _lantern_tier:
			_lantern_tier = next_lt
			rig.set_hip_lantern(_lantern_tier)

	_time_since_snapshot = 0.0


func step_interpolation(delta: float) -> void:
	if _cleaned_up:
		return
	_ensure_nodes()
	var dt: float = maxf(delta, 0.0)
	_time_since_snapshot += dt

	if _has_snapshot:
		var lead_t: float = minf(_time_since_snapshot, MAX_EXTRAPOLATION_S)
		var goal_pos: Vector3 = _target_pos + _target_vel * lead_t
		if global_position.distance_to(goal_pos) > TELEPORT_SNAP_DIST:
			global_position = goal_pos
		else:
			var pos_alpha: float = 1.0 if dt <= 0.0 else (1.0 - exp(-INTERP_RATE * dt))
			global_position = global_position.lerp(goal_pos, pos_alpha)

		var rot_alpha: float = 1.0 if dt <= 0.0 else (1.0 - exp(-ROT_INTERP_RATE * dt))
		rotation.y = lerp_angle(rotation.y, _target_yaw, rot_alpha)

	var horiz_speed: float = Vector2(_target_vel.x, _target_vel.z).length()
	if rig != null:
		rig.update_pose(
			dt,
			horiz_speed,
			_flight_state,
			_pitch,
			_bank,
			_combat_state,
			_attack_key,
			_is_blocking,
			_is_sliding
		)


func get_target_position() -> Vector3:
	return _target_pos


func get_display_name() -> String:
	return display_name


func is_cleaned_up() -> bool:
	return _cleaned_up


func cleanup() -> void:
	if _cleaned_up:
		return
	_cleaned_up = true
	if is_in_group(Contracts.GRP_REMOTE):
		remove_from_group(Contracts.GRP_REMOTE)
	if rig != null and is_instance_valid(rig):
		rig.cleanup()
	if is_inside_tree():
		queue_free()


# --- Internal helpers ---

func _ensure_nodes() -> void:
	if rig == null or not is_instance_valid(rig):
		rig = PlayerRig.new()
		rig.name = "PlayerRig"
		add_child(rig)
		rig.ensure_built()
		rig.set_light_budget_manager(null, 2)
		if not _is_setup:
			rig.set_player_dye(
				PlayerRig.get_palette_for_peer(peer_id)["cloth"] as Color,
				PlayerRig.get_palette_for_peer(peer_id)["cream"] as Color,
				PlayerRig.get_palette_for_peer(peer_id)["leather"] as Color,
				PlayerRig.get_palette_for_peer(peer_id)["steel"] as Color
			)
	if nametag == null or not is_instance_valid(nametag):
		nametag = Label3D.new()
		nametag.name = "Nametag"
		nametag.position = Vector3(0.0, NAMETAG_HEIGHT_M, 0.0)
		nametag.text = display_name
		nametag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		nametag.no_depth_test = true
		nametag.fixed_size = false
		nametag.font_size = 34
		nametag.pixel_size = 0.0065
		nametag.modulate = _cloth_color.lerp(Color(0.95, 0.96, 0.98, 1.0), 0.55)
		nametag.outline_size = 6
		nametag.outline_modulate = Color(0.06, 0.09, 0.16, 0.85)
		add_child(nametag)


func _apply_dye_dict(pal: Dictionary) -> void:
	var cloth: Color = pal.get("cloth", Color(0.24, 0.44, 0.68, 1.0)) as Color
	var cream: Color = pal.get("cream", Color(0.84, 0.80, 0.71, 1.0)) as Color
	var leather: Color = pal.get("leather", Color(0.42, 0.28, 0.19, 1.0)) as Color
	var steel: Color = pal.get("steel", Color(0.68, 0.74, 0.82, 1.0)) as Color
	_cloth_color = cloth
	if rig != null:
		rig.set_player_dye(cloth, cream, leather, steel)
	if nametag != null:
		nametag.modulate = cloth.lerp(Color(0.95, 0.96, 0.98, 1.0), 0.55)


static func _parse_vec3(raw: Variant, fallback: Vector3) -> Vector3:
	if raw is Vector3:
		return raw as Vector3
	if raw is Array:
		var arr: Array = raw as Array
		if arr.size() >= 3 and _is_num(arr[0]) and _is_num(arr[1]) and _is_num(arr[2]):
			return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return fallback


static func _parse_color(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw as Color
	if raw is String:
		var s: String = raw as String
		if Color.html_is_valid(s):
			return Color.html(s)
	if raw is Array:
		var arr: Array = raw as Array
		if arr.size() >= 3 and _is_num(arr[0]) and _is_num(arr[1]) and _is_num(arr[2]):
			var a: float = float(arr[3]) if arr.size() >= 4 and _is_num(arr[3]) else 1.0
			return Color(float(arr[0]), float(arr[1]), float(arr[2]), a)
	return fallback


static func _is_num(v: Variant) -> bool:
	return v is float or v is int
