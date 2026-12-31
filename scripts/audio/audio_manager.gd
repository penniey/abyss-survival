class_name AudioManager
extends Node

## Autoload-safe audio controller for Abyssal Vale.
## Manages Master/Music/Ambience/SFX/Wind buses, smooth A/B crossfaded biome
## and boss music/ambience, dynamic synthesized glide wind noise, impact
## ducking, UI/fanfare stings, and a pooled CombatSfx dispatcher.
## Completely safe under headless / Dummy audio drivers.

signal volumes_changed(master_01: float, music_01: float, sfx_01: float)
signal biome_audio_changed(biome_id: int, in_boss_fight: bool, music_path: String, ambience_path: String)
signal glide_wind_updated(speed_mps: float, is_gliding: bool, is_diving: bool, db: float, pitch: float)

const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_AMBIENCE: StringName = &"Ambience"
const BUS_SFX: StringName = &"SFX"
const BUS_WIND: StringName = &"Wind"

const SILENT_DB: float = -80.0
const ACTIVE_FLOOR_DB: float = -60.0
const MUSIC_CROSSFADE_S: float = 2.0
const AMBIENCE_CROSSFADE_S: float = 2.2
const AMBIENCE_TRIM_DB: float = -6.0
const WIND_FADE_RATE: float = 6.0
const WIND_SAMPLE_RATE: int = 22050
const WIND_DURATION_S: float = 2.0
const UI_POOL_SIZE: int = 4

const BIOME_MUSIC: Dictionary = {
	Contracts.BiomeId.HOLLOWS: "res://assets/audio/music/dungeon_explore.ogg",
	Contracts.BiomeId.MYCELIAL: "res://assets/audio/music/dungeon_mystic.ogg",
	Contracts.BiomeId.GILDED: "res://assets/audio/music/colosseum_combat_stage.ogg",
}

const BIOME_AMBIENCE: Dictionary = {
	Contracts.BiomeId.HOLLOWS: "res://assets/audio/sfx/dungeon_ambience.ogg",
	Contracts.BiomeId.MYCELIAL: "res://assets/audio/sfx/grove_ambience.ogg",
	Contracts.BiomeId.GILDED: "res://assets/audio/sfx/stratum_d_ambience.ogg",
}

const MENU_MUSIC_PATH: String = "res://assets/audio/music/guild_hall.ogg"
const MENU_AMBIENCE_PATH: String = "res://assets/audio/sfx/hub_ambience.ogg"
const BOSS_MUSIC_PATH: String = "res://assets/audio/music/boss_theme.ogg"
const BOSS_OVERTIME_MUSIC_PATH: String = "res://assets/audio/music/colosseum_overtime_theme.ogg"
const BOSS_AMBIENCE_PATH: String = "res://assets/audio/sfx/boss_sanctum_ambience.ogg"

const SFX_UI_CLICK_PATH: String = "res://assets/audio/sfx/ui_click_1.wav"
const SFX_UI_HOVER_PATH: String = "res://assets/audio/sfx/ui_hover_1.wav"
const SFX_UI_ACCEPT_PATH: String = "res://assets/audio/sfx/ui_accept_1.wav"
const SFX_UI_BACK_PATH: String = "res://assets/audio/sfx/ui_back_1.wav"
const SFX_RECIPE_UNLOCK_PATH: String = "res://assets/audio/sfx/refine_success_1.wav"
const SFX_LEVEL_UP_PATH: String = "res://assets/audio/sfx/colosseum_level_up_1.wav"
const SFX_BOSS_HORN_PATH: String = "res://assets/audio/sfx/war_horn_1.wav"

var master_01: float = 1.0
var music_01: float = 0.72
var sfx_01: float = 0.88

var master_db: float = 0.0:
	set(value):
		var clamped: float = clampf(value, SILENT_DB, 6.0) if is_finite(value) else 0.0
		master_db = clamped
		master_01 = 0.0 if clamped <= SILENT_DB + 0.5 else clampf(db_to_linear(clamped), 0.0, 1.0)
		_apply_bus_db(BUS_MASTER, master_db, master_01 <= 0.0001)

