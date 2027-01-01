class_name MobsHollows
extends RefCounted

## Biome 0 (HOLLOWS — Forest Dungeon Ruins) monster & wildlife factories for Abyssal Vale.
## All models use the exact Abyss Venture Slime Style (SlimeMat cel shaders,
## clean painted colour, shadows in each object's deeper hue, zero black outlines).
##
## Fauna & Monsters (forward = -Z to match GiantMonsterBase._face_direction, grounded y = 0):
## 1. Cave Boar (1.6 m) — forest_boar.glb, passive-until-hit agile wildlife, charge telegraph.
## 2. Forest Stag (2.15 m) — forest_stag.glb, skittish grazing prey (flees approaching players).
## 3. Stone-Back Brute (6.0 m) — stone_brute.glb, moss-armored stone golem + glowing cyan rune core.
## 4. Hollow Warlord (9.0 m) — goblin_warlord_v3.glb + club/vertical forearm shield/horn sockets.
## 5. Cliff Stalker (12.0 m) — cliff_stalker.glb, scaled apex predator, scythe lunge & leap.

const _GiantMonsterBase := preload("res://scripts/monsters/giant_monster_base.gd")

const BOAR_GLB_PATH: String = "res://assets/models/fauna/forest_boar.glb"
const BOAR_NATIVE_HEIGHT_M: float = 1.404
const BOAR_TARGET_HEIGHT_M: float = 1.60

const STAG_GLB_PATH: String = "res://assets/models/fauna/forest_stag.glb"
const STAG_NATIVE_HEIGHT_M: float = 2.15
const STAG_TARGET_HEIGHT_M: float = 2.15

const BRUTE_GLB_PATH: String = "res://assets/models/fauna/stone_brute.glb"
const BRUTE_NATIVE_HEIGHT_M: float = 6.00
const BRUTE_TARGET_HEIGHT_M: float = 6.00

const STALKER_GLB_PATH: String = "res://assets/models/fauna/cliff_stalker.glb"
const STALKER_NATIVE_HEIGHT_M: float = 4.50
const STALKER_TARGET_HEIGHT_M: float = 12.0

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

static var _scene_cache: Dictionary = {}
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
			"monster_id": "forest_stag",
			"factory": create_forest_stag,
			"weight": 3.4,
			"min_count": 2,
			"max_count": 3,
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
	m.approx_height_m = BOAR_TARGET_HEIGHT_M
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
	m.setup_collision(0.72, BOAR_TARGET_HEIGHT_M, true)
	_build_cave_boar_visuals(m)
	m.ensure_contact_shadow(1.25, 0.44)
	return m


static func create_forest_stag(pos: Vector3) -> _GiantMonsterBase:
	var m := ForestStagMonster.new()
	m.name = "ForestStag"
	m.monster_id = "forest_stag"
	m.display_name = "Forest Stag"
	m.biome_id = Contracts.BiomeId.HOLLOWS
	m.approx_height_m = STAG_TARGET_HEIGHT_M
	m.body_radius_m = 0.68
	m.move_speed = 6.8
	m.turn_speed = 6.8
	m.aggro_radius = 12.0
	m.leash_radius = 56.0
	m.attack_damage = 8.0
	m.attack_poise_damage = 8.0
	m.attack_range_m = 2.6
	m.attack_radius_m = 1.6
	m.attack_windup_s = 0.65
	m.attack_active_s = 0.22
	m.attack_recovery_s = 0.70
	m.attack_cooldown_s = 1.50
	m.attack_parryable = true
	m.kneel_duration_s = 2.6
	m.is_boss = false
	m.is_passive_until_hit = true
	m.is_skittish_prey = true
	m.flee_radius_m = 16.0
	m.weakpoint_height_ratio = 0.74
	m.weakpoint_kneel_height_m = 0.92
	m.weakpoint_radius_m = 0.60
	m.loot_table = [
		{"item_id": "stag_hide", "min": 1, "max": 2, "chance": 1.0},
		{"item_id": "stag_meat", "min": 1, "max": 2, "chance": 1.0},
		{"item_id": "ancient_bone", "min": 1, "max": 1, "chance": 0.45},
	]
	m.set_base_stats(48.0, 28.0)
	m.position = pos
	m.set_home_pos(pos)
	m.setup_collision(0.68, STAG_TARGET_HEIGHT_M, true)
	_build_forest_stag_visuals(m)
	m.ensure_contact_shadow(1.20, 0.42)
	return m


