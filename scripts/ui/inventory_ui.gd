class_name InventoryUi
extends Control

## Valheim-inspired Inventory & Equipment panel for Abyssal Vale (Tab / I).
## Displays the 32-slot backpack (row 0 highlighted as Hotbar 1-8), 7 equipment
## slots, carry weight bar, armor readout, active food strip, Repair All button,
## and an optional split-panel ChestContainer view when a chest is open.
## Headless-safe: lazy-builds UI and safely resolves /root/Items with local fallback.

signal close_requested
signal chest_close_requested(chest: Variant)
signal slot_clicked(slot_idx: int)
signal item_equipped(slot_idx: int, item_id: String)
signal food_eaten(item_id: String, result: Dictionary)
signal repaired_all(count: int)
signal inventory_updated

const BACKPACK_SLOTS: int = 32
const HOTBAR_SLOTS: int = 8
const GRID_COLS: int = 8
const EQUIP_KEYS: Array[String] = [
	"weapon",
	"shield",
	"head",
	"chest",
	"legs",
	"glider",
	"lantern",
]
const EQUIP_LABELS: Dictionary = {
	"weapon": "Weapon",
	"shield": "Shield",
	"head": "Head",
	"chest": "Chest",
	"legs": "Legs",
	"glider": "Glider",
	"lantern": "Lantern",
}
const ITEM_DB_PATH: String = "res://scripts/data/item_db.gd"
const ITEM_ICONS_PATH: String = "res://scripts/ui/item_icons.gd"
const UI_TEX_DIR: String = "res://assets/textures/ui/"

# Dark slate / brushed gold / cyan Abyss Venture palette
const COL_BACKDROP: Color = Color(0.02, 0.03, 0.05, 0.62)
const COL_PANEL_BG: Color = Color(0.06, 0.08, 0.11, 0.96)
const COL_PANEL_INNER: Color = Color(0.09, 0.12, 0.16, 0.96)
const COL_SLOT_BG: Color = Color(0.07, 0.09, 0.13, 0.95)
const COL_SLOT_HOTBAR: Color = Color(0.10, 0.13, 0.18, 0.98)
const COL_SLOT_HOVER: Color = Color(0.15, 0.20, 0.27, 0.98)
const COL_SLOT_SELECTED: Color = Color(0.12, 0.26, 0.31, 0.99)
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
var _foods: Variant = null
var _chest: Variant = null
var _can_repair: bool = false
var _peer_id: int = 1
var _selected_slot: int = -1
var _split_mode: bool = false

var _item_db: Variant = null
var _owns_item_db: bool = false
var _item_icons_script: Variant = null
var _item_icons_checked: bool = false
var _ui_tex_cache: Dictionary = {}

# UI refs
var _root_panel: PanelContainer = null
var _chest_panel: PanelContainer = null
var _equip_buttons: Dictionary = {}
var _slot_buttons: Array[Button] = []
var _chest_buttons: Array[Button] = []
var _chest_grid: GridContainer = null
var _chest_title_label: Label = null
var _chest_info_label: Label = null
var _chest_lock_label: Label = null
var _chest_deposit_btn: Button = null
var _chest_stack_btn: Button = null
var _weight_bar: ProgressBar = null
var _weight_label: Label = null
var _damage_label: Label = null
var _armor_label: Label = null
var _resist_label: Label = null
var _stat_weight_label: Label = null
var _repair_btn: Button = null
var _split_toggle_btn: Button = null
var _split_box: HBoxContainer = null
var _split_spin: SpinBox = null
var _split_target_label: Label = null
var _food_strip: HBoxContainer = null
var _status_label: Label = null
var _pending_split_from: int = -1
var _pending_split_to: int = -1

# Cached StyleBoxes
var _sb_slot_normal: StyleBox = null
var _sb_slot_hotbar: StyleBox = null
var _sb_slot_active_hotbar: StyleBox = null
var _sb_slot_selected: StyleBox = null
var _sb_slot_hover: StyleBox = null
var _sb_slot_rim: StyleBox = null
var _sb_slot_on: StyleBox = null
var _sb_card_frame: StyleBox = null


func _ready() -> void:
	ensure_built()
	refresh()


