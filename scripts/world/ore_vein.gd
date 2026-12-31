class_name OreVein
extends StaticBody3D

## Mineable stone outcrop, flint node, glowing crystal cluster, or tier-gated
## ore vein for Abyssal Vale.
##
## Uses strictly Abyss Venture Slime Style shaders (anime_cel.gdshader with
## map_mode = 2 triplanar tiling, f1_crystal_cartoon.gdshader with
## base_blend_h = 0.0). Zero StandardMaterial3D, zero black outlines.

signal vein_depleted(node_id: String)
signal vein_damaged(node_id: String, stage_index: int, drops: Array[Dictionary], hit_pos: Vector3)
signal vein_hit_blocked(node_id: String, required_tier: int, tool_tier: int, message: String)

const SHADER_CEL_PATH: String = "res://shaders/anime_cel.gdshader"
const SHADER_CRYSTAL_PATH: String = "res://shaders/f1_crystal_cartoon.gdshader"
const NOISE_TEX_PATH: String = "res://assets/textures/floor1/f1_shared_noise.png"
const STONE_TEX_E_PATH: String = "res://assets/textures/stratum_e/e_loose_stone.png"
const STONE_TEX_D_PATH: String = "res://assets/textures/stratum_d/d_wall_albedo.png"
const WORLD_DROP_SCRIPT_PATH: String = "res://scripts/systems/world_drop.gd"

const MODEL_CLIFF_S: String = "res://assets/models/arena/terraced/T_CliffRock_S.glb"
const MODEL_CLIFF_M: String = "res://assets/models/arena/terraced/T_CliffRock_M.glb"
const MODEL_CLIFF_L: String = "res://assets/models/arena/terraced/T_CliffRock_L.glb"
const MODEL_CRYSTAL: String = "res://assets/models/arena/terraced/T_CrystalCluster.glb"
const MODEL_COLOSSUS_BOULDER: String = "res://assets/models/v3/aether_colossus/SM_ColossusBoulder_v3.glb"
const MODEL_ORE_CHUNK: String = "res://assets/models/v3/f_ore_chunk_pickup/f_ore_chunk_pickup.glb"
const MODEL_SILVER_CHUNK: String = "res://assets/models/v3/e_aether_silver_ore_chunk_pickup/e_aether_silver_ore_chunk_pickup.glb"

const TOTAL_STAGES: int = 3
const FLASH_DURATION_S: float = 0.18
const JOLT_DURATION_S: float = 0.16

