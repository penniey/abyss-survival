class_name PartyHud
extends Control

## Compact co-op friend frames for Abyssal Vale (up to 7 remote peers).
## Displays each peer's Slime-Style dye dot, name, HP bar, distance in metres,
## biome tag, and a crisp custom-drawn death skull marker.
## Headless-safe and strictly typed.

const MAX_REMOTE_PEERS: int = 7
const FRAME_WIDTH: float = 224.0
const FRAME_HEIGHT: float = 48.0

const COL_BG: Color = Color(0.047, 0.067, 0.102, 0.80)
const COL_BG_DEAD: Color = Color(0.075, 0.045, 0.055, 0.82)
const COL_BORDER: Color = Color(0.28, 0.36, 0.48, 0.70)
const COL_BORDER_DEAD: Color = Color(0.68, 0.24, 0.26, 0.82)
const COL_TRACK: Color = Color(0.09, 0.11, 0.15, 0.94)
const COL_HP_OK: Color = Color(0.28, 0.78, 0.56, 1.0)
const COL_HP_WARN: Color = Color(0.92, 0.68, 0.24, 1.0)
const COL_HP_LOW: Color = Color(0.86, 0.26, 0.26, 1.0)
const COL_TEXT: Color = Color(0.94, 0.93, 0.90, 1.0)
const COL_MUTED: Color = Color(0.64, 0.70, 0.78, 0.92)
const COL_OUTLINE: Color = Color(0.02, 0.03, 0.05, 0.90)


