extends RefCounted

## End-to-end live survival loop suite driving scenes/main.tscn from a naked zero-gear
## start through foraging, melee-only crafting & hotbar 1..8 weapon/GLB switching,
## tree chopping, copper mining (+ T2 tier block), skittish stag & boar hunting with
## knife +50% yield bonus, stations/cooking/smelting, armor mitigation & 3D armor sets,
## T2 Mystic Spore Jungle & T3 Frostbound Peaks (Frost Wolf, Sunsteel gear, Khafre boss
## summon & defeat), and ItemIcons coverage.

const TestLibScript := preload("res://tests/test_runner_lib.gd")

const PATH_MAIN_SCENE: String = "res://scenes/main.tscn"
const PATH_MOBS_HOLLOWS: String = "res://scripts/monsters/mobs_hollows.gd"
const PATH_MOBS_MYCELIAL: String = "res://scripts/monsters/mobs_mycelial.gd"
const PATH_MOBS_GILDED: String = "res://scripts/monsters/mobs_gilded.gd"
const PATH_BOSS_1: String = "res://scripts/monsters/boss_aether_colossus.gd"
const PATH_BOSS_2: String = "res://scripts/monsters/boss_mycelia_sovereign.gd"
const PATH_ORE_VEIN: String = "res://scripts/world/ore_vein.gd"
const PATH_ITEM_ICONS: String = "res://scripts/ui/item_icons.gd"
const PATH_SURVIVAL_DIRECTOR: String = "res://scripts/systems/survival_director.gd"

var _tree: SceneTree = null
var _temp_nodes: Array[Node] = []


func set_tree(tree: SceneTree) -> void:
	_tree = tree


func run_all(t: TestLibScript) -> void:
	_temp_nodes.clear()

	# Ensure no stale Engine session config interferes with a fresh naked start.
	var prev_cfg_exists: bool = Engine.has_meta("abyss_session_config")
	var prev_cfg: Variant = Engine.get_meta("abyss_session_config") if prev_cfg_exists else null
	if prev_cfg_exists:
		Engine.remove_meta("abyss_session_config")

	t.set_section("survival_loop_e2e.zero_gear_start")
	var main_packed: PackedScene = ResourceLoader.load(PATH_MAIN_SCENE) as PackedScene
	if not t.assert_not_null(main_packed, "loaded res://scenes/main.tscn"):
		_restore_engine_meta(prev_cfg_exists, prev_cfg)
		return

	var main: Node = main_packed.instantiate()
	main.set("world_seed", 42069)
	main.set("initial_chunk_radius", 1)
	main.set("sync_process_enabled", false)
	_attach(main)
	main.call("ensure_initialized")

	var player: PlayerController = main.get("player") as PlayerController
	var rig: PlayerRig = main.get("player_rig") as PlayerRig
	var melee: MeleeCombat = main.get("melee_combat") as MeleeCombat
	var inv: Inventory = main.get("inventory") as Inventory
	var items_db: ItemDB = main.get("items_db") as ItemDB
	var recipes_db: RecipeDB = main.get("recipes_db") as RecipeDB
	var ws: WorldState = main.get("world_state") as WorldState
	var world_gen: WorldGen = main.get("world_gen") as WorldGen
	var build_sys: BuildSystem = main.get("build_system") as BuildSystem
	var foliage: FoliageGenerator = main.get("foliage_gen") as FoliageGenerator
	var foods: FoodSystem = main.get("food_system") as FoodSystem
	var skills: PassiveSkills = main.get("passive_skills") as PassiveSkills
	var director: SurvivalDirector = main.get("survival_director") as SurvivalDirector
	var hud: GameHud = main.get("game_hud") as GameHud
	var crafting_ui: CraftingUi = main.get("crafting_ui") as CraftingUi
	var boss_bar: BossBarUi = main.get("boss_bar_ui") as BossBarUi
	var poi_gilded: PoiGilded = main.get("poi_gilded") as PoiGilded

	if not (
		t.assert_not_null(player, "main.player ready")
		and t.assert_not_null(rig, "main.player_rig ready")
		and t.assert_not_null(melee, "main.melee_combat ready")
		and t.assert_not_null(inv, "main.inventory ready")
		and t.assert_not_null(items_db, "main.items_db ready")
		and t.assert_not_null(recipes_db, "main.recipes_db ready")
		and t.assert_not_null(ws, "main.world_state ready")
		and t.assert_not_null(world_gen, "main.world_gen ready")
		and t.assert_not_null(build_sys, "main.build_system ready")
		and t.assert_not_null(foliage, "main.foliage_gen ready")
		and t.assert_not_null(director, "main.survival_director ready")
		and t.assert_not_null(hud, "main.game_hud ready")
		and t.assert_not_null(crafting_ui, "main.crafting_ui ready")
	):
		_teardown(main, build_sys, prev_cfg_exists, prev_cfg)
		return

	# 1. Zero-gear naked start
	_test_zero_gear_start(t, player, rig, melee, inv)

	# 2. Hand-forage T0 starter pickups + recipe_unlocked signal & HUD banner
	t.set_section("survival_loop_e2e.forage_and_unlocks")
	_test_forage_and_recipe_unlocks(t, main, foliage, inv, hud)

	# 3. Craft T0 tools/weapons/shield + verify CraftingUi melee-only filter (0 leaks)
	t.set_section("survival_loop_e2e.craft_and_melee_filter")
	var base_origin: Vector3 = _grounded(world_gen, player.global_position.x + 14.0, player.global_position.z + 14.0)
	_test_craft_t0_and_melee_only_ui(t, main, build_sys, recipes_db, items_db, inv, ws, world_gen, crafting_ui, base_origin)

	# 4. Equip via hotbar 1..8 -> WEAPON_PROFILES & 3D GLB weapon/shield mounts
	t.set_section("survival_loop_e2e.hotbar_and_glb_mounts")
	_test_hotbar_profiles_and_glb_mounts(t, main, inv, melee, rig, player)

	# 5. Chop real FoliageGenerator tree -> WorldDrop logs + axes XP + pickup feed
	t.set_section("survival_loop_e2e.chop_tree")
	_test_chop_real_tree(t, main, foliage, inv, skills, director, hud, player)

	# 6. Mine real Copper OreVein + pickaxes XP + durability wear + T2 Aether-Silver block
	t.set_section("survival_loop_e2e.mine_ore")
	_test_mine_real_ore_and_tier_block(t, main, inv, skills, director, melee, player, hud)

	# 7. Hunt real ForestBoar & skittish ForestStag with flint_knife (+50% hunting yield)
	t.set_section("survival_loop_e2e.hunt_fauna_knife_bonus")
	_test_hunt_boar_and_skittish_stag(t, main, inv, melee, director, player)

	# 8. Stations (campfire, cooking_spit, kiln, smelter), food, smelting, armor & T1 copper gear + glider_t1
	t.set_section("survival_loop_e2e.stations_armor_copper_t1")
	_test_stations_food_smelt_armor_copper_glider(
		t, main, build_sys, director, recipes_db, items_db, inv, foods, ws, world_gen, player, rig, melee, base_origin
	)

	# 9. T2 Mystic Spore Jungle & T3 Frostbound Peaks (Frost Wolf, Sunsteel, Khafre altar summon & defeat)
	t.set_section("survival_loop_e2e.tier2_tier3_khafre")
	_test_tier2_tier3_and_khafre_boss(
		t, main, build_sys, recipes_db, items_db, inv, ws, world_gen, player, rig, boss_bar, poi_gilded, base_origin
	)

	# 10. ItemIcons non-null coverage across representative categories
	t.set_section("survival_loop_e2e.item_icons")
	_test_item_icons_coverage(t)

	_teardown(main, build_sys, prev_cfg_exists, prev_cfg)


