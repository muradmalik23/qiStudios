extends RefCounted
## Social spots for the pedestrian crowd: bench seats, lawn spots, mall areas.
## No class_name. Preloaded by world/PedestrianCrowdManager.gd.
##
## Bench seats are found in the live world. The builders place benches as MultiMeshInstance3D nodes named
## "*Bench*" (OsmStreetLifePopulator "MMI_CampusBenches", PropDensityPopulator), as "CampusBench" nodes
## (PropBuilder.build_bench), or as nodes in group "benches"/"bench". The bench mesh faces local +Z (backrest
## at -Z), its seat is ~0.46 m high and 1.7 m wide, so each bench gives 2 seats at local x = +-0.45.
## If the world has no benches (headless tests, or before props stream in), synthetic seats go on the
## edges of plazas and next to door POIs. Those are used with the sit_ground pose, so nobody sits on air.
## Lawns come from OsmCampusLoader plazas_and_lawns (kind grass / park_mall). Every lawn spot is checked
## against building footprints, roads, trees and the walk graph.

const CELL: float = 48.0
const SEAT_X: float = 0.45
const SEAT_Z: float = -0.02
const LAWN_KINDS: Array[String] = ["grass", "park_mall"]

var loader: Script = null
var graph: RefCounted = null

# seats (SoA)
var seat_pos := PackedVector3Array()   # rig root on the ground under the seat centre
var seat_yaw := PackedFloat32Array()   # rig yaw (rig faces local -Z) = facing away from the backrest
var seat_kind := PackedByteArray()     # 0 bench, 1 synthetic (sit on the ground / steps)
var seat_occ := PackedInt32Array()     # agent index or -1
var seat_node := PackedInt32Array()    # nearest walk-graph node
var seat_src := PackedInt64Array()     # instance id of the bench node / MultiMesh (0 = synthetic); stale once freed
var _cur_src: int = 0
var _seat_grid: Dictionary = {}        # Vector2i -> PackedInt32Array
var _seen_benches: Dictionary = {}     # instance id / key -> true
var bench_seats: int = 0
var synthetic_seats: int = 0

# lawns
var _lawn_outer: Array[PackedVector2Array] = []
var _lawn_holes: Array = []
var _lawn_aabb: Array[Rect2] = []
var _lawn_mall := PackedByteArray()
var _lawn_grid: Dictionary = {}
var _tree_grid: Dictionary = {}
var _mall_centres: Array[Vector2] = []
var _trees := PackedVector2Array()


func setup(p_graph: RefCounted, p_loader: Script) -> void:
	graph = p_graph
	loader = p_loader
	_index_lawns()
	_index_trees()


static func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


func _grid_add(grid: Dictionary, c: Vector2i, idx: int) -> void:
	var arr: PackedInt32Array = grid.get(c, PackedInt32Array())
	arr.append(idx)
	grid[c] = arr


# ------------------------------------------------------------------------------------------------ benches

## Scan the world for benches. Can be called again later (props stream in per chunk); a bench is only
## added once. Returns the number of new bench seats.
func scan_world_benches(world: Node) -> int:
	if world == null or not is_instance_valid(world):
		return 0
	var added: int = 0

	for n: Node in world.find_children("*", "MultiMeshInstance3D", true, false):
		if not String(n.name).to_lower().contains("bench"):
			continue
		var mmi: MultiMeshInstance3D = n
		var key: int = mmi.get_instance_id()
		if _seen_benches.has(key) or mmi.multimesh == null or not mmi.is_inside_tree():
			continue
		_seen_benches[key] = true
		var mm: MultiMesh = mmi.multimesh
		var cnt: int = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		var gt: Transform3D = mmi.global_transform
		_cur_src = key
		for k: int in range(cnt):
			added += _add_bench(gt * mm.get_instance_transform(k))
	var singles: Array[Node] = world.find_children("CampusBench*", "Node3D", true, false)
	if world.is_inside_tree():
		singles.append_array(world.get_tree().get_nodes_in_group(&"benches"))
		singles.append_array(world.get_tree().get_nodes_in_group(&"bench"))
	for s: Node in singles:
		if not (s is Node3D) or not (s as Node3D).is_inside_tree():
			continue
		var key2: int = s.get_instance_id()
		if _seen_benches.has(key2):
			continue
		_seen_benches[key2] = true
		_cur_src = key2
		added += _add_bench((s as Node3D).global_transform)
	_cur_src = 0
	bench_seats += added
	return added


