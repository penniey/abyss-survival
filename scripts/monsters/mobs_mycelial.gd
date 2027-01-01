class_name MobsMycelial
extends RefCounted

## Static factory builders and spawn table for Biome 1 (MYCELIAL — The Mycelial Depths).
## Uses exact Abyss Venture Slime Style (SlimeMat.apply_to_glb / SlimeMat.make_cel /
## e_fungus.gdshader + slime_light.gdshaderinc moth wings).
## ZERO black outlines, ZERO inverted hulls, ZERO StandardMaterial3D on visible meshes.

const FUNGAL_DIR: String = "res://assets/models/v3/fungal/"
const SPORELING_GLB: String = FUNGAL_DIR + "sporeling.glb"
const SPORELING_ALBEDO: String = FUNGAL_DIR + "sporeling_albedo.png"
const SPORELING_EMISSIVE: String = FUNGAL_DIR + "sporeling_emissive.png"
const ROTCAP_GLB: String = FUNGAL_DIR + "rotcap.glb"
const ROTCAP_ALBEDO: String = FUNGAL_DIR + "rotcap_albedo.png"
const ROTCAP_EMISSIVE: String = FUNGAL_DIR + "rotcap_emissive.png"
const MOTH_GLB: String = FUNGAL_DIR + "moth.glb"
const MOTH_ALBEDO: String = FUNGAL_DIR + "moth_albedo.png"
const MOTH_EMISSIVE: String = FUNGAL_DIR + "moth_emissive.png"
const MOTH_WING_TEX: String = FUNGAL_DIR + "mothwing.png"
const CAPTOP_ALBEDO: String = FUNGAL_DIR + "captop_albedo.png"
const CAPTOP_RUST_ALBEDO: String = FUNGAL_DIR + "captop_rust_albedo.png"
const SURFACE_TELEGRAPH_PATH: String = "res://scripts/vfx/surface_telegraph.gd"

const MOTH_WING_SHADER_CODE: String = """
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, specular_disabled;
#include "res://shaders/slime_light.gdshaderinc"

uniform sampler2D sprite_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float side = 1.0;
uniform float beat : hint_range(0.0, 20.0) = 6.5;
uniform float glow : hint_range(0.0, 4.0) = 1.65;
uniform float self_glow : hint_range(0.0, 1.0) = 0.22;
uniform vec4 through_color : source_color = vec4(0.32, 0.90, 0.72, 1.0);
uniform float light_gain : hint_range(0.0, 2.0) = 0.42;

instance uniform float inst_hit_flash = 0.0;
instance uniform float inst_stagger_glow = 0.0;
instance uniform float inst_signal = 0.0;
instance uniform vec4 inst_signal_color : source_color = vec4(0.95, 0.42, 0.74, 0.0);

void vertex() {
	float r = UV.x;
	float flap = 0.18 + 0.56 * sin(TIME * beat - r * 1.05);
	float span_x = abs(VERTEX.x);
	VERTEX = vec3(side * span_x * cos(flap), VERTEX.y, VERTEX.z + span_x * sin(flap) * 0.42);
	NORMAL = normalize(vec3(side * sin(flap) * 0.42, 0.18, cos(flap)));
}

void fragment() {
	vec4 t = texture(sprite_tex, UV);
	float mx = max(t.r, max(t.g, t.b));
	float mn = min(t.r, min(t.g, t.b));
	float spot = smoothstep(0.42, 0.75, mx) * smoothstep(0.16, 0.42, mx - mn);
	vec3 body = t.rgb;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float eff_flash = clamp(inst_hit_flash, 0.0, 1.0);
	float eff_stag = clamp(inst_stagger_glow, 0.0, 1.0);
	float eff_sig = clamp(inst_signal, 0.0, 1.0);
	vec3 sig_col = inst_signal_color.a > 0.001 ? inst_signal_color.rgb : vec3(0.95, 0.42, 0.74);
	float sig = pow(1.0 - ndv, 2.0) * eff_sig;
	body = mix(body, sig_col, sig * 0.78);

	ALBEDO = body * (1.0 - max(eff_flash, eff_stag));
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
	vec3 em = t.rgb * spot * glow + t.rgb * self_glow + sig_col * sig * 0.55;
	em = mix(em, mix(t.rgb, vec3(1.0, 0.96, 0.88), 0.72) * 1.25, eff_flash);
	EMISSION = mix(em, vec3(1.0, 0.18, 0.12) * 2.0, eff_stag);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	vec3 base_lit = slime_light(NORMAL, LIGHT, ALBEDO, LIGHT_COLOR * ATTENUATION, 0.35) * light_gain;
	float back = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 2.2) * clamp(-nl * 0.5 + 0.65, 0.0, 1.0);
	vec3 lc = LIGHT_COLOR / (vec3(1.0) + LIGHT_COLOR * 0.40);
	DIFFUSE_LIGHT += base_lit + through_color.rgb * back * lc * ATTENUATION * 0.35;
}
"""

static var _wing_shader: Shader = null
static var _wing_mesh_cache: ArrayMesh = null
static var _cap_mesh_cache: ArrayMesh = null
static var _gill_mesh_cache: ArrayMesh = null
static var _serpent_seg_cache: ArrayMesh = null
static var _serpent_tail_cache: ArrayMesh = null
static var _serpent_fin_cache: ArrayMesh = null
static var _serpent_skull_cache: ArrayMesh = null
static var _serpent_mandible_cache: ArrayMesh = null
static var _serpent_horn_cache: ArrayMesh = null
static var _serpent_eye_cache: ArrayMesh = null
static var _scene_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}


# ---------------------------------------------------------------------------
# Subclasses (Custom AI & Animation Hooks)
# ---------------------------------------------------------------------------

