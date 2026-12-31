extends SceneTree

## Fresh-eyes Slime-Style visual capturer for Abyssal Vale — Final Shots 5-8 (#132/#138).
## 3-Region Daylight, Mystic Spore Jungle & Frostbound Peaks overhaul.
## Owned by `qa-visual-2`. Single authoritative DirectionalLight3D strictly inside SubterraneanEnv.
##
## Usage:
##   xvfb-run -a -s "-screen 0 1600x900x24" /home/antigravity/.local/bin/godot \
##     --rendering-driver vulkan --path /home/antigravity/abyss_survival \
##     -s res://tests/capture_playtest_views_b.gd

const OUTPUT_DIR: String = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/505582a6-930f-41e9-89aa-784a5409f8fd/playtest_renders/"
const TARGET_SIZE: Vector2i = Vector2i(1600, 900)
const WARMUP_FRAMES: int = 8
const WORLD_SEED: int = 42069

const WorldGenScript := preload("res://scripts/world/world_gen.gd")
const BiomeMaterialsScript := preload("res://scripts/art/biome_materials.gd")
const SubterraneanEnvScript := preload("res://scripts/world/subterranean_env.gd")
const LightBudgetManagerScript := preload("res://scripts/world/light_budget_manager.gd")
const CavernVaultScript := preload("res://scripts/world/cavern_vault.gd")
const ChunkStreamerScript := preload("res://scripts/world/chunk_streamer.gd")
const FoliageGeneratorScript := preload("res://scripts/world/foliage_generator.gd")
const StoneGeneratorScript := preload("res://scripts/world/stone_generator.gd")
const OreVeinScript := preload("res://scripts/world/ore_vein.gd")
const PoiMycelialScript := preload("res://scripts/world/poi_mycelial.gd")
const PoiGildedScript := preload("res://scripts/world/poi_gilded.gd")
const PlayerRigScript := preload("res://scripts/player/player_rig.gd")
const RemotePlayerScript := preload("res://scripts/player/remote_player.gd")
const MobsMycelialScript := preload("res://scripts/monsters/mobs_mycelial.gd")
const MobsGildedScript := preload("res://scripts/monsters/mobs_gilded.gd")
const BossKhafreScript := preload("res://scripts/monsters/boss_khafre.gd")
const SurfaceTelegraphScript := preload("res://scripts/vfx/surface_telegraph.gd")
const WaystonePortalScript := preload("res://scripts/building/waystone_portal.gd")
const WorldStateScript := preload("res://scripts/core/world_state.gd")
const BossBarUiScript := preload("res://scripts/ui/boss_bar_ui.gd")
const PartyHudScript := preload("res://scripts/ui/party_hud.gd")
const WorldMapUiScript := preload("res://scripts/ui/world_map_ui.gd")

var _shots: Array[Dictionary] = []
var _shot_idx: int = -1
var _frame_in_shot: int = 0
var _active_root: Node3D = null
var _env_ctrl: Node3D = null
var _light_budget: Node = null
var _world_gen: WorldGen = null
var _biome_mats: RefCounted = null
var _captured_count: int = 0
var _failed_count: int = 0
var _active_portal: Node3D = null
var _active_telegraph: Node3D = null
var _active_map: Control = null


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)

	root.size = TARGET_SIZE
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(TARGET_SIZE)
		DisplayServer.window_set_title("Abyssal Vale Final Shots 5-8")

	print("[qa-visual-2] Starting Shots 5-8 driver=%s display=%s size=%s" % [
		RenderingServer.get_video_adapter_name(),
		DisplayServer.get_name(),
		str(root.size),
	])

	_world_gen = WorldGenScript.new(WORLD_SEED)
	_biome_mats = BiomeMaterialsScript.new()

	var requested: String = _parse_only_arg()
	var all_shots: Array[Dictionary] = [
		{"id": "final_05_mycelial_depths", "builder": "_build_shot_05_mycelial"},
		{"id": "final_06_gilded_wastes", "builder": "_build_shot_06_frost_peaks"},
		{"id": "final_07_colossal_boss", "builder": "_build_shot_07_colossal_boss"},
		{"id": "final_08_coop_and_map", "builder": "_build_shot_08_coop_and_map"},
	]
	if requested.is_empty():
		_shots = all_shots
	else:
		for s in all_shots:
			if String(s["id"]).contains(requested):
				_shots.append(s)
	if _shots.is_empty():
		printerr("[qa-visual-2] No matching shots for --only=%s" % requested)
		quit(1)
		return

	_advance_shot()


func _process(delta: float) -> bool:
	if _shot_idx < 0 or _shot_idx >= _shots.size():
		return true

	if _active_portal != null and is_instance_valid(_active_portal):
		_active_portal.call("tick", maxf(delta, 0.08))
	if _active_map != null and is_instance_valid(_active_map):
		_active_map.call("step_pings", maxf(delta, 0.06))

	_frame_in_shot += 1
	if _frame_in_shot < WARMUP_FRAMES:
		return false

	_capture_current_shot()
	_advance_shot()
	return false


func _parse_only_arg() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			return arg.substr(7).strip_edges()
	return ""


