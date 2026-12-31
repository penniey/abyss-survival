class_name SubterraneanEnv
extends Node3D

## Manages the anime-fantasy daylight sky, single authoritative sun DirectionalLight3D,
## Volumetric Fog god-rays, ACES/AgX grade, and smooth 3-region biome blending:
##   - Region 0 (HOLLOWS):  Forest Dungeon Ruins (bright sunlit sky + warm god-rays)
##   - Region 1 (MYCELIAL): Mystic Spore Jungle  (luminous teal mist + soft canopy shafts)
##   - Region 2 (GILDED):   Frostbound Peaks     (crisp alpine sky + frosty blue daylight)
##
## Strictly keeps only ONE DirectionalLight3D ("WorldSunLight") owned by this controller.

const MOOD_BLEND_SPEED: float = 2.4
const DEFAULT_PRESET: String = "high"

const BASE_EXPOSURE: float = 1.05
const BASE_TONEMAP_WHITE: float = 6.0
const BASE_GLOW_THRESHOLD: float = 1.15
const BASE_VOL_LENGTH_HIGH: float = 145.0
const BASE_VOL_LENGTH_MED: float = 96.0
const BASE_VOL_DETAIL_HIGH: float = 2.0
const BASE_VOL_DETAIL_MED: float = 2.4

const SUN_ROTATION_DEG: Vector3 = Vector3(-38.0, -42.0, 0.0)
const SUN_SHADOW_MAX_DIST: float = 140.0
const SUN_VOL_FOG_ENERGY: float = 1.9

# Region 0: Forest Dungeon Ruins — bright sunlit sky, golden god-rays, crisp azure shadows.
const HOLLOWS_SKY_TOP: Color = Color("2c78cc")
const HOLLOWS_SKY_HORIZON: Color = Color("a8dcf4")
const HOLLOWS_GND_HORIZON: Color = Color("96c2be")
const HOLLOWS_GND_BOTTOM: Color = Color("426458")
const HOLLOWS_SUN_COLOR: Color = Color("fff4dc")
const HOLLOWS_SUN_ENERGY: float = 1.45
const HOLLOWS_FOG: Color = Color("b6e0f2")
const HOLLOWS_FOG_DENSITY: float = 0.00075
const HOLLOWS_VOL_ALBEDO: Color = Color("d4eef8")
const HOLLOWS_VOL_EMISSION: Color = Color(0.015, 0.032, 0.044, 1.0)
const HOLLOWS_VOL_DENSITY: float = 0.0052
const HOLLOWS_VOL_ANISOTROPY: float = 0.74
const HOLLOWS_AMBIENT: Color = Color(0.54, 0.74, 0.88, 1.0)
const HOLLOWS_AMBIENT_ENERGY: float = 0.62
const HOLLOWS_DEPTHS_FILL: Vector3 = Vector3(0.72, 0.84, 0.90)

# Region 1: Mystic Spore Jungle — humid luminous turquoise sky, lush misty canopy shafts.
const MYCELIAL_SKY_TOP: Color = Color("1a6072")
const MYCELIAL_SKY_HORIZON: Color = Color("6ad0c2")
const MYCELIAL_GND_HORIZON: Color = Color("3a8880")
const MYCELIAL_GND_BOTTOM: Color = Color("1a3e3c")
const MYCELIAL_SUN_COLOR: Color = Color("ccfaee")
const MYCELIAL_SUN_ENERGY: float = 1.05
const MYCELIAL_FOG: Color = Color("5ec8bc")
const MYCELIAL_FOG_DENSITY: float = 0.00105
const MYCELIAL_VOL_ALBEDO: Color = Color("6ee8da")
const MYCELIAL_VOL_EMISSION: Color = Color(0.018, 0.072, 0.066, 1.0)
const MYCELIAL_VOL_DENSITY: float = 0.0085
const MYCELIAL_VOL_ANISOTROPY: float = 0.72
const MYCELIAL_AMBIENT: Color = Color(0.36, 0.74, 0.70, 1.0)
const MYCELIAL_AMBIENT_ENERGY: float = 0.56
const MYCELIAL_DEPTHS_FILL: Vector3 = Vector3(0.48, 0.80, 0.76)

