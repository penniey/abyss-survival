class_name BossKhafre
extends GiantMonsterBase

## Boss 3 — Khafre, Sunless Colossus (24 m tall, Biome 2 GILDED).
## Summoned at the Pharaoh Dais with 3x pharaoh_relic.
##
## Visuals: exact Abyss Venture Slime Style (SlimeMat.apply_to_glb()) on
## khafre_v3.glb + khafre_halberd.glb with phase-swapping emissive maps
## (khafre_emissive / p2 / p3), rim escalation, emissive_cover boost in Phase 3,
## and a warm molten-amber OmniLight3D registered with LightBudgetManager when
## present. Zero raw PBR materials, zero black outlines, zero inverted hulls.
##
## Escalating 3-Phase Kit:
## - Phase 1 (100% -> 66%): parryable Halberd wide cleave + single gilded shockwave ring.
## - Phase 2 (66% -> 33%):  2-hit Halberd combo + triple golden shockwave rings (10/18/26 m).
## - Phase 3 (33% -> 0%):   Molten Fissure Storm (5 delayed surface-telegraphed golden magma
##                          bursts) + rapid dive cleave + blazing gold rim (emissive_cover = 1.0).
##
## Leg-stagger poise break drops Khafre into a 4.2 s kneel exposing his crown/heart
## weakpoint (2.0x damage). Guarantees crown_of_khafre, trophy_khafre, sunsteel_ore,
## obsidian_gold, and golden_lotus on death.

signal shockwave_ring_emitted(origin: Vector3, radius: float, damage: float, ring_index: int)
signal fissure_burst_spawned(pos: Vector3, radius: float, delay_s: float, damage: float)
signal dive_cleave_launched(start_pos: Vector3, target_pos: Vector3, radius: float, damage: float)

const MODEL_PATH: String = "res://assets/models/v3/khafre/khafre_v3.glb"
const HALBERD_PATH: String = "res://assets/models/v3/khafre/khafre_halberd.glb"
const BODY_ALBEDO_PATH: String = "res://assets/models/v3/khafre/khafre_albedo.png"
const BODY_METALLIC_PATH: String = "res://assets/models/v3/khafre/khafre_metallic.png"
const EMISSIVE_P1_PATH: String = "res://assets/models/v3/khafre/khafre_emissive.png"
const EMISSIVE_P2_PATH: String = "res://assets/models/v3/khafre/khafre_emissive_p2.png"
const EMISSIVE_P3_PATH: String = "res://assets/models/v3/khafre/khafre_emissive_p3.png"
const HALBERD_ALBEDO_PATH: String = "res://assets/models/v3/khafre/khafre_halberd_albedo.png"
const HALBERD_METALLIC_PATH: String = "res://assets/models/v3/khafre/khafre_halberd_metallic.png"
const HALBERD_EMISSIVE_PATH: String = "res://assets/models/v3/khafre/khafre_halberd_emissive.png"

const PHASE_EMISSIVE_PATHS: Array[String] = [
	EMISSIVE_P1_PATH,
	EMISSIVE_P2_PATH,
	EMISSIVE_P3_PATH,
]

# khafre_v3.glb raw mesh Y spans ~[0.004, 3.417] m -> scale to 24.0 m tall.
const RAW_MODEL_HEIGHT_M: float = 3.417
const TARGET_HEIGHT_M: float = 24.0
const MODEL_SCALE: float = TARGET_HEIGHT_M / RAW_MODEL_HEIGHT_M

const BASE_HP: float = 9600.0
const BASE_POISE: float = 920.0
const BOSS_AGGRO_RADIUS_M: float = 115.0
const BOSS_LEASH_RADIUS_M: float = 150.0
const BOSS_KNEEL_DURATION_S: float = 4.2
const SUMMON_ITEM_ID: String = "pharaoh_relic"
const SUMMON_ITEM_COUNT: int = 3

const PHASE_2_THRESHOLD: float = 2.0 / 3.0
const PHASE_3_THRESHOLD: float = 1.0 / 3.0

const SHOCKWAVE_RADIUS_P1: float = 16.0
const SHOCKWAVE_RADII_P2: Array[float] = [10.0, 18.0, 26.0]
const SHOCKWAVE_RING_INTERVAL_S: float = 0.48
const SHOCKWAVE_RING_THICKNESS_M: float = 4.8
const SHOCKWAVE_JUMP_CLEAR_M: float = 3.4

const COMBO_SECOND_HIT_DELAY_S: float = 0.56
const COMBO_FIRST_RADIUS_M: float = 16.5
const COMBO_SECOND_RADIUS_M: float = 18.5

const FISSURE_COUNT_P3: int = 5
const FISSURE_RADIUS_M: float = 6.5
const FISSURE_FIRST_DELAY_S: float = 0.85
const FISSURE_STEP_DELAY_S: float = 0.30

const DIVE_CLEAVE_RADIUS_M: float = 17.5
const DIVE_CLEAVE_SPEED_MPS: float = 34.0
const DIVE_CLEAVE_MAX_DIST_M: float = 32.0

