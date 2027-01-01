class_name FoliageGenerator
extends Node3D

## Deterministic per-chunk procedural foliage, harvestable trees, forageables,
## wind-swaying bent grass blades, and sparse Mycelial bioluminescent lights
## for Abyssal Vale. Strictly uses Abyss Venture Slime Style shaders
## (arena_foliage_leaf, arena_foliage_plant, arena_grass, anime_cel).

signal node_harvested(node_id: String, drops: Array, world_pos: Vector3)
signal tree_converted(node_id: String, tree: HarvestableTree)

const TREE_MODEL_DIR: String = "res://assets/models/floor1/trees/"
const FOLIAGE_MODEL_DIR: String = "res://assets/models/arena/foliage/"
const TREE_TEX_DIR: String = "res://assets/textures/floor1/trees/"
const ARENA_TEX_DIR: String = "res://assets/textures/arena/"
const NOISE_TEX_PATH: String = "res://assets/textures/floor1/f1_shared_noise.png"
const FOLIAGE_ATLAS_PATH: String = "res://assets/textures/arena/foliage/foliage_atlas.png"
const TREE_LEAVES_TEX_PATH: String = "res://assets/textures/floor1/trees/tree_leaves.png"

const SHADER_LEAF_PATH: String = "res://shaders/arena_foliage_leaf.gdshader"
const SHADER_PLANT_PATH: String = "res://shaders/arena_foliage_plant.gdshader"
const SHADER_GRASS_PATH: String = "res://shaders/arena_grass.gdshader"
const SHADER_CEL_PATH: String = "res://shaders/anime_cel.gdshader"

const CHUNK_SIZE_M: float = Contracts.CHUNK_SIZE_M
const TREE_LOD_DIST: float = 115.0
const TREE_LOD_MARGIN: float = 8.0
const VIS_BIG: float = 148.0
const VIS_MID: float = 122.0
const VIS_LOW: float = 108.0
const VIS_GRASS: float = 96.0

const MAX_ROAD_WEIGHT: float = 0.35
const MAX_SLOPE: float = 0.54
const MAX_WORLD_R: float = 1052.0
const MAX_MYCELIAL_LIGHTS_PER_CHUNK: int = 6
const MAX_HOLLOWS_LIGHTS_PER_CHUNK: int = 5
const MAX_GILDED_LIGHTS_PER_CHUNK: int = 4
const FIREFLY_MOTES_PER_CHUNK: int = 140

const HIGHLAND_PINE_GLB: String = "res://assets/models/arena/ruins/T_HighlandPine.glb"
const HIGHLAND_PINE_SCALE_MULT: float = 0.78
const ORE_CHUNK_GLB: String = "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup.glb"
const CLIFF_ROCK_S_GLB: String = "res://assets/models/arena/terraced/T_CliffRock_S.glb"

const TREE_SPECIES_GLBS: Dictionary = {
	"oak": ["oak_a", "oak_b", "oak_c", "oak_d", "old_tree"],
	"ash": ["ash_a", "ash_b", "ash_c"],
	"sapling": ["sapling_a", "sapling_b", "sapling_c"],
	"shrub": ["shrub_a", "shrub_b", "shrub_c", "shrub_d"],
	"gnarl": ["gnarl_a", "gnarl_b", "gnarl_c"],
	"acacia": ["highland_pine"],
}

const FOLIAGE_GLBS: Array[String] = [
	"aloe",
	"broad_leaf",
	"bush_dome",
	"bush_tall",
	"bush_wide",
	"desert_scrub",
	"fern_bed",
	"flower_carpet",
	"glow_shroom",
	"hedge_low",
	"ivy_wall",
	"lily_pad",
	"palm_seedling",
	"papyrus",
	"reeds",
	"seed_grass",
	"tough_grass",
	"vine_hang",
]

const BARK_BY_SPECIES: Dictionary = {
	"oak": "bark_woodland.png",
	"ash": "bark_woodland.png",
	"sapling": "bark_woodland.png",
	"shrub": "bark_woodland.png",
	"gnarl": "bark_gnarl.png",
	"acacia": "bark_acacia.png",
}

const TREE_SPECS: Dictionary = {
	"oak": {
		"tier": Contracts.ToolTier.FLINT,
		"hp": 90.0,
		"scale_min": 1.65,
		"scale_max": 2.80,
		"radius": 0.58,
		"height": 7.8,
		"drops": [{"item_id": "wood", "count": 4}, {"item_id": "resin", "count": 2}, {"item_id": "twigs", "count": 2}, {"item_id": "raw_honey", "count": 1}],
	},
	"ash": {
		"tier": Contracts.ToolTier.FLINT,
		"hp": 70.0,
		"scale_min": 1.45,
		"scale_max": 2.35,
		"radius": 0.42,
		"height": 5.8,
		"drops": [{"item_id": "wood", "count": 3}, {"item_id": "resin", "count": 1}, {"item_id": "twigs", "count": 2}],
	},
	"sapling": {
		"tier": Contracts.ToolTier.HAND,
		"hp": 30.0,
		"scale_min": 1.05,
		"scale_max": 1.45,
		"radius": 0.24,
		"height": 2.6,
		"drops": [{"item_id": "twigs", "count": 3}, {"item_id": "wood", "count": 1}, {"item_id": "fiber", "count": 1}],
	},
	"shrub": {
		"tier": Contracts.ToolTier.HAND,
		"hp": 20.0,
		"scale_min": 1.15,
		"scale_max": 1.65,
		"radius": 0.38,
		"height": 1.35,
		"drops": [{"item_id": "twigs", "count": 2}, {"item_id": "fiber", "count": 2}, {"item_id": "wild_berries", "count": 1}],
	},
	"gnarl": {
		"tier": Contracts.ToolTier.AETHER,
		"hp": 125.0,
		"scale_min": 1.65,
		"scale_max": 2.75,
		"radius": 0.56,
		"height": 6.8,
		"drops": [{"item_id": "gnarlwood", "count": 4}, {"item_id": "amber_resin", "count": 2}, {"item_id": "luminous_spore", "count": 1}],
	},
	"acacia": {
		"tier": Contracts.ToolTier.AETHER,
		"hp": 160.0,
		"scale_min": 1.55,
		"scale_max": 2.55,
		"radius": 0.48,
		"height": 5.8,
		"drops": [{"item_id": "acacia_wood", "count": 4}, {"item_id": "resin", "count": 2}, {"item_id": "gilded_grain", "count": 1}],
	},
}

const MAT_CONFIGS: Dictionary = {
	# Region 0 — Forest Dungeon Ruins (sunny Ghibli emerald canopy, wildflowers, warm sunlit moss)
	"H_tree_leaf": {
		"shader": "leaf", "tex": "tree_leaves",
		"col_deep": Color("1b5e38"), "col_mid": Color("3c984c"), "col_light": Color("a6e664"),
		"wood_col": Color("4e3d2e"), "light_gain": 0.56, "self_glow": 0.22, "through": 1.35,
		"wind": 0.075, "far_end": 240.0, "fade_near": 1.5, "bend": 0.0,
	},
	"H_leaf": {
		"shader": "leaf", "tex": "atlas",
		"col_deep": Color("1c5a38"), "col_mid": Color("388c48"), "col_light": Color("9ad85c"),
		"wood_col": Color("4e3d2e"), "light_gain": 0.52, "self_glow": 0.20, "through": 1.18,
		"wind": 0.09, "far_end": VIS_BIG, "bend": 0.34,
	},
	"H_plant": {
		"shader": "plant",
		"col_deep": Color("195434"), "col_mid": Color("368e4a"), "col_light": Color("98dc60"),
		"accent_a": Color("fff4bc"), "accent_b": Color("a4e0ff"), "core_col": Color("58442e"),
		"glow_col": Color("d8ffaa"), "glow_strength": 0.20,
		"light_gain": 0.54, "self_glow": 0.20, "through": 1.22, "wind": 0.105, "far_end": VIS_MID, "bend": 0.48,
	},
	"H_flower": {
		"shader": "plant",
		"col_deep": Color("1d5838"), "col_mid": Color("3a8c4e"), "col_light": Color("8ed262"),
		"accent_a": Color("fff8dc"), "accent_b": Color("7ed6ff"), "core_col": Color("f6c242"),
		"glow_col": Color("fff4c2"), "glow_strength": 0.62,
		"light_gain": 0.56, "self_glow": 0.22, "through": 1.15, "wind": 0.095, "far_end": VIS_LOW, "bend": 0.52,
	},
	"H_berry": {
		"shader": "plant",
		"col_deep": Color("1d5636"), "col_mid": Color("3a884c"), "col_light": Color("8ece60"),
		"accent_a": Color("e0465e"), "accent_b": Color("ff7c88"), "core_col": Color("6a283c"),
		"glow_col": Color("ff7892"), "glow_strength": 0.42,
		"light_gain": 0.52, "self_glow": 0.20, "through": 0.96, "wind": 0.075, "far_end": VIS_LOW, "bend": 0.36,
	},
	"H_cave_shroom": {
		"shader": "plant",
		"col_deep": Color("16485e"), "col_mid": Color("2a8fa8"), "col_light": Color("62ecff"),
		"accent_a": Color("3ef4ff"), "accent_b": Color("a6ffff"), "core_col": Color("7ed8e8"),
		"glow_col": Color("44f8ff"), "glow_strength": 0.95,
		"light_gain": 0.54, "self_glow": 0.26, "through": 0.85, "wind": 0.035, "far_end": VIS_LOW, "bend": 0.20,
	},
	"H_water": {
		"shader": "plant",
		"col_deep": Color("18523e"), "col_mid": Color("328a64"), "col_light": Color("84d27e"),
		"accent_a": Color("e6f8ff"), "accent_b": Color("fff4cf"), "core_col": Color("5a442e"),
		"glow_col": Color("9af2ff"), "glow_strength": 0.25,
		"light_gain": 0.52, "self_glow": 0.20, "through": 1.08, "wind": 0.09, "far_end": VIS_MID, "bend": 0.36,
	},
	"H_lily": {
		"shader": "plant",
		"col_deep": Color("195642"), "col_mid": Color("328e6c"), "col_light": Color("84d88c"),
		"accent_a": Color("f6fbff"), "accent_b": Color("ffeaa8"), "core_col": Color("f4c446"),
		"glow_col": Color("b8f8ff"), "glow_strength": 0.45,
		"light_gain": 0.54, "self_glow": 0.22, "through": 1.02, "wind": 0.05, "far_end": VIS_LOW, "bend": 0.20,
	},

	# Region 1 — Mystic Spore Jungle (emerald-cyan canopy, jade/violet mushrooms, crimson exotic flora accents)
	"M_tree_leaf": {
		"shader": "leaf", "tex": "tree_leaves",
		"col_deep": Color("0e5060"), "col_mid": Color("1c9094"), "col_light": Color("62f0dc"),
		"wood_col": Color("2c464a"), "light_gain": 0.58, "self_glow": 0.32, "through": 1.32,
		"wind": 0.075, "far_end": 240.0, "fade_near": 1.5, "bend": 0.0,
	},
	"M_leaf": {
		"shader": "leaf", "tex": "atlas",
		"col_deep": Color("104c5c"), "col_mid": Color("1f888e"), "col_light": Color("5ce4d0"),
		"wood_col": Color("2c464a"), "light_gain": 0.54, "self_glow": 0.28, "through": 1.20,
		"wind": 0.09, "far_end": VIS_BIG, "bend": 0.36,
	},
	"M_ivy": {
		"shader": "leaf", "tex": "atlas",
		"col_deep": Color("105264"), "col_mid": Color("22949c"), "col_light": Color("62f2e8"),
		"wood_col": Color("2b4549"), "light_gain": 0.54, "self_glow": 0.30, "through": 1.24,
		"wind": 0.12, "far_end": VIS_BIG, "bend": 0.18,
	},
	"M_plant": {
		"shader": "plant",
		"col_deep": Color("104d5c"), "col_mid": Color("1e908c"), "col_light": Color("5ce8cc"),
		"accent_a": Color("5cf6ff"), "accent_b": Color("b8f8ff"), "core_col": Color("264c4e"),
		"glow_col": Color("3cf6ee"), "glow_strength": 0.58,
		"light_gain": 0.56, "self_glow": 0.28, "through": 1.24, "wind": 0.105, "far_end": VIS_MID, "bend": 0.48,
	},
	"M_crimson": {
		"shader": "plant",
		"col_deep": Color("164844"), "col_mid": Color("247864"), "col_light": Color("e64254"),
		"accent_a": Color("e64254"), "accent_b": Color("ff7a66"), "core_col": Color("ffd494"),
		"glow_col": Color("ff6e62"), "glow_strength": 0.88,
		"light_gain": 0.56, "self_glow": 0.28, "through": 1.15, "wind": 0.095, "far_end": VIS_MID, "bend": 0.46,
	},
	"M_shroom_jade": {
		"shader": "plant",
		"col_deep": Color("104c56"), "col_mid": Color("1fa0a4"), "col_light": Color("5cf8f0"),
		"accent_a": Color("26f0e8"), "accent_b": Color("86ffff"), "core_col": Color("8cf2ec"),
		"glow_col": Color("3efcf2"), "glow_strength": 1.35,
		"light_gain": 0.58, "self_glow": 0.32, "through": 0.90, "wind": 0.035, "far_end": VIS_LOW, "bend": 0.22,
	},
	"M_shroom_rose": {
		"shader": "plant",
		"col_deep": Color("441f56"), "col_mid": Color("9a38b8"), "col_light": Color("eb8aff"),
		"accent_a": Color("d448f4"), "accent_b": Color("f69eff"), "core_col": Color("dfbef0"),
		"glow_col": Color("e866ff"), "glow_strength": 1.30,
		"light_gain": 0.58, "self_glow": 0.32, "through": 0.90, "wind": 0.035, "far_end": VIS_LOW, "bend": 0.22,
	},
	"M_water": {
		"shader": "plant",
		"col_deep": Color("104a56"), "col_mid": Color("1f8a88"), "col_light": Color("5ce2c8"),
		"accent_a": Color("6ef6ff"), "accent_b": Color("d08cff"), "core_col": Color("3c484c"),
		"glow_col": Color("48faf0"), "glow_strength": 0.55,
		"light_gain": 0.54, "self_glow": 0.26, "through": 1.12, "wind": 0.09, "far_end": VIS_MID, "bend": 0.36,
	},
	"M_lily": {
		"shader": "plant",
		"col_deep": Color("12505c"), "col_mid": Color("22948e"), "col_light": Color("60e6cc"),
		"accent_a": Color("72f8ff"), "accent_b": Color("de94ff"), "core_col": Color("a4fbff"),
		"glow_col": Color("64f4ff"), "glow_strength": 0.85,
		"light_gain": 0.56, "self_glow": 0.28, "through": 1.05, "wind": 0.05, "far_end": VIS_LOW, "bend": 0.20,
	},

	# Region 2 — Frostbound Peaks (snow-laden alpine frost pines, frost-rimed ferns, glowing ice-lotus)
	"G_tree_leaf": {
		"shader": "leaf", "tex": "tree_leaves",
		"col_deep": Color("204c5e"), "col_mid": Color("4c8296"), "col_light": Color("e4f4ff"),
		"wood_col": Color("4a4c56"), "light_gain": 0.52, "self_glow": 0.16, "through": 0.70,
		"wind": 0.065, "far_end": 240.0, "fade_near": 1.5, "bend": 0.0,
	},
	"G_scrub": {
		"shader": "leaf", "tex": "atlas",
		"col_deep": Color("285266"), "col_mid": Color("588aa0"), "col_light": Color("dcf0ff"),
		"wood_col": Color("4a4c56"), "light_gain": 0.50, "self_glow": 0.16, "through": 0.68,
		"wind": 0.075, "far_end": VIS_BIG, "bend": 0.24,
	},
	"G_grass": {
		"shader": "plant",
		"col_deep": Color("30586e"), "col_mid": Color("6ca0ba"), "col_light": Color("e2f2ff"),
		"accent_a": Color("b8ebff"), "accent_b": Color("f0f8ff"), "core_col": Color("4a5866"),
		"glow_col": Color("8ee6ff"), "glow_strength": 0.30,
		"light_gain": 0.52, "self_glow": 0.18, "through": 0.85, "wind": 0.10, "far_end": VIS_LOW, "bend": 0.42,
	},
	"G_aloe": {
		"shader": "plant",
		"col_deep": Color("2a566a"), "col_mid": Color("5e98b2"), "col_light": Color("d6eeff"),
		"accent_a": Color("82e8ff"), "accent_b": Color("e6f6ff"), "core_col": Color("4c5c6a"),
		"glow_col": Color("84f2ff"), "glow_strength": 0.48,
		"light_gain": 0.52, "self_glow": 0.18, "through": 0.62, "wind": 0.035, "far_end": VIS_MID, "bend": 0.14,
	},
	"G_oasis": {
		"shader": "plant",
		"col_deep": Color("265466"), "col_mid": Color("5490a8"), "col_light": Color("d8efff"),
		"accent_a": Color("96ecff"), "accent_b": Color("eef8ff"), "core_col": Color("4e5a64"),
		"glow_col": Color("84eaff"), "glow_strength": 0.38,
		"light_gain": 0.52, "self_glow": 0.18, "through": 0.80, "wind": 0.085, "far_end": VIS_MID, "bend": 0.36,
	},
	"G_lotus": {
		"shader": "plant",
		"col_deep": Color("1c4f68"), "col_mid": Color("4698ba"), "col_light": Color("ccf2ff"),
		"accent_a": Color("84f2ff"), "accent_b": Color("e6f8ff"), "core_col": Color("9cf6ff"),
		"glow_col": Color("84f2ff"), "glow_strength": 0.95,
		"light_gain": 0.54, "self_glow": 0.28, "through": 0.96, "wind": 0.05, "far_end": VIS_MID, "bend": 0.22,
	},
}

