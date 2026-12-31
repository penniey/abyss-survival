class_name HarvestableTree
extends StaticBody3D

## Live choppable tree or hand-forageable plant spawned on demand when a player
## hits a MultiMesh foliage slot or interacts near it. Uses Slime Style shaders
## (anime_cel.gdshader / arena_foliage_leaf.gdshader / arena_foliage_plant.gdshader)
## with per-instance hit flash, damped shake, and gravity falling-log tip animation.

signal felled(node_id: String, drops: Array)
signal harvested(node_id: String, drops: Array)

const SLIME_MAT_PATH: String = "res://scripts/art/slime_mat.gd"

const HIT_FLASH_DECAY_S: float = 0.15
const SHAKE_DURATION_S: float = 0.24
const FALL_DURATION_S: float = 1.05
const FALL_TARGET_RAD: float = 1.50 # ~86 deg tip onto ground
const DESPAWN_DELAY_S: float = 3.50
const FORAGE_FADE_S: float = 0.24

@export var node_id: String = ""
@export var species: String = "oak"
@export var model_id: String = "oak_a"
@export var biome_id: int = Contracts.BiomeId.HOLLOWS
@export var required_tier: int = Contracts.ToolTier.FLINT
@export var hp: float = 80.0
@export var max_hp: float = 80.0
@export var drops: Array[Dictionary] = []
@export var is_fallen: bool = false
@export var is_forageable: bool = false
@export var trunk_radius: float = 0.55
@export var trunk_height: float = 6.5
@export var auto_free_after_fall: bool = true

var felled_callback: Callable = Callable()

var _visual_pivot: Node3D = null
var _mesh_instances: Array[MeshInstance3D] = []
var _collision_shape: CollisionShape3D = null
var _base_scale: Vector3 = Vector3.ONE
var _base_pivot_basis: Basis = Basis.IDENTITY

var _flash_val: float = 0.0
var _shake_timer: float = 0.0
var _shake_amp: float = 0.0
var _shake_axis: Vector3 = Vector3.RIGHT

var _fall_active: bool = false
var _fall_progress: float = 0.0
var _fall_axis: Vector3 = Vector3.RIGHT
var _despawn_timer: float = 0.0
var _forage_fade_active: bool = false
var _forage_fade_t: float = 0.0

static var _slime_mat_script: GDScript = null
static var _slime_mat_checked: bool = false


func _ready() -> void:
	if not is_in_group(Contracts.GRP_HARVEST):
		add_to_group(Contracts.GRP_HARVEST)
	if is_forageable and not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	collision_layer = 1
	collision_mask = 0
	if _visual_pivot == null:
		_visual_pivot = Node3D.new()
		_visual_pivot.name = "VisualPivot"
		add_child(_visual_pivot)
	if _collision_shape == null:
		_ensure_collision()


func configure(cfg: Dictionary) -> void:
	node_id = String(cfg.get("node_id", node_id))
	name = node_id if not node_id.is_empty() else "HarvestableTree"
	species = String(cfg.get("species", species))
	model_id = String(cfg.get("model_id", model_id))
	biome_id = int(cfg.get("biome_id", biome_id))
	is_forageable = bool(cfg.get("is_forageable", is_forageable))
	required_tier = int(cfg.get("required_tier", default_required_tier(species)))
	max_hp = maxf(1.0, float(cfg.get("max_hp", max_hp)))
	hp = clampf(float(cfg.get("hp", max_hp)), 0.0, max_hp)
	trunk_radius = maxf(0.18, float(cfg.get("trunk_radius", trunk_radius)))
	trunk_height = maxf(0.45, float(cfg.get("trunk_height", trunk_height)))
	drops.clear()
	var raw_drops: Variant = cfg.get("drops", [])
	if raw_drops is Array:
		for entry: Variant in (raw_drops as Array):
			if entry is Dictionary:
				var d: Dictionary = entry
				drops.append({
					"item_id": String(d.get("item_id", "wood")),
					"count": maxi(1, int(d.get("count", 1))),
				})
	if not is_in_group(Contracts.GRP_HARVEST):
		add_to_group(Contracts.GRP_HARVEST)
	if is_forageable and not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	collision_layer = 1
	collision_mask = 0
	if _visual_pivot == null:
		_visual_pivot = Node3D.new()
		_visual_pivot.name = "VisualPivot"
		add_child(_visual_pivot)
	_ensure_collision()


