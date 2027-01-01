class_name PoiHollows
extends Node3D

## Biome 0 (HOLLOWS — Sunless Hollows) landmark builder and sunless light anchors.
##
## Strictly adheres to Abyss Venture Slime Style:
##   - Solid props/stone: SlimeMat (anime_cel.gdshader), zero black outlines, zero StandardMaterial3D
##   - Luminous crystals: f1_crystal_cartoon.gdshader with base_blend_h = 0.0
##   - Braziers/campfires: f1_fire.gdshader + f1_fire_coals.gdshader volumetric flames
##   - Illumination: OmniLight3D registered with LightBudgetManager + FogVolume pools (zero sunlight)

const GLB_LANTERN_SHRINE: String = "res://assets/models/arena/terraced/T_LanternShrine.glb"
const GLB_CRYSTAL_CLUSTER: String = "res://assets/models/arena/terraced/T_CrystalCluster.glb"
const GLB_RUIN_ARCH: String = "res://assets/models/arena/terraced/T_RuinArch.glb"
const GLB_COLONNADE_3ARCH: String = "res://assets/models/arena/ruins/T_Colonnade3Arch.glb"
const GLB_BROKEN_COLUMN: String = "res://assets/models/arena/ruins/T_BrokenColumn.glb"
const GLB_FOOTBRIDGE_SPAN: String = "res://assets/models/arena/ruins/T_FootbridgeSpan.glb"
const GLB_BRIDGE_ROOT: String = "res://assets/models/arena/ruins/AC_E_BridgeRoot.glb"
const GLB_VIADUCT_BAY: String = "res://assets/models/arena/terraced/T_ViaductBay.glb"
const GLB_VIADUCT_HUB: String = "res://assets/models/arena/terraced/T_ViaductHub.glb"
const GLB_VIADUCT_PIER: String = "res://assets/models/arena/terraced/T_ViaductPier.glb"
const GLB_CROWN_ALTAR_DAIS: String = "res://assets/models/arena/terraced/T_CrownAltarDais.glb"
const GLB_BRAZIER_ALTAR: String = "res://assets/models/arena/terraced/T_BrazierAltar.glb"
const GLB_CLIFF_L: String = "res://assets/models/arena/terraced/T_CliffRock_L.glb"
const GLB_CLIFF_M: String = "res://assets/models/arena/terraced/T_CliffRock_M.glb"
const GLB_CLIFF_S: String = "res://assets/models/arena/terraced/T_CliffRock_S.glb"
const GLB_BREACH_ROOT: String = "res://assets/models/floor1/trees/breach_root.glb"
const GLB_VINE_HANG: String = "res://assets/models/arena/foliage/vine_hang.glb"
const GLB_FERN_BED: String = "res://assets/models/arena/foliage/fern_bed.glb"

const TEX_WALL: String = "res://assets/textures/floor1/nb3_wall_albedo.png"
const TEX_TRIM: String = "res://assets/textures/floor1/nb3_trim_albedo.png"
const TEX_FLOOR: String = "res://assets/textures/floor1/nb3_floor_albedo.png"
const TEX_MOSS: String = "res://assets/textures/floor1/nb3_moss_albedo.png"
const TEX_CLIFF: String = "res://assets/textures/arena/rock_cliff_albedo.png"
const TEX_COURT: String = "res://assets/textures/arena/court_floor_albedo.png"
const TEX_BARK: String = "res://assets/textures/floor1/trees/bark_woodland.png"

const SHADER_FIRE: String = "res://shaders/f1_fire.gdshader"
const SHADER_FIRE_COALS: String = "res://shaders/f1_fire_coals.gdshader"
const CHEST_SCRIPT_PATH: String = "res://scripts/systems/chest_container.gd"

# Forest Dungeon Ruins palette: sunlit mossy limestone, emerald canopy, warm golden-aqua god-rays.
const COL_AETHER_CYAN: Color = Color(0.28, 0.84, 0.98, 1.0)
const COL_PALE_AQUA: Color = Color(0.42, 0.90, 0.96, 1.0)
const COL_SUNLIT_GOLD: Color = Color(1.0, 0.88, 0.62, 1.0)
const COL_JADE_SPORE: Color = Color(0.26, 0.90, 0.66, 1.0)
const COL_GILDED_AMBER: Color = Color(0.96, 0.68, 0.24, 1.0)
const COL_LANTERN_AMBER: Color = Color(1.0, 0.72, 0.34, 1.0)
const COL_FIRE_LIGHT: Color = Color(1.0, 0.58, 0.24, 1.0)
const COL_FOG_CYAN: Color = Color(0.22, 0.52, 0.66, 1.0)
const COL_FOG_CYAN_EM: Color = Color(0.03, 0.10, 0.15, 1.0)
const COL_FOG_WARM: Color = Color(0.42, 0.36, 0.30, 1.0)
const COL_FOG_WARM_EM: Color = Color(0.05, 0.03, 0.015, 1.0)
const COL_STONE_RIM: Color = Color(0.62, 0.84, 0.96, 1.0)
const COL_ROOF_SLATE: Color = Color(0.32, 0.44, 0.54, 1.0)
const COL_BRONZE: Color = Color(0.56, 0.44, 0.26, 1.0)
const COL_WOOD_CHEST: Color = Color(0.44, 0.30, 0.20, 1.0)

# f1_fire.gdshader box dimensions (match shader constants WIDE = 0.62, TOP = 1.44).
const FIRE_BOX_WIDE: float = 0.62
const FIRE_BOX_MIN_Y: float = -0.12
const FIRE_BOX_MAX_Y: float = 1.44
const FIRE_SPARK_COUNT: int = 8

const WAYSTATION_IDS: Array[String] = [
	"hollows_waystation_south",
	"hollows_lantern_shrine",
	"hollows_brazier_bridge",
	"hollows_overlook_ridge",
]

const BOSS_TROPHY_SPECS: Array[Dictionary] = [
	{
		"boss_key": "colossus_heartstone",
		"boss_id": "aether_colossus",
		"trophy_id": "trophy_aether_colossus",
		"biome_id": Contracts.BiomeId.HOLLOWS,
		"label": "Aether Colossus",
		"color": COL_AETHER_CYAN,
		"fallback_angle": -PI * 0.5 + 0.34,
	},
	{
		"boss_key": "sovereign_resin_core",
		"boss_id": "mycelia_sovereign",
		"trophy_id": "trophy_mycelia_sovereign",
		"biome_id": Contracts.BiomeId.MYCELIAL,
		"label": "Mycelia Sovereign",
		"color": COL_JADE_SPORE,
		"fallback_angle": -PI * 0.78,
	},
	{
		"boss_key": "crown_of_khafre",
		"boss_id": "khafre",
		"trophy_id": "trophy_khafre",
		"biome_id": Contracts.BiomeId.GILDED,
		"label": "Khafre, Sunless Sovereign",
		"color": COL_GILDED_AMBER,
		"fallback_angle": PI * 0.24,
	},
]

const BOSS_KEY_ALIASES: Dictionary = {
	"colossus_heartstone": "colossus_heartstone",
	"aether_colossus": "colossus_heartstone",
	"trophy_aether_colossus": "colossus_heartstone",
	"sovereign_resin_core": "sovereign_resin_core",
	"mycelia_sovereign": "sovereign_resin_core",
	"trophy_mycelia_sovereign": "sovereign_resin_core",
	"crown_of_khafre": "crown_of_khafre",
	"khafre": "crown_of_khafre",
	"trophy_khafre": "crown_of_khafre",
}

var _built: bool = false
var _light_mgr: Node = null
var _env_node: Node = null
var _boss_altar_node: Node3D = null
var _trophy_stones: Array[Node3D] = []
var _trophy_stone_by_key: Dictionary = {}
var _trophy_hooks_by_key: Dictionary = {}
var _trophy_runes_by_key: Dictionary = {}
var _trophy_lights_by_key: Dictionary = {}
var _placed_trophies: Dictionary = {}
var _registered_lights: Array[Light3D] = []

var _glb_cache: Dictionary = {}
var _mat_wall: ShaderMaterial = null
var _mat_trim: ShaderMaterial = null
var _mat_floor: ShaderMaterial = null
var _mat_roof: ShaderMaterial = null
var _mat_rock: ShaderMaterial = null
var _mat_bronze: ShaderMaterial = null
var _mat_wood: ShaderMaterial = null
var _mat_root_leaf: ShaderMaterial = null
var _mat_fern: ShaderMaterial = null
var _mat_crystal_cyan: ShaderMaterial = null
var _mat_crystal_aqua: ShaderMaterial = null
var _mat_crystal_jade: ShaderMaterial = null
var _mat_crystal_amber: ShaderMaterial = null
var _mat_coals: ShaderMaterial = null
var _fire_shader: Shader = null
var _fire_mesh: ArrayMesh = null
var _coal_mesh: ArrayMesh = null

var _sanctuary_pos: Vector3 = Vector3.ZERO
var _boss_altar_pos: Vector3 = Vector3.ZERO
var _count_waystations: int = 0
var _count_crystal_grottos: int = 0
var _count_viaduct_segments: int = 0
var _count_ruin_arches: int = 0
var _count_crystal_clusters: int = 0
var _count_chests: int = 0
var _count_fog_volumes: int = 0
var _count_fires: int = 0


func build(world_gen: WorldGen, light_mgr: Node = null, env_node: Node = null) -> void:
	_reset_state()
	name = "PoiHollows"
	_light_mgr = light_mgr
	_env_node = env_node
	if world_gen == null:
		push_warning("PoiHollows.build: world_gen is null")
		return

	_init_shared_resources()

	var anchors: Array[Dictionary] = world_gen.get_poi_anchors(Contracts.BiomeId.HOLLOWS)
	var by_id: Dictionary = {}
	for entry: Dictionary in anchors:
		by_id[String(entry.get("id", ""))] = entry

	# 1. Starter Standing Stones sanctuary near spawn clearing.
	_build_starter_sanctuary(world_gen)

	# 2. Four lantern-lit waystations guiding sightlines toward Boss 1 and Biome 1/2 corridors.
	for i: int in range(WAYSTATION_IDS.size()):
		var ws_id: String = WAYSTATION_IDS[i]
		if not by_id.has(ws_id):
			continue
		var entry: Dictionary = by_id[ws_id] as Dictionary
		var pos: Vector3 = entry.get("pos", Vector3.ZERO) as Vector3
		var target_pt: Vector3 = _waystation_look_target(ws_id, world_gen)
		_build_waystation(world_gen, ws_id, pos, target_pt, ws_id == "hollows_brazier_bridge")

	# 3. Crystal grotto & ruined viaduct + colossal ruins landmarks.
	if by_id.has("hollows_crystal_grove_west"):
		var g_entry: Dictionary = by_id["hollows_crystal_grove_west"] as Dictionary
		_build_crystal_grotto(world_gen, g_entry.get("pos", Vector3.ZERO) as Vector3, float(g_entry.get("radius", 22.0)))

	if by_id.has("hollows_viaduct_ruins"):
		var v_entry: Dictionary = by_id["hollows_viaduct_ruins"] as Dictionary
		_build_viaduct_ruins(world_gen, v_entry.get("pos", Vector3.ZERO) as Vector3, float(v_entry.get("radius", 26.0)))

	if by_id.has("hollows_colossal_ruins"):
		var c_entry: Dictionary = by_id["hollows_colossal_ruins"] as Dictionary
		_build_colossal_ruins(world_gen, c_entry.get("pos", Vector3.ZERO) as Vector3, float(c_entry.get("radius", 24.0)))

	# 4. Boss 1 Crown Altar (Aether Colossus).
	_build_boss_crown_altar(world_gen)

	# 5. Subtle roadside lantern cairns guiding new players north from spawn to Boss 1.
	_build_north_road_markers(world_gen)

	# 6. Starter loot chests near ruins holding Aether Shards and starter supplies.
	_build_starter_chests(world_gen, by_id)

	_built = true


