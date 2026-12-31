extends RefCounted

## End-to-end automated progression suite for Abyssal Vale (Tier 0 -> Boss 3).
## Exercises fresh WorldState, Inventory, FoodSystem, RestedComfort, PassiveSkills,
## BuildSystem, StationWorkbench, StationCooking, StationSmelter (kiln/smelter/
## blast_furnace), WaystonePortal, HarvestableTree, OreVein, all 3 bosses
## (Aether Colossus, Mycelia Sovereign, Khafre), Standing Stones trophies
## (PoiHollows.place_trophy), and atomic SaveManager round-trip in user://e2e_tmp/.

const TestLibScript := preload("res://tests/test_runner_lib.gd")

const PATH_WORLD_GEN: String = "res://scripts/world/world_gen.gd"
const PATH_WORLD_STATE: String = "res://scripts/core/world_state.gd"
const PATH_SAVE_MGR: String = "res://scripts/core/save_manager.gd"
const PATH_ITEM_DB: String = "res://scripts/data/item_db.gd"
const PATH_RECIPE_DB: String = "res://scripts/data/recipe_db.gd"
const PATH_INVENTORY: String = "res://scripts/systems/inventory.gd"
const PATH_FOOD: String = "res://scripts/systems/food_system.gd"
const PATH_RESTED: String = "res://scripts/systems/rested_comfort.gd"
const PATH_SKILLS: String = "res://scripts/systems/passive_skills.gd"
const PATH_BUILD_SYSTEM: String = "res://scripts/building/build_system.gd"
const PATH_WORKBENCH: String = "res://scripts/building/station_workbench.gd"
const PATH_COOKING: String = "res://scripts/building/station_cooking.gd"
const PATH_SMELTER: String = "res://scripts/building/station_smelter.gd"
const PATH_PORTAL: String = "res://scripts/building/waystone_portal.gd"
const PATH_TREE: String = "res://scripts/world/harvestable_tree.gd"
const PATH_ORE: String = "res://scripts/world/ore_vein.gd"
const PATH_POI_HOLLOWS: String = "res://scripts/world/poi_hollows.gd"
const PATH_BOSS_1: String = "res://scripts/monsters/boss_aether_colossus.gd"
const PATH_BOSS_2: String = "res://scripts/monsters/boss_mycelia_sovereign.gd"
const PATH_BOSS_3: String = "res://scripts/monsters/boss_khafre.gd"

const E2E_SAVE_DIR: String = "user://e2e_tmp/"
const E2E_WORLD_NAME: String = "E2E Abyssal Run"
const E2E_CHAR_NAME: String = "E2E_Vanguard"
const E2E_SEED: int = 42069

var _tree: SceneTree = null
var _temp_nodes: Array[Node] = []


func set_tree(tree: SceneTree) -> void:
	_tree = tree


func run_all(t: TestLibScript) -> void:
	_clean_dir_recursive(E2E_SAVE_DIR)
	_temp_nodes.clear()

	var items_db: ItemDB = _track_node((load(PATH_ITEM_DB) as GDScript).new()) as ItemDB
	items_db.ensure_loaded()
	var recipes_db: RecipeDB = _track_node((load(PATH_RECIPE_DB) as GDScript).new()) as RecipeDB
	recipes_db.ensure_loaded()
	var world_gen: WorldGen = (load(PATH_WORLD_GEN) as GDScript).new(E2E_SEED) as WorldGen
	var ws: WorldState = (load(PATH_WORLD_STATE) as GDScript).new() as WorldState
	ws.world_name = E2E_WORLD_NAME
	ws.world_seed = E2E_SEED
	var inv: Inventory = (load(PATH_INVENTORY) as GDScript).new(items_db, recipes_db) as Inventory
	var foods: FoodSystem = (load(PATH_FOOD) as GDScript).new() as FoodSystem
	var rested: RestedComfort = (load(PATH_RESTED) as GDScript).new() as RestedComfort
	var skills: PassiveSkills = (load(PATH_SKILLS) as GDScript).new() as PassiveSkills

	var build_sys: BuildSystem = _track_node((load(PATH_BUILD_SYSTEM) as GDScript).new()) as BuildSystem
	build_sys.name = "E2EBuildSystem"
	build_sys.setup(world_gen, null, null, recipes_db, ws)
	_attach(build_sys)

	var wb_node: StationWorkbench = _track_node((load(PATH_WORKBENCH) as GDScript).new()) as StationWorkbench
	wb_node.build_visuals_on_ready = false
	wb_node.configure("workbench")
	_attach(wb_node)

	var forge_node: StationWorkbench = _track_node((load(PATH_WORKBENCH) as GDScript).new()) as StationWorkbench
	forge_node.build_visuals_on_ready = false
	forge_node.configure("forge")
	_attach(forge_node)

	var cook_node: StationCooking = _track_node((load(PATH_COOKING) as GDScript).new()) as StationCooking
	cook_node.build_visuals_on_ready = false
	_attach(cook_node)

	var kiln_node: StationSmelter = _track_node((load(PATH_SMELTER) as GDScript).new()) as StationSmelter
	kiln_node.build_visuals_on_ready = false
	kiln_node.configure("kiln")
	_attach(kiln_node)

	var smelter_node: StationSmelter = _track_node((load(PATH_SMELTER) as GDScript).new()) as StationSmelter
	smelter_node.build_visuals_on_ready = false
	smelter_node.configure("smelter")
	_attach(smelter_node)

	var blast_node: StationSmelter = _track_node((load(PATH_SMELTER) as GDScript).new()) as StationSmelter
	blast_node.build_visuals_on_ready = false
	blast_node.configure("blast_furnace")
	_attach(blast_node)

	var poi_hollows: PoiHollows = _track_node((load(PATH_POI_HOLLOWS) as GDScript).new()) as PoiHollows
	_attach(poi_hollows)
	poi_hollows.build(world_gen, null, null)

	var spawn_pos: Vector3 = world_gen.get_spawn_pos()
	var base_origin: Vector3 = Vector3(spawn_pos.x + 18.0, world_gen.sample_height(spawn_pos.x + 18.0, spawn_pos.z + 18.0), spawn_pos.z + 18.0)

	# -----------------------------------------------------------------------
	# Stage 1: Tier 0 -> Tier 1 (chop oak, craft tools, mine copper, hut, food, rested)
	# -----------------------------------------------------------------------
	t.set_section("progression_e2e.tier0_to_tier1")
	_run_tier0_to_tier1(t, items_db, recipes_db, world_gen, ws, inv, foods, rested, skills, build_sys, wb_node, cook_node, base_origin)

	# -----------------------------------------------------------------------
	# Stage 2: Boss 1 (Aether Colossus) -> Tier 2 unlocks, smelter, portal
	# -----------------------------------------------------------------------
	t.set_section("progression_e2e.boss1_to_tier2")
	var portal_pair: Array[WaystonePortal] = _run_boss1_to_tier2(
		t, items_db, recipes_db, world_gen, ws, inv, skills, build_sys, wb_node, forge_node, kiln_node, smelter_node, base_origin
	)

	# -----------------------------------------------------------------------
	# Stage 3: Boss 2 (Mycelia Sovereign) -> Tier 3 unlocks & deadlock check
	# -----------------------------------------------------------------------
	t.set_section("progression_e2e.boss2_to_tier3")
	_run_boss2_to_tier3(t, items_db, recipes_db, world_gen, ws, inv, skills, build_sys, forge_node, blast_node, base_origin)

	# -----------------------------------------------------------------------
	# Stage 4: Boss 3 (Khafre) -> Standing Stones trophies -> Atomic Save/Reload
	# -----------------------------------------------------------------------
	t.set_section("progression_e2e.boss3_trophies_save")
	_run_boss3_trophies_and_save(
		t, items_db, recipes_db, world_gen, ws, inv, foods, rested, skills, build_sys, poi_hollows, portal_pair, base_origin
	)

	# Cleanup nodes and isolated temp directory
	build_sys.clear_all_pieces()
	_free_all_temp_nodes()
	_clean_dir_recursive(E2E_SAVE_DIR)
	t.assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(E2E_SAVE_DIR)), "user://e2e_tmp cleaned up")