func _exit_tree() -> void:
	_disconnect_all_signals()
	_free_owned_db()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_disconnect_all_signals()
		_free_owned_db()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	_init_styleboxes()

	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = COL_BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var outer_hbox := HBoxContainer.new()
	outer_hbox.name = "OuterHBox"
	outer_hbox.add_theme_constant_override("separation", 14)
	outer_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(outer_hbox)

	# --- Main Inventory Panel ---
	_root_panel = PanelContainer.new()
	_root_panel.name = "InventoryPanel"
	_root_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_panel", 56.0, 34.0, 22.0, 20.0, Color.WHITE, COL_PANEL_BG, COL_BORDER_GOLD))
	_root_panel.custom_minimum_size = Vector2(830, 560)
	outer_hbox.add_child(_root_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	_root_panel.add_child(main_vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "INVENTORY"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	header.add_child(title)

	var hint := Label.new()
	hint.text = "Hotbar 1–8  ·  LMB Move  ·  Shift+LMB Split  ·  RMB Equip / Eat"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", COL_TEXT_MUTED)
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(hint)

	_split_toggle_btn = Button.new()
	_split_toggle_btn.name = "SplitToggleBtn"
	_split_toggle_btn.text = "Split Mode"
	_split_toggle_btn.toggle_mode = true
	_split_toggle_btn.custom_minimum_size = Vector2(104, 32)
	_split_toggle_btn.tooltip_text = "When active, left-clicking a target slot splits the selected stack in half."
	_style_secondary_button(_split_toggle_btn)
	_split_toggle_btn.toggled.connect(_on_split_mode_toggled)
	header.add_child(_split_toggle_btn)

	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(36, 32)
	_style_secondary_button(close_btn)
	close_btn.pressed.connect(_on_close_pressed)
	header.add_child(close_btn)

	main_vbox.add_child(_make_divider())

	# Content HBox: Equipment column | Backpack grid
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	main_vbox.add_child(body)

	# Left: Equipment + Stats Summary
	var equip_panel := PanelContainer.new()
	equip_panel.name = "EquipmentPanel"
	equip_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 10.0, 10.0, Color.WHITE, COL_PANEL_INNER, COL_BORDER_DIM))
	equip_panel.custom_minimum_size = Vector2(236, 400)
	body.add_child(equip_panel)

	var equip_vbox := VBoxContainer.new()
	equip_vbox.add_theme_constant_override("separation", 5)
	equip_panel.add_child(equip_vbox)

	var eq_header := Label.new()
	eq_header.text = "EQUIPMENT (7)"
	eq_header.add_theme_font_size_override("font_size", 12)
	eq_header.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	equip_vbox.add_child(eq_header)

	_equip_buttons.clear()
	for eq_key: String in EQUIP_KEYS:
		var btn := _create_equip_slot_button(eq_key)
		equip_vbox.add_child(btn)
		_equip_buttons[eq_key] = btn

	var stat_card := PanelContainer.new()
	stat_card.name = "StatsSummaryCard"
	stat_card.add_theme_stylebox_override("panel", _make_tex_panel("slot_bed", 12.0, 0.0, 9.0, 7.0, Color.WHITE, COL_SLOT_BG, COL_BORDER_DIM))
	equip_vbox.add_child(stat_card)

	var stat_vbox := VBoxContainer.new()
	stat_vbox.add_theme_constant_override("separation", 3)
	stat_card.add_child(stat_vbox)

	var stat_hdr := Label.new()
	stat_hdr.text = "COMBAT & SURVIVAL STATS"
	stat_hdr.add_theme_font_size_override("font_size", 9)
	stat_hdr.add_theme_color_override("font_color", COL_BORDER_GOLD)
	stat_vbox.add_child(stat_hdr)

	_damage_label = Label.new()
	_damage_label.name = "MeleeDamageLabel"
	_damage_label.text = "Melee Damage: 0"
	_damage_label.add_theme_font_size_override("font_size", 12)
	_damage_label.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	stat_vbox.add_child(_damage_label)

	_armor_label = Label.new()
	_armor_label.name = "ArmorLabel"
	_armor_label.text = "Armor: 0"
	_armor_label.add_theme_font_size_override("font_size", 12)
	_armor_label.add_theme_color_override("font_color", COL_ACCENT_CYAN)
	stat_vbox.add_child(_armor_label)

	_resist_label = Label.new()
	_resist_label.name = "ResistLabel"
	_resist_label.text = "Cold 0%  ·  Spore 0%"
	_resist_label.add_theme_font_size_override("font_size", 11)
	_resist_label.add_theme_color_override("font_color", COL_GREEN)
	stat_vbox.add_child(_resist_label)

	_stat_weight_label = Label.new()
	_stat_weight_label.name = "StatWeightLabel"
	_stat_weight_label.text = "Weight: 0.0 / 300.0"
	_stat_weight_label.add_theme_font_size_override("font_size", 11)
	_stat_weight_label.add_theme_color_override("font_color", COL_TEXT_MUTED)
	stat_vbox.add_child(_stat_weight_label)

	_repair_btn = Button.new()
	_repair_btn.name = "RepairAllBtn"
	_repair_btn.text = "Repair All"
	_repair_btn.custom_minimum_size = Vector2(0, 38)
	_style_primary_button(_repair_btn)
	_repair_btn.pressed.connect(_on_repair_all_pressed)
	equip_vbox.add_child(_repair_btn)

	# Right: Backpack Grid (row 0 = hotbar 1..8)
	var bag_panel := PanelContainer.new()
	bag_panel.name = "BackpackPanel"
	bag_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 12.0, 10.0, Color.WHITE, COL_PANEL_INNER, COL_BORDER_DIM))
	bag_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(bag_panel)

	var bag_vbox := VBoxContainer.new()
	bag_vbox.add_theme_constant_override("separation", 8)
	bag_panel.add_child(bag_vbox)

	var hotbar_hdr := Label.new()
	hotbar_hdr.text = "HOTBAR (1–8) & BACKPACK (32 SLOTS)"
	hotbar_hdr.add_theme_font_size_override("font_size", 12)
	hotbar_hdr.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	bag_vbox.add_child(hotbar_hdr)

	var grid := GridContainer.new()
	grid.name = "BackpackGrid"
	grid.columns = GRID_COLS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	bag_vbox.add_child(grid)

	_slot_buttons.clear()
	for i: int in range(BACKPACK_SLOTS):
		var btn := _create_item_slot_button(i, i < HOTBAR_SLOTS, false)
		grid.add_child(btn)
		_slot_buttons.append(btn)

	# Inline Split Stack Bar (hidden until requested)
	_split_box = HBoxContainer.new()
	_split_box.name = "SplitStackBar"
	_split_box.visible = false
	_split_box.add_theme_constant_override("separation", 8)
	bag_vbox.add_child(_split_box)

	_split_target_label = Label.new()
	_split_target_label.text = "Split amount:"
	_split_target_label.add_theme_font_size_override("font_size", 12)
	_split_target_label.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	_split_box.add_child(_split_target_label)

	_split_spin = SpinBox.new()
	_split_spin.min_value = 1
	_split_spin.max_value = 50
	_split_spin.step = 1
	_split_spin.value = 1
	_split_spin.custom_minimum_size = Vector2(78, 28)
	_split_box.add_child(_split_spin)

	var split_confirm := Button.new()
	split_confirm.text = "Confirm Split"
	_style_primary_button(split_confirm)
	split_confirm.pressed.connect(_on_split_confirm_pressed)
	_split_box.add_child(split_confirm)

	var split_cancel := Button.new()
	split_cancel.text = "Cancel"
	_style_secondary_button(split_cancel)
	split_cancel.pressed.connect(_cancel_pending_split)
	_split_box.add_child(split_cancel)

	# Weight bar + active food strip
	var footer_vbox := VBoxContainer.new()
	footer_vbox.add_theme_constant_override("separation", 6)
	main_vbox.add_child(footer_vbox)

	var weight_row := HBoxContainer.new()
	weight_row.add_theme_constant_override("separation", 10)
	footer_vbox.add_child(weight_row)

	var w_title := Label.new()
	w_title.text = "CARRY WEIGHT"
	w_title.add_theme_font_size_override("font_size", 11)
	w_title.add_theme_color_override("font_color", COL_BORDER_GOLD)
	weight_row.add_child(w_title)

	_weight_bar = ProgressBar.new()
	_weight_bar.name = "WeightBar"
	_weight_bar.show_percentage = false
	_weight_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weight_bar.custom_minimum_size = Vector2(200, 16)
	_weight_bar.min_value = 0.0
	_weight_bar.max_value = 300.0
	_weight_bar.add_theme_stylebox_override("background", _make_panel_style(Color(0.04, 0.06, 0.09, 1.0), COL_BORDER_DIM, 1, 4, 0))
	_weight_bar.add_theme_stylebox_override("fill", _make_fill_style(COL_ACCENT_CYAN, 4))
	weight_row.add_child(_weight_bar)

	_weight_label = Label.new()
	_weight_label.name = "WeightLabel"
	_weight_label.text = "0.0 / 300.0"
	_weight_label.custom_minimum_size = Vector2(180, 0)
	_weight_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weight_label.add_theme_font_size_override("font_size", 12)
	_weight_label.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	weight_row.add_child(_weight_label)

	_food_strip = HBoxContainer.new()
	_food_strip.name = "ActiveFoodStrip"
	_food_strip.add_theme_constant_override("separation", 8)
	_food_strip.visible = false
	footer_vbox.add_child(_food_strip)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = "Select a slot to move, swap, split, or transfer items."
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", COL_TEXT_MUTED)
	footer_vbox.add_child(_status_label)

	# --- Optional Chest Split Panel ---
	_chest_panel = PanelContainer.new()
	_chest_panel.name = "ChestPanel"
	_chest_panel.visible = false
	_chest_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_panel", 56.0, 34.0, 20.0, 20.0, Color.WHITE, COL_PANEL_BG, COL_ACCENT_CYAN))
	_chest_panel.custom_minimum_size = Vector2(360, 440)
	outer_hbox.add_child(_chest_panel)

	var chest_vbox := VBoxContainer.new()
	chest_vbox.add_theme_constant_override("separation", 8)
	_chest_panel.add_child(chest_vbox)

	var c_header := HBoxContainer.new()
	c_header.add_theme_constant_override("separation", 8)
	chest_vbox.add_child(c_header)

	_chest_title_label = Label.new()
	_chest_title_label.text = "STORAGE CHEST"
	_chest_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chest_title_label.add_theme_font_size_override("font_size", 17)
	_chest_title_label.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	c_header.add_child(_chest_title_label)

	var c_close_btn := Button.new()
	c_close_btn.text = "✕"
	c_close_btn.custom_minimum_size = Vector2(32, 30)
	_style_secondary_button(c_close_btn)
	c_close_btn.pressed.connect(_on_chest_close_pressed)
	c_header.add_child(c_close_btn)

	chest_vbox.add_child(_make_divider())

	_chest_info_label = Label.new()
	_chest_info_label.text = "0 / 16 slots used · Click slot to withdraw"
	_chest_info_label.add_theme_font_size_override("font_size", 12)
	_chest_info_label.add_theme_color_override("font_color", COL_TEXT_MUTED)
	chest_vbox.add_child(_chest_info_label)

	_chest_lock_label = Label.new()
	_chest_lock_label.visible = false
	_chest_lock_label.text = "Chest is currently locked by another player."
	_chest_lock_label.add_theme_font_size_override("font_size", 12)
	_chest_lock_label.add_theme_color_override("font_color", COL_RED)
	chest_vbox.add_child(_chest_lock_label)

	var c_inner := PanelContainer.new()
	c_inner.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 10.0, 10.0, Color.WHITE, COL_PANEL_INNER, COL_BORDER_DIM))
	chest_vbox.add_child(c_inner)

	_chest_grid = GridContainer.new()
	_chest_grid.name = "ChestGrid"
	_chest_grid.columns = 4
	_chest_grid.add_theme_constant_override("h_separation", 6)
	_chest_grid.add_theme_constant_override("v_separation", 6)
	c_inner.add_child(_chest_grid)

	var c_actions := HBoxContainer.new()
	c_actions.add_theme_constant_override("separation", 8)
	chest_vbox.add_child(c_actions)

	_chest_deposit_btn = Button.new()
	_chest_deposit_btn.text = "Deposit Selected"
	_chest_deposit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chest_deposit_btn.custom_minimum_size = Vector2(0, 34)
	_style_primary_button(_chest_deposit_btn)
	_chest_deposit_btn.pressed.connect(_on_deposit_selected_pressed)
	c_actions.add_child(_chest_deposit_btn)

	_chest_stack_btn = Button.new()
	_chest_stack_btn.text = "Quick Stack"
	_chest_stack_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chest_stack_btn.custom_minimum_size = Vector2(0, 34)
	_style_secondary_button(_chest_stack_btn)
	_chest_stack_btn.pressed.connect(_on_quick_stack_pressed)
	c_actions.add_child(_chest_stack_btn)


