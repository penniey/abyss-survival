class_name CombatVFX
extends RefCounted

## Two-layer anime combat VFX suite for Abyssal Vale (Godot 4.8 Forward+, ACES-safe).
## Pairs dark hue-anchored blend_mix ink backings (render_priority = -1) beneath vivid
## blend_add energy passes (render_priority = 0). Uses SlimeMat for physical gather debris,
## zero StandardMaterial3D, zero black outlines, and is 100% headless-safe.

const _SH_SLASH_INK: Shader = preload("res://shaders/slash_arc_ink.gdshader")
const _SH_SLASH_ADD: Shader = preload("res://shaders/slash_arc.gdshader")
const _SH_PARRY_INK: Shader = preload("res://shaders/vfx_parry_burst_ink.gdshader")
const _SH_PARRY_ADD: Shader = preload("res://shaders/vfx_parry_burst.gdshader")
const _SH_DODGE_INK: Shader = preload("res://shaders/vfx_dodge_3d_ink.gdshader")
const _SH_DODGE_ADD: Shader = preload("res://shaders/vfx_dodge_3d_add.gdshader")
const _SH_TRAIL_INK: Shader = preload("res://shaders/vfx_weapon_trail_ink.gdshader")
const _SH_TRAIL_ADD: Shader = preload("res://shaders/vfx_weapon_trail_add.gdshader")

const MAX_ACTIVE_DODGE_VFX: int = 8

const _SPARK_ADD_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 spark_color : source_color = vec4(1.0, 0.85, 0.45, 1.0);
uniform float intensity : hint_range(0.0, 1.35) = 1.26;
uniform float alpha_val : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	float tip_fade = sin(clamp(UV.y, 0.0, 1.0) * 3.14159265);
	ALBEDO = spark_color.rgb * intensity * (0.65 + 0.35 * tip_fade);
	ALPHA = clamp(alpha_val * (0.45 + 0.55 * tip_fade), 0.0, 1.0);
}
"""

const _SPARK_INK_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 ink_color : source_color = vec4(0.10, 0.06, 0.04, 1.0);
uniform float alpha_val : hint_range(0.0, 1.0) = 0.78;
void fragment() {
	ALBEDO = ink_color.rgb;
	ALPHA = clamp(alpha_val, 0.0, 0.92);
}
"""

static var _mesh_cache: Dictionary = {}
static var _spark_add_shader: Shader = null
static var _spark_ink_shader: Shader = null
static var _active_dodges: Array[Node3D] = []
static var _seed_seq: int = 1


class _VfxRunner extends Node3D:
	var duration: float = 0.4
	var elapsed: float = 0.0
	var updater: Callable

	func setup(p_dur: float, p_updater: Callable) -> void:
		duration = maxf(0.05, p_dur)
		updater = p_updater
		set_vfx_time(0.0)

	func set_vfx_time(t: float) -> void:
		elapsed = clampf(t, 0.0, duration)
		if updater.is_valid():
			updater.call(elapsed, duration)

	func _process(delta: float) -> void:
		if has_meta("manual_time"):
			return
		elapsed += delta
		if updater.is_valid():
			updater.call(minf(elapsed, duration), duration)
		if elapsed >= duration:
			queue_free()


class _FloatingDamageLabel extends Label3D:
	var _duration: float = 0.95
	var _elapsed: float = 0.0
	var _vel: Vector3 = Vector3.ZERO
	var _base_scale: float = 1.0
	var _base_color: Color = Color.WHITE
	var _base_outline: Color = Color(0.08, 0.08, 0.14, 1.0)

	func setup(p_dur: float, p_vel: Vector3, p_base_scale: float, p_col: Color, p_outline: Color) -> void:
		_duration = maxf(0.20, p_dur)
		_vel = p_vel
		_base_scale = p_base_scale
		_base_color = p_col
		_base_outline = p_outline
		modulate = p_col
		outline_modulate = p_outline
		scale = Vector3.ONE * (_base_scale * 1.48)

	func _process(delta: float) -> void:
		if has_meta("manual_time"):
			return
		_elapsed += delta
		var p: float = clampf(_elapsed / _duration, 0.0, 1.0)
		position += _vel * delta
		_vel.y -= 2.2 * delta
		_vel.x *= maxf(0.0, 1.0 - 2.4 * delta)
		_vel.z *= maxf(0.0, 1.0 - 2.4 * delta)

		var pop_t: float = clampf(p / 0.16, 0.0, 1.0)
		var sc: float = lerpf(_base_scale * 1.55, _base_scale, 1.0 - pow(1.0 - pop_t, 2.5))
		scale = Vector3.ONE * sc

		var fade: float = 1.0 - smoothstep(0.55, 1.0, p)
		modulate = Color(_base_color.r, _base_color.g, _base_color.b, fade)
		outline_modulate = Color(_base_outline.r, _base_outline.g, _base_outline.b, fade)
		if _elapsed >= _duration:
			queue_free()


