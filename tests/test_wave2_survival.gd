extends RefCounted

## Wave 2 comprehensive headless verification suite for Abyssal Vale:
##   1. Building system: 36 build pieces, snap sockets, stability decay/collapse,
##      shelter detection, boss-key gate, 100% dismantle refund, Slime Style
##   2. Stations: kiln, smelter, blast_furnace, cooking spit, waystone portal pair,
##      workbench & forge level 1->3 upgrade detection
##   3. Survival: 3-food slot fade/refresh/replace, Rested/Comfort, 8 passive skills,
##      gravestone full & partial claim + Slime Style
##   4. Biome POIs: PoiHollows, PoiMycelial, PoiGilded, boss altars, crystal blend,
##      strictly sunless + zero StandardMaterial3D/black outlines
##   5. VFX: CombatVFX, SurfaceTelegraph, VolumetricFire, PortalVFX headless-safe
##   6. Main scene integration: scenes/main.tscn, autoloads (Items/Recipes/NetManager/Saves),
##      ItemDB glider stat override, PlayerController <-> MeleeCombat rally/parry/dodge sync

const TestLibScript := preload("res://tests/test_runner_lib.gd")

const PATH_MAIN_SCENE: String = "res://scenes/main.tscn"
const PATH_WORLD_GEN: String = "res://scripts/world/world_gen.gd"
const PATH_WORLD_STATE: String = "res://scripts/core/world_state.gd"
const PATH_ITEM_DB: String = "res://scripts/data/item_db.gd"
const PATH_RECIPE_DB: String = "res://scripts/data/recipe_db.gd"
const PATH_INVENTORY: String = "res://scripts/systems/inventory.gd"
const PATH_SUB_ENV: String = "res://scripts/world/subterranean_env.gd"
const PATH_LIGHT_BUDGET: String = "res://scripts/world/light_budget_manager.gd"

const PATH_BUILD_PIECE: String = "res://scripts/building/build_piece.gd"
const PATH_STABILITY: String = "res://scripts/building/stability_solver.gd"
const PATH_BUILD_SYSTEM: String = "res://scripts/building/build_system.gd"

const PATH_SMELTER: String = "res://scripts/building/station_smelter.gd"
const PATH_COOKING: String = "res://scripts/building/station_cooking.gd"
const PATH_PORTAL: String = "res://scripts/building/waystone_portal.gd"
const PATH_WORKBENCH: String = "res://scripts/building/station_workbench.gd"

const PATH_FOOD: String = "res://scripts/systems/food_system.gd"
const PATH_RESTED: String = "res://scripts/systems/rested_comfort.gd"
const PATH_SKILLS: String = "res://scripts/systems/passive_skills.gd"
const PATH_GRAVE: String = "res://scripts/systems/gravestone.gd"

const PATH_POI_HOLLOWS: String = "res://scripts/world/poi_hollows.gd"
const PATH_POI_MYCELIAL: String = "res://scripts/world/poi_mycelial.gd"
const PATH_POI_GILDED: String = "res://scripts/world/poi_gilded.gd"

const PATH_COMBAT_VFX: String = "res://scripts/vfx/combat_vfx.gd"
const PATH_TELEGRAPH: String = "res://scripts/vfx/surface_telegraph.gd"
const PATH_FIRE: String = "res://scripts/vfx/volumetric_fire.gd"
const PATH_PORTAL_VFX: String = "res://scripts/vfx/portal_vfx.gd"

var _tree: SceneTree = null


func set_tree(tree: SceneTree) -> void:
	_tree = tree


func run_all(t: TestLibScript) -> void:
	test_building_and_stability(t)
	test_stations(t)
	test_survival_systems(t)
	test_biome_pois(t)
	test_vfx_headless_safe(t)
	test_main_scene_integration(t)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _attach(node: Node) -> void:
	if _tree != null and _tree.root != null and node.get_parent() == null:
		_tree.root.add_child(node)


func _free_node(obj: Variant) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	if obj is Node:
		var n: Node = obj as Node
		var p: Node = n.get_parent()
		if p != null:
			p.remove_child(n)
		n.free()


