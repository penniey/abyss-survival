class_name ItemIcons
extends RefCounted

## Unified item, build-piece, and UI texture registry for Abyssal Vale.
## Priority order:
##   1. 3D-rendered Slime-Style studio PNGs (res://assets/textures/icons/items/<name>.png)
##   2. Imported painted icons (res://assets/textures/icons/isekai/<name>.png)
##   3. Crisp cel-shaded procedural RGBA vector ImageTexture fallback (128x128, transparent bg,
##      Slime-Style hue-shifted shading + soft upper-left highlight, never a flat solid square).
##
## Works safely before or after Godot re-imports newly generated PNGs (uses ResourceLoader
## when imported, falling back cleanly to Image.load_from_file when the PNG exists on disk).

const ITEMS_DIR: String = "res://assets/textures/icons/items/"
const ISEKAI_DIR: String = "res://assets/textures/icons/isekai/"
const UI_DIR: String = "res://assets/textures/ui/"
const ITEMS_JSON_PATH: String = "res://data/items.json"

## Explicit mapping from item_id / build piece_id -> 3D-rendered icon basename in ITEMS_DIR.
const ITEM_3D_MAP: Dictionary = {
	# 19 Baku weapons, tools & shields
	"flint_axe": "axe_flint",
	"copper_axe": "axe_copper",
	"aether_axe": "axe_aether",
	"aether_waraxe": "axe_aether",
	"sunsteel_axe": "axe_sunsteel",
	"sunsteel_waraxe": "axe_sunsteel",
	"flint_knife": "knife_flint",
	"copper_knife": "knife_copper",
	"aether_knife": "knife_aether",
	"sunsteel_knife": "knife_sunsteel",
	"flint_spear": "spear_flint",
	"copper_spear": "spear_copper",
	"aether_spear": "spear_aether",
	"sunsteel_spear": "spear_sunsteel",
	"flint_pickaxe": "pickaxe_flint",
	"antler_pickaxe": "pickaxe_flint",
	"aether_pickaxe": "pickaxe_aether",
	"sunsteel_pickaxe": "pickaxe_sunsteel",
	"build_hammer": "build_hammer",
	"wood_buckler": "shield_wood_buckler",
	"copper_roundshield": "shield_copper_round",
	"sunsteel_aegis": "shield_frost_aegis",

	# Extra v3 sculpted swords, shields, cleaver, halberd, club & bow
	"copper_sword": "SM_HeroLongsword_v3",
	"copper_waraxe": "SM_GoblinCleaver_v3",
	"aether_longsword": "aether_silver_longsword",
	"aether_greatsword": "aether_silver_longsword",
	"ruinwake_blade": "ruinwake_greatsword",
	"sunsteel_blade": "sunsteel_blade",
	"obsidian_greatsword": "kingsfall",
	"flint_dagger": "dagger",
	"aether_kite_shield": "SM_HeroShield_v3",
	"carapace_tower_shield": "SM_GoblinTowerShield_v3",
	"khafre_edge": "khafre_halberd",
	"fungal_halberd": "spear_aether",
	"stone_club": "SM_GoblinWarlordClub_v3",
	"aether_mace": "SM_GoblinWarlordClub_v3",
	"crude_bow": "SM_GoblinBow_v3",

	# Gliders & Lanterns
	"glider_t1": "glider_t1",
	"glider_t2": "glider_t2",
	"glider_t3": "glider_t3",
	"hip_lantern_t1": "lantern_t1",
	"hip_lantern_t2": "lantern_t2",
	"hip_lantern_t3": "lantern_t3",
	"hand_torch": "wall_torch",

	# Ores, rock, crystals & ingots
	"flint": "ore_flint",
	"stone": "ore_stone",
	"copper_ore": "ore_copper",
	"aether_silver_ore": "ore_aether_silver",
	"sunsteel_ore": "ore_sunsteel",
	"aether_crystal": "ore_crystal",
	"coal": "ore_coal",
	"obsidian_gold": "ore_obsidian",
	"copper_ingot": "ingot_copper",
	"aether_silver_ingot": "ingot_aether_silver",
	"sunsteel_ingot": "ingot_sunsteel",
	"gilded_alloy": "ingot_gilded_alloy",

	# All 36 build pieces & crafting stations (17 GLB + 19 procedural 3D renders)
	"wood_floor": "wood_floor",
	"wood_wall": "wood_wall",
	"wood_half_wall": "wood_half_wall",
	"wood_window_wall": "wood_window_wall",
	"wood_door": "wood_door",
	"wood_pillar": "wood_pillar",
	"wood_beam": "wood_beam",
	"wood_stair": "wood_stair",
	"wood_roof_26": "wood_roof_26",
	"wood_roof_45": "wood_roof_45",
	"wood_ridge": "wood_ridge",
	"stone_floor": "stone_floor",
	"stone_wall": "stone_wall",
	"stone_pillar": "stone_pillar",
	"stone_arch": "stone_arch",
	"stone_stair": "stone_stair",
	"campfire": "campfire",
	"wall_torch": "wall_torch",
	"standing_brazier": "standing_brazier",
	"cooking_spit": "cooking_spit",
	"workbench": "workbench",
	"chopping_block": "chopping_block",
	"tanning_rack": "tanning_rack",
	"kiln": "kiln",
	"smelter": "smelter",
	"forge": "forge",
	"bellows": "bellows",
	"aether_anvil": "aether_anvil",
	"blast_furnace": "blast_furnace",
	"artisan_bench": "artisan_bench",
	"bed": "bed",
	"storage_chest": "storage_chest",
	"camp_chair": "camp_chair",
	"banner": "banner",
	"waystone_portal": "waystone_portal",
	"trophy_shrine": "trophy_shrine",
}