const COLOR_AMBER_P1: Color = Color(1.0, 0.72, 0.28, 1.0)
const COLOR_MOLTEN_P2: Color = Color(1.0, 0.56, 0.16, 1.0)
const COLOR_GOLD_P3: Color = Color(1.0, 0.82, 0.22, 1.0)
const COLOR_RIM_COOL_P1: Color = Color(0.20, 0.70, 0.95, 1.0)
const COLOR_CORE_P1: Color = Color(0.28, 0.92, 0.84, 1.0)
const COLOR_CORE_P2: Color = Color(1.0, 0.64, 0.20, 1.0)
const COLOR_CORE_P3: Color = Color(1.0, 0.86, 0.28, 1.0)
const COLOR_MAGMA_WARN: Color = Color(1.0, 0.58, 0.12, 1.0)

const PHASE_EMISSIVE_TINTS: Array[Color] = [
	COLOR_AMBER_P1,
	COLOR_MOLTEN_P2,
	COLOR_GOLD_P3,
]
const PHASE_RIM_COLORS: Array[Color] = [
	COLOR_RIM_COOL_P1,
	Color(1.0, 0.66, 0.20, 1.0),
	Color(1.0, 0.86, 0.28, 1.0),
]
const PHASE_CORE_COLORS: Array[Color] = [
	COLOR_CORE_P1,
	COLOR_CORE_P2,
	COLOR_CORE_P3,
]
const PHASE_LIGHT_COLORS: Array[Color] = [
	Color(1.0, 0.66, 0.24, 1.0),
	Color(1.0, 0.50, 0.14, 1.0),
	Color(1.0, 0.76, 0.20, 1.0),
]
const PHASE_EMISSIVE_STRENGTHS: Array[float] = [0.72, 1.05, 1.48]
const PHASE_EMISSIVE_COVERS: Array[float] = [0.0, 0.55, 1.0]
const PHASE_RIM_INTENSITIES: Array[float] = [0.50, 0.78, 1.30]
const PHASE_LIGHT_ENERGIES: Array[float] = [5.5, 7.8, 11.0]
const PHASE_LIGHT_RANGES: Array[float] = [44.0, 50.0, 58.0]
const PHASE_COOLDOWNS: Array[float] = [1.35, 1.12, 0.86]

const BONE_HALBERD_CANDIDATES: Array[String] = ["halberd", "mixamorig_RightHand", "mixamorig:RightHand"]
const BONE_HEAD_CANDIDATES: Array[String] = ["mixamorig_Head", "mixamorig:Head", "mixamorig_Spine2", "mixamorig:Spine2"]

var _built: bool = false
var _model_root: Node3D = null
var _halberd_root: Node3D = null
var _halberd_tip: Marker3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _core_light: OmniLight3D = null
var _registered_light_mgr: Node = null

var _body_mats: Array[ShaderMaterial] = []
var _core_mats: Array[ShaderMaterial] = []
var _halberd_mats: Array[ShaderMaterial] = []

var _attack_cycle: int = 0
var _action_serial: int = 0
var _pending_events: Array[Dictionary] = []
var _dive_active: bool = false
var _dive_dir: Vector3 = Vector3.FORWARD
var _dive_remaining_m: float = 0.0
var _war_cry_timer: float = 0.0
var _current_anim: String = ""
var _pulse_time: float = 0.0


static func create(pos: Vector3 = Vector3.ZERO, player_count: int = 1) -> GiantMonsterBase:
	var boss: GiantMonsterBase = new()
	boss.position = pos
	boss.set_home_pos(pos)
	boss.apply_coop_scaling(player_count)
	return boss


func _init() -> void:
	super._init()
	name = "BossKhafre"
	monster_id = "khafre"
	display_name = "Khafre, Sunless Colossus"
	biome_id = Contracts.BiomeId.GILDED
	approx_height_m = TARGET_HEIGHT_M
	is_boss = true
	max_hp = BASE_HP
	current_hp = BASE_HP
	max_poise = BASE_POISE
	current_poise = 0.0
	base_max_hp = BASE_HP
	base_max_poise = BASE_POISE
	_scaling_captured = true
	move_speed = 6.2
	turn_speed = 3.8
	aggro_radius = BOSS_AGGRO_RADIUS_M
	leash_radius = BOSS_LEASH_RADIUS_M
	attack_damage = 54.0
	attack_poise_damage = 42.0
	attack_range_m = 20.0
	attack_radius_m = SHOCKWAVE_RADIUS_P1
	attack_windup_s = 1.05
	attack_active_s = 0.28
	attack_recovery_s = 1.15
	attack_cooldown_s = PHASE_COOLDOWNS[0]
	attack_parryable = true
	kneel_duration_s = BOSS_KNEEL_DURATION_S
	body_radius_m = 4.2
	weakpoint_height_ratio = 0.70
	weakpoint_kneel_height_m = 1.85
	weakpoint_radius_m = 3.2

	loot_table = [
		{"item_id": "crown_of_khafre", "min": 1, "max": 1, "chance": 1.0},
		{"item_id": "trophy_khafre", "min": 1, "max": 1, "chance": 1.0},
		{"item_id": "sunsteel_ore", "min": 10, "max": 16, "chance": 1.0},
		{"item_id": "obsidian_gold", "min": 6, "max": 10, "chance": 1.0},
		{"item_id": "golden_lotus", "min": 4, "max": 7, "chance": 1.0},
	]

	set_meta("summon_item", SUMMON_ITEM_ID)
	set_meta("summon_count", SUMMON_ITEM_COUNT)
	set_meta("boss_key", "crown_of_khafre")
	set_meta("trophy_id", "trophy_khafre")
	set_meta("altar_name", "Pharaoh Dais")

	ensure_built()


