class_name ParkourModule
extends RefCounted

## Abyss Venture parkour module ported for Abyssal Vale (strictly typed, zero legacy deps).
##
## Owns:
##   1. Downhill Slide (C key: 0.60s burst, 1.4x start, downhill accel up to 1.85x,
##      capsule 1.12m, camera dip -0.34m, 8.0 stamina cost on flat/uphill, free downhill)
##   2. Bunny-Hop (0.12s jump buffer, 0.10s coyote time, 0.12s land carry window up to 1.65x)
##   3. Wall-Kick (off steep rock/cliff/build walls: 9.5 m/s out + 11.0 m/s up)
##   4. Air Slam (heavy attack midair: 24..36 m/s fast dive + height-scaled AoE shockwave)
##   5. Air-Slam -> Rocket-Slide cancel & fast air-dive into slide

signal air_slam_landed(pos: Vector3, drop_h: float, radius: float, damage: float)

# ============================================================
#  Tuning Constants (ported from Abyss Venture hero_movement.gd)
# ============================================================

# --- 1. Slide & Bullet-Jump ---
const SLIDE_DURATION_S: float = 0.60
const SLIDE_START_SPEED_MULT: float = 1.40
const SLIDE_END_SPEED_MULT: float = 0.72
const SLIDE_DOWNHILL_SPEED_CAP_MULT: float = 1.85
const SLIDE_DOWNHILL_SLOPE_MIN: float = 0.04
const SLIDE_DOWNHILL_ACCEL: float = 7.2
const SLIDE_DOWNHILL_TIME_EXTEND_MAX: float = 0.45
const SLIDE_UPHILL_BRAKE: float = 9.0
const SLIDE_MIN_RUN_RATIO: float = 0.35
const SLIDE_COOLDOWN_S: float = 0.45
const SLIDE_STAMINA_COST: float = 8.0
const SLIDE_STEER_RAD_PER_S: float = 4.5
const SLIDE_MIN_TIME_S: float = 0.14
const SLIDE_WALL_CANCEL_SPEED_RATIO: float = 0.32
const SLIDE_WALL_CANCEL_TIME_S: float = 0.08
const SLIDE_CAPSULE_HEIGHT: float = 1.12
const STAND_CAPSULE_HEIGHT: float = 1.80
const SLIDE_CAM_DIP_Y: float = -0.34
const SLIDE_FLOOR_SNAP: float = 0.48
const DEFAULT_FLOOR_SNAP: float = 0.38
const DIVE_SPEED: float = 19.0
const BULLET_JUMP_UP_VEL: float = 12.2
const BULLET_JUMP_CARRY_MULT: float = 1.55
const SLOPE_CREST_MIN_SPEED_MULT: float = 1.10
const SLOPE_CREST_MIN_RISE: float = 0.14
const SLOPE_CREST_MIN_LAUNCH_Y: float = 8.5
const SLOPE_CREST_MAX_LAUNCH_Y: float = 12.0
const SLOPE_CREST_COOLDOWN_S: float = 0.32

# --- 2. Bunny-Hop, Air Feel & Wall-Kick ---
const JUMP_BUFFER_S: float = 0.12
const COYOTE_TIME_S: float = 0.10
const BHOP_LAND_WINDOW_S: float = 0.12
const BHOP_SPEED_GAIN_MULT: float = 0.12
const BHOP_MAX_SPEED_MULT: float = 1.45
const SLIDE_HOP_CARRY_CAP_MULT: float = 1.65
const BHOP_MISS_DECAY_RATE: float = 22.0
const BHOP_BUFFER_MAX_HEIGHT: float = 0.65
const AIR_ACCEL: float = 45.0
const AIR_TURN_RAD_PER_S: float = 10.0
const AIR_STOP_DECEL: float = 14.0
const WALL_KICK_OUT_SPEED: float = 9.5
const WALL_KICK_UP_VEL: float = 11.0
const WALL_TOUCH_GRACE_S: float = 0.10
const MAX_ABS_HORIZ_SPEED: float = 26.0

# --- 3. Air Slam ---
const AIR_SLAM_MIN_HEIGHT: float = 0.22
const AIR_SLAM_FALL_SPEED: float = 24.0
const AIR_SLAM_MAX_FALL_SPEED: float = 36.0
const AIR_SLAM_DIVE_ACCEL: float = 20.0
const AIR_SLAM_HORIZ_KEEP: float = 0.45
const AIR_SLAM_MAX_AIR_S: float = 2.40
const AIR_SLAM_RECOVERY_S: float = 0.20
const AIR_SLAM_SLIDE_CANCEL_WINDOW_S: float = 0.18
const AIR_SLAM_LOW_HOP_MAX_HEIGHT: float = 2.5
const AIR_SLAM_HIGH_ALT_MIN_HEIGHT: float = 4.5
const AIR_SLAM_MAX_SCALE_HEIGHT: float = 14.5
const AIR_SLAM_COOLDOWN_S: float = 0.70
const AIR_SLAM_STAMINA_COST: float = 18.0
const AIR_SLAM_BASE_DAMAGE: float = 12.0
const AIR_SLAM_HEIGHT_DMG_CAP: float = 123.0
const AIR_SLAM_BASE_POISE: float = 16.0
const AIR_SLAM_MAX_POISE_BONUS: float = 100.0
const AIR_SLAM_BASE_RADIUS: float = 2.20
const AIR_SLAM_MAX_RADIUS: float = 7.50
const ROCKET_SLIDE_BASE_MULT: float = 1.75
const ROCKET_SLIDE_DROP_BONUS_PER_M: float = 0.06
const ROCKET_SLIDE_DROP_BONUS_CAP: float = 0.35