const VEIN_SPECS: Dictionary = {
	"flint": {
		"required_tier": Contracts.ToolTier.HAND,
		"hp": 45.0,
		"model": MODEL_CLIFF_S,
		"scale": 0.42,
		"sink": 0.24,
		"col_radius": 0.52,
		"col_height": 0.82,
		"stone_tint": Color(0.60, 0.65, 0.72, 1.0),
		"stone_tex": "e",
		"rim_color": Color(0.76, 0.88, 0.96, 1.0),
		"rim_intensity": 0.18,
		"gloss": 0.16,
		"matte_shine": 0.35,
		"has_crystal": false,
		"has_ore_nuggets": false,
		"has_light": false,
		"harvest_kind": Contracts.HarvestKind.STONE,
		"yields": [
			{"item_id": "flint", "count": 2},
			{"item_id": "stone", "count": 1},
		],
	},
	"stone": {
		"required_tier": Contracts.ToolTier.HAND,
		"hp": 90.0,
		"model": MODEL_CLIFF_M,
		"scale": 0.58,
		"sink": 0.32,
		"col_radius": 1.05,
		"col_height": 1.65,
		"stone_tint": Color(0.74, 0.78, 0.82, 1.0),
		"stone_tex": "e",
		"rim_color": Color(0.72, 0.88, 0.96, 1.0),
		"rim_intensity": 0.14,
		"gloss": 0.0,
		"matte_shine": 0.0,
		"has_crystal": false,
		"has_ore_nuggets": false,
		"has_light": false,
		"harvest_kind": Contracts.HarvestKind.STONE,
		"yields": [
			{"item_id": "stone", "count": 3},
		],
	},
	"copper": {
		"required_tier": Contracts.ToolTier.FLINT,
		"hp": 135.0,
		"model": MODEL_CLIFF_M,
		"scale": 0.70,
		"sink": 0.34,
		"col_radius": 1.25,
		"col_height": 1.95,
		"stone_tint": Color(0.68, 0.62, 0.58, 1.0),
		"stone_tex": "e",
		"nugget_model": MODEL_ORE_CHUNK,
		"nugget_tint": Color(0.88, 0.56, 0.30, 1.0),
		"nugget_gloss": 0.72,
		"rim_color": Color(0.95, 0.68, 0.38, 1.0),
		"rim_intensity": 0.34,
		"gloss": 0.0,
		"matte_shine": 0.0,
		"has_crystal": false,
		"has_ore_nuggets": true,
		"has_light": false,
		"harvest_kind": Contracts.HarvestKind.ORE,
		"yields": [
			{"item_id": "copper_ore", "count": 3},
			{"item_id": "stone", "count": 2},
		],
	},
	"aether_silver": {
		"required_tier": Contracts.ToolTier.AETHER,
		"hp": 195.0,
		"model": MODEL_COLOSSUS_BOULDER,
		"scale": 1.75,
		"sink": 0.30,
		"col_radius": 0.92,
		"col_height": 1.48,
		"stone_tint": Color(0.62, 0.74, 0.84, 1.0),
		"stone_tex": "e",
		"nugget_model": MODEL_SILVER_CHUNK,
		"nugget_tint": Color(0.76, 0.95, 1.0, 1.0),
		"nugget_gloss": 0.78,
		"rim_color": Color(0.62, 0.95, 1.0, 1.0),
		"rim_intensity": 0.42,
		"gloss": 0.0,
		"matte_shine": 0.0,
		"has_crystal": true,
		"has_ore_nuggets": true,
		"crystal_deep": Color(0.14, 0.46, 0.64, 1.0),
		"crystal_mid": Color(0.42, 0.82, 0.92, 1.0),
		"crystal_bright": Color(0.74, 0.96, 1.0, 1.0),
		"crystal_core": Color(0.88, 1.0, 1.0, 1.0),
		"crystal_energy": 1.25,
		"has_light": true,
		"light_color": Color(0.54, 0.92, 1.0, 1.0),
		"light_energy": 1.45,
		"light_range": 11.0,
		"harvest_kind": Contracts.HarvestKind.ORE,
		"yields": [
			{"item_id": "aether_silver_ore", "count": 3},
			{"item_id": "stone", "count": 1},
		],
	},
	"luminous_crystal": {
		"required_tier": Contracts.ToolTier.AETHER,
		"hp": 150.0,
		"model": MODEL_CRYSTAL,
		"scale": 0.56,
		"sink": 0.30,
		"col_radius": 0.98,
		"col_height": 2.85,
		"stone_tint": Color(0.50, 0.64, 0.72, 1.0),
		"stone_tex": "e",
		"rim_color": Color(0.38, 0.96, 0.96, 1.0),
		"rim_intensity": 0.38,
		"gloss": 0.0,
		"matte_shine": 0.0,
		"has_crystal": true,
		"has_ore_nuggets": false,
		"crystal_deep": Color(0.06, 0.30, 0.46, 1.0),
		"crystal_mid": Color(0.14, 0.70, 0.80, 1.0),
		"crystal_bright": Color(0.42, 0.94, 0.98, 1.0),
		"crystal_core": Color(0.76, 1.0, 1.0, 1.0),
		"crystal_energy": 1.45,
		"has_light": true,
		"light_color": Color(0.30, 0.92, 0.96, 1.0),
		"light_energy": 1.80,
		"light_range": 12.5,
		"harvest_kind": Contracts.HarvestKind.CRYSTAL,
		"yields": [
			{"item_id": "aether_crystal", "count": 2},
			{"item_id": "crystal_dust", "count": 2},
		],
	},
	"sunsteel": {
		"required_tier": Contracts.ToolTier.SUNSTEEL,
		"hp": 270.0,
		"model": MODEL_COLOSSUS_BOULDER,
		"scale": 1.90,
		"sink": 0.32,
		"col_radius": 1.02,
		"col_height": 1.62,
		"stone_tint": Color(0.78, 0.66, 0.50, 1.0),
		"stone_tex": "d",
		"nugget_model": MODEL_ORE_CHUNK,
		"nugget_tint": Color(0.96, 0.68, 0.28, 1.0),
		"nugget_gloss": 0.80,
		"rim_color": Color(1.0, 0.76, 0.34, 1.0),
		"rim_intensity": 0.45,
		"gloss": 0.0,
		"matte_shine": 0.0,
		"has_crystal": true,
		"has_ore_nuggets": true,
		"crystal_deep": Color(0.48, 0.24, 0.08, 1.0),
		"crystal_mid": Color(0.86, 0.52, 0.16, 1.0),
		"crystal_bright": Color(1.0, 0.82, 0.40, 1.0),
		"crystal_core": Color(1.0, 0.94, 0.68, 1.0),
		"crystal_energy": 1.30,
		"has_light": true,
		"light_color": Color(1.0, 0.70, 0.28, 1.0),
		"light_energy": 1.55,
		"light_range": 11.5,
		"harvest_kind": Contracts.HarvestKind.ORE,
		"yields": [
			{"item_id": "sunsteel_ore", "count": 3},
			{"item_id": "stone", "count": 1},
		],
	},
	"obsidian_gold": {
		"required_tier": Contracts.ToolTier.SUNSTEEL,
		"hp": 300.0,
		"model": MODEL_CLIFF_L,
		"scale": 0.52,
		"sink": 0.36,
		"col_radius": 1.38,
		"col_height": 2.05,
		"stone_tint": Color(0.36, 0.38, 0.50, 1.0),
		"stone_tex": "e",
		"nugget_model": MODEL_ORE_CHUNK,
		"nugget_tint": Color(0.88, 0.68, 0.26, 1.0),
		"nugget_gloss": 0.82,
		"rim_color": Color(0.94, 0.74, 0.30, 1.0),
		"rim_intensity": 0.42,
		"gloss": 0.22,
		"matte_shine": 0.45,
		"has_crystal": false,
		"has_ore_nuggets": true,
		"has_light": false,
		"harvest_kind": Contracts.HarvestKind.ORE,
		"yields": [
			{"item_id": "obsidian_gold", "count": 2},
			{"item_id": "stone", "count": 2},
		],
	},
}

