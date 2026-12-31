class_name ChunkStreamer
extends Node3D

## Multi-player co-op chunk streamer for Abyssal Vale (15 x 15 grid, 160 m chunks).
## Keeps a 5x5 near (high-res + collision) window and 9x9 far LOD ring around every
## connected player focus point, throttles per-frame chunk builds, and composites
## per-chunk RGBA8 splat masks into a shared 480x480 world mask for arena_terrain.gdshader.

signal chunk_loaded(coord: Vector2i, chunk: TerrainChunk, is_near: bool)
signal chunk_lod_changed(coord: Vector2i, chunk: TerrainChunk, is_near: bool)
signal chunk_unloaded(coord: Vector2i)

const CHUNK_SIZE_M: float = Contracts.CHUNK_SIZE_M
const GRID_CHUNKS: int = Contracts.GRID_CHUNKS
const MIN_CHUNK: int = -7
const MAX_CHUNK: int = 7
const NEAR_RADIUS: int = 2
const FAR_RADIUS: int = 4

const SPLAT_TILE_PX: int = TerrainChunk.SPLAT_RES
const WORLD_MASK_PX: int = GRID_CHUNKS * SPLAT_TILE_PX

const _TERRAIN_SHADER_PATH: String = "res://shaders/arena_terrain.gdshader"
const _NOISE_TEX_PATH: String = "res://assets/textures/floor1/f1_shared_noise.png"

var _world_gen: WorldGen = null
var _biome_materials: RefCounted = null
var _materials: Array[Material] = [null, null, null]
var _water_material: Material = null

var _world_mask_image: Image = null
var _world_mask_texture: ImageTexture = null
var _world_mask_dirty: bool = false

# Vector2i -> TerrainChunk
var _chunks: Dictionary = {}


func setup(world_gen: WorldGen, biome_materials: RefCounted = null) -> void:
	clear_all()
	_world_gen = world_gen
	_biome_materials = biome_materials

	_world_mask_image = Image.create(WORLD_MASK_PX, WORLD_MASK_PX, false, Image.FORMAT_RGBA8)
	_world_mask_image.fill(Color(0.0, 0.0, 0.0, 1.0))
	_world_mask_texture = ImageTexture.create_from_image(_world_mask_image)
	_world_mask_dirty = false

	_materials = [null, null, null]
	for b in range(3):
		var mat: Material = _resolve_terrain_material(b)
		if mat is ShaderMaterial:
			var sm: ShaderMaterial = mat as ShaderMaterial
			sm.set_shader_parameter(&"mask_tex", _world_mask_texture)
			sm.set_shader_parameter(&"mask_half", Contracts.WORLD_HALF_M)
		_materials[b] = mat

	if _biome_materials != null and _biome_materials.has_method("make_water_material"):
		var wm_var: Variant = _biome_materials.call("make_water_material", Contracts.BiomeId.MYCELIAL)
		if wm_var is Material:
			_water_material = wm_var as Material
	if _water_material == null:
		_water_material = TerrainChunk.create_fallback_water_material()


