class_name BalanceValidator
extends RefCounted

## Simulates and validates the 10-hour Valheim-style progression curve for Abyssal Vale
## across Tier 1 (Sunken Hollows), Tier 2 (Mycelial Depths), and Tier 3 (Gilded Sunless Wastes)
## for solo (1p) and co-op (4p, 8p) parties.
##
## Checks:
##   1. BFS gather -> refine -> craft -> boss summon -> key unlock -> next tier tool closure
##      (distinguishing true tech-tree circular deadlocks from missing world drop sources).
##   2. Real playtime budget per tier (gathering + smelting + base building + exploration +
##      boss prep + boss fight): targets 8.5-12.0 h solo, 6.5-9.5 h co-op.
##   3. Food HP/stamina curves vs. biome giant & boss damage (tier-appropriate survives >= 2
##      unblocked / >= 5 blocked; under-geared player feels genuinely endangered).
##   4. Weapon DPS (exact MeleeCombat 3-hit combo & BowCombat draw cycle) vs. Boss HP
##      (1p 3.5-7.0 min, 4p 4.0-8.0 min, 8p 5.0-9.0 min) and bow/melee parity.
##   5. Glider tier monotonicity (glider_t1 < glider_t2 < glider_t3 speed; strictly lower sink & drain).

const ITEM_DB_PATH: String = "res://scripts/data/item_db.gd"
const RECIPE_DB_PATH: String = "res://scripts/data/recipe_db.gd"
const ORE_VEIN_PATH: String = "res://scripts/world/ore_vein.gd"
const FOLIAGE_GEN_PATH: String = "res://scripts/world/foliage_generator.gd"
const SMELTER_PATH: String = "res://scripts/building/station_smelter.gd"
const WORKBENCH_PATH: String = "res://scripts/building/station_workbench.gd"
const FOOD_SYSTEM_PATH: String = "res://scripts/systems/food_system.gd"
const GLIDER_PATH: String = "res://scripts/player/glider_module.gd"
const MELEE_PATH: String = "res://scripts/player/melee_combat.gd"
const BOW_PATH: String = "res://scripts/player/bow_combat.gd"
const GIANT_BASE_PATH: String = "res://scripts/monsters/giant_monster_base.gd"
const INVENTORY_PATH: String = "res://scripts/systems/inventory.gd"
const MOBS_HOLLOWS_PATH: String = "res://scripts/monsters/mobs_hollows.gd"
const MOBS_MYCELIAL_PATH: String = "res://scripts/monsters/mobs_mycelial.gd"
const MOBS_GILDED_PATH: String = "res://scripts/monsters/mobs_gilded.gd"
const BOSS_1_PATH: String = "res://scripts/monsters/boss_aether_colossus.gd"
const BOSS_2_PATH: String = "res://scripts/monsters/boss_mycelia_sovereign.gd"
const BOSS_3_PATH: String = "res://scripts/monsters/boss_khafre.gd"

# Target bands (hours)
const SOLO_HOURS_MIN: float = 8.5
const SOLO_HOURS_MAX: float = 12.0
const COOP_HOURS_MIN: float = 6.5
const COOP_HOURS_MAX: float = 9.5

# Target boss TTK bands (minutes)
const TTK_TARGETS_MIN: Dictionary = {
	1: Vector2(3.5, 7.0),
	4: Vector2(4.0, 8.0),
	8: Vector2(5.0, 9.0),
}

# Survivability thresholds
const GEARED_MIN_UNBLOCKED_HITS: float = 2.0
const GEARED_MIN_BLOCKED_HITS: float = 5.0
const UNDERGEARED_MAX_UNBLOCKED_HITS: float = 4.25

# Bow vs melee paper DPS ratio band (bows trade DPS for range/safety)
const BOW_TO_MELEE_MAX_RATIO: float = 0.90
const BOW_TO_MELEE_MIN_RATIO: float = 0.45

# Realistic boss-fight uptime & co-op efficiency parameters
# Solo melee players dodge 16-26 m AoEs, recover stamina (0.75 s delay), and manage adds.
# Weakpoint/parry windows (~15-20% of hits at 2.0x, no 4.0x stacking after #84 fix) average ~1.18x.
const MELEE_BOSS_UPTIME_1P: float = 0.22
const MELEE_BOSS_WP_MULT: float = 1.18
const BOW_BOSS_UPTIME_1P: float = 0.34
const BOW_BOSS_WP_MULT: float = 1.10

# Team DPS multiplier relative to 1p effective DPS (accounts for split aggro, revives,
# AoE dodging, leg-room crowding, and add clearing in 1..8p giant hunts).
const COOP_TEAM_DPS_MULT: Dictionary = {
	1: 1.00,
	4: 2.05,
	8: 3.25,
}

# Documented live POI raw-material loot verified in poi_hollows.gd, poi_mycelial.gd, poi_gilded.gd
const POI_LOOT_BY_BIOME: Dictionary = {
	0: ["aether_shard", "resin", "flint", "stone", "wood"],
	1: ["spore_crown", "aether_silver_ore"],
	2: ["pharaoh_relic", "sunsteel_ore", "obsidian_gold", "golden_lotus", "crypt_linen", "pharaoh_dust", "crypt_wax"],
}

# Hand-forageable flora spawns verified in foliage_generator.gd
const HAND_FORAGE_BY_BIOME: Dictionary = {
	0: ["wild_berries", "cave_shroom", "hollow_moss", "fiber", "twigs"],
	1: ["jade_cap", "rose_cap", "luminous_spore"],
	2: ["golden_lotus", "gilded_grain", "fiber"],
}

# Boss definitions for simulation (keys, summon items, altar biome, guaranteed drops)
const BOSS_SPECS: Array[Dictionary] = [
	{
		"tier": 1,
		"biome": 0,
		"name": "Aether Colossus",
		"key_id": "colossus_heartstone",
		"summon_item": "aether_shard",
		"summon_count": 3,
		"script_path": BOSS_1_PATH,
		"melee_weapon": "flint_spear",
		"melee_quality": 1,
		"bow_weapon": "crude_bow",
		"arrow_item": "flint_arrow",
		"armor_set": ["hide_hood", "hide_tunic", "hide_leggings"],
		"shield": "wood_buckler",
		"food_combo": ["cooked_stag", "roasted_meat", "moss_soup"],
		"under_armor_set": [],
		"under_shield": "",
		"under_food_combo": ["wild_berries", "cave_shroom", "charred_shroom"],
	},
	{
		"tier": 2,
		"biome": 1,
		"name": "Mycelia Sovereign",
		"key_id": "sovereign_resin_core",
		"summon_item": "spore_crown",
		"summon_count": 3,
		"script_path": BOSS_2_PATH,
		"melee_weapon": "aether_longsword",
		"melee_quality": 1,
		"bow_weapon": "gnarl_recurve_bow",
		"arrow_item": "aether_arrow",
		"armor_set": ["aether_helm", "aether_cuirass", "aether_greaves"],
		"shield": "aether_kite_shield",
		"food_combo": ["serpent_steak", "jade_stew", "fungal_skewer"],
		"under_armor_set": ["hide_hood", "hide_tunic", "hide_leggings"],
		"under_shield": "wood_buckler",
		"under_food_combo": ["cooked_stag", "roasted_meat", "moss_soup"],
	},
	{
		"tier": 3,
		"biome": 2,
		"name": "Khafre, Sunless Colossus",
		"key_id": "crown_of_khafre",
		"summon_item": "pharaoh_relic",
		"summon_count": 3,
		"script_path": BOSS_3_PATH,
		"melee_weapon": "sunsteel_blade",
		"melee_quality": 1,
		"bow_weapon": "gale_sun_bow",
		"arrow_item": "obsidian_arrow",
		"armor_set": ["sunsteel_helm", "sunsteel_cuirass", "sunsteel_greaves"],
		"shield": "sunsteel_aegis",
		"food_combo": ["gilded_feast", "roasted_lotus", "golden_nectar"],
		"under_armor_set": ["fungal_hood", "fungal_mantle", "fungal_leggings"],
		"under_shield": "wood_buckler",
		"under_food_combo": ["cooked_stag", "roasted_meat", "moss_soup"],
	},
]