class _DyeDotIcon:
	extends Control

	var dot_color: Color = Color(0.24, 0.44, 0.68, 1.0)
	var is_dead: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(12.0, 12.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_state(col: Color, dead_flag: bool) -> void:
		dot_color = col
		is_dead = dead_flag
		queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.42
		if is_dead:
			draw_circle(c, r, Color(0.26, 0.22, 0.24, 0.9))
			draw_arc(c, r, 0.0, TAU, 16, Color(0.82, 0.30, 0.30, 0.95), 1.4, true)
		else:
			draw_circle(c, r + 1.0, Color(0.02, 0.03, 0.05, 0.85))
			draw_circle(c, r, dot_color)
			draw_circle(c + Vector2(-r * 0.28, -r * 0.28), r * 0.28, Color(1.0, 1.0, 1.0, 0.45))


class _SkullIcon:
	extends Control

	func _init() -> void:
		custom_minimum_size = Vector2(16.0, 16.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var bone := Color(0.95, 0.88, 0.86, 0.96)
		var eye := Color(0.24, 0.05, 0.06, 0.98)
		# Cranium & jaw
		draw_circle(Vector2(w * 0.5, h * 0.40), w * 0.30, bone)
		draw_rect(Rect2(w * 0.31, h * 0.56, w * 0.38, h * 0.24), bone)
		# Eyes & nasal cavity
		draw_circle(Vector2(w * 0.38, h * 0.42), w * 0.09, eye)
		draw_circle(Vector2(w * 0.62, h * 0.42), w * 0.09, eye)
		draw_line(Vector2(w * 0.5, h * 0.52), Vector2(w * 0.5, h * 0.62), eye, 1.2)
		# Teeth gaps
		draw_line(Vector2(w * 0.43, h * 0.68), Vector2(w * 0.43, h * 0.80), eye, 1.1)
		draw_line(Vector2(w * 0.57, h * 0.68), Vector2(w * 0.57, h * 0.80), eye, 1.1)


var _built: bool = false
var _list_box: VBoxContainer = null
var _peer_frames: Array[Dictionary] = []
var _visible_count: int = 0
var _local_pos: Vector3 = Vector3.ZERO
var _has_local_pos: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_built()
	visible = _visible_count > 0


func set_local_player_position(pos: Vector3) -> void:
	if pos.is_finite():
		_local_pos = pos
		_has_local_pos = true


func clear_peers() -> void:
	_ensure_built()
	_visible_count = 0
	for frame: Dictionary in _peer_frames:
		var panel: PanelContainer = frame["panel"]
		panel.visible = false
	visible = false


func get_visible_peer_count() -> int:
	return _visible_count


func update_peers(peer_list: Array[Dictionary]) -> void:
	_ensure_built()
	var shown: int = mini(peer_list.size(), MAX_REMOTE_PEERS)
	_visible_count = shown

	for i: int in range(MAX_REMOTE_PEERS):
		var frame: Dictionary = _peer_frames[i]
		var panel: PanelContainer = frame["panel"]
		if i >= shown:
			panel.visible = false
			continue

		var info: Dictionary = peer_list[i]
		panel.visible = true

		var pid: int = int(info.get("peer_id", info.get("id", i + 2)))
		var raw_name: String = str(info.get("name", info.get("display_name", "Friend %d" % pid))).strip_edges()
		var disp_name: String = raw_name.left(18) if not raw_name.is_empty() else "Friend %d" % pid

		var max_hp_v: float = maxf(1.0, float(info.get("max_hp", 120.0)))
		var cur_hp_v: float = clampf(float(info.get("hp", info.get("current_hp", max_hp_v))), 0.0, max_hp_v)
		var is_dead: bool = bool(info.get("dead", info.get("is_dead", false))) or cur_hp_v <= 0.0
		var hp_ratio: float = 0.0 if is_dead else clampf(cur_hp_v / max_hp_v, 0.0, 1.0)

		var dist_m: float = _resolve_distance_m(info)
		var biome_info: Dictionary = _resolve_biome_badge(info)
		var dye_col: Color = _resolve_dye_color(info, pid)

		var pstyle: StyleBoxFlat = frame["panel_style"]
		pstyle.bg_color = COL_BG_DEAD if is_dead else COL_BG
		pstyle.border_color = COL_BORDER_DEAD if is_dead else COL_BORDER

		var dot: _DyeDotIcon = frame["dye_dot"]
		dot.set_state(dye_col, is_dead)

		var name_lbl: Label = frame["name_label"]
		name_lbl.text = disp_name
		name_lbl.add_theme_color_override("font_color", COL_MUTED if is_dead else COL_TEXT)

		var skull: _SkullIcon = frame["skull"]
		skull.visible = is_dead

		var dist_lbl: Label = frame["dist_label"]
		dist_lbl.text = "%d m" % roundi(maxf(0.0, dist_m)) if dist_m >= 0.0 else "-- m"

		var hp_fill: ColorRect = frame["hp_fill"]
		hp_fill.anchor_right = hp_ratio
		if is_dead:
			hp_fill.color = Color(0.45, 0.16, 0.16, 0.7)
		elif hp_ratio <= 0.30:
			hp_fill.color = COL_HP_LOW
		elif hp_ratio <= 0.60:
			hp_fill.color = COL_HP_WARN
		else:
			hp_fill.color = COL_HP_OK

		var hp_lbl: Label = frame["hp_label"]
		hp_lbl.text = "DEAD" if is_dead else "%d" % ceili(cur_hp_v)
		hp_lbl.add_theme_color_override("font_color", COL_HP_LOW if is_dead else COL_TEXT)

		var biome_lbl: Label = frame["biome_label"]
		biome_lbl.text = str(biome_info["tag"])
		var bstyle: StyleBoxFlat = frame["biome_style"]
		var bcol: Color = biome_info["color"] as Color
		bstyle.border_color = Color(bcol.r, bcol.g, bcol.b, 0.85)
		bstyle.bg_color = Color(bcol.r * 0.25, bcol.g * 0.25, bcol.b * 0.25, 0.78)
		biome_lbl.add_theme_color_override("font_color", bcol.lightened(0.32))

	visible = shown > 0


# ---------------------------------------------------------------------------
# Internal Helpers
# ---------------------------------------------------------------------------

func _resolve_distance_m(info: Dictionary) -> float:
	if info.has("distance_m"):
		var d: float = float(info["distance_m"])
		return d if is_finite(d) else -1.0
	if info.has("distance"):
		var d2: float = float(info["distance"])
		return d2 if is_finite(d2) else -1.0
	if _has_local_pos and info.get("pos") is Vector3:
		var p: Vector3 = info["pos"] as Vector3
		if p.is_finite():
			return _local_pos.distance_to(p)
	return -1.0


const BIOME_COLOR_FOREST: Color = Color(0.28, 0.68, 0.42, 1.0)
const BIOME_COLOR_SPORE: Color = Color(0.20, 0.80, 0.72, 1.0)
const BIOME_COLOR_FROST: Color = Color(0.76, 0.88, 0.98, 1.0)


func _resolve_biome_badge(info: Dictionary) -> Dictionary:
	if info.has("biome_name") or (info.has("biome") and typeof(info["biome"]) == TYPE_STRING):
		var raw_b: String = str(info.get("biome_name", info.get("biome", "FOREST RUINS"))).to_upper()
		if raw_b.contains("MYCEL") or raw_b.contains("SPORE"):
			return {"tag": "SPORE JUNGLE", "color": BIOME_COLOR_SPORE}
		if raw_b.contains("GILD") or raw_b.contains("FROST"):
			return {"tag": "FROST PEAKS", "color": BIOME_COLOR_FROST}
		return {"tag": "FOREST RUINS", "color": BIOME_COLOR_FOREST}
	var bid: int = int(info.get("biome_id", info.get("biome", Contracts.BiomeId.HOLLOWS)))
	match bid:
		Contracts.BiomeId.MYCELIAL:
			return {"tag": "SPORE JUNGLE", "color": BIOME_COLOR_SPORE}
		Contracts.BiomeId.GILDED:
			return {"tag": "FROST PEAKS", "color": BIOME_COLOR_FROST}
		_:
			return {"tag": "FOREST RUINS", "color": BIOME_COLOR_FOREST}


const DEFAULT_PEER_COLORS: Array[Color] = [
	Color(0.24, 0.44, 0.68, 1.0), # Azure Vanguard
	Color(0.26, 0.56, 0.44, 1.0), # Sage Ranger
	Color(0.72, 0.50, 0.24, 1.0), # Ochre Sunblade
	Color(0.50, 0.32, 0.58, 1.0), # Plum Weaver
	Color(0.66, 0.32, 0.27, 1.0), # Ember Smith
	Color(0.32, 0.42, 0.52, 1.0), # Slate Warden
	Color(0.22, 0.54, 0.58, 1.0), # Teal Scout
	Color(0.64, 0.36, 0.46, 1.0), # Rose Duelist
]


func _resolve_dye_color(info: Dictionary, peer_id: int) -> Color:
	if info.get("dye_color") is Color:
		return info["dye_color"] as Color
	if info.get("color") is Color:
		return info["color"] as Color
	if info.get("dye") is Dictionary:
		var d: Dictionary = info["dye"] as Dictionary
		if d.get("cloth") is Color:
			return d["cloth"] as Color
		if typeof(d.get("cloth")) == TYPE_STRING:
			return Color.from_string(str(d["cloth"]), DEFAULT_PEER_COLORS[0])
	if info.has("dye_color") and typeof(info["dye_color"]) == TYPE_STRING:
		return Color.from_string(str(info["dye_color"]), DEFAULT_PEER_COLORS[0])
	var idx: int = absi(peer_id - 1) % DEFAULT_PEER_COLORS.size()
	return DEFAULT_PEER_COLORS[idx]


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Mid-left anchor cleanly below top-left biome/rested cluster
	anchor_left = 0.0
	anchor_right = 0.0
	anchor_top = 0.24
	anchor_bottom = 0.24
	offset_left = 18.0
	offset_right = 18.0 + FRAME_WIDTH
	offset_top = 0.0
	offset_bottom = float(MAX_REMOTE_PEERS) * (FRAME_HEIGHT + 6.0)

	_list_box = VBoxContainer.new()
	_list_box.name = "PeerList"
	_list_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list_box.add_theme_constant_override("separation", 6)
	_list_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_list_box)

	for i: int in range(MAX_REMOTE_PEERS):
		var panel := PanelContainer.new()
		panel.name = "PeerFrame_%d" % i
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.custom_minimum_size = Vector2(FRAME_WIDTH, FRAME_HEIGHT)
		panel.visible = false
		var pstyle := StyleBoxFlat.new()
		pstyle.bg_color = COL_BG
		pstyle.border_color = COL_BORDER
		pstyle.set_border_width_all(1)
		pstyle.set_corner_radius_all(5)
		pstyle.content_margin_left = 8.0
		pstyle.content_margin_right = 8.0
		pstyle.content_margin_top = 5.0
		pstyle.content_margin_bottom = 6.0
		pstyle.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
		pstyle.shadow_size = 4
		pstyle.shadow_offset = Vector2(0.0, 2.0)
		panel.add_theme_stylebox_override("panel", pstyle)
		_list_box.add_child(panel)

		var vbox := VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override("separation", 4)
		panel.add_child(vbox)

		# Top line: Dye dot, Name, Skull (when dead), Distance
		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_theme_constant_override("separation", 6)
		vbox.add_child(top_row)

		var dot := _DyeDotIcon.new()
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_row.add_child(dot)

		var name_lbl := _make_label("Friend", 12, COL_TEXT)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		top_row.add_child(name_lbl)

		var skull := _SkullIcon.new()
		skull.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		skull.visible = false
		top_row.add_child(skull)

		var dist_lbl := _make_label("0 m", 11, COL_MUTED)
		top_row.add_child(dist_lbl)

		# Bottom line: HP bar + Biome pill
		var bot_row := HBoxContainer.new()
		bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bot_row.add_theme_constant_override("separation", 6)
		vbox.add_child(bot_row)

		var hp_track := PanelContainer.new()
		hp_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hp_track.custom_minimum_size = Vector2(0.0, 12.0)
		var track_style := StyleBoxFlat.new()
		track_style.bg_color = COL_TRACK
		track_style.set_corner_radius_all(3)
		hp_track.add_theme_stylebox_override("panel", track_style)
		bot_row.add_child(hp_track)

		var hp_area := Control.new()
		hp_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_area.clip_contents = true
		hp_track.add_child(hp_area)

		var hp_fill := ColorRect.new()
		hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_fill.color = COL_HP_OK
		hp_fill.anchor_left = 0.0
		hp_fill.anchor_top = 0.0
		hp_fill.anchor_bottom = 1.0
		hp_fill.anchor_right = 1.0
		hp_area.add_child(hp_fill)

		var hp_lbl := _make_label("120", 9, COL_TEXT)
		hp_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hp_area.add_child(hp_lbl)

		var biome_pill := PanelContainer.new()
		biome_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bstyle := StyleBoxFlat.new()
		bstyle.bg_color = Color(0.10, 0.16, 0.22, 0.85)
		bstyle.border_color = Color(0.28, 0.44, 0.56, 0.85)
		bstyle.set_border_width_all(1)
		bstyle.set_corner_radius_all(3)
		bstyle.content_margin_left = 4.0
		bstyle.content_margin_right = 4.0
		bstyle.content_margin_top = 0.0
		bstyle.content_margin_bottom = 0.0
		biome_pill.add_theme_stylebox_override("panel", bstyle)
		bot_row.add_child(biome_pill)

		var biome_lbl := _make_label("FOREST RUINS", 8, COL_TEXT)
		biome_pill.add_child(biome_lbl)

		_peer_frames.append({
			"panel": panel,
			"panel_style": pstyle,
			"dye_dot": dot,
			"name_label": name_lbl,
			"skull": skull,
			"dist_label": dist_lbl,
			"hp_fill": hp_fill,
			"hp_label": hp_lbl,
			"biome_label": biome_lbl,
			"biome_style": bstyle,
		})


func _make_label(txt: String, font_size: int, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", COL_OUTLINE)
	lbl.add_theme_constant_override("outline_size", 2)
	return lbl