func bind_inventory(
	inv: Variant,
	foods: Variant = null,
	chest: Variant = null,
	can_repair: bool = false,
	p_peer_id: int = 1
) -> void:
	ensure_built()
	_disconnect_all_signals()

	_inv = inv
	_foods = foods
	_chest = chest
	_can_repair = can_repair
	_peer_id = maxi(1, p_peer_id)
	_selected_slot = -1
	_cancel_pending_split()

	if _inv != null and is_instance_valid(_inv) and _inv.has_signal("changed"):
		_inv.connect("changed", _on_source_changed)
	if _foods != null and is_instance_valid(_foods) and _foods.has_signal("changed"):
		_foods.connect("changed", _on_source_changed)
	if _chest != null and is_instance_valid(_chest) and _chest.has_signal("changed"):
		_chest.connect("changed", _on_chest_changed)

	_rebuild_chest_grid()
	refresh()


func set_chest(chest: Variant, p_peer_id: int = 1) -> void:
	ensure_built()
	if _chest != null and is_instance_valid(_chest) and _chest.has_signal("changed"):
		if _chest.is_connected("changed", _on_chest_changed):
			_chest.disconnect("changed", _on_chest_changed)
	_chest = chest
	_peer_id = maxi(1, p_peer_id)
	if _chest != null and is_instance_valid(_chest) and _chest.has_signal("changed"):
		_chest.connect("changed", _on_chest_changed)
	_rebuild_chest_grid()
	refresh()


func set_can_repair(can_repair: bool) -> void:
	ensure_built()
	_can_repair = can_repair
	_refresh_repair_and_stats()


func open_panel() -> void:
	ensure_built()
	visible = true
	refresh()


func close_panel() -> void:
	_selected_slot = -1
	_cancel_pending_split()
	visible = false


func toggle_panel() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


func get_selected_slot() -> int:
	return _selected_slot


func is_chest_panel_visible() -> bool:
	return _chest_panel != null and _chest_panel.visible


func refresh() -> void:
	ensure_built()
	_refresh_equipment()
	_refresh_backpack()
	_refresh_repair_and_stats()
	_refresh_food_strip()
	_refresh_chest()
	inventory_updated.emit()


## Programmatic / click handler for backpack slot left-click (move, swap, or split).
func interact_slot_primary(slot_idx: int, split_half: bool = false) -> bool:
	ensure_built()
	if _inv == null or slot_idx < 0 or slot_idx >= BACKPACK_SLOTS:
		return false
	slot_clicked.emit(slot_idx)

	var clicked_stack: Dictionary = _get_inv_slot(slot_idx)
	if _selected_slot < 0:
		if _is_empty_stack(clicked_stack):
			_set_status("Empty slot selected — click an item stack first.", COL_TEXT_MUTED)
			return false
		_selected_slot = slot_idx
		var item_name: String = _get_item_display_name(str(clicked_stack.get("item_id", "")))
		var cnt: int = int(clicked_stack.get("count", 0))
		_set_status("Selected: %s ×%d — click target slot to move/swap." % [item_name, cnt], COL_ACCENT_CYAN)
		_refresh_backpack()
		return true

	if _selected_slot == slot_idx:
		_selected_slot = -1
		_cancel_pending_split()
		_set_status("Selection cleared.", COL_TEXT_MUTED)
		_refresh_backpack()
		return true

	var src_stack: Dictionary = _get_inv_slot(_selected_slot)
	if _is_empty_stack(src_stack):
		_selected_slot = -1
		_refresh_backpack()
		return false

	var should_split: bool = split_half or _split_mode
	if should_split and int(src_stack.get("count", 0)) > 1:
		var half: int = maxi(1, int(src_stack.get("count", 0)) / 2)
		var ok_split: bool = bool(_inv.call("split_stack", _selected_slot, slot_idx, half))
		if ok_split:
			_set_status("Split %d item(s) to slot %d." % [half, slot_idx + 1], COL_GREEN)
			_selected_slot = -1
			_cancel_pending_split()
			refresh()
			return true
		_set_status("Cannot split onto that slot.", COL_AMBER)
		return false

	var ok_move: bool = bool(_inv.call("move_slot", _selected_slot, slot_idx))
	_selected_slot = -1
	_cancel_pending_split()
	if ok_move:
		_set_status("Moved item stack.", COL_GREEN)
	else:
		_set_status("Could not move stack.", COL_AMBER)
	refresh()
	return ok_move


## Programmatic / UI helper to split a specific amount from the currently selected slot.
func split_selected_to(target_slot_idx: int, amount: int) -> bool:
	ensure_built()
	if _inv == null or _selected_slot < 0 or _selected_slot == target_slot_idx:
		return false
	if amount <= 0:
		return false
	var ok: bool = bool(_inv.call("split_stack", _selected_slot, target_slot_idx, amount))
	if ok:
		_set_status("Split %d item(s) into slot %d." % [amount, target_slot_idx + 1], COL_GREEN)
		_selected_slot = -1
		_cancel_pending_split()
		refresh()
	else:
		_set_status("Split failed — check target slot and count.", COL_RED)
	return ok


## Opens the inline split amount spinbox bar for two slots.
func prompt_split_stack(from_slot: int, to_slot: int) -> void:
	ensure_built()
	if _inv == null or from_slot < 0 or from_slot >= BACKPACK_SLOTS:
		return
	var src: Dictionary = _get_inv_slot(from_slot)
	var cnt: int = int(src.get("count", 0))
	if cnt <= 1:
		return
	_pending_split_from = from_slot
	_pending_split_to = to_slot
	_selected_slot = from_slot
	_split_spin.min_value = 1
	_split_spin.max_value = cnt - 1
	_split_spin.value = maxi(1, cnt / 2)
	_split_target_label.text = "Split %s → Slot %d:" % [_get_item_display_name(str(src.get("item_id", ""))), to_slot + 1]
	_split_box.visible = true


