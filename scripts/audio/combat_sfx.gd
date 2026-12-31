class_name CombatSfx
extends RefCounted

## Pooled 2D/3D combat, harvesting, building, and survival SFX dispatcher.
## Maps Abyssal Vale actions to real WAV assets under res://assets/audio/sfx/
## with pitch randomization (0.93..1.07), non-repeating variants, per-key spam
## cooldowns, and a strict <= 4 simultaneous voices cap per key for co-op clarity.

const PITCH_MIN: float = 0.93
const PITCH_MAX: float = 1.07
const MAX_SIMULTANEOUS_PER_KEY: int = 4
const DEFAULT_COOLDOWN_MS: int = 45
const POOL_2D_SIZE: int = 16
const POOL_3D_SIZE: int = 24
const DEFAULT_BUS: StringName = &"SFX"
const DEFAULT_MAX_DISTANCE: float = 42.0
const DEFAULT_UNIT_SIZE: float = 7.0

const SFX_MAP: Dictionary = {
	# Core 20 combat / gathering / building / survival keys
	"swing_light": [
		"res://assets/audio/sfx/slash_light_1.wav",
		"res://assets/audio/sfx/slash_light_2.wav",
		"res://assets/audio/sfx/slash_light_3.wav",
	],
	"swing_heavy": [
		"res://assets/audio/sfx/slash_heavy_1.wav",
		"res://assets/audio/sfx/slash_heavy_2.wav",
	],
	"hit_flesh": [
		"res://assets/audio/sfx/hit_flesh_1.wav",
		"res://assets/audio/sfx/hit_flesh_2.wav",
		"res://assets/audio/sfx/hit_flesh_3.wav",
	],
	"hit_weakpoint": [
		"res://assets/audio/sfx/hit_heavy_1.wav",
		"res://assets/audio/sfx/hit_heavy_2.wav",
	],
	"block": [
		"res://assets/audio/sfx/block_thump_1.wav",
		"res://assets/audio/sfx/block_thump_2.wav",
	],
	"parry_perfect": [
		"res://assets/audio/sfx/parry_perfect_chime_1.wav",
		"res://assets/audio/sfx/parry_perfect_chime_2.wav",
		"res://assets/audio/sfx/parry_perfect_deluxe_1.wav",
		"res://assets/audio/sfx/parry_perfect_deluxe_2.wav",
	],
	"guard_break": [
		"res://assets/audio/sfx/guard_break_1.wav",
		"res://assets/audio/sfx/poise_break_1.wav",
	],
	"dodge": [
		"res://assets/audio/sfx/dodge_1.wav",
		"res://assets/audio/sfx/dodge_2.wav",
	],
	"bow_draw": [
		"res://assets/audio/sfx/bow_draw_1.wav",
		"res://assets/audio/sfx/bow_draw_2.wav",
	],
	"bow_fire": [
		"res://assets/audio/sfx/ranger_arrow_release_1.wav",
		"res://assets/audio/sfx/ranger_arrow_release_2.wav",
		"res://assets/audio/sfx/ranger_arrow_release_3.wav",
	],
	"arrow_hit": [
		"res://assets/audio/sfx/arrow_hit_1.wav",
		"res://assets/audio/sfx/arrow_hit_2.wav",
	],
	"hurt": [
		"res://assets/audio/sfx/player_hurt_1.wav",
		"res://assets/audio/sfx/player_hurt_2.wav",
		"res://assets/audio/sfx/player_hurt_3.wav",
		"res://assets/audio/sfx/player_hurt_4.wav",
	],
	"death": [
		"res://assets/audio/sfx/death_sting_1.wav",
	],
	"chop_wood": [
		"res://assets/audio/sfx/hit_wood_1.wav",
		"res://assets/audio/sfx/hit_wood_2.wav",
	],
	"mine_stone": [
		"res://assets/audio/sfx/ore_vein_mine_1.wav",
		"res://assets/audio/sfx/ore_vein_mine_2.wav",
		"res://assets/audio/sfx/ore_vein_mine_3.wav",
	],
	"build_place": [
		"res://assets/audio/sfx/renovation_construct_1.wav",
		"res://assets/audio/sfx/refine_hammer_strike_1.wav",
		"res://assets/audio/sfx/refine_hammer_strike_2.wav",
	],
	"build_dismantle": [
		"res://assets/audio/sfx/salvage_break_1.wav",
		"res://assets/audio/sfx/salvage_break_2.wav",
	],
	"pickup": [
		"res://assets/audio/sfx/pickup_1.wav",
		"res://assets/audio/sfx/pickup_2.wav",
	],
	"eat_food": [
		"res://assets/audio/sfx/cons_potion_drink_1.wav",
		"res://assets/audio/sfx/cons_potion_drink_2.wav",
	],
	"portal_warp": [
		"res://assets/audio/sfx/portal_extract_1.wav",
		"res://assets/audio/sfx/waystone_activate_1.wav",
	],
	# Complementary survival & encounter cues
	"footstep": [
		"res://assets/audio/sfx/footstep_1.wav",
		"res://assets/audio/sfx/footstep_2.wav",
		"res://assets/audio/sfx/footstep_3.wav",
		"res://assets/audio/sfx/footstep_4.wav",
	],
	"jump": [
		"res://assets/audio/sfx/jump_1.wav",
	],
	"land": [
		"res://assets/audio/sfx/land_1.wav",
	],
	"ore_break": [
		"res://assets/audio/sfx/ore_break_1.wav",
		"res://assets/audio/sfx/ore_break_2.wav",
	],
	"harvest": [
		"res://assets/audio/sfx/harvest_1.wav",
	],
	"enemy_die": [
		"res://assets/audio/sfx/enemy_die_1.wav",
	],
	"stagger": [
		"res://assets/audio/sfx/stagger_1.wav",
	],
	"boss_roar": [
		"res://assets/audio/sfx/boss_roar_1.wav",
		"res://assets/audio/sfx/boss_roar_2.wav",
	],
}

