extends RefCounted
## RoadNetworkBuilder — runtime side of the baked Purdue road network.
##
## Data is produced offline by tools/map/bake_roads.py into res://data/purdue/roads/:
##   index.json            chunk list, layer names, stats
##   chunk_<cx>_<cz>.bin   meshes per 160 m chunk (OsmCampusLoader.CHUNK_SIZE_M grid)
##   graph.json            nodes / chains / junctions / strokes / street signs for traffic + AI
##
## Chunk file: "QRDZ", u32 uncompressed size, gzip(QRD1 payload). QRD1 (little endian):
##   "QRD1", u32 version, u32 layer_count,
##   layer_count x { u32 layer_id, u32 vertex_count, u32 index_count, f32 aabb_min[3], f32 aabb_max[3] },
##   then per layer: pos f32[3vc], nrm f32[3vc], uv f32[2vc], uv2 f32[2vc], idx u32[ic].
##   Positions are relative to the chunk centre ((cx+0.5)*160, 0, (cz+0.5)*160).
## Layers: 0 asphalt, 1 curbs, 2 markings_white, 3 markings_yellow, 4 crosswalks, 5 bridge_deck, 6 bridge_struct.
##
## build() returns the "RoadNetwork" root (procgen/roads/RoadStreamer.gd) which streams chunks around the
## camera (prime_at_position / force_update_streaming for captures). Draped layers (asphalt, markings,
## crosswalks) are lifted a few cm in the bake and pulled towards the camera by a view-distance depth bias
## in their shaders (see shaders/draped_surface.gdshader). All fading is opaque ordered dither.

const DATA_DIR: String = "res://data/purdue/roads/"
const STREAMER_PATH: String = "res://procgen/roads/RoadStreamer.gd"

static var _graph: Dictionary = {}
static var _graph_loaded: bool = false
static var _index: Dictionary = {}


static func clear_cache() -> void:
	_graph = {}
	_graph_loaded = false
	_index = {}
	_route_ready = false
	_route_chains = []
	_route_adj = {}
	_route_node_xz = {}


static func is_available() -> bool:
	return FileAccess.file_exists(DATA_DIR + "index.json")


## Returns the "RoadNetwork" node (already added to parent when parent != null). Chunks stream in around
## the active camera; call prime_at_position(pos) on it for synchronous loads.
static func build(parent: Node3D) -> Node3D:
	var streamer_script: GDScript = load(STREAMER_PATH)
	var root: Node3D = streamer_script.new()
	root.name = "RoadNetwork"
	var index: Dictionary = _load_index()
	if index.get("chunks", []).is_empty():
		push_warning("RoadNetworkBuilder: no baked road chunks in %s (run tools/map/bake_roads.py)" % DATA_DIR)
	root.call("setup", index, get_graph(), DATA_DIR)
	if parent != null:
		parent.add_child(root)
	return root


static func _load_index() -> Dictionary:
	if not _index.is_empty():
		return _index
	var path: String = DATA_DIR + "index.json"
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		_index = parsed
	return _index


## { layer_id: Array (Mesh.ARRAY_MAX arrays) } for one chunk file (used by tests/tools).
static func _read_chunk(path: String) -> Dictionary:
	var streamer_script: GDScript = load(STREAMER_PATH)
	return streamer_script.call("read_chunk", path)


# -----------------------------------------------------------------------------------------------------------
# Graph / splines for traffic + AI
# -----------------------------------------------------------------------------------------------------------
static func get_graph() -> Dictionary:
	if _graph_loaded:
		return _graph
	_graph_loaded = true
	var path: String = DATA_DIR + "graph.json"
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			_graph = parsed
	return _graph


static func _is_drivable_stroke(s: Dictionary) -> bool:
	var service: String = str(s.get("service", ""))
	if service == "parking_aisle" or service == "driveway":
		return false
	if int(s.get("layer", 0)) < 0:
		return false
	return true


static func _pts_to_vec3(pts: Variant) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if not (pts is Array):
		return out
	var arr: Array = pts
	out.resize(arr.size())
	for i: int in range(arr.size()):
		var p: Array = arr[i]
		out[i] = Vector3(float(p[0]), float(p[1]), float(p[2]))
	return out