# --- 4. Camera FOV ---
const CAMERA_SPEED_FOV_MAX_DEG: float = 3.2
const CAMERA_SLIDE_FOV_DEG: float = 2.2
const AIR_SLAM_DIVE_FOV_PULL_MAX_DEG: float = 6.2
const AIR_SLAM_LAND_FOV_KICK_LOW_DEG: float = 1.2
const AIR_SLAM_LAND_FOV_KICK_MAX_DEG: float = 13.0

# ============================================================
#  Runtime State (strictly typed)
# ============================================================

# Slide state
var is_sliding: bool = false
var slide_time: float = 0.0
var slide_downhill_extend: float = 0.0
var slide_cooldown: float = 0.0
var slide_dir: Vector3 = Vector3.FORWARD
var slide_speed: float = 0.0
var diving: bool = false
var _slide_wall_stuck_t: float = 0.0
var _capsule_lowered: bool = false
var _prev_slide_slope: float = 0.0
var _was_sliding_on_floor: bool = false
var _slope_crest_cd: float = 0.0

# Bunny-hop / wall-kick state
var jump_buffer_timer: float = 0.0
var coyote_timer: float = 0.0
var bhop_land_timer: float = 0.0
var bhop_chain_count: int = 0
var carried_speed: float = 0.0
var _wall_kick_used: bool = false
var _wall_touch_grace: float = 0.0
var _last_wall_normal: Vector3 = Vector3.ZERO
var _last_kicked_normal: Vector3 = Vector3.ZERO
var _was_airborne: bool = false
var _jumped_this_air: bool = false
var last_movement_event: String = ""

# Air slam state
var is_air_slamming: bool = false
var is_slam_recovering: bool = false
var air_slam_time: float = 0.0
var air_slam_start_y: float = 0.0
var air_slam_cooldown: float = 0.0
var slam_slide_cancel_timer: float = 0.0
var last_slam_damage: float = 0.0
var last_slam_poise: float = 0.0
var last_slam_fall_height: float = 0.0
var last_slam_radius: float = 0.0
var last_slam_power: float = 0.0
var _air_slam_dmg_mult: float = 1.0

# Camera feedback state
var cam_dip_y: float = 0.0
var cam_speed_fov: float = 0.0
var pending_fov_kick: float = 0.0
var pending_trauma: float = 0.0

# Cached capsule reference (zero per-frame lookup)
var _cached_body_id: int = 0
var _cached_col_shape: CollisionShape3D = null
var _cached_capsule: CapsuleShape3D = null


static func compute_slam_power(drop_h: float) -> float:
	var h: float = maxf(0.0, drop_h)
	if h <= AIR_SLAM_LOW_HOP_MAX_HEIGHT:
		return 0.015 * clampf(h / AIR_SLAM_LOW_HOP_MAX_HEIGHT, 0.0, 1.0)
	var span: float = maxf(0.1, AIR_SLAM_MAX_SCALE_HEIGHT - AIR_SLAM_LOW_HOP_MAX_HEIGHT)
	var u: float = clampf((h - AIR_SLAM_LOW_HOP_MAX_HEIGHT) / span, 0.0, 1.0)
	var smooth_u: float = u * u * (3.0 - 2.0 * u)
	return 0.015 + 0.985 * (0.25 * u + 0.75 * smooth_u)


static func compute_slam_radius(drop_h: float) -> float:
	return lerpf(AIR_SLAM_BASE_RADIUS, AIR_SLAM_MAX_RADIUS, compute_slam_power(drop_h))


static func compute_slam_damage(drop_h: float, damage_mult: float = 1.0) -> float:
	return (AIR_SLAM_BASE_DAMAGE + AIR_SLAM_HEIGHT_DMG_CAP * compute_slam_power(drop_h)) * damage_mult


static func compute_slam_poise(drop_h: float) -> float:
	return AIR_SLAM_BASE_POISE + AIR_SLAM_MAX_POISE_BONUS * compute_slam_power(drop_h)


func reset(body: CharacterBody3D = null) -> void:
	is_sliding = false
	slide_time = 0.0
	slide_downhill_extend = 0.0
	slide_cooldown = 0.0
	slide_dir = Vector3.FORWARD
	slide_speed = 0.0
	diving = false
	_slide_wall_stuck_t = 0.0
	_prev_slide_slope = 0.0
	_was_sliding_on_floor = false
	_slope_crest_cd = 0.0

	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	bhop_land_timer = 0.0
	bhop_chain_count = 0
	carried_speed = 0.0
	_wall_kick_used = false
	_wall_touch_grace = 0.0
	_last_wall_normal = Vector3.ZERO
	_last_kicked_normal = Vector3.ZERO
	_was_airborne = false
	_jumped_this_air = false
	last_movement_event = ""

	is_air_slamming = false
	is_slam_recovering = false
	air_slam_time = 0.0
	air_slam_start_y = 0.0
	air_slam_cooldown = 0.0
	slam_slide_cancel_timer = 0.0
	last_slam_damage = 0.0
	last_slam_poise = 0.0
	last_slam_fall_height = 0.0
	last_slam_radius = 0.0
	last_slam_power = 0.0
	_air_slam_dmg_mult = 1.0

	cam_dip_y = 0.0
	cam_speed_fov = 0.0
	pending_fov_kick = 0.0
	pending_trauma = 0.0

	restore_capsule(body)
	if body != null:
		body.floor_snap_length = DEFAULT_FLOOR_SNAP


