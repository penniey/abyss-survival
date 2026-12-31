class_name Contracts
extends RefCounted

## Shared enums, world/network constants, canonical node groups, autoload names,
## and typed packet/data constructors for Abyssal Vale.

enum BiomeId {
	HOLLOWS = 0,
	MYCELIAL = 1,
	GILDED = 2,
}

enum ToolTier {
	HAND = 0,
	FLINT = 1,
	AETHER = 2,
	SUNSTEEL = 3,
}

enum HarvestKind {
	WOOD = 0,
	STONE = 1,
	ORE = 2,
	FLORA = 3,
	CRYSTAL = 4,
	DROP = 5,
}

enum ItemCategory {
	MATERIAL = 0,
	TOOL = 1,
	WEAPON = 2,
	BOW = 3,
	AMMO = 4,
	SHIELD = 5,
	ARMOR_HEAD = 6,
	ARMOR_CHEST = 7,
	ARMOR_LEGS = 8,
	GLIDER = 9,
	LANTERN = 10,
	FOOD = 11,
	TROPHY = 12,
	KEY = 13,
	SUMMON = 14,
	BUILD_TOOL = 15,
	CONSUMABLE = 16,
}

enum StationType {
	HAND = 0,
	WORKBENCH = 1,
	CAMPFIRE = 2,
	COOKING_SPIT = 3,
	KILN = 4,
	SMELTER = 5,
	FORGE = 6,
	BLAST_FURNACE = 7,
	ARTISAN = 8,
}

const WORLD_SIZE_M: float = 2400.0
const WORLD_HALF_M: float = 1200.0
const CHUNK_SIZE_M: float = 160.0
const GRID_CHUNKS: int = 15
const DEFAULT_PORT: int = 2456
const MAX_PLAYERS: int = 8
const MAX_SHADOW_LIGHTS: int = 8
const LIGHT_FADE_BEGIN: float = 28.0
const LIGHT_FADE_LENGTH: float = 14.0
const BOSS_KEYS: Array[String] = [
	"colossus_heartstone",
	"sovereign_resin_core",
	"crown_of_khafre",
]

# Canonical node group constants
const GRP_PLAYER: StringName = &"player"
const GRP_REMOTE: StringName = &"remote_player"
const GRP_GIANT: StringName = &"giant_monster"
const GRP_BOSS: StringName = &"boss_monster"
const GRP_HARVEST: StringName = &"harvestable"
const GRP_BUILD: StringName = &"build_piece"
const GRP_INTERACT: StringName = &"interactable"
const GRP_DROP: StringName = &"world_drop"

# Canonical autoload name constants
const AUTOLOAD_ITEMS: String = "ItemDB"
const AUTOLOAD_RECIPES: String = "RecipeDB"
const AUTOLOAD_NET: String = "NetManager"
const AUTOLOAD_SAVE: String = "SaveManager"
const AUTOLOAD_AUDIO: String = "AudioManager"


static func make_damage_packet(
	amount: float,
	poise: float,
	hit_pos: Vector3,
	knock_dir: Vector3,
	source_id: int,
	tool_tier: int = 0,
	harvest_kind: int = -1,
	weakpoint: bool = false,
	is_parry_counter: bool = false
) -> Dictionary:
	return {
		"amount": amount,
		"poise": poise,
		"hit_pos": hit_pos,
		"knock_dir": knock_dir,
		"source_id": source_id,
		"tool_tier": tool_tier,
		"harvest_kind": harvest_kind,
		"weakpoint": weakpoint,
		"is_parry_counter": is_parry_counter,
	}


static func make_item_stack(
	item_id: String,
	count: int,
	quality: int = 1,
	durability: float = 100.0
) -> Dictionary:
	return {
		"item_id": item_id,
		"count": count,
		"quality": quality,
		"durability": durability,
	}


static func make_build_piece_data(
	piece_id: String,
	pos: Vector3,
	yaw_deg: float,
	stability: float,
	owner_id: int,
	extra: Dictionary = {}
) -> Dictionary:
	var data: Dictionary = {
		"piece_id": piece_id,
		"pos": pos,
		"yaw_deg": yaw_deg,
		"stability": stability,
		"owner_id": owner_id,
	}
	if not extra.is_empty():
		data["extra"] = extra.duplicate(true)
	return data


static func biome_name(b: int) -> String:
	match b:
		BiomeId.HOLLOWS:
			return "Sunless Hollows"
		BiomeId.MYCELIAL:
			return "Mycelial Deep"
		BiomeId.GILDED:
			return "Gilded Crypt"
		_:
			return "Unknown"


static func biome_color(b: int) -> Color:
	match b:
		BiomeId.HOLLOWS:
			return Color(0.28, 0.44, 0.56, 1.0)
		BiomeId.MYCELIAL:
			return Color(0.26, 0.62, 0.58, 1.0)
		BiomeId.GILDED:
			return Color(0.76, 0.58, 0.24, 1.0)
		_:
			return Color(0.5, 0.5, 0.5, 1.0)
