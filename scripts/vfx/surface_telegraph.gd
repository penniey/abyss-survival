class_name SurfaceTelegraph
extends Node3D

## Surface-conforming depth-buffer box-projected AoE ground telegraph & pool VFX.
## Uses vfx_surface_project.gdshaderinc via vfx_ground_ring_proj_ink + vfx_ground_ring_proj_add
## with pure Y yaw and PROJ_HEIGHT = 8.5m so rings wrap cleanly across ramps, ledges, and cliff rocks
## instead of floating as rigid flat quads.
##
## Headless-safe: dummy renderer creates the full Node3D + BoxMesh + ShaderMaterial graph
## without crashes or GPU-only assumptions.

const PROJ_HEIGHT: float = 8.5
const SHADER_INK_PATH: String = "res://shaders/vfx_ground_ring_proj_ink.gdshader"
const SHADER_ADD_PATH: String = "res://shaders/vfx_ground_ring_proj_add.gdshader"

const _SHADER_INK: Shader = preload("res://shaders/vfx_ground_ring_proj_ink.gdshader")
const _SHADER_ADD: Shader = preload("res://shaders/vfx_ground_ring_proj_add.gdshader")

static var _unit_box: BoxMesh = null

var _radius: float = 2.0
var _duration_s: float = 1.0
var _elapsed: float = 0.0
var _is_pool: bool = false
var _auto_free: bool = true
var _base_ink_opacity: float = 0.84
var _base_add_intensity: float = 1.24

var _ink_mesh: MeshInstance3D = null
var _add_mesh: MeshInstance3D = null
var _ink_mat: ShaderMaterial = null
var _add_mat: ShaderMaterial = null

var _inner_ink_mesh: MeshInstance3D = null
var _inner_add_mesh: MeshInstance3D = null
var _inner_ink_mat: ShaderMaterial = null
var _inner_add_mat: ShaderMaterial = null


static func get_unit_box_mesh() -> BoxMesh:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3(1.0, 1.0, 1.0)
	return _unit_box


static func spawn_circle(
	parent: Node,
	pos: Vector3,
	radius: float,
	duration_s: float,
	color: Color = Color(1.0, 0.36, 0.16, 1.0)
) -> SurfaceTelegraph:
	if parent == null or not is_instance_valid(parent):
		return null
	var node := new()
	node.name = "SurfaceTelegraph_Circle"
	var safe_r: float = maxf(radius, 0.25)
	var safe_dur: float = maxf(duration_s, 0.10)
	var sat := Color(clampf(color.r, 0.0, 1.0), clampf(color.g, 0.0, 1.0), clampf(color.b, 0.0, 1.0), 1.0)
	var ink_col: Color = _derive_ink_color(sat)
	var ink_mid: Color = ink_col.lerp(sat, 0.28)
	var edge_col: Color = sat.darkened(0.22)
	var core_col: Color = sat.lerp(Color(1.0, 0.96, 0.88, 1.0), 0.62)

	node._configure(
		safe_r,
		safe_dur,
		false,
		ink_col,
		ink_mid,
		core_col,
		sat,
		edge_col,
		0.84,
		1.24,
		3.4,
		fmod(absf(pos.x * 0.73 + pos.z * 1.19), TAU)
	)
	_attach_at_pos(parent, node, pos)
	return node


static func spawn_toxic_pool(
	parent: Node,
	pos: Vector3,
	radius: float,
	duration_s: float
) -> SurfaceTelegraph:
	if parent == null or not is_instance_valid(parent):
		return null
	var node := new()
	node.name = "SurfaceTelegraph_ToxicPool"
	var safe_r: float = maxf(radius, 0.35)
	var safe_dur: float = maxf(duration_s, 0.25)
	# Murky dark-emerald oil backing + organic chartreuse-acid veins (ACES-safe).
	var ink_col := Color(0.025, 0.095, 0.045, 1.0)
	var ink_mid := Color(0.11, 0.24, 0.09, 1.0)
	var edge_col := Color(0.08, 0.56, 0.14, 1.0)
	var mid_col := Color(0.38, 0.94, 0.14, 1.0)
	var core_col := Color(0.84, 1.0, 0.44, 1.0)

	node._configure(
		safe_r,
		safe_dur,
		true,
		ink_col,
		ink_mid,
		core_col,
		mid_col,
		edge_col,
		0.88,
		1.16,
		2.8,
		fmod(absf(pos.x * 0.91 + pos.z * 0.57) + 1.4, TAU)
	)
	_attach_at_pos(parent, node, pos)
	return node


