class_name PauseMenu
extends CanvasLayer

## Esc-toggled pause modal for Abyssal Vale.
## Provides Resume, Save World, Settings, Controls Cheat-Sheet (no abilities/mana),
## Copy Host Info (when hosting), Leave to Title, and Quit.

signal resumed()
signal save_requested()
signal settings_changed(cfg: Dictionary)
signal copy_host_info_requested(info_text: String)
signal leave_to_title_requested()
signal quit_requested()

const SettingsMenuScript := preload("res://scripts/ui/settings_menu.gd")

const COL_SCRIM: Color = Color(0.014, 0.020, 0.036, 0.72)
const COL_PANEL: Color = Color(0.052, 0.072, 0.108, 0.96)
const COL_PANEL_INNER: Color = Color(0.034, 0.049, 0.075, 0.92)
const COL_BORDER: Color = Color(0.24, 0.34, 0.48, 0.80)
const COL_CYAN: Color = Color(0.30, 0.84, 0.96, 1.0)
const COL_CYAN_SOFT: Color = Color(0.10, 0.25, 0.34, 0.92)
const COL_AMBER: Color = Color(0.95, 0.69, 0.28, 1.0)
const COL_AMBER_SOFT: Color = Color(0.32, 0.22, 0.09, 0.92)
const COL_DANGER: Color = Color(0.94, 0.38, 0.44, 1.0)
const COL_DANGER_SOFT: Color = Color(0.28, 0.09, 0.12, 0.92)
const COL_SUCCESS: Color = Color(0.34, 0.86, 0.60, 1.0)
const COL_TEXT: Color = Color(0.94, 0.96, 0.99, 1.0)
const COL_MUTED: Color = Color(0.62, 0.71, 0.82, 1.0)

const CONTROLS_ROWS: Array[Array] = [
	["W A S D", "Move"],
	["Shift", "Sprint"],
	["Space", "Jump  /  Hold in air to Glide"],
	["C", "Slide downhill / boost"],
	["Ctrl / Alt", "Dodge Roll (i-frames)"],
	["LMB", "Light Attack  /  Harvest resource"],
	["F", "Heavy Attack (high poise damage)"],
	["RMB", "Block  /  Timed Parry (staggers giants!)"],
	["E", "Interact  /  Forage  /  Summon Boss"],
	["B", "Build Hammer piece picker"],
	["Tab / I", "Inventory & Crafting"],
	["M", "World Map & Co-op Ping"],
	["1 – 8", "Hotbar quick slots"],
	["Esc", "Pause / Close menu"],
]

@export var esc_toggle_enabled: bool = true
@export var pause_tree_when_open: bool = true
@export var auto_scene_transition: bool = true
@export var title_scene_path: String = "res://scenes/boot.tscn"

var settings_menu: SettingsMenuScript = null

var _built: bool = false
var _is_open: bool = false
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _is_hosting: bool = false
var _host_port: int = Contracts.DEFAULT_PORT
var _host_has_password: bool = false
var _host_hint_override: String = ""
var _save_callback: Callable = Callable()

var _root_ctrl: Control = null
var _main_card: PanelContainer = null
var _controls_card: PanelContainer = null
var _btn_copy_host: Button = null
var _lbl_session_tag: Label = null
var _lbl_status: Label = null


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_root_ctrl.visible = false
	_sync_host_button()


func _unhandled_input(event: InputEvent) -> void:
	if not esc_toggle_enabled:
		return
	var is_pause_press: bool = event.is_action_pressed("pause")
	if not is_pause_press and event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.physical_keycode == KEY_ESCAPE:
			is_pause_press = true
	if not is_pause_press:
		return

	if _is_open:
		if settings_menu != null and settings_menu.visible:
			settings_menu.close_menu()
			get_viewport().set_input_as_handled()
			return
		if _controls_card != null and _controls_card.visible:
			_show_main_card()
			get_viewport().set_input_as_handled()
			return
		close_pause()
		get_viewport().set_input_as_handled()
	else:
		open_pause()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

func open_pause() -> void:
	_build_ui()
	if _is_open:
		return
	_is_open = true
	_detect_hosting_from_net()
	_sync_host_button()
	_show_main_card()
	if settings_menu != null:
		settings_menu.visible = false
	if _lbl_status != null:
		_lbl_status.text = ""
	if _root_ctrl != null:
		_root_ctrl.visible = true

	if _has_real_display():
		_prev_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if pause_tree_when_open and is_inside_tree() and not _is_online_multiplayer():
		get_tree().paused = true


