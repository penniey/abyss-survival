class_name TitleMenu
extends Control

## Animated title & launch screen for Abyssal Vale (root of scenes/boot.tscn).
## Supports Play Solo, Host Co-op World, and Join Friend flows using /root/Saves,
## /root/NetManager, optional /root/Audio, and PlayerRig.COOP_DYE_PALETTES.

signal start_game_requested(config: Dictionary)

const SettingsMenuScript := preload("res://scripts/ui/settings_menu.gd")
const PLAYER_RIG_PATH: String = "res://scripts/player/player_rig.gd"
const BACKDROP_PATH: String = "res://assets/textures/arena/sky_terraced.png"
const ITEM_ICONS_PATH: String = "res://scripts/ui/item_icons.gd"
const UI_TEX_DIR: String = "res://assets/textures/ui/"

const COL_BASE_BG: Color = Color(0.025, 0.036, 0.058, 1.0)
const COL_PANEL: Color = Color(0.048, 0.068, 0.104, 0.90)
const COL_PANEL_INNER: Color = Color(0.031, 0.046, 0.072, 0.88)
const COL_BORDER: Color = Color(0.76, 0.62, 0.34, 0.82)
const COL_GOLD_BRIGHT: Color = Color(0.99, 0.86, 0.48, 1.0)
const COL_INK_DARK: Color = Color(0.12, 0.08, 0.03, 1.0)
const COL_CYAN: Color = Color(0.30, 0.84, 0.96, 1.0)
const COL_CYAN_SOFT: Color = Color(0.09, 0.27, 0.36, 0.92)
const COL_AMBER: Color = Color(0.95, 0.69, 0.28, 1.0)
const COL_AMBER_SOFT: Color = Color(0.36, 0.24, 0.09, 0.94)
const COL_DANGER: Color = Color(0.94, 0.38, 0.44, 1.0)
const COL_DANGER_SOFT: Color = Color(0.28, 0.09, 0.12, 0.88)
const COL_SUCCESS: Color = Color(0.34, 0.86, 0.60, 1.0)
const COL_TEXT: Color = Color(0.96, 0.95, 0.90, 1.0)
const COL_MUTED: Color = Color(0.68, 0.74, 0.83, 1.0)

const MOTE_COUNT: int = 58
const MIST_BANDS: int = 4

@export var main_scene_path: String = "res://scenes/main.tscn"
@export var auto_start_network: bool = true
@export var auto_scene_transition: bool = true

var settings_menu: SettingsMenuScript = null

var _built: bool = false
var _active_tab: String = "solo" # "solo" | "host" | "join"
var _selected_world_name: String = ""
var _selected_char_name: String = ""
var _selected_dye_index: int = 0
var _is_new_world: bool = true
var _is_new_char: bool = true
var _pending_join_config: Dictionary = {}
var _is_joining: bool = false

var _anim_time: float = 0.0
var _motes: Array[Dictionary] = []
var _net_bound: Node = null
var _item_icons_script: Variant = null
var _item_icons_checked: bool = false
var _ui_tex_cache: Dictionary = {}

# Backdrop nodes
var _backdrop_tex: TextureRect = null
var _atmosphere_canvas: _AtmosphereCanvas = null

# Tab buttons
var _tab_solo_btn: Button = null
var _tab_host_btn: Button = null
var _tab_join_btn: Button = null

# Left column (World for solo/host, Connection for join)
var _world_section: VBoxContainer = null
var _world_list: ItemList = null
var _lbl_world_empty: Label = null
var _edit_world_name: LineEdit = null
var _edit_world_seed: LineEdit = null
var _host_section: PanelContainer = null
var _spin_host_port: SpinBox = null
var _spin_host_max: SpinBox = null
var _edit_host_pass: LineEdit = null
var _lbl_host_hint: Label = null

var _join_section: VBoxContainer = null
var _edit_join_ip: LineEdit = null
var _spin_join_port: SpinBox = null
var _edit_join_pass: LineEdit = null

# Right column (Shared Character & 8 Slime-Style Dye Palettes)
var _char_list: ItemList = null
var _lbl_char_empty: Label = null
var _edit_char_name: LineEdit = null
var _dye_buttons: Array[Button] = []
var _lbl_dye_name: Label = null
var _swatch_cloth: ColorRect = null
var _swatch_cream: ColorRect = null
var _swatch_leather: ColorRect = null
var _swatch_steel: ColorRect = null
var _crest_preview: _DyeCrestPreview = null

# Action & status bar
var _lbl_status: Label = null
var _btn_launch: Button = null
var _btn_cancel_join: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_init_motes()
	_build_ui()
	_bind_net_signals()
	refresh_lists()
	_set_tab("solo")
	_select_dye(0)


func _exit_tree() -> void:
	_unbind_net_signals()


func _process(delta: float) -> void:
	_anim_time += delta
	_step_backdrop(delta)
	if _is_joining and _lbl_status != null:
		var dots: String = ".".repeat(1 + (int(_anim_time * 2.5) % 3))
		_lbl_status.add_theme_color_override("font_color", COL_CYAN)
		_lbl_status.text = "Connecting to %s:%d%s" % [
			str(_pending_join_config.get("host_ip", "")),
			int(_pending_join_config.get("port", Contracts.DEFAULT_PORT)),
			dots,
		]


# ---------------------------------------------------------------------------
# Public API (for boot flow, integration, and headless tests)
# ---------------------------------------------------------------------------

func get_active_tab() -> String:
	return _active_tab


func set_active_tab(tab_id: String) -> void:
	_set_tab(tab_id)


func refresh_lists() -> void:
	var saves: Node = _get_autoload("Saves")
	var worlds: Array[String] = []
	var chars: Array[String] = []
	if saves != null:
		if saves.has_method("list_worlds"):
			var w_var: Variant = saves.call("list_worlds")
			if w_var is Array:
				for w: Variant in (w_var as Array):
					worlds.append(str(w))
		if saves.has_method("list_characters"):
			var c_var: Variant = saves.call("list_characters")
			if c_var is Array:
				for c: Variant in (c_var as Array):
					chars.append(str(c))

	if _world_list != null:
		_world_list.clear()
		for w_name: String in worlds:
			_world_list.add_item(w_name)
		if _lbl_world_empty != null:
			_lbl_world_empty.visible = worlds.is_empty()
		if worlds.is_empty():
			_is_new_world = true
			if _edit_world_name != null and _edit_world_name.text.strip_edges().is_empty():
				_edit_world_name.text = "Abyssal Reach"
			if _edit_world_seed != null and _edit_world_seed.text.strip_edges().is_empty():
				_edit_world_seed.text = str(42069)
		else:
			_world_list.select(0)
			_on_world_selected(0)

	if _char_list != null:
		_char_list.clear()
		for c_name: String in chars:
			_char_list.add_item(c_name)
		if _lbl_char_empty != null:
			_lbl_char_empty.visible = chars.is_empty()
		if chars.is_empty():
			_is_new_char = true
			if _edit_char_name != null and _edit_char_name.text.strip_edges().is_empty():
				_edit_char_name.text = "Wanderer"
		else:
			_char_list.select(0)
			_on_char_selected(0)

	_update_host_hint()


