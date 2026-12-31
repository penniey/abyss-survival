class_name BossAetherColossus
extends GiantMonsterBase

## Boss 1 — Aether Colossus (18 m tall, Biome 0: Sunless Hollows).
## Summoned at the Crown Altar with 3x aether_shard.
##
## Visuals strictly follow Abyss Venture Slime Style:
## - aether_colossus_v3.glb shaded via SlimeMat.apply_to_glb() (anime_cel.gdshader)
##   with glowing cyan crystal seams and a dim cyan OmniLight3D registered with
##   LightBudgetManager so the giant glows dramatically through sunless Volumetric Fog.
## - Chest core (Mat_Colossus_Core) and thrown boulder shards (Shard_0..Shard_6)
##   use f1_crystal_cartoon.gdshader with base_blend_h = 0.0 via BiomeMaterials.
## - Zero black outlines, zero inverted hulls, zero StandardMaterial3D on visible meshes.
##
## Combat loop:
## 1. Ground Slam Shockwave (radius 16 m, 1.2 s windup, expanding ring — dodge/jump/glide over it!).
## 2. Sweeping Arm Cleave (radius 13 m, parryable wide sweep!).
## 3. Thrown Glowing Boulder (SM_ColossusBoulder_v3.glb projectile aimed at distant/gliding players!).
## - Leg-Stagger Kneel (4.2 s): poise break drops the Colossus to one knee, lowering its
##   exposed chest core to melee height for 2.0x weakpoint damage.
## - Phase 2 (<= 50% HP): cyan rim & seams intensify, faster movement and slam combos.
## - Guaranteed drops: colossus_heartstone, trophy_aether_colossus, copper_ore, aether_shard.

signal shockwave_spawned(origin: Vector3, max_radius: float, speed_mps: float, damage: float, poise_dmg: float)
signal boulder_thrown(boulder: Node3D, origin: Vector3, target_pos: Vector3)
signal boulder_impacted(origin: Vector3, radius: float, damage: float)

const BOSS_ID: String = "aether_colossus"
const BOSS_DISPLAY_NAME: String = "Aether Colossus"
const SUMMON_ALTAR_NAME: String = "Crown Altar"
const SUMMON_ITEM_ID: String = "aether_shard"
const SUMMON_ITEM_COUNT: int = 3

const MODEL_PATH: String = "res://assets/models/v3/aether_colossus/aether_colossus_v3.glb"
const BOULDER_MODEL_PATH: String = "res://assets/models/v3/aether_colossus/SM_ColossusBoulder_v3.glb"
const BODY_ALBEDO_PATH: String = "res://assets/models/v3/aether_colossus/aether_colossus_v3_colossus_v3_albedo.png"
const BODY_EMISSIVE_PATH: String = "res://assets/models/v3/aether_colossus/aether_colossus_v3_colossus_v3_emissive.png"
const BOULDER_ALBEDO_PATH: String = "res://assets/models/v3/aether_colossus/SM_ColossusBoulder_v3_boulder_v3_albedo.png"
const BOULDER_EMISSIVE_PATH: String = "res://assets/models/v3/aether_colossus/SM_ColossusBoulder_v3_boulder_v3_emissive.png"

const TARGET_HEIGHT_M: float = 18.0
const SOURCE_MODEL_HEIGHT_M: float = 3.4
const BOULDER_SCALE: float = 2.85

# Core Boss Stats
const BASE_HP: float = 2400.0
const BASE_POISE: float = 420.0
const BASE_AGGRO_RADIUS_M: float = 95.0
const BASE_LEASH_RADIUS_M: float = 135.0
const BASE_KNEEL_DURATION_S: float = 4.2
const BASE_MOVE_SPEED_P1: float = 5.4
const BASE_MOVE_SPEED_P2: float = 6.6
const BASE_ATTACK_COOLDOWN_P1: float = 1.35
const BASE_ATTACK_COOLDOWN_P2: float = 0.72
const WEAKPOINT_STANDING_RATIO: float = 0.72
const WEAKPOINT_KNEEL_Y_M: float = 1.65
const KNEEL_VISUAL_DROP_M: float = 4.6

# Attack 1: Ground Slam Shockwave (dodge / jump / glide over expanding ring)
const SLAM_RADIUS_M: float = 16.0
const SLAM_WINDUP_P1_S: float = 1.2
const SLAM_WINDUP_P2_S: float = 0.94
const SLAM_DAMAGE_P1: float = 46.0
const SLAM_DAMAGE_P2: float = 56.0
const SLAM_POISE_DMG: float = 42.0
const SLAM_RING_DURATION_S: float = 0.95
const SLAM_RING_THICKNESS_M: float = 2.2
const SLAM_JUMP_CLEARANCE_M: float = 1.85

# Attack 2: Sweeping Arm Cleave (parryable!)
const CLEAVE_RADIUS_M: float = 13.0
const CLEAVE_WINDUP_P1_S: float = 0.95
const CLEAVE_WINDUP_P2_S: float = 0.78
const CLEAVE_DAMAGE_P1: float = 38.0
const CLEAVE_DAMAGE_P2: float = 48.0
const CLEAVE_POISE_DMG: float = 36.0
const CLEAVE_MIN_ARC_DOT: float = -0.35
const CLEAVE_INNER_BODY_R_M: float = 5.2

