class_name Inventory
extends RefCounted

## Player inventory managing a 32-slot backpack (slots 0..7 double as the 8-slot hotbar),
## 7 equipment slots, carry weight/encumbrance, durability, and Valheim-style
## material discovery & automatic recipe unlocks.

const BACKPACK_SLOTS: int = 32
const HOTBAR_SLOTS: int = 8
const BASE_MAX_WEIGHT: float = 300.0
const EQUIP_KEYS: Array[String] = [
	"weapon",
	"shield",
	"head",
	"chest",
	"legs",
	"glider",
	"lantern",
]

const ITEM_DB_PATH: String = "res://scripts/data/item_db.gd"
const RECIPE_DB_PATH: String = "res://scripts/data/recipe_db.gd"

const DEFAULT_WEIGHT: float = 1.0
const DEFAULT_MAX_STACK: int = 50
const DEFAULT_MAX_DURABILITY: float = 100.0

signal changed
signal material_discovered(item_id: String)
signal recipe_unlocked(recipe_id: String)
signal equipment_changed(equip_key: String)

var slots: Array[Dictionary] = []
var hotbar: Array[int] = []
var equipment: Dictionary = {}
var discovered_materials: Dictionary = {}
var unlocked_recipes: Dictionary = {}
var max_weight: float = BASE_MAX_WEIGHT
var active_hotbar_idx: int = 0

var _item_db: Variant = null
var _recipe_db: Variant = null
var _owns_item_db: bool = false
var _owns_recipe_db: bool = false


func _init(item_db: Variant = null, recipe_db: Variant = null) -> void:
	_init_empty_containers()
	if item_db != null or recipe_db != null:
		set_dbs(item_db, recipe_db)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _owns_item_db and _item_db is Node:
			var n: Node = _item_db
			if is_instance_valid(n) and not n.is_inside_tree():
				n.free()
		_item_db = null
		if _owns_recipe_db and _recipe_db is Node:
			var r: Node = _recipe_db
			if is_instance_valid(r) and not r.is_inside_tree():
				r.free()
		_recipe_db = null


func _init_empty_containers() -> void:
	slots.clear()
	slots.resize(BACKPACK_SLOTS)
	for i: int in range(BACKPACK_SLOTS):
		slots[i] = {}

	hotbar.clear()
	hotbar.resize(HOTBAR_SLOTS)
	for i: int in range(HOTBAR_SLOTS):
		hotbar[i] = i

	equipment.clear()
	for key: String in EQUIP_KEYS:
		equipment[key] = {}


func set_dbs(item_db: Variant, recipe_db: Variant) -> void:
	if _owns_item_db and _item_db is Node and _item_db != item_db:
		var old_i: Node = _item_db
		if is_instance_valid(old_i) and not old_i.is_inside_tree():
			old_i.free()
	_owns_item_db = false
	_item_db = item_db

	if _owns_recipe_db and _recipe_db is Node and _recipe_db != recipe_db:
		var old_r: Node = _recipe_db
		if is_instance_valid(old_r) and not old_r.is_inside_tree():
			old_r.free()
	_owns_recipe_db = false
	_recipe_db = recipe_db


func _get_item_db() -> Variant:
	if _item_db != null and is_instance_valid(_item_db):
		return _item_db
	_owns_item_db = false
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var tree: SceneTree = ml
		if tree.root != null:
			var autoload: Node = tree.root.get_node_or_null(Contracts.AUTOLOAD_ITEMS)
			if autoload != null:
				_item_db = autoload
				return _item_db
	if ResourceLoader.exists(ITEM_DB_PATH):
		var script_res: Resource = load(ITEM_DB_PATH)
		if script_res is GDScript:
			var inst: Variant = (script_res as GDScript).new()
			if inst != null:
				if inst.has_method("ensure_loaded"):
					inst.call("ensure_loaded")
				_item_db = inst
				_owns_item_db = inst is Node
				return _item_db
	return null


