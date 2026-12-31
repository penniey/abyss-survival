class_name BiomeMaterials
extends RefCounted

## Biome material builders for Abyssal Vale's three sunless subterranean biomes:
##   0 = HOLLOWS  (Sunless Hollows: cool mossy ridges, grass & dirt trails)
##   1 = MYCELIAL (Mycelial Depths: fungal loam, moss, caustic emerald pools)
##   2 = GILDED   (Gilded Sunless Wastes: sandstone, dressed slabs, calm dusk amber)
##
## All paths reference verified textures in res://assets/textures/{arena,floor1,stratum_e,stratum_d}/.

const TEX_ARENA: String = "res://assets/textures/arena/"
const TEX_FLOOR1: String = "res://assets/textures/floor1/"
const TEX_E: String = "res://assets/textures/stratum_e/"
const TEX_D: String = "res://assets/textures/stratum_d/"

const SHARED_NOISE_PATH: String = TEX_FLOOR1 + "f1_shared_noise.png"
const FOLIAGE_ATLAS_PATH: String = TEX_ARENA + "foliage/foliage_atlas.png"

const SHADER_TERRAIN: String = "res://shaders/arena_terrain.gdshader"
const SHADER_GRASS: String = "res://shaders/arena_grass.gdshader"
const SHADER_FOLIAGE_LEAF: String = "res://shaders/arena_foliage_leaf.gdshader"
const SHADER_FOLIAGE_PLANT: String = "res://shaders/arena_foliage_plant.gdshader"
const SHADER_FUNGUS: String = "res://shaders/e_fungus.gdshader"
const SHADER_WATER: String = "res://shaders/e_water.gdshader"
const SHADER_CRYSTAL: String = "res://shaders/f1_crystal_cartoon.gdshader"

## Abyss Venture fungal species ramps (from foot over stem and gill rim to cap crown).
const FUNGUS_SPECIES: Dictionary = {
	"dusk": {
		"foot": Color("5c4e3a"),
		"stem": Color("ab9170"),
		"rim": Color("b58a72"),
		"cap": Color("8c545c"),
		"spot": Color("cdaea2"),
		"glow": Color("ffcaa0"),
		"shine": 0.16,
	},
	"amber": {
		"foot": Color("5c4a32"),
		"stem": Color("b0905f"),
		"rim": Color("bf7f4c"),
		"cap": Color("a45a36"),
		"spot": Color("e6c088"),
		"glow": Color("ffad55"),
		"shine": 0.28,
	},
	"rose": {
		"foot": Color("5c4840"),
		"stem": Color("b0907e"),
		"rim": Color("cc7f78"),
		"cap": Color("ab4f56"),
		"spot": Color("ecbcb0"),
		"glow": Color(1.0, 0.44, 0.66),
		"shine": 0.44,
	},
	"jade": {
		"foot": Color("4f4a36"),
		"stem": Color("918663"),
		"rim": Color("a39c88"),
		"cap": Color("8a5c6a"),
		"spot": Color("d2b3b4"),
		"glow": Color(0.36, 1.0, 0.70),
		"shine": 0.62,
	},
}

static var _noise_tex: Texture2D = null
static var _default_mask_tex: Texture2D = null
static var _transparent_tex: Texture2D = null
static var _tex_cache: Dictionary = {}
static var _shader_cache: Dictionary = {}
static var _luma_cache: Dictionary = {}


static func clear_caches() -> void:
	_noise_tex = null
	_default_mask_tex = null
	_transparent_tex = null
	_tex_cache.clear()
	_shader_cache.clear()
	_luma_cache.clear()


static func make_noise_texture() -> Texture2D:
	if _noise_tex != null:
		return _noise_tex
	var loaded: Texture2D = _load_tex(SHARED_NOISE_PATH)
	if loaded != null:
		_noise_tex = loaded
		return _noise_tex
	# Deterministic seamless fallback if f1_shared_noise.png is unavailable.
	var sz: int = 128
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var noises: Array[FastNoiseLite] = []
	for ch: int in range(4):
		var fnl := FastNoiseLite.new()
		fnl.seed = 1337 + ch * 977
		fnl.frequency = 0.045 * (1.0 + float(ch) * 0.45)
		fnl.noise_type = FastNoiseLite.TYPE_CELLULAR if ch == 2 else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noises.append(fnl)
	for y: int in range(sz):
		for x: int in range(sz):
			var r: float = clampf(noises[0].get_noise_2d(float(x), float(y)) * 0.5 + 0.5, 0.0, 1.0)
			var g: float = clampf(noises[1].get_noise_2d(float(x), float(y)) * 0.5 + 0.5, 0.0, 1.0)
			var b: float = clampf(noises[2].get_noise_2d(float(x), float(y)) * 0.5 + 0.5, 0.0, 1.0)
			var a: float = clampf(noises[3].get_noise_2d(float(x), float(y)) * 0.5 + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b, a))
	img.generate_mipmaps()
	_noise_tex = ImageTexture.create_from_image(img)
	return _noise_tex