# Attack 3: Thrown Glowing Boulder (targets distant or gliding players)
const BOULDER_MIN_RANGE_M: float = 15.0
const BOULDER_MAX_RANGE_M: float = 82.0
const BOULDER_GLIDE_HEIGHT_M: float = 2.4
const BOULDER_WINDUP_P1_S: float = 1.05
const BOULDER_WINDUP_P2_S: float = 0.85
const BOULDER_DAMAGE_P1: float = 42.0
const BOULDER_DAMAGE_P2: float = 52.0
const BOULDER_POISE_DMG: float = 38.0
const BOULDER_IMPACT_RADIUS_M: float = 6.5
const BOULDER_ARC_HEIGHT_M: float = 10.5
const BOULDER_FLIGHT_MIN_S: float = 0.75
const BOULDER_FLIGHT_MAX_S: float = 1.55
const BOULDER_SPEED_MPS: float = 34.0
const BOULDER_DIRECT_HIT_R_M: float = 2.4
const BOULDER_COOLDOWN_S: float = 4.6
const BOULDER_COOLDOWN_P2_S: float = 3.2
const BOULDER_RELEASE_OFFSET := Vector3(-4.0, 13.8, -2.6)

# Slime-Style Palette (cyan Aether seams & crystal core, distinct from pure black)
const CYAN_SEAM_COLOR := Color(0.24, 0.88, 1.0, 1.0)
const CYAN_RIM_P1 := Color(0.32, 0.90, 1.0, 1.0)
const CYAN_RIM_P2 := Color(0.46, 0.97, 1.0, 1.0)
const CYAN_CORE_CRYSTAL := Color(0.26, 0.90, 1.0, 1.0)
const CYAN_LIGHT_COLOR := Color(0.28, 0.86, 1.0, 1.0)
const SLAM_TELEGRAPH_COLOR := Color(0.24, 0.88, 1.0, 1.0)
const CLEAVE_TELEGRAPH_COLOR := Color(1.0, 0.62, 0.18, 1.0)
const BOULDER_TELEGRAPH_COLOR := Color(0.38, 0.94, 1.0, 1.0)

const CORE_LIGHT_PRIORITY: int = 9
const CORE_LIGHT_ENERGY_P1: float = 1.65
const CORE_LIGHT_ENERGY_P2: float = 2.45
const CORE_LIGHT_RANGE_P1: float = 34.0
const CORE_LIGHT_RANGE_P2: float = 42.0

const BOULDER_LIGHT_ENERGY: float = 1.35
const BOULDER_LIGHT_RANGE: float = 18.0

const ATTACK_SEQUENCE: Array[String] = ["ground_slam", "arm_cleave", "boulder_throw"]

var _model_root: Node3D = null
var _anim_player: AnimationPlayer = null
var _skeleton: Skeleton3D = null
var _body_mat: ShaderMaterial = null
var _core_crystal_mat: ShaderMaterial = null
var _core_light: OmniLight3D = null
var _light_mgr: Node = null
var _light_registered: bool = false
var _boulder_scene: PackedScene = null
var _boulder_scene_checked: bool = false

var _attack_index: int = 0
var _combo_remaining: int = 0
var _boulder_cooldown: float = 0.0
var _boulder_target_pos: Vector3 = Vector3.ZERO
var _roar_timer_s: float = 0.0
var _pulse_time: float = 0.0
var _last_chosen_attack: String = ""
var _active_boulders: Array[Dictionary] = []
var _active_shockwaves: Array[Dictionary] = []
var _model_base_y: float = 0.0
var _core_light_base_y: float = 12.9
var _right_hand_bone: int = -1


static func create(pos: Vector3 = Vector3.ZERO, light_mgr: Node = null) -> BossAetherColossus:
	var boss: BossAetherColossus = new()
	boss.set_world_pos(pos)
	boss.set_home_pos(pos)
	if light_mgr != null:
		boss.set_light_budget_manager(light_mgr)
	return boss


func _init() -> void:
	super._init()
	name = "BossAetherColossus"
	monster_id = BOSS_ID
	display_name = BOSS_DISPLAY_NAME
	biome_id = Contracts.BiomeId.HOLLOWS
	approx_height_m = TARGET_HEIGHT_M
	is_boss = true
	max_hp = BASE_HP
	current_hp = BASE_HP
	base_max_hp = BASE_HP
	max_poise = BASE_POISE
	current_poise = 0.0
	base_max_poise = BASE_POISE
	move_speed = BASE_MOVE_SPEED_P1
	turn_speed = 3.2
	aggro_radius = BASE_AGGRO_RADIUS_M
	leash_radius = BASE_LEASH_RADIUS_M
	attack_damage = SLAM_DAMAGE_P1
	attack_poise_damage = SLAM_POISE_DMG
	attack_range_m = SLAM_RADIUS_M
	attack_radius_m = SLAM_RADIUS_M
	attack_windup_s = SLAM_WINDUP_P1_S
	attack_active_s = 0.28
	attack_recovery_s = 1.05
	attack_parryable = false
	attack_cooldown_s = BASE_ATTACK_COOLDOWN_P1
	kneel_duration_s = BASE_KNEEL_DURATION_S
	body_radius_m = 3.1
	weakpoint_height_ratio = WEAKPOINT_STANDING_RATIO
	weakpoint_kneel_height_m = WEAKPOINT_KNEEL_Y_M
	weakpoint_radius_m = 2.4
	loot_table = _build_loot_table()
	set_meta("summon_altar", SUMMON_ALTAR_NAME)
	set_meta("summon_item", SUMMON_ITEM_ID)
	set_meta("summon_count", SUMMON_ITEM_COUNT)
	set_meta("boss_key", "colossus_heartstone")
	set_meta("trophy_id", "trophy_aether_colossus")


func _ready() -> void:
	super._ready()
	_build_visuals()
	setup_collision(body_radius_m, approx_height_m, true)
	ensure_contact_shadow(4.9, 0.56)
	if _light_mgr == null:
		_auto_find_light_manager()
	_register_core_light()
	_apply_phase_visuals(phase)
	_play_anim("idle", true)


func _exit_tree() -> void:
	_unregister_core_light()
	_clear_projectiles_and_waves()


# ---------------------------------------------------------------------------
# Public Boss API & Metadata
# ---------------------------------------------------------------------------

func set_light_budget_manager(light_mgr: Node) -> void:
	if _light_mgr == light_mgr:
		return
	_unregister_core_light()
	_light_mgr = light_mgr
	_register_core_light()


