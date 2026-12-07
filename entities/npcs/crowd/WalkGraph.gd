extends RefCounted
## Campus walk graph for the student crowd (client-local, cosmetic).
##
## Source priority:
##   1. Map's res://world/osm/CampusPathGraph.gd -> static get_walk_graph() -> {nodes, adj, poi}   (guarded load)
##   2. Fallback: built here from OsmCampusLoader.get_all_walkways() + generated sidewalks offset 4-6 m from
##      vehicle roads. Nodes are snapped/merged, edges that would cross a building footprint are dropped,
##      dangling ends/small islands are stitched with building-clear links, tiny islands are discarded.
## POIs = named academic / library / admin / union / recreation buildings and residence halls (OSM categories),
## anchored at their OSM entrances when present.
## A* pathing with a reusable binary heap (no per-query allocations of node-sized arrays).
##
## Usage: const WalkGraph := preload("res://entities/npcs/crowd/WalkGraph.gd")
##        var g = WalkGraph.get_shared()        # built once per process, cached
##        var path: PackedInt32Array = g.find_path(a, b)

const SELF_PATH: String = "res://entities/npcs/crowd/WalkGraph.gd"
const OSM_LOADER_PATH: String = "res://world/osm/OsmCampusLoader.gd"
const PATH_GRAPH_PATH: String = "res://world/osm/CampusPathGraph.gd"

const MERGE_R: float = 0.6            # walkway vertices closer than this are merged
const MAX_SEG: float = 8.0            # densify edges to at most this length
const SAMPLE_STEP: float = 1.5        # building-clearance sampling step along an edge
const EDGE_BLD_MARGIN: float = 0.4    # an edge must keep this far from every building footprint
const LATERAL_CLEAR_MARGIN: float = 1.4  # segments with this much room allow lateral spread of walkers
const JOIN_R: float = 9.0             # dangling-end stitching radius
const ISLAND_JOIN_R: float = 16.0     # island stitching radius
const MIN_COMPONENT: int = 40         # components smaller than this are discarded
const SIDEWALK_STEP: float = 9.0
const SIDEWALK_DUP_R: float = 3.5     # skip a generated sidewalk point if a real footway is this close
const GRID_CELL: float = 16.0
const BGRID_CELL: float = 24.0
const RGRID_CELL: float = 24.0

const WALK_HIGHWAYS: Array[String] = ["footway", "path", "pedestrian", "cycleway", "steps", "living_street", "track"]
const SIDEWALK_ROAD_HIGHWAYS: Array[String] = [
	"primary", "primary_link", "secondary", "secondary_link", "tertiary", "tertiary_link",
	"residential", "unclassified", "living_street",
]
const POI_ACADEMIC_CATS: Array[String] = [
	"academic", "library", "administration", "union_hospitality", "recreation", "arena", "civic_emergency", "commercial",
]
const POI_RESIDENCE_CATS: Array[String] = ["residence_hall"]

static var _shared: RefCounted = null

var nodes: PackedVector3Array = PackedVector3Array()
var adj: Array[PackedInt32Array] = []
var poi: Dictionary = {}               # key:String -> {node:int, pos:Vector3, kind:StringName, name:String, code:String}
var poi_keys: PackedStringArray = PackedStringArray()
var comp: PackedInt32Array = PackedInt32Array()   # component id per node (0 = largest)
var comp_sizes: PackedInt32Array = PackedInt32Array()
var source: String = ""
var node_kind: PackedByteArray = PackedByteArray()   # Map graph only: 0 footway, 1 sidewalk, 2 crosswalk, 3 plaza, 4 stairs
var build_ms: int = 0
var stats: Dictionary = {}

var _grid: Dictionary = {}             # Vector2i -> PackedInt32Array of node ids
var _clear: PackedByteArray = PackedByteArray()   # 0 unknown, 1 clear, 2 tight (per node, lazy)
var _edge_clear: Dictionary = {}       # int key -> bool (lazy)
var _loader: Script = null
var _bgrid: Dictionary = {}            # Vector2i -> Array[Dictionary] (buildings)
var _rgrid: Dictionary = {}            # Vector2i -> PackedVector4Array? -> Array of [a:Vector2, b:Vector2, half_w:float]

# A* scratch (sized to node count once).
var _g: PackedFloat32Array = PackedFloat32Array()
var _came: PackedInt32Array = PackedInt32Array()
var _seen: PackedInt32Array = PackedInt32Array()
var _done: PackedInt32Array = PackedInt32Array()
var _gen: int = 0
var _heap_f: PackedFloat32Array = PackedFloat32Array()
var _heap_n: PackedInt32Array = PackedInt32Array()
var _heap_size: int = 0


# ------------------------------------------------------------------------------------------------
# Construction
# ------------------------------------------------------------------------------------------------

