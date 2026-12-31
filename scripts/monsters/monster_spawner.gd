class_name MonsterSpawner
extends Node3D

## Deterministic biome-aware chunk spawner for Abyssal Vale giants & bosses.
## Connects to WorldGen and an optional ChunkStreamer, enforces MAX_ACTIVE_GIANTS,
## safely despawns far wilderness mobs, and never despawns active bosses.

const _GiantMonsterBase := preload("res://scripts/monsters/giant_monster_base.gd")

signal monster_spawned(monster: _GiantMonsterBase, coord: Vector2i)
signal monster_despawned(monster_id: String, entity_uid: String, coord: Vector2i)
signal boss_spawned(boss: _GiantMonsterBase, boss_id: String)

const MAX_ACTIVE_GIANTS: int = 18
const DEFAULT_DESPAWN_RADIUS_M: float = 290.0
const CHUNK_SIZE_M: float = Contracts.CHUNK_SIZE_M
const MIN_SPAWN_CLEAR_START_M: float = 38.0
const MIN_SPAWN_CLEAR_ALTAR_M: float = 42.0
const MAX_TERRAIN_SLOPE: float = 0.55
const WATER_CLEARANCE_M: float = 0.4
const CANDIDATE_TRIES: int = 12

@export var max_active_giants: int = MAX_ACTIVE_GIANTS
@export var despawn_radius_m: float = DEFAULT_DESPAWN_RADIUS_M
@export var max_spawns_per_chunk: int = 2
@export var player_count: int = 1
@export var base_seed: int = 42069

var _world_gen: WorldGen = null
var _chunk_streamer: Node = null
var _biome_tables: Dictionary = {} # biome_id: int -> Array[Dictionary]
var _active_monsters: Array[_GiantMonsterBase] = []
var _monsters_by_chunk: Dictionary = {} # Vector2i -> Array[_GiantMonsterBase]
var _spawned_chunks: Dictionary = {} # Vector2i -> bool
var _next_boss_seq: int = 1


func setup(world_gen: WorldGen, chunk_streamer: Node = null, p_player_count: int = 1) -> void:
	_world_gen = world_gen
	if _world_gen != null:
		base_seed = _world_gen.get_seed()
	set_player_count(p_player_count)
	if chunk_streamer != null:
		connect_chunk_streamer(chunk_streamer)


func connect_chunk_streamer(chunk_streamer: Node) -> void:
	_disconnect_chunk_streamer()
	_chunk_streamer = chunk_streamer
	if _chunk_streamer == null:
		return
	if _chunk_streamer.has_signal("chunk_loaded"):
		if not _chunk_streamer.is_connected("chunk_loaded", Callable(self, "_on_streamer_chunk_loaded")):
			_chunk_streamer.connect("chunk_loaded", Callable(self, "_on_streamer_chunk_loaded"))
	if _chunk_streamer.has_signal("chunk_unloaded"):
		if not _chunk_streamer.is_connected("chunk_unloaded", Callable(self, "on_chunk_unloaded")):
			_chunk_streamer.connect("chunk_unloaded", Callable(self, "on_chunk_unloaded"))


func _exit_tree() -> void:
	_disconnect_chunk_streamer()


func set_player_count(count: int) -> void:
	player_count = clampi(count, 1, Contracts.MAX_PLAYERS)


func rescale_active_monsters(count: int) -> void:
	set_player_count(count)
	for monster in get_active_monsters():
		monster.apply_coop_scaling(player_count)


## Registers biome spawn entries:
## [{"monster_id": String, "factory": Callable, "weight": float, "min_count": int, "max_count": int}]
func register_biome_table(biome_id: int, entries: Array[Dictionary]) -> void:
	var clean: Array[Dictionary] = []
	for entry in entries:
		var m_id: String = str(entry.get("monster_id", ""))
		var factory_var: Variant = entry.get("factory", null)
		if m_id.is_empty() or not (factory_var is Callable):
			continue
		var factory: Callable = factory_var as Callable
		if not factory.is_valid():
			continue
		var weight: float = maxf(0.0, float(entry.get("weight", 1.0)))
		if weight <= 0.0:
			continue
		var min_c: int = maxi(1, int(entry.get("min_count", 1)))
		var max_c: int = maxi(min_c, int(entry.get("max_count", min_c)))
		clean.append({
			"monster_id": m_id,
			"factory": factory,
			"weight": weight,
			"min_count": min_c,
			"max_count": max_c,
		})
	_biome_tables[biome_id] = clean


