extends RefCounted
## Directed lane graph built from OSM polylines (roads or walkways).
##
## Nodes are snapped OSM vertices (shared interior vertices and T-junction endpoints become junctions).
## Every undirected edge becomes one directed lane per legal direction. Two-way lanes are offset to the
## RIGHT of travel (right-hand traffic); one-way lanes keep to the right lane when the road has 2+ lanes.
## Junction nodes (degree >= 3) are grouped into clusters (dual-carriageway crossings, offset T's) that
## the traffic sim reserves as one intersection box.
##
## Built once per process and cached (static) by TrafficManager.

const CLASS_MAJOR := 0
const CLASS_MINOR := 1
const CLASS_SERVICE := 2
const CLASS_PATH := 3

const SNAP_M := 1.2
const TJUNC_M := 2.6
const CLUSTER_LINK_M := 16.0
const GRID_M := 24.0

var node_pos := PackedVector2Array()
var node_out: Array = []            # Array[PackedInt32Array] lane ids leaving the node
var node_deg := PackedInt32Array()  # undirected neighbour count
var node_cluster := PackedInt32Array()
var node_halfw := PackedFloat32Array()

var lane_a := PackedInt32Array()
var lane_b := PackedInt32Array()
var lane_off := PackedFloat32Array()
var lane_speed := PackedFloat32Array()
var lane_class := PackedInt32Array()
var lane_len := PackedFloat32Array()
var lane_width := PackedFloat32Array()
var lane_rev := PackedInt32Array()
var lane_road := PackedInt32Array()
var lane_name: Array[String] = []

var cluster_center := PackedVector2Array()
var cluster_radius := PackedFloat32Array()
var cluster_major := PackedByteArray()
var cluster_nodes: Array = []       # Array[PackedInt32Array]

var dropped_building_edges: int = 0
var build_ms: int = 0
var _lane_grid: Dictionary = {}     # Vector2i -> PackedInt32Array


static func road_class(highway: String) -> int:
	match highway:
		"motorway", "trunk", "primary", "secondary", "motorway_link", "trunk_link", "primary_link", "secondary_link":
			return CLASS_MAJOR
		"tertiary", "tertiary_link", "residential", "unclassified", "living_street":
			return CLASS_MINOR
		"footway", "path", "pedestrian", "cycleway", "steps", "sidewalk", "crossing":
			return CLASS_PATH
	return CLASS_SERVICE


static func class_speed(cls: int) -> float:
	match cls:
		CLASS_MAJOR:
			return 12.5
		CLASS_MINOR:
			return 10.0
		CLASS_SERVICE:
			return 6.5
	return 1.7