static func get_shared() -> RefCounted:
	if _shared == null or not is_instance_valid(_shared):
		var scr: Script = load(SELF_PATH)
		var g: RefCounted = scr.new()
		g.call(&"build")
		_shared = g
	return _shared


static func clear_shared() -> void:
	_shared = null


func build() -> bool:
	var t0: int = Time.get_ticks_msec()
	var ok: bool = _try_map_graph()
	if not ok:
		ok = build_from_osm()
	build_ms = Time.get_ticks_msec() - t0
	stats["build_ms"] = build_ms
	return ok


func node_count() -> int:
	return nodes.size()


func edge_count() -> int:
	var e: int = 0
	for a: PackedInt32Array in adj:
		e += a.size()
	return e / 2


func is_valid() -> bool:
	return nodes.size() > 1


func _get_loader() -> Script:
	if _loader == null and ResourceLoader.exists(OSM_LOADER_PATH):
		_loader = load(OSM_LOADER_PATH) as Script
	return _loader


func _try_map_graph() -> bool:
	if not ResourceLoader.exists(PATH_GRAPH_PATH):
		return false
	var scr: Script = load(PATH_GRAPH_PATH) as Script
	if scr == null:
		return false
	var has_fn: bool = false
	for m: Dictionary in scr.get_script_method_list():
		if String(m.get("name", "")) == "get_walk_graph":
			has_fn = true
			break
	if not has_fn:
		return false
	var v: Variant = scr.call(&"get_walk_graph")
	if typeof(v) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = v
	var nv: Variant = d.get("nodes", null)
	var av: Variant = d.get("adj", null)
	if typeof(nv) != TYPE_PACKED_VECTOR3_ARRAY or typeof(av) != TYPE_ARRAY:
		return false
	var n_arr: PackedVector3Array = nv
	var a_arr: Array = av
	if n_arr.size() < 2 or a_arr.size() != n_arr.size():
		return false
	nodes = n_arr
	adj.clear()
	for item: Variant in a_arr:
		if typeof(item) == TYPE_PACKED_INT32_ARRAY:
			adj.append(item as PackedInt32Array)
		elif typeof(item) == TYPE_ARRAY:
			adj.append(PackedInt32Array(item as Array))
		else:
			adj.append(PackedInt32Array())
	_rebuild_grid()
	_compute_components()
	var kv: Variant = d.get("kind", null)
	node_kind = kv if typeof(kv) == TYPE_PACKED_BYTE_ARRAY else PackedByteArray()
	# Building grid for lateral-spread clearance (edge_has_room / point_hits_building). Map's graph has
	# entrance nodes right next to footprints, so walkers must not fan out sideways there.
	var L: Script = _get_loader()
	if L != null and bool(L.call(&"ensure_loaded")):
		_build_building_grid(L.call(&"get_all_buildings") as Array)
	poi.clear()
	var pv: Variant = d.get("poi", {})
	if typeof(pv) == TYPE_DICTIONARY:
		var pd: Dictionary = pv
		for k: Variant in pd.keys():
			var entry: Variant = pd[k]
			var idx: int = -1
			var kind: StringName = &"academic"
			var nm: String = str(k)
			var code: String = str(k)
			if typeof(entry) == TYPE_INT:
				idx = int(entry)
			elif typeof(entry) == TYPE_DICTIONARY:
				var ed: Dictionary = entry
				idx = int(ed.get("node", -1))
				kind = StringName(str(ed.get("kind", "academic")))
				nm = str(ed.get("name", nm))
				var bc: String = str(ed.get("building_code", ""))
				if bc != "":
					code = bc
			if kind == &"parking":
				continue   # students walk between buildings, not to car parks
			if idx >= 0 and idx < nodes.size():
				poi[str(k)] = {"node": idx, "pos": nodes[idx], "kind": kind, "name": nm, "code": code}
	if poi.is_empty():
		_build_pois_from_osm()
	poi_keys = PackedStringArray(poi.keys())
	_alloc_scratch()
	source = "campus_path_graph"
	stats = {"nodes": nodes.size(), "edges": edge_count(), "components": comp_sizes.size(),
		"largest_component": comp_sizes[0] if comp_sizes.size() > 0 else 0, "pois": poi.size(),
		"buildings_grid": not _bgrid.is_empty()}
	return true


## Build only from Map's CampusPathGraph (no OSM fallback). Used by tests; build() tries this first.
func build_from_map() -> bool:
	var t0: int = Time.get_ticks_msec()
	var ok: bool = _try_map_graph()
	build_ms = Time.get_ticks_msec() - t0
	stats["build_ms"] = build_ms
	return ok