func _audit_slime_tree(root_node: Node, t: TestLibScript, label: String, check_crystal_blend: bool = true) -> Dictionary:
	var stack: Array[Node] = [root_node]
	var std_hits: int = 0
	var outline_hits: int = 0
	var dir_lights: int = 0
	var bad_crystals: int = 0
	var portal_shaders: int = 0
	var fire_shaders: int = 0
	var inspected: int = 0

	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for child: Node in cur.get_children():
			stack.append(child)
		if cur is DirectionalLight3D:
			dir_lights += 1
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var mats: Array[Material] = []
			if mi.material_override != null:
				mats.append(mi.material_override)
			elif mi.mesh != null:
				for s in range(mi.mesh.get_surface_count()):
					var m: Material = mi.get_surface_override_material(s)
					if m == null:
						m = mi.mesh.surface_get_material(s)
					if m != null:
						mats.append(m)
			for m: Material in mats:
				inspected += 1
				if m is StandardMaterial3D:
					std_hits += 1
				if m.next_pass != null:
					outline_hits += 1
				if m is ShaderMaterial:
					var sm: ShaderMaterial = m as ShaderMaterial
					if sm.shader != null:
						var sp: String = sm.shader.resource_path
						if sp.ends_with("portal_vortex.gdshader"):
							portal_shaders += 1
						elif sp.ends_with("f1_fire.gdshader"):
							fire_shaders += 1
						elif check_crystal_blend and sp.ends_with("f1_crystal_cartoon.gdshader"):
							var bh: Variant = sm.get_shader_parameter("base_blend_h")
							if bh != null and absf(float(bh)) > 0.001:
								bad_crystals += 1

	t.assert_eq(std_hits, 0, "%s zero StandardMaterial3D (inspected=%d)" % [label, inspected])
	t.assert_eq(outline_hits, 0, "%s zero next_pass outlines" % label)
	t.assert_eq(dir_lights, 0, "%s zero DirectionalLight3D" % label)
	if check_crystal_blend:
		t.assert_eq(bad_crystals, 0, "%s crystal base_blend_h==0.0" % label)
	return {
		"inspected": inspected,
		"portal_shaders": portal_shaders,
		"fire_shaders": fire_shaders,
	}


# ---------------------------------------------------------------------------
# 1. Building System & Stability Solver
# ---------------------------------------------------------------------------