func is_action_active() -> bool:
	return is_sliding or is_air_slamming or is_slam_recovering


func has_coyote_jump() -> bool:
	return coyote_timer > 0.0 and not _jumped_this_air


func can_rocket_slide_cancel() -> bool:
	return slam_slide_cancel_timer > 0.0


func sample_downhill_slope(body: CharacterBody3D, dir: Vector3) -> float:
	if body != null and body.is_on_floor():
		var fn: Vector3 = body.get_floor_normal()
		return dir.x * fn.x + dir.z * fn.z
	return 0.0


## Requests a slide burst (or Rocket-Slide cancel right after Air-Slam, or air-dive if airborne).
## Returns {"started": bool, "stamina_cost": float, "event": String}.
func request_slide(
	body: CharacterBody3D,
	move_input: Vector3,
	facing_dir: Vector3,
	run_speed: float,
	current_stamina: float
) -> Dictionary:
	var fail_res: Dictionary = {"started": false, "stamina_cost": 0.0, "event": ""}
	if body == null:
		return fail_res

	# Air-Slam -> Rocket-Slide cancel window
	if slam_slide_cancel_timer > 0.0 and not is_sliding and not is_air_slamming:
		return _start_rocket_slide(body, move_input, facing_dir, run_speed)

	if is_sliding or is_air_slamming or is_slam_recovering:
		return fail_res

	if not body.is_on_floor():
		if not diving:
			diving = true
			jump_buffer_timer = 0.0
			body.velocity.y = minf(body.velocity.y, -DIVE_SPEED)
			last_movement_event = "air_dive"
			return {"started": true, "stamina_cost": 0.0, "event": "air_dive"}
		return fail_res

	if slide_cooldown > 0.001:
		return fail_res

	var hvel := Vector3(body.velocity.x, 0.0, body.velocity.z)
	var hspd: float = hvel.length()
	if hspd < run_speed * SLIDE_MIN_RUN_RATIO and move_input.length_squared() < 0.04:
		return fail_res

	var dir: Vector3 = move_input if move_input.length_squared() > 0.04 else (hvel / maxf(0.001, hspd))
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		dir = Vector3(facing_dir.x, 0.0, facing_dir.z)
	dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD

	var slope_now: float = sample_downhill_slope(body, dir)
	var is_downhill: bool = slope_now >= SLIDE_DOWNHILL_SLOPE_MIN
	var cost: float = 0.0 if is_downhill else SLIDE_STAMINA_COST
	if cost > 0.0 and current_stamina < cost:
		return fail_res

	is_sliding = true
	slide_time = 0.0
	slide_downhill_extend = 0.0
	_slide_wall_stuck_t = 0.0
	_prev_slide_slope = slope_now
	_was_sliding_on_floor = true
	slide_dir = dir
	var start_spd: float = maxf(run_speed * SLIDE_START_SPEED_MULT, hspd)
	slide_speed = minf(start_spd, minf(run_speed * SLIDE_DOWNHILL_SPEED_CAP_MULT, MAX_ABS_HORIZ_SPEED))
	carried_speed = maxf(carried_speed, slide_speed)
	body.velocity.x = slide_dir.x * slide_speed
	body.velocity.z = slide_dir.z * slide_speed
	body.floor_snap_length = SLIDE_FLOOR_SNAP
	lower_capsule(body)
	last_movement_event = "slide"
	return {"started": true, "stamina_cost": cost, "event": "slide"}


func _start_rocket_slide(
	body: CharacterBody3D,
	move_input: Vector3,
	facing_dir: Vector3,
	run_speed: float
) -> Dictionary:
	var dir: Vector3 = move_input if move_input.length_squared() > 0.04 else facing_dir
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD

	var slope_now: float = sample_downhill_slope(body, dir)
	var drop_bonus: float = clampf(last_slam_fall_height * ROCKET_SLIDE_DROP_BONUS_PER_M, 0.0, ROCKET_SLIDE_DROP_BONUS_CAP)
	var slope_bonus: float = clampf(slope_now * 0.85, 0.0, 0.35) if slope_now >= SLIDE_DOWNHILL_SLOPE_MIN else 0.0
	var rocket_mult: float = ROCKET_SLIDE_BASE_MULT + drop_bonus + slope_bonus

	is_slam_recovering = false
	is_air_slamming = false
	slam_slide_cancel_timer = 0.0
	slide_cooldown = 0.0
	is_sliding = true
	slide_time = 0.0
	slide_downhill_extend = 0.0
	_slide_wall_stuck_t = 0.0
	_prev_slide_slope = slope_now
	_was_sliding_on_floor = body.is_on_floor()
	slide_dir = dir
	slide_speed = minf(run_speed * rocket_mult, MAX_ABS_HORIZ_SPEED)
	carried_speed = slide_speed
	body.velocity.x = slide_dir.x * slide_speed
	body.velocity.z = slide_dir.z * slide_speed
	body.floor_snap_length = SLIDE_FLOOR_SNAP
	lower_capsule(body)
	pending_fov_kick = maxf(pending_fov_kick, 5.5)
	pending_trauma = minf(1.0, pending_trauma + 0.18)
	last_movement_event = "rocket_slide"
	return {"started": true, "stamina_cost": 0.0, "event": "rocket_slide"}


