class_name WorldDrop
extends Node3D

## Physical magnetized pickup orb/chunk rendered strictly in Slime Style
## (anime_cel.gdshader / SlimeMat, zero StandardMaterial3D).

signal picked_up(drop_uid: String, item_id: String, count: int, quality: int, peer_id: int)

const MAGNET_RADIUS: float = 3.5
const PICKUP_RADIUS: float = 1.05
const DESPAWN_TIME_S: float = 600.0
const MAGNET_SPEED_MIN: float = 4.5
const MAGNET_SPEED_MAX: float = 13.5
const BOB_AMPLITUDE: float = 0.14
const BOB_SPEED: float = 2.6
const SPIN_SPEED: float = 1.8

const ORE_CHUNK_GLB: String = "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup.glb"
const AETHER_CHUNK_GLB: String = "res://assets/models/v3/e_aether_silver_ore_chunk_pickup/e_aether_silver_ore_chunk_pickup.glb"
const SLIME_MAT_PATH: String = "res://scripts/art/slime_mat.gd"
const ANIME_CEL_SHADER_PATH: String = "res://shaders/anime_cel.gdshader"
const ITEM_DB_PATH: String = "res://scripts/data/item_db.gd"

var drop_uid: String = ""
var item_id: String = ""
var count: int = 1
var quality: int = 1
var durability: float = 100.0
var age_s: float = 0.0
var magnet_delay_s: float = 0.35
var auto_free_on_pickup: bool = true

var _base_y: float = 0.0
var _picked: bool = false
var _is_magnetizing: bool = false
var _bob_phase: float = 0.0
var _visual_root: Node3D = null
var _glow_light: OmniLight3D = null
var _item_db_cache: Variant = null
var _owns_item_db: bool = false


func _ready() -> void:
	if not is_in_group(Contracts.GRP_DROP):
		add_to_group(Contracts.GRP_DROP)
	_bob_phase = float(abs(get_instance_id()) % 628) * 0.01
	if _glow_light != null and is_instance_valid(_glow_light):
		_register_light()


func _exit_tree() -> void:
	_unregister_light()
	_free_owned_db()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_owned_db()


func _free_owned_db() -> void:
	if _owns_item_db and _item_db_cache is Node:
		var n: Node = _item_db_cache
		if is_instance_valid(n) and not n.is_inside_tree():
			n.free()
	_item_db_cache = null
	_owns_item_db = false


func setup(p_item_id: String, p_count: int, p_quality: int = 1, pos: Vector3 = Vector3.ZERO) -> void:
	item_id = p_item_id.strip_edges()
	count = maxi(1, p_count)
	quality = maxi(1, p_quality)
	if drop_uid.is_empty():
		drop_uid = "drop_%d_%d" % [Time.get_ticks_usec(), randi()]
	position = pos
	_base_y = pos.y
	age_s = 0.0
	_picked = false
	_is_magnetizing = false
	if not is_in_group(Contracts.GRP_DROP):
		add_to_group(Contracts.GRP_DROP)
	_rebuild_visual()


func _get_item_def(id_str: String) -> Dictionary:
	if id_str.is_empty():
		return {}
	if _item_db_cache == null or not is_instance_valid(_item_db_cache):
		_owns_item_db = false
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree and (ml as SceneTree).root != null:
			var auto_db: Node = (ml as SceneTree).root.get_node_or_null(Contracts.AUTOLOAD_ITEMS)
			if auto_db != null:
				_item_db_cache = auto_db
		if _item_db_cache == null and ResourceLoader.exists(ITEM_DB_PATH):
			var script_res: Resource = load(ITEM_DB_PATH)
			if script_res is GDScript:
				var inst: Variant = (script_res as GDScript).new()
				if inst != null:
					if inst.has_method("ensure_loaded"):
						inst.call("ensure_loaded")
					_item_db_cache = inst
					_owns_item_db = inst is Node
	if _item_db_cache != null and _item_db_cache.has_method("get_item"):
		var raw: Variant = _item_db_cache.call("get_item", id_str)
		if raw is Dictionary:
			return raw
	return {}


