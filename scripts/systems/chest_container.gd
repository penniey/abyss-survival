class_name ChestContainer
extends StaticBody3D

## Host-synced shared storage chest (16 slots wood, 24 slots reinforced)
## using T_DomedChest.glb in Slime Style with exclusive peer lock to prevent co-op dupes.

signal changed(chest_uid: String)
signal opened(chest_uid: String, peer_id: int)
signal closed(chest_uid: String, peer_id: int)

const WOOD_SLOTS: int = 16
const REINFORCED_SLOTS: int = 24
const DEFAULT_MAX_STACK: int = 50
const DEFAULT_MAX_DURABILITY: float = 100.0

const CHEST_GLB: String = "res://assets/models/arena/terraced/T_DomedChest.glb"
const SLIME_MAT_PATH: String = "res://scripts/art/slime_mat.gd"
const ANIME_CEL_SHADER_PATH: String = "res://shaders/anime_cel.gdshader"
const ITEM_DB_PATH: String = "res://scripts/data/item_db.gd"

var chest_uid: String = ""
var tier: int = 1
var slot_count: int = WOOD_SLOTS
var slots: Array[Dictionary] = []
var open_by_peer: int = 0
var display_name: String = "Storage Chest"

var _model_root: Node3D = null
var _collision_shape: CollisionShape3D = null
var _item_db_cache: Variant = null
var _owns_item_db: bool = false


func _init() -> void:
	_resize_slots(WOOD_SLOTS)


func _ready() -> void:
	if not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	if slots.size() != slot_count:
		_resize_slots(slot_count)


func _exit_tree() -> void:
	_free_owned_db()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_owned_db()


func _free_owned_db() -> void:
	if _owns_item_db and _item_db_cache is Node:
		var n: Node = _item_db_cache
		if is_instance_valid(n) and not n.is_inside_tree():
			n.free()
	_item_db_cache = null
	_owns_item_db = false


func setup(uid: String, p_tier: int = 1, build_visual: bool = true) -> void:
	chest_uid = uid.strip_edges()
	tier = maxi(1, p_tier)
	slot_count = REINFORCED_SLOTS if tier >= 2 else WOOD_SLOTS
	display_name = "Reinforced Chest" if tier >= 2 else "Storage Chest"
	open_by_peer = 0
	_resize_slots(slot_count)
	if not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	_ensure_collision()
	if build_visual:
		_build_visual()


func _resize_slots(target_count: int) -> void:
	slots.clear()
	slots.resize(target_count)
	for i: int in range(target_count):
		slots[i] = {}


func _ensure_collision() -> void:
	if _collision_shape != null and is_instance_valid(_collision_shape):
		return
	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "CollisionShape3D"
	var box: BoxShape3D = BoxShape3D.new()
	# Matches T_DomedChest.glb bounds (1.54 x 1.064 x 1.05 m).
	var scale_f: float = 1.08 if tier >= 2 else 1.0
	box.size = Vector3(1.54, 1.06, 1.05) * scale_f
	_collision_shape.shape = box
	_collision_shape.position = Vector3(0.0, 0.53 * scale_f, -0.035 * scale_f)
	add_child(_collision_shape)


func _load_slime_mat_script() -> GDScript:
	if ResourceLoader.exists(SLIME_MAT_PATH):
		var res: Resource = load(SLIME_MAT_PATH)
		if res is GDScript:
			return res
	return null


