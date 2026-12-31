extends RefCounted

## 600-frame multi-biome stability, memory, null-safety, and light-budget soak test.
## Instantiates res://scenes/main.tscn and sweeps the player across Hollows ->
## Mycelial -> Gilded -> Boss 1/2/3 arenas -> high ridge gliding & updrafts,
## streaming/unloading chunks, placing 20+ build pieces + VolumetricFire + PortalVFX,
## spawning & killing biome giants + all 3 bosses, asserting <= 8 shadow lights,
## zero NaN/Inf transforms, bounded nodes, and clean teardown (0 ObjectDB leaks).

const TestLibScript := preload("res://tests/test_runner_lib.gd")

const PATH_MAIN_SCENE: String = "res://scenes/main.tscn"
const PATH_MOBS_B1: String = "res://scripts/monsters/mobs_hollows.gd"
const PATH_MOBS_B2: String = "res://scripts/monsters/mobs_mycelial.gd"
const PATH_MOBS_B3: String = "res://scripts/monsters/mobs_gilded.gd"
const PATH_BOSS_1: String = "res://scripts/monsters/boss_aether_colossus.gd"
const PATH_BOSS_2: String = "res://scripts/monsters/boss_mycelia_sovereign.gd"
const PATH_BOSS_3: String = "res://scripts/monsters/boss_khafre.gd"
const PATH_FIRE: String = "res://scripts/vfx/volumetric_fire.gd"
const PATH_PORTAL_VFX: String = "res://scripts/vfx/portal_vfx.gd"

const TOTAL_FRAMES: int = 600
const FIXED_DT: float = 1.0 / 30.0
const MAX_CHUNKS_EXPECTED: int = 81
const MAX_MONSTER_CEILING: int = 40

var _tree: SceneTree = null


func set_tree(tree: SceneTree) -> void:
	_tree = tree


