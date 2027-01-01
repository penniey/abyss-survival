extends SceneTree

## Headless 4-shard test orchestrator for Abyssal Vale.
## Usage:
##   godot --headless --path /home/antigravity/abyss_survival -s res://tests/run_all_tests.gd -- --shard=0/4

const TestLibScript := preload("res://tests/test_runner_lib.gd")

# Registered suites grouped by canonical 4-shard layout.
# Shard 0: Wave 1 world / art / env / generators
# Shard 1: Wave 1 combat / movement / rig + future wave2 monsters
# Shard 2: Wave 1 data / inv / save / net + future wave2 survival
# Shard 3: Future multiplayer / soak / E2E progression
const SUITES: Array[Dictionary] = [
	{
		"shard": 0,
		"name": "wave1_world_art_env_gen",
		"path": "res://tests/test_wave1.gd",
		"methods": [
			"test_world_gen_biomes",
			"test_slime_style_and_env",
			"test_chunks_foliage_stones",
		],
		"optional": false,
	},
	{
		"shard": 1,
		"name": "wave1_player_combat_movement",
		"path": "res://tests/test_wave1.gd",
		"methods": [
			"test_player_combat_movement",
		],
		"optional": false,
	},
	{
		"shard": 1,
		"name": "wave2_monsters",
		"path": "res://tests/test_wave2_monsters.gd",
		"methods": ["run_all"],
		"optional": true,
	},
	{
		"shard": 2,
		"name": "wave1_data_inv_save_net",
		"path": "res://tests/test_wave1.gd",
		"methods": [
			"test_contracts_and_data",
			"test_inventory_save_net",
		],
		"optional": false,
	},
	{
		"shard": 2,
		"name": "wave2_survival",
		"path": "res://tests/test_wave2_survival.gd",
		"methods": ["run_all"],
		"optional": true,
	},
	{
		"shard": 3,
		"name": "multiplayer_enet",
		"path": "res://tests/test_multiplayer_enet.gd",
		"methods": ["run_all"],
		"optional": true,
	},
	{
		"shard": 3,
		"name": "soak_stability",
		"path": "res://tests/test_soak_stability.gd",
		"methods": ["run_all"],
		"optional": true,
	},
	{
		"shard": 3,
		"name": "progression_e2e",
		"path": "res://tests/test_progression_e2e.gd",
		"methods": ["run_all"],
		"optional": true,
	},
	{
		"shard": 3,
		"name": "survival_loop_e2e",
		"path": "res://tests/test_survival_loop_e2e.gd",
		"methods": ["run_all"],
		"optional": true,
	},
]

var _executed: bool = false


func _process(_delta: float) -> bool:
	if _executed:
		return false
	_executed = true

	var shard_cfg: Vector2i = _parse_shard_arg()
	var shard_idx: int = shard_cfg.x
	var shard_total: int = shard_cfg.y

	var t: TestLibScript = TestLibScript.new()
	print("[RUNNER] Abyssal Vale Test Harness starting shard=%d/%d" % [shard_idx, shard_total])

	var selected: Array[Dictionary] = _select_suites(shard_idx, shard_total)
	if selected.is_empty():
		t.skip("shard_%d" % shard_idx, "no suites assigned to this shard")

	var loaded_cache: Dictionary = {}
	for entry: Dictionary in selected:
		_run_suite_entry(entry, t, loaded_cache)

	loaded_cache.clear()
	var fail_count: int = t.summary("shard=%d/%d" % [shard_idx, shard_total])
	print("[SHARD_SUMMARY] shard=%d/%d passed=%d failed=%d skipped=%d" % [
		shard_idx, shard_total, t.passed, t.failed, t.skipped
	])
	quit(1 if fail_count > 0 else 0)
	return true


func _parse_shard_arg() -> Vector2i:
	var all_args: PackedStringArray = PackedStringArray()
	all_args.append_array(OS.get_cmdline_user_args())
	all_args.append_array(OS.get_cmdline_args())

	for raw: String in all_args:
		if raw.begins_with("--shard="):
			var spec: String = raw.substr(8).strip_edges()
			var parts: PackedStringArray = spec.split("/")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				var total: int = maxi(1, int(parts[1]))
				var idx: int = clampi(int(parts[0]), 0, total - 1)
				return Vector2i(idx, total)
			printerr("Invalid --shard argument '%s' (expected i/n)" % raw)
	return Vector2i(0, 1)


func _select_suites(shard_idx: int, shard_total: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(SUITES.size()):
		var entry: Dictionary = SUITES[i]
		if shard_total == 4:
			if int(entry["shard"]) == shard_idx:
				out.append(entry)
		elif shard_total == 1:
			out.append(entry)
		else:
			if (i % shard_total) == shard_idx:
				out.append(entry)
	return out


func _run_suite_entry(entry: Dictionary, t: TestLibScript, cache: Dictionary) -> void:
	var suite_name: String = str(entry["name"])
	var suite_path: String = str(entry["path"])
	var is_optional: bool = bool(entry.get("optional", false))
	var methods: Array = entry.get("methods", [])

	t.set_section(suite_name)

	if not ResourceLoader.exists(suite_path):
		if is_optional:
			t.skip(suite_name, "optional suite not present: %s" % suite_path)
		else:
			t.fail_check("load_suite", "required suite missing: %s" % suite_path)
		return

	var instance: Variant = cache.get(suite_path, null)
	if instance == null:
		var script_res: Resource = ResourceLoader.load(suite_path)
		if script_res == null or not (script_res is GDScript):
			t.fail_check("load_suite", "failed to load GDScript: %s" % suite_path)
			return
		var gd: GDScript = script_res as GDScript
		if not gd.can_instantiate():
			t.fail_check("instantiate_suite", "script cannot instantiate (compile error?): %s" % suite_path)
			return
		instance = gd.new()
		cache[suite_path] = instance

	if not (instance is Object):
		t.fail_check("instantiate_suite", "invalid suite instance for %s" % suite_path)
		return
	var obj: Object = instance as Object

	if obj.has_method("set_tree"):
		obj.call("set_tree", self)

	for m_var: Variant in methods:
		var method_name: String = str(m_var)
		if not obj.has_method(method_name):
			if is_optional:
				t.skip("%s.%s" % [suite_name, method_name], "method not implemented")
			else:
				t.fail_check("missing_method", "required method %s missing in %s" % [method_name, suite_path])
			continue
		t.set_section("%s.%s" % [suite_name, method_name])
		obj.call(method_name, t)
