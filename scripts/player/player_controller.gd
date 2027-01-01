class_name PlayerController
extends CharacterBody3D

## Local co-op survival player controller for Abyssal Vale.
## Integrates GliderModule (3-tier soaring + thermals) and ParkourModule (slide, bhop,
## wall-kick, air slam) with stamina/HP/stagger/rested/encumbrance, camera boom, interact
## ray, bed respawn, optional MeleeCombat/BowCombat/PlayerRig children, and ENet state sync.
##
## STRICT NO-ABILITY DESIGN: zero active skills, zero mana bar, zero ultimates.
## Fully headless-safe: instantiates and steps physics cleanly without input devices,
## mouse capture, or a PlayerRig child present.

signal stats_changed(hp: float, max_hp: float, stamina: float, max_stamina: float, stagger: float, max_stagger: float)
signal interacted(target: Node)
signal air_slam_landed(pos: Vector3, drop_h: float, radius: float, damage: float)
signal died(pos: Vector3)

const GliderMod := preload("res://scripts/player/glider_module.gd")
const ParkourMod := preload("res://scripts/player/parkour_module.gd")

const CAPSULE_RADIUS: float = 0.38
const CAPSULE_HEIGHT: float = 1.80
const MAX_GROUND_PROBE_M: float = 48.0
const FALL_DAMAGE_SAFE_HEIGHT_M: float = 7.5
const FALL_DAMAGE_PER_M: float = 4.5
const STAGGER_DURATION_S: float = 1.18
const POISE_DECAY_PER_S: float = 12.0
const POISE_DECAY_DELAY_S: float = 2.0
const MAX_CAMERA_PITCH_RAD: float = 1.18
const MIN_CAMERA_PITCH_RAD: float = -1.25
const DEFAULT_SPAWN_POS: Vector3 = Vector3(0.0, 2.0, 0.0)
const NET_SNAP_DIST_M: float = 6.0
const NET_BLEND_DIST_M: float = 1.8

# --- Identity & Network ---
@export var is_local_player: bool = true
@export var peer_id: int = 1
@export var player_name: String = "Wanderer"

# --- Vital Stats (NO mana, NO abilities, NO ultimates) ---
@export var base_max_hp: float = 120.0
@export var base_max_stamina: float = 100.0
@export var max_hp: float = 120.0
@export var current_hp: float = 120.0
@export var max_stamina: float = 100.0
@export var current_stamina: float = 100.0
@export var max_poise: float = 48.0
@export var current_poise: float = 0.0
@export var armor_rating: float = 0.0

# --- Stamina & Rested / Food Multipliers ---
@export var stamina_regen_idle: float = 40.0
@export var stamina_regen_block: float = 15.0
@export var stamina_regen_delay_s: float = 0.55
@export var rested_stamina_regen_mult: float = 1.0
@export var food_stamina_regen_mult: float = 1.0
@export var rested_hp_regen_per_s: float = 0.0
@export var is_rested: bool = false

# --- Locomotion Tuning (ported from Abyss Venture warrior.gd) ---
@export var base_move_speed: float = 7.2
@export var sprint_speed_mult: float = 1.48
@export var sprint_stamina_per_s: float = 9.0
@export var block_move_speed: float = 3.91
@export var jump_velocity: float = 8.4
@export var jump_stamina_cost: float = 10.0
@export var gravity_force: float = 28.0
@export var encumbrance_ratio: float = 0.0
@export var interact_range_m: float = 3.6

# --- Camera Boom ---
@export var mouse_sensitivity: float = 0.0024
@export var base_fov_deg: float = 72.0
@export var camera_distance: float = 5.4
@export var camera_shoulder_offset: Vector3 = Vector3(0.65, 1.65, 0.0)
@export var auto_capture_mouse: bool = false
@export var input_enabled: bool = true

# --- Live State ---
var flight_state: String = "ground"
var speed_kmh: float = 0.0
var current_updraft_lift: float = 0.0
var body_yaw: float = 0.0
var camera_yaw: float = 0.0
var camera_pitch: float = -0.22
var camera_trauma: float = 0.0
var fov_kick: float = 0.0
var hitstop_timer: float = 0.0
var stagger_timer: float = 0.0
var is_dead: bool = false
var is_sprinting: bool = false
var is_blocking: bool = false
var is_sliding: bool = false

# --- Equipment & Spawn ---
var glider_tier: int = 1
var glider_quality: int = 1
var lantern_tier: int = 1
var equipped_weapon_id: String = ""
var equipped_shield_id: String = ""
var bed_spawn_pos: Vector3 = DEFAULT_SPAWN_POS
var has_bed_spawn: bool = false

# --- Submodules ---
var glider: GliderMod = GliderMod.new()
var parkour: ParkourMod = ParkourMod.new()

# --- Optional Children (never required for headless physics) ---
var collision_shape: CollisionShape3D = null
var camera_pivot: Node3D = null
var spring_arm: SpringArm3D = null
var camera_3d: Camera3D = null
var melee_combat: Node = null
var bow_combat: Node = null
var player_rig: Node3D = null

# --- Internal Timers & Tracking ---
var _stamina_regen_delay: float = 0.0
var _poise_decay_delay: float = 0.0
var _jump_tap_timer: float = 0.0
var _air_peak_y: float = 0.0
var _was_grounded: bool = true
var _was_gliding: bool = false
var _last_emit_hp: float = -1.0
var _last_emit_sta: float = -1.0
var _last_emit_poise: float = -1.0
var _combat_state: String = "idle"
var _attack_key: String = ""
var _shake_phase: float = 0.0
var _stats_dirty: bool = true
var _weapon_damage_mult: float = 1.0
var _bow_draw_move_mult: float = 1.0
var _rng_seed: int = 1


