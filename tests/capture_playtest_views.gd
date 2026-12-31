extends SceneTree

## Fresh-eyes Slime-Style Final Visual Capturer (Shots 1–4) for Abyssal Vale.
## Owned by `qa-visual-1`.
## Renders 1600x900 PNGs via Vulkan Forward+ (Lavapipe llvmpipe), zero sunlight,
## real Volumetric Fog, ACES tonemapper + glow.
##
## Usage:
##   xvfb-run -a -s "-screen 0 1600x900x24" /home/antigravity/.local/bin/godot \
##     --rendering-driver vulkan --path /home/antigravity/abyss_survival \
##     -s res://tests/capture_playtest_views.gd

const OUTPUT_DIR: String = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/505582a6-930f-41e9-89aa-784a5409f8fd/playtest_renders/"
const TARGET_SIZE: Vector2i = Vector2i(1600, 900)
const WARMUP_FRAMES: int = 8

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
const BuildPieceScript := preload("res://scripts/building/build_piece.gd")
const WaystonePortalScript := preload("res://scripts/building/waystone_portal.gd")
const VolumetricFireScript := preload("res://scripts/vfx/volumetric_fire.gd")
const CombatVFXScript := preload("res://scripts/vfx/combat_vfx.gd")
const SurfaceTelegraphScript := preload("res://scripts/vfx/surface_telegraph.gd")
const MobsHollowsScript := preload("res://scripts/monsters/mobs_hollows.gd")
const WorldStateScript := preload("res://scripts/core/world_state.gd")
const ItemDBScript := preload("res://scripts/data/item_db.gd")
const InventoryScript := preload("res://scripts/systems/inventory.gd")
const FoodSystemScript := preload("res://scripts/systems/food_system.gd")
const RestedComfortScript := preload("res://scripts/systems/rested_comfort.gd")
const GameHudScript := preload("res://scripts/ui/game_hud.gd")
const BossBarUiScript := preload("res://scripts/ui/boss_bar_ui.gd")
const SlimeMatScript := preload("res://scripts/art/slime_mat.gd")


class ShotPlayerProxy extends Node3D:
	var max_hp: float = 165.0
	var current_hp: float = 148.0
	var max_stamina: float = 135.0
	var current_stamina: float = 118.0
	var max_poise: float = 48.0
	var current_poise: float = 0.0
	var stagger_timer: float = 0.0
	var flight_state: String = "ground"
	var speed_kmh: float = 0.0
	var glider_tier: int = 2
	var current_updraft_lift: float = 0.0
	var is_blocking: bool = false
	var is_sliding: bool = false
	var is_rested: bool = false
	var is_toxic: bool = false
	var toxic_timer: float = 0.0
	var encumbrance_ratio: float = 0.34


class ShotMeleeProxy extends Node:
	var rally_pool: float = 0.0
	var dodge_counter_ready: bool = false
	var hp: float = 148.0
	var max_hp: float = 165.0
	var stamina: float = 118.0
	var max_stamina: float = 135.0
	var poise: float = 0.0
	var max_poise: float = 48.0

	func get_rally_ratio() -> float:
		return clampf(rally_pool / maxf(1.0, max_hp), 0.0, 1.0)

	func is_staggered() -> bool:
		return false


var _shots: Array[Dictionary] = []
var _shot_idx: int = -1
var _frame_in_shot: int = 0
var _active_root: Node3D = null
var _env_ctrl: Node3D = null
var _light_budget: Node = null
var _world_gen: RefCounted = null
var _biome_mats: RefCounted = null
var _item_db: Node = null
var _captured_count: int = 0
var _failed_count: int = 0
var _deferred_vfx_cb: Callable = Callable()
var _deferred_vfx_done: bool = false
var _hud: CanvasLayer = null
var _boss_bar: Control = null


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)

	root.size = TARGET_SIZE
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(TARGET_SIZE)
		DisplayServer.window_set_title("Abyssal Vale Final Visual QA (1-4)")

	print("[qa-visual-1] Starting driver=%s display=%s size=%s" % [
		RenderingServer.get_video_adapter_name(),
		DisplayServer.get_name(),
		str(root.size),
	])

	_world_gen = WorldGenScript.new(42069)
	_biome_mats = BiomeMaterialsScript.new()
	_item_db = ItemDBScript.new()
	_item_db.call("ensure_loaded")

	var all_shots: Array[Dictionary] = [
		{"id": "final_01_hollows_lush", "builder": "_build_shot_01_hollows"},
		{"id": "final_02_base_camp_fire", "builder": "_build_shot_02_base_camp"},
		{"id": "final_03_melee_parry_giant", "builder": "_build_shot_03_melee_parry"},
		{"id": "final_04_glider_vista", "builder": "_build_shot_04_glider_vista"},
	]
	var only_idx: int = -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only_idx = int(arg.substr(7)) - 1
	if only_idx >= 0 and only_idx < all_shots.size():
		_shots = [all_shots[only_idx]]
	else:
		_shots = all_shots

	_advance_shot()


func _process(delta: float) -> bool:
	if _shot_idx < 0 or _shot_idx >= _shots.size():
		return true

	_frame_in_shot += 1
	if _hud != null and is_instance_valid(_hud) and _hud.has_method("step_ui"):
		_hud.call("step_ui", minf(delta, 0.05))
	if _boss_bar != null and is_instance_valid(_boss_bar) and _boss_bar.has_method("step_ui"):
		_boss_bar.call("step_ui", minf(delta, 0.05))

	if _frame_in_shot == WARMUP_FRAMES - 2 and not _deferred_vfx_done and _deferred_vfx_cb.is_valid():
		_deferred_vfx_done = true
		_deferred_vfx_cb.call()

	if _frame_in_shot < WARMUP_FRAMES:
		return false

	_capture_current_shot()
	_advance_shot()
	return false


func _clear_active_scene() -> void:
	_deferred_vfx_cb = Callable()
	_deferred_vfx_done = false
	_hud = null
	_boss_bar = null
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
		if _item_db != null and is_instance_valid(_item_db):
			_item_db.free()
		_item_db = null
		print("[qa-visual-1] DONE captured=%d failed=%d" % [_captured_count, _failed_count])
		quit(0 if _failed_count == 0 else 1)
		return

	var spec: Dictionary = _shots[_shot_idx]
	var shot_id: String = String(spec["id"])
	var builder_name: String = String(spec["builder"])
	print("[qa-visual-1] Building shot %d/%d: %s" % [_shot_idx + 1, _shots.size(), shot_id])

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
	_audit_materials(_active_root, shot_id)


func _capture_current_shot() -> void:
	var spec: Dictionary = _shots[_shot_idx]
	var shot_id: String = String(spec["id"])
	var out_path: String = OUTPUT_DIR + shot_id + ".png"

	var tex: Texture2D = root.get_texture()
	if tex == null:
		printerr("[qa-visual-1] ERROR: viewport texture null for %s" % shot_id)
		_failed_count += 1
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		printerr("[qa-visual-1] ERROR: viewport image empty for %s" % shot_id)
		_failed_count += 1
		return

	var raw_w: int = img.get_width()
	var raw_h: int = img.get_height()
	if raw_w != TARGET_SIZE.x or raw_h != TARGET_SIZE.y:
		img.resize(TARGET_SIZE.x, TARGET_SIZE.y, Image.INTERPOLATE_LANCZOS)

	var stats: Dictionary = _measure_image(img)
	var err: Error = img.save_png(out_path)
	if err != OK:
		printerr("[qa-visual-1] ERROR: save_png failed (%d) for %s" % [err, out_path])
		_failed_count += 1
		return

	var sun_e: float = float(_env_ctrl.call("get_sun_energy"))
	var dir_cnt: int = _count_directional_lights(_active_root)
	_captured_count += 1
	print("[qa-visual-1] SAVED %s (%dx%d raw=%dx%d mean_luma=%.3f std=%.3f p10=%.3f p90=%.3f dark_pct=%.1f%% bright_pct=%.1f%% sun_e=%.2f dir_lights=%d path=%s)" % [
		shot_id,
		img.get_width(),
		img.get_height(),
		raw_w,
		raw_h,
		float(stats["mean"]),
		float(stats["std"]),
		float(stats["p10"]),
		float(stats["p90"]),
		float(stats["dark_pct"]),
		float(stats["bright_pct"]),
		sun_e,
		dir_cnt,
		out_path,
	])


func _verify_single_sun(node: Node, shot_id: String) -> void:
	var count: int = _count_directional_lights(node)
	var env_count: int = _count_directional_lights(_env_ctrl)
	var sun_e: float = float(_env_ctrl.call("get_sun_energy"))
	if count != 1 or env_count != 1 or sun_e <= 0.0:
		printerr("[qa-visual-1] SUN VIOLATION in %s (total_dir=%d env_dir=%d sun_energy=%.3f)" % [shot_id, count, env_count, sun_e])
	else:
		print("[qa-visual-1] Single-sun verified for %s (dir_lights=1 owner=SubterraneanEnv sun_energy=%.2f)" % [shot_id, sun_e])


func _count_directional_lights(node: Node) -> int:
	var total: int = 1 if node is DirectionalLight3D else 0
	for child in node.get_children():
		total += _count_directional_lights(child)
	return total


func _audit_materials(root_node: Node, shot_id: String) -> void:
	var std_count: int = 0
	var samples: Array[String] = []
	var seen: Dictionary = {}
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var hit: bool = false
			if mi.material_override != null:
				if mi.material_override is StandardMaterial3D:
					std_count += 1
					hit = true
			elif mi.mesh != null:
				for s in range(mi.mesh.get_surface_count()):
					var ov: Material = mi.get_surface_override_material(s)
					if ov != null:
						if ov is StandardMaterial3D:
							std_count += 1
							hit = true
					elif mi.mesh.surface_get_material(s) is StandardMaterial3D:
						std_count += 1
						hit = true
			if hit and samples.size() < 8:
				var p_nm: String = mi.get_parent().name if mi.get_parent() != null else ""
				var tag: String = "%s/%s" % [p_nm, mi.name]
				if not seen.has(tag):
					seen[tag] = true
					samples.append(tag)
		for c in cur.get_children():
			stack.append(c)
	if std_count > 0:
		print("[qa-visual-1] WARN material audit %s: %d active StandardMaterial3D surface(s) samples=%s" % [shot_id, std_count, str(samples)])
	else:
		print("[qa-visual-1] Material audit %s: 0 active StandardMaterial3D" % shot_id)


func _measure_image(img: Image) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var lumas: Array[float] = []
	var sum: float = 0.0
	var sum_sq: float = 0.0
	var dark_n: int = 0
	var bright_n: int = 0
	for y in range(0, h, 8):
		for x in range(0, w, 8):
			var c: Color = img.get_pixel(x, y)
			var l: float = c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			lumas.append(l)
			sum += l
			sum_sq += l * l
			if l < 0.08:
				dark_n += 1
			if l > 0.72:
				bright_n += 1
	lumas.sort()
	var n: int = maxi(1, lumas.size())
	var mean: float = sum / float(n)
	var variance: float = maxf(0.0, sum_sq / float(n) - mean * mean)
	var p10: float = lumas[clampi(int(float(n) * 0.10), 0, n - 1)]
	var p90: float = lumas[clampi(int(float(n) * 0.90), 0, n - 1)]
	return {
		"mean": mean,
		"std": sqrt(variance),
		"p10": p10,
		"p90": p90,
		"dark_pct": 100.0 * float(dark_n) / float(n),
		"bright_pct": 100.0 * float(bright_n) / float(n),
	}


func _add_world_stage(
	stage: Node3D,
	center_pos: Vector3,
	near_radius: int,
	far_radius: int,
	biome_weights: Vector3,
	_unused_vault_col: Color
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

	return {"vault": vault, "streamer": streamer, "foliage": foliage, "stones": stones}


func _add_pool_light(
	parent: Node3D,
	pos: Vector3,
	col: Color,
	energy: float,
	radius: float,
	attenuation: float = 1.15,
	cast_shadow: bool = false,
	fog_energy: float = 1.9
) -> OmniLight3D:
	var omni := OmniLight3D.new()
	omni.position = pos
	omni.light_color = col
	omni.light_energy = energy
	omni.omni_range = radius
	omni.omni_attenuation = attenuation
	omni.shadow_enabled = cast_shadow
	omni.light_volumetric_fog_energy = fog_energy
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


func _spawn_showcase_vein(stage: Node3D, id: String, kind: String, biome_id: int, x: float, z: float, seed_v: int, light_e: float = 3.6) -> Node3D:
	var y: float = _sample_h(x, z)
	var vein: Node3D = OreVeinScript.new()
	vein.position = Vector3(x, y - 0.25, z)
	stage.add_child(vein)
	vein.call("setup", id, kind, biome_id, seed_v, null, true)
	var vl: OmniLight3D = vein.call("get_light") as OmniLight3D
	if vl != null:
		vl.light_energy = light_e
		vl.omni_range = 24.0
		vl.omni_attenuation = 1.05
		vl.light_volumetric_fog_energy = 2.4
		vl.distance_fade_enabled = false
	return vein


func _spawn_hero(stage: Node3D, pos: Vector3, yaw_rad: float, glider_tier: int, deployed: bool, weapon_id: String, shield_id: String, lantern_tier: int, dye_idx: int = 0) -> Node3D:
	var rig: Node3D = PlayerRigScript.new()
	rig.name = "ShowcaseHero"
	rig.position = pos
	rig.rotation.y = yaw_rad
	stage.add_child(rig)
	rig.call("ensure_built")
	if rig.has_method("set_dye_palette"):
		rig.call("set_dye_palette", dye_idx)
	rig.call("set_equipped_weapon_visual", weapon_id)
	rig.call("set_equipped_shield_visual", shield_id)
	rig.call("set_glider_visual", glider_tier, deployed)
	rig.call("set_hip_lantern", lantern_tier)
	rig.call("update_pose", 0.0, 0.0, "idle", 0.0, 0.0, "", "", false, false)
	var h_lantern: OmniLight3D = rig.find_child("HipLanternLight", true, false) as OmniLight3D
	if h_lantern != null:
		h_lantern.light_energy = 4.4
		h_lantern.omni_range = 20.0
		h_lantern.light_volumetric_fog_energy = 2.0
		h_lantern.distance_fade_enabled = false
	return rig


func _make_inventory(hotbar_items: Array[Dictionary], active_idx: int = 0) -> RefCounted:
	var inv: RefCounted = InventoryScript.new(_item_db)
	for entry: Dictionary in hotbar_items:
		inv.call("add_item", String(entry["id"]), int(entry.get("count", 1)), int(entry.get("quality", 1)), float(entry.get("dur", 100.0)))
	inv.set("active_hotbar_idx", active_idx)
	return inv


func _make_foods(food_ids: Array[String], fade_last: bool = false) -> RefCounted:
	var fs: RefCounted = FoodSystemScript.new()
	for fid: String in food_ids:
		fs.call("eat_food", fid, _item_db)
	if fade_last and food_ids.size() >= 3:
		# Advance a portion so timers look lived-in.
		fs.call("tick", 220.0)
	return fs


func _attach_hud(
	stage: Node3D,
	player_proxy: ShotPlayerProxy,
	melee_proxy: ShotMeleeProxy,
	inv: RefCounted,
	foods: RefCounted,
	rested: RefCounted,
	biome_id: int,
	sheltered: bool,
	near_fire: bool
) -> CanvasLayer:
	var hud: CanvasLayer = GameHudScript.new()
	stage.add_child(hud)
	hud.call("bind_systems", player_proxy, melee_proxy, null, inv, foods, rested, null)
	hud.call("set_world_gen", _world_gen)
	hud.call("set_environment_state", biome_id, sheltered, near_fire)
	_hud = hud
	return hud


func _place_build_piece(parent: Node3D, uid: String, piece_id: String, pos: Vector3, yaw_deg: float = 0.0, extra: Dictionary = {}) -> Node3D:
	var piece: Node3D = BuildPieceScript.new()
	piece.position = pos
	piece.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(piece)
	piece.call("configure", uid, piece_id, 1, 1.0, extra, true, false)
	return piece


# ==============================================================================
# SHOT 1 — Forest Dungeon Ruins (Region 0): real PoiHollows Standing Stones,
#          moss-draped T_RuinArch + breach roots + sunlit emerald canopy + sky
# ==============================================================================
func _build_shot_01_hollows(stage: Node3D) -> void:
	var poi_script: Script = load("res://scripts/world/poi_hollows.gd") as Script
	var hero_xz := Vector2(1.5, 11.5)
	var hero_y: float = _sample_h(hero_xz.x, hero_xz.y)
	var hero_pos := Vector3(hero_xz.x, hero_y, hero_xz.y)
	var focus := Vector3(0.0, hero_y, -10.0)

	_add_world_stage(stage, focus, 1, 2, Vector3(1.0, 0.0, 0.0), Color.WHITE)

	if poi_script != null:
		var poi: Node3D = poi_script.new() as Node3D
		poi.name = "PoiHollows"
		stage.add_child(poi)
		poi.call("build", _world_gen, _light_budget, _env_ctrl)

	_spawn_hero(stage, hero_pos, 0.25, 2, false, "copper_sword", "aether_kite_shield", 1, 0)

	# Elevated 3/4 wide shot inside the r=34m tree-free clearing looking slightly upward
	# across hero + overgrown Standing Stones Sanctuary + arches + sunlit forest + open sky!
	var cam_pos := Vector3(6.8, hero_y + 4.4, 21.8)
	cam_pos.y = maxf(cam_pos.y, _sample_h(cam_pos.x, cam_pos.z) + 2.4)
	var target := Vector3(-1.0, hero_y + 8.6, -24.0)
	_make_camera(stage, cam_pos, target, 66.0)

	var p := ShotPlayerProxy.new()
	p.position = hero_pos
	p.current_hp = 144.0
	p.max_hp = 158.0
	p.current_stamina = 112.0
	p.max_stamina = 128.0
	p.glider_tier = 2
	stage.add_child(p)
	var m := ShotMeleeProxy.new()
	stage.add_child(m)

	var inv: RefCounted = _make_inventory([
		{"id": "copper_sword", "count": 1, "quality": 2, "dur": 92.0},
		{"id": "aether_kite_shield", "count": 1, "quality": 1, "dur": 98.0},
		{"id": "crude_bow", "count": 1, "quality": 1, "dur": 88.0},
		{"id": "flint_arrow", "count": 48},
		{"id": "copper_pickaxe", "count": 1, "quality": 2, "dur": 76.0},
		{"id": "copper_axe", "count": 1, "quality": 1, "dur": 84.0},
		{"id": "build_hammer", "count": 1, "quality": 1, "dur": 100.0},
		{"id": "roasted_meat", "count": 7},
	], 0)
	var foods: RefCounted = _make_foods(["roasted_meat", "boar_jerky", "wild_berries"], true)
	var rested: RefCounted = RestedComfortScript.new()
	_attach_hud(stage, p, m, inv, foods, rested, Contracts.BiomeId.HOLLOWS, false, false)


# ==============================================================================
# SHOT 2 — Sunlit Forest Base Camp: timber/stone shelter + Baku stations +
#          roaring F1Fire + swirling blue Waystone Portal + Rested/Comfort HUD
# ==============================================================================
func _build_shot_02_base_camp(stage: Node3D) -> void:
	# Flat sunlit basin clearing (18.0 m) surrounded by lush emerald forest + open azure sky above.
	var cx: float = -4.0
	var cz: float = -2.0
	var max_h: float = _sample_h(cx, cz)
	for ox in [-5.0, -2.5, 0.0, 2.5, 5.0]:
		for oz in [-5.0, -2.5, 0.0, 2.5, 5.0]:
			max_h = maxf(max_h, _sample_h(cx + ox, cz + oz))
	var base_y: float = max_h + 0.12
	var base_origin := Vector3(cx, base_y, cz)

	_add_world_stage(stage, base_origin, 1, 2, Vector3(1.0, 0.0, 0.0), Color.WHITE)

	var camp := Node3D.new()
	camp.name = "BaseCamp"
	stage.add_child(camp)

	# 4x3 stone_floor deck with raised stone plinth walls descending cleanly into terrain so ZERO pieces float.
	var floor_y: float = base_y
	for ix in [-3.0, -1.0, 1.0, 3.0]:
		for iz in [-2.0, 0.0, 2.0]:
			_place_build_piece(camp, "sf_%d_%d" % [int(ix), int(iz)], "stone_floor", Vector3(cx + ix, floor_y, cz + iz))
			if absf(ix) >= 2.9 or absf(iz) >= 1.9:
				_place_build_piece(camp, "pl_%d_%d" % [int(ix), int(iz)], "stone_wall", Vector3(cx + ix, floor_y - 1.98, cz + iz), 0.0 if absf(iz) >= 1.9 else 90.0)

	# Open-front Valheim shelter (back wall + left/right walls + pitched 26° wood roof + stone arch framing).
	var wall_y: float = floor_y + 0.16
	for ix in [-3.0, -1.0, 1.0, 3.0]:
		_place_build_piece(camp, "bw_%d" % int(ix), "wood_wall", Vector3(cx + ix, wall_y, cz - 3.0), 0.0)
	for iz in [-2.0, 0.0]:
		_place_build_piece(camp, "lw_%d" % int(iz), "wood_wall", Vector3(cx - 4.0, wall_y, cz + iz), 90.0)
	_place_build_piece(camp, "rw_back", "stone_wall", Vector3(cx + 4.0, wall_y, cz - 2.0), 90.0)
	_place_build_piece(camp, "sa_front", "stone_arch", Vector3(cx + 4.0, wall_y, cz + 0.0), 90.0)
	_place_build_piece(camp, "wd_side", "wood_door", Vector3(cx - 4.0, wall_y, cz + 2.0), 90.0)

	for ix in [-3.0, -1.0, 1.0, 3.0]:
		_place_build_piece(camp, "rf_a_%d" % int(ix), "wood_roof_26", Vector3(cx + ix, wall_y + 1.92, cz - 2.0), 0.0)
		_place_build_piece(camp, "rf_b_%d" % int(ix), "wood_roof_26", Vector3(cx + ix, wall_y + 1.92, cz + 0.0), 180.0)

	# Interior & hearth Baku props (all resting flush on floor_y + 0.15).
	var prop_y: float = floor_y + 0.15
	_place_build_piece(camp, "prop_workbench", "workbench", Vector3(cx - 2.55, prop_y, cz - 1.95), 22.0)
	_place_build_piece(camp, "prop_smelter", "smelter", Vector3(cx + 2.55, prop_y, cz - 1.75), -28.0)
	_place_build_piece(camp, "prop_bed", "bed", Vector3(cx - 2.65, prop_y, cz + 0.55), 88.0)
	_place_build_piece(camp, "prop_chair", "camp_chair", Vector3(cx - 0.65, prop_y, cz - 0.25), 145.0)
	_place_build_piece(camp, "prop_chest", "storage_chest", Vector3(cx - 0.95, prop_y, cz - 2.15), 8.0)
	_place_build_piece(camp, "prop_spit", "cooking_spit", Vector3(cx + 0.95, prop_y, cz + 0.95), -18.0)
	_place_build_piece(camp, "prop_brazier_l", "standing_brazier", Vector3(cx - 3.05, prop_y, cz + 2.25), 0.0)
	_place_build_piece(camp, "prop_torch_r", "wall_torch", Vector3(cx + 3.65, wall_y + 1.25, cz + 0.72), 0.0)

	# Real BuildPiece campfire (procedural F1Fire 3D flames + glowing coal bed + stone ring!).
	var fire_pos := Vector3(cx + 0.95, prop_y, cz + 0.95)
	_place_build_piece(camp, "prop_campfire", "campfire", fire_pos, 0.0, {"lit": true})
	_add_pool_light(camp, fire_pos + Vector3(0.0, 1.35, 0.0), Color(1.0, 0.62, 0.26), 4.8, 20.0, 1.1, false, 2.0)

	# Paired WaystonePortal standing right beside the stone camp edge (actively swirling vortex!).
	var ws: RefCounted = WorldStateScript.new()
	var portal_a_xz := Vector2(cx + 6.55, cz + 2.15)
	var portal_a_y: float = _sample_h(portal_a_xz.x, portal_a_xz.y)
	var portal_a: Node3D = WaystonePortalScript.new()
	portal_a.name = "WaystonePortal_Home"
	portal_a.position = Vector3(portal_a_xz.x, portal_a_y - 0.08, portal_a_xz.y)
	portal_a.rotation_degrees = Vector3(0.0, -32.0, 0.0)
	camp.add_child(portal_a)
	portal_a.call("set_tag", "HOLLOWS_HOME", ws)
	portal_a.call("register_in_world", ws)

	var portal_b: Node3D = WaystonePortalScript.new()
	portal_b.name = "WaystonePortal_Remote"
	portal_b.position = Vector3(cx + 42.0, _sample_h(cx + 42.0, cz - 30.0), cz - 30.0)
	camp.add_child(portal_b)
	portal_b.call("set_tag", "HOLLOWS_HOME", ws)
	portal_b.call("register_in_world", ws)
	portal_a.call("refresh_link", ws)
	portal_b.call("refresh_link", ws)
	_add_pool_light(camp, portal_a.position + Vector3(0.0, 1.9, 0.6), Color(0.30, 0.88, 1.0), 3.6, 16.0, 1.1, false, 2.0)

	_spawn_hero(stage, Vector3(cx - 0.15, prop_y, cz + 1.55), 0.72, 1, false, "copper_sword", "copper_roundshield", 1, 0)

	var cam_pos := Vector3(cx + 2.8, floor_y + 2.9, cz + 11.4)
	cam_pos.y = maxf(cam_pos.y, _sample_h(cam_pos.x, cam_pos.z) + 2.0)
	var look_tgt := Vector3(cx + 1.1, floor_y + 2.45, cz - 0.4)
	_make_camera(stage, cam_pos, look_tgt, 62.0)

	var p := ShotPlayerProxy.new()
	p.position = Vector3(cx - 0.15, prop_y, cz + 1.55)
	p.current_hp = 165.0
	p.max_hp = 165.0
	p.current_stamina = 135.0
	p.max_stamina = 135.0
	p.is_rested = true
	p.glider_tier = 1
	stage.add_child(p)
	var m := ShotMeleeProxy.new()
	stage.add_child(m)

	var inv: RefCounted = _make_inventory([
		{"id": "build_hammer", "count": 1, "quality": 1, "dur": 96.0},
		{"id": "copper_axe", "count": 1, "quality": 2, "dur": 88.0},
		{"id": "copper_pickaxe", "count": 1, "quality": 1, "dur": 79.0},
		{"id": "copper_sword", "count": 1, "quality": 2, "dur": 95.0},
		{"id": "copper_ore", "count": 18},
		{"id": "roasted_meat", "count": 9},
		{"id": "boar_jerky", "count": 6},
		{"id": "aether_shard", "count": 5},
	], 0)
	var foods: RefCounted = _make_foods(["roasted_meat", "boar_jerky", "charred_shroom"], false)
	var rested: RefCounted = RestedComfortScript.new()
	var camp_comfort: Array[String] = ["bed", "camp_chair", "banner", "trophy_shrine"]
	rested.call("tick", 10.5, true, true, camp_comfort)
	_attach_hud(stage, p, m, inv, foods, rested, Contracts.BiomeId.HOLLOWS, true, true)


# ==============================================================================
# SHOT 3 — Forest Ruins Combat: Hero vs front-facing 9 m Hollow Warlord
#          verifying STAGGER_GLOW_PARRY=0.22, flush left shield, Slash Arc & AoE
# ==============================================================================
func _build_shot_03_melee_parry(stage: Node3D) -> void:
	# Flat Hollows spawn clearing edge (18.0 m) so Warlord feet & SurfaceTelegraph plant flush on terrain.
	var arena_xz := Vector2(-2.0, -4.0)
	var arena_y: float = _sample_h(arena_xz.x, arena_xz.y)
	var arena_center := Vector3(arena_xz.x, arena_y, arena_xz.y)

	_add_world_stage(stage, arena_center, 1, 2, Vector3(1.0, 0.0, 0.0), Color.WHITE)

	var warlord_xz := arena_xz + Vector2(-4.2, -3.4)
	var warlord_pos := Vector3(warlord_xz.x, _sample_h(warlord_xz.x, warlord_xz.y) - 0.08, warlord_xz.y)
	var hero_xz := arena_xz + Vector2(1.9, 1.5)
	var hero_pos := Vector3(hero_xz.x, _sample_h(hero_xz.x, hero_xz.y), hero_xz.y)

	var warlord: Node3D = MobsHollowsScript.create_hollow_warlord(warlord_pos) as Node3D
	stage.add_child(warlord)
	# GoblinWarlordModel already faces -Z (mobs_hollows.gd:463); look_at aims -Z directly at hero/camera!
	warlord.look_at(Vector3(hero_pos.x, warlord_pos.y, hero_pos.z), Vector3.UP)
	warlord.set_physics_process(false)
	warlord.set("hp", 260.0)
	warlord.set("poise", 14.0)
	warlord.call("stun_from_parry", 4.0)

	var to_warlord: Vector3 = (warlord_pos - hero_pos)
	to_warlord.y = 0.0
	var hero_yaw: float = atan2(-to_warlord.x, -to_warlord.z)
	var rig: Node3D = _spawn_hero(stage, hero_pos, hero_yaw, 2, false, "aether_longsword", "aether_kite_shield", 2, 0)
	rig.call("update_pose", 0.0, 0.0, "ground", 0.0, 0.0, "block", "light_1", true, false)

	_spawn_showcase_vein(stage, "f3_c1", "luminous_crystal", 0, warlord_xz.x - 10.5, warlord_xz.y - 6.0, 801, 3.6)
	_spawn_showcase_vein(stage, "f3_c2", "luminous_crystal", 0, hero_xz.x + 8.5, warlord_xz.y - 10.5, 802, 3.6)
	# Focused clash flash pool right at parry impact point.
	_add_pool_light(stage, hero_pos.lerp(warlord_pos, 0.35) + Vector3(0.0, 2.0, 0.4), Color(1.0, 0.84, 0.42), 4.6, 18.0, 1.15, false, 1.8)

	# Surface-conforming AoE ground telegraph wrapping terrain under the Hollow Warlord!
	var tg: Node3D = SurfaceTelegraphScript.spawn_circle(stage, warlord_pos + Vector3(0.0, 0.25, 0.0), 6.8, 3.5, Color(1.0, 0.38, 0.14, 1.0)) as Node3D
	if tg != null:
		tg.call("_process", 1.75)
		tg.set_process(false)

	var right: Vector3 = to_warlord.normalized().cross(Vector3.UP).normalized()
	var back: Vector3 = -to_warlord.normalized()
	var cam_pos := hero_pos + back * 6.6 + right * 4.8 + Vector3(0.0, 3.0, 0.0)
	cam_pos.y = maxf(cam_pos.y, _sample_h(cam_pos.x, cam_pos.z) + 2.2)
	var look_tgt := hero_pos.lerp(warlord_pos, 0.58) + Vector3(0.0, 3.3, 0.0)
	_make_camera(stage, cam_pos, look_tgt, 64.0)

	var p := ShotPlayerProxy.new()
	p.position = hero_pos
	p.max_hp = 165.0
	p.current_hp = 122.0
	p.max_stamina = 135.0
	p.current_stamina = 64.0
	p.max_poise = 48.0
	p.current_poise = 18.0
	p.is_blocking = true
	p.glider_tier = 2
	stage.add_child(p)
	var m := ShotMeleeProxy.new()
	m.rally_pool = 24.0
	m.hp = p.current_hp
	m.max_hp = p.max_hp
	m.stamina = p.current_stamina
	m.max_stamina = p.max_stamina
	stage.add_child(m)

	var inv: RefCounted = _make_inventory([
		{"id": "aether_longsword", "count": 1, "quality": 2, "dur": 88.0},
		{"id": "aether_kite_shield", "count": 1, "quality": 2, "dur": 82.0},
		{"id": "gnarl_recurve_bow", "count": 1, "quality": 1, "dur": 95.0},
		{"id": "aether_arrow", "count": 32},
		{"id": "copper_pickaxe", "count": 1, "quality": 2, "dur": 68.0},
		{"id": "roasted_meat", "count": 6},
		{"id": "boar_jerky", "count": 4},
		{"id": "build_hammer", "count": 1, "quality": 1, "dur": 100.0},
	], 0)
	var foods: RefCounted = _make_foods(["roasted_meat", "boar_jerky", "honey_cap"], false)
	var rested: RefCounted = RestedComfortScript.new()
	var combat_comfort: Array[String] = ["bed", "camp_chair"]
	rested.call("tick", 10.5, true, true, combat_comfort)
	var hud: CanvasLayer = _attach_hud(stage, p, m, inv, foods, rested, Contracts.BiomeId.HOLLOWS, false, false)
	hud.call("set_status_active", "parry_counter", "PARRY COUNTER 2×", Color(1.0, 0.80, 0.24, 1.0), true)
	hud.call("show_callout", "PERFECT PARRY!", "Counter Slash 2× Ready", Color(1.0, 0.82, 0.26, 1.0), 3.0)

	var boss_bar: Control = BossBarUiScript.new()
	var hud_root: Control = hud.call("get_root_control") as Control
	hud_root.add_child(boss_bar)
	boss_bar.call("update_from_values", "HOLLOW WARLORD", 260.0, 420.0, 0.0, 140.0, 1, 2, false, true)
	_boss_bar = boss_bar

	var clash_pt: Vector3 = hero_pos.lerp(warlord_pos, 0.34) + Vector3(0.0, 1.65, 0.0)
	var clash_dir: Vector3 = (warlord_pos - hero_pos).normalized()
	_deferred_vfx_cb = func() -> void:
		var slash: Node3D = CombatVFXScript.spawn_slash_arc(stage, clash_pt + Vector3(0.0, 0.35, 0.0), hero_yaw + 0.85, -48.0, 3.05, Color(0.26, 0.92, 1.0, 1.0), true) as Node3D
		if slash != null:
			slash.rotation.x = 0.52
			slash.call("_process", 0.11)
			slash.set_process(false)
		var parry: Node3D = CombatVFXScript.spawn_parry_burst(stage, clash_pt, clash_dir, Color(1.0, 0.80, 0.22, 1.0)) as Node3D
		if parry != null:
			parry.call("_process", 0.09)
			parry.set_process(false)
		hud.call("spawn_screen_damage_number", Vector2(TARGET_SIZE.x * 0.59, TARGET_SIZE.y * 0.38), 104.0, true, true, false, "")


# ==============================================================================
# SHOT 4 — Sky-High Glider Vista: sculpted glider_t3.glb soaring over sunlit
#          emerald forest canopy, drifting clouds, karst spires & floating islands
# ==============================================================================
func _build_shot_04_glider_vista(stage: Node3D) -> void:
	var hero_xz := Vector2(-58.0, 12.0)
	var ground_y: float = _sample_h(hero_xz.x, hero_xz.y)
	var alt_m: float = 30.0
	var hero_pos := Vector3(hero_xz.x, ground_y + alt_m, hero_xz.y)
	var look_dir := Vector3(-0.78, -0.05, -0.60).normalized()
	var valley_focus := Vector3(hero_xz.x - 42.0, ground_y, hero_xz.y - 32.0)

	_add_world_stage(stage, valley_focus, 1, 3, Vector3(1.0, 0.0, 0.0), Color.WHITE)

	var glider_yaw: float = atan2(-look_dir.x, -look_dir.z)
	var rig: Node3D = _spawn_hero(stage, hero_pos, glider_yaw, 3, true, "sunsteel_blade", "aether_kite_shield", 3, 0)
	rig.call("update_pose", 0.0, 21.6, "glide", -0.08, 0.18, "", "", false, false)
	rig.rotation.z = -0.16
	rig.rotation.x = -0.06

	# Subtle sunlit thermal updraft wisps placed out over the valley floor (clear of glider & lens).
	_spawn_updraft_wisps(stage, hero_pos + look_dir * 42.0 + Vector3(14.0, -28.0, -4.0), 26.0, 7.0, Color(0.88, 0.98, 1.0, 0.12))
	_spawn_updraft_wisps(stage, hero_pos + look_dir * 70.0 + Vector3(-16.0, -30.0, 6.0), 32.0, 8.5, Color(0.86, 0.96, 1.0, 0.10))

	_spawn_showcase_vein(stage, "f4_v1", "luminous_crystal", 0, hero_xz.x - 28.0, hero_xz.y - 22.0, 901, 4.0)
	_spawn_showcase_vein(stage, "f4_v2", "luminous_crystal", 0, hero_xz.x - 58.0, hero_xz.y - 38.0, 902, 4.2)

	var right: Vector3 = look_dir.cross(Vector3.UP).normalized()
	var back: Vector3 = -look_dir
	var cam_pos := hero_pos + back * 7.2 + right * 4.2 + Vector3(0.0, 1.1, 0.0)
	var look_tgt := hero_pos + look_dir * 38.0 + Vector3(0.0, 1.2, 0.0)
	_make_camera(stage, cam_pos, look_tgt, 66.0)

	var p := ShotPlayerProxy.new()
	p.position = hero_pos
	p.current_hp = 165.0
	p.max_hp = 165.0
	p.current_stamina = 98.0
	p.max_stamina = 135.0
	p.flight_state = "glide"
	p.speed_kmh = 78.4
	p.glider_tier = 3
	p.current_updraft_lift = 4.2
	stage.add_child(p)
	var m := ShotMeleeProxy.new()
	stage.add_child(m)

	var inv: RefCounted = _make_inventory([
		{"id": "glider_t3", "count": 1, "quality": 2, "dur": 265.0},
		{"id": "sunsteel_blade", "count": 1, "quality": 2, "dur": 94.0},
		{"id": "aether_kite_shield", "count": 1, "quality": 2, "dur": 96.0},
		{"id": "gale_sun_bow", "count": 1, "quality": 1, "dur": 90.0},
		{"id": "sunsteel_arrow", "count": 40},
		{"id": "roasted_meat", "count": 8},
		{"id": "jade_stew", "count": 4},
		{"id": "build_hammer", "count": 1, "quality": 1, "dur": 100.0},
	], 0)
	var foods: RefCounted = _make_foods(["jade_stew", "boar_jerky", "crypt_bread"], false)
	var rested: RefCounted = RestedComfortScript.new()
	var glide_comfort: Array[String] = ["bed", "camp_chair", "trophy_shrine"]
	rested.call("tick", 10.5, true, true, glide_comfort)
	_attach_hud(stage, p, m, inv, foods, rested, Contracts.BiomeId.HOLLOWS, false, false)


func _spawn_updraft_wisps(parent: Node3D, base_pos: Vector3, height: float, radius: float, col: Color) -> void:
	var holder := Node3D.new()
	holder.name = "UpdraftWisps"
	holder.position = base_pos
	parent.add_child(holder)

	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 tint : source_color = vec4(0.42, 0.94, 1.0, 0.14);
void fragment() {
	float vfade = smoothstep(0.0, 0.28, UV.y) * smoothstep(1.0, 0.65, UV.y);
	float ufade = pow(sin(UV.x * 3.14159265), 1.6);
	float streak = 0.55 + 0.45 * sin(UV.y * 14.0 - TIME * 4.2 + UV.x * 5.0);
	float a = tint.a * vfade * ufade * streak;
	ALBEDO = tint.rgb * 1.1;
	ALPHA = clamp(a, 0.0, 0.26);
}
"""
	mat.shader = sh
	mat.set_shader_parameter("tint", col)

	for i in range(4):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs: int = 20
		var ang0: float = float(i) * TAU / 4.0
		var half_w: float = 0.20
		for s in range(segs):
			var t0: float = float(s) / float(segs)
			var t1: float = float(s + 1) / float(segs)
			var a0: float = ang0 + t0 * 2.1
			var a1: float = ang0 + t1 * 2.1
			var r0: float = radius * (0.45 + 0.50 * t0)
			var r1: float = radius * (0.45 + 0.50 * t1)
			var c0 := Vector3(cos(a0) * r0, t0 * height, sin(a0) * r0)
			var c1 := Vector3(cos(a1) * r1, t1 * height, sin(a1) * r1)
			var p0 := Vector3(-sin(a0), 0.0, cos(a0)) * half_w
			var p1 := Vector3(-sin(a1), 0.0, cos(a1)) * half_w
			st.set_uv(Vector2(0.0, t0)); st.add_vertex(c0 - p0)
			st.set_uv(Vector2(1.0, t0)); st.add_vertex(c0 + p0)
			st.set_uv(Vector2(1.0, t1)); st.add_vertex(c1 + p1)
			st.set_uv(Vector2(0.0, t0)); st.add_vertex(c0 - p0)
			st.set_uv(Vector2(1.0, t1)); st.add_vertex(c1 + p1)
			st.set_uv(Vector2(0.0, t1)); st.add_vertex(c1 - p1)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		holder.add_child(mi)