## Explicit mapping from item_id -> painted icon basename in ISEKAI_DIR.
const ITEM_ISEKAI_MAP: Dictionary = {
	# Boss trophies, keys & summon relics
	"trophy_aether_colossus": "trophy_aether_colossus",
	"trophy_mycelia_sovereign": "trophy_mycelia",
	"trophy_khafre": "trophy_khafre",
	"colossus_heartstone": "rune_core",
	"sovereign_resin_core": "trk_ember_heart",
	"crown_of_khafre": "khafre_heart",
	"aether_shard": "mana_shard",
	"spore_crown": "matriarch_bloom",
	"pharaoh_relic": "summon_sigil",

	# Armor chestpieces (painted RPG icons match inventory silhouettes crisply)
	"hide_tunic": "arm_barkwarden",
	"copper_cuirass": "arm_sanctum_mail",
	"fungal_mantle": "arm_matriarchs_mantle",
	"aether_cuirass": "arm_aether_brigandine",
	"crypt_wrappings": "arm_nightmantle",
	"sunsteel_cuirass": "arm_sandking_plate",

	# Bows (melee_only_hidden but still mapped to real icons)
	"gnarl_recurve_bow": "wpn_gale_hunter_bow",
	"gale_sun_bow": "wpn_gale_hunter_bow",
	"wood_arrow": "goblin_arrow",

	# Consumables & elixirs
	"healing_poultice": "bandage",
	"stamina_tonic": "stamina_tonic",
	"spore_salve": "antidote",
	"frost_balm": "fire_grease",
	"heat_draught": "prism_vial",
	"greater_poultice": "health_potion",
	"rose_elixir": "gilded_tonic",
	"golden_nectar": "volatile_elixir",

	# Herbs, spores, hides, chitin, dust & relics
	"hollow_moss": "glow_root",
	"jade_cap": "lumen_cap",
	"luminous_spore": "spore_sac",
	"spore_membrane": "slime_gel",
	"spore_silk": "mycelium_silk",
	"carapace": "shelf_chitin",
	"chitin_shard": "scarab_shell",
	"crypt_linen": "burial_linen",
	"pharaoh_dust": "forge_dust",
	"crystal_dust": "turquoise_chip",
	"golden_lotus": "moon_blossom",
	"gilded_grain": "gilded_essence",
}

## Procedural cel-shaded vector glyph archetypes for materials, foods, armor helmets/legs, etc.
const ITEM_VECTOR_MAP: Dictionary = {
	"twigs": "twigs",
	"wood": "wood_log",
	"gnarlwood": "wood_log",
	"acacia_wood": "wood_log",
	"fiber": "fiber",
	"resin": "drop",
	"amber_resin": "gem",
	"boar_hide": "hide",
	"stag_hide": "hide",
	"fine_leather": "hide",
	"raw_meat": "meat",
	"stag_meat": "meat",
	"raw_serpent_meat": "fish_fillet",
	"ancient_bone": "bone",
	"monster_fang": "fang",
	"raw_honey": "honey",
	"rose_cap": "mushroom",
	"serpent_scale": "scale",
	"fine_cloth": "cloth",
	"crypt_wax": "wax_seal",
	"repair_kit": "repair",

	# Foods
	"wild_berries": "berries",
	"cave_shroom": "mushroom",
	"charred_shroom": "mushroom",
	"roasted_meat": "steak",
	"cooked_stag": "steak",
	"boar_jerky": "jerky",
	"honey_cap": "mushroom",
	"moss_soup": "bowl",
	"jade_stew": "bowl",
	"fungal_skewer": "skewer",
	"serpent_steak": "steak",
	"crypt_bread": "bread",
	"roasted_lotus": "lotus",
	"gilded_feast": "feast",

	# Arrows (distinct colored shafts/heads)
	"flint_arrow": "arrow",
	"chitin_arrow": "arrow",
	"aether_arrow": "arrow",
	"sunsteel_arrow": "arrow",
	"obsidian_arrow": "arrow",

	# Armor helmets & greaves (matching each armor set color + tier rim)
	"hide_hood": "helm",
	"copper_helm": "helm",
	"fungal_hood": "helm",
	"aether_helm": "helm",
	"crypt_cowl": "helm",
	"sunsteel_helm": "helm",
	"hide_leggings": "greaves",
	"copper_greaves": "greaves",
	"fungal_leggings": "greaves",
	"aether_greaves": "greaves",
	"crypt_trousers": "greaves",
	"sunsteel_greaves": "greaves",
}