func get_biome_table(biome_id: int) -> Array[Dictionary]:
	if not _biome_tables.has(biome_id):
		return []
	var src: Array[Dictionary] = _biome_tables[biome_id] as Array[Dictionary]
	var out: Array[Dictionary] = []
	for entry in src:
		out.append(entry.duplicate(false))
	return out


func on_chunk_loaded(coord: Vector2i, biome: int = -1) -> Array[_GiantMonsterBase]:
	var spawned: Array[_GiantMonsterBase] = []
	_prune_invalid()

	if _spawned_chunks.has(coord):
		return spawned

	var active_now: int = _active_monsters.size()
	if active_now >= max_active_giants:
		return spawned

	var center_x: float = float(coord.x) * CHUNK_SIZE_M
	var center_z: float = float(coord.y) * CHUNK_SIZE_M
	var biome_id: int = biome
	if biome_id < 0:
		if _world_gen != null:
			biome_id = _world_gen.sample_biome(center_x, center_z)
		else:
			biome_id = Contracts.BiomeId.HOLLOWS

	if not _biome_tables.has(biome_id):
		return spawned
	var table: Array[Dictionary] = _biome_tables[biome_id] as Array[Dictionary]
	if table.is_empty():
		return spawned

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _hash_chunk_seed(base_seed, coord)

	var picked: Dictionary = _pick_weighted_entry(table, rng)
	if picked.is_empty():
		return spawned

	var m_id: String = str(picked["monster_id"])
	var factory: Callable = picked["factory"] as Callable
	var min_c: int = int(picked["min_count"])
	var max_c: int = int(picked["max_count"])
	var want_count: int = rng.randi_range(min_c, max_c)
	var cap_left: int = maxi(0, max_active_giants - active_now)
	var spawn_count: int = mini(want_count, mini(maxi(1, max_spawns_per_chunk), cap_left))
	if spawn_count <= 0:
		return spawned

	var chunk_list: Array[_GiantMonsterBase] = []
	for i in range(spawn_count):
		var spawn_pos: Vector3 = _find_spawn_position(coord, center_x, center_z, rng)
		var monster: _GiantMonsterBase = _invoke_factory(factory, spawn_pos)
		if monster == null:
			continue
		if monster.monster_id.is_empty() or monster.monster_id == "giant_monster":
			monster.monster_id = m_id
		monster.biome_id = biome_id
		monster.spawn_chunk = coord
		monster.has_spawn_chunk = true
		monster.entity_uid = "c_%d_%d_%s_%d" % [coord.x, coord.y, m_id, i]
		var factory_pos: Vector3 = monster.get_world_pos()
		var final_pos: Vector3 = spawn_pos
		if monster.is_flying and factory_pos.y > spawn_pos.y + 0.5:
			final_pos.y = factory_pos.y
		monster.set_world_pos(final_pos)
		monster.set_home_pos(final_pos)
		monster.set_world_gen(_world_gen)
		monster.apply_coop_scaling(player_count)
		_track_monster(monster)
		chunk_list.append(monster)
		spawned.append(monster)
		monster_spawned.emit(monster, coord)

	if not chunk_list.is_empty():
		_monsters_by_chunk[coord] = chunk_list
		_spawned_chunks[coord] = true
	return spawned


func on_chunk_unloaded(coord: Vector2i) -> int:
	_spawned_chunks.erase(coord)
	if not _monsters_by_chunk.has(coord):
		return 0
	var list: Array[_GiantMonsterBase] = _monsters_by_chunk[coord] as Array[_GiantMonsterBase]
	var kept_bosses: Array[_GiantMonsterBase] = []
	var removed: int = 0
	for monster in list:
		if monster == null or not is_instance_valid(monster):
			continue
		if monster.is_boss:
			kept_bosses.append(monster)
			continue
		var m_id: String = monster.monster_id
		var uid: String = monster.entity_uid
		_remove_and_free(monster)
		removed += 1
		monster_despawned.emit(m_id, uid, coord)

	if kept_bosses.is_empty():
		_monsters_by_chunk.erase(coord)
	else:
		_monsters_by_chunk[coord] = kept_bosses
	return removed