func close_pause() -> void:
	if not _is_open:
		return
	_is_open = false
	if settings_menu != null:
		settings_menu.visible = false
	if _controls_card != null:
		_controls_card.visible = false
	if _root_ctrl != null:
		_root_ctrl.visible = false

	if pause_tree_when_open and is_inside_tree():
		get_tree().paused = false

	if _has_real_display():
		Input.mouse_mode = _prev_mouse_mode

	resumed.emit()


func toggle_pause() -> void:
	if _is_open:
		close_pause()
	else:
		open_pause()


func is_paused_open() -> bool:
	return _is_open


func set_host_info(
	is_hosting: bool,
	port: int = Contracts.DEFAULT_PORT,
	password_protected: bool = false,
	host_hint: String = ""
) -> void:
	_is_hosting = is_hosting
	_host_port = clampi(port, 1, 65535)
	_host_has_password = password_protected
	_host_hint_override = host_hint.strip_edges()
	_sync_host_button()


func set_save_callback(cb: Callable) -> void:
	_save_callback = cb


func set_status_message(msg: String, is_error: bool = false) -> void:
	if _lbl_status == null:
		return
	_lbl_status.add_theme_color_override("font_color", COL_DANGER if is_error else COL_SUCCESS)
	_lbl_status.text = msg


