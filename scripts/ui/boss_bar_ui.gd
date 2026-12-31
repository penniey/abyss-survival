class_name BossBarUi
extends Control

## Top-center monumental boss health & poise bar for Abyssal Vale.
## Displays boss name, HP bar with trailing damage ghost, stagger/poise gauge
## with KNEELING! / STUNNED! state badges, and phase pips (P1 / P2 / P3).
## Headless-safe and strictly typed.

const BAR_WIDTH: float = 640.0
const BAR_HEIGHT: float = 22.0
const POISE_HEIGHT: float = 7.0
const GHOST_HOLD_S: float = 0.36
const GHOST_DRAIN_SPEED: float = 0.42
const FADE_SPEED: float = 6.5

const COL_BG: Color = Color(0.047, 0.063, 0.094, 0.88)
const COL_BORDER: Color = Color(0.56, 0.44, 0.24, 0.85)
const COL_BORDER_KNEEL: Color = Color(0.98, 0.80, 0.30, 0.98)
const COL_TRACK: Color = Color(0.08, 0.09, 0.13, 0.95)
const COL_HP_START: Color = Color(0.76, 0.16, 0.19, 1.0)
const COL_HP_ENRAGED: Color = Color(0.92, 0.28, 0.14, 1.0)
const COL_GHOST: Color = Color(0.98, 0.72, 0.32, 0.78)
const COL_POISE: Color = Color(0.28, 0.78, 0.78, 0.95)
const COL_POISE_HIGH: Color = Color(0.96, 0.76, 0.28, 1.0)
const COL_AMBER: Color = Color(0.96, 0.76, 0.30, 1.0)
const COL_TEAL: Color = Color(0.30, 0.86, 0.82, 1.0)
const COL_TEXT: Color = Color(0.95, 0.93, 0.88, 1.0)
const COL_MUTED: Color = Color(0.62, 0.68, 0.76, 0.90)
const COL_OUTLINE: Color = Color(0.02, 0.03, 0.05, 0.92)
const COL_PIP_OFF: Color = Color(0.14, 0.17, 0.23, 0.88)
const COL_PIP_ACTIVE: Color = Color(0.94, 0.68, 0.24, 1.0)
const COL_PIP_DONE: Color = Color(0.52, 0.20, 0.22, 0.92)

var _built: bool = false
var _boss: Node3D = null
var _target_alpha: float = 0.0
var _display_name: String = ""
var _hp: float = 0.0
var _max_hp: float = 1.0
var _ghost_ratio: float = 0.0
var _ghost_hold_timer: float = 0.0
var _last_hp_ratio: float = 0.0
var _poise: float = 0.0
var _max_poise: float = 1.0
var _phase: int = 1
var _total_phases: int = 2
var _is_kneeling: bool = false
var _is_stunned: bool = false
var _is_dead: bool = false
var _pulse_phase: float = 0.0
var _death_hide_timer: float = 0.0

# UI nodes
var _root_panel: PanelContainer = null
var _name_label: Label = null
var _state_badge: PanelContainer = null
var _state_label: Label = null
var _state_style: StyleBoxFlat = null
var _panel_style: StyleBoxFlat = null
var _phase_pips: Array[PanelContainer] = []
var _phase_pip_labels: Array[Label] = []
var _phase_pip_styles: Array[StyleBoxFlat] = []
var _hp_bar_area: Control = null
var _hp_ghost_rect: ColorRect = null
var _hp_fill_rect: ColorRect = null
var _hp_gloss_rect: ColorRect = null
var _hp_text: Label = null
var _poise_fill_rect: ColorRect = null
var _poise_text: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_built()
	if _boss == null and _target_alpha <= 0.0:
		modulate.a = 0.0
		visible = false


func _exit_tree() -> void:
	_disconnect_boss_signals()
	_boss = null


func _process(delta: float) -> void:
	step_ui(delta)