static func make_terrain_material(biome_id: int) -> ShaderMaterial:
	var b: int = clampi(biome_id, Contracts.BiomeId.HOLLOWS, Contracts.BiomeId.GILDED)
	var mat := ShaderMaterial.new()
	mat.shader = _get_shader(SHADER_TERRAIN)
	mat.next_pass = null

	var cfg: Dictionary = {}
	match b:
		Contracts.BiomeId.MYCELIAL:
			cfg = {
				"base": TEX_ARENA + "ground_mossfloor_albedo.png",
				"base_n": TEX_ARENA + "ground_mossfloor_normal.png",
				"base_tint": Color(0.72, 0.98, 0.88),
				"a": TEX_E + "e_loam_albedo.png",
				"a_n": TEX_E + "e_loam_normal.png",
				"a_tint": Color(0.76, 0.90, 0.84),
				"b": TEX_FLOOR1 + "nb3_moss_albedo.png",
				"b_n": TEX_FLOOR1 + "nb3_moss_normal.png",
				"b_tint": Color(0.58, 0.98, 0.88),
				"cliff": TEX_ARENA + "rock_cliff_albedo.png",
				"cliff_n": TEX_ARENA + "rock_cliff_normal.png",
				"cliff_tint": Color(0.62, 0.88, 0.84),
				"sizes": Vector4(5.8, 5.2, 4.8, 7.2),
				"organic": Vector3(1.0, 1.0, 1.0),
				"border": 0.24,
				"saturation": 0.94,
				"relief": 0.82,
				"hemi_gain": 0.50,
				"hemi_sky": Color(0.32, 0.86, 0.82),
				"shade_tint": Color(0.50, 0.84, 0.92),
				"light_gain": 1.24,
			}
		Contracts.BiomeId.GILDED:
			# Frostbound Peaks: crisp painted storybook snow + frost-dusted slate trails + glacial blue-slate cliffs.
			cfg = {
				"base": TEX_D + "d_sand_albedo.png",
				"base_n": TEX_D + "d_sand_normal.png",
				"base_tint": Color(1.06, 1.12, 1.22),
				"a": TEX_ARENA + "ground_dirtpath_albedo.png",
				"a_n": TEX_ARENA + "ground_dirtpath_normal.png",
				"a_tint": Color(0.74, 0.84, 0.96),
				"b": TEX_D + "d_dressed_albedo.png",
				"b_n": TEX_D + "d_dressed_normal.png",
				"b_tint": Color(0.84, 0.93, 1.06),
				"cliff": TEX_ARENA + "rock_cliff_albedo.png",
				"cliff_n": TEX_ARENA + "rock_cliff_normal.png",
				"cliff_tint": Color(0.70, 0.84, 1.00),
				"sizes": Vector4(6.2, 5.2, 4.8, 7.5),
				"organic": Vector3(1.0, 1.0, 0.0),
				"border": 0.22,
				"saturation": 0.16,
				"relief": 0.42,
				"hemi_gain": 0.52,
				"hemi_sky": Color(0.68, 0.86, 1.0),
				"shade_tint": Color(0.52, 0.72, 1.0),
				"light_gain": 1.22,
			}
		_:
			# Forest Dungeon Ruins: vibrant sunlit Ghibli emerald grass + warm earthy trails + mossy limestone cliffs.
			cfg = {
				"base": TEX_ARENA + "ground_grass_albedo.png",
				"base_n": TEX_ARENA + "ground_grass_normal.png",
				"base_tint": Color(0.94, 1.05, 0.84),
				"a": TEX_ARENA + "ground_dirtpath_albedo.png",
				"a_n": TEX_ARENA + "ground_dirtpath_normal.png",
				"a_tint": Color(0.96, 0.90, 0.78),
				"b": TEX_ARENA + "ground_mossfloor_albedo.png",
				"b_n": TEX_ARENA + "ground_mossfloor_normal.png",
				"b_tint": Color(0.88, 1.02, 0.84),
				"cliff": TEX_ARENA + "rock_cliff_albedo.png",
				"cliff_n": TEX_ARENA + "rock_cliff_normal.png",
				"cliff_tint": Color(0.90, 0.93, 0.88),
				"sizes": Vector4(6.2, 4.8, 5.4, 7.5),
				"organic": Vector3(1.0, 1.0, 1.0),
				"border": 0.24,
				"saturation": 1.02,
				"relief": 0.78,
				"hemi_gain": 0.48,
				"hemi_sky": Color(0.56, 0.80, 0.96),
				"shade_tint": Color(0.54, 0.76, 0.98),
				"light_gain": 1.24,
			}

	var base_tex: Texture2D = _load_tex(String(cfg["base"]))
	var a_tex: Texture2D = _load_tex(String(cfg["a"]))
	var b_tex: Texture2D = _load_tex(String(cfg["b"]))
	var cliff_tex: Texture2D = _load_tex(String(cfg["cliff"]))

	mat.set_shader_parameter("base_tex", base_tex)
	mat.set_shader_parameter("base_n", _load_tex(String(cfg["base_n"])))
	mat.set_shader_parameter("a_tex", a_tex)
	mat.set_shader_parameter("a_n", _load_tex(String(cfg["a_n"])))
	mat.set_shader_parameter("b_tex", b_tex)
	mat.set_shader_parameter("b_n", _load_tex(String(cfg["b_n"])))
	mat.set_shader_parameter("cliff_tex", cliff_tex)
	mat.set_shader_parameter("cliff_n", _load_tex(String(cfg["cliff_n"])))
	mat.set_shader_parameter("noise_tex", make_noise_texture())
	mat.set_shader_parameter("mask_tex", _get_default_mask_tex())
	mat.set_shader_parameter("mask_half", Contracts.WORLD_HALF_M)
	mat.set_shader_parameter("medal_tex", _get_transparent_tex())
	mat.set_shader_parameter("medal", Vector4(0.0, 0.0, 1.0, 0.0))

	var base_tint: Color = cfg["base_tint"] as Color
	var a_tint: Color = cfg["a_tint"] as Color
	var b_tint: Color = cfg["b_tint"] as Color
	mat.set_shader_parameter("base_tint", base_tint)
	mat.set_shader_parameter("a_tint", a_tint)
	mat.set_shader_parameter("b_tint", b_tint)
	mat.set_shader_parameter("cliff_tint", cfg["cliff_tint"])

	var lumas := Vector3(
		_mean_luma(String(cfg["base"]), base_tex, base_tint),
		_mean_luma(String(cfg["a"]), a_tex, a_tint),
		_mean_luma(String(cfg["b"]), b_tex, b_tint)
	)
	mat.set_shader_parameter("lumas", lumas)
	mat.set_shader_parameter("sizes", cfg["sizes"])
	mat.set_shader_parameter("organic", cfg["organic"])
	mat.set_shader_parameter("border", cfg["border"])
	mat.set_shader_parameter("saturation", cfg["saturation"])
	mat.set_shader_parameter("relief", cfg["relief"])
	mat.set_shader_parameter("hemi_gain", cfg["hemi_gain"])
	mat.set_shader_parameter("hemi_sky", cfg["hemi_sky"])
	mat.set_shader_parameter("shade_tint", cfg["shade_tint"])
	mat.set_shader_parameter("light_gain", cfg["light_gain"])
	return mat


