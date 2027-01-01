class_name GameHud
extends CanvasLayer

## Pure Valheim survival + no-ability melee/bow/glide HUD for Abyssal Vale.
## ZERO mana bar, ZERO active ability slots, ZERO ultimates.
##
## Layout:
## - Bottom-left:   HP bar (with translucent white/gold Rally reclaim preview),
##                  Stamina bar (flashes low), Valheim Stagger gauge (visible > 0),
##                  3 Food slots (icon color, remaining timer, flashing final 20%).
## - Top-left:      Biome badge (FOREST RUINS / SPORE JUNGLE / FROST PEAKS), Rested / Comfort
##                  badge with timer, Shelter / Lit Fire icons, status hints.
## - Bottom-center: 8-slot Hotbar (1-8 highlight, name, count, durability bar).
## - Bottom-right:  Contextual glider telemetry (speed km/h, altitude, state)
##                  and compact keybind hint strip.
## - Center:        Subtle bow reticle (shrinks on draw, golden glint on perfect),
##                  contextual interact prompt, centered callout banner, and
##                  pooled floating damage numbers.
##
## Fully headless-safe and strictly typed.

const ITEM_DB_PATH: String = "res://scripts/data/item_db.gd"
const RECIPE_DB_PATH: String = "res://scripts/data/recipe_db.gd"
const ITEM_ICONS_PATH: String = "res://scripts/ui/item_icons.gd"
const UI_TEX_DIR: String = "res://assets/textures/ui/"
const KEYBIND_HINT_TEXT: String = "WASD / LMB / F / RMB / Space / C / E / B / Tab / M / H"

const HOTBAR_COUNT: int = 8
const FOOD_SLOT_COUNT: int = 3
const MAX_FLOATING_NUMBERS: int = 24
const MAX_PICKUP_TOASTS: int = 6
const PICKUP_TOAST_LIFE_S: float = 3.2
const GHOST_HOLD_S: float = 0.30
const GHOST_DRAIN_SPEED: float = 0.55

# Palette: painted Abyss Venture dark-slate / brushed gold / cyan anime-survival UI
const COL_BG: Color = Color(0.047, 0.067, 0.102, 0.86)
const COL_BG_SOFT: Color = Color(0.047, 0.067, 0.102, 0.72)
const COL_BORDER: Color = Color(0.68, 0.56, 0.32, 0.78)
const COL_TRACK: Color = Color(0.07, 0.08, 0.12, 0.94)
const COL_AMBER: Color = Color(0.96, 0.76, 0.30, 1.0)
const COL_GOLD_BRIGHT: Color = Color(0.99, 0.86, 0.48, 1.0)
const COL_TEAL: Color = Color(0.28, 0.84, 0.80, 1.0)
const COL_CRIMSON: Color = Color(0.86, 0.22, 0.24, 1.0)
const COL_CRIMSON_LOW: Color = Color(0.98, 0.32, 0.26, 1.0)
const COL_HP_GHOST: Color = Color(0.98, 0.64, 0.28, 0.65)
const COL_RALLY: Color = Color(1.0, 0.95, 0.74, 0.74)
const COL_STAMINA: Color = Color(0.92, 0.74, 0.24, 1.0)
const COL_STAMINA_LOW: Color = Color(0.98, 0.38, 0.22, 1.0)
const COL_STAGGER: Color = Color(0.96, 0.62, 0.20, 1.0)
const COL_STAGGER_FULL: Color = Color(0.98, 0.28, 0.24, 1.0)
const COL_TOXIC: Color = Color(0.56, 0.92, 0.30, 1.0)
const COL_TEXT: Color = Color(0.96, 0.94, 0.89, 1.0)
const COL_MUTED: Color = Color(0.66, 0.72, 0.80, 0.92)
const COL_OUTLINE: Color = Color(0.02, 0.03, 0.05, 0.94)
const COL_INK_DARK: Color = Color(0.12, 0.08, 0.03, 1.0)


# ---------------------------------------------------------------------------
# Crisp Custom-Drawn Vector Icons (zero missing emoji glyphs on Linux/Windows)
# ---------------------------------------------------------------------------

class _ShelterIcon:
	extends Control

	var active: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(16.0, 16.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_active(flag: bool) -> void:
		if active != flag:
			active = flag
			queue_redraw()

	func _draw() -> void:
		var col: Color = Color(0.32, 0.86, 0.80, 1.0) if active else Color(0.42, 0.48, 0.56, 0.65)
		var w: float = size.x
		var h: float = size.y
		var roof: PackedVector2Array = PackedVector2Array([
			Vector2(w * 0.10, h * 0.52),
			Vector2(w * 0.50, h * 0.14),
			Vector2(w * 0.90, h * 0.52),
		])
		draw_polyline(roof, col, 2.2, true)
		var house := Rect2(w * 0.24, h * 0.50, w * 0.52, h * 0.38)
		draw_rect(house, Color(col.r, col.g, col.b, 0.28 if active else 0.10), true)
		draw_rect(house, col, false, 1.4)
		draw_rect(Rect2(w * 0.43, h * 0.64, w * 0.14, h * 0.24), col, true)


class _FireIcon:
	extends Control

	var active: bool = false
	var flicker: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(16.0, 16.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_state(flag: bool, f_val: float) -> void:
		active = flag
		flicker = f_val
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var outer: Color = Color(0.98, 0.58, 0.18, 1.0) if active else Color(0.42, 0.48, 0.56, 0.60)
		var inner: Color = Color(1.0, 0.90, 0.44, 0.98) if active else Color(0.32, 0.38, 0.46, 0.35)
		var sway: float = (sin(flicker * 11.0) * 0.04) if active else 0.0
		var flame := PackedVector2Array([
			Vector2(w * 0.50, h * 0.88),
			Vector2(w * 0.22, h * 0.68),
			Vector2(w * 0.26, h * 0.42),
			Vector2(w * (0.44 + sway), h * 0.12),
			Vector2(w * 0.62, h * 0.34),
			Vector2(w * 0.78, h * 0.56),
			Vector2(w * 0.72, h * 0.78),
		])
		draw_colored_polygon(flame, outer)
		var core := PackedVector2Array([
			Vector2(w * 0.50, h * 0.84),
			Vector2(w * 0.36, h * 0.68),
			Vector2(w * (0.50 - sway * 0.6), h * 0.40),
			Vector2(w * 0.64, h * 0.68),
		])
		draw_colored_polygon(core, inner)


class _BowReticle:
	extends Control

	var is_drawing: bool = false
	var draw_fraction: float = 0.0
	var is_perfect: bool = false
	var glint_timer: float = 0.0
	var hit_timer: float = 0.0
	var hit_weakpoint: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(96.0, 96.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		# Clean melee-only subtle center reticle dot with delicate dark shadow ring
		draw_circle(c, 3.2, Color(0.03, 0.04, 0.06, 0.42))
		draw_circle(c, 1.9, Color(0.98, 0.96, 0.90, 0.56))

		# De-emphasized bow draw cue (only visible when actively drawing a legacy bow)
		if is_drawing:
			var t: float = clampf(draw_fraction, 0.0, 1.0)
			var r: float = lerpf(20.0, 8.0, t)
			var col: Color = Color(1.0, 0.86, 0.40, 0.52) if is_perfect else Color(0.90, 0.94, 0.96, 0.36)
			draw_arc(c, r, -PI * 0.14, PI * 0.14, 8, col, 1.1, true)
			draw_arc(c, r, PI * 0.86, PI * 1.14, 8, col, 1.1, true)

		if glint_timer > 0.001:
			var g_u: float = clampf(glint_timer / 0.32, 0.0, 1.0)
			_draw_glint(c, lerpf(10.0, 22.0, 1.0 - g_u), Color(1.0, 0.88, 0.36, g_u * 0.80))

		if hit_timer > 0.001:
			var h_u: float = clampf(hit_timer / 0.20, 0.0, 1.0)
			var h_col: Color = Color(1.0, 0.84, 0.28, h_u) if hit_weakpoint else Color(0.98, 0.98, 0.98, h_u * 0.92)
			var d1: float = 5.0
			var d2: float = 12.0 if hit_weakpoint else 9.5
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					draw_line(c + Vector2(sx * d1, sy * d1), c + Vector2(sx * d2, sy * d2), h_col, 2.0 if hit_weakpoint else 1.5, true)

	func _draw_glint(center: Vector2, span: float, col: Color) -> void:
		draw_line(center + Vector2(-span, 0.0), center + Vector2(span, 0.0), col, 1.8, true)
		draw_line(center + Vector2(0.0, -span), center + Vector2(0.0, span), col, 1.8, true)
		var diag: float = span * 0.48
		draw_line(center + Vector2(-diag, -diag), center + Vector2(diag, diag), Color(col.r, col.g, col.b, col.a * 0.65), 1.3, true)
		draw_line(center + Vector2(-diag, diag), center + Vector2(diag, -diag), Color(col.r, col.g, col.b, col.a * 0.65), 1.3, true)


# ---------------------------------------------------------------------------
# Bound System References (defensive null-safe!)
# ---------------------------------------------------------------------------

var _player: Node = null
var _melee: Node = null
var _bow: Node = null
var _inv: Variant = null
var _foods: Variant = null
var _rested: Variant = null
var _build_sys: Variant = null
var _world_gen: Variant = null

var _item_db_cache: Variant = null
var _owns_item_db: bool = false
var _recipe_db_cache: Variant = null
var _owns_recipe_db: bool = false
var _item_icons_script: Variant = null
var _item_icons_checked: bool = false
var _ui_tex_cache: Dictionary = {}

# UI State
var _built: bool = false
var _pulse_phase: float = 0.0
var _hp_ghost_ratio: float = 1.0
var _hp_ghost_hold: float = 0.0
var _last_hp_ratio: float = 1.0
var _biome_override: int = -1
var _shelter_override: int = -1
var _fire_override: int = -1
var _alt_probe_timer: float = 0.0
var _cached_altitude_m: float = 0.0
var _custom_statuses: Dictionary = {} # key -> {label: String, color: Color}
var _callout_timer: float = 0.0
var _callout_duration: float = 2.0
var _unlock_banner_timer: float = 0.0
var _unlock_banner_duration: float = 3.6
var _interact_prompt_text: String = ""
var _interact_key_hint: String = "E"
var _floating_entries: Array[Dictionary] = []
var _pickup_entries: Array[Dictionary] = []
var _bow_last_perfect: bool = false

# Root & panels
var _root: Control = null
var _top_left_box: VBoxContainer = null
var _biome_accent_bar: ColorRect = null
var _biome_dot: ColorRect = null
var _biome_label: Label = null
var _rested_panel: PanelContainer = null
var _rested_accent_bar: ColorRect = null
var _rested_label: Label = null
var _shelter_icon: _ShelterIcon = null
var _shelter_label: Label = null
var _fire_icon: _FireIcon = null
var _fire_label: Label = null
var _status_row: HBoxContainer = null
var _status_pills: Dictionary = {} # key -> {panel, style, label}

var _food_slots: Array[Dictionary] = []
var _hp_ghost_rect: ColorRect = null
var _hp_fill_rect: ColorRect = null
var _hp_rally_rect: ColorRect = null
var _hp_label: Label = null
var _stamina_fill_rect: ColorRect = null
var _stamina_label: Label = null
var _stagger_row: Control = null
var _stagger_fill_rect: ColorRect = null
var _stagger_label: Label = null

var _archetype_panel: PanelContainer = null
var _archetype_label: Label = null
var _archetype_dot: ColorRect = null
var _hotbar_item_banner: Label = null
var _hotbar_slots: Array[Dictionary] = []

var _flight_panel: PanelContainer = null
var _flight_accent_bar: ColorRect = null
var _flight_state_label: Label = null
var _flight_speed_label: Label = null
var _flight_alt_label: Label = null
var _flight_extra_label: Label = null
var _keybind_label: Label = null

var _reticle: _BowReticle = null
var _interact_panel: PanelContainer = null
var _interact_key_label: Label = null
var _interact_text_label: Label = null
var _callout_panel: PanelContainer = null
var _callout_accent_bar: ColorRect = null
var _callout_title: Label = null
var _callout_sub: Label = null
var _unlock_banner_panel: PanelContainer = null
var _unlock_banner_label: Label = null
var _unlock_banner_icon: TextureRect = null
var _pickup_vbox: VBoxContainer = null
var _damage_layer: Control = null


func _ready() -> void:
	layer = 10
	_ensure_built()
	step_ui(0.0)


func _exit_tree() -> void:
	_disconnect_signals()
	_free_owned_dbs()


func _process(delta: float) -> void:
	step_ui(delta)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

func bind_systems(
	player: Node = null,
	melee: Node = null,
	bow: Node = null,
	inv: Variant = null,
	foods: Variant = null,
	rested: Variant = null,
	build_sys: Variant = null
) -> void:
	_ensure_built()
	_disconnect_signals()

	_player = player if (player != null and is_instance_valid(player)) else null
	_melee = melee if (melee != null and is_instance_valid(melee)) else null
	_bow = bow if (bow != null and is_instance_valid(bow)) else null
	_inv = inv
	_foods = foods
	_rested = rested
	_build_sys = build_sys

	_connect_signals()

	# Snap ghost HP immediately on bind so first frame is accurate
	var hp_pair: Vector2 = _read_hp_pair()
	var r: float = clampf(hp_pair.x / maxf(1.0, hp_pair.y), 0.0, 1.0)
	_hp_ghost_ratio = r
	_last_hp_ratio = r
	_hp_ghost_hold = 0.0

	_refresh_all(0.0)


func set_world_gen(world_gen: Variant) -> void:
	_world_gen = world_gen


func get_root_control() -> Control:
	_ensure_built()
	return _root


func set_environment_state(biome_id: int, sheltered: bool, near_fire: bool) -> void:
	_biome_override = biome_id
	_shelter_override = 1 if sheltered else 0
	_fire_override = 1 if near_fire else 0
	_ensure_built()
	_refresh_top_left()


func set_biome(biome_id: int) -> void:
	_biome_override = biome_id
	_ensure_built()
	_refresh_top_left()


func set_status_active(key: String, label_text: String, color: Color, active: bool) -> void:
	var k: String = key.strip_edges().to_lower()
	if k.is_empty():
		return
	if active:
		_custom_statuses[k] = {"label": label_text, "color": color}
	else:
		_custom_statuses.erase(k)
	_ensure_built()
	_refresh_status_hints()


func set_interact_prompt(text: String, key_hint: String = "E") -> void:
	_ensure_built()
	var clean_key: String = key_hint.strip_edges()
	if clean_key.is_empty():
		clean_key = "E"
	var clean_txt: String = text.strip_edges()
	var prefix_bracket: String = "[%s]" % clean_key
	if clean_txt.begins_with(prefix_bracket):
		clean_txt = clean_txt.substr(prefix_bracket.length()).strip_edges()
	_interact_key_hint = clean_key
	_interact_prompt_text = clean_txt
	_refresh_interact_prompt()


func clear_interact_prompt() -> void:
	_interact_prompt_text = ""
	if _built:
		_refresh_interact_prompt()


func show_callout(title: String, subtitle: String = "", color: Color = COL_AMBER, duration_s: float = 2.1) -> void:
	_ensure_built()
	_callout_title.text = title
	_callout_title.add_theme_color_override("font_color", color)
	_callout_sub.text = subtitle
	_callout_sub.visible = not subtitle.strip_edges().is_empty()
	if _callout_accent_bar != null:
		_callout_accent_bar.color = color
	_callout_duration = maxf(0.35, duration_s)
	_callout_timer = _callout_duration
	_callout_panel.visible = true
	_callout_panel.modulate.a = 1.0


## Valheim-style stacked pickup feed pill (e.g. "+3 Copper Ore" with icon).
func show_item_pickup(item_id: String, count: int) -> void:
	_ensure_built()
	var clean_id: String = item_id.strip_edges()
	if clean_id.is_empty() or count <= 0:
		return
	var def: Dictionary = _lookup_item_def(clean_id)
	var dname: String = _resolve_item_display_name(clean_id, def)
	var icon_col: Color = Color.from_string(str(def.get("icon_color", "#E6C15A")), COL_AMBER)

	# Stack onto an existing live pill for the same item_id
	for entry: Dictionary in _pickup_entries:
		if str(entry.get("item_id", "")) == clean_id:
			var new_cnt: int = int(entry.get("count", 0)) + count
			entry["count"] = new_cnt
			entry["elapsed"] = 0.0
			entry["life"] = PICKUP_TOAST_LIFE_S
			var lbl_s: Label = entry["label"]
			if is_instance_valid(lbl_s):
				lbl_s.text = "+%d %s" % [new_cnt, dname]
			var pnl_s: PanelContainer = entry["panel"]
			if is_instance_valid(pnl_s):
				pnl_s.modulate.a = 1.0
				pnl_s.scale = Vector2(1.06, 1.06)
			return

	# Evict oldest if feed is full
	while _pickup_entries.size() >= MAX_PICKUP_TOASTS:
		var oldest: Dictionary = _pickup_entries.pop_front()
		var old_pnl: PanelContainer = oldest["panel"]
		if is_instance_valid(old_pnl):
			old_pnl.queue_free()

	var pill := PanelContainer.new()
	pill.name = "Pickup_%s" % clean_id
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 10.0, 0.0, 10.0, 5.0, Color(0.95, 0.96, 1.0, 0.92), COL_BG, COL_BORDER))
	pill.pivot_offset = Vector2(0.0, 16.0)
	pill.scale = Vector2(1.05, 1.05)

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 7)
	pill.add_child(hb)

	var icon_box := Control.new()
	icon_box.custom_minimum_size = Vector2(22.0, 22.0)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(icon_box)

	var fb := ColorRect.new()
	fb.set_anchors_preset(Control.PRESET_FULL_RECT)
	fb.color = icon_col
	fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(fb)

	var tex_rect := _make_icon_rect(22.0)
	tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_box.add_child(tex_rect)
	_apply_item_icon(tex_rect, fb, clean_id)

	var lbl := _make_label("+%d %s" % [count, dname], 12, COL_TEXT)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(lbl)

	if _pickup_vbox != null:
		_pickup_vbox.add_child(pill)

	_pickup_entries.append({
		"item_id": clean_id,
		"count": count,
		"elapsed": 0.0,
		"life": PICKUP_TOAST_LIFE_S,
		"panel": pill,
		"label": lbl,
		"icon": tex_rect,
		"fallback": fb,
	})