func despawn_far_monsters(peer_positions: Array[Vector3], max_dist_m: float = -1.0) -> int:
	_prune_invalid()
	if peer_positions.is_empty():
		return 0
	var radius: float = max_dist_m if max_dist_m > 0.0 else despawn_radius_m
	var radius_sq: float = radius * radius
	var to_remove: Array[_GiantMonsterBase] = []

	for monster in _active_monsters:
		if monster.is_boss:
			continue
		var mpos: Vector3 = monster.get_world_pos()
		var nearest_sq: float = INF
		for p in peer_positions:
			if not p.is_finite():
				continue
			var d_sq: float = mpos.distance_squared_to(p)
			if d_sq < nearest_sq:
				nearest_sq = d_sq
		if nearest_sq > radius_sq:
			to_remove.append(monster)

	var removed: int = 0
	for monster in to_remove:
		var coord: Vector2i = monster.spawn_chunk
		var had_chunk: bool = monster.has_spawn_chunk
		var m_id: String = monster.monster_id
		var uid: String = monster.entity_uid
		if had_chunk:
			_erase_from_chunk_list(coord, monster)
		_remove_and_free(monster)
		removed += 1
		monster_despawned.emit(m_id, uid, coord)
	return removed


func spawn_boss(
	boss_id: String,
	factory: Callable,
	pos: Vector3,
	p_player_count: int = 1
) -> _GiantMonsterBase:
	if not factory.is_valid():
		return null
	var boss: _GiantMonsterBase = _invoke_factory(factory, pos)
	if boss == null:
		return null
	if boss.monster_id.is_empty() or boss.monster_id == "giant_monster":
		boss.monster_id = boss_id
	boss.set_is_boss(true)
	boss.entity_uid = "boss_%s_%d" % [boss_id, _next_boss_seq]
	_next_boss_seq += 1
	boss.set_world_pos(pos)
	boss.set_home_pos(pos)
	boss.set_world_gen(_world_gen)
	boss.apply_coop_scaling(p_player_count)
	_track_monster(boss)
	boss_spawned.emit(boss, boss_id)
	return boss


func get_active_monsters() -> Array[_GiantMonsterBase]:
	_prune_invalid()
	var out: Array[_GiantMonsterBase] = []
	for m in _active_monsters:
		out.append(m)
	return out


func get_active_count() -> int:
	_prune_invalid()
	return _active_monsters.size()


func get_active_bosses() -> Array[_GiantMonsterBase]:
	_prune_invalid()
	var out: Array[_GiantMonsterBase] = []
	for m in _active_monsters:
		if m.is_boss:
			out.append(m)
	return out


func clear_all(include_bosses: bool = true) -> void:
	var copy: Array[_GiantMonsterBase] = _active_monsters.duplicate()
	for monster in copy:
		if monster == null or not is_instance_valid(monster):
			continue
		if monster.is_boss and not include_bosses:
			continue
		_remove_and_free(monster)
	if include_bosses:
		_monsters_by_chunk.clear()
		_spawned_chunks.clear()
	else:
		_prune_invalid()


# ---------------------------------------------------------------------------
# Internal Helpers
# ---------------------------------------------------------------------------

func _on_streamer_chunk_loaded(coord: Vector2i, _chunk: Node, is_near: bool) -> void:
	if not is_near:
		return
	on_chunk_loaded(coord, -1)


func _disconnect_chunk_streamer() -> void:
	if _chunk_streamer == null or not is_instance_valid(_chunk_streamer):
		_chunk_streamer = null
		return
	if _chunk_streamer.is_connected("chunk_loaded", Callable(self, "_on_streamer_chunk_loaded")):
		_chunk_streamer.disconnect("chunk_loaded", Callable(self, "_on_streamer_chunk_loaded"))
	if _chunk_streamer.is_connected("chunk_unloaded", Callable(self, "on_chunk_unloaded")):
		_chunk_streamer.disconnect("chunk_unloaded", Callable(self, "on_chunk_unloaded"))
	_chunk_streamer = null


func _track_monster(monster: _GiantMonsterBase) -> void:
	if not _active_monsters.has(monster):
		_active_monsters.append(monster)
	if not monster.died.is_connected(_on_monster_died):
		monster.died.connect(_on_monster_died, CONNECT_ONE_SHOT)
	if monster.get_parent() == null:
		add_child(monster)


func _on_monster_died(monster: _GiantMonsterBase, _loot_list: Array[Dictionary], _pos: Vector3) -> void:
	_active_monsters.erase(monster)
	if monster != null and monster.has_spawn_chunk:
		_erase_from_chunk_list(monster.spawn_chunk, monster)