class WeaponTrailNode extends Node3D:
	const MAX_SAMPLES: int = 16
	const SUBDIV: int = 2
	const TRAIL_MAX_AGE: float = 0.18

	var _headless: bool = false
	var _attach_node: Node3D = null
	var _local_base: Vector3 = Vector3(0.0, 0.12, 0.0)
	var _local_tip: Vector3 = Vector3(0.0, 1.25, 0.0)
	var _emitting: bool = false
	var _age_since_stop: float = 1.0
	var _sample_count: int = 0
	var _sample_head: int = 0

	var _bases: PackedVector3Array = PackedVector3Array()
	var _tips: PackedVector3Array = PackedVector3Array()
	var _ages: PackedFloat32Array = PackedFloat32Array()

	var _ord_bases: Array[Vector3] = []
	var _ord_tips: Array[Vector3] = []
	var _ord_ages: Array[float] = []

	var _mesh_ink: ImmediateMesh = null
	var _mesh_add: ImmediateMesh = null
	var _mi_ink: MeshInstance3D = null
	var _mi_add: MeshInstance3D = null
	var _mat_ink: ShaderMaterial = null
	var _mat_add: ShaderMaterial = null

	func _init() -> void:
		name = "WeaponTrailVFX"
		top_level = true
		_headless = DisplayServer.get_name() == "headless"
		_bases.resize(MAX_SAMPLES)
		_tips.resize(MAX_SAMPLES)
		_ages.resize(MAX_SAMPLES)
		_ord_bases.resize(MAX_SAMPLES)
		_ord_tips.resize(MAX_SAMPLES)
		_ord_ages.resize(MAX_SAMPLES)

	func setup(attach_node: Node3D, accent: Color) -> void:
		_attach_node = attach_node
		_mat_ink = ShaderMaterial.new()
		_mat_ink.shader = _SH_TRAIL_INK
		_mat_ink.render_priority = -1

		_mat_add = ShaderMaterial.new()
		_mat_add.shader = _SH_TRAIL_ADD
		_mat_add.render_priority = 0

		_mesh_ink = ImmediateMesh.new()
		_mesh_add = ImmediateMesh.new()

		_mi_ink = MeshInstance3D.new()
		_mi_ink.name = "TrailInk"
		_mi_ink.mesh = _mesh_ink
		_mi_ink.material_override = _mat_ink
		_mi_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mi_ink.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(_mi_ink)

		_mi_add = MeshInstance3D.new()
		_mi_add.name = "TrailAdd"
		_mi_add.mesh = _mesh_add
		_mi_add.material_override = _mat_add
		_mi_add.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mi_add.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(_mi_add)

		set_color(accent)

	func set_color(accent: Color) -> void:
		if _mat_ink == null or _mat_add == null:
			return
		var sat := Color(clampf(accent.r, 0.0, 1.0), clampf(accent.g, 0.0, 1.0), clampf(accent.b, 0.0, 1.0), 1.0)
		var h: float = sat.h
		var is_warm: bool = h < 0.20 or h > 0.85
		var ink_col: Color = Color.from_hsv(fposmod(h + (-0.04 if is_warm else 0.03), 1.0), clampf(sat.s * 0.90, 0.32, 0.95), 0.11, 1.0)
		_mat_ink.set_shader_parameter("ink_color", ink_col)
		_mat_ink.set_shader_parameter("rim_tint", sat.darkened(0.38))
		_mat_add.set_shader_parameter("edge_color", sat)
		_mat_add.set_shader_parameter("core_color", sat.lerp(Color(1.0, 0.98, 0.92, 1.0), 0.56))
		_mat_add.set_shader_parameter("intensity", 1.24)

	func set_blade_offsets(base_local: Vector3, tip_local: Vector3) -> void:
		_local_base = base_local
		_local_tip = tip_local

	func start_swing(accent: Color = Color(-1.0, 0.0, 0.0, 1.0)) -> void:
		if accent.r >= 0.0:
			set_color(accent)
		_emitting = true
		_age_since_stop = 0.0
		_sample_count = 0
		_sample_head = 0

	func stop_swing() -> void:
		_emitting = false

	func clear_trail() -> void:
		_emitting = false
		_sample_count = 0
		_sample_head = 0
		if _mesh_ink != null:
			_mesh_ink.clear_surfaces()
		if _mesh_add != null:
			_mesh_add.clear_surfaces()

	func push_sample(base_pos: Vector3, tip_pos: Vector3) -> void:
		if _headless or not _emitting:
			return
		if _sample_count > 0:
			var last_idx: int = (_sample_head - 1 + MAX_SAMPLES) % MAX_SAMPLES
			if _tips[last_idx].distance_squared_to(tip_pos) < 0.0025:
				return
		_bases[_sample_head] = base_pos
		_tips[_sample_head] = tip_pos
		_ages[_sample_head] = 0.0
		_sample_head = (_sample_head + 1) % MAX_SAMPLES
		if _sample_count < MAX_SAMPLES:
			_sample_count += 1

	func _process(delta: float) -> void:
		if _headless or _mesh_ink == null or _mesh_add == null:
			return
		if _emitting and _attach_node != null and is_instance_valid(_attach_node):
			var xf: Transform3D = _attach_node.global_transform if _attach_node.is_inside_tree() else _attach_node.transform
			push_sample(xf * _local_base, xf * _local_tip)
		if not _emitting:
			_age_since_stop += delta
		if _sample_count == 0:
			return

		var alive_n: int = 0
		for i: int in range(_sample_count):
			var idx: int = (_sample_head - 1 - i + MAX_SAMPLES) % MAX_SAMPLES
			var na: float = _ages[idx] + delta
			_ages[idx] = na
			if na <= TRAIL_MAX_AGE:
				_ord_bases[alive_n] = _bases[idx]
				_ord_tips[alive_n] = _tips[idx]
				_ord_ages[alive_n] = na
				alive_n += 1
		_sample_count = alive_n

		if alive_n < 2:
			_mesh_ink.clear_surfaces()
			_mesh_add.clear_surfaces()
			return

		var fade_all: float = 1.0 if _emitting else clampf(1.0 - _age_since_stop / TRAIL_MAX_AGE, 0.0, 1.0)
		_mat_ink.set_shader_parameter("fade_all", fade_all)
		_mat_add.set_shader_parameter("fade_all", fade_all)
		_rebuild_strip(_mesh_ink, alive_n, 0.07)
		_rebuild_strip(_mesh_add, alive_n, 0.0)

	func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
		var t2: float = t * t
		var t3: float = t2 * t
		return 0.5 * (
			(2.0 * p1)
			+ (-p0 + p2) * t
			+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
		)

	func _rebuild_strip(mesh: ImmediateMesh, n: int, width_pad: float) -> void:
		mesh.clear_surfaces()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var max_seg: int = n - 1
		for i: int in range(max_seg):
			var i0: int = maxi(0, i - 1)
			var i1: int = i
			var i2: int = i + 1
			var i3: int = mini(n - 1, i + 2)
			var steps: int = SUBDIV if i < max_seg - 1 else SUBDIV + 1
			for s: int in range(steps):
				var t: float = float(s) / float(SUBDIV)
				var bp: Vector3 = _catmull(_ord_bases[i0], _ord_bases[i1], _ord_bases[i2], _ord_bases[i3], t)
				var tp: Vector3 = _catmull(_ord_tips[i0], _ord_tips[i1], _ord_tips[i2], _ord_tips[i3], t)
				if width_pad > 0.0:
					var span_v: Vector3 = tp - bp
					var sl: float = span_v.length()
					if sl > 0.001:
						var sd: Vector3 = span_v / sl
						bp -= sd * (width_pad * 0.45)
						tp += sd * width_pad
				var age_u: float = clampf(lerpf(_ord_ages[i1], _ord_ages[i2], t) / TRAIL_MAX_AGE, 0.0, 1.0)
				mesh.surface_set_uv(Vector2(age_u, 0.0))
				mesh.surface_add_vertex(bp)
				mesh.surface_set_uv(Vector2(age_u, 1.0))
				mesh.surface_add_vertex(tp)
		mesh.surface_end()


