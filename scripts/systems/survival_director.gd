class_name SurvivalDirector
extends RefCounted

## Orchestrates live gameplay systems attached to Main:
##   - WorldDrop spawning, signal binding, scatter, and headless-safe proximity pickup
##   - BuildPiece runtime station logic (kiln, smelter, blast_furnace, cooking_spit,
##     campfire, storage_chest, waystone_portal) without duplicate visuals or lights
##   - Active consumable/potion buffs (HoT, stamina regen, biome resists) & cooldowns
##   - Contextual interact target raycast + prompt formatting fallback
##   - Boss altar resolution, progression keys, and Knife hunting yield bonus

const WorldDropScript := preload("res://scripts/systems/world_drop.gd")
const ChestContainerScript := preload("res://scripts/systems/chest_container.gd")
const StationSmelterScript := preload("res://scripts/building/station_smelter.gd")
const StationCookingScript := preload("res://scripts/building/station_cooking.gd")
const WaystonePortalScript := preload("res://scripts/building/waystone_portal.gd")

const BOSS_SCRIPT_PATHS: Dictionary = {
	"aether_colossus": "res://scripts/monsters/boss_aether_colossus.gd",
	"mycelia_sovereign": "res://scripts/monsters/boss_mycelia_sovereign.gd",
	"khafre": "res://scripts/monsters/boss_khafre.gd",
}

const BOSS_KEY_BY_ID: Dictionary = {
	"aether_colossus": "colossus_heartstone",
	"mycelia_sovereign": "sovereign_resin_core",
	"khafre": "crown_of_khafre",
}

const BOSS_DISPLAY_NAMES: Dictionary = {
	"aether_colossus": "Aether Colossus",
	"mycelia_sovereign": "Mycelia Sovereign",
	"khafre": "Khafre, Sunless Sovereign",
}

const BOSS_SUMMON_DEFAULTS: Dictionary = {
	"aether_colossus": {"item": "aether_shard", "count": 3},
	"mycelia_sovereign": {"item": "spore_crown", "count": 3},
	"khafre": {"item": "pharaoh_relic", "count": 3},
}

const HUNTING_BONUS_ITEMS: Dictionary = {
	"boar_hide": true,
	"stag_hide": true,
	"fine_leather": true,
	"raw_meat": true,
	"stag_meat": true,
	"raw_serpent_meat": true,
}

const MAX_STATION_OUTPUT_BUFFER: int = 50
const DEFAULT_PORTAL_TAG: String = "waystone"
const SMELTER_LOAD_BATCH: int = 10

# Runtime station caches keyed by piece_uid (headless logic instances; BuildPiece owns visuals).
var _smelters: Dictionary = {}        # uid -> StationSmelter
var _smelter_outputs: Dictionary = {} # uid -> Dictionary (item_id -> count)
var _cookers: Dictionary = {}         # uid -> StationCooking
var _chests: Dictionary = {}          # uid -> ChestContainer
var _portals: Dictionary = {}         # uid -> WaystonePortal
var _owned_nodes: Array[Node] = []

# Consumable buffs & cooldowns
var _consumable_cooldowns: Dictionary = {} # item_id -> seconds left
var _active_hots: Array[Dictionary] = []   # {item_id, rate_per_s, remaining_s}
var _active_buffs: Dictionary = {}         # buff_key -> {item_id, value, remaining_s, label, color}

var _drop_seq: int = 0


func cleanup() -> void:
	for n: Node in _owned_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_owned_nodes.clear()
	_smelters.clear()
	_smelter_outputs.clear()
	_cookers.clear()
	_chests.clear()
	_portals.clear()


func remove_station(piece_uid: String) -> void:
	for dict: Dictionary in [_smelters, _cookers, _chests, _portals]:
		if dict.has(piece_uid):
			var n: Node = dict[piece_uid] as Node
			dict.erase(piece_uid)
			if n != null and is_instance_valid(n):
				_owned_nodes.erase(n)
				if n.get_parent() != null:
					n.get_parent().remove_child(n)
				n.free()
	_smelter_outputs.erase(piece_uid)


# ---------------------------------------------------------------------------
# WorldDrop spawning, signal binding & headless-safe proximity ticking
# ---------------------------------------------------------------------------

func spawn_drop(
	parent: Node3D,
	item_id: String,
	count: int,
	origin: Vector3,
	quality: int = 1,
	scatter_index: int = 0,
	scatter_total: int = 1,
	magnet_delay: float = 0.35,
	on_pickup: Callable = Callable()
) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	var clean_id: String = item_id.strip_edges()
	var amt: int = maxi(0, count)
	if clean_id.is_empty() or amt <= 0:
		return null

	_drop_seq += 1
	var drop: WorldDrop = WorldDropScript.new()
	drop.name = "Drop_%s_%d" % [clean_id, _drop_seq]
	drop.magnet_delay_s = maxf(0.0, magnet_delay)

	var angle: float = (TAU * float(scatter_index) / float(maxi(1, scatter_total))) + float(_drop_seq) * 0.47
	var radius: float = 0.0 if scatter_total <= 1 and magnet_delay > 0.8 else lerpf(0.55, 1.25, fposmod(float(scatter_index) * 0.37, 1.0))
	var spawn_pos: Vector3 = origin + Vector3(cos(angle) * radius, 0.55 + float(scatter_index % 3) * 0.08, sin(angle) * radius)

	parent.add_child(drop)
	drop.setup(clean_id, amt, maxi(1, quality), spawn_pos)
	if drop.is_inside_tree():
		drop.global_position = spawn_pos
	bind_existing_drop(drop, on_pickup)
	return drop