func update_focus_points(points: Array[Vector3], max_loads_per_frame: int = 2) -> void:
	if _world_gen == null:
		return

	var desired_near: Dictionary = {}
	var desired_far: Dictionary = {}
	var focus_chunks: Array[Vector2i] = []

	for p in points:
		var center: Vector2i = world_to_chunk(p)
		focus_chunks.append(center)
		for dz in range(-FAR_RADIUS, FAR_RADIUS + 1):
			var cz: int = center.y + dz
			if cz < MIN_CHUNK or cz > MAX_CHUNK:
				continue
			for dx in range(-FAR_RADIUS, FAR_RADIUS + 1):
				var cx: int = center.x + dx
				if cx < MIN_CHUNK or cx > MAX_CHUNK:
					continue
				var c: Vector2i = Vector2i(cx, cz)
				desired_far[c] = true
				if absi(dx) <= NEAR_RADIUS and absi(dz) <= NEAR_RADIUS:
					desired_near[c] = true

	# 1. Unload chunks outside the union of every focus point's far radius.
	var to_unload: Array[Vector2i] = []
	for key in _chunks.keys():
		var coord: Vector2i = key
		if not desired_far.has(coord):
			to_unload.append(coord)

	for coord in to_unload:
		_unload_chunk(coord, false)

	# 2. Downgrade chunks leaving near radius immediately; queue upgrades needing new mesh builds.
	var pending_upgrades: Array[Vector2i] = []
	for key in _chunks.keys():
		var coord: Vector2i = key
		var chunk: TerrainChunk = _chunks[coord]
		var want_near: bool = desired_near.has(coord)
		if not want_near and chunk.is_near_lod:
			chunk.set_lod(false)
			chunk_lod_changed.emit(coord, chunk, false)
		elif want_near and not chunk.is_near_lod:
			pending_upgrades.append(coord)

	# 3. Collect missing chunks across far union and sort nearest-first (near ring prioritized).
	var pending_loads: Array[Dictionary] = []
	for key in desired_far.keys():
		var coord: Vector2i = key
		if _chunks.has(coord):
			continue
		var want_near: bool = desired_near.has(coord)
		pending_loads.append({
			"coord": coord,
			"is_near": want_near,
			"upgrade": false,
			"dist_sq": _min_chunk_dist_sq(coord, focus_chunks),
		})

	for coord in pending_upgrades:
		pending_loads.append({
			"coord": coord,
			"is_near": true,
			"upgrade": true,
			"dist_sq": _min_chunk_dist_sq(coord, focus_chunks),
		})

	pending_loads.sort_custom(_sort_pending_entries)

	var budget: int = max_loads_per_frame
	var loaded_this_frame: int = 0
	for entry in pending_loads:
		if budget > 0 and loaded_this_frame >= budget:
			break
		var coord: Vector2i = entry["coord"]
		if bool(entry["upgrade"]):
			var chunk: TerrainChunk = _chunks.get(coord, null) as TerrainChunk
			if chunk != null and not chunk.is_near_lod:
				chunk.set_lod(true)
				chunk_lod_changed.emit(coord, chunk, true)
				loaded_this_frame += 1
		else:
			_load_chunk(coord, bool(entry["is_near"]))
			loaded_this_frame += 1

	_flush_world_mask()


func force_load_around(pos: Vector3, near_radius_chunks: int = 2) -> void:
	if _world_gen == null:
		return
	var r: int = maxi(near_radius_chunks, 0)
	var center: Vector2i = world_to_chunk(pos)
	for dz in range(-r, r + 1):
		var cz: int = center.y + dz
		if cz < MIN_CHUNK or cz > MAX_CHUNK:
			continue
		for dx in range(-r, r + 1):
			var cx: int = center.x + dx
			if cx < MIN_CHUNK or cx > MAX_CHUNK:
				continue
			var coord: Vector2i = Vector2i(cx, cz)
			if _chunks.has(coord):
				var existing: TerrainChunk = _chunks[coord]
				if not existing.is_near_lod:
					existing.set_lod(true)
					chunk_lod_changed.emit(coord, existing, true)
			else:
				_load_chunk(coord, true)
	_flush_world_mask()


func world_to_chunk(pos: Vector3) -> Vector2i:
	var cx: int = int(floor((pos.x + CHUNK_SIZE_M * 0.5) / CHUNK_SIZE_M))
	var cz: int = int(floor((pos.z + CHUNK_SIZE_M * 0.5) / CHUNK_SIZE_M))
	return Vector2i(clampi(cx, MIN_CHUNK, MAX_CHUNK), clampi(cz, MIN_CHUNK, MAX_CHUNK))


static func is_valid_chunk(coord: Vector2i) -> bool:
	return (
		coord.x >= MIN_CHUNK
		and coord.x <= MAX_CHUNK
		and coord.y >= MIN_CHUNK
		and coord.y <= MAX_CHUNK
	)


