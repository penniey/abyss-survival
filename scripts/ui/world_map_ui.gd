class_name WorldMapUi
extends Control

## Full-screen M-key cartography map for the 2400 m x 2400 m sunless continent
## of Abyssal Vale. Procedurally bakes a 256x256 hillshaded heightfield from
## WorldGen & BiomeMap (3 biomes, roads, caustic pools, POI pads, rim cliffs),
## layers a persistent 128x128 Fog-of-War mask, and renders pan/zoom navigation,
## custom pins, co-op friend pings, Standing Stones, Boss Altars, Bed spawn,
## Death Gravestone, Waystone Portals, and remote players.

signal ping_requested(world_pos: Vector3, label: String)
signal pin_added(pin: Dictionary)
signal pin_removed(pin_index: int)
signal closed()

const WORLD_SIZE_M: float = 2400.0
const WORLD_HALF_M: float = 1200.0
const MAP_TEX_RES: int = 256
const FOG_TEX_RES: int = 128
const DEFAULT_REVEAL_RADIUS_M: float = 110.0

const MIN_ZOOM: float = 1.0
const MAX_ZOOM: float = 8.0
const ZOOM_STEP: float = 1.25
const PING_DURATION_S: float = 8.0
const MAX_CUSTOM_PINS: int = 64
const MAX_ACTIVE_PINGS: int = 16
const MAX_LABEL_LEN: int = 24

const PIN_ICONS: Array[String] = ["campfire", "skull", "ore", "home", "portal"]
const PIN_LABELS: Dictionary = {
	"campfire": "Campfire",
	"skull": "Danger",
	"ore": "Ore Vein",
	"home": "Base",
	"portal": "Portal",
}
const PIN_COLORS: Dictionary = {
	"campfire": Color(1.0, 0.56, 0.20, 1.0),
	"skull": Color(0.95, 0.34, 0.38, 1.0),
	"ore": Color(0.42, 0.86, 1.0, 1.0),
	"home": Color(0.96, 0.78, 0.34, 1.0),
	"portal": Color(0.70, 0.48, 1.0, 1.0),
}

const DEFAULT_BOSS_NAMES: Array[String] = [
	"Aether Colossus",
	"Mycelia Sovereign",
	"Khafre, Sunless Colossus",
]
const DEFAULT_BOSS_COLORS: Array[Color] = [
	Color(0.38, 0.82, 0.98, 1.0),
	Color(0.32, 0.94, 0.72, 1.0),
	Color(0.98, 0.72, 0.28, 1.0),
]

# UI Palette (dark slate / amber / abyssal teal)
const COL_SCRIM: Color = Color(0.02, 0.03, 0.055, 0.72)
const COL_PANEL_BG: Color = Color(0.052, 0.072, 0.112, 0.95)
const COL_SUBPANEL_BG: Color = Color(0.040, 0.056, 0.088, 0.90)
const COL_BORDER: Color = Color(0.30, 0.43, 0.56, 0.88)
const COL_BORDER_GOLD: Color = Color(0.86, 0.68, 0.34, 0.88)
const COL_GOLD: Color = Color(0.95, 0.78, 0.40, 1.0)
const COL_TEXT: Color = Color(0.91, 0.94, 0.98, 1.0)
const COL_MUTED: Color = Color(0.62, 0.70, 0.80, 1.0)
const COL_TEAL: Color = Color(0.30, 0.86, 0.86, 1.0)
const COL_VOID: Color = Color(0.032, 0.042, 0.072, 1.0)
const COL_FOG_BASE: Color = Color(0.035, 0.048, 0.082, 1.0)

@export var handle_toggle_key: bool = true
@export var fog_enabled: bool = true
@export var auto_reveal_on_update: bool = true
@export var show_coord_grid: bool = true

# Map generation & Fog state
var _world_gen: WorldGen = null
var _map_img: Image = null
var _map_tex: ImageTexture = null
var _fog_bytes: PackedByteArray = PackedByteArray()
var _fog_img: Image = null
var _fog_tex: ImageTexture = null
var _fog_dirty: bool = false
var _explored_cells: int = 0
var _fog_cloud_noise: FastNoiseLite = null

# View transform (center in world XZ + zoom where 1.0 fits full 2400m square)
var _pan_world: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _dragging: bool = false
var _drag_last_px: Vector2 = Vector2.ZERO
var _place_pin_mode: bool = false
var _selected_pin_icon: String = "campfire"
var _hover_world_valid: bool = false
var _hover_world: Vector3 = Vector3.ZERO

# Live marker state
var _local_pos: Vector3 = Vector3.ZERO
var _local_yaw: float = 0.0
var _spawn_pos: Vector3 = Vector3(0.0, 18.0, 8.0)
var _peers: Array[Dictionary] = []
var _pins: Array[Dictionary] = []
var _boss_altars: Array[Dictionary] = []
var _bed_valid: bool = false
var _bed_pos: Vector3 = Vector3.ZERO
var _grave_valid: bool = false
var _grave_pos: Vector3 = Vector3.ZERO
var _portals: Array[Dictionary] = []
var _pings: Array[Dictionary] = []
var _local_sender_name: String = "You"
var _local_ping_color: Color = Color(0.32, 0.94, 1.0, 1.0)
var _pin_seq: int = 0
var _anim_time: float = 0.0

# UI nodes
var _ui_built: bool = false
var _frame_margin: MarginContainer = null
var _map_canvas: _MapCanvas = null
var _explored_label: Label = null
var _biome_label: Label = null
var _coords_label: Label = null
var _cursor_label: Label = null
var _party_list: VBoxContainer = null
var _boss_list: VBoxContainer = null
var _pin_label_edit: LineEdit = null
var _place_pin_btn: Button = null
var _pin_icon_buttons: Dictionary = {}
var _zoom_label: Label = null
var _last_party_sig: String = ""
var _last_boss_sig: String = ""
var _last_explored_pct: int = -1
var _last_biome_id: int = -1


func _init() -> void:
	_init_fog_buffers()
	_build_default_boss_altars()


func _ready() -> void:
	_ensure_ui_built()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not resized.is_connected(_update_responsive_margins):
		resized.connect(_update_responsive_margins)
	_update_responsive_margins()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_anim_time += delta
	_flush_fog_if_dirty()
	if not _pings.is_empty():
		step_pings(delta)
		if visible and _map_canvas != null:
			_map_canvas.queue_redraw()
	elif visible and _grave_valid and _map_canvas != null:
		_map_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	# Never hijack typing while user edits pin label.
	if _pin_label_edit != null and _pin_label_edit.has_focus():
		if ke.keycode == KEY_ESCAPE:
			_pin_label_edit.release_focus()
			var vp_esc: Viewport = get_viewport()
			if vp_esc != null:
				vp_esc.set_input_as_handled()
		return

	if handle_toggle_key:
		var is_map_toggle: bool = ke.physical_keycode == KEY_M or ke.keycode == KEY_M
		if not is_map_toggle and InputMap.has_action(&"world_map") and ke.is_action_pressed(&"world_map"):
			is_map_toggle = true
		if is_map_toggle:
			toggle_map()
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()
			return
		if visible and ke.keycode == KEY_ESCAPE:
			set_map_open(false)
			var vp2: Viewport = get_viewport()
			if vp2 != null:
				vp2.set_input_as_handled()
			return

	if visible and (ke.physical_keycode == KEY_P or ke.keycode == KEY_P):
		var target_pos: Vector3 = _hover_world if _hover_world_valid else _local_pos
		request_ping_at(target_pos, "")
		var vp3: Viewport = get_viewport()
		if vp3 != null:
			vp3.set_input_as_handled()


## Generates the 256x256 shaded continent texture from WorldGen and resets fog buffers.
func setup(world_gen: WorldGen) -> void:
	_ensure_ui_built()
	_world_gen = world_gen
	_init_fog_buffers()
	if _world_gen != null:
		_spawn_pos = _world_gen.get_spawn_pos()
		_build_default_boss_altars()
		_bake_map_texture()
	else:
		_map_img = null
		_map_tex = null
	_flush_fog_if_dirty()
	_refresh_side_labels()
	if _map_canvas != null:
		_map_canvas.queue_redraw()


## Reveals exploration fog in a soft-feathered circle of radius_m around world pos.
func reveal_around(pos: Vector3, radius_m: float = DEFAULT_REVEAL_RADIUS_M) -> void:
	if not is_finite(pos.x) or not is_finite(pos.z) or not is_finite(radius_m):
		return
	if radius_m <= 0.0:
		return
	if _fog_bytes.size() != FOG_TEX_RES * FOG_TEX_RES:
		_init_fog_buffers()

	var cell_m: float = WORLD_SIZE_M / float(FOG_TEX_RES)
	var cx: float = ((pos.x + WORLD_HALF_M) / WORLD_SIZE_M) * float(FOG_TEX_RES) - 0.5
	var cz: float = ((pos.z + WORLD_HALF_M) / WORLD_SIZE_M) * float(FOG_TEX_RES) - 0.5
	var outer_px: float = radius_m / cell_m
	var inner_px: float = outer_px * 0.72
	var outer_sq: float = outer_px * outer_px
	var feather: float = maxf(outer_px - inner_px, 0.001)

	var x0: int = clampi(int(floor(cx - outer_px)), 0, FOG_TEX_RES - 1)
	var x1: int = clampi(int(ceil(cx + outer_px)), 0, FOG_TEX_RES - 1)
	var z0: int = clampi(int(floor(cz - outer_px)), 0, FOG_TEX_RES - 1)
	var z1: int = clampi(int(ceil(cz + outer_px)), 0, FOG_TEX_RES - 1)

	var changed: bool = false
	for iz: int in range(z0, z1 + 1):
		var dz: float = float(iz) - cz
		var dz_sq: float = dz * dz
		var row_off: int = iz * FOG_TEX_RES
		for ix: int in range(x0, x1 + 1):
			var dx: float = float(ix) - cx
			var d_sq: float = dx * dx + dz_sq
			if d_sq > outer_sq:
				continue
			var reveal_f: float = 1.0
			if d_sq > inner_px * inner_px:
				var d: float = sqrt(d_sq)
				var t: float = clampf((d - inner_px) / feather, 0.0, 1.0)
				reveal_f = 1.0 - t * t * (3.0 - 2.0 * t)
			var val: int = clampi(int(round(reveal_f * 255.0)), 0, 255)
			var idx: int = row_off + ix
			var old_val: int = _fog_bytes[idx]
			if val > old_val:
				_fog_bytes[idx] = val
				if old_val < 128 and val >= 128:
					_explored_cells += 1
				_write_fog_pixel(ix, iz, val)
				changed = true

	if changed:
		_fog_dirty = true
		_flush_fog_if_dirty()
		_update_explored_label()
		if visible and _map_canvas != null:
			_map_canvas.queue_redraw()