func spawn_drops_batch(
	parent: Node3D,
	drops: Array,
	origin: Vector3,
	on_pickup: Callable = Callable(),
	magnet_delay: float = 0.35
) -> int:
	var spawned: int = 0
	var total: int = drops.size()
	for i: int in range(total):
		var entry_v: Variant = drops[i]
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var item_id: String = str(entry.get("item_id", entry.get("id", ""))).strip_edges()
		var cnt: int = int(entry.get("count", 1))
		var qual: int = maxi(1, int(entry.get("quality", 1)))
		if item_id.is_empty() or cnt <= 0:
			continue
		if spawn_drop(parent, item_id, cnt, origin, qual, i, total, magnet_delay, on_pickup) != null:
			spawned += 1
	return spawned


func bind_existing_drop(node: Node, on_pickup: Callable) -> void:
	if node == null or not is_instance_valid(node) or not on_pickup.is_valid():
		return
	if node.has_signal(&"picked_up") and not node.is_connected(&"picked_up", on_pickup):
		node.connect(&"picked_up", on_pickup)


func tick_world_drops(delta: float, tree: SceneTree, player: Node3D, on_pickup: Callable, force_step_physics: bool = false) -> int:
	if tree == null or player == null or not is_instance_valid(player):
		return 0
	var picked_count: int = 0
	var target_pos: Vector3 = (player.global_position if player.is_inside_tree() else player.position) + Vector3(0.0, 0.9, 0.0)
	var manual_step: bool = force_step_physics or DisplayServer.get_name() == "headless"

	var drops: Array[Node] = tree.get_nodes_in_group(Contracts.GRP_DROP)
	for node: Node in drops:
		if not is_instance_valid(node) or not (node is WorldDrop):
			continue
		var drop: WorldDrop = node as WorldDrop
		bind_existing_drop(drop, on_pickup)
		if drop.get("_picked") == true:
			continue

		if manual_step or not drop.is_physics_processing():
			drop.age_s += delta
			if drop.age_s >= WorldDrop.DESPAWN_TIME_S:
				drop.queue_free()
				continue

		if drop.age_s < drop.magnet_delay_s:
			continue

		var dpos: Vector3 = drop.global_position if drop.is_inside_tree() else drop.position
		var to_target: Vector3 = target_pos - dpos
		var dist: float = to_target.length()
		if dist <= WorldDrop.PICKUP_RADIUS:
			if drop.try_pickup(player):
				picked_count += 1
			continue

		if (manual_step or not drop.is_physics_processing()) and dist <= WorldDrop.MAGNET_RADIUS and dist > 0.0001:
			var t: float = 1.0 - clampf(dist / WorldDrop.MAGNET_RADIUS, 0.0, 1.0)
			var speed: float = lerpf(WorldDrop.MAGNET_SPEED_MIN, WorldDrop.MAGNET_SPEED_MAX, t)
			var next_pos: Vector3 = dpos + to_target.normalized() * minf(speed * delta, dist)
			if drop.is_inside_tree():
				drop.global_position = next_pos
			else:
				drop.position = next_pos
			if next_pos.distance_to(target_pos) <= WorldDrop.PICKUP_RADIUS:
				if drop.try_pickup(player):
					picked_count += 1
	return picked_count


# ---------------------------------------------------------------------------
# Consumables / Potions
# ---------------------------------------------------------------------------