## Centre lines (draped Y = asphalt surface) of drivable roads, merged through junctions into long strokes.
static func get_drivable_road_splines(min_length_m: float = 35.0) -> Array[PackedVector3Array]:
	var safe_min: float = maxf(0.0, min_length_m if is_finite(min_length_m) else 35.0)
	var out: Array[PackedVector3Array] = []
	var strokes: Array = get_graph().get("strokes", [])
	for sv: Variant in strokes:
		if not (sv is Dictionary):
			continue
		var s: Dictionary = sv
		if not _is_drivable_stroke(s) or float(s.get("length", 0.0)) < safe_min:
			continue
		var pts: PackedVector3Array = _pts_to_vec3(s.get("pts", []))
		if pts.size() >= 2:
			out.append(pts)
	return out


## Legacy-compatible dictionary (see OsmGroundAndRoadsLegacy.get_road_splines): StringName id -> {id,
## display_name, points, start, end, width, lanes, drivable, is_pedestrian_mall, elevation_y, length_m}.
static func get_road_splines() -> Dictionary:
	var out: Dictionary = {}
	var strokes: Array = get_graph().get("strokes", [])
	for sv: Variant in strokes:
		if not (sv is Dictionary):
			continue
		var s: Dictionary = sv
		if not _is_drivable_stroke(s):
			continue
		var length_m: float = float(s.get("length", 0.0))
		if length_m < 20.0:
			continue
		var pts: PackedVector3Array = _pts_to_vec3(s.get("pts", []))
		if pts.size() < 2:
			continue
		var key: StringName = StringName("road_stroke_%d" % int(s.get("id", out.size())))
		var disp: String = str(s.get("name", ""))
		if disp.is_empty() or disp == "<null>":
			disp = String(key)
		var y_sum: float = 0.0
		for p: Vector3 in pts:
			y_sum += p.y
		out[key] = {
			"id": key,
			"display_name": disp,
			"points": pts,
			"start": pts[0],
			"end": pts[pts.size() - 1],
			"width": float(s.get("width", 6.0)),
			"lanes": int(s.get("lanes", 2)),
			"drivable": true,
			"is_pedestrian_mall": false,
			"elevation_y": y_sum / float(pts.size()),
			"length_m": length_m,
			"oneway": int(s.get("oneway", 0)),
			"road_class": str(s.get("class", "")),
		}
	return out


# -----------------------------------------------------------------------------------------------------------
# Routing: A* over the baked chain graph (graph.json chains: a/b node ids, pts centreline with asphalt Y,
# oneway 1 = a->b only, -1 = b->a only). Parking aisles, driveways and tunnels are not routable.
# -----------------------------------------------------------------------------------------------------------
static var _route_chains: Array = []  # [{pts: PackedVector3Array, cum: PackedFloat32Array, a, b, ow, len}]
static var _route_adj: Dictionary = {}  # node id -> Array[[chain_idx, other_node, forward(bool)]]
static var _route_node_xz: Dictionary = {}  # node id -> Vector2
static var _route_ready: bool = false


static func _ensure_route_graph() -> bool:
	if _route_ready:
		return not _route_chains.is_empty()
	_route_ready = true
	_route_chains = []
	_route_adj = {}
	_route_node_xz = {}
	for cv: Variant in get_graph().get("chains", []):
		if not (cv is Dictionary):
			continue
		var c: Dictionary = cv
		var service: String = str(c.get("service", ""))
		if service == "parking_aisle" or service == "driveway" or int(c.get("layer", 0)) < 0:
			continue
		var pts: PackedVector3Array = _pts_to_vec3(c.get("pts", []))
		if pts.size() < 2:
			continue
		var cum: PackedFloat32Array = PackedFloat32Array()
		cum.resize(pts.size())
		cum[0] = 0.0
		for i: int in range(1, pts.size()):
			cum[i] = cum[i - 1] + pts[i].distance_to(pts[i - 1])
		var a: int = int(c.get("a", -1))
		var b: int = int(c.get("b", -1))
		var ow: int = int(c.get("oneway", 0))
		var ci: int = _route_chains.size()
		_route_chains.append({"pts": pts, "cum": cum, "a": a, "b": b, "ow": ow, "len": cum[pts.size() - 1]})
		_route_node_xz[a] = Vector2(pts[0].x, pts[0].z)
		_route_node_xz[b] = Vector2(pts[pts.size() - 1].x, pts[pts.size() - 1].z)
		if not _route_adj.has(a):
			_route_adj[a] = []
		if not _route_adj.has(b):
			_route_adj[b] = []
		(_route_adj[a] as Array).append([ci, b, true])
		(_route_adj[b] as Array).append([ci, a, false])
	return not _route_chains.is_empty()


