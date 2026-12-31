class_name MobsHollows
extends RefCounted

## Biome 0 (HOLLOWS — The Sunken Hollows) monster factories for Abyssal Vale.
## All models use the exact Abyss Venture Slime Style (SlimeMat cel shaders,
## clean painted colour, shadows in each object's deeper hue, zero black outlines).
##
## Monsters (forward = -Z to match GiantMonsterBase._face_direction):
## 1. Cave Boar (1.6 m) — passive-until-hit agile wildlife, charge telegraph.
## 2. Stone-Back Brute (6.0 m) — moss-crusted beveled stone+flesh brute, stomp AoE.
## 3. Hollow Warlord (9.0 m) — scaled goblin_warlord_v3 GLB + club/shield/horn sockets.
## 4. Cliff Stalker (12.0 m) — sculpted chitin/bone multi-limbed predator, scythe lunge & leap.

const _GiantMonsterBase := preload("res://scripts/monsters/giant_monster_base.gd")

const WARLORD_GLB_PATH: String = "res://assets/models/v3/goblin_warlord/goblin_warlord_v3.glb"
const WARLORD_CLUB_GLB_PATH: String = "res://assets/models/v3/goblin_warlord/SM_GoblinWarlordClub_v3.glb"
const WARLORD_SHIELD_GLB_PATH: String = "res://assets/models/v3/goblin_warlord/SM_GoblinWarlordShield_v3.glb"
const WARLORD_HORN_GLB_PATH: String = "res://assets/models/v3/goblin_warlord/SM_GoblinWarlordHorn_v3.glb"
const WARLORD_SOCKETS_PATH: String = "res://assets/models/v3/goblin_warlord/goblin_warlord_v3_sockets.json"
const WARLORD_NATIVE_HEIGHT_M: float = 2.171
const WARLORD_TARGET_HEIGHT_M: float = 9.0
# Armature inside goblin_warlord_v3.glb is scaled 0.01 (cm -> m), so BoneAttachment3D
# local offsets/scales in meters must be multiplied by 100.0 to match world meters.
const WARLORD_BONE_UNIT_SCALE: float = 100.0

static var _mesh_cache: Dictionary = {}
static var _warlord_sockets_cache: Dictionary = {}
static var _warlord_sockets_loaded: bool = false


# ===========================================================================
# Public Factory API & Spawn Table
# ===========================================================================

static func get_spawn_table() -> Array[Dictionary]:
	return [
		{
			"monster_id": "cave_boar",
			"factory": create_cave_boar,
			"weight": 4.2,
			"min_count": 2,
			"max_count": 4,
		},
		{
			"monster_id": "stone_back_brute",
			"factory": create_stone_back_brute,
			"weight": 2.4,
			"min_count": 1,
			"max_count": 2,
		},
		{
			"monster_id": "hollow_warlord",
			"factory": create_hollow_warlord,
			"weight": 1.3,
			"min_count": 1,
			"max_count": 1,
		},
		{
			"monster_id": "cliff_stalker",
			"factory": create_cliff_stalker,
			"weight": 0.9,
			"min_count": 1,
			"max_count": 1,
		},
	]


static func create_cave_boar(pos: Vector3) -> _GiantMonsterBase:
	var m := CaveBoarMonster.new()
	m.name = "CaveBoar"
	m.monster_id = "cave_boar"
	m.display_name = "Cave Boar"
	m.biome_id = Contracts.BiomeId.HOLLOWS
	m.approx_height_m = 1.6
	m.body_radius_m = 0.72
	m.move_speed = 5.4
	m.turn_speed = 6.2
	m.aggro_radius = 16.0
	m.leash_radius = 52.0
	m.attack_damage = 14.0
	m.attack_poise_damage = 12.0
	m.attack_range_m = 8.5
	m.attack_radius_m = 2.0
	m.attack_windup_s = 0.75
	m.attack_active_s = 0.42
	m.attack_recovery_s = 0.85
	m.attack_cooldown_s = 1.35
	m.attack_parryable = true
	m.kneel_duration_s = 2.8
	m.is_boss = false
	m.is_passive_until_hit = true
	m.weakpoint_height_ratio = 0.72
	m.weakpoint_kneel_height_m = 0.85
	m.weakpoint_radius_m = 0.58
	m.loot_table = [
		{"item_id": "boar_hide", "min": 1, "max": 2, "chance": 1.0},
		{"item_id": "raw_meat", "min": 1, "max": 2, "chance": 1.0},
		{"item_id": "stag_hide", "min": 1, "max": 2, "chance": 0.85},
		{"item_id": "stag_meat", "min": 1, "max": 2, "chance": 0.85},
	]
	m.set_base_stats(55.0, 38.0)
	m.position = pos
	m.set_home_pos(pos)
	m.setup_collision(0.72, 1.6, true)
	_build_cave_boar_visuals(m)
	m.ensure_contact_shadow(1.15, 0.44)
	return m


static func create_stone_back_brute(pos: Vector3) -> _GiantMonsterBase:
	var m := StoneBackBruteMonster.new()
	m.name = "StoneBackBrute"
	m.monster_id = "stone_back_brute"
	m.display_name = "Stone-Back Brute"
	m.biome_id = Contracts.BiomeId.HOLLOWS
	m.approx_height_m = 6.0
	m.body_radius_m = 1.85
	m.move_speed = 3.4
	m.turn_speed = 3.6
	m.aggro_radius = 26.0
	m.leash_radius = 72.0
	m.attack_damage = 34.0
	m.attack_poise_damage = 30.0
	m.attack_range_m = 6.2
	m.attack_radius_m = 6.8
	m.attack_windup_s = 1.15
	m.attack_active_s = 0.28
	m.attack_recovery_s = 1.25
	m.attack_cooldown_s = 1.60
	m.attack_parryable = true
	m.kneel_duration_s = 3.8
	m.is_boss = false
	m.is_passive_until_hit = false
	m.weakpoint_height_ratio = 0.78
	m.weakpoint_kneel_height_m = 1.45
	m.weakpoint_radius_m = 1.45
	m.loot_table = [
		{"item_id": "stone", "min": 3, "max": 6, "chance": 1.0},
		{"item_id": "copper_ore", "min": 1, "max": 3, "chance": 0.85},
		{"item_id": "aether_shard", "min": 1, "max": 2, "chance": 0.45},
		{"item_id": "monster_fang", "min": 1, "max": 2, "chance": 0.70},
	]
	m.set_base_stats(280.0, 110.0)
	m.position = pos
	m.set_home_pos(pos)
	m.setup_collision(1.85, 6.0, true)
	_build_stone_back_brute_visuals(m)
	m.ensure_contact_shadow(2.75, 0.50)
	return m


static func create_hollow_warlord(pos: Vector3) -> _GiantMonsterBase:
	var m := HollowWarlordMonster.new()
	m.name = "HollowWarlord"
	m.monster_id = "hollow_warlord"
	m.display_name = "Hollow Warlord"
	m.biome_id = Contracts.BiomeId.HOLLOWS
	m.approx_height_m = WARLORD_TARGET_HEIGHT_M
	m.body_radius_m = 2.15
	m.move_speed = 4.0
	m.turn_speed = 3.8
	m.aggro_radius = 34.0
	m.leash_radius = 85.0
	m.attack_damage = 46.0
	m.attack_poise_damage = 38.0
	m.attack_range_m = 8.4
	m.attack_radius_m = 7.2
	m.attack_windup_s = 1.05
	m.attack_active_s = 0.28
	m.attack_recovery_s = 1.25
	m.attack_cooldown_s = 1.45
	m.attack_parryable = true
	m.kneel_duration_s = 3.8
	m.is_boss = false
	m.is_passive_until_hit = false
	m.weakpoint_height_ratio = 0.80
	m.weakpoint_kneel_height_m = 1.65
	m.weakpoint_radius_m = 1.65
	m.loot_table = [
		{"item_id": "copper_ore", "min": 2, "max": 5, "chance": 1.0},
		{"item_id": "boar_hide", "min": 2, "max": 3, "chance": 0.80},
		{"item_id": "aether_shard", "min": 1, "max": 3, "chance": 0.75},
		{"item_id": "ancient_bone", "min": 1, "max": 2, "chance": 0.65},
	]
	m.set_base_stats(420.0, 140.0)
	m.position = pos
	m.set_home_pos(pos)
	m.setup_collision(2.15, WARLORD_TARGET_HEIGHT_M, true)
	_build_hollow_warlord_visuals(m)
	m.ensure_contact_shadow(3.15, 0.52)
	return m


