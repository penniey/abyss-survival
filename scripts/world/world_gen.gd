class_name WorldGen
extends RefCounted

## Deterministic 2400 m x 2400 m sunless continent terrain, landmarks, roads,
## water levels, and updraft vents for Abyssal Vale.
##
## Pure math with zero scene-tree or autoload dependencies. Once constructed,
## all sampling methods are read-only and safe to call from chunk worker threads.
##
## Chunk coordinate convention for sample_chunk_heights(chunk_x, chunk_z, res):
##   Centered 15 x 15 grid covering [-1200, +1200] m on X and Z.
##   chunk_x, chunk_z in [-7..7], where chunk (0, 0) covers [-80, +80] m:
##     origin_x = float(chunk_x) * CHUNK_SIZE_M - CHUNK_SIZE_M * 0.5
##     origin_z = float(chunk_z) * CHUNK_SIZE_M - CHUNK_SIZE_M * 0.5
##   Row-major vertex layout (iz * res + ix), sharing edge vertices across neighbors.

const _BiomeMapScript := preload("res://scripts/world/biome_map.gd")

const WORLD_SIZE_M: float = 2400.0
const WORLD_HALF_M: float = 1200.0
const CHUNK_SIZE_M: float = 160.0
const GRID_CHUNKS: int = 15

const HOLLOWS: int = 0
const MYCELIAL: int = 1
const GILDED: int = 2

const WATER_LEVEL_MYCELIAL: float = 10.0
const NO_WATER_LEVEL: float = -100.0

const MIN_INTERIOR_HEIGHT: float = 4.0
const MAX_INTERIOR_HEIGHT: float = 138.0
const WALL_START_R: float = 1060.0
const WALL_END_R: float = 1200.0
const WALL_MIN_HEIGHT: float = 220.0
const WALL_MAX_HEIGHT: float = 310.0

const SPAWN_CLEARING_R: float = 28.0
const SPAWN_CLEARING_BLEND_R: float = 62.0
const SPAWN_CLEARING_Y: float = 18.0
const SPAWN_OFFSET_Z: float = 8.0

const BOSS_RADII: Array[float] = [38.0, 40.0, 44.0]
const BOSS_BLEND_MARGINS: Array[float] = [36.0, 42.0, 48.0]

const _NORMAL_EPS: float = 0.8
const _INV_HALF_PI: float = 2.0 / PI

var _seed: int = 42069
var _biome_map: _BiomeMapScript

# Multi-octave deterministic terrain noise generators.
var _hollows_base: FastNoiseLite
var _hollows_ridge: FastNoiseLite
var _hollows_detail: FastNoiseLite

var _mycelial_canyon: FastNoiseLite
var _mycelial_basin: FastNoiseLite
var _mycelial_ridge: FastNoiseLite

var _gilded_mesa: FastNoiseLite
var _gilded_river: FastNoiseLite
var _gilded_ridge: FastNoiseLite

var _cliff_noise: FastNoiseLite
var _road_warp_noise: FastNoiseLite

# Flattened pad storage (SoA PackedFloat32Array for fast zero-alloc height queries).
var _pad_x: PackedFloat32Array = PackedFloat32Array()
var _pad_z: PackedFloat32Array = PackedFloat32Array()
var _pad_y: PackedFloat32Array = PackedFloat32Array()
var _pad_inner_r: PackedFloat32Array = PackedFloat32Array()
var _pad_outer_r: PackedFloat32Array = PackedFloat32Array()
var _pad_outer_r_sq: PackedFloat32Array = PackedFloat32Array()
var _pad_count: int = 0

# Precomputed landmark anchors.
var _spawn_pos: Vector3 = Vector3(0.0, SPAWN_CLEARING_Y, SPAWN_OFFSET_Z)
var _boss_positions: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _poi_by_biome: Array[Array] = [[], [], []]
var _updraft_vents: Array[Dictionary] = []
var _exclusion_circles: Array[Dictionary] = []

# Precomputed road segments (SoA) with global bounding box for fast rejection.
var _road_ax: PackedFloat32Array = PackedFloat32Array()
var _road_az: PackedFloat32Array = PackedFloat32Array()
var _road_bx: PackedFloat32Array = PackedFloat32Array()
var _road_bz: PackedFloat32Array = PackedFloat32Array()
var _road_half_w: PackedFloat32Array = PackedFloat32Array()
var _road_blend_w: PackedFloat32Array = PackedFloat32Array()
var _road_count: int = 0
var _road_min_x: float = 0.0
var _road_max_x: float = 0.0
var _road_min_z: float = 0.0
var _road_max_z: float = 0.0


func _init(seed_value: int = 42069) -> void:
	_seed = seed_value
	_biome_map = _BiomeMapScript.new(seed_value)
	_init_noises(seed_value)
	_build_pads_and_anchors(seed_value)
	_build_roads(seed_value)
	_build_updraft_vents(seed_value)
	_build_exclusion_circles()


func get_seed() -> int:
	return _seed


func get_biome_map() -> _BiomeMapScript:
	return _biome_map


func get_spawn_pos() -> Vector3:
	return _spawn_pos


func get_boss_altar_pos(biome_id: int) -> Vector3:
	if biome_id >= 0 and biome_id < _boss_positions.size():
		return _boss_positions[biome_id]
	return _boss_positions[HOLLOWS]


func get_boss_altar_radius(biome_id: int) -> float:
	if biome_id >= 0 and biome_id < BOSS_RADII.size():
		return BOSS_RADII[biome_id]
	return BOSS_RADII[HOLLOWS]