func get_chunk(coord: Vector2i) -> TerrainChunk:
	return _chunks.get(coord, null) as TerrainChunk


func get_loaded_count() -> int:
	return _chunks.size()


func get_near_count() -> int:
	var count: int = 0
	for value in _chunks.values():
		var chunk: TerrainChunk = value as TerrainChunk
		if chunk != null and chunk.is_near_lod:
			count += 1
	return count


func is_chunk_ready(pos: Vector3) -> bool:
	var coord: Vector2i = world_to_chunk(pos)
	var chunk: TerrainChunk = _chunks.get(coord, null) as TerrainChunk
	return chunk != null and chunk.is_near_lod and chunk.has_collision()


func get_world_mask_texture() -> ImageTexture:
	return _world_mask_texture


func get_biome_material(biome_id: int) -> Material:
	if biome_id >= 0 and biome_id < _materials.size():
		return _materials[biome_id]
	return _materials[0]


func clear_all() -> void:
	var coords: Array = _chunks.keys()
	for key in coords:
		var coord: Vector2i = key
		_unload_chunk(coord, true)
	_chunks.clear()
	_world_mask_dirty = false


func _load_chunk(coord: Vector2i, is_near: bool) -> TerrainChunk:
	var dom_biome: int = _pick_chunk_biome(coord.x, coord.y)
	var mat: Material = _materials[clampi(dom_biome, 0, 2)]
	var res: int = TerrainChunk.NEAR_RES if is_near else TerrainChunk.FAR_RES

	var chunk: TerrainChunk = TerrainChunk.new()
	chunk.set_biome_materials(_biome_materials)
	chunk.set_water_material(_water_material)
	chunk.build_mesh(_world_gen, coord.x, coord.y, res, mat, is_near)

	_blit_chunk_splat(coord, chunk.get_splat_image())

	_chunks[coord] = chunk
	add_child(chunk)
	chunk_loaded.emit(coord, chunk, is_near)
	return chunk


func _unload_chunk(coord: Vector2i, immediate_free: bool) -> void:
	var chunk: TerrainChunk = _chunks.get(coord, null) as TerrainChunk
	_chunks.erase(coord)
	if chunk == null or not is_instance_valid(chunk):
		return
	chunk.cleanup()
	chunk_unloaded.emit(coord)
	if chunk.get_parent() == self:
		remove_child(chunk)
	if immediate_free or not is_inside_tree():
		chunk.free()
	else:
		chunk.queue_free()


func _blit_chunk_splat(coord: Vector2i, splat_img: Image) -> void:
	if _world_mask_image == null or splat_img == null:
		return
	var dst_x: int = (coord.x - MIN_CHUNK) * SPLAT_TILE_PX
	var dst_y: int = (coord.y - MIN_CHUNK) * SPLAT_TILE_PX
	_world_mask_image.blit_rect(
		splat_img,
		Rect2i(0, 0, SPLAT_TILE_PX, SPLAT_TILE_PX),
		Vector2i(dst_x, dst_y)
	)
	_world_mask_dirty = true


func _flush_world_mask() -> void:
	if not _world_mask_dirty or _world_mask_texture == null or _world_mask_image == null:
		return
	_world_mask_texture.update(_world_mask_image)
	_world_mask_dirty = false


func _pick_chunk_biome(cx: int, cz: int) -> int:
	var center_x: float = float(cx) * CHUNK_SIZE_M
	var center_z: float = float(cz) * CHUNK_SIZE_M
	var q: float = CHUNK_SIZE_M * 0.25
	var w_sum: Vector3 = _world_gen.sample_biome_weights(center_x, center_z)
	w_sum += _world_gen.sample_biome_weights(center_x - q, center_z - q)
	w_sum += _world_gen.sample_biome_weights(center_x + q, center_z - q)
	w_sum += _world_gen.sample_biome_weights(center_x - q, center_z + q)
	w_sum += _world_gen.sample_biome_weights(center_x + q, center_z + q)
	if w_sum.x >= w_sum.y and w_sum.x >= w_sum.z:
		return Contracts.BiomeId.HOLLOWS
	if w_sum.y >= w_sum.z:
		return Contracts.BiomeId.MYCELIAL
	return Contracts.BiomeId.GILDED


