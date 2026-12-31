class_name StabilitySolver
extends RefCounted

## Pure Valheim-style structural integrity graph solver and shelter checker.
## Supports both live BuildPiece nodes and Dictionary snapshots in `pieces`.

const GROUND_TOLERANCE_M: float = 0.45
const COLLAPSE_THRESHOLD: float = 0.12
const COLLAPSE_EPS: float = 1.0e-4

const WOOD_HORIZONTAL_DECAY: float = 0.22
const WOOD_VERTICAL_DECAY: float = 0.14
const STONE_HORIZONTAL_DECAY: float = 0.18
const STONE_VERTICAL_DECAY: float = 0.09

const SOCKET_CONNECT_TOL_M: float = 0.48
const BOX_CONNECT_PAD_M: float = 0.18

const SHELTER_ROOF_HEIGHT_MIN_M: float = 0.75
const SHELTER_ROOF_HEIGHT_MAX_M: float = 12.0
const SHELTER_WALL_RANGE_M: float = 6.5
const SHELTER_MIN_WALL_RAYS: int = 4

const COLOR_FULL: Color = Color(0.14, 0.78, 0.74, 1.0)    # blue-green = 1.0
const COLOR_LIME: Color = Color(0.46, 0.86, 0.24, 1.0)    # lime
const COLOR_AMBER: Color = Color(0.95, 0.68, 0.14, 1.0)   # amber
const COLOR_RED: Color = Color(0.84, 0.16, 0.14, 1.0)     # deep red <= 0.25


## Recalculates structural stability across all pieces using max-stability relaxation.
## Updates `.stability` on BuildPiece nodes (and `["stability"]` on Dictionary entries).
## Returns an Array[String] of piece_uids whose stability fell below COLLAPSE_THRESHOLD.
static func recalculate_stability(pieces: Dictionary, height_fn: Callable = Callable()) -> Array[String]:
	var uids: Array[String] = []
	var infos: Dictionary = {}
	var best: Dictionary = {}

	for raw_uid: Variant in pieces.keys():
		var uid: String = str(raw_uid)
		var info: Dictionary = _extract_piece_info(uid, pieces[raw_uid])
		if info.is_empty():
			continue
		uids.append(uid)
		infos[uid] = info
		best[uid] = 0.0

	if uids.is_empty():
		return []

	# Build adjacency lists and seed grounded pieces at 1.0.
	var queue: Array[String] = []
	var in_queue: Dictionary = {}

	for uid: String in uids:
		var info: Dictionary = infos[uid]
		if _is_grounded(info, height_fn):
			best[uid] = 1.0
			queue.append(uid)
			in_queue[uid] = true

	var n: int = uids.size()
	var adj: Dictionary = {}
	for uid: String in uids:
		adj[uid] = []

	for i: int in range(n):
		var uid_a: String = uids[i]
		var info_a: Dictionary = infos[uid_a]
		for j: int in range(i + 1, n):
			var uid_b: String = uids[j]
			var info_b: Dictionary = infos[uid_b]
			if _are_connected(info_a, info_b):
				(adj[uid_a] as Array).append(uid_b)
				(adj[uid_b] as Array).append(uid_a)

	# Relaxation loop (guaranteed to terminate strictly because every edge decays >= 0.09).
	while not queue.is_empty():
		var best_idx: int = 0
		var best_val: float = float(best[queue[0]])
		for k: int in range(1, queue.size()):
			var v: float = float(best[queue[k]])
			if v > best_val:
				best_val = v
				best_idx = k
		var curr_uid: String = queue[best_idx]
		queue.remove_at(best_idx)
		in_queue.erase(curr_uid)

		var curr_stab: float = float(best[curr_uid])
		var curr_info: Dictionary = infos[curr_uid]
		var neighbors: Array = adj[curr_uid]
		for nb_var: Variant in neighbors:
			var nb_uid: String = str(nb_var)
			var nb_info: Dictionary = infos[nb_uid]
			var decay: float = _edge_decay(curr_info, nb_info)
			var cand: float = curr_stab - decay
			if cand > float(best[nb_uid]) + 1.0e-5:
				best[nb_uid] = clampf(cand, 0.0, 1.0)
				if not in_queue.has(nb_uid):
					queue.append(nb_uid)
					in_queue[nb_uid] = true

	var collapsed: Array[String] = []
	for uid: String in uids:
		var stab: float = clampf(float(best[uid]), 0.0, 1.0)
		var entry: Variant = pieces[uid]
		if entry is BuildPiece and is_instance_valid(entry):
			(entry as BuildPiece).stability = stab
		elif entry is Dictionary:
			(entry as Dictionary)["stability"] = stab
		if stab < COLLAPSE_THRESHOLD - COLLAPSE_EPS:
			collapsed.append(uid)

	return collapsed