func _make_fallback_cel_material(opts: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	if ResourceLoader.exists(ANIME_CEL_SHADER_PATH):
		var sh: Resource = load(ANIME_CEL_SHADER_PATH)
		if sh is Shader:
			mat.shader = sh
	var has_tex: bool = opts.get("albedo_tex", null) != null
	mat.set_shader_parameter("base_color", opts.get("base_color", Color.WHITE if has_tex else Color(0.45, 0.31, 0.19, 1.0)))
	mat.set_shader_parameter("use_texture", has_tex and bool(opts.get("use_texture", true)))
	if has_tex:
		mat.set_shader_parameter("albedo_tex", opts["albedo_tex"])
	mat.set_shader_parameter("albedo_saturation", float(opts.get("albedo_saturation", 1.08)))
	mat.set_shader_parameter("gloss", float(opts.get("gloss", 0.18)))
	mat.set_shader_parameter("matte_shine", float(opts.get("matte_shine", 0.22)))
	mat.set_shader_parameter("self_glow", float(opts.get("self_glow", 0.13)))
	mat.set_shader_parameter("rim_color", opts.get("rim_color", Color(0.76, 0.88, 1.0, 1.0)))
	mat.set_shader_parameter("rim_intensity", float(opts.get("rim_intensity", 0.18)))
	mat.set_shader_parameter("edge_strength", float(opts.get("edge_strength", 0.56)))
	mat.set_shader_parameter("under_fade", float(opts.get("under_fade", 0.30)))
	return mat


func _apply_slime_style(node: Node, opts: Dictionary) -> void:
	var sm: GDScript = _load_slime_mat_script()
	if sm != null and sm.has_method("apply_to_glb"):
		sm.call("apply_to_glb", node, opts)
		return
	_replace_materials_recursive(node, opts)


func _replace_materials_recursive(node: Node, opts: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node
		var mesh: Mesh = mi.mesh
		if mesh != null:
			for s: int in range(mesh.get_surface_count()):
				var existing: Material = mi.get_surface_override_material(s)
				if existing == null:
					existing = mesh.surface_get_material(s)
				var surf_opts: Dictionary = opts.duplicate(true)
				if existing is StandardMaterial3D:
					var std: StandardMaterial3D = existing
					if std.albedo_texture != null:
						surf_opts["albedo_tex"] = std.albedo_texture
						surf_opts["use_texture"] = true
						surf_opts["base_color"] = Color.WHITE
					else:
						surf_opts["base_color"] = std.albedo_color
						surf_opts["use_texture"] = false
				mi.set_surface_override_material(s, _make_fallback_cel_material(surf_opts))
	for child: Node in node.get_children():
		_replace_materials_recursive(child, opts)


func _build_visual() -> void:
	if _model_root != null and is_instance_valid(_model_root):
		_model_root.queue_free()
	_model_root = Node3D.new()
	_model_root.name = "ChestVisual"
	add_child(_model_root)

	var scale_f: float = 1.08 if tier >= 2 else 1.0
	var style_opts: Dictionary = {
		"preset": "metal" if tier >= 2 else "wood",
		"gloss": 0.42 if tier >= 2 else 0.16,
		"rim_color": Color(0.72, 0.90, 1.0, 1.0) if tier >= 2 else Color(0.92, 0.80, 0.62, 1.0),
		"rim_intensity": 0.24 if tier >= 2 else 0.16,
	}

	if ResourceLoader.exists(CHEST_GLB):
		var packed: Resource = load(CHEST_GLB)
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			if inst is Node3D:
				var glb_node: Node3D = inst
				glb_node.scale = Vector3(scale_f, scale_f, scale_f)
				_apply_slime_style(glb_node, style_opts)
				_model_root.add_child(glb_node)
				return

	# Fallback sculpted box chest in Slime Style if GLB is unavailable.
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "ChestFallback"
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(1.4, 0.95, 0.95) * scale_f
	body.mesh = box
	body.position = Vector3(0.0, 0.475 * scale_f, 0.0)
	body.material_override = _make_fallback_cel_material({
		"base_color": Color(0.42, 0.48, 0.56, 1.0) if tier >= 2 else Color(0.48, 0.32, 0.18, 1.0),
		"use_texture": false,
		"gloss": 0.38 if tier >= 2 else 0.16,
	})
	_model_root.add_child(body)


func _get_item_def(item_id: String) -> Dictionary:
	if item_id.is_empty():
		return {}
	if _item_db_cache == null or not is_instance_valid(_item_db_cache):
		_owns_item_db = false
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree and (ml as SceneTree).root != null:
			var auto_db: Node = (ml as SceneTree).root.get_node_or_null(Contracts.AUTOLOAD_ITEMS)
			if auto_db != null:
				_item_db_cache = auto_db
		if _item_db_cache == null and ResourceLoader.exists(ITEM_DB_PATH):
			var script_res: Resource = load(ITEM_DB_PATH)
			if script_res is GDScript:
				var inst: Variant = (script_res as GDScript).new()
				if inst != null:
					if inst.has_method("ensure_loaded"):
						inst.call("ensure_loaded")
					_item_db_cache = inst
					_owns_item_db = inst is Node
	if _item_db_cache != null and _item_db_cache.has_method("get_item"):
		var raw: Variant = _item_db_cache.call("get_item", item_id)
		if raw is Dictionary:
			return raw
	return {}


func _get_max_stack(item_id: String) -> int:
	return maxi(1, int(_get_item_def(item_id).get("max_stack", DEFAULT_MAX_STACK)))


func _get_max_durability(item_id: String, quality: int = 1) -> float:
	if _item_db_cache != null and is_instance_valid(_item_db_cache) and _item_db_cache.has_method("get_item_stats"):
		var stats: Variant = _item_db_cache.call("get_item_stats", item_id, quality)
		if stats is Dictionary:
			return maxf(1.0, float((stats as Dictionary).get("max_durability", DEFAULT_MAX_DURABILITY)))
	return maxf(1.0, float(_get_item_def(item_id).get("max_durability", DEFAULT_MAX_DURABILITY)))


func _is_empty_slot(entry: Dictionary) -> bool:
	return entry.is_empty() or str(entry.get("item_id", "")).is_empty() or int(entry.get("count", 0)) <= 0


func is_open() -> bool:
	return open_by_peer != 0


func is_locked_by_other(peer_id: int) -> bool:
	return open_by_peer != 0 and open_by_peer != peer_id


func try_open(peer_id: int) -> bool:
	if peer_id <= 0:
		return false
	if is_locked_by_other(peer_id):
		return false
	open_by_peer = peer_id
	opened.emit(chest_uid, peer_id)
	return true


func close(peer_id: int = 0) -> void:
	if open_by_peer == 0:
		return
	if peer_id != 0 and open_by_peer != peer_id:
		return
	var prev: int = open_by_peer
	open_by_peer = 0
	closed.emit(chest_uid, prev)


func force_release_peer(peer_id: int) -> void:
	if open_by_peer == peer_id and peer_id != 0:
		open_by_peer = 0
		closed.emit(chest_uid, peer_id)


func interact(player: Node = null) -> bool:
	var peer_id: int = 1
	if player != null:
		var prop: Variant = player.get("peer_id")
		if prop is int and int(prop) > 0:
			peer_id = int(prop)
	return try_open(peer_id)


func get_prompt(peer_id: int = 1) -> String:
	if is_locked_by_other(peer_id):
		return "%s (In Use)" % display_name
	return "Open %s" % display_name


## Deposits up to `count` items into the chest (blocked if another peer holds the lock).
## Returns the leftover count that could not be stored (0 if all deposited).
func try_deposit(
	peer_id: int,
	item_id: String,
	count: int,
	quality: int = 1,
	durability: float = 100.0
) -> int:
	var clean_id: String = item_id.strip_edges()
	if clean_id.is_empty() or count <= 0:
		return maxi(0, count)
	if is_locked_by_other(peer_id):
		return count

	var clamped_q: int = maxi(1, quality)
	var max_stack: int = _get_max_stack(clean_id)
	var max_dur: float = _get_max_durability(clean_id, clamped_q)
	var clamped_dur: float = clampf(durability, 0.0, max_dur) if is_finite(durability) else max_dur
	var remaining: int = count

	# 1. Merge into matching stacks first.
	if max_stack > 1:
		for i: int in range(slots.size()):
			if remaining <= 0:
				break
			var slot: Dictionary = slots[i]
			if _is_empty_slot(slot):
				continue
			if str(slot.get("item_id", "")) != clean_id or int(slot.get("quality", 1)) != clamped_q:
				continue
			var cur: int = int(slot.get("count", 0))
			var space: int = max_stack - cur
			if space <= 0:
				continue
			var put: int = mini(remaining, space)
			slot["count"] = cur + put
			remaining -= put

	# 2. Fill empty chest slots.
	for i: int in range(slots.size()):
		if remaining <= 0:
			break
		if not _is_empty_slot(slots[i]):
			continue
		var put: int = mini(remaining, max_stack)
		slots[i] = Contracts.make_item_stack(clean_id, put, clamped_q, clamped_dur)
		remaining -= put

	if remaining < count:
		changed.emit(chest_uid)
	return remaining


## Withdraws up to `count` items from `slot_idx` (blocked if another peer holds the lock).
## Returns an ItemStack Dictionary (or `{}` if denied/empty).
func try_withdraw(peer_id: int, slot_idx: int, count: int) -> Dictionary:
	if is_locked_by_other(peer_id):
		return {}
	if slot_idx < 0 or slot_idx >= slots.size() or count <= 0:
		return {}
	var slot: Dictionary = slots[slot_idx]
	if _is_empty_slot(slot):
		return {}

	var item_id: String = str(slot.get("item_id", ""))
	var have: int = int(slot.get("count", 0))
	var take: int = mini(count, have)
	var q: int = int(slot.get("quality", 1))
	var dur: float = float(slot.get("durability", DEFAULT_MAX_DURABILITY))
	var left: int = have - take
	if left <= 0:
		slots[slot_idx] = {}
	else:
		slot["count"] = left

	changed.emit(chest_uid)
	return Contracts.make_item_stack(item_id, take, q, dur)


## Transfers items directly from a player's Inventory slot without risk of loss or duplication.
## Returns the number of items actually moved into this chest.
func try_deposit_from_inventory(peer_id: int, inv: Variant, from_slot: int, amount: int = -1) -> int:
	if is_locked_by_other(peer_id) or inv == null or not inv.has_method("get_slot"):
		return 0
	var stack_raw: Variant = inv.call("get_slot", from_slot)
	if not (stack_raw is Dictionary):
		return 0
	var stack: Dictionary = stack_raw
	if _is_empty_slot(stack):
		return 0
	var have: int = int(stack.get("count", 0))
	var req: int = have if amount <= 0 else mini(amount, have)
	var item_id: String = str(stack.get("item_id", ""))
	var q: int = int(stack.get("quality", 1))
	var dur: float = float(stack.get("durability", DEFAULT_MAX_DURABILITY))
	var leftover: int = try_deposit(peer_id, item_id, req, q, dur)
	var moved: int = req - leftover
	if moved <= 0:
		return 0
	var new_count: int = have - moved
	inv.slots[from_slot] = {} if new_count <= 0 else Contracts.make_item_stack(item_id, new_count, q, dur)
	inv.changed.emit()
	return moved


## Transfers items directly from a chest slot into a player's Inventory without loss or duplication.
## Returns the number of items actually transferred.
func try_withdraw_to_inventory(peer_id: int, slot_idx: int, inv: Variant, amount: int = -1) -> int:
	if is_locked_by_other(peer_id) or inv == null or not inv.has_method("add_item"):
		return 0
	if slot_idx < 0 or slot_idx >= slots.size():
		return 0
	var slot: Dictionary = slots[slot_idx]
	if _is_empty_slot(slot):
		return 0
	var have: int = int(slot.get("count", 0))
	var req: int = have if amount <= 0 else mini(amount, have)
	var taken: Dictionary = try_withdraw(peer_id, slot_idx, req)
	if taken.is_empty():
		return 0
	var item_id: String = str(taken.get("item_id", ""))
	var take_count: int = int(taken.get("count", 0))
	var q: int = int(taken.get("quality", 1))
	var dur: float = float(taken.get("durability", DEFAULT_MAX_DURABILITY))
	var leftover: int = int(inv.call("add_item", item_id, take_count, q, dur))
	if leftover > 0:
		# Put leftover straight back into the exact source slot (or any free slot).
		if _is_empty_slot(slots[slot_idx]):
			slots[slot_idx] = Contracts.make_item_stack(item_id, leftover, q, dur)
		else:
			slots[slot_idx]["count"] = int(slots[slot_idx].get("count", 0)) + leftover
		changed.emit(chest_uid)
	return take_count - leftover


func get_slot(slot_idx: int) -> Dictionary:
	if slot_idx < 0 or slot_idx >= slots.size():
		return {}
	return slots[slot_idx].duplicate(true)


func get_free_slot_count() -> int:
	var free_count: int = 0
	for i: int in range(slots.size()):
		if _is_empty_slot(slots[i]):
			free_count += 1
	return free_count


func get_item_count(item_id: String) -> int:
	var clean_id: String = item_id.strip_edges()
	if clean_id.is_empty():
		return 0
	var total: int = 0
	for i: int in range(slots.size()):
		var slot: Dictionary = slots[i]
		if not _is_empty_slot(slot) and str(slot.get("item_id", "")) == clean_id:
			total += int(slot.get("count", 0))
	return total


func get_snapshot() -> Dictionary:
	var slots_out: Array[Dictionary] = []
	slots_out.resize(slots.size())
	for i: int in range(slots.size()):
		slots_out[i] = {} if _is_empty_slot(slots[i]) else slots[i].duplicate(true)
	return {
		"chest_uid": chest_uid,
		"tier": tier,
		"slot_count": slot_count,
		"open_by_peer": open_by_peer,
		"slots": slots_out,
	}


func apply_snapshot(d: Dictionary) -> void:
	if d.has("chest_uid"):
		var incoming_uid: String = str(d.get("chest_uid", "")).strip_edges()
		if not incoming_uid.is_empty():
			chest_uid = incoming_uid

	if d.has("tier"):
		tier = maxi(1, int(d.get("tier", tier)))

	var target_count: int = REINFORCED_SLOTS if tier >= 2 else WOOD_SLOTS
	if d.has("slot_count"):
		var sc: int = int(d.get("slot_count", target_count))
		if sc == WOOD_SLOTS or sc == REINFORCED_SLOTS:
			target_count = sc
	slot_count = target_count
	display_name = "Reinforced Chest" if tier >= 2 else "Storage Chest"
	_resize_slots(slot_count)

	if d.has("open_by_peer"):
		open_by_peer = maxi(0, int(d.get("open_by_peer", 0)))

	var raw_slots: Variant = d.get("slots", [])
	if raw_slots is Array:
		var arr: Array = raw_slots
		var limit: int = mini(arr.size(), slot_count)
		for i: int in range(limit):
			var entry: Variant = arr[i]
			if not (entry is Dictionary):
				continue
			var sd: Dictionary = entry
			var item_id: String = str(sd.get("item_id", "")).strip_edges()
			var cnt: int = int(sd.get("count", 0))
			if item_id.is_empty() or cnt <= 0:
				continue
			var q: int = maxi(1, int(sd.get("quality", 1)))
			var max_dur: float = _get_max_durability(item_id, q)
			var dur_raw: float = float(sd.get("durability", max_dur))
			var dur: float = clampf(dur_raw, 0.0, max_dur) if is_finite(dur_raw) else max_dur
			slots[i] = Contracts.make_item_stack(item_id, cnt, q, dur)

	changed.emit(chest_uid)