# Representative progression milestone shopping lists per tier (per player for gear/food,
# shared once for base stations & upgrades).
const TIER_BASE_RECIPES: Dictionary = {
	1: [
		"build_workbench", "build_campfire", "build_cooking_spit", "build_kiln",
		"build_bed", "build_storage_chest", "build_chopping_block", "build_tanning_rack",
		"build_wall_torch", "build_wall_torch", "build_wall_torch", "build_wall_torch",
	],
	2: [
		"build_smelter", "build_forge", "build_bellows", "build_aether_anvil",
		"build_waystone_portal", "build_standing_brazier", "build_standing_brazier",
	],
	3: [
		"build_blast_furnace", "build_artisan_bench", "build_trophy_shrine",
	],
}

const TIER_PLAYER_RECIPES: Dictionary = {
	1: [
		"craft_build_hammer", "craft_hand_torch", "craft_flint_knife", "craft_flint_axe",
		"craft_flint_pickaxe", "craft_flint_spear", "craft_wood_buckler",
		"craft_hide_hood", "craft_hide_tunic", "craft_hide_leggings",
		"craft_crude_bow", "craft_glider_t1", "craft_hip_lantern_t1",
		"craft_flint_arrow", "craft_flint_arrow", "craft_flint_arrow", "craft_flint_arrow",
		"craft_roasted_meat", "craft_roasted_meat", "craft_cooked_stag", "craft_cooked_stag",
		"craft_moss_soup", "craft_moss_soup",
	],
	2: [
		"craft_antler_pickaxe", "craft_copper_axe", "craft_copper_sword", "craft_copper_roundshield",
		"craft_copper_helm", "craft_copper_cuirass", "craft_copper_greaves",
		"craft_aether_axe", "craft_aether_pickaxe", "craft_aether_longsword", "craft_aether_kite_shield",
		"craft_aether_helm", "craft_aether_cuirass", "craft_aether_greaves",
		"craft_gnarl_recurve_bow", "craft_glider_t2", "craft_hip_lantern_t2",
		"craft_aether_arrow", "craft_aether_arrow", "craft_aether_arrow", "craft_aether_arrow",
		"craft_serpent_steak", "craft_serpent_steak", "craft_serpent_steak",
		"craft_jade_stew", "craft_jade_stew", "craft_rose_elixir", "craft_rose_elixir",
	],
	3: [
		"craft_sunsteel_pickaxe", "craft_sunsteel_axe", "craft_sunsteel_blade", "craft_sunsteel_aegis",
		"craft_sunsteel_helm", "craft_sunsteel_cuirass", "craft_sunsteel_greaves",
		"craft_obsidian_greatsword", "craft_gale_sun_bow", "craft_glider_t3", "craft_hip_lantern_t3",
		"craft_obsidian_arrow", "craft_obsidian_arrow", "craft_obsidian_arrow", "craft_obsidian_arrow",
		"craft_gilded_feast", "craft_gilded_feast", "craft_gilded_feast",
		"craft_roasted_lotus", "craft_roasted_lotus", "craft_golden_nectar", "craft_golden_nectar",
	],
}

# Shelter pieces typically built during each tier (base construction time + wood/stone sink)
const TIER_SHELTER_WOOD_STONE: Dictionary = {
	1: {"wood": 56, "stone": 12, "build_minutes_1p": 24.0, "explore_minutes_1p": 36.0, "hunt_prep_min_1p": 22.0, "retry_factor": 1.25},
	2: {"wood": 42, "stone": 38, "build_minutes_1p": 26.0, "explore_minutes_1p": 52.0, "hunt_prep_min_1p": 30.0, "retry_factor": 1.35},
	3: {"wood": 28, "stone": 96, "build_minutes_1p": 22.0, "explore_minutes_1p": 56.0, "hunt_prep_min_1p": 34.0, "retry_factor": 1.45},
}


## Runs all balance checks across the provided party sizes (default [1, 4, 8]).
static func run_full_validation(player_counts: Array[int] = [1, 4, 8]) -> Dictionary:
	var item_db: Node = _instantiate_script(ITEM_DB_PATH)
	var recipe_db: Node = _instantiate_script(RECIPE_DB_PATH)
	if item_db == null or recipe_db == null:
		_safe_free(item_db)
		_safe_free(recipe_db)
		return {
			"all_passed": false,
			"issues": ["Failed to load ItemDB or RecipeDB"],
			"warnings": [],
		}
	item_db.call("ensure_loaded")
	recipe_db.call("ensure_loaded")

	var ctx: Dictionary = _load_game_context()
	var issues: Array[String] = []
	var warnings: Array[String] = []

	var closure: Dictionary = validate_progression_closure(item_db, recipe_db, ctx)
	var gliders: Dictionary = validate_gliders(item_db, ctx)
	var survivability: Dictionary = validate_survivability(item_db, ctx)
	var boss_ttk: Dictionary = validate_boss_ttk(item_db, ctx, player_counts)
	var playtime: Dictionary = estimate_playtime(item_db, recipe_db, ctx, boss_ttk, player_counts)

	for s: String in closure.get("issues", []):
		issues.append("[CLOSURE] " + s)
	for s: String in closure.get("warnings", []):
		warnings.append("[CLOSURE] " + s)
	for s: String in gliders.get("issues", []):
		issues.append("[GLIDERS] " + s)
	for s: String in survivability.get("issues", []):
		issues.append("[SURVIVABILITY] " + s)
	for s: String in survivability.get("warnings", []):
		warnings.append("[SURVIVABILITY] " + s)
	for s: String in boss_ttk.get("issues", []):
		issues.append("[BOSS_TTK] " + s)
	for s: String in boss_ttk.get("warnings", []):
		warnings.append("[BOSS_TTK] " + s)
	for s: String in playtime.get("issues", []):
		issues.append("[PLAYTIME] " + s)
	for s: String in playtime.get("warnings", []):
		warnings.append("[PLAYTIME] " + s)

	_safe_free(item_db)
	_safe_free(recipe_db)

	return {
		"all_passed": issues.is_empty(),
		"closure": closure,
		"gliders": gliders,
		"survivability": survivability,
		"boss_ttk": boss_ttk,
		"playtime": playtime,
		"issues": issues,
		"warnings": warnings,
	}