static func create_stone_back_brute(pos: Vector3) -> _GiantMonsterBase:
	var m := StoneBackBruteMonster.new()
	m.name = "StoneBackBrute"
	m.monster_id = "stone_back_brute"
	m.display_name = "Stone-Back Brute"
	m.biome_id = Contracts.BiomeId.HOLLOWS
	m.approx_height_m = BRUTE_TARGET_HEIGHT_M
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
	m.setup_collision(1.85, BRUTE_TARGET_HEIGHT_M, true)
	_build_stone_back_brute_visuals(m)
	m.ensure_contact_shadow(2.95, 0.50)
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
	m.approx_height_m = STALKER_TARGET_HEIGHT_M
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
	m.setup_collision(2.65, STALKER_TARGET_HEIGHT_M, true)
	_build_cliff_stalker_visuals(m)
	m.ensure_contact_shadow(4.75, 0.54)
	return m


# ===========================================================================
# Visual Builders (Sculpted Baku GLBs + Exact Slime Style, Forward = -Z)
# ===========================================================================

static func _build_cave_boar_visuals(m: CaveBoarMonster) -> void:
	var vroot := Node3D.new()
	vroot.name = "VisualRoot"
	m.add_child(vroot)
	m.set_visual_root(vroot)

	var body_pivot := Node3D.new()
	body_pivot.name = "BodyPivot"
	vroot.add_child(body_pivot)

	var model: Node3D = _instantiate_glb(BOAR_GLB_PATH, "ForestBoarModel")
	if model != null:
		var s: float = BOAR_TARGET_HEIGHT_M / BOAR_NATIVE_HEIGHT_M
		model.scale = Vector3.ONE * s
		# forest_boar.glb faces Godot -Z with hooves grounded flush at y = 0.
		body_pivot.add_child(model)
		SlimeMat.apply_to_glb(model, _make_boar_cel_opts())

	m.set_rig(body_pivot)
	_attach_weakpoint_marker(m, Vector3(0.0, m.get_weakpoint_local_y(), -0.65), "WeakpointMarker")


static func _build_forest_stag_visuals(m: ForestStagMonster) -> void:
	var vroot := Node3D.new()
	vroot.name = "VisualRoot"
	m.add_child(vroot)
	m.set_visual_root(vroot)

	var body_pivot := Node3D.new()
	body_pivot.name = "BodyPivot"
	vroot.add_child(body_pivot)

	var model: Node3D = _instantiate_glb(STAG_GLB_PATH, "ForestStagModel")
	if model != null:
		var s: float = STAG_TARGET_HEIGHT_M / STAG_NATIVE_HEIGHT_M
		model.scale = Vector3.ONE * s
		# forest_stag.glb faces Godot -Z with hooves grounded flush at y = 0.
		body_pivot.add_child(model)
		SlimeMat.apply_to_glb(model, _make_stag_cel_opts())

	m.set_rig(body_pivot)
	_attach_weakpoint_marker(m, Vector3(0.0, m.get_weakpoint_local_y(), -0.45), "WeakpointMarker")