func cancel_slide(body: CharacterBody3D = null, start_cd: bool = true) -> void:
	if not is_sliding:
		return
	is_sliding = false
	if start_cd:
		slide_cooldown = maxf(slide_cooldown, SLIDE_COOLDOWN_S)
	_slide_wall_stuck_t = 0.0
	if body != null:
		body.floor_snap_length = DEFAULT_FLOOR_SNAP
		restore_capsule(body)


func cancel_all_actions(body: CharacterBody3D = null, keep_momentum: bool = false) -> void:
	cancel_slide(body, true)
	is_air_slamming = false
	is_slam_recovering = false
	air_slam_time = 0.0
	slam_slide_cancel_timer = 0.0
	diving = false
	_was_sliding_on_floor = false
	if not keep_momentum:
		carried_speed = 0.0
		bhop_chain_count = 0
		bhop_land_timer = 0.0
		jump_buffer_timer = 0.0


## Attempts a wall-kick away from `wall_normal` (steep rock/cliff/build wall).
func try_wall_kick(body: CharacterBody3D, wall_normal: Vector3 = Vector3.ZERO) -> bool:
	if body == null or body.is_on_floor() or is_air_slamming or is_slam_recovering:
		return false

	var n: Vector3 = wall_normal
	if n.length_squared() < 0.01:
		if _wall_touch_grace <= 0.0 or _last_wall_normal.length_squared() < 0.01:
			return false
		n = _last_wall_normal
	else:
		if absf(n.y) > 0.55:
			return false
		n = Vector3(n.x, 0.0, n.z)
		if n.length_squared() < 0.01:
			return false
		n = n.normalized()

	# Allow wall-kick once per floor contact, OR again when chaining onto an opposite-facing wall!
	if _wall_kick_used and _last_kicked_normal.length_squared() > 0.5 and n.dot(_last_kicked_normal) > -0.25:
		return false

	diving = false
	cancel_slide(body, false)
	body.velocity.x = n.x * WALL_KICK_OUT_SPEED
	body.velocity.z = n.z * WALL_KICK_OUT_SPEED
	body.velocity.y = WALL_KICK_UP_VEL
	body.floor_snap_length = 0.0
	carried_speed = maxf(carried_speed, WALL_KICK_OUT_SPEED)
	_wall_kick_used = true
	_last_kicked_normal = n
	_wall_touch_grace = 0.0
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	_jumped_this_air = true
	pending_fov_kick = maxf(pending_fov_kick, 3.2)
	last_movement_event = "wall_kick"
	return true


## Queues or executes a grounded/coyote/slide-vault jump, bhop, or wall-kick.
## Returns {"jumped": bool, "stamina_cost": float, "event": String}.
func queue_jump(
	body: CharacterBody3D,
	move_input: Vector3,
	run_speed: float,
	jump_velocity: float,
	jump_stamina_cost: float,
	current_stamina: float,
	height_above_floor: float
) -> Dictionary:
	var no_jump: Dictionary = {"jumped": false, "stamina_cost": 0.0, "event": ""}
	if body == null or is_air_slamming or is_slam_recovering:
		return no_jump

	var can_ground_jump: bool = body.is_on_floor() or (coyote_timer > 0.0 and not _jumped_this_air)
	if can_ground_jump:
		return _execute_jump(body, move_input, run_speed, jump_velocity, jump_stamina_cost, current_stamina)

	# Airborne priority: 1) Wall-Kick, 2) Near-ground bhop buffer
	if try_wall_kick(body):
		return {"jumped": true, "stamina_cost": 0.0, "event": "wall_kick"}

	if body.velocity.y < -2.0 and height_above_floor <= BHOP_BUFFER_MAX_HEIGHT:
		jump_buffer_timer = JUMP_BUFFER_S
		return no_jump

	jump_buffer_timer = JUMP_BUFFER_S
	return no_jump


