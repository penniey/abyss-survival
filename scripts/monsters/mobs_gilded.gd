class_name MobsGilded
extends RefCounted

## Static factory builders for Biome 2 (GILDED — Frostbound Peaks) monsters & wildlife.
## All sculpted guardians (sentinel, scarab, falcon, khopesh, shield) are retinted at runtime
## into crisp Frost-Forged Glacial Guardians (frosted sapphire-steel, pale ice-white cloth/chitin,
## icy cyan glow & subtle frost-gold trim) paired with the sculpted Baku Frost Wolf predator.
## Uses Abyss Venture Slime Style exclusively (SlimeMat.apply_to_glb / anime_cel.gdshader):
## zero black outlines, zero inverted hulls, zero StandardMaterial3D on visible meshes.

const _CRYPT_DIR: String = "res://assets/models/v3/crypt/"

const _FROST_WOLF_GLB: String = "res://assets/models/fauna/frost_wolf.glb"
const _FROST_WOLF_NATIVE_HEIGHT_M: float = 1.50
const _FROST_WOLF_TARGET_HEIGHT_M: float = 1.50

const _SENTINEL_GLB: String = _CRYPT_DIR + "sentinel.glb"
const _SENTINEL_ALBEDO: String = _CRYPT_DIR + "sentinel_albedo.png"
const _SENTINEL_EMISSIVE: String = _CRYPT_DIR + "sentinel_emissive.png"
const _SENTINEL_METALLIC: String = _CRYPT_DIR + "sentinel_metallic.png"

const _SCARAB_GLB: String = _CRYPT_DIR + "scarab.glb"
const _SCARAB_ALBEDO: String = _CRYPT_DIR + "scarab_albedo.png"
const _SCARAB_EMISSIVE: String = _CRYPT_DIR + "scarab_emissive.png"
const _SCARAB_METALLIC: String = _CRYPT_DIR + "scarab_metallic.png"

const _FALCON_GLB: String = _CRYPT_DIR + "falcon.glb"
const _FALCON_ALBEDO: String = _CRYPT_DIR + "falcon_albedo.png"
const _FALCON_EMISSIVE: String = _CRYPT_DIR + "falcon_emissive.png"
const _FALCON_METALLIC: String = _CRYPT_DIR + "falcon_metallic.png"

const _KHOPESH_GLB: String = _CRYPT_DIR + "khopesh.glb"
const _KHOPESH_ALBEDO: String = _CRYPT_DIR + "khopesh_albedo.png"
const _KHOPESH_EMISSIVE: String = _CRYPT_DIR + "khopesh_emissive.png"
const _KHOPESH_METALLIC: String = _CRYPT_DIR + "khopesh_metallic.png"

const _SHIELD_GLB: String = _CRYPT_DIR + "shield.glb"
const _SHIELD_ALBEDO: String = _CRYPT_DIR + "shield_albedo.png"
const _SHIELD_EMISSIVE: String = _CRYPT_DIR + "shield_emissive.png"
const _SHIELD_METALLIC: String = _CRYPT_DIR + "shield_metallic.png"

# Verified GLB rest dimensions (metres):
# - frost_wolf.glb: size (0.632, 1.500, 2.955) m, faces -Z, grounded y = 0
# - sentinel.glb:   height 1.2614 m (Armature scale 0.01, bones in cm), faces +Z
# - scarab.glb:     size (1.5262, 1.0393, 1.7554) m, faces +Z
# - falcon.glb:     wingspan 1.6500 m, height 0.7606 m, faces +Z
# - khopesh.glb:    length 0.8649 m (+Y blade, +Z curve)
# - shield.glb:     width 0.6210 m, height 1.1160 m (+Z front face)
const _SENTINEL_BASE_HEIGHT_M: float = 1.261415
const _SCARAB_BASE_LENGTH_M: float = 1.755425
const _FALCON_BASE_SPAN_M: float = 1.649998

# BoneAttachment3D lives inside sentinel's 0.01-scaled Mixamo Armature,
# so attached unscaled weapons multiply by 100.0 to match body proportions.
const _ARMATURE_COMP_SCALE: float = 100.0

# Frost-Forged Glacial Guardian palette constants.
const _COL_ICE_CYAN_TELEGRAPH: Color = Color(0.32, 0.88, 1.0, 1.0)
const _COL_GLACIER_BLUE_TELEGRAPH: Color = Color(0.42, 0.72, 1.0, 1.0)
const _COL_FROST_GOLD_TELEGRAPH: Color = Color(0.88, 0.82, 0.56, 1.0)
const _COL_PERMAFROST_RIM: Color = Color(0.56, 0.92, 1.0, 1.0)
const _COL_SAPPHIRE_RIM: Color = Color(0.48, 0.78, 1.0, 1.0)
const _COL_FROST_GOLD_EMISSIVE: Color = Color(0.46, 0.92, 1.0, 1.0)
const _COL_JUGG_EMISSIVE: Color = Color(0.58, 0.84, 1.0, 1.0)

const _FROST_TEX_MAX_DIM: int = 512

static var _scene_cache: Dictionary = {}
static var _frost_tex_cache: Dictionary = {}


# ---------------------------------------------------------------------------
# Public Biome 2 Factories & Spawn Table
# ---------------------------------------------------------------------------

## Returns spawn entries compatible with MonsterSpawner.register_biome_table(2, ...).
static func get_spawn_table() -> Array[Dictionary]:
	return [
		{
			"monster_id": "frost_wolf",
			"factory": Callable(MobsGilded, "create_frost_wolf"),
			"weight": 3.8,
			"min_count": 2,
			"max_count": 3,
		},
		{
			"monster_id": "crypt_scarab",
			"factory": Callable(MobsGilded, "create_crypt_scarab"),
			"weight": 4.0,
			"min_count": 2,
			"max_count": 3,
		},
		{
			"monster_id": "ushabti_colossus",
			"factory": Callable(MobsGilded, "create_ushabti_colossus"),
			"weight": 2.0,
			"min_count": 1,
			"max_count": 1,
		},
		{
			"monster_id": "scarab_juggernaut",
			"factory": Callable(MobsGilded, "create_scarab_juggernaut"),
			"weight": 1.6,
			"min_count": 1,
			"max_count": 1,
		},
		{
			"monster_id": "gilded_falcon_titan",
			"factory": Callable(MobsGilded, "create_gilded_falcon_titan"),
			"weight": 1.4,
			"min_count": 1,
			"max_count": 1,
		},
	]