static func make_grass_material(biome_id: int) -> ShaderMaterial:
	var b: int = clampi(biome_id, Contracts.BiomeId.HOLLOWS, Contracts.BiomeId.GILDED)
	var mat := ShaderMaterial.new()
	mat.shader = _get_shader(SHADER_GRASS)
	mat.next_pass = null
	mat.set_shader_parameter("mask_tex", _get_default_mask_tex())
	mat.set_shader_parameter("mask_half", Contracts.WORLD_HALF_M)
	mat.set_shader_parameter("noise_tex", make_noise_texture())
	mat.set_shader_parameter("far_end", 96.0)
	mat.set_shader_parameter("wind", 0.11)

	match b:
		Contracts.BiomeId.MYCELIAL:
			mat.set_shader_parameter("ground_tex", _load_tex(TEX_FLOOR1 + "nb3_moss_albedo.png"))
			mat.set_shader_parameter("ground_size", 5.2)
			mat.set_shader_parameter("ground_tint", Color(0.62, 0.98, 0.88))
			mat.set_shader_parameter("tip_tint", Color("48f0df"))
			mat.set_shader_parameter("tip_gain", 1.72)
			mat.set_shader_parameter("saturation", 0.98)
			mat.set_shader_parameter("hemi_gain", 0.50)
			mat.set_shader_parameter("hemi_sky", Color(0.32, 0.86, 0.82))
			mat.set_shader_parameter("shade_tint", Color(0.50, 0.84, 0.92))
			mat.set_shader_parameter("light_gain", 1.28)
		Contracts.BiomeId.GILDED:
			# Frosted icy alpine sedge matching Frostbound Peaks snow.
			mat.set_shader_parameter("ground_tex", _load_tex(TEX_D + "d_sand_albedo.png"))
			mat.set_shader_parameter("ground_size", 6.2)
			mat.set_shader_parameter("ground_tint", Color(0.80, 0.90, 1.0))
			mat.set_shader_parameter("tip_tint", Color(0.88, 0.96, 1.04))
			mat.set_shader_parameter("tip_gain", 1.54)
			mat.set_shader_parameter("saturation", 0.28)
			mat.set_shader_parameter("hemi_gain", 0.52)
			mat.set_shader_parameter("hemi_sky", Color(0.68, 0.86, 1.0))
			mat.set_shader_parameter("shade_tint", Color(0.52, 0.72, 1.0))
			mat.set_shader_parameter("light_gain", 1.26)
		_:
			# Vibrant sunlit Ghibli emerald grass.
			mat.set_shader_parameter("ground_tex", _load_tex(TEX_ARENA + "ground_grass_albedo.png"))
			mat.set_shader_parameter("ground_size", 6.2)
			mat.set_shader_parameter("ground_tint", Color(0.94, 1.05, 0.84))
			mat.set_shader_parameter("tip_tint", Color("a2e668"))
			mat.set_shader_parameter("tip_gain", 1.62)
			mat.set_shader_parameter("saturation", 1.04)
			mat.set_shader_parameter("hemi_gain", 0.48)
			mat.set_shader_parameter("hemi_sky", Color(0.56, 0.80, 0.96))
			mat.set_shader_parameter("shade_tint", Color(0.54, 0.76, 0.98))
			mat.set_shader_parameter("light_gain", 1.26)
	return mat