## Predicts what stability a candidate piece would receive without mutating `pieces`.
static func predict_piece_stability(
	piece_id: String,
	pos: Vector3,
	yaw_deg: float,
	existing_pieces: Dictionary,
	height_fn: Callable = Callable()
) -> float:
	var cand_data: Dictionary = {
		"piece_id": piece_id,
		"pos": pos,
		"yaw_deg": yaw_deg,
		"stability": 0.0,
	}
	var cand_info: Dictionary = _extract_piece_info("__candidate__", cand_data)
	if cand_info.is_empty():
		return 0.0
	if _is_grounded(cand_info, height_fn):
		return 1.0

	var best_stab: float = 0.0
	for raw_uid: Variant in existing_pieces.keys():
		var nb_info: Dictionary = _extract_piece_info(str(raw_uid), existing_pieces[raw_uid])
		if nb_info.is_empty():
			continue
		if _are_connected(nb_info, cand_info):
			var decay: float = _edge_decay(nb_info, cand_info)
			var val: float = float(nb_info.get("stability", 0.0)) - decay
			if val > best_stab:
				best_stab = val
	return clampf(best_stab, 0.0, 1.0)


## Maps stability (0.0..1.0) to Valheim-style blue-green -> lime -> amber -> deep red.
static func get_stability_color(stability: float) -> Color:
	var s: float = clampf(stability, 0.0, 1.0)
	if s <= 0.25:
		return COLOR_RED
	if s <= 0.50:
		var t: float = (s - 0.25) / 0.25
		return COLOR_RED.lerp(COLOR_AMBER, t)
	if s <= 0.75:
		var t: float = (s - 0.50) / 0.25
		return COLOR_AMBER.lerp(COLOR_LIME, t)
	var t: float = (s - 0.75) / 0.25
	return COLOR_LIME.lerp(COLOR_FULL, t)


## Checks whether `pos` has overhead roof cover and sufficient surrounding wall cover
## for Valheim Rested comfort and Bed spawning. Works both with PhysicsDirectSpaceState3D
## and purely analytically in headless mode.
static func is_sheltered(
	pos: Vector3,
	pieces: Dictionary,
	space_state: PhysicsDirectSpaceState3D = null
) -> bool:
	var head_origin: Vector3 = pos + Vector3(0.0, 1.0, 0.0)
	var chest_origin: Vector3 = pos + Vector3(0.0, 1.1, 0.0)

	var has_roof: bool = false
	var wall_hits: int = 0

	if space_state != null:
		var up_query := PhysicsRayQueryParameters3D.create(
			head_origin,
			head_origin + Vector3(0.0, SHELTER_ROOF_HEIGHT_MAX_M, 0.0)
		)
		var up_res: Dictionary = space_state.intersect_ray(up_query)
		if not up_res.is_empty():
			var collider: Variant = up_res.get("collider", null)
			if collider is Node and (collider as Node).is_in_group(Contracts.GRP_BUILD):
				has_roof = true

		for i: int in range(8):
			var ang: float = float(i) * TAU / 8.0
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var rq := PhysicsRayQueryParameters3D.create(
				chest_origin,
				chest_origin + dir * SHELTER_WALL_RANGE_M
			)
			var res: Dictionary = space_state.intersect_ray(rq)
			if not res.is_empty():
				var col: Variant = res.get("collider", null)
				if col is Node and (col as Node).is_in_group(Contracts.GRP_BUILD):
					wall_hits += 1

	# Analytical fallback / supplement so headless tests and rotated slabs work accurately.
	var infos: Array[Dictionary] = []
	if not has_roof or wall_hits < SHELTER_MIN_WALL_RAYS:
		for raw_uid: Variant in pieces.keys():
			var info: Dictionary = _extract_piece_info(str(raw_uid), pieces[raw_uid])
			if not info.is_empty():
				infos.append(info)

	if not has_roof:
		for info: Dictionary in infos:
			if not bool(info.get("supports_roof", false)):
				continue
			var dy: float = (info["center"] as Vector3).y - pos.y
			if dy < SHELTER_ROOF_HEIGHT_MIN_M or dy > SHELTER_ROOF_HEIGHT_MAX_M:
				continue
			var local_pt: Vector3 = _to_local_point(pos, info)
			var size: Vector3 = info["bounds_size"]
			if absf(local_pt.x) <= size.x * 0.5 + 0.45 and absf(local_pt.z) <= size.z * 0.5 + 0.45:
				has_roof = true
				break

	if not has_roof:
		return false

	if wall_hits < SHELTER_MIN_WALL_RAYS:
		var anal_hits: int = 0
		for i: int in range(8):
			var ang: float = float(i) * TAU / 8.0
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			if _ray_hits_any_wall(chest_origin, dir, SHELTER_WALL_RANGE_M, infos):
				anal_hits += 1
		wall_hits = maxi(wall_hits, anal_hits)

	return has_roof and wall_hits >= SHELTER_MIN_WALL_RAYS


