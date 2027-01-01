class_name GiantMonsterBase
extends CharacterBody3D

## Base class for all oversized giants and bosses in Abyssal Vale.
## Host-authoritative, strictly typed, and headless-safe.
##
## Core combat loop ("weak human vs oversized giant"):
## - Co-op scaling across 1..8 players (HP +40%/extra, poise +25%/extra).
## - Per-peer threat table choosing highest-threat living target inside leash.
## - Receiving damage builds poise; filling max_poise forces "kneel" (3.8 s) where
##   the head/core weakpoint drops to melee height and takes 2.0x weakpoint damage.
## - parry_stun cleanly interrupts windup/active attacks and enables 2.0x counters.
## - Uses exact Abyss Venture Slime Style (SlimeMat feedback, zero outlines).

signal damaged(amount: float, is_weakpoint: bool, hp_left: float)
signal kneeled()
signal stunned()
signal phase_changed(phase: int)
signal died(monster: GiantMonsterBase, loot_list: Array[Dictionary], pos: Vector3)
signal attack_strike(origin: Vector3, radius: float, damage: float, poise_dmg: float, parryable: bool)
signal state_changed(old_state: String, new_state: String)
signal telegraph_emitted(pos: Vector3, radius: float, duration_s: float, color: Color)

const VALID_STATES: Array[String] = [
	"patrol",
	"flee",
	"chase",
	"windup",
	"active",
	"recovery",
	"kneel",
	"parry_stun",
	"dead",
]

const DEFAULT_KNEEL_DURATION_S: float = 3.8
const DEFAULT_PARRY_STUN_S: float = 2.0
const FLEE_PANIC_DURATION_S: float = 6.0
const FLEE_SPEED_MULT: float = 1.25
const FLEE_HYSTERESIS_MULT: float = 1.45
const WEAKPOINT_DAMAGE_MULT: float = 2.0
const PARRY_COUNTER_MULT: float = 2.0
const COOP_HP_PER_PLAYER: float = 0.40
const COOP_POISE_PER_PLAYER: float = 0.25
const MAX_COOP_PLAYERS: int = Contracts.MAX_PLAYERS
const GRAVITY_FORCE: float = 28.0
const POISE_DECAY_DELAY_S: float = 5.5
const POISE_DECAY_FRAC_PER_S: float = 0.08
const HIT_FLASH_DURATION_S: float = 0.14
const MONSTER_COLLISION_LAYER: int = 4
const MONSTER_COLLISION_MASK: int = 1
const DEFAULT_TELEGRAPH_COLOR: Color = Color(1.0, 0.36, 0.12, 1.0)
const STAGGER_GLOW_KNEEL: float = 0.06
const STAGGER_GLOW_PARRY: float = 0.06
const WINDUP_SIGNAL_STRENGTH: float = 0.65
const _SURFACE_TELEGRAPH_PATH: String = "res://scripts/vfx/surface_telegraph.gd"

static var _telegraph_checked: bool = false
static var _telegraph_script: Script = null

# --- Identity & Stats ---
@export var monster_id: String = "giant_monster"
@export var display_name: String = "Giant Monster"
@export var biome_id: int = Contracts.BiomeId.HOLLOWS
@export var approx_height_m: float = 6.0
@export var max_hp: float = 280.0
@export var current_hp: float = 280.0
@export var max_poise: float = 110.0
@export var current_poise: float = 0.0
@export var move_speed: float = 4.2
@export var turn_speed: float = 4.5
@export var aggro_radius: float = 28.0
@export var leash_radius: float = 75.0
@export var attack_damage: float = 24.0
@export var attack_poise_damage: float = 22.0
@export var attack_range_m: float = 5.5
@export var attack_radius_m: float = 5.0
@export var attack_windup_s: float = 0.95
@export var attack_active_s: float = 0.22
@export var attack_recovery_s: float = 1.05
@export var attack_parryable: bool = true
@export var attack_cooldown_s: float = 1.1
@export var kneel_duration_s: float = DEFAULT_KNEEL_DURATION_S
@export var is_boss: bool = false
@export var is_passive_until_hit: bool = false
@export var is_skittish_prey: bool = false
@export var flee_radius_m: float = 14.0
@export var is_flying: bool = false
@export var flight_hover_min_m: float = 6.0
@export var flight_hover_max_m: float = 16.0
@export var body_radius_m: float = 1.6
@export var weakpoint_height_ratio: float = 0.78
@export var weakpoint_kneel_height_m: float = 1.45
@export var weakpoint_radius_m: float = 1.6
@export var loot_table: Array[Dictionary] = []
@export var auto_physics_process: bool = true
@export var host_authoritative: bool = true

# --- Live Runtime State ---
var state: String = "patrol"
var state_time: float = 0.0
var phase: int = 1
var home_pos: Vector3 = Vector3.ZERO
var spawn_chunk: Vector2i = Vector2i.ZERO
var has_spawn_chunk: bool = false
var scaled_player_count: int = 1
var base_max_hp: float = 280.0
var base_max_poise: float = 110.0
var is_dead: bool = false
var provoked: bool = false
var threat_table: Dictionary = {} # peer_id: int -> float
var current_target_peer_id: int = -1
var entity_uid: String = ""

var visual_root: Node3D = null
var weakpoint_node: Node3D = null

var active_attack_name: String = "slam"
var active_attack_parryable: bool = true
var active_attack_damage: float = 0.0
var active_attack_poise: float = 0.0
var active_attack_radius: float = 5.0
var active_attack_origin: Vector3 = Vector3.ZERO
var pending_strike_emitted: bool = false
var last_telegraph: Dictionary = {}

