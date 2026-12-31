extends RefCounted

## Wave 1 comprehensive headless test suite for Abyssal Vale.
## Loads scripts defensively via ResourceLoader.exists() so the harness parses cleanly
## even while parallel workers are landing scripts.

const TestLibScript := preload("res://tests/test_runner_lib.gd")

const PATH_CONTRACTS: String = "res://scripts/core/contracts.gd"
const PATH_ITEM_DB: String = "res://scripts/data/item_db.gd"
const PATH_RECIPE_DB: String = "res://scripts/data/recipe_db.gd"
const PATH_BIOME_MAP: String = "res://scripts/world/biome_map.gd"
const PATH_WORLD_GEN: String = "res://scripts/world/world_gen.gd"
const PATH_SLIME_MAT: String = "res://scripts/art/slime_mat.gd"
const PATH_BIOME_MATS: String = "res://scripts/art/biome_materials.gd"
const PATH_SUB_ENV: String = "res://scripts/world/subterranean_env.gd"
const PATH_LIGHT_BUDGET: String = "res://scripts/world/light_budget_manager.gd"
const PATH_CAVERN_VAULT: String = "res://scripts/world/cavern_vault.gd"
const PATH_CHUNK_STREAMER: String = "res://scripts/world/chunk_streamer.gd"
const PATH_TERRAIN_CHUNK: String = "res://scripts/world/terrain_chunk.gd"
const PATH_FOLIAGE_GEN: String = "res://scripts/world/foliage_generator.gd"
const PATH_HARVEST_TREE: String = "res://scripts/world/harvestable_tree.gd"
const PATH_STONE_GEN: String = "res://scripts/world/stone_generator.gd"
const PATH_ORE_VEIN: String = "res://scripts/world/ore_vein.gd"
const PATH_GLIDER: String = "res://scripts/player/glider_module.gd"
const PATH_PARKOUR: String = "res://scripts/player/parkour_module.gd"
const PATH_MELEE: String = "res://scripts/player/melee_combat.gd"
const PATH_BOW: String = "res://scripts/player/bow_combat.gd"
const PATH_PLAYER_CTRL: String = "res://scripts/player/player_controller.gd"
const PATH_PLAYER_RIG: String = "res://scripts/player/player_rig.gd"
const PATH_REMOTE_PLAYER: String = "res://scripts/player/remote_player.gd"
const PATH_INVENTORY: String = "res://scripts/systems/inventory.gd"
const PATH_WORLD_DROP: String = "res://scripts/systems/world_drop.gd"
const PATH_CHEST: String = "res://scripts/systems/chest_container.gd"
const PATH_WORLD_STATE: String = "res://scripts/core/world_state.gd"
const PATH_SAVE_MGR: String = "res://scripts/core/save_manager.gd"
const PATH_NET_MGR: String = "res://scripts/net/network_manager.gd"
const PATH_WORLD_REP: String = "res://scripts/net/world_replicator.gd"

var _tree: SceneTree = null


func set_tree(tree: SceneTree) -> void:
	_tree = tree


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _load_script(path: String, t: TestLibScript, label: String) -> GDScript:
	if not ResourceLoader.exists(path):
		t.fail_check(label, "missing script: %s" % path)
		return null
	var res: Resource = ResourceLoader.load(path)
	if res == null or not (res is GDScript):
		t.fail_check(label, "failed to load GDScript: %s" % path)
		return null
	var gd: GDScript = res as GDScript
	if not gd.can_instantiate():
		t.fail_check(label, "cannot instantiate script (compile error?): %s" % path)
		return null
	return gd


func _attach_temp(node: Node) -> void:
	if _tree != null and _tree.root != null and node.get_parent() == null:
		_tree.root.add_child(node)


func _free_obj(obj: Variant) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	if obj is Node:
		var n: Node = obj as Node
		var p: Node = n.get_parent()
		if p != null:
			p.remove_child(n)
		n.free()


func _has_prop(obj: Object, prop_name: String) -> bool:
	for p: Dictionary in obj.get_property_list():
		if str(p.get("name", "")) == prop_name:
			return true
	return false


func _audit_no_std_mat_or_outline(root_node: Node, t: TestLibScript, label: String) -> void:
	var stack: Array[Node] = [root_node]
	var std_hits: int = 0
	var outline_hits: int = 0
	var inspected: int = 0
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for child: Node in cur.get_children():
			stack.append(child)
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var mat_override: Material = mi.material_override
			if mat_override != null:
				inspected += 1
				if mat_override is StandardMaterial3D:
					std_hits += 1
				if mat_override.next_pass != null:
					outline_hits += 1
				continue
			var mesh: Mesh = mi.mesh
			if mesh != null:
				for s in range(mesh.get_surface_count()):
					var m: Material = mi.get_surface_override_material(s)
					if m == null:
						m = mesh.surface_get_material(s)
					if m != null:
						inspected += 1
						if m is StandardMaterial3D:
							std_hits += 1
						if m.next_pass != null:
							outline_hits += 1
	t.assert_eq(std_hits, 0, "%s zero StandardMaterial3D (inspected=%d)" % [label, inspected])
	t.assert_eq(outline_hits, 0, "%s zero next_pass outline (inspected=%d)" % [label, inspected])


func _check_shader_mat(mat: Variant, expected_substr: String, t: TestLibScript, label: String) -> void:
	if not t.assert_true(mat is ShaderMaterial, "%s is ShaderMaterial" % label, "got %s" % str(mat)):
		return
	var sm: ShaderMaterial = mat as ShaderMaterial
	t.assert_true(sm.next_pass == null, "%s has no next_pass outline" % label)
	t.assert_not_null(sm.shader, "%s has assigned shader" % label)
	if sm.shader != null:
		t.assert_true(
			sm.shader.resource_path.contains(expected_substr),
			"%s shader matches '%s'" % [label, expected_substr],
			"actual shader path=%s" % sm.shader.resource_path
		)


func _assert_no_forbidden_ability_api(obj: Object, t: TestLibScript, label: String) -> void:
	var forbidden: Array[String] = [
		"mana", "current_mana", "max_mana", "mp", "ultimate", "ult_charge",
		"cast_spell", "use_ability", "skill_cooldowns", "ability_slots",
	]
	for p: Dictionary in obj.get_property_list():
		var pname: String = str(p.get("name", "")).to_lower()
		for bad: String in forbidden:
			if pname == bad:
				t.fail_check("%s no forbidden property" % label, "found '%s'" % pname)
				return
	for m: Dictionary in obj.get_method_list():
		var mname: String = str(m.get("name", "")).to_lower()
		for bad: String in forbidden:
			if mname == bad:
				t.fail_check("%s no forbidden method" % label, "found '%s'" % mname)
				return
	t.pass_check("%s zero mana/ability/ultimate state" % label)


func _rm_dir_recursive(abs_or_user_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_or_user_dir):
		return
	var d: DirAccess = DirAccess.open(abs_or_user_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fname: String = d.get_next()
	while not fname.is_empty():
		if fname != "." and fname != "..":
			var full: String = abs_or_user_dir.path_join(fname)
			if d.current_is_dir():
				_rm_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		fname = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_or_user_dir)


# ---------------------------------------------------------------------------
# 1. Contracts & Data Catalog (Shard 2)
# ---------------------------------------------------------------------------