var node_id: String = ""
var vein_kind: String = "stone"
var biome_id: int = Contracts.BiomeId.HOLLOWS
var required_tier: int = Contracts.ToolTier.HAND
var hp: float = 90.0
var max_hp: float = 90.0
var yields_per_stage: Array[Dictionary] = []
var stages_left: int = TOTAL_STAGES
var is_depleted: bool = false
var auto_spawn_drops: bool = true

var _visual_root: Node3D = null
var _collision_shape: CollisionShape3D = null
var _light: OmniLight3D = null
var _light_budget: Node = null
var _light_registered: bool = false
var _flash_meshes: Array[MeshInstance3D] = []
var _base_scale: Vector3 = Vector3.ONE
var _base_light_energy: float = 0.0
var _flash_timer: float = 0.0
var _blocked_flash: bool = false
var _jolt_timer: float = 0.0
var _preferred_harvest_kind: int = Contracts.HarvestKind.ORE
var _rng_seed: int = 0
var _world_drop_script: GDScript = null
var _world_drop_checked: bool = false

# Shared immutable shader material caches so veins of the same kind share draw state.
static var _cel_shader_cache: Shader = null
static var _crystal_shader_cache: Shader = null
static var _noise_tex_cache: Texture2D = null
static var _stone_tex_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _scene_cache: Dictionary = {}


func _init() -> void:
	collision_layer = 1
	collision_mask = 0
	add_to_group(Contracts.GRP_HARVEST)
	set_process(false)


func _ready() -> void:
	if not is_in_group(Contracts.GRP_HARVEST):
		add_to_group(Contracts.GRP_HARVEST)


func _exit_tree() -> void:
	_unregister_light()


func setup(
	p_node_id: String,
	p_vein_kind: String,
	p_biome_id: int,
	p_seed: int = 0,
	p_light_budget: Node = null,
	attach_light: bool = true
) -> void:
	node_id = p_node_id
	vein_kind = p_vein_kind if VEIN_SPECS.has(p_vein_kind) else "stone"
	biome_id = p_biome_id
	_rng_seed = p_seed
	_light_budget = p_light_budget

	var spec: Dictionary = VEIN_SPECS[vein_kind]
	required_tier = int(spec["required_tier"])
	max_hp = float(spec["hp"])
	hp = max_hp
	stages_left = TOTAL_STAGES
	is_depleted = false
	_preferred_harvest_kind = int(spec["harvest_kind"])

	yields_per_stage.clear()
	var spec_yields: Array = spec["yields"]
	for entry in spec_yields:
		var d: Dictionary = entry
		yields_per_stage.append({
			"item_id": String(d["item_id"]),
			"count": int(d["count"]),
		})

	name = node_id if not node_id.is_empty() else "OreVein_%s" % vein_kind
	set_meta("node_id", node_id)
	set_meta("vein_kind", vein_kind)
	set_meta("required_tier", required_tier)
	set_meta("harvest_kind", _preferred_harvest_kind)

	_clear_children()
	_build_visuals(spec, attach_light)
	_build_collision(spec)


func get_light() -> OmniLight3D:
	return _light