## Programmatic / click handler for backpack slot right-click (eat food, equip gear, or chest deposit).
func interact_slot_secondary(slot_idx: int) -> Dictionary:
	ensure_built()
	if _inv == null or slot_idx < 0 or slot_idx >= BACKPACK_SLOTS:
		return {"ok": false, "action": "invalid"}

	var stack: Dictionary = _get_inv_slot(slot_idx)
	if _is_empty_stack(stack):
		return {"ok": false, "action": "empty"}

	var item_id: String = str(stack.get("item_id", ""))
	var db: Variant = _get_item_db()

	# 1. Eat food if FoodSystem is bound and item is food.
	if db != null and db.has_method("is_food") and bool(db.call("is_food", item_id)):
		if _foods == null or not is_instance_valid(_foods) or not _foods.has_method("eat_food"):
			_set_status("Cannot eat food right now (no FoodSystem bound).", COL_AMBER)
			return {"ok": false, "action": "no_food_system"}
		var eat_res: Dictionary = _foods.call("eat_food", item_id, db)
		if bool(eat_res.get("ok", false)):
			_decrement_exact_slot(slot_idx, 1)
			food_eaten.emit(item_id, eat_res)
			_set_status("Ate %s (%s)." % [_get_item_display_name(item_id), str(eat_res.get("action", "eaten"))], COL_GREEN)
			refresh()
			return eat_res
		var reason: String = str(eat_res.get("reason", "rejected"))
		_set_status("Cannot eat %s: %s." % [_get_item_display_name(item_id), reason.replace("_", " ")], COL_AMBER)
		return eat_res

	# 2. Equip gear if item is equippable.
	if db != null and db.has_method("is_equippable") and bool(db.call("is_equippable", item_id)):
		var ok_eq: bool = bool(_inv.call("equip_slot", slot_idx))
		if ok_eq:
			item_equipped.emit(slot_idx, item_id)
			_set_status("Equipped %s." % _get_item_display_name(item_id), COL_GREEN)
			_selected_slot = -1
			refresh()
			return {"ok": true, "action": "equipped", "item_id": item_id}
		_set_status("Backpack full — cannot swap equipped item.", COL_RED)
		return {"ok": false, "action": "equip_failed", "item_id": item_id}

	# 3. Quick-deposit into open chest if available.
	if _chest != null and is_instance_valid(_chest) and _chest.has_method("try_deposit_from_inventory"):
		var moved: int = int(_chest.call("try_deposit_from_inventory", _peer_id, _inv, slot_idx, -1))
		if moved > 0:
			_set_status("Deposited %d × %s to chest." % [moved, _get_item_display_name(item_id)], COL_ACCENT_CYAN)
			_selected_slot = -1
			refresh()
			return {"ok": true, "action": "deposited", "count": moved}
		_set_status("Chest is full or locked by another player.", COL_RED)
		return {"ok": false, "action": "deposit_failed"}

	_set_status("%s cannot be equipped or eaten." % _get_item_display_name(item_id), COL_TEXT_MUTED)
	return {"ok": false, "action": "unsupported"}


func interact_chest_slot(chest_slot_idx: int, withdraw_half: bool = false) -> int:
	ensure_built()
	if _inv == null or _chest == null or not is_instance_valid(_chest):
		return 0
	if _chest.has_method("is_locked_by_other") and bool(_chest.call("is_locked_by_other", _peer_id)):
		_set_status("Chest is in use by another player.", COL_RED)
		return 0
	var c_slot: Dictionary = _chest.call("get_slot", chest_slot_idx)
	if _is_empty_stack(c_slot):
		return 0
	var have: int = int(c_slot.get("count", 0))
	var req: int = maxi(1, have / 2) if (withdraw_half and have > 1) else -1
	var moved: int = int(_chest.call("try_withdraw_to_inventory", _peer_id, chest_slot_idx, _inv, req))
	if moved > 0:
		_set_status("Withdrew %d × %s." % [moved, _get_item_display_name(str(c_slot.get("item_id", "")))], COL_GREEN)
		refresh()
	else:
		_set_status("Backpack is full or chest locked.", COL_AMBER)
	return moved


func deposit_selected_to_chest(amount: int = -1) -> int:
	ensure_built()
	if _inv == null or _chest == null or not is_instance_valid(_chest) or _selected_slot < 0:
		return 0
	var stack: Dictionary = _get_inv_slot(_selected_slot)
	if _is_empty_stack(stack):
		return 0
	var moved: int = int(_chest.call("try_deposit_from_inventory", _peer_id, _inv, _selected_slot, amount))
	if moved > 0:
		_set_status("Deposited %d × %s." % [moved, _get_item_display_name(str(stack.get("item_id", "")))], COL_ACCENT_CYAN)
		if _is_empty_stack(_get_inv_slot(_selected_slot)):
			_selected_slot = -1
		refresh()
	else:
		_set_status("Chest is full or locked by another player.", COL_AMBER)
	return moved


func perform_repair_all() -> int:
	ensure_built()
	if _inv == null or not _can_repair:
		_set_status("Stand near a Workbench or Forge to repair equipment.", COL_AMBER)
		return 0
	var count: int = int(_inv.call("repair_all_equipped"))
	repaired_all.emit(count)
	if count > 0:
		_set_status("Repaired %d equipped item(s) to full durability." % count, COL_GREEN)
	else:
		_set_status("All equipped gear is already at full durability.", COL_TEXT_MUTED)
	refresh()
	return count


# ---------------------------------------------------------------------------
# Internal refresh helpers
# ---------------------------------------------------------------------------

func _refresh_equipment() -> void:
	for eq_key: String in EQUIP_KEYS:
		if not _equip_buttons.has(eq_key):
			continue
		var btn: Button = _equip_buttons[eq_key]
		var stack: Dictionary = {}
		if _inv != null and _inv.has_method("get_equipped"):
			var raw: Variant = _inv.call("get_equipped", eq_key)
			if raw is Dictionary:
				stack = raw
		_populate_equip_button(btn, eq_key, stack)


func _refresh_backpack() -> void:
	var active_hb: int = 0
	if _inv != null:
		var hb_val: Variant = _inv.get("active_hotbar_idx")
		if hb_val is int:
			active_hb = int(hb_val)

	for i: int in range(BACKPACK_SLOTS):
		if i >= _slot_buttons.size():
			break
		var btn: Button = _slot_buttons[i]
		var stack: Dictionary = _get_inv_slot(i)
		var is_hb: bool = i < HOTBAR_SLOTS
		var is_active_hb: bool = is_hb and i == active_hb
		var is_sel: bool = i == _selected_slot
		_populate_slot_button(btn, stack, i, is_hb, is_active_hb, is_sel)


func _refresh_repair_and_stats() -> void:
	var armor: float = 0.0
	var melee_dmg: float = 0.0
	var cold_res: float = 0.0
	var spore_res: float = 0.0
	var cur_w: float = 0.0
	var max_w: float = 300.0
	if _inv != null:
		if _inv.has_method("get_total_armor"):
			armor = float(_inv.call("get_total_armor"))
		if _inv.has_method("get_total_weight"):
			cur_w = float(_inv.call("get_total_weight"))
		var mw: Variant = _inv.get("max_weight")
		if mw is float or mw is int:
			max_w = maxf(1.0, float(mw))

		if _inv.has_method("get_equip_stats"):
			var w_stats_v: Variant = _inv.call("get_equip_stats", "weapon")
			if w_stats_v is Dictionary and not (w_stats_v as Dictionary).is_empty():
				melee_dmg = float((w_stats_v as Dictionary).get("damage", 0.0))
			for rkey: String in ["head", "chest", "legs", "shield", "lantern"]:
				var s_v: Variant = _inv.call("get_equip_stats", rkey)
				if s_v is Dictionary and not (s_v as Dictionary).is_empty():
					var sd: Dictionary = s_v as Dictionary
					cold_res += float(sd.get("cold_resist", 0.0))
					spore_res += float(sd.get("spore_resist", 0.0))

		if melee_dmg <= 0.0 and _inv.has_method("get_hotbar_slot"):
			var hb_idx_v: Variant = _inv.get("active_hotbar_idx")
			var hb_idx: int = int(hb_idx_v) if hb_idx_v is int else 0
			var h_slot_v: Variant = _inv.call("get_hotbar_slot", hb_idx)
			if h_slot_v is Dictionary and not (h_slot_v as Dictionary).is_empty():
				var hs: Dictionary = h_slot_v as Dictionary
				var hid: String = str(hs.get("item_id", ""))
				var hq: int = int(hs.get("quality", 1))
				var db: Variant = _get_item_db()
				if not hid.is_empty() and db != null and db.has_method("get_item_stats"):
					var h_stats_v: Variant = db.call("get_item_stats", hid, hq)
					if h_stats_v is Dictionary:
						melee_dmg = float((h_stats_v as Dictionary).get("damage", 0.0))

	cold_res = clampf(cold_res, 0.0, 0.95)
	spore_res = clampf(spore_res, 0.0, 0.95)

	if _damage_label != null:
		_damage_label.text = "Melee Damage: %d" % int(roundf(melee_dmg)) if melee_dmg > 0.0 else "Melee Damage: 0 (Unarmed)"
	_armor_label.text = "Armor: %d" % int(roundf(armor))
	if _resist_label != null:
		_resist_label.text = "Cold %d%%  ·  Spore %d%%" % [int(roundf(cold_res * 100.0)), int(roundf(spore_res * 100.0))]

	_weight_bar.max_value = max_w
	_weight_bar.value = clampf(cur_w, 0.0, max_w)
	var ratio: float = cur_w / max_w
	var fill_col: Color = COL_ACCENT_CYAN
	var w_text: String = "%.1f / %.1f" % [cur_w, max_w]
	if ratio > 1.0:
		fill_col = COL_RED
		w_text += "  [ENCUMBERED]"
	elif ratio >= 0.75:
		fill_col = COL_AMBER
	_weight_bar.add_theme_stylebox_override("fill", _make_fill_style(fill_col, 4))
	_weight_label.text = w_text
	_weight_label.add_theme_color_override("font_color", fill_col if ratio >= 0.75 else COL_TEXT_PRIMARY)
	if _stat_weight_label != null:
		_stat_weight_label.text = "Weight: %.1f / %.1f" % [cur_w, max_w]
		_stat_weight_label.add_theme_color_override("font_color", fill_col if ratio >= 0.75 else COL_TEXT_MUTED)

	_repair_btn.disabled = not _can_repair or _inv == null
	_repair_btn.tooltip_text = (
		"Restore all equipped weapons, tools, armor, glider, and lantern to 100% durability (free)."
		if _can_repair
		else "Move near a Workbench or Forge to repair equipped gear."
	)