## Updates all live map markers. Array args accept Array or Array[Dictionary].
## bed_pos & gravestone_pos accept null, Vector3, [x,y,z] Array, or {"pos": ...} Dictionary.
func update_markers(
	local_pos: Vector3,
	local_yaw: float,
	peers: Array = [],
	pins: Array = [],
	boss_altars: Array = [],
	bed_pos: Variant = null,
	gravestone_pos: Variant = null,
	portals: Array = []
) -> void:
	_local_pos = _sanitize_vec3(local_pos, _local_pos)
	_local_yaw = local_yaw if is_finite(local_yaw) else 0.0

	if auto_reveal_on_update:
		reveal_around(_local_pos, DEFAULT_REVEAL_RADIUS_M)

	# Remote co-op peers
	_peers.clear()
	for entry: Variant in peers:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var p_res: Dictionary = _extract_pos(d.get("pos", null))
		if not bool(p_res["ok"]):
			continue
		var pid: int = int(d.get("peer_id", d.get("id", 0)))
		var pname: String = str(d.get("name", "Player %d" % pid if pid > 0 else "Ally")).strip_edges()
		if pname.is_empty():
			pname = "Ally"
		var pcolor: Color = _extract_color(d.get("color", d.get("dye", null)), _default_peer_color(pid))
		var pyaw: float = float(d.get("yaw", 0.0)) if is_finite(float(d.get("yaw", 0.0))) else 0.0
		var alive: bool = bool(d.get("alive", true))
		var pbiome: int = int(d.get("biome", -1))
		_peers.append({
			"peer_id": pid,
			"name": pname,
			"pos": p_res["pos"] as Vector3,
			"yaw": pyaw,
			"has_yaw": d.has("yaw"),
			"color": pcolor,
			"alive": alive,
			"biome": pbiome,
		})

	# Custom pins
	_pins.clear()
	for entry: Variant in pins:
		if not (entry is Dictionary):
			continue
		var norm_pin: Dictionary = _normalize_pin(entry as Dictionary)
		if not norm_pin.is_empty():
			_pins.append(norm_pin)

	# Boss altars (keep WorldGen defaults when caller passes empty array)
	if not boss_altars.is_empty():
		_boss_altars.clear()
		for i: int in range(boss_altars.size()):
			var b_var: Variant = boss_altars[i]
			if not (b_var is Dictionary):
				continue
			var bd: Dictionary = b_var as Dictionary
			var bp_res: Dictionary = _extract_pos(bd.get("pos", null))
			if not bool(bp_res["ok"]):
				continue
			var b_idx: int = int(bd.get("biome", clampi(i, 0, 2)))
			var b_color: Color = _extract_color(
				bd.get("color", null),
				DEFAULT_BOSS_COLORS[clampi(b_idx, 0, DEFAULT_BOSS_COLORS.size() - 1)]
			)
			var b_name: String = str(bd.get("name", bd.get("label", DEFAULT_BOSS_NAMES[clampi(b_idx, 0, 2)]))).strip_edges()
			if b_name.is_empty():
				b_name = DEFAULT_BOSS_NAMES[clampi(b_idx, 0, 2)]
			_boss_altars.append({
				"id": str(bd.get("id", bd.get("boss_id", "boss_%d" % b_idx))),
				"name": b_name,
				"pos": bp_res["pos"] as Vector3,
				"biome": b_idx,
				"color": b_color,
				"defeated": bool(bd.get("defeated", false)),
			})

	# Bed spawn
	var bed_res: Dictionary = _extract_pos(bed_pos)
	_bed_valid = bool(bed_res["ok"])
	_bed_pos = bed_res["pos"] as Vector3 if _bed_valid else Vector3.ZERO

	# Death gravestone
	var grave_res: Dictionary = _extract_pos(gravestone_pos)
	_grave_valid = bool(grave_res["ok"])
	_grave_pos = grave_res["pos"] as Vector3 if _grave_valid else Vector3.ZERO

	# Waystone portals
	_portals.clear()
	for entry: Variant in portals:
		if not (entry is Dictionary):
			continue
		var pd: Dictionary = entry as Dictionary
		var pp_res: Dictionary = _extract_pos(pd.get("pos", null))
		if not bool(pp_res["ok"]):
			continue
		var tag: String = str(pd.get("tag", pd.get("label", pd.get("name", "Portal")))).strip_edges()
		if tag.is_empty():
			tag = "Portal"
		_portals.append({
			"uid": str(pd.get("uid", "")),
			"tag": tag,
			"pos": pp_res["pos"] as Vector3,
			"paired": bool(pd.get("paired", true)),
		})

	_refresh_side_labels()
	if visible and _map_canvas != null:
		_map_canvas.queue_redraw()


## Adds a pulsing ping beacon at world_pos visible on both WorldMapUi and MinimapUi.
func add_ping(
	world_pos: Vector3,
	sender_name: String = "Friend",
	color: Color = Color(0.32, 0.94, 1.0, 1.0),
	label: String = ""
) -> void:
	if not is_finite(world_pos.x) or not is_finite(world_pos.z):
		return
	var clean_sender: String = sender_name.strip_edges()
	if clean_sender.is_empty():
		clean_sender = "Friend"
	var clean_label: String = label.strip_edges()
	if clean_label.length() > MAX_LABEL_LEN:
		clean_label = clean_label.left(MAX_LABEL_LEN)
	_pings.append({
		"pos": _sanitize_vec3(world_pos, Vector3.ZERO),
		"sender": clean_sender,
		"label": clean_label,
		"color": color,
		"age": 0.0,
		"duration": PING_DURATION_S,
	})
	while _pings.size() > MAX_ACTIVE_PINGS:
		_pings.pop_front()
	if visible and _map_canvas != null:
		_map_canvas.queue_redraw()


## Emits ping_requested and shows an immediate local echo ring.
func request_ping_at(world_pos: Vector3, label: String = "") -> void:
	var safe_pos: Vector3 = _sanitize_vec3(world_pos, _local_pos)
	safe_pos.x = clampf(safe_pos.x, -WORLD_HALF_M, WORLD_HALF_M)
	safe_pos.z = clampf(safe_pos.z, -WORLD_HALF_M, WORLD_HALF_M)
	var clean_label: String = label.strip_edges()
	if clean_label.is_empty() and _pin_label_edit != null:
		clean_label = _pin_label_edit.text.strip_edges()
	if clean_label.length() > MAX_LABEL_LEN:
		clean_label = clean_label.left(MAX_LABEL_LEN)
	add_ping(safe_pos, _local_sender_name, _local_ping_color, clean_label)
	ping_requested.emit(safe_pos, clean_label)


func set_local_identity(player_name: String, ping_color: Color) -> void:
	var trimmed: String = player_name.strip_edges()
	if not trimmed.is_empty():
		_local_sender_name = trimmed
	_local_ping_color = ping_color


## Returns a compact 16,384-byte copy (128x128) of the Fog-of-War mask (0..255).
func get_fog_save_bytes() -> PackedByteArray:
	return _fog_bytes.duplicate()


## Restores the 128x128 Fog-of-War mask from bytes produced by get_fog_save_bytes().
func load_fog_bytes(bytes: PackedByteArray) -> bool:
	var expected: int = FOG_TEX_RES * FOG_TEX_RES
	if bytes.size() != expected:
		return false
	_fog_bytes = bytes.duplicate()
	_explored_cells = 0
	for iz: int in range(FOG_TEX_RES):
		var row_off: int = iz * FOG_TEX_RES
		for ix: int in range(FOG_TEX_RES):
			var v: int = _fog_bytes[row_off + ix]
			if v >= 128:
				_explored_cells += 1
			_write_fog_pixel(ix, iz, v)
	_fog_dirty = true
	_flush_fog_if_dirty()
	_update_explored_label()
	if visible and _map_canvas != null:
		_map_canvas.queue_redraw()
	return true


func reveal_all() -> void:
	var total: int = FOG_TEX_RES * FOG_TEX_RES
	if _fog_bytes.size() != total:
		_init_fog_buffers()
	for iz: int in range(FOG_TEX_RES):
		var row_off: int = iz * FOG_TEX_RES
		for ix: int in range(FOG_TEX_RES):
			_fog_bytes[row_off + ix] = 255
			_write_fog_pixel(ix, iz, 255)
	_explored_cells = total
	_fog_dirty = true
	_flush_fog_if_dirty()
	_update_explored_label()
	if visible and _map_canvas != null:
		_map_canvas.queue_redraw()


func reset_fog() -> void:
	_init_fog_buffers()
	_flush_fog_if_dirty()
	_update_explored_label()
	if visible and _map_canvas != null:
		_map_canvas.queue_redraw()


func get_explored_ratio() -> float:
	var total: float = float(FOG_TEX_RES * FOG_TEX_RES)
	if total <= 0.0:
		return 0.0
	return clampf(float(_explored_cells) / total, 0.0, 1.0)


func is_world_pos_revealed(world_pos: Vector3, threshold: float = 0.25) -> bool:
	if not is_finite(world_pos.x) or not is_finite(world_pos.z):
		return false
	if _fog_bytes.size() != FOG_TEX_RES * FOG_TEX_RES:
		return false
	var ix: int = clampi(int(floor(((world_pos.x + WORLD_HALF_M) / WORLD_SIZE_M) * float(FOG_TEX_RES))), 0, FOG_TEX_RES - 1)
	var iz: int = clampi(int(floor(((world_pos.z + WORLD_HALF_M) / WORLD_SIZE_M) * float(FOG_TEX_RES))), 0, FOG_TEX_RES - 1)
	return float(_fog_bytes[iz * FOG_TEX_RES + ix]) / 255.0 >= threshold