## Validates BFS gather -> refine -> craft -> boss summon -> key unlock -> next tier tool closure.
static func validate_progression_closure(item_db: Node, recipe_db: Node, ctx: Dictionary) -> Dictionary:
	var all_recipes: Array = recipe_db.call("get_all_recipes")
	var all_items: Array = item_db.call("get_all_items")
	var items_by_id: Dictionary = {}
	for entry: Variant in all_items:
		if entry is Dictionary:
			items_by_id[str((entry as Dictionary).get("id", ""))] = entry

	var crafted_outputs: Dictionary = {}
	for rec_v: Variant in all_recipes:
		if rec_v is Dictionary:
			var out_id: String = str((rec_v as Dictionary).get("output", ""))
			if not out_id.is_empty():
				crafted_outputs[out_id] = true

	# Collect raw material sources verified in live scripts
	var live_mob_drops: Dictionary = ctx.get("mob_drops_by_biome", {})
	var tree_specs: Dictionary = ctx.get("tree_specs", {})
	var vein_specs: Dictionary = ctx.get("vein_specs", {})
	var upgrade_map: Dictionary = ctx.get("station_upgrades", {})

	var known_live_raw_sources: Dictionary = {}
	for b_idx: int in [0, 1, 2]:
		for iid: String in HAND_FORAGE_BY_BIOME.get(b_idx, []):
			known_live_raw_sources[iid] = "forage"
		for iid: String in POI_LOOT_BY_BIOME.get(b_idx, []):
			known_live_raw_sources[iid] = "poi"
		for iid_v: Variant in (live_mob_drops.get(b_idx, {}) as Dictionary).keys():
			known_live_raw_sources[str(iid_v)] = "mob"
	for species_v: Variant in tree_specs.keys():
		var spec: Dictionary = tree_specs[species_v]
		for d_v: Variant in spec.get("drops", []):
			if d_v is Dictionary:
				known_live_raw_sources[str((d_v as Dictionary).get("item_id", ""))] = "tree"
	for kind_v: Variant in vein_specs.keys():
		var vspec: Dictionary = vein_specs[kind_v]
		for y_v: Variant in vspec.get("yields", []):
			if y_v is Dictionary:
				known_live_raw_sources[str((y_v as Dictionary).get("item_id", ""))] = "vein"
	for bspec: Dictionary in BOSS_SPECS:
		var drops_dict: Dictionary = ctx.get("boss_drops", {}).get(int(bspec["tier"]), {})
		for iid_v: Variant in drops_dict.keys():
			known_live_raw_sources[str(iid_v)] = "boss"

	var missing_world_sources: Array[String] = []
	for iid_v: Variant in items_by_id.keys():
		var iid: String = str(iid_v)
		var it: Dictionary = items_by_id[iid]
		if str(it.get("category", "")) == "material" and not crafted_outputs.has(iid):
			if not known_live_raw_sources.has(iid):
				missing_world_sources.append(iid)
	missing_world_sources.sort()

	# Run BFS twice:
	#   1) Assume missing catalog raw materials are obtainable (isolates pure tech-tree/tool-tier deadlocks!)
	#   2) Strict live-sources-only (shows recipes currently blocked by missing live drop tables!)
	var tech_bfs: Dictionary = _run_bfs_closure(items_by_id, all_recipes, ctx, upgrade_map, missing_world_sources, true)
	var live_bfs: Dictionary = _run_bfs_closure(items_by_id, all_recipes, ctx, upgrade_map, [], false)

	var issues: Array[String] = []
	var warnings: Array[String] = []

	for rid: String in tech_bfs.get("unreachable_recipes", []):
		var reason: String = str(tech_bfs.get("blocked_reasons", {}).get(rid, "unknown"))
		issues.append("Tech-tree deadlock: recipe '%s' unreachable (%s)" % [rid, reason])

	for bspec: Dictionary in BOSS_SPECS:
		var key_id: String = str(bspec["key_id"])
		if not (tech_bfs.get("keys_unlocked", {}) as Dictionary).has(key_id):
			issues.append("Boss key deadlock: '%s' (%s) could not be unlocked" % [key_id, str(bspec["name"])])

	if not missing_world_sources.is_empty():
		warnings.append(
			"Catalog raw materials missing live world/mob drop tables (%d): %s (strict-live unreachable recipes: %d)"
			% [missing_world_sources.size(), ", ".join(missing_world_sources), (live_bfs.get("unreachable_recipes", []) as Array).size()]
		)

	return {
		"ok": issues.is_empty(),
		"deadlock_count": (tech_bfs.get("unreachable_recipes", []) as Array).size(),
		"unreachable_recipes": tech_bfs.get("unreachable_recipes", []),
		"blocked_reasons": tech_bfs.get("blocked_reasons", {}),
		"missing_world_sources": missing_world_sources,
		"strict_live_unreachable_count": (live_bfs.get("unreachable_recipes", []) as Array).size(),
		"strict_live_unreachable": live_bfs.get("unreachable_recipes", []),
		"boss_unlock_waves": tech_bfs.get("boss_unlock_waves", {}),
		"axe_tier_reached": int(tech_bfs.get("axe_tier", 0)),
		"pick_tier_reached": int(tech_bfs.get("pick_tier", 0)),
		"waves": tech_bfs.get("waves", []),
		"issues": issues,
		"warnings": warnings,
	}


static func _run_bfs_closure(
	items_by_id: Dictionary,
	all_recipes: Array,
	ctx: Dictionary,
	upgrade_map: Dictionary,
	assumed_raw_items: Array[String],
	allow_assumed: bool
) -> Dictionary:
	var tree_specs: Dictionary = ctx.get("tree_specs", {})
	var vein_specs: Dictionary = ctx.get("vein_specs", {})
	var mob_drops_by_biome: Dictionary = ctx.get("mob_drops_by_biome", {})
	var boss_drops: Dictionary = ctx.get("boss_drops", {})

	var reachable_items: Dictionary = {}
	var crafted_pieces: Dictionary = {}
	var unlocked_keys: Dictionary = {}
	var stations: Dictionary = {"hand": 1}
	var built_upgrades: Dictionary = {}
	var crafted_recipes: Dictionary = {}
	var boss_unlock_waves: Dictionary = {}
	var waves: Array[Dictionary] = []

	var axe_tier: int = 0
	var pick_tier: int = 0
	var biomes_unlocked: int = 1 # Start in Biome 0; Boss 1 opens Biome 1, Boss 2 opens Biome 2 (conservative gating)
	if allow_assumed:
		for iid: String in assumed_raw_items:
			var it_d: Dictionary = items_by_id.get(iid, {})
			var item_b: int = int(it_d.get("biome", 0))
			if item_b == 0:
				reachable_items[iid] = true

	var wave_idx: int = 0
	var changed: bool = true
	while changed and wave_idx < 30:
		changed = false
		wave_idx += 1
		var gained_items: Array[String] = []
		var gained_keys: Array[String] = []
		var prev_axe: int = axe_tier
		var prev_pick: int = pick_tier

		# 1. Gather raw materials permitted by current biome reach & tool tiers
		for b_idx: int in range(biomes_unlocked):
			for iid: String in HAND_FORAGE_BY_BIOME.get(b_idx, []):
				if not reachable_items.has(iid):
					reachable_items[iid] = true
					gained_items.append(iid)
					changed = true
			for iid: String in POI_LOOT_BY_BIOME.get(b_idx, []):
				if not reachable_items.has(iid):
					reachable_items[iid] = true
					gained_items.append(iid)
					changed = true
			var md: Dictionary = mob_drops_by_biome.get(b_idx, {})
			for iid_v: Variant in md.keys():
				var iid_s: String = str(iid_v)
				if not reachable_items.has(iid_s):
					reachable_items[iid_s] = true
					gained_items.append(iid_s)
					changed = true
			if allow_assumed:
				for iid_a: String in assumed_raw_items:
					var it_a: Dictionary = items_by_id.get(iid_a, {})
					if int(it_a.get("biome", 0)) <= b_idx and not reachable_items.has(iid_a):
						reachable_items[iid_a] = true
						gained_items.append(iid_a)
						changed = true

		# Trees require axe_tier >= required_tier (tier 0 saplings/shrubs are hand-gatherable)
		for sp_v: Variant in tree_specs.keys():
			var sp: Dictionary = tree_specs[sp_v]
			var req_t: int = int(sp.get("tier", 0))
			var sp_biome: int = 0
			if str(sp_v) == "gnarl":
				sp_biome = 1
			elif str(sp_v) == "acacia":
				sp_biome = 2
			if sp_biome < biomes_unlocked and (req_t == 0 or axe_tier >= req_t):
				for d_v: Variant in sp.get("drops", []):
					if d_v is Dictionary:
						var di: String = str((d_v as Dictionary).get("item_id", ""))
						if not di.is_empty() and not reachable_items.has(di):
							reachable_items[di] = true
							gained_items.append(di)
							changed = true

		# Ore veins require pick_tier >= required_tier (tier 0 stone/flint are hand-gatherable)
		for vk_v: Variant in vein_specs.keys():
			var vs: Dictionary = vein_specs[vk_v]
			var req_v: int = int(vs.get("required_tier", 0))
			var vk_s: String = str(vk_v)
			var v_biome: int = 0
			if vk_s == "aether_silver" or vk_s == "luminous_crystal":
				v_biome = 1
			elif vk_s == "sunsteel" or vk_s == "obsidian_gold":
				v_biome = 2
			if v_biome < biomes_unlocked and (req_v == 0 or pick_tier >= req_v):
				for y_v: Variant in vs.get("yields", []):
					if y_v is Dictionary:
						var yi: String = str((y_v as Dictionary).get("item_id", ""))
						if not yi.is_empty() and not reachable_items.has(yi):
							reachable_items[yi] = true
							gained_items.append(yi)
							changed = true

		# 2. Craft any newly satisfied recipes
		for rec_v: Variant in all_recipes:
			if not (rec_v is Dictionary):
				continue
			var rec: Dictionary = rec_v
			var rid: String = str(rec.get("id", ""))
			if crafted_recipes.has(rid):
				continue
			var st: String = str(rec.get("station", "hand")).to_lower()
			var st_lvl: int = int(rec.get("station_level", 0))
			if st_lvl > 0 and int(stations.get(st, 0)) < st_lvl:
				continue
			var keys_ok: bool = true
			for k_v: Variant in rec.get("boss_keys_required", []):
				if not unlocked_keys.has(str(k_v)):
					keys_ok = false
					break
			if not keys_ok:
				continue
			var ings_ok: bool = true
			for ing_v: Variant in rec.get("ingredients", []):
				if ing_v is Dictionary:
					var ing_id: String = str((ing_v as Dictionary).get("id", ""))
					if not reachable_items.has(ing_id):
						ings_ok = false
						break
			if not ings_ok:
				continue

			crafted_recipes[rid] = true
			changed = true
			var cat: String = str(rec.get("category", "")).to_lower()
			if cat == "build":
				var piece_id: String = str(rec.get("piece_id", "")).to_lower()
				if not piece_id.is_empty():
					crafted_pieces[piece_id] = true
					_apply_station_piece(piece_id, stations, built_upgrades, upgrade_map)
			var out_id: String = str(rec.get("output", ""))
			if not out_id.is_empty():
				if not reachable_items.has(out_id):
					reachable_items[out_id] = true
					gained_items.append(out_id)
				var out_item: Dictionary = items_by_id.get(out_id, {})
				var t_kind: String = str(out_item.get("tool_kind", "")).to_lower()
				var t_tier: int = int(out_item.get("tool_tier", 0))
				if t_kind == "axe" and t_tier > axe_tier:
					axe_tier = t_tier
				elif t_kind == "pickaxe" and t_tier > pick_tier:
					pick_tier = t_tier

		# 3. Boss summoning & key unlocks once summon item is reachable in that biome
		for bspec: Dictionary in BOSS_SPECS:
			var b_key: String = str(bspec["key_id"])
			if unlocked_keys.has(b_key):
				continue
			var b_biome: int = int(bspec["biome"])
			var b_tier: int = int(bspec["tier"])
			var summon_id: String = str(bspec["summon_item"])
			if b_biome < biomes_unlocked and reachable_items.has(summon_id):
				# Require at least one tier-appropriate melee weapon to be craftable
				var req_wep: String = str(bspec["melee_weapon"])
				if b_tier == 1 or reachable_items.has(req_wep) or reachable_items.has("copper_sword"):
					unlocked_keys[b_key] = true
					reachable_items[b_key] = true
					boss_unlock_waves[b_key] = wave_idx
					gained_keys.append(b_key)
					changed = true
					var bd: Dictionary = boss_drops.get(b_tier, {})
					for drop_id_v: Variant in bd.keys():
						var drop_id: String = str(drop_id_v)
						if not reachable_items.has(drop_id):
							reachable_items[drop_id] = true
							gained_items.append(drop_id)
					if b_tier == 1 and biomes_unlocked < 2:
						biomes_unlocked = 2
					elif b_tier == 2 and biomes_unlocked < 3:
						biomes_unlocked = 3

		if changed:
			waves.append({
				"wave": wave_idx,
				"axe_tier": axe_tier,
				"pick_tier": pick_tier,
				"prev_axe": prev_axe,
				"prev_pick": prev_pick,
				"gained_count": gained_items.size(),
				"gained_keys": gained_keys,
			})

	var unreachable: Array[String] = []
	var blocked_reasons: Dictionary = {}
	for rec_v: Variant in all_recipes:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v
		var rid: String = str(rec.get("id", ""))
		if crafted_recipes.has(rid):
			continue
		unreachable.append(rid)
		var reasons: Array[String] = []
		var st: String = str(rec.get("station", "hand")).to_lower()
		var st_lvl: int = int(rec.get("station_level", 0))
		if st_lvl > 0 and int(stations.get(st, 0)) < st_lvl:
			reasons.append("station=%s L%d (have L%d)" % [st, st_lvl, int(stations.get(st, 0))])
		for k_v: Variant in rec.get("boss_keys_required", []):
			var ks: String = str(k_v)
			if not unlocked_keys.has(ks):
				reasons.append("key=%s" % ks)
		for ing_v: Variant in rec.get("ingredients", []):
			if ing_v is Dictionary:
				var iid: String = str((ing_v as Dictionary).get("id", ""))
				if not reachable_items.has(iid):
					reasons.append("item=%s" % iid)
		blocked_reasons[rid] = "; ".join(reasons)
	unreachable.sort()

	return {
		"reachable_items": reachable_items,
		"keys_unlocked": unlocked_keys,
		"boss_unlock_waves": boss_unlock_waves,
		"axe_tier": axe_tier,
		"pick_tier": pick_tier,
		"unreachable_recipes": unreachable,
		"blocked_reasons": blocked_reasons,
		"waves": waves,
	}


