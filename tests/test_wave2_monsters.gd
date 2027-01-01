extends RefCounted

## Wave 2 comprehensive headless verification suite for Abyssal Vale monsters,
## giants, bosses, and MonsterSpawner.
## Covers:
## - GiantMonsterBase co-op scaling (1..8p), threat/leash, poise->kneel (2.0x),
##   parry-stun interrupt (2.0x), net state round-trip, freed-target safety, death.
## - All 14 biome giants (5 Hollows, 4 Mycelial, 5 Gilded): exact Slime Style
##   (0 StandardMaterial3D/BaseMaterial3D, 0 next_pass outlines, 0 DirectionalLight3D,
##   crystal base_blend_h == 0.0), collision/weakpoint/contact shadow, loot IDs in
##   data/items.json, poise/kneel/parry/death.
## - Wave B fauna & Baku GLB mounts: ForestStag skittish flee AI, FrostWolf drops,
##   sculpted GLB mounts on forest_boar/forest_stag/stone_brute/cliff_stalker/frost_wolf.
## - All 3 bosses (Aether Colossus, Mycelia Sovereign, Khafre): stats, Slime Style,
##   signature attacks, phase transitions, guaranteed progression keys & trophies.
## - MonsterSpawner: MAX_ACTIVE_GIANTS cap, determinism, boss bypass/immunity on
##   despawn & chunk unload, flying altitude preservation, co-op rescale, cleanup.

const TestLibScript := preload("res://tests/test_runner_lib.gd")

const PATH_CONTRACTS: String = "res://scripts/core/contracts.gd"
const PATH_WORLD_GEN: String = "res://scripts/world/world_gen.gd"
const PATH_LIGHT_BUDGET: String = "res://scripts/world/light_budget_manager.gd"
const PATH_ITEMS_JSON: String = "res://data/items.json"

const PATH_AI_BASE: String = "res://scripts/monsters/giant_monster_base.gd"
const PATH_SPAWNER: String = "res://scripts/monsters/monster_spawner.gd"
const PATH_MOBS_B1: String = "res://scripts/monsters/mobs_hollows.gd"
const PATH_MOBS_B2: String = "res://scripts/monsters/mobs_mycelial.gd"
const PATH_MOBS_B3: String = "res://scripts/monsters/mobs_gilded.gd"
const PATH_BOSS_1: String = "res://scripts/monsters/boss_aether_colossus.gd"
const PATH_BOSS_2: String = "res://scripts/monsters/boss_mycelia_sovereign.gd"
const PATH_BOSS_3: String = "res://scripts/monsters/boss_khafre.gd"

var _tree: SceneTree = null
var _valid_items: Dictionary = {}


func set_tree(tree: SceneTree) -> void:
	_tree = tree


func run_all(t: TestLibScript) -> void:
	_valid_items = _load_valid_item_ids(t)
	_test_script_loads(t)
	_test_ai_base_core(t)
	_test_biome_giants(t)
	_test_wave_b_fauna_and_baku_mounts(t)
	_test_boss_aether_colossus(t)
	_test_boss_mycelia_sovereign(t)
	_test_boss_khafre(t)
	_test_monster_spawner(t)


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
		t.fail_check(label, "cannot instantiate script: %s" % path)
		return null
	return gd


func _load_valid_item_ids(t: TestLibScript) -> Dictionary:
	var out: Dictionary = {}
	if not FileAccess.file_exists(PATH_ITEMS_JSON):
		t.fail_check("items_json_exists", "missing %s" % PATH_ITEMS_JSON)
		return out
	var txt: String = FileAccess.get_file_as_string(PATH_ITEMS_JSON)
	var parsed: Variant = JSON.parse_string(txt)
	var list_var: Variant = parsed
	if parsed is Dictionary:
		var pd: Dictionary = parsed as Dictionary
		if pd.has("items"):
			list_var = pd["items"]
		else:
			for k in pd.keys():
				out[str(k)] = true
			return out
	if list_var is Array:
		for entry in (list_var as Array):
			if entry is Dictionary:
				var ed: Dictionary = entry as Dictionary
				var iid: String = str(ed.get("id", ed.get("item_id", "")))
				if not iid.is_empty():
					out[iid] = true
	t.assert_gt(float(out.size()), 100.0, "data/items.json loaded (>100 items, got=%d)" % out.size())
	return out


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


func _audit_slime_style(root_node: Node, t: TestLibScript, label: String) -> Dictionary:
	var stack: Array[Node] = [root_node]
	var std_hits: int = 0
	var base_hits: int = 0
	var outline_hits: int = 0
	var dir_lights: int = 0
	var bad_crystal: int = 0
	var inspected: int = 0
	var col_shapes: int = 0
	var has_contact_shadow: bool = false
	var has_wp_shape: bool = false
	var mesh_count: int = 0

	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for child: Node in cur.get_children():
			stack.append(child)
		if cur is DirectionalLight3D:
			dir_lights += 1
		if cur is CollisionShape3D:
			col_shapes += 1
			if bool(cur.get_meta("weakpoint", false)) or cur.name == "WeakpointCollision":
				has_wp_shape = true
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			mesh_count += 1
			if mi.name == "ContactShadow":
				has_contact_shadow = true
			var mat_override: Material = mi.material_override
			if mat_override != null:
				inspected += 1
				if mat_override is StandardMaterial3D:
					std_hits += 1
				elif mat_override is BaseMaterial3D:
					base_hits += 1
				if mat_override.next_pass != null:
					outline_hits += 1
				if mat_override is ShaderMaterial:
					var sm_ov: ShaderMaterial = mat_override as ShaderMaterial
					if sm_ov.shader != null and sm_ov.shader.resource_path.ends_with("f1_crystal_cartoon.gdshader"):
						var bbh: Variant = sm_ov.get_shader_parameter("base_blend_h")
						if bbh != null and absf(float(bbh)) > 0.001:
							bad_crystal += 1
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
						elif m is BaseMaterial3D:
							base_hits += 1
						if m.next_pass != null:
							outline_hits += 1
						if m is ShaderMaterial:
							var sm: ShaderMaterial = m as ShaderMaterial
							if sm.shader != null and sm.shader.resource_path.ends_with("f1_crystal_cartoon.gdshader"):
								var bbh2: Variant = sm.get_shader_parameter("base_blend_h")
								if bbh2 != null and absf(float(bbh2)) > 0.001:
									bad_crystal += 1

	t.assert_gt(float(inspected), 0.0, "%s built visible materials (inspected=%d)" % [label, inspected])
	t.assert_eq(std_hits, 0, "%s zero StandardMaterial3D (inspected=%d)" % [label, inspected])
	t.assert_eq(base_hits, 0, "%s zero BaseMaterial3D (inspected=%d)" % [label, inspected])
	t.assert_eq(outline_hits, 0, "%s zero next_pass outlines" % label)
	t.assert_eq(dir_lights, 0, "%s zero DirectionalLight3D" % label)
	t.assert_eq(bad_crystal, 0, "%s crystal base_blend_h == 0.0" % label)
	t.assert_true(col_shapes >= 1, "%s has CollisionShape3D (got=%d)" % [label, col_shapes])
	t.assert_true(has_wp_shape, "%s has weakpoint CollisionShape3D" % label)
	t.assert_true(has_contact_shadow, "%s has ContactShadow" % label)
	return {
		"meshes": mesh_count,
		"inspected": inspected,
		"col_shapes": col_shapes,
	}