## Golden Valheim-style banner announcing a newly unlocked recipe.
func show_recipe_unlocked(recipe_name: String) -> void:
	_ensure_built()
	var clean_name: String = recipe_name.strip_edges()
	if clean_name.is_empty():
		return
	if _unlock_banner_label != null:
		_unlock_banner_label.text = "NEW RECIPE UNLOCKED: %s" % clean_name.to_upper()
	if _unlock_banner_icon != null:
		var star_tex: Texture2D = _get_ui_texture("star")
		_unlock_banner_icon.texture = star_tex
		_unlock_banner_icon.visible = (star_tex != null)
	_unlock_banner_duration = 3.6
	_unlock_banner_timer = _unlock_banner_duration
	if _unlock_banner_panel != null:
		_unlock_banner_panel.visible = true
		_unlock_banner_panel.modulate.a = 1.0


func spawn_damage_number(
	world_pos: Vector3,
	amount: float,
	is_weakpoint: bool = false,
	is_parry_counter: bool = false,
	is_heal: bool = false,
	label_override: String = ""
) -> void:
	_ensure_built()
	var screen_pos: Vector2 = Vector2(800.0, 420.0)
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null and is_instance_valid(cam):
			if cam.is_position_behind(world_pos):
				return
			screen_pos = cam.unproject_position(world_pos)
		else:
			screen_pos = vp.get_visible_rect().size * 0.5
	spawn_screen_damage_number(screen_pos, amount, is_weakpoint, is_parry_counter, is_heal, label_override)


