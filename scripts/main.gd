extends Node3D

## Root integration scene for Abyssal Vale.
## Wires SubterraneanEnv, LightBudgetManager, CavernVault, WorldGen, ChunkStreamer,
## FoliageGenerator, StoneGenerator, all 3 biome POIs, BuildSystem, MonsterSpawner,
## PlayerController (+ PlayerRig, MeleeCombat, BowCombat), Inventory, FoodSystem,
## RestedComfort, PassiveSkills, WorldState, and Wave 3 UI/HUD/Map/Menus/Audio.
##
## Autoload singletons registered in project.godot (Option A, zero class_name collisions):
##   - /root/Items       (ItemDB)
##   - /root/Recipes     (RecipeDB)
##   - /root/NetManager  (NetworkManager)
##   - /root/Saves       (SaveManager)
##   - /root/Audio       (AudioManager)

const WorldGenScript := preload("res://scripts/world/world_gen.gd")
const BiomeMatsScript := preload("res://scripts/art/biome_materials.gd")
const WorldStateScript := preload("res://scripts/core/world_state.gd")
const InventoryScript := preload("res://scripts/systems/inventory.gd")
const FoodSystemScript := preload("res://scripts/systems/food_system.gd")
const RestedComfortScript := preload("res://scripts/systems/rested_comfort.gd")
const PassiveSkillsScript := preload("res://scripts/systems/passive_skills.gd")
const GravestoneScript := preload("res://scripts/systems/gravestone.gd")
const SurvivalDirectorScript := preload("res://scripts/systems/survival_director.gd")
const CombatVfxScript := preload("res://scripts/vfx/combat_vfx.gd")
const ItemDBScript := preload("res://scripts/data/item_db.gd")
const RecipeDBScript := preload("res://scripts/data/recipe_db.gd")
const NetworkManagerScript := preload("res://scripts/net/network_manager.gd")
const SaveManagerScript := preload("res://scripts/core/save_manager.gd")
const AudioManagerScript := preload("res://scripts/audio/audio_manager.gd")

const GameHudScript := preload("res://scripts/ui/game_hud.gd")
const BossBarUiScript := preload("res://scripts/ui/boss_bar_ui.gd")
const PartyHudScript := preload("res://scripts/ui/party_hud.gd")
const PauseMenuScript := preload("res://scripts/ui/pause_menu.gd")
const SettingsMenuScript := preload("res://scripts/ui/settings_menu.gd")
const InventoryUiScript := preload("res://scripts/ui/inventory_ui.gd")
const CraftingUiScript := preload("res://scripts/ui/crafting_ui.gd")
const BuildWheelUiScript := preload("res://scripts/ui/build_wheel_ui.gd")
const ProgressionCodexUiScript := preload("res://scripts/ui/progression_codex_ui.gd")
const WorldMapUiScript := preload("res://scripts/ui/world_map_ui.gd")
const MinimapUiScript := preload("res://scripts/ui/minimap_ui.gd")

const MOBS_HOLLOWS_PATH: String = "res://scripts/monsters/mobs_hollows.gd"
const MOBS_MYCELIAL_PATH: String = "res://scripts/monsters/mobs_mycelial.gd"
const MOBS_GILDED_PATH: String = "res://scripts/monsters/mobs_gilded.gd"
const BOSS_HUD_DETECT_RANGE_M: float = 135.0
const UI_SYNC_INTERVAL_S: float = 0.20

@export var world_seed: int = 42069
@export var build_world_on_ready: bool = true
@export var initial_chunk_radius: int = 1
@export var sync_process_enabled: bool = true
@export var create_ui_on_init: bool = true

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

# Typed autoload / fallback service references
var items_db: ItemDB = null
var recipes_db: RecipeDB = null
var net_manager: NetworkManager = null
var save_manager: SaveManager = null
var audio_manager: AudioManagerScript = null

# Core simulation & survival systems
var world_gen: WorldGen = null
var biome_materials: BiomeMaterials = null
var world_state: WorldState = null
var inventory: Inventory = null
var food_system: FoodSystem = null
var rested_comfort: RestedComfort = null
var passive_skills: PassiveSkills = null
var survival_director: SurvivalDirectorScript = null
var world_drops_root: Node3D = null

# Wave 3 UI layers & widgets
var ui_overlay: CanvasLayer = null
var game_hud: GameHudScript = null
var boss_bar_ui: BossBarUiScript = null
var party_hud: PartyHudScript = null
var pause_menu: PauseMenuScript = null
var settings_menu: SettingsMenuScript = null
var inventory_ui: InventoryUiScript = null
var crafting_ui: CraftingUiScript = null
var build_wheel_ui: BuildWheelUiScript = null
var progression_codex_ui: ProgressionCodexUiScript = null
var world_map_ui: WorldMapUiScript = null
var minimap_ui: MinimapUiScript = null

var _initialized: bool = false
var _owned_fallbacks: Array[Node] = []
var _last_rally_pool: float = 0.0
var _grave_counter: int = 0
var _last_gravestone_pos: Variant = null
var _glider_override_active: bool = false
var _stream_accum_s: float = 0.0
var _ui_accum_s: float = 0.0
var _last_audio_biome: int = -1
var _last_audio_boss: bool = false
var _session_config: Dictionary = {}
var _active_world_name: String = "Abyssal Reach"
var _active_char_name: String = "Wanderer"
var _active_dye_index: int = 0
var _prev_gameplay_mouse_mode: int = Input.MOUSE_MODE_CAPTURED
var _ui_signals_bound: bool = false
var _tree_node_added_bound: bool = false
var _active_hotbar_item_id: String = ""
var _active_hotbar_slot_idx: int = -1
var _active_hunting_yield_mult: float = 1.0
var _active_forage_node_id: String = ""
var _active_chest: ChestContainer = null
var _base_melee_auto_process: bool = true
var _bound_monsters: Dictionary = {}
var _player_stats_stamp: int = 0
var _last_observed_player_hp: float = -1.0
var _last_player_hp_drop_frame: int = -1
var _last_player_hp_drop_amount: float = 0.0
var _build_hint_shown_for_slot: int = -1
var _last_prompt_text: String = ""
var _last_prompt_key: String = ""
var _glider_xp_accum_s: float = 0.0


func _ready() -> void:
	ensure_initialized()


func _exit_tree() -> void:
	_unbind_ui_and_net_signals()
	if _tree_node_added_bound and is_inside_tree() and get_tree() != null:
		var cb := Callable(self, "_on_tree_node_added")
		if get_tree().node_added.is_connected(cb):
			get_tree().node_added.disconnect(cb)
	_tree_node_added_bound = false
	if survival_director != null:
		survival_director.cleanup()
	for n: Node in _owned_fallbacks:
		if n != null and is_instance_valid(n) and not n.is_inside_tree():
			n.free()
	_owned_fallbacks.clear()


func _process(delta: float) -> void:
	if not _initialized or not sync_process_enabled:
		return
	_sync_input_and_combat_gates()
	if build_system != null and build_system.is_in_build_mode() and player != null and not _has_any_modal_open():
		_update_build_ghost()
	step_survival(delta)
	_stream_accum_s += delta
	if _stream_accum_s >= 0.25 and chunk_streamer != null and player != null:
		_stream_accum_s = 0.0
		var focus_pts: Array[Vector3] = [player.global_position]
		chunk_streamer.update_focus_points(focus_pts, 2)
	_ui_accum_s += delta
	if _ui_accum_s >= UI_SYNC_INTERVAL_S:
		_ui_accum_s = 0.0
		_sync_ui_and_audio()
	elif audio_manager != null and player != null:
		_update_glide_wind_audio()


func _unhandled_input(event: InputEvent) -> void:
	if not _initialized:
		return
	var vp: Viewport = get_viewport()

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			return
		if _has_any_modal_open():
			return
		var in_build: bool = build_system != null and build_system.is_in_build_mode()
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var dir: int = -1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			if in_build:
				build_system.rotate_ghost((45.0 if mb.shift_pressed else 22.5) * float(dir))
				if vp != null:
					vp.set_input_as_handled()
			elif inventory != null:
				var cur_idx: int = inventory.active_hotbar_idx
				select_hotbar_slot((cur_idx + dir + Inventory.HOTBAR_SLOTS) % Inventory.HOTBAR_SLOTS)
				if vp != null:
					vp.set_input_as_handled()
			return
		if in_build:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_try_place_active_build_piece()
				if vp != null:
					vp.set_input_as_handled()
				return
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				_try_dismantle_aimed_build_piece()
				if vp != null:
					vp.set_input_as_handled()
				return
		else:
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				if _active_hotbar_item_id == "build_hammer":
					toggle_build_wheel()
					if vp != null:
						vp.set_input_as_handled()
					return
				if _is_hotbar_item_usable(_active_hotbar_item_id):
					use_active_hotbar_item()
					if vp != null:
						vp.set_input_as_handled()
					return
		return

	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	# Ignore gameplay hotkeys while typing in any LineEdit/TextEdit (e.g. map pin labels).
	if vp != null:
		var focus_owner: Control = vp.gui_get_focus_owner()
		if focus_owner is LineEdit or focus_owner is TextEdit:
			if ke.physical_keycode == KEY_ESCAPE or ke.keycode == KEY_ESCAPE:
				focus_owner.release_focus()
				vp.set_input_as_handled()
			return

	var is_esc: bool = ke.is_action_pressed("pause") or ke.physical_keycode == KEY_ESCAPE or ke.keycode == KEY_ESCAPE
	if is_esc:
		if not _has_any_modal_open() and build_system != null and build_system.is_in_build_mode():
			build_system.exit_build_mode()
			if vp != null:
				vp.set_input_as_handled()
			return
		if _close_top_modal():
			if vp != null:
				vp.set_input_as_handled()
			return
		if pause_menu != null:
			pause_menu.toggle_pause()
			if vp != null:
				vp.set_input_as_handled()
		return

	# Do not toggle gameplay panels while paused.
	if pause_menu != null and pause_menu.is_paused_open():
		return

	if ke.is_action_pressed("world_map") or ke.physical_keycode == KEY_M or ke.keycode == KEY_M:
		if world_map_ui != null:
			if not world_map_ui.is_map_open():
				_close_non_map_modals()
			world_map_ui.toggle_map()
			_sync_mouse_mode_for_modals()
			if vp != null:
				vp.set_input_as_handled()
		return

	if ke.is_action_pressed("inventory") or ke.physical_keycode == KEY_I or ke.physical_keycode == KEY_TAB:
		toggle_inventory_and_crafting()
		if vp != null:
			vp.set_input_as_handled()
		return

	if ke.is_action_pressed("build_menu") or ke.physical_keycode == KEY_B:
		toggle_build_wheel()
		if vp != null:
			vp.set_input_as_handled()
		return

	if ke.physical_keycode == KEY_H or ke.keycode == KEY_H:
		toggle_progression_codex()
		if vp != null:
			vp.set_input_as_handled()
		return

	if _has_any_modal_open():
		return

	# Hotbar 1..8 selection
	for hi: int in range(Inventory.HOTBAR_SLOTS):
		var act_name: StringName = StringName("hotbar_%d" % (hi + 1))
		var key_code: int = KEY_1 + hi
		if (InputMap.has_action(act_name) and ke.is_action_pressed(act_name)) or ke.physical_keycode == key_code or ke.keycode == key_code:
			select_hotbar_slot(hi)
			if vp != null:
				vp.set_input_as_handled()
			return

	if (ke.physical_keycode == KEY_R or ke.keycode == KEY_R) and build_system != null and build_system.is_in_build_mode():
		build_system.rotate_ghost(45.0 if ke.shift_pressed else 22.5)
		if vp != null:
			vp.set_input_as_handled()
		return

	if ke.physical_keycode == KEY_U or ke.keycode == KEY_U:
		if _is_hotbar_item_usable(_active_hotbar_item_id):
			use_active_hotbar_item()
			if vp != null:
				vp.set_input_as_handled()
		return


func ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	_bind_autoloads()
	_load_session_config()

	world_gen = WorldGenScript.new(world_seed)
	biome_materials = BiomeMatsScript.new()
	world_state = WorldStateScript.new()
	world_state.world_seed = world_seed
	world_state.world_name = _active_world_name

	inventory = InventoryScript.new(items_db, recipes_db)
	food_system = FoodSystemScript.new()
	rested_comfort = RestedComfortScript.new()
	passive_skills = PassiveSkillsScript.new()
	survival_director = SurvivalDirectorScript.new()

	world_drops_root = get_node_or_null("WorldDrops") as Node3D
	if world_drops_root == null:
		world_drops_root = Node3D.new()
		world_drops_root.name = "WorldDrops"
		add_child(world_drops_root)

	# Attempt loading existing saved world/character when launched from TitleMenu
	_apply_session_saves_if_present()

	if not inventory.changed.is_connected(_on_inventory_changed):
		inventory.changed.connect(_on_inventory_changed)
	if not inventory.equipment_changed.is_connected(_on_inventory_equipment_changed):
		inventory.equipment_changed.connect(_on_inventory_equipment_changed)
	if not inventory.recipe_unlocked.is_connected(_on_inventory_recipe_unlocked):
		inventory.recipe_unlocked.connect(_on_inventory_recipe_unlocked)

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
		if not foliage_gen.node_harvested.is_connected(_on_foliage_node_harvested):
			foliage_gen.node_harvested.connect(_on_foliage_node_harvested)
	if stone_gen != null:
		stone_gen.setup(world_gen, biome_materials, world_seed, light_budget)

	# Wire player, rig, melee & bow combat
	var spawn_pos: Vector3 = world_gen.get_spawn_pos()
	if player != null:
		player.global_position = spawn_pos
		player.set_bed_spawn(spawn_pos)
		if not _active_char_name.is_empty():
			player.player_name = _active_char_name
		if player_rig != null:
			player_rig.ensure_built()
			_apply_player_dye_from_session()
			if light_budget != null:
				player_rig.set_light_budget_manager(light_budget, 10)
		if melee_combat != null:
			_base_melee_auto_process = melee_combat.auto_physics_process
			melee_combat.setup(player, player.peer_id, player.max_hp, player.max_stamina)
			if not melee_combat.hit_landed.is_connected(_on_melee_hit_landed):
				melee_combat.hit_landed.connect(_on_melee_hit_landed)
		if bow_combat != null:
			bow_combat.setup(player, player.peer_id, self)
			bow_combat.arrow_consumer = Callable(self, "_consume_one_arrow")
			bow_combat.arrow_counter = Callable(self, "_count_arrows")
			if not bow_combat.arrow_hit.is_connected(_on_bow_arrow_hit):
				bow_combat.arrow_hit.connect(_on_bow_arrow_hit)
		player.bind_components(player_rig, melee_combat, bow_combat)
		if not player.died.is_connected(_on_player_died):
			player.died.connect(_on_player_died)
		if not player.interacted.is_connected(_on_player_interacted):
			player.interacted.connect(_on_player_interacted)
		if not player.stats_changed.is_connected(_on_player_stats_changed):
			player.stats_changed.connect(_on_player_stats_changed)
		_last_observed_player_hp = player.current_hp

		# True zero-gear start for brand-new or empty-inventory characters; otherwise sync immediately.
		if _is_starting_zero_gear():
			_apply_zero_gear_start()
		else:
			sync_equipped_from_inventory()
		sync_player_to_combat()

	# Wire build system & monster spawner
	if build_system != null:
		build_system.setup(world_gen, foliage_gen, light_budget, recipes_db, world_state)
		if not build_system.piece_removed.is_connected(_on_build_piece_removed):
			build_system.piece_removed.connect(_on_build_piece_removed)
		if not build_system.build_mode_changed.is_connected(_on_build_mode_changed):
			build_system.build_mode_changed.connect(_on_build_mode_changed)
		if not world_state.build_pieces.is_empty():
			build_system.load_from_world_state(world_state)

	if monster_spawner != null:
		monster_spawner.setup(world_gen, chunk_streamer, 1)
		_register_available_monster_tables()
		if not monster_spawner.monster_spawned.is_connected(_on_monster_spawned):
			monster_spawner.monster_spawned.connect(_on_monster_spawned)
		if not monster_spawner.boss_spawned.is_connected(_on_boss_spawned):
			monster_spawner.boss_spawned.connect(_on_boss_spawned)

	if is_inside_tree() and get_tree() != null and not _tree_node_added_bound:
		var added_cb := Callable(self, "_on_tree_node_added")
		if not get_tree().node_added.is_connected(added_cb):
			get_tree().node_added.connect(added_cb)
		_tree_node_added_bound = true

	# Wire Wave 3 UI, HUD, Map, Menus & Audio (headless-safe)
	if create_ui_on_init:
		_build_and_bind_ui()

	if build_world_on_ready:
		build_world()

	_sync_ui_and_audio()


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

	if world_map_ui != null and world_gen != null and world_map_ui.get_world_gen() != world_gen:
		world_map_ui.setup(world_gen)
		if minimap_ui != null:
			minimap_ui.setup(world_map_ui)


func _bind_autoloads() -> void:
	var root: Window = get_tree().root if is_inside_tree() else null

	if root != null:
		items_db = root.get_node_or_null("Items") as ItemDB
		recipes_db = root.get_node_or_null("Recipes") as RecipeDB
		net_manager = root.get_node_or_null("NetManager") as NetworkManager
		save_manager = root.get_node_or_null("Saves") as SaveManager
		audio_manager = root.get_node_or_null("Audio") as AudioManagerScript
		if audio_manager == null:
			audio_manager = root.get_node_or_null("AudioManager") as AudioManagerScript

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

	if audio_manager == null:
		audio_manager = AudioManagerScript.new()
		_owned_fallbacks.append(audio_manager)


func _load_session_config() -> void:
	_session_config.clear()
	if net_manager != null and net_manager.has_meta("session_config"):
		var nm_cfg: Variant = net_manager.get_meta("session_config")
		if nm_cfg is Dictionary:
			_session_config = (nm_cfg as Dictionary).duplicate(true)
	elif Engine.has_meta("abyss_session_config"):
		var eng_cfg: Variant = Engine.get_meta("abyss_session_config")
		if eng_cfg is Dictionary:
			_session_config = (eng_cfg as Dictionary).duplicate(true)

	if _session_config.is_empty():
		return

	if _session_config.has("world_seed"):
		var sv: int = int(_session_config.get("world_seed", world_seed))
		if sv != 0:
			world_seed = sv
	var wname: String = str(_session_config.get("world_name", "")).strip_edges()
	if not wname.is_empty():
		_active_world_name = wname
	var cname: String = str(_session_config.get("character_name", "")).strip_edges()
	if not cname.is_empty():
		_active_char_name = cname
	_active_dye_index = int(_session_config.get("dye_index", 0))


func _apply_session_saves_if_present() -> void:
	if _session_config.is_empty() or save_manager == null:
		return
	var is_new_world: bool = bool(_session_config.get("is_new_world", true))
	var mode: String = str(_session_config.get("mode", "solo"))
	if not is_new_world and (mode == "solo" or mode == "host"):
		var loaded_ws: WorldState = save_manager.load_world(_active_world_name)
		if loaded_ws != null:
			world_state = loaded_ws
			world_seed = world_state.world_seed
			world_gen = WorldGenScript.new(world_seed)
	var is_new_char: bool = bool(_session_config.get("is_new_character", true))
	if not is_new_char:
		var char_data: Dictionary = save_manager.load_character(_active_char_name)
		if not char_data.is_empty():
			if char_data.has("inventory") and char_data["inventory"] is Dictionary and inventory != null:
				inventory.from_dict(char_data["inventory"] as Dictionary)
			if char_data.has("skills") and char_data["skills"] is Dictionary and passive_skills != null:
				passive_skills.from_dict(char_data["skills"] as Dictionary)
			if char_data.has("dye_index"):
				_active_dye_index = int(char_data.get("dye_index", _active_dye_index))


func _apply_player_dye_from_session() -> void:
	if player_rig == null:
		return
	var dye_v: Variant = _session_config.get("dye_colors", null)
	if dye_v is Array and (dye_v as Array).size() >= 4:
		var cols: Array = dye_v as Array
		player_rig.set_player_dye(cols[0] as Color, cols[1] as Color, cols[2] as Color, cols[3] as Color)
	elif not _session_config.is_empty():
		var pal: Dictionary = PlayerRig.get_palette_for_peer(_active_dye_index + 1)
		player_rig.set_player_dye(
			pal.get("cloth", Color(0.24, 0.44, 0.68, 1.0)) as Color,
			pal.get("cream", Color(0.84, 0.80, 0.71, 1.0)) as Color,
			pal.get("leather", Color(0.42, 0.28, 0.19, 1.0)) as Color,
			pal.get("steel", Color(0.68, 0.74, 0.82, 1.0)) as Color
		)


func _build_and_bind_ui() -> void:
	if game_hud != null:
		return

	# GameHud (own CanvasLayer)
	game_hud = GameHudScript.new()
	game_hud.name = "GameHud"
	game_hud.layer = 10
	add_child(game_hud)
	game_hud.set_world_gen(world_gen)
	game_hud.bind_systems(player, melee_combat, bow_combat, inventory, food_system, rested_comfort, build_system)

	# Overlay CanvasLayer holding Control-based HUD, Map, and Panels
	ui_overlay = CanvasLayer.new()
	ui_overlay.name = "UiOverlay"
	ui_overlay.layer = 20
	add_child(ui_overlay)

	boss_bar_ui = BossBarUiScript.new()
	boss_bar_ui.name = "BossBarUi"
	ui_overlay.add_child(boss_bar_ui)

	party_hud = PartyHudScript.new()
	party_hud.name = "PartyHud"
	ui_overlay.add_child(party_hud)

	world_map_ui = WorldMapUiScript.new()
	world_map_ui.name = "WorldMapUi"
	# main.gd owns M / Esc precedence so closing any modal never double-toggles PauseMenu.
	world_map_ui.handle_toggle_key = false
	world_map_ui.visible = false
	ui_overlay.add_child(world_map_ui)
	if world_gen != null:
		world_map_ui.setup(world_gen)
	world_map_ui.set_local_identity(_active_char_name, _get_local_ping_color())

	minimap_ui = MinimapUiScript.new()
	minimap_ui.name = "MinimapUi"
	ui_overlay.add_child(minimap_ui)
	minimap_ui.setup(world_map_ui)

	inventory_ui = InventoryUiScript.new()
	inventory_ui.name = "InventoryUi"
	inventory_ui.visible = false
	ui_overlay.add_child(inventory_ui)
	inventory_ui.bind_inventory(inventory, food_system, null, false, player.peer_id if player != null else 1)

	crafting_ui = CraftingUiScript.new()
	crafting_ui.name = "CraftingUi"
	crafting_ui.visible = false
	ui_overlay.add_child(crafting_ui)
	crafting_ui.bind_context(inventory, "hand", 1, world_state.defeated_bosses if world_state != null else [])

	build_wheel_ui = BuildWheelUiScript.new()
	build_wheel_ui.name = "BuildWheelUi"
	build_wheel_ui.visible = false
	ui_overlay.add_child(build_wheel_ui)
	build_wheel_ui.bind_context(inventory, world_state.defeated_bosses if world_state != null else [])

	progression_codex_ui = ProgressionCodexUiScript.new()
	progression_codex_ui.name = "ProgressionCodexUi"
	progression_codex_ui.visible = false
	ui_overlay.add_child(progression_codex_ui)
	progression_codex_ui.bind_progression(world_state, passive_skills)

	# PauseMenu (own CanvasLayer, embeds SettingsMenu)
	pause_menu = PauseMenuScript.new()
	pause_menu.name = "PauseMenu"
	pause_menu.layer = 40
	pause_menu.esc_toggle_enabled = false
	add_child(pause_menu)
	settings_menu = pause_menu.settings_menu as SettingsMenuScript
	if settings_menu != null:
		settings_menu.apply_to_audio()
		settings_menu.apply_to_environment(sub_env)
		settings_menu.apply_to_player(player)
	pause_menu.set_save_callback(Callable(self, "save_active_session"))

	_bind_ui_and_net_signals()