func _execute_jump(
	body: CharacterBody3D,
	move_input: Vector3,
	run_speed: float,
	jump_velocity: float,
	jump_stamina_cost: float,
	current_stamina: float
) -> Dictionary:
	if current_stamina < jump_stamina_cost:
		return {"jumped": false, "stamina_cost": 0.0, "event": ""}

	var was_sliding: bool = is_sliding
	var launch_slide_spd: float = slide_speed
	var launch_slide_dir: Vector3 = slide_dir
	if was_sliding:
		cancel_slide(body, true)

	body.velocity.y = BULLET_JUMP_UP_VEL if was_sliding else jump_velocity
	body.floor_snap_length = 0.0
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	_jumped_this_air = true

	var bhop_cap: float = minf(run_speed * BHOP_MAX_SPEED_MULT, MAX_ABS_HORIZ_SPEED)
	var slide_hop_cap: float = minf(run_speed * SLIDE_HOP_CARRY_CAP_MULT, MAX_ABS_HORIZ_SPEED)

	var hvel := Vector3(body.velocity.x, 0.0, body.velocity.z)
	var cur_hspd: float = hvel.length()
	var move_dir: Vector3 = move_input if move_input.length_squared() > 0.04 else (hvel / maxf(0.001, cur_hspd) if cur_hspd > 0.2 else Vector3.ZERO)
	if was_sliding and move_dir.length_squared() < 0.01:
		move_dir = launch_slide_dir

	var out_spd: float = cur_hspd
	var event: String = "jump"
	if was_sliding:
		out_spd = clampf(maxf(run_speed * BULLET_JUMP_CARRY_MULT, maxf(launch_slide_spd, cur_hspd)), run_speed * BULLET_JUMP_CARRY_MULT, slide_hop_cap)
		bhop_chain_count = maxi(1, bhop_chain_count + 1)
		carried_speed = out_spd
		pending_fov_kick = maxf(pending_fov_kick, 5.2)
		event = "bullet_jump"
	elif bhop_land_timer > 0.0 and maxf(carried_speed, cur_hspd) >= run_speed * 0.70 and move_dir.length_squared() > 0.01:
		var base_carry: float = maxf(carried_speed, maxf(cur_hspd, run_speed))
		out_spd = minf(base_carry + run_speed * BHOP_SPEED_GAIN_MULT, bhop_cap)
		bhop_chain_count += 1
		carried_speed = out_spd
		event = "bhop"
	else:
		bhop_chain_count = 0
		carried_speed = out_spd

	bhop_land_timer = 0.0
	if move_dir.length_squared() > 0.01 and out_spd > 0.1:
		move_dir = Vector3(move_dir.x, 0.0, move_dir.z).normalized()
		body.velocity.x = move_dir.x * out_spd
		body.velocity.z = move_dir.z * out_spd

	last_movement_event = event
	return {"jumped": true, "stamina_cost": jump_stamina_cost, "event": event}


func can_air_slam(body: CharacterBody3D, height_above_floor: float) -> bool:
	if body == null or is_air_slamming or is_slam_recovering or air_slam_cooldown > 0.001:
		return false
	if body.is_on_floor():
		return false
	if _jumped_this_air:
		return true
	return height_above_floor >= AIR_SLAM_MIN_HEIGHT


## Starts an airborne heavy-attack Air Slam fast dive (24..36 m/s).
## Returns {"started": bool, "stamina_cost": float}.
func request_air_slam(
	body: CharacterBody3D,
	run_speed: float,
	current_stamina: float,
	height_above_floor: float,
	damage_mult: float = 1.0
) -> Dictionary:
	if not can_air_slam(body, height_above_floor) or current_stamina < AIR_SLAM_STAMINA_COST:
		return {"started": false, "stamina_cost": 0.0}

	cancel_slide(body, true)
	diving = false
	is_air_slamming = true
	is_slam_recovering = false
	air_slam_time = 0.0
	air_slam_start_y = body.global_position.y
	air_slam_cooldown = AIR_SLAM_COOLDOWN_S
	_air_slam_dmg_mult = maxf(0.1, damage_mult)

	var hvel := Vector2(body.velocity.x, body.velocity.z) * AIR_SLAM_HORIZ_KEEP
	var max_dive_h: float = run_speed * 0.85
	if hvel.length() > max_dive_h:
		hvel = hvel.normalized() * max_dive_h
	body.velocity.x = hvel.x
	body.velocity.z = hvel.y
	body.velocity.y = -AIR_SLAM_FALL_SPEED
	last_movement_event = "air_slam_start"
	return {"started": true, "stamina_cost": AIR_SLAM_STAMINA_COST}


func tick_pre_move(body: CharacterBody3D, move_input: Vector3, run_speed: float, delta: float) -> void:
	if slide_cooldown > 0.0:
		slide_cooldown = maxf(0.0, slide_cooldown - delta)
	if air_slam_cooldown > 0.0:
		air_slam_cooldown = maxf(0.0, air_slam_cooldown - delta)
	if slam_slide_cancel_timer > 0.0:
		slam_slide_cancel_timer = maxf(0.0, slam_slide_cancel_timer - delta)
	if _wall_touch_grace > 0.0:
		_wall_touch_grace = maxf(0.0, _wall_touch_grace - delta)
	if _slope_crest_cd > 0.0:
		_slope_crest_cd = maxf(0.0, _slope_crest_cd - delta)
	if jump_buffer_timer > 0.0:
		jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
	if bhop_land_timer > 0.0:
		bhop_land_timer = maxf(0.0, bhop_land_timer - delta)
		if bhop_land_timer <= 0.0:
			bhop_chain_count = 0

	if body == null:
		return

	# Smooth camera dip during slide
	var target_dip: float = SLIDE_CAM_DIP_Y if is_sliding else 0.0
	cam_dip_y = lerpf(cam_dip_y, target_dip, clampf(16.0 * delta, 0.0, 1.0))

	# Coyote time tracking
	if body.is_on_floor() and body.velocity.y <= 0.5:
		coyote_timer = COYOTE_TIME_S
		_jumped_this_air = false
	elif coyote_timer > 0.0:
		coyote_timer = maxf(0.0, coyote_timer - delta)

	# Active parkour state overrides
	if is_air_slamming:
		air_slam_time += delta
		var target_fall: float = minf(AIR_SLAM_FALL_SPEED + air_slam_time * AIR_SLAM_DIVE_ACCEL, AIR_SLAM_MAX_FALL_SPEED)
		body.velocity.y = minf(body.velocity.y, -target_fall)
		if air_slam_time >= AIR_SLAM_MAX_AIR_S:
			is_air_slamming = false
			is_slam_recovering = false
	elif is_slam_recovering:
		air_slam_time += delta
		body.velocity.x = move_toward(body.velocity.x, 0.0, 32.0 * delta)
		body.velocity.z = move_toward(body.velocity.z, 0.0, 32.0 * delta)
		if air_slam_time >= AIR_SLAM_RECOVERY_S:
			is_slam_recovering = false
	elif is_sliding:
		_tick_slide(body, move_input, run_speed, delta)