func get_spec() -> Dictionary:
	if VEIN_SPECS.has(vein_kind):
		return (VEIN_SPECS[vein_kind] as Dictionary).duplicate(true)
	return (VEIN_SPECS["stone"] as Dictionary).duplicate(true)


func apply_hit(damage_packet: Dictionary) -> Dictionary:
	if is_depleted or stages_left <= 0:
		return {
			"hit": false,
			"blocked_tier": false,
			"depleted": true,
			"node_id": node_id,
			"damage": 0.0,
			"hp": 0.0,
			"max_hp": max_hp,
			"stages_left": 0,
			"drops": [],
			"message": "",
		}

	var tool_tier: int = int(damage_packet.get("tool_tier", Contracts.ToolTier.HAND))
	var hit_pos: Vector3 = damage_packet.get("hit_pos", _safe_world_origin())
	if tool_tier < required_tier:
		var msg: String = "Requires Tier %d Pickaxe" % required_tier
		_trigger_flash(true)
		_jolt_timer = JOLT_DURATION_S * 0.65
		set_process(true)
		vein_hit_blocked.emit(node_id, required_tier, tool_tier, msg)
		return {
			"hit": false,
			"blocked_tier": true,
			"depleted": false,
			"node_id": node_id,
			"required_tier": required_tier,
			"tool_tier": tool_tier,
			"damage": 0.0,
			"hp": hp,
			"max_hp": max_hp,
			"stages_left": stages_left,
			"drops": [],
			"message": msg,
		}

	var raw_amount: float = float(damage_packet.get("amount", 0.0))
	if not is_finite(raw_amount) or raw_amount <= 0.0:
		return {
			"hit": false,
			"blocked_tier": false,
			"depleted": false,
			"node_id": node_id,
			"damage": 0.0,
			"hp": hp,
			"max_hp": max_hp,
			"stages_left": stages_left,
			"drops": [],
			"message": "",
		}

	var pkt_kind: int = int(damage_packet.get("harvest_kind", -1))
	var mult: float = 1.0
	if pkt_kind == _preferred_harvest_kind:
		mult = 1.25
	elif pkt_kind == Contracts.HarvestKind.ORE and _preferred_harvest_kind == Contracts.HarvestKind.CRYSTAL:
		mult = 1.15
	elif pkt_kind == Contracts.HarvestKind.ORE and _preferred_harvest_kind == Contracts.HarvestKind.STONE:
		mult = 1.15

	var applied_dmg: float = raw_amount * mult
	if max_hp <= 0.0:
		max_hp = maxf(hp, applied_dmg)
	hp = maxf(0.0, hp - applied_dmg)

	var target_stages_left: int = 0
	if hp > 0.0001 and max_hp > 0.0:
		target_stages_left = clampi(int(ceil((hp / max_hp) * float(TOTAL_STAGES))), 1, TOTAL_STAGES)

	var stage_drops: Array[Dictionary] = []
	var stages_broken: int = maxi(0, stages_left - target_stages_left)
	if stages_broken > 0:
		stages_left = target_stages_left
		for _s in range(stages_broken):
			for item_entry in yields_per_stage:
				var stack: Dictionary = {
					"item_id": String(item_entry.get("item_id", "stone")),
					"count": int(item_entry.get("count", 1)),
				}
				stage_drops.append(stack)
		_apply_stage_scale()
		if auto_spawn_drops and not stage_drops.is_empty():
			_spawn_world_drops(stage_drops, hit_pos)
		vein_damaged.emit(node_id, stages_left, stage_drops, hit_pos)

	_trigger_flash(false)
	_jolt_timer = JOLT_DURATION_S
	set_process(true)

	var just_depleted: bool = hp <= 0.0001 or stages_left <= 0
	if just_depleted:
		_complete_depletion(true)

	return {
		"hit": true,
		"blocked_tier": false,
		"depleted": just_depleted,
		"node_id": node_id,
		"required_tier": required_tier,
		"tool_tier": tool_tier,
		"damage": applied_dmg,
		"hp": hp,
		"max_hp": max_hp,
		"stages_left": stages_left,
		"stages_broken": stages_broken,
		"drops": stage_drops,
		"message": "",
	}


func force_deplete() -> void:
	if is_depleted:
		return
	hp = 0.0
	stages_left = 0
	_complete_depletion(false)


func register_light_with_budget(budget_mgr: Node) -> void:
	if _light == null or not is_instance_valid(_light) or budget_mgr == null:
		return
	if _light_registered and _light_budget == budget_mgr:
		return
	_unregister_light()
	_light_budget = budget_mgr
	if _light_budget.has_method("register_light"):
		_light_budget.call("register_light", _light, 1, false)
		_light_registered = true