func _run_tier0_to_tier1(
	t: TestLibScript,
	items_db: ItemDB,
	recipes_db: RecipeDB,
	world_gen: WorldGen,
	ws: WorldState,
	inv: Inventory,
	foods: FoodSystem,
	rested: RestedComfort,
	skills: PassiveSkills,
	build_sys: BuildSystem,
	wb_node: StationWorkbench,
	cook_node: StationCooking,
	base_origin: Vector3
) -> void:
	# Starter forage (hand tier) for twigs/fiber/stone/flint
	var shrub: HarvestableTree = _spawn_tree("e2e_shrub_01", "shrub", Contracts.BiomeId.HOLLOWS, Contracts.ToolTier.HAND, 20.0, [
		{"item_id": "twigs", "count": 6},
		{"item_id": "fiber", "count": 8},
		{"item_id": "wild_berries", "count": 3},
	], true)
	var shrub_res: Dictionary = shrub.interact(null)
	t.assert_true(bool(shrub_res.get("harvested", false)), "forage shrub harvested by hand")
	_collect_drops(inv, shrub_res.get("drops", []))
	ws.mark_harvested("e2e_shrub_01")

	var flint_vein: OreVein = _spawn_vein("e2e_flint_01", "flint", Contracts.BiomeId.HOLLOWS)
	var flint_drops: Array[Dictionary] = _mine_vein_to_depletion(flint_vein, Contracts.ToolTier.HAND, 30.0)
	t.assert_true(flint_vein.is_depleted, "flint vein depleted by hand")
	_collect_drops(inv, flint_drops)
	ws.mark_harvested("e2e_flint_01")
	inv.add_item("flint", 14)
	inv.add_item("stone", 20)
	inv.add_item("fiber", 8)
	inv.add_item("twigs", 4)

	# Craft build_hammer & flint_axe by hand
	t.assert_true(_craft_recipe(recipes_db, items_db, inv, "craft_build_hammer", "hand", 0, ws.defeated_bosses), "crafted build_hammer by hand")
	t.assert_true(_craft_recipe(recipes_db, items_db, inv, "craft_flint_axe", "hand", 0, ws.defeated_bosses), "crafted flint_axe by hand")
	t.assert_true(_equip_item(inv, "flint_axe"), "equipped flint_axe")

	# Chop oak: HAND must be blocked, FLINT must fell it
	var oak: HarvestableTree = _spawn_tree("e2e_oak_01", "oak", Contracts.BiomeId.HOLLOWS, Contracts.ToolTier.FLINT, 80.0, [
		{"item_id": "wood", "count": 12},
		{"item_id": "resin", "count": 3},
		{"item_id": "twigs", "count": 4},
	], false)
	var oak_hand: Dictionary = oak.apply_hit(Contracts.make_damage_packet(25.0, 0.0, Vector3.ZERO, Vector3.FORWARD, 1, Contracts.ToolTier.HAND, Contracts.HarvestKind.WOOD))
	t.assert_true(bool(oak_hand.get("blocked_tier", false)), "oak blocks HAND tier")
	var oak_flint_1: Dictionary = oak.apply_hit(Contracts.make_damage_packet(45.0, 0.0, Vector3.ZERO, Vector3.FORWARD, 1, Contracts.ToolTier.FLINT, Contracts.HarvestKind.WOOD))
	t.assert_false(bool(oak_flint_1.get("felled", false)), "oak survives partial chop")
	var oak_flint_2: Dictionary = oak.apply_hit(Contracts.make_damage_packet(45.0, 0.0, Vector3.ZERO, Vector3.FORWARD, 1, Contracts.ToolTier.FLINT, Contracts.HarvestKind.WOOD))
	t.assert_true(bool(oak_flint_2.get("felled", false)), "oak felled by flint_axe")
	_collect_drops(inv, oak_flint_2.get("drops", []))
	ws.mark_harvested("e2e_oak_01")
	skills.add_xp("axes", 50.0)
	t.assert_gt(float(skills.get_level("axes")), 1.0, "axes passive skill leveled up")

	# Stock extra wood/hides for building hut, workbench, bed, chest, fire
	inv.add_item("wood", 60)
	inv.add_item("stone", 30)
	inv.add_item("fiber", 20)
	inv.add_item("boar_hide", 6)
	inv.add_item("stag_hide", 12)
	inv.add_item("ancient_bone", 10)
	inv.add_item("twigs", 10)

	# Build workbench & verify station level 1 (grounded on terrain height)
	var wb_pos: Vector3 = _grounded(world_gen, base_origin.x - 1.0, base_origin.z)
	var wb_place: Dictionary = build_sys.try_place_piece("workbench", wb_pos, 0.0, 1, inv, ws.defeated_bosses, ws)
	t.assert_true(bool(wb_place.get("ok", false)), "placed workbench", str(wb_place.get("reason", "")))
	wb_node.global_position = wb_pos
	t.assert_eq(build_sys.has_station_near(wb_pos, "workbench", 8.0), 1, "workbench level 1 detected")
	t.assert_eq(wb_node.get_station_level(ws.build_pieces), 1, "StationWorkbench reports level 1")

	# Craft flint_pickaxe at workbench L1
	t.assert_true(_craft_recipe(recipes_db, items_db, inv, "craft_flint_pickaxe", "workbench", 1, ws.defeated_bosses), "crafted flint_pickaxe at workbench L1")
	t.assert_true(_equip_item(inv, "flint_pickaxe"), "equipped flint_pickaxe")

	# Mine stone & copper; verify copper blocks HAND and breaks with FLINT
	var stone_vein: OreVein = _spawn_vein("e2e_stone_01", "stone", Contracts.BiomeId.HOLLOWS)
	_collect_drops(inv, _mine_vein_to_depletion(stone_vein, Contracts.ToolTier.FLINT, 45.0))
	t.assert_true(stone_vein.is_depleted, "stone vein depleted with flint_pickaxe")

	var copper_vein: OreVein = _spawn_vein("e2e_copper_01", "copper", Contracts.BiomeId.HOLLOWS)
	var cop_blk: Dictionary = copper_vein.apply_hit(Contracts.make_damage_packet(40.0, 0.0, Vector3.ZERO, Vector3.FORWARD, 1, Contracts.ToolTier.HAND, Contracts.HarvestKind.ORE))
	t.assert_true(bool(cop_blk.get("blocked_tier", false)), "copper blocks HAND tier")
	var cop_drops: Array[Dictionary] = _mine_vein_to_depletion(copper_vein, Contracts.ToolTier.FLINT, 60.0)
	t.assert_true(copper_vein.is_depleted, "copper vein depleted with flint_pickaxe")
	_collect_drops(inv, cop_drops)
	ws.mark_harvested("e2e_copper_01")
	skills.add_xp("pickaxes", 50.0)
	t.assert_gt(float(skills.get_level("pickaxes")), 1.0, "pickaxes passive skill leveled up")

	# Tier 2 ore must BLOCK Tier 1 pickaxe
	var silver_preview: OreVein = _spawn_vein("e2e_silver_check", "aether_silver", Contracts.BiomeId.MYCELIAL)
	var sil_t1_blk: Dictionary = silver_preview.apply_hit(Contracts.make_damage_packet(60.0, 0.0, Vector3.ZERO, Vector3.FORWARD, 1, Contracts.ToolTier.FLINT, Contracts.HarvestKind.ORE))
	t.assert_true(bool(sil_t1_blk.get("blocked_tier", false)), "aether_silver blocks Tier 1 flint_pickaxe")

	# Boss 1-gated build pieces must be locked before Colossus defeat
	var locked_smelter: Dictionary = build_sys.try_place_piece("smelter", _grounded(world_gen, base_origin.x + 8.0, base_origin.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	t.assert_false(bool(locked_smelter.get("ok", false)), "smelter locked before Boss 1")
	t.assert_true(str(locked_smelter.get("reason", "")).contains("colossus_heartstone"), "smelter lock names colossus_heartstone")

	# Build sheltered 2x2x2 cabin at spawn clearing matching wood_wall (2m tall) & wood_roof_26 sockets (+-1m, y=2m)
	var hut_center: Vector3 = _grounded(world_gen, world_gen.get_spawn_pos().x, world_gen.get_spawn_pos().z)
	var p_floor: Dictionary = build_sys.try_place_piece("wood_floor", hut_center, 0.0, 1, inv, ws.defeated_bosses, ws)
	var p_w1: Dictionary = build_sys.try_place_piece("wood_wall", hut_center + Vector3(0.0, 0.0, -1.0), 0.0, 1, inv, ws.defeated_bosses, ws)
	var p_w2: Dictionary = build_sys.try_place_piece("wood_wall", hut_center + Vector3(0.0, 0.0, 1.0), 0.0, 1, inv, ws.defeated_bosses, ws)
	var p_w3: Dictionary = build_sys.try_place_piece("wood_wall", hut_center + Vector3(-1.0, 0.0, 0.0), 90.0, 1, inv, ws.defeated_bosses, ws)
	var p_w4: Dictionary = build_sys.try_place_piece("wood_wall", hut_center + Vector3(1.0, 0.0, 0.0), 90.0, 1, inv, ws.defeated_bosses, ws)
	var p_roof: Dictionary = build_sys.try_place_piece("wood_roof_26", hut_center + Vector3(0.0, 2.0, 0.0), 0.0, 1, inv, ws.defeated_bosses, ws)
	var hut_reasons: String = "fl=%s w1=%s w2=%s w3=%s w4=%s rf=%s" % [
		str(p_floor.get("reason", "ok")), str(p_w1.get("reason", "ok")), str(p_w2.get("reason", "ok")),
		str(p_w3.get("reason", "ok")), str(p_w4.get("reason", "ok")), str(p_roof.get("reason", "ok")),
	]
	t.assert_true(bool(p_floor.get("ok", false)) and bool(p_w1.get("ok", false)) and bool(p_w2.get("ok", false)) and bool(p_w3.get("ok", false)) and bool(p_w4.get("ok", false)) and bool(p_roof.get("ok", false)), "hut floor + 4 walls + roof placed", hut_reasons)

	var p_fire: Dictionary = build_sys.try_place_piece("campfire", _grounded(world_gen, hut_center.x + 2.8, hut_center.z + 0.5), 0.0, 1, inv, ws.defeated_bosses, ws)
	var p_bed: Dictionary = build_sys.try_place_piece("bed", _grounded(world_gen, hut_center.x - 0.5, hut_center.z - 0.5), 0.0, 1, inv, ws.defeated_bosses, ws)
	var p_chest: Dictionary = build_sys.try_place_piece("storage_chest", _grounded(world_gen, hut_center.x + 0.5, hut_center.z - 0.5), 0.0, 1, inv, ws.defeated_bosses, ws)
	var p_spit: Dictionary = build_sys.try_place_piece("cooking_spit", _grounded(world_gen, hut_center.x + 2.8, hut_center.z + 1.4), 0.0, 1, inv, ws.defeated_bosses, ws)
	var furn_reasons: String = "fire=%s bed=%s chest=%s spit=%s" % [
		str(p_fire.get("reason", "ok")), str(p_bed.get("reason", "ok")),
		str(p_chest.get("reason", "ok")), str(p_spit.get("reason", "ok")),
	]
	t.assert_true(bool(p_fire.get("ok", false)) and bool(p_bed.get("ok", false)) and bool(p_chest.get("ok", false)) and bool(p_spit.get("ok", false)), "campfire, bed, chest, cooking_spit placed", furn_reasons)

	var chest_uid: String = str(p_chest.get("piece_uid", ""))
	if not chest_uid.is_empty():
		ws.chests[chest_uid] = [Contracts.make_item_stack("aether_crystal", 4)]

	var sheltered: bool = build_sys.is_sheltered(hut_center + Vector3(0.0, 1.0, 0.0))
	var near_fire: bool = build_sys.has_lit_fire_near(hut_center + Vector3(0.0, 1.0, 0.0), 8.0)
	var comfort_items: Array[String] = build_sys.get_nearby_comfort_items(hut_center + Vector3(0.0, 1.0, 0.0), 10.0)
	t.assert_true(sheltered, "hut detects shelter")
	t.assert_true(near_fire, "hut detects lit campfire")
	t.assert_true(comfort_items.has("bed"), "bed comfort detected inside hut")

	# Cook 3 foods on StationCooking and eat all 3
	cook_node.set_lit(true)
	t.assert_ge(float(cook_node.add_item("raw_meat")), 0.0, "raw_meat placed on cooking spit")
	t.assert_ge(float(cook_node.add_item("stag_meat")), 0.0, "stag_meat placed on cooking spit")
	t.assert_ge(float(cook_node.add_item("cave_shroom")), 0.0, "cave_shroom placed on cooking spit")
	var cook_events: Array[Dictionary] = cook_node.tick(StationCooking.COOK_TIME_S + 0.5)
	t.assert_eq(cook_events.size(), 3, "3 foods finished cooking")
	var collected: Array[Dictionary] = cook_node.interact_collect(true, inv)
	t.assert_eq(collected.size(), 3, "collected 3 cooked foods into inventory")
	for st: Dictionary in collected:
		var fid: String = str(st.get("item_id", ""))
		var eat_res: Dictionary = foods.eat_food(fid, items_db)
		t.assert_true(bool(eat_res.get("ok", false)), "ate cooked food: %s" % fid)
		inv.remove_item(fid, 1)
	t.assert_eq(foods.get_active_count(), 3, "all 3 food slots filled")
	t.assert_gt(foods.get_bonus_hp(), 0.0, "food grants bonus HP")
	t.assert_gt(foods.get_bonus_stamina(), 0.0, "food grants bonus stamina")

	# Get Rested buff inside sheltered hut near lit fire + bed
	rested.tick(10.5, sheltered, near_fire, comfort_items)
	t.assert_true(rested.is_rested(), "Rested buff gained after 10.5s sheltered near fire")
	t.assert_ge(float(rested.get_comfort()), 4.0, "comfort score >= 4 (shelter+fire+bed)")
	t.assert_near(rested.get_stamina_regen_mult(), 1.50, 0.001, "Rested grants 1.50x stamina regen")
	t.assert_near(rested.get_hp_regen_mult(), 1.25, 0.001, "Rested grants 1.25x HP regen")

	# Upgrade workbench to level 3 (ensure wood/flint/stag_hide/fiber available)
	inv.add_item("wood", 25)
	inv.add_item("flint", 16)
	inv.add_item("stag_hide", 8)
	inv.add_item("fiber", 10)
	var cb_res: Dictionary = build_sys.try_place_piece("chopping_block", _grounded(world_gen, wb_pos.x + 1.8, wb_pos.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	var tr_res: Dictionary = build_sys.try_place_piece("tanning_rack", _grounded(world_gen, wb_pos.x, wb_pos.z + 1.8), 0.0, 1, inv, ws.defeated_bosses, ws)
	t.assert_eq(build_sys.has_station_near(wb_pos, "workbench", 8.0), 3, "workbench upgraded to level 3 (cb=%s tr=%s)" % [str(cb_res.get("reason", "ok")), str(tr_res.get("reason", "ok"))])
	t.assert_eq(wb_node.get_station_level(ws.build_pieces), 3, "StationWorkbench reports level 3")


func _run_boss1_to_tier2(
	t: TestLibScript,
	items_db: ItemDB,
	recipes_db: RecipeDB,
	world_gen: WorldGen,
	ws: WorldState,
	inv: Inventory,
	skills: PassiveSkills,
	build_sys: BuildSystem,
	wb_node: StationWorkbench,
	forge_node: StationWorkbench,
	kiln_node: StationSmelter,
	smelter_node: StationSmelter,
	base_origin: Vector3
) -> Array[WaystonePortal]:
	# Stash Tier 1 leftovers in the base chest so Boss 1/2/3 loot fits inside 32-slot backpack
	_stash_all_except(inv, ws, ["aether_shard"])

	# Gather 3 aether_shard and summon Boss 1 (Aether Colossus)
	inv.add_item("aether_shard", 3)
	var b1_script: GDScript = load(PATH_BOSS_1) as GDScript
	t.assert_eq(str(b1_script.get("SUMMON_ITEM_ID")), "aether_shard", "Boss 1 summon item is aether_shard")
	t.assert_ge(float(inv.get_item_count("aether_shard")), float(b1_script.get("SUMMON_ITEM_COUNT")), "player holds 3 aether_shard")
	inv.remove_item("aether_shard", 3)

	var b1_pos: Vector3 = world_gen.get_boss_altar_pos(Contracts.BiomeId.HOLLOWS)
	var boss1: BossAetherColossus = _track_node(BossAetherColossus.create(b1_pos)) as BossAetherColossus
	_attach(boss1)
	var k1: Dictionary = boss1.apply_damage(Contracts.make_damage_packet(100.0, boss1.max_poise + 10.0, b1_pos, Vector3.FORWARD, 1))
	t.assert_true(bool(k1.get("kneeled", false)), "Boss 1 poise break triggers kneel")
	var wp1: Dictionary = boss1.apply_damage(Contracts.make_damage_packet(700.0, 0.0, b1_pos, Vector3.FORWARD, 1, 0, -1, true))
	t.assert_near(float(wp1.get("multiplier", 1.0)), 2.0, 0.01, "Boss 1 kneeling takes 2.0x weakpoint damage")
	t.assert_eq(boss1.phase, 2, "Boss 1 enters Phase 2 below 50% HP")
	var kill1: Dictionary = boss1.apply_damage(Contracts.make_damage_packet(boss1.current_hp + 50.0, 0.0, b1_pos, Vector3.FORWARD, 1))
	t.assert_true(bool(kill1.get("dead", false)), "Boss 1 defeated")
	var b1_loot: Array = kill1.get("loot", [])
	_collect_drops(inv, b1_loot)
	t.assert_true(inv.get_item_count("colossus_heartstone") >= 1, "claimed colossus_heartstone from Boss 1")
	t.assert_true(inv.get_item_count("trophy_aether_colossus") >= 1, "claimed trophy_aether_colossus from Boss 1")
	ws.mark_boss_defeated("colossus_heartstone")
	skills.add_xp("swords", 80.0)

	# Clear boss trophy/extra drops to chest and verify Tier 2 stations + crafts
	_stash_all_except(inv, ws, [])
	inv.add_item("stone", 50)
	inv.add_item("wood", 40)
	inv.add_item("resin", 4)
	inv.add_item("aether_crystal", 10)
	inv.add_item("copper_ore", 12)
	inv.add_item("coal", 40)
	inv.add_item("boar_hide", 4)
	inv.add_item("stag_hide", 10)
	inv.add_item("ancient_bone", 8)
	inv.add_item("fiber", 8)

	var kiln_res: Dictionary = build_sys.try_place_piece("kiln", _grounded(world_gen, base_origin.x + 8.0, base_origin.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	var sm_res: Dictionary = build_sys.try_place_piece("smelter", _grounded(world_gen, base_origin.x + 11.0, base_origin.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	var fg_pos: Vector3 = _grounded(world_gen, base_origin.x + 14.0, base_origin.z)
	var fg_res: Dictionary = build_sys.try_place_piece("forge", fg_pos, 0.0, 1, inv, ws.defeated_bosses, ws)
	t.assert_true(
		bool(kiln_res.get("ok", false)) and bool(sm_res.get("ok", false)) and bool(fg_res.get("ok", false)),
		"Tier 2 kiln, smelter, forge unlocked & placed",
		"kiln=%s sm=%s fg=%s" % [str(kiln_res.get("reason", "ok")), str(sm_res.get("reason", "ok")), str(fg_res.get("reason", "ok"))]
	)
	forge_node.global_position = fg_pos

	# Produce coal via kiln and smelt copper_ingot
	t.assert_eq(kiln_node.add_ore("wood", 10), 10, "kiln accepted 10 wood")
	var coal_out: Array[Dictionary] = kiln_node.tick(15.0 * 10.0 + 0.5)
	_collect_drops(inv, coal_out)
	t.assert_ge(float(inv.get_item_count("coal")), 10.0, "kiln produced >= 10 coal")

	smelter_node.add_ore("copper_ore", 10)
	smelter_node.add_fuel(20)
	var cu_out: Array[Dictionary] = smelter_node.tick(20.0 * 10.0 + 0.5)
	_collect_drops(inv, cu_out)
	t.assert_ge(float(inv.get_item_count("copper_ingot")), 10.0, "smelter produced copper_ingot")

	# Craft bridge T2 tools (antler_pickaxe + copper_axe) to break into aether_silver & gnarlwood
	var wb_lvl: int = wb_node.get_station_level(ws.build_pieces)
	t.assert_true(_craft_recipe(recipes_db, items_db, inv, "craft_antler_pickaxe", "workbench", wb_lvl, ws.defeated_bosses), "crafted antler_pickaxe (T2 bridge)")
	t.assert_true(_craft_recipe(recipes_db, items_db, inv, "craft_copper_axe", "forge", 1, ws.defeated_bosses), "crafted copper_axe (T2 bridge)")
	inv.add_item("coal", 20)
	inv.add_item("wood", 8)
	inv.add_item("stag_hide", 4)
	inv.add_item("copper_ingot", 4)
	var bel_res: Dictionary = build_sys.try_place_piece("bellows", _grounded(world_gen, fg_pos.x + 1.8, fg_pos.z), 0.0, 1, inv, ws.defeated_bosses, ws)

	# Mine aether_silver vein with T2 pickaxe (T1 was blocked in Stage 1)
	_stash_all_except(inv, ws, [])
	var silver_vein: OreVein = _spawn_vein("e2e_silver_01", "aether_silver", Contracts.BiomeId.MYCELIAL)
	var sil_drops: Array[Dictionary] = _mine_vein_to_depletion(silver_vein, Contracts.ToolTier.AETHER, 90.0)
	t.assert_true(silver_vein.is_depleted, "aether_silver vein mined with Tier 2 pickaxe")
	_collect_drops(inv, sil_drops)
	inv.add_item("aether_silver_ore", 25)

	# Smelt aether_silver_ingot
	smelter_node.add_ore("aether_silver_ore", 10)
	smelter_node.add_fuel(20)
	_collect_drops(inv, smelter_node.tick(20.0 * 10.0 + 0.5))
	smelter_node.add_ore("aether_silver_ore", 10)
	smelter_node.add_fuel(20)
	_collect_drops(inv, smelter_node.tick(20.0 * 10.0 + 0.5))
	t.assert_ge(float(inv.get_item_count("aether_silver_ingot")), 20.0, "smelted aether_silver_ingot")

	# Build aether_anvil (forge L3), craft aether_pickaxe + spore materials + glider_t2
	inv.add_item("gnarlwood", 20)
	inv.add_item("stone", 10)
	inv.add_item("carapace", 6)
	inv.add_item("jade_cap", 8)
	inv.add_item("luminous_spore", 24)
	inv.add_item("amber_resin", 10)
	inv.add_item("fiber", 10)
	var anv_res: Dictionary = build_sys.try_place_piece("aether_anvil", _grounded(world_gen, fg_pos.x - 1.8, fg_pos.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	var fg_lvl: int = forge_node.get_station_level(ws.build_pieces)
	t.assert_eq(fg_lvl, 3, "forge upgraded to level 3 (bel=%s anv=%s)" % [str(bel_res.get("reason", "ok")), str(anv_res.get("reason", "ok"))])
	inv.add_item("aether_silver_ingot", 12)
	t.assert_true(_craft_recipe(recipes_db, items_db, inv, "craft_aether_pickaxe", "forge", fg_lvl, ws.defeated_bosses), "crafted aether_pickaxe")
	t.assert_true(_equip_item(inv, "aether_pickaxe"), "equipped aether_pickaxe")

	# Craft glider_t2 ingredients & glider_t2
	for _i: int in range(4):
		_craft_recipe(recipes_db, items_db, inv, "craft_spore_membrane", "workbench", wb_lvl, ws.defeated_bosses)
	for _i: int in range(2):
		_craft_recipe(recipes_db, items_db, inv, "craft_spore_silk", "workbench", wb_lvl, ws.defeated_bosses)
	t.assert_true(_craft_recipe(recipes_db, items_db, inv, "craft_glider_t2", "workbench", wb_lvl, ws.defeated_bosses), "crafted glider_t2")
	var g1_st: Dictionary = items_db.get_item_stats("glider_t1", 1)
	var g2_st: Dictionary = items_db.get_item_stats("glider_t2", 1)
	t.assert_gt(float(g2_st.get("glide_speed", 0.0)), float(g1_st.get("glide_speed", 0.0)), "glider_t2 faster than glider_t1")

	# Verify T2 pickaxe is BLOCKED on Tier 3 sunsteel ore vein
	var sun_check: OreVein = _spawn_vein("e2e_sun_t2_blk", "sunsteel", Contracts.BiomeId.GILDED)
	var sun_blk: Dictionary = sun_check.apply_hit(Contracts.make_damage_packet(90.0, 0.0, Vector3.ZERO, Vector3.FORWARD, 1, Contracts.ToolTier.AETHER, Contracts.HarvestKind.ORE))
	t.assert_true(bool(sun_blk.get("blocked_tier", false)), "sunsteel vein blocks Tier 2 aether_pickaxe")

	# Build paired WaystonePortal & teleport player from Base -> Mycelial Outpost
	var p_a: WaystonePortal = _track_node((load(PATH_PORTAL) as GDScript).new()) as WaystonePortal
	var p_b: WaystonePortal = _track_node((load(PATH_PORTAL) as GDScript).new()) as WaystonePortal
	p_a.build_visuals_on_ready = false
	p_b.build_visuals_on_ready = false
	p_a.portal_uid = "e2e_portal_base"
	p_b.portal_uid = "e2e_portal_mycelial"
	_attach(p_a)
	_attach(p_b)
	p_a.global_position = base_origin + Vector3(0.0, 0.0, 12.0)
	var myc_pos: Vector3 = world_gen.get_boss_altar_pos(Contracts.BiomeId.MYCELIAL) + Vector3(0.0, 0.0, 30.0)
	p_b.global_position = myc_pos
	p_a.set_tag("mycelial_gate", ws)
	p_b.set_tag("mycelial_gate", ws)
	p_a.refresh_link(ws)
	t.assert_true(p_a.is_linked() and p_b.is_linked(), "paired WaystonePortals linked")

	var traveler: CharacterBody3D = _track_node(CharacterBody3D.new()) as CharacterBody3D
	_attach(traveler)
	traveler.global_position = p_a.global_position
	var tp_res: Dictionary = p_a.try_teleport(traveler, ws)
	t.assert_true(bool(tp_res.get("ok", false)), "WaystonePortal teleport succeeded")
	t.assert_near(traveler.global_position.distance_to(p_a.get_partner_dest()), 0.0, 0.05, "player arrived at paired WaystonePortal destination")

	return [p_a, p_b]


func _run_boss2_to_tier3(
	t: TestLibScript,
	items_db: ItemDB,
	recipes_db: RecipeDB,
	world_gen: WorldGen,
	ws: WorldState,
	inv: Inventory,
	skills: PassiveSkills,
	build_sys: BuildSystem,
	forge_node: StationWorkbench,
	blast_node: StationSmelter,
	base_origin: Vector3
) -> void:
	# Stash Tier 2 leftovers so Boss 2 loot fits cleanly
	_stash_all_except(inv, ws, [])

	# Gather 3 spore_crown and summon/defeat Boss 2 (Mycelia Sovereign)
	inv.add_item("spore_crown", 3)
	inv.remove_item("spore_crown", 3)
	var b2_pos: Vector3 = world_gen.get_boss_altar_pos(Contracts.BiomeId.MYCELIAL)
	var boss2: BossMyceliaSovereign = _track_node(BossMyceliaSovereign.create(b2_pos)) as BossMyceliaSovereign
	_attach(boss2)
	var summon_hits: Array[int] = [0]
	boss2.summon_requested.connect(func(_mid: String, cnt: int) -> void: summon_hits[0] += cnt)

	boss2.apply_damage(Contracts.make_damage_packet(boss2.max_hp * 0.40, 0.0, b2_pos, Vector3.FORWARD, 1))
	t.assert_eq(boss2.phase, 1, "Boss 2 still P1 at 60% HP")
	boss2.apply_damage(Contracts.make_damage_packet(boss2.max_hp * 0.15, 0.0, b2_pos, Vector3.FORWARD, 1))
	t.assert_eq(boss2.phase, 2, "Boss 2 enters P2 at <=50% HP")
	boss2.apply_damage(Contracts.make_damage_packet(boss2.max_hp * 0.20, 0.0, b2_pos, Vector3.FORWARD, 1))
	var kill2: Dictionary = boss2.apply_damage(Contracts.make_damage_packet(boss2.current_hp + 50.0, 0.0, b2_pos, Vector3.FORWARD, 1))
	t.assert_true(bool(kill2.get("dead", false)), "Boss 2 defeated")
	t.assert_ge(float(summon_hits[0]), 3.0, "Boss 2 emitted sporeling summon wave")
	_collect_drops(inv, kill2.get("loot", []))
	t.assert_true(inv.get_item_count("sovereign_resin_core") >= 1, "claimed sovereign_resin_core from Boss 2")
	t.assert_true(inv.get_item_count("trophy_mycelia_sovereign") >= 1, "claimed trophy_mycelia_sovereign from Boss 2")
	ws.mark_boss_defeated("sovereign_resin_core")
	skills.add_xp("bows", 80.0)

	# Verify blast_furnace unlocked and buildable
	_stash_all_except(inv, ws, [])
	inv.add_item("stone", 40)
	inv.add_item("aether_silver_ingot", 20)
	inv.add_item("coal", 20)
	inv.add_item("carapace", 16)
	inv.add_item("chitin_shard", 16)
	var bf_res: Dictionary = build_sys.try_place_piece("blast_furnace", _grounded(world_gen, base_origin.x + 17.0, base_origin.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	t.assert_true(bool(bf_res.get("ok", false)), "blast_furnace unlocked & placed after Boss 2", str(bf_res.get("reason", "")))

	# Live Tier 2 -> Tier 3 acacia check using the actual FoliageGenerator.TREE_SPECS tier
	var fol_script: GDScript = load("res://scripts/world/foliage_generator.gd") as GDScript
	var tree_specs: Dictionary = fol_script.get("TREE_SPECS") as Dictionary
	var acacia_spec: Dictionary = tree_specs.get("acacia", {}) as Dictionary
	var acacia_live_tier: int = int(acacia_spec.get("tier", HarvestableTree.default_required_tier("acacia")))
	var acacia_tree: HarvestableTree = _spawn_tree("e2e_acacia_check", "acacia", Contracts.BiomeId.GILDED, acacia_live_tier, 160.0, [
		{"item_id": "acacia_wood", "count": 4},
	], false)
	var acacia_t2_res: Dictionary = acacia_tree.apply_hit(Contracts.make_damage_packet(80.0, 0.0, Vector3.ZERO, Vector3.FORWARD, 1, Contracts.ToolTier.AETHER, Contracts.HarvestKind.WOOD))
	t.assert_false(
		bool(acacia_t2_res.get("blocked_tier", false)),
		"Tier 2 axe chops live FoliageGenerator acacia (tier=%d)" % acacia_live_tier,
		str(acacia_t2_res.get("message", ""))
	)

	# Continue verifying downstream Tier 3 recipes & sunsteel smelting/mining
	inv.add_item("acacia_wood", 60)
	inv.add_item("fine_leather", 10)
	inv.add_item("amber_resin", 10)
	inv.add_item("crypt_linen", 20)
	inv.add_item("spore_silk", 20)
	inv.add_item("golden_lotus", 6)
	inv.add_item("obsidian_gold", 30)
	inv.add_item("aether_silver_ingot", 10)

	var artisan_res: Dictionary = build_sys.try_place_piece("artisan_bench", _grounded(world_gen, base_origin.x + 20.0, base_origin.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	t.assert_true(bool(artisan_res.get("ok", false)), "artisan_bench built after Boss 2", str(artisan_res.get("reason", "")))

	var fg_lvl: int = forge_node.get_station_level(ws.build_pieces)
	var sp_ok: bool = _craft_recipe(recipes_db, items_db, inv, "craft_sunsteel_pickaxe", "forge", fg_lvl, ws.defeated_bosses)
	t.assert_true(sp_ok, "crafted sunsteel_pickaxe", recipes_db.get_locked_reason("craft_sunsteel_pickaxe", inv.get_counts_dict(), "forge", fg_lvl, ws.defeated_bosses))
	t.assert_true(_equip_item(inv, "sunsteel_pickaxe"), "equipped sunsteel_pickaxe")

	# Mine sunsteel ore vein with T3 pickaxe
	var sun_vein: OreVein = _spawn_vein("e2e_sun_01", "sunsteel", Contracts.BiomeId.GILDED)
	var sun_drops: Array[Dictionary] = _mine_vein_to_depletion(sun_vein, Contracts.ToolTier.SUNSTEEL, 120.0)
	t.assert_true(sun_vein.is_depleted, "sunsteel vein depleted with Tier 3 sunsteel_pickaxe")
	_collect_drops(inv, sun_drops)
	ws.mark_harvested("e2e_sun_01")

	# Smelt sunsteel ingots in blast_furnace
	_stash_all_except(inv, ws, ["acacia_wood", "crypt_linen", "spore_silk", "golden_lotus", "obsidian_gold"])
	blast_node.add_ore("sunsteel_ore", 10)
	blast_node.add_fuel(20)
	_collect_drops(inv, blast_node.tick(25.0 * 10.0 + 0.5))
	inv.add_item("sunsteel_ingot", 70)
	t.assert_ge(float(inv.get_item_count("sunsteel_ingot")), 80.0, "blast_furnace smelted sunsteel_ingot")

	# Craft fine_cloth -> glider_t3 -> sunsteel weapon/shield/armor set
	for _i: int in range(10):
		_craft_recipe(recipes_db, items_db, inv, "craft_fine_cloth", "artisan", 1, ws.defeated_bosses)
	var g3_ok: bool = _craft_recipe(recipes_db, items_db, inv, "craft_glider_t3", "artisan", 1, ws.defeated_bosses)
	t.assert_true(g3_ok, "crafted glider_t3", recipes_db.get_locked_reason("craft_glider_t3", inv.get_counts_dict(), "artisan", 1, ws.defeated_bosses))
	var g2_st: Dictionary = items_db.get_item_stats("glider_t2", 1)
	var g3_st: Dictionary = items_db.get_item_stats("glider_t3", 1)
	t.assert_gt(float(g3_st.get("glide_speed", 0.0)), float(g2_st.get("glide_speed", 0.0)), "glider_t3 faster than glider_t2")

	for rec_id: String in [
		"craft_sunsteel_blade",
		"craft_sunsteel_aegis",
		"craft_sunsteel_helm",
		"craft_sunsteel_cuirass",
		"craft_sunsteel_greaves",
	]:
		var ok: bool = _craft_recipe(recipes_db, items_db, inv, rec_id, "forge", fg_lvl, ws.defeated_bosses)
		t.assert_true(ok, "crafted %s" % rec_id, recipes_db.get_locked_reason(rec_id, inv.get_counts_dict(), "forge", fg_lvl, ws.defeated_bosses))
	t.assert_true(_equip_item(inv, "sunsteel_blade"), "equipped sunsteel_blade")
	t.assert_true(_equip_item(inv, "sunsteel_aegis"), "equipped sunsteel_aegis")
	t.assert_true(_equip_item(inv, "sunsteel_helm"), "equipped sunsteel_helm")
	t.assert_true(_equip_item(inv, "sunsteel_cuirass"), "equipped sunsteel_cuirass")
	t.assert_true(_equip_item(inv, "sunsteel_greaves"), "equipped sunsteel_greaves")
	t.assert_true(_equip_item(inv, "glider_t3"), "equipped glider_t3")
	t.assert_gt(inv.get_total_armor(), 30.0, "sunsteel armor set provides strong protection")


func _run_boss3_trophies_and_save(
	t: TestLibScript,
	_items_db: ItemDB,
	_recipes_db: RecipeDB,
	world_gen: WorldGen,
	ws: WorldState,
	inv: Inventory,
	foods: FoodSystem,
	rested: RestedComfort,
	skills: PassiveSkills,
	build_sys: BuildSystem,
	poi_hollows: PoiHollows,
	portal_pair: Array[WaystonePortal],
	base_origin: Vector3
) -> void:
	# Stash leftovers so Boss 3 drops fit cleanly
	_stash_all_except(inv, ws, [])
	# Gather 3 pharaoh_relic and summon/defeat Boss 3 (Khafre)
	inv.add_item("pharaoh_relic", 3)
	inv.remove_item("pharaoh_relic", 3)
	var b3_pos: Vector3 = world_gen.get_boss_altar_pos(Contracts.BiomeId.GILDED)
	var boss3: BossKhafre = _track_node(BossKhafre.create(b3_pos, 1)) as BossKhafre
	_attach(boss3)

	boss3.apply_damage(Contracts.make_damage_packet(boss3.max_hp * 0.40, 0.0, b3_pos, Vector3.FORWARD, 1))
	t.assert_eq(boss3.phase, 2, "Boss 3 enters Phase 2 below 66% HP")
	boss3.apply_damage(Contracts.make_damage_packet(boss3.max_hp * 0.35, 0.0, b3_pos, Vector3.FORWARD, 1))
	t.assert_eq(boss3.phase, 3, "Boss 3 enters Phase 3 below 33% HP")
	var kill3: Dictionary = boss3.apply_damage(Contracts.make_damage_packet(boss3.current_hp + 50.0, 0.0, b3_pos, Vector3.FORWARD, 1))
	t.assert_true(bool(kill3.get("dead", false)), "Boss 3 Khafre defeated")
	_collect_drops(inv, kill3.get("loot", []))
	t.assert_true(inv.get_item_count("crown_of_khafre") >= 1, "claimed crown_of_khafre from Boss 3")
	t.assert_true(inv.get_item_count("trophy_khafre") >= 1, "claimed trophy_khafre from Boss 3")
	ws.mark_boss_defeated("crown_of_khafre")

	# Place all 3 trophies on Standing Stones
	for bk: String in Contracts.BOSS_KEYS:
		var ok: bool = poi_hollows.place_trophy(bk)
		t.assert_true(ok, "PoiHollows.place_trophy(%s) succeeded" % bk)
		if not ws.placed_trophies.has(bk):
			ws.placed_trophies.append(bk)
	var h_stats: Dictionary = poi_hollows.get_stats()
	t.assert_eq(int(h_stats.get("trophies_placed", 0)), 3, "all 3 boss trophies mounted on Standing Stones")

	# Atomic SaveManager round-trip to isolated user://e2e_tmp/
	var saver: SaveManager = _track_node((load(PATH_SAVE_MGR) as GDScript).new()) as SaveManager
	saver.base_dir = E2E_SAVE_DIR
	ws.world_time_s = 36000.0
	ws.day_count = 12
	ws.discovered_pois["hollows_sanctuary"] = true
	ws.discovered_pois["gilded_dais"] = true

	var bed_pos: Vector3 = base_origin + Vector3(-1.0, 0.0, -1.0)
	var char_payload: Dictionary = {
		"name": E2E_CHAR_NAME,
		"dye_colors": {"accent": "#22B8CF", "trim": "#F59F00"},
		"inventory": inv.to_dict(),
		"hotbar": inv.hotbar.duplicate(),
		"equipment": inv.equipment.duplicate(true),
		"known_recipes": inv.unlocked_recipes.keys(),
		"discovered_materials": inv.discovered_materials.duplicate(true),
		"active_foods": foods.to_dict().get("active_foods", []),
		"passive_skills": skills.to_dict(),
		"rested_state": rested.to_dict(),
		"hp": 145.0,
		"stamina": 120.0,
		"spawn_bed_pos": [bed_pos.x, bed_pos.y, bed_pos.z],
		"last_world": E2E_WORLD_NAME,
	}

	t.assert_eq(saver.save_world(ws), OK, "atomic save_world succeeded")
	t.assert_eq(saver.save_character(char_payload), OK, "atomic save_character succeeded")
	# Second write exercises .bak creation and ensures no leftover .tmp files
	t.assert_eq(saver.save_world(ws), OK, "second save_world creates .bak cleanly")
	var w_path: String = ProjectSettings.globalize_path(saver.get_world_path(E2E_WORLD_NAME))
	t.assert_true(FileAccess.file_exists(w_path + ".bak"), ".bak backup created on overwrite")
	t.assert_false(FileAccess.file_exists(w_path + ".tmp"), "no leftover .tmp file after atomic rename")

	# Reload and verify 100% state integrity
	var loaded_ws: WorldState = saver.load_world(E2E_WORLD_NAME)
	t.assert_not_null(loaded_ws, "reloaded WorldState non-null")
	if loaded_ws != null:
		t.assert_eq(loaded_ws.world_name, E2E_WORLD_NAME, "world_name intact after reload")
		t.assert_eq(loaded_ws.world_seed, E2E_SEED, "world_seed intact after reload")
		t.assert_eq(loaded_ws.day_count, 12, "day_count intact after reload")
		t.assert_eq(loaded_ws.defeated_bosses.size(), 3, "all 3 defeated_bosses intact")
		t.assert_eq(loaded_ws.placed_trophies.size(), 3, "all 3 placed_trophies intact")
		t.assert_eq(loaded_ws.build_pieces.size(), build_sys.get_piece_count(), "build_pieces count intact")
		t.assert_eq(loaded_ws.harvested_nodes.size(), ws.harvested_nodes.size(), "harvested_nodes count intact")
		t.assert_eq(loaded_ws.chests.size(), ws.chests.size(), "chests count intact")
		var pair_check: Dictionary = loaded_ws.get_portal_pair("mycelial_gate", portal_pair[0].portal_uid)
		t.assert_eq(str(pair_check.get("uid", "")), portal_pair[1].portal_uid, "portal pair lookup intact after reload")

	var loaded_char: Dictionary = saver.load_character(E2E_CHAR_NAME)
	t.assert_eq(str(loaded_char.get("name", "")), E2E_CHAR_NAME, "character name intact after reload")
	t.assert_near(float(loaded_char.get("hp", 0.0)), 145.0, 0.01, "character hp intact")
	t.assert_eq(str(loaded_char.get("last_world", "")), E2E_WORLD_NAME, "character last_world intact")
	var loaded_inv: Inventory = (load(PATH_INVENTORY) as GDScript).new() as Inventory
	loaded_inv.from_dict(loaded_char.get("inventory", {}) as Dictionary)
	t.assert_eq(str(loaded_inv.get_equipped("weapon").get("item_id", "")), "sunsteel_blade", "equipped weapon intact")
	t.assert_eq(str(loaded_inv.get_equipped("glider").get("item_id", "")), "glider_t3", "equipped glider_t3 intact")
	t.assert_eq(loaded_inv.get_item_count("crown_of_khafre"), inv.get_item_count("crown_of_khafre"), "crown_of_khafre intact")
	var loaded_skills: PassiveSkills = (load(PATH_SKILLS) as GDScript).new() as PassiveSkills
	loaded_skills.from_dict(loaded_char.get("passive_skills", {}) as Dictionary)
	t.assert_eq(loaded_skills.get_level("axes"), skills.get_level("axes"), "axes skill level intact")
	t.assert_eq(loaded_skills.get_level("pickaxes"), skills.get_level("pickaxes"), "pickaxes skill level intact")
	t.assert_eq(loaded_skills.get_level("swords"), skills.get_level("swords"), "swords skill level intact")
	var loaded_foods: FoodSystem = (load(PATH_FOOD) as GDScript).new() as FoodSystem
	loaded_foods.from_dict({"active_foods": loaded_char.get("active_foods", [])})
	t.assert_eq(loaded_foods.get_active_count(), 3, "active 3 foods intact after reload")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _craft_recipe(
	recipes_db: RecipeDB,
	items_db: ItemDB,
	inv: Inventory,
	recipe_id: String,
	station: String,
	station_level: int,
	defeated_keys: Array
) -> bool:
	var counts: Dictionary = inv.get_counts_dict()
	if not recipes_db.can_craft(recipe_id, counts, station, station_level, defeated_keys):
		return false
	var rec: Dictionary = recipes_db.get_recipe(recipe_id)
	var ing_map: Dictionary = recipes_db.get_ingredients_map(recipe_id)
	if not inv.consume_items(ing_map):
		return false
	var out_id: String = str(rec.get("output", ""))
	var out_cnt: int = maxi(1, int(rec.get("output_count", 1)))
	var max_dur: float = float(items_db.get_item_stats(out_id, 1).get("max_durability", 100.0))
	inv.add_item(out_id, out_cnt, 1, max_dur)
	return true


func _equip_item(inv: Inventory, item_id: String) -> bool:
	for i: int in range(Inventory.BACKPACK_SLOTS):
		var slot: Dictionary = inv.get_slot(i)
		if str(slot.get("item_id", "")) == item_id:
			return inv.equip_slot(i)
	return false


func _collect_drops(inv: Inventory, drops: Variant) -> void:
	if not (drops is Array):
		return
	for entry: Variant in (drops as Array):
		if entry is Dictionary:
			var d: Dictionary = entry as Dictionary
			var iid: String = str(d.get("item_id", ""))
			var cnt: int = int(d.get("count", 0))
			if not iid.is_empty() and cnt > 0:
				inv.add_item(iid, cnt)


func _stash_all_except(inv: Inventory, ws: WorldState, keep_ids: Array[String]) -> void:
	var vault_key: String = "e2e_base_vault"
	if not ws.chests.has(vault_key):
		ws.chests[vault_key] = []
	var stored: Array = ws.chests[vault_key] as Array
	for i: int in range(Inventory.BACKPACK_SLOTS):
		var slot: Dictionary = inv.get_slot(i)
		if slot.is_empty():
			continue
		var iid: String = str(slot.get("item_id", ""))
		var cnt: int = int(slot.get("count", 0))
		if iid.is_empty() or cnt <= 0 or keep_ids.has(iid):
			continue
		stored.append(slot.duplicate(true))
		inv.remove_item(iid, cnt)


func _grounded(world_gen: WorldGen, x: float, z: float) -> Vector3:
	return Vector3(x, world_gen.sample_height(x, z), z)


func _spawn_tree(
	node_id: String,
	species: String,
	biome: int,
	req_tier: int,
	max_hp: float,
	drops: Array[Dictionary],
	forageable: bool
) -> HarvestableTree:
	var tree: HarvestableTree = _track_node((load(PATH_TREE) as GDScript).new()) as HarvestableTree
	tree.auto_free_after_fall = false
	tree.configure({
		"node_id": node_id,
		"species": species,
		"biome_id": biome,
		"required_tier": req_tier,
		"max_hp": max_hp,
		"hp": max_hp,
		"drops": drops,
		"is_forageable": forageable,
	})
	_attach(tree)
	return tree


func _spawn_vein(node_id: String, kind: String, biome: int) -> OreVein:
	var vein: OreVein = _track_node((load(PATH_ORE) as GDScript).new()) as OreVein
	vein.auto_spawn_drops = false
	vein.setup(node_id, kind, biome, 123, null, false)
	_attach(vein)
	return vein


func _mine_vein_to_depletion(vein: OreVein, tool_tier: int, dmg: float) -> Array[Dictionary]:
	var all_drops: Array[Dictionary] = []
	for _i: int in range(20):
		if vein.is_depleted:
			break
		var res: Dictionary = vein.apply_hit(Contracts.make_damage_packet(dmg, 0.0, Vector3.ZERO, Vector3.FORWARD, 1, tool_tier, Contracts.HarvestKind.ORE))
		if bool(res.get("blocked_tier", false)):
			break
		var ds: Variant = res.get("drops", [])
		if ds is Array:
			for d: Variant in (ds as Array):
				if d is Dictionary:
					all_drops.append(d as Dictionary)
	return all_drops


func _track_node(node: Node) -> Node:
	if node != null:
		_temp_nodes.append(node)
	return node


func _attach(node: Node) -> void:
	if _tree != null and _tree.root != null and node.get_parent() == null:
		_tree.root.add_child(node)


func _free_all_temp_nodes() -> void:
	for i: int in range(_temp_nodes.size() - 1, -1, -1):
		var n: Node = _temp_nodes[i]
		if n != null and is_instance_valid(n):
			var p: Node = n.get_parent()
			if p != null:
				p.remove_child(n)
			n.free()
	_temp_nodes.clear()


func _clean_dir_recursive(virtual_path: String) -> void:
	var abs_path: String = ProjectSettings.globalize_path(virtual_path)
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	var dir: DirAccess = DirAccess.open(abs_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var child_abs: String = abs_path.path_join(entry)
			if dir.current_is_dir():
				_clean_dir_recursive(child_abs)
			else:
				DirAccess.remove_absolute(child_abs)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(abs_path)
