class_name ProgressionCodexUi
extends Control

## 3-Biome Valheim Progression Codex & 8 Passive Skills (1-100 bars) for Abyssal Vale.
## Zero active ability or mana tabs: pure boss milestone unlocks + passive skill mastery.
## Headless-safe and decoupled from scene autoloads.

signal close_requested

const PASSIVE_SKILLS_PATH: String = "res://scripts/systems/passive_skills.gd"

const BOSS_MILESTONES: Array[Dictionary] = [
	{
		"index": 1,
		"biome_id": 0,
		"biome_name": "Sunless Hollows",
		"boss_name": "Aether Colossus",
		"boss_key": "colossus_heartstone",
		"trophy_id": "trophy_aether_colossus",
		"altar": "Crown Altar (3× Aether Shard)",
		"tier_label": "Tier 1 → Tier 2",
		"accent": Color(0.32, 0.78, 0.92, 1.0),
		"unlocks": [
			"Smelter & Forge stations (+ Bellows, Aether Anvil)",
			"Aether-Silver Pickaxe & Tier 2 Copper/Silver gear",
			"Spore Membrane Glider (T2) & Hip Lantern T2",
			"Waystone Portal & Standing Brazier",
		],
	},
	{
		"index": 2,
		"biome_id": 1,
		"biome_name": "Mycelial Deep",
		"boss_name": "Mycelia Sovereign",
		"boss_key": "sovereign_resin_core",
		"trophy_id": "trophy_mycelia_sovereign",
		"altar": "Spore Altar (3× Spore Crown)",
		"tier_label": "Tier 2 → Tier 3",
		"accent": Color(0.28, 0.80, 0.66, 1.0),
		"unlocks": [
			"Blast Furnace & Artisan Bench stations",
			"Stone Masonry (Floors, Walls, Pillars, Arches, Stairs)",
			"Sunsteel Pickaxe & Tier 3 Sunsteel / Obsidian gear",
			"Gilded Sunwing Glider (T3) & Crypt Armor set",
		],
	},
	{
		"index": 3,
		"biome_id": 2,
		"biome_name": "Gilded Crypt",
		"boss_name": "Khafre, Sunless Colossus",
		"boss_key": "crown_of_khafre",
		"trophy_id": "trophy_khafre",
		"altar": "Pharaoh Dais (3× Pharaoh Relic)",
		"tier_label": "Apex Mastery",
		"accent": Color(0.92, 0.74, 0.30, 1.0),
		"unlocks": [
			"Crown of Khafre Trophy Boon (Trophy Shrine)",
			"Khafre's Edge legendary blade (Artisan Bench)",
			"Realm Mastery: All 3 Biome Sanctums Conquered",
		],
	},
]

const SKILL_META: Array[Dictionary] = [
	{"id": "swords", "name": "Swords", "color": Color(0.42, 0.82, 0.96, 1.0), "kind": "combat"},
	{"id": "greatswords", "name": "Greatswords", "color": Color(0.92, 0.68, 0.32, 1.0), "kind": "combat"},
	{"id": "bows", "name": "Bows", "color": Color(0.48, 0.86, 0.56, 1.0), "kind": "combat"},
	{"id": "axes", "name": "Axes", "color": Color(0.86, 0.54, 0.38, 1.0), "kind": "gather"},
	{"id": "pickaxes", "name": "Pickaxes", "color": Color(0.68, 0.78, 0.92, 1.0), "kind": "gather"},
	{"id": "blocking", "name": "Blocking", "color": Color(0.76, 0.66, 0.94, 1.0), "kind": "utility"},
	{"id": "running", "name": "Running", "color": Color(0.38, 0.86, 0.76, 1.0), "kind": "utility"},
	{"id": "gliding", "name": "Gliding", "color": Color(0.96, 0.84, 0.42, 1.0), "kind": "utility"},
]

const COL_BACKDROP: Color = Color(0.02, 0.03, 0.05, 0.56)
const COL_PANEL_BG: Color = Color(0.06, 0.08, 0.11, 0.96)
const COL_PANEL_INNER: Color = Color(0.09, 0.12, 0.16, 0.96)
const COL_BORDER_GOLD: Color = Color(0.84, 0.68, 0.34, 0.90)
const COL_BORDER_DIM: Color = Color(0.28, 0.34, 0.42, 0.85)
const COL_ACCENT_CYAN: Color = Color(0.32, 0.84, 0.90, 0.96)
const COL_TEXT_PRIMARY: Color = Color(0.93, 0.94, 0.96, 1.0)
const COL_TEXT_MUTED: Color = Color(0.62, 0.68, 0.76, 1.0)
const COL_GREEN: Color = Color(0.36, 0.85, 0.56, 1.0)

