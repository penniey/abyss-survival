class_name BossMyceliaSovereign
extends GiantMonsterBase

## Boss 2 — Mycelia Sovereign (20 m tall, Biome 1: MYCELIAL — The Mycelial Depths).
## Summoned at the Spore Altar with 3x spore_crown.
##
## Visual style: exact Abyss Venture Slime Style (SlimeMat.apply_to_glb() with
## mycelia_albedo.png + mycelia_emissive.png on anime_cel.gdshader, plus
## e_fungus.gdshader spore-vent bursts). Zero StandardMaterial3D, zero black outlines.
##
## Attacks:
##   1. Fungal Tendril Slam  (radius 18 m, parryable shockwave)
##   2. Spore-Vent Pillars   (3-5 delayed surface-telegraphed vertical bursts)
##   3. Toxic Caustic Pool   (persistent emerald-oil pool via SurfaceTelegraph.spawn_toxic_pool)
##   4. Sporeling Wave Summon (emits summon_requested("sporeling", count) at 65% and 30% HP)

signal summon_requested(monster_id: String, count: int)
signal toxic_pool_spawned(pos: Vector3, radius: float, duration_s: float, dps: float)
signal spore_vent_detonated(pos: Vector3, radius: float, damage: float)

const _SURFACE_TELEGRAPH_SCRIPT: Script = preload("res://scripts/vfx/surface_telegraph.gd")

const BOSS_ID: String = "mycelia_sovereign"
const DISPLAY_NAME: String = "Mycelia Sovereign"
const ALTAR_ID: String = "spore_altar"
const SUMMON_ITEM_ID: String = "spore_crown"
const SUMMON_ITEM_COUNT: int = 3
const SUMMON_MONSTER_ID: String = "sporeling"
const PROGRESSION_KEY_DROP: String = "sovereign_resin_core"
const TROPHY_DROP: String = "trophy_mycelia_sovereign"

const MODEL_PATH: String = "res://assets/models/v3/mycelia/mycelia_v3.glb"
const ALBEDO_TEX_PATH: String = "res://assets/models/v3/mycelia/mycelia_albedo.png"
const EMISSIVE_TEX_PATH: String = "res://assets/models/v3/mycelia/mycelia_emissive.png"

const TARGET_HEIGHT_M: float = 20.0
const RAW_MESH_TOP_Y: float = 3.494173
const RAW_MESH_MIN_Y: float = 0.012
const MODEL_SCALE: float = TARGET_HEIGHT_M / RAW_MESH_TOP_Y
const CORE_LOCAL_Y: float = 2.11 * MODEL_SCALE
const CONTACT_SHADOW_RADIUS_M: float = 8.5
const CONTACT_SHADOW_STRENGTH: float = 0.52

# Exact Abyss Venture Mycelia palette (jade emerald Phase 1 -> rose-crimson rage Phase 2).
const COLOR_JADE: Color = Color(0.329, 0.941, 0.706, 1.0)         # #54f0b4
const COLOR_JADE_RIM: Color = Color(0.490, 1.000, 0.816, 1.0)     # #7dffd0
const COLOR_ROSE: Color = Color(1.000, 0.310, 0.682, 1.0)         # #ff4fae
const COLOR_ROSE_CRIMSON: Color = Color(1.000, 0.184, 0.431, 1.0) # #ff2f6e
const COLOR_LIGHT_P1: Color = Color(0.28, 0.94, 0.68, 1.0)
const COLOR_LIGHT_P2: Color = Color(1.00, 0.24, 0.48, 1.0)
const COLOR_POOL_TELEGRAPH: Color = Color(0.26, 0.92, 0.42, 1.0)

const PHASE2_HP_RATIO: float = 0.50
const SUMMON_THRESHOLD_1: float = 0.65
const SUMMON_COUNT_1: int = 3
const SUMMON_THRESHOLD_2: float = 0.30
const SUMMON_COUNT_2: int = 4

const BASE_MAX_HP: float = 5200.0
const BASE_MAX_POISE: float = 680.0
const BOSS_AGGRO_RADIUS: float = 105.0
const BOSS_LEASH_RADIUS: float = 145.0

const TENDRIL_SLAM_RADIUS_M: float = 18.0
const TENDRIL_SLAM_WINDUP_P1_S: float = 1.25
const TENDRIL_SLAM_WINDUP_P2_S: float = 0.98
const TENDRIL_SLAM_DAMAGE_P1: float = 58.0
const TENDRIL_SLAM_DAMAGE_P2: float = 70.0
const TENDRIL_SLAM_POISE: float = 48.0

