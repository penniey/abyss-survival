class_name PortalVFX
extends Node3D

## Framed waystone portal using the canonical portal_vortex.gdshader swirl
## inside a sculpted carved stone ring shaded with SlimeMat (zero StandardMaterial3D,
## zero black outlines, never a plain glowing disc).
##
## Headless-safe: dummy renderer builds full node hierarchy and ShaderMaterials cleanly.

const VORTEX_SHADER_PATH: String = "res://shaders/portal_vortex.gdshader"
const NOISE_TEX_PATH: String = "res://assets/textures/floor1/f1_shared_noise.png"
const STONE_TEX_PATH: String = "res://assets/textures/floor1/nb3_wall_albedo.png"

const _VORTEX_SHADER: Shader = preload("res://shaders/portal_vortex.gdshader")

static var _noise_tex: Texture2D = null
static var _fallback_noise_tex: Texture2D = null

var _radius: float = 1.4
var _center_y: float = 1.72
var _active: bool = true
var _active_blend: float = 1.0
var _time_s: float = 0.0

var _pal_active: Dictionary = {}
var _pal_dormant: Dictionary = {}
var _base_energy: float = 1.85
var _base_swirl_speed: float = 0.60
var _base_core_dark: float = 0.62

var _vortex_mesh: MeshInstance3D = null
var _vortex_mat: ShaderMaterial = null
var _ring_mesh: MeshInstance3D = null
var _ring_mat: ShaderMaterial = null
var _crown_mesh: MeshInstance3D = null
var _crown_mat: ShaderMaterial = null
var _plinth_mesh: MeshInstance3D = null


static func spawn(
	parent: Node,
	pos: Vector3,
	yaw: float = 0.0,
	radius: float = 1.4,
	palette: Dictionary = {}
) -> PortalVFX:
	if parent == null or not is_instance_valid(parent):
		return null
	var node := new()
	node.name = "PortalVFX"
	node.rotation = Vector3(0.0, yaw, 0.0)
	node._setup(maxf(radius, 0.55), palette)

	parent.add_child(node)
	if parent.is_inside_tree():
		node.global_position = pos
	else:
		node.position = pos
	return node


static func make_palette_from_accent(accent: Color, asleep: bool = false) -> Dictionary:
	var h: float = accent.h
	var s: float = maxf(accent.s, 0.68)
	var is_warm: bool = h < 0.20 or h > 0.85
	var is_gold: bool = h >= 0.085 and h <= 0.19
	var deep_h: float = fposmod(h + (-0.062 if is_gold else (-0.035 if is_warm else 0.032)), 1.0)
	var mid_h: float = fposmod(h + (-0.044 if is_gold else (-0.018 if is_warm else 0.012)), 1.0)
	var bright_h: float = fposmod(h + (-0.024 if is_gold else (0.012 if is_warm else -0.008)), 1.0)

	if asleep:
		var deep_a := Color.from_hsv(deep_h, clampf(s * 0.82, 0.45, 0.88), 0.075, 1.0)
		var mid_a := Color.from_hsv(mid_h, clampf(s * 0.72, 0.40, 0.80), 0.22, 1.0)
		var bright_a := Color.from_hsv(bright_h, clampf(s * 0.68, 0.38, 0.76), 0.48, 1.0)
		var white_a: Color = bright_a.lerp(Color(0.82, 0.86, 0.92, 1.0), 0.45)
		white_a.a = 1.0
		return {"deep": deep_a, "mid": mid_a, "bright": bright_a, "white": white_a}

	var deep_v: float = 0.085 if is_gold else 0.115
	var mid_v: float = 0.44 if is_gold else 0.56
	var bright_v: float = 0.96 if is_gold else 1.0
	var deep := Color.from_hsv(deep_h, clampf(s * 1.15, 0.80, 1.0), deep_v, 1.0)
	var mid := Color.from_hsv(mid_h, clampf(s * 1.12, 0.82, 1.0), mid_v, 1.0)
	var bright := Color.from_hsv(bright_h, clampf(s * 1.00, 0.74, 0.96), bright_v, 1.0)
	var tint_w := Color(1.0, 0.95, 0.82, 1.0) if is_gold else (Color(1.0, 0.97, 0.90, 1.0) if is_warm else Color(0.90, 0.99, 1.0, 1.0))
	var white: Color = bright.lerp(tint_w, 0.66)
	white.a = 1.0
	return {"deep": deep, "mid": mid, "bright": bright, "white": white}