func _is_rare_or_boss_drop(def: Dictionary) -> bool:
	var cat: String = str(def.get("category", "")).to_lower()
	if cat == "key" or cat == "trophy" or cat == "summon":
		return true
	if int(def.get("tier", 0)) >= 2:
		return true
	var low_id: String = item_id.to_lower()
	return (
		low_id.contains("aether")
		or low_id.contains("khafre")
		or low_id.contains("sovereign")
		or low_id.contains("sunsteel")
		or low_id.contains("obsidian")
	)


func _pick_glb_path() -> String:
	var low_id: String = item_id.to_lower()
	if (
		low_id.contains("aether_silver")
		or low_id.contains("aether_shard")
		or low_id.contains("colossus_heartstone")
		or low_id.contains("crystal")
	):
		if ResourceLoader.exists(AETHER_CHUNK_GLB):
			return AETHER_CHUNK_GLB
	if (
		low_id.contains("ore")
		or low_id == "stone"
		or low_id == "flint"
		or low_id == "coal"
		or low_id.contains("ingot")
		or low_id.contains("obsidian")
	):
		if ResourceLoader.exists(ORE_CHUNK_GLB):
			return ORE_CHUNK_GLB
	return ""


func _load_slime_mat_script() -> GDScript:
	if ResourceLoader.exists(SLIME_MAT_PATH):
		var res: Resource = load(SLIME_MAT_PATH)
		if res is GDScript:
			return res
	return null