func _clear_active_scene() -> void:
	_active_portal = null
	_active_telegraph = null
	_active_map = null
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
		print("[qa-visual-2] DONE captured=%d failed=%d" % [_captured_count, _failed_count])
		quit(0 if _failed_count == 0 else 1)
		return

	var spec: Dictionary = _shots[_shot_idx]
	var shot_id: String = String(spec["id"])
	var builder_name: String = String(spec["builder"])
	print("[qa-visual-2] Building shot %d/%d: %s" % [_shot_idx + 1, _shots.size(), shot_id])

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
	_verify_single_sun(_active_root, shot_id)


func _capture_current_shot() -> void:
	var spec: Dictionary = _shots[_shot_idx]
	var shot_id: String = String(spec["id"])
	var out_path: String = OUTPUT_DIR + shot_id + ".png"

	var tex: Texture2D = root.get_texture()
	if tex == null:
		printerr("[qa-visual-2] ERROR: viewport texture null for %s" % shot_id)
		_failed_count += 1
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		printerr("[qa-visual-2] ERROR: viewport image empty for %s" % shot_id)
		_failed_count += 1
		return

	var raw_w: int = img.get_width()
	var raw_h: int = img.get_height()
	if raw_w != TARGET_SIZE.x or raw_h != TARGET_SIZE.y:
		img.resize(TARGET_SIZE.x, TARGET_SIZE.y, Image.INTERPOLATE_LANCZOS)

	var stats: Dictionary = _measure_image(img)
	var err: Error = img.save_png(out_path)
	if err != OK:
		printerr("[qa-visual-2] ERROR: save_png failed (%d) for %s" % [err, out_path])
		_failed_count += 1
		return

	var sun_e: float = float(_env_ctrl.call("get_sun_energy"))
	var dir_lights: int = _count_directional_lights(_active_root)
	_captured_count += 1
	print("[qa-visual-2] SAVED %s (%dx%d mean_luma=%.3f std=%.3f dark_pct=%.1f%% black_pct=%.2f%% bright_pct=%.1f%% sun_energy=%.2f dir_lights=%d path=%s)" % [
		shot_id,
		img.get_width(),
		img.get_height(),
		float(stats["mean"]),
		float(stats["std"]),
		float(stats["dark_pct"]),
		float(stats["black_pct"]),
		float(stats["bright_pct"]),
		sun_e,
		dir_lights,
		out_path,
	])


func _verify_single_sun(node: Node, shot_id: String) -> void:
	var total_dir: int = _count_directional_lights(node)
	var env_dir: int = _count_directional_lights(_env_ctrl) if _env_ctrl != null else 0
	var sun_e: float = float(_env_ctrl.call("get_sun_energy")) if _env_ctrl != null else 0.0
	if total_dir != 1 or env_dir != 1 or sun_e <= 0.0:
		printerr("[qa-visual-2] SUN_CONTRACT_WARN in %s (total_dir=%d env_dir=%d sun_energy=%.3f)" % [
			shot_id, total_dir, env_dir, sun_e
		])
	else:
		print("[qa-visual-2] SUN_OK %s (dir_lights=1 owned_by=SubterraneanEnv sun_energy=%.2f)" % [shot_id, sun_e])


func _count_directional_lights(node: Node) -> int:
	if node == null:
		return 0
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
	var dark_n: int = 0
	var black_n: int = 0
	var bright_n: int = 0
	for y in range(0, h, 8):
		for x in range(0, w, 8):
			var c: Color = img.get_pixel(x, y)
			var l: float = c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			sum += l
			sum_sq += l * l
			if l < 0.05:
				dark_n += 1
			if l < 0.008:
				black_n += 1
			if l > 0.90:
				bright_n += 1
			n += 1
	var denom: float = maxf(1.0, float(n))
	var mean: float = sum / denom
	var variance: float = maxf(0.0, sum_sq / denom - mean * mean)
	return {
		"mean": mean,
		"std": sqrt(variance),
		"dark_pct": 100.0 * float(dark_n) / denom,
		"black_pct": 100.0 * float(black_n) / denom,
		"bright_pct": 100.0 * float(bright_n) / denom,
	}


func _add_world_stage(
	stage: Node3D,
	center_pos: Vector3,
	near_radius: int,
	far_radius: int,
	biome_weights: Vector3
) -> Dictionary:
	var vista: Node3D = CavernVaultScript.new()
	stage.add_child(vista)
	vista.call("build_vault", WORLD_SEED)

	var streamer: Node3D = ChunkStreamerScript.new()
	stage.add_child(streamer)
	streamer.call("setup", _world_gen, _biome_mats)

	var foliage: Node3D = FoliageGeneratorScript.new()
	stage.add_child(foliage)
	foliage.call("setup", _world_gen, _biome_mats, _light_budget, WORLD_SEED)

	var stones: Node3D = StoneGeneratorScript.new()
	stage.add_child(stones)
	stones.call("setup", _world_gen, _biome_mats, WORLD_SEED, _light_budget)

	var center_chunk: Vector2i = streamer.call("world_to_chunk", center_pos) as Vector2i
	streamer.call("force_load_around", center_pos, near_radius)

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

	if far_radius > near_radius:
		for dz in range(-far_radius, far_radius + 1):
			for dx in range(-far_radius, far_radius + 1):
				if absi(dx) <= near_radius and absi(dz) <= near_radius:
					continue
				var fcoord := Vector2i(center_chunk.x + dx, center_chunk.y + dz)
				if not ChunkStreamerScript.is_valid_chunk(fcoord):
					continue
				streamer.call("_load_chunk", fcoord, false)
		streamer.call("_flush_world_mask")

	_env_ctrl.call("snap_biome_mood", biome_weights, center_pos)
	_light_budget.call("set_focus_position", center_pos)
	_light_budget.call("update_budget", center_pos)

	return {"vista": vista, "streamer": streamer, "foliage": foliage, "stones": stones}


