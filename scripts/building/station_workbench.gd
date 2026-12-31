class_name StationWorkbench
extends Node3D

## Crafting station radius and upgrade-level evaluator for "workbench" and "forge".
## Auto-detects nearby unique upgrade props within 8.0m to compute effective level (1..3):
##   - workbench: chopping_block (+1), tanning_rack (+1)
##   - forge:     bellows (+1), aether_anvil (+1)
##
## Strictly styled with SlimeMat (anime_cel.gdshader) and f1_fire_coals.gdshader —
## zero black outlines and zero legacy PBR materials.

signal level_changed(new_level: int)

const STATION_WORKBENCH: String = "workbench"
const STATION_FORGE: String = "forge"
const DEFAULT_RADIUS_M: float = 8.0
const MIN_LEVEL: int = 1
const MAX_LEVEL: int = 3

const WOOD_TEX_PATH: String = "res://assets/textures/floor1/trees/bark_woodland.png"
const STONE_TEX_PATH: String = "res://assets/textures/floor1/nb3_wall_albedo.png"
const COALS_SHADER_PATH: String = "res://shaders/f1_fire_coals.gdshader"

const UPGRADES_BY_STATION: Dictionary = {
	"workbench": {
		"chopping_block": 1,
		"tanning_rack": 1,
	},
	"forge": {
		"bellows": 1,
		"aether_anvil": 1,
	},
}

@export var station_type: String = STATION_WORKBENCH:
	set(value):
		var clean: String = _normalize_type(value)
		if station_type == clean:
			return
		station_type = clean
		if is_inside_tree() and build_visuals_on_ready:
			_rebuild_visuals()

@export var station_radius_m: float = DEFAULT_RADIUS_M
@export var upgrade_radius_m: float = DEFAULT_RADIUS_M
@export var requires_shelter: bool = false
@export var is_sheltered: bool = true
@export var build_visuals_on_ready: bool = true

var _cached_level: int = MIN_LEVEL
var _visual_root: Node3D = null


func _ready() -> void:
	if not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	if build_visuals_on_ready:
		_rebuild_visuals()


func configure(type_name: String) -> void:
	station_type = _normalize_type(type_name)
	if is_inside_tree() and build_visuals_on_ready:
		_rebuild_visuals()


func get_station_type() -> String:
	return station_type


func get_radius() -> float:
	return maxf(0.1, station_radius_m)


func get_allowed_upgrades() -> Dictionary:
	if UPGRADES_BY_STATION.has(station_type):
		return (UPGRADES_BY_STATION[station_type] as Dictionary).duplicate()
	return {}


func is_player_in_range(pos: Vector3) -> bool:
	if not pos.is_finite():
		return false
	return _get_world_pos().distance_to(pos) <= get_radius()


func can_repair() -> bool:
	if is_queued_for_deletion():
		return false
	if not UPGRADES_BY_STATION.has(station_type):
		return false
	if requires_shelter and not is_sheltered:
		return false
	return true


## Computes effective station level (1..3) from nearby unique upgrade pieces.
## `upgrade_positions` accepts:
##   - Dictionary of `piece_id -> Vector3` or `piece_id -> Array[Vector3]`
##   - Dictionary of `piece_uid -> BuildPieceData Dictionary` (WorldState / BuildSystem format)
##   - Array of Dictionaries (`{"piece_id": String, "pos": Vector3|[x,y,z]}`) or Node3Ds with `piece_id`
##   - Empty value: auto-scans `Contracts.GRP_BUILD` nodes in the active SceneTree.
func get_station_level(upgrade_positions: Variant = null) -> int:
	var active_upgrades: Array[String] = get_active_upgrades(upgrade_positions)
	var allowed: Dictionary = get_allowed_upgrades()
	var level: int = MIN_LEVEL
	for up_id: String in active_upgrades:
		level += int(allowed.get(up_id, 0))
	level = clampi(level, MIN_LEVEL, MAX_LEVEL)
	if level != _cached_level:
		_cached_level = level
		level_changed.emit(_cached_level)
	return level


