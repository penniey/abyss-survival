class_name BuildWheelUi
extends Control

## Hammer build picker for Abyssal Vale (B key or RMB with build_hammer).
## Categorizes all 36 build pieces from recipes.json into 6 tabs:
##   Wood (11), Stone (5), Crafting (11), Lighting (3), Furniture (4), Portals (2).
## Headless-safe: safely resolves /root/Recipes and /root/Items with local fallback.

signal piece_selected(piece_id: String)
signal piece_locked_clicked(piece_id: String, reason: String)
signal close_requested

const TAB_NAMES: Array[String] = [
	"Wood",
	"Stone",
	"Crafting",
	"Lighting",
	"Furniture",
	"Portals",
]

const BOSS_KEY_LABELS: Dictionary = {
	"colossus_heartstone": "Colossus Heartstone (Boss 1: Aether Colossus · Forest Dungeon Ruins)",
	"sovereign_resin_core": "Sovereign Resin Core (Boss 2: Mycelia Sovereign · Mystic Spore Jungle)",
	"crown_of_khafre": "Crown of Khafre (Boss 3: Khafre · Frostbound Peaks)",
}

const ITEM_DB_PATH: String = "res://scripts/data/item_db.gd"
const RECIPE_DB_PATH: String = "res://scripts/data/recipe_db.gd"
const ITEM_ICONS_PATH: String = "res://scripts/ui/item_icons.gd"
const UI_TEX_DIR: String = "res://assets/textures/ui/"

const COL_BACKDROP: Color = Color(0.02, 0.03, 0.05, 0.60)
const COL_PANEL_BG: Color = Color(0.06, 0.08, 0.11, 0.96)
const COL_PANEL_INNER: Color = Color(0.09, 0.12, 0.16, 0.96)
const COL_CARD_BG: Color = Color(0.08, 0.10, 0.14, 0.96)
const COL_CARD_SEL: Color = Color(0.11, 0.24, 0.30, 0.99)
const COL_CARD_LOCKED: Color = Color(0.07, 0.07, 0.09, 0.88)
const COL_BORDER_GOLD: Color = Color(0.88, 0.72, 0.36, 0.92)
const COL_GOLD_BRIGHT: Color = Color(0.99, 0.86, 0.48, 1.0)
const COL_BORDER_DIM: Color = Color(0.32, 0.38, 0.46, 0.85)
const COL_ACCENT_CYAN: Color = Color(0.32, 0.84, 0.90, 0.96)
const COL_TEXT_PRIMARY: Color = Color(0.95, 0.94, 0.89, 1.0)
const COL_TEXT_MUTED: Color = Color(0.66, 0.72, 0.80, 1.0)
const COL_INK_DARK: Color = Color(0.12, 0.08, 0.03, 1.0)
const COL_GREEN: Color = Color(0.36, 0.85, 0.56, 1.0)
const COL_AMBER: Color = Color(0.95, 0.72, 0.28, 1.0)
const COL_RED: Color = Color(0.92, 0.38, 0.38, 1.0)

var _built: bool = false
var _inv: Variant = null
var _defeated_boss_keys: Array[String] = []
var _active_tab: String = "Wood"
var _selected_piece_id: String = ""
var _pieces_by_tab: Dictionary = {}
var _all_pieces_by_id: Dictionary = {}

var _item_db: Variant = null
var _recipe_db: Variant = null
var _owns_item_db: bool = false
var _owns_recipe_db: bool = false
var _item_icons_script: Variant = null
var _item_icons_checked: bool = false
var _ui_tex_cache: Dictionary = {}

var _tab_buttons: Dictionary = {}
var _grid: GridContainer = null
var _footer_title: Label = null
var _footer_costs: Label = null
var _status_label: Label = null
var _count_label: Label = null


func _ready() -> void:
	ensure_built()
	refresh()