func step_pings(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var i: int = _pings.size() - 1
	while i >= 0:
		var p: Dictionary = _pings[i]
		var age: float = float(p.get("age", 0.0)) + delta
		var dur: float = float(p.get("duration", PING_DURATION_S))
		if age >= dur:
			_pings.remove_at(i)
		else:
			p["age"] = age
			_pings[i] = p
		i -= 1


func set_map_open(open_state: bool) -> void:
	var was_open: bool = visible
	visible = open_state
	if open_state:
		_flush_fog_if_dirty()
		_refresh_side_labels()
		if _map_canvas != null:
			_map_canvas.queue_redraw()
	elif was_open:
		_dragging = false
		_place_pin_mode = false
		_sync_place_pin_button()
		closed.emit()


func toggle_map() -> void:
	set_map_open(not visible)


func is_map_open() -> bool:
	return visible


func set_pan_zoom(pan_world_xz: Vector2, zoom_level: float) -> void:
	_zoom = clampf(zoom_level if is_finite(zoom_level) else 1.0, MIN_ZOOM, MAX_ZOOM)
	_pan_world = _clamp_pan_world(pan_world_xz, _zoom)
	_update_zoom_label()
	if _map_canvas != null:
		_map_canvas.queue_redraw()


func center_on_world_pos(world_pos: Vector3) -> void:
	if not is_finite(world_pos.x) or not is_finite(world_pos.z):
		return
	_pan_world = _clamp_pan_world(Vector2(world_pos.x, world_pos.z), _zoom)
	if _map_canvas != null:
		_map_canvas.queue_redraw()


func reset_view() -> void:
	_zoom = 1.0
	_pan_world = Vector2.ZERO
	_update_zoom_label()
	if _map_canvas != null:
		_map_canvas.queue_redraw()


func set_selected_pin_icon(icon: String) -> void:
	var clean: String = icon.strip_edges().to_lower()
	if not PIN_ICONS.has(clean):
		return
	_selected_pin_icon = clean
	_sync_pin_icon_buttons()


func add_custom_pin(world_pos: Vector3, icon: String = "", label: String = "") -> Dictionary:
	var safe_pos: Vector3 = _sanitize_vec3(world_pos, _local_pos)
	safe_pos.x = clampf(safe_pos.x, -WORLD_HALF_M, WORLD_HALF_M)
	safe_pos.z = clampf(safe_pos.z, -WORLD_HALF_M, WORLD_HALF_M)
	var chosen_icon: String = icon.strip_edges().to_lower()
	if not PIN_ICONS.has(chosen_icon):
		chosen_icon = _selected_pin_icon
	var chosen_label: String = label.strip_edges()
	if chosen_label.is_empty():
		chosen_label = str(PIN_LABELS.get(chosen_icon, "Pin"))
	if chosen_label.length() > MAX_LABEL_LEN:
		chosen_label = chosen_label.left(MAX_LABEL_LEN)
	_pin_seq += 1
	var pin: Dictionary = {
		"id": "pin_%d_%d" % [Time.get_ticks_msec(), _pin_seq],
		"pos": safe_pos,
		"icon": chosen_icon,
		"label": chosen_label,
		"color": PIN_COLORS.get(chosen_icon, COL_GOLD) as Color,
	}
	_pins.append(pin)
	while _pins.size() > MAX_CUSTOM_PINS:
		_pins.pop_front()
	pin_added.emit(pin.duplicate(true))
	if visible and _map_canvas != null:
		_map_canvas.queue_redraw()
	return pin.duplicate(true)


func remove_nearest_pin(world_pos: Vector3, max_dist_m: float = 60.0) -> bool:
	if _pins.is_empty() or not is_finite(world_pos.x) or not is_finite(world_pos.z):
		return false
	var best_idx: int = -1
	var best_d_sq: float = max_dist_m * max_dist_m
	for i: int in range(_pins.size()):
		var p: Vector3 = _pins[i]["pos"] as Vector3
		var dx: float = p.x - world_pos.x
		var dz: float = p.z - world_pos.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq <= best_d_sq:
			best_d_sq = d_sq
			best_idx = i
	if best_idx < 0:
		return false
	_pins.remove_at(best_idx)
	pin_removed.emit(best_idx)
	if visible and _map_canvas != null:
		_map_canvas.queue_redraw()
	return true


func clear_pings() -> void:
	_pings.clear()
	if visible and _map_canvas != null:
		_map_canvas.queue_redraw()


func clear_pins() -> void:
	_pins.clear()
	if visible and _map_canvas != null:
		_map_canvas.queue_redraw()


# --- Shared texture & state accessors for MinimapUi ---

func get_map_texture() -> ImageTexture:
	return _map_tex


func get_fog_texture() -> ImageTexture:
	_flush_fog_if_dirty()
	return _fog_tex


func get_fog_image() -> Image:
	return _fog_img


func get_world_gen() -> WorldGen:
	return _world_gen


func get_active_pings() -> Array[Dictionary]:
	return _pings


func get_custom_pins() -> Array[Dictionary]:
	return _pins


func get_peers() -> Array[Dictionary]:
	return _peers


func get_boss_altars() -> Array[Dictionary]:
	return _boss_altars


func get_portals() -> Array[Dictionary]:
	return _portals


func get_spawn_pos() -> Vector3:
	return _spawn_pos


func has_bed_spawn() -> bool:
	return _bed_valid


func get_bed_pos() -> Vector3:
	return _bed_pos


func has_gravestone() -> bool:
	return _grave_valid


func get_gravestone_pos() -> Vector3:
	return _grave_pos


func get_local_pos() -> Vector3:
	return _local_pos


func get_local_yaw() -> float:
	return _local_yaw


func get_zoom() -> float:
	return _zoom


func get_pan_world() -> Vector2:
	return _pan_world


static func world_to_uv(world_pos: Vector3) -> Vector2:
	return Vector2(
		(world_pos.x + WORLD_HALF_M) / WORLD_SIZE_M,
		(world_pos.z + WORLD_HALF_M) / WORLD_SIZE_M
	)


static func uv_to_world(uv: Vector2) -> Vector3:
	return Vector3(
		uv.x * WORLD_SIZE_M - WORLD_HALF_M,
		0.0,
		uv.y * WORLD_SIZE_M - WORLD_HALF_M
	)


# --- Internal procedural map baking ---

func _init_fog_buffers() -> void:
	if _fog_cloud_noise == null:
		_fog_cloud_noise = FastNoiseLite.new()
		_fog_cloud_noise.seed = 9137
		_fog_cloud_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_fog_cloud_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		_fog_cloud_noise.frequency = 0.045
		_fog_cloud_noise.fractal_octaves = 3

	var total: int = FOG_TEX_RES * FOG_TEX_RES
	_fog_bytes.resize(total)
	_fog_bytes.fill(0)
	_explored_cells = 0

	_fog_img = Image.create(FOG_TEX_RES, FOG_TEX_RES, false, Image.FORMAT_RGBA8)
	for iz: int in range(FOG_TEX_RES):
		for ix: int in range(FOG_TEX_RES):
			_write_fog_pixel(ix, iz, 0)
	if _fog_tex == null:
		_fog_tex = ImageTexture.create_from_image(_fog_img)
	else:
		_fog_tex.update(_fog_img)
	_fog_dirty = false


func _write_fog_pixel(ix: int, iz: int, explored_byte: int) -> void:
	if _fog_img == null:
		return
	var explored_f: float = float(explored_byte) / 255.0
	var cloud: float = (_fog_cloud_noise.get_noise_2d(float(ix), float(iz)) + 1.0) * 0.5
	var r: float = COL_FOG_BASE.r + cloud * 0.032
	var g: float = COL_FOG_BASE.g + cloud * 0.040
	var b: float = COL_FOG_BASE.b + cloud * 0.062
	var alpha: float = (1.0 - explored_f) * 0.87
	_fog_img.set_pixel(ix, iz, Color(r, g, b, alpha))


func _flush_fog_if_dirty() -> void:
	if not _fog_dirty or _fog_img == null:
		return
	if _fog_tex == null:
		_fog_tex = ImageTexture.create_from_image(_fog_img)
	else:
		_fog_tex.update(_fog_img)
	_fog_dirty = false


func _bake_map_texture() -> void:
	if _world_gen == null:
		return
	var res: int = MAP_TEX_RES
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(res * res)
	var wx_arr: PackedFloat32Array = PackedFloat32Array()
	wx_arr.resize(res * res)
	var wy_arr: PackedFloat32Array = PackedFloat32Array()
	wy_arr.resize(res * res)
	var wz_arr: PackedFloat32Array = PackedFloat32Array()
	wz_arr.resize(res * res)
	var roads: PackedFloat32Array = PackedFloat32Array()
	roads.resize(res * res)

	var step_m: float = WORLD_SIZE_M / float(res - 1)
	var water_lvl: float = _world_gen.get_water_level(WorldGen.MYCELIAL)

	# Pass 1a: sample heightfield and biome weights once per texel (fast finite-diff normals next).
	for iz: int in range(res):
		var z: float = -WORLD_HALF_M + float(iz) * step_m
		var row_off: int = iz * res
		for ix: int in range(res):
			var x: float = -WORLD_HALF_M + float(ix) * step_m
			var idx: int = row_off + ix
			var w: Vector3 = _world_gen.sample_biome_weights(x, z)
			wx_arr[idx] = w.x
			wy_arr[idx] = w.y
			wz_arr[idx] = w.z
			heights[idx] = _world_gen.sample_height(x, z)

	# Pass 1b: rasterize road discs directly (< 3 ms vs ~950 ms per-pixel is_road scan!).
	var found_road_circles: bool = false
	var exclusions: Array[Dictionary] = _world_gen.get_exclusion_circles()
	var prev_road_pos: Vector2 = Vector2.ZERO
	var has_prev_road: bool = false
	var prev_road_idx: int = -999
	for ex: Dictionary in exclusions:
		if str(ex.get("kind", "")) != "road":
			continue
		found_road_circles = true
		var rp: Vector3 = ex["pos"] as Vector3
		var rr: float = maxf(float(ex.get("radius", 8.0)) * 0.92, 6.0)
		var r_cur: Vector2 = Vector2(rp.x, rp.z)
		var id_parts: PackedStringArray = str(ex.get("id", "")).split("_")
		var seg_idx: int = int(id_parts[1]) if id_parts.size() >= 2 and id_parts[1].is_valid_int() else -1
		if has_prev_road and seg_idx == prev_road_idx and r_cur.distance_to(prev_road_pos) <= 24.0:
			_rasterize_road_capsule(roads, res, step_m, prev_road_pos, r_cur, rr)
		else:
			_rasterize_road_capsule(roads, res, step_m, r_cur, r_cur, rr)
		prev_road_pos = r_cur
		prev_road_idx = seg_idx
		has_prev_road = true

	if not found_road_circles:
		for iz_r: int in range(res):
			var zr: float = -WORLD_HALF_M + float(iz_r) * step_m
			var row_r: int = iz_r * res
			for ix_r: int in range(res):
				var xr: float = -WORLD_HALF_M + float(ix_r) * step_m
				if xr * xr + zr * zr < 980.0 * 980.0:
					roads[row_r + ix_r] = _world_gen.is_road(xr, zr)

	# Pass 2: shade, color by biome + caustic water + roads + contours + perimeter cliffs.
	var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
	var light_dir: Vector3 = Vector3(-0.62, 0.64, -0.45).normalized()
	var inv_2step: float = 1.0 / (2.0 * step_m)
	var spawn_p: Vector3 = _world_gen.get_spawn_pos()

	# Pre-collect boss pads for carved arena rings.
	var boss_pads: Array[Vector3] = []
	var boss_rads: Array[float] = []
	for bi: int in range(3):
		boss_pads.append(_world_gen.get_boss_altar_pos(bi))
		boss_rads.append(_world_gen.get_boss_altar_radius(bi))

	# Distinct Biome color stops (low -> mid -> high)
	var h_low: Color = Color(0.18, 0.36, 0.24)
	var h_mid: Color = Color(0.30, 0.56, 0.34)
	var h_hi: Color = Color(0.48, 0.66, 0.48)

	var m_low: Color = Color(0.09, 0.30, 0.35)
	var m_mid: Color = Color(0.16, 0.52, 0.49)
	var m_hi: Color = Color(0.36, 0.68, 0.62)

	# Biome 2: Frostbound Peaks (ridges #7298bc -> slopes #a8cce6 -> snowy peaks #e0f0fc)
	var g_low: Color = Color("7298bc")
	var g_mid: Color = Color("a8cce6")
	var g_hi: Color = Color("e0f0fc")

	var water_deep: Color = Color(0.07, 0.42, 0.52)
	var water_shallow: Color = Color(0.18, 0.78, 0.78)
	var water_foam: Color = Color(0.60, 0.98, 0.92)

	var road_col: Color = Color(0.80, 0.66, 0.46)
	var road_edge_col: Color = Color(0.30, 0.23, 0.16)

	for iz: int in range(res):
		var z: float = -WORLD_HALF_M + float(iz) * step_m
		var iz_u: int = maxi(iz - 1, 0)
		var iz_d: int = mini(iz + 1, res - 1)
		var row_off: int = iz * res
		for ix: int in range(res):
			var x: float = -WORLD_HALF_M + float(ix) * step_m
			var ix_l: int = maxi(ix - 1, 0)
			var ix_r: int = mini(ix + 1, res - 1)
			var idx: int = row_off + ix

			var h: float = heights[idx]
			var bx: float = wx_arr[idx]
			var by: float = wy_arr[idx]
			var bz: float = wz_arr[idx]
			var r_world: float = sqrt(x * x + z * z)

			# Finite-difference normal & NW hillshade
			var dhdx: float = (heights[row_off + ix_r] - heights[row_off + ix_l]) * inv_2step
			var dhdz: float = (heights[iz_d * res + ix] - heights[iz_u * res + ix]) * inv_2step
			var nrm: Vector3 = Vector3(-dhdx, 1.0, -dhdz).normalized()
			var slope: float = 1.0 - clampf(nrm.y, 0.0, 1.0)
			var shade: float = clampf(0.54 + nrm.dot(light_dir) * 0.64, 0.28, 1.24)

			# Biome elevation ramp
			var ht: float = clampf((h - 8.0) / 88.0, 0.0, 1.0)
			var c_h: Color = h_low.lerp(h_mid, clampf(ht * 1.9, 0.0, 1.0)) if ht < 0.52 else h_mid.lerp(h_hi, clampf((ht - 0.52) / 0.48, 0.0, 1.0))
			var c_m: Color = m_low.lerp(m_mid, clampf(ht * 1.9, 0.0, 1.0)) if ht < 0.52 else m_mid.lerp(m_hi, clampf((ht - 0.52) / 0.48, 0.0, 1.0))
			var c_g: Color = g_low.lerp(g_mid, clampf(ht * 1.75, 0.0, 1.0)) if ht < 0.55 else g_mid.lerp(g_hi, clampf((ht - 0.55) / 0.45, 0.0, 1.0))
			var col: Color = Color(
				c_h.r * bx + c_m.r * by + c_g.r * bz,
				c_h.g * bx + c_m.g * by + c_g.g * bz,
				c_h.b * bx + c_m.b * by + c_g.b * bz,
				1.0
			)

			# Gentle rock darkening on steep cliffs (glacial blue-slate in Frostbound Peaks)
			var cliff_col: Color = Color(0.24, 0.28, 0.34).lerp(Color(0.32, 0.44, 0.60), bz)
			col = col.lerp(cliff_col, clampf(slope * 2.1, 0.0, 0.58))

			# Apply hillshade before glowing water / road accents
			col = Color(
				clampf(col.r * shade, 0.0, 1.0),
				clampf(col.g * shade, 0.0, 1.0),
				clampf(col.b * shade, 0.0, 1.0),
				1.0
			)

			# Subtle topographic contours (every 14 m, stronger every 56 m)
			if r_world < WorldGen.WALL_START_R + 30.0:
				var c_minor: float = absf(fposmod(h, 14.0) - 7.0)
				if c_minor > 6.25:
					col = col.lerp(Color(0.06, 0.08, 0.11), 0.22)
				var c_major: float = absf(fposmod(h, 56.0) - 28.0)
				if c_major > 26.8:
					col = col.lerp(Color(0.05, 0.07, 0.10), 0.36)

			# Caustic water basins (Mycelial Depths) with subtle internal caustic glow
			if by > 0.35 and h < water_lvl:
				var depth: float = water_lvl - h
				var w_t: float = clampf(depth / 4.2, 0.0, 1.0)
				var wcol: Color = water_shallow.lerp(water_deep, w_t)
				var caustic: float = 0.5 + 0.5 * sin(x * 0.11 + z * 0.07) * cos(x * 0.06 - z * 0.13)
				wcol = wcol.lerp(Color(0.32, 0.90, 0.88), caustic * 0.28)
				if depth < 1.25:
					var shore_t: float = 1.0 - (depth / 1.25)
					wcol = wcol.lerp(water_foam, shore_t * 0.76)
				col = col.lerp(wcol, clampf((by - 0.30) * 3.0, 0.0, 0.96))

			# Spawn clearing stone plaza subtle tint
			var sdx: float = x - spawn_p.x
			var sdz: float = z - 0.0
			var sd: float = sqrt(sdx * sdx + sdz * sdz)
			if sd < 34.0:
				col = col.lerp(Color(0.54, 0.66, 0.72), (1.0 - clampf(sd / 34.0, 0.0, 1.0)) * 0.48)

			# Boss stone arenas subtle carved rings
			for bi: int in range(3):
				var bp: Vector3 = boss_pads[bi]
				var br: float = boss_rads[bi]
				var bdx: float = x - bp.x
				var bdz: float = z - bp.z
				var bd: float = sqrt(bdx * bdx + bdz * bdz)
				if bd < br + 6.0:
					var rim_k: float = 1.0 - clampf(absf(bd - br) / 8.0, 0.0, 1.0)
					var fill_k: float = (1.0 - clampf(bd / (br + 4.0), 0.0, 1.0)) * 0.28
					col = col.lerp(DEFAULT_BOSS_COLORS[bi].darkened(0.15), clampf(fill_k + rim_k * 0.55, 0.0, 0.72))

			# Smooth hand-inked dirt roads (fade softly out inside boss stone rims)
			var rw: float = roads[idx]
			if rw > 0.04:
				var boss_fade: float = 1.0
				for bi2: int in range(3):
					var bp2: Vector3 = boss_pads[bi2]
					var br2: float = boss_rads[bi2]
					var bd2: float = Vector2(x - bp2.x, z - bp2.z).length()
					if bd2 < br2 + 4.0:
						boss_fade *= clampf((bd2 - (br2 - 6.0)) / 10.0, 0.0, 1.0)
				rw *= boss_fade
				if rw > 0.04:
					if rw < 0.28:
						col = col.lerp(road_edge_col, clampf((rw - 0.04) / 0.24, 0.0, 0.55))
					else:
						col = col.lerp(road_col, clampf((rw - 0.12) / 0.52, 0.0, 0.88))

			# Perimeter abyssal rim cliffs & outer void fade
			if r_world > WorldGen.WALL_START_R:
				var rim_t: float = clampf((r_world - WorldGen.WALL_START_R) / (WorldGen.WALL_END_R - WorldGen.WALL_START_R), 0.0, 1.0)
				var rim_h_t: float = clampf((h - 140.0) / 160.0, 0.0, 1.0)
				var rim_col: Color = Color(0.15, 0.18, 0.26).lerp(Color(0.32, 0.36, 0.48), rim_h_t)
				rim_col = Color(
					clampf(rim_col.r * shade, 0.0, 1.0),
					clampf(rim_col.g * shade, 0.0, 1.0),
					clampf(rim_col.b * shade, 0.0, 1.0),
					1.0
				)
				col = col.lerp(rim_col, rim_t * 0.92)
				if r_world > 1165.0:
					var void_t: float = clampf((r_world - 1165.0) / 48.0, 0.0, 1.0)
					col = col.lerp(COL_VOID, void_t)

			# Guarantee pure dark void border texels so minimap clamping stays seamless
			if ix == 0 or iz == 0 or ix == res - 1 or iz == res - 1:
				col = COL_VOID

			img.set_pixel(ix, iz, col)

	img.generate_mipmaps()
	_map_img = img
	if _map_tex == null:
		_map_tex = ImageTexture.create_from_image(img)
	else:
		_map_tex.update(img)


static func _rasterize_road_capsule(
	roads: PackedFloat32Array,
	res: int,
	step_m: float,
	a: Vector2,
	b: Vector2,
	radius_m: float
) -> void:
	var min_x: float = minf(a.x, b.x) - radius_m
	var max_x: float = maxf(a.x, b.x) + radius_m
	var min_z: float = minf(a.y, b.y) - radius_m
	var max_z: float = maxf(a.y, b.y) + radius_m
	var ix0: int = clampi(int(floor((min_x + WORLD_HALF_M) / step_m)), 0, res - 1)
	var ix1: int = clampi(int(ceil((max_x + WORLD_HALF_M) / step_m)), 0, res - 1)
	var iz0: int = clampi(int(floor((min_z + WORLD_HALF_M) / step_m)), 0, res - 1)
	var iz1: int = clampi(int(ceil((max_z + WORLD_HALF_M) / step_m)), 0, res - 1)
	var ab: Vector2 = b - a
	var ab_len_sq: float = ab.length_squared()
	var r_sq: float = radius_m * radius_m
	var inner_r: float = radius_m * 0.45
	var feather: float = maxf(radius_m - inner_r, 0.001)
	for iz: int in range(iz0, iz1 + 1):
		var z: float = -WORLD_HALF_M + float(iz) * step_m
		var row_off: int = iz * res
		for ix: int in range(ix0, ix1 + 1):
			var x: float = -WORLD_HALF_M + float(ix) * step_m
			var t: float = 0.0
			if ab_len_sq > 0.0001:
				t = clampf(((x - a.x) * ab.x + (z - a.y) * ab.y) / ab_len_sq, 0.0, 1.0)
			var px: float = a.x + ab.x * t
			var pz: float = a.y + ab.y * t
			var dx: float = x - px
			var dz: float = z - pz
			var d_sq: float = dx * dx + dz * dz
			if d_sq >= r_sq:
				continue
			var w: float = 1.0
			if d_sq > inner_r * inner_r:
				var st: float = clampf((sqrt(d_sq) - inner_r) / feather, 0.0, 1.0)
				w = 1.0 - st * st * (3.0 - 2.0 * st)
			var idx: int = row_off + ix
			if w > roads[idx]:
				roads[idx] = w


# --- UI construction ---

func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	# Translucent abyssal scrim behind map frame
	var scrim: ColorRect = ColorRect.new()
	scrim.name = "Scrim"
	scrim.color = COL_SCRIM
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	# Outer cartography frame panel (centered via _update_responsive_margins)
	_frame_margin = MarginContainer.new()
	_frame_margin.name = "FrameMargin"
	_frame_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame_margin.add_theme_constant_override("margin_left", 210)
	_frame_margin.add_theme_constant_override("margin_right", 210)
	_frame_margin.add_theme_constant_override("margin_top", 28)
	_frame_margin.add_theme_constant_override("margin_bottom", 28)
	add_child(_frame_margin)

	var frame_panel: PanelContainer = PanelContainer.new()
	frame_panel.name = "MapFrame"
	frame_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame_panel.add_theme_stylebox_override("panel", _make_box(COL_PANEL_BG, COL_BORDER_GOLD, 2, 10, 12))
	_frame_margin.add_child(frame_panel)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 8)
	frame_panel.add_child(root_vb)

	# --- Header bar ---
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root_vb.add_child(header)

	var title_lbl: Label = Label.new()
	title_lbl.text = "ABYSSAL VALE  •  CONTINENT MAP"
	title_lbl.add_theme_font_size_override("font_size", 16)
	title_lbl.add_theme_color_override("font_color", COL_GOLD)
	title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	title_lbl.add_theme_constant_override("shadow_offset_y", 1)
	header.add_child(title_lbl)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_explored_label = _make_chip_label("Explored: 0%", COL_TEAL)
	header.add_child(_explored_label)

	_biome_label = _make_chip_label(BiomeMap.get_biome_name(0), BiomeMap.get_biome_tint(0))
	header.add_child(_biome_label)

	_coords_label = _make_chip_label("X: 0  Y: 18  Z: 8", COL_TEXT)
	header.add_child(_coords_label)

	# --- Body: Map canvas + Legend/Party side strip ---
	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root_vb.add_child(body)

	var canvas_frame: PanelContainer = PanelContainer.new()
	canvas_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_frame.add_theme_stylebox_override("panel", _make_box(COL_VOID, COL_BORDER, 2, 6, 2))
	body.add_child(canvas_frame)

	_map_canvas = _MapCanvas.new(self)
	_map_canvas.name = "MapCanvas"
	_map_canvas.custom_minimum_size = Vector2(360.0, 360.0)
	_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.clip_contents = true
	_map_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_map_canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	_map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas_frame.add_child(_map_canvas)

	# Right legend & party panel (wide enough for full biome & boss names + [SLAIN])
	var side_panel: PanelContainer = PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(268.0, 0.0)
	side_panel.add_theme_stylebox_override("panel", _make_box(COL_SUBPANEL_BG, COL_BORDER, 1, 6, 10))
	body.add_child(side_panel)

	var side_vb: VBoxContainer = VBoxContainer.new()
	side_vb.add_theme_constant_override("separation", 7)
	side_panel.add_child(side_vb)

	side_vb.add_child(_make_section_heading("BIOMES"))
	for b_id: int in range(3):
		side_vb.add_child(_make_swatch_row(BiomeMap.get_biome_tint(b_id), BiomeMap.get_biome_name(b_id)))
	side_vb.add_child(_make_swatch_row(Color(0.16, 0.74, 0.76), "Caustic Pools"))
	side_vb.add_child(_make_swatch_row(Color(0.76, 0.62, 0.44), "Ancient Roads"))

	side_vb.add_child(_make_separator())
	side_vb.add_child(_make_section_heading("BOSS ALTARS"))
	_boss_list = VBoxContainer.new()
	_boss_list.add_theme_constant_override("separation", 4)
	side_vb.add_child(_boss_list)

	side_vb.add_child(_make_separator())
	side_vb.add_child(_make_section_heading("LANDMARKS & PINS"))
	side_vb.add_child(_make_swatch_row(Color(0.62, 0.88, 0.96), "Standing Stones"))
	side_vb.add_child(_make_swatch_row(Color(0.96, 0.78, 0.34), "Bed Spawn"))
	side_vb.add_child(_make_swatch_row(Color(0.78, 0.74, 0.96), "Death Gravestone"))
	side_vb.add_child(_make_swatch_row(Color(0.70, 0.48, 1.0), "Waystone Portal"))
	side_vb.add_child(_make_swatch_row(Color(0.32, 0.94, 1.0), "Co-op Ping Beacon"))

	side_vb.add_child(_make_separator())
	side_vb.add_child(_make_section_heading("CO-OP PARTY"))
	_party_list = VBoxContainer.new()
	_party_list.add_theme_constant_override("separation", 3)
	side_vb.add_child(_party_list)

	var side_spacer: Control = Control.new()
	side_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_vb.add_child(side_spacer)

	_cursor_label = Label.new()
	_cursor_label.text = "Cursor: —"
	_cursor_label.add_theme_font_size_override("font_size", 11)
	_cursor_label.add_theme_color_override("font_color", COL_MUTED)
	side_vb.add_child(_cursor_label)

	var help_lbl: Label = Label.new()
	help_lbl.text = "Drag: Pan  •  Wheel: Zoom\n2xClick: Pin  •  RMB: Del Pin\nMMB / P: Ping Friends"
	help_lbl.add_theme_font_size_override("font_size", 11)
	help_lbl.add_theme_color_override("font_color", COL_MUTED)
	side_vb.add_child(help_lbl)

	# --- Bottom Toolbar (compact so all controls fit cleanly down to 960 px) ---
	var toolbar: HBoxContainer = HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 5)
	root_vb.add_child(toolbar)

	var pin_lbl: Label = Label.new()
	pin_lbl.text = "Pin:"
	pin_lbl.add_theme_font_size_override("font_size", 11)
	pin_lbl.add_theme_color_override("font_color", COL_MUTED)
	toolbar.add_child(pin_lbl)

	_pin_icon_buttons.clear()
	for icon_id: String in PIN_ICONS:
		var btn: Button = _make_button(str(PIN_LABELS.get(icon_id, icon_id.capitalize())), 11)
		var sw_col: Color = PIN_COLORS.get(icon_id, COL_GOLD) as Color
		btn.add_theme_color_override("font_color", sw_col.lightened(0.2))
		btn.pressed.connect(func() -> void: set_selected_pin_icon(icon_id))
		toolbar.add_child(btn)
		_pin_icon_buttons[icon_id] = btn
	_sync_pin_icon_buttons()

	_pin_label_edit = LineEdit.new()
	_pin_label_edit.placeholder_text = "Label..."
	_pin_label_edit.max_length = MAX_LABEL_LEN
	_pin_label_edit.custom_minimum_size = Vector2(118.0, 0.0)
	_pin_label_edit.add_theme_font_size_override("font_size", 11)
	_pin_label_edit.add_theme_stylebox_override("normal", _make_box(COL_SUBPANEL_BG, COL_BORDER, 1, 4, 4))
	toolbar.add_child(_pin_label_edit)

	_place_pin_btn = _make_button("+ Pin", 11)
	_place_pin_btn.toggle_mode = true
	_place_pin_btn.toggled.connect(func(pressed: bool) -> void:
		_place_pin_mode = pressed
		_sync_place_pin_button()
	)
	toolbar.add_child(_place_pin_btn)

	var ping_btn: Button = _make_button("Ping (P)", 11)
	ping_btn.add_theme_color_override("font_color", COL_TEAL)
	ping_btn.pressed.connect(func() -> void: request_ping_at(_local_pos, ""))
	toolbar.add_child(ping_btn)

	var tb_spacer: Control = Control.new()
	tb_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(tb_spacer)

	var center_btn: Button = _make_button("Center", 11)
	center_btn.pressed.connect(func() -> void: center_on_world_pos(_local_pos))
	toolbar.add_child(center_btn)

	var z_out_btn: Button = _make_button("-", 12)
	z_out_btn.custom_minimum_size = Vector2(26.0, 0.0)
	z_out_btn.pressed.connect(func() -> void: _zoom_around_center(_zoom / ZOOM_STEP))
	toolbar.add_child(z_out_btn)

	_zoom_label = Label.new()
	_zoom_label.text = "1.0×"
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_label.custom_minimum_size = Vector2(38.0, 0.0)
	_zoom_label.add_theme_font_size_override("font_size", 11)
	_zoom_label.add_theme_color_override("font_color", COL_TEXT)
	toolbar.add_child(_zoom_label)

	var z_in_btn: Button = _make_button("+", 12)
	z_in_btn.custom_minimum_size = Vector2(26.0, 0.0)
	z_in_btn.pressed.connect(func() -> void: _zoom_around_center(_zoom * ZOOM_STEP))
	toolbar.add_child(z_in_btn)

	var reset_btn: Button = _make_button("Reset", 11)
	reset_btn.pressed.connect(reset_view)
	toolbar.add_child(reset_btn)

	var close_btn: Button = _make_button("Close (M)", 11)
	close_btn.add_theme_color_override("font_color", COL_GOLD)
	close_btn.pressed.connect(func() -> void: set_map_open(false))
	toolbar.add_child(close_btn)