var _built: bool = false
var _world_state: Variant = null
var _passive_skills: Variant = null
var _defeated_keys: Array[String] = []
var _placed_trophies: Array[String] = []

var _summary_label: Label = null
var _grace_label: Label = null
var _boss_cards_hbox: HBoxContainer = null
var _skills_grid: GridContainer = null

var _boss_states_cache: Array[Dictionary] = []
var _skill_states_cache: Array[Dictionary] = []


func _ready() -> void:
	ensure_built()
	refresh()


func _exit_tree() -> void:
	_disconnect_skills()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_disconnect_skills()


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
	panel.name = "ProgressionCodexPanel"
	panel.add_theme_stylebox_override("panel", _make_panel_style(COL_PANEL_BG, COL_BORDER_GOLD, 2, 12, 16))
	panel.custom_minimum_size = Vector2(920, 580)
	center.add_child(panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 12)
	panel.add_child(main_vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "EXPEDITION CODEX"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", COL_BORDER_GOLD)
	header.add_child(title)

	_summary_label = Label.new()
	_summary_label.name = "SummaryLabel"
	_summary_label.text = "Bosses: 0 / 3  ·  Trophies Mounted: 0 / 3"
	_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_summary_label.add_theme_font_size_override("font_size", 13)
	_summary_label.add_theme_color_override("font_color", COL_ACCENT_CYAN)
	header.add_child(_summary_label)

	_grace_label = Label.new()
	_grace_label.name = "GraceLabel"
	_grace_label.visible = false
	_grace_label.add_theme_font_size_override("font_size", 12)
	_grace_label.add_theme_color_override("font_color", COL_GREEN)
	header.add_child(_grace_label)

	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(32, 28)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.10, 0.13, 0.19, 0.96), COL_BORDER_DIM, 1, 6, 6))
	close_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.16, 0.21, 0.29, 0.98), COL_BORDER_GOLD, 1, 6, 6))
	close_btn.pressed.connect(_on_close_pressed)
	header.add_child(close_btn)

	# Section 1: 3-Biome Boss Journey
	var boss_hdr := Label.new()
	boss_hdr.text = "3-BIOME BOSS PROGRESSION"
	boss_hdr.add_theme_font_size_override("font_size", 13)
	boss_hdr.add_theme_color_override("font_color", COL_BORDER_GOLD)
	main_vbox.add_child(boss_hdr)

	_boss_cards_hbox = HBoxContainer.new()
	_boss_cards_hbox.name = "BossCards"
	_boss_cards_hbox.add_theme_constant_override("separation", 12)
	main_vbox.add_child(_boss_cards_hbox)

	# Section 2: 8 Passive Skills (1-100)
	var skill_hdr := Label.new()
	skill_hdr.text = "PASSIVE SKILLS (1–100 · IMPROVED BY DOING)"
	skill_hdr.add_theme_font_size_override("font_size", 13)
	skill_hdr.add_theme_color_override("font_color", COL_BORDER_GOLD)
	main_vbox.add_child(skill_hdr)

	var skills_panel := PanelContainer.new()
	skills_panel.add_theme_stylebox_override("panel", _make_panel_style(COL_PANEL_INNER, COL_BORDER_DIM, 1, 8, 12))
	skills_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(skills_panel)

	_skills_grid = GridContainer.new()
	_skills_grid.name = "PassiveSkillsGrid"
	_skills_grid.columns = 2
	_skills_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skills_grid.add_theme_constant_override("h_separation", 20)
	_skills_grid.add_theme_constant_override("v_separation", 10)
	skills_panel.add_child(_skills_grid)


func bind_progression(world_state: Variant = null, passive_skills: Variant = null) -> void:
	ensure_built()
	_disconnect_skills()
	_world_state = world_state
	_passive_skills = passive_skills
	_defeated_keys.clear()
	_placed_trophies.clear()
	_sync_from_world_state()
	_connect_skills()
	refresh()