static func create_cliff_stalker(pos: Vector3) -> _GiantMonsterBase:
	var m := CliffStalkerMonster.new()
	m.name = "CliffStalker"
	m.monster_id = "cliff_stalker"
	m.display_name = "Cliff Stalker"
	m.biome_id = Contracts.BiomeId.HOLLOWS
	m.approx_height_m = 12.0
	m.body_radius_m = 2.65
	m.move_speed = 5.2
	m.turn_speed = 4.6
	m.aggro_radius = 40.0
	m.leash_radius = 96.0
	m.attack_damage = 54.0
	m.attack_poise_damage = 42.0
	m.attack_range_m = 14.0
	m.attack_radius_m = 8.0
	m.attack_windup_s = 0.95
	m.attack_active_s = 0.38
	m.attack_recovery_s = 1.15
	m.attack_cooldown_s = 1.35
	m.attack_parryable = true
	m.kneel_duration_s = 3.8
	m.is_boss = false
	m.is_passive_until_hit = false
	m.weakpoint_height_ratio = 0.72
	m.weakpoint_kneel_height_m = 1.75
	m.weakpoint_radius_m = 1.90
	m.loot_table = [
		{"item_id": "chitin_shard", "min": 2, "max": 4, "chance": 1.0},
		{"item_id": "monster_fang", "min": 2, "max": 3, "chance": 0.90},
		{"item_id": "aether_shard", "min": 1, "max": 3, "chance": 0.85},
	]
	m.set_base_stats(520.0, 160.0)
	m.position = pos
	m.set_home_pos(pos)
	m.setup_collision(2.65, 12.0, true)
	_build_cliff_stalker_visuals(m)
	m.ensure_contact_shadow(4.20, 0.54)
	return m


# ===========================================================================
# Visual Builders (Exact Slime Style, Outward CW Normals, Forward = -Z)
# ===========================================================================

static func _build_cave_boar_visuals(m: CaveBoarMonster) -> void:
	var vroot := Node3D.new()
	vroot.name = "VisualRoot"
	m.add_child(vroot)
	m.set_visual_root(vroot)

	var pivot := Node3D.new()
	pivot.name = "BodyPivot"
	vroot.add_child(pivot)

	var coat_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.47, 0.31, 0.22, 1.0), "albedo_saturation": 0.96, "rim_intensity": 0.14})
	var slate_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.28, 0.33, 0.43, 1.0), "albedo_saturation": 1.02, "rim_intensity": 0.16})
	var hoof_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.24, 0.22, 0.28, 1.0), "albedo_saturation": 0.88})
	var tusk_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.86, 0.80, 0.68, 1.0), "albedo_saturation": 0.85, "edge_strength": 0.40})
	var eye_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.14, 0.12, 0.17, 1.0), "edge_strength": 0.25, "under_fade": 0.15})

	var torso := SphereMesh.new()
	torso.radius = 0.56
	torso.height = 1.62
	torso.radial_segments = 16
	torso.rings = 10
	pivot.add_child(_make_cel_mesh(torso, coat_mat, "Torso", Vector3(0.0, 0.86, 0.04), Vector3(90.0, 0.0, 0.0), Vector3(1.04, 1.0, 0.94)))

	var hump := SphereMesh.new()
	hump.radius = 0.46
	hump.height = 0.98
	pivot.add_child(_make_cel_mesh(hump, slate_mat, "ShoulderHump", Vector3(0.0, 1.04, -0.28), Vector3(72.0, 0.0, 0.0), Vector3(1.0, 1.0, 0.95)))

	var crest_box: ArrayMesh = _get_beveled_box(Vector3(0.22, 0.34, 1.08), 0.07)
	pivot.add_child(_make_cel_mesh(crest_box, slate_mat, "SpineCrest", Vector3(0.0, 1.38, -0.08), Vector3(-12.0, 0.0, 0.0)))

	var head := Node3D.new()
	head.name = "HeadPivot"
	head.position = Vector3(0.0, 0.94, -0.70)
	pivot.add_child(head)

	var skull := SphereMesh.new()
	skull.radius = 0.38
	skull.height = 0.84
	head.add_child(_make_cel_mesh(skull, coat_mat, "Skull", Vector3(0.0, 0.02, -0.14), Vector3(90.0, 0.0, 0.0), Vector3(0.95, 1.0, 0.92)))

	var snout := CylinderMesh.new()
	snout.top_radius = 0.17
	snout.bottom_radius = 0.28
	snout.height = 0.48
	snout.radial_segments = 12
	head.add_child(_make_cel_mesh(snout, slate_mat, "Snout", Vector3(0.0, -0.08, -0.50), Vector3(-84.0, 0.0, 0.0)))

	var nose_pad := CylinderMesh.new()
	nose_pad.top_radius = 0.16
	nose_pad.bottom_radius = 0.16
	nose_pad.height = 0.07
	nose_pad.radial_segments = 12
	head.add_child(_make_cel_mesh(nose_pad, hoof_mat, "NosePad", Vector3(0.0, -0.10, -0.75), Vector3(90.0, 0.0, 0.0)))

	var tusk_mesh := CylinderMesh.new()
	tusk_mesh.top_radius = 0.015
	tusk_mesh.bottom_radius = 0.055
	tusk_mesh.height = 0.46
	tusk_mesh.radial_segments = 8
	var ear_mesh: ArrayMesh = _get_beveled_box(Vector3(0.16, 0.26, 0.10), 0.03)
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.058
	eye_mesh.height = 0.116

	for side in [-1.0, 1.0]:
		var tag: String = "L" if side < 0.0 else "R"
		head.add_child(_make_cel_mesh(tusk_mesh, tusk_mat, "Tusk_%s" % tag, Vector3(side * 0.20, -0.12, -0.60), Vector3(-36.0, side * 18.0, -side * 24.0)))
		head.add_child(_make_cel_mesh(ear_mesh, slate_mat, "Ear_%s" % tag, Vector3(side * 0.28, 0.30, 0.05), Vector3(-16.0, side * 12.0, -side * 28.0)))
		head.add_child(_make_cel_mesh(eye_mesh, eye_mat, "Eye_%s" % tag, Vector3(side * 0.24, 0.13, -0.34)))

	var tail_mesh := TorusMesh.new()
	tail_mesh.inner_radius = 0.06
	tail_mesh.outer_radius = 0.12
	pivot.add_child(_make_cel_mesh(tail_mesh, slate_mat, "Tail", Vector3(0.0, 1.02, 0.80), Vector3(0.0, 90.0, 20.0)))

	var leg_mesh := CylinderMesh.new()
	leg_mesh.top_radius = 0.14
	leg_mesh.bottom_radius = 0.10
	leg_mesh.height = 0.62
	leg_mesh.radial_segments = 10
	var hoof_mesh := CylinderMesh.new()
	hoof_mesh.top_radius = 0.105
	hoof_mesh.bottom_radius = 0.12
	hoof_mesh.height = 0.14
	hoof_mesh.radial_segments = 10

	var leg_coords: Array[Array] = [
		["Leg_FL", Vector3(-0.32, 0.64, -0.44)],
		["Leg_FR", Vector3(0.32, 0.64, -0.44)],
		["Leg_BL", Vector3(-0.34, 0.64, 0.46)],
		["Leg_BR", Vector3(0.34, 0.64, 0.46)],
	]
	var legs: Array[Node3D] = []
	for entry in leg_coords:
		var leg_p := Node3D.new()
		leg_p.name = str(entry[0])
		leg_p.position = entry[1] as Vector3
		leg_p.add_child(_make_cel_mesh(leg_mesh, coat_mat, "Shaft", Vector3(0.0, -0.28, 0.0)))
		leg_p.add_child(_make_cel_mesh(hoof_mesh, hoof_mat, "Hoof", Vector3(0.0, -0.57, 0.0)))
		pivot.add_child(leg_p)
		legs.append(leg_p)

	m.set_rig(pivot, head, legs)
	_attach_weakpoint_marker(m, Vector3(0.0, m.get_weakpoint_local_y(), -0.55), "WeakpointMarker")