func _exit_tree() -> void:
	_disconnect_inv()
	_free_owned_dbs()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_disconnect_inv()
		_free_owned_dbs()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	_load_build_recipes()

	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.color = COL_BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.name = "BuildWheelPanel"
	panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_panel", 56.0, 34.0, 22.0, 20.0, Color.WHITE, COL_PANEL_BG, COL_BORDER_GOLD))
	panel.custom_minimum_size = Vector2(920, 580)
	center.add_child(panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	panel.add_child(main_vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "BUILDER'S HAMMER"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	header.add_child(title)

	_count_label = Label.new()
	_count_label.text = "%d Pieces" % _all_pieces_by_id.size()
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_count_label.add_theme_font_size_override("font_size", 13)
	_count_label.add_theme_color_override("font_color", COL_ACCENT_CYAN)
	header.add_child(_count_label)

	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(36, 32)
	_style_secondary_button(close_btn)
	close_btn.pressed.connect(_on_close_pressed)
	header.add_child(close_btn)

	main_vbox.add_child(_make_divider())

	# Categorized Tabs
	var tab_bar := HBoxContainer.new()
	tab_bar.name = "BuildTabs"
	tab_bar.add_theme_constant_override("separation", 6)
	main_vbox.add_child(tab_bar)

	_tab_buttons.clear()
	for tname: String in TAB_NAMES:
		var bucket: Array = _pieces_by_tab.get(tname, [])
		var tbtn := Button.new()
		tbtn.name = "Tab_%s" % tname
		tbtn.text = "%s (%d)" % [tname, bucket.size()]
		tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tbtn.custom_minimum_size = Vector2(100, 36)
		tbtn.add_theme_font_size_override("font_size", 12)
		_style_secondary_button(tbtn)
		tbtn.pressed.connect(set_active_tab.bind(tname))
		tab_bar.add_child(tbtn)
		_tab_buttons[tname] = tbtn

	# Piece grid
	var grid_panel := PanelContainer.new()
	grid_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 12.0, 12.0, Color.WHITE, COL_PANEL_INNER, COL_BORDER_DIM))
	grid_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(grid_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	grid_panel.add_child(scroll)

	_grid = GridContainer.new()
	_grid.name = "PieceGrid"
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid)

	# Footer info strip
	var footer_panel := PanelContainer.new()
	footer_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 10.0, 0.0, 12.0, 8.0, Color.WHITE, COL_PANEL_INNER, COL_BORDER_DIM))
	main_vbox.add_child(footer_panel)

	var f_vbox := VBoxContainer.new()
	f_vbox.add_theme_constant_override("separation", 3)
	footer_panel.add_child(f_vbox)

	_footer_title = Label.new()
	_footer_title.text = "Select a build piece to equip ghost placement."
	_footer_title.add_theme_font_size_override("font_size", 13)
	_footer_title.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	f_vbox.add_child(_footer_title)

	_footer_costs = Label.new()
	_footer_costs.text = "Controls: LMB Place · RMB Dismantle (100% refund) · R Rotate 22.5° · B / Esc Close"
	_footer_costs.add_theme_font_size_override("font_size", 11)
	_footer_costs.add_theme_color_override("font_color", COL_TEXT_MUTED)
	f_vbox.add_child(_footer_costs)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", COL_TEXT_MUTED)
	main_vbox.add_child(_status_label)


func bind_context(inv: Variant = null, defeated_boss_keys: Array = []) -> void:
	ensure_built()
	_disconnect_inv()
	_inv = inv
	_defeated_boss_keys.clear()
	for bk_v: Variant in defeated_boss_keys:
		var ks: String = str(bk_v).strip_edges()
		if not ks.is_empty() and not _defeated_boss_keys.has(ks):
			_defeated_boss_keys.append(ks)
	if _inv != null and is_instance_valid(_inv) and _inv.has_signal("changed"):
		_inv.connect("changed", _on_inv_changed)
	refresh()


func set_active_tab(tab_name: String) -> bool:
	ensure_built()
	var matched: String = ""
	for candidate: String in TAB_NAMES:
		if candidate.to_lower() == tab_name.strip_edges().to_lower():
			matched = candidate
			break
	if matched.is_empty():
		return false
	_active_tab = matched
	refresh()
	return true