func use_consumable(item_id: String, item_def: Dictionary, player: Node3D = null) -> Dictionary:
	var clean_id: String = item_id.strip_edges()
	if clean_id.is_empty() or item_def.is_empty():
		return {"ok": false, "reason": "invalid_item"}
	var cd_left: float = float(_consumable_cooldowns.get(clean_id, 0.0))
	if cd_left > 0.05:
		return {"ok": false, "reason": "cooldown", "remaining_s": cd_left}

	var dur: float = maxf(1.0, float(item_def.get("duration_s", 10.0)))
	var cd: float = maxf(0.0, float(item_def.get("cooldown_s", 10.0)))
	var effects: Array[String] = []

	var heal_total: float = float(item_def.get("heal_total", 0.0))
	if heal_total > 0.0:
		var burst: float = heal_total * 0.25
		if player != null and is_instance_valid(player) and player.has_method("heal"):
			player.call("heal", burst)
		_active_hots.append({
			"item_id": clean_id,
			"rate_per_s": (heal_total - burst) / dur,
			"remaining_s": dur,
		})
		effects.append("+%d HP" % roundi(heal_total))

	var sta_mult: float = float(item_def.get("stamina_regen_mult", 0.0))
	if sta_mult > 1.0:
		_active_buffs["stamina_tonic"] = {
			"item_id": clean_id,
			"value": sta_mult,
			"remaining_s": dur,
			"label": "TONIC +%d%% STA" % roundi((sta_mult - 1.0) * 100.0),
			"color": Color(0.92, 0.82, 0.34, 1.0),
		}
		effects.append("Stamina +%d%%" % roundi((sta_mult - 1.0) * 100.0))

	var spore_res: float = float(item_def.get("spore_resist_bonus", 0.0))
	if spore_res > 0.0:
		_active_buffs["spore_resist"] = {
			"item_id": clean_id,
			"value": spore_res,
			"remaining_s": dur,
			"label": "SPORE GUARD",
			"color": Color(0.30, 0.86, 0.72, 1.0),
		}
		effects.append("Spore Resist")

	var cold_res: float = float(item_def.get("cold_resist_bonus", 0.0))
	if cold_res > 0.0:
		_active_buffs["cold_resist"] = {
			"item_id": clean_id,
			"value": cold_res,
			"remaining_s": dur,
			"label": "WARMING BALM",
			"color": Color(0.96, 0.64, 0.30, 1.0),
		}
		effects.append("Frost Ward")

	var heat_res: float = float(item_def.get("heat_resist_bonus", 0.0))
	if heat_res > 0.0:
		_active_buffs["heat_resist"] = {
			"item_id": clean_id,
			"value": heat_res,
			"remaining_s": dur,
			"label": "CHILL DRAUGHT",
			"color": Color(0.45, 0.76, 0.98, 1.0),
		}
		effects.append("Wind Ward")

	if effects.is_empty():
		return {"ok": false, "reason": "no_effect"}

	if cd > 0.0:
		_consumable_cooldowns[clean_id] = cd

	return {
		"ok": true,
		"item_id": clean_id,
		"name": str(item_def.get("name", clean_id)),
		"effects": effects,
		"summary": ", ".join(effects),
	}


func tick_consumables(delta: float, player: Node3D) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return

	var cd_done: Array[String] = []
	for k_v: Variant in _consumable_cooldowns.keys():
		var k: String = str(k_v)
		var rem: float = float(_consumable_cooldowns[k]) - delta
		if rem <= 0.0:
			cd_done.append(k)
		else:
			_consumable_cooldowns[k] = rem
	for k: String in cd_done:
		_consumable_cooldowns.erase(k)

	var keep_hots: Array[Dictionary] = []
	for hot: Dictionary in _active_hots:
		var rem: float = float(hot.get("remaining_s", 0.0))
		var step_dt: float = minf(delta, rem)
		if step_dt > 0.0 and player != null and is_instance_valid(player) and player.has_method("heal"):
			if player.get("is_dead") != true:
				player.call("heal", float(hot.get("rate_per_s", 0.0)) * step_dt)
		var left: float = rem - delta
		if left > 0.0:
			hot["remaining_s"] = left
			keep_hots.append(hot)
	_active_hots = keep_hots

	var buffs_done: Array[String] = []
	for bk_v: Variant in _active_buffs.keys():
		var bk: String = str(bk_v)
		var b: Dictionary = _active_buffs[bk]
		var left: float = float(b.get("remaining_s", 0.0)) - delta
		if left <= 0.0:
			buffs_done.append(bk)
		else:
			b["remaining_s"] = left
	for bk: String in buffs_done:
		_active_buffs.erase(bk)


func get_stamina_regen_mult() -> float:
	if _active_buffs.has("stamina_tonic"):
		return maxf(1.0, float((_active_buffs["stamina_tonic"] as Dictionary).get("value", 1.0)))
	return 1.0


func get_active_buff_entries() -> Dictionary:
	return _active_buffs


# ---------------------------------------------------------------------------
# Live Station Logic (Smelter/Kiln/Blast Furnace, Cooking Spit, Chest, Portal)
# ---------------------------------------------------------------------------

func get_or_create_smelter(piece: BuildPiece) -> StationSmelter:
	var uid: String = piece.piece_uid
	if _smelters.has(uid):
		var existing: StationSmelter = _smelters[uid] as StationSmelter
		if is_instance_valid(existing):
			return existing
	var st: StationSmelter = StationSmelterScript.new()
	st.build_visuals_on_ready = false
	st.station_type = piece.piece_id
	if piece.extra.has("station_state") and piece.extra["station_state"] is Dictionary:
		st.from_dict(piece.extra["station_state"] as Dictionary)
	if piece.extra.has("station_outputs") and piece.extra["station_outputs"] is Dictionary:
		_smelter_outputs[uid] = (piece.extra["station_outputs"] as Dictionary).duplicate(true)
	elif not _smelter_outputs.has(uid):
		_smelter_outputs[uid] = {}
	_smelters[uid] = st
	_owned_nodes.append(st)
	return st


