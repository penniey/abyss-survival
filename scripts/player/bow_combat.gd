class_name BowCombat
extends Node

## Physical gravity-arc bow archery matching Abyss Venture draw timings.
## Supports weakpoint 2.0x hits against giant_monster / boss_monster targets
## and consumes 1 arrow via callback or stock count. Zero mana or abilities.

signal draw_started()
signal draw_progress(fraction: float, is_perfect: bool)
signal draw_cancelled()
signal bow_shot_fired(origin: Vector3, dir: Vector3, speed: float, damage: float, is_perfect: bool)
signal arrow_hit(target: Node, packet: Dictionary, is_weakpoint: bool)
signal ammo_empty()

# Exact Abyss Venture bow draw timings (referenced from warrior.gd lines 202-205)
const MIN_DRAW_S: float = 0.10
const FULL_DRAW_S: float = 0.65
const PERFECT_END_S: float = 0.95
const DRAW_MOVE_MULT: float = 0.52

const PERFECT_DAMAGE_MULT: float = 1.15
const WEAKPOINT_DAMAGE_MULT: float = 2.0
const WEAKPOINT_POISE_MULT: float = 1.35
const ARROW_GRAVITY: float = 16.5
const ARROW_MAX_LIFE_S: float = 6.0
const DEFAULT_BOW_DAMAGE: float = 24.0
const DEFAULT_BOW_POISE: float = 18.0
const DEFAULT_PROJECTILE_SPEED: float = 44.0
const MIN_SPEED_FRACTION: float = 0.45
const MIN_DAMAGE_FRACTION: float = 0.40
const MIN_POISE_FRACTION: float = 0.35

@export var source_id: int = 1
@export var owner_body: Node3D = null
@export var projectile_parent: Node = null
@export var auto_physics_process: bool = false

## Optional callback: `() -> bool` returning true if 1 arrow was consumed from inventory.
var arrow_consumer: Callable = Callable()
## Optional callback: `() -> int` returning current arrow count.
var arrow_counter: Callable = Callable()
## Optional standalone arrow stock (-1 = unmanaged when no callback is set).
var arrow_stock: int = -1
## If true and no callback/stock is configured, block firing instead of allowing test shots.
var strict_ammo_without_callback: bool = false

# Equipped bow & arrow stats
var bow_damage: float = DEFAULT_BOW_DAMAGE
var bow_poise: float = DEFAULT_BOW_POISE
var bow_draw_speed: float = 1.0
var bow_projectile_speed: float = DEFAULT_PROJECTILE_SPEED
var bow_stamina_cost: float = 14.0

var arrow_item_id: String = "wood_arrow"
var arrow_damage: float = 0.0
var arrow_poise: float = 0.0
var arrow_velocity_mult: float = 1.0
var arrow_tool_tier: int = Contracts.ToolTier.HAND

# Draw state
var is_drawing: bool = false
var draw_time: float = 0.0
var _release_queued: bool = false
var _queued_origin: Vector3 = Vector3.ZERO
var _queued_dir: Vector3 = Vector3.FORWARD
var _shot_count: int = 0
var _active_arrows: Array[ArrowProjectile] = []