func get_host_info_string() -> String:
	var addr: String = _host_hint_override if not _host_hint_override.is_empty() else _detect_best_join_address()
	var pw_note: String = " (password required)" if _host_has_password else ""
	return "%s:%d%s" % [addr, _host_port, pw_note]


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	if _built:
		return
	_built = true

	_root_ctrl = Control.new()
	_root_ctrl.name = "PauseRoot"
	_root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root_ctrl)

	var scrim := ColorRect.new()
	scrim.name = "Scrim"
	scrim.color = COL_SCRIM
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_ctrl.add_child(scrim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ctrl.add_child(center)

	# Main pause card
	_main_card = PanelContainer.new()
	_main_card.name = "PauseCard"
	_main_card.custom_minimum_size = Vector2(400.0, 0.0)
	_main_card.add_theme_stylebox_override("panel", _make_box(COL_PANEL, COL_BORDER, 2, 12, 28, 24))
	center.add_child(_main_card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_main_card.add_child(col)

	var heading := Label.new()
	heading.text = "PAUSED"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 28)
	heading.add_theme_color_override("font_color", COL_AMBER)
	col.add_child(heading)

	_lbl_session_tag = Label.new()
	_lbl_session_tag.text = "SOLO EXPEDITION"
	_lbl_session_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_session_tag.add_theme_font_size_override("font_size", 11)
	_lbl_session_tag.add_theme_color_override("font_color", COL_CYAN)
	col.add_child(_lbl_session_tag)

	col.add_child(_make_divider(COL_CYAN))

	var btn_resume := _make_menu_button("Resume", COL_AMBER_SOFT, COL_AMBER, COL_AMBER)
	btn_resume.pressed.connect(func() -> void:
		_play_ui_click()
		close_pause()
	)
	col.add_child(btn_resume)

	var btn_save := _make_menu_button("Save World", Color(0.08, 0.13, 0.19, 0.94), COL_BORDER, COL_TEXT)
	btn_save.pressed.connect(_on_save_pressed)
	col.add_child(btn_save)

	var btn_settings := _make_menu_button("Settings", Color(0.08, 0.13, 0.19, 0.94), COL_BORDER, COL_TEXT)
	btn_settings.pressed.connect(_on_settings_pressed)
	col.add_child(btn_settings)

	var btn_controls := _make_menu_button("Controls Cheat-Sheet", Color(0.08, 0.13, 0.19, 0.94), COL_BORDER, COL_TEXT)
	btn_controls.pressed.connect(_on_controls_pressed)
	col.add_child(btn_controls)

	_btn_copy_host = _make_menu_button("Copy Host Info", COL_CYAN_SOFT, COL_CYAN, COL_CYAN)
	_btn_copy_host.pressed.connect(_on_copy_host_pressed)
	col.add_child(_btn_copy_host)

	col.add_child(_make_divider(COL_BORDER))

	var btn_title := _make_menu_button("Leave to Title", Color(0.11, 0.12, 0.16, 0.94), COL_BORDER, COL_TEXT)
	btn_title.pressed.connect(_on_leave_to_title_pressed)
	col.add_child(btn_title)

	var btn_quit := _make_menu_button("Quit Game", COL_DANGER_SOFT, COL_DANGER, COL_DANGER)
	btn_quit.pressed.connect(_on_quit_pressed)
	col.add_child(btn_quit)

	_lbl_status = Label.new()
	_lbl_status.text = ""
	_lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_status.add_theme_font_size_override("font_size", 12)
	_lbl_status.add_theme_color_override("font_color", COL_SUCCESS)
	col.add_child(_lbl_status)

	# Controls cheat-sheet card (explicitly no mana / no abilities!)
	_controls_card = _build_controls_card()
	_controls_card.visible = false
	center.add_child(_controls_card)

	# Embedded SettingsMenu
	settings_menu = SettingsMenuScript.new()
	settings_menu.name = "SettingsMenu"
	settings_menu.visible = false
	settings_menu.settings_changed.connect(func(cfg: Dictionary) -> void:
		settings_changed.emit(cfg)
	)
	settings_menu.closed.connect(_on_settings_closed)
	_root_ctrl.add_child(settings_menu)


func _build_controls_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "ControlsCard"
	card.custom_minimum_size = Vector2(540.0, 0.0)
	card.add_theme_stylebox_override("panel", _make_box(COL_PANEL, COL_BORDER, 2, 12, 26, 22))

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)

	var title := Label.new()
	title.text = "CONTROLS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", COL_AMBER)
	col.add_child(title)

	var note_box := PanelContainer.new()
	note_box.add_theme_stylebox_override("panel", _make_box(COL_CYAN_SOFT, COL_CYAN, 1, 8, 12, 7))
	var note := Label.new()
	note.text = "Pure Survival Action — No Mana, No Active Abilities, No Cooldowns.\nMaster timing: Parries shatter giant poise. Gliding clears shockwaves."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", COL_TEXT)
	note_box.add_child(note)
	col.add_child(note_box)

	var grid_card := PanelContainer.new()
	grid_card.add_theme_stylebox_override("panel", _make_box(COL_PANEL_INNER, Color(0.18, 0.26, 0.37, 0.68), 1, 9, 14, 10))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	grid_card.add_child(grid)

	for pair: Array in CONTROLS_ROWS:
		var key_lbl := Label.new()
		key_lbl.text = str(pair[0])
		key_lbl.custom_minimum_size = Vector2(126.0, 0.0)
		key_lbl.add_theme_font_size_override("font_size", 13)
		key_lbl.add_theme_color_override("font_color", COL_AMBER)
		grid.add_child(key_lbl)

		var act_lbl := Label.new()
		act_lbl.text = str(pair[1])
		act_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_lbl.add_theme_font_size_override("font_size", 13)
		act_lbl.add_theme_color_override("font_color", COL_TEXT)
		grid.add_child(act_lbl)

	col.add_child(grid_card)

	var btn_back := _make_menu_button("Back to Pause", Color(0.08, 0.13, 0.19, 0.95), COL_BORDER, COL_TEXT)
	btn_back.pressed.connect(func() -> void:
		_play_ui_click()
		_show_main_card()
	)
	col.add_child(btn_back)
	return card


func _show_main_card() -> void:
	if _main_card != null:
		_main_card.visible = true
	if _controls_card != null:
		_controls_card.visible = false


func _sync_host_button() -> void:
	if _btn_copy_host != null:
		_btn_copy_host.visible = _is_hosting
	if _lbl_session_tag != null:
		if _is_hosting:
			_lbl_session_tag.text = "HOSTING CO-OP  •  PORT %d" % _host_port
		elif _is_online_multiplayer():
			_lbl_session_tag.text = "CO-OP CLIENT  •  WORLD DOES NOT PAUSE"
		else:
			_lbl_session_tag.text = "SOLO EXPEDITION"


# ---------------------------------------------------------------------------
# Button handlers
# ---------------------------------------------------------------------------

func _on_save_pressed() -> void:
	_play_ui_click()
	save_requested.emit()
	if _save_callback.is_valid():
		var res: Variant = _save_callback.call()
		if typeof(res) == TYPE_INT and int(res) == OK:
			set_status_message("World & character saved.", false)
		elif typeof(res) == TYPE_BOOL and bool(res):
			set_status_message("World & character saved.", false)
		elif res == null:
			set_status_message("Save triggered.", false)
		else:
			set_status_message("Save failed (%s)." % str(res), true)
	else:
		set_status_message("Save requested.", false)