func setup_tree_visuals(
	wood_mesh: Mesh,
	leaf_mesh: Mesh,
	wood_mat: Material,
	leaf_mat: Material,
	visual_scale: Vector3 = Vector3.ONE
) -> void:
	_clear_visuals()
	_base_scale = visual_scale
	_visual_pivot.scale = _base_scale
	_base_pivot_basis = Basis.from_scale(_base_scale)
	if wood_mesh != null:
		var wood_mi: MeshInstance3D = MeshInstance3D.new()
		wood_mi.name = "Wood"
		wood_mi.mesh = wood_mesh
		wood_mi.material_override = wood_mat
		wood_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_visual_pivot.add_child(wood_mi)
		_mesh_instances.append(wood_mi)
	if leaf_mesh != null:
		var leaf_mi: MeshInstance3D = MeshInstance3D.new()
		leaf_mi.name = "Leaves"
		leaf_mi.mesh = leaf_mesh
		leaf_mi.material_override = leaf_mat
		leaf_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_pivot.add_child(leaf_mi)
		_mesh_instances.append(leaf_mi)


func setup_forage_visual(
	mesh: Mesh,
	mat: Material,
	visual_scale: Vector3 = Vector3.ONE
) -> void:
	_clear_visuals()
	_base_scale = visual_scale
	_visual_pivot.scale = _base_scale
	_base_pivot_basis = Basis.from_scale(_base_scale)
	if mesh != null:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Flora"
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_pivot.add_child(mi)
		_mesh_instances.append(mi)


static func default_required_tier(species_name: String) -> int:
	match species_name:
		"acacia":
			return Contracts.ToolTier.SUNSTEEL
		"gnarl":
			return Contracts.ToolTier.AETHER
		"oak", "ash":
			return Contracts.ToolTier.FLINT
		_:
			return Contracts.ToolTier.HAND


func apply_hit(damage_packet: Dictionary) -> Dictionary:
	if is_fallen:
		return {
			"hit": false,
			"blocked_tier": false,
			"felled": false,
			"drops": [],
			"hp": 0.0,
			"max_hp": max_hp,
			"node_id": node_id,
			"message": "Already harvested",
		}

	if is_forageable:
		var fg: Dictionary = _harvest_forageable()
		return {
			"hit": bool(fg.get("harvested", false)),
			"blocked_tier": false,
			"felled": bool(fg.get("harvested", false)),
			"drops": fg.get("drops", []),
			"hp": 0.0,
			"max_hp": max_hp,
			"node_id": node_id,
			"message": "",
		}

	var tool_tier: int = int(damage_packet.get("tool_tier", Contracts.ToolTier.HAND))
	if tool_tier < required_tier:
		var hit_dir_blk: Vector3 = _extract_horizontal_dir(damage_packet)
		_start_shake(hit_dir_blk, 0.025, 0.14)
		_apply_flash(0.28)
		return {
			"hit": false,
			"blocked_tier": true,
			"felled": false,
			"drops": [],
			"hp": hp,
			"max_hp": max_hp,
			"node_id": node_id,
			"required_tier": required_tier,
			"message": "Requires Tier %d Axe" % required_tier,
		}

	var raw_amount: float = maxf(0.0, float(damage_packet.get("amount", 10.0)))
	var hkind: int = int(damage_packet.get("harvest_kind", -1))
	var mult: float = 1.0
	if hkind != -1 and hkind != Contracts.HarvestKind.WOOD and hkind != Contracts.HarvestKind.FLORA:
		mult = 0.65
	var dmg: float = raw_amount * mult
	hp = maxf(0.0, hp - dmg)

	var hit_dir: Vector3 = _extract_horizontal_dir(damage_packet)
	_apply_flash(1.0)
	_start_shake(hit_dir, 0.085, SHAKE_DURATION_S)

	if hp <= 0.0:
		is_fallen = true
		_disable_collision()
		_start_fall(hit_dir)
		var out_drops: Array[Dictionary] = _clone_drops()
		felled.emit(node_id, out_drops)
		if felled_callback.is_valid():
			felled_callback.call(node_id, out_drops, _safe_world_pos())
		return {
			"hit": true,
			"blocked_tier": false,
			"felled": true,
			"drops": out_drops,
			"hp": 0.0,
			"max_hp": max_hp,
			"node_id": node_id,
			"message": "",
		}

	return {
		"hit": true,
		"blocked_tier": false,
		"felled": false,
		"drops": [],
		"hp": hp,
		"max_hp": max_hp,
		"node_id": node_id,
		"message": "",
	}