const GRASS_CONFIGS: Dictionary = {
	Contracts.BiomeId.HOLLOWS: {
		"ground_tex": ARENA_TEX_DIR + "ground_grass_albedo.png",
		"ground_tint": Color(0.94, 1.05, 0.84, 1.0),
		"tip_tint": Color(0.64, 0.92, 0.42, 1.0),
		"hemi_sky": Color(0.56, 0.80, 0.96, 1.0),
		"shade_tint": Color(0.54, 0.76, 0.98, 1.0),
		"ground_size": 6.2,
		"tip_gain": 1.62,
	},
	Contracts.BiomeId.MYCELIAL: {
		"ground_tex": ARENA_TEX_DIR + "ground_mossfloor_albedo.png",
		"ground_tint": Color(0.62, 0.98, 0.88, 1.0),
		"tip_tint": Color(0.28, 0.98, 0.88, 1.0),
		"hemi_sky": Color(0.32, 0.86, 0.82, 1.0),
		"shade_tint": Color(0.50, 0.84, 0.92, 1.0),
		"ground_size": 5.2,
		"tip_gain": 1.72,
	},
	Contracts.BiomeId.GILDED: {
		"ground_tex": "res://assets/textures/stratum_d/d_sand_albedo.png",
		"ground_tint": Color(0.80, 0.90, 1.0, 1.0),
		"tip_tint": Color(0.88, 0.96, 1.04, 1.0),
		"hemi_sky": Color(0.68, 0.86, 1.0, 1.0),
		"shade_tint": Color(0.52, 0.72, 1.0, 1.0),
		"ground_size": 6.2,
		"tip_gain": 1.54,
	},
}

## Lightweight static collider proxy mounted on near-chunk trees/forageables.
## Forwards hit/interact calls to FoliageGenerator so MultiMesh slots stay batched
## until a player actually chops or forages that specific node.
class _HarvestProxy extends StaticBody3D:
	var owner_gen: FoliageGenerator = null
	var node_id: String = ""
	var is_forageable: bool = false

	func apply_hit(damage_packet: Dictionary) -> Dictionary:
		if owner_gen == null or not is_instance_valid(owner_gen):
			return {"hit": false, "blocked_tier": false, "felled": false, "drops": [], "node_id": node_id}
		return owner_gen.hit_tree_at(node_id, damage_packet)

	func interact(player: Node = null) -> Dictionary:
		if owner_gen == null or not is_instance_valid(owner_gen):
			return {"ok": false, "harvested": false, "drops": [], "node_id": node_id}
		return owner_gen.interact_at(node_id, player)


var _world_gen: RefCounted = null
var _biome_materials: RefCounted = null
var _light_budget: Node = null
var _world_seed: int = 42069

var _exclusions: Array[Dictionary] = []
var _build_exclusions: Array[Dictionary] = []
var _harvested_ids: Dictionary = {}

# coord (Vector2i) -> Dictionary chunk state
var _chunk_records: Dictionary = {}
# node_id (String) -> Vector2i coord
var _node_to_chunk: Dictionary = {}

var _total_instances: int = 0
var _total_draw_calls: int = 0
var _total_trees: int = 0
var _total_forageables: int = 0
var _total_lights: int = 0

static var _tree_mesh_cache: Dictionary = {}
static var _foliage_mesh_cache: Dictionary = {}
static var _far_mesh_cache: Dictionary = {}
static var _material_cache: Dictionary = {}
static var _bark_material_cache: Dictionary = {}
static var _grass_material_cache: Dictionary = {}
static var _grass_tuft_meshes: Array[ArrayMesh] = []
static var _firefly_mesh: ArrayMesh = null
static var _firefly_mat_cache: Dictionary = {}
static var _twig_bundle_mesh: ArrayMesh = null
static var _white_mask_tex: ImageTexture = null
static var _noise_tex: Texture2D = null
static var _atlas_tex: Texture2D = null
static var _tree_leaves_tex: Texture2D = null
static var _leaf_shader: Shader = null
static var _plant_shader: Shader = null
static var _grass_shader: Shader = null
static var _cel_shader: Shader = null


static func clear_static_caches() -> void:
	_tree_mesh_cache.clear()
	_foliage_mesh_cache.clear()
	_far_mesh_cache.clear()
	_material_cache.clear()
	_bark_material_cache.clear()
	_grass_material_cache.clear()
	_grass_tuft_meshes.clear()
	_firefly_mat_cache.clear()
	_firefly_mesh = null
	_twig_bundle_mesh = null


static func get_all_expected_glb_paths() -> Array[String]:
	var out: Array[String] = []
	for sp: String in TREE_SPECIES_GLBS:
		var ids: Array = TREE_SPECIES_GLBS[sp]
		for id_v: Variant in ids:
			var mid: String = String(id_v)
			if mid == "highland_pine":
				out.append(HIGHLAND_PINE_GLB)
			else:
				out.append(TREE_MODEL_DIR + mid + ".glb")
	for fid: String in FOLIAGE_GLBS:
		out.append(FOLIAGE_MODEL_DIR + fid + ".glb")
	return out


func setup(
	world_gen: RefCounted,
	biome_materials: RefCounted = null,
	light_budget: Node = null,
	world_seed: int = -1
) -> void:
	_world_gen = world_gen
	_biome_materials = biome_materials
	_light_budget = light_budget
	if world_seed >= 0:
		_world_seed = world_seed
	elif _world_gen != null and _world_gen.has_method("get_seed"):
		_world_seed = int(_world_gen.call("get_seed"))
	_exclusions.clear()
	if _world_gen != null and _world_gen.has_method("get_exclusion_circles"):
		var raw_excl: Variant = _world_gen.call("get_exclusion_circles")
		if raw_excl is Array:
			for entry: Variant in (raw_excl as Array):
				if entry is Dictionary:
					_exclusions.append((entry as Dictionary).duplicate())


