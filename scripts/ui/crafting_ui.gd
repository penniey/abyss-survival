class_name CraftingUi
extends Control

## Station-aware Valheim-style Crafting & Level 1→4 Upgrade panel for Abyssal Vale.
## Zero active ability or mana tabs: strictly Craft + Upgrade tabs.
## Filters recipes from /root/Recipes (with lazy RecipeDB/ItemDB fallback for headless tests),
## shows green/red ingredient have/need badges, and displays boss-key unlock hints.

signal close_requested
signal item_crafted(recipe_id: String, output_id: String, count: int)
signal item_upgraded(item_id: String, new_quality: int, is_equipped: bool, location: Variant)
signal craft_failed(recipe_id: String, reason: String)
signal tab_changed(tab_index: int)

const ITEM_DB_PATH: String = "res://scripts/data/item_db.gd"
const RECIPE_DB_PATH: String = "res://scripts/data/recipe_db.gd"
const ITEM_ICONS_PATH: String = "res://scripts/ui/item_icons.gd"
const UI_TEX_DIR: String = "res://assets/textures/ui/"
const BACKPACK_SLOTS: int = 32
const EQUIP_KEYS: Array[String] = [
	"weapon",
	"shield",
	"head",
	"chest",
	"legs",
	"glider",
	"lantern",
]

const CATEGORY_FILTERS: Array[Array] = [
	["All", "all"],
	["Axes", "axes"],
	["Knives", "knives"],
	["Spears", "spears"],
	["Swords", "swords"],
	["Shields", "shields"],
	["Tools", "tools"],
	["Armor", "armor"],
	["Food", "food"],
	["Materials", "materials"],
]

const STATION_LABELS: Dictionary = {
	"hand": "Hand Crafting",
	"workbench": "Workbench",
	"campfire": "Campfire",
	"cooking_spit": "Cooking Spit",
	"kiln": "Charcoal Kiln",
	"smelter": "Smelter",
	"forge": "Forge",
	"blast_furnace": "Blast Furnace",
	"artisan": "Artisan Bench",
}

const BOSS_KEY_HINTS: Dictionary = {
	"colossus_heartstone": "Colossus Heartstone — Defeat Boss 1: Aether Colossus (Forest Dungeon Ruins)",
	"sovereign_resin_core": "Sovereign Resin Core — Defeat Boss 2: Mycelia Sovereign (Mystic Spore Jungle)",
	"crown_of_khafre": "Crown of Khafre — Defeat Boss 3: Khafre (Frostbound Peaks)",
}

const COL_BACKDROP: Color = Color(0.02, 0.03, 0.05, 0.62)
const COL_PANEL_BG: Color = Color(0.06, 0.08, 0.11, 0.96)
const COL_PANEL_INNER: Color = Color(0.09, 0.12, 0.16, 0.96)
const COL_ROW_BG: Color = Color(0.08, 0.10, 0.14, 0.95)
const COL_ROW_SEL: Color = Color(0.12, 0.25, 0.30, 0.99)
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
var _station_name: String = "hand"
var _station_level: int = 1
var _defeated_boss_keys: Array[String] = []
var _active_tab: int = 0 # 0 = Craft, 1 = Upgrade
var _show_locked: bool = true
var _category_filter: String = "all"
var _selected_recipe_id: String = ""
var _selected_upgrade_key: String = ""

var _item_db: Variant = null
var _recipe_db: Variant = null
var _owns_item_db: bool = false
var _owns_recipe_db: bool = false
var _item_icons_script: Variant = null
var _item_icons_checked: bool = false
var _ui_tex_cache: Dictionary = {}

# UI nodes
var _station_label: Label = null
var _tab_craft_btn: Button = null
var _tab_upgrade_btn: Button = null
var _locked_toggle: CheckBox = null
var _cat_bar: HBoxContainer = null
var _cat_buttons: Dictionary = {}
var _list_vbox: VBoxContainer = null
var _detail_title: Label = null
var _detail_meta: Label = null
var _detail_icon: TextureRect = null
var _detail_fallback: ColorRect = null
var _detail_desc: Label = null
var _detail_stats: Label = null
var _detail_ings_vbox: VBoxContainer = null
var _detail_lock_label: Label = null
var _action_btn: Button = null
var _status_label: Label = null