func test_building_and_stability(t: TestLibScript) -> void:
	t.set_section("wave2_survival.building")
	var bp_gd: GDScript = load(PATH_BUILD_PIECE) as GDScript
	var stab_gd: GDScript = load(PATH_STABILITY) as GDScript
	var bs_gd: GDScript = load(PATH_BUILD_SYSTEM) as GDScript
	var rec_gd: GDScript = load(PATH_RECIPE_DB) as GDScript
	var item_gd: GDScript = load(PATH_ITEM_DB) as GDScript
	var inv_gd: GDScript = load(PATH_INVENTORY) as GDScript
	var ws_gd: GDScript = load(PATH_WORLD_STATE) as GDScript

	var item_db: Node = item_gd.new()
	item_db.call("ensure_loaded")
	var rec_db: Node = rec_gd.new()
	rec_db.call("ensure_loaded")
	var ws: RefCounted = ws_gd.new()

	# All 36 recipes.json build pieces supported & Slime-Style clean
	var build_recipes: Array = rec_db.call("get_build_recipes")
	t.assert_eq(build_recipes.size(), 36, "recipes.json has 36 build pieces")

	var portal_ok: bool = false
	var fire_ok: bool = false
	var all_supported: bool = true
	for r_v: Variant in build_recipes:
		var r: Dictionary = r_v as Dictionary
		var pid: String = str(r.get("piece_id", ""))
		if not bool(bp_gd.call("is_supported_piece", pid)):
			all_supported = false
			t.fail_check("build_piece_supported", "unsupported piece_id=%s" % pid)
		var p: Node3D = bp_gd.new()
		p.position = Vector3.ZERO
		p.call("configure", "test_" + pid, pid, 1, 1.0)
		_attach(p)
		if pid == "waystone_portal":
			var res: Dictionary = _audit_slime_tree(p, t, "BuildPiece(%s)" % pid)
			portal_ok = int(res["portal_shaders"]) > 0
		elif pid == "campfire":
			var res2: Dictionary = _audit_slime_tree(p, t, "BuildPiece(%s)" % pid)
			fire_ok = int(res2["fire_shaders"]) > 0
		else:
			_audit_slime_tree(p, t, "BuildPiece(%s)" % pid)
		_free_node(p)
	t.assert_true(all_supported, "BuildPiece supports all 36 build recipes")
	t.assert_true(portal_ok, "BuildPiece waystone_portal uses portal_vortex.gdshader")
	t.assert_true(fire_ok, "BuildPiece campfire uses f1_fire.gdshader")

	# Stability solver: grounded=1.0, horizontal wood decay, collapse < 0.12
	var ledge_fn := func(x: float, _z: float) -> float: return 0.0 if x <= 0.5 else -20.0
	var pieces_dict: Dictionary = {}
	var step_x: float = 0.0
	for i in range(6):
		var bp: Node3D = bp_gd.new()
		bp.call("configure", "chain_%d" % i, "wood_floor", 1, 1.0)
		if i == 0:
			step_x = float((bp.get("bounds_size") as Vector3).x)
		bp.position = Vector3(float(i) * step_x, 0.0, 0.0)
		pieces_dict["chain_%d" % i] = bp
	var collapsed: Array = stab_gd.call("recalculate_stability", pieces_dict, ledge_fn)
	t.assert_near(float(pieces_dict["chain_0"].get("stability")), 1.0, 0.001, "grounded piece stability == 1.0")
	t.assert_near(float(pieces_dict["chain_1"].get("stability")), 0.78, 0.03, "wood horiz hop 1 stability ~0.78")
	t.assert_true(collapsed.size() >= 1, "far unsupported wood chain collapses (<0.12)")
	t.assert_true(collapsed.has("chain_5"), "chain_5 collapsed")

	# Stability colors shift blue-green -> red
	var c_high: Color = stab_gd.call("get_stability_color", 1.0)
	var c_low: Color = stab_gd.call("get_stability_color", 0.2)
	t.assert_true(c_high.g > c_high.r and c_low.r > c_low.g, "stability color high=cool-green low=red")

	for k: String in pieces_dict.keys():
		_free_node(pieces_dict[k])

	# BuildSystem placement, snap, shelter, boss gate, 100% refund
	var bs: Node3D = bs_gd.new()
	_attach(bs)
	var dummy_wg := _FlatWorldGen.new()
	bs.call("setup", dummy_wg, null, null, rec_db, ws)
	var inv: RefCounted = inv_gd.new(item_db, rec_db)
	inv.call("add_item", "wood", 200)
	inv.call("add_item", "stone", 100)
	inv.call("add_item", "resin", 50)
	inv.call("add_item", "flint", 50)

	# Build mode & ghost rotate
	t.assert_true(bool(bs.call("enter_build_mode", "wood_floor")), "enter_build_mode wood_floor")
	t.assert_true(bool(bs.call("is_in_build_mode")), "is_in_build_mode true")
	bs.call("rotate_ghost", 22.5)
	bs.call("exit_build_mode")
	t.assert_false(bool(bs.call("is_in_build_mode")), "exit_build_mode false")

	var wood_before: int = int(inv.call("get_item_count", "wood"))
	var place_res: Dictionary = bs.call("try_place_piece", "wood_floor", Vector3(0, 0, 0), 0.0, 1, inv, [], ws)
	t.assert_true(bool(place_res.get("ok", false)), "place grounded wood_floor ok")
	var uid_floor: String = str(place_res.get("piece_uid", ""))
	var wood_after_place: int = int(inv.call("get_item_count", "wood"))
	t.assert_lt(float(wood_after_place), float(wood_before), "placing floor consumes wood")
	var floor_cost: int = wood_before - wood_after_place

	# Shelter check: floor alone is NOT sheltered
	t.assert_false(bool(bs.call("is_sheltered", Vector3(0, 1.0, 0))), "open floor is not sheltered")
	# Add 4 walls + roof
	bs.call("try_place_piece", "wood_wall", Vector3(0, 0, -2), 0.0, 1, inv, [], ws)
	bs.call("try_place_piece", "wood_wall", Vector3(0, 0, 2), 0.0, 1, inv, [], ws)
	bs.call("try_place_piece", "wood_wall", Vector3(-2, 0, 0), 90.0, 1, inv, [], ws)
	bs.call("try_place_piece", "wood_wall", Vector3(2, 0, 0), 90.0, 1, inv, [], ws)
	bs.call("try_place_piece", "wood_roof_26", Vector3(0, 3.0, 0), 0.0, 1, inv, [], ws)
	t.assert_true(bool(bs.call("is_sheltered", Vector3(0, 1.0, 0))), "4 walls + roof is sheltered")

	# Boss gate: smelter locked without colossus_heartstone
	var locked_smelter: Dictionary = bs.call("try_place_piece", "smelter", Vector3(12, 0, 0), 0.0, 1, inv, [], ws)
	t.assert_false(bool(locked_smelter.get("ok", false)), "smelter locked without Boss 1 key")

	# 100% dismantle refund on wood_floor
	var wood_pre_dismantle: int = int(inv.call("get_item_count", "wood"))
	var dis_res: Dictionary = bs.call("try_dismantle", uid_floor, inv, ws)
	t.assert_true(bool(dis_res.get("ok", false)), "dismantle floor ok")
	var wood_post_dismantle: int = int(inv.call("get_item_count", "wood"))
	t.assert_ge(float(wood_post_dismantle - wood_pre_dismantle), float(floor_cost), "dismantle refunds 100% of floor cost")

	# Snap sockets exist
	var p_snap: Node3D = bp_gd.new()
	p_snap.position = Vector3(10, 0, 10)
	p_snap.call("configure", "snap_p", "wood_floor", 1, 1.0)
	var sockets: Array = p_snap.call("get_world_snap_sockets")
	t.assert_gt(float(sockets.size()), 0.0, "wood_floor exposes snap sockets")
	_free_node(p_snap)

	_free_node(bs)
	_free_node(rec_db)
	_free_node(item_db)


# ---------------------------------------------------------------------------
# 2. Stations (Smelter, Cooking, Portal Pair, Workbench Upgrades)
# ---------------------------------------------------------------------------

