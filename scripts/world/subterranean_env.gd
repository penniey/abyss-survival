class_name SubterraneanEnv
extends Node3D

## Single authoritative WorldEnvironment controller for Abyssal Vale.
##
## Strictly sunless: zero DirectionalLight3D nodes are created and
## get_sun_energy() always returns 0.0. All illumination comes from in-world
## light sources shining through Forward+ volumetric fog and biome FogVolumes.

const MOOD_BLEND_SPEED: float = 2.4
const DEFAULT_PRESET: String = "high"

const BASE_EXPOSURE: float = 0.90
const BASE_TONEMAP_WHITE: float = 6.0
const BASE_GLOW_THRESHOLD: float = 1.20
const BASE_VOL_LENGTH_HIGH: float = 110.0
const BASE_VOL_LENGTH_MED: float = 72.0
const BASE_VOL_DETAIL_HIGH: float = 2.2
const BASE_VOL_DETAIL_MED: float = 2.6

# Biome 0: Sunken Hollows — cool moonless indigo-teal mist (#1b2f3f).
const HOLLOWS_BG: Color = Color(0.015, 0.024, 0.042, 1.0)
const HOLLOWS_FOG: Color = Color(0x1b / 255.0, 0x2f / 255.0, 0x3f / 255.0, 1.0) # #1b2f3f
const HOLLOWS_FOG_DENSITY: float = 0.0014
const HOLLOWS_VOL_ALBEDO: Color = Color(0.26, 0.42, 0.54, 1.0)
const HOLLOWS_VOL_EMISSION: Color = Color(0.008, 0.020, 0.032, 1.0)
const HOLLOWS_VOL_DENSITY: float = 0.0110
const HOLLOWS_VOL_ANISOTROPY: float = 0.46
const HOLLOWS_AMBIENT: Color = Color(0.16, 0.25, 0.36, 1.0)
const HOLLOWS_AMBIENT_ENERGY: float = 0.12
const HOLLOWS_DEPTHS_FILL: Vector3 = Vector3(0.13, 0.20, 0.26)

# Biome 1: Mycelial Depths — humid bioluminescent jade-emerald & plum haze (#143330).
const MYCELIAL_BG: Color = Color(0.014, 0.026, 0.036, 1.0)
const MYCELIAL_FOG: Color = Color(0x14 / 255.0, 0x33 / 255.0, 0x30 / 255.0, 1.0) # #143330
const MYCELIAL_FOG_DENSITY: float = 0.0016
const MYCELIAL_VOL_ALBEDO: Color = Color(0.20, 0.50, 0.44, 1.0)
const MYCELIAL_VOL_EMISSION: Color = Color(0.008, 0.028, 0.024, 1.0)
const MYCELIAL_VOL_DENSITY: float = 0.0132
const MYCELIAL_VOL_ANISOTROPY: float = 0.52
const MYCELIAL_AMBIENT: Color = Color(0.18, 0.28, 0.30, 1.0)
const MYCELIAL_AMBIENT_ENERGY: float = 0.13
const MYCELIAL_DEPTHS_FILL: Vector3 = Vector3(0.11, 0.22, 0.19)

# Biome 2: Gilded Sunless Wastes — warm smoky amber-violet crypt dusk (#302320).
const GILDED_BG: Color = Color(0.022, 0.018, 0.028, 1.0)
const GILDED_FOG: Color = Color(0x30 / 255.0, 0x23 / 255.0, 0x20 / 255.0, 1.0) # #302320
const GILDED_FOG_DENSITY: float = 0.0013
const GILDED_VOL_ALBEDO: Color = Color(0.50, 0.38, 0.32, 1.0)
const GILDED_VOL_EMISSION: Color = Color(0.022, 0.013, 0.016, 1.0)
const GILDED_VOL_DENSITY: float = 0.0100
const GILDED_VOL_ANISOTROPY: float = 0.44
const GILDED_AMBIENT: Color = Color(0.28, 0.21, 0.24, 1.0)
const GILDED_AMBIENT_ENERGY: float = 0.115
const GILDED_DEPTHS_FILL: Vector3 = Vector3(0.22, 0.17, 0.16)

var _world_env: WorldEnvironment = null
var _env: Environment = null
var _quality_preset: String = DEFAULT_PRESET
var _sdfgi_requested: bool = false
var _vol_density_mult: float = 1.0
var _fog_density_mult: float = 1.0

var _cur_bg: Color = HOLLOWS_BG
var _cur_fog: Color = HOLLOWS_FOG
var _cur_fog_density: float = HOLLOWS_FOG_DENSITY
var _cur_vol_albedo: Color = HOLLOWS_VOL_ALBEDO
var _cur_vol_emission: Color = HOLLOWS_VOL_EMISSION
var _cur_vol_density: float = HOLLOWS_VOL_DENSITY
var _cur_vol_anisotropy: float = HOLLOWS_VOL_ANISOTROPY
var _cur_ambient: Color = HOLLOWS_AMBIENT
var _cur_ambient_energy: float = HOLLOWS_AMBIENT_ENERGY
var _cur_depths_fill: Vector3 = HOLLOWS_DEPTHS_FILL
var _cur_hero_pos: Vector3 = Vector3(0.0, -1000.0, 0.0)