var _visible_recipes_cache: Array[Dictionary] = []
var _upgrade_entries_cache: Array[Dictionary] = []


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
	panel.name = "CraftingPanel"
	panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_panel", 56.0, 34.0, 22.0, 20.0, Color.WHITE, COL_PANEL_BG, COL_BORDER_GOLD))
	panel.custom_minimum_size = Vector2(920, 600)
	center.add_child(panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 9)
	panel.add_child(main_vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "CRAFTING & UPGRADES"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	header.add_child(title)

	_station_label = Label.new()
	_station_label.name = "StationLabel"
	_station_label.text = "Station: Hand Crafting"
	_station_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_station_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_station_label.add_theme_font_size_override("font_size", 14)
	_station_label.add_theme_color_override("font_color", COL_ACCENT_CYAN)
	header.add_child(_station_label)

	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(36, 32)
	_style_secondary_button(close_btn)
	close_btn.pressed.connect(_on_close_pressed)
	header.add_child(close_btn)

	main_vbox.add_child(_make_divider())

	# Primary tabs + Show Locked toggle
	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 8)
	main_vbox.add_child(tabs_row)

	_tab_craft_btn = Button.new()
	_tab_craft_btn.name = "TabCraft"
	_tab_craft_btn.text = "Craft"
	_tab_craft_btn.custom_minimum_size = Vector2(150, 36)
	_tab_craft_btn.pressed.connect(set_active_tab.bind(0))
	tabs_row.add_child(_tab_craft_btn)

	_tab_upgrade_btn = Button.new()
	_tab_upgrade_btn.name = "TabUpgrade"
	_tab_upgrade_btn.text = "Upgrade (Lv 1→4)"
	_tab_upgrade_btn.custom_minimum_size = Vector2(190, 36)
	_tab_upgrade_btn.pressed.connect(set_active_tab.bind(1))
	tabs_row.add_child(_tab_upgrade_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_row.add_child(spacer)

	_locked_toggle = CheckBox.new()
	_locked_toggle.name = "ShowLockedCheck"
	_locked_toggle.text = "Show Locked"
	_locked_toggle.button_pressed = true
	_locked_toggle.focus_mode = Control.FOCUS_NONE
	_locked_toggle.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	_locked_toggle.toggled.connect(_on_show_locked_toggled)
	tabs_row.add_child(_locked_toggle)

	# Melee-only category filter pill strip
	_cat_bar = HBoxContainer.new()
	_cat_bar.name = "CategoryFilterBar"
	_cat_bar.add_theme_constant_override("separation", 5)
	main_vbox.add_child(_cat_bar)

	_cat_buttons.clear()
	for entry: Array in CATEGORY_FILTERS:
		var cname: String = str(entry[0])
		var ckey: String = str(entry[1])
		var cbtn := Button.new()
		cbtn.name = "Filter_%s" % ckey
		cbtn.text = cname
		cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cbtn.custom_minimum_size = Vector2(0, 29)
		cbtn.add_theme_font_size_override("font_size", 11)
		cbtn.pressed.connect(set_category_filter.bind(ckey))
		_cat_bar.add_child(cbtn)
		_cat_buttons[ckey] = cbtn

	# Body: List | Details
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	main_vbox.add_child(body)

	var list_panel := PanelContainer.new()
	list_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 10.0, 10.0, Color.WHITE, COL_PANEL_INNER, COL_BORDER_DIM))
	list_panel.custom_minimum_size = Vector2(430, 370)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(list_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_panel.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.name = "RecipeList"
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_list_vbox)

	# Detail pane
	var detail_panel := PanelContainer.new()
	detail_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 16.0, 14.0, Color.WHITE, COL_PANEL_INNER, COL_BORDER_DIM))
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(detail_panel)

	var d_vbox := VBoxContainer.new()
	d_vbox.add_theme_constant_override("separation", 10)
	detail_panel.add_child(d_vbox)

	var d_top := HBoxContainer.new()
	d_top.add_theme_constant_override("separation", 12)
	d_vbox.add_child(d_top)

	var icon_pedestal := PanelContainer.new()
	icon_pedestal.custom_minimum_size = Vector2(68, 68)
	icon_pedestal.add_theme_stylebox_override("panel", _make_tex_panel("slot_bed", 14.0, 0.0, 6.0, 6.0, Color.WHITE, COL_ROW_BG, COL_BORDER_GOLD))
	d_top.add_child(icon_pedestal)

	var ped_frame := Panel.new()
	ped_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	ped_frame.add_theme_stylebox_override("panel", _make_tex_panel("card_frame", 18.0, 0.0, 0.0, 0.0, Color.WHITE, Color(0, 0, 0, 0), COL_BORDER_GOLD))
	ped_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_pedestal.add_child(ped_frame)

	var icon_holder := Control.new()
	icon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_pedestal.add_child(icon_holder)

	_detail_fallback = ColorRect.new()
	_detail_fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
	_detail_fallback.color = Color(0.18, 0.22, 0.28, 0.6)
	_detail_fallback.visible = false
	_detail_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_holder.add_child(_detail_fallback)

	_detail_icon = _make_icon_rect(54.0)
	_detail_icon.name = "DetailIcon"
	_detail_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_detail_icon.visible = false
	icon_holder.add_child(_detail_icon)

	var d_title_box := VBoxContainer.new()
	d_title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	d_top.add_child(d_title_box)

	_detail_title = Label.new()
	_detail_title.name = "DetailTitle"
	_detail_title.text = "Select a recipe"
	_detail_title.add_theme_font_size_override("font_size", 18)
	_detail_title.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	d_title_box.add_child(_detail_title)

	_detail_meta = Label.new()
	_detail_meta.text = ""
	_detail_meta.add_theme_font_size_override("font_size", 12)
	_detail_meta.add_theme_color_override("font_color", COL_ACCENT_CYAN)
	d_title_box.add_child(_detail_meta)

	_detail_desc = Label.new()
	_detail_desc.text = ""
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.add_theme_font_size_override("font_size", 13)
	_detail_desc.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	d_vbox.add_child(_detail_desc)

	_detail_stats = Label.new()
	_detail_stats.text = ""
	_detail_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_stats.add_theme_font_size_override("font_size", 12)
	_detail_stats.add_theme_color_override("font_color", COL_GREEN)
	d_vbox.add_child(_detail_stats)

	var ing_hdr := Label.new()
	ing_hdr.text = "INGREDIENTS (HAVE / NEED)"
	ing_hdr.add_theme_font_size_override("font_size", 11)
	ing_hdr.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	d_vbox.add_child(ing_hdr)

	_detail_ings_vbox = VBoxContainer.new()
	_detail_ings_vbox.name = "IngredientBadges"
	_detail_ings_vbox.add_theme_constant_override("separation", 6)
	_detail_ings_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	d_vbox.add_child(_detail_ings_vbox)

	_detail_lock_label = Label.new()
	_detail_lock_label.name = "LockHintLabel"
	_detail_lock_label.visible = false
	_detail_lock_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_lock_label.add_theme_font_size_override("font_size", 12)
	_detail_lock_label.add_theme_color_override("font_color", COL_AMBER)
	d_vbox.add_child(_detail_lock_label)

	_action_btn = Button.new()
	_action_btn.name = "ActionBtn"
	_action_btn.text = "Craft"
	_action_btn.custom_minimum_size = Vector2(0, 48)
	_action_btn.add_theme_font_size_override("font_size", 15)
	_style_primary_button(_action_btn)
	_action_btn.pressed.connect(_on_action_pressed)
	d_vbox.add_child(_action_btn)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", COL_TEXT_MUTED)
	main_vbox.add_child(_status_label)


func bind_context(
	inv: Variant,
	station_name: String = "hand",
	station_level: int = 1,
	defeated_boss_keys: Array = []
) -> void:
	ensure_built()
	_disconnect_inv()
	_inv = inv
	_station_name = station_name.strip_edges().to_lower()
	if _station_name.is_empty():
		_station_name = "hand"
	if _station_name == "artisan_bench":
		_station_name = "artisan"
	_station_level = maxi(1, station_level)
	_defeated_boss_keys.clear()
	for k: Variant in defeated_boss_keys:
		var ks: String = str(k).strip_edges()
		if not ks.is_empty() and not _defeated_boss_keys.has(ks):
			_defeated_boss_keys.append(ks)
	if _inv != null and is_instance_valid(_inv) and _inv.has_signal("changed"):
		_inv.connect("changed", _on_inv_changed)
	refresh()


func set_active_tab(tab_idx: int) -> void:
	ensure_built()
	_active_tab = clampi(tab_idx, 0, 1)
	if _cat_bar != null:
		_cat_bar.visible = (_active_tab == 0)
	tab_changed.emit(_active_tab)
	refresh()


func set_show_locked(enabled: bool) -> void:
	ensure_built()
	_show_locked = enabled
	if _locked_toggle != null:
		_locked_toggle.set_pressed_no_signal(enabled)
	refresh()