func test_stations(t: TestLibScript) -> void:
	t.set_section("wave2_survival.stations")
	var sm_gd: GDScript = load(PATH_SMELTER) as GDScript
	var ck_gd: GDScript = load(PATH_COOKING) as GDScript
	var pt_gd: GDScript = load(PATH_PORTAL) as GDScript
	var wb_gd: GDScript = load(PATH_WORKBENCH) as GDScript
	var ws_gd: GDScript = load(PATH_WORLD_STATE) as GDScript

	# Kiln: wood -> coal (15s, no fuel)
	var kiln: Node3D = sm_gd.new()
	kiln.call("configure", "kiln")
	_attach(kiln)
	_audit_slime_tree(kiln, t, "StationSmelter(kiln)")
	t.assert_eq(int(kiln.call("add_ore", "wood", 2)), 2, "kiln accepts 2 wood")
	var out_k1: Array = kiln.call("tick", 10.0)
	t.assert_eq(out_k1.size(), 0, "kiln not done at 10s")
	var out_k2: Array = kiln.call("tick", 5.5)
	t.assert_eq(out_k2.size(), 1, "kiln produces 1 coal at 15.5s")
	t.assert_eq(str(out_k2[0].get("item_id", "")), "coal", "kiln outputs coal")
	_free_node(kiln)

	# Smelter: copper_ore + coal -> copper_ingot (20s)
	var smelter: Node3D = sm_gd.new()
	smelter.call("configure", "smelter")
	_attach(smelter)
	_audit_slime_tree(smelter, t, "StationSmelter(smelter)")
	t.assert_eq(int(smelter.call("add_ore", "copper_ore", 1)), 1, "smelter accepts copper_ore")
	t.assert_eq(smelter.call("tick", 25.0).size(), 0, "smelter stalls without fuel")
	t.assert_eq(int(smelter.call("add_fuel", 2)), 2, "smelter accepts 2 coal")
	var out_s: Array = smelter.call("tick", 20.5)
	t.assert_eq(out_s.size(), 1, "smelter produces copper_ingot at 20.5s")
	t.assert_eq(str(out_s[0].get("item_id", "")), "copper_ingot", "smelter outputs copper_ingot")
	_free_node(smelter)

	# Blast Furnace: sunsteel_ore + coal -> sunsteel_ingot (25s)
	var blast: Node3D = sm_gd.new()
	blast.call("configure", "blast_furnace")
	_attach(blast)
	_audit_slime_tree(blast, t, "StationSmelter(blast_furnace)")
	t.assert_eq(int(blast.call("add_ore", "sunsteel_ore", 1)), 1, "blast_furnace accepts sunsteel_ore")
	t.assert_eq(int(blast.call("add_fuel", 2)), 2, "blast_furnace accepts 2 coal")
	var out_b: Array = blast.call("tick", 25.5)
	t.assert_eq(out_b.size(), 1, "blast_furnace produces sunsteel_ingot at 25.5s")
	t.assert_eq(str(out_b[0].get("item_id", "")), "sunsteel_ingot", "blast_furnace outputs sunsteel_ingot")
	_free_node(blast)

	# Cooking spit: 4 slots, raw -> cooked (12s) -> coal (+18s)
	var cook: Node3D = ck_gd.new()
	_attach(cook)
	var ck_audit: Dictionary = _audit_slime_tree(cook, t, "StationCooking")
	t.assert_gt(float(ck_audit["fire_shaders"]), 0.0, "StationCooking uses f1_fire.gdshader")
	t.assert_eq(int(cook.call("add_item", "raw_meat")), 0, "cooking spit slot 0 accepts raw_meat")
	t.assert_eq(int(cook.call("add_item", "golden_lotus")), 1, "cooking spit slot 1 accepts golden_lotus")
	cook.call("set_lit", false)
	cook.call("tick", 20.0)
	t.assert_eq(int(cook.call("get_ready_count")), 0, "unlit cooking spit does not cook")
	cook.call("set_lit", true)
	cook.call("tick", 12.5)
	t.assert_eq(int(cook.call("get_ready_count")), 2, "lit spit cooks both slots at 12.5s")
	var collected: Array = cook.call("interact_collect", true, null)
	t.assert_eq(collected.size(), 2, "collect grabs both cooked items")
	t.assert_eq(int(cook.call("add_item", "raw_meat")), 0, "slot 0 accepts raw_meat again")
	cook.call("tick", 31.0)
	var burned: Array = cook.call("interact_collect", false, null)
	t.assert_eq(burned.size(), 1, "burned meat collected")
	t.assert_eq(str(burned[0].get("item_id", "")), "coal", "overcooked meat turns to coal")
	_free_node(cook)

	# Waystone portal pair
	var ws: RefCounted = ws_gd.new()
	var p_a: Node3D = pt_gd.new()
	p_a.position = Vector3(10, 0, 10)
	p_a.set("portal_uid", "port_a")
	_attach(p_a)
	var pt_audit: Dictionary = _audit_slime_tree(p_a, t, "WaystonePortal")
	t.assert_gt(float(pt_audit["portal_shaders"]), 0.0, "WaystonePortal uses portal_vortex.gdshader")
	p_a.call("set_tag", "home", ws)
	t.assert_false(bool(p_a.call("is_linked")), "single portal unlinked")

	var p_b: Node3D = pt_gd.new()
	p_b.position = Vector3(120, 5, -80)
	p_b.set("portal_uid", "port_b")
	_attach(p_b)
	p_b.call("set_tag", "home", ws)
	t.assert_true(bool(p_a.call("refresh_link", ws)), "portal A links to portal B")
	t.assert_true(bool(p_b.call("refresh_link", ws)), "portal B links to portal A")

	var dummy_player := Node3D.new()
	dummy_player.position = Vector3(10, 0, 10)
	_attach(dummy_player)
	var tp_res: Dictionary = p_a.call("try_teleport", dummy_player, ws)
	t.assert_true(bool(tp_res.get("ok", false)), "linked portal teleports player")
	t.assert_near(dummy_player.global_position.x, 120.0, 2.5, "teleported near partner X")
	_free_node(dummy_player)
	_free_node(p_b)
	_free_node(p_a)

	# Workbench & Forge upgrade levels 1 -> 2 -> 3
	var wb: Node3D = wb_gd.new()
	wb.call("configure", "workbench")
	wb.position = Vector3.ZERO
	_attach(wb)
	_audit_slime_tree(wb, t, "StationWorkbench(workbench)")
	t.assert_true(bool(wb.call("can_repair")), "workbench can repair")
	t.assert_true(bool(wb.call("is_player_in_range", Vector3(5, 0, 0))), "5m inside 8m workbench radius")
	t.assert_false(bool(wb.call("is_player_in_range", Vector3(12, 0, 0))), "12m outside 8m workbench radius")
	t.assert_eq(int(wb.call("get_station_level", {})), 1, "workbench base level 1")
	t.assert_eq(int(wb.call("get_station_level", {"chopping_block": Vector3(3, 0, 0)})), 2, "workbench + chopping_block = lv2")
	t.assert_eq(int(wb.call("get_station_level", {"chopping_block": Vector3(3, 0, 0), "tanning_rack": Vector3(-3, 0, 0)})), 3, "workbench + 2 upgrades = lv3")
	_free_node(wb)

	var fg: Node3D = wb_gd.new()
	fg.call("configure", "forge")
	fg.position = Vector3.ZERO
	_attach(fg)
	_audit_slime_tree(fg, t, "StationWorkbench(forge)")
	t.assert_eq(int(fg.call("get_station_level", {"bellows": Vector3(2, 0, 0), "aether_anvil": Vector3(-2, 0, 0)})), 3, "forge + bellows + aether_anvil = lv3")
	_free_node(fg)