func populate_chunk(coord: Vector2i, chunk_node: Node3D, is_near: bool) -> void:
	if _world_gen == null:
		return
	if _chunk_records.has(coord):
		clear_chunk(coord)

	var origin_x: float = float(coord.x) * CHUNK_SIZE_M - CHUNK_SIZE_M * 0.5
	var origin_z: float = float(coord.y) * CHUNK_SIZE_M - CHUNK_SIZE_M * 0.5
	var chunk_excl: Array[Dictionary] = _gather_chunk_exclusions(origin_x, origin_z)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([_world_seed, coord.x, coord.y])

	var holder: Node3D = Node3D.new()
	holder.name = "FoliageChunk_%d_%d" % [coord.x, coord.y]
	if chunk_node != null and is_instance_valid(chunk_node):
		chunk_node.add_child(holder)
	else:
		add_child(holder)

	var mm_buckets: Dictionary = {}
	var tree_buckets: Dictionary = {}
	var grass_buckets: Dictionary = {} # biome_id -> [ [xfs0], [xfs1], [xfs2] ]
	var entries: Dictionary = {} # node_id -> entry dict
	var lights: Array[Light3D] = []
	var tree_idx: int = 0
	var forage_idx: int = 0

	# --- 1. Trees (towering Avatar/Pandora jungle canopy + 15% cathedral giants) ---
	var center_biome: int = _sample_biome(origin_x + CHUNK_SIZE_M * 0.5, origin_z + CHUNK_SIZE_M * 0.5)
	var tree_attempts: int = 230 if center_biome != Contracts.BiomeId.GILDED else 180
	if not is_near:
		tree_attempts = int(roundf(float(tree_attempts) * 0.78))
	var placed_tree_xz: Array[Vector2] = []
	var placed_tree_meta: Array[Dictionary] = []
	var hollows_lights: int = 0
	var mycelial_lights: int = 0
	var gilded_lights: int = 0

	for _i: int in range(tree_attempts):
		var wx: float = rng.randf_range(origin_x + 4.0, origin_x + CHUNK_SIZE_M - 4.0)
		var wz: float = rng.randf_range(origin_z + 4.0, origin_z + CHUNK_SIZE_M - 4.0)
		var tid: String = "tree_%d_%d_%d" % [coord.x, coord.y, tree_idx]
		tree_idx += 1

		var r_world: float = sqrt(wx * wx + wz * wz)
		if r_world > MAX_WORLD_R:
			continue
		if _is_excluded(wx, wz, 3.2, chunk_excl):
			continue
		if _is_road_blocked(wx, wz):
			continue
		if _is_water(wx, wz):
			continue
		if _sample_slope(wx, wz) > MAX_SLOPE:
			continue
		if _too_close_2d(wx, wz, placed_tree_xz, 3.4):
			continue

		var biome_id: int = _sample_biome(wx, wz)
		var species: String = _pick_tree_species(biome_id, rng)
		var spec: Dictionary = TREE_SPECS[species]
		var model_list: Array = TREE_SPECIES_GLBS[species]
		var model_id: String = String(model_list[rng.randi() % model_list.size()])
		var sc: float = rng.randf_range(float(spec["scale_min"]), float(spec["scale_max"]))
		# ~15% towering cathedral canopy giants
		if species in ["oak", "ash", "gnarl", "acacia"] and rng.randf() < 0.15:
			sc += 0.55
		var visual_sc: float = sc * (HIGHLAND_PINE_SCALE_MULT if model_id == "highland_pine" else 1.0)
		var yaw: float = rng.randf_range(0.0, TAU)
		var low_y: float = _tree_embed_y(wx, wz, visual_sc)
		var pos: Vector3 = Vector3(wx, low_y, wz)
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * visual_sc), pos)

		placed_tree_xz.append(Vector2(wx, wz))
		placed_tree_meta.append({"pos": pos, "biome_id": biome_id, "species": species, "sc": sc})
		if _harvested_ids.has(tid):
			continue

		var drops_copy: Array[Dictionary] = _clone_drop_array(spec["drops"] as Array)
		var rec: Dictionary = {
			"node_id": tid,
			"species": species,
			"model_id": model_id,
			"biome_id": biome_id,
			"xf": xf,
			"pos": pos,
			"scale": Vector3.ONE * visual_sc,
			"required_tier": int(spec["tier"]),
			"hp": float(spec["hp"]),
			"max_hp": float(spec["hp"]),
			"drops": drops_copy,
			"trunk_radius": float(spec["radius"]) * minf(sc, 1.75),
			"trunk_height": float(spec["height"]) * sc,
			"is_forageable": false,
			"harvested": false,
			"mm_entries": [],
			"collider": null,
			"live_node": null,
		}
		entries[tid] = rec
		_node_to_chunk[tid] = coord

		var tb_key: String = "%s|%d" % [model_id, biome_id]
		if not tree_buckets.has(tb_key):
			tree_buckets[tb_key] = {"model_id": model_id, "biome_id": biome_id, "species": species, "items": []}
		(tree_buckets[tb_key]["items"] as Array).append({"xf": xf, "node_id": tid})

		if is_near:
			var proxy: _HarvestProxy = _spawn_proxy_collider(holder, rec)
			rec["collider"] = proxy

	# --- 1b. Dense glowing grove clusters & hanging vines around trees in ALL 3 biomes ---
	if is_near:
		for tm: Dictionary in placed_tree_meta:
			var tp: Vector3 = tm["pos"]
			var tb_id: int = int(tm["biome_id"])
			var tsp: String = String(tm["species"])
			var tsc: float = float(tm["sc"])
			var ring_count: int = 3 + (rng.randi() % 3) # 3..5 lush understory props per tree grove
			for r_i: int in range(ring_count):
				var ga: float = (float(r_i) / float(ring_count)) * TAU + rng.randf_range(-0.65, 0.65)
				var gd: float = rng.randf_range(2.0, 5.4)
				var cx_p: float = tp.x + cos(ga) * gd
				var cz_p: float = tp.z + sin(ga) * gd
				if sqrt(cx_p * cx_p + cz_p * cz_p) > MAX_WORLD_R:
					continue
				if _is_excluded(cx_p, cz_p, 1.2, chunk_excl) or _is_road_blocked(cx_p, cz_p) or _is_water(cx_p, cz_p):
					continue
				if _sample_slope(cx_p, cz_p) > MAX_SLOPE:
					continue
				var cy_p: float = _sample_height(cx_p, cz_p)
				if tb_id == Contracts.BiomeId.HOLLOWS:
					if r_i == 0:
						var sk_h: String = ["bush_dome", "bush_wide", "bush_tall"][rng.randi() % 3]
						_push_foliage(mm_buckets, sk_h, "H_leaf", Vector3(cx_p, cy_p - 0.04, cz_p), rng, 1.35, 2.25)
					else:
						var rr_h: float = rng.randf()
						if rr_h < 0.45:
							var fk_h: String = ["fern_bed", "broad_leaf", "seed_grass"][rng.randi() % 3]
							_push_foliage(mm_buckets, fk_h, "H_plant", Vector3(cx_p, cy_p - 0.02, cz_p), rng, 1.35, 2.30)
						elif rr_h < 0.78:
							_push_foliage(mm_buckets, "flower_carpet", "H_flower", Vector3(cx_p, cy_p - 0.01, cz_p), rng, 1.35, 2.15)
						else:
							_push_foliage(mm_buckets, "glow_shroom", "H_cave_shroom", Vector3(cx_p, cy_p - 0.02, cz_p), rng, 1.40, 2.45)
							if hollows_lights < MAX_HOLLOWS_LIGHTS_PER_CHUNK:
								hollows_lights += 1
								var h_col: Color = Color(0.28, 0.90, 1.0) if rng.randf() < 0.72 else Color(0.64, 0.56, 1.0)
								lights.append(_spawn_bio_light(holder, Vector3(cx_p, cy_p + 1.45, cz_p), h_col, rng.randf_range(3.2, 4.2), rng.randf_range(22.0, 27.0), 3.0))
				elif tb_id == Contracts.BiomeId.MYCELIAL:
					if r_i == 0:
						var sm_g: String = "M_shroom_jade" if rng.randf() < 0.54 else "M_shroom_rose"
						_push_foliage(mm_buckets, "glow_shroom", sm_g, Vector3(cx_p, cy_p - 0.02, cz_p), rng, 1.50, 2.90)
						if mycelial_lights < MAX_MYCELIAL_LIGHTS_PER_CHUNK and rng.randf() < 0.35:
							mycelial_lights += 1
							var lc_g: Color = Color(0.18, 0.98, 0.90) if sm_g == "M_shroom_jade" else Color(0.92, 0.38, 1.0)
							lights.append(_spawn_bio_light(holder, Vector3(cx_p, cy_p + 1.65, cz_p), lc_g, rng.randf_range(3.4, 4.4), rng.randf_range(23.0, 28.0), 3.4))
					elif r_i == 1 and rng.randf() < 0.45:
						var ck_m: String = "flower_carpet" if rng.randf() < 0.55 else "broad_leaf"
						_push_foliage(mm_buckets, ck_m, "M_crimson", Vector3(cx_p, cy_p - 0.02, cz_p), rng, 1.38, 2.30)
					else:
						var fk_m: String = ["fern_bed", "broad_leaf", "bush_wide"][rng.randi() % 3]
						var mk_m: String = "M_leaf" if fk_m == "bush_wide" else "M_plant"
						_push_foliage(mm_buckets, fk_m, mk_m, Vector3(cx_p, cy_p - 0.03, cz_p), rng, 1.40, 2.35)
				else:
					if r_i == 0:
						_push_foliage(mm_buckets, "palm_seedling" if rng.randf() < 0.55 else "bush_tall", "G_oasis" if rng.randf() < 0.55 else "G_scrub", Vector3(cx_p, cy_p - 0.04, cz_p), rng, 1.35, 2.25)
					else:
						var rr_g: float = rng.randf()
						if rr_g < 0.45:
							_push_foliage(mm_buckets, "fern_bed" if rng.randf() < 0.55 else "broad_leaf", "G_oasis", Vector3(cx_p, cy_p - 0.02, cz_p), rng, 1.35, 2.30)
						elif rr_g < 0.78:
							_push_foliage(mm_buckets, "flower_carpet", "G_lotus", Vector3(cx_p, cy_p - 0.01, cz_p), rng, 1.35, 2.15)
							if gilded_lights < MAX_GILDED_LIGHTS_PER_CHUNK and rng.randf() < 0.25:
								gilded_lights += 1
								var g_col: Color = Color(0.56, 0.90, 1.0)
								lights.append(_spawn_bio_light(holder, Vector3(cx_p, cy_p + 1.40, cz_p), g_col, rng.randf_range(3.2, 4.2), rng.randf_range(22.0, 26.0), 3.0))
						else:
							_push_foliage(mm_buckets, "aloe", "G_aloe", Vector3(cx_p, cy_p - 0.02, cz_p), rng, 1.30, 2.15)

			# Companion saplings/shrubs near trunk edges for multi-tier jungle canopy
			if rng.randf() < 0.65:
				var sa: float = rng.randf_range(0.0, TAU)
				var sd: float = rng.randf_range(2.6, 5.4)
				var sx: float = tp.x + cos(sa) * sd
				var sz: float = tp.z + sin(sa) * sd
				if sqrt(sx * sx + sz * sz) <= MAX_WORLD_R and not _is_excluded(sx, sz, 1.6, chunk_excl) and not _is_road_blocked(sx, sz) and not _is_water(sx, sz) and _sample_slope(sx, sz) <= MAX_SLOPE:
					var sy_p: float = _sample_height(sx, sz)
					if tb_id == Contracts.BiomeId.HOLLOWS:
						_push_foliage(mm_buckets, "bush_tall" if rng.randf() < 0.5 else "hedge_low", "H_leaf", Vector3(sx, sy_p - 0.05, sz), rng, 1.45, 2.35)
					elif tb_id == Contracts.BiomeId.MYCELIAL:
						_push_foliage(mm_buckets, "bush_dome" if rng.randf() < 0.5 else "bush_tall", "M_leaf", Vector3(sx, sy_p - 0.05, sz), rng, 1.45, 2.35)
					else:
						_push_foliage(mm_buckets, "bush_tall" if rng.randf() < 0.5 else "bush_dome", "G_scrub", Vector3(sx, sy_p - 0.05, sz), rng, 1.40, 2.28)

			# Hanging glowing vine curtains draped from tall canopy trees (lush in Regions 0 & 1; sparse frost vines in Region 2)
			var vine_chance: float = 0.58 if tb_id != Contracts.BiomeId.GILDED else 0.22
			var vine_mat_k: String = "M_ivy" if tb_id == Contracts.BiomeId.MYCELIAL else ("H_leaf" if tb_id == Contracts.BiomeId.HOLLOWS else "G_scrub")
			if tsp in ["oak", "ash", "gnarl", "acacia"] and rng.randf() < vine_chance:
				var v_count: int = 1 + (rng.randi() % 2)
				for _vi: int in range(v_count):
					var a_v: float = rng.randf_range(0.0, TAU)
					var vr: float = rng.randf_range(1.6, 3.8)
					var vx: float = tp.x + cos(a_v) * vr
					var vz: float = tp.z + sin(a_v) * vr
					var vy_off: float = rng.randf_range(5.5, 9.5) * clampf(tsc * 0.55, 0.85, 1.45)
					_push_foliage(mm_buckets, "vine_hang", vine_mat_k, Vector3(vx, tp.y + vy_off, vz), rng, 1.30, 2.30)

	# --- 2. Understory, water flora, cliff ivy, and forageables ---
	var bush_attempts: int = 620 if is_near else 110
	for _j: int in range(bush_attempts):
		var bx: float = rng.randf_range(origin_x + 2.0, origin_x + CHUNK_SIZE_M - 2.0)
		var bz: float = rng.randf_range(origin_z + 2.0, origin_z + CHUNK_SIZE_M - 2.0)
		if sqrt(bx * bx + bz * bz) > MAX_WORLD_R:
			continue
		if _is_excluded(bx, bz, 1.4, chunk_excl):
			continue
		if _is_road_blocked(bx, bz):
			continue

		var biome_id: int = _sample_biome(bx, bz)
		var by: float = _sample_height(bx, bz)
		var slope: float = _sample_slope(bx, bz)
		var in_water: bool = _is_water(bx, bz)

		if in_water:
			var water_y: float = _get_water_level(biome_id)
			var depth: float = water_y - by
			if depth >= 0.12 and depth <= 4.2:
				if depth <= 1.15 and rng.randf() < 0.55:
					_push_foliage(mm_buckets, "reeds", _shore_mat(biome_id), Vector3(bx, by - 0.05, bz), rng, 1.25, 1.95)
				else:
					_push_foliage(mm_buckets, "lily_pad", _lily_mat(biome_id), Vector3(bx, water_y + 0.04, bz), rng, 1.05, 1.75)
			continue

		if slope > MAX_SLOPE:
			if slope <= 0.85 and rng.randf() < 0.35:
				var cliff_vine_k: String = "M_ivy" if biome_id == Contracts.BiomeId.MYCELIAL else ("H_leaf" if biome_id == Contracts.BiomeId.HOLLOWS else "G_scrub")
				_push_foliage(mm_buckets, "ivy_wall", cliff_vine_k, Vector3(bx, by + 0.4, bz), rng, 1.35, 2.25)
			continue

		if biome_id == Contracts.BiomeId.HOLLOWS:
			if by < 13.8 and rng.randf() < 0.35:
				var mk_h: String = "reeds" if rng.randf() < 0.65 else "lily_pad"
				_push_foliage(mm_buckets, mk_h, "H_water" if mk_h == "reeds" else "H_lily", Vector3(bx, by - 0.02, bz), rng, 1.25, 1.95)
			elif slope >= 0.32 and rng.randf() < 0.40:
				_push_foliage(mm_buckets, "ivy_wall", "H_leaf", Vector3(bx, by + 0.2, bz), rng, 1.30, 2.15)
			else:
				var r_h: float = rng.randf()
				if r_h < 0.32:
					var bk: String = ["bush_dome", "bush_wide", "bush_tall", "hedge_low"][rng.randi() % 4]
					_push_foliage(mm_buckets, bk, "H_leaf", Vector3(bx, by - 0.04, bz), rng, 1.35, 2.25)
				elif r_h < 0.66:
					var pk: String = ["fern_bed", "seed_grass", "broad_leaf"][rng.randi() % 3]
					_push_foliage(mm_buckets, pk, "H_plant", Vector3(bx, by - 0.02, bz), rng, 1.35, 2.25)
				elif r_h < 0.88:
					_push_foliage(mm_buckets, "flower_carpet", "H_flower", Vector3(bx, by - 0.01, bz), rng, 1.35, 2.15)
				else:
					_push_foliage(mm_buckets, "glow_shroom", "H_cave_shroom", Vector3(bx, by - 0.02, bz), rng, 1.45, 2.40)
					if is_near and hollows_lights < MAX_HOLLOWS_LIGHTS_PER_CHUNK and rng.randf() < 0.24:
						hollows_lights += 1
						lights.append(_spawn_bio_light(holder, Vector3(bx, by + 1.45, bz), Color(0.28, 0.90, 1.0), rng.randf_range(3.2, 4.2), rng.randf_range(22.0, 27.0), 3.0))
		elif biome_id == Contracts.BiomeId.MYCELIAL:
			var water_m: float = _get_water_level(biome_id)
			if by >= water_m - 0.25 and by <= water_m + 1.45 and rng.randf() < 0.45:
				_push_foliage(mm_buckets, "reeds", "M_water", Vector3(bx, by - 0.03, bz), rng, 1.30, 2.10)
			elif slope >= 0.30 and rng.randf() < 0.52:
				var vk: String = "ivy_wall" if rng.randf() < 0.60 else "vine_hang"
				var y_off: float = 0.0 if vk == "ivy_wall" else 3.2
				_push_foliage(mm_buckets, vk, "M_ivy", Vector3(bx, by + y_off, bz), rng, 1.35, 2.25)
			else:
				var r_m: float = rng.randf()
				if r_m < 0.34:
					var sm: String = "M_shroom_jade" if rng.randf() < 0.52 else "M_shroom_rose"
					_push_foliage(mm_buckets, "glow_shroom", sm, Vector3(bx, by - 0.02, bz), rng, 1.50, 2.90)
					if is_near and mycelial_lights < MAX_MYCELIAL_LIGHTS_PER_CHUNK and rng.randf() < 0.18:
						mycelial_lights += 1
						var lc: Color = Color(0.18, 0.98, 0.90) if sm == "M_shroom_jade" else Color(0.92, 0.38, 1.0)
						lights.append(_spawn_bio_light(holder, Vector3(bx, by + 1.60, bz), lc, rng.randf_range(3.4, 4.4), rng.randf_range(23.0, 28.0), 3.6))
				elif r_m < 0.52:
					# Rich crimson-scarlet exotic jungle flora accents (image_7.png inspiration).
					var cm_k: String = "flower_carpet" if rng.randf() < 0.55 else "broad_leaf"
					_push_foliage(mm_buckets, cm_k, "M_crimson", Vector3(bx, by - 0.02, bz), rng, 1.35, 2.30)
				elif r_m < 0.78:
					var pk_m: String = "fern_bed" if rng.randf() < 0.58 else "broad_leaf"
					_push_foliage(mm_buckets, pk_m, "M_plant", Vector3(bx, by - 0.02, bz), rng, 1.35, 2.35)
				else:
					_push_foliage(mm_buckets, "bush_wide" if rng.randf() < 0.5 else "bush_dome", "M_leaf", Vector3(bx, by - 0.04, bz), rng, 1.35, 2.25)
		else:
			# Region 2 — Frostbound Peaks (frosted alpine ferns, snow-dusted shrubs, glowing frost-cyan ice-lotus)
			if slope >= 0.30 and rng.randf() < 0.30:
				_push_foliage(mm_buckets, "ivy_wall", "G_scrub", Vector3(bx, by + 0.2, bz), rng, 1.30, 2.10)
			else:
				var r_g: float = rng.randf()
				if r_g < 0.28:
					_push_foliage(mm_buckets, "fern_bed" if rng.randf() < 0.55 else "broad_leaf", "G_oasis", Vector3(bx, by - 0.02, bz), rng, 1.30, 2.15)
				elif r_g < 0.54:
					_push_foliage(mm_buckets, "bush_tall" if rng.randf() < 0.55 else "bush_dome", "G_scrub", Vector3(bx, by - 0.04, bz), rng, 1.35, 2.25)
				elif r_g < 0.76:
					_push_foliage(mm_buckets, "flower_carpet", "G_lotus", Vector3(bx, by - 0.01, bz), rng, 1.32, 2.05)
					if is_near and gilded_lights < MAX_GILDED_LIGHTS_PER_CHUNK and rng.randf() < 0.16:
						gilded_lights += 1
						lights.append(_spawn_bio_light(holder, Vector3(bx, by + 1.35, bz), Color(0.56, 0.90, 1.0), rng.randf_range(3.2, 4.2), rng.randf_range(22.0, 26.0), 2.8))
				else:
					_push_foliage(mm_buckets, "tough_grass" if rng.randf() < 0.55 else "aloe", "G_grass" if rng.randf() < 0.55 else "G_aloe", Vector3(bx, by - 0.02, bz), rng, 1.25, 2.05)

	# --- 3. Forageables (tier 0 instant hand-harvestable clusters) ---
	var forage_attempts: int = 12 if is_near else 6
	for _k: int in range(forage_attempts):
		var fx: float = rng.randf_range(origin_x + 5.0, origin_x + CHUNK_SIZE_M - 5.0)
		var fz: float = rng.randf_range(origin_z + 5.0, origin_z + CHUNK_SIZE_M - 5.0)
		var fid: String = "forage_%d_%d_%d" % [coord.x, coord.y, forage_idx]
		forage_idx += 1

		if sqrt(fx * fx + fz * fz) > MAX_WORLD_R:
			continue
		if _is_excluded(fx, fz, 1.8, chunk_excl):
			continue
		if _is_road_blocked(fx, fz):
			continue
		if _is_water(fx, fz):
			continue
		if _sample_slope(fx, fz) > MAX_SLOPE:
			continue
		if _harvested_ids.has(fid):
			continue

		var fbiome: int = _sample_biome(fx, fz)
		var fy: float = _sample_height(fx, fz)
		var fcfg: Dictionary = _pick_forageable(fbiome, fy, rng)
		var fscale: float = rng.randf_range(1.15, 1.65)
		var fyaw: float = rng.randf_range(0.0, TAU)
		var fpos: Vector3 = Vector3(fx, fy - 0.02, fz)
		var fxf: Transform3D = Transform3D(Basis(Vector3.UP, fyaw).scaled(Vector3.ONE * fscale), fpos)

		var fdrops: Array[Dictionary] = _clone_drop_array(fcfg["drops"] as Array)
		var frec: Dictionary = {
			"node_id": fid,
			"species": String(fcfg["species"]),
			"model_id": String(fcfg["mesh_id"]),
			"biome_id": fbiome,
			"mat_key": String(fcfg["mat_key"]),
			"xf": fxf,
			"pos": fpos,
			"scale": Vector3.ONE * fscale,
			"required_tier": Contracts.ToolTier.HAND,
			"hp": 1.0,
			"max_hp": 1.0,
			"drops": fdrops,
			"trunk_radius": 0.65 * fscale,
			"trunk_height": 0.75 * fscale,
			"is_forageable": true,
			"harvested": false,
			"mm_entries": [],
			"collider": null,
			"live_node": null,
		}
		entries[fid] = frec
		_node_to_chunk[fid] = coord

		var fb_key: String = "%s|%s" % [String(fcfg["mesh_id"]), String(fcfg["mat_key"])]
		if not mm_buckets.has(fb_key):
			mm_buckets[fb_key] = {
				"mesh_id": String(fcfg["mesh_id"]),
				"mat_key": String(fcfg["mat_key"]),
				"xfs": [],
				"customs": [],
				"node_ids": [],
			}
		var fb: Dictionary = mm_buckets[fb_key]
		(fb["xfs"] as Array).append(fxf)
		(fb["customs"] as Array).append(Color(rng.randf(), rng.randf(), rng.randf(), 1.0))
		(fb["node_ids"] as Array).append(fid)

		if is_near:
			var fproxy: _HarvestProxy = _spawn_proxy_collider(holder, frec)
			frec["collider"] = fproxy

	# --- 3b. Tier 0 hand-forageable ground starter pickups (twigs, flint, stone) in Region 0 ---
	if is_near:
		var starter_kinds: Array[String] = ["loose_twigs", "loose_flint", "loose_stone"]
		var starter_idx: int = 0
		# Guarantee 12 pickups right near the outer ring of Standing Stones (chunk 0,0) for immediate Tier 0 survival.
		if coord == Vector2i(0, 0):
			for s_i: int in range(12):
				var kind_s: String = starter_kinds[s_i % 3]
				var ang_s: float = (TAU * float(s_i) / 12.0) + 0.14
				var rad_s: float = 13.8 + float(s_i % 3) * 1.4
				var sx_p: float = cos(ang_s) * rad_s
				var sz_p: float = sin(ang_s) * rad_s
				var sy_p: float = _sample_height(sx_p, sz_p)
				var pid_s: String = "pickup_ring_%d" % s_i
				if not _harvested_ids.has(pid_s):
					_register_starter_pickup(holder, entries, mm_buckets, coord, pid_s, kind_s, sx_p, sy_p, sz_p, rng)
		# Scatter additional Tier 0 ground pickups across Region 0 near chunks.
		for p_i: int in range(9):
			var px_s: float = rng.randf_range(origin_x + 5.0, origin_x + CHUNK_SIZE_M - 5.0)
			var pz_s: float = rng.randf_range(origin_z + 5.0, origin_z + CHUNK_SIZE_M - 5.0)
			var pid: String = "pickup_%d_%d_%d" % [coord.x, coord.y, starter_idx]
			starter_idx += 1
			if sqrt(px_s * px_s + pz_s * pz_s) > MAX_WORLD_R:
				continue
			if _sample_biome(px_s, pz_s) != Contracts.BiomeId.HOLLOWS:
				continue
			if _is_excluded(px_s, pz_s, 1.5, chunk_excl) or _is_road_blocked(px_s, pz_s) or _is_water(px_s, pz_s):
				continue
			if _sample_slope(px_s, pz_s) > MAX_SLOPE:
				continue
			if _harvested_ids.has(pid):
				continue
			var py_s: float = _sample_height(px_s, pz_s)
			_register_starter_pickup(holder, entries, mm_buckets, coord, pid, starter_kinds[p_i % 3], px_s, py_s, pz_s, rng)

	# --- 4. Wind-swaying real grass blades (Avatar lush carpet, batched into 3 MultiMeshes) ---
	if is_near:
		var grass_target_tufts: int = 420 if center_biome != Contracts.BiomeId.GILDED else 300
		var grass_attempts: int = 860 if center_biome != Contracts.BiomeId.GILDED else 640
		var grass_placed: int = 0
		for _g: int in range(grass_attempts):
			if grass_placed >= grass_target_tufts:
				break
			var gx: float = rng.randf_range(origin_x + 1.0, origin_x + CHUNK_SIZE_M - 1.0)
			var gz: float = rng.randf_range(origin_z + 1.0, origin_z + CHUNK_SIZE_M - 1.0)
			if sqrt(gx * gx + gz * gz) > MAX_WORLD_R:
				continue
			if _is_excluded(gx, gz, 0.8, chunk_excl):
				continue
			if _is_road_blocked(gx, gz):
				continue
			if _is_water(gx, gz):
				continue
			if _sample_slope(gx, gz) > MAX_SLOPE:
				continue
			var gbiome: int = _sample_biome(gx, gz)
			var gy: float = _sample_height(gx, gz)
			var gs: float = rng.randf_range(0.60, 1.08)
			var gxf: Transform3D = Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(gs * 1.42, gs * 0.96, gs * 1.42)),
				Vector3(gx, gy - 0.02, gz)
			)
			if not grass_buckets.has(gbiome):
				grass_buckets[gbiome] = [[], [], []]
			var var_idx: int = rng.randi() % 3
			((grass_buckets[gbiome] as Array)[var_idx] as Array).append(gxf)
			grass_placed += 1

	# --- 4b. Volumetric canopy light shafts (3 SpotLight3D per near chunk) ---
	if is_near:
		for s_i: int in range(3):
			var sx_l: float = rng.randf_range(origin_x + 22.0, origin_x + CHUNK_SIZE_M - 22.0)
			var sz_l: float = rng.randf_range(origin_z + 22.0, origin_z + CHUNK_SIZE_M - 22.0)
			var s_biome: int = _sample_biome(sx_l, sz_l)
			var sy_g: float = _sample_height(sx_l, sz_l)
			var s_col: Color = Color(1.0, 0.94, 0.72) if s_i % 2 == 0 else Color(0.54, 0.90, 1.0)
			if s_biome == Contracts.BiomeId.MYCELIAL:
				s_col = Color(0.24, 0.98, 0.86)
			elif s_biome == Contracts.BiomeId.GILDED:
				s_col = Color(0.68, 0.88, 1.0)
			var spot: SpotLight3D = _spawn_canopy_shaft(holder, Vector3(sx_l, sy_g + 34.0, sz_l), s_col, rng)
			lights.append(spot)

	# --- 5. Emit MultiMeshInstance3D batches ---
	var chunk_instances: int = 0
	var chunk_draws: int = 0
	var chunk_trees: int = 0
	var chunk_forage: int = 0

	for rec_v: Variant in entries.values():
		var e: Dictionary = rec_v
		if bool(e["is_forageable"]):
			chunk_forage += 1
		else:
			chunk_trees += 1

	# Tree MultiMeshes (wood + leaves near, far LOD past TREE_LOD_DIST or far chunks; old_tree keeps wood+leaves with no far pop-out)
	for tb_key: String in tree_buckets:
		var tb: Dictionary = tree_buckets[tb_key]
		var model_id: String = String(tb["model_id"])
		var biome_id: int = int(tb["biome_id"])
		var species: String = String(tb["species"])
		var items: Array = tb["items"]
		if items.is_empty():
			continue
		var parts: Dictionary = _load_tree_parts(model_id)
		var wood_mat: ShaderMaterial = _get_pine_bark_material() if model_id == "highland_pine" else _get_bark_material(species)
		var leaf_mat: ShaderMaterial = null if model_id == "highland_pine" else _get_tree_leaf_material(biome_id)
		var has_far: bool = parts.has("far")

		if parts.has("wood") and parts.has("leaves") and (is_near or not has_far):
			var lod_end: float = TREE_LOD_DIST if (is_near and has_far) else 0.0
			var wood_mm: MultiMesh = _create_tree_multimesh(holder, "TreeW_%s_%d_%d" % [model_id, coord.x, coord.y], parts["wood"] as Mesh, items, wood_mat, true, 0.0, lod_end, entries)
			var leaf_mm: MultiMesh = _create_tree_multimesh(holder, "TreeL_%s_%d_%d" % [model_id, coord.x, coord.y], parts["leaves"] as Mesh, items, leaf_mat, false, 0.0, lod_end, entries)
			if wood_mm != null:
				chunk_draws += 1
				chunk_instances += items.size()
			if leaf_mm != null:
				chunk_draws += 1
		if has_far:
			var far_mesh: Mesh = _get_far_tree_mesh(model_id, biome_id, parts["far"] as Mesh, wood_mat, leaf_mat)
			var range_begin: float = TREE_LOD_DIST if is_near else 0.0
			var far_mm: MultiMesh = _create_tree_multimesh(holder, "TreeF_%s_%d_%d" % [model_id, coord.x, coord.y], far_mesh, items, null, false, range_begin, 0.0, entries)
			if far_mm != null:
				chunk_draws += 1
				if not is_near:
					chunk_instances += items.size()

	# Foliage & forageable MultiMeshes
	for fb_key: String in mm_buckets:
		var fb: Dictionary = mm_buckets[fb_key]
		var mesh_id: String = String(fb["mesh_id"])
		var mat_key: String = String(fb["mat_key"])
		var xfs: Array = fb["xfs"]
		var customs: Array = fb["customs"]
		var nids: Array = fb["node_ids"]
		if xfs.is_empty():
			continue
		var mesh: Mesh = _load_foliage_mesh(mesh_id)
		if mesh == null:
			continue
		var mat: ShaderMaterial = _get_foliage_material(mat_key)
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for i: int in range(xfs.size()):
			mm.set_instance_transform(i, xfs[i] as Transform3D)
			mm.set_instance_custom_data(i, customs[i] as Color)
			var nid: String = String(nids[i])
			if not nid.is_empty() and entries.has(nid):
				var entry_ref: Dictionary = entries[nid]
				(entry_ref["mm_entries"] as Array).append({"mm": mm, "idx": i})
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "Fol_%s_%s_%d_%d" % [mesh_id, mat_key, coord.x, coord.y]
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 1.2
		mmi.visibility_range_end = _vis_end_for_mesh(mesh_id)
		holder.add_child(mmi)
		chunk_draws += 1
		chunk_instances += xfs.size()

	# Real bent grass tufts (near chunks)
	if is_near:
		var tufts: Array[ArrayMesh] = _ensure_grass_tufts()
		for gbiome_v: Variant in grass_buckets:
			var gbiome: int = int(gbiome_v)
			var lists: Array = grass_buckets[gbiome]
			var gmat: ShaderMaterial = _get_grass_material(gbiome)
			for t_idx: int in range(3):
				var gxfs: Array = lists[t_idx]
				if gxfs.is_empty():
					continue
				var gmm: MultiMesh = MultiMesh.new()
				gmm.transform_format = MultiMesh.TRANSFORM_3D
				gmm.mesh = tufts[t_idx]
				gmm.instance_count = gxfs.size()
				for i: int in range(gxfs.size()):
					gmm.set_instance_transform(i, gxfs[i] as Transform3D)
				var gmmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
				gmmi.name = "Grass_B%d_T%d_%d_%d" % [gbiome, t_idx, coord.x, coord.y]
				gmmi.multimesh = gmm
				gmmi.material_override = gmat
				gmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				gmmi.extra_cull_margin = 0.8
				gmmi.visibility_range_end = VIS_GRASS
				holder.add_child(gmmi)
				chunk_draws += 1
				chunk_instances += gxfs.size()

		# Single-draw-call floating bioluminescent firefly / spore motes (Slime-Style anime_cel)
		var ff_mm: MultiMesh = MultiMesh.new()
		ff_mm.transform_format = MultiMesh.TRANSFORM_3D
		ff_mm.mesh = _ensure_firefly_mesh()
		ff_mm.instance_count = FIREFLY_MOTES_PER_CHUNK
		for f_i: int in range(FIREFLY_MOTES_PER_CHUNK):
			var mx: float = rng.randf_range(origin_x + 2.0, origin_x + CHUNK_SIZE_M - 2.0)
			var mz: float = rng.randf_range(origin_z + 2.0, origin_z + CHUNK_SIZE_M - 2.0)
			var my: float = _sample_height(mx, mz) + rng.randf_range(0.8, 16.0)
			var msc: float = rng.randf_range(0.035, 0.068)
			var mxf: Transform3D = Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0.0)).scaled(Vector3(msc, msc * 1.45, msc)), Vector3(mx, my, mz))
			ff_mm.set_instance_transform(f_i, mxf)
		var ff_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		ff_mmi.name = "Fireflies_%d_%d" % [coord.x, coord.y]
		ff_mmi.multimesh = ff_mm
		ff_mmi.material_override = _get_firefly_material(center_biome)
		ff_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ff_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		ff_mmi.visibility_range_end = VIS_LOW
		holder.add_child(ff_mmi)
		chunk_draws += 1
		chunk_instances += FIREFLY_MOTES_PER_CHUNK

	_chunk_records[coord] = {
		"holder": holder,
		"entries": entries,
		"lights": lights,
		"instances": chunk_instances,
		"draw_calls": chunk_draws,
		"trees": chunk_trees,
		"forageables": chunk_forage,
		"is_near": is_near,
		"origin_x": origin_x,
		"origin_z": origin_z,
	}
	_total_instances += chunk_instances
	_total_draw_calls += chunk_draws
	_total_trees += chunk_trees
	_total_forageables += chunk_forage
	_total_lights += lights.size()