## Deterministic UI update helper safe for headless unit tests.
func step_ui(delta: float) -> void:
	_ensure_built()
	if delta < 0.0 or not is_finite(delta):
		return
	_pulse_phase += delta

	if _boss != null:
		if not is_instance_valid(_boss):
			clear_boss()
		else:
			_pull_boss_snapshot()

	if _is_dead and _death_hide_timer > 0.0:
		_death_hide_timer = maxf(0.0, _death_hide_timer - delta)
		if _death_hide_timer <= 0.0:
			_target_alpha = 0.0

	# Trailing damage ghost bar drains gently after a brief hold (frame-rate independent)
	var cur_ratio: float = clampf(_hp / maxf(1.0, _max_hp), 0.0, 1.0)
	if _ghost_ratio < cur_ratio:
		_ghost_ratio = cur_ratio
		_ghost_hold_timer = 0.0
	elif _ghost_ratio > cur_ratio:
		var drain_dt: float = delta
		if _ghost_hold_timer > 0.0:
			var used: float = minf(_ghost_hold_timer, drain_dt)
			_ghost_hold_timer -= used
			drain_dt -= used
		if drain_dt > 0.0:
			_ghost_ratio = maxf(cur_ratio, _ghost_ratio - GHOST_DRAIN_SPEED * drain_dt)

	modulate.a = move_toward(modulate.a, _target_alpha, FADE_SPEED * maxf(delta, 0.0))
	visible = modulate.a > 0.01 or _target_alpha > 0.01
	_refresh_visuals()


func bind_boss(boss: Node3D) -> void:
	_ensure_built()
	if boss == _boss and boss != null and is_instance_valid(boss):
		_pull_boss_snapshot()
		_refresh_visuals()
		return
	_disconnect_boss_signals()
	_boss = boss
	if _boss == null or not is_instance_valid(_boss):
		clear_boss()
		return

	_is_dead = false
	_death_hide_timer = 0.0
	_total_phases = _infer_total_phases(_boss)
	_connect_boss_signals(_boss)
	_pull_boss_snapshot()
	_ghost_ratio = clampf(_hp / maxf(1.0, _max_hp), 0.0, 1.0)
	_last_hp_ratio = _ghost_ratio
	_ghost_hold_timer = 0.0
	_target_alpha = 1.0
	visible = true
	if modulate.a < 0.05:
		modulate.a = 1.0
	_refresh_visuals()


func clear_boss() -> void:
	_disconnect_boss_signals()
	_boss = null
	_is_dead = false
	_is_kneeling = false
	_is_stunned = false
	_death_hide_timer = 0.0
	_target_alpha = 0.0
	if not is_inside_tree():
		modulate.a = 0.0
		visible = false


func get_bound_boss() -> Node3D:
	return _boss if (_boss != null and is_instance_valid(_boss)) else null


func is_showing() -> bool:
	return _target_alpha > 0.5 or visible


func set_boss_totals(total_phases: int) -> void:
	_total_phases = clampi(total_phases, 1, 3)
	_ensure_built()
	_refresh_visuals()


## Direct manual update for decoupled tests or network-synced boss bars.
func update_from_values(
	p_name: String,
	hp: float,
	max_hp_val: float,
	poise: float,
	max_poise_val: float,
	phase: int = 1,
	total_phases: int = 3,
	is_kneeling: bool = false,
	is_stunned: bool = false
) -> void:
	_ensure_built()
	_display_name = p_name.strip_edges() if not p_name.strip_edges().is_empty() else "BOSS"
	_max_hp = maxf(1.0, max_hp_val if is_finite(max_hp_val) else 1.0)
	_hp = clampf(hp if is_finite(hp) else 0.0, 0.0, _max_hp)
	var new_ratio: float = _hp / _max_hp
	if new_ratio < _last_hp_ratio - 0.001:
		_ghost_hold_timer = GHOST_HOLD_S
	elif new_ratio > _ghost_ratio:
		_ghost_ratio = new_ratio
	_last_hp_ratio = new_ratio
	_max_poise = maxf(1.0, max_poise_val if is_finite(max_poise_val) else 1.0)
	_poise = clampf(poise if is_finite(poise) else 0.0, 0.0, _max_poise)
	_total_phases = clampi(maxi(total_phases, phase), 1, 3)
	_phase = clampi(phase, 1, _total_phases)
	_is_kneeling = is_kneeling
	_is_stunned = is_stunned
	_is_dead = _hp <= 0.0
	_target_alpha = 1.0 if not _is_dead else 0.0
	visible = true
	modulate.a = 1.0
	_refresh_visuals()


func get_display_name() -> String:
	return _display_name


func get_hp_ratio() -> float:
	return clampf(_hp / maxf(1.0, _max_hp), 0.0, 1.0)


func get_ghost_ratio() -> float:
	return clampf(_ghost_ratio, 0.0, 1.0)