func _get_recipe_db() -> Variant:
	if _recipe_db != null and is_instance_valid(_recipe_db):
		return _recipe_db
	_owns_recipe_db = false
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var tree: SceneTree = ml
		if tree.root != null:
			var autoload: Node = tree.root.get_node_or_null(Contracts.AUTOLOAD_RECIPES)
			if autoload != null:
				_recipe_db = autoload
				return _recipe_db
	if ResourceLoader.exists(RECIPE_DB_PATH):
		var script_res: Resource = load(RECIPE_DB_PATH)
		if script_res is GDScript:
			var inst: Variant = (script_res as GDScript).new()
			if inst != null:
				if inst.has_method("ensure_loaded"):
					inst.call("ensure_loaded")
				_recipe_db = inst
				_owns_recipe_db = inst is Node
				return _recipe_db
	return null


func _get_item_def(item_id: String) -> Dictionary:
	if item_id.is_empty():
		return {}
	var db: Variant = _get_item_db()
	if db != null and db.has_method("get_item"):
		var raw: Variant = db.call("get_item", item_id)
		if raw is Dictionary:
			return raw
	return {}


func _get_item_stats(item_id: String, quality: int = 1) -> Dictionary:
	if item_id.is_empty():
		return {}
	var db: Variant = _get_item_db()
	if db != null and db.has_method("get_item_stats"):
		var raw: Variant = db.call("get_item_stats", item_id, quality)
		if raw is Dictionary:
			return raw
	return _get_item_def(item_id)


func _get_max_stack(item_id: String) -> int:
	var def: Dictionary = _get_item_def(item_id)
	return maxi(1, int(def.get("max_stack", DEFAULT_MAX_STACK)))


func _get_item_weight(item_id: String) -> float:
	var def: Dictionary = _get_item_def(item_id)
	return maxf(0.0, float(def.get("weight", DEFAULT_WEIGHT)))


func get_item_max_durability(item_id: String, quality: int = 1) -> float:
	var stats: Dictionary = _get_item_stats(item_id, quality)
	return maxf(1.0, float(stats.get("max_durability", DEFAULT_MAX_DURABILITY)))


func _is_slot_valid(idx: int) -> bool:
	return idx >= 0 and idx < BACKPACK_SLOTS


func _is_empty_slot(entry: Dictionary) -> bool:
	return entry.is_empty() or str(entry.get("item_id", "")).is_empty() or int(entry.get("count", 0)) <= 0


func _sanitize_durability(val: float, max_dur: float) -> float:
	if not is_finite(val):
		return max_dur
	return clampf(val, 0.0, max_dur)


func _register_discovery(item_id: String) -> void:
	if item_id.is_empty() or discovered_materials.has(item_id):
		return
	discovered_materials[item_id] = true
	material_discovered.emit(item_id)

	var rdb: Variant = _get_recipe_db()
	if rdb == null or not rdb.has_method("get_unlocked_by_material"):
		return
	var unlocked: Variant = rdb.call("get_unlocked_by_material", item_id)
	if not (unlocked is Array):
		return
	for rec_variant: Variant in (unlocked as Array):
		if not (rec_variant is Dictionary):
			continue
		var rec_id: String = str((rec_variant as Dictionary).get("id", "")).strip_edges()
		if rec_id.is_empty() or unlocked_recipes.has(rec_id):
			continue
		unlocked_recipes[rec_id] = true
		recipe_unlocked.emit(rec_id)


func _resolve_equip_key(item_id: String) -> String:
	var def: Dictionary = _get_item_def(item_id)
	if def.is_empty() or not bool(def.get("equippable", false)):
		return ""
	var cat: String = str(def.get("category", "")).strip_edges().to_lower()
	match cat:
		"weapon", "bow", "tool", "build_tool":
			return "weapon"
		"shield":
			return "shield"
		"armor_head":
			return "head"
		"armor_chest":
			return "chest"
		"armor_legs":
			return "legs"
		"glider":
			return "glider"
		"lantern":
			return "lantern"
		_:
			return ""


