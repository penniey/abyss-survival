class_name PlayerRig
extends Node3D

## Visual rig for Abyssal Vale heroes (local player and remote co-op peers).
## Uses Abyss Venture Slime Style (anime_cel_hero.gdshader / anime_cel.gdshader via SlimeMat)
## with zero black outlines, zero inverted hulls, and zero StandardMaterial3D on visible meshes.

const HERO_GLB_PATH: String = "res://assets/models/v3/hero_vanguard/hero_vanguard_v3.glb"
const HERO_ALBEDO_PATH: String = "res://assets/models/v3/hero_vanguard/hero_vanguard_v3_albedo.png"
const HERO_METALLIC_PATH: String = "res://assets/models/v3/hero_vanguard/hero_vanguard_v3_metallic.png"
const HERO_SOCKETS_PATH: String = "res://assets/models/v3/hero_vanguard/hero_vanguard_v3_sockets.json"
const DYE_MASK_CANDIDATES: Array[String] = [
	"res://assets/models/gear/armour/hero_dye.png",
	"res://assets/models/v3/hero_vanguard/hero_dye.png",
	"res://assets/textures/hero_dye.png",
]

const SHADER_CEL_PATH: String = "res://shaders/anime_cel.gdshader"
const SHADER_HERO_CEL_PATH: String = "res://shaders/anime_cel_hero.gdshader"
const SLIME_MAT_SCRIPT_PATH: String = "res://scripts/art/slime_mat.gd"

const WEAPON_LONGSWORD_GLB: String = "res://assets/models/v3/gear/SM_HeroLongsword_v3.glb"
const WEAPON_AETHER_GLB: String = "res://assets/models/v3/aether_silver_longsword/aether_silver_longsword.glb"
const WEAPON_RUINWAKE_GLB: String = "res://assets/models/v3/ruinwake_greatsword/ruinwake_greatsword.glb"
const WEAPON_SUNSTEEL_GLB: String = "res://assets/models/v3/sunsteel_blade/sunsteel_blade.glb"
const WEAPON_HALBERD_GLB: String = "res://assets/models/v3/khafre/khafre_halberd.glb"
const WEAPON_CLEAVER_GLB: String = "res://assets/models/v3/gear/SM_GoblinCleaver_v3.glb"
const WEAPON_GALE_BOW_GLB: String = "res://assets/models/v3/weapons/gale_hunter_bow.glb"
const WEAPON_GOBLIN_BOW_GLB: String = "res://assets/models/v3/gear/SM_GoblinBow_v3.glb"
const WEAPON_DAGGER_EXTRA_GLB: String = "res://assets/models/v3/weapons_extra/dagger.glb"
const WEAPON_KINGSFALL_GLB: String = "res://assets/models/v3/weapons_extra/kingsfall.glb"
const SHIELD_HERO_GLB: String = "res://assets/models/v3/gear/SM_HeroShield_v3.glb"
const SHIELD_BUCKLER_GLB: String = "res://assets/models/v3/gear/SM_GoblinBuckler_v3.glb"
const SHIELD_TOWER_EXTRA_GLB: String = "res://assets/models/v3/weapons_extra/SM_GoblinTowerShield_v3.glb"

# 19 Sculpted Baku Slime-Style weapons, tools, and shields
const BAKU_AXE_FLINT_GLB: String = "res://assets/models/weapons/axe_flint.glb"
const BAKU_AXE_COPPER_GLB: String = "res://assets/models/weapons/axe_copper.glb"
const BAKU_AXE_AETHER_GLB: String = "res://assets/models/weapons/axe_aether.glb"
const BAKU_AXE_SUNSTEEL_GLB: String = "res://assets/models/weapons/axe_sunsteel.glb"
const BAKU_KNIFE_FLINT_GLB: String = "res://assets/models/weapons/knife_flint.glb"
const BAKU_KNIFE_COPPER_GLB: String = "res://assets/models/weapons/knife_copper.glb"
const BAKU_KNIFE_AETHER_GLB: String = "res://assets/models/weapons/knife_aether.glb"
const BAKU_KNIFE_SUNSTEEL_GLB: String = "res://assets/models/weapons/knife_sunsteel.glb"
const BAKU_SPEAR_FLINT_GLB: String = "res://assets/models/weapons/spear_flint.glb"
const BAKU_SPEAR_COPPER_GLB: String = "res://assets/models/weapons/spear_copper.glb"
const BAKU_SPEAR_AETHER_GLB: String = "res://assets/models/weapons/spear_aether.glb"
const BAKU_SPEAR_SUNSTEEL_GLB: String = "res://assets/models/weapons/spear_sunsteel.glb"
const BAKU_PICKAXE_FLINT_GLB: String = "res://assets/models/weapons/pickaxe_flint.glb"
const BAKU_PICKAXE_AETHER_GLB: String = "res://assets/models/weapons/pickaxe_aether.glb"
const BAKU_PICKAXE_SUNSTEEL_GLB: String = "res://assets/models/weapons/pickaxe_sunsteel.glb"
const BAKU_BUILD_HAMMER_GLB: String = "res://assets/models/weapons/build_hammer.glb"
const BAKU_SHIELD_WOOD_GLB: String = "res://assets/models/weapons/shield_wood_buckler.glb"
const BAKU_SHIELD_COPPER_GLB: String = "res://assets/models/weapons/shield_copper_round.glb"
const BAKU_SHIELD_FROST_GLB: String = "res://assets/models/weapons/shield_frost_aegis.glb"

# Skinned 3D armor sets copied from Abyss Venture (Slime Style, anime_cel_hero.gdshader)
const ARMOUR_DIR: String = "res://assets/models/gear/armour/"
const HERO_BODY_MESH_NAME: String = "hero_vanguard_v3"
const ARMOUR_PARTS: Dictionary = {
	"chest": ["Straps", "Pauldron"],
	"arms": ["Bracers", "Cuffs"],
	"legs": [],
	"cape": ["Cape"],
}
const BARE_ARMOUR_DYE: Dictionary = {
	"cloth": Color("5f4a38"),
	"cream": Color("a8977a"),
	"leather": Color("46372c"),
	"steel": Color("6e655b"),
}
const ARMOUR_LOOKS: Dictionary = {
	"barkwarden": {
		"set": "barkwarden",
		"cloth": Color("2c4024"), "cream": Color("978560"), "leather": Color("3e2e26"), "steel": Color("5a4638"),
		"glow": Color(1.0, 0.90, 0.70), "shine": 1.1, "tint": Color.WHITE,
	},
	"sanctum": {
		"set": "sanctum",
		"cloth": Color("5c3d28"), "cream": Color("c4a882"), "leather": Color("4a3222"), "steel": Color("c47d44"),
		"glow": Color(1.0, 0.82, 0.56), "shine": 1.0, "tint": Color(1.0, 0.78, 0.54, 1.0),
	},
	"matriarch": {
		"set": "matriarch",
		"cloth": Color("1d4244"), "cream": Color("cfc4a8"), "leather": Color("35383c"), "steel": Color("938c78"),
		"glow": Color(0.85, 1.0, 0.94), "shine": 1.1, "tint": Color.WHITE,
	},
	"aether": {
		"set": "aether",
		"cloth": Color("2a2f3e"), "cream": Color("6f7a92"), "leather": Color("22242c"), "steel": Color("8794ad"),
		"glow": Color(0.80, 0.96, 1.0), "shine": 1.15, "tint": Color.WHITE,
	},
	"nightmantle": {
		"set": "nightmantle",
		"cloth": Color("262d66"), "cream": Color("8488cf"), "leather": Color("24264a"), "steel": Color("5462a8"),
		"glow": Color(0.82, 0.92, 1.0), "shine": 1.15, "tint": Color(0.86, 0.92, 1.0, 1.0),
	},
	"sandking": {
		"set": "sandking", "kilt": true,
		"cloth": Color("28364f"), "cream": Color("d4c9a8"), "leather": Color("624a3a"), "steel": Color("d4ab5a"),
		"glow": Color(0.88, 0.96, 1.0), "shine": 1.18, "tint": Color(0.98, 0.97, 0.92, 1.0),
	},
	"shelfplate": {
		"set": "shelfplate", "back_is_cape": true,
		"cloth": Color("3f4959"), "cream": Color("a9b0ba"), "leather": Color("4a3128"), "steel": Color("9a6a44"),
		"glow": Color(1.0, 0.88, 0.72), "shine": 1.0, "tint": Color.WHITE,
	},
	"tidewoven": {
		"set": "tidewoven",
		"cloth": Color("14606a"), "cream": Color("bfdcd8"), "leather": Color("20414e"), "steel": Color("6fa3aa"),
		"glow": Color(0.86, 1.0, 1.0), "shine": 1.1, "tint": Color.WHITE,
	},
}

## Eight calm Slime-Style co-op palettes so up to 8 friends read cleanly together.
const COOP_DYE_PALETTES: Array[Dictionary] = [
	{
		"name": "Azure Vanguard",
		"cloth": Color(0.24, 0.44, 0.68, 1.0),
		"cream": Color(0.84, 0.80, 0.71, 1.0),
		"leather": Color(0.42, 0.28, 0.19, 1.0),
		"steel": Color(0.68, 0.74, 0.82, 1.0),
	},
	{
		"name": "Sage Ranger",
		"cloth": Color(0.26, 0.56, 0.44, 1.0),
		"cream": Color(0.82, 0.79, 0.68, 1.0),
		"leather": Color(0.44, 0.31, 0.20, 1.0),
		"steel": Color(0.66, 0.73, 0.74, 1.0),
	},
	{
		"name": "Ochre Sunblade",
		"cloth": Color(0.72, 0.50, 0.24, 1.0),
		"cream": Color(0.86, 0.82, 0.72, 1.0),
		"leather": Color(0.38, 0.25, 0.17, 1.0),
		"steel": Color(0.76, 0.72, 0.62, 1.0),
	},
	{
		"name": "Plum Weaver",
		"cloth": Color(0.50, 0.32, 0.58, 1.0),
		"cream": Color(0.83, 0.78, 0.76, 1.0),
		"leather": Color(0.36, 0.24, 0.22, 1.0),
		"steel": Color(0.70, 0.71, 0.80, 1.0),
	},
	{
		"name": "Ember Smith",
		"cloth": Color(0.66, 0.32, 0.27, 1.0),
		"cream": Color(0.84, 0.77, 0.68, 1.0),
		"leather": Color(0.34, 0.23, 0.17, 1.0),
		"steel": Color(0.66, 0.69, 0.72, 1.0),
	},
	{
		"name": "Slate Warden",
		"cloth": Color(0.32, 0.42, 0.52, 1.0),
		"cream": Color(0.78, 0.80, 0.82, 1.0),
		"leather": Color(0.32, 0.26, 0.22, 1.0),
		"steel": Color(0.74, 0.78, 0.84, 1.0),
	},
	{
		"name": "Teal Scout",
		"cloth": Color(0.22, 0.54, 0.58, 1.0),
		"cream": Color(0.82, 0.83, 0.76, 1.0),
		"leather": Color(0.41, 0.29, 0.20, 1.0),
		"steel": Color(0.68, 0.76, 0.80, 1.0),
	},
	{
		"name": "Rose Duelist",
		"cloth": Color(0.64, 0.36, 0.46, 1.0),
		"cream": Color(0.86, 0.80, 0.74, 1.0),
		"leather": Color(0.39, 0.26, 0.21, 1.0),
		"steel": Color(0.75, 0.74, 0.78, 1.0),
	},
]

const LOOPING_CLIPS: Array[String] = ["idle", "run", "block"]
const ONESHOT_CLIPS: Array[String] = [
	"jump", "roll", "slash", "slash2", "overhead_finisher",
	"shield_bash", "crescent_cleave", "aegis_charge", "azure_breaker",
	"bastion_oath", "elemental_edge", "tempest_spin",
]

const ATTACK_CLIP_MAP: Dictionary = {
	"light_1": "slash",
	"light_2": "slash2",
	"light_3": "overhead_finisher",
	"heavy": "crescent_cleave",
	"dodge_counter": "aegis_charge",
	"prop_chop": "slash",
	"bow_draw": "block",
}

