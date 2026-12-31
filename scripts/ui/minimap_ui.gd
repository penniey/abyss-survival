class_name MinimapUi
extends Control

## Circular 176x176 top-right corner radar sharing WorldMapUi's baked continent
## heightfield and Fog-of-War textures (zero duplicate baking, zero shaders).
## Renders player arrow, nearby friend dots & off-radar indicators, pulsing ping
## arrows, landmarks, biome label, and live X / Y / Z coordinates.

signal map_open_requested()

const _WorldMapUiScript := preload("res://scripts/ui/world_map_ui.gd")

const RADAR_SIZE_PX: float = 176.0
const RADAR_RADIUS_PX: float = 84.0
const DISC_SEGMENTS: int = 64
const DEFAULT_VIEW_RADIUS_M: float = 165.0
const MIN_VIEW_RADIUS_M: float = 65.0
const MAX_VIEW_RADIUS_M: float = 480.0
const PING_DURATION_S: float = 8.0

const COL_BG: Color = Color(0.032, 0.042, 0.072, 0.96)
const COL_PILL_BG: Color = Color(0.045, 0.064, 0.102, 0.88)
const COL_BORDER: Color = Color(0.30, 0.43, 0.56, 0.92)
const COL_BORDER_GOLD: Color = Color(0.88, 0.70, 0.34, 0.92)
const COL_GOLD: Color = Color(0.95, 0.78, 0.40, 1.0)
const COL_TEXT: Color = Color(0.92, 0.95, 0.98, 1.0)
const COL_TEAL: Color = Color(0.30, 0.86, 0.86, 1.0)

@export var view_radius_m: float = DEFAULT_VIEW_RADIUS_M
@export var rotate_with_player: bool = false
@export var fog_enabled: bool = true
@export var auto_anchor_top_right: bool = true

var _world_map: _WorldMapUiScript = null
var _world_gen: WorldGen = null
var _map_tex: Texture2D = null
var _fog_tex: Texture2D = null

var _local_pos: Vector3 = Vector3.ZERO
var _local_yaw: float = 0.0
var _biome_id: int = 0
var _peers: Array[Dictionary] = []
var _pings: Array[Dictionary] = []
var _extra_markers: Array[Dictionary] = []
var _use_local_peers: bool = false
var _use_local_pings: bool = false
var _anim_time: float = 0.0

var _ui_built: bool = false
var _radar_canvas: _RadarCanvas = null
var _info_panel: PanelContainer = null
var _biome_label: Label = null
var _coords_label: Label = null
var _last_biome_id: int = -1
var _last_coords_sig: String = ""


func _ready() -> void:
	_ensure_ui_built()
	custom_minimum_size = Vector2(RADAR_SIZE_PX, RADAR_SIZE_PX + 46.0)
	if auto_anchor_top_right:
		anchor_left = 1.0
		anchor_right = 1.0
		anchor_top = 0.0
		anchor_bottom = 0.0
		offset_left = -(RADAR_SIZE_PX + 16.0)
		offset_right = -16.0
		offset_top = 16.0
		offset_bottom = 16.0 + RADAR_SIZE_PX + 46.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_anim_time += delta
	if not visible:
		return
	if _world_map != null:
		# Refresh shared texture handles if WorldMapUi was re-setup after minimap.
		_map_tex = _world_map.get_map_texture()
		_fog_tex = _world_map.get_fog_texture()
		_world_gen = _world_map.get_world_gen()
	if _radar_canvas != null:
		_radar_canvas.queue_redraw()


## Links MinimapUi directly to a WorldMapUi so textures, Fog-of-War, markers, and pings are shared.
func setup(world_map: _WorldMapUiScript) -> void:
	_ensure_ui_built()
	_world_map = world_map
	if _world_map != null:
		_world_gen = _world_map.get_world_gen()
		_map_tex = _world_map.get_map_texture()
		_fog_tex = _world_map.get_fog_texture()
		sync_from_world_map()
	else:
		_world_gen = null
		_map_tex = null
		_fog_tex = null
	if _radar_canvas != null:
		_radar_canvas.queue_redraw()


## Alternative manual texture binding when not linking a full WorldMapUi node.
func set_shared_textures(
	map_tex: Texture2D,
	fog_tex: Texture2D = null,
	world_gen: WorldGen = null
) -> void:
	_ensure_ui_built()
	_map_tex = map_tex
	_fog_tex = fog_tex
	if world_gen != null:
		_world_gen = world_gen
	if _radar_canvas != null:
		_radar_canvas.queue_redraw()


