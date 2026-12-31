class_name BuildPiece
extends StaticBody3D

## Modular Valheim-style build piece for Abyssal Vale.
## Uses exact Abyss Venture Slime Style (SlimeMat cel shader, f1_fire volumetric flames,
## portal_vortex swirling portals, zero black outlines, zero StandardMaterial3D).
## Loads res://assets/models/props/<piece_id>.glb if present; otherwise builds clean
## beveled procedural wood/stone/station/furniture meshes covering all 36 build piece_ids.

signal piece_damaged(piece_uid: String, new_hp: float, max_hp: float)
signal piece_destroyed(piece_uid: String, refund_items: Array)

const PROPS_GLB_DIR: String = "res://assets/models/props/"
const TEX_WOOD_BARK: String = "res://assets/textures/floor1/trees/bark_woodland.png"
const TEX_WOOD_GNARL: String = "res://assets/textures/floor1/trees/bark_gnarl.png"
const TEX_WOOD_ACACIA: String = "res://assets/textures/floor1/trees/bark_acacia.png"
const TEX_STONE_WALL: String = "res://assets/textures/floor1/nb3_wall_albedo.png"
const TEX_STONE_FLOOR: String = "res://assets/textures/floor1/nb3_floor_albedo.png"
const TEX_STONE_TRIM: String = "res://assets/textures/floor1/nb3_trim_albedo.png"
const TEX_STONE_DRESSED: String = "res://assets/textures/stratum_d/d_dressed_albedo.png"
const TEX_NOISE: String = "res://assets/textures/floor1/f1_shared_noise.png"
const FIRE_SHADER_PATH: String = "res://shaders/f1_fire.gdshader"
const COALS_SHADER_PATH: String = "res://shaders/f1_fire_coals.gdshader"
const PORTAL_SHADER_PATH: String = "res://shaders/portal_vortex.gdshader"

const ALL_PIECE_IDS: Array[String] = [
	# Wood structural (11)
	"wood_floor",
	"wood_wall",
	"wood_half_wall",
	"wood_window_wall",
	"wood_door",
	"wood_pillar",
	"wood_beam",
	"wood_stair",
	"wood_roof_26",
	"wood_roof_45",
	"wood_ridge",
	# Stone structural (5)
	"stone_floor",
	"stone_wall",
	"stone_pillar",
	"stone_arch",
	"stone_stair",
	# Lights & fire (3)
	"campfire",
	"wall_torch",
	"standing_brazier",
	# Crafting & processing stations (11)
	"cooking_spit",
	"workbench",
	"chopping_block",
	"tanning_rack",
	"kiln",
	"smelter",
	"forge",
	"bellows",
	"aether_anvil",
	"blast_furnace",
	"artisan_bench",
	# Furniture & monuments (6)
	"bed",
	"storage_chest",
	"camp_chair",
	"banner",
	"waystone_portal",
	"trophy_shrine",
]

# Calm Slime-Style untextured palette colors (no near-black, no neon, warm wood/leather shadows).
const COL_WOOD_PLANK: Color = Color(0.56, 0.42, 0.29, 1.0)
const COL_WOOD_LIGHT: Color = Color(0.66, 0.51, 0.36, 1.0)
const COL_WOOD_DARK: Color = Color(0.38, 0.27, 0.19, 1.0)
const COL_WOOD_CHAR: Color = Color(0.24, 0.19, 0.17, 1.0)
const COL_WOOD_ACACIA: Color = Color(0.54, 0.38, 0.26, 1.0)
const COL_IRON: Color = Color(0.34, 0.37, 0.42, 1.0)
const COL_BRONZE: Color = Color(0.68, 0.50, 0.27, 1.0)
const COL_AETHER_STEEL: Color = Color(0.56, 0.72, 0.80, 1.0)
const COL_HIDE: Color = Color(0.62, 0.48, 0.36, 1.0)
const COL_CLOTH_CREAM: Color = Color(0.76, 0.72, 0.64, 1.0)
const COL_CLOTH_MOSS: Color = Color(0.28, 0.49, 0.42, 1.0)
const COL_BONE: Color = Color(0.78, 0.74, 0.64, 1.0)
const COL_AETHER_CRYSTAL: Color = Color(0.34, 0.78, 0.86, 1.0)
const COL_EMBER: Color = Color(0.90, 0.44, 0.14, 1.0)
const COL_STONE_WARM: Color = Color(0.56, 0.54, 0.50, 1.0)

static var _fire_shader: Shader = null
static var _coals_shader: Shader = null
static var _portal_shader: Shader = null
static var _mat_cache: Dictionary = {}

var piece_uid: String = ""
var piece_id: String = ""
var material_kind: String = "wood"
var support_material: String = "wood"
var stability: float = 1.0
var owner_id: int = 0
var hp: float = 120.0
var max_hp: float = 120.0
var snap_sockets: Array[Vector3] = []
var extra: Dictionary = {}

var bounds_size: Vector3 = Vector3(2.0, 2.0, 2.0)
var bounds_center_local: Vector3 = Vector3(0.0, 1.0, 0.0)
var exclusion_radius: float = 2.0
var supports_roof: bool = false
var provides_wall_cover: bool = false
var is_light: bool = false
var is_lit: bool = true
var comfort_value: int = 0
var station_kind: String = ""
var upgrade_for_station: String = ""
var is_door_open: bool = false

var _visual_root: Node3D = null
var _door_pivot: Node3D = null
var _portal_mat: ShaderMaterial = null
var _lights: Array[OmniLight3D] = []
var _portal_time: float = 0.0
var _destroyed: bool = false
var _initialized_visuals: bool = false


func _ready() -> void:
	if not is_in_group(Contracts.GRP_BUILD):
		add_to_group(Contracts.GRP_BUILD)
	var spec: Dictionary = get_piece_spec(piece_id)
	if bool(spec.get("interactable", false)) and not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)
	if not piece_id.is_empty() and not _initialized_visuals:
		_rebuild_geometry()
	else:
		_register_lights()
	set_process(piece_id == "waystone_portal")


func _exit_tree() -> void:
	_unregister_lights()


func _process(delta: float) -> void:
	if _portal_mat != null:
		_portal_time += delta
		_portal_mat.set_shader_parameter("t", _portal_time)


func configure(
	p_uid: String,
	p_piece_id: String,
	p_owner_id: int = 0,
	p_stability: float = 1.0,
	p_extra: Dictionary = {},
	p_build_visuals: bool = true,
	p_add_collision: bool = true
) -> void:
	piece_uid = p_uid
	piece_id = p_piece_id.strip_edges()
	owner_id = p_owner_id
	stability = clampf(p_stability, 0.0, 1.0)
	extra = p_extra.duplicate(true)
	_destroyed = false

	var spec: Dictionary = get_piece_spec(piece_id)
	material_kind = str(spec.get("material_kind", "wood"))
	support_material = str(spec.get("support_material", "wood"))
	max_hp = float(spec.get("max_hp", 120.0))
	if extra.has("hp"):
		hp = clampf(float(extra["hp"]), 1.0, max_hp)
	else:
		hp = max_hp
	bounds_size = spec.get("bounds_size", Vector3(2.0, 2.0, 2.0))
	bounds_center_local = spec.get("bounds_center", Vector3(0.0, 1.0, 0.0))
	exclusion_radius = float(spec.get("exclusion_radius", 2.0))
	supports_roof = bool(spec.get("supports_roof", false))
	provides_wall_cover = bool(spec.get("provides_wall_cover", false))
	is_light = bool(spec.get("is_light", false))
	comfort_value = int(spec.get("comfort_value", 0))
	station_kind = str(spec.get("station_kind", ""))
	upgrade_for_station = str(spec.get("upgrade_for_station", ""))
	is_door_open = bool(extra.get("door_open", false))
	is_lit = bool(extra.get("lit", true))

	snap_sockets.clear()
	var raw_sockets: Array = spec.get("snap_sockets", [])
	for s: Variant in raw_sockets:
		if s is Vector3:
			snap_sockets.append(s as Vector3)

	name = "BuildPiece_%s" % (piece_uid if not piece_uid.is_empty() else piece_id)

	if not is_in_group(Contracts.GRP_BUILD):
		add_to_group(Contracts.GRP_BUILD)
	if bool(spec.get("interactable", false)) and not is_in_group(Contracts.GRP_INTERACT):
		add_to_group(Contracts.GRP_INTERACT)

	if p_build_visuals:
		_rebuild_geometry(p_add_collision)
	elif p_add_collision:
		_rebuild_collision()

	set_process(piece_id == "waystone_portal")


static func get_supported_piece_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in ALL_PIECE_IDS:
		out.append(id)
	return out


static func is_supported_piece(p_piece_id: String) -> bool:
	return ALL_PIECE_IDS.has(p_piece_id.strip_edges())


static func clear_caches() -> void:
	_fire_shader = null
	_coals_shader = null
	_portal_shader = null
	_mat_cache.clear()