class ArrowProjectile:
	extends Node3D

	signal impacted(target: Node, hit_pos: Vector3, packet: Dictionary, is_weakpoint: bool)

	var velocity: Vector3 = Vector3.ZERO
	var gravity: float = ARROW_GRAVITY
	var damage: float = 0.0
	var poise: float = 0.0
	var source_id: int = 1
	var tool_tier: int = 0
	var is_perfect: bool = false
	var pierce: bool = false
	var max_life: float = ARROW_MAX_LIFE_S
	var elapsed: float = 0.0
	var is_active: bool = true
	var shooter: Node3D = null
	var exclude_rids: Array[RID] = []
	var hit_target_ids: Dictionary = {}
	var _stuck: bool = false
	var _stuck_life: float = 2.0

	func setup_arrow(
		origin: Vector3,
		dir: Vector3,
		speed: float,
		p_damage: float,
		p_poise: float,
		p_source_id: int,
		p_tool_tier: int,
		p_is_perfect: bool,
		p_shooter: Node3D = null,
		p_gravity: float = ARROW_GRAVITY
	) -> void:
		position = origin
		var d: Vector3 = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
		velocity = d * maxf(1.0, speed)
		damage = p_damage
		poise = p_poise
		source_id = p_source_id
		tool_tier = p_tool_tier
		is_perfect = p_is_perfect
		shooter = p_shooter
		gravity = p_gravity
		elapsed = 0.0
		is_active = true
		_stuck = false
		hit_target_ids.clear()
		exclude_rids.clear()
		if shooter is CollisionObject3D:
			exclude_rids.append((shooter as CollisionObject3D).get_rid())
		_orient_along_velocity()
		if DisplayServer.get_name() != "headless":
			_build_visual()

	func _ready() -> void:
		if DisplayServer.get_name() != "headless" and get_child_count() == 0:
			_build_visual()

	func _physics_process(delta: float) -> void:
		step_projectile(delta)

	func step_projectile(delta: float) -> Dictionary:
		if delta <= 0.0:
			return {}
		elapsed += delta
		if _stuck:
			_stuck_life -= delta
			if _stuck_life <= 0.0:
				is_active = false
				if is_inside_tree():
					queue_free()
			return {}
		if not is_active or elapsed >= max_life:
			is_active = false
			if is_inside_tree():
				queue_free()
			return {}

		var prev_pos: Vector3 = global_position if is_inside_tree() else position
		velocity.y -= gravity * delta
		var next_pos: Vector3 = prev_pos + velocity * delta

		# Raycast hit detection against physics colliders when in a live world
		if is_inside_tree() and get_world_3d() != null:
			var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
			if space_state != null:
				var query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos)
				query.collide_with_bodies = true
				query.collide_with_areas = true
				query.exclude = exclude_rids
				var hit: Dictionary = space_state.intersect_ray(query)
				if not hit.is_empty():
					var collider: Object = hit.get("collider", null)
					var hit_pos: Vector3 = hit.get("position", next_pos)
					var shape_idx: int = int(hit.get("shape", -1))
					var target_node: Node = _resolve_monster_or_target(collider)
					if is_inside_tree():
						global_position = hit_pos
					else:
						position = hit_pos
					if target_node != null:
						var is_wp: bool = check_is_weakpoint(collider, shape_idx)
						var outcome: Dictionary = apply_target_hit(target_node, hit_pos, is_wp)
						if not pierce:
							is_active = false
							_stuck = true
							_stuck_life = 0.05
						return outcome
					else:
						# Hit terrain, wall, or build piece: lodge arrow cleanly
						_stuck = true
						velocity = Vector3.ZERO
						return {"hit_world": true, "hit_pos": hit_pos}

		if is_inside_tree():
			global_position = next_pos
		else:
			position = next_pos
		_orient_along_velocity()
		return {}

	func apply_target_hit(target: Node, hit_pos: Vector3, is_weakpoint: bool) -> Dictionary:
		if target == null or not is_instance_valid(target):
			return {}
		var tid: int = target.get_instance_id()
		if hit_target_ids.has(tid):
			return {}
		hit_target_ids[tid] = true

		var final_dmg: float = damage * (WEAKPOINT_DAMAGE_MULT if is_weakpoint else 1.0)
		var final_poise: float = poise * (WEAKPOINT_POISE_MULT if is_weakpoint else 1.0)
		var knock_dir: Vector3 = velocity.normalized() if velocity.length_squared() > 0.0001 else Vector3.FORWARD
		var packet: Dictionary = Contracts.make_damage_packet(
			final_dmg,
			final_poise,
			hit_pos,
			knock_dir,
			source_id,
			tool_tier,
			-1,
			is_weakpoint,
			false
		)
		if is_weakpoint:
			packet["pre_multiplied"] = true

		var result: Dictionary = {}
		if target.has_method("apply_hit"):
			var raw_res: Variant = target.call("apply_hit", packet)
			if raw_res is Dictionary:
				result = raw_res
		elif target.has_method("receive_hit"):
			var raw_res2: Variant = target.call("receive_hit", packet)
			if raw_res2 is Dictionary:
				result = raw_res2

		impacted.emit(target, hit_pos, packet, is_weakpoint)
		return {
			"target": target,
			"hit_pos": hit_pos,
			"packet": packet,
			"result": result,
			"is_weakpoint": is_weakpoint,
		}

	static func check_is_weakpoint(collider: Object, shape_idx: int = -1) -> bool:
		if collider == null:
			return false
		if collider.has_method("is_weakpoint_shape") and shape_idx >= 0:
			if bool(collider.call("is_weakpoint_shape", shape_idx)):
				return true
		if collider.has_meta("weakpoint") and bool(collider.get_meta("weakpoint")):
			return true
		if collider.has_meta("is_weakpoint") and bool(collider.get_meta("is_weakpoint")):
			return true
		if collider is Node:
			var n := collider as Node
			if n.is_in_group(&"weakpoint"):
				return true
			var nm: String = n.name.to_lower()
			if nm.contains("weakpoint") or nm.contains("headshot") or nm.contains("crit_spot"):
				return true
			var parent := n.get_parent()
			if parent != null and parent.has_meta("weakpoint_shape_idx") and int(parent.get_meta("weakpoint_shape_idx")) == shape_idx:
				return true
		return false

	static func _resolve_monster_or_target(collider: Object) -> Node:
		if not (collider is Node):
			return null
		var cur: Node = collider as Node
		var depth: int = 0
		while cur != null and depth < 5:
			if cur.is_in_group(Contracts.GRP_GIANT) or cur.is_in_group(Contracts.GRP_BOSS):
				return cur
			if cur.is_in_group(Contracts.GRP_HARVEST):
				return cur
			cur = cur.get_parent()
			depth += 1
		return null

	func _orient_along_velocity() -> void:
		if velocity.length_squared() < 0.001:
			return
		var fwd: Vector3 = velocity.normalized()
		var up_ref: Vector3 = Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
		var x_axis: Vector3 = up_ref.cross(fwd).normalized()
		var y_axis: Vector3 = fwd.cross(x_axis).normalized()
		basis = Basis(x_axis, y_axis, fwd)

	func _build_visual() -> void:
		if not ResourceLoader.exists("res://shaders/anime_cel.gdshader"):
			return
		var cel_shader: Shader = load("res://shaders/anime_cel.gdshader") as Shader
		if cel_shader == null:
			return

		var shaft := MeshInstance3D.new()
		shaft.name = "ArrowShaft"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.014
		cyl.bottom_radius = 0.014
		cyl.height = 0.72
		cyl.radial_segments = 6
		shaft.mesh = cyl
		shaft.rotation.x = PI * 0.5
		var shaft_mat := ShaderMaterial.new()
		shaft_mat.shader = cel_shader
		shaft_mat.set_shader_parameter("base_color", Color(0.56, 0.39, 0.24))
		shaft.material_override = shaft_mat
		add_child(shaft)

		var tip := MeshInstance3D.new()
		tip.name = "ArrowTip"
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.032
		cone.height = 0.14
		cone.radial_segments = 6
		tip.mesh = cone
		tip.position = Vector3(0.0, 0.0, 0.41)
		tip.rotation.x = PI * 0.5
		var tip_mat := ShaderMaterial.new()
		tip_mat.shader = cel_shader
		var tip_col := Color(1.0, 0.86, 0.32) if is_perfect else Color(0.76, 0.84, 0.92)
		tip_mat.set_shader_parameter("base_color", tip_col)
		if is_perfect:
			tip_mat.set_shader_parameter("self_glow", 1.2)
		tip.material_override = tip_mat
		add_child(tip)