static func _apply_station_piece(
	piece_id: String,
	stations: Dictionary,
	built_upgrades: Dictionary,
	upgrade_map: Dictionary
) -> void:
	match piece_id:
		"workbench", "campfire", "cooking_spit", "kiln", "smelter", "forge", "blast_furnace":
			stations[piece_id] = maxi(int(stations.get(piece_id, 0)), 1)
		"artisan_bench", "artisan":
			stations["artisan"] = maxi(int(stations.get("artisan", 0)), 1)
	# Recompute upgrade levels once base station exists
	for st_name_v: Variant in upgrade_map.keys():
		var st_name: String = str(st_name_v)
		var per_upg: Dictionary = upgrade_map[st_name_v]
		if per_upg.has(piece_id):
			built_upgrades[piece_id] = true
		if int(stations.get(st_name, 0)) >= 1:
			var lvl: int = 1
			for upg_id_v: Variant in per_upg.keys():
				if built_upgrades.has(str(upg_id_v)):
					lvl += int(per_upg[upg_id_v])
			stations[st_name] = maxi(int(stations.get(st_name, 0)), lvl)


## Checks glider_t1..t3 strictly increase speed/lift/durability and strictly decrease sink & drain.
static func validate_gliders(item_db: Node, ctx: Dictionary) -> Dictionary:
	var issues: Array[String] = []
	var rows: Array[Dictionary] = []
	var ids: Array[String] = ["glider_t1", "glider_t2", "glider_t3"]
	for gid: String in ids:
		var it: Dictionary = item_db.call("get_item", gid)
		if it.is_empty():
			issues.append("Missing glider item '%s' in ItemDB" % gid)
			continue
		rows.append({
			"id": gid,
			"glide_speed": float(it.get("glide_speed", 0.0)),
			"sink_rate": float(it.get("sink_rate", 0.0)),
			"stamina_drain_per_s": float(it.get("stamina_drain_per_s", 0.0)),
			"lift_mult": float(it.get("lift_mult", 0.0)),
			"turn_rate": float(it.get("turn_rate", 0.0)),
			"max_durability": float(it.get("max_durability", 0.0)),
		})

	for i: int in range(1, rows.size()):
		var prev: Dictionary = rows[i - 1]
		var cur: Dictionary = rows[i]
		if float(cur["glide_speed"]) <= float(prev["glide_speed"]):
			issues.append("%s glide_speed (%.2f) must exceed %s (%.2f)" % [cur["id"], cur["glide_speed"], prev["id"], prev["glide_speed"]])
		if float(cur["sink_rate"]) >= float(prev["sink_rate"]):
			issues.append("%s sink_rate (%.2f) must be lower than %s (%.2f)" % [cur["id"], cur["sink_rate"], prev["id"], prev["sink_rate"]])
		if float(cur["stamina_drain_per_s"]) >= float(prev["stamina_drain_per_s"]):
			issues.append("%s stamina_drain_per_s (%.2f) must be lower than %s (%.2f)" % [cur["id"], cur["stamina_drain_per_s"], prev["id"], prev["stamina_drain_per_s"]])
		if float(cur["lift_mult"]) <= float(prev["lift_mult"]):
			issues.append("%s lift_mult (%.2f) must exceed %s (%.2f)" % [cur["id"], cur["lift_mult"], prev["id"], prev["lift_mult"]])
		if float(cur["max_durability"]) <= float(prev["max_durability"]):
			issues.append("%s max_durability (%.0f) must exceed %s (%.0f)" % [cur["id"], cur["max_durability"], prev["id"], prev["max_durability"]])

	# Cross-check GliderModule fallback TIER_DEFS monotonicity as well
	var mod_defs: Dictionary = ctx.get("glider_tier_defs", {})
	for t: int in [2, 3]:
		if mod_defs.has(t - 1) and mod_defs.has(t):
			var p: Dictionary = mod_defs[t - 1]
			var c: Dictionary = mod_defs[t]
			if float(c.get("cruise", 0.0)) <= float(p.get("cruise", 0.0)):
				issues.append("GliderModule TIER_DEFS[%d] cruise must exceed tier %d" % [t, t - 1])
			if float(c.get("min_sink", 0.0)) >= float(p.get("min_sink", 0.0)):
				issues.append("GliderModule TIER_DEFS[%d] min_sink must be below tier %d" % [t, t - 1])
			if float(c.get("stamina_drain", 0.0)) >= float(p.get("stamina_drain", 0.0)):
				issues.append("GliderModule TIER_DEFS[%d] stamina_drain must be below tier %d" % [t, t - 1])

	return {
		"ok": issues.is_empty(),
		"rows": rows,
		"issues": issues,
	}


