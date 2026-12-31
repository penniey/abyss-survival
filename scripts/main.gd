extends Node3D

## Minimal clean root integration scene for Abyssal Vale.
## Wires SubterraneanEnv, LightBudgetManager, CavernVault, WorldGen, ChunkStreamer,
## FoliageGenerator, StoneGenerator, all 3 biome POIs, BuildSystem, MonsterSpawner,
## PlayerController (+ PlayerRig, MeleeCombat, BowCombat), Inventory, FoodSystem,
## RestedComfort, PassiveSkills, and WorldState.
##
## Autoload singletons registered in project.godot (Option A, zero class_name collisions):
##   - /root/Items       (ItemDB)
##   - /root/Recipes     (RecipeDB)
##   - /root/NetManager  (NetworkManager)
##   - /root/Saves       (SaveManager)

const WorldGenScript := preload("res://scripts/world/world_gen.gd")
const BiomeMatsScript := preload("res://scripts/art/biome_materials.gd")
const WorldStateScript := preload("res://scripts/core/world_state.gd")
const InventoryScript := preload("res://scripts/systems/inventory.gd")
const FoodSystemScript := preload("res://scripts/systems/food_system.gd")
const RestedComfortScript := preload("res://scripts/systems/rested_comfort.gd")
const PassiveSkillsScript := preload("res://scripts/systems/passive_skills.gd")
const GravestoneScript := preload("res://scripts/systems/gravestone.gd")
const ItemDBScript := preload("res://scripts/data/item_db.gd")
const RecipeDBScript := preload("res://scripts/data/recipe_db.gd")
const NetworkManagerScript := preload("res://scripts/net/network_manager.gd")
const SaveManagerScript := preload("res://scripts/core/save_manager.gd")

const MOBS_HOLLOWS_PATH: String = "res://scripts/monsters/mobs_hollows.gd"
const MOBS_MYCELIAL_PATH: String = "res://scripts/monsters/mobs_mycelial.gd"
const MOBS_GILDED_PATH: String = "res://scripts/monsters/mobs_gilded.gd"

@export var world_seed: int = 42069
@export var build_world_on_ready: bool = true
@export var initial_chunk_radius: int = 1
@export var sync_process_enabled: bool = true

# Scene child nodes
@onready var sub_env: SubterraneanEnv = $SubterraneanEnv as SubterraneanEnv
@onready var light_budget: LightBudgetManager = $LightBudgetManager as LightBudgetManager
@onready var cavern_vault: CavernVault = $CavernVault as CavernVault
@onready var chunk_streamer: ChunkStreamer = $ChunkStreamer as ChunkStreamer
@onready var foliage_gen: FoliageGenerator = $FoliageGenerator as FoliageGenerator
@onready var stone_gen: StoneGenerator = $StoneGenerator as StoneGenerator
@onready var poi_hollows: PoiHollows = $PoiHollows as PoiHollows
@onready var poi_mycelial: PoiMycelial = $PoiMycelial as PoiMycelial
@onready var poi_gilded: PoiGilded = $PoiGilded as PoiGilded
@onready var build_system: BuildSystem = $BuildSystem as BuildSystem
@onready var monster_spawner: MonsterSpawner = $MonsterSpawner as MonsterSpawner
@onready var player: PlayerController = $Player as PlayerController
@onready var player_rig: PlayerRig = $Player/PlayerRig as PlayerRig
@onready var melee_combat: MeleeCombat = $Player/MeleeCombat as MeleeCombat
@onready var bow_combat: BowCombat = $Player/BowCombat as BowCombat
@onready var gravestones_root: Node3D = $Gravestones as Node3D

# Typed autoload / fallback service references (Wave 3 UI should prefer /root/* or these fields)
var items_db: ItemDB = null
var recipes_db: RecipeDB = null
var net_manager: NetworkManager = null
var save_manager: SaveManager = null