# Region 2: Frostbound Peaks — crisp alpine sky, snow bounce, frosty glacial blue haze.
const GILDED_SKY_TOP: Color = Color("3c78c2")
const GILDED_SKY_HORIZON: Color = Color("d4ebff")
const GILDED_GND_HORIZON: Color = Color("b2d0ee")
const GILDED_GND_BOTTOM: Color = Color("527094")
const GILDED_SUN_COLOR: Color = Color("eef6ff")
const GILDED_SUN_ENERGY: float = 1.50
const GILDED_FOG: Color = Color("cce6ff")
const GILDED_FOG_DENSITY: float = 0.00080
const GILDED_VOL_ALBEDO: Color = Color("d6ecff")
const GILDED_VOL_EMISSION: Color = Color(0.014, 0.028, 0.048, 1.0)
const GILDED_VOL_DENSITY: float = 0.0040
const GILDED_VOL_ANISOTROPY: float = 0.68
const GILDED_AMBIENT: Color = Color(0.60, 0.78, 0.96, 1.0)
const GILDED_AMBIENT_ENERGY: float = 0.68
const GILDED_DEPTHS_FILL: Vector3 = Vector3(0.72, 0.84, 0.98)

var _world_env: WorldEnvironment = null
var _env: Environment = null
var _sky_mat: ProceduralSkyMaterial = null
var _sun_light: DirectionalLight3D = null
var _quality_preset: String = DEFAULT_PRESET
var _sdfgi_requested: bool = false
var _vol_density_mult: float = 1.0
var _fog_density_mult: float = 1.0

var _cur_sky_top: Color = HOLLOWS_SKY_TOP
var _cur_sky_horizon: Color = HOLLOWS_SKY_HORIZON
var _cur_gnd_horizon: Color = HOLLOWS_GND_HORIZON
var _cur_gnd_bottom: Color = HOLLOWS_GND_BOTTOM
var _cur_sun_color: Color = HOLLOWS_SUN_COLOR
var _cur_sun_energy: float = HOLLOWS_SUN_ENERGY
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


## Builds the single WorldEnvironment, procedural anime Sky, and single WorldSunLight if missing.
func ensure_built() -> WorldEnvironment:
	if _world_env != null and is_instance_valid(_world_env) and _env != null:
		return _world_env

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = HOLLOWS_SKY_TOP
	sky_mat.sky_horizon_color = HOLLOWS_SKY_HORIZON
	sky_mat.sky_curve = 0.14
	sky_mat.sky_energy_multiplier = 1.08
	sky_mat.ground_horizon_color = HOLLOWS_GND_HORIZON
	sky_mat.ground_bottom_color = HOLLOWS_GND_BOTTOM
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.12

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = HOLLOWS_AMBIENT
	env.ambient_light_energy = HOLLOWS_AMBIENT_ENERGY
	env.ambient_light_sky_contribution = 0.25

	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = BASE_EXPOSURE
	env.tonemap_white = BASE_TONEMAP_WHITE

	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = BASE_GLOW_THRESHOLD
	env.glow_hdr_scale = 1.5
	env.glow_intensity = 0.42
	env.glow_bloom = 0.08

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = HOLLOWS_FOG
	env.fog_light_energy = 0.85
	env.fog_density = HOLLOWS_FOG_DENSITY
	env.fog_sky_affect = 0.65
	env.fog_aerial_perspective = 0.0

	env.volumetric_fog_enabled = true
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_density = HOLLOWS_VOL_DENSITY
	env.volumetric_fog_albedo = HOLLOWS_VOL_ALBEDO
	env.volumetric_fog_emission = HOLLOWS_VOL_EMISSION
	env.volumetric_fog_anisotropy = HOLLOWS_VOL_ANISOTROPY
	env.volumetric_fog_length = BASE_VOL_LENGTH_HIGH
	env.volumetric_fog_detail_spread = BASE_VOL_DETAIL_HIGH
	env.volumetric_fog_ambient_inject = 0.35
	env.volumetric_fog_gi_inject = 0.45
	env.volumetric_fog_sky_affect = 0.80

	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.25
	env.ssao_power = 1.35
	env.sdfgi_enabled = false

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.08

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "WorldSunLight"
	sun.rotation_degrees = SUN_ROTATION_DEG
	sun.light_color = HOLLOWS_SUN_COLOR
	sun.light_energy = HOLLOWS_SUN_ENERGY
	sun.light_volumetric_fog_energy = SUN_VOL_FOG_ENERGY
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = SUN_SHADOW_MAX_DIST
	sun.directional_shadow_blend_splits = true
	sun.shadow_opacity = 0.72
	add_child(sun)

	_sky_mat = sky_mat
	_sun_light = sun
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
			_env.glow_intensity = 0.36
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
			_env.glow_intensity = 0.42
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


