class_name StationSmelter
extends Node3D

## Timed Valheim-style ore & fuel conversion station supporting:
##   - "kiln":          wood -> coal (15s each, max 25 input, 0 fuel)
##   - "smelter":       copper_ore / aether_silver_ore + coal -> ingots (20s each, max 10 ore / 20 fuel)
##   - "blast_furnace": sunsteel_ore / obsidian_gold + coal -> sunsteel_ingot (25s each, max 10 ore / 20 fuel)
##
## Strictly styled with SlimeMat (anime_cel.gdshader) and f1_fire_coals.gdshader —
## zero black outlines and zero legacy PBR materials.

signal item_produced(item_id: String, count: int)
signal state_changed

const STATION_KILN: String = "kiln"
const STATION_SMELTER: String = "smelter"
const STATION_BLAST_FURNACE: String = "blast_furnace"
const FUEL_ITEM_ID: String = "coal"
const MAX_TICK_STEPS: int = 256
const MAX_QUEUE_HARD_CAP: int = 100
const MAX_FUEL_HARD_CAP: int = 100

const WALL_TEX_PATH: String = "res://assets/textures/floor1/nb3_wall_albedo.png"
const GILDED_WALL_TEX_PATH: String = "res://assets/textures/stratum_d/d_wall_albedo.png"
const TRIM_TEX_PATH: String = "res://assets/textures/floor1/nb3_trim_albedo.png"
const COALS_SHADER_PATH: String = "res://shaders/f1_fire_coals.gdshader"

const STATION_CONFIGS: Dictionary = {
	"kiln": {
		"process_time_s": 15.0,
		"max_input": 25,
		"max_fuel": 0,
		"fuel_per_item": 0,
		"requires_fuel": false,
		"conversions": {
			"wood": "coal",
		},
	},
	"smelter": {
		"process_time_s": 20.0,
		"max_input": 10,
		"max_fuel": 20,
		"fuel_per_item": 2,
		"requires_fuel": true,
		"conversions": {
			"copper_ore": "copper_ingot",
			"aether_silver_ore": "aether_silver_ingot",
		},
	},
	"blast_furnace": {
		"process_time_s": 25.0,
		"max_input": 10,
		"max_fuel": 20,
		"fuel_per_item": 2,
		"requires_fuel": true,
		"conversions": {
			"sunsteel_ore": "sunsteel_ingot",
			"obsidian_gold": "sunsteel_ingot",
		},
	},
}

@export var station_type: String = STATION_SMELTER:
	set(value):
		var clean: String = _normalize_type(value)
		if station_type == clean and not _config.is_empty():
			return
		station_type = clean
		_apply_config()
		if is_inside_tree() and build_visuals_on_ready:
			_rebuild_visuals()

@export var fuel_per_item: int = 2
@export var build_visuals_on_ready: bool = true

var ore_queue: Array[String] = []
var fuel_count: int = 0
var progress_s: float = 0.0

var _config: Dictionary = {}
var _burn_funded: bool = false
var _visual_root: Node3D = null
var _coals_mat: ShaderMaterial = null
var _hearth_light: OmniLight3D = null
var _pulse_time: float = 0.0


func _init() -> void:
	_apply_config()


func _ready() -> void:
	if not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	_apply_config()
	if build_visuals_on_ready:
		_rebuild_visuals()
	_sync_visual_state()


func _process(delta: float) -> void:
	_pulse_time += maxf(0.0, delta)
	tick(delta)
	_sync_visual_state()


func _exit_tree() -> void:
	_unregister_light()


func configure(type_name: String) -> void:
	station_type = _normalize_type(type_name)
	_apply_config()
	# Trim queued entries incompatible with the newly chosen station type.
	var conv: Dictionary = _get_conversions()
	var filtered: Array[String] = []
	var cap: int = get_max_input()
	for entry: String in ore_queue:
		if conv.has(entry) and filtered.size() < cap:
			filtered.append(entry)
	ore_queue = filtered
	fuel_count = clampi(fuel_count, 0, get_max_fuel())
	if ore_queue.is_empty():
		progress_s = 0.0
		_burn_funded = false
	if is_inside_tree() and build_visuals_on_ready:
		_rebuild_visuals()
	_sync_visual_state()
	state_changed.emit()


func get_station_type() -> String:
	return station_type


