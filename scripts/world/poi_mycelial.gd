class_name PoiMycelial
extends Node3D

## Builds all Biome 1 (MYCELIAL — Mycelial Depths) landmarks, bioluminescent
## light pools, caustic lakes, aether-silver fungal mines, hanging root bridges,
## overlook shrines, and the Boss 2 Spore Altar.
##
## Strictly Abyss Venture Slime Style:
##   - e_stone.gdshader (masonry arches, altar dais, ring pillars, shrine piers)
##   - e_fungus.gdshader (sculpted giant mushroom stalks/gills/caps, root bridges)
##   - e_water.gdshader (depth-aware caustic lake surfaces at WATER_LEVEL_MYCELIAL)
##   - SlimeMat (triplanar map_mode=2 rocks, metallic aether_silver ore hints)
##   - f1_crystal_cartoon.gdshader with base_blend_h = 0.0 (guide beacons & core)
##   - arena_foliage_plant / arena_foliage_leaf for glow_shroom, vine_hang, reeds, lily_pad
## Zero StandardMaterial3D, zero black outlines, zero DirectionalLight3D.

const _OreVeinScript := preload("res://scripts/world/ore_vein.gd")

const BIOME_ID: int = Contracts.BiomeId.MYCELIAL
const BOSS_ID: String = "mycelia_sovereign"
const SUMMON_ITEM: String = "spore_crown"
const SUMMON_COUNT: int = 3

const SHADER_E_STONE: String = "res://shaders/e_stone.gdshader"
const TEX_NOISE: String = "res://assets/textures/floor1/f1_shared_noise.png"
const TEX_MOSS: String = "res://assets/textures/floor1/nb3_moss_albedo.png"
const TEX_E_WALL: String = "res://assets/textures/stratum_e/e_wall_albedo.png"
const TEX_E_WALL_N: String = "res://assets/textures/stratum_e/e_wall_normal.png"
const TEX_E_LOOSE: String = "res://assets/textures/stratum_e/e_loose_stone.png"

const GLB_E_ROCK_LA: String = "res://assets/models/arena/centre/AC_E_RockL_A.glb"
const GLB_E_ROCK_LB: String = "res://assets/models/arena/centre/AC_E_RockL_B.glb"
const GLB_E_ROCK_MA: String = "res://assets/models/arena/centre/AC_E_RockM_A.glb"
const GLB_E_ROCK_MB: String = "res://assets/models/arena/centre/AC_E_RockM_B.glb"
const GLB_E_ROCK_S: String = "res://assets/models/arena/centre/AC_E_RockS.glb"
const GLB_CLIFF_L: String = "res://assets/models/arena/terraced/T_CliffRock_L.glb"
const GLB_RUIN_ARCH: String = "res://assets/models/arena/terraced/T_RuinArch.glb"
const GLB_CROWN_DAIS: String = "res://assets/models/arena/terraced/T_CrownAltarDais.glb"
const GLB_CRYSTAL: String = "res://assets/models/arena/terraced/T_CrystalCluster.glb"
const GLB_LANTERN_SHRINE: String = "res://assets/models/arena/terraced/T_LanternShrine.glb"
const GLB_SILVER_CHUNK: String = "res://assets/models/v3/e_aether_silver_ore_chunk_pickup/e_aether_silver_ore_chunk_pickup.glb"

const GLB_GLOW_SHROOM: String = "res://assets/models/arena/foliage/glow_shroom.glb"
const GLB_VINE_HANG: String = "res://assets/models/arena/foliage/vine_hang.glb"
const GLB_LILY_PAD: String = "res://assets/models/arena/foliage/lily_pad.glb"
const GLB_REEDS: String = "res://assets/models/arena/foliage/reeds.glb"
const GLB_FERN_BED: String = "res://assets/models/arena/foliage/fern_bed.glb"
const GLB_FLOWER_CARPET: String = "res://assets/models/arena/foliage/flower_carpet.glb"

const COLOR_JADE_LIGHT: Color = Color(0.28, 0.96, 0.72, 1.0)
const COLOR_ROSE_LIGHT: Color = Color(1.0, 0.48, 0.72, 1.0)
const COLOR_AMBER_LIGHT: Color = Color(1.0, 0.70, 0.34, 1.0)
const COLOR_AQUA_BEACON: Color = Color(0.32, 0.92, 1.0, 1.0)
const COLOR_MIST_JADE: Color = Color(0.22, 0.62, 0.54, 1.0)
const COLOR_MIST_JADE_EM: Color = Color(0.03, 0.14, 0.11, 1.0)
const COLOR_MIST_ROSE_EM: Color = Color(0.11, 0.04, 0.08, 1.0)

const FUNGUS_LIGHT_COLORS: Dictionary = {
	"jade": COLOR_JADE_LIGHT,
	"rose": COLOR_ROSE_LIGHT,
	"amber": COLOR_AMBER_LIGHT,
}


## Interactable Boss 2 Spore Altar node added to Contracts.GRP_INTERACT.
class SporeAltarInteractable extends StaticBody3D:
	signal boss_summoned(boss_id: String, altar_pos: Vector3, summoner: Node)

	var boss_id: String = "mycelia_sovereign"
	var summon_item: String = "spore_crown"
	var summon_count: int = 3
	var display_name: String = "Spore Altar"
	var is_active: bool = false

	var _core_mesh: MeshInstance3D = null
	var _core_base_y: float = 1.95
	var _pulse_time: float = 0.0

	func _init() -> void:
		collision_layer = 1
		collision_mask = 0
		add_to_group(Contracts.GRP_INTERACT)
		set_meta("boss_id", boss_id)
		set_meta("summon_item", summon_item)
		set_meta("summon_count", summon_count)
		set_meta("display_name", display_name)

	func _ready() -> void:
		if not is_in_group(Contracts.GRP_INTERACT):
			add_to_group(Contracts.GRP_INTERACT)
		set_process(_core_mesh != null)

	func _process(delta: float) -> void:
		if _core_mesh == null or not is_instance_valid(_core_mesh):
			return
		_pulse_time += delta
		var speed: float = 2.6 if is_active else 1.2
		_core_mesh.position.y = _core_base_y + sin(_pulse_time * speed) * 0.16
		_core_mesh.rotate_y(delta * (0.85 if is_active else 0.35))

	func set_core_visual(mesh_node: MeshInstance3D, base_y: float) -> void:
		_core_mesh = mesh_node
		_core_base_y = base_y
		set_process(_core_mesh != null)

	func get_interact_prompt() -> String:
		return "[E] Offer %d× Spore Crown — Awaken Mycelia Sovereign" % summon_count

	func interact(player: Node = null) -> Dictionary:
		var has_items: bool = false
		var consumed: bool = false
		if player != null and is_instance_valid(player):
			var inv: Node = _resolve_inventory(player)
			if inv != null and inv.has_method("get_count") and inv.has_method("remove_item"):
				var owned: int = int(inv.call("get_count", summon_item))
				if owned >= summon_count:
					has_items = true
					consumed = bool(inv.call("remove_item", summon_item, summon_count))
			elif player.has_method("consume_item"):
				consumed = bool(player.call("consume_item", summon_item, summon_count))
				has_items = consumed
			else:
				return {
					"ok": false,
					"boss_id": boss_id,
					"summon_item": summon_item,
					"summon_count": summon_count,
					"reason": "no_inventory",
				}
		else:
			return {
				"ok": false,
				"boss_id": boss_id,
				"summon_item": summon_item,
				"summon_count": summon_count,
				"reason": "missing_items",
			}

		if not has_items or not consumed:
			return {
				"ok": false,
				"boss_id": boss_id,
				"summon_item": summon_item,
				"summon_count": summon_count,
				"reason": "insufficient_%s" % summon_item,
			}

		is_active = true
		var pos: Vector3 = global_position if is_inside_tree() else position
		boss_summoned.emit(boss_id, pos, player)
		return {
			"ok": true,
			"boss_id": boss_id,
			"summon_item": summon_item,
			"summon_count": summon_count,
			"altar_pos": pos,
		}

	func _resolve_inventory(player: Node) -> Node:
		if player.has_method("get_inventory"):
			var got: Variant = player.call("get_inventory")
			if got is Node:
				return got as Node
		var child_inv: Node = player.get_node_or_null("Inventory")
		if child_inv != null:
			return child_inv
		return null


var _world_gen: WorldGen = null
var _light_mgr: Node = null
var _env_node: Node = null
var _built_root: Node3D = null
var _boss_altar_node: Node3D = null
var _registered_lights: Array[Light3D] = []
var _stats: Dictionary = {}

# Per-instance material and mesh caches (shared across landmarks for low draw state).
var _mat_stone_masonry: ShaderMaterial = null
var _mat_stone_trim: ShaderMaterial = null
var _mat_rock: ShaderMaterial = null
var _mat_water: ShaderMaterial = null
var _mat_silver_metal: ShaderMaterial = null
var _mat_crystal_aqua: ShaderMaterial = null
var _mat_crystal_jade: ShaderMaterial = null
var _mat_crystal_rose: ShaderMaterial = null
var _mat_crystal_amber: ShaderMaterial = null
var _mat_foliage_shroom_jade: ShaderMaterial = null
var _mat_foliage_shroom_rose: ShaderMaterial = null
var _mat_foliage_ivy: ShaderMaterial = null
var _mat_foliage_water: ShaderMaterial = null
var _mat_foliage_lily: ShaderMaterial = null
var _mat_foliage_plant: ShaderMaterial = null
var _mat_foliage_crimson: ShaderMaterial = null
var _fungus_mats: Dictionary = {}
var _scene_cache: Dictionary = {}
var _tex_cache: Dictionary = {}
var _stone_shader: Shader = null


func _ready() -> void:
	name = "PoiMycelial"


func _exit_tree() -> void:
	_unregister_all_lights()


