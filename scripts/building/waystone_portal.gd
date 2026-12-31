class_name WaystonePortal
extends Node3D

## Paired stone-arch waystone portal using Abyss Venture's swirling portal_vortex.gdshader
## framed inside carved storybook stone voussoirs (never a plain glowing disc or black outline).
## Pairs with any other WaystonePortal sharing the same `portal_tag` inside `WorldState.portals`.

signal tag_changed(portal_uid: String, new_tag: String)
signal link_state_changed(is_linked: bool, partner_uid: String)
signal player_teleported(player: Node, dest: Vector3, tag: String)

const VORTEX_SHADER_PATH: String = "res://shaders/portal_vortex.gdshader"
const NOISE_TEX_PATH: String = "res://assets/textures/floor1/f1_shared_noise.png"
const STONE_TRIM_TEX_PATH: String = "res://assets/textures/floor1/nb3_trim_albedo.png"
const STONE_WALL_TEX_PATH: String = "res://assets/textures/floor1/nb3_wall_albedo.png"

const ORE_ITEM_IDS: Array[String] = [
	"copper_ore",
	"aether_silver_ore",
	"sunsteel_ore",
	"obsidian_gold",
]

const ARCH_OPEN_HALF_W: float = 1.25
const ARCH_CENTER_Y: float = 1.85
const ARCH_OPEN_HALF_H: float = 1.55

@export var portal_uid: String = ""
@export var portal_tag: String = ""
## Defaults to true for fun 10h co-op playtesting; set false for strict Valheim ore rules.
@export var allow_ore_teleport: bool = true
@export var teleport_cooldown_s: float = 1.5
@export var exit_offset_m: float = 2.0
@export var build_visuals_on_ready: bool = true

@export var deep_color: Color = Color(0.010, 0.040, 0.115, 1.0)
@export var mid_color: Color = Color(0.030, 0.330, 0.500, 1.0)
@export var bright_color: Color = Color(0.30, 0.92, 1.0, 1.0)
@export var white_color: Color = Color(0.86, 1.0, 1.0, 1.0)

var _is_linked: bool = false
var _partner_uid: String = ""
var _partner_pos: Vector3 = Vector3.ZERO
var _partner_yaw_deg: float = 0.0
var _swirl_time: float = 0.0
var _cooldown_remaining: float = 0.0

var _visual_root: Node3D = null
var _vortex_mesh: MeshInstance3D = null
var _vortex_mat: ShaderMaterial = null
var _portal_light: OmniLight3D = null
var _rune_mats: Array[ShaderMaterial] = []


func _init() -> void:
	if portal_uid.is_empty():
		portal_uid = _generate_uid()


func _ready() -> void:
	if not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	if portal_uid.is_empty():
		portal_uid = _generate_uid()
	if build_visuals_on_ready:
		_rebuild_visuals()
	_sync_visuals()


func _process(delta: float) -> void:
	tick(delta)


func _exit_tree() -> void:
	_unregister_light()


## Advances swirl shader animation and teleport cooldown safely (headless-safe).
func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if _cooldown_remaining > 0.0:
		_cooldown_remaining = maxf(0.0, _cooldown_remaining - delta)
	_swirl_time = fmod(_swirl_time + delta, 1000.0)
	if _vortex_mat != null:
		_vortex_mat.set_shader_parameter("t", _swirl_time)
	if _portal_light != null and is_instance_valid(_portal_light) and _is_linked:
		_portal_light.light_energy = 1.9 + 0.30 * sin(_swirl_time * 2.4)


func set_tag(tag: String, world_state: WorldState = null) -> void:
	if portal_uid.is_empty():
		portal_uid = _generate_uid()
	var clean: String = tag.strip_edges()
	portal_tag = clean
	if world_state != null:
		register_in_world(world_state)
	tag_changed.emit(portal_uid, portal_tag)


func register_in_world(world_state: WorldState) -> void:
	if world_state == null:
		return
	if portal_uid.is_empty():
		portal_uid = _generate_uid()
	var p: Vector3 = _get_world_pos()
	world_state.portals[portal_uid] = {
		"tag": portal_tag,
		"pos": [p.x, p.y, p.z],
		"yaw": rotation_degrees.y,
	}
	refresh_link(world_state)


func unregister_from_world(world_state: WorldState) -> void:
	if world_state == null:
		return
	world_state.portals.erase(portal_uid)
	_set_linked_state(false, "", Vector3.ZERO, 0.0)