func get_boss_altar_node() -> Node3D:
	return _boss_altar_node


func get_trophy_stones() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for stone: Node3D in _trophy_stones:
		out.append(stone)
	return out


func place_trophy(boss_key: String) -> bool:
	var raw_key: String = boss_key.strip_edges().to_lower()
	if not BOSS_KEY_ALIASES.has(raw_key):
		return false
	var canon: String = String(BOSS_KEY_ALIASES[raw_key])
	if not _trophy_stone_by_key.has(canon):
		return false

	var stone: Node3D = _trophy_stone_by_key[canon] as Node3D
	var hook: Node3D = _trophy_hooks_by_key[canon] as Node3D
	if _placed_trophies.get(canon, false):
		return true

	_placed_trophies[canon] = true
	stone.set_meta("trophy_placed", true)

	var spec: Dictionary = _find_boss_spec(canon)
	var col: Color = spec.get("color", COL_AETHER_CYAN) as Color

	if hook != null and is_instance_valid(hook):
		var old_crest: Node = hook.get_node_or_null("MountedTrophyCrest")
		if old_crest != null:
			old_crest.free()
		var crest: Node3D = _build_trophy_crest(canon, col)
		crest.name = "MountedTrophyCrest"
		hook.add_child(crest)

	if _trophy_runes_by_key.has(canon):
		var rune_mi: MeshInstance3D = _trophy_runes_by_key[canon] as MeshInstance3D
		if is_instance_valid(rune_mi) and rune_mi.material_override is ShaderMaterial:
			var rmat: ShaderMaterial = (rune_mi.material_override as ShaderMaterial).duplicate() as ShaderMaterial
			rmat.set_shader_parameter("energy", 2.35)
			rmat.set_shader_parameter("pulse_amount", 0.24)
			rmat.set_shader_parameter("bloom_boost", 0.92)
			rune_mi.material_override = rmat

	if _trophy_lights_by_key.has(canon):
		var l: OmniLight3D = _trophy_lights_by_key[canon] as OmniLight3D
		if is_instance_valid(l):
			l.light_energy = 2.6
			l.omni_range = 16.0

	return true


func get_stats() -> Dictionary:
	return {
		"built": _built,
		"biome_id": Contracts.BiomeId.HOLLOWS,
		"spawn_sanctuary_pos": _sanctuary_pos,
		"boss_altar_pos": _boss_altar_pos,
		"trophy_stones": _trophy_stones.size(),
		"trophies_placed": _placed_trophies.size(),
		"waystations": _count_waystations,
		"crystal_grottos": _count_crystal_grottos,
		"viaduct_segments": _count_viaduct_segments,
		"ruin_arches": _count_ruin_arches,
		"crystal_clusters": _count_crystal_clusters,
		"chests": _count_chests,
		"lights": _registered_lights.size(),
		"fog_volumes": _count_fog_volumes,
		"fires": _count_fires,
		"standard_materials": _count_standard_materials_recursive(self),
	}


# ---------------------------------------------------------------------------
# Internal lifecycle & shared Slime-Style resource factory
# ---------------------------------------------------------------------------

func _reset_state() -> void:
	for light: Light3D in _registered_lights:
		if is_instance_valid(light) and _light_mgr != null and _light_mgr.has_method("unregister_light"):
			_light_mgr.call("unregister_light", light)
	_registered_lights.clear()
	_trophy_stones.clear()
	_trophy_stone_by_key.clear()
	_trophy_hooks_by_key.clear()
	_trophy_runes_by_key.clear()
	_trophy_lights_by_key.clear()
	_placed_trophies.clear()
	_boss_altar_node = null
	_sanctuary_pos = Vector3.ZERO
	_boss_altar_pos = Vector3.ZERO
	_count_waystations = 0
	_count_crystal_grottos = 0
	_count_viaduct_segments = 0
	_count_ruin_arches = 0
	_count_crystal_clusters = 0
	_count_chests = 0
	_count_fog_volumes = 0
	_count_fires = 0
	_built = false

	for child: Node in get_children():
		remove_child(child)
		child.free()


func _init_shared_resources() -> void:
	if _mat_wall != null:
		return

	_mat_wall = SlimeMat.make_cel({
		"preset": "stone_prop",
		"albedo_tex": TEX_WALL,
		"base_color": Color.WHITE,
		"map_mode": 2,
		"map_tile": 0.24,
		"albedo_saturation": 0.78,
		"self_glow": 0.14,
		"edge_strength": 0.34,
		"under_fade": 0.30,
		"rim_color": COL_STONE_RIM,
		"rim_intensity": 0.14,
	})
	_mat_trim = SlimeMat.make_cel({
		"preset": "stone_prop",
		"albedo_tex": TEX_TRIM,
		"base_color": Color.WHITE,
		"map_mode": 2,
		"map_tile": 0.28,
		"albedo_saturation": 0.74,
		"self_glow": 0.16,
		"edge_strength": 0.32,
		"under_fade": 0.26,
		"rim_color": COL_STONE_RIM,
		"rim_intensity": 0.16,
	})
	_mat_floor = SlimeMat.make_cel({
		"preset": "stone_prop",
		"albedo_tex": TEX_COURT,
		"base_color": Color.WHITE,
		"map_mode": 2,
		"map_tile": 0.18,
		"albedo_saturation": 0.76,
		"self_glow": 0.14,
		"edge_strength": 0.30,
		"under_fade": 0.26,
		"rim_color": COL_STONE_RIM,
		"rim_intensity": 0.13,
	})
	_mat_roof = SlimeMat.make_cel({
		"preset": "stone_prop",
		"albedo_tex": TEX_MOSS,
		"base_color": COL_ROOF_SLATE,
		"map_mode": 2,
		"map_tile": 0.34,
		"albedo_saturation": 0.80,
		"self_glow": 0.14,
		"edge_strength": 0.38,
		"under_fade": 0.32,
		"rim_color": Color(0.56, 0.88, 0.96, 1.0),
		"rim_intensity": 0.18,
	})
	_mat_rock = BiomeMaterials.make_rock_material(Contracts.BiomeId.HOLLOWS)
	_mat_bronze = SlimeMat.make_cel({
		"preset": "metal",
		"base_color": COL_BRONZE,
		"use_texture": false,
		"gloss": 0.62,
		"self_glow": 0.16,
		"edge_strength": 0.50,
		"rim_color": COL_LANTERN_AMBER,
		"rim_intensity": 0.20,
	})
	_mat_wood = SlimeMat.make_cel({
		"preset": "wood",
		"albedo_tex": TEX_BARK,
		"base_color": Color(0.86, 0.74, 0.64, 1.0),
		"map_mode": 2,
		"map_tile": 0.55,
		"albedo_saturation": 0.62,
		"self_glow": 0.12,
		"edge_strength": 0.44,
		"under_fade": 0.32,
		"rim_color": Color(0.76, 0.86, 0.94, 1.0),
		"rim_intensity": 0.12,
	})
	_mat_root_leaf = BiomeMaterials.make_foliage_leaf_material(Contracts.BiomeId.HOLLOWS)
	_mat_root_leaf.set_shader_parameter("col_deep", Color("1b5e38"))
	_mat_root_leaf.set_shader_parameter("col_mid", Color("3c984c"))
	_mat_root_leaf.set_shader_parameter("col_light", Color("a6e664"))
	_mat_root_leaf.set_shader_parameter("wood_col", Color("4e4032"))
	_mat_root_leaf.set_shader_parameter("self_glow", 0.14)
	_mat_root_leaf.set_shader_parameter("through", 1.35)
	_mat_root_leaf.set_shader_parameter("far_end", 140.0)
	_mat_fern = BiomeMaterials.make_foliage_plant_material(Contracts.BiomeId.HOLLOWS)
	_mat_fern.set_shader_parameter("col_deep", Color("1e6238"))
	_mat_fern.set_shader_parameter("col_mid", Color("429e4c"))
	_mat_fern.set_shader_parameter("col_light", Color("9ce062"))
	_mat_fern.set_shader_parameter("accent_a", Color("ffe87a"))
	_mat_fern.set_shader_parameter("accent_b", Color("8cd8ff"))
	_mat_fern.set_shader_parameter("glow_strength", 0.16)
	_mat_fern.set_shader_parameter("far_end", 115.0)

	_mat_crystal_cyan = BiomeMaterials.make_crystal_material(COL_AETHER_CYAN, 1.75)
	_mat_crystal_aqua = BiomeMaterials.make_crystal_material(COL_PALE_AQUA, 1.55)
	_mat_crystal_jade = BiomeMaterials.make_crystal_material(COL_JADE_SPORE, 1.65)
	_mat_crystal_amber = BiomeMaterials.make_crystal_material(COL_GILDED_AMBER, 1.75)
	# Explicitly enforce base_blend_h = 0.0 on every crystal material.
	for cm: ShaderMaterial in [_mat_crystal_cyan, _mat_crystal_aqua, _mat_crystal_jade, _mat_crystal_amber]:
		cm.set_shader_parameter("base_blend_h", 0.0)

	if ResourceLoader.exists(SHADER_FIRE):
		_fire_shader = load(SHADER_FIRE) as Shader
	if ResourceLoader.exists(SHADER_FIRE_COALS):
		_mat_coals = ShaderMaterial.new()
		_mat_coals.shader = load(SHADER_FIRE_COALS) as Shader
		_mat_coals.next_pass = null

	_fire_mesh = _build_fire_volume_mesh()
	_coal_mesh = _build_coal_bed_mesh()


# ---------------------------------------------------------------------------
# 1. Starter Standing Stones Sanctuary
# ---------------------------------------------------------------------------

