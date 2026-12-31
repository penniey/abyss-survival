class_name LightBudgetManager
extends Node

## Manages dynamic Light3D budgets across large co-op subterranean worlds so
## 50+ player torches/campfires never stall Forward+ shadow atlases or light clusters.
##
## Uses parallel typed arrays and fixed-size top-K selection buffers so periodic
## refreshes incur zero heap allocations per frame.

const UPDATE_INTERVAL_S: float = 0.15
const MAX_ACTIVE_LIGHTS: int = 96
const MAX_SHADOW_LIGHTS: int = Contracts.MAX_SHADOW_LIGHTS
const CULL_DISTANCE_M: float = 95.0
const CULL_DISTANCE_SQ: float = CULL_DISTANCE_M * CULL_DISTANCE_M
const PRIORITY_DIST_BIAS_M: float = 6.0

var _lights: Array[Light3D] = []
var _priorities: PackedInt32Array = PackedInt32Array()
var _wants_shadow: PackedByteArray = PackedByteArray()

# Reusable fixed-size selection buffers (zero per-frame / per-tick allocations).
var _active_indices: PackedInt32Array = PackedInt32Array()
var _active_scores: PackedFloat32Array = PackedFloat32Array()
var _active_flags: PackedByteArray = PackedByteArray()

var _shadow_indices: PackedInt32Array = PackedInt32Array()
var _shadow_scores: PackedFloat32Array = PackedFloat32Array()
var _shadow_flags: PackedByteArray = PackedByteArray()

var _timer_s: float = UPDATE_INTERVAL_S
var _focus_node: Node3D = null
var _has_explicit_focus_pos: bool = false
var _explicit_focus_pos: Vector3 = Vector3.ZERO

var _last_valid_count: int = 0
var _last_active_count: int = 0
var _last_shadow_count: int = 0


func _init() -> void:
	_active_indices.resize(MAX_ACTIVE_LIGHTS)
	_active_scores.resize(MAX_ACTIVE_LIGHTS)
	_shadow_indices.resize(MAX_SHADOW_LIGHTS)
	_shadow_scores.resize(MAX_SHADOW_LIGHTS)


func _ready() -> void:
	name = "LightBudgetManager"
	add_to_group(&"light_budget_manager")
	set_process(true)


func _process(delta: float) -> void:
	_timer_s += delta
	if _timer_s < UPDATE_INTERVAL_S:
		return
	_timer_s = 0.0
	update_budget(_resolve_focus_position())


## Registers a light with priority (higher wins shadow/active slots) and shadow preference.
func register_light(light: Light3D, priority: int = 1, wants_shadow: bool = false) -> void:
	if light == null or not is_instance_valid(light):
		return

	_configure_distance_fade(light)
	var existing_idx: int = _find_light_index(light)
	if existing_idx >= 0:
		_priorities[existing_idx] = priority
		_wants_shadow[existing_idx] = 1 if wants_shadow else 0
		_timer_s = UPDATE_INTERVAL_S
		return

	# Keep shadows disabled until the budget explicitly grants one of the <= 8 slots.
	light.shadow_enabled = false
	_lights.append(light)
	_priorities.append(priority)
	_wants_shadow.append(1 if wants_shadow else 0)
	_active_flags.append(0)
	_shadow_flags.append(0)
	_timer_s = UPDATE_INTERVAL_S


## Removes a light from management (O(1) swap-remove).
func unregister_light(light: Light3D) -> void:
	if light == null:
		return
	var idx: int = _find_light_index(light)
	if idx < 0:
		return
	_swap_remove(idx)
	_timer_s = UPDATE_INTERVAL_S


## Optionally tracks a specific focus node (e.g. local player) instead of the viewport camera.
func set_focus_node(node: Node3D) -> void:
	_focus_node = node
	_has_explicit_focus_pos = false


## Overrides the focus point directly (handy for headless tests or cutscenes).
func set_focus_position(pos: Vector3) -> void:
	_explicit_focus_pos = pos
	_has_explicit_focus_pos = true


## Clears any explicit focus position override.
func clear_focus_position() -> void:
	_has_explicit_focus_pos = false