func spawn_screen_damage_number(
	screen_pos: Vector2,
	amount: float,
	is_weakpoint: bool = false,
	is_parry_counter: bool = false,
	is_heal: bool = false,
	label_override: String = ""
) -> void:
	_ensure_built()
	if _floating_entries.size() >= MAX_FLOATING_NUMBERS:
		var oldest: Dictionary = _floating_entries.pop_front()
		var old_lbl: Label = oldest["label"]
		if is_instance_valid(old_lbl):
			old_lbl.queue_free()

	var text_str: String = label_override
	if text_str.is_empty():
		var val: int = roundi(absf(amount))
		if is_heal:
			text_str = "+%d" % val
		elif is_weakpoint or is_parry_counter:
			text_str = "%d!" % val
		else:
			text_str = "%d" % val

	var fsize: int = 16
	var col: Color = COL_TEXT
	if is_heal:
		fsize = 16
		col = Color(0.42, 0.94, 0.58, 1.0)
	elif is_parry_counter:
		fsize = 22
		col = COL_TEAL
	elif is_weakpoint:
		fsize = 21
		col = COL_AMBER

	var jitter_x: float = float((_floating_entries.size() % 5) - 2) * 9.0
	var lbl := _make_label(text_str, fsize, col)
	lbl.position = screen_pos + Vector2(jitter_x - 24.0, -18.0)
	lbl.pivot_offset = Vector2(24.0, 12.0)
	lbl.custom_minimum_size = Vector2(48.0, 24.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.scale = Vector2(1.25, 1.25) if (is_weakpoint or is_parry_counter) else Vector2(1.05, 1.05)
	_damage_layer.add_child(lbl)

	_floating_entries.append({
		"label": lbl,
		"elapsed": 0.0,
		"life": 0.95 if (is_weakpoint or is_parry_counter) else 0.78,
		"start_pos": lbl.position,
		"drift_x": jitter_x * 1.4,
		"rise_y": 64.0 if (is_weakpoint or is_parry_counter) else 48.0,
	})


func get_active_damage_number_count() -> int:
	return _floating_entries.size()


## Deterministic per-frame UI step (safe to invoke directly in headless tests).
func step_ui(delta: float) -> void:
	_ensure_built()
	var dt: float = maxf(0.0, delta) if is_finite(delta) else 0.0
	_pulse_phase += dt

	if _callout_timer > 0.0:
		_callout_timer = maxf(0.0, _callout_timer - dt)
		var norm: float = _callout_timer / maxf(0.01, _callout_duration)
		_callout_panel.modulate.a = (norm / 0.25) if norm < 0.25 else 1.0
		if _callout_timer <= 0.0:
			_callout_panel.visible = false

	if _unlock_banner_timer > 0.0:
		_unlock_banner_timer = maxf(0.0, _unlock_banner_timer - dt)
		var unorm: float = _unlock_banner_timer / maxf(0.01, _unlock_banner_duration)
		if _unlock_banner_panel != null:
			_unlock_banner_panel.modulate.a = (unorm / 0.22) if unorm < 0.22 else 1.0
			if _unlock_banner_timer <= 0.0:
				_unlock_banner_panel.visible = false

	_step_pickup_toasts(dt)

	if _reticle.glint_timer > 0.0:
		_reticle.glint_timer = maxf(0.0, _reticle.glint_timer - dt)
		_reticle.queue_redraw()
	if _reticle.hit_timer > 0.0:
		_reticle.hit_timer = maxf(0.0, _reticle.hit_timer - dt)
		_reticle.queue_redraw()

	_step_floating_numbers(dt)
	_refresh_all(dt)


# ---------------------------------------------------------------------------
# Internal Refresh Pass
# ---------------------------------------------------------------------------

func _refresh_all(dt: float) -> void:
	_refresh_vitals(dt)
	_refresh_foods()
	_refresh_top_left()
	_refresh_status_hints()
	_refresh_hotbar()
	_refresh_flight_telemetry(dt)
	_refresh_reticle()
	_refresh_interact_prompt()


func _refresh_vitals(dt: float) -> void:
	var hp_pair: Vector2 = _read_hp_pair()
	var cur_hp: float = clampf(hp_pair.x, 0.0, maxf(1.0, hp_pair.y))
	var max_hp_v: float = maxf(1.0, hp_pair.y)
	var hp_ratio: float = clampf(cur_hp / max_hp_v, 0.0, 1.0)

	if hp_ratio < _last_hp_ratio - 0.001:
		_hp_ghost_hold = GHOST_HOLD_S
	elif hp_ratio > _hp_ghost_ratio:
		_hp_ghost_ratio = hp_ratio
	_last_hp_ratio = hp_ratio

	if _hp_ghost_ratio > hp_ratio:
		var drain_dt: float = dt
		if _hp_ghost_hold > 0.0:
			var used: float = minf(_hp_ghost_hold, drain_dt)
			_hp_ghost_hold -= used
			drain_dt -= used
		if drain_dt > 0.0:
			_hp_ghost_ratio = maxf(hp_ratio, _hp_ghost_ratio - GHOST_DRAIN_SPEED * drain_dt)

	# Rally reclaim preview directly right of current HP
	var rally_ratio: float = _read_rally_ratio(cur_hp, max_hp_v)
	var pulse: float = 0.5 + 0.5 * sin(_pulse_phase * 7.5)

	_hp_fill_rect.anchor_right = hp_ratio
	_hp_fill_rect.color = COL_CRIMSON.lerp(COL_CRIMSON_LOW, pulse * 0.65) if hp_ratio < 0.25 else COL_CRIMSON
	_hp_ghost_rect.anchor_right = clampf(maxf(_hp_ghost_ratio, hp_ratio), 0.0, 1.0)

	if rally_ratio > 0.002:
		_hp_rally_rect.visible = true
		_hp_rally_rect.anchor_left = hp_ratio
		_hp_rally_rect.anchor_right = clampf(hp_ratio + rally_ratio, hp_ratio, 1.0)
		_hp_rally_rect.color = Color(COL_RALLY.r, COL_RALLY.g, COL_RALLY.b, 0.52 + 0.30 * pulse)
	else:
		_hp_rally_rect.visible = false

	_hp_label.text = "%d / %d" % [ceili(cur_hp), roundi(max_hp_v)]

	# Stamina bar (flashes when low)
	var sta_pair: Vector2 = _read_stamina_pair()
	var cur_sta: float = clampf(sta_pair.x, 0.0, maxf(1.0, sta_pair.y))
	var max_sta_v: float = maxf(1.0, sta_pair.y)
	var sta_ratio: float = clampf(cur_sta / max_sta_v, 0.0, 1.0)
	_stamina_fill_rect.anchor_right = sta_ratio
	if sta_ratio < 0.22:
		var flash: float = 0.5 + 0.5 * sin(_pulse_phase * 14.0)
		_stamina_fill_rect.color = COL_STAMINA.lerp(COL_STAMINA_LOW, flash)
	else:
		_stamina_fill_rect.color = COL_STAMINA
	_stamina_label.text = "%d / %d" % [roundi(cur_sta), roundi(max_sta_v)]

	# Valheim Stagger gauge (shown only when > 0 or staggered!)
	var poise_pair: Vector2 = _read_poise_pair()
	var is_stag: bool = _read_is_staggered()
	var poise_ratio: float = clampf(poise_pair.x / maxf(1.0, poise_pair.y), 0.0, 1.0)
	var show_stagger: bool = poise_pair.x > 0.01 or is_stag
	_stagger_row.visible = show_stagger
	if show_stagger:
		_stagger_fill_rect.anchor_right = 1.0 if is_stag else poise_ratio
		if is_stag:
			var sf: float = 0.5 + 0.5 * sin(_pulse_phase * 16.0)
			_stagger_fill_rect.color = COL_STAGGER_FULL.lerp(Color(1.0, 0.85, 0.45, 1.0), sf * 0.45)
			_stagger_label.text = "STAGGERED!"
		else:
			_stagger_fill_rect.color = COL_STAGGER.lerp(COL_STAGGER_FULL, clampf(poise_ratio - 0.35, 0.0, 1.0))
			_stagger_label.text = "STAGGER %d%%" % roundi(poise_ratio * 100.0)


func _refresh_foods() -> void:
	var active: Array = []
	if _foods != null and is_instance_valid(_foods) and _foods.has_method("get_active_foods"):
		var raw: Variant = _foods.call("get_active_foods")
		if raw is Array:
			active = raw as Array

	for i: int in range(FOOD_SLOT_COUNT):
		var ui: Dictionary = _food_slots[i]
		var fallback: ColorRect = ui["fallback"]
		var icon_rect: TextureRect = ui["icon"]
		var rim_panel: Panel = ui["rim"]
		var timer_lbl: Label = ui["timer"]
		var bar_fill: ColorRect = ui["bar_fill"]
		var badge: Label = ui["badge"]
		var badge_bg: ColorRect = ui["badge_bg"]
		var panel: PanelContainer = ui["panel"]

		if i >= active.size() or not (active[i] is Dictionary):
			icon_rect.texture = null
			icon_rect.visible = false
			fallback.visible = false
			timer_lbl.text = "--"
			timer_lbl.add_theme_color_override("font_color", COL_MUTED)
			bar_fill.anchor_right = 0.0
			badge.text = ""
			badge_bg.visible = false
			rim_panel.modulate = Color(0.55, 0.58, 0.65, 0.35)
			panel.modulate.a = 0.72
			continue

		var entry: Dictionary = active[i] as Dictionary
		var item_id: String = str(entry.get("item_id", "")).strip_edges()
		var rem_s: float = maxf(0.0, float(entry.get("remaining_s", 0.0)))
		var dur_s: float = maxf(1.0, float(entry.get("duration_s", 1.0)))
		var ratio: float = clampf(float(entry.get("ratio", rem_s / dur_s)), 0.0, 1.0)
		var flashing: bool = bool(entry.get("flashing", ratio < 0.20))
		var icon_col: Color = Color.from_string(str(entry.get("icon_color", "#D4882A")), COL_AMBER)
		var fkind: String = str(entry.get("food_kind", "balanced")).to_lower()

		fallback.color = icon_col
		_apply_item_icon(icon_rect, fallback, item_id)
		timer_lbl.text = _format_duration(rem_s)
		bar_fill.anchor_right = ratio
		bar_fill.color = icon_col.lightened(0.20)
		badge.text = "HP" if fkind == "hp" else ("ST" if fkind == "stamina" else "BL")
		badge_bg.visible = true
		badge_bg.color = Color(0.82, 0.26, 0.26, 0.90) if fkind == "hp" else (Color(0.82, 0.62, 0.16, 0.90) if fkind == "stamina" else Color(0.20, 0.68, 0.66, 0.90))
		badge.add_theme_color_override("font_color", COL_TEXT)

		if flashing:
			var blink: float = 0.5 + 0.5 * sin(_pulse_phase * 10.5)
			panel.modulate.a = lerpf(0.45, 1.0, blink)
			rim_panel.modulate = COL_AMBER.lerp(COL_CRIMSON_LOW, blink * 0.8)
			timer_lbl.add_theme_color_override("font_color", COL_AMBER.lerp(COL_CRIMSON_LOW, blink * 0.7))
		else:
			panel.modulate.a = 1.0
			rim_panel.modulate = Color(icon_col.r, icon_col.g, icon_col.b, 0.82)
			timer_lbl.add_theme_color_override("font_color", COL_TEXT)


func _refresh_top_left() -> void:
	# Biome badge
	var bid: int = _detect_biome_id()
	var btag: String = "FOREST RUINS"
	var bcol: Color = Color(0.28, 0.68, 0.42, 1.0)
	match bid:
		Contracts.BiomeId.MYCELIAL:
			btag = "SPORE JUNGLE"
			bcol = Color(0.20, 0.80, 0.72, 1.0)
		Contracts.BiomeId.GILDED:
			btag = "FROST PEAKS"
			bcol = Color(0.76, 0.88, 0.98, 1.0)
		_:
			btag = "FOREST RUINS"
			bcol = Color(0.28, 0.68, 0.42, 1.0)
	_biome_label.text = btag
	_biome_dot.color = bcol.lightened(0.22)
	if _biome_accent_bar != null:
		_biome_accent_bar.color = Color(bcol.r, bcol.g, bcol.b, 0.95)

	# Rested / Comfort badge
	var is_rested: bool = false
	var is_resting: bool = false
	var rest_rem: float = 0.0
	var rest_prog: float = 0.0
	var comfort: int = 0
	if _rested != null and is_instance_valid(_rested):
		if _rested.has_method("is_rested"):
			is_rested = bool(_rested.call("is_rested"))
		if _rested.has_method("is_resting"):
			is_resting = bool(_rested.call("is_resting"))
		if _rested.has_method("get_rested_remaining_s"):
			rest_rem = maxf(0.0, float(_rested.call("get_rested_remaining_s")))
		if _rested.has_method("get_resting_progress"):
			rest_prog = clampf(float(_rested.call("get_resting_progress")), 0.0, 1.0)
		if is_rested and _rested.has_method("get_rested_comfort"):
			comfort = int(_rested.call("get_rested_comfort"))
		elif _rested.has_method("get_comfort"):
			comfort = int(_rested.call("get_comfort"))
	elif _player != null and bool(_player.get("is_rested")):
		is_rested = true

	if is_rested:
		_rested_panel.visible = true
		if _rested_accent_bar != null:
			_rested_accent_bar.color = COL_AMBER
		var rem_str: String = "  %s" % _format_duration(rest_rem) if rest_rem > 0.0 else ""
		var com_str: String = "  C%d" % comfort if comfort > 0 else ""
		_rested_label.text = "RESTED%s%s" % [com_str, rem_str]
		_rested_label.add_theme_color_override("font_color", COL_AMBER)
	elif is_resting:
		_rested_panel.visible = true
		if _rested_accent_bar != null:
			_rested_accent_bar.color = COL_TEAL
		_rested_label.text = "RESTING %d%%  C%d" % [roundi(rest_prog * 100.0), comfort]
		_rested_label.add_theme_color_override("font_color", COL_TEAL)
	elif comfort > 0:
		_rested_panel.visible = true
		if _rested_accent_bar != null:
			_rested_accent_bar.color = COL_BORDER
		_rested_label.text = "COMFORT %d" % comfort
		_rested_label.add_theme_color_override("font_color", COL_MUTED)
	else:
		_rested_panel.visible = false

	# Shelter & Lit Fire icons
	var sheltered: bool = _detect_sheltered()
	var near_fire: bool = _detect_near_fire()
	_shelter_icon.set_active(sheltered)
	_shelter_label.add_theme_color_override("font_color", COL_TEAL if sheltered else Color(0.46, 0.52, 0.60, 0.65))
	_fire_icon.set_state(near_fire, _pulse_phase)
	_fire_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30, 1.0) if near_fire else Color(0.46, 0.52, 0.60, 0.65))