func _build_starter_sanctuary(world_gen: WorldGen) -> void:
	var spawn_pos: Vector3 = world_gen.get_spawn_pos()
	# Center the sacred circle on the flat clearing pad just ahead of the player spawn offset.
	var cx: float = spawn_pos.x
	var cz: float = spawn_pos.z - WorldGen.SPAWN_OFFSET_Z
	var cy: float = world_gen.sample_height(cx, cz)
	_sanctuary_pos = Vector3(cx, cy, cz)

	var root := Node3D.new()
	root.name = "StarterStandingStones"
	root.position = _sanctuary_pos
	add_child(root)

	# Dressed circular stone hearth platform beneath the central brazier.
	var plinth := MeshInstance3D.new()
	plinth.name = "SanctuaryPlinth"
	var plinth_cyl := CylinderMesh.new()
	plinth_cyl.top_radius = 12.6
	plinth_cyl.bottom_radius = 13.4
	plinth_cyl.height = 0.65
	plinth_cyl.radial_segments = 24
	plinth.mesh = plinth_cyl
	plinth.position = Vector3(0.0, -0.24, 0.0)
	plinth.material_override = _mat_floor
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(plinth)

	# Central starter brazier campfire with volumetric f1_fire flames.
	var brazier: Node3D = _spawn_brazier(root, Vector3.ZERO, 1.15, 1.25, 10, true, 0.13)
	brazier.name = "StarterBrazier"

	# Subtle upward cyan-indigo fill + diagonal sunlit golden-aqua god-ray shaft across the ruins.
	_add_omni_light(root, Vector3(0.0, 5.2, 0.0), COL_PALE_AQUA, 1.5, 28.0, 6, false, "SanctuaryVaultFill")
	_add_canopy_shaft(root, Vector3(-13.0, 32.0, 12.0), COL_SUNLIT_GOLD.lerp(COL_PALE_AQUA, 0.35), 8.0, 64.0, 32.0, 8, "SanctuaryCanopyShaft", Vector3(0.0, 1.5, 0.0))

	# Soft glowing FogVolume ground halo cradling the sanctuary ring.
	_add_fog_volume(
		root,
		Vector3(0.0, 2.2, 0.0),
		Vector3(34.0, 7.2, 34.0),
		0.055,
		COL_FOG_CYAN,
		COL_FOG_CYAN_EM
	)
	_add_fog_volume(
		root,
		Vector3(0.0, 1.8, 0.0),
		Vector3(14.0, 5.2, 14.0),
		0.038,
		COL_FOG_WARM,
		COL_FOG_WARM_EM
	)

	# 3 tall runic monoliths (1 trophy hook per boss), oriented toward their respective boss altars.
	var stone_radius: float = 10.6
	var used_angles: Array[float] = []
	for idx: int in range(BOSS_TROPHY_SPECS.size()):
		var spec: Dictionary = BOSS_TROPHY_SPECS[idx] as Dictionary
		var boss_key: String = String(spec["boss_key"])
		var b_id: int = int(spec["biome_id"])
		var boss_pos: Vector3 = world_gen.get_boss_altar_pos(b_id)
		var angle: float = float(spec["fallback_angle"])
		var to_boss := Vector2(boss_pos.x - cx, boss_pos.z - cz)
		if to_boss.length() > 1.0:
			angle = atan2(to_boss.y, to_boss.x)
		angle = _resolve_monolith_angle(world_gen, cx, cz, stone_radius, angle, used_angles, spawn_pos)
		used_angles.append(angle)

		var lx: float = cos(angle) * stone_radius
		var lz: float = sin(angle) * stone_radius
		var ly: float = world_gen.sample_height(cx + lx, cz + lz) - cy
		var stone_yaw: float = atan2(-lx, -lz) # Face inward toward the central brazier.

		var stone: Node3D = _build_runic_monolith(spec, idx)
		stone.position = Vector3(lx, ly, lz)
		stone.rotation.y = stone_yaw
		root.add_child(stone)
		_trophy_stones.append(stone)
		_trophy_stone_by_key[boss_key] = stone

	# Small flanking rock clusters and glowing crystals around the sanctuary outer rim.
	var rim_angles: Array[float] = [-2.25, -0.75, 0.25, 1.95, 2.75]
	for k: int in range(rim_angles.size()):
		var a: float = rim_angles[k]
		var rr: float = 15.2 + float(k % 2) * 2.4
		var rx: float = cx + cos(a) * rr
		var rz: float = cz + sin(a) * rr
		if world_gen.is_road(rx, rz) > 0.25:
			continue
		var ry: float = world_gen.sample_height(rx, rz) - cy
		_spawn_cliff_rock(root, Vector3(rx, ry, rz), k, a + 0.6, 0.95 + float(k % 3) * 0.22)
		if k % 2 == 0:
			_spawn_crystal_cluster(root, Vector3(rx + cos(a + 0.22) * 1.8, ry, rz + sin(a + 0.22) * 1.8), 0.58 + float(k) * 0.06, a, _mat_crystal_aqua, false, 0.0)

	# Moss-draped ancient ruin arches framing the sanctuary clearing + giant overgrown breach_root tendrils.
	var arch_angles: Array[float] = [-PI * 0.85, -0.20]
	for arch_a: float in arch_angles:
		var alx: float = cos(arch_a) * 15.8
		var alz: float = sin(arch_a) * 15.8
		if world_gen.is_road(cx + alx, cz + alz) > 0.30:
			continue
		var aly: float = world_gen.sample_height(cx + alx, cz + alz) - cy
		var arch_node: Node3D = _spawn_ruin_arch(root, Vector3(alx, aly, alz), atan2(-alx, -alz), 1.16)
		_spawn_vine_drape(arch_node, Vector3(0.0, 7.6, 0.4), 1.25, arch_a)

	var root_angles: Array[float] = [-2.55, -1.05, 0.65, 2.35]
	for r_i: int in range(root_angles.size()):
		var ra: float = root_angles[r_i]
		var rrad: float = 14.4 + float(r_i % 2) * 2.1
		var rlx: float = cos(ra) * rrad
		var rlz: float = sin(ra) * rrad
		if world_gen.is_road(cx + rlx, cz + rlz) > 0.28:
			continue
		var rly: float = world_gen.sample_height(cx + rlx, cz + rlz) - cy
		_spawn_breach_root(root, Vector3(rlx, rly, rlz), atan2(-rlx, -rlz) + 0.55, 0.88 + float(r_i % 2) * 0.24)
		_spawn_fern_clump(root, Vector3(rlx * 0.90, rly, rlz * 0.90), 1.15 + float(r_i % 3) * 0.22, ra)

	# Overgrown 3-arch forest dungeon colonnades framing the northern temple sightline.
	var colonnade_angles: Array[float] = [-2.22, -0.82]
	for col_a: float in colonnade_angles:
		var clx: float = cos(col_a) * 23.0
		var clz: float = sin(col_a) * 23.0
		if world_gen.is_road(cx + clx, cz + clz) > 0.30:
			continue
		var cly: float = world_gen.sample_height(cx + clx, cz + clz) - cy
		var col3_node: Node3D = _spawn_colonnade_3arch(root, Vector3(clx, cly, clz), atan2(-clx, -clz), 1.05)
		_spawn_vine_drape(col3_node, Vector3(-5.8, 9.2, 0.6), 1.35, col_a + 0.3)
		_spawn_vine_drape(col3_node, Vector3(5.8, 9.2, -0.6), 1.25, col_a - 0.5)
		_spawn_fern_clump(col3_node, Vector3(-6.4, 0.0, 1.4), 1.45, col_a)
		_spawn_fern_clump(col3_node, Vector3(6.4, 0.0, 1.2), 1.35, col_a + 1.2)

	# Mossy broken columns anchoring the outer sanctuary ring.
	var bcol_angles: Array[float] = [-2.90, -1.62, -0.05, 1.18, 2.88]
	for bc_i: int in range(bcol_angles.size()):
		var bca: float = bcol_angles[bc_i]
		var bcr: float = 16.4 + float(bc_i % 2) * 2.6
		var bclx: float = cos(bca) * bcr
		var bclz: float = sin(bca) * bcr
		if world_gen.is_road(cx + bclx, cz + bclz) > 0.28:
			continue
		var bcly: float = world_gen.sample_height(cx + bclx, cz + bclz) - cy
		_spawn_broken_column(root, Vector3(bclx, bcly, bclz), bca * 1.4, 0.96 + float(bc_i % 3) * 0.16, 0.06 if (bc_i % 2 == 0) else -0.05)
		_spawn_fern_clump(root, Vector3(bclx * 0.92, bcly, bclz * 0.92), 1.18, bca + 0.5)


func _resolve_monolith_angle(
	world_gen: WorldGen,
	cx: float,
	cz: float,
	radius: float,
	desired: float,
	used: Array[float],
	spawn_pos: Vector3
) -> float:
	var candidate: float = desired
	for attempt: int in range(16):
		var px: float = cx + cos(candidate) * radius
		var pz: float = cz + sin(candidate) * radius
		var clear_road: bool = world_gen.is_road(px, pz) < 0.30
		var clear_spawn: bool = Vector2(px - spawn_pos.x, pz - spawn_pos.z).length() >= 6.2
		var clear_others: bool = true
		for prev: float in used:
			var diff: float = absf(wrapf(candidate - prev, -PI, PI))
			if diff < 0.72:
				clear_others = false
				break
		if clear_road and clear_spawn and clear_others:
			return candidate
		var sign_dir: float = 1.0 if (attempt % 2 == 0) else -1.0
		candidate = desired + sign_dir * float(attempt / 2 + 1) * 0.24
	return desired