func _update_responsive_margins() -> void:
	if _frame_margin == null:
		return
	var area_w: float = size.x
	if area_w <= 0.0:
		var vp: Viewport = get_viewport()
		if vp != null:
			area_w = vp.get_visible_rect().size.x
	if area_w <= 0.0:
		area_w = 1600.0
	var target_w: float = minf(area_w - 64.0, 1180.0)
	var side_pad: int = maxi(32, int(floor((area_w - target_w) * 0.5)))
	_frame_margin.add_theme_constant_override("margin_left", side_pad)
	_frame_margin.add_theme_constant_override("margin_right", side_pad)
	_frame_margin.add_theme_constant_override("margin_top", 28)
	_frame_margin.add_theme_constant_override("margin_bottom", 28)


func _make_box(bg: Color, border: Color, border_w: int, radius: int, pad: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad)
	sb.content_margin_right = float(pad)
	sb.content_margin_top = float(pad)
	sb.content_margin_bottom = float(pad)
	return sb


func _make_button(label_text: String, font_size: int) -> Button:
	var b: Button = Button.new()
	b.text = label_text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_stylebox_override("normal", _make_box(Color(0.08, 0.11, 0.17, 0.96), COL_BORDER, 1, 4, 5))
	b.add_theme_stylebox_override("hover", _make_box(Color(0.13, 0.19, 0.27, 0.98), COL_GOLD, 1, 4, 5))
	b.add_theme_stylebox_override("pressed", _make_box(Color(0.18, 0.24, 0.34, 1.0), COL_GOLD, 1, 4, 5))
	return b