# ==============================================================================
# 1. SLASH ARC (slash_arc_ink + slash_arc)
# ==============================================================================
static func spawn_slash_arc(
	parent: Node,
	pos: Vector3,
	yaw: float,
	tilt_deg: float,
	radius: float,
	color: Color,
	is_heavy: bool = false
) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null

	var r: float = maxf(radius, 0.45)
	var thickness: float = r * (0.44 if is_heavy else 0.34)
	var s_deg: float = -124.0 if is_heavy else -112.0
	var e_deg: float = 124.0 if is_heavy else 112.0
	var sat := Color(clampf(color.r, 0.0, 1.0), clampf(color.g, 0.0, 1.0), clampf(color.b, 0.0, 1.0), 1.0)
	var ink_col: Color = _derive_ink_color(sat)
	var core_col: Color = sat.lerp(Color(1.0, 0.98, 0.92, 1.0), 0.62)
	var el_style: int = _infer_element_style(sat)
	var seed_v: float = _next_seed()

	var root := _VfxRunner.new()
	root.name = "SlashArcVFX%s" % ("_Heavy" if is_heavy else "")
	root.rotation = Vector3(0.0, yaw, deg_to_rad(tilt_deg))
	_attach_at_pos(parent, root, pos)

	# Dark hue-anchored sumi-e ink backing (blend_mix, render_priority = -1)
	var ink_mat := ShaderMaterial.new()
	ink_mat.shader = _SH_SLASH_INK
	ink_mat.render_priority = -1
	ink_mat.set_shader_parameter("ink_color", ink_col)
	ink_mat.set_shader_parameter("element_style", el_style)
	ink_mat.set_shader_parameter("seed_v", seed_v)
	ink_mat.set_shader_parameter("opacity", 0.92 if is_heavy else 0.86)
	ink_mat.set_shader_parameter("progress", 0.0)
	var ink_mi := _attach_mi(
		root,
		_build_arc_ribbon(maxf(0.14, r - thickness - 0.24), r + 0.16, s_deg - 10.0, e_deg + 10.0, 32),
		ink_mat,
		"SlashInk"
	)
	ink_mi.position = Vector3(0.0, -0.015, 0.0)

	# Primary emissive ribbon (blend_add, render_priority = 0, ACES-safe <= 1.32)
	var body_mat := ShaderMaterial.new()
	body_mat.shader = _SH_SLASH_ADD
	body_mat.render_priority = 0
	body_mat.set_shader_parameter("core_color", core_col)
	body_mat.set_shader_parameter("edge_color", sat)
	body_mat.set_shader_parameter("element_style", el_style)
	body_mat.set_shader_parameter("seed_v", seed_v)
	body_mat.set_shader_parameter("intensity", 1.30 if is_heavy else 1.18)
	body_mat.set_shader_parameter("progress", 0.0)
	_attach_mi(
		root,
		_build_arc_ribbon(maxf(0.18, r - thickness), r + 0.08, s_deg, e_deg, 36),
		body_mat,
		"SlashEnergy"
	)

	# Razor outer cutting rim for crisp gameplay silhouette.
	var rim_mat := ShaderMaterial.new()
	rim_mat.shader = _SH_SLASH_ADD
	rim_mat.render_priority = 1
	rim_mat.set_shader_parameter("core_color", core_col)
	rim_mat.set_shader_parameter("edge_color", sat)
	rim_mat.set_shader_parameter("element_style", 0)
	rim_mat.set_shader_parameter("seed_v", seed_v + 3.1)
	rim_mat.set_shader_parameter("intensity", 0.92 if is_heavy else 0.78)
	rim_mat.set_shader_parameter("progress", 0.0)
	var rim_mi := _attach_mi(
		root,
		_build_arc_ribbon(maxf(0.18, r - 0.14), r + 0.14, s_deg, e_deg, 36),
		rim_mat,
		"SlashRim"
	)
	rim_mi.position = Vector3(0.0, 0.012, 0.0)

	var body_dur: float = 0.28 if is_heavy else 0.21
	var total_dur: float = body_dur + 0.08
	root.setup(total_dur, func(t: float, _total: float) -> void:
		var p_ink: float = 1.0 - pow(1.0 - clampf(t / total_dur, 0.0, 1.0), 2.0)
		var p_body: float = 1.0 - pow(1.0 - clampf(t / body_dur, 0.0, 1.0), 2.0)
		ink_mat.set_shader_parameter("progress", p_ink)
		body_mat.set_shader_parameter("progress", p_body)
		rim_mat.set_shader_parameter("progress", p_body)
	)
	return root


# ==============================================================================
# 2. PARRY BURST (vfx_parry_burst_ink + vfx_parry_burst)
# ==============================================================================
static func spawn_parry_burst(
	parent: Node,
	pos: Vector3,
	dir: Vector3,
	color: Color = Color(1.0, 0.78, 0.22, 1.0)
) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null

	var sat := Color(clampf(color.r, 0.0, 1.0), clampf(color.g, 0.0, 1.0), clampf(color.b, 0.0, 1.0), 1.0)
	var ink_col: Color = _derive_ink_color(sat)
	var ink_rim: Color = ink_col.lerp(sat, 0.34)
	var core_col: Color = sat.lerp(Color(1.0, 0.97, 0.84, 1.0), 0.65)
	var seed_v: float = fmod(_next_seed(), TAU)

	var root := _VfxRunner.new()
	root.name = "ParryBurstVFX"
	root.basis = _basis_facing(dir)
	_attach_at_pos(parent, root, pos)

	var quad := _get_unit_quad()

	var ink_mat := ShaderMaterial.new()
	ink_mat.shader = _SH_PARRY_INK
	ink_mat.render_priority = -1
	ink_mat.set_shader_parameter("ink_color", ink_col)
	ink_mat.set_shader_parameter("rim_tint", ink_rim)
	ink_mat.set_shader_parameter("alpha_strength", 0.82)
	ink_mat.set_shader_parameter("seed_v", seed_v)
	ink_mat.set_shader_parameter("progress", 0.0)
	var ink_mi := _attach_mi(root, quad, ink_mat, "ParryInk")

	var add_mat := ShaderMaterial.new()
	add_mat.shader = _SH_PARRY_ADD
	add_mat.render_priority = 0
	add_mat.set_shader_parameter("core_color", core_col)
	add_mat.set_shader_parameter("edge_color", sat)
	add_mat.set_shader_parameter("intensity", 1.32)
	add_mat.set_shader_parameter("ring_only", 0.0)
	add_mat.set_shader_parameter("seed_v", seed_v)
	add_mat.set_shader_parameter("progress", 0.0)
	var add_mi := _attach_mi(root, quad, add_mat, "ParryAdd")
	add_mi.position = Vector3(0.0, 0.0, -0.02)

	# Cross-plane echo ring (ring_only = 1.0) so parry reads sharply from side angles.
	var echo_mat := ShaderMaterial.new()
	echo_mat.shader = _SH_PARRY_ADD
	echo_mat.render_priority = 0
	echo_mat.set_shader_parameter("core_color", core_col)
	echo_mat.set_shader_parameter("edge_color", sat)
	echo_mat.set_shader_parameter("intensity", 1.15)
	echo_mat.set_shader_parameter("ring_only", 1.0)
	echo_mat.set_shader_parameter("seed_v", seed_v + 1.7)
	echo_mat.set_shader_parameter("progress", 0.0)
	var echo_mi := _attach_mi(root, quad, echo_mat, "ParryEchoRing")
	echo_mi.rotation = Vector3(deg_to_rad(82.0), 0.0, 0.0)

	# Radial clash spark needles.
	var spark_mat := _make_spark_add_mat(core_col, 1.30)
	var shard_mesh: ArrayMesh = _mesh_spark_shard()
	var spark_items: Array[Dictionary] = []
	for i: int in range(8):
		var a: float = TAU * float(i) / 8.0 + seed_v
		var vdir := Vector3(cos(a) * 0.92, sin(a) * 0.92, 0.25 - float(i % 2) * 0.5).normalized()
		var sm := _attach_mi(root, shard_mesh, spark_mat, "ParrySpark_%d" % i)
		sm.look_at_from_position(Vector3.ZERO, vdir, Vector3.UP if absf(vdir.y) < 0.9 else Vector3.RIGHT)
		spark_items.append({"node": sm, "dir": vdir, "spd": 3.4 + float(i % 3) * 0.9})

	var dur: float = 0.42
	root.setup(dur, func(t: float, total: float) -> void:
		var p: float = clampf(t / total, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - p, 2.2)
		var sc: float = lerpf(0.95, 2.35, ease_out)
		ink_mat.set_shader_parameter("progress", p)
		add_mat.set_shader_parameter("progress", p)
		echo_mat.set_shader_parameter("progress", p)
		ink_mi.scale = Vector3(sc * 1.08, sc * 1.08, 1.0)
		add_mi.scale = Vector3(sc, sc, 1.0)
		echo_mi.scale = Vector3(sc * 0.92, sc * 0.92, 1.0)
		spark_mat.set_shader_parameter("alpha_val", 1.0 - _smoothstep(0.25, 1.0, p))
		for item: Dictionary in spark_items:
			var sn := item["node"] as MeshInstance3D
			var d := item["dir"] as Vector3
			sn.position = d * (float(item["spd"]) * t * (1.0 - 0.35 * p))
			var s_len: float = lerpf(1.35, 0.28, p)
			sn.scale = Vector3(lerpf(0.85, 0.25, p), s_len, 0.85)
	)
	return root