func build(world_gen: WorldGen, light_mgr: Node = null, env_node: Node = null) -> void:
	_clear_previous()
	_world_gen = world_gen
	_light_mgr = light_mgr
	_env_node = env_node

	if world_gen == null:
		push_warning("PoiMycelial.build called with null WorldGen")
		return

	_init_materials()

	_built_root = Node3D.new()
	_built_root.name = "MycelialLandmarks"
	add_child(_built_root)

	_stats = {
		"biome_id": BIOME_ID,
		"poi_count": 0,
		"giant_mushrooms": 0,
		"mushroom_plazas": 0,
		"caustic_lakes": 0,
		"stepping_stones": 0,
		"silver_mines": 0,
		"silver_veins": 0,
		"root_bridges": 0,
		"overlook_shrines": 0,
		"fog_volumes": 0,
		"lights_total": 0,
		"lights_registered": 0,
		"has_boss_altar": false,
		"boss_altar_pos": Vector3.ZERO,
		"boss_id": BOSS_ID,
		"summon_item": SUMMON_ITEM,
		"summon_count": SUMMON_COUNT,
	}

	var anchors: Array[Dictionary] = world_gen.get_poi_anchors(BIOME_ID)
	var seed_base: int = world_gen.get_seed() + 20200
	for i: int in range(anchors.size()):
		var anchor: Dictionary = anchors[i]
		var poi_id: String = str(anchor.get("id", "mycelial_poi_%d" % i))
		var poi_kind: String = str(anchor.get("kind", "mushroom_plaza"))
		var pos: Vector3 = anchor.get("pos", Vector3.ZERO) as Vector3
		var radius: float = float(anchor.get("radius", 20.0))

		var rng := RandomNumberGenerator.new()
		rng.seed = seed_base + i * 977 + poi_id.hash()

		var poi_node := Node3D.new()
		poi_node.name = "POI_%s" % poi_id
		poi_node.position = pos
		_built_root.add_child(poi_node)

		match poi_kind:
			"waystation":
				_build_entry_plaza(poi_node, pos, radius, rng)
			"caustic_lake":
				_build_caustic_lake(poi_node, pos, radius, rng)
			"silver_mine":
				_build_silver_mine(poi_node, poi_id, pos, radius, rng)
			"crystal_grove":
				_build_spore_grove_plaza(poi_node, pos, radius, rng)
			"brazier_bridge":
				_build_root_bridge_overlook(poi_node, pos, radius, rng)
			_:
				_build_spore_grove_plaza(poi_node, pos, radius, rng)

		_stats["poi_count"] = int(_stats["poi_count"]) + 1

	var altar_pos: Vector3 = world_gen.get_boss_altar_pos(BIOME_ID)
	var altar_r: float = world_gen.get_boss_altar_radius(BIOME_ID)
	var altar_rng := RandomNumberGenerator.new()
	altar_rng.seed = seed_base + 77777
	_build_boss_spore_altar(altar_pos, altar_r, altar_rng)


func get_boss_altar_node() -> Node3D:
	return _boss_altar_node


func get_stats() -> Dictionary:
	return _stats.duplicate()


func _clear_previous() -> void:
	_unregister_all_lights()
	_boss_altar_node = null
	if _built_root != null and is_instance_valid(_built_root):
		remove_child(_built_root)
		_built_root.free()
	_built_root = null
	_stats.clear()


func _unregister_all_lights() -> void:
	if _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("unregister_light"):
		for l: Light3D in _registered_lights:
			if l != null and is_instance_valid(l):
				_light_mgr.call("unregister_light", l)
	_registered_lights.clear()


# =============================================================================
# Materials (100% Abyss Venture Slime Style — zero StandardMaterial3D)
# =============================================================================

func _init_materials() -> void:
	if _mat_stone_masonry != null:
		return

	_mat_stone_masonry = _make_e_stone_material(1.0, 0.0, 3.8, 0.88)
	_mat_stone_trim = _make_e_stone_material(0.0, 0.58, 3.4, 0.72)
	_mat_rock = BiomeMaterials.make_rock_material(BIOME_ID)
	_mat_water = BiomeMaterials.make_water_material(BIOME_ID)
	_mat_water.set_shader_parameter("bed_depth", 0.95)
	_mat_water.set_shader_parameter("absorb", 1.85)
	_mat_water.set_shader_parameter("clarity", 0.58)
	_mat_water.set_shader_parameter("glow", 1.32)
	_mat_water.set_shader_parameter("foam_width", 0.14)
	_mat_water.set_shader_parameter("foam_amount", 0.48)
	_mat_water.set_shader_parameter("edge_glow", 0.72)
	_mat_water.set_shader_parameter("lamp_glint", 0.75)

	_mat_silver_metal = SlimeMat.make_cel({
		"preset": "metal",
		"base_color": Color(0.76, 0.92, 0.96, 1.0),
		"gloss": 0.78,
		"self_glow": 0.30,
		"rim_color": Color(0.46, 0.96, 1.0, 1.0),
		"rim_intensity": 0.36,
		"edge_strength": 0.44,
	})

	_mat_crystal_aqua = _make_crystal_mat(Color(0.30, 0.94, 1.0, 1.0), 1.65)
	_mat_crystal_jade = _make_crystal_mat(Color(0.32, 0.98, 0.74, 1.0), 1.55)
	_mat_crystal_rose = _make_crystal_mat(Color(1.0, 0.48, 0.74, 1.0), 1.50)
	_mat_crystal_amber = _make_crystal_mat(Color(1.0, 0.72, 0.36, 1.0), 1.40)

	_mat_foliage_shroom_jade = BiomeMaterials.make_foliage_plant_material(BIOME_ID)
	_mat_foliage_shroom_jade.set_shader_parameter("col_deep", Color("1a4a4e"))
	_mat_foliage_shroom_jade.set_shader_parameter("col_mid", Color("308c8e"))
	_mat_foliage_shroom_jade.set_shader_parameter("col_light", Color("64dcd6"))
	_mat_foliage_shroom_jade.set_shader_parameter("accent_a", Color("2898a4"))
	_mat_foliage_shroom_jade.set_shader_parameter("accent_b", Color("4ef6f0"))
	_mat_foliage_shroom_jade.set_shader_parameter("core_col", Color("8ed2ca"))
	_mat_foliage_shroom_jade.set_shader_parameter("glow_col", Color("42faf2"))
	_mat_foliage_shroom_jade.set_shader_parameter("glow_strength", 1.25)
	_mat_foliage_shroom_jade.set_shader_parameter("self_glow", 0.28)
	_mat_foliage_shroom_jade.set_shader_parameter("far_end", 115.0)
	_mat_foliage_shroom_jade.set_shader_parameter("wind", 0.035)
	_mat_foliage_shroom_jade.set_shader_parameter("bend", 0.20)

	_mat_foliage_shroom_rose = BiomeMaterials.make_foliage_plant_material(BIOME_ID)
	_mat_foliage_shroom_rose.set_shader_parameter("col_deep", Color("481e46"))
	_mat_foliage_shroom_rose.set_shader_parameter("col_mid", Color("96368a"))
	_mat_foliage_shroom_rose.set_shader_parameter("col_light", Color("ef88f2"))
	_mat_foliage_shroom_rose.set_shader_parameter("accent_a", Color("c844d8"))
	_mat_foliage_shroom_rose.set_shader_parameter("accent_b", Color("ff8ef2"))
	_mat_foliage_shroom_rose.set_shader_parameter("core_col", Color("e4b4ea"))
	_mat_foliage_shroom_rose.set_shader_parameter("glow_col", Color("e866ff"))
	_mat_foliage_shroom_rose.set_shader_parameter("glow_strength", 1.22)
	_mat_foliage_shroom_rose.set_shader_parameter("self_glow", 0.28)
	_mat_foliage_shroom_rose.set_shader_parameter("far_end", 115.0)
	_mat_foliage_shroom_rose.set_shader_parameter("wind", 0.035)
	_mat_foliage_shroom_rose.set_shader_parameter("bend", 0.20)

	_mat_foliage_ivy = BiomeMaterials.make_foliage_leaf_material(BIOME_ID)
	_mat_foliage_ivy.set_shader_parameter("col_deep", Color("165058"))
	_mat_foliage_ivy.set_shader_parameter("col_mid", Color("2c8c8a"))
	_mat_foliage_ivy.set_shader_parameter("col_light", Color("66e8d4"))
	_mat_foliage_ivy.set_shader_parameter("wood_col", Color("344442"))
	_mat_foliage_ivy.set_shader_parameter("self_glow", 0.20)
	_mat_foliage_ivy.set_shader_parameter("wind", 0.11)
	_mat_foliage_ivy.set_shader_parameter("bend", 0.18)
	_mat_foliage_ivy.set_shader_parameter("far_end", 145.0)

	_mat_foliage_water = BiomeMaterials.make_foliage_plant_material(BIOME_ID)
	_mat_foliage_water.set_shader_parameter("glow_strength", 0.0)
	_mat_foliage_water.set_shader_parameter("col_deep", Color("16464e"))
	_mat_foliage_water.set_shader_parameter("col_mid", Color("287a76"))
	_mat_foliage_water.set_shader_parameter("col_light", Color("62c4a8"))
	_mat_foliage_water.set_shader_parameter("accent_a", Color("6ce6ec"))
	_mat_foliage_water.set_shader_parameter("accent_b", Color("b88cf6"))
	_mat_foliage_water.set_shader_parameter("far_end", 110.0)

	_mat_foliage_lily = BiomeMaterials.make_foliage_plant_material(BIOME_ID)
	_mat_foliage_lily.set_shader_parameter("glow_strength", 0.24)
	_mat_foliage_lily.set_shader_parameter("glow_col", Color("42faf2"))
	_mat_foliage_lily.set_shader_parameter("col_deep", Color("164c54"))
	_mat_foliage_lily.set_shader_parameter("col_mid", Color("2a847e"))
	_mat_foliage_lily.set_shader_parameter("col_light", Color("66cca8"))
	_mat_foliage_lily.set_shader_parameter("far_end", 105.0)

	_mat_foliage_plant = BiomeMaterials.make_foliage_plant_material(BIOME_ID)
	_mat_foliage_plant.set_shader_parameter("glow_strength", 0.22)
	_mat_foliage_plant.set_shader_parameter("far_end", 105.0)

	_mat_foliage_crimson = BiomeMaterials.make_foliage_plant_material(BIOME_ID)
	_mat_foliage_crimson.set_shader_parameter("col_deep", Color("521420"))
	_mat_foliage_crimson.set_shader_parameter("col_mid", Color("a8283e"))
	_mat_foliage_crimson.set_shader_parameter("col_light", Color("ff6670"))
	_mat_foliage_crimson.set_shader_parameter("accent_a", Color("e64254"))
	_mat_foliage_crimson.set_shader_parameter("accent_b", Color("ff8a70"))
	_mat_foliage_crimson.set_shader_parameter("core_col", Color("d8646a"))
	_mat_foliage_crimson.set_shader_parameter("glow_col", Color("ff5a6c"))
	_mat_foliage_crimson.set_shader_parameter("glow_strength", 0.65)
	_mat_foliage_crimson.set_shader_parameter("self_glow", 0.24)
	_mat_foliage_crimson.set_shader_parameter("far_end", 115.0)

	for sp: String in ["jade", "rose", "amber"]:
		var parts: Array[ShaderMaterial] = []
		for p: int in range(4):
			var fm: ShaderMaterial = BiomeMaterials.make_fungus_material(sp, p)
			fm.set_shader_parameter("near_fade", 0.0 if p == 0 else 1.8)
			fm.set_shader_parameter("gain", 0.80)
			fm.set_shader_parameter("hemi_gain", 0.36)
			if p == 2:
				fm.set_shader_parameter("glow", 3.6)
				if sp == "jade":
					fm.set_shader_parameter("glow_rim", Color(0.45, 1.0, 0.88, 0.55))
				elif sp == "rose":
					fm.set_shader_parameter("glow_rim", Color(1.0, 0.65, 0.82, 0.55))
				else:
					fm.set_shader_parameter("glow_rim", Color(1.0, 0.86, 0.52, 0.50))
			elif p == 3:
				fm.set_shader_parameter("glow", 2.6)
			parts.append(fm)
		_fungus_mats[sp] = parts