static func _build_stone_back_brute_visuals(m: StoneBackBruteMonster) -> void:
	var vroot := Node3D.new()
	vroot.name = "VisualRoot"
	m.add_child(vroot)
	m.set_visual_root(vroot)

	var torso_p := Node3D.new()
	torso_p.name = "TorsoPivot"
	torso_p.position = Vector3(0.0, 2.55, 0.0)
	vroot.add_child(torso_p)

	var flesh_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.37, 0.40, 0.46, 1.0), "albedo_saturation": 0.92, "rim_intensity": 0.14})
	var stone_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "stone_prop", "base_color": Color(0.51, 0.55, 0.59, 1.0), "albedo_saturation": 0.80, "edge_strength": 0.36})
	var moss_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.31, 0.54, 0.36, 1.0), "albedo_saturation": 0.94, "edge_strength": 0.40})
	var crystal_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "crystal", "base_color": Color(0.38, 0.84, 0.92, 1.0), "self_glow": 0.68, "matte_shine": 0.90, "rim_color": Color(0.62, 0.96, 1.0, 1.0), "rim_intensity": 0.28})
	var eye_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "crystal", "base_color": Color(0.96, 0.72, 0.28, 1.0), "self_glow": 0.78, "matte_shine": 0.60, "edge_strength": 0.25})

	var pelvis_mesh: ArrayMesh = _get_beveled_box(Vector3(2.35, 1.15, 1.70), 0.24)
	torso_p.add_child(_make_cel_mesh(pelvis_mesh, flesh_mat, "Pelvis", Vector3(0.0, -0.35, 0.05)))

	var chest_mesh: ArrayMesh = _get_beveled_box(Vector3(3.15, 2.30, 2.35), 0.38)
	torso_p.add_child(_make_cel_mesh(chest_mesh, flesh_mat, "ChestCore", Vector3(0.0, 1.05, -0.10), Vector3(10.0, 0.0, 0.0)))

	var back_slab: ArrayMesh = _get_beveled_box(Vector3(3.35, 1.75, 1.85), 0.32)
	torso_p.add_child(_make_cel_mesh(back_slab, stone_mat, "BackStoneSlab", Vector3(0.0, 1.98, 0.56), Vector3(-16.0, 0.0, 0.0)))

	var upper_slab: ArrayMesh = _get_beveled_box(Vector3(2.45, 1.05, 1.45), 0.24)
	torso_p.add_child(_make_cel_mesh(upper_slab, stone_mat, "CrownRidgeSlab", Vector3(0.0, 2.86, 0.32), Vector3(-8.0, 0.0, 0.0)))

	var moss_cap: ArrayMesh = _get_beveled_box(Vector3(2.65, 0.42, 1.55), 0.16)
	torso_p.add_child(_make_cel_mesh(moss_cap, moss_mat, "BackMoss", Vector3(0.0, 3.24, 0.28), Vector3(-6.0, 0.0, 0.0)))

	# Embedded Aether Shard weakpoint crystal cluster (visual cue for kneeling weakpoint & drop)
	var shard_mesh := CylinderMesh.new()
	shard_mesh.top_radius = 0.05
	shard_mesh.bottom_radius = 0.26
	shard_mesh.height = 1.15
	shard_mesh.radial_segments = 6
	torso_p.add_child(_make_cel_mesh(shard_mesh, crystal_mat, "AetherCoreShard_L", Vector3(-0.62, 2.52, -0.78), Vector3(-22.0, 0.0, 16.0)))
	torso_p.add_child(_make_cel_mesh(shard_mesh, crystal_mat, "AetherCoreShard_R", Vector3(0.68, 2.42, -0.72), Vector3(-18.0, 0.0, -20.0), Vector3(0.85, 0.85, 0.85)))
	var core_gem := SphereMesh.new()
	core_gem.radius = 0.42
	core_gem.height = 0.84
	torso_p.add_child(_make_cel_mesh(core_gem, crystal_mat, "ChestCoreGem", Vector3(0.0, 1.40, -1.20)))

	var head_mesh: ArrayMesh = _get_beveled_box(Vector3(1.55, 1.25, 1.40), 0.26)
	torso_p.add_child(_make_cel_mesh(head_mesh, stone_mat, "Head", Vector3(0.0, 2.08, -1.18), Vector3(8.0, 0.0, 0.0)))
	var jaw_mesh: ArrayMesh = _get_beveled_box(Vector3(1.22, 0.48, 0.92), 0.14)
	torso_p.add_child(_make_cel_mesh(jaw_mesh, flesh_mat, "Jaw", Vector3(0.0, 1.38, -1.32)))
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.14
	eye_mesh.height = 0.28
	torso_p.add_child(_make_cel_mesh(eye_mesh, eye_mat, "Eye_L", Vector3(-0.36, 2.12, -1.84)))
	torso_p.add_child(_make_cel_mesh(eye_mesh, eye_mat, "Eye_R", Vector3(0.36, 2.12, -1.84)))

	var pauldron_mesh: ArrayMesh = _get_beveled_box(Vector3(1.48, 1.05, 1.50), 0.24)
	var pauldron_moss: ArrayMesh = _get_beveled_box(Vector3(1.36, 0.32, 1.38), 0.12)
	var upper_arm_mesh: ArrayMesh = _get_beveled_box(Vector3(0.95, 1.65, 0.95), 0.22)
	var forearm_mesh: ArrayMesh = _get_beveled_box(Vector3(1.32, 2.05, 1.36), 0.28)
	var fist_mesh: ArrayMesh = _get_beveled_box(Vector3(1.48, 1.02, 1.48), 0.24)

	var left_arm: Node3D = null
	var right_arm: Node3D = null
	for side in [-1.0, 1.0]:
		var arm_p := Node3D.new()
		arm_p.name = "Arm_L" if side < 0.0 else "Arm_R"
		arm_p.position = Vector3(side * 2.18, 1.88, -0.08)
		arm_p.add_child(_make_cel_mesh(pauldron_mesh, stone_mat, "Pauldron", Vector3(side * 0.08, 0.26, 0.0)))
		arm_p.add_child(_make_cel_mesh(pauldron_moss, moss_mat, "PauldronMoss", Vector3(side * 0.08, 0.84, 0.02)))
		arm_p.add_child(_make_cel_mesh(upper_arm_mesh, flesh_mat, "UpperArm", Vector3(side * 0.18, -0.82, 0.0)))
		arm_p.add_child(_make_cel_mesh(forearm_mesh, stone_mat, "ForeArm", Vector3(side * 0.22, -2.28, -0.26), Vector3(-16.0, 0.0, 0.0)))
		arm_p.add_child(_make_cel_mesh(fist_mesh, stone_mat, "Fist", Vector3(side * 0.22, -3.44, -0.52)))
		torso_p.add_child(arm_p)
		if side < 0.0:
			left_arm = arm_p
		else:
			right_arm = arm_p

	var thigh_mesh: ArrayMesh = _get_beveled_box(Vector3(1.08, 1.38, 1.12), 0.22)
	var shin_mesh: ArrayMesh = _get_beveled_box(Vector3(1.24, 1.32, 1.28), 0.24)
	var foot_mesh: ArrayMesh = _get_beveled_box(Vector3(1.36, 0.48, 1.72), 0.14)
	var left_leg: Node3D = null
	var right_leg: Node3D = null
	for side in [-1.0, 1.0]:
		var leg_p := Node3D.new()
		leg_p.name = "Leg_L" if side < 0.0 else "Leg_R"
		leg_p.position = Vector3(side * 0.88, 2.24, 0.0)
		leg_p.add_child(_make_cel_mesh(thigh_mesh, flesh_mat, "Thigh", Vector3(0.0, -0.52, 0.0)))
		leg_p.add_child(_make_cel_mesh(shin_mesh, stone_mat, "Shin", Vector3(0.0, -1.48, 0.06)))
		leg_p.add_child(_make_cel_mesh(foot_mesh, stone_mat, "Foot", Vector3(0.0, -2.00, -0.22)))
		vroot.add_child(leg_p)
		if side < 0.0:
			left_leg = leg_p
		else:
			right_leg = leg_p

	m.set_rig(torso_p, left_arm, right_arm, left_leg, right_leg)
	_attach_weakpoint_marker(m, Vector3(0.0, m.get_weakpoint_local_y(), -1.15), "WeakpointMarker")