func refresh_link(world_state: WorldState) -> bool:
	if world_state == null or portal_tag.is_empty():
		_set_linked_state(false, "", Vector3.ZERO, 0.0)
		return false
	var pair: Dictionary = world_state.get_portal_pair(portal_tag, portal_uid)
	if pair.is_empty():
		_set_linked_state(false, "", Vector3.ZERO, 0.0)
		return false
	var raw_pos: Variant = pair.get("pos", [0.0, 0.0, 0.0])
	var dest_base: Vector3 = _array_to_vec3(raw_pos)
	var dest_yaw: float = WorldState.sanitize_finite_float(pair.get("yaw", 0.0), 0.0, -36000.0, 36000.0)
	_set_linked_state(true, str(pair.get("uid", "")), dest_base, dest_yaw)
	return true


func is_linked() -> bool:
	return _is_linked


func get_partner_uid() -> String:
	return _partner_uid


func get_partner_dest() -> Vector3:
	if not _is_linked:
		return Vector3.ZERO
	var yaw_rad: float = deg_to_rad(_partner_yaw_deg)
	var forward := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
	return _partner_pos + forward * maxf(0.0, exit_offset_m)


func can_player_teleport(player: Variant) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if allow_ore_teleport:
		return true
	var inv: Variant = _extract_inventory(player)
	if inv == null:
		return true
	return not _inventory_has_ore(inv)


## Attempts to teleport `player` to the paired portal sharing `portal_tag`.
## Returns `{"ok": bool, "dest": Vector3, "tag": String, "reason": String}`.
func try_teleport(player: Variant, world_state: WorldState = null) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"dest": Vector3.ZERO,
		"tag": portal_tag,
		"reason": "",
	}
	if player == null or not is_instance_valid(player):
		result["reason"] = "invalid_player"
		return result
	if portal_tag.is_empty():
		result["reason"] = "no_tag"
		return result
	if world_state != null:
		refresh_link(world_state)
	if not _is_linked:
		result["reason"] = "unlinked"
		return result
	if _cooldown_remaining > 0.0:
		result["reason"] = "cooldown"
		return result
	if not allow_ore_teleport and not can_player_teleport(player):
		result["reason"] = "ore_blocked"
		return result

	var dest: Vector3 = get_partner_dest()
	if player.has_method("teleport_to"):
		player.call("teleport_to", dest)
	elif player is Node3D:
		var node3d: Node3D = player as Node3D
		if node3d.is_inside_tree():
			node3d.global_position = dest
		else:
			node3d.position = dest
		if node3d is CharacterBody3D:
			(node3d as CharacterBody3D).velocity = Vector3.ZERO

	_cooldown_remaining = maxf(0.0, teleport_cooldown_s)
	result["ok"] = true
	result["dest"] = dest
	result["reason"] = "ok"
	if player is Node:
		player_teleported.emit(player as Node, dest, portal_tag)
	return result


func to_dict() -> Dictionary:
	var p: Vector3 = _get_world_pos()
	return {
		"portal_uid": portal_uid,
		"tag": portal_tag,
		"pos": [p.x, p.y, p.z],
		"yaw": rotation_degrees.y,
		"allow_ore_teleport": allow_ore_teleport,
	}


func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	var uid_str: String = str(d.get("portal_uid", "")).strip_edges()
	if not uid_str.is_empty():
		portal_uid = uid_str
	portal_tag = str(d.get("tag", portal_tag)).strip_edges()
	if d.has("allow_ore_teleport"):
		allow_ore_teleport = bool(d.get("allow_ore_teleport", true))
	if d.has("pos"):
		var pos_v: Vector3 = _array_to_vec3(d.get("pos", [0.0, 0.0, 0.0]))
		if is_inside_tree():
			global_position = pos_v
		else:
			position = pos_v
	if d.has("yaw"):
		rotation_degrees.y = WorldState.sanitize_finite_float(d.get("yaw", 0.0), 0.0, -36000.0, 36000.0)


func _set_linked_state(linked: bool, partner_uid: String, partner_pos: Vector3, partner_yaw_deg: float) -> void:
	var changed: bool = (_is_linked != linked or _partner_uid != partner_uid)
	_is_linked = linked
	_partner_uid = partner_uid
	_partner_pos = partner_pos
	_partner_yaw_deg = partner_yaw_deg
	_sync_visuals()
	if changed:
		link_state_changed.emit(_is_linked, _partner_uid)


func _extract_inventory(player: Variant) -> Variant:
	if player.has_method("get_inventory"):
		return player.call("get_inventory")
	if player is Object:
		var inv_var: Variant = (player as Object).get("inventory")
		if inv_var != null:
			return inv_var
	return null


