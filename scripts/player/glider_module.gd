class_name GliderModule
extends RefCounted

## 3-tier Valheim-upgradeable pitch-to-energy glider for Abyssal Vale.
##
## Tiers (at quality 1; optional quality 2..4 grants small upgrade bonuses):
##   Tier 1 (glider_t1 Hide Wing):       min sink 3.4, cruise 18 m/s, max dive 42 m/s, stamina 4.5/s
##   Tier 2 (glider_t2 Spore Membrane):  min sink 2.3, cruise 23 m/s, max dive 50 m/s, stamina 3.5/s
##   Tier 3 (glider_t3 Gilded Sunwing):  min sink 1.5, cruise 29 m/s, max dive 60 m/s, stamina 2.5/s
##
## Coordinate convention matches Godot right-handed -Z forward:
##   yaw_rad = 0 faces Vector3(0, 0, -1).
##   steer_x < 0 turns left (yaw_rad increases, bank_rad > 0 leaning left).
##   steer_x > 0 turns right (yaw_rad decreases, bank_rad < 0 leaning right).
##   pitch_rad < 0 pitches nose down (diving -> accelerates airspeed).
##   pitch_rad > 0 pitches nose up (flaring -> converts airspeed into climb lift).

const AUTO_DEPLOY_MIN_HEIGHT_M: float = 1.2
const DOUBLE_TAP_WINDOW_S: float = 0.35
const DEPLOY_COOLDOWN_S: float = 0.18
const MIN_DEPLOY_STAMINA: float = 1.0

const SOAR_GRAVITY: float = 19.6
const NEUTRAL_PITCH_RAD: float = -0.08
const MAX_DIVE_PITCH_RAD: float = -0.82
const MAX_PITCH_DOWN_INPUT_RAD: float = -0.62
const MAX_FLARE_PITCH_RAD: float = 0.56
const MAX_BANK_RAD: float = 0.58

const PITCH_RESPONSE_DIVE: float = 7.5
const PITCH_RESPONSE_FLARE: float = 6.0
const BANK_RESPONSE: float = 7.2
const CRUISE_RETURN_DRAG: float = 1.65
const DIVE_ACCEL_GAIN: float = 1.35
const CLIMB_DECEL_GAIN: float = 1.45
const CLIMB_LIFT_GAIN: float = 0.82
const UPDRAFT_DECAY_RATE: float = 18.0
const UPDRAFT_BLEND_RATE: float = 14.0
const MAX_UPDRAFT_LIFT_MPS: float = 34.0
const MAX_CLIMB_VY_MPS: float = 20.0

const TIER_DEFS: Dictionary = {
	1: {
		"id": "glider_t1",
		"name": "Hide Wing",
		"min_sink": 3.4,
		"cruise": 18.0,
		"max_dive": 42.0,
		"stamina_drain": 4.5,
		"turn_rate": 2.15,
		"updraft_mult": 1.0,
	},
	2: {
		"id": "glider_t2",
		"name": "Spore Membrane",
		"min_sink": 2.3,
		"cruise": 23.0,
		"max_dive": 50.0,
		"stamina_drain": 3.5,
		"turn_rate": 2.55,
		"updraft_mult": 1.25,
	},
	3: {
		"id": "glider_t3",
		"name": "Gilded Sunwing",
		"min_sink": 1.5,
		"cruise": 29.0,
		"max_dive": 60.0,
		"stamina_drain": 2.5,
		"turn_rate": 3.00,
		"updraft_mult": 1.50,
	},
}

# Active tier stats
var tier: int = 1
var quality: int = 1
var tier_id: String = "glider_t1"
var tier_name: String = "Hide Wing"
var enabled: bool = true

var min_sink_mps: float = 3.4
var cruise_mps: float = 18.0
var max_dive_mps: float = 42.0
var stamina_drain_per_s: float = 4.5
var turn_rate_rad: float = 2.15
var updraft_mult: float = 1.0

# Live flight state
var is_gliding: bool = false
var is_diving: bool = false
var pitch_rad: float = 0.0
var bank_rad: float = 0.0
var yaw_rad: float = 0.0
var airspeed: float = 0.0
var current_updraft_lift: float = 0.0
var stall_factor: float = 0.0
var deploy_cooldown: float = 0.0
var airtime_s: float = 0.0
var last_stamina_cost: float = 0.0

