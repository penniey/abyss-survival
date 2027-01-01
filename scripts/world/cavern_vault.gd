class_name CavernVault
extends Node3D

## Distant open-sky anime fantasy horizon vista enclosing the 2400 m world.
##
## Uses the 3 sculpted Baku vista GLBs batched into Slime-Style MultiMeshInstance3D
## layers (anime_cel.gdshader per surface preserving each GLB material's albedo color,
## metallic sheen, and glow; zero StandardMaterial3D, zero black outlines, zero sun):
##   1. 48 towering striated mossy karst limestone spires (r = 760..1320 m).
##   2. 18 hovering gilded citadel floating islands (r = 520..1180 m, y = 125..255 m).
##   3. 64 billowed organic cumulus cloud banks ringing the horizon (r = 720..1280 m).

const KARST_SPIRE_COUNT: int = 48
const FLOATING_ISLAND_COUNT: int = 18
const CLOUD_PUFF_COUNT: int = 64

const KARST_R_MIN: float = 760.0
const KARST_R_MAX: float = 1320.0
const ISLAND_R_MIN: float = 520.0
const ISLAND_R_MAX: float = 1180.0
const CLOUD_R_MIN: float = 720.0
const CLOUD_R_MAX: float = 1280.0

const GLB_KARST_SPIRE: String = "res://assets/models/vista/vista_karst_spire.glb"
const GLB_FLOATING_ISLAND: String = "res://assets/models/vista/vista_floating_island.glb"
const GLB_CLOUD_BANK: String = "res://assets/models/vista/vista_cloud_bank.glb"
const SHADER_ANIME_CEL: String = "res://shaders/anime_cel.gdshader"

# Native mesh vertical extents measured from GLB POSITION bounds.
const KARST_NATIVE_HEIGHT: float = 40.46

var _built: bool = false
var _karst_mm: MultiMeshInstance3D = null
var _islands_mm: MultiMeshInstance3D = null
var _clouds_mm: MultiMeshInstance3D = null
var _spire_count: int = 0
var _island_count: int = 0
var _cloud_count: int = 0
var _cel_shader: Shader = null


func _ready() -> void:
	name = "CavernVault"
	if not _built:
		build_vault()


## Builds the open-sky horizon vista: sculpted karst spires, gilded floating citadel islands, and cumulus cloud banks.
func build_vault(seed_value: int = 42069) -> void:
	if _built:
		return
	_built = true

	_cel_shader = load(SHADER_ANIME_CEL) as Shader

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value + 7133)

	_karst_mm = _build_karst_spires(rng)
	add_child(_karst_mm)

	_islands_mm = _build_floating_islands(rng)
	add_child(_islands_mm)

	_clouds_mm = _build_cloud_sea(rng)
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


func _build_karst_spires(rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var mesh: Mesh = _load_cel_vista_mesh(GLB_KARST_SPIRE, "karst")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = KARST_SPIRE_COUNT if mesh != null else 0

	if mesh != null:
		for i in range(KARST_SPIRE_COUNT):
			var ang: float = (TAU * float(i) / float(KARST_SPIRE_COUNT)) + rng.randf_range(-0.06, 0.06)
			var rad: float = rng.randf_range(KARST_R_MIN, KARST_R_MAX)
			var x: float = cos(ang) * rad
			var z: float = sin(ang) * rad
			var top_y: float = rng.randf_range(145.0, 290.0)
			var sy: float = (top_y + 40.0) / KARST_NATIVE_HEIGHT
			var sx: float = rng.randf_range(4.4, 8.6)
			var sz: float = sx * rng.randf_range(0.78, 1.30)
			var basis := Basis.from_euler(Vector3(
				rng.randf_range(-0.04, 0.04),
				rng.randf_range(0.0, TAU),
				rng.randf_range(-0.04, 0.04)
			)).scaled(Vector3(sx, sy, sz))
			mm.set_instance_transform(i, Transform3D(basis, Vector3(x, -40.0, z)))
		_spire_count = KARST_SPIRE_COUNT
	else:
		_spire_count = 0

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "VistaKarstSpires"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mmi


func _build_floating_islands(rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var mesh: Mesh = _load_cel_vista_mesh(GLB_FLOATING_ISLAND, "island")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = FLOATING_ISLAND_COUNT if mesh != null else 0

	if mesh != null:
		for i in range(FLOATING_ISLAND_COUNT):
			var ang: float = (TAU * float(i) / float(FLOATING_ISLAND_COUNT)) + rng.randf_range(-0.14, 0.14)
			var rad: float = rng.randf_range(ISLAND_R_MIN, ISLAND_R_MAX)
			var y: float = rng.randf_range(125.0, 255.0)
			var sc_xz: float = rng.randf_range(2.2, 4.8)
			var sc_y: float = sc_xz * rng.randf_range(0.88, 1.14)
			var yaw: float = rng.randf_range(0.0, TAU)
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc_xz, sc_y, sc_xz * rng.randf_range(0.86, 1.16)))
			mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(ang) * rad, y, sin(ang) * rad)))
		_island_count = FLOATING_ISLAND_COUNT
	else:
		_island_count = 0

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "VistaFloatingIslands"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mmi