func get_summon_recipe() -> Dictionary:
	return {
		"altar": SUMMON_ALTAR_NAME,
		"item_id": SUMMON_ITEM_ID,
		"count": SUMMON_ITEM_COUNT,
		"boss_id": BOSS_ID,
	}


func get_core_light() -> OmniLight3D:
	return _core_light


func get_active_boulder_count() -> int:
	return _active_boulders.size()


func get_active_shockwave_count() -> int:
	return _active_shockwaves.size()


func get_last_chosen_attack() -> String:
	return _last_chosen_attack


func get_body_material() -> ShaderMaterial:
	return _body_mat


func get_core_crystal_material() -> ShaderMaterial:
	return _core_crystal_mat


func set_phase(new_phase: int) -> void:
	var prev_phase: int = phase
	super.set_phase(new_phase)
	if phase != prev_phase:
		_on_phase_changed(phase)


## Exposes direct attack triggers for AI rotation and deterministic testing.
func trigger_ground_slam() -> void:
	var my_pos: Vector3 = get_world_pos()
	var windup_s: float = SLAM_WINDUP_P2_S if phase >= 2 else SLAM_WINDUP_P1_S
	var dmg: float = SLAM_DAMAGE_P2 if phase >= 2 else SLAM_DAMAGE_P1
	_last_chosen_attack = "ground_slam"
	attack_active_s = 0.28
	attack_recovery_s = 0.45 if (phase >= 2 and _combo_remaining > 0) else 1.05
	start_attack(
		"ground_slam",
		my_pos,
		SLAM_RADIUS_M,
		dmg,
		SLAM_POISE_DMG,
		windup_s,
		false,
		SLAM_TELEGRAPH_COLOR
	)


func trigger_arm_cleave(target_pos: Vector3) -> void:
	var my_pos: Vector3 = get_world_pos()
	var flat: Vector3 = Vector3(target_pos.x - my_pos.x, 0.0, target_pos.z - my_pos.z)
	var fwd: Vector3 = _get_forward_xz()
	if flat.length_squared() > 0.01:
		fwd = flat.normalized()
	var strike_origin: Vector3 = my_pos + fwd * 3.2
	var windup_s: float = CLEAVE_WINDUP_P2_S if phase >= 2 else CLEAVE_WINDUP_P1_S
	var dmg: float = CLEAVE_DAMAGE_P2 if phase >= 2 else CLEAVE_DAMAGE_P1
	_last_chosen_attack = "arm_cleave"
	attack_active_s = 0.24
	attack_recovery_s = 0.55 if phase >= 2 else 0.95
	start_attack(
		"arm_cleave",
		strike_origin,
		CLEAVE_RADIUS_M,
		dmg,
		CLEAVE_POISE_DMG,
		windup_s,
		true,
		CLEAVE_TELEGRAPH_COLOR
	)


func trigger_boulder_throw(target_pos: Vector3) -> void:
	var my_pos: Vector3 = get_world_pos()
	var to_target: Vector3 = Vector3(target_pos.x - my_pos.x, 0.0, target_pos.z - my_pos.z)
	var dist_xz: float = to_target.length()
	var impact_pos: Vector3 = target_pos
	if dist_xz > BOULDER_MAX_RANGE_M and dist_xz > 0.01:
		impact_pos = my_pos + (to_target / dist_xz) * BOULDER_MAX_RANGE_M
		impact_pos.y = _sample_ground_y(impact_pos.x, impact_pos.z, target_pos.y)
	_boulder_target_pos = impact_pos
	_boulder_cooldown = BOULDER_COOLDOWN_P2_S if phase >= 2 else BOULDER_COOLDOWN_S

	var windup_s: float = BOULDER_WINDUP_P2_S if phase >= 2 else BOULDER_WINDUP_P1_S
	var dmg: float = BOULDER_DAMAGE_P2 if phase >= 2 else BOULDER_DAMAGE_P1
	_last_chosen_attack = "boulder_throw"
	attack_active_s = 0.26
	attack_recovery_s = 0.65 if phase >= 2 else 1.05
	start_attack(
		"boulder_throw",
		impact_pos,
		BOULDER_IMPACT_RADIUS_M,
		dmg,
		BOULDER_POISE_DMG,
		windup_s,
		false,
		BOULDER_TELEGRAPH_COLOR
	)


# ---------------------------------------------------------------------------
# GiantMonsterBase Virtual Hooks
# ---------------------------------------------------------------------------

func _on_enter_state(_old_state: String, new_state: String) -> void:
	match new_state:
		"patrol":
			_play_anim("idle", true)
			_restore_phase_rim_signal()
		"chase":
			_play_anim("run", true)
			_restore_phase_rim_signal()
		"windup":
			match active_attack_name:
				"ground_slam":
					_play_anim("heavy_slam", false)
				"arm_cleave":
					_play_anim("attack", false)
				"boulder_throw":
					_play_anim("stone_throw", false)
				_:
					_play_anim("heavy_slam", false)
		"kneel":
			_combo_remaining = 0
			_play_anim("hit", false)
		"parry_stun":
			_combo_remaining = 0
			_play_anim("hit", false)
		"recovery":
			_play_anim("idle", true)
			_restore_phase_rim_signal()
		"dead":
			_combo_remaining = 0
			_unregister_core_light()
			_play_anim("dead", false)