# ==============================================================================
# 3. 3D DODGE BURST (vfx_dodge_3d_ink + vfx_dodge_3d_add)
# ==============================================================================
static func spawn_dodge_burst(
	parent: Node,
	pos: Vector3,
	dir: Vector3,
	is_perfect: bool = false
) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null

	var seed_v: float = fmod(_next_seed(), TAU)
	var pal: Dictionary = {
		"ink": Color(0.08, 0.10, 0.14, 1.0),
		"ink_mid": Color(0.24, 0.29, 0.38, 1.0),
		"core": Color(1.0, 0.95, 0.76, 1.0) if is_perfect else Color(0.95, 0.98, 1.0, 1.0),
		"mid": Color(1.0, 0.76, 0.28, 1.0) if is_perfect else Color(0.46, 0.84, 1.0, 1.0),
		"edge": Color(0.18, 0.44, 0.82, 1.0),
	}

	var root := _VfxRunner.new()
	root.name = "DodgeBurstVFX%s" % ("_Perfect" if is_perfect else "")
	_attach_at_pos(parent, root, pos)
	_register_dodge(root)

	var aligned := Node3D.new()
	aligned.name = "DodgeAligned"
	aligned.basis = _basis_from_flat_forward(dir)
	root.add_child(aligned)

	# 1) Ground shock collar (mode 0)
	var g_ink_mat := _make_dodge_ink_mat(0, pal, 0.88 if is_perfect else 0.78, 3.0, seed_v)
	var g_add_mat := _make_dodge_add_mat(0, pal, 1.32 if is_perfect else 1.18, 4.0, seed_v, 0)
	var disc: ArrayMesh = _mesh_disc()
	var g_ink := _attach_mi(root, disc, g_ink_mat, "GroundRingInk")
	var g_add := _attach_mi(root, disc, g_add_mat, "GroundRingAdd")
	g_ink.position.y = 0.05
	g_add.position.y = 0.08

	# 2) Flared 3D slipstream wind-vortex cone + 3-plane crossed dash ribbon (mode 1)
	var c_ink_mat := _make_dodge_ink_mat(1, pal, 0.78, 3.8, seed_v + 1.1)
	var c_add_mat := _make_dodge_add_mat(1, pal, 1.30 if is_perfect else 1.15, 5.0, seed_v + 1.5, 0)
	var cone_mi_ink := _attach_mi(aligned, _mesh_slipstream_cone(), c_ink_mat, "SlipstreamConeInk")
	var cone_mi_add := _attach_mi(aligned, _mesh_slipstream_cone(), c_add_mat, "SlipstreamConeAdd")
	cone_mi_ink.position = Vector3(0.0, 0.90, -0.30)
	cone_mi_add.position = Vector3(0.0, 0.90, -0.30)

	var rib_mi_ink := _attach_mi(aligned, _mesh_dash_ribbon(), c_ink_mat, "DashRibbonInk")
	var rib_mi_add := _attach_mi(aligned, _mesh_dash_ribbon(), c_add_mat, "DashRibbonAdd")
	rib_mi_ink.position = Vector3(0.0, 0.88, -0.15)
	rib_mi_add.position = Vector3(0.0, 0.88, -0.15)

	# 3) Fluted translucent afterimage shroud (mode 2)
	var sh_ink_mat := _make_dodge_ink_mat(2, pal, 0.72 if is_perfect else 0.58, 2.4, seed_v + 2.2)
	var sh_add_mat := _make_dodge_add_mat(2, pal, 1.28 if is_perfect else 1.08, 3.2, seed_v + 2.6, 1)
	var sh_ink := _attach_mi(aligned, _mesh_afterimage_shroud(), sh_ink_mat, "AfterimageInk")
	var sh_add := _attach_mi(aligned, _mesh_afterimage_shroud(), sh_add_mat, "AfterimageAdd")
	sh_ink.position.y = 0.04
	sh_add.position.y = 0.04

	# 4) Sculpted spark/wind blades (mode 3)
	var blade_mat := _make_dodge_add_mat(3, pal, 1.32, 4.0, seed_v + 3.4, 1)
	var blade_mesh: ArrayMesh = _mesh_spark_shard()
	var blade_count: int = 7 if is_perfect else 5
	var blades: Array[Dictionary] = []
	for i: int in range(blade_count):
		var a: float = TAU * float(i) / float(blade_count) + seed_v
		var rad: float = 0.42 + fposmod(float(i) * 0.37, 0.44)
		var start_l := Vector3(cos(a) * rad, 0.30 + float(i % 3) * 0.40, sin(a) * rad * 0.45)
		var vel_l := Vector3(cos(a) * 1.40, 0.65 + float(i % 2) * 0.50, 2.15 + float(i % 3) * 0.70)
		var bm := _attach_mi(aligned, blade_mesh, blade_mat, "DodgeBlade_%d" % i)
		bm.position = start_l
		blades.append({"node": bm, "start": start_l, "vel": vel_l, "spin": Vector3(5.8 + float(i), 8.0, 4.2)})

	var perf_ring: MeshInstance3D = null
	var perf_ring_mat: ShaderMaterial = null
	if is_perfect:
		perf_ring_mat = _make_dodge_add_mat(0, pal, 1.34, 5.2, seed_v + 4.8, 1)
		perf_ring = _attach_mi(aligned, disc, perf_ring_mat, "PerfectResonanceRing")
		perf_ring.position = Vector3(0.0, 1.00, -0.25)
		perf_ring.rotation = Vector3(deg_to_rad(72.0), 0.0, deg_to_rad(18.0))

	var dur: float = 0.64 if is_perfect else 0.48
	var ring_max: float = 2.25 if is_perfect else 1.62
	root.setup(dur, func(t: float, total: float) -> void:
		var p: float = clampf(t / total, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - p, 2.4)

		g_ink_mat.set_shader_parameter("progress", p)
		g_add_mat.set_shader_parameter("progress", p)
		var g_sc: float = lerpf(0.65, ring_max, ease_out)
		g_ink.scale = Vector3(g_sc * 1.06, 1.0, g_sc * 1.06)
		g_add.scale = Vector3(g_sc, 1.0, g_sc)
		g_add.rotation.y = t * 2.0

		c_ink_mat.set_shader_parameter("progress", p)
		c_add_mat.set_shader_parameter("progress", p)
		var z_push: float = lerpf(0.0, -2.2, ease_out)
		var c_w: float = lerpf(0.65, 1.24 if is_perfect else 1.06, ease_out)
		cone_mi_ink.position.z = -0.30 + z_push * 0.72
		cone_mi_add.position.z = -0.30 + z_push * 0.72
		cone_mi_ink.scale = Vector3(c_w * 1.08, c_w * 1.08, lerpf(0.55, 1.22, ease_out))
		cone_mi_add.scale = Vector3(c_w, c_w, lerpf(0.55, 1.22, ease_out))
		cone_mi_add.rotation.z = t * 4.5

		rib_mi_ink.position.z = -0.15 + z_push * 0.56
		rib_mi_add.position.z = -0.15 + z_push * 0.56
		rib_mi_add.scale = Vector3(lerpf(0.7, 1.15, ease_out), lerpf(0.7, 1.15, ease_out), lerpf(0.45, 1.28, ease_out))
		rib_mi_ink.scale = rib_mi_add.scale * Vector3(1.16, 1.16, 1.04)

		sh_ink_mat.set_shader_parameter("progress", p)
		sh_add_mat.set_shader_parameter("progress", p)
		sh_ink.position.y = lerpf(0.04, 0.24, p)
		sh_add.position.y = sh_ink.position.y
		sh_add.scale = Vector3(1.03 + p * 0.22, 1.01 + p * 0.10, 1.03 + p * 0.22)

		blade_mat.set_shader_parameter("progress", p)
		for b: Dictionary in blades:
			var bn := b["node"] as MeshInstance3D
			bn.position = (b["start"] as Vector3) + (b["vel"] as Vector3) * (t * (1.0 - 0.25 * p))
			bn.rotation = (b["spin"] as Vector3) * t
			var sc_b: float = lerpf(1.05, 0.45, p)
			bn.scale = Vector3(sc_b, sc_b * 1.35, sc_b)

		if perf_ring != null and perf_ring_mat != null:
			perf_ring_mat.set_shader_parameter("progress", p)
			var pr_s: float = lerpf(0.45, 2.15, ease_out)
			perf_ring.scale = Vector3(pr_s, 1.0, pr_s)
			perf_ring.rotation.y = t * 4.2
	)
	return root