## Validates food HP/stamina curves vs. biome giant and boss attack damage.
static func validate_survivability(item_db: Node, ctx: Dictionary) -> Dictionary:
	var base_hp: float = float(ctx.get("base_hp", 60.0))
	var base_stam: float = float(ctx.get("base_stamina", 60.0))
	var base_chip: float = float(ctx.get("block_chip_mult", 0.22))
	var giant_stats: Dictionary = ctx.get("mob_stats_by_biome", {})
	var boss_stats: Dictionary = ctx.get("boss_stats", {})

	var issues: Array[String] = []
	var warnings: Array[String] = []
	var tier_reports: Array[Dictionary] = []

	for bspec: Dictionary in BOSS_SPECS:
		var tier: int = int(bspec["tier"])
		var biome: int = int(bspec["biome"])
		var food_hp: float = base_hp
		var food_stam: float = base_stam
		for fid: String in bspec["food_combo"]:
			var f: Dictionary = item_db.call("get_item", fid)
			food_hp += float(f.get("hp_bonus", 0.0))
			food_stam += float(f.get("stamina_bonus", 0.0))

		var armor_total: float = 0.0
		for aid: String in bspec["armor_set"]:
			var a: Dictionary = item_db.call("get_item", aid)
			armor_total += float(a.get("armor", 0.0))
		var shield_ba: float = 0.0
		var sh_id: String = str(bspec["shield"])
		if not sh_id.is_empty():
			shield_ba = float(item_db.call("get_item", sh_id).get("block_armor", 0.0))
		var chip_mult: float = base_chip * (100.0 / (100.0 + shield_ba))
		var armor_mult: float = 100.0 / (100.0 + armor_total)

		var u_hp: float = base_hp
		for fid: String in bspec["under_food_combo"]:
			u_hp += float(item_db.call("get_item", fid).get("hp_bonus", 0.0))
		var u_armor: float = 0.0
		for aid: String in bspec["under_armor_set"]:
			u_armor += float(item_db.call("get_item", aid).get("armor", 0.0))
		var u_armor_mult: float = 100.0 / (100.0 + u_armor)

		var peak_giant_dmg: float = 0.0
		var peak_giant_id: String = ""
		for m: Dictionary in giant_stats.get(biome, []):
			var mdmg: float = float(m.get("damage", 0.0))
			if mdmg > peak_giant_dmg:
				peak_giant_dmg = mdmg
				peak_giant_id = str(m.get("id", ""))

		var bstat: Dictionary = boss_stats.get(tier, {})
		var boss_peak_dmg: float = float(bstat.get("peak_damage", 50.0))
		var threat_dmg: float = maxf(peak_giant_dmg, boss_peak_dmg)

		var g_unblk_dmg: float = threat_dmg * armor_mult
		var g_blk_dmg: float = g_unblk_dmg * chip_mult
		var g_unblk_hits: float = food_hp / maxf(0.1, g_unblk_dmg)
		var g_blk_hits: float = food_hp / maxf(0.1, g_blk_dmg)

		var u_unblk_dmg: float = threat_dmg * u_armor_mult
		var u_unblk_hits: float = u_hp / maxf(0.1, u_unblk_dmg)

		if g_unblk_hits < GEARED_MIN_UNBLOCKED_HITS:
			issues.append("T%d geared player (%0.f HP, %0.f armor) dies in %.2f unblocked hits vs %.1f dmg (< %.1f)" % [tier, food_hp, armor_total, g_unblk_hits, threat_dmg, GEARED_MIN_UNBLOCKED_HITS])
		if g_blk_hits < GEARED_MIN_BLOCKED_HITS:
			issues.append("T%d geared player dies in %.2f blocked hits vs %.1f dmg (< %.1f)" % [tier, g_blk_hits, threat_dmg, GEARED_MIN_BLOCKED_HITS])
		if u_unblk_hits > UNDERGEARED_MAX_UNBLOCKED_HITS:
			warnings.append("T%d under-geared player survives %.2f unblocked hits vs %.1f peak dmg (> %.2f danger check)" % [tier, u_unblk_hits, threat_dmg, UNDERGEARED_MAX_UNBLOCKED_HITS])

		tier_reports.append({
			"tier": tier,
			"biome": biome,
			"geared_hp": food_hp,
			"geared_stamina": food_stam,
			"geared_armor": armor_total,
			"shield_block_armor": shield_ba,
			"peak_giant_id": peak_giant_id,
			"peak_giant_dmg": peak_giant_dmg,
			"boss_peak_dmg": boss_peak_dmg,
			"threat_dmg": threat_dmg,
			"geared_unblocked_hits": g_unblk_hits,
			"geared_blocked_hits": g_blk_hits,
			"under_hp": u_hp,
			"under_armor": u_armor,
			"under_unblocked_hits": u_unblk_hits,
		})

	return {
		"ok": issues.is_empty(),
		"tiers": tier_reports,
		"issues": issues,
		"warnings": warnings,
	}


## Computes weapon paper DPS & boss TTK using exact MeleeCombat combo & BowCombat draw math.
static func validate_boss_ttk(item_db: Node, ctx: Dictionary, player_counts: Array[int]) -> Dictionary:
	var combo_factor: float = float(ctx.get("melee_combo_dps_factor", 1.84))
	var bow_full_draw_s: float = float(ctx.get("bow_full_draw_s", 0.65))
	var bow_perf_mult: float = float(ctx.get("bow_perf_mult", 1.15))
	var coop_hp_per_extra: float = float(ctx.get("coop_hp_per_player", 0.40))
	var boss_stats: Dictionary = ctx.get("boss_stats", {})

	var issues: Array[String] = []
	var warnings: Array[String] = []
	var rows: Array[Dictionary] = []

	for bspec: Dictionary in BOSS_SPECS:
		var tier: int = int(bspec["tier"])
		var bname: String = str(bspec["name"])
		var bstat: Dictionary = boss_stats.get(tier, {})
		var base_hp: float = float(bstat.get("hp", 2400.0))
		var base_poise: float = float(bstat.get("poise", 420.0))

		var w_id: String = str(bspec["melee_weapon"])
		var w_q: int = int(bspec["melee_quality"])
		var w_stats: Dictionary = item_db.call("get_item_stats", w_id, w_q)
		var w_dmg: float = float(w_stats.get("damage", 18.0))
		var w_spd: float = float(w_stats.get("speed", 1.0))
		var melee_paper_dps: float = combo_factor * w_dmg * w_spd
		var melee_eff_1p: float = melee_paper_dps * MELEE_BOSS_UPTIME_1P * MELEE_BOSS_WP_MULT

		var b_id: String = str(bspec["bow_weapon"])
		var a_id: String = str(bspec["arrow_item"])
		var bow_stats: Dictionary = item_db.call("get_item_stats", b_id, 1)
		var arrow_stats: Dictionary = item_db.call("get_item_stats", a_id, 1)
		var shot_dmg: float = (float(bow_stats.get("damage", 12.0)) + float(arrow_stats.get("damage", 8.0))) * bow_perf_mult
		var draw_cycle_s: float = (bow_full_draw_s / maxf(0.25, float(bow_stats.get("draw_speed", 1.0)))) + 0.15
		var bow_paper_dps: float = shot_dmg / maxf(0.2, draw_cycle_s)
		var bow_eff_1p: float = bow_paper_dps * BOW_BOSS_UPTIME_1P * BOW_BOSS_WP_MULT
		var bow_ratio: float = bow_paper_dps / maxf(0.1, melee_paper_dps)

		if bow_ratio > BOW_TO_MELEE_MAX_RATIO:
			issues.append("T%d bow+arrow (%s+%s) paper DPS %.1f exceeds %.0f%% of %s (%.1f, ratio=%.2fx)" % [tier, b_id, a_id, bow_paper_dps, BOW_TO_MELEE_MAX_RATIO * 100.0, w_id, melee_paper_dps, bow_ratio])
		elif bow_ratio < BOW_TO_MELEE_MIN_RATIO:
			warnings.append("T%d bow+arrow (%s+%s) paper DPS %.1f is below %.0f%% of %s (%.1f, ratio=%.2fx)" % [tier, b_id, a_id, bow_paper_dps, BOW_TO_MELEE_MIN_RATIO * 100.0, w_id, melee_paper_dps, bow_ratio])

		var ttk_by_pc: Dictionary = {}
		for pc: int in player_counts:
			var clamped_pc: int = clampi(pc, 1, 8)
			var scaled_hp: float = base_hp * (1.0 + coop_hp_per_extra * float(clamped_pc - 1))
			var team_mult: float = float(COOP_TEAM_DPS_MULT.get(clamped_pc, 1.0 + 0.35 * float(clamped_pc - 1)))
			var melee_team_dps: float = melee_eff_1p * team_mult
			var bow_team_dps: float = bow_eff_1p * team_mult
			var melee_ttk_min: float = (scaled_hp / maxf(0.1, melee_team_dps)) / 60.0
			var bow_ttk_min: float = (scaled_hp / maxf(0.1, bow_team_dps)) / 60.0

			ttk_by_pc[clamped_pc] = {
				"scaled_hp": scaled_hp,
				"melee_team_dps": melee_team_dps,
				"melee_ttk_min": melee_ttk_min,
				"bow_team_dps": bow_team_dps,
				"bow_ttk_min": bow_ttk_min,
			}

			if TTK_TARGETS_MIN.has(clamped_pc):
				var band: Vector2 = TTK_TARGETS_MIN[clamped_pc]
				if melee_ttk_min < band.x or melee_ttk_min > band.y:
					issues.append("Boss %d (%s) melee TTK at %dp = %.2f min (target %.1f-%.1f min)" % [tier, bname, clamped_pc, melee_ttk_min, band.x, band.y])
				if bow_ttk_min < band.x * 0.72:
					issues.append("Boss %d (%s) bow melt at %dp = %.2f min (below %.2f min floor)" % [tier, bname, clamped_pc, bow_ttk_min, band.x * 0.72])
				elif bow_ttk_min > band.y * 1.15:
					warnings.append("Boss %d (%s) bow TTK at %dp = %.2f min (slow vs %.1f min)" % [tier, bname, clamped_pc, bow_ttk_min, band.y])

		rows.append({
			"tier": tier,
			"name": bname,
			"base_hp": base_hp,
			"base_poise": base_poise,
			"melee_weapon": w_id,
			"melee_paper_dps": melee_paper_dps,
			"melee_eff_1p": melee_eff_1p,
			"bow_weapon": b_id,
			"arrow_item": a_id,
			"bow_paper_dps": bow_paper_dps,
			"bow_eff_1p": bow_eff_1p,
			"bow_to_melee_ratio": bow_ratio,
			"by_players": ttk_by_pc,
		})

	return {
		"ok": issues.is_empty(),
		"rows": rows,
		"issues": issues,
		"warnings": warnings,
	}