## polylines: Array of {points:PackedVector2Array, width_m, oneway, lanes, highway, name}
## opts: {path:bool, building_check:bool, loader:Script}
func build(polylines: Array, opts: Dictionary = {}) -> void:
	var t0: int = Time.get_ticks_msec()
	var is_path: bool = bool(opts.get("path", false))
	var loader: Script = opts.get("loader", null)
	var bcheck: bool = bool(opts.get("building_check", true)) and loader != null
	var snap_map: Dictionary = {}
	var road_nodes: Array = []
	# 1) intern vertices
	for ri: int in range(polylines.size()):
		var pl: Dictionary = polylines[ri]
		var pts: PackedVector2Array = pl.get("points", PackedVector2Array())
		var ids := PackedInt32Array()
		for p: Vector2 in pts:
			var id: int = _intern(p, snap_map)
			if ids.size() == 0 or ids[ids.size() - 1] != id:
				ids.append(id)
		road_nodes.append(ids)
	# vertex use counts
	var use := PackedInt32Array()
	use.resize(node_pos.size())
	for ids: PackedInt32Array in road_nodes:
		for id: int in ids:
			use[id] += 1
	# 2) T-junctions: dangling endpoints near another polyline's interior get spliced in
	var seg_grid: Dictionary = {}
	for ri: int in range(road_nodes.size()):
		var ids: PackedInt32Array = road_nodes[ri]
		for k: int in range(ids.size() - 1):
			var a: Vector2 = node_pos[ids[k]]
			var b: Vector2 = node_pos[ids[k + 1]]
			var c0 := Vector2i(floori(minf(a.x, b.x) / GRID_M), floori(minf(a.y, b.y) / GRID_M))
			var c1 := Vector2i(floori(maxf(a.x, b.x) / GRID_M), floori(maxf(a.y, b.y) / GRID_M))
			for gx: int in range(c0.x, c1.x + 1):
				for gy: int in range(c0.y, c1.y + 1):
					var key := Vector2i(gx, gy)
					if not seg_grid.has(key):
						seg_grid[key] = []
					(seg_grid[key] as Array).append(Vector2i(ri, k))
	var inserts: Dictionary = {}  # ri -> Array of [k, t, node]
	for ri: int in range(road_nodes.size()):
		var ids: PackedInt32Array = road_nodes[ri]
		if ids.size() < 2:
			continue
		for end_i: int in [0, ids.size() - 1]:
			var nid: int = ids[end_i]
			if use[nid] > 1:
				continue
			var p: Vector2 = node_pos[nid]
			var cell := Vector2i(floori(p.x / GRID_M), floori(p.y / GRID_M))
			var best_d: float = TJUNC_M
			var best: Vector2i = Vector2i(-1, -1)
			var best_t: float = 0.0
			for gx: int in range(cell.x - 1, cell.x + 2):
				for gy: int in range(cell.y - 1, cell.y + 2):
					var arr: Variant = seg_grid.get(Vector2i(gx, gy), null)
					if arr == null:
						continue
					for rk: Vector2i in arr:
						if rk.x == ri:
							continue
						var sids: PackedInt32Array = road_nodes[rk.x]
						var a: Vector2 = node_pos[sids[rk.y]]
						var b: Vector2 = node_pos[sids[rk.y + 1]]
						var ab: Vector2 = b - a
						var l2: float = ab.length_squared()
						if l2 < 1e-6:
							continue
						var t: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
						var d: float = p.distance_to(a + ab * t)
						if d < best_d:
							best_d = d
							best = rk
							best_t = t
			if best.x < 0:
				continue
			var sids2: PackedInt32Array = road_nodes[best.x]
			var a2: Vector2 = node_pos[sids2[best.y]]
			var b2: Vector2 = node_pos[sids2[best.y + 1]]
			var seg_len: float = a2.distance_to(b2)
			if best_t * seg_len < SNAP_M * 1.5:
				ids[end_i] = sids2[best.y]
			elif (1.0 - best_t) * seg_len < SNAP_M * 1.5:
				ids[end_i] = sids2[best.y + 1]
			else:
				if not inserts.has(best.x):
					inserts[best.x] = []
				(inserts[best.x] as Array).append([best.y, best_t, nid])
			road_nodes[ri] = ids
	for ri: int in inserts.keys():
		var lst: Array = inserts[ri]
		lst.sort_custom(func(x: Array, y: Array) -> bool: return (float(x[0]) + float(x[1])) > (float(y[0]) + float(y[1])))
		var ids: PackedInt32Array = road_nodes[ri]
		for ins: Array in lst:
			ids.insert(int(ins[0]) + 1, int(ins[2]))
		road_nodes[ri] = ids
	# 3) undirected edges
	var edge_seen: Dictionary = {}
	var nbrs: Array = []
	nbrs.resize(node_pos.size())
	for i: int in range(node_pos.size()):
		nbrs[i] = {}
	node_halfw.resize(node_pos.size())
	node_out.resize(node_pos.size())
	for i: int in range(node_pos.size()):
		node_out[i] = PackedInt32Array()
	for ri: int in range(road_nodes.size()):
		var pl: Dictionary = polylines[ri]
		var ids: PackedInt32Array = road_nodes[ri]
		var width: float = float(pl.get("width_m", 6.0))
		var cls: int = CLASS_PATH if is_path else road_class(String(pl.get("highway", "")))
		var oneway: bool = bool(pl.get("oneway", false)) and not is_path
		var nlanes: int = int(pl.get("lanes", 2))
		for k: int in range(ids.size() - 1):
			var u: int = ids[k]
			var v: int = ids[k + 1]
			if u == v:
				continue
			var ek: int = mini(u, v) * 1000003 + maxi(u, v)
			if edge_seen.has(ek):
				continue
			edge_seen[ek] = true
			var pu: Vector2 = node_pos[u]
			var pv: Vector2 = node_pos[v]
			var elen: float = pu.distance_to(pv)
			if elen < 0.3:
				continue
			if bcheck and _edge_in_building(loader, pu, pv, elen, is_path):
				dropped_building_edges += 1
				continue
			(nbrs[u] as Dictionary)[v] = true
			(nbrs[v] as Dictionary)[u] = true
			node_halfw[u] = maxf(node_halfw[u], width * 0.5)
			node_halfw[v] = maxf(node_halfw[v], width * 0.5)
			var off: float
			if is_path:
				off = 0.55 if width >= 2.6 else 0.0
			elif oneway:
				off = (width * 0.25) if nlanes >= 2 else 0.0
			else:
				off = maxf(width * 0.25, minf(1.3, width * 0.5 - 0.6))
			var l0: int = _add_lane(u, v, off, cls, elen, width, ri, String(pl.get("name", "")))
			if not oneway:
				var l1: int = _add_lane(v, u, off, cls, elen, width, ri, String(pl.get("name", "")))
				lane_rev[l0] = l1
				lane_rev[l1] = l0
	node_deg.resize(node_pos.size())
	for i: int in range(node_pos.size()):
		node_deg[i] = (nbrs[i] as Dictionary).size()
	_build_clusters(nbrs)
	_build_lane_grid()
	build_ms = Time.get_ticks_msec() - t0