# ==============================================================================
# 4. WEAPON TRAIL (vfx_weapon_trail_ink + vfx_weapon_trail_add)
# ==============================================================================
static func spawn_weapon_trail(
	parent: Node,
	attach_node: Node3D,
	color: Color = Color(0.28, 0.84, 1.0, 1.0)
) -> WeaponTrailNode:
	if parent == null or not is_instance_valid(parent):
		return null
	var trail := WeaponTrailNode.new()
	trail.setup(attach_node, color)
	parent.add_child(trail)
	return trail


# ==============================================================================
# 5. HIT SPARKS (two-layer ink flash + velocity-stretched additive needles)
# ==============================================================================
static func spawn_hit_sparks(
	parent: Node,
	pos: Vector3,
	color: Color,
	count: int = 10
) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null

	var safe_count: int = clampi(count, 1, 32)
	var sat := Color(clampf(color.r, 0.0, 1.0), clampf(color.g, 0.0, 1.0), clampf(color.b, 0.0, 1.0), 1.0)
	var ink_col: Color = _derive_ink_color(sat)
	var core_col: Color = sat.lerp(Color(1.0, 0.96, 0.84, 1.0), 0.58)
	var seed_v: float = _next_seed()

	var root := _VfxRunner.new()
	root.name = "HitSparksVFX"
	_attach_at_pos(parent, root, pos)

	var shard_mesh: ArrayMesh = _mesh_spark_shard()
	var ink_mat := _make_spark_ink_mat(ink_col, 0.80)
	var add_mat := _make_spark_add_mat(core_col, 1.28)

	# Dark impact backing flash for bright-surface readability.
	var flash_ink := _attach_mi(root, shard_mesh, ink_mat, "ImpactFlashInk")
	flash_ink.scale = Vector3.ONE * 1.45

	var sparks: Array[Dictionary] = []
	for i: int in range(safe_count):
		var fi: float = float(i)
		var az: float = fi * 2.39996 + seed_v
		var el: float = lerpf(-0.25, 0.85, fposmod(fi * 0.37 + seed_v * 0.13, 1.0))
		var vdir := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el)).normalized()
		var spd: float = 3.2 + fposmod(fi * 1.73 + seed_v, 3.8)
		var sm := _attach_mi(root, shard_mesh, add_mat, "Spark_%d" % i)
		sm.look_at_from_position(Vector3.ZERO, vdir, Vector3.UP if absf(vdir.y) < 0.9 else Vector3.RIGHT)
		sparks.append({"node": sm, "vel": vdir * spd, "pos": Vector3.ZERO, "sc": 0.65 + fposmod(fi * 0.41, 0.55)})

	var dur: float = 0.36
	var prev_t: Array[float] = [0.0]
	root.setup(dur, func(t: float, total: float) -> void:
		var dt: float = maxf(0.0, t - prev_t[0])
		prev_t[0] = t
		var p: float = clampf(t / total, 0.0, 1.0)
		var fade: float = 1.0 - _smoothstep(0.28, 1.0, p)
		add_mat.set_shader_parameter("alpha_val", fade)
		ink_mat.set_shader_parameter("alpha_val", (1.0 - _smoothstep(0.08, 0.45, p)) * 0.78)
		flash_ink.scale = Vector3.ONE * lerpf(1.45, 0.25, p)
		for item: Dictionary in sparks:
			var sn := item["node"] as MeshInstance3D
			var vel := item["vel"] as Vector3
			var cur := item["pos"] as Vector3
			cur += vel * dt
			vel.y -= 9.8 * dt
			vel *= maxf(0.0, 1.0 - 2.2 * dt)
			item["pos"] = cur
			item["vel"] = vel
			sn.position = cur
			if vel.length_squared() > 0.01:
				sn.look_at_from_position(cur, cur + vel.normalized(), Vector3.UP if absf(vel.normalized().y) < 0.92 else Vector3.RIGHT)
			var base_sc: float = float(item["sc"])
			var sz: float = base_sc * (1.0 - p * 0.62)
			sn.scale = Vector3(sz * 0.65, sz * 1.45, sz * 0.65)
	)
	return root