# --- Internal Tracking ---
var _hit_flash_timer: float = 0.0
var _poise_decay_delay: float = 0.0
var _stun_duration_s: float = DEFAULT_PARRY_STUN_S
var _active_kneel_duration_s: float = DEFAULT_KNEEL_DURATION_S
var _attack_cooldown_timer: float = 0.0
var _patrol_target: Vector3 = Vector3.ZERO
var _patrol_wait_s: float = 0.0
var _flee_panic_timer: float = 0.0
var _flee_from_pos: Vector3 = Vector3.ZERO
var _home_captured: bool = false
var _scaling_captured: bool = false
var _base_stats_explicit: bool = false
var _visual_base_y: float = 0.0
var _visual_base_rot_x: float = 0.0
var _weakpoint_shape_idx: int = -1
var _registered_targets: Dictionary = {} # peer_id: int -> Node3D
var _world_gen: WorldGen = null
var _death_emitted: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	collision_layer = MONSTER_COLLISION_LAYER
	collision_mask = MONSTER_COLLISION_MASK
	floor_max_angle = deg_to_rad(50.0)
	_rng.randomize()


func _ready() -> void:
	add_to_group(Contracts.GRP_GIANT)
	if is_boss:
		add_to_group(Contracts.GRP_BOSS)
	if not _home_captured:
		home_pos = get_world_pos()
		_patrol_target = home_pos
		_home_captured = true
	if not _scaling_captured:
		base_max_hp = maxf(1.0, max_hp)
		base_max_poise = maxf(1.0, max_poise)
		_scaling_captured = true
	if entity_uid.is_empty():
		entity_uid = "%s_%d" % [monster_id, get_instance_id()]
	if visual_root != null:
		_visual_base_y = visual_root.position.y
		_visual_base_rot_x = visual_root.rotation.x
	current_hp = clampf(current_hp, 0.0, max_hp)
	_sync_weakpoint_pose()


func _physics_process(delta: float) -> void:
	if not auto_physics_process:
		return
	if not host_authoritative:
		_tick_visual_feedback(delta)
		return
	step_ai(delta)


# ---------------------------------------------------------------------------
# Public Configuration & Helpers
# ---------------------------------------------------------------------------

func get_world_pos() -> Vector3:
	return global_position if is_inside_tree() else position


func set_world_pos(pos: Vector3) -> void:
	if is_inside_tree():
		global_position = pos
	else:
		position = pos


func set_home_pos(pos: Vector3) -> void:
	home_pos = pos
	_patrol_target = pos
	_home_captured = true


func set_world_gen(world_gen: WorldGen) -> void:
	_world_gen = world_gen


func set_is_boss(flag: bool) -> void:
	is_boss = flag
	if is_inside_tree():
		if is_boss:
			add_to_group(Contracts.GRP_BOSS)
		elif is_in_group(Contracts.GRP_BOSS):
			remove_from_group(Contracts.GRP_BOSS)


func set_base_stats(hp_val: float, poise_val: float) -> void:
	var prev_max_hp: float = maxf(1.0, max_hp)
	var was_full: bool = current_hp >= prev_max_hp - 0.01
	var hp_ratio: float = clampf(current_hp / prev_max_hp, 0.0, 1.0)
	base_max_hp = maxf(1.0, hp_val)
	base_max_poise = maxf(1.0, poise_val)
	max_hp = base_max_hp
	max_poise = base_max_poise
	if not is_dead:
		current_hp = max_hp if was_full else clampf(max_hp * hp_ratio, 1.0, max_hp)
	current_poise = clampf(current_poise, 0.0, max_poise)
	_scaling_captured = true
	_base_stats_explicit = true
	apply_coop_scaling(scaled_player_count)


func set_visual_root(node: Node3D) -> void:
	visual_root = node
	if visual_root != null:
		_visual_base_y = visual_root.position.y
		_visual_base_rot_x = visual_root.rotation.x


func set_weakpoint_node(node: Node3D) -> void:
	weakpoint_node = node
	if weakpoint_node != null:
		weakpoint_node.set_meta("weakpoint", true)
		if is_inside_tree():
			weakpoint_node.add_to_group(&"weakpoint")
	_sync_weakpoint_pose()


func set_weakpoint_shape_idx(shape_idx: int) -> void:
	_weakpoint_shape_idx = shape_idx
	set_meta("weakpoint_shape_idx", shape_idx)


func is_weakpoint_shape(shape_idx: int) -> bool:
	return _weakpoint_shape_idx >= 0 and shape_idx == _weakpoint_shape_idx


func is_weakpoint_exposed() -> bool:
	return state == "kneel"


func is_parry_stunned() -> bool:
	return state == "parry_stun"


func is_staggered() -> bool:
	return state == "kneel" or state == "parry_stun"


func get_is_fleeing() -> bool:
	return state == "flee"


func get_weakpoint_local_y() -> float:
	if state == "kneel":
		return minf(weakpoint_kneel_height_m, maxf(0.8, approx_height_m * 0.45))
	return maxf(1.0, approx_height_m * clampf(weakpoint_height_ratio, 0.2, 1.0))


func get_weakpoint_world_pos() -> Vector3:
	if weakpoint_node != null and is_instance_valid(weakpoint_node):
		return weakpoint_node.global_position if weakpoint_node.is_inside_tree() else (get_world_pos() + weakpoint_node.position)
	return get_world_pos() + Vector3(0.0, get_weakpoint_local_y(), 0.0)


func setup_collision(
	radius_override: float = -1.0,
	height_override: float = -1.0,
	include_weakpoint_shape: bool = true
) -> void:
	for child in get_children():
		if child is CollisionShape3D:
			return
	var r: float = radius_override if radius_override > 0.0 else maxf(0.45, body_radius_m)
	var h: float = height_override if height_override > 0.0 else maxf(1.4, approx_height_m)

	var body_col := CollisionShape3D.new()
	body_col.name = "BodyCollision"
	var cap := CapsuleShape3D.new()
	cap.radius = r
	cap.height = maxf(r * 2.0 + 0.1, h)
	body_col.shape = cap
	body_col.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(body_col)

	if include_weakpoint_shape:
		var wp_col := CollisionShape3D.new()
		wp_col.name = "WeakpointCollision"
		var sph := SphereShape3D.new()
		sph.radius = maxf(0.5, weakpoint_radius_m)
		wp_col.shape = sph
		wp_col.position = Vector3(0.0, get_weakpoint_local_y(), 0.0)
		wp_col.set_meta("weakpoint", true)
		add_child(wp_col)
		set_weakpoint_shape_idx(1)