static func _build_hollow_warlord_visuals(m: HollowWarlordMonster) -> void:
	var vroot := Node3D.new()
	vroot.name = "VisualRoot"
	m.add_child(vroot)
	m.set_visual_root(vroot)

	var cel_opts: Dictionary = _make_warlord_cel_opts()
	if ResourceLoader.exists(WARLORD_GLB_PATH):
		var ps: PackedScene = load(WARLORD_GLB_PATH) as PackedScene
		if ps != null:
			var model: Node = ps.instantiate()
			if model is Node3D:
				var m3 := model as Node3D
				m3.name = "GoblinWarlordModel"
				var s: float = WARLORD_TARGET_HEIGHT_M / WARLORD_NATIVE_HEIGHT_M
				m3.scale = Vector3(s, s, s)
				# goblin_warlord_v3 toes point along +Z; rotate PI to face GiantMonsterBase -Z.
				m3.rotation.y = PI
				vroot.add_child(m3)
				SlimeMat.apply_to_glb(m3, cel_opts)
				_attach_warlord_gear(m3, cel_opts)
				var aps: Array[Node] = m3.find_children("*", "AnimationPlayer", true, false)
				if not aps.is_empty():
					m.set_anim_player(aps[0] as AnimationPlayer)

	_attach_weakpoint_marker(m, Vector3(0.0, m.get_weakpoint_local_y(), -0.65), "WeakpointMarker")


static func _attach_warlord_gear(model: Node3D, cel_opts: Dictionary) -> void:
	var skels: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var skel: Skeleton3D = skels[0] as Skeleton3D
	var sockets: Dictionary = _get_warlord_sockets()
	var attachments: Array[Array] = [
		["Socket_Weapon_R", "mixamorig_RightHand", WARLORD_CLUB_GLB_PATH, "WarlordClub"],
		["Socket_Shield_L", "mixamorig_LeftForeArm", WARLORD_SHIELD_GLB_PATH, "WarlordShield"],
		["Socket_Horn_Waist", "mixamorig_Hips", WARLORD_HORN_GLB_PATH, "WarlordHorn"],
	]
	for spec in attachments:
		var sock_key: String = str(spec[0])
		var bone_name: String = str(spec[1])
		var glb_path: String = str(spec[2])
		var node_name: String = str(spec[3])
		if skel.find_bone(bone_name) < 0 or not ResourceLoader.exists(glb_path):
			continue
		var sock_cfg: Dictionary = sockets.get(sock_key, {}) as Dictionary
		var att := BoneAttachment3D.new()
		att.name = sock_key
		att.bone_name = bone_name
		skel.add_child(att)
		var gear_ps: PackedScene = load(glb_path) as PackedScene
		if gear_ps == null:
			continue
		var gear_node: Node = gear_ps.instantiate()
		if gear_node is Node3D:
			var g3 := gear_node as Node3D
			g3.name = node_name
			_apply_socket_transform(g3, sock_cfg)
			if sock_key == "Socket_Shield_L":
				# Align shield face (+Z) to bone -Z (forward in idle/hit, outward -X in run)
				# and tall axis (+Y) to bone -X so it never lies flat across the chest.
				var sh_scl: Vector3 = g3.scale
				g3.position = Vector3(0.0, 0.135, -0.055) * WARLORD_BONE_UNIT_SCALE
				g3.basis = Basis(Vector3(0.0, -1.0, 0.0), Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0)).scaled(sh_scl)
			att.add_child(g3)
			SlimeMat.apply_to_glb(g3, cel_opts)


