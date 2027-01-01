extends SceneTree
## Studio 3D item-icon renderer (Godot 4.8 Vulkan Forward+).
## Renders 128x128 transparent RGBA PNG icons into res://assets/textures/icons/items/
## using strictly Slime-Style cel shaders (zero black outlines, zero StandardMaterial3D),
## three-point anime studio lighting (warm key, cool azure fill, tier-colored rim),
## generous orthogonal framing + pixel-accurate tight alpha recenter (10% padding).
##
## Run:
##   xvfb-run -a -s "-screen 0 512x512x24" /home/antigravity/.local/bin/godot \
##     --rendering-driver vulkan --path /home/antigravity/abyss_survival \
##     -s res://tools/render_item_icons.gd [-- --only=id1,id2]

const OUT_DIR: String = "res://assets/textures/icons/items/"
const RENDER_RES: int = 384
const FINAL_RES: int = 128
const TARGET_FILL: float = 0.80 # 10% padding on every edge
const ALPHA_THRESHOLD: float = 0.04

const SlimeMatScript := preload("res://scripts/art/slime_mat.gd")
const BuildPieceScript := preload("res://scripts/building/build_piece.gd")

const TIER_RIM_COLORS: Dictionary = {
	0: Color(0.95, 0.89, 0.78, 1.0),
	1: Color(1.00, 0.76, 0.49, 1.0),
	2: Color(0.49, 0.92, 1.00, 1.0),
	3: Color(1.00, 0.89, 0.49, 1.0),
}

var _vp: SubViewport
var _pivot: Node3D
var _cam: Camera3D
var _rim_light: DirectionalLight3D
var _key_light: DirectionalLight3D
var _fill_light: DirectionalLight3D


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	RenderingServer.set_default_clear_color(Color(0.0, 0.0, 0.0, 0.0))

	var only_filter: PackedStringArray = _parse_only_filter()
	_setup_studio()

	var jobs: Array[Dictionary] = _build_jobs()
	var rendered: int = 0
	var skipped: int = 0
	var failed: int = 0

	for job: Dictionary in jobs:
		var out_name: String = str(job["name"])
		if not only_filter.is_empty() and not only_filter.has(out_name):
			skipped += 1
			continue
		var ok: bool = await _render_job(job)
		if ok:
			rendered += 1
		else:
			failed += 1
			push_warning("ICON_RENDER_FAIL: %s" % out_name)

	print("[ICON_STUDIO] rendered=%d skipped=%d failed=%d total_jobs=%d out=%s" % [
		rendered, skipped, failed, jobs.size(), ProjectSettings.globalize_path(OUT_DIR)
	])
	quit(0 if failed == 0 else 1)


func _parse_only_filter() -> PackedStringArray:
	var out := PackedStringArray()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			var raw: String = arg.substr(7).strip_edges()
			if not raw.is_empty():
				for tok: String in raw.split(",", false):
					out.append(tok.strip_edges())
	return out


func _setup_studio() -> void:
	_vp = SubViewport.new()
	_vp.name = "IconStudioViewport"
	_vp.size = Vector2i(RENDER_RES, RENDER_RES)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.handle_input_locally = false
	_vp.gui_disable_input = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	get_root().add_child(_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.85, 0.96, 1.0)
	env.ambient_light_energy = 0.52
	env.glow_enabled = false
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)

	# Three-point anime studio lighting (warm upper-left key, cool azure fill, tier rim).
	_key_light = DirectionalLight3D.new()
	_key_light.name = "StudioKey"
	_key_light.light_color = Color(1.0, 0.96, 0.89, 1.0)
	_key_light.light_energy = 1.48
	_key_light.shadow_enabled = false
	_key_light.rotation_degrees = Vector3(-34.0, 32.0, 0.0)
	_vp.add_child(_key_light)

	_fill_light = DirectionalLight3D.new()
	_fill_light.name = "StudioFill"
	_fill_light.light_color = Color(0.58, 0.80, 1.0, 1.0)
	_fill_light.light_energy = 0.65
	_fill_light.shadow_enabled = false
	_fill_light.rotation_degrees = Vector3(18.0, -142.0, 0.0)
	_vp.add_child(_fill_light)

	_rim_light = DirectionalLight3D.new()
	_rim_light.name = "StudioRim"
	_rim_light.light_color = TIER_RIM_COLORS[1]
	_rim_light.light_energy = 0.92
	_rim_light.shadow_enabled = false
	_rim_light.rotation_degrees = Vector3(-28.0, 158.0, 0.0)
	_vp.add_child(_rim_light)

	_cam = Camera3D.new()
	_cam.name = "StudioCam"
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.current = true
	_cam.near = 0.05
	_cam.far = 100.0
	_cam.position = Vector3(0.0, 0.0, 6.0)
	_vp.add_child(_cam)

	_pivot = Node3D.new()
	_pivot.name = "SubjectPivot"
	_vp.add_child(_pivot)


