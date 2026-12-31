class_name WorldState
extends RefCounted

## Host-authoritative persistent world state for Abyssal Vale.
## Serializes cleanly to JSON with schema migration, finite-float clamping,
## and defensive type sanitization so partial or corrupt data never crashes.

const SCHEMA_VERSION: int = 1
const MAX_COORD_ABS: float = 100000.0
const MAX_STABILITY: float = 10000.0
const MAX_WORLD_TIME_S: float = 1.0e10
const MAX_SANITIZE_DEPTH: int = 24

var schema_version: int = SCHEMA_VERSION
var world_name: String = "Abyssal World"
var world_seed: int = 0
var world_time_s: float = 0.0
var day_count: int = 1

## node_id (String) -> true
var harvested_nodes: Dictionary = {}
## piece_uid (String) -> sanitized BuildPieceData Dictionary
var build_pieces: Dictionary = {}
## chest_uid (String) -> Array of ItemStack Dictionaries
var chests: Dictionary = {}
## portal_uid (String) -> {"tag": String, "pos": [x, y, z], "yaw": float}
var portals: Dictionary = {}
## Boss key strings (e.g. "colossus_heartstone")
var defeated_bosses: Array[String] = []
## Trophy IDs mounted at spawn stones / altars
var placed_trophies: Array[String] = []
## poi_id (String) -> true or metadata Dictionary
var discovered_pois: Dictionary = {}
## Array of map pin Dictionaries
var map_pins: Array[Dictionary] = []
## gravestone_uid (String) -> gravestone Dictionary
var gravestones: Dictionary = {}


func mark_harvested(node_id: String) -> void:
	var key: String = node_id.strip_edges()
	if key.is_empty():
		return
	harvested_nodes[key] = true


func is_harvested(node_id: String) -> bool:
	var key: String = node_id.strip_edges()
	if key.is_empty():
		return false
	return bool(harvested_nodes.get(key, false))


func add_build_piece(uid: String, data: Dictionary) -> void:
	var key: String = uid.strip_edges()
	if key.is_empty():
		return
	build_pieces[key] = _sanitize_build_piece(data)


func remove_build_piece(uid: String) -> bool:
	var key: String = uid.strip_edges()
	if key.is_empty():
		return false
	return build_pieces.erase(key)


func mark_boss_defeated(key: String) -> void:
	var clean_key: String = key.strip_edges()
	if clean_key.is_empty():
		return
	if not defeated_bosses.has(clean_key):
		defeated_bosses.append(clean_key)


func has_boss_key(key: String) -> bool:
	var clean_key: String = key.strip_edges()
	if clean_key.is_empty():
		return false
	return defeated_bosses.has(clean_key)


func get_portal_pair(tag: String, exclude_uid: String = "") -> Dictionary:
	var target_tag: String = tag.strip_edges()
	if target_tag.is_empty():
		return {}
	var excl: String = exclude_uid.strip_edges()
	for raw_uid: Variant in portals.keys():
		var uid: String = str(raw_uid)
		if uid == excl:
			continue
		var entry_var: Variant = portals[raw_uid]
		if typeof(entry_var) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_var
		if str(entry.get("tag", "")).strip_edges() == target_tag:
			return {
				"uid": uid,
				"tag": target_tag,
				"pos": _sanitize_vec3_array(entry.get("pos", [0.0, 0.0, 0.0])),
				"yaw": sanitize_finite_float(entry.get("yaw", 0.0), 0.0, -36000.0, 36000.0),
			}
	return {}