static func get_piece_spec(p_piece_id: String) -> Dictionary:
	var id: String = p_piece_id.strip_edges()
	var floor_wood_sockets: Array[Vector3] = [
		Vector3(-1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -1.0), Vector3(0.0, 0.0, 1.0),
		Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, -1.0),
		Vector3(-1.0, 0.0, 1.0), Vector3(1.0, 0.0, 1.0),
		Vector3(0.0, 0.16, 0.0),
		Vector3(-1.0, 0.16, 0.0), Vector3(1.0, 0.16, 0.0),
		Vector3(0.0, 0.16, -1.0), Vector3(0.0, 0.16, 1.0),
	]
	var floor_stone_sockets: Array[Vector3] = [
		Vector3(-1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -1.0), Vector3(0.0, 0.0, 1.0),
		Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, -1.0),
		Vector3(-1.0, 0.0, 1.0), Vector3(1.0, 0.0, 1.0),
		Vector3(0.0, 0.28, 0.0),
		Vector3(-1.0, 0.28, 0.0), Vector3(1.0, 0.28, 0.0),
		Vector3(0.0, 0.28, -1.0), Vector3(0.0, 0.28, 1.0),
	]
	var wall_sockets: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 2.0, 0.0), Vector3(-1.0, 2.0, 0.0), Vector3(1.0, 2.0, 0.0),
		Vector3(-1.0, 1.0, 0.0), Vector3(1.0, 1.0, 0.0),
	]
	var half_wall_sockets: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0),
		Vector3(0.0, 1.0, 0.0), Vector3(-1.0, 1.0, 0.0), Vector3(1.0, 1.0, 0.0),
	]
	var pillar_sockets: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0), Vector3(0.0, 2.0, 0.0),
	]
	var origin_socket: Array[Vector3] = [Vector3(0.0, 0.0, 0.0)]

	match id:
		"wood_floor":
			return _spec("wood", "wood", 120.0, Vector3(2.0, 0.16, 2.0), Vector3(0.0, 0.08, 0.0), floor_wood_sockets, true, false, false, 0, "", "", 1.9, false)
		"wood_wall":
			return _spec("wood", "wood", 140.0, Vector3(2.0, 2.0, 0.18), Vector3(0.0, 1.0, 0.0), wall_sockets, false, true, false, 0, "", "", 1.6, false)
		"wood_half_wall":
			return _spec("wood", "wood", 90.0, Vector3(2.0, 1.0, 0.18), Vector3(0.0, 0.5, 0.0), half_wall_sockets, false, true, false, 0, "", "", 1.5, false)
		"wood_window_wall":
			return _spec("wood", "wood", 120.0, Vector3(2.0, 2.0, 0.18), Vector3(0.0, 1.0, 0.0), wall_sockets, false, true, false, 0, "", "", 1.6, false)
		"wood_door":
			return _spec("wood", "wood", 130.0, Vector3(2.0, 2.0, 0.22), Vector3(0.0, 1.0, 0.0), wall_sockets, false, true, false, 0, "", "", 1.6, true)
		"wood_pillar":
			return _spec("wood", "wood", 160.0, Vector3(0.28, 2.0, 0.28), Vector3(0.0, 1.0, 0.0), pillar_sockets, false, false, false, 0, "", "", 0.9, false)
		"wood_beam":
			var beam_s: Array[Vector3] = [
				Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0),
				Vector3(-1.0, 0.24, 0.0), Vector3(0.0, 0.24, 0.0), Vector3(1.0, 0.24, 0.0),
			]
			return _spec("wood", "wood", 140.0, Vector3(2.0, 0.24, 0.24), Vector3(0.0, 0.12, 0.0), beam_s, false, false, false, 0, "", "", 1.3, false)
		"wood_stair":
			var stair_s: Array[Vector3] = [
				Vector3(0.0, 0.0, 1.0), Vector3(-1.0, 0.0, 1.0), Vector3(1.0, 0.0, 1.0),
				Vector3(0.0, 2.0, -1.0), Vector3(-1.0, 2.0, -1.0), Vector3(1.0, 2.0, -1.0),
			]
			return _spec("wood", "wood", 130.0, Vector3(2.0, 2.0, 2.0), Vector3(0.0, 1.0, 0.0), stair_s, false, false, false, 0, "", "", 1.8, false)
		"wood_roof_26":
			var r26_s: Array[Vector3] = [
				Vector3(0.0, 0.0, 1.0), Vector3(-1.0, 0.0, 1.0), Vector3(1.0, 0.0, 1.0),
				Vector3(0.0, 1.0, -1.0), Vector3(-1.0, 1.0, -1.0), Vector3(1.0, 1.0, -1.0),
				Vector3(0.0, 0.5, 0.0),
			]
			return _spec("wood", "wood", 120.0, Vector3(2.0, 1.0, 2.0), Vector3(0.0, 0.5, 0.0), r26_s, true, false, false, 0, "", "", 1.9, false)
		"wood_roof_45":
			var r45_s: Array[Vector3] = [
				Vector3(0.0, 0.0, 1.0), Vector3(-1.0, 0.0, 1.0), Vector3(1.0, 0.0, 1.0),
				Vector3(0.0, 2.0, -1.0), Vector3(-1.0, 2.0, -1.0), Vector3(1.0, 2.0, -1.0),
				Vector3(0.0, 1.0, 0.0),
			]
			return _spec("wood", "wood", 130.0, Vector3(2.0, 2.0, 2.0), Vector3(0.0, 1.0, 0.0), r45_s, true, false, false, 0, "", "", 1.9, false)
		"wood_ridge":
			var ridge_s: Array[Vector3] = [
				Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0),
			]
			return _spec("wood", "wood", 90.0, Vector3(2.0, 0.36, 0.68), Vector3(0.0, 0.18, 0.0), ridge_s, true, false, false, 0, "", "", 1.3, false)

		"stone_floor":
			return _spec("stone", "stone", 420.0, Vector3(2.0, 0.28, 2.0), Vector3(0.0, 0.14, 0.0), floor_stone_sockets, true, false, false, 0, "", "", 2.0, false)
		"stone_wall":
			return _spec("stone", "stone", 520.0, Vector3(2.0, 2.0, 0.42), Vector3(0.0, 1.0, 0.0), wall_sockets, false, true, false, 0, "", "", 1.7, false)
		"stone_pillar":
			return _spec("stone", "stone", 600.0, Vector3(0.46, 2.0, 0.46), Vector3(0.0, 1.0, 0.0), pillar_sockets, false, false, false, 0, "", "", 1.0, false)
		"stone_arch":
			return _spec("stone", "stone", 460.0, Vector3(2.0, 2.0, 0.42), Vector3(0.0, 1.0, 0.0), wall_sockets, false, true, false, 0, "", "", 1.7, false)
		"stone_stair":
			var sstair_s: Array[Vector3] = [
				Vector3(0.0, 0.0, 1.0), Vector3(-1.0, 0.0, 1.0), Vector3(1.0, 0.0, 1.0),
				Vector3(0.0, 2.0, -1.0), Vector3(-1.0, 2.0, -1.0), Vector3(1.0, 2.0, -1.0),
			]
			return _spec("stone", "stone", 480.0, Vector3(2.0, 2.0, 2.0), Vector3(0.0, 1.0, 0.0), sstair_s, false, false, false, 0, "", "", 1.9, false)

		"campfire":
			return _spec("light", "stone", 100.0, Vector3(1.3, 0.45, 1.3), Vector3(0.0, 0.22, 0.0), origin_socket, false, false, true, 2, "campfire", "", 1.5, true)
		"wall_torch":
			return _spec("light", "wood", 60.0, Vector3(0.24, 0.62, 0.34), Vector3(0.0, 0.26, 0.14), origin_socket, false, false, true, 0, "", "", 0.6, true)
		"standing_brazier":
			return _spec("light", "stone", 180.0, Vector3(0.75, 1.55, 0.75), Vector3(0.0, 0.78, 0.0), origin_socket, false, false, true, 2, "", "", 1.1, true)

		"cooking_spit":
			return _spec("station", "wood", 80.0, Vector3(1.25, 0.95, 0.45), Vector3(0.0, 0.48, 0.0), origin_socket, false, false, false, 0, "cooking_spit", "", 1.1, true)
		"workbench":
			return _spec("station", "wood", 200.0, Vector3(1.9, 1.05, 1.0), Vector3(0.0, 0.52, 0.0), origin_socket, false, false, false, 0, "workbench", "", 1.8, true)
		"chopping_block":
			return _spec("station", "wood", 160.0, Vector3(0.95, 0.9, 0.95), Vector3(0.0, 0.45, 0.0), origin_socket, false, false, false, 0, "", "workbench", 1.1, false)
		"tanning_rack":
			return _spec("station", "wood", 140.0, Vector3(1.5, 1.55, 0.7), Vector3(0.0, 0.78, 0.0), origin_socket, false, false, false, 0, "", "workbench", 1.4, false)
		"kiln":
			return _spec("station", "stone", 320.0, Vector3(1.8, 2.2, 1.8), Vector3(0.0, 1.1, 0.0), origin_socket, false, false, false, 0, "kiln", "", 1.9, true)
		"smelter":
			return _spec("station", "stone", 380.0, Vector3(2.0, 2.75, 1.75), Vector3(0.0, 1.38, 0.0), origin_socket, false, false, false, 0, "smelter", "", 2.1, true)
		"forge":
			return _spec("station", "stone", 360.0, Vector3(1.9, 2.1, 1.25), Vector3(0.0, 1.05, 0.0), origin_socket, false, false, false, 0, "forge", "", 1.9, true)
		"bellows":
			return _spec("station", "wood", 150.0, Vector3(1.1, 1.0, 0.8), Vector3(0.0, 0.5, 0.0), origin_socket, false, false, false, 0, "", "forge", 1.1, false)
		"aether_anvil":
			return _spec("station", "stone", 260.0, Vector3(1.0, 1.0, 0.75), Vector3(0.0, 0.5, 0.0), origin_socket, false, false, false, 0, "", "forge", 1.1, false)
		"blast_furnace":
			return _spec("station", "stone", 480.0, Vector3(2.2, 3.25, 2.1), Vector3(0.0, 1.62, 0.0), origin_socket, false, false, false, 0, "blast_furnace", "", 2.3, true)
		"artisan_bench":
			return _spec("station", "wood", 260.0, Vector3(2.0, 1.55, 1.1), Vector3(0.0, 0.78, 0.0), origin_socket, false, false, false, 0, "artisan", "", 1.9, true)

		"bed":
			return _spec("furniture", "wood", 140.0, Vector3(1.15, 0.85, 2.15), Vector3(0.0, 0.42, 0.0), origin_socket, false, false, false, 1, "", "", 1.8, true)
		"storage_chest":
			return _spec("furniture", "wood", 180.0, Vector3(1.25, 0.8, 0.75), Vector3(0.0, 0.4, 0.0), origin_socket, false, false, false, 0, "", "", 1.2, true)
		"camp_chair":
			return _spec("furniture", "wood", 90.0, Vector3(0.62, 0.95, 0.62), Vector3(0.0, 0.48, 0.0), origin_socket, false, false, false, 1, "", "", 0.85, true)
		"banner":
			return _spec("furniture", "wood", 80.0, Vector3(0.9, 2.6, 0.35), Vector3(0.0, 1.3, 0.0), origin_socket, false, false, false, 1, "", "", 0.8, false)
		"waystone_portal":
			return _spec("furniture", "stone", 520.0, Vector3(2.5, 3.1, 0.95), Vector3(0.0, 1.55, 0.0), origin_socket, false, false, false, 0, "", "", 2.4, true)
		"trophy_shrine":
			return _spec("furniture", "stone", 340.0, Vector3(2.1, 2.35, 1.15), Vector3(0.0, 1.18, 0.0), origin_socket, false, false, false, 2, "", "", 1.9, true)

		_:
			return _spec("wood", "wood", 100.0, Vector3(1.0, 1.0, 1.0), Vector3(0.0, 0.5, 0.0), origin_socket, false, false, false, 0, "", "", 1.2, false)