func get_process_time_s() -> float:
	return maxf(0.1, float(_config.get("process_time_s", 20.0)))


func get_max_input() -> int:
	return clampi(int(_config.get("max_input", 10)), 0, MAX_QUEUE_HARD_CAP)


func get_max_fuel() -> int:
	return clampi(int(_config.get("max_fuel", 20)), 0, MAX_FUEL_HARD_CAP)


func requires_fuel() -> bool:
	return bool(_config.get("requires_fuel", true))


func can_accept_ore(item_id: String) -> bool:
	var clean_id: String = item_id.strip_edges()
	return _get_conversions().has(clean_id) and ore_queue.size() < get_max_input()


func get_output_for(item_id: String) -> String:
	var clean_id: String = item_id.strip_edges()
	var conv: Dictionary = _get_conversions()
	if not conv.has(clean_id):
		return ""
	return str(conv[clean_id])


## Adds up to `count` valid input items (wood for kiln, ores for smelter/blast_furnace).
## Returns the number of items accepted into the queue.
func add_ore(item_id: String, count: int = 1) -> int:
	var clean_id: String = item_id.strip_edges()
	if count <= 0 or not _get_conversions().has(clean_id):
		return 0
	var space: int = maxi(0, get_max_input() - ore_queue.size())
	var accepted: int = mini(count, space)
	if accepted <= 0:
		return 0
	for _i: int in range(accepted):
		ore_queue.append(clean_id)
	_try_fund_current_burn()
	_sync_visual_state()
	state_changed.emit()
	return accepted


## Adds up to `count` coal fuel units (ignored on kiln). Returns accepted fuel count.
func add_fuel(count: int = 1) -> int:
	if count <= 0 or not requires_fuel():
		return 0
	var space: int = maxi(0, get_max_fuel() - fuel_count)
	var accepted: int = mini(count, space)
	if accepted <= 0:
		return 0
	fuel_count += accepted
	_try_fund_current_burn()
	_sync_visual_state()
	state_changed.emit()
	return accepted


func get_ore_count() -> int:
	return ore_queue.size()


func get_fuel_count() -> int:
	return fuel_count


func is_active() -> bool:
	if ore_queue.is_empty():
		return false
	if not requires_fuel():
		return true
	return _burn_funded or fuel_count >= _effective_fuel_cost()


func get_progress_ratio() -> float:
	if ore_queue.is_empty():
		return 0.0
	return clampf(progress_s / get_process_time_s(), 0.0, 1.0)


## Advances smelting/charring by `delta` seconds and returns any produced item stacks
## (merged per output item_id within this tick). Emits `item_produced` once per produced item.
func tick(delta: float) -> Array[Dictionary]:
	var produced: Array[Dictionary] = []
	if not is_finite(delta) or delta <= 0.0 or ore_queue.is_empty():
		return produced

	_try_fund_current_burn()
	if not _burn_funded:
		return produced

	var proc_time: float = get_process_time_s()
	var remaining_dt: float = delta
	var conv: Dictionary = _get_conversions()
	var merged_counts: Dictionary = {}
	var order: Array[String] = []
	var steps: int = 0

	while remaining_dt > 0.0 and not ore_queue.is_empty() and _burn_funded and steps < MAX_TICK_STEPS:
		steps += 1
		var needed: float = maxf(0.0, proc_time - progress_s)
		if remaining_dt < needed:
			progress_s += remaining_dt
			remaining_dt = 0.0
			break

		remaining_dt -= needed
		progress_s = 0.0
		_burn_funded = false
		var front_item: String = ore_queue.pop_front()
		var out_id: String = str(conv.get(front_item, ""))
		if not out_id.is_empty():
			if not merged_counts.has(out_id):
				merged_counts[out_id] = 0
				order.append(out_id)
			merged_counts[out_id] = int(merged_counts[out_id]) + 1
			item_produced.emit(out_id, 1)

		_try_fund_current_burn()

	for out_id: String in order:
		produced.append(Contracts.make_item_stack(out_id, int(merged_counts[out_id])))

	if not produced.is_empty():
		_sync_visual_state()
		state_changed.emit()

	return produced


func to_dict() -> Dictionary:
	return {
		"station_type": station_type,
		"ore_queue": ore_queue.duplicate(),
		"fuel_count": fuel_count,
		"progress_s": progress_s if is_finite(progress_s) else 0.0,
		"burn_funded": _burn_funded,
		"fuel_per_item": _effective_fuel_cost(),
	}