var music_db: float = 0.0:
	set(value):
		var clamped: float = clampf(value, SILENT_DB, 6.0) if is_finite(value) else 0.0
		music_db = clamped
		music_01 = 0.0 if clamped <= SILENT_DB + 0.5 else clampf(db_to_linear(clamped), 0.0, 1.0)
		_apply_music_bus_gain()

var sfx_db: float = 0.0:
	set(value):
		var clamped: float = clampf(value, SILENT_DB, 6.0) if is_finite(value) else 0.0
		sfx_db = clamped
		sfx_01 = 0.0 if clamped <= SILENT_DB + 0.5 else clampf(db_to_linear(clamped), 0.0, 1.0)
		_apply_bus_db(BUS_SFX, sfx_db, sfx_01 <= 0.0001)
		_apply_ambience_bus_gain()

var current_biome_id: int = -1
var in_boss_fight: bool = false
var is_boss_overtime: bool = false
var active_music_path: String = ""
var active_ambience_path: String = ""

var glide_wind_active: bool = false
var glide_wind_target_db: float = SILENT_DB
var glide_wind_current_db: float = SILENT_DB
var glide_wind_pitch: float = 0.8
var glide_wind_cutoff_hz: float = 420.0

var combat_sfx: CombatSfx = null

var _buses_ready: bool = false
var _nodes_ready: bool = false
var _stream_cache: Dictionary = {}

var _music_players: Array[AudioStreamPlayer] = []
var _music_weights: Array[float] = [0.0, 0.0]
var _music_paths: Array[String] = ["", ""]
var _active_music_idx: int = 0

var _amb_players: Array[AudioStreamPlayer] = []
var _amb_weights: Array[float] = [0.0, 0.0]
var _amb_paths: Array[String] = ["", ""]
var _active_amb_idx: int = 0

var _ui_pool: Array[AudioStreamPlayer] = []
var _ui_cursor: int = 0

var _wind_player: AudioStreamPlayer = null
var _wind_stream: AudioStreamWAV = null
var _wind_filter: AudioEffectLowPassFilter = null

var _duck_current_db: float = 0.0
var _duck_target_db: float = 0.0
var _duck_hold_s: float = 0.0
var _duck_release_rate_db_s: float = 30.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_ensure_players()
	set_volumes(master_01, music_01, sfx_01)
	set_process(true)


func _exit_tree() -> void:
	set_process(false)
	for i: int in range(_music_players.size()):
		var mp: AudioStreamPlayer = _music_players[i]
		if is_instance_valid(mp):
			mp.stop()
			mp.stream = null
		_music_weights[i] = 0.0
		_music_paths[i] = ""
	for i: int in range(_amb_players.size()):
		var ap: AudioStreamPlayer = _amb_players[i]
		if is_instance_valid(ap):
			ap.stop()
			ap.stream = null
		_amb_weights[i] = 0.0
		_amb_paths[i] = ""
	for up: AudioStreamPlayer in _ui_pool:
		if is_instance_valid(up):
			up.stop()
			up.stream = null
	if is_instance_valid(_wind_player):
		_wind_player.stop()
		_wind_player.stream = null
	if combat_sfx != null:
		combat_sfx.stop_all()
		for p2: AudioStreamPlayer in combat_sfx._pool_2d:
			if is_instance_valid(p2):
				p2.stop()
				p2.stream = null
		for p3: AudioStreamPlayer3D in combat_sfx._pool_3d:
			if is_instance_valid(p3):
				p3.stop()
				p3.stream = null
		combat_sfx._stream_cache.clear()
		combat_sfx.clear()
	_stream_cache.clear()
	_wind_stream = null
	_wind_filter = null
	active_music_path = ""
	active_ambience_path = ""
	glide_wind_active = false
	glide_wind_target_db = SILENT_DB
	glide_wind_current_db = SILENT_DB
	_duck_current_db = 0.0
	_duck_target_db = 0.0
	_duck_hold_s = 0.0


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)
	_step_crossfade(dt)
	_step_ducking(dt)
	_step_glide_wind(dt)