func get_active_tab() -> String:
	return _active_tab


func get_pieces_in_tab(tab_name: String) -> Array[Dictionary]:
	ensure_built()
	var out: Array[Dictionary] = []
	var arr: Variant = _pieces_by_tab.get(tab_name, [])
	if arr is Array:
		for rec_v: Variant in (arr as Array):
			if rec_v is Dictionary:
				out.append((rec_v as Dictionary).duplicate(true))
	return out


func get_all_piece_ids() -> Array[String]:
	ensure_built()
	var out: Array[String] = []
	for pid: Variant in _all_pieces_by_id.keys():
		out.append(str(pid))
	out.sort()
	return out


func get_total_piece_count() -> int:
	ensure_built()
	return _all_pieces_by_id.size()


func get_selected_piece_id() -> String:
	return _selected_piece_id


func get_piece_status(piece_id: String) -> Dictionary:
	ensure_built()
	if not _all_pieces_by_id.has(piece_id):
		return {"exists": false, "locked": true, "boss_reason": "unknown_piece", "affordable": false, "missing": {}, "cost": []}
	var rec: Dictionary = _all_pieces_by_id[piece_id]
	var boss_reason: String = ""
	for bk_v: Variant in (rec.get("boss_keys_required", []) as Array):
		var bk: String = str(bk_v).strip_edges()
		if not bk.is_empty() and not _defeated_boss_keys.has(bk):
			boss_reason = bk
			break

	var counts: Dictionary = _get_inv_counts()
	var cost_arr: Array = rec.get("ingredients", []) as Array
	var missing: Dictionary = {}
	var affordable: bool = true
	for ing_v: Variant in cost_arr:
		if not (ing_v is Dictionary):
			continue
		var ing: Dictionary = ing_v
		var ing_id: String = str(ing.get("id", ""))
		var need: int = int(ing.get("count", 0))
		var have: int = int(counts.get(ing_id, 0))
		if _inv != null and have < need:
			affordable = false
			missing[ing_id] = need - have

	return {
		"exists": true,
		"locked": not boss_reason.is_empty(),
		"boss_reason": boss_reason,
		"affordable": affordable,
		"missing": missing,
		"cost": cost_arr.duplicate(true),
	}


func select_piece(piece_id: String) -> bool:
	ensure_built()
	var clean_id: String = piece_id.strip_edges()
	var status: Dictionary = get_piece_status(clean_id)
	if not bool(status.get("exists", false)):
		return false
	if bool(status.get("locked", false)):
		var key_id: String = str(status.get("boss_reason", ""))
		var msg: String = "Locked — Requires %s" % str(BOSS_KEY_LABELS.get(key_id, key_id.replace("_", " ").capitalize()))
		_set_status(msg, COL_RED)
		piece_locked_clicked.emit(clean_id, key_id)
		return false

	_selected_piece_id = clean_id
	var rec: Dictionary = _all_pieces_by_id[clean_id]
	_footer_title.text = "Selected: %s — %s" % [str(rec.get("name", clean_id)), str(rec.get("desc", ""))]
	if bool(status.get("affordable", true)):
		_set_status("Equipped %s blueprint." % str(rec.get("name", clean_id)), COL_GREEN)
	else:
		_set_status("Selected %s (missing materials — ghost will show red)." % str(rec.get("name", clean_id)), COL_AMBER)
	piece_selected.emit(clean_id)
	refresh()
	return true


func open_panel() -> void:
	ensure_built()
	visible = true
	refresh()


func close_panel() -> void:
	visible = false


func toggle_panel() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


