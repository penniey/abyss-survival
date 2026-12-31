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


func _ready() -> void:
	ensure_initialized()


func _exit_tree() -> void:
	_unbind_ui_and_net_signals()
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
	_ui_accum_s += delta
	if _ui_accum_s >= UI_SYNC_INTERVAL_S:
		_ui_accum_s = 0.0
		_sync_ui_and_audio()
	elif audio_manager != null and player != null:
		_update_glide_wind_audio()


func _unhandled_input(event: InputEvent) -> void:
	if not _initialized or not (event is InputEventKey):
		return
	var ke: InputEventKey = event as InputEventKey
	if not ke.pressed or ke.echo:
		return

	# Ignore gameplay hotkeys while typing in any LineEdit/TextEdit (e.g. map pin labels).
	var vp: Viewport = get_viewport()
	if vp != null:
		var focus_owner: Control = vp.gui_get_focus_owner()
		if focus_owner is LineEdit or focus_owner is TextEdit:
			if ke.physical_keycode == KEY_ESCAPE or ke.keycode == KEY_ESCAPE:
				focus_owner.release_focus()
				vp.set_input_as_handled()
			return

	var is_esc: bool = ke.is_action_pressed("pause") or ke.physical_keycode == KEY_ESCAPE or ke.keycode == KEY_ESCAPE
	if is_esc:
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

	# Attempt loading existing saved world/character when launched from TitleMenu
	_apply_session_saves_if_present()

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
		if not _active_char_name.is_empty():
			player.player_name = _active_char_name
		if player_rig != null:
			player_rig.ensure_built()
			_apply_player_dye_from_session()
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
	if inventory_ui != null:
		inventory_ui.close_panel()
	if crafting_ui != null:
		crafting_ui.close_panel()
	_sync_mouse_mode_for_modals()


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
	if build_wheel_ui != null:
		build_wheel_ui.close_panel()
	if audio_manager != null:
		audio_manager.play_ui_accept()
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
	_sync_survival_to_player()
	if audio_manager != null:
		audio_manager.play_ui_click()


func _on_ui_item_crafted(_recipe_id: String, _output_id: String, _count: int) -> void:
	_sync_survival_to_player()
	if audio_manager != null:
		audio_manager.play_recipe_unlock()


func _on_ui_item_upgraded(_item_id: String, _new_quality: int, _is_equipped: bool, _location: Variant) -> void:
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
		player.current_hp = clampf(melee_combat.hp, 0.0, player.max_hp)
		player.current_stamina = clampf(melee_combat.stamina, 0.0, player.max_stamina)
		player.current_poise = clampf(melee_combat.poise, 0.0, player.max_poise)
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