## 0. Agile alpine dire predator (1.5 m, frost_wolf.glb, HP 190, poise 70).
static func create_frost_wolf(pos: Vector3) -> GiantMonsterBase:
	var m := _FrostWolf.new()
	m.name = "FrostWolf"
	m.monster_id = "frost_wolf"
	m.display_name = "Frost Wolf"
	m.biome_id = Contracts.BiomeId.GILDED
	m.approx_height_m = _FROST_WOLF_TARGET_HEIGHT_M
	_set_stats(m, 190.0, 70.0)
	m.move_speed = 7.4
	m.turn_speed = 7.2
	m.aggro_radius = 30.0
	m.leash_radius = 70.0
	m.attack_damage = 28.0
	m.attack_poise_damage = 20.0
	m.attack_range_m = 5.4
	m.attack_radius_m = 2.6
	m.attack_windup_s = 0.56
	m.attack_active_s = 0.28
	m.attack_recovery_s = 0.64
	m.attack_cooldown_s = 0.90
	m.attack_parryable = true
	m.kneel_duration_s = 3.0
	m.is_boss = false
	m.is_passive_until_hit = false
	m.body_radius_m = 0.68
	m.weakpoint_height_ratio = 0.72
	m.weakpoint_kneel_height_m = 0.85
	m.weakpoint_radius_m = 0.68
	m.loot_table = [
		{"item_id": "fine_leather", "min": 1, "max": 2, "chance": 1.0},
		{"item_id": "stag_meat", "min": 1, "max": 2, "chance": 1.0},
		{"item_id": "monster_fang", "min": 1, "max": 2, "chance": 0.75},
	]
	m.telegraph_color_primary = _COL_ICE_CYAN_TELEGRAPH

	var visual_root := _make_visual_root()
	var body_pivot := Node3D.new()
	body_pivot.name = "BodyPivot"
	visual_root.add_child(body_pivot)

	var model: Node3D = _instantiate_glb(_FROST_WOLF_GLB, "FrostWolfModel")
	if model != null:
		var scale_f: float = _FROST_WOLF_TARGET_HEIGHT_M / _FROST_WOLF_NATIVE_HEIGHT_M
		model.scale = Vector3.ONE * scale_f
		# frost_wolf.glb already faces Godot -Z with paws flush at y = 0.
		SlimeMat.apply_to_glb(model, {
			"preset": "organic",
			"albedo_saturation": 1.04,
			"rim_color": _COL_PERMAFROST_RIM,
			"rim_intensity": 0.22,
			"self_glow": 0.15,
			"surfaces": {
				"WolfPelt": {"preset": "organic", "albedo_saturation": 1.02, "rim_intensity": 0.20},
				"WolfDark": {"preset": "organic", "albedo_saturation": 1.04, "edge_strength": 0.42},
				"WolfFrost": {"preset": "organic", "albedo_saturation": 0.90, "edge_strength": 0.30, "rim_color": Color(0.76, 0.95, 1.0, 1.0), "rim_intensity": 0.30},
				"WolfNose": {"preset": "organic", "matte_shine": 0.35, "edge_strength": 0.28},
				"WolfEye": {
					"preset": "crystal",
					"self_glow": 0.85,
					"matte_shine": 0.86,
					"edge_strength": 0.18,
					"rim_color": Color(0.55, 0.96, 1.0, 1.0),
					"rim_intensity": 0.34,
				},
			},
		})
		body_pivot.add_child(model)
		m.body_pivot = body_pivot

	m.add_child(visual_root)
	m.set_visual_root(visual_root)
	m.setup_collision(0.68, _FROST_WOLF_TARGET_HEIGHT_M, true)
	_attach_weakpoint_marker(m)
	m.ensure_contact_shadow(1.30, 0.44)
	m.set_world_pos(pos)
	m.set_home_pos(pos)
	return m


## 1. Armored glacial skirmisher (2.4 m, scarab.glb frost-retinted, HP 240).
static func create_crypt_scarab(pos: Vector3) -> GiantMonsterBase:
	var m := _CryptScarab.new()
	m.name = "CryptScarab"
	m.monster_id = "crypt_scarab"
	m.display_name = "Crypt Scarab"
	m.biome_id = Contracts.BiomeId.GILDED
	m.approx_height_m = 2.4
	_set_stats(m, 240.0, 95.0)
	m.move_speed = 6.2
	m.turn_speed = 6.5
	m.aggro_radius = 28.0
	m.leash_radius = 75.0
	m.attack_damage = 22.0
	m.attack_poise_damage = 18.0
	m.attack_range_m = 4.2
	m.attack_radius_m = 3.2
	m.attack_windup_s = 0.65
	m.attack_active_s = 0.24
	m.attack_recovery_s = 0.72
	m.attack_cooldown_s = 0.90
	m.attack_parryable = true
	m.body_radius_m = 1.15
	m.weakpoint_height_ratio = 0.62
	m.weakpoint_kneel_height_m = 0.95
	m.weakpoint_radius_m = 1.05
	m.loot_table = [
		{"item_id": "chitin_shard", "min": 1, "max": 3, "chance": 1.0},
		{"item_id": "carapace", "min": 1, "max": 2, "chance": 0.70},
		{"item_id": "obsidian_gold", "min": 1, "max": 1, "chance": 0.28},
	]
	m.telegraph_color_primary = _COL_ICE_CYAN_TELEGRAPH

	var visual_root := _make_visual_root()
	var model: Node3D = _instantiate_glb(_SCARAB_GLB, "ScarabModel")
	if model != null:
		# Scale length to ~2.6 m (height ~1.54 m, width ~2.26 m) for an agile frost-armored beetle.
		var scale_f: float = 2.60 / _SCARAB_BASE_LENGTH_M
		model.scale = Vector3.ONE * scale_f
		model.rotation_degrees.y = 180.0
		SlimeMat.apply_to_glb(model, {
			"preset": "character",
			"albedo_tex": _get_frost_albedo(_SCARAB_ALBEDO, "scarab"),
			"metallic_tex": _SCARAB_METALLIC,
			"emissive_tex": _SCARAB_EMISSIVE,
			"emissive_tint": Color(0.32, 0.94, 1.0, 1.0),
			"emissive_strength": 1.85,
			"albedo_saturation": 1.04,
			"matte_shine": 0.26,
			"rim_color": _COL_PERMAFROST_RIM,
			"rim_intensity": 0.34,
			"self_glow": 0.16,
		})
		visual_root.add_child(model)
		m.bind_animation_player(_find_anim_player(model))
	m.add_child(visual_root)
	m.set_visual_root(visual_root)
	m.setup_collision(1.15, 2.4, true)
	_attach_weakpoint_marker(m)
	m.ensure_contact_shadow(1.85, 0.50)
	m.set_world_pos(pos)
	m.set_home_pos(pos)
	return m