func _ready() -> void:
	# Always enforce pure Y yaw (no -90 deg X tilt on box projection volumes).
	rotation.x = 0.0
	rotation.z = 0.0
	set_process(true)


func _configure(
	radius: float,
	duration_s: float,
	is_pool: bool,
	ink_col: Color,
	ink_mid: Color,
	core_col: Color,
	mid_col: Color,
	edge_col: Color,
	ink_opacity: float,
	add_intensity: float,
	scroll_speed: float,
	seed_v: float
) -> void:
	_radius = radius
	_duration_s = duration_s
	_is_pool = is_pool
	_elapsed = 0.0
	_base_ink_opacity = clampf(ink_opacity, 0.0, 1.0)
	_base_add_intensity = clampf(add_intensity, 0.1, 1.35)

	_ink_mat = _make_ink_mat(ink_col, ink_mid, _base_ink_opacity, scroll_speed, seed_v)
	_add_mat = _make_add_mat(core_col, mid_col, edge_col, _base_add_intensity, scroll_speed * 1.25, seed_v + 0.6)

	var diameter: float = _radius * 2.0
	_ink_mesh = _make_proj_box("ProjInk", _ink_mat, diameter)
	_add_mesh = _make_proj_box("ProjAdd", _add_mat, diameter)
	add_child(_ink_mesh)
	add_child(_add_mesh)

	if _is_pool:
		# Second phase-shifted inner projection box so toxic pools churn continuously across slopes.
		var inner_edge := Color(0.28, 0.14, 0.42, 1.0) # Subtle violet spore pocket accent
		_inner_ink_mat = _make_ink_mat(ink_col, Color(0.14, 0.08, 0.18, 1.0), _base_ink_opacity * 0.85, scroll_speed * 0.85, seed_v + 2.3)
		_inner_add_mat = _make_add_mat(core_col, mid_col, inner_edge, _base_add_intensity * 0.92, scroll_speed * 1.1, seed_v + 2.9)
		_inner_ink_mesh = _make_proj_box("ProjPoolInnerInk", _inner_ink_mat, diameter * 0.78)
		_inner_add_mesh = _make_proj_box("ProjPoolInnerAdd", _inner_add_mat, diameter * 0.78)
		add_child(_inner_ink_mesh)
		add_child(_inner_add_mesh)

	_apply_frame(0.0)


func _process(delta: float) -> void:
	if has_meta("manual_time"):
		return
	_elapsed += delta
	_apply_frame(minf(_elapsed, _duration_s))
	if _auto_free and _elapsed >= _duration_s:
		queue_free()


func _apply_frame(t_sec: float) -> void:
	var norm_t: float = clampf(t_sec / maxf(_duration_s, 0.001), 0.0, 1.0)
	if not _is_pool:
		var prog: float = norm_t
		if _ink_mat != null:
			_ink_mat.set_shader_parameter("progress", prog)
		if _add_mat != null:
			_add_mat.set_shader_parameter("progress", prog)
	else:
		# Smooth fade in/out envelope while shader progress oscillates within visible band (0.28..0.58).
		var fade_in: float = clampf(t_sec / minf(0.28, _duration_s * 0.25), 0.0, 1.0)
		var fade_out: float = clampf((_duration_s - t_sec) / minf(0.45, _duration_s * 0.30), 0.0, 1.0)
		var env: float = minf(fade_in, fade_out)
		var p_outer: float = 0.44 + 0.14 * sin(t_sec * 2.1)
		var p_inner: float = 0.36 + 0.16 * sin(t_sec * 2.8 + 1.9)
		if _ink_mat != null:
			_ink_mat.set_shader_parameter("progress", p_outer)
			_ink_mat.set_shader_parameter("opacity", _base_ink_opacity * env)
		if _add_mat != null:
			_add_mat.set_shader_parameter("progress", p_outer)
			_add_mat.set_shader_parameter("intensity", maxf(0.1, _base_add_intensity * env))
		if _inner_ink_mat != null:
			_inner_ink_mat.set_shader_parameter("progress", p_inner)
			_inner_ink_mat.set_shader_parameter("opacity", _base_ink_opacity * 0.85 * env)
		if _inner_add_mat != null:
			_inner_add_mat.set_shader_parameter("progress", p_inner)
			_inner_add_mat.set_shader_parameter("intensity", maxf(0.1, _base_add_intensity * 0.92 * env))
		if _add_mesh != null:
			_add_mesh.rotation = Vector3(0.0, t_sec * 0.38, 0.0)
		if _inner_add_mesh != null:
			_inner_add_mesh.rotation = Vector3(0.0, -t_sec * 0.52, 0.0)