func refresh() -> void:
	ensure_built()
	_count_label.text = "%d / 36 Build Pieces  ·  %d Unlocked" % [_all_pieces_by_id.size(), _count_unlocked_pieces()]

	for tname: String in TAB_NAMES:
		var tbtn: Button = _tab_buttons.get(tname) as Button
		if tbtn == null:
			continue
		var is_active: bool = (tname == _active_tab)
		if is_active:
			_style_primary_button(tbtn)
		else:
			_style_secondary_button(tbtn)

	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()

	var bucket: Array = _pieces_by_tab.get(_active_tab, [])
	for rec_v: Variant in bucket:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v
		_grid.add_child(_create_piece_card(rec))


# ---------------------------------------------------------------------------
# Internal helpers
# ---------------------------------------------------------------------------

func _load_build_recipes() -> void:
	_pieces_by_tab.clear()
	_all_pieces_by_id.clear()
	for tname: String in TAB_NAMES:
		var empty_arr: Array[Dictionary] = []
		_pieces_by_tab[tname] = empty_arr

	var rdb: Variant = _get_recipe_db()
	if rdb == null or not rdb.has_method("get_build_recipes"):
		return
	var raw_list: Variant = rdb.call("get_build_recipes")
	if not (raw_list is Array):
		return

	for rec_v: Variant in (raw_list as Array):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v
		var pid: String = str(rec.get("piece_id", "")).strip_edges()
		if pid.is_empty():
			continue
		_all_pieces_by_id[pid] = rec.duplicate(true)
		var tab_name: String = _map_group_to_tab(str(rec.get("build_group", "")))
		(_pieces_by_tab[tab_name] as Array[Dictionary]).append(rec.duplicate(true))


func _map_group_to_tab(build_group: String) -> String:
	match build_group.strip_edges().to_lower():
		"wood":
			return "Wood"
		"stone":
			return "Stone"
		"station", "station_upgrade":
			return "Crafting"
		"lighting":
			return "Lighting"
		"furniture":
			return "Furniture"
		"monument":
			return "Portals"
		_:
			return "Crafting"