static func make_foliage_leaf_material(biome_id: int) -> ShaderMaterial:
	var b: int = clampi(biome_id, Contracts.BiomeId.HOLLOWS, Contracts.BiomeId.GILDED)
	var mat := ShaderMaterial.new()
	mat.shader = _get_shader(SHADER_FOLIAGE_LEAF)
	mat.next_pass = null
	mat.set_shader_parameter("leaf_pic", _load_tex(FOLIAGE_ATLAS_PATH))
	mat.set_shader_parameter("noise_tex", make_noise_texture())
	mat.set_shader_parameter("far_end", 122.0)

	match b:
		Contracts.BiomeId.MYCELIAL:
			mat.set_shader_parameter("col_deep", Color("1c4c56"))
			mat.set_shader_parameter("col_mid", Color("2e7c7e"))
			mat.set_shader_parameter("col_light", Color("6cc8b8"))
			mat.set_shader_parameter("wood_col", Color("364644"))
			mat.set_shader_parameter("light_gain", 0.42)
			mat.set_shader_parameter("self_glow", 0.16)
			mat.set_shader_parameter("through", 0.95)
			mat.set_shader_parameter("wind", 0.085)
			mat.set_shader_parameter("bend", 0.36)
		Contracts.BiomeId.GILDED:
			mat.set_shader_parameter("col_deep", Color("48543a"))
			mat.set_shader_parameter("col_mid", Color("788856"))
			mat.set_shader_parameter("col_light", Color("b8be80"))
			mat.set_shader_parameter("wood_col", Color("785c40"))
			mat.set_shader_parameter("light_gain", 0.46)
			mat.set_shader_parameter("self_glow", 0.12)
			mat.set_shader_parameter("through", 0.70)
			mat.set_shader_parameter("wind", 0.080)
			mat.set_shader_parameter("bend", 0.28)
		_:
			mat.set_shader_parameter("col_deep", Color("24544f"))
			mat.set_shader_parameter("col_mid", Color("3c7c4e"))
			mat.set_shader_parameter("col_light", Color("88b85a"))
			mat.set_shader_parameter("wood_col", Color("4a3b2e"))
			mat.set_shader_parameter("light_gain", 0.36)
			mat.set_shader_parameter("self_glow", 0.14)
			mat.set_shader_parameter("through", 0.72)
			mat.set_shader_parameter("wind", 0.085)
			mat.set_shader_parameter("bend", 0.34)
	return mat