func get_poise_ratio() -> float:
	return clampf(_poise / maxf(1.0, _max_poise), 0.0, 1.0)


# ---------------------------------------------------------------------------
# Boss Signal & Property Plumbing
# ---------------------------------------------------------------------------

func _infer_total_phases(boss: Node3D) -> int:
	if boss.has_meta("total_phases"):
		return clampi(int(boss.get_meta("total_phases")), 1, 3)
	var max_p_v: Variant = boss.get("total_phases")
	if typeof(max_p_v) == TYPE_INT:
		return clampi(int(max_p_v), 1, 3)
	var mp_v: Variant = boss.get("max_phases")
	if typeof(mp_v) == TYPE_INT:
		return clampi(int(mp_v), 1, 3)
	var id_str: String = str(boss.get("monster_id")).to_lower()
	if id_str.contains("khafre") or boss.get("PHASE_3_THRESHOLD") != null:
		return 3
	return 2


func _pull_boss_snapshot() -> void:
	if _boss == null or not is_instance_valid(_boss):
		return
	var dname: Variant = _boss.get("display_name")
	_display_name = str(dname) if dname != null and not str(dname).is_empty() else _boss.name
	var max_hp_v: Variant = _boss.get("max_hp")
	var hp_v: Variant = _boss.get("current_hp")
	_max_hp = maxf(1.0, float(max_hp_v) if (max_hp_v is float or max_hp_v is int) else 100.0)
	_hp = clampf(float(hp_v) if (hp_v is float or hp_v is int) else _max_hp, 0.0, _max_hp)
	var new_ratio: float = _hp / _max_hp
	if new_ratio < _last_hp_ratio - 0.001:
		_ghost_hold_timer = GHOST_HOLD_S
	elif new_ratio > _ghost_ratio:
		_ghost_ratio = new_ratio
	_last_hp_ratio = new_ratio

	var max_p_v: Variant = _boss.get("max_poise")
	var p_v: Variant = _boss.get("current_poise")
	_max_poise = maxf(1.0, float(max_p_v) if (max_p_v is float or max_p_v is int) else 100.0)
	_poise = clampf(float(p_v) if (p_v is float or p_v is int) else 0.0, 0.0, _max_poise)

	var ph_v: Variant = _boss.get("phase")
	var ph: int = int(ph_v) if (ph_v is int or ph_v is float) else 1
	if ph > _total_phases:
		_total_phases = clampi(ph, 1, 3)
	_phase = clampi(ph, 1, _total_phases)

	var st_str: String = str(_boss.get("state")).to_lower()
	_is_kneeling = st_str == "kneel"
	_is_stunned = st_str == "parry_stun"
	var dead_v: Variant = _boss.get("is_dead")
	if (dead_v is bool and bool(dead_v)) or st_str == "dead" or _hp <= 0.0:
		if not _is_dead:
			_is_dead = true
			_death_hide_timer = 1.6


func _connect_boss_signals(boss: Node3D) -> void:
	if boss.has_signal("damaged") and not boss.is_connected("damaged", Callable(self, "_on_boss_damaged")):
		boss.connect("damaged", Callable(self, "_on_boss_damaged"))
	if boss.has_signal("kneeled") and not boss.is_connected("kneeled", Callable(self, "_on_boss_kneeled")):
		boss.connect("kneeled", Callable(self, "_on_boss_kneeled"))
	if boss.has_signal("stunned") and not boss.is_connected("stunned", Callable(self, "_on_boss_stunned")):
		boss.connect("stunned", Callable(self, "_on_boss_stunned"))
	if boss.has_signal("phase_changed") and not boss.is_connected("phase_changed", Callable(self, "_on_boss_phase_changed")):
		boss.connect("phase_changed", Callable(self, "_on_boss_phase_changed"))
	if boss.has_signal("state_changed") and not boss.is_connected("state_changed", Callable(self, "_on_boss_state_changed")):
		boss.connect("state_changed", Callable(self, "_on_boss_state_changed"))
	if boss.has_signal("died") and not boss.is_connected("died", Callable(self, "_on_boss_died")):
		boss.connect("died", Callable(self, "_on_boss_died"))


