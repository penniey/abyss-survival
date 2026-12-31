class_name CavernVault
extends Node3D

## Distant open-sky anime fantasy horizon vista enclosing the 2400 m world.
##
## Replaces the closed ceiling dome so the bright anime Sky shines overhead while
## framing the horizon with three Slime-Style MultiMesh layers (zero black outlines,
## zero StandardMaterial3D):
##   1. 48 monumental mossy karst rock spires rising out of a cloud sea (r = 760..1320 m).
##   2. 18 floating citadel / ruin islands hovering in the sky (r = 520..1180 m, y = 115..245 m).
##   3. Soft sunlit off-white cloud bank puffs ringing the horizon (r = 720..1280 m, y = 65..125 m).

const KARST_SPIRE_COUNT: int = 48
const FLOATING_ISLAND_COUNT: int = 18
const CLOUD_PUFF_COUNT: int = 72

const KARST_R_MIN: float = 760.0
const KARST_R_MAX: float = 1320.0
const ISLAND_R_MIN: float = 520.0
const ISLAND_R_MAX: float = 1180.0
const CLOUD_R_MIN: float = 720.0
const CLOUD_R_MAX: float = 1280.0

const SHADER_ANIME_CEL: String = "res://shaders/anime_cel.gdshader"
const TEX_ROCK_CLIFF: String = "res://assets/textures/arena/rock_cliff_albedo.png"
const TEX_WALL_ALBEDO: String = "res://assets/textures/stratum_e/e_wall_albedo.png"

var _built: bool = false
var _karst_mm: MultiMeshInstance3D = null
var _islands_mm: MultiMeshInstance3D = null
var _island_ruins_mm: MultiMeshInstance3D = null
var _clouds_mm: MultiMeshInstance3D = null
var _spire_count: int = 0
var _island_count: int = 0
var _cloud_count: int = 0


func _ready() -> void:
	name = "CavernVault"
	if not _built:
		build_vault()


## Builds the open-sky horizon vista: karst spires, floating ruin islands, and sunlit cloud sea.
func build_vault(seed_value: int = 42069) -> void:
	if _built:
		return
	_built = true

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value + 7133)

	var karst_mat: ShaderMaterial = _make_karst_material()
	var island_rock_mat: ShaderMaterial = _make_island_rock_material()
	var ruin_mat: ShaderMaterial = _make_ruin_material()
	var cloud_mat: ShaderMaterial = _make_cloud_material()

	_karst_mm = _build_karst_spires(rng, karst_mat)
	add_child(_karst_mm)

	var island_pair: Dictionary = _build_floating_islands(rng, island_rock_mat, ruin_mat)
	_islands_mm = island_pair["islands"] as MultiMeshInstance3D
	_island_ruins_mm = island_pair["ruins"] as MultiMeshInstance3D
	add_child(_islands_mm)
	add_child(_island_ruins_mm)

	_clouds_mm = _build_cloud_sea(rng, cloud_mat)
	add_child(_clouds_mm)


func get_stats() -> Dictionary:
	return {
		"built": _built,
		"open_sky": true,
		"karst_spires": _spire_count,
		"floating_islands": _island_count,
		"cloud_puffs": _cloud_count,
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
				if mi.get_surface_override_material(s) is StandardMaterial3D:
					return true
				if mi.mesh.surface_get_material(s) is StandardMaterial3D:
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


func _make_karst_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_ANIME_CEL) as Shader
	var tex := load(TEX_ROCK_CLIFF) as Texture2D
	mat.set_shader_parameter("use_texture", tex != null)
	if tex != null:
		mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("map_mode", 2)
	mat.set_shader_parameter("map_tile", 0.045)
	mat.set_shader_parameter("base_color", Color(0.76, 0.88, 0.78, 1.0))
	mat.set_shader_parameter("albedo_saturation", 0.78)
	mat.set_shader_parameter("edge_strength", 0.24)
	mat.set_shader_parameter("under_fade", 0.30)
	mat.set_shader_parameter("rim_color", Color(0.84, 0.94, 0.98, 1.0))
	mat.set_shader_parameter("rim_intensity", 0.16)
	mat.set_shader_parameter("self_glow", 0.22)
	mat.set_shader_parameter("light_gain", 0.42)
	return mat