func _add_pool_light(
	parent: Node3D,
	pos: Vector3,
	col: Color,
	energy: float,
	radius: float,
	attenuation: float = 1.25,
	vol_energy: float = 1.6
) -> OmniLight3D:
	var omni := OmniLight3D.new()
	omni.position = pos
	omni.light_color = col
	omni.light_energy = energy
	omni.omni_range = radius
	omni.omni_attenuation = attenuation
	omni.shadow_enabled = false
	omni.light_volumetric_fog_energy = vol_energy
	parent.add_child(omni)
	return omni


func _make_camera(parent: Node3D, pos: Vector3, target: Vector3, fov: float = 64.0) -> Camera3D:
	var cam := Camera3D.new()
	cam.name = "CaptureCamera"
	cam.fov = fov
	cam.near = 0.15
	cam.far = 2200.0
	parent.add_child(cam)
	cam.look_at_from_position(pos, target, Vector3.UP)
	cam.current = true
	return cam


func _sample_h(x: float, z: float) -> float:
	return _world_gen.sample_height(x, z)


func _sample_slope(x: float, z: float) -> float:
	var eps: float = 2.0
	var hx: float = (_sample_h(x + eps, z) - _sample_h(x - eps, z)) / (2.0 * eps)
	var hz: float = (_sample_h(x, z + eps) - _sample_h(x, z - eps)) / (2.0 * eps)
	return Vector2(hx, hz).length()


func _spawn_showcase_vein(
	stage: Node3D,
	id: String,
	kind: String,
	biome_id: int,
	x: float,
	z: float,
	seed_v: int,
	light_e: float = 2.8,
	ice_tint: bool = false
) -> Node3D:
	var y: float = _sample_h(x, z)
	var vein: Node3D = OreVeinScript.new()
	vein.position = Vector3(x, y - 0.25, z)
	stage.add_child(vein)
	vein.call("setup", id, kind, biome_id, seed_v, null, true)
	var vl: OmniLight3D = vein.call("get_light") as OmniLight3D
	if vl != null:
		vl.light_energy = light_e
		vl.omni_range = 22.0
		vl.omni_attenuation = 1.15
		vl.light_volumetric_fog_energy = 2.4
		vl.distance_fade_enabled = false
		if ice_tint:
			vl.light_color = Color(0.54, 0.88, 1.0)
	if ice_tint:
		_tint_vein_ice(vein)
	return vein