const WEAPON_VISUALS: Dictionary = {
	# --- Clubs & Swords ---
	"stone_club": {
		"path": WEAPON_CLEAVER_GLB,
		"scale": Vector3(0.95, 0.78, 1.15),
		"pos": Vector3(0.0, 0.12, 0.0),
		"rot_deg": Vector3(0.0, 90.0, 0.0),
		"tint": Color(0.72, 0.68, 0.62, 1.0),
		"gloss": 0.12,
	},
	"copper_sword": {
		"path": WEAPON_LONGSWORD_GLB,
		"scale": Vector3(1.0, 1.0, 1.0),
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.86, 0.58, 0.36, 1.0),
		"rim_intensity": 0.22,
		"gloss": 0.62,
	},
	"aether_longsword": {
		"path": WEAPON_AETHER_GLB,
		"albedo": "res://assets/models/v3/aether_silver_longsword/aether_silver_longsword_front.png",
		"map_mode": 1,
		"gloss": 0.60,
		"rim_color": Color(0.62, 0.86, 1.0, 1.0),
		"rim_intensity": 0.28,
		"emissive_tint": Color(0.45, 0.88, 1.0, 1.0),
		"emissive_strength": 0.82,
		"scale": Vector3.ONE * 1.15,
		"pos": Vector3(0.0, 0.40, 0.0),
		"rot_deg": Vector3(0.0, 0.0, 180.0),
	},
	"aether_greatsword": {
		"path": WEAPON_AETHER_GLB,
		"albedo": "res://assets/models/v3/aether_silver_longsword/aether_silver_longsword_front.png",
		"map_mode": 1,
		"gloss": 0.66,
		"rim_color": Color(0.58, 0.90, 1.0, 1.0),
		"rim_intensity": 0.30,
		"emissive_tint": Color(0.45, 0.88, 1.0, 1.0),
		"emissive_strength": 0.88,
		"scale": Vector3(1.28, 1.38, 1.24),
		"pos": Vector3(0.0, 0.50, 0.0),
		"rot_deg": Vector3(0.0, 0.0, 180.0),
	},
	"aether_mace": {
		"path": WEAPON_AETHER_GLB,
		"albedo": "res://assets/models/v3/aether_silver_longsword/aether_silver_longsword_front.png",
		"map_mode": 1,
		"gloss": 0.62,
		"rim_color": Color(0.58, 0.90, 1.0, 1.0),
		"rim_intensity": 0.26,
		"scale": Vector3(1.36, 0.86, 1.36),
		"pos": Vector3(0.0, 0.28, 0.0),
		"rot_deg": Vector3(0.0, 0.0, 180.0),
	},
	"ruinwake_blade": {
		"path": WEAPON_RUINWAKE_GLB,
		"albedo": "res://assets/models/v3/ruinwake_greatsword/ruinwake_greatsword_front.png",
		"emissive": "res://assets/models/v3/ruinwake_greatsword/ruinwake_greatsword_em.png",
		"map_mode": 1,
		"gloss": 0.60,
		"rim_color": Color(0.45, 0.94, 0.80, 1.0),
		"rim_intensity": 0.28,
		"emissive_tint": Color(0.32, 1.0, 0.78, 1.0),
		"emissive_strength": 0.92,
		"scale": Vector3.ONE * 1.24,
		"pos": Vector3(0.0, 0.45, 0.0),
		"rot_deg": Vector3(0.0, 0.0, 180.0),
	},
	"sunsteel_blade": {
		"path": WEAPON_SUNSTEEL_GLB,
		"albedo": "res://assets/models/v3/sunsteel_blade/sunsteel_blade_albedo.png",
		"metal": "res://assets/models/v3/sunsteel_blade/sunsteel_blade_metal.png",
		"emissive": "res://assets/models/v3/sunsteel_blade/sunsteel_blade_em.png",
		"rim_color": Color(1.0, 0.86, 0.60, 1.0),
		"rim_intensity": 0.28,
		"emissive_strength": 0.90,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3(0.0, 0.0, 180.0),
	},
	"obsidian_greatsword": {
		"path": WEAPON_KINGSFALL_GLB,
		"albedo": "res://assets/models/v3/weapons_extra/kingsfall_albedo.png",
		"metal": "res://assets/models/v3/weapons_extra/kingsfall_metal.png",
		"emissive": "res://assets/models/v3/weapons_extra/kingsfall_em.png",
		"rim_color": Color(0.88, 0.70, 0.42, 1.0),
		"rim_intensity": 0.30,
		"emissive_strength": 0.95,
		"scale": Vector3.ONE * 1.08,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3(0.0, 0.0, 180.0),
	},
	"khafre_edge": {
		"path": WEAPON_SUNSTEEL_GLB,
		"albedo": "res://assets/models/v3/sunsteel_blade/sunsteel_blade_albedo.png",
		"metal": "res://assets/models/v3/sunsteel_blade/sunsteel_blade_metal.png",
		"emissive": "res://assets/models/v3/sunsteel_blade/sunsteel_blade_em.png",
		"rim_color": Color(1.0, 0.80, 0.38, 1.0),
		"rim_intensity": 0.34,
		"emissive_tint": Color(1.0, 0.78, 0.36, 1.0),
		"emissive_strength": 1.0,
		"scale": Vector3(1.10, 1.14, 1.10),
		"pos": Vector3.ZERO,
		"rot_deg": Vector3(0.0, 0.0, 180.0),
	},
	# --- Sculpted Baku Knives & Extra Assassin Dagger ---
	"flint_knife": {
		"path": BAKU_KNIFE_FLINT_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
	},
	"flint_dagger": {
		"path": WEAPON_DAGGER_EXTRA_GLB,
		"scale": Vector3.ONE * 1.12,
		"pos": Vector3(0.0, 0.14, 0.0),
		"rot_deg": Vector3(-90.0, 0.0, 0.0),
		"rim_color": Color(0.54, 0.88, 0.62, 1.0),
		"rim_intensity": 0.22,
	},
	"copper_knife": {
		"path": BAKU_KNIFE_COPPER_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.88, 0.58, 0.36, 1.0),
		"rim_intensity": 0.20,
	},
	"aether_knife": {
		"path": BAKU_KNIFE_AETHER_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.56, 0.90, 1.0, 1.0),
		"rim_intensity": 0.26,
	},
	"sunsteel_knife": {
		"path": BAKU_KNIFE_SUNSTEEL_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(1.0, 0.86, 0.56, 1.0),
		"rim_intensity": 0.28,
	},
	# --- Sculpted Baku Spears & Halberd ---
	"flint_spear": {
		"path": BAKU_SPEAR_FLINT_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
	},
	"copper_spear": {
		"path": BAKU_SPEAR_COPPER_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.88, 0.58, 0.36, 1.0),
		"rim_intensity": 0.20,
	},
	"aether_spear": {
		"path": BAKU_SPEAR_AETHER_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.56, 0.90, 1.0, 1.0),
		"rim_intensity": 0.28,
	},
	"sunsteel_spear": {
		"path": BAKU_SPEAR_SUNSTEEL_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(1.0, 0.86, 0.56, 1.0),
		"rim_intensity": 0.30,
	},
	"fungal_halberd": {
		"path": WEAPON_HALBERD_GLB,
		"albedo": "res://assets/models/v3/khafre/khafre_halberd_albedo.png",
		"metal": "res://assets/models/v3/khafre/khafre_halberd_metallic.png",
		"emissive": "res://assets/models/v3/khafre/khafre_halberd_emissive.png",
		"rim_color": Color(0.38, 0.90, 0.74, 1.0),
		"rim_intensity": 0.28,
		"emissive_tint": Color(0.32, 0.92, 0.72, 1.0),
		"emissive_strength": 0.82,
		"scale": Vector3.ONE * 0.56,
		"pos": Vector3(0.0, 0.42, 0.0),
		"rot_deg": Vector3.ZERO,
	},
	# --- Sculpted Baku Axes & Waraxes ---
	"flint_axe": {
		"path": BAKU_AXE_FLINT_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
	},
	"copper_axe": {
		"path": BAKU_AXE_COPPER_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.88, 0.58, 0.36, 1.0),
		"rim_intensity": 0.20,
	},
	"copper_waraxe": {
		"path": BAKU_AXE_COPPER_GLB,
		"scale": Vector3.ONE * 1.12,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.90, 0.60, 0.36, 1.0),
		"rim_intensity": 0.24,
	},
	"aether_axe": {
		"path": BAKU_AXE_AETHER_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.56, 0.88, 1.0, 1.0),
		"rim_intensity": 0.26,
	},
	"aether_waraxe": {
		"path": BAKU_AXE_AETHER_GLB,
		"scale": Vector3.ONE * 1.12,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.56, 0.90, 1.0, 1.0),
		"rim_intensity": 0.30,
	},
	"sunsteel_axe": {
		"path": BAKU_AXE_SUNSTEEL_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(1.0, 0.84, 0.52, 1.0),
		"rim_intensity": 0.28,
	},
	"sunsteel_waraxe": {
		"path": BAKU_AXE_SUNSTEEL_GLB,
		"scale": Vector3.ONE * 1.12,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(1.0, 0.86, 0.56, 1.0),
		"rim_intensity": 0.32,
	},
	# --- Sculpted Baku Pickaxes & Builder's Hammer ---
	"flint_pickaxe": {
		"path": BAKU_PICKAXE_FLINT_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
	},
	"antler_pickaxe": {
		"path": BAKU_PICKAXE_FLINT_GLB,
		"scale": Vector3.ONE * 1.06,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"tint": Color(0.95, 0.90, 0.80, 1.0),
	},
	"aether_pickaxe": {
		"path": BAKU_PICKAXE_AETHER_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.58, 0.90, 1.0, 1.0),
		"rim_intensity": 0.28,
	},
	"sunsteel_pickaxe": {
		"path": BAKU_PICKAXE_SUNSTEEL_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(1.0, 0.84, 0.50, 1.0),
		"rim_intensity": 0.30,
	},
	"build_hammer": {
		"path": BAKU_BUILD_HAMMER_GLB,
		"scale": Vector3.ONE,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3.ZERO,
	},
	# --- Legacy Bows (kept intact for unit tests) ---
	"gale_sun_bow": {
		"path": WEAPON_GALE_BOW_GLB,
		"scale": Vector3.ONE * 0.88,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3(0.0, 90.0, 0.0),
		"rim_color": Color(0.45, 0.94, 0.82, 1.0),
		"rim_intensity": 0.26,
	},
	"crude_bow": {
		"path": WEAPON_GOBLIN_BOW_GLB,
		"scale": Vector3.ONE * 1.0,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3(0.0, 90.0, 0.0),
		"gloss": 0.10,
	},
	"gnarl_recurve_bow": {
		"path": WEAPON_GOBLIN_BOW_GLB,
		"scale": Vector3.ONE * 1.18,
		"pos": Vector3.ZERO,
		"rot_deg": Vector3(0.0, 90.0, 0.0),
		"rim_color": Color(0.38, 0.84, 0.68, 1.0),
		"rim_intensity": 0.24,
		"gloss": 0.18,
	},
}

const SHIELD_VISUALS: Dictionary = {
	"wood_buckler": {
		"path": BAKU_SHIELD_WOOD_GLB,
		"scale": Vector3.ONE * 1.12,
		"rot_deg": Vector3.ZERO,
	},
	"copper_roundshield": {
		"path": BAKU_SHIELD_COPPER_GLB,
		"scale": Vector3.ONE * 1.02,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.88, 0.58, 0.34, 1.0),
		"rim_intensity": 0.22,
	},
	"aether_kite_shield": {
		"path": SHIELD_HERO_GLB,
		"scale": Vector3.ONE * 1.0,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.58, 0.90, 1.0, 1.0),
		"rim_intensity": 0.26,
	},
	"carapace_tower_shield": {
		"path": SHIELD_TOWER_EXTRA_GLB,
		"scale": Vector3.ONE * 0.92,
		"rot_deg": Vector3.ZERO,
		"tint": Color(0.80, 0.94, 0.86, 1.0),
		"rim_color": Color(0.42, 0.90, 0.74, 1.0),
		"rim_intensity": 0.24,
	},
	"sunsteel_aegis": {
		"path": BAKU_SHIELD_FROST_GLB,
		"scale": Vector3.ONE * 1.02,
		"rot_deg": Vector3.ZERO,
		"rim_color": Color(0.86, 0.92, 1.0, 1.0),
		"rim_intensity": 0.28,
	},
}

const GLIDER_TIER_SPECS: Dictionary = {
	1: {
		"sail": Color(0.84, 0.78, 0.65, 1.0),
		"trim": Color(0.60, 0.41, 0.25, 1.0),
		"rim": Color(0.95, 0.80, 0.56, 1.0),
		"span": 1.62,
		"chord": 0.82,
		"self_glow": 0.14,
		"trim_gloss": 0.18,
	},
	2: {
		"sail": Color(0.32, 0.68, 0.60, 1.0),
		"trim": Color(0.68, 0.40, 0.50, 1.0),
		"rim": Color(0.42, 0.92, 0.78, 1.0),
		"span": 1.80,
		"chord": 0.88,
		"self_glow": 0.26,
		"trim_gloss": 0.24,
	},
	3: {
		"sail": Color(0.90, 0.86, 0.76, 1.0),
		"trim": Color(0.76, 0.58, 0.26, 1.0),
		"rim": Color(1.0, 0.88, 0.56, 1.0),
		"span": 1.98,
		"chord": 0.94,
		"self_glow": 0.24,
		"trim_gloss": 0.74,
	},
}

const GLIDER_GLB_PATHS: Dictionary = {
	1: "res://assets/models/props/glider_t1.glb",
	2: "res://assets/models/props/glider_t2.glb",
	3: "res://assets/models/props/glider_t3.glb",
}

const LANTERN_TIER_SPECS: Dictionary = {
	1: {
		"glass": Color(1.0, 0.74, 0.36, 1.0),
		"frame": Color(0.48, 0.36, 0.24, 1.0),
		"light_color": Color(1.0, 0.76, 0.42, 1.0),
		"range": 18.0,
		"energy": 3.4,
		"gloss": 0.56,
	},
	2: {
		"glass": Color(0.36, 0.92, 0.74, 1.0),
		"frame": Color(0.36, 0.48, 0.46, 1.0),
		"light_color": Color(0.42, 0.94, 0.78, 1.0),
		"range": 24.0,
		"energy": 4.0,
		"gloss": 0.64,
	},
	3: {
		"glass": Color(1.0, 0.88, 0.56, 1.0),
		"frame": Color(0.74, 0.58, 0.28, 1.0),
		"light_color": Color(1.0, 0.90, 0.62, 1.0),
		"range": 32.0,
		"energy": 4.8,
		"gloss": 0.78,
	},
}