func _build_cloud_sea(rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var mesh: Mesh = _load_cel_vista_mesh(GLB_CLOUD_BANK, "cloud")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = CLOUD_PUFF_COUNT if mesh != null else 0

	if mesh != null:
		for i in range(CLOUD_PUFF_COUNT):
			var ang: float = (TAU * float(i) / float(CLOUD_PUFF_COUNT)) + rng.randf_range(-0.08, 0.08)
			var rad: float = rng.randf_range(CLOUD_R_MIN, CLOUD_R_MAX)
			var y: float = rng.randf_range(55.0, 118.0)
			var sx: float = rng.randf_range(7.5, 14.5)
			var sy: float = rng.randf_range(5.0, 10.5)
			var sz: float = rng.randf_range(7.0, 13.5)
			var basis := Basis(Vector3.UP, ang + rng.randf_range(-0.45, 0.45)).scaled(Vector3(sx, sy, sz))
			mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(ang) * rad, y, sin(ang) * rad)))
		_cloud_count = CLOUD_PUFF_COUNT
	else:
		_cloud_count = 0

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "VistaCloudSea"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mmi


func _load_cel_vista_mesh(glb_path: String, kind: String) -> Mesh:
	if not ResourceLoader.exists(glb_path):
		push_warning("CavernVault: missing vista GLB %s" % glb_path)
		return null
	var packed: PackedScene = load(glb_path) as PackedScene
	if packed == null:
		push_warning("CavernVault: failed to load vista GLB %s" % glb_path)
		return null
	var inst: Node = packed.instantiate()
	var src_mi: MeshInstance3D = _find_first_mesh_instance(inst)
	var out_mesh: Mesh = null
	if src_mi != null and src_mi.mesh != null:
		out_mesh = src_mi.mesh.duplicate() as Mesh
		for s in range(out_mesh.get_surface_count()):
			var src_mat: Material = out_mesh.surface_get_material(s)
			if src_mat == null:
				src_mat = src_mi.get_surface_override_material(s)
			var cel_mat: ShaderMaterial = _convert_surface_to_cel(src_mat, kind)
			out_mesh.surface_set_material(s, cel_mat)
	inst.free()
	return out_mesh


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found: MeshInstance3D = _find_first_mesh_instance(child)
		if found != null:
			return found
	return null