func _resolve_terrain_material(biome_id: int) -> Material:
	if _biome_materials != null and _biome_materials.has_method("make_terrain_material"):
		var mat_var: Variant = _biome_materials.call("make_terrain_material", biome_id)
		if mat_var is Material:
			return mat_var as Material
	return _create_fallback_terrain_material(biome_id)


static func _create_fallback_terrain_material(biome_id: int) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	if ResourceLoader.exists(_TERRAIN_SHADER_PATH):
		var sh: Resource = load(_TERRAIN_SHADER_PATH)
		if sh is Shader:
			sm.shader = sh as Shader
	if ResourceLoader.exists(_NOISE_TEX_PATH):
		var nt: Resource = load(_NOISE_TEX_PATH)
		if nt is Texture2D:
			sm.set_shader_parameter(&"noise_tex", nt as Texture2D)

	match biome_id:
		Contracts.BiomeId.MYCELIAL:
			sm.set_shader_parameter(&"base_tint", Color(0.24, 0.34, 0.34, 1.0))
			sm.set_shader_parameter(&"a_tint", Color(0.20, 0.30, 0.28, 1.0))
			sm.set_shader_parameter(&"b_tint", Color(0.18, 0.42, 0.40, 1.0))
			sm.set_shader_parameter(&"cliff_tint", Color(0.22, 0.28, 0.32, 1.0))
		Contracts.BiomeId.GILDED:
			sm.set_shader_parameter(&"base_tint", Color(0.62, 0.50, 0.34, 1.0))
			sm.set_shader_parameter(&"a_tint", Color(0.54, 0.42, 0.28, 1.0))
			sm.set_shader_parameter(&"b_tint", Color(0.66, 0.56, 0.40, 1.0))
			sm.set_shader_parameter(&"cliff_tint", Color(0.46, 0.36, 0.26, 1.0))
		_:
			sm.set_shader_parameter(&"base_tint", Color(0.24, 0.40, 0.32, 1.0))
			sm.set_shader_parameter(&"a_tint", Color(0.38, 0.30, 0.22, 1.0))
			sm.set_shader_parameter(&"b_tint", Color(0.22, 0.38, 0.28, 1.0))
			sm.set_shader_parameter(&"cliff_tint", Color(0.30, 0.34, 0.38, 1.0))

	return sm


static func _min_chunk_dist_sq(coord: Vector2i, focus_chunks: Array[Vector2i]) -> int:
	if focus_chunks.is_empty():
		return 0
	var best: int = 1 << 30
	for fc in focus_chunks:
		var dx: int = coord.x - fc.x
		var dz: int = coord.y - fc.y
		var d_sq: int = dx * dx + dz * dz
		if d_sq < best:
			best = d_sq
	return best


static func _sort_pending_entries(a: Dictionary, b: Dictionary) -> bool:
	var a_near: bool = bool(a["is_near"])
	var b_near: bool = bool(b["is_near"])
	if a_near != b_near:
		return a_near
	var a_dist: int = int(a["dist_sq"])
	var b_dist: int = int(b["dist_sq"])
	if a_dist != b_dist:
		return a_dist < b_dist
	var a_up: bool = bool(a["upgrade"])
	var b_up: bool = bool(b["upgrade"])
	if a_up != b_up:
		return a_up
	var ca: Vector2i = a["coord"]
	var cb: Vector2i = b["coord"]
	if ca.x != cb.x:
		return ca.x < cb.x
	return ca.y < cb.y
