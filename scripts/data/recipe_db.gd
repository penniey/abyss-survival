class_name RecipeDB
extends Node
## Self-contained recipe catalog loader and crafting-gate validator for Abyssal Vale.
## Safe as an Autoload node or standalone instance (lazy-loads via ensure_loaded()).

const RECIPES_PATH: String = "res://data/recipes.json"

var _loaded: bool = false
var _recipes_by_id: Dictionary = {}
var _recipes_ordered: Array[Dictionary] = []
var _by_station: Dictionary = {}
var _build_recipes: Array[Dictionary] = []
var _by_piece_id: Dictionary = {}
var _by_ingredient: Dictionary = {}
var _by_output: Dictionary = {}


func _ready() -> void:
	ensure_loaded()


func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_recipes_by_id.clear()
	_recipes_ordered.clear()
	_by_station.clear()
	_build_recipes.clear()
	_by_piece_id.clear()
	_by_ingredient.clear()
	_by_output.clear()

	if not FileAccess.file_exists(RECIPES_PATH):
		push_error("RecipeDB: Missing catalog file at %s" % RECIPES_PATH)
		return

	var file: FileAccess = FileAccess.open(RECIPES_PATH, FileAccess.READ)
	if file == null:
		push_error("RecipeDB: Failed to open %s (err=%d)" % [RECIPES_PATH, FileAccess.get_open_error()])
		return

	var raw_text: String = file.get_as_text()
	file.close()

	var parser: JSON = JSON.new()
	var err: Error = parser.parse(raw_text)
	if err != OK:
		push_error("RecipeDB: JSON parse error in %s at line %d: %s" % [RECIPES_PATH, parser.get_error_line(), parser.get_error_message()])
		return

	var parsed: Variant = parser.data
	var entries: Array = []
	if parsed is Dictionary:
		var dict_data: Dictionary = parsed
		var recipes_node: Variant = dict_data.get("recipes", [])
		if recipes_node is Array:
			entries = recipes_node
		elif recipes_node is Dictionary:
			entries = (recipes_node as Dictionary).values()
	elif parsed is Array:
		entries = parsed

	for entry: Variant in entries:
		if not (entry is Dictionary):
			continue
		var rec: Dictionary = entry
		var rec_id: String = str(rec.get("id", "")).strip_edges()
		if rec_id.is_empty():
			continue
		if _recipes_by_id.has(rec_id):
			push_warning("RecipeDB: Duplicate recipe id '%s' ignored" % rec_id)
			continue

		var station: String = str(rec.get("station", "hand")).strip_edges().to_lower()
		var cat: String = str(rec.get("category", "")).strip_edges().to_lower()
		rec["station"] = station
		rec["category"] = cat
		_recipes_by_id[rec_id] = rec
		_recipes_ordered.append(rec)

		if not _by_station.has(station):
			var st_bucket: Array[String] = []
			_by_station[station] = st_bucket
		(_by_station[station] as Array[String]).append(rec_id)

		if cat == "build":
			_build_recipes.append(rec)
			var piece_id: String = str(rec.get("piece_id", "")).strip_edges()
			if not piece_id.is_empty():
				_by_piece_id[piece_id] = rec_id

		var output_id: String = str(rec.get("output", "")).strip_edges()
		if not output_id.is_empty():
			if not _by_output.has(output_id):
				var out_bucket: Array[String] = []
				_by_output[output_id] = out_bucket
			(_by_output[output_id] as Array[String]).append(rec_id)

		var ingredients: Variant = rec.get("ingredients", [])
		if ingredients is Array:
			var seen_ing: Dictionary = {}
			for ing_entry: Variant in (ingredients as Array):
				if not (ing_entry is Dictionary):
					continue
				var ing_id: String = str((ing_entry as Dictionary).get("id", "")).strip_edges()
				if ing_id.is_empty() or seen_ing.has(ing_id):
					continue
				seen_ing[ing_id] = true
				if not _by_ingredient.has(ing_id):
					var ing_bucket: Array[String] = []
					_by_ingredient[ing_id] = ing_bucket
				(_by_ingredient[ing_id] as Array[String]).append(rec_id)


func reload() -> void:
	_loaded = false
	ensure_loaded()


func get_count() -> int:
	ensure_loaded()
	return _recipes_ordered.size()


func has_recipe(id: String) -> bool:
	ensure_loaded()
	return _recipes_by_id.has(id)


func get_recipe(id: String) -> Dictionary:
	ensure_loaded()
	if not _recipes_by_id.has(id):
		return {}
	return (_recipes_by_id[id] as Dictionary).duplicate(true)


func get_all_recipes() -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	for rec: Dictionary in _recipes_ordered:
		out.append(rec.duplicate(true))
	return out


func get_by_station(station: String, station_level: int = 99) -> Array[Dictionary]:
	ensure_loaded()
	var key: String = station.strip_edges().to_lower()
	if not _by_station.has(key):
		return []
	var out: Array[Dictionary] = []
	var ids: Array[String] = _by_station[key]
	for rec_id: String in ids:
		var rec: Dictionary = _recipes_by_id[rec_id]
		if int(rec.get("station_level", 0)) <= station_level:
			out.append(rec.duplicate(true))
	return out


func get_build_recipes() -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	for rec: Dictionary in _build_recipes:
		out.append(rec.duplicate(true))
	return out


func get_recipe_by_piece_id(piece_id: String) -> Dictionary:
	ensure_loaded()
	if not _by_piece_id.has(piece_id):
		return {}
	var rec_id: String = str(_by_piece_id[piece_id])
	return (_recipes_by_id[rec_id] as Dictionary).duplicate(true)