func _init() -> void:
	floor_snap_length = ParkourMod.DEFAULT_FLOOR_SNAP
	floor_max_angle = deg_to_rad(52.0)
	collision_layer = 2
	collision_mask = 1


func _ready() -> void:
	add_to_group(Contracts.GRP_PLAYER)
	_ensure_collision_shape()
	_ensure_camera_boom()
	_discover_optional_children()

	if not parkour.air_slam_landed.is_connected(_on_parkour_air_slam_landed):
		parkour.air_slam_landed.connect(_on_parkour_air_slam_landed)

	if glider_tier <= 0:
		glider.set_equipped(false)
	else:
		glider.set_tier(glider_tier, glider_quality)
		glider.set_equipped(true)
	_air_peak_y = global_position.y
	body_yaw = rotation.y
	if camera_yaw == 0.0 and body_yaw != 0.0:
		camera_yaw = body_yaw

	if auto_capture_mouse and is_local_player and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_sync_rig_equipment()
	_emit_stats(true)


func _ensure_collision_shape() -> void:
	for child: Node in get_children():
		if child is CollisionShape3D:
			var existing := child as CollisionShape3D
			if existing.shape is CapsuleShape3D:
				collision_shape = existing
				return
	var cs := CollisionShape3D.new()
	cs.name = "BodyCapsule"
	var cap := CapsuleShape3D.new()
	cap.radius = CAPSULE_RADIUS
	cap.height = CAPSULE_HEIGHT
	cs.shape = cap
	cs.position = Vector3(0.0, CAPSULE_HEIGHT * 0.5, 0.0)
	add_child(cs)
	collision_shape = cs