func interact(_player: Node = null) -> Dictionary:
	if is_fallen:
		return {
			"ok": false,
			"harvested": false,
			"drops": [],
			"node_id": node_id,
			"message": "Already harvested",
		}
	if not is_forageable and required_tier > Contracts.ToolTier.HAND:
		return {
			"ok": false,
			"harvested": false,
			"drops": [],
			"node_id": node_id,
			"required_tier": required_tier,
			"message": "Requires Tier %d Axe" % required_tier,
		}
	return _harvest_forageable()


func _process(delta: float) -> void:
	step_animation(delta)


## Advances flash, shake, fall, and forage-fade timers. Safe to call directly in headless tests.
func step_animation(delta: float) -> void:
	if delta <= 0.0:
		return

	if _flash_val > 0.0:
		_flash_val = maxf(0.0, _flash_val - delta / HIT_FLASH_DECAY_S)
		_set_visual_flash(_flash_val)

	if _fall_active:
		_fall_progress = minf(1.0, _fall_progress + delta / FALL_DURATION_S)
		if _visual_pivot != null:
			var angle: float = _fall_angle(_fall_progress)
			var tip_basis: Basis = Basis(_fall_axis, angle)
			_visual_pivot.basis = tip_basis * _base_pivot_basis
		if _fall_progress >= 1.0:
			_despawn_timer += delta
			if _despawn_timer > DESPAWN_DELAY_S - 0.8 and _visual_pivot != null:
				var sink_t: float = clampf((_despawn_timer - (DESPAWN_DELAY_S - 0.8)) / 0.8, 0.0, 1.0)
				_visual_pivot.position.y = -sink_t * 1.4
			if auto_free_after_fall and _despawn_timer >= DESPAWN_DELAY_S and is_inside_tree():
				queue_free()
		return

	if _forage_fade_active:
		_forage_fade_t = minf(1.0, _forage_fade_t + delta / FORAGE_FADE_S)
		if _visual_pivot != null:
			var s: float = maxf(0.001, 1.0 - _forage_fade_t * _forage_fade_t)
			_visual_pivot.scale = _base_scale * s
		if _forage_fade_t >= 1.0:
			if _visual_pivot != null:
				_visual_pivot.visible = false
			if auto_free_after_fall and is_inside_tree() and DisplayServer.get_name() != "headless":
				queue_free()
		return

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		if _visual_pivot != null:
			var ratio: float = _shake_timer / maxf(SHAKE_DURATION_S, 0.001)
			var wave: float = sin((1.0 - ratio) * TAU * 3.5) * _shake_amp * ratio
			_visual_pivot.basis = Basis(_shake_axis, wave) * _base_pivot_basis
	elif _visual_pivot != null and _visual_pivot.basis != _base_pivot_basis and not is_fallen:
		_visual_pivot.basis = _base_pivot_basis


func get_fall_angle_rad() -> float:
	return _fall_angle(_fall_progress)


func _harvest_forageable() -> Dictionary:
	is_fallen = true
	hp = 0.0
	_disable_collision()
	_forage_fade_active = true
	_forage_fade_t = 0.0
	var out_drops: Array[Dictionary] = _clone_drops()
	harvested.emit(node_id, out_drops)
	felled.emit(node_id, out_drops)
	if felled_callback.is_valid():
		felled_callback.call(node_id, out_drops, _safe_world_pos())
	return {
		"ok": true,
		"harvested": true,
		"drops": out_drops,
		"node_id": node_id,
		"message": "",
	}