func _bind_ui_and_net_signals() -> void:
	if _ui_signals_bound:
		return
	_ui_signals_bound = true

	if minimap_ui != null and not minimap_ui.map_open_requested.is_connected(_on_map_open_requested):
		minimap_ui.map_open_requested.connect(_on_map_open_requested)
	if world_map_ui != null:
		if not world_map_ui.ping_requested.is_connected(_on_map_ping_requested):
			world_map_ui.ping_requested.connect(_on_map_ping_requested)
		if not world_map_ui.closed.is_connected(_sync_mouse_mode_for_modals):
			world_map_ui.closed.connect(_sync_mouse_mode_for_modals)
	if inventory_ui != null:
		if not inventory_ui.close_requested.is_connected(_on_inventory_close_requested):
			inventory_ui.close_requested.connect(_on_inventory_close_requested)
		if not inventory_ui.chest_close_requested.is_connected(_on_chest_close_requested):
			inventory_ui.chest_close_requested.connect(_on_chest_close_requested)
		if not inventory_ui.food_eaten.is_connected(_on_ui_food_eaten):
			inventory_ui.food_eaten.connect(_on_ui_food_eaten)
		if not inventory_ui.item_equipped.is_connected(_on_ui_item_equipped):
			inventory_ui.item_equipped.connect(_on_ui_item_equipped)
	if crafting_ui != null:
		if not crafting_ui.close_requested.is_connected(_on_crafting_close_requested):
			crafting_ui.close_requested.connect(_on_crafting_close_requested)
		if not crafting_ui.item_crafted.is_connected(_on_ui_item_crafted):
			crafting_ui.item_crafted.connect(_on_ui_item_crafted)
		if not crafting_ui.item_upgraded.is_connected(_on_ui_item_upgraded):
			crafting_ui.item_upgraded.connect(_on_ui_item_upgraded)
	if build_wheel_ui != null:
		if not build_wheel_ui.close_requested.is_connected(_on_build_wheel_close_requested):
			build_wheel_ui.close_requested.connect(_on_build_wheel_close_requested)
		if not build_wheel_ui.piece_selected.is_connected(_on_build_piece_selected):
			build_wheel_ui.piece_selected.connect(_on_build_piece_selected)
	if progression_codex_ui != null:
		if not progression_codex_ui.close_requested.is_connected(_on_codex_close_requested):
			progression_codex_ui.close_requested.connect(_on_codex_close_requested)
	if pause_menu != null:
		if not pause_menu.settings_changed.is_connected(_on_settings_changed):
			pause_menu.settings_changed.connect(_on_settings_changed)
		if not pause_menu.resumed.is_connected(_sync_mouse_mode_for_modals):
			pause_menu.resumed.connect(_sync_mouse_mode_for_modals)
	if net_manager != null:
		if not net_manager.action_received.is_connected(_on_net_action_received):
			net_manager.action_received.connect(_on_net_action_received)


func _unbind_ui_and_net_signals() -> void:
	if not _ui_signals_bound:
		return
	_ui_signals_bound = false
	if net_manager != null and is_instance_valid(net_manager) and net_manager.action_received.is_connected(_on_net_action_received):
		net_manager.action_received.disconnect(_on_net_action_received)


# ---------------------------------------------------------------------------
# Modal toggles & Esc precedence
# ---------------------------------------------------------------------------

func toggle_inventory_and_crafting() -> void:
	if inventory_ui == null:
		return
	var opening: bool = not inventory_ui.visible
	if opening:
		_close_non_map_modals()
		if world_map_ui != null and world_map_ui.is_map_open():
			world_map_ui.set_map_open(false)
		var ctx: Dictionary = _resolve_crafting_station_context()
		inventory_ui.bind_inventory(inventory, food_system, null, bool(ctx["can_repair"]), player.peer_id if player != null else 1)
		inventory_ui.open_panel()
		if crafting_ui != null:
			crafting_ui.bind_context(inventory, str(ctx["station"]), int(ctx["level"]), world_state.defeated_bosses if world_state != null else [])
			crafting_ui.open_panel()
	else:
		inventory_ui.close_panel()
		if crafting_ui != null:
			crafting_ui.close_panel()
	_sync_mouse_mode_for_modals()


func toggle_build_wheel() -> void:
	if build_wheel_ui == null:
		return
	var opening: bool = not build_wheel_ui.visible
	if opening:
		_close_all_modals()
		build_wheel_ui.bind_context(inventory, world_state.defeated_bosses if world_state != null else [])
		build_wheel_ui.open_panel()
	else:
		build_wheel_ui.close_panel()
	_sync_mouse_mode_for_modals()


func toggle_progression_codex() -> void:
	if progression_codex_ui == null:
		return
	var opening: bool = not progression_codex_ui.visible
	if opening:
		_close_all_modals()
		progression_codex_ui.bind_progression(world_state, passive_skills)
		progression_codex_ui.open_panel()
	else:
		progression_codex_ui.close_panel()
	_sync_mouse_mode_for_modals()


func _close_non_map_modals() -> void:
	if inventory_ui != null and inventory_ui.visible:
		inventory_ui.close_panel()
	if crafting_ui != null and crafting_ui.visible:
		crafting_ui.close_panel()
	if build_wheel_ui != null and build_wheel_ui.visible:
		build_wheel_ui.close_panel()
	if progression_codex_ui != null and progression_codex_ui.visible:
		progression_codex_ui.close_panel()


func _close_all_modals() -> void:
	_close_non_map_modals()
	if world_map_ui != null and world_map_ui.is_map_open():
		world_map_ui.set_map_open(false)


func _close_top_modal() -> bool:
	if pause_menu != null and pause_menu.is_paused_open():
		if settings_menu != null and settings_menu.visible:
			settings_menu.close_menu()
			return true
		pause_menu.close_pause()
		return true
	if world_map_ui != null and world_map_ui.is_map_open():
		world_map_ui.set_map_open(false)
		_sync_mouse_mode_for_modals()
		return true
	if build_wheel_ui != null and build_wheel_ui.visible:
		build_wheel_ui.close_panel()
		_sync_mouse_mode_for_modals()
		return true
	if progression_codex_ui != null and progression_codex_ui.visible:
		progression_codex_ui.close_panel()
		_sync_mouse_mode_for_modals()
		return true
	var closed_inv_craft: bool = false
	if crafting_ui != null and crafting_ui.visible:
		crafting_ui.close_panel()
		closed_inv_craft = true
	if inventory_ui != null and inventory_ui.visible:
		inventory_ui.close_panel()
		closed_inv_craft = true
	if closed_inv_craft:
		_sync_mouse_mode_for_modals()
		return true
	return false


func _has_any_modal_open() -> bool:
	if pause_menu != null and pause_menu.is_paused_open():
		return true
	if world_map_ui != null and world_map_ui.is_map_open():
		return true
	if inventory_ui != null and inventory_ui.visible:
		return true
	if crafting_ui != null and crafting_ui.visible:
		return true
	if build_wheel_ui != null and build_wheel_ui.visible:
		return true
	if progression_codex_ui != null and progression_codex_ui.visible:
		return true
	return false


func _sync_mouse_mode_for_modals() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _has_any_modal_open():
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			_prev_gameplay_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _prev_gameplay_mouse_mode


func _resolve_crafting_station_context() -> Dictionary:
	if build_system == null or player == null:
		return {"station": "hand", "level": 1, "can_repair": false}
	var pos: Vector3 = player.global_position
	var forge_lvl: int = build_system.has_station_near(pos, "forge", 8.0)
	if forge_lvl > 0:
		return {"station": "forge", "level": forge_lvl, "can_repair": true}
	var wb_lvl: int = build_system.has_station_near(pos, "workbench", 8.0)
	if wb_lvl > 0:
		return {"station": "workbench", "level": wb_lvl, "can_repair": true}
	var artisan_lvl: int = build_system.has_station_near(pos, "artisan_bench", 8.0)
	if artisan_lvl > 0:
		return {"station": "artisan", "level": artisan_lvl, "can_repair": true}
	var spit_lvl: int = build_system.has_station_near(pos, "cooking_spit", 6.0)
	if spit_lvl > 0:
		return {"station": "cooking_spit", "level": spit_lvl, "can_repair": false}
	return {"station": "hand", "level": 1, "can_repair": false}


# ---------------------------------------------------------------------------
# UI / Map / BossBar / PartyHud / Audio live sync
# ---------------------------------------------------------------------------

func _sync_ui_and_audio() -> void:
	if player == null or world_gen == null:
		return
	var pos: Vector3 = player.global_position
	var biome_id: int = world_gen.sample_biome(pos.x, pos.z)
	var sheltered: bool = build_system.is_sheltered(pos) if build_system != null else false
	var near_fire: bool = build_system.has_lit_fire_near(pos, 8.0) if build_system != null else false

	if game_hud != null:
		game_hud.set_environment_state(biome_id, sheltered, near_fire)
		_refresh_interact_prompt_ui()
		_refresh_consumable_status_ui()

	var peers_list: Array[Dictionary] = _collect_remote_peer_summaries()
	if party_hud != null:
		party_hud.set_local_player_position(pos)
		party_hud.update_peers(peers_list)

	if world_map_ui != null:
		var bed_v: Variant = player.bed_spawn_pos if player.has_bed_spawn else null
		var portals_arr: Array[Dictionary] = _collect_portal_markers()
		var pins_arr: Array = world_state.map_pins if world_state != null else []
		world_map_ui.update_markers(pos, player.body_yaw, peers_list, pins_arr, [], bed_v, _last_gravestone_pos, portals_arr)
		if minimap_ui != null:
			minimap_ui.update_state(pos, player.body_yaw, peers_list, world_map_ui.get_active_pings(), biome_id)

	var active_boss: Node3D = _find_nearest_active_boss(pos)
	if boss_bar_ui != null:
		if active_boss != null:
			if boss_bar_ui.get_bound_boss() != active_boss:
				boss_bar_ui.bind_boss(active_boss)
		elif boss_bar_ui.get_bound_boss() != null:
			boss_bar_ui.clear_boss()

	var in_boss: bool = active_boss != null
	if audio_manager != null and (biome_id != _last_audio_biome or in_boss != _last_audio_boss):
		_last_audio_biome = biome_id
		_last_audio_boss = in_boss
		audio_manager.set_biome(biome_id, in_boss)
	_update_glide_wind_audio()