func bind_raw(defeated_boss_keys: Array, placed_trophies: Array = [], passive_skills: Variant = null) -> void:
	ensure_built()
	_disconnect_skills()
	_world_state = null
	_passive_skills = passive_skills
	_defeated_keys.clear()
	_placed_trophies.clear()
	for k: Variant in defeated_boss_keys:
		var ks: String = str(k).strip_edges()
		if not ks.is_empty() and not _defeated_keys.has(ks):
			_defeated_keys.append(ks)
	for t: Variant in placed_trophies:
		var ts: String = str(t).strip_edges()
		if not ts.is_empty() and not _placed_trophies.has(ts):
			_placed_trophies.append(ts)
	_connect_skills()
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


func get_boss_states() -> Array[Dictionary]:
	return _boss_states_cache.duplicate(true)


func get_skill_states() -> Array[Dictionary]:
	return _skill_states_cache.duplicate(true)


func get_defeated_count() -> int:
	var cnt: int = 0
	for bs: Dictionary in _boss_states_cache:
		if bool(bs.get("defeated", false)):
			cnt += 1
	return cnt


func refresh() -> void:
	ensure_built()
	if _world_state != null:
		_sync_from_world_state()
	_rebuild_boss_cards()
	_rebuild_skill_bars()

	var defeated_cnt: int = get_defeated_count()
	var trophy_cnt: int = 0
	for bs: Dictionary in _boss_states_cache:
		if bool(bs.get("trophy_mounted", false)):
			trophy_cnt += 1
	_summary_label.text = "Bosses: %d / 3  ·  Trophies Mounted: %d / 3" % [defeated_cnt, trophy_cnt]

	if _passive_skills != null and _passive_skills.has_method("is_no_skill_drain_active"):
		var active: bool = bool(_passive_skills.call("is_no_skill_drain_active"))
		if active:
			var rem: int = int(ceilf(float(_passive_skills.call("get_no_skill_drain_remaining_s"))))
			_grace_label.visible = true
			_grace_label.text = "No Skill Drain (%d:%02d)" % [rem / 60, rem % 60]
		else:
			_grace_label.visible = false
	else:
		_grace_label.visible = false


# ---------------------------------------------------------------------------
# Card & bar builders
# ---------------------------------------------------------------------------

func _rebuild_boss_cards() -> void:
	for child: Node in _boss_cards_hbox.get_children():
		_boss_cards_hbox.remove_child(child)
		child.queue_free()
	_boss_states_cache.clear()

	for i: int in range(BOSS_MILESTONES.size()):
		var spec: Dictionary = BOSS_MILESTONES[i]
		var bkey: String = str(spec["boss_key"])
		var trophy_id: String = str(spec["trophy_id"])
		var defeated: bool = _defeated_keys.has(bkey)
		var trophy_mounted: bool = _placed_trophies.has(trophy_id)
		var prev_done: bool = (i == 0) or _defeated_keys.has(str(BOSS_MILESTONES[i - 1]["boss_key"]))
		var status_text: String = "DEFEATED" if defeated else ("ACTIVE TARGET" if prev_done else "SEALED")
		var accent: Color = spec["accent"] as Color
		var border_col: Color = COL_BORDER_GOLD if (defeated and i == 2) else (COL_GREEN if defeated else (accent if prev_done else COL_BORDER_DIM))

		_boss_states_cache.append({
			"index": int(spec["index"]),
			"boss_key": bkey,
			"boss_name": str(spec["boss_name"]),
			"trophy_id": trophy_id,
			"defeated": defeated,
			"trophy_mounted": trophy_mounted,
			"status": status_text,
		})

		var card := PanelContainer.new()
		card.name = "BossCard_%d" % int(spec["index"])
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(270, 226)
		card.add_theme_stylebox_override("panel", _make_panel_style(COL_PANEL_INNER, border_col, 2 if defeated else 1, 10, 12))
		_boss_cards_hbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var strip := ColorRect.new()
		strip.custom_minimum_size = Vector2(0, 4)
		strip.color = accent
		cv.add_child(strip)

		var top_row := HBoxContainer.new()
		cv.add_child(top_row)

		var b_lbl := Label.new()
		b_lbl.text = "BOSS %d · %s" % [int(spec["index"]), str(spec["biome_name"]).to_upper()]
		b_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_lbl.add_theme_font_size_override("font_size", 11)
		b_lbl.add_theme_color_override("font_color", accent)
		top_row.add_child(b_lbl)

		var st_lbl := Label.new()
		st_lbl.text = status_text
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.add_theme_color_override("font_color", COL_GREEN if defeated else (COL_ACCENT_CYAN if prev_done else COL_TEXT_MUTED))
		top_row.add_child(st_lbl)

		var name_lbl := Label.new()
		name_lbl.text = str(spec["boss_name"])
		name_lbl.add_theme_font_size_override("font_size", 17)
		name_lbl.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
		cv.add_child(name_lbl)

		var tier_lbl := Label.new()
		tier_lbl.text = "%s  ·  %s" % [str(spec["tier_label"]), str(spec["altar"])]
		tier_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tier_lbl.add_theme_font_size_override("font_size", 11)
		tier_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
		cv.add_child(tier_lbl)

		var unlk_hdr := Label.new()
		unlk_hdr.text = "UNLOCKS:" if not defeated else "UNLOCKED:"
		unlk_hdr.add_theme_font_size_override("font_size", 11)
		unlk_hdr.add_theme_color_override("font_color", COL_BORDER_GOLD if defeated else COL_TEXT_MUTED)
		cv.add_child(unlk_hdr)

		for u_text_v: Variant in (spec["unlocks"] as Array):
			var u_lbl := Label.new()
			u_lbl.text = "%s %s" % [("✓" if defeated else "○"), str(u_text_v)]
			u_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			u_lbl.add_theme_font_size_override("font_size", 11)
			u_lbl.add_theme_color_override("font_color", COL_TEXT_PRIMARY if defeated else COL_TEXT_MUTED)
			cv.add_child(u_lbl)

		var trophy_lbl := Label.new()
		trophy_lbl.text = (
			"★ Trophy Mounted at Shrine"
			if trophy_mounted
			else ("◆ Defeat to claim Trophy" if not defeated else "◇ Mount Trophy at Shrine")
		)
		trophy_lbl.add_theme_font_size_override("font_size", 11)
		trophy_lbl.add_theme_color_override("font_color", COL_BORDER_GOLD if trophy_mounted else (COL_ACCENT_CYAN if defeated else COL_TEXT_MUTED))
		cv.add_child(trophy_lbl)