func _render_job(job: Dictionary) -> bool:
	for c: Node in _pivot.get_children():
		_pivot.remove_child(c)
		c.queue_free()

	var tier: int = clampi(int(job.get("tier", 1)), 0, 3)
	_rim_light.light_color = TIER_RIM_COLORS[tier]

	var subject: Node3D = _build_subject(job)
	if subject == null:
		return false

	# Reset pivot transform before computing local centering.
	_pivot.transform = Transform3D.IDENTITY
	_pivot.add_child(subject)

	# Apply orientation rotation around origin so framing measures true posed silhouette.
	# Apply screen-plane tilt_z LAST so weapons/tools rotated around Y lean diagonally across the camera view.
	var rot_deg: Vector3 = job.get("rot_deg", Vector3.ZERO) as Vector3
	var tilt_z: float = float(job.get("tilt_z", 0.0))
	var base_basis := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	var tilt_basis := Basis(Vector3.BACK, deg_to_rad(tilt_z))
	subject.transform = Transform3D(tilt_basis * base_basis, Vector3.ZERO)

	# Compute tight AABB in world space from actual mesh vertices.
	var bounds: AABB = _compute_vertex_aabb(subject, job.get("y_clip_min", -9999.0), job.get("y_clip_max", 9999.0))
	if bounds.size.length_squared() < 1e-6:
		return false

	var center: Vector3 = bounds.position + bounds.size * 0.5
	subject.position -= center

	# If armor/subregion vertical clip requested, shift slightly? Bounds already reflects clip.
	var max_xy: float = maxf(bounds.size.x, bounds.size.y)
	var depth: float = maxf(bounds.size.z, 0.5)
	_cam.size = maxf(max_xy * 1.38, 0.15)
	_cam.position = Vector3(0.0, 0.0, depth * 1.8 + 4.0)
	_cam.near = 0.05
	_cam.far = depth * 4.0 + 16.0

	# Wait 3 frames so Vulkan Forward+ flushes scene state and renders crisp fresh frame.
	await process_frame
	await process_frame
	await process_frame

	var tex: ViewportTexture = _vp.get_texture()
	if tex == null:
		return false
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return false
	img.convert(Image.FORMAT_RGBA8)

	var cropped: Image = _tight_alpha_recenter(img, FINAL_RES, TARGET_FILL)
	var save_path: String = ProjectSettings.globalize_path(OUT_DIR + str(job["name"]) + ".png")
	var err: Error = cropped.save_png(save_path)
	return err == OK


func _build_subject(job: Dictionary) -> Node3D:
	var kind: String = str(job.get("kind", "glb"))
	match kind:
		"glb":
			var path: String = str(job["path"])
			if not ResourceLoader.exists(path):
				push_warning("Missing GLB: %s" % path)
				return null
			var packed: Resource = load(path)
			if not (packed is PackedScene):
				return null
			var inst: Node = (packed as PackedScene).instantiate()
			if not (inst is Node3D):
				inst.queue_free()
				return null
			var root := inst as Node3D
			_strip_lights_recursive(root)
			_apply_job_materials(root, job)
			return root
		"build_piece":
			var pid: String = str(job["piece_id"])
			var bp: Node = BuildPieceScript.new()
			bp.call("configure", "icon", pid, 0, 1.0, {}, true, false)
			var vis: Node = bp.get_node_or_null("VisualRoot")
			if vis is Node3D:
				bp.remove_child(vis)
				bp.free()
				_strip_lights_recursive(vis)
				if job.has("mat_opts"):
					SlimeMatScript.apply_to_glb(vis, job["mat_opts"] as Dictionary)
				return vis as Node3D
			bp.free()
			return null
		"ingot":
			return _build_ingot_mesh(job)
		"lantern":
			return _build_lantern_mesh(job)
		"armor":
			return _build_armor_subject(job)
	return null


func _build_armor_subject(job: Dictionary) -> Node3D:
	var path: String = str(job["path"])
	if not ResourceLoader.exists(path):
		push_warning("Missing armor GLB: %s" % path)
		return null
	var packed: Resource = load(path)
	if not (packed is PackedScene):
		return null
	var raw: Node = (packed as PackedScene).instantiate()
	var root := Node3D.new()
	var set_name: String = str(job["set_name"])
	var is_metal: bool = bool(job.get("is_metal", true))
	var tier: int = clampi(int(job.get("tier", 1)), 0, 3)

	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(raw, meshes)
	for orig: MeshInstance3D in meshes:
		if orig.mesh == null:
			continue
		var mname: String = String(orig.name).to_lower()
		var is_cape: bool = mname.contains("cape")
		var prefix: String = "res://assets/models/gear/armour/%s%s" % [set_name, "_cape" if is_cape else ""]
		var opts: Dictionary = {
			"preset": "metal" if (is_metal and not is_cape) else "organic",
			"albedo_tex": prefix + "_albedo.png",
			"self_glow": 0.24,
			"rim_color": TIER_RIM_COLORS[tier],
			"rim_intensity": 0.28,
		}
		var m_path: String = prefix + "_metal.png"
		var g_path: String = prefix + "_glow.png"
		if ResourceLoader.exists(m_path) and not is_cape:
			opts["metallic_tex"] = m_path
		if ResourceLoader.exists(g_path):
			opts["emissive_tex"] = g_path
			opts["emissive_strength"] = 0.72
		var clean_mi := MeshInstance3D.new()
		clean_mi.name = orig.name
		clean_mi.mesh = orig.mesh
		# Keep un-skinned bind pose in meter units so armor stands upright cleanly without Skeleton3D 0.01 scale trap.
		clean_mi.skin = null
		clean_mi.skeleton = NodePath("")
		clean_mi.material_override = SlimeMatScript.make_cel(opts)
		root.add_child(clean_mi)

	raw.free()
	return root