func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	station_type = _normalize_type(str(d.get("station_type", station_type)))
	_apply_config()

	if d.has("fuel_per_item") and requires_fuel():
		fuel_per_item = clampi(WorldState.sanitize_int(d.get("fuel_per_item", fuel_per_item), fuel_per_item), 1, MAX_FUEL_HARD_CAP)

	var conv: Dictionary = _get_conversions()
	var cap: int = get_max_input()
	ore_queue.clear()
	var raw_queue: Variant = d.get("ore_queue", [])
	if raw_queue is Array:
		for entry: Variant in (raw_queue as Array):
			var id_str: String = str(entry).strip_edges()
			if conv.has(id_str) and ore_queue.size() < cap:
				ore_queue.append(id_str)

	if requires_fuel():
		fuel_count = clampi(WorldState.sanitize_int(d.get("fuel_count", 0), 0), 0, get_max_fuel())
	else:
		fuel_count = 0

	progress_s = WorldState.sanitize_finite_float(d.get("progress_s", 0.0), 0.0, 0.0, get_process_time_s())
	_burn_funded = bool(d.get("burn_funded", false)) and not ore_queue.is_empty()
	if ore_queue.is_empty():
		progress_s = 0.0
		_burn_funded = false
	elif not requires_fuel():
		_burn_funded = true

	if is_inside_tree() and build_visuals_on_ready:
		_rebuild_visuals()
	_sync_visual_state()
	state_changed.emit()


func _normalize_type(raw: String) -> String:
	var key: String = raw.strip_edges().to_lower()
	if STATION_CONFIGS.has(key):
		return key
	return STATION_SMELTER


func _apply_config() -> void:
	_config = (STATION_CONFIGS.get(station_type, STATION_CONFIGS[STATION_SMELTER]) as Dictionary).duplicate(true)
	fuel_per_item = int(_config.get("fuel_per_item", 0))


func _get_conversions() -> Dictionary:
	if _config.has("conversions") and _config["conversions"] is Dictionary:
		return _config["conversions"] as Dictionary
	return {}


func _effective_fuel_cost() -> int:
	if not requires_fuel():
		return 0
	return maxi(1, fuel_per_item)


func _try_fund_current_burn() -> void:
	if _burn_funded or ore_queue.is_empty():
		return
	if not requires_fuel():
		_burn_funded = true
		return
	var cost: int = _effective_fuel_cost()
	if fuel_count >= cost:
		fuel_count -= cost
		_burn_funded = true


