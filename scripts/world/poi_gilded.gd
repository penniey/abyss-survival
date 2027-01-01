class_name PoiGilded
extends Node3D

## Biome 2 (GILDED — Gilded Sunless Wastes) landmarks, amber brazier light pools,
## Crypt Relic Sanctuaries, Molten Brazier Bridges, Sunsteel Rift crystals,
## Broken Colossus Ruins, and Boss 3 Pharaoh Dais (Khafre).
##
## Strictly Abyss Venture Slime Style:
##   - Sandstone masonry: res://shaders/d_stone.gdshader (top_dark = 0.0 for open-world Y)
##   - Bronze/gold trim & props: SlimeMat (anime_cel.gdshader, deep ochre/bronze)
##   - Flames: res://shaders/f1_fire.gdshader + f1_fire_coals.gdshader (3D raymarched body)
##   - Crystals: res://shaders/f1_crystal_cartoon.gdshader (explicit base_blend_h = 0.0)
##   - Zero StandardMaterial3D, zero black outlines / next_pass, zero DirectionalLight3D.

signal relic_shrine_claimed(shrine_id: String, item_id: String, count: int)
signal boss_altar_interacted(boss_id: String, summon_item: String, summon_count: int, altar_node: Node3D)

const _ChestContainerScript := preload("res://scripts/systems/chest_container.gd")

const BIOME_ID: int = Contracts.BiomeId.GILDED
const BOSS_ID: String = "khafre"
const BOSS_SUMMON_ITEM: String = "pharaoh_relic"
const BOSS_SUMMON_COUNT: int = 3
const BOSS_ALTAR_NAME: String = "Pharaoh Dais"

# Verified GLB asset paths in res://assets/models/
const GLB_BRAZIER: String = "res://assets/models/arena/terraced/T_BrazierAltar.glb"
const GLB_CROWN_DAIS: String = "res://assets/models/arena/terraced/T_CrownAltarDais.glb"
const GLB_RUIN_ARCH: String = "res://assets/models/arena/terraced/T_RuinArch.glb"
const GLB_BROKEN_COLUMN: String = "res://assets/models/arena/ruins/T_BrokenColumn.glb"
const GLB_VIADUCT_BAY: String = "res://assets/models/arena/terraced/T_ViaductBay.glb"
const GLB_VIADUCT_HUB: String = "res://assets/models/arena/terraced/T_ViaductHub.glb"
const GLB_VIADUCT_PIER: String = "res://assets/models/arena/terraced/T_ViaductPier.glb"
const GLB_DOMED_CHEST: String = "res://assets/models/arena/terraced/T_DomedChest.glb"
const GLB_LANTERN_SHRINE: String = "res://assets/models/arena/terraced/T_LanternShrine.glb"
const GLB_CRYSTAL: String = "res://assets/models/arena/terraced/T_CrystalCluster.glb"
const GLB_CLIFF_L: String = "res://assets/models/arena/terraced/T_CliffRock_L.glb"
const GLB_CLIFF_M: String = "res://assets/models/arena/terraced/T_CliffRock_M.glb"
const GLB_CLIFF_S: String = "res://assets/models/arena/terraced/T_CliffRock_S.glb"
const GLB_SLAB_A: String = "res://assets/models/arena/centre/AC_D_StepSlab_A.glb"
const GLB_SLAB_B: String = "res://assets/models/arena/centre/AC_D_StepSlab_B.glb"

# Verified shaders
const SHADER_D_STONE: String = "res://shaders/d_stone.gdshader"
const SHADER_FIRE: String = "res://shaders/f1_fire.gdshader"
const SHADER_COALS: String = "res://shaders/f1_fire_coals.gdshader"
const SHADER_CRYSTAL: String = "res://shaders/f1_crystal_cartoon.gdshader"

# Verified textures
const TEX_D_WALL: String = "res://assets/textures/stratum_d/d_wall_albedo.png"
const TEX_D_WALL_N: String = "res://assets/textures/stratum_d/d_wall_normal.png"
const TEX_D_SLABS: String = "res://assets/textures/stratum_d/d_wall_slabs.png"
const TEX_D_DRESSED: String = "res://assets/textures/stratum_d/d_dressed_albedo.png"
const TEX_D_SAND: String = "res://assets/textures/stratum_d/d_sand_albedo.png"
const TEX_D_COL_PAINT: String = "res://assets/textures/stratum_d/d_column_paint.png"
const TEX_D_GOLDLINE: String = "res://assets/textures/stratum_d/d_goldline_albedo.png"
const TEX_NOISE: String = "res://assets/textures/floor1/f1_shared_noise.png"

# Frostbound Peaks palette (weathered pale frost-bronze, icy fog, roaring orange-amber fires!)
const COL_BRONZE: Color = Color(0.72, 0.68, 0.58, 1.0)
const COL_BRONZE_DARK: Color = Color(0.44, 0.48, 0.56, 1.0)
const COL_AMBER_LIGHT: Color = Color(1.00, 0.66, 0.26, 1.0)
const COL_EMBER_LIGHT: Color = Color(0.98, 0.50, 0.18, 1.0)
const COL_FOG_ALBEDO: Color = Color(0.70, 0.86, 1.00, 1.0)
const COL_FOG_EMISSION: Color = Color(0.02, 0.048, 0.085, 1.0)

const FIRE_WIDE: float = 0.62
const FIRE_TOP: float = 1.44
const FIRE_BOTTOM: float = -0.12

# Light priorities for LightBudgetManager
const PRIO_DAIS_SHADOW: int = 10
const PRIO_WAYSTATION: int = 8
const PRIO_SANCTUARY: int = 6
const PRIO_BRIDGE: int = 5
const PRIO_SIGHTLINE: int = 3


class BossAltarInteractable extends StaticBody3D:
	signal activated(boss_id: String, summon_item: String, summon_count: int, altar_node: Node3D)

	var interact_kind: String = "boss_altar"
	var boss_id: String = BOSS_ID
	var summon_item: String = BOSS_SUMMON_ITEM
	var summon_count: int = BOSS_SUMMON_COUNT
	var display_name: String = BOSS_ALTAR_NAME
	var biome_id: int = BIOME_ID

	func _ready() -> void:
		if not is_in_group(Contracts.GRP_INTERACT):
			add_to_group(Contracts.GRP_INTERACT)

	func get_prompt(_peer_id: int = 1) -> String:
		return "Offer %d× Pharaoh Relic — Awaken Khafre" % summon_count

	func interact(_actor: Node = null) -> Dictionary:
		activated.emit(boss_id, summon_item, summon_count, self)
		return {
			"ok": true,
			"interact_kind": interact_kind,
			"boss_id": boss_id,
			"summon_item": summon_item,
			"summon_count": summon_count,
			"display_name": display_name,
			"pos": global_position if is_inside_tree() else position,
		}


class RelicShrineInteractable extends StaticBody3D:
	signal claimed(shrine_id: String, item_id: String, count: int)

	var interact_kind: String = "relic_shrine"
	var shrine_id: String = ""
	var item_id: String = BOSS_SUMMON_ITEM
	var item_count: int = 1
	var display_name: String = "Crypt Relic Pedestal"
	var biome_id: int = BIOME_ID
	var looted: bool = false
	var bonus_loot: Array[Dictionary] = []

	var _relic_visual: Node3D = null
	var _relic_light: OmniLight3D = null

	func _ready() -> void:
		if not is_in_group(Contracts.GRP_INTERACT):
			add_to_group(Contracts.GRP_INTERACT)

	func bind_visuals(relic_visual: Node3D, relic_light: OmniLight3D) -> void:
		_relic_visual = relic_visual
		_relic_light = relic_light
		_refresh_visual_state()

	func set_looted(is_looted: bool) -> void:
		looted = is_looted
		set_meta("looted", looted)
		_refresh_visual_state()

	func _refresh_visual_state() -> void:
		if is_instance_valid(_relic_visual):
			_relic_visual.visible = not looted
		if is_instance_valid(_relic_light):
			_relic_light.light_energy = 0.0 if looted else 1.8

	func get_prompt(_peer_id: int = 1) -> String:
		if looted:
			return "Empty Relic Pedestal"
		return "Claim Pharaoh Relic"

	func interact(actor: Node = null) -> Dictionary:
		if looted:
			return {"ok": false, "reason": "already_looted", "shrine_id": shrine_id}
		set_looted(true)

		var granted: Array[Dictionary] = [
			{"item_id": item_id, "count": item_count}
		]
		for entry: Dictionary in bonus_loot:
			granted.append(entry.duplicate())

		if actor != null and is_instance_valid(actor):
			var inv: Variant = actor.get("inventory")
			if inv != null and is_instance_valid(inv) and inv.has_method("add_item"):
				for stack: Dictionary in granted:
					inv.call("add_item", str(stack["item_id"]), int(stack["count"]))

		claimed.emit(shrine_id, item_id, item_count)
		return {
			"ok": true,
			"interact_kind": interact_kind,
			"shrine_id": shrine_id,
			"item_id": item_id,
			"count": item_count,
			"items": granted,
		}


var _world_gen: WorldGen = null
var _light_mgr: Node = null
var _env_node: Node = null

var _boss_altar_node: Node3D = null
var _boss_altar_pos: Vector3 = Vector3.ZERO
var _poi_roots: Dictionary = {} # String poi_id -> Node3D
var _relic_shrines: Array[Node3D] = []
var _shrine_by_id: Dictionary = {} # String shrine_id -> RelicShrineInteractable
var _claimed_shrines: Dictionary = {} # String shrine_id -> bool
var _chests: Array[ChestContainer] = []
var _lights: Array[Light3D] = []
var _fog_volumes: Array[FogVolume] = []
var _floating_nodes: Array[Dictionary] = [] # {node: Node3D, base_y: float, phase: float, speed: float}
var _flicker_lights: Array[Dictionary] = [] # {light: OmniLight3D, base_energy: float, phase: float}

var _stats: Dictionary = {}
var _built: bool = false
var _anim_time: float = 0.0

# Shared procedural resources & materials (no StandardMaterial3D anywhere)
var _tex_cache: Dictionary = {}
var _shader_cache: Dictionary = {}
var _packed_cache: Dictionary = {}
var _mat_stone_world: ShaderMaterial = null
var _mat_stone_warm: ShaderMaterial = null
var _mat_stone_column: ShaderMaterial = null
var _mat_bronze: ShaderMaterial = null
var _mat_bronze_dark: ShaderMaterial = null
var _mat_fire_amber: ShaderMaterial = null
var _mat_fire_dais: ShaderMaterial = null
var _mat_coals: ShaderMaterial = null
var _mat_crystal_amber: ShaderMaterial = null
var _mat_crystal_relic: ShaderMaterial = null
var _fire_mesh: ArrayMesh = null
var _coals_mesh: ArrayMesh = null