const VENT_MIN_COUNT_P1: int = 3
const VENT_MAX_COUNT_P1: int = 4
const VENT_MIN_COUNT_P2: int = 4
const VENT_MAX_COUNT_P2: int = 5
const VENT_RADIUS_M: float = 5.5
const VENT_BASE_DELAY_S: float = 1.15
const VENT_STAGGER_DELAY_S: float = 0.22
const VENT_DAMAGE_P1: float = 42.0
const VENT_DAMAGE_P2: float = 54.0
const VENT_POISE: float = 28.0
const VENT_COOLDOWN_P1_S: float = 9.5
const VENT_COOLDOWN_P2_S: float = 7.2
const VENT_VISUAL_LIFETIME_S: float = 1.35

const POOL_RADIUS_M: float = 8.5
const POOL_DURATION_P1_S: float = 9.0
const POOL_DURATION_P2_S: float = 11.5
const POOL_DPS_P1: float = 16.0
const POOL_DPS_P2: float = 22.0
const POOL_TICK_INTERVAL_S: float = 0.5
const POOL_SAFE_HEIGHT_M: float = 4.5
const POOL_COOLDOWN_P1_S: float = 11.0
const POOL_COOLDOWN_P2_S: float = 8.5
const POOL_WINDUP_S: float = 0.85

const MAX_ACTIVE_POOLS: int = 5
const LIGHT_RANGE_M: float = 36.0
const LIGHT_ENERGY_P1: float = 1.65
const LIGHT_ENERGY_P2: float = 2.25
const LIGHT_PRIORITY: int = 9

var _model_root: Node3D = null
var _anim_player: AnimationPlayer = null
var _core_light: OmniLight3D = null
var _light_mgr: Node = null
var _surface_mats: Dictionary = {} # surface_name: String -> ShaderMaterial
var _fungus_mat_p1: ShaderMaterial = null
var _fungus_mat_p2: ShaderMaterial = null

var _summon_65_done: bool = false
var _summon_30_done: bool = false
var _vent_cooldown: float = 4.0
var _pool_cooldown: float = 6.5
var _attack_cycle: int = 0
var _pulse_time: float = 0.0
var _current_anim: String = ""

var _pending_vents: Array[Dictionary] = []
var _active_pools: Array[Dictionary] = []
var _active_vent_visuals: Array[Dictionary] = []
var _visuals_built: bool = false


static func create(pos: Vector3, light_mgr: Node = null) -> GiantMonsterBase:
	var boss: GiantMonsterBase = new()
	boss.position = pos
	boss.set_home_pos(pos)
	if light_mgr != null:
		boss.call("register_light_budget", light_mgr)
	return boss


func _init() -> void:
	super._init()
	monster_id = BOSS_ID
	display_name = DISPLAY_NAME
	biome_id = Contracts.BiomeId.MYCELIAL
	approx_height_m = TARGET_HEIGHT_M
	is_boss = true
	is_passive_until_hit = false
	is_flying = false

	max_hp = BASE_MAX_HP
	current_hp = BASE_MAX_HP
	max_poise = BASE_MAX_POISE
	current_poise = 0.0
	set_base_stats(BASE_MAX_HP, BASE_MAX_POISE)

	move_speed = 4.6
	turn_speed = 3.4
	aggro_radius = BOSS_AGGRO_RADIUS
	leash_radius = BOSS_LEASH_RADIUS

	attack_damage = TENDRIL_SLAM_DAMAGE_P1
	attack_poise_damage = TENDRIL_SLAM_POISE
	attack_range_m = 22.0
	attack_radius_m = TENDRIL_SLAM_RADIUS_M
	attack_windup_s = TENDRIL_SLAM_WINDUP_P1_S
	attack_active_s = 0.28
	attack_recovery_s = 1.25
	attack_cooldown_s = 1.25
	attack_parryable = true
	kneel_duration_s = 4.0

	body_radius_m = 4.2
	weakpoint_height_ratio = CORE_LOCAL_Y / TARGET_HEIGHT_M
	weakpoint_kneel_height_m = 2.0
	weakpoint_radius_m = 2.8

	loot_table = _build_guaranteed_loot_table()

	set_meta("altar_id", ALTAR_ID)
	set_meta("summon_item", SUMMON_ITEM_ID)
	set_meta("summon_count", SUMMON_ITEM_COUNT)
	set_meta("progression_key", PROGRESSION_KEY_DROP)
	set_meta("trophy_id", TROPHY_DROP)


func _ready() -> void:
	_build_visual_rig()
	setup_collision(body_radius_m, approx_height_m, true)
	ensure_contact_shadow(CONTACT_SHADOW_RADIUS_M, CONTACT_SHADOW_STRENGTH)
	super._ready()
	_apply_phase_visuals()
	_apply_phase_signal_for_state(state)
	_play_anim("idle", true)


func _exit_tree() -> void:
	_unregister_core_light()
	_clear_vent_visuals()