## Estimates total progression playtime by tier (gather + smelt + base + explore + prep + boss).
static func estimate_playtime(
	item_db: Node,
	recipe_db: Node,
	ctx: Dictionary,
	boss_ttk: Dictionary,
	player_counts: Array[int]
) -> Dictionary:
	var smelter_cfgs: Dictionary = ctx.get("smelter_configs", {})
	var kiln_s: float = float((smelter_cfgs.get("kiln", {}) as Dictionary).get("process_time_s", 15.0))
	var smelt_s: float = float((smelter_cfgs.get("smelter", {}) as Dictionary).get("process_time_s", 20.0))
	var blast_s: float = float((smelter_cfgs.get("blast_furnace", {}) as Dictionary).get("process_time_s", 25.0))
	var carry_cap: float = float(ctx.get("base_max_weight", 300.0))

	# Map refined item -> recipe dictionary for raw cost expansion
	var ref_recipes: Dictionary = {}
	for rec_v: Variant in recipe_db.call("get_all_recipes"):
		if rec_v is Dictionary:
			var rec: Dictionary = rec_v
			var out_id: String = str(rec.get("output", ""))
			if str(rec.get("category", "")) == "material" and not out_id.is_empty():
				ref_recipes[out_id] = rec

	var by_players: Dictionary = {}
	var issues: Array[String] = []
	var warnings: Array[String] = []

	var boss_ttk_rows: Dictionary = {}
	for row: Dictionary in boss_ttk.get("rows", []):
		boss_ttk_rows[int(row["tier"])] = row

	for pc: int in player_counts:
		var n: int = clampi(pc, 1, 8)
		# Co-op scales gear recipes by n, but players gather/explore in parallel with shared stations
		# and some social/revive overhead. Typical Valheim pacing: 4p/8p ~ 75-85% of solo hours.
		var gather_parallel_factor: float = 1.0
		var explore_factor: float = 1.0
		var build_factor: float = 1.0
		var smelt_parallel_stations: float = 1.8
		if n >= 8:
			gather_parallel_factor = 0.62
			explore_factor = 0.72
			build_factor = 0.75
			smelt_parallel_stations = 5.5
		elif n >= 4:
			gather_parallel_factor = 0.70
			explore_factor = 0.78
			build_factor = 0.80
			smelt_parallel_stations = 3.2
		elif n > 1:
			gather_parallel_factor = 0.82
			explore_factor = 0.86
			build_factor = 0.88
			smelt_parallel_stations = 2.2

		var tiers_out: Array[Dictionary] = []
		var total_min: float = 0.0

		for tier: int in [1, 2, 3]:
			var cost: Dictionary = {}
			for rid: String in TIER_BASE_RECIPES.get(tier, []):
				var r: Dictionary = recipe_db.call("get_recipe", rid)
				_add_ingredients(cost, r, 1)
			for rid: String in TIER_PLAYER_RECIPES.get(tier, []):
				var r: Dictionary = recipe_db.call("get_recipe", rid)
				_add_ingredients(cost, r, n)

			var expanded: Dictionary = _expand_raw_materials(cost, ref_recipes)
			var raw: Dictionary = expanded["raw"]
			var refined: Dictionary = expanded["refined"]
			var extra: Dictionary = TIER_SHELTER_WOOD_STONE.get(tier, {})
			raw["wood"] = int(raw.get("wood", 0)) + int(extra.get("wood", 0))
			raw["stone"] = int(raw.get("stone", 0)) + int(extra.get("stone", 0))

			# Compute gather time (seconds per unit + travel/haul time based on item weight)
			var gather_min_raw: float = 0.0
			var total_weight: float = 0.0
			for iid_v: Variant in raw.keys():
				var iid: String = str(iid_v)
				var cnt: int = int(raw[iid_v])
				var it: Dictionary = item_db.call("get_item", iid)
				var w: float = float(it.get("weight", 1.0))
				total_weight += w * float(cnt)
				gather_min_raw += float(cnt) * _seconds_per_raw_unit(iid, tier) / 60.0

			# Ore/stone hauling trips to base (each trip ~4.5 min round-trip solo)
			var haul_trips: float = total_weight / maxf(100.0, carry_cap * 0.85)
			var haul_min: float = haul_trips * 4.5
			var solo_gather_base: float = gather_min_raw + haul_min
			var gather_min: float = solo_gather_base
			if n > 1:
				# n players harvest and haul concurrently; modest overhead covers regrouping & revives.
				var coop_overhead: float = 1.0 + (0.06 * float(n - 1))
				gather_min = (solo_gather_base / float(n)) * gather_parallel_factor * coop_overhead

			# Smelting / Kiln time (players run kiln + smelter concurrently while doing other tasks;
			# count active wait/loading overhead = 38% of parallelized furnace time!)
			var coal_cnt: int = int(refined.get("coal", 0))
			var copper_cnt: int = int(refined.get("copper_ingot", 0))
			var silver_cnt: int = int(refined.get("aether_silver_ingot", 0))
			var sun_cnt: int = int(refined.get("sunsteel_ingot", 0))
			var alloy_cnt: int = int(refined.get("gilded_alloy", 0))
			var raw_furnace_s: float = (
				float(coal_cnt) * kiln_s * 0.5
				+ float(copper_cnt + silver_cnt) * smelt_s
				+ float(sun_cnt + alloy_cnt) * blast_s
			)
			var smelt_active_min: float = (raw_furnace_s / maxf(1.0, smelt_parallel_stations)) * 0.38 / 60.0

			var build_min: float = float(extra.get("build_minutes_1p", 20.0)) * build_factor
			var explore_min: float = float(extra.get("explore_minutes_1p", 40.0)) * explore_factor
			var prep_min: float = float(extra.get("hunt_prep_min_1p", 25.0)) * explore_factor

			var b_row: Dictionary = boss_ttk_rows.get(tier, {})
			var b_pc: Dictionary = (b_row.get("by_players", {}) as Dictionary).get(n, {})
			var boss_fight_min: float = float(b_pc.get("melee_ttk_min", 4.5)) * float(extra.get("retry_factor", 1.3))

			var tier_total_min: float = gather_min + smelt_active_min + build_min + explore_min + prep_min + boss_fight_min
			total_min += tier_total_min

			tiers_out.append({
				"tier": tier,
				"gather_min": gather_min,
				"smelt_min": smelt_active_min,
				"build_min": build_min,
				"explore_min": explore_min,
				"prep_min": prep_min,
				"boss_min": boss_fight_min,
				"total_min": tier_total_min,
				"total_hours": tier_total_min / 60.0,
				"ingots_total": copper_cnt + silver_cnt + sun_cnt + alloy_cnt,
				"coal_total": coal_cnt,
				"raw_weight": total_weight,
			})

		var total_h: float = total_min / 60.0
		var lo: float = SOLO_HOURS_MIN if n == 1 else COOP_HOURS_MIN
		var hi: float = SOLO_HOURS_MAX if n == 1 else COOP_HOURS_MAX
		if total_h < lo or total_h > hi:
			issues.append("%dp total playtime %.2f h outside target %.1f-%.1f h" % [n, total_h, lo, hi])

		by_players[n] = {
			"total_hours": total_h,
			"total_min": total_min,
			"target_min_h": lo,
			"target_max_h": hi,
			"tiers": tiers_out,
		}

	return {
		"ok": issues.is_empty(),
		"by_players": by_players,
		"issues": issues,
		"warnings": warnings,
	}