func _update_glide_wind_audio() -> void:
	if audio_manager == null or player == null:
		return
	var fs: String = player.flight_state
	var is_gliding: bool = (fs == "glide" or fs == "dive" or fs == "updraft")
	var is_diving: bool = (fs == "dive")
	var speed_mps: float = player.speed_kmh / 3.6
	audio_manager.update_glide_wind(speed_mps, is_gliding, is_diving)


func _find_nearest_active_boss(origin: Vector3) -> Node3D:
	if not is_inside_tree():
		return null
	var best: Node3D = null
	var best_d2: float = BOSS_HUD_DETECT_RANGE_M * BOSS_HUD_DETECT_RANGE_M
	for n: Node in get_tree().get_nodes_in_group(Contracts.GRP_BOSS):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var bn: Node3D = n as Node3D
		if bn.get("is_dead") == true:
			continue
		var d2: float = bn.global_position.distance_squared_to(origin)
		if d2 <= best_d2:
			best_d2 = d2
			best = bn
	return best


func _collect_remote_peer_summaries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_inside_tree():
		return out
	for n: Node in get_tree().get_nodes_in_group(Contracts.GRP_REMOTE):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var rn: Node3D = n as Node3D
		var pid: int = int(rn.get("peer_id")) if rn.get("peer_id") != null else 0
		var pname: String = str(rn.get("player_name")) if rn.get("player_name") != null else "Ally"
		var hp_cur: float = float(rn.get("current_hp")) if rn.get("current_hp") != null else 100.0
		var hp_max: float = float(rn.get("max_hp")) if rn.get("max_hp") != null else 100.0
		var alive: bool = not bool(rn.get("is_dead")) if rn.get("is_dead") != null else true
		var b_id: int = world_gen.sample_biome(rn.global_position.x, rn.global_position.z) if world_gen != null else 0
		var pal: Dictionary = PlayerRig.get_palette_for_peer(maxi(1, pid))
		out.append({
			"peer_id": pid,
			"name": pname,
			"pos": rn.global_position,
			"yaw": rn.rotation.y,
			"hp": hp_cur,
			"max_hp": hp_max,
			"alive": alive,
			"biome": b_id,
			"color": pal.get("cloth", Color(0.24, 0.72, 0.90, 1.0)),
		})
	return out


func _collect_portal_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if world_state == null:
		return out
	for uid_v: Variant in world_state.portals.keys():
		var pd_v: Variant = world_state.portals[uid_v]
		if pd_v is Dictionary:
			var pd: Dictionary = pd_v as Dictionary
			if pd.has("pos"):
				out.append({
					"id": str(uid_v),
					"tag": str(pd.get("tag", "Portal")),
					"pos": pd["pos"],
				})
	return out


func _get_local_ping_color() -> Color:
	var pal: Dictionary = PlayerRig.get_palette_for_peer(_active_dye_index + 1)
	return pal.get("cloth", Color(0.28, 0.80, 0.96, 1.0)) as Color


# ---------------------------------------------------------------------------
# UI & Network signal callbacks
# ---------------------------------------------------------------------------

func _on_map_open_requested() -> void:
	if world_map_ui != null:
		_close_non_map_modals()
		world_map_ui.set_map_open(true)
		_sync_mouse_mode_for_modals()


func _on_map_ping_requested(world_pos: Vector3, label: String) -> void:
	if world_map_ui != null:
		world_map_ui.add_ping(world_pos, _active_char_name, _get_local_ping_color(), label)
	if net_manager != null and net_manager.is_online():
		net_manager.send_action("ping", {
			"x": world_pos.x,
			"y": world_pos.y,
			"z": world_pos.z,
			"label": label.left(48),
		})
	if audio_manager != null:
		audio_manager.play_ui_click()


func _on_net_action_received(sender_id: int, action: String, payload: Dictionary) -> void:
	if action == "ping" and world_map_ui != null:
		var px: float = float(payload.get("x", 0.0))
		var py: float = float(payload.get("y", 0.0))
		var pz: float = float(payload.get("z", 0.0))
		if is_finite(px) and is_finite(py) and is_finite(pz):
			var info: Dictionary = net_manager.get_peer_info(sender_id) if net_manager != null else {}
			var sname: String = str(info.get("name", "Friend %d" % sender_id))
			var pal: Dictionary = PlayerRig.get_palette_for_peer(maxi(1, sender_id))
			world_map_ui.add_ping(Vector3(px, py, pz), sname, pal.get("cloth", Color(0.95, 0.72, 0.28, 1.0)) as Color, str(payload.get("label", "")))


func _on_inventory_close_requested() -> void:
	if _active_chest != null and is_instance_valid(_active_chest):
		_on_chest_close_requested(_active_chest)
	if inventory_ui != null:
		inventory_ui.close_panel()
	if crafting_ui != null:
		crafting_ui.close_panel()
	_sync_mouse_mode_for_modals()


func _on_chest_close_requested(chest: Variant) -> void:
	if chest is ChestContainer and is_instance_valid(chest as ChestContainer):
		var ch: ChestContainer = chest as ChestContainer
		var pid: int = player.peer_id if player != null else 1
		ch.close(pid)
		if survival_director != null:
			survival_director.sync_chest_to_world_state(ch, world_state)
	if _active_chest == chest:
		_active_chest = null


func _on_crafting_close_requested() -> void:
	if crafting_ui != null:
		crafting_ui.close_panel()
	_sync_mouse_mode_for_modals()


func _on_build_wheel_close_requested() -> void:
	if build_wheel_ui != null:
		build_wheel_ui.close_panel()
	_sync_mouse_mode_for_modals()


func _on_build_piece_selected(piece_id: String) -> void:
	if build_system != null:
		build_system.enter_build_mode(piece_id)
		_update_build_ghost()
	if build_wheel_ui != null:
		build_wheel_ui.close_panel()
	if audio_manager != null:
		audio_manager.play_ui_accept()
	_sync_input_and_combat_gates()
	_sync_mouse_mode_for_modals()


func _on_codex_close_requested() -> void:
	if progression_codex_ui != null:
		progression_codex_ui.close_panel()
	_sync_mouse_mode_for_modals()


func _on_ui_food_eaten(_item_id: String, _result: Dictionary) -> void:
	_sync_survival_to_player()
	if audio_manager != null:
		audio_manager.play_sfx_2d("eat_food")


func _on_ui_item_equipped(_slot_idx: int, item_id: String) -> void:
	if item_id.begins_with("glider_t") and item_id.length() >= 9:
		var t_num: int = int(item_id.substr(8, 1))
		if t_num >= 1 and t_num <= 3:
			set_player_glider(t_num, 1)
	sync_equipped_from_inventory()
	_sync_survival_to_player()
	if audio_manager != null:
		audio_manager.play_ui_click()


func _on_ui_item_crafted(_recipe_id: String, _output_id: String, _count: int) -> void:
	sync_equipped_from_inventory()
	_sync_survival_to_player()
	if audio_manager != null:
		audio_manager.play_recipe_unlock()


func _on_ui_item_upgraded(_item_id: String, _new_quality: int, _is_equipped: bool, _location: Variant) -> void:
	sync_equipped_from_inventory()
	_sync_survival_to_player()
	if audio_manager != null:
		audio_manager.play_recipe_unlock()


func _on_settings_changed(_cfg: Dictionary) -> void:
	if settings_menu != null:
		settings_menu.apply_to_audio()
		settings_menu.apply_to_environment(sub_env)
		settings_menu.apply_to_player(player)


func save_active_session() -> Dictionary:
	if save_manager == null:
		return {"ok": false, "error": "SaveManager unavailable"}
	var w_ok: bool = true
	if world_state != null and (net_manager == null or net_manager.is_host() or not net_manager.is_online()):
		world_state.world_name = _active_world_name
		var w_err: Error = save_manager.save_world(world_state)
		w_ok = (w_err == OK)
	var char_payload: Dictionary = {
		"name": _active_char_name,
		"dye_index": _active_dye_index,
		"inventory": inventory.to_dict() if inventory != null else {},
		"skills": passive_skills.to_dict() if passive_skills != null else {},
	}
	var c_err: Error = save_manager.save_character(char_payload)
	var ok: bool = w_ok and (c_err == OK)
	if pause_menu != null:
		pause_menu.set_status_message("World & Character saved!" if ok else "Save failed!", not ok)
	return {"ok": ok, "world_ok": w_ok, "char_ok": c_err == OK}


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
	if tier <= 0:
		player.glider_tier = 0
		player.glider_quality = 1
		if player.glider != null:
			player.glider.tier = 0
			player.glider.set_equipped(false)
			player.glider.is_gliding = false
		if player_rig != null and player_rig.has_method(&"set_glider_visual"):
			player_rig.set_glider_visual(0, false)
		return {}
	player.set_glider_tier(tier, quality)
	return apply_glider_stats_from_item_db(player.glider_tier, player.glider_quality)


func apply_glider_stats_from_item_db(tier: int, quality: int = 1) -> Dictionary:
	if player == null or player.glider == null or items_db == null or tier <= 0:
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
		player.current_hp = clampf(melee_combat.hp, 0.0, player.max_hp)
		player.current_stamina = clampf(melee_combat.stamina, 0.0, player.max_stamina)
		player.current_poise = clampf(melee_combat.poise, 0.0, player.max_poise)
		if passive_skills != null:
			passive_skills.add_xp("blocking", 10.0)
		if audio_manager != null:
			audio_manager.play_sfx_2d("parry_perfect")
			audio_manager.duck_impact(6.0, 0.18)
	elif bool(res.get("dodged", false)):
		player.current_stamina = clampf(melee_combat.stamina, 0.0, player.max_stamina)
		player.current_poise = clampf(melee_combat.poise, 0.0, player.max_poise)
		if audio_manager != null:
			audio_manager.play_sfx_2d("dodge")
	elif outcome == "blocked" or outcome == "guard_crushed":
		player.current_stamina = clampf(melee_combat.stamina, 0.0, player.max_stamina)
		player.current_poise = clampf(melee_combat.poise, 0.0, player.max_poise)
		melee_combat.hp = player.current_hp
		if passive_skills != null:
			passive_skills.add_xp("blocking", 4.0)
		if audio_manager != null:
			audio_manager.play_sfx_2d("guard_break" if outcome == "guard_crushed" else "block")
	else:
		melee_combat.hp = player.current_hp
		melee_combat.stamina = player.current_stamina
		melee_combat.poise = player.current_poise
		var applied: float = maxf(0.0, float(res.get("applied", 0.0)))
		if not player.is_dead and applied > 0.0:
			var max_missing: float = maxf(0.0, player.max_hp - player.current_hp)
			melee_combat.rally_pool = minf(max_missing, applied * MeleeCombat.RALLY_CONVERT_RATIO)
			if audio_manager != null:
				audio_manager.play_sfx_2d("hurt")
		elif player.is_dead:
			melee_combat.rally_pool = 0.0
			if audio_manager != null:
				audio_manager.play_sfx_2d("death")

	_last_rally_pool = melee_combat.rally_pool
	res["rally_pool"] = melee_combat.rally_pool
	return res