func _refresh_food_strip() -> void:
	for child: Node in _food_strip.get_children():
		_food_strip.remove_child(child)
		child.queue_free()
	if _foods == null or not is_instance_valid(_foods) or not _foods.has_method("get_active_foods"):
		_food_strip.visible = false
		return
	var active: Variant = _foods.call("get_active_foods")
	if not (active is Array) or (active as Array).is_empty():
		_food_strip.visible = false
		return
	_food_strip.visible = true
	var lbl := Label.new()
	lbl.text = "FOOD:"
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", COL_BORDER_GOLD)
	_food_strip.add_child(lbl)

	for entry_v: Variant in (active as Array):
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var item_id: String = str(entry.get("item_id", "")).strip_edges()
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", _make_tex_panel("slot_bed", 12.0, 0.0, 6.0, 3.0, Color.WHITE, Color(0.08, 0.12, 0.16, 0.96), COL_GREEN if not bool(entry.get("flashing", false)) else COL_AMBER))
		var ph := HBoxContainer.new()
		ph.add_theme_constant_override("separation", 5)
		pill.add_child(ph)

		var f_icon := _make_icon_rect(18.0)
		var f_tex: Texture2D = _get_item_icon(item_id)
		if f_tex != null:
			f_icon.texture = f_tex
			ph.add_child(f_icon)

		var pl := Label.new()
		var rem_s: int = int(ceilf(float(entry.get("remaining_s", 0.0))))
		var mins: int = rem_s / 60
		var secs: int = rem_s % 60
		pl.text = "%s (+%d HP / +%d STA · %d:%02d)" % [
			str(entry.get("name", entry.get("item_id", "Food"))),
			int(roundf(float(entry.get("hp_bonus", 0.0)))),
			int(roundf(float(entry.get("stamina_bonus", 0.0)))),
			mins,
			secs,
		]
		pl.add_theme_font_size_override("font_size", 11)
		pl.add_theme_color_override("font_color", COL_AMBER if bool(entry.get("flashing", false)) else COL_TEXT_PRIMARY)
		ph.add_child(pl)
		_food_strip.add_child(pill)


func _rebuild_chest_grid() -> void:
	for child: Node in _chest_grid.get_children():
		_chest_grid.remove_child(child)
		child.queue_free()
	_chest_buttons.clear()
	if _chest == null or not is_instance_valid(_chest):
		_chest_panel.visible = false
		return
	var sc: int = 16
	var sc_val: Variant = _chest.get("slot_count")
	if sc_val is int and int(sc_val) > 0:
		sc = int(sc_val)
	for i: int in range(sc):
		var btn := _create_item_slot_button(i, false, true)
		_chest_grid.add_child(btn)
		_chest_buttons.append(btn)
	_chest_panel.visible = true


func _refresh_chest() -> void:
	if _chest == null or not is_instance_valid(_chest):
		_chest_panel.visible = false
		return
	_chest_panel.visible = true
	var dname: String = str(_chest.get("display_name")) if _chest.get("display_name") != null else "Storage Chest"
	_chest_title_label.text = dname.to_upper()
	var sc: int = _chest_buttons.size()
	var free_cnt: int = int(_chest.call("get_free_slot_count")) if _chest.has_method("get_free_slot_count") else 0
	var locked: bool = _chest.has_method("is_locked_by_other") and bool(_chest.call("is_locked_by_other", _peer_id))
	_chest_info_label.text = "%d / %d slots used · LMB Withdraw · Shift Half" % [sc - free_cnt, sc]
	_chest_lock_label.visible = locked
	_chest_deposit_btn.disabled = locked or _selected_slot < 0
	_chest_stack_btn.disabled = locked

	for i: int in range(sc):
		var stack: Dictionary = {}
		if _chest.has_method("get_slot"):
			var raw: Variant = _chest.call("get_slot", i)
			if raw is Dictionary:
				stack = raw
		_populate_slot_button(_chest_buttons[i], stack, i, false, false, false)


# ---------------------------------------------------------------------------
# Slot widget construction & rendering
# ---------------------------------------------------------------------------

func _create_equip_slot_button(eq_key: String) -> Button:
	var btn := Button.new()
	btn.name = "Equip_%s" % eq_key
	btn.custom_minimum_size = Vector2(214, 38)
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_stylebox_override("normal", _sb_slot_normal)
	btn.add_theme_stylebox_override("hover", _sb_slot_hover)
	btn.add_theme_stylebox_override("pressed", _sb_slot_selected)

	var hbox := HBoxContainer.new()
	hbox.name = "Row"
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 7
	hbox.offset_right = -7
	hbox.offset_top = 3
	hbox.offset_bottom = -3
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hbox)

	var icon_box := Control.new()
	icon_box.name = "IconBox"
	icon_box.custom_minimum_size = Vector2(28, 28)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(icon_box)

	var swatch := ColorRect.new()
	swatch.name = "Swatch"
	swatch.set_anchors_preset(Control.PRESET_FULL_RECT)
	swatch.color = Color(0.14, 0.17, 0.22, 0.55)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(swatch)

	var icon_rect := _make_icon_rect(28.0)
	icon_rect.name = "Icon"
	icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_rect.visible = false
	icon_box.add_child(icon_rect)

	var lbl := Label.new()
	lbl.name = "Title"
	lbl.text = str(EQUIP_LABELS.get(eq_key, eq_key))
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(lbl)

	var dur := ColorRect.new()
	dur.name = "DurBar"
	dur.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dur.offset_left = 5
	dur.offset_right = -5
	dur.offset_top = -3
	dur.offset_bottom = -1
	dur.color = COL_GREEN
	dur.visible = false
	dur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(dur)

	btn.gui_input.connect(_on_equip_gui_input.bind(eq_key))
	return btn