# Core simulation & survival systems
var world_gen: WorldGen = null
var biome_materials: BiomeMaterials = null
var world_state: WorldState = null
var inventory: Inventory = null
var food_system: FoodSystem = null
var rested_comfort: RestedComfort = null
var passive_skills: PassiveSkills = null

var _initialized: bool = false
var _owned_fallbacks: Array[Node] = []
var _last_rally_pool: float = 0.0
var _grave_counter: int = 0
var _glider_override_active: bool = false
var _stream_accum_s: float = 0.0


func _ready() -> void:
	ensure_initialized()


func _exit_tree() -> void:
	for n: Node in _owned_fallbacks:
		if n != null and is_instance_valid(n) and not n.is_inside_tree():
			n.free()
	_owned_fallbacks.clear()


func _process(delta: float) -> void:
	if not _initialized or not sync_process_enabled:
		return
	step_survival(delta)
	_stream_accum_s += delta
	if _stream_accum_s >= 0.25 and chunk_streamer != null and player != null:
		_stream_accum_s = 0.0
		var focus_pts: Array[Vector3] = [player.global_position]
		chunk_streamer.update_focus_points(focus_pts, 2)


func ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	_bind_autoloads()

	world_gen = WorldGenScript.new(world_seed)
	biome_materials = BiomeMatsScript.new()
	world_state = WorldStateScript.new()
	world_state.world_seed = world_seed

	inventory = InventoryScript.new(items_db, recipes_db)
	food_system = FoodSystemScript.new()
	rested_comfort = RestedComfortScript.new()
	passive_skills = PassiveSkillsScript.new()

	# Strictly sunless environment & light budget
	if sub_env != null:
		sub_env.ensure_built()
	if light_budget != null and player != null:
		light_budget.set_focus_node(player)

	# Wire chunk streamer <-> foliage & stone generators
	if chunk_streamer != null:
		chunk_streamer.setup(world_gen, biome_materials)
		if not chunk_streamer.chunk_loaded.is_connected(_on_chunk_loaded):
			chunk_streamer.chunk_loaded.connect(_on_chunk_loaded)
		if not chunk_streamer.chunk_unloaded.is_connected(_on_chunk_unloaded):
			chunk_streamer.chunk_unloaded.connect(_on_chunk_unloaded)

	if foliage_gen != null:
		foliage_gen.setup(world_gen, biome_materials, light_budget, world_seed)
	if stone_gen != null:
		stone_gen.setup(world_gen, biome_materials, world_seed, light_budget)

	# Wire player, rig, melee & bow combat
	var spawn_pos: Vector3 = world_gen.get_spawn_pos()
	if player != null:
		player.global_position = spawn_pos
		player.set_bed_spawn(spawn_pos)
		if player_rig != null:
			player_rig.ensure_built()
			if light_budget != null:
				player_rig.set_light_budget_manager(light_budget, 10)
		if melee_combat != null:
			melee_combat.setup(player, player.peer_id, player.max_hp, player.max_stamina)
			if not melee_combat.hit_landed.is_connected(_on_melee_hit_landed):
				melee_combat.hit_landed.connect(_on_melee_hit_landed)
		if bow_combat != null:
			bow_combat.setup(player, player.peer_id, self)
		player.bind_components(player_rig, melee_combat, bow_combat)
		if not player.died.is_connected(_on_player_died):
			player.died.connect(_on_player_died)
		sync_player_to_combat()
		apply_glider_stats_from_item_db(player.glider_tier, player.glider_quality)

	# Wire build system & monster spawner
	if build_system != null:
		build_system.setup(world_gen, foliage_gen, light_budget, recipes_db, world_state)
		if not world_state.build_pieces.is_empty():
			build_system.load_from_world_state(world_state)

	if monster_spawner != null:
		monster_spawner.setup(world_gen, chunk_streamer, 1)
		_register_available_monster_tables()

	if build_world_on_ready:
		build_world()