static func make_foliage_plant_material(biome_id: int) -> ShaderMaterial:
	var b: int = clampi(biome_id, Contracts.BiomeId.HOLLOWS, Contracts.BiomeId.GILDED)
	var mat := ShaderMaterial.new()
	mat.shader = _get_shader(SHADER_FOLIAGE_PLANT)
	mat.next_pass = null
	mat.set_shader_parameter("noise_tex", make_noise_texture())
	mat.set_shader_parameter("far_end", 98.0)

	match b:
		Contracts.BiomeId.MYCELIAL:
			mat.set_shader_parameter("col_deep", Color("184c54"))
			mat.set_shader_parameter("col_mid", Color("2c847c"))
			mat.set_shader_parameter("col_light", Color("6cd4b2"))
			mat.set_shader_parameter("accent_a", Color("7ce2d4"))
			mat.set_shader_parameter("accent_b", Color("b4f0e4"))
			mat.set_shader_parameter("core_col", Color("324e4a"))
			mat.set_shader_parameter("glow_col", Color("42faf2"))
			mat.set_shader_parameter("glow_strength", 0.28)
			mat.set_shader_parameter("light_gain", 0.44)
			mat.set_shader_parameter("self_glow", 0.18)
			mat.set_shader_parameter("through", 1.05)
			mat.set_shader_parameter("wind", 0.10)
			mat.set_shader_parameter("bend", 0.48)
		Contracts.BiomeId.GILDED:
			mat.set_shader_parameter("col_deep", Color("685832"))
			mat.set_shader_parameter("col_mid", Color("ac944e"))
			mat.set_shader_parameter("col_light", Color("e6cc7c"))
			mat.set_shader_parameter("accent_a", Color("e4ce86"))
			mat.set_shader_parameter("accent_b", Color("f4e0a0"))
			mat.set_shader_parameter("core_col", Color("765e3c"))
			mat.set_shader_parameter("glow_col", Color("f6e09a"))
			mat.set_shader_parameter("glow_strength", 0.0)
			mat.set_shader_parameter("light_gain", 0.48)
			mat.set_shader_parameter("self_glow", 0.12)
			mat.set_shader_parameter("through", 0.95)
			mat.set_shader_parameter("wind", 0.11)
			mat.set_shader_parameter("bend", 0.46)
		_:
			mat.set_shader_parameter("col_deep", Color("1f4b44"))
			mat.set_shader_parameter("col_mid", Color("3a784c"))
			mat.set_shader_parameter("col_light", Color("82b458"))
			mat.set_shader_parameter("accent_a", Color("dcd8a0"))
			mat.set_shader_parameter("accent_b", Color("eee6ae"))
			mat.set_shader_parameter("core_col", Color("544430"))
			mat.set_shader_parameter("glow_col", Color("8ee6f2"))
			mat.set_shader_parameter("glow_strength", 0.0)
			mat.set_shader_parameter("light_gain", 0.40)
			mat.set_shader_parameter("self_glow", 0.15)
			mat.set_shader_parameter("through", 0.90)
			mat.set_shader_parameter("wind", 0.10)
			mat.set_shader_parameter("bend", 0.48)
	return mat


