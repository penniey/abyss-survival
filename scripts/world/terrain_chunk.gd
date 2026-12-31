class_name TerrainChunk
extends Node3D

## Single 160 m x 160 m terrain chunk for Abyssal Vale (cx, cz in [-7..7]).
## Uses smooth vertex normals from WorldGen so adjacent chunk seams have zero lighting cracks,
## generates a per-chunk 32x32 RGBA8 splat mask for arena_terrain.gdshader, attaches
## trimesh collision on near LOD, and builds shallow water planes over Mycelial basins.

signal chunk_unloading(coord: Vector2i)

const CHUNK_SIZE_M: float = Contracts.CHUNK_SIZE_M
const NEAR_RES: int = 32
const FAR_RES: int = 16
const SKIRT_DEPTH_M: float = 18.0
const SPLAT_RES: int = 32
const WATER_RES: int = 16
const WATER_QUAD_MARGIN_M: float = 1.25
const WATER_BIOME_MIN_W: float = 0.20

const _TERRAIN_SHADER_PATH: String = "res://shaders/arena_terrain.gdshader"
const _WATER_SHADER_PATH: String = "res://shaders/e_water.gdshader"
const _NOISE_TEX_PATH: String = "res://assets/textures/floor1/f1_shared_noise.png"

var coord: Vector2i = Vector2i.ZERO
var cx: int = 0
var cz: int = 0
var dominant_biome: int = Contracts.BiomeId.HOLLOWS
var is_near_lod: bool = false
var has_water: bool = false
var water_level: float = WorldGen.NO_WATER_LEVEL

var _world_gen: WorldGen = null
var _biome_materials: RefCounted = null
var _material: Material = null
var _chunk_material: Material = null
var _water_material: Material = null

var _mesh_instance: MeshInstance3D = null
var _water_mesh_instance: MeshInstance3D = null
var _static_body: StaticBody3D = null
var _collision_shape: CollisionShape3D = null

var _near_mesh: ArrayMesh = null
var _far_mesh: ArrayMesh = null
var _near_shape: ConcavePolygonShape3D = null

var _splat_image: Image = null
var _splat_texture: ImageTexture = null

var _origin_x: float = 0.0
var _origin_z: float = 0.0
var _cleaned_up: bool = false


func get_world_origin() -> Vector2:
	return Vector2(_origin_x, _origin_z)


func get_world_center() -> Vector2:
	return Vector2(_origin_x + CHUNK_SIZE_M * 0.5, _origin_z + CHUNK_SIZE_M * 0.5)


func get_splat_image() -> Image:
	return _splat_image


func get_splat_mask() -> ImageTexture:
	return _splat_texture


func get_mesh_instance() -> MeshInstance3D:
	return _mesh_instance


func get_water_mesh_instance() -> MeshInstance3D:
	return _water_mesh_instance


func has_collision() -> bool:
	return (
		_static_body != null
		and is_instance_valid(_static_body)
		and _collision_shape != null
		and is_instance_valid(_collision_shape)
		and _collision_shape.shape != null
		and not _collision_shape.disabled
	)


func set_biome_materials(biome_materials: RefCounted) -> void:
	_biome_materials = biome_materials


func set_water_material(mat: Material) -> void:
	_water_material = mat
	if _water_mesh_instance != null and is_instance_valid(_water_mesh_instance):
		_water_mesh_instance.material_override = _water_material