func _on_choose_attack(target_pos: Vector3, dist: float) -> void:
	var target_node: Node3D = get_current_target_node()
	var my_pos: Vector3 = get_world_pos()
	var target_alt: float = target_pos.y - my_pos.y
	var is_airborne_or_distant: bool = (dist >= BOULDER_MIN_RANGE_M) or (target_alt >= BOULDER_GLIDE_HEIGHT_M)

	# Lead Phase 2 combo chain immediately with a follow-up Ground Slam or Cleave.
	if _combo_remaining > 0:
		_combo_remaining -= 1
		if dist <= CLEAVE_RADIUS_M * 0.95 and _attack_index % 2 == 1:
			trigger_arm_cleave(target_pos)
		else:
			trigger_ground_slam()
		return

	# Prioritize Thrown Glowing Boulder against distant or gliding players.
	if is_airborne_or_distant and _boulder_cooldown <= 0.0:
		var lead_pos: Vector3 = _predict_boulder_target(target_node, target_pos)
		trigger_boulder_throw(lead_pos)
		return

	var chosen: String = ATTACK_SEQUENCE[_attack_index % ATTACK_SEQUENCE.size()]
	_attack_index = (_attack_index + 1) % ATTACK_SEQUENCE.size()

	match chosen:
		"ground_slam":
			if phase >= 2:
				_combo_remaining = 1
			trigger_ground_slam()
		"arm_cleave":
			trigger_arm_cleave(target_pos)
		"boulder_throw":
			if _boulder_cooldown <= 0.0:
				var lead: Vector3 = _predict_boulder_target(target_node, target_pos)
				trigger_boulder_throw(lead)
			else:
				trigger_ground_slam()
		_:
			trigger_ground_slam()


func _step_chase(dt: float) -> void:
	# Allow ranged boulder throw against distant/gliding players outside melee attack_range_m.
	var target: Node3D = get_current_target_node()
	if target != null and _attack_cooldown_timer <= 0.0 and _boulder_cooldown <= 0.0:
		var my_pos: Vector3 = get_world_pos()
		var tpos: Vector3 = target.global_position if target.is_inside_tree() else target.position
		var dist_xz: float = Vector2(tpos.x - my_pos.x, tpos.z - my_pos.z).length()
		var is_gliding: bool = (tpos.y - my_pos.y) >= BOULDER_GLIDE_HEIGHT_M
		if (dist_xz >= BOULDER_MIN_RANGE_M and dist_xz <= BOULDER_MAX_RANGE_M) or (is_gliding and dist_xz <= BOULDER_MAX_RANGE_M):
			var flat: Vector3 = Vector3(tpos.x - my_pos.x, 0.0, tpos.z - my_pos.z)
			if flat.length_squared() > 0.01:
				_face_direction(flat.normalized(), dt * 2.0)
			velocity.x = 0.0
			velocity.z = 0.0
			trigger_boulder_throw(_predict_boulder_target(target, tpos))
			return
	super._step_chase(dt)


func _on_attack_active() -> void:
	match active_attack_name:
		"ground_slam":
			_spawn_shockwave(
				active_attack_origin,
				SLAM_RADIUS_M,
				active_attack_damage,
				active_attack_poise
			)
			attack_strike.emit(
				active_attack_origin,
				active_attack_radius,
				active_attack_damage,
				active_attack_poise,
				false
			)
		"arm_cleave":
			attack_strike.emit(
				active_attack_origin,
				active_attack_radius,
				active_attack_damage,
				active_attack_poise,
				true
			)
			_apply_cleave_strike(
				active_attack_origin,
				active_attack_radius,
				active_attack_damage,
				active_attack_poise
			)
		"boulder_throw":
			_launch_boulder(_boulder_target_pos, active_attack_damage, active_attack_poise)
		_:
			super._on_attack_active()


func _on_tick_custom(delta: float) -> void:
	_pulse_time += delta
	if _boulder_cooldown > 0.0:
		_boulder_cooldown = maxf(0.0, _boulder_cooldown - delta)
	if _roar_timer_s > 0.0:
		_roar_timer_s = maxf(0.0, _roar_timer_s - delta)
		if _roar_timer_s <= 0.0 and state == "chase":
			_play_anim("run", true)

	_tick_boulders(delta)
	_tick_shockwaves(delta)
	_tick_colossus_visuals(delta)


func _on_died(_loot_list: Array[Dictionary]) -> void:
	_unregister_core_light()
	_clear_projectiles_and_waves()


func _on_phase_changed(new_phase: int) -> void:
	if new_phase >= 2:
		move_speed = BASE_MOVE_SPEED_P2
		attack_cooldown_s = BASE_ATTACK_COOLDOWN_P2
		_roar_timer_s = 1.6
		if state != "kneel" and state != "parry_stun" and state != "dead":
			_play_anim("war_cry", false)
	else:
		move_speed = BASE_MOVE_SPEED_P1
		attack_cooldown_s = BASE_ATTACK_COOLDOWN_P1
	_apply_phase_visuals(new_phase)


# ---------------------------------------------------------------------------
# Combat Mechanics: Shockwave Ring, Parryable Sweep, Thrown Boulder
# ---------------------------------------------------------------------------

func _spawn_shockwave(origin: Vector3, max_radius: float, damage: float, poise_dmg: float) -> void:
	var ground_y: float = _sample_ground_y(origin.x, origin.z, origin.y)
	var wave_origin := Vector3(origin.x, ground_y, origin.z)
	var speed_mps: float = max_radius / maxf(0.25, SLAM_RING_DURATION_S)
	var ring_node: Node3D = _build_shockwave_ring_visual(wave_origin)
	var wave: Dictionary = {
		"origin": wave_origin,
		"radius": 0.9,
		"max_radius": max_radius,
		"speed": speed_mps,
		"damage": damage,
		"poise": poise_dmg,
		"hit_peers": {},
		"node": ring_node,
	}
	_active_shockwaves.append(wave)
	shockwave_spawned.emit(wave_origin, max_radius, speed_mps, damage, poise_dmg)