func clear_chunk(coord: Vector2i) -> void:
	if not _chunk_records.has(coord):
		return
	var rec: Dictionary = _chunk_records[coord]
	var lights: Array = rec["lights"]
	for lv: Variant in lights:
		var lt: Light3D = lv as Light3D
		if lt != null and is_instance_valid(lt):
			if _light_budget != null and _light_budget.has_method("unregister_light"):
				_light_budget.call("unregister_light", lt)
	var entries: Dictionary = rec["entries"]
	for nid: String in entries:
		var entry: Dictionary = entries[nid]
		var live: HarvestableTree = entry.get("live_node", null) as HarvestableTree
		if live != null and is_instance_valid(live):
			live.queue_free()
		_node_to_chunk.erase(nid)
	var holder: Node3D = rec.get("holder", null) as Node3D
	if holder != null and is_instance_valid(holder):
		holder.queue_free()
	_total_instances = maxi(0, _total_instances - int(rec["instances"]))
	_total_draw_calls = maxi(0, _total_draw_calls - int(rec["draw_calls"]))
	_total_trees = maxi(0, _total_trees - int(rec["trees"]))
	_total_forageables = maxi(0, _total_forageables - int(rec["forageables"]))
	_total_lights = maxi(0, _total_lights - lights.size())
	_chunk_records.erase(coord)