func _build_runic_monolith(spec: Dictionary, index: int) -> Node3D:
	var boss_key: String = String(spec["boss_key"])
	var col: Color = spec["color"] as Color

	var stone := Node3D.new()
	stone.name = "StandingStone_%s" % String(spec["boss_id"])
	stone.add_to_group(Contracts.GRP_INTERACT)
	stone.set_meta("boss_key", boss_key)
	stone.set_meta("boss_id", String(spec["boss_id"]))
	stone.set_meta("trophy_id", String(spec["trophy_id"]))
	stone.set_meta("display_name", "Trophy Stone: %s" % String(spec["label"]))
	stone.set_meta("trophy_placed", false)

	var body := StaticBody3D.new()
	body.name = "Collision"
	var col_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 7.6, 1.4)
	col_shape.shape = box
	col_shape.position = Vector3(0.0, 3.6, 0.0)
	body.add_child(col_shape)
	stone.add_child(body)

	# Tapered chamfered tall stone slab (tall distinct silhouettes: 6.9–7.8 m).
	var height: float = 7.6 if index == 0 else (7.1 if index == 1 else 6.8)
	var monolith := MeshInstance3D.new()
	monolith.name = "MonolithMesh"
	monolith.mesh = _build_monolith_mesh(height, 1.18, 0.68)
	monolith.material_override = _mat_wall
	monolith.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	stone.add_child(monolith)

	# Stepped pale trim collar base anchoring the slab cleanly into the clearing.
	var base := MeshInstance3D.new()
	base.name = "MonolithBase"
	var base_box := CylinderMesh.new()
	base_box.top_radius = 1.52
	base_box.bottom_radius = 1.85
	base_box.height = 0.72
	base_box.radial_segments = 6
	base.mesh = base_box
	base.position = Vector3(0.0, 0.16, 0.0)
	base.material_override = _mat_trim
	stone.add_child(base)

	# Glowing carved rune crystal inlay stripe running down the front face (+Z faces brazier).
	var rune_mat: ShaderMaterial = BiomeMaterials.make_crystal_material(col, 0.95)
	rune_mat.set_shader_parameter("base_blend_h", 0.0)
	var rune_mi := MeshInstance3D.new()
	rune_mi.name = "RuneInlay"
	var rune_prism := BoxMesh.new()
	rune_prism.size = Vector3(0.32, height * 0.56, 0.14)
	rune_mi.mesh = rune_prism
	rune_mi.position = Vector3(0.0, height * 0.49, 0.56)
	rune_mi.material_override = rune_mat
	rune_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stone.add_child(rune_mi)
	_trophy_runes_by_key[boss_key] = rune_mi

	# Trophy hook anchor + dormant crystal socket bezel.
	var hook := Node3D.new()
	hook.name = "TrophyHook"
	hook.position = Vector3(0.0, 2.75, 0.72)
	stone.add_child(hook)

	var socket := MeshInstance3D.new()
	socket.name = "HookSocket"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.34
	torus.outer_radius = 0.46
	torus.rings = 16
	torus.ring_segments = 8
	socket.mesh = torus
	socket.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	socket.material_override = _mat_bronze
	hook.add_child(socket)
	_trophy_hooks_by_key[boss_key] = hook

	var stone_light: OmniLight3D = _add_omni_light(
		stone,
		Vector3(0.0, 3.2, 1.35),
		col,
		0.95,
		11.0,
		4,
		false,
		"RuneLight"
	)
	_trophy_lights_by_key[boss_key] = stone_light

	return stone


func _build_trophy_crest(boss_key: String, col: Color) -> Node3D:
	var crest := Node3D.new()
	var gem_mat: ShaderMaterial = BiomeMaterials.make_crystal_material(col, 2.2)
	gem_mat.set_shader_parameter("base_blend_h", 0.0)

	var backing := MeshInstance3D.new()
	backing.name = "CrestBacking"
	var disc := CylinderMesh.new()
	disc.top_radius = 0.46
	disc.bottom_radius = 0.52
	disc.height = 0.14
	disc.radial_segments = 8
	backing.mesh = disc
	backing.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	backing.material_override = _mat_bronze
	crest.add_child(backing)

	var core := MeshInstance3D.new()
	core.name = "CrestGem"
	if boss_key == "sovereign_resin_core":
		# Luminous cap-horn silhouette.
		var cap := SphereMesh.new()
		cap.radius = 0.34
		cap.height = 0.50
		cap.radial_segments = 12
		cap.rings = 8
		core.mesh = cap
		core.position = Vector3(0.0, 0.05, 0.18)
	elif boss_key == "crown_of_khafre":
		# Stepped solar diadem spire.
		var diadem := CylinderMesh.new()
		diadem.top_radius = 0.18
		diadem.bottom_radius = 0.38
		diadem.height = 0.42
		diadem.radial_segments = 6
		core.mesh = diadem
		core.position = Vector3(0.0, 0.06, 0.18)
	else:
		# Aether Colossus faceted heartstone diamond.
		var heart := PrismMesh.new()
		heart.size = Vector3(0.56, 0.68, 0.34)
		core.mesh = heart
		core.position = Vector3(0.0, 0.06, 0.18)
	core.material_override = gem_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crest.add_child(core)

	# Flanking horn/wing prongs for unmistakable trophy silhouette.
	for side: float in [-1.0, 1.0]:
		var wing := MeshInstance3D.new()
		var prong := PrismMesh.new()
		prong.size = Vector3(0.18, 0.54, 0.14)
		wing.mesh = prong
		wing.position = Vector3(side * 0.40, 0.16, 0.14)
		wing.rotation_degrees = Vector3(0.0, 0.0, -side * 34.0)
		wing.material_override = _mat_bronze if boss_key == "crown_of_khafre" else gem_mat
		crest.add_child(wing)

	return crest


# ---------------------------------------------------------------------------
# 2. Four Lantern-Lit Waystations
# ---------------------------------------------------------------------------

func _waystation_look_target(ws_id: String, world_gen: WorldGen) -> Vector3:
	match ws_id:
		"hollows_lantern_shrine":
			return world_gen.get_boss_altar_pos(Contracts.BiomeId.MYCELIAL)
		"hollows_brazier_bridge":
			return world_gen.get_boss_altar_pos(Contracts.BiomeId.GILDED)
		"hollows_overlook_ridge":
			return world_gen.get_spawn_pos()
		_:
			return world_gen.get_boss_altar_pos(Contracts.BiomeId.HOLLOWS)


func _build_waystation(
	world_gen: WorldGen,
	ws_id: String,
	anchor_pos: Vector3,
	look_target: Vector3,
	add_brazier: bool
) -> void:
	var wy: float = world_gen.sample_height(anchor_pos.x, anchor_pos.z)
	var ws_root := Node3D.new()
	ws_root.name = "Waystation_%s" % ws_id
	ws_root.position = Vector3(anchor_pos.x, wy, anchor_pos.z)
	var dir := Vector2(look_target.x - anchor_pos.x, look_target.z - anchor_pos.z)
	var yaw: float = atan2(dir.x, dir.y) if dir.length() > 0.1 else 0.0
	ws_root.rotation.y = yaw
	add_child(ws_root)
	_count_waystations += 1

	# Ruin Arch framing the forward sightline along the corridor.
	var arch_pos := Vector3(0.0, 0.0, 4.8)
	var arch_wy: float = world_gen.sample_height(
		anchor_pos.x + sin(yaw) * arch_pos.z,
		anchor_pos.z + cos(yaw) * arch_pos.z
	) - wy
	_spawn_ruin_arch(ws_root, Vector3(0.0, arch_wy, 4.8), 0.0, 1.08)

	# Lantern Shrine positioned beside the arch so the walkable lane stays unobstructed.
	var shrine_off := Vector3(-4.2, 0.0, -0.6)
	var shrine_world := ws_root.position + shrine_off.rotated(Vector3.UP, yaw)
	var shrine_local_y: float = world_gen.sample_height(shrine_world.x, shrine_world.z) - wy
	_spawn_lantern_shrine(ws_root, Vector3(shrine_off.x, shrine_local_y, shrine_off.z), 0.25, 1.05, true)

	# Opposite crystal marker beacon for dual cyan/amber sightline readability through fog.
	var cry_off := Vector3(4.6, 0.0, -1.2)
	var cry_world := ws_root.position + cry_off.rotated(Vector3.UP, yaw)
	var cry_local_y: float = world_gen.sample_height(cry_world.x, cry_world.z) - wy
	_spawn_crystal_cluster(ws_root, Vector3(cry_off.x, cry_local_y, cry_off.z), 0.85, 0.9, _mat_crystal_cyan, true, 1.85)

	if add_brazier:
		var br_off := Vector3(0.0, 0.0, -4.4)
		var br_world := ws_root.position + br_off.rotated(Vector3.UP, yaw)
		var br_local_y: float = world_gen.sample_height(br_world.x, br_world.z) - wy
		_spawn_brazier(ws_root, Vector3(br_off.x, br_local_y, br_off.z), 1.0, 1.0, 7, false, 1.7)

	# Waystation mist halo so light shafts bloom dramatically in volumetric fog.
	_add_fog_volume(
		ws_root,
		Vector3(0.0, 2.8, 1.0),
		Vector3(24.0, 8.5, 24.0),
		0.045,
		COL_FOG_CYAN,
		COL_FOG_CYAN_EM
	)

	# Flanking boulders grounding the shrine into the terrain.
	_spawn_cliff_rock(ws_root, Vector3(-6.8, -0.1, 2.4), 1, 0.8, 0.85)
	_spawn_cliff_rock(ws_root, Vector3(6.6, -0.1, 2.6), 2, 2.2, 0.92)


# ---------------------------------------------------------------------------
# 3. Crystal Grotto, Ruined Viaduct & Colossal Ruins
# ---------------------------------------------------------------------------

func _build_crystal_grotto(world_gen: WorldGen, center: Vector3, radius: float) -> void:
	var cy: float = world_gen.sample_height(center.x, center.z)
	var root := Node3D.new()
	root.name = "CrystalGrottoWest"
	root.position = Vector3(center.x, cy, center.z)
	add_child(root)
	_count_crystal_grottos += 1

	# Hero centerpiece cluster towering in the center of the glowing grotto.
	_spawn_crystal_cluster(root, Vector3(0.0, 0.0, 0.0), 1.65, 0.4, _mat_crystal_cyan, true, 2.8)

	# Ring of 6 sculpted glowing crystal outcrops + rock boulders framing the basin.
	for i: int in range(6):
		var ang: float = float(i) * (TAU / 6.0) + 0.3
		var dist: float = radius * 0.48 + float(i % 2) * 3.2
		var lx: float = cos(ang) * dist
		var lz: float = sin(ang) * dist
		var ly: float = world_gen.sample_height(center.x + lx, center.z + lz) - cy
		var cmat: ShaderMaterial = _mat_crystal_cyan if (i % 2 == 0) else _mat_crystal_aqua
		var has_light: bool = (i % 2 == 0)
		_spawn_crystal_cluster(root, Vector3(lx, ly, lz), 0.92 + float(i % 3) * 0.24, ang + 1.1, cmat, has_light, 2.0)

		var bx: float = cos(ang + 0.42) * (radius * 0.72)
		var bz: float = sin(ang + 0.42) * (radius * 0.72)
		var by: float = world_gen.sample_height(center.x + bx, center.z + bz) - cy
		_spawn_cliff_rock(root, Vector3(bx, by, bz), i % 3, ang, 1.35 + float(i % 2) * 0.45)

	# Cool cyan volumetric mist pool saturating the grotto floor.
	_add_fog_volume(
		root,
		Vector3(0.0, 3.4, 0.0),
		Vector3(radius * 2.1, 10.5, radius * 2.1),
		0.072,
		COL_FOG_CYAN,
		_scale_color(COL_FOG_CYAN_EM, 1.8)
	)