func to_dict() -> Dictionary:
	var clean_harvested: Dictionary = {}
	for raw_id: Variant in harvested_nodes.keys():
		var id_str: String = str(raw_id).strip_edges()
		if not id_str.is_empty() and bool(harvested_nodes[raw_id]):
			clean_harvested[id_str] = true

	var clean_builds: Dictionary = {}
	for raw_uid: Variant in build_pieces.keys():
		var uid_str: String = str(raw_uid).strip_edges()
		var piece_var: Variant = build_pieces[raw_uid]
		if not uid_str.is_empty() and typeof(piece_var) == TYPE_DICTIONARY:
			clean_builds[uid_str] = _sanitize_build_piece(piece_var)

	var clean_chests: Dictionary = {}
	for raw_uid: Variant in chests.keys():
		var uid_str: String = str(raw_uid).strip_edges()
		if uid_str.is_empty():
			continue
		clean_chests[uid_str] = _sanitize_item_array(chests[raw_uid])

	var clean_portals: Dictionary = {}
	for raw_uid: Variant in portals.keys():
		var uid_str: String = str(raw_uid).strip_edges()
		var p_var: Variant = portals[raw_uid]
		if not uid_str.is_empty() and typeof(p_var) == TYPE_DICTIONARY:
			clean_portals[uid_str] = _sanitize_portal(p_var)

	var clean_bosses: Array = []
	for b: String in defeated_bosses:
		var clean_b: String = b.strip_edges()
		if not clean_b.is_empty() and not clean_bosses.has(clean_b):
			clean_bosses.append(clean_b)

	var clean_trophies: Array = []
	for t: String in placed_trophies:
		var clean_t: String = t.strip_edges()
		if not clean_t.is_empty() and not clean_trophies.has(clean_t):
			clean_trophies.append(clean_t)

	var clean_pois: Dictionary = _sanitize_dict(discovered_pois, 0)

	var clean_pins: Array = []
	for pin: Dictionary in map_pins:
		clean_pins.append(_sanitize_dict(pin, 0))

	var clean_graves: Dictionary = _sanitize_dict(gravestones, 0)

	return {
		"schema_version": SCHEMA_VERSION,
		"world_name": _sanitize_world_name(world_name),
		"world_seed": world_seed,
		"world_time_s": sanitize_finite_float(world_time_s, 0.0, 0.0, MAX_WORLD_TIME_S),
		"day_count": maxi(1, day_count),
		"harvested_nodes": clean_harvested,
		"build_pieces": clean_builds,
		"chests": clean_chests,
		"portals": clean_portals,
		"defeated_bosses": clean_bosses,
		"placed_trophies": clean_trophies,
		"discovered_pois": clean_pois,
		"map_pins": clean_pins,
		"gravestones": clean_graves,
	}


static func from_dict(d: Dictionary) -> WorldState:
	var ws := WorldState.new()
	if d.is_empty():
		return ws

	var migrated: Dictionary = _migrate_dict(d)
	ws.schema_version = SCHEMA_VERSION
	ws.world_name = _sanitize_world_name(migrated.get("world_name", "Abyssal World"))
	ws.world_seed = sanitize_int(migrated.get("world_seed", 0), 0)
	ws.world_time_s = sanitize_finite_float(
		migrated.get("world_time_s", 0.0), 0.0, 0.0, MAX_WORLD_TIME_S
	)
	ws.day_count = maxi(1, sanitize_int(migrated.get("day_count", 1), 1))

	# harvested_nodes: Dictionary (also migrates legacy Array of node IDs)
	var raw_harvested: Variant = migrated.get("harvested_nodes", {})
	if typeof(raw_harvested) == TYPE_DICTIONARY:
		for raw_k: Variant in (raw_harvested as Dictionary).keys():
			var k: String = str(raw_k).strip_edges()
			if not k.is_empty() and bool((raw_harvested as Dictionary)[raw_k]):
				ws.harvested_nodes[k] = true
	elif typeof(raw_harvested) == TYPE_ARRAY:
		for raw_item: Variant in (raw_harvested as Array):
			var k: String = str(raw_item).strip_edges()
			if not k.is_empty():
				ws.harvested_nodes[k] = true

	# build_pieces
	var raw_builds: Variant = migrated.get("build_pieces", {})
	if typeof(raw_builds) == TYPE_DICTIONARY:
		for raw_uid: Variant in (raw_builds as Dictionary).keys():
			var uid: String = str(raw_uid).strip_edges()
			var p_var: Variant = (raw_builds as Dictionary)[raw_uid]
			if not uid.is_empty() and typeof(p_var) == TYPE_DICTIONARY:
				ws.build_pieces[uid] = _sanitize_build_piece(p_var)

	# chests
	var raw_chests: Variant = migrated.get("chests", {})
	if typeof(raw_chests) == TYPE_DICTIONARY:
		for raw_uid: Variant in (raw_chests as Dictionary).keys():
			var uid: String = str(raw_uid).strip_edges()
			if uid.is_empty():
				continue
			ws.chests[uid] = _sanitize_item_array((raw_chests as Dictionary)[raw_uid])

	# portals
	var raw_portals: Variant = migrated.get("portals", {})
	if typeof(raw_portals) == TYPE_DICTIONARY:
		for raw_uid: Variant in (raw_portals as Dictionary).keys():
			var uid: String = str(raw_uid).strip_edges()
			var p_var: Variant = (raw_portals as Dictionary)[raw_uid]
			if not uid.is_empty() and typeof(p_var) == TYPE_DICTIONARY:
				ws.portals[uid] = _sanitize_portal(p_var)

	# defeated_bosses (supports legacy Dictionary of boss_key -> true)
	ws.defeated_bosses = _sanitize_string_list(migrated.get("defeated_bosses", []))

	# placed_trophies (supports legacy Dictionary of trophy_id -> true)
	ws.placed_trophies = _sanitize_string_list(migrated.get("placed_trophies", []))

	# discovered_pois
	var raw_pois: Variant = migrated.get("discovered_pois", {})
	if typeof(raw_pois) == TYPE_DICTIONARY:
		ws.discovered_pois = _sanitize_dict(raw_pois, 0)
	elif typeof(raw_pois) == TYPE_ARRAY:
		for raw_poi: Variant in (raw_pois as Array):
			var poi_id: String = str(raw_poi).strip_edges()
			if not poi_id.is_empty():
				ws.discovered_pois[poi_id] = true

	# map_pins
	var raw_pins: Variant = migrated.get("map_pins", [])
	if typeof(raw_pins) == TYPE_ARRAY:
		for pin_var: Variant in (raw_pins as Array):
			if typeof(pin_var) == TYPE_DICTIONARY:
				ws.map_pins.append(_sanitize_dict(pin_var, 0))

	# gravestones
	var raw_graves: Variant = migrated.get("gravestones", {})
	if typeof(raw_graves) == TYPE_DICTIONARY:
		ws.gravestones = _sanitize_dict(raw_graves, 0)

	return ws