func run_all(t: TestLibScript) -> void:
	t.set_section("soak_stability.600_frame_multi_biome")

	if not ResourceLoader.exists(PATH_MAIN_SCENE):
		t.fail_check("main_scene_exists", "missing %s" % PATH_MAIN_SCENE)
		return
	var packed: PackedScene = ResourceLoader.load(PATH_MAIN_SCENE) as PackedScene
	if packed == null:
		t.fail_check("main_scene_load", "failed to load %s" % PATH_MAIN_SCENE)
		return

	var main: Node3D = packed.instantiate() as Node3D
	if main == null:
		t.fail_check("main_scene_instantiate", "failed to instantiate main scene")
		return

	main.set("sync_process_enabled", false)
	main.set("initial_chunk_radius", 1)
	if _tree != null and _tree.root != null:
		_tree.root.add_child(main)
	if main.has_method("ensure_initialized"):
		main.call("ensure_initialized")

	var wg: WorldGen = main.get("world_gen") as WorldGen
	var sub_env: SubterraneanEnv = main.get("sub_env") as SubterraneanEnv
	var light_budget: LightBudgetManager = main.get("light_budget") as LightBudgetManager
	var chunks: ChunkStreamer = main.get("chunk_streamer") as ChunkStreamer
	var builds: BuildSystem = main.get("build_system") as BuildSystem
	var spawner: MonsterSpawner = main.get("monster_spawner") as MonsterSpawner
	var player: PlayerController = main.get("player") as PlayerController
	var ws: WorldState = main.get("world_state") as WorldState

	if not t.assert_true(
		wg != null and sub_env != null and light_budget != null and chunks != null and builds != null and spawner != null and player != null,
		"main scene subsystems initialized"
	):
		_teardown_main(main, [], [])
		return

	t.assert_gt(sub_env.get_sun_energy(), 0.0, "daylight sun active (sun_energy > 0.0)")
	var soak_we: WorldEnvironment = null
	var soak_dir_count: int = 0
	var soak_dir_owned_ok: bool = true
	var soak_stack: Array[Node] = [main]
	while not soak_stack.is_empty():
		var cur_n: Node = soak_stack.pop_back()
		if cur_n is WorldEnvironment and sub_env.is_ancestor_of(cur_n):
			soak_we = cur_n as WorldEnvironment
		elif cur_n is DirectionalLight3D:
			soak_dir_count += 1
			if not sub_env.is_ancestor_of(cur_n):
				soak_dir_owned_ok = false
		for ch_n: Node in cur_n.get_children():
			soak_stack.append(ch_n)
	t.assert_not_null(soak_we, "SubterraneanEnv owns WorldEnvironment")
	if soak_we != null and soak_we.environment != null:
		t.assert_true(soak_we.environment.volumetric_fog_enabled, "soak volumetric fog enabled")
		t.assert_eq(soak_we.environment.background_mode, Environment.BG_SKY, "soak background_mode == BG_SKY")
	t.assert_le(float(soak_dir_count), 1.0, "soak scene has <= 1 DirectionalLight3D")
	t.assert_true(soak_dir_owned_ok, "soak DirectionalLight3D strictly owned by SubterraneanEnv")

	var spawn_pos: Vector3 = wg.get_spawn_pos()
	var b1_pos: Vector3 = wg.get_boss_altar_pos(Contracts.BiomeId.HOLLOWS)
	var b2_pos: Vector3 = wg.get_boss_altar_pos(Contracts.BiomeId.MYCELIAL)
	var b3_pos: Vector3 = wg.get_boss_altar_pos(Contracts.BiomeId.GILDED)
	var vents: Array[Dictionary] = wg.get_updraft_vents()
	var vent_pos: Vector3 = (vents[0].get("pos", spawn_pos) as Vector3) if not vents.is_empty() else spawn_pos.lerp(b2_pos, 0.5)

	# Build sweep route covering all 3 biomes, Boss 1/2/3 arenas, and high ridge/updraft gliding.
	var waypoints: Array[Vector3] = [
		spawn_pos,
		b1_pos,
		vent_pos + Vector3(0.0, 55.0, 0.0),
		b2_pos,
		b2_pos.lerp(b3_pos, 0.5) + Vector3(0.0, 62.0, 0.0),
		b3_pos,
		spawn_pos,
	]

	var mobs_b1_gd: GDScript = ResourceLoader.load(PATH_MOBS_B1) as GDScript
	var mobs_b2_gd: GDScript = ResourceLoader.load(PATH_MOBS_B2) as GDScript
	var mobs_b3_gd: GDScript = ResourceLoader.load(PATH_MOBS_B3) as GDScript
	var fire_gd: GDScript = ResourceLoader.load(PATH_FIRE) as GDScript
	var portal_vfx_gd: GDScript = ResourceLoader.load(PATH_PORTAL_VFX) as GDScript

	var vfx_nodes: Array[Node3D] = []
	var soak_bosses: Array[GiantMonsterBase] = []
	var boss_killed_flags: Dictionary = {"b1": false, "b2": false, "b3": false}
	var placed_build_count: int = 0
	var non_finite_hits: int = 0
	var peak_nodes: int = 0
	var peak_chunks: int = 0
	var peak_monsters: int = 0
	var max_shadow_lights: int = 0
	var max_active_lights: int = 0
	var node_samples: Array[int] = []
	var start_mem_mb: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)

	var vfx_host := Node3D.new()
	vfx_host.name = "SoakVfxHost"
	main.add_child(vfx_host)

	# -----------------------------------------------------------------------
	# 600-frame multi-biome soak loop
	# -----------------------------------------------------------------------
	for frame: int in range(TOTAL_FRAMES):
		var seg_count: int = waypoints.size() - 1
		var t_total: float = float(frame) / float(TOTAL_FRAMES - 1)
		var seg_f: float = t_total * float(seg_count)
		var seg_idx: int = mini(int(floor(seg_f)), seg_count - 1)
		var seg_u: float = clampf(seg_f - float(seg_idx), 0.0, 1.0)
		var target_pos: Vector3 = waypoints[seg_idx].lerp(waypoints[seg_idx + 1], seg_u)
		var is_glide_seg: bool = (seg_idx == 1 or seg_idx == 2 or seg_idx == 3 or seg_idx == 4)

		var ground_y: float = wg.sample_height(target_pos.x, target_pos.z)
		if is_glide_seg:
			target_pos.y = maxf(target_pos.y, ground_y + 28.0)
		else:
			target_pos.y = ground_y + 1.0

		# Sweep player position & exercise step_physics + gliding + updrafts
		player.global_position = target_pos
		var inp: Dictionary = {"move": Vector2(0.0, -1.0)}
		if frame == 100 and main.has_method("set_player_glider"):
			main.call("set_player_glider", 2, 1)
		elif frame == 300 and main.has_method("set_player_glider"):
			main.call("set_player_glider", 3, 2)
		if is_glide_seg:
			if player.glider != null and not player.glider.is_gliding:
				player.glider.deploy(Vector3(0.0, -2.0, -12.0), Vector3.FORWARD)
			player.apply_updraft(16.0 if (frame % 15 < 5) else 0.0, FIXED_DT)
			inp["jump_held"] = true
			inp["dive"] = (frame % 25 < 6)
		elif player.glider != null and player.glider.is_gliding:
			player.glider.stow()

		player.step_physics(FIXED_DT, inp)
		# Keep player near sweep coordinate after physics step so all 3 biomes get visited.
		if not player.global_position.is_finite():
			non_finite_hits += 1
			player.global_position = target_pos
			player.velocity = Vector3.ZERO
		if not player.velocity.is_finite():
			non_finite_hits += 1
			player.velocity = Vector3.ZERO

		if main.has_method("step_survival"):
			main.call("step_survival", FIXED_DT)

		# Stream/unload chunks periodically across the 2400 m continent.
		if frame % 4 == 0:
			var focus: Array[Vector3] = [target_pos]
			chunks.update_focus_points(focus, 2)
			spawner.despawn_far_monsters(focus, 260.0)

		# Milestone spawns: build pieces (20+ total), VolumetricFire, PortalVFX, giants, bosses.
		if frame == 20:
			placed_build_count += _spawn_build_cluster(builds, ws, wg, spawn_pos, 10)
			_spawn_vfx_cluster(vfx_host, vfx_nodes, fire_gd, portal_vfx_gd, spawn_pos, wg, light_budget)
			_spawn_giants(spawner, mobs_b1_gd, spawn_pos, wg)
			var b1: BossAetherColossus = BossAetherColossus.create(b1_pos, light_budget)
			main.add_child(b1)
			soak_bosses.append(b1)
		elif frame == 210:
			placed_build_count += _spawn_build_cluster(builds, ws, wg, b2_pos + Vector3(24.0, 0.0, 0.0), 8)
			_spawn_vfx_cluster(vfx_host, vfx_nodes, fire_gd, portal_vfx_gd, b2_pos + Vector3(24.0, 0.0, 0.0), wg, light_budget)
			_spawn_giants(spawner, mobs_b2_gd, b2_pos, wg)
			var b2: GiantMonsterBase = BossMyceliaSovereign.create(b2_pos, light_budget)
			main.add_child(b2)
			soak_bosses.append(b2)
		elif frame == 410:
			placed_build_count += _spawn_build_cluster(builds, ws, wg, b3_pos + Vector3(24.0, 0.0, 0.0), 8)
			_spawn_vfx_cluster(vfx_host, vfx_nodes, fire_gd, portal_vfx_gd, b3_pos + Vector3(24.0, 0.0, 0.0), wg, light_budget)
			_spawn_giants(spawner, mobs_b3_gd, b3_pos, wg)
			var b3: GiantMonsterBase = BossKhafre.create(b3_pos, 2)
			main.add_child(b3)
			soak_bosses.append(b3)

		# Step active monsters & damage/kill them over time.
		var active_mobs: Array[GiantMonsterBase] = spawner.get_active_monsters()
		for m: GiantMonsterBase in active_mobs:
			if not is_instance_valid(m):
				continue
			m.register_target_node(1, player)
			m.step_ai(FIXED_DT)
			if frame % 12 == 0 and not m.is_dead:
				m.apply_damage(Contracts.make_damage_packet(140.0, 90.0, m.get_world_pos(), Vector3.FORWARD, 1))
			if not m.get_world_pos().is_finite():
				non_finite_hits += 1

		# Step bosses & walk them through phase transitions -> death.
		for b: GiantMonsterBase in soak_bosses:
			if not is_instance_valid(b):
				continue
			if not b.is_dead:
				b.register_target_node(1, player)
				b.step_ai(FIXED_DT)
				if frame % 10 == 0:
					b.apply_damage(Contracts.make_damage_packet(950.0, 160.0, b.get_world_pos(), Vector3.FORWARD, 1))
			if b.is_dead:
				boss_killed_flags[b.monster_id] = true
			if not b.get_world_pos().is_finite():
				non_finite_hits += 1

		# Step VolumetricFire & PortalVFX explicitly (headless safe).
		for vf: Node3D in vfx_nodes:
			if is_instance_valid(vf) and vf.has_method("_process"):
				vf.call("_process", FIXED_DT)

		# Enforce LightBudgetManager every frame and record shadow peak.
		light_budget.update_budget(target_pos)
		var sh_cnt: int = light_budget.get_shadow_light_count()
		var ac_cnt: int = light_budget.get_active_light_count()
		if sh_cnt > max_shadow_lights:
			max_shadow_lights = sh_cnt
		if ac_cnt > max_active_lights:
			max_active_lights = ac_cnt

		# Check finiteness & track high-water marks.
		var cur_nodes: int = _count_subtree_nodes(main)
		if cur_nodes > peak_nodes:
			peak_nodes = cur_nodes
		var cur_chunks: int = chunks.get_loaded_count()
		if cur_chunks > peak_chunks:
			peak_chunks = cur_chunks
		var cur_mobs: int = spawner.get_active_count()
		if cur_mobs > peak_monsters:
			peak_monsters = cur_mobs

		if frame == 99 or frame == 199 or frame == 299 or frame == 399 or frame == 499 or frame == 599:
			node_samples.append(cur_nodes)

	# Verify build pieces transforms are finite.
	for uid_v: Variant in builds.get_all_pieces().keys():
		var bp: BuildPiece = builds.get_piece(str(uid_v))
		if bp != null and not bp.global_position.is_finite():
			non_finite_hits += 1

	var end_mem_mb: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	var mem_delta_mb: float = end_mem_mb - start_mem_mb

	t.assert_ge(float(placed_build_count), 20.0, "spawned >= 20 build pieces (got=%d)" % placed_build_count)
	t.assert_ge(float(vfx_nodes.size()), 6.0, "spawned VolumetricFire + PortalVFX nodes (got=%d)" % vfx_nodes.size())
	t.assert_le(float(max_shadow_lights), float(Contracts.MAX_SHADOW_LIGHTS), "LightBudgetManager shadow lights <= 8 (max=%d)" % max_shadow_lights)
	t.assert_le(float(peak_chunks), float(MAX_CHUNKS_EXPECTED), "loaded chunks bounded <= 81 (peak=%d)" % peak_chunks)
	t.assert_le(float(peak_monsters), float(MAX_MONSTER_CEILING), "active monsters bounded <= %d (peak=%d)" % [MAX_MONSTER_CEILING, peak_monsters])
	t.assert_eq(non_finite_hits, 0, "zero NaN/Inf positions or velocities across 600 frames")
	t.assert_true(bool(boss_killed_flags.get("aether_colossus", false)), "Boss 1 simulated to death")
	t.assert_true(bool(boss_killed_flags.get("mycelia_sovereign", false)), "Boss 2 simulated to death")
	t.assert_true(bool(boss_killed_flags.get("khafre", false)), "Boss 3 simulated to death")
	t.assert_lt(mem_delta_mb, 350.0, "memory growth bounded < 350 MB (delta=%.1f MB)" % mem_delta_mb)

	# Runaway node leak check: final sample should not explode far beyond mid-run peak.
	if node_samples.size() >= 6:
		var mid_nodes: int = node_samples[2]
		var end_nodes: int = node_samples[5]
		t.assert_le(
			float(end_nodes),
			float(maxi(mid_nodes * 2, mid_nodes + 600)),
			"subtree node count stayed bounded (samples=%s)" % str(node_samples)
		)

	print(
		"[SOAK_METRICS] frames=%d peak_nodes=%d node_samples=%s peak_chunks=%d peak_monsters=%d max_shadow=%d max_active_lights=%d builds=%d mem_start_mb=%.1f mem_end_mb=%.1f mem_delta_mb=%.1f non_finite=%d" % [
			TOTAL_FRAMES,
			peak_nodes,
			str(node_samples),
			peak_chunks,
			peak_monsters,
			max_shadow_lights,
			max_active_lights,
			placed_build_count,
			start_mem_mb,
			end_mem_mb,
			mem_delta_mb,
			non_finite_hits,
		]
	)

	_teardown_main(main, soak_bosses, vfx_nodes)