func _tick_shockwaves(dt: float) -> void:
	if _active_shockwaves.is_empty():
		return
	var targets: Dictionary = _collect_target_nodes()
	var i: int = _active_shockwaves.size() - 1
	while i >= 0:
		var wave: Dictionary = _active_shockwaves[i]
		var cur_r: float = float(wave["radius"]) + float(wave["speed"]) * dt
		var max_r: float = float(wave["max_radius"])
		var origin: Vector3 = wave["origin"] as Vector3
		wave["radius"] = cur_r

		var hit_peers: Dictionary = wave["hit_peers"] as Dictionary
		var dmg: float = float(wave["damage"])
		var poise_dmg: float = float(wave["poise"])

		for pid_var in targets.keys():
			var pid: int = int(pid_var)
			if hit_peers.has(pid):
				continue
			var target: Node3D = targets[pid_var] as Node3D
			if target == null or not _is_target_alive(target):
				continue
			var tpos: Vector3 = target.global_position if target.is_inside_tree() else target.position
			var dist_xz: float = Vector2(tpos.x - origin.x, tpos.z - origin.z).length()
			# Expanding ring band: jumping, gliding, or dodging over clearance height avoids it.
			if dist_xz > max_r or absf(dist_xz - cur_r) > SLAM_RING_THICKNESS_M:
				continue
			var ground_at_target: float = _sample_ground_y(tpos.x, tpos.z, origin.y)
			if (tpos.y - ground_at_target) > SLAM_JUMP_CLEARANCE_M:
				continue
			hit_peers[pid] = true
			if target.has_method("apply_damage"):
				var knock: Vector3 = Vector3(tpos.x - origin.x, 0.0, tpos.z - origin.z)
				if knock.length_squared() > 0.001:
					knock = knock.normalized()
				var pkt: Dictionary = Contracts.make_damage_packet(
					dmg,
					poise_dmg,
					tpos + Vector3(0.0, 1.0, 0.0),
					knock,
					get_instance_id()
				)
				pkt["attacker"] = self
				pkt["parryable"] = false
				pkt["attack_name"] = "ground_slam"
				target.call("apply_damage", pkt)

		var ring_node: Node3D = wave.get("node", null) as Node3D
		if ring_node != null and is_instance_valid(ring_node):
			var frac: float = clampf(cur_r / maxf(0.1, max_r), 0.0, 1.0)
			ring_node.scale = Vector3(cur_r, maxf(0.35, 1.15 - frac * 0.55), cur_r)

		if cur_r >= max_r:
			if ring_node != null and is_instance_valid(ring_node):
				ring_node.queue_free()
			_active_shockwaves.remove_at(i)
		i -= 1


func _apply_cleave_strike(
	origin: Vector3,
	radius: float,
	damage: float,
	poise_dmg: float
) -> void:
	var targets: Dictionary = _collect_target_nodes()
	if targets.is_empty():
		return
	var my_pos: Vector3 = get_world_pos()
	var fwd: Vector3 = _get_forward_xz()
	var r_sq: float = radius * radius
	var inner_sq: float = CLEAVE_INNER_BODY_R_M * CLEAVE_INNER_BODY_R_M

	for node_var in targets.values():
		var target: Node3D = node_var as Node3D
		if target == null or not _is_target_alive(target):
			continue
		var tpos: Vector3 = target.global_position if target.is_inside_tree() else target.position
		var from_origin_xz: float = Vector2(tpos.x - origin.x, tpos.z - origin.z).length_squared()
		if from_origin_xz > r_sq:
			continue
		var to_target := Vector3(tpos.x - my_pos.x, 0.0, tpos.z - my_pos.z)
		var dist_self_sq: float = to_target.length_squared()
		if dist_self_sq > inner_sq:
			var dot_fwd: float = to_target.normalized().dot(fwd)
			if dot_fwd < CLEAVE_MIN_ARC_DOT:
				continue
		if not target.has_method("apply_damage"):
			continue
		var knock: Vector3 = to_target.normalized() if dist_self_sq > 0.001 else fwd
		var pkt: Dictionary = Contracts.make_damage_packet(
			damage,
			poise_dmg,
			tpos + Vector3(0.0, 1.0, 0.0),
			knock,
			get_instance_id()
		)
		pkt["attacker"] = self
		pkt["parryable"] = true
		pkt["attack_name"] = "arm_cleave"
		var res: Variant = target.call("apply_damage", pkt)
		if res is Dictionary and bool((res as Dictionary).get("parried", false)):
			stun_from_parry(DEFAULT_PARRY_STUN_S)
			return


func _launch_boulder(target_pos: Vector3, damage: float, poise_dmg: float) -> void:
	var start_pos: Vector3 = _get_hand_release_pos()
	var dist: float = start_pos.distance_to(target_pos)
	var flight_s: float = clampf(dist / BOULDER_SPEED_MPS, BOULDER_FLIGHT_MIN_S, BOULDER_FLIGHT_MAX_S)
	var arc_h: float = BOULDER_ARC_HEIGHT_M + clampf(dist * 0.10, 0.0, 6.0)

	var boulder_node: Node3D = _instantiate_boulder_node(start_pos)
	var host_parent: Node = get_parent()
	if host_parent != null and is_inside_tree():
		host_parent.add_child(boulder_node)
		boulder_node.global_position = start_pos
	else:
		add_child(boulder_node)
		boulder_node.position = start_pos - get_world_pos()

	var b_light: OmniLight3D = boulder_node.get_node_or_null("BoulderGlow") as OmniLight3D
	if b_light != null and _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("register_light"):
		_light_mgr.call("register_light", b_light, CORE_LIGHT_PRIORITY - 2, false)

	var entry: Dictionary = {
		"node": boulder_node,
		"light": b_light,
		"start_pos": start_pos,
		"target_pos": target_pos,
		"arc_height": arc_h,
		"elapsed": 0.0,
		"duration": flight_s,
		"damage": damage,
		"poise": poise_dmg,
		"spin": Vector3(_rng.randf_range(2.2, 3.6), _rng.randf_range(1.6, 2.8), _rng.randf_range(1.2, 2.4)),
	}
	_active_boulders.append(entry)
	boulder_thrown.emit(boulder_node, start_pos, target_pos)