func _ready() -> void:
	ensure_built()
	super._ready()
	_apply_phase_visuals(phase)
	_register_light_with_budget_mgr()
	_play_anim("idle", 1.0)


func _exit_tree() -> void:
	_unregister_light_from_budget_mgr()


# ---------------------------------------------------------------------------
# Visual Assembly (Exact Abyss Venture Slime Style)
# ---------------------------------------------------------------------------

func ensure_built() -> void:
	if _built:
		return
	_built = true

	var vis := Node3D.new()
	vis.name = "VisualRoot"
	add_child(vis)
	set_visual_root(vis)

	var wp := Marker3D.new()
	wp.name = "CrownHeartWeakpoint"
	wp.position = Vector3(0.0, get_weakpoint_local_y(), 1.35)
	add_child(wp)
	set_weakpoint_node(wp)

	_build_khafre_model(vis)
	_build_core_light()
	setup_collision(body_radius_m, approx_height_m, true)
	ensure_contact_shadow(7.6, 0.54)
	_apply_phase_visuals(phase)


func _build_khafre_model(parent_vis: Node3D) -> void:
	_body_mats.clear()
	_core_mats.clear()
	_halberd_mats.clear()

	if ResourceLoader.exists(MODEL_PATH):
		var packed := load(MODEL_PATH) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				inst.name = "KhafreModel"
				inst.scale = Vector3.ONE * MODEL_SCALE
				parent_vis.add_child(inst)
				_model_root = inst

				var body_cfg: Dictionary = {
					"preset": "boss",
					"albedo_tex": BODY_ALBEDO_PATH,
					"use_texture": true,
					"metallic_tex": BODY_METALLIC_PATH,
					"use_metallic_map": true,
					"emissive_tex": EMISSIVE_P1_PATH,
					"use_emissive_map": true,
					"emissive_tint": COLOR_AMBER_P1,
					"emissive_strength": PHASE_EMISSIVE_STRENGTHS[0],
					"emissive_cover": PHASE_EMISSIVE_COVERS[0],
					"rim_color": COLOR_RIM_COOL_P1,
					"rim_intensity": PHASE_RIM_INTENSITIES[0],
					"self_glow": 0.16,
					"edge_strength": 0.56,
					"under_fade": 0.28,
					"gloss": 0.18,
				}
				var core_cfg: Dictionary = {
					"preset": "crystal",
					"base_color": COLOR_CORE_P1,
					"albedo_tex": null,
					"use_texture": false,
					"metallic_tex": null,
					"use_metallic_map": false,
					"emissive_tex": null,
					"use_emissive_map": false,
					"self_glow": 0.88,
					"matte_shine": 0.90,
					"rim_color": COLOR_AMBER_P1,
					"rim_intensity": 0.65,
					"edge_strength": 0.34,
					"under_fade": 0.12,
				}
				SlimeMat.apply_to_glb(inst, {
					"preset": "boss",
					"self_glow": 0.16,
					"edge_strength": 0.56,
					"under_fade": 0.28,
					"surfaces": {
						0: body_cfg,
						"Mat_Khafre_Body": body_cfg,
						1: core_cfg,
						"Mat_Khafre_Core": core_cfg,
					},
				})
				_collect_model_materials(inst)
				_skeleton = _find_skeleton(inst)
				_anim_player = _find_anim_player(inst)

	_attach_halberd(parent_vis)


func _attach_halberd(fallback_parent: Node3D) -> void:
	if not ResourceLoader.exists(HALBERD_PATH):
		return
	var packed := load(HALBERD_PATH) as PackedScene
	if packed == null:
		return
	var halberd_inst := packed.instantiate() as Node3D
	if halberd_inst == null:
		return
	halberd_inst.name = "KhafreHalberd"

	var halberd_cfg: Dictionary = {
		"preset": "metal",
		"albedo_tex": HALBERD_ALBEDO_PATH,
		"use_texture": true,
		"metallic_tex": HALBERD_METALLIC_PATH,
		"use_metallic_map": true,
		"emissive_tex": HALBERD_EMISSIVE_PATH,
		"use_emissive_map": true,
		"emissive_tint": COLOR_AMBER_P1,
		"emissive_strength": 0.65,
		"emissive_cover": 0.0,
		"rim_color": COLOR_RIM_COOL_P1,
		"rim_intensity": PHASE_RIM_INTENSITIES[0],
		"gloss": 0.45,
		"self_glow": 0.16,
		"edge_strength": 0.54,
		"under_fade": 0.26,
	}
	SlimeMat.apply_to_glb(halberd_inst, halberd_cfg)

	var socket_parent: Node3D = fallback_parent
	if _skeleton != null:
		var bone_name: String = _find_first_bone(_skeleton, BONE_HALBERD_CANDIDATES)
		if not bone_name.is_empty():
			var ba := BoneAttachment3D.new()
			ba.name = "HalberdSocket"
			_skeleton.add_child(ba)
			ba.bone_name = bone_name
			socket_parent = ba
		else:
			halberd_inst.scale = Vector3.ONE * MODEL_SCALE
			halberd_inst.position = Vector3(-4.2, 10.2, 1.5)
	else:
		halberd_inst.scale = Vector3.ONE * MODEL_SCALE
		halberd_inst.position = Vector3(-4.2, 10.2, 1.5)

	socket_parent.add_child(halberd_inst)
	_halberd_root = halberd_inst
	_collect_halberd_materials(halberd_inst)

	var tip := Marker3D.new()
	tip.name = "HalberdTip"
	tip.position = Vector3(0.18, 1.75, 0.0)
	socket_parent.add_child(tip)
	_halberd_tip = tip