func build_world() -> void:
	if cavern_vault != null:
		cavern_vault.build_vault(world_seed)

	if poi_hollows != null:
		poi_hollows.build(world_gen, light_budget, sub_env)
	if poi_mycelial != null:
		poi_mycelial.build(world_gen, light_budget, sub_env)
	if poi_gilded != null:
		poi_gilded.build(world_gen, light_budget, sub_env)

	if chunk_streamer != null and player != null:
		chunk_streamer.force_load_around(player.global_position, maxi(0, initial_chunk_radius))

	if sub_env != null and player != null and world_gen != null:
		var weights: Vector3 = world_gen.sample_biome_weights(player.global_position.x, player.global_position.z)
		sub_env.snap_biome_mood(weights, player.global_position)


func _bind_autoloads() -> void:
	var root: Window = get_tree().root if is_inside_tree() else null

	if root != null:
		items_db = root.get_node_or_null("Items") as ItemDB
		recipes_db = root.get_node_or_null("Recipes") as RecipeDB
		net_manager = root.get_node_or_null("NetManager") as NetworkManager
		save_manager = root.get_node_or_null("Saves") as SaveManager

	if items_db == null:
		items_db = ItemDBScript.new()
		_owned_fallbacks.append(items_db)
	items_db.ensure_loaded()

	if recipes_db == null:
		recipes_db = RecipeDBScript.new()
		_owned_fallbacks.append(recipes_db)
	recipes_db.ensure_loaded()

	if net_manager == null:
		net_manager = NetworkManagerScript.new()
		_owned_fallbacks.append(net_manager)

	if save_manager == null:
		save_manager = SaveManagerScript.new()
		_owned_fallbacks.append(save_manager)


func _register_available_monster_tables() -> void:
	if monster_spawner == null:
		return
	var pairs: Array = [
		[Contracts.BiomeId.HOLLOWS, MOBS_HOLLOWS_PATH],
		[Contracts.BiomeId.MYCELIAL, MOBS_MYCELIAL_PATH],
		[Contracts.BiomeId.GILDED, MOBS_GILDED_PATH],
	]
	for entry_v: Variant in pairs:
		var pair: Array = entry_v as Array
		var b_id: int = int(pair[0])
		var path: String = str(pair[1])
		if not ResourceLoader.exists(path):
			continue
		var res: Resource = ResourceLoader.load(path)
		if res is GDScript and (res as GDScript).can_instantiate():
			var mod_obj: Object = (res as GDScript).new()
			if mod_obj != null and mod_obj.has_method("get_spawn_table"):
				var table_v: Variant = mod_obj.call("get_spawn_table")
				if table_v is Array:
					var typed_table: Array[Dictionary] = []
					for item_v: Variant in (table_v as Array):
						if item_v is Dictionary:
							typed_table.append(item_v as Dictionary)
					if not typed_table.is_empty():
						monster_spawner.register_biome_table(b_id, typed_table)


# ---------------------------------------------------------------------------
# Glider stat override from ItemDB (per Wave 1 #38 integration note)
# ---------------------------------------------------------------------------

func set_player_glider(tier: int, quality: int = 1) -> Dictionary:
	if player == null:
		return {}
	player.set_glider_tier(tier, quality)
	return apply_glider_stats_from_item_db(player.glider_tier, player.glider_quality)


