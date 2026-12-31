extends SceneTree

## Progress screenshot capturer for Abyssal Vale (owned by `live-shots`).
## Renders 1600x900 PNGs into the coordinator's playtest_renders directory.
## Strictly sunless: zero DirectionalLight3D nodes are created.
##
## Usage:
##   xvfb-run -a -s "-screen 0 1600x900x24" /home/antigravity/.local/bin/godot \
##     --rendering-driver vulkan --path /home/antigravity/abyss_survival \
##     -s res://tests/capture_progress.gd -- --batch=1

const OUTPUT_DIR: String = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/505582a6-930f-41e9-89aa-784a5409f8fd/playtest_renders/"
const TARGET_SIZE: Vector2i = Vector2i(1600, 900)
const WARMUP_FRAMES: int = 6

const WorldGenScript := preload("res://scripts/world/world_gen.gd")
const BiomeMaterialsScript := preload("res://scripts/art/biome_materials.gd")
const SubterraneanEnvScript := preload("res://scripts/world/subterranean_env.gd")
const LightBudgetManagerScript := preload("res://scripts/world/light_budget_manager.gd")
const CavernVaultScript := preload("res://scripts/world/cavern_vault.gd")
const ChunkStreamerScript := preload("res://scripts/world/chunk_streamer.gd")
const FoliageGeneratorScript := preload("res://scripts/world/foliage_generator.gd")
const StoneGeneratorScript := preload("res://scripts/world/stone_generator.gd")
const OreVeinScript := preload("res://scripts/world/ore_vein.gd")
const PlayerRigScript := preload("res://scripts/player/player_rig.gd")

var _batch: int = 1
var _shots: Array[Dictionary] = []
var _shot_idx: int = -1
var _frame_in_shot: int = 0
var _active_root: Node3D = null
var _env_ctrl: Node3D = null
var _light_budget: Node = null
var _world_gen: RefCounted = null
var _biome_mats: RefCounted = null
var _captured_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	_batch = _parse_batch_arg()
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)

	root.size = TARGET_SIZE
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(TARGET_SIZE)
		DisplayServer.window_set_title("Abyssal Vale Live Shots")

	print("[live-shots] Starting batch=%d driver=%s display=%s size=%s" % [
		_batch,
		RenderingServer.get_video_adapter_name(),
		DisplayServer.get_name(),
		str(root.size),
	])

	_world_gen = WorldGenScript.new(42069)
	_biome_mats = BiomeMaterialsScript.new()

	match _batch:
		1:
			_shots = [
				{"id": "w1_01_hollows_foliage_stones", "builder": "_build_w1_hollows"},
				{"id": "w1_02_mycelial_depths", "builder": "_build_w1_mycelial"},
				{"id": "w1_03_gilded_wastes", "builder": "_build_w1_gilded"},
				{"id": "w1_04_hero_glider_rig", "builder": "_build_w1_hero"},
			]
		2:
			_shots = [
				{"id": "w2_01_hollows_lush", "builder": "_build_w1_hollows"},
				{"id": "w2_02_mycelial_depths", "builder": "_build_w1_mycelial"},
				{"id": "w2_03_gilded_wastes", "builder": "_build_w1_gilded"},
				{"id": "w2_04_hero_sculpted_glider", "builder": "_build_w1_hero"},
			]
		_:
			printerr("[live-shots] Unknown batch=%d" % _batch)
			quit(1)
			return

	_advance_shot()


func _process(_delta: float) -> bool:
	if _shot_idx < 0 or _shot_idx >= _shots.size():
		return true

	_frame_in_shot += 1
	if _frame_in_shot < WARMUP_FRAMES:
		return false

	_capture_current_shot()
	_advance_shot()
	return false


func _parse_batch_arg() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--batch="):
			return maxi(1, int(arg.substr(8)))
	return 1


func _clear_active_scene() -> void:
	if _active_root != null and is_instance_valid(_active_root):
		if _active_root.get_parent() == root:
			root.remove_child(_active_root)
		_active_root.free()
	_active_root = null
	_env_ctrl = null
	_light_budget = null