## Smoothly blends sky, sun key, volumetric fog, ambient floor, and global shader uniforms.
func update_biome_mood(biome_weights: Vector3, player_pos: Vector3, delta: float) -> void:
	if _env == null:
		ensure_built()

	var w := Vector3(maxf(biome_weights.x, 0.0), maxf(biome_weights.y, 0.0), maxf(biome_weights.z, 0.0))
	var sum_w: float = w.x + w.y + w.z
	if sum_w <= 0.0001:
		w = Vector3(1.0, 0.0, 0.0)
	else:
		w /= sum_w

	var t_sky_top: Color = _blend_color3(HOLLOWS_SKY_TOP, MYCELIAL_SKY_TOP, GILDED_SKY_TOP, w)
	var t_sky_hor: Color = _blend_color3(HOLLOWS_SKY_HORIZON, MYCELIAL_SKY_HORIZON, GILDED_SKY_HORIZON, w)
	var t_gnd_hor: Color = _blend_color3(HOLLOWS_GND_HORIZON, MYCELIAL_GND_HORIZON, GILDED_GND_HORIZON, w)
	var t_gnd_bot: Color = _blend_color3(HOLLOWS_GND_BOTTOM, MYCELIAL_GND_BOTTOM, GILDED_GND_BOTTOM, w)
	var t_sun_col: Color = _blend_color3(HOLLOWS_SUN_COLOR, MYCELIAL_SUN_COLOR, GILDED_SUN_COLOR, w)
	var t_sun_energy: float = HOLLOWS_SUN_ENERGY * w.x + MYCELIAL_SUN_ENERGY * w.y + GILDED_SUN_ENERGY * w.z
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
		_cur_sky_top = _cur_sky_top.lerp(t_sky_top, k)
		_cur_sky_horizon = _cur_sky_horizon.lerp(t_sky_hor, k)
		_cur_gnd_horizon = _cur_gnd_horizon.lerp(t_gnd_hor, k)
		_cur_gnd_bottom = _cur_gnd_bottom.lerp(t_gnd_bot, k)
		_cur_sun_color = _cur_sun_color.lerp(t_sun_col, k)
		_cur_sun_energy = lerpf(_cur_sun_energy, t_sun_energy, k)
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


## Adds an organic ellipsoidal FogVolume bank for valley mist pools or boss altar haze.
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


## Returns the active world sun key light energy.
func get_sun_energy() -> float:
	ensure_built()
	if _sun_light != null and is_instance_valid(_sun_light):
		return _sun_light.light_energy
	return _cur_sun_energy


## Returns the single authoritative world DirectionalLight3D owned by SubterraneanEnv.
func get_sun_light() -> DirectionalLight3D:
	ensure_built()
	return _sun_light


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
	if _sky_mat != null:
		_sky_mat.sky_top_color = _cur_sky_top
		_sky_mat.sky_horizon_color = _cur_sky_horizon
		_sky_mat.ground_horizon_color = _cur_gnd_horizon
		_sky_mat.ground_bottom_color = _cur_gnd_bottom
	if _sun_light != null and is_instance_valid(_sun_light):
		_sun_light.light_color = _cur_sun_color
		_sun_light.light_energy = _cur_sun_energy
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