func set_category_filter(cat: String) -> void:
	ensure_built()
	_category_filter = _normalize_filter_key(cat)
	refresh()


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


func get_visible_recipes() -> Array[Dictionary]:
	return _visible_recipes_cache.duplicate(true)


func get_upgradeable_entries() -> Array[Dictionary]:
	return _upgrade_entries_cache.duplicate(true)


func get_boss_key_hint(key_id: String) -> String:
	return str(BOSS_KEY_HINTS.get(key_id, "Defeat the guardian holding %s." % key_id.replace("_", " ").capitalize()))


func select_recipe(recipe_id: String) -> bool:
	ensure_built()
	for rec: Dictionary in _visible_recipes_cache:
		if str(rec.get("id", "")) == recipe_id:
			_selected_recipe_id = recipe_id
			_refresh_detail()
			_refresh_list_selection()
			return true
	return false


func refresh() -> void:
	ensure_built()
	var st_display: String = str(STATION_LABELS.get(_station_name, _station_name.replace("_", " ").capitalize()))
	_station_label.text = (
		"Station: %s" % st_display
		if _station_name == "hand"
		else "Station: %s (Lv %d)" % [st_display, _station_level]
	)
	if _active_tab == 0:
		_style_primary_button(_tab_craft_btn)
		_style_secondary_button(_tab_upgrade_btn)
	else:
		_style_secondary_button(_tab_craft_btn)
		_style_primary_button(_tab_upgrade_btn)

	for ckey: Variant in _cat_buttons.keys():
		var cbtn: Button = _cat_buttons[ckey] as Button
		if cbtn == null:
			continue
		if str(ckey) == _category_filter:
			_style_primary_button(cbtn)
		else:
			_style_secondary_button(cbtn)

	_rebuild_list()
	_refresh_detail()


func craft_recipe(recipe_id: String) -> Dictionary:
	ensure_built()
	if _inv == null:
		craft_failed.emit(recipe_id, "no_inventory")
		return {"ok": false, "reason": "no_inventory"}
	var rdb: Variant = _get_recipe_db()
	if rdb == null:
		craft_failed.emit(recipe_id, "no_recipe_db")
		return {"ok": false, "reason": "no_recipe_db"}
	var rec: Dictionary = rdb.call("get_recipe", recipe_id)
	if rec.is_empty():
		craft_failed.emit(recipe_id, "missing_recipe")
		return {"ok": false, "reason": "missing_recipe"}

	var counts: Dictionary = _get_inv_counts()
	var reason: String = str(rdb.call("get_locked_reason", recipe_id, counts, _station_name, _station_level, _defeated_boss_keys))
	if not reason.is_empty():
		_set_status(_humanize_lock_reason(reason), COL_RED)
		craft_failed.emit(recipe_id, reason)
		return {"ok": false, "reason": reason}

	var out_id: String = str(rec.get("output", "")).strip_edges()
	var out_cnt: int = maxi(1, int(rec.get("output_count", 1)))
	if out_id.is_empty():
		craft_failed.emit(recipe_id, "no_output")
		return {"ok": false, "reason": "no_output"}

	var cost_map: Dictionary = rdb.call("get_ingredients_map", recipe_id)
	if not bool(_inv.call("consume_items", cost_map)):
		craft_failed.emit(recipe_id, "missing_ingredients")
		return {"ok": false, "reason": "missing_ingredients"}

	var max_dur: float = _get_item_max_durability(out_id, 1)
	var leftover: int = int(_inv.call("add_item", out_id, out_cnt, 1, max_dur))
	if leftover == out_cnt:
		# Full refund if zero output fit in backpack.
		for k: Variant in cost_map.keys():
			_inv.call("add_item", str(k), int(cost_map[k]), 1, 100.0)
		_set_status("Backpack is full — ingredients refunded.", COL_RED)
		craft_failed.emit(recipe_id, "inventory_full")
		return {"ok": false, "reason": "inventory_full"}

	var made: int = out_cnt - leftover
	item_crafted.emit(recipe_id, out_id, made)
	_set_status("Crafted %s ×%d." % [_get_item_name(out_id), made], COL_GREEN)
	refresh()
	return {"ok": true, "recipe_id": recipe_id, "output": out_id, "count": made, "leftover": leftover}


func upgrade_entry(is_equipped: bool, key_or_slot: Variant) -> Dictionary:
	ensure_built()
	if _inv == null:
		return {"ok": false, "reason": "no_inventory"}
	var rdb: Variant = _get_recipe_db()
	if rdb == null:
		return {"ok": false, "reason": "no_recipe_db"}

	var stack: Dictionary = {}
	if is_equipped:
		stack = _inv.call("get_equipped", str(key_or_slot))
	else:
		stack = _inv.call("get_slot", int(key_or_slot))
	if stack.is_empty():
		return {"ok": false, "reason": "empty_slot"}

	var item_id: String = str(stack.get("item_id", ""))
	var cur_q: int = int(stack.get("quality", 1))
	var info: Dictionary = _evaluate_upgrade(item_id, cur_q)
	if not bool(info.get("can_upgrade", false)):
		var r: String = str(info.get("reason", "cannot_upgrade"))
		_set_status(_humanize_lock_reason(r), COL_RED)
		return {"ok": false, "reason": r}

	var cost_map: Dictionary = {}
	for ing: Dictionary in (info.get("cost", []) as Array):
		cost_map[str(ing.get("id", ""))] = int(ing.get("count", 0))
	if not bool(_inv.call("consume_items", cost_map)):
		return {"ok": false, "reason": "missing_ingredients"}

	var next_q: int = cur_q + 1
	var new_max_dur: float = _get_item_max_durability(item_id, next_q)
	if is_equipped:
		var eq_dict: Variant = _inv.get("equipment")
		if eq_dict is Dictionary:
			var ek: String = str(key_or_slot)
			var target: Dictionary = (eq_dict as Dictionary)[ek]
			target["quality"] = next_q
			target["durability"] = new_max_dur
			if _inv.has_signal("equipment_changed"):
				_inv.emit_signal("equipment_changed", ek)
	else:
		var slots_arr: Variant = _inv.get("slots")
		var sidx: int = int(key_or_slot)
		if slots_arr is Array and sidx >= 0 and sidx < (slots_arr as Array).size():
			var s_target: Dictionary = (slots_arr as Array)[sidx]
			s_target["quality"] = next_q
			s_target["durability"] = new_max_dur
	if _inv.has_signal("changed"):
		_inv.emit_signal("changed")

	item_upgraded.emit(item_id, next_q, is_equipped, key_or_slot)
	_set_status("Upgraded %s to Lv %d!" % [_get_item_name(item_id), next_q], COL_GREEN)
	refresh()
	return {"ok": true, "item_id": item_id, "quality": next_q}