func _advance_shot() -> void:
	_clear_active_scene()
	_shot_idx += 1
	_frame_in_shot = 0

	if _shot_idx >= _shots.size():
		print("[live-shots] DONE batch=%d captured=%d failed=%d" % [_batch, _captured_count, _failed_count])
		quit(0 if _failed_count == 0 else 1)
		return

	var spec: Dictionary = _shots[_shot_idx]
	var shot_id: String = String(spec["id"])
	var builder_name: String = String(spec["builder"])
	print("[live-shots] Building shot %d/%d: %s" % [_shot_idx + 1, _shots.size(), shot_id])

	_active_root = Node3D.new()
	_active_root.name = "ShotRoot_" + shot_id
	root.add_child(_active_root)

	_light_budget = LightBudgetManagerScript.new()
	_active_root.add_child(_light_budget)

	_env_ctrl = SubterraneanEnvScript.new()
	_active_root.add_child(_env_ctrl)
	_env_ctrl.call("ensure_built")
	_env_ctrl.call("set_graphics_preset", "high", false)

	call(builder_name, _active_root)
	_verify_zero_sun(_active_root, shot_id)


func _capture_current_shot() -> void:
	var spec: Dictionary = _shots[_shot_idx]
	var shot_id: String = String(spec["id"])
	var out_path: String = OUTPUT_DIR + shot_id + ".png"

	var tex: Texture2D = root.get_texture()
	if tex == null:
		printerr("[live-shots] ERROR: viewport texture null for %s" % shot_id)
		_failed_count += 1
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		printerr("[live-shots] ERROR: viewport image empty for %s" % shot_id)
		_failed_count += 1
		return

	var raw_w: int = img.get_width()
	var raw_h: int = img.get_height()
	if raw_w != TARGET_SIZE.x or raw_h != TARGET_SIZE.y:
		print("[live-shots] Resizing %s from %dx%d to %dx%d" % [shot_id, raw_w, raw_h, TARGET_SIZE.x, TARGET_SIZE.y])
		img.resize(TARGET_SIZE.x, TARGET_SIZE.y, Image.INTERPOLATE_LANCZOS)

	var stats: Dictionary = _measure_image(img)
	var err: Error = img.save_png(out_path)
	if err != OK:
		printerr("[live-shots] ERROR: save_png failed (%d) for %s" % [err, out_path])
		_failed_count += 1
		return

	_captured_count += 1
	print("[live-shots] SAVED %s (%dx%d raw=%dx%d mean_luma=%.3f std=%.3f path=%s)" % [
		shot_id,
		img.get_width(),
		img.get_height(),
		raw_w,
		raw_h,
		float(stats["mean"]),
		float(stats["std"]),
		out_path,
	])


func _verify_zero_sun(node: Node, shot_id: String) -> void:
	var count: int = _count_directional_lights(node)
	var sun_e: float = float(_env_ctrl.call("get_sun_energy"))
	if count > 0 or sun_e != 0.0:
		printerr("[live-shots] WARNING: sun violation in %s (dir_lights=%d sun_energy=%.3f)" % [shot_id, count, sun_e])


func _count_directional_lights(node: Node) -> int:
	var total: int = 1 if node is DirectionalLight3D else 0
	for child in node.get_children():
		total += _count_directional_lights(child)
	return total


func _measure_image(img: Image) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var sum: float = 0.0
	var sum_sq: float = 0.0
	var n: int = 0
	for y in range(0, h, 8):
		for x in range(0, w, 8):
			var c: Color = img.get_pixel(x, y)
			var l: float = c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			sum += l
			sum_sq += l * l
			n += 1
	var mean: float = sum / maxf(1.0, float(n))
	var variance: float = maxf(0.0, sum_sq / maxf(1.0, float(n)) - mean * mean)
	return {"mean": mean, "std": sqrt(variance)}


