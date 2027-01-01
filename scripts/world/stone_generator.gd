class_name StoneGenerator
extends Node3D

## Deterministic per-chunk rock, ruin slab, crystal cluster, and mineable
## OreVein generator for all 3 Abyssal Vale biomes.
##
## Decorative rocks batch into MultiMeshInstance3D per mesh variant per chunk
## (with simplified StaticBody3D collision on large cliff outcrops for
## wall-kicking and cover). Mineable outcrops spawn as OreVein actors with
## deterministic IDs ("vein_<cx>_<cz>_<i>") and full harvested_ids delta sync.
##
## Strictly Slime Style: anime_cel.gdshader (map_mode=2 triplanar),
## e_stone.gdshader, d_stone.gdshader, f1_crystal_cartoon.gdshader
## (base_blend_h=0.0). Zero StandardMaterial3D, zero black outlines.

signal vein_depleted(node_id: String)

const _OreVeinScript := preload("res://scripts/world/ore_vein.gd")

const CHUNK_SIZE_M: float = Contracts.CHUNK_SIZE_M
const MAX_CHUNK_LIGHTS: int = 6

# Exact verified GLB paths in /home/antigravity/abyss_survival/assets/models/
const GLB_CLIFF_L: String = "res://assets/models/arena/terraced/T_CliffRock_L.glb"
const GLB_CLIFF_M: String = "res://assets/models/arena/terraced/T_CliffRock_M.glb"
const GLB_CLIFF_S: String = "res://assets/models/arena/terraced/T_CliffRock_S.glb"
const GLB_CRYSTAL: String = "res://assets/models/arena/terraced/T_CrystalCluster.glb"
const GLB_RUIN_ARCH: String = "res://assets/models/arena/terraced/T_RuinArch.glb"
const GLB_BROKEN_COLUMN: String = "res://assets/models/arena/ruins/T_BrokenColumn.glb"
const GLB_E_ROCK_LA: String = "res://assets/models/arena/centre/AC_E_RockL_A.glb"
const GLB_E_ROCK_LB: String = "res://assets/models/arena/centre/AC_E_RockL_B.glb"
const GLB_E_ROCK_MA: String = "res://assets/models/arena/centre/AC_E_RockM_A.glb"
const GLB_E_ROCK_MB: String = "res://assets/models/arena/centre/AC_E_RockM_B.glb"
const GLB_E_ROCK_S: String = "res://assets/models/arena/centre/AC_E_RockS.glb"
const GLB_D_SLAB_A: String = "res://assets/models/arena/centre/AC_D_StepSlab_A.glb"
const GLB_D_SLAB_B: String = "res://assets/models/arena/centre/AC_D_StepSlab_B.glb"
const GLB_COLOSSUS_BOULDER: String = "res://assets/models/v3/aether_colossus/SM_ColossusBoulder_v3.glb"

const SHADER_CEL: String = "res://shaders/anime_cel.gdshader"
const SHADER_E_STONE: String = "res://shaders/e_stone.gdshader"
const SHADER_D_STONE: String = "res://shaders/d_stone.gdshader"
const SHADER_CRYSTAL: String = "res://shaders/f1_crystal_cartoon.gdshader"

const TEX_NOISE: String = "res://assets/textures/floor1/f1_shared_noise.png"
const TEX_MOSS: String = "res://assets/textures/floor1/nb3_moss_albedo.png"
const TEX_ROCK_CLIFF: String = "res://assets/textures/arena/rock_cliff_albedo.png"
const TEX_E_LOOSE: String = "res://assets/textures/stratum_e/e_loose_stone.png"
const TEX_E_WALL: String = "res://assets/textures/stratum_e/e_wall_albedo.png"
const TEX_E_WALL_N: String = "res://assets/textures/stratum_e/e_wall_normal.png"
const TEX_D_WALL: String = "res://assets/textures/stratum_d/d_wall_albedo.png"
const TEX_D_WALL_N: String = "res://assets/textures/stratum_d/d_wall_normal.png"
const TEX_D_SLABS: String = "res://assets/textures/stratum_d/d_wall_slabs.png"
const TEX_D_DRESSED: String = "res://assets/textures/stratum_d/d_dressed_albedo.png"
const TEX_D_SAND: String = "res://assets/textures/stratum_d/d_sand_albedo.png"
const TEX_D_PAINT: String = "res://assets/textures/stratum_d/d_column_paint.png"