# Incremental (time-sliced) bench scan: a node walk spread over frames so a rescan never costs a frame
# spike (the one-shot find_children over the whole world takes ~25 ms). Roots can be queued at any time
# (the whole world, or a streamed-in chunk root).
var _scan_stack: Array = []
var _scan_mm: MultiMesh = null          # bench MultiMesh being consumed instance by instance
var _scan_mm_gt := Transform3D()
var _scan_mm_k: int = 0
var _scan_mm_n: int = 0
const SCAN_BENCH_COST: int = 10         # one bench instance (2 nearest_node lookups) ~ 10 plain nodes
var _scan_skip: Node = null
var _scan_added: int = 0
var _scan_groups: bool = false
var scan_nodes_visited: int = 0


func scan_async_add(root: Node, skip: Node = null, with_groups: bool = true) -> void:
	if root == null or not is_instance_valid(root):
		return
	_scan_stack.append(root)
	if skip != null:
		_scan_skip = skip
	if with_groups:
		_scan_groups = true


func scan_async_running() -> bool:
	return not _scan_stack.is_empty() or _scan_groups or _scan_mm != null


## Visit at most max_nodes queued nodes (count-based, so it is deterministic). Returns -1 while work
## remains, else the bench seats added by the finished scan.
func scan_async_step(max_nodes: int, tree: SceneTree = null) -> int:
	if _scan_stack.is_empty() and not _scan_groups:
		return 0
	var k: int = 0
	while _scan_mm != null and k < max_nodes:
		if _scan_mm_k >= _scan_mm_n:
			_scan_mm = null
			_cur_src = 0
			break
		_scan_added += _add_bench(_scan_mm_gt * _scan_mm.get_instance_transform(_scan_mm_k))
		_scan_mm_k += 1
		k += SCAN_BENCH_COST
	while _scan_mm == null and not _scan_stack.is_empty() and k < max_nodes:
		var v: Variant = _scan_stack.pop_back()
		if not is_instance_valid(v):
			continue
		var nd: Node = v
		if nd == _scan_skip or not nd.is_inside_tree():
			continue
		if nd is MultiMeshInstance3D:
			_scan_mmi(nd as MultiMeshInstance3D)
		elif nd is Node3D and String(nd.name).begins_with("CampusBench"):
			_scan_single(nd as Node3D)
		for c: Node in nd.get_children():
			_scan_stack.append(c)
		k += 1
	scan_nodes_visited += k
	if not _scan_stack.is_empty() or _scan_mm != null:
		return -1
	if _scan_groups:
		_scan_groups = false
		if tree != null:
			for g: StringName in [&"benches", &"bench"]:
				for s: Node in tree.get_nodes_in_group(g):
					if s is Node3D and (s as Node3D).is_inside_tree():
						_scan_single(s as Node3D)
	var a: int = _scan_added
	_scan_added = 0
	bench_seats += a
	return a


func _scan_mmi(mmi: MultiMeshInstance3D) -> void:
	if not String(mmi.name).to_lower().contains("bench"):
		return
	var key: int = mmi.get_instance_id()
	if _seen_benches.has(key) or mmi.multimesh == null:
		return
	_seen_benches[key] = true
	var mm: MultiMesh = mmi.multimesh
	# consumed a few instances per step (see scan_async_step); the walk pauses until it's done
	_scan_mm = mm
	_scan_mm_n = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	_scan_mm_k = 0
	_scan_mm_gt = mmi.global_transform
	_cur_src = key