func _add_world_stage(
	stage: Node3D,
	center_pos: Vector3,
	near_radius: int,
	far_radius: int,
	biome_weights: Vector3,
	vault_light_color: Color
) -> Dictionary:
	var vault: Node3D = CavernVaultScript.new()
	stage.add_child(vault)
	vault.call("build_vault", 42069)

	var streamer: Node3D = ChunkStreamerScript.new()
	stage.add_child(streamer)
	streamer.call("setup", _world_gen, _biome_mats)

	var foliage: Node3D = FoliageGeneratorScript.new()
	stage.add_child(foliage)
	foliage.call("setup", _world_gen, _biome_mats, _light_budget, 42069)

	var stones: Node3D = StoneGeneratorScript.new()
	stage.add_child(stones)
	stones.call("setup", _world_gen, _biome_mats, 42069, _light_budget)

	var center_chunk: Vector2i = streamer.call("world_to_chunk", center_pos) as Vector2i
	streamer.call("force_load_around", center_pos, near_radius)

	# Populate terrain chunks within near_radius with real foliage, trees, rocks, and ore veins.
	for dz in range(-near_radius, near_radius + 1):
		for dx in range(-near_radius, near_radius + 1):
			var coord := Vector2i(center_chunk.x + dx, center_chunk.y + dz)
			if not ChunkStreamerScript.is_valid_chunk(coord):
				continue
			var chunk: Node3D = streamer.call("get_chunk", coord) as Node3D
			if chunk == null:
				continue
			foliage.call("populate_chunk", coord, chunk, true)
			stones.call("populate_chunk", coord, chunk, true)

	# Add a modest outer ring of bare terrain chunks if requested so valleys recede into mist.
	if far_radius > near_radius:
		var focus_pts: Array[Vector3] = [center_pos]
		# Keep loaded near chunks; use streamer directly only when far ring is small.
		for dz in range(-far_radius, far_radius + 1):
			for dx in range(-far_radius, far_radius + 1):
				if absi(dx) <= near_radius and absi(dz) <= near_radius:
					continue
				var fcoord := Vector2i(center_chunk.x + dx, center_chunk.y + dz)
				if not ChunkStreamerScript.is_valid_chunk(fcoord):
					continue
				streamer.call("_load_chunk", fcoord, false)
		streamer.call("_flush_world_mask")
		var _unused := focus_pts

	# Subtle wide ceiling mineral bounce lights so CavernVault arches/stalactites catch real color (zero sun!).
	var c_y: float = 250.0
	_add_pool_light(stage, Vector3(center_pos.x, c_y, center_pos.z), vault_light_color, 8.0, 260.0, 0.7, false)
	_add_pool_light(stage, Vector3(center_pos.x + 220.0, c_y - 25.0, center_pos.z - 220.0), vault_light_color.lightened(0.15), 7.5, 290.0, 0.65, false)
	_add_pool_light(stage, Vector3(center_pos.x - 220.0, c_y - 20.0, center_pos.z + 200.0), vault_light_color.darkened(0.1), 7.0, 280.0, 0.65, false)

	_env_ctrl.call("snap_biome_mood", biome_weights, center_pos)
	_light_budget.call("set_focus_position", center_pos)
	_light_budget.call("update_budget", center_pos)

	return {"vault": vault, "streamer": streamer, "foliage": foliage, "stones": stones}


func _add_pool_light(
	parent: Node3D,
	pos: Vector3,
	col: Color,
	energy: float,
	radius: float,
	attenuation: float = 1.25,
	cast_shadow: bool = false
) -> OmniLight3D:
	var omni := OmniLight3D.new()
	omni.position = pos
	omni.light_color = col
	omni.light_energy = energy
	omni.omni_range = radius
	omni.omni_attenuation = attenuation
	omni.shadow_enabled = cast_shadow
	omni.light_volumetric_fog_energy = 1.8
	parent.add_child(omni)
	return omni


func _make_camera(parent: Node3D, pos: Vector3, target: Vector3, fov: float = 60.0) -> Camera3D:
	var cam := Camera3D.new()
	cam.name = "CaptureCamera"
	cam.fov = fov
	cam.near = 0.15
	cam.far = 1800.0
	parent.add_child(cam)
	cam.look_at_from_position(pos, target, Vector3.UP)
	cam.current = true
	return cam