func _audit_loot_table(
	monster: Node,
	t: TestLibScript,
	label: String,
	required_items: Array[String] = [],
	guaranteed_items: Array[String] = []
) -> void:
	var table_var: Variant = monster.get("loot_table")
	if not (table_var is Array):
		t.fail_check("%s loot_table" % label, "expected Array loot_table")
		return
	var table: Array = table_var as Array
	t.assert_gt(float(table.size()), 0.0, "%s non-empty loot_table (n=%d)" % [label, table.size()])
	var seen: Dictionary = {}
	var bad_ids: Array[String] = []
	for entry_var in table:
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		var iid: String = str(entry.get("item_id", ""))
		if iid.is_empty() or not _valid_items.has(iid):
			bad_ids.append(iid)
		var chance: float = float(entry.get("chance", 0.0))
		var min_q: int = int(entry.get("min", 0))
		var max_q: int = int(entry.get("max", 0))
		seen[iid] = {"chance": chance, "min": min_q, "max": max_q}
		t.assert_true(min_q >= 1 and max_q >= min_q, "%s loot qty valid for %s (%d..%d)" % [label, iid, min_q, max_q])
		t.assert_true(chance > 0.0 and chance <= 1.0, "%s loot chance valid for %s (%.2f)" % [label, iid, chance])
	t.assert_eq(bad_ids.size(), 0, "%s all loot item_ids valid in items.json (bad=%s)" % [label, str(bad_ids)])
	for req in required_items:
		t.assert_true(seen.has(req), "%s loot includes %s" % [label, req])
	for g_id in guaranteed_items:
		var g_ok: bool = seen.has(g_id) and is_equal_approx(float(seen[g_id]["chance"]), 1.0) and int(seen[g_id]["min"]) >= 1
		t.assert_true(g_ok, "%s guaranteed drop %s (chance=1.0, min>=1)" % [label, g_id])


func _make_dummy_target(peer_id: int, pos: Vector3, hp: float = 100.0) -> Node3D:
	var n := Node3D.new()
	n.name = "DummyPeer_%d" % peer_id
	n.set_meta("peer_id", peer_id)
	n.position = pos
	var s := GDScript.new()
	s.source_code = """extends Node3D
var peer_id: int = %d
var current_hp: float = %.2f
var is_dead: bool = false
var last_damage: float = 0.0
var total_damage: float = 0.0
var hit_count: int = 0
var parry_next: bool = false
func apply_damage(pkt: Dictionary) -> Dictionary:
	var amt: float = float(pkt.get("amount", 0.0))
	if parry_next and bool(pkt.get("parryable", true)):
		parry_next = false
		return {"parried": true, "applied": 0.0}
	last_damage = amt
	total_damage += amt
	hit_count += 1
	current_hp = maxf(0.0, current_hp - amt)
	if current_hp <= 0.0:
		is_dead = true
	return {"parried": false, "applied": amt}
""" % [peer_id, hp]
	s.reload()
	n.set_script(s)
	return n


func _step_for(monster: Node, total_s: float, dt: float = 0.05) -> void:
	var elapsed: float = 0.0
	while elapsed < total_s:
		var step: float = minf(dt, total_s - elapsed)
		monster.call("step_ai", step)
		elapsed += step


func _count_loot_item(loot: Array, item_id: String) -> int:
	var total: int = 0
	for entry_var in loot:
		if entry_var is Dictionary:
			var ed: Dictionary = entry_var as Dictionary
			if str(ed.get("item_id", "")) == item_id:
				total += int(ed.get("count", 0))
	return total


# ---------------------------------------------------------------------------
# 1. Script Loads
# ---------------------------------------------------------------------------

func _test_script_loads(t: TestLibScript) -> void:
	var paths: Array[String] = [
		PATH_AI_BASE,
		PATH_SPAWNER,
		PATH_MOBS_B1,
		PATH_MOBS_B2,
		PATH_MOBS_B3,
		PATH_BOSS_1,
		PATH_BOSS_2,
		PATH_BOSS_3,
	]
	for p in paths:
		var gd: GDScript = _load_script(p, t, "load_%s" % p.get_file())
		t.assert_not_null(gd, "script instantiable: %s" % p.get_file())


# ---------------------------------------------------------------------------
# 2. GiantMonsterBase Core Mechanics
# ---------------------------------------------------------------------------