func apply_glider_stats_from_item_db(tier: int, quality: int = 1) -> Dictionary:
	if player == null or player.glider == null or items_db == null:
		return {}
	var clamped_tier: int = clampi(tier, 1, 3)
	var clamped_q: int = clampi(quality, 1, 4)
	var item_id: String = "glider_t%d" % clamped_tier
	if not items_db.has_item(item_id):
		return {}
	var st: Dictionary = items_db.get_item_stats(item_id, clamped_q)
	if st.is_empty():
		return {}

	var glide_speed: float = maxf(1.0, float(st.get("glide_speed", player.glider.cruise_mps)))
	var sink_rate: float = maxf(0.4, float(st.get("sink_rate", player.glider.min_sink_mps)))
	var lift_mult: float = maxf(0.5, float(st.get("lift_mult", player.glider.updraft_mult)))
	var turn_rate: float = maxf(0.5, float(st.get("turn_rate", player.glider.turn_rate_rad)))
	var sta_drain: float = maxf(0.5, float(st.get("stamina_drain_per_s", player.glider.stamina_drain_per_s)))

	player.glider.tier = clamped_tier
	player.glider.quality = clamped_q
	player.glider.tier_id = item_id
	player.glider.cruise_mps = glide_speed
	player.glider.min_sink_mps = sink_rate
	player.glider.max_dive_mps = maxf(glide_speed * 2.2, player.glider.cruise_mps + 16.0)
	player.glider.updraft_mult = lift_mult
	player.glider.turn_rate_rad = turn_rate
	player.glider.stamina_drain_per_s = sta_drain
	_glider_override_active = true
	return player.glider.get_stats()


# ---------------------------------------------------------------------------
# PlayerController <-> MeleeCombat rally / parry / dodge sync (per #38)
# ---------------------------------------------------------------------------

func sync_player_to_combat() -> void:
	if player == null or melee_combat == null:
		return
	melee_combat.max_hp = player.max_hp
	melee_combat.hp = player.current_hp
	melee_combat.max_stamina = player.max_stamina
	melee_combat.stamina = player.current_stamina
	melee_combat.max_poise = player.max_poise
	melee_combat.poise = player.current_poise
	melee_combat.armor_flat = player.armor_rating
	_last_rally_pool = melee_combat.rally_pool


func apply_synced_player_damage(packet: Dictionary) -> Dictionary:
	if player == null:
		return {"applied": 0.0, "blocked": false, "parried": false, "dodged": false, "dead": true}
	if melee_combat == null:
		return player.apply_damage(packet)

	sync_player_to_combat()
	var res: Dictionary = player.apply_damage(packet)
	var outcome: String = str(res.get("outcome", "unblocked"))

	if bool(res.get("parried", false)):
		# Perfect parry reclaims full rally pool inside MeleeCombat.
		player.current_hp = clampf(melee_combat.hp, 0.0, player.max_hp)
		player.current_stamina = clampf(melee_combat.stamina, 0.0, player.max_stamina)
		player.current_poise = clampf(melee_combat.poise, 0.0, player.max_poise)
	elif bool(res.get("dodged", false)):
		# Perfect dodge grants stamina refund inside MeleeCombat.
		player.current_stamina = clampf(melee_combat.stamina, 0.0, player.max_stamina)
		player.current_poise = clampf(melee_combat.poise, 0.0, player.max_poise)
	elif outcome == "blocked" or outcome == "guard_crushed":
		# Held block chip & guard crush stamina/poise come directly from MeleeCombat.
		player.current_stamina = clampf(melee_combat.stamina, 0.0, player.max_stamina)
		player.current_poise = clampf(melee_combat.poise, 0.0, player.max_poise)
		melee_combat.hp = player.current_hp
	else:
		# Unblocked hit: PlayerController HP is authoritative (prevents double armor subtraction).
		melee_combat.hp = player.current_hp
		melee_combat.stamina = player.current_stamina
		melee_combat.poise = player.current_poise
		var applied: float = maxf(0.0, float(res.get("applied", 0.0)))
		if not player.is_dead and applied > 0.0:
			var max_missing: float = maxf(0.0, player.max_hp - player.current_hp)
			melee_combat.rally_pool = minf(max_missing, applied * MeleeCombat.RALLY_CONVERT_RATIO)
		elif player.is_dead:
			melee_combat.rally_pool = 0.0

	_last_rally_pool = melee_combat.rally_pool
	res["rally_pool"] = melee_combat.rally_pool
	return res


func _on_melee_hit_landed(_target: Node, _packet: Dictionary, _result: Dictionary) -> void:
	if player == null or melee_combat == null:
		return
	var gained: float = melee_combat.hp - player.current_hp
	if gained > 0.001 and not player.is_dead:
		player.heal(gained)
	melee_combat.hp = player.current_hp
	_last_rally_pool = melee_combat.rally_pool