func get_active_upgrades(upgrade_positions: Variant = null) -> Array[String]:
	var allowed: Dictionary = get_allowed_upgrades()
	var found: Dictionary = {}
	var origin: Vector3 = _get_world_pos()
	var max_dist: float = maxf(0.1, upgrade_radius_m)

	if upgrade_positions == null:
		_collect_from_scene_tree(allowed, origin, max_dist, found)
	elif upgrade_positions is Dictionary:
		var dict: Dictionary = upgrade_positions as Dictionary
		if dict.is_empty():
			_collect_from_scene_tree(allowed, origin, max_dist, found)
		else:
			for raw_key: Variant in dict.keys():
				var key: String = str(raw_key).strip_edges()
				var val: Variant = dict[raw_key]
				if allowed.has(key):
					_record_if_in_range(key, val, origin, max_dist, found)
				elif val is Dictionary:
					var entry: Dictionary = val as Dictionary
					var pid: String = str(entry.get("piece_id", "")).strip_edges()
					if allowed.has(pid) and entry.has("pos"):
						_record_if_in_range(pid, entry["pos"], origin, max_dist, found)
	elif upgrade_positions is Array:
		for item: Variant in (upgrade_positions as Array):
			if item is Dictionary:
				var entry: Dictionary = item as Dictionary
				var pid: String = str(entry.get("piece_id", "")).strip_edges()
				if allowed.has(pid) and entry.has("pos"):
					_record_if_in_range(pid, entry["pos"], origin, max_dist, found)
			elif item is Node3D and is_instance_valid(item):
				var node: Node3D = item as Node3D
				var pid_var: Variant = node.get("piece_id")
				var pid_s: String = str(pid_var).strip_edges() if pid_var != null else ""
				if allowed.has(pid_s):
					var np: Vector3 = node.global_position if node.is_inside_tree() else node.position
					if np.is_finite() and origin.distance_to(np) <= max_dist:
						found[pid_s] = true

	var out: Array[String] = []
	for up_id: Variant in found.keys():
		out.append(str(up_id))
	out.sort()
	return out


func to_dict() -> Dictionary:
	return {
		"station_type": station_type,
		"station_radius_m": station_radius_m,
		"upgrade_radius_m": upgrade_radius_m,
		"requires_shelter": requires_shelter,
		"is_sheltered": is_sheltered,
		"level": _cached_level,
	}


func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	station_type = _normalize_type(str(d.get("station_type", station_type)))
	station_radius_m = WorldState.sanitize_finite_float(d.get("station_radius_m", DEFAULT_RADIUS_M), DEFAULT_RADIUS_M, 0.5, 64.0)
	upgrade_radius_m = WorldState.sanitize_finite_float(d.get("upgrade_radius_m", DEFAULT_RADIUS_M), DEFAULT_RADIUS_M, 0.5, 64.0)
	requires_shelter = bool(d.get("requires_shelter", false))
	is_sheltered = bool(d.get("is_sheltered", true))
	_cached_level = clampi(WorldState.sanitize_int(d.get("level", MIN_LEVEL), MIN_LEVEL), MIN_LEVEL, MAX_LEVEL)


func _normalize_type(raw: String) -> String:
	var key: String = raw.strip_edges().to_lower()
	if UPGRADES_BY_STATION.has(key):
		return key
	return STATION_WORKBENCH


func _get_world_pos() -> Vector3:
	return global_position if is_inside_tree() else position


func _collect_from_scene_tree(allowed: Dictionary, origin: Vector3, max_dist: float, found: Dictionary) -> void:
	if not is_inside_tree():
		return
	var nodes: Array[Node] = get_tree().get_nodes_in_group(Contracts.GRP_BUILD)
	for n: Node in nodes:
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var pid_var: Variant = n.get("piece_id")
		var pid: String = str(pid_var).strip_edges() if pid_var != null else ""
		if not allowed.has(pid):
			continue
		var n3: Node3D = n as Node3D
		var np: Vector3 = n3.global_position if n3.is_inside_tree() else n3.position
		if np.is_finite() and origin.distance_to(np) <= max_dist:
			found[pid] = true


func _record_if_in_range(piece_id: String, raw_pos: Variant, origin: Vector3, max_dist: float, found: Dictionary) -> void:
	if raw_pos is Vector3:
		var v: Vector3 = raw_pos as Vector3
		if v.is_finite() and origin.distance_to(v) <= max_dist:
			found[piece_id] = true
	elif raw_pos is Array:
		var arr: Array = raw_pos as Array
		if arr.size() >= 3 and (typeof(arr[0]) == TYPE_INT or typeof(arr[0]) == TYPE_FLOAT):
			var v3 := Vector3(
				WorldState.sanitize_finite_float(arr[0], 0.0),
				WorldState.sanitize_finite_float(arr[1], 0.0),
				WorldState.sanitize_finite_float(arr[2], 0.0)
			)
			if origin.distance_to(v3) <= max_dist:
				found[piece_id] = true
		else:
			for sub: Variant in arr:
				_record_if_in_range(piece_id, sub, origin, max_dist, found)
	elif raw_pos is Dictionary:
		var dd: Dictionary = raw_pos as Dictionary
		if dd.has("x") and dd.has("y") and dd.has("z"):
			var vd := Vector3(
				WorldState.sanitize_finite_float(dd["x"], 0.0),
				WorldState.sanitize_finite_float(dd["y"], 0.0),
				WorldState.sanitize_finite_float(dd["z"], 0.0)
			)
			if origin.distance_to(vd) <= max_dist:
				found[piece_id] = true
		elif dd.has("pos"):
			_record_if_in_range(piece_id, dd["pos"], origin, max_dist, found)