## Public rig references.
var visual_root: Node3D = null
var model_root: Node3D = null
var skeleton: Skeleton3D = null
var anim_player: AnimationPlayer = null
var weapon_hand: Node3D = null
var shield_hand: Node3D = null
var back_glider: Node3D = null
var hip_lantern: Node3D = null
var contact_shadow: MeshInstance3D = null

var _weapon_pivot: Node3D = null
var _shield_pivot: Node3D = null
var _hero_mat: ShaderMaterial = null
var _dye_mask_tex: Texture2D = null
var _cloth_dye_color: Color = Color(0.24, 0.44, 0.68, 1.0)
var _using_fallback_rig: bool = false

var _glider_root: Node3D = null
var _glider_procedural_root: Node3D = null
var _glider_glb_holder: Node3D = null
var _glider_glb_tier: int = 0
var _glider_left_wing: Node3D = null
var _glider_right_wing: Node3D = null
var _glider_sail_mat: ShaderMaterial = null
var _glider_trim_mat: ShaderMaterial = null
var _glider_tier: int = 0
var _glider_deployed: bool = false
var _glider_open_blend: float = 0.0

var _lantern_root: Node3D = null
var _lantern_glass_mat: ShaderMaterial = null
var _lantern_frame_mat: ShaderMaterial = null
var _lantern_light: OmniLight3D = null
var _lantern_tier: int = 0
var _lantern_base_energy: float = 0.0
var _light_budget_mgr: Node = null
var _light_priority: int = 3

var _equipped_weapon_id: String = ""
var _equipped_weapon_path: String = ""
var _equipped_shield_id: String = ""
var _equipped_armor_head: String = ""
var _equipped_armor_chest: String = ""
var _equipped_armor_legs: String = ""
var _armor_state_applied: bool = false
var _armor_key: String = "__init__"
var _hero_body_mi: MeshInstance3D = null
var _hero_own_mesh: Mesh = null
var _hero_own_skin: Skin = null
var _armor_meshes: Array[MeshInstance3D] = []
var _cur_anim: String = ""
var _cur_attack_key: String = ""
var _pulse_time: float = 0.0
var _built: bool = false
var _is_initialized: bool = false
var _pose_pitch: float = 0.0
var _pose_bank: float = 0.0
var _pose_y_off: float = 0.0
var _shadow_base_scale: Vector3 = Vector3.ONE
var _sockets_cache: Dictionary = {}
var _slime_mat_script: Script = null
var _using_v3_sockets: bool = false

static var _armour_parts_cache: Dictionary = {}
static var _armour_bodies_cache: Dictionary = {}
static var _armour_sets_cache: Dictionary = {}
static var _armour_cuts_cache: Dictionary = {}
static var _armour_plain_skins_cache: Dictionary = {}


static func get_palette_for_peer(peer_id: int) -> Dictionary:
	var idx: int = absi(peer_id - 1) % COOP_DYE_PALETTES.size()
	return COOP_DYE_PALETTES[idx].duplicate(true)


func _ready() -> void:
	ensure_built()


func _exit_tree() -> void:
	_unregister_lantern_light()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	_slime_mat_script = _load_slime_mat_script()
	_sockets_cache = _load_sockets_json(HERO_SOCKETS_PATH)
	_dye_mask_tex = _load_first_texture(DYE_MASK_CANDIDATES)

	contact_shadow = _make_contact_shadow(0.75, 0.42)
	if contact_shadow != null:
		contact_shadow.name = "ContactShadow"
		add_child(contact_shadow)
		_shadow_base_scale = contact_shadow.scale

	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	_hero_mat = _make_hero_cel_material()
	_build_hero_model()
	_attach_sockets()
	_build_glider_rig()
	_build_lantern_rig()

	# Apply default Vanguard palette so the hero always starts clean.
	var def_pal: Dictionary = COOP_DYE_PALETTES[0]
	set_player_dye(
		def_pal["cloth"] as Color,
		def_pal["cream"] as Color,
		def_pal["leather"] as Color,
		def_pal["steel"] as Color
	)
	_is_initialized = true


func set_light_budget_manager(mgr: Node, priority: int = 3) -> void:
	if _light_budget_mgr == mgr and _light_priority == priority:
		return
	_unregister_lantern_light()
	_light_budget_mgr = mgr
	_light_priority = priority
	if _lantern_light != null and _lantern_tier > 0:
		_register_lantern_light()


func set_player_dye(cloth: Color, cream: Color, leather: Color, steel: Color) -> void:
	ensure_built()
	_cloth_dye_color = cloth
	if _hero_mat == null:
		return
	if _dye_mask_tex != null:
		_hero_mat.set_shader_parameter("dye_mask", _dye_mask_tex)
		_hero_mat.set_shader_parameter("dye_cloth", Color(cloth.r, cloth.g, cloth.b, 1.0))
		_hero_mat.set_shader_parameter("dye_cream", Color(cream.r, cream.g, cream.b, 1.0))
		_hero_mat.set_shader_parameter("dye_leather", Color(leather.r, leather.g, leather.b, 1.0))
		_hero_mat.set_shader_parameter("dye_steel", Color(steel.r, steel.g, steel.b, 1.0))
		_hero_mat.set_shader_parameter("rim_color", Color(0.72, 0.97, 1.0, 1.0))
		_hero_mat.set_shader_parameter("rim_intensity", 0.16)
	else:
		# hint_default_black has alpha=1.0; force dye alphas to 0.0 so the painted skin/hair/armor stays intact.
		_hero_mat.set_shader_parameter("dye_cloth", Color(cloth.r, cloth.g, cloth.b, 0.0))
		_hero_mat.set_shader_parameter("dye_cream", Color(cream.r, cream.g, cream.b, 0.0))
		_hero_mat.set_shader_parameter("dye_leather", Color(leather.r, leather.g, leather.b, 0.0))
		_hero_mat.set_shader_parameter("dye_steel", Color(steel.r, steel.g, steel.b, 0.0))
		var calm_rim: Color = cloth.lerp(Color(0.86, 0.92, 0.98, 1.0), 0.35)
		calm_rim.a = 1.0
		_hero_mat.set_shader_parameter("rim_color", calm_rim)
		_hero_mat.set_shader_parameter("rim_intensity", 0.36)
	if _using_fallback_rig and model_root != null:
		_tint_fallback_rig(cloth, cream, leather, steel)


func get_equipped_weapon_id() -> String:
	return _equipped_weapon_id


func get_equipped_weapon_path() -> String:
	return _equipped_weapon_path


func get_equipped_shield_id() -> String:
	return _equipped_shield_id


func get_glider_tier() -> int:
	return _glider_tier


func is_glider_deployed() -> bool:
	return _glider_deployed


func get_lantern_tier() -> int:
	return _lantern_tier


func get_hero_material() -> ShaderMaterial:
	ensure_built()
	return _hero_mat


func is_using_fallback_rig() -> bool:
	ensure_built()
	return _using_fallback_rig


func set_equipped_weapon_visual(item_id: String) -> void:
	ensure_built()
	if _weapon_pivot == null:
		return
	var normalized: String = item_id.strip_edges().to_lower()
	if normalized == _equipped_weapon_id and _weapon_pivot.get_child_count() > 0:
		return
	_clear_children(_weapon_pivot)
	_equipped_weapon_id = normalized
	_equipped_weapon_path = ""
	if normalized.is_empty() or normalized == "unarmed":
		return
	if normalized == "hand_torch":
		_build_hand_torch(_weapon_pivot)
		_equipped_weapon_path = "procedural://hand_torch"
		return

	var cfg: Dictionary = _resolve_weapon_config(normalized)
	var model_path: String = str(cfg.get("path", WEAPON_LONGSWORD_GLB))
	if not ResourceLoader.exists(model_path):
		model_path = WEAPON_LONGSWORD_GLB
	var inst: Node3D = _instantiate_glb(model_path)
	if inst == null:
		_build_fallback_blade(_weapon_pivot, normalized)
		_equipped_weapon_path = "procedural://fallback_blade"
		return
	inst.name = "EquippedWeaponModel"
	inst.position = cfg.get("pos", Vector3.ZERO) as Vector3
	inst.rotation_degrees = cfg.get("rot_deg", Vector3.ZERO) as Vector3
	inst.scale = cfg.get("scale", Vector3.ONE) as Vector3
	_weapon_pivot.add_child(inst)
	_equipped_weapon_path = model_path
	_style_weapon_glb(inst, model_path, cfg)


func set_equipped_shield_visual(item_id: String) -> void:
	ensure_built()
	if _shield_pivot == null:
		return
	var normalized: String = item_id.strip_edges().to_lower()
	if normalized == _equipped_shield_id and (normalized.is_empty() or _shield_pivot.get_child_count() > 0):
		return
	_clear_children(_shield_pivot)
	_equipped_shield_id = normalized
	if normalized.is_empty():
		return

	var cfg: Dictionary = _resolve_shield_config(normalized)
	var model_path: String = str(cfg.get("path", SHIELD_HERO_GLB))
	if not ResourceLoader.exists(model_path):
		model_path = SHIELD_HERO_GLB
	var inst: Node3D = _instantiate_glb(model_path)
	if inst == null:
		_build_fallback_shield(_shield_pivot)
		return
	inst.name = "EquippedShieldModel"
	inst.rotation_degrees = cfg.get("rot_deg", Vector3.ZERO) as Vector3
	inst.scale = cfg.get("scale", Vector3.ONE) as Vector3
	_shield_pivot.add_child(inst)
	_style_shield_glb(inst, model_path, cfg)


func set_glider_visual(tier: int, deployed: bool) -> void:
	ensure_built()
	_glider_tier = clampi(tier, 0, 3)
	_glider_deployed = deployed and _glider_tier > 0
	if _glider_root == null:
		return
	if _glider_tier <= 0:
		_glider_root.visible = false
		_glider_open_blend = 0.0
		return
	_glider_root.visible = true
	var spec: Dictionary = GLIDER_TIER_SPECS.get(_glider_tier, GLIDER_TIER_SPECS[1]) as Dictionary
	var sail_col: Color = spec["sail"] as Color
	var trim_col: Color = spec["trim"] as Color
	var rim_col: Color = spec["rim"] as Color
	if _glider_sail_mat != null:
		_glider_sail_mat.set_shader_parameter("base_color", sail_col)
		_glider_sail_mat.set_shader_parameter("self_glow", float(spec["self_glow"]))
		_glider_sail_mat.set_shader_parameter("rim_color", rim_col)
		_glider_sail_mat.set_shader_parameter("rim_intensity", 0.22 if _glider_tier >= 2 else 0.14)
	if _glider_trim_mat != null:
		_glider_trim_mat.set_shader_parameter("base_color", trim_col)
		_glider_trim_mat.set_shader_parameter("gloss", float(spec["trim_gloss"]))
		_glider_trim_mat.set_shader_parameter("rim_color", rim_col)
		_glider_trim_mat.set_shader_parameter("rim_intensity", 0.20)
	var has_glb: bool = _ensure_glider_glb_loaded(_glider_tier)
	if _glider_glb_holder != null:
		_glider_glb_holder.visible = has_glb
	if _glider_procedural_root != null:
		_glider_procedural_root.visible = not has_glb
	var span_ratio: float = float(spec["span"]) / 1.62
	var chord_ratio: float = float(spec["chord"]) / 0.82
	if _glider_left_wing != null:
		_glider_left_wing.scale = Vector3(span_ratio, 1.0, chord_ratio)
	if _glider_right_wing != null:
		_glider_right_wing.scale = Vector3(span_ratio, 1.0, chord_ratio)
	if _glider_deployed:
		_glider_open_blend = maxf(_glider_open_blend, 0.22)
	else:
		_glider_open_blend = 0.0
	_apply_glider_pose(0.0, 0.0)


func set_hip_lantern(tier: int) -> void:
	ensure_built()
	var next_tier: int = clampi(tier, 0, 3)
	_lantern_tier = next_tier
	if _lantern_root == null:
		return
	if next_tier <= 0:
		_lantern_root.visible = false
		_lantern_base_energy = 0.0
		if _lantern_light != null:
			_lantern_light.visible = false
			_lantern_light.light_energy = 0.0
			_unregister_lantern_light()
		return

	var spec: Dictionary = LANTERN_TIER_SPECS.get(next_tier, LANTERN_TIER_SPECS[1]) as Dictionary
	var glass_col: Color = spec["glass"] as Color
	var frame_col: Color = spec["frame"] as Color
	var light_col: Color = spec["light_color"] as Color
	_lantern_base_energy = float(spec["energy"])
	_lantern_root.visible = true

	if _lantern_glass_mat != null:
		_lantern_glass_mat.set_shader_parameter("base_color", glass_col)
		_lantern_glass_mat.set_shader_parameter("self_glow", 0.95)
		_lantern_glass_mat.set_shader_parameter("rim_color", glass_col.lightened(0.25))
		_lantern_glass_mat.set_shader_parameter("rim_intensity", 0.30)
		_lantern_glass_mat.set_shader_parameter("matte_shine", 0.45)
	if _lantern_frame_mat != null:
		_lantern_frame_mat.set_shader_parameter("base_color", frame_col)
		_lantern_frame_mat.set_shader_parameter("gloss", float(spec["gloss"]))
	if _lantern_light != null:
		_lantern_light.visible = true
		_lantern_light.light_color = light_col
		_lantern_light.omni_range = float(spec["range"])
		_lantern_light.light_energy = _lantern_base_energy
		_lantern_light.shadow_enabled = false
		_lantern_light.distance_fade_enabled = true
		_lantern_light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
		_lantern_light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
		_register_lantern_light()