func build_from_osm() -> bool:
	var L: Script = _get_loader()
	if L == null:
		push_warning("WalkGraph: OsmCampusLoader missing; no walk graph")
		return false
	if not bool(L.call(&"ensure_loaded")):
		return false
	nodes = PackedVector3Array()
	adj.clear()
	_grid.clear()
	_build_building_grid(L.call(&"get_all_buildings") as Array)
	_build_road_grid(L.call(&"get_all_roads") as Array)

	var walkways: Array = L.call(&"get_all_walkways") as Array
	var dropped_edges: int = 0
	var kept_edges: int = 0
	for wv: Variant in walkways:
		var w: Dictionary = wv
		if not WALK_HIGHWAYS.has(String(w.get("highway", "footway"))):
			continue
		var pts: PackedVector2Array = w.get("points", PackedVector2Array())
		for i: int in range(pts.size() - 1):
			var r: int = _add_densified_polyline_segment(pts[i], pts[i + 1], MERGE_R)
			kept_edges += r
			if r == 0:
				dropped_edges += 1
	var walk_nodes: int = nodes.size()

	# Generated sidewalks along vehicle roads (only where OSM has no footway already).
	var roads: Array = L.call(&"get_all_roads") as Array
	var sw_added: int = 0
	for rv: Variant in roads:
		var road: Dictionary = rv
		if not SIDEWALK_ROAD_HIGHWAYS.has(String(road.get("highway", ""))):
			continue
		var rp: PackedVector2Array = road.get("points", PackedVector2Array())
		if rp.size() < 2:
			continue
		var off: float = float(road.get("width_m", 6.0)) * 0.5 + 2.5
		off = clampf(off, 4.0, 6.0)
		for side: float in [-1.0, 1.0]:
			var line: PackedVector2Array = _offset_polyline(rp, off * side)
			sw_added += _add_sidewalk_polyline(line)

	var joined: int = _stitch_dangling(JOIN_R)
	_compute_components()
	var islands_joined: int = _stitch_islands(ISLAND_JOIN_R)
	_compute_components()
	var removed: int = _prune_small_components(MIN_COMPONENT)
	_rebuild_grid()
	_compute_components()
	_build_pois_from_osm()
	poi_keys = PackedStringArray(poi.keys())
	_alloc_scratch()
	source = "osm"
	stats = {
		"walk_nodes": walk_nodes, "kept_walk_edges": kept_edges, "dropped_walk_segments": dropped_edges,
		"sidewalk_edges": sw_added, "stitched": joined, "islands_stitched": islands_joined,
		"pruned_nodes": removed, "nodes": nodes.size(), "edges": edge_count(), "components": comp_sizes.size(),
		"largest_component": comp_sizes[0] if comp_sizes.size() > 0 else 0, "pois": poi.size(),
	}
	return nodes.size() > 1


# ------------------------------------------------------------------------------------------------
# Building / road spatial grids (fast local copies of the loader's footprint tests)
# ------------------------------------------------------------------------------------------------

func _build_building_grid(blds: Array) -> void:
	_bgrid.clear()
	var pad: float = LATERAL_CLEAR_MARGIN + 0.5
	for bv: Variant in blds:
		var b: Dictionary = bv
		var r: Rect2 = b.get("aabb_xz", Rect2())
		var c0: Vector2i = _bcell(r.position - Vector2(pad, pad))
		var c1: Vector2i = _bcell(r.position + r.size + Vector2(pad, pad))
		for cy: int in range(c0.y, c1.y + 1):
			for cx: int in range(c0.x, c1.x + 1):
				var key := Vector2i(cx, cy)
				if not _bgrid.has(key):
					_bgrid[key] = []
				(_bgrid[key] as Array).append(b)


func _bcell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / BGRID_CELL), floori(p.y / BGRID_CELL))


## True if `p` is inside (or within `margin` of) any building footprint.
func point_hits_building(p: Vector2, margin: float) -> bool:
	if _bgrid.is_empty():
		var L: Script = _get_loader()
		if L == null:
			return false
		return bool(L.call(&"is_point_inside_any_building", p, margin))
	var key: Vector2i = _bcell(p)
	if not _bgrid.has(key):
		return false
	var m_sq: float = margin * margin
	for bv: Variant in _bgrid[key]:
		var b: Dictionary = bv
		var r: Rect2 = b["aabb_xz"]
		if p.x < r.position.x - margin or p.x > r.end.x + margin or p.y < r.position.y - margin or p.y > r.end.y + margin:
			continue
		var ring: PackedVector2Array = b["outer_ring"]
		var inside: bool = Geometry2D.is_point_in_polygon(p, ring)
		if inside:
			var in_hole: bool = false
			for h: PackedVector2Array in b["hole_rings"]:
				if Geometry2D.is_point_in_polygon(p, h):
					in_hole = true
					break
			if not in_hole:
				return true
		if margin > 0.0 and _near_ring(p, ring, m_sq):
			return true
	return false


static func _near_ring(p: Vector2, ring: PackedVector2Array, m_sq: float) -> bool:
	var n: int = ring.size()
	for i: int in range(n):
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % n]
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_squared_to(q) <= m_sq:
			return true
	return false