func _tick_boulders(dt: float) -> void:
	if _active_boulders.is_empty():
		return
	var targets: Dictionary = _collect_target_nodes()
	var i: int = _active_boulders.size() - 1
	while i >= 0:
		var entry: Dictionary = _active_boulders[i]
		var elapsed: float = float(entry["elapsed"]) + dt
		var dur: float = maxf(0.1, float(entry["duration"]))
		entry["elapsed"] = elapsed
		var t: float = clampf(elapsed / dur, 0.0, 1.0)
		var start_p: Vector3 = entry["start_pos"] as Vector3
		var end_p: Vector3 = entry["target_pos"] as Vector3
		var arc_h: float = float(entry["arc_height"])
		var pos: Vector3 = start_p.lerp(end_p, t)
		pos.y += 4.0 * arc_h * t * (1.0 - t)

		var node: Node3D = entry.get("node", null) as Node3D
		if node != null and is_instance_valid(node):
			if node.is_inside_tree():
				node.global_position = pos
			else:
				node.position = pos - get_world_pos()
			var spin: Vector3 = entry["spin"] as Vector3
			node.rotation += spin * dt

		var hit_air: bool = false
		if t > 0.12:
			var hit_r_sq: float = BOULDER_DIRECT_HIT_R_M * BOULDER_DIRECT_HIT_R_M
			for node_var in targets.values():
				var target: Node3D = node_var as Node3D
				if target == null or not _is_target_alive(target):
					continue
				var tpos: Vector3 = target.global_position if target.is_inside_tree() else target.position
				if pos.distance_squared_to(tpos + Vector3(0.0, 1.0, 0.0)) <= hit_r_sq:
					hit_air = true
					break

		var ground_y: float = _sample_ground_y(pos.x, pos.z, end_p.y)
		var hit_ground: bool = (t >= 1.0) or (t > 0.35 and pos.y <= ground_y + 0.65)
		if hit_air or hit_ground:
			_detonate_boulder(entry, pos)
			_active_boulders.remove_at(i)
		i -= 1


func _detonate_boulder(entry: Dictionary, impact_pos: Vector3) -> void:
	var dmg: float = float(entry["damage"])
	var poise_dmg: float = float(entry["poise"])
	var b_light: OmniLight3D = entry.get("light", null) as OmniLight3D
	if b_light != null and is_instance_valid(b_light) and _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("unregister_light"):
		_light_mgr.call("unregister_light", b_light)
	var node: Node3D = entry.get("node", null) as Node3D
	if node != null and is_instance_valid(node):
		node.queue_free()

	attack_strike.emit(impact_pos, BOULDER_IMPACT_RADIUS_M, dmg, poise_dmg, false)
	boulder_impacted.emit(impact_pos, BOULDER_IMPACT_RADIUS_M, dmg)
	_apply_strike_to_targets(impact_pos, BOULDER_IMPACT_RADIUS_M, dmg, poise_dmg, false)


func _predict_boulder_target(target_node: Node3D, fallback_pos: Vector3) -> Vector3:
	if target_node == null or not is_instance_valid(target_node):
		return fallback_pos
	var tvel := Vector3.ZERO
	var vel_var: Variant = target_node.get("velocity")
	if vel_var is Vector3:
		tvel = vel_var as Vector3
	var dist: float = get_world_pos().distance_to(fallback_pos)
	var lead_t: float = clampf(dist / BOULDER_SPEED_MPS, 0.25, 0.95)
	var pred: Vector3 = fallback_pos + Vector3(tvel.x, 0.0, tvel.z) * lead_t * 0.55
	var ground_y: float = _sample_ground_y(pred.x, pred.z, fallback_pos.y)
	# Aim directly at gliding altitude if airborne; otherwise snap cleanly to ground.
	if (fallback_pos.y - ground_y) > BOULDER_GLIDE_HEIGHT_M:
		pred.y = fallback_pos.y
	else:
		pred.y = ground_y
	return pred


func _get_hand_release_pos() -> Vector3:
	if _skeleton != null and is_instance_valid(_skeleton) and _right_hand_bone >= 0 and _skeleton.is_inside_tree():
		var pose: Transform3D = _skeleton.get_bone_global_pose(_right_hand_bone)
		return _skeleton.global_transform * pose.origin
	return get_world_pos() + BOULDER_RELEASE_OFFSET.rotated(Vector3.UP, rotation.y)


# ---------------------------------------------------------------------------
# Visuals, Slime Style Shaders & Atmospheric Lighting
# ---------------------------------------------------------------------------

func _build_visuals() -> void:
	if visual_root != null and is_instance_valid(visual_root):
		return

	var vroot := Node3D.new()
	vroot.name = "VisualRoot"
	add_child(vroot)
	set_visual_root(vroot)

	var wp_node := Node3D.new()
	wp_node.name = "ChestCoreWeakpoint"
	wp_node.position = Vector3(0.0, approx_height_m * WEAKPOINT_STANDING_RATIO, -1.6)
	add_child(wp_node)
	set_weakpoint_node(wp_node)

	if ResourceLoader.exists(MODEL_PATH):
		var packed: PackedScene = load(MODEL_PATH) as PackedScene
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst is Node3D:
				_model_root = inst as Node3D
				_model_root.name = "AetherColossusModel"
				var scale_f: float = _compute_model_scale(_model_root, TARGET_HEIGHT_M)
				_model_root.scale = Vector3.ONE * scale_f
				# Mixamo rig faces +Z; flip PI so front chest core faces -Z toward target.
				_model_root.rotation.y = PI
				vroot.add_child(_model_root)
				_model_base_y = _model_root.position.y
				_anim_player = _model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
				_skeleton = _model_root.find_child("Skeleton3D", true, false) as Skeleton3D
				if _skeleton != null:
					_right_hand_bone = _skeleton.find_bone("mixamorig_RightHand")
				_apply_colossus_slime_style(_model_root)

	var core_light := OmniLight3D.new()
	core_light.name = "AetherCoreLight"
	core_light.light_color = CYAN_LIGHT_COLOR
	core_light.light_energy = CORE_LIGHT_ENERGY_P1
	core_light.omni_range = CORE_LIGHT_RANGE_P1
	core_light.omni_attenuation = 1.15
	core_light.shadow_enabled = false
	core_light.distance_fade_enabled = true
	core_light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	core_light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	_core_light_base_y = approx_height_m * WEAKPOINT_STANDING_RATIO
	core_light.position = Vector3(0.0, _core_light_base_y, -2.4)
	vroot.add_child(core_light)
	_core_light = core_light