func _ready() -> void:
	if owner_body == null and get_parent() is Node3D:
		owner_body = get_parent() as Node3D


func setup(p_owner: Node3D, p_source_id: int = 1, p_projectile_parent: Node = null) -> void:
	owner_body = p_owner
	source_id = p_source_id
	projectile_parent = p_projectile_parent


func set_equipped_bow(stats: Dictionary) -> void:
	if stats.is_empty():
		bow_damage = DEFAULT_BOW_DAMAGE
		bow_poise = DEFAULT_BOW_POISE
		bow_draw_speed = 1.0
		bow_projectile_speed = DEFAULT_PROJECTILE_SPEED
		bow_stamina_cost = 14.0
		return
	bow_damage = maxf(1.0, float(stats.get("damage", DEFAULT_BOW_DAMAGE)))
	bow_poise = maxf(1.0, float(stats.get("poise", DEFAULT_BOW_POISE)))
	bow_draw_speed = clampf(float(stats.get("draw_speed", 1.0)), 0.5, 2.5)
	bow_projectile_speed = maxf(12.0, float(stats.get("projectile_speed", DEFAULT_PROJECTILE_SPEED)))
	bow_stamina_cost = maxf(2.0, float(stats.get("stamina_cost", 14.0)))


func set_equipped_arrow(stats: Dictionary) -> void:
	if stats.is_empty():
		arrow_item_id = "wood_arrow"
		arrow_damage = 0.0
		arrow_poise = 0.0
		arrow_velocity_mult = 1.0
		arrow_tool_tier = Contracts.ToolTier.HAND
		return
	arrow_item_id = str(stats.get("id", stats.get("item_id", "wood_arrow")))
	arrow_damage = maxf(0.0, float(stats.get("damage", 0.0)))
	arrow_poise = maxf(0.0, float(stats.get("poise", 0.0)))
	arrow_velocity_mult = clampf(float(stats.get("velocity_mult", 1.0)), 0.5, 2.0)
	arrow_tool_tier = int(stats.get("tool_tier", Contracts.ToolTier.HAND))