func _rebuild_skill_bars() -> void:
	for child: Node in _skills_grid.get_children():
		_skills_grid.remove_child(child)
		child.queue_free()
	_skill_states_cache.clear()

	for meta: Dictionary in SKILL_META:
		var sid: String = str(meta["id"])
		var sname: String = str(meta["name"])
		var col: Color = meta["color"] as Color
		var kind: String = str(meta["kind"])

		var level: int = 1
		var xp_prog: float = 0.0
		var dmg_mult: float = 1.0
		var sta_mult: float = 1.0
		var gather_mult: float = 1.0

		if _passive_skills != null:
			if _passive_skills.has_method("get_level"):
				level = clampi(int(_passive_skills.call("get_level", sid)), 1, 100)
			if _passive_skills.has_method("get_level_progress"):
				xp_prog = clampf(float(_passive_skills.call("get_level_progress", sid)), 0.0, 1.0)
			if _passive_skills.has_method("get_damage_mult"):
				dmg_mult = float(_passive_skills.call("get_damage_mult", sid))
			if _passive_skills.has_method("get_stamina_mult"):
				sta_mult = float(_passive_skills.call("get_stamina_mult", sid))
			if _passive_skills.has_method("get_gather_mult"):
				gather_mult = float(_passive_skills.call("get_gather_mult", sid))

		var bonus_text: String = _format_skill_bonus(kind, dmg_mult, sta_mult, gather_mult)
		_skill_states_cache.append({
			"id": sid,
			"name": sname,
			"level": level,
			"xp_progress": xp_prog,
			"bonus": bonus_text,
		})

		var row := VBoxContainer.new()
		row.name = "Skill_%s" % sid
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 3)
		_skills_grid.add_child(row)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		row.add_child(top)

		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(10, 10)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.color = col
		top.add_child(pip)

		var nm := Label.new()
		nm.text = sname
		nm.custom_minimum_size = Vector2(106, 0)
		nm.add_theme_font_size_override("font_size", 13)
		nm.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
		top.add_child(nm)

		var bonus_lbl := Label.new()
		bonus_lbl.text = bonus_text
		bonus_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bonus_lbl.add_theme_font_size_override("font_size", 11)
		bonus_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
		top.add_child(bonus_lbl)

		var lv_lbl := Label.new()
		lv_lbl.text = "Lv %d / 100" % level
		lv_lbl.add_theme_font_size_override("font_size", 12)
		lv_lbl.add_theme_color_override("font_color", col)
		top.add_child(lv_lbl)

		var bar := ProgressBar.new()
		bar.name = "Bar_%s" % sid
		bar.min_value = 1.0
		bar.max_value = 100.0
		bar.value = float(level)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 12)
		bar.add_theme_stylebox_override("background", _make_panel_style(Color(0.04, 0.06, 0.09, 1.0), COL_BORDER_DIM, 1, 4, 0))
		bar.add_theme_stylebox_override("fill", _make_fill_style(col, 4))
		bar.tooltip_text = "%s Level %d / 100 (XP to next: %d%%)\n%s" % [sname, level, int(roundf(xp_prog * 100.0)), bonus_text]
		row.add_child(bar)