## Handles ground/air horizontal locomotion with bunny-hop momentum retention and air steering.
func handle_locomotion(
	body: CharacterBody3D,
	move_input: Vector3,
	base_speed: float,
	delta: float
) -> void:
	if body == null or is_sliding or is_air_slamming or is_slam_recovering:
		return

	var on_floor: bool = body.is_on_floor() and body.velocity.y <= 0.5
	var hvel := Vector2(body.velocity.x, body.velocity.z)
	var cur_spd: float = hvel.length()

	if on_floor:
		var accel: float = 72.0
		var decel: float = 85.0
		if move_input.length_squared() > 0.01:
			var wish_v := Vector2(move_input.x, move_input.z).normalized()
			if cur_spd > base_speed + 0.05 and hvel.dot(wish_v) > 0.0:
				var keep_spd: float = cur_spd
				if bhop_land_timer <= 0.0:
					keep_spd = move_toward(cur_spd, base_speed, BHOP_MISS_DECAY_RATE * delta)
				var steer_dir: Vector2 = hvel.normalized().lerp(wish_v, clampf(24.0 * delta, 0.0, 1.0)).normalized()
				hvel = steer_dir * keep_spd
				carried_speed = keep_spd
			else:
				var target_vel: Vector2 = wish_v * base_speed
				var rate: float = decel if hvel.dot(target_vel) < 0.0 else accel
				hvel = hvel.move_toward(target_vel, rate * delta)
				carried_speed = hvel.length()
		else:
			hvel = hvel.move_toward(Vector2.ZERO, decel * delta)
			carried_speed = hvel.length()
	else:
		if move_input.length_squared() > 0.01:
			var wish_v := Vector2(move_input.x, move_input.z).normalized()
			if cur_spd > base_speed + 0.1:
				var cur_dir: Vector2 = hvel / cur_spd
				if cur_dir.dot(wish_v) < -0.2:
					hvel = hvel.move_toward(wish_v * base_speed, AIR_ACCEL * delta)
				else:
					var ang_diff: float = cur_dir.angle_to(wish_v)
					var max_step: float = AIR_TURN_RAD_PER_S * delta
					hvel = cur_dir.rotated(clampf(ang_diff, -max_step, max_step)) * cur_spd
			else:
				hvel = hvel.move_toward(wish_v * base_speed, AIR_ACCEL * delta)
		else:
			hvel = hvel.move_toward(Vector2.ZERO, AIR_STOP_DECEL * delta)

	var hlen: float = hvel.length()
	if hlen > MAX_ABS_HORIZ_SPEED:
		hvel *= MAX_ABS_HORIZ_SPEED / hlen
	body.velocity.x = hvel.x
	body.velocity.z = hvel.y


func _tick_slide(body: CharacterBody3D, move_input: Vector3, run_speed: float, delta: float) -> void:
	if slide_time >= SLIDE_MIN_TIME_S and (move_input.length_squared() <= 0.04 or move_input.dot(slide_dir) < -0.25):
		cancel_slide(body, true)
		handle_locomotion(body, move_input, run_speed, delta)
		return

	if move_input.length_squared() > 0.04:
		var cur_yaw: float = atan2(slide_dir.x, slide_dir.z)
		var want_yaw: float = atan2(move_input.x, move_input.z)
		var diff: float = wrapf(want_yaw - cur_yaw, -PI, PI)
		var new_yaw: float = cur_yaw + clampf(diff, -SLIDE_STEER_RAD_PER_S * delta, SLIDE_STEER_RAD_PER_S * delta)
		slide_dir = Vector3(sin(new_yaw), 0.0, cos(new_yaw)).normalized()

	var downhill_slope: float = sample_downhill_slope(body, slide_dir)
	if _slope_crest_cd <= 0.0 and slide_speed >= run_speed * SLOPE_CREST_MIN_SPEED_MULT and _prev_slide_slope <= -SLOPE_CREST_MIN_RISE and downhill_slope >= -0.02:
		_trigger_slope_crest_launch(body, -_prev_slide_slope)
		return
	_prev_slide_slope = downhill_slope
	_was_sliding_on_floor = body.is_on_floor()

	var on_downhill: bool = downhill_slope >= SLIDE_DOWNHILL_SLOPE_MIN
	if on_downhill and slide_downhill_extend < SLIDE_DOWNHILL_TIME_EXTEND_MAX:
		var dt_ext: float = minf(delta * 0.62, SLIDE_DOWNHILL_TIME_EXTEND_MAX - slide_downhill_extend)
		slide_downhill_extend += dt_ext
		slide_time += delta - dt_ext
	else:
		slide_time += delta

	var u: float = clampf(slide_time / SLIDE_DURATION_S, 0.0, 1.0)
	var curve_spd: float = run_speed * lerpf(SLIDE_START_SPEED_MULT, SLIDE_END_SPEED_MULT, u * u)
	if on_downhill:
		var max_dh: float = minf(run_speed * SLIDE_DOWNHILL_SPEED_CAP_MULT, MAX_ABS_HORIZ_SPEED)
		slide_speed = minf(maxf(slide_speed + SLIDE_DOWNHILL_ACCEL * downhill_slope * delta * 3.0, curve_spd), max_dh)
	elif downhill_slope < -0.10:
		slide_speed = maxf(run_speed * SLIDE_END_SPEED_MULT, minf(slide_speed, curve_spd) - SLIDE_UPHILL_BRAKE * delta)
	else:
		slide_speed = minf(curve_spd, MAX_ABS_HORIZ_SPEED)

	carried_speed = maxf(carried_speed, slide_speed)
	body.velocity.x = slide_dir.x * slide_speed
	body.velocity.z = slide_dir.z * slide_speed

	if slide_time >= SLIDE_DURATION_S:
		cancel_slide(body, true)