static func _build_stone_back_brute_visuals(m: StoneBackBruteMonster) -> void:
	var vroot := Node3D.new()
	vroot.name = "VisualRoot"
	m.add_child(vroot)
	m.set_visual_root(vroot)

	var body_pivot := Node3D.new()
	body_pivot.name = "BodyPivot"
	vroot.add_child(body_pivot)

	var model: Node3D = _instantiate_glb(BRUTE_GLB_PATH, "StoneBruteModel")
	if model != null:
		var s: float = BRUTE_TARGET_HEIGHT_M / BRUTE_NATIVE_HEIGHT_M
		model.scale = Vector3.ONE * s
		# stone_brute.glb faces Godot -Z, height 6.0 m, feet flush at y = 0.
		body_pivot.add_child(model)
		SlimeMat.apply_to_glb(model, _make_brute_cel_opts())

	m.set_rig(body_pivot)
	_attach_weakpoint_marker(m, Vector3(0.0, m.get_weakpoint_local_y(), -1.10), "WeakpointMarker")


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

	var body_pivot := Node3D.new()
	body_pivot.name = "BodyPivot"
	vroot.add_child(body_pivot)

	var model: Node3D = _instantiate_glb(STALKER_GLB_PATH, "CliffStalkerModel")
	if model != null:
		# Scale 4.5 m sculpted predator up to towering 12.0 m apex predator; faces -Z, grounded y = 0.
		var s: float = STALKER_TARGET_HEIGHT_M / STALKER_NATIVE_HEIGHT_M
		model.scale = Vector3.ONE * s
		body_pivot.add_child(model)
		SlimeMat.apply_to_glb(model, _make_stalker_cel_opts())

	m.set_rig(body_pivot)
	_attach_weakpoint_marker(m, Vector3(0.0, m.get_weakpoint_local_y(), -2.4), "WeakpointMarker")


# ===========================================================================
# Shared Asset Loading & Slime Style Material Presets
# ===========================================================================

static func clear_caches() -> void:
	_scene_cache.clear()


static func _instantiate_glb(path: String, node_name: String) -> Node3D:
	var packed: PackedScene = _load_scene(path)
	if packed == null:
		push_warning("MobsHollows: missing GLB at %s" % path)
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


static func _attach_weakpoint_marker(monster: _GiantMonsterBase, pos_local: Vector3, marker_name: String = "WeakpointMarker") -> Node3D:
	var wp := Node3D.new()
	wp.name = marker_name
	wp.position = pos_local
	wp.set_meta("weakpoint", true)
	wp.add_to_group(&"weakpoint")
	monster.add_child(wp)
	monster.set_weakpoint_node(wp)
	return wp


static func _make_boar_cel_opts() -> Dictionary:
	return {
		"preset": "organic",
		"albedo_saturation": 1.02,
		"rim_intensity": 0.16,
		"self_glow": 0.14,
		"surfaces": {
			"BoarCoat": {"preset": "organic", "albedo_saturation": 1.00, "rim_intensity": 0.14},
			"BoarBristle": {"preset": "organic", "albedo_saturation": 0.94, "edge_strength": 0.44},
			"BoarBelly": {"preset": "organic", "albedo_saturation": 0.96, "under_fade": 0.24},
			"BoarSnout": {"preset": "organic", "albedo_saturation": 1.02, "matte_shine": 0.16},
			"BoarTusk": {"preset": "organic", "albedo_saturation": 0.85, "edge_strength": 0.34, "matte_shine": 0.22},
			"BoarHoof": {"preset": "organic", "albedo_saturation": 0.90, "edge_strength": 0.40},
			"BoarEye": {"preset": "crystal", "self_glow": 0.72, "matte_shine": 0.80, "edge_strength": 0.20, "rim_intensity": 0.22},
		},
	}


static func _make_stag_cel_opts() -> Dictionary:
	return {
		"preset": "organic",
		"albedo_saturation": 1.04,
		"rim_intensity": 0.18,
		"self_glow": 0.14,
		"surfaces": {
			"StagCoat": {"preset": "organic", "albedo_saturation": 1.04, "rim_intensity": 0.18},
			"StagDark": {"preset": "organic", "albedo_saturation": 0.96, "edge_strength": 0.44},
			"StagCream": {"preset": "organic", "albedo_saturation": 0.86, "edge_strength": 0.34, "under_fade": 0.20},
			"StagAntler": {"preset": "organic", "albedo_saturation": 0.84, "edge_strength": 0.36, "matte_shine": 0.12},
			"StagBurr": {"preset": "wood", "albedo_saturation": 0.86, "edge_strength": 0.42},
			"StagHoof": {"preset": "organic", "albedo_saturation": 0.90, "edge_strength": 0.38},
			"StagEye": {"preset": "organic", "matte_shine": 0.85, "edge_strength": 0.20, "under_fade": 0.12},
		},
	}