func set_view_radius_m(radius_m: float) -> void:
	if is_finite(radius_m):
		view_radius_m = clampf(radius_m, MIN_VIEW_RADIUS_M, MAX_VIEW_RADIUS_M)
		if _radar_canvas != null:
			_radar_canvas.queue_redraw()


func set_rotate_with_player(enabled: bool) -> void:
	rotate_with_player = enabled
	if _radar_canvas != null:
		_radar_canvas.queue_redraw()


## Pulls latest player position, yaw, peers, pings, and biome straight from the linked WorldMapUi.
func sync_from_world_map() -> void:
	if _world_map == null:
		return
	_world_gen = _world_map.get_world_gen()
	_map_tex = _world_map.get_map_texture()
	_fog_tex = _world_map.get_fog_texture()
	_local_pos = _world_map.get_local_pos()
	_local_yaw = _world_map.get_local_yaw()
	_use_local_peers = false
	_use_local_pings = false
	_update_biome_and_coords(-1)
	if _radar_canvas != null:
		_radar_canvas.queue_redraw()


## Updates radar state explicitly; peers & pings default to WorldMapUi's live arrays when omitted.
func update_state(
	local_pos: Vector3,
	local_yaw: float,
	peers: Array = [],
	pings: Array = [],
	biome_id: int = -1,
	extra_markers: Array = []
) -> void:
	_ensure_ui_built()
	if is_finite(local_pos.x) and is_finite(local_pos.y) and is_finite(local_pos.z):
		_local_pos = local_pos
	_local_yaw = local_yaw if is_finite(local_yaw) else 0.0

	if _world_map != null:
		_map_tex = _world_map.get_map_texture()
		_fog_tex = _world_map.get_fog_texture()
		_world_gen = _world_map.get_world_gen()

	_use_local_peers = not peers.is_empty()
	if _use_local_peers:
		_peers.clear()
		for entry: Variant in peers:
			if entry is Dictionary:
				_peers.append((entry as Dictionary).duplicate())

	_use_local_pings = not pings.is_empty()
	if _use_local_pings:
		_pings.clear()
		for entry: Variant in pings:
			if entry is Dictionary:
				_pings.append((entry as Dictionary).duplicate())

	_extra_markers.clear()
	for entry: Variant in extra_markers:
		if entry is Dictionary:
			_extra_markers.append((entry as Dictionary).duplicate())

	_update_biome_and_coords(biome_id)
	if _radar_canvas != null:
		_radar_canvas.queue_redraw()


func get_radar_size() -> Vector2:
	return Vector2(RADAR_SIZE_PX, RADAR_SIZE_PX)


func get_last_biome_id() -> int:
	return _biome_id


func _get_effective_peers() -> Array[Dictionary]:
	if _use_local_peers:
		return _peers
	if _world_map != null:
		return _world_map.get_peers()
	return _peers


func _get_effective_pings() -> Array[Dictionary]:
	if _use_local_pings:
		return _pings
	if _world_map != null:
		return _world_map.get_active_pings()
	return _pings


func _update_biome_and_coords(explicit_biome_id: int) -> void:
	if explicit_biome_id >= 0:
		_biome_id = explicit_biome_id
	elif _world_gen != null:
		_biome_id = _world_gen.sample_biome(_local_pos.x, _local_pos.z)
	else:
		_biome_id = 0

	if _biome_label != null and _biome_id != _last_biome_id:
		_last_biome_id = _biome_id
		var bname: String = BiomeMap.get_biome_name(_biome_id).replace("The ", "")
		_biome_label.text = bname
		_biome_label.add_theme_color_override("font_color", BiomeMap.get_biome_tint(_biome_id).lightened(0.28))

	if _coords_label != null:
		var sig: String = "X:%d  Y:%d  Z:%d" % [
			int(round(_local_pos.x)),
			int(round(_local_pos.y)),
			int(round(_local_pos.z)),
		]
		if sig != _last_coords_sig:
			_last_coords_sig = sig
			_coords_label.text = sig


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	var vb: VBoxContainer = VBoxContainer.new()
	vb.name = "MinimapStack"
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vb)

	_radar_canvas = _RadarCanvas.new(self)
	_radar_canvas.name = "RadarCanvas"
	_radar_canvas.custom_minimum_size = Vector2(RADAR_SIZE_PX, RADAR_SIZE_PX)
	_radar_canvas.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_radar_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_radar_canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	_radar_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	vb.add_child(_radar_canvas)

	_info_panel = PanelContainer.new()
	_info_panel.name = "InfoPill"
	_info_panel.custom_minimum_size = Vector2(RADAR_SIZE_PX, 40.0)
	_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = COL_PILL_BG
	sb.border_color = COL_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	_info_panel.add_theme_stylebox_override("panel", sb)
	vb.add_child(_info_panel)

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.add_theme_constant_override("separation", 0)
	info_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.add_child(info_vb)

	_biome_label = Label.new()
	_biome_label.text = "Forest Dungeon Ruins"
	_biome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_biome_label.add_theme_font_size_override("font_size", 11)
	_biome_label.add_theme_color_override("font_color", BiomeMap.get_biome_tint(0).lightened(0.28))
	_biome_label.clip_text = true
	info_vb.add_child(_biome_label)

	_coords_label = Label.new()
	_coords_label.text = "X:0  Y:18  Z:8"
	_coords_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coords_label.add_theme_font_size_override("font_size", 10)
	_coords_label.add_theme_color_override("font_color", COL_TEXT)
	info_vb.add_child(_coords_label)