func _refresh_status_hints() -> void:
	var active_map: Dictionary = {}

	# Encumbrance check
	var enc_ratio: float = 0.0
	if _player != null:
		var er_v: Variant = _player.get("encumbrance_ratio")
		if er_v is float or er_v is int:
			enc_ratio = float(er_v)
	if enc_ratio <= 1.0 and _inv != null and is_instance_valid(_inv) and _inv.has_method("is_encumbered"):
		if bool(_inv.call("is_encumbered")):
			enc_ratio = 1.05
	if enc_ratio > 1.0:
		active_map["encumbered"] = {"label": "ENCUMBERED", "color": Color(0.98, 0.52, 0.24, 1.0)}

	# Toxic status check from player if present
	if _player != null:
		var tox_b: Variant = _player.get("is_toxic")
		var tox_t: Variant = _player.get("toxic_timer")
		if (tox_b is bool and bool(tox_b)) or ((tox_t is float or tox_t is int) and float(tox_t) > 0.0):
			active_map["toxic"] = {"label": "TOXIC", "color": COL_TOXIC}

	# Staggered / Counter cues
	if _read_is_staggered():
		active_map["staggered"] = {"label": "STAGGERED", "color": COL_CRIMSON_LOW}
	if _melee != null and is_instance_valid(_melee):
		if _melee.has_method("has_counter_window") and bool(_melee.call("has_counter_window")):
			active_map["counter"] = {"label": "PARRY COUNTER 2×", "color": COL_AMBER}
		elif bool(_melee.get("dodge_counter_ready")):
			active_map["dodge_counter"] = {"label": "DASH CLEAVE READY", "color": COL_TEAL}

	# Custom external statuses (e.g. TOXIC pushed by hazard zones)
	for key: Variant in _custom_statuses.keys():
		active_map[str(key)] = _custom_statuses[key]

	# Hide unused status pills
	for existing_k: Variant in _status_pills.keys():
		var k_str: String = str(existing_k)
		if not active_map.has(k_str):
			var rec: Dictionary = _status_pills[k_str]
			(rec["panel"] as PanelContainer).visible = false

	# Update or create visible pills
	for key: Variant in active_map.keys():
		var k_str: String = str(key)
		var entry: Dictionary = active_map[k_str] as Dictionary
		var col: Color = entry["color"] as Color
		var txt: String = str(entry["label"])
		if not _status_pills.has(k_str):
			var p := PanelContainer.new()
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ps := StyleBoxFlat.new()
			ps.bg_color = Color(col.r * 0.22, col.g * 0.22, col.b * 0.22, 0.88)
			ps.border_color = col
			ps.set_border_width_all(1)
			ps.set_corner_radius_all(4)
			ps.content_margin_left = 7.0
			ps.content_margin_right = 7.0
			ps.content_margin_top = 2.0
			ps.content_margin_bottom = 2.0
			p.add_theme_stylebox_override("panel", ps)
			var l := _make_label(txt, 10, col)
			p.add_child(l)
			_status_row.add_child(p)
			_status_pills[k_str] = {"panel": p, "style": ps, "label": l}
		else:
			var rec2: Dictionary = _status_pills[k_str]
			(rec2["panel"] as PanelContainer).visible = true
			var ps2: StyleBoxFlat = rec2["style"]
			ps2.bg_color = Color(col.r * 0.22, col.g * 0.22, col.b * 0.22, 0.88)
			ps2.border_color = col
			var l2: Label = rec2["label"]
			l2.text = txt
			l2.add_theme_color_override("font_color", col)


func _refresh_hotbar() -> void:
	var active_idx: int = 0
	if _inv != null and is_instance_valid(_inv):
		var a_v: Variant = _inv.get("active_hotbar_idx")
		if a_v is int:
			active_idx = clampi(int(a_v), 0, HOTBAR_COUNT - 1)

	var active_item_title: String = ""
	var active_item_id: String = ""
	var active_def: Dictionary = {}

	for i: int in range(HOTBAR_COUNT):
		var ui: Dictionary = _hotbar_slots[i]
		var sel_ring: Panel = ui["sel_ring"]
		var rim_ring: Panel = ui["rim_ring"]
		var fallback: ColorRect = ui["fallback"]
		var icon_rect: TextureRect = ui["icon"]
		var name_lbl: Label = ui["name"]
		var count_lbl: Label = ui["count"]
		var dur_bg: ColorRect = ui["dur_bg"]
		var dur_fill: ColorRect = ui["dur_fill"]
		var key_lbl: Label = ui["key"]

		var is_sel: bool = i == active_idx
		sel_ring.visible = is_sel
		rim_ring.visible = not is_sel
		key_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT if is_sel else COL_MUTED)

		var slot: Dictionary = {}
		if _inv != null and is_instance_valid(_inv) and _inv.has_method("get_hotbar_slot"):
			var raw: Variant = _inv.call("get_hotbar_slot", i)
			if raw is Dictionary:
				slot = raw as Dictionary

		var item_id: String = str(slot.get("item_id", "")).strip_edges()
		var count: int = int(slot.get("count", 0))
		if item_id.is_empty() or count <= 0:
			fallback.visible = false
			icon_rect.texture = null
			icon_rect.visible = false
			name_lbl.text = ""
			count_lbl.text = ""
			dur_bg.visible = false
			dur_fill.visible = false
			continue

		var def: Dictionary = _lookup_item_def(item_id)
		var display_name: String = _resolve_item_display_name(item_id, def)
		if is_sel:
			active_item_id = item_id
			active_def = def
			var q: int = int(slot.get("quality", 1))
			active_item_title = display_name if q <= 1 else "%s  ★%d" % [display_name, q]

		var icon_col: Color = Color.from_string(str(def.get("icon_color", "#9BA7B8")), Color(0.60, 0.65, 0.72, 1.0))
		fallback.color = icon_col
		_apply_item_icon(icon_rect, fallback, item_id)

		var short_name: String = _shorten_slot_name(display_name)
		name_lbl.text = short_name
		name_lbl.add_theme_font_size_override("font_size", 8 if short_name.length() >= 8 else 9)
		count_lbl.text = str(count) if count > 1 else ""

		var is_eq: bool = bool(def.get("equippable", false))
		var max_dur: float = 100.0
		if _inv != null and is_instance_valid(_inv) and _inv.has_method("get_item_max_durability"):
			max_dur = maxf(1.0, float(_inv.call("get_item_max_durability", item_id, int(slot.get("quality", 1)))))
		var cur_dur: float = clampf(float(slot.get("durability", max_dur)), 0.0, max_dur)
		var dur_ratio: float = cur_dur / max_dur
		var show_dur: bool = is_eq or cur_dur < max_dur - 0.1
		dur_bg.visible = show_dur
		dur_fill.visible = show_dur
		if show_dur:
			dur_fill.anchor_right = dur_ratio
			if dur_ratio <= 0.25:
				dur_fill.color = COL_CRIMSON_LOW
			elif dur_ratio <= 0.55:
				dur_fill.color = COL_AMBER
			else:
				dur_fill.color = Color(0.32, 0.86, 0.60, 1.0)

	_hotbar_item_banner.text = active_item_title
	_hotbar_item_banner.visible = not active_item_title.is_empty()

	# Melee weapon archetype indicator (falls back to equipped weapon slot if active hotbar isn't a weapon/tool)
	var arch_def: Dictionary = active_def
	var arch_id: String = active_item_id
	if not _is_melee_or_tool_def(arch_def) and _inv != null and is_instance_valid(_inv) and _inv.has_method("get_equipped"):
		var eq_raw: Variant = _inv.call("get_equipped", "weapon")
		if eq_raw is Dictionary:
			var eq_id: String = str((eq_raw as Dictionary).get("item_id", "")).strip_edges()
			if not eq_id.is_empty():
				arch_id = eq_id
				arch_def = _lookup_item_def(eq_id)

	var arch_info: Dictionary = _resolve_weapon_archetype(arch_id, arch_def)
	if _archetype_label != null and _archetype_panel != null:
		var arch_col: Color = arch_info["color"] as Color
		_archetype_label.text = str(arch_info["label"])
		_archetype_label.add_theme_color_override("font_color", arch_col)
		if _archetype_dot != null:
			_archetype_dot.color = arch_col
		_archetype_panel.visible = true


func _refresh_flight_telemetry(dt: float) -> void:
	var state_tag: String = "ON FOOT"
	var state_col: Color = COL_MUTED
	var speed_kmh: float = 0.0
	var updraft: float = 0.0
	var is_gliding: bool = false
	var g_tier: int = 1

	if _player != null:
		var spd_v: Variant = _player.get("speed_kmh")
		if spd_v is float or spd_v is int:
			speed_kmh = maxf(0.0, float(spd_v))
		var upd_v: Variant = _player.get("current_updraft_lift")
		if upd_v is float or upd_v is int:
			updraft = float(upd_v)
		var gt_v: Variant = _player.get("glider_tier")
		if gt_v is int:
			g_tier = clampi(int(gt_v), 1, 3)

		var fs: String = str(_player.get("flight_state")).to_lower()
		var blocking: bool = bool(_player.get("is_blocking"))
		var sliding: bool = bool(_player.get("is_sliding"))
		var g_obj: Variant = _player.get("glider")
		var diving: bool = false
		if g_obj != null:
			is_gliding = bool(g_obj.get("is_gliding"))
			diving = bool(g_obj.get("is_diving"))
			if updraft <= 0.01:
				updraft = _safe_float(g_obj.get("current_updraft_lift"), 0.0)

		if is_gliding or fs == "gliding" or fs == "glide" or fs == "diving" or fs == "dive":
			is_gliding = true
			if updraft > 0.2:
				state_tag = "UPDRAFT"
				state_col = COL_TEAL
			elif diving or fs == "diving" or fs == "dive":
				state_tag = "DIVING"
				state_col = COL_AMBER
			else:
				state_tag = "GLIDING"
				state_col = COL_TEAL
		elif sliding or fs == "sliding" or fs == "slide":
			state_tag = "SLIDING"
			state_col = COL_AMBER
		elif blocking or fs == "blocking" or fs == "block":
			state_tag = "BLOCKING"
			state_col = Color(0.68, 0.80, 0.96, 1.0)
		else:
			state_tag = "ON FOOT"
			state_col = COL_MUTED

		_alt_probe_timer -= dt
		if _alt_probe_timer <= 0.0:
			_alt_probe_timer = 0.08
			if _player.is_inside_tree() and _player.has_method("get_height_above_ground"):
				_cached_altitude_m = maxf(0.0, float(_player.call("get_height_above_ground")))
			else:
				var ppos: Variant = _player.get("position")
				_cached_altitude_m = maxf(0.0, (ppos as Vector3).y) if ppos is Vector3 else 0.0

	_flight_state_label.text = state_tag
	_flight_state_label.add_theme_color_override("font_color", state_col)
	_flight_speed_label.text = "%d km/h" % roundi(speed_kmh)
	_flight_alt_label.text = "ALT %d m" % roundi(_cached_altitude_m)

	if is_gliding and updraft > 0.2:
		_flight_extra_label.text = "T%d  ↑ +%.1f m/s" % [g_tier, updraft]
		_flight_extra_label.add_theme_color_override("font_color", COL_TEAL)
		_flight_extra_label.visible = true
	elif is_gliding:
		_flight_extra_label.text = "GLIDER T%d" % g_tier
		_flight_extra_label.add_theme_color_override("font_color", COL_MUTED)
		_flight_extra_label.visible = true
	else:
		_flight_extra_label.visible = false

	if _flight_accent_bar != null:
		_flight_accent_bar.color = state_col if state_tag != "ON FOOT" else COL_BORDER
	_flight_panel.modulate.a = 1.0 if state_tag != "ON FOOT" else 0.84


func _refresh_reticle() -> void:
	var drawing: bool = false
	var frac: float = 0.0
	var perfect: bool = false
	if _bow != null and is_instance_valid(_bow):
		drawing = bool(_bow.get("is_drawing"))
		if drawing:
			if _bow.has_method("get_draw_fraction"):
				frac = clampf(float(_bow.call("get_draw_fraction")), 0.0, 1.0)
			if _bow.has_method("is_perfect_window"):
				perfect = bool(_bow.call("is_perfect_window"))
	var changed: bool = (
		_reticle.is_drawing != drawing
		or absf(_reticle.draw_fraction - frac) > 0.005
		or _reticle.is_perfect != perfect
	)
	_reticle.is_drawing = drawing
	_reticle.draw_fraction = frac
	_reticle.is_perfect = perfect
	_bow_last_perfect = perfect
	if changed:
		_reticle.queue_redraw()


