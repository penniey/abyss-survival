class_name StationCooking
extends Node3D

## Multi-slot Valheim-style cooking spit over a lit campfire.
## Each slot progresses raw -> cooked (12s, optimal harvest window) -> coal (+18s if ignored).
## Strictly styled with SlimeMat (anime_cel.gdshader), f1_fire.gdshader, and f1_fire_coals.gdshader.

signal item_placed(slot_idx: int, item_id: String)
signal item_state_changed(slot_idx: int, new_state: String, item_id: String)
signal item_collected(slot_idx: int, item_id: String, count: int)

const STATE_EMPTY: String = "empty"
const STATE_RAW: String = "raw"
const STATE_COOKED: String = "cooked"
const STATE_BURNED: String = "burned"

const DEFAULT_MAX_SLOTS: int = 4
const COOK_TIME_S: float = 12.0
const BURN_EXTRA_TIME_S: float = 18.0
const BURNED_ITEM_ID: String = "coal"

const WOOD_TEX_PATH: String = "res://assets/textures/floor1/trees/bark_woodland.png"
const STONE_TEX_PATH: String = "res://assets/textures/floor1/nb3_wall_albedo.png"
const FIRE_SHADER_PATH: String = "res://shaders/f1_fire.gdshader"
const COALS_SHADER_PATH: String = "res://shaders/f1_fire_coals.gdshader"

## Valid raw -> cooked conversions verified against data/items.json.
const COOK_MAP: Dictionary = {
	"raw_meat": "roasted_meat",
	"stag_meat": "cooked_stag",
	"raw_serpent_meat": "serpent_steak",
	"cave_shroom": "charred_shroom",
	"jade_cap": "honey_cap",
	"rose_cap": "fungal_skewer",
	"golden_lotus": "roasted_lotus",
}

@export var max_slots: int = DEFAULT_MAX_SLOTS:
	set(value):
		var clamped: int = clampi(value, 1, 8)
		if clamped == max_slots and _slots.size() == clamped:
			return
		max_slots = clamped
		_resize_slots()
		if is_inside_tree() and build_visuals_on_ready:
			_rebuild_visuals()

@export var cook_time_s: float = COOK_TIME_S
@export var burn_extra_time_s: float = BURN_EXTRA_TIME_S
@export var is_lit: bool = true
@export var build_visuals_on_ready: bool = true

var _slots: Array[Dictionary] = []
var _visual_root: Node3D = null
var _slot_meshes: Array[MeshInstance3D] = []
var _fire_mesh: MeshInstance3D = null
var _coals_mat: ShaderMaterial = null
var _fire_light: OmniLight3D = null
var _pulse_time: float = 0.0


func _init() -> void:
	_resize_slots()


func _ready() -> void:
	if not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	_resize_slots()
	if build_visuals_on_ready:
		_rebuild_visuals()
	_sync_visuals()


func _process(delta: float) -> void:
	_pulse_time += maxf(0.0, delta)
	tick(delta)
	_sync_visuals()


func _exit_tree() -> void:
	_unregister_light()


func can_cook(item_id: String) -> bool:
	return COOK_MAP.has(item_id.strip_edges())


func get_cooked_output(item_id: String) -> String:
	var clean: String = item_id.strip_edges()
	if not COOK_MAP.has(clean):
		return ""
	return str(COOK_MAP[clean])


func set_lit(lit: bool) -> void:
	is_lit = lit
	_sync_visuals()


## Places a cookable item into the first open slot. Returns slot index, or -1 if full/invalid.
func add_item(item_id: String) -> int:
	var clean: String = item_id.strip_edges()
	if not COOK_MAP.has(clean):
		return -1
	_resize_slots()
	for i: int in range(_slots.size()):
		if str(_slots[i].get("state", STATE_EMPTY)) == STATE_EMPTY:
			if add_item_to_slot(i, clean):
				return i
	return -1