# ==============================================================================
# 6. GATHER DEBRIS (wood splinters / stone chips / ore sparks — SlimeMat!)
# ==============================================================================
static func spawn_gather_debris(
	parent: Node,
	pos: Vector3,
	kind: String = "stone"
) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null

	var k: String = kind.strip_edges().to_lower()
	var chip_mesh: ArrayMesh
	var chip_mat: ShaderMaterial
	var chip_count: int = 8
	var spark_color := Color(1.0, 0.72, 0.26, 1.0)
	var emit_sparks: bool = false

	match k:
		"wood", "tree", "bark":
			chip_mesh = _mesh_wood_splinter()
			chip_mat = SlimeMat.make_cel({"preset": "wood", "base_color": Color(0.56, 0.36, 0.20, 1.0)})
			chip_count = 9
		"ore", "metal", "aether", "sunsteel":
			chip_mesh = _mesh_stone_chip()
			chip_mat = SlimeMat.make_cel({"preset": "metal", "base_color": Color(0.46, 0.56, 0.68, 1.0)})
			chip_count = 7
			spark_color = Color(1.0, 0.76, 0.28, 1.0)
			emit_sparks = true
		"crystal", "gem":
			chip_mesh = _mesh_spark_shard()
			chip_mat = SlimeMat.make_cel({"preset": "crystal", "base_color": Color(0.32, 0.88, 1.0, 1.0)})
			chip_count = 7
			spark_color = Color(0.36, 0.94, 1.0, 1.0)
			emit_sparks = true
		"flora", "herb", "mushroom", "fungus":
			chip_mesh = _mesh_wood_splinter()
			chip_mat = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.28, 0.74, 0.42, 1.0)})
			chip_count = 7
		_:
			chip_mesh = _mesh_stone_chip()
			chip_mat = SlimeMat.make_cel({"preset": "stone_prop", "base_color": Color(0.58, 0.60, 0.64, 1.0)})
			chip_count = 8

	if emit_sparks:
		spawn_hit_sparks(parent, pos, spark_color, 7)

	var seed_v: float = _next_seed()
	var root := _VfxRunner.new()
	root.name = "GatherDebrisVFX_%s" % k
	_attach_at_pos(parent, root, pos)

	var chunks: Array[Dictionary] = []
	for i: int in range(chip_count):
		var fi: float = float(i)
		var az: float = fi * 2.39996 + seed_v
		var spd_h: float = 1.6 + fposmod(fi * 1.13 + seed_v, 2.2)
		var spd_y: float = 2.6 + fposmod(fi * 1.91, 2.6)
		var mi := _attach_mi(root, chip_mesh, chip_mat, "Debris_%d" % i)
		var sc: float = 0.75 + fposmod(fi * 0.43, 0.65)
		mi.scale = Vector3.ONE * sc
		chunks.append({
			"node": mi,
			"pos": Vector3(cos(az) * 0.14, 0.12, sin(az) * 0.14),
			"vel": Vector3(cos(az) * spd_h, spd_y, sin(az) * spd_h),
			"spin": Vector3(6.2 + fi, 8.4 - fi * 0.5, 4.8 + fi * 0.8),
			"sc": sc,
		})

	var dur: float = 0.78
	var prev_t: Array[float] = [0.0]
	root.setup(dur, func(t: float, total: float) -> void:
		var dt: float = maxf(0.0, t - prev_t[0])
		prev_t[0] = t
		var p: float = clampf(t / total, 0.0, 1.0)
		var shrink: float = 1.0 - _smoothstep(0.55, 1.0, p)
		for ch: Dictionary in chunks:
			var mi := ch["node"] as MeshInstance3D
			var cur := ch["pos"] as Vector3
			var vel := ch["vel"] as Vector3
			cur += vel * dt
			vel.y -= 12.5 * dt
			if cur.y < -0.45 and vel.y < 0.0:
				cur.y = -0.45
				vel.y = -vel.y * 0.34
				vel.x *= 0.62
				vel.z *= 0.62
			ch["pos"] = cur
			ch["vel"] = vel
			mi.position = cur
			mi.rotation = (ch["spin"] as Vector3) * t
			mi.scale = Vector3.ONE * (float(ch["sc"]) * shrink)
	)
	return root


# ==============================================================================
# 7. FLOATING DAMAGE NUMBER (Label3D pop & fade, no_depth_test for clarity)
# ==============================================================================
static func spawn_floating_damage(
	parent: Node,
	pos: Vector3,
	amount: float,
	is_weakpoint: bool = false,
	is_parry: bool = false
) -> Label3D:
	if parent == null or not is_instance_valid(parent):
		return null

	var lbl := _FloatingDamageLabel.new()
	lbl.name = "FloatingDamage"
	var amt_int: int = roundi(amount)
	if is_parry and amt_int <= 0:
		lbl.text = "PARRY!"
	elif is_parry:
		lbl.text = "PARRY %d" % amt_int
	elif is_weakpoint:
		lbl.text = "%d!" % amt_int
	else:
		lbl.text = "%d" % amt_int

	var col: Color
	var outline_col: Color
	var fsize: int = 44
	var dur: float = 0.88
	var base_scale: float = 1.0
	if is_parry and is_weakpoint:
		col = Color(1.0, 0.90, 0.32, 1.0)
		outline_col = Color(0.18, 0.09, 0.04, 1.0)
		fsize = 62
		dur = 1.15
		base_scale = 1.25
	elif is_parry:
		col = Color(0.46, 0.94, 1.0, 1.0)
		outline_col = Color(0.05, 0.14, 0.24, 1.0)
		fsize = 56
		dur = 1.08
		base_scale = 1.18
	elif is_weakpoint:
		col = Color(1.0, 0.80, 0.18, 1.0)
		outline_col = Color(0.22, 0.08, 0.04, 1.0)
		fsize = 58
		dur = 1.06
		base_scale = 1.20
	else:
		col = Color(0.98, 0.96, 0.90, 1.0)
		outline_col = Color(0.09, 0.09, 0.14, 1.0)

	lbl.font_size = fsize
	lbl.outline_size = 7
	lbl.pixel_size = 0.0085
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.fixed_size = false
	lbl.double_sided = true
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var seed_v: float = _next_seed()
	var jitter_x: float = cos(seed_v) * 0.28
	var jitter_z: float = sin(seed_v) * 0.28
	var spawn_pos: Vector3 = pos + Vector3(jitter_x, 0.35, jitter_z)
	var vel := Vector3(cos(seed_v) * 0.65, 2.35 if (is_weakpoint or is_parry) else 1.85, sin(seed_v) * 0.65)
	lbl.setup(dur, vel, base_scale, col, outline_col)
	_attach_at_pos(parent, lbl, spawn_pos)
	return lbl


static func clear_caches() -> void:
	_mesh_cache.clear()
	_active_dodges.clear()
	_spark_add_shader = null
	_spark_ink_shader = null


# ==============================================================================
# INTERNAL HELPERS & CACHED PROCEDURAL MESHES
# ==============================================================================
static func _next_seed() -> float:
	_seed_seq = (_seed_seq + 1) % 991
	return fmod(float(_seed_seq) * 1.6180339, TAU)


static func _attach_at_pos(parent: Node, node: Node3D, pos: Vector3) -> void:
	parent.add_child(node)
	if parent.is_inside_tree():
		node.global_position = pos
	else:
		node.position = pos