var _world_gen: WorldGen = null
var _world_seed: int = 42069
var _biome_materials: RefCounted = null
var _light_budget: Node = null

var _harvested_ids: Dictionary = {}
var _chunk_roots: Dictionary = {}       # Vector2i -> Node3D
var _chunk_lights: Dictionary = {}      # Vector2i -> Array[OmniLight3D]
var _chunk_veins: Dictionary = {}       # Vector2i -> Array[OreVein]
var _active_veins: Dictionary = {}      # String node_id -> OreVein
var _chunk_stats: Dictionary = {}       # Vector2i -> Dictionary

# Static resource caches (RefCounted / Shader / Texture2D — zero leak).
static var _mesh_entries_cache: Dictionary = {}  # glb_path -> Array[Dictionary{mesh, xform, name, is_crystal}]
static var _mat_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _shader_cache: Dictionary = {}


func setup(
	world_gen: WorldGen,
	biome_materials: RefCounted = null,
	world_seed: int = -1,
	light_budget: Node = null
) -> void:
	_world_gen = world_gen
	_biome_materials = biome_materials
	if world_seed >= 0:
		_world_seed = world_seed
	elif _world_gen != null:
		_world_seed = _world_gen.get_seed()
	_light_budget = light_budget


func set_light_budget_manager(light_budget: Node) -> void:
	_light_budget = light_budget


func set_harvested_ids(ids: Variant) -> void:
	_harvested_ids.clear()
	if ids is Dictionary:
		for k in (ids as Dictionary).keys():
			_harvested_ids[String(k)] = true
	elif ids is Array:
		for k in (ids as Array):
			_harvested_ids[String(k)] = true


func get_harvested_ids() -> Dictionary:
	return _harvested_ids.duplicate()


func mark_depleted(node_id: String) -> void:
	if node_id.is_empty():
		return
	_harvested_ids[node_id] = true
	if _active_veins.has(node_id):
		var raw_v: Variant = _active_veins[node_id]
		if is_instance_valid(raw_v) and raw_v is _OreVeinScript:
			(raw_v as _OreVeinScript).force_deplete()


func is_depleted(node_id: String) -> bool:
	return _harvested_ids.has(node_id)