func _refresh_interact_prompt() -> void:
	var has_txt: bool = not _interact_prompt_text.is_empty()
	_interact_panel.visible = has_txt
	if has_txt:
		_interact_key_label.text = _interact_key_hint
		_interact_text_label.text = _interact_prompt_text


func _step_floating_numbers(dt: float) -> void:
	if _floating_entries.is_empty():
		return
	var keep: Array[Dictionary] = []
	for item: Dictionary in _floating_entries:
		var lbl: Label = item["label"]
		if not is_instance_valid(lbl):
			continue
		var elapsed: float = float(item["elapsed"]) + dt
		var life: float = maxf(0.1, float(item["life"]))
		if elapsed >= life:
			lbl.queue_free()
			continue
		item["elapsed"] = elapsed
		var u: float = clampf(elapsed / life, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - u, 2.2)
		var start_p: Vector2 = item["start_pos"] as Vector2
		lbl.position = start_p + Vector2(float(item["drift_x"]) * u, -float(item["rise_y"]) * ease_out)
		lbl.scale = lbl.scale.lerp(Vector2.ONE, clampf(dt * 14.0, 0.0, 1.0))
		lbl.modulate.a = 1.0 if u < 0.55 else clampf(1.0 - (u - 0.55) / 0.45, 0.0, 1.0)
		keep.append(item)
	_floating_entries = keep


func _step_pickup_toasts(dt: float) -> void:
	if _pickup_entries.is_empty():
		return
	var keep: Array[Dictionary] = []
	for entry: Dictionary in _pickup_entries:
		var pnl: PanelContainer = entry["panel"]
		if not is_instance_valid(pnl):
			continue
		var elapsed: float = float(entry["elapsed"]) + dt
		var life: float = maxf(0.2, float(entry["life"]))
		if elapsed >= life:
			pnl.queue_free()
			continue
		entry["elapsed"] = elapsed
		var u: float = clampf(elapsed / life, 0.0, 1.0)
		pnl.scale = pnl.scale.lerp(Vector2.ONE, clampf(dt * 14.0, 0.0, 1.0))
		pnl.modulate.a = 1.0 if u < 0.72 else clampf(1.0 - (u - 0.72) / 0.28, 0.0, 1.0)
		keep.append(entry)
	_pickup_entries = keep


# ---------------------------------------------------------------------------
# Signal Wiring & Event Handlers
# ---------------------------------------------------------------------------

func _connect_signals() -> void:
	if _melee != null and is_instance_valid(_melee):
		_try_connect(_melee, "parry_landed", "_on_parry_landed")
		_try_connect(_melee, "guard_crushed", "_on_guard_crushed")
		_try_connect(_melee, "perfect_dodge", "_on_perfect_dodge")
		_try_connect(_melee, "hit_landed", "_on_melee_hit_landed")

	if _bow != null and is_instance_valid(_bow):
		_try_connect(_bow, "bow_shot_fired", "_on_bow_shot_fired")
		_try_connect(_bow, "arrow_hit", "_on_arrow_hit")

	if _rested != null and is_instance_valid(_rested):
		_try_connect(_rested, "rested_gained", "_on_rested_gained")

	if _inv != null and is_instance_valid(_inv):
		_try_connect(_inv, "recipe_unlocked", "_on_recipe_unlocked")


func _disconnect_signals() -> void:
	if _melee != null and is_instance_valid(_melee):
		_try_disconnect(_melee, "parry_landed", "_on_parry_landed")
		_try_disconnect(_melee, "guard_crushed", "_on_guard_crushed")
		_try_disconnect(_melee, "perfect_dodge", "_on_perfect_dodge")
		_try_disconnect(_melee, "hit_landed", "_on_melee_hit_landed")

	if _bow != null and is_instance_valid(_bow):
		_try_disconnect(_bow, "bow_shot_fired", "_on_bow_shot_fired")
		_try_disconnect(_bow, "arrow_hit", "_on_arrow_hit")

	if _rested != null and is_instance_valid(_rested):
		_try_disconnect(_rested, "rested_gained", "_on_rested_gained")

	if _inv != null and is_instance_valid(_inv):
		_try_disconnect(_inv, "recipe_unlocked", "_on_recipe_unlocked")


func _try_connect(obj: Variant, sig: String, handler: String) -> void:
	if obj != null and is_instance_valid(obj) and obj.has_signal(sig):
		var cb := Callable(self, handler)
		if not obj.is_connected(sig, cb):
			obj.connect(sig, cb)


func _try_disconnect(obj: Variant, sig: String, handler: String) -> void:
	if obj != null and is_instance_valid(obj) and obj.has_signal(sig):
		var cb := Callable(self, handler)
		if obj.is_connected(sig, cb):
			obj.disconnect(sig, cb)


func _on_parry_landed(_attacker: Node, _hit_pos: Vector3) -> void:
	show_callout("PERFECT PARRY!", "Counter window open (2× damage)", COL_AMBER, 1.9)


func _on_guard_crushed() -> void:
	show_callout("GUARD CRUSHED!", "Staggered!", COL_CRIMSON_LOW, 1.8)


func _on_perfect_dodge() -> void:
	show_callout("PERFECT DODGE!", "Dash cleave ready", COL_TEAL, 1.4)


func _on_melee_hit_landed(_target: Node, packet: Dictionary, result: Dictionary) -> void:
	var dmg: float = float(result.get("applied", packet.get("amount", 0.0)))
	if dmg <= 0.1:
		return
	var is_wp: bool = bool(result.get("is_weakpoint", packet.get("weakpoint", false)))
	var is_cnt: bool = bool(result.get("is_parry_counter", packet.get("is_parry_counter", false)))
	var hp_v: Variant = packet.get("hit_pos", Vector3.ZERO)
	var hit_pos: Vector3 = hp_v as Vector3 if hp_v is Vector3 else Vector3.ZERO
	_reticle.hit_timer = 0.20
	_reticle.hit_weakpoint = is_wp or is_cnt
	_reticle.queue_redraw()
	spawn_damage_number(hit_pos, dmg, is_wp, is_cnt, false)


func _on_bow_shot_fired(_origin: Vector3, _dir: Vector3, _speed: float, _dmg: float, is_perfect: bool) -> void:
	if is_perfect or _bow_last_perfect:
		_reticle.glint_timer = 0.32
		_reticle.queue_redraw()


func _on_arrow_hit(_target: Node, packet: Dictionary, is_weakpoint: bool) -> void:
	var dmg: float = float(packet.get("amount", 0.0))
	var hp_v: Variant = packet.get("hit_pos", Vector3.ZERO)
	var hit_pos: Vector3 = hp_v as Vector3 if hp_v is Vector3 else Vector3.ZERO
	_reticle.hit_timer = 0.20
	_reticle.hit_weakpoint = is_weakpoint
	_reticle.queue_redraw()
	spawn_damage_number(hit_pos, dmg, is_weakpoint, false, false)


func _on_rested_gained(comfort: int, duration_s: float) -> void:
	show_callout("RESTED", "Comfort %d  •  %s" % [comfort, _format_duration(duration_s)], COL_AMBER, 2.6)


func _on_recipe_unlocked(recipe_id: String) -> void:
	var rname: String = _lookup_recipe_name(recipe_id)
	show_recipe_unlocked(rname)


# ---------------------------------------------------------------------------
# System Readers & DB Lookups (null-safe & headless-safe)
# ---------------------------------------------------------------------------

static func _safe_float(v: Variant, fallback: float) -> float:
	if v is float or v is int:
		var f: float = float(v)
		if is_finite(f):
			return f
	return fallback


func _read_hp_pair() -> Vector2:
	if _player != null:
		var mx: float = maxf(1.0, _safe_float(_player.get("max_hp"), 120.0))
		var cur: float = _safe_float(_player.get("current_hp"), mx)
		return Vector2(cur, mx)
	if _melee != null:
		var mx2: float = maxf(1.0, _safe_float(_melee.get("max_hp"), 120.0))
		return Vector2(_safe_float(_melee.get("hp"), mx2), mx2)
	return Vector2(120.0, 120.0)


func _read_stamina_pair() -> Vector2:
	if _player != null:
		var mx: float = maxf(1.0, _safe_float(_player.get("max_stamina"), 100.0))
		return Vector2(_safe_float(_player.get("current_stamina"), mx), mx)
	if _melee != null:
		var mx2: float = maxf(1.0, _safe_float(_melee.get("max_stamina"), 100.0))
		return Vector2(_safe_float(_melee.get("stamina"), mx2), mx2)
	return Vector2(100.0, 100.0)


func _read_poise_pair() -> Vector2:
	if _player != null:
		var mx: float = maxf(1.0, _safe_float(_player.get("max_poise"), 48.0))
		return Vector2(maxf(0.0, _safe_float(_player.get("current_poise"), 0.0)), mx)
	if _melee != null:
		var mx2: float = maxf(1.0, _safe_float(_melee.get("max_poise"), 48.0))
		return Vector2(maxf(0.0, _safe_float(_melee.get("poise"), 0.0)), mx2)
	return Vector2(0.0, 48.0)


func _read_is_staggered() -> bool:
	if _player != null and _safe_float(_player.get("stagger_timer"), 0.0) > 0.0:
		return true
	if _melee != null and _melee.has_method("is_staggered") and bool(_melee.call("is_staggered")):
		return true
	return false


func _read_rally_ratio(cur_hp: float, max_hp_v: float) -> float:
	if _melee != null and is_instance_valid(_melee):
		if _melee.has_method("get_rally_ratio"):
			var r_v: float = _safe_float(_melee.call("get_rally_ratio"), 0.0)
			var max_room: float = maxf(0.0, (max_hp_v - cur_hp) / maxf(1.0, max_hp_v))
			return clampf(minf(r_v, max_room), 0.0, 1.0)
		var pool_v: Variant = _melee.get("rally_pool")
		if pool_v is float or pool_v is int:
			var pool: float = maxf(0.0, float(pool_v))
			return clampf(minf(pool, maxf(0.0, max_hp_v - cur_hp)) / maxf(1.0, max_hp_v), 0.0, 1.0)
	return 0.0


func _detect_biome_id() -> int:
	if _biome_override >= 0:
		return _biome_override
	if _player != null:
		var bid_v: Variant = _player.get("current_biome")
		if bid_v is int:
			return int(bid_v)
		if _world_gen != null and is_instance_valid(_world_gen) and _world_gen.has_method("sample_biome"):
			var p: Vector3 = _player.global_position if _player.is_inside_tree() else _player.position
			return int(_world_gen.call("sample_biome", p.x, p.z))
	return Contracts.BiomeId.HOLLOWS


func _detect_sheltered() -> bool:
	if _shelter_override >= 0:
		return _shelter_override == 1
	if _build_sys != null and is_instance_valid(_build_sys) and _player != null and _build_sys.has_method("is_sheltered"):
		var p: Vector3 = _player.global_position if _player.is_inside_tree() else _player.position
		return bool(_build_sys.call("is_sheltered", p))
	return false


func _detect_near_fire() -> bool:
	if _fire_override >= 0:
		return _fire_override == 1
	if _build_sys != null and is_instance_valid(_build_sys) and _player != null and _build_sys.has_method("has_lit_fire_near"):
		var p: Vector3 = _player.global_position if _player.is_inside_tree() else _player.position
		return bool(_build_sys.call("has_lit_fire_near", p, 8.0))
	return false