func _build_core_light() -> void:
	var omni := OmniLight3D.new()
	omni.name = "KhafreCoreLight"
	omni.position = Vector3(0.0, get_weakpoint_local_y(), 2.2)
	omni.light_color = PHASE_LIGHT_COLORS[0]
	omni.light_energy = PHASE_LIGHT_ENERGIES[0]
	omni.omni_range = PHASE_LIGHT_RANGES[0]
	omni.omni_attenuation = 1.25
	omni.shadow_enabled = false
	omni.distance_fade_enabled = true
	omni.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	omni.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	add_child(omni)
	_core_light = omni


func _register_light_with_budget_mgr() -> void:
	if _core_light == null or not is_instance_valid(_core_light) or not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return
	var mgr: Node = tree.root.find_child("LightBudgetManager", true, false)
	if mgr != null and is_instance_valid(mgr) and mgr.has_method("register_light"):
		mgr.call("register_light", _core_light, 12, false)
		_registered_light_mgr = mgr


func _unregister_light_from_budget_mgr() -> void:
	if _registered_light_mgr != null and is_instance_valid(_registered_light_mgr):
		if _core_light != null and is_instance_valid(_core_light):
			if _registered_light_mgr.has_method("unregister_light"):
				_registered_light_mgr.call("unregister_light", _core_light)
	_registered_light_mgr = null


func _collect_model_materials(root: Node) -> void:
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.name == "ContactShadow" or mi.mesh == null:
			continue
		var array_mesh: ArrayMesh = mi.mesh as ArrayMesh
		for si in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_surface_override_material(si)
			if mat == null:
				mat = mi.mesh.surface_get_material(si)
			if not (mat is ShaderMaterial):
				continue
			var sm := mat as ShaderMaterial
			sm.next_pass = null
			var sname: String = array_mesh.surface_get_name(si) if array_mesh != null else ""
			if sname == "Mat_Khafre_Core" or (sname.is_empty() and si == 1):
				if not _core_mats.has(sm):
					_core_mats.append(sm)
			else:
				if not _body_mats.has(sm):
					_body_mats.append(sm)


func _collect_halberd_materials(root: Node) -> void:
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.name == "ContactShadow":
			continue
		if mi.material_override is ShaderMaterial:
			var ov := mi.material_override as ShaderMaterial
			ov.next_pass = null
			if not _halberd_mats.has(ov):
				_halberd_mats.append(ov)
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_surface_override_material(si)
				if mat == null:
					mat = mi.mesh.surface_get_material(si)
				if mat is ShaderMaterial:
					var sm := mat as ShaderMaterial
					sm.next_pass = null
					if not _halberd_mats.has(sm):
						_halberd_mats.append(sm)


# ---------------------------------------------------------------------------
# Public Accessors & Phase Helpers
# ---------------------------------------------------------------------------

func get_phase_emissive_path(p: int = -1) -> String:
	var idx: int = clampi((phase if p < 1 else p) - 1, 0, PHASE_EMISSIVE_PATHS.size() - 1)
	return PHASE_EMISSIVE_PATHS[idx]


func get_crown_weakpoint_pos() -> Vector3:
	return get_weakpoint_world_pos()


func get_halberd_tip_world_pos() -> Vector3:
	if _halberd_tip != null and is_instance_valid(_halberd_tip):
		if _halberd_tip.is_inside_tree():
			return _halberd_tip.global_position
		return get_world_pos() + _halberd_tip.position
	return get_world_pos() + _forward_xz() * 8.5 + Vector3(0.0, 12.0, 0.0)


func get_core_light() -> OmniLight3D:
	return _core_light


func get_pending_event_count() -> int:
	return _pending_events.size()


func get_body_materials() -> Array[ShaderMaterial]:
	return _body_mats


func get_core_materials() -> Array[ShaderMaterial]:
	return _core_mats


func get_halberd_materials() -> Array[ShaderMaterial]:
	return _halberd_mats


func set_phase(new_phase: int) -> void:
	var clamped: int = clampi(new_phase, 1, 3)
	if clamped == phase:
		return
	_action_serial += 1
	_pending_events.clear()
	_dive_active = false
	_attack_cycle = 0
	attack_cooldown_s = PHASE_COOLDOWNS[clamped - 1]
	_war_cry_timer = 0.80
	_apply_phase_visuals(clamped)
	super.set_phase(clamped)
	_sync_state_visuals()
	_play_anim("war_cry", 1.25, 0.08, true)
	if is_inside_tree():
		emit_telegraph(
			get_world_pos(),
			14.0 + float(clamped) * 4.0,
			0.75,
			PHASE_EMISSIVE_TINTS[clamped - 1]
		)