func _on_melee_hit_landed(target: Node, packet: Dictionary, result: Dictionary) -> void:
	if player == null or melee_combat == null:
		return
	var gained: float = melee_combat.hp - player.current_hp
	if gained > 0.001 and not player.is_dead:
		player.heal(gained)
	melee_combat.hp = player.current_hp
	_last_rally_pool = melee_combat.rally_pool

	if target == null or not is_instance_valid(target):
		return

	var hit_pos: Vector3 = packet.get("hit_pos", Vector3.ZERO) as Vector3
	if not hit_pos.is_finite():
		hit_pos = player.global_position + Vector3(0.0, 1.0, 0.0)

	var is_ore: bool = target is OreVein
	var is_tree_or_proxy: bool = (target is HarvestableTree) or (target.get("owner_gen") != null and target.get("node_id") != null)
	if is_ore or is_tree_or_proxy:
		if bool(result.get("blocked_tier", false)):
			var blocked_msg: String = str(result.get("message", "Tool tier too low!"))
			if game_hud != null:
				game_hud.show_callout("TOOL TIER TOO LOW", blocked_msg, Color(0.96, 0.56, 0.28, 1.0), 2.0)
			if audio_manager != null:
				audio_manager.play_sfx_3d("block", hit_pos, 0.0, 1.25)
			CombatVfxScript.spawn_hit_sparks(self, hit_pos, Color(0.56, 0.86, 1.0, 1.0), 6)
			return

		if bool(result.get("hit", false)):
			var dmg: float = float(result.get("damage", packet.get("amount", 0.0)))
			CombatVfxScript.spawn_gather_debris(self, hit_pos, "ore" if is_ore else "wood")
			if game_hud != null and dmg > 0.1:
				game_hud.spawn_damage_number(hit_pos, dmg, false, false)
			if audio_manager != null:
				if is_ore:
					var depleted_or_broken: bool = bool(result.get("depleted", false)) or int(result.get("stages_broken", 0)) > 0
					audio_manager.play_sfx_3d("ore_break" if depleted_or_broken else "mine_stone", hit_pos)
				else:
					audio_manager.play_sfx_3d("chop_wood", hit_pos)
			_wear_active_tool_durability(1.0)

			var stage_drops_v: Variant = result.get("drops", [])
			if stage_drops_v is Array and not (stage_drops_v as Array).is_empty():
				if is_ore:
					# Only spawn drops if OreVein did not already auto-spawn them!
					if target.get("auto_spawn_drops") == false and survival_director != null and world_drops_root != null:
						survival_director.spawn_drops_batch(
							world_drops_root,
							stage_drops_v as Array,
							hit_pos,
							Callable(self, "_on_world_drop_picked_up")
						)
					_award_skill_xp("mining", 6.0)
				else:
					_award_skill_xp("woodcutting", 6.0)
			elif is_ore:
				_award_skill_xp("mining", 2.0)
			else:
				_award_skill_xp("woodcutting", 2.0)
		return

	# Live monster / wildlife melee hit feedback & passive weapon XP
	if target is GiantMonsterBase or target.is_in_group(Contracts.GRP_GIANT):
		var is_wp: bool = bool(result.get("is_weakpoint", packet.get("weakpoint", false)))
		CombatVfxScript.spawn_hit_sparks(
			self,
			hit_pos,
			Color(1.0, 0.84, 0.30, 1.0) if is_wp else Color(1.0, 0.54, 0.28, 1.0),
			10 if is_wp else 7
		)
		if audio_manager != null:
			audio_manager.play_sfx_3d("hit_weakpoint" if is_wp else "hit_flesh", hit_pos)
		_wear_active_tool_durability(1.0)
		_award_skill_xp(SurvivalDirectorScript.resolve_combat_skill_for_weapon(melee_combat.weapon_attack_kind), 4.0)


func _on_bow_arrow_hit(target: Node, packet: Dictionary, is_weakpoint: bool) -> void:
	var hit_pos: Vector3 = packet.get("hit_pos", Vector3.ZERO) as Vector3
	if target != null and is_instance_valid(target) and (target is GiantMonsterBase or target.is_in_group(Contracts.GRP_GIANT)):
		CombatVfxScript.spawn_hit_sparks(
			self,
			hit_pos,
			Color(1.0, 0.86, 0.32, 1.0) if is_weakpoint else Color(0.76, 0.88, 1.0, 1.0),
			9 if is_weakpoint else 6
		)
		if audio_manager != null:
			audio_manager.play_sfx_3d("arrow_hit", hit_pos)
		_award_skill_xp("bows", 5.0)


# ---------------------------------------------------------------------------
# True zero-gear start, hotbar 1..8, equipment sync & consumables
# ---------------------------------------------------------------------------

func _is_starting_zero_gear() -> bool:
	if inventory == null:
		return true
	var has_any_item: bool = false
	for i: int in range(Inventory.BACKPACK_SLOTS):
		if not inventory.get_slot(i).is_empty():
			has_any_item = true
			break
	if has_any_item:
		return false
	for key: String in Inventory.EQUIP_KEYS:
		if not inventory.get_equipped(key).is_empty():
			return false
	return true


func _apply_zero_gear_start() -> void:
	_active_hotbar_item_id = ""
	_active_hotbar_slot_idx = -1
	_active_hunting_yield_mult = 1.0
	if player != null:
		player.glider_tier = 0
		player.glider_quality = 1
		if player.glider != null:
			player.glider.tier = 0
			player.glider.set_equipped(false)
			player.glider.is_gliding = false
		player.set_lantern_tier(0)
		player.equipped_weapon_id = ""
		player.equipped_shield_id = ""
		player.set("_weapon_damage_mult", 1.0)
	if player_rig != null:
		if player_rig.has_method(&"set_equipped_armor"):
			player_rig.call(&"set_equipped_armor", "", "", "")
		player_rig.set_equipped_weapon_visual("")
		player_rig.set_equipped_shield_visual("")
		player_rig.set_glider_visual(0, false)
		player_rig.set_hip_lantern(0)
	if melee_combat != null:
		melee_combat.set_equipped_weapon({})
		melee_combat.set_equipped_shield({})


func select_hotbar_slot(idx: int) -> Dictionary:
	if inventory == null:
		return {}
	var clamped: int = clampi(idx, 0, Inventory.HOTBAR_SLOTS - 1)
	if inventory.has_method(&"select_hotbar"):
		inventory.call(&"select_hotbar", clamped)
	else:
		inventory.active_hotbar_idx = clamped
		inventory.changed.emit()
	sync_equipped_from_inventory()
	var slot: Dictionary = inventory.get_hotbar_slot(clamped)
	var item_id: String = str(slot.get("item_id", ""))
	if item_id == "build_hammer" and game_hud != null and _build_hint_shown_for_slot != clamped:
		_build_hint_shown_for_slot = clamped
		game_hud.show_callout(
			"BUILD HAMMER",
			"[B] Open Build Wheel · LMB Place · R Rotate · RMB Dismantle",
			Color(0.96, 0.78, 0.34, 1.0),
			3.0
		)
	elif item_id != "build_hammer":
		_build_hint_shown_for_slot = -1
	return slot


func sync_equipped_from_inventory() -> void:
	if inventory == null or player == null:
		return

	# 1. Resolve held item: active hotbar slot takes priority for weapons/tools/bows/hammer.
	var hb_idx: int = clampi(inventory.active_hotbar_idx, 0, Inventory.HOTBAR_SLOTS - 1)
	var hb_slot: Dictionary = inventory.get_hotbar_slot(hb_idx)
	var hb_id: String = str(hb_slot.get("item_id", "")).strip_edges()
	var hb_q: int = maxi(1, int(hb_slot.get("quality", 1)))
	var hb_dur: float = float(hb_slot.get("durability", 100.0))
	var hb_def: Dictionary = items_db.get_item(hb_id) if (items_db != null and not hb_id.is_empty()) else {}
	var hb_cat: String = str(hb_def.get("category", "")).to_lower()
	_active_hotbar_item_id = hb_id
	_active_hotbar_slot_idx = hb_idx

	var weapon_id: String = ""
	var weapon_stats: Dictionary = {}
	var active_is_held_gear: bool = (hb_cat == "weapon" or hb_cat == "tool" or hb_cat == "bow" or hb_cat == "build_tool")

	if active_is_held_gear and not hb_id.is_empty() and hb_dur > 0.0:
		weapon_id = hb_id
		weapon_stats = items_db.get_item_stats(hb_id, hb_q) if items_db != null else hb_def
	else:
		var eq_w: Dictionary = inventory.get_equipped("weapon")
		if not eq_w.is_empty() and float(eq_w.get("durability", 0.0)) > 0.0:
			weapon_id = str(eq_w.get("item_id", "")).strip_edges()
			weapon_stats = inventory.get_equip_stats("weapon")

	_active_hunting_yield_mult = maxf(1.0, float(weapon_stats.get("hunting_yield_mult", 1.0)))

	if weapon_id.is_empty():
		player.equipped_weapon_id = ""
		player.set("_weapon_damage_mult", 1.0)
		if melee_combat != null:
			melee_combat.set_equipped_weapon({})
		if player_rig != null:
			player_rig.set_equipped_weapon_visual("")
	else:
		player.set_equipped_weapon(weapon_id, weapon_stats)
		if player_rig != null:
			player_rig.set_equipped_weapon_visual(weapon_id)
		var w_cat: String = str(weapon_stats.get("category", "")).to_lower()
		if w_cat == "bow" and bow_combat != null:
			bow_combat.bow_damage = maxf(1.0, float(weapon_stats.get("damage", BowCombat.DEFAULT_BOW_DAMAGE)))
			bow_combat.bow_poise = maxf(1.0, float(weapon_stats.get("poise", BowCombat.DEFAULT_BOW_POISE)))
			bow_combat.bow_draw_speed = clampf(float(weapon_stats.get("draw_speed", 1.0)), 0.5, 2.5)
			bow_combat.bow_stamina_cost = maxf(4.0, float(weapon_stats.get("stamina_cost", 14.0)))
			_sync_best_arrow_to_bow()

	# 2. Shield
	var eq_s: Dictionary = inventory.get_equipped("shield")
	var shield_id: String = str(eq_s.get("item_id", "")).strip_edges() if (not eq_s.is_empty() and float(eq_s.get("durability", 0.0)) > 0.0) else ""
	var shield_stats: Dictionary = inventory.get_equip_stats("shield") if not shield_id.is_empty() else {}
	if shield_id.is_empty():
		player.equipped_shield_id = ""
		if melee_combat != null:
			melee_combat.set_equipped_shield({})
		if player_rig != null:
			player_rig.set_equipped_shield_visual("")
	else:
		player.set_equipped_shield(shield_id, shield_stats)
		if player_rig != null:
			player_rig.set_equipped_shield_visual(shield_id)

	# 3. 3D Armor pieces
	var head_id: String = str(inventory.get_equipped("head").get("item_id", ""))
	var chest_id: String = str(inventory.get_equipped("chest").get("item_id", ""))
	var legs_id: String = str(inventory.get_equipped("legs").get("item_id", ""))
	if player_rig != null and player_rig.has_method(&"set_equipped_armor"):
		player_rig.call(&"set_equipped_armor", head_id, chest_id, legs_id)

	# 4. Glider tier
	var eq_g: Dictionary = inventory.get_equipped("glider")
	var g_id: String = str(eq_g.get("item_id", ""))
	var g_tier: int = _parse_tier_suffix(g_id, "glider_t")
	var g_q: int = maxi(1, int(eq_g.get("quality", 1)))
	set_player_glider(g_tier, g_q)

	# 5. Lantern tier
	var eq_l: Dictionary = inventory.get_equipped("lantern")
	var l_id: String = str(eq_l.get("item_id", ""))
	var l_tier: int = _parse_tier_suffix(l_id, "hip_lantern_t")
	player.set_lantern_tier(l_tier)
	if player_rig != null:
		player_rig.set_hip_lantern(l_tier)

	# 6. Armor rating, encumbrance, combat sync & melee gate
	player.armor_rating = inventory.get_total_armor()
	player.set_encumbrance(inventory.get_total_weight(), inventory.max_weight)
	sync_player_to_combat()
	_sync_input_and_combat_gates()
	if game_hud != null:
		_refresh_interact_prompt_ui()