func _inventory_has_ore(inv: Variant) -> bool:
	if inv == null:
		return false
	if inv.has_method("has_item"):
		for ore_id: String in ORE_ITEM_IDS:
			if bool(inv.call("has_item", ore_id, 1)):
				return true
	if inv is Object:
		var slots_var: Variant = (inv as Object).get("slots")
		if slots_var is Array:
			for entry: Variant in (slots_var as Array):
				if entry is Dictionary:
					var id_str: String = str((entry as Dictionary).get("item_id", "")).strip_edges().to_lower()
					var cnt: int = int((entry as Dictionary).get("count", 0))
					if cnt > 0 and (id_str.ends_with("_ore") or ORE_ITEM_IDS.has(id_str)):
						return true
	return false


func _get_world_pos() -> Vector3:
	return global_position if is_inside_tree() else position


func _array_to_vec3(raw: Variant) -> Vector3:
	if raw is Vector3:
		var v: Vector3 = raw as Vector3
		return v if v.is_finite() else Vector3.ZERO
	if raw is Array:
		var arr: Array = raw as Array
		if arr.size() >= 3:
			return Vector3(
				WorldState.sanitize_finite_float(arr[0], 0.0),
				WorldState.sanitize_finite_float(arr[1], 0.0),
				WorldState.sanitize_finite_float(arr[2], 0.0)
			)
	return Vector3.ZERO


func _generate_uid() -> String:
	return "portal_%d_%d" % [Time.get_ticks_usec(), abs(randi())]


func _rebuild_visuals() -> void:
	_unregister_light()
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "WaystonePortalVisuals"
	add_child(_visual_root)
	_vortex_mesh = null
	_vortex_mat = null
	_portal_light = null
	_rune_mats.clear()

	var trim_mat: ShaderMaterial = SlimeMat.make_cel({
		"preset": "stone_prop",
		"albedo_tex": STONE_TRIM_TEX_PATH,
		"map_mode": 2,
		"map_tile": 0.48,
		"edge_strength": 0.34,
		"under_fade": 0.28,
		"rim_color": Color(0.54, 0.88, 0.96, 1.0),
		"rim_intensity": 0.16,
	})
	var plinth_mat: ShaderMaterial = SlimeMat.make_cel({
		"preset": "stone_prop",
		"albedo_tex": STONE_WALL_TEX_PATH,
		"map_mode": 2,
		"map_tile": 0.42,
		"edge_strength": 0.32,
	})

	# Stepped stone plinth dais.
	var plinth := MeshInstance3D.new()
	var p_box := BoxMesh.new()
	p_box.size = Vector3(4.1, 0.34, 1.9)
	plinth.mesh = p_box
	plinth.position = Vector3(0.0, 0.17, 0.0)
	plinth.material_override = plinth_mat
	_visual_root.add_child(plinth)

	# Carved stone pillars & glowing rune inlays framing the arch opening.
	for side: float in [-1.0, 1.0]:
		var pillar := MeshInstance3D.new()
		var pil_box := BoxMesh.new()
		pil_box.size = Vector3(0.56, 2.25, 0.68)
		pillar.mesh = pil_box
		pillar.position = Vector3(side * (ARCH_OPEN_HALF_W + 0.28), 1.46, 0.0)
		pillar.material_override = trim_mat
		_visual_root.add_child(pillar)

		var cap := MeshInstance3D.new()
		var cap_box := BoxMesh.new()
		cap_box.size = Vector3(0.72, 0.20, 0.82)
		cap.mesh = cap_box
		cap.position = Vector3(side * (ARCH_OPEN_HALF_W + 0.28), 2.52, 0.0)
		cap.material_override = plinth_mat
		_visual_root.add_child(cap)

		var rune := MeshInstance3D.new()
		var r_box := BoxMesh.new()
		r_box.size = Vector3(0.10, 0.72, 0.04)
		rune.mesh = r_box
		rune.position = Vector3(side * (ARCH_OPEN_HALF_W + 0.28), 1.55, 0.35)
		var r_mat: ShaderMaterial = SlimeMat.make_cel({
			"preset": "crystal",
			"base_color": mid_color,
			"rim_color": bright_color,
			"self_glow": 0.20,
		})
		rune.material_override = r_mat
		_visual_root.add_child(rune)
		_rune_mats.append(r_mat)

	# Semicircular arch ring of 9 beveled stone voussoir blocks + keystone.
	var voussoir_count: int = 9
	var arch_r: float = ARCH_OPEN_HALF_W + 0.26
	for i: int in range(voussoir_count):
		var frac: float = float(i) / float(voussoir_count - 1)
		var ang: float = lerpf(PI, 0.0, frac)
		var is_keystone: bool = (i == 4)
		var block := MeshInstance3D.new()
		var b_mesh := BoxMesh.new()
		b_mesh.size = Vector3(0.56 if is_keystone else 0.48, 0.62 if is_keystone else 0.48, 0.78 if is_keystone else 0.68)
		block.mesh = b_mesh
		block.position = Vector3(cos(ang) * arch_r, 2.38 + sin(ang) * (arch_r * 0.78), 0.0)
		block.rotation.z = ang - PI * 0.5
		block.material_override = plinth_mat if is_keystone else trim_mat
		_visual_root.add_child(block)

	# Swirling portal vortex membrane inside the stone arch frame (portal_vortex.gdshader).
	var vortex := MeshInstance3D.new()
	vortex.name = "PortalVortex"
	var quad := QuadMesh.new()
	quad.size = Vector2(ARCH_OPEN_HALF_W * 2.15, ARCH_OPEN_HALF_H * 2.12)
	vortex.mesh = quad
	vortex.position = Vector3(0.0, ARCH_CENTER_Y, 0.0)
	vortex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vortex.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	if ResourceLoader.exists(VORTEX_SHADER_PATH):
		var sh: Shader = load(VORTEX_SHADER_PATH) as Shader
		if sh != null:
			_vortex_mat = ShaderMaterial.new()
			_vortex_mat.shader = sh
			_vortex_mat.next_pass = null
			_vortex_mat.set_shader_parameter("noise_tex", BiomeMaterials.make_noise_texture())
			_vortex_mat.set_shader_parameter("t", _swirl_time)
			_vortex_mat.set_shader_parameter("deep_color", deep_color)
			_vortex_mat.set_shader_parameter("mid_color", mid_color)
			_vortex_mat.set_shader_parameter("bright_color", bright_color)
			_vortex_mat.set_shader_parameter("white_color", white_color)
			_vortex_mat.set_shader_parameter("energy", 2.05)
			_vortex_mat.set_shader_parameter("swirl_speed", 0.62)
			_vortex_mat.set_shader_parameter("core_dark", 0.55)
			_vortex_mat.set_shader_parameter("stretch", Vector2(1.0, 0.88))
			_vortex_mat.set_shader_parameter("unbound", false)
			vortex.material_override = _vortex_mat
	_visual_root.add_child(vortex)
	_vortex_mesh = vortex

	var light := OmniLight3D.new()
	light.name = "PortalGlowLight"
	light.position = Vector3(0.0, ARCH_CENTER_Y, 0.45)
	light.light_color = bright_color
	light.light_energy = 0.0
	light.omni_range = 11.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	_visual_root.add_child(light)
	_portal_light = light
	_register_light()

	var shadow: MeshInstance3D = SlimeMat.make_contact_shadow(2.2, 0.78, Color(0.04, 0.07, 0.14, 1.0))
	shadow.position = Vector3(0.0, 0.015, 0.0)
	_visual_root.add_child(shadow)