static func make_rock_material(biome_id: int) -> ShaderMaterial:
	# Uses triplanar SlimeMat (map_mode = 2) rather than e_stone/d_stone because
	# e_stone and d_stone darken geometry relative to world y = 0 (unsafe on 4..310 m ridges).
	var b: int = clampi(biome_id, Contracts.BiomeId.HOLLOWS, Contracts.BiomeId.GILDED)
	match b:
		Contracts.BiomeId.MYCELIAL:
			return SlimeMat.make_cel({
				"preset": "stone_prop",
				"albedo_tex": _load_tex(TEX_E + "e_wall_albedo.png"),
				"base_color": Color(0.84, 0.94, 0.92, 1.0),
				"map_mode": 2,
				"map_tile": 0.30,
				"albedo_saturation": 0.80,
				"self_glow": 0.18,
				"edge_strength": 0.32,
				"under_fade": 0.26,
				"rim_color": Color(0.46, 0.92, 0.84, 1.0),
				"rim_intensity": 0.16,
			})
		Contracts.BiomeId.GILDED:
			return SlimeMat.make_cel({
				"preset": "stone_prop",
				"albedo_tex": _load_tex(TEX_ARENA + "rock_cliff_albedo.png"),
				"base_color": Color(0.84, 0.91, 1.0, 1.0),
				"map_mode": 2,
				"map_tile": 0.28,
				"albedo_saturation": 0.36,
				"self_glow": 0.16,
				"edge_strength": 0.30,
				"under_fade": 0.26,
				"rim_color": Color(0.76, 0.92, 1.0, 1.0),
				"rim_intensity": 0.18,
			})
		_:
			return SlimeMat.make_cel({
				"preset": "stone_prop",
				"albedo_tex": _load_tex(TEX_ARENA + "rock_cliff_albedo.png"),
				"base_color": Color.WHITE,
				"map_mode": 2,
				"map_tile": 0.28,
				"albedo_saturation": 0.78,
				"self_glow": 0.14,
				"edge_strength": 0.34,
				"under_fade": 0.28,
				"rim_color": Color(0.66, 0.86, 0.96, 1.0),
				"rim_intensity": 0.12,
			})


static func make_fungus_material(species: String, part: int) -> ShaderMaterial:
	var sp_key: String = species.to_lower()
	if not FUNGUS_SPECIES.has(sp_key):
		sp_key = "dusk"
	var sp: Dictionary = FUNGUS_SPECIES[sp_key] as Dictionary
	var safe_part: int = clampi(part, 0, 4)

	var mat := ShaderMaterial.new()
	mat.shader = _get_shader(SHADER_FUNGUS)
	mat.next_pass = null

	var sheet: String = "e_bark"
	var sheet_mean := Vector3(1.0, 1.0, 1.0)
	match safe_part:
		1:
			sheet = "e_stalk"
			sheet_mean = Vector3(0.755, 0.636, 0.469)
			mat.set_shader_parameter("uv_scale", Vector2(2.0, 1.0))
			mat.set_shader_parameter("normal_depth", 1.0)
			mat.set_shader_parameter("bleed", 0.5)
			mat.set_shader_parameter("rim", 0.25)
			mat.set_shader_parameter("glow", 0.0)
		2:
			sheet = "e_gills"
			sheet_mean = Vector3(0.807, 0.625, 0.501)
			mat.set_shader_parameter("uv_scale", Vector2(2.0, 1.0))
			mat.set_shader_parameter("normal_depth", 1.1)
			mat.set_shader_parameter("bleed", 0.7)
			mat.set_shader_parameter("rim", 0.20)
			mat.set_shader_parameter("glow", 3.2)
			mat.set_shader_parameter("near_fade", 2.2)
		3:
			sheet = "e_cap"
			sheet_mean = Vector3(0.398, 0.341, 0.311)
			mat.set_shader_parameter("normal_depth", 0.75)
			mat.set_shader_parameter("roughness", 0.66)
			mat.set_shader_parameter("bleed", 0.5)
			mat.set_shader_parameter("rim", 0.45)
			mat.set_shader_parameter("glow", 2.8)
			mat.set_shader_parameter("near_fade", 2.2)
		4:
			sheet = "e_stalk"
			sheet_mean = Vector3(0.755, 0.636, 0.469)
			mat.set_shader_parameter("normal_depth", 0.8)
			mat.set_shader_parameter("bleed", 0.6)
			mat.set_shader_parameter("moss_amount", 0.0)
			mat.set_shader_parameter("glow", 4.2)
		_:
			sheet = "e_bark"
			mat.set_shader_parameter("tint", Color(1.04, 1.0, 0.96))
			mat.set_shader_parameter("bleed", 0.0)
			mat.set_shader_parameter("rim", 0.16)
			mat.set_shader_parameter("normal_depth", 1.15)
			mat.set_shader_parameter("moss_amount", 1.15)
			mat.set_shader_parameter("bark_noise", 1.0)

	mat.set_shader_parameter("albedo_tex", _load_tex(TEX_E + sheet + "_albedo.png"))
	mat.set_shader_parameter("normal_tex", _load_tex(TEX_E + sheet + "_normal.png"))
	mat.set_shader_parameter("moss_tex", _load_tex(TEX_FLOOR1 + "nb3_moss_albedo.png"))
	mat.set_shader_parameter("part", safe_part)
	mat.set_shader_parameter("sheet_mean", sheet_mean)
	mat.set_shader_parameter("gain", 0.72)

	mat.set_shader_parameter("sp_foot", sp["foot"])
	mat.set_shader_parameter("sp_stem", sp["stem"])
	mat.set_shader_parameter("sp_rim", sp["rim"])
	mat.set_shader_parameter("sp_cap", sp["cap"])
	mat.set_shader_parameter("sp_spot", sp["spot"])
	mat.set_shader_parameter("bleed_color", (sp["rim"] as Color).lightened(0.25))
	mat.set_shader_parameter("glow_color", sp["glow"])
	mat.set_shader_parameter("shine", float(sp["shine"]))
	return mat