func _create_piece_card(rec: Dictionary) -> Button:
	var pid: String = str(rec.get("piece_id", ""))
	var dname: String = str(rec.get("name", pid))
	var status: Dictionary = get_piece_status(pid)
	var locked: bool = bool(status.get("locked", false))
	var affordable: bool = bool(status.get("affordable", true))
	var selected: bool = (pid == _selected_piece_id)

	var bg: Color = COL_CARD_LOCKED if locked else (COL_CARD_SEL if selected else COL_CARD_BG)
	var border: Color = COL_RED.darkened(0.2) if locked else (COL_BORDER_GOLD if selected else (COL_GREEN.darkened(0.25) if (_inv != null and affordable) else COL_BORDER_DIM))

	var btn := Button.new()
	btn.name = "Piece_%s" % pid
	btn.custom_minimum_size = Vector2(204, 114)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	var mod_norm: Color = Color(0.72, 0.70, 0.74, 0.88) if locked else (Color(1.16, 1.10, 0.94, 1.0) if selected else Color.WHITE)
	btn.add_theme_stylebox_override("normal", _make_tex_panel("slot_bed", 14.0, 0.0, 8.0, 6.0, mod_norm, bg, border))
	btn.add_theme_stylebox_override("hover", _make_tex_panel("slot_bed", 14.0, 0.0, 8.0, 6.0, Color(1.22, 1.18, 1.12, 1.0) if not locked else Color(0.95, 0.78, 0.78, 0.95), bg.lightened(0.08), COL_ACCENT_CYAN if not locked else COL_RED))
	btn.tooltip_text = _build_piece_tooltip(rec, status)

	var frame_ov := Panel.new()
	frame_ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if selected:
		frame_ov.add_theme_stylebox_override("panel", _make_tex_panel("slot_on", 26.0, 4.0, 0.0, 0.0, Color.WHITE, Color(0, 0, 0, 0), COL_BORDER_GOLD))
	else:
		var fc: Color = Color(0.92, 0.42, 0.40, 0.55) if locked else (Color(0.45, 0.92, 0.62, 0.68) if (_inv != null and affordable) else Color(0.92, 0.84, 0.62, 0.46))
		frame_ov.add_theme_stylebox_override("panel", _make_tex_panel("card_frame", 18.0, 0.0, 0.0, 0.0, fc, Color(0, 0, 0, 0), border))
	btn.add_child(frame_ov)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 10
	hbox.offset_right = -10
	hbox.offset_top = 8
	hbox.offset_bottom = -8
	hbox.add_theme_constant_override("separation", 10)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hbox)

	var icon_well := PanelContainer.new()
	icon_well.custom_minimum_size = Vector2(54, 54)
	icon_well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_well.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 10.0, 0.0, 4.0, 4.0, Color(0.90, 0.92, 0.98, 0.92), Color(0.05, 0.06, 0.09, 0.8), COL_BORDER_DIM))
	hbox.add_child(icon_well)

	var icon_box := Control.new()
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_well.add_child(icon_box)

	var fb := ColorRect.new()
	fb.set_anchors_preset(Control.PRESET_FULL_RECT)
	fb.color = Color.from_string(str(rec.get("icon_color", "#9AA5B4")), Color(0.6, 0.65, 0.7))
	if locked:
		fb.color = fb.color.darkened(0.55)
	fb.visible = false
	fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(fb)

	var icon_rect := _make_icon_rect(44.0)
	icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_rect.modulate = Color(0.52, 0.52, 0.58, 0.78) if locked else Color.WHITE
	icon_box.add_child(icon_rect)

	var tex: Texture2D = _get_item_icon(pid)
	if tex == null:
		tex = _get_item_icon(str(rec.get("id", "")))
	if tex != null:
		icon_rect.texture = tex
		icon_rect.visible = true
	else:
		icon_rect.visible = false
		fb.visible = true

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(vbox)

	var nm := Label.new()
	nm.text = dname
	nm.clip_text = true
	nm.add_theme_font_size_override("font_size", 12)
	nm.add_theme_color_override("font_color", COL_TEXT_MUTED if locked else (COL_GOLD_BRIGHT if selected else COL_TEXT_PRIMARY))
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(nm)

	var badge := Label.new()
	var sub_tag: String = _make_piece_tag(rec, locked, affordable)
	badge.text = sub_tag
	badge.add_theme_font_size_override("font_size", 10)
	badge.add_theme_color_override("font_color", COL_RED if locked else (COL_GREEN if (_inv != null and affordable) else (COL_AMBER if _inv != null else COL_ACCENT_CYAN)))
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(badge)

	# Cost summary
	var counts: Dictionary = _get_inv_counts()
	var cost_parts: Array[String] = []
	for ing_v: Variant in (rec.get("ingredients", []) as Array):
		if not (ing_v is Dictionary):
			continue
		var ing: Dictionary = ing_v
		var ing_id: String = str(ing.get("id", ""))
		var need: int = int(ing.get("count", 0))
		if _inv != null:
			var have: int = int(counts.get(ing_id, 0))
			cost_parts.append("%s %d/%d" % [_get_short_name(ing_id), have, need])
		else:
			cost_parts.append("%s ×%d" % [_get_short_name(ing_id), need])

	var cost_lbl := Label.new()
	cost_lbl.text = " · ".join(cost_parts)
	cost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cost_lbl.add_theme_font_size_override("font_size", 10)
	cost_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(cost_lbl)

	btn.pressed.connect(select_piece.bind(pid))
	return btn


func _make_piece_tag(rec: Dictionary, locked: bool, affordable: bool) -> String:
	if locked:
		return "LOCKED"
	var grp: String = str(rec.get("build_group", ""))
	var extra: String = ""
	if grp == "station":
		extra = "Station"
	elif grp == "station_upgrade":
		extra = "Lv+1 Upgrade"
	elif grp == "monument":
		extra = "Monument"
	if _inv != null:
		return ("%s · READY" % extra) if (affordable and not extra.is_empty()) else ("READY" if affordable else ("NEED MATS" if extra.is_empty() else "%s · MATS" % extra))
	return extra if not extra.is_empty() else str(rec.get("build_group", "")).capitalize()