func _build_viaduct_ruins(world_gen: WorldGen, center: Vector3, radius: float) -> void:
	var cy: float = world_gen.sample_height(center.x, center.z)
	var root := Node3D.new()
	root.name = "RuinedViaduct"
	root.position = Vector3(center.x, cy, center.z)
	var yaw: float = 0.42
	root.rotation.y = yaw
	add_child(root)

	# Elevated central viaduct hub + 3 broken spanning bays (Z stride 10.0m matching T_ViaductBay length 10.41m).
	var deck_y: float = 5.4
	_spawn_viaduct_hub(root, Vector3(0.0, deck_y, 0.0))
	_spawn_viaduct_bay(root, Vector3(0.0, deck_y, 11.4), 0.0)
	_spawn_viaduct_bay(root, Vector3(0.0, deck_y, -11.4), PI)
	_spawn_viaduct_bay(root, Vector3(11.4, deck_y - 0.15, 0.0), PI * 0.5)

	# Supporting tall viaduct piers grounded cleanly under bay ends.
	var pier_offsets: Array[Vector3] = [
		Vector3(0.0, deck_y, 16.2),
		Vector3(0.0, deck_y, -16.2),
		Vector3(16.2, deck_y - 0.15, 0.0),
	]
	for p_off: Vector3 in pier_offsets:
		_spawn_viaduct_pier(root, p_off, 0.0 if absf(p_off.z) > absf(p_off.x) else PI * 0.5)

	# Collapsed ruin arch and crystal grotto beneath the viaduct vault shadow.
	_spawn_ruin_arch(root, Vector3(-11.5, 0.0, 2.5), PI * 0.48, 1.05)
	_spawn_crystal_cluster(root, Vector3(-5.8, 0.0, 7.6), 1.08, 0.7, _mat_crystal_cyan, true, 2.2)
	_spawn_crystal_cluster(root, Vector3(6.4, 0.0, -7.8), 0.94, 2.4, _mat_crystal_aqua, true, 1.9)
	_spawn_cliff_rock(root, Vector3(8.5, 0.0, 8.2), 0, 1.2, 1.25)
	_spawn_cliff_rock(root, Vector3(-14.2, 0.0, -8.5), 1, 2.5, 1.4)

	_add_fog_volume(
		root,
		Vector3(0.0, 3.2, 0.0),
		Vector3(radius * 2.0, 9.5, radius * 2.0),
		0.058,
		COL_FOG_CYAN,
		_scale_color(COL_FOG_CYAN_EM, 1.5)
	)


func _build_colossal_ruins(world_gen: WorldGen, center: Vector3, radius: float) -> void:
	var cy: float = world_gen.sample_height(center.x, center.z)
	var root := Node3D.new()
	root.name = "ColossalRuins"
	root.position = Vector3(center.x, cy, center.z)
	add_child(root)

	# Broken ring of monumental ruin arches and standing piers framing an old sanctum.
	for i: int in range(3):
		var ang: float = -0.8 + float(i) * 2.05
		var rr: float = radius * 0.56
		var ax: float = cos(ang) * rr
		var az: float = sin(ang) * rr
		var ay: float = world_gen.sample_height(center.x + ax, center.z + az) - cy
		_spawn_ruin_arch(root, Vector3(ax, ay, az), atan2(-ax, -az), 1.12)

	_spawn_viaduct_pier(root, Vector3(0.0, 9.2, 0.0), 0.65)
	_spawn_lantern_shrine(root, Vector3(5.6, 0.0, 4.8), -0.5, 0.96, true)
	_spawn_crystal_cluster(root, Vector3(-5.4, 0.0, -4.2), 1.18, 1.8, _mat_crystal_cyan, true, 2.2)
	_spawn_cliff_rock(root, Vector3(-9.2, 0.0, 6.4), 0, 0.4, 1.45)
	_spawn_cliff_rock(root, Vector3(10.0, 0.0, -6.0), 2, 1.9, 1.3)

	_add_fog_volume(
		root,
		Vector3(0.0, 2.8, 0.0),
		Vector3(radius * 1.9, 9.0, radius * 1.9),
		0.050,
		COL_FOG_CYAN,
		COL_FOG_CYAN_EM
	)


# ---------------------------------------------------------------------------
# 4. Boss 1 Crown Altar (Aether Colossus)
# ---------------------------------------------------------------------------

func _build_boss_crown_altar(world_gen: WorldGen) -> void:
	_boss_altar_pos = world_gen.get_boss_altar_pos(Contracts.BiomeId.HOLLOWS)
	var ay: float = world_gen.sample_height(_boss_altar_pos.x, _boss_altar_pos.z)
	_boss_altar_pos.y = ay

	var altar := Node3D.new()
	altar.name = "BossAltar_AetherColossus"
	altar.position = _boss_altar_pos
	altar.add_to_group(Contracts.GRP_INTERACT)
	altar.set_meta("boss_id", "aether_colossus")
	altar.set_meta("boss_key", "colossus_heartstone")
	altar.set_meta("summon_item", "aether_shard")
	altar.set_meta("summon_count", 3)
	altar.set_meta("biome_id", Contracts.BiomeId.HOLLOWS)
	altar.set_meta("display_name", "Crown Altar — Aether Colossus")
	add_child(altar)
	_boss_altar_node = altar

	# Grand T_CrownAltarDais.glb centerpiece (top deck near +0.56, foundation skirt down to -8.05).
	var dais: Node3D = _instantiate_glb(GLB_CROWN_ALTAR_DAIS)
	if dais != null:
		dais.name = "CrownAltarDais"
		dais.position = Vector3(0.0, 0.25, 0.0)
		_apply_terraced_materials(dais, _mat_trim, _mat_floor)
		altar.add_child(dais)

	# Walkable dais collider matching T_CrownAltarDais bounds (radius ~8.2, top +0.81).
	var dais_body := StaticBody3D.new()
	dais_body.name = "DaisCollision"
	var dais_col := CollisionShape3D.new()
	var dais_cyl := CylinderShape3D.new()
	dais_cyl.radius = 8.1
	dais_cyl.height = 8.4
	dais_col.shape = dais_cyl
	dais_col.position = Vector3(0.0, -3.4, 0.0)
	dais_body.add_child(dais_col)
	altar.add_child(dais_body)

	# Central glowing Aether Crown spire floating gently above the dais crest.
	var crown_pedestal := MeshInstance3D.new()
	crown_pedestal.name = "CrownPedestal"
	var ped_cyl := CylinderMesh.new()
	ped_cyl.top_radius = 1.05
	ped_cyl.bottom_radius = 1.55
	ped_cyl.height = 1.35
	ped_cyl.radial_segments = 8
	crown_pedestal.mesh = ped_cyl
	crown_pedestal.position = Vector3(0.0, 1.38, 0.0)
	crown_pedestal.material_override = _mat_trim
	altar.add_child(crown_pedestal)

	var crown_gem := MeshInstance3D.new()
	crown_gem.name = "AetherCrownRelic"
	var gem_mesh := PrismMesh.new()
	gem_mesh.size = Vector3(1.55, 2.35, 1.25)
	crown_gem.mesh = gem_mesh
	crown_gem.position = Vector3(0.0, 3.45, 0.0)
	var altar_cry_mat: ShaderMaterial = BiomeMaterials.make_crystal_material(COL_AETHER_CYAN, 2.15)
	altar_cry_mat.set_shader_parameter("base_blend_h", 0.0)
	crown_gem.material_override = altar_cry_mat
	crown_gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	altar.add_child(crown_gem)

	# Dual cyan/amber altar lights + diagonal sunlit golden-aqua god-ray shaft framing the dais.
	_add_omni_light(altar, Vector3(0.0, 4.4, 0.0), COL_AETHER_CYAN, 3.4, 34.0, 10, true, "AltarCoreLight")
	_add_omni_light(altar, Vector3(0.0, 10.5, 0.0), COL_LANTERN_AMBER, 1.6, 36.0, 8, false, "AltarAmberWash")
	_add_canopy_shaft(altar, Vector3(-14.0, 32.0, 14.0), COL_SUNLIT_GOLD.lerp(COL_AETHER_CYAN, 0.42), 8.2, 66.0, 34.0, 9, "CrownAltarCanopyShaft", Vector3(0.0, 2.0, 0.0))

	# 2 flanking amber flame braziers at the south approach facing spawn.
	for side: float in [-1.0, 1.0]:
		_spawn_brazier(altar, Vector3(side * 6.8, 0.0, 9.6), 1.12, 1.18, 9, true, side * 0.7 + 1.1)

	# 6 surrounding arena monolith pillars with cyan inlays (ring radius 22.5 m keeps combat space clear!).
	var pillar_radius: float = 22.5
	for i: int in range(6):
		var ang: float = float(i) * (TAU / 6.0) + PI / 6.0
		var px: float = cos(ang) * pillar_radius
		var pz: float = sin(ang) * pillar_radius
		var py: float = world_gen.sample_height(_boss_altar_pos.x + px, _boss_altar_pos.z + pz) - ay
		var pillar := Node3D.new()
		pillar.name = "ArenaPillar_%d" % i
		pillar.position = Vector3(px, py, pz)
		pillar.rotation.y = atan2(-px, -pz)
		altar.add_child(pillar)

		var col_mesh := MeshInstance3D.new()
		col_mesh.mesh = _build_monolith_mesh(11.4, 1.48, 0.92)
		col_mesh.material_override = _mat_wall
		pillar.add_child(col_mesh)

		var band := MeshInstance3D.new()
		var band_cyl := BoxMesh.new()
		band_cyl.size = Vector3(0.42, 6.4, 0.22)
		band.mesh = band_cyl
		band.position = Vector3(0.0, 5.2, 0.76)
		band.material_override = _mat_crystal_cyan
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pillar.add_child(band)

		var p_body := StaticBody3D.new()
		var p_cs := CollisionShape3D.new()
		var p_box := BoxShape3D.new()
		p_box.size = Vector3(2.8, 11.4, 2.2)
		p_cs.shape = p_box
		p_cs.position = Vector3(0.0, 5.5, 0.0)
		p_body.add_child(p_cs)
		pillar.add_child(p_body)

		_spawn_crystal_cluster(pillar, Vector3(2.1, 0.0, 1.2), 0.85, ang, _mat_crystal_aqua, (i % 2 == 0), 1.9)
		_spawn_fern_clump(pillar, Vector3(-1.8, 0.0, 1.4), 1.25 + float(i % 2) * 0.28, ang)
		if i % 2 == 0:
			_spawn_breach_root(altar, Vector3(px * 1.08, py, pz * 1.08), atan2(-px, -pz) + 0.4, 1.15 + float(i % 4) * 0.14)
		else:
			var arch_node: Node3D = _spawn_ruin_arch(altar, Vector3(px * 1.12, py, pz * 1.12), atan2(-px, -pz), 1.28)
			_spawn_vine_drape(arch_node, Vector3(0.0, 8.2, 0.4), 1.42, ang)

	# Arena mist halo encircling the Crown Altar dais.
	_add_fog_volume(
		altar,
		Vector3(0.0, 3.6, 0.0),
		Vector3(64.0, 12.0, 64.0),
		0.056,
		COL_FOG_CYAN,
		_scale_color(COL_FOG_CYAN_EM, 1.45)
	)

	# Outer mossy broken column guardians flanking the Crown Altar (radius 27.5 m keeps combat space clear).
	for bc_i: int in range(3):
		var bc_ang: float = -PI * 0.65 + float(bc_i) * (TAU / 3.0)
		var bcx: float = cos(bc_ang) * 27.5
		var bcz: float = sin(bc_ang) * 27.5
		var bcy: float = world_gen.sample_height(_boss_altar_pos.x + bcx, _boss_altar_pos.z + bcz) - ay
		_spawn_broken_column(altar, Vector3(bcx, bcy, bcz), bc_ang * 1.3, 1.24 + float(bc_i % 2) * 0.22, 0.07 if (bc_i % 2 == 0) else -0.06)
		_spawn_fern_clump(altar, Vector3(bcx * 0.94, bcy, bcz * 0.94), 1.35, bc_ang)