func _ready() -> void:
	name = "SubterraneanEnv"
	ensure_built()


## Builds the single WorldEnvironment if it has not been created yet.
func ensure_built() -> WorldEnvironment:
	if _world_env != null and is_instance_valid(_world_env) and _env != null:
		return _world_env

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = HOLLOWS_BG

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = HOLLOWS_AMBIENT
	env.ambient_light_energy = HOLLOWS_AMBIENT_ENERGY
	env.ambient_light_sky_contribution = 0.0

	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = BASE_EXPOSURE
	env.tonemap_white = BASE_TONEMAP_WHITE

	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = BASE_GLOW_THRESHOLD
	env.glow_hdr_scale = 1.5
	env.glow_intensity = 0.38
	env.glow_bloom = 0.05

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = HOLLOWS_FOG
	env.fog_light_energy = 0.55
	env.fog_density = HOLLOWS_FOG_DENSITY
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.0

	env.volumetric_fog_enabled = true
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_density = HOLLOWS_VOL_DENSITY
	env.volumetric_fog_albedo = HOLLOWS_VOL_ALBEDO
	env.volumetric_fog_emission = HOLLOWS_VOL_EMISSION
	env.volumetric_fog_anisotropy = HOLLOWS_VOL_ANISOTROPY
	env.volumetric_fog_length = BASE_VOL_LENGTH_HIGH
	env.volumetric_fog_detail_spread = BASE_VOL_DETAIL_HIGH
	env.volumetric_fog_ambient_inject = 0.08
	env.volumetric_fog_gi_inject = 0.30
	env.volumetric_fog_sky_affect = 0.0

	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.35
	env.ssao_power = 1.4
	env.sdfgi_enabled = false

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.06

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	_env = env
	_world_env = we
	set_graphics_preset(_quality_preset, _sdfgi_requested)
	_apply_mood_to_env()
	return _world_env


## Configures graphics scaling for "low", "medium", or "high" presets.
func set_graphics_preset(quality: String, enable_sdfgi: bool = false) -> void:
	var q: String = quality.strip_edges().to_lower()
	if q != "low" and q != "medium" and q != "high":
		q = DEFAULT_PRESET
	_quality_preset = q
	_sdfgi_requested = enable_sdfgi

	if _env == null:
		ensure_built()
		return

	match q:
		"low":
			_env.volumetric_fog_enabled = false
			_env.volumetric_fog_temporal_reprojection_enabled = false
			_env.volumetric_fog_length = 40.0
			_env.volumetric_fog_detail_spread = 3.0
			_env.ssao_enabled = false
			_env.sdfgi_enabled = false
			_env.glow_enabled = true
			_env.glow_intensity = 0.28
			_vol_density_mult = 0.0
			_fog_density_mult = 1.25
		"medium":
			_env.volumetric_fog_enabled = true
			_env.volumetric_fog_temporal_reprojection_enabled = true
			_env.volumetric_fog_length = BASE_VOL_LENGTH_MED
			_env.volumetric_fog_detail_spread = BASE_VOL_DETAIL_MED
			_env.ssao_enabled = true
			_env.sdfgi_enabled = false
			_env.glow_enabled = true
			_env.glow_intensity = 0.34
			_vol_density_mult = 0.90
			_fog_density_mult = 1.0
		"high":
			_env.volumetric_fog_enabled = true
			_env.volumetric_fog_temporal_reprojection_enabled = true
			_env.volumetric_fog_length = BASE_VOL_LENGTH_HIGH
			_env.volumetric_fog_detail_spread = BASE_VOL_DETAIL_HIGH
			_env.ssao_enabled = true
			_env.sdfgi_enabled = enable_sdfgi
			_env.glow_enabled = true
			_env.glow_intensity = 0.38
			_vol_density_mult = 1.0
			_fog_density_mult = 1.0

	_apply_mood_to_env()


## Optional toggle for SDFGI on high-end GPUs.
func set_sdfgi_enabled(enabled: bool) -> void:
	_sdfgi_requested = enabled
	if _env == null:
		ensure_built()
		return
	_env.sdfgi_enabled = enabled and _quality_preset == "high"