func build_session_config() -> Dictionary:
	var palettes: Array[Dictionary] = get_dye_palettes()
	var safe_idx: int = clampi(_selected_dye_index, 0, maxi(0, palettes.size() - 1))
	var pal: Dictionary = palettes[safe_idx] if not palettes.is_empty() else {
		"name": "Azure Vanguard",
		"cloth": Color(0.24, 0.44, 0.68, 1.0),
		"cream": Color(0.84, 0.80, 0.71, 1.0),
		"leather": Color(0.42, 0.28, 0.19, 1.0),
		"steel": Color(0.68, 0.74, 0.82, 1.0),
	}
	var dye_colors: Array[Color] = [
		pal.get("cloth", Color(0.24, 0.44, 0.68, 1.0)) as Color,
		pal.get("cream", Color(0.84, 0.80, 0.71, 1.0)) as Color,
		pal.get("leather", Color(0.42, 0.28, 0.19, 1.0)) as Color,
		pal.get("steel", Color(0.68, 0.74, 0.82, 1.0)) as Color,
	]

	var char_name: String = _edit_char_name.text.strip_edges() if _edit_char_name != null else ""
	if char_name.is_empty():
		char_name = _selected_char_name if not _selected_char_name.is_empty() else "Wanderer"

	var world_name: String = _edit_world_name.text.strip_edges() if _edit_world_name != null else ""
	if world_name.is_empty():
		world_name = _selected_world_name if not _selected_world_name.is_empty() else "Abyssal Reach"

	var seed_text: String = _edit_world_seed.text.strip_edges() if _edit_world_seed != null else ""
	var seed_val: int = _parse_seed(seed_text)

	var port_val: int = Contracts.DEFAULT_PORT
	var max_p: int = Contracts.MAX_PLAYERS
	var pass_val: String = ""
	var host_ip: String = ""

	if _active_tab == "host":
		port_val = int(_spin_host_port.value) if _spin_host_port != null else Contracts.DEFAULT_PORT
		max_p = int(_spin_host_max.value) if _spin_host_max != null else Contracts.MAX_PLAYERS
		pass_val = _edit_host_pass.text if _edit_host_pass != null else ""
	elif _active_tab == "join":
		host_ip = _edit_join_ip.text.strip_edges() if _edit_join_ip != null else ""
		port_val = int(_spin_join_port.value) if _spin_join_port != null else Contracts.DEFAULT_PORT
		pass_val = _edit_join_pass.text if _edit_join_pass != null else ""

	var player_info: Dictionary = {
		"name": char_name.left(32),
		"dye_index": safe_idx,
		"dye_colors": dye_colors,
	}

	return {
		"mode": _active_tab,
		"world_name": world_name,
		"world_seed": seed_val,
		"is_new_world": _is_new_world,
		"character_name": char_name.left(32),
		"is_new_character": _is_new_char,
		"dye_index": safe_idx,
		"dye_palette": pal.duplicate(true),
		"dye_colors": dye_colors,
		"port": clampi(port_val, 1, 65535),
		"max_players": clampi(max_p, 2, Contracts.MAX_PLAYERS),
		"password": pass_val,
		"host_ip": host_ip,
		"player_info": player_info,
	}


func launch_current_tab() -> bool:
	var cfg: Dictionary = build_session_config()
	var mode: String = str(cfg["mode"])

	if mode == "solo" or mode == "host":
		var w_name: String = str(cfg["world_name"]).strip_edges()
		if w_name.is_empty():
			_set_status("Please enter a World Name.", true)
			return false
	if str(cfg["character_name"]).strip_edges().is_empty():
		_set_status("Please enter a Character Name.", true)
		return false
	if mode == "join":
		var ip_str: String = str(cfg["host_ip"]).strip_edges()
		if ip_str.is_empty():
			_set_status("Enter your friend's LAN or Tailscale address.", true)
			return false

	_set_status("", false)
	_stash_session_config(cfg)

	if not auto_start_network:
		start_game_requested.emit(cfg)
		return true

	var net: Node = _get_autoload("NetManager")
	if net == null:
		start_game_requested.emit(cfg)
		_transition_to_main()
		return true

	var p_info: Dictionary = cfg["player_info"] as Dictionary
	match mode:
		"solo":
			var err_s: Error = int(net.call("start_singleplayer", p_info)) as Error
			if err_s != OK:
				_set_status("Failed to start solo session (err %d)." % err_s, true)
				return false
			start_game_requested.emit(cfg)
			_transition_to_main()
			return true

		"host":
			var err_h: Error = int(
				net.call(
					"host_game",
					int(cfg["port"]),
					int(cfg["max_players"]),
					str(cfg["password"]),
					p_info
				)
			) as Error
			if err_h != OK:
				var reason_h: String = str(net.get("last_error")) if "last_error" in net else ""
				_set_status(
					reason_h if not reason_h.is_empty() else "Failed to host on port %d." % int(cfg["port"]),
					true
				)
				return false
			start_game_requested.emit(cfg)
			_transition_to_main()
			return true

		"join":
			_is_joining = true
			_pending_join_config = cfg.duplicate(true)
			_sync_join_busy_ui()
			var err_j: Error = int(
				net.call(
					"join_game",
					str(cfg["host_ip"]),
					int(cfg["port"]),
					str(cfg["password"]),
					p_info
				)
			) as Error
			if err_j != OK:
				_is_joining = false
				_sync_join_busy_ui()
				var reason_j: String = str(net.get("last_error")) if "last_error" in net else ""
				_set_status(
					reason_j if not reason_j.is_empty() else "Could not initiate connection.",
					true
				)
				return false
			return true

	return false


func set_character_name(name_text: String) -> void:
	if _edit_char_name != null:
		_edit_char_name.text = name_text


func set_world_inputs(world_name: String, seed_text: String = "") -> void:
	if _edit_world_name != null:
		_edit_world_name.text = world_name
	if not seed_text.is_empty() and _edit_world_seed != null:
		_edit_world_seed.text = seed_text
	_is_new_world = true


func set_join_inputs(ip_text: String, port_val: int = Contracts.DEFAULT_PORT, password: String = "") -> void:
	if _edit_join_ip != null:
		_edit_join_ip.text = ip_text
	if _spin_join_port != null:
		_spin_join_port.value = float(clampi(port_val, 1, 65535))
	if _edit_join_pass != null:
		_edit_join_pass.text = password


func select_dye_palette(idx: int) -> void:
	_select_dye(idx)


static var _cached_dye_palettes: Array[Dictionary] = []


static func get_dye_palettes() -> Array[Dictionary]:
	if not _cached_dye_palettes.is_empty():
		return _cached_dye_palettes
	if ResourceLoader.exists(PLAYER_RIG_PATH):
		var res: Resource = ResourceLoader.load(PLAYER_RIG_PATH)
		if res is GDScript:
			var cmap: Dictionary = (res as GDScript).get_script_constant_map()
			if cmap.has("COOP_DYE_PALETTES") and cmap["COOP_DYE_PALETTES"] is Array:
				var out: Array[Dictionary] = []
				for entry: Variant in (cmap["COOP_DYE_PALETTES"] as Array):
					if entry is Dictionary:
						out.append((entry as Dictionary).duplicate(true))
				if not out.is_empty():
					_cached_dye_palettes = out
					return _cached_dye_palettes
	# Exact fallback mirror of PlayerRig.COOP_DYE_PALETTES
	_cached_dye_palettes = [
		{"name": "Azure Vanguard", "cloth": Color(0.24, 0.44, 0.68, 1.0), "cream": Color(0.84, 0.80, 0.71, 1.0), "leather": Color(0.42, 0.28, 0.19, 1.0), "steel": Color(0.68, 0.74, 0.82, 1.0)},
		{"name": "Sage Ranger", "cloth": Color(0.26, 0.56, 0.44, 1.0), "cream": Color(0.82, 0.79, 0.68, 1.0), "leather": Color(0.44, 0.31, 0.20, 1.0), "steel": Color(0.66, 0.73, 0.74, 1.0)},
		{"name": "Ochre Sunblade", "cloth": Color(0.72, 0.50, 0.24, 1.0), "cream": Color(0.86, 0.82, 0.72, 1.0), "leather": Color(0.38, 0.25, 0.17, 1.0), "steel": Color(0.76, 0.72, 0.62, 1.0)},
		{"name": "Plum Weaver", "cloth": Color(0.50, 0.32, 0.58, 1.0), "cream": Color(0.83, 0.78, 0.76, 1.0), "leather": Color(0.36, 0.24, 0.22, 1.0), "steel": Color(0.70, 0.71, 0.80, 1.0)},
		{"name": "Ember Smith", "cloth": Color(0.66, 0.32, 0.27, 1.0), "cream": Color(0.84, 0.77, 0.68, 1.0), "leather": Color(0.34, 0.23, 0.17, 1.0), "steel": Color(0.66, 0.69, 0.72, 1.0)},
		{"name": "Slate Warden", "cloth": Color(0.32, 0.42, 0.52, 1.0), "cream": Color(0.78, 0.80, 0.82, 1.0), "leather": Color(0.32, 0.26, 0.22, 1.0), "steel": Color(0.74, 0.78, 0.84, 1.0)},
		{"name": "Teal Scout", "cloth": Color(0.22, 0.54, 0.58, 1.0), "cream": Color(0.82, 0.83, 0.76, 1.0), "leather": Color(0.41, 0.29, 0.20, 1.0), "steel": Color(0.68, 0.76, 0.80, 1.0)},
		{"name": "Rose Duelist", "cloth": Color(0.64, 0.36, 0.46, 1.0), "cream": Color(0.86, 0.80, 0.74, 1.0), "leather": Color(0.39, 0.26, 0.21, 1.0), "steel": Color(0.75, 0.74, 0.78, 1.0)},
	]
	return _cached_dye_palettes


