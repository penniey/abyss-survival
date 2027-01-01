class_name MeleeCombat
extends Node

## Pure melee, dodge-roll, directional block, perfect parry, stagger gauge,
## and blood-reclaim rally combat controller matching Abyss Venture timings.
## Contains zero active abilities, zero mana, zero ultimates, zero spell cooldowns.

signal swing_started(attack_key: String, atk_data: Dictionary, dir: Vector3)
signal hit_landed(target: Node, packet: Dictionary, result: Dictionary)
signal parry_landed(attacker: Node3D, hit_pos: Vector3)
signal perfect_dodge()
signal guard_crushed()
signal stagger_changed(cur: float, max_val: float)
signal hitstop_requested(duration: float)

enum State {
	IDLE = 0,
	WINDUP = 1,
	ACTIVE = 2,
	RECOVERY = 3,
	DODGING = 4,
	BLOCKING = 5,
	STAGGERED = 6,
	HURT = 7,
	DEAD = 8,
}

# Exact Abyss Venture ATTACKS table timings (referenced from warrior.gd)
const ATTACKS: Dictionary = {
	"light_1": {
		"name": "SLASH I", "clip": "slash",
		"damage": 26.0, "damage_mult": 1.0, "poise": 24.0, "stamina": 16.0,
		"windup": 0.16, "active": 0.13, "recovery": 0.34, "hitstop": 0.05,
		"step_impulse": 3.8, "lunge": 6.2, "radius": 2.00, "thickness": 0.78,
		"tilt": 37.0, "pitch": -5.0, "reverse": false, "vertical": false, "heavy": false,
		"is_finisher": false, "is_heavy_key": false, "is_counter": false, "is_prop_break": false,
		"ang_start": -118.0, "ang_end": 75.0, "arc_radius": 1.38,
		"arc_offset": Vector3(0.00, 1.50, 0.20), "arc_life": 0.26,
		"torso_w": -0.60, "torso_e": 0.72,
	},
	"light_2": {
		"name": "SLASH II", "clip": "slash2",
		"damage": 30.0, "damage_mult": 1.15, "poise": 28.0, "stamina": 18.0,
		"windup": 0.14, "active": 0.13, "recovery": 0.36, "hitstop": 0.05,
		"step_impulse": 4.2, "lunge": 6.8, "radius": 2.10, "thickness": 0.72,
		"tilt": -12.0, "pitch": 10.0, "reverse": false, "vertical": false, "heavy": false,
		"is_finisher": false, "is_heavy_key": false, "is_counter": false, "is_prop_break": false,
		"ang_start": -105.0, "ang_end": 95.0, "arc_radius": 1.30,
		"arc_offset": Vector3(0.20, 1.12, 0.10), "arc_life": 0.26,
		"torso_w": 0.72, "torso_e": -0.65,
	},
	"light_3": {
		"name": "FINISHER!", "clip": "overhead_finisher",
		"damage": 46.0, "damage_mult": 1.77, "poise": 52.0, "stamina": 24.0,
		"windup": 0.24, "active": 0.15, "recovery": 0.48, "hitstop": 0.05,
		"step_impulse": 5.4, "lunge": 9.2, "radius": 2.25, "thickness": 0.88,
		"tilt": -40.0, "pitch": 0.0, "reverse": false, "vertical": true, "heavy": true,
		"is_finisher": true, "is_heavy_key": false, "is_counter": false, "is_prop_break": false,
		"ang_start": -127.0, "ang_end": 74.0, "arc_radius": 1.44,
		"arc_offset": Vector3(-0.10, 1.14, 0.30), "arc_life": 0.27,
		"slam_fwd": 1.30, "slam_side": -0.52,
		"torso_w": -0.35, "torso_e": 0.45,
	},
	"heavy": {
		"name": "HEAVY CLEAVE!", "clip": "overhead_finisher",
		"damage": 44.0, "damage_mult": 1.70, "poise": 56.0, "stamina": 36.0,
		"windup": 0.44, "active": 0.16, "recovery": 0.58, "hitstop": 0.05,
		"step_impulse": 5.8, "lunge": 10.0, "radius": 2.40, "thickness": 0.94,
		"tilt": -40.0, "pitch": 0.0, "reverse": false, "vertical": true, "heavy": true,
		"is_finisher": false, "is_heavy_key": true, "is_counter": false, "is_prop_break": false,
		"ang_start": -130.0, "ang_end": 67.0, "arc_radius": 1.48,
		"arc_offset": Vector3(-0.10, 1.22, 0.32), "arc_life": 0.28,
		"slam_fwd": 1.30, "slam_side": -0.55,
		"torso_w": -0.40, "torso_e": 0.55,
	},
	"dodge_counter": {
		"name": "DASH CLEAVE!", "clip": "crescent_cleave",
		"damage": 38.0, "damage_mult": 1.46, "poise": 40.0, "stamina": 18.0,
		"windup": 0.09, "active": 0.14, "recovery": 0.30, "hitstop": 0.05,
		"step_impulse": 3.0, "lunge": 13.0, "radius": 2.15, "thickness": 0.85,
		"tilt": -20.0, "pitch": 5.0, "reverse": true, "vertical": false, "heavy": true,
		"is_finisher": false, "is_heavy_key": false, "is_counter": true, "is_prop_break": false,
		"ang_start": -115.0, "ang_end": 140.0, "arc_radius": 1.46,
		"arc_offset": Vector3(0.10, 1.00, 0.10), "arc_life": 0.23,
		"torso_w": 0.65, "torso_e": -0.75,
	},
	"prop_chop": {
		"name": "QUICK BREAK", "clip": "slash2",
		"damage": 22.0, "damage_mult": 0.85, "poise": 16.0, "stamina": 4.0,
		"windup": 0.06, "active": 0.09, "recovery": 0.14, "hitstop": 0.025,
		"step_impulse": 1.1, "lunge": 1.8, "radius": 2.15, "thickness": 0.78,
		"tilt": 14.0, "pitch": -10.0, "reverse": true, "vertical": false, "heavy": false,
		"is_finisher": false, "is_heavy_key": false, "is_counter": false, "is_prop_break": true,
		"ang_start": -92.0, "ang_end": 78.0, "arc_radius": 1.18,
		"arc_offset": Vector3(0.05, 0.90, 0.24), "arc_life": 0.17,
		"torso_w": 0.45, "torso_e": -0.45,
	},
}