func _build_piece_tooltip(rec: Dictionary, status: Dictionary) -> String:
	var lines: Array[String] = [str(rec.get("name", rec.get("piece_id", "")))]
	var desc: String = str(rec.get("desc", "")).strip_edges()
	if not desc.is_empty():
		lines.append(desc)
	var counts: Dictionary = _get_inv_counts()
	lines.append("Cost:")
	for ing_v: Variant in (rec.get("ingredients", []) as Array):
		if not (ing_v is Dictionary):
			continue
		var ing: Dictionary = ing_v
		var ing_id: String = str(ing.get("id", ""))
		var need: int = int(ing.get("count", 0))
		if _inv != null:
			lines.append("  %s: %d / %d" % [_get_item_name(ing_id), int(counts.get(ing_id, 0)), need])
		else:
			lines.append("  %s ×%d" % [_get_item_name(ing_id), need])
	if bool(status.get("locked", false)):
		var key_id: String = str(status.get("boss_reason", ""))
		lines.append("LOCKED: Requires %s" % str(BOSS_KEY_LABELS.get(key_id, key_id)))
	return "\n".join(lines)


func _count_unlocked_pieces() -> int:
	var n: int = 0
	for pid: Variant in _all_pieces_by_id.keys():
		if not bool(get_piece_status(str(pid)).get("locked", false)):
			n += 1
	return n


func _on_inv_changed() -> void:
	if visible or _built:
		refresh()


func _on_close_pressed() -> void:
	close_panel()
	close_requested.emit()


func _disconnect_inv() -> void:
	if _inv != null and is_instance_valid(_inv) and _inv.has_signal("changed"):
		if _inv.is_connected("changed", _on_inv_changed):
			_inv.disconnect("changed", _on_inv_changed)


func _get_item_db() -> Variant:
	if _item_db != null and is_instance_valid(_item_db):
		return _item_db
	_owns_item_db = false
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		for nm: String in ["Items", "ItemDB"]:
			var found: Node = (ml as SceneTree).root.get_node_or_null(nm)
			if found != null:
				_item_db = found
				if _item_db.has_method("ensure_loaded"):
					_item_db.call("ensure_loaded")
				return _item_db
	if ResourceLoader.exists(ITEM_DB_PATH):
		var sr: Resource = load(ITEM_DB_PATH)
		if sr is GDScript:
			var inst: Variant = (sr as GDScript).new()
			if inst != null:
				if inst.has_method("ensure_loaded"):
					inst.call("ensure_loaded")
				_item_db = inst
				_owns_item_db = inst is Node
				return _item_db
	return null


func _get_recipe_db() -> Variant:
	if _recipe_db != null and is_instance_valid(_recipe_db):
		return _recipe_db
	_owns_recipe_db = false
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		for nm: String in ["Recipes", "RecipeDB"]:
			var found: Node = (ml as SceneTree).root.get_node_or_null(nm)
			if found != null:
				_recipe_db = found
				if _recipe_db.has_method("ensure_loaded"):
					_recipe_db.call("ensure_loaded")
				return _recipe_db
	if ResourceLoader.exists(RECIPE_DB_PATH):
		var sr: Resource = load(RECIPE_DB_PATH)
		if sr is GDScript:
			var inst: Variant = (sr as GDScript).new()
			if inst != null:
				if inst.has_method("ensure_loaded"):
					inst.call("ensure_loaded")
				_recipe_db = inst
				_owns_recipe_db = inst is Node
				return _recipe_db
	return null


func _free_owned_dbs() -> void:
	if _owns_item_db and _item_db is Node:
		var ni: Node = _item_db
		if is_instance_valid(ni) and not ni.is_inside_tree():
			ni.free()
	_item_db = null
	_owns_item_db = false
	if _owns_recipe_db and _recipe_db is Node:
		var nr: Node = _recipe_db
		if is_instance_valid(nr) and not nr.is_inside_tree():
			nr.free()
	_recipe_db = null
	_owns_recipe_db = false