# ---------------------------------------------------------------------------
# List & detail construction
# ---------------------------------------------------------------------------

func _rebuild_list() -> void:
	for child: Node in _list_vbox.get_children():
		_list_vbox.remove_child(child)
		child.queue_free()

	if _active_tab == 0:
		_rebuild_craft_list()
	else:
		_rebuild_upgrade_list()


func _rebuild_craft_list() -> void:
	_visible_recipes_cache.clear()
	var rdb: Variant = _get_recipe_db()
	if rdb == null:
		return
	var counts: Dictionary = _get_inv_counts()
	var station_recs: Array = rdb.call("get_by_station", _station_name, 99)

	var ready_rows: Array[Dictionary] = []
	var missing_rows: Array[Dictionary] = []
	var locked_rows: Array[Dictionary] = []

	for rec_v: Variant in station_recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v
		# Automatically hide melee-only-hidden (bow/arrow) recipes in live UI
		if bool(rec.get("melee_only_hidden", false)):
			continue
		var cat: String = str(rec.get("category", "")).to_lower()
		if cat == "build":
			continue
		var out_id_check: String = str(rec.get("output", ""))
		if not _matches_category_filter(cat, out_id_check):
			continue
		var rid: String = str(rec.get("id", ""))
		var reason: String = str(rdb.call("get_locked_reason", rid, counts, _station_name, _station_level, _defeated_boss_keys))
		var is_hard_locked: bool = reason.begins_with("boss_key:") or reason.begins_with("station")
		if is_hard_locked and not _show_locked:
			continue
		var entry: Dictionary = rec.duplicate(true)
		entry["_lock_reason"] = reason
		entry["_hard_locked"] = is_hard_locked
		if reason.is_empty():
			ready_rows.append(entry)
		elif is_hard_locked:
			locked_rows.append(entry)
		else:
			missing_rows.append(entry)

	_visible_recipes_cache.append_array(ready_rows)
	_visible_recipes_cache.append_array(missing_rows)
	_visible_recipes_cache.append_array(locked_rows)

	if _visible_recipes_cache.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No recipes available for this station / filter."
		empty_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
		_list_vbox.add_child(empty_lbl)
		_selected_recipe_id = ""
		return

	var has_sel: bool = false
	for rec: Dictionary in _visible_recipes_cache:
		if str(rec.get("id", "")) == _selected_recipe_id:
			has_sel = true
			break
	if not has_sel:
		_selected_recipe_id = str(_visible_recipes_cache[0].get("id", ""))

	for rec: Dictionary in _visible_recipes_cache:
		var rid: String = str(rec.get("id", ""))
		var out_id: String = str(rec.get("output", ""))
		var out_cnt: int = maxi(1, int(rec.get("output_count", 1)))
		var reason: String = str(rec.get("_lock_reason", ""))
		var hard_locked: bool = bool(rec.get("_hard_locked", false))
		var badge_col: Color = COL_GREEN if reason.is_empty() else (COL_RED if hard_locked else COL_AMBER)
		var badge_text: String = "CRAFT" if reason.is_empty() else ("LOCKED" if hard_locked else "MATS")
		var row_btn := _make_list_row(
			rid,
			out_id,
			"%s%s" % [str(rec.get("name", out_id)), (" ×%d" % out_cnt) if out_cnt > 1 else ""],
			"Lv %d · %s" % [maxi(1, int(rec.get("station_level", 1))), str(rec.get("category", "")).replace("_", " ").capitalize()],
			_get_item_color(out_id),
			badge_text,
			badge_col,
			rid == _selected_recipe_id,
			_humanize_lock_reason(reason) if not reason.is_empty() else "Ready to craft"
		)
		row_btn.pressed.connect(_on_craft_row_selected.bind(rid))
		_list_vbox.add_child(row_btn)


func _rebuild_upgrade_list() -> void:
	_upgrade_entries_cache.clear()
	if _inv == null:
		var no_inv := Label.new()
		no_inv.text = "No inventory bound."
		no_inv.add_theme_color_override("font_color", COL_TEXT_MUTED)
		_list_vbox.add_child(no_inv)
		return

	# Scan equipped gear first, then backpack items.
	for ek: String in EQUIP_KEYS:
		var eq: Dictionary = _inv.call("get_equipped", ek)
		if eq.is_empty():
			continue
		var entry: Dictionary = _make_upgrade_cache_entry(eq, true, ek)
		if not entry.is_empty():
			_upgrade_entries_cache.append(entry)

	for sidx: int in range(BACKPACK_SLOTS):
		var sl: Dictionary = _inv.call("get_slot", sidx)
		if sl.is_empty():
			continue
		var entry: Dictionary = _make_upgrade_cache_entry(sl, false, sidx)
		if not entry.is_empty():
			_upgrade_entries_cache.append(entry)

	if _upgrade_entries_cache.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No upgradeable weapons, tools, armor, gliders, or lanterns carried."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
		_list_vbox.add_child(empty_lbl)
		_selected_upgrade_key = ""
		return

	var has_sel: bool = false
	for e: Dictionary in _upgrade_entries_cache:
		if str(e.get("uid", "")) == _selected_upgrade_key:
			has_sel = true
			break
	if not has_sel:
		_selected_upgrade_key = str(_upgrade_entries_cache[0].get("uid", ""))

	for e: Dictionary in _upgrade_entries_cache:
		var uid: String = str(e.get("uid", ""))
		var item_id: String = str(e.get("item_id", ""))
		var cur_q: int = int(e.get("quality", 1))
		var max_q: int = int(e.get("max_quality", 1))
		var can_u: bool = bool(e.get("can_upgrade", false))
		var reason: String = str(e.get("reason", ""))
		var loc_tag: String = "Equipped" if bool(e.get("is_equipped", false)) else "Slot %d" % (int(e.get("location", 0)) + 1)
		var badge_text: String = "MAX" if cur_q >= max_q else ("UPG" if can_u else "LOCK")
		var badge_col: Color = COL_BORDER_GOLD if cur_q >= max_q else (COL_GREEN if can_u else COL_RED)
		var row_btn := _make_list_row(
			uid,
			item_id,
			"%s (Lv %d→%s)" % [_get_item_name(item_id), cur_q, ("MAX" if cur_q >= max_q else str(cur_q + 1))],
			"%s · %s" % [loc_tag, str(STATION_LABELS.get(str(e.get("station", "hand")), str(e.get("station", "hand"))))],
			_get_item_color(item_id),
			badge_text,
			badge_col,
			uid == _selected_upgrade_key,
			_humanize_lock_reason(reason) if not reason.is_empty() else "Ready to upgrade"
		)
		row_btn.pressed.connect(_on_upgrade_row_selected.bind(uid))
		_list_vbox.add_child(row_btn)