# Distinct melee weapon archetype profiles (zero active abilities / zero mana).
const WEAPON_PROFILES: Dictionary = {
	"unarmed": {
		"label": "BARE FISTS",
		"damage": 8.0,
		"reach": 1.45,
		"poise": 8.0,
		"speed_mult": 1.25,
		"stamina_mult": 0.50,
		"tool_tier": Contracts.ToolTier.HAND,
		"step_impulse_mult": 0.85,
		"poise_mult": 1.0,
		"weakpoint_mult": 1.0,
		"backstab_mult": 1.0,
		"parry_counter_mult": 2.0,
		"rally_reclaim_mult": 1.0,
		"armor_pierce_poise_mult": 1.0,
		"hunting_yield_mult": 1.0,
	},
	"knife": {
		"label": "KNIFE",
		"damage": 12.0,
		"reach": 1.65,
		"poise": 10.0,
		"speed_mult": 1.42,
		"stamina_mult": 0.62,
		"tool_tier": Contracts.ToolTier.HAND,
		"step_impulse_mult": 1.08,
		"poise_mult": 0.78,
		"weakpoint_mult": 1.15,
		"backstab_mult": 2.40,
		"parry_counter_mult": 2.40,
		"rally_reclaim_mult": 1.0,
		"armor_pierce_poise_mult": 1.0,
		"hunting_yield_mult": 1.50,
	},
	"spear": {
		"label": "SPEAR",
		"damage": 22.0,
		"reach": 2.85,
		"poise": 20.0,
		"speed_mult": 1.04,
		"stamina_mult": 1.00,
		"tool_tier": Contracts.ToolTier.HAND,
		"step_impulse_mult": 1.35,
		"poise_mult": 1.0,
		"weakpoint_mult": 1.35,
		"backstab_mult": 1.0,
		"parry_counter_mult": 2.0,
		"rally_reclaim_mult": 1.0,
		"armor_pierce_poise_mult": 1.10,
		"hunting_yield_mult": 1.0,
	},
	"sword": {
		"label": "SWORD",
		"damage": 26.0,
		"reach": 2.15,
		"poise": 24.0,
		"speed_mult": 1.00,
		"stamina_mult": 1.00,
		"tool_tier": Contracts.ToolTier.HAND,
		"step_impulse_mult": 1.00,
		"poise_mult": 1.0,
		"weakpoint_mult": 1.0,
		"backstab_mult": 1.0,
		"parry_counter_mult": 2.0,
		"rally_reclaim_mult": 1.20,
		"armor_pierce_poise_mult": 1.0,
		"hunting_yield_mult": 1.0,
	},
	"axe": {
		"label": "AXE",
		"damage": 28.0,
		"reach": 2.15,
		"poise": 30.0,
		"speed_mult": 0.94,
		"stamina_mult": 1.15,
		"tool_tier": Contracts.ToolTier.HAND,
		"step_impulse_mult": 1.00,
		"poise_mult": 1.35,
		"weakpoint_mult": 1.0,
		"backstab_mult": 1.0,
		"parry_counter_mult": 2.0,
		"rally_reclaim_mult": 1.0,
		"armor_pierce_poise_mult": 1.0,
		"hunting_yield_mult": 1.0,
	},
	"pickaxe": {
		"label": "PICKAXE",
		"damage": 20.0,
		"reach": 2.00,
		"poise": 24.0,
		"speed_mult": 0.95,
		"stamina_mult": 1.12,
		"tool_tier": Contracts.ToolTier.HAND,
		"step_impulse_mult": 1.00,
		"poise_mult": 1.20,
		"weakpoint_mult": 1.10,
		"backstab_mult": 1.0,
		"parry_counter_mult": 2.0,
		"rally_reclaim_mult": 1.0,
		"armor_pierce_poise_mult": 1.45,
		"hunting_yield_mult": 1.0,
	},
	"mace": {
		"label": "HEAVY MACE",
		"damage": 30.0,
		"reach": 2.05,
		"poise": 34.0,
		"speed_mult": 0.92,
		"stamina_mult": 1.18,
		"tool_tier": Contracts.ToolTier.HAND,
		"step_impulse_mult": 1.05,
		"poise_mult": 1.40,
		"weakpoint_mult": 1.0,
		"backstab_mult": 1.0,
		"parry_counter_mult": 2.0,
		"rally_reclaim_mult": 1.0,
		"armor_pierce_poise_mult": 1.25,
		"hunting_yield_mult": 1.0,
	},
}

# Buffering & combo chain constants
const ATTACK_BUFFER_LIFETIME: float = 0.55
const DODGE_BUFFER_WINDOW: float = 0.35
const CHAIN_RECOVERY_FRACTION: float = 0.32
const HEAVY_CHAIN_RECOVERY_FRACTION: float = 0.75
const DODGE_CANCEL_FRACTION: float = 0.25
const COMBO_RESET_TIME_S: float = 1.05

# Dodge roll constants
const DODGE_DURATION_S: float = 0.52
const DODGE_IFRAME_S: float = 0.30
const DODGE_SPEED: float = 11.5
const DODGE_COST: float = 22.0
const DODGE_COUNTER_MIN_TIME_S: float = 0.24
const DODGE_COUNTER_WINDOW_S: float = 0.70
const PERFECT_DODGE_STAMINA_REFUND: float = 12.0

# Block, parry & Valheim stagger gauge constants
const BLOCK_ARC_MIN_DOT: float = -0.30  # ~215 deg forward arc
const BLOCK_CHIP_MULT: float = 0.22
const BLOCK_STAGGER_MULT: float = 1.15
const BLOCK_STAMINA_POISE_MULT: float = 1.05
const PARRY_WINDOW_S: float = 0.20
const PARRY_GRACE_DURATION: float = 0.20
const PARRY_HITSTOP_S: float = 0.085
const COUNTER_WINDOW_S: float = 2.0
const COUNTER_DAMAGE_MULT: float = 2.0
const STAGGER_LIMIT_PCT: float = 0.40
const STAGGER_DURATION_S: float = 1.18
const STAGGER_DECAY_TIME_S: float = 5.0
const HIT_STUN_BASE_S: float = 0.24
const HIT_STUN_MAX_S: float = 0.42
const BLOCK_LOCKOUT_S: float = 0.22
const PROP_LOCKOUT_S: float = 0.14

# Rally HP reclaim constants
const RALLY_CONVERT_RATIO: float = 0.42
const RALLY_DURATION_S: float = 3.0
const RALLY_LIGHT_RECLAIM_MULT: float = 0.18
const RALLY_HEAVY_RECLAIM_MULT: float = 0.28
const RALLY_MIN_RECLAIM: float = 4.0

# Baseline weapon & stamina defaults
const BASE_WEAPON_DAMAGE: float = 26.0
const BASE_WEAPON_REACH: float = 2.15
const BASE_WEAPON_POISE: float = 24.0
const BASE_STAMINA_REGEN_RATE: float = 32.0
const STAMINA_REGEN_DELAY_S: float = 0.75
const MELEE_HEIGHT_TOLERANCE_M: float = 2.4
const ENEMY_STEAL_PRIORITY_DIST_M: float = 3.3
const HARVEST_DETECT_DIST_M: float = 2.75

# Combat runtime state
@export var auto_physics_process: bool = true
@export var source_id: int = 1
@export var max_hp: float = 120.0
@export var hp: float = 120.0
@export var max_stamina: float = 100.0
@export var stamina: float = 100.0
@export var max_poise: float = 48.0  # 40% of 120 base HP (Valheim stagger limit)
@export var poise: float = 0.0
@export var stamina_regen_rate: float = BASE_STAMINA_REGEN_RATE
@export var armor_flat: float = 0.0
@export var owner_body: Node3D = null

var state: State = State.IDLE
var state_time: float = 0.0
var combo_step: int = 0
var combo_reset_timer: float = 0.0
var current_attack_key: String = ""
var current_attack: Dictionary = {}
var facing_dir: Vector3 = Vector3.FORWARD
var dodge_dir: Vector3 = Vector3.FORWARD
var pending_impulse: Vector3 = Vector3.ZERO
var current_move_velocity: Vector3 = Vector3.ZERO
var hitstop_timer: float = 0.0

# Input buffers & windows
var buffered_attack: String = ""
var buffered_attack_age: float = 0.0
var buffered_dodge: bool = false
var buffered_dodge_age: float = 0.0
var parry_window_timer: float = 0.0
var parry_grace_timer: float = 0.0
var counter_window_timer: float = 0.0
var dodge_counter_ready: bool = false
var dodge_counter_timer: float = 0.0
var hurt_time_total: float = HIT_STUN_BASE_S
var block_lockout_timer: float = 0.0
var stamina_regen_delay: float = 0.0
var rally_pool: float = 0.0
var _rally_timer: float = 0.0
var _rally_initial_pool: float = 0.0
var _prev_block_held: bool = false
var _prev_light_held: bool = false
var _prev_heavy_held: bool = false
var _prev_dodge_held: bool = false
var _hit_target_ids: Dictionary = {}
var _swing_hitstop_emitted: bool = false

# Equipped weapon stats
var weapon_damage: float = BASE_WEAPON_DAMAGE
var weapon_reach: float = BASE_WEAPON_REACH
var weapon_poise: float = BASE_WEAPON_POISE
var weapon_speed: float = 1.0
var weapon_stamina_mult: float = 1.0
var weapon_tool_tier: int = Contracts.ToolTier.HAND
var weapon_harvest_kind: int = -1
var weapon_chop_power: float = 0.0
var weapon_mining_power: float = 0.0
var weapon_attack_kind: String = "sword"
var weapon_hunting_yield_mult: float = 1.0