func get_or_create_cooking(piece: BuildPiece) -> StationCooking:
	var uid: String = piece.piece_uid
	if _cookers.has(uid):
		var existing: StationCooking = _cookers[uid] as StationCooking
		if is_instance_valid(existing):
			return existing
	var ck: StationCooking = StationCookingScript.new()
	ck.build_visuals_on_ready = false
	ck.is_lit = true
	if piece.extra.has("cooking_state") and piece.extra["cooking_state"] is Dictionary:
		ck.from_dict(piece.extra["cooking_state"] as Dictionary)
	_cookers[uid] = ck
	_owned_nodes.append(ck)
	return ck


func get_or_create_chest(piece: BuildPiece, world_state: WorldState) -> ChestContainer:
	var uid: String = piece.piece_uid
	if _chests.has(uid):
		var existing: ChestContainer = _chests[uid] as ChestContainer
		if is_instance_valid(existing):
			return existing
	var ch: ChestContainer = ChestContainerScript.new()
	ch.setup(uid, 1, false)
	if world_state != null and world_state.chests.has(uid):
		var saved: Variant = world_state.chests[uid]
		if saved is Dictionary:
			ch.apply_snapshot(saved as Dictionary)
		elif saved is Array:
			ch.apply_snapshot({"uid": uid, "tier": 1, "slots": saved})
	_chests[uid] = ch
	_owned_nodes.append(ch)
	return ch


func sync_chest_to_world_state(chest: ChestContainer, world_state: WorldState) -> void:
	if chest == null or not is_instance_valid(chest) or world_state == null:
		return
	if chest.chest_uid.is_empty():
		return
	world_state.chests[chest.chest_uid] = chest.get_snapshot()


func get_or_create_portal(piece: BuildPiece, world_state: WorldState) -> WaystonePortal:
	var uid: String = piece.piece_uid
	var pos: Vector3 = piece.global_position if piece.is_inside_tree() else piece.position
	var tag: String = str(piece.extra.get("tag", "")).strip_edges()
	if tag.is_empty():
		tag = DEFAULT_PORTAL_TAG
		piece.extra["tag"] = tag

	var wp: WaystonePortal = null
	if _portals.has(uid) and is_instance_valid(_portals[uid]):
		wp = _portals[uid] as WaystonePortal
	else:
		wp = WaystonePortalScript.new()
		wp.build_visuals_on_ready = false
		wp.portal_uid = uid
		wp.portal_tag = tag
		wp.allow_ore_teleport = true
		_portals[uid] = wp
		_owned_nodes.append(wp)

	wp.position = pos
	wp.rotation_degrees.y = piece.rotation_degrees.y
	if world_state != null:
		if not world_state.portals.has(uid) or not (world_state.portals[uid] is Dictionary):
			world_state.portals[uid] = {
				"tag": tag,
				"pos": [pos.x, pos.y, pos.z],
				"yaw": piece.rotation_degrees.y,
			}
		else:
			var pd: Dictionary = world_state.portals[uid] as Dictionary
			var existing_tag: String = str(pd.get("tag", "")).strip_edges()
			if existing_tag.is_empty():
				pd["tag"] = tag
			else:
				wp.portal_tag = existing_tag
			pd["pos"] = [pos.x, pos.y, pos.z]
			pd["yaw"] = piece.rotation_degrees.y
		wp.refresh_link(world_state)
	return wp


func tick_stations(delta: float, build_system: BuildSystem, world_state: WorldState) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return

	for uid_v: Variant in _smelters.keys():
		var uid: String = str(uid_v)
		var st: StationSmelter = _smelters[uid] as StationSmelter
		if st == null or not is_instance_valid(st):
			continue
		var produced: Array[Dictionary] = st.tick(delta)
		if not produced.is_empty():
			var buf: Dictionary = _smelter_outputs.get(uid, {}) as Dictionary
			for stack: Dictionary in produced:
				var out_id: String = str(stack.get("item_id", ""))
				var cnt: int = int(stack.get("count", 0))
				if out_id.is_empty() or cnt <= 0:
					continue
				buf[out_id] = mini(MAX_STATION_OUTPUT_BUFFER, int(buf.get(out_id, 0)) + cnt)
			_smelter_outputs[uid] = buf
			if build_system != null:
				var p: BuildPiece = build_system.get_piece(uid)
				if p != null:
					p.extra["station_state"] = st.to_dict()
					p.extra["station_outputs"] = buf.duplicate(true)
					if world_state != null:
						world_state.add_build_piece(uid, p.to_data())

	for uid_v: Variant in _cookers.keys():
		var uid: String = str(uid_v)
		var ck: StationCooking = _cookers[uid] as StationCooking
		if ck == null or not is_instance_valid(ck):
			continue
		if build_system != null:
			var p: BuildPiece = build_system.get_piece(uid)
			if p != null:
				var ppos: Vector3 = p.global_position if p.is_inside_tree() else p.position
				ck.set_lit(p.is_lit or build_system.has_lit_fire_near(ppos, 4.5))
		var evs: Array[Dictionary] = ck.tick(delta)
		if not evs.is_empty() and build_system != null:
			var p2: BuildPiece = build_system.get_piece(uid)
			if p2 != null:
				p2.extra["cooking_state"] = ck.to_dict()
				if world_state != null:
					world_state.add_build_piece(uid, p2.to_data())

	for uid_v: Variant in _portals.keys():
		var wp: WaystonePortal = _portals[str(uid_v)] as WaystonePortal
		if wp != null and is_instance_valid(wp):
			wp.tick(delta)