func test_contracts_and_data(t: TestLibScript) -> void:
	var contracts_gd: GDScript = _load_script(PATH_CONTRACTS, t, "load Contracts")
	if contracts_gd != null:
		var c_const: Dictionary = contracts_gd.get_script_constant_map()
		t.assert_near(float(c_const.get("WORLD_SIZE_M", 0.0)), 2400.0, 0.01, "Contracts WORLD_SIZE_M=2400")
		t.assert_near(float(c_const.get("WORLD_HALF_M", 0.0)), 1200.0, 0.01, "Contracts WORLD_HALF_M=1200")
		t.assert_near(float(c_const.get("CHUNK_SIZE_M", 0.0)), 160.0, 0.01, "Contracts CHUNK_SIZE_M=160")
		t.assert_eq(int(c_const.get("GRID_CHUNKS", 0)), 15, "Contracts GRID_CHUNKS=15")
		t.assert_eq(int(c_const.get("DEFAULT_PORT", 0)), 2456, "Contracts DEFAULT_PORT=2456")
		t.assert_eq(int(c_const.get("MAX_PLAYERS", 0)), 8, "Contracts MAX_PLAYERS=8")
		t.assert_eq(int(c_const.get("MAX_SHADOW_LIGHTS", 0)), 8, "Contracts MAX_SHADOW_LIGHTS=8")
		var boss_keys: Array = c_const.get("BOSS_KEYS", [])
		t.assert_eq(boss_keys.size(), 3, "Contracts BOSS_KEYS has 3 keys")

		var dmg: Dictionary = contracts_gd.call("make_damage_packet", 25.0, 30.0, Vector3.UP, Vector3.FORWARD, 1, 2, 1, true, false)
		t.assert_near(float(dmg.get("amount", 0.0)), 25.0, 0.001, "Contracts.make_damage_packet amount")
		t.assert_eq(int(dmg.get("tool_tier", -1)), 2, "Contracts.make_damage_packet tool_tier")
		t.assert_true(bool(dmg.get("weakpoint", false)), "Contracts.make_damage_packet weakpoint")

		var stk: Dictionary = contracts_gd.call("make_item_stack", "wood", 10, 2, 85.0)
		t.assert_eq(str(stk.get("item_id", "")), "wood", "Contracts.make_item_stack item_id")
		t.assert_eq(int(stk.get("count", 0)), 10, "Contracts.make_item_stack count")
		t.assert_eq(int(stk.get("quality", 0)), 2, "Contracts.make_item_stack quality")

		var bp: Dictionary = contracts_gd.call("make_build_piece_data", "wood_wall", Vector3(1, 2, 3), 90.0, 0.8, 1)
		t.assert_eq(str(bp.get("piece_id", "")), "wood_wall", "Contracts.make_build_piece_data piece_id")
		t.assert_near(float(bp.get("yaw_deg", 0.0)), 90.0, 0.001, "Contracts.make_build_piece_data yaw_deg")
		t.assert_true(str(contracts_gd.call("biome_name", 0)).length() > 0, "Contracts.biome_name non-empty")
		t.assert_true(contracts_gd.call("biome_color", 1) is Color, "Contracts.biome_color returns Color")

	var item_gd: GDScript = _load_script(PATH_ITEM_DB, t, "load ItemDB")
	var recipe_gd: GDScript = _load_script(PATH_RECIPE_DB, t, "load RecipeDB")
	if item_gd == null or recipe_gd == null:
		return

	var item_db: Node = item_gd.new()
	var recipe_db: Node = recipe_gd.new()
	item_db.call("ensure_loaded")
	recipe_db.call("ensure_loaded")

	var item_count: int = int(item_db.call("get_count"))
	t.assert_ge(float(item_count), 115.0, "ItemDB count >= 115 (actual=%d)" % item_count)

	var foods: Array = item_db.call("get_by_category", "food")
	t.assert_ge(float(foods.size()), 15.0, "ItemDB foods >= 15 (actual=%d)" % foods.size())

	for req_id: String in [
		"glider_t1", "glider_t2", "glider_t3",
		"hip_lantern_t1", "hip_lantern_t2", "hip_lantern_t3",
		"flint_pickaxe", "aether_pickaxe", "sunsteel_pickaxe",
		"aether_shard", "spore_crown", "pharaoh_relic",
		"colossus_heartstone", "sovereign_resin_core", "crown_of_khafre",
		"trophy_aether_colossus", "trophy_mycelia_sovereign", "trophy_khafre",
	]:
		t.assert_true(bool(item_db.call("has_item", req_id)), "ItemDB contains '%s'" % req_id)

	t.assert_eq(int(item_db.call("get_tool_tier", "flint_pickaxe")), 1, "flint_pickaxe tier 1")
	t.assert_eq(int(item_db.call("get_tool_tier", "aether_pickaxe")), 2, "aether_pickaxe tier 2")
	t.assert_eq(int(item_db.call("get_tool_tier", "sunsteel_pickaxe")), 3, "sunsteel_pickaxe tier 3")

	var all_ids: Array = item_db.call("get_all_ids")
	var forbidden_item_keys: Array[String] = ["mana_cost", "mana_bonus", "ability_id", "spell_id", "ultimate_id"]
	var bad_item_keys: int = 0
	for id_var: Variant in all_ids:
		var item: Dictionary = item_db.call("get_item", str(id_var))
		for fk: String in forbidden_item_keys:
			if item.has(fk):
				bad_item_keys += 1
	t.assert_eq(bad_item_keys, 0, "ItemDB zero mana/ability/ultimate fields")

	var recipe_count: int = int(recipe_db.call("get_count"))
	t.assert_ge(float(recipe_count), 90.0, "RecipeDB count >= 90 (actual=%d)" % recipe_count)

	var build_recipes: Array = recipe_db.call("get_build_recipes")
	t.assert_ge(float(build_recipes.size()), 26.0, "RecipeDB build pieces >= 26 (actual=%d)" % build_recipes.size())

	var all_recipes: Array = recipe_db.call("get_all_recipes")
	var dangling: Array[String] = []
	for r_var: Variant in all_recipes:
		var rec: Dictionary = r_var as Dictionary
		var rec_id: String = str(rec.get("id", "?"))
		var out_id: String = str(rec.get("output", ""))
		if not out_id.is_empty() and not bool(item_db.call("has_item", out_id)):
			dangling.append("%s:output=%s" % [rec_id, out_id])
		var ings: Variant = rec.get("ingredients", [])
		if ings is Array:
			for ing_var: Variant in (ings as Array):
				var ing_d: Dictionary = ing_var as Dictionary
				var ing_id: String = str(ing_d.get("id", ""))
				if ing_id.is_empty() or not bool(item_db.call("has_item", ing_id)):
					dangling.append("%s:ing=%s" % [rec_id, ing_id])
		var upg: Variant = rec.get("upgrade_ingredients", [])
		if upg is Array:
			for u_var: Variant in (upg as Array):
				var u_d: Dictionary = u_var as Dictionary
				var u_id: String = str(u_d.get("id", ""))
				if u_id.is_empty() or not bool(item_db.call("has_item", u_id)):
					dangling.append("%s:upg=%s" % [rec_id, u_id])
	t.assert_eq(dangling.size(), 0, "RecipeDB zero dangling item IDs (bad=%s)" % str(dangling))

	# Verify boss-key tier gating on aether_pickaxe (Boss 1) and sunsteel_pickaxe (Boss 2)
	var aether_recs: Array = recipe_db.call("get_recipes_for_output", "aether_pickaxe")
	if t.assert_gt(float(aether_recs.size()), 0.0, "aether_pickaxe has recipe"):
		var ar: Dictionary = aether_recs[0]
		var ar_id: String = str(ar.get("id", ""))
		var ar_station: String = str(ar.get("station", "hand"))
		var ar_lvl: int = int(ar.get("station_level", 0))
		var ar_inv: Dictionary = {}
		for ing: Variant in (ar.get("ingredients", []) as Array):
			ar_inv[str((ing as Dictionary)["id"])] = int((ing as Dictionary)["count"]) + 5
		t.assert_false(
			bool(recipe_db.call("can_craft", ar_id, ar_inv, ar_station, ar_lvl, [])),
			"aether_pickaxe blocked without colossus_heartstone"
		)
		t.assert_true(
			bool(recipe_db.call("can_craft", ar_id, ar_inv, ar_station, ar_lvl, ["colossus_heartstone"])),
			"aether_pickaxe unlocked with colossus_heartstone"
		)

	var sun_recs: Array = recipe_db.call("get_recipes_for_output", "sunsteel_pickaxe")
	if t.assert_gt(float(sun_recs.size()), 0.0, "sunsteel_pickaxe has recipe"):
		var sr: Dictionary = sun_recs[0]
		var sr_id: String = str(sr.get("id", ""))
		var sr_station: String = str(sr.get("station", "hand"))
		var sr_lvl: int = int(sr.get("station_level", 0))
		var sr_inv: Dictionary = {}
		for ing: Variant in (sr.get("ingredients", []) as Array):
			sr_inv[str((ing as Dictionary)["id"])] = int((ing as Dictionary)["count"]) + 5
		t.assert_false(
			bool(recipe_db.call("can_craft", sr_id, sr_inv, sr_station, sr_lvl, ["colossus_heartstone"])),
			"sunsteel_pickaxe blocked without sovereign_resin_core"
		)
		t.assert_true(
			bool(recipe_db.call("can_craft", sr_id, sr_inv, sr_station, sr_lvl, ["colossus_heartstone", "sovereign_resin_core"])),
			"sunsteel_pickaxe unlocked with sovereign_resin_core"
		)

	var g2_recs: Array = recipe_db.call("get_recipes_for_output", "glider_t2")
	t.assert_gt(float(g2_recs.size()), 0.0, "glider_t2 has recipe")
	var g3_recs: Array = recipe_db.call("get_recipes_for_output", "glider_t3")
	t.assert_gt(float(g3_recs.size()), 0.0, "glider_t3 has recipe")

	_free_obj(item_db)
	_free_obj(recipe_db)