func build_mesh(
	world_gen: WorldGen,
	chunk_x: int,
	chunk_z: int,
	res: int,
	mat: Material,
	build_collision: bool
) -> void:
	_cleaned_up = false
	_world_gen = world_gen
	cx = chunk_x
	cz = chunk_z
	coord = Vector2i(chunk_x, chunk_z)
	_origin_x = float(chunk_x) * CHUNK_SIZE_M - CHUNK_SIZE_M * 0.5
	_origin_z = float(chunk_z) * CHUNK_SIZE_M - CHUNK_SIZE_M * 0.5
	name = "TerrainChunk_%d_%d" % [chunk_x, chunk_z]
	position = Vector3.ZERO

	_material = mat
	dominant_biome = _compute_dominant_biome(world_gen)

	# Generate per-chunk 32x32 RGBA8 splat mask before resolving shader bindings.
	_build_splat_mask(world_gen)
	_ensure_mesh_instance()
	_apply_terrain_material(mat)

	var clamped_res: int = maxi(res, 2)
	var mesh: ArrayMesh = _generate_terrain_array_mesh(world_gen, clamped_res)

	if clamped_res > FAR_RES:
		_near_mesh = mesh
		_near_shape = null
		is_near_lod = true
	else:
		_far_mesh = mesh
		is_near_lod = false

	_mesh_instance.mesh = mesh

	if build_collision:
		_attach_collision(mesh)
	else:
		_free_collision()

	_build_water_plane(world_gen)


func set_lod(is_near: bool) -> void:
	if _cleaned_up or _world_gen == null:
		return
	if is_near == is_near_lod and _mesh_instance != null and _mesh_instance.mesh != null:
		if is_near and not has_collision():
			_attach_collision(_mesh_instance.mesh)
		elif not is_near and has_collision():
			_free_collision()
		return

	_ensure_mesh_instance()
	if is_near:
		if _near_mesh == null:
			_near_mesh = _generate_terrain_array_mesh(_world_gen, NEAR_RES)
		_mesh_instance.mesh = _near_mesh
		if _near_shape == null:
			_near_shape = _near_mesh.create_trimesh_shape()
		_attach_collision_shape(_near_shape)
		is_near_lod = true
	else:
		if _far_mesh == null:
			_far_mesh = _generate_terrain_array_mesh(_world_gen, FAR_RES)
		_mesh_instance.mesh = _far_mesh
		_free_collision()
		is_near_lod = false


func cleanup() -> void:
	if _cleaned_up:
		return
	_cleaned_up = true

	chunk_unloading.emit(coord)

	_free_collision()

	if _water_mesh_instance != null and is_instance_valid(_water_mesh_instance):
		if _water_mesh_instance.get_parent() == self:
			remove_child(_water_mesh_instance)
		_water_mesh_instance.free()
	_water_mesh_instance = null

	if _mesh_instance != null and is_instance_valid(_mesh_instance):
		if _mesh_instance.get_parent() == self:
			remove_child(_mesh_instance)
		_mesh_instance.free()
	_mesh_instance = null

	_near_mesh = null
	_far_mesh = null
	_near_shape = null
	_splat_texture = null
	_splat_image = null
	_chunk_material = null
	_material = null
	_water_material = null
	_world_gen = null
	_biome_materials = null


func _ensure_mesh_instance() -> void:
	if _mesh_instance == null or not is_instance_valid(_mesh_instance):
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "TerrainMesh"
		_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(_mesh_instance)


func _compute_dominant_biome(world_gen: WorldGen) -> int:
	var c_x: float = _origin_x + CHUNK_SIZE_M * 0.5
	var c_z: float = _origin_z + CHUNK_SIZE_M * 0.5
	var q: float = CHUNK_SIZE_M * 0.25
	var w_sum: Vector3 = world_gen.sample_biome_weights(c_x, c_z)
	w_sum += world_gen.sample_biome_weights(c_x - q, c_z - q)
	w_sum += world_gen.sample_biome_weights(c_x + q, c_z - q)
	w_sum += world_gen.sample_biome_weights(c_x - q, c_z + q)
	w_sum += world_gen.sample_biome_weights(c_x + q, c_z + q)
	if w_sum.x >= w_sum.y and w_sum.x >= w_sum.z:
		return Contracts.BiomeId.HOLLOWS
	if w_sum.y >= w_sum.z:
		return Contracts.BiomeId.MYCELIAL
	return Contracts.BiomeId.GILDED