func _collect_mesh_instances(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for ch: Node in node.get_children():
		_collect_mesh_instances(ch, out)


func _apply_job_materials(root: Node3D, job: Dictionary) -> void:
	var opts: Dictionary = (job.get("mat_opts", {}) as Dictionary).duplicate(true)
	if not opts.has("preset"):
		opts["preset"] = "metal"
	if not opts.has("rim_intensity"):
		opts["rim_intensity"] = 0.22
	var tier: int = clampi(int(job.get("tier", 1)), 0, 3)
	if not opts.has("rim_color"):
		opts["rim_color"] = TIER_RIM_COLORS[tier]

	# Dynamic planar front mapping for flat-pictured weapons (aether_silver_longsword, ruinwake_greatsword).
	if int(opts.get("map_mode", 0)) == 1:
		var local_ab: AABB = _compute_local_mesh_aabb(root)
		var c: Vector3 = local_ab.position + local_ab.size * 0.5
		opts["map_center"] = c
		opts["map_size"] = Vector2(maxf(local_ab.size.x, 0.05), maxf(local_ab.size.y, 0.05))

	if bool(job.get("force_override", false)):
		var mat: ShaderMaterial = SlimeMatScript.make_cel(opts)
		_override_all_meshes(root, mat)
	else:
		SlimeMatScript.apply_to_glb(root, opts)
		# Double-check meshes with 0 embedded materials (e.g. sunsteel_blade, kingsfall, armors).
		if opts.has("albedo_tex"):
			_fill_null_surface_materials(root, opts)


func _override_all_meshes(node: Node, mat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = mat
	for ch: Node in node.get_children():
		_override_all_meshes(ch, mat)


func _fill_null_surface_materials(node: Node, opts: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si: int in range(mi.mesh.get_surface_count()):
				var active: Material = mi.get_surface_override_material(si)
				if active == null:
					active = mi.mesh.surface_get_material(si)
				if active == null or not (active is ShaderMaterial):
					mi.set_surface_override_material(si, SlimeMatScript.make_cel(opts))
	for ch: Node in node.get_children():
		_fill_null_surface_materials(ch, opts)


func _strip_lights_recursive(node: Node) -> void:
	var to_remove: Array[Node] = []
	for ch: Node in node.get_children():
		if ch is Light3D:
			to_remove.append(ch)
		else:
			_strip_lights_recursive(ch)
	for n: Node in to_remove:
		node.remove_child(n)
		n.queue_free()


func _build_ingot_mesh(job: Dictionary) -> Node3D:
	var root := Node3D.new()
	var col: Color = job.get("color", Color(0.84, 0.54, 0.30)) as Color
	var rim: Color = job.get("rim", Color(1.0, 0.85, 0.62)) as Color
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1) # Crisp flat facets per face (no blobby smooth shading!)
	# Trapezoidal beveled smelter ingot bar (top narrower than bottom).
	var bx: float = 0.50; var bz: float = 0.25
	var tx: float = 0.35; var tz: float = 0.15; var h: float = 0.22
	var b0 := Vector3(-bx, 0, -bz); var b1 := Vector3(bx, 0, -bz)
	var b2 := Vector3(bx, 0, bz);   var b3 := Vector3(-bx, 0, bz)
	var t0 := Vector3(-tx, h, -tz); var t1 := Vector3(tx, h, -tz)
	var t2 := Vector3(tx, h, tz);   var t3 := Vector3(-tx, h, tz)
	# Godot outward CCW winding verified against bar center (0, h*0.5, 0):
	var ctr := Vector3(0.0, h * 0.5, 0.0)
	_quad_out(st, b0, b1, t1, t0, ctr) # Back (-Z)
	_quad_out(st, b1, b2, t2, t1, ctr) # Right (+X)
	_quad_out(st, b2, b3, t3, t2, ctr) # Front (+Z)
	_quad_out(st, b3, b0, t0, t3, ctr) # Left (-X)
	_quad_out(st, t0, t1, t2, t3, ctr) # Top (+Y)
	_quad_out(st, b3, b2, b1, b0, ctr) # Bottom (-Y)
	var bar_mesh: ArrayMesh = st.commit()

	var mat: ShaderMaterial = SlimeMatScript.make_cel({
		"preset": "metal",
		"base_color": col,
		"gloss": 0.78,
		"self_glow": 0.20,
		"edge_strength": 0.56,
		"under_fade": 0.36,
		"rim_color": rim,
		"rim_intensity": 0.34,
	})
	# Crisp stacked trio pyramid (2 side-by-side base bars + 1 angled bar on top).
	var b_left := MeshInstance3D.new()
	b_left.mesh = bar_mesh
	b_left.material_override = mat
	b_left.position = Vector3(-0.04, 0.0, -0.28)
	root.add_child(b_left)

	var b_right := MeshInstance3D.new()
	b_right.mesh = bar_mesh
	b_right.material_override = mat
	b_right.position = Vector3(0.06, 0.0, 0.28)
	root.add_child(b_right)

	var top := MeshInstance3D.new()
	top.mesh = bar_mesh
	top.material_override = mat
	top.position = Vector3(0.0, 0.22, 0.0)
	top.rotation_degrees = Vector3(0.0, 12.0, 0.0)
	root.add_child(top)
	return root


func _build_lantern_mesh(job: Dictionary) -> Node3D:
	var root := Node3D.new()
	var frame_col: Color = job.get("frame_color", Color(0.46, 0.34, 0.24)) as Color
	var glow_col: Color = job.get("glow_color", Color(1.0, 0.68, 0.28)) as Color
	var frame_mat: ShaderMaterial = SlimeMatScript.make_cel({
		"preset": "metal",
		"base_color": frame_col,
		"gloss": 0.65,
		"rim_intensity": 0.20,
	})
	var glass_mat: ShaderMaterial = SlimeMatScript.make_cel({
		"preset": "crystal",
		"base_color": glow_col,
		"self_glow": 0.88,
		"matte_shine": 0.92,
		"rim_color": glow_col.lightened(0.35),
		"rim_intensity": 0.42,
	})
	var base := _cyl(0.22, 0.24, 0.10, 6, frame_mat, Vector3(0.0, 0.05, 0.0))
	var core := _cyl(0.15, 0.17, 0.34, 6, glass_mat, Vector3(0.0, 0.27, 0.0))
	var cap := _cyl(0.07, 0.27, 0.14, 6, frame_mat, Vector3(0.0, 0.51, 0.0))
	var knob := _cyl(0.04, 0.06, 0.07, 6, frame_mat, Vector3(0.0, 0.61, 0.0))
	root.add_child(base)
	root.add_child(core)
	root.add_child(cap)
	root.add_child(knob)
	for i: int in range(3):
		var a: float = float(i) * TAU / 3.0
		var rib := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.032, 0.36, 0.032)
		rib.mesh = bm
		rib.material_override = frame_mat
		rib.position = Vector3(cos(a) * 0.19, 0.27, sin(a) * 0.19)
		root.add_child(rib)
	return root


func _cyl(top_r: float, bot_r: float, h: float, segs: int, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	return mi


func _quad_out(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ctr: Vector3) -> void:
	var face_mid: Vector3 = (a + b + c + d) * 0.25
	var out_dir: Vector3 = face_mid - ctr
	# Godot 4 front faces use CW winding so (c - a).cross(b - a) points outward.
	var n: Vector3 = (c - a).cross(b - a)
	if n.dot(out_dir) < 0.0:
		n = -n
		n = n.normalized()
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(b)
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(d)
		st.set_normal(n); st.add_vertex(c)
	else:
		n = n.normalized()
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(b)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(d)


func _compute_local_mesh_aabb(node: Node) -> AABB:
	var state := {"valid": false, "min": Vector3(1e9, 1e9, 1e9), "max": Vector3(-1e9, -1e9, -1e9)}
	_accum_aabb(node, Transform3D.IDENTITY, state, -9999.0, 9999.0)
	if not bool(state["valid"]):
		return AABB()
	var mn: Vector3 = state["min"]
	var mx: Vector3 = state["max"]
	return AABB(mn, mx - mn)


func _compute_vertex_aabb(root: Node3D, y_min_clip: float, y_max_clip: float) -> AABB:
	var state := {"valid": false, "min": Vector3(1e9, 1e9, 1e9), "max": Vector3(-1e9, -1e9, -1e9)}
	_accum_aabb(root, root.transform, state, y_min_clip, y_max_clip)
	if not bool(state["valid"]):
		return AABB()
	var mn: Vector3 = state["min"]
	var mx: Vector3 = state["max"]
	return AABB(mn, mx - mn)


func _accum_aabb(node: Node, xf: Transform3D, state: Dictionary, y_min_clip: float, y_max_clip: float) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null and mi.name != "ContactShadow":
			for si: int in range(mi.mesh.get_surface_count()):
				var arrs: Array = mi.mesh.surface_get_arrays(si)
				if arrs.size() <= Mesh.ARRAY_VERTEX:
					continue
				var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
				var n: int = verts.size()
				if n == 0:
					continue
				var step: int = maxi(1, n / 4000)
				for idx: int in range(0, n, step):
					var p: Vector3 = xf * verts[idx]
					if p.y < y_min_clip or p.y > y_max_clip:
						continue
					var mn: Vector3 = state["min"]
					var mx: Vector3 = state["max"]
					mn.x = minf(mn.x, p.x); mn.y = minf(mn.y, p.y); mn.z = minf(mn.z, p.z)
					mx.x = maxf(mx.x, p.x); mx.y = maxf(mx.y, p.y); mx.z = maxf(mx.z, p.z)
					state["min"] = mn
					state["max"] = mx
					state["valid"] = true
	for ch: Node in node.get_children():
		if ch is Node3D:
			_accum_aabb(ch, xf * (ch as Node3D).transform, state, y_min_clip, y_max_clip)
		else:
			_accum_aabb(ch, xf, state, y_min_clip, y_max_clip)


func _tight_alpha_recenter(src: Image, out_size: int, fill_ratio: float) -> Image:
	var w: int = src.get_width()
	var h: int = src.get_height()
	var min_x: int = w
	var min_y: int = h
	var max_x: int = -1
	var max_y: int = -1
	for y: int in range(h):
		for x: int in range(w):
			if src.get_pixel(x, y).a > ALPHA_THRESHOLD:
				if x < min_x: min_x = x
				if y < min_y: min_y = y
				if x > max_x: max_x = x
				if y > max_y: max_y = y
	if max_x < min_x or max_y < min_y:
		var empty := Image.create(out_size, out_size, false, Image.FORMAT_RGBA8)
		empty.fill(Color(0.0, 0.0, 0.0, 0.0))
		return empty

	var bw: int = max_x - min_x + 1
	var bh: int = max_y - min_y + 1
	var max_dim: int = maxi(bw, bh)
	var square_side: int = maxi(8, int(ceil(float(max_dim) / fill_ratio)))
	var canvas := Image.create(square_side, square_side, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.0, 0.0, 0.0, 0.0))
	var dst_x: int = (square_side - bw) / 2
	var dst_y: int = (square_side - bh) / 2
	canvas.blit_rect(src, Rect2i(min_x, min_y, bw, bh), Vector2i(dst_x, dst_y))
	canvas.resize(out_size, out_size, Image.INTERPOLATE_LANCZOS)
	return canvas


func _build_jobs() -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []

	# 1. All 19 Baku weapons, tools & shields (assets/models/weapons/*.glb).
	# Rotate Y=-90 puts cutting edge flat in X-Y plane; tilt_z applies diagonal screen-plane lean LAST!
	var baku_axes: Array[Array] = [
		["axe_flint", 1, "organic"],
		["axe_copper", 1, "metal"],
		["axe_aether", 2, "metal"],
		["axe_sunsteel", 3, "metal"],
	]
	for e: Array in baku_axes:
		jobs.append({
			"name": e[0], "kind": "glb", "tier": e[1],
			"path": "res://assets/models/weapons/%s.glb" % e[0],
			"rot_deg": Vector3(0.0, -90.0, 0.0), "tilt_z": -36.0,
			"mat_opts": {"preset": e[2], "self_glow": 0.21},
		})

	var baku_knives: Array[Array] = [
		["knife_flint", 1, "organic"],
		["knife_copper", 1, "metal"],
		["knife_aether", 2, "metal"],
		["knife_sunsteel", 3, "metal"],
	]
	for e: Array in baku_knives:
		jobs.append({
			"name": e[0], "kind": "glb", "tier": e[1],
			"path": "res://assets/models/weapons/%s.glb" % e[0],
			"rot_deg": Vector3(0.0, -90.0, 0.0), "tilt_z": -42.0,
			"mat_opts": {"preset": e[2], "self_glow": 0.21},
		})

	var baku_spears: Array[Array] = [
		["spear_flint", 1, "organic"],
		["spear_copper", 1, "metal"],
		["spear_aether", 2, "metal"],
		["spear_sunsteel", 3, "metal"],
	]
	for e: Array in baku_spears:
		jobs.append({
			"name": e[0], "kind": "glb", "tier": e[1],
			"path": "res://assets/models/weapons/%s.glb" % e[0],
			"rot_deg": Vector3(0.0, -90.0, 0.0), "tilt_z": -44.0,
			"mat_opts": {"preset": e[2], "self_glow": 0.24},
		})

	var baku_tools: Array[Array] = [
		["pickaxe_flint", 1, "organic"],
		["pickaxe_aether", 2, "metal"],
		["pickaxe_sunsteel", 3, "metal"],
		["build_hammer", 0, "wood"],
	]
	for e: Array in baku_tools:
		jobs.append({
			"name": e[0], "kind": "glb", "tier": e[1],
			"path": "res://assets/models/weapons/%s.glb" % e[0],
			"rot_deg": Vector3(0.0, -90.0, 0.0), "tilt_z": -34.0,
			"mat_opts": {"preset": e[2], "self_glow": 0.20},
		})

	var baku_shields: Array[Array] = [
		["shield_wood_buckler", 1, "wood"],
		["shield_copper_round", 1, "metal"],
		["shield_frost_aegis", 3, "metal"],
	]
	for e: Array in baku_shields:
		jobs.append({
			"name": e[0], "kind": "glb", "tier": e[1],
			"path": "res://assets/models/weapons/%s.glb" % e[0],
			"rot_deg": Vector3(10.0, -18.0, 0.0),
			"mat_opts": {"preset": e[2], "self_glow": 0.20},
		})

	# 2. Extra v3 swords, shields, cleaver, halberd, club & bow.
	jobs.append({
		"name": "SM_HeroLongsword_v3", "kind": "glb", "tier": 1,
		"path": "res://assets/models/v3/gear/SM_HeroLongsword_v3.glb",
		"rot_deg": Vector3.ZERO, "tilt_z": -42.0,
		"mat_opts": {"preset": "metal", "gloss": 0.65, "self_glow": 0.20},
	})
	jobs.append({
		"name": "aether_silver_longsword", "kind": "glb", "tier": 2,
		"path": "res://assets/models/v3/aether_silver_longsword/aether_silver_longsword.glb",
		"rot_deg": Vector3(0.0, 0.0, 180.0), "tilt_z": -42.0,
		"force_override": true,
		"mat_opts": {
			"preset": "metal",
			"albedo_tex": "res://assets/models/v3/aether_silver_longsword/aether_silver_longsword_front.png",
			"map_mode": 1, "gloss": 0.62, "self_glow": 0.24,
			"rim_color": Color(0.56, 0.90, 1.0, 1.0), "rim_intensity": 0.30,
		},
	})
	jobs.append({
		"name": "ruinwake_greatsword", "kind": "glb", "tier": 2,
		"path": "res://assets/models/v3/ruinwake_greatsword/ruinwake_greatsword.glb",
		"rot_deg": Vector3(0.0, 0.0, 180.0), "tilt_z": -42.0,
		"force_override": true,
		"mat_opts": {
			"preset": "metal",
			"albedo_tex": "res://assets/models/v3/ruinwake_greatsword/ruinwake_greatsword_front.png",
			"map_mode": 1, "gloss": 0.62, "self_glow": 0.25,
			"rim_color": Color(0.45, 0.96, 0.80, 1.0), "rim_intensity": 0.30,
		},
	})
	jobs.append({
		"name": "sunsteel_blade", "kind": "glb", "tier": 3,
		"path": "res://assets/models/v3/sunsteel_blade/sunsteel_blade.glb",
		"rot_deg": Vector3(0.0, 0.0, 180.0), "tilt_z": -42.0,
		"force_override": true,
		"mat_opts": {
			"preset": "metal",
			"albedo_tex": "res://assets/models/v3/sunsteel_blade/sunsteel_blade_albedo.png",
			"metallic_tex": "res://assets/models/v3/sunsteel_blade/sunsteel_blade_metal.png",
			"emissive_tex": "res://assets/models/v3/sunsteel_blade/sunsteel_blade_em.png",
			"emissive_tint": Color(1.0, 0.84, 0.44, 1.0),
			"emissive_strength": 0.85,
			"self_glow": 0.22,
			"rim_color": Color(1.0, 0.88, 0.56, 1.0), "rim_intensity": 0.32,
		},
	})
	jobs.append({
		"name": "kingsfall", "kind": "glb", "tier": 3,
		"path": "res://assets/models/v3/weapons_extra/kingsfall.glb",
		"rot_deg": Vector3(0.0, 0.0, 180.0), "tilt_z": -42.0,
		"force_override": true,
		"mat_opts": {
			"preset": "metal",
			"albedo_tex": "res://assets/models/v3/weapons_extra/kingsfall_albedo.png",
			"metallic_tex": "res://assets/models/v3/weapons_extra/kingsfall_metal.png",
			"emissive_tex": "res://assets/models/v3/weapons_extra/kingsfall_em.png",
			"emissive_tint": Color(0.48, 0.94, 0.86, 1.0),
			"emissive_strength": 0.90,
			"self_glow": 0.24,
			"rim_color": Color(0.55, 0.96, 0.88, 1.0), "rim_intensity": 0.32,
		},
	})
	jobs.append({
		"name": "dagger", "kind": "glb", "tier": 2,
		"path": "res://assets/models/v3/weapons_extra/dagger.glb",
		"rot_deg": Vector3(0.0, 90.0, 0.0), "tilt_z": 42.0,
		"mat_opts": {"preset": "metal", "gloss": 0.68, "self_glow": 0.22},
	})
	jobs.append({
		"name": "SM_GoblinTowerShield_v3", "kind": "glb", "tier": 2,
		"path": "res://assets/models/v3/weapons_extra/SM_GoblinTowerShield_v3.glb",
		"rot_deg": Vector3(10.0, -18.0, 0.0),
		"force_override": true,
		"mat_opts": {
			"preset": "metal",
			"albedo_tex": "res://assets/models/v3/weapons_extra/SM_GoblinTowerShield_v3_goblin_tower_shield_albedo.png",
			"metallic_tex": "res://assets/models/v3/weapons_extra/goblin_tower_shield_metallic.png",
			"emissive_tex": "res://assets/models/v3/weapons_extra/goblin_tower_shield_emissive.png",
			"emissive_strength": 0.60,
			"self_glow": 0.18,
		},
	})
	jobs.append({
		"name": "SM_HeroShield_v3", "kind": "glb", "tier": 2,
		"path": "res://assets/models/v3/gear/SM_HeroShield_v3.glb",
		"rot_deg": Vector3(10.0, 162.0, 0.0), # Front azure emblem faces +Z camera.
		"mat_opts": {"preset": "metal", "gloss": 0.55, "self_glow": 0.22},
	})
	jobs.append({
		"name": "SM_GoblinCleaver_v3", "kind": "glb", "tier": 1,
		"path": "res://assets/models/v3/gear/SM_GoblinCleaver_v3.glb",
		"rot_deg": Vector3(0.0, -90.0, 0.0), "tilt_z": -36.0,
		"mat_opts": {"preset": "metal", "gloss": 0.45, "self_glow": 0.20},
	})
	jobs.append({
		"name": "khafre_halberd", "kind": "glb", "tier": 3,
		"path": "res://assets/models/v3/khafre/khafre_halberd.glb",
		"rot_deg": Vector3.ZERO, "tilt_z": -42.0,
		"force_override": true,
		"mat_opts": {
			"preset": "metal",
			"albedo_tex": "res://assets/models/v3/khafre/khafre_halberd_albedo.png",
			"metallic_tex": "res://assets/models/v3/khafre/khafre_halberd_metallic.png",
			"emissive_tex": "res://assets/models/v3/khafre/khafre_halberd_emissive.png",
			"emissive_tint": Color(1.0, 0.86, 0.48, 1.0),
			"emissive_strength": 0.90,
			"self_glow": 0.22,
		},
	})
	jobs.append({
		"name": "SM_GoblinWarlordClub_v3", "kind": "glb", "tier": 0,
		"path": "res://assets/models/v3/goblin_warlord/SM_GoblinWarlordClub_v3.glb",
		"rot_deg": Vector3.ZERO, "tilt_z": -40.0,
		"mat_opts": {"preset": "stone_prop", "self_glow": 0.20},
	})
	jobs.append({
		"name": "SM_GoblinBow_v3", "kind": "glb", "tier": 1,
		"path": "res://assets/models/v3/gear/SM_GoblinBow_v3.glb",
		"rot_deg": Vector3(0.0, -82.0, 0.0), "tilt_z": -34.0,
		"mat_opts": {"preset": "wood", "self_glow": 0.22},
	})

	# 3. Three Gliders (steep top-front soaring angle showcases sculpted wingspan).
	for gt: Array in [["glider_t1", 1, "wood"], ["glider_t2", 2, "organic"], ["glider_t3", 3, "metal"]]:
		jobs.append({
			"name": gt[0], "kind": "glb", "tier": gt[1],
			"path": "res://assets/models/props/%s.glb" % gt[0],
			"rot_deg": Vector3(56.0, -18.0, 0.0), "tilt_z": -10.0,
			"mat_opts": {"preset": gt[2], "self_glow": 0.22},
		})

	# 4. Ore, rock & crystal chunks (faceted f_ore_chunk_pickup for flint/stone/coal/copper/sunsteel).
	jobs.append({
		"name": "ore_flint", "kind": "glb", "tier": 1,
		"path": "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup.glb",
		"rot_deg": Vector3(20.0, 48.0, 0.0), "tilt_z": 12.0, "force_override": true,
		"mat_opts": {
			"preset": "stone_prop", "base_color": Color(0.50, 0.58, 0.68),
			"albedo_tex": "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup_tile.png",
			"map_mode": 2, "map_tile": 1.8, "gloss": 0.26, "self_glow": 0.22,
		},
	})
	jobs.append({
		"name": "ore_stone", "kind": "glb", "tier": 0,
		"path": "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup.glb",
		"rot_deg": Vector3(14.0, -32.0, 0.0), "tilt_z": -10.0, "force_override": true,
		"mat_opts": {
			"preset": "stone_prop", "base_color": Color(0.76, 0.76, 0.74),
			"albedo_tex": "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup_tile.png",
			"map_mode": 2, "map_tile": 1.6, "self_glow": 0.22,
		},
	})
	jobs.append({
		"name": "ore_copper", "kind": "glb", "tier": 1,
		"path": "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup.glb",
		"rot_deg": Vector3(20.0, -26.0, 0.0), "tilt_z": 12.0, "force_override": true,
		"mat_opts": {
			"preset": "metal", "base_color": Color(0.92, 0.56, 0.34),
			"albedo_tex": "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup_tile.png",
			"map_mode": 2, "map_tile": 1.6, "gloss": 0.48, "self_glow": 0.22,
		},
	})
	jobs.append({
		"name": "ore_aether_silver", "kind": "glb", "tier": 2,
		"path": "res://assets/models/v3/e_aether_silver_ore_chunk_pickup/e_aether_silver_ore_chunk_pickup.glb",
		"rot_deg": Vector3(18.0, 26.0, 0.0), "tilt_z": -14.0, "force_override": true,
		"mat_opts": {
			"preset": "metal",
			"albedo_tex": "res://assets/models/v3/e_aether_silver_ore_chunk_pickup/e_aether_silver_ore_chunk_pickup_albedo.png",
			"emissive_tex": "res://assets/models/v3/e_aether_silver_ore_chunk_pickup/e_aether_silver_ore_chunk_pickup_em.png",
			"emissive_tint": Color(0.45, 0.90, 1.0), "emissive_strength": 0.72,
			"gloss": 0.60, "self_glow": 0.24,
		},
	})
	jobs.append({
		"name": "ore_sunsteel", "kind": "glb", "tier": 3,
		"path": "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup.glb",
		"rot_deg": Vector3(22.0, 34.0, 0.0), "tilt_z": -12.0, "force_override": true,
		"mat_opts": {
			"preset": "metal", "base_color": Color(1.0, 0.80, 0.38),
			"albedo_tex": "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup_tile.png",
			"map_mode": 2, "map_tile": 1.6, "gloss": 0.68, "self_glow": 0.28,
		},
	})
	jobs.append({
		"name": "ore_crystal", "kind": "glb", "tier": 2,
		"path": "res://assets/models/arena/terraced/T_CrystalCluster.glb",
		"rot_deg": Vector3(12.0, -24.0, 0.0), "force_override": true,
		"mat_opts": {
			"preset": "crystal", "base_color": Color(0.42, 0.86, 1.0),
			"self_glow": 0.56, "matte_shine": 0.92, "rim_color": Color(0.75, 0.96, 1.0), "rim_intensity": 0.42,
		},
	})
	jobs.append({
		"name": "ore_coal", "kind": "glb", "tier": 1,
		"path": "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup.glb",
		"rot_deg": Vector3(22.0, 12.0, 0.0), "tilt_z": 18.0, "force_override": true,
		"mat_opts": {
			"preset": "stone_prop", "base_color": Color(0.30, 0.32, 0.38),
			"albedo_tex": "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup_tile.png",
			"map_mode": 2, "map_tile": 1.7, "gloss": 0.34, "self_glow": 0.22,
			"rim_color": Color(0.74, 0.82, 0.94), "rim_intensity": 0.32,
		},
	})
	jobs.append({
		"name": "ore_obsidian", "kind": "glb", "tier": 3,
		"path": "res://assets/models/arena/terraced/T_CrystalCluster.glb",
		"rot_deg": Vector3(14.0, 28.0, 0.0), "tilt_z": -6.0, "force_override": true,
		"mat_opts": {
			"preset": "crystal", "base_color": Color(0.46, 0.34, 0.62),
			"self_glow": 0.42, "matte_shine": 0.90, "rim_color": Color(1.0, 0.80, 0.40), "rim_intensity": 0.45,
		},
	})

	# Smelted ingots, hip lanterns, domed chest.
	jobs.append({"name": "ingot_copper", "kind": "ingot", "tier": 1, "rot_deg": Vector3(24.0, -34.0, 0.0), "color": Color(0.86, 0.52, 0.28), "rim": Color(1.0, 0.82, 0.58)})
	jobs.append({"name": "ingot_aether_silver", "kind": "ingot", "tier": 2, "rot_deg": Vector3(24.0, -34.0, 0.0), "color": Color(0.72, 0.88, 0.98), "rim": Color(0.55, 0.94, 1.0)})
	jobs.append({"name": "ingot_sunsteel", "kind": "ingot", "tier": 3, "rot_deg": Vector3(24.0, -34.0, 0.0), "color": Color(0.98, 0.78, 0.32), "rim": Color(1.0, 0.94, 0.60)})
	jobs.append({"name": "ingot_gilded_alloy", "kind": "ingot", "tier": 3, "rot_deg": Vector3(24.0, -34.0, 0.0), "color": Color(0.96, 0.64, 0.20), "rim": Color(1.0, 0.88, 0.54)})

	jobs.append({"name": "lantern_t1", "kind": "lantern", "tier": 1, "rot_deg": Vector3(14.0, -22.0, 0.0), "frame_color": Color(0.46, 0.34, 0.24), "glow_color": Color(1.0, 0.66, 0.26)})
	jobs.append({"name": "lantern_t2", "kind": "lantern", "tier": 2, "rot_deg": Vector3(14.0, -22.0, 0.0), "frame_color": Color(0.32, 0.48, 0.50), "glow_color": Color(0.34, 0.96, 0.72)})
	jobs.append({"name": "lantern_t3", "kind": "lantern", "tier": 3, "rot_deg": Vector3(14.0, -22.0, 0.0), "frame_color": Color(0.58, 0.42, 0.20), "glow_color": Color(1.0, 0.76, 0.24)})
	jobs.append({
		"name": "chest_domed", "kind": "glb", "tier": 1,
		"path": "res://assets/models/arena/terraced/T_DomedChest.glb",
		"rot_deg": Vector3(20.0, -28.0, 0.0), "force_override": true,
		"mat_opts": {"preset": "wood", "base_color": Color(0.62, 0.44, 0.28), "self_glow": 0.20, "rim_color": Color(1.0, 0.82, 0.52), "rim_intensity": 0.28},
	})

	# 5. All 17 Baku Build Station & Structural GLBs (assets/models/props/*.glb).
	var prop_jobs: Array[Array] = [
		["workbench", 1, "wood", Vector3(22.0, -32.0, 0.0)],
		["forge", 1, "stone_prop", Vector3(22.0, -32.0, 0.0)],
		["smelter", 1, "stone_prop", Vector3(20.0, -28.0, 0.0)],
		["kiln", 1, "stone_prop", Vector3(18.0, -26.0, 0.0)],
		["cooking_spit", 0, "wood", Vector3(20.0, -28.0, 0.0)],
		["bed", 1, "wood", Vector3(28.0, -34.0, 0.0)],
		["camp_chair", 0, "wood", Vector3(20.0, -34.0, 0.0)],
		["standing_brazier", 1, "metal", Vector3(18.0, -24.0, 0.0)],
		["wall_torch", 0, "wood", Vector3(14.0, -38.0, 0.0)],
		["trophy_shrine", 2, "stone_prop", Vector3(20.0, -28.0, 0.0)],
		["wood_floor", 0, "wood", Vector3(38.0, -36.0, 0.0)],
		["wood_wall", 0, "wood", Vector3(16.0, 148.0, 0.0)],
		["wood_door", 0, "wood", Vector3(16.0, -28.0, 0.0)],
		["wood_roof_26", 0, "wood", Vector3(30.0, -34.0, 0.0)],
		["stone_floor", 1, "stone_prop", Vector3(38.0, -36.0, 0.0)],
		["stone_wall", 1, "stone_prop", Vector3(18.0, -32.0, 0.0)],
		["stone_arch", 1, "stone_prop", Vector3(18.0, -28.0, 0.0)],
	]
	for p: Array in prop_jobs:
		jobs.append({
			"name": p[0], "kind": "glb", "tier": p[1],
			"path": "res://assets/models/props/%s.glb" % p[0],
			"rot_deg": p[3],
			"mat_opts": {"preset": p[2], "self_glow": 0.20},
		})

	# 6. Remaining 19 procedural BuildPiece IDs so ALL 36 build pieces have crisp 3D icons!
	var proc_pieces: Array[Array] = [
		["wood_half_wall", 0, Vector3(22.0, -32.0, 0.0)],
		["wood_window_wall", 0, Vector3(18.0, -32.0, 0.0)],
		["wood_pillar", 0, Vector3(16.0, -30.0, 0.0)],
		["wood_beam", 0, Vector3(26.0, -32.0, 0.0)],
		["wood_stair", 0, Vector3(26.0, -34.0, 0.0)],
		["wood_roof_45", 0, Vector3(22.0, -40.0, 0.0)],
		["wood_ridge", 0, Vector3(26.0, -32.0, 0.0)],
		["stone_pillar", 1, Vector3(16.0, -30.0, 0.0)],
		["stone_stair", 1, Vector3(26.0, -34.0, 0.0)],
		["campfire", 0, Vector3(32.0, -26.0, 0.0)],
		["chopping_block", 1, Vector3(26.0, -30.0, 0.0)],
		["tanning_rack", 1, Vector3(18.0, -30.0, 0.0)],
		["bellows", 1, Vector3(24.0, -30.0, 0.0)],
		["aether_anvil", 2, Vector3(24.0, -32.0, 0.0)],
		["blast_furnace", 2, Vector3(20.0, -28.0, 0.0)],
		["artisan_bench", 3, Vector3(22.0, -32.0, 0.0)],
		["storage_chest", 1, Vector3(22.0, -30.0, 0.0)],
		["banner", 1, Vector3(14.0, -24.0, 0.0)],
		["waystone_portal", 2, Vector3(16.0, -24.0, 0.0)],
	]
	for pp: Array in proc_pieces:
		jobs.append({
			"name": pp[0], "kind": "build_piece", "piece_id": pp[0], "tier": pp[1],
			"rot_deg": pp[2],
		})

	# 7. Six unskinned bind-pose 3D Armor set torso/bust previews (assets/models/gear/armour/*.glb).
	var armors: Array[Array] = [
		["armor_barkwarden", "barkwarden", 1, false],
		["armor_sanctum", "sanctum", 1, true],
		["armor_matriarch", "matriarch", 2, false],
		["armor_aether", "aether", 2, true],
		["armor_nightmantle", "nightmantle", 3, true],
		["armor_sandking", "sandking", 3, true],
	]
	for a: Array in armors:
		jobs.append({
			"name": a[0], "kind": "armor", "set_name": a[1], "tier": a[2], "is_metal": a[3],
			"path": "res://assets/models/gear/armour/%s.glb" % a[1],
			"rot_deg": Vector3(8.0, -22.0, 0.0),
		})

	return jobs
