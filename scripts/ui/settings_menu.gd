class_name SettingsMenu
extends Control

## Settings overlay for Abyssal Vale.
## Persists graphics, camera, control, and audio preferences to user://settings.cfg
## using ConfigFile and emits settings_changed(cfg) on any live or saved update.

signal settings_changed(cfg: Dictionary)
signal closed()

const SETTINGS_PATH: String = "user://settings.cfg"
const SECTION_GRAPHICS: String = "graphics"
const SECTION_CONTROLS: String = "controls"
const SECTION_AUDIO: String = "audio"

const FOV_MIN: float = 60.0
const FOV_MAX: float = 95.0
const SENS_MIN: float = 0.0005
const SENS_MAX: float = 0.0080
const DEFAULT_SENS: float = 0.0024

const DEFAULT_SETTINGS: Dictionary = {
	"graphics_preset": "high",
	"sdfgi_enabled": false,
	"fov": 72.0,
	"mouse_sensitivity": DEFAULT_SENS,
	"master_volume": 0.85,
	"music_volume": 0.65,
	"sfx_volume": 0.85,
	"invert_y": false,
}

# Shared Abyssal Vale dark-slate + amber/cyan anime-fantasy palette
const COL_SCRIM: Color = Color(0.016, 0.024, 0.042, 0.78)
const COL_PANEL: Color = Color(0.055, 0.076, 0.112, 0.96)
const COL_PANEL_INNER: Color = Color(0.036, 0.051, 0.078, 0.92)
const COL_BORDER: Color = Color(0.24, 0.34, 0.48, 0.80)
const COL_CYAN: Color = Color(0.30, 0.84, 0.96, 1.0)
const COL_CYAN_SOFT: Color = Color(0.14, 0.32, 0.42, 0.85)
const COL_AMBER: Color = Color(0.95, 0.69, 0.28, 1.0)
const COL_AMBER_SOFT: Color = Color(0.36, 0.24, 0.10, 0.90)
const COL_TEXT: Color = Color(0.94, 0.96, 0.99, 1.0)
const COL_MUTED: Color = Color(0.62, 0.71, 0.82, 1.0)
const COL_SUCCESS: Color = Color(0.34, 0.86, 0.60, 1.0)

@export var settings_path: String = SETTINGS_PATH
@export var load_on_ready: bool = true

var _cfg: Dictionary = DEFAULT_SETTINGS.duplicate(true)
var _built: bool = false
var _syncing_ui: bool = false

var _btn_low: Button = null
var _btn_med: Button = null
var _btn_high: Button = null
var _chk_sdfgi: CheckButton = null
var _lbl_sdfgi_hint: Label = null
var _lbl_fog_hint: Label = null

var _slider_fov: HSlider = null
var _lbl_fov_val: Label = null
var _slider_sens: HSlider = null
var _lbl_sens_val: Label = null
var _chk_invert_y: CheckButton = null

var _slider_master: HSlider = null
var _lbl_master_val: Label = null
var _slider_music: HSlider = null
var _lbl_music_val: Label = null
var _slider_sfx: HSlider = null
var _lbl_sfx_val: Label = null

var _lbl_status: Label = null
var _preset_active_style: StyleBoxFlat = null
var _preset_idle_style: StyleBoxFlat = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	if load_on_ready:
		load_settings()
		apply_to_audio()
	else:
		_sync_controls_from_cfg()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause"):
		close_menu()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.physical_keycode == KEY_ESCAPE:
			close_menu()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

func open_menu() -> void:
	_build_ui()
	load_settings()
	visible = true
	if _lbl_status != null:
		_lbl_status.text = ""
	move_to_front()


func close_menu() -> void:
	visible = false
	closed.emit()


func get_settings() -> Dictionary:
	return _cfg.duplicate(true)