func _ensure_camera_boom() -> void:
	var existing_pivot: Node = get_node_or_null("CameraPivot")
	if existing_pivot is Node3D:
		camera_pivot = existing_pivot as Node3D
		spring_arm = camera_pivot.get_node_or_null("SpringArm3D") as SpringArm3D
		if spring_arm != null:
			camera_3d = spring_arm.get_node_or_null("Camera3D") as Camera3D
		return

	if not is_local_player:
		return

	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position = camera_shoulder_offset
	add_child(camera_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.name = "SpringArm3D"
	spring_arm.spring_length = camera_distance
	spring_arm.margin = 0.28
	spring_arm.collision_mask = 1
	camera_pivot.add_child(spring_arm)

	camera_3d = Camera3D.new()
	camera_3d.name = "Camera3D"
	camera_3d.fov = base_fov_deg
	camera_3d.far = 3000.0
	camera_3d.current = DisplayServer.get_name() != "headless"
	spring_arm.add_child(camera_3d)


func _discover_optional_children() -> void:
	if melee_combat == null:
		melee_combat = get_node_or_null("MeleeCombat")
		if melee_combat != null:
			_bind_melee_signals(melee_combat)
	if bow_combat == null:
		bow_combat = get_node_or_null("BowCombat")
		if bow_combat != null and bow_combat.has_method("setup"):
			bow_combat.call("setup", self, peer_id)
	if player_rig == null:
		var rig_node: Node = get_node_or_null("PlayerRig")
		if rig_node is Node3D:
			player_rig = rig_node as Node3D


func bind_components(p_rig: Node3D = null, p_melee: Node = null, p_bow: Node = null) -> void:
	if p_rig != null:
		player_rig = p_rig
		_sync_rig_equipment()
	if p_melee != null:
		melee_combat = p_melee
		_bind_melee_signals(melee_combat)
	if p_bow != null:
		bow_combat = p_bow
		if bow_combat.has_method("setup"):
			bow_combat.call("setup", self, peer_id)


func _bind_melee_signals(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.has_method("setup"):
		node.call("setup", self, peer_id, max_hp, max_stamina)
	if node.has_signal("hitstop_requested") and not node.is_connected("hitstop_requested", Callable(self, "_on_hitstop_requested")):
		node.connect("hitstop_requested", Callable(self, "_on_hitstop_requested"))
	if node.has_signal("swing_started") and not node.is_connected("swing_started", Callable(self, "_on_swing_started")):
		node.connect("swing_started", Callable(self, "_on_swing_started"))
	if node.has_signal("guard_crushed") and not node.is_connected("guard_crushed", Callable(self, "_on_guard_crushed")):
		node.connect("guard_crushed", Callable(self, "_on_guard_crushed"))
	if node.has_signal("parry_landed") and not node.is_connected("parry_landed", Callable(self, "_on_parry_landed")):
		node.connect("parry_landed", Callable(self, "_on_parry_landed"))


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_player or not input_enabled or is_dead:
		return
	if event is InputEventMouseMotion:
		if auto_capture_mouse or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mm := event as InputEventMouseMotion
			camera_yaw = wrapf(camera_yaw - mm.relative.x * mouse_sensitivity, -PI, PI)
			camera_pitch = clampf(camera_pitch - mm.relative.y * mouse_sensitivity, MIN_CAMERA_PITCH_RAD, MAX_CAMERA_PITCH_RAD)


func _physics_process(delta: float) -> void:
	if not is_local_player:
		return
	step_physics(delta)


## Headless-safe physics tick. Pass `input_override` in automated tests to drive actions
## deterministically without keyboard/mouse hardware.
## Supported `input_override` keys:
##   move_vec (Vector2: x=right, y=forward), sprint (bool), jump_pressed (bool),
##   slide_pressed (bool), heavy_pressed (bool), block_held (bool), interact_pressed (bool),
##   aim_yaw (float), pitch_input (float)
func step_physics(delta: float, input_override: Dictionary = {}) -> void:
	if delta <= 0.0:
		return

	# Hitstop briefly pauses player kinematics for crisp melee/parry impact feel.
	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - delta)
		_update_camera_boom(delta)
		return

	_shake_phase += delta
	glider.tick_timers(delta)
	if _jump_tap_timer > 0.0:
		_jump_tap_timer = maxf(0.0, _jump_tap_timer - delta)

	if input_override.has("aim_yaw"):
		camera_yaw = wrapf(float(input_override["aim_yaw"]), -PI, PI)

	if is_dead:
		flight_state = "dead"
		is_sprinting = false
		is_sliding = false
		is_blocking = false
		velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
		if is_inside_tree() and not is_on_floor():
			velocity.y -= gravity_force * delta
		_perform_move()
		_update_camera_boom(delta)
		_update_rig_pose(delta)
		return

	# Read inputs safely (works in headless mode with no InputMap focus)
	var use_override: bool = not input_override.is_empty()
	var move_2d: Vector2 = _read_move_vec(input_override, use_override)
	var sprint_held: bool = _read_bool(input_override, use_override, "sprint", &"sprint", false)
	var jump_pressed: bool = _read_bool(input_override, use_override, "jump_pressed", &"jump_glide", true)
	var slide_pressed: bool = _read_bool(input_override, use_override, "slide_pressed", &"slide", true)
	var heavy_pressed: bool = _read_bool(input_override, use_override, "heavy_pressed", &"heavy_attack", true)
	var block_held: bool = _read_bool(input_override, use_override, "block_held", &"block", false)
	var interact_pressed: bool = _read_bool(input_override, use_override, "interact_pressed", &"interact", true)

	if interact_pressed:
		try_interact()

	# Stagger decay / stun recovery
	if stagger_timer > 0.0:
		stagger_timer = maxf(0.0, stagger_timer - delta)
		sprint_held = false
		jump_pressed = false
		slide_pressed = false
		heavy_pressed = false
		block_held = false
		move_2d = Vector2.ZERO
		if glider.is_gliding:
			glider.stow(0.25)
		parkour.cancel_slide(self, true)
	elif _poise_decay_delay > 0.0:
		_poise_decay_delay = maxf(0.0, _poise_decay_delay - delta)
	elif current_poise > 0.0:
		current_poise = maxf(0.0, current_poise - POISE_DECAY_PER_S * delta)
		_stats_dirty = true

	var cam_fwd := Vector3(-sin(camera_yaw), 0.0, -cos(camera_yaw))
	var cam_right := Vector3(cos(camera_yaw), 0.0, -sin(camera_yaw))
	var move_world: Vector3 = cam_right * move_2d.x + cam_fwd * move_2d.y
	if move_world.length_squared() > 1.0:
		move_world = move_world.normalized()

	var grounded: bool = is_on_floor() if is_inside_tree() else _was_grounded
	var height_above: float = 0.0 if grounded else get_height_above_ground()

	# Track combat block/bow slowdowns safely if optional modules are attached
	is_blocking = block_held and not glider.is_gliding and not parkour.is_sliding and stagger_timer <= 0.0
	_sync_combat_state()

	# Compute effective run / sprint speed with encumbrance penalty
	var enc_mult: float = _get_encumbrance_speed_mult()
	var can_sprint: bool = (
		sprint_held
		and not is_blocking
		and not glider.is_gliding
		and not parkour.is_sliding
		and encumbrance_ratio <= 1.0
		and move_world.length_squared() > 0.04
		and current_stamina > 2.0
		and stagger_timer <= 0.0
	)
	is_sprinting = can_sprint
	var target_move_spd: float = base_move_speed * enc_mult * _bow_draw_move_mult
	if is_blocking:
		target_move_spd = block_move_speed * enc_mult
	elif is_sprinting:
		target_move_spd = base_move_speed * sprint_speed_mult * enc_mult

	# Air-Slam (heavy attack while airborne and not gliding)
	if heavy_pressed and not grounded and not glider.is_gliding and stagger_timer <= 0.0:
		var slam_res: Dictionary = parkour.request_air_slam(self, base_move_speed * enc_mult, current_stamina, height_above, _weapon_damage_mult)
		if bool(slam_res.get("started", false)):
			spend_stamina(float(slam_res.get("stamina_cost", 0.0)))

	# Slide (C key: burst on ground, rocket-slide after air-slam, fast dive in air if not gliding)
	if slide_pressed and stagger_timer <= 0.0:
		if glider.is_gliding:
			glider.stow(0.18)
		var slide_res: Dictionary = parkour.request_slide(self, move_world, _get_body_forward(), base_move_speed * enc_mult, current_stamina)
		if bool(slide_res.get("started", false)):
			var s_cost: float = float(slide_res.get("stamina_cost", 0.0))
			if s_cost > 0.0:
				spend_stamina(s_cost)

	# Jump / Glider Deploy / Double-Tap Space / Wall-Kick
	if jump_pressed and stagger_timer <= 0.0:
		var double_tapped: bool = _jump_tap_timer > 0.0
		_jump_tap_timer = GliderMod.DOUBLE_TAP_WINDOW_S

		if glider.is_gliding:
			glider.stow(0.18)
		elif not grounded and not parkour.is_air_slamming and not parkour.is_slam_recovering:
			# Priority: wall-kick when brushing a steep cliff/wall, otherwise deploy glider!
			if parkour.try_wall_kick(self):
				pass
			elif glider_tier > 0 and glider.try_deploy(velocity, _get_body_forward(), height_above, double_tapped, current_stamina):
				parkour.cancel_all_actions(self, true)
				_air_peak_y = global_position.y
			else:
				parkour.queue_jump(self, move_world, base_move_speed * enc_mult, jump_velocity, jump_stamina_cost, current_stamina, height_above)
		else:
			var j_res: Dictionary = parkour.queue_jump(self, move_world, base_move_speed * enc_mult, jump_velocity, jump_stamina_cost, current_stamina, height_above)
			if bool(j_res.get("jumped", false)):
				spend_stamina(float(j_res.get("stamina_cost", 0.0)))
				grounded = false

	# Pre-move velocity snapshot
	var pre_move_vel: Vector3 = velocity

	# Step either Glider soaring OR Parkour + Ground/Air locomotion
	if glider.is_gliding:
		var pitch_in: float = float(input_override["pitch_input"]) if input_override.has("pitch_input") else move_2d.y
		var flight_res: Dictionary = glider.step_flight(delta, move_2d.x, pitch_in, sprint_held, velocity)
		velocity = flight_res["velocity"] as Vector3
		var g_cost: float = float(flight_res.get("stamina_cost", 0.0))
		if g_cost > 0.0:
			current_stamina = maxf(0.0, current_stamina - g_cost)
			_stamina_regen_delay = 0.25
			_stats_dirty = true
		body_yaw = glider.yaw_rad
		rotation.y = body_yaw
		current_updraft_lift = float(flight_res.get("updraft_lift", 0.0))
		if current_stamina <= 0.0:
			glider.stow(0.35)
		_air_peak_y = global_position.y
	else:
		current_updraft_lift = glider.current_updraft_lift
		parkour.tick_pre_move(self, move_world, base_move_speed * enc_mult, delta)
		if not parkour.is_sliding and not parkour.is_air_slamming and not parkour.is_slam_recovering:
			parkour.handle_locomotion(self, move_world, target_move_spd, delta)

		# Sprint stamina drain
		if is_sprinting and grounded and Vector2(velocity.x, velocity.z).length() > base_move_speed * 0.75:
			current_stamina = maxf(0.0, current_stamina - sprint_stamina_per_s * delta)
			_stamina_regen_delay = stamina_regen_delay_s
			_stats_dirty = true

		# Gravity
		if not grounded or velocity.y > 0.0:
			velocity.y -= gravity_force * delta
		elif velocity.y < -0.5:
			velocity.y = -0.5

		# Smooth body rotation toward movement or camera aim when blocking
		if parkour.is_sliding:
			if parkour.slide_dir.length_squared() > 0.01:
				body_yaw = lerp_angle(body_yaw, atan2(-parkour.slide_dir.x, -parkour.slide_dir.z), clampf(18.0 * delta, 0.0, 1.0))
		elif is_blocking:
			body_yaw = lerp_angle(body_yaw, camera_yaw, clampf(18.0 * delta, 0.0, 1.0))
		elif move_world.length_squared() > 0.04:
			body_yaw = lerp_angle(body_yaw, atan2(-move_world.x, -move_world.z), clampf(14.0 * delta, 0.0, 1.0))
		rotation.y = body_yaw

	# Physics motion
	_perform_move()

	var now_grounded: bool = is_on_floor() if is_inside_tree() else false

	# Auto-stow glider on landing
	if glider.is_gliding and now_grounded:
		glider.stow(0.18)
		fov_kick = maxf(fov_kick, 2.0)
		camera_trauma = minf(1.0, camera_trauma + 0.08)

	# Post-move parkour updates (wall contact, bhop window, air slam impact)
	var post_res: Dictionary = parkour.tick_post_move(self, pre_move_vel, move_world, base_move_speed * enc_mult, delta)
	fov_kick = maxf(fov_kick, parkour.consume_fov_kick())
	camera_trauma = minf(1.0, camera_trauma + parkour.consume_trauma())

	if bool(post_res.get("auto_slide_dive", false)):
		parkour.request_slide(self, move_world, _get_body_forward(), base_move_speed * enc_mult, current_stamina)
	if bool(post_res.get("buffered_jump_ready", false)) and not glider.is_gliding:
		var bj: Dictionary = parkour.queue_jump(self, move_world, base_move_speed * enc_mult, jump_velocity, jump_stamina_cost, current_stamina, 0.0)
		if bool(bj.get("jumped", false)):
			spend_stamina(float(bj.get("stamina_cost", 0.0)))
			now_grounded = false

	# Fall height tracking & Valheim-style fall damage (glider and air slam negate fall damage!)
	if not now_grounded:
		if _was_grounded or glider.is_gliding or parkour.is_air_slamming:
			_air_peak_y = global_position.y
		else:
			_air_peak_y = maxf(_air_peak_y, global_position.y)
	elif not _was_grounded:
		var fall_drop: float = _air_peak_y - global_position.y
		if not _was_gliding and not bool(post_res.get("slam_landed", false)) and not parkour.is_slam_recovering:
			if fall_drop > FALL_DAMAGE_SAFE_HEIGHT_M:
				var fall_dmg: float = minf(max_hp * 0.85, (fall_drop - FALL_DAMAGE_SAFE_HEIGHT_M) * FALL_DAMAGE_PER_M)
				apply_damage(Contracts.make_damage_packet(fall_dmg, fall_dmg * 0.4, global_position, Vector3.UP, 0))
		_air_peak_y = global_position.y

	_was_grounded = now_grounded
	_was_gliding = glider.is_gliding
	is_sliding = parkour.is_sliding

	# Stamina & Rested/Food HP regeneration
	_tick_regen(delta)

	# Flight state telemetry & speedometer
	speed_kmh = velocity.length() * 3.6
	if is_dead:
		flight_state = "dead"
	elif stagger_timer > 0.0:
		flight_state = "staggered"
	elif glider.is_gliding:
		flight_state = "diving" if glider.is_diving else "gliding"
	elif parkour.is_air_slamming:
		flight_state = "air_slam"
	elif parkour.is_sliding:
		flight_state = "sliding"
	elif now_grounded:
		flight_state = "ground"
	else:
		flight_state = "airborne"

	# Update camera & optional PlayerRig
	_update_camera_boom(delta)
	_update_rig_pose(delta)

	if _stats_dirty:
		_emit_stats(false)


func _perform_move() -> void:
	if is_inside_tree():
		move_and_slide()


func _tick_regen(delta: float) -> void:
	if is_dead:
		return
	if _stamina_regen_delay > 0.0:
		_stamina_regen_delay = maxf(0.0, _stamina_regen_delay - delta)
	elif not glider.is_gliding and not is_sprinting and current_stamina < max_stamina:
		var base_rate: float = stamina_regen_block if is_blocking else stamina_regen_idle
		var regen_mult: float = rested_stamina_regen_mult * food_stamina_regen_mult
		current_stamina = minf(max_stamina, current_stamina + base_rate * regen_mult * delta)
		_stats_dirty = true

	if rested_hp_regen_per_s > 0.0 and current_hp < max_hp:
		current_hp = minf(max_hp, current_hp + rested_hp_regen_per_s * delta)
		_stats_dirty = true


func _read_move_vec(override: Dictionary, use_override: bool) -> Vector2:
	if use_override:
		if override.has("move_vec"):
			return (override["move_vec"] as Vector2).limit_length(1.0)
		return Vector2.ZERO
	if not input_enabled:
		return Vector2.ZERO
	var x: float = 0.0
	var y: float = 0.0
	if InputMap.has_action(&"move_right") and Input.is_action_pressed(&"move_right"):
		x += 1.0
	if InputMap.has_action(&"move_left") and Input.is_action_pressed(&"move_left"):
		x -= 1.0
	if InputMap.has_action(&"move_forward") and Input.is_action_pressed(&"move_forward"):
		y += 1.0
	if InputMap.has_action(&"move_back") and Input.is_action_pressed(&"move_back"):
		y -= 1.0
	var v := Vector2(x, y)
	return v.normalized() if v.length_squared() > 1.0 else v


func _read_bool(override: Dictionary, use_override: bool, key: String, action: StringName, just_pressed: bool) -> bool:
	if use_override:
		return bool(override.get(key, false))
	if not input_enabled or not InputMap.has_action(action):
		return false
	return Input.is_action_just_pressed(action) if just_pressed else Input.is_action_pressed(action)


func _get_encumbrance_speed_mult() -> float:
	if encumbrance_ratio <= 1.0:
		return 1.0
	var over: float = clampf(encumbrance_ratio - 1.0, 0.0, 1.0)
	return lerpf(0.75, 0.38, over)


func _get_body_forward() -> Vector3:
	return Vector3(-sin(body_yaw), 0.0, -cos(body_yaw)).normalized()


func _update_camera_boom(delta: float) -> void:
	fov_kick = move_toward(fov_kick, 0.0, 26.0 * delta)
	camera_trauma = maxf(0.0, camera_trauma - 2.2 * delta)

	if camera_pivot == null or not is_instance_valid(camera_pivot):
		return

	var pivot_pos: Vector3 = camera_shoulder_offset
	pivot_pos.y += parkour.cam_dip_y
	if camera_trauma > 0.001:
		var mag: float = camera_trauma * camera_trauma * 0.28
		pivot_pos.x += sin(_shake_phase * 57.0) * mag
		pivot_pos.y += cos(_shake_phase * 49.0) * mag
	camera_pivot.position = pivot_pos
	if is_inside_tree():
		camera_pivot.global_rotation = Vector3(camera_pitch, camera_yaw, 0.0)
	else:
		camera_pivot.rotation = Vector3(camera_pitch, camera_yaw - rotation.y, 0.0)

	if spring_arm != null and is_instance_valid(spring_arm):
		var target_dist: float = camera_distance + (1.8 if glider.is_gliding else 0.0)
		spring_arm.spring_length = lerpf(spring_arm.spring_length, target_dist, clampf(7.0 * delta, 0.0, 1.0))

	if camera_3d != null and is_instance_valid(camera_3d):
		var glide_fov: float = 0.0
		if glider.is_gliding:
			var speed_u: float = clampf((glider.airspeed - glider.cruise_mps * 0.7) / maxf(1.0, glider.max_dive_mps - glider.cruise_mps * 0.7), 0.0, 1.0)
			glide_fov = 4.0 + speed_u * 12.0 + (4.5 if glider.is_diving else 0.0)
		var target_fov: float = clampf(base_fov_deg + parkour.cam_speed_fov + glide_fov + fov_kick, 58.0, 108.0)
		camera_3d.fov = lerpf(camera_3d.fov, target_fov, clampf(12.0 * delta, 0.0, 1.0))


func _sync_combat_state() -> void:
	_bow_draw_move_mult = 1.0
	if melee_combat != null and is_instance_valid(melee_combat):
		if melee_combat.has_method("get_state_name"):
			_combat_state = str(melee_combat.call("get_state_name"))
		else:
			var cs_v: Variant = melee_combat.get("state")
			if cs_v != null:
				_combat_state = str(cs_v)
		var ak_v: Variant = melee_combat.get("current_attack_key")
		if ak_v != null:
			_attack_key = str(ak_v)
	elif is_blocking:
		_combat_state = "blocking"
	else:
		_combat_state = "idle"

	if bow_combat != null and is_instance_valid(bow_combat):
		var drawing_v: Variant = bow_combat.get("is_drawing")
		if bool(drawing_v):
			_bow_draw_move_mult = 0.52
			_combat_state = "bow_draw"


func _update_rig_pose(delta: float) -> void:
	if player_rig == null or not is_instance_valid(player_rig):
		return
	if player_rig.has_method("set_glider_visual"):
		player_rig.call("set_glider_visual", glider_tier, glider.is_gliding and glider_tier > 0)
	if player_rig.has_method("update_pose"):
		var hspd: float = Vector2(velocity.x, velocity.z).length()
		player_rig.call(
			"update_pose",
			delta,
			hspd,
			flight_state,
			glider.pitch_rad,
			glider.bank_rad,
			_combat_state,
			_attack_key,
			is_blocking,
			parkour.is_sliding
		)


func _sync_rig_equipment() -> void:
	if player_rig == null or not is_instance_valid(player_rig):
		return
	if player_rig.has_method("set_glider_visual"):
		player_rig.call("set_glider_visual", glider_tier, glider.is_gliding and glider_tier > 0)
	if player_rig.has_method("set_hip_lantern"):
		player_rig.call("set_hip_lantern", lantern_tier)
	if player_rig.has_method("set_equipped_weapon_visual"):
		player_rig.call("set_equipped_weapon_visual", equipped_weapon_id)
	if player_rig.has_method("set_equipped_shield_visual"):
		player_rig.call("set_equipped_shield_visual", equipped_shield_id)


func _emit_stats(force: bool) -> void:
	_stats_dirty = false
	if (
		not force
		and is_equal_approx(_last_emit_hp, current_hp)
		and is_equal_approx(_last_emit_sta, current_stamina)
		and is_equal_approx(_last_emit_poise, current_poise)
	):
		return
	_last_emit_hp = current_hp
	_last_emit_sta = current_stamina
	_last_emit_poise = current_poise
	stats_changed.emit(current_hp, max_hp, current_stamina, max_stamina, current_poise, max_poise)


# ============================================================
#  Public Gameplay API
# ============================================================

func apply_updraft(lift_mps: float, delta: float) -> void:
	glider.apply_updraft(lift_mps, delta)
	current_updraft_lift = glider.current_updraft_lift


func get_height_above_ground() -> float:
	if not is_inside_tree():
		return maxf(0.0, global_position.y)
	if is_on_floor():
		return 0.0
	var w3d: World3D = get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return maxf(0.0, global_position.y)
	var from_p: Vector3 = global_position + Vector3(0.0, 0.25, 0.0)
	var to_p: Vector3 = global_position + Vector3(0.0, -MAX_GROUND_PROBE_M, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from_p, to_p, 1, [get_rid()])
	q.collide_with_areas = false
	var hit: Dictionary = w3d.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return MAX_GROUND_PROBE_M
	return maxf(0.0, global_position.y - (hit["position"] as Vector3).y)


func get_aim_ray() -> Dictionary:
	var origin: Vector3 = (global_position if is_inside_tree() else position) + Vector3(0.0, 1.35, 0.0)
	var aim_dir: Vector3 = Vector3(
		-sin(camera_yaw) * cos(camera_pitch),
		sin(camera_pitch),
		-cos(camera_yaw) * cos(camera_pitch)
	).normalized()
	if camera_3d != null and is_instance_valid(camera_3d) and camera_3d.is_inside_tree():
		origin = camera_3d.global_position
		aim_dir = -camera_3d.global_transform.basis.z.normalized()
	return {"origin": origin, "dir": aim_dir}


func get_interact_target() -> Node:
	if not is_inside_tree() or is_dead:
		return null
	return _probe_interact_target()


func try_interact() -> Node:
	if not is_inside_tree() or is_dead:
		return null
	var target: Node = _probe_interact_target()
	if target != null:
		interacted.emit(target)
	return target


func _probe_interact_target() -> Node:
	var ray: Dictionary = get_aim_ray()
	var origin: Vector3 = ray["origin"] as Vector3
	var aim_dir: Vector3 = ray["dir"] as Vector3

	var target: Node = null
	var w3d: World3D = get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + aim_dir * (interact_range_m + camera_distance), 1 | 2 | 4, [get_rid()])
		q.collide_with_areas = true
		var hit: Dictionary = w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var cand: Object = hit.get("collider", null)
			if cand is Node:
				var node := cand as Node
				if node is Node3D and (node as Node3D).global_position.distance_to(global_position) <= interact_range_m + 1.2:
					if node.is_in_group(Contracts.GRP_INTERACT) or node.is_in_group(Contracts.GRP_DROP) or node.is_in_group(Contracts.GRP_HARVEST):
						target = node

	# Soft proximity fallback for interactables right in front of the player
	if target == null:
		var best_d2: float = interact_range_m * interact_range_m
		for cand_node: Node in get_tree().get_nodes_in_group(Contracts.GRP_INTERACT):
			if not is_instance_valid(cand_node) or not (cand_node is Node3D):
				continue
			var d2: float = (cand_node as Node3D).global_position.distance_squared_to(global_position)
			if d2 <= best_d2:
				best_d2 = d2
				target = cand_node

	return target