func _remove_and_free(monster: _GiantMonsterBase) -> void:
	_active_monsters.erase(monster)
	if monster == null or not is_instance_valid(monster):
		return
	if monster.get_parent() != null:
		monster.get_parent().remove_child(monster)
	if is_inside_tree():
		monster.queue_free()
	else:
		monster.free()


func _erase_from_chunk_list(coord: Vector2i, monster: _GiantMonsterBase) -> void:
	if not _monsters_by_chunk.has(coord):
		return
	var list: Array[_GiantMonsterBase] = _monsters_by_chunk[coord] as Array[_GiantMonsterBase]
	list.erase(monster)
	if list.is_empty():
		_monsters_by_chunk.erase(coord)
		_spawned_chunks.erase(coord)


func _prune_invalid() -> void:
	var kept: Array[_GiantMonsterBase] = []
	for m in _active_monsters:
		if m != null and is_instance_valid(m) and not m.is_dead:
			kept.append(m)
	_active_monsters = kept

	var empty_coords: Array[Vector2i] = []
	for key in _monsters_by_chunk.keys():
		var coord: Vector2i = key as Vector2i
		var list: Array[_GiantMonsterBase] = _monsters_by_chunk[coord] as Array[_GiantMonsterBase]
		var kept_chunk: Array[_GiantMonsterBase] = []
		for m in list:
			if m != null and is_instance_valid(m) and not m.is_dead:
				kept_chunk.append(m)
		if kept_chunk.is_empty():
			empty_coords.append(coord)
		else:
			_monsters_by_chunk[coord] = kept_chunk
	for c in empty_coords:
		_monsters_by_chunk.erase(c)


func _find_spawn_position(
	_coord: Vector2i,
	center_x: float,
	center_z: float,
	rng: RandomNumberGenerator
) -> Vector3:
	var half_span: float = CHUNK_SIZE_M * 0.42
	if _world_gen == null:
		var ox: float = rng.randf_range(-half_span, half_span)
		var oz: float = rng.randf_range(-half_span, half_span)
		return Vector3(center_x + ox, 0.0, center_z + oz)

	var spawn_center: Vector3 = _world_gen.get_spawn_pos()
	var fallback: Vector3 = Vector3(center_x, _world_gen.sample_height(center_x, center_z), center_z)

	for _attempt in range(CANDIDATE_TRIES):
		var x: float = center_x + rng.randf_range(-half_span, half_span)
		var z: float = center_z + rng.randf_range(-half_span, half_span)
		if Vector2(x - spawn_center.x, z - spawn_center.z).length() < MIN_SPAWN_CLEAR_START_M:
			continue
		var near_altar: bool = false
		for b in range(3):
			var altar: Vector3 = _world_gen.get_boss_altar_pos(b)
			if Vector2(x - altar.x, z - altar.z).length() < MIN_SPAWN_CLEAR_ALTAR_M:
				near_altar = true
				break
		if near_altar:
			continue
		if _world_gen.sample_slope(x, z) > MAX_TERRAIN_SLOPE:
			continue
		var y: float = _world_gen.sample_height(x, z)
		if _world_gen.is_water(x, z) or (_world_gen.sample_biome(x, z) == Contracts.BiomeId.MYCELIAL and y < WorldGen.WATER_LEVEL_MYCELIAL + WATER_CLEARANCE_M):
			continue
		return Vector3(x, y, z)

	return fallback


static func _invoke_factory(factory: Callable, pos: Vector3) -> _GiantMonsterBase:
	var raw: Variant = null
	if factory.get_argument_count() == 0:
		raw = factory.call()
	else:
		raw = factory.call(pos)
	if raw is _GiantMonsterBase:
		return raw as _GiantMonsterBase
	if raw is Node:
		(raw as Node).free()
	return null


static func _pick_weighted_entry(table: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var total_w: float = 0.0
	for entry in table:
		total_w += float(entry["weight"])
	if total_w <= 0.0:
		return {}
	var roll: float = rng.randf() * total_w
	var acc: float = 0.0
	for entry in table:
		acc += float(entry["weight"])
		if roll <= acc:
			return entry
	return table[table.size() - 1]


static func _hash_chunk_seed(world_seed: int, coord: Vector2i) -> int:
	var h: int = world_seed * 374761393
	h = h ^ (coord.x * 668265263)
	h = h ^ (coord.y * 2147483647)
	return absi(h) + 1