func populate_chunk(coord: Vector2i, chunk_node: Node3D, is_near: bool) -> void:
	if _world_gen == null:
		return
	clear_chunk(coord)

	var cx: int = coord.x
	var cz: int = coord.y
	var origin_x: float = float(cx) * CHUNK_SIZE_M - CHUNK_SIZE_M * 0.5
	var origin_z: float = float(cz) * CHUNK_SIZE_M - CHUNK_SIZE_M * 0.5

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([_world_seed + 997, cx, cz])

	var root: Node3D = Node3D.new()
	root.name = "StoneChunk_%d_%d" % [cx, cz]
	if chunk_node != null and is_instance_valid(chunk_node):
		# Keep all child coordinates cleanly in world space regardless of chunk_node origin.
		root.transform = chunk_node.transform.affine_inverse()
		chunk_node.add_child(root)
	else:
		add_child(root)

	var local_exclusions: Array[Dictionary] = _collect_local_exclusions(origin_x, origin_z, CHUNK_SIZE_M, 10.0)

	var mm_buckets: Dictionary = {}  # bucket_key -> {"glb": String, "mat_key": String, "crys_key": String, "transforms": Array[Transform3D]}
	var chunk_lights: Array[OmniLight3D] = []
	var chunk_veins: Array[_OreVeinScript] = []
	var decor_count: int = 0
	var collider_count: int = 0
	var skipped_harvested: int = 0
	var skipped_excluded: int = 0

	var col_body: StaticBody3D = null
	if is_near:
		col_body = StaticBody3D.new()
		col_body.name = "RockColliders_%d_%d" % [cx, cz]
		col_body.collision_layer = 1
		col_body.collision_mask = 0
		root.add_child(col_body)

	# 1. Decorative boulders, cliff outcrops, stepped ruin slabs, and monoliths.
	var decor_attempts: int = 24 if is_near else 10
	for _d in range(decor_attempts):
		var wx: float = origin_x + rng.randf_range(4.0, CHUNK_SIZE_M - 4.0)
		var wz: float = origin_z + rng.randf_range(4.0, CHUNK_SIZE_M - 4.0)
		var roll: float = rng.randf()
		var scale_roll: float = rng.randf()
		var yaw: float = rng.randf_range(0.0, TAU)
		var tilt_x: float = rng.randf_range(-0.10, 0.10)
		var tilt_z: float = rng.randf_range(-0.10, 0.10)
		var sink_jitter: float = rng.randf_range(0.25, 0.40)

		var biome: int = _world_gen.sample_biome(wx, wz)
		var wy: float = _world_gen.sample_height(wx, wz)
		var water_lvl: float = _world_gen.get_water_level(biome)
		if _world_gen.is_water(wx, wz) and wy < water_lvl - 0.55:
			continue
		if _world_gen.is_road(wx, wz) > 0.08 or _is_excluded(wx, wz, 2.5, local_exclusions):
			skipped_excluded += 1
			continue

		var slope: float = _world_gen.sample_slope(wx, wz)
		var nrm: Vector3 = _world_gen.sample_normal(wx, wz)
		var glb_path: String = GLB_CLIFF_M
		var mat_key: String = "hollows_rock"
		var crys_key: String = "crystal_cyan"
		var sc: float = 1.0
		var y_offset: float = -sink_jitter - slope * 0.55
		var wants_col: bool = false
		var col_r: float = 1.4
		var col_h: float = 2.4
		var add_glow_light: bool = false
		var light_col: Color = Color(0.32, 0.90, 0.98, 1.0)
		var light_e: float = 1.35

		if biome == Contracts.BiomeId.HOLLOWS:
			mat_key = "hollows_rock"
			if roll < 0.09 and slope < 0.34:
				glb_path = GLB_RUIN_ARCH
				sc = lerpf(0.95, 1.48, scale_roll)
				y_offset = -0.35 - slope * 0.65
				tilt_x *= 0.20
				tilt_z *= 0.20
				wants_col = false
			elif roll < 0.18 and slope < 0.34:
				glb_path = GLB_BROKEN_COLUMN
				sc = lerpf(0.85, 1.38, scale_roll)
				y_offset = -0.35 - slope * 0.75
				tilt_x = rng.randf_range(-0.14, 0.14)
				tilt_z = rng.randf_range(-0.14, 0.14)
				wants_col = true
				col_r = 0.85 * sc
				col_h = 4.6 * sc
			elif roll < 0.34 and slope <= 0.28:
				glb_path = GLB_CRYSTAL
				sc = lerpf(0.75, 1.48, scale_roll)
				crys_key = "crystal_cyan"
				y_offset = -0.55 * sc - slope * 0.9
				wants_col = true
				col_r = 1.1 * sc
				col_h = 4.6 * sc
				add_glow_light = is_near and chunk_lights.size() < MAX_CHUNK_LIGHTS
				light_col = Color(0.32, 0.90, 1.0, 1.0)
				light_e = 4.0
			elif roll < 0.56 or slope > 0.32:
				glb_path = GLB_CLIFF_L
				sc = lerpf(0.85, 1.55, scale_roll)
				y_offset = -sink_jitter - slope * 0.85
				wants_col = true
				col_r = 2.0 * sc
				col_h = 3.2 * sc
			elif roll < 0.80:
				glb_path = GLB_CLIFF_M
				sc = lerpf(0.75, 1.30, scale_roll)
				wants_col = sc > 1.05
				col_r = 1.3 * sc
				col_h = 2.2 * sc
			else:
				glb_path = GLB_CLIFF_S
				sc = lerpf(0.75, 1.45, scale_roll)
		elif biome == Contracts.BiomeId.MYCELIAL:
			mat_key = "mycelial_rock"
			if roll < 0.26 and slope <= 0.28:
				glb_path = GLB_CRYSTAL
				sc = lerpf(0.80, 1.55, scale_roll)
				crys_key = "crystal_jade"
				y_offset = -0.55 * sc - slope * 0.9
				wants_col = true
				col_r = 1.1 * sc
				col_h = 4.4 * sc
				add_glow_light = is_near and chunk_lights.size() < MAX_CHUNK_LIGHTS
				light_col = Color(0.20, 0.98, 0.80, 1.0)
				light_e = 4.6
			elif roll < 0.46:
				glb_path = GLB_E_ROCK_LA if scale_roll < 0.5 else GLB_E_ROCK_LB
				sc = lerpf(1.75, 3.10, scale_roll)
				y_offset = -0.22 * sc - slope * 0.35
				wants_col = sc > 2.2
				col_r = 0.68 * sc
				col_h = 0.72 * sc
			elif roll < 0.78:
				glb_path = GLB_E_ROCK_MA if scale_roll < 0.5 else GLB_E_ROCK_MB
				sc = lerpf(1.30, 2.35, scale_roll)
				y_offset = -0.18 * sc
			else:
				glb_path = GLB_E_ROCK_S
				sc = lerpf(1.35, 2.50, scale_roll)
				y_offset = -0.12 * sc
		else:
			# Frostbound Peaks: snow-dusted glacial blue-white boulders + gleaming glacial ice-crystal spires.
			mat_key = "gilded_rock"
			if roll < 0.24 and slope <= 0.28:
				glb_path = GLB_CRYSTAL
				sc = lerpf(0.80, 1.52, scale_roll)
				crys_key = "crystal_ice"
				y_offset = -0.55 * sc - slope * 0.9
				wants_col = true
				col_r = 1.1 * sc
				col_h = 4.5 * sc
				add_glow_light = is_near and chunk_lights.size() < MAX_CHUNK_LIGHTS
				light_col = Color(0.56, 0.88, 1.0, 1.0)
				light_e = 4.0
			elif roll < 0.36:
				glb_path = GLB_COLOSSUS_BOULDER
				sc = lerpf(3.2, 5.8, scale_roll)
				crys_key = "crystal_ice"
				y_offset = -sink_jitter - 0.16 * sc
				wants_col = true
				col_r = 0.44 * sc
				col_h = 0.76 * sc
				add_glow_light = is_near and chunk_lights.size() < MAX_CHUNK_LIGHTS
				light_col = Color(0.56, 0.88, 1.0, 1.0)
				light_e = 4.0
			elif roll < 0.54:
				glb_path = GLB_D_SLAB_A if scale_roll < 0.5 else GLB_D_SLAB_B
				sc = lerpf(1.25, 2.15, scale_roll)
				# AC_D_StepSlab has maxY = 0.00, minY = -0.36 -> lift slightly so top sits proud.
				y_offset = 0.16 * sc - 0.08 * slope
				tilt_x *= 0.25
				tilt_z *= 0.25
				wants_col = sc > 1.7
				col_r = 0.92 * sc
				col_h = 0.42 * sc
			elif roll < 0.74 or slope > 0.30:
				glb_path = GLB_CLIFF_L
				sc = lerpf(0.85, 1.50, scale_roll)
				y_offset = -sink_jitter - slope * 0.85
				wants_col = true
				col_r = 2.0 * sc
				col_h = 3.2 * sc
			elif roll < 0.88:
				glb_path = GLB_CLIFF_M
				sc = lerpf(0.75, 1.25, scale_roll)
			else:
				glb_path = GLB_CLIFF_S
				sc = lerpf(0.75, 1.40, scale_roll)

		var basis: Basis = Basis.from_euler(Vector3(tilt_x, yaw, tilt_z))
		# Gently conform outcrop upright axis (~25%) toward terrain normal on slopes.
		var up_blend: Vector3 = Vector3.UP.lerp(nrm, 0.25).normalized()
		var align_q: Quaternion = Quaternion(Vector3.UP, up_blend)
		basis = Basis(align_q) * basis
		basis = basis.scaled(Vector3(sc, sc * lerpf(0.92, 1.08, scale_roll), sc))
		var xform: Transform3D = Transform3D(basis, Vector3(wx, wy + y_offset, wz))

		var bkey: String = "%s|%s|%s" % [glb_path, mat_key, crys_key]
		if not mm_buckets.has(bkey):
			mm_buckets[bkey] = {
				"glb": glb_path,
				"mat_key": mat_key,
				"crys_key": crys_key,
				"transforms": [] as Array[Transform3D],
			}
		(mm_buckets[bkey]["transforms"] as Array[Transform3D]).append(xform)
		decor_count += 1

		if is_near and wants_col and col_body != null:
			var cs: CollisionShape3D = CollisionShape3D.new()
			var cyl: CylinderShape3D = CylinderShape3D.new()
			cyl.radius = maxf(0.45, col_r)
			cyl.height = maxf(0.55, col_h)
			cs.shape = cyl
			cs.position = Vector3(wx, wy + y_offset + cyl.height * 0.42, wz)
			col_body.add_child(cs)
			collider_count += 1

		if add_glow_light:
			var omni: OmniLight3D = OmniLight3D.new()
			omni.light_color = light_col
			omni.light_energy = light_e
			omni.omni_range = 24.0 if biome == Contracts.BiomeId.GILDED else (30.0 if biome == Contracts.BiomeId.MYCELIAL else 27.0)
			omni.omni_attenuation = 1.15
			omni.light_volumetric_fog_energy = 3.2
			omni.shadow_enabled = false
			omni.distance_fade_enabled = true
			omni.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
			omni.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
			omni.position = Vector3(wx, wy + y_offset + 2.4 * sc, wz)
			root.add_child(omni)
			chunk_lights.append(omni)
			_register_light_if_possible(omni, 0)

	if is_near and col_body != null and collider_count == 0:
		root.remove_child(col_body)
		col_body.queue_free()

	# Build MultiMeshInstance3D batches (1 draw call per mesh part per variant).
	for bkey in mm_buckets.keys():
		var bucket: Dictionary = mm_buckets[bkey]
		var xforms: Array = bucket["transforms"]
		if xforms.is_empty():
			continue
		var entries: Array[Dictionary] = _get_mesh_entries(String(bucket["glb"]))
		var stone_mat: ShaderMaterial = _get_biome_stone_mat(String(bucket["mat_key"]))
		var crys_mat: ShaderMaterial = _get_crystal_mat(String(bucket["crys_key"]))
		for ei in range(entries.size()):
			var entry: Dictionary = entries[ei]
			var mesh_res: Mesh = entry["mesh"] as Mesh
			if mesh_res == null:
				continue
			var local_xf: Transform3D = entry["xform"]
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh_res
			mm.instance_count = xforms.size()
			for idx in range(xforms.size()):
				mm.set_instance_transform(idx, (xforms[idx] as Transform3D) * local_xf)
			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.name = "MM_%s_%d" % [String(entry["name"]), ei]
			mmi.multimesh = mm
			mmi.material_override = crys_mat if bool(entry["is_crystal"]) else stone_mat
			root.add_child(mmi)

	# 2. Mineable OreVein actors (only spawned on near chunks; deterministic IDs never shift!).
	if is_near:
		var vein_slots: int = 12
		var vein_idx: int = 0
		for _v in range(vein_slots):
			var vx: float = origin_x + rng.randf_range(6.0, CHUNK_SIZE_M - 6.0)
			var vz: float = origin_z + rng.randf_range(6.0, CHUNK_SIZE_M - 6.0)
			var vroll: float = rng.randf()
			var vsink: float = rng.randf_range(0.25, 0.38)
			var v_seed: int = rng.randi()

			var vbiome: int = _world_gen.sample_biome(vx, vz)
			var vy: float = _world_gen.sample_height(vx, vz)
			var vslope: float = _world_gen.sample_slope(vx, vz)
			var vwater: float = _world_gen.get_water_level(vbiome)
			if vslope > 0.28:
				continue
			if _world_gen.is_water(vx, vz) and vy < vwater - 0.35:
				continue
			if _world_gen.is_road(vx, vz) > 0.08 or _is_excluded(vx, vz, 3.0, local_exclusions):
				skipped_excluded += 1
				continue

			var node_id: String = "vein_%d_%d_%d" % [cx, cz, vein_idx]
			vein_idx += 1

			if _harvested_ids.has(node_id):
				skipped_harvested += 1
				continue

			var kind: String = _pick_vein_kind(vbiome, vroll)
			var wants_vein_light: bool = chunk_lights.size() < MAX_CHUNK_LIGHTS and kind in ["luminous_crystal", "aether_silver", "sunsteel"]
			var vein: _OreVeinScript = _OreVeinScript.new()
			vein.position = Vector3(vx, vy - maxf(vsink, 0.45) - vslope * 0.8, vz)
			root.add_child(vein)
			vein.setup(node_id, kind, vbiome, v_seed, _light_budget, wants_vein_light)
			vein.vein_depleted.connect(_on_vein_depleted)

			chunk_veins.append(vein)
			_active_veins[node_id] = vein

			var vl: OmniLight3D = vein.get_light()
			if vl != null and is_instance_valid(vl):
				vl.light_energy = clampf(vl.light_energy * 2.4, 3.8, 4.6)
				vl.omni_range = clampf(vl.omni_range * 2.1, 24.0, 30.0)
				vl.omni_attenuation = 1.15
				vl.light_volumetric_fog_energy = 3.2
				chunk_lights.append(vl)

	_chunk_roots[coord] = root
	_chunk_lights[coord] = chunk_lights
	_chunk_veins[coord] = chunk_veins
	_chunk_stats[coord] = {
		"decor": decor_count,
		"colliders": collider_count,
		"veins": chunk_veins.size(),
		"lights": chunk_lights.size(),
		"skipped_harvested": skipped_harvested,
		"skipped_excluded": skipped_excluded,
		"is_near": is_near,
	}