func _trigger_slope_crest_launch(body: CharacterBody3D, up_slope: float) -> void:
	var launch_dir: Vector3 = slide_dir
	var launch_spd: float = slide_speed
	cancel_slide(body, false)
	_was_sliding_on_floor = false
	_prev_slide_slope = 0.0
	_slope_crest_cd = SLOPE_CREST_COOLDOWN_S
	var up_v: float = clampf(launch_spd * 0.52 + maxf(0.1, up_slope) * 9.0, SLOPE_CREST_MIN_LAUNCH_Y, SLOPE_CREST_MAX_LAUNCH_Y)
	body.velocity.x = launch_dir.x * minf(launch_spd, MAX_ABS_HORIZ_SPEED)
	body.velocity.z = launch_dir.z * minf(launch_spd, MAX_ABS_HORIZ_SPEED)
	body.velocity.y = maxf(body.velocity.y, up_v)
	carried_speed = maxf(carried_speed, launch_spd)
	_wall_kick_used = false
	_jumped_this_air = true
	pending_fov_kick = maxf(pending_fov_kick, 4.4)
	last_movement_event = "slope_crest"


## Call right after CharacterBody3D.move_and_slide().
## Returns {"slam_landed": bool, "buffered_jump_ready": bool, "auto_slide_dive": bool}.
func tick_post_move(
	body: CharacterBody3D,
	pre_move_vel: Vector3,
	move_input: Vector3,
	run_speed: float,
	delta: float
) -> Dictionary:
	var res: Dictionary = {"slam_landed": false, "buffered_jump_ready": false, "auto_slide_dive": false}
	if body == null:
		return res

	var on_floor: bool = body.is_on_floor()

	# Floor snap management
	if on_floor and body.velocity.y <= 0.1 and not is_sliding:
		body.floor_snap_length = DEFAULT_FLOOR_SNAP
	elif not on_floor and body.velocity.y > 0.2:
		body.floor_snap_length = 0.0

	# Steep rock/cliff/build wall detection for Wall-Kick
	if not on_floor and body.is_on_wall():
		var wn: Vector3 = body.get_wall_normal()
		if absf(wn.y) <= 0.55 and body.velocity.y < 8.5:
			var flat_wn := Vector3(wn.x, 0.0, wn.z)
			if flat_wn.length_squared() > 0.01:
				_last_wall_normal = flat_wn.normalized()
				_wall_touch_grace = WALL_TOUCH_GRACE_S

	# Ramp-crest launch when flying off upward lip mid-slide
	if is_sliding and _was_sliding_on_floor and not on_floor and _slope_crest_cd <= 0.0:
		if slide_speed >= run_speed * SLOPE_CREST_MIN_SPEED_MULT and _prev_slide_slope <= -SLOPE_CREST_MIN_RISE:
			_trigger_slope_crest_launch(body, -_prev_slide_slope)
	if is_sliding:
		_was_sliding_on_floor = on_floor

	# Wall deflection / head-on cancel while sliding
	if is_sliding and body.get_slide_collision_count() > 0:
		var blocked_head_on: bool = false
		for ci: int in range(body.get_slide_collision_count()):
			var col: KinematicCollision3D = body.get_slide_collision(ci)
			if col == null:
				continue
			var cn: Vector3 = col.get_normal()
			if cn.y < 0.35:
				var flat_n := Vector3(cn.x, 0.0, cn.z)
				if flat_n.length_squared() > 0.01:
					flat_n = flat_n.normalized()
					var dot_w: float = slide_dir.dot(flat_n)
					if dot_w < -0.68:
						blocked_head_on = true
						break
					elif dot_w < -0.10:
						var tang: Vector3 = slide_dir - flat_n * dot_w
						if tang.length_squared() > 0.04:
							slide_dir = tang.normalized()
		var actual_hspd: float = Vector2(body.velocity.x, body.velocity.z).length()
		if blocked_head_on or actual_hspd < slide_speed * SLIDE_WALL_CANCEL_SPEED_RATIO:
			_slide_wall_stuck_t += delta
			if _slide_wall_stuck_t >= SLIDE_WALL_CANCEL_TIME_S or blocked_head_on:
				cancel_slide(body, true)
		else:
			_slide_wall_stuck_t = 0.0
	else:
		_slide_wall_stuck_t = 0.0

	# Air Slam landing shockwave
	if is_air_slamming and on_floor:
		_trigger_air_slam_impact(body.global_position)
		res["slam_landed"] = true

	# Landing detection -> bhop window + refresh wall-kick
	if on_floor and _was_airborne:
		_wall_kick_used = false
		_last_kicked_normal = Vector3.ZERO
		_wall_touch_grace = 0.0
		if not is_air_slamming and not is_slam_recovering:
			carried_speed = Vector2(pre_move_vel.x, pre_move_vel.z).length()
			bhop_land_timer = BHOP_LAND_WINDOW_S
			if diving:
				diving = false
				slide_cooldown = 0.0
				if move_input.length_squared() > 0.04:
					res["auto_slide_dive"] = true
			if jump_buffer_timer > 0.0:
				res["buffered_jump_ready"] = true
	_was_airborne = not on_floor

	# Dynamic camera speed FOV
	var hspd: float = Vector2(body.velocity.x, body.velocity.z).length()
	var target_fov: float = 0.0
	if is_air_slamming:
		var fall_u: float = clampf((-body.velocity.y - AIR_SLAM_FALL_SPEED) / maxf(1.0, AIR_SLAM_MAX_FALL_SPEED - AIR_SLAM_FALL_SPEED), 0.0, 1.0)
		target_fov = -AIR_SLAM_DIVE_FOV_PULL_MAX_DEG * (0.45 + 0.55 * fall_u)
	elif is_sliding:
		target_fov = CAMERA_SLIDE_FOV_DEG + clampf((hspd - run_speed) / maxf(1.0, run_speed), 0.0, 1.0) * CAMERA_SPEED_FOV_MAX_DEG
	elif hspd > run_speed * 1.08:
		target_fov = clampf((hspd - run_speed * 1.08) / maxf(1.0, run_speed * 0.75), 0.0, 1.0) * CAMERA_SPEED_FOV_MAX_DEG
	cam_speed_fov = lerpf(cam_speed_fov, target_fov, clampf(10.0 * delta, 0.0, 1.0))

	return res