func ensure_contact_shadow(radius_override: float = -1.0, strength: float = 0.48) -> MeshInstance3D:
	var existing: Node = get_node_or_null("ContactShadow")
	if existing is MeshInstance3D:
		return existing as MeshInstance3D
	var r: float = radius_override if radius_override > 0.0 else maxf(0.75, body_radius_m * 1.45)
	var shadow_tint := Color(0.045, 0.065, 0.145, 1.0)
	if biome_id == Contracts.BiomeId.GILDED:
		shadow_tint = Color(0.11, 0.075, 0.055, 1.0)
	var mi: MeshInstance3D = SlimeMat.make_contact_shadow(r, strength, shadow_tint)
	add_child(mi)
	return mi


## Co-op scaling across 1..8 players:
## HP *= (1 + 0.40 * (n - 1)), poise *= (1 + 0.25 * (n - 1)).
func apply_coop_scaling(player_count: int) -> void:
	if not _scaling_captured:
		base_max_hp = maxf(1.0, max_hp)
		base_max_poise = maxf(1.0, max_poise)
		_scaling_captured = true
	elif scaled_player_count == 1 and not _base_stats_explicit:
		if not is_equal_approx(max_hp, base_max_hp):
			base_max_hp = maxf(1.0, max_hp)
		if not is_equal_approx(max_poise, base_max_poise):
			base_max_poise = maxf(1.0, max_poise)

	var prev_max_hp: float = maxf(1.0, max_hp)
	var was_full: bool = current_hp >= prev_max_hp - 0.01
	var hp_ratio: float = clampf(current_hp / prev_max_hp, 0.0, 1.0)

	var n: int = clampi(player_count, 1, MAX_COOP_PLAYERS)
	scaled_player_count = n
	var hp_mult: float = 1.0 + COOP_HP_PER_PLAYER * float(n - 1)
	var poise_mult: float = 1.0 + COOP_POISE_PER_PLAYER * float(n - 1)

	max_hp = base_max_hp * hp_mult
	max_poise = base_max_poise * poise_mult
	if not is_dead:
		current_hp = max_hp if was_full else clampf(max_hp * hp_ratio, 1.0, max_hp)
	current_poise = clampf(current_poise, 0.0, max_poise)


# ---------------------------------------------------------------------------
# Threat Table & Target Selection
# ---------------------------------------------------------------------------

func register_target_node(peer_id: int, node: Node3D) -> void:
	if peer_id <= 0 or node == null:
		return
	_registered_targets[peer_id] = node


func unregister_target_node(peer_id: int) -> void:
	_registered_targets.erase(peer_id)
	threat_table.erase(peer_id)


func add_threat(peer_id: int, amount: float) -> void:
	if is_dead or state == "dead" or peer_id <= 0 or not is_finite(amount) or amount <= 0.0:
		return
	var prev: float = float(threat_table.get(peer_id, 0.0))
	threat_table[peer_id] = prev + amount
	provoked = true


func get_threat(peer_id: int) -> float:
	return float(threat_table.get(peer_id, 0.0))


func clear_threat(peer_id: int = -1) -> void:
	if peer_id < 0:
		threat_table.clear()
		current_target_peer_id = -1
	else:
		threat_table.erase(peer_id)
		if current_target_peer_id == peer_id:
			current_target_peer_id = -1


func get_highest_threat_peer_id() -> int:
	var targets: Dictionary = _collect_target_nodes()
	if targets.is_empty():
		# Pure headless / synthetic threat-table fallback when no player nodes exist yet.
		var best_peer: int = -1
		var best_val: float = 0.0
		for pid_var in threat_table.keys():
			var pid: int = int(pid_var)
			var val: float = float(threat_table[pid_var])
			if val > best_val or (is_equal_approx(val, best_val) and best_peer > 0 and pid < best_peer):
				best_val = val
				best_peer = pid
		return best_peer

	var anchor: Vector3 = home_pos if _home_captured else get_world_pos()
	var leash_sq: float = leash_radius * leash_radius
	var best_peer_live: int = -1
	var best_val_live: float = 0.0

	for pid_var in threat_table.keys():
		var pid: int = int(pid_var)
		var val: float = float(threat_table[pid_var])
		if val <= 0.0:
			continue
		var node: Node3D = targets.get(pid, null) as Node3D
		if node == null or not _is_target_alive(node):
			continue
		var tpos: Vector3 = node.global_position if node.is_inside_tree() else node.position
		if _dist_xz_sq(tpos, anchor) > leash_sq:
			continue
		if val > best_val_live or (is_equal_approx(val, best_val_live) and best_peer_live > 0 and pid < best_peer_live):
			best_val_live = val
			best_peer_live = pid

	return best_peer_live


func get_current_target_node() -> Node3D:
	var targets: Dictionary = _collect_target_nodes()
	if targets.is_empty():
		return null
	var pid: int = get_highest_threat_peer_id()
	if pid > 0 and targets.has(pid):
		var chosen: Node3D = targets[pid] as Node3D
		if chosen != null and _is_target_alive(chosen):
			current_target_peer_id = pid
			return chosen

	if is_passive_until_hit and not provoked:
		current_target_peer_id = -1
		return null

	var my_pos: Vector3 = get_world_pos()
	var anchor: Vector3 = home_pos if _home_captured else my_pos
	var aggro_sq: float = aggro_radius * aggro_radius
	var leash_sq: float = leash_radius * leash_radius
	var nearest: Node3D = null
	var nearest_pid: int = -1
	var nearest_sq: float = INF

	for pid_var in targets.keys():
		var candidate_pid: int = int(pid_var)
		var node: Node3D = targets[pid_var] as Node3D
		if node == null or not _is_target_alive(node):
			continue
		var tpos: Vector3 = node.global_position if node.is_inside_tree() else node.position
		if _dist_xz_sq(tpos, anchor) > leash_sq:
			continue
		var d_sq: float = _dist_xz_sq(tpos, my_pos)
		if d_sq <= aggro_sq and d_sq < nearest_sq:
			nearest_sq = d_sq
			nearest = node
			nearest_pid = candidate_pid

	current_target_peer_id = nearest_pid
	if nearest_pid > 0:
		threat_table[nearest_pid] = maxf(float(threat_table.get(nearest_pid, 0.0)), 1.0)
	return nearest