func get_recipes_for_output(item_id: String) -> Array[Dictionary]:
	ensure_loaded()
	if not _by_output.has(item_id):
		return []
	var out: Array[Dictionary] = []
	var ids: Array[String] = _by_output[item_id]
	for rec_id: String in ids:
		out.append((_recipes_by_id[rec_id] as Dictionary).duplicate(true))
	return out


func get_unlocked_by_material(item_id: String) -> Array[Dictionary]:
	ensure_loaded()
	if not _by_ingredient.has(item_id):
		return []
	var out: Array[Dictionary] = []
	var ids: Array[String] = _by_ingredient[item_id]
	for rec_id: String in ids:
		out.append((_recipes_by_id[rec_id] as Dictionary).duplicate(true))
	return out


func get_ingredients_map(recipe_id: String) -> Dictionary:
	ensure_loaded()
	var out: Dictionary = {}
	if not _recipes_by_id.has(recipe_id):
		return out
	var rec: Dictionary = _recipes_by_id[recipe_id]
	var ingredients: Variant = rec.get("ingredients", [])
	if ingredients is Array:
		for ing_entry: Variant in (ingredients as Array):
			if not (ing_entry is Dictionary):
				continue
			var d: Dictionary = ing_entry
			var ing_id: String = str(d.get("id", ""))
			if not ing_id.is_empty():
				out[ing_id] = int(out.get(ing_id, 0)) + int(d.get("count", 0))
	return out


func get_upgrade_cost(item_id: String, current_quality: int) -> Array[Dictionary]:
	ensure_loaded()
	if current_quality < 1 or not _by_output.has(item_id):
		return []
	var ids: Array[String] = _by_output[item_id]
	for rec_id: String in ids:
		var rec: Dictionary = _recipes_by_id[rec_id]
		var max_q: int = int(rec.get("max_quality", 1))
		if current_quality >= max_q:
			continue
		var upg: Variant = rec.get("upgrade_ingredients", [])
		if not (upg is Array) or (upg as Array).is_empty():
			continue
		var cost: Array[Dictionary] = []
		for ing_entry: Variant in (upg as Array):
			if not (ing_entry is Dictionary):
				continue
			var d: Dictionary = ing_entry
			cost.append({
				"id": str(d.get("id", "")),
				"count": int(d.get("count", 0)) * current_quality,
			})
		return cost
	return []


func can_craft(
	recipe_id: String,
	inventory_counts: Dictionary,
	station: String,
	station_level: int,
	defeated_boss_keys: Array
) -> bool:
	return get_locked_reason(recipe_id, inventory_counts, station, station_level, defeated_boss_keys).is_empty()


func can_upgrade(
	item_id: String,
	current_quality: int,
	inventory_counts: Dictionary,
	station: String,
	station_level: int,
	defeated_boss_keys: Array
) -> bool:
	ensure_loaded()
	if current_quality < 1 or not _by_output.has(item_id):
		return false
	var ids: Array[String] = _by_output[item_id]
	for rec_id: String in ids:
		var rec: Dictionary = _recipes_by_id[rec_id]
		var max_q: int = int(rec.get("max_quality", 1))
		if current_quality >= max_q:
			continue
		var cost: Array[Dictionary] = get_upgrade_cost(item_id, current_quality)
		if cost.is_empty():
			continue
		var req_station: String = str(rec.get("station", "hand"))
		var req_level: int = 0
		if req_station != "hand":
			req_level = maxi(int(rec.get("station_level", 0)), mini(current_quality, 3))
			if station.strip_edges().to_lower() != req_station or station_level < req_level:
				continue
		var keys_ok: bool = true
		for bk: Variant in (rec.get("boss_keys_required", []) as Array):
			if not defeated_boss_keys.has(str(bk)):
				keys_ok = false
				break
		if not keys_ok:
			continue
		var ings_ok: bool = true
		for ing_entry: Dictionary in cost:
			var ing_id: String = str(ing_entry.get("id", ""))
			var need: int = int(ing_entry.get("count", 0))
			if int(inventory_counts.get(ing_id, 0)) < need:
				ings_ok = false
				break
		if ings_ok:
			return true
	return false


func get_locked_reason(
	recipe_id: String,
	inventory_counts: Dictionary,
	station: String,
	station_level: int,
	defeated_boss_keys: Array
) -> String:
	ensure_loaded()
	if not _recipes_by_id.has(recipe_id):
		return "missing_recipe"
	var rec: Dictionary = _recipes_by_id[recipe_id]

	var req_station: String = str(rec.get("station", "hand"))
	var req_level: int = int(rec.get("station_level", 0))
	if req_station != "hand":
		if station.strip_edges().to_lower() != req_station:
			return "station:%s" % req_station
		if station_level < req_level:
			return "station_level:%s:%d" % [req_station, req_level]

	var req_keys: Variant = rec.get("boss_keys_required", [])
	if req_keys is Array:
		for bk: Variant in (req_keys as Array):
			var key_id: String = str(bk)
			if not defeated_boss_keys.has(key_id):
				return "boss_key:%s" % key_id

	var ingredients: Variant = rec.get("ingredients", [])
	if ingredients is Array:
		for ing_entry: Variant in (ingredients as Array):
			if not (ing_entry is Dictionary):
				continue
			var d: Dictionary = ing_entry
			var ing_id: String = str(d.get("id", ""))
			var need: int = int(d.get("count", 0))
			var have: int = int(inventory_counts.get(ing_id, 0))
			if have < need:
				return "ingredient:%s:%d/%d" % [ing_id, have, need]

	return ""