func _sync_visuals() -> void:
	if _vortex_mesh != null and is_instance_valid(_vortex_mesh):
		_vortex_mesh.visible = _is_linked
	if _vortex_mat != null:
		_vortex_mat.set_shader_parameter("energy", 2.05 if _is_linked else 0.0)
		_vortex_mat.set_shader_parameter("swirl_speed", 0.62 if _is_linked else 0.0)
	if _portal_light != null and is_instance_valid(_portal_light):
		_portal_light.visible = _is_linked
		_portal_light.light_energy = 1.9 if _is_linked else 0.0
	for r_mat: ShaderMaterial in _rune_mats:
		if _is_linked:
			r_mat.set_shader_parameter("base_color", bright_color)
			r_mat.set_shader_parameter("self_glow", 0.85)
			r_mat.set_shader_parameter("rim_intensity", 0.48)
		else:
			r_mat.set_shader_parameter("base_color", mid_color.darkened(0.35))
			r_mat.set_shader_parameter("self_glow", 0.16)
			r_mat.set_shader_parameter("rim_intensity", 0.14)


func _register_light() -> void:
	if _portal_light == null or not is_instance_valid(_portal_light) or not is_inside_tree():
		return
	var mgr: Node = get_tree().get_first_node_in_group(&"light_budget_manager")
	if mgr != null and mgr.has_method("register_light"):
		mgr.call("register_light", _portal_light, 3, false)


func _unregister_light() -> void:
	if _portal_light == null or not is_instance_valid(_portal_light) or not is_inside_tree():
		return
	var mgr: Node = get_tree().get_first_node_in_group(&"light_budget_manager")
	if mgr != null and mgr.has_method("unregister_light"):
		mgr.call("unregister_light", _portal_light)