func set_volumes(new_master_01: float, new_music_01: float, new_sfx_01: float) -> void:
	_ensure_buses()
	var m01: float = clampf(new_master_01, 0.0, 1.0) if is_finite(new_master_01) else master_01
	var mu01: float = clampf(new_music_01, 0.0, 1.0) if is_finite(new_music_01) else music_01
	var s01: float = clampf(new_sfx_01, 0.0, 1.0) if is_finite(new_sfx_01) else sfx_01

	master_01 = m01
	music_01 = mu01
	sfx_01 = s01

	master_db = _gain_to_db(m01)
	music_db = _gain_to_db(mu01)
	sfx_db = _gain_to_db(s01)

	volumes_changed.emit(master_01, music_01, sfx_01)


func set_biome(biome_id: int, boss_fight: bool = false) -> void:
	_ensure_buses()
	_ensure_players()

	var clamped_biome: int = biome_id
	if not BIOME_MUSIC.has(clamped_biome):
		clamped_biome = Contracts.BiomeId.HOLLOWS

	if clamped_biome == current_biome_id and boss_fight == in_boss_fight and not active_music_path.is_empty():
		return

	current_biome_id = clamped_biome
	in_boss_fight = boss_fight
	if not boss_fight:
		is_boss_overtime = false

	var target_music: String = BOSS_MUSIC_PATH if boss_fight else str(BIOME_MUSIC.get(clamped_biome, BIOME_MUSIC[Contracts.BiomeId.HOLLOWS]))
	if boss_fight and is_boss_overtime:
		target_music = BOSS_OVERTIME_MUSIC_PATH
	var target_amb: String = BOSS_AMBIENCE_PATH if boss_fight else str(BIOME_AMBIENCE.get(clamped_biome, BIOME_AMBIENCE[Contracts.BiomeId.HOLLOWS]))

	_crossfade_music_to(target_music)
	_crossfade_ambience_to(target_amb)
	biome_audio_changed.emit(current_biome_id, in_boss_fight, target_music, target_amb)


func set_boss_overtime(active: bool) -> void:
	is_boss_overtime = active
	if not in_boss_fight:
		return
	var target_music: String = BOSS_OVERTIME_MUSIC_PATH if active else BOSS_MUSIC_PATH
	_crossfade_music_to(target_music)
	biome_audio_changed.emit(current_biome_id, in_boss_fight, target_music, active_ambience_path)


func play_menu_music() -> void:
	_ensure_buses()
	_ensure_players()
	current_biome_id = -1
	in_boss_fight = false
	is_boss_overtime = false
	_crossfade_music_to(MENU_MUSIC_PATH)
	_crossfade_ambience_to(MENU_AMBIENCE_PATH)
	biome_audio_changed.emit(-1, false, MENU_MUSIC_PATH, MENU_AMBIENCE_PATH)


func update_glide_wind(speed_mps: float, is_gliding: bool, is_diving: bool) -> void:
	_ensure_buses()
	_ensure_players()

	var safe_speed: float = maxf(0.0, speed_mps) if is_finite(speed_mps) else 0.0
	glide_wind_active = is_gliding

	if not is_gliding:
		glide_wind_target_db = SILENT_DB
		glide_wind_pitch = 0.78
		glide_wind_cutoff_hz = 420.0
		glide_wind_updated.emit(safe_speed, false, false, glide_wind_target_db, glide_wind_pitch)
		return

	var speed_t: float = clampf(safe_speed / 55.0, 0.0, 1.0)
	var dive_t: float = 1.0 if is_diving else 0.0
	glide_wind_target_db = clampf(lerpf(-22.0, -5.0, speed_t) + dive_t * 3.0, ACTIVE_FLOOR_DB, -2.0)
	glide_wind_pitch = clampf(lerpf(0.75, 1.55, speed_t) + dive_t * 0.25, 0.65, 1.90)
	glide_wind_cutoff_hz = clampf(lerpf(420.0, 2600.0, speed_t) + dive_t * 700.0, 300.0, 3800.0)

	if _wind_stream == null:
		_wind_stream = _build_wind_loop_stream()
	if is_instance_valid(_wind_player):
		if _wind_player.stream != _wind_stream:
			_wind_player.stream = _wind_stream
		_wind_player.pitch_scale = glide_wind_pitch
		if is_inside_tree() and not _wind_player.playing:
			_wind_player.volume_db = ACTIVE_FLOOR_DB
			_wind_player.play()
	if _wind_filter != null:
		_wind_filter.cutoff_hz = glide_wind_cutoff_hz

	glide_wind_updated.emit(safe_speed, true, is_diving, glide_wind_target_db, glide_wind_pitch)