# Equipped shield stats
var shield_block_armor: float = 0.0
var shield_parry_window: float = PARRY_WINDOW_S
var shield_parry_bonus: float = 1.0
var shield_stagger_mult: float = 1.0
var shield_chip_mult: float = BLOCK_CHIP_MULT

var last_hit_mitigated: bool = false


func _ready() -> void:
	if owner_body == null and get_parent() is Node3D:
		owner_body = get_parent() as Node3D
	max_poise = maxf(1.0, max_hp * STAGGER_LIMIT_PCT)
	hp = clampf(hp, 0.0, max_hp)
	stamina = clampf(stamina, 0.0, max_stamina)


func setup(p_owner: Node3D, p_source_id: int = 1, p_max_hp: float = 120.0, p_max_stamina: float = 100.0) -> void:
	owner_body = p_owner
	source_id = p_source_id
	max_hp = maxf(1.0, p_max_hp)
	hp = max_hp
	max_stamina = maxf(1.0, p_max_stamina)
	stamina = max_stamina
	max_poise = maxf(1.0, max_hp * STAGGER_LIMIT_PCT)
	poise = 0.0
	reset_combat_state()


func reset_combat_state() -> void:
	state = State.IDLE
	state_time = 0.0
	combo_step = 0
	combo_reset_timer = 0.0
	current_attack_key = ""
	current_attack.clear()
	pending_impulse = Vector3.ZERO
	current_move_velocity = Vector3.ZERO
	hitstop_timer = 0.0
	buffered_attack = ""
	buffered_attack_age = 0.0
	buffered_dodge = false
	buffered_dodge_age = 0.0
	parry_window_timer = 0.0
	parry_grace_timer = 0.0
	counter_window_timer = 0.0
	dodge_counter_ready = false
	dodge_counter_timer = 0.0
	block_lockout_timer = 0.0
	stamina_regen_delay = 0.0
	rally_pool = 0.0
	_rally_timer = 0.0
	_rally_initial_pool = 0.0
	_hit_target_ids.clear()
	_swing_hitstop_emitted = false
	_prev_block_held = false
	_prev_light_held = false
	_prev_heavy_held = false
	_prev_dodge_held = false
	poise = 0.0
	stagger_changed.emit(poise, max_poise)


func set_equipped_weapon(stats: Dictionary) -> void:
	if stats.is_empty():
		var unarmed: Dictionary = WEAPON_PROFILES["unarmed"] as Dictionary
		weapon_damage = float(unarmed["damage"])
		weapon_reach = float(unarmed["reach"])
		weapon_poise = float(unarmed["poise"])
		weapon_speed = float(unarmed["speed_mult"])
		weapon_stamina_mult = float(unarmed["stamina_mult"])
		weapon_tool_tier = int(unarmed["tool_tier"])
		weapon_harvest_kind = -1
		weapon_chop_power = 0.0
		weapon_mining_power = 0.0
		weapon_attack_kind = "unarmed"
		weapon_hunting_yield_mult = float(unarmed["hunting_yield_mult"])
		return

	var raw_kind: String = str(stats.get("attack_kind", stats.get("tool_kind", "sword")))
	weapon_attack_kind = _normalize_attack_kind(raw_kind)
	var profile: Dictionary = WEAPON_PROFILES.get(weapon_attack_kind, WEAPON_PROFILES["sword"]) as Dictionary

	weapon_damage = maxf(1.0, float(stats.get("damage", profile["damage"])))
	weapon_reach = maxf(0.8, float(stats.get("reach", profile["reach"])))
	weapon_poise = maxf(1.0, float(stats.get("poise", profile["poise"])))
	weapon_speed = clampf(float(stats.get("speed", profile["speed_mult"])), 0.5, 2.5)
	if stats.has("stamina_mult"):
		weapon_stamina_mult = clampf(float(stats["stamina_mult"]), 0.4, 2.5)
	elif stats.has("stamina_cost") and float(stats["stamina_cost"]) > 0.0:
		weapon_stamina_mult = clampf(float(stats["stamina_cost"]) / 16.0, 0.5, 2.2)
	else:
		weapon_stamina_mult = clampf(float(profile["stamina_mult"]), 0.4, 2.5)

	weapon_tool_tier = int(stats.get("tool_tier", profile["tool_tier"]))
	weapon_chop_power = maxf(0.0, float(stats.get("chop_power", 0.0)))
	weapon_mining_power = maxf(0.0, float(stats.get("mining_power", 0.0)))
	weapon_hunting_yield_mult = maxf(1.0, float(stats.get("hunting_yield_mult", profile["hunting_yield_mult"])))

	if stats.has("harvest_kind"):
		weapon_harvest_kind = int(stats["harvest_kind"])
	else:
		var t_kind: String = str(stats.get("tool_kind", "")).to_lower()
		if t_kind == "axe":
			weapon_harvest_kind = Contracts.HarvestKind.WOOD
		elif t_kind == "pickaxe":
			weapon_harvest_kind = Contracts.HarvestKind.ORE
		else:
			weapon_harvest_kind = -1


static func _normalize_attack_kind(raw: String) -> String:
	var k: String = raw.strip_edges().to_lower()
	match k:
		"unarmed", "fist", "fists", "hand", "bare":
			return "unarmed"
		"knife", "dagger", "dirk", "stiletto":
			return "knife"
		"spear", "halberd", "pike", "lance", "partisan":
			return "spear"
		"axe", "waraxe", "hatchet", "cleaver":
			return "axe"
		"pickaxe", "pick":
			return "pickaxe"
		"mace", "club", "hammer", "maul":
			return "mace"
		"sword", "greatsword", "blade", "longsword":
			return "sword"
		_:
			return "sword"


func get_weapon_profile() -> Dictionary:
	return (WEAPON_PROFILES.get(weapon_attack_kind, WEAPON_PROFILES["sword"]) as Dictionary).duplicate()


func get_attack_kind() -> String:
	return weapon_attack_kind


func get_hunting_yield_mult() -> float:
	if weapon_attack_kind == "knife":
		return maxf(1.5, weapon_hunting_yield_mult)
	return maxf(1.0, weapon_hunting_yield_mult)


func set_equipped_shield(stats: Dictionary) -> void:
	if stats.is_empty():
		shield_block_armor = 0.0
		shield_parry_window = PARRY_WINDOW_S
		shield_parry_bonus = 1.0
		shield_stagger_mult = 1.0
		shield_chip_mult = BLOCK_CHIP_MULT
		return

	shield_block_armor = maxf(0.0, float(stats.get("block_armor", 0.0)))
	shield_parry_bonus = maxf(1.0, float(stats.get("parry_bonus", 1.0)))
	shield_stagger_mult = clampf(float(stats.get("block_stagger_mult", stats.get("stagger_mult", 1.0))), 0.2, 2.0)

	if stats.has("parry_window"):
		shield_parry_window = clampf(float(stats["parry_window"]), 0.08, 0.50)
	else:
		shield_parry_window = PARRY_WINDOW_S

	if stats.has("block_chip_mult"):
		shield_chip_mult = clampf(float(stats["block_chip_mult"]), 0.05, 0.75)
	else:
		shield_chip_mult = BLOCK_CHIP_MULT * (100.0 / (100.0 + shield_block_armor))


func get_parry_window() -> float:
	return shield_parry_window


func get_state_name() -> String:
	match state:
		State.IDLE:
			return "idle"
		State.WINDUP:
			return "windup"
		State.ACTIVE:
			return "active"
		State.RECOVERY:
			return "recovery"
		State.DODGING:
			return "dodging"
		State.BLOCKING:
			return "blocking"
		State.STAGGERED:
			return "staggered"
		State.HURT:
			return "hurt"
		State.DEAD:
			return "dead"
		_:
			return "idle"


