class_name SlimeMat
extends RefCounted

## Abyssal Vale material factory implementing the exact Abyss Venture Slime Style:
## clean painted colour, wide soft wrap light, shadows in the object's own deeper hue,
## zero black outlines, zero inverted hulls, zero raw StandardMaterial3D on visible meshes.

const CEL_SHADER_PATH: String = "res://shaders/anime_cel.gdshader"
const HERO_CEL_SHADER_PATH: String = "res://shaders/anime_cel_hero.gdshader"

const PRESETS: Dictionary = {
	"wood": {
		"albedo_saturation": 0.86,
		"gloss": 0.0,
		"matte_shine": 0.0,
		"self_glow": 0.12,
		"edge_strength": 0.48,
		"under_fade": 0.32,
		"rim_intensity": 0.12,
	},
	"stone_prop": {
		"albedo_saturation": 0.80,
		"gloss": 0.0,
		"matte_shine": 0.0,
		"self_glow": 0.12,
		"edge_strength": 0.34,
		"under_fade": 0.28,
		"rim_intensity": 0.10,
	},
	"metal": {
		"albedo_saturation": 1.05,
		"gloss": 0.68,
		"matte_shine": 0.0,
		"highlight_size": Vector2(0.20, 0.10),
		"self_glow": 0.14,
		"edge_strength": 0.54,
		"under_fade": 0.28,
		"rim_intensity": 0.18,
	},
	"crystal": {
		"albedo_saturation": 1.16,
		"gloss": 0.0,
		"matte_shine": 0.90,
		"highlight_size": Vector2(0.18, 0.09),
		"self_glow": 0.58,
		"edge_strength": 0.42,
		"under_fade": 0.18,
		"rim_intensity": 0.26,
	},
	"organic": {
		"albedo_saturation": 1.04,
		"gloss": 0.0,
		"matte_shine": 0.0,
		"self_glow": 0.13,
		"edge_strength": 0.50,
		"under_fade": 0.30,
		"rim_intensity": 0.14,
	},
	"character": {
		"albedo_saturation": 1.10,
		"gloss": 0.0,
		"matte_shine": 0.0,
		"self_glow": 0.14,
		"edge_strength": 0.56,
		"under_fade": 0.28,
		"rim_intensity": 0.16,
	},
	"boss": {
		"albedo_saturation": 1.12,
		"gloss": 0.0,
		"matte_shine": 0.0,
		"self_glow": 0.18,
		"edge_strength": 0.58,
		"under_fade": 0.26,
		"rim_intensity": 0.24,
	},
	"fungus": {
		"albedo_saturation": 1.08,
		"gloss": 0.0,
		"matte_shine": 0.18,
		"self_glow": 0.20,
		"edge_strength": 0.46,
		"under_fade": 0.28,
		"rim_intensity": 0.20,
	},
}