static func _spec(
	p_mat_kind: String,
	p_support_mat: String,
	p_max_hp: float,
	p_bounds: Vector3,
	p_center: Vector3,
	p_sockets: Array[Vector3],
	p_roof: bool,
	p_wall: bool,
	p_light: bool,
	p_comfort: int,
	p_station: String,
	p_upgrade_for: String,
	p_excl_r: float,
	p_interact: bool
) -> Dictionary:
	return {
		"material_kind": p_mat_kind,
		"support_material": p_support_mat,
		"max_hp": p_max_hp,
		"bounds_size": p_bounds,
		"bounds_center": p_center,
		"snap_sockets": p_sockets,
		"supports_roof": p_roof,
		"provides_wall_cover": p_wall,
		"is_light": p_light,
		"comfort_value": p_comfort,
		"station_kind": p_station,
		"upgrade_for_station": p_upgrade_for,
		"exclusion_radius": p_excl_r,
		"interactable": p_interact,
	}


func get_world_snap_sockets() -> Array[Vector3]:
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	var yaw_rad: float = deg_to_rad(rotation_degrees.y)
	var basis_y := Basis(Vector3.UP, yaw_rad)
	var out: Array[Vector3] = []
	for s: Vector3 in snap_sockets:
		out.append(base_pos + basis_y * s)
	return out


func get_world_center() -> Vector3:
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	var yaw_rad: float = deg_to_rad(rotation_degrees.y)
	return base_pos + Basis(Vector3.UP, yaw_rad) * bounds_center_local


func get_lights() -> Array[OmniLight3D]:
	var valid: Array[OmniLight3D] = []
	for l: OmniLight3D in _lights:
		if is_instance_valid(l):
			valid.append(l)
	return valid


func get_visual_root() -> Node3D:
	return _visual_root


func set_portal_active(active: bool) -> void:
	if _portal_mat == null:
		return
	_portal_mat.set_shader_parameter("energy", 2.05 if active else 0.55)
	_portal_mat.set_shader_parameter("swirl_speed", 0.62 if active else 0.14)


func set_stability_visual(enabled: bool, stability_color: Color) -> void:
	if _visual_root == null:
		return
	var amt: float = 0.85 if enabled else 0.0
	var inst_col := Color(stability_color.r, stability_color.g, stability_color.b, 1.0 if enabled else 0.0)
	_apply_stability_signal_recursive(_visual_root, amt, inst_col)