func is_attacking() -> bool:
	return state == State.WINDUP or state == State.ACTIVE or state == State.RECOVERY


func is_blocking() -> bool:
	return state == State.BLOCKING


func is_dodging() -> bool:
	return state == State.DODGING


func is_in_iframes() -> bool:
	return state == State.DODGING and state_time <= DODGE_IFRAME_S


func is_staggered() -> bool:
	return state == State.STAGGERED


func is_parry_active() -> bool:
	return state == State.BLOCKING and parry_window_timer > 0.0


func has_counter_window() -> bool:
	return counter_window_timer > 0.0


func consume_pending_impulse() -> Vector3:
	var imp := pending_impulse
	pending_impulse = Vector3.ZERO
	return imp


func build_attack_data(attack_key: String) -> Dictionary:
	var key := attack_key if ATTACKS.has(attack_key) else "light_1"
	var base: Dictionary = ATTACKS[key]
	var data: Dictionary = base.duplicate()
	var is_prop: bool = bool(data.get("is_prop_break", false))
	var profile: Dictionary = WEAPON_PROFILES.get(weapon_attack_kind, WEAPON_PROFILES["sword"]) as Dictionary

	var reach_scale: float = weapon_reach / BASE_WEAPON_REACH
	var poise_scale: float = (weapon_poise / BASE_WEAPON_POISE) * float(profile.get("poise_mult", 1.0))
	var speed_scale: float = weapon_speed
	var impulse_mult: float = float(profile.get("step_impulse_mult", 1.0))

	if is_prop:
		var tool_dmg: float = maxf(weapon_chop_power, weapon_mining_power)
		if tool_dmg > 0.0:
			data["damage"] = tool_dmg
		elif weapon_attack_kind == "unarmed":
			data["damage"] = weapon_damage
		else:
			data["damage"] = weapon_damage * float(data["damage_mult"])
		data["stamina"] = float(base["stamina"])
	else:
		data["damage"] = weapon_damage * float(data["damage_mult"])
		data["poise"] = float(base["poise"]) * poise_scale
		data["stamina"] = float(base["stamina"]) * weapon_stamina_mult
		data["step_impulse"] = float(base.get("step_impulse", 0.0)) * impulse_mult
		data["lunge"] = float(base.get("lunge", 0.0)) * impulse_mult

	data["radius"] = float(base["radius"]) * reach_scale
	if absf(speed_scale - 1.0) > 0.005:
		data["windup"] = maxf(0.04, float(base["windup"]) / speed_scale)
		data["active"] = maxf(0.05, float(base["active"]) / speed_scale)
		data["recovery"] = maxf(0.06, float(base["recovery"]) / speed_scale)
	data["key"] = key
	data["attack_kind"] = weapon_attack_kind
	data["weakpoint_mult"] = float(profile.get("weakpoint_mult", 1.0))
	data["tool_tier"] = weapon_tool_tier
	data["harvest_kind"] = weapon_harvest_kind
	return data


func get_rally_ratio() -> float:
	if state == State.DEAD or rally_pool <= 0.001 or max_hp <= 0.0:
		return 0.0
	return clampf(minf(rally_pool, maxf(0.0, max_hp - hp)) / maxf(1.0, max_hp), 0.0, 1.0)


func reclaim_rally(amount: float, full_reclaim: bool = false) -> float:
	if state == State.DEAD or hp <= 0.0 or rally_pool <= 0.001:
		return 0.0
	var max_heal := maxf(0.0, max_hp - hp)
	var want := rally_pool if full_reclaim else minf(rally_pool, maxf(0.0, amount))
	var healed := minf(want, max_heal)
	if healed <= 0.001:
		if full_reclaim:
			rally_pool = 0.0
			_rally_timer = 0.0
			_rally_initial_pool = 0.0
		return 0.0
	hp = minf(max_hp, hp + healed)
	rally_pool = maxf(0.0, rally_pool - healed)
	if full_reclaim or rally_pool <= 0.01:
		rally_pool = 0.0
		_rally_timer = 0.0
		_rally_initial_pool = 0.0
	return healed


func _physics_process(delta: float) -> void:
	if not auto_physics_process:
		return
	if DisplayServer.get_name() == "headless":
		return
	var move_vec := Vector3.ZERO
	if InputMap.has_action(&"move_left") and InputMap.has_action(&"move_right"):
		var ix := Input.get_axis(&"move_left", &"move_right")
		var iz := Input.get_axis(&"move_forward", &"move_back")
		move_vec = Vector3(ix, 0.0, iz)
		if move_vec.length_squared() > 0.001:
			move_vec = move_vec.normalized()
	var input_dict: Dictionary = {
		"light_attack": InputMap.has_action(&"light_attack") and Input.is_action_pressed(&"light_attack"),
		"light_just_pressed": InputMap.has_action(&"light_attack") and Input.is_action_just_pressed(&"light_attack"),
		"heavy_attack": InputMap.has_action(&"heavy_attack") and Input.is_action_pressed(&"heavy_attack"),
		"heavy_just_pressed": InputMap.has_action(&"heavy_attack") and Input.is_action_just_pressed(&"heavy_attack"),
		"block": InputMap.has_action(&"block") and Input.is_action_pressed(&"block"),
		"block_pressed": InputMap.has_action(&"block") and Input.is_action_just_pressed(&"block"),
		"dodge": InputMap.has_action(&"dodge") and Input.is_action_pressed(&"dodge"),
		"dodge_pressed": InputMap.has_action(&"dodge") and Input.is_action_just_pressed(&"dodge"),
		"move_dir": move_vec,
		"on_floor": owner_body.is_on_floor() if owner_body is CharacterBody3D else true,
	}
	step_combat(delta, input_dict)


