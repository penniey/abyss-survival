class_name BiomeMap
extends RefCounted

## Deterministic 2400 m x 2400 m biome layout for Abyssal Vale.
## Pure math (no scene-tree or autoload dependencies), safe to call from worker threads
## once constructed.

const WORLD_SIZE_M: float = 2400.0
const WORLD_HALF_M: float = 1200.0

const HOLLOWS: int = 0
const MYCELIAL: int = 1
const GILDED: int = 2

const _BIOME_NAMES: Array[String] = [
	"The Sunken Hollows",
	"The Mycelial Depths",
	"The Gilded Sunless Wastes",
]

const _BIOME_TINTS: Array[Color] = [
	Color(0.28, 0.56, 0.44, 1.0),
	Color(0.22, 0.74, 0.78, 1.0),
	Color(0.78, 0.60, 0.30, 1.0),
]

# Radial Hollows transition band around ~520 m (warped organically by low-freq FBM noise).
const _HOLLOWS_FAST_OUT_R: float = 340.0
const _HOLLOWS_BLEND_START: float = 455.0
const _HOLLOWS_BLEND_END: float = 585.0
const _RADIAL_WARP_M: float = 95.0

# Domain warp amplitude for the organic boundary between Mycelial (N/NW/W) and Gilded (S/SE/E).
const _DOMAIN_WARP_M: float = 105.0
const _SPLIT_NOISE_M: float = 190.0
const _SPLIT_BLEND_HALF_M: float = 135.0
# Slight shift toward z < 120 || x < -260 favoring Mycelial vs z > 120 || x > 260 favoring Gilded.
const _SPLIT_Z_BIAS: float = 45.0

var _seed: int = 42069
var _warp_x_noise: FastNoiseLite
var _warp_z_noise: FastNoiseLite
var _radial_noise: FastNoiseLite
var _split_noise: FastNoiseLite


func _init(seed_value: int = 42069) -> void:
	_seed = seed_value

	_warp_x_noise = _make_fbm(seed_value + 101, 0.00145, 3, 2.0, 0.5)
	_warp_z_noise = _make_fbm(seed_value + 211, 0.00145, 3, 2.0, 0.5)
	_radial_noise = _make_fbm(seed_value + 307, 0.00190, 3, 2.05, 0.5)
	_split_noise = _make_fbm(seed_value + 409, 0.00125, 3, 2.0, 0.48)


func get_seed() -> int:
	return _seed


## Returns normalized biome blend weights: x = HOLLOWS, y = MYCELIAL, z = GILDED.
## Components are always finite, non-negative, and sum to 1.0.
func sample_biome_weights(x: float, z: float) -> Vector3:
	if not is_finite(x) or not is_finite(z):
		return Vector3(1.0, 0.0, 0.0)

	var r: float = sqrt(x * x + z * z)
	# Guaranteed pure central Hollows valley around spawn and Boss 1.
	if r < _HOLLOWS_FAST_OUT_R:
		return Vector3(1.0, 0.0, 0.0)

	var radial_warp: float = _radial_noise.get_noise_2d(x, z) * _RADIAL_WARP_M
	var r_eff: float = r + radial_warp
	if r_eff <= _HOLLOWS_BLEND_START:
		return Vector3(1.0, 0.0, 0.0)

	var w_outer: float = _smoothstep(_HOLLOWS_BLEND_START, _HOLLOWS_BLEND_END, r_eff)
	var w_h: float = 1.0 - w_outer

	var wx: float = x + _warp_x_noise.get_noise_2d(x, z) * _DOMAIN_WARP_M
	var wz: float = z + _warp_z_noise.get_noise_2d(x, z) * _DOMAIN_WARP_M
	var split_offset: float = _split_noise.get_noise_2d(wx, wz) * _SPLIT_NOISE_M
	# Negative -> Mycelial (N/NW/W), Positive -> Gilded (S/SE/E).
	var split_d: float = (wx * 0.72 + (wz - _SPLIT_Z_BIAS) * 0.694) + split_offset
	var t_gilded: float = _smoothstep(-_SPLIT_BLEND_HALF_M, _SPLIT_BLEND_HALF_M, split_d)

	var w_m: float = w_outer * (1.0 - t_gilded)
	var w_g: float = w_outer * t_gilded

	var sum_w: float = w_h + w_m + w_g
	if sum_w <= 0.00001:
		return Vector3(1.0, 0.0, 0.0)
	var inv: float = 1.0 / sum_w
	return Vector3(w_h * inv, w_m * inv, w_g * inv)


## Returns dominant biome id: HOLLOWS (0), MYCELIAL (1), or GILDED (2).
func sample_biome(x: float, z: float) -> int:
	var w: Vector3 = sample_biome_weights(x, z)
	if w.x >= w.y and w.x >= w.z:
		return HOLLOWS
	if w.y >= w.z:
		return MYCELIAL
	return GILDED


static func get_biome_name(id: int) -> String:
	if id >= 0 and id < _BIOME_NAMES.size():
		return _BIOME_NAMES[id]
	return _BIOME_NAMES[HOLLOWS]


static func get_biome_tint(id: int) -> Color:
	if id >= 0 and id < _BIOME_TINTS.size():
		return _BIOME_TINTS[id]
	return _BIOME_TINTS[HOLLOWS]


static func _make_fbm(seed_val: int, freq: float, octaves: int, lac: float, gain: float) -> FastNoiseLite:
	var n: FastNoiseLite = FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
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