func clear_chunk(coord: Vector2i) -> void:
	if _chunk_lights.has(coord):
		var lights: Array = _chunk_lights[coord]
		for l_obj in lights:
			if is_instance_valid(l_obj) and l_obj is OmniLight3D:
				_unregister_light_if_possible(l_obj as OmniLight3D)
		_chunk_lights.erase(coord)

	if _chunk_veins.has(coord):
		var veins: Array = _chunk_veins[coord]
		for v_obj in veins:
			if is_instance_valid(v_obj) and v_obj is _OreVeinScript:
				var v: _OreVeinScript = v_obj as _OreVeinScript
				if _active_veins.has(v.node_id):
					_active_veins.erase(v.node_id)
		_chunk_veins.erase(coord)

	if _chunk_roots.has(coord):
		var raw_root: Variant = _chunk_roots[coord]
		if is_instance_valid(raw_root) and raw_root is Node:
			var root: Node = raw_root as Node
			if root.get_parent() != null:
				root.get_parent().remove_child(root)
			root.queue_free()
		_chunk_roots.erase(coord)

	_chunk_stats.erase(coord)


func clear_all() -> void:
	var coords: Array = _chunk_roots.keys().duplicate()
	for c in coords:
		clear_chunk(c as Vector2i)


func get_light_emitters(coord: Vector2i) -> Array[OmniLight3D]:
	var out: Array[OmniLight3D] = []
	if not _chunk_lights.has(coord):
		return out
	var arr: Array = _chunk_lights[coord]
	for l_obj in arr:
		if is_instance_valid(l_obj) and l_obj is OmniLight3D:
			out.append(l_obj as OmniLight3D)
	return out