## 2. 11 m frost-forged glacial temple guard (sentinel.glb + khopesh.glb + shield.glb, HP 1150, poise 340).
static func create_ushabti_colossus(pos: Vector3) -> GiantMonsterBase:
	var m := _UshabtiColossus.new()
	m.name = "UshabtiColossus"
	m.monster_id = "ushabti_colossus"
	m.display_name = "Ushabti Colossus"
	m.biome_id = Contracts.BiomeId.GILDED
	m.approx_height_m = 11.0
	_set_stats(m, 1150.0, 340.0)
	m.move_speed = 3.8
	m.turn_speed = 3.4
	m.aggro_radius = 40.0
	m.leash_radius = 95.0
	m.attack_damage = 54.0
	m.attack_poise_damage = 38.0
	m.attack_range_m = 9.2
	m.attack_radius_m = 7.6
	m.attack_windup_s = 1.15
	m.attack_active_s = 0.28
	m.attack_recovery_s = 1.15
	m.attack_cooldown_s = 1.25
	m.attack_parryable = true
	m.body_radius_m = 2.4
	m.weakpoint_height_ratio = 0.84
	m.weakpoint_kneel_height_m = 1.55
	m.weakpoint_radius_m = 2.2
	m.loot_table = [
		{"item_id": "sunsteel_ore", "min": 2, "max": 4, "chance": 1.0},
		{"item_id": "crypt_linen", "min": 2, "max": 4, "chance": 1.0},
		{"item_id": "ancient_bone", "min": 2, "max": 5, "chance": 1.0},
		{"item_id": "pharaoh_relic", "min": 1, "max": 1, "chance": 0.35},
	]
	m.telegraph_color_primary = _COL_ICE_CYAN_TELEGRAPH

	var visual_root := _make_visual_root()
	var model: Node3D = _instantiate_glb(_SENTINEL_GLB, "SentinelModel")
	if model != null:
		var scale_f: float = 11.0 / _SENTINEL_BASE_HEIGHT_M
		model.scale = Vector3.ONE * scale_f
		model.rotation_degrees.y = 180.0
		SlimeMat.apply_to_glb(model, {
			"preset": "boss",
			"albedo_tex": _get_frost_albedo(_SENTINEL_ALBEDO, "sentinel"),
			"metallic_tex": _SENTINEL_METALLIC,
			"emissive_tex": _SENTINEL_EMISSIVE,
			"emissive_tint": _COL_FROST_GOLD_EMISSIVE,
			"emissive_strength": 2.0,
			"emissive_cover": 0.55,
			"albedo_saturation": 1.04,
			"rim_color": _COL_PERMAFROST_RIM,
			"rim_intensity": 0.38,
			"self_glow": 0.16,
		})
		_attach_colossus_gear(model)
		visual_root.add_child(model)
		m.bind_animation_player(_find_anim_player(model))
	m.add_child(visual_root)
	m.set_visual_root(visual_root)
	m.setup_collision(2.4, 11.0, true)
	_attach_weakpoint_marker(m)
	m.ensure_contact_shadow(3.8, 0.56)
	m.set_world_pos(pos)
	m.set_home_pos(pos)
	return m


## 3. 10 m giant frost-plated rolling carapace brute (scarab.glb oversized + icy rim, HP 1280, poise 380).
static func create_scarab_juggernaut(pos: Vector3) -> GiantMonsterBase:
	var m := _ScarabJuggernaut.new()
	m.name = "ScarabJuggernaut"
	m.monster_id = "scarab_juggernaut"
	m.display_name = "Scarab Juggernaut"
	m.biome_id = Contracts.BiomeId.GILDED
	m.approx_height_m = 10.0
	_set_stats(m, 1280.0, 380.0)
	m.move_speed = 4.6
	m.turn_speed = 3.2
	m.aggro_radius = 44.0
	m.leash_radius = 100.0
	m.attack_damage = 58.0
	m.attack_poise_damage = 48.0
	m.attack_range_m = 11.5
	m.attack_radius_m = 7.4
	m.attack_windup_s = 1.05
	m.attack_active_s = 0.42
	m.attack_recovery_s = 1.25
	m.attack_cooldown_s = 1.35
	m.attack_parryable = true
	m.body_radius_m = 3.8
	m.weakpoint_height_ratio = 0.52
	m.weakpoint_kneel_height_m = 1.50
	m.weakpoint_radius_m = 2.6
	m.loot_table = [
		{"item_id": "carapace", "min": 2, "max": 4, "chance": 1.0},
		{"item_id": "chitin_shard", "min": 3, "max": 6, "chance": 1.0},
		{"item_id": "obsidian_gold", "min": 1, "max": 3, "chance": 1.0},
		{"item_id": "pharaoh_relic", "min": 1, "max": 1, "chance": 0.40},
	]
	m.telegraph_color_primary = _COL_GLACIER_BLUE_TELEGRAPH

	var visual_root := _make_visual_root()
	var model: Node3D = _instantiate_glb(_SCARAB_GLB, "ScarabJuggernautModel")
	if model != null:
		# Oversize scarab to 10.0 m body length (8.7 m wide x 5.9 m tall glacial boulder).
		var scale_f: float = 10.0 / _SCARAB_BASE_LENGTH_M
		model.scale = Vector3.ONE * scale_f
		model.rotation_degrees.y = 180.0
		SlimeMat.apply_to_glb(model, {
			"preset": "boss",
			"albedo_tex": _get_frost_albedo(_SCARAB_ALBEDO, "juggernaut"),
			"metallic_tex": _SCARAB_METALLIC,
			"emissive_tex": _SCARAB_EMISSIVE,
			"emissive_tint": _COL_JUGG_EMISSIVE,
			"emissive_strength": 2.35,
			"emissive_cover": 0.85,
			"albedo_saturation": 1.08,
			"matte_shine": 0.34,
			"rim_color": _COL_SAPPHIRE_RIM,
			"rim_intensity": 0.54,
			"self_glow": 0.18,
		})
		visual_root.add_child(model)
		m.bind_animation_player(_find_anim_player(model))
	m.add_child(visual_root)
	m.set_visual_root(visual_root)
	m.setup_collision(3.8, 7.8, true)
	_attach_weakpoint_marker(m)
	m.ensure_contact_shadow(5.4, 0.60)
	m.set_world_pos(pos)
	m.set_home_pos(pos)
	return m


