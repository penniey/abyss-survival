class_name Gravestone
extends StaticBody3D

## Player death monument holding dropped backpack items.
## Rendered strictly in Slime Style (SlimeMat.make_cel() / anime_cel.gdshader,
## zero outlines, zero inverted hulls, pulsing cyan rune glow for Volumetric Fog visibility).

signal claimed(grave_uid: String, owner_peer_id: int, leftover_count: int)
signal emptied(grave_uid: String)

const SLIME_MAT_PATH: String = "res://scripts/art/slime_mat.gd"
const ANIME_CEL_SHADER_PATH: String = "res://shaders/anime_cel.gdshader"

const DEFAULT_MAX_DURABILITY: float = 100.0
const PULSE_SPEED: float = 2.4
const BASE_LIGHT_ENERGY: float = 1.65
const LIGHT_RANGE: float = 9.5
const LIGHT_COLOR: Color = Color(0.45, 0.86, 1.0, 1.0)
const RUNE_COLOR: Color = Color(0.42, 0.88, 1.0, 1.0)
const STONE_DARK: Color = Color(0.24, 0.29, 0.38, 1.0)
const STONE_BODY: Color = Color(0.32, 0.38, 0.48, 1.0)
const NAMETAG_OUTLINE: Color = Color(0.06, 0.09, 0.16, 0.85)
const MAX_COORD_ABS: float = 100000.0

var grave_uid: String = ""
var owner_peer_id: int = 0
var owner_name: String = ""
var items: Array[Dictionary] = []
var created_time_s: float = 0.0
var auto_free_when_empty: bool = true

var _visual_root: Node3D = null
var _collision_shape: CollisionShape3D = null
var _crest_node: MeshInstance3D = null
var _rune_mat: ShaderMaterial = null
var _glow_light: OmniLight3D = null
var _label: Label3D = null
var _pulse_phase: float = 0.0


func _ready() -> void:
	if not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	_pulse_phase = float(abs(get_instance_id()) % 628) * 0.01
	if _glow_light != null and is_instance_valid(_glow_light):
		_register_light()


func _exit_tree() -> void:
	_unregister_light()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_pulse_phase += delta * PULSE_SPEED
	var wave: float = 0.5 + 0.5 * sin(_pulse_phase)
	if _rune_mat != null:
		_rune_mat.set_shader_parameter(&"self_glow", lerpf(0.52, 0.94, wave))
		_rune_mat.set_shader_parameter(&"rim_intensity", lerpf(0.32, 0.65, wave))
	if _glow_light != null and is_instance_valid(_glow_light):
		_glow_light.light_energy = lerpf(BASE_LIGHT_ENERGY * 0.72, BASE_LIGHT_ENERGY * 1.28, wave)
	if _crest_node != null and is_instance_valid(_crest_node):
		_crest_node.position.y = 2.18 + sin(_pulse_phase * 0.85) * 0.07
		_crest_node.rotation.y += delta * 0.9


func setup(
	p_owner_peer_id: int,
	p_owner_name: String,
	p_items: Array,
	pos: Vector3,
	build_visual: bool = true
) -> void:
	owner_peer_id = p_owner_peer_id
	owner_name = p_owner_name.strip_edges()
	if grave_uid.is_empty():
		grave_uid = "grave_%d_%d" % [p_owner_peer_id, Time.get_ticks_usec()]
	items = _sanitize_items(p_items)
	position = _sanitize_pos_vec3(pos)
	created_time_s = float(Time.get_unix_time_from_system())
	if not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	_ensure_collision()
	if build_visual:
		_build_visual()


func _ensure_collision() -> void:
	if _collision_shape != null and is_instance_valid(_collision_shape):
		return
	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = Vector3(1.05, 1.85, 0.62)
	_collision_shape.shape = box
	_collision_shape.position = Vector3(0.0, 0.925, 0.0)
	add_child(_collision_shape)


func _load_slime_mat_script() -> GDScript:
	if ResourceLoader.exists(SLIME_MAT_PATH):
		var res: Resource = load(SLIME_MAT_PATH)
		if res is GDScript:
			return res as GDScript
	return null