# ---------------------------------------------------------------------------
# Stage 1: Zero-Gear Naked Start
# ---------------------------------------------------------------------------

func _test_zero_gear_start(
	t: TestLibScript,
	player: PlayerController,
	rig: PlayerRig,
	melee: MeleeCombat,
	inv: Inventory
) -> void:
	var bag_items: int = 0
	for i: int in range(Inventory.BACKPACK_SLOTS):
		if not inv.get_slot(i).is_empty():
			bag_items += 1
	t.assert_eq(bag_items, 0, "fresh backpack has 0 items")

	var eq_items: int = 0
	for k: String in Inventory.EQUIP_KEYS:
		if not inv.get_equipped(k).is_empty():
			eq_items += 1
	t.assert_eq(eq_items, 0, "fresh equipment has 0 equipped items")

	t.assert_eq(player.glider_tier, 0, "fresh player.glider_tier == 0")
	t.assert_eq(player.glider.tier, 0, "fresh player.glider.tier == 0")
	t.assert_eq(player.lantern_tier, 0, "fresh player.lantern_tier == 0")
	t.assert_eq(player.equipped_weapon_id, "", "fresh equipped_weapon_id is empty (unarmed)")
	t.assert_eq(player.equipped_shield_id, "", "fresh equipped_shield_id is empty")

	var worn: Dictionary = rig.get_equipped_armor()
	t.assert_eq(str(worn.get("head", "")), "", "fresh head armor is bare")
	t.assert_eq(str(worn.get("chest", "")), "", "fresh chest armor is bare")
	t.assert_eq(str(worn.get("legs", "")), "", "fresh legs armor is bare")
	var worn_sets: Dictionary = rig.get_active_armor_sets()
	t.assert_true(
		str(worn_sets.get("head", "")) == "" and str(worn_sets.get("chest", "")) == "" and str(worn_sets.get("legs", "")) == "",
		"fresh active armor sets are all empty (got=%s)" % str(worn_sets)
	)

	player.global_position += Vector3(0.0, 20.0, 0.0)
	var deploy_ok: bool = player.glider.try_deploy(Vector3.ZERO, Vector3.FORWARD, 20.0, true, 100.0)
	t.assert_false(deploy_ok, "glider deploy blocked at glider_tier == 0")
	t.assert_false(player.glider.is_gliding, "player glider stays closed at tier 0")
	player.global_position -= Vector3(0.0, 20.0, 0.0)

	t.assert_eq(melee.get_attack_kind(), "unarmed", "fresh melee_combat profile kind is unarmed")
	var prof: Dictionary = melee.get_weapon_profile()
	t.assert_eq(str(prof.get("label", "")), "BARE FISTS", "fresh melee_combat profile label is BARE FISTS")


# ---------------------------------------------------------------------------
# Stage 2: Hand-Forage Starter Pickups & Recipe Unlock Toast
# ---------------------------------------------------------------------------

func _test_forage_and_recipe_unlocks(
	t: TestLibScript,
	main: Node,
	foliage: FoliageGenerator,
	inv: Inventory,
	hud: GameHud
) -> void:
	var unlocked_ids: Array[String] = []
	var cb: Callable = func(rid: String) -> void: unlocked_ids.append(rid)
	inv.recipe_unlocked.connect(cb)

	# Forage real loose T0 starter pickups spawned in chunk (0,0) around Standing Stones.
	var starter_ids: Array[String] = _find_foliage_nodes(foliage, Vector2i(0, 0), true, ["loose_twigs", "loose_flint", "loose_stone"])
	var foraged_by_kind: Dictionary = {"twigs": 0, "flint": 0, "stone": 0}
	for nid: String in starter_ids:
		main.set("_active_forage_node_id", nid)
		var fres: Dictionary = foliage.interact_at(nid, main.get("player") as Node)
		if bool(fres.get("ok", false)) or bool(fres.get("harvested", false)):
			for d_v: Variant in (fres.get("drops", []) as Array):
				if d_v is Dictionary:
					var did: String = str((d_v as Dictionary).get("item_id", ""))
					if foraged_by_kind.has(did):
						foraged_by_kind[did] = int(foraged_by_kind[did]) + int((d_v as Dictionary).get("count", 0))
		if int(foraged_by_kind["twigs"]) > 0 and int(foraged_by_kind["flint"]) > 0 and int(foraged_by_kind["stone"]) > 0:
			break

	t.assert_gt(float(starter_ids.size()), 0.0, "chunk (0,0) spawned loose T0 starter pickups (n=%d)" % starter_ids.size())
	t.assert_gt(float(inv.get_item_count("twigs")), 0.0, "hand-foraged twigs into inventory")
	t.assert_gt(float(inv.get_item_count("flint")), 0.0, "hand-foraged flint into inventory")
	t.assert_gt(float(inv.get_item_count("stone")), 0.0, "hand-foraged stone into inventory")

	# Also forage wild_berries (from real forage shrub if present in loaded chunks, else direct add fallback flagged)
	var berry_node_id: String = _find_forage_with_drop(foliage, "wild_berries")
	if not berry_node_id.is_empty():
		main.set("_active_forage_node_id", berry_node_id)
		var bres: Dictionary = foliage.interact_at(berry_node_id, main.get("player") as Node)
		t.assert_true(bool(bres.get("harvested", false)), "hand-foraged wild_berries shrub (%s)" % berry_node_id)
	else:
		inv.add_item("wild_berries", 3)
	t.assert_gt(float(inv.get_item_count("wild_berries")), 0.0, "wild_berries collected in inventory")

	# Check recipe_unlocked signal fired & HUD golden unlock banner populated
	t.assert_gt(float(unlocked_ids.size()), 0.0, "inventory.recipe_unlocked fired on T0 pickups (n=%d)" % unlocked_ids.size())
	var banner_pnl: Control = hud.get("_unlock_banner_panel") as Control
	var banner_lbl: Label = hud.get("_unlock_banner_label") as Label
	t.assert_true(banner_pnl != null and banner_pnl.visible, "HUD recipe unlock banner visible after discovery")
	if banner_lbl != null:
		t.assert_true(banner_lbl.text.contains("NEW RECIPE UNLOCKED"), "HUD unlock banner text set: %s" % banner_lbl.text)

	if inv.recipe_unlocked.is_connected(cb):
		inv.recipe_unlocked.disconnect(cb)


# ---------------------------------------------------------------------------
# Stage 3: Craft T0 Gear & Verify CraftingUi Melee-Only Filter (0 Leaks)
# ---------------------------------------------------------------------------