func update_pose(
	delta: float,
	move_speed: float,
	flight_state: String,
	pitch: float,
	bank: float,
	combat_state: String,
	attack_key: String,
	is_blocking: bool,
	is_sliding: bool
) -> void:
	ensure_built()
	var dt: float = maxf(delta, 0.0)
	_pulse_time += dt

	var f_low: String = flight_state.strip_edges().to_lower()
	var c_low: String = combat_state.strip_edges().to_lower()
	var a_low: String = attack_key.strip_edges().to_lower()
	var is_gliding: bool = f_low in ["glide", "gliding", "dive", "diving", "soar", "soaring"]
	var is_airborne: bool = is_gliding or f_low in ["air", "airborne", "jump", "fall", "falling", "slam", "wall_kick"]

	# Smoothly open or fold the glider wings.
	var want_glider_open: float = 1.0 if (_glider_deployed or (is_gliding and _glider_tier > 0)) else 0.0
	var wing_rate: float = 10.0 if want_glider_open > _glider_open_blend else 8.0
	_glider_open_blend = move_toward(_glider_open_blend, want_glider_open, wing_rate * dt) if dt > 0.0 else want_glider_open
	_apply_glider_pose(pitch, bank)

	# Determine target AnimationPlayer clip safely.
	var target_clip: String = "idle"
	var speed_scale: float = 1.0
	var restart_clip: bool = false
	if c_low in ["dodge", "roll", "dodging", "rolling"]:
		target_clip = "roll"
		speed_scale = 1.65
	elif c_low in ["windup", "active", "recovery", "attack", "attacking"]:
		target_clip = str(ATTACK_CLIP_MAP.get(a_low, "slash"))
		speed_scale = 1.35 if a_low == "prop_chop" else 1.08
		if a_low != _cur_attack_key:
			restart_clip = true
	elif is_blocking or c_low in ["block", "blocking", "parry", "parrying"]:
		target_clip = "block"
		speed_scale = 1.0
	elif is_airborne:
		target_clip = "jump"
		speed_scale = 0.55 if is_gliding else 1.0
	elif move_speed > 0.35:
		target_clip = "run"
		speed_scale = clampf(move_speed / 6.5, 0.72, 1.55)
	else:
		target_clip = "idle"
		speed_scale = 1.0

	_cur_attack_key = a_low if c_low in ["windup", "active", "recovery", "attack", "attacking"] else ""
	_play_anim_safe(target_clip, speed_scale, restart_clip)

	# Procedural pose lean (glide pitch/bank, slide drop, block brace, stagger tip).
	var target_pitch: float = 0.0
	var target_bank: float = 0.0
	var target_y_off: float = 0.0
	if is_gliding:
		target_pitch = clampf(-0.42 + pitch * 0.65, -0.95, 0.25)
		target_bank = clampf(bank * 0.85, -0.70, 0.70)
		target_y_off = 0.14
	elif is_sliding:
		target_pitch = 0.42
		target_y_off = -0.36
	elif c_low in ["stagger", "staggered", "hurt"]:
		target_pitch = 0.24
	elif is_blocking:
		target_pitch = -0.10
	elif move_speed > 0.35:
		target_pitch = -clampf(move_speed * 0.012, 0.0, 0.14)
		target_bank = clampf(bank * 0.28, -0.25, 0.25)

	var blend: float = 1.0 if dt <= 0.0 else (1.0 - exp(-12.0 * dt))
	_pose_pitch = lerpf(_pose_pitch, target_pitch, blend)
	_pose_bank = lerpf(_pose_bank, target_bank, blend)
	_pose_y_off = lerpf(_pose_y_off, target_y_off, blend)
	if visual_root != null:
		visual_root.position.y = _pose_y_off
		visual_root.rotation = Vector3(_pose_pitch, 0.0, _pose_bank)

	# Contact shadow scales slightly with slide / fades while airborne.
	if contact_shadow != null:
		contact_shadow.visible = not is_gliding
		var sh_scale: float = 1.24 if is_sliding else (0.72 if is_airborne else 1.0)
		contact_shadow.scale = _shadow_base_scale * sh_scale

	# Living warm/jade/gold lantern flicker.
	if _lantern_light != null and _lantern_tier > 0 and _lantern_light.visible:
		var pulse: float = 1.0 + 0.055 * sin(_pulse_time * 3.1) + 0.025 * sin(_pulse_time * 7.3)
		_lantern_light.light_energy = _lantern_base_energy * pulse


func set_hit_flash(amount: float) -> void:
	ensure_built()
	var val: float = clampf(amount, 0.0, 1.0)
	if _hero_mat != null:
		_hero_mat.set_shader_parameter("hit_flash", val)
	for am: MeshInstance3D in _armor_meshes:
		if is_instance_valid(am) and am.material_override is ShaderMaterial:
			(am.material_override as ShaderMaterial).set_shader_parameter("hit_flash", val)
	_set_subtree_mat_param(_weapon_pivot, "hit_flash", val)
	_set_subtree_mat_param(_shield_pivot, "hit_flash", val)


func set_stagger_glow(amount: float) -> void:
	ensure_built()
	var val: float = clampf(amount, 0.0, 1.0)
	if _hero_mat != null:
		_hero_mat.set_shader_parameter("stagger_glow", val)
	for am: MeshInstance3D in _armor_meshes:
		if is_instance_valid(am) and am.material_override is ShaderMaterial:
			(am.material_override as ShaderMaterial).set_shader_parameter("stagger_glow", val)
	_set_subtree_mat_param(_weapon_pivot, "stagger_glow", val)
	_set_subtree_mat_param(_shield_pivot, "stagger_glow", val)


func set_signal(amount: float, color: Color) -> void:
	ensure_built()
	var val: float = clampf(amount, 0.0, 1.0)
	if _hero_mat != null:
		_hero_mat.set_shader_parameter("signal", val)
		_hero_mat.set_shader_parameter("signal_color", color)
	for am: MeshInstance3D in _armor_meshes:
		if is_instance_valid(am) and am.material_override is ShaderMaterial:
			var sm := am.material_override as ShaderMaterial
			sm.set_shader_parameter("signal", val)
			sm.set_shader_parameter("signal_color", color)
	_set_subtree_mat_param(_weapon_pivot, "signal", val)
	_set_subtree_mat_param(_weapon_pivot, "signal_color", color)
	_set_subtree_mat_param(_shield_pivot, "signal", val)
	_set_subtree_mat_param(_shield_pivot, "signal_color", color)


func _set_subtree_mat_param(node: Node, param: String, value: Variant) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override is ShaderMaterial:
			(mi.material_override as ShaderMaterial).set_shader_parameter(param, value)
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var sm := mi.get_surface_override_material(si) as ShaderMaterial
				if sm != null:
					sm.set_shader_parameter(param, value)
	for c in node.get_children():
		_set_subtree_mat_param(c, param, value)


func cleanup() -> void:
	_unregister_lantern_light()
	_light_budget_mgr = null


# --- Skinned 3D armor sets (adapted from Abyss Venture HeroLook, strictly Slime Style) ---

static func clear_armor_caches() -> void:
	_armour_parts_cache.clear()
	_armour_bodies_cache.clear()
	_armour_sets_cache.clear()
	_armour_cuts_cache.clear()
	_armour_plain_skins_cache.clear()


static func resolve_armor_set_name(item_id: String) -> String:
	var id_low: String = item_id.strip_edges().to_lower()
	if id_low.is_empty():
		return ""
	if id_low.begins_with("hide_") or id_low.contains("barkwarden"):
		return "barkwarden"
	if id_low.begins_with("copper_") or id_low.contains("sanctum"):
		return "sanctum"
	if id_low.begins_with("fungal_") or id_low.contains("matriarch"):
		return "matriarch"
	if id_low.begins_with("aether_"):
		return "aether"
	if id_low.begins_with("crypt_") or id_low.contains("nightmantle"):
		return "nightmantle"
	if id_low.begins_with("sunsteel_") or id_low.contains("sandking"):
		return "sandking"
	if id_low.contains("shelfplate"):
		return "shelfplate"
	if id_low.contains("tidewoven"):
		return "tidewoven"
	return ""


func get_equipped_armor() -> Dictionary:
	return {
		"head": _equipped_armor_head,
		"chest": _equipped_armor_chest,
		"legs": _equipped_armor_legs,
	}


func get_active_armor_sets() -> Dictionary:
	return {
		"head": resolve_armor_set_name(_equipped_armor_head),
		"chest": resolve_armor_set_name(_equipped_armor_chest),
		"legs": resolve_armor_set_name(_equipped_armor_legs),
	}


func set_equipped_armor(head_id: String, chest_id: String, legs_id: String) -> void:
	ensure_built()
	var h_norm: String = head_id.strip_edges().to_lower()
	var c_norm: String = chest_id.strip_edges().to_lower()
	var l_norm: String = legs_id.strip_edges().to_lower()
	_equipped_armor_head = h_norm
	_equipped_armor_chest = c_norm
	_equipped_armor_legs = l_norm
	_armor_state_applied = true

	var head_set: String = resolve_armor_set_name(h_norm)
	var chest_set: String = resolve_armor_set_name(c_norm)
	var legs_set: String = resolve_armor_set_name(l_norm)
	var key: String = "%s|%s|%s" % [head_set, chest_set, legs_set]
	if key == _armor_key:
		return
	_armor_key = key

	if _using_fallback_rig or model_root == null or skeleton == null:
		if _using_fallback_rig:
			var dye_set: String = chest_set if not chest_set.is_empty() else (legs_set if not legs_set.is_empty() else head_set)
			var fb_pal: Dictionary = ARMOUR_LOOKS.get(dye_set, BARE_ARMOUR_DYE) as Dictionary
			_tint_fallback_rig(
				fb_pal["cloth"] as Color,
				fb_pal["cream"] as Color,
				fb_pal["leather"] as Color,
				fb_pal["steel"] as Color
			)
		return

	var body: MeshInstance3D = _ensure_hero_body_ref()
	if body == null:
		return

	_clear_armor_meshes()

	# Strip hero's default Vanguard pauldron/straps/bracers/cuffs/cape so worn gear or bare rags show cleanly.
	var strip_parts: Array = ["Straps", "Pauldron", "Bracers", "Cuffs", "Cape"]
	var bare_mesh: ArrayMesh = _armour_body_without(strip_parts)
	if bare_mesh != null and _armour_parts_cache.has("Body"):
		body.mesh = bare_mesh
		var body_skin: Skin = (_armour_parts_cache["Body"] as Dictionary).get("skin") as Skin
		if body_skin != null:
			body.skin = body_skin

	# Map head/chest/legs slots onto HeroLook armor regions (chest+arms+cape, legs, optional hood/mantle cloak).
	var pieces: Dictionary = {}
	if not chest_set.is_empty():
		pieces["chest"] = chest_set
		pieces["arms"] = chest_set
		pieces["cape"] = chest_set
	if not legs_set.is_empty():
		pieces["legs"] = legs_set
	if not head_set.is_empty() and chest_set.is_empty():
		pieces["cape"] = head_set

	# Apply matching base-cloth dye (humble ragged tunic when bare).
	var chest_pal: Dictionary = ARMOUR_LOOKS.get(chest_set, BARE_ARMOUR_DYE) as Dictionary
	var legs_pal: Dictionary = ARMOUR_LOOKS.get(legs_set, chest_pal) as Dictionary
	if _hero_mat != null:
		if _dye_mask_tex != null:
			_hero_mat.set_shader_parameter("dye_mask", _dye_mask_tex)
			_hero_mat.set_shader_parameter("dye_cloth", chest_pal["cloth"] as Color)
			_hero_mat.set_shader_parameter("dye_cream", chest_pal["cream"] as Color)
			_hero_mat.set_shader_parameter("dye_steel", chest_pal["steel"] as Color)
			_hero_mat.set_shader_parameter("dye_leather", legs_pal["leather"] as Color)
		else:
			_hero_mat.set_shader_parameter("dye_cloth", Color(0.0, 0.0, 0.0, 0.0))
			_hero_mat.set_shader_parameter("dye_cream", Color(0.0, 0.0, 0.0, 0.0))
			_hero_mat.set_shader_parameter("dye_leather", Color(0.0, 0.0, 0.0, 0.0))
			_hero_mat.set_shader_parameter("dye_steel", Color(0.0, 0.0, 0.0, 0.0))
		if not head_set.is_empty():
			var head_pal: Dictionary = ARMOUR_LOOKS.get(head_set, BARE_ARMOUR_DYE) as Dictionary
			_hero_mat.set_shader_parameter("rim_color", (head_pal["glow"] as Color).lerp(Color.WHITE, 0.15))
			_hero_mat.set_shader_parameter("rim_intensity", 0.22)
		else:
			_hero_mat.set_shader_parameter("rim_color", Color(0.72, 0.97, 1.0, 1.0))
			_hero_mat.set_shader_parameter("rim_intensity", 0.16)

	# Group requested pieces by source armor set and attach skinned meshes cleanly to skeleton.
	var by_set: Dictionary = {}
	for part_name: String in pieces.keys():
		var sname: String = str(pieces[part_name])
		if not ARMOUR_LOOKS.has(sname):
			continue
		var arr: Array = by_set.get(sname, []) as Array
		arr.append(part_name)
		by_set[sname] = arr

	for sname_v: Variant in by_set.keys():
		var sname: String = str(sname_v)
		var req_parts: Array = by_set[sname] as Array
		var look: Dictionary = ARMOUR_LOOKS[sname] as Dictionary
		var set_data: Dictionary = _load_armour_set(sname)
		if set_data.is_empty():
			continue
		var has_cape: bool = "cape" in req_parts
		if has_cape:
			_add_armour_bones(skeleton, set_data.get("cape_bones", []) as Array)

		var solid_parts: Array = req_parts.filter(func(p: String) -> bool: return p != "cape")
		var solid_mesh: Mesh = set_data.get("solid_mesh") as Mesh
		var solid_skin: Skin = set_data.get("solid_skin") as Skin
		if solid_mesh != null and solid_skin != null and (not solid_parts.is_empty() or (has_cape and look.has("back_is_cape"))):
			var full_set: bool = req_parts.size() >= ARMOUR_PARTS.size()
			var use_mesh: Mesh = solid_mesh if full_set else _cut_armour_mesh(
				sname,
				solid_mesh,
				solid_skin,
				req_parts,
				bool(look.get("back_is_cape", false)),
				bool(look.get("kilt", false))
			)
			if use_mesh != null:
				var use_skin: Skin = solid_skin if has_cape else _plain_armour_skin(sname, solid_skin)
				_attach_armor_mesh("HeroArmor_Solid_" + sname, use_mesh, use_skin, _make_armour_material(sname, look))

		var cape_mesh: Mesh = set_data.get("cape_mesh") as Mesh
		var cape_skin: Skin = set_data.get("cape_skin") as Skin
		if has_cape and cape_mesh != null and cape_skin != null:
			_attach_armor_mesh("HeroArmor_Cape_" + sname, cape_mesh, cape_skin, _make_armour_material(sname + "_cape", look))