static func _build_cliff_stalker_visuals(m: CliffStalkerMonster) -> void:
	var vroot := Node3D.new()
	vroot.name = "VisualRoot"
	m.add_child(vroot)
	m.set_visual_root(vroot)

	var body := Node3D.new()
	body.name = "BodyPivot"
	body.position = Vector3(0.0, 5.4, 0.0)
	vroot.add_child(body)

	# Deep indigo-blue chitin (never black per Slime Style Rule 9) + warm ivory bone + coral core
	var chitin_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.24, 0.27, 0.38, 1.0), "albedo_saturation": 1.06, "matte_shine": 0.22, "rim_intensity": 0.18})
	var bone_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.84, 0.78, 0.66, 1.0), "albedo_saturation": 0.88, "edge_strength": 0.44})
	var joint_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "organic", "base_color": Color(0.66, 0.28, 0.32, 1.0), "albedo_saturation": 1.04, "edge_strength": 0.45})
	var core_mat: ShaderMaterial = SlimeMat.make_cel({"preset": "crystal", "base_color": Color(0.96, 0.40, 0.34, 1.0), "self_glow": 0.74, "matte_shine": 0.86, "rim_color": Color(1.0, 0.62, 0.50, 1.0), "rim_intensity": 0.28})

	var thorax_mesh: ArrayMesh = _get_beveled_box(Vector3(3.1, 2.7, 4.4), 0.52)
	body.add_child(_make_cel_mesh(thorax_mesh, chitin_mat, "Thorax", Vector3(0.0, 0.8, -0.6), Vector3(-16.0, 0.0, 0.0)))

	var abdomen_mesh: ArrayMesh = _get_beveled_box(Vector3(2.8, 3.2, 5.2), 0.58)
	body.add_child(_make_cel_mesh(abdomen_mesh, chitin_mat, "Abdomen", Vector3(0.0, 2.35, 3.35), Vector3(26.0, 0.0, 0.0)))

	var crest_plate: ArrayMesh = _get_beveled_box(Vector3(1.15, 2.6, 1.45), 0.26)
	body.add_child(_make_cel_mesh(crest_plate, bone_mat, "AbdomenCrest", Vector3(0.0, 4.95, 4.15), Vector3(22.0, 0.0, 0.0)))

	var neck_mesh: ArrayMesh = _get_beveled_box(Vector3(1.7, 3.2, 1.8), 0.34)
	body.add_child(_make_cel_mesh(neck_mesh, joint_mat, "Neck", Vector3(0.0, 2.35, -2.55), Vector3(22.0, 0.0, 0.0)))

	var skull_mesh: ArrayMesh = _get_beveled_box(Vector3(2.2, 1.7, 3.2), 0.38)
	body.add_child(_make_cel_mesh(skull_mesh, bone_mat, "Skull", Vector3(0.0, 3.95, -3.95), Vector3(12.0, 0.0, 0.0)))

	var crown_horn := CylinderMesh.new()
	crown_horn.top_radius = 0.06
	crown_horn.bottom_radius = 0.28
	crown_horn.height = 2.8
	crown_horn.radial_segments = 8
	body.add_child(_make_cel_mesh(crown_horn, bone_mat, "CrownHorn_L", Vector3(-0.78, 5.45, -3.05), Vector3(-28.0, 0.0, 14.0)))
	body.add_child(_make_cel_mesh(crown_horn, bone_mat, "CrownHorn_R", Vector3(0.78, 5.45, -3.05), Vector3(-28.0, 0.0, -14.0)))

	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.26
	eye_mesh.height = 0.52
	body.add_child(_make_cel_mesh(eye_mesh, core_mat, "Eye_L", Vector3(-0.74, 4.18, -5.25)))
	body.add_child(_make_cel_mesh(eye_mesh, core_mat, "Eye_R", Vector3(0.74, 4.18, -5.25)))

	var mandible_mesh := CylinderMesh.new()
	mandible_mesh.top_radius = 0.05
	mandible_mesh.bottom_radius = 0.22
	mandible_mesh.height = 1.65
	mandible_mesh.radial_segments = 6
	body.add_child(_make_cel_mesh(mandible_mesh, bone_mat, "Mandible_L", Vector3(-0.62, 3.15, -5.25), Vector3(-68.0, 14.0, 0.0)))
	body.add_child(_make_cel_mesh(mandible_mesh, bone_mat, "Mandible_R", Vector3(0.62, 3.15, -5.25), Vector3(-68.0, -14.0, 0.0)))

	var core_orb := SphereMesh.new()
	core_orb.radius = 0.85
	core_orb.height = 1.70
	body.add_child(_make_cel_mesh(core_orb, core_mat, "ThoraxWeakpointCore", Vector3(0.0, 0.72, -2.55)))

	var upper_arm: ArrayMesh = _get_beveled_box(Vector3(0.95, 3.2, 0.95), 0.22)
	var blade_mesh: ArrayMesh = _get_curved_blade_mesh(4.8, 1.25, 0.40, 0.0)
	var scythe_l: Node3D = null
	var scythe_r: Node3D = null
	for side in [-1.0, 1.0]:
		var sc_p := Node3D.new()
		sc_p.name = "ScytheArm_L" if side < 0.0 else "ScytheArm_R"
		sc_p.position = Vector3(side * 2.05, 2.15, -2.05)
		sc_p.add_child(_make_cel_mesh(upper_arm, chitin_mat, "UpperArm", Vector3(side * 0.45, -0.35, -1.05), Vector3(-68.0, 0.0, side * 14.0)))
		sc_p.add_child(_make_cel_mesh(blade_mesh, bone_mat, "ScytheBlade", Vector3(side * 0.72, -0.85, -2.35), Vector3(-52.0, side * 12.0, 0.0)))
		body.add_child(sc_p)
		if side < 0.0:
			scythe_l = sc_p
		else:
			scythe_r = sc_p

	var femur_mesh: ArrayMesh = _get_beveled_box(Vector3(0.88, 4.6, 0.92), 0.20)
	var tibia_mesh: ArrayMesh = _get_beveled_box(Vector3(0.68, 5.8, 0.74), 0.16)
	var claw_mesh := CylinderMesh.new()
	claw_mesh.top_radius = 0.08
	claw_mesh.bottom_radius = 0.34
	claw_mesh.height = 1.35
	claw_mesh.radial_segments = 6

	var leg_specs: Array[Array] = [
		["Leg_FL", -1.0, -0.45, -26.0],
		["Leg_FR", 1.0, -0.45, -26.0],
		["Leg_BL", -1.0, 2.55, 22.0],
		["Leg_BR", 1.0, 2.55, 22.0],
	]
	var legs: Array[Node3D] = []
	for spec in leg_specs:
		var side_f: float = float(spec[1])
		var z_pos: float = float(spec[2])
		var yaw_deg: float = -float(spec[3]) * side_f
		var leg_p := Node3D.new()
		leg_p.name = str(spec[0])
		leg_p.position = Vector3(side_f * 1.55, 0.35, z_pos)
		leg_p.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
		leg_p.add_child(_make_cel_mesh(femur_mesh, chitin_mat, "Femur", Vector3(side_f * 1.65, 1.45, 0.0), Vector3(0.0, 0.0, side_f * -46.0)))
		leg_p.add_child(_make_cel_mesh(tibia_mesh, bone_mat, "Tibia", Vector3(side_f * 3.55, -1.95, 0.0), Vector3(0.0, 0.0, side_f * 18.0)))
		leg_p.add_child(_make_cel_mesh(claw_mesh, joint_mat, "Claw", Vector3(side_f * 4.25, -5.05, -0.15), Vector3(180.0, 0.0, 0.0)))
		body.add_child(leg_p)
		legs.append(leg_p)

	m.set_rig(body, scythe_l, scythe_r, legs)
	_attach_weakpoint_marker(m, Vector3(0.0, m.get_weakpoint_local_y(), -2.4), "WeakpointMarker")


# ===========================================================================
# Shared Procedural Sculpting & Material Helpers (Outward CW Normals!)
# ===========================================================================

static func _attach_weakpoint_marker(monster: _GiantMonsterBase, pos_local: Vector3, marker_name: String = "WeakpointMarker") -> Node3D:
	var wp := Node3D.new()
	wp.name = marker_name
	wp.position = pos_local
	wp.set_meta("weakpoint", true)
	wp.add_to_group(&"weakpoint")
	monster.add_child(wp)
	monster.set_weakpoint_node(wp)
	return wp