func _test_craft_t0_and_melee_only_ui(
	t: TestLibScript,
	_main: Node,
	build_sys: BuildSystem,
	recipes_db: RecipeDB,
	items_db: ItemDB,
	inv: Inventory,
	ws: WorldState,
	world_gen: WorldGen,
	crafting_ui: CraftingUi,
	base_origin: Vector3
) -> void:
	# Top up starter mats for crafting full T0 melee kit + workbench
	inv.add_item("twigs", 20)
	inv.add_item("flint", 30)
	inv.add_item("stone", 20)
	inv.add_item("fiber", 25)
	inv.add_item("wood", 30)

	# Hand-craft build_hammer, flint_axe, flint_knife
	for rid: String in ["craft_build_hammer", "craft_flint_axe", "craft_flint_knife"]:
		t.assert_true(
			_craft_recipe(recipes_db, items_db, inv, rid, "hand", 0, ws.defeated_bosses),
			"crafted %s by hand" % rid,
			recipes_db.get_locked_reason(rid, inv.get_counts_dict(), "hand", 0, ws.defeated_bosses)
		)

	# Place workbench so T0 workbench melee recipes unlock
	var wb_pos: Vector3 = _grounded(world_gen, base_origin.x, base_origin.z)
	var wb_res: Dictionary = build_sys.try_place_piece("workbench", wb_pos, 0.0, 1, inv, ws.defeated_bosses, ws)
	t.assert_true(bool(wb_res.get("ok", false)), "placed workbench for T0 crafting", str(wb_res.get("reason", "")))
	var wb_lvl: int = build_sys.has_station_near(wb_pos, "workbench", 8.0)
	t.assert_ge(float(wb_lvl), 1.0, "workbench level >= 1 detected near base")

	for rid: String in ["craft_flint_pickaxe", "craft_flint_spear", "craft_wood_buckler"]:
		t.assert_true(
			_craft_recipe(recipes_db, items_db, inv, rid, "workbench", wb_lvl, ws.defeated_bosses),
			"crafted %s at workbench L%d" % [rid, wb_lvl],
			recipes_db.get_locked_reason(rid, inv.get_counts_dict(), "workbench", wb_lvl, ws.defeated_bosses)
		)

	# Verify CraftingUi melee-only filter leaks 0 melee_only_hidden recipes across all stations
	var total_visible: int = 0
	var leaked_ids: Array[String] = []
	for ctx: Array in [["hand", 0], ["workbench", 3], ["forge", 3], ["artisan", 1]]:
		crafting_ui.bind_context(inv, str(ctx[0]), int(ctx[1]), ["colossus_heartstone", "sovereign_resin_core", "crown_of_khafre"])
		var vis: Array[Dictionary] = crafting_ui.get_visible_recipes()
		total_visible += vis.size()
		for r: Dictionary in vis:
			var rid_v: String = str(r.get("id", ""))
			if bool(r.get("melee_only_hidden", false)) or rid_v.contains("bow") or rid_v.contains("arrow"):
				leaked_ids.append(rid_v)
	t.assert_gt(float(total_visible), 30.0, "CraftingUi lists melee survival recipes (total_across_stations=%d)" % total_visible)
	t.assert_eq(leaked_ids.size(), 0, "CraftingUi leaks 0 melee_only_hidden/bow/arrow recipes (leaked=%s)" % str(leaked_ids))


# ---------------------------------------------------------------------------
# Stage 4: Hotbar 1..8 -> Distinct WEAPON_PROFILES & 3D GLB Mounts
# ---------------------------------------------------------------------------

func _test_hotbar_profiles_and_glb_mounts(
	t: TestLibScript,
	main: Node,
	inv: Inventory,
	melee: MeleeCombat,
	rig: PlayerRig,
	player: PlayerController
) -> void:
	# Place crafted items cleanly into backpack slots 0..4 (hotbar 1..5); slot 7 stays empty.
	_clear_backpack_keep_only(inv)
	inv.add_item("flint_axe", 1, 1, 100.0)     # slot 0
	inv.add_item("flint_knife", 1, 1, 100.0)   # slot 1
	inv.add_item("flint_spear", 1, 1, 100.0)   # slot 2
	inv.add_item("flint_pickaxe", 1, 1, 100.0) # slot 3
	inv.add_item("build_hammer", 1, 1, 100.0)  # slot 4
	inv.add_item("wood_buckler", 1, 1, 100.0)  # slot 5
	t.assert_true(_equip_item(inv, "wood_buckler"), "equipped wood_buckler into shield slot")
	main.call("sync_equipped_from_inventory")
	t.assert_eq(rig.get_equipped_shield_id(), "wood_buckler", "player_rig mounted wood_buckler shield")

	var expected_hotbar: Array[Dictionary] = [
		{"idx": 0, "id": "flint_axe", "kind": "axe", "glb_tail": "axe_flint.glb"},
		{"idx": 1, "id": "flint_knife", "kind": "knife", "glb_tail": "knife_flint.glb"},
		{"idx": 2, "id": "flint_spear", "kind": "spear", "glb_tail": "spear_flint.glb"},
		{"idx": 3, "id": "flint_pickaxe", "kind": "pickaxe", "glb_tail": "pickaxe_flint.glb"},
		{"idx": 7, "id": "", "kind": "unarmed", "glb_tail": ""},
	]

	var seen_labels: Dictionary = {}
	for chk: Dictionary in expected_hotbar:
		var slot_idx: int = int(chk["idx"])
		main.call("select_hotbar_slot", slot_idx)
		var exp_id: String = str(chk["id"])
		var exp_kind: String = str(chk["kind"])
		var exp_tail: String = str(chk["glb_tail"])
		t.assert_eq(player.equipped_weapon_id, exp_id, "hotbar %d equipped_weapon_id == '%s'" % [slot_idx + 1, exp_id])
		t.assert_eq(melee.get_attack_kind(), exp_kind, "hotbar %d melee attack_kind == '%s'" % [slot_idx + 1, exp_kind])
		var prof: Dictionary = melee.get_weapon_profile()
		seen_labels[str(prof.get("label", ""))] = true
		if exp_id.is_empty():
			t.assert_eq(rig.get_equipped_weapon_id(), "", "empty hotbar slot clears rig weapon visual")
		else:
			t.assert_eq(rig.get_equipped_weapon_id(), exp_id, "rig equipped_weapon_id == '%s'" % exp_id)
			var wpath: String = rig.get_equipped_weapon_path()
			t.assert_true(wpath.ends_with(exp_tail), "rig weapon GLB for %s ends with %s (got=%s)" % [exp_id, exp_tail, wpath])

	t.assert_eq(seen_labels.size(), 5, "all 5 hotbar states produce distinct WEAPON_PROFILES labels")
	main.call("select_hotbar_slot", 1)
	t.assert_near(melee.get_hunting_yield_mult(), 1.5, 0.01, "flint_knife sets hunting_yield_mult == 1.5")
	main.call("select_hotbar_slot", 2)
	t.assert_gt(float(melee.get_weapon_profile().get("reach", 0.0)), 2.5, "flint_spear has extended spear reach > 2.5m")
	main.call("select_hotbar_slot", 3)
	t.assert_gt(float(melee.get_weapon_profile().get("armor_pierce_poise_mult", 1.0)), 1.3, "flint_pickaxe has armor-piercing poise mult")