func _make_fallback_cel_material(opts: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	if ResourceLoader.exists(ANIME_CEL_SHADER_PATH):
		var sh: Resource = load(ANIME_CEL_SHADER_PATH)
		if sh is Shader:
			mat.shader = sh
	var has_tex: bool = opts.get("albedo_tex", null) != null
	mat.set_shader_parameter("base_color", opts.get("base_color", Color.WHITE if has_tex else Color(0.55, 0.80, 0.96, 1.0)))
	mat.set_shader_parameter("use_texture", has_tex and bool(opts.get("use_texture", true)))
	if has_tex:
		mat.set_shader_parameter("albedo_tex", opts["albedo_tex"])
	mat.set_shader_parameter("albedo_saturation", float(opts.get("albedo_saturation", 1.12)))
	mat.set_shader_parameter("gloss", float(opts.get("gloss", 0.35)))
	mat.set_shader_parameter("matte_shine", float(opts.get("matte_shine", 0.45)))
	mat.set_shader_parameter("self_glow", float(opts.get("self_glow", 0.25)))
	mat.set_shader_parameter("rim_color", opts.get("rim_color", Color(0.75, 0.95, 1.0, 1.0)))
	mat.set_shader_parameter("rim_intensity", float(opts.get("rim_intensity", 0.35)))
	mat.set_shader_parameter("edge_strength", float(opts.get("edge_strength", 0.45)))
	mat.set_shader_parameter("under_fade", float(opts.get("under_fade", 0.28)))
	if opts.get("emissive_tex", null) != null:
		mat.set_shader_parameter("use_emissive_map", true)
		mat.set_shader_parameter("emissive_tex", opts["emissive_tex"])
		mat.set_shader_parameter("emissive_tint", opts.get("emissive_tint", Color.WHITE))
		mat.set_shader_parameter("emissive_strength", float(opts.get("emissive_strength", 1.0)))
	return mat


func _make_cel_material(opts: Dictionary) -> ShaderMaterial:
	var sm: GDScript = _load_slime_mat_script()
	if sm != null and sm.has_method("make_cel"):
		var res: Variant = sm.call("make_cel", opts)
		if res is ShaderMaterial:
			return res
	return _make_fallback_cel_material(opts)


func _apply_slime_to_glb(node: Node, preset: String, rim_color: Color, is_rare: bool) -> void:
	var opts: Dictionary = {
		"preset": preset,
		"rim_color": rim_color,
		"rim_intensity": 0.45 if is_rare else 0.26,
		"self_glow": 0.36 if is_rare else 0.18,
		"gloss": 0.48 if is_rare else 0.24,
		"matte_shine": 0.55 if is_rare else 0.25,
	}
	var sm: GDScript = _load_slime_mat_script()
	if sm != null and sm.has_method("apply_to_glb"):
		sm.call("apply_to_glb", node, opts)
		return
	_replace_materials_recursive(node, opts)


func _replace_materials_recursive(node: Node, opts: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node
		var mesh: Mesh = mi.mesh
		if mesh != null:
			var surf_count: int = mesh.get_surface_count()
			for s: int in range(surf_count):
				var existing: Material = mi.get_surface_override_material(s)
				if existing == null:
					existing = mesh.surface_get_material(s)
				var surf_opts: Dictionary = opts.duplicate(true)
				if existing is StandardMaterial3D:
					var std: StandardMaterial3D = existing
					if std.albedo_texture != null:
						surf_opts["albedo_tex"] = std.albedo_texture
						surf_opts["use_texture"] = true
						surf_opts["base_color"] = Color.WHITE
					else:
						surf_opts["base_color"] = std.albedo_color
						surf_opts["use_texture"] = false
					if std.emission_enabled and std.emission_texture != null:
						surf_opts["emissive_tex"] = std.emission_texture
						surf_opts["emissive_tint"] = std.emission
						surf_opts["emissive_strength"] = maxf(0.4, std.emission_energy_multiplier)
				mi.set_surface_override_material(s, _make_fallback_cel_material(surf_opts))
	for child: Node in node.get_children():
		_replace_materials_recursive(child, opts)


func _rebuild_visual() -> void:
	_unregister_light()
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "Visual"
	add_child(_visual_root)

	var def: Dictionary = _get_item_def(item_id)
	var hex_color: String = str(def.get("icon_color", "#62B8FF"))
	var tint: Color = Color.from_string(hex_color, Color(0.38, 0.72, 1.0, 1.0))
	var is_rare: bool = _is_rare_or_boss_drop(def)
	var cat: String = str(def.get("category", "")).to_lower()
	var rim_col: Color = tint.lightened(0.38)

	var glb_path: String = _pick_glb_path()
	var built_from_glb: bool = false
	if not glb_path.is_empty():
		var packed: Resource = load(glb_path)
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			if inst is Node3D:
				var glb_root: Node3D = inst
				var is_aether: bool = glb_path == AETHER_CHUNK_GLB
				var s: float = 0.48 if is_aether else 0.42
				glb_root.scale = Vector3(s, s, s)
				glb_root.position = Vector3(0.0, 0.34, 0.0)
				_apply_slime_to_glb(glb_root, "crystal" if is_aether else "stone_prop", rim_col, is_rare or is_aether)
				_visual_root.add_child(glb_root)
				built_from_glb = true

	if not built_from_glb:
		var orb_mi: MeshInstance3D = MeshInstance3D.new()
		orb_mi.name = "DropOrb"
		var is_crystal_like: bool = is_rare or cat == "key" or cat == "summon" or cat == "trophy"
		if is_crystal_like:
			var prism: SphereMesh = SphereMesh.new()
			prism.radius = 0.24
			prism.height = 0.56
			prism.radial_segments = 6
			prism.rings = 3
			orb_mi.mesh = prism
		else:
			var sphere: SphereMesh = SphereMesh.new()
			sphere.radius = 0.21
			sphere.height = 0.42
			sphere.radial_segments = 10
			sphere.rings = 6
			orb_mi.mesh = sphere
		orb_mi.position = Vector3(0.0, 0.36, 0.0)
		orb_mi.material_override = _make_cel_material({
			"base_color": tint,
			"use_texture": false,
			"gloss": 0.55 if is_rare else 0.25,
			"matte_shine": 0.65 if is_rare else 0.42,
			"highlight_size": Vector2(0.24, 0.12),
			"self_glow": 0.48 if is_rare else 0.24,
			"rim_color": rim_col,
			"rim_intensity": 0.55 if is_rare else 0.30,
			"edge_strength": 0.42,
			"under_fade": 0.24,
		})
		_visual_root.add_child(orb_mi)

		# Subtle sculpted collar ring on rare/boss orbs so they pop against cavern stone.
		if is_crystal_like:
			var halo_mi: MeshInstance3D = MeshInstance3D.new()
			halo_mi.name = "RareBand"
			var torus: TorusMesh = TorusMesh.new()
			torus.inner_radius = 0.26
			torus.outer_radius = 0.30
			torus.rings = 16
			torus.ring_segments = 6
			halo_mi.mesh = torus
			halo_mi.position = Vector3(0.0, 0.36, 0.0)
			halo_mi.rotation_degrees = Vector3(24.0, 0.0, -18.0)
			halo_mi.material_override = _make_cel_material({
				"base_color": rim_col,
				"use_texture": false,
				"self_glow": 0.72,
				"gloss": 0.65,
				"rim_color": Color.WHITE,
				"rim_intensity": 0.55,
			})
			_visual_root.add_child(halo_mi)

	# Tiny dim non-shadow OmniLight3D only for rare/boss drops.
	if is_rare:
		_glow_light = OmniLight3D.new()
		_glow_light.name = "RareGlow"
		_glow_light.position = Vector3(0.0, 0.44, 0.0)
		_glow_light.light_color = tint.lightened(0.25)
		_glow_light.light_energy = 1.05 if (cat == "key" or cat == "trophy") else 0.68
		_glow_light.omni_range = 4.4 if (cat == "key" or cat == "trophy") else 3.2
		_glow_light.shadow_enabled = false
		_glow_light.distance_fade_enabled = true
		_glow_light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
		_glow_light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
		add_child(_glow_light)
		_register_light()


func _register_light() -> void:
	if _glow_light == null or not is_instance_valid(_glow_light):
		return
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return
	var mgr: Node = tree.root.find_child("LightBudgetManager", true, false)
	if mgr != null and mgr.has_method("register_light"):
		mgr.call("register_light", _glow_light, 0, false)


func _unregister_light() -> void:
	if _glow_light != null and is_instance_valid(_glow_light):
		var tree: SceneTree = get_tree()
		if tree != null and tree.root != null:
			var mgr: Node = tree.root.find_child("LightBudgetManager", true, false)
			if mgr != null and mgr.has_method("unregister_light"):
				mgr.call("unregister_light", _glow_light)
		_glow_light.queue_free()
	_glow_light = null


func _physics_process(delta: float) -> void:
	age_s += delta
	if age_s >= DESPAWN_TIME_S:
		queue_free()
		return
	if _picked:
		return

	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.rotation.y += SPIN_SPEED * delta
		if not _is_magnetizing:
			_visual_root.position.y = sin(age_s * BOB_SPEED + _bob_phase) * BOB_AMPLITUDE

	if age_s < magnet_delay_s:
		return

	var target: Node3D = _find_nearest_player(MAGNET_RADIUS)
	if target == null:
		_is_magnetizing = false
		return

	var target_pos: Vector3 = target.global_position + Vector3(0.0, 0.9, 0.0)
	var to_target: Vector3 = target_pos - global_position
	var dist: float = to_target.length()
	if dist <= PICKUP_RADIUS:
		_complete_pickup(target)
		return

	_is_magnetizing = true
	var t: float = 1.0 - clampf(dist / MAGNET_RADIUS, 0.0, 1.0)
	var speed: float = lerpf(MAGNET_SPEED_MIN, MAGNET_SPEED_MAX, t)
	global_position += to_target.normalized() * minf(speed * delta, dist)
	if global_position.distance_to(target_pos) <= PICKUP_RADIUS:
		_complete_pickup(target)


func _find_nearest_player(max_dist: float) -> Node3D:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var best: Node3D = null
	var best_sq: float = max_dist * max_dist
	for node: Node in tree.get_nodes_in_group(Contracts.GRP_PLAYER):
		if not (node is Node3D) or not is_instance_valid(node):
			continue
		var p: Node3D = node
		var d_sq: float = global_position.distance_squared_to(p.global_position + Vector3(0.0, 0.9, 0.0))
		if d_sq <= best_sq:
			best_sq = d_sq
			best = p
	return best


func _resolve_peer_id(player_node: Node) -> int:
	if player_node == null:
		return 1
	var peer_prop: Variant = player_node.get("peer_id")
	if peer_prop is int and int(peer_prop) > 0:
		return int(peer_prop)
	if player_node.has_meta("peer_id"):
		var meta_val: Variant = player_node.get_meta("peer_id")
		if meta_val is int and int(meta_val) > 0:
			return int(meta_val)
	var auth: int = player_node.get_multiplayer_authority()
	return auth if auth > 0 else 1


func try_pickup(player_node: Node3D) -> bool:
	if _picked or player_node == null or not is_instance_valid(player_node):
		return false
	_complete_pickup(player_node)
	return true


func _complete_pickup(player_node: Node) -> void:
	if _picked:
		return
	_picked = true
	var peer_id: int = _resolve_peer_id(player_node)
	picked_up.emit(drop_uid, item_id, count, quality, peer_id)
	if auto_free_on_pickup:
		queue_free()