func _make_island_rock_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_ANIME_CEL) as Shader
	var tex := load(TEX_ROCK_CLIFF) as Texture2D
	mat.set_shader_parameter("use_texture", tex != null)
	if tex != null:
		mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("map_mode", 2)
	mat.set_shader_parameter("map_tile", 0.06)
	mat.set_shader_parameter("base_color", Color(0.72, 0.86, 0.76, 1.0))
	mat.set_shader_parameter("albedo_saturation", 0.76)
	mat.set_shader_parameter("edge_strength", 0.26)
	mat.set_shader_parameter("under_fade", 0.36)
	mat.set_shader_parameter("rim_color", Color(0.86, 0.95, 1.0, 1.0))
	mat.set_shader_parameter("rim_intensity", 0.18)
	mat.set_shader_parameter("self_glow", 0.24)
	mat.set_shader_parameter("light_gain", 0.44)
	return mat


func _make_ruin_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_ANIME_CEL) as Shader
	var tex := load(TEX_WALL_ALBEDO) as Texture2D
	mat.set_shader_parameter("use_texture", tex != null)
	if tex != null:
		mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("map_mode", 2)
	mat.set_shader_parameter("map_tile", 0.10)
	mat.set_shader_parameter("base_color", Color(0.92, 0.90, 0.84, 1.0))
	mat.set_shader_parameter("albedo_saturation", 0.48)
	mat.set_shader_parameter("edge_strength", 0.22)
	mat.set_shader_parameter("under_fade", 0.24)
	mat.set_shader_parameter("rim_color", Color(0.98, 0.96, 0.88, 1.0))
	mat.set_shader_parameter("rim_intensity", 0.18)
	mat.set_shader_parameter("self_glow", 0.28)
	mat.set_shader_parameter("light_gain", 0.48)
	return mat


func _make_cloud_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_ANIME_CEL) as Shader
	mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("base_color", Color(0.933, 0.961, 0.988, 1.0)) # #eef5fc
	mat.set_shader_parameter("albedo_saturation", 0.35)
	mat.set_shader_parameter("edge_strength", 0.10)
	mat.set_shader_parameter("under_fade", 0.20)
	mat.set_shader_parameter("rim_color", Color(1.0, 0.98, 0.94, 1.0))
	mat.set_shader_parameter("rim_intensity", 0.18)
	mat.set_shader_parameter("self_glow", 0.55)
	mat.set_shader_parameter("light_gain", 0.38)
	return mat


func _build_karst_spires(rng: RandomNumberGenerator, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var mesh: ArrayMesh = _create_karst_spire_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = KARST_SPIRE_COUNT

	for i in range(KARST_SPIRE_COUNT):
		var ang: float = (TAU * float(i) / float(KARST_SPIRE_COUNT)) + rng.randf_range(-0.06, 0.06)
		var rad: float = rng.randf_range(KARST_R_MIN, KARST_R_MAX)
		var x: float = cos(ang) * rad
		var z: float = sin(ang) * rad
		var top_y: float = rng.randf_range(140.0, 280.0)
		var height: float = top_y + 40.0
		var width: float = rng.randf_range(28.0, 68.0)
		var basis := Basis.from_euler(Vector3(
			rng.randf_range(-0.05, 0.05),
			rng.randf_range(0.0, TAU),
			rng.randf_range(-0.05, 0.05)
		))
		basis = basis.scaled(Vector3(width, height, width * rng.randf_range(0.75, 1.35)))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(x, -40.0, z)))

	_spire_count = KARST_SPIRE_COUNT
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "VistaKarstSpires"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mmi


