class_name SaveManager
extends Node

## Valheim-style split persistence manager for Abyssal Vale.
## Saves worlds and portable characters separately under <base_dir>/worlds/
## and <base_dir>/characters/ using atomic .tmp -> rename writes plus .bak backups.
## Autoload-safe and testable in isolation by overriding base_dir.

signal world_saved(world_name: String, path: String)
signal world_loaded(world_name: String, from_backup: bool)
signal character_saved(char_name: String, path: String)
signal character_loaded(char_name: String, from_backup: bool)
signal save_failed(kind: String, target_name: String, err: int)
signal autosave_triggered(world_name: String, char_name: String)

const CHAR_SCHEMA_VERSION: int = 1
const MAX_NAME_LEN: int = 64
const WORLDS_SUBDIR: String = "worlds"
const CHARACTERS_SUBDIR: String = "characters"
const RESERVED_NAMES: Array[String] = [
	"CON", "PRN", "AUX", "NUL",
	"COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
	"LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
]

var base_dir: String = "user://"
var autosave_interval_s: float = 180.0
var _autosave_accum_s: float = 0.0


static func sanitize_name(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s.is_empty():
		return "unnamed"

	# Neutralize null bytes, control chars, traversal tokens, slashes, and illegal filename chars.
	var out: String = ""
	var prev_underscore: bool = false
	for i: int in range(s.length()):
		var code: int = s.unicode_at(i)
		var is_ascii_alnum: bool = (
			(code >= 48 and code <= 57)
			or (code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
		)
		if is_ascii_alnum or code == 45: # '-'
			out += s[i]
			prev_underscore = false
		elif code == 95 or code == 32 or code == 46 or code == 47 or code == 92 \
				or code < 32 or code == 127 \
				or s[i] in [":", "*", "?", "\"", "<", ">", "|"]:
			if not prev_underscore and not out.is_empty():
				out += "_"
				prev_underscore = true
		else:
			if not prev_underscore and not out.is_empty():
				out += "_"
				prev_underscore = true

	while out.ends_with("_") or out.ends_with("-"):
		out = out.left(out.length() - 1)
	while out.begins_with("_") or out.begins_with("-"):
		out = out.substr(1)

	if out.length() > MAX_NAME_LEN:
		out = out.substr(0, MAX_NAME_LEN)
		while out.ends_with("_") or out.ends_with("-"):
			out = out.left(out.length() - 1)

	if out.is_empty():
		return "unnamed"

	if RESERVED_NAMES.has(out.to_upper()):
		out = "save_" + out

	return out


func get_worlds_dir() -> String:
	return _join_path(base_dir, WORLDS_SUBDIR)


func get_characters_dir() -> String:
	return _join_path(base_dir, CHARACTERS_SUBDIR)


func get_world_path(world_name: String) -> String:
	return _join_path(get_worlds_dir(), sanitize_name(world_name) + ".json")


func get_character_path(char_name: String) -> String:
	return _join_path(get_characters_dir(), sanitize_name(char_name) + ".json")


func save_world(ws: WorldState) -> Error:
	if ws == null:
		save_failed.emit("world", "", ERR_INVALID_PARAMETER)
		return ERR_INVALID_PARAMETER
	if ws.world_name.strip_edges().is_empty():
		save_failed.emit("world", "", ERR_INVALID_PARAMETER)
		return ERR_INVALID_PARAMETER

	var target_path: String = get_world_path(ws.world_name)
	var payload: Dictionary = ws.to_dict()
	var err: Error = _atomic_write_json(target_path, payload)
	if err != OK:
		save_failed.emit("world", ws.world_name, err)
		return err

	world_saved.emit(ws.world_name, target_path)
	return OK


func load_world(world_name: String) -> WorldState:
	if world_name.strip_edges().is_empty():
		return null

	var target_path: String = get_world_path(world_name)
	var read_res: Dictionary = _read_json_with_backup(target_path)
	if not bool(read_res.get("ok", false)):
		return null

	var raw_dict: Dictionary = read_res["data"]
	var ws: WorldState = WorldState.from_dict(raw_dict)
	var from_backup: bool = bool(read_res.get("from_backup", false))
	world_loaded.emit(ws.world_name, from_backup)
	return ws


func list_worlds() -> Array[String]:
	return _list_json_stems(get_worlds_dir())


func delete_world(world_name: String) -> Error:
	if world_name.strip_edges().is_empty():
		return ERR_INVALID_PARAMETER

	var target_path: String = get_world_path(world_name)
	var paths: Array[String] = [target_path, target_path + ".bak", target_path + ".tmp"]
	var deleted_any: bool = false
	var first_err: Error = OK

	for p: String in paths:
		var abs_p: String = ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p):
			var err: Error = DirAccess.remove_absolute(abs_p)
			if err == OK:
				deleted_any = true
			elif first_err == OK:
				first_err = err

	if first_err != OK:
		return first_err
	return OK if deleted_any else ERR_FILE_NOT_FOUND


func save_character(char_data: Dictionary) -> Error:
	var raw_name: String = str(char_data.get("name", "")).strip_edges()
	if raw_name.is_empty():
		save_failed.emit("character", "", ERR_INVALID_PARAMETER)
		return ERR_INVALID_PARAMETER

	var target_path: String = get_character_path(raw_name)
	var payload: Dictionary = _sanitize_character_dict(char_data)
	var err: Error = _atomic_write_json(target_path, payload)
	if err != OK:
		save_failed.emit("character", raw_name, err)
		return err

	character_saved.emit(raw_name, target_path)
	return OK


func load_character(char_name: String) -> Dictionary:
	if char_name.strip_edges().is_empty():
		return {}

	var target_path: String = get_character_path(char_name)
	var read_res: Dictionary = _read_json_with_backup(target_path)
	if not bool(read_res.get("ok", false)):
		return {}

	var raw_dict: Dictionary = read_res["data"]
	var normalized: Dictionary = _sanitize_character_dict(raw_dict)
	var from_backup: bool = bool(read_res.get("from_backup", false))
	character_loaded.emit(str(normalized.get("name", char_name)), from_backup)
	return normalized


func list_characters() -> Array[String]:
	return _list_json_stems(get_characters_dir())


func tick_autosave(delta: float, world_state: WorldState, char_data: Dictionary) -> bool:
	if not is_finite(delta) or delta <= 0.0:
		return false
	if not is_finite(autosave_interval_s) or autosave_interval_s <= 0.0:
		return false

	_autosave_accum_s += delta
	if _autosave_accum_s < autosave_interval_s:
		return false

	_autosave_accum_s = 0.0
	var saved_any: bool = false
	var had_err: bool = false
	var w_name: String = ""
	var c_name: String = ""

	if world_state != null and not world_state.world_name.strip_edges().is_empty():
		w_name = world_state.world_name
		if save_world(world_state) == OK:
			saved_any = true
		else:
			had_err = true

	var raw_char_name: String = str(char_data.get("name", "")).strip_edges()
	if not char_data.is_empty() and not raw_char_name.is_empty():
		c_name = raw_char_name
		if save_character(char_data) == OK:
			saved_any = true
		else:
			had_err = true

	if saved_any:
		autosave_triggered.emit(w_name, c_name)
	return saved_any and not had_err


func reset_autosave_timer() -> void:
	_autosave_accum_s = 0.0


func get_autosave_elapsed() -> float:
	return _autosave_accum_s


func _atomic_write_json(target_path: String, data: Dictionary) -> Error:
	var abs_target: String = ProjectSettings.globalize_path(target_path)
	var parent_dir: String = abs_target.get_base_dir()
	var mkdir_err: Error = DirAccess.make_dir_recursive_absolute(parent_dir)
	if mkdir_err != OK and mkdir_err != ERR_ALREADY_EXISTS:
		return mkdir_err

	var json_text: String = JSON.stringify(data, "\t", true, true)
	if json_text.is_empty():
		return ERR_CANT_CREATE

	var tmp_path: String = abs_target + ".tmp"
	var bak_path: String = abs_target + ".bak"
	var expected_bytes: int = json_text.to_utf8_buffer().size()

	# Step 1: Write payload to .tmp, flush, and close completely.
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(json_text)
	var write_err: Error = file.get_error()
	file.flush()
	var written_len: int = int(file.get_length())
	file.close()
	file = null

	if write_err != OK or written_len < expected_bytes:
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		return write_err if write_err != OK else ERR_FILE_CANT_WRITE

	# Step 2: Copy existing live file to .bak if it is valid JSON (never clobber a good backup with corrupt bytes).
	if FileAccess.file_exists(abs_target):
		var live_data: Variant = _try_parse_json_dict(abs_target)
		if typeof(live_data) == TYPE_DICTIONARY and not (live_data as Dictionary).is_empty():
			var copy_err: Error = DirAccess.copy_absolute(abs_target, bak_path)
			if copy_err != OK:
				if FileAccess.file_exists(tmp_path):
					DirAccess.remove_absolute(tmp_path)
				return copy_err

	# Step 3: Atomically rename .tmp over the live file.
	var rename_err: Error = DirAccess.rename_absolute(tmp_path, abs_target)
	if rename_err != OK:
		return rename_err

	return OK


func _read_json_with_backup(target_path: String) -> Dictionary:
	var abs_target: String = ProjectSettings.globalize_path(target_path)
	var primary: Variant = _try_parse_json_dict(abs_target)
	if typeof(primary) == TYPE_DICTIONARY and not (primary as Dictionary).is_empty():
		return {"ok": true, "data": primary, "from_backup": false}

	var abs_bak: String = abs_target + ".bak"
	var backup: Variant = _try_parse_json_dict(abs_bak)
	if typeof(backup) == TYPE_DICTIONARY and not (backup as Dictionary).is_empty():
		return {"ok": true, "data": backup, "from_backup": true}

	return {"ok": false, "data": {}, "from_backup": false}


func _try_parse_json_dict(abs_path: String) -> Variant:
	if not FileAccess.file_exists(abs_path):
		return null
	var file: FileAccess = FileAccess.open(abs_path, FileAccess.READ)
	if file == null:
		return null
	var text: String = file.get_as_text()
	file.close()
	if text.strip_edges().is_empty():
		return null

	var parser := JSON.new()
	var err: Error = parser.parse(text)
	if err != OK:
		return null
	if typeof(parser.data) != TYPE_DICTIONARY:
		return null
	return parser.data


func _list_json_stems(dir_path: String) -> Array[String]:
	var results: Array[String] = []
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return results

	var dir: DirAccess = DirAccess.open(abs_dir)
	if dir == null:
		return results

	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir() and entry.ends_with(".json"):
			var stem: String = entry.left(entry.length() - 5)
			if not stem.is_empty():
				results.append(stem)
		entry = dir.get_next()
	dir.list_dir_end()
	results.sort()
	return results


static func _sanitize_character_dict(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	# Preserve extra caller fields (JSON-sanitized) while ensuring canonical keys exist.
	for k: Variant in raw.keys():
		out[str(k)] = WorldState.sanitize_json_value(raw[k], 0)

	out["schema_version"] = CHAR_SCHEMA_VERSION
	out["name"] = str(raw.get("name", "")).strip_edges()

	var raw_dyes: Variant = raw.get("dye_colors", {})
	if typeof(raw_dyes) == TYPE_DICTIONARY or typeof(raw_dyes) == TYPE_ARRAY:
		out["dye_colors"] = WorldState.sanitize_json_value(raw_dyes, 0)
	else:
		out["dye_colors"] = {}

	var raw_inv: Variant = raw.get("inventory", [])
	if typeof(raw_inv) == TYPE_ARRAY or typeof(raw_inv) == TYPE_DICTIONARY:
		out["inventory"] = WorldState.sanitize_json_value(raw_inv, 0)
	else:
		out["inventory"] = []

	var raw_hotbar: Variant = raw.get("hotbar", [])
	if typeof(raw_hotbar) == TYPE_ARRAY:
		out["hotbar"] = WorldState.sanitize_json_value(raw_hotbar, 0)
	else:
		out["hotbar"] = []

	var raw_equip: Variant = raw.get("equipment", {})
	if typeof(raw_equip) == TYPE_DICTIONARY:
		out["equipment"] = WorldState.sanitize_json_value(raw_equip, 0)
	else:
		out["equipment"] = {}

	var raw_recipes: Variant = raw.get("known_recipes", [])
	if typeof(raw_recipes) == TYPE_ARRAY:
		out["known_recipes"] = WorldState.sanitize_json_value(raw_recipes, 0)
	else:
		out["known_recipes"] = []

	var raw_disc: Variant = raw.get("discovered_materials", {})
	if typeof(raw_disc) == TYPE_DICTIONARY:
		out["discovered_materials"] = WorldState.sanitize_json_value(raw_disc, 0)
	elif typeof(raw_disc) == TYPE_ARRAY:
		var disc_map: Dictionary = {}
		for item: Variant in (raw_disc as Array):
			var id_s: String = str(item).strip_edges()
			if not id_s.is_empty():
				disc_map[id_s] = true
		out["discovered_materials"] = disc_map
	else:
		out["discovered_materials"] = {}

	var raw_foods: Variant = raw.get("active_foods", [])
	if typeof(raw_foods) == TYPE_ARRAY:
		out["active_foods"] = WorldState.sanitize_json_value(raw_foods, 0)
	else:
		out["active_foods"] = []

	var raw_skills: Variant = raw.get("passive_skills", {})
	if typeof(raw_skills) == TYPE_DICTIONARY:
		out["passive_skills"] = WorldState.sanitize_json_value(raw_skills, 0)
	else:
		out["passive_skills"] = {}

	out["hp"] = WorldState.sanitize_finite_float(raw.get("hp", 100.0), 100.0, 0.0, 100000.0)
	out["stamina"] = WorldState.sanitize_finite_float(
		raw.get("stamina", 100.0), 100.0, 0.0, 100000.0
	)

	var raw_bed: Variant = raw.get("spawn_bed_pos", [])
	if typeof(raw_bed) == TYPE_VECTOR3:
		var bv: Vector3 = raw_bed
		out["spawn_bed_pos"] = [
			WorldState.sanitize_finite_float(bv.x),
			WorldState.sanitize_finite_float(bv.y),
			WorldState.sanitize_finite_float(bv.z),
		]
	elif typeof(raw_bed) == TYPE_ARRAY and (raw_bed as Array).size() >= 3:
		var ba: Array = raw_bed
		out["spawn_bed_pos"] = [
			WorldState.sanitize_finite_float(ba[0]),
			WorldState.sanitize_finite_float(ba[1]),
			WorldState.sanitize_finite_float(ba[2]),
		]
	else:
		out["spawn_bed_pos"] = []

	var raw_world: Variant = raw.get("last_world", "")
	out["last_world"] = str(raw_world).strip_edges() if typeof(raw_world) == TYPE_STRING else ""

	return out


static func _join_path(a: String, b: String) -> String:
	if a.is_empty():
		return b
	if a.ends_with("/") or a.ends_with("\\"):
		return a + b
	return a + "/" + b