func _on_settings_pressed() -> void:
	_play_ui_click()
	if _main_card != null:
		_main_card.visible = false
	if _controls_card != null:
		_controls_card.visible = false
	if settings_menu != null:
		settings_menu.open_menu()


func _on_settings_closed() -> void:
	if _is_open:
		_show_main_card()


func _on_controls_pressed() -> void:
	_play_ui_click()
	if _main_card != null:
		_main_card.visible = false
	if _controls_card != null:
		_controls_card.visible = true


func _on_copy_host_pressed() -> void:
	_play_ui_click()
	var info_text: String = get_host_info_string()
	if _has_real_display():
		DisplayServer.clipboard_set(info_text)
	set_status_message("Copied: " + info_text, false)
	copy_host_info_requested.emit(info_text)


func _on_leave_to_title_pressed() -> void:
	_play_ui_click()
	_is_open = false
	if is_inside_tree():
		get_tree().paused = false
	if _has_real_display():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var net: Node = _get_autoload("NetManager")
	if net != null and net.has_method("leave_game"):
		net.call("leave_game", "Returned to title")

	leave_to_title_requested.emit()
	if auto_scene_transition and is_inside_tree() and ResourceLoader.exists(title_scene_path):
		get_tree().change_scene_to_file(title_scene_path)


func _on_quit_pressed() -> void:
	_play_ui_click()
	if is_inside_tree():
		get_tree().paused = false
	quit_requested.emit()
	if auto_scene_transition and is_inside_tree():
		get_tree().quit()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _detect_hosting_from_net() -> void:
	var net: Node = _get_autoload("NetManager")
	if net == null:
		return
	var online: bool = bool(net.call("is_online")) if net.has_method("is_online") else false
	var hosting: bool = bool(net.call("is_host")) if net.has_method("is_host") else false
	if online and hosting:
		_is_hosting = true
		if net.has_meta("session_config"):
			var cfg_v: Variant = net.get_meta("session_config")
			if cfg_v is Dictionary:
				var cfg: Dictionary = cfg_v as Dictionary
				_host_port = clampi(int(cfg.get("port", _host_port)), 1, 65535)
				_host_has_password = not str(cfg.get("password", "")).is_empty()


func _is_online_multiplayer() -> bool:
	var net: Node = _get_autoload("NetManager")
	if net != null and net.has_method("is_online"):
		return bool(net.call("is_online"))
	return false


func _get_autoload(node_name: String) -> Node:
	if not is_inside_tree():
		return null
	var root: Window = get_tree().root
	if root == null:
		return null
	return root.get_node_or_null(node_name)


func _play_ui_click() -> void:
	var a: Node = _get_autoload("Audio")
	if a == null:
		a = _get_autoload("AudioManager")
	if a != null and a.has_method("play_ui_click"):
		a.call("play_ui_click")


static func _detect_best_join_address() -> String:
	var tailscale: String = ""
	var lan: String = ""
	for raw_addr: String in IP.get_local_addresses():
		if raw_addr.contains(":") or raw_addr.begins_with("127.") or raw_addr.begins_with("169.254."):
			continue
		var parts: PackedStringArray = raw_addr.split(".")
		if parts.size() != 4:
			continue
		var a: int = int(parts[0])
		var b: int = int(parts[1])
		if a == 100 and b >= 64 and b <= 127:
			tailscale = raw_addr
			break
		if lan.is_empty() and (a == 192 and b == 168 or a == 10 or (a == 172 and b >= 16 and b <= 31)):
			lan = raw_addr
	if not tailscale.is_empty():
		return tailscale
	if not lan.is_empty():
		return lan
	return "127.0.0.1"


static func _has_real_display() -> bool:
	return DisplayServer.get_name() != "headless"


static func _make_box(
	bg: Color,
	border: Color,
	border_w: int = 1,
	radius: int = 8,
	pad_x: int = 12,
	pad_y: int = 9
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


static func _make_menu_button(
	text: String,
	bg: Color,
	border: Color,
	font_col: Color
) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0.0, 42.0)
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", COL_TEXT)
	btn.add_theme_stylebox_override("normal", _make_box(bg, border, 1, 8, 14, 7))
	btn.add_theme_stylebox_override(
		"hover",
		_make_box(bg.lightened(0.14), border.lightened(0.24), 2, 8, 14, 7)
	)
	btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.10), border, 2, 8, 14, 7))
	return btn