func _make_e_stone_material(snap: float, plain: float, tile: float, moss_amt: float) -> ShaderMaterial:
	if _stone_shader == null:
		_stone_shader = load(SHADER_E_STONE) as Shader
	var m := ShaderMaterial.new()
	m.shader = _stone_shader
	m.next_pass = null
	m.set_shader_parameter("wall_tex", _load_tex(TEX_E_WALL))
	m.set_shader_parameter("wall_n", _load_tex(TEX_E_WALL_N))
	m.set_shader_parameter("moss_tex", _load_tex(TEX_MOSS))
	m.set_shader_parameter("noise_tex", _load_tex(TEX_NOISE))
	m.set_shader_parameter("snap", snap)
	m.set_shader_parameter("plain", plain)
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("moss_amount", moss_amt)
	m.set_shader_parameter("top_y", 999.0)
	# Counter e_stone's indoor vault darkening above y = 7.4 m so open-world arches stay luminous.
	m.set_shader_parameter("tint", Color(1.42, 1.48, 1.44, 1.0))
	m.set_shader_parameter("saturation", 0.68)
	m.set_shader_parameter("hemi_gain", 0.48)
	m.set_shader_parameter("normal_depth", 0.85)
	return m


func _make_crystal_mat(color: Color, energy: float) -> ShaderMaterial:
	var mat: ShaderMaterial = BiomeMaterials.make_crystal_material(color, energy)
	# Enforce zero mossy base blend for standalone crystal beacons and altar cores.
	mat.set_shader_parameter("base_blend_h", 0.0)
	mat.next_pass = null
	return mat


# =============================================================================
# 1. Entry Waystation & Giant Mushroom Plaza
# =============================================================================