class _RadarCanvas extends Control:
	var _owner_ui: MinimapUi = null

	func _init(owner_ui: MinimapUi) -> void:
		_owner_ui = owner_ui

	func _gui_input(event: InputEvent) -> void:
		if _owner_ui == null:
			return
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				_owner_ui.map_open_requested.emit()
				accept_event()

	func _draw() -> void:
		if _owner_ui == null:
			return
		var center: Vector2 = size * 0.5
		var rad: float = minf(minf(size.x, size.y) * 0.5 - 4.0, MinimapUi.RADAR_RADIUS_PX)
		if rad <= 8.0:
			return

		var view_r: float = maxf(_owner_ui.view_radius_m, 1.0)
		var yaw: float = _owner_ui._local_yaw
		var rot_with_player: bool = _owner_ui.rotate_with_player
		var world_size: float = _WorldMapUiScript.WORLD_SIZE_M
		var world_half: float = _WorldMapUiScript.WORLD_HALF_M
		var center_uv: Vector2 = Vector2(
			(_owner_ui._local_pos.x + world_half) / world_size,
			(_owner_ui._local_pos.z + world_half) / world_size
		)
		var uv_rad: float = view_r / world_size

		# Outer soft drop shadow & disc backdrop
		draw_circle(center + Vector2(0.0, 2.0), rad + 3.0, Color(0.0, 0.0, 0.0, 0.45))
		draw_circle(center, rad + 1.0, MinimapUi.COL_BG)

		# Build circular fan vertices + rotated UVs (zero shaders, rock-solid clipping!)
		var pts: PackedVector2Array = PackedVector2Array()
		var cols: PackedColorArray = PackedColorArray()
		var uvs: PackedVector2Array = PackedVector2Array()
		for i: int in range(MinimapUi.DISC_SEGMENTS):
			var a: float = float(i) * (TAU / float(MinimapUi.DISC_SEGMENTS))
			var dir: Vector2 = Vector2(cos(a), sin(a))
			pts.append(center + dir * rad)
			cols.append(Color.WHITE)
			var uv_dir: Vector2 = dir.rotated(-yaw) if rot_with_player else dir
			uvs.append(center_uv + uv_dir * uv_rad)

		if _owner_ui._map_tex != null:
			draw_polygon(pts, cols, uvs, _owner_ui._map_tex)
		if _owner_ui.fog_enabled and _owner_ui._fog_tex != null:
			draw_polygon(pts, cols, uvs, _owner_ui._fog_tex)

		# Subtle radar range rings & hairlines
		draw_arc(center, rad * 0.5, 0.0, TAU, 48, Color(0.86, 0.94, 1.0, 0.12), 1.0, true)
		draw_line(center + Vector2(-rad, 0.0), center + Vector2(rad, 0.0), Color(0.86, 0.94, 1.0, 0.08), 1.0)
		draw_line(center + Vector2(0.0, -rad), center + Vector2(0.0, rad), Color(0.86, 0.94, 1.0, 0.08), 1.0)

		var px_per_m: float = rad / view_r

		# Linked WorldMapUi static/world markers (standing stones, bosses, portals, bed, gravestone, pins)
		var wm: _WorldMapUiScript = _owner_ui._world_map
		if wm != null:
			_draw_optional_marker(center, rad, px_per_m, yaw, rot_with_player, wm.get_spawn_pos(), Color(0.62, 0.90, 1.0), 3.5, false)
			for b: Dictionary in wm.get_boss_altars():
				var bp: Vector3 = b.get("pos", Vector3.ZERO) as Vector3
				var bcol: Color = b.get("color", MinimapUi.COL_GOLD) as Color
				if bool(b.get("defeated", false)):
					bcol = bcol.darkened(0.45)
				_draw_optional_marker(center, rad, px_per_m, yaw, rot_with_player, bp, bcol, 5.0, false)
			for prt: Dictionary in wm.get_portals():
				var pp: Vector3 = prt.get("pos", Vector3.ZERO) as Vector3
				var p_col: Color = Color(0.72, 0.48, 1.0) if bool(prt.get("paired", true)) else Color(0.58, 0.58, 0.66)
				_draw_optional_marker(center, rad, px_per_m, yaw, rot_with_player, pp, p_col, 4.0, false)
			if wm.has_bed_spawn():
				_draw_optional_marker(center, rad, px_per_m, yaw, rot_with_player, wm.get_bed_pos(), Color(0.96, 0.78, 0.34), 4.0, false)
			if wm.has_gravestone():
				_draw_optional_marker(center, rad, px_per_m, yaw, rot_with_player, wm.get_gravestone_pos(), Color(0.84, 0.78, 1.0), 4.5, true)
			for pin: Dictionary in wm.get_custom_pins():
				var pin_p: Vector3 = pin.get("pos", Vector3.ZERO) as Vector3
				var pin_c: Color = pin.get("color", MinimapUi.COL_GOLD) as Color
				_draw_optional_marker(center, rad, px_per_m, yaw, rot_with_player, pin_p, pin_c, 3.2, false)

		for em: Dictionary in _owner_ui._extra_markers:
			var em_res: Dictionary = _WorldMapUiScript._extract_pos(em.get("pos", null))
			if bool(em_res["ok"]):
				var em_col: Color = _WorldMapUiScript._extract_color(em.get("color", null), MinimapUi.COL_GOLD)
				_draw_optional_marker(center, rad, px_per_m, yaw, rot_with_player, em_res["pos"] as Vector3, em_col, 3.6, bool(em.get("clamp", false)))

		# Nearby Co-op Friend dots (clamped to rim chevron when out of radar range)
		for peer: Dictionary in _owner_ui._get_effective_peers():
			var pr_res: Dictionary = _WorldMapUiScript._extract_pos(peer.get("pos", null))
			if not bool(pr_res["ok"]):
				continue
			var ppos: Vector3 = pr_res["pos"] as Vector3
			var pcol: Color = _WorldMapUiScript._extract_color(peer.get("color", peer.get("dye", null)), MinimapUi.COL_TEAL)
			var alive: bool = bool(peer.get("alive", true))
			var off: Vector2 = _world_offset_to_radar(ppos, px_per_m, yaw, rot_with_player)
			if off.length() <= rad - 6.0:
				var pt: Vector2 = center + off
				draw_circle(pt, 5.2, Color(0.02, 0.04, 0.07, 0.92))
				draw_circle(pt, 3.8, pcol if alive else Color(0.95, 0.34, 0.38))
				draw_arc(pt, 4.0, 0.0, TAU, 14, Color.WHITE, 1.0, true)
			else:
				var rim_dir: Vector2 = off.normalized()
				_draw_edge_chevron(center + rim_dir * (rad - 6.0), rim_dir, pcol if alive else Color(0.95, 0.34, 0.38), 5.5)

		# Active Co-op Pings (ring inside radar; pulsing directional arrow on rim if outside)
		for ping: Dictionary in _owner_ui._get_effective_pings():
			var pg_res: Dictionary = _WorldMapUiScript._extract_pos(ping.get("pos", null))
			if not bool(pg_res["ok"]):
				continue
			var p_pos: Vector3 = pg_res["pos"] as Vector3
			var p_col: Color = _WorldMapUiScript._extract_color(ping.get("color", null), MinimapUi.COL_TEAL)
			var age: float = float(ping.get("age", _owner_ui._anim_time))
			var dur: float = maxf(float(ping.get("duration", MinimapUi.PING_DURATION_S)), 0.1)
			var fade_k: float = clampf((1.0 - age / dur) * 2.5, 0.0, 1.0)
			var off_p: Vector2 = _world_offset_to_radar(p_pos, px_per_m, yaw, rot_with_player)
			var phase: float = fposmod(age * 1.15, 1.0)
			if off_p.length() <= rad - 6.0:
				var ppt: Vector2 = center + off_p
				draw_arc(ppt, 4.0 + phase * 14.0, 0.0, TAU, 20, Color(p_col.r, p_col.g, p_col.b, (1.0 - phase) * 0.92 * fade_k), 1.8, true)
				draw_circle(ppt, 3.2, Color(p_col.r, p_col.g, p_col.b, fade_k))
			else:
				var rim_d: Vector2 = off_p.normalized()
				var tip_pos: Vector2 = center + rim_d * (rad - 3.0 + sin(age * 9.0) * 1.8)
				_draw_edge_chevron(tip_pos, rim_d, Color(p_col.r, p_col.g, p_col.b, fade_k), 7.8)

		# Outer brass/slate bezel rings
		draw_arc(center, rad + 1.5, 0.0, TAU, 64, MinimapUi.COL_BORDER, 2.2, true)
		draw_arc(center, rad - 0.5, 0.0, TAU, 64, Color(MinimapUi.COL_BORDER_GOLD.r, MinimapUi.COL_BORDER_GOLD.g, MinimapUi.COL_BORDER_GOLD.b, 0.72), 1.2, true)

		# Cardinal N pill on rim
		var n_dir: Vector2 = Vector2(0.0, -1.0).rotated(yaw) if rot_with_player else Vector2(0.0, -1.0)
		var n_pt: Vector2 = center + n_dir * (rad - 1.0)
		draw_circle(n_pt, 7.2, Color(0.04, 0.06, 0.10, 0.94))
		draw_arc(n_pt, 7.2, 0.0, TAU, 16, MinimapUi.COL_BORDER_GOLD, 1.2, true)
		var font: Font = ThemeDB.fallback_font
		if font != null:
			draw_string(font, n_pt + Vector2(-3.8, 3.8), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, MinimapUi.COL_GOLD)

		# Centered Player Arrow
		var arrow_ang: float = 0.0 if rot_with_player else -yaw
		var local_pts: Array[Vector2] = [
			Vector2(0.0, -8.5),
			Vector2(5.8, 6.2),
			Vector2(0.0, 2.2),
			Vector2(-5.8, 6.2),
		]
		var arrow_pts: PackedVector2Array = PackedVector2Array()
		for lp: Vector2 in local_pts:
			arrow_pts.append(center + lp.rotated(arrow_ang))
		draw_colored_polygon(arrow_pts, Color(0.98, 0.96, 0.90, 1.0))
		var arrow_outline: PackedVector2Array = arrow_pts.duplicate()
		arrow_outline.append(arrow_pts[0])
		draw_polyline(arrow_outline, Color(0.04, 0.06, 0.10, 0.95), 1.6, true)

	func _world_offset_to_radar(world_pos: Vector3, px_per_m: float, yaw: float, rot_with_player: bool) -> Vector2:
		var delta_xz: Vector2 = Vector2(
			world_pos.x - _owner_ui._local_pos.x,
			world_pos.z - _owner_ui._local_pos.z
		) * px_per_m
		return delta_xz.rotated(yaw) if rot_with_player else delta_xz

	func _draw_optional_marker(
		center: Vector2,
		rad: float,
		px_per_m: float,
		yaw: float,
		rot_with_player: bool,
		world_pos: Vector3,
		col: Color,
		size_px: float,
		clamp_to_rim: bool
	) -> void:
		var off: Vector2 = _world_offset_to_radar(world_pos, px_per_m, yaw, rot_with_player)
		if off.length() <= rad - 6.0:
			var pt: Vector2 = center + off
			draw_circle(pt, size_px + 1.2, Color(0.03, 0.04, 0.08, 0.86))
			draw_circle(pt, size_px, col)
		elif clamp_to_rim:
			var rim_dir: Vector2 = off.normalized()
			_draw_edge_chevron(center + rim_dir * (rad - 6.0), rim_dir, col, 4.8)

	func _draw_edge_chevron(tip: Vector2, dir: Vector2, col: Color, sz: float) -> void:
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var pts: PackedVector2Array = PackedVector2Array([
			tip,
			tip - dir * sz * 1.15 + perp * sz * 0.72,
			tip - dir * sz * 0.72,
			tip - dir * sz * 1.15 - perp * sz * 0.72,
		])
		draw_colored_polygon(pts, col)
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, Color(0.03, 0.04, 0.08, 0.92), 1.4, true)