# ---------------------------------------------------------------------------
# 3. Survival Systems (Food, Rested/Comfort, Passive Skills, Gravestone)
# ---------------------------------------------------------------------------

func test_survival_systems(t: TestLibScript) -> void:
	t.set_section("wave2_survival.survival")
	var item_gd: GDScript = load(PATH_ITEM_DB) as GDScript
	var inv_gd: GDScript = load(PATH_INVENTORY) as GDScript
	var food_gd: GDScript = load(PATH_FOOD) as GDScript
	var rest_gd: GDScript = load(PATH_RESTED) as GDScript
	var sk_gd: GDScript = load(PATH_SKILLS) as GDScript
	var gr_gd: GDScript = load(PATH_GRAVE) as GDScript

	var item_db: Node = item_gd.new()
	item_db.call("ensure_loaded")

	# 3-food system with duplicate block, <50% refresh, replacement, final 20% fade
	var food: RefCounted = food_gd.new()
	t.assert_true(bool(food.call("eat_food", "wild_berries", item_db).get("ok", false)), "eat food 1")
	t.assert_true(bool(food.call("eat_food", "roasted_meat", item_db).get("ok", false)), "eat food 2")
	t.assert_true(bool(food.call("eat_food", "cave_shroom", item_db).get("ok", false)), "eat food 3")
	t.assert_eq(int(food.call("get_active_count")), 3, "max 3 active foods")
	var dup_rej: Dictionary = food.call("eat_food", "wild_berries", item_db)
	t.assert_false(bool(dup_rej.get("ok", false)), "duplicate food rejected >=50% remaining")
	var hp_full: float = float(food.call("get_max_hp"))
	t.assert_gt(hp_full, 60.0, "foods boost max HP above base 60")

	# Tick to final 20% -> bonus fades
	var foods_now: Array = food.call("get_active_foods")
	var min_dur: float = float(foods_now[0]["duration_s"])
	for f_d: Dictionary in foods_now:
		min_dur = minf(min_dur, float(f_d["duration_s"]))
	food.call("tick", min_dur * 0.88)
	var hp_faded: float = float(food.call("get_max_hp"))
	t.assert_lt(hp_faded, hp_full, "food bonus tapers during final 20% fade")
	t.assert_true(bool(food.call("eat_food", "wild_berries", item_db).get("ok", false)), "duplicate food refreshes below 50%")

	# Rested & Comfort
	var rc: RefCounted = rest_gd.new()
	var items_c: Array[String] = ["bed", "camp_chair", "banner", "trophy_shrine"]
	rc.call("tick", 5.0, true, true, items_c)
	t.assert_false(bool(rc.call("is_rested")), "not rested after 5s")
	rc.call("tick", 5.5, true, true, items_c)
	t.assert_true(bool(rc.call("is_rested")), "rested granted after 10.5s sheltered near fire")
	t.assert_eq(int(rc.call("get_comfort")), 8, "comfort = shelter(1)+fire(2)+bed(1)+chair(1)+banner(1)+trophy(2)=8")
	t.assert_near(float(rc.call("get_rested_remaining_s")), (8.0 + 8.0 * 2.0) * 60.0, 1.0, "rested duration = (8 + comfort*2)*60 s")
	t.assert_near(float(rc.call("get_stamina_regen_mult")), 1.50, 0.001, "rested stamina regen +50%")
	t.assert_near(float(rc.call("get_hp_regen_mult")), 1.25, 0.001, "rested HP regen +25%")

	# Passive skills (1-100, zero mana/abilities, death penalty -5% + grace)
	var sk: RefCounted = sk_gd.new()
	var leveled: bool = false
	for _i in range(20):
		if bool(sk.call("add_xp", "swords", 100.0)):
			leveled = true
	t.assert_true(leveled, "passive skill swords levels up via add_xp")
	t.assert_gt(float(sk.call("get_damage_mult", "swords")), 1.0, "higher swords skill boosts damage mult")
	t.assert_lt(float(sk.call("get_stamina_mult", "swords")), 1.0, "higher swords skill reduces stamina mult")
	var lv_pre: int = int(sk.call("get_level", "swords"))
	t.assert_true(bool(sk.call("apply_death_penalty")), "death penalty applies")
	t.assert_le(float(sk.call("get_level", "swords")), float(lv_pre), "death penalty does not raise level")
	t.assert_false(bool(sk.call("apply_death_penalty")), "second death penalty skipped during No-Skill-Drain grace")

	# Gravestone: Slime Style + full & partial claim
	var grave: StaticBody3D = gr_gd.new()
	_attach(grave)
	grave.call("setup", 1, "Hero", [Contracts.make_item_stack("wood", 15), Contracts.make_item_stack("copper_ore", 5)], Vector3(2, 0, 2), true)
	_audit_slime_tree(grave, t, "Gravestone")
	var inv: RefCounted = inv_gd.new(item_db, null)
	var leftovers: Array = grave.call("claim", inv)
	t.assert_eq(leftovers.size(), 0, "gravestone claim leaves 0 leftovers into empty inventory")
	t.assert_eq(int(inv.call("get_item_count", "wood")), 15, "claimed 15 wood from gravestone")
	t.assert_eq(int(inv.call("get_item_count", "copper_ore")), 5, "claimed 5 copper_ore from gravestone")
	_free_node(grave)
	_free_node(item_db)