func interact_smelter(piece: BuildPiece, inventory: Inventory, world_state: WorldState, drops_root: Node3D, on_drop_pickup: Callable) -> Dictionary:
	var st: StationSmelter = get_or_create_smelter(piece)
	var uid: String = piece.piece_uid
	var buf: Dictionary = _smelter_outputs.get(uid, {}) as Dictionary

	# 1. Harvest finished charcoal/ingots first if any exist.
	var collected_parts: Array[String] = []
	var leftover_drops: Array[Dictionary] = []
	var keys_copy: Array = buf.keys().duplicate()
	for id_v: Variant in keys_copy:
		var out_id: String = str(id_v)
		var cnt: int = int(buf.get(out_id, 0))
		if cnt <= 0:
			buf.erase(out_id)
			continue
		var left: int = inventory.add_item(out_id, cnt, 1, 100.0) if inventory != null else cnt
		var added: int = cnt - left
		if added > 0:
			collected_parts.append("%d× %s" % [added, _pretty_id(out_id)])
		if left > 0 and drops_root != null:
			leftover_drops.append({"item_id": out_id, "count": left})
		buf.erase(out_id)

	if not leftover_drops.is_empty():
		var ppos: Vector3 = piece.global_position if piece.is_inside_tree() else piece.position
		spawn_drops_batch(drops_root, leftover_drops, ppos + Vector3(0.0, 0.8, 1.2), on_drop_pickup, 1.0)

	if not collected_parts.is_empty() or not leftover_drops.is_empty():
		_smelter_outputs[uid] = buf
		piece.extra["station_state"] = st.to_dict()
		piece.extra["station_outputs"] = buf.duplicate(true)
		if world_state != null:
			world_state.add_build_piece(uid, piece.to_data())
		return {
			"ok": true,
			"action": "harvest",
			"title": _pretty_id(piece.piece_id).to_upper(),
			"message": "Collected %s" % ", ".join(collected_parts) if not collected_parts.is_empty() else "Outputs dropped nearby (pack full)",
		}

	if inventory == null:
		return {"ok": false, "action": "none", "title": _pretty_id(piece.piece_id).to_upper(), "message": "No inventory"}

	# 2. Load fuel (coal) for smelters/blast furnaces first.
	var loaded_parts: Array[String] = []
	if st.requires_fuel():
		var coal_owned: int = inventory.get_item_count("coal")
		if coal_owned > 0:
			var accepted_fuel: int = st.add_fuel(mini(coal_owned, SMELTER_LOAD_BATCH))
			if accepted_fuel > 0:
				inventory.remove_item("coal", accepted_fuel)
				loaded_parts.append("%d× Coal" % accepted_fuel)

	# 3. Load matching input (wood for kiln, ores for smelter/blast_furnace).
	var candidate_inputs: Array[String] = []
	match piece.piece_id:
		"kiln":
			candidate_inputs = ["wood"]
		"smelter":
			candidate_inputs = ["copper_ore", "aether_silver_ore"]
		"blast_furnace":
			candidate_inputs = ["sunsteel_ore", "obsidian_gold"]
	for in_id: String in candidate_inputs:
		var owned: int = inventory.get_item_count(in_id)
		if owned <= 0:
			continue
		var accepted: int = st.add_ore(in_id, mini(owned, SMELTER_LOAD_BATCH))
		if accepted > 0:
			inventory.remove_item(in_id, accepted)
			loaded_parts.append("%d× %s" % [accepted, _pretty_id(in_id)])
			break

	piece.extra["station_state"] = st.to_dict()
	piece.extra["station_outputs"] = buf.duplicate(true)
	if world_state != null:
		world_state.add_build_piece(uid, piece.to_data())

	if not loaded_parts.is_empty():
		return {
			"ok": true,
			"action": "load",
			"title": _pretty_id(piece.piece_id).to_upper(),
			"message": "Loaded %s" % ", ".join(loaded_parts),
		}

	var status_msg: String
	if st.get_ore_count() > 0:
		if st.requires_fuel() and not st.is_active():
			status_msg = "Needs Coal fuel (%d ore queued)" % st.get_ore_count()
		else:
			status_msg = "Processing (%d%% · %d left)" % [roundi(st.get_progress_ratio() * 100.0), st.get_ore_count()]
	else:
		status_msg = "Add Wood to char Coal" if piece.piece_id == "kiln" else "Bring Ore + Coal to smelt"
	return {
		"ok": false,
		"action": "status",
		"title": _pretty_id(piece.piece_id).to_upper(),
		"message": status_msg,
	}