## Adds up to `count` items into the backpack (stacking first, then filling empty slots).
## Returns the leftover count that did not fit (0 means all items were added).
func add_item(item_id: String, count: int, quality: int = 1, durability: float = 100.0) -> int:
	var clean_id: String = item_id.strip_edges()
	if clean_id.is_empty() or count <= 0:
		return maxi(0, count)

	var clamped_quality: int = maxi(1, quality)
	var max_stack: int = _get_max_stack(clean_id)
	var max_dur: float = get_item_max_durability(clean_id, clamped_quality)
	var clamped_dur: float = _sanitize_durability(durability, max_dur)
	var remaining: int = count

	# 1. Fill existing matching stacks first.
	if max_stack > 1:
		for i: int in range(BACKPACK_SLOTS):
			if remaining <= 0:
				break
			var slot: Dictionary = slots[i]
			if _is_empty_slot(slot):
				continue
			if str(slot.get("item_id", "")) != clean_id:
				continue
			if int(slot.get("quality", 1)) != clamped_quality:
				continue
			var cur_count: int = int(slot.get("count", 0))
			var space: int = max_stack - cur_count
			if space <= 0:
				continue
			var add_now: int = mini(remaining, space)
			slot["count"] = cur_count + add_now
			remaining -= add_now

	# 2. Place remaining items into empty slots.
	for i: int in range(BACKPACK_SLOTS):
		if remaining <= 0:
			break
		if not _is_empty_slot(slots[i]):
			continue
		var put_now: int = mini(remaining, max_stack)
		slots[i] = Contracts.make_item_stack(clean_id, put_now, clamped_quality, clamped_dur)
		remaining -= put_now

	var added: int = count - remaining
	if added > 0:
		_register_discovery(clean_id)
		changed.emit()
	return remaining


## Removes up to `count` items of `item_id` from backpack slots (non-hotbar first).
## Returns the actual amount removed.
func remove_item(item_id: String, count: int) -> int:
	var clean_id: String = item_id.strip_edges()
	if clean_id.is_empty() or count <= 0:
		return 0

	var removed: int = _remove_item_no_emit(clean_id, count)
	if removed > 0:
		changed.emit()
	return removed


func _remove_item_no_emit(item_id: String, count: int) -> int:
	var remaining: int = count
	# Drain backpack rows (8..31) before hotbar row (7..0) to protect active gear.
	for i: int in range(BACKPACK_SLOTS - 1, -1, -1):
		if remaining <= 0:
			break
		var slot: Dictionary = slots[i]
		if _is_empty_slot(slot):
			continue
		if str(slot.get("item_id", "")) != item_id:
			continue
		var have: int = int(slot.get("count", 0))
		var take: int = mini(remaining, have)
		var left: int = have - take
		if left <= 0:
			slots[i] = {}
		else:
			slot["count"] = left
		remaining -= take
	return count - remaining


func get_item_count(item_id: String) -> int:
	var clean_id: String = item_id.strip_edges()
	if clean_id.is_empty():
		return 0
	var total: int = 0
	for i: int in range(BACKPACK_SLOTS):
		var slot: Dictionary = slots[i]
		if _is_empty_slot(slot):
			continue
		if str(slot.get("item_id", "")) == clean_id:
			total += int(slot.get("count", 0))
	return total


func has_items(ingredients: Dictionary) -> bool:
	for raw_key: Variant in ingredients.keys():
		var item_id: String = str(raw_key).strip_edges()
		var need: int = int(ingredients[raw_key])
		if need <= 0:
			continue
		if item_id.is_empty() or get_item_count(item_id) < need:
			return false
	return true


func consume_items(ingredients: Dictionary) -> bool:
	if not has_items(ingredients):
		return false
	var any_removed: bool = false
	for raw_key: Variant in ingredients.keys():
		var item_id: String = str(raw_key).strip_edges()
		var need: int = int(ingredients[raw_key])
		if need <= 0:
			continue
		if _remove_item_no_emit(item_id, need) > 0:
			any_removed = true
	if any_removed:
		changed.emit()
	return true


func get_counts_dict() -> Dictionary:
	var counts: Dictionary = {}
	for i: int in range(BACKPACK_SLOTS):
		var slot: Dictionary = slots[i]
		if _is_empty_slot(slot):
			continue
		var item_id: String = str(slot.get("item_id", ""))
		counts[item_id] = int(counts.get(item_id, 0)) + int(slot.get("count", 0))
	return counts