func duck_impact(db: float = 6.0, duration_s: float = 0.2) -> void:
	if not is_finite(db) or not is_finite(duration_s):
		return
	var duck_amt: float = clampf(absf(db), 0.0, 24.0)
	var dur: float = maxf(0.05, duration_s)
	if duck_amt <= 0.001:
		return
	_duck_target_db = maxf(_duck_current_db, duck_amt)
	_duck_current_db = _duck_target_db
	_duck_hold_s = maxf(_duck_hold_s, dur * 0.25)
	var release_s: float = maxf(0.04, dur * 0.75)
	_duck_release_rate_db_s = maxf(_duck_current_db / release_s, 1.0)
	_apply_music_bus_gain()
	_apply_ambience_bus_gain()


func play_ui_click() -> void:
	_play_ui_stream(SFX_UI_CLICK_PATH, -3.0, 1.0)


func play_ui_hover() -> void:
	_play_ui_stream(SFX_UI_HOVER_PATH, -9.0, 1.0)


func play_ui_accept() -> void:
	_play_ui_stream(SFX_UI_ACCEPT_PATH, -2.5, 1.0)


func play_ui_back() -> void:
	_play_ui_stream(SFX_UI_BACK_PATH, -3.5, 1.0)


func play_recipe_unlock() -> void:
	_play_ui_stream(SFX_RECIPE_UNLOCK_PATH, -1.0, 1.0)


func play_level_up() -> void:
	duck_impact(4.5, 0.75)
	_play_ui_stream(SFX_LEVEL_UP_PATH, 0.5, 1.0)


func play_boss_horn() -> void:
	duck_impact(6.0, 1.2)
	_play_ui_stream(SFX_BOSS_HORN_PATH, 1.5, 1.0)


func play_sfx(
	key: String,
	world_pos: Vector3 = Vector3.ZERO,
	is_3d: bool = false,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0
) -> Node:
	_ensure_players()
	if combat_sfx == null:
		return null
	return combat_sfx.play(key, world_pos, is_3d, volume_db, pitch_scale)