# ---------------------------------------------------------------------------
# 5. North Road Sightline Beacons & Starter Ruin Loot Chests
# ---------------------------------------------------------------------------

func _build_north_road_markers(world_gen: WorldGen) -> void:
	var start: Vector3 = _sanctuary_pos
	var finish: Vector3 = _boss_altar_pos
	var markers_root := Node3D.new()
	markers_root.name = "BossRoadBeacons"
	add_child(markers_root)

	var dir: Vector2 = Vector2(finish.x - start.x, finish.z - start.z)
	if dir.length_squared() < 1.0:
		return
	var dir_n: Vector2 = dir.normalized()
	var side_n: Vector2 = Vector2(-dir_n.y, dir_n.x)
	var road_yaw: float = atan2(dir_n.x, dir_n.y)

	# 1. Grand overgrown 3-arch forest dungeon colonnade spanning the Boss 1 approach (t = 0.22).
	var p_col: Vector2 = Vector2(lerpf(start.x, finish.x, 0.22), lerpf(start.z, finish.z, 0.22))
	var y_col: float = world_gen.sample_height(p_col.x, p_col.y)
	var gate_col: Node3D = _spawn_colonnade_3arch(markers_root, Vector3(p_col.x, y_col, p_col.y), road_yaw, 1.18)
	_spawn_vine_drape(gate_col, Vector3(-5.2, 9.6, 0.5), 1.42, 0.4)
	_spawn_vine_drape(gate_col, Vector3(5.2, 9.6, -0.5), 1.38, 2.2)

	# 2. Giant mossy living root bridge crossing with flanking broken columns (t = 0.44).
	var p_root: Vector2 = Vector2(lerpf(start.x, finish.x, 0.44), lerpf(start.z, finish.z, 0.44))
	var y_root: float = world_gen.sample_height(p_root.x, p_root.y)
	_spawn_bridge_root(markers_root, Vector3(p_root.x, y_root + 0.15, p_root.y), road_yaw, 1.35)
	for side_sign: float in [-1.0, 1.0]:
		var rx: float = p_root.x + side_n.x * side_sign * 6.4
		var rz: float = p_root.y + side_n.y * side_sign * 6.4
		var ry: float = world_gen.sample_height(rx, rz)
		_spawn_broken_column(markers_root, Vector3(rx, ry, rz), road_yaw + side_sign * 0.7, 1.08, side_sign * 0.06)
		_spawn_fern_clump(markers_root, Vector3(rx - side_n.x * side_sign * 1.4, ry, rz - side_n.y * side_sign * 1.4), 1.32, road_yaw)

	# 3. Ancient moss-draped stone footbridge span & broken column sentinel pair (t = 0.66).
	var p_br: Vector2 = Vector2(lerpf(start.x, finish.x, 0.66), lerpf(start.z, finish.z, 0.66))
	var y_br: float = world_gen.sample_height(p_br.x, p_br.y)
	_spawn_footbridge_span(markers_root, Vector3(p_br.x, y_br + 0.25, p_br.y), road_yaw, 1.25)
	for side_sign: float in [-1.0, 1.0]:
		var bx: float = p_br.x + side_n.x * side_sign * 6.0
		var bz: float = p_br.y + side_n.y * side_sign * 6.0
		var by: float = world_gen.sample_height(bx, bz)
		_spawn_broken_column(markers_root, Vector3(bx, by, bz), road_yaw - side_sign * 0.5, 1.15, -side_sign * 0.05)

	for t: float in [0.30, 0.56, 0.79]:
		var px: float = lerpf(start.x, finish.x, t)
		var pz: float = lerpf(start.z, finish.z, t)
		var side: Vector2 = side_n * 7.2
		var lx: float = px + side.x
		var lz: float = pz + side.y
		var ly: float = world_gen.sample_height(lx, lz)
		_spawn_crystal_cluster(markers_root, Vector3(lx, ly, lz), 0.62, t * 5.0, _mat_crystal_aqua, true, 1.65)


func _build_starter_chests(world_gen: WorldGen, by_id: Dictionary) -> void:
	var chests_root := Node3D.new()
	chests_root.name = "StarterLootChests"
	add_child(chests_root)

	var chest_specs: Array[Dictionary] = [
		{
			"uid": "hollows_starter_waystation_chest",
			"poi_id": "hollows_waystation_south",
			"offset": Vector3(2.8, 0.0, -3.4),
			"yaw": -0.6,
			"loot": {"aether_shard": 1, "resin": 4, "flint": 3},
		},
		{
			"uid": "hollows_crystal_grotto_chest",
			"poi_id": "hollows_crystal_grove_west",
			"offset": Vector3(3.6, 0.0, 2.8),
			"yaw": -2.2,
			"loot": {"aether_shard": 1, "stone": 6},
		},
		{
			"uid": "hollows_viaduct_chest",
			"poi_id": "hollows_viaduct_ruins",
			"offset": Vector3(-4.2, 0.0, -3.6),
			"yaw": 0.9,
			"loot": {"aether_shard": 2, "resin": 3},
		},
		{
			"uid": "hollows_colossal_ruins_chest",
			"poi_id": "hollows_colossal_ruins",
			"offset": Vector3(2.4, 0.0, -4.6),
			"yaw": 0.3,
			"loot": {"aether_shard": 2, "wood": 5},
		},
	]

	var chest_script: GDScript = null
	if ResourceLoader.exists(CHEST_SCRIPT_PATH):
		chest_script = load(CHEST_SCRIPT_PATH) as GDScript

	for spec: Dictionary in chest_specs:
		var poi_id: String = String(spec["poi_id"])
		if not by_id.has(poi_id):
			continue
		var entry: Dictionary = by_id[poi_id] as Dictionary
		var base_pos: Vector3 = entry.get("pos", Vector3.ZERO) as Vector3
		var off: Vector3 = spec["offset"] as Vector3
		var wx: float = base_pos.x + off.x
		var wz: float = base_pos.z + off.z
		var wy: float = world_gen.sample_height(wx, wz)

		if chest_script != null and chest_script.can_instantiate():
			var chest: ChestContainer = chest_script.new() as ChestContainer
			chest.name = "Chest_%s" % String(spec["uid"])
			chest.position = Vector3(wx, wy, wz)
			chest.rotation.y = float(spec["yaw"])
			chest.setup(String(spec["uid"]), 1, true)
			chest.set_meta("poi_id", poi_id)
			chest.set_meta("is_starter_loot", true)
			# Replace untextured white GLB defaults with calm Slime-Style wood + bronze finish.
			_apply_chest_materials(chest)
			var loot: Dictionary = spec["loot"] as Dictionary
			for item_id: Variant in loot.keys():
				chest.try_deposit(1, String(item_id), int(loot[item_id]))
			chests_root.add_child(chest)
			_count_chests += 1


# ---------------------------------------------------------------------------
# Prop spawners (GLBs + volumetric fire + FogVolume + LightBudgetManager)
# ---------------------------------------------------------------------------

func _spawn_lantern_shrine(
	parent: Node3D,
	local_pos: Vector3,
	yaw: float,
	scale_f: float,
	with_light: bool
) -> Node3D:
	var holder := Node3D.new()
	holder.name = "LanternShrine"
	holder.position = local_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_LANTERN_SHRINE)
	if glb != null:
		glb.scale = Vector3.ONE * scale_f
		_apply_terraced_materials(glb, _mat_trim, _mat_roof)
		holder.add_child(glb)

	# Glowing amber lantern core inside the stone firebox window.
	var core := MeshInstance3D.new()
	core.name = "LanternCore"
	var core_box := CylinderMesh.new()
	core_box.top_radius = 0.42 * scale_f
	core_box.bottom_radius = 0.42 * scale_f
	core_box.height = 0.72 * scale_f
	core_box.radial_segments = 8
	core.mesh = core_box
	core.position = Vector3(0.0, 3.05 * scale_f, 0.0)
	core.material_override = _mat_crystal_amber
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(core)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.8, 5.8, 2.8) * scale_f
	cs.shape = box
	cs.position = Vector3(0.0, 2.8 * scale_f, 0.0)
	body.add_child(cs)
	holder.add_child(body)

	if with_light:
		_add_omni_light(holder, Vector3(0.0, 3.25 * scale_f, 0.0), COL_LANTERN_AMBER, 2.9, 26.0, 6, true, "ShrineLanternLight")

	return holder


func _spawn_ruin_arch(parent: Node3D, local_pos: Vector3, yaw: float, scale_f: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "RuinArch"
	holder.position = local_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_RUIN_ARCH)
	if glb != null:
		glb.scale = Vector3.ONE * scale_f
		_apply_terraced_materials(glb, _mat_wall, _mat_trim)
		holder.add_child(glb)

	# Side-only leg colliders keep the central archway completely walkable.
	var body := StaticBody3D.new()
	for side: float in [-1.0, 1.0]:
		var cs := CollisionShape3D.new()
		var leg := BoxShape3D.new()
		leg.size = Vector3(1.55, 7.6, 2.2) * scale_f
		cs.shape = leg
		cs.position = Vector3(side * 2.75 * scale_f, 3.2 * scale_f, 0.0)
		body.add_child(cs)
	holder.add_child(body)

	_count_ruin_arches += 1
	return holder


func _spawn_colonnade_3arch(parent: Node3D, local_pos: Vector3, yaw: float, scale_f: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Colonnade3Arch"
	holder.position = local_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_COLONNADE_3ARCH)
	if glb != null:
		glb.scale = Vector3.ONE * scale_f
		_apply_terraced_materials(glb, _mat_wall, _mat_trim)
		holder.add_child(glb)

	# Four narrow pier colliders keep all three arch openings completely walkable.
	var body := StaticBody3D.new()
	for px: float in [-8.3, -2.9, 2.9, 8.3]:
		var cs := CollisionShape3D.new()
		var pier := BoxShape3D.new()
		pier.size = Vector3(1.5, 9.2, 2.3) * scale_f
		cs.shape = pier
		cs.position = Vector3(px * scale_f, 4.0 * scale_f, 0.0)
		body.add_child(cs)
	holder.add_child(body)

	_count_ruin_arches += 1
	return holder