static func sanitize_finite_float(
	val: Variant,
	fallback: float = 0.0,
	min_val: float = -MAX_COORD_ABS,
	max_val: float = MAX_COORD_ABS
) -> float:
	var t: int = typeof(val)
	if t != TYPE_FLOAT and t != TYPE_INT:
		return fallback
	var f: float = float(val)
	if not is_finite(f):
		return fallback
	return clampf(f, min_val, max_val)


static func sanitize_int(val: Variant, fallback: int = 0) -> int:
	var t: int = typeof(val)
	if t == TYPE_INT:
		return int(val)
	if t == TYPE_FLOAT:
		var f: float = float(val)
		if not is_finite(f):
			return fallback
		# Guard against float->int overflow beyond 64-bit safe range.
		if f > 9.0e15 or f < -9.0e15:
			return fallback
		return int(round(f))
	if t == TYPE_STRING:
		var s: String = String(val).strip_edges()
		if s.is_valid_int():
			return s.to_int()
	return fallback


static func sanitize_json_value(val: Variant, depth: int = 0) -> Variant:
	if depth >= MAX_SANITIZE_DEPTH:
		return null
	var t: int = typeof(val)
	match t:
		TYPE_NIL, TYPE_BOOL, TYPE_INT:
			return val
		TYPE_FLOAT:
			var f: float = float(val)
			return f if is_finite(f) else 0.0
		TYPE_STRING, TYPE_STRING_NAME:
			return String(val)
		TYPE_VECTOR2:
			var v2: Vector2 = val
			return [
				sanitize_finite_float(v2.x),
				sanitize_finite_float(v2.y),
			]
		TYPE_VECTOR3:
			var v3: Vector3 = val
			return [
				sanitize_finite_float(v3.x),
				sanitize_finite_float(v3.y),
				sanitize_finite_float(v3.z),
			]
		TYPE_VECTOR4:
			var v4: Vector4 = val
			return [
				sanitize_finite_float(v4.x),
				sanitize_finite_float(v4.y),
				sanitize_finite_float(v4.z),
				sanitize_finite_float(v4.w),
			]
		TYPE_COLOR:
			var c: Color = val
			return [
				sanitize_finite_float(c.r, 0.0, 0.0, 10.0),
				sanitize_finite_float(c.g, 0.0, 0.0, 10.0),
				sanitize_finite_float(c.b, 0.0, 0.0, 10.0),
				sanitize_finite_float(c.a, 1.0, 0.0, 1.0),
			]
		TYPE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, \
		TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY:
			var out_arr: Array = []
			for elem: Variant in val:
				out_arr.append(sanitize_json_value(elem, depth + 1))
			return out_arr
		TYPE_DICTIONARY:
			return _sanitize_dict(val, depth + 1)
		_:
			return null