var _updraft_hold_t: float = 0.0
var _updraft_target_mps: float = 0.0


func _init(initial_tier: int = 1, initial_quality: int = 1) -> void:
	set_tier(initial_tier, initial_quality)


func set_tier(new_tier: int, new_quality: int = 1) -> void:
	var clamped_tier: int = clampi(new_tier, 1, 3)
	var clamped_q: int = clampi(new_quality, 1, 4)
	var q_bonus: float = float(clamped_q - 1)
	var def: Dictionary = TIER_DEFS[clamped_tier] as Dictionary

	tier = clamped_tier
	quality = clamped_q
	tier_id = str(def["id"])
	tier_name = str(def["name"])
	min_sink_mps = maxf(0.85, float(def["min_sink"]) - 0.10 * q_bonus)
	cruise_mps = float(def["cruise"]) + 0.75 * q_bonus
	max_dive_mps = float(def["max_dive"]) + 2.0 * q_bonus
	stamina_drain_per_s = maxf(1.2, float(def["stamina_drain"]) - 0.15 * q_bonus)
	turn_rate_rad = float(def["turn_rate"]) + 0.08 * q_bonus
	updraft_mult = float(def["updraft_mult"]) + 0.05 * q_bonus


func set_equipped(has_glider: bool) -> void:
	enabled = has_glider
	if not enabled and is_gliding:
		stow(0.0)


func get_tier() -> int:
	return tier


func get_tier_id() -> String:
	return tier_id


func get_tier_name() -> String:
	return tier_name


func get_stats() -> Dictionary:
	return {
		"tier": tier,
		"quality": quality,
		"id": tier_id,
		"name": tier_name,
		"min_sink_mps": min_sink_mps,
		"cruise_mps": cruise_mps,
		"max_dive_mps": max_dive_mps,
		"stamina_drain_per_s": stamina_drain_per_s,
		"turn_rate_rad": turn_rate_rad,
		"updraft_mult": updraft_mult,
	}


func get_forward_dir() -> Vector3:
	return Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad)).normalized()


func tick_timers(delta: float) -> void:
	if deploy_cooldown > 0.0:
		deploy_cooldown = maxf(0.0, deploy_cooldown - delta)
	if not is_gliding:
		if _updraft_hold_t > 0.0:
			_updraft_hold_t = maxf(0.0, _updraft_hold_t - delta)
			if _updraft_hold_t <= 0.0:
				_updraft_target_mps = 0.0
		if current_updraft_lift > 0.0 and _updraft_hold_t <= 0.0:
			current_updraft_lift = move_toward(current_updraft_lift, 0.0, UPDRAFT_DECAY_RATE * delta)


func can_deploy(height_above_ground: float, double_tapped: bool, current_stamina: float) -> bool:
	if not enabled or is_gliding:
		return false
	if deploy_cooldown > 0.001:
		return false
	if current_stamina <= MIN_DEPLOY_STAMINA:
		return false
	return height_above_ground > AUTO_DEPLOY_MIN_HEIGHT_M or double_tapped


func deploy(cur_vel: Vector3, forward_dir: Vector3) -> void:
	var hvel := Vector2(cur_vel.x, cur_vel.z)
	var hspd: float = hvel.length()
	var dir: Vector3 = forward_dir
	dir.y = 0.0
	if hspd > 1.5:
		dir = Vector3(cur_vel.x, 0.0, cur_vel.z).normalized()
	elif dir.length_squared() < 0.001:
		dir = Vector3.FORWARD
	else:
		dir = dir.normalized()

	yaw_rad = atan2(-dir.x, -dir.z)
	# Convert a portion of downward fall speed into initial forward glide energy.
	var fall_energy: float = maxf(0.0, -cur_vel.y) * 0.42
	airspeed = clampf(maxf(hspd, cruise_mps * 0.72) + fall_energy, cruise_mps * 0.65, max_dive_mps)
	pitch_rad = NEUTRAL_PITCH_RAD
	bank_rad = 0.0
	is_gliding = true
	is_diving = false
	stall_factor = 0.0
	airtime_s = 0.0
	last_stamina_cost = 0.0


func try_deploy(
	cur_vel: Vector3,
	forward_dir: Vector3,
	height_above_ground: float,
	double_tapped: bool,
	current_stamina: float
) -> bool:
	if not can_deploy(height_above_ground, double_tapped, current_stamina):
		return false
	deploy(cur_vel, forward_dir)
	return true