## 4. 16 m soaring frost-forged glacial hunter (falcon.glb + swooping aerial AI, HP 920, poise 260).
static func create_gilded_falcon_titan(pos: Vector3) -> GiantMonsterBase:
	var m := _GildedFalconTitan.new()
	m.name = "GildedFalconTitan"
	m.monster_id = "gilded_falcon_titan"
	m.display_name = "Gilded Falcon Titan"
	m.biome_id = Contracts.BiomeId.GILDED
	m.approx_height_m = 16.0
	_set_stats(m, 920.0, 260.0)
	m.move_speed = 9.5
	m.turn_speed = 4.2
	m.aggro_radius = 60.0
	m.leash_radius = 120.0
	m.attack_damage = 48.0
	m.attack_poise_damage = 36.0
	m.attack_range_m = 26.0
	m.attack_radius_m = 7.2
	m.attack_windup_s = 1.10
	m.attack_active_s = 0.40
	m.attack_recovery_s = 1.25
	m.attack_cooldown_s = 2.0
	m.attack_parryable = true
	m.is_flying = true
	m.flight_hover_min_m = 7.0
	m.flight_hover_max_m = 18.0
	m.body_radius_m = 3.0
	m.weakpoint_height_ratio = 0.22
	m.weakpoint_kneel_height_m = 1.50
	m.weakpoint_radius_m = 2.5
	m.loot_table = [
		{"item_id": "golden_lotus", "min": 1, "max": 3, "chance": 1.0},
		{"item_id": "sunsteel_ore", "min": 2, "max": 4, "chance": 1.0},
		{"item_id": "ancient_bone", "min": 2, "max": 4, "chance": 1.0},
		{"item_id": "pharaoh_relic", "min": 1, "max": 1, "chance": 1.0},
	]
	m.telegraph_color_primary = _COL_FROST_GOLD_TELEGRAPH

	var visual_root := _make_visual_root()
	var model: Node3D = _instantiate_glb(_FALCON_GLB, "FalconModel")
	if model != null:
		# Scale wingspan to 16.0 m (height ~7.37 m).
		var scale_f: float = 16.0 / _FALCON_BASE_SPAN_M
		model.scale = Vector3.ONE * scale_f
		model.rotation_degrees.y = 180.0
		SlimeMat.apply_to_glb(model, {
			"preset": "boss",
			"albedo_tex": _get_frost_albedo(_FALCON_ALBEDO, "falcon"),
			"metallic_tex": _FALCON_METALLIC,
			"emissive_tex": _FALCON_EMISSIVE,
			"emissive_tint": Color(0.42, 0.94, 1.0, 1.0),
			"emissive_strength": 2.15,
			"emissive_cover": 0.68,
			"albedo_saturation": 1.06,
			"rim_color": _COL_PERMAFROST_RIM,
			"rim_intensity": 0.42,
			"self_glow": 0.18,
		})
		visual_root.add_child(model)
		m.bind_animation_player(_find_anim_player(model))
	m.add_child(visual_root)
	m.set_visual_root(visual_root)
	m.setup_collision(3.0, 6.8, true)
	_attach_weakpoint_marker(m)
	m.ensure_contact_shadow(4.6, 0.36)
	m.set_world_pos(pos)
	m.set_home_pos(pos)
	return m


# ---------------------------------------------------------------------------
# Private Asset, Frost-Forged Retint & Rig Helpers
# ---------------------------------------------------------------------------

static func clear_caches() -> void:
	_scene_cache.clear()
	_frost_tex_cache.clear()


static func _get_frost_albedo(path: String, profile: String) -> Texture2D:
	var cache_key: String = "%s|%s" % [path, profile]
	if _frost_tex_cache.has(cache_key):
		return _frost_tex_cache[cache_key] as Texture2D

	var src_img: Image = _load_source_image(path)
	if src_img == null or src_img.is_empty():
		return load(path) as Texture2D if ResourceLoader.exists(path) else null

	var img: Image = src_img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w > _FROST_TEX_MAX_DIM or h > _FROST_TEX_MAX_DIM:
		var scale_down: float = float(_FROST_TEX_MAX_DIM) / float(maxi(w, h))
		img.resize(maxi(1, int(round(w * scale_down))), maxi(1, int(round(h * scale_down))), Image.INTERPOLATE_BILINEAR)
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	var is_cloth_heavy: bool = (profile == "sentinel")
	var is_jugg: bool = (profile == "juggernaut")
	var is_falcon: bool = (profile == "falcon")
	var is_metal: bool = (profile == "metal")
	var bytes: PackedByteArray = img.get_data()
	var total: int = bytes.size()
	var idx: int = 0
	while idx < total:
		var r: float = float(bytes[idx]) * 0.0039215686
		var g: float = float(bytes[idx + 1]) * 0.0039215686
		var b: float = float(bytes[idx + 2]) * 0.0039215686
		var mx: float = maxf(r, maxf(g, b))
		var mn: float = minf(r, minf(g, b))
		var sat: float = (mx - mn) / mx if mx > 0.001 else 0.0
		var lum: float = r * 0.2126 + g * 0.7152 + b * 0.0722

		# Base frosted sapphire-steel ramp (never near-black, never blown out).
		var st: float = clampf((lum - 0.14) / 0.62, 0.0, 1.0)
		var nr: float = lerpf(0.22, 0.56, st) if is_jugg else lerpf(0.25, 0.72, st)
		var ng: float = lerpf(0.30, 0.72, st) if is_jugg else lerpf(0.37, 0.83, st)
		var nb: float = lerpf(0.48, 0.90, st) if is_jugg else lerpf(0.55, 0.94, st)

		# Smooth blend for pale falcon plumage -> glacier-white & frosted steel.
		if is_falcon:
			var ft: float = clampf((lum - 0.30) / 0.56, 0.0, 1.0)
			var fw: float = _smooth01((lum - 0.38) / 0.22)
			nr = lerpf(nr, lerpf(0.46, 0.88, ft), fw)
			ng = lerpf(ng, lerpf(0.59, 0.92, ft), fw)
			nb = lerpf(nb, lerpf(0.75, 0.96, ft), fw)

		# Smooth blend for sentinel linen bandages -> pale ice-white cloth with cool azure shade.
		if is_cloth_heavy:
			var cloth_sat: float = 1.0 - _smooth01((sat - 0.22) / 0.16)
			var cloth_lum: float = _smooth01((lum - 0.38) / 0.20)
			var cw: float = cloth_sat * cloth_lum
			var ice_t: float = clampf((lum - 0.36) / 0.52, 0.0, 1.0)
			nr = lerpf(nr, lerpf(0.62, 0.90, ice_t), cw)
			ng = lerpf(ng, lerpf(0.72, 0.94, ice_t), cw)
			nb = lerpf(nb, lerpf(0.84, 0.96, ice_t), cw)

		# Smooth subtle pale frost-gold trim (strongest on sentinel/weapons, whisper-soft on falcon/scarab).
		if not is_jugg:
			var g_hue: float = _smooth01((r - g - 0.01) / 0.10) * _smooth01((g - b * 1.15) / 0.12)
			var g_sat: float = _smooth01((sat - 0.42) / 0.18)
			var g_lum: float = _smooth01((lum - (0.38 if (is_cloth_heavy or is_metal) else 0.56)) / 0.20)
			var g_gain: float = 0.88 if (is_cloth_heavy or is_metal) else (0.36 if is_falcon else 0.22)
			var gw: float = g_hue * g_sat * g_lum * g_gain
			if gw > 0.001:
				var gold_t: float = clampf((lum - 0.40) / 0.48, 0.0, 1.0)
				nr = lerpf(nr, lerpf(0.68, 0.88, gold_t), gw)
				ng = lerpf(ng, lerpf(0.65, 0.82, gold_t), gw)
				nb = lerpf(nb, lerpf(0.48, 0.60, gold_t), gw)

		# Preserve existing royal sapphire & icy cyan markings smoothly (shifted brighter & frostier).
		var cool_b: float = _smooth01((b - r - 0.03) / 0.10)
		var cool_c: float = _smooth01((g - r - 0.06) / 0.12) * _smooth01((b - r - 0.02) / 0.10)
		var cool_w: float = maxf(cool_b, cool_c)
		if cool_w > 0.001:
			var cr: float = lerpf(r, 0.34 if is_jugg else 0.42, 0.20 if is_jugg else 0.14)
			var cg: float = lerpf(g, 0.80 if is_jugg else 0.78, 0.22 if is_jugg else 0.16)
			var cb: float = lerpf(b, 0.98 if is_jugg else 0.96, 0.28 if is_jugg else 0.22)
			nr = lerpf(nr, cr, cool_w)
			ng = lerpf(ng, cg, cool_w)
			nb = lerpf(nb, cb, cool_w)

		bytes[idx] = clampi(int(round(nr * 255.0)), 52, 242)
		bytes[idx + 1] = clampi(int(round(ng * 255.0)), 56, 244)
		bytes[idx + 2] = clampi(int(round(nb * 255.0)), 72, 246)
		idx += 4

	var out_img: Image = Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, bytes)
	out_img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(out_img)
	_frost_tex_cache[cache_key] = tex
	return tex