func _make_cel_material(opts: Dictionary) -> ShaderMaterial:
	var sm: GDScript = _load_slime_mat_script()
	if sm != null and sm.has_method("make_cel"):
		var mat_var: Variant = sm.call("make_cel", opts)
		if mat_var is ShaderMaterial:
			return mat_var as ShaderMaterial

	var mat := ShaderMaterial.new()
	if ResourceLoader.exists(ANIME_CEL_SHADER_PATH):
		var sh: Resource = load(ANIME_CEL_SHADER_PATH)
		if sh is Shader:
			mat.shader = sh as Shader
	mat.next_pass = null
	mat.set_shader_parameter("base_color", opts.get("base_color", STONE_BODY))
	mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("albedo_saturation", float(opts.get("albedo_saturation", 0.95)))
	mat.set_shader_parameter("gloss", float(opts.get("gloss", 0.0)))
	mat.set_shader_parameter("matte_shine", float(opts.get("matte_shine", 0.0)))
	mat.set_shader_parameter("self_glow", float(opts.get("self_glow", 0.14)))
	mat.set_shader_parameter("rim_color", opts.get("rim_color", Color(0.62, 0.88, 1.0, 1.0)))
	mat.set_shader_parameter("rim_intensity", float(opts.get("rim_intensity", 0.22)))
	mat.set_shader_parameter("edge_strength", float(opts.get("edge_strength", 0.36)))
	mat.set_shader_parameter("under_fade", float(opts.get("under_fade", 0.28)))
	return mat