func _refresh_detail() -> void:
	for child: Node in _detail_ings_vbox.get_children():
		_detail_ings_vbox.remove_child(child)
		child.queue_free()

	if _active_tab == 0:
		_refresh_craft_detail()
	else:
		_refresh_upgrade_detail()


func _refresh_craft_detail() -> void:
	var rec: Dictionary = {}
	for r: Dictionary in _visible_recipes_cache:
		if str(r.get("id", "")) == _selected_recipe_id:
			rec = r
			break
	if rec.is_empty():
		_detail_icon.texture = null
		_detail_icon.visible = false
		_detail_fallback.visible = false
		_detail_title.text = "No recipe selected"
		_detail_meta.text = ""
		_detail_desc.text = ""
		_detail_stats.text = ""
		_detail_lock_label.visible = false
		_action_btn.text = "Craft"
		_action_btn.disabled = true
		_action_btn.tooltip_text = ""
		return

	var out_id: String = str(rec.get("output", ""))
	var out_cnt: int = maxi(1, int(rec.get("output_count", 1)))
	var reason: String = str(rec.get("_lock_reason", ""))
	var st_name: String = str(STATION_LABELS.get(str(rec.get("station", "hand")), str(rec.get("station", "hand"))))
	var st_lv: int = int(rec.get("station_level", 0))

	_apply_detail_icon(out_id)
	_detail_title.text = "%s%s" % [str(rec.get("name", out_id)), (" ×%d" % out_cnt) if out_cnt > 1 else ""]
	_detail_meta.text = "%s%s · %s" % [
		st_name,
		(" Lv %d" % st_lv) if st_lv > 0 else "",
		str(rec.get("category", "")).replace("_", " ").capitalize(),
	]
	_detail_desc.text = str(rec.get("desc", ""))
	_detail_stats.text = _format_item_stats(out_id, 1)

	var counts: Dictionary = _get_inv_counts()
	var ings: Variant = rec.get("ingredients", [])
	if ings is Array:
		for ing_v: Variant in (ings as Array):
			if not (ing_v is Dictionary):
				continue
			var ing: Dictionary = ing_v
			var ing_id: String = str(ing.get("id", ""))
			var need: int = int(ing.get("count", 0))
			var have: int = int(counts.get(ing_id, 0))
			_detail_ings_vbox.add_child(_make_ingredient_badge(ing_id, have, need))

	if reason.is_empty():
		_detail_lock_label.visible = false
		_action_btn.text = "Craft %s" % _get_item_name(out_id)
		_action_btn.disabled = false
		_action_btn.tooltip_text = "Consume ingredients and craft this item."
	else:
		var hint: String = _humanize_lock_reason(reason)
		_detail_lock_label.visible = true
		_detail_lock_label.text = hint
		_detail_lock_label.add_theme_color_override("font_color", COL_RED if reason.begins_with("boss_key:") or reason.begins_with("station") else COL_AMBER)
		_action_btn.text = "Locked" if reason.begins_with("boss_key:") or reason.begins_with("station") else "Missing Ingredients"
		_action_btn.disabled = true
		_action_btn.tooltip_text = hint


func _refresh_upgrade_detail() -> void:
	var entry: Dictionary = {}
	for e: Dictionary in _upgrade_entries_cache:
		if str(e.get("uid", "")) == _selected_upgrade_key:
			entry = e
			break
	if entry.is_empty():
		_detail_icon.texture = null
		_detail_icon.visible = false
		_detail_fallback.visible = false
		_detail_title.text = "No item selected"
		_detail_meta.text = ""
		_detail_desc.text = ""
		_detail_stats.text = ""
		_detail_lock_label.visible = false
		_action_btn.text = "Upgrade"
		_action_btn.disabled = true
		_action_btn.tooltip_text = ""
		return

	var item_id: String = str(entry.get("item_id", ""))
	var cur_q: int = int(entry.get("quality", 1))
	var max_q: int = int(entry.get("max_quality", 4))
	var can_u: bool = bool(entry.get("can_upgrade", false))
	var reason: String = str(entry.get("reason", ""))
	var req_st: String = str(STATION_LABELS.get(str(entry.get("station", "hand")), str(entry.get("station", "hand"))))
	var req_lv: int = int(entry.get("req_station_level", 1))

	_apply_detail_icon(item_id)
	_detail_title.text = "%s (Lv %d / %d)" % [_get_item_name(item_id), cur_q, max_q]
	_detail_meta.text = "Requires %s Lv %d" % [req_st, req_lv] if cur_q < max_q else "Maximum Upgrade Reached"
	var def: Dictionary = _get_item_def(item_id)
	_detail_desc.text = str(def.get("desc", ""))
	_detail_stats.text = (
		_format_upgrade_stat_delta(item_id, cur_q, cur_q + 1)
		if cur_q < max_q
		else _format_item_stats(item_id, cur_q)
	)

	var counts: Dictionary = _get_inv_counts()
	for ing: Dictionary in (entry.get("cost", []) as Array):
		var ing_id: String = str(ing.get("id", ""))
		var need: int = int(ing.get("count", 0))
		var have: int = int(counts.get(ing_id, 0))
		_detail_ings_vbox.add_child(_make_ingredient_badge(ing_id, have, need))

	if cur_q >= max_q:
		_detail_lock_label.visible = true
		_detail_lock_label.text = "Item is already at max quality (Lv %d)." % max_q
		_detail_lock_label.add_theme_color_override("font_color", COL_BORDER_GOLD)
		_action_btn.text = "Max Level"
		_action_btn.disabled = true
		_action_btn.tooltip_text = ""
	elif can_u:
		_detail_lock_label.visible = false
		_action_btn.text = "Upgrade to Lv %d" % (cur_q + 1)
		_action_btn.disabled = false
		_action_btn.tooltip_text = "Upgrade quality and restore durability to full."
	else:
		var hint: String = _humanize_lock_reason(reason)
		_detail_lock_label.visible = true
		_detail_lock_label.text = hint
		_detail_lock_label.add_theme_color_override("font_color", COL_RED if reason.begins_with("boss_key:") or reason.begins_with("station") else COL_AMBER)
		_action_btn.text = "Cannot Upgrade"
		_action_btn.disabled = true
		_action_btn.tooltip_text = hint