func _spawn_broken_column(parent: Node3D, local_pos: Vector3, yaw: float, scale_f: float, tilt_z: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "BrokenColumn"
	holder.position = local_pos + Vector3(0.0, -0.25, 0.0)
	holder.rotation = Vector3(0.0, yaw, tilt_z)
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_BROKEN_COLUMN)
	if glb != null:
		glb.scale = Vector3.ONE * scale_f
		_apply_terraced_materials(glb, _mat_wall, _mat_trim)
		holder.add_child(glb)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.92 * scale_f
	cyl.height = 5.4 * scale_f
	cs.shape = cyl
	cs.position = Vector3(0.0, 2.4 * scale_f, 0.0)
	body.add_child(cs)
	holder.add_child(body)
	return holder


func _spawn_footbridge_span(parent: Node3D, local_pos: Vector3, yaw: float, scale_f: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "FootbridgeSpan"
	holder.position = local_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_FOOTBRIDGE_SPAN)
	if glb != null:
		glb.scale = Vector3.ONE * scale_f
		_apply_terraced_materials(glb, _mat_wall, _mat_floor)
		holder.add_child(glb)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var deck := BoxShape3D.new()
	deck.size = Vector3(5.2, 0.9, 10.2) * scale_f
	cs.shape = deck
	cs.position = Vector3(0.0, -0.35 * scale_f, 0.0)
	body.add_child(cs)
	holder.add_child(body)

	_count_viaduct_segments += 1
	return holder


func _spawn_bridge_root(parent: Node3D, local_pos: Vector3, yaw: float, scale_f: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "GiantRootBridge"
	holder.position = local_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_BRIDGE_ROOT)
	if glb != null:
		glb.scale = Vector3.ONE * scale_f
		_apply_override_recursive(glb, _mat_wood)
		holder.add_child(glb)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var deck := BoxShape3D.new()
	deck.size = Vector3(4.2, 0.85, 11.0) * scale_f
	cs.shape = deck
	cs.position = Vector3(0.0, -0.15 * scale_f, 0.0)
	body.add_child(cs)
	holder.add_child(body)
	return holder


func _spawn_viaduct_hub(parent: Node3D, local_pos: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.name = "ViaductHub"
	holder.position = local_pos
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_VIADUCT_HUB)
	if glb != null:
		_apply_terraced_materials(glb, _mat_wall, _mat_floor)
		holder.add_child(glb)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var deck := BoxShape3D.new()
	deck.size = Vector3(13.4, 1.6, 13.4)
	cs.shape = deck
	cs.position = Vector3(0.0, -0.6, 0.0)
	body.add_child(cs)
	holder.add_child(body)

	_count_viaduct_segments += 1
	return holder


func _spawn_viaduct_bay(parent: Node3D, local_pos: Vector3, yaw: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "ViaductBay"
	holder.position = local_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_VIADUCT_BAY)
	if glb != null:
		_apply_terraced_materials(glb, _mat_wall, _mat_floor)
		holder.add_child(glb)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var deck := BoxShape3D.new()
	deck.size = Vector3(6.4, 1.4, 10.2)
	cs.shape = deck
	cs.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(cs)
	holder.add_child(body)

	_count_viaduct_segments += 1
	return holder


func _spawn_viaduct_pier(parent: Node3D, local_pos: Vector3, yaw: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "ViaductPier"
	holder.position = local_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_VIADUCT_PIER)
	if glb != null:
		_apply_terraced_materials(glb, _mat_wall, _mat_trim)
		holder.add_child(glb)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var pier := BoxShape3D.new()
	pier.size = Vector3(7.4, 12.1, 3.4)
	cs.shape = pier
	cs.position = Vector3(0.0, -6.05, 0.0)
	body.add_child(cs)
	holder.add_child(body)

	_count_viaduct_segments += 1
	return holder


func _spawn_crystal_cluster(
	parent: Node3D,
	local_pos: Vector3,
	scale_f: float,
	yaw: float,
	cry_mat: ShaderMaterial,
	with_light: bool,
	light_energy: float
) -> Node3D:
	var holder := Node3D.new()
	holder.name = "CrystalCluster"
	holder.position = local_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_CRYSTAL_CLUSTER)
	if glb != null:
		glb.scale = Vector3.ONE * scale_f
		_apply_crystal_cluster_materials(glb, cry_mat, _mat_rock)
		holder.add_child(glb)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.4 * scale_f
	cyl.height = 4.6 * scale_f
	cs.shape = cyl
	cs.position = Vector3(0.0, 2.2 * scale_f, 0.0)
	body.add_child(cs)
	holder.add_child(body)

	if with_light and light_energy > 0.0:
		_add_omni_light(holder, Vector3(0.0, 2.6 * scale_f, 0.0), COL_AETHER_CYAN, light_energy, 18.0 + scale_f * 6.0, 5, false, "CrystalLight")

	_count_crystal_clusters += 1
	return holder


func _spawn_cliff_rock(parent: Node3D, local_pos: Vector3, size_idx: int, yaw: float, scale_f: float) -> Node3D:
	var path: String = GLB_CLIFF_L if (size_idx % 3 == 0) else (GLB_CLIFF_M if (size_idx % 3 == 1) else GLB_CLIFF_S)
	var holder := Node3D.new()
	holder.name = "CliffRock"
	holder.position = local_pos + Vector3(0.0, 0.12, 0.0)
	holder.rotation.y = yaw
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(path)
	if glb != null:
		glb.scale = Vector3.ONE * scale_f
		_apply_override_recursive(glb, _mat_rock)
		holder.add_child(glb)

	return holder


func _spawn_brazier(
	parent: Node3D,
	local_pos: Vector3,
	scale_f: float,
	fire_size: float,
	priority: int,
	wants_shadow: bool,
	fire_seed: float
) -> Node3D:
	var holder := Node3D.new()
	holder.name = "BrazierAltar"
	holder.position = local_pos
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_BRAZIER_ALTAR)
	if glb != null:
		glb.scale = Vector3.ONE * scale_f
		_apply_brazier_materials(glb)
		holder.add_child(glb)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.95 * scale_f
	cyl.height = 1.55 * scale_f
	cs.shape = cyl
	cs.position = Vector3(0.0, 0.78 * scale_f, 0.0)
	body.add_child(cs)
	holder.add_child(body)

	var flame_origin := Vector3(0.0, 1.38 * scale_f, 0.0)
	if _mat_coals != null and _coal_mesh != null:
		var coals := MeshInstance3D.new()
		coals.name = "BrazierCoals"
		coals.mesh = _coal_mesh
		coals.position = flame_origin + Vector3(0.0, -0.10 * scale_f, 0.0)
		coals.scale = Vector3.ONE * (fire_size * 0.92)
		coals.material_override = _mat_coals
		coals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(coals)

	if _fire_shader != null and _fire_mesh != null:
		var fmat := ShaderMaterial.new()
		fmat.shader = _fire_shader
		fmat.next_pass = null
		fmat.set_shader_parameter("fire_seed", fire_seed)
		fmat.set_shader_parameter("speed", 1.0)
		fmat.set_shader_parameter("intensity", 1.05)
		fmat.set_shader_parameter("tongues", 6)

		var flame := MeshInstance3D.new()
		flame.name = "VolumetricFlame"
		flame.mesh = _fire_mesh
		flame.position = flame_origin
		flame.scale = Vector3.ONE * fire_size
		flame.material_override = fmat
		flame.extra_cull_margin = 1.6
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		holder.add_child(flame)
		_count_fires += 1

	_add_omni_light(
		holder,
		flame_origin + Vector3(0.0, 1.35 * fire_size, 0.0),
		COL_FIRE_LIGHT,
		3.6 if wants_shadow else 2.6,
		30.0 if wants_shadow else 24.0,
		priority,
		wants_shadow,
		"BrazierLight"
	)

	return holder


func _add_omni_light(
	parent: Node3D,
	local_pos: Vector3,
	color: Color,
	energy: float,
	omni_range: float,
	priority: int,
	wants_shadow: bool,
	node_name: String
) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = node_name
	light.position = local_pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = omni_range
	light.omni_attenuation = 1.15
	light.light_volumetric_fog_energy = 1.6
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	parent.add_child(light)

	_registered_lights.append(light)
	if _light_mgr != null and _light_mgr.has_method("register_light"):
		_light_mgr.call("register_light", light, priority, wants_shadow)

	return light


func _add_canopy_shaft(
	parent: Node3D,
	local_pos: Vector3,
	color: Color,
	energy: float = 7.5,
	spot_range: float = 55.0,
	spot_angle: float = 30.0,
	priority: int = 8,
	node_name: String = "CanopyShaft",
	aim_target: Variant = null
) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.name = node_name
	s.position = local_pos
	if aim_target is Vector3:
		var dir: Vector3 = (aim_target as Vector3) - local_pos
		if dir.length_squared() > 0.01:
			var up_ref: Vector3 = Vector3.FORWARD if absf(dir.normalized().y) > 0.98 else Vector3.UP
			s.basis = Basis.looking_at(dir.normalized(), up_ref)
		else:
			s.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	else:
		s.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	s.light_color = color
	s.light_energy = energy
	s.light_volumetric_fog_energy = 6.5
	s.spot_range = spot_range
	s.spot_angle = spot_angle
	s.spot_attenuation = 0.85
	s.shadow_enabled = false
	s.distance_fade_enabled = true
	s.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	s.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	parent.add_child(s)

	_registered_lights.append(s)
	if _light_mgr != null and _light_mgr.has_method("register_light"):
		_light_mgr.call("register_light", s, priority, false)

	return s


func _spawn_breach_root(parent: Node3D, local_pos: Vector3, yaw: float, scale_f: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "OvergrownBreachRoot"
	holder.position = local_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var glb: Node3D = _instantiate_glb(GLB_BREACH_ROOT)
	if glb != null:
		glb.scale = Vector3.ONE * scale_f
		glb.position = Vector3(-1.8 * scale_f, -0.35 * scale_f, -3.4 * scale_f)
		var stack: Array[Node] = [glb]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			for ch: Node in cur.get_children():
				stack.append(ch)
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				var is_leaf: bool = String(mi.name).to_lower().find("leaf") >= 0 or String(mi.name).to_lower().find("leaves") >= 0
				mi.material_override = _mat_root_leaf if is_leaf else _mat_wood
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_leaf else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		holder.add_child(glb)
	return holder


func _spawn_vine_drape(parent: Node3D, local_pos: Vector3, scale_f: float, yaw: float) -> void:
	if parent == null:
		return
	var glb: Node3D = _instantiate_glb(GLB_VINE_HANG)
	if glb == null:
		return
	glb.name = "RuinVineDrape"
	glb.position = local_pos
	glb.rotation.y = yaw
	glb.scale = Vector3.ONE * scale_f
	var stack: Array[Node] = [glb]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch: Node in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mi.material_override = _mat_root_leaf
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glb)


func _spawn_fern_clump(parent: Node3D, local_pos: Vector3, scale_f: float, yaw: float) -> void:
	if parent == null:
		return
	var glb: Node3D = _instantiate_glb(GLB_FERN_BED)
	if glb == null:
		return
	glb.name = "RuinFernClump"
	glb.position = local_pos
	glb.rotation.y = yaw
	glb.scale = Vector3.ONE * scale_f
	var stack: Array[Node] = [glb]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch: Node in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mi.material_override = _mat_fern
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glb)