func _apply_terrain_material(mat: Material) -> void:
	_chunk_material = null
	if mat == null:
		_mesh_instance.material_override = null
		return

	if mat is ShaderMaterial:
		var sm: ShaderMaterial = mat as ShaderMaterial
		if sm.shader != null:
			var has_mask_center: bool = _shader_has_uniform(sm.shader, &"mask_center")
			var mask_half_var: Variant = sm.get_shader_parameter(&"mask_half")
			var mask_half_val: float = float(mask_half_var) if mask_half_var != null else 0.0
			if has_mask_center:
				var dup: ShaderMaterial = sm.duplicate() as ShaderMaterial
				dup.set_shader_parameter(&"mask_tex", _splat_texture)
				dup.set_shader_parameter(&"mask_half", CHUNK_SIZE_M * 0.5)
				dup.set_shader_parameter(&"mask_center", get_world_center())
				_chunk_material = dup
				_mesh_instance.material_override = dup
				return
			# When ChunkStreamer binds a world-space composite mask (mask_half >= 1000 m),
			# share the material directly so arena_terrain.gdshader maps w_pos.xz seamlessly.
			if mask_half_val < 1000.0 and cx == 0 and cz == 0:
				var dup_center: ShaderMaterial = sm.duplicate() as ShaderMaterial
				dup_center.set_shader_parameter(&"mask_tex", _splat_texture)
				dup_center.set_shader_parameter(&"mask_half", CHUNK_SIZE_M * 0.5)
				_chunk_material = dup_center
				_mesh_instance.material_override = dup_center
				return

	_mesh_instance.material_override = mat