func _parse_tier_suffix(item_id: String, prefix: String) -> int:
	if item_id.begins_with(prefix) and item_id.length() > prefix.length():
		var tail: String = item_id.substr(prefix.length(), 1)
		if tail.is_valid_int():
			return clampi(int(tail), 0, 3)
	return 0


func _is_hotbar_item_usable(item_id: String) -> bool:
	if item_id.is_empty() or items_db == null:
		return false
	var def: Dictionary = items_db.get_item(item_id)
	var cat: String = str(def.get("category", "")).to_lower()
	return cat == "food" or cat == "consumable"


func use_active_hotbar_item() -> Dictionary:
	if inventory == null or items_db == null:
		return {"ok": false, "reason": "not_ready"}
	var idx: int = clampi(inventory.active_hotbar_idx, 0, Inventory.HOTBAR_SLOTS - 1)
	var slot: Dictionary = inventory.get_hotbar_slot(idx)
	if slot.is_empty():
		return {"ok": false, "reason": "empty"}
	var item_id: String = str(slot.get("item_id", "")).strip_edges()
	var def: Dictionary = items_db.get_item(item_id)
	var cat: String = str(def.get("category", "")).to_lower()
	if cat == "food":
		var res: Dictionary = eat_food(item_id)
		if bool(res.get("ok", false)):
			inventory.remove_item(item_id, 1)
			if audio_manager != null:
				audio_manager.play_sfx_2d("eat_food")
			if game_hud != null:
				game_hud.show_callout("ATE %s" % str(def.get("name", item_id)).to_upper(), str(res.get("action", "nourished")).capitalize(), Color(0.56, 0.90, 0.46, 1.0), 1.6)
		elif game_hud != null:
			game_hud.show_callout("CANNOT EAT", str(res.get("reason", "stomach_full")).replace("_", " ").capitalize(), Color(0.96, 0.72, 0.30, 1.0), 1.6)
		return res
	if cat == "consumable":
		return use_consumable(item_id)
	return {"ok": false, "reason": "not_usable"}


func use_consumable(item_id: String) -> Dictionary:
	if inventory == null or items_db == null or survival_director == null:
		return {"ok": false, "reason": "not_ready"}
	if inventory.get_item_count(item_id) <= 0:
		return {"ok": false, "reason": "missing_item"}
	var def: Dictionary = items_db.get_item(item_id)
	if str(def.get("category", "")).to_lower() != "consumable":
		return {"ok": false, "reason": "not_consumable"}
	var res: Dictionary = survival_director.use_consumable(item_id, def, player)
	if bool(res.get("ok", false)):
		inventory.remove_item(item_id, 1)
		_sync_survival_to_player()
		_refresh_consumable_status_ui()
		if audio_manager != null:
			audio_manager.play_sfx_2d("eat_food")
		if game_hud != null:
			game_hud.show_callout(str(res.get("name", item_id)).to_upper(), str(res.get("summary", "")), Color(0.36, 0.90, 0.72, 1.0), 2.0)
	elif game_hud != null and str(res.get("reason", "")) == "cooldown":
		game_hud.show_callout("ON COOLDOWN", "%.0fs remaining" % ceilf(float(res.get("remaining_s", 1.0))), Color(0.96, 0.72, 0.30, 1.0), 1.4)
	return res


func _wear_active_tool_durability(amount: float) -> void:
	if inventory == null or amount <= 0.0:
		return
	if inventory.has_method(&"damage_durability"):
		inventory.call(&"damage_durability", amount)
		return
	var hb_idx: int = clampi(inventory.active_hotbar_idx, 0, Inventory.HOTBAR_SLOTS - 1)
	if hb_idx >= 0 and hb_idx < inventory.hotbar.size():
		var slot_idx: int = inventory.hotbar[hb_idx]
		if slot_idx >= 0 and slot_idx < inventory.slots.size():
			var s: Dictionary = inventory.slots[slot_idx]
			var item_id: String = str(s.get("item_id", ""))
			if not item_id.is_empty() and items_db != null:
				var cat: String = str(items_db.get_item(item_id).get("category", "")).to_lower()
				if cat == "weapon" or cat == "tool" or cat == "bow":
					var cur_d: float = float(s.get("durability", 100.0))
					var next_d: float = maxf(0.0, cur_d - amount)
					if not is_equal_approx(cur_d, next_d):
						s["durability"] = next_d
						inventory.changed.emit()
						if next_d <= 0.0:
							sync_equipped_from_inventory()
					return
	inventory.damage_equipped("weapon", amount)


func _award_skill_xp(skill_id: String, xp: float) -> void:
	if passive_skills == null or xp <= 0.0:
		return
	var mapped: String = skill_id
	if not PassiveSkills.is_valid_skill(mapped):
		if mapped == "woodcutting":
			mapped = "axes"
		elif mapped == "mining":
			mapped = "pickaxes"
	passive_skills.add_xp(mapped, xp)


func _sync_best_arrow_to_bow() -> void:
	if bow_combat == null or inventory == null or items_db == null:
		return
	for arrow_id: String in ["obsidian_arrow", "sunsteel_arrow", "aether_arrow", "chitin_arrow", "flint_arrow", "wood_arrow"]:
		if inventory.get_item_count(arrow_id) > 0:
			var ast: Dictionary = items_db.get_item_stats(arrow_id, 1)
			bow_combat.arrow_item_id = arrow_id
			bow_combat.arrow_damage = float(ast.get("damage", 0.0))
			bow_combat.arrow_poise = float(ast.get("poise", 0.0))
			bow_combat.arrow_velocity_mult = float(ast.get("velocity_mult", 1.0))
			bow_combat.arrow_tool_tier = int(ast.get("tool_tier", Contracts.ToolTier.HAND))
			return


func _consume_one_arrow() -> bool:
	if inventory == null:
		return false
	var preferred: String = bow_combat.arrow_item_id if bow_combat != null else "wood_arrow"
	if not preferred.is_empty() and inventory.get_item_count(preferred) > 0:
		return inventory.remove_item(preferred, 1) > 0
	for arrow_id: String in ["obsidian_arrow", "sunsteel_arrow", "aether_arrow", "chitin_arrow", "flint_arrow", "wood_arrow"]:
		if inventory.get_item_count(arrow_id) > 0:
			_sync_best_arrow_to_bow()
			return inventory.remove_item(arrow_id, 1) > 0
	return false


func _count_arrows() -> int:
	if inventory == null:
		return 0
	var total: int = 0
	for arrow_id: String in ["obsidian_arrow", "sunsteel_arrow", "aether_arrow", "chitin_arrow", "flint_arrow", "wood_arrow"]:
		total += inventory.get_item_count(arrow_id)
	return total


func _on_inventory_changed() -> void:
	if player != null:
		player.armor_rating = inventory.get_total_armor()
		player.set_encumbrance(inventory.get_total_weight(), inventory.max_weight)


func _on_inventory_equipment_changed(_equip_key: String) -> void:
	sync_equipped_from_inventory()


func _on_inventory_recipe_unlocked(recipe_id: String) -> void:
	if game_hud != null and game_hud.has_method(&"show_recipe_unlocked"):
		var display_name: String = recipe_id
		if recipes_db != null and recipes_db.has_method(&"get_recipe"):
			var rec: Dictionary = recipes_db.get_recipe(recipe_id)
			if not rec.is_empty():
				display_name = str(rec.get("name", recipe_id))
		game_hud.call(&"show_recipe_unlocked", display_name)
	if audio_manager != null:
		audio_manager.play_recipe_unlock()


# ---------------------------------------------------------------------------
# Foliage harvesting, WorldDrop pickups & Monster combat binding
# ---------------------------------------------------------------------------

func _on_foliage_node_harvested(node_id: String, drops: Array, world_pos: Vector3) -> void:
	if node_id == _active_forage_node_id and not _active_forage_node_id.is_empty():
		_active_forage_node_id = ""
		var leftover: Array[Dictionary] = []
		for entry_v: Variant in drops:
			if not (entry_v is Dictionary):
				continue
			var entry: Dictionary = entry_v as Dictionary
			var item_id: String = str(entry.get("item_id", "")).strip_edges()
			var cnt: int = int(entry.get("count", 1))
			if item_id.is_empty() or cnt <= 0:
				continue
			var rem: int = inventory.add_item(item_id, cnt, 1, 100.0) if inventory != null else cnt
			var added: int = cnt - rem
			if added > 0:
				_notify_item_pickup(item_id, added)
			if rem > 0:
				leftover.append({"item_id": item_id, "count": rem})
		if not leftover.is_empty() and survival_director != null and world_drops_root != null:
			survival_director.spawn_drops_batch(world_drops_root, leftover, world_pos, Callable(self, "_on_world_drop_picked_up"), 0.8)
		if audio_manager != null:
			audio_manager.play_sfx_3d("harvest", world_pos)
		_award_skill_xp("woodcutting", 4.0)
		return

	if survival_director != null and world_drops_root != null:
		survival_director.spawn_drops_batch(world_drops_root, drops, world_pos, Callable(self, "_on_world_drop_picked_up"))
	if audio_manager != null:
		audio_manager.play_sfx_3d("chop_wood", world_pos)
	_award_skill_xp("woodcutting", 8.0)


func _on_world_drop_picked_up(_drop_uid: String, item_id: String, count: int, quality: int, _peer_id: int) -> void:
	if inventory == null or count <= 0:
		return
	var leftover: int = inventory.add_item(item_id, count, maxi(1, quality), 100.0)
	var added: int = count - leftover
	if added > 0:
		if audio_manager != null:
			audio_manager.play_sfx_2d("pickup")
		_notify_item_pickup(item_id, added)
	if leftover > 0 and survival_director != null and world_drops_root != null and player != null:
		survival_director.spawn_drop(
			world_drops_root,
			item_id,
			leftover,
			player.global_position,
			maxi(1, quality),
			0,
			1,
			1.5,
			Callable(self, "_on_world_drop_picked_up")
		)


func _notify_item_pickup(item_id: String, count: int) -> void:
	if game_hud != null and game_hud.has_method(&"show_item_pickup"):
		game_hud.call(&"show_item_pickup", item_id, count)