## Nearest point on any routable chain (XZ distance): [chain_idx, distance_along, xz_distance] or [].
static func _snap_to_chain(p: Vector3) -> Array:
	var q: Vector2 = Vector2(p.x, p.z)
	var best: Array = []
	var best_d2: float = INF
	for ci: int in range(_route_chains.size()):
		var c: Dictionary = _route_chains[ci]
		var pts: PackedVector3Array = c["pts"]
		var cum: PackedFloat32Array = c["cum"]
		for i: int in range(pts.size() - 1):
			var a2: Vector2 = Vector2(pts[i].x, pts[i].z)
			var b2: Vector2 = Vector2(pts[i + 1].x, pts[i + 1].z)
			var ab: Vector2 = b2 - a2
			var l2: float = ab.length_squared()
			var t: float = 0.0 if l2 < 1e-9 else clampf((q - a2).dot(ab) / l2, 0.0, 1.0)
			var d2: float = q.distance_squared_to(a2 + ab * t)
			if d2 < best_d2:
				best_d2 = d2
				best = [ci, cum[i] + (cum[i + 1] - cum[i]) * t, 0.0]
	if not best.is_empty():
		best[2] = sqrt(best_d2)
	return best


## Sub-polyline of chain ci between distances s0 and s1 (s1 < s0 gives reversed direction).
static func _chain_slice(ci: int, s0: float, s1: float) -> PackedVector3Array:
	var c: Dictionary = _route_chains[ci]
	var pts: PackedVector3Array = c["pts"]
	var cum: PackedFloat32Array = c["cum"]
	var out: PackedVector3Array = PackedVector3Array()
	var lo: float = minf(s0, s1)
	var hi: float = maxf(s0, s1)
	out.append(_chain_point(ci, lo))
	for i: int in range(pts.size()):
		if cum[i] > lo + 1e-3 and cum[i] < hi - 1e-3:
			out.append(pts[i])
	out.append(_chain_point(ci, hi))
	if s1 < s0:
		out.reverse()
	return out


static func _chain_point(ci: int, s: float) -> Vector3:
	var c: Dictionary = _route_chains[ci]
	var pts: PackedVector3Array = c["pts"]
	var cum: PackedFloat32Array = c["cum"]
	var i: int = cum.bsearch(s)  # first index with cum >= s
	if i <= 0:
		return pts[0]
	if i >= pts.size():
		return pts[pts.size() - 1]
	var seg: float = cum[i] - cum[i - 1]
	var t: float = 0.0 if seg < 1e-6 else (s - cum[i - 1]) / seg
	return pts[i - 1].lerp(pts[i], t)


static func _can_travel(ci: int, forward: bool, respect_oneway: bool) -> bool:
	if not respect_oneway:
		return true
	var ow: int = int((_route_chains[ci] as Dictionary)["ow"])
	return ow == 0 or (ow == 1 and forward) or (ow == -1 and not forward)


## Drivable route between two world positions along the road graph: from/to are snapped to the nearest
## routable chain, A* (respecting one-ways; falls back to ignoring them if no legal route exists) and the
## centreline is returned densified to <= 5 m spacing with Y = asphalt surface. Empty array on failure.
static func get_road_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not _ensure_route_graph():
		return PackedVector3Array()
	var sa: Array = _snap_to_chain(from)
	var sb: Array = _snap_to_chain(to)
	if sa.is_empty() or sb.is_empty():
		return PackedVector3Array()
	var raw: PackedVector3Array = _route(sa, sb, true)
	if raw.is_empty():
		raw = _route(sa, sb, false)
	if raw.is_empty():
		return raw
	return _densify(raw, 5.0)