func _ready() -> void:
	name = "PoiGilded"
	set_process(true)


func _exit_tree() -> void:
	_unregister_all_lights()


func _process(delta: float) -> void:
	if not _built:
		return
	_anim_time += delta
	for entry: Dictionary in _floating_nodes:
		var node_v: Variant = entry.get("node", null)
		if is_instance_valid(node_v) and node_v is Node3D:
			var n: Node3D = node_v as Node3D
			var base_y: float = float(entry["base_y"])
			var ph: float = float(entry["phase"])
			var spd: float = float(entry["speed"])
			n.position.y = base_y + sin(_anim_time * spd + ph) * 0.16
			n.rotation.y += delta * spd * 0.45

	for fentry: Dictionary in _flicker_lights:
		var lv: Variant = fentry.get("light", null)
		if is_instance_valid(lv) and lv is OmniLight3D:
			var omni: OmniLight3D = lv as OmniLight3D
			if omni.visible:
				var base_e: float = float(fentry["base_energy"])
				var ph: float = float(fentry["phase"])
				if base_e > 0.01:
					var wave: float = 0.90 + 0.07 * sin(_anim_time * 5.2 + ph) + 0.03 * sin(_anim_time * 11.7 + ph * 1.9)
					omni.light_energy = base_e * wave


## Builds every Biome 2 (GILDED) landmark, relic shrine, brazier sightline,
## sunsteel crystal rift, and the Boss 3 Pharaoh Dais from WorldGen anchors.
func build(world_gen: WorldGen, light_mgr: Node = null, env_node: Node = null) -> void:
	clear()
	_world_gen = world_gen
	_light_mgr = light_mgr
	_env_node = env_node

	if _world_gen == null:
		push_warning("PoiGilded.build called with null WorldGen")
		return

	_init_shared_materials()
	_stats = {
		"biome_id": BIOME_ID,
		"poi_count": 0,
		"crypt_sanctuaries": 0,
		"relic_shrines": 0,
		"brazier_bridges": 0,
		"viaduct_ruins": 0,
		"colossal_ruins": 0,
		"waystations": 0,
		"sightline_pylons": 0,
		"braziers": 0,
		"crystal_clusters": 0,
		"chests": 0,
		"lights": 0,
		"shadow_lights": 0,
		"fog_volumes": 0,
		"boss_altar_built": false,
		"boss_altar_pos": Vector3.ZERO,
	}

	_boss_altar_pos = _world_gen.get_boss_altar_pos(BIOME_ID)
	_build_pharaoh_dais(_boss_altar_pos)

	var anchors: Array[Dictionary] = _world_gen.get_poi_anchors(BIOME_ID)
	var gate_pos: Vector3 = Vector3.ZERO
	var has_gate: bool = false

	for i: int in range(anchors.size()):
		var anchor: Dictionary = anchors[i]
		var poi_id: String = str(anchor.get("id", "gilded_poi_%d" % i))
		var kind: String = str(anchor.get("kind", "waystation"))
		var pos: Vector3 = anchor.get("pos", Vector3.ZERO) as Vector3
		var radius: float = maxf(float(anchor.get("radius", 20.0)), 12.0)

		# Snap anchor Y onto deterministic terrain surface so foundations always seat cleanly.
		pos.y = _world_gen.sample_height(pos.x, pos.z)

		var rng := RandomNumberGenerator.new()
		rng.seed = _world_gen.get_seed() + 3100 + i * 73

		var root: Node3D = null
		match kind:
			"crypt_sanctuary":
				root = _build_crypt_sanctuary(poi_id, pos, radius, rng)
				_stats["crypt_sanctuaries"] = int(_stats["crypt_sanctuaries"]) + 1
			"brazier_bridge":
				root = _build_brazier_bridge(poi_id, pos, radius, rng)
				_stats["brazier_bridges"] = int(_stats["brazier_bridges"]) + 1
			"viaduct_ruins":
				root = _build_viaduct_ruins(poi_id, pos, radius, rng)
				_stats["viaduct_ruins"] = int(_stats["viaduct_ruins"]) + 1
			"colossal_ruins":
				root = _build_colossal_ruins(poi_id, pos, radius, rng)
				_stats["colossal_ruins"] = int(_stats["colossal_ruins"]) + 1
			"waystation":
				root = _build_entry_waystation(poi_id, pos, radius, rng)
				_stats["waystations"] = int(_stats["waystations"]) + 1
				gate_pos = pos
				has_gate = true
			_:
				root = _build_entry_waystation(poi_id, pos, radius, rng)
				_stats["waystations"] = int(_stats["waystations"]) + 1

		if root != null:
			_poi_roots[poi_id] = root
			_stats["poi_count"] = int(_stats["poi_count"]) + 1

	if has_gate:
		_build_corridor_sightlines(gate_pos, _boss_altar_pos)

	_built = true


## Removes all spawned landmarks and unregisters every managed light.
func clear() -> void:
	_unregister_all_lights()
	_lights.clear()
	_flicker_lights.clear()
	_fog_volumes.clear()
	_floating_nodes.clear()
	_relic_shrines.clear()
	_shrine_by_id.clear()
	_chests.clear()
	_poi_roots.clear()
	_boss_altar_node = null
	_built = false

	for child: Node in get_children():
		remove_child(child)
		child.free()


func get_boss_altar_node() -> Node3D:
	return _boss_altar_node


func get_boss_altar_position() -> Vector3:
	return _boss_altar_pos


func get_relic_shrines() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for s: Node3D in _relic_shrines:
		if is_instance_valid(s):
			out.append(s)
	return out


func get_chests() -> Array[ChestContainer]:
	var out: Array[ChestContainer] = []
	for c: ChestContainer in _chests:
		if is_instance_valid(c):
			out.append(c)
	return out


func get_poi_roots() -> Dictionary:
	return _poi_roots.duplicate()


func get_claimed_shrine_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in _claimed_shrines.keys():
		if bool(_claimed_shrines[k]):
			out.append(str(k))
	return out


func set_claimed_shrine_ids(ids: Array) -> void:
	_claimed_shrines.clear()
	for v: Variant in ids:
		var sid: String = str(v)
		if not sid.is_empty():
			_claimed_shrines[sid] = true
	for sid_key: Variant in _shrine_by_id.keys():
		var sid_str: String = str(sid_key)
		var shrine: Variant = _shrine_by_id[sid_key]
		if is_instance_valid(shrine) and shrine is RelicShrineInteractable:
			(shrine as RelicShrineInteractable).set_looted(_claimed_shrines.has(sid_str))


func claim_relic_shrine(shrine_id: String, actor: Node = null) -> Dictionary:
	if not _shrine_by_id.has(shrine_id):
		return {"ok": false, "reason": "not_found", "shrine_id": shrine_id}
	var raw_shrine: Variant = _shrine_by_id[shrine_id]
	if not is_instance_valid(raw_shrine) or not (raw_shrine is RelicShrineInteractable):
		return {"ok": false, "reason": "invalid", "shrine_id": shrine_id}
	return (raw_shrine as RelicShrineInteractable).interact(actor)


func get_stats() -> Dictionary:
	return _stats.duplicate(true)


# ---------------------------------------------------------------------------
# Boss 3: Pharaoh Dais (Khafre, Sunless Colossus)
# ---------------------------------------------------------------------------