func _process(delta: float) -> void:
	var still_busy: bool = false

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		var t: float = _flash_timer / FLASH_DURATION_S
		if _blocked_flash:
			_apply_signal_param(t * 0.85, Color(0.56, 0.82, 1.0, 1.0))
			_apply_hit_flash_param(t * 0.25)
		else:
			_apply_hit_flash_param(t)
			_apply_signal_param(0.0, Color.WHITE)
		if _flash_timer > 0.0:
			still_busy = true
		else:
			_apply_hit_flash_param(0.0)
			_apply_signal_param(0.0, Color.WHITE)

	if _jolt_timer > 0.0:
		_jolt_timer = maxf(0.0, _jolt_timer - delta)
		if _visual_root != null and is_instance_valid(_visual_root) and not is_depleted:
			var jt: float = _jolt_timer / JOLT_DURATION_S
			var stage_s: float = _stage_scale_factor()
			var wobble: float = sin(jt * TAU * 2.5) * jt * 0.08
			_visual_root.scale = _base_scale * Vector3(
				stage_s * (1.0 + wobble),
				stage_s * (1.0 - wobble * 0.75),
				stage_s * (1.0 + wobble)
			)
		if _jolt_timer > 0.0:
			still_busy = true
		elif _visual_root != null and is_instance_valid(_visual_root) and not is_depleted:
			_visual_root.scale = _base_scale * _stage_scale_factor()

	if not still_busy:
		set_process(false)


func _complete_depletion(emit_sig: bool) -> void:
	is_depleted = true
	collision_layer = 0
	collision_mask = 0
	if _collision_shape != null and is_instance_valid(_collision_shape):
		_collision_shape.disabled = true
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.visible = false
	if _light != null and is_instance_valid(_light):
		_light.visible = false
		_light.light_energy = 0.0
	_unregister_light()
	_flash_timer = 0.0
	_jolt_timer = 0.0
	_apply_hit_flash_param(0.0)
	_apply_signal_param(0.0, Color.WHITE)
	set_process(false)
	if emit_sig:
		vein_depleted.emit(node_id)


func _unregister_light() -> void:
	if _light_registered and _light_budget != null and is_instance_valid(_light_budget) and _light != null and is_instance_valid(_light):
		if _light_budget.has_method("unregister_light"):
			_light_budget.call("unregister_light", _light)
	_light_registered = false


func _trigger_flash(is_blocked: bool) -> void:
	_blocked_flash = is_blocked
	_flash_timer = FLASH_DURATION_S
	if is_blocked:
		_apply_hit_flash_param(0.25)
		_apply_signal_param(0.85, Color(0.56, 0.82, 1.0, 1.0))
	else:
		_apply_hit_flash_param(1.0)
		_apply_signal_param(0.0, Color.WHITE)


func _apply_hit_flash_param(amount: float) -> void:
	for mi in _flash_meshes:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter("inst_hit_flash", amount)


func _apply_signal_param(amount: float, color: Color) -> void:
	var c_val: Color = Color(color.r, color.g, color.b, 1.0 if amount > 0.001 else 0.0)
	for mi in _flash_meshes:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter("inst_signal", amount)
			mi.set_instance_shader_parameter("inst_signal_color", c_val)


func _stage_scale_factor() -> float:
	match stages_left:
		3:
			return 1.0
		2:
			return 0.82
		1:
			return 0.62
		_:
			return 0.1


func _apply_stage_scale() -> void:
	var s: float = _stage_scale_factor()
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.scale = _base_scale * s
		if stages_left == 2:
			_visual_root.rotation.z = 0.06
		elif stages_left == 1:
			_visual_root.rotation.z = -0.10
			_visual_root.rotation.x = 0.07
	if _light != null and is_instance_valid(_light):
		_light.light_energy = _base_light_energy * lerpf(0.35, 1.0, float(stages_left) / float(TOTAL_STAGES))