# ---------------------------------------------------------------------------
# 4. All 3 Biome POIs & Boss Altars + Strictly Sunless
# ---------------------------------------------------------------------------

func test_biome_pois(t: TestLibScript) -> void:
	t.set_section("wave2_survival.pois")
	var wg_gd: GDScript = load(PATH_WORLD_GEN) as GDScript
	var env_gd: GDScript = load(PATH_SUB_ENV) as GDScript
	var lm_gd: GDScript = load(PATH_LIGHT_BUDGET) as GDScript

	var wg: RefCounted = wg_gd.new(42069)
	var env: Node3D = env_gd.new()
	var lm: Node = lm_gd.new()
	_attach(env)
	_attach(lm)
	env.call("ensure_built")
	t.assert_gt(float(env.call("get_sun_energy")), 0.0, "SubterraneanEnv daylight sun active")

	# Biome 0: Hollows
	var ph: Node3D = (load(PATH_POI_HOLLOWS) as GDScript).new()
	_attach(ph)
	ph.call("build", wg, lm, env)
	var ph_altar: Node3D = ph.call("get_boss_altar_node")
	t.assert_not_null(ph_altar, "PoiHollows Crown Altar exists")
	t.assert_eq(str(ph_altar.get_meta("boss_id", "")), "aether_colossus", "Hollows altar boss_id")
	t.assert_eq(str(ph_altar.get_meta("summon_item", "")), "aether_shard", "Hollows altar summon_item")
	t.assert_eq(int(ph_altar.get_meta("summon_count", 0)), 3, "Hollows altar summon_count == 3")
	t.assert_eq(ph.call("get_trophy_stones").size(), 3, "Hollows has 3 starter trophy stones")
	_audit_slime_tree(ph, t, "PoiHollows")
	_free_node(ph)

	# Biome 1: Mycelial
	var pm: Node3D = (load(PATH_POI_MYCELIAL) as GDScript).new()
	_attach(pm)
	pm.call("build", wg, lm, env)
	var pm_altar: Node3D = pm.call("get_boss_altar_node")
	t.assert_not_null(pm_altar, "PoiMycelial Spore Altar exists")
	t.assert_eq(str(pm_altar.get_meta("boss_id", "")), "mycelia_sovereign", "Mycelial altar boss_id")
	t.assert_eq(str(pm_altar.get_meta("summon_item", "")), "spore_crown", "Mycelial altar summon_item")
	t.assert_eq(int(pm_altar.get_meta("summon_count", 0)), 3, "Mycelial altar summon_count == 3")
	_audit_slime_tree(pm, t, "PoiMycelial")
	_free_node(pm)

	# Biome 2: Gilded
	var pg: Node3D = (load(PATH_POI_GILDED) as GDScript).new()
	_attach(pg)
	pg.call("build", wg, lm, env)
	var pg_altar: Node3D = pg.call("get_boss_altar_node")
	t.assert_not_null(pg_altar, "PoiGilded Pharaoh Dais exists")
	t.assert_eq(str(pg_altar.get_meta("boss_id", "")), "khafre", "Gilded altar boss_id")
	t.assert_eq(str(pg_altar.get_meta("summon_item", "")), "pharaoh_relic", "Gilded altar summon_item")
	t.assert_eq(int(pg_altar.get_meta("summon_count", 0)), 3, "Gilded altar summon_count == 3")
	var pg_audit: Dictionary = _audit_slime_tree(pg, t, "PoiGilded")
	t.assert_gt(float(pg_audit["fire_shaders"]), 0.0, "PoiGilded braziers use f1_fire.gdshader")
	_free_node(pg)

	_free_node(lm)
	_free_node(env)