func _build_guaranteed_loot_table() -> Array[Dictionary]:
	return [
		{"item_id": PROGRESSION_KEY_DROP, "min": 1, "max": 1, "chance": 1.0},
		{"item_id": TROPHY_DROP, "min": 1, "max": 1, "chance": 1.0},
		{"item_id": "aether_silver_ore", "min": 8, "max": 14, "chance": 1.0},
		{"item_id": "luminous_spore", "min": 10, "max": 18, "chance": 1.0},
		{"item_id": "jade_cap", "min": 6, "max": 12, "chance": 1.0},
		{"item_id": "rose_cap", "min": 3, "max": 6, "chance": 0.75},
	]


# ---------------------------------------------------------------------------
# Visual Rig (Slime Style via SlimeMat.apply_to_glb + e_fungus.gdshader vents)
# ---------------------------------------------------------------------------

func _build_visual_rig() -> void:
	if _visuals_built:
		return
	_visuals_built = true

	var vroot := Node3D.new()
	vroot.name = "VisualRoot"
	add_child(vroot)
	set_visual_root(vroot)

	if ResourceLoader.exists(MODEL_PATH):
		var packed: PackedScene = load(MODEL_PATH) as PackedScene
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst is Node3D:
				_model_root = inst as Node3D
				_model_root.name = "MyceliaModel"
				_model_root.scale = Vector3(MODEL_SCALE, MODEL_SCALE, MODEL_SCALE)
				_model_root.position = Vector3(0.0, -RAW_MESH_MIN_Y * MODEL_SCALE, 0.0)
				_model_root.rotation.y = PI
				vroot.add_child(_model_root)
				_apply_slime_style(_model_root)
				_cache_surface_materials(_model_root)
				_setup_animations(_model_root)

	var wp_marker := Node3D.new()
	wp_marker.name = "WeakpointCore"
	wp_marker.position = Vector3(0.0, CORE_LOCAL_Y, 0.0)
	add_child(wp_marker)
	set_weakpoint_node(wp_marker)

	_core_light = OmniLight3D.new()
	_core_light.name = "MyceliaCoreLight"
	_core_light.position = Vector3(0.0, CORE_LOCAL_Y, -2.2)
	_core_light.light_color = COLOR_LIGHT_P1
	_core_light.light_energy = LIGHT_ENERGY_P1
	_core_light.omni_range = LIGHT_RANGE_M
	_core_light.omni_attenuation = 1.35
	_core_light.shadow_enabled = false
	_core_light.distance_fade_enabled = true
	_core_light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	_core_light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	vroot.add_child(_core_light)

	if _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("register_light"):
		_light_mgr.call("register_light", _core_light, LIGHT_PRIORITY, false)


func _apply_slime_style(model_node: Node) -> void:
	var albedo_tex: Texture2D = load(ALBEDO_TEX_PATH) as Texture2D if ResourceLoader.exists(ALBEDO_TEX_PATH) else null
	var emissive_tex: Texture2D = load(EMISSIVE_TEX_PATH) as Texture2D if ResourceLoader.exists(EMISSIVE_TEX_PATH) else null

	var opts: Dictionary = {
		"preset": "boss",
		"albedo_tex": albedo_tex,
		"emissive_tex": emissive_tex,
		"use_emissive_map": emissive_tex != null,
		"base_color": Color.WHITE,
		"albedo_saturation": 1.0,
		"self_glow": 0.28,
		"rim_color": COLOR_JADE_RIM,
		"rim_intensity": 0.32,
		"emissive_tint": COLOR_JADE,
		"emissive_strength": 1.25,
		"emissive_cover": 0.14,
		"surfaces": {
			"Mat_Mycelia_Body": {
				"preset": "boss",
				"self_glow": 0.24,
				"rim_color": COLOR_JADE_RIM,
				"rim_intensity": 0.30,
				"emissive_tint": COLOR_JADE,
				"emissive_strength": 1.25,
				"emissive_cover": 0.12,
			},
			"Mat_Mycelia_Core": {
				"preset": "boss",
				"matte_shine": 0.72,
				"self_glow": 0.68,
				"rim_color": COLOR_JADE_RIM,
				"rim_intensity": 0.45,
				"emissive_tint": COLOR_JADE,
				"emissive_strength": 1.85,
				"emissive_cover": 0.62,
			},
			"Mat_Mycelia_Veil": {
				"preset": "fungus",
				"self_glow": 0.36,
				"rim_color": COLOR_JADE_RIM,
				"rim_intensity": 0.36,
				"emissive_tint": COLOR_JADE,
				"emissive_strength": 1.45,
				"emissive_cover": 0.25,
			},
		},
	}
	SlimeMat.apply_to_glb(model_node, opts)