func _get_item_db() -> Variant:
	if _item_db_cache != null and is_instance_valid(_item_db_cache):
		return _item_db_cache
	_owns_item_db = false
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var tree := ml as SceneTree
		if tree.root != null:
			var auto_db: Node = tree.root.get_node_or_null("Items")
			if auto_db != null:
				_item_db_cache = auto_db
				return _item_db_cache
	if ResourceLoader.exists(ITEM_DB_PATH):
		var script_res: Resource = load(ITEM_DB_PATH)
		if script_res is GDScript:
			var inst: Variant = (script_res as GDScript).new()
			if inst != null:
				if inst.has_method("ensure_loaded"):
					inst.call("ensure_loaded")
				_item_db_cache = inst
				_owns_item_db = inst is Node
				return _item_db_cache
	return null


func _get_recipe_db() -> Variant:
	if _recipe_db_cache != null and is_instance_valid(_recipe_db_cache):
		return _recipe_db_cache
	_owns_recipe_db = false
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var tree := ml as SceneTree
		if tree.root != null:
			var auto_db: Node = tree.root.get_node_or_null("Recipes")
			if auto_db != null:
				_recipe_db_cache = auto_db
				return _recipe_db_cache
	if ResourceLoader.exists(RECIPE_DB_PATH):
		var script_res: Resource = load(RECIPE_DB_PATH)
		if script_res is GDScript:
			var inst: Variant = (script_res as GDScript).new()
			if inst != null:
				if inst.has_method("ensure_loaded"):
					inst.call("ensure_loaded")
				_recipe_db_cache = inst
				_owns_recipe_db = inst is Node
				return _recipe_db_cache
	return null


func _free_owned_dbs() -> void:
	if _owns_item_db and _item_db_cache is Node:
		var n: Node = _item_db_cache
		if is_instance_valid(n) and not n.is_inside_tree():
			n.free()
	_item_db_cache = null
	_owns_item_db = false
	if _owns_recipe_db and _recipe_db_cache is Node:
		var r: Node = _recipe_db_cache
		if is_instance_valid(r) and not r.is_inside_tree():
			r.free()
	_recipe_db_cache = null
	_owns_recipe_db = false


func _lookup_item_def(item_id: String) -> Dictionary:
	var db: Variant = _get_item_db()
	if db != null and db.has_method("get_item"):
		var raw: Variant = db.call("get_item", item_id)
		if raw is Dictionary:
			return raw as Dictionary
	return {}


func _lookup_recipe_name(recipe_id: String) -> String:
	var rdb: Variant = _get_recipe_db()
	if rdb != null and rdb.has_method("get_recipe"):
		var raw: Variant = rdb.call("get_recipe", recipe_id)
		if raw is Dictionary:
			var d: Dictionary = raw as Dictionary
			var n: String = str(d.get("name", ""))
			if not n.is_empty():
				return n
	return recipe_id.replace("_", " ").capitalize()


static func _format_duration(seconds: float) -> String:
	var s: int = maxi(0, ceili(seconds))
	if s >= 60:
		return "%d:%02d" % [s / 60, s % 60]
	return "%ds" % s


static func _resolve_item_display_name(item_id: String, def: Dictionary) -> String:
	var raw_name: String = str(def.get("name", "")).strip_edges()
	if not raw_name.is_empty():
		return raw_name
	var pretty: String = item_id.replace("_", " ").replace("-", " ").strip_edges()
	if pretty.is_empty():
		return "Item"
	var words: PackedStringArray = pretty.split(" ", false)
	for i: int in range(words.size()):
		words[i] = words[i].capitalize()
	return " ".join(words)


static func _shorten_slot_name(full_name: String) -> String:
	var clean: String = full_name.strip_edges()
	if clean.begins_with("Trophy:"):
		return "Trophy"
	var parts: PackedStringArray = clean.split(" ", false)
	var word: String = parts[parts.size() - 1] if parts.size() >= 1 else clean
	var lower: String = word.to_lower()
	const SHORT_MAP: Dictionary = {
		"longsword": "L.Sword",
		"greatsword": "G.Sword",
		"roundshield": "Shield",
		"buckler": "Buckler",
		"heartstone": "Heart",
		"sovereign": "Trophy",
		"gnarlwood": "Gnarl",
		"pickaxe": "Pickaxe",
		"workbench": "Bench",
	}
	if SHORT_MAP.has(lower):
		return str(SHORT_MAP[lower])
	if word.length() <= 8:
		return word
	return word.left(7) + "."


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _ensure_built() -> void:
	if _built:
		return
	_built = true

	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_damage_layer = Control.new()
	_damage_layer.name = "FloatingDamageLayer"
	_damage_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_damage_layer)

	_build_top_left()
	_build_bottom_left()
	_build_bottom_center_hotbar()
	_build_bottom_right_telemetry()
	_build_center_elements()


func _build_top_left() -> void:
	_top_left_box = VBoxContainer.new()
	_top_left_box.name = "TopLeftCluster"
	_top_left_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_left_box.anchor_left = 0.0
	_top_left_box.anchor_top = 0.0
	_top_left_box.offset_left = 18.0
	_top_left_box.offset_top = 18.0
	_top_left_box.offset_right = 350.0
	_top_left_box.offset_bottom = 175.0
	_top_left_box.add_theme_constant_override("separation", 6)
	_root.add_child(_top_left_box)

	var primary_row := HBoxContainer.new()
	primary_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	primary_row.add_theme_constant_override("separation", 6)
	_top_left_box.add_child(primary_row)

	# Biome pill
	var biome_panel := PanelContainer.new()
	biome_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	biome_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 10.0, 0.0, 10.0, 5.0, Color.WHITE, COL_BG, COL_BORDER))
	primary_row.add_child(biome_panel)

	var b_hbox := HBoxContainer.new()
	b_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_hbox.add_theme_constant_override("separation", 7)
	biome_panel.add_child(b_hbox)

	_biome_accent_bar = ColorRect.new()
	_biome_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_biome_accent_bar.custom_minimum_size = Vector2(3.0, 16.0)
	_biome_accent_bar.color = Color(0.28, 0.68, 0.42, 0.95)
	b_hbox.add_child(_biome_accent_bar)

	_biome_dot = ColorRect.new()
	_biome_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_biome_dot.custom_minimum_size = Vector2(7.0, 7.0)
	_biome_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b_hbox.add_child(_biome_dot)

	_biome_label = _make_label("FOREST RUINS", 12, COL_TEXT)
	b_hbox.add_child(_biome_label)

	# Rested / Comfort badge
	_rested_panel = PanelContainer.new()
	_rested_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rested_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 10.0, 0.0, 10.0, 5.0, Color(1.0, 0.96, 0.88, 0.95), COL_BG_SOFT, COL_AMBER))
	_rested_panel.visible = false
	primary_row.add_child(_rested_panel)

	var rh := HBoxContainer.new()
	rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rh.add_theme_constant_override("separation", 6)
	_rested_panel.add_child(rh)

	_rested_accent_bar = ColorRect.new()
	_rested_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rested_accent_bar.custom_minimum_size = Vector2(3.0, 14.0)
	_rested_accent_bar.color = COL_AMBER
	rh.add_child(_rested_accent_bar)

	_rested_label = _make_label("RESTED", 11, COL_AMBER)
	rh.add_child(_rested_label)

	# Shelter & Lit Fire icons row
	var env_row := HBoxContainer.new()
	env_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	env_row.add_theme_constant_override("separation", 6)
	_top_left_box.add_child(env_row)

	var sh_panel := PanelContainer.new()
	sh_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 8.0, 0.0, 8.0, 3.0, Color(0.95, 0.96, 1.0, 0.88), COL_BG_SOFT, COL_BORDER))
	env_row.add_child(sh_panel)

	var sh_h := HBoxContainer.new()
	sh_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh_h.add_theme_constant_override("separation", 5)
	sh_panel.add_child(sh_h)
	_shelter_icon = _ShelterIcon.new()
	_shelter_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh_h.add_child(_shelter_icon)
	_shelter_label = _make_label("SHELTER", 10, COL_MUTED)
	sh_h.add_child(_shelter_label)

	var fi_panel := PanelContainer.new()
	fi_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fi_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 8.0, 0.0, 8.0, 3.0, Color(0.95, 0.96, 1.0, 0.88), COL_BG_SOFT, COL_BORDER))
	env_row.add_child(fi_panel)

	var fi_h := HBoxContainer.new()
	fi_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fi_h.add_theme_constant_override("separation", 5)
	fi_panel.add_child(fi_h)
	_fire_icon = _FireIcon.new()
	_fire_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fi_h.add_child(_fire_icon)
	_fire_label = _make_label("FIRE", 10, COL_MUTED)
	fi_h.add_child(_fire_label)

	# Status hints row (ENCUMBERED, TOXIC, COUNTER, etc.)
	_status_row = HBoxContainer.new()
	_status_row.name = "StatusHintsRow"
	_status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_row.add_theme_constant_override("separation", 6)
	_top_left_box.add_child(_status_row)

	# Valheim-style pickup toast feed (mid-left above VitalsPanel)
	_pickup_vbox = VBoxContainer.new()
	_pickup_vbox.name = "PickupFeed"
	_pickup_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickup_vbox.anchor_left = 0.0
	_pickup_vbox.anchor_top = 1.0
	_pickup_vbox.anchor_bottom = 1.0
	_pickup_vbox.offset_left = 20.0
	_pickup_vbox.offset_top = -410.0
	_pickup_vbox.offset_right = 340.0
	_pickup_vbox.offset_bottom = -194.0
	_pickup_vbox.alignment = BoxContainer.ALIGNMENT_END
	_pickup_vbox.add_theme_constant_override("separation", 5)
	_root.add_child(_pickup_vbox)