func get_total_weight() -> float:
	var total: float = 0.0
	for i: int in range(BACKPACK_SLOTS):
		var slot: Dictionary = slots[i]
		if _is_empty_slot(slot):
			continue
		total += _get_item_weight(str(slot.get("item_id", ""))) * float(int(slot.get("count", 0)))
	for key: String in EQUIP_KEYS:
		var eq: Dictionary = equipment.get(key, {})
		if _is_empty_slot(eq):
			continue
		total += _get_item_weight(str(eq.get("item_id", "")))
	return total


func is_encumbered() -> bool:
	return get_total_weight() > max_weight


func get_weight_ratio() -> float:
	return get_total_weight() / maxf(1.0, max_weight)


func get_free_slot_count() -> int:
	var free_count: int = 0
	for i: int in range(BACKPACK_SLOTS):
		if _is_empty_slot(slots[i]):
			free_count += 1
	return free_count


func get_slot(slot_idx: int) -> Dictionary:
	if not _is_slot_valid(slot_idx):
		return {}
	return slots[slot_idx].duplicate(true)


func get_hotbar_slot(hotbar_idx: int) -> Dictionary:
	if hotbar_idx < 0 or hotbar_idx >= HOTBAR_SLOTS:
		return {}
	return get_slot(hotbar[hotbar_idx])


func move_slot(from_idx: int, to_idx: int) -> bool:
	if not _is_slot_valid(from_idx) or not _is_slot_valid(to_idx) or from_idx == to_idx:
		return false
	var src: Dictionary = slots[from_idx]
	if _is_empty_slot(src):
		return false
	var dst: Dictionary = slots[to_idx]

	if _is_empty_slot(dst):
		slots[to_idx] = src
		slots[from_idx] = {}
		changed.emit()
		return true

	var src_id: String = str(src.get("item_id", ""))
	var dst_id: String = str(dst.get("item_id", ""))
	var src_q: int = int(src.get("quality", 1))
	var dst_q: int = int(dst.get("quality", 1))
	var max_stack: int = _get_max_stack(src_id)

	if src_id == dst_id and src_q == dst_q and max_stack > 1:
		var dst_count: int = int(dst.get("count", 0))
		var space: int = max_stack - dst_count
		if space > 0:
			var src_count: int = int(src.get("count", 0))
			var move_amt: int = mini(space, src_count)
			dst["count"] = dst_count + move_amt
			var left: int = src_count - move_amt
			slots[from_idx] = {} if left <= 0 else Contracts.make_item_stack(
				src_id, left, src_q, float(src.get("durability", DEFAULT_MAX_DURABILITY))
			)
			changed.emit()
			return true

	# Otherwise swap the two slots.
	slots[to_idx] = src
	slots[from_idx] = dst
	changed.emit()
	return true


func split_stack(from_idx: int, to_idx: int, amount: int) -> bool:
	if not _is_slot_valid(from_idx) or not _is_slot_valid(to_idx) or from_idx == to_idx or amount <= 0:
		return false
	var src: Dictionary = slots[from_idx]
	if _is_empty_slot(src):
		return false
	var src_count: int = int(src.get("count", 0))
	if src_count <= amount:
		return false

	var src_id: String = str(src.get("item_id", ""))
	var src_q: int = int(src.get("quality", 1))
	var src_dur: float = float(src.get("durability", DEFAULT_MAX_DURABILITY))
	var dst: Dictionary = slots[to_idx]

	if _is_empty_slot(dst):
		slots[to_idx] = Contracts.make_item_stack(src_id, amount, src_q, src_dur)
		src["count"] = src_count - amount
		changed.emit()
		return true

	var max_stack: int = _get_max_stack(src_id)
	if (
		max_stack > 1
		and str(dst.get("item_id", "")) == src_id
		and int(dst.get("quality", 1)) == src_q
	):
		var dst_count: int = int(dst.get("count", 0))
		var move_amt: int = mini(amount, max_stack - dst_count)
		if move_amt <= 0:
			return false
		dst["count"] = dst_count + move_amt
		src["count"] = src_count - move_amt
		changed.emit()
		return true

	return false


