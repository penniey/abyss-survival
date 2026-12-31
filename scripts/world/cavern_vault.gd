class_name CavernVault
extends Node3D

## Colossal distant subterranean ceiling vault enclosing the 2400 m world.
##
## No sky dome, no sun disc, and zero StandardMaterial3D: uses Slime-Style calm
## stone shaders (e_stone.gdshader for masonry dome/arches and anime_cel.gdshader
## for hanging stalactite silhouettes and distant bioluminescent ceiling veins).

const VAULT_RADIUS_M: float = 1380.0
const VAULT_SKIRT_Y: float = 145.0
const VAULT_RIM_Y: float = 290.0
const VAULT_ZENITH_Y: float = 360.0
const RADIAL_RINGS: int = 16
const ANGULAR_SEGS: int = 48

const STALACTITE_COUNT: int = 144
const RIM_ARCH_COUNT: int = 12
const SPECKLE_COUNT_PER_BIOME: int = 140

const SHADER_E_STONE: String = "res://shaders/e_stone.gdshader"
const SHADER_ANIME_CEL: String = "res://shaders/anime_cel.gdshader"

const TEX_WALL_ALBEDO: String = "res://assets/textures/stratum_e/e_wall_albedo.png"
const TEX_WALL_NORMAL: String = "res://assets/textures/stratum_e/e_wall_normal.png"
const TEX_MOSS_ALBEDO: String = "res://assets/textures/stratum_e/e_loam_albedo.png"
const TEX_NOISE: String = "res://assets/textures/floor1/f1_shared_noise.png"

var _built: bool = false
var _vault_mesh: MeshInstance3D = null
var _stalactites_mm: MultiMeshInstance3D = null
var _arches_mm: MultiMeshInstance3D = null
var _speckle_mms: Array[MultiMeshInstance3D] = []
var _stalactite_count: int = 0
var _arch_count: int = 0
var _speckle_count: int = 0


func _ready() -> void:
	name = "CavernVault"
	if not _built:
		build_vault()


## Builds the ceiling dome, rim arches, hanging stalactites, and faint mineral star veins.
func build_vault(seed_value: int = 42069) -> void:
	if _built:
		return
	_built = true

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value + 7133)

	var stone_mat: ShaderMaterial = _make_vault_stone_material()
	var rock_mat: ShaderMaterial = _make_stalactite_material()

	_vault_mesh = MeshInstance3D.new()
	_vault_mesh.name = "VaultDome"
	_vault_mesh.mesh = _build_dome_mesh(rng)
	_vault_mesh.material_override = stone_mat
	_vault_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vault_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_vault_mesh)

	_stalactites_mm = _build_stalactites(rng, rock_mat)
	add_child(_stalactites_mm)

	_arches_mm = _build_rim_arches(stone_mat)
	add_child(_arches_mm)

	# Three subtle mineral vein palettes matching Hollows, Mycelial, and Gilded regions.
	var biome_veins: Array[Dictionary] = [
		{"name": "HollowsVeins", "color": Color(0.46, 0.84, 0.96, 1.0), "angle_min": -PI, "angle_max": PI, "r_max": 600.0},
		{"name": "MycelialVeins", "color": Color(0.36, 0.88, 0.68, 1.0), "angle_min": PI * 0.75, "angle_max": PI * 1.75, "r_max": 1240.0},
		{"name": "GildedVeins", "color": Color(0.92, 0.70, 0.40, 1.0), "angle_min": -PI * 0.25, "angle_max": PI * 0.75, "r_max": 1240.0},
	]
	for spec in biome_veins:
		var mm_node: MultiMeshInstance3D = _build_vein_speckles(
			rng,
			String(spec["name"]),
			spec["color"] as Color,
			float(spec["angle_min"]),
			float(spec["angle_max"]),
			float(spec["r_max"])
		)
		_speckle_mms.append(mm_node)
		add_child(mm_node)