func _sample_h(x: float, z: float) -> float:
	return float(_world_gen.call("sample_height", x, z))


func _spawn_showcase_vein(stage: Node3D, id: String, kind: String, biome_id: int, x: float, z: float, seed_v: int, light_e: float = 2.8) -> Node3D:
	var y: float = _sample_h(x, z)
	var vein: Node3D = OreVeinScript.new()
	vein.position = Vector3(x, y - 0.25, z)
	stage.add_child(vein)
	vein.call("setup", id, kind, biome_id, seed_v, null, true)
	var vl: OmniLight3D = vein.call("get_light") as OmniLight3D
	if vl != null:
		vl.light_energy = light_e
		vl.omni_range = 24.0
		vl.omni_attenuation = 1.1
		vl.light_volumetric_fog_energy = 2.6
		vl.distance_fade_enabled = false
	return vein


func _spawn_hero(stage: Node3D, pos: Vector3, yaw_rad: float, glider_tier: int, deployed: bool, weapon_id: String, shield_id: String, lantern_tier: int) -> Node3D:
	var rig: Node3D = PlayerRigScript.new()
	rig.name = "ShowcaseHero"
	rig.position = pos
	rig.rotation.y = yaw_rad
	stage.add_child(rig)
	rig.call("ensure_built")
	rig.call("set_equipped_weapon_visual", weapon_id)
	rig.call("set_equipped_shield_visual", shield_id)
	rig.call("set_glider_visual", glider_tier, deployed)
	rig.call("set_hip_lantern", lantern_tier)
	rig.call("update_pose", 0.0, 0.0, "idle", 0.0, 0.0, "", "", false, false)
	return rig


func _find_poi_by_kind(biome_id: int, kind: String) -> Dictionary:
	var pois: Array = _world_gen.call("get_poi_anchors", biome_id) as Array
	for p in pois:
		var d: Dictionary = p
		if String(d.get("kind", "")) == kind:
			return d
	return pois[0] as Dictionary if not pois.is_empty() else {}


# --- Batch 1 shots ---