func _test_ai_base_core(t: TestLibScript) -> void:
	var base_gd: GDScript = _load_script(PATH_AI_BASE, t, "ai_base_load")
	if base_gd == null:
		return

	var m: Node = base_gd.new()
	m.set("auto_physics_process", false)
	m.set("max_hp", 280.0)
	m.set("current_hp", 280.0)
	m.set("max_poise", 110.0)
	m.call("set_base_stats", 500.0, 200.0)
	m.call("apply_coop_scaling", 1)
	t.assert_near(float(m.get("max_hp")), 500.0, 0.01, "set_base_stats before max_hp keeps 500 HP (#69/#71)")
	t.assert_near(float(m.get("max_poise")), 200.0, 0.01, "set_base_stats before max_poise keeps 200 poise (#69/#71)")

	# Co-op scaling 1..8 and cap at 8
	m.call("apply_coop_scaling", 4)
	t.assert_near(float(m.get("max_hp")), 500.0 * (1.0 + 0.40 * 3.0), 0.01, "4p HP scaling = 2.2x")
	t.assert_near(float(m.get("max_poise")), 200.0 * (1.0 + 0.25 * 3.0), 0.01, "4p poise scaling = 1.75x")
	m.call("apply_coop_scaling", 8)
	t.assert_near(float(m.get("max_hp")), 500.0 * (1.0 + 0.40 * 7.0), 0.01, "8p HP scaling = 3.8x")
	t.assert_near(float(m.get("max_poise")), 200.0 * (1.0 + 0.25 * 7.0), 0.01, "8p poise scaling = 2.75x")
	m.call("apply_coop_scaling", 12)
	t.assert_near(float(m.get("max_hp")), 500.0 * 3.8, 0.01, "12p clamps to 8p HP scaling")
	t.assert_eq(int(m.get("scaled_player_count")), 8, "scaled_player_count clamped to 8")
	m.call("apply_coop_scaling", 1)
	t.assert_near(float(m.get("max_hp")), 500.0, 0.01, "rescaling back to 1p restores 500 HP")

	# Threat table & leash
	m.set("leash_radius", 50.0)
	m.call("set_home_pos", Vector3.ZERO)
	m.call("set_world_pos", Vector3.ZERO)
	var p1: Node3D = _make_dummy_target(1, Vector3(10, 0, 0), 100.0)
	var p2: Node3D = _make_dummy_target(2, Vector3(15, 0, 0), 100.0)
	var p3_far: Node3D = _make_dummy_target(3, Vector3(90, 0, 0), 100.0)
	m.call("register_target_node", 1, p1)
	m.call("register_target_node", 2, p2)
	m.call("register_target_node", 3, p3_far)
	m.call("add_threat", 1, 50.0)
	m.call("add_threat", 2, 120.0)
	m.call("add_threat", 3, 999.0)
	t.assert_eq(int(m.call("get_highest_threat_peer_id")), 2, "highest threat inside leash picks peer 2")
	p2.set("is_dead", true)
	t.assert_eq(int(m.call("get_highest_threat_peer_id")), 1, "skips dead peer 2, picks peer 1")

	# Freed target check (without calling unregister first!)
	var p4_freed: Node3D = _make_dummy_target(4, Vector3(5, 0, 0), 100.0)
	m.call("register_target_node", 4, p4_freed)
	m.call("add_threat", 4, 500.0)
	p4_freed.free()
	var after_free_pid: int = int(m.call("get_highest_threat_peer_id"))
	t.assert_eq(after_free_pid, 1, "freed target skipped safely without script error")

	# Poise break -> kneel -> 2.0x weakpoint damage
	_attach_temp(m)
	m.call("setup_collision", 1.5, 6.0, true)
	var kneel_hits: Array = [0]
	var stun_hits: Array = [0]
	var strike_hits: Array = [0]
	var death_hits: Array = [0]
	m.connect("kneeled", func() -> void: kneel_hits[0] += 1)
	m.connect("stunned", func() -> void: stun_hits[0] += 1)
	m.connect("attack_strike", func(_o: Vector3, _r: float, _d: float, _p: float, _par: bool) -> void: strike_hits[0] += 1)
	m.connect("died", func(_mo: Node, _l: Array, _pos: Vector3) -> void: death_hits[0] += 1)

	var standing_wp_y: float = float(m.call("get_weakpoint_local_y"))
	var res_break: Dictionary = m.call("apply_damage", {
		"amount": 20.0,
		"poise": 205.0,
		"source_id": 1,
	})
	t.assert_true(bool(res_break.get("kneeled", false)), "poise break triggers kneel")
	t.assert_eq(str(m.get("state")), "kneel", "state enters kneel")
	t.assert_eq(int(kneel_hits[0]), 1, "kneeled signal emitted once")
	var kneel_wp_y: float = float(m.call("get_weakpoint_local_y"))
	t.assert_lt(kneel_wp_y, standing_wp_y, "kneel lowers weakpoint height (%.2f < %.2f)" % [kneel_wp_y, standing_wp_y])

	var res_wp: Dictionary = m.call("apply_damage", {
		"amount": 30.0,
		"poise": 0.0,
		"source_id": 1,
	})
	t.assert_true(bool(res_wp.get("is_weakpoint", false)), "hit during kneel counts as weakpoint")
	t.assert_near(float(res_wp.get("applied", 0.0)), 60.0, 0.01, "kneel weakpoint deals 2.0x damage")

	# Kneel expires after 3.8 s
	_step_for(m, 4.0)
	t.assert_ne(str(m.get("state")), "kneel", "kneel expires cleanly after duration")

	# Parry stun cancels pending windup attack (no ghost strike!)
	m.call("start_attack", "test_cleave", Vector3.ZERO, 8.0, 25.0, 10.0, 0.6, true)
	t.assert_eq(str(m.get("state")), "windup", "start_attack enters windup")
	t.assert_true(bool(m.call("stun_from_parry", 2.0)), "stun_from_parry returns true")
	t.assert_eq(str(m.get("state")), "parry_stun", "state enters parry_stun")
	t.assert_eq(int(stun_hits[0]), 1, "stunned signal emitted once")
	var res_counter: Dictionary = m.call("apply_damage", {"amount": 25.0, "poise": 0.0, "source_id": 1})
	t.assert_near(float(res_counter.get("applied", 0.0)), 50.0, 0.01, "parry_stun grants 2.0x counter damage")
	_step_for(m, 1.0)
	t.assert_eq(int(strike_hits[0]), 0, "no ghost attack_strike emitted after parry cancel")

	# Net state round-trip + NaN guard
	var ns: Dictionary = m.call("get_net_state")
	for k in ["uid", "monster_id", "pos", "yaw", "state", "phase", "hp", "max_hp", "poise", "max_poise", "is_boss", "is_dead"]:
		t.assert_has_key(ns, k, "net_state has key '%s'" % k)
	var prev_pos: Vector3 = m.call("get_world_pos")
	m.call("apply_net_state", {"pos": Vector3(NAN, INF, 0.0), "hp": NAN, "yaw": INF})
	t.assert_finite_vec3(m.call("get_world_pos"), "apply_net_state rejects NaN/Inf pos")
	t.assert_near(m.call("get_world_pos").x, prev_pos.x, 0.001, "NaN pos did not overwrite")

	# Death signal exactly once + loot
	var test_loot: Array[Dictionary] = [{"item_id": "stone", "min": 2, "max": 2, "chance": 1.0}]
	m.set("loot_table", test_loot)
	var d_res: Dictionary = m.call("apply_damage", {"amount": 9999.0, "poise": 0.0, "source_id": 1})
	t.assert_true(bool(d_res.get("dead", false)), "lethal hit kills monster")
	t.assert_eq(str(m.get("state")), "dead", "state is dead")
	t.assert_eq(int(death_hits[0]), 1, "died signal emitted once")
	t.assert_eq(_count_loot_item(d_res.get("loot", []), "stone"), 2, "loot table rolled on death")
	var d_res2: Dictionary = m.call("apply_damage", {"amount": 100.0, "poise": 0.0, "source_id": 1})
	t.assert_near(float(d_res2.get("applied", 0.0)), 0.0, 0.001, "post-death hit deals 0 dmg")
	t.assert_eq(int(death_hits[0]), 1, "died signal NOT duplicated")

	_free_obj(p1)
	_free_obj(p2)
	_free_obj(p3_far)
	_free_obj(m)


# ---------------------------------------------------------------------------
# 3. All 12 Biome Giants across 3 Biomes
# ---------------------------------------------------------------------------