func spend_stamina(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if current_stamina < amount:
		return false
	current_stamina = maxf(0.0, current_stamina - amount)
	_stamina_regen_delay = stamina_regen_delay_s
	_emit_stats(false)
	return true


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current_hp = minf(max_hp, current_hp + amount)
	_emit_stats(false)


func take_damage(amount: float, poise: float = 0.0, hit_pos: Vector3 = Vector3.ZERO, knock_dir: Vector3 = Vector3.ZERO) -> Dictionary:
	return apply_damage(Contracts.make_damage_packet(amount, poise, hit_pos, knock_dir, 0))


func apply_damage(packet: Dictionary) -> Dictionary:
	if is_dead:
		return {"applied": 0.0, "blocked": false, "parried": false, "dodged": false, "dead": true}

	# Let optional MeleeCombat resolve dodge i-frames / block / perfect parry first
	if melee_combat != null and is_instance_valid(melee_combat) and melee_combat.has_method("receive_hit_event"):
		var handled: Variant = melee_combat.call("receive_hit_event", packet)
		if handled is Dictionary:
			var h_dict := handled as Dictionary
			var outcome: String = str(h_dict.get("outcome", "unblocked"))
			var dodged: bool = bool(h_dict.get("perfect_dodge", false))
			var parried: bool = bool(h_dict.get("parried", false))
			if dodged or parried:
				return {
					"applied": 0.0,
					"blocked": false,
					"parried": parried,
					"dodged": dodged,
					"staggered": false,
					"dead": false,
					"outcome": outcome,
				}
			if outcome == "blocked" or outcome == "guard_crushed":
				var blocked_dmg: float = float(h_dict.get("damage_taken", 0.0))
				current_hp = maxf(0.0, current_hp - blocked_dmg)
				var is_crushed: bool = bool(h_dict.get("guard_crushed", false))
				if is_crushed:
					stagger_timer = maxf(stagger_timer, STAGGER_DURATION_S)
					parkour.cancel_all_actions(self, false)
					camera_trauma = minf(1.0, camera_trauma + 0.45)
				else:
					camera_trauma = minf(1.0, camera_trauma + 0.14)
				_emit_stats(false)
				if current_hp <= 0.0:
					_handle_death()
				return {
					"applied": blocked_dmg,
					"blocked": outcome == "blocked",
					"parried": false,
					"dodged": false,
					"staggered": stagger_timer > 0.0,
					"guard_crushed": is_crushed,
					"dead": is_dead,
					"outcome": outcome,
				}

	var raw_dmg: float = maxf(0.0, float(packet.get("amount", 0.0)))
	var mitigation: float = 100.0 / (100.0 + maxf(0.0, armor_rating) * 2.5)
	var final_dmg: float = raw_dmg * mitigation
	var poise_hit: float = maxf(0.0, float(packet.get("poise", 0.0)))

	current_hp = maxf(0.0, current_hp - final_dmg)
	current_poise += poise_hit
	_poise_decay_delay = POISE_DECAY_DELAY_S
	camera_trauma = minf(1.0, camera_trauma + clampf(final_dmg / maxf(1.0, max_hp) * 1.4, 0.10, 0.65))

	var knock: Variant = packet.get("knock_dir", Vector3.ZERO)
	if knock is Vector3:
		var kdir := knock as Vector3
		if kdir.length_squared() > 0.01 and not glider.is_gliding:
			velocity += kdir.normalized() * clampf(poise_hit * 0.12, 0.0, 7.5)

	if current_poise >= max_poise:
		current_poise = 0.0
		stagger_timer = STAGGER_DURATION_S
		parkour.cancel_all_actions(self, false)
		if glider.is_gliding:
			glider.stow(0.25)

	_emit_stats(false)
	if current_hp <= 0.0:
		_handle_death()

	return {
		"applied": final_dmg,
		"blocked": false,
		"parried": false,
		"dodged": false,
		"staggered": stagger_timer > 0.0,
		"dead": is_dead,
	}


func _handle_death() -> void:
	if is_dead:
		return
	is_dead = true
	flight_state = "dead"
	glider.stow(0.0)
	parkour.cancel_all_actions(self, false)
	died.emit(global_position)
	_emit_stats(true)


func set_food_buffs(
	bonus_max_hp: float,
	bonus_max_stamina: float,
	hp_regen_per_s: float,
	stamina_regen_mult: float = 1.0
) -> void:
	max_hp = maxf(1.0, base_max_hp + bonus_max_hp)
	max_stamina = maxf(10.0, base_max_stamina + bonus_max_stamina)
	max_poise = max_hp * 0.40
	current_hp = minf(current_hp, max_hp)
	current_stamina = minf(current_stamina, max_stamina)
	rested_hp_regen_per_s = maxf(0.0, hp_regen_per_s)
	food_stamina_regen_mult = maxf(0.25, stamina_regen_mult)
	_emit_stats(true)


func set_rested(active: bool, regen_mult: float = 1.35) -> void:
	is_rested = active
	rested_stamina_regen_mult = maxf(1.0, regen_mult) if active else 1.0


func set_encumbrance(current_weight: float, max_weight: float) -> void:
	if max_weight <= 0.0:
		encumbrance_ratio = 0.0
	else:
		encumbrance_ratio = maxf(0.0, current_weight / max_weight)


func set_glider_tier(tier: int, quality: int = 1) -> void:
	glider_tier = clampi(tier, 0, 3)
	glider_quality = clampi(quality, 1, 4)
	if glider_tier <= 0:
		glider.set_equipped(false)
	else:
		glider.set_tier(glider_tier, glider_quality)
		glider.set_equipped(true)
	_sync_rig_equipment()


func set_lantern_tier(tier: int) -> void:
	lantern_tier = clampi(tier, 0, 3)
	_sync_rig_equipment()


func set_equipped_weapon(item_id: String, stats: Dictionary = {}) -> void:
	equipped_weapon_id = item_id
	_weapon_damage_mult = maxf(0.5, float(stats.get("damage_mult", 1.0)))
	if melee_combat != null and is_instance_valid(melee_combat) and melee_combat.has_method("set_equipped_weapon"):
		melee_combat.call("set_equipped_weapon", stats)
	_sync_rig_equipment()


func set_equipped_shield(item_id: String, stats: Dictionary = {}) -> void:
	equipped_shield_id = item_id
	if melee_combat != null and is_instance_valid(melee_combat) and melee_combat.has_method("set_equipped_shield"):
		melee_combat.call("set_equipped_shield", stats)
	_sync_rig_equipment()


func set_bed_spawn(pos: Vector3) -> void:
	bed_spawn_pos = pos
	has_bed_spawn = true


func respawn_at_bed() -> void:
	var target_pos: Vector3 = bed_spawn_pos if has_bed_spawn else DEFAULT_SPAWN_POS
	global_position = target_pos
	velocity = Vector3.ZERO
	is_dead = false
	stagger_timer = 0.0
	current_hp = max_hp
	current_stamina = max_stamina
	current_poise = 0.0
	flight_state = "ground"
	glider.reset()
	parkour.reset(self)
	_air_peak_y = target_pos.y
	_was_grounded = false
	_was_gliding = false
	_emit_stats(true)


# ============================================================
#  ENet Co-op Replication Helpers
# ============================================================

func get_net_state() -> Dictionary:
	return {
		"peer_id": peer_id,
		"pos": _sanitize_vec3(global_position),
		"vel": _sanitize_vec3(velocity),
		"yaw": _sanitize_float(body_yaw),
		"cam_yaw": _sanitize_float(camera_yaw),
		"flight_state": flight_state,
		"pitch": _sanitize_float(glider.pitch_rad),
		"bank": _sanitize_float(glider.bank_rad),
		"airspeed": _sanitize_float(glider.airspeed),
		"hp": _sanitize_float(current_hp),
		"max_hp": _sanitize_float(max_hp),
		"stamina": _sanitize_float(current_stamina),
		"is_blocking": is_blocking,
		"is_sliding": parkour.is_sliding,
		"glider_tier": glider_tier,
		"glider_deployed": glider.is_gliding,
		"lantern_tier": lantern_tier,
		"weapon_id": equipped_weapon_id,
		"shield_id": equipped_shield_id,
		"combat_state": _combat_state,
		"attack_key": _attack_key,
		"dead": is_dead,
	}


func apply_server_correction(state: Dictionary) -> void:
	if state.is_empty():
		return

	var pos_v: Variant = state.get("pos", null)
	if pos_v is Vector3:
		var srv_pos := pos_v as Vector3
		if srv_pos.is_finite():
			var dist: float = global_position.distance_to(srv_pos)
			if dist >= NET_SNAP_DIST_M:
				global_position = srv_pos
			elif dist >= NET_BLEND_DIST_M:
				global_position = global_position.lerp(srv_pos, 0.35)

	var vel_v: Variant = state.get("vel", null)
	if vel_v is Vector3 and (vel_v as Vector3).is_finite():
		velocity = vel_v as Vector3

	var hp_v: Variant = state.get("hp", null)
	if hp_v is float or hp_v is int:
		var hpf: float = float(hp_v)
		if is_finite(hpf):
			current_hp = clampf(hpf, 0.0, max_hp)

	var sta_v: Variant = state.get("stamina", null)
	if sta_v is float or sta_v is int:
		var staf: float = float(sta_v)
		if is_finite(staf):
			current_stamina = clampf(staf, 0.0, max_stamina)

	var dead_v: Variant = state.get("dead", null)
	if dead_v is bool and bool(dead_v) != is_dead:
		if bool(dead_v):
			_handle_death()
		else:
			is_dead = false

	_emit_stats(false)


static func _sanitize_float(val: float) -> float:
	return val if is_finite(val) else 0.0


static func _sanitize_vec3(v: Vector3) -> Vector3:
	return v if v.is_finite() else Vector3.ZERO


# ============================================================
#  Submodule Signal Handlers
# ============================================================

func _on_parkour_air_slam_landed(pos: Vector3, drop_h: float, radius: float, damage: float) -> void:
	air_slam_landed.emit(pos, drop_h, radius, damage)


func _on_hitstop_requested(duration: float) -> void:
	hitstop_timer = maxf(hitstop_timer, clampf(duration, 0.0, 0.20))


func _on_swing_started(attack_key: String, _atk_data: Dictionary, _dir: Vector3) -> void:
	_attack_key = attack_key
	_combat_state = "attacking"


func _on_guard_crushed() -> void:
	stagger_timer = maxf(stagger_timer, STAGGER_DURATION_S)
	camera_trauma = minf(1.0, camera_trauma + 0.45)


func _on_parry_landed(_attacker: Node, _hit_pos: Vector3) -> void:
	fov_kick = maxf(fov_kick, 3.8)
	camera_trauma = minf(1.0, camera_trauma + 0.24)