func _disconnect_boss_signals() -> void:
	if _boss == null or not is_instance_valid(_boss):
		return
	if _boss.has_signal("damaged") and _boss.is_connected("damaged", Callable(self, "_on_boss_damaged")):
		_boss.disconnect("damaged", Callable(self, "_on_boss_damaged"))
	if _boss.has_signal("kneeled") and _boss.is_connected("kneeled", Callable(self, "_on_boss_kneeled")):
		_boss.disconnect("kneeled", Callable(self, "_on_boss_kneeled"))
	if _boss.has_signal("stunned") and _boss.is_connected("stunned", Callable(self, "_on_boss_stunned")):
		_boss.disconnect("stunned", Callable(self, "_on_boss_stunned"))
	if _boss.has_signal("phase_changed") and _boss.is_connected("phase_changed", Callable(self, "_on_boss_phase_changed")):
		_boss.disconnect("phase_changed", Callable(self, "_on_boss_phase_changed"))
	if _boss.has_signal("state_changed") and _boss.is_connected("state_changed", Callable(self, "_on_boss_state_changed")):
		_boss.disconnect("state_changed", Callable(self, "_on_boss_state_changed"))
	if _boss.has_signal("died") and _boss.is_connected("died", Callable(self, "_on_boss_died")):
		_boss.disconnect("died", Callable(self, "_on_boss_died"))


func _on_boss_damaged(_amount: float, _is_weakpoint: bool, hp_left: float) -> void:
	_hp = clampf(hp_left, 0.0, _max_hp)
	_ghost_hold_timer = GHOST_HOLD_S
	_last_hp_ratio = _hp / maxf(1.0, _max_hp)
	_refresh_visuals()


func _on_boss_kneeled() -> void:
	_is_kneeling = true
	_is_stunned = false
	_poise = _max_poise
	_refresh_visuals()


func _on_boss_stunned() -> void:
	_is_stunned = true
	_refresh_visuals()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase > _total_phases:
		_total_phases = clampi(new_phase, 1, 3)
	_phase = clampi(new_phase, 1, _total_phases)
	_refresh_visuals()


func _on_boss_state_changed(_old_state: String, new_state: String) -> void:
	var st: String = new_state.to_lower()
	_is_kneeling = st == "kneel"
	_is_stunned = st == "parry_stun"
	if st == "dead":
		_is_dead = true
		_death_hide_timer = 1.6
	_refresh_visuals()


func _on_boss_died(_monster: Node, _loot: Array, _pos: Vector3) -> void:
	_hp = 0.0
	_is_dead = true
	_is_kneeling = false
	_is_stunned = false
	_death_hide_timer = 1.6
	_refresh_visuals()