const TIER_RIMS: Dictionary = {
	0: Color(0.86, 0.80, 0.70, 1.0),
	1: Color(0.95, 0.70, 0.44, 1.0),
	2: Color(0.46, 0.90, 1.00, 1.0),
	3: Color(1.00, 0.84, 0.44, 1.0),
}

static var _icon_cache: Dictionary = {}
static var _ui_cache: Dictionary = {}
static var _item_meta_cache: Dictionary = {}
static var _item_meta_loaded: bool = false


static func clear_cache() -> void:
	_icon_cache.clear()
	_ui_cache.clear()
	_item_meta_cache.clear()
	_item_meta_loaded = false


## Returns a non-null crisp Texture2D for any item_id (146 items) or build piece_id (36 pieces).
static func get_icon(item_id: String) -> Texture2D:
	var id: String = item_id.strip_edges()
	if id.is_empty():
		id = "unknown"
	if _icon_cache.has(id):
		return _icon_cache[id] as Texture2D

	var tex: Texture2D = null

	# 1. Explicit 3D-rendered studio icon.
	if ITEM_3D_MAP.has(id):
		tex = _load_png_safe(ITEMS_DIR + str(ITEM_3D_MAP[id]) + ".png")

	# 2. Direct filename match in 3D items dir (for any extra rendered icon).
	if tex == null:
		tex = _load_png_safe(ITEMS_DIR + id + ".png")

	# 3. Explicit painted Isekai icon.
	if tex == null and ITEM_ISEKAI_MAP.has(id):
		tex = _load_png_safe(ISEKAI_DIR + str(ITEM_ISEKAI_MAP[id]) + ".png")

	# 4. Direct filename match in painted Isekai dir.
	if tex == null:
		tex = _load_png_safe(ISEKAI_DIR + id + ".png")

	# 5. Procedural cel-shaded vector glyph fallback (never null, never a flat square).
	if tex == null:
		var meta: Dictionary = _get_item_meta(id)
		var glyph: String = str(ITEM_VECTOR_MAP.get(id, _infer_glyph(id, meta)))
		var base_col: Color = _parse_item_color(meta)
		var tier: int = clampi(int(meta.get("tier", 1)), 0, 3)
		tex = _build_procedural_icon(glyph, base_col, tier)

	_icon_cache[id] = tex
	return tex


## Loads a painted UI skin texture from res://assets/textures/ui/<name>.png (cached).
static func get_ui_texture(tex_name: String) -> Texture2D:
	var clean: String = tex_name.strip_edges()
	if clean.is_empty():
		return null
	if clean.ends_with(".png"):
		clean = clean.substr(0, clean.length() - 4)
	if _ui_cache.has(clean):
		return _ui_cache[clean] as Texture2D
	var tex: Texture2D = _load_png_safe(UI_DIR + clean + ".png")
	if tex != null:
		_ui_cache[clean] = tex
	return tex


static func _load_png_safe(res_path: String) -> Texture2D:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path) and not ResourceLoader.exists(res_path):
		return null
	if ResourceLoader.exists(res_path):
		var res: Resource = load(res_path)
		if res is Texture2D:
			return res as Texture2D
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


static func _get_item_meta(id: String) -> Dictionary:
	if not _item_meta_loaded:
		_item_meta_loaded = true
		var abs_path: String = ProjectSettings.globalize_path(ITEMS_JSON_PATH)
		if FileAccess.file_exists(abs_path):
			var raw: String = FileAccess.get_file_as_string(abs_path)
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary:
				var arr: Variant = (parsed as Dictionary).get("items", [])
				if arr is Array:
					for entry: Variant in arr as Array:
						if entry is Dictionary:
							var d := entry as Dictionary
							var eid: String = str(d.get("id", "")).strip_edges()
							if not eid.is_empty():
								_item_meta_cache[eid] = d
	return _item_meta_cache.get(id, {}) as Dictionary


static func _parse_item_color(meta: Dictionary) -> Color:
	var s: String = str(meta.get("icon_color", "")).strip_edges()
	if not s.is_empty():
		return Color.from_string(s, Color(0.56, 0.72, 0.88, 1.0))
	return Color(0.56, 0.72, 0.88, 1.0)


static func _infer_glyph(id: String, meta: Dictionary) -> String:
	var cat: String = str(meta.get("category", ""))
	if cat == "armor_head" or id.contains("helm") or id.contains("hood") or id.contains("cowl"):
		return "helm"
	if cat == "armor_legs" or id.contains("greaves") or id.contains("leggings") or id.contains("trousers"):
		return "greaves"
	if cat == "armor_chest" or id.contains("cuirass") or id.contains("tunic"):
		return "cloth"
	if cat == "ammo" or id.contains("arrow"):
		return "arrow"
	if cat == "food":
		return "bowl"
	if cat == "consumable":
		return "drop"
	if id.contains("wood") or id.contains("timber"):
		return "wood_log"
	if id.contains("bone"):
		return "bone"
	if id.contains("hide") or id.contains("leather"):
		return "hide"
	return "gem"