func _build_w1_hollows(stage: Node3D) -> void:
	# Scenic mossy ridge just outside the spawn clearing so trees/foliage/rocks fill midground.
	var hero_xz := Vector2(-62.0, 18.0)
	var hero_y: float = _sample_h(hero_xz.x, hero_xz.y)
	var hero_pos := Vector3(hero_xz.x, hero_y, hero_xz.y)
	var look_dir := Vector3(-0.82, 0.0, -0.57).normalized()
	var focus := hero_pos + look_dir * 26.0

	_add_world_stage(stage, focus, 1, 2, Vector3(1.0, 0.0, 0.0), Color(0.28, 0.62, 0.86))

	# Showcase cyan crystal clusters along left/right ridge framing the valley & cavern ceiling.
	_spawn_showcase_vein(stage, "shot_h_crys_1", "luminous_crystal", 0, hero_xz.x - 10.5, hero_xz.y - 12.0, 101, 3.8)
	_spawn_showcase_vein(stage, "shot_h_crys_2", "luminous_crystal", 0, hero_xz.x - 24.0, hero_xz.y - 4.5, 202, 4.2)
	_spawn_showcase_vein(stage, "shot_h_crys_3", "luminous_crystal", 0, hero_xz.x + 2.5, hero_xz.y - 26.0, 303, 3.4)
	_spawn_showcase_vein(stage, "shot_h_silver", "aether_silver", 0, hero_xz.x - 15.0, hero_xz.y - 24.0, 404, 2.8)

	var rig: Node3D = _spawn_hero(stage, hero_pos, 0.85, 1, false, "copper_sword", "aether_kite_shield", 1)
	var h_lantern: OmniLight3D = rig.find_child("HipLanternLight", true, false) as OmniLight3D
	if h_lantern != null:
		h_lantern.light_energy = 4.6
		h_lantern.omni_range = 22.0
		h_lantern.light_volumetric_fog_energy = 2.4
		h_lantern.distance_fade_enabled = false

	# Soft atmospheric pools echoing crystal clusters through Volumetric Fog (zero DirectionalLight3D sun).
	_add_pool_light(stage, hero_pos + Vector3(1.2, 2.1, 1.5), Color(1.0, 0.78, 0.46), 2.4, 24.0, 1.2)
	_add_pool_light(stage, Vector3(hero_xz.x - 14.0, _sample_h(hero_xz.x - 14.0, hero_xz.y - 14.0) + 5.0, hero_xz.y - 14.0), Color(0.28, 0.88, 1.0), 4.8, 42.0, 1.0)
	_add_pool_light(stage, Vector3(hero_xz.x - 42.0, _sample_h(hero_xz.x - 42.0, hero_xz.y - 36.0) + 12.0, hero_xz.y - 36.0), Color(0.24, 0.76, 0.96), 5.8, 68.0, 0.9)
	_add_pool_light(stage, Vector3(hero_xz.x - 75.0, 58.0, hero_xz.y - 52.0), Color(0.20, 0.56, 0.84), 6.2, 95.0, 0.8)

	# Low bank of cyan mist floating in the hollow ahead.
	_env_ctrl.call("add_fog_volume", stage, hero_pos + look_dir * 42.0 + Vector3(0.0, 4.0, 0.0), Vector3(70.0, 16.0, 62.0), 0.014, Color(0.26, 0.58, 0.74), Color(0.012, 0.042, 0.058))

	var cam_pos := hero_pos + Vector3(6.8, 3.8, 5.2)
	var cam_min_y: float = _sample_h(cam_pos.x, cam_pos.z) + 2.4
	cam_pos.y = maxf(cam_pos.y, cam_min_y)
	var target := hero_pos + look_dir * 28.0 + Vector3(-4.0, 5.4, 0.0)
	_make_camera(stage, cam_pos, target, 62.0)