# ---------------------------------------------------------------------------
# UI Construction & Rendering
# ---------------------------------------------------------------------------

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -(BAR_WIDTH + 36.0) * 0.5
	offset_right = (BAR_WIDTH + 36.0) * 0.5
	offset_top = 18.0
	offset_bottom = 114.0
	custom_minimum_size = Vector2(BAR_WIDTH + 36.0, 92.0)

	_root_panel = PanelContainer.new()
	_root_panel.name = "BossBarPanel"
	_root_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = COL_BG
	_panel_style.border_color = COL_BORDER
	_panel_style.set_border_width_all(2)
	_panel_style.set_corner_radius_all(6)
	_panel_style.content_margin_left = 18.0
	_panel_style.content_margin_right = 18.0
	_panel_style.content_margin_top = 10.0
	_panel_style.content_margin_bottom = 11.0
	_panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	_panel_style.shadow_size = 10
	_panel_style.shadow_offset = Vector2(0.0, 4.0)
	_root_panel.add_theme_stylebox_override("panel", _panel_style)
	add_child(_root_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 5)
	_root_panel.add_child(vbox)

	# Header row: Name | State Badge | Phase Pips
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)

	_name_label = _make_label("", 18, COL_TEXT)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_name_label)

	_state_badge = PanelContainer.new()
	_state_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_state_badge.visible = false
	_state_style = StyleBoxFlat.new()
	_state_style.bg_color = Color(0.96, 0.72, 0.20, 0.22)
	_state_style.border_color = COL_AMBER
	_state_style.set_border_width_all(1)
	_state_style.set_corner_radius_all(4)
	_state_style.content_margin_left = 8.0
	_state_style.content_margin_right = 8.0
	_state_style.content_margin_top = 2.0
	_state_style.content_margin_bottom = 2.0
	_state_badge.add_theme_stylebox_override("panel", _state_style)
	header.add_child(_state_badge)

	_state_label = _make_label("KNEELING!", 11, COL_AMBER)
	_state_badge.add_child(_state_label)

	var pips_row := HBoxContainer.new()
	pips_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pips_row.add_theme_constant_override("separation", 4)
	header.add_child(pips_row)

	for i: int in range(3):
		var pip := PanelContainer.new()
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.custom_minimum_size = Vector2(30.0, 20.0)
		var pstyle := StyleBoxFlat.new()
		pstyle.bg_color = COL_PIP_OFF
		pstyle.border_color = COL_BORDER
		pstyle.set_border_width_all(1)
		pstyle.set_corner_radius_all(3)
		pstyle.content_margin_left = 4.0
		pstyle.content_margin_right = 4.0
		pstyle.content_margin_top = 1.0
		pstyle.content_margin_bottom = 1.0
		pip.add_theme_stylebox_override("panel", pstyle)
		var plbl := _make_label("P%d" % (i + 1), 11, COL_TEXT)
		plbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pip.add_child(plbl)
		pips_row.add_child(pip)
		_phase_pips.append(pip)
		_phase_pip_labels.append(plbl)
		_phase_pip_styles.append(pstyle)

	# Monumental HP bar track with trailing damage ghost & sheen
	var hp_frame := PanelContainer.new()
	hp_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_frame.custom_minimum_size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	var hp_frame_style := StyleBoxFlat.new()
	hp_frame_style.bg_color = COL_TRACK
	hp_frame_style.border_color = Color(0.32, 0.28, 0.24, 0.90)
	hp_frame_style.set_border_width_all(1)
	hp_frame_style.set_corner_radius_all(3)
	hp_frame.add_theme_stylebox_override("panel", hp_frame_style)
	vbox.add_child(hp_frame)

	_hp_bar_area = Control.new()
	_hp_bar_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar_area.clip_contents = true
	hp_frame.add_child(_hp_bar_area)

	_hp_ghost_rect = ColorRect.new()
	_hp_ghost_rect.name = "GhostBar"
	_hp_ghost_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_ghost_rect.color = COL_GHOST
	_hp_ghost_rect.anchor_left = 0.0
	_hp_ghost_rect.anchor_top = 0.0
	_hp_ghost_rect.anchor_bottom = 1.0
	_hp_ghost_rect.anchor_right = 1.0
	_hp_bar_area.add_child(_hp_ghost_rect)

	_hp_fill_rect = ColorRect.new()
	_hp_fill_rect.name = "HpFill"
	_hp_fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_fill_rect.color = COL_HP_START
	_hp_fill_rect.anchor_left = 0.0
	_hp_fill_rect.anchor_top = 0.0
	_hp_fill_rect.anchor_bottom = 1.0
	_hp_fill_rect.anchor_right = 1.0
	_hp_bar_area.add_child(_hp_fill_rect)

	_hp_gloss_rect = ColorRect.new()
	_hp_gloss_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_gloss_rect.color = Color(1.0, 0.95, 0.88, 0.14)
	_hp_gloss_rect.anchor_left = 0.0
	_hp_gloss_rect.anchor_top = 0.0
	_hp_gloss_rect.anchor_right = 1.0
	_hp_gloss_rect.anchor_bottom = 0.36
	_hp_bar_area.add_child(_hp_gloss_rect)

	_hp_text = _make_label("0 / 0", 12, COL_TEXT)
	_hp_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_bar_area.add_child(_hp_text)

	# Poise / Stagger gauge row
	var poise_row := HBoxContainer.new()
	poise_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	poise_row.add_theme_constant_override("separation", 8)
	vbox.add_child(poise_row)

	var poise_cap := _make_label("STAGGER", 10, COL_MUTED)
	poise_cap.custom_minimum_size = Vector2(58.0, 0.0)
	poise_row.add_child(poise_cap)

	var poise_track := PanelContainer.new()
	poise_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	poise_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	poise_track.custom_minimum_size = Vector2(0.0, POISE_HEIGHT + 2.0)
	var poise_track_style := StyleBoxFlat.new()
	poise_track_style.bg_color = COL_TRACK
	poise_track_style.border_color = Color(0.20, 0.30, 0.36, 0.85)
	poise_track_style.set_border_width_all(1)
	poise_track_style.set_corner_radius_all(2)
	poise_track.add_theme_stylebox_override("panel", poise_track_style)
	poise_row.add_child(poise_track)

	var poise_area := Control.new()
	poise_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	poise_area.clip_contents = true
	poise_track.add_child(poise_area)

	_poise_fill_rect = ColorRect.new()
	_poise_fill_rect.name = "PoiseFill"
	_poise_fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_poise_fill_rect.color = COL_POISE
	_poise_fill_rect.anchor_left = 0.0
	_poise_fill_rect.anchor_top = 0.0
	_poise_fill_rect.anchor_bottom = 1.0
	_poise_fill_rect.anchor_right = 0.0
	poise_area.add_child(_poise_fill_rect)

	_poise_text = _make_label("0%", 10, COL_MUTED)
	_poise_text.custom_minimum_size = Vector2(44.0, 0.0)
	_poise_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	poise_row.add_child(_poise_text)