func _make_list_row(
	uid: String,
	item_id: String,
	title_text: String,
	sub_text: String,
	swatch_col: Color,
	badge_text: String,
	badge_col: Color,
	selected: bool,
	tip: String
) -> Button:
	var btn := Button.new()
	btn.name = "Row_%s" % uid
	btn.custom_minimum_size = Vector2(0, 52)
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = tip
	btn.add_theme_stylebox_override("normal", _make_tex_panel("slot_bed", 14.0, 0.0, 6.0, 4.0, Color(1.16, 1.10, 0.96, 1.0) if selected else Color.WHITE, COL_ROW_SEL if selected else COL_ROW_BG, COL_ACCENT_CYAN if selected else COL_BORDER_DIM))
	btn.add_theme_stylebox_override("hover", _make_tex_panel("slot_bed", 14.0, 0.0, 6.0, 4.0, Color(1.22, 1.18, 1.10, 1.0), Color(0.14, 0.19, 0.26, 0.98), COL_BORDER_GOLD))

	var frame_ov := Panel.new()
	frame_ov.name = "CardFrameOv"
	frame_ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_ov.add_theme_stylebox_override("panel", _make_tex_panel("slot_on" if selected else "card_frame", 24.0 if selected else 18.0, 2.0 if selected else 0.0, 0.0, 0.0, Color.WHITE if selected else Color(0.92, 0.84, 0.66, 0.35), Color(0, 0, 0, 0), COL_BORDER_GOLD))
	btn.add_child(frame_ov)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 10
	hbox.offset_right = -10
	hbox.offset_top = 5
	hbox.offset_bottom = -5
	hbox.add_theme_constant_override("separation", 10)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hbox)

	var icon_box := Control.new()
	icon_box.custom_minimum_size = Vector2(36, 36)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(icon_box)

	var fb := ColorRect.new()
	fb.set_anchors_preset(Control.PRESET_FULL_RECT)
	fb.color = swatch_col
	fb.visible = false
	fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(fb)

	var ic := _make_icon_rect(36.0)
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_box.add_child(ic)
	_apply_icon(ic, fb, item_id)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(vb)

	var tl := Label.new()
	tl.text = title_text
	tl.clip_text = true
	tl.add_theme_font_size_override("font_size", 13)
	tl.add_theme_color_override("font_color", COL_GOLD_BRIGHT if selected else COL_TEXT_PRIMARY)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(tl)

	var sl := Label.new()
	sl.text = sub_text
	sl.clip_text = true
	sl.add_theme_font_size_override("font_size", 11)
	sl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sl)

	var bl := Label.new()
	bl.text = badge_text
	bl.custom_minimum_size = Vector2(54, 0)
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bl.add_theme_font_size_override("font_size", 11)
	bl.add_theme_color_override("font_color", badge_col)
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(bl)
	return btn


func _make_ingredient_badge(ing_id: String, have: int, need: int) -> PanelContainer:
	var ok: bool = have >= need
	var col: Color = COL_GREEN if ok else COL_RED
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _make_tex_panel("slot_bed", 12.0, 0.0, 8.0, 5.0, Color.WHITE, Color(0.07, 0.09, 0.13, 0.96), col.darkened(0.25)))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	pc.add_child(hb)

	var icon_box := Control.new()
	icon_box.custom_minimum_size = Vector2(24, 24)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(icon_box)

	var fb := ColorRect.new()
	fb.set_anchors_preset(Control.PRESET_FULL_RECT)
	fb.color = _get_item_color(ing_id)
	fb.visible = false
	icon_box.add_child(fb)

	var ic := _make_icon_rect(24.0)
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_box.add_child(ic)
	_apply_icon(ic, fb, ing_id)

	var nm := Label.new()
	nm.text = _get_item_name(ing_id)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 13)
	nm.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	hb.add_child(nm)

	var ratio := Label.new()
	ratio.text = "%d / %d" % [have, need]
	ratio.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ratio.add_theme_font_size_override("font_size", 13)
	ratio.add_theme_color_override("font_color", col)
	hb.add_child(ratio)
	return pc


func _refresh_list_selection() -> void:
	for i: int in range(_list_vbox.get_child_count()):
		var btn: Button = _list_vbox.get_child(i) as Button
		if btn == null:
			continue
		var target_name: String = "Row_%s" % (_selected_recipe_id if _active_tab == 0 else _selected_upgrade_key)
		var sel: bool = btn.name == target_name
		btn.add_theme_stylebox_override("normal", _make_tex_panel("slot_bed", 14.0, 0.0, 6.0, 4.0, Color(1.16, 1.10, 0.96, 1.0) if sel else Color.WHITE, COL_ROW_SEL if sel else COL_ROW_BG, COL_ACCENT_CYAN if sel else COL_BORDER_DIM))
		var fov: Panel = btn.get_node_or_null("CardFrameOv") as Panel
		if fov != null:
			fov.add_theme_stylebox_override("panel", _make_tex_panel("slot_on" if sel else "card_frame", 24.0 if sel else 18.0, 2.0 if sel else 0.0, 0.0, 0.0, Color.WHITE if sel else Color(0.92, 0.84, 0.66, 0.35), Color(0, 0, 0, 0), COL_BORDER_GOLD))


# ---------------------------------------------------------------------------
# Signal handlers
# ---------------------------------------------------------------------------

func _on_craft_row_selected(rid: String) -> void:
	_selected_recipe_id = rid
	_refresh_detail()
	_refresh_list_selection()


func _on_upgrade_row_selected(uid: String) -> void:
	_selected_upgrade_key = uid
	_refresh_detail()
	_refresh_list_selection()


func _on_action_pressed() -> void:
	if _active_tab == 0:
		if not _selected_recipe_id.is_empty():
			craft_recipe(_selected_recipe_id)
	else:
		for e: Dictionary in _upgrade_entries_cache:
			if str(e.get("uid", "")) == _selected_upgrade_key:
				upgrade_entry(bool(e.get("is_equipped", false)), e.get("location"))
				return


func _on_show_locked_toggled(toggled_on: bool) -> void:
	_show_locked = toggled_on
	refresh()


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


# ---------------------------------------------------------------------------
# Upgrade evaluation & DB helpers (mirrors RecipeDB.can_upgrade exactly)
# ---------------------------------------------------------------------------