# ---------------------------------------------------------------------------
# Combat: Damage, Poise Break / Kneel, Parry Stun, Phase, Death
# ---------------------------------------------------------------------------

## Alias for MeleeCombat / BowCombat callers.
func apply_hit(packet: Dictionary) -> Dictionary:
	return apply_damage(packet)


## Alias for generic damage callers.
func receive_hit(packet: Dictionary) -> Dictionary:
	return apply_damage(packet)


func apply_damage(packet: Dictionary) -> Dictionary:
	if is_dead or state == "dead":
		return {
			"applied": 0.0,
			"raw_amount": 0.0,
			"multiplier": 0.0,
			"is_weakpoint": false,
			"weakpoint": false,
			"is_parry_counter": false,
			"poise_applied": 0.0,
			"current_poise": current_poise,
			"kneeled": false,
			"dead": true,
			"hp_left": 0.0,
			"loot": [],
		}

	var raw_dmg: float = maxf(0.0, float(packet.get("amount", 0.0)))
	var raw_poise: float = maxf(0.0, float(packet.get("poise", 0.0)))
	var source_id: int = int(packet.get("source_id", 0))
	var pre_multiplied: bool = bool(packet.get("pre_multiplied", false))

	var hit_pos_wp: bool = false
	var hit_pos_var: Variant = packet.get("hit_pos", null)
	if hit_pos_var is Vector3:
		var hp_vec: Vector3 = hit_pos_var as Vector3
		if hp_vec.is_finite():
			hit_pos_wp = _is_hit_pos_in_weakpoint(hp_vec)

	var is_wp: bool = bool(packet.get("weakpoint", false)) or state == "kneel" or hit_pos_wp
	var is_counter: bool = bool(packet.get("is_parry_counter", false)) or (state == "parry_stun")

	var dmg_mult: float = 1.0
	if not pre_multiplied:
		if is_wp:
			dmg_mult *= WEAKPOINT_DAMAGE_MULT
		if is_counter:
			dmg_mult *= PARRY_COUNTER_MULT

	var final_dmg: float = raw_dmg * dmg_mult
	current_hp = maxf(0.0, current_hp - final_dmg)

	if final_dmg > 0.0 or raw_poise > 0.0:
		provoked = true
		if source_id > 0:
			add_threat(source_id, maxf(final_dmg, 1.0))
		if is_skittish_prey:
			_flee_panic_timer = FLEE_PANIC_DURATION_S
			var knock_var: Variant = packet.get("knock_dir", null)
			var src_pos: Vector3 = _get_target_pos_by_peer(source_id)
			if src_pos.is_finite():
				_flee_from_pos = src_pos
			elif knock_var is Vector3 and (knock_var as Vector3).length_squared() > 0.001:
				var kd: Vector3 = (knock_var as Vector3).normalized()
				_flee_from_pos = get_world_pos() - kd * 8.0
			else:
				_flee_from_pos = get_world_pos() + Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * -8.0

	_trigger_hit_flash()

	var did_kneel: bool = false
	var poise_applied: float = 0.0
	var dropped_loot: Array[Dictionary] = []

	if current_hp <= 0.0:
		is_dead = true
		current_hp = 0.0
		dropped_loot = _roll_loot()
		set_state("dead")
		damaged.emit(final_dmg, is_wp, 0.0)
		_emit_death(dropped_loot)
	else:
		if state != "kneel" and raw_poise > 0.0:
			poise_applied = raw_poise
			current_poise += poise_applied
			_poise_decay_delay = POISE_DECAY_DELAY_S
			if max_poise > 0.0 and current_poise >= max_poise:
				force_kneel()
				did_kneel = true
		if is_skittish_prey and not did_kneel and state != "kneel" and state != "parry_stun":
			set_state("flee")

		_on_phase_check(current_hp / maxf(1.0, max_hp))
		damaged.emit(final_dmg, is_wp, current_hp)

	return {
		"applied": final_dmg,
		"raw_amount": raw_dmg,
		"multiplier": dmg_mult,
		"is_weakpoint": is_wp,
		"weakpoint": is_wp,
		"is_parry_counter": is_counter,
		"poise_applied": poise_applied,
		"current_poise": current_poise,
		"kneeled": did_kneel,
		"dead": is_dead,
		"hp_left": current_hp,
		"loot": dropped_loot,
	}


func force_kneel(duration_override_s: float = -1.0) -> bool:
	if is_dead or state == "dead":
		return false
	_active_kneel_duration_s = duration_override_s if duration_override_s > 0.0 else kneel_duration_s
	current_poise = 0.0
	_cancel_pending_attack()
	set_state("kneel")
	kneeled.emit()
	return true


func stun_from_parry(duration_s: float = DEFAULT_PARRY_STUN_S) -> bool:
	if is_dead or state == "dead":
		return false
	_stun_duration_s = maxf(0.1, duration_s)
	_cancel_pending_attack()
	set_state("parry_stun")
	stunned.emit()
	return true


func set_phase(new_phase: int) -> void:
	if new_phase == phase or new_phase < 1:
		return
	phase = new_phase
	phase_changed.emit(phase)


func set_state(new_state: String) -> void:
	if not VALID_STATES.has(new_state):
		push_warning("GiantMonsterBase: ignoring invalid state '%s'" % new_state)
		return
	if state == "dead" and new_state != "dead":
		return
	if state == new_state and new_state != "windup":
		return
	var old_state: String = state
	state = new_state
	state_time = 0.0
	_sync_weakpoint_pose()
	_sync_state_visuals()
	_on_enter_state(old_state, new_state)
	state_changed.emit(old_state, new_state)