func play_sfx_2d(key: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> AudioStreamPlayer:
	_ensure_players()
	if combat_sfx == null:
		return null
	return combat_sfx.play_2d(key, volume_db, pitch_scale)


func play_sfx_3d(
	key: String,
	world_pos: Vector3,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0,
	max_distance: float = CombatSfx.DEFAULT_MAX_DISTANCE
) -> AudioStreamPlayer3D:
	_ensure_players()
	if combat_sfx == null:
		return null
	return combat_sfx.play_3d(key, world_pos, volume_db, pitch_scale, max_distance)


func stop_all() -> void:
	for i: int in range(_music_players.size()):
		if is_instance_valid(_music_players[i]):
			_music_players[i].stop()
		_music_weights[i] = 0.0
		_music_paths[i] = ""
	for i: int in range(_amb_players.size()):
		if is_instance_valid(_amb_players[i]):
			_amb_players[i].stop()
		_amb_weights[i] = 0.0
		_amb_paths[i] = ""
	for p: AudioStreamPlayer in _ui_pool:
		if is_instance_valid(p):
			p.stop()
	if is_instance_valid(_wind_player):
		_wind_player.stop()
	if combat_sfx != null:
		combat_sfx.stop_all()
	glide_wind_active = false
	glide_wind_target_db = SILENT_DB
	glide_wind_current_db = SILENT_DB
	active_music_path = ""
	active_ambience_path = ""
	_duck_current_db = 0.0
	_duck_target_db = 0.0
	_duck_hold_s = 0.0
	_apply_music_bus_gain()
	_apply_ambience_bus_gain()


func get_duck_db() -> float:
	return _duck_current_db


func get_active_music_path() -> String:
	return active_music_path


func get_active_ambience_path() -> String:
	return active_ambience_path


func _ensure_buses() -> void:
	if _buses_ready:
		return
	_buses_ready = true

	_ensure_bus(BUS_MUSIC, BUS_MASTER)
	_ensure_bus(BUS_AMBIENCE, BUS_MASTER)
	_ensure_bus(BUS_SFX, BUS_MASTER)
	var wind_idx: int = _ensure_bus(BUS_WIND, BUS_SFX)
	if wind_idx >= 0:
		var found_lpf: AudioEffectLowPassFilter = null
		var fx_count: int = AudioServer.get_bus_effect_count(wind_idx)
		for i: int in range(fx_count):
			var fx: AudioEffect = AudioServer.get_bus_effect(wind_idx, i)
			if fx is AudioEffectLowPassFilter:
				found_lpf = fx as AudioEffectLowPassFilter
				break
		if found_lpf == null:
			found_lpf = AudioEffectLowPassFilter.new()
			found_lpf.cutoff_hz = glide_wind_cutoff_hz
			found_lpf.resonance = 0.45
			AudioServer.add_bus_effect(wind_idx, found_lpf)
		_wind_filter = found_lpf


func _ensure_bus(bus_name: StringName, send_to: StringName) -> int:
	var idx: int = AudioServer.get_bus_index(String(bus_name))
	if idx < 0:
		AudioServer.add_bus(AudioServer.bus_count)
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, String(bus_name))
	if AudioServer.get_bus_index(String(send_to)) >= 0 and idx > 0:
		AudioServer.set_bus_send(idx, String(send_to))
	return idx


func _ensure_players() -> void:
	if _nodes_ready:
		return
	_nodes_ready = true

	for i: int in range(2):
		var mp: AudioStreamPlayer = AudioStreamPlayer.new()
		mp.name = "MusicPlayer_%d" % i
		mp.bus = BUS_MUSIC
		mp.volume_db = SILENT_DB
		add_child(mp)
		_music_players.append(mp)

		var ap: AudioStreamPlayer = AudioStreamPlayer.new()
		ap.name = "AmbiencePlayer_%d" % i
		ap.bus = BUS_AMBIENCE
		ap.volume_db = SILENT_DB
		add_child(ap)
		_amb_players.append(ap)

	for i: int in range(UI_POOL_SIZE):
		var up: AudioStreamPlayer = AudioStreamPlayer.new()
		up.name = "UiSfx_%d" % i
		up.bus = BUS_SFX
		add_child(up)
		_ui_pool.append(up)

	_wind_player = AudioStreamPlayer.new()
	_wind_player.name = "GlideWindPlayer"
	_wind_player.bus = BUS_WIND
	_wind_player.volume_db = SILENT_DB
	add_child(_wind_player)

	combat_sfx = CombatSfx.new(self, BUS_SFX)


func _crossfade_music_to(path: String) -> void:
	if path == active_music_path and _music_weights[_active_music_idx] > 0.0:
		return
	var stream: AudioStream = _load_loop_stream(path)
	if stream == null:
		return

	var next_idx: int = 1 - _active_music_idx
	if _music_paths[_active_music_idx] == path:
		next_idx = _active_music_idx
	elif _music_paths[next_idx] != path:
		_music_weights[next_idx] = 0.0

	var next_player: AudioStreamPlayer = _music_players[next_idx]
	if is_instance_valid(next_player):
		next_player.bus = BUS_MUSIC
		if next_player.stream != stream:
			next_player.stream = stream
		if is_inside_tree() and not next_player.playing:
			next_player.volume_db = SILENT_DB
			next_player.play()
	_music_paths[next_idx] = path
	_active_music_idx = next_idx
	active_music_path = path