func get_stats() -> Dictionary:
	return {
		"built": _built,
		"radius_m": VAULT_RADIUS_M,
		"zenith_y": VAULT_ZENITH_Y,
		"rim_y": VAULT_RIM_Y,
		"stalactites": _stalactite_count,
		"rim_arches": _arch_count,
		"vein_speckles": _speckle_count,
		"has_standard_material": has_standard_material(),
	}


func has_standard_material() -> bool:
	return _check_standard_mat_recursive(self)


func _check_standard_mat_recursive(node: Node) -> bool:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override is StandardMaterial3D:
			return true
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var sm: Material = mi.get_surface_override_material(s)
				if sm is StandardMaterial3D:
					return true
				var bm: Material = mi.mesh.surface_get_material(s)
				if bm is StandardMaterial3D:
					return true
	elif node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		if mmi.material_override is StandardMaterial3D:
			return true
		if mmi.multimesh != null and mmi.multimesh.mesh != null:
			var mesh: Mesh = mmi.multimesh.mesh
			for s in range(mesh.get_surface_count()):
				if mesh.surface_get_material(s) is StandardMaterial3D:
					return true
	for child in node.get_children():
		if _check_standard_mat_recursive(child):
			return true
	return false


func _make_vault_stone_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_E_STONE) as Shader
	mat.set_shader_parameter("wall_tex", load(TEX_WALL_ALBEDO) as Texture2D)
	mat.set_shader_parameter("wall_n", load(TEX_WALL_NORMAL) as Texture2D)
	mat.set_shader_parameter("moss_tex", load(TEX_MOSS_ALBEDO) as Texture2D)
	mat.set_shader_parameter("noise_tex", load(TEX_NOISE) as Texture2D)
	mat.set_shader_parameter("tile", 96.0)
	mat.set_shader_parameter("snap", 0.0)
	mat.set_shader_parameter("plain", 0.55)
	mat.set_shader_parameter("tint", Color(0.68, 0.76, 0.84, 1.0))
	mat.set_shader_parameter("saturation", 0.42)
	mat.set_shader_parameter("moss_tint", Color(0.32, 0.48, 0.44, 1.0))
	mat.set_shader_parameter("moss_amount", 0.22)
	mat.set_shader_parameter("top_y", VAULT_ZENITH_Y)
	mat.set_shader_parameter("hemi_gain", 0.72)
	mat.set_shader_parameter("normal_depth", 0.35)
	return mat


func _make_stalactite_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_ANIME_CEL) as Shader
	mat.set_shader_parameter("use_texture", true)
	mat.set_shader_parameter("albedo_tex", load(TEX_WALL_ALBEDO) as Texture2D)
	mat.set_shader_parameter("map_mode", 2)
	mat.set_shader_parameter("map_tile", 0.025)
	mat.set_shader_parameter("base_color", Color(0.34, 0.42, 0.52, 1.0))
	mat.set_shader_parameter("albedo_saturation", 0.55)
	mat.set_shader_parameter("edge_strength", 0.24)
	mat.set_shader_parameter("under_fade", 0.36)
	mat.set_shader_parameter("rim_intensity", 0.06)
	mat.set_shader_parameter("self_glow", 0.22)
	mat.set_shader_parameter("light_gain", 0.14)
	return mat


func _make_vein_material(vein_color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_ANIME_CEL) as Shader
	mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("base_color", vein_color)
	mat.set_shader_parameter("albedo_saturation", 1.0)
	mat.set_shader_parameter("edge_strength", 0.0)
	mat.set_shader_parameter("under_fade", 0.0)
	mat.set_shader_parameter("rim_intensity", 0.0)
	mat.set_shader_parameter("self_glow", 1.0)
	mat.set_shader_parameter("light_gain", 0.0)
	return mat