func _setup(radius: float, palette: Dictionary) -> void:
	_radius = radius
	var ring_thick: float = maxf(_radius * 0.17, 0.18)
	var plinth_h: float = maxf(_radius * 0.18, 0.22)
	_center_y = plinth_h * 0.72 + _radius + ring_thick * 0.82

	_base_energy = clampf(float(palette.get("energy", 1.88)), 0.35, 3.0)
	_base_swirl_speed = clampf(float(palette.get("swirl_speed", 0.60)), 0.05, 2.0)
	_base_core_dark = clampf(float(palette.get("core_dark", 0.60)), 0.0, 0.95)
	_active = bool(palette.get("active", true))
	_active_blend = 1.0 if _active else 0.0
	_time_s = fmod(float(absi(hash(Vector2i(int(radius * 100.0), 7))) % 314) * 0.1, 31.4)

	_resolve_palettes(palette)

	# 1. Vortex membrane using canonical portal_vortex.gdshader directly.
	_vortex_mat = ShaderMaterial.new()
	_vortex_mat.shader = _VORTEX_SHADER
	_vortex_mat.set_shader_parameter("noise_tex", _get_noise_tex())
	_vortex_mat.set_shader_parameter("t", _time_s)
	_vortex_mat.set_shader_parameter("stretch", Vector2.ONE)
	_vortex_mat.set_shader_parameter("unbound", false)

	var disc := QuadMesh.new()
	var open_diam: float = (_radius + ring_thick * 0.16) * 2.0
	disc.size = Vector2(open_diam, open_diam)

	_vortex_mesh = MeshInstance3D.new()
	_vortex_mesh.name = "PortalVortexMembrane"
	_vortex_mesh.mesh = disc
	_vortex_mesh.material_override = _vortex_mat
	_vortex_mesh.position = Vector3(0.0, _center_y, 0.0)
	_vortex_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vortex_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_vortex_mesh)

	# 2. Carved stone ring frame + keystone blocks shaded with SlimeMat (no outlines, no StandardMaterial3D).
	var bright_col: Color = _pal_active["bright"] as Color
	var stone_opts: Dictionary = {
		"preset": "stone_prop",
		"albedo_tex": STONE_TEX_PATH if ResourceLoader.exists(STONE_TEX_PATH) else null,
		"base_color": Color.WHITE if ResourceLoader.exists(STONE_TEX_PATH) else Color(0.56, 0.62, 0.72, 1.0),
		"matte_shine": 0.24,
		"edge_strength": 0.36,
		"under_fade": 0.30,
		"emissive_cover": 0.42,
		"emissive_tint": bright_col,
		"emissive_strength": 0.65 if _active else 0.08,
	}
	_ring_mat = SlimeMat.make_cel(stone_opts)

	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.name = "StoneRingFrame"
	_ring_mesh.mesh = _build_stone_ring_mesh(_radius, ring_thick)
	_ring_mesh.material_override = _ring_mat
	_ring_mesh.position = Vector3(0.0, _center_y, 0.0)
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_ring_mesh)

	# 3. Grounded carved stone plinth base beneath the ring.
	var plinth_mat: ShaderMaterial = SlimeMat.make_cel({
		"preset": "stone_prop",
		"albedo_tex": STONE_TEX_PATH if ResourceLoader.exists(STONE_TEX_PATH) else null,
		"base_color": Color.WHITE if ResourceLoader.exists(STONE_TEX_PATH) else Color(0.50, 0.56, 0.66, 1.0),
		"edge_strength": 0.36,
		"under_fade": 0.32,
	})
	_plinth_mesh = MeshInstance3D.new()
	_plinth_mesh.name = "StonePlinth"
	_plinth_mesh.mesh = _build_plinth_mesh(_radius * 1.18, plinth_h, ring_thick * 2.65)
	_plinth_mesh.material_override = plinth_mat
	_plinth_mesh.position = Vector3(0.0, plinth_h * 0.5, 0.0)
	_plinth_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_plinth_mesh)

	# 4. Faceted crown crystal gem at top of the stone ring.
	_crown_mat = SlimeMat.make_cel({
		"preset": "crystal",
		"base_color": bright_col.lerp(Color.WHITE, 0.22),
		"emissive_tint": bright_col,
		"emissive_strength": 1.15 if _active else 0.12,
		"self_glow": 0.56 if _active else 0.14,
	})
	_crown_mesh = MeshInstance3D.new()
	_crown_mesh.name = "CrownCrystal"
	_crown_mesh.mesh = _build_crown_gem_mesh(ring_thick * 0.72)
	_crown_mesh.material_override = _crown_mat
	_crown_mesh.position = Vector3(0.0, _center_y + _radius + ring_thick * 1.48, 0.0)
	_crown_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crown_mesh)

	_apply_vortex_state()