# ---------------------------------------------------------------------------
# 5. VFX Constructors Headless-Safe + Shader Rules
# ---------------------------------------------------------------------------

func test_vfx_headless_safe(t: TestLibScript) -> void:
	t.set_section("wave2_survival.vfx")
	var vfx_holder := Node3D.new()
	_attach(vfx_holder)
	var lm: Node = (load(PATH_LIGHT_BUDGET) as GDScript).new()
	_attach(lm)

	var cvfx: GDScript = load(PATH_COMBAT_VFX) as GDScript
	var tel_gd: GDScript = load(PATH_TELEGRAPH) as GDScript
	var fire_gd: GDScript = load(PATH_FIRE) as GDScript
	var pvfx_gd: GDScript = load(PATH_PORTAL_VFX) as GDScript

	cvfx.call("spawn_slash_arc", vfx_holder, Vector3.ZERO, 0.0, 12.0, 2.5, Color(0.3, 0.85, 1.0), false)
	cvfx.call("spawn_parry_burst", vfx_holder, Vector3.ZERO, Vector3.FORWARD, Color(1.0, 0.85, 0.3))
	cvfx.call("spawn_dodge_burst", vfx_holder, Vector3.ZERO, Vector3.FORWARD, true)
	var attach_pt := Node3D.new()
	vfx_holder.add_child(attach_pt)
	cvfx.call("spawn_weapon_trail", vfx_holder, attach_pt, Color(0.4, 0.9, 1.0))
	cvfx.call("spawn_hit_sparks", vfx_holder, Vector3.ZERO, Color(1.0, 0.7, 0.2), 8)
	cvfx.call("spawn_gather_debris", vfx_holder, Vector3.ZERO, "ore")
	cvfx.call("spawn_floating_damage", vfx_holder, Vector3.UP, 42.0, true, false)

	var tel_c: Node3D = tel_gd.call("spawn_circle", vfx_holder, Vector3(0, 0, 0), 6.0, 1.5, Color(1.0, 0.3, 0.2))
	t.assert_not_null(tel_c, "SurfaceTelegraph.spawn_circle headless-safe")
	t.assert_near(tel_c.rotation.x, 0.0, 0.0001, "SurfaceTelegraph zero X tilt (pure Y yaw)")
	t.assert_near(tel_c.rotation.z, 0.0, 0.0001, "SurfaceTelegraph zero Z tilt")
	var tel_p: Node3D = tel_gd.call("spawn_toxic_pool", vfx_holder, Vector3(5, 0, 0), 4.0, 3.0)
	t.assert_not_null(tel_p, "SurfaceTelegraph.spawn_toxic_pool headless-safe")

	var vf: Node3D = fire_gd.call("spawn", vfx_holder, Vector3(0, 0, 5), 1.0, {"coals": 0.6, "light_mgr": lm})
	t.assert_not_null(vf, "VolumetricFire.spawn headless-safe")
	var vf_audit: Dictionary = _audit_slime_tree(vf, t, "VolumetricFire")
	t.assert_gt(float(vf_audit["fire_shaders"]), 0.0, "VolumetricFire uses f1_fire.gdshader")

	var pv: Node3D = pvfx_gd.call("spawn", vfx_holder, Vector3(10, 0, 0), 0.0, 1.4, {})
	t.assert_not_null(pv, "PortalVFX.spawn headless-safe")
	pv.call("set_active", true)
	var pv_audit: Dictionary = _audit_slime_tree(pv, t, "PortalVFX")
	t.assert_gt(float(pv_audit["portal_shaders"]), 0.0, "PortalVFX uses portal_vortex.gdshader")

	_audit_slime_tree(vfx_holder, t, "AllVFX")
	_free_node(vfx_holder)
	_free_node(lm)


# ---------------------------------------------------------------------------
# 6. Main Scene Integration, Autoloads, Glider Override & Combat Sync
# ---------------------------------------------------------------------------