# ---------------------------------------------------------------------------
# Survival tick, food, rested comfort, gravestone
# ---------------------------------------------------------------------------

func eat_food(item_id: String) -> Dictionary:
	if food_system == null:
		return {"ok": false, "reason": "no_food_system"}
	var res: Dictionary = food_system.eat_food(item_id, items_db)
	if bool(res.get("ok", false)):
		_sync_survival_to_player()
	return res


func step_survival(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	if food_system != null:
		food_system.tick(delta)
	if passive_skills != null:
		passive_skills.tick(delta)
	if player != null:
		var sheltered: bool = build_system.is_sheltered(player.global_position) if build_system != null else false
		var near_fire: bool = build_system.has_lit_fire_near(player.global_position, 8.0) if build_system != null else false
		var comfort_items: Array[String] = build_system.get_nearby_comfort_items(player.global_position, 10.0) if build_system != null else []
		if rested_comfort != null:
			rested_comfort.tick(delta, sheltered, near_fire, comfort_items)
		_sync_survival_to_player()
		if sub_env != null and world_gen != null:
			var weights: Vector3 = world_gen.sample_biome_weights(player.global_position.x, player.global_position.z)
			sub_env.update_biome_mood(weights, player.global_position, delta)


func _sync_survival_to_player() -> void:
	if player == null:
		return
	if food_system != null:
		var hp_regen: float = food_system.get_hp_regen_per_s()
		var sta_mult: float = 1.0
		if rested_comfort != null:
			hp_regen *= rested_comfort.get_hp_regen_mult()
			sta_mult = rested_comfort.get_stamina_regen_mult()
		player.set_food_buffs(
			food_system.get_bonus_hp(),
			food_system.get_bonus_stamina(),
			hp_regen,
			1.0
		)
		player.set_rested(rested_comfort != null and rested_comfort.is_rested(), sta_mult)
	if inventory != null:
		player.armor_rating = inventory.get_total_armor()
		player.set_encumbrance(inventory.get_total_weight(), inventory.max_weight)
	sync_player_to_combat()


func spawn_gravestone_at(pos: Vector3) -> Gravestone:
	if inventory == null or gravestones_root == null:
		return null
	var dropped_items: Array = []
	for i in range(inventory.BACKPACK_SLOTS):
		var slot: Dictionary = inventory.get_slot(i)
		if not slot.is_empty() and int(slot.get("count", 0)) > 0:
			dropped_items.append(slot.duplicate(true))
			inventory.remove_item(str(slot["item_id"]), int(slot["count"]))
	if dropped_items.is_empty():
		return null
	_grave_counter += 1
	var grave: Gravestone = GravestoneScript.new()
	grave.name = "Gravestone_%d" % _grave_counter
	gravestones_root.add_child(grave)
	var pid: int = player.peer_id if player != null else 1
	var pname: String = player.player_name if player != null else "Wanderer"
	grave.setup(pid, pname, dropped_items, pos, true)
	return grave


func _on_player_died(pos: Vector3) -> void:
	if passive_skills != null:
		passive_skills.apply_death_penalty()
	spawn_gravestone_at(pos)


# ---------------------------------------------------------------------------
# Chunk streaming handlers
# ---------------------------------------------------------------------------

func _on_chunk_loaded(coord: Vector2i, chunk: TerrainChunk, is_near: bool) -> void:
	if foliage_gen != null:
		foliage_gen.populate_chunk(coord, chunk, is_near)
	if stone_gen != null:
		stone_gen.populate_chunk(coord, chunk, is_near)


func _on_chunk_unloaded(coord: Vector2i) -> void:
	if foliage_gen != null:
		foliage_gen.clear_chunk(coord)
	if stone_gen != null:
		stone_gen.clear_chunk(coord)