func _on_phase_check(hp_ratio: float) -> void:
	if not is_boss:
		return
	if hp_ratio <= PHASE_3_THRESHOLD:
		if phase < 3:
			set_phase(3)
	elif hp_ratio <= PHASE_2_THRESHOLD:
		if phase < 2:
			set_phase(2)


func _apply_phase_visuals(p: int) -> void:
	var idx: int = clampi(p - 1, 0, 2)
	var em_tint: Color = PHASE_EMISSIVE_TINTS[idx]
	var rim_col: Color = PHASE_RIM_COLORS[idx]
	var core_col: Color = PHASE_CORE_COLORS[idx]
	var em_str: float = PHASE_EMISSIVE_STRENGTHS[idx]
	var em_cov: float = PHASE_EMISSIVE_COVERS[idx]
	var rim_int: float = PHASE_RIM_INTENSITIES[idx]

	var em_tex: Texture2D = null
	var em_path: String = PHASE_EMISSIVE_PATHS[idx]
	if ResourceLoader.exists(em_path):
		em_tex = load(em_path) as Texture2D

	for sm in _body_mats:
		if em_tex != null:
			sm.set_shader_parameter("use_emissive_map", true)
			sm.set_shader_parameter("emissive_tex", em_tex)
		sm.set_shader_parameter("emissive_tint", em_tint)
		sm.set_shader_parameter("emissive_strength", em_str)
		sm.set_shader_parameter("emissive_cover", em_cov)
		sm.set_shader_parameter("rim_color", rim_col)
		sm.set_shader_parameter("rim_intensity", rim_int)

	for cm in _core_mats:
		cm.set_shader_parameter("base_color", core_col)
		cm.set_shader_parameter("rim_color", em_tint)
		cm.set_shader_parameter("rim_intensity", 0.65 + float(idx) * 0.30)
		cm.set_shader_parameter("self_glow", 0.88 if p == 1 else (0.94 if p == 2 else 1.0))

	for hm in _halberd_mats:
		hm.set_shader_parameter("emissive_tint", em_tint)
		hm.set_shader_parameter("emissive_strength", em_str * 0.92)
		hm.set_shader_parameter("emissive_cover", em_cov)
		hm.set_shader_parameter("rim_color", rim_col)
		hm.set_shader_parameter("rim_intensity", rim_int)

	if _core_light != null and is_instance_valid(_core_light):
		_core_light.light_color = PHASE_LIGHT_COLORS[idx]
		_core_light.light_energy = PHASE_LIGHT_ENERGIES[idx]
		_core_light.omni_range = PHASE_LIGHT_RANGES[idx]

	_sync_state_visuals()


# ---------------------------------------------------------------------------
# Combat Overrides: 3-Phase Escalating Attack Kit
# ---------------------------------------------------------------------------

func _on_choose_attack(target_pos: Vector3, _dist: float) -> void:
	var my_pos: Vector3 = get_world_pos()
	var fwd: Vector3 = _dir_xz(my_pos, target_pos)
	var step_idx: int = _attack_cycle
	_attack_cycle += 1

	match phase:
		1:
			if step_idx % 2 == 0:
				_begin_halberd_wide_cleave(my_pos, fwd)
			else:
				_begin_single_gilded_shockwave(my_pos)
		2:
			if step_idx % 2 == 0:
				_begin_halberd_combo_2hit(my_pos, fwd)
			else:
				_begin_triple_golden_shockwave(my_pos)
		_:
			if step_idx % 2 == 0:
				_begin_molten_fissure_storm(my_pos, target_pos)
			else:
				_begin_rapid_dive_cleave(my_pos, target_pos, fwd)


func _begin_halberd_wide_cleave(my_pos: Vector3, fwd: Vector3) -> void:
	var origin: Vector3 = _snap_ground(my_pos + fwd * 8.5, my_pos.y)
	attack_active_s = 0.28
	attack_recovery_s = 1.05
	start_attack(
		"halberd_wide_cleave",
		origin,
		16.0,
		attack_damage,
		attack_poise_damage,
		1.02,
		true,
		COLOR_AMBER_P1
	)
	_play_anim("delayed_sweep", 1.0, 0.08, true)


func _begin_single_gilded_shockwave(my_pos: Vector3) -> void:
	var origin: Vector3 = _snap_ground(my_pos, my_pos.y)
	attack_active_s = 0.30
	attack_recovery_s = 1.18
	start_attack(
		"gilded_shockwave_single",
		origin,
		SHOCKWAVE_RADIUS_P1,
		attack_damage * 0.90,
		attack_poise_damage * 1.15,
		1.15,
		false,
		COLOR_GOLD_P3
	)
	_play_anim("heavy_slam", 1.0, 0.08, true)


func _begin_halberd_combo_2hit(my_pos: Vector3, fwd: Vector3) -> void:
	var origin: Vector3 = _snap_ground(my_pos + fwd * 8.5, my_pos.y)
	attack_active_s = 0.32
	attack_recovery_s = 1.05
	start_attack(
		"halberd_combo_2hit",
		origin,
		COMBO_FIRST_RADIUS_M,
		attack_damage * 1.08,
		attack_poise_damage * 1.05,
		0.88,
		true,
		COLOR_MOLTEN_P2
	)
	_play_anim("attack", 1.15, 0.06, true)