func _crossfade_ambience_to(path: String) -> void:
	if path == active_ambience_path and _amb_weights[_active_amb_idx] > 0.0:
		return
	var stream: AudioStream = _load_loop_stream(path)
	if stream == null:
		return

	var next_idx: int = 1 - _active_amb_idx
	if _amb_paths[_active_amb_idx] == path:
		next_idx = _active_amb_idx
	elif _amb_paths[next_idx] != path:
		_amb_weights[next_idx] = 0.0

	var next_player: AudioStreamPlayer = _amb_players[next_idx]
	if is_instance_valid(next_player):
		next_player.bus = BUS_AMBIENCE
		if next_player.stream != stream:
			next_player.stream = stream
		if is_inside_tree() and not next_player.playing:
			next_player.volume_db = SILENT_DB
			next_player.play()
	_amb_paths[next_idx] = path
	_active_amb_idx = next_idx
	active_ambience_path = path


func _step_crossfade(dt: float) -> void:
	var in_tree: bool = is_inside_tree()
	var music_step: float = dt / maxf(0.1, MUSIC_CROSSFADE_S)
	for i: int in range(_music_players.size()):
		var target_w: float = 1.0 if (i == _active_music_idx and not active_music_path.is_empty()) else 0.0
		_music_weights[i] = move_toward(_music_weights[i], target_w, music_step)
		var p: AudioStreamPlayer = _music_players[i]
		if not is_instance_valid(p):
			continue
		if target_w > 0.0 and in_tree and p.stream != null and not p.playing:
			p.volume_db = _gain_to_db(maxf(0.001, _music_weights[i]))
			p.play()
		if _music_weights[i] <= 0.0005:
			p.volume_db = SILENT_DB
			if p.playing and target_w == 0.0:
				p.stop()
		else:
			p.volume_db = _gain_to_db(_music_weights[i])

	var amb_step: float = dt / maxf(0.1, AMBIENCE_CROSSFADE_S)
	for i: int in range(_amb_players.size()):
		var target_w: float = 1.0 if (i == _active_amb_idx and not active_ambience_path.is_empty()) else 0.0
		_amb_weights[i] = move_toward(_amb_weights[i], target_w, amb_step)
		var p: AudioStreamPlayer = _amb_players[i]
		if not is_instance_valid(p):
			continue
		if target_w > 0.0 and in_tree and p.stream != null and not p.playing:
			p.volume_db = _gain_to_db(maxf(0.001, _amb_weights[i]))
			p.play()
		if _amb_weights[i] <= 0.0005:
			p.volume_db = SILENT_DB
			if p.playing and target_w == 0.0:
				p.stop()
		else:
			p.volume_db = _gain_to_db(_amb_weights[i])


func _step_ducking(dt: float) -> void:
	if _duck_current_db <= 0.001 and _duck_hold_s <= 0.0:
		return
	if _duck_hold_s > 0.0:
		_duck_hold_s = maxf(0.0, _duck_hold_s - dt)
		return
	_duck_current_db = move_toward(_duck_current_db, 0.0, _duck_release_rate_db_s * dt)
	_apply_music_bus_gain()
	_apply_ambience_bus_gain()