static func _smooth01(t: float) -> float:
	var c: float = clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func _load_source_image(path: String) -> Image:
	if ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is Texture2D:
			var img: Image = (loaded as Texture2D).get_image()
			if img != null and not img.is_empty():
				return img
	var abs_path: String = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var file_img: Image = Image.load_from_file(abs_path)
		if file_img != null and not file_img.is_empty():
			return file_img
	return null


static func _set_stats(m: GiantMonsterBase, hp: float, poise: float) -> void:
	m.max_hp = hp
	m.current_hp = hp
	m.max_poise = poise
	m.current_poise = 0.0
	m.set_base_stats(hp, poise)


static func _make_visual_root() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	return root


static func _attach_weakpoint_marker(m: GiantMonsterBase) -> Node3D:
	var wp := Node3D.new()
	wp.name = "WeakpointMarker"
	wp.position = Vector3(0.0, m.get_weakpoint_local_y(), 0.0)
	wp.set_meta("weakpoint", true)
	m.add_child(wp)
	m.set_weakpoint_node(wp)
	return wp


static func _instantiate_glb(path: String, node_name: String) -> Node3D:
	var packed: PackedScene = _load_scene(path)
	if packed == null:
		push_warning("MobsGilded: missing GLB at %s" % path)
		return null
	var inst: Node = packed.instantiate()
	if not (inst is Node3D):
		inst.free()
		return null
	var root3d := inst as Node3D
	root3d.name = node_name
	return root3d


static func _load_scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path] as PackedScene
	if not ResourceLoader.exists(path):
		return null
	var loaded: Resource = load(path)
	if loaded is PackedScene:
		_scene_cache[path] = loaded
		return loaded as PackedScene
	return null


static func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found: AnimationPlayer = _find_anim_player(child)
		if found != null:
			return found
	return null


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found: Skeleton3D = _find_skeleton(child)
		if found != null:
			return found
	return null


static func _attach_colossus_gear(sentinel_model: Node3D) -> void:
	var skel: Skeleton3D = _find_skeleton(sentinel_model)
	if skel == null:
		push_warning("MobsGilded: sentinel.glb missing Skeleton3D; skipping khopesh/shield attach")
		return

	# Right hand: giant frost-forged sapphire-and-gold khopesh.
	var r_bone: String = _pick_existing_bone(skel, ["mixamorig_RightHand", "mixamorig:RightHand"])
	var khopesh: Node3D = _instantiate_glb(_KHOPESH_GLB, "KhopeshWeapon")
	if not r_bone.is_empty() and khopesh != null:
		SlimeMat.apply_to_glb(khopesh, {
			"preset": "metal",
			"albedo_tex": _get_frost_albedo(_KHOPESH_ALBEDO, "metal"),
			"metallic_tex": _KHOPESH_METALLIC,
			"emissive_tex": _KHOPESH_EMISSIVE,
			"emissive_tint": _COL_FROST_GOLD_EMISSIVE,
			"emissive_strength": 2.0,
			"gloss": 0.72,
			"albedo_saturation": 1.06,
			"rim_color": _COL_PERMAFROST_RIM,
			"rim_intensity": 0.34,
		})
		var r_attach := BoneAttachment3D.new()
		r_attach.name = "RightHandAttachment"
		r_attach.bone_name = r_bone
		# RightHand bone +X points forward (+Z world), +Y down fingers, +Z inward.
		# Rotating -90 deg around Z aligns khopesh +Y blade forward along +X (world +Z).
		khopesh.position = Vector3(0.0, 5.0, 0.0)
		khopesh.rotation_degrees = Vector3(0.0, 0.0, -90.0)
		khopesh.scale = Vector3.ONE * (_ARMATURE_COMP_SCALE * 0.96)
		r_attach.add_child(khopesh)
		skel.add_child(r_attach)

	# Left forearm/hand: giant frost-forged tower shield facing outward (-Z bone = +X world).
	var l_bone: String = _pick_existing_bone(skel, ["mixamorig_LeftHand", "mixamorig:LeftHand", "mixamorig_LeftForeArm"])
	var shield: Node3D = _instantiate_glb(_SHIELD_GLB, "ColossusShield")
	if not l_bone.is_empty() and shield != null:
		SlimeMat.apply_to_glb(shield, {
			"preset": "metal",
			"albedo_tex": _get_frost_albedo(_SHIELD_ALBEDO, "metal"),
			"metallic_tex": _SHIELD_METALLIC,
			"emissive_tex": _SHIELD_EMISSIVE,
			"emissive_tint": _COL_FROST_GOLD_EMISSIVE,
			"emissive_strength": 2.0,
			"gloss": 0.50,
			"albedo_saturation": 1.06,
			"rim_color": _COL_PERMAFROST_RIM,
			"rim_intensity": 0.32,
		})
		var l_attach := BoneAttachment3D.new()
		l_attach.name = "LeftHandAttachment"
		l_attach.bone_name = l_bone
		shield.position = Vector3(0.0, -4.0, -5.0)
		shield.rotation_degrees = Vector3(0.0, 180.0, -90.0)
		shield.scale = Vector3.ONE * (_ARMATURE_COMP_SCALE * 0.68)
		l_attach.add_child(shield)
		skel.add_child(l_attach)