func get_min_draw_duration() -> float:
	return maxf(0.04, MIN_DRAW_S / bow_draw_speed)


func get_full_draw_duration() -> float:
	return maxf(0.22, FULL_DRAW_S / bow_draw_speed)


func get_draw_fraction() -> float:
	if not is_drawing:
		return 0.0
	return clampf(draw_time / get_full_draw_duration(), 0.0, 1.0)


func get_move_speed_mult() -> float:
	return DRAW_MOVE_MULT if is_drawing else 1.0


func is_fully_drawn() -> bool:
	return is_drawing and draw_time >= get_full_draw_duration()


func is_perfect_window() -> bool:
	if not is_drawing:
		return false
	var full_s: float = get_full_draw_duration()
	var perf_span: float = PERFECT_END_S - FULL_DRAW_S
	return draw_time >= full_s and draw_time <= full_s + perf_span


func has_ammo() -> bool:
	if arrow_counter.is_valid():
		return int(arrow_counter.call()) > 0
	if arrow_stock >= 0:
		return arrow_stock > 0
	return not strict_ammo_without_callback


func start_draw() -> bool:
	if is_drawing:
		return false
	if not has_ammo():
		ammo_empty.emit()
		return false
	is_drawing = true
	draw_time = 0.0
	_release_queued = false
	draw_started.emit()
	return true


func cancel_draw() -> void:
	if not is_drawing:
		return
	is_drawing = false
	draw_time = 0.0
	_release_queued = false
	draw_cancelled.emit()


func release_draw(origin: Vector3, aim_dir: Vector3) -> ArrowProjectile:
	if not is_drawing:
		return null
	if draw_time < get_min_draw_duration():
		_release_queued = true
		_queued_origin = origin
		_queued_dir = aim_dir
		return null
	return _fire_arrow(origin, aim_dir)


func _physics_process(delta: float) -> void:
	if not auto_physics_process:
		return
	step_bow(delta, {})