func equip_slot(slot_idx: int) -> bool:
	if not _is_slot_valid(slot_idx):
		return false
	var src: Dictionary = slots[slot_idx]
	if _is_empty_slot(src):
		return false

	var item_id: String = str(src.get("item_id", ""))
	var equip_key: String = _resolve_equip_key(item_id)
	if equip_key.is_empty():
		return false

	var prev: Dictionary = equipment.get(equip_key, {})
	var src_count: int = int(src.get("count", 0))
	var new_eq: Dictionary = Contracts.make_item_stack(
		item_id,
		1,
		int(src.get("quality", 1)),
		float(src.get("durability", get_item_max_durability(item_id, int(src.get("quality", 1)))))
	)

	if src_count == 1:
		slots[slot_idx] = {} if _is_empty_slot(prev) else prev.duplicate(true)
	else:
		if not _is_empty_slot(prev):
			var empty_idx: int = _find_empty_slot()
			if empty_idx < 0:
				return false
			slots[empty_idx] = prev.duplicate(true)
		src["count"] = src_count - 1

	equipment[equip_key] = new_eq
	equipment_changed.emit(equip_key)
	changed.emit()
	return true


func unequip(equip_key: String) -> bool:
	if not equipment.has(equip_key):
		return false
	var eq: Dictionary = equipment[equip_key]
	if _is_empty_slot(eq):
		return false
	var empty_idx: int = _find_empty_slot()
	if empty_idx < 0:
		return false
	slots[empty_idx] = eq.duplicate(true)
	equipment[equip_key] = {}
	equipment_changed.emit(equip_key)
	changed.emit()
	return true


func get_equipped(equip_key: String) -> Dictionary:
	if not equipment.has(equip_key):
		return {}
	var eq: Dictionary = equipment[equip_key]
	if _is_empty_slot(eq):
		return {}
	return eq.duplicate(true)


func get_equip_stats(equip_key: String) -> Dictionary:
	var eq: Dictionary = get_equipped(equip_key)
	if eq.is_empty() or float(eq.get("durability", 0.0)) <= 0.0:
		return {}
	return _get_item_stats(str(eq.get("item_id", "")), int(eq.get("quality", 1)))


func repair_all_equipped() -> int:
	var repaired: int = 0
	for key: String in EQUIP_KEYS:
		var eq: Dictionary = equipment.get(key, {})
		if _is_empty_slot(eq):
			continue
		var item_id: String = str(eq.get("item_id", ""))
		var q: int = int(eq.get("quality", 1))
		var max_dur: float = get_item_max_durability(item_id, q)
		var cur_dur: float = float(eq.get("durability", max_dur))
		if cur_dur < max_dur:
			eq["durability"] = max_dur
			repaired += 1
			equipment_changed.emit(key)
	if repaired > 0:
		changed.emit()
	return repaired


func damage_equipped(equip_key: String, amount: float) -> void:
	if not equipment.has(equip_key) or amount <= 0.0 or not is_finite(amount):
		return
	var eq: Dictionary = equipment[equip_key]
	if _is_empty_slot(eq):
		return
	var cur_dur: float = float(eq.get("durability", 0.0))
	var next_dur: float = maxf(0.0, cur_dur - amount)
	if is_equal_approx(cur_dur, next_dur):
		return
	eq["durability"] = next_dur
	equipment_changed.emit(equip_key)
	changed.emit()


func get_total_armor() -> float:
	var total: float = 0.0
	var armor_keys: Array[String] = ["head", "chest", "legs"]
	for key: String in armor_keys:
		var stats: Dictionary = get_equip_stats(key)
		if stats.is_empty():
			continue
		total += maxf(0.0, float(stats.get("armor", 0.0)))
	return total


func has_discovered(item_id: String) -> bool:
	return discovered_materials.has(item_id)


func is_recipe_unlocked(recipe_id: String) -> bool:
	return unlocked_recipes.has(recipe_id)


func _find_empty_slot() -> int:
	for i: int in range(BACKPACK_SLOTS):
		if _is_empty_slot(slots[i]):
			return i
	return -1