func _intern(p: Vector2, snap_map: Dictionary) -> int:
	var key := Vector2i(roundi(p.x / SNAP_M), roundi(p.y / SNAP_M))
	for dx: int in range(-1, 2):
		for dy: int in range(-1, 2):
			var k2 := Vector2i(key.x + dx, key.y + dy)
			if snap_map.has(k2):
				var id: int = snap_map[k2]
				if node_pos[id].distance_to(p) <= SNAP_M:
					return id
	var nid: int = node_pos.size()
	node_pos.append(p)
	snap_map[key] = nid
	return nid


func _add_lane(u: int, v: int, off: float, cls: int, elen: float, width: float, ri: int, nm: String) -> int:
	var id: int = lane_a.size()
	lane_a.append(u)
	lane_b.append(v)
	lane_off.append(off)
	lane_speed.append(class_speed(cls))
	lane_class.append(cls)
	lane_len.append(elen)
	lane_width.append(width)
	lane_rev.append(-1)
	lane_road.append(ri)
	lane_name.append(nm)
	var arr: PackedInt32Array = node_out[u]
	arr.append(id)
	node_out[u] = arr
	return id


func _edge_in_building(loader: Script, a: Vector2, b: Vector2, elen: float, is_path: bool) -> bool:
	# Roads that pass under/through a footprint (garages, loading docks, covered drives) are dropped.
	var samples: int = clampi(int(elen / 6.0), 1, 12)
	var hits: int = 0
	for i: int in range(samples):
		var t: float = (float(i) + 0.5) / float(samples)
		if bool(loader.call("is_point_inside_any_building", a.lerp(b, t), 0.0)):
			hits += 1
	return hits > (0 if not is_path else samples / 3)