func _build_visual() -> void:
	_unregister_light()
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "GravestoneVisual"
	add_child(_visual_root)

	var plinth_mat: ShaderMaterial = _make_cel_material({
		"preset": "stone_prop",
		"base_color": STONE_DARK,
		"use_texture": false,
		"rim_color": Color(0.54, 0.80, 0.96, 1.0),
		"rim_intensity": 0.16,
	})
	var body_mat: ShaderMaterial = _make_cel_material({
		"preset": "stone_prop",
		"base_color": STONE_BODY,
		"use_texture": false,
		"rim_color": Color(0.64, 0.90, 1.0, 1.0),
		"rim_intensity": 0.24,
	})
	_rune_mat = _make_cel_material({
		"preset": "crystal",
		"base_color": RUNE_COLOR,
		"use_texture": false,
		"self_glow": 0.72,
		"matte_shine": 0.88,
		"rim_color": Color(0.80, 0.96, 1.0, 1.0),
		"rim_intensity": 0.48,
	})

	# Stepped plinth base.
	var base_lower := MeshInstance3D.new()
	base_lower.name = "PlinthLower"
	var base_lower_mesh := BoxMesh.new()
	base_lower_mesh.size = Vector3(1.16, 0.18, 0.78)
	base_lower.mesh = base_lower_mesh
	base_lower.position = Vector3(0.0, 0.09, 0.0)
	base_lower.material_override = plinth_mat
	_visual_root.add_child(base_lower)

	var base_upper := MeshInstance3D.new()
	base_upper.name = "PlinthUpper"
	var base_upper_mesh := BoxMesh.new()
	base_upper_mesh.size = Vector3(0.92, 0.16, 0.58)
	base_upper.mesh = base_upper_mesh
	base_upper.position = Vector3(0.0, 0.26, 0.0)
	base_upper.material_override = plinth_mat
	_visual_root.add_child(base_upper)

	# Carved monolith slab + angled shoulder crown.
	var slab := MeshInstance3D.new()
	slab.name = "RuneSlab"
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(0.72, 1.28, 0.34)
	slab.mesh = slab_mesh
	slab.position = Vector3(0.0, 0.98, 0.0)
	slab.material_override = body_mat
	_visual_root.add_child(slab)

	var crown := MeshInstance3D.new()
	crown.name = "RuneCrown"
	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.04
	crown_mesh.bottom_radius = 0.44
	crown_mesh.height = 0.36
	crown_mesh.radial_segments = 4
	crown.mesh = crown_mesh
	crown.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	crown.scale = Vector3(1.14, 1.0, 0.54)
	crown.position = Vector3(0.0, 1.79, 0.0)
	crown.material_override = body_mat
	_visual_root.add_child(crown)

	# Glowing runic inlay bars on both faces so it reads from any approach angle.
	var vert_rune := MeshInstance3D.new()
	vert_rune.name = "RuneVertical"
	var vert_mesh := BoxMesh.new()
	vert_mesh.size = Vector3(0.09, 0.86, 0.38)
	vert_rune.mesh = vert_mesh
	vert_rune.position = Vector3(0.0, 1.05, 0.0)
	vert_rune.material_override = _rune_mat
	_visual_root.add_child(vert_rune)

	var cross_rune := MeshInstance3D.new()
	cross_rune.name = "RuneCross"
	var cross_mesh := BoxMesh.new()
	cross_mesh.size = Vector3(0.42, 0.09, 0.38)
	cross_rune.mesh = cross_mesh
	cross_rune.position = Vector3(0.0, 1.18, 0.0)
	cross_rune.material_override = _rune_mat
	_visual_root.add_child(cross_rune)

	# Floating pulsing beacon crystal crest.
	_crest_node = MeshInstance3D.new()
	_crest_node.name = "BeaconCrest"
	var crest_mesh := CylinderMesh.new()
	crest_mesh.top_radius = 0.02
	crest_mesh.bottom_radius = 0.16
	crest_mesh.height = 0.32
	crest_mesh.radial_segments = 4
	_crest_node.mesh = crest_mesh
	_crest_node.position = Vector3(0.0, 2.18, 0.0)
	_crest_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crest_node.material_override = _rune_mat
	_visual_root.add_child(_crest_node)

	# Soft grounded Slime-Style contact shadow.
	var sm: GDScript = _load_slime_mat_script()
	if sm != null and sm.has_method("make_contact_shadow"):
		var shadow_var: Variant = sm.call("make_contact_shadow", 0.92, 0.48, Color(0.05, 0.08, 0.16, 1.0))
		if shadow_var is MeshInstance3D:
			_visual_root.add_child(shadow_var as MeshInstance3D)

	# Distance-faded shadowless OmniLight3D for Volumetric Fog visibility.
	_glow_light = OmniLight3D.new()
	_glow_light.name = "GravestoneGlow"
	_glow_light.position = Vector3(0.0, 1.35, 0.0)
	_glow_light.light_color = LIGHT_COLOR
	_glow_light.light_energy = BASE_LIGHT_ENERGY
	_glow_light.omni_range = LIGHT_RANGE
	_glow_light.omni_attenuation = 1.4
	_glow_light.shadow_enabled = false
	_glow_light.distance_fade_enabled = true
	_glow_light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	_glow_light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	_visual_root.add_child(_glow_light)

	# Subtle floating nametag.
	_label = Label3D.new()
	_label.name = "OwnerLabel"
	_label.position = Vector3(0.0, 2.62, 0.0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 28
	_label.pixel_size = 0.0045
	_label.modulate = Color(0.84, 0.96, 1.0, 0.95)
	_label.outline_modulate = NAMETAG_OUTLINE
	_label.outline_size = 6
	_label.text = _format_label_text()
	_visual_root.add_child(_label)

	if is_inside_tree():
		_register_light()


func _format_label_text() -> String:
	if owner_name.is_empty():
		return "Gravestone"
	return "%s's Grave" % owner_name


func _register_light() -> void:
	if _glow_light == null or not is_instance_valid(_glow_light):
		return
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return
	var mgr: Node = tree.root.find_child("LightBudgetManager", true, false)
	if mgr != null and mgr.has_method("register_light"):
		mgr.call("register_light", _glow_light, 1, false)


func _unregister_light() -> void:
	if _glow_light == null or not is_instance_valid(_glow_light):
		return
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return
	var mgr: Node = tree.root.find_child("LightBudgetManager", true, false)
	if mgr != null and mgr.has_method("unregister_light"):
		mgr.call("unregister_light", _glow_light)


## Attempts to transfer every stored stack into `inventory` via `add_item()`.
## Returns an Array of leftover item stack Dictionaries that did not fit.
func claim(inventory: Variant) -> Array:
	if inventory == null or not is_instance_valid(inventory) or not inventory.has_method("add_item"):
		return _duplicate_items(items)

	var leftovers: Array[Dictionary] = []
	for stack: Dictionary in items:
		var item_id: String = str(stack.get("item_id", "")).strip_edges()
		var count: int = int(stack.get("count", 0))
		if item_id.is_empty() or count <= 0:
			continue
		var quality: int = maxi(1, int(stack.get("quality", 1)))
		var dur: float = _sanitize_durability(stack.get("durability", DEFAULT_MAX_DURABILITY))
		var rem: int = int(inventory.call("add_item", item_id, count, quality, dur))
		if rem > 0:
			leftovers.append(Contracts.make_item_stack(item_id, rem, quality, dur))

	items = leftovers
	claimed.emit(grave_uid, owner_peer_id, items.size())
	if items.is_empty():
		emptied.emit(grave_uid)
		if auto_free_when_empty and is_inside_tree():
			queue_free()
	return _duplicate_items(items)


func interact(player: Node = null) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var inv_var: Variant = player.get("inventory")
	if inv_var == null:
		return false
	var before_count: int = get_item_count()
	claim(inv_var)
	return get_item_count() < before_count or items.is_empty()


func get_prompt() -> String:
	var stacks: int = items.size()
	if owner_name.is_empty():
		return "Claim Gravestone (%d)" % stacks
	return "Claim %s's Grave (%d)" % [owner_name, stacks]


func is_empty() -> bool:
	return items.is_empty()


func get_stack_count() -> int:
	return items.size()


func get_item_count() -> int:
	var total: int = 0
	for stack: Dictionary in items:
		total += maxi(0, int(stack.get("count", 0)))
	return total


func to_dict() -> Dictionary:
	return {
		"grave_uid": grave_uid,
		"owner_peer_id": owner_peer_id,
		"owner_name": owner_name,
		"pos": [
			_sanitize_coord(position.x),
			_sanitize_coord(position.y),
			_sanitize_coord(position.z),
		],
		"items": _duplicate_items(items),
		"created_time_s": created_time_s if is_finite(created_time_s) else 0.0,
	}


func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	grave_uid = str(d.get("grave_uid", grave_uid)).strip_edges()
	owner_peer_id = int(d.get("owner_peer_id", 0))
	owner_name = str(d.get("owner_name", "")).strip_edges()
	position = _parse_pos(d.get("pos", Vector3.ZERO))
	var raw_items: Variant = d.get("items", [])
	items = _sanitize_items(raw_items as Array) if (raw_items is Array) else []
	var ts: float = float(d.get("created_time_s", 0.0))
	created_time_s = ts if is_finite(ts) else 0.0
	if not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	_ensure_collision()
	if _visual_root == null or not is_instance_valid(_visual_root):
		_build_visual()
	elif _label != null and is_instance_valid(_label):
		_label.text = _format_label_text()


func _sanitize_items(raw: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Variant in raw:
		if not (entry is Dictionary):
			continue
		var sd: Dictionary = entry as Dictionary
		var item_id: String = str(sd.get("item_id", "")).strip_edges()
		var cnt: int = int(sd.get("count", 0))
		if item_id.is_empty() or cnt <= 0:
			continue
		var q: int = maxi(1, int(sd.get("quality", 1)))
		var dur: float = _sanitize_durability(sd.get("durability", DEFAULT_MAX_DURABILITY))
		out.append(Contracts.make_item_stack(item_id, cnt, q, dur))
	return out


func _duplicate_items(src: Array[Dictionary]) -> Array:
	var out: Array = []
	for stack: Dictionary in src:
		out.append(stack.duplicate(true))
	return out


func _sanitize_durability(raw: Variant) -> float:
	if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
		return DEFAULT_MAX_DURABILITY
	var f: float = float(raw)
	if not is_finite(f):
		return DEFAULT_MAX_DURABILITY
	return clampf(f, 0.0, 100000.0)


func _sanitize_coord(v: float) -> float:
	if not is_finite(v):
		return 0.0
	return clampf(v, -MAX_COORD_ABS, MAX_COORD_ABS)


func _sanitize_pos_vec3(v: Vector3) -> Vector3:
	return Vector3(_sanitize_coord(v.x), _sanitize_coord(v.y), _sanitize_coord(v.z))


func _parse_pos(raw: Variant) -> Vector3:
	if raw is Vector3:
		return _sanitize_pos_vec3(raw as Vector3)
	if raw is Array:
		var arr: Array = raw as Array
		if arr.size() >= 3:
			return Vector3(
				_sanitize_coord(float(arr[0])),
				_sanitize_coord(float(arr[1])),
				_sanitize_coord(float(arr[2]))
			)
	if raw is Dictionary:
		var dd: Dictionary = raw as Dictionary
		return Vector3(
			_sanitize_coord(float(dd.get("x", 0.0))),
			_sanitize_coord(float(dd.get("y", 0.0))),
			_sanitize_coord(float(dd.get("z", 0.0)))
		)
	return Vector3.ZERO