func _sanitize_stack(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = raw
	var item_id: String = str(d.get("item_id", "")).strip_edges()
	var count: int = int(d.get("count", 0))
	if item_id.is_empty() or count <= 0:
		return {}
	var q: int = maxi(1, int(d.get("quality", 1)))
	var max_dur: float = get_item_max_durability(item_id, q)
	var dur: float = _sanitize_durability(float(d.get("durability", max_dur)), max_dur)
	return Contracts.make_item_stack(item_id, count, q, dur)


func to_dict() -> Dictionary:
	var slots_out: Array[Dictionary] = []
	slots_out.resize(BACKPACK_SLOTS)
	for i: int in range(BACKPACK_SLOTS):
		slots_out[i] = {} if _is_empty_slot(slots[i]) else slots[i].duplicate(true)

	var hotbar_out: Array[int] = []
	for i: int in range(HOTBAR_SLOTS):
		hotbar_out.append(hotbar[i])

	var equip_out: Dictionary = {}
	for key: String in EQUIP_KEYS:
		var eq: Dictionary = equipment.get(key, {})
		equip_out[key] = {} if _is_empty_slot(eq) else eq.duplicate(true)

	return {
		"slots": slots_out,
		"hotbar": hotbar_out,
		"equipment": equip_out,
		"discovered_materials": discovered_materials.duplicate(true),
		"unlocked_recipes": unlocked_recipes.duplicate(true),
		"max_weight": max_weight,
		"active_hotbar_idx": active_hotbar_idx,
	}


func from_dict(d: Dictionary) -> void:
	_init_empty_containers()
	discovered_materials.clear()
	unlocked_recipes.clear()

	var raw_slots: Variant = d.get("slots", [])
	if raw_slots is Array:
		var arr: Array = raw_slots
		var limit: int = mini(arr.size(), BACKPACK_SLOTS)
		for i: int in range(limit):
			slots[i] = _sanitize_stack(arr[i])

	var raw_hotbar: Variant = d.get("hotbar", [])
	if raw_hotbar is Array:
		var harr: Array = raw_hotbar
		var hlimit: int = mini(harr.size(), HOTBAR_SLOTS)
		for i: int in range(hlimit):
			var idx: int = int(harr[i])
			hotbar[i] = idx if _is_slot_valid(idx) else i

	var raw_equip: Variant = d.get("equipment", {})
	if raw_equip is Dictionary:
		var ed: Dictionary = raw_equip
		for key: String in EQUIP_KEYS:
			if ed.has(key):
				var stack: Dictionary = _sanitize_stack(ed[key])
				if not stack.is_empty():
					stack["count"] = 1
				equipment[key] = stack

	var raw_disc: Variant = d.get("discovered_materials", {})
	if raw_disc is Dictionary:
		for k: Variant in (raw_disc as Dictionary).keys():
			var id_str: String = str(k).strip_edges()
			if not id_str.is_empty() and bool((raw_disc as Dictionary)[k]):
				discovered_materials[id_str] = true
	elif raw_disc is Array:
		for k: Variant in (raw_disc as Array):
			var id_str: String = str(k).strip_edges()
			if not id_str.is_empty():
				discovered_materials[id_str] = true

	var raw_unlk: Variant = d.get("unlocked_recipes", {})
	if raw_unlk is Dictionary:
		for k: Variant in (raw_unlk as Dictionary).keys():
			var r_str: String = str(k).strip_edges()
			if not r_str.is_empty() and bool((raw_unlk as Dictionary)[k]):
				unlocked_recipes[r_str] = true
	elif raw_unlk is Array:
		for k: Variant in (raw_unlk as Array):
			var r_str: String = str(k).strip_edges()
			if not r_str.is_empty():
				unlocked_recipes[r_str] = true

	var raw_weight: float = float(d.get("max_weight", BASE_MAX_WEIGHT))
	max_weight = raw_weight if (is_finite(raw_weight) and raw_weight > 0.0) else BASE_MAX_WEIGHT
	active_hotbar_idx = clampi(int(d.get("active_hotbar_idx", 0)), 0, HOTBAR_SLOTS - 1)
	changed.emit()