func _test_biome_giants(t: TestLibScript) -> void:
	var b1_gd: GDScript = _load_script(PATH_MOBS_B1, t, "mobs_b1_load")
	var b2_gd: GDScript = _load_script(PATH_MOBS_B2, t, "mobs_b2_load")
	var b3_gd: GDScript = _load_script(PATH_MOBS_B3, t, "mobs_b3_load")
	if b1_gd == null or b2_gd == null or b3_gd == null:
		return

	var specs: Array[Dictionary] = [
		# Biome 0: Hollows (5)
		{"script": b1_gd, "fn": "create_cave_boar", "id": "cave_boar", "biome": 0, "hp": 55.0, "poise": 38.0, "height": 1.6, "flying": false, "passive": true, "loot": ["boar_hide", "raw_meat"]},
		{"script": b1_gd, "fn": "create_forest_stag", "id": "forest_stag", "biome": 0, "hp": 48.0, "poise": 28.0, "height": 2.15, "flying": false, "passive": true, "loot": ["stag_hide", "stag_meat", "ancient_bone"]},
		{"script": b1_gd, "fn": "create_stone_back_brute", "id": "stone_back_brute", "biome": 0, "hp": 280.0, "poise": 110.0, "height": 6.0, "flying": false, "passive": false, "loot": ["stone", "copper_ore", "aether_shard", "monster_fang"]},
		{"script": b1_gd, "fn": "create_hollow_warlord", "id": "hollow_warlord", "biome": 0, "hp": 420.0, "poise": 140.0, "height": 9.0, "flying": false, "passive": false, "loot": ["copper_ore", "boar_hide", "aether_shard", "ancient_bone"]},
		{"script": b1_gd, "fn": "create_cliff_stalker", "id": "cliff_stalker", "biome": 0, "hp": 520.0, "poise": 160.0, "height": 12.0, "flying": false, "passive": false, "loot": ["chitin_shard", "monster_fang", "aether_shard"]},
		# Biome 1: Mycelial (4)
		{"script": b2_gd, "fn": "create_sporeling", "id": "sporeling", "biome": 1, "hp": 110.0, "poise": 42.0, "height": 2.2, "flying": false, "passive": false, "loot": ["luminous_spore", "jade_cap"]},
		{"script": b2_gd, "fn": "create_rotcap_brute", "id": "rotcap_brute", "biome": 1, "hp": 680.0, "poise": 220.0, "height": 10.0, "flying": false, "passive": false, "loot": ["jade_cap", "rose_cap", "carapace", "spore_crown"]},
		{"script": b2_gd, "fn": "create_abyssal_moth", "id": "abyssal_moth", "biome": 1, "hp": 580.0, "poise": 180.0, "height": 14.0, "flying": true, "passive": false, "loot": ["luminous_spore", "carapace", "spore_crown"]},
		{"script": b2_gd, "fn": "create_splitjaw_serpent", "id": "splitjaw_serpent", "biome": 1, "hp": 950.0, "poise": 260.0, "height": 28.0, "flying": true, "passive": false, "loot": ["serpent_scale", "monster_fang", "aether_silver_ore", "spore_crown"]},
		# Biome 2: Gilded (5)
		{"script": b3_gd, "fn": "create_frost_wolf", "id": "frost_wolf", "biome": 2, "hp": 190.0, "poise": 70.0, "height": 1.5, "flying": false, "passive": false, "loot": ["fine_leather", "stag_meat", "monster_fang"]},
		{"script": b3_gd, "fn": "create_crypt_scarab", "id": "crypt_scarab", "biome": 2, "hp": 240.0, "poise": -1.0, "height": 2.4, "flying": false, "passive": false, "loot": ["chitin_shard", "carapace", "obsidian_gold"]},
		{"script": b3_gd, "fn": "create_ushabti_colossus", "id": "ushabti_colossus", "biome": 2, "hp": 1150.0, "poise": 340.0, "height": 11.0, "flying": false, "passive": false, "loot": ["sunsteel_ore", "crypt_linen", "ancient_bone", "pharaoh_relic"]},
		{"script": b3_gd, "fn": "create_scarab_juggernaut", "id": "scarab_juggernaut", "biome": 2, "hp": 1280.0, "poise": 380.0, "height": 10.0, "flying": false, "passive": false, "loot": ["carapace", "chitin_shard", "obsidian_gold", "pharaoh_relic"]},
		{"script": b3_gd, "fn": "create_gilded_falcon_titan", "id": "gilded_falcon_titan", "biome": 2, "hp": 920.0, "poise": 260.0, "height": 16.0, "flying": true, "passive": false, "loot": ["golden_lotus", "sunsteel_ore", "ancient_bone", "pharaoh_relic"]},
	]

	for spec in specs:
		var cls_gd: GDScript = spec["script"] as GDScript
		var fn_name: String = str(spec["fn"])
		var mid: String = str(spec["id"])
		var m_var: Variant = cls_gd.call(fn_name, Vector3(0.0, 10.0, 0.0))
		if not t.assert_true(m_var is Node, "%s factory returned Node" % mid):
			continue
		var m: Node = m_var as Node
		m.set("auto_physics_process", false)
		_attach_temp(m)

		t.assert_eq(str(m.get("monster_id")), mid, "%s monster_id" % mid)
		t.assert_eq(int(m.get("biome_id")), int(spec["biome"]), "%s biome_id" % mid)
		t.assert_false(bool(m.get("is_boss")), "%s is_boss == false" % mid)
		t.assert_near(float(m.get("max_hp")), float(spec["hp"]), 0.01, "%s max_hp=%.0f" % [mid, float(spec["hp"])])
		if float(spec["poise"]) > 0.0:
			t.assert_near(float(m.get("max_poise")), float(spec["poise"]), 0.01, "%s max_poise=%.0f" % [mid, float(spec["poise"])])
		else:
			t.assert_gt(float(m.get("max_poise")), 0.0, "%s max_poise > 0" % mid)
		t.assert_eq(bool(m.get("is_flying")), bool(spec["flying"]), "%s is_flying" % mid)
		t.assert_eq(bool(m.get("is_passive_until_hit")), bool(spec["passive"]), "%s is_passive_until_hit" % mid)

		_audit_slime_style(m, t, mid)
		var req_loot: Array[String] = []
		for r in spec["loot"]:
			req_loot.append(str(r))
		_audit_loot_table(m, t, mid, req_loot)

		# Verify poise break -> kneel -> 2.0x -> parry stun -> clean died signal
		var max_p: float = float(m.get("max_poise"))
		var kr: Dictionary = m.call("apply_damage", {"amount": 1.0, "poise": max_p + 5.0, "source_id": 1})
		t.assert_true(bool(kr.get("kneeled", false)), "%s poise break enters kneel" % mid)
		var wr: Dictionary = m.call("apply_damage", {"amount": 10.0, "poise": 0.0, "source_id": 1})
		t.assert_near(float(wr.get("applied", 0.0)), 20.0, 0.01, "%s kneel weakpoint = 2.0x" % mid)
		t.assert_true(bool(m.call("stun_from_parry", 1.5)), "%s parry stun works" % mid)
		var died_flag: Array = [false]
		m.connect("died", func(_mo: Node, _l: Array, _pos: Vector3) -> void: died_flag[0] = true)
		m.call("apply_damage", {"amount": float(spec["hp"]) * 10.0, "poise": 0.0, "source_id": 1})
		t.assert_true(bool(died_flag[0]), "%s emits died cleanly" % mid)

		_free_obj(m)

	# Verify spawn tables return expected counts (Hollows=5, Mycelial=4, Gilded=5)
	for entry in [[b1_gd, "MobsHollows", 5], [b2_gd, "MobsMycelial", 4], [b3_gd, "MobsGilded", 5]]:
		var expected_cnt: int = int(entry[2])
		var tbl: Array = (entry[0] as GDScript).call("get_spawn_table")
		t.assert_eq(tbl.size(), expected_cnt, "%s.get_spawn_table() has %d entries" % [str(entry[1]), expected_cnt])
		for row_var in tbl:
			var row: Dictionary = row_var as Dictionary
			var ok_row: bool = (
				not str(row.get("monster_id", "")).is_empty()
				and row.get("factory", null) is Callable
				and (row["factory"] as Callable).is_valid()
				and float(row.get("weight", 0.0)) > 0.0
			)
			t.assert_true(ok_row, "%s spawn row valid: %s" % [str(entry[1]), str(row.get("monster_id", ""))])