func _build_bottom_left() -> void:
	var panel := PanelContainer.new()
	panel.name = "VitalsPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 18.0
	panel.offset_right = 318.0
	panel.offset_top = -182.0
	panel.offset_bottom = -18.0
	panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_panel", 56.0, 34.0, 14.0, 14.0, Color.WHITE, COL_BG, COL_BORDER))
	_root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	# 3 Valheim Food Slots (painted slot_bed + TextureRect icons!)
	var food_row := HBoxContainer.new()
	food_row.name = "FoodSlotsRow"
	food_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	food_row.add_theme_constant_override("separation", 6)
	vbox.add_child(food_row)

	for i: int in range(FOOD_SLOT_COUNT):
		var slot := PanelContainer.new()
		slot.name = "FoodSlot_%d" % i
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.custom_minimum_size = Vector2(82.0, 48.0)
		slot.add_theme_stylebox_override("panel", _make_tex_panel("slot_bed", 14.0, 0.0, 5.0, 4.0, Color.WHITE, COL_TRACK, COL_BORDER))
		food_row.add_child(slot)

		var rim := Panel.new()
		rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rim.set_anchors_preset(Control.PRESET_FULL_RECT)
		rim.add_theme_stylebox_override("panel", _make_tex_panel("slot_line", 14.0, 0.0, 0.0, 0.0, Color.WHITE, Color(0, 0, 0, 0), COL_BORDER))
		rim.modulate = Color(0.55, 0.58, 0.65, 0.35)
		slot.add_child(rim)

		var sv := VBoxContainer.new()
		sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sv.add_theme_constant_override("separation", 3)
		slot.add_child(sv)

		var sh := HBoxContainer.new()
		sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sh.add_theme_constant_override("separation", 6)
		sv.add_child(sh)

		var icon_box := Control.new()
		icon_box.custom_minimum_size = Vector2(28.0, 28.0)
		icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sh.add_child(icon_box)

		var fallback := ColorRect.new()
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
		fallback.color = Color(0.16, 0.19, 0.24, 0.6)
		fallback.visible = false
		icon_box.add_child(fallback)

		var icon_rect := _make_icon_rect(28.0)
		icon_rect.name = "FoodIcon_%d" % i
		icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon_box.add_child(icon_rect)

		var badge_bg := ColorRect.new()
		badge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_bg.anchor_left = 1.0
		badge_bg.anchor_right = 1.0
		badge_bg.anchor_top = 1.0
		badge_bg.anchor_bottom = 1.0
		badge_bg.offset_left = -16.0
		badge_bg.offset_top = -11.0
		badge_bg.color = Color(0.82, 0.26, 0.26, 0.90)
		badge_bg.visible = false
		icon_box.add_child(badge_bg)

		var badge := _make_label("", 7, COL_TEXT)
		badge.set_anchors_preset(Control.PRESET_FULL_RECT)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_theme_constant_override("outline_size", 1)
		badge_bg.add_child(badge)

		var timer_lbl := _make_label("--", 11, COL_MUTED)
		timer_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		timer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sh.add_child(timer_lbl)

		var bar_bg := ColorRect.new()
		bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_bg.custom_minimum_size = Vector2(0.0, 4.0)
		bar_bg.color = Color(0.04, 0.05, 0.08, 0.95)
		sv.add_child(bar_bg)

		var bar_fill := ColorRect.new()
		bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_fill.anchor_left = 0.0
		bar_fill.anchor_top = 0.0
		bar_fill.anchor_bottom = 1.0
		bar_fill.anchor_right = 0.0
		bar_fill.color = COL_AMBER
		bar_bg.add_child(bar_fill)

		_food_slots.append({
			"panel": slot,
			"rim": rim,
			"fallback": fallback,
			"icon": icon_rect,
			"badge_bg": badge_bg,
			"badge": badge,
			"timer": timer_lbl,
			"bar_fill": bar_fill,
		})

	# HP Bar with translucent white/gold Rally reclaim preview
	var hp_track := PanelContainer.new()
	hp_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_track.custom_minimum_size = Vector2(0.0, 22.0)
	hp_track.add_theme_stylebox_override("panel", _make_panel_style(COL_TRACK, Color(0.62, 0.30, 0.30, 0.90), 4, 0, 0))
	vbox.add_child(hp_track)

	var hp_area := Control.new()
	hp_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_area.clip_contents = true
	hp_track.add_child(hp_area)

	_hp_ghost_rect = ColorRect.new()
	_hp_ghost_rect.name = "HpGhost"
	_hp_ghost_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_ghost_rect.color = COL_HP_GHOST
	_hp_ghost_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_area.add_child(_hp_ghost_rect)

	_hp_rally_rect = ColorRect.new()
	_hp_rally_rect.name = "HpRallyPreview"
	_hp_rally_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_rally_rect.color = COL_RALLY
	_hp_rally_rect.anchor_left = 0.0
	_hp_rally_rect.anchor_top = 0.0
	_hp_rally_rect.anchor_bottom = 1.0
	_hp_rally_rect.anchor_right = 0.0
	_hp_rally_rect.visible = false
	hp_area.add_child(_hp_rally_rect)

	_hp_fill_rect = ColorRect.new()
	_hp_fill_rect.name = "HpFill"
	_hp_fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_fill_rect.color = COL_CRIMSON
	_hp_fill_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_area.add_child(_hp_fill_rect)

	var hp_gloss := ColorRect.new()
	hp_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_gloss.color = Color(1.0, 0.96, 0.92, 0.16)
	hp_gloss.anchor_left = 0.0
	hp_gloss.anchor_top = 0.0
	hp_gloss.anchor_right = 1.0
	hp_gloss.anchor_bottom = 0.38
	hp_area.add_child(hp_gloss)

	var hp_tag := _make_label("HP", 10, Color(1.0, 0.90, 0.88, 0.95))
	hp_tag.position = Vector2(7.0, 2.0)
	hp_area.add_child(hp_tag)

	_hp_label = _make_label("120 / 120", 11, COL_TEXT)
	_hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_label.offset_right = -7.0
	hp_area.add_child(_hp_label)

	# Stamina Bar (ZERO mana bar!)
	var sta_track := PanelContainer.new()
	sta_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sta_track.custom_minimum_size = Vector2(0.0, 17.0)
	sta_track.add_theme_stylebox_override("panel", _make_panel_style(COL_TRACK, Color(0.62, 0.50, 0.24, 0.90), 4, 0, 0))
	vbox.add_child(sta_track)

	var sta_area := Control.new()
	sta_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sta_area.clip_contents = true
	sta_track.add_child(sta_area)

	_stamina_fill_rect = ColorRect.new()
	_stamina_fill_rect.name = "StaminaFill"
	_stamina_fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamina_fill_rect.color = COL_STAMINA
	_stamina_fill_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	sta_area.add_child(_stamina_fill_rect)

	var sta_tag := _make_label("STA", 9, Color(1.0, 0.98, 0.92, 1.0))
	sta_tag.position = Vector2(7.0, 1.0)
	sta_tag.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.12, 1.0))
	sta_tag.add_theme_constant_override("outline_size", 3)
	sta_area.add_child(sta_tag)

	_stamina_label = _make_label("100 / 100", 10, Color(1.0, 0.99, 0.95, 1.0))
	_stamina_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stamina_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stamina_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stamina_label.offset_right = -7.0
	_stamina_label.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.12, 1.0))
	_stamina_label.add_theme_constant_override("outline_size", 3)
	sta_area.add_child(_stamina_label)

	# Valheim Stagger Gauge (only visible when > 0)
	_stagger_row = Control.new()
	_stagger_row.name = "StaggerGauge"
	_stagger_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stagger_row.custom_minimum_size = Vector2(0.0, 14.0)
	_stagger_row.visible = false
	vbox.add_child(_stagger_row)

	var sg_track := PanelContainer.new()
	sg_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sg_track.set_anchors_preset(Control.PRESET_FULL_RECT)
	sg_track.add_theme_stylebox_override("panel", _make_panel_style(COL_TRACK, COL_STAGGER, 3, 0, 0))
	_stagger_row.add_child(sg_track)

	var sg_area := Control.new()
	sg_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sg_area.clip_contents = true
	sg_track.add_child(sg_area)

	_stagger_fill_rect = ColorRect.new()
	_stagger_fill_rect.name = "StaggerFill"
	_stagger_fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stagger_fill_rect.color = COL_STAGGER
	_stagger_fill_rect.anchor_left = 0.0
	_stagger_fill_rect.anchor_top = 0.0
	_stagger_fill_rect.anchor_bottom = 1.0
	_stagger_fill_rect.anchor_right = 0.0
	sg_area.add_child(_stagger_fill_rect)

	_stagger_label = _make_label("STAGGER", 9, COL_TEXT)
	_stagger_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stagger_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stagger_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sg_area.add_child(_stagger_label)


func _build_bottom_center_hotbar() -> void:
	var holder := VBoxContainer.new()
	holder.name = "HotbarCluster"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.anchor_left = 0.5
	holder.anchor_right = 0.5
	holder.anchor_top = 1.0
	holder.anchor_bottom = 1.0
	var hb_w: float = float(HOTBAR_COUNT) * 64.0 + float(HOTBAR_COUNT - 1) * 6.0
	holder.offset_left = -hb_w * 0.5
	holder.offset_right = hb_w * 0.5
	holder.offset_top = -134.0
	holder.offset_bottom = -16.0
	holder.alignment = BoxContainer.ALIGNMENT_END
	holder.add_theme_constant_override("separation", 4)
	_root.add_child(holder)

	# Melee weapon archetype pill directly above the hotbar
	var arch_row := HBoxContainer.new()
	arch_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arch_row.alignment = BoxContainer.ALIGNMENT_CENTER
	holder.add_child(arch_row)

	_archetype_panel = PanelContainer.new()
	_archetype_panel.name = "WeaponArchetypeBadge"
	_archetype_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_archetype_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 10.0, 0.0, 10.0, 3.0, Color(0.95, 0.96, 1.0, 0.90), COL_BG_SOFT, COL_BORDER))
	arch_row.add_child(_archetype_panel)

	var ah := HBoxContainer.new()
	ah.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ah.add_theme_constant_override("separation", 6)
	_archetype_panel.add_child(ah)

	_archetype_dot = ColorRect.new()
	_archetype_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_archetype_dot.custom_minimum_size = Vector2(6.0, 6.0)
	_archetype_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_archetype_dot.color = COL_MUTED
	ah.add_child(_archetype_dot)

	_archetype_label = _make_label("UNARMED", 10, COL_MUTED)
	ah.add_child(_archetype_label)

	_hotbar_item_banner = _make_label("", 12, COL_GOLD_BRIGHT)
	_hotbar_item_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hotbar_item_banner.visible = false
	holder.add_child(_hotbar_item_banner)

	var row := HBoxContainer.new()
	row.name = "HotbarSlots"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	holder.add_child(row)

	var slot_bed_sb: StyleBox = _make_tex_panel("slot_bed", 14.0, 0.0, 0.0, 0.0, Color.WHITE, COL_BG, COL_BORDER)
	var slot_line_sb: StyleBox = _make_tex_panel("slot_line", 14.0, 0.0, 0.0, 0.0, Color(0.95, 0.90, 0.78, 0.48), Color(0, 0, 0, 0), COL_BORDER)
	var slot_on_sb: StyleBox = _make_tex_panel("slot_on", 28.0, 8.0, 0.0, 0.0, Color.WHITE, Color(0, 0, 0, 0), COL_AMBER)

	for i: int in range(HOTBAR_COUNT):
		var slot := PanelContainer.new()
		slot.name = "HotbarSlot_%d" % (i + 1)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.custom_minimum_size = Vector2(64.0, 64.0)
		slot.add_theme_stylebox_override("panel", slot_bed_sb)
		row.add_child(slot)

		var inner := Control.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(inner)

		var rim_ring := Panel.new()
		rim_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rim_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
		rim_ring.add_theme_stylebox_override("panel", slot_line_sb)
		inner.add_child(rim_ring)

		var sel_ring := Panel.new()
		sel_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sel_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
		sel_ring.add_theme_stylebox_override("panel", slot_on_sb)
		sel_ring.visible = false
		inner.add_child(sel_ring)

		var fallback := ColorRect.new()
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fallback.anchor_left = 0.5
		fallback.anchor_right = 0.5
		fallback.anchor_top = 0.5
		fallback.anchor_bottom = 0.5
		fallback.offset_left = -16.0
		fallback.offset_right = 16.0
		fallback.offset_top = -20.0
		fallback.offset_bottom = 12.0
		fallback.visible = false
		inner.add_child(fallback)

		var icon_rect := _make_icon_rect(36.0)
		icon_rect.name = "HotbarIcon_%d" % (i + 1)
		icon_rect.anchor_left = 0.5
		icon_rect.anchor_right = 0.5
		icon_rect.anchor_top = 0.5
		icon_rect.anchor_bottom = 0.5
		icon_rect.offset_left = -18.0
		icon_rect.offset_right = 18.0
		icon_rect.offset_top = -22.0
		icon_rect.offset_bottom = 14.0
		icon_rect.visible = false
		inner.add_child(icon_rect)

		var key_lbl := _make_label(str(i + 1), 10, COL_MUTED)
		key_lbl.position = Vector2(5.0, 2.0)
		inner.add_child(key_lbl)

		var name_lbl := _make_label("", 9, COL_TEXT)
		name_lbl.anchor_left = 0.0
		name_lbl.anchor_right = 1.0
		name_lbl.anchor_top = 0.64
		name_lbl.anchor_bottom = 0.89
		name_lbl.offset_left = 3.0
		name_lbl.offset_right = -3.0
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		inner.add_child(name_lbl)

		var count_lbl := _make_label("", 10, COL_TEXT)
		count_lbl.anchor_left = 0.0
		count_lbl.anchor_right = 1.0
		count_lbl.anchor_top = 0.0
		count_lbl.anchor_bottom = 0.36
		count_lbl.offset_right = -4.0
		count_lbl.offset_top = 2.0
		count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		inner.add_child(count_lbl)

		var dur_bg := ColorRect.new()
		dur_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dur_bg.color = Color(0.03, 0.04, 0.06, 0.92)
		dur_bg.anchor_left = 0.10
		dur_bg.anchor_right = 0.90
		dur_bg.anchor_top = 0.90
		dur_bg.anchor_bottom = 0.96
		dur_bg.visible = false
		inner.add_child(dur_bg)

		var dur_fill := ColorRect.new()
		dur_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dur_fill.color = Color(0.32, 0.86, 0.60, 1.0)
		dur_fill.anchor_left = 0.0
		dur_fill.anchor_top = 0.0
		dur_fill.anchor_bottom = 1.0
		dur_fill.anchor_right = 1.0
		dur_fill.visible = false
		dur_bg.add_child(dur_fill)

		_hotbar_slots.append({
			"panel": slot,
			"rim_ring": rim_ring,
			"sel_ring": sel_ring,
			"fallback": fallback,
			"icon": icon_rect,
			"key": key_lbl,
			"name": name_lbl,
			"count": count_lbl,
			"dur_bg": dur_bg,
			"dur_fill": dur_fill,
		})