const KEY_COOLDOWNS_MS: Dictionary = {
	"hit_flesh": 35,
	"hit_weakpoint": 50,
	"parry_perfect": 80,
	"guard_break": 90,
	"bow_draw": 120,
	"death": 180,
	"build_place": 65,
	"build_dismantle": 65,
	"pickup": 40,
	"eat_food": 160,
	"portal_warp": 250,
	"footstep": 140,
	"boss_roar": 450,
}

const KEY_VOLUME_OFFSETS_DB: Dictionary = {
	"swing_light": -2.0,
	"swing_heavy": -0.5,
	"hit_weakpoint": 1.5,
	"parry_perfect": 2.0,
	"guard_break": 1.5,
	"bow_draw": -3.0,
	"pickup": -2.5,
	"footstep": -9.0,
	"boss_roar": 2.0,
	"death": 1.0,
}

var _host: Node = null
var _pool_root: Node = null
var _bus_name: StringName = DEFAULT_BUS
var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _cursor_2d: int = 0
var _cursor_3d: int = 0

var _stream_cache: Dictionary = {}
var _last_variant_by_key: Dictionary = {}
var _last_play_ms_by_key: Dictionary = {}
var _active_by_key: Dictionary = {}
var _player_meta: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var played_count: int = 0
var throttled_count: int = 0


func _init(host: Node = null, bus_name: StringName = DEFAULT_BUS) -> void:
	_rng.randomize()
	_bus_name = _resolve_bus_name(bus_name)
	if host != null:
		setup(host, bus_name)


func setup(host: Node, bus_name: StringName = DEFAULT_BUS) -> void:
	if host == null:
		return
	if _host == host and is_instance_valid(_pool_root):
		set_bus(bus_name)
		return
	clear()
	_host = host
	_bus_name = _resolve_bus_name(bus_name)

	_pool_root = Node.new()
	_pool_root.name = "CombatSfxPool"
	_host.add_child(_pool_root)

	for i: int in range(POOL_2D_SIZE):
		var p2: AudioStreamPlayer = AudioStreamPlayer.new()
		p2.name = "Sfx2D_%d" % i
		p2.bus = _bus_name
		_pool_root.add_child(p2)
		_pool_2d.append(p2)

	for i: int in range(POOL_3D_SIZE):
		var p3: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p3.name = "Sfx3D_%d" % i
		p3.bus = _bus_name
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.unit_size = DEFAULT_UNIT_SIZE
		p3.max_distance = DEFAULT_MAX_DISTANCE
		p3.max_db = 3.0
		_pool_root.add_child(p3)
		_pool_3d.append(p3)