func emit_telegraph(
	pos: Vector3,
	radius: float,
	duration_s: float,
	color: Color = DEFAULT_TELEGRAPH_COLOR
) -> Node3D:
	var safe_radius: float = maxf(0.25, radius)
	var safe_dur: float = maxf(0.05, duration_s)
	last_telegraph = {
		"pos": pos,
		"radius": safe_radius,
		"duration_s": safe_dur,
		"color": color,
	}
	telegraph_emitted.emit(pos, safe_radius, safe_dur, color)

	if DisplayServer.get_name() == "headless":
		return null
	if not is_inside_tree():
		return null
	var host_parent: Node = get_parent()
	if host_parent == null:
		return null

	var telegraph_cls: Script = _get_surface_telegraph_script()
	if telegraph_cls == null:
		return null
	if not telegraph_cls.has_method("spawn_circle"):
		return null
	var spawned: Variant = telegraph_cls.call("spawn_circle", host_parent, pos, safe_radius, safe_dur, color)
	if spawned is Node3D:
		return spawned as Node3D
	return null


# ---------------------------------------------------------------------------
# AI State Machine Step
# ---------------------------------------------------------------------------

func step_ai(delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	state_time += dt
	_tick_visual_feedback(dt)
	_tick_timers(dt)

	if is_dead or state == "dead":
		velocity = Vector3.ZERO
		return

	_on_tick_custom(dt)

	match state:
		"patrol":
			_step_patrol(dt)
		"flee":
			_step_flee(dt)
		"chase":
			_step_chase(dt)
		"windup":
			_step_windup(dt)
		"active":
			_step_active(dt)
		"recovery":
			_step_recovery(dt)
		"kneel":
			_step_kneel(dt)
		"parry_stun":
			_step_parry_stun(dt)
		_:
			set_state("patrol")

	if not is_flying:
		if is_inside_tree() and is_on_floor():
			if velocity.y < 0.0:
				velocity.y = 0.0
		else:
			velocity.y -= GRAVITY_FORCE * dt

	if is_inside_tree() and get_world_3d() != null:
		move_and_slide()
	else:
		position += velocity * dt
		velocity.y = 0.0


func _step_patrol(dt: float) -> void:
	if is_skittish_prey:
		var threat: Node3D = _find_nearest_living_target_in_radius(flee_radius_m)
		if threat != null:
			_flee_from_pos = threat.global_position if threat.is_inside_tree() else threat.position
			_flee_panic_timer = maxf(_flee_panic_timer, 2.2)
			set_state("flee")
			_step_flee(dt)
			return
		if _flee_panic_timer > 0.0:
			set_state("flee")
			_step_flee(dt)
			return
	else:
		var target: Node3D = get_current_target_node()
		if target != null:
			set_state("chase")
			return

	var anchor: Vector3 = home_pos if _home_captured else get_world_pos()
	var my_pos: Vector3 = get_world_pos()
	var to_goal: Vector3 = _patrol_target - my_pos
	to_goal.y = 0.0

	if to_goal.length_squared() <= 2.25 or _patrol_wait_s > 0.0:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 8.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 8.0))
		if _patrol_wait_s > 0.0:
			_patrol_wait_s = maxf(0.0, _patrol_wait_s - dt)
		else:
			var wander_r: float = clampf(leash_radius * 0.25, 4.0, 18.0)
			var ang: float = _rng.randf() * TAU
			var dist: float = _rng.randf_range(3.0, wander_r)
			_patrol_target = anchor + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
			_patrol_wait_s = _rng.randf_range(1.4, 3.2)
	else:
		var dir: Vector3 = to_goal.normalized()
		var patrol_spd: float = move_speed * 0.42
		velocity.x = dir.x * patrol_spd
		velocity.z = dir.z * patrol_spd
		_face_direction(dir, dt)

	_update_flight_height(my_pos, dt)


func _step_flee(dt: float) -> void:
	var my_pos: Vector3 = get_world_pos()
	var nearest: Node3D = _find_nearest_living_target_in_radius(flee_radius_m * FLEE_HYSTERESIS_MULT)
	if nearest != null:
		_flee_from_pos = nearest.global_position if nearest.is_inside_tree() else nearest.position
		_flee_panic_timer = maxf(_flee_panic_timer, 1.5)
	elif _flee_panic_timer <= 0.0:
		clear_threat()
		provoked = false
		_patrol_target = my_pos
		_patrol_wait_s = _rng.randf_range(1.2, 2.4)
		set_state("patrol")
		return

	var away := Vector3(my_pos.x - _flee_from_pos.x, 0.0, my_pos.z - _flee_from_pos.z)
	if away.length_squared() < 0.01:
		away = Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	else:
		away = away.normalized()

	# Gently curve back if approaching world edge or far outside home leash.
	var anchor: Vector3 = home_pos if _home_captured else my_pos
	var edge_limit: float = Contracts.WORLD_HALF_M - 45.0
	if absf(my_pos.x) > edge_limit or absf(my_pos.z) > edge_limit:
		var inward := Vector3(-my_pos.x, 0.0, -my_pos.z).normalized()
		away = away.lerp(inward, 0.65).normalized()
	elif _dist_xz_sq(my_pos, anchor) > leash_radius * leash_radius * 1.44:
		var tangent := Vector3(-away.z, 0.0, away.x)
		var to_home := Vector3(anchor.x - my_pos.x, 0.0, anchor.z - my_pos.z).normalized()
		if tangent.dot(to_home) < 0.0:
			tangent = -tangent
		away = (away * 0.45 + tangent * 0.55).normalized()

	var flee_spd: float = move_speed * FLEE_SPEED_MULT
	velocity.x = away.x * flee_spd
	velocity.z = away.z * flee_spd
	_face_direction(away, dt * 1.5)
	_update_flight_height(my_pos, dt)