func interact_cooking(piece: BuildPiece, inventory: Inventory, build_system: BuildSystem, world_state: WorldState) -> Dictionary:
	var ck: StationCooking = get_or_create_cooking(piece)
	var ppos: Vector3 = piece.global_position if piece.is_inside_tree() else piece.position
	if build_system != null:
		ck.set_lit(piece.is_lit or build_system.has_lit_fire_near(ppos, 4.5))

	var collected: Array[Dictionary] = ck.interact_collect(true, inventory)
	if not collected.is_empty():
		var parts: Array[String] = []
		for stack: Dictionary in collected:
			parts.append("%d× %s" % [int(stack.get("count", 1)), _pretty_id(str(stack.get("item_id", "")))])
		piece.extra["cooking_state"] = ck.to_dict()
		if world_state != null:
			world_state.add_build_piece(piece.piece_uid, piece.to_data())
		return {
			"ok": true,
			"action": "collect",
			"title": "COOKING",
			"message": "Collected %s" % ", ".join(parts),
		}

	if inventory != null:
		for raw_id: String in ["raw_meat", "stag_meat", "raw_serpent_meat", "cave_shroom", "jade_cap", "rose_cap", "golden_lotus"]:
			if inventory.get_item_count(raw_id) <= 0:
				continue
			var slot_idx: int = ck.add_item(raw_id)
			if slot_idx >= 0:
				inventory.remove_item(raw_id, 1)
				piece.extra["cooking_state"] = ck.to_dict()
				if world_state != null:
					world_state.add_build_piece(piece.piece_uid, piece.to_data())
				return {
					"ok": true,
					"action": "cook",
					"title": "COOKING",
					"message": "Roasting %s (ready in %ds)" % [_pretty_id(raw_id), roundi(ck.cook_time_s)],
				}

	var occ: int = ck.get_occupied_count()
	return {
		"ok": false,
		"action": "status",
		"title": "COOKING",
		"message": ("Cooking %d item(s)..." % occ) if occ > 0 else "No raw meat or mushrooms to cook",
	}


func interact_portal(piece: BuildPiece, player: Node3D, world_state: WorldState, build_system: BuildSystem) -> Dictionary:
	# Ensure every placed waystone_portal is registered so pairs link immediately.
	if build_system != null and world_state != null:
		var all_pieces: Dictionary = build_system.get_all_pieces()
		for uid_v: Variant in all_pieces.keys():
			var p: BuildPiece = all_pieces[uid_v] as BuildPiece
			if p != null and p.piece_id == "waystone_portal":
				get_or_create_portal(p, world_state)

	var wp: WaystonePortal = get_or_create_portal(piece, world_state)
	var res: Dictionary = wp.try_teleport(player, world_state)
	if bool(res.get("ok", false)):
		return {
			"ok": true,
			"title": "WAYSTONE PORTAL",
			"message": "Warped via '%s'" % str(res.get("tag", DEFAULT_PORTAL_TAG)),
		}
	var reason: String = str(res.get("reason", "unlinked"))
	var msg: String = "Place a second Waystone Portal to link"
	if reason == "ore_blocked":
		msg = "Cannot warp while carrying raw ore"
	elif reason == "cooldown":
		msg = "Portal recharging..."
	return {"ok": false, "title": "WAYSTONE PORTAL", "message": msg}


func get_smelter_output_total(uid: String) -> int:
	if not _smelter_outputs.has(uid):
		return 0
	var buf: Dictionary = _smelter_outputs[uid] as Dictionary
	var total: int = 0
	for v: Variant in buf.values():
		total += int(v)
	return total


# ---------------------------------------------------------------------------
# Boss Altar Resolution & Hunting Yield Bonus
# ---------------------------------------------------------------------------