func _ready() -> void:
	set_process(true)


func _process(delta: float) -> void:
	var target: float = 1.0 if _active else 0.0
	if not is_equal_approx(_active_blend, target):
		_active_blend = move_toward(_active_blend, target, delta * 2.4)
		_apply_vortex_state()
	var spd: float = lerpf(_base_swirl_speed * 0.22, _base_swirl_speed, _active_blend)
	_time_s += delta * maxf(spd / maxf(_base_swirl_speed, 0.01), 0.18)
	if _vortex_mat != null:
		_vortex_mat.set_shader_parameter("t", _time_s)
	if _crown_mesh != null:
		_crown_mesh.rotation.y += delta * (1.2 if _active else 0.18)


func set_active(active: bool) -> void:
	_active = active
	_active_blend = 1.0 if active else 0.0
	_apply_vortex_state()


func is_active() -> bool:
	return _active


func set_palette(palette: Dictionary) -> void:
	if palette.has("energy"):
		_base_energy = clampf(float(palette["energy"]), 0.35, 3.0)
	if palette.has("swirl_speed"):
		_base_swirl_speed = clampf(float(palette["swirl_speed"]), 0.05, 2.0)
	if palette.has("core_dark"):
		_base_core_dark = clampf(float(palette["core_dark"]), 0.0, 0.95)
	_resolve_palettes(palette)
	_apply_vortex_state()


func get_radius() -> float:
	return _radius


func get_vortex_material() -> ShaderMaterial:
	return _vortex_mat


func get_ring_mesh_instance() -> MeshInstance3D:
	return _ring_mesh


func _resolve_palettes(palette: Dictionary) -> void:
	if palette.has("deep") and palette.has("mid") and palette.has("bright"):
		var deep_c: Color = palette["deep"] as Color
		var mid_c: Color = palette["mid"] as Color
		var bright_c: Color = palette["bright"] as Color
		var white_c: Color = palette.get("white", bright_c.lerp(Color(0.92, 0.99, 1.0, 1.0), 0.68)) as Color
		_pal_active = {"deep": deep_c, "mid": mid_c, "bright": bright_c, "white": white_c}
		_pal_dormant = make_palette_from_accent(bright_c, true)
		return
	var accent: Color = palette.get("accent", Color(0.24, 0.88, 1.0, 1.0)) as Color
	_pal_active = make_palette_from_accent(accent, false)
	if palette.has("deep"):
		_pal_active["deep"] = palette["deep"]
	if palette.has("mid"):
		_pal_active["mid"] = palette["mid"]
	if palette.has("bright"):
		_pal_active["bright"] = palette["bright"]
	if palette.has("white"):
		_pal_active["white"] = palette["white"]
	_pal_dormant = make_palette_from_accent(_pal_active["bright"] as Color, true)