func _rebuild_visuals() -> void:
	_unregister_light()
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "StationVisuals"
	add_child(_visual_root)
	_coals_mat = null
	_hearth_light = null

	var stone_tex: String = GILDED_WALL_TEX_PATH if station_type == STATION_BLAST_FURNACE else WALL_TEX_PATH
	var stone_mat: ShaderMaterial = SlimeMat.make_cel({
		"preset": "stone_prop",
		"albedo_tex": stone_tex,
		"map_mode": 2,
		"map_tile": 0.45,
		"edge_strength": 0.34,
		"under_fade": 0.28,
		"rim_color": Color(0.84, 0.72, 0.56, 1.0) if station_type == STATION_BLAST_FURNACE else Color(0.62, 0.78, 0.88, 1.0),
		"rim_intensity": 0.14,
	})
	var trim_mat: ShaderMaterial = SlimeMat.make_cel({
		"preset": "stone_prop",
		"albedo_tex": TRIM_TEX_PATH,
		"map_mode": 2,
		"map_tile": 0.65,
		"edge_strength": 0.38,
	})
	var metal_mat: ShaderMaterial = SlimeMat.make_cel({
		"preset": "metal",
		"base_color": Color(0.68, 0.52, 0.26, 1.0) if station_type == STATION_BLAST_FURNACE else Color(0.36, 0.38, 0.44, 1.0),
		"gloss": 0.68,
		"edge_strength": 0.52,
	})

	match station_type:
		STATION_KILN:
			# Rounded beehive charcoal kiln with arched timber stoking mouth.
			var base := MeshInstance3D.new()
			var base_cyl := CylinderMesh.new()
			base_cyl.top_radius = 1.15
			base_cyl.bottom_radius = 1.30
			base_cyl.height = 0.55
			base_cyl.radial_segments = 12
			base.mesh = base_cyl
			base.position = Vector3(0.0, 0.275, 0.0)
			base.material_override = stone_mat
			_visual_root.add_child(base)

			var dome := MeshInstance3D.new()
			var dome_sph := SphereMesh.new()
			dome_sph.radius = 1.10
			dome_sph.height = 1.55
			dome_sph.radial_segments = 14
			dome_sph.rings = 8
			dome.mesh = dome_sph
			dome.position = Vector3(0.0, 0.52, 0.0)
			dome.material_override = stone_mat
			_visual_root.add_child(dome)

			var vent := MeshInstance3D.new()
			var vent_cyl := CylinderMesh.new()
			vent_cyl.top_radius = 0.28
			vent_cyl.bottom_radius = 0.38
			vent_cyl.height = 0.45
			vent_cyl.radial_segments = 10
			vent.mesh = vent_cyl
			vent.position = Vector3(0.0, 1.35, 0.0)
			vent.material_override = trim_mat
			_visual_root.add_child(vent)

			_add_hearth_opening(Vector3(0.0, 0.38, 0.92), Vector3(0.68, 0.56, 0.35), trim_mat)
		STATION_BLAST_FURNACE:
			# Tall heavy gilded-crypt furnace tower with bronze-banded collar.
			var plinth := MeshInstance3D.new()
			var p_box := BoxMesh.new()
			p_box.size = Vector3(2.4, 0.6, 2.4)
			plinth.mesh = p_box
			plinth.position = Vector3(0.0, 0.3, 0.0)
			plinth.material_override = trim_mat
			_visual_root.add_child(plinth)

			var body := MeshInstance3D.new()
			var b_cyl := CylinderMesh.new()
			b_cyl.top_radius = 0.72
			b_cyl.bottom_radius = 1.12
			b_cyl.height = 2.6
			b_cyl.radial_segments = 12
			body.mesh = b_cyl
			body.position = Vector3(0.0, 1.9, 0.0)
			body.material_override = stone_mat
			_visual_root.add_child(body)

			var collar := MeshInstance3D.new()
			var c_torus := CylinderMesh.new()
			c_torus.top_radius = 0.86
			c_torus.bottom_radius = 0.86
			c_torus.height = 0.22
			c_torus.radial_segments = 12
			collar.mesh = c_torus
			collar.position = Vector3(0.0, 2.95, 0.0)
			collar.material_override = metal_mat
			_visual_root.add_child(collar)

			var mid_band := MeshInstance3D.new()
			var mb := CylinderMesh.new()
			mb.top_radius = 1.02
			mb.bottom_radius = 1.05
			mb.height = 0.16
			mb.radial_segments = 12
			mid_band.mesh = mb
			mid_band.position = Vector3(0.0, 1.6, 0.0)
			mid_band.material_override = metal_mat
			_visual_root.add_child(mid_band)

			_add_hearth_opening(Vector3(0.0, 0.72, 0.96), Vector3(0.84, 0.66, 0.40), metal_mat)
		_:
			# Classic stone smelter with tapered chimney and iron ingot trough.
			var base := MeshInstance3D.new()
			var base_box := BoxMesh.new()
			base_box.size = Vector3(2.0, 1.1, 1.8)
			base.mesh = base_box
			base.position = Vector3(0.0, 0.55, 0.0)
			base.material_override = stone_mat
			_visual_root.add_child(base)

			var stack := MeshInstance3D.new()
			var stack_cyl := CylinderMesh.new()
			stack_cyl.top_radius = 0.48
			stack_cyl.bottom_radius = 0.74
			stack_cyl.height = 1.75
			stack_cyl.radial_segments = 10
			stack.mesh = stack_cyl
			stack.position = Vector3(0.0, 1.9, -0.15)
			stack.material_override = stone_mat
			_visual_root.add_child(stack)

			var cap := MeshInstance3D.new()
			var cap_cyl := CylinderMesh.new()
			cap_cyl.top_radius = 0.60
			cap_cyl.bottom_radius = 0.52
			cap_cyl.height = 0.18
			cap_cyl.radial_segments = 10
			cap.mesh = cap_cyl
			cap.position = Vector3(0.0, 2.82, -0.15)
			cap.material_override = trim_mat
			_visual_root.add_child(cap)

			var spout := MeshInstance3D.new()
			var sp_box := BoxMesh.new()
			sp_box.size = Vector3(0.36, 0.18, 0.55)
			spout.mesh = sp_box
			spout.position = Vector3(0.86, 0.52, 0.25)
			spout.material_override = metal_mat
			_visual_root.add_child(spout)

			_add_hearth_opening(Vector3(0.0, 0.46, 0.76), Vector3(0.76, 0.54, 0.36), trim_mat)

	var shadow: MeshInstance3D = SlimeMat.make_contact_shadow(1.55, 0.78, Color(0.05, 0.06, 0.12, 1.0))
	shadow.position = Vector3(0.0, 0.02, 0.0)
	_visual_root.add_child(shadow)