static func resolve_boss_spawn_info(altar: Node) -> Dictionary:
	if altar == null or not is_instance_valid(altar):
		return {}
	var boss_id: String = ""
	if altar.has_meta("boss_id"):
		boss_id = str(altar.get_meta("boss_id")).strip_edges().to_lower()
	elif altar.get("boss_id") != null:
		boss_id = str(altar.get("boss_id")).strip_edges().to_lower()
	if boss_id.is_empty():
		return {}

	var defaults: Dictionary = BOSS_SUMMON_DEFAULTS.get(boss_id, {"item": "aether_shard", "count": 3}) as Dictionary
	var summon_item: String = str(defaults["item"])
	if altar.has_meta("summon_item"):
		summon_item = str(altar.get_meta("summon_item")).strip_edges()
	elif altar.get("summon_item") != null and not str(altar.get("summon_item")).is_empty():
		summon_item = str(altar.get("summon_item")).strip_edges()

	var summon_count: int = int(defaults["count"])
	if altar.has_meta("summon_count"):
		summon_count = maxi(1, int(altar.get_meta("summon_count")))
	elif altar.get("summon_count") != null:
		summon_count = maxi(1, int(altar.get("summon_count")))

	var boss_key: String = str(BOSS_KEY_BY_ID.get(boss_id, ""))
	if altar.has_meta("boss_key"):
		var mk: String = str(altar.get_meta("boss_key")).strip_edges()
		if not mk.is_empty():
			boss_key = mk

	var disp: String = str(BOSS_DISPLAY_NAMES.get(boss_id, _pretty_id(boss_id)))
	if altar.has_meta("display_name"):
		var md: String = str(altar.get_meta("display_name")).strip_edges()
		if not md.is_empty():
			disp = md

	return {
		"boss_id": boss_id,
		"boss_key": boss_key,
		"summon_item": summon_item,
		"summon_count": summon_count,
		"display_name": disp,
		"script_path": str(BOSS_SCRIPT_PATHS.get(boss_id, "")),
	}


static func resolve_boss_key(monster: Node) -> String:
	if monster == null:
		return ""
	for meta_key: String in ["boss_key", "progression_key"]:
		if monster.has_meta(meta_key):
			var v: String = str(monster.get_meta(meta_key)).strip_edges()
			if not v.is_empty():
				return v
	var mid: String = str(monster.get("monster_id")) if monster.get("monster_id") != null else ""
	return str(BOSS_KEY_BY_ID.get(mid.strip_edges().to_lower(), ""))