static func _attach_mi(parent: Node3D, mesh: Mesh, mat: Material, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi


static func _register_dodge(root: Node3D) -> void:
	var alive: Array[Node3D] = []
	for r: Node3D in _active_dodges:
		if r != null and is_instance_valid(r) and not r.is_queued_for_deletion():
			alive.append(r)
	_active_dodges = alive
	while _active_dodges.size() >= MAX_ACTIVE_DODGE_VFX:
		var oldest: Node3D = _active_dodges.pop_front() as Node3D
		if oldest != null and is_instance_valid(oldest):
			oldest.queue_free()
	_active_dodges.append(root)


static func _derive_ink_color(accent: Color) -> Color:
	var h: float = accent.h
	var is_warm: bool = h < 0.20 or h > 0.85
	var shift_h: float = fposmod(h + (-0.04 if is_warm else 0.03), 1.0)
	return Color.from_hsv(shift_h, clampf(accent.s * 0.90, 0.32, 0.95), 0.11, 1.0)


static func _infer_element_style(accent: Color) -> int:
	if accent.s < 0.20:
		return 0 # Physical steel
	var h: float = accent.h
	if h < 0.11 or h > 0.92:
		return 1 # Fire / molten
	if h >= 0.24 and h < 0.44:
		return 4 # Poison / acid
	if h >= 0.48 and h < 0.60:
		return 2 # Frost / glacial
	if h >= 0.60 and h < 0.72:
		return 3 # Lightning
	if h >= 0.72 and h <= 0.92:
		return 5 # Arcane
	return 0


static func _basis_from_flat_forward(fwd: Vector3) -> Basis:
	var f := Vector3(fwd.x, 0.0, fwd.z)
	if f.length_squared() < 0.0001:
		f = Vector3.FORWARD
	else:
		f = f.normalized()
	var right: Vector3 = f.cross(Vector3.UP).normalized()
	return Basis(right, Vector3.UP, -f)


static func _basis_facing(dir: Vector3) -> Basis:
	if dir.length_squared() < 0.0001:
		return Basis.IDENTITY
	var f: Vector3 = dir.normalized()
	var up: Vector3 = Vector3.UP if absf(f.y) < 0.94 else Vector3.RIGHT
	var right: Vector3 = f.cross(up).normalized()
	var true_up: Vector3 = right.cross(f).normalized()
	return Basis(right, true_up, -f)


static func _smoothstep(e0: float, e1: float, x: float) -> float:
	var t: float = clampf((x - e0) / maxf(0.0001, e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _make_dodge_ink_mat(mode: int, pal: Dictionary, opacity: float, scroll: float, seed_v: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _SH_DODGE_INK
	m.render_priority = -1
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("ink_color", pal["ink"])
	m.set_shader_parameter("mid_color", pal["ink_mid"])
	m.set_shader_parameter("opacity", opacity)
	m.set_shader_parameter("scroll_speed", scroll)
	m.set_shader_parameter("seed_v", seed_v)
	m.set_shader_parameter("progress", 0.0)
	return m


static func _make_dodge_add_mat(mode: int, pal: Dictionary, intensity: float, scroll: float, seed_v: float, priority: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _SH_DODGE_ADD
	m.render_priority = priority
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("core_color", pal["core"])
	m.set_shader_parameter("mid_color", pal["mid"])
	m.set_shader_parameter("edge_color", pal["edge"])
	m.set_shader_parameter("intensity", clampf(intensity, 0.1, 1.35))
	m.set_shader_parameter("scroll_speed", scroll)
	m.set_shader_parameter("seed_v", seed_v)
	m.set_shader_parameter("progress", 0.0)
	return m


static func _make_spark_add_mat(color: Color, intensity: float) -> ShaderMaterial:
	if _spark_add_shader == null:
		_spark_add_shader = Shader.new()
		_spark_add_shader.code = _SPARK_ADD_CODE
	var m := ShaderMaterial.new()
	m.shader = _spark_add_shader
	m.render_priority = 0
	m.set_shader_parameter("spark_color", color)
	m.set_shader_parameter("intensity", clampf(intensity, 0.0, 1.35))
	m.set_shader_parameter("alpha_val", 1.0)
	return m


static func _make_spark_ink_mat(color: Color, alpha_val: float) -> ShaderMaterial:
	if _spark_ink_shader == null:
		_spark_ink_shader = Shader.new()
		_spark_ink_shader.code = _SPARK_INK_CODE
	var m := ShaderMaterial.new()
	m.shader = _spark_ink_shader
	m.render_priority = -1
	m.set_shader_parameter("ink_color", color)
	m.set_shader_parameter("alpha_val", clampf(alpha_val, 0.0, 0.92))
	return m


static func _get_unit_quad() -> QuadMesh:
	if _mesh_cache.has("quad"):
		return _mesh_cache["quad"] as QuadMesh
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	_mesh_cache["quad"] = q
	return q


static func _build_arc_ribbon(r_in: float, r_out: float, start_deg: float, end_deg: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s_rad: float = deg_to_rad(start_deg)
	var e_rad: float = deg_to_rad(end_deg)
	for i: int in range(segs):
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)
		var a0: float = lerpf(s_rad, e_rad, u0)
		var a1: float = lerpf(s_rad, e_rad, u1)
		var d0 := Vector3(sin(a0), 0.0, -cos(a0))
		var d1 := Vector3(sin(a1), 0.0, -cos(a1))
		var p_in0: Vector3 = d0 * r_in
		var p_out0: Vector3 = d0 * r_out
		var p_in1: Vector3 = d1 * r_in
		var p_out1: Vector3 = d1 * r_out

		st.set_normal(Vector3.UP); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p_in0)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p_in1)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p_out1)

		st.set_normal(Vector3.UP); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p_in0)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p_out1)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p_out0)
	return st.commit()


static func _mesh_disc() -> ArrayMesh:
	if _mesh_cache.has("disc"):
		return _mesh_cache["disc"] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS: int = 32
	for i: int in range(SEGS):
		var a0: float = TAU * float(i) / float(SEGS)
		var a1: float = TAU * float(i + 1) / float(SEGS)
		var c0 := Vector3(cos(a0), 0.0, sin(a0))
		var c1 := Vector3(cos(a1), 0.0, sin(a1))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1))); st.add_vertex(c1)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0))); st.add_vertex(c0)
	var mesh: ArrayMesh = st.commit()
	_mesh_cache["disc"] = mesh
	return mesh


static func _mesh_slipstream_cone() -> ArrayMesh:
	if _mesh_cache.has("slipstream_cone"):
		return _mesh_cache["slipstream_cone"] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEG_U: int = 24
	const SEG_V: int = 10
	for iv: int in range(SEG_V):
		var v0: float = float(iv) / float(SEG_V)
		var v1: float = float(iv + 1) / float(SEG_V)
		var z0: float = lerpf(-2.1, 0.65, v0)
		var z1: float = lerpf(-2.1, 0.65, v1)
		var r0: float = lerpf(0.18, 0.94, pow(v0, 0.68))
		var r1: float = lerpf(0.18, 0.94, pow(v1, 0.68))
		for iu: int in range(SEG_U):
			var u0: float = float(iu) / float(SEG_U)
			var u1: float = float(iu + 1) / float(SEG_U)
			var a0: float = u0 * TAU + v0 * 1.15
			var a1: float = u1 * TAU + v0 * 1.15
			var a0b: float = u0 * TAU + v1 * 1.15
			var a1b: float = u1 * TAU + v1 * 1.15
			var p00 := Vector3(cos(a0) * r0, sin(a0) * r0 * 0.78, z0)
			var p10 := Vector3(cos(a1) * r0, sin(a1) * r0 * 0.78, z0)
			var p11 := Vector3(cos(a1b) * r1, sin(a1b) * r1 * 0.78, z1)
			var p01 := Vector3(cos(a0b) * r1, sin(a0b) * r1 * 0.78, z1)
			var n0 := Vector3(cos(a0), sin(a0), 0.25).normalized()
			var n1 := Vector3(cos(a1), sin(a1), 0.25).normalized()
			st.set_normal(n0); st.set_uv(Vector2(v0, u0)); st.add_vertex(p00)
			st.set_normal(n1); st.set_uv(Vector2(v0, u1)); st.add_vertex(p10)
			st.set_normal(n1); st.set_uv(Vector2(v1, u1)); st.add_vertex(p11)
			st.set_normal(n0); st.set_uv(Vector2(v0, u0)); st.add_vertex(p00)
			st.set_normal(n1); st.set_uv(Vector2(v1, u1)); st.add_vertex(p11)
			st.set_normal(n0); st.set_uv(Vector2(v1, u0)); st.add_vertex(p01)
	var mesh: ArrayMesh = st.commit()
	_mesh_cache["slipstream_cone"] = mesh
	return mesh