func clear_all() -> void:
	var coords: Array = _chunk_records.keys().duplicate()
	for cv: Variant in coords:
		clear_chunk(cv as Vector2i)


func mark_harvested(node_id: String) -> void:
	if node_id.is_empty():
		return
	_harvested_ids[node_id] = true
	if not _node_to_chunk.has(node_id):
		return
	var coord: Vector2i = _node_to_chunk[node_id]
	if not _chunk_records.has(coord):
		return
	var entries: Dictionary = _chunk_records[coord]["entries"]
	if not entries.has(node_id):
		return
	var entry: Dictionary = entries[node_id]
	if bool(entry["harvested"]):
		return
	entry["harvested"] = true
	_hide_entry_multimesh(entry)
	var proxy: StaticBody3D = entry.get("collider", null) as StaticBody3D
	if proxy != null and is_instance_valid(proxy):
		proxy.queue_free()
		entry["collider"] = null
	var live: HarvestableTree = entry.get("live_node", null) as HarvestableTree
	if live != null and is_instance_valid(live) and not live.is_fallen:
		live.is_fallen = true
		live.queue_free()
		entry["live_node"] = null


func is_harvested(node_id: String) -> bool:
	return _harvested_ids.has(node_id)


func get_harvested_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in _harvested_ids.keys():
		out.append(String(k))
	return out


func set_harvested_ids(ids: Array) -> void:
	_harvested_ids.clear()
	for id_v: Variant in ids:
		var nid: String = String(id_v)
		if not nid.is_empty():
			mark_harvested(nid)


func add_build_exclusion(pos: Vector3, radius: float) -> void:
	var rad: float = maxf(0.5, radius)
	_build_exclusions.append({"pos": pos, "radius": rad})
	var rad_sq: float = rad * rad
	# Hide any already-loaded harvestable nodes overlapping the new build footprint.
	for coord_v: Variant in _chunk_records:
		var crec: Dictionary = _chunk_records[coord_v]
		var ox: float = float(crec["origin_x"])
		var oz: float = float(crec["origin_z"])
		if pos.x + rad < ox or pos.x - rad > ox + CHUNK_SIZE_M:
			continue
		if pos.z + rad < oz or pos.z - rad > oz + CHUNK_SIZE_M:
			continue
		var entries: Dictionary = crec["entries"]
		for nid: String in entries:
			var entry: Dictionary = entries[nid]
			if bool(entry["harvested"]):
				continue
			var ep: Vector3 = entry["pos"]
			var dx: float = ep.x - pos.x
			var dz: float = ep.z - pos.z
			if dx * dx + dz * dz <= rad_sq:
				mark_harvested(nid)


func find_harvestable_near(world_pos: Vector3, radius: float) -> Dictionary:
	var best_dist_sq: float = maxf(0.01, radius * radius)
	var best: Dictionary = {}
	for coord_v: Variant in _chunk_records:
		var crec: Dictionary = _chunk_records[coord_v]
		var ox: float = float(crec["origin_x"])
		var oz: float = float(crec["origin_z"])
		if world_pos.x + radius < ox or world_pos.x - radius > ox + CHUNK_SIZE_M:
			continue
		if world_pos.z + radius < oz or world_pos.z - radius > oz + CHUNK_SIZE_M:
			continue
		var entries: Dictionary = crec["entries"]
		for nid: String in entries:
			if _harvested_ids.has(nid):
				continue
			var entry: Dictionary = entries[nid]
			if bool(entry["harvested"]):
				continue
			var live: HarvestableTree = entry.get("live_node", null) as HarvestableTree
			if live != null and is_instance_valid(live) and live.is_fallen:
				continue
			var ep: Vector3 = entry["pos"]
			var dx: float = ep.x - world_pos.x
			var dy: float = ep.y - world_pos.y
			var dz: float = ep.z - world_pos.z
			var d_sq: float = dx * dx + dy * dy + dz * dz
			if d_sq <= best_dist_sq:
				best_dist_sq = d_sq
				best = {
					"node_id": nid,
					"species": String(entry["species"]),
					"model_id": String(entry["model_id"]),
					"biome_id": int(entry["biome_id"]),
					"pos": ep,
					"distance": sqrt(d_sq),
					"required_tier": int(entry["required_tier"]),
					"is_forageable": bool(entry["is_forageable"]),
					"drops": _clone_drop_array(entry["drops"] as Array),
					"live_node": live,
				}
	return best


func hit_tree_at(node_id: String, damage_packet: Dictionary) -> Dictionary:
	if _harvested_ids.has(node_id) or not _node_to_chunk.has(node_id):
		return {"hit": false, "blocked_tier": false, "felled": false, "drops": [], "node_id": node_id}
	var coord: Vector2i = _node_to_chunk[node_id]
	if not _chunk_records.has(coord):
		return {"hit": false, "blocked_tier": false, "felled": false, "drops": [], "node_id": node_id}
	var crec: Dictionary = _chunk_records[coord]
	var entries: Dictionary = crec["entries"]
	if not entries.has(node_id):
		return {"hit": false, "blocked_tier": false, "felled": false, "drops": [], "node_id": node_id}
	var entry: Dictionary = entries[node_id]
	if bool(entry["harvested"]):
		return {"hit": false, "blocked_tier": false, "felled": false, "drops": [], "node_id": node_id}

	var existing: HarvestableTree = entry.get("live_node", null) as HarvestableTree
	if existing != null and is_instance_valid(existing):
		return existing.apply_hit(damage_packet)

	# Reject under-tiered hits without spending memory instantiating a live tree node.
	var req_tier: int = int(entry["required_tier"])
	var tool_tier: int = int(damage_packet.get("tool_tier", Contracts.ToolTier.HAND))
	if not bool(entry["is_forageable"]) and tool_tier < req_tier:
		return {
			"hit": false,
			"blocked_tier": true,
			"felled": false,
			"drops": [],
			"hp": float(entry["hp"]),
			"max_hp": float(entry["max_hp"]),
			"node_id": node_id,
			"required_tier": req_tier,
			"message": "Requires Tier %d Axe" % req_tier,
		}

	var live: HarvestableTree = _convert_to_live_tree(crec, entry)
	return live.apply_hit(damage_packet)


func interact_at(node_id: String, player: Node = null) -> Dictionary:
	if _harvested_ids.has(node_id) or not _node_to_chunk.has(node_id):
		return {"ok": false, "harvested": false, "drops": [], "node_id": node_id}
	var coord: Vector2i = _node_to_chunk[node_id]
	if not _chunk_records.has(coord):
		return {"ok": false, "harvested": false, "drops": [], "node_id": node_id}
	var crec: Dictionary = _chunk_records[coord]
	var entries: Dictionary = crec["entries"]
	if not entries.has(node_id):
		return {"ok": false, "harvested": false, "drops": [], "node_id": node_id}
	var entry: Dictionary = entries[node_id]
	if bool(entry["harvested"]):
		return {"ok": false, "harvested": false, "drops": [], "node_id": node_id}
	if not bool(entry["is_forageable"]):
		return {
			"ok": false,
			"harvested": false,
			"drops": [],
			"node_id": node_id,
			"required_tier": int(entry["required_tier"]),
			"message": "Requires Tier %d Axe" % int(entry["required_tier"]),
		}
	var live: HarvestableTree = entry.get("live_node", null) as HarvestableTree
	if live == null or not is_instance_valid(live):
		live = _convert_to_live_tree(crec, entry)
	return live.interact(player)


func get_stats() -> Dictionary:
	return {
		"instances": _total_instances,
		"chunks": _chunk_records.size(),
		"draw_calls": _total_draw_calls,
		"trees": _total_trees,
		"forageables": _total_forageables,
		"lights": _total_lights,
		"harvested": _harvested_ids.size(),
	}


func get_light_emitters(coord: Vector2i) -> Array[Light3D]:
	var out: Array[Light3D] = []
	if not _chunk_records.has(coord):
		return out
	var lights: Array = _chunk_records[coord]["lights"]
	for lv: Variant in lights:
		var lt: Light3D = lv as Light3D
		if lt != null and is_instance_valid(lt):
			out.append(lt)
	return out