func _build_road_grid(roads: Array) -> void:
	_rgrid.clear()
	for rv: Variant in roads:
		var road: Dictionary = rv
		var hw: String = String(road.get("highway", ""))
		if hw == "footway" or hw == "path" or hw == "cycleway":
			continue
		var pts: PackedVector2Array = road.get("points", PackedVector2Array())
		var hw_half: float = float(road.get("width_m", 6.0)) * 0.5
		for i: int in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(hw_half, hw_half)
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(hw_half, hw_half)
			var c0 := Vector2i(floori(lo.x / RGRID_CELL), floori(lo.y / RGRID_CELL))
			var c1 := Vector2i(floori(hi.x / RGRID_CELL), floori(hi.y / RGRID_CELL))
			for cy: int in range(c0.y, c1.y + 1):
				for cx: int in range(c0.x, c1.x + 1):
					var key := Vector2i(cx, cy)
					if not _rgrid.has(key):
						_rgrid[key] = []
					(_rgrid[key] as Array).append([a, b, hw_half])


func point_on_road(p: Vector2, extra: float) -> bool:
	var key := Vector2i(floori(p.x / RGRID_CELL), floori(p.y / RGRID_CELL))
	if not _rgrid.has(key):
		return false
	for sv: Variant in _rgrid[key]:
		var s: Array = sv
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
		var lim: float = float(s[2]) + extra
		if p.distance_squared_to(q) <= lim * lim:
			return true
	return false


func _segment_clear(a: Vector2, b: Vector2, margin: float) -> bool:
	var len: float = a.distance_to(b)
	var steps: int = maxi(1, ceili(len / SAMPLE_STEP))
	for s: int in range(steps + 1):
		var p: Vector2 = a.lerp(b, float(s) / float(steps))
		if point_hits_building(p, margin):
			return false
	return true


# ------------------------------------------------------------------------------------------------
# Graph editing helpers
# ------------------------------------------------------------------------------------------------

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / GRID_CELL), floori(p.y / GRID_CELL))


func _find_node_near(p: Vector2, r: float) -> int:
	var best: int = -1
	var best_d: float = r * r
	var c: Vector2i = _cell(p)
	var span: int = maxi(1, ceili(r / GRID_CELL))
	for cy: int in range(c.y - span, c.y + span + 1):
		for cx: int in range(c.x - span, c.x + span + 1):
			var key := Vector2i(cx, cy)
			if not _grid.has(key):
				continue
			var ids: PackedInt32Array = _grid[key]
			for id: int in ids:
				var q: Vector3 = nodes[id]
				var d: float = Vector2(q.x - p.x, q.z - p.y).length_squared()
				if d <= best_d:
					best_d = d
					best = id
	return best


func _add_node(p: Vector2, merge_r: float) -> int:
	var found: int = _find_node_near(p, merge_r)
	if found >= 0:
		return found
	var id: int = nodes.size()
	nodes.append(Vector3(p.x, 0.0, p.y))
	adj.append(PackedInt32Array())
	var key: Vector2i = _cell(p)
	if not _grid.has(key):
		_grid[key] = PackedInt32Array()
	var arr: PackedInt32Array = _grid[key]
	arr.append(id)
	_grid[key] = arr
	return id


func _link(a: int, b: int) -> bool:
	if a == b or a < 0 or b < 0:
		return false
	var la: PackedInt32Array = adj[a]
	if la.has(b):
		return false
	la.append(b)
	adj[a] = la
	var lb: PackedInt32Array = adj[b]
	lb.append(a)
	adj[b] = lb
	return true


func _xz(i: int) -> Vector2:
	var v: Vector3 = nodes[i]
	return Vector2(v.x, v.z)


## Adds a straight walkway segment, densified to MAX_SEG pieces. Pieces that clip a building are skipped.
func _add_densified_polyline_segment(a: Vector2, b: Vector2, merge_r: float) -> int:
	var len: float = a.distance_to(b)
	if len < 0.05:
		return 0
	var pieces: int = maxi(1, ceili(len / MAX_SEG))
	var added: int = 0
	var prev_p: Vector2 = a
	var prev_ok: bool = not point_hits_building(a, EDGE_BLD_MARGIN)
	for k: int in range(1, pieces + 1):
		var p: Vector2 = a.lerp(b, float(k) / float(pieces))
		var p_ok: bool = not point_hits_building(p, EDGE_BLD_MARGIN)
		if prev_ok and p_ok and _segment_clear(prev_p, p, EDGE_BLD_MARGIN):
			var ia: int = _add_node(prev_p, merge_r)
			var ib: int = _add_node(p, merge_r)
			if _link(ia, ib):
				added += 1
		prev_p = p
		prev_ok = p_ok
	return added