func _build_pharaoh_dais(center: Vector3) -> void:
	var root := Node3D.new()
	root.name = "PharaohDais"
	root.position = center
	add_child(root)
	_poi_roots["boss_khafre_dais"] = root

	# Broad stepped golden-sandstone plaza foundation sunk deep so slopes never expose gaps.
	var outer_ring := _make_cylinder_mesh(24.0, 25.4, 3.2, 32)
	var outer_mi := _add_mesh_node(root, "DaisOuterPlaza", outer_ring, _mat_stone_warm, Vector3(0.0, -1.48, 0.0))
	_add_cylinder_collider(root, "DaisOuterCol", 24.5, 3.2, Vector3(0.0, -1.48, 0.0))
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# Deep bronze/ochre inlay ring marking the sacred arena threshold.
	var inlay_ring := _make_torus_mesh(21.6, 22.4, 48)
	_add_mesh_node(root, "DaisBronzeRing", inlay_ring, _mat_bronze, Vector3(0.0, 0.14, 0.0))

	# Grand Crown Altar Dais GLB (radius ~8.22 m * 1.38 = ~11.3 m radius, top at ~+0.77 m).
	var dais_glb := _spawn_styled_glb(GLB_CROWN_DAIS, "CrownAltarDais", Vector3.ZERO, 0.0, Vector3.ONE * 1.38, false)
	if dais_glb != null:
		root.add_child(dais_glb)
	_add_cylinder_collider(root, "CrownDaisCol", 11.2, 2.2, Vector3(0.0, -0.35, 0.0))

	# Inner stepped altar plinth supporting the hovering Khafre summon sigil.
	var plinth_base := _make_cylinder_mesh(2.6, 3.2, 0.9, 12)
	_add_mesh_node(root, "SummonPlinthBase", plinth_base, _mat_stone_warm, Vector3(0.0, 1.05, 0.0))
	var plinth_cap := _make_cylinder_mesh(1.5, 2.0, 0.95, 8)
	_add_mesh_node(root, "SummonPlinthCap", plinth_cap, _mat_stone_world, Vector3(0.0, 1.85, 0.0))
	var collar := _make_torus_mesh(1.45, 1.72, 24)
	_add_mesh_node(root, "SummonPlinthCollar", collar, _mat_bronze, Vector3(0.0, 2.34, 0.0))

	# Interactable Boss Altar Node
	var altar := BossAltarInteractable.new()
	altar.name = "PharaohDaisAltar"
	altar.position = Vector3(0.0, 1.6, 0.0)
	altar.boss_id = BOSS_ID
	altar.summon_item = BOSS_SUMMON_ITEM
	altar.summon_count = BOSS_SUMMON_COUNT
	altar.display_name = BOSS_ALTAR_NAME
	altar.biome_id = BIOME_ID
	altar.set_meta("interact_kind", "boss_altar")
	altar.set_meta("boss_id", BOSS_ID)
	altar.set_meta("summon_item", BOSS_SUMMON_ITEM)
	altar.set_meta("summon_count", BOSS_SUMMON_COUNT)
	altar.set_meta("display_name", BOSS_ALTAR_NAME)
	altar.set_meta("biome_id", BIOME_ID)
	altar.add_to_group(Contracts.GRP_INTERACT)
	altar.activated.connect(_on_boss_altar_activated)
	_add_cylinder_collider(altar, "AltarInteractCol", 2.2, 3.0, Vector3(0.0, 0.6, 0.0))
	root.add_child(altar)
	_boss_altar_node = altar

	# Floating golden sunless prism above the altar center.
	var prism_root := Node3D.new()
	prism_root.name = "KhafreSigil"
	prism_root.position = Vector3(0.0, 3.65, 0.0)
	var prism_mesh := _make_octahedron_prism(0.75, 1.85)
	_add_mesh_node(prism_root, "SigilCore", prism_mesh, _mat_crystal_relic, Vector3.ZERO)
	var halo_ring := _make_torus_mesh(1.12, 1.24, 24)
	var halo_mi := _add_mesh_node(prism_root, "SigilHalo", halo_ring, _mat_bronze, Vector3.ZERO)
	halo_mi.rotation_degrees = Vector3(24.0, 0.0, 18.0)
	root.add_child(prism_root)
	_floating_nodes.append({"node": prism_root, "base_y": 3.65, "phase": 0.0, "speed": 1.35})

	# Soft warm glow anchored right over the altar sigil + crisp glacial ice-blue canopy shaft.
	_spawn_omni_light(root, "DaisSigilGlow", Vector3(0.0, 4.1, 0.0), COL_AMBER_LIGHT, 2.8, 22.0, PRIO_DAIS_SHADOW - 1, false)
	_add_canopy_shaft(root, "PharaohDaisCanopyShaft", Vector3(0.0, 34.0, 0.0), Color(0.68, 0.88, 1.0, 1.0), 8.0, 58.0, 32.0, PRIO_DAIS_SHADOW - 1)

	# 6 tall flaming braziers circling the dais casting dramatic Volumetric Fog shadows.
	var brazier_radius: float = 18.5
	for i: int in range(6):
		var ang: float = float(i) * (TAU / 6.0) + PI / 6.0
		var bpos := Vector3(cos(ang) * brazier_radius, 0.0, sin(ang) * brazier_radius)
		var pedestal := Node3D.new()
		pedestal.name = "DaisBrazierTower_%d" % i
		pedestal.position = bpos
		pedestal.rotation.y = -ang + PI * 0.5
		root.add_child(pedestal)

		# Tall sandstone tower plinth (~3.4 m) with bronze banding.
		var shaft := _make_box_mesh(Vector3(3.1, 4.4, 3.1))
		_add_mesh_node(pedestal, "PlinthShaft", shaft, _mat_stone_world, Vector3(0.0, 1.2, 0.0))
		var trim_top := _make_box_mesh(Vector3(3.55, 0.36, 3.55))
		_add_mesh_node(pedestal, "PlinthTrim", trim_top, _mat_bronze_dark, Vector3(0.0, 3.35, 0.0))
		_add_box_collider(pedestal, "PlinthCol", Vector3(3.2, 4.4, 3.2), Vector3(0.0, 1.2, 0.0))

		# Brazier bowl + volumetric raymarched amber flame + shadow-casting light.
		_attach_brazier_unit(
			pedestal,
			"Brazier_%d" % i,
			Vector3(0.0, 3.50, 0.0),
			0.88,
			1.85,
			COL_AMBER_LIGHT,
			3.9,
			36.0,
			PRIO_DAIS_SHADOW,
			true,
			float(i) * 1.13
		)

	# Outer rim framing (radius 33..37 m): 2 opposing ruined arches + 4 monumental obelisks.
	var rim_r: float = 34.5
	for side: int in range(2):
		var arch_ang: float = float(side) * PI - PI * 0.75
		var apos := Vector3(cos(arch_ang) * rim_r, -0.3, sin(arch_ang) * rim_r)
		var arch := _spawn_styled_glb(GLB_RUIN_ARCH, "DaisRimArch_%d" % side, apos, -arch_ang + PI * 0.5, Vector3.ONE * 1.55, true)
		if arch != null:
			root.add_child(arch)

	for k: int in range(4):
		var oang: float = float(k) * (TAU / 4.0) + PI * 0.25
		var opos := Vector3(cos(oang) * 35.5, 0.0, sin(oang) * 35.5)
		var obelisk := _make_obelisk(11.5 + float(k % 2) * 2.5, 1.9, "DaisObelisk_%d" % k)
		obelisk.position = opos
		obelisk.rotation.y = -oang
		root.add_child(obelisk)

	# 6 frost-encrusted ruined broken columns framing the outer Pharaoh Dais sanctuary ring.
	var col_angles: Array[float] = [0.18, 1.24, 2.15, 3.05, 4.18, 5.20]
	for rc_i: int in range(col_angles.size()):
		var rc_ang: float = col_angles[rc_i]
		var rc_r: float = 32.5 + float(rc_i % 2) * 3.8
		var rc_pos := Vector3(cos(rc_ang) * rc_r, -0.35, sin(rc_ang) * rc_r)
		var rc_sc: float = 1.15 + float(rc_i % 3) * 0.22
		var broken_col := _spawn_styled_glb(GLB_BROKEN_COLUMN, "DaisBrokenColumn_%d" % rc_i, rc_pos, rc_ang * 1.7, Vector3.ONE * rc_sc, true)
		if broken_col != null:
			broken_col.rotation.x = 0.06 if (rc_i % 2 == 0) else -0.05
			broken_col.rotation.z = -0.07 if (rc_i % 3 == 0) else 0.05
			root.add_child(broken_col)

	# Flanking amber crystal accents tucked near outer pillars (base_blend_h = 0.0).
	for c_idx: int in range(4):
		var cang: float = float(c_idx) * (TAU / 4.0) + 0.35
		var cpos := Vector3(cos(cang) * 29.0, -0.1, sin(cang) * 29.0)
		var crys := _spawn_crystal_cluster("DaisCrystal_%d" % c_idx, cpos, cang * 1.3, Vector3.ONE * 0.92)
		if crys != null:
			root.add_child(crys)

	# Warm smoky-amber FogVolume ring banking low around the Pharaoh Dais.
	_add_fog_bank(
		root,
		center + Vector3(0.0, 5.2, 0.0),
		Vector3(64.0, 12.0, 64.0),
		0.022,
		COL_FOG_ALBEDO,
		COL_FOG_EMISSION
	)

	_stats["boss_altar_built"] = true
	_stats["boss_altar_pos"] = center


# ---------------------------------------------------------------------------
# Crypt Relic Sanctuaries (3 total — guaranteed pharaoh_relic shrines)
# ---------------------------------------------------------------------------