func _make_chip_label(text: String, color: Color) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", color)
	l.add_theme_stylebox_override("normal", _make_box(COL_SUBPANEL_BG, COL_BORDER, 1, 5, 5))
	return l


func _make_section_heading(text: String) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", COL_GOLD)
	return l


func _make_separator() -> ColorRect:
	var sep: ColorRect = ColorRect.new()
	sep.color = Color(COL_BORDER.r, COL_BORDER.g, COL_BORDER.b, 0.35)
	sep.custom_minimum_size = Vector2(0.0, 1.0)
	return sep


func _make_swatch_row(col: Color, label_text: String) -> HBoxContainer:
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var sw: ColorRect = ColorRect.new()
	sw.color = col
	sw.custom_minimum_size = Vector2(10.0, 10.0)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(sw)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", COL_TEXT)
	hb.add_child(lbl)
	return hb


func _sync_pin_icon_buttons() -> void:
	for icon_id_var: Variant in _pin_icon_buttons.keys():
		var icon_id: String = str(icon_id_var)
		var btn: Button = _pin_icon_buttons[icon_id_var] as Button
		if btn == null:
			continue
		var selected: bool = icon_id == _selected_pin_icon
		var border_col: Color = COL_GOLD if selected else COL_BORDER
		var bg_col: Color = Color(0.16, 0.21, 0.30, 1.0) if selected else Color(0.08, 0.11, 0.17, 0.96)
		btn.add_theme_stylebox_override("normal", _make_box(bg_col, border_col, 2 if selected else 1, 4, 5))


func _sync_place_pin_button() -> void:
	if _place_pin_btn == null:
		return
	_place_pin_btn.set_pressed_no_signal(_place_pin_mode)
	_place_pin_btn.text = "Click Map..." if _place_pin_mode else "+ Pin"
	var border_col: Color = COL_TEAL if _place_pin_mode else COL_BORDER
	var bg_col: Color = Color(0.10, 0.24, 0.28, 1.0) if _place_pin_mode else Color(0.08, 0.11, 0.17, 0.96)
	_place_pin_btn.add_theme_stylebox_override("normal", _make_box(bg_col, border_col, 2 if _place_pin_mode else 1, 4, 5))


func _update_zoom_label() -> void:
	if _zoom_label != null:
		_zoom_label.text = "%.1f×" % _zoom


func _update_explored_label() -> void:
	if _explored_label == null:
		return
	var pct: int = clampi(int(round(get_explored_ratio() * 100.0)), 0, 100)
	if pct != _last_explored_pct:
		_last_explored_pct = pct
		_explored_label.text = "Explored: %d%%" % pct