func load_settings() -> Dictionary:
	var raw: Dictionary = DEFAULT_SETTINGS.duplicate(true)
	var file := ConfigFile.new()
	var err: Error = file.load(settings_path)
	if err == OK:
		raw["graphics_preset"] = file.get_value(SECTION_GRAPHICS, "preset", DEFAULT_SETTINGS["graphics_preset"])
		raw["sdfgi_enabled"] = file.get_value(SECTION_GRAPHICS, "sdfgi_enabled", DEFAULT_SETTINGS["sdfgi_enabled"])
		raw["fov"] = file.get_value(SECTION_CONTROLS, "fov", DEFAULT_SETTINGS["fov"])
		raw["mouse_sensitivity"] = file.get_value(
			SECTION_CONTROLS, "mouse_sensitivity", DEFAULT_SETTINGS["mouse_sensitivity"]
		)
		raw["invert_y"] = file.get_value(SECTION_CONTROLS, "invert_y", DEFAULT_SETTINGS["invert_y"])
		raw["master_volume"] = file.get_value(SECTION_AUDIO, "master_volume", DEFAULT_SETTINGS["master_volume"])
		raw["music_volume"] = file.get_value(SECTION_AUDIO, "music_volume", DEFAULT_SETTINGS["music_volume"])
		raw["sfx_volume"] = file.get_value(SECTION_AUDIO, "sfx_volume", DEFAULT_SETTINGS["sfx_volume"])

	_cfg = sanitize_settings(raw)
	_sync_controls_from_cfg()
	return _cfg.duplicate(true)


func save_settings() -> Error:
	var file := ConfigFile.new()
	file.set_value(SECTION_GRAPHICS, "preset", str(_cfg["graphics_preset"]))
	file.set_value(SECTION_GRAPHICS, "sdfgi_enabled", bool(_cfg["sdfgi_enabled"]))
	file.set_value(SECTION_CONTROLS, "fov", float(_cfg["fov"]))
	file.set_value(SECTION_CONTROLS, "mouse_sensitivity", float(_cfg["mouse_sensitivity"]))
	file.set_value(SECTION_CONTROLS, "invert_y", bool(_cfg["invert_y"]))
	file.set_value(SECTION_AUDIO, "master_volume", float(_cfg["master_volume"]))
	file.set_value(SECTION_AUDIO, "music_volume", float(_cfg["music_volume"]))
	file.set_value(SECTION_AUDIO, "sfx_volume", float(_cfg["sfx_volume"]))
	return file.save(settings_path)


func apply_settings_dict(new_cfg: Dictionary, persist: bool = true) -> Dictionary:
	var merged: Dictionary = _cfg.duplicate(true)
	for k: Variant in new_cfg.keys():
		merged[str(k)] = new_cfg[k]
	_cfg = sanitize_settings(merged)
	_sync_controls_from_cfg()
	apply_to_audio()
	if persist:
		save_settings()
	var out: Dictionary = _cfg.duplicate(true)
	settings_changed.emit(out)
	return out


func reset_defaults() -> void:
	_play_ui_click()
	_cfg = DEFAULT_SETTINGS.duplicate(true)
	_sync_controls_from_cfg()
	apply_to_audio()
	if _lbl_status != null:
		_lbl_status.modulate = COL_CYAN
		_lbl_status.text = "Restored defaults — click Save & Apply to write to disk."
	settings_changed.emit(_cfg.duplicate(true))


func apply_to_audio() -> void:
	var m: float = clampf(float(_cfg.get("master_volume", 0.85)), 0.0, 1.0)
	var mu: float = clampf(float(_cfg.get("music_volume", 0.65)), 0.0, 1.0)
	var sx: float = clampf(float(_cfg.get("sfx_volume", 0.85)), 0.0, 1.0)

	var audio_node: Node = _get_audio_autoload()
	if audio_node != null and audio_node.has_method("set_volumes"):
		audio_node.call("set_volumes", m, mu, sx)
		return

	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, m <= 0.001)
		AudioServer.set_bus_volume_db(master_idx, _linear_to_safe_db(m))


func apply_to_environment(sub_env: Node) -> void:
	if sub_env == null or not is_instance_valid(sub_env):
		return
	var preset: String = str(_cfg.get("graphics_preset", "high"))
	var sdfgi: bool = bool(_cfg.get("sdfgi_enabled", false)) and preset == "high"
	if sub_env.has_method("set_graphics_preset"):
		sub_env.call("set_graphics_preset", preset, sdfgi)


func apply_to_player(player: Node) -> void:
	if player == null or not is_instance_valid(player):
		return
	if "base_fov_deg" in player:
		player.set("base_fov_deg", float(_cfg.get("fov", 72.0)))
	if "mouse_sensitivity" in player:
		player.set("mouse_sensitivity", float(_cfg.get("mouse_sensitivity", DEFAULT_SENS)))
	var inv_y: bool = bool(_cfg.get("invert_y", false))
	if "invert_y" in player:
		player.set("invert_y", inv_y)
	player.set_meta("invert_y", inv_y)