func set_progress(p: float) -> void:
	_elapsed = clampf(p, 0.0, 1.0) * _duration_s
	_apply_frame(_elapsed)


func set_radius(new_radius: float) -> void:
	_radius = maxf(new_radius, 0.25)
	var diameter: float = _radius * 2.0
	if _ink_mesh != null:
		_ink_mesh.scale = Vector3(diameter, PROJ_HEIGHT, diameter)
	if _add_mesh != null:
		_add_mesh.scale = Vector3(diameter, PROJ_HEIGHT, diameter)
	if _inner_ink_mesh != null:
		_inner_ink_mesh.scale = Vector3(diameter * 0.78, PROJ_HEIGHT, diameter * 0.78)
	if _inner_add_mesh != null:
		_inner_add_mesh.scale = Vector3(diameter * 0.78, PROJ_HEIGHT, diameter * 0.78)


func set_yaw(yaw_rad: float) -> void:
	rotation = Vector3(0.0, yaw_rad, 0.0)


func get_radius() -> float:
	return _radius


func get_duration() -> float:
	return _duration_s


func stop() -> void:
	_auto_free = false
	set_process(false)


func _make_proj_box(node_name: String, mat: ShaderMaterial, diameter: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = get_unit_box_mesh()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.rotation = Vector3.ZERO
	mi.scale = Vector3(diameter, PROJ_HEIGHT, diameter)
	return mi


func _make_ink_mat(
	ink_col: Color,
	ink_mid: Color,
	opacity: float,
	scroll_speed: float,
	seed_v: float
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _SHADER_INK
	mat.render_priority = -1
	mat.set_shader_parameter("ink_color", ink_col)
	mat.set_shader_parameter("mid_color", ink_mid)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("opacity", opacity)
	mat.set_shader_parameter("scroll_speed", scroll_speed)
	mat.set_shader_parameter("seed_v", seed_v)
	return mat


func _make_add_mat(
	core_col: Color,
	mid_col: Color,
	edge_col: Color,
	intensity: float,
	scroll_speed: float,
	seed_v: float
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _SHADER_ADD
	mat.render_priority = 0
	mat.set_shader_parameter("core_color", core_col)
	mat.set_shader_parameter("mid_color", mid_col)
	mat.set_shader_parameter("edge_color", edge_col)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("scroll_speed", scroll_speed)
	mat.set_shader_parameter("seed_v", seed_v)
	return mat


static func _derive_ink_color(accent: Color) -> Color:
	var h: float = accent.h
	var is_warm: bool = h < 0.20 or h > 0.85
	var shift_h: float = fposmod(h + (-0.04 if is_warm else 0.03), 1.0)
	return Color.from_hsv(shift_h, clampf(accent.s * 0.92, 0.35, 0.95), 0.10, 1.0)


static func _attach_at_pos(parent: Node, node: Node3D, pos: Vector3) -> void:
	parent.add_child(node)
	if parent.is_inside_tree():
		node.global_position = pos
	else:
		node.position = pos
	node.rotation = Vector3(0.0, node.rotation.y, 0.0)