func _refresh_side_labels() -> void:
	_update_explored_label()
	if _coords_label != null:
		_coords_label.text = "X: %d  Y: %d  Z: %d" % [
			int(round(_local_pos.x)),
			int(round(_local_pos.y)),
			int(round(_local_pos.z)),
		]
	if _biome_label != null:
		var bid: int = _world_gen.sample_biome(_local_pos.x, _local_pos.z) if _world_gen != null else 0
		if bid != _last_biome_id:
			_last_biome_id = bid
			_biome_label.text = BiomeMap.get_biome_name(bid)
			_biome_label.add_theme_color_override("font_color", BiomeMap.get_biome_tint(bid).lightened(0.22))

	if _boss_list != null:
		var b_sig: String = ""
		for b: Dictionary in _boss_altars:
			b_sig += "%s:%s|" % [str(b.get("name", "")), "1" if bool(b.get("defeated", false)) else "0"]
		if b_sig != _last_boss_sig:
			_last_boss_sig = b_sig
			for c: Node in _boss_list.get_children():
				c.queue_free()
			for b: Dictionary in _boss_altars:
				var defeated: bool = bool(b.get("defeated", false))
				var bcol: Color = (b.get("color", COL_GOLD) as Color)
				if defeated:
					bcol = bcol.darkened(0.45)
				var btext: String = str(b.get("name", "Boss")) + ("  [SLAIN]" if defeated else "")
				_boss_list.add_child(_make_swatch_row(bcol, btext))

	if _party_list != null:
		var p_sig: String = "%s|" % _local_sender_name
		for p: Dictionary in _peers:
			p_sig += "%s:%s|" % [str(p.get("name", "")), "1" if bool(p.get("alive", true)) else "0"]
		if p_sig != _last_party_sig:
			_last_party_sig = p_sig
			for c: Node in _party_list.get_children():
				c.queue_free()
			_party_list.add_child(_make_swatch_row(_local_ping_color, "%s (You)" % _local_sender_name))
			for p: Dictionary in _peers:
				var alive: bool = bool(p.get("alive", true))
				var pcol: Color = p.get("color", COL_TEAL) as Color
				var label_str: String = str(p.get("name", "Ally"))
				if not alive:
					label_str += " [DEAD]"
					pcol = pcol.darkened(0.4)
				_party_list.add_child(_make_swatch_row(pcol, label_str))


func _zoom_around_center(new_zoom: float) -> void:
	_zoom = clampf(new_zoom, MIN_ZOOM, MAX_ZOOM)
	_pan_world = _clamp_pan_world(_pan_world, _zoom)
	_update_zoom_label()
	if _map_canvas != null:
		_map_canvas.queue_redraw()


func _clamp_pan_world(pan_xz: Vector2, zoom_val: float) -> Vector2:
	var half_span: float = WORLD_HALF_M / maxf(zoom_val, 1.0)
	var max_offset: float = maxf(WORLD_HALF_M - half_span, 0.0)
	return Vector2(
		clampf(pan_xz.x, -max_offset, max_offset),
		clampf(pan_xz.y, -max_offset, max_offset)
	)


func _handle_canvas_gui_input(event: InputEvent, canvas_size: Vector2) -> void:
	if canvas_size.x <= 4.0 or canvas_size.y <= 4.0:
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _dragging:
			var square_side: float = minf(canvas_size.x, canvas_size.y)
			var metres_per_px: float = (WORLD_SIZE_M / _zoom) / maxf(square_side, 1.0)
			var delta_px: Vector2 = mm.position - _drag_last_px
			_drag_last_px = mm.position
			_pan_world = _clamp_pan_world(_pan_world - delta_px * metres_per_px, _zoom)
			if _map_canvas != null:
				_map_canvas.queue_redraw()
		var hover_res: Dictionary = _screen_to_world(mm.position, canvas_size)
		_hover_world_valid = bool(hover_res["ok"])
		if _hover_world_valid:
			_hover_world = hover_res["pos"] as Vector3
			if _cursor_label != null:
				var bid: int = _world_gen.sample_biome(_hover_world.x, _hover_world.z) if _world_gen != null else 0
				_cursor_label.text = "Cursor: %d, %d (%s)" % [
					int(round(_hover_world.x)),
					int(round(_hover_world.z)),
					BiomeMap.get_biome_name(bid).replace("The ", ""),
				]
		elif _cursor_label != null:
			_cursor_label.text = "Cursor: —"
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at_screen_pos(mb.position, canvas_size, _zoom * ZOOM_STEP)
			_map_canvas.accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at_screen_pos(mb.position, canvas_size, _zoom / ZOOM_STEP)
			_map_canvas.accept_event()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
			var mid_res: Dictionary = _screen_to_world(mb.position, canvas_size)
			if bool(mid_res["ok"]):
				request_ping_at(mid_res["pos"] as Vector3, "")
			_map_canvas.accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var r_res: Dictionary = _screen_to_world(mb.position, canvas_size)
			if bool(r_res["ok"]):
				var square_side: float = minf(canvas_size.x, canvas_size.y)
				var metres_per_px: float = (WORLD_SIZE_M / _zoom) / maxf(square_side, 1.0)
				remove_nearest_pin(r_res["pos"] as Vector3, maxf(18.0 * metres_per_px, 28.0))
			_map_canvas.accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var l_res: Dictionary = _screen_to_world(mb.position, canvas_size)
				if mb.double_click and bool(l_res["ok"]):
					var custom_lbl: String = _pin_label_edit.text.strip_edges() if _pin_label_edit != null else ""
					add_custom_pin(l_res["pos"] as Vector3, _selected_pin_icon, custom_lbl)
					_map_canvas.accept_event()
					return
				if _place_pin_mode and bool(l_res["ok"]):
					var custom_lbl2: String = _pin_label_edit.text.strip_edges() if _pin_label_edit != null else ""
					add_custom_pin(l_res["pos"] as Vector3, _selected_pin_icon, custom_lbl2)
					_place_pin_mode = false
					_sync_place_pin_button()
					_map_canvas.accept_event()
					return
				_dragging = true
				_drag_last_px = mb.position
			else:
				_dragging = false


func _zoom_at_screen_pos(screen_pos: Vector2, canvas_size: Vector2, target_zoom: float) -> void:
	var before: Dictionary = _screen_to_world(screen_pos, canvas_size)
	_zoom = clampf(target_zoom, MIN_ZOOM, MAX_ZOOM)
	if bool(before["ok"]):
		var wp: Vector3 = before["pos"] as Vector3
		var view_rect: Rect2 = _get_map_draw_rect(canvas_size)
		var norm: Vector2 = (screen_pos - view_rect.position) / maxf(view_rect.size.x, 1.0) - Vector2(0.5, 0.5)
		var span: float = WORLD_SIZE_M / _zoom
		_pan_world = _clamp_pan_world(Vector2(wp.x, wp.z) - norm * span, _zoom)
	else:
		_pan_world = _clamp_pan_world(_pan_world, _zoom)
	_update_zoom_label()
	if _map_canvas != null:
		_map_canvas.queue_redraw()


func _get_map_draw_rect(canvas_size: Vector2) -> Rect2:
	var side: float = maxf(minf(canvas_size.x, canvas_size.y) - 12.0, 1.0)
	var pos: Vector2 = (canvas_size - Vector2(side, side)) * 0.5
	return Rect2(pos, Vector2(side, side))


func _get_view_uv_rect() -> Rect2:
	var uv_span: float = 1.0 / maxf(_zoom, 1.0)
	var center_uv: Vector2 = Vector2(
		(_pan_world.x + WORLD_HALF_M) / WORLD_SIZE_M,
		(_pan_world.y + WORLD_HALF_M) / WORLD_SIZE_M
	)
	var origin: Vector2 = center_uv - Vector2(uv_span * 0.5, uv_span * 0.5)
	origin.x = clampf(origin.x, 0.0, 1.0 - uv_span)
	origin.y = clampf(origin.y, 0.0, 1.0 - uv_span)
	return Rect2(origin, Vector2(uv_span, uv_span))


func _screen_to_world(screen_pos: Vector2, canvas_size: Vector2) -> Dictionary:
	var draw_rect: Rect2 = _get_map_draw_rect(canvas_size)
	if not draw_rect.has_point(screen_pos):
		return {"ok": false, "pos": Vector3.ZERO}
	var frac: Vector2 = (screen_pos - draw_rect.position) / draw_rect.size
	var uv_rect: Rect2 = _get_view_uv_rect()
	var uv: Vector2 = uv_rect.position + frac * uv_rect.size
	var wp: Vector3 = uv_to_world(uv)
	if _world_gen != null:
		wp.y = _world_gen.sample_height(wp.x, wp.z)
	return {"ok": true, "pos": wp}


func _world_to_screen(world_pos: Vector3, draw_rect: Rect2, uv_rect: Rect2) -> Vector2:
	var uv: Vector2 = world_to_uv(world_pos)
	var frac: Vector2 = (uv - uv_rect.position) / uv_rect.size
	return draw_rect.position + frac * draw_rect.size


# --- Normalization helpers ---

func _build_default_boss_altars() -> void:
	_boss_altars.clear()
	for bi: int in range(3):
		var pos: Vector3 = _world_gen.get_boss_altar_pos(bi) if _world_gen != null else Vector3(float(bi - 1) * 380.0, 24.0, -320.0 + float(bi) * 280.0)
		_boss_altars.append({
			"id": "boss_%d" % bi,
			"name": DEFAULT_BOSS_NAMES[bi],
			"pos": pos,
			"biome": bi,
			"color": DEFAULT_BOSS_COLORS[bi],
			"defeated": false,
		})


func _normalize_pin(d: Dictionary) -> Dictionary:
	var pos_res: Dictionary = _extract_pos(d.get("pos", null))
	if not bool(pos_res["ok"]):
		return {}
	var icon_raw: String = str(d.get("icon", d.get("kind", "campfire"))).strip_edges().to_lower()
	if not PIN_ICONS.has(icon_raw):
		icon_raw = "campfire"
	var label_str: String = str(d.get("label", PIN_LABELS.get(icon_raw, "Pin"))).strip_edges()
	if label_str.length() > MAX_LABEL_LEN:
		label_str = label_str.left(MAX_LABEL_LEN)
	var col: Color = _extract_color(d.get("color", null), PIN_COLORS.get(icon_raw, COL_GOLD) as Color)
	return {
		"id": str(d.get("id", "")),
		"pos": pos_res["pos"] as Vector3,
		"icon": icon_raw,
		"label": label_str,
		"color": col,
	}


static func _sanitize_vec3(v: Vector3, fallback: Vector3) -> Vector3:
	if is_finite(v.x) and is_finite(v.y) and is_finite(v.z):
		return v
	return fallback


static func _extract_pos(raw: Variant) -> Dictionary:
	if raw == null:
		return {"ok": false, "pos": Vector3.ZERO}
	if raw is Vector3:
		var v: Vector3 = raw as Vector3
		if is_finite(v.x) and is_finite(v.y) and is_finite(v.z):
			return {"ok": true, "pos": v}
		return {"ok": false, "pos": Vector3.ZERO}
	if raw is Array:
		var arr: Array = raw as Array
		if arr.size() >= 3:
			var x: float = float(arr[0])
			var y: float = float(arr[1])
			var z: float = float(arr[2])
			if is_finite(x) and is_finite(y) and is_finite(z):
				return {"ok": true, "pos": Vector3(x, y, z)}
		elif arr.size() == 2:
			var x2: float = float(arr[0])
			var z2: float = float(arr[1])
			if is_finite(x2) and is_finite(z2):
				return {"ok": true, "pos": Vector3(x2, 0.0, z2)}
		return {"ok": false, "pos": Vector3.ZERO}
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		if d.has("pos"):
			return _extract_pos(d["pos"])
		if d.has("x") and d.has("z"):
			var dx: float = float(d.get("x", 0.0))
			var dy: float = float(d.get("y", 0.0))
			var dz: float = float(d.get("z", 0.0))
			if is_finite(dx) and is_finite(dy) and is_finite(dz):
				return {"ok": true, "pos": Vector3(dx, dy, dz)}
	return {"ok": false, "pos": Vector3.ZERO}