func add_item_to_slot(slot_idx: int, item_id: String) -> bool:
	_resize_slots()
	if slot_idx < 0 or slot_idx >= _slots.size():
		return false
	var clean: String = item_id.strip_edges()
	if not COOK_MAP.has(clean):
		return false
	if str(_slots[slot_idx].get("state", STATE_EMPTY)) != STATE_EMPTY:
		return false
	_slots[slot_idx] = {
		"slot": slot_idx,
		"state": STATE_RAW,
		"raw_item": clean,
		"item_id": clean,
		"elapsed_s": 0.0,
	}
	item_placed.emit(slot_idx, clean)
	_sync_slot_visual(slot_idx)
	return true


## Advances cooking timers when lit. Returns ordered transition event Dictionaries:
## [{"slot": int, "state": "cooked"|"burned", "item_id": String, "previous_item_id": String}]
func tick(delta: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if not is_lit or not is_finite(delta) or delta <= 0.0:
		return events

	_resize_slots()
	var cook_t: float = maxf(0.1, cook_time_s)
	var burn_t: float = cook_t + maxf(0.1, burn_extra_time_s)

	for i: int in range(_slots.size()):
		var slot: Dictionary = _slots[i]
		var st: String = str(slot.get("state", STATE_EMPTY))
		if st == STATE_EMPTY or st == STATE_BURNED:
			continue

		var elapsed: float = float(slot.get("elapsed_s", 0.0)) + delta
		slot["elapsed_s"] = elapsed
		var raw_id: String = str(slot.get("raw_item", ""))

		if st == STATE_RAW and elapsed >= cook_t:
			var cooked_id: String = get_cooked_output(raw_id)
			var prev_id: String = str(slot.get("item_id", raw_id))
			slot["state"] = STATE_COOKED
			slot["item_id"] = cooked_id if not cooked_id.is_empty() else prev_id
			st = STATE_COOKED
			events.append({
				"slot": i,
				"state": STATE_COOKED,
				"item_id": str(slot["item_id"]),
				"previous_item_id": prev_id,
			})
			item_state_changed.emit(i, STATE_COOKED, str(slot["item_id"]))

		if st == STATE_COOKED and elapsed >= burn_t:
			var prev_cooked: String = str(slot.get("item_id", ""))
			slot["state"] = STATE_BURNED
			slot["item_id"] = BURNED_ITEM_ID
			events.append({
				"slot": i,
				"state": STATE_BURNED,
				"item_id": BURNED_ITEM_ID,
				"previous_item_id": prev_cooked,
			})
			item_state_changed.emit(i, STATE_BURNED, BURNED_ITEM_ID)

		_slots[i] = slot
		_sync_slot_visual(i)

	return events


## Collects ready items (cooked/burned) when `prefer_ready` is true, or all occupied items otherwise.
## If `inv` (supporting `add_item(id, count, quality, durability) -> int leftover`) is supplied,
## deposits collected items directly and leaves any that cannot fit on the spit.
func interact_collect(prefer_ready: bool = true, inv: Variant = null) -> Array[Dictionary]:
	_resize_slots()
	var collected: Array[Dictionary] = []
	for i: int in range(_slots.size()):
		var slot: Dictionary = _slots[i]
		var st: String = str(slot.get("state", STATE_EMPTY))
		if st == STATE_EMPTY:
			continue
		if prefer_ready and st == STATE_RAW:
			continue
		var item_id: String = str(slot.get("item_id", ""))
		if item_id.is_empty():
			continue

		if inv != null and inv.has_method("add_item"):
			var leftover: int = int(inv.call("add_item", item_id, 1, 1, 100.0))
			if leftover > 0:
				continue

		_clear_slot(i)
		var stack: Dictionary = Contracts.make_item_stack(item_id, 1)
		collected.append(stack)
		item_collected.emit(i, item_id, 1)
		_sync_slot_visual(i)
	return collected


func collect_slot(slot_idx: int) -> Dictionary:
	_resize_slots()
	if slot_idx < 0 or slot_idx >= _slots.size():
		return {}
	var slot: Dictionary = _slots[slot_idx]
	if str(slot.get("state", STATE_EMPTY)) == STATE_EMPTY:
		return {}
	var item_id: String = str(slot.get("item_id", ""))
	_clear_slot(slot_idx)
	_sync_slot_visual(slot_idx)
	if item_id.is_empty():
		return {}
	item_collected.emit(slot_idx, item_id, 1)
	return Contracts.make_item_stack(item_id, 1)


func get_slots() -> Array[Dictionary]:
	_resize_slots()
	var out: Array[Dictionary] = []
	var cook_t: float = maxf(0.1, cook_time_s)
	var burn_t: float = cook_t + maxf(0.1, burn_extra_time_s)
	for i: int in range(_slots.size()):
		var copy: Dictionary = (_slots[i] as Dictionary).duplicate()
		copy["slot"] = i
		copy["cook_time_s"] = cook_t
		copy["burn_time_s"] = burn_t
		out.append(copy)
	return out


func get_occupied_count() -> int:
	var total: int = 0
	for slot: Dictionary in _slots:
		if str(slot.get("state", STATE_EMPTY)) != STATE_EMPTY:
			total += 1
	return total


func get_ready_count() -> int:
	var total: int = 0
	for slot: Dictionary in _slots:
		var st: String = str(slot.get("state", STATE_EMPTY))
		if st == STATE_COOKED or st == STATE_BURNED:
			total += 1
	return total


func to_dict() -> Dictionary:
	var slot_arr: Array[Dictionary] = []
	for i: int in range(_slots.size()):
		slot_arr.append((_slots[i] as Dictionary).duplicate())
	return {
		"max_slots": max_slots,
		"cook_time_s": cook_time_s if is_finite(cook_time_s) else COOK_TIME_S,
		"burn_extra_time_s": burn_extra_time_s if is_finite(burn_extra_time_s) else BURN_EXTRA_TIME_S,
		"is_lit": is_lit,
		"slots": slot_arr,
	}


func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	max_slots = clampi(WorldState.sanitize_int(d.get("max_slots", max_slots), max_slots), 1, 8)
	cook_time_s = WorldState.sanitize_finite_float(d.get("cook_time_s", COOK_TIME_S), COOK_TIME_S, 0.1, 3600.0)
	burn_extra_time_s = WorldState.sanitize_finite_float(d.get("burn_extra_time_s", BURN_EXTRA_TIME_S), BURN_EXTRA_TIME_S, 0.1, 3600.0)
	is_lit = bool(d.get("is_lit", true))
	_resize_slots()

	var raw_slots: Variant = d.get("slots", [])
	if raw_slots is Array:
		var arr: Array = raw_slots as Array
		for i: int in range(mini(arr.size(), _slots.size())):
			if not (arr[i] is Dictionary):
				_clear_slot(i)
				continue
			var sd: Dictionary = arr[i] as Dictionary
			var st: String = str(sd.get("state", STATE_EMPTY)).strip_edges().to_lower()
			var raw_id: String = str(sd.get("raw_item", "")).strip_edges()
			var item_id: String = str(sd.get("item_id", raw_id)).strip_edges()
			var elapsed: float = WorldState.sanitize_finite_float(sd.get("elapsed_s", 0.0), 0.0, 0.0, 86400.0)
			if st == STATE_EMPTY or item_id.is_empty():
				_clear_slot(i)
			elif st == STATE_RAW or st == STATE_COOKED or st == STATE_BURNED:
				_slots[i] = {
					"slot": i,
					"state": st,
					"raw_item": raw_id,
					"item_id": item_id,
					"elapsed_s": elapsed,
				}
			else:
				_clear_slot(i)

	if is_inside_tree() and build_visuals_on_ready:
		_rebuild_visuals()
	_sync_visuals()


func _resize_slots() -> void:
	while _slots.size() < max_slots:
		var idx: int = _slots.size()
		_slots.append({
			"slot": idx,
			"state": STATE_EMPTY,
			"raw_item": "",
			"item_id": "",
			"elapsed_s": 0.0,
		})
	while _slots.size() > max_slots:
		_slots.pop_back()


func _clear_slot(idx: int) -> void:
	_slots[idx] = {
		"slot": idx,
		"state": STATE_EMPTY,
		"raw_item": "",
		"item_id": "",
		"elapsed_s": 0.0,
	}


func _rebuild_visuals() -> void:
	_unregister_light()
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "CookingSpitVisuals"
	add_child(_visual_root)
	_slot_meshes.clear()
	_fire_mesh = null
	_coals_mat = null
	_fire_light = null

	var wood_mat: ShaderMaterial = SlimeMat.make_cel({
		"preset": "wood",
		"albedo_tex": WOOD_TEX_PATH,
		"map_mode": 2,
		"map_tile": 0.9,
		"albedo_saturation": 0.72,
	})
	var stone_mat: ShaderMaterial = SlimeMat.make_cel({
		"preset": "stone_prop",
		"albedo_tex": STONE_TEX_PATH,
		"map_mode": 2,
		"map_tile": 0.75,
	})

	# Ring of smooth campfire stones around the coal bed.
	var stone_count: int = 8
	for s: int in range(stone_count):
		var ang: float = float(s) * TAU / float(stone_count)
		var rock := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.16
		sph.height = 0.20
		sph.radial_segments = 8
		sph.rings = 5
		rock.mesh = sph
		rock.position = Vector3(cos(ang) * 0.56, 0.08, sin(ang) * 0.56)
		rock.scale = Vector3(1.15, 0.78, 0.95)
		rock.rotation.y = ang
		rock.material_override = stone_mat
		_visual_root.add_child(rock)

	# Ember bed using approved f1_fire_coals.gdshader.
	var coals := MeshInstance3D.new()
	coals.name = "CampfireCoals"
	var coal_cyl := CylinderMesh.new()
	coal_cyl.top_radius = 0.42
	coal_cyl.bottom_radius = 0.48
	coal_cyl.height = 0.10
	coal_cyl.radial_segments = 10
	coals.mesh = coal_cyl
	coals.position = Vector3(0.0, 0.05, 0.0)
	if ResourceLoader.exists(COALS_SHADER_PATH):
		var c_sh: Shader = load(COALS_SHADER_PATH) as Shader
		if c_sh != null:
			_coals_mat = ShaderMaterial.new()
			_coals_mat.shader = c_sh
			_coals_mat.next_pass = null
			coals.material_override = _coals_mat
	if coals.material_override == null:
		coals.material_override = SlimeMat.make_cel({
			"preset": "stone_prop",
			"base_color": Color(0.28, 0.19, 0.24, 1.0),
		})
	_visual_root.add_child(coals)

	# Volumetric 3D storybook flame box matching f1_fire.gdshader mesh contract (UV2.x = 1.0).
	if ResourceLoader.exists(FIRE_SHADER_PATH):
		var f_sh: Shader = load(FIRE_SHADER_PATH) as Shader
		if f_sh != null:
			var fire := MeshInstance3D.new()
			fire.name = "CampfireFlame"
			fire.mesh = _build_fire_box_mesh()
			fire.position = Vector3(0.0, 0.08, 0.0)
			fire.scale = Vector3.ONE * 0.56
			fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var f_mat := ShaderMaterial.new()
			f_mat.shader = f_sh
			f_mat.next_pass = null
			f_mat.set_shader_parameter("tongues", 5)
			f_mat.set_shader_parameter("intensity", 1.15)
			fire.material_override = f_mat
			_visual_root.add_child(fire)
			_fire_mesh = fire

	# Twin A-frame wooden supports + horizontal spit crossbar.
	var span: float = maxf(1.45, float(max_slots) * 0.38)
	var half_span: float = span * 0.5
	for side: float in [-1.0, 1.0]:
		for tilt: float in [-1.0, 1.0]:
			var pole := MeshInstance3D.new()
			var p_cyl := CylinderMesh.new()
			p_cyl.top_radius = 0.035
			p_cyl.bottom_radius = 0.045
			p_cyl.height = 1.18
			p_cyl.radial_segments = 6
			pole.mesh = p_cyl
			pole.position = Vector3(side * half_span, 0.52, tilt * 0.22)
			pole.rotation.x = -tilt * 0.32
			pole.material_override = wood_mat
			_visual_root.add_child(pole)

	var bar := MeshInstance3D.new()
	var bar_cyl := CylinderMesh.new()
	bar_cyl.top_radius = 0.032
	bar_cyl.bottom_radius = 0.032
	bar_cyl.height = span + 0.32
	bar_cyl.radial_segments = 6
	bar.mesh = bar_cyl
	bar.position = Vector3(0.0, 0.94, 0.0)
	bar.rotation.z = PI * 0.5
	bar.material_override = wood_mat
	_visual_root.add_child(bar)

	# Slot meat/shroom visuals along crossbar.
	var spacing: float = span * 0.72 / float(maxi(1, max_slots))
	var start_x: float = -spacing * float(max_slots - 1) * 0.5
	for i: int in range(max_slots):
		var food_mi := MeshInstance3D.new()
		food_mi.name = "CookSlot_%d" % i
		var sph := SphereMesh.new()
		sph.radius = 0.13
		sph.height = 0.20
		sph.radial_segments = 10
		sph.rings = 6
		food_mi.mesh = sph
		food_mi.scale = Vector3(1.1, 0.85, 0.85)
		food_mi.position = Vector3(start_x + float(i) * spacing, 0.92, 0.0)
		food_mi.visible = false
		food_mi.material_override = SlimeMat.make_cel({
			"preset": "organic",
			"base_color": Color(0.76, 0.34, 0.34, 1.0),
		})
		_visual_root.add_child(food_mi)
		_slot_meshes.append(food_mi)

	var light := OmniLight3D.new()
	light.name = "CampfireLight"
	light.position = Vector3(0.0, 0.72, 0.0)
	light.light_color = Color(1.0, 0.62, 0.28, 1.0)
	light.light_energy = 1.9
	light.omni_range = 10.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	_visual_root.add_child(light)
	_fire_light = light
	_register_light()

	var shadow: MeshInstance3D = SlimeMat.make_contact_shadow(1.10, 0.72, Color(0.05, 0.06, 0.12, 1.0))
	shadow.position = Vector3(0.0, 0.015, 0.0)
	_visual_root.add_child(shadow)


func _build_fire_box_mesh() -> ArrayMesh:
	# Bounding box matching f1_fire.gdshader constants: WIDE=0.62, bottom=-0.12, TOP=1.44.
	var lo := Vector3(-0.62, -0.12, -0.62)
	var hi := Vector3(0.62, 1.44, 0.62)
	var corners: Array[Vector3] = [
		Vector3(lo.x, lo.y, lo.z),
		Vector3(hi.x, lo.y, lo.z),
		Vector3(hi.x, hi.y, lo.z),
		Vector3(lo.x, hi.y, lo.z),
		Vector3(lo.x, lo.y, hi.z),
		Vector3(hi.x, lo.y, hi.z),
		Vector3(hi.x, hi.y, hi.z),
		Vector3(lo.x, hi.y, hi.z),
	]
	var faces: Array[Array] = [
		[0, 1, 2, 3],
		[5, 4, 7, 6],
		[4, 0, 3, 7],
		[1, 5, 6, 2],
		[3, 2, 6, 7],
		[4, 5, 1, 0],
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in faces:
		var a: Vector3 = corners[int(f[0])]
		var b: Vector3 = corners[int(f[1])]
		var c: Vector3 = corners[int(f[2])]
		var d: Vector3 = corners[int(f[3])]
		st.set_uv(Vector2(0.0, 0.0))
		st.set_uv2(Vector2(1.0, 0.0))
		st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.0))
		st.set_uv2(Vector2(1.0, 0.0))
		st.add_vertex(b)
		st.set_uv(Vector2(1.0, 1.0))
		st.set_uv2(Vector2(1.0, 0.0))
		st.add_vertex(c)

		st.set_uv(Vector2(0.0, 0.0))
		st.set_uv2(Vector2(1.0, 0.0))
		st.add_vertex(a)
		st.set_uv(Vector2(1.0, 1.0))
		st.set_uv2(Vector2(1.0, 0.0))
		st.add_vertex(c)
		st.set_uv(Vector2(0.0, 1.0))
		st.set_uv2(Vector2(1.0, 0.0))
		st.add_vertex(d)
	st.generate_normals()
	return st.commit()