func _apply_stability_signal_recursive(node: Node, amt: float, inst_col: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm: String = String(mi.name)
		if nm != "FlameBody" and nm != "CoalBed" and nm != "PortalVortex" and nm != "ContactShadow":
			if mi.material_override is ShaderMaterial:
				var sm := mi.material_override as ShaderMaterial
				if sm.shader != null and sm.shader.resource_path == SlimeMat.CEL_SHADER_PATH:
					mi.set_instance_shader_parameter(&"inst_signal", amt)
					mi.set_instance_shader_parameter(&"inst_signal_color", inst_col)
			elif mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var mat0: Material = mi.get_active_material(0)
				if mat0 is ShaderMaterial:
					var sm0 := mat0 as ShaderMaterial
					if sm0.shader != null and sm0.shader.resource_path == SlimeMat.CEL_SHADER_PATH:
						mi.set_instance_shader_parameter(&"inst_signal", amt)
						mi.set_instance_shader_parameter(&"inst_signal_color", inst_col)
	for ch: Node in node.get_children():
		_apply_stability_signal_recursive(ch, amt, inst_col)


func set_door_open(open: bool) -> void:
	is_door_open = open
	extra["door_open"] = open
	if _door_pivot != null:
		_door_pivot.rotation_degrees.y = 88.0 if open else 0.0


func interact(_player: Node = null) -> Dictionary:
	if piece_id == "wood_door":
		set_door_open(not is_door_open)
		return {"ok": true, "action": "toggle_door", "door_open": is_door_open, "piece_uid": piece_uid}
	if is_light:
		is_lit = not is_lit
		extra["lit"] = is_lit
		for l: OmniLight3D in _lights:
			if is_instance_valid(l):
				l.visible = is_lit
		var flame_node: Node = _visual_root.get_node_or_null("FlameBody") if _visual_root != null else null
		if flame_node is Node3D:
			(flame_node as Node3D).visible = is_lit
		return {"ok": true, "action": "toggle_light", "lit": is_lit, "piece_uid": piece_uid}
	if not station_kind.is_empty():
		return {"ok": true, "action": "open_station", "station": station_kind, "piece_uid": piece_uid}
	if piece_id == "storage_chest":
		return {"ok": true, "action": "open_chest", "piece_uid": piece_uid}
	if piece_id == "bed":
		return {"ok": true, "action": "set_spawn_sleep", "piece_uid": piece_uid, "pos": global_position if is_inside_tree() else position}
	if piece_id == "waystone_portal":
		return {"ok": true, "action": "use_portal", "piece_uid": piece_uid, "tag": str(extra.get("tag", ""))}
	if piece_id == "camp_chair":
		return {"ok": true, "action": "sit", "piece_uid": piece_uid}
	if piece_id == "trophy_shrine":
		return {"ok": true, "action": "open_shrine", "piece_uid": piece_uid}
	return {"ok": false, "action": "none", "piece_uid": piece_uid}


func apply_hit(damage_packet: Dictionary) -> Dictionary:
	var amount: float = maxf(0.0, float(damage_packet.get("amount", 0.0)))
	var source_id: int = int(damage_packet.get("source_id", 0))
	var destroyed: bool = take_damage(amount, source_id)
	return {
		"hit": amount > 0.0,
		"piece_uid": piece_uid,
		"damage": amount,
		"hp": hp,
		"max_hp": max_hp,
		"destroyed": destroyed,
	}


func take_damage(amount: float, _source_id: int = 0) -> bool:
	if _destroyed or amount <= 0.0:
		return _destroyed
	hp = maxf(0.0, hp - amount)
	extra["hp"] = hp
	if _visual_root != null:
		SlimeMat.set_hit_flash(_visual_root, 0.7)
	piece_damaged.emit(piece_uid, hp, max_hp)
	if hp <= 0.0:
		collapse(get_refund_items())
		return true
	return false


func repair(amount: float) -> float:
	if _destroyed or amount <= 0.0:
		return hp
	hp = minf(max_hp, hp + amount)
	extra["hp"] = hp
	return hp


func get_refund_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if extra.has("cost") and extra["cost"] is Array:
		for item: Variant in (extra["cost"] as Array):
			if item is Dictionary:
				var d: Dictionary = item
				var iid: String = str(d.get("id", d.get("item_id", ""))).strip_edges()
				var cnt: int = int(d.get("count", 0))
				if not iid.is_empty() and cnt > 0:
					out.append({"id": iid, "count": cnt})
		if not out.is_empty():
			return out

	var rdb: Variant = _find_recipe_db_node()
	var owns_rdb: bool = false
	if rdb == null and ResourceLoader.exists("res://scripts/data/recipe_db.gd"):
		var scr: Resource = load("res://scripts/data/recipe_db.gd")
		if scr is GDScript:
			var inst: Variant = (scr as GDScript).new()
			if inst != null and inst.has_method("ensure_loaded"):
				inst.call("ensure_loaded")
			rdb = inst
			owns_rdb = inst is Node
	if rdb != null and rdb.has_method("get_recipe_by_piece_id"):
		var rec: Variant = rdb.call("get_recipe_by_piece_id", piece_id)
		if rec is Dictionary:
			var ings: Variant = (rec as Dictionary).get("ingredients", [])
			if ings is Array:
				for entry: Variant in (ings as Array):
					if entry is Dictionary:
						var ed: Dictionary = entry
						var iid: String = str(ed.get("id", "")).strip_edges()
						var cnt: int = int(ed.get("count", 0))
						if not iid.is_empty() and cnt > 0:
							out.append({"id": iid, "count": cnt})
	if owns_rdb and rdb is Node and is_instance_valid(rdb):
		(rdb as Node).free()
	return out


func collapse(refund_items: Array = []) -> void:
	if _destroyed:
		return
	_destroyed = true
	var final_refund: Array = refund_items if not refund_items.is_empty() else get_refund_items()
	piece_destroyed.emit(piece_uid, final_refund)
	if is_inside_tree():
		queue_free()


func to_data() -> Dictionary:
	var pos: Vector3 = global_position if is_inside_tree() else position
	var out_extra: Dictionary = extra.duplicate(true)
	out_extra["hp"] = hp
	if piece_id == "wood_door":
		out_extra["door_open"] = is_door_open
	if is_light:
		out_extra["lit"] = is_lit
	return Contracts.make_build_piece_data(piece_id, pos, rotation_degrees.y, stability, owner_id, out_extra)


func _find_recipe_db_node() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var st: SceneTree = ml
		if st.root != null:
			var n: Node = st.root.get_node_or_null(Contracts.AUTOLOAD_RECIPES)
			if n == null:
				n = st.root.get_node_or_null("Recipes")
			return n
	return null


func _rebuild_geometry(p_add_collision: bool = true) -> void:
	_initialized_visuals = true
	_unregister_lights()
	_lights.clear()
	_door_pivot = null
	_portal_mat = null
	for child: Node in get_children():
		remove_child(child)
		child.free()

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var glb_path: String = "%s%s.glb" % [PROPS_GLB_DIR, piece_id]
	var loaded_glb: bool = false
	if ResourceLoader.exists(glb_path):
		var packed: Resource = load(glb_path)
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			if inst != null:
				var preset_name: String = "stone_prop" if support_material == "stone" else "wood"
				SlimeMat.apply_to_glb(inst, {"preset": preset_name})
				_visual_root.add_child(inst)
				_attach_glb_fire_and_light(_visual_root, piece_id)
				loaded_glb = true

	if not loaded_glb:
		_build_procedural_piece(_visual_root, piece_id)

	_register_lights()

	if p_add_collision:
		_rebuild_collision()


func _attach_glb_fire_and_light(root: Node3D, id: String) -> void:
	match id:
		"standing_brazier":
			_add_fire_volume(root, Vector3(0.0, 1.40, 0.0), 0.42, 6)
			_add_warm_light(root, Vector3(0.0, 1.95, 0.0), Color(1.0, 0.64, 0.28, 1.0), 3.1, 14.0)
		"wall_torch":
			_add_fire_volume(root, Vector3(0.0, 0.50, 0.30), 0.26, 0)
			_add_warm_light(root, Vector3(0.0, 0.74, 0.38), Color(1.0, 0.66, 0.32, 1.0), 1.9, 9.0)
		"forge":
			_add_fire_volume(root, Vector3(-0.28, 1.05, 0.02), 0.42, 5)
			_add_warm_light(root, Vector3(-0.28, 1.46, 0.32), Color(1.0, 0.56, 0.24, 1.0), 2.2, 10.0)
		"kiln":
			_add_fire_volume(root, Vector3(0.0, 0.36, 0.72), 0.22, 3)
			_add_warm_light(root, Vector3(0.0, 0.50, 1.05), Color(1.0, 0.50, 0.20, 1.0), 1.6, 7.0)
		"smelter":
			_add_fire_volume(root, Vector3(0.0, 0.46, 0.74), 0.22, 3)
			_add_warm_light(root, Vector3(0.0, 0.58, 1.08), Color(1.0, 0.52, 0.22, 1.0), 1.9, 8.0)


func _register_lights() -> void:
	if not is_inside_tree() or _lights.is_empty():
		return
	var mgr: Node = get_tree().get_first_node_in_group(&"light_budget_manager")
	if mgr == null or not mgr.has_method("register_light"):
		return
	for l: OmniLight3D in _lights:
		if is_instance_valid(l):
			mgr.call("register_light", l, 2, false)


func _unregister_lights() -> void:
	if not is_inside_tree() or _lights.is_empty():
		return
	var mgr: Node = get_tree().get_first_node_in_group(&"light_budget_manager")
	if mgr == null or not mgr.has_method("unregister_light"):
		return
	for l: OmniLight3D in _lights:
		if is_instance_valid(l):
			mgr.call("unregister_light", l)


func _rebuild_collision() -> void:
	var old_col: Node = get_node_or_null("CollisionShape3D")
	if old_col != null:
		remove_child(old_col)
		old_col.free()
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = bounds_size.max(Vector3(0.2, 0.2, 0.2))
	col.shape = shape
	col.position = bounds_center_local
	add_child(col)


## Builds a standalone non-colliding ghost visual for BuildSystem preview.
static func build_ghost_visual(p_piece_id: String, ghost_mat: ShaderMaterial) -> Node3D:
	var root := Node3D.new()
	root.name = "BuildGhost_%s" % p_piece_id
	var temp := BuildPiece.new()
	temp.configure("ghost", p_piece_id, 0, 1.0, {}, true, false)
	var vis: Node3D = temp.get_visual_root()
	if vis != null:
		temp.remove_child(vis)
		root.add_child(vis)
		_override_materials_recursive(vis, ghost_mat)
	temp.free()
	return root


static func _override_materials_recursive(node: Node, mat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if node is Light3D:
		(node as Light3D).visible = false
	for ch: Node in node.get_children():
		_override_materials_recursive(ch, mat)


# ---------------------------------------------------------------------------
# Slime-Style cached materials (zero StandardMaterial3D, zero black outlines)
# ---------------------------------------------------------------------------

static func _get_mat(key: String, opts: Dictionary) -> ShaderMaterial:
	if _mat_cache.has(key):
		var cached: Variant = _mat_cache[key]
		if cached is ShaderMaterial:
			return cached as ShaderMaterial
	var mat: ShaderMaterial = SlimeMat.make_cel(opts)
	_mat_cache[key] = mat
	return mat


static func _mat_wood_plank() -> ShaderMaterial:
	return _get_mat("wood_plank", {"preset": "wood", "base_color": COL_WOOD_PLANK, "albedo_saturation": 0.85})


static func _mat_wood_light() -> ShaderMaterial:
	return _get_mat("wood_light", {"preset": "wood", "base_color": COL_WOOD_LIGHT, "albedo_saturation": 0.82})


static func _mat_wood_dark() -> ShaderMaterial:
	return _get_mat("wood_dark", {"preset": "wood", "base_color": COL_WOOD_DARK, "albedo_saturation": 0.88})


static func _mat_wood_char() -> ShaderMaterial:
	return _get_mat("wood_char", {"preset": "wood", "base_color": COL_WOOD_CHAR, "albedo_saturation": 0.72, "self_glow": 0.08})


static func _mat_wood_bark() -> ShaderMaterial:
	return _get_mat("wood_bark", {
		"preset": "wood",
		"albedo_tex": TEX_WOOD_BARK,
		"base_color": Color.WHITE,
		"albedo_saturation": 0.65,
		"map_mode": 2,
		"map_tile": 0.75,
	})


static func _mat_wood_gnarl() -> ShaderMaterial:
	return _get_mat("wood_gnarl", {
		"preset": "wood",
		"albedo_tex": TEX_WOOD_GNARL,
		"base_color": Color.WHITE,
		"albedo_saturation": 0.72,
		"map_mode": 2,
		"map_tile": 0.85,
	})


static func _mat_wood_acacia() -> ShaderMaterial:
	return _get_mat("wood_acacia", {
		"preset": "wood",
		"albedo_tex": TEX_WOOD_ACACIA,
		"base_color": Color.WHITE,
		"albedo_saturation": 0.68,
		"map_mode": 2,
		"map_tile": 0.85,
	})


static func _mat_stone_wall() -> ShaderMaterial:
	return _get_mat("stone_wall", {
		"preset": "stone_prop",
		"albedo_tex": TEX_STONE_WALL,
		"base_color": Color.WHITE,
		"albedo_saturation": 0.82,
		"map_mode": 2,
		"map_tile": 0.42,
	})


static func _mat_stone_floor() -> ShaderMaterial:
	return _get_mat("stone_floor", {
		"preset": "stone_prop",
		"albedo_tex": TEX_STONE_FLOOR,
		"base_color": Color.WHITE,
		"albedo_saturation": 0.82,
		"map_mode": 2,
		"map_tile": 0.45,
	})


static func _mat_stone_trim() -> ShaderMaterial:
	return _get_mat("stone_trim", {
		"preset": "stone_prop",
		"albedo_tex": TEX_STONE_TRIM,
		"base_color": Color.WHITE,
		"albedo_saturation": 0.78,
		"map_mode": 2,
		"map_tile": 0.55,
	})


static func _mat_stone_dressed() -> ShaderMaterial:
	return _get_mat("stone_dressed", {
		"preset": "stone_prop",
		"albedo_tex": TEX_STONE_DRESSED,
		"base_color": Color.WHITE,
		"albedo_saturation": 0.76,
		"map_mode": 2,
		"map_tile": 0.50,
	})


static func _mat_iron() -> ShaderMaterial:
	return _get_mat("iron", {"preset": "metal", "base_color": COL_IRON, "gloss": 0.64})


static func _mat_bronze() -> ShaderMaterial:
	return _get_mat("bronze", {"preset": "metal", "base_color": COL_BRONZE, "gloss": 0.70})


static func _mat_aether_steel() -> ShaderMaterial:
	return _get_mat("aether_steel", {
		"preset": "metal",
		"base_color": COL_AETHER_STEEL,
		"gloss": 0.74,
		"rim_color": Color(0.55, 0.94, 1.0, 1.0),
		"rim_intensity": 0.28,
	})


static func _mat_hide() -> ShaderMaterial:
	return _get_mat("hide", {"preset": "organic", "base_color": COL_HIDE, "albedo_saturation": 0.80})


static func _mat_cloth_cream() -> ShaderMaterial:
	return _get_mat("cloth_cream", {"preset": "organic", "base_color": COL_CLOTH_CREAM, "albedo_saturation": 0.75})


static func _mat_cloth_moss() -> ShaderMaterial:
	return _get_mat("cloth_moss", {"preset": "organic", "base_color": COL_CLOTH_MOSS, "albedo_saturation": 0.92})


static func _mat_bone() -> ShaderMaterial:
	return _get_mat("bone", {"preset": "stone_prop", "base_color": COL_BONE, "albedo_saturation": 0.78})


static func _mat_crystal() -> ShaderMaterial:
	return _get_mat("crystal", {"preset": "crystal", "base_color": COL_AETHER_CRYSTAL, "self_glow": 0.72})


static func _mat_ember() -> ShaderMaterial:
	return _get_mat("ember", {"preset": "crystal", "base_color": COL_EMBER, "self_glow": 0.88, "matte_shine": 0.2})


# ---------------------------------------------------------------------------
# Geometry builders (ALL 36 piece_ids)
# ---------------------------------------------------------------------------

func _build_procedural_piece(root: Node3D, id: String) -> void:
	match id:
		"wood_floor":
			_build_wood_floor(root)
		"wood_wall":
			_build_wood_wall(root)
		"wood_half_wall":
			_build_wood_half_wall(root)
		"wood_window_wall":
			_build_wood_window_wall(root)
		"wood_door":
			_build_wood_door(root)
		"wood_pillar":
			_build_wood_pillar(root)
		"wood_beam":
			_build_wood_beam(root)
		"wood_stair":
			_build_wood_stair(root)
		"wood_roof_26":
			_build_wood_roof(root, 1.0)
		"wood_roof_45":
			_build_wood_roof(root, 2.0)
		"wood_ridge":
			_build_wood_ridge(root)
		"stone_floor":
			_build_stone_floor(root)
		"stone_wall":
			_build_stone_wall(root)
		"stone_pillar":
			_build_stone_pillar(root)
		"stone_arch":
			_build_stone_arch(root)
		"stone_stair":
			_build_stone_stair(root)
		"campfire":
			_build_campfire(root)
		"wall_torch":
			_build_wall_torch(root)
		"standing_brazier":
			_build_standing_brazier(root)
		"cooking_spit":
			_build_cooking_spit(root)
		"workbench":
			_build_workbench(root)
		"chopping_block":
			_build_chopping_block(root)
		"tanning_rack":
			_build_tanning_rack(root)
		"kiln":
			_build_kiln(root)
		"smelter":
			_build_smelter(root)
		"forge":
			_build_forge(root)
		"bellows":
			_build_bellows(root)
		"aether_anvil":
			_build_aether_anvil(root)
		"blast_furnace":
			_build_blast_furnace(root)
		"artisan_bench":
			_build_artisan_bench(root)
		"bed":
			_build_bed(root)
		"storage_chest":
			_build_storage_chest(root)
		"camp_chair":
			_build_camp_chair(root)
		"banner":
			_build_banner(root)
		"waystone_portal":
			_build_waystone_portal(root)
		"trophy_shrine":
			_build_trophy_shrine(root)
		_:
			_add_box(root, Vector3(1.0, 1.0, 1.0), Vector3(0.0, 0.5, 0.0), _mat_wood_plank())


func _add_box(
	parent: Node3D,
	size: Vector3,
	pos: Vector3,
	mat: ShaderMaterial,
	rot_deg: Vector3 = Vector3.ZERO,
	node_name: String = ""
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if not node_name.is_empty():
		mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _add_cyl(
	parent: Node3D,
	top_r: float,
	bot_r: float,
	height: float,
	pos: Vector3,
	mat: ShaderMaterial,
	segments: int = 10,
	rot_deg: Vector3 = Vector3.ZERO,
	node_name: String = ""
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if not node_name.is_empty():
		mi.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = height
	mesh.radial_segments = segments
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _add_sphere(
	parent: Node3D,
	radius: float,
	pos: Vector3,
	mat: ShaderMaterial,
	scale_vec: Vector3 = Vector3.ONE,
	node_name: String = ""
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if not node_name.is_empty():
		mi.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 6
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scale_vec
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _add_prism(
	parent: Node3D,
	size: Vector3,
	pos: Vector3,
	mat: ShaderMaterial,
	rot_deg: Vector3 = Vector3.ZERO,
	node_name: String = ""
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if not node_name.is_empty():
		mi.name = node_name
	var mesh := PrismMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _add_sloped_slab(
	parent: Node3D,
	width: float,
	rise: float,
	depth: float,
	thickness: float,
	mat: ShaderMaterial
) -> MeshInstance3D:
	# Builds a clean watertight sloped roof slab from z=+depth/2, y=0 up to z=-depth/2, y=rise.
	var slope_len: float = sqrt(depth * depth + rise * rise)
	var angle_deg: float = rad_to_deg(atan2(rise, depth))
	return _add_box(
		parent,
		Vector3(width, thickness, slope_len),
		Vector3(0.0, rise * 0.5 + thickness * 0.35, 0.0),
		mat,
		Vector3(angle_deg, 0.0, 0.0)
	)


func _add_fire_volume(parent: Node3D, pos: Vector3, size_m: float, tongues: int = 6) -> MeshInstance3D:
	if _fire_shader == null and ResourceLoader.exists(FIRE_SHADER_PATH):
		_fire_shader = load(FIRE_SHADER_PATH) as Shader
	var mi := MeshInstance3D.new()
	mi.name = "FlameBody"
	mi.position = pos
	mi.scale = Vector3.ONE * size_m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = is_lit

	# Exact f1_fire.gdshader mesh contract: bounding box [-0.62..0.62, -0.12..1.44, -0.62..0.62], UV2.x = 1.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var min_v := Vector3(-0.62, -0.12, -0.62)
	var max_v := Vector3(0.62, 1.44, 0.62)
	var corners: Array[Vector3] = [
		Vector3(min_v.x, min_v.y, min_v.z),
		Vector3(max_v.x, min_v.y, min_v.z),
		Vector3(max_v.x, max_v.y, min_v.z),
		Vector3(min_v.x, max_v.y, min_v.z),
		Vector3(min_v.x, min_v.y, max_v.z),
		Vector3(max_v.x, min_v.y, max_v.z),
		Vector3(max_v.x, max_v.y, max_v.z),
		Vector3(min_v.x, max_v.y, max_v.z),
	]
	var faces: Array = [
		[0, 1, 2, 3],
		[5, 4, 7, 6],
		[4, 0, 3, 7],
		[1, 5, 6, 2],
		[3, 2, 6, 7],
		[4, 5, 1, 0],
	]
	for f: Variant in faces:
		var fi: Array = f
		var quad: Array[int] = [int(fi[0]), int(fi[1]), int(fi[2]), int(fi[0]), int(fi[2]), int(fi[3])]
		for idx: int in quad:
			st.set_uv(Vector2(0.5, 0.5))
			st.set_uv2(Vector2(1.0, 0.0))
			st.add_vertex(corners[idx])
	# Add 4 rising sparks (UV2.x = 4.0)
	for s_i: int in range(4):
		var seed_v: float = float(s_i) * 0.25 + 0.07
		var sp_q: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]
		for sv: Vector2 in sp_q:
			st.set_uv(sv * 0.5 + Vector2(0.5, 0.5))
			st.set_uv2(Vector2(4.0, seed_v))
			st.add_vertex(Vector3(sv.x, sv.y, 0.0))
	var mesh: ArrayMesh = st.commit()
	mi.mesh = mesh

	if _fire_shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = _fire_shader
		mat.set_shader_parameter("tongues", tongues)
		mat.set_shader_parameter("intensity", 1.15)
		mat.set_shader_parameter("fire_seed", float(abs(piece_uid.hash()) % 97) * 0.01)
		mat.next_pass = null
		mi.material_override = mat
	else:
		mi.material_override = _mat_ember()

	parent.add_child(mi)
	return mi


func _add_coals_bed(parent: Node3D, pos: Vector3, radius: float) -> MeshInstance3D:
	if _coals_shader == null and ResourceLoader.exists(COALS_SHADER_PATH):
		_coals_shader = load(COALS_SHADER_PATH) as Shader
	var mi := _add_cyl(parent, radius * 0.92, radius, 0.09, pos, _mat_ember(), 12)
	mi.name = "CoalBed"
	if _coals_shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = _coals_shader
		mat.set_shader_parameter("power", 1.25)
		mat.next_pass = null
		mi.material_override = mat
	return mi


func _add_warm_light(parent: Node3D, pos: Vector3, color: Color, energy: float, range_m: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "BuildLight"
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_m
	light.omni_attenuation = 1.65
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = Contracts.LIGHT_FADE_BEGIN
	light.distance_fade_length = Contracts.LIGHT_FADE_LENGTH
	light.visible = is_lit
	parent.add_child(light)
	_lights.append(light)
	return light


# --- Wood Structural (11) ---

func _build_wood_floor(root: Node3D) -> void:
	# Rim frame + 5 spaced deck planks for crisp beveled silhouette.
	_add_box(root, Vector3(2.0, 0.08, 0.14), Vector3(0.0, 0.04, -0.93), _mat_wood_dark())
	_add_box(root, Vector3(2.0, 0.08, 0.14), Vector3(0.0, 0.04, 0.93), _mat_wood_dark())
	for i: int in range(5):
		var z_off: float = -0.78 + float(i) * 0.39
		var m: ShaderMaterial = _mat_wood_plank() if i % 2 == 0 else _mat_wood_light()
		_add_box(root, Vector3(1.98, 0.10, 0.36), Vector3(0.0, 0.11, z_off), m)


func _build_wood_wall(root: Node3D) -> void:
	_add_box(root, Vector3(2.0, 0.14, 0.18), Vector3(0.0, 0.07, 0.0), _mat_wood_dark())
	_add_box(root, Vector3(2.0, 0.14, 0.18), Vector3(0.0, 1.93, 0.0), _mat_wood_dark())
	_add_box(root, Vector3(0.16, 1.78, 0.18), Vector3(-0.92, 1.0, 0.0), _mat_wood_bark())
	_add_box(root, Vector3(0.16, 1.78, 0.18), Vector3(0.92, 1.0, 0.0), _mat_wood_bark())
	for i: int in range(5):
		var x_off: float = -0.68 + float(i) * 0.34
		var m: ShaderMaterial = _mat_wood_plank() if i % 2 == 0 else _mat_wood_light()
		_add_box(root, Vector3(0.32, 1.72, 0.11), Vector3(x_off, 1.0, 0.0), m)
	_add_box(root, Vector3(1.76, 0.08, 0.14), Vector3(0.0, 1.0, 0.02), _mat_wood_dark())


func _build_wood_half_wall(root: Node3D) -> void:
	_add_box(root, Vector3(2.0, 0.12, 0.18), Vector3(0.0, 0.06, 0.0), _mat_wood_dark())
	_add_box(root, Vector3(2.0, 0.12, 0.19), Vector3(0.0, 0.94, 0.0), _mat_wood_dark())
	_add_box(root, Vector3(0.15, 0.88, 0.17), Vector3(-0.92, 0.5, 0.0), _mat_wood_bark())
	_add_box(root, Vector3(0.15, 0.88, 0.17), Vector3(0.92, 0.5, 0.0), _mat_wood_bark())
	for i: int in range(5):
		var x_off: float = -0.68 + float(i) * 0.34
		_add_box(root, Vector3(0.32, 0.78, 0.11), Vector3(x_off, 0.5, 0.0), _mat_wood_plank() if i % 2 == 0 else _mat_wood_light())


func _build_wood_window_wall(root: Node3D) -> void:
	_add_box(root, Vector3(2.0, 0.78, 0.14), Vector3(0.0, 0.39, 0.0), _mat_wood_plank())
	_add_box(root, Vector3(2.0, 0.42, 0.14), Vector3(0.0, 1.79, 0.0), _mat_wood_plank())
	_add_box(root, Vector3(0.46, 0.80, 0.14), Vector3(-0.77, 1.18, 0.0), _mat_wood_light())
	_add_box(root, Vector3(0.46, 0.80, 0.14), Vector3(0.77, 1.18, 0.0), _mat_wood_light())
	# Window frame & sill
	_add_box(root, Vector3(1.22, 0.08, 0.22), Vector3(0.0, 0.78, 0.0), _mat_wood_dark())
	_add_box(root, Vector3(1.22, 0.08, 0.20), Vector3(0.0, 1.58, 0.0), _mat_wood_dark())
	_add_box(root, Vector3(0.06, 0.78, 0.08), Vector3(0.0, 1.18, 0.0), _mat_wood_dark())
	_add_box(root, Vector3(1.06, 0.05, 0.08), Vector3(0.0, 1.18, 0.0), _mat_wood_dark())
	_add_box(root, Vector3(0.14, 2.0, 0.18), Vector3(-0.93, 1.0, 0.0), _mat_wood_bark())
	_add_box(root, Vector3(0.14, 2.0, 0.18), Vector3(0.93, 1.0, 0.0), _mat_wood_bark())


func _build_wood_door(root: Node3D) -> void:
	# Doorway frame
	_add_box(root, Vector3(0.46, 2.0, 0.18), Vector3(-0.77, 1.0, 0.0), _mat_wood_bark())
	_add_box(root, Vector3(0.46, 2.0, 0.18), Vector3(0.77, 1.0, 0.0), _mat_wood_bark())
	_add_box(root, Vector3(1.12, 0.26, 0.18), Vector3(0.0, 1.87, 0.0), _mat_wood_dark())
	# Hinged door leaf
	_door_pivot = Node3D.new()
	_door_pivot.name = "DoorPivot"
	_door_pivot.position = Vector3(-0.52, 0.0, 0.0)
	_door_pivot.rotation_degrees.y = 88.0 if is_door_open else 0.0
	root.add_child(_door_pivot)
	_add_box(_door_pivot, Vector3(1.04, 1.72, 0.08), Vector3(0.52, 0.87, 0.0), _mat_wood_plank())
	_add_box(_door_pivot, Vector3(0.96, 0.09, 0.11), Vector3(0.52, 0.42, 0.0), _mat_iron())
	_add_box(_door_pivot, Vector3(0.96, 0.09, 0.11), Vector3(0.52, 1.32, 0.0), _mat_iron())
	_add_cyl(_door_pivot, 0.04, 0.04, 0.14, Vector3(0.90, 0.92, 0.06), _mat_bronze(), 8, Vector3(90.0, 0.0, 0.0))


func _build_wood_pillar(root: Node3D) -> void:
	_add_box(root, Vector3(0.34, 0.12, 0.34), Vector3(0.0, 0.06, 0.0), _mat_wood_dark())
	_add_cyl(root, 0.13, 0.14, 1.76, Vector3(0.0, 1.0, 0.0), _mat_wood_bark(), 8)
	_add_box(root, Vector3(0.34, 0.12, 0.34), Vector3(0.0, 1.94, 0.0), _mat_wood_dark())
	_add_box(root, Vector3(0.30, 0.06, 0.30), Vector3(0.0, 0.95, 0.0), _mat_iron())


func _build_wood_beam(root: Node3D) -> void:
	_add_box(root, Vector3(2.0, 0.22, 0.22), Vector3(0.0, 0.12, 0.0), _mat_wood_bark())
	_add_box(root, Vector3(0.08, 0.25, 0.25), Vector3(-0.88, 0.12, 0.0), _mat_iron())
	_add_box(root, Vector3(0.08, 0.25, 0.25), Vector3(0.88, 0.12, 0.0), _mat_iron())


func _build_wood_stair(root: Node3D) -> void:
	var steps: int = 7
	for i: int in range(steps):
		var t: float = (float(i) + 0.5) / float(steps)
		var y_pos: float = t * 2.0
		var z_pos: float = 1.0 - t * 2.0
		_add_box(root, Vector3(1.84, 0.11, 0.34), Vector3(0.0, y_pos - 0.04, z_pos), _mat_wood_plank() if i % 2 == 0 else _mat_wood_light())
	# Side stringers
	_add_box(root, Vector3(0.14, 0.24, 2.86), Vector3(-0.92, 0.95, 0.0), _mat_wood_dark(), Vector3(45.0, 0.0, 0.0))
	_add_box(root, Vector3(0.14, 0.24, 2.86), Vector3(0.92, 0.95, 0.0), _mat_wood_dark(), Vector3(45.0, 0.0, 0.0))


func _build_wood_roof(root: Node3D, rise: float) -> void:
	_add_sloped_slab(root, 2.06, rise, 2.06, 0.14, _mat_wood_dark())
	# Rafters beneath roof
	var angle_deg: float = rad_to_deg(atan2(rise, 2.0))
	var slope_len: float = sqrt(4.0 + rise * rise)
	_add_box(root, Vector3(0.12, 0.14, slope_len), Vector3(-0.78, rise * 0.5 - 0.02, 0.0), _mat_wood_bark(), Vector3(angle_deg, 0.0, 0.0))
	_add_box(root, Vector3(0.12, 0.14, slope_len), Vector3(0.0, rise * 0.5 - 0.02, 0.0), _mat_wood_bark(), Vector3(angle_deg, 0.0, 0.0))
	_add_box(root, Vector3(0.12, 0.14, slope_len), Vector3(0.78, rise * 0.5 - 0.02, 0.0), _mat_wood_bark(), Vector3(angle_deg, 0.0, 0.0))
	# Shingle trim along eave
	_add_box(root, Vector3(2.08, 0.12, 0.14), Vector3(0.0, 0.05, 1.0), _mat_wood_light())


func _build_wood_ridge(root: Node3D) -> void:
	_add_prism(root, Vector3(0.68, 0.34, 2.04), Vector3(0.0, 0.17, 0.0), _mat_wood_dark(), Vector3(0.0, 90.0, 0.0))
	_add_box(root, Vector3(2.06, 0.08, 0.16), Vector3(0.0, 0.33, 0.0), _mat_wood_bark())


# --- Stone Structural (5) ---

func _build_stone_floor(root: Node3D) -> void:
	_add_box(root, Vector3(2.0, 0.22, 2.0), Vector3(0.0, 0.11, 0.0), _mat_stone_floor())
	_add_box(root, Vector3(1.88, 0.06, 1.88), Vector3(0.0, 0.25, 0.0), _mat_stone_trim())


func _build_stone_wall(root: Node3D) -> void:
	_add_box(root, Vector3(2.0, 0.24, 0.46), Vector3(0.0, 0.12, 0.0), _mat_stone_trim())
	_add_box(root, Vector3(2.0, 1.56, 0.40), Vector3(0.0, 1.02, 0.0), _mat_stone_wall())
	_add_box(root, Vector3(2.02, 0.20, 0.46), Vector3(0.0, 1.90, 0.0), _mat_stone_trim())


func _build_stone_pillar(root: Node3D) -> void:
	_add_box(root, Vector3(0.56, 0.22, 0.56), Vector3(0.0, 0.11, 0.0), _mat_stone_trim())
	_add_box(root, Vector3(0.42, 1.56, 0.42), Vector3(0.0, 1.0, 0.0), _mat_stone_wall())
	_add_box(root, Vector3(0.58, 0.22, 0.58), Vector3(0.0, 1.89, 0.0), _mat_stone_trim())


func _build_stone_arch(root: Node3D) -> void:
	_add_box(root, Vector3(0.42, 1.24, 0.42), Vector3(-0.79, 0.62, 0.0), _mat_stone_wall())
	_add_box(root, Vector3(0.42, 1.24, 0.42), Vector3(0.79, 0.62, 0.0), _mat_stone_wall())
	_add_box(root, Vector3(0.48, 0.16, 0.46), Vector3(-0.79, 1.22, 0.0), _mat_stone_trim())
	_add_box(root, Vector3(0.48, 0.16, 0.46), Vector3(0.79, 1.22, 0.0), _mat_stone_trim())
	# 7-voussoir curved arch ring
	var segs: int = 7
	for i: int in range(segs):
		var frac: float = float(i) / float(segs - 1)
		var ang: float = lerpf(PI * 0.88, PI * 0.12, frac)
		var vx: float = cos(ang) * 0.72
		var vy: float = 1.18 + sin(ang) * 0.68
		var rot_z: float = rad_to_deg(ang - PI * 0.5)
		_add_box(root, Vector3(0.32, 0.28, 0.42), Vector3(vx, vy, 0.0), _mat_stone_wall() if i % 2 == 0 else _mat_stone_trim(), Vector3(0.0, 0.0, rot_z))
	_add_box(root, Vector3(2.0, 0.14, 0.44), Vector3(0.0, 1.93, 0.0), _mat_stone_trim())


func _build_stone_stair(root: Node3D) -> void:
	var steps: int = 6
	for i: int in range(steps):
		var step_h: float = 2.0 * float(i + 1) / float(steps)
		var step_d: float = 2.0 / float(steps)
		var z_pos: float = 1.0 - (float(i) + 0.5) * step_d
		_add_box(root, Vector3(1.88, step_h, step_d + 0.02), Vector3(0.0, step_h * 0.5, z_pos), _mat_stone_floor() if i % 2 == 0 else _mat_stone_wall())
	_add_box(root, Vector3(0.14, 0.22, 2.86), Vector3(-0.94, 0.96, 0.0), _mat_stone_trim(), Vector3(45.0, 0.0, 0.0))
	_add_box(root, Vector3(0.14, 0.22, 2.86), Vector3(0.94, 0.96, 0.0), _mat_stone_trim(), Vector3(45.0, 0.0, 0.0))


# --- Lights & Fire (3) ---

func _build_campfire(root: Node3D) -> void:
	var stones: int = 9
	for i: int in range(stones):
		var ang: float = float(i) * TAU / float(stones)
		var p := Vector3(cos(ang) * 0.50, 0.11, sin(ang) * 0.50)
		_add_sphere(root, 0.14, p, _mat_stone_wall(), Vector3(1.1, 0.78, 0.95))
	_add_coals_bed(root, Vector3(0.0, 0.06, 0.0), 0.36)
	_add_cyl(root, 0.06, 0.07, 0.78, Vector3(0.0, 0.14, 0.0), _mat_wood_char(), 8, Vector3(68.0, 22.0, 0.0))
	_add_cyl(root, 0.06, 0.07, 0.78, Vector3(0.0, 0.14, 0.0), _mat_wood_char(), 8, Vector3(68.0, 142.0, 0.0))
	_add_cyl(root, 0.06, 0.07, 0.74, Vector3(0.0, 0.15, 0.0), _mat_wood_char(), 8, Vector3(72.0, -98.0, 0.0))
	_add_fire_volume(root, Vector3(0.0, 0.14, 0.0), 0.52, 6)
	_add_warm_light(root, Vector3(0.0, 0.95, 0.0), Color(1.0, 0.62, 0.28, 1.0), 2.8, 12.0)


func _build_wall_torch(root: Node3D) -> void:
	_add_box(root, Vector3(0.14, 0.26, 0.06), Vector3(0.0, 0.14, 0.03), _mat_iron())
	_add_box(root, Vector3(0.06, 0.06, 0.24), Vector3(0.0, 0.14, 0.14), _mat_iron())
	_add_cyl(root, 0.045, 0.03, 0.44, Vector3(0.0, 0.28, 0.24), _mat_wood_bark(), 8, Vector3(-18.0, 0.0, 0.0))
	_add_cyl(root, 0.075, 0.045, 0.10, Vector3(0.0, 0.46, 0.18), _mat_iron(), 8)
	_add_fire_volume(root, Vector3(0.0, 0.48, 0.18), 0.28, 0)
	_add_warm_light(root, Vector3(0.0, 0.72, 0.34), Color(1.0, 0.66, 0.32, 1.0), 1.9, 9.0)


func _build_standing_brazier(root: Node3D) -> void:
	_add_cyl(root, 0.34, 0.38, 0.16, Vector3(0.0, 0.08, 0.0), _mat_stone_trim(), 8)
	_add_cyl(root, 0.12, 0.18, 0.92, Vector3(0.0, 0.62, 0.0), _mat_stone_wall(), 8)
	_add_cyl(root, 0.38, 0.20, 0.24, Vector3(0.0, 1.18, 0.0), _mat_bronze(), 10)
	_add_coals_bed(root, Vector3(0.0, 1.24, 0.0), 0.30)
	_add_fire_volume(root, Vector3(0.0, 1.26, 0.0), 0.46, 6)
	_add_warm_light(root, Vector3(0.0, 1.95, 0.0), Color(1.0, 0.64, 0.28, 1.0), 3.1, 14.0)


# --- Stations & Upgrades (11) ---

func _build_cooking_spit(root: Node3D) -> void:
	for sx: float in [-0.56, 0.56]:
		_add_cyl(root, 0.032, 0.04, 0.98, Vector3(sx, 0.44, -0.14), _mat_wood_bark(), 7, Vector3(16.0, 0.0, 0.0))
		_add_cyl(root, 0.032, 0.04, 0.98, Vector3(sx, 0.44, 0.14), _mat_wood_bark(), 7, Vector3(-16.0, 0.0, 0.0))
	_add_cyl(root, 0.028, 0.028, 1.32, Vector3(0.0, 0.72, 0.0), _mat_iron(), 8, Vector3(0.0, 0.0, 90.0))
	_add_box(root, Vector3(0.05, 0.18, 0.05), Vector3(0.68, 0.78, 0.0), _mat_wood_dark())


func _build_workbench(root: Node3D) -> void:
	for sx: float in [-0.76, 0.76]:
		for sz: float in [-0.34, 0.34]:
			_add_box(root, Vector3(0.14, 0.80, 0.14), Vector3(sx, 0.40, sz), _mat_wood_bark())
	_add_box(root, Vector3(1.66, 0.08, 0.72), Vector3(0.0, 0.24, 0.0), _mat_wood_dark())
	_add_box(root, Vector3(1.90, 0.14, 0.96), Vector3(0.0, 0.85, 0.0), _mat_wood_plank())
	# Back tool rail + wooden vise + mallet
	_add_box(root, Vector3(1.86, 0.24, 0.08), Vector3(0.0, 1.02, -0.44), _mat_wood_dark())
	_add_box(root, Vector3(0.24, 0.14, 0.14), Vector3(0.92, 0.80, 0.26), _mat_iron())
	_add_cyl(root, 0.025, 0.025, 0.34, Vector3(-0.42, 0.95, 0.14), _mat_wood_light(), 6, Vector3(0.0, 28.0, 90.0))
	_add_box(root, Vector3(0.16, 0.09, 0.09), Vector3(-0.56, 0.96, 0.07), _mat_iron(), Vector3(0.0, 28.0, 0.0))


func _build_chopping_block(root: Node3D) -> void:
	_add_cyl(root, 0.34, 0.38, 0.62, Vector3(0.0, 0.31, 0.0), _mat_wood_bark(), 10)
	_add_cyl(root, 0.32, 0.32, 0.04, Vector3(0.0, 0.63, 0.0), _mat_wood_light(), 10)
	# Embedded axe
	_add_box(root, Vector3(0.04, 0.22, 0.18), Vector3(0.06, 0.72, 0.0), _mat_iron(), Vector3(0.0, 18.0, -24.0))
	_add_cyl(root, 0.024, 0.028, 0.56, Vector3(0.18, 0.88, 0.04), _mat_wood_plank(), 7, Vector3(0.0, 18.0, -56.0))


func _build_tanning_rack(root: Node3D) -> void:
	_add_cyl(root, 0.05, 0.06, 1.56, Vector3(-0.62, 0.74, -0.04), _mat_wood_bark(), 8, Vector3(10.0, 0.0, 0.0))
	_add_cyl(root, 0.05, 0.06, 1.56, Vector3(0.62, 0.74, -0.04), _mat_wood_bark(), 8, Vector3(10.0, 0.0, 0.0))
	_add_box(root, Vector3(1.42, 0.09, 0.09), Vector3(0.0, 1.40, -0.14), _mat_wood_dark())
	_add_box(root, Vector3(1.36, 0.08, 0.08), Vector3(0.0, 0.34, 0.05), _mat_wood_dark())
	_add_box(root, Vector3(1.06, 0.94, 0.04), Vector3(0.0, 0.87, -0.04), _mat_hide(), Vector3(10.0, 0.0, 0.0))


func _build_kiln(root: Node3D) -> void:
	_add_cyl(root, 0.86, 0.92, 0.28, Vector3(0.0, 0.14, 0.0), _mat_stone_floor(), 12)
	_add_cyl(root, 0.72, 0.84, 1.04, Vector3(0.0, 0.80, 0.0), _mat_stone_wall(), 12)
	_add_sphere(root, 0.74, Vector3(0.0, 1.30, 0.0), _mat_stone_wall(), Vector3(1.0, 0.82, 1.0))
	_add_cyl(root, 0.24, 0.30, 0.44, Vector3(0.0, 1.98, 0.0), _mat_stone_trim(), 10)
	# Arch mouth + ember core
	_add_box(root, Vector3(0.56, 0.56, 0.26), Vector3(0.0, 0.42, 0.72), _mat_stone_trim())
	_add_box(root, Vector3(0.36, 0.40, 0.10), Vector3(0.0, 0.34, 0.82), _mat_ember())
	_add_warm_light(root, Vector3(0.0, 0.46, 1.05), Color(1.0, 0.50, 0.20, 1.0), 1.6, 7.0)


func _build_smelter(root: Node3D) -> void:
	_add_box(root, Vector3(1.88, 0.32, 1.58), Vector3(0.0, 0.16, 0.0), _mat_stone_floor())
	_add_cyl(root, 0.58, 0.72, 1.55, Vector3(0.0, 1.10, -0.06), _mat_stone_wall(), 10)
	_add_cyl(root, 0.32, 0.44, 0.88, Vector3(0.0, 2.30, -0.06), _mat_stone_trim(), 10)
	# Firebox + chute
	_add_box(root, Vector3(0.54, 0.46, 0.48), Vector3(0.0, 0.52, 0.58), _mat_stone_trim())
	_add_box(root, Vector3(0.34, 0.30, 0.12), Vector3(0.0, 0.46, 0.78), _mat_ember())
	_add_box(root, Vector3(0.38, 0.10, 0.44), Vector3(0.68, 0.62, 0.20), _mat_iron(), Vector3(0.0, 0.0, -14.0))
	_add_warm_light(root, Vector3(0.0, 0.56, 1.05), Color(1.0, 0.52, 0.22, 1.0), 1.9, 8.0)


func _build_forge(root: Node3D) -> void:
	_add_box(root, Vector3(1.82, 0.96, 1.12), Vector3(0.0, 0.48, 0.0), _mat_stone_wall())
	_add_box(root, Vector3(1.92, 0.14, 1.22), Vector3(0.0, 1.00, 0.0), _mat_stone_trim())
	_add_coals_bed(root, Vector3(0.0, 1.06, 0.04), 0.42)
	_add_fire_volume(root, Vector3(0.0, 1.08, 0.04), 0.44, 5)
	# Hooded flue
	_add_box(root, Vector3(1.16, 0.68, 0.36), Vector3(0.0, 1.38, -0.34), _mat_stone_wall())
	_add_box(root, Vector3(0.58, 0.52, 0.46), Vector3(0.0, 1.88, -0.30), _mat_stone_trim())
	_add_warm_light(root, Vector3(0.0, 1.48, 0.42), Color(1.0, 0.56, 0.24, 1.0), 2.2, 10.0)


func _build_bellows(root: Node3D) -> void:
	_add_box(root, Vector3(0.92, 0.14, 0.64), Vector3(0.0, 0.07, 0.0), _mat_wood_bark())
	_add_box(root, Vector3(0.68, 0.10, 0.46), Vector3(-0.08, 0.28, 0.0), _mat_wood_plank())
	_add_box(root, Vector3(0.62, 0.28, 0.40), Vector3(-0.08, 0.44, 0.0), _mat_hide(), Vector3(0.0, 0.0, 14.0))
	_add_box(root, Vector3(0.70, 0.08, 0.48), Vector3(-0.08, 0.60, 0.0), _mat_wood_plank(), Vector3(0.0, 0.0, 18.0))
	_add_cyl(root, 0.05, 0.08, 0.38, Vector3(0.42, 0.36, 0.0), _mat_bronze(), 8, Vector3(0.0, 0.0, 90.0))


func _build_aether_anvil(root: Node3D) -> void:
	_add_cyl(root, 0.34, 0.38, 0.46, Vector3(0.0, 0.23, 0.0), _mat_wood_gnarl(), 9)
	_add_box(root, Vector3(0.56, 0.14, 0.34), Vector3(0.0, 0.52, 0.0), _mat_aether_steel())
	_add_box(root, Vector3(0.38, 0.20, 0.22), Vector3(0.0, 0.68, 0.0), _mat_aether_steel())
	_add_box(root, Vector3(0.70, 0.14, 0.28), Vector3(-0.04, 0.84, 0.0), _mat_aether_steel())
	_add_prism(root, Vector3(0.24, 0.28, 0.14), Vector3(0.42, 0.84, 0.0), _mat_aether_steel(), Vector3(0.0, 0.0, -90.0))


func _build_blast_furnace(root: Node3D) -> void:
	_add_cyl(root, 1.02, 1.12, 0.36, Vector3(0.0, 0.18, 0.0), _mat_stone_floor(), 8)
	_add_cyl(root, 0.86, 0.98, 1.92, Vector3(0.0, 1.32, 0.0), _mat_stone_dressed(), 8)
	_add_cyl(root, 0.48, 0.68, 0.96, Vector3(0.0, 2.74, 0.0), _mat_stone_trim(), 8)
	# Twin aether-silver reinforcement bands
	_add_cyl(root, 0.94, 0.94, 0.12, Vector3(0.0, 0.92, 0.0), _mat_aether_steel(), 8)
	_add_cyl(root, 0.88, 0.88, 0.12, Vector3(0.0, 1.78, 0.0), _mat_aether_steel(), 8)
	_add_box(root, Vector3(0.58, 0.50, 0.42), Vector3(0.0, 0.62, 0.82), _mat_stone_trim())
	_add_box(root, Vector3(0.38, 0.34, 0.12), Vector3(0.0, 0.56, 0.98), _mat_ember())
	_add_warm_light(root, Vector3(0.0, 0.64, 1.24), Color(1.0, 0.54, 0.20, 1.0), 2.5, 11.0)


func _build_artisan_bench(root: Node3D) -> void:
	for sx: float in [-0.82, 0.82]:
		for sz: float in [-0.40, 0.40]:
			_add_box(root, Vector3(0.14, 0.84, 0.14), Vector3(sx, 0.42, sz), _mat_wood_acacia())
	_add_box(root, Vector3(1.96, 0.12, 1.06), Vector3(0.0, 0.88, 0.0), _mat_wood_acacia())
	_add_box(root, Vector3(1.12, 0.04, 0.72), Vector3(-0.18, 0.96, 0.0), _mat_stone_dressed())
	# Calibrated crystal focus + bronze frame
	_add_cyl(root, 0.12, 0.16, 0.24, Vector3(0.58, 1.06, -0.18), _mat_bronze(), 8)
	_add_prism(root, Vector3(0.22, 0.42, 0.22), Vector3(0.58, 1.36, -0.18), _mat_crystal())


# --- Furniture & Monuments (6) ---

func _build_bed(root: Node3D) -> void:
	for sx: float in [-0.48, 0.48]:
		_add_box(root, Vector3(0.12, 0.72, 0.12), Vector3(sx, 0.36, -0.96), _mat_wood_bark())
		_add_box(root, Vector3(0.12, 0.50, 0.12), Vector3(sx, 0.25, 0.96), _mat_wood_bark())
	_add_box(root, Vector3(1.06, 0.18, 2.02), Vector3(0.0, 0.24, 0.0), _mat_wood_plank())
	_add_box(root, Vector3(1.08, 0.48, 0.10), Vector3(0.0, 0.54, -0.98), _mat_wood_dark())
	_add_box(root, Vector3(0.96, 0.18, 1.88), Vector3(0.0, 0.40, 0.0), _mat_cloth_cream())
	_add_box(root, Vector3(0.98, 0.08, 1.24), Vector3(0.0, 0.50, 0.30), _mat_hide())
	_add_box(root, Vector3(0.68, 0.14, 0.36), Vector3(0.0, 0.54, -0.68), _mat_cloth_cream())


func _build_storage_chest(root: Node3D) -> void:
	_add_box(root, Vector3(1.18, 0.50, 0.68), Vector3(0.0, 0.25, 0.0), _mat_wood_plank())
	_add_cyl(root, 0.33, 0.33, 1.18, Vector3(0.0, 0.50, 0.0), _mat_wood_light(), 10, Vector3(0.0, 0.0, 90.0))
	for sx: float in [-0.42, 0.42]:
		_add_box(root, Vector3(0.08, 0.54, 0.72), Vector3(sx, 0.27, 0.0), _mat_bronze())
	_add_box(root, Vector3(0.14, 0.18, 0.06), Vector3(0.0, 0.46, 0.36), _mat_bronze())


func _build_camp_chair(root: Node3D) -> void:
	for sx: float in [-0.22, 0.22]:
		for sz: float in [-0.22, 0.22]:
			var h: float = 0.92 if sz < 0.0 else 0.44
			_add_box(root, Vector3(0.07, h, 0.07), Vector3(sx, h * 0.5, sz), _mat_wood_bark())
	_add_box(root, Vector3(0.56, 0.07, 0.54), Vector3(0.0, 0.45, 0.0), _mat_wood_plank())
	_add_box(root, Vector3(0.54, 0.22, 0.06), Vector3(0.0, 0.76, -0.22), _mat_wood_light())


func _build_banner(root: Node3D) -> void:
	_add_box(root, Vector3(0.42, 0.12, 0.42), Vector3(0.0, 0.06, 0.0), _mat_stone_trim())
	_add_cyl(root, 0.045, 0.055, 2.52, Vector3(0.0, 1.32, 0.0), _mat_wood_bark(), 8)
	_add_sphere(root, 0.08, Vector3(0.0, 2.60, 0.0), _mat_bronze())
	_add_cyl(root, 0.032, 0.032, 0.92, Vector3(0.0, 2.34, 0.08), _mat_wood_dark(), 8, Vector3(0.0, 0.0, 90.0))
	_add_box(root, Vector3(0.76, 1.32, 0.03), Vector3(0.0, 1.66, 0.10), _mat_cloth_moss())
	_add_prism(root, Vector3(0.76, 0.34, 0.03), Vector3(0.0, 0.84, 0.10), _mat_cloth_moss(), Vector3(180.0, 0.0, 0.0))


func _build_waystone_portal(root: Node3D) -> void:
	_add_box(root, Vector3(2.48, 0.28, 0.92), Vector3(0.0, 0.14, 0.0), _mat_stone_floor())
	_add_box(root, Vector3(0.44, 2.16, 0.56), Vector3(-0.98, 1.34, 0.0), _mat_stone_wall())
	_add_box(root, Vector3(0.44, 2.16, 0.56), Vector3(0.98, 1.34, 0.0), _mat_stone_wall())
	# Rune stone arch crown
	var segs: int = 9
	for i: int in range(segs):
		var frac: float = float(i) / float(segs - 1)
		var ang: float = lerpf(PI, 0.0, frac)
		var vx: float = cos(ang) * 0.98
		var vy: float = 2.18 + sin(ang) * 0.72
		_add_box(root, Vector3(0.36, 0.30, 0.56), Vector3(vx, vy, 0.0), _mat_stone_trim() if i % 2 == 0 else _mat_stone_wall(), Vector3(0.0, 0.0, rad_to_deg(ang - PI * 0.5)))

	# Portal vortex swirl strictly inside the stone arch (NEVER a plain glowing disc).
	if _portal_shader == null and ResourceLoader.exists(PORTAL_SHADER_PATH):
		_portal_shader = load(PORTAL_SHADER_PATH) as Shader
	var disc := MeshInstance3D.new()
	disc.name = "PortalVortex"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.76, 2.12)
	disc.mesh = quad
	disc.position = Vector3(0.0, 1.48, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _portal_shader != null:
		_portal_mat = ShaderMaterial.new()
		_portal_mat.shader = _portal_shader
		_portal_mat.next_pass = null
		if ResourceLoader.exists(TEX_NOISE):
			_portal_mat.set_shader_parameter("noise_tex", load(TEX_NOISE) as Texture2D)
		_portal_mat.set_shader_parameter("energy", 0.95)
		_portal_mat.set_shader_parameter("swirl_speed", 0.42)
		disc.material_override = _portal_mat
	else:
		disc.material_override = _mat_crystal()
	root.add_child(disc)
	_add_warm_light(root, Vector3(0.0, 1.50, 0.0), Color(0.28, 0.84, 1.0, 1.0), 1.8, 10.0)


func _build_trophy_shrine(root: Node3D) -> void:
	_add_box(root, Vector3(2.04, 0.28, 1.04), Vector3(0.0, 0.14, 0.0), _mat_stone_floor())
	_add_box(root, Vector3(1.80, 0.20, 0.84), Vector3(0.0, 0.36, 0.0), _mat_stone_dressed())
	for i: int in range(3):
		var sx: float = -0.58 + float(i) * 0.58
		_add_box(root, Vector3(0.22, 1.42, 0.18), Vector3(sx, 1.12, -0.22), _mat_stone_wall())
		_add_box(root, Vector3(0.36, 0.36, 0.08), Vector3(sx, 1.42, -0.09), _mat_wood_bark())
		_add_box(root, Vector3(0.24, 0.24, 0.12), Vector3(sx, 1.42, -0.04), _mat_bone())
	_add_prism(root, Vector3(0.28, 0.52, 0.28), Vector3(0.0, 2.02, -0.18), _mat_crystal())
	_add_warm_light(root, Vector3(0.0, 1.95, 0.32), Color(0.36, 0.84, 0.96, 1.0), 1.5, 9.0)