# ------------------------------------------------------------------------------
# Crisp cel-shaded procedural 128x128 RGBA vector icons (Slime-Style shading).
# ------------------------------------------------------------------------------
static func _build_procedural_icon(glyph: String, base_col: Color, tier: int) -> Texture2D:
	var size: int = 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	# Keep darks lifted above 0.20 luminance so icons stay crisp on dark UI slots.
	var col := Color(
		clampf(base_col.r, 0.20, 0.96),
		clampf(base_col.g, 0.20, 0.96),
		clampf(base_col.b, 0.20, 0.96),
		1.0
	)
	var deep := Color(col.r * 0.56, col.g * 0.54, col.b * 0.62, 1.0)
	var hi := col.lightened(0.32)
	var rim: Color = TIER_RIMS.get(tier, Color(0.88, 0.84, 0.76, 1.0)) as Color
	var cream := Color(0.92, 0.88, 0.78, 1.0)
	var wood_d := Color(0.42, 0.29, 0.19, 1.0)
	var wood_m := Color(0.62, 0.44, 0.28, 1.0)
	var wood_l := Color(0.78, 0.60, 0.40, 1.0)

	match glyph:
		"twigs":
			_draw_capsule(img, Vector2(26, 98), Vector2(96, 28), 8.0, deep, wood_m, hi)
			_draw_capsule(img, Vector2(20, 72), Vector2(104, 52), 7.0, wood_d, wood_l, rim)
			_draw_capsule(img, Vector2(36, 102), Vector2(88, 42), 7.5, wood_d, col, hi)
			_draw_capsule(img, Vector2(56, 62), Vector2(80, 22), 4.5, wood_d, wood_m, hi)
			_draw_ellipse(img, Vector2(64, 62), Vector2(16, 10), Color(0.55, 0.66, 0.34), Color(0.74, 0.84, 0.50))
		"wood_log":
			_draw_capsule(img, Vector2(30, 86), Vector2(88, 42), 18.0, deep, col, hi)
			_draw_capsule(img, Vector2(44, 100), Vector2(100, 56), 16.0, wood_d, wood_m, wood_l)
			_draw_circle_shaded(img, Vector2(34, 83), 17.5, wood_l, wood_d)
			_draw_circle_shaded(img, Vector2(34, 83), 9.0, wood_m, wood_l)
			_draw_circle_shaded(img, Vector2(48, 97), 15.5, wood_l, wood_d)
			_draw_circle_shaded(img, Vector2(48, 97), 8.0, wood_m, wood_l)
		"fiber":
			for i: int in range(-2, 3):
				var off: float = float(i) * 11.0
				_draw_capsule(img, Vector2(28 + off * 0.6, 102), Vector2(66 + off, 24 + absf(float(i)) * 6.0), 6.0, deep, col, hi)
			_draw_capsule(img, Vector2(42, 70), Vector2(86, 70), 7.5, Color(0.52, 0.38, 0.24), Color(0.78, 0.62, 0.38), cream)
		"hide":
			# Stretched organic pelt silhouette (wide shoulders & haunches, pinched waist, four tapered corners).
			_draw_ellipse(img, Vector2(64, 42), Vector2(36, 20), deep, col)
			_draw_ellipse(img, Vector2(64, 84), Vector2(38, 22), deep, col)
			_draw_ellipse(img, Vector2(64, 64), Vector2(28, 30), deep, col.lightened(0.05))
			for p: Vector2 in [Vector2(22, 24), Vector2(106, 24), Vector2(20, 102), Vector2(108, 102)]:
				_draw_taper_curve(img, Vector2(64, 64), Vector2(64, 64).lerp(p, 0.6), p, 14.0, 5.5, deep, col, hi)
			_draw_ellipse(img, Vector2(62, 60), Vector2(22, 30), col, hi)
			_draw_capsule(img, Vector2(64, 28), Vector2(64, 96), 2.5, deep, deep, col)
		"meat":
			# Classic RPG bone-in haunch roast with protruding marrow bone tip.
			_draw_capsule(img, Vector2(82, 46), Vector2(104, 26), 7.5, Color(0.70, 0.64, 0.54), cream, Color.WHITE)
			_draw_circle_shaded(img, Vector2(104, 22), 7.5, cream, Color(0.70, 0.64, 0.54))
			_draw_circle_shaded(img, Vector2(108, 32), 7.5, cream, Color(0.70, 0.64, 0.54))
			_draw_ellipse(img, Vector2(56, 70), Vector2(38, 30), deep, col)
			_draw_ellipse(img, Vector2(54, 66), Vector2(30, 22), Color(0.86, 0.36, 0.34), hi)
			_draw_ellipse(img, Vector2(46, 62), Vector2(12, 8), cream, Color.WHITE)
			_draw_circle_shaded(img, Vector2(46, 62), 4.5, Color(0.78, 0.42, 0.38), deep)
		"fish_fillet":
			_draw_ellipse(img, Vector2(64, 64), Vector2(46, 26), deep, col)
			for x: float in [42.0, 58.0, 74.0, 88.0]:
				_draw_capsule(img, Vector2(x, 44), Vector2(x - 6.0, 84), 3.0, cream, Color(0.96, 0.93, 0.88), Color.WHITE)
			_draw_ellipse(img, Vector2(52, 54), Vector2(18, 7), hi, Color.WHITE)
		"steak":
			_draw_ellipse(img, Vector2(64, 70), Vector2(46, 30), deep, col)
			_draw_ellipse(img, Vector2(62, 62), Vector2(38, 22), col, hi)
			for x: float in [44.0, 62.0, 80.0]:
				_draw_capsule(img, Vector2(x - 6.0, 50), Vector2(x + 8.0, 74), 4.0, Color(0.28, 0.16, 0.14), deep, deep)
			_draw_ellipse(img, Vector2(46, 54), Vector2(10, 4), hi, cream)
		"jerky":
			_draw_capsule(img, Vector2(34, 98), Vector2(56, 28), 11.0, deep, col, hi)
			_draw_capsule(img, Vector2(60, 102), Vector2(82, 26), 11.0, deep, col.lightened(0.08), hi)
			_draw_capsule(img, Vector2(80, 96), Vector2(96, 40), 9.0, deep, col.darkened(0.06), hi)
		"bone":
			_draw_capsule(img, Vector2(34, 94), Vector2(94, 34), 10.5, Color(0.68, 0.62, 0.54), col, Color(0.98, 0.96, 0.90))
			for c: Vector2 in [Vector2(26, 86), Vector2(40, 100), Vector2(88, 26), Vector2(102, 40)]:
				_draw_circle_shaded(img, c, 11.5, col, Color(0.68, 0.62, 0.54))
			_draw_capsule(img, Vector2(42, 80), Vector2(82, 40), 3.0, Color.WHITE, Color.WHITE, Color.WHITE)
		"fang":
			_draw_taper_curve(img, Vector2(36, 102), Vector2(52, 54), Vector2(96, 22), 20.0, 2.5, Color(0.66, 0.60, 0.50), col, Color(0.98, 0.97, 0.92))
			_draw_ellipse(img, Vector2(40, 96), Vector2(18, 12), Color(0.62, 0.54, 0.44), col.darkened(0.10))
		"honey":
			var pts: Array[Vector2] = [Vector2(64, 32), Vector2(44, 52), Vector2(84, 52), Vector2(44, 78), Vector2(84, 78), Vector2(64, 96)]
			for p: Vector2 in pts:
				_draw_hex(img, p, 19.0, deep, col, hi)
			_draw_circle_shaded(img, Vector2(64, 54), 6.0, hi, Color.WHITE)
		"berries":
			_draw_ellipse(img, Vector2(62, 34), Vector2(22, 11), Color(0.24, 0.50, 0.30), Color(0.38, 0.72, 0.42))
			_draw_ellipse(img, Vector2(82, 40), Vector2(16, 9), Color(0.24, 0.50, 0.30), Color(0.42, 0.76, 0.44))
			for bc: Array in [[Vector2(44, 74), 18.0], [Vector2(80, 74), 18.0], [Vector2(62, 56), 19.0], [Vector2(62, 86), 17.0]]:
				_draw_circle_shaded(img, bc[0], bc[1], col, deep)
				_draw_circle_shaded(img, (bc[0] as Vector2) + Vector2(-5.5, -5.5), 5.0, hi, Color(1.0, 0.95, 0.96))
		"mushroom":
			_draw_capsule(img, Vector2(64, 62), Vector2(64, 98), 13.0, Color(0.68, 0.60, 0.48), cream, Color.WHITE)
			_draw_ellipse(img, Vector2(64, 58), Vector2(40, 26), deep, col)
			_draw_ellipse(img, Vector2(64, 52), Vector2(36, 20), col, hi)
			for sp: Array in [[Vector2(46, 46), 6.0], [Vector2(68, 38), 7.5], [Vector2(84, 50), 5.5]]:
				_draw_circle_shaded(img, sp[0], sp[1], cream, hi)
		"bowl":
			_draw_ellipse(img, Vector2(64, 68), Vector2(44, 30), wood_d, wood_m)
			_draw_ellipse(img, Vector2(64, 56), Vector2(40, 18), deep, col)
			_draw_ellipse(img, Vector2(56, 52), Vector2(18, 7), hi, Color(0.96, 0.98, 0.92))
			for s: float in [48.0, 64.0, 80.0]:
				_draw_capsule(img, Vector2(s, 40), Vector2(s + 3.0, 22), 3.0, Color(0.92, 0.95, 0.98, 0.72), Color(0.96, 0.98, 1.0, 0.78), Color.WHITE)
		"skewer":
			_draw_capsule(img, Vector2(22, 104), Vector2(104, 24), 4.0, wood_d, wood_l, cream)
			for t: float in [0.34, 0.56, 0.76]:
				var p: Vector2 = Vector2(22, 104).lerp(Vector2(104, 24), t)
				_draw_ellipse(img, p, Vector2(14, 12), deep, col.lerp(hi, t * 0.4))
				_draw_circle_shaded(img, p + Vector2(-4, -4), 4.0, hi, Color.WHITE)
		"bread":
			_draw_ellipse(img, Vector2(64, 68), Vector2(46, 30), deep, col)
			_draw_ellipse(img, Vector2(64, 60), Vector2(40, 22), col, hi)
			for x: float in [42.0, 64.0, 84.0]:
				_draw_capsule(img, Vector2(x - 6, 46), Vector2(x + 8, 66), 4.0, Color(0.56, 0.36, 0.18), deep, deep)
		"lotus":
			for a_deg: float in [-58.0, -28.0, 0.0, 28.0, 58.0]:
				var a: float = deg_to_rad(a_deg - 90.0)
				var tip: Vector2 = Vector2(64, 82) + Vector2(cos(a), sin(a)) * 50.0
				_draw_taper_curve(img, Vector2(64, 82), Vector2(64, 82).lerp(tip, 0.5), tip, 14.0, 3.0, deep, col, hi)
			_draw_circle_shaded(img, Vector2(64, 72), 14.0, rim, Color(1.0, 0.96, 0.76))
		"feast":
			_draw_ellipse(img, Vector2(64, 74), Vector2(48, 22), Color(0.68, 0.58, 0.38), Color(0.92, 0.80, 0.50))
			_draw_ellipse(img, Vector2(64, 58), Vector2(36, 22), deep, col)
			_draw_ellipse(img, Vector2(64, 50), Vector2(24, 12), col, hi)
			_draw_circle_shaded(img, Vector2(44, 68), 9.0, Color(0.28, 0.70, 0.44), Color(0.52, 0.90, 0.58))
			_draw_circle_shaded(img, Vector2(84, 68), 9.0, Color(0.86, 0.38, 0.34), Color(0.98, 0.58, 0.48))
		"scale":
			_draw_hex(img, Vector2(64, 58), 36.0, deep, col, hi)
			_draw_hex(img, Vector2(64, 68), 22.0, col, hi, rim)
		"cloth":
			_draw_ellipse(img, Vector2(64, 64), Vector2(40, 36), deep, col)
			_draw_capsule(img, Vector2(32, 48), Vector2(96, 48), 14.0, deep, col, hi)
			_draw_capsule(img, Vector2(32, 68), Vector2(96, 68), 14.0, deep, col.lightened(0.06), hi)
			_draw_capsule(img, Vector2(34, 86), Vector2(94, 86), 12.0, deep, col, hi)
			_draw_capsule(img, Vector2(64, 34), Vector2(64, 98), 4.5, rim, rim.lightened(0.18), Color.WHITE)
		"wax_seal":
			_draw_circle_shaded(img, Vector2(64, 64), 40.0, col, deep)
			_draw_circle_shaded(img, Vector2(64, 64), 28.0, deep, col)
			_draw_hex(img, Vector2(64, 64), 16.0, col, hi, rim)
		"drop":
			_draw_taper_curve(img, Vector2(64, 20), Vector2(64, 60), Vector2(64, 94), 6.0, 32.0, deep, col, hi)
			_draw_circle_shaded(img, Vector2(52, 74), 8.0, hi, Color.WHITE)
		"gem":
			_draw_diamond(img, Vector2(64, 64), 34.0, 44.0, deep, col, hi, rim)
		"arrow":
			# Swept V-fletching feathers angled back along the shaft + broadhead arrowhead tip.
			_draw_taper_curve(img, Vector2(38, 86), Vector2(24, 82), Vector2(18, 96), 8.0, 4.0, deep, cream, Color.WHITE)
			_draw_taper_curve(img, Vector2(42, 90), Vector2(46, 104), Vector2(32, 110), 8.0, 4.0, deep, cream, Color.WHITE)
			_draw_capsule(img, Vector2(24, 104), Vector2(92, 36), 4.5, wood_d, wood_m, wood_l)
			_draw_taper_curve(img, Vector2(80, 48), Vector2(94, 34), Vector2(106, 22), 14.0, 2.5, deep, col, hi)
			_draw_capsule(img, Vector2(86, 40), Vector2(102, 24), 2.5, hi, rim, Color.WHITE)
		"repair":
			_draw_capsule(img, Vector2(30, 86), Vector2(98, 86), 12.0, wood_d, wood_m, wood_l)
			_draw_ellipse(img, Vector2(64, 68), Vector2(34, 22), Color(0.32, 0.36, 0.42), Color(0.56, 0.62, 0.70))
			_draw_capsule(img, Vector2(42, 42), Vector2(86, 42), 10.0, Color(0.38, 0.42, 0.48), col, hi)
			_draw_capsule(img, Vector2(64, 28), Vector2(64, 58), 5.0, wood_d, wood_l, cream)
		"helm":
			# Classic RPG knight dome helm with brow band, cheek guards & T-visor slit.
			_draw_ellipse(img, Vector2(64, 54), Vector2(38, 34), deep, col)
			_draw_capsule(img, Vector2(36, 56), Vector2(38, 94), 12.0, deep, col, hi)
			_draw_capsule(img, Vector2(92, 56), Vector2(90, 94), 12.0, deep, col, hi)
			_draw_capsule(img, Vector2(42, 92), Vector2(86, 92), 9.0, deep, col, col)
			# Center visor shadow slit (T-shape in soft slate-blue, never black).
			_draw_capsule(img, Vector2(42, 60), Vector2(86, 60), 6.5, Color(0.16, 0.20, 0.28), Color(0.20, 0.24, 0.34), Color(0.24, 0.28, 0.38))
			_draw_capsule(img, Vector2(64, 60), Vector2(64, 88), 5.5, Color(0.16, 0.20, 0.28), Color(0.20, 0.24, 0.34), Color(0.24, 0.28, 0.38))
			# Raised brow ridge & crest trim
			_draw_capsule(img, Vector2(30, 52), Vector2(98, 52), 5.0, deep, rim, Color.WHITE)
			_draw_capsule(img, Vector2(64, 18), Vector2(64, 50), 5.5, deep, rim, Color.WHITE)
			_draw_ellipse(img, Vector2(48, 36), Vector2(10, 6), hi, Color.WHITE)
		"greaves":
			# Tapered armored leg guards with belt, knee cops & outward boots.
			_draw_capsule(img, Vector2(38, 28), Vector2(90, 28), 10.5, deep, rim, Color.WHITE)
			_draw_taper_curve(img, Vector2(46, 32), Vector2(44, 62), Vector2(42, 92), 14.0, 10.5, deep, col, hi)
			_draw_taper_curve(img, Vector2(82, 32), Vector2(84, 62), Vector2(86, 92), 14.0, 10.5, deep, col, hi)
			_draw_ellipse(img, Vector2(44, 62), Vector2(13, 9), deep, rim)
			_draw_ellipse(img, Vector2(84, 62), Vector2(13, 9), deep, rim)
			_draw_capsule(img, Vector2(42, 96), Vector2(28, 100), 9.0, deep, col.darkened(0.08), rim)
			_draw_capsule(img, Vector2(86, 96), Vector2(100, 100), 9.0, deep, col.darkened(0.08), rim)
		_:
			_draw_diamond(img, Vector2(64, 64), 34.0, 40.0, deep, col, hi, rim)

	return ImageTexture.create_from_image(img)