static func _mesh_dash_ribbon() -> ArrayMesh:
	if _mesh_cache.has("dash_ribbon"):
		return _mesh_cache["dash_ribbon"] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const LENGTH: float = 2.65
	const HW: float = 0.34
	const SEGS: int = 10
	for plane_i: int in range(3):
		var ang: float = float(plane_i) * (PI / 3.0)
		var axis := Vector3(cos(ang), sin(ang), 0.0)
		var nrm := Vector3(-sin(ang), cos(ang), 0.0)
		for i: int in range(SEGS):
			var u0: float = float(i) / float(SEGS)
			var u1: float = float(i + 1) / float(SEGS)
			var z0: float = lerpf(0.35, -LENGTH, u0)
			var z1: float = lerpf(0.35, -LENGTH, u1)
			var w0: float = HW * (0.28 + 0.72 * sin(u0 * PI))
			var w1: float = HW * (0.28 + 0.72 * sin(u1 * PI))
			var a: Vector3 = Vector3(0.0, 0.0, z0) - axis * w0
			var b: Vector3 = Vector3(0.0, 0.0, z0) + axis * w0
			var c: Vector3 = Vector3(0.0, 0.0, z1) + axis * w1
			var d: Vector3 = Vector3(0.0, 0.0, z1) - axis * w1
			var pts: Array[Vector3] = [a, b, c, a, c, d]
			var uvs: Array[Vector2] = [
				Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0),
				Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0),
			]
			for k: int in range(6):
				st.set_normal(nrm); st.set_uv(uvs[k]); st.add_vertex(pts[k])
	var mesh: ArrayMesh = st.commit()
	_mesh_cache["dash_ribbon"] = mesh
	return mesh


static func _mesh_afterimage_shroud() -> ArrayMesh:
	if _mesh_cache.has("afterimage_shroud"):
		return _mesh_cache["afterimage_shroud"] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEG_U: int = 22
	const SEG_V: int = 12
	const HEIGHT: float = 1.72
	for iv: int in range(SEG_V):
		var v0: float = float(iv) / float(SEG_V)
		var v1: float = float(iv + 1) / float(SEG_V)
		var r0: float = (0.44 - 0.14 * sin(v0 * PI * 0.9) + 0.12 * sin(v0 * PI * 2.0) * (1.0 - v0 * 0.4)) * (1.0 - pow(v0, 3.2) * 0.72)
		var r1: float = (0.44 - 0.14 * sin(v1 * PI * 0.9) + 0.12 * sin(v1 * PI * 2.0) * (1.0 - v1 * 0.4)) * (1.0 - pow(v1, 3.2) * 0.72)
		var lean0: float = -sin(v0 * PI * 0.7) * 0.24
		var lean1: float = -sin(v1 * PI * 0.7) * 0.24
		for iu: int in range(SEG_U):
			var u0: float = float(iu) / float(SEG_U)
			var u1: float = float(iu + 1) / float(SEG_U)
			var a0: float = u0 * TAU
			var a1: float = u1 * TAU
			var f0: float = 1.0 + 0.09 * cos(a0 * 5.0 + v0 * 5.5)
			var f1: float = 1.0 + 0.09 * cos(a1 * 5.0 + v0 * 5.5)
			var f0b: float = 1.0 + 0.09 * cos(a0 * 5.0 + v1 * 5.5)
			var f1b: float = 1.0 + 0.09 * cos(a1 * 5.0 + v1 * 5.5)
			var p00 := Vector3(cos(a0) * r0 * f0, v0 * HEIGHT, sin(a0) * r0 * f0 * 0.84 + lean0)
			var p10 := Vector3(cos(a1) * r0 * f1, v0 * HEIGHT, sin(a1) * r0 * f1 * 0.84 + lean0)
			var p11 := Vector3(cos(a1) * r1 * f1b, v1 * HEIGHT, sin(a1) * r1 * f1b * 0.84 + lean1)
			var p01 := Vector3(cos(a0) * r1 * f0b, v1 * HEIGHT, sin(a0) * r1 * f0b * 0.84 + lean1)
			var n0 := Vector3(cos(a0), 0.15, sin(a0)).normalized()
			var n1 := Vector3(cos(a1), 0.15, sin(a1)).normalized()
			st.set_normal(n0); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_normal(n1); st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_normal(n1); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_normal(n0); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_normal(n1); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_normal(n0); st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
	var mesh: ArrayMesh = st.commit()
	_mesh_cache["afterimage_shroud"] = mesh
	return mesh


static func _mesh_spark_shard() -> ArrayMesh:
	if _mesh_cache.has("spark_shard"):
		return _mesh_cache["spark_shard"] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0.0, 0.28, 0.0)
	var tail := Vector3(0.0, -0.18, 0.0)
	var mid_l := Vector3(-0.075, 0.05, 0.0)
	var mid_r := Vector3(0.075, 0.05, 0.0)
	var ridge_f := Vector3(0.0, 0.06, 0.032)
	var ridge_b := Vector3(0.0, 0.06, -0.032)
	var tris: Array[Array] = [
		[tip, ridge_f, mid_l], [tip, mid_r, ridge_f],
		[tip, mid_l, ridge_b], [tip, ridge_b, mid_r],
		[tail, mid_l, ridge_f], [tail, ridge_f, mid_r],
		[tail, ridge_b, mid_l], [tail, mid_r, ridge_b],
	]
	for tr: Array in tris:
		for k: int in range(3):
			var p: Vector3 = tr[k] as Vector3
			st.set_uv(Vector2(0.5 + p.x * 4.0, clampf((p.y + 0.18) / 0.46, 0.0, 1.0)))
			st.add_vertex(p)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_mesh_cache["spark_shard"] = mesh
	return mesh


static func _mesh_wood_splinter() -> ArrayMesh:
	if _mesh_cache.has("wood_splinter"):
		return _mesh_cache["wood_splinter"] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0.0, 0.24, 0.0)
	var base := Vector3(0.0, -0.20, 0.0)
	var e0 := Vector3(-0.045, 0.0, 0.018)
	var e1 := Vector3(0.045, 0.02, 0.014)
	var e2 := Vector3(0.038, -0.01, -0.022)
	var e3 := Vector3(-0.040, 0.01, -0.018)
	var tris: Array[Array] = [
		[tip, e0, e1], [tip, e1, e2], [tip, e2, e3], [tip, e3, e0],
		[base, e1, e0], [base, e2, e1], [base, e3, e2], [base, e0, e3],
	]
	for tr: Array in tris:
		for k: int in range(3):
			var p: Vector3 = tr[k] as Vector3
			st.set_uv(Vector2(0.5 + p.x * 8.0, clampf((p.y + 0.20) / 0.44, 0.0, 1.0)))
			st.add_vertex(p)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_mesh_cache["wood_splinter"] = mesh
	return mesh


static func _mesh_stone_chip() -> ArrayMesh:
	if _mesh_cache.has("stone_chip"):
		return _mesh_cache["stone_chip"] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v0 := Vector3(0.0, 0.11, 0.0)
	var v1 := Vector3(0.11, 0.02, 0.05)
	var v2 := Vector3(0.03, 0.03, -0.10)
	var v3 := Vector3(-0.10, 0.01, -0.03)
	var v4 := Vector3(-0.04, -0.02, 0.10)
	var v5 := Vector3(0.01, -0.09, 0.0)
	var tris: Array[Array] = [
		[v0, v1, v4], [v0, v4, v3], [v0, v3, v2], [v0, v2, v1],
		[v5, v4, v1], [v5, v3, v4], [v5, v2, v3], [v5, v1, v2],
	]
	for tr: Array in tris:
		for k: int in range(3):
			var p: Vector3 = tr[k] as Vector3
			st.set_uv(Vector2(0.5 + p.x * 3.5, 0.5 + p.y * 3.5))
			st.add_vertex(p)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_mesh_cache["stone_chip"] = mesh
	return mesh