func _generate_terrain_array_mesh(world_gen: WorldGen, res: int) -> ArrayMesh:
	var verts_per_side: int = res + 1
	var heights: PackedFloat32Array = world_gen.sample_chunk_heights(cx, cz, verts_per_side)
	var top_vert_count: int = verts_per_side * verts_per_side
	var skirt_vert_count: int = verts_per_side * 4
	var total_vert_count: int = top_vert_count + skirt_vert_count
	var top_index_count: int = res * res * 6
	var skirt_index_count: int = res * 4 * 6

	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()

	vertices.resize(total_vert_count)
	normals.resize(total_vert_count)
	uvs.resize(total_vert_count)
	indices.resize(top_index_count + skirt_index_count)

	var step: float = CHUNK_SIZE_M / float(res)
	var inv_res: float = 1.0 / float(res)

	var v_idx: int = 0
	for iz in range(verts_per_side):
		var wz: float = _origin_z + float(iz) * step
		var uv_y: float = float(iz) * inv_res
		for ix in range(verts_per_side):
			var wx: float = _origin_x + float(ix) * step
			var wy: float = heights[v_idx]
			vertices[v_idx] = Vector3(wx, wy, wz)
			normals[v_idx] = world_gen.sample_normal(wx, wz)
			uvs[v_idx] = Vector2(float(ix) * inv_res, uv_y)
			v_idx += 1

	# Clockwise winding viewed from +Y for Godot 4 front-face culling & +Y face normals:
	# (i00 -> i10 -> i11) and (i00 -> i11 -> i01).
	var i_idx: int = 0
	for iz in range(res):
		var row0: int = iz * verts_per_side
		var row1: int = (iz + 1) * verts_per_side
		for ix in range(res):
			var i00: int = row0 + ix
			var i10: int = i00 + 1
			var i01: int = row1 + ix
			var i11: int = i01 + 1

			indices[i_idx] = i00
			indices[i_idx + 1] = i10
			indices[i_idx + 2] = i11
			indices[i_idx + 3] = i00
			indices[i_idx + 4] = i11
			indices[i_idx + 5] = i01
			i_idx += 6

	# Downward border skirts (-SKIRT_DEPTH_M) along all 4 edges with CW outward winding
	# so NEAR_RES=32 meeting FAR_RES=16 never reveals black horizon T-junction cracks.
	var sv: int = top_vert_count
	var north_base: int = sv
	for ix in range(verts_per_side):
		var ti: int = ix
		var tv: Vector3 = vertices[ti]
		vertices[sv] = Vector3(tv.x, tv.y - SKIRT_DEPTH_M, tv.z)
		normals[sv] = normals[ti]
		uvs[sv] = uvs[ti]
		sv += 1

	var south_base: int = sv
	var south_row: int = res * verts_per_side
	for ix in range(verts_per_side):
		var ti: int = south_row + ix
		var tv: Vector3 = vertices[ti]
		vertices[sv] = Vector3(tv.x, tv.y - SKIRT_DEPTH_M, tv.z)
		normals[sv] = normals[ti]
		uvs[sv] = uvs[ti]
		sv += 1

	var west_base: int = sv
	for iz in range(verts_per_side):
		var ti: int = iz * verts_per_side
		var tv: Vector3 = vertices[ti]
		vertices[sv] = Vector3(tv.x, tv.y - SKIRT_DEPTH_M, tv.z)
		normals[sv] = normals[ti]
		uvs[sv] = uvs[ti]
		sv += 1

	var east_base: int = sv
	for iz in range(verts_per_side):
		var ti: int = iz * verts_per_side + res
		var tv: Vector3 = vertices[ti]
		vertices[sv] = Vector3(tv.x, tv.y - SKIRT_DEPTH_M, tv.z)
		normals[sv] = normals[ti]
		uvs[sv] = uvs[ti]
		sv += 1

	# North edge (iz = 0, outward = -Z): CW viewed from -Z is t(ix+1) -> t(ix) -> b(ix), t(ix+1) -> b(ix) -> b(ix+1).
	for ix in range(res):
		var t0: int = ix
		var t1: int = ix + 1
		var b0: int = north_base + ix
		var b1: int = b0 + 1
		indices[i_idx] = t1
		indices[i_idx + 1] = t0
		indices[i_idx + 2] = b0
		indices[i_idx + 3] = t1
		indices[i_idx + 4] = b0
		indices[i_idx + 5] = b1
		i_idx += 6

	# South edge (iz = res, outward = +Z): CW viewed from +Z is t(ix) -> t(ix+1) -> b(ix+1), t(ix) -> b(ix+1) -> b(ix).
	for ix in range(res):
		var t0: int = south_row + ix
		var t1: int = t0 + 1
		var b0: int = south_base + ix
		var b1: int = b0 + 1
		indices[i_idx] = t0
		indices[i_idx + 1] = t1
		indices[i_idx + 2] = b1
		indices[i_idx + 3] = t0
		indices[i_idx + 4] = b1
		indices[i_idx + 5] = b0
		i_idx += 6

	# West edge (ix = 0, outward = -X): CW viewed from -X is t(iz) -> t(iz+1) -> b(iz+1), t(iz) -> b(iz+1) -> b(iz).
	for iz in range(res):
		var t0: int = iz * verts_per_side
		var t1: int = (iz + 1) * verts_per_side
		var b0: int = west_base + iz
		var b1: int = b0 + 1
		indices[i_idx] = t0
		indices[i_idx + 1] = t1
		indices[i_idx + 2] = b1
		indices[i_idx + 3] = t0
		indices[i_idx + 4] = b1
		indices[i_idx + 5] = b0
		i_idx += 6

	# East edge (ix = res, outward = +X): CW viewed from +X is t(iz+1) -> t(iz) -> b(iz), t(iz+1) -> b(iz) -> b(iz+1).
	for iz in range(res):
		var t0: int = iz * verts_per_side + res
		var t1: int = (iz + 1) * verts_per_side + res
		var b0: int = east_base + iz
		var b1: int = b0 + 1
		indices[i_idx] = t1
		indices[i_idx + 1] = t0
		indices[i_idx + 2] = b0
		indices[i_idx + 3] = t1
		indices[i_idx + 4] = b0
		indices[i_idx + 5] = b1
		i_idx += 6

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var arr_mesh: ArrayMesh = ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return arr_mesh