func _on_tree_node_added(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is WorldDrop and survival_director != null:
		survival_director.bind_existing_drop(node, Callable(self, "_on_world_drop_picked_up"))
	elif node is GiantMonsterBase:
		bind_monster(node as GiantMonsterBase)


func _on_player_stats_changed(hp: float, _max_hp: float, _sta: float, _max_sta: float, _poise: float, _max_poise: float) -> void:
	if _last_observed_player_hp >= 0.0 and hp < _last_observed_player_hp - 0.001:
		_last_player_hp_drop_frame = Engine.get_physics_frames()
		_last_player_hp_drop_amount = _last_observed_player_hp - hp
	_last_observed_player_hp = hp
	_player_stats_stamp += 1


func _on_monster_spawned(monster: GiantMonsterBase, _coord: Vector2i) -> void:
	bind_monster(monster)


func _on_boss_spawned(boss: GiantMonsterBase, _boss_id: String) -> void:
	bind_monster(boss)
	if boss_bar_ui != null and boss != null:
		boss_bar_ui.bind_boss(boss)
	if audio_manager != null:
		audio_manager.play_boss_horn()


func bind_monster(monster: GiantMonsterBase) -> void:
	if monster == null or not is_instance_valid(monster):
		return
	var iid: int = monster.get_instance_id()
	if _bound_monsters.has(iid):
		return
	_bound_monsters[iid] = true
	var strike_cb := Callable(self, "_on_monster_attack_strike").bind(monster)
	if not monster.attack_strike.is_connected(strike_cb):
		monster.attack_strike.connect(strike_cb)
	if not monster.died.is_connected(_on_monster_died):
		monster.died.connect(_on_monster_died)


func _on_monster_attack_strike(
	origin: Vector3,
	radius: float,
	damage: float,
	poise_dmg: float,
	parryable: bool,
	monster: GiantMonsterBase
) -> void:
	if player == null or player.is_dead or not is_instance_valid(monster):
		return
	if origin.distance_to(player.global_position) > maxf(0.5, radius):
		return

	var knock: Vector3 = player.global_position - monster.get_world_pos()
	knock.y = 0.0
	if knock.length_squared() > 0.001:
		knock = knock.normalized()
	var pkt: Dictionary = Contracts.make_damage_packet(
		damage,
		poise_dmg,
		player.global_position + Vector3(0.0, 1.0, 0.0),
		knock,
		monster.get_instance_id()
	)
	pkt["attacker"] = monster
	pkt["parryable"] = parryable

	# Live monster/boss _on_attack_active() calls _apply_strike_to_targets synchronously right after
	# emitting attack_strike; defer to avoid double-applying damage while still syncing rally/SFX.
	if monster.state == "active":
		var pre_stamp: int = _player_stats_stamp
		var pre_hp: float = player.current_hp
		var pre_frame: int = Engine.get_physics_frames()
		call_deferred("_finalize_live_monster_strike", pkt, pre_stamp, pre_hp, pre_frame)
	else:
		apply_synced_player_damage(pkt)


func _finalize_live_monster_strike(pkt: Dictionary, pre_stamp: int, pre_hp: float, pre_frame: int) -> void:
	if player == null or not is_instance_valid(player):
		return
	var already_dropped_this_frame: bool = (_last_player_hp_drop_frame == pre_frame and _last_player_hp_drop_amount > 0.001)
	if _player_stats_stamp != pre_stamp or already_dropped_this_frame:
		var delta_hp: float = maxf(0.0, pre_hp - player.current_hp)
		if delta_hp <= 0.001 and already_dropped_this_frame:
			delta_hp = _last_player_hp_drop_amount
		if melee_combat != null:
			melee_combat.hp = player.current_hp
			melee_combat.stamina = player.current_stamina
			melee_combat.poise = player.current_poise
			if not player.is_dead and delta_hp > 0.001:
				var max_missing: float = maxf(0.0, player.max_hp - player.current_hp)
				melee_combat.rally_pool = maxf(melee_combat.rally_pool, minf(max_missing, delta_hp * MeleeCombat.RALLY_CONVERT_RATIO))
				if audio_manager != null:
					audio_manager.play_sfx_2d("hurt")
			elif player.is_dead:
				melee_combat.rally_pool = 0.0
				if audio_manager != null:
					audio_manager.play_sfx_2d("death")
			_last_rally_pool = melee_combat.rally_pool
		return
	if melee_combat != null and (melee_combat.is_in_iframes() or melee_combat.is_parry_active()):
		return
	apply_synced_player_damage(pkt)


func _on_monster_died(monster: GiantMonsterBase, loot_list: Array[Dictionary], pos: Vector3) -> void:
	if monster != null:
		_bound_monsters.erase(monster.get_instance_id())
	var yield_mult: float = _active_hunting_yield_mult
	if melee_combat != null and melee_combat.has_method(&"get_hunting_yield_mult"):
		yield_mult = maxf(yield_mult, float(melee_combat.call(&"get_hunting_yield_mult")))

	var scaled_loot: Array[Dictionary] = SurvivalDirectorScript.apply_hunting_yield_bonus(loot_list, yield_mult)
	if survival_director != null and world_drops_root != null and not scaled_loot.is_empty():
		survival_director.spawn_drops_batch(world_drops_root, scaled_loot, pos, Callable(self, "_on_world_drop_picked_up"))

	var skill_kind: String = SurvivalDirectorScript.resolve_combat_skill_for_weapon(melee_combat.weapon_attack_kind if melee_combat != null else "sword")
	_award_skill_xp(skill_kind, 40.0 if (monster != null and monster.is_boss) else 14.0)

	if audio_manager != null:
		audio_manager.play_sfx_3d("enemy_die", pos)

	if monster != null and monster.is_boss:
		var boss_key: String = SurvivalDirectorScript.resolve_boss_key(monster)
		if not boss_key.is_empty() and world_state != null:
			world_state.mark_boss_defeated(boss_key)
		if audio_manager != null:
			audio_manager.play_level_up()
		if game_hud != null:
			game_hud.show_callout(
				"%s SLAIN!" % monster.display_name.to_upper(),
				"New crafting tier & progression unlocked!",
				Color(1.0, 0.84, 0.34, 1.0),
				4.5
			)
		if boss_bar_ui != null and boss_bar_ui.get_bound_boss() == monster:
			boss_bar_ui.clear_boss()


# ---------------------------------------------------------------------------
# Contextual E interaction (WorldDrop, Forage, Stations, Gravestone, BossAltars)
# ---------------------------------------------------------------------------

func _on_player_interacted(target: Node) -> void:
	if target == null or not is_instance_valid(target) or player == null:
		return

	# 1. WorldDrop manual pickup
	if target is WorldDrop:
		var wd: WorldDrop = target as WorldDrop
		if survival_director != null:
			survival_director.bind_existing_drop(wd, Callable(self, "_on_world_drop_picked_up"))
		wd.try_pickup(player)
		return

	# 2. Gravestone full recovery
	if target is Gravestone:
		var gs: Gravestone = target as Gravestone
		var leftover: Array = gs.claim(inventory)
		if audio_manager != null:
			audio_manager.play_sfx_2d("pickup")
		if game_hud != null:
			game_hud.show_callout(
				"GRAVESTONE RECOVERED" if leftover.is_empty() else "PARTIAL RECOVERY",
				"All items restored!" if leftover.is_empty() else "%d stacks left (pack full)" % leftover.size(),
				Color(0.45, 0.88, 1.0, 1.0),
				2.4
			)
		if gs.is_empty():
			_last_gravestone_pos = null
		sync_equipped_from_inventory()
		return

	# 3. Standalone ChestContainer (e.g., POI sanctuary chests)
	if target is ChestContainer:
		_open_chest_ui(target as ChestContainer)
		return

	# 4. Forageable plant / proxy
	if target.get("is_forageable") == true and foliage_gen != null:
		var nid: String = str(target.get("node_id")) if target.get("node_id") != null else ""
		if not nid.is_empty():
			_active_forage_node_id = nid
			var res_f: Dictionary = foliage_gen.interact_at(nid, player)
			if not bool(res_f.get("ok", false)):
				_active_forage_node_id = ""
				if game_hud != null and not str(res_f.get("message", "")).is_empty():
					game_hud.show_callout("CANNOT FORAGE", str(res_f.get("message", "")), Color(0.96, 0.72, 0.30, 1.0), 1.8)
			return

	# 5. Relic Shrine (e.g., Pharaoh Relic pedestals in Gilded Crypt)
	if SurvivalDirectorScript.is_relic_shrine_node(target):
		var sres: Variant = target.call("interact", player) if target.has_method(&"interact") else {}
		if sres is Dictionary and bool((sres as Dictionary).get("ok", false)):
			var sd: Dictionary = sres as Dictionary
			var granted_item: String = str(sd.get("item_id", "pharaoh_relic"))
			var granted_cnt: int = int(sd.get("count", 1))
			if inventory != null:
				inventory.add_item(granted_item, granted_cnt, 1, 100.0)
				if sd.has("bonus_loot") and sd["bonus_loot"] is Array:
					for b_v: Variant in (sd["bonus_loot"] as Array):
						if b_v is Dictionary:
							inventory.add_item(str((b_v as Dictionary).get("item_id", "")), int((b_v as Dictionary).get("count", 1)), 1, 100.0)
			if audio_manager != null:
				audio_manager.play_recipe_unlock()
			if game_hud != null:
				game_hud.show_callout("RELIC CLAIMED", "+%d× %s" % [granted_cnt, SurvivalDirectorScript._pretty_id(granted_item)], Color(1.0, 0.84, 0.34, 1.0), 2.8)
		elif game_hud != null:
			game_hud.show_callout("EMPTY PEDESTAL", "Relic already claimed", Color(0.68, 0.74, 0.82, 1.0), 1.6)
		return

	# 6. Boss Altar (Hollows, Mycelial, Gilded)
	if SurvivalDirectorScript.is_boss_altar_node(target):
		_handle_boss_altar_interact(target)
		return

	# 7. Trophy Standing Stone (Hollows spawn circle)
	if target.name.begins_with("StandingStone_") and target.has_meta("boss_key") and poi_hollows != null:
		var bk: String = str(target.get_meta("boss_key"))
		if world_state != null and world_state.has_boss_key(bk):
			if poi_hollows.place_trophy(bk):
				if audio_manager != null:
					audio_manager.play_level_up()
				if game_hud != null:
					game_hud.show_callout("TROPHY MOUNTED", SurvivalDirectorScript._pretty_id(bk), Color(1.0, 0.84, 0.34, 1.0), 3.0)
		elif game_hud != null:
			game_hud.show_callout("UNCLAIMED STONE", "Defeat the region guardian first", Color(0.76, 0.82, 0.90, 1.0), 2.2)
		return

	# 8. BuildPiece stations & furniture
	if target is BuildPiece:
		_handle_build_piece_interact(target as BuildPiece)
		return


func _handle_build_piece_interact(piece: BuildPiece) -> void:
	if piece == null or survival_director == null:
		return
	match piece.piece_id:
		"workbench", "forge", "artisan_bench":
			toggle_inventory_and_crafting()
		"cooking_spit":
			var ck_res: Dictionary = survival_director.interact_cooking(piece, inventory, build_system, world_state)
			if game_hud != null:
				game_hud.show_callout(str(ck_res.get("title", "COOKING")), str(ck_res.get("message", "")), Color(0.98, 0.72, 0.32, 1.0), 2.2)
			if audio_manager != null and bool(ck_res.get("ok", false)):
				audio_manager.play_sfx_2d("pickup")
		"campfire":
			var has_raw: bool = false
			if inventory != null:
				for raw_id: String in ["raw_meat", "stag_meat", "raw_serpent_meat", "cave_shroom", "jade_cap", "rose_cap", "golden_lotus"]:
					if inventory.get_item_count(raw_id) > 0:
						has_raw = true
						break
			var ck: StationCooking = survival_director.get_or_create_cooking(piece)
			if has_raw or ck.get_occupied_count() > 0:
				var cf_res: Dictionary = survival_director.interact_cooking(piece, inventory, build_system, world_state)
				if game_hud != null:
					game_hud.show_callout("CAMPFIRE", str(cf_res.get("message", "")), Color(0.98, 0.72, 0.32, 1.0), 2.2)
			else:
				piece.interact(player)
		"kiln", "smelter", "blast_furnace":
			var sm_res: Dictionary = survival_director.interact_smelter(
				piece,
				inventory,
				world_state,
				world_drops_root,
				Callable(self, "_on_world_drop_picked_up")
			)
			if game_hud != null:
				game_hud.show_callout(str(sm_res.get("title", "FURNACE")), str(sm_res.get("message", "")), Color(0.96, 0.68, 0.28, 1.0), 2.4)
			if audio_manager != null and bool(sm_res.get("ok", false)):
				audio_manager.play_sfx_2d("pickup" if str(sm_res.get("action", "")) == "harvest" else "build_place")
		"bed":
			var bpos: Vector3 = piece.global_position if piece.is_inside_tree() else piece.position
			player.set_bed_spawn(bpos + Vector3(0.0, 0.6, 0.0))
			if audio_manager != null:
				audio_manager.play_ui_accept()
			if game_hud != null:
				game_hud.show_callout("RESPAWN SET", "Your bed is now bound as home", Color(0.38, 0.88, 0.78, 1.0), 2.2)
		"storage_chest":
			var ch: ChestContainer = survival_director.get_or_create_chest(piece, world_state)
			_open_chest_ui(ch)
		"waystone_portal":
			var wp_res: Dictionary = survival_director.interact_portal(piece, player, world_state, build_system)
			if bool(wp_res.get("ok", false)) and audio_manager != null:
				audio_manager.play_sfx_2d("portal_warp")
			if game_hud != null:
				game_hud.show_callout(
					str(wp_res.get("title", "WAYSTONE PORTAL")),
					str(wp_res.get("message", "")),
					Color(0.38, 0.90, 1.0, 1.0),
					2.4
				)
		_:
			piece.interact(player)


func _open_chest_ui(chest: ChestContainer) -> void:
	if chest == null or inventory_ui == null:
		return
	var pid: int = player.peer_id if player != null else 1
	if not chest.try_open(pid):
		if game_hud != null:
			game_hud.show_callout("CHEST LOCKED", "In use by another player", Color(0.96, 0.56, 0.28, 1.0), 1.8)
		return
	_close_all_modals()
	_active_chest = chest
	inventory_ui.bind_inventory(inventory, food_system, chest, false, pid)
	inventory_ui.open_panel()
	if audio_manager != null:
		audio_manager.play_ui_click()
	_sync_mouse_mode_for_modals()


func _handle_boss_altar_interact(altar: Node) -> void:
	if altar == null or monster_spawner == null or inventory == null:
		return
	var info: Dictionary = SurvivalDirectorScript.resolve_boss_spawn_info(altar)
	if info.is_empty():
		return
	var boss_id: String = str(info["boss_id"])
	var summon_item: String = str(info["summon_item"])
	var summon_count: int = int(info["summon_count"])
	var disp: String = str(info["display_name"])
	var script_path: String = str(info["script_path"])

	if not monster_spawner.get_active_bosses().is_empty():
		if game_hud != null:
			game_hud.show_callout("BOSS ALREADY ACTIVE", "Defeat the current guardian first", Color(0.96, 0.62, 0.28, 1.0), 2.2)
		return

	var owned: int = inventory.get_item_count(summon_item)
	if owned < summon_count:
		if game_hud != null:
			game_hud.show_callout(
				"OFFERING REQUIRED",
				"Need %d× %s (%d/%d)" % [summon_count, SurvivalDirectorScript._pretty_id(summon_item), owned, summon_count],
				Color(0.96, 0.72, 0.30, 1.0),
				2.6
			)
		return

	if script_path.is_empty() or not ResourceLoader.exists(script_path):
		return
	var res: Resource = ResourceLoader.load(script_path)
	if not (res is GDScript) or not (res as GDScript).can_instantiate():
		return

	inventory.remove_item(summon_item, summon_count)
	var altar_pos: Vector3 = (altar as Node3D).global_position if (altar is Node3D and altar.is_inside_tree()) else player.global_position
	var spawn_pos: Vector3 = altar_pos + Vector3(0.0, 0.2, -10.0)
	if world_gen != null:
		spawn_pos.y = world_gen.sample_height(spawn_pos.x, spawn_pos.z)

	var gd: GDScript = res as GDScript
	var factory: Callable = func(_p: Vector3) -> GiantMonsterBase:
		var inst: Object = gd.new()
		return inst as GiantMonsterBase

	var boss: GiantMonsterBase = monster_spawner.spawn_boss(boss_id, factory, spawn_pos, 1)
	if boss != null:
		bind_monster(boss)
		if boss_bar_ui != null:
			boss_bar_ui.bind_boss(boss)
		if audio_manager != null:
			audio_manager.play_boss_horn()
			audio_manager.play_sfx_3d("boss_roar", spawn_pos)
		if game_hud != null:
			game_hud.show_callout("%s AWAKENS!" % disp.to_upper(), "Stand ready!", Color(1.0, 0.42, 0.26, 1.0), 3.6)


# ---------------------------------------------------------------------------
# Live Build Mode placement / rotation / dismantle / melee suppression
# ---------------------------------------------------------------------------

func _update_build_ghost() -> void:
	if build_system == null or not build_system.is_in_build_mode() or player == null:
		return
	var origin: Vector3 = player.global_position + Vector3(0.0, 1.4, 0.0)
	var dir: Vector3 = Vector3(-sin(player.camera_yaw) * cos(player.camera_pitch), sin(player.camera_pitch), -cos(player.camera_yaw) * cos(player.camera_pitch)).normalized()
	if player.camera_3d != null and is_instance_valid(player.camera_3d):
		origin = player.camera_3d.global_position
		dir = -player.camera_3d.global_transform.basis.z.normalized()
	var defeated: Array = world_state.defeated_bosses if world_state != null else []
	build_system.update_ghost(origin, dir, player.global_position, inventory, defeated)


func _try_place_active_build_piece() -> Dictionary:
	if build_system == null or not build_system.is_in_build_mode() or player == null:
		return {"ok": false}
	var ghost_info: Dictionary = _get_ghost_snapshot()
	var piece_id: String = build_system.get_selected_piece_id()
	var defeated: Array = world_state.defeated_bosses if world_state != null else []
	var res: Dictionary = build_system.try_place_piece(
		piece_id,
		ghost_info.get("pos", player.global_position) as Vector3,
		float(ghost_info.get("yaw_deg", 0.0)),
		player.peer_id,
		inventory,
		defeated,
		world_state
	)
	if bool(res.get("ok", false)):
		if audio_manager != null:
			audio_manager.play_sfx_3d("build_place", ghost_info.get("pos", player.global_position) as Vector3)
	elif game_hud != null:
		game_hud.show_callout("CANNOT PLACE", str(res.get("reason", "blocked")).replace("_", " ").capitalize(), Color(0.96, 0.56, 0.28, 1.0), 1.6)
	return res


func _get_ghost_snapshot() -> Dictionary:
	if build_system == null or player == null:
		return {}
	var origin: Vector3 = player.global_position + Vector3(0.0, 1.4, 0.0)
	var dir: Vector3 = Vector3(-sin(player.camera_yaw) * cos(player.camera_pitch), sin(player.camera_pitch), -cos(player.camera_yaw) * cos(player.camera_pitch)).normalized()
	if player.camera_3d != null and is_instance_valid(player.camera_3d):
		origin = player.camera_3d.global_position
		dir = -player.camera_3d.global_transform.basis.z.normalized()
	var defeated: Array = world_state.defeated_bosses if world_state != null else []
	return build_system.update_ghost(origin, dir, player.global_position, inventory, defeated)


func _try_dismantle_aimed_build_piece() -> Dictionary:
	if build_system == null or player == null or not is_inside_tree():
		return {"ok": false}
	var target: BuildPiece = _find_aimed_build_piece()
	if target == null:
		return {"ok": false, "reason": "no_piece"}
	var pos: Vector3 = target.global_position
	var res: Dictionary = build_system.try_dismantle(target.piece_uid, inventory, world_state)
	if bool(res.get("ok", false)) and audio_manager != null:
		audio_manager.play_sfx_3d("build_dismantle", pos)
	return res


func _find_aimed_build_piece() -> BuildPiece:
	if player == null or not is_inside_tree():
		return null
	var w3d: World3D = get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return null
	var origin: Vector3 = player.global_position + Vector3(0.0, 1.4, 0.0)
	var dir: Vector3 = Vector3(-sin(player.camera_yaw) * cos(player.camera_pitch), sin(player.camera_pitch), -cos(player.camera_yaw) * cos(player.camera_pitch)).normalized()
	if player.camera_3d != null and is_instance_valid(player.camera_3d):
		origin = player.camera_3d.global_position
		dir = -player.camera_3d.global_transform.basis.z.normalized()
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 16.0, 1 | 2 | 4, [player.get_rid()])
	var hit: Dictionary = w3d.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var cur: Node = hit.get("collider", null) as Node
	while cur != null:
		if cur is BuildPiece:
			return cur as BuildPiece
		cur = cur.get_parent()
	return null