func _step_chase(dt: float) -> void:
	if is_skittish_prey:
		set_state("flee")
		return
	var target: Node3D = get_current_target_node()
	var my_pos: Vector3 = get_world_pos()
	var anchor: Vector3 = home_pos if _home_captured else my_pos

	if target == null:
		clear_threat()
		_patrol_target = anchor
		set_state("patrol")
		return

	var target_pos: Vector3 = target.global_position if target.is_inside_tree() else target.position
	if _dist_xz_sq(my_pos, anchor) > leash_radius * leash_radius * 1.15:
		clear_threat()
		_patrol_target = anchor
		set_state("patrol")
		return

	var to_target: Vector3 = target_pos - my_pos
	var flat: Vector3 = Vector3(to_target.x, 0.0, to_target.z)
	var dist_xz: float = flat.length()

	if dist_xz > 0.05:
		_face_direction(flat / dist_xz, dt)

	if dist_xz <= attack_range_m and _attack_cooldown_timer <= 0.0:
		velocity.x = 0.0
		velocity.z = 0.0
		_on_choose_attack(target_pos, dist_xz)
		return

	var dir: Vector3 = flat / dist_xz if dist_xz > 0.05 else Vector3.ZERO
	velocity.x = dir.x * move_speed
	velocity.z = dir.z * move_speed
	_update_flight_height(my_pos, dt)


func _step_windup(dt: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 10.0))
	velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 10.0))
	var target: Node3D = get_current_target_node()
	if target != null and state_time < attack_windup_s * 0.65:
		var tpos: Vector3 = target.global_position if target.is_inside_tree() else target.position
		var flat: Vector3 = Vector3(tpos.x - get_world_pos().x, 0.0, tpos.z - get_world_pos().z)
		if flat.length_squared() > 0.01:
			_face_direction(flat.normalized(), dt * 0.65)
	if state_time >= attack_windup_s:
		set_state("active")
		if not pending_strike_emitted:
			pending_strike_emitted = true
			_on_attack_active()


func _step_active(dt: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 8.0))
	velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 8.0))
	if state_time >= attack_active_s:
		_attack_cooldown_timer = maxf(0.1, attack_cooldown_s)
		set_state("recovery")


func _step_recovery(dt: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 10.0))
	velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 10.0))
	if state_time >= attack_recovery_s:
		if is_skittish_prey:
			set_state("flee" if (_flee_panic_timer > 0.0 or _find_nearest_living_target_in_radius(flee_radius_m) != null) else "patrol")
		elif get_current_target_node() != null:
			set_state("chase")
		else:
			set_state("patrol")


func _step_kneel(dt: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 12.0))
	velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 12.0))
	if state_time >= _active_kneel_duration_s:
		current_poise = 0.0
		if is_skittish_prey:
			set_state("flee" if (_flee_panic_timer > 0.0 or _find_nearest_living_target_in_radius(flee_radius_m) != null) else "patrol")
		elif get_current_target_node() != null:
			set_state("chase")
		else:
			set_state("patrol")


func _step_parry_stun(dt: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 12.0))
	velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 12.0))
	if state_time >= _stun_duration_s:
		if is_skittish_prey:
			set_state("flee" if (_flee_panic_timer > 0.0 or _find_nearest_living_target_in_radius(flee_radius_m) != null) else "patrol")
		else:
			set_state("recovery")


# ---------------------------------------------------------------------------
# Virtual Hooks for Giant Subclasses & Bosses
# ---------------------------------------------------------------------------

func _on_enter_state(_old_state: String, _new_state: String) -> void:
	pass


func _on_choose_attack(target_pos: Vector3, _dist: float) -> void:
	var my_pos: Vector3 = get_world_pos()
	var dir: Vector3 = target_pos - my_pos
	dir.y = 0.0
	var strike_origin: Vector3 = my_pos
	if dir.length_squared() > 0.01:
		strike_origin = my_pos + dir.normalized() * minf(dir.length(), attack_range_m * 0.65)
	start_attack(
		"slam",
		strike_origin,
		attack_radius_m,
		attack_damage,
		attack_poise_damage,
		attack_windup_s,
		attack_parryable,
		DEFAULT_TELEGRAPH_COLOR
	)


func start_attack(
	atk_name: String,
	origin: Vector3,
	radius: float,
	damage: float,
	poise_dmg: float,
	windup_s: float,
	parryable: bool = true,
	telegraph_color: Color = DEFAULT_TELEGRAPH_COLOR
) -> void:
	active_attack_name = atk_name
	active_attack_origin = origin
	active_attack_radius = maxf(0.5, radius)
	active_attack_damage = maxf(0.0, damage)
	active_attack_poise = maxf(0.0, poise_dmg)
	active_attack_parryable = parryable
	attack_windup_s = maxf(0.05, windup_s)
	pending_strike_emitted = false
	emit_telegraph(origin, active_attack_radius, attack_windup_s, telegraph_color)
	set_state("windup")


func _on_attack_active() -> void:
	attack_strike.emit(
		active_attack_origin,
		active_attack_radius,
		active_attack_damage,
		active_attack_poise,
		active_attack_parryable
	)
	_apply_strike_to_targets(
		active_attack_origin,
		active_attack_radius,
		active_attack_damage,
		active_attack_poise,
		active_attack_parryable
	)


func _apply_strike_to_targets(
	origin: Vector3,
	radius: float,
	damage: float,
	poise_dmg: float,
	parryable: bool
) -> void:
	var targets: Dictionary = _collect_target_nodes()
	if targets.is_empty():
		return
	var r_sq: float = radius * radius
	var my_pos: Vector3 = get_world_pos()
	for node_var in targets.values():
		var target: Node3D = node_var as Node3D
		if target == null or not _is_target_alive(target):
			continue
		var tpos: Vector3 = target.global_position if target.is_inside_tree() else target.position
		if origin.distance_squared_to(tpos) > r_sq:
			continue
		if not target.has_method("apply_damage"):
			continue
		var knock: Vector3 = tpos - my_pos
		knock.y = 0.0
		if knock.length_squared() > 0.001:
			knock = knock.normalized()
		var pkt: Dictionary = Contracts.make_damage_packet(
			damage,
			poise_dmg,
			tpos + Vector3(0.0, 1.0, 0.0),
			knock,
			get_instance_id()
		)
		pkt["attacker"] = self
		pkt["parryable"] = parryable
		var res: Variant = target.call("apply_damage", pkt)
		if parryable and res is Dictionary and bool((res as Dictionary).get("parried", false)):
			stun_from_parry(DEFAULT_PARRY_STUN_S)
			return