## Immediately recomputes active and shadow light assignments around focus_pos.
func update_budget(focus_pos: Vector3) -> void:
	_timer_s = 0.0
	_prune_invalid_lights()

	var count: int = _lights.size()
	_last_valid_count = count
	if count == 0:
		_last_active_count = 0
		_last_shadow_count = 0
		return

	var must_cull_distant: bool = count > MAX_ACTIVE_LIGHTS
	var active_pick_count: int = 0
	var shadow_pick_count: int = 0

	for i in range(count):
		_active_flags[i] = 0
		_shadow_flags[i] = 0

		var light: Light3D = _lights[i]
		var lpos: Vector3 = light.global_position if light.is_inside_tree() else light.position
		var dist_sq: float = focus_pos.distance_squared_to(lpos)
		var eff_score: float = maxf(0.0, sqrt(dist_sq) - float(_priorities[i]) * PRIORITY_DIST_BIAS_M)

		# When over MAX_ACTIVE_LIGHTS, prioritize closer/higher-priority lights and exclude distant > 95 m lights.
		var eligible_active: bool = (not must_cull_distant) or (dist_sq <= CULL_DISTANCE_SQ)
		if eligible_active:
			active_pick_count = _insert_top_k(
				i, eff_score, _active_indices, _active_scores, active_pick_count, MAX_ACTIVE_LIGHTS
			)

		# Only consider lights within active range for the shadow atlas budget.
		if _wants_shadow[i] != 0 and dist_sq <= CULL_DISTANCE_SQ:
			shadow_pick_count = _insert_top_k(
				i, eff_score, _shadow_indices, _shadow_scores, shadow_pick_count, MAX_SHADOW_LIGHTS
			)

	for a in range(active_pick_count):
		_active_flags[_active_indices[a]] = 1

	var granted_shadows: int = 0
	for s in range(shadow_pick_count):
		var sidx: int = _shadow_indices[s]
		if _active_flags[sidx] != 0:
			_shadow_flags[sidx] = 1
			granted_shadows += 1

	var active_total: int = 0
	for i in range(count):
		var light: Light3D = _lights[i]
		var is_active: bool = _active_flags[i] != 0
		var has_shadow: bool = _shadow_flags[i] != 0
		if light.visible != is_active:
			light.visible = is_active
		if light.shadow_enabled != has_shadow:
			light.shadow_enabled = has_shadow
		if is_active:
			active_total += 1

	_last_active_count = active_total
	_last_shadow_count = granted_shadows


func get_registered_count() -> int:
	_prune_invalid_lights()
	return _lights.size()


func get_active_light_count() -> int:
	return _last_active_count


func get_shadow_light_count() -> int:
	return _last_shadow_count


func _configure_distance_fade(light: Light3D) -> void:
	if light is OmniLight3D or light is SpotLight3D:
		light.distance_fade_enabled = true
		light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
		light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
		light.distance_fade_shadow = Contracts.LIGHT_FADE_BEGIN


func _find_light_index(light: Light3D) -> int:
	var count: int = _lights.size()
	for i in range(count):
		if _lights[i] == light:
			return i
	return -1


func _prune_invalid_lights() -> void:
	var i: int = _lights.size() - 1
	while i >= 0:
		var light: Light3D = _lights[i]
		if light == null or not is_instance_valid(light):
			_swap_remove(i)
		i -= 1


func _swap_remove(idx: int) -> void:
	var last: int = _lights.size() - 1
	if idx < 0 or idx > last:
		return
	if idx != last:
		_lights[idx] = _lights[last]
		_priorities[idx] = _priorities[last]
		_wants_shadow[idx] = _wants_shadow[last]
		_active_flags[idx] = _active_flags[last]
		_shadow_flags[idx] = _shadow_flags[last]
	_lights.pop_back()
	_priorities.resize(last)
	_wants_shadow.resize(last)
	_active_flags.resize(last)
	_shadow_flags.resize(last)


func _insert_top_k(
	idx: int,
	score: float,
	indices: PackedInt32Array,
	scores: PackedFloat32Array,
	cur_len: int,
	max_k: int
) -> int:
	if max_k <= 0:
		return 0
	if cur_len == max_k and score >= scores[max_k - 1]:
		return cur_len
	var new_len: int = cur_len + 1 if cur_len < max_k else max_k
	var pos: int = new_len - 1
	while pos > 0 and score < scores[pos - 1]:
		indices[pos] = indices[pos - 1]
		scores[pos] = scores[pos - 1]
		pos -= 1
	indices[pos] = idx
	scores[pos] = score
	return new_len


func _resolve_focus_position() -> Vector3:
	if _has_explicit_focus_pos:
		return _explicit_focus_pos
	if _focus_node != null and is_instance_valid(_focus_node):
		return _focus_node.global_position if _focus_node.is_inside_tree() else _focus_node.position
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var cam: Camera3D = vp.get_camera_3d()
			if cam != null and is_instance_valid(cam):
				return cam.global_position
		var player_node: Node = get_tree().get_first_node_in_group(Contracts.GRP_PLAYER)
		if is_instance_valid(player_node) and player_node is Node3D:
			var p3d := player_node as Node3D
			return p3d.global_position if p3d.is_inside_tree() else p3d.position
	return Vector3.ZERO