func _build_visuals(spec: Dictionary, attach_light: bool) -> void:
	_flash_meshes.clear()
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _rng_seed if _rng_seed != 0 else hash([node_id, vein_kind, biome_id])

	var base_s: float = float(spec["scale"]) * rng.randf_range(0.92, 1.12)
	_base_scale = Vector3(
		base_s * rng.randf_range(0.92, 1.08),
		base_s * rng.randf_range(0.90, 1.12),
		base_s * rng.randf_range(0.92, 1.08)
	)
	_visual_root.scale = _base_scale
	_visual_root.rotation.y = rng.randf_range(0.0, TAU)

	var model_path: String = String(spec["model"])
	var model_node: Node = _instantiate_model(model_path)

	var stone_mat: ShaderMaterial = _get_stone_cel_material(vein_kind, spec)
	var crystal_mat: ShaderMaterial = null
	if bool(spec.get("has_crystal", false)):
		crystal_mat = _get_crystal_material(vein_kind, biome_id, spec)

	if model_node != null:
		_visual_root.add_child(model_node)
		_skin_model_recursive(model_node, stone_mat, crystal_mat)
	else:
		# Clean Slime-Style sculpted fallback rock (never StandardMaterial3D).
		var fallback_mi: MeshInstance3D = MeshInstance3D.new()
		var ico: SphereMesh = SphereMesh.new()
		ico.radius = 0.72
		ico.height = 1.25
		ico.radial_segments = 10
		ico.rings = 6
		fallback_mi.mesh = ico
		fallback_mi.material_override = stone_mat
		fallback_mi.position = Vector3(0.0, 0.35, 0.0)
		_visual_root.add_child(fallback_mi)
		_flash_meshes.append(fallback_mi)

	# Embed distinct ore nugget outcrops on metal-bearing veins so players read tier from afar.
	if bool(spec.get("has_ore_nuggets", false)):
		var nugget_path: String = String(spec.get("nugget_model", MODEL_ORE_CHUNK))
		var nugget_mat: ShaderMaterial = _get_nugget_cel_material(vein_kind, spec)
		var nugget_count: int = 4 if vein_kind != "obsidian_gold" else 5
		var col_r: float = float(spec["col_radius"]) / maxf(base_s, 0.1)
		var col_h: float = float(spec["col_height"]) / maxf(base_s, 0.1)
		for i in range(nugget_count):
			var nugget: Node = _instantiate_model(nugget_path)
			var n_holder: Node3D = Node3D.new()
			var ang: float = (float(i) / float(nugget_count)) * TAU + rng.randf_range(-0.4, 0.4)
			var rad: float = col_r * rng.randf_range(0.55, 0.85)
			n_holder.position = Vector3(cos(ang) * rad, col_h * rng.randf_range(0.24, 0.68), sin(ang) * rad)
			n_holder.rotation = Vector3(rng.randf_range(-0.5, 0.5), ang, rng.randf_range(-0.5, 0.5))
			var ns: float = (0.36 / maxf(base_s, 0.25)) * rng.randf_range(0.75, 1.25)
			n_holder.scale = Vector3.ONE * ns
			if nugget != null:
				n_holder.add_child(nugget)
				_skin_nugget_recursive(nugget, nugget_mat)
			else:
				var nb: MeshInstance3D = MeshInstance3D.new()
				var bm: BoxMesh = BoxMesh.new()
				bm.size = Vector3(0.45, 0.35, 0.42)
				nb.mesh = bm
				nb.material_override = nugget_mat
				n_holder.add_child(nb)
				_flash_meshes.append(nb)
			_visual_root.add_child(n_holder)

	# Optional dim glowing OmniLight3D for organic subterranean fog illumination.
	if attach_light and bool(spec.get("has_light", false)):
		_light = OmniLight3D.new()
		_light.name = "VeinGlow"
		_light.light_color = spec.get("light_color", Color(0.42, 0.90, 1.0, 1.0))
		_base_light_energy = float(spec.get("light_energy", 1.4))
		_light.light_energy = _base_light_energy
		_light.omni_range = float(spec.get("light_range", 11.0))
		_light.omni_attenuation = 1.4
		_light.shadow_enabled = false
		_light.distance_fade_enabled = true
		_light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
		_light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
		var lh: float = float(spec["col_height"]) * 0.65
		_light.position = Vector3(0.0, maxf(1.2, lh), 0.0)
		add_child(_light)
		if _light_budget != null and is_instance_valid(_light_budget):
			register_light_with_budget(_light_budget)


func _build_collision(spec: Dictionary) -> void:
	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "CollisionShape3D"
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = float(spec["col_radius"])
	cyl.height = float(spec["col_height"])
	_collision_shape.shape = cyl
	_collision_shape.position = Vector3(0.0, cyl.height * 0.42, 0.0)
	add_child(_collision_shape)