func _sync_visuals() -> void:
	var breath: float = 0.90 + 0.10 * sin(_pulse_time * 5.0)
	if _fire_mesh != null and is_instance_valid(_fire_mesh):
		_fire_mesh.visible = is_lit
	if _coals_mat != null:
		_coals_mat.set_shader_parameter("power", (1.10 * breath) if is_lit else 0.0)
	if _fire_light != null and is_instance_valid(_fire_light):
		_fire_light.visible = is_lit
		_fire_light.light_energy = (1.9 * breath) if is_lit else 0.0
	for i: int in range(mini(_slot_meshes.size(), _slots.size())):
		_sync_slot_visual(i)


func _sync_slot_visual(idx: int) -> void:
	if idx < 0 or idx >= _slot_meshes.size() or idx >= _slots.size():
		return
	var mi: MeshInstance3D = _slot_meshes[idx]
	if mi == null or not is_instance_valid(mi):
		return
	var st: String = str(_slots[idx].get("state", STATE_EMPTY))
	if st == STATE_EMPTY:
		mi.visible = false
		return
	mi.visible = true
	var mat := mi.material_override as ShaderMaterial
	if mat == null:
		return
	match st:
		STATE_COOKED:
			# Golden-seared tint with subtle warm harvest rim cue.
			mat.set_shader_parameter("base_color", Color(0.76, 0.46, 0.22, 1.0))
			mat.set_shader_parameter("rim_color", Color(1.0, 0.80, 0.34, 1.0))
			mat.set_shader_parameter("rim_intensity", 0.42)
			mat.set_shader_parameter("self_glow", 0.22)
		STATE_BURNED:
			# Deep plum-charcoal (never pure black per Slime Style).
			mat.set_shader_parameter("base_color", Color(0.22, 0.19, 0.26, 1.0))
			mat.set_shader_parameter("rim_color", Color(0.45, 0.38, 0.48, 1.0))
			mat.set_shader_parameter("rim_intensity", 0.12)
			mat.set_shader_parameter("self_glow", 0.08)
		_:
			# Raw cut.
			mat.set_shader_parameter("base_color", Color(0.76, 0.34, 0.36, 1.0))
			mat.set_shader_parameter("rim_color", Color(0.86, 0.68, 0.68, 1.0))
			mat.set_shader_parameter("rim_intensity", 0.14)
			mat.set_shader_parameter("self_glow", 0.13)


func _register_light() -> void:
	if _fire_light == null or not is_instance_valid(_fire_light) or not is_inside_tree():
		return
	var mgr: Node = get_tree().get_first_node_in_group(&"light_budget_manager")
	if mgr != null and mgr.has_method("register_light"):
		mgr.call("register_light", _fire_light, 2, false)


func _unregister_light() -> void:
	if _fire_light == null or not is_instance_valid(_fire_light) or not is_inside_tree():
		return
	var mgr: Node = get_tree().get_first_node_in_group(&"light_budget_manager")
	if mgr != null and mgr.has_method("unregister_light"):
		mgr.call("unregister_light", _fire_light)