func _make_upgrade_cache_entry(stack: Dictionary, is_equipped: bool, location: Variant) -> Dictionary:
	var item_id: String = str(stack.get("item_id", "")).strip_edges()
	var cur_q: int = int(stack.get("quality", 1))
	var rdb: Variant = _get_recipe_db()
	if rdb == null or item_id.is_empty():
		return {}
	var recs: Array = rdb.call("get_recipes_for_output", item_id)
	if recs.is_empty():
		return {}
	var any_visible: bool = false
	var best_max_q: int = 1
	for r_v: Variant in recs:
		if r_v is Dictionary:
			var rd: Dictionary = r_v as Dictionary
			if not bool(rd.get("melee_only_hidden", false)):
				any_visible = true
				best_max_q = maxi(best_max_q, int(rd.get("max_quality", 1)))
	if not any_visible or best_max_q <= 1:
		return {}
	var eval: Dictionary = _evaluate_upgrade(item_id, cur_q)
	eval["uid"] = "%s_%s" % ["eq" if is_equipped else "bag", str(location)]
	eval["item_id"] = item_id
	eval["quality"] = cur_q
	eval["max_quality"] = best_max_q
	eval["is_equipped"] = is_equipped
	eval["location"] = location
	return eval


func _evaluate_upgrade(item_id: String, current_quality: int) -> Dictionary:
	var rdb: Variant = _get_recipe_db()
	if rdb == null:
		return {"can_upgrade": false, "reason": "no_recipe_db", "cost": [], "station": "hand", "req_station_level": 1}
	var recs: Array = rdb.call("get_recipes_for_output", item_id)
	if recs.is_empty():
		return {"can_upgrade": false, "reason": "not_upgradeable", "cost": [], "station": "hand", "req_station_level": 1}
	var rec: Dictionary = recs[0]
	var max_q: int = int(rec.get("max_quality", 1))
	var req_station: String = str(rec.get("station", "hand")).to_lower()
	var req_level: int = 1 if req_station == "hand" else maxi(int(rec.get("station_level", 0)), mini(current_quality, 3))
	if current_quality >= max_q:
		return {"can_upgrade": false, "reason": "max_quality", "cost": [], "station": req_station, "req_station_level": req_level}

	var cost: Array = rdb.call("get_upgrade_cost", item_id, current_quality)
	if cost.is_empty():
		return {"can_upgrade": false, "reason": "no_upgrade_cost", "cost": [], "station": req_station, "req_station_level": req_level}

	var counts: Dictionary = _get_inv_counts()
	if req_station != "hand":
		if _station_name != req_station:
			return {"can_upgrade": false, "reason": "station:%s" % req_station, "cost": cost, "station": req_station, "req_station_level": req_level}
		if _station_level < req_level:
			return {"can_upgrade": false, "reason": "station_level:%s:%d" % [req_station, req_level], "cost": cost, "station": req_station, "req_station_level": req_level}

	for bk_v: Variant in (rec.get("boss_keys_required", []) as Array):
		var bk: String = str(bk_v)
		if not _defeated_boss_keys.has(bk):
			return {"can_upgrade": false, "reason": "boss_key:%s" % bk, "cost": cost, "station": req_station, "req_station_level": req_level}

	for ing_v: Variant in cost:
		var ing: Dictionary = ing_v
		var ing_id: String = str(ing.get("id", ""))
		var need: int = int(ing.get("count", 0))
		var have: int = int(counts.get(ing_id, 0))
		if have < need:
			return {"can_upgrade": false, "reason": "ingredient:%s:%d/%d" % [ing_id, have, need], "cost": cost, "station": req_station, "req_station_level": req_level}

	return {"can_upgrade": true, "reason": "", "cost": cost, "station": req_station, "req_station_level": req_level}


func _normalize_filter_key(cat: String) -> String:
	var c: String = cat.strip_edges().to_lower()
	match c:
		"", "all":
			return "all"
		"axe", "axes":
			return "axes"
		"knife", "knives":
			return "knives"
		"spear", "spears":
			return "spears"
		"sword", "swords":
			return "swords"
		"shield", "shields":
			return "shields"
		"tool", "tools":
			return "tools"
		"armor":
			return "armor"
		"food", "consumable", "consumables":
			return "food"
		"material", "materials":
			return "materials"
		_:
			return c


func _matches_category_filter(cat: String, output_id: String = "") -> bool:
	var fk: String = _normalize_filter_key(_category_filter)
	if fk == "all":
		return true
	var item_def: Dictionary = _get_item_def(output_id) if not output_id.is_empty() else {}
	var ak: String = str(item_def.get("attack_kind", "")).to_lower()
	var tk: String = str(item_def.get("tool_kind", "")).to_lower()
	match fk:
		"axes":
			return ak == "axe" or tk == "axe"
		"knives":
			return ak == "knife" or tk == "knife"
		"spears":
			return ak == "spear"
		"swords":
			return ak == "sword" or ak == "mace"
		"shields":
			return cat == "shield"
		"tools":
			return cat == "tool" or cat == "build_tool" or cat == "glider" or cat == "lantern"
		"armor":
			return cat.begins_with("armor_")
		"food":
			return cat == "food" or cat == "consumable"
		"materials":
			return cat == "material"
		_:
			return cat == fk


func _humanize_lock_reason(reason: String) -> String:
	if reason.begins_with("boss_key:"):
		var key_id: String = reason.substr(9)
		return "Locked — Requires %s" % get_boss_key_hint(key_id)
	if reason.begins_with("station_level:"):
		var parts: PackedStringArray = reason.split(":")
		var st_name: String = str(STATION_LABELS.get(parts[1], parts[1].capitalize())) if parts.size() >= 2 else "Station"
		var lv: String = parts[2] if parts.size() >= 3 else "2"
		return "Requires %s Level %s (add upgrade props nearby)" % [st_name, lv]
	if reason.begins_with("station:"):
		var s: String = reason.substr(8)
		return "Requires %s" % str(STATION_LABELS.get(s, s.capitalize()))
	if reason.begins_with("ingredient:"):
		var p: PackedStringArray = reason.split(":")
		if p.size() >= 3:
			return "Missing %s (%s)" % [_get_item_name(p[1]), p[2]]
	if reason == "max_quality":
		return "Already at max quality (Lv 4)"
	return reason.replace("_", " ").capitalize()


func _format_item_stats(item_id: String, quality: int) -> String:
	var db: Variant = _get_item_db()
	if db == null or not db.has_method("get_item_stats"):
		return ""
	var st: Dictionary = db.call("get_item_stats", item_id, quality)
	if st.is_empty():
		return ""
	var parts: Array[String] = []
	if st.has("damage"):
		parts.append("DMG %s" % str(st["damage"]))
	if st.has("poise"):
		parts.append("Poise %s" % str(st["poise"]))
	if st.has("mining_power"):
		parts.append("Mining %s" % str(st["mining_power"]))
	if st.has("armor"):
		parts.append("Armor %s" % str(st["armor"]))
	if st.has("block_armor"):
		parts.append("Block %s" % str(st["block_armor"]))
	if st.has("glide_speed"):
		parts.append("Glide %.1f m/s (Sink %.2f)" % [float(st["glide_speed"]), float(st.get("sink_rate", 0.0))])
	if st.has("hp_bonus"):
		parts.append("+%d HP / +%d STA" % [int(roundf(float(st["hp_bonus"]))), int(roundf(float(st.get("stamina_bonus", 0.0))))])
	if st.has("max_durability"):
		parts.append("Dur %d" % int(roundf(float(st["max_durability"]))))
	return " · ".join(parts)