static func is_boss_altar_node(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target.name.begins_with("BossAltar") or target.name.begins_with("SporeAltar"):
		return true
	if str(target.get("interact_kind")) == "boss_altar":
		return true
	if target.has_meta("summon_item") and target.has_meta("boss_id"):
		return true
	return false


static func is_relic_shrine_node(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	return target.name.begins_with("RelicShrine") or str(target.get("interact_kind")) == "relic_shrine" or str(target.get_meta("interact_kind", "")) == "relic_shrine"


static func apply_hunting_yield_bonus(loot_list: Array, yield_mult: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var has_bonus: bool = is_finite(yield_mult) and yield_mult > 1.01
	for entry_v: Variant in loot_list:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = (entry_v as Dictionary).duplicate(true)
		var item_id: String = str(entry.get("item_id", entry.get("id", ""))).strip_edges()
		var cnt: int = maxi(0, int(entry.get("count", 1)))
		if has_bonus and HUNTING_BONUS_ITEMS.has(item_id) and cnt > 0:
			cnt = maxi(cnt + 1, int(ceil(float(cnt) * yield_mult)))
		if not item_id.is_empty() and cnt > 0:
			entry["item_id"] = item_id
			entry["count"] = cnt
			out.append(entry)
	return out


static func resolve_combat_skill_for_weapon(attack_kind: String) -> String:
	var k: String = attack_kind.strip_edges().to_lower()
	match k:
		"greatsword", "halberd":
			return "greatswords"
		"axe", "waraxe":
			return "axes"
		"pickaxe":
			return "pickaxes"
		"bow":
			return "bows"
		_:
			return "swords"


# ---------------------------------------------------------------------------
# Contextual Interact Target & Prompt Resolver
# ---------------------------------------------------------------------------

func find_interact_target(player: Node3D, tree: SceneTree) -> Node:
	if player == null or not is_instance_valid(player) or tree == null:
		return null
	if player.has_method(&"get_interact_target"):
		var got: Variant = player.call(&"get_interact_target")
		if got is Node and is_instance_valid(got as Node):
			return got as Node

	var ppos: Vector3 = player.global_position if player.is_inside_tree() else player.position
	var range_m: float = float(player.get("interact_range_m")) if player.get("interact_range_m") != null else 3.6
	var cam_dist: float = float(player.get("camera_distance")) if player.get("camera_distance") != null else 5.4
	var cam_yaw: float = float(player.get("camera_yaw")) if player.get("camera_yaw") != null else 0.0
	var cam_pitch: float = float(player.get("camera_pitch")) if player.get("camera_pitch") != null else -0.2
	var cam: Camera3D = player.get("camera_3d") as Camera3D

	var origin: Vector3 = ppos + Vector3(0.0, 1.35, 0.0)
	var aim_dir: Vector3 = Vector3(-sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), -cos(cam_yaw) * cos(cam_pitch)).normalized()
	if cam != null and is_instance_valid(cam):
		origin = cam.global_position
		aim_dir = -cam.global_transform.basis.z.normalized()

	var target: Node = null
	var w3d: World3D = player.get_world_3d() if player.is_inside_tree() else null
	if w3d != null and w3d.direct_space_state != null:
		var excl: Array[RID] = []
		if player is CollisionObject3D:
			excl.append((player as CollisionObject3D).get_rid())
		var q := PhysicsRayQueryParameters3D.create(origin, origin + aim_dir * (range_m + cam_dist), 1 | 2 | 4, excl)
		q.collide_with_areas = true
		var hit: Dictionary = w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var cand: Object = hit.get("collider", null)
			if cand is Node:
				var node: Node = cand as Node
				if node is Node3D and (node as Node3D).global_position.distance_to(ppos) <= range_m + 1.2:
					if node.is_in_group(Contracts.GRP_INTERACT) or node.is_in_group(Contracts.GRP_DROP) or node.is_in_group(Contracts.GRP_HARVEST):
						target = node

	if target == null:
		var best_d2: float = range_m * range_m
		for cand_node: Node in tree.get_nodes_in_group(Contracts.GRP_INTERACT):
			if not is_instance_valid(cand_node) or not (cand_node is Node3D):
				continue
			var d2: float = (cand_node as Node3D).global_position.distance_squared_to(ppos)
			if d2 <= best_d2:
				best_d2 = d2
				target = cand_node
	return target


func describe_interact_target(target: Node, active_hotbar_id: String = "") -> Dictionary:
	if target == null or not is_instance_valid(target):
		if active_hotbar_id == "build_hammer":
			return {"prompt": "Build Wheel · LMB Place · R Rotate · RMB Dismantle", "key": "B"}
		return {"prompt": "", "key": "E"}

	if target is WorldDrop:
		var wd: WorldDrop = target as WorldDrop
		return {"prompt": "Pick up %d× %s" % [wd.count, _pretty_id(wd.item_id)], "key": "E"}

	if target is Gravestone:
		var gs: Gravestone = target as Gravestone
		return {"prompt": gs.get_prompt(), "key": "E"}

	if target is ChestContainer:
		return {"prompt": (target as ChestContainer).get_prompt(), "key": "E"}

	if is_relic_shrine_node(target):
		if target.get("looted") == true:
			return {"prompt": "Empty Relic Pedestal", "key": "E"}
		return {"prompt": "Claim Pharaoh Relic", "key": "E"}

	if is_boss_altar_node(target):
		var info: Dictionary = resolve_boss_spawn_info(target)
		return {
			"prompt": "Offer %d× %s — Awaken %s" % [
				int(info.get("summon_count", 3)),
				_pretty_id(str(info.get("summon_item", "aether_shard"))),
				str(info.get("display_name", "Boss")),
			],
			"key": "E",
		}

	if target.name.begins_with("StandingStone_") and target.has_meta("boss_key"):
		return {"prompt": "Place Boss Trophy", "key": "E"}

	if target is BuildPiece:
		var bp: BuildPiece = target as BuildPiece
		var out_cnt: int = get_smelter_output_total(bp.piece_uid)
		match bp.piece_id:
			"workbench", "forge", "artisan_bench":
				return {"prompt": "Craft at %s" % _pretty_id(bp.piece_id), "key": "E"}
			"cooking_spit":
				return {"prompt": "Cook / Collect Meat", "key": "E"}
			"kiln":
				return {"prompt": ("Collect %d× Coal" % out_cnt) if out_cnt > 0 else "Load Wood / Check Kiln", "key": "E"}
			"smelter", "blast_furnace":
				return {"prompt": ("Collect %d× Ingot" % out_cnt) if out_cnt > 0 else "Load Ore + Coal / Check", "key": "E"}
			"storage_chest":
				return {"prompt": "Open Storage Chest", "key": "E"}
			"bed":
				return {"prompt": "Set Respawn Bed", "key": "E"}
			"waystone_portal":
				return {"prompt": "Warp via Waystone Portal", "key": "E"}
			"wood_door":
				return {"prompt": "Close Door" if bp.is_door_open else "Open Door", "key": "E"}
			"campfire":
				return {"prompt": "Cook / Toggle Campfire", "key": "E"}
			"wall_torch", "standing_brazier":
				return {"prompt": "Extinguish Light" if bp.is_lit else "Light Brazier", "key": "E"}
			_:
				return {"prompt": "", "key": "E"}

	if target.get("is_forageable") == true:
		return {"prompt": "Forage", "key": "E"}
	if target.has_method(&"get_prompt"):
		return {"prompt": str(target.call(&"get_prompt")), "key": "E"}
	if target.has_method(&"get_interact_prompt"):
		return {"prompt": str(target.call(&"get_interact_prompt")), "key": "E"}

	if active_hotbar_id == "build_hammer":
		return {"prompt": "Build Wheel · LMB Place · R Rotate · RMB Dismantle", "key": "B"}
	return {"prompt": "", "key": "E"}


static func _pretty_id(raw_id: String) -> String:
	var parts: PackedStringArray = raw_id.strip_edges().split("_", false)
	if parts.is_empty():
		return raw_id
	for i: int in range(parts.size()):
		parts[i] = parts[i].capitalize()
	return " ".join(parts)
