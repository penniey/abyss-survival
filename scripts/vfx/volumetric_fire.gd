class_name VolumetricFire
extends Node3D

## Real 3D box-raymarched volumetric fire (f1_fire.gdshader) with optional glowing coal bed
## (f1_fire_coals.gdshader) and flickering OmniLight3D registered with LightBudgetManager.
## Zero billboard fire cards; zero StandardMaterial3D.
##
## Headless-safe: dummy renderer constructs meshes, materials, and optional light cleanly.

const FIRE_SHADER_PATH: String = "res://shaders/f1_fire.gdshader"
const COALS_SHADER_PATH: String = "res://shaders/f1_fire_coals.gdshader"

const _FIRE_SHADER: Shader = preload("res://shaders/f1_fire.gdshader")
const _COALS_SHADER: Shader = preload("res://shaders/f1_fire_coals.gdshader")

static var _flame_mesh: ArrayMesh = null
static var _candle_mesh: ArrayMesh = null
static var _coal_mesh: ArrayMesh = null
static var _coal_mat: ShaderMaterial = null
static var _flame_mats: Dictionary = {}
static var _seq: int = 0

var _flame_mi: MeshInstance3D = null
var _coals_mi: MeshInstance3D = null
var _light: OmniLight3D = null
var _light_mgr: Node = null
var _base_energy: float = 0.0
var _t: float = 0.0
var _phase: float = 0.0
var _flicker_accum: float = 0.0


static func spawn(
	parent: Node,
	pos: Vector3,
	size: float = 1.0,
	opts: Dictionary = {}
) -> VolumetricFire:
	if parent == null or not is_instance_valid(parent):
		return null

	var node := new()
	node.name = "VolumetricFire"
	var s: float = maxf(size, 0.12)
	node.scale = Vector3.ONE * s
	node.rotation = Vector3(0.0, deg_to_rad(float(opts.get("yaw", 0.0))), 0.0)

	_seq += 1
	var pos_seed: float = fposmod(
		float(absi(hash(Vector3i(roundi(pos.x * 10.0), roundi(pos.y * 10.0), roundi(pos.z * 10.0)))) % 997) * 0.01
		+ float(_seq) * 0.6180339887,
		1.0
	)
	node._phase = pos_seed * TAU

	var spd: float = clampf(float(opts.get("speed", 1.0)), 0.2, 3.0)
	var inten: float = clampf(float(opts.get("intensity", 1.0)), 0.2, 4.0)
	var tongues: int = clampi(int(opts.get("tongues", 6)), 0, 6)
	var custom_palette: bool = (
		opts.has("col_edge")
		or opts.has("col_mid")
		or opts.has("col_hot")
		or opts.has("col_core")
		or opts.has("fire_seed")
	)

	var flame_mat: ShaderMaterial
	if custom_palette:
		flame_mat = ShaderMaterial.new()
		flame_mat.shader = _FIRE_SHADER
		flame_mat.render_priority = 2
		flame_mat.set_shader_parameter("fire_seed", float(opts.get("fire_seed", pos_seed)))
		flame_mat.set_shader_parameter("speed", spd)
		flame_mat.set_shader_parameter("intensity", inten)
		flame_mat.set_shader_parameter("tongues", tongues)
		if opts.has("col_edge"):
			flame_mat.set_shader_parameter("col_edge", opts["col_edge"])
		if opts.has("col_mid"):
			flame_mat.set_shader_parameter("col_mid", opts["col_mid"])
		if opts.has("col_hot"):
			flame_mat.set_shader_parameter("col_hot", opts["col_hot"])
		if opts.has("col_core"):
			flame_mat.set_shader_parameter("col_core", opts["col_core"])
	else:
		flame_mat = _get_flame_mat(spd, inten, tongues)

	var flame_mi := MeshInstance3D.new()
	flame_mi.name = "Flame"
	flame_mi.mesh = _get_flame_mesh(0 if tongues == 0 else 6)
	flame_mi.material_override = flame_mat
	flame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	flame_mi.visibility_range_end = float(opts.get("visibility_range", 64.0))
	node.add_child(flame_mi)
	node._flame_mi = flame_mi

	# Optional glowing coal bed scaled in meters independently of flame height.
	var coals_r: float = _resolve_coals_radius(opts, s)
	if coals_r > 0.0:
		var coals_mi := MeshInstance3D.new()
		coals_mi.name = "Coals"
		coals_mi.mesh = _get_coal_mesh()
		coals_mi.material_override = _get_coal_mat()
		coals_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		coals_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		coals_mi.visibility_range_end = float(opts.get("visibility_range", 64.0))
		coals_mi.scale = Vector3.ONE * (coals_r / s)
		node.add_child(coals_mi)
		node._coals_mi = coals_mi

	parent.add_child(node)
	if parent.is_inside_tree():
		node.global_position = pos
	else:
		node.position = pos

	# Optional flickering OmniLight3D registered with LightBudgetManager when provided.
	var should_spawn_light: bool = (
		not bool(opts.get("no_light", false))
		and (
			opts.has("light_color")
			or opts.has("light_energy")
			or opts.has("light_range")
			or opts.has("light_mgr")
		)
	)
	if should_spawn_light:
		var default_energy: float = 1.8 * clampf(s, 0.5, 2.5)
		var l_energy: float = float(opts.get("light_energy", default_energy))
		if l_energy > 0.0:
			var l_color: Color = opts.get("light_color", Color(1.0, 0.56, 0.22, 1.0)) as Color
			var l_range: float = maxf(float(opts.get("light_range", clampf(7.5 * s, 4.0, 18.0))), 1.0)
			var omni := OmniLight3D.new()
			omni.name = "FireLight"
			omni.light_color = l_color
			omni.light_energy = l_energy
			omni.omni_range = l_range
			omni.omni_attenuation = 1.4
			omni.position = Vector3(0.0, 0.55, 0.0)
			omni.distance_fade_enabled = true
			omni.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
			omni.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
			omni.distance_fade_shadow = Contracts.LIGHT_FADE_BEGIN
			omni.shadow_enabled = false
			node.add_child(omni)
			node._light = omni
			node._base_energy = l_energy

			var mgr_variant: Variant = opts.get("light_mgr", null)
			if mgr_variant is Node and is_instance_valid(mgr_variant):
				var mgr := mgr_variant as Node
				if mgr.has_method("register_light"):
					var priority: int = int(opts.get("light_priority", 2))
					var wants_shadow: bool = bool(opts.get("wants_shadow", s >= 0.9))
					mgr.call("register_light", omni, priority, wants_shadow)
					node._light_mgr = mgr

	return node