## Headless-testable deterministic combat tick.
func step_combat(delta: float, input_dict: Dictionary = {}) -> void:
	if delta <= 0.0:
		return

	if input_dict.has("facing"):
		var f_in: Vector3 = input_dict["facing"]
		f_in.y = 0.0
		if f_in.length_squared() > 0.0001:
			facing_dir = f_in.normalized()

	var on_floor: bool = bool(input_dict.get("on_floor", true))
	var move_dir: Vector3 = input_dict.get("move_dir", Vector3.ZERO)
	move_dir.y = 0.0
	if move_dir.length_squared() > 0.0001:
		move_dir = move_dir.normalized()

	# Tick edge detection for callers providing held booleans only
	var light_held: bool = bool(input_dict.get("light_attack", false))
	var heavy_held: bool = bool(input_dict.get("heavy_attack", false))
	var dodge_held: bool = bool(input_dict.get("dodge", false))
	var block_held: bool = bool(input_dict.get("block", false))
	var prop_chop_req: bool = bool(input_dict.get("prop_chop", false))

	var light_just: bool = bool(input_dict.get("light_just_pressed", light_held and not _prev_light_held))
	var heavy_just: bool = bool(input_dict.get("heavy_just_pressed", heavy_held and not _prev_heavy_held))
	var dodge_just: bool = bool(input_dict.get("dodge_pressed", dodge_held and not _prev_dodge_held))
	var block_just: bool = bool(input_dict.get("block_pressed", block_held and not _prev_block_held))

	_prev_light_held = light_held
	_prev_heavy_held = heavy_held
	_prev_dodge_held = dodge_held
	_prev_block_held = block_held

	# Tick hitstop pause (freeze active state progression while keeping timers snappy)
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - delta)
		if hitstop_timer > 0.0:
			# Still queue inputs tapped during hitstop so nothing feels dropped
			if dodge_just:
				_queue_dodge_buffer()
			elif heavy_just:
				_queue_attack_buffer("heavy")
			elif light_just:
				_queue_attack_buffer("light")
			elif prop_chop_req:
				_queue_attack_buffer("prop_chop")
			return

	# Tick auxiliary timers
	_tick_timers(delta)

	if state == State.DEAD:
		current_move_velocity = Vector3.ZERO
		state_time += delta
		return

	# Advance active state machine first so buffered actions fire on the exact frame a window opens
	state_time += delta
	match state:
		State.WINDUP:
			var windup_len: float = float(current_attack.get("windup", 0.16))
			current_move_velocity = current_move_velocity.move_toward(Vector3.ZERO, 16.0 * delta)
			if state_time >= windup_len:
				state = State.ACTIVE
				state_time = 0.0
				_hit_target_ids.clear()
				_swing_hitstop_emitted = false
				var lunge_spd: float = float(current_attack.get("lunge", 0.0))
				if lunge_spd > 0.01:
					pending_impulse += facing_dir * lunge_spd
					current_move_velocity = facing_dir * lunge_spd
				_perform_active_hit_sweep()
		State.ACTIVE:
			var active_len: float = float(current_attack.get("active", 0.13))
			current_move_velocity = current_move_velocity.move_toward(Vector3.ZERO, 22.0 * delta)
			_perform_active_hit_sweep()
			if state_time >= active_len:
				state = State.RECOVERY
				state_time = 0.0
		State.RECOVERY:
			var rec_len: float = float(current_attack.get("recovery", 0.34))
			current_move_velocity = current_move_velocity.move_toward(Vector3.ZERO, 24.0 * delta)
			if state_time >= rec_len:
				state = State.IDLE
				state_time = 0.0
				current_attack_key = ""
				current_attack.clear()
		State.DODGING:
			var spd: float = DODGE_SPEED
			if state_time >= 0.28:
				var end_t: float = clampf((state_time - 0.28) / 0.24, 0.0, 1.0)
				spd = lerpf(DODGE_SPEED, 5.4, end_t)
			current_move_velocity = dodge_dir * spd
			if state_time >= DODGE_DURATION_S:
				state = State.IDLE
				state_time = 0.0
				current_move_velocity = Vector3.ZERO
		State.STAGGERED:
			current_move_velocity = current_move_velocity.move_toward(Vector3.ZERO, 16.0 * delta)
			if state_time >= STAGGER_DURATION_S:
				state = State.IDLE
				state_time = 0.0
		State.HURT:
			current_move_velocity = current_move_velocity.move_toward(Vector3.ZERO, 30.0 * delta)
			if state_time >= hurt_time_total:
				state = State.IDLE
				state_time = 0.0
		State.BLOCKING:
			current_move_velocity = Vector3.ZERO
		_:
			current_move_velocity = Vector3.ZERO

	# Process fresh block tap -> Perfect Parry window (only on fresh press, never on continuous hold!)
	if block_just and on_floor and _can_raise_guard():
		_enter_block(true)
	elif block_held and on_floor and _can_raise_guard():
		_enter_block(false)
	elif state == State.BLOCKING and (not block_held or (not on_floor and parry_window_timer <= 0.0)):
		state = State.IDLE
		state_time = 0.0
		parry_window_timer = 0.0

	# Queue incoming attack/dodge inputs
	if dodge_just:
		if _can_dodge_now(on_floor):
			_start_dodge(move_dir)
		else:
			_queue_dodge_buffer()
	elif heavy_just:
		_handle_attack_request("heavy")
	elif light_just:
		_handle_attack_request("light")
	elif prop_chop_req:
		_handle_attack_request("prop_chop")

	# Consume buffered actions when state window opens
	if not _try_consume_buffered_dodge(on_floor, move_dir):
		if not _try_consume_buffered_attack():
			if state == State.IDLE or state == State.RECOVERY:
				if heavy_held:
					_handle_attack_request("heavy")
				elif light_held:
					_handle_attack_request("light")

	# Stamina regeneration when idle/moving (paused while swinging, blocking, or in delay)
	if stamina_regen_delay <= 0.0 and state != State.BLOCKING and state != State.WINDUP and state != State.ACTIVE and state != State.DODGING and state != State.STAGGERED:
		stamina = minf(max_stamina, stamina + stamina_regen_rate * delta)


func request_attack(kind: String) -> bool:
	return _handle_attack_request(kind)


func request_dodge(dir: Vector3 = Vector3.ZERO, on_floor: bool = true) -> bool:
	if _can_dodge_now(on_floor):
		_start_dodge(dir)
		return true
	_queue_dodge_buffer()
	return false


func start_block(is_fresh_tap: bool = true) -> bool:
	if not _can_raise_guard():
		return false
	_enter_block(is_fresh_tap)
	return true


func end_block() -> void:
	if state == State.BLOCKING:
		state = State.IDLE
		state_time = 0.0
		parry_window_timer = 0.0


func receive_hit_event(event: Dictionary, attacker: Node3D = null) -> Dictionary:
	var dmg: float = float(event.get("amount", event.get("damage", 0.0)))
	var p_dmg: float = float(event.get("poise", event.get("poise_damage", dmg)))
	var def_pos: Vector3 = (owner_body.global_position if owner_body != null else Vector3.ZERO) + Vector3(0.0, 1.05, 0.0)
	var hit_p: Vector3 = event.get("hit_pos", def_pos)
	var parryable: bool = bool(event.get("parryable", true))
	return receive_incoming_hit(attacker, dmg, p_dmg, hit_p, parryable)