static func _extract_color(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw as Color
	if raw is Array:
		var a: Array = raw as Array
		if a.size() >= 3:
			return Color(float(a[0]), float(a[1]), float(a[2]), float(a[3]) if a.size() >= 4 else 1.0)
	return fallback


static func _default_peer_color(peer_id: int) -> Color:
	var palette: Array[Color] = [
		Color(0.32, 0.72, 1.0, 1.0),
		Color(0.34, 0.88, 0.56, 1.0),
		Color(1.0, 0.62, 0.28, 1.0),
		Color(0.92, 0.42, 0.76, 1.0),
		Color(0.98, 0.86, 0.34, 1.0),
		Color(0.62, 0.52, 1.0, 1.0),
		Color(0.34, 0.94, 0.88, 1.0),
		Color(1.0, 0.42, 0.42, 1.0),
	]
	return palette[absi(peer_id) % palette.size()]


# --- Inner procedural map renderer ---

class _MapCanvas extends Control:
	var _owner_ui: WorldMapUi = null

	func _init(owner_ui: WorldMapUi) -> void:
		_owner_ui = owner_ui

	func _gui_input(event: InputEvent) -> void:
		if _owner_ui != null:
			_owner_ui._handle_canvas_gui_input(event, size)

	func _draw() -> void:
		if _owner_ui == null:
			return
		var draw_rect: Rect2 = _owner_ui._get_map_draw_rect(size)
		var uv_rect: Rect2 = _owner_ui._get_view_uv_rect()
		var font: Font = ThemeDB.fallback_font
		var t_anim: float = _owner_ui._anim_time

		# Void fill
		draw_rect(Rect2(Vector2.ZERO, size), WorldMapUi.COL_VOID)

		# 1. Baked continent heightfield
		if _owner_ui._map_tex != null:
			var src_rect: Rect2 = Rect2(
				uv_rect.position * float(WorldMapUi.MAP_TEX_RES),
				uv_rect.size * float(WorldMapUi.MAP_TEX_RES)
			)
			draw_texture_rect_region(_owner_ui._map_tex, draw_rect, src_rect, Color.WHITE)
		else:
			draw_rect(draw_rect, Color(0.08, 0.11, 0.16, 1.0))

		# 2. Subtle 400 m coordinate grid
		if _owner_ui.show_coord_grid:
			var grid_col: Color = Color(0.86, 0.92, 0.98, 0.085)
			for g: int in range(-800, 1200, 400):
				var gx: float = _owner_ui._world_to_screen(Vector3(float(g), 0.0, 0.0), draw_rect, uv_rect).x
				if gx > draw_rect.position.x and gx < draw_rect.end.x:
					draw_line(Vector2(gx, draw_rect.position.y), Vector2(gx, draw_rect.end.y), grid_col, 1.0)
				var gz: float = _owner_ui._world_to_screen(Vector3(0.0, 0.0, float(g)), draw_rect, uv_rect).y
				if gz > draw_rect.position.y and gz < draw_rect.end.y:
					draw_line(Vector2(draw_rect.position.x, gz), Vector2(draw_rect.end.x, gz), grid_col, 1.0)

		# 3. Fog-of-War overlay
		if _owner_ui.fog_enabled and _owner_ui._fog_tex != null:
			var fog_src: Rect2 = Rect2(
				uv_rect.position * float(WorldMapUi.FOG_TEX_RES),
				uv_rect.size * float(WorldMapUi.FOG_TEX_RES)
			)
			draw_texture_rect_region(_owner_ui._fog_tex, draw_rect, fog_src, Color.WHITE)

		# 4. Outer brass rim circle marking continent wall crest (~1180 m)
		var rim_center: Vector2 = _owner_ui._world_to_screen(Vector3.ZERO, draw_rect, uv_rect)
		var px_per_m: float = draw_rect.size.x / (WorldMapUi.WORLD_SIZE_M * uv_rect.size.x)
		draw_arc(rim_center, 1185.0 * px_per_m, 0.0, TAU, 96, Color(0.86, 0.68, 0.34, 0.34), 1.5, true)

		# 5. Standing Stones (spawn)
		var sp_pt: Vector2 = _owner_ui._world_to_screen(_owner_ui._spawn_pos, draw_rect, uv_rect)
		if draw_rect.has_point(sp_pt):
			_draw_standing_stones(sp_pt)
			_draw_pill_label(font, sp_pt + Vector2(0.0, 15.0), "Standing Stones", Color(0.76, 0.94, 1.0), 10)

		# 6. Boss Altars
		for b: Dictionary in _owner_ui._boss_altars:
			var bp: Vector2 = _owner_ui._world_to_screen(b["pos"] as Vector3, draw_rect, uv_rect)
			if not draw_rect.has_point(bp):
				continue
			var defeated: bool = bool(b.get("defeated", false))
			var bcol: Color = b.get("color", WorldMapUi.COL_GOLD) as Color
			_draw_boss_altar(bp, bcol, defeated)
			var blbl: String = str(b.get("name", "Boss Altar"))
			if defeated:
				blbl += " (Slain)"
			_draw_pill_label(font, bp + Vector2(0.0, 17.0), blbl, bcol.lightened(0.25) if not defeated else Color(0.68, 0.72, 0.78), 10)

		# 7. Waystone Portals
		for prt: Dictionary in _owner_ui._portals:
			var pp: Vector2 = _owner_ui._world_to_screen(prt["pos"] as Vector3, draw_rect, uv_rect)
			if not draw_rect.has_point(pp):
				continue
			var paired: bool = bool(prt.get("paired", true))
			_draw_portal_icon(pp, paired)
			_draw_pill_label(font, pp + Vector2(0.0, 13.0), str(prt.get("tag", "Portal")), Color(0.84, 0.70, 1.0) if paired else Color(0.68, 0.66, 0.74), 9)

		# 8. Bed Spawn
		if _owner_ui._bed_valid:
			var bed_pt: Vector2 = _owner_ui._world_to_screen(_owner_ui._bed_pos, draw_rect, uv_rect)
			if draw_rect.has_point(bed_pt):
				_draw_bed_icon(bed_pt)
				_draw_pill_label(font, bed_pt + Vector2(0.0, 13.0), "Bed", Color(0.98, 0.84, 0.44), 9)

		# 9. Death Gravestone (gentle pulse)
		if _owner_ui._grave_valid:
			var gr_pt: Vector2 = _owner_ui._world_to_screen(_owner_ui._grave_pos, draw_rect, uv_rect)
			if draw_rect.has_point(gr_pt):
				var pulse_g: float = 0.5 + 0.5 * sin(t_anim * 4.2)
				draw_arc(gr_pt, 10.0 + pulse_g * 5.0, 0.0, TAU, 24, Color(0.82, 0.76, 1.0, 0.60 - pulse_g * 0.40), 1.6, true)
				_draw_gravestone_icon(gr_pt)
				_draw_pill_label(font, gr_pt + Vector2(0.0, 14.0), "Gravestone", Color(0.88, 0.82, 1.0), 9)

		# 10. Custom Pins
		for pin: Dictionary in _owner_ui._pins:
			var pt: Vector2 = _owner_ui._world_to_screen(pin["pos"] as Vector3, draw_rect, uv_rect)
			if not draw_rect.has_point(pt):
				continue
			var icon_id: String = str(pin.get("icon", "campfire"))
			var pcol: Color = pin.get("color", WorldMapUi.COL_GOLD) as Color
			_draw_pin_icon(pt, icon_id, pcol)
			var plbl: String = str(pin.get("label", ""))
			if not plbl.is_empty():
				_draw_pill_label(font, pt + Vector2(0.0, 13.0), plbl, pcol.lightened(0.28), 9)

		# 11. Remote Co-op Players
		for peer: Dictionary in _owner_ui._peers:
			var ppt: Vector2 = _owner_ui._world_to_screen(peer["pos"] as Vector3, draw_rect, uv_rect)
			if not draw_rect.has_point(ppt):
				continue
			var peer_col: Color = peer.get("color", WorldMapUi.COL_TEAL) as Color
			var alive: bool = bool(peer.get("alive", true))
			var has_yaw: bool = bool(peer.get("has_yaw", false))
			var pyaw: float = float(peer.get("yaw", 0.0))
			if alive:
				draw_circle(ppt, 7.5, Color(0.02, 0.04, 0.07, 0.90))
				if has_yaw:
					var fwd: Vector2 = Vector2(-sin(pyaw), -cos(pyaw))
					var tip: Vector2 = ppt + fwd * 11.0
					var perp: Vector2 = Vector2(-fwd.y, fwd.x)
					draw_colored_polygon(PackedVector2Array([tip, ppt + fwd * 3.0 + perp * 4.5, ppt + fwd * 3.0 - perp * 4.5]), peer_col)
				draw_circle(ppt, 5.5, peer_col)
				draw_arc(ppt, 5.8, 0.0, TAU, 18, Color.WHITE, 1.3, true)
			else:
				_draw_pin_icon(ppt, "skull", Color(0.95, 0.36, 0.40))
			_draw_pill_label(font, ppt + Vector2(0.0, -14.0), str(peer.get("name", "Ally")), peer_col.lightened(0.25), 10)

		# 12. Local Player arrow
		var lpt: Vector2 = _owner_ui._world_to_screen(_owner_ui._local_pos, draw_rect, uv_rect)
		if draw_rect.has_point(lpt):
			_draw_player_arrow(lpt, _owner_ui._local_yaw, 10.5)

		# 13. Pulsing Co-op Pings
		for ping: Dictionary in _owner_ui._pings:
			var gpt: Vector2 = _owner_ui._world_to_screen(ping["pos"] as Vector3, draw_rect, uv_rect)
			if not draw_rect.has_point(gpt):
				continue
			var age: float = float(ping.get("age", 0.0))
			var dur: float = maxf(float(ping.get("duration", WorldMapUi.PING_DURATION_S)), 0.1)
			var life_k: float = clampf(1.0 - age / dur, 0.0, 1.0)
			var fade_k: float = clampf(life_k * 2.5, 0.0, 1.0)
			var pcol: Color = ping.get("color", WorldMapUi.COL_TEAL) as Color
			_draw_pulsing_ping(gpt, pcol, age, fade_k)
			var sender: String = str(ping.get("sender", "Friend"))
			var p_lbl: String = str(ping.get("label", ""))
			var full_lbl: String = sender if p_lbl.is_empty() else "%s: %s" % [sender, p_lbl]
			_draw_pill_label(font, gpt + Vector2(0.0, -20.0), full_lbl, pcol.lightened(0.32), 10, fade_k)

		# 14. Frame border around square map canvas
		draw_rect(draw_rect, WorldMapUi.COL_BORDER, false, 1.5)

		# 15. Compass Rose (top-right inside map rect)
		_draw_compass_rose(font, Vector2(draw_rect.end.x - 36.0, draw_rect.position.y + 38.0))

		# 16. Dynamic Scale Bar (bottom-left inside map rect)
		_draw_scale_bar(font, Vector2(draw_rect.position.x + 18.0, draw_rect.end.y - 24.0), px_per_m)

	func _draw_player_arrow(center: Vector2, yaw: float, radius: float) -> void:
		var ang: float = -yaw
		var pts_local: Array[Vector2] = [
			Vector2(0.0, -radius * 1.18),
			Vector2(radius * 0.78, radius * 0.90),
			Vector2(0.0, radius * 0.36),
			Vector2(-radius * 0.78, radius * 0.90),
		]
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in pts_local:
			pts.append(center + p.rotated(ang))
		draw_circle(center, radius * 1.25, Color(0.95, 0.80, 0.38, 0.22))
		draw_colored_polygon(pts, Color(0.98, 0.96, 0.90, 1.0))
		var closed_pts: PackedVector2Array = pts.duplicate()
		closed_pts.append(pts[0])
		draw_polyline(closed_pts, Color(0.04, 0.06, 0.10, 0.95), 2.0, true)

	func _draw_standing_stones(c: Vector2) -> void:
		draw_circle(c, 10.5, Color(0.04, 0.06, 0.10, 0.78))
		draw_arc(c, 9.0, 0.0, TAU, 20, Color(0.50, 0.86, 0.98, 0.92), 1.6, true)
		for k: int in range(3):
			var a: float = -PI * 0.5 + float(k) * (TAU / 3.0)
			var p: Vector2 = c + Vector2(cos(a), sin(a)) * 4.6
			draw_rect(Rect2(p - Vector2(1.8, 3.0), Vector2(3.6, 6.0)), Color(0.84, 0.95, 1.0, 0.95))

	func _draw_boss_altar(c: Vector2, col: Color, defeated: bool) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		var pts_in: PackedVector2Array = PackedVector2Array()
		for k: int in range(8):
			var a: float = float(k) * (TAU / 8.0) + PI * 0.125
			pts.append(c + Vector2(cos(a), sin(a)) * 11.5)
			pts_in.append(c + Vector2(cos(a), sin(a)) * 8.2)
		var ring_col: Color = col.darkened(0.45) if defeated else col
		draw_colored_polygon(pts, Color(0.03, 0.04, 0.07, 0.94))
		draw_colored_polygon(pts_in, Color(ring_col.r, ring_col.g, ring_col.b, 0.34 if defeated else 0.72))
		var poly: PackedVector2Array = pts.duplicate()
		poly.append(pts[0])
		draw_polyline(poly, ring_col, 2.0, true)
		if defeated:
			draw_line(c + Vector2(-4.5, -4.5), c + Vector2(4.5, 4.5), Color(0.86, 0.90, 0.94, 0.85), 1.8, true)
			draw_line(c + Vector2(4.5, -4.5), c + Vector2(-4.5, 4.5), Color(0.86, 0.90, 0.94, 0.85), 1.8, true)
		else:
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0.0, -5.0),
				c + Vector2(4.2, 0.0),
				c + Vector2(0.0, 5.0),
				c + Vector2(-4.2, 0.0),
			]), Color(1.0, 0.96, 0.86, 0.96))

	func _draw_portal_icon(c: Vector2, paired: bool) -> void:
		var col: Color = Color(0.72, 0.48, 1.0, 1.0) if paired else Color(0.55, 0.56, 0.65, 0.90)
		draw_circle(c, 8.2, Color(0.03, 0.04, 0.08, 0.86))
		draw_arc(c, 6.4, 0.2, PI * 1.15, 14, col, 2.0, true)
		draw_arc(c, 6.4, PI + 0.2, TAU + 0.15, 14, Color(0.30, 0.92, 1.0, 1.0) if paired else col, 2.0, true)
		draw_circle(c, 2.2, Color(0.95, 0.90, 1.0, 0.95) if paired else col)

	func _draw_bed_icon(c: Vector2) -> void:
		draw_circle(c, 8.0, Color(0.03, 0.04, 0.08, 0.88))
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0.0, -6.2),
			c + Vector2(6.2, -0.5),
			c + Vector2(-6.2, -0.5),
		]), Color(0.96, 0.78, 0.34, 1.0))
		draw_rect(Rect2(c + Vector2(-4.4, -0.5), Vector2(8.8, 5.5)), Color(0.84, 0.62, 0.26, 1.0))
		draw_rect(Rect2(c + Vector2(-1.5, 1.6), Vector2(3.0, 3.4)), Color(0.18, 0.14, 0.10, 1.0))

	func _draw_gravestone_icon(c: Vector2) -> void:
		draw_circle(c, 8.4, Color(0.04, 0.04, 0.09, 0.90))
		draw_rect(Rect2(c + Vector2(-4.5, -1.5), Vector2(9.0, 6.8)), Color(0.80, 0.78, 0.90, 1.0))
		draw_circle(c + Vector2(0.0, -1.5), 4.5, Color(0.80, 0.78, 0.90, 1.0))
		draw_line(c + Vector2(0.0, -3.5), c + Vector2(0.0, 2.8), Color(0.22, 0.18, 0.32, 1.0), 1.6)
		draw_line(c + Vector2(-2.6, -1.0), c + Vector2(2.6, -1.0), Color(0.22, 0.18, 0.32, 1.0), 1.6)

	func _draw_pin_icon(c: Vector2, icon_id: String, col: Color) -> void:
		draw_circle(c, 8.0, Color(0.03, 0.04, 0.08, 0.88))
		match icon_id:
			"campfire":
				draw_line(c + Vector2(-4.5, 4.0), c + Vector2(4.5, 2.0), Color(0.54, 0.34, 0.18), 2.0)
				draw_line(c + Vector2(-4.5, 2.0), c + Vector2(4.5, 4.0), Color(0.54, 0.34, 0.18), 2.0)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(0.0, -5.8),
					c + Vector2(4.0, 2.0),
					c + Vector2(-4.0, 2.0),
				]), col)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(0.0, -2.5),
					c + Vector2(2.0, 2.0),
					c + Vector2(-2.0, 2.0),
				]), Color(1.0, 0.94, 0.56))
			"skull":
				draw_circle(c + Vector2(0.0, -1.0), 4.2, col.lightened(0.35))
				draw_rect(Rect2(c + Vector2(-2.4, 1.8), Vector2(4.8, 3.0)), col.lightened(0.35))
				draw_circle(c + Vector2(-1.6, -0.8), 1.1, Color(0.08, 0.08, 0.12))
				draw_circle(c + Vector2(1.6, -0.8), 1.1, Color(0.08, 0.08, 0.12))
			"ore":
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(0.0, -5.8),
					c + Vector2(5.2, 0.0),
					c + Vector2(0.0, 5.8),
					c + Vector2(-5.2, 0.0),
				]), col)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(0.0, -5.8),
					c + Vector2(2.6, 0.0),
					c + Vector2(0.0, 5.8),
				]), col.lightened(0.36))
			"home":
				_draw_bed_icon(c)
			"portal":
				_draw_portal_icon(c, true)
			_:
				draw_circle(c, 5.0, col)

	func _draw_pulsing_ping(c: Vector2, col: Color, age: float, fade_k: float) -> void:
		for k: int in range(2):
			var phase: float = fposmod(age * 0.95 + float(k) * 0.5, 1.0)
			var r: float = 6.0 + phase * 32.0
			var a: float = (1.0 - phase) * 0.90 * fade_k
			draw_arc(c, r, 0.0, TAU, 32, Color(col.r, col.g, col.b, a), 2.4 - phase * 1.1, true)
		var diamond: PackedVector2Array = PackedVector2Array([
			c + Vector2(0.0, -6.5),
			c + Vector2(6.5, 0.0),
			c + Vector2(0.0, 6.5),
			c + Vector2(-6.5, 0.0),
		])
		draw_colored_polygon(diamond, Color(col.r, col.g, col.b, 0.95 * fade_k))
		draw_line(c + Vector2(-11.0, 0.0), c + Vector2(-7.0, 0.0), Color(col.r, col.g, col.b, fade_k), 1.8)
		draw_line(c + Vector2(7.0, 0.0), c + Vector2(11.0, 0.0), Color(col.r, col.g, col.b, fade_k), 1.8)
		draw_line(c + Vector2(0.0, -11.0), c + Vector2(0.0, -7.0), Color(col.r, col.g, col.b, fade_k), 1.8)
		draw_line(c + Vector2(0.0, 7.0), c + Vector2(0.0, 11.0), Color(col.r, col.g, col.b, fade_k), 1.8)

	func _draw_compass_rose(font: Font, c: Vector2) -> void:
		draw_circle(c, 22.0, Color(0.04, 0.06, 0.10, 0.80))
		draw_arc(c, 22.0, 0.0, TAU, 32, WorldMapUi.COL_BORDER_GOLD, 1.4, true)
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0.0, -15.0), c + Vector2(4.0, 0.0), c + Vector2(-4.0, 0.0),
		]), WorldMapUi.COL_GOLD)
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0.0, 15.0), c + Vector2(3.5, 0.0), c + Vector2(-3.5, 0.0),
		]), Color(0.55, 0.64, 0.74, 0.85))
		draw_line(c + Vector2(-14.0, 0.0), c + Vector2(14.0, 0.0), Color(0.55, 0.64, 0.74, 0.65), 1.2)
		if font != null:
			draw_string(font, c + Vector2(-4.0, -17.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, WorldMapUi.COL_GOLD)
			draw_string(font, c + Vector2(-3.5, 29.0), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, WorldMapUi.COL_MUTED)
			draw_string(font, c + Vector2(16.0, 4.0), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, WorldMapUi.COL_MUTED)
			draw_string(font, c + Vector2(-24.0, 4.0), "W", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, WorldMapUi.COL_MUTED)

	func _draw_scale_bar(font: Font, origin: Vector2, px_per_m: float) -> void:
		var candidates: Array[float] = [50.0, 100.0, 200.0, 400.0]
		var chosen_m: float = 200.0
		for cm: float in candidates:
			if cm * px_per_m >= 52.0:
				chosen_m = cm
				break
		var bar_px: float = chosen_m * px_per_m
		draw_rect(Rect2(origin - Vector2(6.0, 18.0), Vector2(bar_px + 12.0, 28.0)), Color(0.03, 0.05, 0.09, 0.76))
		draw_line(origin, origin + Vector2(bar_px, 0.0), WorldMapUi.COL_TEXT, 2.0)
		draw_line(origin + Vector2(0.0, -4.0), origin + Vector2(0.0, 4.0), WorldMapUi.COL_TEXT, 2.0)
		draw_line(origin + Vector2(bar_px, -4.0), origin + Vector2(bar_px, 4.0), WorldMapUi.COL_TEXT, 2.0)
		if font != null:
			draw_string(font, origin + Vector2(2.0, -5.0), "%d m" % int(chosen_m), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, WorldMapUi.COL_GOLD)

	func _draw_pill_label(font: Font, center: Vector2, text: String, col: Color, font_size: int, alpha: float = 1.0) -> void:
		if font == null or text.is_empty():
			return
		var str_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var pill_size: Vector2 = Vector2(str_size.x + 8.0, float(font_size) + 4.0)
		var pill_pos: Vector2 = center - pill_size * 0.5
		draw_rect(Rect2(pill_pos, pill_size), Color(0.025, 0.035, 0.06, 0.78 * alpha))
		var baseline: Vector2 = Vector2(pill_pos.x + 4.0, pill_pos.y + float(font_size) + 1.0)
		draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(col.r, col.g, col.b, alpha))