func _build_w1_mycelial(stage: Node3D) -> void:
	var lake: Dictionary = _find_poi_by_kind(Contracts.BiomeId.MYCELIAL, "caustic_lake")
	var lake_pos: Vector3 = lake.get("pos", Vector3(-645.0, 6.2, -355.0)) as Vector3
	var lake_r: float = float(lake.get("radius", 42.0))
	var water_y: float = float(_world_gen.call("get_water_level", Contracts.BiomeId.MYCELIAL))

	var stage_objs: Dictionary = _add_world_stage(stage, lake_pos, 1, 2, Vector3(0.0, 1.0, 0.0), Color(0.24, 0.86, 0.68))

	# Find an actual dry shoreline point near lake rim where terrain rises above water_y + 1.0 so gnarl trees & bank frame the cove.
	var shore_ang: float = 0.0
	var shore_pt := Vector2(lake_pos.x + lake_r + 12.0, lake_pos.z)
	for k in range(24):
		var a: float = TAU * float(k) / 24.0
		for rad_off in [6.0, 14.0, 22.0, 32.0]:
			var px: float = lake_pos.x + cos(a) * (lake_r + rad_off)
			var pz: float = lake_pos.z + sin(a) * (lake_r + rad_off)
			if _sample_h(px, pz) >= water_y + 1.2:
				shore_ang = a
				shore_pt = Vector2(px, pz)
				break
		if _sample_h(shore_pt.x, shore_pt.y) >= water_y + 1.2:
			break

	# Look diagonally across the cove edge (36 m sightline) so water + bank + gnarl trees + shrooms + veins ALL read inside fog!
	var tang := Vector2(-sin(shore_ang), cos(shore_ang))
	var inward := Vector2(-cos(shore_ang), -sin(shore_ang))
	var cam_xz := shore_pt - tang * 10.0 + inward * 2.0
	var cam_y: float = maxf(_sample_h(cam_xz.x, cam_xz.y), water_y) + 4.8
	var cam_pos := Vector3(cam_xz.x, cam_y, cam_xz.y)

	var bank_focus := shore_pt + tang * 26.0 + inward * 6.0
	var look_tgt := Vector3(bank_focus.x, water_y + 3.4, bank_focus.y)

	# Showcase Aether-Silver & luminous crystal veins along the near & diagonally-visible rocky shore.
	var v1_xz := shore_pt + tang * 9.0 + inward * 3.5
	var v2_xz := shore_pt + tang * 19.0 + inward * 1.5
	var v3_xz := shore_pt + tang * 31.0 - inward * 2.0
	_spawn_showcase_vein(stage, "shot_m_silver_1", "aether_silver", 1, v1_xz.x, v1_xz.y, 501, 4.8)
	_spawn_showcase_vein(stage, "shot_m_crys_1", "luminous_crystal", 1, v2_xz.x, v2_xz.y, 502, 4.8)
	_spawn_showcase_vein(stage, "shot_m_silver_2", "aether_silver", 1, v3_xz.x, v3_xz.y, 503, 5.0)

	# Add a few glowing shore mushroom clusters & gnarl trees framing the cove bank (real Wave 1 GLBs & shaders!).
	var shroom_scene: PackedScene = load("res://assets/models/arena/foliage/glow_shroom.glb") as PackedScene
	var foliage_gen: Node3D = stage_objs["foliage"] as Node3D
	if shroom_scene != null and foliage_gen != null:
		var jade_mat: Material = foliage_gen.call("_get_foliage_material", "M_shroom_jade") as Material
		var rose_mat: Material = foliage_gen.call("_get_foliage_material", "M_shroom_rose") as Material
		var shroom_spots: Array[Vector2] = [
			cam_xz + tang * 8.5 + inward * 5.0,
			v1_xz + tang * 2.5 - inward * 2.2,
			v2_xz - tang * 2.0 + inward * 3.0,
			v3_xz - tang * 4.5 - inward * 2.5,
		]
		for si in range(shroom_spots.size()):
			var sp: Vector2 = shroom_spots[si]
			var sy: float = maxf(_sample_h(sp.x, sp.y), water_y - 0.1)
			var inst: Node3D = shroom_scene.instantiate() as Node3D
			inst.position = Vector3(sp.x, sy - 0.08, sp.y)
			inst.scale = Vector3.ONE * (1.85 + float(si % 2) * 0.65)
			inst.rotation.y = float(si) * 1.35
			stage.add_child(inst)
			_apply_mat_recursive(inst, jade_mat if si % 2 == 0 else rose_mat)

	var gnarl_scene: PackedScene = load("res://assets/models/floor1/trees/gnarl_a.glb") as PackedScene
	if gnarl_scene != null and foliage_gen != null:
		var leaf_mat: Material = foliage_gen.call("_get_tree_leaf_material", Contracts.BiomeId.MYCELIAL) as Material
		var bark_mat: Material = foliage_gen.call("_get_bark_material", "gnarl") as Material
		var tree_spots: Array[Vector2] = [
			shore_pt + tang * 16.0 - inward * 4.5,
			shore_pt + tang * 28.0 - inward * 5.5,
			shore_pt + tang * 36.0 - inward * 1.0,
		]
		for ti in range(tree_spots.size()):
			var tp: Vector2 = tree_spots[ti]
			var ty: float = maxf(_sample_h(tp.x, tp.y), water_y + 0.15)
			var tinst: Node3D = gnarl_scene.instantiate() as Node3D
			tinst.position = Vector3(tp.x, ty - 0.35, tp.y)
			tinst.scale = Vector3.ONE * (1.05 + float(ti % 2) * 0.25)
			tinst.rotation.y = float(ti) * 2.1
			stage.add_child(tinst)
			_apply_tree_mats(tinst, bark_mat, leaf_mat)

	# Real bioluminescent emerald/teal/rose light pools illuminating caustic lake, bank & gnarl trees.
	_add_pool_light(stage, Vector3(v1_xz.x, water_y + 3.8, v1_xz.y), Color(0.32, 0.96, 0.90), 5.6, 42.0, 1.0)
	_add_pool_light(stage, Vector3(v2_xz.x, water_y + 6.5, v2_xz.y), Color(0.24, 0.92, 0.72), 6.2, 54.0, 0.95)
	_add_pool_light(stage, Vector3(cam_xz.x + tang.x * 7.5 + inward.x * 4.5, cam_y - 1.0, cam_xz.y + tang.y * 7.5 + inward.y * 4.5), Color(0.96, 0.42, 0.70), 3.8, 30.0, 1.1)
	_add_pool_light(stage, Vector3(bank_focus.x, water_y + 11.0, bank_focus.y), Color(0.20, 0.88, 0.74), 6.8, 66.0, 0.9)

	# Emerald haze bank clinging just above the caustic lake water.
	_env_ctrl.call("add_fog_volume", stage, Vector3(lake_pos.x, water_y + 3.0, lake_pos.z), Vector3(lake_r * 2.2, 9.5, lake_r * 2.2), 0.015, Color(0.16, 0.56, 0.48), Color(0.010, 0.048, 0.040))

	_make_camera(stage, cam_pos, look_tgt, 62.0)