static func _migrate_dict(raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(false)
	var ver: int = sanitize_int(out.get("schema_version", 0), 0)
	if ver < 1:
		# Schema v0 -> v1 migration defaults.
		if not out.has("world_name") and out.has("name"):
			out["world_name"] = out["name"]
		if not out.has("world_seed") and out.has("seed"):
			out["world_seed"] = out["seed"]
		if not out.has("world_time_s") and out.has("time_s"):
			out["world_time_s"] = out["time_s"]
		out["schema_version"] = SCHEMA_VERSION
	elif ver > SCHEMA_VERSION:
		# Clamp unrecognized future version while preserving compatible fields.
		out["schema_version"] = SCHEMA_VERSION
	return out


static func _sanitize_world_name(raw: Variant) -> String:
	if typeof(raw) != TYPE_STRING and typeof(raw) != TYPE_STRING_NAME:
		return "Abyssal World"
	var cleaned: String = String(raw).strip_edges()
	if cleaned.is_empty():
		return "Abyssal World"
	if cleaned.length() > 80:
		cleaned = cleaned.substr(0, 80).strip_edges()
	return cleaned if not cleaned.is_empty() else "Abyssal World"


static func _sanitize_vec3_array(raw: Variant) -> Array:
	var t: int = typeof(raw)
	if t == TYPE_VECTOR3:
		var v: Vector3 = raw
		return [
			sanitize_finite_float(v.x),
			sanitize_finite_float(v.y),
			sanitize_finite_float(v.z),
		]
	if t == TYPE_ARRAY:
		var arr: Array = raw
		if arr.size() >= 3:
			return [
				sanitize_finite_float(arr[0]),
				sanitize_finite_float(arr[1]),
				sanitize_finite_float(arr[2]),
			]
	if t == TYPE_DICTIONARY:
		var dd: Dictionary = raw
		return [
			sanitize_finite_float(dd.get("x", 0.0)),
			sanitize_finite_float(dd.get("y", 0.0)),
			sanitize_finite_float(dd.get("z", 0.0)),
		]
	return [0.0, 0.0, 0.0]


static func _sanitize_build_piece(raw: Dictionary) -> Dictionary:
	var piece: Dictionary = {
		"piece_id": str(raw.get("piece_id", "")),
		"pos": _sanitize_vec3_array(raw.get("pos", [0.0, 0.0, 0.0])),
		"yaw_deg": sanitize_finite_float(raw.get("yaw_deg", 0.0), 0.0, -36000.0, 36000.0),
		"stability": sanitize_finite_float(raw.get("stability", 1.0), 1.0, 0.0, MAX_STABILITY),
		"owner_id": sanitize_int(raw.get("owner_id", 0), 0),
	}
	if raw.has("extra") and typeof(raw["extra"]) == TYPE_DICTIONARY:
		piece["extra"] = _sanitize_dict(raw["extra"], 0)
	return piece


static func _sanitize_portal(raw: Dictionary) -> Dictionary:
	return {
		"tag": str(raw.get("tag", "")).strip_edges(),
		"pos": _sanitize_vec3_array(raw.get("pos", [0.0, 0.0, 0.0])),
		"yaw": sanitize_finite_float(raw.get("yaw", 0.0), 0.0, -36000.0, 36000.0),
	}


static func _sanitize_item_array(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry: Variant in (raw as Array):
		if entry == null:
			out.append(null)
			continue
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = entry
		var item_id: String = str(d.get("item_id", "")).strip_edges()
		if item_id.is_empty():
			out.append(null)
			continue
		var count: int = maxi(0, sanitize_int(d.get("count", 0), 0))
		if count <= 0:
			out.append(null)
			continue
		out.append({
			"item_id": item_id,
			"count": count,
			"quality": maxi(1, sanitize_int(d.get("quality", 1), 1)),
			"durability": sanitize_finite_float(d.get("durability", 100.0), 100.0, 0.0, 100000.0),
		})
	return out


static func _sanitize_string_list(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(raw) == TYPE_ARRAY:
		for item: Variant in (raw as Array):
			var s: String = str(item).strip_edges()
			if not s.is_empty() and not out.has(s):
				out.append(s)
	elif typeof(raw) == TYPE_DICTIONARY:
		var dd: Dictionary = raw
		for k_var: Variant in dd.keys():
			if bool(dd[k_var]):
				var s: String = str(k_var).strip_edges()
				if not s.is_empty() and not out.has(s):
					out.append(s)
	return out


static func _sanitize_dict(raw: Dictionary, depth: int) -> Dictionary:
	var out: Dictionary = {}
	if depth >= MAX_SANITIZE_DEPTH:
		return out
	for k: Variant in raw.keys():
		var ks: String = str(k)
		out[ks] = sanitize_json_value(raw[k], depth + 1)
	return out