func get_stats() -> Dictionary:
	var total_decor: int = 0
	var total_colliders: int = 0
	var total_veins: int = 0
	var total_lights: int = 0
	var total_skipped_harvested: int = 0
	for k in _chunk_stats.keys():
		var st: Dictionary = _chunk_stats[k]
		total_decor += int(st.get("decor", 0))
		total_colliders += int(st.get("colliders", 0))
		total_veins += int(st.get("veins", 0))
		total_lights += int(st.get("lights", 0))
		total_skipped_harvested += int(st.get("skipped_harvested", 0))
	return {
		"chunks_loaded": _chunk_roots.size(),
		"decor_rocks": total_decor,
		"rock_colliders": total_colliders,
		"active_veins": total_veins,
		"light_emitters": total_lights,
		"harvested_tracked": _harvested_ids.size(),
		"skipped_harvested": total_skipped_harvested,
	}


func _exit_tree() -> void:
	# Unregister lights and drop dictionary refs before Godot frees child nodes.
	for coord in _chunk_lights.keys():
		var lights: Array = _chunk_lights[coord]
		for l_obj in lights:
			if is_instance_valid(l_obj) and l_obj is OmniLight3D:
				_unregister_light_if_possible(l_obj as OmniLight3D)
	_chunk_lights.clear()
	_chunk_veins.clear()
	_active_veins.clear()
	_chunk_roots.clear()
	_chunk_stats.clear()