func _get_inv_counts() -> Dictionary:
	if _inv != null and _inv.has_method("get_counts_dict"):
		var raw: Variant = _inv.call("get_counts_dict")
		if raw is Dictionary:
			return raw
	return {}


func _get_item_name(item_id: String) -> String:
	var db: Variant = _get_item_db()
	if db != null and db.has_method("get_item"):
		var raw: Variant = db.call("get_item", item_id)
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			return str((raw as Dictionary).get("name", item_id))
	return item_id.replace("_", " ").capitalize()


func _get_short_name(item_id: String) -> String:
	var nm: String = _get_item_name(item_id)
	if nm.length() <= 10:
		return nm
	var parts: PackedStringArray = nm.split(" ", false)
	return parts[parts.size() - 1] if parts.size() >= 2 else nm.left(10)


func _set_status(msg: String, col: Color) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", col)


func _style_primary_button(btn: Button) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_tex_panel("btn_primary", 24.0, 0.0, 12.0, 5.0, Color.WHITE, COL_AMBER, COL_GOLD_BRIGHT, 158, 44))
	btn.add_theme_stylebox_override("hover", _make_tex_panel("btn_primary", 24.0, 0.0, 12.0, 5.0, Color(1.12, 1.08, 0.98, 1.0), COL_GOLD_BRIGHT, COL_GOLD_BRIGHT, 158, 44))
	btn.add_theme_stylebox_override("pressed", _make_tex_panel("btn_primary", 24.0, 0.0, 12.0, 5.0, Color(0.84, 0.78, 0.68, 1.0), COL_AMBER.darkened(0.2), COL_BORDER_GOLD, 158, 44))
	btn.add_theme_color_override("font_color", COL_INK_DARK)
	btn.add_theme_color_override("font_hover_color", Color(0.08, 0.05, 0.02, 1.0))
	btn.add_theme_color_override("font_pressed_color", COL_INK_DARK)


func _style_secondary_button(btn: Button) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_tex_panel("btn_secondary", 16.0, 0.0, 8.0, 4.0, Color.WHITE, Color(0.10, 0.16, 0.26, 0.96), COL_BORDER_GOLD, 176, 40))
	btn.add_theme_stylebox_override("hover", _make_tex_panel("btn_hover", 18.0, 0.0, 8.0, 4.0, Color.WHITE, Color(0.18, 0.20, 0.24, 0.98), COL_GOLD_BRIGHT, 64, 40))
	btn.add_theme_stylebox_override("pressed", _make_tex_panel("btn_down", 18.0, 0.0, 8.0, 4.0, Color.WHITE, Color(0.12, 0.10, 0.12, 0.98), COL_BORDER_GOLD, 64, 40))
	btn.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", COL_AMBER)


func _style_button(btn: Button, accent: Color) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.10, 0.13, 0.19, 0.96), accent, 1, 6, 6))
	btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.15, 0.20, 0.28, 0.98), accent.lightened(0.2), 1, 6, 6))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(Color(0.08, 0.16, 0.22, 0.98), COL_BORDER_GOLD, 2, 6, 6))
	btn.add_theme_color_override("font_color", COL_TEXT_PRIMARY)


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
	line.color = COL_BORDER_GOLD
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _make_icon_rect(px: float) -> TextureRect:
	var tr := TextureRect.new()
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


func _get_item_icon(item_id: String) -> Texture2D:
	if item_id.is_empty():
		return null
	var icons: Variant = _get_item_icons_script()
	if icons != null and icons is GDScript:
		var tex: Variant = (icons as GDScript).call("get_icon", item_id)
		if tex is Texture2D:
			return tex as Texture2D
	return null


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
	return _make_panel_style(fallback_bg, fallback_border, 1, 6, int(pad_x))


func _make_panel_style(bg: Color, border: Color, border_w: int, radius: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb
