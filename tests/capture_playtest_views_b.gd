extends SceneTree

## Fresh-eyes Slime-Style visual capturer for Abyssal Vale — Wave A+B Showcase.
## Renders 5 AAA 1600x900 Vulkan Forward+ screenshots:
##   1. final_05_mycelial_depths.png       — Mystic Spore Jungle + Brute/Moth/Serpent + HUD
##   2. final_06_gilded_wastes.png         — Frostbound Peaks + Pines + Ushabti (clear of arch!) + FrostWolf + HUD
##   3. final_07_colossal_boss.png         — 24 m Khafre + Sunsteel armor hero + AoE + BossBar + HUD
##   4. final_08_coop_and_map.png          — Co-op distinct 3D armor sets + Portal + PartyHud + WorldMapUi
##   5. final_10_hunting_chopping_mining.png — Survival glade: Hide armor, Flint Axe, tree chop, copper vein, WorldDrops, Stag, Boar, toasts
## Owned by `qa-vis-b`. Single authoritative DirectionalLight3D strictly inside SubterraneanEnv.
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
const HarvestableTreeScript := preload("res://scripts/world/harvestable_tree.gd")
const OreVeinScript := preload("res://scripts/world/ore_vein.gd")
const PoiMycelialScript := preload("res://scripts/world/poi_mycelial.gd")
const PoiGildedScript := preload("res://scripts/world/poi_gilded.gd")
const PlayerRigScript := preload("res://scripts/player/player_rig.gd")
const RemotePlayerScript := preload("res://scripts/player/remote_player.gd")
const MobsHollowsScript := preload("res://scripts/monsters/mobs_hollows.gd")
const MobsMycelialScript := preload("res://scripts/monsters/mobs_mycelial.gd")
const MobsGildedScript := preload("res://scripts/monsters/mobs_gilded.gd")
const BossKhafreScript := preload("res://scripts/monsters/boss_khafre.gd")
const SurfaceTelegraphScript := preload("res://scripts/vfx/surface_telegraph.gd")
const CombatVfxScript := preload("res://scripts/vfx/combat_vfx.gd")
const WaystonePortalScript := preload("res://scripts/building/waystone_portal.gd")
const WorldDropScript := preload("res://scripts/systems/world_drop.gd")
const InventoryScript := preload("res://scripts/systems/inventory.gd")
const FoodSystemScript := preload("res://scripts/systems/food_system.gd")
const WorldStateScript := preload("res://scripts/core/world_state.gd")
const ItemDbScript := preload("res://scripts/data/item_db.gd")
const RecipeDbScript := preload("res://scripts/data/recipe_db.gd")
const GameHudScript := preload("res://scripts/ui/game_hud.gd")
const BossBarUiScript := preload("res://scripts/ui/boss_bar_ui.gd")
const PartyHudScript := preload("res://scripts/ui/party_hud.gd")
const WorldMapUiScript := preload("res://scripts/ui/world_map_ui.gd")


class _HudStatsProxy:
	extends Node

	var current_hp: float = 120.0
	var max_hp: float = 120.0
	var current_stamina: float = 95.0
	var max_stamina: float = 100.0
	var current_poise: float = 0.0
	var max_poise: float = 48.0
	var stagger_timer: float = 0.0
	var is_rested: bool = false
	var is_blocking: bool = false
	var is_sliding: bool = false
	var flight_state: String = "ground"
	var speed_kmh: float = 0.0
	var current_updraft_lift: float = 0.0
	var glider_tier: int = 0
	var glider: RefCounted = null


var _shots: Array[Dictionary] = []
var _shot_idx: int = -1
var _frame_in_shot: int = 0
var _active_root: Node3D = null
var _env_ctrl: Node3D = null
var _light_budget: Node = null
var _world_gen: WorldGen = null
var _biome_mats: RefCounted = null
var _item_db: Node = null
var _recipe_db: Node = null
var _owns_item_db: bool = false
var _owns_recipe_db: bool = false
var _captured_count: int = 0
var _failed_count: int = 0
var _active_portal: Node3D = null
var _active_telegraph: Node3D = null
var _active_map: Control = null
var _active_hud: CanvasLayer = null


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)

	root.size = TARGET_SIZE
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(TARGET_SIZE)
		DisplayServer.window_set_title("Abyssal Vale Wave A+B Showcase (qa-vis-b)")

	print("[qa-vis-b] Starting 5 shots driver=%s display=%s size=%s" % [
		RenderingServer.get_video_adapter_name(),
		DisplayServer.get_name(),
		str(root.size),
	])

	_ensure_dbs()
	_world_gen = WorldGenScript.new(WORLD_SEED)
	_biome_mats = BiomeMaterialsScript.new()

	var requested: String = _parse_only_arg()
	var all_shots: Array[Dictionary] = [
		{"id": "final_05_mycelial_depths", "builder": "_build_shot_05_mycelial"},
		{"id": "final_06_gilded_wastes", "builder": "_build_shot_06_frost_peaks"},
		{"id": "final_07_colossal_boss", "builder": "_build_shot_07_colossal_boss"},
		{"id": "final_08_coop_and_map", "builder": "_build_shot_08_coop_and_map"},
		{"id": "final_10_hunting_chopping_mining", "builder": "_build_shot_10_survival_showcase"},
	]
	if requested.is_empty():
		_shots = all_shots
	else:
		var tokens: PackedStringArray = requested.split(",", false)
		for s in all_shots:
			var sid: String = String(s["id"])
			for tok in tokens:
				if sid.contains(tok.strip_edges()):
					_shots.append(s)
					break
	if _shots.is_empty():
		printerr("[qa-vis-b] No matching shots for --only=%s" % requested)
		_cleanup_dbs()
		quit(1)
		return

	_advance_shot()


func _ensure_dbs() -> void:
	_item_db = root.get_node_or_null(Contracts.AUTOLOAD_ITEMS)
	if _item_db == null:
		_item_db = ItemDbScript.new()
		_item_db.name = "ItemDB_Showcase"
		root.add_child(_item_db)
		_owns_item_db = true
	if _item_db.has_method("ensure_loaded"):
		_item_db.call("ensure_loaded")

	_recipe_db = root.get_node_or_null(Contracts.AUTOLOAD_RECIPES)
	if _recipe_db == null:
		_recipe_db = RecipeDbScript.new()
		_recipe_db.name = "RecipeDB_Showcase"
		root.add_child(_recipe_db)
		_owns_recipe_db = true
	if _recipe_db.has_method("ensure_loaded"):
		_recipe_db.call("ensure_loaded")


func _cleanup_dbs() -> void:
	if _owns_item_db and _item_db != null and is_instance_valid(_item_db):
		if _item_db.get_parent() == root:
			root.remove_child(_item_db)
		_item_db.free()
	_item_db = null
	if _owns_recipe_db and _recipe_db != null and is_instance_valid(_recipe_db):
		if _recipe_db.get_parent() == root:
			root.remove_child(_recipe_db)
		_recipe_db.free()
	_recipe_db = null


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
	_active_hud = null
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
		_cleanup_dbs()
		print("[qa-vis-b] DONE captured=%d failed=%d" % [_captured_count, _failed_count])
		quit(0 if _failed_count == 0 else 1)
		return

	var spec: Dictionary = _shots[_shot_idx]
	var shot_id: String = String(spec["id"])
	var builder_name: String = String(spec["builder"])
	print("[qa-vis-b] Building shot %d/%d: %s" % [_shot_idx + 1, _shots.size(), shot_id])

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
		printerr("[qa-vis-b] ERROR: viewport texture null for %s" % shot_id)
		_failed_count += 1
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		printerr("[qa-vis-b] ERROR: viewport image empty for %s" % shot_id)
		_failed_count += 1
		return

	var raw_w: int = img.get_width()
	var raw_h: int = img.get_height()
	if raw_w != TARGET_SIZE.x or raw_h != TARGET_SIZE.y:
		img.resize(TARGET_SIZE.x, TARGET_SIZE.y, Image.INTERPOLATE_LANCZOS)

	var stats: Dictionary = _measure_image(img)
	var err: Error = img.save_png(out_path)
	if err != OK:
		printerr("[qa-vis-b] ERROR: save_png failed (%d) for %s" % [err, out_path])
		_failed_count += 1
		return

	var sun_e: float = float(_env_ctrl.call("get_sun_energy"))
	var dir_lights: int = _count_directional_lights(_active_root)
	_captured_count += 1
	print("[qa-vis-b] SAVED %s (%dx%d mean_luma=%.3f std=%.3f dark_pct=%.1f%% black_pct=%.2f%% bright_pct=%.1f%% sun_energy=%.2f dir_lights=%d path=%s)" % [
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
		printerr("[qa-vis-b] SUN_CONTRACT_WARN in %s (total_dir=%d env_dir=%d sun_energy=%.3f)" % [
			shot_id, total_dir, env_dir, sun_e
		])
	else:
		print("[qa-vis-b] SUN_OK %s (dir_lights=1 owned_by=SubterraneanEnv sun_energy=%.2f)" % [shot_id, sun_e])


func _audit_materials(root_node: Node, shot_id: String) -> void:
	var counts: Dictionary = {"std": 0, "outline": 0}
	_audit_materials_rec(root_node, counts)
	print("[qa-vis-b] MAT_AUDIT %s std_mats=%d next_pass_outlines=%d" % [
		shot_id, int(counts["std"]), int(counts["outline"])
	])


func _audit_materials_rec(node: Node, counts: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override != null:
			_check_mat(mi.material_override, counts)
		elif mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var m: Material = mi.get_surface_override_material(s)
				if m == null:
					m = mi.mesh.surface_get_material(s)
				if m != null:
					_check_mat(m, counts)
	elif node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		if mmi.material_override != null:
			_check_mat(mmi.material_override, counts)
		elif mmi.multimesh != null and mmi.multimesh.mesh != null:
			var mm: Mesh = mmi.multimesh.mesh
			for s in range(mm.get_surface_count()):
				var m2: Material = mm.surface_get_material(s)
				if m2 != null:
					_check_mat(m2, counts)
	for c in node.get_children():
		_audit_materials_rec(c, counts)


func _check_mat(m: Material, counts: Dictionary) -> void:
	if m is StandardMaterial3D:
		counts["std"] = int(counts["std"]) + 1
	if m.next_pass != null:
		counts["outline"] = int(counts["outline"]) + 1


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
	vein.position = Vector3(x, y - 0.18, z)
	stage.add_child(vein)
	vein.call("setup", id, kind, biome_id, seed_v, null, true)
	var vl: OmniLight3D = vein.call("get_light") as OmniLight3D
	if vl != null:
		vl.light_energy = light_e
		vl.omni_range = 20.0
		vl.omni_attenuation = 1.15
		vl.light_volumetric_fog_energy = 1.8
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
	armor_ids: Array[String] = [],
	combat_state: String = "",
	attack_key: String = "",
	is_blocking: bool = false
) -> Node3D:
	var rig: Node3D = PlayerRigScript.new()
	rig.name = "ShowcaseHero"
	rig.position = pos
	rig.rotation.y = yaw_rad
	stage.add_child(rig)
	rig.call("ensure_built")
	if armor_ids.size() == 3:
		rig.call("set_equipped_armor", armor_ids[0], armor_ids[1], armor_ids[2])
	rig.call("set_equipped_weapon_visual", weapon_id)
	rig.call("set_equipped_shield_visual", shield_id)
	rig.call("set_glider_visual", glider_tier, deployed)
	rig.call("set_hip_lantern", lantern_tier)
	rig.call("update_pose", 0.0, 0.0, "ground", 0.0, 0.0, combat_state, attack_key, is_blocking, false)
	var h_lantern: OmniLight3D = rig.find_child("HipLanternLight", true, false) as OmniLight3D
	if h_lantern != null and lantern_tier > 0:
		h_lantern.light_energy = maxf(h_lantern.light_energy, 3.2)
		h_lantern.omni_range = 16.0
		h_lantern.light_volumetric_fog_energy = 1.4
		h_lantern.distance_fade_enabled = false
	return rig


func _build_hud_overlay(
	stage: Node3D,
	biome_id: int,
	hotbar_ids: Array[String],
	active_idx: int,
	food_ids: Array[String],
	hp_cur: float,
	hp_max: float,
	sta_cur: float,
	sta_max: float,
	sheltered: bool = false,
	near_fire: bool = false
) -> CanvasLayer:
	var inv: RefCounted = InventoryScript.new(_item_db, _recipe_db)
	for i in range(mini(hotbar_ids.size(), 8)):
		var iid: String = hotbar_ids[i]
		if iid.is_empty():
			continue
		var cnt: int = 1
		var def: Dictionary = _item_db.call("get_item", iid) as Dictionary
		var cat: String = String(def.get("category", ""))
		if cat == "food" or cat == "material" or cat == "consumable":
			cnt = 6
		inv.set("slots", inv.get("slots"))
		inv.slots[i] = Contracts.make_item_stack(iid, cnt, 1, 100.0)
	inv.active_hotbar_idx = clampi(active_idx, 0, 7)

	var foods: RefCounted = FoodSystemScript.new()
	for fid: String in food_ids:
		foods.call("eat_food", fid, _item_db)

	var stats := _HudStatsProxy.new()
	stats.name = "HudStatsProxy"
	stats.current_hp = hp_cur
	stats.max_hp = hp_max
	stats.current_stamina = sta_cur
	stats.max_stamina = sta_max
	stage.add_child(stats)

	var hud: CanvasLayer = GameHudScript.new()
	hud.name = "GameHud"
	stage.add_child(hud)
	hud.call("bind_systems", stats, null, null, inv, foods, null, null)
	hud.call("set_environment_state", biome_id, sheltered, near_fire)
	hud.call("set_world_gen", _world_gen)
	hud.call("step_ui", 0.016)
	_active_hud = hud
	return hud


func _find_poi_by_kind(biome_id: int, kind: String) -> Dictionary:
	var pois: Array[Dictionary] = _world_gen.get_poi_anchors(biome_id)
	for d: Dictionary in pois:
		if String(d.get("kind", "")) == kind:
			return d
	return pois[0] if not pois.is_empty() else {}


func _apply_mat_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for c in node.get_children():
		_apply_mat_recursive(c, mat)


# ===========================================================================
# Shot 5: Region 1 — Mystic Overgrown Spore Jungle
# Turquoise-emerald jungle, caustic lake, glowing mushrooms, crimson flora,
# Rotcap Brute + Abyssal Moth + polished Spore Serpent, anti-tiled cliffs,
# hero in sculpted Matriarch fungal armor + painted GameHud w/ real 3D icons.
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
	print("[qa-vis-b] Shot 5 picked shore_deg=%.0f r_off=%.1f score=%.3f" % [rad_to_deg(best_ang), best_r_off, best_score])

	var shore_pt := lake_xz + Vector2(cos(best_ang), sin(best_ang)) * (lake_r + best_r_off)
	var tang := Vector2(-sin(best_ang), cos(best_ang))
	var inward := Vector2(-cos(best_ang), -sin(best_ang))

	var cam_xz := shore_pt - tang * 16.0 + inward * 1.5
	var cam_y: float = maxf(_sample_h(cam_xz.x, cam_xz.y), water_y) + 4.8
	var cam_pos := Vector3(cam_xz.x, cam_y, cam_xz.y)

	# Frame Rotcap Brute clearly over sunlit shallows; hero well right/up of bottom-left VitalsPanel!
	var brute_xz := shore_pt + tang * 4.5 + inward * 13.5
	var brute_y: float = maxf(_sample_h(brute_xz.x, brute_xz.y), water_y - 0.12)
	var hero_xz := shore_pt - tang * 4.8 + inward * 6.8
	var hero_pos := Vector3(hero_xz.x, maxf(_sample_h(hero_xz.x, hero_xz.y), water_y + 0.22), hero_xz.y)
	var moth_xz := shore_pt - tang * 2.5 + inward * 20.5
	var serpent_xz := shore_pt + tang * 12.0 + inward * 22.0
	var look_tgt := Vector3(
		(brute_xz.x + moth_xz.x) * 0.5 + tang.x * 1.2,
		water_y + 5.2,
		(brute_xz.y + moth_xz.y) * 0.5 + tang.y * 1.2
	)

	var v1_xz := hero_xz + tang * 4.0 + inward * 3.0
	var v2_xz := brute_xz - tang * 5.0 + inward * 3.5
	_spawn_showcase_vein(stage, "f5_silver_1", "aether_silver", 1, v1_xz.x, v1_xz.y, 501, 3.2)
	_spawn_showcase_vein(stage, "f5_crys_1", "luminous_crystal", 1, v2_xz.x, v2_xz.y, 502, 3.2)

	var hero_yaw: float = atan2(hero_pos.x - brute_xz.x, hero_pos.z - brute_xz.y)
	_spawn_hero(
		stage, hero_pos, hero_yaw, 2, false,
		"aether_waraxe", "aether_kite_shield", 2,
		["fungal_hood", "fungal_mantle", "fungal_leggings"]
	)

	var brute: GiantMonsterBase = MobsMycelialScript.create_rotcap_brute(Vector3(brute_xz.x, brute_y, brute_xz.y))
	stage.add_child(brute)
	brute.set_physics_process(false)
	brute.rotation.y = atan2(brute_xz.x - hero_pos.x, brute_xz.y - hero_pos.z)

	var moth: GiantMonsterBase = MobsMycelialScript.create_abyssal_moth(Vector3(moth_xz.x, water_y, moth_xz.y))
	moth.position = Vector3(moth_xz.x, water_y + 9.6, moth_xz.y)
	stage.add_child(moth)
	moth.set_physics_process(false)
	moth.rotation.y = atan2(moth_xz.x - cam_pos.x, moth_xz.y - cam_pos.z) + 0.45

	# Polished Splitjaw Spore Serpent gliding across the open turquoise lake canopy.
	var serpent: GiantMonsterBase = MobsMycelialScript.create_splitjaw_serpent(Vector3(serpent_xz.x, water_y, serpent_xz.y))
	serpent.position = Vector3(serpent_xz.x, water_y + 13.0, serpent_xz.y)
	serpent.scale = Vector3.ONE * 0.85
	stage.add_child(serpent)
	serpent.set_physics_process(false)
	serpent.rotation.y = atan2(serpent_xz.x - cam_pos.x, serpent_xz.y - cam_pos.z) + 1.15

	var shroom_scene: PackedScene = load("res://assets/models/arena/foliage/glow_shroom.glb") as PackedScene
	var flower_scene: PackedScene = load("res://assets/models/arena/foliage/flower_carpet.glb") as PackedScene
	var foliage_gen: Node3D = stage_objs["foliage"] as Node3D
	if shroom_scene != null and foliage_gen != null:
		var jade_mat: Material = foliage_gen.call("_get_foliage_material", "M_shroom_jade") as Material
		var rose_mat: Material = foliage_gen.call("_get_foliage_material", "M_shroom_rose") as Material
		var shroom_spots: Array[Dictionary] = [
			{"xz": hero_xz + tang * 1.8 - inward * 5.0, "sc": 2.1, "rose": true},
			{"xz": brute_xz + tang * 9.0 - inward * 1.8, "sc": 2.8, "rose": true},
			{"xz": brute_xz - tang * 7.0 - inward * 5.5, "sc": 2.5, "rose": false},
			{"xz": brute_xz + tang * 15.0 - inward * 1.0, "sc": 2.7, "rose": false},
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
				hero_xz + tang * 7.0 + inward * 0.5,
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

	_add_pool_light(stage, Vector3(brute_xz.x, brute_y + 7.5, brute_xz.y), Color(0.28, 0.96, 0.78), 4.6, 46.0, 1.0, 1.8)
	_add_pool_light(stage, Vector3(moth_xz.x, water_y + 11.0, moth_xz.y), Color(0.92, 0.46, 0.96), 4.0, 42.0, 1.0, 1.6)
	_add_pool_light(stage, Vector3(serpent_xz.x, water_y + 12.5, serpent_xz.y), Color(0.32, 0.96, 0.80), 3.8, 48.0, 1.0, 1.6)
	_add_pool_light(stage, Vector3(lake_pos.x, water_y + 9.0, lake_pos.z), Color(0.26, 0.92, 0.84), 4.0, 62.0, 0.95, 1.6)

	_make_camera(stage, cam_pos, look_tgt, 64.0)

	_build_hud_overlay(
		stage,
		Contracts.BiomeId.MYCELIAL,
		["aether_waraxe", "aether_longsword", "aether_spear", "aether_knife", "aether_kite_shield", "aether_pickaxe", "jade_stew", "wild_berries"],
		0,
		["jade_stew", "roasted_meat", "wild_berries"],
		154.0, 180.0, 92.0, 115.0
	)


# ===========================================================================
# Shot 6: Region 2 — Frostbound Peaks
# Snowfields, snow-laden T_HighlandPine conifers, anti-tiled glacial cliffs,
# ice spires, frosted limestone sanctuary (T_BrokenColumn) + roaring braziers,
# Ushabti Colossus CLEARLY IN FRONT of entrance arch facing hero, AND FrostWolf!
# ===========================================================================

func _build_shot_06_frost_peaks(stage: Node3D) -> void:
	var sanc: Dictionary = _find_poi_by_kind(Contracts.BiomeId.GILDED, "crypt_sanctuary")
	var sanc_id: String = String(sanc.get("id", ""))
	var anchor: Vector3 = sanc.get("pos", Vector3(730.0, 44.0, 210.0)) as Vector3
	var sanc_radius: float = maxf(float(sanc.get("radius", 20.0)), 12.0)
	anchor.y = _sample_h(anchor.x, anchor.z)

	var plat_r: float = clampf(sanc_radius * 0.72, 13.5, 17.5)
	var col_r: float = plat_r - 2.6
	var arch_dist: float = col_r + 1.2

	_add_world_stage(stage, anchor, 1, 2, Vector3(0.0, 0.0, 1.0))

	var poi_g: Node3D = PoiGildedScript.new()
	stage.add_child(poi_g)
	poi_g.call("build", _world_gen, _light_budget, _env_ctrl)

	var boss_pos: Vector3 = _world_gen.get_boss_altar_pos(Contracts.BiomeId.GILDED)
	var dir_boss := Vector2(boss_pos.x - anchor.x, boss_pos.z - anchor.z)
	var fwd_xz := Vector3(dir_boss.x, 0.0, dir_boss.y).normalized() if dir_boss.length_squared() > 1.0 else Vector3(0.0, 0.0, 1.0)
	# Looking from +fwd_xz back toward the sanctuary (-fwd_xz), screen-right is (-fwd_xz) x UP:
	var cam_right := Vector3(fwd_xz.z, 0.0, -fwd_xz.x)

	var poi_roots: Dictionary = poi_g.call("get_poi_roots") as Dictionary
	var sanc_root: Node = poi_roots.get(sanc_id, null) as Node
	if sanc_root != null:
		var arch_node: Node3D = sanc_root.find_child("SanctuaryEntranceArch", true, false) as Node3D
		if arch_node != null:
			print("[qa-vis-b] Shot 6 arch_local=%s anchor=%s arch_dist=%.2f" % [str(arch_node.position), str(anchor), arch_dist])

	# Place 11 m Ushabti Colossus clearly IN FRONT of arch piers (arch at col_r + 1.2) on flat terrace.
	var colossus_pos := anchor + fwd_xz * (arch_dist + 7.2) - cam_right * 1.0
	colossus_pos.y = _sample_h(colossus_pos.x, colossus_pos.z)
	var ushabti: GiantMonsterBase = MobsGildedScript.create_ushabti_colossus(colossus_pos)
	stage.add_child(ushabti)
	ushabti.set_physics_process(false)

	# Scan angles around +fwd_xz so hero, FrostWolf, and camera sit cleanly on the flat snowy basin
	# (never pushed up the steep cliff wall directly along +fwd_xz!).
	var best_cam_dir: Vector3 = fwd_xz
	var best_cam_dist: float = 20.0
	var best_cam_score: float = 9999.0
	for deg_off in [-68.0, -56.0, -45.0, -34.0, -24.0, 24.0, 34.0, 45.0, 56.0, 68.0]:
		var cand_dir: Vector3 = fwd_xz.rotated(Vector3.UP, deg_to_rad(deg_off)).normalized()
		for dist_v in [16.0, 19.0, 22.0, 25.0]:
			var cp: Vector3 = colossus_pos + cand_dir * float(dist_v)
			var ch: float = _sample_h(cp.x, cp.z)
			var slp: float = _sample_slope(cp.x, cp.z)
			var score: float = absf(ch - anchor.y) * 2.5 + slp * 8.0 + absf(deg_off) * 0.04
			if score < best_cam_score:
				best_cam_score = score
				best_cam_dir = cand_dir
				best_cam_dist = float(dist_v)

	var view_right: Vector3 = (-best_cam_dir).cross(Vector3.UP).normalized()
	var cam_pos := colossus_pos + best_cam_dir * best_cam_dist + view_right * 1.2
	cam_pos.y = maxf(_sample_h(cam_pos.x, cam_pos.z), anchor.y) + 4.2

	# Keep hero on flat snowy apron clearly in front of Ushabti (well ABOVE bottom-center hotbar!).
	var hero_pos := colossus_pos + best_cam_dir * 4.5 + view_right * 2.8
	var best_hero_score: float = 9999.0
	for h_off_r in [2.6, 3.6, 1.8, 4.4]:
		for h_off_f in [3.8, 5.2, 6.4]:
			var hp: Vector3 = colossus_pos + best_cam_dir * float(h_off_f) + view_right * float(h_off_r)
			var hh: float = _sample_h(hp.x, hp.z)
			var hscore: float = absf(hh - anchor.y) * 4.0 + absf(float(h_off_f) - 5.0) * 0.35 + absf(float(h_off_r) - 2.8) * 0.3
			if hscore < best_hero_score:
				best_hero_score = hscore
				hero_pos = Vector3(hp.x, hh, hp.z)

	# GiantMonsterBase faces -Z; +0.85 rad swings left-arm shield back-left to reveal Nemes face, chest & khopesh!
	ushabti.rotation.y = atan2(colossus_pos.x - cam_pos.x, colossus_pos.z - cam_pos.z) + 0.85

	var hero_yaw: float = atan2(hero_pos.x - colossus_pos.x, hero_pos.z - colossus_pos.z)
	_spawn_hero(
		stage, hero_pos, hero_yaw, 3, false,
		"sunsteel_waraxe", "sunsteel_aegis", 3,
		["aether_helm", "aether_cuirass", "aether_greaves"]
	)

	# Sculpted Baku FrostWolf prowling on flat snow clearly left of Ushabti facing hero.
	var wolf_pos := colossus_pos + best_cam_dir * 6.8 - view_right * 4.6
	wolf_pos.y = _sample_h(wolf_pos.x, wolf_pos.z)
	var wolf: GiantMonsterBase = MobsGildedScript.create_frost_wolf(wolf_pos)
	stage.add_child(wolf)
	wolf.set_physics_process(false)
	wolf.rotation.y = atan2(wolf_pos.x - hero_pos.x, wolf_pos.z - hero_pos.z) - 0.16

	# Glacial ice-crystal spires framing the snowy approach.
	var v1 := colossus_pos + best_cam_dir * 4.5 - view_right * 11.2
	var v2 := colossus_pos + best_cam_dir * 1.5 + view_right * 10.5
	var v3 := anchor - fwd_xz * 8.0 + cam_right * 16.5
	_spawn_showcase_vein(stage, "f6_ice_1", "sunsteel", 2, v1.x, v1.z, 601, 2.4, true)
	_spawn_showcase_vein(stage, "f6_ice_2", "sunsteel", 2, v2.x, v2.z, 602, 2.6, true)
	_spawn_showcase_vein(stage, "f6_ice_3", "sunsteel", 2, v3.x, v3.z, 603, 2.6, true)

	print("[qa-vis-b] Shot 6 ushabti=%s arch_dist=%.2f wolf=%s hero=%s cam=%s score=%.2f" % [
		str(colossus_pos), arch_dist, str(wolf_pos), str(hero_pos), str(cam_pos), best_cam_score
	])

	_add_pool_light(stage, cam_pos + Vector3(0.0, 6.0, 0.0), Color(0.56, 0.82, 1.0), 2.8, 52.0, 1.0, 1.5)
	_add_pool_light(stage, anchor + Vector3(0.0, 12.0, 0.0) - fwd_xz * 8.0, Color(0.62, 0.86, 1.0), 3.4, 62.0, 0.95, 1.6)
	_add_pool_light(stage, colossus_pos + Vector3(0.0, 6.0, 0.0) + best_cam_dir * 4.5, Color(0.76, 0.90, 1.0), 2.8, 28.0, 1.0, 1.2)

	_env_ctrl.call("add_fog_volume", stage, anchor + Vector3(0.0, 5.0, 0.0), Vector3(96.0, 18.0, 90.0), 0.0016, Color(0.72, 0.88, 1.0), Color(0.015, 0.032, 0.056))

	var look_tgt := (colossus_pos + anchor * 0.45) / 1.45 + Vector3(0.0, 4.0, 0.0)
	_make_camera(stage, cam_pos, look_tgt, 66.0)

	_build_hud_overlay(
		stage,
		Contracts.BiomeId.GILDED,
		["sunsteel_waraxe", "sunsteel_blade", "sunsteel_spear", "sunsteel_knife", "sunsteel_aegis", "sunsteel_pickaxe", "cooked_stag", "jade_stew"],
		0,
		["cooked_stag", "jade_stew", "roasted_meat"],
		172.0, 195.0, 110.0, 125.0
	)


# ===========================================================================
# Shot 7: Frostbound Peaks Colossal Boss — 24 m Khafre, Sunless Colossus
# Snow pines, anti-tiled crags, roaring braziers, surface-conforming AoE,
# hero in sculpted Sunsteel 3D armor (sandking) + Sunsteel blade/aegis,
# painted GameHud + BossBarUi!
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

	var hero_pos := Vector3(dais_pos.x + 11.2, _sample_h(dais_pos.x + 11.2, dais_pos.z + 18.0), dais_pos.z + 18.0)
	khafre.rotation.y = atan2(boss_pos.x - hero_pos.x, boss_pos.z - hero_pos.z)
	var hero_yaw: float = atan2(hero_pos.x - boss_pos.x, hero_pos.z - boss_pos.z)
	_spawn_hero(
		stage, hero_pos, hero_yaw, 3, false,
		"sunsteel_blade", "sunsteel_aegis", 3,
		["sunsteel_helm", "sunsteel_cuirass", "sunsteel_greaves"],
		"", "", true
	)

	var tel_pos := Vector3(dais_pos.x + 4.5, dais_pos.y + 0.4, dais_pos.z + 10.5)
	var tel: Node3D = SurfaceTelegraphScript.spawn_circle(stage, tel_pos, 13.5, 2.0, Color(1.0, 0.56, 0.16, 1.0))
	if tel != null:
		tel.call("stop")
		tel.call("set_progress", 0.62)
		_active_telegraph = tel

	var inner_tel: Node3D = SurfaceTelegraphScript.spawn_circle(stage, Vector3(boss_pos.x + 2.0, dais_pos.y + 0.4, boss_pos.z + 4.5), 7.5, 2.0, Color(1.0, 0.34, 0.12, 1.0))
	if inner_tel != null:
		inner_tel.call("stop")
		inner_tel.call("set_progress", 0.46)

	_add_pool_light(stage, boss_pos + Vector3(-14.0, 20.0, -10.0), Color(0.54, 0.80, 1.0), 4.6, 72.0, 0.95, 2.2)
	_add_pool_light(stage, boss_pos + Vector3(10.0, 14.0, 14.0), Color(1.0, 0.72, 0.38), 3.6, 56.0, 1.0, 1.6)
	_add_pool_light(stage, hero_pos + Vector3(2.2, 2.4, 2.0), Color(1.0, 0.84, 0.56), 2.8, 20.0, 1.15, 1.4)

	_env_ctrl.call("add_fog_volume", stage, dais_pos + Vector3(0.0, 7.5, 0.0), Vector3(114.0, 26.0, 114.0), 0.0016, Color(0.70, 0.86, 1.0), Color(0.015, 0.032, 0.056))

	var cam_pos := hero_pos + Vector3(5.4, 3.5, 9.6)
	cam_pos.y = maxf(cam_pos.y, _sample_h(cam_pos.x, cam_pos.z) + 2.4)
	var look_tgt := boss_pos + Vector3(2.2, 8.6, 4.4)
	_make_camera(stage, cam_pos, look_tgt, 70.0)

	_build_hud_overlay(
		stage,
		Contracts.BiomeId.GILDED,
		["sunsteel_blade", "sunsteel_aegis", "sunsteel_waraxe", "sunsteel_spear", "sunsteel_knife", "sunsteel_pickaxe", "cooked_stag", "jade_stew"],
		0,
		["cooked_stag", "jade_stew", "roasted_meat"],
		186.0, 220.0, 108.0, 130.0
	)

	var canvas := CanvasLayer.new()
	canvas.name = "BossUiLayer"
	canvas.layer = 12
	stage.add_child(canvas)
	var boss_bar: Control = BossBarUiScript.new()
	boss_bar.name = "BossBarUi"
	canvas.add_child(boss_bar)
	boss_bar.call("bind_boss", khafre)
	boss_bar.call("update_from_values", "Khafre, Sunless Colossus", 5400.0, 9600.0, 520.0, 920.0, 2, 3, false, false)
	boss_bar.call("step_ui", 0.016)


# ===========================================================================
# Shot 8: Sunlit Forest Dungeon Ruins Co-op + Portal + Unclipped WorldMapUi
# 2 heroes in DISTINCT 3D armor sets (Aether silver-cyan & Sanctum copper-bronze)
# wielding sculpted Baku melee weapons flanking the glowing Waystone Portal!
# ===========================================================================

func _build_shot_08_coop_and_map(stage: Node3D) -> void:
	var center := Vector3(0.0, _sample_h(0.0, 0.0), 0.0)
	_add_world_stage(stage, center, 1, 2, Vector3(1.0, 0.0, 0.0))

	var portal_pos := Vector3(1.2, _sample_h(1.2, 3.6), 3.6)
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

	# Hero 1 (right of portal from camera): Aether silver-cyan 3D armor + Aether Waraxe & Kite Shield
	var p1_pos := Vector3(-0.65, _sample_h(-0.65, 0.85), 0.85)
	_spawn_hero(
		stage, p1_pos, 0.25, 2, false,
		"aether_waraxe", "aether_kite_shield", 2,
		["aether_helm", "aether_cuirass", "aether_greaves"]
	)

	# Hero 2 (Lyra, left of portal from camera): Sanctum copper-bronze 3D armor + Copper Spear & Roundshield
	var p2_pos := Vector3(2.55, _sample_h(2.55, 0.72), 0.72)
	var friend: Node3D = RemotePlayerScript.new()
	friend.name = "RemoteFriend_Lyra"
	friend.position = p2_pos
	stage.add_child(friend)
	friend.call("setup", 5, {
		"name": "Lyra",
		"dye": {
			"cloth": Color(0.68, 0.34, 0.22, 1.0),
			"cream": Color(0.90, 0.82, 0.70, 1.0),
			"leather": Color(0.38, 0.24, 0.16, 1.0),
			"steel": Color(0.84, 0.56, 0.32, 1.0),
		},
		"pos": p2_pos,
		"weapon_id": "copper_spear",
		"shield_id": "copper_roundshield",
		"lantern_tier": 2,
		"glider_tier": 1,
	})
	if friend.rig != null:
		friend.rig.call("set_equipped_armor", "copper_helm", "copper_cuirass", "copper_greaves")
	friend.call("push_snapshot", {
		"pos": p2_pos,
		"vel": Vector3.ZERO,
		"yaw": 0.42,
		"flight_state": "ground",
		"hp": 112.0,
		"max_hp": 140.0,
	})
	friend.call("step_interpolation", 1.0)
	var f_lantern: OmniLight3D = friend.find_child("HipLanternLight", true, false) as OmniLight3D
	if f_lantern != null:
		f_lantern.light_energy = 3.2
		f_lantern.omni_range = 14.0
		f_lantern.light_volumetric_fog_energy = 1.4
		f_lantern.distance_fade_enabled = false

	_spawn_showcase_vein(stage, "f8_c1", "luminous_crystal", 0, 8.7, 9.5, 801, 2.4)
	_add_pool_light(stage, portal_pos + Vector3(0.0, 2.4, -1.6), Color(0.32, 0.92, 1.0), 3.4, 22.0, 1.0, 1.6)

	var cam_pos := Vector3(0.2, p1_pos.y + 2.35, -8.2)
	cam_pos.y = maxf(cam_pos.y, _sample_h(cam_pos.x, cam_pos.z) + 1.9)
	var look_tgt := Vector3(-3.3, portal_pos.y + 1.85, 2.2)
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
			"dye": Color(0.76, 0.38, 0.24, 1.0),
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
	wmap.call("update_markers", p1_pos, 0.36, map_peers, map_pins, [], Vector3(-160.0, 14.0, 220.0), null, map_portals)
	wmap.call("add_ping", Vector3(-760.0, 14.0, -140.0), "Torin", Color(0.24, 0.96, 0.78, 1.0), "Spore Altar!")
	wmap.call("add_ping", Vector3(685.0, 48.0, 195.0), "Vex", Color(1.0, 0.74, 0.28, 1.0), "Khafre Sighted!")
	wmap.call("step_pings", 0.35)
	_active_map = wmap


# ===========================================================================
# Shot 10: Start-With-Nothing Survival Showcase in Forest Dungeon Ruins
# Hide armor (barkwarden) + Flint Axe + Wood Buckler beside:
#   (a) real choppable HarvestableTree (mid-chop wood chips + impact arc)
#   (b) real Copper OreVein protruding from mossy ground
#   (c) physical WorldDrop logs & ore chunks scattered on the moss
#   (d) sculpted ForestStag (forest_stag.glb) & ForestBoar (forest_boar.glb)
#   (e) painted GameHud with pickup toasts + golden recipe unlock banner!
# ===========================================================================

func _build_shot_10_survival_showcase(stage: Node3D) -> void:
	# Scan for a flat sunlit mossy glade in Forest Dungeon Ruins outside Standing Stones.
	var best_pt := Vector2(28.0, -24.0)
	var best_score: float = 9999.0
	for gx in range(-44, 48, 8):
		for gz in range(-44, 48, 8):
			var dist0: float = Vector2(float(gx), float(gz)).length()
			if dist0 < 22.0 or dist0 > 50.0:
				continue
			if _world_gen.sample_biome(float(gx), float(gz)) != Contracts.BiomeId.HOLLOWS:
				continue
			var slp: float = _sample_slope(float(gx), float(gz))
			var s_l: float = _sample_slope(float(gx) - 6.0, float(gz))
			var s_r: float = _sample_slope(float(gx) + 6.0, float(gz))
			var s_f: float = _sample_slope(float(gx), float(gz) + 6.0)
			if slp < 0.16 and s_l < 0.20 and s_r < 0.20 and s_f < 0.20:
				var sc: float = slp + s_l * 0.5 + s_r * 0.5 + s_f * 0.5 + absf(dist0 - 30.0) * 0.008
				if sc < best_score:
					best_score = sc
					best_pt = Vector2(float(gx), float(gz))

	var glade_pos := Vector3(best_pt.x, _sample_h(best_pt.x, best_pt.y), best_pt.y)
	print("[qa-vis-b] Shot 10 picked glade=%s slope=%.3f" % [str(glade_pos), _sample_slope(best_pt.x, best_pt.y)])

	var stage_objs: Dictionary = _add_world_stage(stage, glade_pos, 1, 2, Vector3(1.0, 0.0, 0.0))
	var foliage_gen: Node3D = stage_objs["foliage"] as Node3D

	# Camera frame axes: looking +Z from glade - 8.2 Z; +X is screen-LEFT, -X is screen-RIGHT.
	var fwd := Vector3(0.0, 0.0, 1.0)
	var cam_right := Vector3(-1.0, 0.0, 0.0)

	# (a) Real choppable HarvestableTree (oak_b) positioned cleanly LEFT of hero (never blocking camera!).
	var tree_xz := glade_pos - cam_right * 2.45 + fwd * 1.10
	var tree_pos := Vector3(tree_xz.x, _sample_h(tree_xz.x, tree_xz.z) - 0.08, tree_xz.z)
	var tree: Node3D = HarvestableTreeScript.new()
	tree.position = tree_pos
	tree.call("configure", {
		"node_id": "showcase_oak_10",
		"species": "oak",
		"model_id": "oak_b",
		"biome_id": Contracts.BiomeId.HOLLOWS,
		"required_tier": Contracts.ToolTier.FLINT,
		"hp": 90.0,
		"max_hp": 90.0,
		"drops": [{"item_id": "wood", "count": 4}, {"item_id": "resin", "count": 2}],
		"trunk_radius": 0.56,
		"trunk_height": 7.6,
		"is_forageable": false,
	})
	stage.add_child(tree)
	if foliage_gen != null:
		var parts: Dictionary = foliage_gen.call("_load_tree_parts", "oak_b") as Dictionary
		var wmat: ShaderMaterial = foliage_gen.call("_get_bark_material", "oak") as ShaderMaterial
		var lmat: ShaderMaterial = foliage_gen.call("_get_tree_leaf_material", Contracts.BiomeId.HOLLOWS) as ShaderMaterial
		tree.call("setup_tree_visuals", parts.get("wood", null) as Mesh, parts.get("leaves", null) as Mesh, wmat, lmat, Vector3.ONE * 1.02)
	tree.call("apply_hit", {"amount": 28.0, "tool_tier": Contracts.ToolTier.FLINT, "harvest_kind": Contracts.HarvestKind.WOOD, "knock_dir": Vector3(-0.85, 0.0, 0.5)})
	tree.call("step_animation", 0.04)

	# Hero wearing Hide armor (barkwarden) + Flint Axe + Wood Buckler unobstructed center-left swinging into trunk.
	var hero_xz := glade_pos - cam_right * 0.25 - fwd * 0.55
	var hero_pos := Vector3(hero_xz.x, _sample_h(hero_xz.x, hero_xz.z), hero_xz.z)
	var hero_yaw: float = atan2(hero_pos.x - tree_pos.x, hero_pos.z - tree_pos.z) - 0.35
	_spawn_hero(
		stage, hero_pos, hero_yaw, 0, false,
		"flint_axe", "wood_buckler", 0,
		["hide_hood", "hide_tunic", "hide_leggings"],
		"attack", "light_1", false
	)

	# Mid-chop wood splinter burst & crisp warm slash arc clearly visible between hero & trunk!
	var chop_pt := tree_pos + cam_right * 0.95 + Vector3(0.0, 1.32, -0.45)
	var debris: Node3D = CombatVfxScript.spawn_gather_debris(stage, chop_pt, "wood")
	if debris != null:
		debris.set_meta("manual_time", true)
		debris.call("set_vfx_time", 0.14)
	var slash_arc: Node3D = CombatVfxScript.spawn_slash_arc(stage, hero_pos + Vector3(0.55, 1.28, 0.45), hero_yaw + PI * 0.12, -26.0, 1.48, Color(1.0, 0.86, 0.54, 1.0), false)
	if slash_arc != null:
		slash_arc.set_meta("manual_time", true)
		slash_arc.call("set_vfx_time", 0.14)

	# (b) Real Copper OreVein protruding from mossy clearing cleanly right of hero.
	var vein_xz := glade_pos + cam_right * 3.85 + fwd * 0.65
	_spawn_showcase_vein(stage, "f10_copper_1", "copper", Contracts.BiomeId.HOLLOWS, vein_xz.x, vein_xz.z, 1001, 2.0)

	# (c) Physical WorldDrop logs & copper ore chunks clearly scattered on open moss (not buried in roots!).
	var drop_specs: Array[Dictionary] = [
		{"id": "wood", "count": 2, "xz": Vector2(tree_pos.x - 1.15, tree_pos.z - 2.35)},
		{"id": "wood", "count": 1, "xz": Vector2(tree_pos.x - 2.15, tree_pos.z - 1.85)},
		{"id": "copper_ore", "count": 2, "xz": Vector2(vein_xz.x + 1.25, vein_xz.z - 1.55)},
		{"id": "copper_ore", "count": 1, "xz": Vector2(vein_xz.x - 0.85, vein_xz.z - 1.45)},
		{"id": "flint", "count": 2, "xz": Vector2(hero_pos.x - 0.55, hero_pos.z - 1.65)},
	]
	for di in range(drop_specs.size()):
		var ds: Dictionary = drop_specs[di]
		var dxz: Vector2 = ds["xz"] as Vector2
		var drop: Node3D = WorldDropScript.new()
		drop.name = "ShowcaseDrop_%d_%s" % [di, String(ds["id"])]
		drop.set("auto_free_on_pickup", false)
		drop.set("magnet_delay_s", 99.0)
		stage.add_child(drop)
		drop.call("setup", String(ds["id"]), int(ds["count"]), 1, Vector3(dxz.x, _sample_h(dxz.x, dxz.y) + 0.04, dxz.y))

	# (d) Sculpted ForestStag & ForestBoar clearly framed on open sunny clearing!
	var stag_xz := glade_pos + cam_right * 2.55 + fwd * 5.2
	var stag_pos := Vector3(stag_xz.x, _sample_h(stag_xz.x, stag_xz.z), stag_xz.z)
	var stag: GiantMonsterBase = MobsHollowsScript.create_forest_stag(stag_pos)
	stage.add_child(stag)
	stag.set_physics_process(false)
	stag.rotation.y = atan2(stag_pos.x - hero_pos.x, stag_pos.z - hero_pos.z) + 0.75

	var boar_xz := glade_pos - cam_right * 4.95 + fwd * 4.0
	var boar_pos := Vector3(boar_xz.x, _sample_h(boar_xz.x, boar_xz.z), boar_xz.z)
	var boar: GiantMonsterBase = MobsHollowsScript.create_cave_boar(boar_pos)
	stage.add_child(boar)
	boar.set_physics_process(false)
	boar.rotation.y = atan2(boar_pos.x - hero_pos.x, boar_pos.z - hero_pos.z) - 0.55

	# Subtle warm dappled sunlight key enhancing the glade without overriding SubterraneanEnv's sun.
	_add_pool_light(stage, hero_pos + Vector3(1.5, 4.2, -2.5), Color(1.0, 0.92, 0.72), 2.0, 22.0, 1.0, 1.0)
	_add_pool_light(stage, stag_pos + Vector3(0.0, 3.6, -2.0), Color(0.92, 0.98, 0.86), 1.8, 18.0, 1.0, 0.8)

	var cam_pos := glade_pos - fwd * 8.6 + Vector3(0.2, 2.55, 0.0)
	cam_pos.y = maxf(cam_pos.y, _sample_h(cam_pos.x, cam_pos.z) + 2.0)
	var look_tgt := glade_pos + fwd * 2.0 + Vector3(0.0, 1.45, 0.0)
	_make_camera(stage, cam_pos, look_tgt, 58.0)

	# (e) Painted GameHud with pickup toasts + golden recipe unlock banner!
	var hud: CanvasLayer = _build_hud_overlay(
		stage,
		Contracts.BiomeId.HOLLOWS,
		["flint_axe", "flint_knife", "flint_spear", "flint_pickaxe", "wood_buckler", "build_hammer", "wild_berries", "roasted_meat"],
		0,
		["wild_berries", "roasted_meat", "cooked_stag"],
		114.0, 120.0, 78.0, 100.0,
		false, false
	)
	hud.call("show_item_pickup", "wood", 3)
	hud.call("show_item_pickup", "copper_ore", 2)
	hud.call("show_item_pickup", "boar_hide", 1)
	hud.call("show_recipe_unlocked", "Copper Roundshield")
	hud.call("step_ui", 0.016)