# ---------------------------------------------------------------------------
# 2. WorldGen & BiomeMap (Shard 0)
# ---------------------------------------------------------------------------

func test_world_gen_biomes(t: TestLibScript) -> void:
	var bm_gd: GDScript = _load_script(PATH_BIOME_MAP, t, "load BiomeMap")
	var wg_gd: GDScript = _load_script(PATH_WORLD_GEN, t, "load WorldGen")
	if bm_gd == null or wg_gd == null:
		return

	var wg_a: RefCounted = wg_gd.new(42069)
	var wg_b: RefCounted = wg_gd.new(42069)
	var wg_c: RefCounted = wg_gd.new(99999)
	var bm: RefCounted = bm_gd.new(42069)

	# Determinism across repeated seed vs variation on alternate seed
	var det_ok: bool = true
	var diff_seen: bool = false
	for pt: Vector2 in [
		Vector2(0, 0), Vector2(123, -45), Vector2(-400, -350),
		Vector2(500, 500), Vector2(-780, -210), Vector2(820, 310),
	]:
		var ha: float = float(wg_a.call("sample_height", pt.x, pt.y))
		var hb: float = float(wg_b.call("sample_height", pt.x, pt.y))
		var hc: float = float(wg_c.call("sample_height", pt.x, pt.y))
		if absf(ha - hb) > 0.0001:
			det_ok = false
		if absf(ha - hc) > 0.01:
			diff_seen = true
	t.assert_true(det_ok, "WorldGen deterministic for same seed")
	t.assert_true(diff_seen, "WorldGen varies across different seeds")

	# 17x17 = 289 grid scan: finite heights/normals/weights + all 3 biomes present
	var non_finite: int = 0
	var weight_err: float = 0.0
	var biome_counts: Dictionary = {0: 0, 1: 0, 2: 0}
	for iz in range(17):
		var wz: float = lerpf(-1100.0, 1100.0, float(iz) / 16.0)
		for ix in range(17):
			var wx: float = lerpf(-1100.0, 1100.0, float(ix) / 16.0)
			var h: float = float(wg_a.call("sample_height", wx, wz))
			var n: Vector3 = wg_a.call("sample_normal", wx, wz)
			var w: Vector3 = bm.call("sample_biome_weights", wx, wz)
			var b: int = int(bm.call("sample_biome", wx, wz))
			if not is_finite(h) or not is_finite(n.x) or not is_finite(n.y) or not is_finite(n.z):
				non_finite += 1
			if not is_finite(w.x) or not is_finite(w.y) or not is_finite(w.z):
				non_finite += 1
			var ws: float = w.x + w.y + w.z
			weight_err = maxf(weight_err, absf(ws - 1.0))
			biome_counts[b] = int(biome_counts.get(b, 0)) + 1

	t.assert_eq(non_finite, 0, "WorldGen/BiomeMap 289-pt grid all finite")
	t.assert_lt(weight_err, 0.001, "BiomeMap weights sum to 1.0")
	t.assert_gt(float(biome_counts[0]), 0.0, "Biome 0 (HOLLOWS) present")
	t.assert_gt(float(biome_counts[1]), 0.0, "Biome 1 (MYCELIAL) present")
	t.assert_gt(float(biome_counts[2]), 0.0, "Biome 2 (GILDED) present")

	# Spawn & 3 Boss Altars flat, inside intended biome, r < 1050 m
	var spawn_pos: Vector3 = wg_a.call("get_spawn_pos")
	t.assert_finite_vec3(spawn_pos, "Spawn pos finite")
	t.assert_eq(int(wg_a.call("sample_biome", spawn_pos.x, spawn_pos.z)), 0, "Spawn inside HOLLOWS")
	t.assert_lt(float(wg_a.call("sample_slope", spawn_pos.x, spawn_pos.z)), 0.05, "Spawn pad flat")

	for b in range(3):
		var bp: Vector3 = wg_a.call("get_boss_altar_pos", b)
		t.assert_finite_vec3(bp, "Boss %d altar pos finite" % b)
		var dist: float = Vector2(bp.x, bp.z).length()
		t.assert_lt(dist, 1050.0, "Boss %d altar r=%.1f < 1050 m" % [b, dist])
		t.assert_eq(int(wg_a.call("sample_biome", bp.x, bp.z)), b, "Boss %d altar inside biome %d" % [b, b])
		t.assert_lt(float(wg_a.call("sample_slope", bp.x, bp.z)), 0.05, "Boss %d altar pad flat" % b)
		var pois: Array = wg_a.call("get_poi_anchors", b)
		t.assert_ge(float(pois.size()), 4.0, "Biome %d has >= 4 POIs (actual=%d)" % [b, pois.size()])

	# Updraft vents >= 28
	var vents: Array = wg_a.call("get_updraft_vents")
	t.assert_ge(float(vents.size()), 28.0, "Updraft vents >= 28 (actual=%d)" % vents.size())

	# Perimeter cliffs > 200 m at r = 1200 m
	var min_cliff: float = INF
	for k in range(12):
		var ang: float = float(k) * (TAU / 12.0)
		var ch: float = float(wg_a.call("sample_height", cos(ang) * 1200.0, sin(ang) * 1200.0))
		min_cliff = minf(min_cliff, ch)
	t.assert_gt(min_cliff, 200.0, "Perimeter cliff min height %.1f > 200 m" % min_cliff)

	# Chunk heights seamless edge check
	var c0: PackedFloat32Array = wg_a.call("sample_chunk_heights", 0, 0, 17)
	var c1: PackedFloat32Array = wg_a.call("sample_chunk_heights", 1, 0, 17)
	t.assert_eq(c0.size(), 17 * 17, "sample_chunk_heights returns res*res")
	var seam_err: float = 0.0
	for iz in range(17):
		seam_err = maxf(seam_err, absf(c0[iz * 17 + 16] - c1[iz * 17 + 0]))
	t.assert_lt(seam_err, 0.001, "Chunk (0,0)/(1,0) seam height error == 0")

	var excl: Array = wg_a.call("get_exclusion_circles")
	t.assert_gt(float(excl.size()), 0.0, "Exclusion circles populated")


# ---------------------------------------------------------------------------
# 3. Slime Style & Subterranean Environment (Shard 0)
# ---------------------------------------------------------------------------