func _build_floating_islands(
	rng: RandomNumberGenerator,
	rock_mat: ShaderMaterial,
	ruin_mat: ShaderMaterial
) -> Dictionary:
	var island_mesh: ArrayMesh = _create_floating_island_mesh()
	var ruin_mesh: ArrayMesh = _create_ruin_silhouette_mesh()

	var imm := MultiMesh.new()
	imm.transform_format = MultiMesh.TRANSFORM_3D
	imm.mesh = island_mesh
	imm.instance_count = FLOATING_ISLAND_COUNT

	var rmm := MultiMesh.new()
	rmm.transform_format = MultiMesh.TRANSFORM_3D
	rmm.mesh = ruin_mesh
	rmm.instance_count = FLOATING_ISLAND_COUNT

	for i in range(FLOATING_ISLAND_COUNT):
		var ang: float = (TAU * float(i) / float(FLOATING_ISLAND_COUNT)) + rng.randf_range(-0.14, 0.14)
		var rad: float = rng.randf_range(ISLAND_R_MIN, ISLAND_R_MAX)
		var y: float = rng.randf_range(115.0, 245.0)
		var sc_xz: float = rng.randf_range(26.0, 58.0)
		var sc_y: float = rng.randf_range(22.0, 48.0)
		var yaw: float = rng.randf_range(0.0, TAU)
		var pos := Vector3(cos(ang) * rad, y, sin(ang) * rad)

		var i_basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc_xz, sc_y, sc_xz * rng.randf_range(0.80, 1.20)))
		imm.set_instance_transform(i, Transform3D(i_basis, pos))

		var r_basis := Basis(Vector3.UP, yaw + 0.4).scaled(Vector3(sc_xz * 0.42, sc_y * 0.55, sc_xz * 0.42))
		rmm.set_instance_transform(i, Transform3D(r_basis, pos + Vector3(0.0, sc_y * 0.18, 0.0)))

	_island_count = FLOATING_ISLAND_COUNT

	var i_mmi := MultiMeshInstance3D.new()
	i_mmi.name = "VistaFloatingIslands"
	i_mmi.multimesh = imm
	i_mmi.material_override = rock_mat
	i_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	i_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	var r_mmi := MultiMeshInstance3D.new()
	r_mmi.name = "VistaFloatingRuins"
	r_mmi.multimesh = rmm
	r_mmi.material_override = ruin_mat
	r_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	return {"islands": i_mmi, "ruins": r_mmi}


func _build_cloud_sea(rng: RandomNumberGenerator, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var cloud_mesh := SphereMesh.new()
	cloud_mesh.radius = 1.0
	cloud_mesh.height = 0.72
	cloud_mesh.radial_segments = 12
	cloud_mesh.rings = 6

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cloud_mesh
	mm.instance_count = CLOUD_PUFF_COUNT

	for i in range(CLOUD_PUFF_COUNT):
		var ang: float = (TAU * float(i) / float(CLOUD_PUFF_COUNT)) + rng.randf_range(-0.08, 0.08)
		var rad: float = rng.randf_range(CLOUD_R_MIN, CLOUD_R_MAX)
		var y: float = rng.randf_range(65.0, 125.0)
		var rx: float = rng.randf_range(95.0, 195.0)
		var ry: float = rng.randf_range(24.0, 48.0)
		var rz: float = rng.randf_range(75.0, 155.0)
		var basis := Basis(Vector3.UP, ang + rng.randf_range(-0.4, 0.4)).scaled(Vector3(rx, ry, rz))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(ang) * rad, y, sin(ang) * rad)))

	_cloud_count = CLOUD_PUFF_COUNT
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "VistaCloudSea"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mmi


func _create_karst_spire_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES: int = 8
	const RINGS: int = 5
	var rings: Array[PackedVector3Array] = []
	for ri in range(RINGS):
		var t: float = float(ri) / float(RINGS - 1)
		var r_scale: float = lerpf(1.0, 0.34, pow(t, 1.35))
		var pts := PackedVector3Array()
		pts.resize(SIDES)
		for si in range(SIDES):
			var a: float = TAU * float(si) / float(SIDES)
			var fl: float = 0.80 + 0.28 * sin(a * 3.0 + float(ri) * 0.9)
			pts[si] = Vector3(cos(a) * r_scale * fl, t, sin(a) * r_scale * fl)
		rings.append(pts)

	for ri in range(RINGS - 1):
		var lo: PackedVector3Array = rings[ri]
		var hi: PackedVector3Array = rings[ri + 1]
		for si in range(SIDES):
			var nsi: int = (si + 1) % SIDES
			_add_tri_outward(st, lo[si], hi[nsi], lo[nsi], Vector3(0.0, 0.5, 0.0))
			_add_tri_outward(st, lo[si], hi[si], hi[nsi], Vector3(0.0, 0.5, 0.0))

	var top_center := Vector3(0.0, 1.04, 0.0)
	var top_ring: PackedVector3Array = rings[RINGS - 1]
	for si in range(SIDES):
		var nsi: int = (si + 1) % SIDES
		_add_tri_outward(st, top_ring[si], top_center, top_ring[nsi], Vector3(0.0, 0.5, 0.0))

	st.generate_normals()
	return st.commit()