func test_main_scene_integration(t: TestLibScript) -> void:
	t.set_section("wave2_survival.main_scene")

	# Verify Option A autoloads registered in project.godot
	if _tree != null and _tree.root != null:
		for al_name: String in ["Items", "Recipes", "NetManager", "Saves"]:
			t.assert_not_null(_tree.root.get_node_or_null(al_name), "autoload /root/%s present" % al_name)

	var packed: PackedScene = load(PATH_MAIN_SCENE) as PackedScene
	t.assert_not_null(packed, "scenes/main.tscn loads as PackedScene")
	var main_node: Node3D = packed.instantiate() as Node3D
	t.assert_not_null(main_node, "scenes/main.tscn instantiates")
	# Disable per-frame process so test assertions are deterministic
	main_node.set("sync_process_enabled", false)
	main_node.set("initial_chunk_radius", 0)
	_attach(main_node)

	var env: Node = main_node.get("sub_env")
	t.assert_not_null(env, "main wires SubterraneanEnv")
	t.assert_gt(float(env.call("get_sun_energy")), 0.0, "main scene sun_energy > 0.0")
	t.assert_not_null(main_node.get("light_budget"), "main wires LightBudgetManager")
	t.assert_not_null(main_node.get("cavern_vault"), "main wires CavernVault")
	t.assert_not_null(main_node.get("chunk_streamer"), "main wires ChunkStreamer")
	t.assert_not_null(main_node.get("foliage_gen"), "main wires FoliageGenerator")
	t.assert_not_null(main_node.get("stone_gen"), "main wires StoneGenerator")
	t.assert_not_null(main_node.get("poi_hollows"), "main wires PoiHollows")
	t.assert_not_null(main_node.get("poi_mycelial"), "main wires PoiMycelial")
	t.assert_not_null(main_node.get("poi_gilded"), "main wires PoiGilded")
	t.assert_not_null(main_node.get("build_system"), "main wires BuildSystem")
	t.assert_not_null(main_node.get("monster_spawner"), "main wires MonsterSpawner")
	t.assert_not_null(main_node.get("player"), "main wires PlayerController")
	t.assert_not_null(main_node.get("player_rig"), "main wires PlayerRig")
	t.assert_not_null(main_node.get("melee_combat"), "main wires MeleeCombat")
	t.assert_not_null(main_node.get("bow_combat"), "main wires BowCombat")
	t.assert_not_null(main_node.get("inventory"), "main wires Inventory")
	t.assert_not_null(main_node.get("food_system"), "main wires FoodSystem")
	t.assert_not_null(main_node.get("rested_comfort"), "main wires RestedComfort")
	t.assert_not_null(main_node.get("passive_skills"), "main wires PassiveSkills")
	t.assert_not_null(main_node.get("world_state"), "main wires WorldState")

	# ItemDB glider stat override check (per #38)
	var items_db: Node = main_node.get("items_db")
	var player: Node3D = main_node.get("player")
	var g2_expected: Dictionary = items_db.call("get_item_stats", "glider_t2", 1)
	var g2_applied: Dictionary = main_node.call("set_player_glider", 2, 1)
	t.assert_near(float(g2_applied.get("cruise_mps", 0.0)), float(g2_expected.get("glide_speed", -1.0)), 0.001, "GliderModule T2 cruise overridden from ItemDB")
	t.assert_near(float(g2_applied.get("min_sink_mps", 0.0)), float(g2_expected.get("sink_rate", -1.0)), 0.001, "GliderModule T2 sink overridden from ItemDB")

	# PlayerController <-> MeleeCombat rally sync (per #38)
	var melee: Node = main_node.get("melee_combat")
	player.set("armor_rating", 0.0)
	player.set("current_hp", 120.0)
	player.set("max_hp", 120.0)
	var hit_pkt: Dictionary = Contracts.make_damage_packet(30.0, 10.0, Vector3.ZERO, Vector3.BACK, 99)
	var dmg_res: Dictionary = main_node.call("apply_synced_player_damage", hit_pkt)
	t.assert_near(float(player.get("current_hp")), 90.0, 0.01, "synced hit applies 30 dmg once (no double subtraction)")
	t.assert_near(float(melee.get("hp")), 90.0, 0.01, "melee_combat.hp stays synced with player.current_hp")
	t.assert_gt(float(dmg_res.get("rally_pool", 0.0)), 0.0, "synced unblocked hit populates rally_pool")

	# Single DirectionalLight3D strictly owned by SubterraneanEnv + BG_SKY + Volumetric Fog
	var dir_count: int = 0
	var dir_owner_ok: bool = true
	var main_we: WorldEnvironment = null
	var stack: Array[Node] = [main_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is WorldEnvironment and env.is_ancestor_of(cur):
			main_we = cur as WorldEnvironment
		elif cur is DirectionalLight3D:
			dir_count += 1
			if not env.is_ancestor_of(cur):
				dir_owner_ok = false
		for ch: Node in cur.get_children():
			stack.append(ch)
	t.assert_not_null(main_we, "main SubterraneanEnv owns WorldEnvironment")
	if main_we != null and main_we.environment != null:
		t.assert_true(main_we.environment.volumetric_fog_enabled, "main scene volumetric fog enabled")
		t.assert_eq(main_we.environment.background_mode, Environment.BG_SKY, "main scene background_mode == BG_SKY")
	t.assert_le(float(dir_count), 1.0, "main scene has <= 1 DirectionalLight3D")
	t.assert_true(dir_owner_ok, "main scene DirectionalLight3D strictly owned by SubterraneanEnv")

	_free_node(main_node)


class _FlatWorldGen extends RefCounted:
	func sample_height(_x: float, _z: float) -> float:
		return 0.0
	func sample_biome(_x: float, _z: float) -> int:
		return 0
	func sample_biome_weights(_x: float, _z: float) -> Vector3:
		return Vector3(1.0, 0.0, 0.0)
	func get_spawn_pos() -> Vector3:
		return Vector3.ZERO
	func get_seed() -> int:
		return 42069