func _on_build_piece_removed(piece_uid: String, _refund_items: Array) -> void:
	if survival_director != null:
		survival_director.remove_station(piece_uid)


func _on_build_mode_changed(_active: bool, _piece_id: String) -> void:
	_sync_input_and_combat_gates()


func _sync_input_and_combat_gates() -> void:
	var modal_open: bool = _has_any_modal_open()
	var in_build: bool = build_system != null and build_system.is_in_build_mode()
	var hammer_in_hand: bool = _active_hotbar_item_id == "build_hammer"
	if player != null:
		player.input_enabled = not modal_open
	if melee_combat != null:
		var suppress_melee: bool = modal_open or in_build or hammer_in_hand
		melee_combat.auto_physics_process = _base_melee_auto_process and not suppress_melee


func _refresh_interact_prompt_ui() -> void:
	if game_hud == null or player == null or survival_director == null or not is_inside_tree():
		return
	var target: Node = survival_director.find_interact_target(player, get_tree())
	var desc: Dictionary = survival_director.describe_interact_target(target, _active_hotbar_item_id)
	var ptxt: String = str(desc.get("prompt", ""))
	var pkey: String = str(desc.get("key", "E"))
	if ptxt == _last_prompt_text and pkey == _last_prompt_key:
		return
	_last_prompt_text = ptxt
	_last_prompt_key = pkey
	if ptxt.is_empty():
		game_hud.clear_interact_prompt()
	else:
		game_hud.set_interact_prompt(ptxt, pkey)


func _refresh_consumable_status_ui() -> void:
	if game_hud == null or survival_director == null:
		return
	var buffs: Dictionary = survival_director.get_active_buff_entries()
	for bk: String in ["stamina_tonic", "spore_resist", "cold_resist", "heat_resist"]:
		if buffs.has(bk):
			var info: Dictionary = buffs[bk] as Dictionary
			game_hud.set_status_active(bk, str(info.get("label", bk)), info.get("color", Color.WHITE) as Color, true)
		else:
			game_hud.set_status_active(bk, "", Color.WHITE, false)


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
	if survival_director != null:
		survival_director.tick_consumables(delta, player)
		survival_director.tick_stations(delta, build_system, world_state)
		if is_inside_tree() and get_tree() != null and player != null:
			survival_director.tick_world_drops(delta, get_tree(), player, Callable(self, "_on_world_drop_picked_up"))
	if player != null:
		if player.glider != null and player.glider.is_gliding:
			_glider_xp_accum_s += delta
			if _glider_xp_accum_s >= 2.0:
				_glider_xp_accum_s = 0.0
				_award_skill_xp("gliding", 2.0)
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
		var food_sta_mult: float = survival_director.get_stamina_regen_mult() if survival_director != null else 1.0
		if rested_comfort != null:
			hp_regen *= rested_comfort.get_hp_regen_mult()
			sta_mult = rested_comfort.get_stamina_regen_mult()
		player.set_food_buffs(
			food_system.get_bonus_hp(),
			food_system.get_bonus_stamina(),
			hp_regen,
			food_sta_mult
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
	_last_gravestone_pos = pos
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