static func _add_ingredients(cost: Dictionary, recipe: Dictionary, mult: int) -> void:
	if recipe.is_empty() or mult <= 0:
		return
	for ing_v: Variant in recipe.get("ingredients", []):
		if ing_v is Dictionary:
			var d: Dictionary = ing_v
			var iid: String = str(d.get("id", ""))
			if not iid.is_empty():
				cost[iid] = int(cost.get(iid, 0)) + int(d.get("count", 0)) * mult


static func _expand_raw_materials(cost: Dictionary, ref_recipes: Dictionary) -> Dictionary:
	var raw: Dictionary = {}
	var refined: Dictionary = {}
	var queue: Array[Dictionary] = []
	for iid_v: Variant in cost.keys():
		queue.append({"id": str(iid_v), "count": int(cost[iid_v])})

	var safety: int = 0
	while not queue.is_empty() and safety < 2000:
		safety += 1
		var entry: Dictionary = queue.pop_back()
		var iid: String = str(entry["id"])
		var cnt: int = int(entry["count"])
		if ref_recipes.has(iid):
			refined[iid] = int(refined.get(iid, 0)) + cnt
			var rec: Dictionary = ref_recipes[iid]
			var out_cnt: int = maxi(1, int(rec.get("output_count", 1)))
			var batches: int = int(ceil(float(cnt) / float(out_cnt)))
			for ing_v: Variant in rec.get("ingredients", []):
				if ing_v is Dictionary:
					var ing_d: Dictionary = ing_v
					queue.append({
						"id": str(ing_d.get("id", "")),
						"count": int(ing_d.get("count", 0)) * batches,
					})
		else:
			raw[iid] = int(raw.get(iid, 0)) + cnt

	return {"raw": raw, "refined": refined}


static func _seconds_per_raw_unit(item_id: String, tier: int) -> float:
	# Derived from live OreVein (3 stages x 2-3 ore/vein) & FoliageGenerator (3-4 wood/tree)
	# yields plus cavern search/travel time between sparse nodes.
	match item_id:
		"copper_ore":
			return 7.5
		"aether_silver_ore":
			return 10.5
		"sunsteel_ore", "obsidian_gold":
			return 12.5
		"aether_crystal":
			return 14.0
		"wood":
			return 3.0
		"gnarlwood":
			return 4.5
		"acacia_wood":
			return 5.5
		"stone", "flint":
			return 2.6
		"boar_hide", "stag_hide", "raw_meat", "stag_meat", "raw_serpent_meat", "serpent_scale", "carapace", "chitin_shard", "ancient_bone", "monster_fang":
			return 13.0 + float(tier - 1) * 3.0
		"golden_lotus", "pharaoh_dust", "crypt_linen", "crypt_wax":
			return 12.0
		_:
			return 5.0


## Loads live constants and loot/stat tables directly from repository scripts (freeing temp nodes).
static func _load_game_context() -> Dictionary:
	var ctx: Dictionary = {}

	var ore_gd: GDScript = load(ORE_VEIN_PATH) as GDScript
	if ore_gd != null:
		ctx["vein_specs"] = ore_gd.get_script_constant_map().get("VEIN_SPECS", {})

	var fol_gd: GDScript = load(FOLIAGE_GEN_PATH) as GDScript
	if fol_gd != null:
		ctx["tree_specs"] = fol_gd.get_script_constant_map().get("TREE_SPECS", {})

	var sm_gd: GDScript = load(SMELTER_PATH) as GDScript
	if sm_gd != null:
		ctx["smelter_configs"] = sm_gd.get_script_constant_map().get("STATION_CONFIGS", {})

	var wb_gd: GDScript = load(WORKBENCH_PATH) as GDScript
	if wb_gd != null:
		ctx["station_upgrades"] = wb_gd.get_script_constant_map().get("UPGRADES_BY_STATION", {})

	var food_gd: GDScript = load(FOOD_SYSTEM_PATH) as GDScript
	if food_gd != null:
		var fc: Dictionary = food_gd.get_script_constant_map()
		ctx["base_hp"] = float(fc.get("BASE_HP", 60.0))
		ctx["base_stamina"] = float(fc.get("BASE_STAMINA", 60.0))

	var gl_gd: GDScript = load(GLIDER_PATH) as GDScript
	if gl_gd != null:
		ctx["glider_tier_defs"] = gl_gd.get_script_constant_map().get("TIER_DEFS", {})

	var inv_gd: GDScript = load(INVENTORY_PATH) as GDScript
	if inv_gd != null:
		ctx["base_max_weight"] = float(inv_gd.get_script_constant_map().get("BASE_MAX_WEIGHT", 300.0))

	var gb_gd: GDScript = load(GIANT_BASE_PATH) as GDScript
	if gb_gd != null:
		ctx["coop_hp_per_player"] = float(gb_gd.get_script_constant_map().get("COOP_HP_PER_PLAYER", 0.40))

	var melee_gd: GDScript = load(MELEE_PATH) as GDScript
	if melee_gd != null:
		var mc: Dictionary = melee_gd.get_script_constant_map()
		ctx["block_chip_mult"] = float(mc.get("BLOCK_CHIP_MULT", 0.22))
		var attacks: Dictionary = mc.get("ATTACKS", {})
		var mult_sum: float = 0.0
		var dur_sum: float = 0.0
		for ak: String in ["light_1", "light_2", "light_3"]:
			var atk: Dictionary = attacks.get(ak, {})
			mult_sum += float(atk.get("damage_mult", 1.0))
			dur_sum += float(atk.get("windup", 0.16)) + float(atk.get("active", 0.13)) + float(atk.get("recovery", 0.35))
		ctx["melee_combo_dps_factor"] = mult_sum / maxf(0.2, dur_sum)

	var bow_gd: GDScript = load(BOW_PATH) as GDScript
	if bow_gd != null:
		var bc: Dictionary = bow_gd.get_script_constant_map()
		ctx["bow_full_draw_s"] = float(bc.get("FULL_DRAW_S", 0.65))
		ctx["bow_perf_mult"] = float(bc.get("PERFECT_DAMAGE_MULT", 1.15))

	# Extract mob loot tables & stats from live factories (immediately freed -> 0 leaks)
	var mob_drops: Dictionary = {0: {}, 1: {}, 2: {}}
	var mob_stats: Dictionary = {0: [], 1: [], 2: []}
	_inspect_mob_module(MOBS_HOLLOWS_PATH, 0, ["create_cave_boar", "create_stone_back_brute", "create_hollow_warlord", "create_cliff_stalker"], mob_drops, mob_stats)
	_inspect_mob_module(MOBS_MYCELIAL_PATH, 1, ["create_sporeling", "create_rotcap_brute", "create_abyssal_moth", "create_splitjaw_serpent"], mob_drops, mob_stats)
	_inspect_mob_module(MOBS_GILDED_PATH, 2, ["create_crypt_scarab", "create_ushabti_colossus", "create_scarab_juggernaut", "create_gilded_falcon_titan"], mob_drops, mob_stats)
	ctx["mob_drops_by_biome"] = mob_drops
	ctx["mob_stats_by_biome"] = mob_stats

	# Extract boss stats & guaranteed loot directly from boss scripts (immediately freed)
	var boss_stats: Dictionary = {}
	var boss_drops: Dictionary = {}
	for bspec: Dictionary in BOSS_SPECS:
		var tier: int = int(bspec["tier"])
		var b_gd: GDScript = load(str(bspec["script_path"])) as GDScript
		if b_gd == null:
			continue
		var bc_map: Dictionary = b_gd.get_script_constant_map()
		var inst: Node = b_gd.new()
		var hp_val: float = float(inst.get("max_hp"))
		var poise_val: float = float(inst.get("max_poise"))
		var peak_dmg: float = float(inst.get("attack_damage"))
		if tier == 1:
			peak_dmg = maxf(peak_dmg, float(bc_map.get("SLAM_DAMAGE_P2", peak_dmg)))
		elif tier == 2:
			peak_dmg = maxf(peak_dmg, float(bc_map.get("TENDRIL_SLAM_DAMAGE_P2", peak_dmg)))
		elif tier == 3:
			peak_dmg = maxf(peak_dmg, float(inst.get("attack_damage")) * 1.32)
		var drop_dict: Dictionary = {}
		var lt: Variant = inst.get("loot_table")
		if lt is Array:
			for entry_v: Variant in (lt as Array):
				if entry_v is Dictionary:
					var did: String = str((entry_v as Dictionary).get("item_id", ""))
					if not did.is_empty():
						drop_dict[did] = true
		boss_stats[tier] = {"hp": hp_val, "poise": poise_val, "peak_damage": peak_dmg}
		boss_drops[tier] = drop_dict
		_safe_free(inst)
	ctx["boss_stats"] = boss_stats
	ctx["boss_drops"] = boss_drops
	return ctx