static func detect_lan_and_tailscale_addresses() -> Dictionary:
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
		elif lan.is_empty() and (a == 192 and b == 168 or a == 10 or (a == 172 and b >= 16 and b <= 31)):
			lan = raw_addr
	return {"tailscale": tailscale, "lan": lan}


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	if _built:
		return
	_built = true

	# Deep slate base fill (never default grey!)
	var bg := ColorRect.new()
	bg.name = "BaseBackdrop"
	bg.color = COL_BASE_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Painted Abyssal Vale cavern vista with subtle Ken Burns drift
	_backdrop_tex = TextureRect.new()
	_backdrop_tex.name = "PaintedBackdrop"
	_backdrop_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop_tex.modulate = Color(0.82, 0.88, 0.96, 0.92)
	_backdrop_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BACKDROP_PATH):
		_backdrop_tex.texture = ResourceLoader.load(BACKDROP_PATH) as Texture2D
	add_child(_backdrop_tex)

	# Live mist bands, rune sigil, floating dust & glow particles
	_atmosphere_canvas = _AtmosphereCanvas.new()
	_atmosphere_canvas.name = "AtmosphereFX"
	_atmosphere_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_atmosphere_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_atmosphere_canvas.set_motes(_motes)
	add_child(_atmosphere_canvas)

	# Main layout margin
	var margin := MarginContainer.new()
	margin.name = "ContentMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var main_col := VBoxContainer.new()
	main_col.add_theme_constant_override("separation", 18)
	margin.add_child(main_col)

	# Header Title Lockup
	main_col.add_child(_build_header())

	# Central Glass Launch Deck
	var deck_center := HBoxContainer.new()
	deck_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	deck_center.alignment = BoxContainer.ALIGNMENT_CENTER
	main_col.add_child(deck_center)

	var deck_panel := PanelContainer.new()
	deck_panel.name = "LaunchDeck"
	deck_panel.custom_minimum_size = Vector2(1010.0, 0.0)
	deck_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	deck_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_panel", 56.0, 34.0, 28.0, 24.0, Color.WHITE, COL_PANEL, COL_BORDER))
	deck_center.add_child(deck_panel)

	var deck_col := VBoxContainer.new()
	deck_col.add_theme_constant_override("separation", 13)
	deck_panel.add_child(deck_col)

	# Tab Bar + ornate divider
	deck_col.add_child(_build_tab_bar())
	deck_col.add_child(_make_divider())

	# 2-Column Body: World/Network | Character & Dye Palettes
	var body_split := HBoxContainer.new()
	body_split.add_theme_constant_override("separation", 20)
	deck_col.add_child(body_split)

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.05
	left_col.add_theme_constant_override("separation", 10)
	body_split.add_child(left_col)

	left_col.add_child(_build_world_section())
	left_col.add_child(_build_join_section())

	var vsep := ColorRect.new()
	vsep.custom_minimum_size = Vector2(1.0, 0.0)
	vsep.color = Color(0.76, 0.62, 0.34, 0.36)
	body_split.add_child(vsep)

	var right_col := _build_character_section()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	body_split.add_child(right_col)

	deck_col.add_child(_make_divider())

	# Status + Primary Launch Row
	deck_col.add_child(_build_action_row())

	# Footer utility bar
	main_col.add_child(_build_footer())

	# Embedded Settings Overlay
	settings_menu = SettingsMenuScript.new()
	settings_menu.name = "SettingsMenu"
	settings_menu.visible = false
	add_child(settings_menu)


func _build_header() -> Control:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 4)

	var kicker_row := HBoxContainer.new()
	kicker_row.alignment = BoxContainer.ALIGNMENT_CENTER
	kicker_row.add_theme_constant_override("separation", 12)
	box.add_child(kicker_row)

	kicker_row.add_child(_make_line_accent(88.0, COL_AMBER))
	var kicker := Label.new()
	kicker.text = "MELEE SURVIVAL CO-OP ACTION RPG"
	kicker.add_theme_font_size_override("font_size", 11)
	kicker.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	kicker_row.add_child(kicker)
	kicker_row.add_child(_make_line_accent(88.0, COL_AMBER))

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 14)
	box.add_child(title_row)

	var left_star := _make_ornament_tex("star", 26.0)
	if left_star != null:
		title_row.add_child(left_star)

	var title := Label.new()
	title.text = "ABYSSAL VALE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color(0.99, 0.94, 0.80, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.02, 0.04, 0.08, 0.94))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("shadow_outline_size", 10)
	title_row.add_child(title)

	var right_star := _make_ornament_tex("star", 26.0)
	if right_star != null:
		title_row.add_child(right_star)

	var div := _make_divider()
	div.custom_minimum_size = Vector2(560.0, 14.0)
	div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(div)

	var pills := HBoxContainer.new()
	pills.alignment = BoxContainer.ALIGNMENT_CENTER
	pills.add_theme_constant_override("separation", 10)
	pills.add_child(_make_pill("2–8 PLAYER CO-OP", COL_CYAN))
	pills.add_child(_make_pill("3 REGIONS · RUINS · SPORE JUNGLE · FROST PEAKS", COL_AMBER))
	pills.add_child(_make_pill("PURE MELEE • NO MANA", COL_SUCCESS))
	box.add_child(pills)
	return box


func _build_tab_bar() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_tab_solo_btn = _make_tab_button("Play Solo", "solo")
	_tab_host_btn = _make_tab_button("Host Co-op World", "host")
	_tab_join_btn = _make_tab_button("Join Friend", "join")
	row.add_child(_tab_solo_btn)
	row.add_child(_tab_host_btn)
	row.add_child(_tab_join_btn)
	return row