func _begin_triple_golden_shockwave(my_pos: Vector3) -> void:
	var origin: Vector3 = _snap_ground(my_pos, my_pos.y)
	attack_active_s = 0.34
	attack_recovery_s = 1.25
	start_attack(
		"triple_golden_shockwave",
		origin,
		SHOCKWAVE_RADII_P2[0],
		attack_damage * 0.95,
		attack_poise_damage * 1.15,
		1.02,
		false,
		COLOR_GOLD_P3
	)
	_play_anim("heavy_slam", 1.12, 0.08, true)


func _begin_molten_fissure_storm(my_pos: Vector3, target_pos: Vector3) -> void:
	var origin: Vector3 = _snap_ground(target_pos, my_pos.y)
	attack_active_s = 0.35
	attack_recovery_s = 1.10
	start_attack(
		"molten_fissure_storm",
		origin,
		FISSURE_RADIUS_M,
		attack_damage * 1.22,
		attack_poise_damage * 1.10,
		0.92,
		false,
		COLOR_MAGMA_WARN
	)
	_play_anim("core_blast", 1.20, 0.08, true)


func _begin_rapid_dive_cleave(my_pos: Vector3, target_pos: Vector3, fwd: Vector3) -> void:
	var dist_to_target: float = Vector2(target_pos.x - my_pos.x, target_pos.z - my_pos.z).length()
	var lunge_dist: float = clampf(dist_to_target - 5.0, 6.0, DIVE_CLEAVE_MAX_DIST_M)
	var landing: Vector3 = _snap_ground(my_pos + fwd * lunge_dist, my_pos.y)
	_dive_dir = fwd
	_dive_remaining_m = lunge_dist
	_dive_active = true
	attack_active_s = 0.28
	attack_recovery_s = 0.85
	start_attack(
		"rapid_dive_cleave",
		landing,
		DIVE_CLEAVE_RADIUS_M,
		attack_damage * 1.32,
		attack_poise_damage * 1.28,
		0.72,
		true,
		COLOR_GOLD_P3
	)
	dive_cleave_launched.emit(my_pos, landing, DIVE_CLEAVE_RADIUS_M, active_attack_damage)
	_play_anim("attack", 1.45, 0.05, true)


func _on_attack_active() -> void:
	var my_pos: Vector3 = get_world_pos()
	match active_attack_name:
		"gilded_shockwave_single":
			_fire_shockwave_ring(active_attack_origin, SHOCKWAVE_RADIUS_P1, active_attack_damage, active_attack_poise, 0)
		"halberd_combo_2hit":
			super._on_attack_active()
			var fwd: Vector3 = _forward_xz()
			var hit2_pos: Vector3 = _snap_ground(my_pos + fwd * 9.5, my_pos.y)
			emit_telegraph(hit2_pos, COMBO_SECOND_RADIUS_M, COMBO_SECOND_HIT_DELAY_S, COLOR_MOLTEN_P2)
			_queue_event(COMBO_SECOND_HIT_DELAY_S, {
				"kind": "combo_hit",
				"pos": hit2_pos,
				"radius": COMBO_SECOND_RADIUS_M,
				"damage": active_attack_damage * 1.15,
				"poise": active_attack_poise * 1.10,
				"parryable": true,
			})
		"triple_golden_shockwave":
			var center: Vector3 = _snap_ground(my_pos, my_pos.y)
			_fire_shockwave_ring(center, SHOCKWAVE_RADII_P2[0], active_attack_damage, active_attack_poise, 0)
			for i in range(1, SHOCKWAVE_RADII_P2.size()):
				var delay_s: float = SHOCKWAVE_RING_INTERVAL_S * float(i)
				var ring_r: float = SHOCKWAVE_RADII_P2[i]
				emit_telegraph(center, ring_r, delay_s, COLOR_GOLD_P3)
				_queue_event(delay_s, {
					"kind": "shockwave",
					"pos": center,
					"radius": ring_r,
					"damage": active_attack_damage * (1.0 + float(i) * 0.08),
					"poise": active_attack_poise,
					"ring_index": i,
				})
		"molten_fissure_storm":
			_spawn_molten_fissure_storm(active_attack_origin, active_attack_damage, active_attack_poise)
		"rapid_dive_cleave":
			_dive_active = false
			var strike_pos: Vector3 = _snap_ground(my_pos + _forward_xz() * 6.5, my_pos.y)
			active_attack_origin = strike_pos
			attack_strike.emit(strike_pos, DIVE_CLEAVE_RADIUS_M, active_attack_damage, active_attack_poise, true)
			_apply_strike_to_targets(strike_pos, DIVE_CLEAVE_RADIUS_M, active_attack_damage, active_attack_poise, true)
			emit_telegraph(strike_pos, DIVE_CLEAVE_RADIUS_M, 0.35, COLOR_GOLD_P3)
		_:
			super._on_attack_active()