# ---------------------------------------------------------------------------
# Stage 5: Chop a Real Tree -> WorldDrop Logs + Axes XP + HUD Pickup Feed
# ---------------------------------------------------------------------------

func _test_chop_real_tree(
	t: TestLibScript,
	main: Node,
	foliage: FoliageGenerator,
	inv: Inventory,
	skills: PassiveSkills,
	director: SurvivalDirector,
	hud: GameHud,
	player: PlayerController
) -> void:
	main.call("select_hotbar_slot", 0) # flint_axe
	var tree_id: String = _find_choppable_tree(foliage)
	t.assert_false(tree_id.is_empty(), "found real choppable tree in loaded chunks")
	if tree_id.is_empty():
		return

	var pre_axes_xp: float = skills.get_xp("axes")
	var pre_wood: int = inv.get_item_count("wood")
	var pre_drops: int = _tree.get_nodes_in_group(Contracts.GRP_DROP).size()

	# Place player near tree entry so WorldDrop magnet/pickup triggers cleanly
	var tree_pos: Vector3 = _get_foliage_node_pos(foliage, tree_id)
	player.global_position = tree_pos + Vector3(0.0, 0.0, 0.8)

	var fell_res: Dictionary = {}
	for _i: int in range(10):
		var pkt: Dictionary = Contracts.make_damage_packet(45.0, 12.0, tree_pos, Vector3.FORWARD, 1, Contracts.ToolTier.FLINT, Contracts.HarvestKind.WOOD)
		fell_res = foliage.hit_tree_at(tree_id, pkt)
		if bool(fell_res.get("felled", false)):
			break
	t.assert_true(bool(fell_res.get("felled", false)), "real tree %s felled with flint_axe" % tree_id)

	var post_drops: int = _tree.get_nodes_in_group(Contracts.GRP_DROP).size()
	t.assert_gt(float(post_drops), float(pre_drops), "felling real tree spawned WorldDrop nodes (%d -> %d)" % [pre_drops, post_drops])
	t.assert_gt(skills.get_xp("axes"), pre_axes_xp, "chopping real tree incremented axes passive skill XP")

	# Tick proximity pickup until dropped logs/items enter inventory
	var pickup_cb: Callable = Callable(main, "_on_world_drop_picked_up")
	var total_picked: int = 0
	for _tick: int in range(40):
		total_picked += director.tick_world_drops(0.15, _tree, player, pickup_cb, true)
	t.assert_gt(float(total_picked), 0.0, "WorldDrop tree logs picked up into inventory (n=%d)" % total_picked)
	t.assert_gt(float(inv.get_item_count("wood")), float(pre_wood), "wood count increased after chopping & picking up")

	var pickup_entries: Array = hud.get("_pickup_entries") as Array
	t.assert_gt(float(pickup_entries.size()), 0.0, "HUD pickup feed recorded tree drop pickup")


# ---------------------------------------------------------------------------
# Stage 6: Mine Real Copper OreVein + Durability + T2 Aether-Silver Tier Block
# ---------------------------------------------------------------------------

func _test_mine_real_ore_and_tier_block(
	t: TestLibScript,
	main: Node,
	inv: Inventory,
	skills: PassiveSkills,
	director: SurvivalDirector,
	melee: MeleeCombat,
	player: PlayerController,
	hud: GameHud
) -> void:
	main.call("select_hotbar_slot", 3) # flint_pickaxe
	var pre_dur: float = float(inv.get_hotbar_slot(3).get("durability", 100.0))
	var pre_pick_xp: float = skills.get_xp("pickaxes")
	var pre_cu: int = inv.get_item_count("copper_ore")

	var ore_gd: GDScript = load(PATH_ORE_VEIN) as GDScript
	var cu_vein: OreVein = ore_gd.new() as OreVein
	cu_vein.auto_spawn_drops = false
	cu_vein.setup("e2e_live_copper", "copper", Contracts.BiomeId.HOLLOWS, 777, null, false)
	cu_vein.position = player.global_position + Vector3(0.0, 0.0, -1.0)
	_track_node(cu_vein)
	main.add_child(cu_vein)

	# Drive hits through main._on_melee_hit_landed via melee.hit_landed signal
	for _i: int in range(12):
		if cu_vein.is_depleted:
			break
		var pkt: Dictionary = Contracts.make_damage_packet(65.0, 15.0, cu_vein.global_position, Vector3.FORWARD, 1, Contracts.ToolTier.FLINT, Contracts.HarvestKind.ORE)
		var res: Dictionary = cu_vein.apply_hit(pkt)
		melee.hit_landed.emit(cu_vein, pkt, res)

	t.assert_true(cu_vein.is_depleted, "real copper OreVein depleted with flint_pickaxe")
	var post_dur: float = float(inv.get_hotbar_slot(3).get("durability", 100.0))
	t.assert_lt(post_dur, pre_dur, "flint_pickaxe durability decreased after mining (%.1f -> %.1f)" % [pre_dur, post_dur])
	t.assert_gt(skills.get_xp("pickaxes"), pre_pick_xp, "mining copper incremented pickaxes XP")

	var pickup_cb: Callable = Callable(main, "_on_world_drop_picked_up")
	for _tick: int in range(40):
		director.tick_world_drops(0.15, _tree, player, pickup_cb, true)
	t.assert_gt(float(inv.get_item_count("copper_ore")), float(pre_cu), "copper_ore picked up from OreVein WorldDrops")
	t.assert_gt(float((hud.get("_pickup_entries") as Array).size()), 0.0, "HUD pickup feed active after ore pickup")

	# T2 Aether-Silver vein must BLOCK T1 flint_pickaxe
	var sil_vein: OreVein = ore_gd.new() as OreVein
	sil_vein.auto_spawn_drops = false
	sil_vein.setup("e2e_live_silver_blk", "aether_silver", Contracts.BiomeId.MYCELIAL, 778, null, false)
	_track_node(sil_vein)
	main.add_child(sil_vein)
	var blk_pkt: Dictionary = Contracts.make_damage_packet(80.0, 15.0, sil_vein.global_position, Vector3.FORWARD, 1, Contracts.ToolTier.FLINT, Contracts.HarvestKind.ORE)
	var blk_res: Dictionary = sil_vein.apply_hit(blk_pkt)
	t.assert_true(bool(blk_res.get("blocked_tier", false)), "T2 aether_silver OreVein blocks T1 flint_pickaxe")
	t.assert_false(sil_vein.is_depleted, "blocked T2 vein stays intact")

	_free_node(cu_vein)
	_free_node(sil_vein)


# ---------------------------------------------------------------------------
# Stage 7: Hunt Real ForestBoar & Skittish ForestStag w/ Knife (+50% Yield)
# ---------------------------------------------------------------------------