func _scan_single(s: Node3D) -> void:
	var key: int = s.get_instance_id()
	if _seen_benches.has(key):
		return
	_seen_benches[key] = true
	_cur_src = key
	_scan_added += _add_bench(s.global_transform)
	_cur_src = 0


func _add_bench(t: Transform3D) -> int:
	var b: Basis = t.basis.orthonormalized()
	var fwd: Vector3 = b.z   # bench front (+Z local)
	if Vector2(fwd.x, fwd.z).length_squared() < 0.25:
		return 0   # tipped-over / odd transform
	var yaw: float = _yaw_facing(fwd)   # rig faces its local -Z; make that the bench front (+Z)
	var n: int = 0
	for sx: float in [-SEAT_X, SEAT_X]:
		var p: Vector3 = t.origin + b.x * sx + b.z * SEAT_Z
		p.y = t.origin.y
		if _add_seat(p, yaw, 0):
			n += 1
	return n


## Rig yaw so the rig (which faces local -Z) looks along `dir` in xz.
static func _yaw_facing(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


func _add_seat(p: Vector3, yaw: float, kind: int) -> bool:
	var node: int = -1
	if graph != null:
		node = int(graph.call(&"nearest_node", p, 14.0))
	if node < 0:
		return false
	var idx: int = seat_pos.size()
	seat_pos.append(p)
	seat_yaw.append(yaw)
	seat_kind.append(kind)
	seat_occ.append(-1)
	seat_node.append(node)
	seat_src.append(_cur_src)
	_grid_add(_seat_grid, _cell(p.x, p.z), idx)
	return true


## Fallback seats when the world has no bench props: plaza edges (sit on the steps/kerb) and spots beside
## door POIs, facing the walkway. kind = 1 (agents use sit_ground there).
func build_synthetic_seats(poi_nodes: PackedInt32Array, max_seats: int = 900) -> int:
	if graph == null:
		return 0
	var nodes: PackedVector3Array = graph.get(&"nodes")
	var adj: Array = graph.get(&"adj")
	var made: int = 0
	if loader != null:
		for pl: Dictionary in loader.call(&"get_all_plazas_and_lawns"):
			if made >= max_seats:
				break
			if str(pl.get("kind", "")) != "plaza":
				continue
			var ring: PackedVector2Array = pl.get("outer_ring", PackedVector2Array())
			var c2: Vector2 = pl.get("center_vec2", Vector2.ZERO)
			var step: int = maxi(1, ring.size() / 8)
			for k: int in range(0, ring.size(), step):
				var e: Vector2 = ring[k].lerp(c2, 0.12)   # just inside the plaza edge
				if _blocked(e, 0.8):
					continue
				var dir := Vector3(c2.x - e.x, 0.0, c2.y - e.y)
				if dir.length_squared() < 0.01:
					continue
				if _add_seat(Vector3(e.x, _ground(e), e.y), _yaw_facing(dir.normalized()), 1):
					made += 1
	for pn: int in poi_nodes:
		if made >= max_seats:
			break
		var nb: PackedInt32Array = adj[pn]
		if nb.is_empty():
			continue
		var a: Vector3 = nodes[pn]
		var b: Vector3 = nodes[nb[0]]
		var d := Vector2(b.x - a.x, b.z - a.z)
		if d.length_squared() < 0.01:
			continue
		d = d.normalized()
		for side: float in [1.0, -1.0]:
			var perp := Vector2(-d.y, d.x) * side
			var s2: Vector2 = Vector2(a.x, a.z) + d * 2.5 + perp * 2.2
			if _blocked(s2, 0.8):
				continue
			if _add_seat(Vector3(s2.x, _ground(s2), s2.y), _yaw_facing(Vector3(-perp.x, 0.0, -perp.y)), 1):
				made += 1
				break
	synthetic_seats += made
	return made


func seat_count() -> int:
	return seat_pos.size()


## Closest free seat within r of p, or -1.
func find_free_seat(p: Vector3, r: float, allow_synthetic: bool = true) -> int:
	var best: int = -1
	var bd: float = r * r
	var c0: Vector2i = _cell(p.x - r, p.z - r)
	var c1: Vector2i = _cell(p.x + r, p.z + r)
	for cx: int in range(c0.x, c1.x + 1):
		for cz: int in range(c0.y, c1.y + 1):
			var arr: PackedInt32Array = _seat_grid.get(Vector2i(cx, cz), PackedInt32Array())
			for s: int in arr:
				if seat_occ[s] >= 0 or (not allow_synthetic and seat_kind[s] == 1):
					continue
				if not seat_valid(s):
					continue
				var q: Vector3 = seat_pos[s]
				var d2: float = (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
				if d2 < bd:
					bd = d2
					best = s
	return best


## False when the bench prop this seat came from has been freed (prop chunk streamed out).
func seat_valid(s: int) -> bool:
	if s < 0 or s >= seat_src.size():
		return false
	var src: int = seat_src[s]
	if src == 0:
		return true
	var o: Object = instance_from_id(src)
	return o != null and is_instance_valid(o) and (o as Node).is_inside_tree()


func occupy(s: int, agent: int) -> void:
	if s >= 0 and s < seat_occ.size():
		seat_occ[s] = agent


## True when the straight line a->b stays out of building footprints (sampled every ~2.5 m).
func line_clear(a: Vector2, b: Vector2) -> bool:
	var n: int = maxi(1, ceili(a.distance_to(b) / 0.75))   # fine enough not to step over small footprints (Bell Tower)
	for k: int in range(1, n + 1):
		if _blocked(a.lerp(b, float(k) / float(n)), 0.3):
			return false
	return true


func release_seat(s: int, agent: int) -> void:
	if s >= 0 and s < seat_occ.size() and seat_occ[s] == agent:
		seat_occ[s] = -1


# ------------------------------------------------------------------------------------------------ lawns

func _index_lawns() -> void:
	if loader == null or not _has(loader, "get_all_plazas_and_lawns"):
		return
	for pl: Dictionary in loader.call(&"get_all_plazas_and_lawns"):
		var kind: String = str(pl.get("kind", ""))
		if not LAWN_KINDS.has(kind):
			continue
		var area: float = float(pl.get("area_m2", 0.0))
		if area < 120.0:
			continue   # verges / tiny strips
		var idx: int = _lawn_outer.size()
		var bb: Rect2 = pl.get("aabb_xz", Rect2())
		_lawn_outer.append(pl.get("outer_ring", PackedVector2Array()))
		_lawn_holes.append(pl.get("hole_rings", []))
		_lawn_aabb.append(bb)
		_lawn_mall.append(1 if kind == "park_mall" else 0)
		if kind == "park_mall":
			_mall_centres.append(pl.get("center_vec2", bb.get_center()))
		var c0: Vector2i = _cell(bb.position.x, bb.position.y)
		var c1: Vector2i = _cell(bb.end.x, bb.end.y)
		for cx: int in range(c0.x, c1.x + 1):
			for cz: int in range(c0.y, c1.y + 1):
				_grid_add(_lawn_grid, Vector2i(cx, cz), idx)


func _index_trees() -> void:
	if loader == null or not _has(loader, "get_trees"):
		return
	var trees: PackedVector2Array = loader.call(&"get_trees")
	for k: int in range(trees.size()):
		_grid_add(_tree_grid, _cell(trees[k].x, trees[k].y), k)
	_trees = trees


func lawn_count() -> int:
	return _lawn_outer.size()


## True when p is on (or within `pad` m of) a named mall (Memorial / Purdue / Centennial / Stadium Mall).
func near_mall(p: Vector3, pad: float = 40.0) -> bool:
	for c: Vector2 in _mall_centres:
		if Vector2(p.x - c.x, p.z - c.y).length() < 110.0 + pad:
			return true
	return false


## Index of the lawn polygon containing xz, or -1.
func lawn_at(xz: Vector2) -> int:
	var arr: PackedInt32Array = _lawn_grid.get(_cell(xz.x, xz.y), PackedInt32Array())
	for li: int in arr:
		if not _lawn_aabb[li].has_point(xz):
			continue
		if _inside(xz, li):
			return li
	return -1


func _inside(xz: Vector2, li: int) -> bool:
	if loader != null and _has(loader, "is_point_inside_polygon_xz"):
		return bool(loader.call(&"is_point_inside_polygon_xz", xz, _lawn_outer[li], _lawn_holes[li]))
	return Geometry2D.is_point_in_polygon(xz, _lawn_outer[li])


## Random valid lawn spot within r of p: {pos: Vector3 (ground), lawn: int, mall: bool} or {}.
## Deterministic for a given rng state.
func sample_lawn(p: Vector3, r: float, rng: RandomNumberGenerator, tries: int = 8) -> Dictionary:
	var cands: PackedInt32Array = PackedInt32Array()
	var c0: Vector2i = _cell(p.x - r, p.z - r)
	var c1: Vector2i = _cell(p.x + r, p.z + r)
	var seen: Dictionary = {}
	var area := Rect2(p.x - r, p.z - r, 2.0 * r, 2.0 * r)
	for cx: int in range(c0.x, c1.x + 1):
		for cz: int in range(c0.y, c1.y + 1):
			for li: int in (_lawn_grid.get(Vector2i(cx, cz), PackedInt32Array()) as PackedInt32Array):
				if not seen.has(li) and _lawn_aabb[li].intersects(area):
					seen[li] = true
					cands.append(li)
	if cands.is_empty():
		return {}
	for _t: int in range(tries):
		var li2: int = cands[rng.randi_range(0, cands.size() - 1)]
		var bb: Rect2 = _lawn_aabb[li2].intersection(area)
		if bb.size.x < 1.0 or bb.size.y < 1.0:
			continue
		var xz := Vector2(rng.randf_range(bb.position.x, bb.end.x), rng.randf_range(bb.position.y, bb.end.y))
		if not _inside(xz, li2):
			continue
		if not is_lawn_spot_ok(xz):
			continue
		return {"pos": Vector3(xz.x, _ground(xz), xz.y), "lawn": li2, "mall": _lawn_mall[li2] == 1}
	return {}


## A lawn spot must be clear of buildings (1.5 m), roads (1.5 m), tree trunks (1.6 m) and within 30 m of
## the walk graph (so the walk back is short).
func is_lawn_spot_ok(xz: Vector2) -> bool:
	if _blocked(xz, 1.5):
		return false
	if loader != null and _has(loader, "is_point_on_any_road") and bool(loader.call(&"is_point_on_any_road", xz, 1.5)):
		return false
	for k: int in (_tree_grid.get(_cell(xz.x, xz.y), PackedInt32Array()) as PackedInt32Array):
		if _trees[k].distance_squared_to(xz) < 1.6 * 1.6:
			return false
	# neighbouring cells for trees near a cell border
	for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for k2: int in (_tree_grid.get(_cell(xz.x, xz.y) + off, PackedInt32Array()) as PackedInt32Array):
			if _trees[k2].distance_squared_to(xz) < 1.6 * 1.6:
				return false
	if graph != null and int(graph.call(&"nearest_node", Vector3(xz.x, 0.0, xz.y), 30.0)) < 0:
		return false
	return true


func _blocked(xz: Vector2, margin: float) -> bool:
	if loader != null and _has(loader, "is_point_inside_any_building"):
		return bool(loader.call(&"is_point_inside_any_building", xz, margin))
	return false


func _ground(xz: Vector2) -> float:
	if loader != null and _has(loader, "get_ground_height"):
		return float(loader.call(&"get_ground_height", xz))
	return 0.0


var _has_cache: Dictionary = {}

func _has(scr: Script, fn: String) -> bool:
	if _has_cache.has(fn):
		return _has_cache[fn]
	var ok: bool = false
	for m: Dictionary in scr.get_script_method_list():
		if String(m.get("name", "")) == fn:
			ok = true
			break
	_has_cache[fn] = ok
	return ok