func get_chunk_trees(coord: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _chunk_records.has(coord):
		return out
	var entries: Dictionary = _chunk_records[coord]["entries"]
	for nid: String in entries:
		var e: Dictionary = entries[nid]
		if not bool(e["is_forageable"]):
			out.append({
				"node_id": nid,
				"species": String(e["species"]),
				"model_id": String(e["model_id"]),
				"biome_id": int(e["biome_id"]),
				"pos": e["pos"],
				"required_tier": int(e["required_tier"]),
				"harvested": bool(e["harvested"]),
			})
	return out


# ------------------------------------------------------------------ On-demand conversion ----

func _convert_to_live_tree(crec: Dictionary, entry: Dictionary) -> HarvestableTree:
	_hide_entry_multimesh(entry)
	var proxy: StaticBody3D = entry.get("collider", null) as StaticBody3D
	if proxy != null and is_instance_valid(proxy):
		proxy.queue_free()
		entry["collider"] = null

	var live: HarvestableTree = HarvestableTree.new()
	var xf: Transform3D = entry["xf"]
	var rot_only: Basis = xf.basis.orthonormalized()
	live.transform = Transform3D(rot_only, xf.origin)
	live.configure({
		"node_id": String(entry["node_id"]),
		"species": String(entry["species"]),
		"model_id": String(entry["model_id"]),
		"biome_id": int(entry["biome_id"]),
		"required_tier": int(entry["required_tier"]),
		"hp": float(entry["hp"]),
		"max_hp": float(entry["max_hp"]),
		"drops": entry["drops"],
		"trunk_radius": float(entry["trunk_radius"]),
		"trunk_height": float(entry["trunk_height"]),
		"is_forageable": bool(entry["is_forageable"]),
	})
	live.felled_callback = _on_live_tree_felled

	var holder: Node3D = crec.get("holder", null) as Node3D
	if holder != null and is_instance_valid(holder):
		holder.add_child(live)
	else:
		add_child(live)

	var vscale: Vector3 = entry["scale"]
	if bool(entry["is_forageable"]):
		var fmesh: Mesh = _load_foliage_mesh(String(entry["model_id"]))
		var fmat: ShaderMaterial = _get_foliage_material(String(entry.get("mat_key", "H_berry")))
		live.setup_forage_visual(fmesh, fmat, vscale)
	else:
		var model_id: String = String(entry["model_id"])
		var parts: Dictionary = _load_tree_parts(model_id)
		var wmat: ShaderMaterial = _get_pine_bark_material() if model_id == "highland_pine" else _get_bark_material(String(entry["species"]))
		var lmat: ShaderMaterial = null if model_id == "highland_pine" else _get_tree_leaf_material(int(entry["biome_id"]))
		live.setup_tree_visuals(parts.get("wood", null) as Mesh, parts.get("leaves", null) as Mesh, wmat, lmat, vscale)

	entry["live_node"] = live
	tree_converted.emit(live.node_id, live)
	return live


func _on_live_tree_felled(node_id: String, drops: Array, world_pos: Vector3) -> void:
	_harvested_ids[node_id] = true
	if _node_to_chunk.has(node_id):
		var coord: Vector2i = _node_to_chunk[node_id]
		if _chunk_records.has(coord):
			var entries: Dictionary = _chunk_records[coord]["entries"]
			if entries.has(node_id):
				var entry: Dictionary = entries[node_id]
				entry["harvested"] = true
				_hide_entry_multimesh(entry)
				var proxy: StaticBody3D = entry.get("collider", null) as StaticBody3D
				if proxy != null and is_instance_valid(proxy):
					proxy.queue_free()
					entry["collider"] = null
	node_harvested.emit(node_id, drops, world_pos)


func _hide_entry_multimesh(entry: Dictionary) -> void:
	var slots: Array = entry.get("mm_entries", [])
	var pos: Vector3 = entry.get("pos", Vector3.ZERO)
	var hidden_xf: Transform3D = Transform3D(Basis.from_scale(Vector3.ZERO), pos)
	for slot_v: Variant in slots:
		if slot_v is Dictionary:
			var slot: Dictionary = slot_v
			var mm: MultiMesh = slot.get("mm", null) as MultiMesh
			var idx: int = int(slot.get("idx", -1))
			if mm != null and idx >= 0 and idx < mm.instance_count:
				mm.set_instance_transform(idx, hidden_xf)


# ------------------------------------------------------------------ Helpers & MultiMesh ----

func _spawn_proxy_collider(holder: Node3D, entry: Dictionary) -> _HarvestProxy:
	var proxy: _HarvestProxy = _HarvestProxy.new()
	proxy.name = "Proxy_" + String(entry["node_id"])
	proxy.owner_gen = self
	proxy.node_id = String(entry["node_id"])
	proxy.is_forageable = bool(entry["is_forageable"])
	proxy.collision_layer = 1
	proxy.collision_mask = 0
	proxy.position = entry["pos"]
	proxy.add_to_group(Contracts.GRP_HARVEST)
	if proxy.is_forageable:
		proxy.add_to_group(Contracts.GRP_INTERACT)
	proxy.set_meta(&"harvest_node_id", proxy.node_id)
	proxy.set_meta(&"species", String(entry["species"]))
	proxy.set_meta(&"required_tier", int(entry["required_tier"]))
	var cs: CollisionShape3D = CollisionShape3D.new()
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = float(entry["trunk_radius"])
	cyl.height = float(entry["trunk_height"])
	cs.shape = cyl
	cs.position = Vector3(0.0, cyl.height * 0.5, 0.0)
	proxy.add_child(cs)
	holder.add_child(proxy)
	return proxy


func _spawn_bio_light(
	holder: Node3D,
	pos: Vector3,
	color: Color,
	energy: float = 3.6,
	omni_range: float = 24.0,
	fog_energy: float = 3.2
) -> OmniLight3D:
	var lt: OmniLight3D = OmniLight3D.new()
	lt.name = "BioShroomLight"
	lt.position = pos
	lt.light_color = color
	lt.light_energy = energy
	lt.omni_range = omni_range
	lt.omni_attenuation = 1.15
	lt.light_volumetric_fog_energy = fog_energy
	lt.shadow_enabled = false
	lt.distance_fade_enabled = true
	lt.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	lt.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	holder.add_child(lt)
	if _light_budget != null and _light_budget.has_method("register_light"):
		_light_budget.call("register_light", lt, 0, false)
	return lt


func _spawn_canopy_shaft(
	holder: Node3D,
	pos: Vector3,
	color: Color,
	rng: RandomNumberGenerator
) -> SpotLight3D:
	var spot: SpotLight3D = SpotLight3D.new()
	spot.name = "VaultCanopyShaft"
	spot.position = pos
	# Aim downward with subtle diagonal slant like bioluminescent shafts filtering through giant canopy crowns.
	spot.rotation_degrees = Vector3(
		rng.randf_range(-82.0, -68.0),
		rng.randf_range(0.0, 360.0),
		0.0
	)
	spot.light_color = color
	spot.light_energy = 6.5
	spot.spot_range = 52.0
	spot.spot_angle = 28.0
	spot.spot_attenuation = 0.85
	spot.light_volumetric_fog_energy = 6.0
	spot.shadow_enabled = false
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	spot.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	holder.add_child(spot)
	if _light_budget != null and _light_budget.has_method("register_light"):
		_light_budget.call("register_light", spot, 1, false)
	return spot


func _create_tree_multimesh(
	holder: Node3D,
	node_name: String,
	mesh: Mesh,
	items: Array,
	mat: Material,
	cast_shadow: bool,
	range_begin: float,
	range_end: float,
	entries: Dictionary
) -> MultiMesh:
	if mesh == null or items.is_empty():
		return null
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i: int in range(items.size()):
		var item: Dictionary = items[i]
		mm.set_instance_transform(i, item["xf"] as Transform3D)
		mm.set_instance_custom_data(i, Color(fposmod(float(i) * 0.37, 1.0), fposmod(float(i) * 0.61, 1.0), 0.5, 1.0))
		var nid: String = String(item["node_id"])
		if entries.has(nid):
			var e: Dictionary = entries[nid]
			(e["mm_entries"] as Array).append({"mm": mm, "idx": i})
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	if mat != null:
		mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 1.5
	if range_begin > 0.0:
		mmi.visibility_range_begin = range_begin
		mmi.visibility_range_begin_margin = TREE_LOD_MARGIN
	if range_end > 0.0:
		mmi.visibility_range_end = range_end
		mmi.visibility_range_end_margin = TREE_LOD_MARGIN
	holder.add_child(mmi)
	return mm


func _push_foliage(
	buckets: Dictionary,
	mesh_id: String,
	mat_key: String,
	pos: Vector3,
	rng: RandomNumberGenerator,
	sc_min: float,
	sc_max: float
) -> void:
	var sc: float = rng.randf_range(sc_min, sc_max)
	var sy: float = sc * rng.randf_range(0.88, 1.14)
	var yaw: float = rng.randf_range(0.0, TAU)
	var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rng.randf_range(-0.05, 0.05)) * Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05))
	var xf: Transform3D = Transform3D(b.scaled(Vector3(sc, sy, sc)), pos)
	var key: String = "%s|%s" % [mesh_id, mat_key]
	if not buckets.has(key):
		buckets[key] = {"mesh_id": mesh_id, "mat_key": mat_key, "xfs": [], "customs": [], "node_ids": []}
	var rec: Dictionary = buckets[key]
	(rec["xfs"] as Array).append(xf)
	(rec["customs"] as Array).append(Color(rng.randf(), rng.randf(), rng.randf(), 1.0))
	(rec["node_ids"] as Array).append("")


func _pick_tree_species(biome_id: int, rng: RandomNumberGenerator) -> String:
	match biome_id:
		Contracts.BiomeId.MYCELIAL:
			return "gnarl"
		Contracts.BiomeId.GILDED:
			return "acacia"
		_:
			var r: float = rng.randf()
			if r < 0.52:
				return "oak"
			if r < 0.85:
				return "ash"
			if r < 0.93:
				return "sapling"
			return "shrub"


func _pick_forageable(biome_id: int, y: float, rng: RandomNumberGenerator) -> Dictionary:
	match biome_id:
		Contracts.BiomeId.MYCELIAL:
			if rng.randf() < 0.55:
				return {
					"species": "jade_cap",
					"mesh_id": "glow_shroom",
					"mat_key": "M_shroom_jade",
					"drops": [{"item_id": "jade_cap", "count": 2}, {"item_id": "luminous_spore", "count": 1}],
				}
			return {
				"species": "rose_cap",
				"mesh_id": "glow_shroom",
				"mat_key": "M_shroom_rose",
				"drops": [{"item_id": "rose_cap", "count": 2}, {"item_id": "luminous_spore", "count": 1}],
			}
		Contracts.BiomeId.GILDED:
			if y < 24.0 or rng.randf() < 0.65:
				return {
					"species": "golden_lotus",
					"mesh_id": "lily_pad",
					"mat_key": "G_lotus",
					"drops": [{"item_id": "golden_lotus", "count": 1}, {"item_id": "gilded_grain", "count": 1}],
				}
			return {
				"species": "golden_lotus",
				"mesh_id": "aloe",
				"mat_key": "G_aloe",
				"drops": [{"item_id": "golden_lotus", "count": 1}, {"item_id": "fiber", "count": 2}],
			}
		_:
			if rng.randf() < 0.58:
				return {
					"species": "wild_berries",
					"mesh_id": "flower_carpet",
					"mat_key": "H_berry",
					"drops": [{"item_id": "wild_berries", "count": 2}, {"item_id": "fiber", "count": 1}],
				}
			return {
				"species": "cave_shroom",
				"mesh_id": "glow_shroom",
				"mat_key": "H_cave_shroom",
				"drops": [{"item_id": "cave_shroom", "count": 2}, {"item_id": "hollow_moss", "count": 1}],
			}


func _shore_mat(biome_id: int) -> String:
	match biome_id:
		Contracts.BiomeId.MYCELIAL:
			return "M_water"
		Contracts.BiomeId.GILDED:
			return "G_oasis"
		_:
			return "H_water"


func _lily_mat(biome_id: int) -> String:
	match biome_id:
		Contracts.BiomeId.MYCELIAL:
			return "M_lily"
		Contracts.BiomeId.GILDED:
			return "G_lotus"
		_:
			return "H_lily"


func _vis_end_for_mesh(mesh_id: String) -> float:
	if mesh_id in ["bush_dome", "bush_wide", "bush_tall", "hedge_low", "ivy_wall", "vine_hang", "desert_scrub", "palm_seedling", "papyrus"]:
		return VIS_BIG
	if mesh_id in ["flower_carpet", "glow_shroom", "lily_pad", "tough_grass", "loose_twigs", "loose_flint", "loose_stone"]:
		return VIS_LOW
	return VIS_MID


func _register_starter_pickup(
	holder: Node3D,
	entries: Dictionary,
	mm_buckets: Dictionary,
	coord: Vector2i,
	node_id: String,
	kind: String,
	px: float,
	py: float,
	pz: float,
	rng: RandomNumberGenerator
) -> void:
	var item_id: String = "twigs"
	var mat_key: String = "P_twigs"
	var pscale: float = rng.randf_range(0.95, 1.25)
	var y_off: float = 0.03
	if kind == "loose_flint":
		item_id = "flint"
		mat_key = "P_flint"
		pscale = rng.randf_range(0.42, 0.56)
		y_off = 0.14
	elif kind == "loose_stone":
		item_id = "stone"
		mat_key = "P_stone"
		pscale = rng.randf_range(0.28, 0.38)
		y_off = 0.04
	var pyaw: float = rng.randf_range(0.0, TAU)
	var ppos := Vector3(px, py + y_off, pz)
	var pxf := Transform3D(Basis(Vector3.UP, pyaw).scaled(Vector3.ONE * pscale), ppos)
	var drops: Array[Dictionary] = [{"item_id": item_id, "count": 2}]
	var rec: Dictionary = {
		"node_id": node_id,
		"species": kind,
		"model_id": kind,
		"biome_id": Contracts.BiomeId.HOLLOWS,
		"mat_key": mat_key,
		"xf": pxf,
		"pos": ppos,
		"scale": Vector3.ONE * pscale,
		"required_tier": Contracts.ToolTier.HAND,
		"hp": 1.0,
		"max_hp": 1.0,
		"drops": drops,
		"trunk_radius": 0.62,
		"trunk_height": 0.72,
		"is_forageable": true,
		"harvested": false,
		"mm_entries": [],
		"collider": null,
		"live_node": null,
	}
	entries[node_id] = rec
	_node_to_chunk[node_id] = coord

	var bk: String = "%s|%s" % [kind, mat_key]
	if not mm_buckets.has(bk):
		mm_buckets[bk] = {
			"mesh_id": kind,
			"mat_key": mat_key,
			"xfs": [],
			"customs": [],
			"node_ids": [],
		}
	var bucket: Dictionary = mm_buckets[bk]
	(bucket["xfs"] as Array).append(pxf)
	(bucket["customs"] as Array).append(Color(rng.randf(), rng.randf(), rng.randf(), 1.0))
	(bucket["node_ids"] as Array).append(node_id)
	var proxy: _HarvestProxy = _spawn_proxy_collider(holder, rec)
	rec["collider"] = proxy