func _build_w1_gilded(stage: Node3D) -> void:
	var pois: Array = _world_gen.call("get_poi_anchors", Contracts.BiomeId.GILDED) as Array
	var anchor: Vector3 = Vector3(595.0, 56.0, 25.0)
	for p in pois:
		var d: Dictionary = p
		if String(d.get("kind", "")) == "crypt_sanctuary":
			anchor = d["pos"] as Vector3
			break

	# Shift slightly outside POI exclusion so acacia/scrub/cliff rocks surround the frame.
	var focus_xz := Vector2(anchor.x - 42.0, anchor.z - 28.0)
	var focus_y: float = _sample_h(focus_xz.x, focus_xz.y)
	var focus := Vector3(focus_xz.x, focus_y, focus_xz.y)

	_add_world_stage(stage, focus, 1, 2, Vector3(0.0, 0.0, 1.0), Color(0.92, 0.64, 0.34))

	# Showcase glowing Sunsteel ore veins across foreground sandstone ridges.
	var v1 := focus_xz + Vector2(-9.0, -6.5)
	var v2 := focus_xz + Vector2(6.5, -14.0)
	var v3 := focus_xz + Vector2(-2.0, -28.0)
	_spawn_showcase_vein(stage, "shot_g_sun_1", "sunsteel", 2, v1.x, v1.y, 601, 4.6)
	_spawn_showcase_vein(stage, "shot_g_sun_2", "sunsteel", 2, v2.x, v2.y, 602, 4.8)
	_spawn_showcase_vein(stage, "shot_g_sun_3", "sunsteel", 2, v3.x, v3.y, 603, 5.2)

	# Warm crypt-amber volumetric pools casting golden dust-haze over sandstone mesas & acacia.
	_add_pool_light(stage, Vector3(v1.x, _sample_h(v1.x, v1.y) + 3.8, v1.y), Color(1.0, 0.72, 0.30), 5.2, 42.0, 1.0)
	_add_pool_light(stage, Vector3(v2.x, _sample_h(v2.x, v2.y) + 4.8, v2.y), Color(1.0, 0.64, 0.26), 5.6, 52.0, 0.95)
	_add_pool_light(stage, Vector3(focus_xz.x - 18.0, focus_y + 12.0, focus_xz.y - 42.0), Color(0.96, 0.60, 0.28), 6.8, 86.0, 0.85)
	_add_pool_light(stage, Vector3(focus_xz.x + 22.0, focus_y + 9.0, focus_xz.y + 8.0), Color(0.56, 0.44, 0.68), 3.2, 48.0, 1.0)

	# Low crypt-amber haze across the mesa floor.
	_env_ctrl.call("add_fog_volume", stage, focus + Vector3(-8.0, 4.5, -24.0), Vector3(84.0, 18.0, 74.0), 0.014, Color(0.56, 0.40, 0.28), Color(0.032, 0.018, 0.012))

	var cam_pos := Vector3(focus_xz.x + 14.0, focus_y + 5.6, focus_xz.y + 12.5)
	cam_pos.y = maxf(cam_pos.y, _sample_h(cam_pos.x, cam_pos.z) + 2.8)
	var look_tgt := Vector3(focus_xz.x - 8.0, focus_y + 3.8, focus_xz.y - 24.0)
	_make_camera(stage, cam_pos, look_tgt, 62.0)