func _apply_vortex_state() -> void:
	if _vortex_mat == null:
		return
	var b: float = clampf(_active_blend, 0.0, 1.0)
	var deep_c: Color = (_pal_dormant["deep"] as Color).lerp(_pal_active["deep"] as Color, b)
	var mid_c: Color = (_pal_dormant["mid"] as Color).lerp(_pal_active["mid"] as Color, b)
	var bright_c: Color = (_pal_dormant["bright"] as Color).lerp(_pal_active["bright"] as Color, b)
	var white_c: Color = (_pal_dormant["white"] as Color).lerp(_pal_active["white"] as Color, b)

	_vortex_mat.set_shader_parameter("deep_color", deep_c)
	_vortex_mat.set_shader_parameter("mid_color", mid_c)
	_vortex_mat.set_shader_parameter("bright_color", bright_c)
	_vortex_mat.set_shader_parameter("white_color", white_c)
	_vortex_mat.set_shader_parameter("energy", lerpf(_base_energy * 0.30, _base_energy, b))
	_vortex_mat.set_shader_parameter("swirl_speed", lerpf(_base_swirl_speed * 0.22, _base_swirl_speed, b))
	_vortex_mat.set_shader_parameter("core_dark", lerpf(0.86, _base_core_dark, b))

	if _ring_mat != null:
		_ring_mat.set_shader_parameter("emissive_tint", bright_c)
		_ring_mat.set_shader_parameter("emissive_strength", lerpf(0.08, 0.65, b))
	if _crown_mat != null:
		_crown_mat.set_shader_parameter("base_color", bright_c.lerp(Color.WHITE, 0.20))
		_crown_mat.set_shader_parameter("emissive_tint", bright_c)
		_crown_mat.set_shader_parameter("emissive_strength", lerpf(0.10, 1.15, b))
		_crown_mat.set_shader_parameter("self_glow", lerpf(0.14, 0.56, b))


static func _get_noise_tex() -> Texture2D:
	if _noise_tex != null:
		return _noise_tex
	if ResourceLoader.exists(NOISE_TEX_PATH):
		var loaded := load(NOISE_TEX_PATH) as Texture2D
		if loaded != null:
			_noise_tex = loaded
			return _noise_tex
	if _fallback_noise_tex != null:
		return _fallback_noise_tex
	# Deterministic soft fallback if noise PNG is ever moved.
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for y: int in range(64):
		for x: int in range(64):
			var r: float = rng.randf()
			var g: float = rng.randf()
			var b: float = rng.randf()
			img.set_pixel(x, y, Color(r, g, b, 1.0))
	_fallback_noise_tex = ImageTexture.create_from_image(img)
	return _fallback_noise_tex