static func _route(sa: Array, sb: Array, respect_oneway: bool) -> PackedVector3Array:
	var ca: int = sa[0]
	var cb: int = sb[0]
	var s_a: float = sa[1]
	var s_b: float = sb[1]
	var chain_a: Dictionary = _route_chains[ca]
	var chain_b: Dictionary = _route_chains[cb]
	var goal_xz: Vector2 = Vector2(_chain_point(cb, s_b).x, _chain_point(cb, s_b).z)
	# Direct along the same chain.
	var best_cost: float = INF
	var best_direct: bool = false
	if ca == cb and _can_travel(ca, s_b >= s_a, respect_oneway):
		best_cost = absf(s_b - s_a)
		best_direct = true
	# Goal entries: reaching node X of chain_b, then the remaining cost along it.
	var goal_extra: Dictionary = {}  # node -> cost from node to target point
	if _can_travel(cb, true, respect_oneway):
		goal_extra[int(chain_b["a"])] = s_b
	if _can_travel(cb, false, respect_oneway):
		var gb: int = int(chain_b["b"])
		var ex: float = float(chain_b["len"]) - s_b
		goal_extra[gb] = minf(ex, float(goal_extra.get(gb, INF)))
	# Sources.
	var g: Dictionary = {}
	var prev: Dictionary = {}  # node -> [prev_node, chain_idx, forward] ; start nodes -> [-1]
	var heap: Array = []  # binary heap of [f, node]
	if _can_travel(ca, false, respect_oneway):
		var na: int = int(chain_a["a"])
		g[na] = s_a
		prev[na] = [-1, ca, false]
		_heap_push(heap, [s_a + _h(na, goal_xz), na])
	if _can_travel(ca, true, respect_oneway):
		var nb: int = int(chain_a["b"])
		var cst: float = float(chain_a["len"]) - s_a
		if cst < float(g.get(nb, INF)):
			g[nb] = cst
			prev[nb] = [-1, ca, true]
			_heap_push(heap, [cst + _h(nb, goal_xz), nb])
	var best_goal_node: int = -1
	var closed: Dictionary = {}
	while not heap.is_empty():
		var top: Array = _heap_pop(heap)
		var f: float = top[0]
		var n: int = top[1]
		if f >= best_cost:
			break
		if closed.has(n):
			continue
		closed[n] = true
		var gn: float = g[n]
		if goal_extra.has(n) and gn + float(goal_extra[n]) < best_cost:
			best_cost = gn + float(goal_extra[n])
			best_goal_node = n
			best_direct = false
		for ev: Variant in _route_adj.get(n, []):
			var e: Array = ev
			var ci: int = e[0]
			var m: int = e[1]
			var fwd: bool = e[2]
			if not _can_travel(ci, fwd, respect_oneway):
				continue
			var ng: float = gn + float((_route_chains[ci] as Dictionary)["len"])
			if ng < float(g.get(m, INF)):
				g[m] = ng
				prev[m] = [n, ci, fwd]
				_heap_push(heap, [ng + _h(m, goal_xz), m])
	if best_cost == INF:
		return PackedVector3Array()
	if best_direct:
		return _chain_slice(ca, s_a, s_b)
	# Reconstruct: start slice, chain traversals, end slice.
	var seq: Array = []
	var cur: int = best_goal_node
	while true:
		var pr: Array = prev[cur]
		if int(pr[0]) == -1:
			break
		seq.push_front(pr)
		cur = int(pr[0])
	var first: Array = prev[cur]
	var out: PackedVector3Array = PackedVector3Array()
	out.append_array(_chain_slice(ca, s_a, float(chain_a["len"]) if bool(first[2]) else 0.0))
	for pr: Array in seq:
		var ci: int = pr[1]
		var L: float = float((_route_chains[ci] as Dictionary)["len"])
		out.append_array(_chain_slice(ci, 0.0, L) if bool(pr[2]) else _chain_slice(ci, L, 0.0))
	var na_b: int = int(chain_b["a"])
	var from_a_cost: float = s_b if _can_travel(cb, true, respect_oneway) else INF
	var from_b_cost: float = float(chain_b["len"]) - s_b if _can_travel(cb, false, respect_oneway) else INF
	var end_from_a: bool = best_goal_node == na_b and (na_b != int(chain_b["b"]) or from_a_cost <= from_b_cost)
	if end_from_a:
		out.append_array(_chain_slice(cb, 0.0, s_b))
	else:
		out.append_array(_chain_slice(cb, float(chain_b["len"]), s_b))
	return out


static func _h(n: int, goal_xz: Vector2) -> float:
	return (_route_node_xz.get(n, goal_xz) as Vector2).distance_to(goal_xz)


static func _densify(raw: PackedVector3Array, max_step: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for p: Vector3 in raw:
		if out.is_empty():
			out.append(p)
			continue
		var last: Vector3 = out[out.size() - 1]
		var d: float = last.distance_to(p)
		if d < 0.05:
			continue
		var steps: int = int(ceil(d / max_step))
		for k: int in range(1, steps + 1):
			out.append(last.lerp(p, float(k) / float(steps)))
	return out


static func _heap_push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i: int = heap.size() - 1
	while i > 0:
		var p: int = (i - 1) >> 1
		if float(heap[p][0]) <= float(item[0]):
			break
		heap[i] = heap[p]
		i = p
	heap[i] = item


static func _heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	var n: int = heap.size()
	var i: int = 0
	while true:
		var l: int = 2 * i + 1
		if l >= n:
			break
		var r: int = l + 1
		var c: int = r if r < n and float(heap[r][0]) < float(heap[l][0]) else l
		if float(heap[c][0]) >= float(last[0]):
			break
		heap[i] = heap[c]
		i = c
	heap[i] = last
	return top