static func _make_cel_mesh(
	mesh: Mesh,
	mat: ShaderMaterial,
	node_name: String,
	pos: Vector3 = Vector3.ZERO,
	rot_deg: Vector3 = Vector3.ZERO,
	scl: Vector3 = Vector3.ONE,
	cast_shadow_mode: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.material_override = mat
	mi.cast_shadow = cast_shadow_mode
	return mi


## Builds a convex chamfered box ArrayMesh whose triangles are strictly wound CW
## (Godot 4 outward front face) with per-face normals pointing outward.
static func _get_beveled_box(size: Vector3, bevel: float) -> ArrayMesh:
	var key: String = "bbox_%.2f_%.2f_%.2f_%.2f" % [size.x, size.y, size.z, bevel]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var hx: float = maxf(0.05, size.x * 0.5)
	var hy: float = maxf(0.05, size.y * 0.5)
	var hz: float = maxf(0.05, size.z * 0.5)
	var b: float = clampf(bevel, 0.01, minf(hx, minf(hy, hz)) * 0.42)
	var ix: float = hx - b
	var iy: float = hy - b
	var iz: float = hz - b

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 6 main outer faces
	_add_outward_quad(st, Vector3(-ix, iy, hz), Vector3(ix, iy, hz), Vector3(ix, -iy, hz), Vector3(-ix, -iy, hz))
	_add_outward_quad(st, Vector3(ix, iy, -hz), Vector3(-ix, iy, -hz), Vector3(-ix, -iy, -hz), Vector3(ix, -iy, -hz))
	_add_outward_quad(st, Vector3(hx, iy, iz), Vector3(hx, iy, -iz), Vector3(hx, -iy, -iz), Vector3(hx, -iy, iz))
	_add_outward_quad(st, Vector3(-hx, iy, -iz), Vector3(-hx, iy, iz), Vector3(-hx, -iy, iz), Vector3(-hx, -iy, -iz))
	_add_outward_quad(st, Vector3(-ix, hy, -iz), Vector3(ix, hy, -iz), Vector3(ix, hy, iz), Vector3(-ix, hy, iz))
	_add_outward_quad(st, Vector3(-ix, -hy, iz), Vector3(ix, -hy, iz), Vector3(ix, -hy, -iz), Vector3(-ix, -hy, -iz))

	# 12 chamfered edge bevel quads
	_add_outward_quad(st, Vector3(-ix, hy, iz), Vector3(ix, hy, iz), Vector3(ix, iy, hz), Vector3(-ix, iy, hz))
	_add_outward_quad(st, Vector3(ix, hy, -iz), Vector3(-ix, hy, -iz), Vector3(-ix, iy, -hz), Vector3(ix, iy, -hz))
	_add_outward_quad(st, Vector3(ix, hy, iz), Vector3(ix, hy, -iz), Vector3(hx, iy, -iz), Vector3(hx, iy, iz))
	_add_outward_quad(st, Vector3(-ix, hy, -iz), Vector3(-ix, hy, iz), Vector3(-hx, iy, iz), Vector3(-hx, iy, -iz))
	_add_outward_quad(st, Vector3(-ix, -iy, hz), Vector3(ix, -iy, hz), Vector3(ix, -hy, iz), Vector3(-ix, -hy, iz))
	_add_outward_quad(st, Vector3(ix, -iy, -hz), Vector3(-ix, -iy, -hz), Vector3(-ix, -hy, -iz), Vector3(ix, -hy, -iz))
	_add_outward_quad(st, Vector3(hx, -iy, iz), Vector3(hx, -iy, -iz), Vector3(ix, -hy, -iz), Vector3(ix, -hy, iz))
	_add_outward_quad(st, Vector3(-hx, -iy, -iz), Vector3(-hx, -iy, iz), Vector3(-ix, -hy, iz), Vector3(-ix, -hy, -iz))
	_add_outward_quad(st, Vector3(ix, iy, hz), Vector3(hx, iy, iz), Vector3(hx, -iy, iz), Vector3(ix, -iy, hz))
	_add_outward_quad(st, Vector3(-hx, iy, iz), Vector3(-ix, iy, hz), Vector3(-ix, -iy, hz), Vector3(-hx, -iy, iz))
	_add_outward_quad(st, Vector3(hx, iy, -iz), Vector3(ix, iy, -hz), Vector3(ix, -iy, -hz), Vector3(hx, -iy, -iz))
	_add_outward_quad(st, Vector3(-ix, iy, -hz), Vector3(-hx, iy, -iz), Vector3(-hx, -iy, -iz), Vector3(-ix, -iy, -hz))

	# 8 corner bevel triangles
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var px := Vector3(sx * hx, sy * iy, sz * iz)
				var py := Vector3(sx * ix, sy * hy, sz * iz)
				var pz := Vector3(sx * ix, sy * iy, sz * hz)
				_add_outward_tri(st, px, py, pz, Vector3.ZERO)

	st.index()
	var am: ArrayMesh = st.commit()
	_mesh_cache[key] = am
	return am


## Builds a smooth curved scythe blade loft with strictly outward CW triangles.
static func _get_curved_blade_mesh(length: float, base_width: float, thickness: float, curve_x: float) -> ArrayMesh:
	var key: String = "blade_%.2f_%.2f_%.2f_%.2f" % [length, base_width, thickness, curve_x]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	const SEGS: int = 8
	var rings: Array[Array] = []
	for i in range(SEGS + 1):
		var t: float = float(i) / float(SEGS)
		var y: float = -t * length
		var z_off: float = -sin(t * PI * 0.65) * length * 0.42
		var x_off: float = curve_x * t * t
		var w: float = maxf(0.06, base_width * (1.0 - t * 0.88) * (1.0 + 0.25 * sin(t * PI)))
		var th: float = maxf(0.04, thickness * (1.0 - t * 0.84))
		var c := Vector3(x_off, y, z_off)
		rings.append([
			c + Vector3(0.0, 0.0, -w * 0.58),
			c + Vector3(th * 0.5, 0.0, 0.0),
			c + Vector3(0.0, 0.0, w * 0.42),
			c + Vector3(-th * 0.5, 0.0, 0.0),
		])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(SEGS):
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		var mid := Vector3.ZERO
		for p in r0:
			mid += p as Vector3
		for p in r1:
			mid += p as Vector3
		mid *= 0.125
		for j in range(4):
			var jn: int = (j + 1) % 4
			var a: Vector3 = r0[j] as Vector3
			var b: Vector3 = r0[jn] as Vector3
			var c_pt: Vector3 = r1[jn] as Vector3
			var d: Vector3 = r1[j] as Vector3
			_add_outward_tri(st, a, b, c_pt, mid)
			_add_outward_tri(st, a, c_pt, d, mid)

	var top_r: Array = rings[0]
	var top_c: Vector3 = ((top_r[0] as Vector3) + (top_r[1] as Vector3) + (top_r[2] as Vector3) + (top_r[3] as Vector3)) * 0.25
	for j in range(4):
		var jn: int = (j + 1) % 4
		_add_outward_tri(st, top_r[j] as Vector3, top_r[jn] as Vector3, top_c, top_c + Vector3(0.0, -0.5, 0.0))

	var tip_r: Array = rings[SEGS]
	var tip_c: Vector3 = ((tip_r[0] as Vector3) + (tip_r[1] as Vector3) + (tip_r[2] as Vector3) + (tip_r[3] as Vector3)) * 0.25 + Vector3(0.0, -0.45, -0.35)
	for j in range(4):
		var jn: int = (j + 1) % 4
		_add_outward_tri(st, tip_r[j] as Vector3, tip_r[jn] as Vector3, tip_c, tip_c + Vector3(0.0, 0.5, 0.35))

	st.index()
	var am: ArrayMesh = st.commit()
	_mesh_cache[key] = am
	return am


static func _add_outward_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_add_outward_tri(st, a, b, c, Vector3.ZERO)
	_add_outward_tri(st, a, c, d, Vector3.ZERO)


## Adds a triangle oriented CW when viewed from outside (Godot 4 front face),
## computing an explicit outward normal relative to ref_inside.
static func _add_outward_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ref_inside: Vector3) -> void:
	var tri_center: Vector3 = (a + b + c) / 3.0
	var out_dir: Vector3 = tri_center - ref_inside
	if out_dir.length_squared() < 1e-8:
		out_dir = Vector3.UP
	var raw_n: Vector3 = (c - a).cross(b - a)
	var v1: Vector3 = a
	var v2: Vector3 = b
	var v3: Vector3 = c
	if raw_n.dot(out_dir) < 0.0:
		v2 = c
		v3 = b
		raw_n = (v3 - v1).cross(v2 - v1)
	var n: Vector3 = raw_n.normalized() if raw_n.length_squared() > 1e-8 else out_dir.normalized()
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(v1)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(v2)
	st.set_normal(n)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(v3)