func _build_splat_mask(world_gen: WorldGen) -> void:
	# RGBA8 splat mask matching arena_terrain.gdshader:
	#   R = sheet A / dirt road, G = sheet B / moss or paving slabs,
	#   B = wetness near water, A = ambient hollow shade (1.0 = unshaded).
	var img: Image = Image.create(SPLAT_RES, SPLAT_RES, false, Image.FORMAT_RGBA8)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(SPLAT_RES * SPLAT_RES * 4)

	var cell_m: float = CHUNK_SIZE_M / float(SPLAT_RES)
	var ao_eps: float = 8.0
	var b_idx: int = 0

	for pz in range(SPLAT_RES):
		var wz: float = _origin_z + (float(pz) + 0.5) * cell_m
		for px in range(SPLAT_RES):
			var wx: float = _origin_x + (float(px) + 0.5) * cell_m
			var h: float = world_gen.sample_height(wx, wz)
			var bw: Vector3 = world_gen.sample_biome_weights(wx, wz)
			var slope: float = world_gen.sample_slope(wx, wz)
			var road: float = world_gen.is_road(wx, wz)

			# R: dirt road + slight exposed-earth wear on gentle-to-moderate slopes & dry riverbeds.
			var ridge_wear: float = _smoothstep(0.14, 0.36, slope) * 0.48
			if bw.z > 0.30 and h < 19.0:
				ridge_wear = maxf(ridge_wear, _smoothstep(19.0, 9.0, h) * 0.72 * bw.z)
			var r_val: float = clampf(maxf(road, ridge_wear), 0.0, 1.0)

			# G: biome secondary sheet (moss in hollows, glowing floor/shore in mycelial, slabs on gilded mesas).
			var g_hollows: float = _smoothstep(28.0, 12.0, h) * 0.65
			var g_mycelial: float = maxf(
				_smoothstep(WorldGen.WATER_LEVEL_MYCELIAL + 8.0, WorldGen.WATER_LEVEL_MYCELIAL, h) * 0.75,
				(1.0 - _smoothstep(0.03, 0.14, slope)) * 0.35
			)
			var g_gilded: float = (1.0 - _smoothstep(0.02, 0.09, slope)) * _smoothstep(30.0, 52.0, h) * 0.78
			var g_val: float = clampf(
				bw.x * g_hollows + bw.y * g_mycelial + bw.z * g_gilded,
				0.0,
				1.0
			)
			# Keep packed dirt roads visually clean of thick moss/slab overlays.
			g_val *= (1.0 - road * 0.75)

			# B: wetness along Mycelial water basins & damp shorelines.
			var wet: float = 0.0
			if bw.y > 0.18:
				var wet_zone: float = 1.0 - _smoothstep(
					WorldGen.WATER_LEVEL_MYCELIAL - 0.5,
					WorldGen.WATER_LEVEL_MYCELIAL + 4.5,
					h
				)
				wet = wet_zone * clampf((bw.y - 0.18) / 0.32, 0.0, 1.0)

			# A: ambient hollow shade (1.0 on open crests, darker cool tint inside gullies/basins).
			var h_avg: float = (
				world_gen.sample_height(wx - ao_eps, wz)
				+ world_gen.sample_height(wx + ao_eps, wz)
				+ world_gen.sample_height(wx, wz - ao_eps)
				+ world_gen.sample_height(wx, wz + ao_eps)
			) * 0.25
			var concavity: float = clampf((h_avg - h) / 6.0, 0.0, 1.0)
			var a_val: float = clampf(1.0 - concavity * 0.65 - slope * 0.18, 0.28, 1.0)

			bytes[b_idx] = int(roundf(r_val * 255.0))
			bytes[b_idx + 1] = int(roundf(g_val * 255.0))
			bytes[b_idx + 2] = int(roundf(wet * 255.0))
			bytes[b_idx + 3] = int(roundf(a_val * 255.0))
			b_idx += 4

	img.set_data(SPLAT_RES, SPLAT_RES, false, Image.FORMAT_RGBA8, bytes)
	_splat_image = img
	_splat_texture = ImageTexture.create_from_image(img)