func trigger_slam_impact_at(pos: Vector3) -> void:
	_trigger_air_slam_impact(pos)


func _trigger_air_slam_impact(impact_pos: Vector3) -> void:
	is_air_slamming = false
	is_slam_recovering = true
	air_slam_time = 0.0
	slam_slide_cancel_timer = AIR_SLAM_SLIDE_CANCEL_WINDOW_S
	carried_speed = 0.0
	bhop_chain_count = 0
	bhop_land_timer = 0.0
	_wall_kick_used = false
	_last_kicked_normal = Vector3.ZERO

	var drop_h: float = maxf(0.0, air_slam_start_y - impact_pos.y)
	last_slam_fall_height = drop_h
	var power: float = compute_slam_power(drop_h)
	last_slam_power = power
	var radius: float = lerpf(AIR_SLAM_BASE_RADIUS, AIR_SLAM_MAX_RADIUS, power)
	var damage: float = (AIR_SLAM_BASE_DAMAGE + AIR_SLAM_HEIGHT_DMG_CAP * power) * _air_slam_dmg_mult
	var poise: float = AIR_SLAM_BASE_POISE + AIR_SLAM_MAX_POISE_BONUS * power
	last_slam_radius = radius
	last_slam_damage = damage
	last_slam_poise = poise

	var is_low: bool = drop_h < AIR_SLAM_LOW_HOP_MAX_HEIGHT
	pending_fov_kick = maxf(pending_fov_kick, AIR_SLAM_LAND_FOV_KICK_LOW_DEG if is_low else lerpf(AIR_SLAM_LAND_FOV_KICK_LOW_DEG, AIR_SLAM_LAND_FOV_KICK_MAX_DEG, power))
	pending_trauma = minf(1.0, pending_trauma + (0.07 if is_low else lerpf(0.18, 0.58, power)))
	last_movement_event = "air_slam_landed"
	air_slam_landed.emit(impact_pos, drop_h, radius, damage)


func _resolve_capsule(body: CharacterBody3D) -> void:
	if body == null:
		return
	var bid: int = body.get_instance_id()
	if _cached_body_id == bid and _cached_capsule != null and is_instance_valid(_cached_col_shape):
		return
	_cached_body_id = bid
	_cached_col_shape = null
	_cached_capsule = null
	for child: Node in body.get_children():
		if child is CollisionShape3D:
			var cs := child as CollisionShape3D
			if cs.shape is CapsuleShape3D:
				_cached_col_shape = cs
				_cached_capsule = cs.shape as CapsuleShape3D
				return


func lower_capsule(body: CharacterBody3D) -> void:
	_resolve_capsule(body)
	if _cached_capsule != null and _cached_col_shape != null and not _capsule_lowered:
		_cached_capsule.height = SLIDE_CAPSULE_HEIGHT
		_cached_col_shape.position.y = SLIDE_CAPSULE_HEIGHT * 0.5
		_capsule_lowered = true


func restore_capsule(body: CharacterBody3D) -> void:
	if body != null:
		_resolve_capsule(body)
	if _cached_capsule != null and _cached_col_shape != null and _capsule_lowered:
		_cached_capsule.height = STAND_CAPSULE_HEIGHT
		_cached_col_shape.position.y = STAND_CAPSULE_HEIGHT * 0.5
	_capsule_lowered = false


func consume_fov_kick() -> float:
	var val: float = pending_fov_kick
	pending_fov_kick = 0.0
	return val


func consume_trauma() -> float:
	var val: float = pending_trauma
	pending_trauma = 0.0
	return val