# ------------------------------------------------------------------ Exclusions & Terrain ----

func _gather_chunk_exclusions(origin_x: float, origin_z: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var max_x: float = origin_x + CHUNK_SIZE_M
	var max_z: float = origin_z + CHUNK_SIZE_M
	for entry: Dictionary in _exclusions:
		var p: Vector3 = entry.get("pos", Vector3.ZERO)
		var r: float = float(entry.get("radius", 0.0)) + 4.0
		if p.x + r < origin_x or p.x - r > max_x:
			continue
		if p.z + r < origin_z or p.z - r > max_z:
			continue
		out.append(entry)
	for entry: Dictionary in _build_exclusions:
		var p: Vector3 = entry.get("pos", Vector3.ZERO)
		var r: float = float(entry.get("radius", 0.0)) + 4.0
		if p.x + r < origin_x or p.x - r > max_x:
			continue
		if p.z + r < origin_z or p.z - r > max_z:
			continue
		out.append(entry)
	return out


func _is_excluded(x: float, z: float, pad: float, chunk_excl: Array[Dictionary]) -> bool:
	for entry: Dictionary in chunk_excl:
		var p: Vector3 = entry.get("pos", Vector3.ZERO)
		var r: float = float(entry.get("radius", 0.0)) + pad
		var dx: float = x - p.x
		var dz: float = z - p.z
		if dx * dx + dz * dz <= r * r:
			return true
	return false


func _too_close_2d(x: float, z: float, pts: Array[Vector2], min_dist: float) -> bool:
	var md_sq: float = min_dist * min_dist
	for p: Vector2 in pts:
		var dx: float = x - p.x
		var dz: float = z - p.y
		if dx * dx + dz * dz < md_sq:
			return true
	return false


func _tree_embed_y(x: float, z: float, sc: float) -> float:
	var low: float = _sample_height(x, z)
	var sample_r: float = minf(2.2, 0.85 * sc)
	low = minf(low, _sample_height(x + sample_r, z))
	low = minf(low, _sample_height(x - sample_r, z))
	low = minf(low, _sample_height(x, z + sample_r))
	low = minf(low, _sample_height(x, z - sample_r))
	return low - 0.12 * minf(sc, 1.9)


func _sample_height(x: float, z: float) -> float:
	if _world_gen != null and _world_gen.has_method("sample_height"):
		return float(_world_gen.call("sample_height", x, z))
	return 0.0


func _sample_slope(x: float, z: float) -> float:
	if _world_gen != null and _world_gen.has_method("sample_slope"):
		return float(_world_gen.call("sample_slope", x, z))
	return 0.0


func _sample_biome(x: float, z: float) -> int:
	if _world_gen != null and _world_gen.has_method("sample_biome"):
		return int(_world_gen.call("sample_biome", x, z))
	return Contracts.BiomeId.HOLLOWS


func _is_road_blocked(x: float, z: float) -> bool:
	if _world_gen != null and _world_gen.has_method("is_road"):
		return float(_world_gen.call("is_road", x, z)) > MAX_ROAD_WEIGHT
	return false


func _is_water(x: float, z: float) -> bool:
	if _world_gen != null and _world_gen.has_method("is_water"):
		return bool(_world_gen.call("is_water", x, z))
	return false


func _get_water_level(biome_id: int) -> float:
	if _world_gen != null and _world_gen.has_method("get_water_level"):
		return float(_world_gen.call("get_water_level", biome_id))
	return -100.0


func _clone_drop_array(src: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d_v: Variant in src:
		if d_v is Dictionary:
			var d: Dictionary = d_v
			out.append({
				"item_id": String(d.get("item_id", "wood")),
				"count": maxi(1, int(d.get("count", 1))),
			})
	return out


# ------------------------------------------------------------------ Mesh & Material loaders ----

func _load_tree_parts(model_id: String) -> Dictionary:
	if _tree_mesh_cache.has(model_id):
		return _tree_mesh_cache[model_id] as Dictionary
	var raw_parts: Dictionary = {}
	var path: String = HIGHLAND_PINE_GLB if model_id == "highland_pine" else (TREE_MODEL_DIR + model_id + ".glb")
	var root: Node = _instantiate_glb(path)
	if root != null:
		_collect_named_meshes(root, raw_parts)
		root.free()
	else:
		push_warning("FoliageGenerator: missing tree GLB %s" % path)
	var parts: Dictionary = raw_parts.duplicate()
	if model_id == "highland_pine":
		for k: String in raw_parts:
			var kl: String = k.to_lower()
			if kl.contains("trunk") or kl.contains("bark") or kl.contains("wood"):
				parts["wood"] = raw_parts[k]
			elif kl.contains("needle") or kl.contains("leaf") or kl.contains("canopy"):
				parts["leaves"] = _build_highland_pine_foliage_mesh(raw_parts[k] as Mesh)
		_tree_mesh_cache[model_id] = parts
		return parts
	# Case-insensitive fallback mapping (trunk/bark -> wood, leaf/canopy/crown -> leaves, lod -> far).
	if not parts.has("wood"):
		for k: String in raw_parts:
			var kl: String = k.to_lower()
			if kl == "wood" or kl.contains("trunk") or kl.contains("bark") or kl.contains("stem"):
				parts["wood"] = raw_parts[k]
				break
	if not parts.has("leaves"):
		for k: String in raw_parts:
			var kl: String = k.to_lower()
			if kl == "leaves" or kl.contains("leaf") or kl.contains("canopy") or kl.contains("crown") or kl.contains("foliage"):
				parts["leaves"] = raw_parts[k]
				break
	if not parts.has("far"):
		for k: String in raw_parts:
			var kl: String = k.to_lower()
			if kl == "far" or kl.contains("lod"):
				parts["far"] = raw_parts[k]
				break
	_tree_mesh_cache[model_id] = parts
	return parts


func _build_highland_pine_foliage_mesh(src_mesh: Mesh) -> Mesh:
	if src_mesh == null or src_mesh.get_surface_count() == 0:
		return src_mesh
	if _cel_shader == null:
		_cel_shader = ResourceLoader.load(SHADER_CEL_PATH) as Shader
	var arr: Array = src_mesh.surface_get_arrays(0)
	if arr.is_empty():
		return src_mesh
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array
	var has_uvs: bool = uvs.size() == verts.size()
	var st_spruce := SurfaceTool.new()
	st_spruce.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_snow := SurfaceTool.new()
	st_snow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri_count: int = (idxs.size() / 3) if idxs.size() >= 3 else (verts.size() / 3)
	var snow_tris: int = 0
	for ti: int in range(tri_count):
		var i0: int = idxs[ti * 3] if idxs.size() >= 3 else (ti * 3)
		var i1: int = idxs[ti * 3 + 1] if idxs.size() >= 3 else (ti * 3 + 1)
		var i2: int = idxs[ti * 3 + 2] if idxs.size() >= 3 else (ti * 3 + 2)
		var n0: Vector3 = norms[i0] if norms.size() == verts.size() else Vector3.UP
		var n1: Vector3 = norms[i1] if norms.size() == verts.size() else Vector3.UP
		var n2: Vector3 = norms[i2] if norms.size() == verts.size() else Vector3.UP
		var avg_ny: float = (n0.y + n1.y + n2.y) / 3.0
		var avg_py: float = (verts[i0].y + verts[i1].y + verts[i2].y) / 3.0
		var is_snow: bool = avg_ny > 0.32 and avg_py > 2.2
		var target_st: SurfaceTool = st_snow if is_snow else st_spruce
		if is_snow:
			snow_tris += 1
		for vi: int in [i0, i1, i2]:
			target_st.set_normal(norms[vi] if norms.size() == verts.size() else Vector3.UP)
			if has_uvs:
				target_st.set_uv(uvs[vi])
			target_st.add_vertex(verts[vi])
	var out_mesh := ArrayMesh.new()
	st_spruce.commit(out_mesh)
	var spruce_mat := ShaderMaterial.new()
	spruce_mat.shader = _cel_shader
	spruce_mat.next_pass = null
	spruce_mat.set_shader_parameter("use_texture", false)
	spruce_mat.set_shader_parameter("base_color", Color(0.18, 0.42, 0.44, 1.0))
	spruce_mat.set_shader_parameter("albedo_saturation", 0.92)
	spruce_mat.set_shader_parameter("edge_strength", 0.30)
	spruce_mat.set_shader_parameter("under_fade", 0.42)
	spruce_mat.set_shader_parameter("rim_color", Color(0.80, 0.94, 1.0, 1.0))
	spruce_mat.set_shader_parameter("rim_intensity", 0.22)
	spruce_mat.set_shader_parameter("self_glow", 0.16)
	spruce_mat.set_shader_parameter("light_gain", 0.46)
	out_mesh.surface_set_material(0, spruce_mat)
	if snow_tris > 0:
		st_snow.commit(out_mesh)
		var snow_mat := ShaderMaterial.new()
		snow_mat.shader = _cel_shader
		snow_mat.next_pass = null
		snow_mat.set_shader_parameter("use_texture", false)
		snow_mat.set_shader_parameter("base_color", Color(0.88, 0.94, 0.99, 1.0))
		snow_mat.set_shader_parameter("albedo_saturation", 0.45)
		snow_mat.set_shader_parameter("edge_strength", 0.14)
		snow_mat.set_shader_parameter("under_fade", 0.18)
		snow_mat.set_shader_parameter("rim_color", Color(0.94, 0.99, 1.0, 1.0))
		snow_mat.set_shader_parameter("rim_intensity", 0.20)
		snow_mat.set_shader_parameter("self_glow", 0.24)
		snow_mat.set_shader_parameter("light_gain", 0.46)
		out_mesh.surface_set_material(1, snow_mat)
	return out_mesh


func _load_foliage_mesh(mesh_id: String) -> Mesh:
	if _foliage_mesh_cache.has(mesh_id):
		return _foliage_mesh_cache[mesh_id] as Mesh
	var mesh: Mesh = null
	if mesh_id == "loose_twigs":
		mesh = _ensure_twig_bundle_mesh()
	elif mesh_id == "loose_flint":
		var froot: Node = _instantiate_glb(ORE_CHUNK_GLB)
		mesh = _first_mesh(froot) if froot != null else null
		if froot != null:
			froot.free()
	elif mesh_id == "loose_stone":
		var sroot: Node = _instantiate_glb(CLIFF_ROCK_S_GLB)
		mesh = _first_mesh(sroot) if sroot != null else null
		if sroot != null:
			sroot.free()
	else:
		var path: String = FOLIAGE_MODEL_DIR + mesh_id + ".glb"
		var root: Node = _instantiate_glb(path)
		mesh = _first_mesh(root) if root != null else null
		if root != null:
			root.free()
	if mesh == null:
		push_warning("FoliageGenerator: missing foliage GLB %s" % mesh_id)
	_foliage_mesh_cache[mesh_id] = mesh
	return mesh


static func _ensure_twig_bundle_mesh() -> ArrayMesh:
	if _twig_bundle_mesh != null:
		return _twig_bundle_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var specs: Array = [
		[Vector3(-0.36, 0.04, -0.06), Vector3(0.38, 0.08, 0.07), 0.032],
		[Vector3(-0.30, 0.06, 0.14), Vector3(0.32, 0.11, -0.14), 0.028],
		[Vector3(-0.18, 0.09, -0.22), Vector3(0.24, 0.05, 0.22), 0.026],
		[Vector3(-0.28, 0.11, 0.02), Vector3(0.28, 0.15, 0.10), 0.022],
		[Vector3(0.02, 0.07, -0.02), Vector3(0.26, 0.19, -0.16), 0.018],
	]
	const SIDES: int = 5
	for sp: Array in specs:
		var a: Vector3 = sp[0]
		var b: Vector3 = sp[1]
		var r: float = float(sp[2])
		var axis: Vector3 = (b - a).normalized()
		var up_ref: Vector3 = Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
		var t1: Vector3 = axis.cross(up_ref).normalized()
		var t2: Vector3 = axis.cross(t1).normalized()
		var ring_a: Array[Vector3] = []
		var ring_b: Array[Vector3] = []
		for si: int in range(SIDES):
			var ang: float = TAU * float(si) / float(SIDES)
			var off: Vector3 = (t1 * cos(ang) + t2 * sin(ang)) * r
			ring_a.append(a + off)
			ring_b.append(b + off * 0.72)
		for si: int in range(SIDES):
			var nsi: int = (si + 1) % SIDES
			st.add_vertex(ring_a[si]); st.add_vertex(ring_b[si]); st.add_vertex(ring_b[nsi])
			st.add_vertex(ring_a[si]); st.add_vertex(ring_b[nsi]); st.add_vertex(ring_a[nsi])
	st.generate_normals()
	_twig_bundle_mesh = st.commit()
	return _twig_bundle_mesh


func _instantiate_glb(path: String) -> Node:
	if ResourceLoader.exists(path):
		var ps: PackedScene = ResourceLoader.load(path) as PackedScene
		if ps != null:
			return ps.instantiate()
	if FileAccess.file_exists(path):
		var doc: GLTFDocument = GLTFDocument.new()
		var st: GLTFState = GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path(path), st) == OK:
			return doc.generate_scene(st)
	return null


func _collect_named_meshes(node: Node, out: Dictionary) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out[String(node.name)] = (node as MeshInstance3D).mesh
	for c: Node in node.get_children():
		_collect_named_meshes(c, out)


func _first_mesh(node: Node) -> Mesh:
	if node == null:
		return null
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for c: Node in node.get_children():
		var m: Mesh = _first_mesh(c)
		if m != null:
			return m
	return null


func _get_far_tree_mesh(
	model_id: String,
	biome_id: int,
	base_mesh: Mesh,
	wood_mat: Material,
	leaf_mat: Material
) -> Mesh:
	var key: String = "%s|%d" % [model_id, biome_id]
	if _far_mesh_cache.has(key):
		return _far_mesh_cache[key] as Mesh
	var dup: Mesh = base_mesh.duplicate() as Mesh
	if dup.get_surface_count() > 0:
		dup.surface_set_material(0, wood_mat)
	if dup.get_surface_count() > 1:
		dup.surface_set_material(1, leaf_mat)
	_far_mesh_cache[key] = dup
	return dup


func _get_bark_material(species: String) -> ShaderMaterial:
	var bark_file: String = String(BARK_BY_SPECIES.get(species, "bark_woodland.png"))
	if _bark_material_cache.has(bark_file):
		return _bark_material_cache[bark_file] as ShaderMaterial
	if _cel_shader == null:
		_cel_shader = ResourceLoader.load(SHADER_CEL_PATH) as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _cel_shader
	var tex: Texture2D = _load_tex(TREE_TEX_DIR + bark_file)
	mat.set_shader_parameter("base_color", Color.WHITE if tex != null else Color(0.42, 0.34, 0.28, 1.0))
	mat.set_shader_parameter("use_texture", tex != null)
	if tex != null:
		mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("albedo_saturation", 1.06)
	mat.set_shader_parameter("gloss", 0.0)
	mat.set_shader_parameter("matte_shine", 0.0)
	mat.set_shader_parameter("self_glow", 0.13)
	mat.set_shader_parameter("edge_strength", 0.50)
	mat.set_shader_parameter("under_fade", 0.30)
	mat.set_shader_parameter("rim_intensity", 0.10)
	_bark_material_cache[bark_file] = mat
	return mat


func _get_pine_bark_material() -> ShaderMaterial:
	if _bark_material_cache.has("pine_snow_bark"):
		return _bark_material_cache["pine_snow_bark"] as ShaderMaterial
	if _cel_shader == null:
		_cel_shader = ResourceLoader.load(SHADER_CEL_PATH) as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _cel_shader
	mat.next_pass = null
	var tex: Texture2D = _load_tex(TREE_TEX_DIR + "bark_acacia.png")
	mat.set_shader_parameter("base_color", Color(0.84, 0.89, 0.96, 1.0) if tex != null else Color(0.42, 0.38, 0.36, 1.0))
	mat.set_shader_parameter("use_texture", tex != null)
	if tex != null:
		mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("map_mode", 2)
	mat.set_shader_parameter("map_tile", 0.42)
	mat.set_shader_parameter("albedo_saturation", 0.52)
	mat.set_shader_parameter("gloss", 0.0)
	mat.set_shader_parameter("matte_shine", 0.0)
	mat.set_shader_parameter("self_glow", 0.16)
	mat.set_shader_parameter("edge_strength", 0.36)
	mat.set_shader_parameter("under_fade", 0.28)
	mat.set_shader_parameter("rim_color", Color(0.84, 0.94, 1.0, 1.0))
	mat.set_shader_parameter("rim_intensity", 0.18)
	_bark_material_cache["pine_snow_bark"] = mat
	return mat


func _get_tree_leaf_material(biome_id: int) -> ShaderMaterial:
	match biome_id:
		Contracts.BiomeId.MYCELIAL:
			return _get_foliage_material("M_tree_leaf")
		Contracts.BiomeId.GILDED:
			return _get_foliage_material("G_tree_leaf")
		_:
			return _get_foliage_material("H_tree_leaf")


func _get_foliage_material(mat_key: String) -> ShaderMaterial:
	if _material_cache.has(mat_key):
		return _material_cache[mat_key] as ShaderMaterial
	if mat_key in ["P_twigs", "P_flint", "P_stone"]:
		if _cel_shader == null:
			_cel_shader = ResourceLoader.load(SHADER_CEL_PATH) as Shader
		var pmat := ShaderMaterial.new()
		pmat.shader = _cel_shader
		pmat.next_pass = null
		pmat.set_shader_parameter("map_mode", 2)
		pmat.set_shader_parameter("rim_color", Color(0.76, 0.97, 1.0, 1.0))
		pmat.set_shader_parameter("rim_intensity", 0.26)
		pmat.set_shader_parameter("self_glow", 0.22)
		if mat_key == "P_twigs":
			var btex: Texture2D = _load_tex(TREE_TEX_DIR + "bark_woodland.png")
			pmat.set_shader_parameter("use_texture", btex != null)
			if btex != null:
				pmat.set_shader_parameter("albedo_tex", btex)
			pmat.set_shader_parameter("map_tile", 1.8)
			pmat.set_shader_parameter("base_color", Color(0.86, 0.72, 0.56, 1.0))
			pmat.set_shader_parameter("albedo_saturation", 0.78)
			pmat.set_shader_parameter("edge_strength", 0.36)
		elif mat_key == "P_flint":
			pmat.set_shader_parameter("use_texture", false)
			pmat.set_shader_parameter("base_color", Color(0.32, 0.39, 0.50, 1.0))
			pmat.set_shader_parameter("matte_shine", 0.50)
			pmat.set_shader_parameter("gloss", 0.25)
			pmat.set_shader_parameter("edge_strength", 0.34)
		else:
			var rtex: Texture2D = _load_tex(ARENA_TEX_DIR + "rock_cliff_albedo.png")
			pmat.set_shader_parameter("use_texture", rtex != null)
			if rtex != null:
				pmat.set_shader_parameter("albedo_tex", rtex)
			pmat.set_shader_parameter("map_tile", 0.9)
			pmat.set_shader_parameter("base_color", Color(0.82, 0.84, 0.78, 1.0))
			pmat.set_shader_parameter("albedo_saturation", 0.45)
			pmat.set_shader_parameter("edge_strength", 0.28)
		_material_cache[mat_key] = pmat
		return pmat
	var cfg: Dictionary = MAT_CONFIGS.get(mat_key, MAT_CONFIGS["H_plant"])
	var is_leaf: bool = String(cfg.get("shader", "plant")) == "leaf"
	var mat: ShaderMaterial = ShaderMaterial.new()
	if is_leaf:
		if _leaf_shader == null:
			_leaf_shader = ResourceLoader.load(SHADER_LEAF_PATH) as Shader
		mat.shader = _leaf_shader
		var tex_kind: String = String(cfg.get("tex", "atlas"))
		var leaf_tex: Texture2D = _get_tree_leaves_tex() if tex_kind == "tree_leaves" else _get_atlas_tex()
		if leaf_tex != null:
			mat.set_shader_parameter("leaf_pic", leaf_tex)
	else:
		if _plant_shader == null:
			_plant_shader = ResourceLoader.load(SHADER_PLANT_PATH) as Shader
		mat.shader = _plant_shader
	var noise: Texture2D = _get_noise_tex()
	if noise != null:
		mat.set_shader_parameter("noise_tex", noise)
	for k: String in cfg:
		if k != "shader" and k != "tex":
			mat.set_shader_parameter(k, cfg[k])
	_material_cache[mat_key] = mat
	return mat


func _get_grass_material(biome_id: int) -> ShaderMaterial:
	if _grass_material_cache.has(biome_id):
		return _grass_material_cache[biome_id] as ShaderMaterial
	var cfg: Dictionary = GRASS_CONFIGS.get(biome_id, GRASS_CONFIGS[Contracts.BiomeId.HOLLOWS])
	if _grass_shader == null:
		_grass_shader = ResourceLoader.load(SHADER_GRASS_PATH) as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _grass_shader
	var gtex: Texture2D = _load_tex(String(cfg["ground_tex"]))
	if gtex != null:
		mat.set_shader_parameter("ground_tex", gtex)
	var noise: Texture2D = _get_noise_tex()
	if noise != null:
		mat.set_shader_parameter("noise_tex", noise)
	mat.set_shader_parameter("mask_tex", _get_white_mask_tex())
	mat.set_shader_parameter("mask_half", CHUNK_SIZE_M * 0.5)
	mat.set_shader_parameter("ground_size", float(cfg["ground_size"]))
	mat.set_shader_parameter("ground_tint", cfg["ground_tint"])
	mat.set_shader_parameter("tip_tint", cfg["tip_tint"])
	mat.set_shader_parameter("tip_gain", float(cfg["tip_gain"]))
	mat.set_shader_parameter("hemi_sky", cfg["hemi_sky"])
	mat.set_shader_parameter("shade_tint", cfg["shade_tint"])
	mat.set_shader_parameter("far_end", VIS_GRASS)
	mat.set_shader_parameter("wind", 0.11)
	mat.set_shader_parameter("light_gain", 1.32)
	_grass_material_cache[biome_id] = mat
	return mat


func _get_firefly_material(biome_id: int) -> ShaderMaterial:
	if _firefly_mat_cache.has(biome_id):
		return _firefly_mat_cache[biome_id] as ShaderMaterial
	if _cel_shader == null:
		_cel_shader = ResourceLoader.load(SHADER_CEL_PATH) as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _cel_shader
	mat.set_shader_parameter("use_texture", false)
	var col: Color = Color(1.0, 0.94, 0.64, 1.0)
	if biome_id == Contracts.BiomeId.MYCELIAL:
		col = Color(0.42, 1.0, 0.86, 1.0)
	elif biome_id == Contracts.BiomeId.GILDED:
		col = Color(0.90, 0.96, 1.0, 1.0)
	mat.set_shader_parameter("base_color", col)
	mat.set_shader_parameter("albedo_saturation", 1.0)
	mat.set_shader_parameter("edge_strength", 0.0)
	mat.set_shader_parameter("under_fade", 0.0)
	mat.set_shader_parameter("rim_intensity", 0.0)
	mat.set_shader_parameter("self_glow", 1.0)
	mat.set_shader_parameter("light_gain", 0.0)
	_firefly_mat_cache[biome_id] = mat
	return mat


static func _ensure_firefly_mesh() -> ArrayMesh:
	if _firefly_mesh != null:
		return _firefly_mesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.0, 1.0, 0.0)
	var bot := Vector3(0.0, -1.0, 0.0)
	var eq: Array[Vector3] = [
		Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 1.0),
		Vector3(-1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -1.0),
	]
	for i: int in range(4):
		var p1: Vector3 = eq[i]
		var p2: Vector3 = eq[(i + 1) % 4]
		for tri: Array in [[top, p1, p2], [bot, p2, p1]]:
			var a: Vector3 = tri[0]
			var b: Vector3 = tri[1]
			var c: Vector3 = tri[2]
			var mid: Vector3 = (a + b + c) / 3.0
			var fn: Vector3 = (c - a).cross(b - a)
			if fn.dot(mid) < 0.0:
				var tmp: Vector3 = b
				b = c
				c = tmp
			var nrm: Vector3 = mid.normalized()
			st.set_normal(nrm)
			st.add_vertex(a)
			st.set_normal(nrm)
			st.add_vertex(b)
			st.set_normal(nrm)
			st.add_vertex(c)
	_firefly_mesh = st.commit()
	return _firefly_mesh