func _ensure_hero_body_ref() -> MeshInstance3D:
	if _hero_body_mi != null and is_instance_valid(_hero_body_mi):
		return _hero_body_mi
	if model_root == null:
		return null
	_hero_body_mi = model_root.find_child(HERO_BODY_MESH_NAME, true, false) as MeshInstance3D
	if _hero_body_mi != null:
		_hero_own_mesh = _hero_body_mi.mesh
		_hero_own_skin = _hero_body_mi.skin
	return _hero_body_mi


func _clear_armor_meshes() -> void:
	for am: MeshInstance3D in _armor_meshes:
		if is_instance_valid(am):
			if am.get_parent() != null:
				am.get_parent().remove_child(am)
			am.queue_free()
	_armor_meshes.clear()
	if _hero_body_mi != null and is_instance_valid(_hero_body_mi) and _hero_own_mesh != null:
		_hero_body_mi.mesh = _hero_own_mesh
		if _hero_own_skin != null:
			_hero_body_mi.skin = _hero_own_skin


func _attach_armor_mesh(node_name: String, mesh: Mesh, skin: Skin, mat: ShaderMaterial) -> void:
	if skeleton == null or mesh == null or mat == null:
		return
	var worn := MeshInstance3D.new()
	worn.name = node_name
	worn.mesh = mesh
	if skin != null:
		worn.skin = skin
	worn.material_override = mat
	worn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	worn.add_to_group("hero_armor")
	skeleton.add_child(worn)
	worn.skeleton = worn.get_path_to(skeleton)
	_armor_meshes.append(worn)


func _make_armour_material(tex_stem: String, look: Dictionary) -> ShaderMaterial:
	var albedo_tex: Texture2D = _load_tex(ARMOUR_DIR + tex_stem + "_albedo.png")
	var metal_tex: Texture2D = _load_tex(ARMOUR_DIR + tex_stem + "_metal.png")
	var glow_tex: Texture2D = _load_tex(ARMOUR_DIR + tex_stem + "_glow.png")
	var tint: Color = look.get("tint", Color.WHITE) as Color
	var opts: Dictionary = {
		"base_color": tint,
		"use_texture": albedo_tex != null,
		"albedo_tex": albedo_tex,
		"albedo_saturation": 1.10,
		"rim_color": look.get("glow", Color(0.76, 0.94, 1.0, 1.0)) as Color,
		"rim_intensity": 0.18,
		"edge_strength": 0.56,
		"dye_cloth": Color(0.0, 0.0, 0.0, 0.0),
		"dye_cream": Color(0.0, 0.0, 0.0, 0.0),
		"dye_leather": Color(0.0, 0.0, 0.0, 0.0),
		"dye_steel": Color(0.0, 0.0, 0.0, 0.0),
	}
	if metal_tex != null:
		opts["use_metallic_map"] = true
		opts["metallic_tex"] = metal_tex
	if glow_tex != null:
		opts["use_emissive_map"] = true
		opts["emissive_tex"] = glow_tex
		opts["emissive_tint"] = look.get("glow", Color.WHITE) as Color
		opts["emissive_strength"] = float(look.get("shine", 1.1))
	var mat: ShaderMaterial = null
	if _slime_mat_script != null and _slime_mat_script.has_method("make_hero_cel"):
		mat = _slime_mat_script.call("make_hero_cel", opts) as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		var sh := ResourceLoader.load(SHADER_HERO_CEL_PATH) as Shader
		if sh != null:
			mat.shader = sh
		mat.set_shader_parameter("base_color", tint)
		if albedo_tex != null:
			mat.set_shader_parameter("use_texture", true)
			mat.set_shader_parameter("albedo_tex", albedo_tex)
		if metal_tex != null:
			mat.set_shader_parameter("use_metallic_map", true)
			mat.set_shader_parameter("metallic_tex", metal_tex)
		if glow_tex != null:
			mat.set_shader_parameter("use_emissive_map", true)
			mat.set_shader_parameter("emissive_tex", glow_tex)
			mat.set_shader_parameter("emissive_tint", look.get("glow", Color.WHITE) as Color)
			mat.set_shader_parameter("emissive_strength", float(look.get("shine", 1.1)))
		mat.set_shader_parameter("dye_cloth", Color(0.0, 0.0, 0.0, 0.0))
		mat.set_shader_parameter("dye_cream", Color(0.0, 0.0, 0.0, 0.0))
		mat.set_shader_parameter("dye_leather", Color(0.0, 0.0, 0.0, 0.0))
		mat.set_shader_parameter("dye_steel", Color(0.0, 0.0, 0.0, 0.0))
	mat.next_pass = null
	return mat


static func _add_armour_bones(sk: Skeleton3D, bone_specs: Array) -> void:
	if sk == null:
		return
	for spec_v: Variant in bone_specs:
		if not (spec_v is Dictionary):
			continue
		var spec := spec_v as Dictionary
		var bn: String = str(spec.get("name", ""))
		var parent_name: String = str(spec.get("parent", ""))
		var rest: Transform3D = spec.get("rest", Transform3D.IDENTITY) as Transform3D
		if bn.is_empty():
			continue
		var idx: int = sk.find_bone(bn)
		if idx < 0:
			sk.add_bone(bn)
			idx = sk.find_bone(bn)
		if idx < 0:
			continue
		var parent_idx: int = sk.find_bone(parent_name) if not parent_name.is_empty() else -1
		if parent_idx >= 0 and parent_idx != idx:
			sk.set_bone_parent(idx, parent_idx)
		sk.set_bone_rest(idx, rest)
		sk.reset_bone_pose(idx)


static func _armour_part_of_bone(bone_name: String) -> String:
	if bone_name.begins_with("Cape") or bone_name == "Crown":
		return "cape"
	if bone_name.contains("ForeArm") or bone_name.contains("Hand"):
		return "arms"
	if bone_name.contains("Leg") or bone_name.contains("Foot") or bone_name.contains("Toe"):
		return "legs"
	return "chest"


static func _cut_armour_mesh(
	set_name_: String,
	solid_mesh: Mesh,
	solid_skin: Skin,
	parts: Array,
	back_is_cape: bool,
	kilt: bool
) -> ArrayMesh:
	var key: String = set_name_ + " " + ",".join(parts)
	if _armour_cuts_cache.has(key):
		return _armour_cuts_cache[key] as ArrayMesh
	if solid_mesh == null or solid_skin == null or solid_mesh.get_surface_count() <= 0:
		_armour_cuts_cache[key] = null
		return null
	var here := PackedByteArray()
	var hips := PackedByteArray()
	var spine_idx: int = -1
	for b in range(solid_skin.get_bind_count()):
		var bname: String = String(solid_skin.get_bind_name(b))
		here.append(int(_armour_part_of_bone(bname) in parts))
		hips.append(int(bname.ends_with("Hips") or bname.ends_with("UpLeg")))
		if back_is_cape and bname.ends_with("Spine2"):
			spine_idx = b
	var arrays: Array = solid_mesh.surface_get_arrays(0)
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null or arrays[Mesh.ARRAY_INDEX] == null:
		_armour_cuts_cache[key] = null
		return null
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vcount: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	if vcount <= 0:
		_armour_cuts_cache[key] = null
		return null
	var per: int = bones.size() / vcount
	var stays := PackedInt32Array()
	for i in range(0, idx.size(), 3):
		var v: int = idx[i] * per
		var top: int = v
		for k in range(v + 1, v + per):
			if weights[k] > weights[top] + 0.001:
				top = k
		var b_idx: int = bones[top]
		if b_idx < 0 or b_idx >= here.size():
			continue
		var keep: bool = here[b_idx] == 1
		if b_idx == spine_idx and weights[top] > 0.55 and weights[top] < 0.95:
			keep = "cape" in parts
		if kilt:
			var low: float = 0.0
			for k in range(v, v + per):
				var kb: int = bones[k]
				if kb >= 0 and kb < hips.size():
					low += weights[k] * float(hips[kb])
			if low > 0.9:
				keep = "legs" in parts
		if keep:
			stays.append_array(idx.slice(i, i + 3))
	var out: ArrayMesh = null
	if not stays.is_empty():
		arrays[Mesh.ARRAY_INDEX] = stays
		out = ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_armour_cuts_cache[key] = out
	return out


static func _plain_armour_skin(set_name_: String, skin: Skin) -> Skin:
	if not _armour_plain_skins_cache.has(set_name_):
		var dup := skin.duplicate() as Skin
		for b in range(dup.get_bind_count()):
			if _armour_part_of_bone(String(dup.get_bind_name(b))) == "cape":
				dup.set_bind_name(b, "mixamorig_Spine2")
		_armour_plain_skins_cache[set_name_] = dup
	return _armour_plain_skins_cache[set_name_] as Skin


static func _load_armour_set(set_name_: String) -> Dictionary:
	if set_name_.is_empty():
		return {}
	if _armour_sets_cache.has(set_name_):
		return _armour_sets_cache[set_name_] as Dictionary
	var data: Dictionary = {}
	var path: String = ARMOUR_DIR + set_name_ + ".glb"
	if ResourceLoader.exists(path):
		var packed := ResourceLoader.load(path) as PackedScene
		if packed != null:
			var src: Node = packed.instantiate()
			if src != null:
				var solid := src.find_child("Solid", true, false) as MeshInstance3D
				if solid != null:
					data["solid_mesh"] = solid.mesh
					data["solid_skin"] = solid.skin
				var cape := src.find_child("Cape", true, false) as MeshInstance3D
				if cape != null:
					data["cape_mesh"] = cape.mesh
					data["cape_skin"] = cape.skin
				var cape_bones: Array = []
				var sks: Array[Node] = src.find_children("*", "Skeleton3D", true, false)
				if not sks.is_empty():
					var from_sk := sks[0] as Skeleton3D
					if from_sk != null:
						for b in range(from_sk.get_bone_count()):
							var bn: String = from_sk.get_bone_name(b)
							if bn.begins_with("Cape") or bn == "Crown":
								var pb: int = from_sk.get_bone_parent(b)
								cape_bones.append({
									"name": bn,
									"parent": from_sk.get_bone_name(pb) if pb >= 0 else "",
									"rest": from_sk.get_bone_rest(b),
								})
				data["cape_bones"] = cape_bones
				src.free()
	_armour_sets_cache[set_name_] = data
	return data