func _build_world_section() -> VBoxContainer:
	_world_section = VBoxContainer.new()
	_world_section.name = "WorldSection"
	_world_section.add_theme_constant_override("separation", 8)

	var hdr := Label.new()
	hdr.text = "WORLD"
	hdr.add_theme_font_size_override("font_size", 12)
	hdr.add_theme_color_override("font_color", COL_CYAN)
	_world_section.add_child(hdr)

	var list_card := PanelContainer.new()
	list_card.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 10.0, 10.0, Color.WHITE, COL_PANEL_INNER, COL_BORDER))
	_world_list = ItemList.new()
	_world_list.name = "WorldList"
	_world_list.custom_minimum_size = Vector2(0.0, 120.0)
	_world_list.add_theme_color_override("font_color", COL_TEXT)
	_world_list.add_theme_color_override("font_selected_color", COL_AMBER)
	_world_list.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_world_list.item_selected.connect(_on_world_selected)
	list_card.add_child(_world_list)
	_lbl_world_empty = Label.new()
	_lbl_world_empty.text = "No saved worlds yet\nEnter a name & seed below to forge one"
	_lbl_world_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_world_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_world_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_world_empty.add_theme_font_size_override("font_size", 12)
	_lbl_world_empty.add_theme_color_override("font_color", Color(0.55, 0.65, 0.78, 0.72))
	list_card.add_child(_lbl_world_empty)
	_world_section.add_child(list_card)

	var new_row := HBoxContainer.new()
	new_row.add_theme_constant_override("separation", 8)
	_world_section.add_child(new_row)

	var w_lbl := Label.new()
	w_lbl.text = "Name"
	w_lbl.custom_minimum_size = Vector2(48.0, 0.0)
	w_lbl.add_theme_color_override("font_color", COL_MUTED)
	w_lbl.add_theme_font_size_override("font_size", 13)
	new_row.add_child(w_lbl)

	_edit_world_name = _make_line_edit("Abyssal Reach")
	_edit_world_name.name = "WorldNameEdit"
	_edit_world_name.text_changed.connect(func(_t: String) -> void:
		_is_new_world = true
	)
	new_row.add_child(_edit_world_name)

	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	_world_section.add_child(seed_row)

	var s_lbl := Label.new()
	s_lbl.text = "Seed"
	s_lbl.custom_minimum_size = Vector2(48.0, 0.0)
	s_lbl.add_theme_color_override("font_color", COL_MUTED)
	s_lbl.add_theme_font_size_override("font_size", 13)
	seed_row.add_child(s_lbl)

	_edit_world_seed = _make_line_edit("42069")
	_edit_world_seed.name = "WorldSeedEdit"
	seed_row.add_child(_edit_world_seed)

	var btn_rand := _make_small_button("Random", COL_PANEL_INNER, COL_BORDER, COL_CYAN)
	btn_rand.pressed.connect(func() -> void:
		_play_ui_click()
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		_edit_world_seed.text = str(rng.randi_range(10000, 999999))
		_is_new_world = true
	)
	seed_row.add_child(btn_rand)

	# Host Co-op sub-panel
	_host_section = PanelContainer.new()
	_host_section.name = "HostSettings"
	_host_section.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 12.0, 10.0, Color(0.92, 0.98, 1.0, 0.95), COL_PANEL_INNER, COL_CYAN))
	var host_col := VBoxContainer.new()
	host_col.add_theme_constant_override("separation", 8)
	_host_section.add_child(host_col)

	var host_hdr := Label.new()
	host_hdr.text = "CO-OP SERVER SETTINGS"
	host_hdr.add_theme_font_size_override("font_size", 11)
	host_hdr.add_theme_color_override("font_color", COL_CYAN)
	host_col.add_child(host_hdr)

	var port_row := HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 10)
	host_col.add_child(port_row)

	var p_lbl := Label.new()
	p_lbl.text = "Port"
	p_lbl.add_theme_color_override("font_color", COL_MUTED)
	p_lbl.add_theme_font_size_override("font_size", 13)
	port_row.add_child(p_lbl)

	_spin_host_port = SpinBox.new()
	_spin_host_port.min_value = 1.0
	_spin_host_port.max_value = 65535.0
	_spin_host_port.step = 1.0
	_spin_host_port.value = float(Contracts.DEFAULT_PORT)
	_spin_host_port.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_spin_box(_spin_host_port)
	_spin_host_port.value_changed.connect(func(_v: float) -> void: _update_host_hint())
	port_row.add_child(_spin_host_port)

	var mp_lbl := Label.new()
	mp_lbl.text = "Max Players"
	mp_lbl.add_theme_color_override("font_color", COL_MUTED)
	mp_lbl.add_theme_font_size_override("font_size", 13)
	port_row.add_child(mp_lbl)

	_spin_host_max = SpinBox.new()
	_spin_host_max.min_value = 2.0
	_spin_host_max.max_value = float(Contracts.MAX_PLAYERS)
	_spin_host_max.step = 1.0
	_spin_host_max.value = float(Contracts.MAX_PLAYERS)
	_spin_host_max.custom_minimum_size = Vector2(72.0, 0.0)
	_style_spin_box(_spin_host_max)
	port_row.add_child(_spin_host_max)

	var pw_row := HBoxContainer.new()
	pw_row.add_theme_constant_override("separation", 8)
	host_col.add_child(pw_row)

	var pw_lbl := Label.new()
	pw_lbl.text = "Password"
	pw_lbl.custom_minimum_size = Vector2(68.0, 0.0)
	pw_lbl.add_theme_color_override("font_color", COL_MUTED)
	pw_lbl.add_theme_font_size_override("font_size", 13)
	pw_row.add_child(pw_lbl)

	_edit_host_pass = _make_line_edit("Optional server password")
	_edit_host_pass.secret = true
	pw_row.add_child(_edit_host_pass)

	var hint_row := HBoxContainer.new()
	hint_row.add_theme_constant_override("separation", 8)
	host_col.add_child(hint_row)

	_lbl_host_hint = Label.new()
	_lbl_host_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_host_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_host_hint.add_theme_font_size_override("font_size", 11)
	_lbl_host_hint.add_theme_color_override("font_color", COL_AMBER)
	hint_row.add_child(_lbl_host_hint)

	var btn_copy := _make_small_button("Copy", COL_CYAN_SOFT, COL_CYAN, COL_CYAN)
	btn_copy.pressed.connect(func() -> void:
		_play_ui_click()
		var copy_txt: String = _get_best_host_copy_text()
		if DisplayServer.get_name() != "headless":
			DisplayServer.clipboard_set(copy_txt)
		_set_status("Copied join address: " + copy_txt, false)
	)
	hint_row.add_child(btn_copy)

	_world_section.add_child(_host_section)
	return _world_section


func _build_join_section() -> VBoxContainer:
	_join_section = VBoxContainer.new()
	_join_section.name = "JoinSection"
	_join_section.add_theme_constant_override("separation", 10)
	_join_section.visible = false

	var hdr := Label.new()
	hdr.text = "CONNECT TO FRIEND'S WORLD"
	hdr.add_theme_font_size_override("font_size", 12)
	hdr.add_theme_color_override("font_color", COL_CYAN)
	_join_section.add_child(hdr)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 14.0, 14.0, Color(0.92, 0.98, 1.0, 0.96), COL_PANEL_INNER, COL_CYAN))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)

	var ip_lbl := Label.new()
	ip_lbl.text = "Host IP / Tailscale Address"
	ip_lbl.add_theme_font_size_override("font_size", 13)
	ip_lbl.add_theme_color_override("font_color", COL_TEXT)
	col.add_child(ip_lbl)

	_edit_join_ip = _make_line_edit("e.g. 100.84.12.34 or 192.168.1.42")
	_edit_join_ip.name = "JoinIpEdit"
	col.add_child(_edit_join_ip)

	var port_row := HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 10)
	col.add_child(port_row)

	var port_lbl := Label.new()
	port_lbl.text = "Port"
	port_lbl.custom_minimum_size = Vector2(76.0, 0.0)
	port_lbl.add_theme_font_size_override("font_size", 13)
	port_lbl.add_theme_color_override("font_color", COL_MUTED)
	port_row.add_child(port_lbl)

	_spin_join_port = SpinBox.new()
	_spin_join_port.name = "JoinPortSpin"
	_spin_join_port.min_value = 1.0
	_spin_join_port.max_value = 65535.0
	_spin_join_port.step = 1.0
	_spin_join_port.value = float(Contracts.DEFAULT_PORT)
	_spin_join_port.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_spin_box(_spin_join_port)
	port_row.add_child(_spin_join_port)

	var pw_row := HBoxContainer.new()
	pw_row.add_theme_constant_override("separation", 10)
	col.add_child(pw_row)

	var pw_lbl := Label.new()
	pw_lbl.text = "Password"
	pw_lbl.custom_minimum_size = Vector2(76.0, 0.0)
	pw_lbl.add_theme_font_size_override("font_size", 13)
	pw_lbl.add_theme_color_override("font_color", COL_MUTED)
	pw_row.add_child(pw_lbl)

	_edit_join_pass = _make_line_edit("Leave blank if none")
	_edit_join_pass.name = "JoinPassEdit"
	_edit_join_pass.secret = true
	pw_row.add_child(_edit_join_pass)

	var tip_box := PanelContainer.new()
	tip_box.add_theme_stylebox_override("panel", _make_tex_panel("slot_bed", 12.0, 0.0, 12.0, 9.0, Color(0.90, 0.96, 1.0, 0.90), Color(0.05, 0.11, 0.16, 0.86), Color(0.22, 0.44, 0.56, 0.6)))
	var tip := Label.new()
	tip.text = "Tip: Characters are portable (Valheim-style)! Bring your favorite hero, gear, and Slime-Style dye straight into any friend's hosted world via LAN, Tailscale, or forwarded UDP port 2456."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 12)
	tip.add_theme_color_override("font_color", COL_MUTED)
	tip_box.add_child(tip)
	col.add_child(tip_box)

	_join_section.add_child(card)
	return _join_section