static func _extract_piece_info(uid: String, raw: Variant) -> Dictionary:
	if raw is BuildPiece:
		if not is_instance_valid(raw):
			return {}
		var bp := raw as BuildPiece
		var pos: Vector3 = bp.global_position if bp.is_inside_tree() else bp.position
		var yaw_deg: float = bp.rotation_degrees.y
		return {
			"uid": uid,
			"piece_id": bp.piece_id,
			"pos": pos,
			"yaw_deg": yaw_deg,
			"stability": bp.stability,
			"support_material": bp.support_material,
			"bounds_size": bp.bounds_size,
			"bounds_center_local": bp.bounds_center_local,
			"center": pos + Basis(Vector3.UP, deg_to_rad(yaw_deg)) * bp.bounds_center_local,
			"sockets": bp.get_world_snap_sockets(),
			"supports_roof": bp.supports_roof,
			"provides_wall_cover": bp.provides_wall_cover,
		}
	if raw is Dictionary:
		var d: Dictionary = raw
		var pid: String = str(d.get("piece_id", "")).strip_edges()
		if pid.is_empty():
			return {}
		var spec: Dictionary = BuildPiece.get_piece_spec(pid)
		var pos: Vector3 = _to_vec3(d.get("pos", Vector3.ZERO))
		var yaw_deg: float = float(d.get("yaw_deg", 0.0))
		var basis_y := Basis(Vector3.UP, deg_to_rad(yaw_deg))
		var bsize: Vector3 = spec.get("bounds_size", Vector3(2.0, 2.0, 2.0))
		var bcenter: Vector3 = spec.get("bounds_center", Vector3(0.0, 1.0, 0.0))
		var sockets: Array[Vector3] = []
		var raw_s: Array = spec.get("snap_sockets", [])
		for sv: Variant in raw_s:
			if sv is Vector3:
				sockets.append(pos + basis_y * (sv as Vector3))
		return {
			"uid": uid,
			"piece_id": pid,
			"pos": pos,
			"yaw_deg": yaw_deg,
			"stability": float(d.get("stability", 0.0)),
			"support_material": str(spec.get("support_material", "wood")),
			"bounds_size": bsize,
			"bounds_center_local": bcenter,
			"center": pos + basis_y * bcenter,
			"sockets": sockets,
			"supports_roof": bool(spec.get("supports_roof", false)),
			"provides_wall_cover": bool(spec.get("provides_wall_cover", false)),
		}
	return {}


static func _to_vec3(val: Variant) -> Vector3:
	if val is Vector3:
		return val as Vector3
	if val is Array:
		var arr: Array = val
		if arr.size() >= 3:
			return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO


static func _is_grounded(info: Dictionary, height_fn: Callable) -> bool:
	var pos: Vector3 = info["pos"]
	var bsize: Vector3 = info["bounds_size"]
	var ground_y: float = 0.0
	if height_fn.is_valid():
		var sampled: Variant = height_fn.call(pos.x, pos.z)
		if sampled is float or sampled is int:
			ground_y = float(sampled)
	if not is_finite(ground_y):
		return false
	# Piece base rests near terrain, or gently intersects a slope without being deeply buried.
	var top_y: float = pos.y + maxf(bsize.y, 0.25)
	return pos.y <= ground_y + GROUND_TOLERANCE_M and top_y >= ground_y - 0.20