func _build_bottom_right_telemetry() -> void:
	var vbox := VBoxContainer.new()
	vbox.name = "BottomRightCluster"
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.anchor_left = 1.0
	vbox.anchor_right = 1.0
	vbox.anchor_top = 1.0
	vbox.anchor_bottom = 1.0
	vbox.offset_left = -360.0
	vbox.offset_right = -18.0
	vbox.offset_top = -132.0
	vbox.offset_bottom = -16.0
	vbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_theme_constant_override("separation", 6)
	_root.add_child(vbox)

	_flight_panel = PanelContainer.new()
	_flight_panel.name = "FlightTelemetryPanel"
	_flight_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flight_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_flight_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 12.0, 8.0, Color.WHITE, COL_BG, COL_BORDER))
	vbox.add_child(_flight_panel)

	var fh := HBoxContainer.new()
	fh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fh.add_theme_constant_override("separation", 8)
	_flight_panel.add_child(fh)

	var fv := VBoxContainer.new()
	fv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fv.add_theme_constant_override("separation", 2)
	fh.add_child(fv)

	_flight_accent_bar = ColorRect.new()
	_flight_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flight_accent_bar.custom_minimum_size = Vector2(3.0, 38.0)
	_flight_accent_bar.color = COL_BORDER
	fh.add_child(_flight_accent_bar)

	var ftop := HBoxContainer.new()
	ftop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ftop.add_theme_constant_override("separation", 12)
	fv.add_child(ftop)

	_flight_state_label = _make_label("ON FOOT", 11, COL_MUTED)
	ftop.add_child(_flight_state_label)

	_flight_alt_label = _make_label("ALT 0 m", 11, COL_TEXT)
	ftop.add_child(_flight_alt_label)

	_flight_speed_label = _make_label("0 km/h", 17, COL_AMBER)
	_flight_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fv.add_child(_flight_speed_label)

	_flight_extra_label = _make_label("", 10, COL_TEAL)
	_flight_extra_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_flight_extra_label.visible = false
	fv.add_child(_flight_extra_label)

	var key_panel := PanelContainer.new()
	key_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	key_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 8.0, 0.0, 8.0, 3.0, Color(0.95, 0.95, 0.98, 0.85), COL_BG_SOFT, COL_BORDER))
	vbox.add_child(key_panel)

	_keybind_label = _make_label(KEYBIND_HINT_TEXT, 10, COL_MUTED)
	key_panel.add_child(_keybind_label)


func _build_center_elements() -> void:
	# Clean melee-only subtle center reticle dot
	_reticle = _BowReticle.new()
	_reticle.name = "BowReticle"
	_reticle.anchor_left = 0.5
	_reticle.anchor_right = 0.5
	_reticle.anchor_top = 0.5
	_reticle.anchor_bottom = 0.5
	_reticle.offset_left = -48.0
	_reticle.offset_right = 48.0
	_reticle.offset_top = -48.0
	_reticle.offset_bottom = 48.0
	_root.add_child(_reticle)

	# Contextual interact prompt ([E] Forage Wild Berries)
	_interact_panel = PanelContainer.new()
	_interact_panel.name = "InteractPrompt"
	_interact_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_panel.anchor_left = 0.5
	_interact_panel.anchor_right = 0.5
	_interact_panel.anchor_top = 0.60
	_interact_panel.anchor_bottom = 0.60
	_interact_panel.offset_left = -220.0
	_interact_panel.offset_right = 220.0
	_interact_panel.offset_top = -20.0
	_interact_panel.offset_bottom = 20.0
	_interact_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_interact_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_interact_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_inset", 12.0, 0.0, 14.0, 6.0, Color(1.0, 0.96, 0.88, 0.96), COL_BG, COL_AMBER))
	_interact_panel.visible = false
	_root.add_child(_interact_panel)

	var ih := HBoxContainer.new()
	ih.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ih.alignment = BoxContainer.ALIGNMENT_CENTER
	ih.add_theme_constant_override("separation", 8)
	_interact_panel.add_child(ih)

	var key_chip := PanelContainer.new()
	key_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_chip.add_theme_stylebox_override("panel", _make_tex_panel("plate", 14.0, 4.0, 8.0, 2.0, Color.WHITE, COL_AMBER, COL_GOLD_BRIGHT, 64, 42))
	ih.add_child(key_chip)

	_interact_key_label = _make_label("E", 12, COL_INK_DARK)
	_interact_key_label.remove_theme_color_override("font_outline_color")
	_interact_key_label.add_theme_constant_override("outline_size", 0)
	key_chip.add_child(_interact_key_label)

	_interact_text_label = _make_label("", 13, COL_TEXT)
	ih.add_child(_interact_text_label)

	# Centered Callout Banner (PERFECT PARRY!, GUARD CRUSHED!, RESTED)
	_callout_panel = PanelContainer.new()
	_callout_panel.name = "CalloutBanner"
	_callout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callout_panel.anchor_left = 0.5
	_callout_panel.anchor_right = 0.5
	_callout_panel.anchor_top = 0.24
	_callout_panel.anchor_bottom = 0.24
	_callout_panel.offset_left = -240.0
	_callout_panel.offset_right = 240.0
	_callout_panel.offset_top = -38.0
	_callout_panel.offset_bottom = 38.0
	_callout_panel.add_theme_stylebox_override("panel", _make_tex_panel("frame_panel", 56.0, 32.0, 24.0, 14.0, Color.WHITE, Color(0.04, 0.06, 0.09, 0.90), COL_AMBER))
	_callout_panel.visible = false
	_root.add_child(_callout_panel)

	var cv := VBoxContainer.new()
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 3)
	_callout_panel.add_child(cv)

	_callout_title = _make_label("", 21, COL_AMBER)
	_callout_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_callout_title)

	_callout_accent_bar = ColorRect.new()
	_callout_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callout_accent_bar.custom_minimum_size = Vector2(180.0, 2.0)
	_callout_accent_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_callout_accent_bar.color = COL_AMBER
	cv.add_child(_callout_accent_bar)

	_callout_sub = _make_label("", 12, COL_TEXT)
	_callout_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_sub.visible = false
	cv.add_child(_callout_sub)

	# Golden Valheim-style Recipe Unlocked Banner (upper-center, independent of combat callout)
	_unlock_banner_panel = PanelContainer.new()
	_unlock_banner_panel.name = "RecipeUnlockBanner"
	_unlock_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unlock_banner_panel.anchor_left = 0.5
	_unlock_banner_panel.anchor_right = 0.5
	_unlock_banner_panel.anchor_top = 0.14
	_unlock_banner_panel.anchor_bottom = 0.14
	_unlock_banner_panel.offset_left = -280.0
	_unlock_banner_panel.offset_right = 280.0
	_unlock_banner_panel.offset_top = -24.0
	_unlock_banner_panel.offset_bottom = 24.0
	_unlock_banner_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_unlock_banner_panel.add_theme_stylebox_override("panel", _make_tex_panel("btn_primary", 24.0, 0.0, 30.0, 10.0, Color.WHITE, Color(0.86, 0.68, 0.24, 0.96), COL_GOLD_BRIGHT, 158, 48))
	_unlock_banner_panel.visible = false
	_root.add_child(_unlock_banner_panel)

	var ub_h := HBoxContainer.new()
	ub_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ub_h.alignment = BoxContainer.ALIGNMENT_CENTER
	ub_h.add_theme_constant_override("separation", 8)
	_unlock_banner_panel.add_child(ub_h)

	_unlock_banner_icon = _make_icon_rect(20.0)
	_unlock_banner_icon.visible = false
	ub_h.add_child(_unlock_banner_icon)

	_unlock_banner_label = Label.new()
	_unlock_banner_label.text = "NEW RECIPE UNLOCKED"
	_unlock_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unlock_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_unlock_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_unlock_banner_label.add_theme_font_size_override("font_size", 14)
	_unlock_banner_label.add_theme_color_override("font_color", COL_INK_DARK)
	ub_h.add_child(_unlock_banner_label)


# ---------------------------------------------------------------------------
# ItemIcons, Painted 9-Slice Textures & Archetype Helpers
# ---------------------------------------------------------------------------

func _is_melee_or_tool_def(def: Dictionary) -> bool:
	if def.is_empty():
		return false
	var cat: String = str(def.get("category", "")).to_lower()
	return cat == "weapon" or cat == "tool" or cat == "build_tool"


func _resolve_weapon_archetype(item_id: String, def: Dictionary) -> Dictionary:
	if item_id.is_empty() or def.is_empty():
		return {"label": "UNARMED", "color": COL_MUTED}
	var cat: String = str(def.get("category", "")).to_lower()
	var tk: String = str(def.get("tool_kind", "")).to_lower()
	var ak: String = str(def.get("attack_kind", "")).to_lower()
	if cat == "build_tool" or item_id == "build_hammer":
		return {"label": "HAMMER · BUILDING", "color": COL_GOLD_BRIGHT}
	if tk == "axe" or ak == "axe":
		return {"label": "AXE · WOODCUTTING", "color": Color(0.95, 0.72, 0.36, 1.0)}
	if tk == "knife" or ak == "knife":
		return {"label": "KNIFE · 2.4× BACKSTAB / +50% HUNT", "color": Color(0.98, 0.56, 0.44, 1.0)}
	if ak == "spear":
		return {"label": "SPEAR · LONG THRUST", "color": Color(0.46, 0.88, 0.92, 1.0)}
	if tk == "pickaxe" or ak == "pickaxe":
		return {"label": "PICKAXE · MINING", "color": Color(0.76, 0.84, 0.94, 1.0)}
	if ak == "sword":
		return {"label": "SWORD · BALANCED", "color": COL_GOLD_BRIGHT}
	if ak == "mace":
		return {"label": "MACE · HEAVY STAGGER", "color": Color(0.96, 0.66, 0.30, 1.0)}
	if tk == "torch":
		return {"label": "TORCH · WARMTH & LIGHT", "color": Color(1.0, 0.74, 0.30, 1.0)}
	if tk == "repair":
		return {"label": "TOOL · REPAIR", "color": COL_TEAL}
	return {"label": "UNARMED", "color": COL_MUTED}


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


func _apply_item_icon(icon_rect: TextureRect, fallback: ColorRect, item_id: String) -> void:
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
	return _make_panel_style(fallback_bg, fallback_border, 6, int(pad_x), int(pad_y))


func _make_icon_rect(px: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _make_panel_style(bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(1)
	st.set_corner_radius_all(radius)
	st.content_margin_left = float(pad_x)
	st.content_margin_right = float(pad_x)
	st.content_margin_top = float(pad_y)
	st.content_margin_bottom = float(pad_y)
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	st.shadow_size = 4
	st.shadow_offset = Vector2(0.0, 2.0)
	return st


func _make_label(txt: String, font_size: int, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", COL_OUTLINE)
	lbl.add_theme_constant_override("outline_size", 2)
	return lbl