func _build_character_section() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.name = "CharacterSection"
	col.add_theme_constant_override("separation", 8)

	var hdr := Label.new()
	hdr.text = "CHARACTER & SLIME-STYLE DYE"
	hdr.add_theme_font_size_override("font_size", 12)
	hdr.add_theme_color_override("font_color", COL_AMBER)
	col.add_child(hdr)

	var list_card := PanelContainer.new()
	list_card.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 10.0, 10.0, Color.WHITE, COL_PANEL_INNER, COL_BORDER))
	_char_list = ItemList.new()
	_char_list.name = "CharacterList"
	_char_list.custom_minimum_size = Vector2(0.0, 96.0)
	_char_list.add_theme_color_override("font_color", COL_TEXT)
	_char_list.add_theme_color_override("font_selected_color", COL_AMBER)
	_char_list.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_char_list.item_selected.connect(_on_char_selected)
	list_card.add_child(_char_list)
	_lbl_char_empty = Label.new()
	_lbl_char_empty.text = "No saved heroes yet\nName your wanderer & pick a dye below"
	_lbl_char_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_char_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_char_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_char_empty.add_theme_font_size_override("font_size", 12)
	_lbl_char_empty.add_theme_color_override("font_color", Color(0.55, 0.65, 0.78, 0.72))
	list_card.add_child(_lbl_char_empty)
	col.add_child(list_card)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	col.add_child(name_row)

	var n_lbl := Label.new()
	n_lbl.text = "Hero"
	n_lbl.custom_minimum_size = Vector2(44.0, 0.0)
	n_lbl.add_theme_color_override("font_color", COL_MUTED)
	n_lbl.add_theme_font_size_override("font_size", 13)
	name_row.add_child(n_lbl)

	_edit_char_name = _make_line_edit("Wanderer")
	_edit_char_name.name = "CharNameEdit"
	_edit_char_name.max_length = 32
	_edit_char_name.text_changed.connect(func(_t: String) -> void:
		_is_new_char = true
	)
	name_row.add_child(_edit_char_name)

	# Selected Dye Preview Card with medallion crest backing
	var preview_card := PanelContainer.new()
	preview_card.add_theme_stylebox_override("panel", _make_tex_panel("slot_bed", 14.0, 0.0, 12.0, 10.0, Color.WHITE, COL_PANEL_INNER, COL_BORDER))
	var prev_row := HBoxContainer.new()
	prev_row.add_theme_constant_override("separation", 12)
	preview_card.add_child(prev_row)

	var crest_holder := Control.new()
	crest_holder.custom_minimum_size = Vector2(62.0, 62.0)
	crest_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prev_row.add_child(crest_holder)

	var med := _make_ornament_tex("medallion", 62.0)
	if med != null:
		med.set_anchors_preset(Control.PRESET_FULL_RECT)
		med.modulate = Color(1.0, 0.96, 0.88, 0.72)
		crest_holder.add_child(med)

	_crest_preview = _DyeCrestPreview.new()
	_crest_preview.set_anchors_preset(Control.PRESET_CENTER)
	_crest_preview.offset_left = -22.0
	_crest_preview.offset_right = 22.0
	_crest_preview.offset_top = -22.0
	_crest_preview.offset_bottom = 22.0
	crest_holder.add_child(_crest_preview)

	var prev_info := VBoxContainer.new()
	prev_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_info.alignment = BoxContainer.ALIGNMENT_CENTER
	prev_info.add_theme_constant_override("separation", 5)
	prev_row.add_child(prev_info)

	_lbl_dye_name = Label.new()
	_lbl_dye_name.text = "Azure Vanguard"
	_lbl_dye_name.add_theme_font_size_override("font_size", 14)
	_lbl_dye_name.add_theme_color_override("font_color", COL_TEXT)
	prev_info.add_child(_lbl_dye_name)

	var swatches := HBoxContainer.new()
	swatches.add_theme_constant_override("separation", 6)
	_swatch_cloth = _make_swatch_chip("Cloth", swatches)
	_swatch_cream = _make_swatch_chip("Trim", swatches)
	_swatch_leather = _make_swatch_chip("Hide", swatches)
	_swatch_steel = _make_swatch_chip("Steel", swatches)
	prev_info.add_child(swatches)

	col.add_child(preview_card)

	# 8 Co-op Slime-Style Palette Picker (4×2 grid)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_dye_buttons.clear()

	var palettes: Array[Dictionary] = get_dye_palettes()
	for i: int in range(palettes.size()):
		var pal: Dictionary = palettes[i]
		var btn := _make_dye_button(pal, i)
		_dye_buttons.append(btn)
		grid.add_child(btn)
	col.add_child(grid)

	return col


func _build_action_row() -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 8)

	_lbl_status = Label.new()
	_lbl_status.name = "StatusLabel"
	_lbl_status.text = ""
	_lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_status.add_theme_font_size_override("font_size", 13)
	_lbl_status.add_theme_color_override("font_color", COL_CYAN)
	wrap.add_child(_lbl_status)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	wrap.add_child(btn_row)

	_btn_cancel_join = _make_small_button("Cancel", COL_DANGER_SOFT, COL_DANGER, COL_DANGER)
	_btn_cancel_join.custom_minimum_size = Vector2(118.0, 46.0)
	_btn_cancel_join.visible = false
	_btn_cancel_join.pressed.connect(_on_cancel_join_pressed)
	btn_row.add_child(_btn_cancel_join)

	_btn_launch = Button.new()
	_btn_launch.name = "LaunchButton"
	_btn_launch.text = "ENTER THE VALE"
	_btn_launch.custom_minimum_size = Vector2(300.0, 48.0)
	_btn_launch.add_theme_font_size_override("font_size", 17)
	_btn_launch.pressed.connect(func() -> void:
		_play_ui_click()
		launch_current_tab()
	)
	btn_row.add_child(_btn_launch)

	return wrap


func _build_footer() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var ver := Label.new()
	ver.text = "Abyssal Vale • Godot 4.8 Forward+"
	ver.add_theme_font_size_override("font_size", 12)
	ver.add_theme_color_override("font_color", Color(0.60, 0.70, 0.82, 0.80))
	row.add_child(ver)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	var btn_settings := _make_small_button("Settings", COL_PANEL, COL_BORDER, COL_TEXT)
	btn_settings.custom_minimum_size = Vector2(112.0, 36.0)
	btn_settings.pressed.connect(func() -> void:
		_play_ui_click()
		if settings_menu != null:
			settings_menu.open_menu()
	)
	row.add_child(btn_settings)

	var btn_quit := _make_small_button("Quit", COL_PANEL, COL_BORDER, COL_MUTED)
	btn_quit.custom_minimum_size = Vector2(92.0, 36.0)
	btn_quit.pressed.connect(func() -> void:
		_play_ui_click()
		if is_inside_tree():
			get_tree().quit()
	)
	row.add_child(btn_quit)
	return row


# ---------------------------------------------------------------------------
# Tab & Selection Logic
# ---------------------------------------------------------------------------

func _set_tab(tab_id: String) -> void:
	var clean: String = tab_id.strip_edges().to_lower()
	if clean != "solo" and clean != "host" and clean != "join":
		clean = "solo"
	if _is_joining and clean != "join":
		_on_cancel_join_pressed()
	_active_tab = clean

	if _world_section != null:
		_world_section.visible = (clean == "solo" or clean == "host")
	if _host_section != null:
		_host_section.visible = (clean == "host")
	if _join_section != null:
		_join_section.visible = (clean == "join")

	_style_tab(_tab_solo_btn, clean == "solo", COL_AMBER)
	_style_tab(_tab_host_btn, clean == "host", COL_CYAN)
	_style_tab(_tab_join_btn, clean == "join", COL_CYAN)

	if _btn_launch != null:
		match clean:
			"solo":
				_btn_launch.text = "ENTER THE VALE"
				_style_launch_btn(COL_AMBER_SOFT, COL_AMBER)
			"host":
				_btn_launch.text = "HOST CO-OP WORLD"
				_style_launch_btn(COL_CYAN_SOFT, COL_CYAN)
			"join":
				_btn_launch.text = "JOIN FRIEND"
				_style_launch_btn(COL_CYAN_SOFT, COL_CYAN)

	_update_host_hint()
	if not _is_joining:
		_set_status("", false)


func _on_world_selected(index: int) -> void:
	if _world_list == null or index < 0 or index >= _world_list.item_count:
		return
	var stem: String = _world_list.get_item_text(index)
	_selected_world_name = stem
	_is_new_world = false
	if _edit_world_name != null:
		_edit_world_name.text = stem

	var saves: Node = _get_autoload("Saves")
	if saves != null and saves.has_method("load_world"):
		var ws: Variant = saves.call("load_world", stem)
		if ws != null and typeof(ws) == TYPE_OBJECT:
			var obj: Object = ws as Object
			if "world_name" in obj and _edit_world_name != null:
				var wn: String = str(obj.get("world_name")).strip_edges()
				if not wn.is_empty():
					_edit_world_name.text = wn
			if "world_seed" in obj and _edit_world_seed != null:
				_edit_world_seed.text = str(int(obj.get("world_seed")))
			_is_new_world = false


func _on_char_selected(index: int) -> void:
	if _char_list == null or index < 0 or index >= _char_list.item_count:
		return
	var stem: String = _char_list.get_item_text(index)
	_selected_char_name = stem
	_is_new_char = false
	if _edit_char_name != null:
		_edit_char_name.text = stem

	var saves: Node = _get_autoload("Saves")
	if saves != null and saves.has_method("load_character"):
		var c_var: Variant = saves.call("load_character", stem)
		if c_var is Dictionary and not (c_var as Dictionary).is_empty():
			var cd: Dictionary = c_var as Dictionary
			var real_name: String = str(cd.get("name", stem)).strip_edges()
			if not real_name.is_empty() and _edit_char_name != null:
				_edit_char_name.text = real_name
			if cd.has("dye_index"):
				_select_dye(int(cd["dye_index"]))
			_is_new_char = false