func _skin_model_recursive(node: Node, stone_mat: ShaderMaterial, crystal_mat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var lname: String = mi.name.to_lower()
		var is_crystal_mesh: bool = lname.contains("crystal") or lname.contains("shard") or lname.contains("rune")
		if mi.mesh != null:
			var scount: int = mi.mesh.get_surface_count()
			for s in range(scount):
				var src_mat: Material = mi.mesh.surface_get_material(s)
				var mat_name: String = src_mat.resource_name.to_lower() if src_mat != null else ""
				if mat_name.contains("crystal") or mat_name.contains("rune"):
					is_crystal_mesh = true
			if is_crystal_mesh and crystal_mat != null:
				mi.material_override = crystal_mat
			else:
				mi.material_override = stone_mat
				_flash_meshes.append(mi)
	for child in node.get_children():
		_skin_model_recursive(child, stone_mat, crystal_mat)


func _skin_nugget_recursive(node: Node, nugget_mat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.material_override = nugget_mat
		_flash_meshes.append(mi)
	for child in node.get_children():
		_skin_nugget_recursive(child, nugget_mat)


func _spawn_world_drops(drops: Array[Dictionary], hit_pos: Vector3) -> void:
	if not is_inside_tree():
		return
	var host: Node = get_parent()
	if host == null or not is_instance_valid(host):
		return
	if not _world_drop_checked:
		_world_drop_checked = true
		if ResourceLoader.exists(WORLD_DROP_SCRIPT_PATH):
			var res: Resource = load(WORLD_DROP_SCRIPT_PATH)
			if res is GDScript:
				_world_drop_script = res as GDScript
	if _world_drop_script == null:
		return

	var base_origin: Vector3 = hit_pos if hit_pos.length_squared() > 0.001 else global_position + Vector3(0.0, 1.0, 0.0)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([node_id, stages_left, drops.size()])
	for i in range(drops.size()):
		var entry: Dictionary = drops[i]
		var inst: Object = _world_drop_script.new()
		if not (inst is Node3D):
			continue
		var drop_node: Node3D = inst as Node3D
		var ang: float = rng.randf_range(0.0, TAU)
		var off: Vector3 = Vector3(cos(ang) * 0.65, 0.55 + float(i) * 0.15, sin(ang) * 0.65)
		host.add_child(drop_node)
		if drop_node.has_method("setup"):
			drop_node.call("setup", String(entry["item_id"]), int(entry["count"]), 1, base_origin + off)
		else:
			drop_node.global_position = base_origin + off


func _clear_children() -> void:
	_unregister_light()
	_light = null
	_visual_root = null
	_collision_shape = null
	_flash_meshes.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()


func _safe_world_origin() -> Vector3:
	if is_inside_tree():
		return global_position
	return position


static func _instantiate_model(path: String) -> Node:
	if path.is_empty():
		return null
	var ps: PackedScene = null
	if _scene_cache.has(path):
		ps = _scene_cache[path] as PackedScene
	elif ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is PackedScene:
			ps = res as PackedScene
			_scene_cache[path] = ps
	if ps == null:
		return null
	return ps.instantiate()


static func _get_cel_shader() -> Shader:
	if _cel_shader_cache == null and ResourceLoader.exists(SHADER_CEL_PATH):
		_cel_shader_cache = load(SHADER_CEL_PATH) as Shader
	return _cel_shader_cache


static func _get_crystal_shader() -> Shader:
	if _crystal_shader_cache == null and ResourceLoader.exists(SHADER_CRYSTAL_PATH):
		_crystal_shader_cache = load(SHADER_CRYSTAL_PATH) as Shader
	return _crystal_shader_cache


static func _get_noise_tex() -> Texture2D:
	if _noise_tex_cache == null and ResourceLoader.exists(NOISE_TEX_PATH):
		_noise_tex_cache = load(NOISE_TEX_PATH) as Texture2D
	return _noise_tex_cache


static func _get_stone_tex(tag: String) -> Texture2D:
	if _stone_tex_cache.has(tag):
		return _stone_tex_cache[tag] as Texture2D
	var p: String = STONE_TEX_D_PATH if tag == "d" else STONE_TEX_E_PATH
	var tex: Texture2D = null
	if ResourceLoader.exists(p):
		tex = load(p) as Texture2D
		_stone_tex_cache[tag] = tex
	return tex


static func _get_stone_cel_material(kind: String, spec: Dictionary) -> ShaderMaterial:
	var key: String = "vein_stone_%s" % kind
	if _mat_cache.has(key):
		return _mat_cache[key] as ShaderMaterial
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = _get_cel_shader()
	var tex_tag: String = String(spec.get("stone_tex", "e"))
	var stex: Texture2D = _get_stone_tex(tex_tag)
	m.set_shader_parameter("base_color", spec.get("stone_tint", Color(0.74, 0.78, 0.82, 1.0)))
	if stex != null:
		m.set_shader_parameter("use_texture", true)
		m.set_shader_parameter("albedo_tex", stex)
	else:
		m.set_shader_parameter("use_texture", false)
	m.set_shader_parameter("map_mode", 2)
	m.set_shader_parameter("map_tile", 0.55)
	m.set_shader_parameter("albedo_saturation", 0.92)
	m.set_shader_parameter("gloss", float(spec.get("gloss", 0.0)))
	m.set_shader_parameter("matte_shine", float(spec.get("matte_shine", 0.0)))
	m.set_shader_parameter("self_glow", 0.14)
	m.set_shader_parameter("edge_strength", 0.40)
	m.set_shader_parameter("under_fade", 0.28)
	m.set_shader_parameter("rim_color", spec.get("rim_color", Color(0.72, 0.94, 1.0, 1.0)))
	m.set_shader_parameter("rim_intensity", float(spec.get("rim_intensity", 0.15)))
	_mat_cache[key] = m
	return m


static func _get_nugget_cel_material(kind: String, spec: Dictionary) -> ShaderMaterial:
	var key: String = "vein_nugget_%s" % kind
	if _mat_cache.has(key):
		return _mat_cache[key] as ShaderMaterial
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = _get_cel_shader()
	m.set_shader_parameter("base_color", spec.get("nugget_tint", Color(0.88, 0.62, 0.30, 1.0)))
	m.set_shader_parameter("use_texture", false)
	m.set_shader_parameter("albedo_saturation", 1.05)
	m.set_shader_parameter("gloss", float(spec.get("nugget_gloss", 0.72)))
	m.set_shader_parameter("highlight_size", Vector2(0.22, 0.11))
	m.set_shader_parameter("self_glow", 0.22 if kind in ["aether_silver", "sunsteel"] else 0.15)
	m.set_shader_parameter("edge_strength", 0.46)
	m.set_shader_parameter("under_fade", 0.24)
	m.set_shader_parameter("rim_color", spec.get("rim_color", Color(0.85, 0.95, 1.0, 1.0)))
	m.set_shader_parameter("rim_intensity", 0.40)
	_mat_cache[key] = m
	return m


static func _get_crystal_material(kind: String, p_biome_id: int, spec: Dictionary) -> ShaderMaterial:
	var key: String = "vein_crys_%s_%d" % [kind, p_biome_id]
	if _mat_cache.has(key):
		return _mat_cache[key] as ShaderMaterial
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = _get_crystal_shader()
	var ntex: Texture2D = _get_noise_tex()
	if ntex != null:
		m.set_shader_parameter("noise_tex", ntex)

	var deep_c: Color = spec.get("crystal_deep", Color(0.06, 0.30, 0.46, 1.0))
	var mid_c: Color = spec.get("crystal_mid", Color(0.14, 0.70, 0.80, 1.0))
	var bright_c: Color = spec.get("crystal_bright", Color(0.42, 0.94, 0.98, 1.0))
	var core_c: Color = spec.get("crystal_core", Color(0.76, 1.0, 1.0, 1.0))

	# Biome-shifted bioluminescent crystal palette for Mycelial jade/teal & Gilded amber.
	if kind == "luminous_crystal" and p_biome_id == Contracts.BiomeId.MYCELIAL:
		deep_c = Color(0.05, 0.34, 0.28, 1.0)
		mid_c = Color(0.14, 0.76, 0.60, 1.0)
		bright_c = Color(0.46, 0.96, 0.80, 1.0)
		core_c = Color(0.78, 1.0, 0.92, 1.0)

	m.set_shader_parameter("deep_color", deep_c)
	m.set_shader_parameter("mid_color", mid_c)
	m.set_shader_parameter("bright_color", bright_c)
	m.set_shader_parameter("core_color", core_c)
	m.set_shader_parameter("rim_color", bright_c)
	m.set_shader_parameter("edge_color", mid_c)
	m.set_shader_parameter("edge_top_color", core_c)
	m.set_shader_parameter("energy", float(spec.get("crystal_energy", 1.35)))
	m.set_shader_parameter("bloom_boost", 0.55)
	m.set_shader_parameter("max_hdr", 2.35)
	m.set_shader_parameter("motif_mode", 2 if p_biome_id == Contracts.BiomeId.MYCELIAL else (3 if kind == "sunsteel" else 4))
	# Explicitly disable mossy collar override so crystal shards stay pure!
	m.set_shader_parameter("base_blend_h", 0.0)
	m.set_shader_parameter("use_mesh_tex", false)
	_mat_cache[key] = m
	return m