static func _pick_existing_bone(skel: Skeleton3D, candidates: Array[String]) -> String:
	for bname in candidates:
		if skel.find_bone(bname) >= 0:
			return bname
	return ""


# ---------------------------------------------------------------------------
# Internal Monster Subclasses (Shared Animation + Biome 2 Combat Behaviors)
# ---------------------------------------------------------------------------

class _GildedMonsterBase extends GiantMonsterBase:
	var telegraph_color_primary: Color = _COL_ICE_CYAN_TELEGRAPH
	var _anim_player: AnimationPlayer = null
	var _current_anim: String = ""
	var _hit_anim_lock_s: float = 0.0
	var _attack_seq: int = 0

	func bind_animation_player(ap: AnimationPlayer) -> void:
		_anim_player = ap
		if _anim_player == null:
			return
		for loop_name in ["idle", "run"]:
			if _anim_player.has_animation(loop_name):
				var anim: Animation = _anim_player.get_animation(loop_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
		_play_anim("idle", 0.0, 1.0)

	func _play_anim(anim_name: String, blend_s: float = 0.18, speed: float = 1.0) -> void:
		if _anim_player == null or not is_instance_valid(_anim_player):
			return
		if not _anim_player.has_animation(anim_name):
			return
		if _current_anim == anim_name and anim_name in ["idle", "run"]:
			return
		_current_anim = anim_name
		_anim_player.play(anim_name, blend_s, speed)

	func _on_enter_state(_old_state: String, new_state: String) -> void:
		match new_state:
			"windup":
				if visual_root != null:
					SlimeMat.set_signal(visual_root, WINDUP_SIGNAL_STRENGTH, telegraph_color_primary)
				_play_anim(_pick_attack_anim(), 0.12, 1.0)
			"chase":
				_play_anim("run", 0.16, 1.05)
			"patrol":
				_play_anim("idle", 0.22, 1.0)
			"kneel":
				_play_anim("hit", 0.12, 0.55)
			"parry_stun":
				_play_anim("hit", 0.10, 0.70)
			"dead":
				_play_anim("dead", 0.14, 1.0)
			"recovery":
				_play_anim("idle", 0.24, 1.0)

	func _pick_attack_anim() -> String:
		return "attack"

	func _on_tick_custom(delta: float) -> void:
		if _hit_anim_lock_s > 0.0:
			_hit_anim_lock_s = maxf(0.0, _hit_anim_lock_s - delta)
		elif state == "patrol":
			var flat_spd_sq: float = velocity.x * velocity.x + velocity.z * velocity.z
			_play_anim("run" if flat_spd_sq > 0.35 else "idle", 0.20, 0.85 if flat_spd_sq > 0.35 else 1.0)

	func _flat_dir_to(target_pos: Vector3) -> Vector3:
		var delta_v: Vector3 = target_pos - get_world_pos()
		delta_v.y = 0.0
		if delta_v.length_squared() < 0.0001:
			return -transform.basis.z
		return delta_v.normalized()


class _FrostWolf extends _GildedMonsterBase:
	var body_pivot: Node3D = null
	var _gait_phase: float = 0.0
	var _idle_phase: float = 0.0
	var _lunge_dir: Vector3 = Vector3.FORWARD

	func _on_choose_attack(target_pos: Vector3, dist: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		_lunge_dir = _flat_dir_to(target_pos)
		var origin: Vector3 = my_pos + _lunge_dir * minf(dist, 2.8)
		start_attack(
			"frost_fang_lunge",
			origin,
			attack_radius_m,
			attack_damage,
			attack_poise_damage,
			attack_windup_s,
			true,
			_COL_ICE_CYAN_TELEGRAPH
		)

	func _step_active(dt: float) -> void:
		var lunge_speed: float = 15.0 * maxf(0.0, 1.0 - state_time / maxf(0.05, attack_active_s))
		velocity.x = _lunge_dir.x * lunge_speed
		velocity.z = _lunge_dir.z * lunge_speed
		active_attack_origin = get_world_pos() + _lunge_dir * 1.4
		if state_time >= attack_active_s:
			_attack_cooldown_timer = maxf(0.1, attack_cooldown_s)
			set_state("recovery")

	func _on_tick_custom(delta: float) -> void:
		super._on_tick_custom(delta)
		if body_pivot == null:
			return
		var blend: float = minf(1.0, delta * 10.5)
		var speed_xz: float = Vector2(velocity.x, velocity.z).length()
		var target_y: float = 0.0
		var target_pitch: float = 0.0
		var target_roll: float = 0.0
		if state == "windup":
			target_y = -0.09
			target_pitch = -0.14
		elif state == "active":
			target_y = 0.14
			target_pitch = 0.16
		elif speed_xz > 0.45 and (state == "patrol" or state == "chase"):
			_gait_phase += delta * clampf(speed_xz * 2.0, 5.0, 14.5)
			target_y = absf(sin(_gait_phase)) * 0.16
			target_pitch = cos(_gait_phase) * 0.08
			target_roll = sin(_gait_phase * 0.5) * 0.04
		else:
			_idle_phase += delta * 2.1
			target_y = sin(_idle_phase) * 0.022
			target_pitch = cos(_idle_phase * 0.7) * 0.015
		body_pivot.position.y = lerpf(body_pivot.position.y, target_y, blend)
		body_pivot.rotation.x = lerpf(body_pivot.rotation.x, target_pitch, blend)
		body_pivot.rotation.z = lerpf(body_pivot.rotation.z, target_roll, blend)


class _CryptScarab extends _GildedMonsterBase:
	var _lunge_dir: Vector3 = Vector3.FORWARD

	func _on_choose_attack(target_pos: Vector3, dist: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		_lunge_dir = _flat_dir_to(target_pos)
		var origin: Vector3 = my_pos + _lunge_dir * minf(dist, 2.8)
		start_attack(
			"mandible_lunge",
			origin,
			3.2,
			attack_damage,
			attack_poise_damage,
			0.65,
			true,
			_COL_ICE_CYAN_TELEGRAPH
		)

	func _step_active(dt: float) -> void:
		var lunge_speed: float = 11.5 * maxf(0.0, 1.0 - state_time / maxf(0.05, attack_active_s))
		velocity.x = _lunge_dir.x * lunge_speed
		velocity.z = _lunge_dir.z * lunge_speed
		if state_time >= attack_active_s:
			_attack_cooldown_timer = maxf(0.1, attack_cooldown_s)
			set_state("recovery")


class _UshabtiColossus extends _GildedMonsterBase:
	var _bash_dir: Vector3 = Vector3.FORWARD

	func _pick_attack_anim() -> String:
		if active_attack_name == "shield_bash":
			return "staff_slam"
		return "attack"

	func _on_choose_attack(target_pos: Vector3, dist: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var dir: Vector3 = _flat_dir_to(target_pos)
		_bash_dir = dir
		var use_bash: bool = (_attack_seq % 2 == 1)
		_attack_seq += 1
		if use_bash:
			telegraph_color_primary = _COL_GLACIER_BLUE_TELEGRAPH
			var bash_origin: Vector3 = my_pos + dir * minf(dist, 5.2)
			attack_active_s = 0.30
			attack_recovery_s = 1.10
			start_attack(
				"shield_bash",
				bash_origin,
				6.4,
				46.0,
				54.0,
				0.95,
				false,
				_COL_GLACIER_BLUE_TELEGRAPH
			)
		else:
			telegraph_color_primary = _COL_ICE_CYAN_TELEGRAPH
			var cleave_origin: Vector3 = my_pos + dir * minf(dist, 6.4)
			attack_active_s = 0.28
			attack_recovery_s = 1.25
			start_attack(
				"khopesh_cleave",
				cleave_origin,
				7.8,
				56.0,
				40.0,
				1.18,
				true,
				_COL_ICE_CYAN_TELEGRAPH
			)

	func _step_active(dt: float) -> void:
		if active_attack_name == "shield_bash":
			var shove_spd: float = 9.0 * maxf(0.0, 1.0 - state_time / maxf(0.05, attack_active_s))
			velocity.x = _bash_dir.x * shove_spd
			velocity.z = _bash_dir.z * shove_spd
		else:
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 8.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 8.0))
		if state_time >= attack_active_s:
			_attack_cooldown_timer = maxf(0.1, attack_cooldown_s)
			set_state("recovery")


class _ScarabJuggernaut extends _GildedMonsterBase:
	var _charge_dir: Vector3 = Vector3.FORWARD

	func _on_choose_attack(target_pos: Vector3, dist: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var dir: Vector3 = _flat_dir_to(target_pos)
		_charge_dir = dir
		var use_slam: bool = (_attack_seq % 2 == 1) or dist < 5.5
		_attack_seq += 1
		if use_slam:
			telegraph_color_primary = _COL_GLACIER_BLUE_TELEGRAPH
			attack_active_s = 0.28
			attack_recovery_s = 1.35
			start_attack(
				"carapace_slam",
				my_pos + dir * minf(dist, 3.8),
				8.8,
				64.0,
				62.0,
				1.25,
				false,
				_COL_GLACIER_BLUE_TELEGRAPH
			)
		else:
			telegraph_color_primary = _COL_ICE_CYAN_TELEGRAPH
			attack_active_s = 0.45
			attack_recovery_s = 1.25
			start_attack(
				"charge_lunge",
				my_pos + dir * minf(dist, 9.0),
				6.8,
				58.0,
				48.0,
				1.05,
				true,
				_COL_ICE_CYAN_TELEGRAPH
			)

	func _step_active(dt: float) -> void:
		if active_attack_name == "charge_lunge":
			var charge_spd: float = 18.0
			velocity.x = _charge_dir.x * charge_spd
			velocity.z = _charge_dir.z * charge_spd
			active_attack_origin = get_world_pos() + _charge_dir * 2.5
			if visual_root != null:
				visual_root.rotation.x += dt * 7.5
		else:
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 8.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 8.0))
		if state_time >= attack_active_s:
			_attack_cooldown_timer = maxf(0.1, attack_cooldown_s)
			set_state("recovery")


class _GildedFalconTitan extends _GildedMonsterBase:
	var _orbit_angle: float = 0.0
	var _orbit_dir: float = 1.0
	var _dive_target_pos: Vector3 = Vector3.ZERO
	var _bank_roll: float = 0.0

	func _ready() -> void:
		super._ready()
		_orbit_angle = _rng.randf() * TAU
		_orbit_dir = 1.0 if _rng.randf() >= 0.5 else -1.0

	func _sample_ground_y(pos: Vector3) -> float:
		if _world_gen != null:
			return _world_gen.sample_height(pos.x, pos.z)
		return home_pos.y

	func _update_flight_height(my_pos: Vector3, dt: float) -> void:
		var ground_y: float = _sample_ground_y(my_pos)
		var hover_h: float = lerpf(flight_hover_min_m, flight_hover_max_m, 0.5 + 0.35 * sin(_orbit_angle * 0.7))
		var desired_y: float = ground_y + hover_h
		velocity.y = clampf((desired_y - my_pos.y) * 2.8, -14.0, 14.0)
		if dt <= 0.0:
			velocity.y = 0.0

	func _step_patrol(dt: float) -> void:
		var target: Node3D = get_current_target_node()
		if target != null:
			set_state("chase")
			return
		_orbit_angle += dt * 0.42 * _orbit_dir
		var anchor: Vector3 = home_pos if _home_captured else get_world_pos()
		var orbit_r: float = 20.0
		var goal := Vector3(anchor.x + cos(_orbit_angle) * orbit_r, 0.0, anchor.z + sin(_orbit_angle) * orbit_r)
		var my_pos: Vector3 = get_world_pos()
		var flat := Vector3(goal.x - my_pos.x, 0.0, goal.z - my_pos.z)
		if flat.length_squared() > 0.25:
			var dir: Vector3 = flat.normalized()
			velocity.x = dir.x * move_speed * 0.72
			velocity.z = dir.z * move_speed * 0.72
			_face_direction(dir, dt)
		_bank_roll = lerpf(_bank_roll, 0.24 * _orbit_dir, minf(1.0, dt * 4.0))
		_update_flight_height(my_pos, dt)

	func _step_chase(dt: float) -> void:
		var target: Node3D = get_current_target_node()
		var my_pos: Vector3 = get_world_pos()
		var anchor: Vector3 = home_pos if _home_captured else my_pos

		if target == null:
			clear_threat()
			set_state("patrol")
			return

		var target_pos: Vector3 = target.global_position if target.is_inside_tree() else target.position
		if _dist_xz_sq(my_pos, anchor) > leash_radius * leash_radius * 1.15:
			clear_threat()
			set_state("patrol")
			return

		var flat := Vector3(target_pos.x - my_pos.x, 0.0, target_pos.z - my_pos.z)
		var dist_xz: float = flat.length()

		if dist_xz <= attack_range_m and _attack_cooldown_timer <= 0.0:
			_on_choose_attack(target_pos, dist_xz)
			return

		# Swoop-circle around the target at soaring altitude while dive cooldown refreshes.
		_orbit_angle += dt * 0.95 * _orbit_dir
		var desired_orbit_r: float = clampf(attack_range_m * 0.72, 12.0, 22.0)
		var goal := Vector3(
			target_pos.x + cos(_orbit_angle) * desired_orbit_r,
			0.0,
			target_pos.z + sin(_orbit_angle) * desired_orbit_r
		)
		var to_goal := Vector3(goal.x - my_pos.x, 0.0, goal.z - my_pos.z)
		if to_goal.length_squared() > 0.25:
			var dir: Vector3 = to_goal.normalized()
			velocity.x = dir.x * move_speed
			velocity.z = dir.z * move_speed
			_face_direction(dir, dt)
		_bank_roll = lerpf(_bank_roll, 0.34 * _orbit_dir, minf(1.0, dt * 4.0))
		_update_flight_height(my_pos, dt)

	func _on_choose_attack(target_pos: Vector3, _dist: float) -> void:
		var ground_y: float = _sample_ground_y(target_pos)
		_dive_target_pos = Vector3(target_pos.x, ground_y, target_pos.z)
		telegraph_color_primary = _COL_FROST_GOLD_TELEGRAPH
		start_attack(
			"diving_talon_strike",
			_dive_target_pos,
			7.2,
			48.0,
			36.0,
			1.10,
			true,
			_COL_FROST_GOLD_TELEGRAPH
		)

	func _step_windup(dt: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var progress: float = clampf(state_time / maxf(0.05, attack_windup_s), 0.0, 1.0)
		var ground_y: float = _sample_ground_y(_dive_target_pos)
		# Hover upward to dive apex first, then plunge rapidly into the telegraph ring.
		var to_target := Vector3(_dive_target_pos.x - my_pos.x, 0.0, _dive_target_pos.z - my_pos.z)
		if to_target.length_squared() > 0.04:
			_face_direction(to_target.normalized(), dt * 1.4)
		if progress < 0.45:
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 6.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 6.0))
			var apex_y: float = ground_y + flight_hover_max_m
			velocity.y = clampf((apex_y - my_pos.y) * 3.0, -8.0, 14.0)
		else:
			var dive_goal := Vector3(_dive_target_pos.x, ground_y + 1.8, _dive_target_pos.z)
			var delta_v: Vector3 = dive_goal - my_pos
			var time_left: float = maxf(0.08, attack_windup_s - state_time)
			velocity = delta_v / time_left
		_bank_roll = lerpf(_bank_roll, 0.0, minf(1.0, dt * 8.0))
		if state_time >= attack_windup_s:
			set_state("active")
			if not pending_strike_emitted:
				pending_strike_emitted = true
				_on_attack_active()

	func _step_active(dt: float) -> void:
		# Pull up immediately out of the dive toward soaring hover altitude.
		velocity.x = lerpf(velocity.x, velocity.x * 0.5, minf(1.0, dt * 6.0))
		velocity.z = lerpf(velocity.z, velocity.z * 0.5, minf(1.0, dt * 6.0))
		var ground_y: float = _sample_ground_y(get_world_pos())
		var lift_y: float = ground_y + flight_hover_min_m + 3.0
		velocity.y = clampf((lift_y - get_world_pos().y) * 3.5, 2.0, 16.0)
		if state_time >= attack_active_s:
			_attack_cooldown_timer = maxf(0.1, attack_cooldown_s)
			set_state("recovery")

	func _step_recovery(dt: float) -> void:
		_orbit_angle += dt * 0.75 * _orbit_dir
		var my_pos: Vector3 = get_world_pos()
		var anchor: Vector3 = _dive_target_pos
		var goal := Vector3(anchor.x + cos(_orbit_angle) * 14.0, 0.0, anchor.z + sin(_orbit_angle) * 14.0)
		var to_goal := Vector3(goal.x - my_pos.x, 0.0, goal.z - my_pos.z)
		if to_goal.length_squared() > 0.25:
			var dir: Vector3 = to_goal.normalized()
			velocity.x = dir.x * move_speed * 0.85
			velocity.z = dir.z * move_speed * 0.85
			_face_direction(dir, dt)
		_update_flight_height(my_pos, dt)
		if state_time >= attack_recovery_s:
			if get_current_target_node() != null:
				set_state("chase")
			else:
				set_state("patrol")

	func _step_kneel(dt: float) -> void:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 10.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 10.0))
		var ground_y: float = _sample_ground_y(get_world_pos())
		# Ground the falcon when poise-broken so melee players can hit its 2.0x weakpoint.
		velocity.y = clampf((ground_y + 0.6 - get_world_pos().y) * 6.0, -24.0, 6.0)
		_bank_roll = lerpf(_bank_roll, 0.0, minf(1.0, dt * 8.0))
		if state_time >= _active_kneel_duration_s:
			current_poise = 0.0
			if get_current_target_node() != null:
				set_state("chase")
			else:
				set_state("patrol")

	func _tick_visual_feedback(dt: float) -> void:
		super._tick_visual_feedback(dt)
		if visual_root != null:
			visual_root.rotation.z = lerpf(visual_root.rotation.z, _bank_roll, minf(1.0, dt * 6.0))