func _on_phase_check(hp_ratio: float) -> void:
	if is_boss and phase == 1 and hp_ratio <= 0.50:
		set_phase(2)


func _on_tick_custom(_delta: float) -> void:
	pass


func _on_died(_loot_list: Array[Dictionary]) -> void:
	pass


func _roll_loot() -> Array[Dictionary]:
	var drops: Array[Dictionary] = []
	for entry in loot_table:
		var item_id: String = str(entry.get("item_id", ""))
		if item_id.is_empty():
			continue
		var chance: float = clampf(float(entry.get("chance", 1.0)), 0.0, 1.0)
		if chance < 1.0 and _rng.randf() > chance:
			continue
		var min_qty: int = maxi(0, int(entry.get("min", 1)))
		var max_qty: int = maxi(min_qty, int(entry.get("max", min_qty)))
		var count: int = _rng.randi_range(min_qty, max_qty)
		if count > 0:
			drops.append(Contracts.make_item_stack(item_id, count))
	return drops


# ---------------------------------------------------------------------------
# ENet State Replication
# ---------------------------------------------------------------------------

func get_net_state() -> Dictionary:
	return {
		"uid": entity_uid,
		"monster_id": monster_id,
		"pos": get_world_pos(),
		"yaw": rotation.y,
		"vel": velocity,
		"state": state,
		"state_time": state_time,
		"phase": phase,
		"hp": current_hp,
		"max_hp": max_hp,
		"poise": current_poise,
		"max_poise": max_poise,
		"target_peer": current_target_peer_id,
		"is_boss": is_boss,
		"is_dead": is_dead,
		"attack_name": active_attack_name,
	}


func apply_net_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	if d.has("uid") and d["uid"] is String:
		entity_uid = str(d["uid"])
	if d.has("pos") and d["pos"] is Vector3:
		var p: Vector3 = d["pos"] as Vector3
		if p.is_finite():
			set_world_pos(p)
	if d.has("yaw") and (d["yaw"] is float or d["yaw"] is int):
		var y: float = float(d["yaw"])
		if is_finite(y):
			rotation.y = y
	if d.has("vel") and d["vel"] is Vector3:
		var v: Vector3 = d["vel"] as Vector3
		if v.is_finite():
			velocity = v
	if d.has("max_hp"):
		var mhp: float = float(d["max_hp"])
		if is_finite(mhp) and mhp > 0.0:
			max_hp = mhp
	if d.has("hp"):
		var chp: float = float(d["hp"])
		if is_finite(chp):
			current_hp = clampf(chp, 0.0, max_hp)
	if d.has("max_poise"):
		var mps: float = float(d["max_poise"])
		if is_finite(mps) and mps > 0.0:
			max_poise = mps
	if d.has("poise"):
		var cps: float = float(d["poise"])
		if is_finite(cps):
			current_poise = clampf(cps, 0.0, max_poise)
	if d.has("target_peer"):
		current_target_peer_id = int(d["target_peer"])
	if d.has("attack_name") and d["attack_name"] is String:
		active_attack_name = str(d["attack_name"])
	if d.has("phase"):
		set_phase(int(d["phase"]))
	if d.has("is_dead"):
		is_dead = bool(d["is_dead"])
	if d.has("state") and d["state"] is String:
		var next_state: String = str(d["state"])
		if VALID_STATES.has(next_state) and next_state != state:
			var old_s: String = state
			state = next_state
			_sync_weakpoint_pose()
			_sync_state_visuals()
			state_changed.emit(old_s, state)
	if d.has("state_time"):
		var st: float = float(d["state_time"])
		if is_finite(st) and st >= 0.0:
			state_time = st


# ---------------------------------------------------------------------------
# Internal Helpers
# ---------------------------------------------------------------------------

func _emit_death(loot_list: Array[Dictionary]) -> void:
	if _death_emitted:
		return
	_death_emitted = true
	_cancel_pending_attack()
	died.emit(self, loot_list, get_world_pos())
	_on_died(loot_list)


func _cancel_pending_attack() -> void:
	pending_strike_emitted = false
	active_attack_name = ""
	if visual_root != null:
		SlimeMat.set_signal(visual_root, 0.0, DEFAULT_TELEGRAPH_COLOR)


func _trigger_hit_flash() -> void:
	_hit_flash_timer = HIT_FLASH_DURATION_S
	if visual_root != null:
		SlimeMat.set_hit_flash(visual_root, 1.0)


func _tick_visual_feedback(dt: float) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - dt)
		if visual_root != null:
			SlimeMat.set_hit_flash(visual_root, clampf(_hit_flash_timer / HIT_FLASH_DURATION_S, 0.0, 1.0))

	if visual_root != null:
		var target_y: float = _visual_base_y
		var target_rot_x: float = _visual_base_rot_x
		if state == "kneel":
			target_y = _visual_base_y - minf(1.8, approx_height_m * 0.22)
			target_rot_x = _visual_base_rot_x + 0.28
		elif state == "parry_stun":
			target_rot_x = _visual_base_rot_x - 0.16
		elif state == "dead":
			target_y = _visual_base_y - minf(1.2, approx_height_m * 0.18)
			target_rot_x = _visual_base_rot_x + 1.35
		var blend: float = minf(1.0, dt * 8.0)
		visual_root.position.y = lerpf(visual_root.position.y, target_y, blend)
		visual_root.rotation.x = lerpf(visual_root.rotation.x, target_rot_x, blend)