func _apply_colossus_slime_style(model: Node3D) -> void:
	# Convert body seams via SlimeMat (avoiding glTF packed metallic-roughness R channel).
	SlimeMat.apply_to_glb(model, {
		"preset": "boss",
		"albedo_tex": BODY_ALBEDO_PATH,
		"emissive_tex": BODY_EMISSIVE_PATH,
		"use_emissive_map": true,
		"use_metallic_map": false,
		"gloss": 0.24,
		"base_color": Color.WHITE,
		"emissive_tint": CYAN_SEAM_COLOR,
		"emissive_strength": 1.85,
		"emissive_cover": 0.55,
		"rim_color": CYAN_RIM_P1,
		"rim_intensity": 0.34,
		"self_glow": 0.20,
		"cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
	})

	# Shade chest crystal core (Mat_Colossus_Core, surface 1) with f1_crystal_cartoon.gdshader
	# with base_blend_h = 0.0 so the core stays pure luminous crystal with zero stone blending.
	var colossus_mesh: MeshInstance3D = model.find_child("AetherColossus", true, false) as MeshInstance3D
	if colossus_mesh != null and colossus_mesh.mesh != null:
		var s0_mat: Material = colossus_mesh.get_surface_override_material(0)
		if s0_mat is ShaderMaterial:
			_body_mat = s0_mat as ShaderMaterial
			_body_mat.next_pass = null
		for si: int in range(colossus_mesh.mesh.get_surface_count()):
			var sname: String = ""
			if colossus_mesh.mesh is ArrayMesh:
				sname = (colossus_mesh.mesh as ArrayMesh).surface_get_name(si)
			if sname == "Mat_Colossus_Core" or (si == 1 and colossus_mesh.mesh.get_surface_count() > 1):
				_core_crystal_mat = BiomeMaterials.make_crystal_material(CYAN_CORE_CRYSTAL, 2.15)
				_core_crystal_mat.set_shader_parameter("base_blend_h", 0.0)
				_core_crystal_mat.next_pass = null
				colossus_mesh.set_surface_override_material(si, _core_crystal_mat)


func _instantiate_boulder_node(world_pos: Vector3) -> Node3D:
	var wrapper := Node3D.new()
	wrapper.name = "ColossusBoulder"
	wrapper.position = world_pos

	var scene: PackedScene = _get_boulder_scene()
	if scene != null:
		var inst: Node = scene.instantiate()
		if inst is Node3D:
			var b_root := inst as Node3D
			b_root.scale = Vector3.ONE * BOULDER_SCALE
			SlimeMat.apply_to_glb(b_root, {
				"preset": "stone_prop",
				"albedo_tex": BOULDER_ALBEDO_PATH,
				"emissive_tex": BOULDER_EMISSIVE_PATH,
				"use_emissive_map": true,
				"use_metallic_map": false,
				"gloss": 0.0,
				"base_color": Color.WHITE,
				"emissive_tint": CYAN_SEAM_COLOR,
				"emissive_strength": 1.9,
				"emissive_cover": 0.65,
				"rim_color": CYAN_RIM_P1,
				"rim_intensity": 0.42,
			})
			var shard_crystal: ShaderMaterial = BiomeMaterials.make_crystal_material(CYAN_CORE_CRYSTAL, 2.2)
			shard_crystal.set_shader_parameter("base_blend_h", 0.0)
			shard_crystal.next_pass = null
			_apply_shard_crystal_recursive(b_root, shard_crystal)
			wrapper.add_child(b_root)

	var glow := OmniLight3D.new()
	glow.name = "BoulderGlow"
	glow.light_color = CYAN_LIGHT_COLOR
	glow.light_energy = BOULDER_LIGHT_ENERGY
	glow.omni_range = BOULDER_LIGHT_RANGE
	glow.shadow_enabled = false
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	glow.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	wrapper.add_child(glow)
	return wrapper


func _apply_shard_crystal_recursive(node: Node, crystal_mat: ShaderMaterial) -> void:
	if node is MeshInstance3D and String(node.name).begins_with("Shard_"):
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si: int in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(si, crystal_mat)
	for child: Node in node.get_children():
		_apply_shard_crystal_recursive(child, crystal_mat)


func _build_shockwave_ring_visual(origin: Vector3) -> Node3D:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return null
	var host_parent: Node = get_parent()
	if host_parent == null:
		return null

	var holder := Node3D.new()
	holder.name = "ColossusShockwaveRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.88
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 12
	var mi := MeshInstance3D.new()
	mi.mesh = torus
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_mat: ShaderMaterial = BiomeMaterials.make_crystal_material(CYAN_SEAM_COLOR, 2.5 if phase >= 2 else 1.8)
	ring_mat.set_shader_parameter("base_blend_h", 0.0)
	ring_mat.next_pass = null
	mi.material_override = ring_mat
	holder.add_child(mi)
	host_parent.add_child(holder)
	holder.global_position = origin + Vector3(0.0, 0.35, 0.0)
	holder.scale = Vector3(0.9, 1.0, 0.9)
	return holder