func _add_hearth_opening(offset: Vector3, frame_size: Vector3, frame_mat: ShaderMaterial) -> void:
	var arch_top := MeshInstance3D.new()
	var top_box := BoxMesh.new()
	top_box.size = Vector3(frame_size.x + 0.24, 0.18, frame_size.z)
	arch_top.mesh = top_box
	arch_top.position = offset + Vector3(0.0, frame_size.y * 0.5, 0.0)
	arch_top.material_override = frame_mat
	_visual_root.add_child(arch_top)

	for side: float in [-1.0, 1.0]:
		var jamb := MeshInstance3D.new()
		var j_box := BoxMesh.new()
		j_box.size = Vector3(0.16, frame_size.y, frame_size.z)
		jamb.mesh = j_box
		jamb.position = offset + Vector3(side * (frame_size.x * 0.5 + 0.02), 0.0, 0.0)
		jamb.material_override = frame_mat
		_visual_root.add_child(jamb)

	var coals := MeshInstance3D.new()
	coals.name = "HearthCoals"
	var coal_box := BoxMesh.new()
	coal_box.size = Vector3(frame_size.x * 0.90, frame_size.y * 0.32, frame_size.z * 0.75)
	coals.mesh = coal_box
	coals.position = offset + Vector3(0.0, -frame_size.y * 0.28, -0.02)
	if ResourceLoader.exists(COALS_SHADER_PATH):
		var c_sh: Shader = load(COALS_SHADER_PATH) as Shader
		if c_sh != null:
			_coals_mat = ShaderMaterial.new()
			_coals_mat.shader = c_sh
			_coals_mat.next_pass = null
			_coals_mat.set_shader_parameter("power", 0.0)
			coals.material_override = _coals_mat
	if coals.material_override == null:
		coals.material_override = SlimeMat.make_cel({
			"preset": "stone_prop",
			"base_color": Color(0.28, 0.20, 0.24, 1.0),
			"self_glow": 0.14,
		})
	_visual_root.add_child(coals)

	var light := OmniLight3D.new()
	light.name = "HearthLight"
	light.position = offset + Vector3(0.0, 0.12, 0.38)
	light.light_color = Color(1.0, 0.56, 0.22, 1.0) if station_type != STATION_BLAST_FURNACE else Color(1.0, 0.68, 0.28, 1.0)
	light.light_energy = 0.0
	light.omni_range = 9.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	_visual_root.add_child(light)
	_hearth_light = light
	_register_light()


func _sync_visual_state() -> void:
	var active: bool = is_active()
	var breath: float = 0.88 + 0.12 * sin(_pulse_time * 4.2)
	if _coals_mat != null:
		_coals_mat.set_shader_parameter("power", (1.35 * breath) if active else 0.10)
	if _hearth_light != null and is_instance_valid(_hearth_light):
		_hearth_light.light_energy = (2.2 * breath) if active else 0.0
		_hearth_light.visible = active


func _register_light() -> void:
	if _hearth_light == null or not is_instance_valid(_hearth_light) or not is_inside_tree():
		return
	var mgr: Node = get_tree().get_first_node_in_group(&"light_budget_manager")
	if mgr != null and mgr.has_method("register_light"):
		mgr.call("register_light", _hearth_light, 2, false)


func _unregister_light() -> void:
	if _hearth_light == null or not is_instance_valid(_hearth_light) or not is_inside_tree():
		return
	var mgr: Node = get_tree().get_first_node_in_group(&"light_budget_manager")
	if mgr != null and mgr.has_method("unregister_light"):
		mgr.call("unregister_light", _hearth_light)