func _spawn_molten_fissure_storm(center: Vector3, dmg: float, poise_dmg: float) -> void:
	var my_pos: Vector3 = get_world_pos()
	var base_angle: float = _rng.randf() * TAU
	for i in range(FISSURE_COUNT_P3):
		var burst_pos: Vector3 = center
		if i > 0:
			var ang: float = base_angle + TAU * float(i - 1) / float(FISSURE_COUNT_P3 - 1)
			var dist: float = 10.5 + _rng.randf_range(0.0, 9.5)
			burst_pos = Vector3(center.x + cos(ang) * dist, center.y, center.z + sin(ang) * dist)
		burst_pos = _snap_ground(burst_pos, my_pos.y)
		var delay_s: float = FISSURE_FIRST_DELAY_S + FISSURE_STEP_DELAY_S * float(i)
		emit_telegraph(burst_pos, FISSURE_RADIUS_M, delay_s, COLOR_MAGMA_WARN)
		fissure_burst_spawned.emit(burst_pos, FISSURE_RADIUS_M, delay_s, dmg)
		_queue_event(delay_s, {
			"kind": "fissure_burst",
			"pos": burst_pos,
			"radius": FISSURE_RADIUS_M,
			"damage": dmg,
			"poise": poise_dmg,
		})


func _fire_shockwave_ring(
	origin: Vector3,
	radius: float,
	damage: float,
	poise_dmg: float,
	ring_index: int
) -> void:
	shockwave_ring_emitted.emit(origin, radius, damage, ring_index)
	attack_strike.emit(origin, radius, damage, poise_dmg, false)
	_apply_shockwave_ring_hits(origin, radius, damage, poise_dmg, ring_index == 0)


func _apply_shockwave_ring_hits(
	origin: Vector3,
	radius: float,
	damage: float,
	poise_dmg: float,
	fill_center: bool
) -> void:
	var targets: Dictionary = _collect_target_nodes()
	if targets.is_empty():
		return
	var inner_r: float = 0.0 if fill_center else maxf(0.0, radius - SHOCKWAVE_RING_THICKNESS_M)
	var outer_r: float = radius + 1.5
	var inner_sq: float = inner_r * inner_r
	var outer_sq: float = outer_r * outer_r
	var my_pos: Vector3 = get_world_pos()

	for node_var in targets.values():
		var target: Node3D = node_var as Node3D
		if target == null or not _is_target_alive(target):
			continue
		var tpos: Vector3 = target.global_position if target.is_inside_tree() else target.position
		# Allow jumping or gliding over expanding shockwave rings.
		if tpos.y > origin.y + SHOCKWAVE_JUMP_CLEAR_M:
			continue
		var dx: float = tpos.x - origin.x
		var dz: float = tpos.z - origin.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq < inner_sq or d_sq > outer_sq:
			continue
		if not target.has_method("apply_damage"):
			continue
		var knock: Vector3 = Vector3(tpos.x - my_pos.x, 0.0, tpos.z - my_pos.z)
		knock = knock.normalized() if knock.length_squared() > 0.001 else Vector3.BACK
		var pkt: Dictionary = Contracts.make_damage_packet(
			damage,
			poise_dmg,
			tpos + Vector3(0.0, 1.0, 0.0),
			knock,
			get_instance_id()
		)
		pkt["attacker"] = self
		pkt["parryable"] = false
		target.call("apply_damage", pkt)


func _queue_event(delay_s: float, payload: Dictionary) -> void:
	payload["time_left"] = maxf(0.0, delay_s)
	payload["serial"] = _action_serial
	_pending_events.append(payload)


func _on_tick_custom(delta: float) -> void:
	_pulse_time += delta
	if _war_cry_timer > 0.0:
		_war_cry_timer = maxf(0.0, _war_cry_timer - delta)

	# Keep molten-amber core light aligned with weakpoint (lowers when kneeling!).
	if _core_light != null and is_instance_valid(_core_light):
		var target_y: float = get_weakpoint_local_y()
		_core_light.position.y = lerpf(_core_light.position.y, target_y, minf(1.0, delta * 8.0))
		var base_energy: float = PHASE_LIGHT_ENERGIES[clampi(phase - 1, 0, 2)]
		var pulse_amp: float = 0.45 if phase == 1 else (0.90 if phase == 2 else 1.55)
		_core_light.light_energy = base_energy + sin(_pulse_time * (2.6 + float(phase) * 0.9)) * pulse_amp

	# Advance rapid dive cleave lunge during windup/active.
	if _dive_active and (state == "windup" or state == "active"):
		var step_dist: float = minf(_dive_remaining_m, DIVE_CLEAVE_SPEED_MPS * delta)
		if step_dist > 0.001:
			velocity.x = _dive_dir.x * (step_dist / maxf(delta, 0.001))
			velocity.z = _dive_dir.z * (step_dist / maxf(delta, 0.001))
			_dive_remaining_m -= step_dist
		if _dive_remaining_m <= 0.05:
			_dive_active = false

	# Resolve deterministic delayed events (combo follow-up, triple rings, magma fissures).
	if not _pending_events.is_empty():
		var active_serial: int = _action_serial
		var ready_events: Array[Dictionary] = []
		var idx: int = _pending_events.size() - 1
		while idx >= 0:
			var ev: Dictionary = _pending_events[idx]
			if int(ev.get("serial", -1)) != active_serial:
				_pending_events.remove_at(idx)
				idx -= 1
				continue
			var t_left: float = float(ev.get("time_left", 0.0)) - delta
			if t_left <= 0.0:
				_pending_events.remove_at(idx)
				ready_events.append(ev)
			else:
				ev["time_left"] = t_left
			idx -= 1
		ready_events.reverse()
		for ev in ready_events:
			if _action_serial != active_serial or is_dead:
				break
			_execute_pending_event(ev)