func test_slime_style_and_env(t: TestLibScript) -> void:
	var slime_gd: GDScript = _load_script(PATH_SLIME_MAT, t, "load SlimeMat")
	if slime_gd != null:
		var cel_mat: Variant = slime_gd.call("make_cel", {"base_color": Color(0.4, 0.7, 0.9)})
		_check_shader_mat(cel_mat, "anime_cel", t, "SlimeMat.make_cel")
		var hero_mat: Variant = slime_gd.call("make_hero_cel", {})
		_check_shader_mat(hero_mat, "anime_cel_hero", t, "SlimeMat.make_hero_cel")
		if slime_gd.has_method("make_contact_shadow"):
			var cs: Node = slime_gd.call("make_contact_shadow", 0.75, 0.45)
			if t.assert_true(cs is MeshInstance3D, "SlimeMat.make_contact_shadow returns MeshInstance3D"):
				_audit_no_std_mat_or_outline(cs, t, "contact_shadow")
			_free_obj(cs)

	var bmats_gd: GDScript = _load_script(PATH_BIOME_MATS, t, "load BiomeMaterials")
	if bmats_gd != null:
		var bmats: RefCounted = bmats_gd.new()
		for b in range(3):
			_check_shader_mat(bmats.call("make_terrain_material", b), "arena_terrain", t, "terrain biome %d" % b)
			_check_shader_mat(bmats.call("make_grass_material", b), "arena_grass", t, "grass biome %d" % b)
			_check_shader_mat(bmats.call("make_foliage_leaf_material", b), "arena_foliage_leaf", t, "leaf biome %d" % b)
			_check_shader_mat(bmats.call("make_foliage_plant_material", b), "arena_foliage_plant", t, "plant biome %d" % b)
			var rock_m: Variant = bmats.call("make_rock_material", b)
			t.assert_true(rock_m is ShaderMaterial, "rock biome %d is ShaderMaterial" % b)
			if rock_m is ShaderMaterial:
				t.assert_true((rock_m as ShaderMaterial).next_pass == null, "rock biome %d no outline" % b)
			_check_shader_mat(bmats.call("make_water_material", b), "e_water", t, "water biome %d" % b)
		var cryst_m: Variant = bmats.call("make_crystal_material", Color(0.3, 0.85, 1.0), 1.6)
		_check_shader_mat(cryst_m, "f1_crystal_cartoon", t, "crystal material")
		if cryst_m is ShaderMaterial:
			var bbh: Variant = (cryst_m as ShaderMaterial).get_shader_parameter("base_blend_h")
			t.assert_near(float(bbh), 0.0, 0.001, "crystal base_blend_h == 0.0")
		var fung_m: Variant = bmats.call("make_fungus_material", "jade", 0)
		_check_shader_mat(fung_m, "e_fungus", t, "fungus material")

	var env_gd: GDScript = _load_script(PATH_SUB_ENV, t, "load SubterraneanEnv")
	if env_gd != null:
		var env_node: Node = env_gd.new()
		_attach_temp(env_node)
		t.assert_gt(float(env_node.call("get_sun_energy")), 0.0, "SubterraneanEnv daylight sun energy > 0.0")

		var found_we: WorldEnvironment = null
		var active_dir_lights: int = 0
		var stack: Array[Node] = [env_node]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is WorldEnvironment:
				found_we = cur as WorldEnvironment
			elif cur is DirectionalLight3D and (cur as DirectionalLight3D).light_energy > 0.001:
				active_dir_lights += 1
			for ch: Node in cur.get_children():
				stack.append(ch)
		t.assert_not_null(found_we, "SubterraneanEnv creates WorldEnvironment")
		if found_we != null and found_we.environment != null:
			t.assert_true(found_we.environment.volumetric_fog_enabled, "SubterraneanEnv volumetric fog enabled")
			t.assert_eq(found_we.environment.background_mode, Environment.BG_SKY, "SubterraneanEnv background_mode == BG_SKY")
		t.assert_le(float(active_dir_lights), 1.0, "SubterraneanEnv <= 1 active DirectionalLight3D")
		if env_node.has_method("update_biome_mood"):
			env_node.call("update_biome_mood", Vector3(0.0, 1.0, 0.0), Vector3.ZERO, 0.1)
			t.pass_check("SubterraneanEnv.update_biome_mood callable")
		_free_obj(env_node)

	var lbm_gd: GDScript = _load_script(PATH_LIGHT_BUDGET, t, "load LightBudgetManager")
	if lbm_gd != null:
		var lbm: Node = lbm_gd.new()
		_attach_temp(lbm)
		var lights: Array[OmniLight3D] = []
		var light_root: Node3D = Node3D.new()
		_attach_temp(light_root)
		for i in range(14):
			var ol: OmniLight3D = OmniLight3D.new()
			ol.position = Vector3(float(i) * 4.0, 2.0, 0.0)
			light_root.add_child(ol)
			lights.append(ol)
			lbm.call("register_light", ol, i % 3 + 1, true)
		# Trigger budget update regardless of timer cadence
		if lbm.has_method("update_budget"):
			lbm.call("update_budget", Vector3.ZERO)
		elif lbm.has_method("_update_budget"):
			lbm.call("_update_budget", Vector3.ZERO)
		else:
			lbm.call("_process", 0.25)
			lbm.call("_process", 0.25)
		var shadow_count: int = 0
		for ol: OmniLight3D in lights:
			if ol.shadow_enabled:
				shadow_count += 1
		t.assert_le(float(shadow_count), 8.0, "LightBudgetManager shadow lights %d <= 8" % shadow_count)
		for ol: OmniLight3D in lights:
			lbm.call("unregister_light", ol)
		_free_obj(light_root)
		_free_obj(lbm)

	var vault_gd: GDScript = _load_script(PATH_CAVERN_VAULT, t, "load CavernVault")
	if vault_gd != null:
		var vault: Node = vault_gd.new()
		_attach_temp(vault)
		_audit_no_std_mat_or_outline(vault, t, "CavernVault")
		_free_obj(vault)


# ---------------------------------------------------------------------------
# 4. ChunkStreamer, TerrainChunk, FoliageGenerator, StoneGenerator (Shard 0)
# ---------------------------------------------------------------------------