# ---------------------------------------------------------------------------
# 3b. Wave B Fauna AI (ForestStag, FrostWolf) & Baku GLB Mounts
# ---------------------------------------------------------------------------

func _test_wave_b_fauna_and_baku_mounts(t: TestLibScript) -> void:
	var b1_gd: GDScript = _load_script(PATH_MOBS_B1, t, "waveb_mobs_b1")
	var b3_gd: GDScript = _load_script(PATH_MOBS_B3, t, "waveb_mobs_b3")
	if b1_gd == null or b3_gd == null:
		return

	# Forest Stag: skittish prey AI + drops + GLB mount
	var stag: Node = b1_gd.call("create_forest_stag", Vector3.ZERO)
	stag.set("auto_physics_process", false)
	_attach_temp(stag)
	t.assert_eq(str(stag.get("monster_id")), "forest_stag", "forest_stag monster_id")
	t.assert_true(bool(stag.get("is_skittish_prey")), "forest_stag is_skittish_prey == true")
	t.assert_gt(float(stag.get("flee_radius_m")), 0.0, "forest_stag flee_radius_m > 0")
	_audit_loot_table(stag, t, "forest_stag_waveb", ["stag_hide", "stag_meat", "ancient_bone"])
	t.assert_not_null(stag.find_child("ForestStagModel", true, false), "forest_stag mounts ForestStagModel GLB")

	var player_dummy: Node3D = _make_dummy_target(42, Vector3(40.0, 0.0, 0.0), 100.0)
	_attach_temp(player_dummy)
	stag.call("register_target_node", 42, player_dummy)
	_step_for(stag, 0.25)
	t.assert_false(bool(stag.call("get_is_fleeing")), "forest_stag calm when player is far outside flee_radius")

	# Move player inside flee_radius_m (16 m) and step AI: stag should flee away (-X).
	# Note: inside a single-frame SceneTree test, move_and_slide() does not advance
	# without a physics tick, so verify both flee state and velocity vector away from player.
	player_dummy.position = Vector3(5.0, 0.0, 0.0)
	_step_for(stag, 0.45)
	t.assert_true(bool(stag.call("get_is_fleeing")), "forest_stag flees when player approaches")
	var flee_vel: Vector3 = stag.get("velocity") as Vector3
	t.assert_lt(flee_vel.x, -1.0, "forest_stag flees away from approaching player (vel.x=%.2f)" % flee_vel.x)
	_free_obj(player_dummy)
	_free_obj(stag)

	# Frost Wolf: monster_id, drops, GLB mount & Slime Style
	var wolf: Node = b3_gd.call("create_frost_wolf", Vector3.ZERO)
	wolf.set("auto_physics_process", false)
	_attach_temp(wolf)
	t.assert_eq(str(wolf.get("monster_id")), "frost_wolf", "frost_wolf monster_id")
	_audit_loot_table(wolf, t, "frost_wolf_waveb", ["fine_leather", "stag_meat", "monster_fang"])
	t.assert_not_null(wolf.find_child("FrostWolfModel", true, false), "frost_wolf mounts FrostWolfModel GLB")
	_audit_slime_style(wolf, t, "frost_wolf_baku_glb")
	_free_obj(wolf)

	# Verify Baku GLB mounts on forest_boar, stone_brute, cliff_stalker
	var glb_checks: Array[Dictionary] = [
		{"fn": "create_cave_boar", "model": "ForestBoarModel", "label": "forest_boar"},
		{"fn": "create_stone_back_brute", "model": "StoneBruteModel", "label": "stone_brute"},
		{"fn": "create_cliff_stalker", "model": "CliffStalkerModel", "label": "cliff_stalker"},
	]
	for chk: Dictionary in glb_checks:
		var m: Node = b1_gd.call(str(chk["fn"]), Vector3.ZERO)
		m.set("auto_physics_process", false)
		_attach_temp(m)
		var model_node: Node = m.find_child(str(chk["model"]), true, false)
		t.assert_not_null(model_node, "%s mounts sculpted Baku GLB (%s)" % [str(chk["label"]), str(chk["model"])])
		_audit_slime_style(m, t, "%s_baku_glb" % str(chk["label"]))
		_free_obj(m)


# ---------------------------------------------------------------------------
# 4. Boss 1 — Aether Colossus
# ---------------------------------------------------------------------------

func _test_boss_aether_colossus(t: TestLibScript) -> void:
	var gd: GDScript = _load_script(PATH_BOSS_1, t, "boss1_load")
	var lm_gd: GDScript = _load_script(PATH_LIGHT_BUDGET, t, "boss1_light_mgr")
	if gd == null:
		return

	var lm: Node = lm_gd.new() if lm_gd != null else null
	if lm != null:
		_attach_temp(lm)

	var boss: Node = gd.call("create", Vector3(0.0, 0.0, 0.0), lm)
	boss.set("auto_physics_process", false)
	_attach_temp(boss)

	t.assert_true(bool(boss.get("is_boss")), "boss1 is_boss == true")
	t.assert_eq(int(boss.get("biome_id")), 0, "boss1 biome_id == HOLLOWS")
	t.assert_near(float(boss.get("approx_height_m")), 18.0, 0.1, "boss1 height 18m")
	t.assert_near(float(boss.get("max_hp")), 2400.0, 0.1, "boss1 max_hp 2400")
	t.assert_near(float(boss.get("max_poise")), 420.0, 0.1, "boss1 max_poise 420")
	t.assert_near(float(boss.get("aggro_radius")), 95.0, 0.1, "boss1 aggro_radius 95")
	t.assert_near(float(boss.get("kneel_duration_s")), 4.2, 0.01, "boss1 kneel_duration_s 4.2")

	_audit_slime_style(boss, t, "boss1_aether_colossus")
	_audit_loot_table(
		boss, t, "boss1_aether_colossus",
		["colossus_heartstone", "trophy_aether_colossus", "copper_ore", "aether_shard"],
		["colossus_heartstone", "trophy_aether_colossus"]
	)

	var core_light: OmniLight3D = boss.call("get_core_light") as OmniLight3D
	t.assert_not_null(core_light, "boss1 has cyan OmniLight3D")
	if core_light != null:
		t.assert_false(core_light.shadow_enabled, "boss1 core light shadow_enabled == false")

	# Attacks: slam (16m), cleave (13m parryable), boulder throw
	boss.call("trigger_ground_slam")
	var last_tg: Dictionary = boss.get("last_telegraph")
	t.assert_near(float(last_tg.get("radius", 0.0)), 16.0, 0.1, "boss1 ground slam radius 16m")
	t.assert_false(bool(boss.get("active_attack_parryable")), "boss1 ground slam unparryable")

	boss.call("trigger_arm_cleave", Vector3(0, 0, -10))
	last_tg = boss.get("last_telegraph")
	t.assert_near(float(last_tg.get("radius", 0.0)), 13.0, 0.1, "boss1 arm cleave radius 13m")
	t.assert_true(bool(boss.get("active_attack_parryable")), "boss1 arm cleave parryable")
	t.assert_true(bool(boss.call("stun_from_parry", 2.0)), "boss1 cleave parry-stuns cleanly")

	var boulders: Array = [0]
	boss.connect("boulder_thrown", func(_b: Node, _o: Vector3, _tp: Vector3) -> void: boulders[0] += 1)
	boss.call("trigger_boulder_throw", Vector3(0, 2, -25))
	_step_for(boss, 1.8)
	t.assert_gt(float(boulders[0]), 0.0, "boss1 boulder_thrown emitted")

	# Kneel + Phase 2 (< 50%) + Guaranteed drops
	var phases: Array = []
	var died_loot: Array = []
	boss.connect("phase_changed", func(p: int) -> void: phases.append(p))
	boss.connect("died", func(_mo: Node, loot: Array, _pos: Vector3) -> void: died_loot.append(loot))

	var kr: Dictionary = boss.call("apply_damage", {"amount": 1300.0, "poise": 430.0, "source_id": 1})
	t.assert_true(bool(kr.get("kneeled", false)), "boss1 poise break kneels")
	t.assert_eq(int(boss.get("phase")), 2, "boss1 enters phase 2 below 50% HP")
	t.assert_true(phases.has(2), "boss1 emitted phase_changed(2)")
	var wr: Dictionary = boss.call("apply_damage", {"amount": 50.0, "poise": 0.0, "source_id": 1})
	t.assert_near(float(wr.get("applied", 0.0)), 100.0, 0.01, "boss1 kneel weakpoint = 2.0x")

	boss.call("apply_damage", {"amount": 5000.0, "poise": 0.0, "source_id": 1})
	t.assert_eq(died_loot.size(), 1, "boss1 died signal emitted once")
	if died_loot.size() == 1:
		var loot_list: Array = died_loot[0] as Array
		t.assert_eq(_count_loot_item(loot_list, "colossus_heartstone"), 1, "boss1 drops colossus_heartstone")
		t.assert_eq(_count_loot_item(loot_list, "trophy_aether_colossus"), 1, "boss1 drops trophy_aether_colossus")

	_free_obj(boss)
	_free_obj(lm)