static func make_water_material(biome_id: int) -> ShaderMaterial:
	var b: int = clampi(biome_id, Contracts.BiomeId.HOLLOWS, Contracts.BiomeId.GILDED)
	var mat := ShaderMaterial.new()
	mat.shader = _get_shader(SHADER_WATER)
	mat.next_pass = null
	mat.set_shader_parameter("noise_tex", make_noise_texture())
	mat.set_shader_parameter("gain", 0.78)
	mat.set_shader_parameter("clarity", 0.52)
	mat.set_shader_parameter("absorb", 3.2)
	mat.set_shader_parameter("bed_depth", 0.55)
	mat.set_shader_parameter("wave_strength", 0.34)
	mat.set_shader_parameter("flow", Vector2(0.20, 0.85))
	mat.set_shader_parameter("ripple_strength", 0.38)
	mat.set_shader_parameter("foam_width", 0.06)
	mat.set_shader_parameter("foam_amount", 0.28)
	mat.set_shader_parameter("edge_glow", 0.55)
	mat.set_shader_parameter("reflect_strength", 0.95)
	mat.set_shader_parameter("glint", 0.65)
	mat.set_shader_parameter("lamp_glint", 0.45)

	match b:
		Contracts.BiomeId.MYCELIAL:
			mat.set_shader_parameter("shallow_color", Color(0.20, 0.56, 0.50))
			mat.set_shader_parameter("deep_color", Color(0.03, 0.27, 0.29))
			mat.set_shader_parameter("sky_color", Color(0.12, 0.28, 0.30))
			mat.set_shader_parameter("foam_color", Color(0.46, 0.80, 0.72))
			mat.set_shader_parameter("glow_color", Color(0.30, 0.95, 0.80))
			mat.set_shader_parameter("glow", 1.15)
		Contracts.BiomeId.GILDED:
			mat.set_shader_parameter("shallow_color", Color(0.18, 0.50, 0.46))
			mat.set_shader_parameter("deep_color", Color(0.04, 0.20, 0.24))
			mat.set_shader_parameter("sky_color", Color(0.20, 0.22, 0.26))
			mat.set_shader_parameter("foam_color", Color(0.70, 0.86, 0.78))
			mat.set_shader_parameter("glow_color", Color(0.32, 0.88, 0.76))
			mat.set_shader_parameter("glow", 0.60)
		_:
			mat.set_shader_parameter("shallow_color", Color(0.14, 0.44, 0.54))
			mat.set_shader_parameter("deep_color", Color(0.02, 0.14, 0.24))
			mat.set_shader_parameter("sky_color", Color(0.10, 0.22, 0.30))
			mat.set_shader_parameter("foam_color", Color(0.56, 0.84, 0.88))
			mat.set_shader_parameter("glow_color", Color(0.28, 0.86, 0.94))
			mat.set_shader_parameter("glow", 0.75)
	return mat