func test_chunks_foliage_stones(t: TestLibScript) -> void:
	var wg_gd: GDScript = _load_script(PATH_WORLD_GEN, t, "load WorldGen (chunks)")
	var cs_gd: GDScript = _load_script(PATH_CHUNK_STREAMER, t, "load ChunkStreamer")
	var bmats_gd: GDScript = _load_script(PATH_BIOME_MATS, t, "load BiomeMaterials (chunks)")
	if wg_gd == null or cs_gd == null:
		return

	var wg: RefCounted = wg_gd.new(42069)
	var bmats: RefCounted = bmats_gd.new() if bmats_gd != null else null
	var streamer: Node = cs_gd.new()
	_attach_temp(streamer)
	streamer.call("setup", wg, bmats)

	var p1: Vector3 = Vector3(0.0, 18.0, 0.0)
	var p2: Vector3 = Vector3(600.0, 30.0, 0.0)
	for _step in range(12):
		streamer.call("update_focus_points", [p1, p2] as Array[Vector3], 64)

	var c1: Vector2i = streamer.call("world_to_chunk", p1)
	var c2: Vector2i = streamer.call("world_to_chunk", p2)
	t.assert_ne(c1, c2, "Two players 600 m apart occupy different chunks")
	var ch1: Node = streamer.call("get_chunk", c1)
	var ch2: Node = streamer.call("get_chunk", c2)
	t.assert_not_null(ch1, "Chunk near player 1 loaded")
	t.assert_not_null(ch2, "Chunk near player 2 loaded")
	var loaded_both: int = int(streamer.call("get_loaded_count"))
	t.assert_gt(float(loaded_both), 20.0, "Both co-op windows kept loaded (count=%d)" % loaded_both)

	# Verify TerrainChunk vertex normals face +Y
	if ch1 != null:
		var found_mesh: Mesh = null
		for child: Node in ch1.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
				found_mesh = (child as MeshInstance3D).mesh
				break
		if found_mesh != null and found_mesh.get_surface_count() > 0:
			var arr: Array = found_mesh.surface_get_arrays(0)
			if arr.size() > Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL] is PackedVector3Array:
				var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var sum_y: float = 0.0
				for n: Vector3 in norms:
					sum_y += n.y
				var avg_y: float = sum_y / maxf(1.0, float(norms.size()))
				t.assert_gt(avg_y, 0.5, "TerrainChunk average normal.y %.3f > 0.5 (+Y up)" % avg_y)
			_audit_no_std_mat_or_outline(ch1, t, "TerrainChunk")

	# Move to single focus point far away -> chunks near old player unload cleanly
	for _step in range(8):
		streamer.call("update_focus_points", [Vector3(-900.0, 30.0, -900.0)] as Array[Vector3], 64)
	t.assert_true(streamer.call("get_chunk", c2) == null, "Far chunk unloaded after focus moved away")

	streamer.call("clear_all")
	t.assert_eq(int(streamer.call("get_loaded_count")), 0, "ChunkStreamer clear_all leaves 0 loaded chunks")
	_free_obj(streamer)

	# FoliageGenerator
	var fol_gd: GDScript = _load_script(PATH_FOLIAGE_GEN, t, "load FoliageGenerator")
	if fol_gd != null:
		var fg_a: Node = fol_gd.new()
		var fg_b: Node = fol_gd.new()
		_attach_temp(fg_a)
		_attach_temp(fg_b)
		if fg_a.has_method("setup"):
			fg_a.call("setup", wg, bmats)
			fg_b.call("setup", wg, bmats)
		var chunk_a: Node3D = Node3D.new()
		var chunk_b: Node3D = Node3D.new()
		_attach_temp(chunk_a)
		_attach_temp(chunk_b)
		fg_a.call("populate_chunk", Vector2i(0, 0), chunk_a, true)
		fg_b.call("populate_chunk", Vector2i(0, 0), chunk_b, true)
		var st_a: Dictionary = fg_a.call("get_stats")
		var st_b: Dictionary = fg_b.call("get_stats")
		t.assert_eq(int(st_a.get("instances", -1)), int(st_b.get("instances", -2)), "FoliageGenerator deterministic instance count")
		t.assert_gt(float(st_a.get("instances", 0)), 0.0, "FoliageGenerator populates instances in chunk (0,0)")
		_audit_no_std_mat_or_outline(chunk_a, t, "FoliageGenerator chunk (0,0)")
		fg_a.call("mark_harvested", "tree_0_0_0")
		t.assert_true(bool(fg_a.call("is_harvested", "tree_0_0_0")), "FoliageGenerator tracks harvested delta")
		fg_a.call("clear_chunk", Vector2i(0, 0))
		fg_b.call("clear_chunk", Vector2i(0, 0))
		_free_obj(chunk_a)
		_free_obj(chunk_b)
		_free_obj(fg_a)
		_free_obj(fg_b)

	# StoneGenerator & OreVein tier-gating
	var stn_gd: GDScript = _load_script(PATH_STONE_GEN, t, "load StoneGenerator")
	if stn_gd != null:
		var sg_a: Node = stn_gd.new()
		var sg_b: Node = stn_gd.new()
		_attach_temp(sg_a)
		_attach_temp(sg_b)
		if sg_a.has_method("setup"):
			sg_a.call("setup", wg, bmats)
			sg_b.call("setup", wg, bmats)
		var sc_a: Node3D = Node3D.new()
		var sc_b: Node3D = Node3D.new()
		_attach_temp(sc_a)
		_attach_temp(sc_b)
		sg_a.call("populate_chunk", Vector2i(0, 0), sc_a, true)
		sg_b.call("populate_chunk", Vector2i(0, 0), sc_b, true)
		var sst_a: Dictionary = sg_a.call("get_stats")
		var sst_b: Dictionary = sg_b.call("get_stats")
		t.assert_eq(sst_a.get("active_veins", -1), sst_b.get("active_veins", -2), "StoneGenerator deterministic active_veins")
		_audit_no_std_mat_or_outline(sc_a, t, "StoneGenerator chunk (0,0)")
		sg_a.call("clear_chunk", Vector2i(0, 0))
		sg_b.call("clear_chunk", Vector2i(0, 0))
		_free_obj(sc_a)
		_free_obj(sc_b)
		_free_obj(sg_a)
		_free_obj(sg_b)

	var ore_gd: GDScript = _load_script(PATH_ORE_VEIN, t, "load OreVein")
	if ore_gd != null:
		var vein: Node = ore_gd.new()
		_attach_temp(vein)
		vein.set("node_id", "test_vein_aether")
		vein.set("vein_kind", "aether_silver")
		vein.set("required_tier", 2)
		vein.set("hp", 90.0)
		vein.set("max_hp", 90.0)
		var low_hit: Dictionary = vein.call("apply_hit", {
			"amount": 25.0, "poise": 10.0, "hit_pos": Vector3.ZERO,
			"knock_dir": Vector3.FORWARD, "source_id": 1, "tool_tier": 1, "harvest_kind": 2,
		})
		t.assert_false(bool(low_hit.get("hit", true)), "OreVein rejects under-tiered pickaxe (hit=false)")
		t.assert_true(bool(low_hit.get("blocked_tier", false)), "OreVein sets blocked_tier=true for T1 vs T2 vein")
		var ok_hit: Dictionary = vein.call("apply_hit", {
			"amount": 35.0, "poise": 10.0, "hit_pos": Vector3.ZERO,
			"knock_dir": Vector3.FORWARD, "source_id": 1, "tool_tier": 2, "harvest_kind": 2,
		})
		t.assert_true(bool(ok_hit.get("hit", false)), "OreVein accepts matching T2 pickaxe")
		t.assert_lt(float(vein.get("hp")), 90.0, "OreVein HP reduced after valid pickaxe hit")
		_free_obj(vein)


# ---------------------------------------------------------------------------
# 5. Player Movement, Glider, Parkour, Melee, Bow, Rig (Shard 1)
# ---------------------------------------------------------------------------

class _DummyHitTarget extends Node3D:
	var last_packet: Dictionary = {}
	func apply_hit(packet: Dictionary) -> Dictionary:
		last_packet = packet
		return {"hit": true, "damage": float(packet.get("amount", 0.0))}