func _select_dye(idx: int) -> void:
	var palettes: Array[Dictionary] = get_dye_palettes()
	if palettes.is_empty():
		return
	_selected_dye_index = clampi(idx, 0, palettes.size() - 1)
	var pal: Dictionary = palettes[_selected_dye_index]

	if _lbl_dye_name != null:
		_lbl_dye_name.text = str(pal.get("name", "Palette %d" % (_selected_dye_index + 1)))
	var c_cloth: Color = pal.get("cloth", COL_CYAN) as Color
	var c_cream: Color = pal.get("cream", COL_TEXT) as Color
	var c_leather: Color = pal.get("leather", COL_AMBER) as Color
	var c_steel: Color = pal.get("steel", COL_MUTED) as Color

	if _swatch_cloth != null:
		_swatch_cloth.color = c_cloth
	if _swatch_cream != null:
		_swatch_cream.color = c_cream
	if _swatch_leather != null:
		_swatch_leather.color = c_leather
	if _swatch_steel != null:
		_swatch_steel.color = c_steel
	if _crest_preview != null:
		_crest_preview.set_colors(c_cloth, c_cream, c_leather, c_steel)

	for i: int in range(_dye_buttons.size()):
		var btn: Button = _dye_buttons[i]
		var active: bool = (i == _selected_dye_index)
		var b_col: Color = palettes[i].get("cloth", COL_CYAN) as Color
		var sb := _make_box(
			b_col.darkened(0.55) if active else Color(0.05, 0.07, 0.11, 0.90),
			COL_AMBER if active else COL_BORDER,
			2 if active else 1,
			7,
			6,
			5
		)
		sb.content_margin_left = 20.0
		btn.add_theme_stylebox_override("normal", sb)
		var sb_hov := _make_box(
			b_col.darkened(0.42),
			COL_AMBER if active else COL_CYAN,
			2 if active else 1,
			7,
			6,
			5
		)
		sb_hov.content_margin_left = 20.0
		btn.add_theme_stylebox_override("hover", sb_hov)
		btn.add_theme_color_override("font_color", COL_AMBER if active else COL_TEXT)


func _update_host_hint() -> void:
	if _lbl_host_hint == null:
		return
	var port_v: int = int(_spin_host_port.value) if _spin_host_port != null else Contracts.DEFAULT_PORT
	var addrs: Dictionary = detect_lan_and_tailscale_addresses()
	var ts: String = str(addrs["tailscale"])
	var lan: String = str(addrs["lan"])
	var parts: Array[String] = []
	if not ts.is_empty():
		parts.append("Tailscale: %s:%d" % [ts, port_v])
	if not lan.is_empty():
		parts.append("LAN: %s:%d" % [lan, port_v])
	if parts.is_empty():
		parts.append("Local: 127.0.0.1:%d (UDP %d for friends)" % [port_v, port_v])
	_lbl_host_hint.text = "Friends join → " + "  •  ".join(parts)


func _get_best_host_copy_text() -> String:
	var port_v: int = int(_spin_host_port.value) if _spin_host_port != null else Contracts.DEFAULT_PORT
	var addrs: Dictionary = detect_lan_and_tailscale_addresses()
	var ts: String = str(addrs["tailscale"])
	if not ts.is_empty():
		return "%s:%d" % [ts, port_v]
	var lan: String = str(addrs["lan"])
	if not lan.is_empty():
		return "%s:%d" % [lan, port_v]
	return "127.0.0.1:%d" % port_v


# ---------------------------------------------------------------------------
# Network signals
# ---------------------------------------------------------------------------

func _bind_net_signals() -> void:
	var net: Node = _get_autoload("NetManager")
	if net == null or _net_bound == net:
		return
	_unbind_net_signals()
	if net.has_signal("session_started"):
		net.connect("session_started", Callable(self, "_on_net_session_started"))
	if net.has_signal("connection_failed"):
		net.connect("connection_failed", Callable(self, "_on_net_connection_failed"))
	_net_bound = net


func _unbind_net_signals() -> void:
	if _net_bound == null or not is_instance_valid(_net_bound):
		_net_bound = null
		return
	if _net_bound.has_signal("session_started") and _net_bound.is_connected(
		"session_started", Callable(self, "_on_net_session_started")
	):
		_net_bound.disconnect("session_started", Callable(self, "_on_net_session_started"))
	if _net_bound.has_signal("connection_failed") and _net_bound.is_connected(
		"connection_failed", Callable(self, "_on_net_connection_failed")
	):
		_net_bound.disconnect("connection_failed", Callable(self, "_on_net_connection_failed"))
	_net_bound = null


func _on_net_session_started(is_host_flag: bool) -> void:
	if not _is_joining or is_host_flag:
		return
	_is_joining = false
	_sync_join_busy_ui()
	_set_status("Connected! Entering world...", false)
	var cfg: Dictionary = _pending_join_config.duplicate(true)
	_pending_join_config.clear()
	_stash_session_config(cfg)
	start_game_requested.emit(cfg)
	_transition_to_main()


func _on_net_connection_failed(reason: String) -> void:
	if _is_joining:
		_is_joining = false
		_pending_join_config.clear()
		_sync_join_busy_ui()
	_set_status("Connection failed: " + reason, true)


func _on_cancel_join_pressed() -> void:
	_play_ui_click()
	_is_joining = false
	_pending_join_config.clear()
	var net: Node = _get_autoload("NetManager")
	if net != null and net.has_method("leave_game"):
		net.call("leave_game", "Cancelled")
	_sync_join_busy_ui()
	_set_status("Connection cancelled.", false)


func _sync_join_busy_ui() -> void:
	if _btn_launch != null:
		_btn_launch.disabled = _is_joining
	if _btn_cancel_join != null:
		_btn_cancel_join.visible = _is_joining


func _stash_session_config(cfg: Dictionary) -> void:
	var net: Node = _get_autoload("NetManager")
	if net != null:
		net.set_meta("session_config", cfg.duplicate(true))
	Engine.set_meta("abyss_session_config", cfg.duplicate(true))


func _transition_to_main() -> void:
	if auto_scene_transition and is_inside_tree() and ResourceLoader.exists(main_scene_path):
		get_tree().change_scene_to_file(main_scene_path)


# ---------------------------------------------------------------------------
# Animated Backdrop
# ---------------------------------------------------------------------------

func _init_motes() -> void:
	_motes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 245608
	for i: int in range(MOTE_COUNT):
		var is_amber: bool = (i % 3 == 0)
		_motes.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"speed": rng.randf_range(0.010, 0.032),
			"sway_amp": rng.randf_range(0.006, 0.022),
			"sway_freq": rng.randf_range(0.6, 1.8),
			"phase": rng.randf_range(0.0, TAU),
			"size": rng.randf_range(1.6, 4.4),
			"alpha": rng.randf_range(0.28, 0.80),
			"color": COL_AMBER if is_amber else COL_CYAN,
		})


func _step_backdrop(delta: float) -> void:
	if _backdrop_tex != null:
		var vp_size: Vector2 = size
		var scale_f: float = 1.04 + sin(_anim_time * 0.14) * 0.025
		_backdrop_tex.pivot_offset = vp_size * 0.5
		_backdrop_tex.scale = Vector2(scale_f, scale_f)
		_backdrop_tex.position = Vector2(
			sin(_anim_time * 0.09) * 14.0,
			cos(_anim_time * 0.07) * 7.0
		)

	for m: Dictionary in _motes:
		var y: float = float(m["y"]) - float(m["speed"]) * delta
		if y < -0.04:
			y = 1.04
		m["y"] = y

	if _atmosphere_canvas != null:
		_atmosphere_canvas.set_time(_anim_time)
		_atmosphere_canvas.queue_redraw()


# ---------------------------------------------------------------------------
# UI Helpers
# ---------------------------------------------------------------------------

func _make_tab_button(label_text: String, tab_id: String) -> Button:
	var btn := Button.new()
	btn.name = "Tab_" + tab_id
	btn.text = label_text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 42.0)
	btn.add_theme_font_size_override("font_size", 15)
	btn.pressed.connect(func() -> void:
		_play_ui_click()
		_set_tab(tab_id)
	)
	return btn