func set_bus(bus_name: StringName) -> void:
	_bus_name = _resolve_bus_name(bus_name)
	for p2: AudioStreamPlayer in _pool_2d:
		if is_instance_valid(p2):
			p2.bus = _bus_name
	for p3: AudioStreamPlayer3D in _pool_3d:
		if is_instance_valid(p3):
			p3.bus = _bus_name


func get_bus() -> StringName:
	return _bus_name


func preload_all() -> int:
	var loaded: int = 0
	for key_var: Variant in SFX_MAP.keys():
		var paths: Array = SFX_MAP[key_var] as Array
		for p_var: Variant in paths:
			var path: String = str(p_var)
			if _load_stream(path) != null:
				loaded += 1
	return loaded


func has_key(key: String) -> bool:
	return SFX_MAP.has(key)


func get_mapped_keys() -> Array[String]:
	var keys: Array[String] = []
	for key_var: Variant in SFX_MAP.keys():
		keys.append(str(key_var))
	return keys


func get_stream_paths(key: String) -> Array[String]:
	var out: Array[String] = []
	if not SFX_MAP.has(key):
		return out
	var arr: Array = SFX_MAP[key] as Array
	for p_var: Variant in arr:
		out.append(str(p_var))
	return out


func get_active_count(key: String) -> int:
	_prune_key(key, Time.get_ticks_msec())
	var entries: Array = _active_by_key.get(key, []) as Array
	return entries.size()


func get_total_active_count() -> int:
	var now_ms: int = Time.get_ticks_msec()
	var total: int = 0
	for key_var: Variant in _active_by_key.keys():
		var key: String = str(key_var)
		_prune_key(key, now_ms)
		total += (_active_by_key[key] as Array).size()
	return total


func play(
	key: String,
	world_pos: Vector3 = Vector3.ZERO,
	is_3d: bool = false,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0
) -> Node:
	if is_3d:
		return play_3d(key, world_pos, volume_db, pitch_scale)
	return play_2d(key, volume_db, pitch_scale)


func play_2d(
	key: String,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0,
	ignore_cooldown: bool = false
) -> AudioStreamPlayer:
	var prepared: Dictionary = _prepare_playback(key, pitch_scale, ignore_cooldown)
	if prepared.is_empty():
		return null
	if _pool_2d.is_empty() or _host == null or not is_instance_valid(_host) or not _host.is_inside_tree():
		return null

	var stream: AudioStream = prepared["stream"] as AudioStream
	var final_pitch: float = float(prepared["pitch"])
	var now_ms: int = int(prepared["now_ms"])
	var end_ms: int = int(prepared["end_ms"])
	var base_offset_db: float = float(KEY_VOLUME_OFFSETS_DB.get(key, 0.0))

	var player: AudioStreamPlayer = _acquire_2d_player()
	if player == null:
		return null
	_detach_player_tracking(player.get_instance_id())
	player.stop()
	player.bus = _bus_name
	player.stream = stream
	player.volume_db = clampf(volume_db + base_offset_db, -60.0, 6.0)
	player.pitch_scale = final_pitch
	player.play()

	_record_active(key, player.get_instance_id(), player, now_ms, end_ms)
	played_count += 1
	return player