func _build_crypt_sanctuary(poi_id: String, pos: Vector3, radius: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = poi_id
	root.position = pos
	add_child(root)

	var dir_to_boss: Vector2 = Vector2(_boss_altar_pos.x - pos.x, _boss_altar_pos.z - pos.z)
	var face_yaw: float = atan2(dir_to_boss.x, dir_to_boss.y) if dir_to_boss.length_squared() > 1.0 else 0.0
	root.rotation.y = face_yaw

	# Stepped circular sandstone platform sunk deep into the terrain.
	var plat_r: float = clampf(radius * 0.72, 13.5, 17.5)
	var lower_step := _make_cylinder_mesh(plat_r + 1.8, plat_r + 2.4, 3.6, 24)
	_add_mesh_node(root, "SanctuaryLowerStep", lower_step, _mat_stone_warm, Vector3(0.0, -1.65, 0.0))
	var upper_step := _make_cylinder_mesh(plat_r - 1.2, plat_r, 0.75, 24)
	_add_mesh_node(root, "SanctuaryUpperStep", upper_step, _mat_stone_world, Vector3(0.0, 0.35, 0.0))
	_add_cylinder_collider(root, "SanctuaryFloorCol", plat_r + 1.2, 4.1, Vector3(0.0, -1.35, 0.0))

	# Recessed bronze threshold ring around the central relic dais.
	var inner_ring := _make_torus_mesh(3.9, 4.25, 32)
	_add_mesh_node(root, "SanctuaryBronzeRing", inner_ring, _mat_bronze, Vector3(0.0, 0.75, 0.0))

	# Approach stairs built from AC_D_StepSlab_A/B leading toward the entrance arch.
	for st: int in range(3):
		var slab_path: String = GLB_SLAB_A if (st % 2 == 0) else GLB_SLAB_B
		var slab := _spawn_styled_glb(
			slab_path,
			"ApproachSlab_%d" % st,
			Vector3(0.0, 0.72 - float(st) * 0.24, plat_r - 0.6 + float(st) * 1.15),
			0.0,
			Vector3(1.65, 1.0, 1.35),
			true
		)
		if slab != null:
			root.add_child(slab)

	# Stepped sandstone colonnade: 8 columns with broken/intact lintel architraves.
	var col_r: float = plat_r - 2.6
	var col_h: float = 7.4
	var prev_col_top := Vector3.ZERO
	var prev_col_intact: bool = false
	for c: int in range(8):
		var ang: float = float(c) * (TAU / 8.0) + PI / 8.0
		# Keep entrance wide on front (near +Z).
		var cx: float = cos(ang) * col_r
		var cz: float = sin(ang) * col_r
		var col_node := Node3D.new()
		col_node.name = "ColonnadePillar_%d" % c
		col_node.position = Vector3(cx, 0.70, cz)
		col_node.rotation.y = -ang
		root.add_child(col_node)

		var intact: bool = (c != 2 and c != 5)
		var actual_h: float = col_h if intact else rng.randf_range(3.6, 5.2)

		var plinth := _make_box_mesh(Vector3(1.55, 0.75, 1.55))
		_add_mesh_node(col_node, "ColBase", plinth, _mat_stone_warm, Vector3(0.0, 0.375, 0.0))
		var shaft := _make_cylinder_mesh(0.56, 0.66, actual_h, 12)
		_add_mesh_node(col_node, "ColShaft", shaft, _mat_stone_column, Vector3(0.0, 0.75 + actual_h * 0.5, 0.0))
		if intact:
			var band := _make_torus_mesh(0.55, 0.64, 16)
			_add_mesh_node(col_node, "ColBand", band, _mat_bronze, Vector3(0.0, 0.75 + actual_h - 0.35, 0.0))
			var cap := _make_box_mesh(Vector3(1.65, 0.62, 1.65))
			_add_mesh_node(col_node, "ColCap", cap, _mat_stone_warm, Vector3(0.0, 0.75 + actual_h + 0.31, 0.0))
		_add_box_collider(col_node, "ColCollider", Vector3(1.35, actual_h + 1.0, 1.35), Vector3(0.0, (actual_h + 1.0) * 0.5, 0.0))

		var cur_top := Vector3(cx, 0.75 + actual_h + 0.65, cz)
		if c > 0 and intact and prev_col_intact and c != 1 and c != 6:
			var mid: Vector3 = (prev_col_top + cur_top) * 0.5
			var span_len: float = prev_col_top.distance_to(cur_top)
			var lintel := _make_box_mesh(Vector3(span_len + 0.4, 0.85, 1.4))
			var l_mi := _add_mesh_node(root, "Lintel_%d" % c, lintel, _mat_stone_warm, mid + Vector3(0.0, 0.38, 0.0))
			l_mi.rotation.y = -atan2(cur_top.z - prev_col_top.z, cur_top.x - prev_col_top.x)
		prev_col_top = cur_top
		prev_col_intact = intact

	# Grand Ruin Arch framing the sanctuary entrance (+Z side facing Boss 3 Dais).
	var arch := _spawn_styled_glb(GLB_RUIN_ARCH, "SanctuaryEntranceArch", Vector3(0.0, 0.35, col_r + 1.2), 0.0, Vector3.ONE * 1.22, true)
	if arch != null:
		root.add_child(arch)

	# 4 frost-encrusted broken columns framing the sanctuary entrance & outer terrace.
	var s_col_specs: Array[Dictionary] = [
		{"pos": Vector3(-5.8, -0.25, col_r + 2.8), "yaw": 0.4, "sc": 1.18, "tilt": 0.06},
		{"pos": Vector3(5.8, -0.25, col_r + 2.8), "yaw": 2.1, "sc": 1.04, "tilt": -0.05},
		{"pos": Vector3(-(plat_r + 1.9), -0.35, -3.5), "yaw": 1.2, "sc": 1.28, "tilt": -0.07},
		{"pos": Vector3(plat_r + 1.9, -0.35, -3.5), "yaw": 4.2, "sc": 1.12, "tilt": 0.05},
	]
	for sc_i: int in range(s_col_specs.size()):
		var cs_d: Dictionary = s_col_specs[sc_i]
		var sc_node := _spawn_styled_glb(GLB_BROKEN_COLUMN, "SanctuaryBrokenCol_%d" % sc_i, cs_d["pos"] as Vector3, float(cs_d["yaw"]), Vector3.ONE * float(cs_d["sc"]), true)
		if sc_node != null:
			sc_node.rotation.z = float(cs_d["tilt"])
			root.add_child(sc_node)

	# 4 glowing amber T_BrazierAltar flames placed symmetrically around the colonnade.
	var br_r: float = plat_r - 5.2
	for b: int in range(4):
		var bang: float = float(b) * (TAU / 4.0) + PI * 0.25
		var bpos := Vector3(cos(bang) * br_r, 0.72, sin(bang) * br_r)
		_attach_brazier_unit(
			root,
			"SanctuaryBrazier_%d" % b,
			bpos,
			0.72,
			1.28,
			COL_AMBER_LIGHT,
			2.7,
			24.0,
			PRIO_SANCTUARY,
			false,
			rng.randf_range(0.0, TAU)
		)

	# Central lootable Pharaoh Relic Shrine pedestal.
	var pedestal := _make_cylinder_mesh(1.5, 2.0, 1.35, 8)
	_add_mesh_node(root, "RelicPedestal", pedestal, _mat_stone_warm, Vector3(0.0, 1.38, 0.0))
	var ped_trim := _make_torus_mesh(1.32, 1.52, 24)
	_add_mesh_node(root, "RelicPedestalTrim", ped_trim, _mat_bronze, Vector3(0.0, 2.04, 0.0))

	var shrine := RelicShrineInteractable.new()
	shrine.name = "RelicShrine_%s" % poi_id
	shrine.position = Vector3(0.0, 2.0, 0.0)
	shrine.shrine_id = poi_id
	shrine.item_id = BOSS_SUMMON_ITEM
	shrine.item_count = 1
	shrine.display_name = "Crypt Relic Pedestal"
	shrine.biome_id = BIOME_ID
	shrine.bonus_loot = [
		{"item_id": "sunsteel_ore", "count": 4},
		{"item_id": "obsidian_gold", "count": 2},
		{"item_id": "golden_lotus", "count": 2},
	]
	shrine.set_meta("interact_kind", "relic_shrine")
	shrine.set_meta("shrine_id", poi_id)
	shrine.set_meta("item_id", BOSS_SUMMON_ITEM)
	shrine.set_meta("item_count", 1)
	shrine.set_meta("biome_id", BIOME_ID)
	shrine.set_meta("looted", false)
	shrine.set_meta("display_name", "Crypt Relic Pedestal")
	shrine.add_to_group(Contracts.GRP_INTERACT)
	shrine.claimed.connect(_on_relic_shrine_claimed)
	_add_cylinder_collider(shrine, "ShrineInteractCol", 1.7, 2.6, Vector3(0.0, 0.0, 0.0))

	var relic_vis := Node3D.new()
	relic_vis.name = "PharaohRelicVisual"
	relic_vis.position = Vector3(0.0, 0.95, 0.0)
	var relic_gem := _make_octahedron_prism(0.42, 0.98)
	_add_mesh_node(relic_vis, "RelicCrystal", relic_gem, _mat_crystal_relic, Vector3.ZERO)
	var relic_frame := _make_torus_mesh(0.56, 0.64, 20)
	var rf_mi := _add_mesh_node(relic_vis, "RelicFrame", relic_frame, _mat_bronze, Vector3.ZERO)
	rf_mi.rotation_degrees = Vector3(72.0, 0.0, 14.0)
	shrine.add_child(relic_vis)

	var r_light := _spawn_omni_light(shrine, "RelicGlow", Vector3(0.0, 1.05, 0.0), COL_AMBER_LIGHT, 1.8, 12.0, PRIO_SANCTUARY + 1, false)
	shrine.bind_visuals(relic_vis, r_light)
	if _claimed_shrines.has(poi_id):
		shrine.set_looted(true)

	root.add_child(shrine)
	_relic_shrines.append(shrine)
	_shrine_by_id[poi_id] = shrine
	_floating_nodes.append({"node": relic_vis, "base_y": 0.95, "phase": rng.randf_range(0.0, TAU), "speed": 1.65})
	_stats["relic_shrines"] = int(_stats["relic_shrines"]) + 1

	# Companion relic ChestContainer stocked with gilded supplies (all verified items.json IDs).
	var chest_loot: Array[Dictionary] = [
		{"item_id": "sunsteel_ore", "count": 5},
		{"item_id": "obsidian_gold", "count": 3},
		{"item_id": "golden_lotus", "count": 3},
		{"item_id": "crypt_linen", "count": 6},
		{"item_id": "pharaoh_dust", "count": 4},
	]
	_spawn_loot_chest(root, "poi_chest_%s" % poi_id, Vector3(-3.6, 0.72, -3.2), PI * 0.25, chest_loot)

	# Sunsteel crystal outcrops & cliff rocks grounding the outer terrace.
	for k: int in range(2):
		var cang: float = PI + (0.65 if k == 0 else -0.65)
		var cpos := Vector3(cos(cang) * (plat_r + 1.4), -0.1, sin(cang) * (plat_r + 1.4))
		var crys := _spawn_crystal_cluster("SanctuaryCrystal_%d" % k, cpos, rng.randf_range(0.0, TAU), Vector3.ONE * rng.randf_range(0.68, 0.88))
		if crys != null:
			root.add_child(crys)

	_scatter_rocks_and_slabs(root, plat_r + 2.4, 3, 2, rng)

	# Warm amber FogVolume sanctuary haze.
	_add_fog_bank(
		root,
		pos + Vector3(0.0, 3.8, 0.0),
		Vector3(plat_r * 2.4, 9.5, plat_r * 2.4),
		0.020,
		COL_FOG_ALBEDO,
		COL_FOG_EMISSION
	)

	return root


# ---------------------------------------------------------------------------
# Molten Brazier Bridge & Sunsteel Rift (brazier_bridge)
# ---------------------------------------------------------------------------

func _build_brazier_bridge(poi_id: String, pos: Vector3, _radius: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = poi_id
	root.position = pos
	add_child(root)

	# Orient bridge roughly perpendicular to Boss 3 radial so it frames a canyon crossing.
	var to_boss := Vector2(_boss_altar_pos.x - pos.x, _boss_altar_pos.z - pos.z)
	root.rotation.y = atan2(to_boss.x, to_boss.y) + PI * 0.5 if to_boss.length_squared() > 1.0 else 0.0

	# Central viaduct hub + 2 spanning bays + piers rooted deep into dry canyon floor.
	var hub := _spawn_styled_glb(GLB_VIADUCT_HUB, "BridgeHub", Vector3(0.0, 0.9, 0.0), 0.0, Vector3.ONE, false)
	if hub != null:
		root.add_child(hub)
	_add_box_collider(root, "BridgeHubCol", Vector3(13.0, 2.0, 13.0), Vector3(0.0, 0.1, 0.0))

	for dir: int in [-1, 1]:
		var z_bay: float = float(dir) * 11.4
		var bay := _spawn_styled_glb(GLB_VIADUCT_BAY, "BridgeBay_%d" % dir, Vector3(0.0, 0.9, z_bay), 0.0, Vector3.ONE, false)
		if bay != null:
			root.add_child(bay)
		_add_box_collider(root, "BridgeBayCol_%d" % dir, Vector3(6.4, 1.4, 10.4), Vector3(0.0, 0.85, z_bay))

		var pier := _spawn_styled_glb(GLB_VIADUCT_PIER, "BridgePier_%d" % dir, Vector3(0.0, 0.8, float(dir) * 16.5), 0.0, Vector3.ONE, true)
		if pier != null:
			root.add_child(pier)

		var arch := _spawn_styled_glb(GLB_RUIN_ARCH, "BridgeArch_%d" % dir, Vector3(0.0, 0.55, float(dir) * 17.0), 0.0, Vector3.ONE * 1.05, true)
		if arch != null:
			root.add_child(arch)

		# Approach stepped slabs anchoring each bridgehead onto terrain.
		for st: int in range(2):
			var slab := _spawn_styled_glb(
				GLB_SLAB_A if st == 0 else GLB_SLAB_B,
				"BridgeSlab_%d_%d" % [dir, st],
				Vector3(0.0, 0.65 - float(st) * 0.35, float(dir) * (18.2 + float(st) * 1.35)),
				0.0 if dir > 0 else PI,
				Vector3(1.85, 1.0, 1.25),
				true
			)
			if slab != null:
				root.add_child(slab)

	# 6 blazing volumetric braziers lining the bridge sightline (3 pairs).
	var b_z_offsets: Array[float] = [-13.2, 0.0, 13.2]
	var b_idx: int = 0
	for bz: float in b_z_offsets:
		var bx: float = 4.9 if is_zero_approx(bz) else 2.65
		for sx: int in [-1, 1]:
			var is_hub_lamp: bool = is_zero_approx(bz)
			_attach_brazier_unit(
				root,
				"BridgeBrazier_%d" % b_idx,
				Vector3(float(sx) * bx, 1.25, bz),
				0.58 if is_hub_lamp else 0.48,
				1.18 if is_hub_lamp else 0.96,
				COL_EMBER_LIGHT if not is_hub_lamp else COL_AMBER_LIGHT,
				2.8 if is_hub_lamp else 2.2,
				26.0 if is_hub_lamp else 20.0,
				PRIO_BRIDGE,
				false,
				rng.randf_range(0.0, TAU)
			)
			b_idx += 1

	# Sunsteel Rift glowing amber crystal veins flanking the dry canyon below the bridge.
	var rift_offsets: Array[Vector3] = [
		Vector3(-9.5, -0.5, -6.5),
		Vector3(9.8, -0.4, -5.2),
		Vector3(-10.2, -0.6, 6.2),
		Vector3(9.2, -0.3, 7.8),
	]
	for ri: int in range(rift_offsets.size()):
		var crys := _spawn_crystal_cluster(
			"SunsteelVein_%d" % ri,
			rift_offsets[ri],
			rng.randf_range(0.0, TAU),
			Vector3.ONE * rng.randf_range(0.82, 1.18)
		)
		if crys != null:
			root.add_child(crys)

	_scatter_rocks_and_slabs(root, 12.0, 2, 2, rng)

	# Low amber-ochre rift mist curling beneath the viaduct.
	_add_fog_bank(
		root,
		pos + Vector3(0.0, 1.6, 0.0),
		Vector3(28.0, 7.5, 42.0),
		0.024,
		COL_FOG_ALBEDO,
		COL_FOG_EMISSION
	)
	return root


# ---------------------------------------------------------------------------
# Ruined Viaduct & Sunsteel Rift (viaduct_ruins)
# ---------------------------------------------------------------------------

func _build_viaduct_ruins(poi_id: String, pos: Vector3, _radius: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = poi_id
	root.position = pos
	add_child(root)
	root.rotation.y = rng.randf_range(0.0, TAU)

	var hub := _spawn_styled_glb(GLB_VIADUCT_HUB, "RuinedHub", Vector3(0.0, 0.6, 0.0), 0.0, Vector3.ONE, false)
	if hub != null:
		root.add_child(hub)
	_add_box_collider(root, "RuinedHubCol", Vector3(13.0, 2.0, 13.0), Vector3(0.0, -0.1, 0.0))

	# 3 viaduct bays radiating outward; 1 collapsed/tilted for ancient silhouette drama.
	var bay_specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, 0.6, -11.2), "yaw": 0.0, "tilt": 0.0},
		{"pos": Vector3(0.0, 0.2, 11.4), "yaw": 0.0, "tilt": 0.14},
		{"pos": Vector3(11.6, -0.4, 0.0), "yaw": PI * 0.5, "tilt": -0.18},
	]
	for bi: int in range(bay_specs.size()):
		var bs: Dictionary = bay_specs[bi]
		var bay := _spawn_styled_glb(GLB_VIADUCT_BAY, "RuinedBay_%d" % bi, bs["pos"] as Vector3, float(bs["yaw"]), Vector3.ONE, true)
		if bay != null:
			bay.rotation.x = float(bs["tilt"])
			root.add_child(bay)

		var ppos: Vector3 = (bs["pos"] as Vector3) * 1.48
		ppos.y = 0.0
		var pier := _spawn_styled_glb(GLB_VIADUCT_PIER, "RuinedPier_%d" % bi, ppos, float(bs["yaw"]), Vector3.ONE, true)
		if pier != null:
			root.add_child(pier)

	var arch := _spawn_styled_glb(GLB_RUIN_ARCH, "ViaductArch", Vector3(-9.5, 0.0, 0.0), PI * 0.5, Vector3.ONE * 1.25, true)
	if arch != null:
		root.add_child(arch)

	# 4 flaming sightline braziers.
	var br_pts: Array[Vector3] = [
		Vector3(-5.0, 0.85, -5.0),
		Vector3(5.0, 0.85, -5.0),
		Vector3(-5.0, 0.85, 5.0),
		Vector3(5.0, 0.85, 5.0),
	]
	for i: int in range(br_pts.size()):
		_attach_brazier_unit(
			root,
			"ViaductBrazier_%d" % i,
			br_pts[i],
			0.56,
			1.12,
			COL_AMBER_LIGHT,
			2.5,
			24.0,
			PRIO_BRIDGE,
			false,
			rng.randf_range(0.0, TAU)
		)

	# Sunsteel Rift glowing amber crystal clusters.
	for ci: int in range(5):
		var cang: float = float(ci) * (TAU / 5.0) + 0.3
		var cr: float = rng.randf_range(12.0, 18.5)
		var crys := _spawn_crystal_cluster(
			"RiftCrystal_%d" % ci,
			Vector3(cos(cang) * cr, -0.2, sin(cang) * cr),
			rng.randf_range(0.0, TAU),
			Vector3.ONE * rng.randf_range(0.75, 1.25)
		)
		if crys != null:
			root.add_child(crys)

	_scatter_rocks_and_slabs(root, 14.5, 3, 4, rng)

	_spawn_loot_chest(
		root,
		"poi_chest_%s" % poi_id,
		Vector3(2.8, 0.88, -2.5),
		-PI * 0.3,
		[
			{"item_id": "sunsteel_ore", "count": 6},
			{"item_id": "obsidian_gold", "count": 3},
			{"item_id": "pharaoh_dust", "count": 5},
		]
	)

	_add_fog_bank(
		root,
		pos + Vector3(0.0, 3.0, 0.0),
		Vector3(40.0, 8.5, 40.0),
		0.020,
		COL_FOG_ALBEDO,
		COL_FOG_EMISSION
	)
	return root