func receive_incoming_hit(
	attacker: Node3D,
	damage: float,
	poise_dmg: float,
	hit_pos: Vector3,
	parryable: bool = true
) -> Dictionary:
	last_hit_mitigated = false
	var res: Dictionary = {
		"outcome": "unblocked",
		"damage_taken": 0.0,
		"mitigated": false,
		"staggered": false,
		"perfect_dodge": false,
		"parried": false,
		"guard_crushed": false,
		"rally_added": 0.0,
	}
	if state == State.DEAD:
		last_hit_mitigated = true
		res["outcome"] = "dead"
		res["mitigated"] = true
		return res

	# 1. Perfect Dodge (0.30s i-frames at start of roll)
	if state == State.DODGING and state_time <= DODGE_IFRAME_S:
		last_hit_mitigated = true
		stamina = minf(max_stamina, stamina + PERFECT_DODGE_STAMINA_REFUND)
		dodge_counter_ready = true
		dodge_counter_timer = DODGE_COUNTER_WINDOW_S
		_request_hitstop(0.05)
		perfect_dodge.emit()
		res["outcome"] = "perfect_dodge"
		res["mitigated"] = true
		res["perfect_dodge"] = true
		return res

	# Directional block/parry cone (~215 deg forward arc: dot >= -0.30)
	var facing_attacker: bool = true
	var my_pos: Vector3 = owner_body.global_position if (owner_body != null and owner_body.is_inside_tree()) else Vector3.ZERO
	if attacker != null and is_instance_valid(attacker):
		var atk_pos: Vector3 = attacker.global_position if attacker.is_inside_tree() else attacker.position
		var to_atk: Vector3 = atk_pos - my_pos
		to_atk.y = 0.0
		if to_atk.length_squared() > 0.04:
			facing_attacker = facing_dir.dot(to_atk.normalized()) >= BLOCK_ARC_MIN_DOT

	# 2. Brief post-Perfect-Parry grace window (0.20s): auto-deflect follow-up hits
	if parryable and facing_attacker and parry_grace_timer > 0.0:
		last_hit_mitigated = true
		res["outcome"] = "parry_grace"
		res["mitigated"] = true
		res["parried"] = true
		return res

	# Knockback direction directly away from attacker
	var knock_dir: Vector3 = -facing_dir
	if attacker != null and is_instance_valid(attacker):
		var atk_pos2: Vector3 = attacker.global_position if attacker.is_inside_tree() else attacker.position
		var kd: Vector3 = my_pos - atk_pos2
		kd.y = 0.0
		if kd.length_squared() > 0.0025:
			knock_dir = kd.normalized()

	var armor_mitigated: float = damage * (100.0 / (100.0 + maxf(0.0, armor_flat)))

	# 3. Blocking & Perfect Parry
	if state == State.BLOCKING and facing_attacker:
		if not parryable:
			parry_window_timer = 0.0
			stamina = maxf(0.0, stamina - poise_dmg * 0.85)
			stamina_regen_delay = STAMINA_REGEN_DELAY_S
			poise = minf(max_poise, poise + maxf(damage, poise_dmg * 0.85))
			stagger_changed.emit(poise, max_poise)
			guard_crushed.emit()
			var crush_lethal: bool = (hp - armor_mitigated) <= 0.0
			if not crush_lethal:
				_trigger_stagger(knock_dir)
			var crush_dmg: float = _apply_unblocked_damage(armor_mitigated, knock_dir)
			res["outcome"] = "guard_crushed"
			res["damage_taken"] = crush_dmg
			res["guard_crushed"] = true
			res["staggered"] = (state == State.STAGGERED)
			res["rally_added"] = crush_dmg * RALLY_CONVERT_RATIO if state != State.DEAD else 0.0
			return res

		if parry_window_timer > 0.0:
			# PERFECT PARRY: 0 stamina cost, 0.085s hitstop, 2.0s counter window, stun attacker
			last_hit_mitigated = true
			parry_window_timer = 0.0
			parry_grace_timer = PARRY_GRACE_DURATION
			counter_window_timer = COUNTER_WINDOW_S
			reclaim_rally(0.0, true)
			_request_hitstop(PARRY_HITSTOP_S)
			if attacker != null and is_instance_valid(attacker):
				if attacker.has_method("trigger_hitstop_jitter"):
					attacker.call("trigger_hitstop_jitter", PARRY_HITSTOP_S, 0.055)
				if attacker.has_method("stun_from_parry"):
					attacker.call("stun_from_parry")
			parry_landed.emit(attacker, hit_pos)
			res["outcome"] = "perfect_parry"
			res["mitigated"] = true
			res["parried"] = true
			return res

		# Held block: check Valheim stagger crush condition (matching warrior.gd line 2744)
		var block_stagger_add: float = damage * BLOCK_STAGGER_MULT * shield_stagger_mult
		var is_crushed: bool = (stamina <= 0.0) or ((poise + block_stagger_add) >= max_poise)
		if is_crushed:
			stamina = maxf(0.0, stamina - poise_dmg * BLOCK_STAMINA_POISE_MULT)
			stamina_regen_delay = STAMINA_REGEN_DELAY_S
			guard_crushed.emit()
			var block_crush_lethal: bool = (hp - armor_mitigated) <= 0.0
			if not block_crush_lethal:
				_trigger_stagger(knock_dir)
			var full_dmg: float = _apply_unblocked_damage(armor_mitigated, knock_dir)
			res["outcome"] = "guard_crushed"
			res["damage_taken"] = full_dmg
			res["guard_crushed"] = true
			res["staggered"] = (state == State.STAGGERED)
			res["rally_added"] = full_dmg * RALLY_CONVERT_RATIO if state != State.DEAD else 0.0
			return res

		# Successful held block: 22% chip (scaled down gently by shield armor), drain stamina, build stagger
		var chip_dmg: float = armor_mitigated * shield_chip_mult
		hp = maxf(0.0, hp - chip_dmg)
		stamina = maxf(0.0, stamina - poise_dmg * BLOCK_STAMINA_POISE_MULT)
		stamina_regen_delay = STAMINA_REGEN_DELAY_S
		poise = minf(max_poise, poise + block_stagger_add)
		stagger_changed.emit(poise, max_poise)
		_request_hitstop(0.05)
		last_hit_mitigated = true
		if hp <= 0.0:
			_enter_dead()
		res["outcome"] = "blocked"
		res["damage_taken"] = chip_dmg
		res["mitigated"] = true
		return res

	# 4. Clean unblocked hit: damage + stagger build-up + 42% rally pool + hit-stun
	var prev_poise: float = poise
	poise = minf(max_poise, poise + damage)
	if not is_equal_approx(prev_poise, poise):
		stagger_changed.emit(poise, max_poise)
	var lethal: bool = (hp - armor_mitigated) <= 0.0
	if poise >= max_poise and not lethal:
		_trigger_stagger(knock_dir)
	var taken: float = _apply_unblocked_damage(armor_mitigated, knock_dir)
	res["outcome"] = "staggered" if state == State.STAGGERED else "hit"
	res["damage_taken"] = taken
	res["staggered"] = (state == State.STAGGERED)
	res["rally_added"] = taken * RALLY_CONVERT_RATIO if state != State.DEAD else 0.0
	return res


## Applies a resolved melee hit to a specific target (used by active sweep & headless tests).
func try_hit_target(target: Node, hit_pos: Vector3 = Vector3.INF, is_weakpoint: bool = false) -> Dictionary:
	if target == null or not is_instance_valid(target):
		return {}
	var tid: int = target.get_instance_id()
	if _hit_target_ids.has(tid):
		return {}
	_hit_target_ids[tid] = true

	var atk: Dictionary = current_attack if not current_attack.is_empty() else build_attack_data("light_1")
	var atk_key: String = current_attack_key if current_attack_key != "" else "light_1"
	var base_dmg: float = float(atk.get("damage", weapon_damage))
	var base_poise: float = float(atk.get("poise", weapon_poise))
	var is_prop: bool = bool(atk.get("is_prop_break", false))
	var is_heavy: bool = bool(atk.get("heavy", false)) or bool(atk.get("is_finisher", false))
	var profile: Dictionary = WEAPON_PROFILES.get(weapon_attack_kind, WEAPON_PROFILES["sword"]) as Dictionary

	var is_counter_target: bool = false
	var is_backstab: bool = false
	if not is_prop:
		if counter_window_timer > 0.0:
			is_counter_target = true
		elif target.has_method("is_parry_stunned") and bool(target.call("is_parry_stunned")):
			is_counter_target = true
		elif target.has_method("is_staggered") and bool(target.call("is_staggered")):
			is_counter_target = true
		if float(profile.get("backstab_mult", 1.0)) > 1.0 and _is_flank_or_backstab(target):
			is_backstab = true

	var counter_mult: float = float(profile.get("parry_counter_mult", COUNTER_DAMAGE_MULT))
	var backstab_mult: float = float(profile.get("backstab_mult", 1.0))
	var dmg_mult: float = 1.0
	if is_counter_target:
		dmg_mult = maxf(dmg_mult, counter_mult)
	if is_backstab:
		dmg_mult = maxf(dmg_mult, backstab_mult)
	var wp_mult: float = float(profile.get("weakpoint_mult", 1.0))
	if is_weakpoint and not is_prop:
		dmg_mult *= wp_mult

	var final_dmg: float = base_dmg * dmg_mult
	var final_poise: float = base_poise * (1.25 if is_counter_target else 1.0)
	var armor_pierce_mult: float = float(profile.get("armor_pierce_poise_mult", 1.0))
	if not is_prop and armor_pierce_mult > 1.0 and _is_armored_giant(target):
		final_poise *= armor_pierce_mult

	var resolved_pos: Vector3 = hit_pos
	if not resolved_pos.is_finite():
		if target is Node3D:
			var t3 := target as Node3D
			resolved_pos = (t3.global_position if t3.is_inside_tree() else t3.position) + Vector3(0.0, 1.0, 0.0)
		else:
			resolved_pos = Vector3.ZERO

	var packet: Dictionary = Contracts.make_damage_packet(
		final_dmg,
		final_poise,
		resolved_pos,
		facing_dir,
		source_id,
		weapon_tool_tier,
		weapon_harvest_kind,
		is_weakpoint,
		is_counter_target
	)
	packet["attack_kind"] = weapon_attack_kind
	packet["weakpoint_mult"] = wp_mult
	if is_counter_target or is_backstab:
		packet["pre_multiplied"] = true
	if is_backstab:
		packet["backstab"] = true

	var result: Dictionary = {}
	if target.has_method("apply_hit"):
		var raw_res: Variant = target.call("apply_hit", packet)
		if raw_res is Dictionary:
			result = raw_res
	elif target.has_method("receive_hit"):
		var raw_res2: Variant = target.call("receive_hit", packet)
		if raw_res2 is Dictionary:
			result = raw_res2

	# Reclaim Rally HP on hitting live foes (not props); swords reclaim +20% more.
	if not is_prop and final_dmg > 0.0 and rally_pool > 0.001:
		var mult: float = RALLY_HEAVY_RECLAIM_MULT if (is_heavy or atk_key == "heavy" or atk_key == "light_3") else RALLY_LIGHT_RECLAIM_MULT
		mult *= float(profile.get("rally_reclaim_mult", 1.0))
		reclaim_rally(maxf(RALLY_MIN_RECLAIM, final_dmg * mult), false)

	if not _swing_hitstop_emitted:
		_swing_hitstop_emitted = true
		var hs: float = float(atk.get("hitstop", 0.05))
		_request_hitstop(hs)

	hit_landed.emit(target, packet, result)
	return {
		"packet": packet,
		"result": result,
		"is_parry_counter": is_counter_target,
		"is_backstab": is_backstab,
		"attack_kind": weapon_attack_kind,
		"weakpoint_mult": wp_mult,
	}