func _apply_phase_visuals(cur_phase: int) -> void:
	var is_p2: bool = cur_phase >= 2
	if _body_mat != null:
		_body_mat.set_shader_parameter("emissive_tint", CYAN_RIM_P2 if is_p2 else CYAN_SEAM_COLOR)
		_body_mat.set_shader_parameter("emissive_strength", 2.95 if is_p2 else 1.85)
		_body_mat.set_shader_parameter("emissive_cover", 0.90 if is_p2 else 0.55)
		_body_mat.set_shader_parameter("rim_color", CYAN_RIM_P2 if is_p2 else CYAN_RIM_P1)
		_body_mat.set_shader_parameter("rim_intensity", 0.85 if is_p2 else 0.34)
	if _core_crystal_mat != null:
		_core_crystal_mat.set_shader_parameter("energy", 3.2 if is_p2 else 2.15)
	if _core_light != null and is_instance_valid(_core_light):
		_core_light.light_energy = CORE_LIGHT_ENERGY_P2 if is_p2 else CORE_LIGHT_ENERGY_P1
		_core_light.omni_range = CORE_LIGHT_RANGE_P2 if is_p2 else CORE_LIGHT_RANGE_P1
	_restore_phase_rim_signal()


func _restore_phase_rim_signal() -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	if phase >= 2 and state != "windup" and state != "kneel" and state != "parry_stun" and state != "dead":
		SlimeMat.set_signal(visual_root, 0.55, CYAN_RIM_P2)


func _tick_colossus_visuals(dt: float) -> void:
	var blend: float = minf(1.0, dt * 6.0)
	if _model_root != null and is_instance_valid(_model_root):
		var target_y: float = _model_base_y
		if state == "kneel":
			target_y = _model_base_y - KNEEL_VISUAL_DROP_M
		_model_root.position.y = lerpf(_model_root.position.y, target_y, blend)

	if _core_light != null and is_instance_valid(_core_light):
		var target_light_y: float = WEAKPOINT_KNEEL_Y_M if state == "kneel" else _core_light_base_y
		_core_light.position.y = lerpf(_core_light.position.y, target_light_y, blend)
		var base_energy: float = CORE_LIGHT_ENERGY_P2 if phase >= 2 else CORE_LIGHT_ENERGY_P1
		var pulse_amp: float = 0.38 if (state == "kneel" or phase >= 2) else 0.16
		var pulse_spd: float = 4.5 if state == "kneel" else (3.0 if phase >= 2 else 1.6)
		_core_light.light_energy = base_energy + sin(_pulse_time * pulse_spd) * pulse_amp

	if _core_crystal_mat != null:
		var base_e: float = 3.2 if phase >= 2 else 2.15
		if state == "kneel":
			base_e += 0.9 + 0.45 * sin(_pulse_time * 5.0)
		_core_crystal_mat.set_shader_parameter("energy", base_e)


func _play_anim(anim_name: String, should_loop: bool) -> void:
	if _anim_player == null or not is_instance_valid(_anim_player):
		return
	if not _anim_player.has_animation(anim_name):
		return
	var anim: Animation = _anim_player.get_animation(anim_name)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE
	if _anim_player.current_animation != anim_name or not _anim_player.is_playing():
		_anim_player.play(anim_name, 0.18)


func _compute_model_scale(model: Node3D, desired_h: float) -> float:
	var mi: MeshInstance3D = model.find_child("AetherColossus", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		var h: float = mi.mesh.get_aabb().size.y
		if h > 0.1:
			return desired_h / h
	return desired_h / SOURCE_MODEL_HEIGHT_M


func _get_boulder_scene() -> PackedScene:
	if not _boulder_scene_checked:
		_boulder_scene_checked = true
		if ResourceLoader.exists(BOULDER_MODEL_PATH):
			_boulder_scene = load(BOULDER_MODEL_PATH) as PackedScene
	return _boulder_scene


func _auto_find_light_manager() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var root: Node = get_tree().current_scene
	if root == null:
		root = get_tree().root
	if root != null:
		var found: Node = root.find_child("LightBudgetManager", true, false)
		if found != null:
			_light_mgr = found


func _register_core_light() -> void:
	if _light_registered or _core_light == null or not is_instance_valid(_core_light):
		return
	if _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("register_light"):
		_light_mgr.call("register_light", _core_light, CORE_LIGHT_PRIORITY, false)
		_light_registered = true


func _unregister_core_light() -> void:
	if not _light_registered:
		return
	if _core_light != null and is_instance_valid(_core_light):
		if _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("unregister_light"):
			_light_mgr.call("unregister_light", _core_light)
	_light_registered = false


func _clear_projectiles_and_waves() -> void:
	for entry in _active_boulders:
		var b_light: OmniLight3D = entry.get("light", null) as OmniLight3D
		if b_light != null and is_instance_valid(b_light) and _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("unregister_light"):
			_light_mgr.call("unregister_light", b_light)
		var b_node: Node3D = entry.get("node", null) as Node3D
		if b_node != null and is_instance_valid(b_node):
			b_node.queue_free()
	_active_boulders.clear()

	for wave in _active_shockwaves:
		var r_node: Node3D = wave.get("node", null) as Node3D
		if r_node != null and is_instance_valid(r_node):
			r_node.queue_free()
	_active_shockwaves.clear()


func _get_forward_xz() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y)).normalized()


func _sample_ground_y(x: float, z: float, fallback_y: float) -> float:
	if _world_gen != null:
		return _world_gen.sample_height(x, z)
	return fallback_y


static func _build_loot_table() -> Array[Dictionary]:
	return [
		{"item_id": "colossus_heartstone", "min": 1, "max": 1, "chance": 1.0},
		{"item_id": "trophy_aether_colossus", "min": 1, "max": 1, "chance": 1.0},
		{"item_id": "copper_ore", "min": 12, "max": 18, "chance": 1.0},
		{"item_id": "aether_shard", "min": 5, "max": 8, "chance": 1.0},
	]