func _build_entry_plaza(root: Node3D, world_pos: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	_stats["mushroom_plazas"] = int(_stats["mushroom_plazas"]) + 1
	var altar_pos: Vector3 = _world_gen.get_boss_altar_pos(BIOME_ID)
	var to_boss: Vector3 = altar_pos - world_pos
	to_boss.y = 0.0
	var yaw: float = atan2(to_boss.x, to_boss.z) if to_boss.length_squared() > 0.01 else 0.0

	# Framing stone arch pointing along the entry corridor toward Boss 2.
	var arch_local := Vector3(0.0, 0.0, 0.0)
	_spawn_ruin_arch(root, arch_local, yaw, 1.28)

	# Flanking lantern shrines lighting the threshold.
	for side: float in [-1.0, 1.0]:
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var lp: Vector3 = right * (side * 8.4)
		var lwy: float = _ground_dy(world_pos, lp.x, lp.z)
		_spawn_lantern_shrine(root, Vector3(lp.x, lwy, lp.z), yaw + side * 0.25, "jade" if side < 0.0 else "rose")
		_stats["overlook_shrines"] = int(_stats["overlook_shrines"]) + 1

	# Giant glowing mushroom canopy encircling the plaza.
	var species_ring: Array[String] = ["jade", "rose", "amber", "jade"]
	for i: int in range(species_ring.size()):
		var ang: float = yaw + float(i) * (TAU / float(species_ring.size())) + 0.55
		var dist: float = radius * rng.randf_range(0.68, 0.88)
		var lx: float = cos(ang) * dist
		var lz: float = sin(ang) * dist
		var ly: float = _ground_dy(world_pos, lx, lz)
		var sp: String = species_ring[i]
		var height: float = rng.randf_range(12.0, 18.5)
		var cap_r: float = height * rng.randf_range(0.36, 0.44)
		var shroom: Node3D = _spawn_giant_mushroom(root, Vector3(lx, ly - 0.35, lz), height, cap_r, sp, rng)
		_add_omni_light(
			shroom,
			Vector3(0.0, height * 0.72, 0.0),
			FUNGUS_LIGHT_COLORS[sp] as Color,
			1.55,
			22.0,
			2,
			false
		)

	# Low boulder curbs, hanging vines, and ground glow_shroom clusters.
	_scatter_rocks_ring(root, world_pos, radius * 0.78, radius * 0.96, 8, rng, 1.3, 2.3)
	_scatter_glow_shrooms(root, world_pos, 4.5, radius * 0.74, 16, rng)
	_add_fog_bank(root, Vector3(0.0, 1.8, 0.0), Vector3(radius * 1.9, 4.2, radius * 1.9), 0.028, COLOR_MIST_JADE, COLOR_MIST_JADE_EM)


# =============================================================================
# 2. Giant Glowing Mushroom Plaza (Crystal Grove)
# =============================================================================

func _build_spore_grove_plaza(root: Node3D, world_pos: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	_stats["mushroom_plazas"] = int(_stats["mushroom_plazas"]) + 1

	# Central bioluminescent crystal sanctuary ring.
	var center_crys: Node3D = _spawn_crystal_cluster(root, Vector3(0.0, -0.25, 0.0), 1.45, rng.randf_range(0.0, TAU), "jade")
	_add_omni_light(center_crys, Vector3(0.0, 4.2, 0.0), COLOR_JADE_LIGHT, 2.0, 26.0, 3, false)

	for i: int in range(3):
		var a: float = float(i) * (TAU / 3.0) + rng.randf_range(-0.2, 0.2)
		var d: float = rng.randf_range(5.2, 7.6)
		var lx: float = cos(a) * d
		var lz: float = sin(a) * d
		var ly: float = _ground_dy(world_pos, lx, lz)
		_spawn_crystal_cluster(root, Vector3(lx, ly - 0.22, lz), rng.randf_range(0.85, 1.15), a + 1.1, "rose" if i == 1 else "aqua")

	# Cathedral ring of 5 towering giant mushrooms (jade, rose, amber).
	var palette: Array[String] = ["jade", "rose", "amber", "jade", "rose"]
	for i: int in range(palette.size()):
		var ang: float = float(i) * (TAU / float(palette.size())) + rng.randf_range(-0.18, 0.18)
		var dist: float = radius * rng.randf_range(0.62, 0.88)
		var lx: float = cos(ang) * dist
		var lz: float = sin(ang) * dist
		var ly: float = _ground_dy(world_pos, lx, lz)
		var sp: String = palette[i]
		var h: float = rng.randf_range(14.5, 22.5)
		var cap_r: float = h * rng.randf_range(0.36, 0.45)
		var shroom: Node3D = _spawn_giant_mushroom(root, Vector3(lx, ly - 0.4, lz), h, cap_r, sp, rng)
		if i < 3:
			_add_omni_light(
				shroom,
				Vector3(0.0, h * 0.72, 0.0),
				FUNGUS_LIGHT_COLORS[sp] as Color,
				1.65,
				24.0,
				2,
				false
			)

	_scatter_rocks_ring(root, world_pos, radius * 0.72, radius * 1.02, 10, rng, 1.4, 2.8)
	_scatter_glow_shrooms(root, world_pos, 3.8, radius * 0.85, 24, rng)
	_add_fog_bank(root, Vector3(0.0, 2.2, 0.0), Vector3(radius * 2.1, 5.2, radius * 2.1), 0.036, COLOR_MIST_JADE, COLOR_MIST_ROSE_EM)


# =============================================================================
# 3. Sunken Caustic Lakes (e_water + stepping stones + glow_shroom + jade mist)
# =============================================================================

func _build_caustic_lake(root: Node3D, world_pos: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	_stats["caustic_lakes"] = int(_stats["caustic_lakes"]) + 1
	var water_y: float = _world_gen.get_water_level(BIOME_ID)
	var local_water_y: float = water_y - world_pos.y
	var disc_r: float = radius + 16.0

	var water_mesh: ArrayMesh = _build_lake_water_mesh(world_pos, water_y, disc_r, 36, 10)
	var water_mi := MeshInstance3D.new()
	water_mi.name = "CausticLakeSurface"
	water_mi.mesh = water_mesh
	water_mi.position = Vector3(0.0, local_water_y, 0.0)
	water_mi.material_override = _mat_water
	water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(water_mi)

	# Arcing chain of mossy stepping stones across the lake so players traverse dry-footed.
	var start_ang: float = rng.randf_range(0.0, TAU)
	var p_start := Vector2(cos(start_ang), sin(start_ang)) * (radius * 0.82)
	var p_end := -p_start
	var perp := Vector2(-p_start.y, p_start.x).normalized()
	var stone_count: int = 11
	for i: int in range(stone_count):
		var t: float = float(i) / float(stone_count - 1)
		var arc: float = sin(t * PI) * (radius * 0.16)
		var xz: Vector2 = p_start.lerp(p_end, t) + perp * arc
		var top_y_local: float = local_water_y + 0.30 + sin(t * PI * 2.0) * 0.08
		var scale_xz: float = rng.randf_range(2.35, 3.35)
		_spawn_stepping_stone(root, Vector3(xz.x, top_y_local, xz.y), scale_xz, rng.randf_range(0.0, TAU), i % 2 == 0)
		_stats["stepping_stones"] = int(_stats["stepping_stones"]) + 1
		if i == 2 or i == 5 or i == 8:
			_add_omni_light(
				root,
				Vector3(xz.x, local_water_y + 1.85, xz.y),
				COLOR_JADE_LIGHT if i != 5 else COLOR_AQUA_BEACON,
				1.45,
				22.0,
				2,
				false
			)

	# Shoreline reeds, lily pads, and glow_shroom clusters.
	for i: int in range(28):
		var ang: float = float(i) * (TAU / 28.0) + rng.randf_range(-0.08, 0.08)
		var dist: float = radius * rng.randf_range(0.76, 1.06)
		var lx: float = cos(ang) * dist
		var lz: float = sin(ang) * dist
		var ground_y: float = _world_gen.sample_height(world_pos.x + lx, world_pos.z + lz)
		if ground_y < water_y - 0.15 and ground_y > water_y - 1.8:
			_spawn_foliage_prop(root, GLB_REEDS, Vector3(lx, ground_y - world_pos.y - 0.05, lz), rng.randf_range(1.15, 1.75), rng.randf_range(0.0, TAU), _mat_foliage_water)
		elif ground_y >= water_y - 0.05:
			if i % 5 == 0:
				var c_glb: String = GLB_FLOWER_CARPET if (i % 10 == 0) else GLB_FERN_BED
				_spawn_foliage_prop(root, c_glb, Vector3(lx, ground_y - world_pos.y - 0.03, lz), rng.randf_range(1.15, 1.85), rng.randf_range(0.0, TAU), _mat_foliage_crimson)
			else:
				var sm: ShaderMaterial = _mat_foliage_shroom_jade if (i % 3 != 0) else _mat_foliage_shroom_rose
				_spawn_foliage_prop(root, GLB_GLOW_SHROOM, Vector3(lx, ground_y - world_pos.y - 0.02, lz), rng.randf_range(1.15, 2.05), rng.randf_range(0.0, TAU), sm)

	for i: int in range(18):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = radius * rng.randf_range(0.20, 0.72)
		var lx: float = cos(ang) * dist
		var lz: float = sin(ang) * dist
		if _world_gen.sample_height(world_pos.x + lx, world_pos.z + lz) < water_y - 0.45:
			_spawn_foliage_prop(root, GLB_LILY_PAD, Vector3(lx, local_water_y + 0.04, lz), rng.randf_range(1.35, 2.35), rng.randf_range(0.0, TAU), _mat_foliage_lily)

	# 3 shoreline giant glowing mushrooms arching gracefully over the caustic water + hanging vines.
	var bank_species: Array[String] = ["jade", "rose", "jade"]
	for i: int in range(3):
		var ang: float = start_ang + 0.9 + float(i) * 2.05
		var dist: float = radius * 0.96
		var lx: float = cos(ang) * dist
		var lz: float = sin(ang) * dist
		var ly: float = _ground_dy(world_pos, lx, lz)
		var h: float = rng.randf_range(15.0, 21.0)
		var sp: String = bank_species[i]
		var shroom: Node3D = _spawn_giant_mushroom(root, Vector3(lx, ly - 0.45, lz), h, h * 0.40, sp, rng)
		shroom.rotation.z = rng.randf_range(-0.10, 0.10)
		_spawn_foliage_prop(shroom, GLB_VINE_HANG, Vector3(0.0, h * 0.72, 0.0), rng.randf_range(1.25, 1.85), rng.randf_range(0.0, TAU), _mat_foliage_ivy)

	# Luminous emerald-aqua volumetric canopy shaft illuminating the caustic lake shrine.
	_add_canopy_shaft(root, Vector3(0.0, local_water_y + 34.0, 0.0), COLOR_JADE_LIGHT, 6.8, 55.0, 32.0, 4, "LakeCanopyShaft")

	# Low-lying jade caustic mist hugging the lake surface.
	_add_fog_bank(
		root,
		Vector3(0.0, local_water_y + 1.45, 0.0),
		Vector3(radius * 2.15, 3.8, radius * 2.15),
		0.042,
		COLOR_MIST_JADE,
		COLOR_MIST_JADE_EM
	)


func _build_lake_water_mesh(world_pos: Vector3, water_y: float, max_r: float, radial_segs: int, ring_count: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Precompute vertex grid: ring 0 is center, rings 1..ring_count expand outward.
	var center_depth: float = clampf((water_y - _world_gen.sample_height(world_pos.x, world_pos.z)) / 3.2, 0.0, 1.0)
	var center_alpha: float = smoothstep(0.0, 0.25, center_depth)
	var verts: Array[Vector3] = [Vector3.ZERO]
	var uvs: Array[Vector2] = [Vector2(world_pos.x, world_pos.z)]
	var cols: Array[Color] = [Color(center_depth, 0.0, 0.0, center_alpha)]

	for r_i: int in range(1, ring_count + 1):
		var frac: float = float(r_i) / float(ring_count)
		var r: float = max_r * frac
		for s_i: int in range(radial_segs):
			var ang: float = float(s_i) * (TAU / float(radial_segs))
			var lx: float = cos(ang) * r
			var lz: float = sin(ang) * r
			var h: float = _world_gen.sample_height(world_pos.x + lx, world_pos.z + lz)
			var raw_depth: float = water_y - h
			var norm_depth: float = clampf(raw_depth / 3.2, 0.0, 1.0)
			# Soft shore fade and outer rim fade so dry banks never clip abruptly.
			var edge_fade: float = 1.0 - smoothstep(0.86, 1.0, frac)
			var shore_alpha: float = smoothstep(-0.35, 0.12, raw_depth) * edge_fade
			verts.append(Vector3(lx, 0.0, lz))
			uvs.append(Vector2(world_pos.x + lx, world_pos.z + lz))
			cols.append(Color(norm_depth, 0.0, 0.0, shore_alpha))

	# Center fan (Godot CW winding viewed from +Y up).
	for s_i: int in range(radial_segs):
		var next_s: int = (s_i + 1) % radial_segs
		_emit_tri(st, verts, uvs, cols, Vector3.UP, 0, 1 + s_i, 1 + next_s)

	# Concentric ring quads (CW viewed from +Y up).
	for r_i: int in range(1, ring_count):
		var inner_base: int = 1 + (r_i - 1) * radial_segs
		var outer_base: int = 1 + r_i * radial_segs
		for s_i: int in range(radial_segs):
			var next_s: int = (s_i + 1) % radial_segs
			var i0: int = inner_base + s_i
			var i1: int = inner_base + next_s
			var o0: int = outer_base + s_i
			var o1: int = outer_base + next_s
			_emit_tri(st, verts, uvs, cols, Vector3.UP, i0, o0, o1)
			_emit_tri(st, verts, uvs, cols, Vector3.UP, i0, o1, i1)

	return st.commit()


# =============================================================================
# 4. Aether-Silver Fungal Mines (rock arch + aqua crystal beacons + Tier 2 veins)
# =============================================================================

func _build_silver_mine(root: Node3D, poi_id: String, world_pos: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	_stats["silver_mines"] = int(_stats["silver_mines"]) + 1
	var altar_pos: Vector3 = _world_gen.get_boss_altar_pos(BIOME_ID)
	var face_vec: Vector3 = altar_pos - world_pos
	face_vec.y = 0.0
	var yaw: float = atan2(face_vec.x, face_vec.z) if face_vec.length_squared() > 0.01 else 0.0
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))

	# Framed rock arch mine mouth recessed slightly backward from center.
	var arch_pos: Vector3 = -fwd * 2.5
	_spawn_ruin_arch(root, arch_pos, yaw, 1.38)

	# Heavy rocky mine buttresses and deep backwall framing the alcove.
	var buttress_specs: Array[Dictionary] = [
		{"offset": right * -6.4 - fwd * 2.2, "scale": Vector3(2.1, 2.2, 1.9), "yaw": yaw + 0.35},
		{"offset": right * 6.4 - fwd * 2.2, "scale": Vector3(2.0, 2.3, 1.8), "yaw": yaw - 0.32},
		{"offset": -fwd * 7.8 + right * -2.6, "scale": Vector3(2.4, 2.5, 2.0), "yaw": yaw + 0.15},
		{"offset": -fwd * 7.8 + right * 2.6, "scale": Vector3(2.3, 2.4, 2.0), "yaw": yaw - 0.18},
		{"offset": -fwd * 6.8 + Vector3(0.0, 5.8, 0.0), "scale": Vector3(3.1, 1.4, 2.1), "yaw": yaw},
	]
	for spec: Dictionary in buttress_specs:
		var bp: Vector3 = spec["offset"] as Vector3
		var by: float = _ground_dy(world_pos, bp.x, bp.z) if bp.y < 1.0 else bp.y
		_spawn_rock_prop(root, GLB_CLIFF_L, Vector3(bp.x, by - 0.55, bp.z), spec["scale"] as Vector3, float(spec["yaw"]), true)

	# Decorative shimmering Aether-Silver ore seams embedded in the mine buttress walls.
	for side: float in [-1.0, 1.0]:
		var seam_pos: Vector3 = right * (side * 4.9) - fwd * 1.4 + Vector3(0.0, 1.75, 0.0)
		_spawn_silver_hint_chunk(root, seam_pos, 1.85, rng.randf_range(0.0, TAU))
		_spawn_silver_hint_chunk(root, seam_pos + Vector3(0.0, 1.2, -side * 0.4), 1.35, rng.randf_range(0.0, TAU))

	# Aqua crystal guide beacons leading sightlines straight into the mine entrance.
	var beacon_offsets: Array[Vector3] = [
		right * -4.6 + fwd * 1.4,
		right * 4.6 + fwd * 1.4,
		right * -3.8 + fwd * 9.5,
		right * 3.8 + fwd * 9.5,
	]
	for bi: int in range(beacon_offsets.size()):
		var bo: Vector3 = beacon_offsets[bi]
		var bly: float = _ground_dy(world_pos, bo.x, bo.z)
		var crys: Node3D = _spawn_crystal_cluster(root, Vector3(bo.x, bly - 0.25, bo.z), 1.08 if bi < 2 else 0.78, yaw + float(bi) * 1.1, "aqua")
		if bi < 2:
			_add_omni_light(crys, Vector3(0.0, 3.0, 0.0), COLOR_AQUA_BEACON, 1.85, 22.0, 3, false)

	# Guaranteed mineable Tier 2 aether_silver OreVeins clustered right inside the mine yard.
	var vein_offsets: Array[Vector3] = [
		-fwd * 4.8,
		-fwd * 3.6 + right * -2.8,
		-fwd * 3.6 + right * 2.8,
		fwd * 3.6 + right * 5.2,
	]
	for vi: int in range(vein_offsets.size()):
		var vo: Vector3 = vein_offsets[vi]
		var vly: float = _ground_dy(world_pos, vo.x, vo.z)
		var vein: StaticBody3D = _OreVeinScript.new() as StaticBody3D
		vein.name = "AetherSilverVein_%d" % vi
		vein.position = Vector3(vo.x, vly, vo.z)
		vein.rotation.y = rng.randf_range(0.0, TAU)
		root.add_child(vein)
		var vein_id: String = "poi_%s_aether_silver_%d" % [poi_id, vi]
		vein.call("setup", vein_id, "aether_silver", BIOME_ID, rng.randi(), _light_mgr, vi == 0)
		_stats["silver_veins"] = int(_stats["silver_veins"]) + 1

	# Sentinel giant mushrooms framing the mine exterior.
	for side: float in [-1.0, 1.0]:
		var mp: Vector3 = right * (side * (radius * 0.62)) - fwd * 1.2
		var mly: float = _ground_dy(world_pos, mp.x, mp.z)
		var sp: String = "jade" if side < 0.0 else "amber"
		var h: float = rng.randf_range(13.5, 17.5)
		_spawn_giant_mushroom(root, Vector3(mp.x, mly - 0.4, mp.z), h, h * 0.39, sp, rng)

	_scatter_rocks_ring(root, world_pos, radius * 0.68, radius * 0.98, 9, rng, 1.2, 2.5)
	_scatter_glow_shrooms(root, world_pos, 5.2, radius * 0.80, 14, rng)
	_add_fog_bank(root, -fwd * 2.4 + Vector3(0.0, 1.8, 0.0), Vector3(18.0, 4.4, 16.0), 0.032, Color(0.24, 0.56, 0.62, 1.0), COLOR_MIST_JADE_EM)


# =============================================================================
# 5. Hanging Root Bridges & Overlook Shrines (gliding invitations)
# =============================================================================

func _build_root_bridge_overlook(root: Node3D, world_pos: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	_stats["root_bridges"] = int(_stats["root_bridges"]) + 1
	_stats["overlook_shrines"] = int(_stats["overlook_shrines"]) + 1

	var altar_pos: Vector3 = _world_gen.get_boss_altar_pos(BIOME_ID)
	var dir_v: Vector3 = altar_pos - world_pos
	dir_v.y = 0.0
	var yaw: float = atan2(dir_v.x, dir_v.z) if dir_v.length_squared() > 0.01 else 0.0
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))

	# Elevated twin giant mushroom anchor piers framing the hanging root bridge.
	var p_a: Vector3 = -fwd * 12.0 + right * 0.0
	var p_b: Vector3 = fwd * 12.0 + right * 0.0
	var deck_y_a: float = _ground_dy(world_pos, p_a.x, p_a.z) + 5.2
	var deck_y_b: float = _ground_dy(world_pos, p_b.x, p_b.z) + 5.8

	_spawn_root_bridge(root, Vector3(p_a.x, deck_y_a, p_a.z), Vector3(p_b.x, deck_y_b, p_b.z), 3.6, 1.85, rng)

	# Anchor buttress rocks & giant mushrooms supporting bridge ends.
	for end_idx: int in range(2):
		var ep: Vector3 = p_a if end_idx == 0 else p_b
		var ey: float = _ground_dy(world_pos, ep.x, ep.z)
		var deck_y: float = deck_y_a if end_idx == 0 else deck_y_b
		var pier := _make_pillar_mesh(2.6, deck_y - ey + 1.4, 8)
		var pier_mi := MeshInstance3D.new()
		pier_mi.name = "BridgePier_%d" % end_idx
		pier_mi.mesh = pier
		pier_mi.position = Vector3(ep.x, ey - 0.6, ep.z)
		pier_mi.material_override = _mat_stone_trim
		root.add_child(pier_mi)
		_add_box_collider(root, Vector3(ep.x, (ey + deck_y) * 0.5, ep.z), Vector3(4.2, deck_y - ey + 1.0, 4.2))

		var sp: String = "amber" if end_idx == 0 else "jade"
		var side_off: Vector3 = right * (4.8 if end_idx == 0 else -4.8)
		var sh_pos := Vector3(ep.x + side_off.x, _ground_dy(world_pos, ep.x + side_off.x, ep.z + side_off.z) - 0.4, ep.z + side_off.z)
		var h: float = rng.randf_range(16.0, 21.0)
		var shroom: Node3D = _spawn_giant_mushroom(root, sh_pos, h, h * 0.40, sp, rng)
		_add_omni_light(shroom, Vector3(0.0, h * 0.72, 0.0), FUNGUS_LIGHT_COLORS[sp] as Color, 1.75, 24.0, 2, false)

	# Overlook Shrine crowning the far launch edge inviting gliding across the valley.
	var shrine_pos := Vector3(p_b.x, deck_y_b - 0.05, p_b.z)
	_spawn_lantern_shrine(root, shrine_pos + fwd * 4.2, yaw, "amber")
	_spawn_crystal_cluster(root, shrine_pos - fwd * 1.2 + right * 2.4, 0.72, yaw + 0.5, "amber")
	_spawn_crystal_cluster(root, shrine_pos - fwd * 1.2 - right * 2.4, 0.72, yaw - 0.5, "jade")

	# Secondary shorter root branch leading onto a flanking mushroom overlook terrace.
	var p_c: Vector3 = right * 11.5 - fwd * 2.5
	var deck_y_c: float = _ground_dy(world_pos, p_c.x, p_c.z) + 4.4
	_spawn_root_bridge(root, Vector3(p_a.x, deck_y_a, p_a.z), Vector3(p_c.x, deck_y_c, p_c.z), 2.8, 1.25, rng)
	_stats["root_bridges"] = int(_stats["root_bridges"]) + 1

	_scatter_rocks_ring(root, world_pos, radius * 0.65, radius * 1.05, 8, rng, 1.4, 2.4)
	_scatter_glow_shrooms(root, world_pos, 4.0, radius * 0.85, 16, rng)
	_add_fog_bank(root, Vector3(0.0, 2.5, 0.0), Vector3(radius * 2.2, 4.8, radius * 2.2), 0.030, COLOR_MIST_JADE, COLOR_MIST_JADE_EM)


func _spawn_root_bridge(root: Node3D, start: Vector3, finish: Vector3, width: float, sag: float, rng: RandomNumberGenerator) -> void:
	var bridge := Node3D.new()
	bridge.name = "HangingRootBridge"
	root.add_child(bridge)

	var span_vec: Vector3 = finish - start
	var span_len: float = span_vec.length()
	var segs: int = maxi(8, int(ceil(span_len / 2.2)))
	var side_dir: Vector3 = Vector3(-span_vec.z, 0.0, span_vec.x).normalized()
	if side_dir.length_squared() < 0.01:
		side_dir = Vector3.RIGHT

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var cols: Array[Color] = []
	var ring_pts: int = 4  # top-left, top-right, bottom-right, bottom-left

	var prev_pt: Vector3 = start
	for i: int in range(segs + 1):
		var t: float = float(i) / float(segs)
		var drop: float = -sin(t * PI) * sag
		var wobble: float = sin(t * TAU) * 0.35
		var center: Vector3 = start.lerp(finish, t) + Vector3(0.0, drop, 0.0) + side_dir * wobble
		var w_half: float = width * (0.5 + 0.14 * sin(t * PI * 3.0))
		var thick: float = 0.55 + 0.25 * (1.0 - sin(t * PI))
		var v_u: float = t * (span_len / 4.0)

		verts.append(center - side_dir * w_half + Vector3(0.0, 0.12, 0.0))
		uvs.append(Vector2(0.0, v_u))
		cols.append(Color(0.95, 1.0, 0.0, 1.0))

		verts.append(center + side_dir * w_half + Vector3(0.0, 0.12, 0.0))
		uvs.append(Vector2(1.0, v_u))
		cols.append(Color(0.95, 1.0, 0.0, 1.0))

		verts.append(center + side_dir * (w_half * 0.72) - Vector3(0.0, thick, 0.0))
		uvs.append(Vector2(1.0, v_u))
		cols.append(Color(0.68, 0.15, 0.0, 1.0))

		verts.append(center - side_dir * (w_half * 0.72) - Vector3(0.0, thick, 0.0))
		uvs.append(Vector2(0.0, v_u))
		cols.append(Color(0.68, 0.15, 0.0, 1.0))

		if i > 0:
			var seg_mid: Vector3 = (prev_pt + center) * 0.5 - Vector3(0.0, 0.22, 0.0)
			var seg_dir: Vector3 = center - prev_pt
			var seg_len: float = seg_dir.length()
			var col_body := StaticBody3D.new()
			col_body.collision_layer = 1
			col_body.collision_mask = 0
			col_body.position = seg_mid
			col_body.look_at_from_position(seg_mid, center - Vector3(0.0, 0.22, 0.0), Vector3.UP)
			var shape_node := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(width * 0.96, 0.65, seg_len + 0.35)
			shape_node.shape = box
			col_body.add_child(shape_node)
			bridge.add_child(col_body)

			# Hang vine curtains gracefully beneath the root bridge.
			if i % 2 == 0 and i < segs:
				var vine_side: float = -1.0 if rng.randf() < 0.5 else 1.0
				var vp: Vector3 = center + side_dir * (w_half * 0.75 * vine_side) - Vector3(0.0, thick * 0.5, 0.0)
				var vine_yaw: float = atan2(side_dir.x, side_dir.z) + rng.randf_range(-0.35, 0.35)
				_spawn_foliage_prop(bridge, GLB_VINE_HANG, vp, rng.randf_range(0.95, 1.45), vine_yaw, _mat_foliage_ivy)
		prev_pt = center

	for i: int in range(segs):
		var a: int = i * ring_pts
		var b: int = (i + 1) * ring_pts
		for k: int in range(ring_pts):
			var nk: int = (k + 1) % ring_pts
			var nrm: Vector3 = Vector3.UP if k == 0 else (Vector3.DOWN if k == 2 else (side_dir if k == 1 else -side_dir))
			_emit_tri(st, verts, uvs, cols, nrm, a + k, b + k, b + nk)
			_emit_tri(st, verts, uvs, cols, nrm, a + k, b + nk, a + nk)

	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "RootBridgeMesh"
	mi.mesh = st.commit()
	var bark_mats: Array = _fungus_mats["jade"] as Array
	mi.material_override = bark_mats[0] as ShaderMaterial
	bridge.add_child(mi)


# =============================================================================
# 6. Boss 2 Spore Altar (mycelia_sovereign, 3x spore_crown)
# =============================================================================

func _build_boss_spore_altar(altar_pos: Vector3, arena_r: float, rng: RandomNumberGenerator) -> void:
	var altar_group := Node3D.new()
	altar_group.name = "Boss2_SporeAltar"
	altar_group.position = altar_pos
	_built_root.add_child(altar_group)

	# Stepped stone altar dais (T_CrownAltarDais sits with top at local y = +0.56 m).
	var dais_vis: Node3D = _instantiate_glb(GLB_CROWN_DAIS)
	if dais_vis != null:
		dais_vis.name = "SporeDaisStone"
		_apply_material_recursive(dais_vis, _mat_stone_masonry)
		altar_group.add_child(dais_vis)

	var dais_col := StaticBody3D.new()
	dais_col.name = "SporeDaisCollider"
	dais_col.collision_layer = 1
	dais_col.collision_mask = 0
	var cyl := CylinderShape3D.new()
	cyl.radius = 8.1
	cyl.height = 1.2
	var cs := CollisionShape3D.new()
	cs.shape = cyl
	cs.position = Vector3(0.0, -0.04, 0.0)
	dais_col.add_child(cs)
	altar_group.add_child(dais_col)

	# Interactable Spore Altar center node (Contracts.GRP_INTERACT).
	var interactable := SporeAltarInteractable.new()
	interactable.name = "SporeAltarInteractable"
	interactable.position = Vector3(0.0, 0.56, 0.0)
	altar_group.add_child(interactable)

	var ped_mesh := _make_pillar_mesh(0.95, 1.15, 8)
	var ped_mi := MeshInstance3D.new()
	ped_mi.name = "AltarPedestal"
	ped_mi.mesh = ped_mesh
	ped_mi.material_override = _mat_stone_trim
	interactable.add_child(ped_mi)

	var ped_col := CollisionShape3D.new()
	var ped_cyl := CylinderShape3D.new()
	ped_cyl.radius = 1.1
	ped_cyl.height = 1.35
	ped_col.shape = ped_cyl
	ped_col.position = Vector3(0.0, 0.68, 0.0)
	interactable.add_child(ped_col)

	# Glowing floating jade spore crown crystal atop the pedestal.
	var core_mi := MeshInstance3D.new()
	core_mi.name = "SporeCrownCore"
	var prism := PrismMesh.new()
	prism.size = Vector3(0.92, 1.42, 0.92)
	core_mi.mesh = prism
	core_mi.material_override = _mat_crystal_jade
	core_mi.position = Vector3(0.0, 2.05, 0.0)
	interactable.add_child(core_mi)
	interactable.set_core_visual(core_mi, 2.05)

	# Outer arena stone curb ring + glowing jade/rose crystal inlays at r = arena_r * 0.88.
	var ring_r: float = minf(arena_r * 0.84, 34.0)
	var pillar_count: int = 8
	for i: int in range(pillar_count):
		var ang: float = float(i) * (TAU / float(pillar_count))
		var px: float = cos(ang) * ring_r
		var pz: float = sin(ang) * ring_r
		var py: float = _ground_dy(altar_pos, px, pz)
		var is_jade: bool = (i % 2 == 0)
		var sp: String = "jade" if is_jade else "rose"
		var lcol: Color = COLOR_JADE_LIGHT if is_jade else COLOR_ROSE_LIGHT

		var pillar := Node3D.new()
		pillar.name = "AltarPillar_%d" % i
		pillar.position = Vector3(px, py - 0.3, pz)
		altar_group.add_child(pillar)

		var ph: float = 8.4 if is_jade else 7.2
		var p_mi := MeshInstance3D.new()
		p_mi.mesh = _make_pillar_mesh(1.15, ph, 8)
		p_mi.material_override = _mat_stone_masonry
		pillar.add_child(p_mi)
		_add_box_collider(pillar, Vector3(0.0, ph * 0.5, 0.0), Vector3(2.2, ph, 2.2))

		# Glowing fungal crown cap atop each ring pillar + hanging bioluminescent vines.
		_spawn_giant_mushroom(pillar, Vector3(0.0, ph - 0.3, 0.0), 3.6, 3.3, sp, rng)
		_spawn_foliage_prop(pillar, GLB_VINE_HANG, Vector3(0.0, ph - 0.6, 0.0), rng.randf_range(1.05, 1.55), ang, _mat_foliage_ivy)
		# Base crystal accent facing inward toward the altar dais.
		var inward := Vector3(-cos(ang), 0.0, -sin(ang)) * 1.45
		_spawn_crystal_cluster(pillar, inward + Vector3(0.0, 0.1, 0.0), 0.62, ang + PI, sp)

		# Register hero lights with LightBudgetManager (2 shadows max from altar).
		var wants_sh: bool = (i == 0 or i == 4)
		_add_omni_light(pillar, Vector3(0.0, ph + 1.8, 0.0), lcol, 1.95, 28.0, 4 if wants_sh else 3, wants_sh)

	# 2 flanking guardian giant amber mushrooms framing the rear vista.
	for side: float in [-1.0, 1.0]:
		var ga: float = -PI * 0.75 + side * 0.42
		var gd: float = arena_r * 0.96
		var gx: float = cos(ga) * gd
		var gz: float = sin(ga) * gd
		var gy: float = _ground_dy(altar_pos, gx, gz)
		_spawn_giant_mushroom(altar_group, Vector3(gx, gy - 0.5, gz), 21.5, 8.6, "amber", rng)

	# Hero altar central illumination (priority 5, shadow-casting candidate) + volumetric canopy shaft.
	_add_omni_light(interactable, Vector3(0.0, 3.1, 0.0), COLOR_JADE_LIGHT, 2.45, 32.0, 5, true)
	_add_canopy_shaft(altar_group, Vector3(0.0, 34.0, 0.0), Color(0.36, 0.96, 0.84, 1.0), 8.0, 58.0, 34.0, 6, "SporeAltarCanopyShaft")
	_scatter_rocks_ring(altar_group, altar_pos, ring_r + 1.5, ring_r + 6.0, 12, rng, 1.5, 2.6)
	_scatter_glow_shrooms(altar_group, altar_pos, 9.5, ring_r - 2.0, 22, rng)
	_add_fog_bank(altar_group, Vector3(0.0, 1.6, 0.0), Vector3(ring_r * 2.1, 4.0, ring_r * 2.1), 0.032, COLOR_MIST_JADE, COLOR_MIST_ROSE_EM)

	_boss_altar_node = interactable
	_stats["has_boss_altar"] = true
	_stats["boss_altar_pos"] = altar_pos


# =============================================================================
# Sculpted Giant Mushroom Builder (e_fungus parts 1 stem, 2 gills, 3 cap)
# =============================================================================

func _spawn_giant_mushroom(
	parent: Node3D,
	local_pos: Vector3,
	height: float,
	cap_radius: float,
	species: String,
	rng: RandomNumberGenerator
) -> Node3D:
	var sp_key: String = species if _fungus_mats.has(species) else "jade"
	var mats: Array = _fungus_mats[sp_key] as Array

	var root := Node3D.new()
	root.name = "GiantShroom_%s" % sp_key
	root.position = local_pos
	root.rotation.y = rng.randf_range(0.0, TAU)
	parent.add_child(root)

	var stem_r_base: float = clampf(cap_radius * 0.24, 0.55, 2.1)
	var stem_r_top: float = stem_r_base * 0.62
	var lean_x: float = rng.randf_range(-0.10, 0.10) * height
	var lean_z: float = rng.randf_range(-0.10, 0.10) * height
	var crown_pos := Vector3(lean_x, height, lean_z)

	# 1. Curved flared stem (part = 1).
	var stem_mi := MeshInstance3D.new()
	stem_mi.name = "Stem"
	stem_mi.mesh = _build_mushroom_stem_mesh(height, stem_r_base, stem_r_top, lean_x, lean_z, 12, 8)
	stem_mi.material_override = mats[1] as ShaderMaterial
	root.add_child(stem_mi)

	# 2. Glowing pleated gills underneath cap (part = 2).
	var gills_mi := MeshInstance3D.new()
	gills_mi.name = "Gills"
	gills_mi.mesh = _build_mushroom_gills_mesh(cap_radius, stem_r_top * 0.92, cap_radius * 0.26, 16)
	gills_mi.position = crown_pos
	gills_mi.material_override = mats[2] as ShaderMaterial
	gills_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(gills_mi)

	# 3. Scalloped spotted glowing dome cap (part = 3).
	var cap_mi := MeshInstance3D.new()
	cap_mi.name = "Cap"
	cap_mi.mesh = _build_mushroom_cap_mesh(cap_radius, cap_radius * 0.44, 16, 6)
	cap_mi.position = crown_pos
	cap_mi.material_override = mats[3] as ShaderMaterial
	root.add_child(cap_mi)

	# Solid trunk collision so players can climb/wall-kick or take cover behind giant stalks.
	if height >= 8.0:
		var col := StaticBody3D.new()
		col.collision_layer = 1
		col.collision_mask = 0
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = stem_r_base * 0.72
		cyl.height = height * 0.85
		cs.shape = cyl
		cs.position = Vector3(lean_x * 0.45, height * 0.425, lean_z * 0.45)
		col.add_child(cs)
		root.add_child(col)

		# Hanging vines draped off the outer rim of tall mushroom canopies.
		var vine_count: int = 2 if height < 16.0 else 4
		for vi: int in range(vine_count):
			var va: float = float(vi) * (TAU / float(vine_count)) + rng.randf_range(-0.35, 0.35)
			var vr: float = cap_radius * rng.randf_range(0.76, 0.92)
			var vp: Vector3 = crown_pos + Vector3(cos(va) * vr, -0.15, sin(va) * vr)
			_spawn_foliage_prop(root, GLB_VINE_HANG, vp, rng.randf_range(1.15, 1.85), va + PI * 0.5, _mat_foliage_ivy)

	_stats["giant_mushrooms"] = int(_stats["giant_mushrooms"]) + 1
	return root


func _build_mushroom_stem_mesh(h: float, r_base: float, r_top: float, lean_x: float, lean_z: float, rad_segs: int, y_segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var cols: Array[Color] = []

	for yi: int in range(y_segs + 1):
		var t: float = float(yi) / float(y_segs)
		var curve: float = t * t * (3.0 - 2.0 * t)
		var cx: float = lean_x * curve
		var cz: float = lean_z * curve
		var cy: float = h * t
		# Flared bulbous foot tapering gracefully to waist, flaring slightly at neck.
		var r_flare: float = (1.0 - t) * (1.0 - t) * r_base * 0.52
		var r_neck: float = smoothstep(0.78, 1.0, t) * r_top * 0.16
		var r: float = lerpf(r_base, r_top, t) + r_flare + r_neck
		var ao: float = 0.65 + 0.35 * smoothstep(0.0, 0.28, t) - 0.18 * smoothstep(0.82, 1.0, t)
		var moss: float = clampf((1.0 - t) * 1.15, 0.0, 1.0)
		var thin: float = 0.06 + 0.22 * smoothstep(0.75, 1.0, t)

		for ri: int in range(rad_segs + 1):
			var u: float = float(ri) / float(rad_segs)
			var ang: float = u * TAU
			var flute: float = 1.0 + 0.05 * sin(ang * 5.0 + t * 2.0)
			verts.append(Vector3(cx + cos(ang) * r * flute, cy, cz + sin(ang) * r * flute))
			uvs.append(Vector2(u, t))
			cols.append(Color(ao, moss, thin, t))

	var stride: int = rad_segs + 1
	for yi: int in range(y_segs):
		for ri: int in range(rad_segs):
			var i0: int = yi * stride + ri
			var i1: int = i0 + 1
			var i2: int = i0 + stride
			var i3: int = i2 + 1
			# Outward CW winding around +Y cylinder.
			_emit_tri(st, verts, uvs, cols, Vector3.UP, i0, i1, i3)
			_emit_tri(st, verts, uvs, cols, Vector3.UP, i0, i3, i2)

	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _build_mushroom_gills_mesh(cap_r: float, inner_r: float, droop: float, rad_segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var cols: Array[Color] = []

	var rings: int = 4
	for ri_y: int in range(rings + 1):
		var g_out: float = float(ri_y) / float(rings)  # 0 at neck, 1 at outer lip
		var r: float = lerpf(inner_r, cap_r * 0.96, g_out)
		# Gentle concave vault rising slightly toward the lip edge.
		var y: float = -droop * (1.0 - g_out * 0.85) + 0.12 * sin(g_out * PI)
		var uv_y: float = 1.0 - g_out  # e_fungus expects UV.y=1 at neck, 0 at outer rim!
		var ao: float = lerpf(0.74, 1.0, g_out)
		var thin: float = lerpf(0.18, 0.96, g_out)

		for si: int in range(rad_segs + 1):
			var u: float = float(si) / float(rad_segs)
			var ang: float = u * TAU
			var pleat: float = sin(ang * float(rad_segs) * 0.5) * 0.09 * (0.25 + 0.75 * g_out) * cap_r * 0.14
			verts.append(Vector3(cos(ang) * r, y - pleat, sin(ang) * r))
			uvs.append(Vector2(u * 3.0, uv_y))
			cols.append(Color(ao, 0.0, thin, 0.5 + 0.25 * g_out))

	var stride: int = rad_segs + 1
	for yi: int in range(rings):
		for si: int in range(rad_segs):
			var i0: int = yi * stride + si
			var i1: int = i0 + 1
			var i2: int = i0 + stride
			var i3: int = i2 + 1
			# CW winding viewed from BELOW (-Y) so underside glowing gills face players!
			_emit_tri(st, verts, uvs, cols, Vector3.DOWN, i0, i1, i3)
			_emit_tri(st, verts, uvs, cols, Vector3.DOWN, i0, i3, i2)

	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _build_mushroom_cap_mesh(cap_r: float, cap_h: float, rad_segs: int, lat_segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var cols: Array[Color] = []

	for li: int in range(lat_segs + 1):
		var t: float = float(li) / float(lat_segs)  # 0 at apex, 1 at lip
		var r: float = cap_r * sin(t * PI * 0.5)
		var y: float = cap_h * cos(t * PI * 0.5) - 0.08 * cap_h * smoothstep(0.65, 1.0, t)
		var moss: float = clampf((1.0 - t) * 0.42, 0.0, 0.55)
		var thin: float = pow(t, 1.8) * 0.96
		var ao: float = lerpf(1.0, 0.88, t)

		for si: int in range(rad_segs + 1):
			var u: float = float(si) / float(rad_segs)
			var ang: float = u * TAU
			var scallop: float = 1.0 + 0.05 * sin(ang * 7.0) * smoothstep(0.45, 1.0, t)
			var vx: float = cos(ang) * r * scallop
			var vz: float = sin(ang) * r * scallop
			var vy: float = y + 0.04 * cap_h * cos(ang * 5.0) * smoothstep(0.60, 1.0, t)
			verts.append(Vector3(vx, vy, vz))
			uvs.append(Vector2(vx / (cap_r * 2.0) + 0.5, vz / (cap_r * 2.0) + 0.5))
			cols.append(Color(ao, moss, thin, 1.0 - t * 0.25))

	var stride: int = rad_segs + 1
	for li: int in range(lat_segs):
		for si: int in range(rad_segs):
			var i0: int = li * stride + si
			var i1: int = i0 + 1
			var i2: int = i0 + stride
			var i3: int = i2 + 1
			# CW winding viewed from ABOVE (+Y) so top spotted cap faces sky/camera!
			_emit_tri(st, verts, uvs, cols, Vector3.UP, i0, i2, i3)
			_emit_tri(st, verts, uvs, cols, Vector3.UP, i0, i3, i1)

	st.generate_normals()
	st.generate_tangents()
	return st.commit()


# =============================================================================
# Reusable Asset & Geometry Helpers
# =============================================================================

func _make_pillar_mesh(radius: float, height: float, sides: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var cols: Array[Color] = []

	for yi: int in range(2):
		var y: float = 0.0 if yi == 0 else height
		var r: float = radius * (1.0 if yi == 0 else 0.90)
		for si: int in range(sides + 1):
			var u: float = float(si) / float(sides)
			var ang: float = u * TAU
			verts.append(Vector3(cos(ang) * r, y, sin(ang) * r))
			uvs.append(Vector2(u * 2.0, y / 4.0))
			cols.append(Color.WHITE)

	var stride: int = sides + 1
	for si: int in range(sides):
		var i0: int = si
		var i1: int = si + 1
		var i2: int = si + stride
		var i3: int = i2 + 1
		_emit_tri(st, verts, uvs, cols, Vector3.UP, i0, i1, i3)
		_emit_tri(st, verts, uvs, cols, Vector3.UP, i0, i3, i2)

	var top_center_idx: int = verts.size()
	verts.append(Vector3(0.0, height, 0.0))
	uvs.append(Vector2(0.5, 0.5))
	cols.append(Color.WHITE)
	for si: int in range(sides):
		_emit_tri(st, verts, uvs, cols, Vector3.UP, top_center_idx, stride + si, stride + si + 1)

	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _spawn_ruin_arch(parent: Node3D, local_pos: Vector3, yaw: float, scale_f: float) -> void:
	var arch: Node3D = _instantiate_glb(GLB_RUIN_ARCH)
	if arch == null:
		return
	arch.name = "MycelialRuinArch"
	arch.position = local_pos
	arch.rotation.y = yaw
	arch.scale = Vector3.ONE * scale_f
	_apply_material_recursive(arch, _mat_stone_masonry)
	parent.add_child(arch)

	# Keep doorway wide open; place collision only on left and right jamb pillars.
	for side: float in [-1.0, 1.0]:
		var off := Vector3(side * 2.75 * scale_f, 4.1 * scale_f, 0.0).rotated(Vector3.UP, yaw)
		_add_box_collider(parent, local_pos + off, Vector3(1.55 * scale_f, 8.2 * scale_f, 2.2 * scale_f))


func _spawn_lantern_shrine(parent: Node3D, local_pos: Vector3, yaw: float, color_key: String) -> void:
	var shrine: Node3D = _instantiate_glb(GLB_LANTERN_SHRINE)
	if shrine == null:
		return
	shrine.name = "OverlookShrine"
	shrine.position = local_pos
	shrine.rotation.y = yaw
	_apply_material_recursive(shrine, _mat_stone_trim)
	parent.add_child(shrine)

	var c_mat: ShaderMaterial = _crystal_mat_for(color_key)
	var l_col: Color = FUNGUS_LIGHT_COLORS.get(color_key, COLOR_JADE_LIGHT) as Color
	var orb := MeshInstance3D.new()
	orb.name = "ShrineCrystalCore"
	var sphere := SphereMesh.new()
	sphere.radius = 0.42
	sphere.height = 0.84
	sphere.radial_segments = 12
	sphere.rings = 8
	orb.mesh = sphere
	orb.position = Vector3(0.0, 3.05, 0.0)
	orb.material_override = c_mat
	shrine.add_child(orb)

	_add_box_collider(shrine, Vector3(0.0, 2.2, 0.0), Vector3(1.9, 4.4, 1.9))
	_add_omni_light(shrine, Vector3(0.0, 3.2, 0.0), l_col, 1.7, 20.0, 2, false)


func _spawn_crystal_cluster(parent: Node3D, local_pos: Vector3, scale_f: float, yaw: float, color_key: String) -> Node3D:
	var inst: Node3D = _instantiate_glb(GLB_CRYSTAL)
	if inst == null:
		return Node3D.new()
	inst.name = "CrystalBeacon_%s" % color_key
	inst.position = local_pos
	inst.rotation.y = yaw
	inst.scale = Vector3.ONE * scale_f
	var c_mat: ShaderMaterial = _crystal_mat_for(color_key)
	_apply_crystal_cluster_materials(inst, c_mat)
	parent.add_child(inst)
	return inst


func _apply_crystal_cluster_materials(node: Node, crys_mat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var is_rock: bool = String(mi.name).to_lower().find("rock") >= 0
		var target_mat: ShaderMaterial = _mat_rock if is_rock else crys_mat
		mi.material_override = null
		if mi.mesh != null:
			for si: int in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(si, target_mat)
	for child: Node in node.get_children():
		_apply_crystal_cluster_materials(child, crys_mat)


func _spawn_silver_hint_chunk(parent: Node3D, local_pos: Vector3, scale_f: float, yaw: float) -> void:
	var chunk: Node3D = _instantiate_glb(GLB_SILVER_CHUNK)
	if chunk == null:
		return
	chunk.name = "AetherSilverHint"
	chunk.position = local_pos
	chunk.rotation = Vector3(0.28, yaw, -0.22)
	chunk.scale = Vector3.ONE * scale_f
	_apply_material_recursive(chunk, _mat_silver_metal)
	parent.add_child(chunk)


func _spawn_stepping_stone(parent: Node3D, top_pos: Vector3, scale_xz: float, yaw: float, use_a: bool) -> void:
	var path: String = GLB_E_ROCK_LA if use_a else GLB_E_ROCK_LB
	var rock: Node3D = _instantiate_glb(path)
	if rock == null:
		return
	rock.name = "SteppingStone"
	# AC_E_RockL_A has top ~+0.27 m, AC_E_RockL_B ~+0.46 m; flatten slightly for footing.
	var sy: float = 0.72 if use_a else 0.56
	var top_off: float = (0.27 if use_a else 0.46) * sy
	rock.position = Vector3(top_pos.x, top_pos.y - top_off, top_pos.z)
	rock.rotation.y = yaw
	rock.scale = Vector3(scale_xz, sy, scale_xz * 0.88)
	_apply_material_recursive(rock, _mat_rock)
	parent.add_child(rock)

	var col := StaticBody3D.new()
	col.collision_layer = 1
	col.collision_mask = 0
	col.position = Vector3(top_pos.x, top_pos.y - 0.35, top_pos.z)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = scale_xz * 0.56
	cyl.height = 0.70
	cs.shape = cyl
	col.add_child(cs)
	parent.add_child(col)


func _spawn_rock_prop(parent: Node3D, glb_path: String, local_pos: Vector3, scale_v: Vector3, yaw: float, add_col: bool) -> void:
	var rock: Node3D = _instantiate_glb(glb_path)
	if rock == null:
		return
	rock.position = local_pos
	rock.rotation.y = yaw
	rock.scale = scale_v
	_apply_material_recursive(rock, _mat_rock)
	parent.add_child(rock)
	if add_col:
		_add_box_collider(parent, local_pos + Vector3(0.0, scale_v.y * 1.4, 0.0), scale_v * 3.0)


func _scatter_rocks_ring(
	parent: Node3D,
	world_pos: Vector3,
	min_r: float,
	max_r: float,
	count: int,
	rng: RandomNumberGenerator,
	min_scale: float,
	max_scale: float
) -> void:
	var paths: Array[String] = [GLB_E_ROCK_LA, GLB_E_ROCK_LB, GLB_E_ROCK_MA, GLB_E_ROCK_MB, GLB_E_ROCK_S]
	for i: int in range(count):
		var ang: float = float(i) * (TAU / float(count)) + rng.randf_range(-0.22, 0.22)
		var dist: float = rng.randf_range(min_r, max_r)
		var lx: float = cos(ang) * dist
		var lz: float = sin(ang) * dist
		var ly: float = _ground_dy(world_pos, lx, lz)
		var sf: float = rng.randf_range(min_scale, max_scale)
		var chosen: String = paths[rng.randi_range(0, paths.size() - 1)]
		_spawn_rock_prop(parent, chosen, Vector3(lx, ly - 0.14 * sf, lz), Vector3(sf, sf * rng.randf_range(0.75, 1.25), sf), rng.randf_range(0.0, TAU), false)


func _scatter_glow_shrooms(
	parent: Node3D,
	world_pos: Vector3,
	min_r: float,
	max_r: float,
	count: int,
	rng: RandomNumberGenerator
) -> void:
	for i: int in range(count):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(min_r, max_r)
		var lx: float = cos(ang) * dist
		var lz: float = sin(ang) * dist
		var ly: float = _ground_dy(world_pos, lx, lz)
		var roll: float = rng.randf()
		if roll < 0.62:
			var sm: ShaderMaterial = _mat_foliage_shroom_jade if (i % 3 != 0) else _mat_foliage_shroom_rose
			_spawn_foliage_prop(parent, GLB_GLOW_SHROOM, Vector3(lx, ly - 0.02, lz), rng.randf_range(1.05, 1.95), rng.randf_range(0.0, TAU), sm)
		elif roll < 0.86:
			var c_glb: String = GLB_FLOWER_CARPET if (i % 2 == 0) else GLB_FERN_BED
			_spawn_foliage_prop(parent, c_glb, Vector3(lx, ly - 0.03, lz), rng.randf_range(1.05, 1.65), rng.randf_range(0.0, TAU), _mat_foliage_crimson)
		else:
			_spawn_foliage_prop(parent, GLB_FERN_BED, Vector3(lx, ly - 0.04, lz), rng.randf_range(0.95, 1.45), rng.randf_range(0.0, TAU), _mat_foliage_plant)


func _spawn_foliage_prop(parent: Node3D, glb_path: String, local_pos: Vector3, scale_f: float, yaw: float, mat: ShaderMaterial) -> void:
	var inst: Node3D = _instantiate_glb(glb_path)
	if inst == null:
		return
	inst.position = local_pos
	inst.rotation.y = yaw
	inst.scale = Vector3.ONE * scale_f
	_apply_material_recursive(inst, mat)
	_disable_shadow_casting(inst)
	parent.add_child(inst)


func _add_fog_bank(parent: Node3D, local_pos: Vector3, size: Vector3, density: float, albedo: Color, emission: Color) -> void:
	if _env_node != null and is_instance_valid(_env_node) and _env_node.has_method("add_fog_volume"):
		_env_node.call("add_fog_volume", parent, local_pos, size, density, albedo, emission)
	else:
		var fv := FogVolume.new()
		fv.position = local_pos
		fv.size = size
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		var fm := FogMaterial.new()
		fm.density = density
		fm.albedo = albedo
		fm.emission = emission
		fm.edge_fade = 0.45
		fm.height_falloff = 0.35
		fv.material = fm
		parent.add_child(fv)
	_stats["fog_volumes"] = int(_stats["fog_volumes"]) + 1


func _add_omni_light(
	parent: Node3D,
	local_pos: Vector3,
	color: Color,
	energy: float,
	range_m: float,
	priority: int,
	wants_shadow: bool
) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = local_pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.omni_attenuation = 1.45
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	l.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	l.distance_fade_shadow = Contracts.LIGHT_FADE_BEGIN
	parent.add_child(l)
	_stats["lights_total"] = int(_stats["lights_total"]) + 1
	if _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("register_light"):
		_light_mgr.call("register_light", l, priority, wants_shadow)
		_registered_lights.append(l)
		_stats["lights_registered"] = int(_stats["lights_registered"]) + 1
	return l


func _add_canopy_shaft(
	parent: Node3D,
	local_pos: Vector3,
	color: Color,
	energy: float = 7.5,
	spot_range: float = 55.0,
	spot_angle: float = 30.0,
	priority: int = 6,
	node_name: String = "CanopyShaft"
) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.name = node_name
	s.position = local_pos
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
	_stats["lights_total"] = int(_stats["lights_total"]) + 1
	if _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("register_light"):
		_light_mgr.call("register_light", s, priority, false)
		_registered_lights.append(s)
		_stats["lights_registered"] = int(_stats["lights_registered"]) + 1
	return s


func _add_box_collider(parent: Node3D, local_pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = local_pos
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	parent.add_child(body)


func _ground_dy(anchor_world_pos: Vector3, lx: float, lz: float) -> float:
	return _world_gen.sample_height(anchor_world_pos.x + lx, anchor_world_pos.z + lz) - anchor_world_pos.y


func _crystal_mat_for(key: String) -> ShaderMaterial:
	match key:
		"rose":
			return _mat_crystal_rose
		"amber":
			return _mat_crystal_amber
		"aqua":
			return _mat_crystal_aqua
		_:
			return _mat_crystal_jade


func _instantiate_glb(path: String) -> Node3D:
	var ps: PackedScene = null
	if _scene_cache.has(path):
		ps = _scene_cache[path] as PackedScene
	elif ResourceLoader.exists(path):
		ps = load(path) as PackedScene
		_scene_cache[path] = ps
	if ps == null:
		push_warning("PoiMycelial: missing GLB %s" % path)
		return null
	var inst: Node = ps.instantiate()
	if inst is Node3D:
		return inst as Node3D
	inst.free()
	return null


func _apply_material_recursive(node: Node, mat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = null
		if mi.mesh != null:
			for si: int in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(si, mat)
	for child: Node in node.get_children():
		_apply_material_recursive(child, mat)


func _disable_shadow_casting(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		_disable_shadow_casting(child)


func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		if t != null:
			_tex_cache[path] = t
			return t
	push_warning("PoiMycelial: missing texture %s" % path)
	return null


static func _emit_tri(
	st: SurfaceTool,
	verts: Array[Vector3],
	uvs: Array[Vector2],
	cols: Array[Color],
	fallback_nrm: Vector3,
	i0: int,
	i1: int,
	i2: int
) -> void:
	st.set_normal(fallback_nrm)
	st.set_color(cols[i0])
	st.set_uv(uvs[i0])
	st.add_vertex(verts[i0])
	st.set_normal(fallback_nrm)
	st.set_color(cols[i1])
	st.set_uv(uvs[i1])
	st.add_vertex(verts[i1])
	st.set_normal(fallback_nrm)
	st.set_color(cols[i2])
	st.set_uv(uvs[i2])
	st.add_vertex(verts[i2])