static func _ensure_grass_tufts() -> Array[ArrayMesh]:
	if _grass_tuft_meshes.size() == 3:
		return _grass_tuft_meshes
	_grass_tuft_meshes.clear()
	for s: int in [1, 2, 3]:
		_grass_tuft_meshes.append(_build_grass_tuft_mesh(s))
	return _grass_tuft_meshes


## Eleven bent grass blades, ~1 m high, matching Abyss Venture ArenaKit._tuft().
static func _build_grass_tuft_mesh(seed_val: int) -> ArrayMesh:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = seed_val
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for _b: int in range(11):
		var a: float = r.randf() * TAU
		var foot: Vector3 = Vector3(cos(a), 0.0, sin(a)) * sqrt(r.randf()) * 0.75
		var lean: Vector3 = Vector3(cos(a), 0.0, sin(a)).rotated(Vector3.UP, r.randf_range(-0.9, 0.9)) * r.randf_range(0.15, 0.65)
		var side: Vector3 = Vector3(-sin(a), 0.0, cos(a)).rotated(Vector3.UP, r.randf_range(-1.0, 1.0)) * r.randf_range(0.075, 0.12)
		var h: float = r.randf_range(0.6, 1.0)
		var rows: Array = [[0.0, 1.0], [0.5, 0.8], [1.0, 0.0]]
		var pts: Array = []
		for q_v: Variant in rows:
			var q: Array = q_v
			var t: float = float(q[0])
			var w: float = float(q[1])
			var c: Vector3 = foot + lean * t * t + Vector3.UP * h * t
			pts.append([c - side * w, c + side * w, t * h])
		for tri_v: Variant in [[0, 0, 0, 1, 1, 0], [0, 1, 1, 1, 1, 0], [1, 0, 1, 1, 2, 0]]:
			var tri: Array = tri_v
			for k: int in range(3):
				var row_i: int = int(tri[k * 2])
				var col_i: int = int(tri[k * 2 + 1])
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(0.0, float(pts[row_i][2])))
				st.add_vertex(pts[row_i][col_i] as Vector3)
	return st.commit()


func _get_noise_tex() -> Texture2D:
	if _noise_tex == null:
		if _biome_materials != null and _biome_materials.has_method("make_noise_texture"):
			_noise_tex = _biome_materials.call("make_noise_texture") as Texture2D
		if _noise_tex == null:
			_noise_tex = _load_tex(NOISE_TEX_PATH)
	return _noise_tex


func _get_atlas_tex() -> Texture2D:
	if _atlas_tex == null:
		_atlas_tex = _load_tex(FOLIAGE_ATLAS_PATH)
	return _atlas_tex


func _get_tree_leaves_tex() -> Texture2D:
	if _tree_leaves_tex == null:
		_tree_leaves_tex = _load_tex(TREE_LEAVES_TEX_PATH)
	return _tree_leaves_tex


func _get_white_mask_tex() -> ImageTexture:
	if _white_mask_tex == null:
		var img: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color(1.0, 1.0, 1.0, 1.0))
		_white_mask_tex = ImageTexture.create_from_image(img)
	return _white_mask_tex


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return ResourceLoader.load(path) as Texture2D
	if FileAccess.file_exists(path):
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null