func _build_clusters(nbrs: Array) -> void:
	node_cluster.resize(node_pos.size())
	node_cluster.fill(-1)
	var parent := PackedInt32Array()
	parent.resize(node_pos.size())
	for i: int in range(node_pos.size()):
		parent[i] = i
	var junction: Array[int] = []
	for i: int in range(node_pos.size()):
		if node_deg[i] >= 3:
			junction.append(i)
	# link junctions joined by a short edge chain (<= CLUSTER_LINK_M) through degree-2 nodes
	for j: int in junction:
		for nb: int in (nbrs[j] as Dictionary).keys():
			var prev: int = j
			var cur: int = nb
			var dist: float = node_pos[j].distance_to(node_pos[nb])
			var guard: int = 0
			while dist <= CLUSTER_LINK_M and guard < 8:
				guard += 1
				if node_deg[cur] >= 3:
					_union(parent, j, cur)
					break
				if node_deg[cur] != 2:
					break
				var nxt: int = -1
				for n2: int in (nbrs[cur] as Dictionary).keys():
					if n2 != prev:
						nxt = n2
				if nxt < 0:
					break
				dist += node_pos[cur].distance_to(node_pos[nxt])
				prev = cur
				cur = nxt
	var root_to_cluster: Dictionary = {}
	for j: int in junction:
		var r: int = _find(parent, j)
		if not root_to_cluster.has(r):
			root_to_cluster[r] = cluster_nodes.size()
			cluster_nodes.append(PackedInt32Array())
		var cid: int = root_to_cluster[r]
		node_cluster[j] = cid
		var arr: PackedInt32Array = cluster_nodes[cid]
		arr.append(j)
		cluster_nodes[cid] = arr
	cluster_center.resize(cluster_nodes.size())
	cluster_radius.resize(cluster_nodes.size())
	cluster_major.resize(cluster_nodes.size())
	for cid: int in range(cluster_nodes.size()):
		var arr: PackedInt32Array = cluster_nodes[cid]
		var c := Vector2.ZERO
		for n: int in arr:
			c += node_pos[n]
		c /= float(arr.size())
		var rad: float = 0.0
		var major: int = 0
		for n: int in arr:
			rad = maxf(rad, c.distance_to(node_pos[n]) + node_halfw[n])
			for l: int in node_out[n]:
				if lane_class[l] == CLASS_MAJOR:
					major = 1
		cluster_center[cid] = c
		cluster_radius[cid] = rad + 0.8
		cluster_major[cid] = major


func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


func _union(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra: int = _find(parent, a)
	var rb: int = _find(parent, b)
	if ra != rb:
		parent[maxi(ra, rb)] = mini(ra, rb)


func _build_lane_grid() -> void:
	_lane_grid.clear()
	for l: int in range(lane_a.size()):
		var a: Vector2 = node_pos[lane_a[l]]
		var b: Vector2 = node_pos[lane_b[l]]
		var c0 := Vector2i(floori(minf(a.x, b.x) / GRID_M), floori(minf(a.y, b.y) / GRID_M))
		var c1 := Vector2i(floori(maxf(a.x, b.x) / GRID_M), floori(maxf(a.y, b.y) / GRID_M))
		for gx: int in range(c0.x, c1.x + 1):
			for gy: int in range(c0.y, c1.y + 1):
				var key := Vector2i(gx, gy)
				var arr: PackedInt32Array = _lane_grid.get(key, PackedInt32Array())
				arr.append(l)
				_lane_grid[key] = arr


func lane_count() -> int:
	return lane_a.size()


func lane_dir(l: int) -> Vector2:
	return (node_pos[lane_b[l]] - node_pos[lane_a[l]]).normalized()


## Right-hand normal of a direction in the XZ plane (Godot: -Z forward, +X right).
static func right_of(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)


func lane_p0(l: int) -> Vector2:
	var d: Vector2 = lane_dir(l)
	return node_pos[lane_a[l]] + right_of(d) * lane_off[l]


func lane_p1(l: int) -> Vector2:
	var d: Vector2 = lane_dir(l)
	return node_pos[lane_b[l]] + right_of(d) * lane_off[l]


## Lanes whose bounding box touches a circle (coarse; callers refine).
func lanes_near(xz: Vector2, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var seen: Dictionary = {}
	var c0 := Vector2i(floori((xz.x - radius) / GRID_M), floori((xz.y - radius) / GRID_M))
	var c1 := Vector2i(floori((xz.x + radius) / GRID_M), floori((xz.y + radius) / GRID_M))
	for gx: int in range(c0.x, c1.x + 1):
		for gy: int in range(c0.y, c1.y + 1):
			var arr: Variant = _lane_grid.get(Vector2i(gx, gy), null)
			if arr == null:
				continue
			for l: int in arr:
				if not seen.has(l):
					seen[l] = true
					out.append(l)
	return out