# ---------------------------------------------------------------------------
# 5. Boss 2 — Mycelia Sovereign
# ---------------------------------------------------------------------------

func _test_boss_mycelia_sovereign(t: TestLibScript) -> void:
	var gd: GDScript = _load_script(PATH_BOSS_2, t, "boss2_load")
	if gd == null:
		return

	var boss: Node = gd.call("create", Vector3(0.0, 0.0, 0.0), null)
	boss.set("auto_physics_process", false)
	_attach_temp(boss)

	t.assert_true(bool(boss.get("is_boss")), "boss2 is_boss == true")
	t.assert_eq(int(boss.get("biome_id")), 1, "boss2 biome_id == MYCELIAL")
	t.assert_near(float(boss.get("approx_height_m")), 20.0, 0.1, "boss2 height 20m")
	t.assert_near(float(boss.get("max_hp")), 5200.0, 0.1, "boss2 max_hp 5200")
	t.assert_near(float(boss.get("max_poise")), 680.0, 0.1, "boss2 max_poise 680")
	t.assert_near(float(boss.get("aggro_radius")), 105.0, 0.1, "boss2 aggro_radius 105")

	_audit_slime_style(boss, t, "boss2_mycelia_sovereign")
	_audit_loot_table(
		boss, t, "boss2_mycelia_sovereign",
		["sovereign_resin_core", "trophy_mycelia_sovereign", "aether_silver_ore", "luminous_spore", "jade_cap"],
		["sovereign_resin_core", "trophy_mycelia_sovereign"]
	)

	var p1_col: Color = boss.call("get_phase_color", 1)
	var p2_col: Color = boss.call("get_phase_color", 2)
	t.assert_ne(p1_col, p2_col, "boss2 phase color shifts jade -> rose-crimson")
	t.assert_gt(p1_col.g, p1_col.r, "boss2 P1 color jade-dominant")
	t.assert_gt(p2_col.r, p2_col.g, "boss2 P2 color rose-crimson-dominant")

	var summons: Array = []
	var pools: Array = [0]
	var vents: Array = [0]
	var phases: Array = []
	var died_loot: Array = []
	boss.connect("summon_requested", func(mid: String, cnt: int) -> void: summons.append({"id": mid, "count": cnt}))
	boss.connect("toxic_pool_spawned", func(_p: Vector3, _r: float, _d: float, _dps: float) -> void: pools[0] += 1)
	boss.connect("spore_vent_detonated", func(_p: Vector3, _r: float, _d: float) -> void: vents[0] += 1)
	boss.connect("phase_changed", func(p: int) -> void: phases.append(p))
	boss.connect("died", func(_mo: Node, loot: Array, _pos: Vector3) -> void: died_loot.append(loot))

	# Tendril Slam (18m, parryable)
	boss.call("force_attack", "tendril_slam", Vector3(0, 0, -12))
	var tg: Dictionary = boss.get("last_telegraph")
	t.assert_near(float(tg.get("radius", 0.0)), 18.0, 0.1, "boss2 tendril slam radius 18m")
	t.assert_true(bool(boss.get("active_attack_parryable")), "boss2 tendril slam parryable")
	t.assert_true(bool(boss.call("stun_from_parry", 1.5)), "boss2 tendril slam parry-stuns")

	# Spore-Vent Pillars (3..5 delayed bursts)
	boss.call("force_attack", "spore_vent_pillars", Vector3(0, 0, -10))
	_step_for(boss, 0.1)
	var vent_cnt: int = (boss.call("get_pending_vents") as Array).size()
	t.assert_true(vent_cnt >= 3 and vent_cnt <= 5, "boss2 spawns 3..5 spore vents (got=%d)" % vent_cnt)
	_step_for(boss, 3.5)
	t.assert_true(int(vents[0]) >= 3, "boss2 spore vents detonate (got=%d)" % int(vents[0]))

	# Toxic Caustic Pool + ticking DoT on ground target
	var victim: Node3D = _make_dummy_target(7, Vector3(0, 0, -10), 200.0)
	_attach_temp(victim)
	boss.call("register_target_node", 7, victim)
	boss.call("force_attack", "toxic_caustic_pool", Vector3(0, 0, -10))
	_step_for(boss, 2.6)
	t.assert_gt(float(pools[0]), 0.0, "boss2 toxic_pool_spawned emitted")
	t.assert_gt(float(victim.get("total_damage")), 0.0, "boss2 toxic pool deals ticking DoT inside pool")

	# Summon at 65%, Phase 2 at 50%, Summon at 30%, Kneel 2.0x, Guaranteed drops
	boss.call("apply_damage", {"amount": 2000.0, "poise": 0.0, "source_id": 7}) # ~61.5% HP
	t.assert_eq(summons.size(), 1, "boss2 summon_requested at <=65% HP")
	if summons.size() >= 1:
		t.assert_eq(str(summons[0]["id"]), "sporeling", "boss2 summons sporeling")

	var kr: Dictionary = boss.call("apply_damage", {"amount": 900.0, "poise": 700.0, "source_id": 7}) # ~44.2% HP
	t.assert_true(bool(kr.get("kneeled", false)), "boss2 poise break kneels")
	t.assert_eq(int(boss.get("phase")), 2, "boss2 enters phase 2 below 50% HP")
	t.assert_true(phases.has(2), "boss2 emitted phase_changed(2)")
	var wr: Dictionary = boss.call("apply_damage", {"amount": 40.0, "poise": 0.0, "source_id": 7})
	t.assert_near(float(wr.get("applied", 0.0)), 80.0, 0.01, "boss2 kneel weakpoint = 2.0x")

	boss.call("apply_damage", {"amount": 1000.0, "poise": 0.0, "source_id": 7}) # ~23.5% HP
	t.assert_eq(summons.size(), 2, "boss2 second summon_requested at <=30% HP")

	boss.call("apply_damage", {"amount": 9000.0, "poise": 0.0, "source_id": 7})
	t.assert_eq(died_loot.size(), 1, "boss2 died signal emitted once")
	if died_loot.size() == 1:
		var loot_list: Array = died_loot[0] as Array
		t.assert_eq(_count_loot_item(loot_list, "sovereign_resin_core"), 1, "boss2 drops sovereign_resin_core")
		t.assert_eq(_count_loot_item(loot_list, "trophy_mycelia_sovereign"), 1, "boss2 drops trophy_mycelia_sovereign")

	_free_obj(victim)
	_free_obj(boss)