func _spawn_build_cluster(builds: BuildSystem, ws: WorldState, wg: WorldGen, origin: Vector3, count: int) -> int:
	var piece_ids: Array[String] = [
		"wood_floor", "wood_wall", "wood_roof_26", "campfire",
		"standing_brazier", "wall_torch", "bed", "storage_chest",
		"workbench", "camp_chair",
	]
	var placed: int = 0
	for i: int in range(count):
		var pid: String = piece_ids[i % piece_ids.size()]
		var off := Vector3(float(i % 5) * 2.6, 0.0, float(i / 5) * 2.6)
		var px: float = origin.x + off.x
		var pz: float = origin.z + off.z
		var py: float = wg.sample_height(px, pz)
		if pid == "wood_roof_26":
			py += 2.2
		var res: Dictionary = builds.try_place_piece(pid, Vector3(px, py, pz), float(i * 45), 1, null, Contracts.BOSS_KEYS, ws)
		if bool(res.get("ok", false)):
			placed += 1
	return placed


func _spawn_vfx_cluster(
	parent: Node3D,
	out_list: Array[Node3D],
	fire_gd: GDScript,
	portal_vfx_gd: GDScript,
	origin: Vector3,
	wg: WorldGen,
	light_budget: LightBudgetManager
) -> void:
	if fire_gd != null and fire_gd.has_method("spawn"):
		var fpos := Vector3(origin.x - 3.0, wg.sample_height(origin.x - 3.0, origin.z), origin.z)
		var fire_node: Variant = fire_gd.call("spawn", parent, fpos, 1.1, {"light_budget": light_budget})
		if fire_node is Node3D:
			out_list.append(fire_node as Node3D)
	if portal_vfx_gd != null and portal_vfx_gd.has_method("spawn"):
		var ppos := Vector3(origin.x + 3.0, wg.sample_height(origin.x + 3.0, origin.z), origin.z)
		var portal_node: Variant = portal_vfx_gd.call("spawn", parent, ppos, 0.0, 1.4, {})
		if portal_node is Node3D:
			out_list.append(portal_node as Node3D)