static func _armour_body_without(off: Array) -> ArrayMesh:
	if _armour_parts_cache.is_empty():
		var path: String = ARMOUR_DIR + "hero_parts.glb"
		if not ResourceLoader.exists(path):
			return null
		var packed := ResourceLoader.load(path) as PackedScene
		if packed == null:
			return null
		var src: Node = packed.instantiate()
		if src == null:
			return null
		for m: Node in src.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			_armour_parts_cache[String(mi.name)] = {"mesh": mi.mesh, "skin": mi.skin}
		src.free()
	if _armour_parts_cache.is_empty():
		return null
	var keep_names: Array = _armour_parts_cache.keys().filter(func(n: String) -> bool: return not (n in off))
	return _merge_armour_parts(keep_names)


static func _merge_armour_parts(names: Array) -> ArrayMesh:
	if names.is_empty():
		return null
	var key: String = ",".join(names)
	if _armour_bodies_cache.has(key):
		return _armour_bodies_cache[key] as ArrayMesh
	var all_arr: Array = []
	for name_v: Variant in names:
		var pname: String = str(name_v)
		if not _armour_parts_cache.has(pname):
			continue
		var part_mesh: Mesh = (_armour_parts_cache[pname] as Dictionary).get("mesh") as Mesh
		if part_mesh == null or part_mesh.get_surface_count() <= 0:
			continue
		var part_arr: Array = part_mesh.surface_get_arrays(0)
		if all_arr.is_empty():
			all_arr = part_arr
			continue
		var base_idx: int = (all_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			if all_arr[k] != null and part_arr[k] != null:
				all_arr[k].append_array(part_arr[k])
		var part_idx: PackedInt32Array = part_arr[Mesh.ARRAY_INDEX]
		for i in range(part_idx.size()):
			part_idx[i] += base_idx
		(all_arr[Mesh.ARRAY_INDEX] as PackedInt32Array).append_array(part_idx)
	if all_arr.is_empty():
		return null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all_arr)
	_armour_bodies_cache[key] = out
	return out


# --- Internal build helpers ---

func _build_hero_model() -> void:
	var packed: PackedScene = null
	if ResourceLoader.exists(HERO_GLB_PATH):
		packed = ResourceLoader.load(HERO_GLB_PATH) as PackedScene
	if packed != null:
		model_root = packed.instantiate() as Node3D
	if model_root != null:
		_using_fallback_rig = false
		model_root.name = "HeroModel"
		# hero_vanguard_v3.glb is authored facing +Z at 1.80 m height with feet at y = 0.0.
		model_root.rotation.y = PI
		visual_root.add_child(model_root)
		_apply_material_recursive(model_root, _hero_mat)
		anim_player = _find_node_of_type(model_root, "AnimationPlayer") as AnimationPlayer
		skeleton = _find_node_of_type(model_root, "Skeleton3D") as Skeleton3D
		_configure_animation_loops()
		_play_anim_safe("idle", 1.0, true)
	else:
		_using_fallback_rig = true
		model_root = _build_fallback_capsule_rig()
		model_root.name = "HeroFallbackModel"
		visual_root.add_child(model_root)


func _configure_animation_loops() -> void:
	if anim_player == null:
		return
	var lib: AnimationLibrary = anim_player.get_animation_library("")
	if lib == null:
		return
	for cname: String in LOOPING_CLIPS:
		if lib.has_animation(cname):
			lib.get_animation(cname).loop_mode = Animation.LOOP_LINEAR
	for cname: String in ONESHOT_CLIPS:
		if lib.has_animation(cname):
			lib.get_animation(cname).loop_mode = Animation.LOOP_NONE


func _attach_sockets() -> void:
	var w_sock: Dictionary = _sockets_cache.get("Socket_Weapon_R", {}) as Dictionary
	var sh_sock: Dictionary = _sockets_cache.get("Socket_Shield_L", {}) as Dictionary
	_using_v3_sockets = (not w_sock.is_empty()) and (not sh_sock.is_empty()) and skeleton != null
	var inv_sc: float = _get_skeleton_inv_scale()

	# Weapon hand socket (right hand).
	var w_bone: String = str(w_sock.get("bone", "mixamorig_RightHand"))
	var w_parent: Node3D = _make_bone_attachment(w_bone, visual_root)
	weapon_hand = Node3D.new()
	weapon_hand.name = "weapon_hand"
	w_parent.add_child(weapon_hand)
	_weapon_pivot = Node3D.new()
	_weapon_pivot.name = "WeaponPivot"
	weapon_hand.add_child(_weapon_pivot)
	if _using_v3_sockets and w_parent is BoneAttachment3D:
		_apply_socket_transform(weapon_hand, _weapon_pivot, w_sock, inv_sc)
	else:
		weapon_hand.position = Vector3(0.42, 1.02, -0.18)

	# Shield hand socket (left forearm).
	var sh_bone: String = str(sh_sock.get("bone", "mixamorig_LeftForeArm"))
	var sh_parent: Node3D = _make_bone_attachment(sh_bone, visual_root)
	shield_hand = Node3D.new()
	shield_hand.name = "shield_hand"
	sh_parent.add_child(shield_hand)
	_shield_pivot = Node3D.new()
	_shield_pivot.name = "ShieldPivot"
	shield_hand.add_child(_shield_pivot)
	if _using_v3_sockets and sh_parent is BoneAttachment3D:
		_apply_socket_transform(shield_hand, _shield_pivot, sh_sock, inv_sc)
	else:
		shield_hand.position = Vector3(-0.42, 1.05, -0.14)

	# Back glider socket: rest-compensated onto Spine2 so +Y is up and +Z is behind the back.
	back_glider = _make_aligned_bone_socket("mixamorig_Spine2", Vector3(0.0, 1.36, 0.24), "back_glider")

	# Hip lantern socket: rest-compensated onto Hips at right-front belt so it lights the path and stays visible.
	hip_lantern = _make_aligned_bone_socket("mixamorig_Hips", Vector3(0.38, 0.95, -0.06), "hip_lantern")


func _make_bone_attachment(bone_name: String, fallback_parent: Node3D) -> Node3D:
	if skeleton != null and skeleton.find_bone(bone_name) != -1:
		var ba := BoneAttachment3D.new()
		ba.name = "Attach_" + bone_name
		ba.bone_name = bone_name
		skeleton.add_child(ba)
		return ba
	return fallback_parent


func _make_aligned_bone_socket(bone_name: String, visual_rest_pos: Vector3, sock_name: String) -> Node3D:
	var sock := Node3D.new()
	sock.name = sock_name
	if skeleton != null:
		var idx: int = skeleton.find_bone(bone_name)
		if idx != -1:
			var ba := BoneAttachment3D.new()
			ba.name = "Attach_" + sock_name
			ba.bone_name = bone_name
			skeleton.add_child(ba)
			var bone_to_visual: Transform3D = _compute_to_ancestor_transform(skeleton, visual_root) * skeleton.get_bone_global_rest(idx)
			sock.transform = bone_to_visual.affine_inverse() * Transform3D(Basis.IDENTITY, visual_rest_pos)
			ba.add_child(sock)
			return sock
	sock.position = visual_rest_pos
	visual_root.add_child(sock)
	return sock


func _compute_to_ancestor_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform


func _get_skeleton_inv_scale() -> float:
	if skeleton == null:
		return 1.0
	var p: Node = skeleton.get_parent()
	if p is Node3D:
		return 1.0 / maxf(0.001, (p as Node3D).scale.y)
	return 1.0


static func _apply_socket_transform(socket_root: Node3D, gear_pivot: Node3D, sock: Dictionary, inv_sc: float) -> void:
	var p: Array = sock.get("position_m", [0.0, 0.0, 0.0]) as Array
	var q: Array = sock.get("quat_xyzw", [0.0, 0.0, 0.0, 1.0]) as Array
	var sc: Array = sock.get("scale", [1.0, 1.0, 1.0]) as Array
	socket_root.position = Vector3(float(p[0]), float(p[1]), float(p[2])) * inv_sc
	socket_root.basis = Basis(Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3]))) * Basis.from_scale(Vector3.ONE * inv_sc)
	gear_pivot.position = Vector3.ZERO
	gear_pivot.basis = Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(float(sc[0]), float(sc[1]), float(sc[2])))


# --- Stylized Slime-Style glider wings ---

func _build_glider_rig() -> void:
	_glider_root = Node3D.new()
	_glider_root.name = "GliderVisual"
	_glider_root.visible = false
	back_glider.add_child(_glider_root)

	_glider_sail_mat = _make_cel_material({
		"base_color": Color(0.84, 0.78, 0.65, 1.0),
		"gloss": 0.0,
		"self_glow": 0.14,
		"edge_strength": 0.42,
		"under_fade": 0.24,
	})
	_glider_trim_mat = _make_cel_material({
		"base_color": Color(0.60, 0.41, 0.25, 1.0),
		"gloss": 0.18,
		"self_glow": 0.14,
		"edge_strength": 0.50,
	})
	# Use anime_cel_hero (cull_disabled, dye alphas zeroed) on thin sail shells as extra safeguard.
	var two_sided := ResourceLoader.load(SHADER_HERO_CEL_PATH) as Shader
	if two_sided != null and _glider_sail_mat != null:
		_glider_sail_mat.shader = two_sided
		_glider_sail_mat.set_shader_parameter("dye_cloth", Color(0.0, 0.0, 0.0, 0.0))
		_glider_sail_mat.set_shader_parameter("dye_cream", Color(0.0, 0.0, 0.0, 0.0))
		_glider_sail_mat.set_shader_parameter("dye_leather", Color(0.0, 0.0, 0.0, 0.0))
		_glider_sail_mat.set_shader_parameter("dye_steel", Color(0.0, 0.0, 0.0, 0.0))

	_glider_glb_holder = Node3D.new()
	_glider_glb_holder.name = "GliderGlbHolder"
	_glider_glb_holder.visible = false
	_glider_root.add_child(_glider_glb_holder)

	_glider_procedural_root = Node3D.new()
	_glider_procedural_root.name = "GliderProceduralFallback"
	_glider_root.add_child(_glider_procedural_root)

	# Compact central spine pack / keel spar.
	var keel := MeshInstance3D.new()
	var km := CylinderMesh.new()
	km.top_radius = 0.026
	km.bottom_radius = 0.040
	km.height = 0.88
	km.radial_segments = 10
	keel.mesh = km
	keel.rotation.x = PI * 0.5
	keel.position = Vector3(0.0, 0.02, 0.08)
	keel.material_override = _glider_trim_mat
	_glider_procedural_root.add_child(keel)

	var clasp := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.22, 0.12, 0.16)
	clasp.mesh = cm
	clasp.position = Vector3(0.0, 0.0, -0.02)
	clasp.material_override = _glider_trim_mat
	_glider_procedural_root.add_child(clasp)

	_glider_left_wing = _build_glider_wing_half(-1.0)
	_glider_right_wing = _build_glider_wing_half(1.0)
	_glider_procedural_root.add_child(_glider_left_wing)
	_glider_procedural_root.add_child(_glider_right_wing)
	_apply_glider_pose(0.0, 0.0)


func _ensure_glider_glb_loaded(tier: int) -> bool:
	if _glider_glb_holder == null:
		return false
	if _glider_glb_tier == tier and _glider_glb_holder.get_child_count() > 0:
		return true
	var glb_path: String = str(GLIDER_GLB_PATHS.get(tier, ""))
	if glb_path.is_empty() or not ResourceLoader.exists(glb_path):
		return false
	var inst: Node3D = _instantiate_glb(glb_path)
	if inst == null:
		return false
	_clear_children(_glider_glb_holder)
	inst.name = "SculptedGliderT%d" % tier
	_glider_glb_holder.add_child(inst)
	_glider_glb_tier = tier
	_style_glider_glb(inst)
	return true