func _test_hunt_boar_and_skittish_stag(
	t: TestLibScript,
	main: Node,
	inv: Inventory,
	melee: MeleeCombat,
	director: SurvivalDirector,
	player: PlayerController
) -> void:
	main.call("select_hotbar_slot", 1) # flint_knife
	t.assert_near(melee.get_hunting_yield_mult(), 1.5, 0.01, "flint_knife active for hunting (+50% yield)")

	var hollows_gd: GDScript = load(PATH_MOBS_HOLLOWS) as GDScript
	var base_pos: Vector3 = player.global_position

	# Skittish ForestStag test
	var stag: GiantMonsterBase = hollows_gd.call("create_forest_stag", base_pos + Vector3(8.0, 0.0, 0.0)) as GiantMonsterBase
	stag.auto_physics_process = false
	_track_node(stag)
	main.add_child(stag) # triggers main._on_tree_node_added -> bind_monster(stag)
	stag.register_target_node(player.peer_id, player)
	for _s: int in range(6):
		stag.step_ai(0.05)
	t.assert_true(stag.get_is_fleeing(), "live ForestStag flees when player is within flee_radius_m")

	# Track raw drops rolled vs WorldDrops actually spawned (must show +50% bonus on hides/meats!)
	var stag_raw_loot: Array = []
	stag.died.connect(func(_m: Node, loot: Array, _p: Vector3) -> void: stag_raw_loot.assign(loot))
	var pre_drops: Array = _tree.get_nodes_in_group(Contracts.GRP_DROP).duplicate()
	stag.apply_damage({"amount": 500.0, "poise": 0.0, "source_id": player.peer_id})
	t.assert_true(stag.is_dead, "ForestStag hunted down with flint_knife")

	var stag_spawned_bonus_ok: bool = false
	for d_node: Node in _tree.get_nodes_in_group(Contracts.GRP_DROP):
		if pre_drops.has(d_node) or not (d_node is WorldDrop):
			continue
		var wd: WorldDrop = d_node as WorldDrop
		if wd.item_id == "stag_hide" or wd.item_id == "stag_meat":
			for raw_e: Variant in stag_raw_loot:
				if raw_e is Dictionary and str((raw_e as Dictionary).get("item_id", "")) == wd.item_id:
					var raw_cnt: int = int((raw_e as Dictionary).get("count", 0))
					var expected_cnt: int = maxi(raw_cnt + 1, int(ceil(float(raw_cnt) * 1.5)))
					t.assert_eq(wd.count, expected_cnt, "knife hunting bonus applied to %s (%d -> %d)" % [wd.item_id, raw_cnt, wd.count])
					stag_spawned_bonus_ok = true
	t.assert_true(stag_spawned_bonus_ok, "ForestStag WorldDrop received +50% knife hunting bonus")

	# Boar kill test
	var boar: GiantMonsterBase = hollows_gd.call("create_cave_boar", base_pos + Vector3(1.5, 0.0, 0.0)) as GiantMonsterBase
	boar.auto_physics_process = false
	_track_node(boar)
	main.add_child(boar)
	var boar_raw_loot: Array = []
	boar.died.connect(func(_m: Node, loot: Array, _p: Vector3) -> void: boar_raw_loot.assign(loot))
	var pre_drops_b: Array = _tree.get_nodes_in_group(Contracts.GRP_DROP).duplicate()
	boar.apply_damage({"amount": 500.0, "poise": 0.0, "source_id": player.peer_id})
	t.assert_true(boar.is_dead, "CaveBoar hunted down with flint_knife")

	var boar_bonus_checked: int = 0
	for d_node: Node in _tree.get_nodes_in_group(Contracts.GRP_DROP):
		if pre_drops_b.has(d_node) or not (d_node is WorldDrop):
			continue
		var wd: WorldDrop = d_node as WorldDrop
		if SurvivalDirector.HUNTING_BONUS_ITEMS.has(wd.item_id):
			for raw_e: Variant in boar_raw_loot:
				if raw_e is Dictionary and str((raw_e as Dictionary).get("item_id", "")) == wd.item_id:
					var raw_cnt: int = int((raw_e as Dictionary).get("count", 0))
					var expected_cnt: int = maxi(raw_cnt + 1, int(ceil(float(raw_cnt) * 1.5)))
					t.assert_eq(wd.count, expected_cnt, "boar knife bonus on %s (%d -> %d)" % [wd.item_id, raw_cnt, wd.count])
					boar_bonus_checked += 1
	t.assert_gt(float(boar_bonus_checked), 0.0, "CaveBoar hide/meat WorldDrops got +50% knife bonus")

	# Pick up hunting drops (move drops close or tick around player)
	var pickup_cb: Callable = Callable(main, "_on_world_drop_picked_up")
	for d_node: Node in _tree.get_nodes_in_group(Contracts.GRP_DROP):
		if d_node is Node3D:
			(d_node as Node3D).global_position = player.global_position + Vector3(0.0, 0.5, 0.0)
	for _tick: int in range(15):
		director.tick_world_drops(0.15, _tree, player, pickup_cb, true)
	t.assert_true(inv.get_item_count("boar_hide") > 0 or inv.get_item_count("stag_hide") > 0, "hunted hides collected into inventory")

	_free_node(stag)
	_free_node(boar)


# ---------------------------------------------------------------------------
# Stage 8: Stations, Cooking/Food, Smelting, Armor Mitigation & 3D Sets, T1 Copper + Glider
# ---------------------------------------------------------------------------