class FungalBipedMonster extends GiantMonsterBase:
	var anim_player: AnimationPlayer = null
	var model_root: Node3D = null
	var cap_group: Node3D = null
	var cap_base_y: float = 0.0
	var toxic_slam_enabled: bool = false
	var toxic_pool_radius: float = 6.9
	var toxic_pool_duration_s: float = 5.5
	var _current_anim: String = ""
	var _bob_phase: float = 0.0

	func _ready() -> void:
		super._ready()
		if cap_group != null:
			cap_base_y = cap_group.position.y
		_play_anim("idle", true)

	func _on_enter_state(_old_state: String, new_state: String) -> void:
		match new_state:
			"patrol":
				_play_anim("idle", true)
			"chase":
				_play_anim("run", true)
			"windup":
				if toxic_slam_enabled and active_attack_name == "toxic_slam":
					_play_anim("staff_slam", false)
				else:
					_play_anim("attack", false)
			"active":
				pass
			"recovery":
				_play_anim("idle", true)
			"kneel", "parry_stun":
				_play_anim("hit", false)
			"dead":
				_play_anim("dead", false)

	func _on_choose_attack(target_pos: Vector3, _dist: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var flat: Vector3 = Vector3(target_pos.x - my_pos.x, 0.0, target_pos.z - my_pos.z)
		var strike_origin: Vector3 = my_pos
		if flat.length_squared() > 0.01:
			strike_origin = my_pos + flat.normalized() * minf(flat.length(), attack_range_m * 0.65)
		if toxic_slam_enabled:
			start_attack(
				"toxic_slam",
				strike_origin,
				attack_radius_m,
				attack_damage,
				attack_poise_damage,
				attack_windup_s,
				true,
				Color(0.28, 0.96, 0.56, 1.0)
			)
		else:
			start_attack(
				"spore_lunge",
				strike_origin,
				attack_radius_m,
				attack_damage,
				attack_poise_damage,
				attack_windup_s,
				true,
				Color(0.42, 1.0, 0.72, 1.0)
			)

	func _on_attack_active() -> void:
		super._on_attack_active()
		if toxic_slam_enabled and active_attack_name == "toxic_slam":
			_spawn_toxic_pool_local(
				active_attack_origin,
				toxic_pool_radius,
				toxic_pool_duration_s
			)

	func _spawn_toxic_pool_local(pos: Vector3, radius: float, duration_s: float) -> void:
		if DisplayServer.get_name() == "headless":
			return
		if not is_inside_tree() or get_parent() == null:
			return
		if ResourceLoader.exists("res://scripts/vfx/surface_telegraph.gd"):
			var loaded: Resource = load("res://scripts/vfx/surface_telegraph.gd")
			if loaded is Script and (loaded as Script).has_method("spawn_toxic_pool"):
				(loaded as Script).call("spawn_toxic_pool", get_parent(), pos, radius, duration_s)

	func _on_tick_custom(delta: float) -> void:
		_bob_phase += delta * (6.2 if state == "chase" else 2.2)
		if cap_group != null:
			var amp: float = 0.055 if approx_height_m > 5.0 else 0.032
			var crouch: float = -approx_height_m * 0.08 if state == "kneel" else 0.0
			cap_group.position.y = cap_base_y + crouch + sin(_bob_phase) * amp
		if state == "patrol":
			var spd_xz: float = Vector2(velocity.x, velocity.z).length()
			_play_anim("run" if spd_xz > 0.35 else "idle", true)

	func _play_anim(anim_name: String, force_loop: bool) -> void:
		if anim_player == null or not is_instance_valid(anim_player):
			return
		var chosen: String = anim_name
		if not anim_player.has_animation(chosen):
			if chosen == "staff_slam" and anim_player.has_animation("attack"):
				chosen = "attack"
			elif anim_player.has_animation("idle"):
				chosen = "idle"
			else:
				return
		if _current_anim == chosen and anim_player.is_playing():
			return
		var anim_res: Animation = anim_player.get_animation(chosen)
		if anim_res != null:
			anim_res.loop_mode = Animation.LOOP_LINEAR if force_loop else Animation.LOOP_NONE
		anim_player.play(chosen, 0.16)
		_current_anim = chosen


class AbyssalMothMonster extends GiantMonsterBase:
	var wing_pivot_left: Node3D = null
	var wing_pivot_right: Node3D = null
	var wing_mat_left: ShaderMaterial = null
	var wing_mat_right: ShaderMaterial = null
	var dive_target_pos: Vector3 = Vector3.ZERO
	var dive_start_pos: Vector3 = Vector3.ZERO
	var hover_orbit_angle: float = 0.0
	var hover_alt_target: float = 11.5
	var _bob_phase: float = 0.0
	var _wing_beat_base: float = 6.2
	var _base_ground_y: float = 0.0

	func _ready() -> void:
		super._ready()
		_base_ground_y = _query_ground_y(home_pos.x, home_pos.z)
		hover_alt_target = lerpf(flight_hover_min_m, flight_hover_max_m, 0.5)
		hover_orbit_angle = _rng.randf() * TAU
		if is_inside_tree():
			var my_pos: Vector3 = get_world_pos()
			if my_pos.y < _base_ground_y + flight_hover_min_m:
				set_world_pos(Vector3(my_pos.x, _base_ground_y + hover_alt_target, my_pos.z))

	func _on_enter_state(_old_state: String, new_state: String) -> void:
		var beat: float = _wing_beat_base
		match new_state:
			"windup":
				beat = 10.5
			"active":
				beat = 12.8
			"kneel", "parry_stun":
				beat = 2.6
			"dead":
				beat = 0.0
			"chase":
				beat = 7.4
		if wing_mat_left != null:
			wing_mat_left.set_shader_parameter("beat", beat)
		if wing_mat_right != null:
			wing_mat_right.set_shader_parameter("beat", beat)

	func _on_choose_attack(target_pos: Vector3, _dist: float) -> void:
		var g_y: float = _query_ground_y(target_pos.x, target_pos.z)
		dive_target_pos = Vector3(target_pos.x, g_y, target_pos.z)
		dive_start_pos = get_world_pos()
		hover_alt_target = flight_hover_max_m
		start_attack(
			"divebomb",
			dive_target_pos,
			attack_radius_m,
			attack_damage,
			attack_poise_damage,
			attack_windup_s,
			true,
			Color(0.95, 0.42, 0.74, 1.0)
		)

	func _on_tick_custom(delta: float) -> void:
		_bob_phase += delta * 2.1
		if visual_root != null:
			var target_roll: float = clampf(-velocity.x * 0.025, -0.22, 0.22)
			if state == "windup":
				target_roll = sin(state_time * 16.0) * 0.08
			elif state == "kneel":
				target_roll = 0.25
			visual_root.rotation.z = lerpf(visual_root.rotation.z, target_roll, minf(1.0, delta * 5.0))
			if wing_pivot_left != null and wing_pivot_right != null:
				var fold: float = 0.92 if (state == "kneel" or state == "dead") else (0.14 if state == "active" else 0.0)
				wing_pivot_left.rotation.z = lerpf(wing_pivot_left.rotation.z, -fold, minf(1.0, delta * 6.0))
				wing_pivot_right.rotation.z = lerpf(wing_pivot_right.rotation.z, fold, minf(1.0, delta * 6.0))

	func _step_patrol(dt: float) -> void:
		var target: Node3D = get_current_target_node()
		if target != null:
			set_state("chase")
			return
		hover_orbit_angle += dt * 0.28
		var anchor: Vector3 = home_pos if _home_captured else get_world_pos()
		var orbit_r: float = clampf(leash_radius * 0.18, 10.0, 22.0)
		var goal := Vector3(
			anchor.x + cos(hover_orbit_angle) * orbit_r,
			_query_ground_y(anchor.x, anchor.z) + lerpf(flight_hover_min_m, flight_hover_max_m, 0.45) + sin(_bob_phase) * 1.8,
			anchor.z + sin(hover_orbit_angle) * orbit_r
		)
		var my_pos: Vector3 = get_world_pos()
		var to_goal: Vector3 = goal - my_pos
		var flat := Vector3(to_goal.x, 0.0, to_goal.z)
		var patrol_spd: float = move_speed * 0.55
		if flat.length_squared() > 0.25:
			var dir: Vector3 = flat.normalized()
			velocity.x = dir.x * patrol_spd
			velocity.z = dir.z * patrol_spd
			_face_direction(dir, dt)
		else:
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 4.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 4.0))
		velocity.y = clampf((goal.y - my_pos.y) * 2.2, -10.0, 10.0)

	func _step_chase(dt: float) -> void:
		var target: Node3D = get_current_target_node()
		var my_pos: Vector3 = get_world_pos()
		var anchor: Vector3 = home_pos if _home_captured else my_pos
		if target == null:
			clear_threat()
			set_state("patrol")
			return
		var tpos: Vector3 = target.global_position if target.is_inside_tree() else target.position
		if _dist_xz_sq(my_pos, anchor) > leash_radius * leash_radius * 1.15:
			clear_threat()
			set_state("patrol")
			return
		hover_orbit_angle += dt * 0.72
		var to_target := Vector3(tpos.x - my_pos.x, 0.0, tpos.z - my_pos.z)
		var dist_xz: float = to_target.length()
		if dist_xz > 0.05:
			_face_direction(to_target / dist_xz, dt)
		if dist_xz <= attack_range_m and _attack_cooldown_timer <= 0.0:
			_on_choose_attack(tpos, dist_xz)
			return
		var desired_h: float = clampf(flight_hover_min_m + 5.0 + sin(_bob_phase) * 2.2, flight_hover_min_m, flight_hover_max_m)
		var desired_y: float = _query_ground_y(my_pos.x, my_pos.z) + desired_h
		var dir: Vector3 = to_target / dist_xz if dist_xz > 0.05 else Vector3.ZERO
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
		velocity.y = clampf((desired_y - my_pos.y) * 2.6, -12.0, 12.0)

	func _step_windup(dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var apex_y: float = _query_ground_y(my_pos.x, my_pos.z) + flight_hover_max_m
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 4.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 4.0))
		velocity.y = clampf((apex_y - my_pos.y) * 3.8, -6.0, 14.0)
		var flat := Vector3(dive_target_pos.x - my_pos.x, 0.0, dive_target_pos.z - my_pos.z)
		if flat.length_squared() > 0.1:
			_face_direction(flat.normalized(), dt * 1.4)
		if state_time >= attack_windup_s:
			set_state("active")

	func _step_active(dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var dive_point: Vector3 = dive_target_pos + Vector3(0.0, 1.8, 0.0)
		var to_dive: Vector3 = dive_point - my_pos
		var dive_spd: float = maxf(24.0, move_speed * 2.8)
		if to_dive.length() > 1.2:
			var dir: Vector3 = to_dive.normalized()
			velocity = dir * dive_spd
			_face_direction(Vector3(dir.x, 0.0, dir.z), dt * 2.0)
		else:
			velocity = Vector3.ZERO
		if not pending_strike_emitted and state_time >= attack_active_s * 0.45:
			pending_strike_emitted = true
			_on_attack_active()
		if state_time >= attack_active_s:
			if not pending_strike_emitted:
				pending_strike_emitted = true
				_on_attack_active()
			_attack_cooldown_timer = maxf(0.25, attack_cooldown_s)
			set_state("recovery")

	func _step_recovery(dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var lift_y: float = _query_ground_y(my_pos.x, my_pos.z) + lerpf(flight_hover_min_m, flight_hover_max_m, 0.62)
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 3.5))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 3.5))
		velocity.y = clampf((lift_y - my_pos.y) * 3.0, -8.0, 14.0)
		if state_time >= attack_recovery_s:
			set_state("chase" if get_current_target_node() != null else "patrol")

	func _step_kneel(dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var drop_y: float = _query_ground_y(my_pos.x, my_pos.z) + 1.1
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 8.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 8.0))
		velocity.y = clampf((drop_y - my_pos.y) * 4.8, -18.0, 6.0)
		if state_time >= _active_kneel_duration_s:
			current_poise = 0.0
			set_state("chase" if get_current_target_node() != null else "patrol")

	func _step_parry_stun(dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var drop_y: float = _query_ground_y(my_pos.x, my_pos.z) + 1.4
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 8.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 8.0))
		velocity.y = clampf((drop_y - my_pos.y) * 4.2, -16.0, 6.0)
		if state_time >= _stun_duration_s:
			set_state("recovery")

	func _update_flight_height(my_pos: Vector3, dt: float) -> void:
		var g_y: float = _query_ground_y(my_pos.x, my_pos.z)
		var target_h: float = clampf(hover_alt_target + sin(_bob_phase) * 1.4, flight_hover_min_m, flight_hover_max_m)
		var desired_y: float = g_y + target_h
		velocity.y = clampf((desired_y - my_pos.y) * 2.5, -10.0, 10.0)
		if dt <= 0.0:
			velocity.y = 0.0

	func _query_ground_y(x: float, z: float) -> float:
		if _world_gen != null:
			return _world_gen.sample_height(x, z)
		return home_pos.y if _home_captured else _base_ground_y