func _rebuild_visuals() -> void:
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "WorkbenchVisuals"
	add_child(_visual_root)

	if station_type == STATION_FORGE:
		var stone_mat: ShaderMaterial = SlimeMat.make_cel({
			"preset": "stone_prop",
			"albedo_tex": STONE_TEX_PATH,
			"map_mode": 2,
			"map_tile": 0.55,
		})
		var iron_mat: ShaderMaterial = SlimeMat.make_cel({
			"preset": "metal",
			"base_color": Color(0.38, 0.42, 0.48, 1.0),
			"gloss": 0.72,
			"edge_strength": 0.56,
		})
		var base := MeshInstance3D.new()
		var b_box := BoxMesh.new()
		b_box.size = Vector3(1.6, 0.85, 1.2)
		base.mesh = b_box
		base.position = Vector3(0.0, 0.425, 0.0)
		base.material_override = stone_mat
		_visual_root.add_child(base)

		var hood := MeshInstance3D.new()
		var h_box := BoxMesh.new()
		h_box.size = Vector3(1.1, 0.65, 0.55)
		hood.mesh = h_box
		hood.position = Vector3(-0.22, 1.15, -0.25)
		hood.material_override = stone_mat
		_visual_root.add_child(hood)

		var anvil_block := MeshInstance3D.new()
		var ab_box := BoxMesh.new()
		ab_box.size = Vector3(0.55, 0.34, 0.32)
		anvil_block.mesh = ab_box
		anvil_block.position = Vector3(0.45, 1.02, 0.12)
		anvil_block.material_override = iron_mat
		_visual_root.add_child(anvil_block)

		var coals := MeshInstance3D.new()
		var c_box := BoxMesh.new()
		c_box.size = Vector3(0.68, 0.12, 0.48)
		coals.mesh = c_box
		coals.position = Vector3(-0.22, 0.88, 0.12)
		if ResourceLoader.exists(COALS_SHADER_PATH):
			var c_sh: Shader = load(COALS_SHADER_PATH) as Shader
			if c_sh != null:
				var c_mat := ShaderMaterial.new()
				c_mat.shader = c_sh
				c_mat.next_pass = null
				c_mat.set_shader_parameter("power", 0.95)
				coals.material_override = c_mat
		if coals.material_override == null:
			coals.material_override = stone_mat
		_visual_root.add_child(coals)
	else:
		var wood_mat: ShaderMaterial = SlimeMat.make_cel({
			"preset": "wood",
			"albedo_tex": WOOD_TEX_PATH,
			"map_mode": 2,
			"map_tile": 0.65,
			"albedo_saturation": 0.74,
		})
		var trim_mat: ShaderMaterial = SlimeMat.make_cel({
			"preset": "wood",
			"base_color": Color(0.58, 0.46, 0.34, 1.0),
			"albedo_saturation": 0.78,
		})
		var top := MeshInstance3D.new()
		var t_box := BoxMesh.new()
		t_box.size = Vector3(1.85, 0.14, 0.95)
		top.mesh = t_box
		top.position = Vector3(0.0, 0.88, 0.0)
		top.material_override = trim_mat
		_visual_root.add_child(top)

		for sx: float in [-0.74, 0.74]:
			for sz: float in [-0.34, 0.34]:
				var leg := MeshInstance3D.new()
				var l_box := BoxMesh.new()
				l_box.size = Vector3(0.14, 0.84, 0.14)
				leg.mesh = l_box
				leg.position = Vector3(sx, 0.42, sz)
				leg.material_override = wood_mat
				_visual_root.add_child(leg)

		var shelf := MeshInstance3D.new()
		var s_box := BoxMesh.new()
		s_box.size = Vector3(1.52, 0.08, 0.68)
		shelf.mesh = s_box
		shelf.position = Vector3(0.0, 0.28, 0.0)
		shelf.material_override = wood_mat
		_visual_root.add_child(shelf)

		var backboard := MeshInstance3D.new()
		var bb_box := BoxMesh.new()
		bb_box.size = Vector3(1.65, 0.46, 0.10)
		backboard.mesh = bb_box
		backboard.position = Vector3(0.0, 1.15, -0.40)
		backboard.material_override = wood_mat
		_visual_root.add_child(backboard)

	var shadow: MeshInstance3D = SlimeMat.make_contact_shadow(1.25, 0.72, Color(0.05, 0.06, 0.12, 1.0))
	shadow.position = Vector3(0.0, 0.015, 0.0)
	_visual_root.add_child(shadow)