static func sanitize_settings(raw: Dictionary) -> Dictionary:
	var preset: String = str(raw.get("graphics_preset", "high")).strip_edges().to_lower()
	if preset != "low" and preset != "medium" and preset != "high":
		preset = "high"
	var sdfgi: bool = bool(raw.get("sdfgi_enabled", false)) and preset == "high"

	var fov_v: float = float(raw.get("fov", 72.0))
	if not is_finite(fov_v):
		fov_v = 72.0
	fov_v = clampf(fov_v, FOV_MIN, FOV_MAX)

	var sens_v: float = float(raw.get("mouse_sensitivity", DEFAULT_SENS))
	if not is_finite(sens_v):
		sens_v = DEFAULT_SENS
	sens_v = clampf(sens_v, SENS_MIN, SENS_MAX)

	var master_v: float = float(raw.get("master_volume", 0.85))
	if not is_finite(master_v):
		master_v = 0.85
	var music_v: float = float(raw.get("music_volume", 0.65))
	if not is_finite(music_v):
		music_v = 0.65
	var sfx_v: float = float(raw.get("sfx_volume", 0.85))
	if not is_finite(sfx_v):
		sfx_v = 0.85

	return {
		"graphics_preset": preset,
		"sdfgi_enabled": sdfgi,
		"fov": fov_v,
		"mouse_sensitivity": sens_v,
		"master_volume": clampf(master_v, 0.0, 1.0),
		"music_volume": clampf(music_v, 0.0, 1.0),
		"sfx_volume": clampf(sfx_v, 0.0, 1.0),
		"invert_y": bool(raw.get("invert_y", false)),
	}


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	if _built:
		return
	_built = true

	_preset_active_style = _make_box(COL_CYAN_SOFT, COL_CYAN, 2, 7)
	_preset_idle_style = _make_box(Color(0.06, 0.09, 0.13, 0.90), COL_BORDER, 1, 7)

	var scrim := ColorRect.new()
	scrim.name = "Scrim"
	scrim.color = COL_SCRIM
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.name = "SettingsCard"
	panel.custom_minimum_size = Vector2(580.0, 0.0)
	panel.add_theme_stylebox_override("panel", _make_box(COL_PANEL, COL_BORDER, 2, 12, 26, 22))
	center.add_child(panel)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 14)
	panel.add_child(root_col)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	root_col.add_child(hdr)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	hdr.add_child(title_box)

	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", COL_AMBER)
	title_box.add_child(title)

	var sub := Label.new()
	sub.text = "Saved automatically to user://settings.cfg"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", COL_MUTED)
	title_box.add_child(sub)

	var btn_x := _make_button("X", COL_PANEL_INNER, COL_BORDER, COL_MUTED, 36.0)
	btn_x.custom_minimum_size = Vector2(36.0, 34.0)
	btn_x.pressed.connect(func() -> void:
		_play_ui_click()
		close_menu()
	)
	hdr.add_child(btn_x)

	root_col.add_child(_make_divider(COL_CYAN))

	# Section: Graphics
	var gfx_card := _make_section_card("GRAPHICS & FOG")
	var gfx_body: VBoxContainer = gfx_card.get_node("Body") as VBoxContainer
	root_col.add_child(gfx_card)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	gfx_body.add_child(preset_row)

	var preset_lbl := Label.new()
	preset_lbl.text = "Quality Preset"
	preset_lbl.custom_minimum_size = Vector2(148.0, 0.0)
	preset_lbl.add_theme_color_override("font_color", COL_TEXT)
	preset_lbl.add_theme_font_size_override("font_size", 14)
	preset_row.add_child(preset_lbl)

	_btn_low = _make_preset_button("Low", "low")
	_btn_med = _make_preset_button("Medium", "medium")
	_btn_high = _make_preset_button("High", "high")
	preset_row.add_child(_btn_low)
	preset_row.add_child(_btn_med)
	preset_row.add_child(_btn_high)

	_lbl_fog_hint = Label.new()
	_lbl_fog_hint.add_theme_font_size_override("font_size", 12)
	_lbl_fog_hint.add_theme_color_override("font_color", COL_MUTED)
	gfx_body.add_child(_lbl_fog_hint)

	var sdfgi_row := HBoxContainer.new()
	sdfgi_row.add_theme_constant_override("separation", 10)
	gfx_body.add_child(sdfgi_row)

	_chk_sdfgi = CheckButton.new()
	_chk_sdfgi.text = "Enable SDFGI Bounce Lighting (High only)"
	_chk_sdfgi.add_theme_color_override("font_color", COL_TEXT)
	_chk_sdfgi.add_theme_font_size_override("font_size", 14)
	_chk_sdfgi.toggled.connect(_on_sdfgi_toggled)
	sdfgi_row.add_child(_chk_sdfgi)

	_lbl_sdfgi_hint = Label.new()
	_lbl_sdfgi_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_sdfgi_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_sdfgi_hint.add_theme_font_size_override("font_size", 11)
	_lbl_sdfgi_hint.add_theme_color_override("font_color", COL_AMBER)
	sdfgi_row.add_child(_lbl_sdfgi_hint)

	# Section: Controls
	var ctrl_card := _make_section_card("CAMERA & CONTROLS")
	var ctrl_body: VBoxContainer = ctrl_card.get_node("Body") as VBoxContainer
	root_col.add_child(ctrl_card)

	var fov_pair: Dictionary = _make_slider_row("Field of View", FOV_MIN, FOV_MAX, 1.0, float(_cfg["fov"]))
	ctrl_body.add_child(fov_pair["row"] as Control)
	_slider_fov = fov_pair["slider"] as HSlider
	_lbl_fov_val = fov_pair["value_label"] as Label
	_slider_fov.value_changed.connect(_on_fov_changed)

	var sens_pair: Dictionary = _make_slider_row(
		"Mouse Sensitivity", SENS_MIN, SENS_MAX, 0.0001, float(_cfg["mouse_sensitivity"])
	)
	ctrl_body.add_child(sens_pair["row"] as Control)
	_slider_sens = sens_pair["slider"] as HSlider
	_lbl_sens_val = sens_pair["value_label"] as Label
	_slider_sens.value_changed.connect(_on_sens_changed)

	_chk_invert_y = CheckButton.new()
	_chk_invert_y.text = "Invert Camera Y Axis"
	_chk_invert_y.add_theme_color_override("font_color", COL_TEXT)
	_chk_invert_y.add_theme_font_size_override("font_size", 14)
	_chk_invert_y.toggled.connect(_on_invert_y_toggled)
	ctrl_body.add_child(_chk_invert_y)

	# Section: Audio
	var aud_card := _make_section_card("AUDIO MIX")
	var aud_body: VBoxContainer = aud_card.get_node("Body") as VBoxContainer
	root_col.add_child(aud_card)

	var m_pair: Dictionary = _make_slider_row("Master Volume", 0.0, 1.0, 0.01, float(_cfg["master_volume"]))
	aud_body.add_child(m_pair["row"] as Control)
	_slider_master = m_pair["slider"] as HSlider
	_lbl_master_val = m_pair["value_label"] as Label
	_slider_master.value_changed.connect(_on_volume_changed)

	var mu_pair: Dictionary = _make_slider_row("Music Volume", 0.0, 1.0, 0.01, float(_cfg["music_volume"]))
	aud_body.add_child(mu_pair["row"] as Control)
	_slider_music = mu_pair["slider"] as HSlider
	_lbl_music_val = mu_pair["value_label"] as Label
	_slider_music.value_changed.connect(_on_volume_changed)

	var s_pair: Dictionary = _make_slider_row("SFX Volume", 0.0, 1.0, 0.01, float(_cfg["sfx_volume"]))
	aud_body.add_child(s_pair["row"] as Control)
	_slider_sfx = s_pair["slider"] as HSlider
	_lbl_sfx_val = s_pair["value_label"] as Label
	_slider_sfx.value_changed.connect(_on_volume_changed)

	# Status feedback
	_lbl_status = Label.new()
	_lbl_status.text = ""
	_lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_status.add_theme_font_size_override("font_size", 12)
	_lbl_status.add_theme_color_override("font_color", COL_SUCCESS)
	root_col.add_child(_lbl_status)

	# Footer Buttons
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	root_col.add_child(footer)

	var btn_reset := _make_button("Reset Defaults", Color(0.08, 0.11, 0.16, 0.92), COL_BORDER, COL_MUTED, 140.0)
	btn_reset.pressed.connect(reset_defaults)
	footer.add_child(btn_reset)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	var btn_back := _make_button("Back", Color(0.08, 0.11, 0.16, 0.95), COL_BORDER, COL_TEXT, 108.0)
	btn_back.pressed.connect(func() -> void:
		_play_ui_click()
		close_menu()
	)
	footer.add_child(btn_back)

	var btn_save := _make_button("Save & Apply", COL_AMBER_SOFT, COL_AMBER, COL_AMBER, 152.0)
	btn_save.pressed.connect(_on_save_pressed)
	footer.add_child(btn_save)