func _build_w1_hero(stage: Node3D) -> void:
	# Clean subterranean Hollows backdrop (spawn clearing flat stone/mossy meadow) so zero distractions block silhouette.
	var hero_pos := Vector3(0.0, _sample_h(0.0, 0.0), 0.0)
	_add_world_stage(stage, hero_pos, 1, 1, Vector3(1.0, 0.0, 0.0), Color(0.30, 0.62, 0.88))

	# Tier 3 gold/cream sail glider + copper_sword (SM_HeroLongsword_v3) + aether_kite_shield (SM_HeroShield_v3) + Tier 1 warm hip lantern.
	var rig: Node3D = _spawn_hero(stage, hero_pos, 0.0, 3, true, "copper_sword", "aether_kite_shield", 1)
	var h_lantern: OmniLight3D = rig.find_child("HipLanternLight", true, false) as OmniLight3D
	if h_lantern != null:
		h_lantern.light_energy = 5.4
		h_lantern.omni_range = 14.0
		h_lantern.light_volumetric_fog_energy = 2.0
		h_lantern.distance_fade_enabled = false

	# Sunless 3-point in-world OmniLight3D rig (warm lantern key + cool cyan crystal rim + gentle slate fill).
	_add_pool_light(stage, hero_pos + Vector3(2.4, 2.35, -2.1), Color(1.0, 0.82, 0.58), 4.8, 18.0, 1.1)
	_add_pool_light(stage, hero_pos + Vector3(-2.6, 2.45, 2.3), Color(0.46, 0.86, 1.0), 5.6, 18.0, 1.05)
	_add_pool_light(stage, hero_pos + Vector3(-1.8, 1.35, -2.6), Color(0.56, 0.72, 0.94), 2.5, 14.0, 1.15)
	_add_pool_light(stage, hero_pos + Vector3(0.0, 3.8, 3.2), Color(0.40, 0.78, 0.96), 4.2, 24.0, 1.0)

	# Flank far background well off hero silhouette so crystals frame rather than overlap the head.
	_spawn_showcase_vein(stage, "shot_hero_bg_c1", "luminous_crystal", 0, -10.5, 12.0, 701, 3.8)
	_spawn_showcase_vein(stage, "shot_hero_bg_c2", "luminous_crystal", 0, 8.8, 14.5, 702, 3.8)

	# PlayerRig rotates hero_vanguard_v3 PI -> hero faces -Z; right hip lantern/sword are on +X, shield on -X.
	var cam_pos := hero_pos + Vector3(2.35, 1.65, -3.55)
	var look_tgt := hero_pos + Vector3(0.0, 1.24, 0.15)
	_make_camera(stage, cam_pos, look_tgt, 48.0)


func _apply_tree_mats(node: Node, bark_mat: Material, leaf_mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm: String = mi.name.to_lower()
		if nm.contains("far"):
			mi.visible = false
		elif mi.mesh != null and mi.mesh.get_surface_count() >= 2:
			mi.set_surface_override_material(0, bark_mat)
			mi.set_surface_override_material(1, leaf_mat)
		else:
			var is_leaf: bool = nm.contains("leaf") or nm.contains("canopy") or nm.contains("foliage") or nm.contains("crown")
			mi.material_override = leaf_mat if is_leaf else bark_mat
	for c in node.get_children():
		_apply_tree_mats(c, bark_mat, leaf_mat)


func _apply_mat_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for c in node.get_children():
		_apply_mat_recursive(c, mat)