func _cache_surface_materials(root_node: Node) -> void:
	_surface_mats.clear()
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var arr_mesh: ArrayMesh = mi.mesh as ArrayMesh
				for si: int in range(mi.mesh.get_surface_count()):
					var mat: Material = mi.get_surface_override_material(si)
					if mat is ShaderMaterial:
						var sname: String = arr_mesh.surface_get_name(si) if arr_mesh != null else "surf_%d" % si
						_surface_mats[sname] = mat as ShaderMaterial
		for child: Node in cur.get_children():
			stack.append(child)


func _setup_animations(root_node: Node) -> void:
	var found: Node = root_node.find_child("AnimationPlayer", true, false)
	if not (found is AnimationPlayer):
		return
	_anim_player = found as AnimationPlayer
	for loop_name: String in ["idle", "run"]:
		if _anim_player.has_animation(loop_name):
			var anim: Animation = _anim_player.get_animation(loop_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR


func _play_anim(anim_name: String, force_restart: bool = false) -> void:
	if _anim_player == null or not is_instance_valid(_anim_player):
		return
	if not _anim_player.has_animation(anim_name):
		return
	if not force_restart and _current_anim == anim_name and _anim_player.is_playing():
		return
	_current_anim = anim_name
	_anim_player.play(anim_name)


func register_light_budget(light_mgr: Node) -> void:
	if _light_mgr == light_mgr:
		return
	_unregister_core_light()
	_light_mgr = light_mgr
	if _core_light != null and is_instance_valid(_core_light) and _light_mgr != null and is_instance_valid(_light_mgr):
		if _light_mgr.has_method("register_light"):
			_light_mgr.call("register_light", _core_light, LIGHT_PRIORITY, false)


func _unregister_core_light() -> void:
	if _light_mgr != null and is_instance_valid(_light_mgr) and _core_light != null and is_instance_valid(_core_light):
		if _light_mgr.has_method("unregister_light"):
			_light_mgr.call("unregister_light", _core_light)
	_light_mgr = null


func get_core_light() -> OmniLight3D:
	return _core_light


func get_phase_color(target_phase: int = -1) -> Color:
	var p: int = phase if target_phase < 0 else target_phase
	return COLOR_ROSE_CRIMSON if p >= 2 else COLOR_JADE


func _apply_phase_visuals() -> void:
	var is_p2: bool = phase >= 2
	var em_tint: Color = COLOR_ROSE if is_p2 else COLOR_JADE
	var rim_col: Color = COLOR_ROSE_CRIMSON if is_p2 else COLOR_JADE_RIM
	var body_em: float = 1.75 if is_p2 else 1.25
	var core_em: float = 2.45 if is_p2 else 1.85
	var veil_em: float = 1.95 if is_p2 else 1.45

	for sname_var: Variant in _surface_mats.keys():
		var sname: String = str(sname_var)
		var mat: ShaderMaterial = _surface_mats[sname] as ShaderMaterial
		if mat == null:
			continue
		mat.set_shader_parameter("emissive_tint", em_tint)
		mat.set_shader_parameter("rim_color", rim_col)
		if sname == "Mat_Mycelia_Core":
			mat.set_shader_parameter("emissive_strength", core_em)
			mat.set_shader_parameter("emissive_cover", 0.80 if is_p2 else 0.62)
			mat.set_shader_parameter("rim_intensity", 0.62 if is_p2 else 0.45)
		elif sname == "Mat_Mycelia_Veil":
			mat.set_shader_parameter("emissive_strength", veil_em)
			mat.set_shader_parameter("emissive_cover", 0.44 if is_p2 else 0.25)
			mat.set_shader_parameter("rim_intensity", 0.56 if is_p2 else 0.36)
		else:
			mat.set_shader_parameter("emissive_strength", body_em)
			mat.set_shader_parameter("emissive_cover", 0.28 if is_p2 else 0.12)
			mat.set_shader_parameter("rim_intensity", 0.52 if is_p2 else 0.30)

	if _core_light != null and is_instance_valid(_core_light):
		_core_light.light_color = COLOR_LIGHT_P2 if is_p2 else COLOR_LIGHT_P1
		_core_light.light_energy = 0.0 if is_dead else (LIGHT_ENERGY_P2 if is_p2 else LIGHT_ENERGY_P1)


func _apply_phase_signal_for_state(cur_state: String) -> void:
	if visual_root == null:
		return
	var is_p2: bool = phase >= 2
	var sig_col: Color = COLOR_ROSE_CRIMSON if is_p2 else COLOR_JADE
	match cur_state:
		"dead":
			SlimeMat.set_signal(visual_root, 0.0, sig_col)
		"windup":
			SlimeMat.set_signal(visual_root, 0.92 if is_p2 else 0.78, sig_col)
		"kneel", "parry_stun":
			SlimeMat.set_signal(visual_root, 0.25 if is_p2 else 0.0, sig_col)
		_:
			SlimeMat.set_signal(visual_root, 0.68 if is_p2 else 0.18, sig_col)


# ---------------------------------------------------------------------------
# Phase Transitions & Wave Summons (65% / 50% / 30% HP)
# ---------------------------------------------------------------------------

func _on_phase_check(hp_ratio: float) -> void:
	if is_dead:
		return
	if not _summon_65_done and hp_ratio <= SUMMON_THRESHOLD_1:
		_summon_65_done = true
		trigger_summon_wave(SUMMON_COUNT_1)
	if phase == 1 and hp_ratio <= PHASE2_HP_RATIO:
		set_phase(2)
	if not _summon_30_done and hp_ratio <= SUMMON_THRESHOLD_2:
		_summon_30_done = true
		trigger_summon_wave(SUMMON_COUNT_2)


func set_phase(new_phase: int) -> void:
	var prev_phase: int = phase
	super.set_phase(new_phase)
	if phase != prev_phase:
		if phase >= 2:
			attack_cooldown_s = 0.85
			attack_damage = TENDRIL_SLAM_DAMAGE_P2
			move_speed = 5.4
		else:
			attack_cooldown_s = 1.25
			attack_damage = TENDRIL_SLAM_DAMAGE_P1
			move_speed = 4.6
		_apply_phase_visuals()
		_apply_phase_signal_for_state(state)
		if phase >= 2 and not is_dead:
			_play_anim("war_cry", true)
			emit_telegraph(get_world_pos(), TENDRIL_SLAM_RADIUS_M, 1.0, COLOR_ROSE_CRIMSON)


func trigger_summon_wave(count: int) -> void:
	var safe_count: int = maxi(1, count)
	_play_anim("war_cry", true)
	emit_telegraph(get_world_pos(), 14.0, 0.9, get_phase_color())
	summon_requested.emit(SUMMON_MONSTER_ID, safe_count)


# ---------------------------------------------------------------------------
# 4 Telegraphed Giant Attacks
# ---------------------------------------------------------------------------

func _on_choose_attack(target_pos: Vector3, dist: float) -> void:
	var choice: String = _select_next_attack(dist)
	force_attack(choice, target_pos)


func _select_next_attack(dist: float) -> String:
	if _vent_cooldown <= 0.0 and (_attack_cycle % 3 == 1 or dist > 15.5):
		return "spore_vent_pillars"
	if _pool_cooldown <= 0.0 and (_attack_cycle % 3 == 2):
		return "toxic_caustic_pool"
	return "tendril_slam"


func force_attack(atk_name: String, target_pos: Vector3) -> void:
	_attack_cycle += 1
	var my_pos: Vector3 = get_world_pos()
	var is_p2: bool = phase >= 2
	var sig_col: Color = get_phase_color()

	match atk_name:
		"spore_vent_pillars":
			_vent_cooldown = VENT_COOLDOWN_P2_S if is_p2 else VENT_COOLDOWN_P1_S
			var min_c: int = VENT_MIN_COUNT_P2 if is_p2 else VENT_MIN_COUNT_P1
			var max_c: int = VENT_MAX_COUNT_P2 if is_p2 else VENT_MAX_COUNT_P1
			var vent_count: int = _rng.randi_range(min_c, max_c)
			_schedule_spore_vents(target_pos, vent_count)
			start_attack(
				"spore_vent_pillars",
				_ground_pos(target_pos),
				VENT_RADIUS_M,
				VENT_DAMAGE_P2 if is_p2 else VENT_DAMAGE_P1,
				VENT_POISE,
				0.95 if is_p2 else 1.15,
				false,
				sig_col
			)
			_play_anim("core_blast", true)

		"toxic_caustic_pool":
			_pool_cooldown = POOL_COOLDOWN_P2_S if is_p2 else POOL_COOLDOWN_P1_S
			var pool_pos: Vector3 = _ground_pos(target_pos)
			start_attack(
				"toxic_caustic_pool",
				pool_pos,
				POOL_RADIUS_M,
				0.0,
				0.0,
				POOL_WINDUP_S,
				false,
				COLOR_POOL_TELEGRAPH
			)
			_play_anim("stone_throw", true)

		"sporeling_wave":
			var wave_count: int = SUMMON_COUNT_2 if is_p2 else SUMMON_COUNT_1
			trigger_summon_wave(wave_count)

		_:
			var dir: Vector3 = target_pos - my_pos
			dir.y = 0.0
			var slam_origin: Vector3 = my_pos
			if dir.length_squared() > 0.01:
				slam_origin = my_pos + dir.normalized() * minf(dir.length() * 0.45, 7.0)
			slam_origin = _ground_pos(slam_origin)
			var slam_dmg: float = TENDRIL_SLAM_DAMAGE_P2 if is_p2 else TENDRIL_SLAM_DAMAGE_P1
			var slam_windup: float = TENDRIL_SLAM_WINDUP_P2_S if is_p2 else TENDRIL_SLAM_WINDUP_P1_S
			start_attack(
				"tendril_slam",
				slam_origin,
				TENDRIL_SLAM_RADIUS_M,
				slam_dmg,
				TENDRIL_SLAM_POISE,
				slam_windup,
				true,
				sig_col
			)
			_play_anim("heavy_slam", true)


func _on_attack_active() -> void:
	match active_attack_name:
		"spore_vent_pillars":
			# Individual delayed pillars detonate via _pending_vents in _on_tick_custom().
			return
		"toxic_caustic_pool":
			_spawn_toxic_pool(active_attack_origin)
			return
		"tendril_slam":
			super._on_attack_active()
		_:
			super._on_attack_active()


func _schedule_spore_vents(center_pos: Vector3, count: int) -> void:
	var is_p2: bool = phase >= 2
	var safe_count: int = clampi(count, 3, 5)
	var dmg: float = VENT_DAMAGE_P2 if is_p2 else VENT_DAMAGE_P1
	var sig_col: Color = get_phase_color()
	var my_pos: Vector3 = get_world_pos()
	var base_angle: float = _rng.randf() * TAU

	for i: int in range(safe_count):
		var vpos: Vector3 = center_pos
		if i > 0:
			var ang: float = base_angle + (TAU / float(safe_count - 1)) * float(i - 1) + _rng.randf_range(-0.28, 0.28)
			var ring_dist: float = _rng.randf_range(9.0, 21.0)
			vpos = my_pos + Vector3(cos(ang) * ring_dist, 0.0, sin(ang) * ring_dist)
		vpos = _ground_pos(vpos)
		var delay_s: float = VENT_BASE_DELAY_S + float(i) * VENT_STAGGER_DELAY_S
		emit_telegraph(vpos, VENT_RADIUS_M, delay_s, sig_col)
		_pending_vents.append({
			"pos": vpos,
			"radius": VENT_RADIUS_M,
			"damage": dmg,
			"poise": VENT_POISE,
			"remaining_s": delay_s,
			"detonated": false,
		})


func _spawn_toxic_pool(pos: Vector3) -> void:
	var is_p2: bool = phase >= 2
	var pool_pos: Vector3 = _ground_pos(pos)
	var duration_s: float = POOL_DURATION_P2_S if is_p2 else POOL_DURATION_P1_S
	var dps: float = POOL_DPS_P2 if is_p2 else POOL_DPS_P1

	if _active_pools.size() >= MAX_ACTIVE_POOLS:
		var oldest: Dictionary = _active_pools.pop_front()
		var old_vfx: Node = oldest.get("vfx", null) as Node
		if old_vfx != null and is_instance_valid(old_vfx):
			old_vfx.queue_free()

	var vfx_node: Node3D = null
	var host_parent: Node = get_parent()
	if host_parent != null and is_instance_valid(host_parent) and _SURFACE_TELEGRAPH_SCRIPT != null:
		if _SURFACE_TELEGRAPH_SCRIPT.has_method("spawn_toxic_pool"):
			var spawned: Variant = _SURFACE_TELEGRAPH_SCRIPT.call("spawn_toxic_pool", host_parent, pool_pos, POOL_RADIUS_M, duration_s)
			if spawned is Node3D:
				vfx_node = spawned as Node3D

	_active_pools.append({
		"pos": pool_pos,
		"radius": POOL_RADIUS_M,
		"remaining_s": duration_s,
		"duration_s": duration_s,
		"dps": dps,
		"tick_timer": POOL_TICK_INTERVAL_S,
		"vfx": vfx_node,
	})
	toxic_pool_spawned.emit(pool_pos, POOL_RADIUS_M, duration_s, dps)


# ---------------------------------------------------------------------------
# Custom Tick: Spore-Vent Detonations, Toxic Pool DoT & Phase Rim Pulse
# ---------------------------------------------------------------------------

func _on_tick_custom(delta: float) -> void:
	_pulse_time += delta
	if _vent_cooldown > 0.0:
		_vent_cooldown = maxf(0.0, _vent_cooldown - delta)
	if _pool_cooldown > 0.0:
		_pool_cooldown = maxf(0.0, _pool_cooldown - delta)

	_tick_pending_vents(delta)
	_tick_active_pools(delta)
	_tick_vent_visuals(delta)
	_tick_phase_glow_pulse()


func _tick_pending_vents(delta: float) -> void:
	if _pending_vents.is_empty():
		return
	var survivors: Array[Dictionary] = []
	for vent: Dictionary in _pending_vents:
		var rem: float = float(vent.get("remaining_s", 0.0)) - delta
		if rem > 0.0:
			vent["remaining_s"] = rem
			survivors.append(vent)
		else:
			var vpos: Vector3 = vent.get("pos", get_world_pos()) as Vector3
			var rad: float = float(vent.get("radius", VENT_RADIUS_M))
			var dmg: float = float(vent.get("damage", VENT_DAMAGE_P1))
			var poise_dmg: float = float(vent.get("poise", VENT_POISE))
			_spawn_vent_burst_visual(vpos, rad)
			spore_vent_detonated.emit(vpos, rad, dmg)
			attack_strike.emit(vpos, rad, dmg, poise_dmg, false)
			_apply_strike_to_targets(vpos, rad, dmg, poise_dmg, false)
	_pending_vents = survivors


func _tick_active_pools(delta: float) -> void:
	if _active_pools.is_empty():
		return
	var targets: Dictionary = _collect_target_nodes()
	var survivors: Array[Dictionary] = []
	for pool: Dictionary in _active_pools:
		var rem: float = float(pool.get("remaining_s", 0.0)) - delta
		if rem <= 0.0:
			continue
		pool["remaining_s"] = rem
		var tick_t: float = float(pool.get("tick_timer", POOL_TICK_INTERVAL_S)) - delta
		if tick_t <= 0.0:
			tick_t += POOL_TICK_INTERVAL_S
			var pool_pos: Vector3 = pool.get("pos", Vector3.ZERO) as Vector3
			var rad: float = float(pool.get("radius", POOL_RADIUS_M))
			var dps: float = float(pool.get("dps", POOL_DPS_P1))
			_apply_toxic_pool_tick(targets, pool_pos, rad, dps * POOL_TICK_INTERVAL_S)
		pool["tick_timer"] = tick_t
		survivors.append(pool)
	_active_pools = survivors


func _apply_toxic_pool_tick(targets: Dictionary, pool_pos: Vector3, radius: float, tick_dmg: float) -> void:
	if targets.is_empty() or tick_dmg <= 0.0:
		return
	var r_sq: float = radius * radius
	for node_var: Variant in targets.values():
		var target: Node3D = node_var as Node3D
		if target == null or not _is_target_alive(target):
			continue
		var tpos: Vector3 = target.global_position if target.is_inside_tree() else target.position
		if _dist_xz_sq(tpos, pool_pos) > r_sq:
			continue
		# Players gliding or jumping high above the toxic pool stay safe.
		if absf(tpos.y - pool_pos.y) > POOL_SAFE_HEIGHT_M:
			continue
		if not target.has_method("apply_damage"):
			continue
		var pkt: Dictionary = Contracts.make_damage_packet(
			tick_dmg,
			0.0,
			tpos + Vector3(0.0, 0.4, 0.0),
			Vector3.ZERO,
			get_instance_id()
		)
		pkt["attacker"] = self
		pkt["parryable"] = false
		pkt["damage_type"] = "poison"
		target.call("apply_damage", pkt)


func _spawn_vent_burst_visual(pos: Vector3, radius: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var host_parent: Node = get_parent()
	if host_parent == null or not is_instance_valid(host_parent):
		return

	var mat: ShaderMaterial = _get_vent_fungus_material(phase >= 2)
	var pivot := Node3D.new()
	pivot.name = "MyceliaSporeVentBurst"
	host_parent.add_child(pivot)
	if host_parent.is_inside_tree():
		pivot.global_position = pos
	else:
		pivot.position = pos

	var stalk := MeshInstance3D.new()
	stalk.name = "VentStalk"
	var cyl := CylinderMesh.new()
	cyl.top_radius = maxf(0.45, radius * 0.24)
	cyl.bottom_radius = maxf(0.85, radius * 0.48)
	cyl.height = 11.5
	cyl.radial_segments = 16
	stalk.mesh = cyl
	stalk.material_override = mat
	stalk.position = Vector3(0.0, 5.75, 0.0)
	stalk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(stalk)

	var cap := MeshInstance3D.new()
	cap.name = "VentCap"
	var sph := SphereMesh.new()
	sph.radius = maxf(0.9, radius * 0.42)
	sph.height = sph.radius * 1.1
	sph.radial_segments = 16
	sph.rings = 10
	cap.mesh = sph
	cap.material_override = mat
	cap.position = Vector3(0.0, 11.2, 0.0)
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(cap)

	pivot.scale = Vector3(0.75, 0.12, 0.75)
	_active_vent_visuals.append({
		"node": pivot,
		"elapsed": 0.0,
		"lifetime": VENT_VISUAL_LIFETIME_S,
	})


func _get_vent_fungus_material(is_p2: bool) -> ShaderMaterial:
	if is_p2:
		if _fungus_mat_p2 == null:
			_fungus_mat_p2 = BiomeMaterials.make_fungus_material("rose", 4)
			_fungus_mat_p2.set_shader_parameter("creature", 1.0)
			_fungus_mat_p2.set_shader_parameter("glow", 3.6)
		return _fungus_mat_p2
	if _fungus_mat_p1 == null:
		_fungus_mat_p1 = BiomeMaterials.make_fungus_material("jade", 4)
		_fungus_mat_p1.set_shader_parameter("creature", 1.0)
		_fungus_mat_p1.set_shader_parameter("glow", 3.4)
	return _fungus_mat_p1


func _tick_vent_visuals(delta: float) -> void:
	if _active_vent_visuals.is_empty():
		return
	var alive: Array[Dictionary] = []
	for entry: Dictionary in _active_vent_visuals:
		var node: Node3D = entry.get("node", null) as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var elapsed: float = float(entry.get("elapsed", 0.0)) + delta
		var life: float = maxf(0.1, float(entry.get("lifetime", VENT_VISUAL_LIFETIME_S)))
		if elapsed >= life:
			node.queue_free()
			continue
		entry["elapsed"] = elapsed
		var t: float = elapsed / life
		var rise: float = clampf(t / 0.18, 0.0, 1.0)
		var sink: float = 1.0 - smoothstep(0.45, 1.0, t)
		var sy: float = maxf(0.05, rise * sink * 1.15)
		var sxz: float = lerpf(0.75, 1.25, t) * maxf(0.2, sink + 0.15)
		node.scale = Vector3(sxz, sy, sxz)
		alive.append(entry)
	_active_vent_visuals = alive


func _clear_vent_visuals() -> void:
	for entry: Dictionary in _active_vent_visuals:
		var node: Node3D = entry.get("node", null) as Node3D
		if node != null and is_instance_valid(node):
			node.queue_free()
	_active_vent_visuals.clear()


func _tick_phase_glow_pulse() -> void:
	if is_dead:
		return
	var is_p2: bool = phase >= 2
	var wave: float = 0.5 + 0.5 * sin(_pulse_time * (5.2 if is_p2 else 2.2))
	if _core_light != null and is_instance_valid(_core_light):
		var base_e: float = LIGHT_ENERGY_P2 if is_p2 else LIGHT_ENERGY_P1
		_core_light.light_energy = base_e + wave * (0.65 if is_p2 else 0.30)
	if visual_root != null and state != "windup" and state != "kneel" and state != "parry_stun":
		var base_sig: float = 0.62 if is_p2 else 0.16
		var amp: float = 0.24 if is_p2 else 0.08
		SlimeMat.set_signal(visual_root, base_sig + wave * amp, get_phase_color())


# ---------------------------------------------------------------------------
# State Hooks, Death & Replication
# ---------------------------------------------------------------------------

func _on_enter_state(_old_state: String, new_state: String) -> void:
	_apply_phase_signal_for_state(new_state)
	match new_state:
		"patrol":
			_play_anim("idle")
		"chase":
			_play_anim("run")
		"kneel", "parry_stun":
			_play_anim("hit", true)
		"recovery":
			_play_anim("idle")
		"dead":
			_play_anim("dead", true)


func _on_died(_loot_list: Array[Dictionary]) -> void:
	_pending_vents.clear()
	_clear_vent_visuals()
	if _core_light != null and is_instance_valid(_core_light):
		_core_light.light_energy = 0.0
	if visual_root != null:
		SlimeMat.set_signal(visual_root, 0.0, get_phase_color())


func _ground_pos(pos: Vector3) -> Vector3:
	if _world_gen != null:
		return Vector3(pos.x, _world_gen.sample_height(pos.x, pos.z), pos.z)
	return Vector3(pos.x, get_world_pos().y, pos.z)


func get_active_pools() -> Array[Dictionary]:
	return _active_pools.duplicate()


func get_pending_vents() -> Array[Dictionary]:
	return _pending_vents.duplicate()


func get_net_state() -> Dictionary:
	var d: Dictionary = super.get_net_state()
	d["summon_65_done"] = _summon_65_done
	d["summon_30_done"] = _summon_30_done
	d["active_pool_count"] = _active_pools.size()
	d["pending_vent_count"] = _pending_vents.size()
	return d


func apply_net_state(d: Dictionary) -> void:
	super.apply_net_state(d)
	if d.has("summon_65_done"):
		_summon_65_done = bool(d["summon_65_done"])
	if d.has("summon_30_done"):
		_summon_30_done = bool(d["summon_30_done"])
	_apply_phase_visuals()
	_apply_phase_signal_for_state(state)