static func _make_warlord_cel_opts() -> Dictionary:
	return {
		"preset": "character",
		"albedo_saturation": 1.08,
		"rim_intensity": 0.20,
		"surfaces": {
			"WarlordIronMat": {"preset": "metal", "gloss": 0.68},
			"WarlordDarkIronMat": {"preset": "metal", "gloss": 0.62},
			"WarlordBrassMat": {"preset": "metal", "gloss": 0.72},
			"WarlordVioletShardMat": {
				"preset": "crystal",
				"self_glow": 0.72,
				"matte_shine": 0.88,
				"rim_color": Color(0.72, 0.44, 1.0, 1.0),
				"rim_intensity": 0.28,
				"emissive_tint": Color(0.82, 0.52, 1.0, 1.0),
				"emissive_strength": 1.25,
			},
			"WarlordLeatherMat": {"preset": "organic", "gloss": 0.0, "albedo_saturation": 0.90},
			"WarlordClothMat": {"preset": "organic", "gloss": 0.0, "albedo_saturation": 1.0},
			"WarlordBodyMat": {"preset": "character", "gloss": 0.0, "albedo_saturation": 1.08},
			"WarlordBoneMat": {"preset": "organic", "gloss": 0.0, "albedo_saturation": 0.88},
			"WarlordWoodMat": {"preset": "wood", "gloss": 0.0, "albedo_saturation": 0.82},
		},
	}