func step_bow(delta: float, input_dict: Dictionary = {}) -> ArrowProjectile:
	if delta <= 0.0:
		return null
	_prune_arrows()

	var fired: ArrowProjectile = null
	var origin: Vector3 = input_dict.get("origin", _default_muzzle_origin())
	var aim_dir: Vector3 = input_dict.get("aim_dir", Vector3.FORWARD)
	var draw_held: bool = bool(input_dict.get("draw_held", is_drawing))
	var cancel_req: bool = bool(input_dict.get("cancel", false))

	if cancel_req and is_drawing:
		cancel_draw()
		return null

	if bool(input_dict.get("draw_start", false)) and not is_drawing:
		start_draw()

	if is_drawing:
		draw_time += delta
		draw_progress.emit(get_draw_fraction(), is_perfect_window())
		if _release_queued and draw_time >= get_min_draw_duration():
			fired = _fire_arrow(_queued_origin, _queued_dir)
		elif input_dict.has("draw_held") and not draw_held:
			fired = release_draw(origin, aim_dir)
	return fired


func get_active_arrows() -> Array[ArrowProjectile]:
	_prune_arrows()
	return _active_arrows


func _fire_arrow(origin: Vector3, aim_dir: Vector3) -> ArrowProjectile:
	var draw_t: float = get_draw_fraction()
	var is_perfect: bool = is_perfect_window()
	is_drawing = false
	draw_time = 0.0
	_release_queued = false

	if not _consume_one_arrow():
		ammo_empty.emit()
		return null

	_shot_count += 1
	var eased: float = pow(draw_t, 0.85)
	var perf_mult: float = PERFECT_DAMAGE_MULT if is_perfect else 1.0
	var total_base_dmg: float = bow_damage + arrow_damage
	var total_base_poise: float = bow_poise + arrow_poise
	var dmg: float = lerpf(total_base_dmg * MIN_DAMAGE_FRACTION, total_base_dmg, eased) * perf_mult
	var poise: float = lerpf(total_base_poise * MIN_POISE_FRACTION, total_base_poise, eased) * perf_mult
	var max_spd: float = bow_projectile_speed * arrow_velocity_mult
	var speed: float = lerpf(max_spd * MIN_SPEED_FRACTION, max_spd, eased)
	var dir: Vector3 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector3.FORWARD

	var arrow := ArrowProjectile.new()
	arrow.name = "Arrow_%d_%d" % [source_id, _shot_count]
	arrow.setup_arrow(origin, dir, speed, dmg, poise, source_id, arrow_tool_tier, is_perfect, owner_body, ARROW_GRAVITY)
	arrow.impacted.connect(_on_arrow_impacted)
	_active_arrows.append(arrow)

	var host: Node = projectile_parent
	if host == null and is_inside_tree():
		host = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	if host != null and is_instance_valid(host):
		host.add_child(arrow)
		arrow.global_position = origin

	bow_shot_fired.emit(origin, dir, speed, dmg, is_perfect)
	return arrow


func _consume_one_arrow() -> bool:
	if arrow_consumer.is_valid():
		return bool(arrow_consumer.call())
	if arrow_stock >= 0:
		if arrow_stock <= 0:
			return false
		arrow_stock -= 1
		return true
	return not strict_ammo_without_callback


func _default_muzzle_origin() -> Vector3:
	if owner_body != null and is_instance_valid(owner_body):
		var base_pos: Vector3 = owner_body.global_position if owner_body.is_inside_tree() else owner_body.position
		return base_pos + Vector3(0.0, 1.35, 0.0)
	return Vector3(0.0, 1.35, 0.0)


func _on_arrow_impacted(target: Node, hit_pos: Vector3, packet: Dictionary, is_weakpoint: bool) -> void:
	arrow_hit.emit(target, packet, is_weakpoint)


func _prune_arrows() -> void:
	var kept: Array[ArrowProjectile] = []
	for arrow in _active_arrows:
		if arrow != null and is_instance_valid(arrow) and arrow.is_active:
			kept.append(arrow)
	_active_arrows = kept