func play_3d(
	key: String,
	world_pos: Vector3,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0,
	max_distance: float = DEFAULT_MAX_DISTANCE,
	ignore_cooldown: bool = false
) -> AudioStreamPlayer3D:
	var prepared: Dictionary = _prepare_playback(key, pitch_scale, ignore_cooldown)
	if prepared.is_empty():
		return null
	if _pool_3d.is_empty() or _host == null or not is_instance_valid(_host) or not _host.is_inside_tree():
		return null

	var stream: AudioStream = prepared["stream"] as AudioStream
	var final_pitch: float = float(prepared["pitch"])
	var now_ms: int = int(prepared["now_ms"])
	var end_ms: int = int(prepared["end_ms"])
	var base_offset_db: float = float(KEY_VOLUME_OFFSETS_DB.get(key, 0.0))

	var player: AudioStreamPlayer3D = _acquire_3d_player()
	if player == null:
		return null
	_detach_player_tracking(player.get_instance_id())
	player.stop()
	player.bus = _bus_name
	player.stream = stream
	player.global_position = world_pos
	player.max_distance = maxf(4.0, max_distance)
	player.volume_db = clampf(volume_db + base_offset_db, -60.0, 6.0)
	player.pitch_scale = final_pitch
	player.play()

	_record_active(key, player.get_instance_id(), player, now_ms, end_ms)
	played_count += 1
	return player


func stop_all() -> void:
	for p2: AudioStreamPlayer in _pool_2d:
		if is_instance_valid(p2):
			p2.stop()
	for p3: AudioStreamPlayer3D in _pool_3d:
		if is_instance_valid(p3):
			p3.stop()
	_active_by_key.clear()
	_player_meta.clear()


func clear() -> void:
	stop_all()
	_last_play_ms_by_key.clear()
	_last_variant_by_key.clear()
	_pool_2d.clear()
	_pool_3d.clear()
	if is_instance_valid(_pool_root):
		_pool_root.queue_free()
	_pool_root = null
	_host = null


func _prepare_playback(key: String, pitch_scale: float, ignore_cooldown: bool) -> Dictionary:
	if not SFX_MAP.has(key):
		return {}

	var now_ms: int = Time.get_ticks_msec()
	_prune_key(key, now_ms)

	if not ignore_cooldown:
		var cooldown_ms: int = int(KEY_COOLDOWNS_MS.get(key, DEFAULT_COOLDOWN_MS))
		var last_ms: int = int(_last_play_ms_by_key.get(key, -100000))
		if now_ms - last_ms < cooldown_ms:
			throttled_count += 1
			return {}

	var active_entries: Array = _active_by_key.get(key, []) as Array
	if active_entries.size() >= MAX_SIMULTANEOUS_PER_KEY:
		throttled_count += 1
		return {}

	var stream: AudioStream = _pick_stream(key)
	if stream == null:
		return {}

	var safe_pitch_base: float = pitch_scale if is_finite(pitch_scale) and pitch_scale > 0.0 else 1.0
	var final_pitch: float = clampf(safe_pitch_base * _rng.randf_range(PITCH_MIN, PITCH_MAX), 0.25, 4.0)
	var duration_s: float = maxf(0.08, stream.get_length() / final_pitch)
	var end_ms: int = now_ms + int(ceil(duration_s * 1000.0))

	return {
		"stream": stream,
		"pitch": final_pitch,
		"now_ms": now_ms,
		"end_ms": end_ms,
	}


func _pick_stream(key: String) -> AudioStream:
	var paths: Array = SFX_MAP[key] as Array
	if paths.is_empty():
		return null

	var idx: int = 0
	if paths.size() > 1:
		var prev_idx: int = int(_last_variant_by_key.get(key, -1))
		idx = _rng.randi_range(0, paths.size() - 1)
		if idx == prev_idx:
			idx = (idx + 1 + _rng.randi_range(0, paths.size() - 2)) % paths.size()
	_last_variant_by_key[key] = idx

	var path: String = str(paths[idx])
	var stream: AudioStream = _load_stream(path)
	if stream != null:
		return stream

	for fallback_var: Variant in paths:
		var fb: AudioStream = _load_stream(str(fallback_var))
		if fb != null:
			return fb
	return null


func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		_stream_cache[path] = null
		return null
	var res: Resource = load(path)
	var stream: AudioStream = res as AudioStream
	_stream_cache[path] = stream
	return stream


func _acquire_2d_player() -> AudioStreamPlayer:
	var count: int = _pool_2d.size()
	for offset: int in range(count):
		var idx: int = (_cursor_2d + offset) % count
		var candidate: AudioStreamPlayer = _pool_2d[idx]
		if is_instance_valid(candidate) and not candidate.playing:
			_cursor_2d = (idx + 1) % count
			return candidate
	var oldest: AudioStreamPlayer = _find_oldest_2d_player()
	if oldest != null:
		return oldest
	var fallback: AudioStreamPlayer = _pool_2d[_cursor_2d]
	_cursor_2d = (_cursor_2d + 1) % count
	return fallback if is_instance_valid(fallback) else null