func _format_skill_bonus(kind: String, dmg_mult: float, sta_mult: float, gather_mult: float) -> String:
	var dmg_pct: int = int(roundf((dmg_mult - 1.0) * 100.0))
	var sta_pct: int = int(roundf((1.0 - sta_mult) * 100.0))
	var gth_pct: int = int(roundf((gather_mult - 1.0) * 100.0))
	match kind:
		"combat":
			return "+%d%% DMG · -%d%% STA" % [dmg_pct, sta_pct]
		"gather":
			return "+%d%% Yield · -%d%% STA" % [gth_pct, sta_pct]
		_:
			return "-%d%% STA cost" % sta_pct


# ---------------------------------------------------------------------------
# Sync & signal helpers
# ---------------------------------------------------------------------------

func _sync_from_world_state() -> void:
	if _world_state == null:
		return
	_defeated_keys.clear()
	var raw_def: Variant = _world_state.get("defeated_bosses")
	if raw_def is Array:
		for b_v: Variant in (raw_def as Array):
			var bs: String = str(b_v).strip_edges()
			if not bs.is_empty() and not _defeated_keys.has(bs):
				_defeated_keys.append(bs)
	_placed_trophies.clear()
	var raw_tr: Variant = _world_state.get("placed_trophies")
	if raw_tr is Array:
		for t_v: Variant in (raw_tr as Array):
			var ts: String = str(t_v).strip_edges()
			if not ts.is_empty() and not _placed_trophies.has(ts):
				_placed_trophies.append(ts)


func _connect_skills() -> void:
	if _passive_skills == null or not is_instance_valid(_passive_skills):
		return
	if _passive_skills.has_signal("xp_gained") and not _passive_skills.is_connected("xp_gained", _on_skill_changed):
		_passive_skills.connect("xp_gained", _on_skill_changed)
	if _passive_skills.has_signal("skill_leveled_up") and not _passive_skills.is_connected("skill_leveled_up", _on_skill_leveled):
		_passive_skills.connect("skill_leveled_up", _on_skill_leveled)
	if _passive_skills.has_signal("death_penalty_applied") and not _passive_skills.is_connected("death_penalty_applied", _on_death_penalty):
		_passive_skills.connect("death_penalty_applied", _on_death_penalty)


func _disconnect_skills() -> void:
	if _passive_skills == null or not is_instance_valid(_passive_skills):
		return
	if _passive_skills.has_signal("xp_gained") and _passive_skills.is_connected("xp_gained", _on_skill_changed):
		_passive_skills.disconnect("xp_gained", _on_skill_changed)
	if _passive_skills.has_signal("skill_leveled_up") and _passive_skills.is_connected("skill_leveled_up", _on_skill_leveled):
		_passive_skills.disconnect("skill_leveled_up", _on_skill_leveled)
	if _passive_skills.has_signal("death_penalty_applied") and _passive_skills.is_connected("death_penalty_applied", _on_death_penalty):
		_passive_skills.disconnect("death_penalty_applied", _on_death_penalty)


func _on_skill_changed(_sid: String, _lvl: int, _xp: float) -> void:
	if visible or _built:
		refresh()


func _on_skill_leveled(_sid: String, _lvl: int) -> void:
	if visible or _built:
		refresh()


func _on_death_penalty() -> void:
	if visible or _built:
		refresh()


func _on_close_pressed() -> void:
	close_panel()
	close_requested.emit()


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