func _tick_timers(dt: float) -> void:
	if _attack_cooldown_timer > 0.0:
		_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - dt)
	if _flee_panic_timer > 0.0:
		_flee_panic_timer = maxf(0.0, _flee_panic_timer - dt)
	if state != "kneel" and state != "dead" and current_poise > 0.0:
		if _poise_decay_delay > 0.0:
			_poise_decay_delay = maxf(0.0, _poise_decay_delay - dt)
		else:
			current_poise = maxf(0.0, current_poise - max_poise * POISE_DECAY_FRAC_PER_S * dt)


func _sync_weakpoint_pose() -> void:
	var wp_y: float = get_weakpoint_local_y()
	if weakpoint_node != null and is_instance_valid(weakpoint_node):
		weakpoint_node.position.y = wp_y
	if _weakpoint_shape_idx >= 0:
		var wp_col: Node = get_node_or_null("WeakpointCollision")
		if wp_col is Node3D:
			(wp_col as Node3D).position.y = wp_y


func _sync_state_visuals() -> void:
	if visual_root == null:
		return
	match state:
		"kneel":
			SlimeMat.set_stagger_glow(visual_root, STAGGER_GLOW_KNEEL)
			SlimeMat.set_signal(visual_root, 0.0, DEFAULT_TELEGRAPH_COLOR)
		"parry_stun":
			SlimeMat.set_stagger_glow(visual_root, STAGGER_GLOW_PARRY)
			SlimeMat.set_signal(visual_root, 0.0, DEFAULT_TELEGRAPH_COLOR)
		"windup":
			SlimeMat.set_stagger_glow(visual_root, 0.0)
			SlimeMat.set_signal(visual_root, WINDUP_SIGNAL_STRENGTH, DEFAULT_TELEGRAPH_COLOR)
		_:
			SlimeMat.set_stagger_glow(visual_root, 0.0)
			SlimeMat.set_signal(visual_root, 0.0, DEFAULT_TELEGRAPH_COLOR)


func _update_flight_height(my_pos: Vector3, dt: float) -> void:
	if not is_flying:
		return
	var ground_y: float = _world_gen.sample_height(my_pos.x, my_pos.z) if _world_gen != null else 0.0
	var desired_h: float = lerpf(flight_hover_min_m, flight_hover_max_m, 0.45)
	var desired_y: float = ground_y + desired_h
	velocity.y = clampf((desired_y - my_pos.y) * 2.5, -10.0, 10.0)
	if dt <= 0.0:
		velocity.y = 0.0


func _face_direction(dir: Vector3, dt: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, turn_speed * maxf(0.016, dt)))


func _is_hit_pos_in_weakpoint(hit_pos: Vector3) -> bool:
	var wp_pos: Vector3 = get_weakpoint_world_pos()
	var tol: float = maxf(0.6, weakpoint_radius_m)
	return hit_pos.distance_squared_to(wp_pos) <= tol * tol


func _collect_target_nodes() -> Dictionary:
	var out: Dictionary = {}
	var stale_pids: Array = []
	for pid_var in _registered_targets.keys():
		var raw: Variant = _registered_targets[pid_var]
		if is_instance_valid(raw) and raw is Node3D:
			out[int(pid_var)] = raw as Node3D
		else:
			stale_pids.append(pid_var)
	for stale_pid in stale_pids:
		_registered_targets.erase(stale_pid)
		threat_table.erase(int(stale_pid))

	if is_inside_tree() and get_tree() != null:
		for grp in [Contracts.GRP_PLAYER, Contracts.GRP_REMOTE]:
			for node in get_tree().get_nodes_in_group(grp):
				if is_instance_valid(node) and node is Node3D:
					var n3: Node3D = node as Node3D
					var pid: int = _extract_peer_id(n3)
					if not out.has(pid):
						out[pid] = n3
	return out


func _find_nearest_living_target_in_radius(radius_m: float) -> Node3D:
	if radius_m <= 0.0:
		return null
	var targets: Dictionary = _collect_target_nodes()
	if targets.is_empty():
		return null
	var my_pos: Vector3 = get_world_pos()
	var max_sq: float = radius_m * radius_m
	var best_node: Node3D = null
	var best_sq: float = INF
	for node_var in targets.values():
		var node: Node3D = node_var as Node3D
		if node == null or not _is_target_alive(node):
			continue
		var tpos: Vector3 = node.global_position if node.is_inside_tree() else node.position
		var d_sq: float = _dist_xz_sq(tpos, my_pos)
		if d_sq <= max_sq and d_sq < best_sq:
			best_sq = d_sq
			best_node = node
	return best_node


func _get_target_pos_by_peer(peer_id: int) -> Vector3:
	if peer_id <= 0:
		return Vector3(INF, INF, INF)
	var targets: Dictionary = _collect_target_nodes()
	if targets.has(peer_id):
		var node: Node3D = targets[peer_id] as Node3D
		if node != null and is_instance_valid(node):
			return node.global_position if node.is_inside_tree() else node.position
	return Vector3(INF, INF, INF)


func _extract_peer_id(node: Node3D) -> int:
	var pid_var: Variant = node.get("peer_id")
	if pid_var is int and int(pid_var) > 0:
		return int(pid_var)
	return absi(node.get_instance_id())


func _is_target_alive(node: Node3D) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var dead_var: Variant = node.get("is_dead")
	if dead_var is bool and bool(dead_var):
		return false
	var cur_hp_var: Variant = node.get("current_hp")
	if cur_hp_var is float or cur_hp_var is int:
		return float(cur_hp_var) > 0.0
	var hp_var: Variant = node.get("hp")
	if hp_var is float or hp_var is int:
		return float(hp_var) > 0.0
	return true


static func _dist_xz_sq(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return dx * dx + dz * dz


static func _get_surface_telegraph_script() -> Script:
	if _telegraph_checked:
		return _telegraph_script
	_telegraph_checked = true
	if ResourceLoader.exists(_SURFACE_TELEGRAPH_PATH):
		var loaded: Resource = load(_SURFACE_TELEGRAPH_PATH)
		if loaded is Script:
			_telegraph_script = loaded as Script
	return _telegraph_script