func _execute_pending_event(ev: Dictionary) -> void:
	if is_dead or state == "dead" or state == "kneel" or state == "parry_stun":
		return
	var kind: String = str(ev.get("kind", ""))
	var ev_pos: Vector3 = ev.get("pos", get_world_pos()) as Vector3
	var radius: float = float(ev.get("radius", 10.0))
	var dmg: float = float(ev.get("damage", attack_damage))
	var poise_dmg: float = float(ev.get("poise", attack_poise_damage))

	match kind:
		"shockwave":
			_fire_shockwave_ring(ev_pos, radius, dmg, poise_dmg, int(ev.get("ring_index", 1)))
		"combo_hit":
			attack_strike.emit(ev_pos, radius, dmg, poise_dmg, bool(ev.get("parryable", true)))
			_apply_strike_to_targets(ev_pos, radius, dmg, poise_dmg, bool(ev.get("parryable", true)))
			_play_anim("delayed_sweep", 1.25, 0.05, true)
		"fissure_burst":
			attack_strike.emit(ev_pos, radius, dmg, poise_dmg, false)
			_apply_strike_to_targets(ev_pos, radius, dmg, poise_dmg, false)


func _cancel_pending_attack() -> void:
	_action_serial += 1
	_pending_events.clear()
	_dive_active = false
	super._cancel_pending_attack()


func _on_enter_state(_old_state: String, new_state: String) -> void:
	if _war_cry_timer > 0.0 and new_state != "dead" and new_state != "kneel" and new_state != "parry_stun":
		return
	match new_state:
		"patrol":
			_play_anim("idle", 1.0, 0.15)
		"chase":
			_play_anim("run", 1.15 if phase >= 3 else 1.0, 0.12)
		"kneel":
			_play_anim("hit", 0.72, 0.08, true)
		"parry_stun":
			_play_anim("hit", 0.95, 0.06, true)
		"recovery":
			_play_anim("idle", 1.0, 0.18)
		"dead":
			_play_anim("dead", 1.0, 0.08, true)


func _sync_state_visuals() -> void:
	if visual_root == null:
		return
	var idx: int = clampi(phase - 1, 0, 2)
	var phase_col: Color = PHASE_EMISSIVE_TINTS[idx]
	var ambient_sig: float = 0.0 if phase == 1 else (0.16 if phase == 2 else 0.34)
	match state:
		"kneel":
			SlimeMat.set_stagger_glow(visual_root, STAGGER_GLOW_KNEEL)
			SlimeMat.set_signal(visual_root, 0.0, phase_col)
		"parry_stun":
			SlimeMat.set_stagger_glow(visual_root, STAGGER_GLOW_PARRY)
			SlimeMat.set_signal(visual_root, 0.0, phase_col)
		"windup":
			SlimeMat.set_stagger_glow(visual_root, 0.0)
			SlimeMat.set_signal(visual_root, 0.78 if phase >= 3 else WINDUP_SIGNAL_STRENGTH, phase_col)
		_:
			SlimeMat.set_stagger_glow(visual_root, 0.0)
			SlimeMat.set_signal(visual_root, ambient_sig, phase_col)


func _on_died(_loot_list: Array[Dictionary]) -> void:
	_action_serial += 1
	_pending_events.clear()
	_dive_active = false
	if _core_light != null and is_instance_valid(_core_light):
		_core_light.light_energy = 0.0
	_unregister_light_from_budget_mgr()


func _play_anim(clip: String, speed: float = 1.0, blend: float = 0.12, force_restart: bool = false) -> void:
	if _anim_player == null or not is_instance_valid(_anim_player):
		return
	if not _anim_player.has_animation(clip):
		return
	if not force_restart and _current_anim == clip and _anim_player.is_playing():
		return
	_current_anim = clip
	_anim_player.speed_scale = speed
	_anim_player.play(clip, blend)


# ---------------------------------------------------------------------------
# Internal Utilities
# ---------------------------------------------------------------------------

func _forward_xz() -> Vector3:
	var f: Vector3 = -global_transform.basis.z if is_inside_tree() else -transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD


func _dir_xz(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	var d: Vector3 = to_pos - from_pos
	d.y = 0.0
	return d.normalized() if d.length_squared() > 0.0001 else _forward_xz()


func _snap_ground(pos: Vector3, fallback_y: float) -> Vector3:
	var y: float = _world_gen.sample_height(pos.x, pos.z) if _world_gen != null else fallback_y
	return Vector3(pos.x, y, pos.z)


static func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	var found: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
	if not found.is_empty():
		return found[0] as Skeleton3D
	return null


static func _find_anim_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	var found: Array[Node] = root.find_children("*", "AnimationPlayer", true, false)
	if not found.is_empty():
		return found[0] as AnimationPlayer
	return null


static func _find_first_bone(skel: Skeleton3D, candidates: Array[String]) -> String:
	for bname in candidates:
		if skel.find_bone(bname) >= 0:
			return bname
	return ""