func _step_glide_wind(dt: float) -> void:
	if not is_instance_valid(_wind_player):
		return
	var blend: float = 1.0 - exp(-WIND_FADE_RATE * dt)
	glide_wind_current_db = lerpf(glide_wind_current_db, glide_wind_target_db, blend)
	if not glide_wind_active and glide_wind_current_db <= ACTIVE_FLOOR_DB + 2.0:
		glide_wind_current_db = SILENT_DB
		_wind_player.volume_db = SILENT_DB
		if _wind_player.playing:
			_wind_player.stop()
	else:
		_wind_player.volume_db = clampf(glide_wind_current_db, SILENT_DB, -1.0)
		_wind_player.pitch_scale = move_toward(_wind_player.pitch_scale, glide_wind_pitch, 3.0 * dt)


func _play_ui_stream(path: String, volume_db: float, pitch_scale: float) -> void:
	_ensure_buses()
	_ensure_players()
	if _ui_pool.is_empty() or not is_inside_tree():
		return
	var stream: AudioStream = _load_stream(path)
	if stream == null:
		return

	var player: AudioStreamPlayer = _ui_pool[_ui_cursor]
	_ui_cursor = (_ui_cursor + 1) % _ui_pool.size()
	if not is_instance_valid(player):
		return
	player.bus = BUS_SFX
	player.stream = stream
	player.volume_db = clampf(volume_db, -60.0, 6.0)
	player.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
	player.play()


func _load_loop_stream(path: String) -> AudioStream:
	var stream: AudioStream = _load_stream(path)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	return stream


func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		_stream_cache[path] = null
		return null
	var stream: AudioStream = load(path) as AudioStream
	_stream_cache[path] = stream
	return stream


func _apply_music_bus_gain() -> void:
	var effective_db: float = clampf(music_db - _duck_current_db, SILENT_DB, 6.0)
	_apply_bus_db(BUS_MUSIC, effective_db, music_01 <= 0.0001)


func _apply_ambience_bus_gain() -> void:
	var base_amb_db: float = SILENT_DB if sfx_01 <= 0.0001 else clampf(sfx_db + AMBIENCE_TRIM_DB - (_duck_current_db * 0.35), SILENT_DB, 6.0)
	_apply_bus_db(BUS_AMBIENCE, base_amb_db, sfx_01 <= 0.0001)


func _apply_bus_db(bus_name: StringName, db_value: float, mute: bool) -> void:
	var idx: int = AudioServer.get_bus_index(String(bus_name))
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, db_value)
	AudioServer.set_bus_mute(idx, mute)


func _build_wind_loop_stream() -> AudioStreamWAV:
	var sample_count: int = int(float(WIND_SAMPLE_RATE) * WIND_DURATION_S)
	var fade_samples: int = int(float(WIND_SAMPLE_RATE) * 0.12)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1337

	# Generate soft brown/pink-filtered air noise so gliding feels breezy, never harsh.
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(sample_count)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var dc_prev: float = 0.0
	for i: int in range(sample_count):
		var white: float = rng.randf_range(-1.0, 1.0)
		lp1 = lp1 * 0.88 + white * 0.12
		lp2 = lp2 * 0.82 + lp1 * 0.18
		var hp: float = lp2 - dc_prev
		dc_prev = dc_prev * 0.992 + lp2 * 0.008
		raw[i] = hp * 4.5

	# Equal-power crossfade the seam so LOOP_FORWARD is click-free.
	for i: int in range(fade_samples):
		var t: float = float(i) / float(fade_samples)
		var tail_idx: int = sample_count - fade_samples + i
		var blended: float = raw[tail_idx] * (1.0 - t) + raw[i] * t
		raw[i] = blended

	var loop_samples: int = sample_count - fade_samples
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(loop_samples * 2)
	for i: int in range(loop_samples):
		var sample_f: float = clampf(raw[i], -0.95, 0.95)
		var sample_i: int = int(round(sample_f * 32767.0))
		pcm.encode_s16(i * 2, sample_i)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = WIND_SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = loop_samples
	wav.data = pcm
	return wav


static func _gain_to_db(gain_01: float) -> float:
	if not is_finite(gain_01) or gain_01 <= 0.0001:
		return SILENT_DB
	return clampf(linear_to_db(clampf(gain_01, 0.0001, 1.0)), SILENT_DB, 6.0)