func _format_upgrade_stat_delta(item_id: String, cur_q: int, next_q: int) -> String:
	var db: Variant = _get_item_db()
	if db == null or not db.has_method("get_item_stats"):
		return ""
	var a: Dictionary = db.call("get_item_stats", item_id, cur_q)
	var b: Dictionary = db.call("get_item_stats", item_id, next_q)
	var parts: Array[String] = []
	var labels: Array[Array] = [
		["damage", "DMG"],
		["poise", "Poise"],
		["mining_power", "Mining"],
		["armor", "Armor"],
		["glide_speed", "Glide"],
		["sink_rate", "Sink"],
		["max_durability", "Dur"],
	]
	for pair: Array in labels:
		var k: String = str(pair[0])
		if a.has(k) and b.has(k) and not is_equal_approx(float(a[k]), float(b[k])):
			if k == "glide_speed" or k == "sink_rate":
				parts.append("%s: %.2f → %.2f" % [str(pair[1]), float(a[k]), float(b[k])])
			else:
				parts.append("%s: %d → %d" % [str(pair[1]), int(roundf(float(a[k]))), int(roundf(float(b[k])))])
	return " · ".join(parts)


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


func _get_item_def(item_id: String) -> Dictionary:
	var db: Variant = _get_item_db()
	if db != null and db.has_method("get_item"):
		var raw: Variant = db.call("get_item", item_id)
		if raw is Dictionary:
			return raw
	return {}


func _get_item_name(item_id: String) -> String:
	var def: Dictionary = _get_item_def(item_id)
	return item_id.replace("_", " ").capitalize() if def.is_empty() else str(def.get("name", item_id))


func _get_item_color(item_id: String) -> Color:
	var db: Variant = _get_item_db()
	if db != null and db.has_method("get_icon_color"):
		return db.call("get_icon_color", item_id) as Color
	return Color(0.55, 0.62, 0.72, 1.0)


func _get_item_max_durability(item_id: String, quality: int) -> float:
	if _inv != null and _inv.has_method("get_item_max_durability"):
		return maxf(1.0, float(_inv.call("get_item_max_durability", item_id, quality)))
	var db: Variant = _get_item_db()
	if db != null and db.has_method("get_item_stats"):
		var st: Dictionary = db.call("get_item_stats", item_id, quality)
		return maxf(1.0, float(st.get("max_durability", 100.0)))
	return 100.0


func _set_status(msg: String, col: Color) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", col)


func _style_primary_button(btn: Button) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_tex_panel("btn_primary", 24.0, 0.0, 14.0, 5.0, Color.WHITE, COL_AMBER, COL_GOLD_BRIGHT, 158, 44))
	btn.add_theme_stylebox_override("hover", _make_tex_panel("btn_primary", 24.0, 0.0, 14.0, 5.0, Color(1.12, 1.08, 0.98, 1.0), COL_GOLD_BRIGHT, COL_GOLD_BRIGHT, 158, 44))
	btn.add_theme_stylebox_override("pressed", _make_tex_panel("btn_primary", 24.0, 0.0, 14.0, 5.0, Color(0.84, 0.78, 0.68, 1.0), COL_AMBER.darkened(0.2), COL_BORDER_GOLD, 158, 44))
	btn.add_theme_stylebox_override("disabled", _make_tex_panel("btn_primary", 24.0, 0.0, 14.0, 5.0, Color(0.45, 0.45, 0.48, 0.72), Color(0.18, 0.18, 0.20, 0.75), Color(0.30, 0.30, 0.34, 0.65), 158, 44))
	btn.add_theme_color_override("font_color", COL_INK_DARK)
	btn.add_theme_color_override("font_hover_color", Color(0.08, 0.05, 0.02, 1.0))
	btn.add_theme_color_override("font_pressed_color", COL_INK_DARK)
	btn.add_theme_color_override("font_disabled_color", Color(0.22, 0.22, 0.24, 0.85))


func _style_secondary_button(btn: Button) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_tex_panel("btn_secondary", 16.0, 0.0, 8.0, 4.0, Color.WHITE, Color(0.10, 0.16, 0.26, 0.96), COL_BORDER_GOLD, 176, 40))
	btn.add_theme_stylebox_override("hover", _make_tex_panel("btn_hover", 18.0, 0.0, 8.0, 4.0, Color.WHITE, Color(0.18, 0.20, 0.24, 0.98), COL_GOLD_BRIGHT, 64, 40))
	btn.add_theme_stylebox_override("pressed", _make_tex_panel("btn_down", 18.0, 0.0, 8.0, 4.0, Color.WHITE, Color(0.12, 0.10, 0.12, 0.98), COL_BORDER_GOLD, 64, 40))
	btn.add_theme_stylebox_override("disabled", _make_tex_panel("btn_secondary", 16.0, 0.0, 8.0, 4.0, Color(0.55, 0.56, 0.60, 0.55), Color(0.07, 0.08, 0.10, 0.75), Color(0.22, 0.25, 0.30, 0.65), 176, 40))
	btn.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", COL_AMBER)
	btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.54, 0.60, 0.80))


func _style_button(btn: Button, accent: Color) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.10, 0.13, 0.19, 0.96), accent, 1, 6, 6))
	btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.15, 0.20, 0.28, 0.98), accent.lightened(0.2), 1, 6, 6))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(Color(0.08, 0.16, 0.22, 0.98), COL_BORDER_GOLD, 2, 6, 6))
	btn.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.07, 0.08, 0.10, 0.75), Color(0.22, 0.25, 0.30, 0.65), 1, 6, 6))
	btn.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.54, 0.8))


func _apply_detail_icon(item_id: String) -> void:
	if _detail_fallback != null:
		_detail_fallback.color = _get_item_color(item_id)
	_apply_icon(_detail_icon, _detail_fallback, item_id)


func _apply_icon(icon_rect: TextureRect, fallback: ColorRect, item_id: String) -> void:
	if icon_rect == null:
		return
	var tex: Texture2D = _get_item_icon(item_id)
	if tex != null:
		icon_rect.texture = tex
		icon_rect.visible = true
		if fallback != null:
			fallback.visible = false
	else:
		icon_rect.texture = null
		icon_rect.visible = false
		if fallback != null:
			fallback.visible = not item_id.is_empty()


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