func _ready() -> void:
	set_process(_light != null)


func _process(delta: float) -> void:
	if _light == null or not is_instance_valid(_light):
		set_process(false)
		return
	if not is_visible_in_tree() or not _light.visible:
		return
	_t += delta
	_flicker_accum += delta
	if _flicker_accum < 0.033:
		return
	_flicker_accum = 0.0
	var flicker: float = (
		1.0
		+ 0.075 * sin(_t * 11.3 + _phase)
		+ 0.045 * sin(_t * 23.7 + _phase * 1.7)
		+ 0.025 * sin(_t * 5.1 + _phase * 0.6)
	)
	_light.light_energy = _base_energy * flicker


func _exit_tree() -> void:
	if _light != null and is_instance_valid(_light) and _light_mgr != null and is_instance_valid(_light_mgr):
		if _light_mgr.has_method("unregister_light"):
			_light_mgr.call("unregister_light", _light)
	_light_mgr = null


func get_light() -> OmniLight3D:
	return _light


func get_flame_mesh_instance() -> MeshInstance3D:
	return _flame_mi


func get_coals_mesh_instance() -> MeshInstance3D:
	return _coals_mi


func set_light_energy(energy: float) -> void:
	_base_energy = maxf(energy, 0.0)
	if _light != null and is_instance_valid(_light):
		_light.light_energy = _base_energy


static func clear_caches() -> void:
	_flame_mesh = null
	_candle_mesh = null
	_coal_mesh = null
	_coal_mat = null
	_flame_mats.clear()


static func _resolve_coals_radius(opts: Dictionary, flame_size: float) -> float:
	if not opts.has("coals"):
		return 0.0
	var raw: Variant = opts["coals"]
	if raw is bool:
		return 0.36 * flame_size if bool(raw) else 0.0
	if raw is float or raw is int:
		return maxf(float(raw), 0.0)
	return 0.0