func _on_vein_depleted(depleted_id: String) -> void:
	_harvested_ids[depleted_id] = true
	vein_depleted.emit(depleted_id)


func _pick_vein_kind(biome_id: int, roll: float) -> String:
	if biome_id == Contracts.BiomeId.HOLLOWS:
		if roll < 0.30:
			return "stone"
		elif roll < 0.58:
			return "flint"
		elif roll < 0.84:
			return "copper"
		else:
			return "luminous_crystal"
	elif biome_id == Contracts.BiomeId.MYCELIAL:
		if roll < 0.28:
			return "stone"
		elif roll < 0.68:
			return "aether_silver"
		else:
			return "luminous_crystal"
	else:
		if roll < 0.24:
			return "stone"
		elif roll < 0.66:
			return "sunsteel"
		else:
			return "obsidian_gold"


func _collect_local_exclusions(origin_x: float, origin_z: float, size_m: float, pad: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var all_ex: Array[Dictionary] = _world_gen.get_exclusion_circles()
	var min_x: float = origin_x - pad
	var max_x: float = origin_x + size_m + pad
	var min_z: float = origin_z - pad
	var max_z: float = origin_z + size_m + pad
	for ex in all_ex:
		var p: Vector3 = ex["pos"]
		var r: float = float(ex["radius"])
		if p.x + r < min_x or p.x - r > max_x:
			continue
		if p.z + r < min_z or p.z - r > max_z:
			continue
		out.append(ex)
	return out


static func _is_excluded(x: float, z: float, extra_pad: float, exclusions: Array[Dictionary]) -> bool:
	for ex in exclusions:
		var p: Vector3 = ex["pos"]
		var r: float = float(ex["radius"]) + extra_pad
		var dx: float = x - p.x
		var dz: float = z - p.z
		if dx * dx + dz * dz < r * r:
			return true
	return false


func _register_light_if_possible(omni: OmniLight3D, priority: int) -> void:
	if _light_budget != null and is_instance_valid(_light_budget) and _light_budget.has_method("register_light"):
		_light_budget.call("register_light", omni, priority, false)


func _unregister_light_if_possible(omni: OmniLight3D) -> void:
	if _light_budget != null and is_instance_valid(_light_budget) and _light_budget.has_method("unregister_light"):
		_light_budget.call("unregister_light", omni)


static func _get_mesh_entries(glb_path: String) -> Array[Dictionary]:
	if _mesh_entries_cache.has(glb_path):
		return _mesh_entries_cache[glb_path] as Array[Dictionary]
	var out: Array[Dictionary] = []
	if ResourceLoader.exists(glb_path):
		var res: Resource = load(glb_path)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			_collect_meshes_recursive(inst, Transform3D.IDENTITY, out)
			inst.free()
	_mesh_entries_cache[glb_path] = out
	return out


static func _collect_meshes_recursive(node: Node, parent_xf: Transform3D, out: Array[Dictionary]) -> void:
	var cur_xf: Transform3D = parent_xf
	if node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var lname: String = mi.name.to_lower()
			var is_crys: bool = lname.contains("crystal") or lname.contains("shard") or lname.contains("rune")
			for s in range(mi.mesh.get_surface_count()):
				var sm: Material = mi.mesh.surface_get_material(s)
				if sm != null:
					var mn: String = sm.resource_name.to_lower()
					if mn.contains("crystal") or mn.contains("rune"):
						is_crys = true
			out.append({
				"mesh": mi.mesh,
				"xform": cur_xf,
				"name": mi.name,
				"is_crystal": is_crys,
			})
	for child in node.get_children():
		_collect_meshes_recursive(child, cur_xf, out)


static func _get_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
		_tex_cache[path] = t
	return t


static func _get_shader(path: String) -> Shader:
	if _shader_cache.has(path):
		return _shader_cache[path] as Shader
	var s: Shader = null
	if ResourceLoader.exists(path):
		s = load(path) as Shader
		_shader_cache[path] = s
	return s


func _get_biome_stone_mat(mat_key: String) -> ShaderMaterial:
	if _mat_cache.has(mat_key):
		return _mat_cache[mat_key] as ShaderMaterial

	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = _get_shader(SHADER_CEL)
	m.set_shader_parameter("map_mode", 2)
	m.set_shader_parameter("gloss", 0.0)
	m.set_shader_parameter("matte_shine", 0.0)

	if mat_key == "mycelial_rock":
		# Mycelial wet painted stone blocks (triplanar map_mode=2 avoids e_stone's y > 7.4m darkening).
		var mtex: Texture2D = _get_tex(TEX_E_WALL)
		m.set_shader_parameter("base_color", Color(0.84, 0.94, 0.92, 1.0))
		if mtex != null:
			m.set_shader_parameter("use_texture", true)
			m.set_shader_parameter("albedo_tex", mtex)
		m.set_shader_parameter("map_tile", 0.30)
		m.set_shader_parameter("albedo_saturation", 0.80)
		m.set_shader_parameter("self_glow", 0.18)
		m.set_shader_parameter("edge_strength", 0.32)
		m.set_shader_parameter("under_fade", 0.26)
		m.set_shader_parameter("rim_color", Color(0.46, 0.92, 0.84, 1.0))
		m.set_shader_parameter("rim_intensity", 0.16)
	elif mat_key == "gilded_rock":
		# Frostbound Peaks: snow-dusted glacial blue-white painted rock (triplanar map_mode=2).
		var gtex: Texture2D = _get_tex(TEX_ROCK_CLIFF)
		m.set_shader_parameter("base_color", Color(0.84, 0.91, 1.0, 1.0))
		if gtex != null:
			m.set_shader_parameter("use_texture", true)
			m.set_shader_parameter("albedo_tex", gtex)
		m.set_shader_parameter("map_tile", 0.28)
		m.set_shader_parameter("albedo_saturation", 0.36)
		m.set_shader_parameter("self_glow", 0.16)
		m.set_shader_parameter("edge_strength", 0.30)
		m.set_shader_parameter("under_fade", 0.26)
		m.set_shader_parameter("rim_color", Color(0.76, 0.92, 1.0, 1.0))
		m.set_shader_parameter("rim_intensity", 0.18)
	else:
		# Forest Dungeon Ruins: mossy painted cliff rock.
		var htex: Texture2D = _get_tex(TEX_ROCK_CLIFF)
		m.set_shader_parameter("base_color", Color(0.92, 0.96, 0.90, 1.0))
		if htex != null:
			m.set_shader_parameter("use_texture", true)
			m.set_shader_parameter("albedo_tex", htex)
		m.set_shader_parameter("map_tile", 0.28)
		m.set_shader_parameter("albedo_saturation", 0.88)
		m.set_shader_parameter("self_glow", 0.16)
		m.set_shader_parameter("edge_strength", 0.34)
		m.set_shader_parameter("under_fade", 0.28)
		m.set_shader_parameter("rim_color", Color(0.78, 0.92, 0.98, 1.0))
		m.set_shader_parameter("rim_intensity", 0.16)

	_mat_cache[mat_key] = m
	return m


func _get_crystal_mat(crys_key: String) -> ShaderMaterial:
	if _mat_cache.has(crys_key):
		return _mat_cache[crys_key] as ShaderMaterial

	var m: ShaderMaterial = null
	var deep_c: Color = Color(0.06, 0.28, 0.46, 1.0)
	var mid_c: Color = Color(0.14, 0.68, 0.82, 1.0)
	var bright_c: Color = Color(0.42, 0.92, 1.0, 1.0)
	var core_c: Color = Color(0.76, 1.0, 1.0, 1.0)
	var motif: int = 4
	var energy: float = 1.25

	if crys_key == "crystal_jade":
		deep_c = Color(0.05, 0.32, 0.26, 1.0)
		mid_c = Color(0.14, 0.74, 0.58, 1.0)
		bright_c = Color(0.44, 0.95, 0.78, 1.0)
		core_c = Color(0.78, 1.0, 0.90, 1.0)
		motif = 2
		energy = 1.35
	elif crys_key == "crystal_ice":
		deep_c = Color(0.12, 0.40, 0.76, 1.0)
		mid_c = Color("52b4ff")
		bright_c = Color("88f2ff")
		core_c = Color(0.90, 0.98, 1.0, 1.0)
		motif = 4
		energy = 1.35
	elif crys_key == "crystal_amber":
		deep_c = Color(0.42, 0.22, 0.08, 1.0)
		mid_c = Color(0.84, 0.50, 0.16, 1.0)
		bright_c = Color(0.98, 0.80, 0.38, 1.0)
		core_c = Color(1.0, 0.94, 0.68, 1.0)
		motif = 3
		energy = 1.15

	# Reuse BiomeMaterials.make_crystal_material if provided and compatible; always enforce base_blend_h = 0.0.
	if _biome_materials != null and _biome_materials.has_method("make_crystal_material"):
		var bm_res: Variant = _biome_materials.call("make_crystal_material", mid_c, energy)
		if bm_res is ShaderMaterial:
			m = (bm_res as ShaderMaterial).duplicate() as ShaderMaterial
	if m == null:
		m = ShaderMaterial.new()
		m.shader = _get_shader(SHADER_CRYSTAL)

	var ntex: Texture2D = _get_tex(TEX_NOISE)
	if ntex != null:
		m.set_shader_parameter("noise_tex", ntex)
	m.set_shader_parameter("deep_color", deep_c)
	m.set_shader_parameter("mid_color", mid_c)
	m.set_shader_parameter("bright_color", bright_c)
	m.set_shader_parameter("core_color", core_c)
	m.set_shader_parameter("rim_color", bright_c)
	m.set_shader_parameter("edge_color", mid_c)
	m.set_shader_parameter("edge_top_color", core_c)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("bloom_boost", 0.50)
	m.set_shader_parameter("max_hdr", 2.30)
	m.set_shader_parameter("motif_mode", motif)
	m.set_shader_parameter("base_blend_h", 0.0)
	m.set_shader_parameter("use_mesh_tex", false)

	_mat_cache[crys_key] = m
	return m