static func _blend_px(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	var dst: Color = img.get_pixel(x, y)
	var a: float = c.a
	if a <= 0.001:
		return
	var out_a: float = a + dst.a * (1.0 - a)
	if out_a <= 0.001:
		return
	var out_r: float = (c.r * a + dst.r * dst.a * (1.0 - a)) / out_a
	var out_g: float = (c.g * a + dst.g * dst.a * (1.0 - a)) / out_a
	var out_b: float = (c.b * a + dst.b * dst.a * (1.0 - a)) / out_a
	img.set_pixel(x, y, Color(out_r, out_g, out_b, out_a))


static func _draw_circle_shaded(img: Image, center: Vector2, r: float, base: Color, edge: Color) -> void:
	var x0: int = maxi(0, int(floor(center.x - r - 2.0)))
	var x1: int = mini(img.get_width() - 1, int(ceil(center.x + r + 2.0)))
	var y0: int = maxi(0, int(floor(center.y - r - 2.0)))
	var y1: int = mini(img.get_height() - 1, int(ceil(center.y + r + 2.0)))
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var d: float = p.distance_to(center)
			var cov: float = clampf(r + 0.7 - d, 0.0, 1.0)
			if cov > 0.0:
				var light: float = clampf(0.5 - ((p.x - center.x) * 0.45 + (p.y - center.y) * 0.65) / maxf(r, 1.0) * 0.5, 0.0, 1.0)
				var c: Color = edge.lerp(base, light)
				c.a = cov * base.a
				_blend_px(img, x, y, c)


static func _draw_ellipse(img: Image, center: Vector2, rad: Vector2, edge: Color, lit: Color) -> void:
	var x0: int = maxi(0, int(floor(center.x - rad.x - 2.0)))
	var x1: int = mini(img.get_width() - 1, int(ceil(center.x + rad.x + 2.0)))
	var y0: int = maxi(0, int(floor(center.y - rad.y - 2.0)))
	var y1: int = mini(img.get_height() - 1, int(ceil(center.y + rad.y + 2.0)))
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var dx: float = (float(x) + 0.5 - center.x) / maxf(rad.x, 1.0)
			var dy: float = (float(y) + 0.5 - center.y) / maxf(rad.y, 1.0)
			var d: float = sqrt(dx * dx + dy * dy)
			var cov: float = clampf((1.0 - d) * minf(rad.x, rad.y) * 0.8 + 0.5, 0.0, 1.0)
			if cov > 0.0:
				var lt: float = clampf(0.55 - (dx * 0.38 + dy * 0.62) * 0.55, 0.0, 1.0)
				var c: Color = edge.lerp(lit, lt)
				c.a = cov * lit.a
				_blend_px(img, x, y, c)


static func _draw_capsule(img: Image, a: Vector2, b: Vector2, r: float, deep: Color, mid: Color, hi: Color) -> void:
	var ab: Vector2 = b - a
	var ab_len2: float = maxf(ab.length_squared(), 1e-4)
	var x0: int = maxi(0, int(floor(minf(a.x, b.x) - r - 2.0)))
	var x1: int = mini(img.get_width() - 1, int(ceil(maxf(a.x, b.x) + r + 2.0)))
	var y0: int = maxi(0, int(floor(minf(a.y, b.y) - r - 2.0)))
	var y1: int = mini(img.get_height() - 1, int(ceil(maxf(a.y, b.y) + r + 2.0)))
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var t: float = clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
			var proj: Vector2 = a + ab * t
			var d: float = p.distance_to(proj)
			var cov: float = clampf(r + 0.7 - d, 0.0, 1.0)
			if cov > 0.0:
				var side: float = (p - proj).dot(Vector2(-0.5, -0.86)) / maxf(r, 1.0)
				var c: Color = deep.lerp(mid, clampf(0.55 + side * 0.45, 0.0, 1.0))
				if side > 0.35:
					c = c.lerp(hi, (side - 0.35) * 0.75)
				c.a = cov * mid.a
				_blend_px(img, x, y, c)


static func _draw_taper_curve(img: Image, p0: Vector2, p1: Vector2, p2: Vector2, r0: float, r2: float, deep: Color, mid: Color, hi: Color) -> void:
	var steps: int = 24
	for i: int in range(steps):
		var t0: float = float(i) / float(steps)
		var t1: float = float(i + 1) / float(steps)
		var a: Vector2 = p0.bezier_interpolate(p1, p1, p2, t0)
		var b: Vector2 = p0.bezier_interpolate(p1, p1, p2, t1)
		var r: float = lerpf(r0, r2, (t0 + t1) * 0.5)
		_draw_capsule(img, a, b, r, deep, mid, hi)


static func _draw_hex(img: Image, center: Vector2, r: float, deep: Color, mid: Color, hi: Color) -> void:
	var x0: int = maxi(0, int(floor(center.x - r - 2.0)))
	var x1: int = mini(img.get_width() - 1, int(ceil(center.x + r + 2.0)))
	var y0: int = maxi(0, int(floor(center.y - r - 2.0)))
	var y1: int = mini(img.get_height() - 1, int(ceil(center.y + r + 2.0)))
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var px: float = absf(float(x) + 0.5 - center.x)
			var py: float = absf(float(y) + 0.5 - center.y)
			var d: float = maxf(py * 0.866025 + px * 0.5, px) - r * 0.866
			var cov: float = clampf(0.8 - d, 0.0, 1.0)
			if cov > 0.0:
				var lt: float = clampf(0.55 - ((float(y) - center.y) * 0.7 + (float(x) - center.x) * 0.35) / maxf(r, 1.0) * 0.5, 0.0, 1.0)
				var c: Color = deep.lerp(mid, lt)
				if lt > 0.72:
					c = c.lerp(hi, (lt - 0.72) * 2.2)
				c.a = cov
				_blend_px(img, x, y, c)


static func _draw_diamond(img: Image, center: Vector2, rx: float, ry: float, deep: Color, mid: Color, hi: Color, rim: Color) -> void:
	var x0: int = maxi(0, int(floor(center.x - rx - 2.0)))
	var x1: int = mini(img.get_width() - 1, int(ceil(center.x + rx + 2.0)))
	var y0: int = maxi(0, int(floor(center.y - ry - 2.0)))
	var y1: int = mini(img.get_height() - 1, int(ceil(center.y + ry + 2.0)))
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var nx: float = (float(x) + 0.5 - center.x) / maxf(rx, 1.0)
			var ny: float = (float(y) + 0.5 - center.y) / maxf(ry, 1.0)
			var d: float = absf(nx) + absf(ny)
			var cov: float = clampf((1.0 - d) * minf(rx, ry) * 0.7 + 0.5, 0.0, 1.0)
			if cov > 0.0:
				var c: Color = mid
				if nx < 0.0 and ny < 0.0:
					c = hi.lerp(rim, 0.35)
				elif nx > 0.0 and ny > 0.0:
					c = deep
				elif ny < 0.0:
					c = mid.lerp(hi, 0.4)
				else:
					c = mid.lerp(deep, 0.45)
				c.a = cov
				_blend_px(img, x, y, c)