func _convert_surface_to_cel(src_mat: Material, kind: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _cel_shader
	mat.next_pass = null
	mat.set_shader_parameter("use_texture", false)

	var col := Color(0.82, 0.86, 0.90, 1.0)
	var mat_name: String = ""
	var is_metal: bool = false
	if src_mat != null:
		mat_name = src_mat.resource_name.to_lower()
		if src_mat is StandardMaterial3D:
			var std := src_mat as StandardMaterial3D
			col = Color(std.albedo_color.r, std.albedo_color.g, std.albedo_color.b, 1.0)
			is_metal = std.metallic > 0.45

	mat.set_shader_parameter("base_color", col)
	mat.set_shader_parameter("albedo_saturation", 1.08)
	mat.set_shader_parameter("gloss", 0.0)
	mat.set_shader_parameter("matte_shine", 0.0)

	if kind == "cloud":
		var is_sun: bool = mat_name.contains("sun")
		mat.set_shader_parameter("albedo_saturation", 0.95)
		mat.set_shader_parameter("edge_strength", 0.08)
		mat.set_shader_parameter("under_fade", 0.14 if is_sun else 0.24)
		mat.set_shader_parameter("rim_color", Color(1.0, 0.98, 0.94, 1.0))
		mat.set_shader_parameter("rim_intensity", 0.18 if is_sun else 0.10)
		mat.set_shader_parameter("self_glow", 0.72 if is_sun else 0.56)
		mat.set_shader_parameter("light_gain", 0.36)
	elif kind == "island":
		if mat_name.contains("glow"):
			mat.set_shader_parameter("edge_strength", 0.04)
			mat.set_shader_parameter("under_fade", 0.0)
			mat.set_shader_parameter("rim_intensity", 0.20)
			mat.set_shader_parameter("rim_color", Color(1.0, 0.90, 0.62, 1.0))
			mat.set_shader_parameter("self_glow", 0.92)
			mat.set_shader_parameter("light_gain", 0.20)
		elif mat_name.contains("gold") or is_metal:
			mat.set_shader_parameter("gloss", 0.70)
			mat.set_shader_parameter("highlight_size", Vector2(0.24, 0.12))
			mat.set_shader_parameter("edge_strength", 0.28)
			mat.set_shader_parameter("under_fade", 0.24)
			mat.set_shader_parameter("rim_color", Color(1.0, 0.92, 0.70, 1.0))
			mat.set_shader_parameter("rim_intensity", 0.24)
			mat.set_shader_parameter("self_glow", 0.38)
			mat.set_shader_parameter("light_gain", 0.46)
		elif mat_name.contains("tree") or mat_name.contains("moss"):
			mat.set_shader_parameter("edge_strength", 0.22)
			mat.set_shader_parameter("under_fade", 0.34)
			mat.set_shader_parameter("rim_color", Color(0.84, 0.96, 0.88, 1.0))
			mat.set_shader_parameter("rim_intensity", 0.16)
			mat.set_shader_parameter("self_glow", 0.28)
			mat.set_shader_parameter("light_gain", 0.44)
		elif mat_name.contains("citadel") or mat_name.contains("trim") or mat_name.contains("roof"):
			mat.set_shader_parameter("edge_strength", 0.24)
			mat.set_shader_parameter("under_fade", 0.24)
			mat.set_shader_parameter("rim_color", Color(0.98, 0.95, 0.88, 1.0))
			mat.set_shader_parameter("rim_intensity", 0.18)
			mat.set_shader_parameter("self_glow", 0.30)
			mat.set_shader_parameter("light_gain", 0.46)
		else:
			# Floating island stone / underside rock / hanging roots.
			mat.set_shader_parameter("edge_strength", 0.24)
			mat.set_shader_parameter("under_fade", 0.36)
			mat.set_shader_parameter("rim_color", Color(0.84, 0.94, 1.0, 1.0))
			mat.set_shader_parameter("rim_intensity", 0.16)
			mat.set_shader_parameter("self_glow", 0.24)
			mat.set_shader_parameter("light_gain", 0.42)
	else:
		# Sculpted striated mossy karst spires with alpine pines.
		var is_foliage: bool = mat_name.contains("moss") or mat_name.contains("pine")
		mat.set_shader_parameter("edge_strength", 0.22)
		mat.set_shader_parameter("under_fade", 0.30 if is_foliage else 0.34)
		mat.set_shader_parameter("rim_color", Color(0.84, 0.94, 0.98, 1.0))
		mat.set_shader_parameter("rim_intensity", 0.16)
		mat.set_shader_parameter("self_glow", 0.24 if is_foliage else 0.22)
		mat.set_shader_parameter("light_gain", 0.42)

	return mat
