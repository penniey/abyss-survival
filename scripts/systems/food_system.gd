class_name FoodSystem
extends RefCounted

## Valheim-style 3-slot food system (zero hunger death, pure max HP / stamina / regen boosts).
## Prevents eating duplicate active food unless its remaining time is below 50%,
## replaces the slot with the lowest remaining time when full, and gently tapers
## bonuses during the final 20% of each food's duration (flashing fade window).

signal changed
signal food_eaten(item_id: String, action: String)
signal food_expired(item_id: String)

const MAX_SLOTS: int = 3
const BASE_HP: float = 60.0
const BASE_STAMINA: float = 60.0
const REFRESH_THRESHOLD_RATIO: float = 0.50
const FADE_START_RATIO: float = 0.20
const ITEM_DB_PATH: String = "res://scripts/data/item_db.gd"

var _active_foods: Array[Dictionary] = []
var _item_db_cache: Variant = null
var _owns_item_db: bool = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _owns_item_db and _item_db_cache != null and is_instance_valid(_item_db_cache) and _item_db_cache is Node:
			var n: Node = _item_db_cache
			if not n.is_inside_tree():
				n.free()
		_item_db_cache = null
		_owns_item_db = false


func _resolve_item_db(explicit_db: Variant = null) -> Variant:
	if explicit_db != null and is_instance_valid(explicit_db):
		return explicit_db
	if _item_db_cache != null and is_instance_valid(_item_db_cache):
		return _item_db_cache
	_owns_item_db = false

	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var tree: SceneTree = ml as SceneTree
		if tree.root != null:
			var auto_db: Node = tree.root.get_node_or_null(Contracts.AUTOLOAD_ITEMS)
			if auto_db != null:
				_item_db_cache = auto_db
				return _item_db_cache

	if ResourceLoader.exists(ITEM_DB_PATH):
		var script_res: Resource = load(ITEM_DB_PATH)
		if script_res is GDScript:
			var inst: Variant = (script_res as GDScript).new()
			if inst != null:
				if inst.has_method("ensure_loaded"):
					inst.call("ensure_loaded")
				_item_db_cache = inst
				_owns_item_db = inst is Node
				return _item_db_cache
	return null


func _lookup_food_def(item_id: String, explicit_db: Variant = null) -> Dictionary:
	var db: Variant = _resolve_item_db(explicit_db)
	if db == null or not db.has_method("get_item"):
		return {}
	if db.has_method("is_food") and not bool(db.call("is_food", item_id)):
		return {}
	var raw: Variant = db.call("get_item", item_id)
	if not (raw is Dictionary):
		return {}
	var def: Dictionary = raw as Dictionary
	if def.is_empty():
		return {}
	if str(def.get("category", "")).strip_edges().to_lower() != "food":
		return {}
	return def


func _build_entry(clean_id: String, def: Dictionary) -> Dictionary:
	var dur: float = _sanitize_positive(def.get("duration_s", 600.0), 600.0)
	return {
		"item_id": clean_id,
		"name": str(def.get("name", clean_id)),
		"food_kind": str(def.get("food_kind", "balanced")).strip_edges().to_lower(),
		"icon_color": str(def.get("icon_color", "#FFFFFF")),
		"hp_bonus": _sanitize_non_negative(def.get("hp_bonus", 0.0)),
		"stamina_bonus": _sanitize_non_negative(def.get("stamina_bonus", 0.0)),
		"regen_per_s": _sanitize_non_negative(def.get("regen_per_s", 0.0)),
		"duration_s": dur,
		"remaining_s": dur,
	}


func _sanitize_non_negative(raw: Variant) -> float:
	if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
		return 0.0
	var f: float = float(raw)
	if not is_finite(f) or f <= 0.0:
		return 0.0
	return f


func _sanitize_positive(raw: Variant, fallback: float) -> float:
	var f: float = _sanitize_non_negative(raw)
	return f if f > 0.0 else fallback


func _get_ratio(entry: Dictionary) -> float:
	var dur: float = maxf(0.001, _sanitize_positive(entry.get("duration_s", 1.0), 1.0))
	var rem: float = clampf(_sanitize_non_negative(entry.get("remaining_s", 0.0)), 0.0, dur)
	return rem / dur