func _build_water_plane(world_gen: WorldGen) -> void:
	has_water = false
	water_level = WorldGen.NO_WATER_LEVEL

	var target_water_y: float = world_gen.get_water_level(dominant_biome)
	if target_water_y <= WorldGen.NO_WATER_LEVEL + 1.0:
		target_water_y = WorldGen.WATER_LEVEL_MYCELIAL

	var verts_per_side: int = WATER_RES + 1
	var step: float = CHUNK_SIZE_M / float(WATER_RES)
	var sample_h: PackedFloat32Array = world_gen.sample_chunk_heights(cx, cz, verts_per_side)
	var sample_wy: PackedFloat32Array = PackedFloat32Array()
	sample_wy.resize(verts_per_side * verts_per_side)

	var found_water: bool = false
	var idx: int = 0
	for iz in range(verts_per_side):
		var wz: float = _origin_z + float(iz) * step
		for ix in range(verts_per_side):
			var wx: float = _origin_x + float(ix) * step
			var w: Vector3 = world_gen.sample_biome_weights(wx, wz)
			sample_wy[idx] = w.y
			if w.y > 0.35 and sample_h[idx] < target_water_y:
				found_water = true
			idx += 1

	if not found_water:
		if _water_mesh_instance != null and is_instance_valid(_water_mesh_instance):
			remove_child(_water_mesh_instance)
			_water_mesh_instance.free()
			_water_mesh_instance = null
		return

	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()

	var vert_map: PackedInt32Array = PackedInt32Array()
	vert_map.resize(verts_per_side * verts_per_side)
	vert_map.fill(-1)

	var emitted_quads: int = 0
	for iz in range(WATER_RES):
		var row0: int = iz * verts_per_side
		var row1: int = (iz + 1) * verts_per_side
		for ix in range(WATER_RES):
			var i00: int = row0 + ix
			var i10: int = i00 + 1
			var i01: int = row1 + ix
			var i11: int = i01 + 1

			var has_low: bool = (
				sample_h[i00] < target_water_y + WATER_QUAD_MARGIN_M
				or sample_h[i10] < target_water_y + WATER_QUAD_MARGIN_M
				or sample_h[i01] < target_water_y + WATER_QUAD_MARGIN_M
				or sample_h[i11] < target_water_y + WATER_QUAD_MARGIN_M
			)
			var in_wet_biome: bool = (
				sample_wy[i00] > WATER_BIOME_MIN_W
				or sample_wy[i10] > WATER_BIOME_MIN_W
				or sample_wy[i01] > WATER_BIOME_MIN_W
				or sample_wy[i11] > WATER_BIOME_MIN_W
			)
			if not (has_low and in_wet_biome):
				continue

			var corners: Array[int] = [i00, i10, i11, i01]
			var mapped: Array[int] = [0, 0, 0, 0]
			for c in range(4):
				var gi: int = corners[c]
				var mi: int = vert_map[gi]
				if mi == -1:
					var gx: int = gi % verts_per_side
					var gz: int = gi / verts_per_side
					var wx: float = _origin_x + float(gx) * step
					var wz: float = _origin_z + float(gz) * step
					var depth: float = maxf(target_water_y - sample_h[gi], 0.0)
					var depth_norm: float = clampf(depth / 3.2, 0.0, 1.0)
					mi = vertices.size()
					vertices.append(Vector3(wx, target_water_y, wz))
					normals.append(Vector3.UP)
					# e_water.gdshader expects UV in world metres and COLOR.r as virtual bed depth.
					uvs.append(Vector2(wx, wz))
					colors.append(Color(depth_norm, 0.0, 0.0, 1.0))
					vert_map[gi] = mi
				mapped[c] = mi

			# CW upward-facing winding matching terrain.
			indices.append(mapped[0])
			indices.append(mapped[1])
			indices.append(mapped[2])
			indices.append(mapped[0])
			indices.append(mapped[2])
			indices.append(mapped[3])
			emitted_quads += 1

	if emitted_quads == 0:
		if _water_mesh_instance != null and is_instance_valid(_water_mesh_instance):
			remove_child(_water_mesh_instance)
			_water_mesh_instance.free()
			_water_mesh_instance = null
		return

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices

	var water_mesh: ArrayMesh = ArrayMesh.new()
	water_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	if _water_mesh_instance == null or not is_instance_valid(_water_mesh_instance):
		_water_mesh_instance = MeshInstance3D.new()
		_water_mesh_instance.name = "WaterPlane"
		_water_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_water_mesh_instance)

	_water_mesh_instance.mesh = water_mesh
	if _water_material == null:
		_water_material = _resolve_water_material(Contracts.BiomeId.MYCELIAL)
	_water_mesh_instance.material_override = _water_material

	has_water = true
	water_level = target_water_y