static func make_crystal_material(color: Color, energy: float = 1.6) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_shader(SHADER_CRYSTAL)
	mat.next_pass = null
	mat.set_shader_parameter("noise_tex", make_noise_texture())

	# Explicit zero so loose crystal shards are never forced mossy green at the base.
	mat.set_shader_parameter("base_blend_h", 0.0)
	mat.set_shader_parameter("use_mesh_tex", false)

	var h: float = color.h
	var s: float = maxf(color.s, 0.42)
	var v: float = clampf(color.v, 0.62, 1.0)

	var deep: Color = Color.from_hsv(fposmod(h + 0.05, 1.0), clampf(s * 1.15, 0.45, 0.95), v * 0.32)
	var mid: Color = Color.from_hsv(h, clampf(s * 1.05, 0.38, 0.92), v * 0.68)
	var bright: Color = Color.from_hsv(fposmod(h - 0.02, 1.0), clampf(s * 0.85, 0.24, 0.82), minf(v * 0.96, 1.0))
	var core: Color = Color.from_hsv(fposmod(h - 0.03, 1.0), clampf(s * 0.45, 0.12, 0.50), 1.0)
	var rim: Color = Color.from_hsv(fposmod(h + 0.08, 1.0), clampf(s * 0.80, 0.28, 0.85), minf(v * 0.94, 1.0))
	var edge_top: Color = Color.from_hsv(fposmod(h - 0.04, 1.0), clampf(s * 0.28, 0.06, 0.36), 1.0)

	var motif_mode: int = 4
	if h >= 0.68 and h <= 0.86:
		motif_mode = 0
	elif h >= 0.48 and h < 0.62:
		motif_mode = 1
	elif h >= 0.28 and h < 0.48:
		motif_mode = 2
	elif h < 0.14 or h > 0.88:
		motif_mode = 3

	mat.set_shader_parameter("deep_color", deep)
	mat.set_shader_parameter("mid_color", mid)
	mat.set_shader_parameter("bright_color", bright)
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("rim_color", rim)
	mat.set_shader_parameter("edge_color", bright)
	mat.set_shader_parameter("edge_top_color", edge_top)
	mat.set_shader_parameter("motif_color", edge_top)
	mat.set_shader_parameter("crack_color", core)
	mat.set_shader_parameter("cloud_color", mid)
	mat.set_shader_parameter("energy", clampf(energy, 0.0, 6.0))
	mat.set_shader_parameter("motif_mode", motif_mode)
	mat.set_shader_parameter("facet_strength", 0.60)
	mat.set_shader_parameter("cel_steps", 3.0)
	mat.set_shader_parameter("cel_smoothness", 0.14)
	mat.set_shader_parameter("crack_strength", 0.0)
	mat.set_shader_parameter("bloom_boost", 0.72)
	mat.set_shader_parameter("max_hdr", 3.2)
	return mat


static func _get_shader(path: String) -> Shader:
	if _shader_cache.has(path):
		return _shader_cache[path] as Shader
	var s := load(path) as Shader
	_shader_cache[path] = s
	return s


static func _load_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		if t != null:
			_tex_cache[path] = t
			return t
	push_warning("BiomeMaterials: missing texture %s" % path)
	return null


static func _get_default_mask_tex() -> Texture2D:
	if _default_mask_tex == null:
		# R=0, G=0 (pure base sheet), B=0 (dry), A=1 (unshaded).
		var img: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color(0.0, 0.0, 0.0, 1.0))
		_default_mask_tex = ImageTexture.create_from_image(img)
	return _default_mask_tex


static func _get_transparent_tex() -> Texture2D:
	if _transparent_tex == null:
		var img: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color(0.0, 0.0, 0.0, 0.0))
		_transparent_tex = ImageTexture.create_from_image(img)
	return _transparent_tex


static func _mean_luma(path: String, tex: Texture2D, tint: Color) -> float:
	if tex == null:
		return 0.45
	var key: String = "%s|%s" % [path, tint.to_html(false)]
	if _luma_cache.has(key):
		return float(_luma_cache[key])
	var result: float = 0.45
	var img: Image = tex.get_image()
	if img != null and not img.is_empty():
		var copy: Image = img.duplicate() as Image
		if copy.is_compressed():
			var err: Error = copy.decompress()
			if err != OK:
				_luma_cache[key] = result
				return result
		copy.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		var c: Color = copy.get_pixel(0, 0).srgb_to_linear() * tint.srgb_to_linear()
		result = maxf(c.r * 0.299 + c.g * 0.587 + c.b * 0.114, 0.08)
	_luma_cache[key] = result
	return result