static func _are_connected(a: Dictionary, b: Dictionary) -> bool:
	var ca: Vector3 = a["center"]
	var cb: Vector3 = b["center"]
	var max_span: float = (a["bounds_size"] as Vector3).length() * 0.55 + (b["bounds_size"] as Vector3).length() * 0.55 + 0.65
	if ca.distance_squared_to(cb) > max_span * max_span:
		return false

	# Primary: snap socket proximity (fast and exact for snapped grids).
	var tol_sq: float = SOCKET_CONNECT_TOL_M * SOCKET_CONNECT_TOL_M
	var sa: Array = a["sockets"]
	var sb: Array = b["sockets"]
	for pa_v: Variant in sa:
		var pa: Vector3 = pa_v
		for pb_v: Variant in sb:
			var pb: Vector3 = pb_v
			if pa.distance_squared_to(pb) <= tol_sq:
				return true

	# Secondary: slightly padded world AABB overlap for furniture/stations on floors
	# and freely placed abutting beams/walls.
	var ea: Vector3 = _world_aabb_half_extents(a) + Vector3.ONE * BOX_CONNECT_PAD_M
	var eb: Vector3 = _world_aabb_half_extents(b) + Vector3.ONE * BOX_CONNECT_PAD_M
	return (
		absf(ca.x - cb.x) <= ea.x + eb.x
		and absf(ca.y - cb.y) <= ea.y + eb.y
		and absf(ca.z - cb.z) <= ea.z + eb.z
	)


static func _world_aabb_half_extents(info: Dictionary) -> Vector3:
	var s: Vector3 = (info["bounds_size"] as Vector3) * 0.5
	var yaw: float = deg_to_rad(float(info["yaw_deg"]))
	var c: float = absf(cos(yaw))
	var sn: float = absf(sin(yaw))
	return Vector3(
		c * s.x + sn * s.z,
		s.y,
		sn * s.x + c * s.z
	)


static func _edge_decay(parent_info: Dictionary, child_info: Dictionary) -> float:
	var cp: Vector3 = parent_info["center"]
	var cc: Vector3 = child_info["center"]
	var dy: float = cc.y - cp.y
	var horiz: float = Vector2(cc.x - cp.x, cc.z - cp.z).length()
	var is_vertical: bool = (dy > 0.35 and dy >= horiz * 0.55) or (absf(dy) >= horiz * 0.75 and absf(dy) > 0.5)

	var p_stone: bool = str(parent_info.get("support_material", "wood")) == "stone"
	var c_stone: bool = str(child_info.get("support_material", "wood")) == "stone"
	# Use the weaker material's decay rate so wood cannot support stone better than stone.
	var both_stone: bool = p_stone and c_stone
	if is_vertical:
		return STONE_VERTICAL_DECAY if both_stone else WOOD_VERTICAL_DECAY
	return STONE_HORIZONTAL_DECAY if both_stone else WOOD_HORIZONTAL_DECAY


static func _to_local_point(world_pt: Vector3, info: Dictionary) -> Vector3:
	var yaw_rad: float = deg_to_rad(float(info["yaw_deg"]))
	var inv_basis := Basis(Vector3.UP, -yaw_rad)
	var bcenter: Vector3 = info["bounds_center_local"]
	return inv_basis * (world_pt - (info["pos"] as Vector3)) - bcenter


static func _ray_hits_any_wall(
	origin: Vector3,
	dir: Vector3,
	max_dist: float,
	infos: Array[Dictionary]
) -> bool:
	for info: Dictionary in infos:
		if not bool(info.get("provides_wall_cover", false)):
			continue
		var yaw_rad: float = deg_to_rad(float(info["yaw_deg"]))
		var inv_basis := Basis(Vector3.UP, -yaw_rad)
		var bcenter: Vector3 = info["bounds_center_local"]
		var local_o: Vector3 = inv_basis * (origin - (info["pos"] as Vector3)) - bcenter
		var local_d: Vector3 = inv_basis * dir
		var half: Vector3 = (info["bounds_size"] as Vector3) * 0.5 + Vector3(0.12, 0.12, 0.12)
		if _ray_aabb_hit(local_o, local_d, half, max_dist):
			return true
	return false


static func _ray_aabb_hit(origin: Vector3, dir: Vector3, half: Vector3, max_dist: float) -> bool:
	var t_min: float = 0.0
	var t_max: float = max_dist
	for axis: int in range(3):
		var o: float = origin[axis]
		var d: float = dir[axis]
		var h: float = half[axis]
		if absf(d) < 1.0e-6:
			if o < -h or o > h:
				return false
		else:
			var inv_d: float = 1.0 / d
			var t1: float = (-h - o) * inv_d
			var t2: float = (h - o) * inv_d
			if t1 > t2:
				var tmp: float = t1
				t1 = t2
				t2 = tmp
			t_min = maxf(t_min, t1)
			t_max = minf(t_max, t2)
			if t_min > t_max:
				return false
	return t_max >= 0.0 and t_min <= max_dist