func _fall_angle(t: float) -> float:
	if t <= 0.0:
		return 0.0
	if t < 0.84:
		var u: float = t / 0.84
		return FALL_TARGET_RAD * (u * u)
	# Small damped ground bounce after impact.
	var b: float = (t - 0.84) / 0.16
	return FALL_TARGET_RAD - sin(b * PI) * 0.09 * (1.0 - b * 0.5)


func _start_shake(hit_dir: Vector3, amp: float, duration: float) -> void:
	_shake_axis = Vector3.UP.cross(hit_dir).normalized()
	if _shake_axis.length_squared() < 0.001:
		_shake_axis = Vector3.RIGHT
	_shake_amp = amp
	_shake_timer = duration


func _start_fall(hit_dir: Vector3) -> void:
	_fall_axis = Vector3.UP.cross(hit_dir).normalized()
	if _fall_axis.length_squared() < 0.001:
		_fall_axis = Vector3.RIGHT
	_fall_active = true
	_fall_progress = 0.0
	_despawn_timer = 0.0


func _extract_horizontal_dir(damage_packet: Dictionary) -> Vector3:
	var kd: Variant = damage_packet.get("knock_dir", Vector3.ZERO)
	if kd is Vector3:
		var v: Vector3 = kd
		v.y = 0.0
		if v.length_squared() > 0.0001:
			return v.normalized()
	var hp_v: Variant = damage_packet.get("hit_pos", null)
	if hp_v is Vector3 and is_inside_tree():
		var delta_v: Vector3 = global_position - (hp_v as Vector3)
		delta_v.y = 0.0
		if delta_v.length_squared() > 0.0001:
			return delta_v.normalized()
	return Vector3.FORWARD


func _apply_flash(amount: float) -> void:
	_flash_val = clampf(amount, 0.0, 1.0)
	_set_visual_flash(_flash_val)


func _set_visual_flash(amount: float) -> void:
	var slime_script: GDScript = _get_slime_mat_script()
	if slime_script != null and slime_script.has_method("set_hit_flash"):
		slime_script.call("set_hit_flash", self, amount)
		return
	for mi: MeshInstance3D in _mesh_instances:
		if not is_instance_valid(mi):
			continue
		mi.set_instance_shader_parameter(&"inst_hit_flash", amount)


static func _get_slime_mat_script() -> GDScript:
	if not _slime_mat_checked:
		_slime_mat_checked = true
		if ResourceLoader.exists(SLIME_MAT_PATH):
			var loaded: Resource = ResourceLoader.load(SLIME_MAT_PATH)
			if loaded is GDScript:
				_slime_mat_script = loaded as GDScript
	return _slime_mat_script


func _ensure_collision() -> void:
	if _collision_shape == null:
		_collision_shape = CollisionShape3D.new()
		_collision_shape.name = "TrunkCollider"
		add_child(_collision_shape)
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = trunk_radius
	cyl.height = trunk_height
	_collision_shape.shape = cyl
	_collision_shape.position = Vector3(0.0, trunk_height * 0.5, 0.0)
	_collision_shape.disabled = is_fallen


func _disable_collision() -> void:
	if _collision_shape != null and is_instance_valid(_collision_shape):
		_collision_shape.set_deferred("disabled", true)
		_collision_shape.disabled = true
	collision_layer = 0


func _clear_visuals() -> void:
	if _visual_pivot == null:
		_visual_pivot = Node3D.new()
		_visual_pivot.name = "VisualPivot"
		add_child(_visual_pivot)
	for mi: MeshInstance3D in _mesh_instances:
		if is_instance_valid(mi):
			mi.queue_free()
	_mesh_instances.clear()


func _clone_drops() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in drops:
		out.append({
			"item_id": String(d.get("item_id", "wood")),
			"count": maxi(1, int(d.get("count", 1))),
		})
	return out


func _safe_world_pos() -> Vector3:
	if is_inside_tree():
		return global_position
	return position