func _get_fade_mult(entry: Dictionary) -> float:
	var ratio: float = _get_ratio(entry)
	if ratio >= FADE_START_RATIO:
		return 1.0
	if ratio <= 0.0:
		return 0.0
	return clampf(ratio / FADE_START_RATIO, 0.0, 1.0)


func _decorate_entry(entry: Dictionary) -> Dictionary:
	var out: Dictionary = entry.duplicate(true)
	var ratio: float = _get_ratio(entry)
	out["ratio"] = ratio
	out["fade_mult"] = _get_fade_mult(entry)
	out["flashing"] = ratio < FADE_START_RATIO
	return out


func _find_slot_by_id(clean_id: String) -> int:
	for i: int in range(_active_foods.size()):
		if str(_active_foods[i].get("item_id", "")) == clean_id:
			return i
	return -1


func _find_lowest_remaining_slot() -> int:
	if _active_foods.is_empty():
		return -1
	var best_idx: int = 0
	var best_rem: float = _sanitize_non_negative(_active_foods[0].get("remaining_s", 0.0))
	var best_ratio: float = _get_ratio(_active_foods[0])
	for i: int in range(1, _active_foods.size()):
		var rem: float = _sanitize_non_negative(_active_foods[i].get("remaining_s", 0.0))
		var ratio: float = _get_ratio(_active_foods[i])
		if rem < best_rem or (is_equal_approx(rem, best_rem) and ratio < best_ratio):
			best_rem = rem
			best_ratio = ratio
			best_idx = i
	return best_idx


## Attempts to eat a food item.
## Returns {"ok", "action" ("eaten"|"refreshed"|"replaced"|"rejected"), "reason", "slot",
##          "item_id", "replaced_item_id", "food"}.
func eat_food(item_id: String, item_db: Variant = null) -> Dictionary:
	var clean_id: String = item_id.strip_edges()
	if clean_id.is_empty():
		return {
			"ok": false,
			"action": "rejected",
			"reason": "empty_id",
			"slot": -1,
			"item_id": "",
			"replaced_item_id": "",
			"food": {},
		}

	var def: Dictionary = _lookup_food_def(clean_id, item_db)
	if def.is_empty():
		return {
			"ok": false,
			"action": "rejected",
			"reason": "not_food",
			"slot": -1,
			"item_id": clean_id,
			"replaced_item_id": "",
			"food": {},
		}

	var existing_idx: int = _find_slot_by_id(clean_id)
	if existing_idx >= 0:
		var existing_entry: Dictionary = _active_foods[existing_idx]
		var ratio: float = _get_ratio(existing_entry)
		if ratio >= REFRESH_THRESHOLD_RATIO:
			return {
				"ok": false,
				"action": "rejected",
				"reason": "already_active",
				"slot": existing_idx,
				"item_id": clean_id,
				"replaced_item_id": "",
				"food": _decorate_entry(existing_entry),
			}
		var refreshed: Dictionary = _build_entry(clean_id, def)
		_active_foods[existing_idx] = refreshed
		changed.emit()
		food_eaten.emit(clean_id, "refreshed")
		return {
			"ok": true,
			"action": "refreshed",
			"reason": "",
			"slot": existing_idx,
			"item_id": clean_id,
			"replaced_item_id": "",
			"food": _decorate_entry(refreshed),
		}

	var new_entry: Dictionary = _build_entry(clean_id, def)
	if _active_foods.size() < MAX_SLOTS:
		_active_foods.append(new_entry)
		var slot_idx: int = _active_foods.size() - 1
		changed.emit()
		food_eaten.emit(clean_id, "eaten")
		return {
			"ok": true,
			"action": "eaten",
			"reason": "",
			"slot": slot_idx,
			"item_id": clean_id,
			"replaced_item_id": "",
			"food": _decorate_entry(new_entry),
		}

	var replace_idx: int = _find_lowest_remaining_slot()
	var old_id: String = str(_active_foods[replace_idx].get("item_id", ""))
	_active_foods[replace_idx] = new_entry
	changed.emit()
	food_eaten.emit(clean_id, "replaced")
	return {
		"ok": true,
		"action": "replaced",
		"reason": "",
		"slot": replace_idx,
		"item_id": clean_id,
		"replaced_item_id": old_id,
		"food": _decorate_entry(new_entry),
	}