static func _get_warlord_sockets() -> Dictionary:
	if _warlord_sockets_loaded:
		return _warlord_sockets_cache
	_warlord_sockets_loaded = true
	if not FileAccess.file_exists(WARLORD_SOCKETS_PATH):
		return _warlord_sockets_cache
	var text: String = FileAccess.get_file_as_string(WARLORD_SOCKETS_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_warlord_sockets_cache = parsed as Dictionary
	return _warlord_sockets_cache


static func _apply_socket_transform(node: Node3D, socket_cfg: Dictionary) -> void:
	var pos_arr: Variant = socket_cfg.get("position_m", [0.0, 0.0, 0.0])
	if pos_arr is Array and (pos_arr as Array).size() >= 3:
		var pa: Array = pos_arr as Array
		node.position = Vector3(float(pa[0]), float(pa[1]), float(pa[2])) * WARLORD_BONE_UNIT_SCALE
	var quat_arr: Variant = socket_cfg.get("quat_xyzw", [0.0, 0.0, 0.0, 1.0])
	if quat_arr is Array and (quat_arr as Array).size() >= 4:
		var qa: Array = quat_arr as Array
		var q := Quaternion(float(qa[0]), float(qa[1]), float(qa[2]), float(qa[3]))
		if q.length_squared() > 0.0001:
			node.quaternion = q.normalized()
	var scl_arr: Variant = socket_cfg.get("scale", [1.0, 1.0, 1.0])
	if scl_arr is Array and (scl_arr as Array).size() >= 3:
		var sa: Array = scl_arr as Array
		node.scale = Vector3(float(sa[0]), float(sa[1]), float(sa[2])) * WARLORD_BONE_UNIT_SCALE


# ===========================================================================
# Monster Subclasses (Behavior & Procedural/Skeletal Animation)
# ===========================================================================

class CaveBoarMonster extends _GiantMonsterBase:
	var _body_pivot: Node3D = null
	var _head_pivot: Node3D = null
	var _legs: Array[Node3D] = []
	var _gait_phase: float = 0.0
	var _charge_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
	var _charge_speed: float = 13.5

	func set_rig(body_pivot: Node3D, head_pivot: Node3D, legs: Array[Node3D]) -> void:
		_body_pivot = body_pivot
		_head_pivot = head_pivot
		_legs = legs

	func _on_choose_attack(target_pos: Vector3, _dist: float) -> void:
		var my_pos: Vector3 = get_world_pos()
		var dir: Vector3 = target_pos - my_pos
		dir.y = 0.0
		if dir.length_squared() > 0.01:
			_charge_dir = dir.normalized()
		else:
			_charge_dir = Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
		var strike_origin: Vector3 = my_pos + _charge_dir * minf(dir.length(), 4.5)
		start_attack(
			"boar_charge",
			strike_origin,
			2.1,
			attack_damage,
			attack_poise_damage,
			attack_windup_s,
			true,
			Color(0.95, 0.56, 0.24, 1.0)
		)

	func _on_attack_active() -> void:
		active_attack_origin = get_world_pos() + _charge_dir * 2.4
		super._on_attack_active()

	func _on_tick_custom(dt: float) -> void:
		if state == "active" and active_attack_name == "boar_charge":
			velocity.x = _charge_dir.x * _charge_speed
			velocity.z = _charge_dir.z * _charge_speed
			active_attack_origin = get_world_pos() + _charge_dir * 1.15
		if _body_pivot == null:
			return
		var speed_xz: float = Vector2(velocity.x, velocity.z).length()
		var blend: float = minf(1.0, dt * 10.0)
		if speed_xz > 0.45 and (state == "patrol" or state == "chase" or state == "active"):
			_gait_phase += dt * clampf(speed_xz * 2.1, 4.0, 14.0)
			for i in range(_legs.size()):
				var phase_off: float = 0.0 if (i == 0 or i == 3) else PI
				_legs[i].rotation.x = sin(_gait_phase + phase_off) * 0.48
			_body_pivot.position.y = absf(sin(_gait_phase)) * 0.06
		else:
			for leg in _legs:
				leg.rotation.x = lerpf(leg.rotation.x, 0.0, blend)
			_body_pivot.position.y = lerpf(_body_pivot.position.y, 0.0, blend)
		if _head_pivot != null:
			var target_pitch: float = -0.34 if state == "windup" else (0.18 if state == "active" else 0.0)
			_head_pivot.rotation.x = lerpf(_head_pivot.rotation.x, target_pitch, blend)


class StoneBackBruteMonster extends _GiantMonsterBase:
	var _torso_pivot: Node3D = null
	var _left_arm: Node3D = null
	var _right_arm: Node3D = null
	var _left_leg: Node3D = null
	var _right_leg: Node3D = null
	var _gait_phase: float = 0.0
	var _attack_counter: int = 0

	func set_rig(
		torso_pivot: Node3D,
		left_arm: Node3D,
		right_arm: Node3D,
		left_leg: Node3D,
		right_leg: Node3D
	) -> void:
		_torso_pivot = torso_pivot
		_left_arm = left_arm
		_right_arm = right_arm
		_left_leg = left_leg
		_right_leg = right_leg

	func _on_choose_attack(target_pos: Vector3, _dist: float) -> void:
		_attack_counter += 1
		var my_pos: Vector3 = get_world_pos()
		if _attack_counter % 2 == 1:
			start_attack(
				"ground_stomp",
				my_pos,
				6.8,
				attack_damage,
				attack_poise_damage,
				1.18,
				false,
				Color(0.42, 0.86, 0.72, 1.0)
			)
		else:
			var dir: Vector3 = target_pos - my_pos
			dir.y = 0.0
			var origin: Vector3 = my_pos + (dir.normalized() * 3.1 if dir.length_squared() > 0.01 else Vector3(0.0, 0.0, -3.1))
			start_attack(
				"arm_smash",
				origin,
				5.2,
				attack_damage * 1.12,
				attack_poise_damage * 1.15,
				0.98,
				true,
				Color(0.95, 0.52, 0.18, 1.0)
			)

	func _on_tick_custom(dt: float) -> void:
		if _torso_pivot == null:
			return
		var blend: float = minf(1.0, dt * 7.5)
		var speed_xz: float = Vector2(velocity.x, velocity.z).length()
		var arm_l_target: float = 0.0
		var arm_r_target: float = 0.0
		if state == "windup":
			arm_l_target = -1.65
			arm_r_target = -1.65 if active_attack_name == "ground_stomp" else 0.35
		elif state == "active":
			arm_l_target = 0.65
			arm_r_target = 0.65
		elif speed_xz > 0.35 and (state == "patrol" or state == "chase"):
			_gait_phase += dt * clampf(speed_xz * 1.05, 2.2, 5.2)
			if _left_leg != null:
				_left_leg.rotation.x = sin(_gait_phase) * 0.32
			if _right_leg != null:
				_right_leg.rotation.x = -sin(_gait_phase) * 0.32
			arm_l_target = -sin(_gait_phase) * 0.25
			arm_r_target = sin(_gait_phase) * 0.25
			_torso_pivot.position.y = 2.55 + absf(sin(_gait_phase)) * 0.14
		else:
			if _left_leg != null:
				_left_leg.rotation.x = lerpf(_left_leg.rotation.x, 0.0, blend)
			if _right_leg != null:
				_right_leg.rotation.x = lerpf(_right_leg.rotation.x, 0.0, blend)
			_torso_pivot.position.y = lerpf(_torso_pivot.position.y, 2.55, blend)

		if _left_arm != null:
			_left_arm.rotation.x = lerpf(_left_arm.rotation.x, arm_l_target, blend)
		if _right_arm != null:
			_right_arm.rotation.x = lerpf(_right_arm.rotation.x, arm_r_target, blend)


class HollowWarlordMonster extends _GiantMonsterBase:
	var _anim_player: AnimationPlayer = null
	var _attack_counter: int = 0
	var _active_clip: String = ""

	func set_anim_player(ap: AnimationPlayer) -> void:
		_anim_player = ap
		if _anim_player == null:
			return
		for loop_name in ["idle", "run"]:
			if _anim_player.has_animation(loop_name):
				var anim: Animation = _anim_player.get_animation(loop_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
		_play_clip("idle", 1.0)

	func _play_clip(clip_name: String, speed: float = 1.0) -> void:
		if _anim_player == null or not _anim_player.has_animation(clip_name):
			return
		if _active_clip == clip_name and clip_name in ["idle", "run"]:
			return
		_active_clip = clip_name
		_anim_player.play(clip_name)
		_anim_player.speed_scale = speed

	func _on_enter_state(_old_state: String, new_state: String) -> void:
		match new_state:
			"patrol":
				_play_clip("idle", 1.0)
			"chase":
				_play_clip("run", 1.0)
			"windup":
				if active_attack_name == "shockwave_slam":
					_play_clip("heavy_slam", 0.85)
				else:
					_play_clip("delayed_sweep", 0.90)
			"recovery":
				_play_clip("idle", 1.0)
			"kneel", "parry_stun":
				_play_clip("hit", 0.65)
			"dead":
				# Hold recoil frame so GiantMonsterBase's topple does not double-rotate underground.
				_play_clip("hit", 0.0)

	func _on_choose_attack(target_pos: Vector3, _dist: float) -> void:
		_attack_counter += 1
		var my_pos: Vector3 = get_world_pos()
		var dir: Vector3 = target_pos - my_pos
		dir.y = 0.0
		var fwd: Vector3 = dir.normalized() if dir.length_squared() > 0.01 else Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
		if _attack_counter % 2 == 1:
			start_attack(
				"heavy_cleave",
				my_pos + fwd * 4.2,
				7.2,
				attack_damage,
				attack_poise_damage,
				1.05,
				true,
				Color(0.96, 0.42, 0.22, 1.0)
			)
		else:
			start_attack(
				"shockwave_slam",
				my_pos + fwd * 2.4,
				9.5,
				attack_damage * 1.18,
				attack_poise_damage * 1.25,
				1.30,
				false,
				Color(0.76, 0.36, 1.0, 1.0)
			)

	func _on_tick_custom(_dt: float) -> void:
		if state == "patrol":
			var speed_xz: float = Vector2(velocity.x, velocity.z).length()
			_play_clip("run" if speed_xz > 0.55 else "idle", 0.72 if speed_xz > 0.55 else 1.0)


class CliffStalkerMonster extends _GiantMonsterBase:
	var _body_pivot: Node3D = null
	var _scythe_l: Node3D = null
	var _scythe_r: Node3D = null
	var _legs: Array[Node3D] = []
	var _gait_phase: float = 0.0
	var _attack_counter: int = 0
	var _lunge_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
	var _leap_speed: float = 16.0

	func set_rig(body_pivot: Node3D, scythe_l: Node3D, scythe_r: Node3D, legs: Array[Node3D]) -> void:
		_body_pivot = body_pivot
		_scythe_l = scythe_l
		_scythe_r = scythe_r
		_legs = legs

	func _on_choose_attack(target_pos: Vector3, dist: float) -> void:
		_attack_counter += 1
		var my_pos: Vector3 = get_world_pos()
		var dir: Vector3 = target_pos - my_pos
		dir.y = 0.0
		_lunge_dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
		if dist > 9.5 or _attack_counter % 2 == 0:
			var land_pos: Vector3 = my_pos + _lunge_dir * minf(dist, 12.5)
			start_attack(
				"predator_leap",
				land_pos,
				9.0,
				attack_damage * 1.15,
				attack_poise_damage * 1.20,
				1.12,
				false,
				Color(0.95, 0.28, 0.42, 1.0)
			)
		else:
			start_attack(
				"scythe_swipe",
				my_pos + _lunge_dir * 4.8,
				8.2,
				attack_damage,
				attack_poise_damage,
				0.90,
				true,
				Color(0.95, 0.34, 0.32, 1.0)
			)

	func _on_attack_active() -> void:
		if active_attack_name == "scythe_swipe":
			active_attack_origin = get_world_pos() + _lunge_dir * 4.2
		super._on_attack_active()

	func _on_tick_custom(dt: float) -> void:
		if state == "active":
			if active_attack_name == "scythe_swipe":
				velocity.x = _lunge_dir.x * 12.0
				velocity.z = _lunge_dir.z * 12.0
			elif active_attack_name == "predator_leap":
				var t: float = clampf(state_time / maxf(0.1, attack_active_s), 0.0, 1.0)
				velocity.x = _lunge_dir.x * _leap_speed
				velocity.z = _lunge_dir.z * _leap_speed
				if t < 0.5:
					velocity.y = 14.0 * (1.0 - t * 2.0)
				else:
					velocity.y = -18.0 * (t - 0.5) * 2.0
		if _body_pivot == null:
			return
		var blend: float = minf(1.0, dt * 8.5)
		var speed_xz: float = Vector2(velocity.x, velocity.z).length()
		var sc_l_pitch: float = 0.0
		var sc_r_pitch: float = 0.0
		if state == "windup":
			sc_l_pitch = -1.15
			sc_r_pitch = -1.15
		elif state == "active":
			sc_l_pitch = 0.85
			sc_r_pitch = 0.85
		elif speed_xz > 0.45 and (state == "patrol" or state == "chase"):
			_gait_phase += dt * clampf(speed_xz * 1.15, 2.8, 7.2)
			for i in range(_legs.size()):
				var p_off: float = 0.0 if (i == 0 or i == 3) else PI
				_legs[i].rotation.x = sin(_gait_phase + p_off) * 0.24
			_body_pivot.position.y = 5.4 + absf(sin(_gait_phase)) * 0.24
		else:
			for leg in _legs:
				leg.rotation.x = lerpf(leg.rotation.x, 0.0, blend)
			_body_pivot.position.y = lerpf(_body_pivot.position.y, 5.4, blend)

		if _scythe_l != null:
			_scythe_l.rotation.x = lerpf(_scythe_l.rotation.x, sc_l_pitch, blend)
		if _scythe_r != null:
			_scythe_r.rotation.x = lerpf(_scythe_r.rotation.x, sc_r_pitch, blend)