static func _get_flame_mat(spd: float, inten: float, tongues: int) -> ShaderMaterial:
	var key: String = "%.2f_%.2f_%d" % [snappedf(spd, 0.05), snappedf(inten, 0.05), tongues]
	if _flame_mats.has(key):
		return _flame_mats[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _FIRE_SHADER
	m.set_shader_parameter("fire_seed", 0.0)
	m.set_shader_parameter("speed", spd)
	m.set_shader_parameter("intensity", inten)
	m.set_shader_parameter("tongues", tongues)
	m.render_priority = 2
	_flame_mats[key] = m
	return m


static func _get_flame_mesh(sparks: int) -> ArrayMesh:
	if sparks <= 0:
		if _candle_mesh == null:
			_candle_mesh = _build_fire_box_mesh(0)
		return _candle_mesh
	if _flame_mesh == null:
		_flame_mesh = _build_fire_box_mesh(6)
	return _flame_mesh


## Mesh contract for f1_fire.gdshader:
## UV2.x = 1.0 for raymarch box (WIDE = 0.62, TOP = 1.44, base = -0.12),
## UV2.x = 4.0 and UV2.y = seed for rising spiral spark quads.
static func _build_fire_box_mesh(sparks: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := Vector3(-0.62, -0.12, -0.62)
	var hi := Vector3(0.62, 1.44, 0.62)
	st.set_uv(Vector2.ZERO)
	st.set_uv2(Vector2(1.0, 0.0))
	var faces: Array[Array] = [
		[0, 1, 3, 2],
		[5, 4, 6, 7],
		[4, 0, 2, 6],
		[1, 5, 7, 3],
		[2, 3, 7, 6],
		[4, 5, 1, 0],
	]
	for f: Array in faces:
		for k: int in [0, 1, 2, 0, 2, 3]:
			var c: int = int(f[k])
			st.add_vertex(Vector3(
				hi.x if (c & 1) != 0 else lo.x,
				hi.y if (c & 2) != 0 else lo.y,
				lo.z if (c & 4) != 0 else hi.z
			))
	for i: int in range(sparks):
		st.set_uv2(Vector2(4.0, fposmod(0.07 + float(i) * 0.17, 1.0)))
		var quad: Array[Vector2] = [
			Vector2(-0.5, -0.5),
			Vector2(0.5, -0.5),
			Vector2(0.5, 0.5),
			Vector2(-0.5, -0.5),
			Vector2(0.5, 0.5),
			Vector2(-0.5, 0.5),
		]
		for corner: Vector2 in quad:
			st.set_uv(corner + Vector2(0.5, 0.5))
			st.add_vertex(Vector3(corner.x, corner.y, 0.0))
	var mesh: ArrayMesh = st.commit()
	mesh.resource_name = "VolumetricFireBox"
	mesh.custom_aabb = AABB(Vector3(-0.7, -0.12, -0.7), Vector3(1.4, 1.6, 1.4))
	return mesh


static func _get_coal_mat() -> ShaderMaterial:
	if _coal_mat == null:
		_coal_mat = ShaderMaterial.new()
		_coal_mat.shader = _COALS_SHADER
	return _coal_mat


## Mound of chunky flat-cut coals (radius ~1.0) matching f1_fire_coals.gdshader (UV2.x = lump seed).
static func _get_coal_mesh() -> ArrayMesh:
	if _coal_mesh != null:
		return _coal_mesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var spots: Array[Vector3] = [Vector3(0.0, 0.12, 0.0)]
	var rings: Array[Array] = [[6, 0.42, 0.06], [10, 0.78, -0.04]]
	for ring: Array in rings:
		var count: int = int(ring[0])
		var rad: float = float(ring[1])
		var y_base: float = float(ring[2])
		for i: int in range(count):
			var a: float = TAU * (float(i) + rng.randf_range(-0.25, 0.25)) / float(count)
			spots.append(Vector3(cos(a) * rad, y_base + rng.randf_range(-0.03, 0.04), sin(a) * rad))

	const LON: int = 12
	const LAT: int = 8
	for spot: Vector3 in spots:
		var lump_size: float = rng.randf_range(0.20, 0.29)
		var turn := Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
		var cuts: Array[Vector3] = []
		for i: int in range(7):
			cuts.append(Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized())
		var pts: Array[Vector3] = []
		var nrm: Array[Vector3] = []
		for j: int in range(LAT + 1):
			for i: int in range(LON):
				var th: float = PI * float(j) / float(LAT)
				var fi: float = TAU * float(i) / float(LON)
				var d := Vector3(sin(th) * cos(fi), cos(th), sin(th) * sin(fi))
				var r: float = 1.0
				var n: Vector3 = d
				for cut: Vector3 in cuts:
					var k: float = d.dot(cut)
					if k > 0.74:
						r = minf(r, 0.74 / k)
						n = n.lerp(cut, smoothstep(0.74, 0.90, k))
				pts.append(spot + (turn * (d * r)) * lump_size * Vector3(1.1, 0.8, 1.0))
				nrm.append((turn * n).normalized())
		st.set_uv2(Vector2(rng.randf(), 0.0))
		for j: int in range(LAT):
			for i: int in range(LON):
				var i_next: int = (i + 1) % LON
				var q: Array[int] = [
					j * LON + i,
					j * LON + i_next,
					(j + 1) * LON + i_next,
					(j + 1) * LON + i,
				]
				for k: int in [0, 1, 2, 0, 2, 3]:
					var v: int = q[k]
					st.set_uv(Vector2(0.0, clampf((pts[v].y + 0.20) / 0.5, 0.0, 1.0)))
					st.set_normal(nrm[v])
					st.add_vertex(pts[v])

	st.index()
	_coal_mesh = st.commit()
	_coal_mesh.resource_name = "VolumetricFireCoals"
	return _coal_mesh