static func _make_brute_cel_opts() -> Dictionary:
	return {
		"preset": "stone_prop",
		"albedo_saturation": 0.92,
		"edge_strength": 0.36,
		"rim_intensity": 0.18,
		"self_glow": 0.14,
		"surfaces": {
			"BruteBasalt": {"preset": "stone_prop", "albedo_saturation": 0.92, "edge_strength": 0.42},
			"BruteStone": {"preset": "stone_prop", "albedo_saturation": 0.88, "edge_strength": 0.36},
			"BruteTrim": {"preset": "stone_prop", "albedo_saturation": 0.84, "edge_strength": 0.32},
			"BruteMoss": {"preset": "organic", "albedo_saturation": 1.00, "edge_strength": 0.40, "rim_intensity": 0.16},
			"BruteRune": {
				"preset": "crystal",
				"base_color": Color(0.28, 0.92, 1.0, 1.0),
				"self_glow": 0.92,
				"matte_shine": 0.92,
				"rim_color": Color(0.56, 0.98, 1.0, 1.0),
				"rim_intensity": 0.38,
				"emissive_tint": Color(0.28, 0.92, 1.0, 1.0),
				"emissive_strength": 1.35,
			},
			"BruteEye": {
				"preset": "crystal",
				"self_glow": 0.88,
				"matte_shine": 0.72,
				"edge_strength": 0.22,
				"rim_color": Color(1.0, 0.78, 0.32, 1.0),
				"rim_intensity": 0.32,
			},
		},
	}


static func _make_stalker_cel_opts() -> Dictionary:
	return {
		"preset": "boss",
		"albedo_saturation": 1.08,
		"rim_intensity": 0.24,
		"self_glow": 0.16,
		"surfaces": {
			"StalkerChitin": {"preset": "boss", "albedo_saturation": 1.08, "matte_shine": 0.28, "rim_intensity": 0.24},
			"StalkerPlate": {"preset": "boss", "albedo_saturation": 1.10, "matte_shine": 0.32, "rim_color": Color(0.56, 0.78, 1.0, 1.0), "rim_intensity": 0.30},
			"StalkerBone": {"preset": "organic", "albedo_saturation": 0.88, "edge_strength": 0.38, "matte_shine": 0.14},
			"StalkerSinew": {"preset": "organic", "albedo_saturation": 1.06, "edge_strength": 0.44},
			"StalkerCore": {
				"preset": "crystal",
				"base_color": Color(1.0, 0.36, 0.28, 1.0),
				"self_glow": 0.90,
				"matte_shine": 0.90,
				"rim_color": Color(1.0, 0.56, 0.44, 1.0),
				"rim_intensity": 0.38,
				"emissive_tint": Color(1.0, 0.38, 0.28, 1.0),
				"emissive_strength": 1.40,
			},
		},
	}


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
# Monster Subclasses (Behavior & Smooth Grounded Motion)
# ===========================================================================

class CaveBoarMonster extends _GiantMonsterBase:
	var _body_pivot: Node3D = null
	var _gait_phase: float = 0.0
	var _idle_phase: float = 0.0
	var _charge_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
	var _charge_speed: float = 13.5

	func set_rig(body_pivot: Node3D) -> void:
		_body_pivot = body_pivot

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
		var target_y: float = 0.0
		var target_pitch: float = 0.0
		var target_roll: float = 0.0
		if state == "windup":
			target_y = -0.05
			target_pitch = -0.14
		elif state == "active":
			_gait_phase += dt * 15.0
			target_y = absf(sin(_gait_phase)) * 0.10
			target_pitch = 0.12 + cos(_gait_phase) * 0.06
		elif speed_xz > 0.45 and (state == "patrol" or state == "chase"):
			_gait_phase += dt * clampf(speed_xz * 2.2, 4.5, 13.5)
			target_y = absf(sin(_gait_phase)) * 0.075
			target_pitch = cos(_gait_phase) * 0.055
			target_roll = sin(_gait_phase * 0.5) * 0.035
		else:
			_idle_phase += dt * 2.3
			target_y = sin(_idle_phase) * 0.018
			target_pitch = cos(_idle_phase * 0.8) * 0.016
		_body_pivot.position.y = lerpf(_body_pivot.position.y, target_y, blend)
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, target_pitch, blend)
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, target_roll, blend)