static func _offset_polyline(pts: PackedVector2Array, off: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n: int = pts.size()
	for i: int in range(n):
		var d := Vector2.ZERO
		if i > 0:
			d += (pts[i] - pts[i - 1]).normalized()
		if i < n - 1:
			d += (pts[i + 1] - pts[i]).normalized()
		if d.length_squared() < 1e-6:
			d = (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-d.y, d.x).normalized()
		out.append(pts[i] + nrm * off)
	return out


func _sidewalk_point_ok(p: Vector2) -> bool:
	if point_hits_building(p, EDGE_BLD_MARGIN):
		return false
	if point_on_road(p, 0.6):
		return false
	return true


func _add_sidewalk_polyline(line: PackedVector2Array) -> int:
	var added: int = 0
	for i: int in range(line.size() - 1):
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		var len: float = a.distance_to(b)
		if len < 0.5:
			continue
		var pieces: int = maxi(1, ceili(len / SIDEWALK_STEP))
		var prev_p: Vector2 = a
		var prev_ok: bool = _sidewalk_point_ok(a) and _find_node_near(a, SIDEWALK_DUP_R) < 0
		for k: int in range(1, pieces + 1):
			var p: Vector2 = a.lerp(b, float(k) / float(pieces))
			var p_ok: bool = _sidewalk_point_ok(p)
			var mid: Vector2 = prev_p.lerp(p, 0.5)
			if prev_ok and p_ok and not point_on_road(mid, 0.6) and _segment_clear(prev_p, p, EDGE_BLD_MARGIN):
				var ia: int = _add_node(prev_p, MERGE_R)
				var ib: int = _add_node(p, MERGE_R)
				if _link(ia, ib):
					added += 1
			prev_p = p
			prev_ok = p_ok
	return added


## Connect degree<=1 nodes to the nearest non-neighbour node within r (building-clear link).
func _stitch_dangling(r: float) -> int:
	var count: int = 0
	var n: int = nodes.size()
	for i: int in range(n):
		if adj[i].size() > 1:
			continue
		var p: Vector2 = _xz(i)
		var best: int = -1
		var best_d: float = r * r
		var c: Vector2i = _cell(p)
		var span: int = ceili(r / GRID_CELL)
		for cy: int in range(c.y - span, c.y + span + 1):
			for cx: int in range(c.x - span, c.x + span + 1):
				var key := Vector2i(cx, cy)
				if not _grid.has(key):
					continue
				for j: int in (_grid[key] as PackedInt32Array):
					if j == i or adj[i].has(j):
						continue
					# skip 2-hop neighbours (would just make tiny triangles)
					var two_hop: bool = false
					for k: int in adj[i]:
						if adj[k].has(j):
							two_hop = true
							break
					if two_hop:
						continue
					var d: float = p.distance_squared_to(_xz(j))
					if d < best_d and _segment_clear(p, _xz(j), EDGE_BLD_MARGIN):
						best_d = d
						best = j
		if best >= 0 and _link(i, best):
			count += 1
	return count


func _compute_components() -> void:
	var n: int = nodes.size()
	var raw := PackedInt32Array()
	raw.resize(n)
	raw.fill(-1)
	var sizes: Array[int] = []
	var stack := PackedInt32Array()
	for s: int in range(n):
		if raw[s] != -1:
			continue
		var cid: int = sizes.size()
		var sz: int = 0
		stack.clear()
		stack.append(s)
		raw[s] = cid
		while not stack.is_empty():
			var u: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			sz += 1
			for v: int in adj[u]:
				if raw[v] == -1:
					raw[v] = cid
					stack.append(v)
		sizes.append(sz)
	# Relabel so 0 = largest, 1 = next, ...
	var order: Array = range(sizes.size())
	order.sort_custom(func(x: int, y: int) -> bool: return sizes[x] > sizes[y])
	var remap := PackedInt32Array()
	remap.resize(sizes.size())
	comp_sizes = PackedInt32Array()
	for rank: int in range(order.size()):
		remap[int(order[rank])] = rank
		comp_sizes.append(sizes[int(order[rank])])
	comp = PackedInt32Array()
	comp.resize(n)
	for i: int in range(n):
		comp[i] = remap[raw[i]]


## Link every non-largest component to the nearest node of a different component within r.
func _stitch_islands(r: float) -> int:
	var joined: int = 0
	var n: int = nodes.size()
	var best_for: Dictionary = {}   # comp id -> [d, i, j]
	var span: int = ceili(r / GRID_CELL)
	for i: int in range(n):
		var ci: int = comp[i]
		if ci == 0:
			continue
		var p: Vector2 = _xz(i)
		var c: Vector2i = _cell(p)
		for cy: int in range(c.y - span, c.y + span + 1):
			for cx: int in range(c.x - span, c.x + span + 1):
				var key := Vector2i(cx, cy)
				if not _grid.has(key):
					continue
				for j: int in (_grid[key] as PackedInt32Array):
					if comp[j] == ci:
						continue
					var d: float = p.distance_squared_to(_xz(j))
					if d > r * r:
						continue
					var cur: Array = best_for.get(ci, [INF, -1, -1])
					if d < float(cur[0]):
						best_for[ci] = [d, i, j]
	# Validate the best candidate per island; on failure fall back to scanning a few alternatives is skipped
	for ci: Variant in best_for.keys():
		var e: Array = best_for[ci]
		var i2: int = int(e[1])
		var j2: int = int(e[2])
		if _segment_clear(_xz(i2), _xz(j2), EDGE_BLD_MARGIN) and _link(i2, j2):
			joined += 1
	return joined


func _prune_small_components(min_size: int) -> int:
	var n: int = nodes.size()
	var keep := PackedInt32Array()
	keep.resize(n)
	var new_nodes := PackedVector3Array()
	var removed: int = 0
	for i: int in range(n):
		if comp_sizes[comp[i]] >= min_size:
			keep[i] = new_nodes.size()
			new_nodes.append(nodes[i])
		else:
			keep[i] = -1
			removed += 1
	var new_adj: Array[PackedInt32Array] = []
	new_adj.resize(new_nodes.size())
	for i: int in range(n):
		var ni: int = keep[i]
		if ni < 0:
			continue
		var lst := PackedInt32Array()
		for j: int in adj[i]:
			if keep[j] >= 0:
				lst.append(keep[j])
		new_adj[ni] = lst
	nodes = new_nodes
	adj = new_adj
	return removed


func _rebuild_grid() -> void:
	_grid.clear()
	for i: int in range(nodes.size()):
		var key: Vector2i = _cell(_xz(i))
		if not _grid.has(key):
			_grid[key] = PackedInt32Array()
		var arr: PackedInt32Array = _grid[key]
		arr.append(i)
		_grid[key] = arr
	_clear = PackedByteArray()
	_clear.resize(nodes.size())
	_edge_clear.clear()


func _alloc_scratch() -> void:
	var n: int = nodes.size()
	_g.resize(n)
	_came.resize(n)
	_seen.resize(n)
	_seen.fill(0)
	_done.resize(n)
	_done.fill(0)
	_gen = 0
	if _clear.size() != n:
		_clear.resize(n)


# ------------------------------------------------------------------------------------------------
# POIs
# ------------------------------------------------------------------------------------------------

func _build_pois_from_osm() -> void:
	poi.clear()
	var L: Script = _get_loader()
	if L == null:
		return
	var blds: Array = L.call(&"get_all_buildings") as Array
	for bv: Variant in blds:
		var b: Dictionary = bv
		var cat: String = String(b.get("category", ""))
		var kind: StringName = &""
		if POI_RESIDENCE_CATS.has(cat):
			kind = &"residence"
		elif POI_ACADEMIC_CATS.has(cat):
			kind = &"academic"
		else:
			continue
		var nm: String = String(b.get("name", "")).strip_edges()
		if nm.is_empty():
			continue
		var code: String = String(b.get("short_code", ""))
		var key: String = code if not code.is_empty() else nm
		if poi.has(key):
			key = "%s#%s" % [key, String(b.get("id", ""))]
		var best: int = -1
		var ents: Array = b.get("entrances", [])
		var best_d: float = INF
		for ev: Variant in ents:
			var e: Dictionary = ev
			var ep: Vector2 = e.get("pos_vec2", Vector2.ZERO)
			var j: int = _find_node_near(ep, 30.0)
			if j >= 0:
				var d: float = ep.distance_to(_xz(j))
				if d < best_d:
					best_d = d
					best = j
		if best < 0:
			var center: Vector2 = b.get("center_vec2", Vector2.ZERO)
			var sz: Vector2 = b.get("size_vec2", Vector2(20, 20))
			best = _find_node_near(center, maxf(sz.x, sz.y) * 0.5 + 30.0)
		if best < 0:
			continue
		poi[key] = {"node": best, "pos": nodes[best], "kind": kind, "name": nm, "code": code}


func get_poi_keys(kind: StringName = &"") -> PackedStringArray:
	if kind == &"":
		return poi_keys
	var out := PackedStringArray()
	for k: String in poi_keys:
		if StringName(poi[k]["kind"]) == kind:
			out.append(k)
	return out


func get_poi_node(key: String) -> int:
	if poi.has(key):
		return int(poi[key]["node"])
	return -1


# ------------------------------------------------------------------------------------------------
# Queries
# ------------------------------------------------------------------------------------------------

func nearest_node(pos: Vector3, max_r: float = 60.0) -> int:
	var p := Vector2(pos.x, pos.z)
	var r: float = GRID_CELL
	while r <= max_r + GRID_CELL:
		var j: int = _find_node_near(p, minf(r, max_r))
		if j >= 0:
			return j
		r *= 2.0
	return -1


func nodes_in_radius(pos: Vector3, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var p := Vector2(pos.x, pos.z)
	var c: Vector2i = _cell(p)
	var span: int = ceili(r / GRID_CELL)
	var r_sq: float = r * r
	for cy: int in range(c.y - span, c.y + span + 1):
		for cx: int in range(c.x - span, c.x + span + 1):
			var key := Vector2i(cx, cy)
			if not _grid.has(key):
				continue
			for j: int in (_grid[key] as PackedInt32Array):
				if p.distance_squared_to(_xz(j)) <= r_sq:
					out.append(j)
	return out


## True if walkers may spread sideways on edge a-b (whole segment keeps LATERAL_CLEAR_MARGIN from buildings).
func edge_has_room(a: int, b: int) -> bool:
	var lo: int = mini(a, b)
	var hi: int = maxi(a, b)
	var key: int = lo * 1048576 + hi
	if _edge_clear.has(key):
		return bool(_edge_clear[key])
	var ok: bool = _segment_clear_any(_xz(a), _xz(b), LATERAL_CLEAR_MARGIN)
	_edge_clear[key] = ok
	return ok


func _segment_clear_any(a: Vector2, b: Vector2, margin: float) -> bool:
	if _bgrid.is_empty():
		var L: Script = _get_loader()
		if L == null:
			return true
		var steps: int = maxi(1, ceili(a.distance_to(b) / SAMPLE_STEP))
		for s: int in range(steps + 1):
			if bool(L.call(&"is_point_inside_any_building", a.lerp(b, float(s) / float(steps)), margin)):
				return false
		return true
	return _segment_clear(a, b, margin)


func set_node_height(i: int, y: float) -> void:
	var v: Vector3 = nodes[i]
	v.y = y
	nodes[i] = v


# ------------------------------------------------------------------------------------------------
# A*
# ------------------------------------------------------------------------------------------------

func find_path(start: int, goal: int, max_expand: int = 30000) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n: int = nodes.size()
	if start < 0 or goal < 0 or start >= n or goal >= n:
		return out
	if start == goal:
		out.append(start)
		return out
	if comp.size() == n and comp[start] != comp[goal]:
		return out
	_gen += 1
	if _gen > 2000000000:
		_seen.fill(0)
		_done.fill(0)
		_gen = 1
	var gp: Vector3 = nodes[goal]
	_heap_size = 0
	_g[start] = 0.0
	_came[start] = -1
	_seen[start] = _gen
	_heap_push(start, nodes[start].distance_to(gp))
	var expanded: int = 0
	while _heap_size > 0:
		var u: int = _heap_pop()
		if _done[u] == _gen:
			continue
		_done[u] = _gen
		if u == goal:
			break
		expanded += 1
		if expanded > max_expand:
			return out
		var pu: Vector3 = nodes[u]
		var gu: float = _g[u]
		for v: int in adj[u]:
			if _done[v] == _gen:
				continue
			var ng: float = gu + pu.distance_to(nodes[v])
			if _seen[v] != _gen or ng < _g[v]:
				_seen[v] = _gen
				_g[v] = ng
				_came[v] = u
				_heap_push(v, ng + nodes[v].distance_to(gp))
	if _done[goal] != _gen:
		return out
	var cur: int = goal
	while cur != -1:
		out.append(cur)
		cur = _came[cur]
	out.reverse()
	return out


func path_length(path: PackedInt32Array) -> float:
	var l: float = 0.0
	for i: int in range(path.size() - 1):
		l += nodes[path[i]].distance_to(nodes[path[i + 1]])
	return l


func _heap_push(node: int, f: float) -> void:
	if _heap_size >= _heap_f.size():
		var cap: int = maxi(256, _heap_f.size() * 2)
		_heap_f.resize(cap)
		_heap_n.resize(cap)
	var i: int = _heap_size
	_heap_size += 1
	while i > 0:
		var parent: int = (i - 1) >> 1
		if _heap_f[parent] <= f:
			break
		_heap_f[i] = _heap_f[parent]
		_heap_n[i] = _heap_n[parent]
		i = parent
	_heap_f[i] = f
	_heap_n[i] = node


func _heap_pop() -> int:
	var top: int = _heap_n[0]
	_heap_size -= 1
	if _heap_size == 0:
		return top
	var lf: float = _heap_f[_heap_size]
	var ln: int = _heap_n[_heap_size]
	var i: int = 0
	var half: int = _heap_size >> 1
	while i < half:
		var c: int = 2 * i + 1
		if c + 1 < _heap_size and _heap_f[c + 1] < _heap_f[c]:
			c += 1
		if _heap_f[c] >= lf:
			break
		_heap_f[i] = _heap_f[c]
		_heap_n[i] = _heap_n[c]
		i = c
	_heap_f[i] = lf
	_heap_n[i] = ln
	return top


# ------------------------------------------------------------------------------------------------
# Resumable A* (time-sliced): callers share a per-frame expansion budget and resume searches later.
# Each job owns its scratch arrays, so it is safe to interleave with find_path() / other jobs.
# ------------------------------------------------------------------------------------------------

const JOB_IDLE: int = 0
const JOB_RUNNING: int = 1
const JOB_FOUND: int = 2
const JOB_FAILED: int = 3


class PathJob extends RefCounted:
	var g := PackedFloat32Array()
	var came := PackedInt32Array()
	var seen := PackedInt32Array()
	var done := PackedInt32Array()
	var heap_f := PackedFloat32Array()
	var heap_n := PackedInt32Array()
	var heap_size: int = 0
	var gen: int = 0
	var start: int = -1
	var goal: int = -1
	var expanded: int = 0
	var max_expand: int = 6000
	var status: int = 0
	var path := PackedInt32Array()

	func push(node: int, f: float) -> void:
		if heap_size >= heap_f.size():
			var cap: int = maxi(256, heap_f.size() * 2)
			heap_f.resize(cap)
			heap_n.resize(cap)
		var i: int = heap_size
		heap_size += 1
		while i > 0:
			var parent: int = (i - 1) >> 1
			if heap_f[parent] <= f:
				break
			heap_f[i] = heap_f[parent]
			heap_n[i] = heap_n[parent]
			i = parent
		heap_f[i] = f
		heap_n[i] = node

	func pop() -> int:
		var top: int = heap_n[0]
		heap_size -= 1
		if heap_size == 0:
			return top
		var lf: float = heap_f[heap_size]
		var ln: int = heap_n[heap_size]
		var i: int = 0
		var half: int = heap_size >> 1
		while i < half:
			var c: int = 2 * i + 1
			if c + 1 < heap_size and heap_f[c + 1] < heap_f[c]:
				c += 1
			if heap_f[c] >= lf:
				break
			heap_f[i] = heap_f[c]
			heap_n[i] = heap_n[c]
			i = c
		heap_f[i] = lf
		heap_n[i] = ln
		return top


func new_path_job() -> RefCounted:
	var j := PathJob.new()
	var n: int = nodes.size()
	j.g.resize(n)
	j.came.resize(n)
	j.seen.resize(n)
	j.seen.fill(0)
	j.done.resize(n)
	j.done.fill(0)
	return j


## Start a search; trivial / unreachable cases resolve immediately (status FOUND / FAILED).
func path_job_begin(job: RefCounted, start: int, goal: int, max_expand: int = 6000) -> void:
	var j := job as PathJob
	var n: int = nodes.size()
	j.path = PackedInt32Array()
	j.start = start
	j.goal = goal
	j.expanded = 0
	j.max_expand = max_expand
	j.heap_size = 0
	if j.seen.size() != n:
		j.g.resize(n)
		j.came.resize(n)
		j.seen.resize(n)
		j.seen.fill(0)
		j.done.resize(n)
		j.done.fill(0)
		j.gen = 0
	if start < 0 or goal < 0 or start >= n or goal >= n or (comp.size() == n and comp[start] != comp[goal]):
		j.status = JOB_FAILED
		return
	if start == goal:
		j.path.append(start)
		j.status = JOB_FOUND
		return
	j.gen += 1
	if j.gen > 2000000000:
		j.seen.fill(0)
		j.done.fill(0)
		j.gen = 1
	j.g[start] = 0.0
	j.came[start] = -1
	j.seen[start] = j.gen
	j.push(start, nodes[start].distance_to(nodes[goal]))
	j.status = JOB_RUNNING


## Advance a running job by at most `budget` node expansions. Returns the expansions used.
func path_job_step(job: RefCounted, budget: int) -> int:
	var j := job as PathJob
	if j.status != JOB_RUNNING:
		return 0
	var gp: Vector3 = nodes[j.goal]
	var gen: int = j.gen
	var used: int = 0
	while j.heap_size > 0:
		if used >= budget:
			return used
		var u: int = j.pop()
		if j.done[u] == gen:
			continue
		j.done[u] = gen
		if u == j.goal:
			break
		used += 1
		j.expanded += 1
		if j.expanded > j.max_expand:
			j.status = JOB_FAILED
			return used
		var pu: Vector3 = nodes[u]
		var gu: float = j.g[u]
		for v: int in adj[u]:
			if j.done[v] == gen:
				continue
			var ng: float = gu + pu.distance_to(nodes[v])
			if j.seen[v] != gen or ng < j.g[v]:
				j.seen[v] = gen
				j.g[v] = ng
				j.came[v] = u
				j.push(v, ng + nodes[v].distance_to(gp))
	if j.done[j.goal] != gen:
		j.status = JOB_FAILED
		return used
	var out := PackedInt32Array()
	var cur: int = j.goal
	while cur != -1:
		out.append(cur)
		cur = j.came[cur]
	out.reverse()
	j.path = out
	j.status = JOB_FOUND
	return used


func path_job_status(job: RefCounted) -> int:
	return (job as PathJob).status


func path_job_result(job: RefCounted) -> PackedInt32Array:
	return (job as PathJob).path