func _refresh_visuals() -> void:
	if not _built:
		return
	_name_label.text = _display_name.to_upper()

	var hp_ratio: float = clampf(_hp / maxf(1.0, _max_hp), 0.0, 1.0)
	var ghost_r: float = clampf(maxf(_ghost_ratio, hp_ratio), 0.0, 1.0)
	_hp_fill_rect.anchor_right = hp_ratio
	_hp_ghost_rect.anchor_right = ghost_r
	_hp_fill_rect.color = COL_HP_ENRAGED if _phase >= _total_phases and _total_phases >= 2 else COL_HP_START
	_hp_text.text = "%d / %d" % [ceili(_hp), roundi(_max_hp)]

	var poise_ratio: float = 1.0 if _is_kneeling else clampf(_poise / maxf(1.0, _max_poise), 0.0, 1.0)
	_poise_fill_rect.anchor_right = poise_ratio
	var pulse: float = 0.5 + 0.5 * sin(_pulse_phase * 8.0)
	if _is_kneeling:
		_poise_fill_rect.color = COL_POISE_HIGH.lerp(Color(1.0, 0.94, 0.65, 1.0), pulse * 0.6)
		_poise_text.text = "BREAK!"
		_poise_text.add_theme_color_override("font_color", COL_AMBER)
		_panel_style.border_color = COL_BORDER.lerp(COL_BORDER_KNEEL, 0.55 + 0.45 * pulse)
	else:
		_poise_fill_rect.color = COL_POISE.lerp(COL_POISE_HIGH, clampf(poise_ratio * 1.15 - 0.15, 0.0, 1.0))
		_poise_text.text = "%d%%" % roundi(poise_ratio * 100.0)
		_poise_text.add_theme_color_override("font_color", COL_MUTED)
		_panel_style.border_color = COL_BORDER

	if _is_kneeling:
		_state_badge.visible = true
		_state_label.text = "KNEELING!"
		_state_label.add_theme_color_override("font_color", COL_AMBER)
		_state_style.bg_color = Color(0.96, 0.72, 0.20, 0.22 + 0.14 * pulse)
		_state_style.border_color = COL_AMBER
	elif _is_stunned:
		_state_badge.visible = true
		_state_label.text = "STUNNED!"
		_state_label.add_theme_color_override("font_color", COL_TEAL)
		_state_style.bg_color = Color(0.24, 0.80, 0.76, 0.22 + 0.12 * pulse)
		_state_style.border_color = COL_TEAL
	else:
		_state_badge.visible = false

	for i: int in range(3):
		var pip: PanelContainer = _phase_pips[i]
		pip.visible = i < _total_phases
		var pstyle: StyleBoxFlat = _phase_pip_styles[i]
		var plbl: Label = _phase_pip_labels[i]
		var p_num: int = i + 1
		if p_num < _phase:
			pstyle.bg_color = COL_PIP_DONE
			pstyle.border_color = Color(0.76, 0.34, 0.32, 0.90)
			plbl.add_theme_color_override("font_color", COL_MUTED)
		elif p_num == _phase:
			pstyle.bg_color = COL_PIP_ACTIVE
			pstyle.border_color = Color(1.0, 0.90, 0.56, 1.0)
			plbl.add_theme_color_override("font_color", Color(0.08, 0.06, 0.04, 1.0))
		else:
			pstyle.bg_color = COL_PIP_OFF
			pstyle.border_color = Color(0.32, 0.38, 0.48, 0.70)
			plbl.add_theme_color_override("font_color", COL_MUTED)


func _make_label(txt: String, font_size: int, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", COL_OUTLINE)
	lbl.add_theme_constant_override("outline_size", 2)
	return lbl