func _make_section_card(heading: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_box(COL_PANEL_INNER, Color(0.18, 0.26, 0.37, 0.68), 1, 9, 14, 11))
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 8)
	card.add_child(body)

	var lbl := Label.new()
	lbl.text = heading
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", COL_CYAN)
	body.add_child(lbl)
	return card


func _make_preset_button(label_text: String, preset_id: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 34.0)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_stylebox_override("normal", _preset_idle_style)
	btn.add_theme_stylebox_override("hover", _make_box(Color(0.11, 0.18, 0.26, 0.96), COL_CYAN, 1, 7))
	btn.add_theme_stylebox_override("pressed", _preset_active_style)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.pressed.connect(func() -> void:
		_on_preset_selected(preset_id)
	)
	return btn


func _make_slider_row(
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float,
	initial_v: float
) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(148.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", COL_TEXT)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = initial_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(180.0, 22.0)
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(88.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.add_theme_color_override("font_color", COL_AMBER)
	row.add_child(val_lbl)

	return {"row": row, "slider": slider, "value_label": val_lbl}


func _sync_controls_from_cfg() -> void:
	if not _built:
		return
	_syncing_ui = true

	var preset: String = str(_cfg.get("graphics_preset", "high"))
	_apply_preset_btn_visual(_btn_low, preset == "low")
	_apply_preset_btn_visual(_btn_med, preset == "medium")
	_apply_preset_btn_visual(_btn_high, preset == "high")

	if _lbl_fog_hint != null:
		match preset:
			"low":
				_lbl_fog_hint.text = "Volumetric Fog: Off • SSAO: Off • Max FPS for older GPUs"
			"medium":
				_lbl_fog_hint.text = "Volumetric Fog: Balanced • SSAO: On • Crisp subterranean haze"
			_:
				_lbl_fog_hint.text = "Volumetric Fog: Full Forward+ • SSAO: On • Deep cavern light shafts"

	if _chk_sdfgi != null:
		var high_active: bool = preset == "high"
		_chk_sdfgi.disabled = not high_active
		_chk_sdfgi.button_pressed = bool(_cfg.get("sdfgi_enabled", false)) and high_active
	if _lbl_sdfgi_hint != null:
		_lbl_sdfgi_hint.text = "GPU heavy" if preset == "high" else "High only"

	var fov_v: float = float(_cfg.get("fov", 72.0))
	if _slider_fov != null:
		_slider_fov.value = fov_v
	if _lbl_fov_val != null:
		_lbl_fov_val.text = "%d°" % int(round(fov_v))

	var sens_v: float = float(_cfg.get("mouse_sensitivity", DEFAULT_SENS))
	if _slider_sens != null:
		_slider_sens.value = sens_v
	if _lbl_sens_val != null:
		var mult: float = sens_v / DEFAULT_SENS
		_lbl_sens_val.text = "%.2f×" % mult

	if _chk_invert_y != null:
		_chk_invert_y.button_pressed = bool(_cfg.get("invert_y", false))

	var m_v: float = float(_cfg.get("master_volume", 0.85))
	var mu_v: float = float(_cfg.get("music_volume", 0.65))
	var s_v: float = float(_cfg.get("sfx_volume", 0.85))
	if _slider_master != null:
		_slider_master.value = m_v
	if _lbl_master_val != null:
		_lbl_master_val.text = "%d%%" % int(round(m_v * 100.0))
	if _slider_music != null:
		_slider_music.value = mu_v
	if _lbl_music_val != null:
		_lbl_music_val.text = "%d%%" % int(round(mu_v * 100.0))
	if _slider_sfx != null:
		_slider_sfx.value = s_v
	if _lbl_sfx_val != null:
		_lbl_sfx_val.text = "%d%%" % int(round(s_v * 100.0))

	_syncing_ui = false


func _apply_preset_btn_visual(btn: Button, active: bool) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", _preset_active_style if active else _preset_idle_style)
	btn.add_theme_color_override("font_color", COL_CYAN if active else COL_TEXT)


# ---------------------------------------------------------------------------
# Signal handlers
# ---------------------------------------------------------------------------

func _on_preset_selected(preset_id: String) -> void:
	if _syncing_ui:
		return
	_play_ui_click()
	_cfg["graphics_preset"] = preset_id
	if preset_id != "high":
		_cfg["sdfgi_enabled"] = false
	_sync_controls_from_cfg()
	settings_changed.emit(_cfg.duplicate(true))


func _on_sdfgi_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	_play_ui_click()
	_cfg["sdfgi_enabled"] = pressed and str(_cfg.get("graphics_preset", "high")) == "high"
	_sync_controls_from_cfg()
	settings_changed.emit(_cfg.duplicate(true))


func _on_fov_changed(val: float) -> void:
	if _syncing_ui:
		return
	_cfg["fov"] = clampf(val, FOV_MIN, FOV_MAX)
	if _lbl_fov_val != null:
		_lbl_fov_val.text = "%d°" % int(round(float(_cfg["fov"])))
	settings_changed.emit(_cfg.duplicate(true))


func _on_sens_changed(val: float) -> void:
	if _syncing_ui:
		return
	_cfg["mouse_sensitivity"] = clampf(val, SENS_MIN, SENS_MAX)
	if _lbl_sens_val != null:
		_lbl_sens_val.text = "%.2f×" % (float(_cfg["mouse_sensitivity"]) / DEFAULT_SENS)
	settings_changed.emit(_cfg.duplicate(true))


func _on_invert_y_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	_play_ui_click()
	_cfg["invert_y"] = pressed
	settings_changed.emit(_cfg.duplicate(true))


func _on_volume_changed(_val: float) -> void:
	if _syncing_ui:
		return
	if _slider_master != null:
		_cfg["master_volume"] = clampf(_slider_master.value, 0.0, 1.0)
	if _slider_music != null:
		_cfg["music_volume"] = clampf(_slider_music.value, 0.0, 1.0)
	if _slider_sfx != null:
		_cfg["sfx_volume"] = clampf(_slider_sfx.value, 0.0, 1.0)
	_sync_controls_from_cfg()
	apply_to_audio()
	settings_changed.emit(_cfg.duplicate(true))


func _on_save_pressed() -> void:
	_play_ui_click()
	apply_to_audio()
	var err: Error = save_settings()
	if err == OK:
		if _lbl_status != null:
			_lbl_status.modulate = COL_SUCCESS
			_lbl_status.text = "Settings saved."
		settings_changed.emit(_cfg.duplicate(true))
	else:
		if _lbl_status != null:
			_lbl_status.modulate = Color(0.95, 0.40, 0.45, 1.0)
			_lbl_status.text = "Failed to save settings (error %d)." % err


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _get_audio_autoload() -> Node:
	if not is_inside_tree():
		return null
	var root: Window = get_tree().root
	if root == null:
		return null
	var a: Node = root.get_node_or_null("Audio")
	if a != null:
		return a
	return root.get_node_or_null("AudioManager")


func _play_ui_click() -> void:
	var a: Node = _get_audio_autoload()
	if a != null and a.has_method("play_ui_click"):
		a.call("play_ui_click")


static func _linear_to_safe_db(linear: float) -> float:
	if linear <= 0.001:
		return -80.0
	return clampf(linear_to_db(linear), -80.0, 0.0)


static func _make_box(
	bg: Color,
	border: Color,
	border_w: int = 1,
	radius: int = 8,
	pad_x: int = 10,
	pad_y: int = 8
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_x)
	sb.content_margin_right = float(pad_x)
	sb.content_margin_top = float(pad_y)
	sb.content_margin_bottom = float(pad_y)
	return sb


static func _make_divider(accent: Color) -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0.0, 2.0)
	line.color = Color(accent.r, accent.g, accent.b, 0.45)
	return line


static func _make_button(
	text: String,
	bg: Color,
	border: Color,
	font_col: Color,
	min_w: float
) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(min_w, 38.0)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", COL_TEXT)
	btn.add_theme_stylebox_override("normal", _make_box(bg, border, 1, 8, 12, 6))
	btn.add_theme_stylebox_override(
		"hover",
		_make_box(bg.lightened(0.14), border.lightened(0.22), 2, 8, 12, 6)
	)
	btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.10), border, 2, 8, 12, 6))
	return btn