const CONTACT_SHADOW_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform vec4 shadow_color : source_color = vec4(0.045, 0.065, 0.145, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.45;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float falloff = 1.0 - smoothstep(0.18, 0.98, r);
	float soft = falloff * falloff * (3.0 - 2.0 * falloff);
	ALBEDO = shadow_color.rgb;
	ALPHA = soft * strength;
}
"""

static var _cel_shader: Shader = null
static var _hero_cel_shader: Shader = null
static var _shadow_shader: Shader = null
static var _shadow_quad: QuadMesh = null
static var _tex_cache: Dictionary = {}


static func clear_caches() -> void:
	_cel_shader = null
	_hero_cel_shader = null
	_shadow_shader = null
	_shadow_quad = null
	_tex_cache.clear()


static func make_cel(opts: Dictionary = {}) -> ShaderMaterial:
	var shader: Shader = _get_cel_shader()
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.next_pass = null
	var merged: Dictionary = _merge_preset(opts)
	_apply_cel_params(mat, merged)
	return mat


static func make_hero_cel(opts: Dictionary = {}) -> ShaderMaterial:
	var shader: Shader = _get_hero_cel_shader()
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.next_pass = null
	var merged: Dictionary = _merge_preset(opts)
	_apply_cel_params(mat, merged)

	var dye_mask_tex: Texture2D = _resolve_texture(merged.get("dye_mask", null))
	if dye_mask_tex != null:
		mat.set_shader_parameter("dye_mask", dye_mask_tex)
	if merged.has("dye_cloth"):
		mat.set_shader_parameter("dye_cloth", merged["dye_cloth"])
	if merged.has("dye_cream"):
		mat.set_shader_parameter("dye_cream", merged["dye_cream"])
	if merged.has("dye_leather"):
		mat.set_shader_parameter("dye_leather", merged["dye_leather"])
	if merged.has("dye_steel"):
		mat.set_shader_parameter("dye_steel", merged["dye_steel"])
	return mat


static func apply_to_glb(node: Node, opts: Dictionary = {}) -> void:
	if node == null:
		return
	var surfaces_cfg: Dictionary = {}
	if opts.has("surfaces") and opts["surfaces"] is Dictionary:
		surfaces_cfg = opts["surfaces"] as Dictionary
	var base_opts: Dictionary = opts.duplicate()
	base_opts.erase("surfaces")
	_apply_to_glb_recursive(node, base_opts, surfaces_cfg)


static func set_hit_flash(node: Node, amount: float) -> void:
	var clamped: float = clampf(amount, 0.0, 1.0)
	_apply_instance_feedback(node, &"inst_hit_flash", &"hit_flash", clamped)


static func set_stagger_glow(node: Node, amount: float) -> void:
	var clamped: float = clampf(amount, 0.0, 1.0)
	_apply_instance_feedback(node, &"inst_stagger_glow", &"stagger_glow", clamped)


static func set_signal(
	node: Node,
	amount: float,
	color: Color = Color(1.0, 0.45, 0.10, 1.0)
) -> void:
	if node == null:
		return
	var clamped: float = clampf(amount, 0.0, 1.0)
	var inst_col := Color(color.r, color.g, color.b, 1.0 if clamped > 0.001 else 0.0)
	var mat_col := Color(color.r, color.g, color.b, 1.0)
	_apply_signal_recursive(node, clamped, inst_col, mat_col)


static func make_contact_shadow(
	radius: float = 0.75,
	strength: float = 0.45,
	tint: Color = Color(0.045, 0.065, 0.145, 1.0)
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "ContactShadow"
	mi.mesh = _get_shadow_quad()
	var diameter: float = maxf(radius, 0.05) * 2.0
	mi.scale = Vector3(diameter, diameter, 1.0)
	mi.position = Vector3(0.0, 0.015, 0.0)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	var mat := ShaderMaterial.new()
	mat.shader = _get_shadow_shader()
	mat.render_priority = -2
	mat.next_pass = null
	# Clamp away pure black so contact shadows stay cool slate-blue or deep brown.
	var safe_tint := Color(
		maxf(tint.r, 0.03),
		maxf(tint.g, 0.04),
		maxf(tint.b, 0.06),
		1.0
	)
	mat.set_shader_parameter("shadow_color", safe_tint)
	mat.set_shader_parameter("strength", clampf(strength, 0.0, 1.0))
	mi.material_override = mat
	return mi


static func _get_cel_shader() -> Shader:
	if _cel_shader == null:
		_cel_shader = load(CEL_SHADER_PATH) as Shader
	return _cel_shader


static func _get_hero_cel_shader() -> Shader:
	if _hero_cel_shader == null:
		_hero_cel_shader = load(HERO_CEL_SHADER_PATH) as Shader
	return _hero_cel_shader


static func _get_shadow_shader() -> Shader:
	if _shadow_shader == null:
		var s := Shader.new()
		s.code = CONTACT_SHADOW_SHADER_CODE
		_shadow_shader = s
	return _shadow_shader


static func _get_shadow_quad() -> QuadMesh:
	if _shadow_quad == null:
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		_shadow_quad = q
	return _shadow_quad


static func _resolve_texture(value: Variant) -> Texture2D:
	if value is Texture2D:
		return value as Texture2D
	if value is String:
		var path: String = value as String
		if path.is_empty():
			return null
		if _tex_cache.has(path):
			return _tex_cache[path] as Texture2D
		if ResourceLoader.exists(path):
			var loaded := load(path) as Texture2D
			if loaded != null:
				_tex_cache[path] = loaded
				return loaded
	return null


static func _merge_preset(opts: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var preset_name: String = str(opts.get("preset", ""))
	if not preset_name.is_empty() and PRESETS.has(preset_name):
		var preset: Dictionary = PRESETS[preset_name] as Dictionary
		for k: Variant in preset.keys():
			out[k] = preset[k]
	for k: Variant in opts.keys():
		if k != "preset":
			out[k] = opts[k]
	return out


static func _apply_cel_params(mat: ShaderMaterial, opts: Dictionary) -> void:
	var albedo_tex: Texture2D = _resolve_texture(opts.get("albedo_tex", null))
	var use_tex: bool = bool(opts["use_texture"]) if opts.has("use_texture") else (albedo_tex != null)
	if albedo_tex == null:
		use_tex = false

	# Keep base_color white whenever textured so textures are never double-tinted.
	var base_col: Color = Color.WHITE
	if opts.has("base_color") and opts["base_color"] is Color:
		base_col = opts["base_color"] as Color
	elif use_tex:
		base_col = Color.WHITE

	mat.set_shader_parameter("base_color", base_col)
	mat.set_shader_parameter("use_texture", use_tex)
	if albedo_tex != null:
		mat.set_shader_parameter("albedo_tex", albedo_tex)

	var metal_tex: Texture2D = _resolve_texture(opts.get("metallic_tex", null))
	var use_metal_map: bool = bool(opts["use_metallic_map"]) if opts.has("use_metallic_map") else (metal_tex != null)
	if metal_tex == null:
		use_metal_map = false
	mat.set_shader_parameter("use_metallic_map", use_metal_map)
	if metal_tex != null:
		mat.set_shader_parameter("metallic_tex", metal_tex)

	var em_tex: Texture2D = _resolve_texture(opts.get("emissive_tex", null))
	var use_em_map: bool = bool(opts["use_emissive_map"]) if opts.has("use_emissive_map") else (em_tex != null)
	if em_tex == null:
		use_em_map = false
	mat.set_shader_parameter("use_emissive_map", use_em_map)
	if em_tex != null:
		mat.set_shader_parameter("emissive_tex", em_tex)
	if opts.has("emissive_strength"):
		mat.set_shader_parameter("emissive_strength", clampf(float(opts["emissive_strength"]), 0.0, 4.0))
	elif use_em_map:
		mat.set_shader_parameter("emissive_strength", 1.0)

	var direct_keys: Array[String] = [
		"albedo_saturation",
		"gloss",
		"matte_shine",
		"highlight_size",
		"self_glow",
		"rim_color",
		"rim_intensity",
		"light_gain",
		"edge_strength",
		"under_fade",
		"map_mode",
		"map_center",
		"map_size",
		"map_tile",
		"emissive_tint",
		"emissive_cover",
		"signal_color",
		"signal",
		"hit_flash",
		"hit_flash_color",
		"stagger_glow",
		"stagger_glow_color",
	]
	for key: String in direct_keys:
		if opts.has(key):
			mat.set_shader_parameter(key, opts[key])


static func _apply_to_glb_recursive(node: Node, base_opts: Dictionary, surfaces_cfg: Dictionary) -> void:
	if node is MeshInstance3D and node.name != "ContactShadow":
		var mi := node as MeshInstance3D
		if mi.material_override != null:
			if mi.material_override is ShaderMaterial:
				(mi.material_override as ShaderMaterial).next_pass = null
			else:
				mi.material_override = _convert_material(mi.material_override, base_opts)

		if mi.mesh != null:
			var array_mesh: ArrayMesh = mi.mesh as ArrayMesh
			for si: int in range(mi.mesh.get_surface_count()):
				var active_mat: Material = mi.get_surface_override_material(si)
				if active_mat == null:
					active_mat = mi.mesh.surface_get_material(si)

				var surf_opts: Dictionary = base_opts
				var has_surf_override: bool = false
				var merged_surf: Dictionary = {}
				if surfaces_cfg.has(si) and surfaces_cfg[si] is Dictionary:
					merged_surf = base_opts.duplicate()
					_dict_merge_into(merged_surf, surfaces_cfg[si] as Dictionary)
					has_surf_override = true
				elif array_mesh != null:
					var sname: String = array_mesh.surface_get_name(si)
					if not sname.is_empty() and surfaces_cfg.has(sname) and surfaces_cfg[sname] is Dictionary:
						merged_surf = base_opts.duplicate()
						_dict_merge_into(merged_surf, surfaces_cfg[sname] as Dictionary)
						has_surf_override = true
				if not has_surf_override and surfaces_cfg.has(String(mi.name)) and surfaces_cfg[String(mi.name)] is Dictionary:
					merged_surf = base_opts.duplicate()
					_dict_merge_into(merged_surf, surfaces_cfg[String(mi.name)] as Dictionary)
					has_surf_override = true
				if has_surf_override:
					surf_opts = merged_surf

				if active_mat is ShaderMaterial:
					var existing := active_mat as ShaderMaterial
					existing.next_pass = null
					if has_surf_override:
						_apply_cel_params(existing, _merge_preset(surf_opts))
					continue

				var converted: ShaderMaterial = _convert_material(active_mat, surf_opts)
				mi.set_surface_override_material(si, converted)

		if base_opts.has("cast_shadow"):
			mi.cast_shadow = int(base_opts["cast_shadow"]) as GeometryInstance3D.ShadowCastingSetting

	for child: Node in node.get_children():
		_apply_to_glb_recursive(child, base_opts, surfaces_cfg)


static func _convert_material(orig: Material, opts: Dictionary) -> ShaderMaterial:
	var build_opts: Dictionary = _merge_preset(opts)
	if orig is BaseMaterial3D:
		var bm := orig as BaseMaterial3D
		if not build_opts.has("albedo_tex") and bm.albedo_texture != null:
			build_opts["albedo_tex"] = bm.albedo_texture
		var has_tex: bool = _resolve_texture(build_opts.get("albedo_tex", null)) != null
		if not build_opts.has("base_color"):
			# Keep textured surfaces pure white so embedded textures are multiplied once.
			build_opts["base_color"] = Color.WHITE if has_tex else Color(bm.albedo_color.r, bm.albedo_color.g, bm.albedo_color.b, 1.0)
		if bm.metallic > 0.0:
			if not build_opts.has("metallic_tex") and bm.metallic_texture != null:
				build_opts["metallic_tex"] = bm.metallic_texture
			elif bm.metallic > 0.35 and not opts.has("gloss"):
				build_opts["gloss"] = maxf(float(build_opts.get("gloss", 0.0)), clampf(bm.metallic * 0.72, 0.0, 0.80))
		if bm.emission_enabled or (bm.emission_texture != null and bm.emission_energy_multiplier > 0.01):
			if bm.emission_texture != null and not build_opts.has("emissive_tex"):
				build_opts["emissive_tex"] = bm.emission_texture
				build_opts["use_emissive_map"] = true
			if not build_opts.has("emissive_tint"):
				build_opts["emissive_tint"] = bm.emission
			if not build_opts.has("emissive_strength"):
				var em_pow: float = bm.emission_energy_multiplier if bm.emission_energy_multiplier > 0.01 else 1.0
				build_opts["emissive_strength"] = clampf(em_pow, 0.0, 4.0)
			if bm.emission_texture == null and bm.emission.get_luminance() > 0.05 and not opts.has("self_glow"):
				build_opts["self_glow"] = maxf(float(build_opts.get("self_glow", 0.13)), 0.35)
	if bool(build_opts.get("hero_cel", false)):
		return make_hero_cel(build_opts)
	return make_cel(build_opts)


static func _dict_merge_into(target: Dictionary, overlay: Dictionary) -> void:
	for k: Variant in overlay.keys():
		target[k] = overlay[k]


static func _apply_instance_feedback(
	node: Node,
	inst_param: StringName,
	mat_param: StringName,
	value: float
) -> void:
	if node == null:
		return
	if node is MeshInstance3D and node.name != "ContactShadow":
		var mi := node as MeshInstance3D
		if _uses_hero_shader(mi):
			_set_hero_mat_param(mi, mat_param, value)
		else:
			mi.set_instance_shader_parameter(inst_param, value)
	for child: Node in node.get_children():
		_apply_instance_feedback(child, inst_param, mat_param, value)


static func _apply_signal_recursive(
	node: Node,
	amount: float,
	inst_color: Color,
	mat_color: Color
) -> void:
	if node is MeshInstance3D and node.name != "ContactShadow":
		var mi := node as MeshInstance3D
		if _uses_hero_shader(mi):
			_set_hero_mat_param(mi, &"signal", amount)
			_set_hero_mat_param(mi, &"signal_color", mat_color)
		else:
			mi.set_instance_shader_parameter(&"inst_signal", amount)
			mi.set_instance_shader_parameter(&"inst_signal_color", inst_color)
	for child: Node in node.get_children():
		_apply_signal_recursive(child, amount, inst_color, mat_color)


static func _uses_hero_shader(mi: MeshInstance3D) -> bool:
	if mi.material_override is ShaderMaterial:
		var sm := mi.material_override as ShaderMaterial
		if sm.shader != null and sm.shader.resource_path == HERO_CEL_SHADER_PATH:
			return true
	if mi.mesh != null:
		for si: int in range(mi.mesh.get_surface_count()):
			var active: Material = mi.get_active_material(si)
			if active is ShaderMaterial:
				var sm := active as ShaderMaterial
				if sm.shader != null and sm.shader.resource_path == HERO_CEL_SHADER_PATH:
					return true
	return false


static func _set_hero_mat_param(mi: MeshInstance3D, param: StringName, value: Variant) -> void:
	if mi.material_override is ShaderMaterial:
		var sm := mi.material_override as ShaderMaterial
		if sm.shader != null and sm.shader.resource_path == HERO_CEL_SHADER_PATH:
			sm.set_shader_parameter(param, value)
	if mi.mesh != null:
		for si: int in range(mi.mesh.get_surface_count()):
			var active: Material = mi.get_active_material(si)
			if active is ShaderMaterial:
				var sm := active as ShaderMaterial
				if sm.shader != null and sm.shader.resource_path == HERO_CEL_SHADER_PATH:
					sm.set_shader_parameter(param, value)