# ---------------------------------------------------------------------------
# Broken Colossus Ruins (colossal_ruins)
# ---------------------------------------------------------------------------

func _build_colossal_ruins(poi_id: String, pos: Vector3, _radius: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = poi_id
	root.position = pos
	add_child(root)
	root.rotation.y = rng.randf_range(0.0, TAU)

	# Stepped broken colossus dais constructed from layered sandstone slabs (AC_D_StepSlab_A/B).
	var core_slab := _make_box_mesh(Vector3(12.0, 2.8, 12.0))
	_add_mesh_node(root, "ColossusBase", core_slab, _mat_stone_warm, Vector3(0.0, -0.8, 0.0))
	_add_box_collider(root, "ColossusBaseCol", Vector3(12.0, 2.8, 12.0), Vector3(0.0, -0.8, 0.0))

	for i: int in range(8):
		var ang: float = float(i) * (TAU / 8.0)
		var r_s: float = rng.randf_range(5.8, 9.5)
		var slab := _spawn_styled_glb(
			GLB_SLAB_A if (i % 2 == 0) else GLB_SLAB_B,
			"ColossusStepSlab_%d" % i,
			Vector3(cos(ang) * r_s, 0.42 if i < 4 else 0.15, sin(ang) * r_s),
			-ang + PI * 0.5,
			Vector3(rng.randf_range(1.5, 2.2), rng.randf_range(1.0, 1.8), rng.randf_range(1.4, 2.0)),
			true
		)
		if slab != null:
			root.add_child(slab)

	# Monumental standing obelisk + toppled shattered obelisk.
	var ob_tall := _make_obelisk(13.8, 2.2, "ColossusObeliskStanding")
	ob_tall.position = Vector3(-4.2, 0.0, -3.5)
	ob_tall.rotation.y = 0.4
	root.add_child(ob_tall)

	var ob_fallen := _make_obelisk(10.6, 2.0, "ColossusObeliskFallen")
	ob_fallen.position = Vector3(4.8, 1.1, 2.6)
	ob_fallen.rotation = Vector3(0.0, -0.65, 1.38)
	root.add_child(ob_fallen)

	# Two shattered sandstone arches framing the ruins.
	var arch_a := _spawn_styled_glb(GLB_RUIN_ARCH, "ColossusArch_A", Vector3(0.0, 0.0, -13.5), 0.12, Vector3.ONE * 1.48, true)
	if arch_a != null:
		root.add_child(arch_a)
	var arch_b := _spawn_styled_glb(GLB_RUIN_ARCH, "ColossusArch_B", Vector3(13.0, -0.35, -1.5), PI * 0.48, Vector3.ONE * 1.28, true)
	if arch_b != null:
		arch_b.rotation.z = 0.11
		root.add_child(arch_b)

	# 2 glowing amber braziers among the ruins.
	_attach_brazier_unit(root, "ColossusBrazier_0", Vector3(-6.2, 0.55, 6.4), 0.65, 1.25, COL_AMBER_LIGHT, 2.6, 24.0, PRIO_SANCTUARY, false, 0.8)
	_attach_brazier_unit(root, "ColossusBrazier_1", Vector3(6.8, 0.35, -7.2), 0.62, 1.18, COL_EMBER_LIGHT, 2.5, 22.0, PRIO_SANCTUARY, false, 2.7)

	# Sunsteel crystal seams bursting near the fallen obelisk.
	for ci: int in range(3):
		var cpos := Vector3(rng.randf_range(-10.5, 10.5), -0.1, rng.randf_range(-10.5, 10.5))
		var crys := _spawn_crystal_cluster("ColossusCrystal_%d" % ci, cpos, rng.randf_range(0.0, TAU), Vector3.ONE * rng.randf_range(0.76, 1.08))
		if crys != null:
			root.add_child(crys)

	_scatter_rocks_and_slabs(root, 15.0, 4, 5, rng)

	_spawn_loot_chest(
		root,
		"poi_chest_%s" % poi_id,
		Vector3(0.0, 0.62, 1.2),
		PI * 0.1,
		[
			{"item_id": "obsidian_gold", "count": 4},
			{"item_id": "sunsteel_ore", "count": 5},
			{"item_id": "golden_lotus", "count": 3},
			{"item_id": "crypt_wax", "count": 6},
		]
	)

	_add_fog_bank(
		root,
		pos + Vector3(0.0, 4.0, 0.0),
		Vector3(44.0, 10.0, 44.0),
		0.018,
		COL_FOG_ALBEDO,
		COL_FOG_EMISSION
	)
	return root


# ---------------------------------------------------------------------------
# Gilded Entry Gate (waystation)
# ---------------------------------------------------------------------------

func _build_entry_waystation(poi_id: String, pos: Vector3, _radius: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = poi_id
	root.position = pos
	add_child(root)

	var to_boss := Vector2(_boss_altar_pos.x - pos.x, _boss_altar_pos.z - pos.z)
	root.rotation.y = atan2(to_boss.x, to_boss.y) if to_boss.length_squared() > 1.0 else 0.0

	# Monumental threshold arch welcoming travelers from the Hollows corridor.
	var arch := _spawn_styled_glb(GLB_RUIN_ARCH, "EntryGateArch", Vector3.ZERO, 0.0, Vector3.ONE * 1.45, true)
	if arch != null:
		root.add_child(arch)

	# Sandstone threshold paving slabs.
	for sx: int in range(-1, 2):
		var slab := _spawn_styled_glb(
			GLB_SLAB_A if sx == 0 else GLB_SLAB_B,
			"GateSlab_%d" % sx,
			Vector3(float(sx) * 2.7, 0.25, 0.0),
			0.0,
			Vector3(1.5, 1.0, 2.1),
			true
		)
		if slab != null:
			root.add_child(slab)

	# Lantern Shrine beacon beside the gate with glowing amber flame chamber.
	var shrine := _spawn_styled_glb(GLB_LANTERN_SHRINE, "EntryLanternShrine", Vector3(6.8, 0.0, 2.4), -0.35, Vector3.ONE * 1.08, true)
	if shrine != null:
		root.add_child(shrine)
		_attach_volumetric_fire(shrine, "ShrineFlame", Vector3(0.0, 3.15, 0.0), 0.72, false, rng.randf_range(0.0, TAU))
		_spawn_omni_light(shrine, "ShrineBeacon", Vector3(0.0, 3.6, 0.0), COL_AMBER_LIGHT, 3.2, 28.0, PRIO_WAYSTATION, false)

	# Twin blazing gate braziers guiding players onward toward Pharaoh Dais.
	for side: int in [-1, 1]:
		_attach_brazier_unit(
			root,
			"GateBrazier_%d" % side,
			Vector3(float(side) * 5.8, 0.0, 4.2),
			0.68,
			1.35,
			COL_AMBER_LIGHT,
			2.9,
			26.0,
			PRIO_WAYSTATION,
			false,
			rng.randf_range(0.0, TAU)
		)

	# Flanking amber crystals marking Biome 2's sunless threshold.
	var crys := _spawn_crystal_cluster("GateCrystal", Vector3(-7.4, -0.1, -1.8), 0.9, Vector3.ONE * 0.9)
	if crys != null:
		root.add_child(crys)

	_scatter_rocks_and_slabs(root, 10.5, 2, 2, rng)
	return root


# ---------------------------------------------------------------------------
# Sightline Brazier Pylons (Entry Gate -> Boss 3 Pharaoh Dais)
# ---------------------------------------------------------------------------

func _build_corridor_sightlines(gate_pos: Vector3, dais_pos: Vector3) -> void:
	var sight_root := Node3D.new()
	sight_root.name = "SightlinePyres"
	add_child(sight_root)

	var flat_dir := Vector2(dais_pos.x - gate_pos.x, dais_pos.z - gate_pos.z)
	var dist: float = flat_dir.length()
	if dist < 60.0:
		return
	var dir: Vector2 = flat_dir / dist
	var perp := Vector2(-dir.y, dir.x)
	var yaw: float = atan2(dir.x, dir.y)

	# Place 2 flanking pairs between the gate and the Boss 3 outer arena margin (clear of arena radius 48 m).
	var fracs: Array[float] = [0.36, 0.62]
	var p_idx: int = 0
	for frac: float in fracs:
		var cx: float = gate_pos.x + dir.x * dist * frac
		var cz: float = gate_pos.z + dir.y * dist * frac
		if Vector2(cx - dais_pos.x, cz - dais_pos.z).length() < 52.0:
			continue
		for side: int in [-1, 1]:
			var px: float = cx + perp.x * (float(side) * 8.5)
			var pz: float = cz + perp.y * (float(side) * 8.5)
			var py: float = _world_gen.sample_height(px, pz)
			var pylon := Node3D.new()
			pylon.name = "SightlinePylon_%d" % p_idx
			pylon.position = Vector3(px, py, pz)
			pylon.rotation.y = yaw
			sight_root.add_child(pylon)

			var base := _make_box_mesh(Vector3(2.2, 2.8, 2.2))
			_add_mesh_node(pylon, "PylonBase", base, _mat_stone_world, Vector3(0.0, 0.8, 0.0))
			_add_box_collider(pylon, "PylonCol", Vector3(2.2, 2.8, 2.2), Vector3(0.0, 0.8, 0.0))
			_attach_brazier_unit(
				pylon,
				"PylonBrazier",
				Vector3(0.0, 2.2, 0.0),
				0.54,
				1.22,
				COL_EMBER_LIGHT,
				2.6,
				24.0,
				PRIO_SIGHTLINE,
				false,
				float(p_idx) * 1.4
			)
			p_idx += 1
			_stats["sightline_pylons"] = int(_stats["sightline_pylons"]) + 1


# ---------------------------------------------------------------------------
# Reusable Modular Builders (Strictly Slime Style)
# ---------------------------------------------------------------------------

func _attach_brazier_unit(
	parent: Node3D,
	node_name: String,
	local_pos: Vector3,
	brazier_scale: float,
	fire_size: float,
	light_color: Color,
	light_energy: float,
	light_range: float,
	light_priority: int,
	wants_shadow: bool,
	seed_phase: float
) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = local_pos
	parent.add_child(holder)

	var glb := _spawn_styled_glb(GLB_BRAZIER, "Bowl", Vector3.ZERO, 0.0, Vector3.ONE * brazier_scale, true)
	if glb != null:
		holder.add_child(glb)

	# Coals & 3D raymarched flame nestled cleanly inside T_BrazierAltar bowl (~1.38 * scale).
	var fire_y: float = 1.38 * brazier_scale
	_attach_volumetric_fire(holder, "Flame", Vector3(0.0, fire_y, 0.0), fire_size, true, seed_phase)
	_spawn_omni_light(
		holder,
		"FlameLight",
		Vector3(0.0, fire_y + fire_size * 0.95, 0.0),
		light_color,
		light_energy,
		light_range,
		light_priority,
		wants_shadow
	)
	_stats["braziers"] = int(_stats["braziers"]) + 1
	return holder


func _attach_volumetric_fire(
	parent: Node3D,
	node_name: String,
	local_pos: Vector3,
	size: float,
	with_coals: bool,
	seed_phase: float
) -> Node3D:
	var fire_root := Node3D.new()
	fire_root.name = node_name
	fire_root.position = local_pos
	parent.add_child(fire_root)

	if with_coals:
		var coals_mi := MeshInstance3D.new()
		coals_mi.name = "Coals"
		coals_mi.mesh = _get_coals_mesh()
		coals_mi.material_override = _mat_coals
		coals_mi.scale = Vector3.ONE * maxf(size * 0.42, 0.35)
		coals_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fire_root.add_child(coals_mi)

	var flame_mi := MeshInstance3D.new()
	flame_mi.name = "VolumetricFlame"
	flame_mi.mesh = _get_fire_mesh()
	flame_mi.material_override = _mat_fire_dais if size >= 1.5 else _mat_fire_amber
	flame_mi.scale = Vector3.ONE * maxf(size, 0.35)
	flame_mi.position = Vector3(0.0, 0.04, 0.0)
	flame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	flame_mi.set_meta("fire_seed", seed_phase)
	fire_root.add_child(flame_mi)
	return fire_root


func _spawn_crystal_cluster(node_name: String, local_pos: Vector3, yaw: float, scl: Vector3) -> Node3D:
	var glb := _spawn_styled_glb(GLB_CRYSTAL, node_name, local_pos, yaw, scl, false)
	if glb != null:
		_stats["crystal_clusters"] = int(_stats["crystal_clusters"]) + 1
	return glb


func _spawn_loot_chest(
	parent: Node3D,
	uid: String,
	local_pos: Vector3,
	yaw: float,
	loot_items: Array[Dictionary]
) -> ChestContainer:
	var chest := _ChestContainerScript.new() as ChestContainer
	chest.name = uid
	chest.position = local_pos
	chest.rotation.y = yaw
	chest.setup(uid, 2, true)
	for entry: Dictionary in loot_items:
		chest.try_deposit(1, str(entry["item_id"]), int(entry["count"]))
	parent.add_child(chest)
	_chests.append(chest)
	_stats["chests"] = int(_stats["chests"]) + 1
	return chest


func _make_obelisk(height: float, base_w: float, node_name: String) -> Node3D:
	var ob := Node3D.new()
	ob.name = node_name

	var shaft_h: float = height * 0.80
	var tip_h: float = height * 0.20
	var top_w: float = base_w * 0.62

	var plinth := _make_box_mesh(Vector3(base_w * 1.38, 1.4, base_w * 1.38))
	_add_mesh_node(ob, "ObeliskBase", plinth, _mat_stone_warm, Vector3(0.0, 0.2, 0.0))

	# 4-sided tapered sandstone shaft using CylinderMesh (clean square obelisk silhouette).
	var shaft := CylinderMesh.new()
	shaft.radial_segments = 4
	shaft.rings = 2
	shaft.top_radius = top_w * 0.7071
	shaft.bottom_radius = base_w * 0.7071
	shaft.height = shaft_h
	var shaft_mi := _add_mesh_node(ob, "ObeliskShaft", shaft, _mat_stone_column, Vector3(0.0, 0.9 + shaft_h * 0.5, 0.0))
	shaft_mi.rotation.y = PI * 0.25

	# Deep bronze pyramidion collar band + capstone tip.
	var collar := _make_box_mesh(Vector3(top_w * 1.06, 0.28, top_w * 1.06))
	_add_mesh_node(ob, "ObeliskCollar", collar, _mat_bronze, Vector3(0.0, 0.9 + shaft_h - 0.14, 0.0))

	var tip := CylinderMesh.new()
	tip.radial_segments = 4
	tip.rings = 1
	tip.top_radius = 0.03
	tip.bottom_radius = top_w * 0.7071
	tip.height = tip_h
	var tip_mi := _add_mesh_node(ob, "ObeliskTip", tip, _mat_bronze_dark, Vector3(0.0, 0.9 + shaft_h + tip_h * 0.5, 0.0))
	tip_mi.rotation.y = PI * 0.25

	_add_box_collider(ob, "ObeliskCol", Vector3(base_w, height, base_w), Vector3(0.0, height * 0.5, 0.0))
	return ob


func _scatter_rocks_and_slabs(
	parent: Node3D,
	ring_r: float,
	rock_count: int,
	slab_count: int,
	rng: RandomNumberGenerator
) -> void:
	var rock_paths: Array[String] = [GLB_CLIFF_L, GLB_CLIFF_M, GLB_CLIFF_S]
	for i: int in range(rock_count):
		var ang: float = rng.randf_range(0.0, TAU)
		var r: float = ring_r + rng.randf_range(-1.5, 4.5)
		var rpath: String = rock_paths[i % rock_paths.size()]
		var rock := _spawn_styled_glb(
			rpath,
			"CliffRock_%d" % i,
			Vector3(cos(ang) * r, -0.35, sin(ang) * r),
			rng.randf_range(0.0, TAU),
			Vector3.ONE * rng.randf_range(0.85, 1.35),
			false
		)
		if rock != null:
			parent.add_child(rock)

	for s: int in range(slab_count):
		var sang: float = rng.randf_range(0.0, TAU)
		var sr: float = ring_r * rng.randf_range(0.75, 1.15)
		var slab := _spawn_styled_glb(
			GLB_SLAB_A if (s % 2 == 0) else GLB_SLAB_B,
			"LooseSlab_%d" % s,
			Vector3(cos(sang) * sr, rng.randf_range(-0.08, 0.14), sin(sang) * sr),
			rng.randf_range(0.0, TAU),
			Vector3.ONE * rng.randf_range(1.0, 1.55),
			false
		)
		if slab != null:
			slab.rotation.z = rng.randf_range(-0.14, 0.14)
			parent.add_child(slab)


func _spawn_omni_light(
	parent: Node3D,
	node_name: String,
	local_pos: Vector3,
	color: Color,
	energy: float,
	omni_range: float,
	priority: int,
	wants_shadow: bool
) -> OmniLight3D:
	var omni := OmniLight3D.new()
	omni.name = node_name
	omni.position = local_pos
	omni.light_color = color
	omni.light_energy = energy
	omni.omni_range = omni_range
	omni.omni_attenuation = 1.35
	omni.shadow_enabled = false
	omni.distance_fade_enabled = true
	omni.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	omni.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	omni.distance_fade_shadow = Contracts.LIGHT_FADE_BEGIN
	parent.add_child(omni)

	_lights.append(omni)
	_flicker_lights.append({
		"light": omni,
		"base_energy": energy,
		"phase": float(_lights.size()) * 1.73,
	})
	_register_light(omni, priority, wants_shadow)
	_stats["lights"] = int(_stats["lights"]) + 1
	if wants_shadow:
		_stats["shadow_lights"] = int(_stats["shadow_lights"]) + 1
	return omni


func _add_fog_bank(
	parent: Node3D,
	world_pos: Vector3,
	size: Vector3,
	density: float,
	albedo: Color,
	emission: Color
) -> void:
	var fv: FogVolume = null
	if _env_node != null and is_instance_valid(_env_node) and _env_node.has_method("add_fog_volume"):
		var res: Variant = _env_node.call("add_fog_volume", parent, world_pos - parent.global_position if parent.is_inside_tree() else world_pos - parent.position, size, density, albedo, emission)
		if res is FogVolume:
			fv = res as FogVolume
	else:
		fv = FogVolume.new()
		fv.position = world_pos - (parent.global_position if parent.is_inside_tree() else parent.position)
		fv.size = size
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		var fmat := FogMaterial.new()
		fmat.density = density
		fmat.albedo = albedo
		fmat.emission = emission
		fmat.edge_fade = 0.48
		fmat.height_falloff = 0.36
		fv.material = fmat
		parent.add_child(fv)
	if fv != null:
		_fog_volumes.append(fv)
		_stats["fog_volumes"] = int(_stats["fog_volumes"]) + 1


# ---------------------------------------------------------------------------
# GLB Instantiation & Strict Slime-Style Material Conversion
# ---------------------------------------------------------------------------

func _spawn_styled_glb(
	glb_path: String,
	node_name: String,
	local_pos: Vector3,
	yaw: float,
	scl: Vector3,
	add_box_col: bool
) -> Node3D:
	var packed: PackedScene = _load_packed(glb_path)
	if packed == null:
		return null
	var inst: Node = packed.instantiate()
	if not (inst is Node3D):
		inst.free()
		return null
	var n3d: Node3D = inst as Node3D
	n3d.name = node_name
	n3d.position = local_pos
	n3d.rotation.y = yaw
	n3d.scale = scl
	_apply_gilded_materials_recursive(n3d)

	if add_box_col:
		var aabb: AABB = _compute_local_aabb(n3d)
		if aabb.size.length_squared() > 0.01:
			var col_body := StaticBody3D.new()
			col_body.name = "StaticCollider"
			var col_shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(maxf(aabb.size.x, 0.4), maxf(aabb.size.y, 0.4), maxf(aabb.size.z, 0.4))
			col_shape.shape = box
			col_shape.position = aabb.get_center()
			col_body.add_child(col_shape)
			n3d.add_child(col_body)
	return n3d


func _apply_gilded_materials_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var lname: String = mi.name.to_lower()
			var target_mat: ShaderMaterial = _mat_stone_world
			if lname.contains("bronze") or lname.contains("metal") or lname.contains("gold") or lname.contains("roof"):
				target_mat = _mat_bronze
			elif lname.contains("crystal") or lname.contains("rune"):
				target_mat = _mat_crystal_amber
			elif lname.contains("wood"):
				target_mat = _mat_bronze_dark
			elif lname.contains("dais") or lname.contains("arch") or lname.contains("slab"):
				target_mat = _mat_stone_warm

			mi.material_override = target_mat
			for si: int in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(si, target_mat)
	for child: Node in node.get_children():
		_apply_gilded_materials_recursive(child)


func _compute_local_aabb(root: Node3D) -> AABB:
	var combined := AABB()
	var has_any: bool = false
	var stack: Array[Dictionary] = [{"node": root, "xf": Transform3D.IDENTITY}]
	while not stack.is_empty():
		var item: Dictionary = stack.pop_back()
		var n: Node = item["node"] as Node
		var xf: Transform3D = item["xf"] as Transform3D
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.mesh != null:
				var b: AABB = xf * mi.mesh.get_aabb()
				if not has_any:
					combined = b
					has_any = true
				else:
					combined = combined.merge(b)
		for child: Node in n.get_children():
			var cxf: Transform3D = xf
			if child is Node3D:
				cxf = xf * (child as Node3D).transform
			stack.append({"node": child, "xf": cxf})
	return combined


# ---------------------------------------------------------------------------
# Shared Shaders, Textures & Procedural Geometry
# ---------------------------------------------------------------------------

func _init_shared_materials() -> void:
	if _mat_stone_world != null:
		return

	_mat_stone_world = _make_d_stone_mat(Color(0.84, 0.91, 1.00, 1.0), 3.6, 0.48, 0.40, 0.0, false)
	_mat_stone_warm = _make_d_stone_mat(Color(0.88, 0.94, 1.00, 1.0), 3.2, 0.40, 0.36, 0.0, false)
	_mat_stone_column = _make_d_stone_mat(Color(0.82, 0.90, 1.00, 1.0), 3.0, 0.38, 0.34, 0.0, true)

	_mat_bronze = SlimeMat.make_cel({
		"preset": "metal",
		"albedo_tex": _load_tex(TEX_D_GOLDLINE),
		"base_color": COL_BRONZE,
		"use_texture": false,
		"gloss": 0.66,
		"highlight_size": Vector2(0.20, 0.10),
		"self_glow": 0.15,
		"edge_strength": 0.46,
		"under_fade": 0.28,
		"rim_color": Color(0.78, 0.90, 1.00, 1.0),
		"rim_intensity": 0.20,
	})
	_mat_bronze.next_pass = null

	_mat_bronze_dark = SlimeMat.make_cel({
		"preset": "metal",
		"base_color": COL_BRONZE_DARK,
		"use_texture": false,
		"gloss": 0.56,
		"highlight_size": Vector2(0.22, 0.12),
		"self_glow": 0.12,
		"edge_strength": 0.44,
		"under_fade": 0.30,
		"rim_color": Color(0.68, 0.84, 1.00, 1.0),
		"rim_intensity": 0.16,
	})
	_mat_bronze_dark.next_pass = null

	_mat_fire_amber = _make_fire_mat(1.18, 1.0, 5)
	_mat_fire_dais = _make_fire_mat(1.36, 1.15, 6)

	_mat_coals = ShaderMaterial.new()
	_mat_coals.shader = _load_shader(SHADER_COALS)
	_mat_coals.next_pass = null
	_mat_coals.set_shader_parameter("power", 1.25)

	_mat_crystal_amber = _make_crystal_mat(
		Color(0.12, 0.31, 0.55, 1.0),
		Color(0.29, 0.66, 0.94, 1.0),
		Color(0.56, 0.94, 1.00, 1.0),
		Color(0.93, 0.98, 1.00, 1.0),
		1.35
	)
	_mat_crystal_relic = _make_crystal_mat(
		Color(0.18, 0.43, 0.65, 1.0),
		Color(0.41, 0.80, 0.97, 1.0),
		Color(0.78, 0.96, 1.00, 1.0),
		Color(1.00, 1.00, 1.00, 1.0),
		1.65
	)


func _make_d_stone_mat(
	tint: Color,
	tile: float,
	dust: float,
	joints: float,
	glow: float,
	use_col_paint: bool
) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _load_shader(SHADER_D_STONE)
	m.next_pass = null
	m.set_shader_parameter("source", 0)
	m.set_shader_parameter("wall_tex", _load_tex(TEX_D_WALL))
	m.set_shader_parameter("wall_n", _load_tex(TEX_D_WALL_N))
	m.set_shader_parameter("wall_map", _load_tex(TEX_D_SLABS))
	m.set_shader_parameter("wall_edge", _load_tex(TEX_D_SLABS))
	m.set_shader_parameter("dressed_tex", _load_tex(TEX_D_DRESSED))
	m.set_shader_parameter("sheet_tex", _load_tex(TEX_D_COL_PAINT if use_col_paint else TEX_D_GOLDLINE))
	m.set_shader_parameter("sand_tex", _load_tex(TEX_D_SAND))
	m.set_shader_parameter("noise_tex", _load_tex(TEX_NOISE))
	m.set_shader_parameter("tile", tile)
	# Disable dungeon room-height ceiling darkening because open-world peaks sit at Y = 24..64 m.
	m.set_shader_parameter("top_dark", 0.0)
	m.set_shader_parameter("dust", dust)
	m.set_shader_parameter("joints", joints)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("glow_color", Vector3(0.46, 0.84, 1.0))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("saturation", 0.28)
	m.set_shader_parameter("plaster", Color(1.0, 1.0, 1.0, 0.0))
	m.set_shader_parameter("shade_tint", Color(0.58, 0.74, 0.98, 1.0))
	m.set_shader_parameter("light_gain", 1.22)
	return m


func _make_fire_mat(intensity: float, speed: float, tongues: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _load_shader(SHADER_FIRE)
	m.next_pass = null
	m.set_shader_parameter("intensity", intensity)
	m.set_shader_parameter("speed", speed)
	m.set_shader_parameter("tongues", tongues)
	m.set_shader_parameter("col_edge", Color(0.92, 0.24, 0.04, 1.0))
	m.set_shader_parameter("col_mid", Color(1.00, 0.48, 0.08, 1.0))
	m.set_shader_parameter("col_hot", Color(1.00, 0.74, 0.20, 1.0))
	m.set_shader_parameter("col_core", Color(1.00, 0.93, 0.62, 1.0))
	return m


func _make_crystal_mat(deep_c: Color, mid_c: Color, bright_c: Color, core_c: Color, energy: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _load_shader(SHADER_CRYSTAL)
	m.next_pass = null
	m.set_shader_parameter("noise_tex", _load_tex(TEX_NOISE))
	m.set_shader_parameter("deep_color", deep_c)
	m.set_shader_parameter("mid_color", mid_c)
	m.set_shader_parameter("bright_color", bright_c)
	m.set_shader_parameter("core_color", core_c)
	m.set_shader_parameter("rim_color", bright_c)
	m.set_shader_parameter("edge_color", mid_c)
	m.set_shader_parameter("edge_top_color", core_c)
	m.set_shader_parameter("motif_color", core_c)
	m.set_shader_parameter("crack_color", core_c)
	m.set_shader_parameter("cloud_color", mid_c)
	m.set_shader_parameter("motif_mode", 3)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("bloom_boost", 0.52)
	m.set_shader_parameter("max_hdr", 2.35)
	m.set_shader_parameter("crack_strength", 0.0)
	# Explicit zero so loose/ambient amber crystals are never forced mossy green at their base.
	m.set_shader_parameter("base_blend_h", 0.0)
	m.set_shader_parameter("use_mesh_tex", false)
	return m


## Exact box-raymarch + spark quad mesh matching f1_fire.gdshader's UV2 contract.
func _get_fire_mesh() -> ArrayMesh:
	if _fire_mesh != null:
		return _fire_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var p0 := Vector3(-FIRE_WIDE, FIRE_BOTTOM, -FIRE_WIDE)
	var p1 := Vector3(FIRE_WIDE, FIRE_TOP, FIRE_WIDE)
	var corners: Array[Vector3] = [
		Vector3(p0.x, p0.y, p0.z),
		Vector3(p1.x, p0.y, p0.z),
		Vector3(p1.x, p1.y, p0.z),
		Vector3(p0.x, p1.y, p0.z),
		Vector3(p0.x, p0.y, p1.z),
		Vector3(p1.x, p0.y, p1.z),
		Vector3(p1.x, p1.y, p1.z),
		Vector3(p0.x, p1.y, p1.z),
	]
	var faces: Array[Array] = [
		[0, 3, 2, 1], # -Z
		[4, 5, 6, 7], # +Z
		[0, 4, 7, 3], # -X
		[1, 2, 6, 5], # +X
		[0, 1, 5, 4], # -Y
		[3, 7, 6, 2], # +Y
	]
	var uvs: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0)]
	for f: Array in faces:
		var a: int = int(f[0])
		var b: int = int(f[1])
		var c: int = int(f[2])
		var d: int = int(f[3])
		_push_fire_vert(st, corners[a], uvs[0], Vector2(1.0, 0.0))
		_push_fire_vert(st, corners[b], uvs[1], Vector2(1.0, 0.0))
		_push_fire_vert(st, corners[c], uvs[2], Vector2(1.0, 0.0))
		_push_fire_vert(st, corners[a], uvs[0], Vector2(1.0, 0.0))
		_push_fire_vert(st, corners[c], uvs[2], Vector2(1.0, 0.0))
		_push_fire_vert(st, corners[d], uvs[3], Vector2(1.0, 0.0))

	# 8 rising spark quads (UV2.x = 4.0, UV2.y = seed)
	for sp: int in range(8):
		var sd: float = float(sp) / 8.0 + 0.06
		_push_fire_vert(st, Vector3(-0.5, -0.5, 0.0), Vector2(0.0, 0.0), Vector2(4.0, sd))
		_push_fire_vert(st, Vector3(0.5, -0.5, 0.0), Vector2(1.0, 0.0), Vector2(4.0, sd))
		_push_fire_vert(st, Vector3(0.5, 0.5, 0.0), Vector2(1.0, 1.0), Vector2(4.0, sd))
		_push_fire_vert(st, Vector3(-0.5, -0.5, 0.0), Vector2(0.0, 0.0), Vector2(4.0, sd))
		_push_fire_vert(st, Vector3(0.5, 0.5, 0.0), Vector2(1.0, 1.0), Vector2(4.0, sd))
		_push_fire_vert(st, Vector3(-0.5, 0.5, 0.0), Vector2(0.0, 1.0), Vector2(4.0, sd))

	_fire_mesh = st.commit()
	return _fire_mesh


func _push_fire_vert(st: SurfaceTool, v: Vector3, uv: Vector2, uv2: Vector2) -> void:
	st.set_uv(uv)
	st.set_uv2(uv2)
	st.set_normal(Vector3.UP)
	st.add_vertex(v)


## Chunky bed of glowing ember lumps matching f1_fire_coals.gdshader (UV2.x = seed, UV.y = height).
func _get_coals_mesh() -> ArrayMesh:
	if _coals_mesh != null:
		return _coals_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 44011
	for i: int in range(9):
		var ang: float = float(i) * (TAU / 9.0) + rng.randf_range(-0.2, 0.2)
		var rad: float = 0.08 if i == 0 else rng.randf_range(0.28, 0.72)
		var center := Vector3(cos(ang) * rad, rng.randf_range(-0.04, 0.08), sin(ang) * rad)
		var rx: float = rng.randf_range(0.20, 0.34)
		var ry: float = rng.randf_range(0.14, 0.24)
		var rz: float = rng.randf_range(0.20, 0.32)
		var lump_seed: float = rng.randf_range(0.05, 0.98)
		_append_coal_lump(st, center, Vector3(rx, ry, rz), lump_seed)
	_coals_mesh = st.commit()
	return _coals_mesh


func _append_coal_lump(st: SurfaceTool, c: Vector3, half_ext: Vector3, seed_val: float) -> void:
	var b := BoxMesh.new()
	b.size = half_ext * 2.0
	var arr: Array = b.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array
	for ii: int in range(idxs.size()):
		var vi: int = idxs[ii]
		var lv: Vector3 = verts[vi]
		var uv_y: float = clampf((lv.y / maxf(half_ext.y, 0.01)) * 0.5 + 0.5, 0.0, 1.0)
		st.set_normal(norms[vi])
		st.set_uv(Vector2(0.5, uv_y))
		st.set_uv2(Vector2(seed_val, 0.0))
		st.add_vertex(c + lv)


func _make_box_mesh(sz: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = sz
	return m


func _make_cylinder_mesh(top_r: float, bottom_r: float, height: float, segs: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bottom_r
	m.height = height
	m.radial_segments = segs
	return m


func _make_torus_mesh(inner_r: float, outer_r: float, rings: int) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner_r
	m.outer_radius = outer_r
	m.rings = rings
	m.ring_segments = 12
	return m


func _make_octahedron_prism(radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hh: float = height * 0.5
	var top := Vector3(0.0, hh, 0.0)
	var bot := Vector3(0.0, -hh, 0.0)
	var ring: Array[Vector3] = [
		Vector3(radius, 0.0, 0.0),
		Vector3(0.0, 0.0, radius),
		Vector3(-radius, 0.0, 0.0),
		Vector3(0.0, 0.0, -radius),
	]
	for i: int in range(4):
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		var n_top: Vector3 = (b - top).cross(a - top).normalized()
		st.set_normal(n_top)
		st.add_vertex(top)
		st.add_vertex(b)
		st.add_vertex(a)

		var n_bot: Vector3 = (a - bot).cross(b - bot).normalized()
		st.set_normal(n_bot)
		st.add_vertex(bot)
		st.add_vertex(a)
		st.add_vertex(b)
	return st.commit()


func _add_mesh_node(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, local_pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = local_pos
	parent.add_child(mi)
	return mi


func _add_box_collider(parent: Node3D, col_name: String, sz: Vector3, local_pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = col_name
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	cs.shape = box
	cs.position = local_pos
	body.add_child(cs)
	parent.add_child(body)


func _add_cylinder_collider(parent: Node3D, col_name: String, radius: float, height: float, local_pos: Vector3) -> void:
	var body: StaticBody3D = parent if parent is StaticBody3D else StaticBody3D.new()
	if body != parent:
		body.name = col_name
	var cs := CollisionShape3D.new()
	cs.name = col_name + "Shape"
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	cs.shape = cyl
	cs.position = local_pos
	body.add_child(cs)
	if body != parent:
		parent.add_child(body)


func _on_boss_altar_activated(boss_id: String, summon_item: String, summon_count: int, altar_node: Node3D) -> void:
	boss_altar_interacted.emit(boss_id, summon_item, summon_count, altar_node)


func _on_relic_shrine_claimed(shrine_id: String, item_id: String, count: int) -> void:
	_claimed_shrines[shrine_id] = true
	relic_shrine_claimed.emit(shrine_id, item_id, count)


func _add_canopy_shaft(
	parent: Node3D,
	node_name: String,
	local_pos: Vector3,
	color: Color,
	energy: float = 7.5,
	spot_range: float = 55.0,
	spot_angle: float = 30.0,
	priority: int = 8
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
	_lights.append(s)
	_register_light(s, priority, false)
	if _stats.has("lights"):
		_stats["lights"] = int(_stats["lights"]) + 1
	return s


func _register_light(light: Light3D, priority: int, wants_shadow: bool) -> void:
	if _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("register_light"):
		_light_mgr.call("register_light", light, priority, wants_shadow)


func _unregister_all_lights() -> void:
	if _light_mgr != null and is_instance_valid(_light_mgr) and _light_mgr.has_method("unregister_light"):
		for lv: Variant in _lights:
			if is_instance_valid(lv) and lv is Light3D:
				_light_mgr.call("unregister_light", lv)


func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t: Texture2D = load(path) as Texture2D
		_tex_cache[path] = t
		return t
	push_warning("PoiGilded: missing texture %s" % path)
	return null


func _load_shader(path: String) -> Shader:
	if _shader_cache.has(path):
		return _shader_cache[path] as Shader
	if ResourceLoader.exists(path):
		var s: Shader = load(path) as Shader
		_shader_cache[path] = s
		return s
	push_warning("PoiGilded: missing shader %s" % path)
	return null


func _load_packed(path: String) -> PackedScene:
	if _packed_cache.has(path):
		return _packed_cache[path] as PackedScene
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path) as PackedScene
		_packed_cache[path] = ps
		return ps
	push_warning("PoiGilded: missing GLB %s" % path)
	return null