func _create_item_slot_button(idx: int, is_hotbar: bool, is_chest: bool) -> Button:
	var btn := Button.new()
	btn.name = "%s_%d" % ["ChestSlot" if is_chest else "Slot", idx]
	btn.custom_minimum_size = Vector2(64, 64)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _sb_slot_hotbar if is_hotbar else _sb_slot_normal)
	btn.add_theme_stylebox_override("hover", _sb_slot_hover)
	btn.add_theme_stylebox_override("pressed", _sb_slot_selected)

	var rim := Panel.new()
	rim.name = "RimOverlay"
	rim.set_anchors_preset(Control.PRESET_FULL_RECT)
	rim.add_theme_stylebox_override("panel", _sb_slot_rim)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.modulate = Color(0.95, 0.85, 0.52, 0.60) if is_hotbar else Color(0.82, 0.86, 0.92, 0.28)
	btn.add_child(rim)

	var sel_ring := Panel.new()
	sel_ring.name = "SelOverlay"
	sel_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	sel_ring.add_theme_stylebox_override("panel", _sb_slot_on)
	sel_ring.visible = false
	sel_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(sel_ring)

	var swatch := ColorRect.new()
	swatch.name = "Swatch"
	swatch.set_anchors_preset(Control.PRESET_CENTER)
	swatch.offset_left = -16
	swatch.offset_top = -19
	swatch.offset_right = 16
	swatch.offset_bottom = 11
	swatch.color = Color(0, 0, 0, 0)
	swatch.visible = false
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(swatch)

	var glyph := Label.new()
	glyph.name = "Glyph"
	glyph.set_anchors_preset(Control.PRESET_CENTER)
	glyph.offset_left = -18
	glyph.offset_top = -19
	glyph.offset_right = 18
	glyph.offset_bottom = 11
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph.add_theme_font_size_override("font_size", 11)
	glyph.add_theme_color_override("font_color", Color(0.05, 0.06, 0.09, 0.95))
	glyph.visible = false
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(glyph)

	var icon_rect := _make_icon_rect(40.0)
	icon_rect.name = "Icon"
	icon_rect.set_anchors_preset(Control.PRESET_CENTER)
	icon_rect.offset_left = -20
	icon_rect.offset_top = -22
	icon_rect.offset_right = 20
	icon_rect.offset_bottom = 16
	icon_rect.visible = false
	btn.add_child(icon_rect)

	if is_hotbar:
		var key_lbl := Label.new()
		key_lbl.name = "Keycap"
		key_lbl.text = str(idx + 1)
		key_lbl.position = Vector2(4, 1)
		key_lbl.add_theme_font_size_override("font_size", 10)
		key_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		key_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
		key_lbl.add_theme_constant_override("outline_size", 2)
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(key_lbl)

	var q_lbl := Label.new()
	q_lbl.name = "Quality"
	q_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	q_lbl.offset_left = -26
	q_lbl.offset_right = -3
	q_lbl.offset_top = 1
	q_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	q_lbl.add_theme_font_size_override("font_size", 9)
	q_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	q_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	q_lbl.add_theme_constant_override("outline_size", 2)
	q_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(q_lbl)

	var count_lbl := Label.new()
	count_lbl.name = "Count"
	count_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	count_lbl.offset_left = -36
	count_lbl.offset_right = -4
	count_lbl.offset_top = -18
	count_lbl.offset_bottom = -4
	count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_lbl.add_theme_font_size_override("font_size", 11)
	count_lbl.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	count_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	count_lbl.add_theme_constant_override("outline_size", 2)
	count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(count_lbl)

	var name_lbl := Label.new()
	name_lbl.name = "MiniName"
	name_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	name_lbl.offset_left = 3
	name_lbl.offset_right = -3
	name_lbl.offset_top = -17
	name_lbl.offset_bottom = -4
	name_lbl.clip_text = true
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 8)
	name_lbl.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	name_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	name_lbl.add_theme_constant_override("outline_size", 2)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(name_lbl)

	var dur_bg := ColorRect.new()
	dur_bg.name = "DurBg"
	dur_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dur_bg.offset_left = 5
	dur_bg.offset_right = -5
	dur_bg.offset_top = -4
	dur_bg.offset_bottom = -1
	dur_bg.color = Color(0.03, 0.04, 0.06, 0.88)
	dur_bg.visible = false
	dur_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(dur_bg)

	var dur_fill := ColorRect.new()
	dur_fill.name = "DurFill"
	dur_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	dur_fill.color = COL_GREEN
	dur_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dur_bg.add_child(dur_fill)

	if is_chest:
		btn.gui_input.connect(_on_chest_slot_gui_input.bind(idx))
	else:
		btn.gui_input.connect(_on_slot_gui_input.bind(idx))
	return btn


func _populate_equip_button(btn: Button, eq_key: String, stack: Dictionary) -> void:
	var row: HBoxContainer = btn.get_node("Row") as HBoxContainer
	var icon_box: Control = row.get_node("IconBox") as Control
	var swatch: ColorRect = icon_box.get_node("Swatch") as ColorRect
	var icon_rect: TextureRect = icon_box.get_node("Icon") as TextureRect
	var lbl: Label = row.get_node("Title") as Label
	var dur_bar: ColorRect = btn.get_node("DurBar") as ColorRect
	var slot_name: String = str(EQUIP_LABELS.get(eq_key, eq_key))

	if _is_empty_stack(stack):
		icon_rect.texture = null
		icon_rect.visible = false
		swatch.visible = true
		swatch.color = Color(0.14, 0.17, 0.22, 0.45)
		lbl.text = "%s — Empty" % slot_name
		lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
		dur_bar.visible = false
		btn.tooltip_text = "%s slot (empty)" % slot_name
		return

	var item_id: String = str(stack.get("item_id", ""))
	var quality: int = int(stack.get("quality", 1))
	var dname: String = _get_item_display_name(item_id)
	var tex: Texture2D = _get_item_icon(item_id)
	if tex != null:
		icon_rect.texture = tex
		icon_rect.visible = true
		swatch.visible = false
	else:
		icon_rect.texture = null
		icon_rect.visible = false
		swatch.visible = true
		swatch.color = _get_item_color(item_id)

	lbl.text = "%s%s" % [dname, (" ★%d" % quality) if quality > 1 else ""]
	lbl.add_theme_color_override("font_color", COL_TEXT_PRIMARY)

	var max_dur: float = _get_max_durability(item_id, quality)
	var cur_dur: float = float(stack.get("durability", max_dur))
	var dur_ratio: float = clampf(cur_dur / maxf(1.0, max_dur), 0.0, 1.0)
	dur_bar.visible = true
	dur_bar.anchor_right = dur_ratio
	dur_bar.color = _durability_color(dur_ratio)
	btn.tooltip_text = "%s\nClick to unequip" % _build_item_tooltip(item_id, stack)


func _populate_slot_button(
	btn: Button,
	stack: Dictionary,
	_slot_idx: int,
	is_hotbar: bool,
	is_active_hb: bool,
	is_selected: bool
) -> void:
	var rim: Panel = btn.get_node("RimOverlay") as Panel
	var sel_ring: Panel = btn.get_node("SelOverlay") as Panel
	sel_ring.visible = is_selected or is_active_hb
	sel_ring.modulate = COL_GOLD_BRIGHT if is_selected else Color(0.55, 0.92, 1.0, 0.90)
	rim.visible = not sel_ring.visible
	rim.modulate = Color(0.95, 0.85, 0.52, 0.60) if is_hotbar else Color(0.82, 0.86, 0.92, 0.28)

	var swatch: ColorRect = btn.get_node("Swatch") as ColorRect
	var glyph: Label = btn.get_node("Glyph") as Label
	var icon_rect: TextureRect = btn.get_node("Icon") as TextureRect
	var q_lbl: Label = btn.get_node("Quality") as Label
	var count_lbl: Label = btn.get_node("Count") as Label
	var name_lbl: Label = btn.get_node("MiniName") as Label
	var dur_bg: ColorRect = btn.get_node("DurBg") as ColorRect
	var dur_fill: ColorRect = dur_bg.get_node("DurFill") as ColorRect

	if _is_empty_stack(stack):
		swatch.visible = false
		glyph.visible = false
		icon_rect.texture = null
		icon_rect.visible = false
		q_lbl.text = ""
		count_lbl.text = ""
		name_lbl.text = ""
		dur_bg.visible = false
		btn.tooltip_text = ""
		return

	var item_id: String = str(stack.get("item_id", ""))
	var cnt: int = int(stack.get("count", 0))
	var quality: int = int(stack.get("quality", 1))
	var dname: String = _get_item_display_name(item_id)

	var tex: Texture2D = _get_item_icon(item_id)
	if tex != null:
		icon_rect.texture = tex
		icon_rect.visible = true
		swatch.visible = false
		glyph.visible = false
	else:
		icon_rect.texture = null
		icon_rect.visible = false
		swatch.visible = true
		swatch.color = _get_item_color(item_id)
		glyph.visible = true
		glyph.text = _make_abbrev(dname)

	q_lbl.text = ("Q%d" % quality) if quality > 1 else ""
	count_lbl.text = str(cnt) if cnt > 1 else ""
	name_lbl.text = dname if cnt <= 1 else ""

	var def: Dictionary = _get_item_def(item_id)
	var show_dur: bool = bool(def.get("equippable", false))
	if show_dur:
		var max_dur: float = _get_max_durability(item_id, quality)
		var cur_dur: float = float(stack.get("durability", max_dur))
		var ratio: float = clampf(cur_dur / maxf(1.0, max_dur), 0.0, 1.0)
		dur_bg.visible = true
		dur_fill.anchor_right = ratio
		dur_fill.color = _durability_color(ratio)
	else:
		dur_bg.visible = false

	btn.tooltip_text = _build_item_tooltip(item_id, stack)