func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _active_foods.is_empty():
		return

	var expired_ids: Array[String] = []
	var keep: Array[Dictionary] = []
	for entry: Dictionary in _active_foods:
		var rem: float = _sanitize_non_negative(entry.get("remaining_s", 0.0)) - delta
		if rem <= 0.0:
			expired_ids.append(str(entry.get("item_id", "")))
		else:
			entry["remaining_s"] = rem
			keep.append(entry)

	_active_foods = keep
	if not expired_ids.is_empty():
		for exp_id: String in expired_ids:
			food_expired.emit(exp_id)
		changed.emit()


func get_bonus_hp() -> float:
	var total: float = 0.0
	for entry: Dictionary in _active_foods:
		total += _sanitize_non_negative(entry.get("hp_bonus", 0.0)) * _get_fade_mult(entry)
	return total


func get_bonus_stamina() -> float:
	var total: float = 0.0
	for entry: Dictionary in _active_foods:
		total += _sanitize_non_negative(entry.get("stamina_bonus", 0.0)) * _get_fade_mult(entry)
	return total


func get_max_hp() -> float:
	return BASE_HP + get_bonus_hp()


func get_max_stamina() -> float:
	return BASE_STAMINA + get_bonus_stamina()


func get_hp_regen_per_s() -> float:
	var total: float = 0.0
	for entry: Dictionary in _active_foods:
		total += _sanitize_non_negative(entry.get("regen_per_s", 0.0)) * _get_fade_mult(entry)
	return total


func get_active_foods() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _active_foods:
		out.append(_decorate_entry(entry))
	return out


func get_active_count() -> int:
	return _active_foods.size()


func has_food(item_id: String) -> bool:
	return _find_slot_by_id(item_id.strip_edges()) >= 0


func clear() -> void:
	if _active_foods.is_empty():
		return
	_active_foods.clear()
	changed.emit()


func to_dict() -> Dictionary:
	var arr: Array[Dictionary] = []
	for entry: Dictionary in _active_foods:
		arr.append({
			"item_id": str(entry.get("item_id", "")),
			"name": str(entry.get("name", "")),
			"food_kind": str(entry.get("food_kind", "balanced")),
			"icon_color": str(entry.get("icon_color", "#FFFFFF")),
			"hp_bonus": _sanitize_non_negative(entry.get("hp_bonus", 0.0)),
			"stamina_bonus": _sanitize_non_negative(entry.get("stamina_bonus", 0.0)),
			"regen_per_s": _sanitize_non_negative(entry.get("regen_per_s", 0.0)),
			"duration_s": _sanitize_positive(entry.get("duration_s", 600.0), 600.0),
			"remaining_s": _sanitize_non_negative(entry.get("remaining_s", 0.0)),
		})
	return {"active_foods": arr}


func from_dict(d: Dictionary) -> void:
	_active_foods.clear()
	var raw_arr: Variant = d.get("active_foods", d.get("foods", []))
	if raw_arr is Array:
		var seen: Dictionary = {}
		for raw_entry: Variant in (raw_arr as Array):
			if _active_foods.size() >= MAX_SLOTS:
				break
			if not (raw_entry is Dictionary):
				continue
			var ed: Dictionary = raw_entry as Dictionary
			var item_id: String = str(ed.get("item_id", "")).strip_edges()
			if item_id.is_empty() or seen.has(item_id):
				continue
			var dur: float = _sanitize_positive(ed.get("duration_s", 600.0), 600.0)
			var rem: float = clampf(_sanitize_non_negative(ed.get("remaining_s", 0.0)), 0.0, dur)
			if rem <= 0.0:
				continue
			seen[item_id] = true
			_active_foods.append({
				"item_id": item_id,
				"name": str(ed.get("name", item_id)),
				"food_kind": str(ed.get("food_kind", "balanced")).strip_edges().to_lower(),
				"icon_color": str(ed.get("icon_color", "#FFFFFF")),
				"hp_bonus": _sanitize_non_negative(ed.get("hp_bonus", 0.0)),
				"stamina_bonus": _sanitize_non_negative(ed.get("stamina_bonus", 0.0)),
				"regen_per_s": _sanitize_non_negative(ed.get("regen_per_s", 0.0)),
				"duration_s": dur,
				"remaining_s": rem,
			})
	changed.emit()