## Sculpted beveled octagonal torus ring + 8 carved stone keystone lugs framing the portal opening.
static func _build_stone_ring_mesh(inner_r: float, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	const SEG_RING: int = 28
	const SEG_PROF: int = 8
	var mid_r: float = inner_r + thick * 0.72
	var rx: float = thick * 0.72
	var rz: float = thick * 0.96

	var rows: Array = []
	for i: int in range(SEG_RING + 1):
		var a: float = TAU * float(i) / float(SEG_RING)
		var radial := Vector3(cos(a), sin(a), 0.0)
		var row: Array[Vector3] = []
		var nrow: Array[Vector3] = []
		for j: int in range(SEG_PROF + 1):
			var p: float = TAU * float(j) / float(SEG_PROF) + PI * 0.125
			var off_r: float = cos(p) * rx
			var off_z: float = sin(p) * rz
			row.append(radial * (mid_r + off_r) + Vector3(0.0, 0.0, off_z))
			nrow.append((radial * (cos(p) / maxf(rx, 0.01)) + Vector3(0.0, 0.0, sin(p) / maxf(rz, 0.01))).normalized())
		rows.append([row, nrow])

	for i: int in range(SEG_RING):
		var u0: float = float(i) * 4.0 / float(SEG_RING)
		var u1: float = float(i + 1) * 4.0 / float(SEG_RING)
		var r0: Array = rows[i][0]
		var n0: Array = rows[i][1]
		var r1: Array = rows[i + 1][0]
		var n1: Array = rows[i + 1][1]
		for j: int in range(SEG_PROF):
			var v0: float = float(j) / float(SEG_PROF)
			var v1: float = float(j + 1) / float(SEG_PROF)
			st.set_normal(n0[j]); st.set_uv(Vector2(u0, v0)); st.add_vertex(r0[j])
			st.set_normal(n1[j]); st.set_uv(Vector2(u1, v0)); st.add_vertex(r1[j])
			st.set_normal(n1[j + 1]); st.set_uv(Vector2(u1, v1)); st.add_vertex(r1[j + 1])

			st.set_normal(n0[j]); st.set_uv(Vector2(u0, v0)); st.add_vertex(r0[j])
			st.set_normal(n1[j + 1]); st.set_uv(Vector2(u1, v1)); st.add_vertex(r1[j + 1])
			st.set_normal(n0[j + 1]); st.set_uv(Vector2(u0, v1)); st.add_vertex(r0[j + 1])

	# 8 carved stone keystone lugs for unmistakable storybook gate silhouette.
	var lug_r: float = inner_r + thick * 1.18
	for k: int in range(8):
		var a: float = TAU * float(k) / 8.0 + PI * 0.25
		var basis := Basis(Vector3.BACK, a)
		var center := Vector3(cos(a) * lug_r, sin(a) * lug_r, 0.0)
		_append_oriented_box(st, center, basis, Vector3(thick * 0.56, thick * 0.52, thick * 2.15))

	st.generate_tangents()
	var mesh: ArrayMesh = st.commit()
	mesh.resource_name = "PortalStoneRing"
	return mesh


static func _build_plinth_mesh(half_w: float, height: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_oriented_box(st, Vector3.ZERO, Basis.IDENTITY, Vector3(half_w * 2.0, height, depth))
	_append_oriented_box(st, Vector3(0.0, height * 0.42, 0.0), Basis.IDENTITY, Vector3(half_w * 1.72, height * 0.50, depth * 0.82))
	var mesh: ArrayMesh = st.commit()
	mesh.resource_name = "PortalPlinth"
	return mesh


static func _build_crown_gem_mesh(size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var eq: Array[Vector3] = [
		Vector3(size * 0.72, 0.0, 0.0),
		Vector3(0.0, 0.0, size * 0.56),
		Vector3(-size * 0.72, 0.0, 0.0),
		Vector3(0.0, 0.0, -size * 0.56),
	]
	var top := Vector3(0.0, size * 1.35, 0.0)
	var bot := Vector3(0.0, -size * 0.95, 0.0)
	for f: int in range(4):
		var a: Vector3 = eq[f]
		var b: Vector3 = eq[(f + 1) % 4]
		var nu: Vector3 = (b - top).cross(a - top).normalized()
		st.set_normal(nu); st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(top)
		st.set_normal(nu); st.set_uv(Vector2(1.0, 0.5)); st.add_vertex(b)
		st.set_normal(nu); st.set_uv(Vector2(0.0, 0.5)); st.add_vertex(a)

		var nd: Vector3 = (a - bot).cross(b - bot).normalized()
		st.set_normal(nd); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(bot)
		st.set_normal(nd); st.set_uv(Vector2(0.0, 0.5)); st.add_vertex(a)
		st.set_normal(nd); st.set_uv(Vector2(1.0, 0.5)); st.add_vertex(b)
	var mesh: ArrayMesh = st.commit()
	mesh.resource_name = "PortalCrownGem"
	return mesh


static func _append_oriented_box(st: SurfaceTool, center: Vector3, basis: Basis, size: Vector3) -> void:
	var h: Vector3 = size * 0.5
	var corners: Array[Vector3] = [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z),
		Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var face_defs: Array[Array] = [
		[4, 5, 6, 7, Vector3.BACK],
		[1, 0, 3, 2, Vector3.FORWARD],
		[5, 1, 2, 6, Vector3.RIGHT],
		[0, 4, 7, 3, Vector3.LEFT],
		[7, 6, 2, 3, Vector3.UP],
		[0, 1, 5, 4, Vector3.DOWN],
	]
	for fd: Array in face_defs:
		var n_local: Vector3 = fd[4] as Vector3
		var n_world: Vector3 = (basis * n_local).normalized()
		var idx: Array[int] = [int(fd[0]), int(fd[1]), int(fd[2]), int(fd[0]), int(fd[2]), int(fd[3])]
		var uvs: Array[Vector2] = [
			Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0),
			Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0),
		]
		for k: int in range(6):
			st.set_normal(n_world)
			st.set_uv(uvs[k])
			st.add_vertex(center + basis * corners[idx[k]])