static func _sample_ceiling_y(x: float, z: float) -> float:
	var r: float = sqrt(x * x + z * z)
	var u: float = clampf(r / VAULT_RADIUS_M, 0.0, 1.0)
	# Broad flattened dome from +360 m zenith to +290 m rim arches, dropping down past terrain rim at r = 1380 m.
	var base_y: float = VAULT_ZENITH_Y - (VAULT_ZENITH_Y - VAULT_RIM_Y) * pow(u, 2.2)
	if u > 0.88:
		var skirt_t: float = (u - 0.88) / 0.12
		base_y = lerpf(base_y, VAULT_SKIRT_Y, skirt_t * skirt_t)
	var ridge_a: float = sin(x * 0.0041 + z * 0.0029) * cos(z * 0.0037 - x * 0.0021)
	var ridge_b: float = sin(x * 0.0093 - z * 0.0071)
	var relief: float = (ridge_a * 14.0 + ridge_b * 5.0) * (1.0 - smoothstep(0.86, 1.0, u))
	return base_y + relief


func _build_dome_mesh(_rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var ring_verts: Array[PackedVector3Array] = []
	var ring_uvs: Array[PackedVector2Array] = []

	for r_idx in range(RADIAL_RINGS + 1):
		var u: float = float(r_idx) / float(RADIAL_RINGS)
		var rad: float = u * VAULT_RADIUS_M
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		verts.resize(ANGULAR_SEGS + 1)
		uvs.resize(ANGULAR_SEGS + 1)

		for a_idx in range(ANGULAR_SEGS + 1):
			var ang: float = TAU * float(a_idx) / float(ANGULAR_SEGS)
			var x: float = cos(ang) * rad
			var z: float = sin(ang) * rad
			var y: float = _sample_ceiling_y(x, z)
			verts[a_idx] = Vector3(x, y, z)
			uvs[a_idx] = Vector2(float(a_idx) / float(ANGULAR_SEGS), u)

		ring_verts.append(verts)
		ring_uvs.append(uvs)

	# Winding order: Godot 4 front faces are CW when viewed from inside (below the dome).
	for r_idx in range(RADIAL_RINGS):
		var v_in: PackedVector3Array = ring_verts[r_idx]
		var v_out: PackedVector3Array = ring_verts[r_idx + 1]
		var uv_in: PackedVector2Array = ring_uvs[r_idx]
		var uv_out: PackedVector2Array = ring_uvs[r_idx + 1]

		for a_idx in range(ANGULAR_SEGS):
			var p00: Vector3 = v_in[a_idx]
			var p01: Vector3 = v_in[a_idx + 1]
			var p10: Vector3 = v_out[a_idx]
			var p11: Vector3 = v_out[a_idx + 1]

			var t00: Vector2 = uv_in[a_idx]
			var t01: Vector2 = uv_in[a_idx + 1]
			var t10: Vector2 = uv_out[a_idx]
			var t11: Vector2 = uv_out[a_idx + 1]

			if r_idx > 0:
				_add_tri_inward(st, p00, p01, p11, t00, t01, t11)
			_add_tri_inward(st, p00, p11, p10, t00, t11, t10)

	st.generate_normals()
	return st.commit()


static func _add_tri_inward(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uva: Vector2,
	uvb: Vector2,
	uvc: Vector2
) -> void:
	# Ensure CW winding facing downward/inward toward (0, 0, 0) in Godot 4 RH coords:
	# front_normal = (c - a).cross(b - a).
	var mid: Vector3 = (a + b + c) / 3.0
	var to_origin: Vector3 = (Vector3(0.0, 20.0, 0.0) - mid).normalized()
	var fn: Vector3 = (c - a).cross(b - a)
	if fn.dot(to_origin) < 0.0:
		st.set_uv(uva)
		st.add_vertex(a)
		st.set_uv(uvc)
		st.add_vertex(c)
		st.set_uv(uvb)
		st.add_vertex(b)
	else:
		st.set_uv(uva)
		st.add_vertex(a)
		st.set_uv(uvb)
		st.add_vertex(b)
		st.set_uv(uvc)
		st.add_vertex(c)


func _build_stalactites(rng: RandomNumberGenerator, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var cone_mesh: ArrayMesh = _create_stalactite_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cone_mesh
	mm.instance_count = STALACTITE_COUNT

	for i in range(STALACTITE_COUNT):
		var rad: float = lerpf(110.0, 1210.0, sqrt(rng.randf()))
		var ang: float = rng.randf_range(0.0, TAU)
		var x: float = cos(ang) * rad
		var z: float = sin(ang) * rad
		var ceil_y: float = _sample_ceiling_y(x, z)
		var length_m: float = rng.randf_range(28.0, 88.0) * lerpf(0.85, 1.30, rad / 1210.0)
		var girth_m: float = rng.randf_range(9.0, 28.0) * lerpf(0.90, 1.45, rad / 1210.0)
		var basis := Basis.from_euler(Vector3(
			rng.randf_range(-0.07, 0.07),
			rng.randf_range(0.0, TAU),
			rng.randf_range(-0.07, 0.07)
		))
		basis = basis.scaled(Vector3(girth_m, length_m, girth_m))
		# Sink top slightly into the ceiling vault so stalactites never float.
		mm.set_instance_transform(i, Transform3D(basis, Vector3(x, ceil_y + 10.0, z)))

	_stalactite_count = STALACTITE_COUNT
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "VaultStalactites"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mmi


func _create_stalactite_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	const SIDES: int = 7
	const RINGS: int = 4
	var rings: Array[PackedVector3Array] = []
	for ri in range(RINGS):
		var t: float = float(ri) / float(RINGS)
		var r_scale: float = pow(1.0 - t, 1.25)
		var y: float = -t
		var pts := PackedVector3Array()
		pts.resize(SIDES)
		for si in range(SIDES):
			var a: float = TAU * float(si) / float(SIDES)
			var fluted: float = 0.86 + 0.24 * sin(a * 3.0 + float(ri) * 1.1)
			pts[si] = Vector3(cos(a) * r_scale * fluted, y, sin(a) * r_scale * fluted)
		rings.append(pts)

	var tip := Vector3(0.0, -1.0, 0.0)
	for ri in range(RINGS - 1):
		var upper: PackedVector3Array = rings[ri]
		var lower: PackedVector3Array = rings[ri + 1]
		for si in range(SIDES):
			var nsi: int = (si + 1) % SIDES
			_add_tri_outward_from_axis(st, upper[si], upper[nsi], lower[nsi])
			_add_tri_outward_from_axis(st, upper[si], lower[nsi], lower[si])

	var last_ring: PackedVector3Array = rings[RINGS - 1]
	for si in range(SIDES):
		var nsi: int = (si + 1) % SIDES
		_add_tri_outward_from_axis(st, last_ring[si], last_ring[nsi], tip)

	st.generate_normals()
	return st.commit()


func _build_rim_arches(mat: ShaderMaterial) -> MultiMeshInstance3D:
	var rib_mesh: ArrayMesh = _create_rim_arch_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rib_mesh
	mm.instance_count = RIM_ARCH_COUNT

	for i in range(RIM_ARCH_COUNT):
		var ang: float = TAU * float(i) / float(RIM_ARCH_COUNT) + 0.14
		var basis := Basis.from_euler(Vector3(0.0, -ang, 0.0))
		mm.set_instance_transform(i, Transform3D(basis, Vector3.ZERO))

	_arch_count = RIM_ARCH_COUNT
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "VaultRimArches"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mmi


func _create_rim_arch_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Monumental curved buttress rib along +X from perimeter cliff rim into ceiling vault.
	const SEGS: int = 8
	var centers: Array[Vector3] = []
	var half_w: PackedFloat32Array = PackedFloat32Array()
	var half_h: PackedFloat32Array = PackedFloat32Array()

	for i in range(SEGS + 1):
		var t: float = float(i) / float(SEGS)
		var r: float = lerpf(1310.0, 910.0, t)
		var y: float = lerpf(170.0, _sample_ceiling_y(r, 0.0) + 12.0, smoothstep(0.0, 1.0, t))
		centers.append(Vector3(r, y, 0.0))
		half_w.append(lerpf(56.0, 26.0, t))
		half_h.append(lerpf(42.0, 22.0, t))

	for i in range(SEGS):
		var c0: Vector3 = centers[i]
		var c1: Vector3 = centers[i + 1]
		var w0: float = half_w[i]
		var w1: float = half_w[i + 1]
		var h0: float = half_h[i]
		var h1: float = half_h[i + 1]

		var b0l := c0 + Vector3(0.0, -h0, -w0)
		var b0r := c0 + Vector3(0.0, -h0, w0)
		var t0l := c0 + Vector3(0.0, h0, -w0)
		var t0r := c0 + Vector3(0.0, h0, w0)

		var b1l := c1 + Vector3(0.0, -h1, -w1)
		var b1r := c1 + Vector3(0.0, -h1, w1)
		var t1l := c1 + Vector3(0.0, h1, -w1)
		var t1r := c1 + Vector3(0.0, h1, w1)

		var seg_mid: Vector3 = (c0 + c1) * 0.5
		# Underside + left/right silhouette faces oriented outward from the rib centerline.
		_add_quad_outward_from_center(st, b0l, b0r, b1r, b1l, seg_mid)
		_add_quad_outward_from_center(st, t0l, b0l, b1l, t1l, seg_mid)
		_add_quad_outward_from_center(st, b0r, t0r, t1r, b1r, seg_mid)

	st.generate_normals()
	return st.commit()


func _build_vein_speckles(
	rng: RandomNumberGenerator,
	node_name: String,
	vein_color: Color,
	angle_min: float,
	angle_max: float,
	r_max: float
) -> MultiMeshInstance3D:
	var speck_mesh := SphereMesh.new()
	speck_mesh.radius = 1.0
	speck_mesh.height = 1.2
	speck_mesh.radial_segments = 6
	speck_mesh.rings = 3

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = speck_mesh
	mm.instance_count = SPECKLE_COUNT_PER_BIOME

	for i in range(SPECKLE_COUNT_PER_BIOME):
		var rad: float = lerpf(80.0, r_max, sqrt(rng.randf()))
		var ang: float = rng.randf_range(angle_min, angle_max)
		var x: float = cos(ang) * rad
		var z: float = sin(ang) * rad
		var ceil_y: float = _sample_ceiling_y(x, z)
		var sz: float = rng.randf_range(0.9, 2.6)
		var stretch: float = rng.randf_range(0.85, 2.4)
		var basis := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0))
		basis = basis.scaled(Vector3(sz * stretch, sz * 0.45, sz))
		# Embed cleanly beneath the dome face so mineral pinpricks read like distant stars.
		mm.set_instance_transform(i, Transform3D(basis, Vector3(x, ceil_y - 1.2, z)))

	_speckle_count += SPECKLE_COUNT_PER_BIOME
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = _make_vein_material(vein_color)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mmi


static func _add_tri_outward_from_axis(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var mid: Vector3 = (a + b + c) / 3.0
	var out_dir: Vector3 = Vector3(mid.x, -0.25, mid.z).normalized()
	var fn: Vector3 = (c - a).cross(b - a)
	if fn.dot(out_dir) < 0.0:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)


static func _add_quad_outward_from_center(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	center: Vector3
) -> void:
	var mid: Vector3 = (a + b + c + d) * 0.25
	var out_dir: Vector3 = (mid - center).normalized()
	var fn: Vector3 = (c - a).cross(b - a)
	if fn.dot(out_dir) < 0.0:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
		st.add_vertex(a)
		st.add_vertex(d)
		st.add_vertex(c)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(d)