func stow(cooldown_s: float = DEPLOY_COOLDOWN_S) -> void:
	is_gliding = false
	is_diving = false
	pitch_rad = 0.0
	bank_rad = 0.0
	stall_factor = 0.0
	airtime_s = 0.0
	last_stamina_cost = 0.0
	current_updraft_lift = 0.0
	_updraft_target_mps = 0.0
	_updraft_hold_t = 0.0
	deploy_cooldown = maxf(deploy_cooldown, cooldown_s)


func reset() -> void:
	stow(0.0)
	airspeed = 0.0
	yaw_rad = 0.0


## Thermal updraft vent hook. Safe to call each physics frame from Area3D vents or standalone tests.
func apply_updraft(lift_mps: float, delta: float) -> void:
	if lift_mps <= 0.0 or delta <= 0.0:
		return
	var scaled_lift: float = minf(lift_mps * updraft_mult, MAX_UPDRAFT_LIFT_MPS)
	_updraft_target_mps = maxf(_updraft_target_mps, scaled_lift)
	_updraft_hold_t = maxf(_updraft_hold_t, maxf(0.08, delta * 3.0))
	var ramp: float = clampf(delta * UPDRAFT_BLEND_RATE, 0.0, 1.0)
	current_updraft_lift = maxf(current_updraft_lift, lerpf(current_updraft_lift, _updraft_target_mps, maxf(0.35, ramp)))