func _add_fog_volume(
	parent: Node3D,
	local_pos: Vector3,
	size: Vector3,
	density: float,
	albedo: Color,
	emission: Color
) -> FogVolume:
	_count_fog_volumes += 1
	if _env_node != null and _env_node.has_method("add_fog_volume"):
		return _env_node.call("add_fog_volume", parent, local_pos, size, density, albedo, emission) as FogVolume

	var fv := FogVolume.new()
	fv.name = "MistBank"
	fv.position = local_pos
	fv.size = size
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID

	var fmat := FogMaterial.new()
	fmat.density = density
	fmat.albedo = albedo
	fmat.emission = emission
	fmat.edge_fade = 0.45
	fmat.height_falloff = 0.35
	fv.material = fmat

	parent.add_child(fv)
	return fv


# ---------------------------------------------------------------------------
# GLB loading & Slime-Style material assignment (zero StandardMaterial3D)
# ---------------------------------------------------------------------------

func _instantiate_glb(path: String) -> Node3D:
	if not _glb_cache.has(path):
		if not ResourceLoader.exists(path):
			push_warning("PoiHollows: missing GLB %s" % path)
			return null
		_glb_cache[path] = load(path) as PackedScene
	var packed: PackedScene = _glb_cache[path] as PackedScene
	if packed == null:
		return null
	var inst: Node = packed.instantiate()
	return inst as Node3D


func _apply_terraced_materials(node: Node, primary: ShaderMaterial, secondary: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var use_sec: bool = String(mi.name).to_lower().contains("roof")
		var mat: ShaderMaterial = secondary if use_sec else primary
		mi.material_override = mat
		_clear_surface_std_mats(mi, mat)
	for child: Node in node.get_children():
		_apply_terraced_materials(child, primary, secondary)


func _apply_crystal_cluster_materials(node: Node, cry_mat: ShaderMaterial, rock_mat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var lower_name: String = String(mi.name).to_lower()
		var chosen: ShaderMaterial = cry_mat if lower_name.contains("crystal") else rock_mat
		mi.material_override = chosen
		_clear_surface_std_mats(mi, chosen)
		if chosen == cry_mat:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		_apply_crystal_cluster_materials(child, cry_mat, rock_mat)


func _apply_brazier_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var chosen: ShaderMaterial = _mat_bronze if String(mi.name).to_lower().contains("bronze") else _mat_trim
		mi.material_override = chosen
		_clear_surface_std_mats(mi, chosen)
	for child: Node in node.get_children():
		_apply_brazier_materials(child)


func _apply_chest_materials(node: Node) -> void:
	if node is MeshInstance3D and String(node.name) != "ContactShadow":
		var mi: MeshInstance3D = node as MeshInstance3D
		var lower_name: String = String(mi.name).to_lower()
		var chosen: ShaderMaterial = _mat_bronze if lower_name.contains("metal") else _mat_wood
		mi.material_override = null
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(s, chosen)
		else:
			mi.material_override = chosen
	for child: Node in node.get_children():
		_apply_chest_materials(child)


func _apply_override_recursive(node: Node, mat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.material_override = mat
		_clear_surface_std_mats(mi, mat)
	for child: Node in node.get_children():
		_apply_override_recursive(child, mat)


func _clear_surface_std_mats(mi: MeshInstance3D, replacement: ShaderMaterial) -> void:
	if mi.mesh == null:
		return
	for s: int in range(mi.mesh.get_surface_count()):
		var cur: Material = mi.get_surface_override_material(s)
		if cur == null:
			cur = mi.mesh.surface_get_material(s)
		if cur is StandardMaterial3D or (cur != null and cur.next_pass != null):
			mi.set_surface_override_material(s, replacement)


# ---------------------------------------------------------------------------
# Procedural geometry builders (monoliths, volumetric fire volume, coal bed)
# ---------------------------------------------------------------------------

func _build_monolith_mesh(height: float, half_w: float, half_d: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Slight battered taper up to a chamfered storybook obelisk peak.
	var base_y: float = -1.2
	var shoulder_y: float = height * 0.86
	var top_y: float = height
	var b_pts: Array[Vector3] = _chamfer_rect_ring(base_y, half_w * 1.12, half_d * 1.12, 0.28)
	var m_pts: Array[Vector3] = _chamfer_rect_ring(shoulder_y, half_w * 0.84, half_d * 0.82, 0.22)
	var t_pts: Array[Vector3] = _chamfer_rect_ring(top_y, half_w * 0.36, half_d * 0.32, 0.12)
	var n_sides: int = b_pts.size()

	for i: int in range(n_sides):
		var j: int = (i + 1) % n_sides
		_push_quad(st, b_pts[i], b_pts[j], m_pts[j], m_pts[i])
		_push_quad(st, m_pts[i], m_pts[j], t_pts[j], t_pts[i])

	var top_center := Vector3(0.0, top_y + 0.18, 0.0)
	for i: int in range(n_sides):
		var jj: int = (i + 1) % n_sides
		st.add_vertex(t_pts[i])
		st.add_vertex(t_pts[jj])
		st.add_vertex(top_center)

	st.generate_normals()
	return st.commit()


func _chamfer_rect_ring(y: float, hw: float, hd: float, ch: float) -> Array[Vector3]:
	return [
		Vector3(-hw + ch, y, hd),
		Vector3(hw - ch, y, hd),
		Vector3(hw, y, hd - ch),
		Vector3(hw, y, -hd + ch),
		Vector3(hw - ch, y, -hd),
		Vector3(-hw + ch, y, -hd),
		Vector3(-hw, y, -hd + ch),
		Vector3(-hw, y, hd - ch),
	]


func _push_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


func _build_fire_volume_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Outward-wound bounding box (UV2.x = 1.0) so cull_front renders the back shell for raymarching.
	var x0: float = -FIRE_BOX_WIDE
	var x1: float = FIRE_BOX_WIDE
	var y0: float = FIRE_BOX_MIN_Y
	var y1: float = FIRE_BOX_MAX_Y
	var z0: float = -FIRE_BOX_WIDE
	var z1: float = FIRE_BOX_WIDE

	var faces: Array[Array] = [
		[Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)], # +Z
		[Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0)], # -Z
		[Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1)], # +X
		[Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0)], # -X
		[Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0)], # +Y
		[Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1)], # -Y
	]
	for face: Array in faces:
		var a: Vector3 = face[0] as Vector3
		var b: Vector3 = face[1] as Vector3
		var c: Vector3 = face[2] as Vector3
		var d: Vector3 = face[3] as Vector3
		_push_uv2_tri(st, a, Vector2(0, 0), b, Vector2(1, 0), c, Vector2(1, 1), Vector2(1.0, 0.0))
		_push_uv2_tri(st, a, Vector2(0, 0), c, Vector2(1, 1), d, Vector2(0, 1), Vector2(1.0, 0.0))

	# Rising spark quads (UV2.x = 4.0, UV2.y = seed), CW in XY so cull_front displays them.
	for i: int in range(FIRE_SPARK_COUNT):
		var seed_v: float = float(i) / float(FIRE_SPARK_COUNT)
		var uv2 := Vector2(4.0, seed_v)
		var v0 := Vector3(-1.0, -1.0, 0.0)
		var v1 := Vector3(1.0, -1.0, 0.0)
		var v2 := Vector3(1.0, 1.0, 0.0)
		var v3 := Vector3(-1.0, 1.0, 0.0)
		_push_uv2_tri(st, v0, Vector2(0, 0), v2, Vector2(1, 1), v1, Vector2(1, 0), uv2)
		_push_uv2_tri(st, v0, Vector2(0, 0), v3, Vector2(0, 1), v2, Vector2(1, 1), uv2)

	st.generate_normals()
	return st.commit()


func _build_coal_bed_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4109

	for i: int in range(7):
		var ang: float = float(i) * (TAU / 6.0)
		var dist: float = 0.0 if i == 0 else rng.randf_range(0.24, 0.44)
		var center := Vector3(cos(ang) * dist, rng.randf_range(-0.02, 0.06), sin(ang) * dist)
		var r_xz: float = rng.randf_range(0.20, 0.30)
		var h: float = rng.randf_range(0.14, 0.24)
		var lump_seed: float = rng.randf()
		var base: Array[Vector3] = []
		var top: Array[Vector3] = []
		for k: int in range(5):
			var ka: float = float(k) * (TAU / 5.0) + lump_seed * 1.4
			base.append(center + Vector3(cos(ka) * r_xz, -0.06, sin(ka) * r_xz))
			top.append(center + Vector3(cos(ka) * r_xz * 0.62, h, sin(ka) * r_xz * 0.62))
		var peak := center + Vector3(0.0, h + 0.06, 0.0)
		for k: int in range(5):
			var kk: int = (k + 1) % 5
			_push_uv2_tri(st, base[k], Vector2(0, 0.1), base[kk], Vector2(1, 0.1), top[kk], Vector2(1, 0.75), Vector2(lump_seed, 0.0))
			_push_uv2_tri(st, base[k], Vector2(0, 0.1), top[kk], Vector2(1, 0.75), top[k], Vector2(0, 0.75), Vector2(lump_seed, 0.0))
			_push_uv2_tri(st, top[k], Vector2(0.2, 0.8), top[kk], Vector2(0.8, 0.8), peak, Vector2(0.5, 1.0), Vector2(lump_seed, 0.0))

	st.generate_normals()
	return st.commit()


func _push_uv2_tri(
	st: SurfaceTool,
	a: Vector3, ua: Vector2,
	b: Vector3, ub: Vector2,
	c: Vector3, uc: Vector2,
	uv2: Vector2
) -> void:
	st.set_uv(ua)
	st.set_uv2(uv2)
	st.add_vertex(a)
	st.set_uv(ub)
	st.set_uv2(uv2)
	st.add_vertex(b)
	st.set_uv(uc)
	st.set_uv2(uv2)
	st.add_vertex(c)


# ---------------------------------------------------------------------------
# Helpers & audit
# ---------------------------------------------------------------------------

func _find_boss_spec(canon_key: String) -> Dictionary:
	for spec: Dictionary in BOSS_TROPHY_SPECS:
		if String(spec["boss_key"]) == canon_key:
			return spec
	return BOSS_TROPHY_SPECS[0] as Dictionary


func _scale_color(c: Color, mult: float) -> Color:
	return Color(c.r * mult, c.g * mult, c.b * mult, 1.0)


func _count_standard_materials_recursive(node: Node) -> int:
	var hits: int = 0
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.material_override is StandardMaterial3D:
			hits += 1
		elif mi.material_override == null and mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var m: Material = mi.get_surface_override_material(s)
				if m == null:
					m = mi.mesh.surface_get_material(s)
				if m is StandardMaterial3D:
					hits += 1
	for child: Node in node.get_children():
		hits += _count_standard_materials_recursive(child)
	return hits