# ---------------------------------------------------------------------------
# 6. Boss 3 — Khafre, Sunless Colossus
# ---------------------------------------------------------------------------

func _test_boss_khafre(t: TestLibScript) -> void:
	var gd: GDScript = _load_script(PATH_BOSS_3, t, "boss3_load")
	if gd == null:
		return

	var boss: Node = gd.call("create", Vector3(0.0, 0.0, 0.0), 1)
	boss.set("auto_physics_process", false)
	_attach_temp(boss)

	t.assert_true(bool(boss.get("is_boss")), "boss3 is_boss == true")
	t.assert_eq(int(boss.get("biome_id")), 2, "boss3 biome_id == GILDED")
	t.assert_near(float(boss.get("approx_height_m")), 24.0, 0.1, "boss3 height 24m")
	t.assert_near(float(boss.get("max_hp")), 9600.0, 0.1, "boss3 max_hp 9600")
	t.assert_near(float(boss.get("max_poise")), 920.0, 0.1, "boss3 max_poise 920")
	t.assert_near(float(boss.get("aggro_radius")), 115.0, 0.1, "boss3 aggro_radius 115")

	_audit_slime_style(boss, t, "boss3_khafre")
	_audit_loot_table(
		boss, t, "boss3_khafre",
		["crown_of_khafre", "trophy_khafre", "sunsteel_ore", "obsidian_gold", "golden_lotus"],
		["crown_of_khafre", "trophy_khafre"]
	)

	var halberd_mats: Array = boss.call("get_halberd_materials")
	t.assert_gt(float(halberd_mats.size()), 0.0, "boss3 halberd attached with ShaderMaterials")
	var p1_em: String = str(boss.call("get_phase_emissive_path", 1))
	var p2_em: String = str(boss.call("get_phase_emissive_path", 2))
	var p3_em: String = str(boss.call("get_phase_emissive_path", 3))
	t.assert_true(p1_em != p2_em and p2_em != p3_em, "boss3 has distinct P1/P2/P3 emissive textures")
	t.assert_true(ResourceLoader.exists(p1_em) and ResourceLoader.exists(p2_em) and ResourceLoader.exists(p3_em), "boss3 P1/P2/P3 emissive textures exist")

	var phases: Array = []
	var rings: Array = []
	var fissures: Array = [0]
	var died_loot: Array = []
	boss.connect("phase_changed", func(p: int) -> void: phases.append(p))
	boss.connect("shockwave_ring_emitted", func(_o: Vector3, r: float, _d: float, _idx: int) -> void: rings.append(r))
	boss.connect("fissure_burst_spawned", func(_p: Vector3, _r: float, _del: float, _d: float) -> void: fissures[0] += 1)
	boss.connect("died", func(_mo: Node, loot: Array, _pos: Vector3) -> void: died_loot.append(loot))

	var victim: Node3D = _make_dummy_target(9, Vector3(0, 0, -12), 500.0)
	_attach_temp(victim)
	boss.call("register_target_node", 9, victim)

	# Phase 2 (< 66.7% HP)
	boss.call("apply_damage", {"amount": 3600.0, "poise": 0.0, "source_id": 9}) # 6000 HP = 62.5%
	t.assert_eq(int(boss.get("phase")), 2, "boss3 enters phase 2 below 66.7% HP")
	t.assert_true(phases.has(2), "boss3 emitted phase_changed(2)")

	# Trigger Phase 2 attacks until we observe triple golden shockwave rings (10, 18, 26)
	boss.set("state", "chase")
	for _cyc in range(3):
		if rings.size() >= 3:
			break
		boss.call("_on_choose_attack", victim.position, 12.0)
		_step_for(boss, 4.0)
	t.assert_true(rings.has(10.0) and rings.has(18.0) and rings.has(26.0), "boss3 P2 emits 10/18/26m shockwave rings (got=%s)" % str(rings))

	# Kneel & 2.0x weakpoint damage
	var kr: Dictionary = boss.call("apply_damage", {"amount": 50.0, "poise": 950.0, "source_id": 9})
	t.assert_true(bool(kr.get("kneeled", false)), "boss3 poise break kneels")
	var wr: Dictionary = boss.call("apply_damage", {"amount": 60.0, "poise": 0.0, "source_id": 9})
	t.assert_near(float(wr.get("applied", 0.0)), 120.0, 0.01, "boss3 kneel weakpoint = 2.0x")

	# Phase 3 (< 33.3% HP) + blazing emissive_cover == 1.0 + 5 molten fissures
	# Note: Khafre is kneeling (2.0x weakpoint!), so 1800 raw = 3600 applied (5830 -> 2230 HP = 23.2%)
	boss.call("apply_damage", {"amount": 1800.0, "poise": 0.0, "source_id": 9})
	t.assert_eq(int(boss.get("phase")), 3, "boss3 enters phase 3 below 33.3% HP")
	t.assert_true(phases.has(3), "boss3 emitted phase_changed(3)")

	var body_mats: Array = boss.call("get_body_materials")
	t.assert_gt(float(body_mats.size()), 0.0, "boss3 has body ShaderMaterials")
	if body_mats.size() > 0 and body_mats[0] is ShaderMaterial:
		var ec: Variant = (body_mats[0] as ShaderMaterial).get_shader_parameter("emissive_cover")
		t.assert_near(float(ec), 1.0, 0.01, "boss3 P3 emissive_cover boosted to 1.0")

	boss.set("state", "chase")
	for _cyc3 in range(3):
		if int(fissures[0]) >= 5:
			break
		boss.call("_on_choose_attack", victim.position, 12.0)
		_step_for(boss, 4.5)
	t.assert_true(int(fissures[0]) >= 5, "boss3 P3 spawns >=5 molten fissures (got=%d)" % int(fissures[0]))

	# Guaranteed drops on death
	boss.call("apply_damage", {"amount": 15000.0, "poise": 0.0, "source_id": 9})
	t.assert_eq(died_loot.size(), 1, "boss3 died signal emitted once")
	if died_loot.size() == 1:
		var loot_list: Array = died_loot[0] as Array
		t.assert_eq(_count_loot_item(loot_list, "crown_of_khafre"), 1, "boss3 drops crown_of_khafre")
		t.assert_eq(_count_loot_item(loot_list, "trophy_khafre"), 1, "boss3 drops trophy_khafre")

	_free_obj(victim)
	_free_obj(boss)


