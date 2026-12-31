class_name ItemDB
extends Node
## Self-contained catalog loader and typed query interface for Abyssal Vale items.
## Safe as an Autoload node or standalone instance (lazy-loads via ensure_loaded()).

const ITEMS_PATH: String = "res://data/items.json"

var _loaded: bool = false
var _items_by_id: Dictionary = {}
var _ids_ordered: Array[String] = []
var _by_category: Dictionary = {}


func _ready() -> void:
	ensure_loaded()


func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_items_by_id.clear()
	_ids_ordered.clear()
	_by_category.clear()

	if not FileAccess.file_exists(ITEMS_PATH):
		push_error("ItemDB: Missing catalog file at %s" % ITEMS_PATH)
		return

	var file: FileAccess = FileAccess.open(ITEMS_PATH, FileAccess.READ)
	if file == null:
		push_error("ItemDB: Failed to open %s (err=%d)" % [ITEMS_PATH, FileAccess.get_open_error()])
		return

	var raw_text: String = file.get_as_text()
	file.close()

	var parser: JSON = JSON.new()
	var err: Error = parser.parse(raw_text)
	if err != OK:
		push_error("ItemDB: JSON parse error in %s at line %d: %s" % [ITEMS_PATH, parser.get_error_line(), parser.get_error_message()])
		return

	var parsed: Variant = parser.data
	var entries: Array = []
	if parsed is Dictionary:
		var dict_data: Dictionary = parsed
		var items_node: Variant = dict_data.get("items", [])
		if items_node is Array:
			entries = items_node
		elif items_node is Dictionary:
			entries = (items_node as Dictionary).values()
	elif parsed is Array:
		entries = parsed

	for entry: Variant in entries:
		if not (entry is Dictionary):
			continue
		var item: Dictionary = entry
		var item_id: String = str(item.get("id", "")).strip_edges()
		if item_id.is_empty():
			continue
		if _items_by_id.has(item_id):
			push_warning("ItemDB: Duplicate item id '%s' ignored" % item_id)
			continue
		var cat: String = str(item.get("category", "")).to_lower()
		item["category"] = cat
		_items_by_id[item_id] = item
		_ids_ordered.append(item_id)
		if not _by_category.has(cat):
			var bucket: Array[String] = []
			_by_category[cat] = bucket
		(_by_category[cat] as Array[String]).append(item_id)


func reload() -> void:
	_loaded = false
	ensure_loaded()


func get_count() -> int:
	ensure_loaded()
	return _ids_ordered.size()


func has_item(id: String) -> bool:
	ensure_loaded()
	return _items_by_id.has(id)


func get_item(id: String) -> Dictionary:
	ensure_loaded()
	if not _items_by_id.has(id):
		return {}
	return (_items_by_id[id] as Dictionary).duplicate(true)


func get_all_ids() -> Array[String]:
	ensure_loaded()
	var out: Array[String] = []
	out.assign(_ids_ordered)
	return out


func get_all_items() -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	for item_id: String in _ids_ordered:
		out.append((_items_by_id[item_id] as Dictionary).duplicate(true))
	return out


func get_by_category(cat: String) -> Array[Dictionary]:
	ensure_loaded()
	var key: String = cat.strip_edges().to_lower()
	if not _by_category.has(key):
		return []
	var out: Array[Dictionary] = []
	var ids: Array[String] = _by_category[key]
	for item_id: String in ids:
		out.append((_items_by_id[item_id] as Dictionary).duplicate(true))
	return out


func is_food(id: String) -> bool:
	ensure_loaded()
	if not _items_by_id.has(id):
		return false
	return str((_items_by_id[id] as Dictionary).get("category", "")) == "food"


func is_equippable(id: String) -> bool:
	ensure_loaded()
	if not _items_by_id.has(id):
		return false
	var item: Dictionary = _items_by_id[id]
	return bool(item.get("equippable", false))


func get_tool_tier(id: String) -> int:
	ensure_loaded()
	if not _items_by_id.has(id):
		return 0
	var item: Dictionary = _items_by_id[id]
	return int(item.get("tool_tier", 0))


func get_icon_color(id: String) -> Color:
	ensure_loaded()
	if not _items_by_id.has(id):
		return Color.WHITE
	var hex: String = str((_items_by_id[id] as Dictionary).get("icon_color", "#FFFFFF"))
	return Color.from_string(hex, Color.WHITE)


func get_item_stats(id: String, quality: int = 1) -> Dictionary:
	ensure_loaded()
	if not _items_by_id.has(id):
		return {}
	var base: Dictionary = (_items_by_id[id] as Dictionary).duplicate(true)
	var max_q: int = maxi(1, int(base.get("max_quality", 1)))
	var clamped_q: int = clampi(quality, 1, max_q)
	var level_delta: int = clamped_q - 1
	base["quality"] = clamped_q

	if level_delta > 0 and base.has("upgrade_per_level") and base["upgrade_per_level"] is Dictionary:
		var upg: Dictionary = base["upgrade_per_level"]
		for stat_key: Variant in upg.keys():
			var key_str: String = str(stat_key)
			var delta_val: Variant = upg[stat_key]
			if not (delta_val is int or delta_val is float):
				continue
			var cur_val: float = float(base.get(key_str, 0.0))
			var next_val: float = cur_val + float(delta_val) * float(level_delta)
			if key_str == "sink_rate":
				next_val = maxf(0.35, next_val)
			elif key_str == "stamina_cost" or key_str == "max_durability":
				next_val = maxf(1.0, next_val)
			elif key_str.ends_with("_resist"):
				next_val = clampf(next_val, 0.0, 0.95)
			if base.get(key_str) is int and delta_val is int:
				base[key_str] = int(roundf(next_val))
			else:
				base[key_str] = next_val

	return base