func _is_flank_or_backstab(target: Node) -> bool:
	if not (target is Node3D) or not is_instance_valid(target):
		return false
	var t3 := target as Node3D
	var t_fwd: Vector3 = -(t3.global_transform.basis.z if t3.is_inside_tree() else t3.transform.basis.z)
	t_fwd.y = 0.0
	if t_fwd.length_squared() < 0.0001:
		return false
	t_fwd = t_fwd.normalized()
	# Attacking from behind or flank: our strike direction aligns with target facing, or attacker stands outside front cone.
	if t_fwd.dot(facing_dir) >= 0.25:
		return true
	if owner_body != null and is_instance_valid(owner_body):
		var my_p: Vector3 = owner_body.global_position if owner_body.is_inside_tree() else owner_body.position
		var t_p: Vector3 = t3.global_position if t3.is_inside_tree() else t3.position
		var to_attacker: Vector3 = my_p - t_p
		to_attacker.y = 0.0
		if to_attacker.length_squared() > 0.04 and t_fwd.dot(to_attacker.normalized()) <= 0.18:
			return true
	return false


func _is_armored_giant(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target.has_method("is_armored") and bool(target.call("is_armored")):
		return true
	var hints: String = str(target.name).to_lower()
	for prop_name: String in ["monster_id", "display_name"]:
		var val: Variant = target.get(prop_name)
		if val != null:
			hints += " " + str(val).to_lower()
	for kw: String in ["stone", "rock", "golem", "brute", "colossus", "chitin", "scarab", "stalker", "sentinel", "ushabti", "khafre"]:
		if hints.contains(kw):
			return true
	return false


func _tick_timers(delta: float) -> void:
	if combo_reset_timer > 0.0:
		combo_reset_timer = maxf(0.0, combo_reset_timer - delta)
		if combo_reset_timer <= 0.0 and not is_attacking():
			combo_step = 0
	if block_lockout_timer > 0.0:
		block_lockout_timer = maxf(0.0, block_lockout_timer - delta)
	if stamina_regen_delay > 0.0:
		stamina_regen_delay = maxf(0.0, stamina_regen_delay - delta)
	if parry_window_timer > 0.0:
		parry_window_timer = maxf(0.0, parry_window_timer - delta)
	if parry_grace_timer > 0.0:
		parry_grace_timer = maxf(0.0, parry_grace_timer - delta)
	if counter_window_timer > 0.0:
		counter_window_timer = maxf(0.0, counter_window_timer - delta)
	if dodge_counter_timer > 0.0:
		dodge_counter_timer = maxf(0.0, dodge_counter_timer - delta)
		if dodge_counter_timer <= 0.0:
			dodge_counter_ready = false

	if buffered_attack != "":
		buffered_attack_age += delta
		if buffered_attack_age > ATTACK_BUFFER_LIFETIME:
			buffered_attack = ""
			buffered_attack_age = 0.0
	if buffered_dodge:
		buffered_dodge_age += delta
		if buffered_dodge_age > DODGE_BUFFER_WINDOW or state == State.STAGGERED or state == State.DEAD:
			buffered_dodge = false
			buffered_dodge_age = 0.0

	# Valheim stagger gauge decays smoothly over 5.0 seconds
	if poise > 0.0 and state != State.STAGGERED and state != State.DEAD:
		var prev_poise: float = poise
		poise = maxf(0.0, poise - (max_poise / STAGGER_DECAY_TIME_S) * delta)
		if not is_equal_approx(prev_poise, poise):
			stagger_changed.emit(poise, max_poise)

	# Rally pool decays over 3.0s unless reclaimed by attacks or perfect parry
	if rally_pool > 0.0:
		if state == State.DEAD or hp <= 0.0:
			rally_pool = 0.0
			_rally_timer = 0.0
			_rally_initial_pool = 0.0
		else:
			_rally_timer = maxf(0.0, _rally_timer - delta)
			if _rally_timer <= 0.0:
				rally_pool = 0.0
				_rally_initial_pool = 0.0
			else:
				var drain_rate: float = maxf(rally_pool, _rally_initial_pool) / RALLY_DURATION_S
				rally_pool = clampf(rally_pool - drain_rate * delta, 0.0, maxf(0.0, max_hp - hp))


func _chain_recovery_fraction() -> float:
	if bool(current_attack.get("is_heavy_key", false)):
		return HEAVY_CHAIN_RECOVERY_FRACTION
	return CHAIN_RECOVERY_FRACTION


func _can_raise_guard() -> bool:
	if state == State.DEAD or state == State.STAGGERED or state == State.HURT or state == State.DODGING:
		return false
	if state == State.WINDUP or state == State.ACTIVE:
		return false
	if block_lockout_timer > 0.0:
		return false
	if state == State.RECOVERY and state_time < float(current_attack.get("recovery", 0.2)) * CHAIN_RECOVERY_FRACTION:
		return false
	return true


func _enter_block(is_fresh_tap: bool) -> void:
	var was_blocking: bool = (state == State.BLOCKING)
	if not was_blocking:
		state = State.BLOCKING
		state_time = 0.0
		buffered_attack = ""
		parry_window_timer = get_parry_window() if is_fresh_tap else 0.0
	elif is_fresh_tap:
		parry_window_timer = get_parry_window()


func _can_dodge_now(on_floor: bool) -> bool:
	if state == State.DEAD or state == State.STAGGERED or not on_floor:
		return false
	if state == State.IDLE or state == State.BLOCKING or state == State.ACTIVE:
		return true
	if state == State.RECOVERY and state_time >= float(current_attack.get("recovery", 0.2)) * DODGE_CANCEL_FRACTION:
		return true
	return false


func _start_dodge(move_dir: Vector3) -> bool:
	if stamina < DODGE_COST:
		return false
	stamina -= DODGE_COST
	stamina_regen_delay = 0.85
	buffered_attack = ""
	buffered_attack_age = 0.0
	buffered_dodge = false
	buffered_dodge_age = 0.0
	combo_step = 0
	parry_window_timer = 0.0
	dodge_dir = move_dir.normalized() if move_dir.length_squared() > 0.001 else facing_dir
	facing_dir = dodge_dir
	state = State.DODGING
	state_time = 0.0
	pending_impulse += dodge_dir * DODGE_SPEED
	current_move_velocity = dodge_dir * DODGE_SPEED
	return true


func _handle_attack_request(kind: String) -> bool:
	if state == State.DEAD or state == State.STAGGERED or state == State.HURT:
		return false
	if state == State.DODGING:
		if dodge_counter_ready or state_time >= DODGE_COUNTER_MIN_TIME_S:
			return _start_attack("dodge_counter")
		_queue_attack_buffer("dodge_counter" if kind == "light" else kind)
		return false
	if state == State.IDLE or state == State.BLOCKING:
		if dodge_counter_ready and kind == "light":
			return _start_attack("dodge_counter")
		return _start_attack(kind)
	if state == State.RECOVERY and state_time >= float(current_attack.get("recovery", 0.2)) * _chain_recovery_fraction():
		return _start_attack(kind)
	# Buffer swing pressed during windup, active, or early recovery
	_queue_attack_buffer(kind)
	return false


func _start_attack(kind: String) -> bool:
	var is_prop_break: bool = (kind == "prop_chop") or (kind == "light" and _is_aimed_at_harvestable())
	var next_step: int = combo_step
	var atk_key: String = "heavy"

	if is_prop_break:
		atk_key = "prop_chop"
	elif kind == "dodge_counter":
		atk_key = "dodge_counter"
		next_step = 0
		dodge_counter_ready = false
		dodge_counter_timer = 0.0
	elif kind == "heavy":
		atk_key = "heavy"
		next_step = 0
	else:
		next_step = (combo_step % 3) + 1
		atk_key = "light_%d" % next_step

	var atk: Dictionary = build_attack_data(atk_key)
	var sta_cost: float = float(atk.get("stamina", 0.0))
	if stamina < sta_cost:
		return false

	stamina = maxf(0.0, stamina - sta_cost)
	stamina_regen_delay = STAMINA_REGEN_DELAY_S
	combo_step = next_step
	if not is_prop_break:
		combo_reset_timer = COMBO_RESET_TIME_S
	buffered_attack = ""
	buffered_attack_age = 0.0
	buffered_dodge = false
	buffered_dodge_age = 0.0
	parry_window_timer = 0.0
	current_attack_key = atk_key
	current_attack = atk
	_hit_target_ids.clear()
	_swing_hitstop_emitted = false
	state = State.WINDUP
	state_time = 0.0
	block_lockout_timer = maxf(block_lockout_timer, PROP_LOCKOUT_S if is_prop_break else BLOCK_LOCKOUT_S)

	var step_imp: float = float(atk.get("step_impulse", 0.0))
	if step_imp > 0.01:
		pending_impulse += facing_dir * step_imp
		current_move_velocity = facing_dir * step_imp

	swing_started.emit(atk_key, atk, facing_dir)
	return true


func _queue_attack_buffer(kind: String) -> void:
	buffered_attack = kind
	buffered_attack_age = 0.0


func _queue_dodge_buffer() -> void:
	buffered_dodge = true
	buffered_dodge_age = 0.0
	buffered_attack = ""
	buffered_attack_age = 0.0


func _try_consume_buffered_dodge(on_floor: bool, move_dir: Vector3) -> bool:
	if not buffered_dodge:
		return false
	if _can_dodge_now(on_floor):
		return _start_dodge(move_dir)
	return false


func _try_consume_buffered_attack() -> bool:
	if buffered_attack == "":
		return false
	if state == State.IDLE or state == State.BLOCKING:
		return _start_attack(buffered_attack)
	if state == State.DODGING and (dodge_counter_ready or state_time >= DODGE_COUNTER_MIN_TIME_S):
		return _start_attack("dodge_counter")
	if state == State.RECOVERY and state_time >= float(current_attack.get("recovery", 0.2)) * _chain_recovery_fraction():
		return _start_attack(buffered_attack)
	return false


func _apply_unblocked_damage(mitigated_dmg: float, knock_dir: Vector3) -> float:
	var dmg: float = maxf(0.0, mitigated_dmg)
	hp = maxf(0.0, hp - dmg)
	if hp <= 0.0:
		_enter_dead()
		return dmg
	if dmg > 0.0:
		var added_rally: float = dmg * RALLY_CONVERT_RATIO
		rally_pool = minf(maxf(0.0, max_hp - hp), rally_pool + added_rally)
		_rally_timer = RALLY_DURATION_S
		_rally_initial_pool = rally_pool
	_request_hitstop(0.05)
	if state != State.STAGGERED:
		state = State.HURT
		state_time = 0.0
		hurt_time_total = clampf(HIT_STUN_BASE_S + dmg * 0.006, HIT_STUN_BASE_S, HIT_STUN_MAX_S)
		combo_step = 0
		combo_reset_timer = 0.0
		buffered_attack = ""
		buffered_dodge = false
		parry_window_timer = 0.0
		var kb: float = 4.2 if dmg < 16.0 else 6.4
		pending_impulse += knock_dir * kb
		current_move_velocity = knock_dir * kb
	return dmg


func _trigger_stagger(knock_dir: Vector3) -> void:
	poise = 0.0
	stagger_changed.emit(poise, max_poise)
	state = State.STAGGERED
	state_time = 0.0
	combo_step = 0
	combo_reset_timer = 0.0
	buffered_attack = ""
	buffered_dodge = false
	parry_window_timer = 0.0
	pending_impulse += knock_dir * 7.2
	current_move_velocity = knock_dir * 7.2


func _enter_dead() -> void:
	state = State.DEAD
	state_time = 0.0
	hp = 0.0
	rally_pool = 0.0
	_rally_timer = 0.0
	_rally_initial_pool = 0.0
	parry_window_timer = 0.0
	buffered_attack = ""
	buffered_dodge = false
	current_move_velocity = Vector3.ZERO


func _request_hitstop(duration: float) -> void:
	hitstop_timer = maxf(hitstop_timer, duration)
	hitstop_requested.emit(duration)


func _is_aimed_at_harvestable() -> bool:
	if owner_body == null or not is_inside_tree():
		return false
	var my_pos: Vector3 = owner_body.global_position
	var tree := get_tree()
	# Never hijack a combat swing into prop_chop if an enemy is in front within melee range
	for grp in [Contracts.GRP_GIANT, Contracts.GRP_BOSS]:
		for node in tree.get_nodes_in_group(grp):
			if not (node is Node3D) or not is_instance_valid(node):
				continue
			var n3 := node as Node3D
			var delta_v: Vector3 = n3.global_position - my_pos
			if absf(delta_v.y) > MELEE_HEIGHT_TOLERANCE_M:
				continue
			delta_v.y = 0.0
			var d: float = delta_v.length()
			if d <= ENEMY_STEAL_PRIORITY_DIST_M and (d < 0.35 or facing_dir.dot(delta_v / d) >= 0.30):
				return false
	for node in tree.get_nodes_in_group(Contracts.GRP_HARVEST):
		if not (node is Node3D) or not is_instance_valid(node):
			continue
		var hn := node as Node3D
		if not hn.visible or hn.is_queued_for_deletion():
			continue
		var tp: Vector3 = hn.global_position - my_pos
		if absf(tp.y) > 1.85:
			continue
		tp.y = 0.0
		var pd: float = tp.length()
		if pd <= HARVEST_DETECT_DIST_M and (pd < 0.45 or facing_dir.dot(tp / pd) >= 0.48):
			return true
	return false


func _perform_active_hit_sweep() -> void:
	if owner_body == null or not is_inside_tree():
		return
	var my_pos: Vector3 = owner_body.global_position
	var radius: float = float(current_attack.get("radius", weapon_reach))
	var is_prop: bool = bool(current_attack.get("is_prop_break", false))
	var groups: Array[StringName] = [Contracts.GRP_HARVEST] if is_prop else [Contracts.GRP_GIANT, Contracts.GRP_BOSS, Contracts.GRP_HARVEST]
	var tree := get_tree()
	for grp in groups:
		for node in tree.get_nodes_in_group(grp):
			if not (node is Node3D) or not is_instance_valid(node):
				continue
			var target := node as Node3D
			if _hit_target_ids.has(target.get_instance_id()):
				continue
			var delta_v: Vector3 = target.global_position - my_pos
			if absf(delta_v.y) > MELEE_HEIGHT_TOLERANCE_M:
				continue
			var horiz := Vector3(delta_v.x, 0.0, delta_v.z)
			var dist: float = horiz.length()
			if dist > radius:
				continue
			if dist > 0.35 and facing_dir.dot(horiz / dist) < 0.12:
				continue
			var hit_p: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
			try_hit_target(target, hit_p)