## Smoothly blends environment haze, volumetric fog, ambient floor, and global shader uniforms.
func update_biome_mood(biome_weights: Vector3, player_pos: Vector3, delta: float) -> void:
	if _env == null:
		ensure_built()

	var w := Vector3(maxf(biome_weights.x, 0.0), maxf(biome_weights.y, 0.0), maxf(biome_weights.z, 0.0))
	var sum_w: float = w.x + w.y + w.z
	if sum_w <= 0.0001:
		w = Vector3(1.0, 0.0, 0.0)
	else:
		w /= sum_w

	var t_bg: Color = _blend_color3(HOLLOWS_BG, MYCELIAL_BG, GILDED_BG, w)
	var t_fog: Color = _blend_color3(HOLLOWS_FOG, MYCELIAL_FOG, GILDED_FOG, w)
	var t_fog_density: float = HOLLOWS_FOG_DENSITY * w.x + MYCELIAL_FOG_DENSITY * w.y + GILDED_FOG_DENSITY * w.z
	var t_vol_albedo: Color = _blend_color3(HOLLOWS_VOL_ALBEDO, MYCELIAL_VOL_ALBEDO, GILDED_VOL_ALBEDO, w)
	var t_vol_emission: Color = _blend_color3(HOLLOWS_VOL_EMISSION, MYCELIAL_VOL_EMISSION, GILDED_VOL_EMISSION, w)
	var t_vol_density: float = HOLLOWS_VOL_DENSITY * w.x + MYCELIAL_VOL_DENSITY * w.y + GILDED_VOL_DENSITY * w.z
	var t_vol_aniso: float = HOLLOWS_VOL_ANISOTROPY * w.x + MYCELIAL_VOL_ANISOTROPY * w.y + GILDED_VOL_ANISOTROPY * w.z
	var t_ambient: Color = _blend_color3(HOLLOWS_AMBIENT, MYCELIAL_AMBIENT, GILDED_AMBIENT, w)
	var t_ambient_energy: float = HOLLOWS_AMBIENT_ENERGY * w.x + MYCELIAL_AMBIENT_ENERGY * w.y + GILDED_AMBIENT_ENERGY * w.z
	var t_depths_fill: Vector3 = HOLLOWS_DEPTHS_FILL * w.x + MYCELIAL_DEPTHS_FILL * w.y + GILDED_DEPTHS_FILL * w.z

	if delta > 0.0:
		var k: float = clampf(1.0 - exp(-delta * MOOD_BLEND_SPEED), 0.0, 1.0)
		_cur_bg = _cur_bg.lerp(t_bg, k)
		_cur_fog = _cur_fog.lerp(t_fog, k)
		_cur_fog_density = lerpf(_cur_fog_density, t_fog_density, k)
		_cur_vol_albedo = _cur_vol_albedo.lerp(t_vol_albedo, k)
		_cur_vol_emission = _cur_vol_emission.lerp(t_vol_emission, k)
		_cur_vol_density = lerpf(_cur_vol_density, t_vol_density, k)
		_cur_vol_anisotropy = lerpf(_cur_vol_anisotropy, t_vol_aniso, k)
		_cur_ambient = _cur_ambient.lerp(t_ambient, k)
		_cur_ambient_energy = lerpf(_cur_ambient_energy, t_ambient_energy, k)
		_cur_depths_fill = _cur_depths_fill.lerp(t_depths_fill, k)

	_cur_hero_pos = player_pos
	_apply_mood_to_env()


## Immediately applies the target biome mood without smoothing (useful on teleport/spawn).
func snap_biome_mood(biome_weights: Vector3, player_pos: Vector3) -> void:
	update_biome_mood(biome_weights, player_pos, 100.0)


## Adds an organic ellipsoidal FogVolume bank for canyon mist pools or boss altar haze.
func add_fog_volume(
	parent: Node3D,
	pos: Vector3,
	size: Vector3,
	density: float,
	albedo: Color,
	emission: Color = Color.BLACK
) -> FogVolume:
	var fv := FogVolume.new()
	fv.position = pos
	fv.size = size
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID

	var mat := FogMaterial.new()
	mat.density = density
	mat.albedo = albedo
	mat.emission = emission
	mat.edge_fade = 0.45
	mat.height_falloff = 0.35
	fv.material = mat

	var target_parent: Node3D = parent if parent != null else self
	target_parent.add_child(fv)
	return fv


## Strictly sunless invariant checked by automated tests.
func get_sun_energy() -> float:
	return 0.0


func get_world_environment() -> WorldEnvironment:
	return ensure_built()


func get_environment() -> Environment:
	ensure_built()
	return _env


func get_graphics_preset() -> String:
	return _quality_preset


func get_current_depths_fill() -> Vector3:
	return _cur_depths_fill


func _apply_mood_to_env() -> void:
	if _env == null:
		return
	_env.background_color = _cur_bg
	_env.fog_light_color = _cur_fog
	_env.fog_density = _cur_fog_density * _fog_density_mult
	_env.volumetric_fog_albedo = _cur_vol_albedo
	_env.volumetric_fog_emission = _cur_vol_emission
	_env.volumetric_fog_density = _cur_vol_density * _vol_density_mult
	_env.volumetric_fog_anisotropy = _cur_vol_anisotropy
	_env.ambient_light_color = _cur_ambient
	_env.ambient_light_energy = _cur_ambient_energy

	RenderingServer.global_shader_parameter_set("depths_fill", _cur_depths_fill)
	RenderingServer.global_shader_parameter_set("depths_hero", _cur_hero_pos)


static func _blend_color3(c0: Color, c1: Color, c2: Color, w: Vector3) -> Color:
	return Color(
		c0.r * w.x + c1.r * w.y + c2.r * w.z,
		c0.g * w.x + c1.g * w.y + c2.g * w.z,
		c0.b * w.x + c1.b * w.y + c2.b * w.z,
		1.0
	)