func _spawn_giants(spawner: MonsterSpawner, mob_gd: GDScript, origin: Vector3, wg: WorldGen) -> void:
	if mob_gd == null or not mob_gd.has_method("get_spawn_table"):
		return
	var table_v: Variant = mob_gd.call("get_spawn_table")
	if not (table_v is Array):
		return
	var table: Array = table_v as Array
	var max_n: int = mini(table.size(), 2)
	for i: int in range(max_n):
		var entry: Dictionary = table[i] as Dictionary
		var fac_v: Variant = entry.get("factory", Callable())
		if fac_v is Callable and (fac_v as Callable).is_valid():
			var px: float = origin.x + float(i + 1) * 14.0
			var pz: float = origin.z + 12.0
			var py: float = wg.sample_height(px, pz)
			var mob_v: Variant = (fac_v as Callable).call(Vector3(px, py, pz))
			if mob_v is GiantMonsterBase:
				var mob: GiantMonsterBase = mob_v as GiantMonsterBase
				spawner.add_child(mob)


func _count_subtree_nodes(root: Node) -> int:
	var count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		count += 1
		for ch: Node in cur.get_children():
			stack.append(ch)
	return count


func _teardown_main(main: Node3D, soak_bosses: Array[GiantMonsterBase], vfx_nodes: Array[Node3D]) -> void:
	for vf: Node3D in vfx_nodes:
		if is_instance_valid(vf):
			var vp: Node = vf.get_parent()
			if vp != null:
				vp.remove_child(vf)
			vf.free()
	vfx_nodes.clear()

	for b: GiantMonsterBase in soak_bosses:
		if is_instance_valid(b):
			var bp: Node = b.get_parent()
			if bp != null:
				bp.remove_child(b)
			b.free()
	soak_bosses.clear()

	var spawner: MonsterSpawner = main.get("monster_spawner") as MonsterSpawner
	if spawner != null and is_instance_valid(spawner):
		spawner.clear_all(true)
		for ch: Node in spawner.get_children():
			spawner.remove_child(ch)
			ch.free()

	var builds: BuildSystem = main.get("build_system") as BuildSystem
	if builds != null and is_instance_valid(builds):
		builds.clear_all_pieces()

	var chunks: ChunkStreamer = main.get("chunk_streamer") as ChunkStreamer
	if chunks != null and is_instance_valid(chunks):
		chunks.clear_all()

	var p: Node = main.get_parent()
	if p != null:
		p.remove_child(main)
	main.free()