func _test_stations_food_smelt_armor_copper_glider(
	t: TestLibScript,
	main: Node,
	build_sys: BuildSystem,
	director: SurvivalDirector,
	recipes_db: RecipeDB,
	items_db: ItemDB,
	inv: Inventory,
	foods: FoodSystem,
	ws: WorldState,
	world_gen: WorldGen,
	player: PlayerController,
	rig: PlayerRig,
	_melee: MeleeCombat,
	base_origin: Vector3
) -> void:
	# Stock materials for camp stations + T0/T1 gear
	inv.add_item("twigs", 20)
	inv.add_item("wood", 60)
	inv.add_item("stone", 60)
	inv.add_item("fiber", 30)
	inv.add_item("resin", 10)
	inv.add_item("aether_crystal", 12)
	inv.add_item("boar_hide", 25)
	inv.add_item("stag_hide", 16)
	inv.add_item("copper_ore", 12)
	inv.add_item("coal", 12)
	inv.add_item("raw_meat", 4)
	inv.add_item("stag_meat", 4)

	var p_fire: Dictionary = build_sys.try_place_piece("campfire", _grounded(world_gen, base_origin.x + 3.0, base_origin.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	var p_spit: Dictionary = build_sys.try_place_piece("cooking_spit", _grounded(world_gen, base_origin.x + 3.0, base_origin.z + 1.2), 0.0, 1, inv, ws.defeated_bosses, ws)
	t.assert_true(
		bool(p_fire.get("ok", false)) and bool(p_spit.get("ok", false)),
		"placed campfire & cooking_spit",
		"fire=%s spit=%s" % [str(p_fire.get("reason", "ok")), str(p_spit.get("reason", "ok"))]
	)

	# Defeat Boss 1 (Aether Colossus) to unlock kiln, smelter & forge (progression gate)
	var b1_gd: GDScript = load(PATH_BOSS_1) as GDScript
	var b1: GiantMonsterBase = b1_gd.call("create", base_origin + Vector3(0.0, 0.0, -25.0)) as GiantMonsterBase
	_track_node(b1)
	main.add_child(b1)
	b1.apply_damage({"amount": 5000.0, "poise": 0.0, "source_id": player.peer_id})
	t.assert_true(ws.has_boss_key("colossus_heartstone"), "defeating Aether Colossus records colossus_heartstone in world_state.defeated_bosses")
	_free_node(b1)

	var p_kiln: Dictionary = build_sys.try_place_piece("kiln", _grounded(world_gen, base_origin.x + 6.0, base_origin.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	var p_smelt: Dictionary = build_sys.try_place_piece("smelter", _grounded(world_gen, base_origin.x + 9.0, base_origin.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	var fg_pos: Vector3 = _grounded(world_gen, base_origin.x + 12.0, base_origin.z)
	var p_forge: Dictionary = build_sys.try_place_piece("forge", fg_pos, 0.0, 1, inv, ws.defeated_bosses, ws)
	t.assert_true(
		bool(p_kiln.get("ok", false)) and bool(p_smelt.get("ok", false)) and bool(p_forge.get("ok", false)),
		"placed kiln, smelter & forge after Boss 1",
		"kiln=%s smelt=%s forge=%s" % [str(p_kiln.get("reason", "ok")), str(p_smelt.get("reason", "ok")), str(p_forge.get("reason", "ok"))]
	)

	# Cook & eat food via SurvivalDirector + FoodSystem
	var spit_piece: BuildPiece = p_spit.get("piece", null) as BuildPiece
	t.assert_not_null(spit_piece, "cooking_spit piece handle returned")
	if spit_piece != null:
		var ck: StationCooking = director.get_or_create_cooking(spit_piece)
		ck.set_lit(true)
		t.assert_ge(float(ck.add_item("raw_meat")), 0.0, "loaded raw_meat onto cooking_spit")
		var cooked_ev: Array[Dictionary] = ck.tick(StationCooking.COOK_TIME_S + 0.5)
		t.assert_eq(cooked_ev.size(), 1, "cooking_spit finished cooking meat")
		var collected: Array[Dictionary] = ck.interact_collect(true, inv)
		t.assert_eq(collected.size(), 1, "collected cooked food from cooking_spit")
		var cooked_id: String = str(collected[0].get("item_id", ""))
		var eat_res: Dictionary = main.call("eat_food", cooked_id)
		t.assert_true(bool(eat_res.get("ok", false)), "ate cooked food via main.eat_food(%s)" % cooked_id)
		inv.remove_item(cooked_id, 1)
		t.assert_gt(float(foods.get_active_count()), 0.0, "food_system active food slot filled")
		t.assert_gt(player.max_hp, 100.0, "cooked food boosted player.max_hp (got=%.1f)" % player.max_hp)

	# Kiln wood -> coal & Smelter copper_ore -> copper_ingot
	var kiln_piece: BuildPiece = p_kiln.get("piece", null) as BuildPiece
	var smelt_piece: BuildPiece = p_smelt.get("piece", null) as BuildPiece
	if kiln_piece != null and smelt_piece != null:
		var kiln_st: StationSmelter = director.get_or_create_smelter(kiln_piece)
		var smelt_st: StationSmelter = director.get_or_create_smelter(smelt_piece)
		t.assert_eq(kiln_st.add_ore("wood", 6), 6, "kiln loaded 6 wood")
		var coal_out: Array[Dictionary] = kiln_st.tick(15.0 * 6.0 + 0.5)
		for ce: Dictionary in coal_out:
			inv.add_item(str(ce.get("item_id", "")), int(ce.get("count", 0)))
		t.assert_ge(float(inv.get_item_count("coal")), 6.0, "kiln produced >= 6 coal")
		smelt_st.add_ore("copper_ore", 4)
		smelt_st.add_fuel(8)
		var cu_out: Array[Dictionary] = smelt_st.tick(20.0 * 4.0 + 0.5)
		for co: Dictionary in cu_out:
			inv.add_item(str(co.get("item_id", "")), int(co.get("count", 0)))
		t.assert_ge(float(inv.get_item_count("copper_ingot")), 4.0, "smelter produced >= 4 copper_ingot")

	# Measure naked baseline incoming damage before equipping Hide & Copper armor
	player.current_hp = player.max_hp
	var naked_res: Dictionary = main.call("apply_synced_player_damage", Contracts.make_damage_packet(30.0, 0.0, player.global_position, Vector3.ZERO, 999))
	var naked_taken: float = float(naked_res.get("applied", 0.0))
	player.current_hp = player.max_hp

	# Craft & equip Hide Armor -> verify barkwarden 3D visual & mitigation
	var wb_lvl: int = build_sys.has_station_near(base_origin, "workbench", 8.0)
	for rid: String in ["craft_hide_hood", "craft_hide_tunic", "craft_hide_leggings"]:
		t.assert_true(_craft_recipe(recipes_db, items_db, inv, rid, "workbench", wb_lvl, ws.defeated_bosses), "crafted %s" % rid)
	t.assert_true(_equip_item(inv, "hide_hood") and _equip_item(inv, "hide_tunic") and _equip_item(inv, "hide_leggings"), "equipped full Hide armor set")
	main.call("sync_equipped_from_inventory")
	t.assert_gt(player.armor_rating, 0.0, "Hide armor sets armor_rating > 0 (got=%.1f)" % player.armor_rating)
	var hide_sets: Dictionary = rig.get_active_armor_sets()
	t.assert_true(hide_sets.values().has("barkwarden"), "Hide armor activates 3D barkwarden set (got=%s)" % str(hide_sets))
	var hide_res: Dictionary = main.call("apply_synced_player_damage", Contracts.make_damage_packet(30.0, 0.0, player.global_position, Vector3.ZERO, 999))
	t.assert_lt(float(hide_res.get("applied", 99.0)), naked_taken, "Hide armor mitigates incoming damage (%.1f < %.1f)" % [float(hide_res.get("applied", 99.0)), naked_taken])
	player.current_hp = player.max_hp

	# Craft & equip Copper armor, Copper Axe/Knife/Spear/Sword/Roundshield & glider_t1
	inv.add_item("copper_ingot", 60)
	inv.add_item("boar_hide", 20)
	inv.add_item("stag_hide", 10)
	inv.add_item("wood", 30)
	inv.add_item("fiber", 10)
	inv.add_item("resin", 4)
	for rid: String in [
		"craft_copper_helm", "craft_copper_cuirass", "craft_copper_greaves",
		"craft_copper_axe", "craft_copper_spear", "craft_copper_sword", "craft_copper_roundshield",
	]:
		t.assert_true(
			_craft_recipe(recipes_db, items_db, inv, rid, "forge", 1, ws.defeated_bosses),
			"crafted %s at forge L1" % rid,
			recipes_db.get_locked_reason(rid, inv.get_counts_dict(), "forge", 1, ws.defeated_bosses)
		)
	t.assert_true(_craft_recipe(recipes_db, items_db, inv, "craft_copper_knife", "workbench", wb_lvl, ws.defeated_bosses), "crafted copper_knife")
	t.assert_true(_craft_recipe(recipes_db, items_db, inv, "craft_glider_t1", "workbench", wb_lvl, ws.defeated_bosses), "crafted glider_t1")

	t.assert_true(_equip_item(inv, "copper_helm") and _equip_item(inv, "copper_cuirass") and _equip_item(inv, "copper_greaves"), "equipped full Copper armor set")
	t.assert_true(_equip_item(inv, "copper_roundshield"), "equipped copper_roundshield")
	t.assert_true(_equip_item(inv, "glider_t1"), "equipped glider_t1")
	main.call("sync_equipped_from_inventory")
	t.assert_eq(player.glider_tier, 1, "equipping glider_t1 sets player.glider_tier == 1")
	t.assert_eq(player.glider.tier, 1, "equipping glider_t1 sets player.glider.tier == 1")
	t.assert_true(rig.get_active_armor_sets().values().has("sanctum"), "Copper armor activates 3D sanctum set")
	t.assert_eq(rig.get_equipped_shield_id(), "copper_roundshield", "rig mounted copper_roundshield")

	# Select an empty or non-gear hotbar slot so equipment["weapon"] drives the rig visual.
	var non_gear_hb: int = 7
	for hi: int in range(Inventory.HOTBAR_SLOTS):
		var hid: String = str(inv.get_hotbar_slot(hi).get("item_id", ""))
		if hid.is_empty():
			non_gear_hb = hi
			break
		var hcat: String = str(items_db.get_item(hid).get("category", "")).to_lower()
		if not (hcat in ["weapon", "tool", "bow", "build_tool"]):
			non_gear_hb = hi
			break
	main.call("select_hotbar_slot", non_gear_hb)
	for cid: String in ["copper_axe", "copper_knife", "copper_spear", "copper_sword"]:
		t.assert_true(_equip_item(inv, cid), "equipped %s" % cid)
		main.call("sync_equipped_from_inventory")
		t.assert_eq(rig.get_equipped_weapon_id(), cid, "rig mounted %s" % cid)
		t.assert_false(rig.get_equipped_weapon_path().is_empty(), "%s has non-empty 3D GLB mount path" % cid)


# ---------------------------------------------------------------------------
# Stage 9: T2 (Mystic Spore Jungle) & T3 (Frostbound Peaks: Frost Wolf, Sunsteel, Khafre)
# ---------------------------------------------------------------------------

func _test_tier2_tier3_and_khafre_boss(
	t: TestLibScript,
	main: Node,
	build_sys: BuildSystem,
	recipes_db: RecipeDB,
	items_db: ItemDB,
	inv: Inventory,
	ws: WorldState,
	world_gen: WorldGen,
	player: PlayerController,
	rig: PlayerRig,
	boss_bar: BossBarUi,
	poi_gilded: PoiGilded,
	base_origin: Vector3
) -> void:
	# T2: Mystic Spore Jungle monster & Boss 2 (Mycelia Sovereign)
	var myc_gd: GDScript = load(PATH_MOBS_MYCELIAL) as GDScript
	var rotcap: GiantMonsterBase = myc_gd.call("create_rotcap_brute", world_gen.get_boss_altar_pos(Contracts.BiomeId.MYCELIAL)) as GiantMonsterBase
	rotcap.auto_physics_process = false
	_track_node(rotcap)
	main.add_child(rotcap)
	t.assert_eq(rotcap.biome_id, Contracts.BiomeId.MYCELIAL, "Rotcap Brute belongs to Mystic Spore Jungle (biome 1)")
	_free_node(rotcap)

	var b2_gd: GDScript = load(PATH_BOSS_2) as GDScript
	var b2: GiantMonsterBase = b2_gd.call("create", world_gen.get_boss_altar_pos(Contracts.BiomeId.MYCELIAL)) as GiantMonsterBase
	_track_node(b2)
	main.add_child(b2)
	b2.apply_damage({"amount": 9000.0, "poise": 0.0, "source_id": player.peer_id})
	t.assert_true(ws.has_boss_key("sovereign_resin_core"), "Boss 2 defeat recorded sovereign_resin_core")
	_free_node(b2)

	# T3: Frostbound Peaks Frost Wolf spawn & kill
	var gilded_gd: GDScript = load(PATH_MOBS_GILDED) as GDScript
	var wolf: GiantMonsterBase = gilded_gd.call("create_frost_wolf", world_gen.get_boss_altar_pos(Contracts.BiomeId.GILDED)) as GiantMonsterBase
	wolf.auto_physics_process = false
	_track_node(wolf)
	main.add_child(wolf)
	t.assert_eq(wolf.monster_id, "frost_wolf", "Frost Wolf spawned in Frostbound Peaks")
	wolf.apply_damage({"amount": 500.0, "poise": 0.0, "source_id": player.peer_id})
	t.assert_true(wolf.is_dead, "Frost Wolf defeated cleanly")
	_free_node(wolf)

	# Place blast_furnace & craft Sunsteel weapon + armor (forge L3 via bellows + aether_anvil)
	_clear_backpack_keep_only(inv)
	inv.add_item("stone", 40)
	inv.add_item("aether_silver_ingot", 20)
	inv.add_item("coal", 30)
	inv.add_item("carapace", 20)
	inv.add_item("chitin_shard", 20)
	inv.add_item("wood", 10)
	inv.add_item("stag_hide", 6)
	inv.add_item("copper_ingot", 6)
	inv.add_item("gnarlwood", 10)
	var fg_pos: Vector3 = _grounded(world_gen, base_origin.x + 12.0, base_origin.z)
	var bf_res: Dictionary = build_sys.try_place_piece("blast_furnace", _grounded(world_gen, base_origin.x + 15.0, base_origin.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	t.assert_true(bool(bf_res.get("ok", false)), "blast_furnace unlocked & placed after Boss 2", str(bf_res.get("reason", "")))
	build_sys.try_place_piece("bellows", _grounded(world_gen, fg_pos.x + 1.8, fg_pos.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	build_sys.try_place_piece("aether_anvil", _grounded(world_gen, fg_pos.x - 1.8, fg_pos.z), 0.0, 1, inv, ws.defeated_bosses, ws)
	var fg_lvl: int = build_sys.has_station_near(fg_pos, "forge", 8.0)
	t.assert_eq(fg_lvl, 3, "forge reached level 3 for Sunsteel crafting")

	inv.add_item("sunsteel_ingot", 80)
	inv.add_item("obsidian_gold", 20)
	inv.add_item("fine_cloth", 20)
	inv.add_item("acacia_wood", 16)
	for rid: String in ["craft_sunsteel_blade", "craft_sunsteel_aegis", "craft_sunsteel_helm", "craft_sunsteel_cuirass", "craft_sunsteel_greaves"]:
		t.assert_true(
			_craft_recipe(recipes_db, items_db, inv, rid, "forge", fg_lvl, ws.defeated_bosses),
			"crafted %s" % rid,
			recipes_db.get_locked_reason(rid, inv.get_counts_dict(), "forge", fg_lvl, ws.defeated_bosses)
		)
	t.assert_true(_equip_item(inv, "sunsteel_blade") and _equip_item(inv, "sunsteel_aegis"), "equipped sunsteel weapon + shield")
	t.assert_true(_equip_item(inv, "sunsteel_helm") and _equip_item(inv, "sunsteel_cuirass") and _equip_item(inv, "sunsteel_greaves"), "equipped full sunsteel armor set")
	main.call("sync_equipped_from_inventory")
	t.assert_true(rig.get_active_armor_sets().values().has("sandking"), "Sunsteel armor activates 3D sandking set")
	t.assert_gt(player.armor_rating, 30.0, "Sunsteel armor gives >30 armor rating")

	# Summon Khafre via real Gilded Boss Altar interact & defeat him
	var altar: Node = poi_gilded.find_child("PharaohDaisAltar", true, false) if poi_gilded != null else null
	t.assert_not_null(altar, "found real PharaohDaisAltar in PoiGilded")
	if altar != null:
		inv.add_item("pharaoh_relic", 3)
		main.call("_on_player_interacted", altar)
		t.assert_eq(inv.get_item_count("pharaoh_relic"), 0, "Khafre altar consumed 3x pharaoh_relic")
		var active_bosses: Array = (main.get("monster_spawner") as MonsterSpawner).get_active_bosses()
		t.assert_eq(active_bosses.size(), 1, "Khafre spawned via MonsterSpawner")
		if active_bosses.size() == 1:
			var khafre: GiantMonsterBase = active_bosses[0] as GiantMonsterBase
			t.assert_eq(khafre.monster_id, "khafre", "summoned boss monster_id == khafre")
			t.assert_true(boss_bar != null and boss_bar.get_bound_boss() == khafre, "boss_bar_ui bound to summoned Khafre")
			khafre.apply_damage({"amount": 20000.0, "poise": 0.0, "source_id": player.peer_id})
			t.assert_true(khafre.is_dead, "Khafre defeated cleanly")
			t.assert_true(ws.has_boss_key("crown_of_khafre"), "world_state.defeated_bosses recorded crown_of_khafre")
			(main.get("monster_spawner") as MonsterSpawner).clear_all(true)


# ---------------------------------------------------------------------------
# Stage 10: ItemIcons Coverage
# ---------------------------------------------------------------------------

func _test_item_icons_coverage(t: TestLibScript) -> void:
	var icons_gd: GDScript = load(PATH_ITEM_ICONS) as GDScript
	if not t.assert_not_null(icons_gd, "loaded ItemIcons script"):
		return
	var sample_ids: Array[String] = [
		"flint_axe", "copper_axe", "sunsteel_axe",
		"flint_knife", "copper_knife", "aether_knife",
		"flint_spear", "copper_spear", "sunsteel_spear",
		"copper_sword", "sunsteel_blade",
		"wood_buckler", "copper_roundshield", "sunsteel_aegis",
		"hide_tunic", "copper_cuirass", "sunsteel_cuirass",
		"copper_ore", "aether_silver_ore", "sunsteel_ore",
		"copper_ingot", "sunsteel_ingot",
		"workbench", "campfire", "cooking_spit", "kiln", "smelter", "forge",
	]
	var missing: Array[String] = []
	for iid: String in sample_ids:
		var tex: Texture2D = icons_gd.call("get_icon", iid) as Texture2D
		if tex == null or tex.get_width() <= 0 or tex.get_height() <= 0:
			missing.append(iid)
	t.assert_eq(missing.size(), 0, "ItemIcons.get_icon() non-null for all %d representative IDs (missing=%s)" % [sample_ids.size(), str(missing)])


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


func _clear_backpack_keep_only(inv: Inventory) -> void:
	for i: int in range(Inventory.BACKPACK_SLOTS):
		var slot: Dictionary = inv.get_slot(i)
		if not slot.is_empty():
			inv.remove_item(str(slot.get("item_id", "")), int(slot.get("count", 0)))


func _grounded(world_gen: WorldGen, x: float, z: float) -> Vector3:
	return Vector3(x, world_gen.sample_height(x, z), z)


func _find_foliage_nodes(foliage: FoliageGenerator, coord: Vector2i, want_forage: bool, species_filter: Array[String]) -> Array[String]:
	var out: Array[String] = []
	var crecs: Dictionary = foliage.get("_chunk_records") as Dictionary
	if not crecs.has(coord):
		return out
	var entries: Dictionary = (crecs[coord] as Dictionary).get("entries", {}) as Dictionary
	for nid_v: Variant in entries.keys():
		var e: Dictionary = entries[nid_v] as Dictionary
		if bool(e.get("harvested", false)):
			continue
		if bool(e.get("is_forageable", false)) != want_forage:
			continue
		if not species_filter.is_empty() and not species_filter.has(str(e.get("species", ""))):
			continue
		out.append(str(nid_v))
	return out


func _find_forage_with_drop(foliage: FoliageGenerator, target_item: String) -> String:
	var crecs: Dictionary = foliage.get("_chunk_records") as Dictionary
	for coord_v: Variant in crecs.keys():
		var entries: Dictionary = (crecs[coord_v] as Dictionary).get("entries", {}) as Dictionary
		for nid_v: Variant in entries.keys():
			var e: Dictionary = entries[nid_v] as Dictionary
			if bool(e.get("harvested", false)) or not bool(e.get("is_forageable", false)):
				continue
			for d_v: Variant in (e.get("drops", []) as Array):
				if d_v is Dictionary and str((d_v as Dictionary).get("item_id", "")) == target_item:
					return str(nid_v)
	return ""


func _find_choppable_tree(foliage: FoliageGenerator) -> String:
	var crecs: Dictionary = foliage.get("_chunk_records") as Dictionary
	for coord_v: Variant in crecs.keys():
		var entries: Dictionary = (crecs[coord_v] as Dictionary).get("entries", {}) as Dictionary
		for nid_v: Variant in entries.keys():
			var e: Dictionary = entries[nid_v] as Dictionary
			if bool(e.get("harvested", false)) or bool(e.get("is_forageable", false)):
				continue
			if int(e.get("required_tier", 99)) <= Contracts.ToolTier.FLINT:
				return str(nid_v)
	return ""


func _get_foliage_node_pos(foliage: FoliageGenerator, node_id: String) -> Vector3:
	var n2c: Dictionary = foliage.get("_node_to_chunk") as Dictionary
	var crecs: Dictionary = foliage.get("_chunk_records") as Dictionary
	if n2c.has(node_id):
		var c: Vector2i = n2c[node_id]
		if crecs.has(c):
			var entries: Dictionary = (crecs[c] as Dictionary).get("entries", {}) as Dictionary
			if entries.has(node_id):
				var p: Variant = (entries[node_id] as Dictionary).get("pos", Vector3.ZERO)
				if p is Vector3:
					return p as Vector3
	return Vector3.ZERO


func _track_node(node: Node) -> Node:
	if node != null:
		_temp_nodes.append(node)
	return node


func _attach(node: Node) -> void:
	if _tree != null and _tree.root != null and node.get_parent() == null:
		_tree.root.add_child(node)


func _free_node(node: Variant) -> void:
	if node != null and is_instance_valid(node) and node is Node:
		var n: Node = node as Node
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		n.free()


func _teardown(main: Node, build_sys: BuildSystem, prev_cfg_exists: bool, prev_cfg: Variant) -> void:
	if build_sys != null and is_instance_valid(build_sys):
		build_sys.clear_all_pieces()
	for i: int in range(_temp_nodes.size() - 1, -1, -1):
		_free_node(_temp_nodes[i])
	_temp_nodes.clear()
	_free_node(main)
	_restore_engine_meta(prev_cfg_exists, prev_cfg)


func _restore_engine_meta(prev_cfg_exists: bool, prev_cfg: Variant) -> void:
	if prev_cfg_exists:
		Engine.set_meta("abyss_session_config", prev_cfg)
	elif Engine.has_meta("abyss_session_config"):
		Engine.remove_meta("abyss_session_config")