## Steps pitch-to-energy soaring flight by `delta` seconds.
##   steer_x:     -1.0 (left) .. +1.0 (right)
##   pitch_input: +1.0 (nose down / W) .. -1.0 (pull up / S)
##   dive_held:   Shift held -> steep energy-building dive
## Returns {"velocity", "stamina_cost", "pitch_rad", "bank_rad", "airspeed", "is_diving", "updraft_lift"}.
func step_flight(
	delta: float,
	steer_x: float,
	pitch_input: float,
	dive_held: bool,
	cur_vel: Vector3
) -> Dictionary:
	if not is_gliding or delta <= 0.0:
		return {
			"velocity": cur_vel,
			"stamina_cost": 0.0,
			"pitch_rad": pitch_rad,
			"bank_rad": bank_rad,
			"airspeed": airspeed,
			"is_diving": false,
			"updraft_lift": 0.0,
		}

	airtime_s += delta
	var sx: float = clampf(steer_x, -1.0, 1.0)
	var pi: float = clampf(pitch_input, -1.0, 1.0)

	# 1. Target pitch angle (negative = dive, positive = pull-up flare)
	var target_pitch: float = NEUTRAL_PITCH_RAD
	is_diving = dive_held or pi > 0.25
	if dive_held:
		target_pitch = MAX_DIVE_PITCH_RAD
	elif pi > 0.01:
		target_pitch = lerpf(NEUTRAL_PITCH_RAD, MAX_PITCH_DOWN_INPUT_RAD, pi)
	elif pi < -0.01:
		target_pitch = lerpf(NEUTRAL_PITCH_RAD, MAX_FLARE_PITCH_RAD, -pi)

	# Stall nose-drop safety when flaring too steeply at low airspeed
	var min_soar_spd: float = cruise_mps * 0.56
	if airspeed < cruise_mps * 0.72 and target_pitch > 0.0:
		stall_factor = clampf((cruise_mps * 0.72 - airspeed) / maxf(1.0, cruise_mps * 0.20), 0.0, 1.0)
		target_pitch = lerpf(target_pitch, -0.22, stall_factor * 0.85)
	else:
		stall_factor = move_toward(stall_factor, 0.0, 3.0 * delta)

	var pitch_rate: float = PITCH_RESPONSE_DIVE if target_pitch < pitch_rad else PITCH_RESPONSE_FLARE
	pitch_rad = lerpf(pitch_rad, target_pitch, clampf(pitch_rate * delta, 0.0, 1.0))

	# 2. Banking and heading turn
	var target_bank: float = -sx * MAX_BANK_RAD
	bank_rad = lerpf(bank_rad, target_bank, clampf(BANK_RESPONSE * delta, 0.0, 1.0))
	var spd_turn_mult: float = clampf(airspeed / maxf(1.0, cruise_mps), 0.72, 1.28)
	yaw_rad = wrapf(yaw_rad - sx * turn_rate_rad * spd_turn_mult * delta, -PI, PI)

	# 3. Energy exchange: diving converts altitude -> forward airspeed; pulling up converts speed -> climb
	var sin_p: float = sin(pitch_rad)
	if sin_p < 0.0:
		# Nose down: gravity accelerates along glide path toward max_dive_mps
		var dive_accel: float = SOAR_GRAVITY * (-sin_p) * DIVE_ACCEL_GAIN
		airspeed += dive_accel * delta
		if dive_held:
			airspeed += 5.5 * delta
	elif sin_p > 0.0:
		# Nose up: climb drains kinetic energy back toward stall margin
		var climb_decel: float = SOAR_GRAVITY * sin_p * CLIMB_DECEL_GAIN
		airspeed -= climb_decel * delta

	# Aerodynamic drag pulls airspeed back gently toward cruise speed in neutral flight
	var drag_target: float = max_dive_mps if dive_held else cruise_mps
	var drag_strength: float = 0.28 if dive_held else (CRUISE_RETURN_DRAG if absf(pi) < 0.1 else 0.55)
	if airspeed > drag_target:
		airspeed = move_toward(airspeed, drag_target, (airspeed - drag_target) * drag_strength * delta + 1.2 * delta)
	elif not is_diving and absf(pi) < 0.1 and airspeed < cruise_mps:
		# Mild thrust recovery from wing efficiency so neutral glides cruise smoothly
		airspeed = move_toward(airspeed, cruise_mps, (cruise_mps - airspeed) * 0.90 * delta + 1.5 * delta)

	airspeed = clampf(airspeed, min_soar_spd, max_dive_mps)

	# 4. Forward horizontal velocity & aerodynamic vertical speed
	var horiz_frac: float = maxf(0.55, cos(pitch_rad))
	var fwd_spd: float = airspeed * horiz_frac
	var fwd: Vector3 = get_forward_dir()

	var vy_aero: float = -min_sink_mps
	if pitch_rad < NEUTRAL_PITCH_RAD - 0.05:
		var dive_sink: float = airspeed * sin_p - min_sink_mps * 0.45
		vy_aero = clampf(minf(-min_sink_mps, dive_sink), -max_dive_mps * 0.78, -min_sink_mps)
	elif pitch_rad > 0.04:
		var excess_ratio: float = clampf(
			(airspeed - cruise_mps * 0.62) / maxf(4.0, cruise_mps * 0.62),
			0.0,
			2.0
		)
		var climb_lift: float = sin_p * airspeed * CLIMB_LIFT_GAIN * clampf(excess_ratio, 0.0, 1.35)
		vy_aero = clampf(climb_lift - min_sink_mps, -min_sink_mps * 1.45, MAX_CLIMB_VY_MPS)
	else:
		# Subtle energy bonus when leveling out straight from a high-speed dive!
		var flare_bonus: float = clampf((airspeed - cruise_mps) / maxf(4.0, max_dive_mps - cruise_mps), 0.0, 1.0)
		vy_aero = -min_sink_mps * (1.0 - flare_bonus * 0.65)

	if stall_factor > 0.0:
		vy_aero -= stall_factor * min_sink_mps * 0.85

	# 5. Apply active thermal updraft lift, then decay once leaving vent
	var applied_updraft: float = current_updraft_lift
	var vy_final: float = clampf(vy_aero + applied_updraft, -max_dive_mps * 0.82, MAX_UPDRAFT_LIFT_MPS)
	if _updraft_hold_t > 0.0:
		_updraft_hold_t = maxf(0.0, _updraft_hold_t - delta)
		if _updraft_hold_t <= 0.0:
			_updraft_target_mps = 0.0
	else:
		current_updraft_lift = move_toward(current_updraft_lift, 0.0, UPDRAFT_DECAY_RATE * delta)

	var new_vel := Vector3(fwd.x * fwd_spd, vy_final, fwd.z * fwd_spd)
	last_stamina_cost = stamina_drain_per_s * delta

	return {
		"velocity": new_vel,
		"stamina_cost": last_stamina_cost,
		"pitch_rad": pitch_rad,
		"bank_rad": bank_rad,
		"airspeed": airspeed,
		"is_diving": is_diving,
		"updraft_lift": applied_updraft,
	}