func test_player_combat_movement(t: TestLibScript) -> void:
	# GliderModule T1-T3
	var glider_gd: GDScript = _load_script(PATH_GLIDER, t, "load GliderModule")
	if glider_gd != null:
		var gl: RefCounted = glider_gd.new()
		_assert_no_forbidden_ability_api(gl, t, "GliderModule")
		gl.call("set_tier", 1)
		var s1: Dictionary = _sample_glider_stats(gl)
		gl.call("set_tier", 2)
		var s2: Dictionary = _sample_glider_stats(gl)
		gl.call("set_tier", 3)
		var s3: Dictionary = _sample_glider_stats(gl)
		t.assert_true(s2["sink"] < s1["sink"] and s3["sink"] < s2["sink"], "Glider T1->T3 min sink strictly improves (%.1f->%.1f->%.1f)" % [s1["sink"], s2["sink"], s3["sink"]])
		t.assert_true(s2["cruise"] > s1["cruise"] and s3["cruise"] > s2["cruise"], "Glider T1->T3 cruise strictly improves (%.1f->%.1f->%.1f)" % [s1["cruise"], s2["cruise"], s3["cruise"]])
		t.assert_true(s2["dive"] > s1["dive"] and s3["dive"] > s2["dive"], "Glider T1->T3 max dive strictly improves (%.1f->%.1f->%.1f)" % [s1["dive"], s2["dive"], s3["dive"]])
		t.assert_true(s2["drain"] < s1["drain"] and s3["drain"] < s2["drain"], "Glider T1->T3 stamina drain strictly improves")

		# Dive builds speed, pull-up produces climb/lift, updraft lifts skyward
		gl.call("set_tier", 2)
		t.assert_true(bool(gl.call("try_deploy", Vector3(0.0, -5.0, -10.0), Vector3.FORWARD, 12.0, false, 100.0)), "Glider deploys airborne > 1.2m")
		var spd_start: float = float(gl.get("airspeed"))
		var dive_out: Dictionary = {}
		for _i in range(25):
			dive_out = gl.call("step_flight", 0.05, 0.0, 1.0, true, Vector3.ZERO)
		var spd_dived: float = float(dive_out.get("airspeed", 0.0))
		t.assert_gt(spd_dived, spd_start + 5.0, "Glider dive converts altitude to airspeed (%.1f->%.1f)" % [spd_start, spd_dived])
		var flare_out: Dictionary = {}
		for _i in range(10):
			flare_out = gl.call("step_flight", 0.05, 0.0, -1.0, false, Vector3.ZERO)
		var flare_vy: float = (flare_out.get("velocity", Vector3.ZERO) as Vector3).y
		t.assert_gt(flare_vy, 0.0, "Glider pull-up converts high airspeed to climb (vy=%.2f)" % flare_vy)
		gl.call("apply_updraft", 24.0, 0.25)
		var updraft_out: Dictionary = gl.call("step_flight", 0.05, 0.0, 0.0, false, Vector3.ZERO)
		var updraft_vy: float = (updraft_out.get("velocity", Vector3.ZERO) as Vector3).y
		t.assert_gt(updraft_vy, 10.0, "Glider updraft boosts vertical speed upward (vy=%.2f)" % updraft_vy)

	# ParkourModule
	var parkour_gd: GDScript = _load_script(PATH_PARKOUR, t, "load ParkourModule")
	if parkour_gd != null:
		var pk: RefCounted = parkour_gd.new()
		_assert_no_forbidden_ability_api(pk, t, "ParkourModule")
		var p_const: Dictionary = parkour_gd.get_script_constant_map()
		t.assert_near(float(p_const.get("SLIDE_DURATION_S", 0.0)), 0.60, 0.01, "Parkour SLIDE_DURATION_S=0.60")
		t.assert_near(float(p_const.get("JUMP_BUFFER_S", 0.0)), 0.12, 0.01, "Parkour JUMP_BUFFER_S=0.12")
		t.assert_near(float(p_const.get("COYOTE_TIME_S", 0.0)), 0.10, 0.01, "Parkour COYOTE_TIME_S=0.10")
		t.assert_near(float(p_const.get("BHOP_LAND_WINDOW_S", 0.0)), 0.12, 0.01, "Parkour BHOP_LAND_WINDOW_S=0.12")
		t.assert_near(float(p_const.get("SLIDE_HOP_CARRY_CAP_MULT", 0.0)), 1.65, 0.01, "Parkour SLIDE_HOP_CARRY_CAP_MULT=1.65")
		t.assert_near(float(p_const.get("WALL_KICK_OUT_SPEED", 0.0)), 9.5, 0.01, "Parkour WALL_KICK_OUT_SPEED=9.5")
		t.assert_near(float(p_const.get("WALL_KICK_UP_VEL", 0.0)), 11.0, 0.01, "Parkour WALL_KICK_UP_VEL=11.0")
		t.assert_true(pk.has_signal("air_slam_landed"), "ParkourModule has signal air_slam_landed")
		t.assert_gt(float(parkour_gd.call("compute_slam_damage", 12.0)), float(parkour_gd.call("compute_slam_damage", 2.0)), "Parkour air-slam scales damage with drop height")
		var dummy_body: CharacterBody3D = CharacterBody3D.new()
		_attach_temp(dummy_body)
		t.assert_true(bool(pk.call("try_wall_kick", dummy_body, Vector3.RIGHT)), "ParkourModule.try_wall_kick pushes off steep wall")
		t.assert_near(dummy_body.velocity.x, 9.5, 0.05, "Wall-kick outward velocity == 9.5")
		t.assert_near(dummy_body.velocity.y, 11.0, 0.05, "Wall-kick upward velocity == 11.0")
		var slam_res: Dictionary = pk.call("request_air_slam", dummy_body, 8.0, 100.0, 6.0)
		t.assert_true(bool(slam_res.get("started", false)), "ParkourModule.request_air_slam starts midair")
		t.assert_le(dummy_body.velocity.y, -24.0, "Air-slam dive speed <= -24 m/s")
		_free_obj(dummy_body)

	# MeleeCombat
	var melee_gd: GDScript = _load_script(PATH_MELEE, t, "load MeleeCombat")
	if melee_gd != null:
		var mc: Node = melee_gd.new()
		mc.set("auto_physics_process", false)
		_attach_temp(mc)
		_assert_no_forbidden_ability_api(mc, t, "MeleeCombat")
		var m_const: Dictionary = melee_gd.get_script_constant_map()
		if m_const.has("ATTACKS"):
			var atks: Dictionary = m_const["ATTACKS"]
			for ak: String in ["light_1", "light_2", "light_3", "heavy", "dodge_counter", "prop_chop"]:
				t.assert_has_key(atks, ak, "MeleeCombat ATTACKS has '%s'" % ak)
		for sig: String in ["swing_started", "hit_landed", "parry_landed", "perfect_dodge", "guard_crushed"]:
			t.assert_true(mc.has_signal(sig), "MeleeCombat has signal '%s'" % sig)

		if mc.has_method("set_equipped_weapon"):
			mc.call("set_equipped_weapon", {"damage": 24.0, "poise": 20.0, "reach": 2.4, "speed": 1.0, "tool_tier": 1})
		if mc.has_method("set_equipped_shield"):
			mc.call("set_equipped_shield", {"block_armor": 22.0, "parry_bonus": 2.0, "stagger_mult": 1.0})

		# Test 3-hit combo light_1 -> light_2 -> light_3
		mc.call("step_combat", 0.016, {"light_attack": true})
		t.assert_eq(str(mc.get("current_attack_key")), "light_1", "MeleeCombat starts light_1")
		for _i in range(25):
			mc.call("step_combat", 0.016, {})
		mc.call("step_combat", 0.016, {"light_attack": true})
		t.assert_eq(str(mc.get("current_attack_key")), "light_2", "MeleeCombat chains into light_2")
		for _i in range(25):
			mc.call("step_combat", 0.016, {})
		mc.call("step_combat", 0.016, {"light_attack": true})
		t.assert_eq(str(mc.get("current_attack_key")), "light_3", "MeleeCombat chains into light_3 finisher")
		for _i in range(70):
			mc.call("step_combat", 0.016, {})

		# Test heavy cleave
		mc.call("reset_combat_state")
		mc.call("step_combat", 0.016, {"heavy_attack": true})
		t.assert_eq(str(mc.get("current_attack_key")), "heavy", "MeleeCombat executes heavy cleave")

		# Test dodge i-frames + perfect dodge stamina refund & dodge_counter
		mc.call("reset_combat_state")
		mc.set("stamina", 100.0)
		var pd_hits: Array[bool] = []
		mc.connect("perfect_dodge", func() -> void: pd_hits.append(true))
		t.assert_true(bool(mc.call("request_dodge", Vector3.FORWARD, true)), "MeleeCombat dodge starts")
		var stam_after_dodge: float = float(mc.get("stamina"))
		var pd_res: Dictionary = mc.call("receive_incoming_hit", null, 30.0, 20.0, Vector3.FORWARD, true)
		t.assert_true(bool(pd_res.get("perfect_dodge", false)), "MeleeCombat hit during 0.30s i-frames triggers perfect_dodge")
		t.assert_gt(float(mc.get("stamina")), stam_after_dodge, "Perfect dodge refunds stamina")
		t.assert_true(pd_hits.size() == 1, "perfect_dodge signal emitted")

		# Test perfect parry (0 stamina cost, emits parry_landed)
		mc.call("reset_combat_state")
		mc.set("stamina", 80.0)
		var parry_hits: Array[bool] = []
		mc.connect("parry_landed", func(_a: Variant, _p: Variant) -> void: parry_hits.append(true))
		t.assert_true(bool(mc.call("start_block", true)), "MeleeCombat block/parry starts")
		var pr_res: Dictionary = mc.call("receive_incoming_hit", null, 30.0, 25.0, Vector3.FORWARD, true)
		t.assert_true(bool(pr_res.get("parried", false)), "Fresh block tap parries incoming hit")
		t.assert_near(float(mc.get("stamina")), 80.0, 0.01, "Perfect parry costs 0 stamina")
		t.assert_true(parry_hits.size() == 1, "parry_landed signal emitted")

		# Test held block chip + guard crush on huge poise/stamina depletion
		mc.call("reset_combat_state")
		mc.set("stamina", 10.0)
		mc.set("poise", 0.0)
		t.assert_true(bool(mc.call("start_block", false)), "MeleeCombat held block starts")
		var gc_res: Dictionary = mc.call("receive_incoming_hit", null, 40.0, 60.0, Vector3.FORWARD, false)
		t.assert_true(bool(gc_res.get("guard_crushed", false)), "Excess stagger/stamina drain triggers guard_crushed")

		# Test Rally pool added on unblocked hit and reclaimed on hit
		mc.call("reset_combat_state")
		mc.set("hp", 120.0)
		var unblk: Dictionary = mc.call("receive_incoming_hit", null, 50.0, 10.0, Vector3.FORWARD, false)
		t.assert_gt(float(unblk.get("rally_added", 0.0)), 0.0, "Unblocked hit fills rally_pool")
		t.assert_gt(float(mc.get("rally_pool")), 0.0, "rally_pool > 0 after taking damage")
		var hp_before_rally: float = float(mc.get("hp"))
		mc.call("reclaim_rally", 10.0, false)
		t.assert_gt(float(mc.get("hp")), hp_before_rally, "reclaim_rally restores HP from rally_pool")
		_free_obj(mc)

	# BowCombat
	var bow_gd: GDScript = _load_script(PATH_BOW, t, "load BowCombat")
	if bow_gd != null:
		var bc: Node = bow_gd.new()
		_attach_temp(bc)
		_assert_no_forbidden_ability_api(bc, t, "BowCombat")
		var b_const: Dictionary = bow_gd.get_script_constant_map()
		t.assert_near(float(b_const.get("MIN_DRAW_S", 0.0)), 0.10, 0.01, "BowCombat MIN_DRAW_S=0.10")
		t.assert_near(float(b_const.get("FULL_DRAW_S", 0.0)), 0.65, 0.01, "BowCombat FULL_DRAW_S=0.65")
		t.assert_near(float(b_const.get("PERFECT_END_S", 0.0)), 0.95, 0.01, "BowCombat PERFECT_END_S=0.95")
		t.assert_true(bc.has_signal("bow_shot_fired"), "BowCombat has signal bow_shot_fired")

		bc.set("arrow_stock", 5)
		var shots: Array[Dictionary] = []
		bc.connect("bow_shot_fired", func(_o: Vector3, _d: Vector3, _sp: float, dmg: float, perf: bool) -> void:
			shots.append({"dmg": dmg, "perf": perf})
		)
		t.assert_true(bool(bc.call("start_draw")), "BowCombat starts draw with arrows")
		bc.call("step_bow", 0.72, {"draw_held": true})
		var arrow: Node = bc.call("release_draw", Vector3(0, 1.5, 0), Vector3.FORWARD)
		t.assert_not_null(arrow, "BowCombat spawns ArrowProjectile at perfect draw")
		t.assert_eq(int(bc.get("arrow_stock")), 4, "BowCombat consumes 1 arrow")
		t.assert_true(shots.size() == 1 and bool(shots[0]["perf"]), "BowCombat perfect window shot sets is_perfect=true")
		if arrow != null:
			var target: _DummyHitTarget = _DummyHitTarget.new()
			_attach_temp(target)
			var base_dmg: float = float(arrow.get("damage"))
			var wp_res: Dictionary = arrow.call("apply_target_hit", target, Vector3.ZERO, true)
			var wp_pkt: Dictionary = wp_res.get("packet", {})
			t.assert_near(float(wp_pkt.get("amount", 0.0)), base_dmg * 2.0, 0.05, "Arrow weakpoint applies 2.0x damage")
			_free_obj(target)
			_free_obj(arrow)
		_free_obj(bc)

	# PlayerController
	var pc_gd: GDScript = _load_script(PATH_PLAYER_CTRL, t, "load PlayerController")
	if pc_gd != null:
		var pc: Node = pc_gd.new()
		_attach_temp(pc)
		_assert_no_forbidden_ability_api(pc, t, "PlayerController")
		t.assert_true(pc.is_in_group("player"), "PlayerController in group 'player'")
		if pc.has_method("get_net_state"):
			var ns: Dictionary = pc.call("get_net_state")
			t.assert_true(ns.size() > 0, "PlayerController.get_net_state returns non-empty dict")
		if pc.has_method("apply_server_correction"):
			pc.call("apply_server_correction", {"pos": Vector3(12.0, 18.0, 4.0), "vel": Vector3.ZERO, "yaw": 0.0})
			t.pass_check("PlayerController.apply_server_correction callable")
		_free_obj(pc)

	# PlayerRig & RemotePlayer Slime-Style check
	var rig_gd: GDScript = _load_script(PATH_PLAYER_RIG, t, "load PlayerRig")
	if rig_gd != null:
		var rig: Node = rig_gd.new()
		_attach_temp(rig)
		if rig.has_method("set_player_dye"):
			rig.call("set_player_dye", Color(0.2, 0.5, 0.9), Color(0.95, 0.92, 0.86), Color(0.4, 0.25, 0.15), Color(0.75, 0.78, 0.82))
		if rig.has_method("set_glider_visual"):
			rig.call("set_glider_visual", 2, true)
		if rig.has_method("set_hip_lantern"):
			rig.call("set_hip_lantern", 2)
		_audit_no_std_mat_or_outline(rig, t, "PlayerRig")
		_free_obj(rig)

	var rp_gd: GDScript = _load_script(PATH_REMOTE_PLAYER, t, "load RemotePlayer")
	if rp_gd != null:
		var rp: Node = rp_gd.new()
		_attach_temp(rp)
		t.assert_true(rp.is_in_group("remote_player"), "RemotePlayer in group 'remote_player'")
		_audit_no_std_mat_or_outline(rp, t, "RemotePlayer")
		if rp.has_method("cleanup"):
			rp.call("cleanup")
		_free_obj(rp)