# ---------------------------------------------------------------------------
# 7. MonsterSpawner
# ---------------------------------------------------------------------------

func _test_monster_spawner(t: TestLibScript) -> void:
	var sp_gd: GDScript = _load_script(PATH_SPAWNER, t, "spawner_load")
	var wg_gd: GDScript = _load_script(PATH_WORLD_GEN, t, "world_gen_load")
	var b1_gd: GDScript = _load_script(PATH_MOBS_B1, t, "sp_b1_load")
	var b2_gd: GDScript = _load_script(PATH_MOBS_B2, t, "sp_b2_load")
	var b3_gd: GDScript = _load_script(PATH_MOBS_B3, t, "sp_b3_load")
	var boss1_gd: GDScript = _load_script(PATH_BOSS_1, t, "sp_boss1_load")
	if sp_gd == null or wg_gd == null or b1_gd == null or b2_gd == null or b3_gd == null or boss1_gd == null:
		return

	var wg: Object = wg_gd.new()
	var spawner: Node = sp_gd.new()
	_attach_temp(spawner)
	spawner.call("setup", wg, null, 1)
	spawner.call("register_biome_table", 0, b1_gd.call("get_spawn_table"))
	spawner.call("register_biome_table", 1, b2_gd.call("get_spawn_table"))
	spawner.call("register_biome_table", 2, b3_gd.call("get_spawn_table"))

	t.assert_eq(int(spawner.get("max_active_giants")), 18, "spawner default MAX_ACTIVE_GIANTS == 18")

	# Load many chunks across grid to hit 18-cap
	for cx in range(-4, 5):
		for cz in range(-4, 5):
			spawner.call("on_chunk_loaded", Vector2i(cx, cz), -1)

	var active_after_fill: int = int(spawner.call("get_active_count"))
	t.assert_eq(active_after_fill, 18, "spawner enforces cap at 18 active giants (got=%d)" % active_after_fill)

	# Boss bypasses the 18-giant cap
	var altar_pos: Vector3 = wg.call("get_boss_altar_pos", 0)
	var boss_node: Node = spawner.call("spawn_boss", "aether_colossus", Callable(boss1_gd, "create"), altar_pos, 4)
	t.assert_not_null(boss_node, "spawn_boss succeeded while at 18-cap")
	if boss_node != null:
		t.assert_true(bool(boss_node.get("is_boss")), "spawned boss marked is_boss")
		t.assert_near(float(boss_node.get("max_hp")), 2400.0 * 2.2, 0.5, "spawn_boss applied 4p scaling")
	t.assert_eq(int(spawner.call("get_active_count")), 19, "active count is 18 giants + 1 boss")
	t.assert_eq((spawner.call("get_active_bosses") as Array).size(), 1, "get_active_bosses returns 1")

	# Far despawn removes non-bosses, NEVER despawns boss
	var far_peers: Array[Vector3] = [Vector3(5000.0, 0.0, 5000.0)]
	var despawned: int = int(spawner.call("despawn_far_monsters", far_peers, 250.0))
	t.assert_eq(despawned, 18, "despawn_far_monsters removed all 18 distant giants")
	t.assert_eq(int(spawner.call("get_active_count")), 1, "boss survived far despawn")
	t.assert_true(is_instance_valid(boss_node), "boss node still valid after far despawn")

	# Rescale active monsters
	spawner.call("rescale_active_monsters", 2)
	if boss_node != null and is_instance_valid(boss_node):
		t.assert_near(float(boss_node.get("max_hp")), 2400.0 * 1.4, 0.5, "rescale_active_monsters updated boss HP to 2p")

	# Chunk unload never removes boss; removes non-bosses
	var c_test := Vector2i(2, 2)
	var spawned_chunk: Array = spawner.call("on_chunk_loaded", c_test, 0)
	t.assert_gt(float(spawned_chunk.size()), 0.0, "reloaded chunk spawned monsters")
	var removed_chunk: int = int(spawner.call("on_chunk_unloaded", c_test))
	t.assert_eq(removed_chunk, spawned_chunk.size(), "on_chunk_unloaded removed chunk's non-bosses")
	t.assert_eq(int(spawner.call("get_active_count")), 1, "boss survived chunk unload")

	# Determinism: reloading the same unloaded chunk picks the exact same monster_id
	var reloaded_chunk: Array = spawner.call("on_chunk_loaded", c_test, 0)
	t.assert_eq(reloaded_chunk.size(), spawned_chunk.size(), "reloaded chunk deterministic count")
	if reloaded_chunk.size() > 0 and spawned_chunk.size() > 0:
		t.assert_eq(
			str((reloaded_chunk[0] as Node).get("monster_id")),
			str((spawned_chunk[0] as Node).get("monster_id")),
			"reloaded chunk deterministic monster_id"
		)
	spawner.call("on_chunk_unloaded", c_test)

	# Flying Y preservation (freshly unloaded chunk (-3, -3) via far despawn)
	var fly_factory: Callable = Callable(b2_gd, "create_abyssal_moth")
	var fly_table: Array[Dictionary] = [{"monster_id": "abyssal_moth", "factory": fly_factory, "weight": 1.0, "min_count": 1, "max_count": 1}]
	spawner.call("register_biome_table", 1, fly_table)
	var fly_coord := Vector2i(-3, -3)
	spawner.call("on_chunk_unloaded", fly_coord)
	var fly_list: Array = spawner.call("on_chunk_loaded", fly_coord, 1)
	t.assert_gt(float(fly_list.size()), 0.0, "flying moth spawned in chunk (-3, -3)")
	if fly_list.size() >= 1:
		var moth: Node = fly_list[0] as Node
		var mp: Vector3 = moth.call("get_world_pos")
		var gy: float = float(wg.call("sample_height", mp.x, mp.z))
		t.assert_gt(mp.y, gy + 1.0, "flying moth spawn Y preserved above terrain (y=%.2f ground=%.2f)" % [mp.y, gy])

	spawner.call("clear_all", true)
	t.assert_eq(int(spawner.call("get_active_count")), 0, "clear_all(true) emptied spawner")
	_free_obj(spawner)