func _resolve_water_material(biome_id: int) -> Material:
	if _biome_materials != null and _biome_materials.has_method("make_water_material"):
		var mat_var: Variant = _biome_materials.call("make_water_material", biome_id)
		if mat_var is Material:
			return mat_var as Material
	return create_fallback_water_material()


static func create_fallback_water_material() -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	if ResourceLoader.exists(_WATER_SHADER_PATH):
		var sh: Resource = load(_WATER_SHADER_PATH)
		if sh is Shader:
			sm.shader = sh as Shader
	if ResourceLoader.exists(_NOISE_TEX_PATH):
		var nt: Resource = load(_NOISE_TEX_PATH)
		if nt is Texture2D:
			sm.set_shader_parameter(&"noise_tex", nt as Texture2D)
	sm.set_shader_parameter(&"bed_depth", 1.2)
	sm.set_shader_parameter(&"glow", 0.9)
	sm.set_shader_parameter(&"lamp_glint", 0.0)
	return sm


func _attach_collision(mesh: ArrayMesh) -> void:
	if mesh == null:
		return
	var shape: ConcavePolygonShape3D = mesh.create_trimesh_shape()
	if mesh == _near_mesh:
		_near_shape = shape
	_attach_collision_shape(shape)


func _attach_collision_shape(shape: ConcavePolygonShape3D) -> void:
	if shape == null:
		return
	if _static_body == null or not is_instance_valid(_static_body):
		_static_body = StaticBody3D.new()
		_static_body.name = "TerrainBody"
		_static_body.collision_layer = 1
		_static_body.collision_mask = 0
		add_child(_static_body)
	if _collision_shape == null or not is_instance_valid(_collision_shape):
		_collision_shape = CollisionShape3D.new()
		_collision_shape.name = "TerrainCollision"
		_static_body.add_child(_collision_shape)
	_collision_shape.shape = shape
	_collision_shape.disabled = false


func _free_collision() -> void:
	if _collision_shape != null and is_instance_valid(_collision_shape):
		_collision_shape.shape = null
		if _collision_shape.get_parent() != null:
			_collision_shape.get_parent().remove_child(_collision_shape)
		_collision_shape.free()
	_collision_shape = null

	if _static_body != null and is_instance_valid(_static_body):
		if _static_body.get_parent() == self:
			remove_child(_static_body)
		_static_body.free()
	_static_body = null


static func _shader_has_uniform(shader: Shader, uniform_name: StringName) -> bool:
	if shader == null:
		return false
	for u in shader.get_shader_uniform_list():
		if u is Dictionary and StringName((u as Dictionary).get("name", "")) == uniform_name:
			return true
	return false


static func _smoothstep(edge0: float, edge1: float, val: float) -> float:
	if edge1 <= edge0:
		return 1.0 if val >= edge1 else 0.0
	var t: float = clampf((val - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