func _sample_glider_stats(gl: Object) -> Dictionary:
	return {
		"sink": float(gl.get("min_sink_mps")) if _has_prop(gl, "min_sink_mps") else 0.0,
		"cruise": float(gl.get("cruise_mps")) if _has_prop(gl, "cruise_mps") else 0.0,
		"dive": float(gl.get("max_dive_mps")) if _has_prop(gl, "max_dive_mps") else 0.0,
		"drain": float(gl.get("stamina_drain_per_s")) if _has_prop(gl, "stamina_drain_per_s") else 0.0,
	}


# ---------------------------------------------------------------------------
# 6. Inventory, SaveManager/WorldState, NetworkManager/WorldReplicator (Shard 2)
# ---------------------------------------------------------------------------

func test_inventory_save_net(t: TestLibScript) -> void:
	# Inventory
	var inv_gd: GDScript = _load_script(PATH_INVENTORY, t, "load Inventory")
	if inv_gd != null:
		var inv: RefCounted = inv_gd.new()
		var item_gd: GDScript = _load_script(PATH_ITEM_DB, t, "load ItemDB (inv)")
		var recipe_gd: GDScript = _load_script(PATH_RECIPE_DB, t, "load RecipeDB (inv)")
		var item_db: Node = item_gd.new() if item_gd != null else null
		var recipe_db: Node = recipe_gd.new() if recipe_gd != null else null
		if item_db != null:
			item_db.call("ensure_loaded")
		if recipe_db != null:
			recipe_db.call("ensure_loaded")
		if inv.has_method("set_dbs") and item_db != null and recipe_db != null:
			inv.call("set_dbs", item_db, recipe_db)

		var disc_box: Array[String] = []
		var rec_box: Array[String] = []
		if inv.has_signal("material_discovered"):
			inv.connect("material_discovered", func(iid: String) -> void: disc_box.append(iid))
		if inv.has_signal("recipe_unlocked"):
			inv.connect("recipe_unlocked", func(rid: String) -> void: rec_box.append(rid))

		var left: int = int(inv.call("add_item", "wood", 25, 1, 100.0))
		t.assert_eq(left, 0, "Inventory add wood leftover==0")
		t.assert_eq(int(inv.call("get_item_count", "wood")), 25, "Inventory count wood==25")
		t.assert_true(disc_box.has("wood"), "Inventory emits material_discovered('wood')")
		var rem: int = int(inv.call("remove_item", "wood", 10))
		t.assert_eq(rem, 10, "Inventory remove wood==10")
		t.assert_eq(int(inv.call("get_item_count", "wood")), 15, "Inventory remaining wood==15")
		t.assert_gt(float(inv.call("get_total_weight")), 0.0, "Inventory total weight > 0")

		# Equip armor & verify roundtrip
		inv.call("add_item", "hide_chest", 1, 1, 100.0)
		var ser: Dictionary = inv.call("to_dict")
		var inv2: RefCounted = inv_gd.new()
		inv2.call("from_dict", ser)
		t.assert_eq(int(inv2.call("get_item_count", "wood")), 15, "Inventory to_dict/from_dict preserves wood count")
		_free_obj(item_db)
		_free_obj(recipe_db)

	# WorldState & SaveManager atomic write + .bak recovery in user://test_tmp/
	var ws_gd: GDScript = _load_script(PATH_WORLD_STATE, t, "load WorldState")
	var sm_gd: GDScript = _load_script(PATH_SAVE_MGR, t, "load SaveManager")
	if ws_gd != null and sm_gd != null:
		var tmp_root: String = "user://test_tmp"
		_rm_dir_recursive(tmp_root)
		DirAccess.make_dir_recursive_absolute(tmp_root)

		var sm: Node = sm_gd.new()
		sm.set("base_dir", tmp_root)
		_attach_temp(sm)

		var safe: String = str(sm.call("sanitize_name", "../../etc/passwd;bad"))
		t.assert_false(safe.contains("/"), "SaveManager.sanitize_name strips '/'")
		t.assert_false(safe.contains(".."), "SaveManager.sanitize_name strips '..'")

		var ws: RefCounted = ws_gd.new()
		ws.set("world_name", "TestVale")
		ws.set("world_seed", 12345)
		ws.call("mark_harvested", "tree_0_0_1")
		ws.call("mark_boss_defeated", "colossus_heartstone")
		ws.call("add_build_piece", "bp_1", {"piece_id": "wood_wall", "pos": Vector3(1, 2, 3), "yaw_deg": 0.0, "stability": 1.0, "owner_id": 1})

		var err1: int = int(sm.call("save_world", ws))
		t.assert_eq(err1, OK, "SaveManager.save_world initial OK")
		# Second save creates .bak with prior valid state
		ws.set("day_count", 3)
		var err2: int = int(sm.call("save_world", ws))
		t.assert_eq(err2, OK, "SaveManager.save_world second write OK (creates .bak)")

		var loaded: RefCounted = sm.call("load_world", "TestVale")
		t.assert_not_null(loaded, "SaveManager.load_world returns WorldState")
		if loaded != null:
			t.assert_eq(int(loaded.get("world_seed")), 12345, "WorldState roundtrip seed")
			t.assert_true(bool(loaded.call("is_harvested", "tree_0_0_1")), "WorldState roundtrip harvested_nodes")
			t.assert_true(bool(loaded.call("has_boss_key", "colossus_heartstone")), "WorldState roundtrip boss key")
			t.assert_eq(int(loaded.get("day_count")), 3, "WorldState roundtrip day_count")

		# Corrupt primary world JSON -> verify .bak recovery succeeds!
		var primary_path: String = tmp_root.path_join("worlds/TestVale.json")
		if FileAccess.file_exists(primary_path):
			var wf: FileAccess = FileAccess.open(primary_path, FileAccess.WRITE)
			if wf != null:
				wf.store_string("{CORRUPT_PRIMARY_JSON!!!")
				wf.close()
			var recovered: RefCounted = sm.call("load_world", "TestVale")
			t.assert_not_null(recovered, "SaveManager recovers WorldState from .bak")
			if recovered != null:
				t.assert_eq(int(recovered.get("world_seed")), 12345, "WorldState .bak recovery preserves seed")
				t.assert_true(bool(recovered.call("is_harvested", "tree_0_0_1")), "WorldState .bak recovery preserves harvested_nodes")

		# Character save roundtrip
		var char_in: Dictionary = {
			"name": "HeroOne",
			"hp": 115.0,
			"stamina": 95.0,
			"known_recipes": ["flint_axe"],
			"inventory": {"slots": []},
		}
		t.assert_eq(int(sm.call("save_character", char_in)), OK, "SaveManager.save_character OK")
		var char_out: Dictionary = sm.call("load_character", "HeroOne")
		t.assert_eq(str(char_out.get("name", "")), "HeroOne", "SaveManager.load_character roundtrip name")
		t.assert_near(float(char_out.get("hp", 0.0)), 115.0, 0.01, "SaveManager.load_character roundtrip hp")

		_free_obj(sm)
		_rm_dir_recursive(tmp_root)

	# NetworkManager & WorldReplicator
	var net_gd: GDScript = _load_script(PATH_NET_MGR, t, "load NetworkManager")
	if net_gd != null:
		var nm: Node = net_gd.new()
		_attach_temp(nm)
		t.assert_eq(int(nm.call("start_singleplayer", {"name": "Solo"})), OK, "NetworkManager.start_singleplayer OK")
		t.assert_true(bool(nm.call("is_host")), "NetworkManager singleplayer is_host")
		t.assert_eq(int(nm.call("get_my_peer_id")), 1, "NetworkManager singleplayer peer_id==1")
		# Invalid / non-finite payloads must not crash
		nm.call("send_player_state", {"pos": Vector3(NAN, INF, 0.0)})
		nm.call("send_action", "", {"bad": INF})
		nm.call("leave_game", "test_done")
		t.pass_check("NetworkManager survived invalid packet payloads and clean leave")
		_free_obj(nm)

	var rep_gd: GDScript = _load_script(PATH_WORLD_REP, t, "load WorldReplicator")
	if rep_gd != null:
		var rep: Node = rep_gd.new()
		_attach_temp(rep)
		var peers: Dictionary = {
			1: Vector3(0, 0, 0),
			2: Vector3(100, 0, 0),
			3: Vector3(500, 0, 0),
		}
		var near_peers: Array = rep.call("filter_peers_in_radius", Vector3.ZERO, 220.0, peers)
		t.assert_true(near_peers.has(1) and near_peers.has(2), "WorldReplicator includes peers inside radius")
		t.assert_false(near_peers.has(3), "WorldReplicator excludes peer outside radius")
		var chunks: Array = rep.call("chunk_array", [1, 2, 3, 4, 5], 2)
		t.assert_eq(chunks.size(), 3, "WorldReplicator.chunk_array splits 5 items by 2 into 3 chunks")
		_free_obj(rep)

	# Quick Slime-Style check on WorldDrop & ChestContainer
	var drop_gd: GDScript = _load_script(PATH_WORLD_DROP, t, "load WorldDrop")
	if drop_gd != null:
		var drop: Node = drop_gd.new()
		_attach_temp(drop)
		if drop.has_method("setup"):
			drop.call("setup", "aether_silver_ore", 2, 1, Vector3.ZERO)
		t.assert_true(drop.is_in_group("world_drop"), "WorldDrop in group 'world_drop'")
		_audit_no_std_mat_or_outline(drop, t, "WorldDrop")
		_free_obj(drop)

	var chest_gd: GDScript = _load_script(PATH_CHEST, t, "load ChestContainer")
	if chest_gd != null:
		var chest: Node = chest_gd.new()
		_attach_temp(chest)
		t.assert_true(chest.is_in_group("interactable"), "ChestContainer in group 'interactable'")
		_audit_no_std_mat_or_outline(chest, t, "ChestContainer")
		_free_obj(chest)