## Returns Array[Dictionary] of { "id": String, "pos": Vector3, "radius": float, "kind": String }.
func get_poi_anchors(biome_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if biome_id < 0 or biome_id >= _poi_by_biome.size():
		return out
	var src: Array = _poi_by_biome[biome_id]
	for entry in src:
		out.append((entry as Dictionary).duplicate())
	return out


## Returns Array[Dictionary] of { "pos": Vector3, "radius": float, "height": float, "lift": float, "biome": int }.
func get_updraft_vents() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in _updraft_vents:
		out.append(entry.duplicate())
	return out


## Returns Array[Dictionary] of { "id": String, "pos": Vector3, "radius": float, "kind": String }
## covering spawn clearing, boss arenas, POIs, road corridors, and updraft vents.
func get_exclusion_circles() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in _exclusion_circles:
		out.append(entry.duplicate())
	return out


func get_water_level(biome_id: int) -> float:
	if biome_id == MYCELIAL:
		return WATER_LEVEL_MYCELIAL
	return NO_WATER_LEVEL


func is_water(x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	var w: Vector3 = _biome_map.sample_biome_weights(x, z)
	if w.y <= 0.35:
		return false
	return sample_height(x, z) < WATER_LEVEL_MYCELIAL


func sample_biome(x: float, z: float) -> int:
	return _biome_map.sample_biome(x, z)


func sample_biome_weights(x: float, z: float) -> Vector3:
	return _biome_map.sample_biome_weights(x, z)


## Returns 0..1 dirt road weight connecting spawn -> Boss 1 -> Biome 1 & 2 entry corridors.
func is_road(x: float, z: float) -> float:
	if not is_finite(x) or not is_finite(z) or _road_count == 0:
		return 0.0
	if x < _road_min_x or x > _road_max_x or z < _road_min_z or z > _road_max_z:
		return 0.0

	var best: float = 0.0
	for i in range(_road_count):
		var ax: float = _road_ax[i]
		var az: float = _road_az[i]
		var bx: float = _road_bx[i]
		var bz: float = _road_bz[i]
		var vx: float = bx - ax
		var vz: float = bz - az
		var len_sq: float = vx * vx + vz * vz
		var t: float = 0.0
		if len_sq > 0.0001:
			t = clampf(((x - ax) * vx + (z - az) * vz) / len_sq, 0.0, 1.0)
		var px: float = ax + vx * t
		var pz: float = az + vz * t
		var dx: float = x - px
		var dz: float = z - pz
		var hw: float = _road_half_w[i]
		var bw: float = _road_blend_w[i]
		var max_r: float = hw + bw
		var d_sq: float = dx * dx + dz * dz
		if d_sq >= max_r * max_r:
			continue
		var d: float = sqrt(d_sq)
		var w: float = 1.0 - _smoothstep(hw, max_r, d)
		if w > best:
			best = w
			if best >= 0.999:
				break

	if best <= 0.0:
		return 0.0

	# Fade dirt trail gently as it meets each boss stone plaza rim.
	for b in range(3):
		var bp: Vector3 = _boss_positions[b]
		var br: float = BOSS_RADII[b]
		var bdx: float = x - bp.x
		var bdz: float = z - bp.z
		var bd_sq: float = bdx * bdx + bdz * bdz
		var fade_out: float = br + 4.0
		if bd_sq < fade_out * fade_out:
			var bd: float = sqrt(bd_sq)
			best *= _smoothstep(br - 10.0, fade_out, bd)

	return clampf(best, 0.0, 1.0)


func sample_height(x: float, z: float) -> float:
	if not is_finite(x) or not is_finite(z):
		return SPAWN_CLEARING_Y

	var r: float = sqrt(x * x + z * z)
	# Fast path outside perimeter wall crest: keeps edge strictly finite within [220, 310] m.
	if r >= WALL_END_R:
		return _sample_wall_height(x, z)

	var h: float = _sample_raw_height(x, z)
	h = _soft_clamp(h, MIN_INTERIOR_HEIGHT, MAX_INTERIOR_HEIGHT, 6.0)
	h = _apply_pads(x, z, h)

	if r > WALL_START_R:
		var t_lin: float = _smoothstep(WALL_START_R, WALL_END_R, r)
		# Slightly steeper concave rise toward the distant abyssal rim.
		var t_wall: float = lerpf(t_lin, t_lin * t_lin, 0.45)
		var wall_h: float = _sample_wall_height(x, z)
		h = lerpf(h, wall_h, t_wall)

	if not is_finite(h):
		return SPAWN_CLEARING_Y
	return h


func sample_normal(x: float, z: float) -> Vector3:
	if not is_finite(x) or not is_finite(z):
		return Vector3.UP
	var hl: float = sample_height(x - _NORMAL_EPS, z)
	var hr: float = sample_height(x + _NORMAL_EPS, z)
	var hd: float = sample_height(x, z - _NORMAL_EPS)
	var hu: float = sample_height(x, z + _NORMAL_EPS)
	var n: Vector3 = Vector3(hl - hr, 2.0 * _NORMAL_EPS, hd - hu)
	var len_sq: float = n.length_squared()
	if len_sq <= 0.000001:
		return Vector3.UP
	return n / sqrt(len_sq)


## Returns normalized slope: 0.0 = flat, 1.0 = vertical (linear in surface angle).
func sample_slope(x: float, z: float) -> float:
	var n: Vector3 = sample_normal(x, z)
	var ny: float = clampf(n.y, 0.0, 1.0)
	return clampf(acos(ny) * _INV_HALF_PI, 0.0, 1.0)


## Samples a centered chunk (chunk_x, chunk_z in [-7..7]) into a res x res row-major height array.
func sample_chunk_heights(chunk_x: int, chunk_z: int, res: int) -> PackedFloat32Array:
	var origin_x: float = float(chunk_x) * CHUNK_SIZE_M - CHUNK_SIZE_M * 0.5
	var origin_z: float = float(chunk_z) * CHUNK_SIZE_M - CHUNK_SIZE_M * 0.5
	return sample_rect_heights(origin_x, origin_z, CHUNK_SIZE_M, CHUNK_SIZE_M, res, res)


## Samples any world-space rectangle into a row-major (iz * res_x + ix) PackedFloat32Array.
func sample_rect_heights(
	origin_x: float,
	origin_z: float,
	size_x: float,
	size_z: float,
	res_x: int,
	res_z: int
) -> PackedFloat32Array:
	var rx: int = maxi(res_x, 2)
	var rz: int = maxi(res_z, 2)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(rx * rz)
	var step_x: float = size_x / float(rx - 1)
	var step_z: float = size_z / float(rz - 1)
	var idx: int = 0
	for iz in range(rz):
		var wz: float = origin_z + float(iz) * step_z
		for ix in range(rx):
			var wx: float = origin_x + float(ix) * step_x
			out[idx] = sample_height(wx, wz)
			idx += 1
	return out


func _init_noises(seed_val: int) -> void:
	_hollows_base = _make_noise(seed_val + 11, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 0.0024, 4, 2.0, 0.5)
	_hollows_ridge = _make_noise(seed_val + 23, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_RIDGED, 0.0021, 3, 2.1, 0.48)
	_hollows_detail = _make_noise(seed_val + 37, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 0.0110, 2, 2.0, 0.45)

	_mycelial_canyon = _make_noise(seed_val + 53, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 0.0028, 4, 2.05, 0.52)
	_mycelial_basin = _make_noise(seed_val + 67, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 0.0042, 3, 2.0, 0.5)
	_mycelial_ridge = _make_noise(seed_val + 79, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_RIDGED, 0.0026, 3, 2.1, 0.5)

	_gilded_mesa = _make_noise(seed_val + 97, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 0.0025, 4, 2.0, 0.48)
	_gilded_river = _make_noise(seed_val + 113, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_RIDGED, 0.0022, 3, 2.0, 0.5)
	_gilded_ridge = _make_noise(seed_val + 131, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 0.0055, 3, 2.1, 0.45)

	_cliff_noise = _make_noise(seed_val + 157, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 0.0038, 3, 2.0, 0.5)
	_road_warp_noise = _make_noise(seed_val + 173, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 0.0085, 2, 2.0, 0.5)


func _sample_raw_height(x: float, z: float) -> float:
	var w: Vector3 = _biome_map.sample_biome_weights(x, z)
	var h: float = 0.0
	# Skip noise evaluation for zero-weight biomes (saves 2-3x work in biome interiors).
	if w.x > 0.0001:
		h += w.x * _sample_hollows_height(x, z)
	if w.y > 0.0001:
		h += w.y * _sample_mycelial_height(x, z)
	if w.z > 0.0001:
		h += w.z * _sample_gilded_height(x, z)
	return h


func _sample_hollows_height(x: float, z: float) -> float:
	# Rolling mossy valleys with elevated glide-launch ridges overlooking basins.
	var base_n: float = _hollows_base.get_noise_2d(x, z)
	var ridge_n: float = clampf((_hollows_ridge.get_noise_2d(x, z) + 0.35) * 0.82, 0.0, 1.0)
	var detail_n: float = _hollows_detail.get_noise_2d(x, z)
	var hills: float = base_n * 21.0 + 27.0
	var ridges: float = ridge_n * ridge_n * 48.0
	return hills + ridges + detail_n * 3.8


func _sample_mycelial_height(x: float, z: float) -> float:
	# Terraced fungal canyons with smooth stepped shelves and glowing caustic pool basins (< 10 m).
	var canyon_n: float = _mycelial_canyon.get_noise_2d(x, z)
	var raw_elev: float = canyon_n * 42.0 + 38.0
	var terraced: float = _soft_terrace(raw_elev, 11.5, 0.34)
	var ridge_n: float = clampf((_mycelial_ridge.get_noise_2d(x, z) + 0.25) * 0.8, 0.0, 1.0)
	terraced += ridge_n * ridge_n * 34.0

	# Carve natural low caustic lake basins below WATER_LEVEL_MYCELIAL (10.0 m).
	var basin_n: float = _mycelial_basin.get_noise_2d(x, z)
	if basin_n < -0.14:
		var pool_t: float = _smoothstep(-0.14, -0.52, basin_n)
		var pool_floor: float = 5.4 + clampf((basin_n + 0.55) * 7.0, 0.0, 3.2)
		terraced = lerpf(terraced, pool_floor, pool_t * 0.92)
	return terraced


func _sample_gilded_height(x: float, z: float) -> float:
	# Flat-topped sandstone mesas & stepped crypt plateaus cut by sunken dry riverbeds.
	var mesa_n: float = _gilded_mesa.get_noise_2d(x, z)
	var mesa_norm: float = clampf((mesa_n + 0.85) / 1.7, 0.0, 1.0)
	# S-curve pushes values toward canyon floors or high plateau tops.
	var plateau: float = _smoothstep(0.28, 0.72, mesa_norm)
	var plateau_h: float = 16.0 + _soft_terrace(plateau * 86.0, 18.0, 0.28)
	var ridge_detail: float = _gilded_ridge.get_noise_2d(x, z) * 9.5

	# Sunken dry canyons / riverbeds carved with ridged noise peaking along narrow channels.
	var river_n: float = _gilded_river.get_noise_2d(x, z)
	var channel_t: float = _smoothstep(0.62, 0.92, river_n)
	var riverbed_y: float = 8.5 + maxf(0.0, ridge_detail * 0.35)
	return lerpf(plateau_h + ridge_detail, riverbed_y, channel_t * 0.88)


func _sample_wall_height(x: float, z: float) -> float:
	var n: float = _cliff_noise.get_noise_2d(x, z)
	return clampf(264.0 + n * 48.0, WALL_MIN_HEIGHT, WALL_MAX_HEIGHT)


func _apply_pads(x: float, z: float, base_h: float) -> float:
	var total_w: float = 0.0
	var weighted_y: float = 0.0
	var max_w: float = 0.0

	for i in range(_pad_count):
		var dx: float = x - _pad_x[i]
		var dz: float = z - _pad_z[i]
		var d_sq: float = dx * dx + dz * dz
		if d_sq >= _pad_outer_r_sq[i]:
			continue
		var d: float = sqrt(d_sq)
		var w: float = 1.0 - _smoothstep(_pad_inner_r[i], _pad_outer_r[i], d)
		if w <= 0.0001:
			continue
		total_w += w
		weighted_y += w * _pad_y[i]
		if w > max_w:
			max_w = w

	if total_w <= 0.0001:
		return base_h
	var target_y: float = weighted_y / total_w
	return lerpf(base_h, target_y, clampf(max_w, 0.0, 1.0))


func _add_pad(px: float, pz: float, py: float, inner_r: float, outer_r: float) -> void:
	_pad_x.append(px)
	_pad_z.append(pz)
	_pad_y.append(py)
	_pad_inner_r.append(inner_r)
	_pad_outer_r.append(outer_r)
	_pad_outer_r_sq.append(outer_r * outer_r)
	_pad_count += 1


func _build_pads_and_anchors(seed_val: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val + 9001

	# 1. Starter Standing Stones Clearing at (0, 0), spawn at (0, 18.0, 8).
	_add_pad(0.0, 0.0, SPAWN_CLEARING_Y, SPAWN_CLEARING_R, SPAWN_CLEARING_BLEND_R)
	_spawn_pos = Vector3(0.0, SPAWN_CLEARING_Y, SPAWN_OFFSET_Z)

	# 2. Boss Altars (guaranteed flat pads, verified inside intended biome and r < 1050 m).
	var b0_angle: float = -PI * 0.5 + 0.14 + rng.randf_range(-0.08, 0.08)
	var b0_dist: float = 286.0 + rng.randf_range(-6.0, 6.0)
	var b0_xz: Vector2 = _ensure_in_biome(
		Vector2(cos(b0_angle) * b0_dist, sin(b0_angle) * b0_dist),
		Vector2(38.0, -284.0),
		HOLLOWS,
		340.0
	)
	var b0_y: float = 26.0
	_boss_positions[HOLLOWS] = Vector3(b0_xz.x, b0_y, b0_xz.y)
	_add_pad(b0_xz.x, b0_xz.y, b0_y, BOSS_RADII[HOLLOWS], BOSS_RADII[HOLLOWS] + BOSS_BLEND_MARGINS[HOLLOWS])

	var b1_angle: float = -PI * 0.75 + rng.randf_range(-0.06, 0.06)
	var b1_dist: float = 680.0 + rng.randf_range(-10.0, 10.0)
	var b1_xz: Vector2 = _ensure_in_biome(
		Vector2(cos(b1_angle) * b1_dist, sin(b1_angle) * b1_dist),
		Vector2(-481.0, -481.0),
		MYCELIAL,
		980.0
	)
	var b1_y: float = 14.5
	_boss_positions[MYCELIAL] = Vector3(b1_xz.x, b1_y, b1_xz.y)
	_add_pad(b1_xz.x, b1_xz.y, b1_y, BOSS_RADII[MYCELIAL], BOSS_RADII[MYCELIAL] + BOSS_BLEND_MARGINS[MYCELIAL])

	var b2_angle: float = PI * 0.25 + rng.randf_range(-0.06, 0.06)
	var b2_dist: float = 760.0 + rng.randf_range(-10.0, 10.0)
	var b2_xz: Vector2 = _ensure_in_biome(
		Vector2(cos(b2_angle) * b2_dist, sin(b2_angle) * b2_dist),
		Vector2(539.0, 536.0),
		GILDED,
		990.0
	)
	var b2_y: float = 48.0
	_boss_positions[GILDED] = Vector3(b2_xz.x, b2_y, b2_xz.y)
	_add_pad(b2_xz.x, b2_xz.y, b2_y, BOSS_RADII[GILDED], BOSS_RADII[GILDED] + BOSS_BLEND_MARGINS[GILDED])

	# 3. Rich POIs (7 per biome = 21 total), spaced clear of spawn/bosses and inside r < 1010 m.
	var poi_specs: Array[Dictionary] = [
		# Biome 0: The Sunken Hollows
		{ "biome": HOLLOWS, "id": "hollows_waystation_south", "kind": "waystation", "x": 115.0, "z": 110.0, "r": 18.0, "blend": 20.0, "y_override": 22.0 },
		{ "biome": HOLLOWS, "id": "hollows_crystal_grove_west", "kind": "crystal_grove", "x": -205.0, "z": 85.0, "r": 22.0, "blend": 22.0, "y_override": -1.0 },
		{ "biome": HOLLOWS, "id": "hollows_viaduct_ruins", "kind": "viaduct_ruins", "x": -165.0, "z": -175.0, "r": 26.0, "blend": 26.0, "y_override": 38.0 },
		{ "biome": HOLLOWS, "id": "hollows_colossal_ruins", "kind": "colossal_ruins", "x": 265.0, "z": -110.0, "r": 24.0, "blend": 24.0, "y_override": 48.0 },
		{ "biome": HOLLOWS, "id": "hollows_brazier_bridge", "kind": "brazier_bridge", "x": 245.0, "z": 55.0, "r": 16.0, "blend": 18.0, "y_override": 20.0 },
		{ "biome": HOLLOWS, "id": "hollows_overlook_ridge", "kind": "glide_overlook", "x": -30.0, "z": 260.0, "r": 18.0, "blend": 26.0, "y_override": 62.0 },
		{ "biome": HOLLOWS, "id": "hollows_lantern_shrine", "kind": "waystation", "x": -265.0, "z": -245.0, "r": 16.0, "blend": 18.0, "y_override": 24.0 },

		# Biome 1: The Mycelial Depths
		{ "biome": MYCELIAL, "id": "mycelial_entry_gate", "kind": "waystation", "x": -370.0, "z": -495.0, "r": 20.0, "blend": 22.0, "y_override": 26.0 },
		{ "biome": MYCELIAL, "id": "mycelial_silver_mine_west", "kind": "silver_mine", "x": -735.0, "z": -175.0, "r": 24.0, "blend": 24.0, "y_override": 32.0 },
		{ "biome": MYCELIAL, "id": "mycelial_silver_mine_north", "kind": "silver_mine", "x": -170.0, "z": -760.0, "r": 22.0, "blend": 24.0, "y_override": 34.0 },
		{ "biome": MYCELIAL, "id": "mycelial_caustic_lake_west", "kind": "caustic_lake", "x": -645.0, "z": -355.0, "r": 42.0, "blend": 28.0, "y_override": 6.2 },
		{ "biome": MYCELIAL, "id": "mycelial_caustic_lake_north", "kind": "caustic_lake", "x": -345.0, "z": -735.0, "r": 38.0, "blend": 26.0, "y_override": 6.5 },
		{ "biome": MYCELIAL, "id": "mycelial_spore_grove", "kind": "crystal_grove", "x": -825.0, "z": -510.0, "r": 22.0, "blend": 26.0, "y_override": 54.0 },
		{ "biome": MYCELIAL, "id": "mycelial_brazier_bridge", "kind": "brazier_bridge", "x": -680.0, "z": 40.0, "r": 18.0, "blend": 20.0, "y_override": 22.0 },

		# Biome 2: The Gilded Sunless Wastes (includes the 3 Crypt Relic Sanctuaries)
		{ "biome": GILDED, "id": "gilded_entry_gate", "kind": "waystation", "x": 430.0, "z": 390.0, "r": 20.0, "blend": 22.0, "y_override": 30.0 },
		{ "biome": GILDED, "id": "gilded_crypt_sanctuary_1", "kind": "crypt_sanctuary", "x": 730.0, "z": 210.0, "r": 24.0, "blend": 26.0, "y_override": 44.0 },
		{ "biome": GILDED, "id": "gilded_crypt_sanctuary_2", "kind": "crypt_sanctuary", "x": 240.0, "z": 745.0, "r": 24.0, "blend": 26.0, "y_override": 40.0 },
		{ "biome": GILDED, "id": "gilded_crypt_sanctuary_3", "kind": "crypt_sanctuary", "x": 845.0, "z": 495.0, "r": 26.0, "blend": 28.0, "y_override": 64.0 },
		{ "biome": GILDED, "id": "gilded_viaduct_ruins", "kind": "viaduct_ruins", "x": 595.0, "z": 25.0, "r": 26.0, "blend": 26.0, "y_override": 56.0 },
		{ "biome": GILDED, "id": "gilded_colossal_ruins", "kind": "colossal_ruins", "x": 75.0, "z": 675.0, "r": 28.0, "blend": 26.0, "y_override": 24.0 },
		{ "biome": GILDED, "id": "gilded_brazier_bridge", "kind": "brazier_bridge", "x": 555.0, "z": 795.0, "r": 18.0, "blend": 22.0, "y_override": 36.0 },
	]

	for spec in poi_specs:
		var biome_id: int = spec["biome"]
		var base_xz: Vector2 = Vector2(spec["x"], spec["z"])
		var jitter_r: float = rng.randf_range(0.0, 14.0)
		var jitter_a: float = rng.randf_range(0.0, TAU)
		var candidate: Vector2 = base_xz + Vector2(cos(jitter_a) * jitter_r, sin(jitter_a) * jitter_r)
		var safe_xz: Vector2 = _ensure_in_biome(candidate, base_xz, biome_id, 995.0)

		var target_y: float = spec["y_override"]
		if target_y < 0.0:
			var raw_y: float = _sample_raw_height(safe_xz.x, safe_xz.y)
			if biome_id == MYCELIAL and spec["kind"] != "caustic_lake":
				target_y = clampf(raw_y, 14.5, 68.0)
			elif biome_id == GILDED:
				target_y = clampf(raw_y, 22.0, 82.0)
			else:
				target_y = clampf(raw_y, 16.0, 70.0)

		var inner_r: float = spec["r"]
		var blend_margin: float = spec["blend"]
		_add_pad(safe_xz.x, safe_xz.y, target_y, inner_r, inner_r + blend_margin)

		var poi_entry: Dictionary = {
			"id": String(spec["id"]),
			"pos": Vector3(safe_xz.x, target_y, safe_xz.y),
			"radius": inner_r,
			"kind": String(spec["kind"]),
		}
		_poi_by_biome[biome_id].append(poi_entry)


func _ensure_in_biome(candidate: Vector2, fallback: Vector2, target_biome: int, max_r: float) -> Vector2:
	var p: Vector2 = candidate
	var r: float = p.length()
	if r > max_r and r > 0.001:
		p *= max_r / r
	if _biome_map.sample_biome(p.x, p.y) == target_biome:
		return p
	var fb: Vector2 = fallback
	var fb_r: float = fb.length()
	if fb_r > max_r and fb_r > 0.001:
		fb *= max_r / fb_r
	if _biome_map.sample_biome(fb.x, fb.y) == target_biome:
		return fb
	# Radial search toward biome's interior if a custom seed heavily warps boundaries.
	var dir: Vector2 = fb.normalized() if fb_r > 0.001 else Vector2.RIGHT
	for step_r in [200.0, 400.0, 620.0, 760.0, 880.0]:
		if step_r > max_r:
			continue
		var probe: Vector2 = dir * step_r
		if _biome_map.sample_biome(probe.x, probe.y) == target_biome:
			return probe
	return fb


func _build_roads(seed_val: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val + 4409

	var spawn_2d: Vector2 = Vector2(0.0, 0.0)
	var b0_2d: Vector2 = Vector2(_boss_positions[HOLLOWS].x, _boss_positions[HOLLOWS].z)
	var b1_2d: Vector2 = Vector2(_boss_positions[MYCELIAL].x, _boss_positions[MYCELIAL].z)
	var b2_2d: Vector2 = Vector2(_boss_positions[GILDED].x, _boss_positions[GILDED].z)

	var lantern_shrine: Vector2 = _find_poi_xz(HOLLOWS, "hollows_lantern_shrine", Vector2(-265.0, -245.0))
	var brazier_bridge: Vector2 = _find_poi_xz(HOLLOWS, "hollows_brazier_bridge", Vector2(245.0, 55.0))
	var waystation_south: Vector2 = _find_poi_xz(HOLLOWS, "hollows_waystation_south", Vector2(115.0, 110.0))
	var mycelial_gate: Vector2 = _find_poi_xz(MYCELIAL, "mycelial_entry_gate", Vector2(-370.0, -495.0))
	var gilded_gate: Vector2 = _find_poi_xz(GILDED, "gilded_entry_gate", Vector2(430.0, 390.0))

	# Stop outer boss corridor trails cleanly at boss stone rims.
	var b1_rim: Vector2 = b1_2d + (mycelial_gate - b1_2d).normalized() * (BOSS_RADII[MYCELIAL] - 4.0)
	var b2_rim: Vector2 = b2_2d + (gilded_gate - b2_2d).normalized() * (BOSS_RADII[GILDED] - 4.0)

	# 1. Spawn -> Boss 1 (main north valley road).
	_add_curved_road(spawn_2d, b0_2d, 4.2, 3.6, 22.0, 16, rng)
	# 2. Boss 1 -> Lantern Shrine -> Mycelial Entry Gate -> Boss 2 rim.
	_add_curved_road(b0_2d, lantern_shrine, 3.8, 3.4, 24.0, 16, rng)
	_add_curved_road(lantern_shrine, mycelial_gate, 3.8, 3.4, 26.0, 16, rng)
	_add_curved_road(mycelial_gate, b1_rim, 3.4, 3.2, 16.0, 12, rng)
	# 3. Boss 1 -> East Crossing (brazier bridge) -> direct link to Gilded corridor.
	_add_curved_road(b0_2d, brazier_bridge, 3.6, 3.4, 28.0, 18, rng)
	# 4. Spawn -> South Waystation -> East Crossing.
	_add_curved_road(spawn_2d, waystation_south, 3.8, 3.2, 18.0, 12, rng)
	_add_curved_road(waystation_south, brazier_bridge, 3.6, 3.2, 16.0, 12, rng)
	# 5. East Crossing -> Gilded Entry Gate -> Boss 3 rim.
	_add_curved_road(brazier_bridge, gilded_gate, 3.8, 3.5, 28.0, 18, rng)
	_add_curved_road(gilded_gate, b2_rim, 3.5, 3.2, 18.0, 12, rng)

	if _road_count > 0:
		var min_x: float = INF
		var max_x: float = -INF
		var min_z: float = INF
		var max_z: float = -INF
		for i in range(_road_count):
			var pad: float = _road_half_w[i] + _road_blend_w[i]
			min_x = minf(min_x, minf(_road_ax[i], _road_bx[i]) - pad)
			max_x = maxf(max_x, maxf(_road_ax[i], _road_bx[i]) + pad)
			min_z = minf(min_z, minf(_road_az[i], _road_bz[i]) - pad)
			max_z = maxf(max_z, maxf(_road_az[i], _road_bz[i]) + pad)
		_road_min_x = min_x
		_road_max_x = max_x
		_road_min_z = min_z
		_road_max_z = max_z


func _add_curved_road(
	p0: Vector2,
	p2: Vector2,
	half_w: float,
	blend_w: float,
	max_bend: float,
	steps: int,
	rng: RandomNumberGenerator
) -> void:
	var dir: Vector2 = p2 - p0
	var seg_len: float = dir.length()
	if seg_len < 1.0:
		return
	var perp: Vector2 = Vector2(-dir.y, dir.x) / seg_len
	var mid: Vector2 = (p0 + p2) * 0.5
	var bend: float = rng.randf_range(-max_bend, max_bend)
	var p1: Vector2 = mid + perp * bend

	var prev: Vector2 = p0
	for s in range(1, steps + 1):
		var t: float = float(s) / float(steps)
		var omt: float = 1.0 - t
		var pt: Vector2 = p0 * (omt * omt) + p1 * (2.0 * omt * t) + p2 * (t * t)
		# Gentle organic wiggle inside interior points (zero at endpoints so segments join tightly).
		if s < steps:
			var edge_env: float = sin(t * PI)
			var w: float = _road_warp_noise.get_noise_2d(pt.x, pt.y) * 9.0 * edge_env
			pt += perp * w
		_road_ax.append(prev.x)
		_road_az.append(prev.y)
		_road_bx.append(pt.x)
		_road_bz.append(pt.y)
		_road_half_w.append(half_w)
		_road_blend_w.append(blend_w)
		_road_count += 1
		prev = pt


func _find_poi_xz(biome_id: int, poi_id: String, fallback: Vector2) -> Vector2:
	for entry in _poi_by_biome[biome_id]:
		var d: Dictionary = entry
		if String(d["id"]) == poi_id:
			var p: Vector3 = d["pos"]
			return Vector2(p.x, p.z)
	return fallback


func _build_updraft_vents(seed_val: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val + 7717

	# 34 strategically placed updrafts (10 Hollows, 12 Mycelial, 12 Gilded) for effortless gliding.
	var vent_specs: Array[Dictionary] = [
		# Hollows (10)
		{ "x": -95.0, "z": 120.0, "r": 9.0, "h": 58.0, "lift": 20.0, "biome": HOLLOWS },
		{ "x": 165.0, "z": -55.0, "r": 9.5, "h": 62.0, "lift": 21.0, "biome": HOLLOWS },
		{ "x": -90.0, "z": -230.0, "r": 9.0, "h": 60.0, "lift": 21.0, "biome": HOLLOWS },
		{ "x": 140.0, "z": -235.0, "r": 9.5, "h": 64.0, "lift": 22.0, "biome": HOLLOWS },
		{ "x": -295.0, "z": -35.0, "r": 10.0, "h": 68.0, "lift": 22.0, "biome": HOLLOWS },
		{ "x": 18.0, "z": 185.0, "r": 9.5, "h": 66.0, "lift": 22.0, "biome": HOLLOWS },
		{ "x": 310.0, "z": 150.0, "r": 10.0, "h": 62.0, "lift": 21.0, "biome": HOLLOWS },
		{ "x": -155.0, "z": -325.0, "r": 9.0, "h": 60.0, "lift": 21.0, "biome": HOLLOWS },
		{ "x": 345.0, "z": -210.0, "r": 10.0, "h": 68.0, "lift": 22.0, "biome": HOLLOWS },
		{ "x": -125.0, "z": 295.0, "r": 9.5, "h": 62.0, "lift": 21.0, "biome": HOLLOWS },

		# Mycelial (12)
		{ "x": -485.0, "z": -320.0, "r": 10.5, "h": 76.0, "lift": 24.0, "biome": MYCELIAL },
		{ "x": -565.0, "z": -565.0, "r": 10.0, "h": 78.0, "lift": 25.0, "biome": MYCELIAL },
		{ "x": -330.0, "z": -615.0, "r": 10.5, "h": 74.0, "lift": 24.0, "biome": MYCELIAL },
		{ "x": -620.0, "z": -230.0, "r": 10.0, "h": 72.0, "lift": 23.0, "biome": MYCELIAL },
		{ "x": -785.0, "z": -340.0, "r": 11.0, "h": 84.0, "lift": 26.0, "biome": MYCELIAL },
		{ "x": -510.0, "z": -745.0, "r": 10.5, "h": 82.0, "lift": 25.0, "biome": MYCELIAL },
		{ "x": -225.0, "z": -645.0, "r": 10.0, "h": 74.0, "lift": 24.0, "biome": MYCELIAL },
		{ "x": -875.0, "z": -160.0, "r": 11.0, "h": 86.0, "lift": 26.0, "biome": MYCELIAL },
		{ "x": -650.0, "z": -710.0, "r": 10.5, "h": 84.0, "lift": 25.0, "biome": MYCELIAL },
		{ "x": -560.0, "z": 120.0, "r": 9.5, "h": 70.0, "lift": 23.0, "biome": MYCELIAL },
		{ "x": -50.0, "z": -640.0, "r": 10.0, "h": 74.0, "lift": 24.0, "biome": MYCELIAL },
		{ "x": -855.0, "z": -395.0, "r": 11.0, "h": 88.0, "lift": 26.0, "biome": MYCELIAL },

		# Gilded (12)
		{ "x": 420.0, "z": 245.0, "r": 10.0, "h": 78.0, "lift": 24.0, "biome": GILDED },
		{ "x": 585.0, "z": 295.0, "r": 10.5, "h": 84.0, "lift": 26.0, "biome": GILDED },
		{ "x": 365.0, "z": 585.0, "r": 10.5, "h": 82.0, "lift": 25.0, "biome": GILDED },
		{ "x": 665.0, "z": 430.0, "r": 11.0, "h": 88.0, "lift": 27.0, "biome": GILDED },
		{ "x": 745.0, "z": 365.0, "r": 10.5, "h": 86.0, "lift": 26.0, "biome": GILDED },
		{ "x": 420.0, "z": 725.0, "r": 10.5, "h": 80.0, "lift": 25.0, "biome": GILDED },
		{ "x": 680.0, "z": 665.0, "r": 11.0, "h": 92.0, "lift": 27.0, "biome": GILDED },
		{ "x": 850.0, "z": 290.0, "r": 11.0, "h": 90.0, "lift": 27.0, "biome": GILDED },
		{ "x": 685.0, "z": 75.0, "r": 10.5, "h": 84.0, "lift": 26.0, "biome": GILDED },
		{ "x": 195.0, "z": 565.0, "r": 10.0, "h": 76.0, "lift": 24.0, "biome": GILDED },
		{ "x": 785.0, "z": 635.0, "r": 11.0, "h": 94.0, "lift": 28.0, "biome": GILDED },
		{ "x": 120.0, "z": 860.0, "r": 10.5, "h": 82.0, "lift": 25.0, "biome": GILDED },
	]

	for spec in vent_specs:
		var target_biome: int = spec["biome"]
		var base_xz: Vector2 = Vector2(spec["x"], spec["z"])
		var jitter: Vector2 = Vector2(rng.randf_range(-16.0, 16.0), rng.randf_range(-16.0, 16.0))
		var safe_xz: Vector2 = _ensure_in_biome(base_xz + jitter, base_xz, target_biome, 1015.0)
		var y: float = sample_height(safe_xz.x, safe_xz.y)

		# Keep vents out of deeper caustic lake basins by nudging onto nearby shoreline if needed.
		if target_biome == MYCELIAL and y < WATER_LEVEL_MYCELIAL + 0.4:
			var nudged: Vector2 = _nudge_to_dry_bank(safe_xz, target_biome)
			safe_xz = nudged
			y = sample_height(safe_xz.x, safe_xz.y)

		# Avoid putting vents right inside a boss arena interior.
		for b in range(3):
			var bp: Vector3 = _boss_positions[b]
			var b_xz: Vector2 = Vector2(bp.x, bp.z)
			var d_vec: Vector2 = safe_xz - b_xz
			var min_d: float = BOSS_RADII[b] + 18.0
			if d_vec.length() < min_d:
				var out_dir: Vector2 = d_vec.normalized() if d_vec.length() > 0.01 else Vector2.RIGHT
				safe_xz = b_xz + out_dir * min_d
				y = sample_height(safe_xz.x, safe_xz.y)

		_updraft_vents.append({
			"pos": Vector3(safe_xz.x, y, safe_xz.y),
			"radius": float(spec["r"]),
			"height": float(spec["h"]),
			"lift": float(spec["lift"]),
			"biome": _biome_map.sample_biome(safe_xz.x, safe_xz.y),
		})


func _nudge_to_dry_bank(origin: Vector2, target_biome: int) -> Vector2:
	for radius in [22.0, 44.0, 66.0, 88.0]:
		for k in range(12):
			var ang: float = float(k) * (TAU / 12.0)
			var p: Vector2 = origin + Vector2(cos(ang), sin(ang)) * radius
			if p.length() > 1015.0:
				continue
			if _biome_map.sample_biome(p.x, p.y) == target_biome and sample_height(p.x, p.y) >= WATER_LEVEL_MYCELIAL + 0.6:
				return p
	return origin


func _build_exclusion_circles() -> void:
	_exclusion_circles.clear()

	# Spawn clearing.
	_exclusion_circles.append({
		"id": "spawn_standing_stones",
		"pos": Vector3(0.0, SPAWN_CLEARING_Y, 0.0),
		"radius": SPAWN_CLEARING_R + 6.0,
		"kind": "spawn",
	})

	# Boss arenas.
	var boss_ids: Array[String] = ["boss_aether_colossus", "boss_mycelia_sovereign", "boss_khafre"]
	for b in range(3):
		_exclusion_circles.append({
			"id": boss_ids[b],
			"pos": _boss_positions[b],
			"radius": BOSS_RADII[b] + 6.0,
			"kind": "boss_altar",
		})

	# POIs.
	for b in range(3):
		for entry in _poi_by_biome[b]:
			var d: Dictionary = entry
			_exclusion_circles.append({
				"id": String(d["id"]),
				"pos": d["pos"],
				"radius": float(d["radius"]),
				"kind": String(d["kind"]),
			})

	# Road stepping discs so foliage/rocks stay off dirt trails.
	for i in range(_road_count):
		var ax: float = _road_ax[i]
		var az: float = _road_az[i]
		var bx: float = _road_bx[i]
		var bz: float = _road_bz[i]
		var seg_len: float = sqrt((bx - ax) * (bx - ax) + (bz - az) * (bz - az))
		var steps: int = maxi(1, int(ceil(seg_len / 14.0)))
		var clear_r: float = _road_half_w[i] + _road_blend_w[i] + 1.0
		for s in range(steps):
			var t: float = (float(s) + 0.5) / float(steps)
			var rx: float = lerpf(ax, bx, t)
			var rz: float = lerpf(az, bz, t)
			_exclusion_circles.append({
				"id": "road_%d_%d" % [i, s],
				"pos": Vector3(rx, sample_height(rx, rz), rz),
				"radius": clear_r,
				"kind": "road",
			})

	# Updraft vents (small footprint so trees/boulders never block lift columns).
	for i in range(_updraft_vents.size()):
		var v: Dictionary = _updraft_vents[i]
		_exclusion_circles.append({
			"id": "updraft_%d" % i,
			"pos": v["pos"],
			"radius": float(v["radius"]) * 0.85,
			"kind": "updraft",
		})


static func _make_noise(
	seed_val: int,
	n_type: FastNoiseLite.NoiseType,
	f_type: FastNoiseLite.FractalType,
	freq: float,
	octaves: int,
	lac: float,
	gain: float
) -> FastNoiseLite:
	var n: FastNoiseLite = FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = n_type
	n.fractal_type = f_type
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_lacunarity = lac
	n.fractal_gain = gain
	return n


static func _smoothstep(edge0: float, edge1: float, val: float) -> float:
	if edge1 <= edge0:
		return 1.0 if val >= edge1 else 0.0
	var t: float = clampf((val - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Smooth quantized shelf shaping: sharpness in (0, 1], smaller = flatter terraces.
static func _soft_terrace(val: float, step_h: float, smoothness: float) -> float:
	var scaled: float = val / step_h
	var base: float = floor(scaled)
	var frac: float = scaled - base
	var half_w: float = clampf(smoothness * 0.5, 0.04, 0.49)
	var s: float = _smoothstep(0.5 - half_w, 0.5 + half_w, frac)
	return (base + s) * step_h


## Smooth soft-clamp that avoids abrupt plateau clipping near min_v and max_v.
static func _soft_clamp(val: float, min_v: float, max_v: float, knee: float) -> float:
	var k: float = maxf(knee, 0.01)
	var v: float = val
	if v < min_v + k:
		var t: float = clampf((v - (min_v - k)) / (2.0 * k), 0.0, 1.0)
		v = min_v + k * (t * t)
	if v > max_v - k:
		var t2: float = clampf(((max_v + k) - v) / (2.0 * k), 0.0, 1.0)
		v = max_v - k * (t2 * t2)
	return clampf(v, min_v, max_v)