# ---------------------------------------------------------------------------
# Signal callbacks
# ---------------------------------------------------------------------------

func _on_slot_gui_input(event: InputEvent, slot_idx: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		var want_split: bool = mb.shift_pressed or _split_mode
		if want_split and _selected_slot >= 0 and _selected_slot != slot_idx and mb.ctrl_pressed:
			prompt_split_stack(_selected_slot, slot_idx)
		else:
			interact_slot_primary(slot_idx, want_split)
		accept_event()
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		interact_slot_secondary(slot_idx)
		accept_event()


func _on_chest_slot_gui_input(event: InputEvent, chest_slot_idx: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
		interact_chest_slot(chest_slot_idx, mb.shift_pressed)
		accept_event()


func _on_equip_gui_input(event: InputEvent, eq_key: String) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
		if _inv != null and _inv.has_method("unequip"):
			var ok: bool = bool(_inv.call("unequip", eq_key))
			if ok:
				_set_status("Unequipped %s." % str(EQUIP_LABELS.get(eq_key, eq_key)), COL_ACCENT_CYAN)
				refresh()
			else:
				_set_status("No free backpack slot to unequip.", COL_RED)
		accept_event()


func _on_split_mode_toggled(toggled_on: bool) -> void:
	_split_mode = toggled_on
	if not toggled_on:
		_cancel_pending_split()
	_set_status("Split mode ON — click a target slot to move half a stack." if toggled_on else "Split mode OFF.", COL_ACCENT_CYAN if toggled_on else COL_TEXT_MUTED)


func _on_split_confirm_pressed() -> void:
	if _pending_split_from >= 0 and _pending_split_to >= 0:
		_selected_slot = _pending_split_from
		split_selected_to(_pending_split_to, int(roundf(_split_spin.value)))
	else:
		_cancel_pending_split()


func _on_repair_all_pressed() -> void:
	perform_repair_all()


func _on_deposit_selected_pressed() -> void:
	deposit_selected_to_chest(-1)


func _on_quick_stack_pressed() -> void:
	if _inv == null or _chest == null or not is_instance_valid(_chest):
		return
	var sc: int = int(_chest.get("slot_count")) if _chest.get("slot_count") is int else 0
	var present_ids: Dictionary = {}
	for i: int in range(sc):
		var cs: Dictionary = _chest.call("get_slot", i)
		if not _is_empty_stack(cs):
			present_ids[str(cs.get("item_id", ""))] = true
	var total_moved: int = 0
	for j: int in range(HOTBAR_SLOTS, BACKPACK_SLOTS):
		var bs: Dictionary = _get_inv_slot(j)
		if _is_empty_stack(bs):
			continue
		if present_ids.has(str(bs.get("item_id", ""))):
			total_moved += int(_chest.call("try_deposit_from_inventory", _peer_id, _inv, j, -1))
	_set_status("Quick-stacked %d matching item(s)." % total_moved if total_moved > 0 else "No matching backpack stacks found.", COL_ACCENT_CYAN if total_moved > 0 else COL_TEXT_MUTED)
	refresh()


func _on_close_pressed() -> void:
	close_panel()
	close_requested.emit()


func _on_chest_close_pressed() -> void:
	var c: Variant = _chest
	set_chest(null, _peer_id)
	chest_close_requested.emit(c)


func _on_source_changed() -> void:
	if visible or _built:
		refresh()


func _on_chest_changed(_uid: String = "") -> void:
	if visible or _built:
		_refresh_chest()


func _cancel_pending_split() -> void:
	_pending_split_from = -1
	_pending_split_to = -1
	if _split_box != null:
		_split_box.visible = false


func _disconnect_all_signals() -> void:
	if _inv != null and is_instance_valid(_inv) and _inv.has_signal("changed"):
		if _inv.is_connected("changed", _on_source_changed):
			_inv.disconnect("changed", _on_source_changed)
	if _foods != null and is_instance_valid(_foods) and _foods.has_signal("changed"):
		if _foods.is_connected("changed", _on_source_changed):
			_foods.disconnect("changed", _on_source_changed)
	if _chest != null and is_instance_valid(_chest) and _chest.has_signal("changed"):
		if _chest.is_connected("changed", _on_chest_changed):
			_chest.disconnect("changed", _on_chest_changed)


# ---------------------------------------------------------------------------
# ItemDB & helper utilities (headless-safe)
# ---------------------------------------------------------------------------

func _get_item_db() -> Variant:
	if _item_db != null and is_instance_valid(_item_db):
		return _item_db
	_owns_item_db = false
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		var root: Window = (ml as SceneTree).root
		for node_name: String in ["Items", "ItemDB"]:
			var found: Node = root.get_node_or_null(node_name)
			if found != null:
				_item_db = found
				if _item_db.has_method("ensure_loaded"):
					_item_db.call("ensure_loaded")
				return _item_db
	if ResourceLoader.exists(ITEM_DB_PATH):
		var script_res: Resource = load(ITEM_DB_PATH)
		if script_res is GDScript:
			var inst: Variant = (script_res as GDScript).new()
			if inst != null:
				if inst.has_method("ensure_loaded"):
					inst.call("ensure_loaded")
				_item_db = inst
				_owns_item_db = inst is Node
				return _item_db
	return null


func _free_owned_db() -> void:
	if _owns_item_db and _item_db is Node:
		var n: Node = _item_db
		if is_instance_valid(n) and not n.is_inside_tree():
			n.free()
	_item_db = null
	_owns_item_db = false


func _get_inv_slot(idx: int) -> Dictionary:
	if _inv == null or not _inv.has_method("get_slot"):
		return {}
	var raw: Variant = _inv.call("get_slot", idx)
	if raw is Dictionary:
		return raw
	return {}


func _decrement_exact_slot(slot_idx: int, amount: int) -> void:
	if _inv == null or amount <= 0:
		return
	var arr: Variant = _inv.get("slots")
	if arr is Array and slot_idx >= 0 and slot_idx < (arr as Array).size():
		var slot: Dictionary = (arr as Array)[slot_idx]
		var left: int = int(slot.get("count", 0)) - amount
		if left <= 0:
			(arr as Array)[slot_idx] = {}
		else:
			slot["count"] = left
		if _inv.has_signal("changed"):
			_inv.emit_signal("changed")


func _is_empty_stack(s: Dictionary) -> bool:
	return s.is_empty() or str(s.get("item_id", "")).is_empty() or int(s.get("count", 0)) <= 0


func _get_item_def(item_id: String) -> Dictionary:
	var db: Variant = _get_item_db()
	if db != null and db.has_method("get_item"):
		var raw: Variant = db.call("get_item", item_id)
		if raw is Dictionary:
			return raw
	return {}


func _get_item_display_name(item_id: String) -> String:
	var def: Dictionary = _get_item_def(item_id)
	if def.is_empty():
		return item_id.replace("_", " ").capitalize()
	return str(def.get("name", item_id))


func _get_item_color(item_id: String) -> Color:
	var db: Variant = _get_item_db()
	if db != null and db.has_method("get_icon_color"):
		return db.call("get_icon_color", item_id) as Color
	return Color(0.55, 0.62, 0.72, 1.0)


func _get_max_durability(item_id: String, quality: int) -> float:
	if _inv != null and _inv.has_method("get_item_max_durability"):
		return maxf(1.0, float(_inv.call("get_item_max_durability", item_id, quality)))
	var db: Variant = _get_item_db()
	if db != null and db.has_method("get_item_stats"):
		var stats: Dictionary = db.call("get_item_stats", item_id, quality)
		return maxf(1.0, float(stats.get("max_durability", 100.0)))
	return 100.0


func _build_item_tooltip(item_id: String, stack: Dictionary) -> String:
	var db: Variant = _get_item_db()
	var quality: int = int(stack.get("quality", 1))
	var cnt: int = int(stack.get("count", 1))
	var stats: Dictionary = _get_item_def(item_id)
	if db != null and db.has_method("get_item_stats"):
		var sraw: Variant = db.call("get_item_stats", item_id, quality)
		if sraw is Dictionary and not (sraw as Dictionary).is_empty():
			stats = sraw
	var lines: Array[String] = []
	lines.append("%s%s (×%d)" % [str(stats.get("name", item_id)), (" [Lv %d]" % quality) if quality > 1 else "", cnt])
	var cat: String = str(stats.get("category", "")).replace("_", " ").capitalize()
	var w: float = float(stats.get("weight", 0.0)) * float(cnt)
	lines.append("%s · Weight: %.1f" % [cat, w])
	if stats.has("damage"):
		lines.append("Damage: %s  Poise: %s" % [str(stats.get("damage")), str(stats.get("poise", 0))])
	if stats.has("mining_power"):
		lines.append("Mining Power: %s" % str(stats.get("mining_power")))
	if stats.has("armor"):
		lines.append("Armor: %s" % str(stats.get("armor")))
	if stats.has("glide_speed"):
		lines.append("Glide: %.1f m/s · Sink: %.2f" % [float(stats.get("glide_speed", 0.0)), float(stats.get("sink_rate", 0.0))])
	if str(stats.get("category", "")) == "food":
		lines.append("+%d HP · +%d STA · %.1f HP/s (%dm)" % [
			int(roundf(float(stats.get("hp_bonus", 0.0)))),
			int(roundf(float(stats.get("stamina_bonus", 0.0)))),
			float(stats.get("regen_per_s", 0.0)),
			int(roundf(float(stats.get("duration_s", 600.0)) / 60.0)),
		])
	if bool(stats.get("equippable", false)):
		var max_d: float = float(stats.get("max_durability", 100.0))
		lines.append("Durability: %d / %d" % [int(roundf(float(stack.get("durability", max_d)))), int(roundf(max_d))])
	var desc: String = str(stats.get("desc", "")).strip_edges()
	if not desc.is_empty():
		lines.append(desc)
	if str(stats.get("category", "")) == "food":
		lines.append("[RMB] Eat")
	elif bool(stats.get("equippable", false)):
		lines.append("[RMB] Equip")
	return "\n".join(lines)


func _make_abbrev(dname: String) -> String:
	var parts: PackedStringArray = dname.split(" ", false)
	if parts.is_empty():
		return "?"
	if parts.size() == 1:
		return parts[0].left(3).to_upper()
	return (parts[0].left(1) + parts[1].left(2)).to_upper()


func _durability_color(ratio: float) -> Color:
	if ratio > 0.5:
		return COL_GREEN
	if ratio > 0.25:
		return COL_AMBER
	return COL_RED


func _set_status(msg: String, col: Color) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", col)


func _init_styleboxes() -> void:
	_sb_slot_normal = _make_tex_panel("slot_bed", 14.0, 0.0, 2.0, 2.0, Color.WHITE, COL_SLOT_BG, COL_BORDER_DIM)
	_sb_slot_hotbar = _make_tex_panel("slot_bed", 14.0, 0.0, 2.0, 2.0, Color(1.06, 1.02, 0.94, 1.0), COL_SLOT_HOTBAR, Color(0.76, 0.62, 0.30, 0.72))
	_sb_slot_active_hotbar = _make_tex_panel("slot_bed", 14.0, 0.0, 2.0, 2.0, Color(1.05, 1.12, 1.16, 1.0), COL_SLOT_HOTBAR, COL_ACCENT_CYAN)
	_sb_slot_selected = _make_tex_panel("slot_bed", 14.0, 0.0, 2.0, 2.0, Color(1.16, 1.08, 0.90, 1.0), COL_SLOT_SELECTED, COL_BORDER_GOLD)
	_sb_slot_hover = _make_tex_panel("slot_bed", 14.0, 0.0, 2.0, 2.0, Color(1.24, 1.24, 1.28, 1.0), COL_SLOT_HOVER, COL_ACCENT_CYAN)
	_sb_slot_rim = _make_tex_panel("slot_line", 14.0, 0.0, 0.0, 0.0, Color.WHITE, Color(0, 0, 0, 0), COL_BORDER_DIM)
	_sb_slot_on = _make_tex_panel("slot_on", 28.0, 6.0, 0.0, 0.0, Color.WHITE, Color(0, 0, 0, 0), COL_BORDER_GOLD)
	_sb_card_frame = _make_tex_panel("card_frame", 18.0, 0.0, 0.0, 0.0, Color.WHITE, Color(0, 0, 0, 0), COL_BORDER_GOLD)


func _style_primary_button(btn: Button) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_tex_panel("btn_primary", 24.0, 0.0, 16.0, 6.0, Color.WHITE, COL_AMBER, COL_GOLD_BRIGHT, 158, 44))
	btn.add_theme_stylebox_override("hover", _make_tex_panel("btn_primary", 24.0, 0.0, 16.0, 6.0, Color(1.12, 1.08, 0.98, 1.0), COL_GOLD_BRIGHT, COL_GOLD_BRIGHT, 158, 44))
	btn.add_theme_stylebox_override("pressed", _make_tex_panel("btn_primary", 24.0, 0.0, 16.0, 6.0, Color(0.84, 0.78, 0.68, 1.0), COL_AMBER.darkened(0.2), COL_BORDER_GOLD, 158, 44))
	btn.add_theme_stylebox_override("disabled", _make_tex_panel("btn_primary", 24.0, 0.0, 16.0, 6.0, Color(0.45, 0.45, 0.48, 0.72), Color(0.18, 0.18, 0.20, 0.75), Color(0.30, 0.30, 0.34, 0.65), 158, 44))
	btn.add_theme_color_override("font_color", COL_INK_DARK)
	btn.add_theme_color_override("font_hover_color", Color(0.08, 0.05, 0.02, 1.0))
	btn.add_theme_color_override("font_pressed_color", COL_INK_DARK)
	btn.add_theme_color_override("font_disabled_color", Color(0.22, 0.22, 0.24, 0.85))


func _style_secondary_button(btn: Button) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_tex_panel("btn_secondary", 16.0, 0.0, 10.0, 5.0, Color.WHITE, Color(0.10, 0.16, 0.26, 0.96), COL_BORDER_GOLD, 176, 40))
	btn.add_theme_stylebox_override("hover", _make_tex_panel("btn_hover", 18.0, 0.0, 10.0, 5.0, Color.WHITE, Color(0.18, 0.20, 0.24, 0.98), COL_GOLD_BRIGHT, 64, 40))
	btn.add_theme_stylebox_override("pressed", _make_tex_panel("btn_down", 18.0, 0.0, 10.0, 5.0, Color.WHITE, Color(0.12, 0.10, 0.12, 0.98), COL_BORDER_GOLD, 64, 40))
	btn.add_theme_stylebox_override("disabled", _make_tex_panel("btn_secondary", 16.0, 0.0, 10.0, 5.0, Color(0.55, 0.56, 0.60, 0.55), Color(0.07, 0.08, 0.10, 0.75), Color(0.22, 0.25, 0.30, 0.65), 176, 40))
	btn.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", COL_AMBER)
	btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.54, 0.60, 0.80))


func _style_action_button(btn: Button, accent: Color) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.11, 0.14, 0.20, 0.96), accent, 1, 6, 6))
	btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.16, 0.21, 0.29, 0.98), accent.lightened(0.2), 1, 6, 6))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(Color(0.08, 0.16, 0.22, 0.98), COL_BORDER_GOLD, 2, 6, 6))
	btn.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.07, 0.08, 0.10, 0.75), Color(0.22, 0.25, 0.30, 0.65), 1, 6, 6))
	btn.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.54, 0.8))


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


func _make_fill_style(col: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	return sb