class ForestStagMonster extends _GiantMonsterBase:
	var _body_pivot: Node3D = null
	var _gait_phase: float = 0.0
	var _graze_phase: float = 0.0

	func set_rig(body_pivot: Node3D) -> void:
		_body_pivot = body_pivot

	func _on_tick_custom(dt: float) -> void:
		if _body_pivot == null:
			return
		var speed_xz: float = Vector2(velocity.x, velocity.z).length()
		var blend: float = minf(1.0, dt * 9.0)
		var target_y: float = 0.0
		var target_pitch: float = 0.0
		var target_roll: float = 0.0
		if state == "flee" or (speed_xz > 0.55 and state == "chase"):
			_gait_phase += dt * clampf(speed_xz * 1.9, 6.0, 14.0)
			target_y = absf(sin(_gait_phase)) * 0.22
			target_pitch = -0.06 + cos(_gait_phase) * 0.085
			target_roll = sin(_gait_phase * 0.5) * 0.04
		elif speed_xz > 0.35 and state == "patrol":
			_gait_phase += dt * clampf(speed_xz * 1.6, 3.0, 6.5)
			target_y = absf(sin(_gait_phase)) * 0.06
			target_pitch = cos(_gait_phase) * 0.025
		elif state == "patrol":
			_graze_phase += dt * 1.6
			var dip: float = clampf(sin(_graze_phase * 0.55) * 0.5 + 0.5, 0.0, 1.0)
			target_y = -0.04 * dip
			target_pitch = 0.09 * dip + sin(_graze_phase * 2.1) * 0.015
		_body_pivot.position.y = lerpf(_body_pivot.position.y, target_y, blend)
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, target_pitch, blend)
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, target_roll, blend)


class StoneBackBruteMonster extends _GiantMonsterBase:
	var _body_pivot: Node3D = null
	var _gait_phase: float = 0.0
	var _idle_phase: float = 0.0
	var _attack_counter: int = 0

	func set_rig(body_pivot: Node3D) -> void:
		_body_pivot = body_pivot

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
		if _body_pivot == null:
			return
		var blend: float = minf(1.0, dt * 7.0)
		var speed_xz: float = Vector2(velocity.x, velocity.z).length()
		var target_y: float = 0.0
		var target_pitch: float = 0.0
		var target_roll: float = 0.0
		if state == "windup":
			target_y = 0.18
			target_pitch = -0.14
		elif state == "active":
			target_y = -0.14
			target_pitch = 0.18
		elif speed_xz > 0.35 and (state == "patrol" or state == "chase"):
			_gait_phase += dt * clampf(speed_xz * 1.05, 2.2, 5.2)
			target_y = absf(sin(_gait_phase)) * 0.16
			target_roll = sin(_gait_phase) * 0.055
			target_pitch = 0.03
		else:
			_idle_phase += dt * 1.5
			target_y = sin(_idle_phase) * 0.045
		_body_pivot.position.y = lerpf(_body_pivot.position.y, target_y, blend)
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, target_pitch, blend)
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, target_roll, blend)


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
	var _gait_phase: float = 0.0
	var _idle_phase: float = 0.0
	var _attack_counter: int = 0
	var _lunge_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
	var _leap_speed: float = 16.0

	func set_rig(body_pivot: Node3D) -> void:
		_body_pivot = body_pivot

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
		var target_y: float = 0.0
		var target_pitch: float = 0.0
		var target_roll: float = 0.0
		if state == "windup":
			target_y = -0.25
			target_pitch = -0.18
		elif state == "active":
			target_y = 0.35 if active_attack_name == "predator_leap" else 0.0
			target_pitch = 0.22
		elif speed_xz > 0.45 and (state == "patrol" or state == "chase"):
			_gait_phase += dt * clampf(speed_xz * 1.15, 2.8, 7.2)
			target_y = absf(sin(_gait_phase)) * 0.26
			target_roll = sin(_gait_phase) * 0.045
			target_pitch = cos(_gait_phase) * 0.04
		else:
			_idle_phase += dt * 1.8
			target_y = sin(_idle_phase) * 0.08
		_body_pivot.position.y = lerpf(_body_pivot.position.y, target_y, blend)
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, target_pitch, blend)
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, target_roll, blend)