func _style_tab(btn: Button, active: bool, accent: Color) -> void:
	if btn == null:
		return
	if active:
		var mod_gold: Color = Color.WHITE if accent == COL_AMBER else Color(0.86, 0.96, 1.0, 1.0)
		btn.add_theme_stylebox_override("normal", _make_tex_panel("btn_primary", 24.0, 0.0, 14.0, 6.0, mod_gold, accent, accent, 158, 44))
		btn.add_theme_stylebox_override("hover", _make_tex_panel("btn_primary", 24.0, 0.0, 14.0, 6.0, mod_gold * Color(1.10, 1.06, 0.98, 1.0), accent, accent, 158, 44))
		btn.add_theme_stylebox_override("pressed", _make_tex_panel("btn_primary", 24.0, 0.0, 14.0, 6.0, Color(0.84, 0.78, 0.68, 1.0), accent, accent, 158, 44))
		btn.add_theme_color_override("font_color", COL_INK_DARK)
		btn.add_theme_color_override("font_hover_color", Color(0.08, 0.05, 0.02, 1.0))
		btn.add_theme_color_override("font_pressed_color", COL_INK_DARK)
	else:
		btn.add_theme_stylebox_override("normal", _make_tex_panel("btn_secondary", 16.0, 0.0, 12.0, 6.0, Color.WHITE, Color(0.05, 0.08, 0.12, 0.88), COL_BORDER, 176, 40))
		btn.add_theme_stylebox_override("hover", _make_tex_panel("btn_hover", 18.0, 0.0, 12.0, 6.0, Color.WHITE, Color(0.14, 0.16, 0.22, 0.94), accent, 64, 40))
		btn.add_theme_stylebox_override("pressed", _make_tex_panel("btn_down", 18.0, 0.0, 12.0, 6.0, Color.WHITE, Color(0.10, 0.09, 0.12, 0.96), accent, 64, 40))
		btn.add_theme_color_override("font_color", COL_MUTED)
		btn.add_theme_color_override("font_hover_color", COL_TEXT)
		btn.add_theme_color_override("font_pressed_color", COL_GOLD_BRIGHT)


func _style_launch_btn(bg: Color, border: Color) -> void:
	if _btn_launch == null:
		return
	var is_gold: bool = (border == COL_AMBER)
	var mod_norm: Color = Color.WHITE if is_gold else Color(0.84, 0.96, 1.04, 1.0)
	_btn_launch.add_theme_stylebox_override("normal", _make_tex_panel("btn_primary", 24.0, 0.0, 26.0, 10.0, mod_norm, bg, border, 158, 48))
	_btn_launch.add_theme_stylebox_override("hover", _make_tex_panel("btn_primary", 24.0, 0.0, 26.0, 10.0, mod_norm * Color(1.12, 1.08, 0.98, 1.0), bg.lightened(0.16), border.lightened(0.20), 158, 48))
	_btn_launch.add_theme_stylebox_override("pressed", _make_tex_panel("btn_primary", 24.0, 0.0, 26.0, 10.0, Color(0.84, 0.78, 0.68, 1.0), bg.darkened(0.12), border, 158, 48))
	_btn_launch.add_theme_stylebox_override("disabled", _make_tex_panel("btn_primary", 24.0, 0.0, 26.0, 10.0, Color(0.45, 0.45, 0.48, 0.72), Color(0.16, 0.16, 0.18, 0.75), COL_BORDER, 158, 48))
	_btn_launch.add_theme_color_override("font_color", COL_INK_DARK)
	_btn_launch.add_theme_color_override("font_hover_color", Color(0.08, 0.05, 0.02, 1.0))
	_btn_launch.add_theme_color_override("font_pressed_color", COL_INK_DARK)
	_btn_launch.add_theme_color_override("font_disabled_color", Color(0.24, 0.23, 0.22, 0.85))


func _make_dye_button(pal: Dictionary, idx: int) -> Button:
	var btn := Button.new()
	var full_name: String = str(pal.get("name", "Dye %d" % (idx + 1)))
	var short_name: String = full_name.split(" ")[0]
	btn.text = short_name
	btn.tooltip_text = full_name
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0.0, 32.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 11)
	var swatch_col: Color = pal.get("cloth", COL_CYAN) as Color

	var dot := ColorRect.new()
	dot.color = swatch_col
	dot.anchor_top = 0.5
	dot.anchor_bottom = 0.5
	dot.offset_left = 7.0
	dot.offset_right = 14.0
	dot.offset_top = -8.0
	dot.offset_bottom = 8.0
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(dot)

	btn.pressed.connect(func() -> void:
		_play_ui_click()
		_select_dye(idx)
	)
	return btn


func _make_swatch_chip(label_text: String, parent: HBoxContainer) -> ColorRect:
	var chip_row := HBoxContainer.new()
	chip_row.add_theme_constant_override("separation", 4)
	var rect := ColorRect.new()
	rect.custom_minimum_size = Vector2(18.0, 12.0)
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip_row.add_child(rect)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", COL_MUTED)
	chip_row.add_child(lbl)
	parent.add_child(chip_row)
	return rect


func _make_line_edit(placeholder: String) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.custom_minimum_size = Vector2(0.0, 34.0)
	le.add_theme_font_size_override("font_size", 13)
	le.add_theme_color_override("font_color", COL_TEXT)
	le.add_theme_color_override("font_placeholder_color", Color(0.50, 0.59, 0.70, 0.85))
	le.add_theme_stylebox_override("normal", _make_box(Color(0.03, 0.045, 0.070, 0.96), COL_BORDER, 1, 7, 10, 5))
	le.add_theme_stylebox_override("focus", _make_box(Color(0.035, 0.055, 0.088, 0.98), COL_CYAN, 2, 7, 10, 5))
	return le


func _style_spin_box(sb: SpinBox) -> void:
	if sb == null:
		return
	var le: LineEdit = sb.get_line_edit()
	if le == null:
		return
	le.custom_minimum_size = Vector2(0.0, 34.0)
	le.add_theme_font_size_override("font_size", 13)
	le.add_theme_color_override("font_color", COL_TEXT)
	le.add_theme_stylebox_override("normal", _make_box(Color(0.03, 0.045, 0.070, 0.96), COL_BORDER, 1, 7, 10, 5))
	le.add_theme_stylebox_override("focus", _make_box(Color(0.035, 0.055, 0.088, 0.98), COL_CYAN, 2, 7, 10, 5))