static func _inspect_mob_module(
	script_path: String,
	biome_id: int,
	factories: Array[String],
	drops_out: Dictionary,
	stats_out: Dictionary
) -> void:
	var gd: GDScript = load(script_path) as GDScript
	if gd == null:
		return
	var b_drops: Dictionary = drops_out[biome_id]
	var b_stats: Array = stats_out[biome_id]
	for fn: String in factories:
		if not gd.has_method(fn):
			continue
		var m_v: Variant = gd.call(fn, Vector3.ZERO)
		if m_v is Node:
			var m: Node = m_v as Node
			b_stats.append({
				"id": str(m.get("monster_id")),
				"hp": float(m.get("max_hp")),
				"poise": float(m.get("max_poise")),
				"damage": float(m.get("attack_damage")),
			})
			var lt: Variant = m.get("loot_table")
			if lt is Array:
				for entry_v: Variant in (lt as Array):
					if entry_v is Dictionary:
						var did: String = str((entry_v as Dictionary).get("item_id", ""))
						if not did.is_empty():
							b_drops[did] = true
			_safe_free(m)


static func format_report(res: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append("=== ABYSSAL VALE BALANCE VALIDATOR REPORT ===")
	lines.append("OVERALL: %s" % ("PASS" if bool(res.get("all_passed", false)) else "FAIL"))

	var closure: Dictionary = res.get("closure", {})
	lines.append("\n[1] Progression Closure: tech_deadlocks=%d, strict_live_blocked=%d, axe_tier=%d, pick_tier=%d" % [
		int(closure.get("deadlock_count", -1)),
		int(closure.get("strict_live_unreachable_count", -1)),
		int(closure.get("axe_tier_reached", 0)),
		int(closure.get("pick_tier_reached", 0)),
	])
	lines.append("    Boss unlock waves: %s" % str(closure.get("boss_unlock_waves", {})))
	var missing_raw: Array = closure.get("missing_world_sources", [])
	if not missing_raw.is_empty():
		lines.append("    Missing live world sources: %s" % ", ".join(missing_raw))
	for rid: String in closure.get("unreachable_recipes", []):
		lines.append("    DEADLOCK: %s -> %s" % [rid, str(closure.get("blocked_reasons", {}).get(rid, ""))])

	var playtime: Dictionary = res.get("playtime", {})
	lines.append("\n[2] Playtime Estimates (hours):")
	var bp: Dictionary = playtime.get("by_players", {})
	for pc: int in [1, 4, 8]:
		if not bp.has(pc):
			continue
		var pinfo: Dictionary = bp[pc]
		var tier_parts: Array[String] = []
		for tinfo: Dictionary in pinfo.get("tiers", []):
			tier_parts.append("T%d=%.2fh (g=%.0fm sm=%.0fm b=%.0fm ex=%.0fm p=%.0fm boss=%.1fm)" % [
				int(tinfo["tier"]), float(tinfo["total_hours"]),
				float(tinfo["gather_min"]), float(tinfo["smelt_min"]),
				float(tinfo["build_min"]), float(tinfo["explore_min"]),
				float(tinfo["prep_min"]), float(tinfo["boss_min"]),
			])
		lines.append("    %dp: TOTAL=%.2fh (target %.1f-%.1fh) | %s" % [
			pc, float(pinfo["total_hours"]), float(pinfo["target_min_h"]), float(pinfo["target_max_h"]),
			" | ".join(tier_parts),
		])

	var surv: Dictionary = res.get("survivability", {})
	lines.append("\n[3] Survivability (Food HP + Armor + Shield vs. Peak Biome/Boss Hit):")
	for tr: Dictionary in surv.get("tiers", []):
		lines.append("    T%d: geared %.0f HP / %.0f arm / %.0f blk vs %.1f dmg -> %.2f unblk / %.1f blk | under %.0f HP / %.0f arm -> %.2f unblk" % [
			int(tr["tier"]), float(tr["geared_hp"]), float(tr["geared_armor"]), float(tr["shield_block_armor"]),
			float(tr["threat_dmg"]), float(tr["geared_unblocked_hits"]), float(tr["geared_blocked_hits"]),
			float(tr["under_hp"]), float(tr["under_armor"]), float(tr["under_unblocked_hits"]),
		])

	var ttk: Dictionary = res.get("boss_ttk", {})
	lines.append("\n[4] Boss TTK & Weapon DPS:")
	for br: Dictionary in ttk.get("rows", []):
		var byp: Dictionary = br.get("by_players", {})
		var parts: Array[String] = []
		for pc: int in [1, 4, 8]:
			if byp.has(pc):
				var pi: Dictionary = byp[pc]
				parts.append("%dp=%.2fm (bow %.2fm)" % [pc, float(pi["melee_ttk_min"]), float(pi["bow_ttk_min"])])
		lines.append("    B%d %s (HP=%.0f): %s %.1f dps | %s+%s %.1f dps (%.2fx) | %s" % [
			int(br["tier"]), str(br["name"]), float(br["base_hp"]),
			str(br["melee_weapon"]), float(br["melee_paper_dps"]),
			str(br["bow_weapon"]), str(br["arrow_item"]), float(br["bow_paper_dps"]),
			float(br["bow_to_melee_ratio"]), " | ".join(parts),
		])

	var gl: Dictionary = res.get("gliders", {})
	lines.append("\n[5] Gliders:")
	for gr: Dictionary in gl.get("rows", []):
		lines.append("    %s: speed=%.1f sink=%.2f drain=%.2f lift=%.2f dur=%.0f" % [
			str(gr["id"]), float(gr["glide_speed"]), float(gr["sink_rate"]),
			float(gr["stamina_drain_per_s"]), float(gr["lift_mult"]), float(gr["max_durability"]),
		])

	var issues: Array = res.get("issues", [])
	if not issues.is_empty():
		lines.append("\nISSUES (%d):" % issues.size())
		for iss: String in issues:
			lines.append("  - " + iss)
	var warnings: Array = res.get("warnings", [])
	if not warnings.is_empty():
		lines.append("\nWARNINGS (%d):" % warnings.size())
		for w: String in warnings:
			lines.append("  - " + w)
	return "\n".join(lines)


static func _instantiate_script(path: String) -> Node:
	var gd: GDScript = load(path) as GDScript
	if gd == null:
		return null
	var obj: Variant = gd.new()
	if obj is Node:
		return obj as Node
	return null


static func _safe_free(obj: Object) -> void:
	if obj != null and is_instance_valid(obj):
		if obj is Node:
			(obj as Node).free()