func _style_glider_glb(root: Node3D) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		var m_low: String = mi.name.to_lower()
		for si in range(mi.mesh.get_surface_count()):
			var src: Material = mi.mesh.surface_get_material(si)
			var s_low: String = src.resource_name.to_lower() if src != null else ""
			var is_sail: bool = (
				s_low.contains("fabric")
				or s_low.contains("sail")
				or s_low.contains("wing")
				or s_low.contains("membrane")
				or m_low.contains("fabric")
				or m_low.contains("sail")
				or m_low.contains("membrane")
			)
			mi.set_surface_override_material(si, _glider_sail_mat if is_sail else _glider_trim_mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _build_glider_wing_half(side_sign: float) -> Node3D:
	var wing := Node3D.new()
	wing.name = "GliderWingR" if side_sign > 0.0 else "GliderWingL"

	var sail := MeshInstance3D.new()
	sail.mesh = _build_curved_sail_mesh(side_sign)
	sail.material_override = _glider_sail_mat
	sail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	wing.add_child(sail)

	# Tapered leading-edge curved wooden/gilded spar swept back slightly.
	var spar := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.011
	sm.bottom_radius = 0.026
	sm.height = 1.62
	sm.radial_segments = 8
	spar.mesh = sm
	spar.position = Vector3(side_sign * 0.78, 0.14, 0.0)
	spar.rotation = Vector3(0.0, side_sign * -0.26, -side_sign * 1.46)
	spar.material_override = _glider_trim_mat
	wing.add_child(spar)

	# Mid-wing curved rib.
	var rib := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.009
	rm.bottom_radius = 0.014
	rm.height = 0.62
	rm.radial_segments = 6
	rib.mesh = rm
	rib.position = Vector3(side_sign * 0.68, 0.13, 0.24)
	rib.rotation = Vector3(PI * 0.5, side_sign * 0.14, 0.0)
	rib.material_override = _glider_trim_mat
	wing.add_child(rib)
	return wing


func _build_curved_sail_mesh(side_sign: float) -> ArrayMesh:
	var segs_u: int = 10
	var segs_v: int = 4
	var half_span: float = 1.62
	var thickness: float = 0.016
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idxs := PackedInt32Array()

	# Build a smooth swept, tapered cambered top and bottom shell so wings read sleekly from every angle.
	for layer in range(2):
		var y_off: float = thickness * 0.5 if layer == 0 else -thickness * 0.5
		var base_idx: int = verts.size()
		for iu in range(segs_u + 1):
			var u: float = float(iu) / float(segs_u)
			var x: float = side_sign * (0.06 + u * half_span)
			var arch_y: float = sin(u * PI * 0.82) * 0.24 - u * u * 0.10
			var lead_z: float = -0.22 + u * 0.42 + u * u * 0.12
			var chord: float = 0.78 * (1.0 - 0.72 * u) + sin(u * PI) * 0.16
			for iv in range(segs_v + 1):
				var v: float = float(iv) / float(segs_v)
				var z: float = lead_z + v * chord
				var camber: float = sin(v * PI) * 0.09 * (1.0 - 0.40 * u)
				var scallop: float = -0.07 * sin(u * PI * 3.0) * v * v
				verts.append(Vector3(x, arch_y + camber + y_off, z + scallop))
				norms.append(Vector3(0.0, 1.0 if layer == 0 else -1.0, 0.0))
				uvs.append(Vector2(u, v))
		var row: int = segs_v + 1
		for iu in range(segs_u):
			for iv in range(segs_v):
				var a: int = base_idx + iu * row + iv
				var b: int = a + row
				var c: int = b + 1
				var d: int = a + 1
				var flip: bool = (side_sign < 0.0) != (layer == 1)
				if flip:
					idxs.append_array([a, c, b, a, d, c])
				else:
					idxs.append_array([a, b, c, a, c, d])

	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idxs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


func _apply_glider_pose(pitch: float, bank: float) -> void:
	if _glider_root == null:
		return
	var open_t: float = clampf(_glider_open_blend, 0.0, 1.0)
	var ease_t: float = open_t * open_t * (3.0 - 2.0 * open_t)
	# Lifted and set back behind shoulders with slight nose-up tilt when deployed;
	# folded compactly (shoulder-width flat pack) behind cloak when stowed on foot.
	_glider_root.position = Vector3(0.0, lerpf(0.02, 0.44, ease_t), lerpf(0.14, 0.22, ease_t))
	_glider_root.rotation = Vector3(
		lerpf(0.12, clampf(pitch * 0.45, -0.55, 0.45), ease_t),
		0.0,
		clampf(bank * 0.35, -0.45, 0.45) * ease_t
	)
	var glb_active: bool = _glider_glb_holder != null and _glider_glb_holder.visible
	if glb_active:
		var fold_s: Vector3 = Vector3(lerpf(0.14, 1.0, ease_t), lerpf(0.36, 1.0, ease_t), lerpf(0.30, 1.0, ease_t))
		_glider_glb_holder.scale = fold_s
		_glider_glb_holder.rotation = Vector3(lerpf(1.42, 0.17, ease_t), 0.0, 0.0)
		return
	if _glider_left_wing == null or _glider_right_wing == null:
		return
	var fold_scale_x: float = lerpf(0.18, 1.0, ease_t)
	var fold_scale_z: float = lerpf(0.55, 1.0, ease_t)
	var spec: Dictionary = GLIDER_TIER_SPECS.get(maxi(_glider_tier, 1), GLIDER_TIER_SPECS[1]) as Dictionary
	var span_ratio: float = float(spec["span"]) / 1.62
	var chord_ratio: float = float(spec["chord"]) / 0.82

	_glider_left_wing.scale = Vector3(span_ratio * fold_scale_x, 1.0, chord_ratio * fold_scale_z)
	_glider_right_wing.scale = Vector3(span_ratio * fold_scale_x, 1.0, chord_ratio * fold_scale_z)
	_glider_left_wing.rotation = Vector3(lerpf(0.58, 0.0, ease_t), lerpf(1.18, 0.0, ease_t), lerpf(1.12, 0.08, ease_t))
	_glider_right_wing.rotation = Vector3(lerpf(0.58, 0.0, ease_t), lerpf(-1.18, 0.0, ease_t), lerpf(-1.12, -0.08, ease_t))


# --- Atmospheric sunless hip lantern ---

func _build_lantern_rig() -> void:
	_lantern_root = Node3D.new()
	_lantern_root.name = "HipLantern"
	_lantern_root.visible = false
	hip_lantern.add_child(_lantern_root)

	_lantern_frame_mat = _make_cel_material({
		"base_color": Color(0.48, 0.36, 0.24, 1.0),
		"gloss": 0.56,
		"self_glow": 0.14,
	})
	_lantern_glass_mat = _make_cel_material({
		"base_color": Color(1.0, 0.74, 0.36, 1.0),
		"self_glow": 0.95,
		"matte_shine": 0.45,
		"rim_intensity": 0.30,
	})

	var cap_top := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.036
	tm.bottom_radius = 0.072
	tm.height = 0.065
	tm.radial_segments = 6
	cap_top.mesh = tm
	cap_top.position = Vector3(0.0, 0.025, 0.0)
	cap_top.material_override = _lantern_frame_mat
	_lantern_root.add_child(cap_top)

	var core := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.052
	cm.bottom_radius = 0.044
	cm.height = 0.14
	cm.radial_segments = 6
	core.mesh = cm
	core.position = Vector3(0.0, -0.075, 0.0)
	core.material_override = _lantern_glass_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lantern_root.add_child(core)

	var cap_bot := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.058
	bm.bottom_radius = 0.030
	bm.height = 0.048
	bm.radial_segments = 6
	cap_bot.mesh = bm
	cap_bot.position = Vector3(0.0, -0.165, 0.0)
	cap_bot.material_override = _lantern_frame_mat
	_lantern_root.add_child(cap_bot)

	_lantern_light = OmniLight3D.new()
	_lantern_light.name = "HipLanternLight"
	_lantern_light.position = Vector3(0.06, -0.05, -0.08)
	_lantern_light.visible = false
	_lantern_light.shadow_enabled = false
	_lantern_light.omni_attenuation = 1.25
	_lantern_light.light_volumetric_fog_energy = 1.8
	_lantern_light.distance_fade_enabled = true
	_lantern_light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	_lantern_light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	_lantern_root.add_child(_lantern_light)


func _find_light_budget_manager() -> Node:
	if _light_budget_mgr != null and is_instance_valid(_light_budget_mgr):
		return _light_budget_mgr
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return null
	var direct: Node = tree.root.find_child("LightBudgetManager", true, false)
	if direct != null and direct.has_method("register_light"):
		_light_budget_mgr = direct
		return direct
	return null


func _register_lantern_light() -> void:
	if _lantern_light == null or not is_instance_valid(_lantern_light):
		return
	var mgr: Node = _find_light_budget_manager()
	if mgr != null and mgr.has_method("register_light"):
		mgr.call("register_light", _lantern_light, _light_priority, false)


func _unregister_lantern_light() -> void:
	if _lantern_light == null or not is_instance_valid(_lantern_light):
		return
	if _light_budget_mgr != null and is_instance_valid(_light_budget_mgr) and _light_budget_mgr.has_method("unregister_light"):
		_light_budget_mgr.call("unregister_light", _lantern_light)


# --- Weapon and shield helpers ---

func _resolve_weapon_config(item_id: String) -> Dictionary:
	if WEAPON_VISUALS.has(item_id):
		return (WEAPON_VISUALS[item_id] as Dictionary).duplicate()
	if item_id.contains("hammer"):
		return (WEAPON_VISUALS["build_hammer"] as Dictionary).duplicate()
	if item_id.contains("knife") or item_id.contains("dagger"):
		if item_id.contains("sunsteel"):
			return (WEAPON_VISUALS["sunsteel_knife"] as Dictionary).duplicate()
		if item_id.contains("aether"):
			return (WEAPON_VISUALS["aether_knife"] as Dictionary).duplicate()
		if item_id.contains("copper"):
			return (WEAPON_VISUALS["copper_knife"] as Dictionary).duplicate()
		return (WEAPON_VISUALS["flint_knife"] as Dictionary).duplicate()
	if item_id.contains("spear"):
		if item_id.contains("sunsteel"):
			return (WEAPON_VISUALS["sunsteel_spear"] as Dictionary).duplicate()
		if item_id.contains("aether"):
			return (WEAPON_VISUALS["aether_spear"] as Dictionary).duplicate()
		if item_id.contains("copper"):
			return (WEAPON_VISUALS["copper_spear"] as Dictionary).duplicate()
		return (WEAPON_VISUALS["flint_spear"] as Dictionary).duplicate()
	if item_id.contains("pickaxe"):
		if item_id.contains("sunsteel"):
			return (WEAPON_VISUALS["sunsteel_pickaxe"] as Dictionary).duplicate()
		if item_id.contains("aether"):
			return (WEAPON_VISUALS["aether_pickaxe"] as Dictionary).duplicate()
		return (WEAPON_VISUALS["flint_pickaxe"] as Dictionary).duplicate()
	if item_id.contains("axe"):
		if item_id.contains("sunsteel"):
			return (WEAPON_VISUALS["sunsteel_axe"] as Dictionary).duplicate()
		if item_id.contains("aether"):
			return (WEAPON_VISUALS["aether_axe"] as Dictionary).duplicate()
		if item_id.contains("copper"):
			return (WEAPON_VISUALS["copper_axe"] as Dictionary).duplicate()
		return (WEAPON_VISUALS["flint_axe"] as Dictionary).duplicate()
	if item_id.contains("obsidian"):
		return (WEAPON_VISUALS["obsidian_greatsword"] as Dictionary).duplicate()
	if item_id.contains("sunsteel") or item_id.contains("khafre"):
		return (WEAPON_VISUALS["sunsteel_blade"] as Dictionary).duplicate()
	if item_id.contains("ruinwake"):
		return (WEAPON_VISUALS["ruinwake_blade"] as Dictionary).duplicate()
	if item_id.contains("halberd"):
		return (WEAPON_VISUALS["fungal_halberd"] as Dictionary).duplicate()
	if item_id.contains("aether"):
		return (WEAPON_VISUALS["aether_longsword"] as Dictionary).duplicate()
	if item_id.contains("gale"):
		return (WEAPON_VISUALS["gale_sun_bow"] as Dictionary).duplicate()
	if item_id.contains("bow"):
		return (WEAPON_VISUALS["crude_bow"] as Dictionary).duplicate()
	return {"path": WEAPON_LONGSWORD_GLB, "scale": Vector3.ONE, "pos": Vector3.ZERO, "rot_deg": Vector3.ZERO, "gloss": 0.65}


func _resolve_shield_config(item_id: String) -> Dictionary:
	if SHIELD_VISUALS.has(item_id):
		return (SHIELD_VISUALS[item_id] as Dictionary).duplicate()
	if item_id.contains("tower"):
		return (SHIELD_VISUALS["carapace_tower_shield"] as Dictionary).duplicate()
	if item_id.contains("round"):
		return (SHIELD_VISUALS["copper_roundshield"] as Dictionary).duplicate()
	if item_id.contains("buckler"):
		return (SHIELD_VISUALS["wood_buckler"] as Dictionary).duplicate()
	if item_id.contains("aegis") or item_id.contains("sunsteel"):
		return (SHIELD_VISUALS["sunsteel_aegis"] as Dictionary).duplicate()
	return (SHIELD_VISUALS["aether_kite_shield"] as Dictionary).duplicate()


func _style_weapon_glb(inst: Node3D, model_path: String, cfg: Dictionary) -> void:
	_apply_cel_to_glb(inst, _build_preset_for_path(model_path, cfg))
	var albedo_override: Texture2D = _load_tex(str(cfg.get("albedo", "")))
	var metal_override: Texture2D = _load_tex(str(cfg.get("metal", "")))
	var em_override: Texture2D = _load_tex(str(cfg.get("emissive", "")))
	var map_mode: int = int(cfg.get("map_mode", 0))
	var is_longsword_v3: bool = model_path.ends_with("SM_HeroLongsword_v3.glb")

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(inst, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		var mb: AABB = mi.mesh.get_aabb()
		for si in range(mi.mesh.get_surface_count()):
			var mat := mi.get_surface_override_material(si) as ShaderMaterial
			if mat == null:
				mat = _make_cel_material()
				mi.set_surface_override_material(si, mat)
			if albedo_override != null:
				mat.set_shader_parameter("use_texture", true)
				mat.set_shader_parameter("albedo_tex", albedo_override)
				mat.set_shader_parameter("base_color", cfg.get("tint", Color.WHITE) as Color)
				if map_mode == 1:
					mat.set_shader_parameter("map_mode", 1)
					mat.set_shader_parameter("map_center", mb.get_center())
					var aspect: float = float(albedo_override.get_width()) / maxf(1.0, float(albedo_override.get_height()))
					mat.set_shader_parameter("map_size", Vector2(aspect, 1.0) * maxf(0.01, mb.size.y) * 1.04)
			elif cfg.has("tint"):
				var prev_col: Variant = mat.get_shader_parameter("base_color")
				var base_c: Color = prev_col as Color if prev_col is Color else Color.WHITE
				mat.set_shader_parameter("base_color", base_c * (cfg["tint"] as Color))
			if metal_override != null:
				mat.set_shader_parameter("use_metallic_map", true)
				mat.set_shader_parameter("metallic_tex", metal_override)
			if em_override != null:
				mat.set_shader_parameter("use_emissive_map", true)
				mat.set_shader_parameter("emissive_tex", em_override)
				mat.set_shader_parameter("emissive_tint", cfg.get("emissive_tint", Color.WHITE) as Color)
				mat.set_shader_parameter("emissive_strength", float(cfg.get("emissive_strength", 0.85)))
			if cfg.has("rim_color"):
				mat.set_shader_parameter("rim_color", cfg["rim_color"] as Color)
			if cfg.has("rim_intensity"):
				mat.set_shader_parameter("rim_intensity", float(cfg["rim_intensity"]))
			if is_longsword_v3:
				if si == 0:
					mat.set_shader_parameter("gloss", 0.0)
				elif si == 1:
					mat.set_shader_parameter("gloss", 0.65)
				elif si == 2:
					mat.set_shader_parameter("gloss", 0.0)
					mat.set_shader_parameter("matte_shine", 0.45)
				elif si == 3:
					mat.set_shader_parameter("gloss", float(cfg.get("gloss", 0.80)))
				elif si == 4:
					mat.set_shader_parameter("gloss", 0.35)
			elif cfg.has("gloss"):
				mat.set_shader_parameter("gloss", float(cfg["gloss"]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _style_shield_glb(inst: Node3D, model_path: String, cfg: Dictionary) -> void:
	_apply_cel_to_glb(inst, _build_preset_for_path(model_path, cfg))
	var is_hero_shield: bool = model_path.ends_with("SM_HeroShield_v3.glb")
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(inst, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		for si in range(mi.mesh.get_surface_count()):
			var mat := mi.get_surface_override_material(si) as ShaderMaterial
			if mat == null:
				continue
			if cfg.has("tint"):
				var prev_col: Variant = mat.get_shader_parameter("base_color")
				var base_c: Color = prev_col as Color if prev_col is Color else Color.WHITE
				mat.set_shader_parameter("base_color", base_c * (cfg["tint"] as Color))
			if cfg.has("rim_color"):
				mat.set_shader_parameter("rim_color", cfg["rim_color"] as Color)
			if cfg.has("rim_intensity"):
				mat.set_shader_parameter("rim_intensity", float(cfg["rim_intensity"]))
			if is_hero_shield:
				if si == 0:
					mat.set_shader_parameter("gloss", 0.35)
				elif si == 1 or si == 5:
					mat.set_shader_parameter("gloss", 0.0)
				elif si == 2:
					mat.set_shader_parameter("gloss", 0.70)
				elif si == 3:
					mat.set_shader_parameter("gloss", 0.80)
				elif si == 4:
					mat.set_shader_parameter("gloss", 0.0)
					mat.set_shader_parameter("self_glow", 0.80)
			elif cfg.has("gloss"):
				mat.set_shader_parameter("gloss", float(cfg["gloss"]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _build_preset_for_path(model_path: String, cfg: Dictionary) -> Dictionary:
	# Multi-material Baku and extra sculpted GLBs carry accurate per-surface metallic/emission flags;
	# preserve wood/leather matte surfaces and metallic blades without forcing a blanket preset.
	if model_path.begins_with("res://assets/models/weapons/") or model_path.ends_with("dagger.glb") or model_path.ends_with("SM_GoblinTowerShield_v3.glb"):
		return {}
	if cfg.has("gloss") and float(cfg["gloss"]) >= 0.55:
		return {"preset": "metal"}
	if model_path.contains("bow") or model_path.contains("buckler"):
		return {"preset": "wood"}
	return {"preset": "metal"}


func _build_hand_torch(parent: Node3D) -> void:
	var shaft := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.028
	sm.bottom_radius = 0.022
	sm.height = 0.58
	shaft.mesh = sm
	shaft.position = Vector3(0.0, 0.16, 0.0)
	shaft.material_override = _make_cel_material({"base_color": Color(0.46, 0.30, 0.18, 1.0), "gloss": 0.05})
	parent.add_child(shaft)

	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.075
	fm.height = 0.19
	flame.mesh = fm
	flame.position = Vector3(0.0, 0.50, 0.0)
	flame.material_override = _make_cel_material({
		"base_color": Color(1.0, 0.72, 0.30, 1.0),
		"self_glow": 1.0,
		"rim_color": Color(1.0, 0.90, 0.52, 1.0),
		"rim_intensity": 0.45,
	})
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(flame)


func _build_fallback_blade(parent: Node3D, _item_id: String) -> void:
	var blade := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.88, 0.025)
	blade.mesh = bm
	blade.position = Vector3(0.0, 0.42, 0.0)
	blade.material_override = _make_cel_material({"base_color": Color(0.74, 0.80, 0.88, 1.0), "gloss": 0.72})
	parent.add_child(blade)


func _build_fallback_shield(parent: Node3D) -> void:
	var sh := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.46, 0.62, 0.06)
	sh.mesh = sm
	sh.material_override = _make_cel_material({"base_color": Color(0.28, 0.46, 0.66, 1.0), "gloss": 0.32})
	parent.add_child(sh)


func _build_fallback_capsule_rig() -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.name = "FallbackBody"
	var cm := CapsuleMesh.new()
	cm.radius = 0.30
	cm.height = 1.48
	body.mesh = cm
	body.position = Vector3(0.0, 0.78, 0.0)
	body.material_override = _hero_mat
	root.add_child(body)

	var head := MeshInstance3D.new()
	head.name = "FallbackHead"
	var hm := SphereMesh.new()
	hm.radius = 0.22
	head.mesh = hm
	head.position = Vector3(0.0, 1.62, 0.0)
	head.material_override = _hero_mat
	root.add_child(head)
	return root


func _tint_fallback_rig(cloth: Color, cream: Color, _leather: Color, _steel: Color) -> void:
	if model_root == null:
		return
	var body := model_root.get_node_or_null("FallbackBody") as MeshInstance3D
	if body != null and body.material_override is ShaderMaterial:
		(body.material_override as ShaderMaterial).set_shader_parameter("base_color", cloth)
	var head := model_root.get_node_or_null("FallbackHead") as MeshInstance3D
	if head != null and head.material_override is ShaderMaterial:
		(head.material_override as ShaderMaterial).set_shader_parameter("base_color", cream)


# --- Animation helper ---

func _play_anim_safe(clip_name: String, speed_scale: float, force_restart: bool) -> void:
	if anim_player == null:
		return
	var resolved: String = clip_name
	if not anim_player.has_animation(resolved):
		if resolved == "crescent_cleave" and anim_player.has_animation("azure_breaker"):
			resolved = "azure_breaker"
		elif resolved == "aegis_charge" and anim_player.has_animation("slash"):
			resolved = "slash"
		elif anim_player.has_animation("idle"):
			resolved = "idle"
		else:
			return
	anim_player.speed_scale = speed_scale
	if force_restart or _cur_anim != resolved or not anim_player.is_playing():
		var blend_s: float = 0.08 if resolved in ONESHOT_CLIPS else 0.16
		anim_player.play(resolved, blend_s)
		_cur_anim = resolved


# --- SlimeMat bridge (always Slime Style, zero StandardMaterial3D) ---

func _make_hero_cel_material() -> ShaderMaterial:
	var tex: Texture2D = _load_tex(HERO_ALBEDO_PATH)
	var m_tex: Texture2D = _load_tex(HERO_METALLIC_PATH)
	var mat: ShaderMaterial = null
	if _slime_mat_script != null and _slime_mat_script.has_method("make_hero_cel"):
		var opts: Dictionary = {
			"base_color": Color.WHITE,
			"use_texture": tex != null,
			"albedo_tex": tex,
			"albedo_saturation": 1.15,
			"dye_mask": _dye_mask_tex,
			"rim_intensity": 0.16,
			"edge_strength": 0.56,
		}
		mat = _slime_mat_script.call("make_hero_cel", opts) as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		var sh := ResourceLoader.load(SHADER_HERO_CEL_PATH) as Shader
		if sh != null:
			mat.shader = sh
		mat.set_shader_parameter("base_color", Color.WHITE)
		if tex != null:
			mat.set_shader_parameter("use_texture", true)
			mat.set_shader_parameter("albedo_tex", tex)
		mat.set_shader_parameter("albedo_saturation", 1.15)
		mat.set_shader_parameter("rim_intensity", 0.16)
		mat.set_shader_parameter("edge_strength", 0.56)
	else:
		mat.set_shader_parameter("base_color", Color.WHITE)
		mat.set_shader_parameter("albedo_saturation", 1.15)
	if m_tex != null:
		mat.set_shader_parameter("use_metallic_map", true)
		mat.set_shader_parameter("metallic_tex", m_tex)
	if _dye_mask_tex != null:
		mat.set_shader_parameter("dye_mask", _dye_mask_tex)
	else:
		mat.set_shader_parameter("dye_cloth", Color(0.0, 0.0, 0.0, 0.0))
		mat.set_shader_parameter("dye_cream", Color(0.0, 0.0, 0.0, 0.0))
		mat.set_shader_parameter("dye_leather", Color(0.0, 0.0, 0.0, 0.0))
		mat.set_shader_parameter("dye_steel", Color(0.0, 0.0, 0.0, 0.0))
	return mat


func _make_cel_material(opts: Dictionary = {}) -> ShaderMaterial:
	if _slime_mat_script != null and _slime_mat_script.has_method("make_cel"):
		var m := _slime_mat_script.call("make_cel", opts) as ShaderMaterial
		if m != null:
			return m
	var mat := ShaderMaterial.new()
	var sh := ResourceLoader.load(SHADER_CEL_PATH) as Shader
	if sh != null:
		mat.shader = sh
	for k: Variant in opts.keys():
		var key: String = str(k)
		if key != "preset":
			mat.set_shader_parameter(key, opts[k])
	return mat


func _apply_cel_to_glb(node: Node, opts: Dictionary = {}) -> void:
	if _slime_mat_script != null and _slime_mat_script.has_method("apply_to_glb"):
		_slime_mat_script.call("apply_to_glb", node, opts)
		# Verify no raw BaseMaterial3D slipped through.
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		for si in range(mi.mesh.get_surface_count()):
			var cur := mi.get_surface_override_material(si)
			if cur is ShaderMaterial:
				continue
			var src := mi.mesh.surface_get_material(si)
			var m_opts: Dictionary = {"base_color": Color.WHITE}
			if src is BaseMaterial3D:
				var bm := src as BaseMaterial3D
				if bm.albedo_texture != null:
					m_opts["use_texture"] = true
					m_opts["albedo_tex"] = bm.albedo_texture
					m_opts["base_color"] = bm.albedo_color
				else:
					m_opts["base_color"] = bm.albedo_color
				if bm.metallic > 0.25:
					m_opts["gloss"] = clampf(bm.metallic, 0.25, 0.85)
				if bm.emission_enabled and bm.emission_energy_multiplier > 0.05:
					m_opts["self_glow"] = clampf(bm.emission_energy_multiplier * 0.5, 0.20, 0.90)
			mi.set_surface_override_material(si, _make_cel_material(m_opts))


func _make_contact_shadow(radius: float, strength: float) -> MeshInstance3D:
	if _slime_mat_script != null and _slime_mat_script.has_method("make_contact_shadow"):
		var sh := _slime_mat_script.call("make_contact_shadow", radius, strength) as MeshInstance3D
		if sh != null:
			return sh
	var disc := MeshInstance3D.new()
	var qm := PlaneMesh.new()
	qm.size = Vector2(radius * 2.0, radius * 2.0)
	disc.mesh = qm
	disc.position = Vector3(0.0, 0.025, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := _make_cel_material({
		"base_color": Color(0.06, 0.10, 0.18, clampf(strength, 0.1, 0.8)),
		"self_glow": 0.0,
		"edge_strength": 0.0,
		"rim_intensity": 0.0,
	})
	disc.material_override = mat
	return disc


func _apply_material_recursive(node: Node, mat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in node.get_children():
		_apply_material_recursive(c, mat)


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c in node.get_children():
		_collect_meshes(c, out)


func _find_node_of_type(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for c in node.get_children():
		var hit: Node = _find_node_of_type(c, type_name)
		if hit != null:
			return hit
	return null


func _instantiate_glb(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := ResourceLoader.load(path) as PackedScene
	if ps == null:
		return null
	return ps.instantiate() as Node3D


func _load_sockets_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func _load_slime_mat_script() -> Script:
	if ResourceLoader.exists(SLIME_MAT_SCRIPT_PATH):
		return ResourceLoader.load(SLIME_MAT_SCRIPT_PATH) as Script
	return null


func _load_tex(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path) as Texture2D


func _load_first_texture(paths: Array[String]) -> Texture2D:
	for p: String in paths:
		var t: Texture2D = _load_tex(p)
		if t != null:
			return t
	return null


func _clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