func _make_small_button(label_text: String, bg: Color, border: Color, font_col: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(78.0, 34.0)
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", COL_TEXT if font_col == COL_MUTED else font_col)
	btn.add_theme_color_override("font_hover_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", COL_AMBER)
	btn.add_theme_stylebox_override("normal", _make_tex_panel("btn_secondary", 16.0, 0.0, 10.0, 5.0, Color.WHITE, bg, border, 176, 40))
	btn.add_theme_stylebox_override("hover", _make_tex_panel("btn_hover", 18.0, 0.0, 10.0, 5.0, Color.WHITE, bg.lightened(0.14), border.lightened(0.22), 64, 40))
	btn.add_theme_stylebox_override("pressed", _make_tex_panel("btn_down", 18.0, 0.0, 10.0, 5.0, Color.WHITE, bg.darkened(0.12), border, 64, 40))
	return btn


func _make_pill(text: String, accent: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override(
		"panel",
		_make_tex_panel("frame_inset", 8.0, 0.0, 10.0, 3.0, Color(0.95, 0.96, 1.0, 0.90), Color(accent.r * 0.14, accent.g * 0.14, accent.b * 0.16, 0.82), Color(accent.r, accent.g, accent.b, 0.55))
	)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", accent.lightened(0.18))
	pill.add_child(lbl)
	return pill


func _make_line_accent(width_px: float, col: Color) -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(width_px, 2.0)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.color = Color(col.r, col.g, col.b, 0.72)
	return line


func _make_divider() -> Control:
	var tex: Texture2D = _get_ui_texture("divider")
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = Vector2(0.0, 14.0)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return tr
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.color = COL_BORDER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _make_ornament_tex(tex_name: String, px: float) -> TextureRect:
	var tex: Texture2D = _get_ui_texture(tex_name)
	if tex == null:
		return null
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _get_item_icons_script() -> Variant:
	if _item_icons_checked:
		return _item_icons_script
	_item_icons_checked = true
	if ResourceLoader.exists(ITEM_ICONS_PATH):
		var res: Resource = ResourceLoader.load(ITEM_ICONS_PATH)
		if res is GDScript:
			_item_icons_script = res
	return _item_icons_script


func _get_ui_texture(tex_name: String, target_w: int = 0, target_h: int = 0) -> Texture2D:
	var cache_key: String = "%s_%dx%d" % [tex_name, target_w, target_h]
	if _ui_tex_cache.has(cache_key):
		return _ui_tex_cache[cache_key] as Texture2D
	var raw_tex: Texture2D = null
	var icons: Variant = _get_item_icons_script()
	if icons != null and icons is GDScript:
		var res: Variant = (icons as GDScript).call("get_ui_texture", tex_name)
		if res is Texture2D:
			raw_tex = res as Texture2D
	if raw_tex == null:
		var p: String = UI_TEX_DIR + tex_name + ".png"
		if ResourceLoader.exists(p):
			raw_tex = ResourceLoader.load(p) as Texture2D
	if raw_tex != null and target_w > 0 and target_h > 0:
		var img: Image = raw_tex.get_image()
		if img != null and not img.is_empty():
			var copy_img: Image = img.duplicate() as Image
			copy_img.resize(target_w, target_h, Image.INTERPOLATE_LANCZOS)
			var scaled: ImageTexture = ImageTexture.create_from_image(copy_img)
			if scaled != null:
				_ui_tex_cache[cache_key] = scaled
				return scaled
	if raw_tex != null:
		_ui_tex_cache[cache_key] = raw_tex
	return raw_tex


func _make_tex_panel(
	tex_name: String,
	tex_margin: float,
	expand_margin: float,
	pad_x: float,
	pad_y: float,
	mod_col: Color,
	fallback_bg: Color,
	fallback_border: Color,
	scale_w: int = 0,
	scale_h: int = 0
) -> StyleBox:
	var tex: Texture2D = _get_ui_texture(tex_name, scale_w, scale_h)
	if tex != null:
		var st := StyleBoxTexture.new()
		st.texture = tex
		var tm_x: float = minf(tex_margin, float(tex.get_width()) * 0.45)
		var tm_y: float = minf(tex_margin, float(tex.get_height()) * 0.45)
		st.texture_margin_left = tm_x
		st.texture_margin_right = tm_x
		st.texture_margin_top = tm_y
		st.texture_margin_bottom = tm_y
		st.expand_margin_left = expand_margin
		st.expand_margin_right = expand_margin
		st.expand_margin_top = expand_margin
		st.expand_margin_bottom = expand_margin
		st.content_margin_left = pad_x
		st.content_margin_right = pad_x
		st.content_margin_top = pad_y
		st.content_margin_bottom = pad_y
		st.modulate_color = mod_col
		return st
	return _make_box(fallback_bg, fallback_border, 1, 8, int(pad_x), int(pad_y))


func _set_status(msg: String, is_error: bool) -> void:
	if _lbl_status == null:
		return
	_lbl_status.add_theme_color_override("font_color", COL_DANGER if is_error else COL_SUCCESS)
	_lbl_status.text = msg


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


static func _parse_seed(seed_text: String) -> int:
	if seed_text.is_empty():
		return 42069
	if seed_text.is_valid_int():
		return abs(seed_text.to_int())
	return abs(seed_text.hash())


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


# ---------------------------------------------------------------------------
# Procedural Atmosphere Canvas (mist, vignette, sigil, glowing dust motes)
# ---------------------------------------------------------------------------

class _AtmosphereCanvas extends Control:
	var _t: float = 0.0
	var _motes: Array[Dictionary] = []

	func set_motes(motes: Array[Dictionary]) -> void:
		_motes = motes

	func set_time(t: float) -> void:
		_t = t

	func _draw() -> void:
		var s: Vector2 = size
		if s.x <= 1.0 or s.y <= 1.0:
			return

		# Smooth vertical dark-slate vignette (zero hard horizontal seams!)
		var top_col := Color(0.020, 0.032, 0.060, 0.56)
		var mid_col := Color(0.024, 0.038, 0.068, 0.24)
		var low_col := Color(0.016, 0.026, 0.048, 0.68)
		var bot_col := Color(0.012, 0.019, 0.036, 0.88)
		draw_polygon(
			PackedVector2Array([
				Vector2(0.0, 0.0), Vector2(s.x, 0.0),
				Vector2(s.x, s.y * 0.36), Vector2(0.0, s.y * 0.36),
			]),
			PackedColorArray([top_col, top_col, mid_col, mid_col])
		)
		draw_polygon(
			PackedVector2Array([
				Vector2(0.0, s.y * 0.36), Vector2(s.x, s.y * 0.36),
				Vector2(s.x, s.y * 0.78), Vector2(0.0, s.y * 0.78),
			]),
			PackedColorArray([mid_col, mid_col, low_col, low_col])
		)
		draw_polygon(
			PackedVector2Array([
				Vector2(0.0, s.y * 0.78), Vector2(s.x, s.y * 0.78),
				Vector2(s.x, s.y), Vector2(0.0, s.y),
			]),
			PackedColorArray([low_col, low_col, bot_col, bot_col])
		)

		# Feathered subterranean mist blooms (concentric low-alpha falloff, no crisp rings)
		for b: int in range(MIST_BANDS):
			var phase: float = float(b) * 1.55 + _t * (0.14 + float(b) * 0.03)
			var cx: float = s.x * (0.18 + float(b) * 0.21 + sin(phase) * 0.05)
			var cy: float = s.y * (0.76 + cos(phase * 0.8) * 0.03)
			var base_r: float = s.x * (0.14 + float(b) * 0.015)
			var mist_rgb: Color = Color(0.16, 0.50, 0.64) if (b % 2 == 0) else Color(0.72, 0.50, 0.22)
			for ring: int in range(6):
				var frac: float = 1.0 - float(ring) * 0.14
				var alpha: float = 0.010 + float(ring) * 0.004
				draw_circle(Vector2(cx, cy), base_r * frac, Color(mist_rgb.r, mist_rgb.g, mist_rgb.b, alpha))

		# Rotating subtle abyssal rune halo behind the title header
		var sigil_center := Vector2(s.x * 0.5, 92.0)
		var pulse: float = 0.88 + sin(_t * 1.1) * 0.12
		draw_arc(sigil_center, 150.0 * pulse, 0.0, TAU, 72, Color(0.95, 0.69, 0.28, 0.14), 1.5, true)
		draw_arc(sigil_center, 118.0, _t * 0.18, _t * 0.18 + PI * 1.45, 48, Color(0.30, 0.84, 0.96, 0.16), 2.0, true)
		draw_arc(sigil_center, 118.0, -_t * 0.22, -_t * 0.22 + PI * 0.70, 32, Color(0.95, 0.69, 0.28, 0.16), 1.5, true)

		# Floating amber embers & cyan glowing spores
		for m: Dictionary in _motes:
			var sway: float = sin(_t * float(m["sway_freq"]) + float(m["phase"])) * float(m["sway_amp"])
			var px: float = (float(m["x"]) + sway) * s.x
			var py: float = float(m["y"]) * s.y
			var r: float = float(m["size"])
			var twinkle: float = 0.65 + 0.35 * sin(_t * 2.4 + float(m["phase"]))
			var col: Color = m["color"] as Color
			var a: float = float(m["alpha"]) * twinkle
			draw_circle(Vector2(px, py), r * 3.1, Color(col.r, col.g, col.b, a * 0.14))
			draw_circle(Vector2(px, py), r * 1.55, Color(col.r, col.g, col.b, a * 0.36))
			draw_circle(Vector2(px, py), r * 0.72, Color(1.0, 0.98, 0.92, a * 0.92))


# ---------------------------------------------------------------------------
# Compact Stylized Crest Preview for the Selected Slime-Style Dye Palette
# ---------------------------------------------------------------------------

class _DyeCrestPreview extends Control:
	var _cloth: Color = Color(0.24, 0.44, 0.68, 1.0)
	var _cream: Color = Color(0.84, 0.80, 0.71, 1.0)
	var _leather: Color = Color(0.42, 0.28, 0.19, 1.0)
	var _steel: Color = Color(0.68, 0.74, 0.82, 1.0)

	func set_colors(cloth: Color, cream: Color, leather: Color, steel: Color) -> void:
		_cloth = cloth
		_cream = cream
		_leather = leather
		_steel = steel
		queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var rad: float = minf(size.x, size.y) * 0.46
		# Soft glow halo
		draw_circle(c, rad * 1.08, Color(_cloth.r, _cloth.g, _cloth.b, 0.24))
		# Shield crest silhouette
		var pts := PackedVector2Array([
			c + Vector2(0.0, -rad),
			c + Vector2(rad * 0.85, -rad * 0.58),
			c + Vector2(rad * 0.70, rad * 0.34),
			c + Vector2(0.0, rad),
			c + Vector2(-rad * 0.70, rad * 0.34),
			c + Vector2(-rad * 0.85, -rad * 0.58),
		])
		draw_colored_polygon(pts, _cloth)
		# Cream tabard vertical stripe
		var stripe := PackedVector2Array([
			c + Vector2(-rad * 0.20, -rad * 0.78),
			c + Vector2(rad * 0.20, -rad * 0.78),
			c + Vector2(rad * 0.16, rad * 0.72),
			c + Vector2(0.0, rad * 0.86),
			c + Vector2(-rad * 0.16, rad * 0.72),
		])
		draw_colored_polygon(stripe, _cream)
		# Leather belt band
		draw_rect(Rect2(c + Vector2(-rad * 0.72, -rad * 0.08), Vector2(rad * 1.44, rad * 0.22)), _leather, true)
		# Steel rim & boss
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, _steel, 2.5, true)
		draw_circle(c + Vector2(0.0, rad * 0.03), rad * 0.16, _steel)