func _create_floating_island_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES: int = 8
	var profile: Array = [
		[0.24, 1.0],
		[0.08, 0.92],
		[-0.25, 0.62],
		[-0.68, 0.28],
	]
	var rings: Array[PackedVector3Array] = []
	for p_idx in range(profile.size()):
		var y: float = float(profile[p_idx][0])
		var rad: float = float(profile[p_idx][1])
		var pts := PackedVector3Array()
		pts.resize(SIDES)
		for si in range(SIDES):
			var a: float = TAU * float(si) / float(SIDES)
			var crag: float = 0.84 + 0.22 * sin(a * 3.0 + float(p_idx) * 1.4)
			pts[si] = Vector3(cos(a) * rad * crag, y, sin(a) * rad * crag)
		rings.append(pts)

	var top_c := Vector3(0.0, 0.26, 0.0)
	var bot_tip := Vector3(0.0, -1.0, 0.0)
	var center := Vector3(0.0, 0.0, 0.0)

	for si in range(SIDES):
		var nsi: int = (si + 1) % SIDES
		_add_tri_outward(st, rings[0][si], top_c, rings[0][nsi], center)
		_add_tri_outward(st, rings[rings.size() - 1][si], rings[rings.size() - 1][nsi], bot_tip, center)

	for ri in range(rings.size() - 1):
		var hi: PackedVector3Array = rings[ri]
		var lo: PackedVector3Array = rings[ri + 1]
		for si in range(SIDES):
			var nsi: int = (si + 1) % SIDES
			_add_tri_outward(st, hi[si], lo[nsi], hi[nsi], center)
			_add_tri_outward(st, hi[si], lo[si], lo[nsi], center)

	st.generate_normals()
	return st.commit()


func _create_ruin_silhouette_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Twin monumental pillars + top lintel arch silhouette on each floating island.
	_add_box_to_st(st, Vector3(-0.34, 0.42, 0.0), Vector3(0.22, 0.84, 0.22))
	_add_box_to_st(st, Vector3(0.34, 0.34, 0.0), Vector3(0.22, 0.68, 0.22))
	_add_box_to_st(st, Vector3(0.0, 0.82, 0.0), Vector3(1.06, 0.16, 0.28))
	_add_box_to_st(st, Vector3(-0.08, 0.46, 0.26), Vector3(0.36, 0.92, 0.28))
	st.generate_normals()
	return st.commit()


static func _add_box_to_st(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var c: Array[Vector3] = [
		center + Vector3(-hx, -hy, -hz),
		center + Vector3(hx, -hy, -hz),
		center + Vector3(hx, hy, -hz),
		center + Vector3(-hx, hy, -hz),
		center + Vector3(-hx, -hy, hz),
		center + Vector3(hx, -hy, hz),
		center + Vector3(hx, hy, hz),
		center + Vector3(-hx, hy, hz),
	]
	var quads: Array = [
		[0, 3, 2, 1], # -Z
		[4, 5, 6, 7], # +Z
		[0, 4, 7, 3], # -X
		[1, 2, 6, 5], # +X
		[3, 7, 6, 2], # +Y
		[0, 1, 5, 4], # -Y
	]
	for q: Array in quads:
		var a: Vector3 = c[int(q[0])]
		var b: Vector3 = c[int(q[1])]
		var d: Vector3 = c[int(q[2])]
		var e: Vector3 = c[int(q[3])]
		_add_tri_outward(st, a, b, d, center)
		_add_tri_outward(st, a, d, e, center)


static func _add_tri_outward(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, center: Vector3) -> void:
	var mid: Vector3 = (a + b + c) / 3.0
	var out_dir: Vector3 = (mid - center).normalized()
	var fn: Vector3 = (c - a).cross(b - a)
	if fn.dot(out_dir) < 0.0:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