class SplitjawSerpentMonster extends GiantMonsterBase:
	const SEGMENT_COUNT: int = 14
	const SEGMENT_SPACING: float = 1.90
	const TOTAL_LENGTH_M: float = 28.0

	var spine_root: Node3D = null
	var segments: Array[Node3D] = []
	var mandibles: Array[Node3D] = [] # [UL, UR, LL, LR]
	var fin_pivots: Array[Node3D] = []
	var orbit_angle: float = 0.0
	var orbit_radius: float = 26.0
	var sweep_target_pos: Vector3 = Vector3.ZERO
	var _slither_phase: float = 0.0
	var _jaw_open: float = 0.14
	var _spine_world: Array[Vector3] = []
	var _spine_initialized: bool = false
	var _base_ground_y: float = 0.0

	func _ready() -> void:
		super._ready()
		_base_ground_y = _query_ground_y(home_pos.x, home_pos.z)
		orbit_angle = _rng.randf() * TAU
		if is_inside_tree():
			var my_pos: Vector3 = get_world_pos()
			if my_pos.y < _base_ground_y + flight_hover_min_m:
				set_world_pos(Vector3(my_pos.x, _base_ground_y + 15.0, my_pos.z))
		_init_spine_history()
		_update_segment_transforms(0.016)

	func _init_spine_history() -> void:
		var head_pos: Vector3 = get_world_pos()
		var back_dir: Vector3 = Vector3(sin(rotation.y), 0.0, cos(rotation.y)).normalized()
		if back_dir.length_squared() < 0.01:
			back_dir = Vector3.BACK
		_spine_world.clear()
		for i: int in range(SEGMENT_COUNT + 1):
			_spine_world.append(head_pos + back_dir * (float(i) * SEGMENT_SPACING))
		_spine_initialized = true

	func _on_choose_attack(target_pos: Vector3, _dist: float) -> void:
		var g_y: float = _query_ground_y(target_pos.x, target_pos.z)
		sweep_target_pos = Vector3(target_pos.x, g_y, target_pos.z)
		start_attack(
			"canyon_sweep",
			sweep_target_pos,
			attack_radius_m,
			attack_damage,
			attack_poise_damage,
			attack_windup_s,
			true,
			Color(0.95, 0.28, 0.36, 1.0)
		)

	func _on_tick_custom(delta: float) -> void:
		_slither_phase += delta * (4.6 if (state == "active" or state == "chase") else 2.6)
		var target_jaw: float = 0.14
		match state:
			"windup":
				target_jaw = 0.88
			"active":
				target_jaw = 1.0
			"kneel":
				target_jaw = 0.72
			"parry_stun":
				target_jaw = 0.56
			"dead":
				target_jaw = 0.35
		_jaw_open = lerpf(_jaw_open, target_jaw, minf(1.0, delta * 8.0))
		_apply_mandible_pose()
		_update_segment_transforms(delta)

	func _apply_mandible_pose() -> void:
		if mandibles.size() < 4:
			return
		# Split-jaw mandibles splay diagonally outward & apart (UL, UR, LL, LR).
		var yaw_splay: float = 0.14 + _jaw_open * 0.56
		var pitch_splay: float = 0.06 + _jaw_open * 0.34
		mandibles[0].rotation = Vector3(pitch_splay, yaw_splay, 0.0)
		mandibles[1].rotation = Vector3(pitch_splay, -yaw_splay, 0.0)
		mandibles[2].rotation = Vector3(-pitch_splay * 1.15, yaw_splay * 0.92, 0.0)
		mandibles[3].rotation = Vector3(-pitch_splay * 1.15, -yaw_splay * 0.92, 0.0)

	func _update_segment_transforms(dt: float) -> void:
		if not _spine_initialized:
			_init_spine_history()
		var head_pos: Vector3 = get_world_pos()
		_spine_world[0] = head_pos
		var inv_xf: Transform3D = (global_transform if is_inside_tree() else transform).affine_inverse()
		var amp: float = 0.25 if state == "kneel" else 0.75

		for i: int in range(1, _spine_world.size()):
			var prev: Vector3 = _spine_world[i - 1]
			var curr: Vector3 = _spine_world[i]
			var delta_vec: Vector3 = curr - prev
			var dist: float = delta_vec.length()
			if dist < 0.001:
				delta_vec = Vector3(sin(rotation.y), 0.0, cos(rotation.y))
				dist = 1.0
			var desired: Vector3 = prev + (delta_vec / dist) * SEGMENT_SPACING
			if state == "kneel":
				var g_y: float = _query_ground_y(desired.x, desired.z) + 0.9
				desired.y = lerpf(desired.y, g_y, minf(1.0, dt * 3.0))
			_spine_world[i] = desired

		var count: int = mini(segments.size(), _spine_world.size() - 1)
		for i: int in range(count):
			var seg_node: Node3D = segments[i]
			if seg_node == null or not is_instance_valid(seg_node):
				continue
			var seg_world: Vector3 = _spine_world[i + 1]
			var seg_fwd_w: Vector3 = (_spine_world[i] - seg_world)
			if seg_fwd_w.length_squared() < 0.0001:
				seg_fwd_w = Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
			else:
				seg_fwd_w = seg_fwd_w.normalized()
			var right_w: Vector3 = seg_fwd_w.cross(Vector3.UP)
			if right_w.length_squared() < 0.001:
				right_w = Vector3.RIGHT
			else:
				right_w = right_w.normalized()
			var slither_off: float = sin(_slither_phase - float(i) * 0.58) * amp * (0.25 + float(i) * 0.06)
			var up_w: Vector3 = right_w.cross(seg_fwd_w).normalized()
			var visual_world_pos: Vector3 = seg_world + right_w * slither_off
			seg_node.position = inv_xf * visual_world_pos
			var seg_basis_w: Basis = Basis(right_w, up_w, -seg_fwd_w).orthonormalized()
			var local_basis: Basis = inv_xf.basis * seg_basis_w
			seg_node.basis = local_basis.orthonormalized()

		for f_idx: int in range(fin_pivots.size()):
			var fp: Node3D = fin_pivots[f_idx]
			if fp == null or not is_instance_valid(fp):
				continue
			var side_sign: float = -1.0 if (f_idx % 2 == 0) else 1.0
			fp.rotation.z = side_sign * (0.12 + 0.14 * sin(_slither_phase * 0.85 - float(f_idx) * 0.45))

	func _step_patrol(dt: float) -> void:
		var target: Node3D = get_current_target_node()
		if target != null:
			set_state("chase")
			return
		orbit_angle += dt * 0.36
		var anchor: Vector3 = home_pos if _home_captured else get_world_pos()
		var goal := Vector3(
			anchor.x + cos(orbit_angle) * orbit_radius,
			_query_ground_y(anchor.x, anchor.z) + lerpf(flight_hover_min_m, flight_hover_max_m, 0.58) + sin(_slither_phase * 0.5) * 2.5,
			anchor.z + sin(orbit_angle) * orbit_radius
		)
		_steer_toward(goal, move_speed * 0.68, dt)

	func _step_chase(dt: float) -> void:
		var target: Node3D = get_current_target_node()
		var my_pos: Vector3 = get_world_pos()
		var anchor: Vector3 = home_pos if _home_captured else my_pos
		if target == null:
			clear_threat()
			set_state("patrol")
			return
		var tpos: Vector3 = target.global_position if target.is_inside_tree() else target.position
		if _dist_xz_sq(my_pos, anchor) > leash_radius * leash_radius * 1.15:
			clear_threat()
			set_state("patrol")
			return
		orbit_angle += dt * 0.68
		var dist_xz: float = Vector2(tpos.x - my_pos.x, tpos.z - my_pos.z).length()
		if dist_xz <= attack_range_m and _attack_cooldown_timer <= 0.0:
			_on_choose_attack(tpos, dist_xz)
			return
		var orbit_r: float = clampf(attack_range_m * 0.88, 16.0, 28.0)
		var goal := Vector3(
			tpos.x + cos(orbit_angle) * orbit_r,
			_query_ground_y(tpos.x, tpos.z) + lerpf(flight_hover_min_m, flight_hover_max_m, 0.45) + sin(_slither_phase * 0.7) * 2.0,
			tpos.z + sin(orbit_angle) * orbit_r
		)
		_steer_toward(goal, move_speed, dt)

	func _step_windup(dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var apex := Vector3(
			my_pos.x,
			_query_ground_y(my_pos.x, my_pos.z) + flight_hover_max_m,
			my_pos.z
		)
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 3.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 3.0))
		velocity.y = clampf((apex.y - my_pos.y) * 3.5, -6.0, 14.0)
		var flat := Vector3(sweep_target_pos.x - my_pos.x, 0.0, sweep_target_pos.z - my_pos.z)
		if flat.length_squared() > 0.1:
			_face_direction(flat.normalized(), dt * 1.5)
		if state_time >= attack_windup_s:
			set_state("active")

	func _step_active(dt: float) -> void:
		var sweep_point: Vector3 = sweep_target_pos + Vector3(0.0, 2.0, 0.0)
		_steer_toward(sweep_point, maxf(24.0, move_speed * 2.0), dt)
		if not pending_strike_emitted and state_time >= attack_active_s * 0.5:
			pending_strike_emitted = true
			_on_attack_active()
		if state_time >= attack_active_s:
			if not pending_strike_emitted:
				pending_strike_emitted = true
				_on_attack_active()
			_attack_cooldown_timer = maxf(0.35, attack_cooldown_s)
			set_state("recovery")

	func _step_recovery(dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var lift_goal := Vector3(
			my_pos.x + cos(orbit_angle) * 14.0,
			_query_ground_y(my_pos.x, my_pos.z) + flight_hover_max_m * 0.88,
			my_pos.z + sin(orbit_angle) * 14.0
		)
		_steer_toward(lift_goal, move_speed * 0.9, dt)
		if state_time >= attack_recovery_s:
			set_state("chase" if get_current_target_node() != null else "patrol")

	func _step_kneel(dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var drop_y: float = _query_ground_y(my_pos.x, my_pos.z) + 1.2
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 6.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 6.0))
		velocity.y = clampf((drop_y - my_pos.y) * 4.5, -18.0, 6.0)
		if state_time >= _active_kneel_duration_s:
			current_poise = 0.0
			set_state("chase" if get_current_target_node() != null else "patrol")

	func _step_parry_stun(dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var drop_y: float = _query_ground_y(my_pos.x, my_pos.z) + 1.6
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 6.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 6.0))
		velocity.y = clampf((drop_y - my_pos.y) * 4.0, -16.0, 6.0)
		if state_time >= _stun_duration_s:
			set_state("recovery")

	func _steer_toward(goal: Vector3, speed: float, dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var diff: Vector3 = goal - my_pos
		var dist: float = diff.length()
		if dist > 0.25:
			var dir: Vector3 = diff / dist
			velocity = dir * speed
			var flat := Vector3(dir.x, 0.0, dir.z)
			if flat.length_squared() > 0.01:
				_face_direction(flat.normalized(), dt * 1.4)
		else:
			velocity = Vector3.ZERO

	func _tick_visual_feedback(dt: float) -> void:
		if _hit_flash_timer > 0.0:
			_hit_flash_timer = maxf(0.0, _hit_flash_timer - dt)
			if visual_root != null:
				SlimeMat.set_hit_flash(visual_root, clampf(_hit_flash_timer / HIT_FLASH_DURATION_S, 0.0, 1.0))

	func _query_ground_y(x: float, z: float) -> float:
		if _world_gen != null:
			return _world_gen.sample_height(x, z)
		return home_pos.y if _home_captured else _base_ground_y


# ---------------------------------------------------------------------------
# Public Factory Builders
# ---------------------------------------------------------------------------

static func create_sporeling(pos: Vector3) -> GiantMonsterBase:
	var m := FungalBipedMonster.new()
	m.name = "Sporeling"
	m.monster_id = "sporeling"
	m.display_name = "Sporeling"
	m.biome_id = Contracts.BiomeId.MYCELIAL
	m.approx_height_m = 2.2
	m.body_radius_m = 0.65
	m.weakpoint_height_ratio = 0.84
	m.weakpoint_kneel_height_m = 1.0
	m.weakpoint_radius_m = 0.72
	m.move_speed = 5.6
	m.turn_speed = 6.2
	m.aggro_radius = 28.0
	m.leash_radius = 65.0
	m.attack_damage = 16.0
	m.attack_poise_damage = 14.0
	m.attack_range_m = 2.6
	m.attack_radius_m = 2.4
	m.attack_windup_s = 0.58
	m.attack_active_s = 0.18
	m.attack_recovery_s = 0.65
	m.attack_cooldown_s = 0.85
	m.is_boss = false
	m.set_base_stats(110.0, 42.0)
	m.loot_table = [
		{"item_id": "luminous_spore", "min": 1, "max": 3, "chance": 1.0},
		{"item_id": "jade_cap", "min": 1, "max": 2, "chance": 0.65},
	]
	m.position = pos
	m.set_home_pos(pos)
	m.setup_collision(0.65, 2.2, true)

	var vis := Node3D.new()
	vis.name = "VisualRoot"
	m.add_child(vis)

	var model: Node3D = _load_glb(SPORELING_GLB)
	var scale_f: float = 2.2 / 1.319
	if model != null:
		model.name = "SporelingModel"
		model.scale = Vector3.ONE * scale_f
		model.rotation.y = PI
		SlimeMat.apply_to_glb(model, {
			"preset": "fungus",
			"albedo_tex": SPORELING_ALBEDO,
			"emissive_tex": SPORELING_EMISSIVE,
			"emissive_tint": Color(0.38, 1.0, 0.72, 1.0),
			"emissive_strength": 1.45,
			"rim_color": Color(0.40, 1.0, 0.72, 1.0),
			"rim_intensity": 0.28,
			"self_glow": 0.22,
		})
		vis.add_child(model)
		m.model_root = model
		m.anim_player = _find_animation_player(model)

	var cap_group := _build_mushroom_cap_node("CrownCap", 0.72, 0.48, "jade", true)
	cap_group.position = Vector3(0.0, 1.88, 0.0)
	vis.add_child(cap_group)
	m.cap_group = cap_group

	var wp_node := Node3D.new()
	wp_node.name = "WeakpointCore"
	wp_node.position = Vector3(0.0, 1.85, 0.0)
	m.add_child(wp_node)

	m.set_visual_root(vis)
	m.set_weakpoint_node(wp_node)
	m.ensure_contact_shadow(0.95, 0.44)
	return m


static func create_rotcap_brute(pos: Vector3) -> GiantMonsterBase:
	var m := FungalBipedMonster.new()
	m.name = "RotcapBrute"
	m.monster_id = "rotcap_brute"
	m.display_name = "Rotcap Brute"
	m.biome_id = Contracts.BiomeId.MYCELIAL
	m.approx_height_m = 10.0
	m.body_radius_m = 2.35
	m.weakpoint_height_ratio = 0.80
	m.weakpoint_kneel_height_m = 1.65
	m.weakpoint_radius_m = 2.1
	m.move_speed = 3.8
	m.turn_speed = 3.6
	m.aggro_radius = 45.0
	m.leash_radius = 95.0
	m.attack_damage = 42.0
	m.attack_poise_damage = 38.0
	m.attack_range_m = 7.2
	m.attack_radius_m = 7.5
	m.attack_windup_s = 1.15
	m.attack_active_s = 0.28
	m.attack_recovery_s = 1.25
	m.attack_cooldown_s = 1.45
	m.toxic_slam_enabled = true
	m.toxic_pool_radius = 6.9
	m.toxic_pool_duration_s = 5.5
	m.is_boss = false
	m.set_base_stats(680.0, 220.0)
	m.loot_table = [
		{"item_id": "jade_cap", "min": 2, "max": 4, "chance": 1.0},
		{"item_id": "rose_cap", "min": 1, "max": 3, "chance": 0.85},
		{"item_id": "carapace", "min": 1, "max": 2, "chance": 0.75},
		{"item_id": "spore_crown", "min": 1, "max": 1, "chance": 0.30},
	]
	m.position = pos
	m.set_home_pos(pos)
	m.setup_collision(2.35, 10.0, true)

	var vis := Node3D.new()
	vis.name = "VisualRoot"
	m.add_child(vis)

	var model: Node3D = _load_glb(ROTCAP_GLB)
	var scale_f: float = 10.0 / 1.237
	if model != null:
		model.name = "RotcapModel"
		model.scale = Vector3.ONE * scale_f
		model.position = Vector3(0.0, 0.005 * scale_f, 0.0)
		model.rotation.y = PI
		SlimeMat.apply_to_glb(model, {
			"preset": "fungus",
			"albedo_tex": ROTCAP_ALBEDO,
			"emissive_tex": ROTCAP_EMISSIVE,
			"emissive_tint": Color(0.32, 0.96, 0.66, 1.0),
			"emissive_strength": 1.65,
			"rim_color": Color(0.38, 1.0, 0.70, 1.0),
			"rim_intensity": 0.34,
			"self_glow": 0.18,
		})
		vis.add_child(model)
		m.model_root = model
		m.anim_player = _find_animation_player(model)

	# Terraced bioluminescent fungal crown + shoulder shelf plates shaded with e_fungus.gdshader.
	var cap_group := Node3D.new()
	cap_group.name = "FungalCrownGroup"
	cap_group.position = Vector3(0.0, 8.65, -0.15)
	var lower_cap: Node3D = _build_mushroom_cap_node("LowerCrownCap", 3.35, 1.75, "jade", false)
	cap_group.add_child(lower_cap)
	var upper_cap: Node3D = _build_mushroom_cap_node("UpperCrownCap", 2.15, 1.35, "rose", false)
	upper_cap.position = Vector3(0.0, 1.05, 0.25)
	upper_cap.rotation = Vector3(0.08, 1.1, -0.06)
	cap_group.add_child(upper_cap)
	var left_shelf: Node3D = _build_mushroom_cap_node("LeftShoulderShelf", 1.75, 0.85, "jade", false)
	left_shelf.position = Vector3(-2.65, -1.95, 0.15)
	left_shelf.rotation = Vector3(0.10, 0.45, 0.34)
	cap_group.add_child(left_shelf)
	var right_shelf: Node3D = _build_mushroom_cap_node("RightShoulderShelf", 1.75, 0.85, "jade", false)
	right_shelf.position = Vector3(2.65, -1.95, 0.15)
	right_shelf.rotation = Vector3(0.10, -0.45, -0.34)
	cap_group.add_child(right_shelf)
	vis.add_child(cap_group)
	m.cap_group = cap_group

	var wp_node := Node3D.new()
	wp_node.name = "WeakpointSporeCore"
	wp_node.position = Vector3(0.0, 8.0, 0.0)
	m.add_child(wp_node)

	m.set_visual_root(vis)
	m.set_weakpoint_node(wp_node)
	m.ensure_contact_shadow(3.9, 0.50)
	return m


static func create_abyssal_moth(pos: Vector3) -> GiantMonsterBase:
	var m := AbyssalMothMonster.new()
	m.name = "AbyssalMoth"
	m.monster_id = "abyssal_moth"
	m.display_name = "Abyssal Moth"
	m.biome_id = Contracts.BiomeId.MYCELIAL
	m.approx_height_m = 14.0
	m.body_radius_m = 2.1
	m.weakpoint_height_ratio = 0.55
	m.weakpoint_kneel_height_m = 1.45
	m.weakpoint_radius_m = 2.2
	m.is_flying = true
	m.flight_hover_min_m = 6.0
	m.flight_hover_max_m = 18.0
	m.move_speed = 9.5
	m.turn_speed = 4.2
	m.aggro_radius = 60.0
	m.leash_radius = 120.0
	m.attack_damage = 38.0
	m.attack_poise_damage = 30.0
	m.attack_range_m = 18.0
	m.attack_radius_m = 6.2
	m.attack_windup_s = 1.05
	m.attack_active_s = 0.45
	m.attack_recovery_s = 1.35
	m.attack_cooldown_s = 1.8
	m.is_boss = false
	m.set_base_stats(580.0, 180.0)
	m.loot_table = [
		{"item_id": "luminous_spore", "min": 2, "max": 5, "chance": 1.0},
		{"item_id": "carapace", "min": 1, "max": 2, "chance": 0.70},
		{"item_id": "spore_membrane", "min": 1, "max": 2, "chance": 0.55},
		{"item_id": "spore_crown", "min": 1, "max": 1, "chance": 0.32},
	]
	m.position = pos + Vector3(0.0, 11.5, 0.0)
	m.set_home_pos(pos)
	m.setup_collision(2.1, 4.2, true)

	var vis := Node3D.new()
	vis.name = "VisualRoot"
	m.add_child(vis)

	var model: Node3D = _load_glb(MOTH_GLB)
	var body_scale: float = 5.4
	if model != null:
		model.name = "MothBodyModel"
		model.scale = Vector3.ONE * body_scale
		model.rotation.y = PI
		SlimeMat.apply_to_glb(model, {
			"preset": "fungus",
			"albedo_tex": MOTH_ALBEDO,
			"emissive_tex": MOTH_EMISSIVE,
			"emissive_tint": Color(0.95, 0.44, 0.74, 1.0),
			"emissive_strength": 1.85,
			"rim_color": Color(0.36, 1.0, 0.76, 1.0),
			"rim_intensity": 0.34,
			"self_glow": 0.30,
		})
		vis.add_child(model)

	# 14 m wingspan (6.65 m wing length per side from ±0.35 m thorax offset).
	var wing_mesh: ArrayMesh = _get_wing_mesh()
	var mat_l: ShaderMaterial = _make_wing_material(-1.0)
	var mat_r: ShaderMaterial = _make_wing_material(1.0)

	var pivot_l := Node3D.new()
	pivot_l.name = "WingPivotLeft"
	pivot_l.position = Vector3(-0.35, 0.25, 0.15)
	var wing_l := MeshInstance3D.new()
	wing_l.name = "WingLeft"
	wing_l.mesh = wing_mesh
	wing_l.scale = Vector3(6.65, 6.2, 1.0)
	wing_l.material_override = mat_l
	wing_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot_l.add_child(wing_l)
	vis.add_child(pivot_l)

	var pivot_r := Node3D.new()
	pivot_r.name = "WingPivotRight"
	pivot_r.position = Vector3(0.35, 0.25, 0.15)
	var wing_r := MeshInstance3D.new()
	wing_r.name = "WingRight"
	wing_r.mesh = wing_mesh
	wing_r.scale = Vector3(6.65, 6.2, 1.0)
	wing_r.material_override = mat_r
	wing_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot_r.add_child(wing_r)
	vis.add_child(pivot_r)

	m.wing_pivot_left = pivot_l
	m.wing_pivot_right = pivot_r
	m.wing_mat_left = mat_l
	m.wing_mat_right = mat_r

	# Glowing antennae plumes for readable silhouette forward facing (-Z).
	var ant_mat: ShaderMaterial = SlimeMat.make_cel({
		"preset": "crystal",
		"base_color": Color(0.95, 0.56, 0.80, 1.0),
		"self_glow": 0.72,
		"rim_color": Color(1.0, 0.65, 0.86, 1.0),
		"rim_intensity": 0.36,
	})
	var ant_mesh: ArrayMesh = _get_serpent_horn_mesh()
	for side_val: float in [-1.0, 1.0]:
		var ant := MeshInstance3D.new()
		ant.name = "AntennaLeft" if side_val < 0.0 else "AntennaRight"
		ant.mesh = ant_mesh
		ant.material_override = ant_mat
		ant.position = Vector3(side_val * 0.55, 1.25, -1.65)
		ant.rotation = Vector3(-0.95, side_val * -0.45, side_val * 0.25)
		ant.scale = Vector3(0.55, 1.15, 0.55)
		vis.add_child(ant)

	var wp_node := Node3D.new()
	wp_node.name = "WeakpointThoraxCore"
	wp_node.position = Vector3(0.0, 0.4, -0.8)
	m.add_child(wp_node)

	m.set_visual_root(vis)
	m.set_weakpoint_node(wp_node)
	m.ensure_contact_shadow(3.2, 0.36)
	return m


static func create_splitjaw_serpent(pos: Vector3) -> GiantMonsterBase:
	var m := SplitjawSerpentMonster.new()
	m.name = "SplitjawSerpent"
	m.monster_id = "splitjaw_serpent"
	m.display_name = "Splitjaw Serpent"
	m.biome_id = Contracts.BiomeId.MYCELIAL
	m.approx_height_m = 28.0
	m.body_radius_m = 2.4
	m.weakpoint_height_ratio = 0.25
	m.weakpoint_kneel_height_m = 1.65
	m.weakpoint_radius_m = 2.5
	m.is_flying = true
	m.flight_hover_min_m = 9.0
	m.flight_hover_max_m = 22.0
	m.move_speed = 13.0
	m.turn_speed = 3.8
	m.aggro_radius = 72.0
	m.leash_radius = 150.0
	m.attack_damage = 48.0
	m.attack_poise_damage = 44.0
	m.attack_range_m = 24.0
	m.attack_radius_m = 7.0
	m.attack_windup_s = 1.15
	m.attack_active_s = 0.55
	m.attack_recovery_s = 1.45
	m.attack_cooldown_s = 2.1
	m.is_boss = false
	m.set_base_stats(950.0, 260.0)
	m.loot_table = [
		{"item_id": "serpent_scale", "min": 3, "max": 6, "chance": 1.0},
		{"item_id": "raw_serpent_meat", "min": 1, "max": 3, "chance": 1.0},
		{"item_id": "monster_fang", "min": 1, "max": 3, "chance": 0.90},
		{"item_id": "aether_silver_ore", "min": 2, "max": 4, "chance": 0.70},
		{"item_id": "spore_crown", "min": 1, "max": 1, "chance": 0.45},
	]
	m.position = pos + Vector3(0.0, 15.0, 0.0)
	m.set_home_pos(pos)
	m.setup_collision(2.4, 4.8, true)

	var vis := Node3D.new()
	vis.name = "VisualRoot"
	m.add_child(vis)

	# Slime Finish palette: deep emerald-teal chitin plates, berry-coral spore crests/mandibles,
	# creamy-mint belly scutes, luminous aqua spore sacs, and warm amber-coral gullet weakpoint.
	var jade_chitin: ShaderMaterial = SlimeMat.make_cel({
		"preset": "boss",
		"base_color": Color(0.18, 0.52, 0.46, 1.0),
		"matte_shine": 0.48,
		"highlight_size": Vector2(0.24, 0.10),
		"rim_color": Color(0.42, 0.98, 0.80, 1.0),
		"rim_intensity": 0.38,
		"self_glow": 0.18,
	})
	var crimson_chitin: ShaderMaterial = SlimeMat.make_cel({
		"preset": "boss",
		"base_color": Color(0.72, 0.26, 0.40, 1.0),
		"matte_shine": 0.40,
		"highlight_size": Vector2(0.20, 0.09),
		"rim_color": Color(1.0, 0.56, 0.72, 1.0),
		"rim_intensity": 0.38,
		"self_glow": 0.20,
	})
	var sage_belly: ShaderMaterial = SlimeMat.make_cel({
		"preset": "organic",
		"base_color": Color(0.52, 0.78, 0.70, 1.0),
		"self_glow": 0.18,
		"rim_color": Color(0.68, 1.0, 0.90, 1.0),
		"rim_intensity": 0.18,
	})
	var spore_node_mat: ShaderMaterial = SlimeMat.make_cel({
		"preset": "crystal",
		"base_color": Color(0.46, 1.0, 0.76, 1.0),
		"self_glow": 0.88,
		"matte_shine": 0.90,
		"rim_color": Color(0.74, 1.0, 0.90, 1.0),
		"rim_intensity": 0.36,
	})
	var glow_core: ShaderMaterial = SlimeMat.make_cel({
		"preset": "crystal",
		"base_color": Color(1.0, 0.56, 0.40, 1.0),
		"self_glow": 0.92,
		"matte_shine": 0.88,
		"rim_color": Color(1.0, 0.78, 0.52, 1.0),
		"rim_intensity": 0.42,
	})

	# Split-jaw head facing -Z.
	var head := Node3D.new()
	head.name = "SplitjawHead"
	var skull := MeshInstance3D.new()
	skull.name = "SkullPlate"
	skull.mesh = _get_serpent_skull_mesh()
	skull.material_override = jade_chitin
	head.add_child(skull)

	var gullet := MeshInstance3D.new()
	gullet.name = "GulletWeakpointMesh"
	gullet.mesh = _get_serpent_eye_mesh()
	gullet.material_override = glow_core
	gullet.position = Vector3(0.0, 0.0, -1.05)
	gullet.scale = Vector3(0.72, 0.56, 0.88)
	head.add_child(gullet)

	var horn_mesh: ArrayMesh = _get_serpent_horn_mesh()
	var fin_mesh: ArrayMesh = _get_serpent_fin_mesh()
	for side_val: float in [-1.0, 1.0]:
		var horn := MeshInstance3D.new()
		horn.name = "CrestHornL" if side_val < 0.0 else "CrestHornR"
		horn.mesh = horn_mesh
		horn.material_override = crimson_chitin
		horn.position = Vector3(side_val * 0.82, 0.74, 0.52)
		horn.rotation = Vector3(1.16, side_val * 0.36, side_val * -0.24)
		horn.scale = Vector3(0.92, 2.25, 0.92)
		head.add_child(horn)

		# Sculpted lateral cranial hood frill framing the split-jaw silhouette.
		var hood := MeshInstance3D.new()
		hood.name = "HoodFrillL" if side_val < 0.0 else "HoodFrillR"
		hood.mesh = fin_mesh
		hood.material_override = crimson_chitin
		hood.position = Vector3(side_val * 0.92, 0.20, 0.65)
		hood.rotation = Vector3(0.18, PI if side_val < 0.0 else 0.0, side_val * 0.32)
		hood.scale = Vector3(2.35, 1.20, 1.45)
		head.add_child(hood)

		var eye := MeshInstance3D.new()
		eye.name = "EyeL" if side_val < 0.0 else "EyeR"
		eye.mesh = _get_serpent_eye_mesh()
		eye.material_override = glow_core
		eye.position = Vector3(side_val * 0.88, 0.38, -0.82)
		eye.scale = Vector3(0.28, 0.24, 0.34)
		head.add_child(eye)

	# 4 articulated split-jaw mandibles (UL, UR, LL, LR).
	var mand_mesh: ArrayMesh = _get_serpent_mandible_mesh()
	var mand_pivots: Array[Node3D] = []
	var mand_specs: Array[Dictionary] = [
		{"name": "MandibleUL", "pos": Vector3(-0.62, 0.32, -1.05), "scale": Vector3(1.02, 0.90, 1.26), "flip": false},
		{"name": "MandibleUR", "pos": Vector3(0.62, 0.32, -1.05), "scale": Vector3(-1.02, 0.90, 1.26), "flip": false},
		{"name": "MandibleLL", "pos": Vector3(-0.56, -0.28, -1.02), "scale": Vector3(0.94, -0.88, 1.18), "flip": true},
		{"name": "MandibleLR", "pos": Vector3(0.56, -0.28, -1.02), "scale": Vector3(-0.94, -0.88, 1.18), "flip": true},
	]
	for spec in mand_specs:
		var mp := Node3D.new()
		mp.name = str(spec["name"]) + "Pivot"
		mp.position = spec["pos"] as Vector3
		var mi := MeshInstance3D.new()
		mi.name = str(spec["name"])
		mi.mesh = mand_mesh
		mi.material_override = crimson_chitin
		# Use rotation instead of negative scale to keep outward-normal CW winding intact.
		var sx: float = absf((spec["scale"] as Vector3).x)
		var sy: float = absf((spec["scale"] as Vector3).y)
		var sz: float = absf((spec["scale"] as Vector3).z)
		var is_right: bool = (spec["scale"] as Vector3).x < 0.0
		var is_lower: bool = bool(spec["flip"])
		mi.scale = Vector3(sx, sy, sz)
		if is_right and is_lower:
			mi.rotation.z = PI
		elif is_right:
			mi.rotation.z = -PI * 0.5
		elif is_lower:
			mi.rotation.z = PI * 0.5
		mp.add_child(mi)
		head.add_child(mp)
		mand_pivots.append(mp)
	vis.add_child(head)
	m.mandibles = mand_pivots

	# 14 tapered sculpted body/tail segments (~28 m total length).
	var spine_root := Node3D.new()
	spine_root.name = "SerpentSpine"
	vis.add_child(spine_root)
	m.spine_root = spine_root

	var seg_mesh: ArrayMesh = _get_serpent_segment_mesh()
	var tail_mesh: ArrayMesh = _get_serpent_tail_mesh()
	var eye_orb_mesh: ArrayMesh = _get_serpent_eye_mesh()
	var seg_nodes: Array[Node3D] = []
	var fin_pivots: Array[Node3D] = []

	for i: int in range(SplitjawSerpentMonster.SEGMENT_COUNT):
		var t: float = float(i) / float(SplitjawSerpentMonster.SEGMENT_COUNT - 1)
		var taper: float = 1.0 - 0.72 * pow(t, 1.35)
		var is_tail: bool = i == SplitjawSerpentMonster.SEGMENT_COUNT - 1
		var seg := Node3D.new()
		seg.name = "TailTip" if is_tail else "BodySegment_%02d" % i

		var body_mi := MeshInstance3D.new()
		body_mi.name = "ChitinShell"
		body_mi.mesh = tail_mesh if is_tail else seg_mesh
		body_mi.material_override = crimson_chitin if (i % 3 == 1 and not is_tail) else jade_chitin
		body_mi.scale = Vector3(taper * 1.18, taper * 1.04, 1.08)
		seg.add_child(body_mi)

		if not is_tail:
			var belly_mi := MeshInstance3D.new()
			belly_mi.name = "VentralScute"
			belly_mi.mesh = seg_mesh
			belly_mi.material_override = sage_belly
			belly_mi.position = Vector3(0.0, -0.34 * taper, 0.0)
			belly_mi.scale = Vector3(taper * 0.78, taper * 0.48, 0.92)
			seg.add_child(belly_mi)

			var dorsal_mi := MeshInstance3D.new()
			dorsal_mi.name = "DorsalCrest"
			dorsal_mi.mesh = horn_mesh
			dorsal_mi.material_override = crimson_chitin
			dorsal_mi.position = Vector3(0.0, 0.85 * taper, 0.0)
			dorsal_mi.rotation = Vector3(0.85, 0.0, 0.0)
			dorsal_mi.scale = Vector3(0.40 * taper, 1.42 * taper, 0.58 * taper)
			seg.add_child(dorsal_mi)

			# Paired glowing flank spore sacs so the serpent reads unmistakably against canopy mist.
			if i == 1 or i == 3 or i == 5 or i == 7 or i == 9:
				for side_val: float in [-1.0, 1.0]:
					var sac := MeshInstance3D.new()
					sac.name = "SporeSac_%d_%s" % [i, "L" if side_val < 0.0 else "R"]
					sac.mesh = eye_orb_mesh
					sac.material_override = spore_node_mat
					sac.position = Vector3(side_val * 0.96 * taper, 0.16 * taper, -0.10)
					sac.scale = Vector3(0.24 * taper, 0.22 * taper, 0.34 * taper)
					seg.add_child(sac)
		else:
			# Flared tail paddle fins for an iconic gliding serpent silhouette.
			for side_val: float in [-1.0, 1.0]:
				var tf := MeshInstance3D.new()
				tf.name = "TailPaddle_%s" % ("L" if side_val < 0.0 else "R")
				tf.mesh = fin_mesh
				tf.material_override = crimson_chitin
				tf.position = Vector3(side_val * 0.08, 0.06, 1.25)
				if side_val < 0.0:
					tf.rotation.y = PI
				tf.scale = Vector3(1.65, 0.85, 1.85)
				seg.add_child(tf)

		# Lateral soaring gliding fins on segments 2, 4, 6.
		if i == 2 or i == 4 or i == 6:
			var fin_span: float = 4.15 if i == 2 else (3.30 if i == 4 else 2.35)
			for side_val: float in [-1.0, 1.0]:
				var fp := Node3D.new()
				fp.name = "GlideFin_%d_%s" % [i, "L" if side_val < 0.0 else "R"]
				fp.position = Vector3(side_val * 0.95 * taper, 0.10, 0.0)
				var fm := MeshInstance3D.new()
				fm.name = "FinBlade"
				fm.mesh = fin_mesh
				fm.material_override = crimson_chitin if i == 2 else jade_chitin
				if side_val < 0.0:
					fm.rotation.y = PI
				fm.scale = Vector3(fin_span, 1.0, 1.65)
				fp.add_child(fm)
				seg.add_child(fp)
				fin_pivots.append(fp)

		spine_root.add_child(seg)
		seg_nodes.append(seg)

	m.segments = seg_nodes
	m.fin_pivots = fin_pivots
	m._init_spine_history()
	m._update_segment_transforms(0.016)

	var wp_node := Node3D.new()
	wp_node.name = "WeakpointGulletCore"
	wp_node.position = Vector3(0.0, 0.0, -1.05)
	m.add_child(wp_node)

	m.set_visual_root(vis)
	m.set_weakpoint_node(wp_node)
	m.ensure_contact_shadow(3.8, 0.34)
	return m


static func get_spawn_table() -> Array[Dictionary]:
	return [
		{
			"monster_id": "sporeling",
			"factory": create_sporeling,
			"weight": 4.2,
			"min_count": 2,
			"max_count": 2,
		},
		{
			"monster_id": "rotcap_brute",
			"factory": create_rotcap_brute,
			"weight": 2.4,
			"min_count": 1,
			"max_count": 1,
		},
		{
			"monster_id": "abyssal_moth",
			"factory": create_abyssal_moth,
			"weight": 2.0,
			"min_count": 1,
			"max_count": 1,
		},
		{
			"monster_id": "splitjaw_serpent",
			"factory": create_splitjaw_serpent,
			"weight": 1.0,
			"min_count": 1,
			"max_count": 1,
		},
	]


# ---------------------------------------------------------------------------
# Internal Helpers: Asset Loading, Slime Style & Outward-Normal Meshes
# ---------------------------------------------------------------------------

static func _load_glb(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		push_warning("MobsMycelial: missing GLB '%s'" % path)
		return null
	var packed: PackedScene = _scene_cache.get(path, null) as PackedScene
	if packed == null:
		packed = load(path) as PackedScene
		if packed != null:
			_scene_cache[path] = packed
	if packed == null:
		return null
	return packed.instantiate() as Node3D


static func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var t: Texture2D = load(path) as Texture2D
	if t != null:
		_tex_cache[path] = t
	return t


static func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for c: Node in root.get_children():
		var found: AnimationPlayer = _find_animation_player(c)
		if found != null:
			return found
	return null


static func _make_wing_material(side: float) -> ShaderMaterial:
	if _wing_shader == null:
		var s := Shader.new()
		s.code = MOTH_WING_SHADER_CODE
		_wing_shader = s
	var mat := ShaderMaterial.new()
	mat.shader = _wing_shader
	mat.next_pass = null
	var tex: Texture2D = _load_tex(MOTH_WING_TEX)
	if tex != null:
		mat.set_shader_parameter("sprite_tex", tex)
	mat.set_shader_parameter("side", side)
	mat.set_shader_parameter("beat", 6.2)
	mat.set_shader_parameter("glow", 1.75)
	mat.set_shader_parameter("self_glow", 0.24)
	return mat


static func _build_mushroom_cap_node(
	node_name: String,
	radius: float,
	height: float,
	species: String,
	use_slime_cel: bool
) -> Node3D:
	var grp := Node3D.new()
	grp.name = node_name

	var cap_mi := MeshInstance3D.new()
	cap_mi.name = "CapDome"
	cap_mi.mesh = _get_cap_mesh()
	cap_mi.scale = Vector3(radius, height, radius)
	if use_slime_cel:
		cap_mi.material_override = SlimeMat.make_cel({
			"preset": "fungus",
			"albedo_tex": CAPTOP_ALBEDO,
			"rim_color": Color(0.40, 1.0, 0.72, 1.0),
			"rim_intensity": 0.28,
			"self_glow": 0.22,
		})
	else:
		var fmat: ShaderMaterial = BiomeMaterials.make_fungus_material(species, 3)
		fmat.set_shader_parameter("near_fade", 0.0)
		fmat.set_shader_parameter("creature", 1.0)
		fmat.set_shader_parameter("spot_glow", 1.1)
		fmat.set_shader_parameter("albedo_tex", _load_tex(CAPTOP_RUST_ALBEDO if species == "jade" else CAPTOP_ALBEDO))
		cap_mi.material_override = fmat
	grp.add_child(cap_mi)

	var gill_mi := MeshInstance3D.new()
	gill_mi.name = "CapGills"
	gill_mi.mesh = _get_gill_mesh()
	gill_mi.scale = Vector3(radius * 0.96, height * 0.45, radius * 0.96)
	if use_slime_cel:
		gill_mi.material_override = SlimeMat.make_cel({
			"preset": "crystal",
			"base_color": Color(0.42, 0.98, 0.74, 1.0),
			"self_glow": 0.65,
			"rim_intensity": 0.24,
		})
	else:
		var gmat: ShaderMaterial = BiomeMaterials.make_fungus_material(species, 2)
		gmat.set_shader_parameter("near_fade", 0.0)
		gmat.set_shader_parameter("creature", 1.0)
		gmat.set_shader_parameter("glow", 2.0)
		gill_mi.material_override = gmat
	grp.add_child(gill_mi)
	return grp


## Ensures every committed triangle uses Godot 4 CW front-face winding pointing along out_dir.
static func _add_tri_outward(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	ua: Vector2,
	ub: Vector2,
	uc: Vector2,
	ca: Color,
	cb: Color,
	cc: Color,
	out_dir: Vector3
) -> void:
	# In Godot 4 (right-handed, CW front face), (c - a).cross(b - a) points outward.
	var v1: Vector3 = a
	var v2: Vector3 = b
	var v3: Vector3 = c
	var u1: Vector2 = ua
	var u2: Vector2 = ub
	var u3: Vector2 = uc
	var c1: Color = ca
	var c2: Color = cb
	var c3: Color = cc
	var cw_n: Vector3 = (v3 - v1).cross(v2 - v1)
	if cw_n.dot(out_dir) < 0.0:
		v2 = c
		v3 = b
		u2 = uc
		u3 = ub
		c2 = cc
		c3 = cb
		cw_n = (v3 - v1).cross(v2 - v1)
	var n: Vector3 = cw_n.normalized() if cw_n.length_squared() > 0.000001 else out_dir.normalized()
	st.set_normal(n)
	st.set_color(c1)
	st.set_uv(u1)
	st.add_vertex(v1)
	st.set_normal(n)
	st.set_color(c2)
	st.set_uv(u2)
	st.add_vertex(v2)
	st.set_normal(n)
	st.set_color(c3)
	st.set_uv(u3)
	st.add_vertex(v3)


static func _get_wing_mesh() -> ArrayMesh:
	if _wing_mesh_cache != null:
		return _wing_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 8
	for i: int in range(segs):
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)
		var p00 := Vector3(u0, 0.5, 0.0)
		var p10 := Vector3(u1, 0.5, 0.0)
		var p11 := Vector3(u1, -0.5, 0.0)
		var p01 := Vector3(u0, -0.5, 0.0)
		_add_tri_outward(st, p00, p10, p11, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.BACK)
		_add_tri_outward(st, p00, p11, p01, Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.BACK)
	var mesh: ArrayMesh = st.commit()
	mesh.custom_aabb = AABB(Vector3(-1.1, -0.7, -1.1), Vector3(2.2, 1.4, 2.2))
	_wing_mesh_cache = mesh
	return _wing_mesh_cache


static func _get_cap_mesh() -> ArrayMesh:
	if _cap_mesh_cache != null:
		return _cap_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: int = 5
	var segs: int = 16
	for r: int in range(rings):
		var t0: float = float(r) / float(rings)
		var t1: float = float(r + 1) / float(rings)
		var rad0: float = maxf(0.02, sin(t0 * PI * 0.58))
		var rad1: float = sin(t1 * PI * 0.58)
		var y0: float = cos(t0 * PI * 0.52)
		var y1: float = cos(t1 * PI * 0.52)
		var col0 := Color(lerpf(1.0, 0.78, t0), 0.0, t0 * 0.85, 1.0 - t0 * 0.25)
		var col1 := Color(lerpf(1.0, 0.78, t1), 0.0, t1 * 0.85, 1.0 - t1 * 0.25)
		for s: int in range(segs):
			var a0: float = TAU * float(s) / float(segs)
			var a1: float = TAU * float(s + 1) / float(segs)
			var ripple0: float = 1.0 + 0.05 * sin(a0 * 5.0) * t0
			var ripple1: float = 1.0 + 0.05 * sin(a1 * 5.0) * t1
			var p00 := Vector3(cos(a0) * rad0 * ripple0, y0, sin(a0) * rad0 * ripple0)
			var p10 := Vector3(cos(a1) * rad0 * ripple0, y0, sin(a1) * rad0 * ripple0)
			var p11 := Vector3(cos(a1) * rad1 * ripple1, y1, sin(a1) * rad1 * ripple1)
			var p01 := Vector3(cos(a0) * rad1 * ripple1, y1, sin(a0) * rad1 * ripple1)
			var center_out: Vector3 = ((p00 + p10 + p11 + p01) * 0.25 + Vector3(0.0, 0.25, 0.0)).normalized()
			_add_tri_outward(st, p00, p10, p11, Vector2(float(s) / float(segs), t0), Vector2(float(s + 1) / float(segs), t0), Vector2(float(s + 1) / float(segs), t1), col0, col0, col1, center_out)
			_add_tri_outward(st, p00, p11, p01, Vector2(float(s) / float(segs), t0), Vector2(float(s + 1) / float(segs), t1), Vector2(float(s) / float(segs), t1), col0, col1, col1, center_out)
	_cap_mesh_cache = st.commit()
	return _cap_mesh_cache


static func _get_gill_mesh() -> ArrayMesh:
	if _gill_mesh_cache != null:
		return _gill_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 16
	var apex := Vector3(0.0, -0.35, 0.0)
	for s: int in range(segs):
		var a0: float = TAU * float(s) / float(segs)
		var a1: float = TAU * float(s + 1) / float(segs)
		var rim0 := Vector3(cos(a0), 0.12, sin(a0))
		var rim1 := Vector3(cos(a1), 0.12, sin(a1))
		var out_d: Vector3 = Vector3((rim0.x + rim1.x) * 0.25, -0.85, (rim0.z + rim1.z) * 0.25).normalized()
		_add_tri_outward(
			st, apex, rim0, rim1,
			Vector2(float(s) / float(segs), 1.0),
			Vector2(float(s) / float(segs), 0.0),
			Vector2(float(s + 1) / float(segs), 0.0),
			Color(0.65, 0.0, 0.35, 0.5),
			Color(1.0, 0.0, 0.85, 0.75),
			Color(1.0, 0.0, 0.85, 0.75),
			out_d
		)
	_gill_mesh_cache = st.commit()
	return _gill_mesh_cache


static func _build_loft_ring(t: float, rx: float, ry: float, ridge_h: float, z: float, segs: int) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for s: int in range(segs):
		var ang: float = TAU * float(s) / float(segs)
		var cx: float = cos(ang)
		var sy: float = sin(ang)
		var r_mod: float = 1.0 + 0.10 * sin(ang * 2.0) * (1.0 - t * 0.5)
		var y_off: float = ridge_h * pow(maxf(0.0, sy), 4.0)
		pts.append(Vector3(cx * rx * r_mod, sy * ry * r_mod + y_off, z))
	return pts


static func _get_serpent_segment_mesh() -> ArrayMesh:
	if _serpent_seg_cache != null:
		return _serpent_seg_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 16
	var slices: Array[Array] = [
		_build_loft_ring(0.0, 0.68, 0.58, 0.14, -1.05, segs),
		_build_loft_ring(0.5, 0.96, 0.82, 0.34, -0.05, segs),
		_build_loft_ring(1.0, 0.74, 0.62, 0.18, 1.05, segs),
	]
	_stitch_closed_loft(st, slices, segs)
	_serpent_seg_cache = st.commit()
	return _serpent_seg_cache


static func _get_serpent_tail_mesh() -> ArrayMesh:
	if _serpent_tail_cache != null:
		return _serpent_tail_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 12
	var slices: Array[Array] = [
		_build_loft_ring(0.0, 0.75, 0.62, 0.12, -1.0, segs),
		_build_loft_ring(0.5, 0.45, 0.36, 0.30, 0.45, segs),
		_build_loft_ring(1.0, 0.08, 0.08, 0.02, 2.25, segs),
	]
	_stitch_closed_loft(st, slices, segs)
	_serpent_tail_cache = st.commit()
	return _serpent_tail_cache


static func _get_serpent_skull_mesh() -> ArrayMesh:
	if _serpent_skull_cache != null:
		return _serpent_skull_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 16
	var slices: Array[Array] = [
		_build_loft_ring(0.0, 0.58, 0.44, 0.10, -1.45, segs),
		_build_loft_ring(0.4, 1.18, 0.78, 0.38, -0.35, segs),
		_build_loft_ring(0.8, 1.06, 0.74, 0.28, 0.72, segs),
		_build_loft_ring(1.0, 0.68, 0.56, 0.14, 1.45, segs),
	]
	_stitch_closed_loft(st, slices, segs)
	_serpent_skull_cache = st.commit()
	return _serpent_skull_cache


static func _get_serpent_mandible_mesh() -> ArrayMesh:
	if _serpent_mandible_cache != null:
		return _serpent_mandible_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 8
	var slices: Array[Array] = [
		_build_loft_ring(0.0, 0.04, 0.04, 0.02, -2.55, segs),
		_build_loft_ring(0.45, 0.28, 0.22, 0.16, -1.05, segs),
		_build_loft_ring(1.0, 0.36, 0.26, 0.08, 0.18, segs),
	]
	_stitch_closed_loft(st, slices, segs)
	_serpent_mandible_cache = st.commit()
	return _serpent_mandible_cache


static func _get_serpent_horn_mesh() -> ArrayMesh:
	if _serpent_horn_cache != null:
		return _serpent_horn_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 8
	var r0: Array[Vector3] = []
	var r1: Array[Vector3] = []
	var r2: Array[Vector3] = []
	for s: int in range(segs):
		var a: float = TAU * float(s) / float(segs)
		r0.append(Vector3(cos(a) * 0.28, 0.0, sin(a) * 0.28))
		r1.append(Vector3(cos(a) * 0.16 + 0.06, 0.58, sin(a) * 0.16 - 0.10))
		r2.append(Vector3(cos(a) * 0.03 + 0.12, 1.25, sin(a) * 0.03 - 0.28))
	var slices: Array[Array] = [r0, r1, r2]
	_stitch_closed_loft(st, slices, segs, Vector3.DOWN, Vector3.UP)
	_serpent_horn_cache = st.commit()
	return _serpent_horn_cache


static func _get_serpent_fin_mesh() -> ArrayMesh:
	if _serpent_fin_cache != null:
		return _serpent_fin_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root_f := Vector3(0.0, 0.08, -0.55)
	var root_b := Vector3(0.0, 0.04, 0.65)
	var mid_f := Vector3(0.58, 0.14, -0.22)
	var mid_b := Vector3(0.62, 0.02, 0.72)
	var tip := Vector3(1.0, -0.06, 0.52)
	var bot_f := Vector3(0.0, -0.08, -0.55)
	var bot_b := Vector3(0.0, -0.08, 0.65)
	var bot_mf := Vector3(0.58, -0.04, -0.22)
	var bot_mb := Vector3(0.62, -0.06, 0.72)

	# Upper fin faces (+Y outward).
	_add_tri_outward(st, root_f, mid_f, root_b, Vector2(0, 0), Vector2(0.6, 0), Vector2(0, 1), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.UP)
	_add_tri_outward(st, root_b, mid_f, mid_b, Vector2(0, 1), Vector2(0.6, 0), Vector2(0.6, 1), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.UP)
	_add_tri_outward(st, mid_f, tip, mid_b, Vector2(0.6, 0), Vector2(1, 0.5), Vector2(0.6, 1), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.UP)
	# Lower fin faces (-Y outward) so closed fin has zero culling gaps without inverted hulls.
	_add_tri_outward(st, bot_f, bot_b, bot_mf, Vector2(0, 0), Vector2(0, 1), Vector2(0.6, 0), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.DOWN)
	_add_tri_outward(st, bot_b, bot_mb, bot_mf, Vector2(0, 1), Vector2(0.6, 1), Vector2(0.6, 0), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.DOWN)
	_add_tri_outward(st, bot_mf, bot_mb, tip, Vector2(0.6, 0), Vector2(0.6, 1), Vector2(1, 0.5), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.DOWN)
	# Leading & trailing edges.
	_add_tri_outward(st, root_f, bot_f, mid_f, Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.FORWARD)
	_add_tri_outward(st, mid_f, bot_f, bot_mf, Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.FORWARD)
	_add_tri_outward(st, root_b, mid_b, bot_b, Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.BACK)
	_add_tri_outward(st, mid_b, bot_mb, bot_b, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Color.WHITE, Color.WHITE, Color.WHITE, Vector3.BACK)
	_serpent_fin_cache = st.commit()
	return _serpent_fin_cache


static func _get_serpent_eye_mesh() -> ArrayMesh:
	if _serpent_eye_cache != null:
		return _serpent_eye_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 10
	var slices: Array[Array] = [
		_build_loft_ring(0.0, 0.12, 0.12, 0.0, -0.75, segs),
		_build_loft_ring(0.5, 0.72, 0.72, 0.0, 0.0, segs),
		_build_loft_ring(1.0, 0.12, 0.12, 0.0, 0.75, segs),
	]
	_stitch_closed_loft(st, slices, segs)
	_serpent_eye_cache = st.commit()
	return _serpent_eye_cache


static func _stitch_closed_loft(
	st: SurfaceTool,
	slices: Array[Array],
	segs: int,
	cap_front_dir: Vector3 = Vector3.FORWARD,
	cap_back_dir: Vector3 = Vector3.BACK
) -> void:
	var n_rings: int = slices.size()
	for r: int in range(n_rings - 1):
		var ring0: Array = slices[r]
		var ring1: Array = slices[r + 1]
		var v0: float = float(r) / float(n_rings - 1)
		var v1: float = float(r + 1) / float(n_rings - 1)
		var c0 := Vector3.ZERO
		var c1 := Vector3.ZERO
		for s: int in range(segs):
			c0 += ring0[s] as Vector3
			c1 += ring1[s] as Vector3
		c0 /= float(segs)
		c1 /= float(segs)
		var mid_c: Vector3 = (c0 + c1) * 0.5
		for s: int in range(segs):
			var sn: int = (s + 1) % segs
			var p00: Vector3 = ring0[s] as Vector3
			var p10: Vector3 = ring0[sn] as Vector3
			var p11: Vector3 = ring1[sn] as Vector3
			var p01: Vector3 = ring1[s] as Vector3
			var u0: float = float(s) / float(segs)
			var u1: float = float(s + 1) / float(segs)
			var out_d: Vector3 = ((p00 + p10 + p11 + p01) * 0.25 - mid_c).normalized()
			_add_tri_outward(st, p00, p10, p11, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Color.WHITE, Color.WHITE, Color.WHITE, out_d)
			_add_tri_outward(st, p00, p11, p01, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1), Color.WHITE, Color.WHITE, Color.WHITE, out_d)
	# Cap front and back ends with outward normals.
	var front_ring: Array = slices[0]
	var fc := Vector3.ZERO
	for s: int in range(segs):
		fc += front_ring[s] as Vector3
	fc /= float(segs)
	for s: int in range(segs):
		var sn: int = (s + 1) % segs
		_add_tri_outward(st, fc, front_ring[s] as Vector3, front_ring[sn] as Vector3, Vector2(0.5, 0.5), Vector2(0, 0), Vector2(1, 0), Color.WHITE, Color.WHITE, Color.WHITE, cap_front_dir)
	var back_ring: Array = slices[n_rings - 1]
	var bc := Vector3.ZERO
	for s: int in range(segs):
		bc += back_ring[s] as Vector3
	bc /= float(segs)
	for s: int in range(segs):
		var sn: int = (s + 1) % segs
		_add_tri_outward(st, bc, back_ring[sn] as Vector3, back_ring[s] as Vector3, Vector2(0.5, 0.5), Vector2(1, 0), Vector2(0, 0), Color.WHITE, Color.WHITE, Color.WHITE, cap_back_dir)