func _acquire_3d_player() -> AudioStreamPlayer3D:
	var count: int = _pool_3d.size()
	for offset: int in range(count):
		var idx: int = (_cursor_3d + offset) % count
		var candidate: AudioStreamPlayer3D = _pool_3d[idx]
		if is_instance_valid(candidate) and not candidate.playing:
			_cursor_3d = (idx + 1) % count
			return candidate
	var oldest: AudioStreamPlayer3D = _find_oldest_3d_player()
	if oldest != null:
		return oldest
	var fallback: AudioStreamPlayer3D = _pool_3d[_cursor_3d]
	_cursor_3d = (_cursor_3d + 1) % count
	return fallback if is_instance_valid(fallback) else null


func _find_oldest_2d_player() -> AudioStreamPlayer:
	var best: AudioStreamPlayer = null
	var best_start: int = 2147483647
	for p: AudioStreamPlayer in _pool_2d:
		if not is_instance_valid(p):
			continue
		var meta: Dictionary = _player_meta.get(p.get_instance_id(), {}) as Dictionary
		var start_ms: int = int(meta.get("start_ms", 0))
		if start_ms < best_start:
			best_start = start_ms
			best = p
	return best


func _find_oldest_3d_player() -> AudioStreamPlayer3D:
	var best: AudioStreamPlayer3D = null
	var best_start: int = 2147483647
	for p: AudioStreamPlayer3D in _pool_3d:
		if not is_instance_valid(p):
			continue
		var meta: Dictionary = _player_meta.get(p.get_instance_id(), {}) as Dictionary
		var start_ms: int = int(meta.get("start_ms", 0))
		if start_ms < best_start:
			best_start = start_ms
			best = p
	return best


func _record_active(key: String, player_id: int, player: Node, now_ms: int, end_ms: int) -> void:
	_last_play_ms_by_key[key] = now_ms
	var entries: Array = _active_by_key.get(key, []) as Array
	entries.append({
		"player_id": player_id,
		"player": player,
		"end_ms": end_ms,
	})
	_active_by_key[key] = entries
	_player_meta[player_id] = {
		"key": key,
		"start_ms": now_ms,
	}


func _detach_player_tracking(player_id: int) -> void:
	if not _player_meta.has(player_id):
		return
	var meta: Dictionary = _player_meta[player_id] as Dictionary
	var prev_key: String = str(meta.get("key", ""))
	_player_meta.erase(player_id)
	if prev_key.is_empty() or not _active_by_key.has(prev_key):
		return
	var entries: Array = _active_by_key[prev_key] as Array
	var kept: Array = []
	for entry_var: Variant in entries:
		var entry: Dictionary = entry_var as Dictionary
		if int(entry.get("player_id", -1)) != player_id:
			kept.append(entry)
	_active_by_key[prev_key] = kept


func _prune_key(key: String, now_ms: int) -> void:
	if not _active_by_key.has(key):
		return
	var entries: Array = _active_by_key[key] as Array
	if entries.is_empty():
		return
	var kept: Array = []
	for entry_var: Variant in entries:
		var entry: Dictionary = entry_var as Dictionary
		var player_id: int = int(entry.get("player_id", -1))
		var end_ms: int = int(entry.get("end_ms", 0))
		var player_obj: Variant = entry.get("player", null)
		var alive: bool = player_obj != null and is_instance_valid(player_obj as Object)
		var still_active: bool = alive and now_ms < end_ms
		if still_active:
			kept.append(entry)
		else:
			if _player_meta.has(player_id):
				var meta: Dictionary = _player_meta[player_id] as Dictionary
				if str(meta.get("key", "")) == key:
					_player_meta.erase(player_id)
	_active_by_key[key] = kept


static func _resolve_bus_name(requested: StringName) -> StringName:
	if AudioServer.get_bus_index(String(requested)) >= 0:
		return requested
	return &"Master"