func _tint_vein_ice(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override is ShaderMaterial:
			var sm: ShaderMaterial = (mi.material_override as ShaderMaterial).duplicate() as ShaderMaterial
			sm.set_shader_parameter("base_color", Color(0.68, 0.92, 1.0, 1.0))
			sm.set_shader_parameter("emissive_tint", Color(0.50, 0.88, 1.0, 1.0))
			sm.set_shader_parameter("rim_color", Color(0.76, 0.95, 1.0, 1.0))
			mi.material_override = sm
	for c in node.get_children():
		_tint_vein_ice(c)


func _spawn_hero(
	stage: Node3D,
	pos: Vector3,
	yaw_rad: float,
	glider_tier: int,
	deployed: bool,
	weapon_id: String,
	shield_id: String,
	lantern_tier: int,
	combat_state: String = "",
	is_blocking: bool = false
) -> Node3D:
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
	rig.call("update_pose", 0.0, 0.0, "ground", 0.0, 0.0, combat_state, "", is_blocking, false)
	var h_lantern: OmniLight3D = rig.find_child("HipLanternLight", true, false) as OmniLight3D
	if h_lantern != null:
		h_lantern.light_energy = maxf(h_lantern.light_energy, 3.8)
		h_lantern.omni_range = 18.0
		h_lantern.light_volumetric_fog_energy = 1.8
		h_lantern.distance_fade_enabled = false
	return rig


func _find_poi_by_kind(biome_id: int, kind: String) -> Dictionary:
	var pois: Array[Dictionary] = _world_gen.get_poi_anchors(biome_id)
	for d: Dictionary in pois:
		if String(d.get("kind", "")) == kind:
			return d
	return pois[0] if not pois.is_empty() else {}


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


# ===========================================================================
# Shot 5: Region 1 — Mystic Overgrown Spore Jungle
# Dynamically scans shoreline angles every 10 deg for a flat mossy beach
# (slope < 0.22) overlooking the turquoise caustic lake, gnarled jungle trees,
# glowing cyan/violet mushrooms, crimson exotic flora, 10 m Rotcap Brute,
# 14 m Abyssal Moth, floating spores & volumetric aqua-emerald light!
# ===========================================================================

func _build_shot_05_mycelial(stage: Node3D) -> void:
	var lake: Dictionary = _find_poi_by_kind(Contracts.BiomeId.MYCELIAL, "caustic_lake")
	var lake_pos: Vector3 = lake.get("pos", Vector3(-644.7, 6.2, -353.5)) as Vector3
	var lake_r: float = float(lake.get("radius", 42.0))
	var water_y: float = _world_gen.get_water_level(Contracts.BiomeId.MYCELIAL)

	var stage_objs: Dictionary = _add_world_stage(stage, lake_pos, 1, 2, Vector3(0.0, 1.0, 0.0))

	var poi_m: Node3D = PoiMycelialScript.new()
	stage.add_child(poi_m)
	poi_m.call("build", _world_gen, _light_budget, _env_ctrl)

	# Scan every 10 deg for the flattest dry organic mossy bank (slope < 0.22) with clear lake sightline.
	var best_ang: float = deg_to_rad(46.0)
	var best_r_off: float = 22.0
	var best_score: float = 9999.0
	var lake_xz := Vector2(lake_pos.x, lake_pos.z)
	for deg_i in range(0, 360, 10):
		var a: float = deg_to_rad(float(deg_i))
		var dir := Vector2(cos(a), sin(a))
		for r_off_v in [18.0, 22.0, 26.0]:
			var r_off: float = float(r_off_v)
			var pt: Vector2 = lake_xz + dir * (lake_r + r_off)
			var h: float = _sample_h(pt.x, pt.y)
			var slp: float = _sample_slope(pt.x, pt.y)
			if h < water_y + 0.15 or h > water_y + 3.5 or slp >= 0.22:
				continue
			# Verify neighbor tangents (-16m/+16m) are also flat & low so camera never lands in a cliff!
			var t := Vector2(-dir.y, dir.x)
			var p_l: Vector2 = pt - t * 14.0
			var p_r: Vector2 = pt + t * 14.0
			var slp_l: float = _sample_slope(p_l.x, p_l.y)
			var slp_r: float = _sample_slope(p_r.x, p_r.y)
			var h_l: float = _sample_h(p_l.x, p_l.y)
			var h_r: float = _sample_h(p_r.x, p_r.y)
			if slp_l >= 0.28 or slp_r >= 0.28 or absf(h_l - h) > 3.5 or absf(h_r - h) > 3.5:
				continue
			var score: float = slp + slp_l * 0.7 + slp_r * 0.7 + absf(h - (water_y + 0.9)) * 0.15
			if score < best_score:
				best_score = score
				best_ang = a
				best_r_off = r_off
	print("[qa-visual-2] Shot 5 picked shore_deg=%.0f r_off=%.1f score=%.3f" % [rad_to_deg(best_ang), best_r_off, best_score])

	var shore_pt := lake_xz + Vector2(cos(best_ang), sin(best_ang)) * (lake_r + best_r_off)
	var tang := Vector2(-sin(best_ang), cos(best_ang))
	var inward := Vector2(-cos(best_ang), -sin(best_ang))

	var cam_xz := shore_pt - tang * 16.0 + inward * 3.0
	var cam_y: float = maxf(_sample_h(cam_xz.x, cam_xz.y), water_y) + 4.4
	var cam_pos := Vector3(cam_xz.x, cam_y, cam_xz.y)

	var brute_xz := shore_pt + tang * 7.5 + inward * 11.5
	var brute_y: float = maxf(_sample_h(brute_xz.x, brute_xz.y), water_y - 0.10)
	var hero_xz := cam_xz + tang * 10.5 - inward * 0.2
	var hero_pos := Vector3(hero_xz.x, maxf(_sample_h(hero_xz.x, hero_xz.y), water_y + 0.20), hero_xz.y)
	var moth_xz := shore_pt + tang * 2.5 + inward * 24.0
	var look_tgt := Vector3(
		(brute_xz.x + moth_xz.x) * 0.5,
		water_y + 5.6,
		(brute_xz.y + moth_xz.y) * 0.5
	)

	var v1_xz := hero_xz + tang * 4.5 + inward * 4.0
	var v2_xz := brute_xz - tang * 4.5 + inward * 3.0
	_spawn_showcase_vein(stage, "f5_silver_1", "aether_silver", 1, v1_xz.x, v1_xz.y, 501, 3.6)
	_spawn_showcase_vein(stage, "f5_crys_1", "luminous_crystal", 1, v2_xz.x, v2_xz.y, 502, 3.6)

	var hero_yaw: float = atan2(hero_pos.x - brute_xz.x, hero_pos.z - brute_xz.y)
	_spawn_hero(stage, hero_pos, hero_yaw, 2, false, "aether_longsword", "aether_kite_shield", 2)

	var brute: GiantMonsterBase = MobsMycelialScript.create_rotcap_brute(Vector3(brute_xz.x, brute_y, brute_xz.y))
	stage.add_child(brute)
	brute.set_physics_process(false)
	brute.rotation.y = atan2(brute_xz.x - cam_pos.x, brute_xz.y - cam_pos.z) + 0.25

	var moth: GiantMonsterBase = MobsMycelialScript.create_abyssal_moth(Vector3(moth_xz.x, water_y, moth_xz.y))
	moth.position = Vector3(moth_xz.x, water_y + 9.0, moth_xz.y)
	stage.add_child(moth)
	moth.set_physics_process(false)
	moth.rotation.y = atan2(moth_xz.x - cam_pos.x, moth_xz.y - cam_pos.z) + 0.50

	# Giant glowing jade/violet mushroom clusters + crimson exotic flora accents along shore.
	var shroom_scene: PackedScene = load("res://assets/models/arena/foliage/glow_shroom.glb") as PackedScene
	var flower_scene: PackedScene = load("res://assets/models/arena/foliage/flower_carpet.glb") as PackedScene
	var foliage_gen: Node3D = stage_objs["foliage"] as Node3D
	if shroom_scene != null and foliage_gen != null:
		var jade_mat: Material = foliage_gen.call("_get_foliage_material", "M_shroom_jade") as Material
		var rose_mat: Material = foliage_gen.call("_get_foliage_material", "M_shroom_rose") as Material
		var shroom_spots: Array[Dictionary] = [
			{"xz": hero_xz + tang * 2.0 - inward * 5.2, "sc": 2.1, "rose": true},
			{"xz": brute_xz + tang * 7.8 - inward * 2.2, "sc": 3.0, "rose": true},
			{"xz": brute_xz - tang * 6.5 - inward * 6.0, "sc": 2.5, "rose": false},
			{"xz": brute_xz + tang * 14.5 - inward * 1.5, "sc": 2.8, "rose": false},
		]
		for si in range(shroom_spots.size()):
			var sp: Vector2 = shroom_spots[si]["xz"] as Vector2
			var sy: float = maxf(_sample_h(sp.x, sp.y), water_y - 0.1)
			var inst: Node3D = shroom_scene.instantiate() as Node3D
			inst.position = Vector3(sp.x, sy - 0.12, sp.y)
			inst.scale = Vector3.ONE * float(shroom_spots[si]["sc"])
			inst.rotation.y = float(si) * 1.4
			stage.add_child(inst)
			_apply_mat_recursive(inst, rose_mat if bool(shroom_spots[si]["rose"]) else jade_mat)

	if flower_scene != null and foliage_gen != null:
		var crim_mat: Material = foliage_gen.call("_get_foliage_material", "M_crimson") as Material
		if crim_mat != null:
			var crim_spots: Array[Vector2] = [
				hero_xz + tang * 3.0 + inward * 1.8,
				hero_xz + tang * 7.5 + inward * 0.5,
				brute_xz - tang * 3.5 + inward * 2.0,
				brute_xz + tang * 5.5 + inward * 1.2,
			]
			for ci in range(crim_spots.size()):
				var cp: Vector2 = crim_spots[ci]
				var cy: float = maxf(_sample_h(cp.x, cp.y), water_y + 0.05)
				var finst: Node3D = flower_scene.instantiate() as Node3D
				finst.position = Vector3(cp.x, cy - 0.04, cp.y)
				finst.scale = Vector3.ONE * (1.8 + float(ci % 2) * 0.5)
				finst.rotation.y = float(ci) * 1.7
				stage.add_child(finst)
				_apply_mat_recursive(finst, crim_mat)

	var pool_xz := brute_xz - tang * 4.5 + inward * 0.5
	var pool: Node3D = SurfaceTelegraphScript.spawn_toxic_pool(stage, Vector3(pool_xz.x, _sample_h(pool_xz.x, pool_xz.y), pool_xz.y), 3.8, 5.0)
	if pool != null:
		pool.call("stop")
		pool.call("set_progress", 0.48)

	# Soft bioluminescent shore pools complementing the sunlit mystic canopy god-rays.
	_add_pool_light(stage, Vector3(brute_xz.x, brute_y + 7.5, brute_xz.y), Color(0.28, 0.96, 0.78), 4.8, 46.0, 1.0, 2.2)
	_add_pool_light(stage, Vector3(moth_xz.x, water_y + 11.0, moth_xz.y), Color(0.92, 0.46, 0.96), 4.2, 42.0, 1.0, 2.0)
	_add_pool_light(stage, Vector3(lake_pos.x, water_y + 9.0, lake_pos.z), Color(0.26, 0.92, 0.84), 4.4, 62.0, 0.95, 2.0)

	_make_camera(stage, cam_pos, look_tgt, 64.0)


# ===========================================================================
# Shot 6: Region 2 — Frostbound Peaks (Frost Area)
# Bright snowfields, cool blue shadows, frosted alpine pines, glacial
# ice-crystal spires, snowflakes, frost-rimmed sanctuary with roaring
# orange-amber F1Fire braziers, 11 m Ushabti Frost-Colossus, hero!
# ===========================================================================

func _build_shot_06_frost_peaks(stage: Node3D) -> void:
	var sanc: Dictionary = _find_poi_by_kind(Contracts.BiomeId.GILDED, "crypt_sanctuary")
	var anchor: Vector3 = sanc.get("pos", Vector3(730.0, 44.0, 210.0)) as Vector3
	anchor.y = _sample_h(anchor.x, anchor.z)

	_add_world_stage(stage, anchor, 1, 2, Vector3(0.0, 0.0, 1.0))

	var poi_g: Node3D = PoiGildedScript.new()
	stage.add_child(poi_g)
	poi_g.call("build", _world_gen, _light_budget, _env_ctrl)

	var boss_pos: Vector3 = _world_gen.get_boss_altar_pos(Contracts.BiomeId.GILDED)
	var dir_boss := Vector2(boss_pos.x - anchor.x, boss_pos.z - anchor.z)
	var fwd_xz := Vector3(dir_boss.x, 0.0, dir_boss.y).normalized() if dir_boss.length_squared() > 1.0 else Vector3(0.0, 0.0, 1.0)
	var right_xz := Vector3(-fwd_xz.z, 0.0, fwd_xz.x)

	# 11 m Ushabti guardian unobstructed in front of the frost-rimmed sanctuary colonnade, facing camera/hero.
	var colossus_pos := anchor + fwd_xz * 15.8 - right_xz * 4.2
	colossus_pos.y = maxf(_sample_h(colossus_pos.x, colossus_pos.z), anchor.y + 0.45)
	var ushabti: GiantMonsterBase = MobsGildedScript.create_ushabti_colossus(colossus_pos)
	stage.add_child(ushabti)
	ushabti.set_physics_process(false)

	var hero_pos := anchor + fwd_xz * 22.5 + right_xz * 4.0
	hero_pos.y = _sample_h(hero_pos.x, hero_pos.z)
	var cam_pos := anchor + fwd_xz * 29.0 - right_xz * 9.5 + Vector3(0.0, 4.2, 0.0)
	cam_pos.y = maxf(cam_pos.y, _sample_h(cam_pos.x, cam_pos.z) + 2.4)
	ushabti.rotation.y = atan2(colossus_pos.x - cam_pos.x, colossus_pos.z - cam_pos.z) + PI + 0.20

	var hero_yaw: float = atan2(hero_pos.x - colossus_pos.x, hero_pos.z - colossus_pos.z)
	_spawn_hero(stage, hero_pos, hero_yaw, 3, false, "sunsteel_blade", "sunsteel_aegis", 3)

	# Glacial ice-crystal spires framing the snowy approach.
	var v1 := anchor + fwd_xz * 20.0 - right_xz * 11.5
	var v2 := anchor + fwd_xz * 14.5 + right_xz * 13.0
	var v3 := anchor - fwd_xz * 10.0 + right_xz * 16.0
	_spawn_showcase_vein(stage, "f6_ice_1", "sunsteel", 2, v1.x, v1.z, 601, 2.6, true)
	_spawn_showcase_vein(stage, "f6_ice_2", "sunsteel", 2, v2.x, v2.z, 602, 2.8, true)
	_spawn_showcase_vein(stage, "f6_ice_3", "sunsteel", 2, v3.x, v3.z, 603, 2.8, true)

	# Crisp glacial blue ambient bounce contrasting against roaring orange-amber sanctuary braziers.
	_add_pool_light(stage, cam_pos + Vector3(-8.0, 7.0, 2.0), Color(0.56, 0.82, 1.0), 3.0, 52.0, 1.0, 1.6)
	_add_pool_light(stage, anchor + Vector3(0.0, 12.0, 0.0) - fwd_xz * 10.0, Color(0.62, 0.86, 1.0), 3.6, 62.0, 0.95, 1.8)

	_env_ctrl.call("add_fog_volume", stage, anchor + Vector3(0.0, 5.0, 0.0), Vector3(96.0, 18.0, 90.0), 0.0022, Color(0.72, 0.88, 1.0), Color(0.015, 0.032, 0.056))

	var look_tgt := anchor + fwd_xz * 6.5 + Vector3(0.0, 6.4, 0.0)
	_make_camera(stage, cam_pos, look_tgt, 66.0)


# ===========================================================================
# Shot 7: Frostbound Peaks Colossal Boss — 24 m Khafre on snow-swept frozen
# dais ringed by roaring braziers, crisp glacial blue volumetric fog,
# surface-conforming molten AoE rings wrapping onto snowy stone steps, BossBarUi!
# ===========================================================================

func _build_shot_07_colossal_boss(stage: Node3D) -> void:
	var dais_pos: Vector3 = _world_gen.get_boss_altar_pos(Contracts.BiomeId.GILDED)
	dais_pos.y = _sample_h(dais_pos.x, dais_pos.z)

	_add_world_stage(stage, dais_pos, 1, 2, Vector3(0.0, 0.0, 1.0))

	var poi_g: Node3D = PoiGildedScript.new()
	stage.add_child(poi_g)
	poi_g.call("build", _world_gen, _light_budget, _env_ctrl)

	var boss_pos := Vector3(dais_pos.x - 4.5, dais_pos.y + 0.12, dais_pos.z - 5.5)
	var khafre: GiantMonsterBase = BossKhafreScript.create(boss_pos, 1)
	khafre.name = "BossKhafre"
	stage.add_child(khafre)
	khafre.set_physics_process(false)
	khafre.set_phase(2)
	khafre.current_hp = 5400.0
	khafre.current_poise = 520.0

	var hero_pos := Vector3(dais_pos.x + 11.5, _sample_h(dais_pos.x + 11.5, dais_pos.z + 18.5), dais_pos.z + 18.5)
	khafre.rotation.y = atan2(boss_pos.x - hero_pos.x, boss_pos.z - hero_pos.z)
	var hero_yaw: float = atan2(hero_pos.x - boss_pos.x, hero_pos.z - boss_pos.z)
	_spawn_hero(stage, hero_pos, hero_yaw, 3, false, "sunsteel_blade", "sunsteel_aegis", 3, "", true)

	# Surface-conforming molten AoE ground telegraph wrapping across frozen dais & steps.
	var tel_pos := Vector3(dais_pos.x + 4.5, dais_pos.y + 0.4, dais_pos.z + 10.5)
	var tel: Node3D = SurfaceTelegraphScript.spawn_circle(stage, tel_pos, 13.5, 2.0, Color(1.0, 0.56, 0.16, 1.0))
	if tel != null:
		tel.call("stop")
		tel.call("set_progress", 0.58)
		_active_telegraph = tel

	var inner_tel: Node3D = SurfaceTelegraphScript.spawn_circle(stage, Vector3(boss_pos.x + 2.0, dais_pos.y + 0.4, boss_pos.z + 4.5), 7.5, 2.0, Color(1.0, 0.34, 0.12, 1.0))
	if inner_tel != null:
		inner_tel.call("stop")
		inner_tel.call("set_progress", 0.42)

	# Cool glacial ice-blue rim/key contrasting with warm brazier fire & Khafre's molten amber seams.
	_add_pool_light(stage, boss_pos + Vector3(-14.0, 20.0, -10.0), Color(0.54, 0.80, 1.0), 4.8, 72.0, 0.95, 2.4)
	_add_pool_light(stage, boss_pos + Vector3(10.0, 14.0, 14.0), Color(1.0, 0.72, 0.38), 3.6, 56.0, 1.0, 1.6)
	_add_pool_light(stage, hero_pos + Vector3(2.2, 2.4, 2.0), Color(1.0, 0.82, 0.52), 2.4, 20.0, 1.15, 1.4)

	_env_ctrl.call("add_fog_volume", stage, dais_pos + Vector3(0.0, 7.5, 0.0), Vector3(114.0, 26.0, 114.0), 0.0018, Color(0.70, 0.86, 1.0), Color(0.015, 0.032, 0.056))

	var cam_pos := hero_pos + Vector3(5.8, 3.4, 9.8)
	cam_pos.y = maxf(cam_pos.y, _sample_h(cam_pos.x, cam_pos.z) + 2.4)
	var look_tgt := boss_pos + Vector3(1.5, 12.2, 2.0)
	_make_camera(stage, cam_pos, look_tgt, 70.0)

	var canvas := CanvasLayer.new()
	canvas.name = "BossUiLayer"
	stage.add_child(canvas)
	var boss_bar: Control = BossBarUiScript.new()
	boss_bar.name = "BossBarUi"
	canvas.add_child(boss_bar)
	boss_bar.call("bind_boss", khafre)
	boss_bar.call("update_from_values", "Khafre, Sunless Colossus", 5400.0, 9600.0, 520.0, 920.0, 2, 3, false, false)
	boss_bar.call("step_ui", 0.016)


# ===========================================================================
# Shot 8: Sunlit Forest Ruins Co-op + Glowing Waystone Portal + Unclipped
# WorldMapUi (all 3 regions: emerald, turquoise, frosty white-blue!) + PartyHud
# ===========================================================================

func _build_shot_08_coop_and_map(stage: Node3D) -> void:
	var center := Vector3(0.0, _sample_h(0.0, 0.0), 0.0)
	_add_world_stage(stage, center, 1, 2, Vector3(1.0, 0.0, 0.0))

	# Looking from z=-8.2 toward (-3.6, y, 2.2), +X is screen-LEFT:
	#   Lyra (~px 160), glowing WaystonePortal (~px 416), Local Hero (~px 576), WorldMapUi (772..1574).
	var portal_pos := Vector3(1.1, _sample_h(1.1, 3.4), 3.4)
	var portal: Node3D = WaystonePortalScript.new()
	portal.name = "ShowcaseWaystone"
	portal.position = portal_pos
	portal.rotation_degrees.y = 18.0
	stage.add_child(portal)

	var ws: WorldState = WorldStateScript.new()
	portal.call("set_tag", "HollowsGate", ws)
	ws.portals["partner_mycelial"] = {
		"tag": "HollowsGate",
		"pos": [-612.0, 12.0, -340.0],
		"yaw": 120.0,
	}
	portal.call("refresh_link", ws)
	portal.call("tick", 2.4)
	_active_portal = portal

	var p1_pos := Vector3(-0.65, _sample_h(-0.65, 0.65), 0.65)
	_spawn_hero(stage, p1_pos, 0.42, 2, false, "aether_longsword", "aether_kite_shield", 2)

	var p2_pos := Vector3(2.85, _sample_h(2.85, 0.55), 0.55)
	var friend: Node3D = RemotePlayerScript.new()
	friend.name = "RemoteFriend_Lyra"
	friend.position = p2_pos
	stage.add_child(friend)
	friend.call("setup", 5, {
		"name": "Lyra",
		"dye": {
			"cloth": Color(0.76, 0.28, 0.24, 1.0),
			"cream": Color(0.90, 0.82, 0.70, 1.0),
			"leather": Color(0.38, 0.24, 0.16, 1.0),
			"steel": Color(0.80, 0.78, 0.74, 1.0),
		},
		"pos": p2_pos,
		"weapon_id": "copper_sword",
		"shield_id": "wood_buckler",
		"lantern_tier": 2,
		"glider_tier": 2,
	})
	friend.call("push_snapshot", {
		"pos": p2_pos,
		"vel": Vector3.ZERO,
		"yaw": -0.38,
		"flight_state": "ground",
		"hp": 112.0,
		"max_hp": 140.0,
	})
	friend.call("step_interpolation", 1.0)
	var f_lantern: OmniLight3D = friend.find_child("HipLanternLight", true, false) as OmniLight3D
	if f_lantern != null:
		f_lantern.light_energy = 4.2
		f_lantern.omni_range = 16.0
		f_lantern.light_volumetric_fog_energy = 1.6
		f_lantern.distance_fade_enabled = false

	_spawn_showcase_vein(stage, "f8_c1", "luminous_crystal", 0, 8.7, 9.5, 801, 2.8)
	_add_pool_light(stage, portal_pos + Vector3(0.0, 2.4, -1.6), Color(0.32, 0.92, 1.0), 3.6, 22.0, 1.0, 1.8)

	var cam_pos := Vector3(0.0, p1_pos.y + 2.35, -8.2)
	cam_pos.y = maxf(cam_pos.y, _sample_h(cam_pos.x, cam_pos.z) + 1.9)
	var look_tgt := Vector3(-3.6, portal_pos.y + 1.65, 2.2)
	_make_camera(stage, cam_pos, look_tgt, 56.0)

	var canvas := CanvasLayer.new()
	canvas.name = "CoopUiLayer"
	stage.add_child(canvas)

	var party_hud: Control = PartyHudScript.new()
	party_hud.name = "PartyHud"
	party_hud.position = Vector2(18.0, 18.0)
	canvas.add_child(party_hud)
	party_hud.call("set_local_player_position", p1_pos)
	var party_peers: Array[Dictionary] = [
		{
			"peer_id": 5,
			"name": "Lyra",
			"hp": 112.0,
			"max_hp": 140.0,
			"pos": p2_pos,
			"biome": Contracts.BiomeId.HOLLOWS,
			"dye": Color(0.76, 0.28, 0.24, 1.0),
		},
		{
			"peer_id": 2,
			"name": "Torin",
			"hp": 148.0,
			"max_hp": 185.0,
			"pos": Vector3(-612.0, 14.0, -340.0),
			"biome": Contracts.BiomeId.MYCELIAL,
			"dye": Color(0.24, 0.78, 0.56, 1.0),
		},
		{
			"peer_id": 3,
			"name": "Vex",
			"hp": 92.0,
			"max_hp": 210.0,
			"pos": Vector3(685.0, 48.0, 225.0),
			"biome": Contracts.BiomeId.GILDED,
			"dye": Color(0.95, 0.70, 0.26, 1.0),
		},
	]
	party_hud.call("update_peers", party_peers)

	# WorldMapUi centered within 1180x920 logical dock scaled 0.68x (802x626 px at x=772..1574).
	var map_wrap := Control.new()
	map_wrap.name = "MapDock"
	map_wrap.position = Vector2(772.0, 138.0)
	map_wrap.size = Vector2(1180.0, 920.0)
	map_wrap.scale = Vector2(0.68, 0.68)
	canvas.add_child(map_wrap)

	var wmap: Control = WorldMapUiScript.new()
	wmap.name = "WorldMapUi"
	wmap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_wrap.add_child(wmap)
	wmap.call("setup", _world_gen)
	wmap.call("set_map_open", true)

	var scrim: Node = wmap.find_child("Scrim", true, false)
	if scrim is CanvasItem:
		(scrim as CanvasItem).visible = false

	wmap.call("reveal_around", Vector3(0.0, 12.0, 0.0), 460.0)
	wmap.call("reveal_around", Vector3(-580.0, 12.0, -320.0), 480.0)
	wmap.call("reveal_around", Vector3(620.0, 40.0, 240.0), 500.0)

	var map_peers: Array = [
		{"peer_id": 5, "name": "Lyra", "pos": Vector3(165.0, 12.0, -90.0), "yaw": -0.38, "color": Color(0.92, 0.36, 0.30, 1.0), "alive": true, "biome": 0},
		{"peer_id": 2, "name": "Torin", "pos": Vector3(-760.0, 14.0, -140.0), "yaw": 1.1, "color": Color(0.24, 0.90, 0.64, 1.0), "alive": true, "biome": 1},
		{"peer_id": 3, "name": "Vex", "pos": Vector3(685.0, 48.0, 195.0), "yaw": 2.4, "color": Color(0.98, 0.74, 0.28, 1.0), "alive": true, "biome": 2},
	]
	var map_pins: Array = [
		{"pos": Vector3(-160.0, 14.0, 220.0), "icon": "home", "label": "Base Camp"},
		{"pos": Vector3(-420.0, 10.0, 120.0), "icon": "ore", "label": "Aether Vein"},
		{"pos": Vector3(440.0, 32.0, -60.0), "icon": "campfire", "label": "Outpost"},
	]
	var map_portals: Array = [
		{"pos": Vector3(-680.0, 12.0, -520.0), "tag": "MycelialGate"},
	]
	wmap.call("update_markers", p1_pos, 0.42, map_peers, map_pins, [], Vector3(-160.0, 14.0, 220.0), null, map_portals)
	wmap.call("add_ping", Vector3(-760.0, 14.0, -140.0), "Torin", Color(0.24, 0.96, 0.78, 1.0), "Spore Altar!")
	wmap.call("add_ping", Vector3(685.0, 48.0, 195.0), "Vex", Color(1.0, 0.74, 0.28, 1.0), "Khafre Sighted!")
	wmap.call("step_pings", 0.35)
	_active_map = wmap
