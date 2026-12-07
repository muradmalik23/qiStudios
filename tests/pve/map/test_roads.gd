extends SceneTree
## Road network bake + builder checks (MAP team, roads worker).
##   .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_roads.gd
## Prints PASS:/FAIL: lines, exits 0 when everything passes.

const BuilderPath: String = "res://procgen/roads/RoadNetworkBuilder.gd"
const DATA_DIR: String = "res://data/purdue/roads/"
const OVERLAP_CELL_M: float = 0.25
const OVERLAP_RADIUS_M: float = 900.0  # chunks whose centre lies within this of the origin are rasterised

var _fails: int = 0


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	var builder: GDScript = load(BuilderPath)
	_check(builder != null, "RoadNetworkBuilder loads")
	if builder == null:
		quit(1)
		return
	_test_bins(builder)
	_test_graph(builder)
	_test_build(builder)
	_test_route(builder)
	print("test_roads: %d failure(s)" % _fails)
	quit(0 if _fails == 0 else 1)


func _test_route(builder: GDScript) -> void:
	# State & Grant -> Northwestern & Stadium (cross-campus), plus a short hop along one street.
	var cases: Array = [
		[Vector3(314.6, 0.0, 366.5), Vector3(-4.9, 0.0, -455.2), 30.0],
		[Vector3(-218.6, 0.0, 351.0), Vector3(-120.0, 0.0, 351.0), 30.0],
		[Vector3(-1500.0, 0.0, -1500.0), Vector3(1000.0, 0.0, 1500.0), 400.0],
	]
	for cs: Array in cases:
		var a: Vector3 = cs[0]
		var b: Vector3 = cs[1]
		var max_snap: float = cs[2]
		var t0: int = Time.get_ticks_usec()
		var path: PackedVector3Array = builder.call("get_road_path", a, b)
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		if path.size() < 2:
			_check(false, "get_road_path %s -> %s returned %d points" % [a, b, path.size()])
			continue
		var max_step: float = 0.0
		var length: float = 0.0
		for i: int in range(1, path.size()):
			var d: float = path[i].distance_to(path[i - 1])
			max_step = maxf(max_step, d)
			length += d
		var straight: float = Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		var d0: float = Vector2(path[0].x, path[0].z).distance_to(Vector2(a.x, a.z))
		var d1: float = Vector2(path[path.size() - 1].x, path[path.size() - 1].z).distance_to(Vector2(b.x, b.z))
		_check(max_step <= 5.01 and d0 < max_snap and d1 < max_snap and length < straight * 2.5 + 100.0,
			"get_road_path %s -> %s: %d pts, %.0f m (straight %.0f), max step %.2f m, snap %.1f/%.1f m, %.1f ms"
			% [a, b, path.size(), length, straight, max_step, d0, d1, ms])


# ---------------------------------------------------------------------------------------------------------
func _test_bins(builder: GDScript) -> void:
	var index: Dictionary = builder.call("_load_index")
	var chunks: Array = index.get("chunks", [])
	_check(chunks.size() > 100, "index.json lists %d chunks" % chunks.size())
	var bad: int = 0
	var tris_total: Dictionary = {}
	var overlap_cells: int = 0
	var covered_cells: int = 0
	var area_sum: float = 0.0
	var t0: int = Time.get_ticks_msec()
	for ev: Variant in chunks:
		var e: Dictionary = ev
		var layers: Dictionary = builder.call("_read_chunk", DATA_DIR + str(e["file"]))
		if layers.is_empty():
			bad += 1
			continue
		for lid: int in layers:
			var arrays: Array = layers[lid]
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			if idx.size() % 3 != 0 or nrm.size() != v.size():
				bad += 1
			var vmax: int = v.size()
			for i: int in range(0, idx.size(), 97):
				if idx[i] < 0 or idx[i] >= vmax:
					bad += 1
					break
			for i: int in range(0, v.size(), 101):
				if not v[i].is_finite() or absf(v[i].x) > 81.0 + 40.0 or absf(v[i].z) > 81.0 + 40.0:
					bad += 1
					break
			tris_total[lid] = int(tris_total.get(lid, 0)) + idx.size() / 3
		# overlap test on asphalt (layer 0) of central chunks
		var centre: Vector3 = Vector3((float(e["cx"]) + 0.5) * 160.0, 0.0, (float(e["cz"]) + 0.5) * 160.0)
		if layers.has(0) and Vector2(centre.x, centre.z).length() < OVERLAP_RADIUS_M:
			var res: Vector3 = _raster_overlap(layers[0])
			overlap_cells += int(res.x)
			covered_cells += int(res.y)
			area_sum += res.z
	_check(bad == 0, "all chunk binaries decode with sane counts/indices/positions (bad=%d, %d ms)" % [bad, Time.get_ticks_msec() - t0])
	print("  triangles per layer: ", tris_total)
	var cov_area: float = float(covered_cells) * OVERLAP_CELL_M * OVERLAP_CELL_M
	var ratio: float = float(overlap_cells) / maxf(1.0, float(covered_cells))
	print("  asphalt raster: covered %.0f m2, triangle area sum %.0f m2, multiply-covered cells %d (%.4f%%)" % [cov_area, area_sum, overlap_cells, ratio * 100.0])
	_check(covered_cells > 0 and ratio < 0.005, "no overlapping asphalt triangles (multiply covered %.4f%% < 0.5%%)" % (ratio * 100.0))
	_check(absf(area_sum / maxf(cov_area, 1.0) - 1.0) < 0.01, "asphalt triangle area sum ~ covered area (%.3f)" % (area_sum / maxf(cov_area, 1.0)))


## Rasterises triangle (x,z) footprints at OVERLAP_CELL_M; returns (cells hit twice+, cells hit, area sum).
func _raster_overlap(arrays: Array) -> Vector3:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var hits: Dictionary = {}
	var area: float = 0.0
	var inv: float = 1.0 / OVERLAP_CELL_M
	for t: int in range(0, idx.size(), 3):
		var a: Vector3 = v[idx[t]]
		var b: Vector3 = v[idx[t + 1]]
		var c: Vector3 = v[idx[t + 2]]
		var ax: float = a.x; var az: float = a.z
		var bx: float = b.x; var bz: float = b.z
		var cx: float = c.x; var cz: float = c.z
		var d: float = (bx - ax) * (cz - az) - (cx - ax) * (bz - az)
		area += absf(d) * 0.5
		if absf(d) < 1e-9:
			continue
		var i0: int = floori(minf(ax, minf(bx, cx)) * inv)
		var i1: int = floori(maxf(ax, maxf(bx, cx)) * inv)
		var j0: int = floori(minf(az, minf(bz, cz)) * inv)
		var j1: int = floori(maxf(az, maxf(bz, cz)) * inv)
		# sample points are offset from the cell centres by an odd amount so they never sit exactly on the
		# 2 m grid lines / diagonals the asphalt triangles are clipped to
		for j: int in range(j0 - 1, j1 + 1):
			var pz: float = (float(j) + 0.5) * OVERLAP_CELL_M + 0.0173
			for i: int in range(i0 - 1, i1 + 1):
				var px: float = (float(i) + 0.5) * OVERLAP_CELL_M + 0.0291
				var w0: float = ((bx - px) * (cz - pz) - (cx - px) * (bz - pz)) / d
				var w1: float = ((cx - px) * (az - pz) - (ax - px) * (cz - pz)) / d
				var w2: float = 1.0 - w0 - w1
				# half-open rule: strictly inside, so cells on shared edges are not double counted
				if w0 > 1e-6 and w1 > 1e-6 and w2 > 1e-6:
					var key: int = (i + 100000) * 400000 + (j + 100000)
					hits[key] = int(hits.get(key, 0)) + 1
	var multi: int = 0
	for k: int in hits:
		if int(hits[k]) > 1:
			multi += 1
	return Vector3(multi, hits.size(), area)


# ---------------------------------------------------------------------------------------------------------
func _test_graph(builder: GDScript) -> void:
	var g: Dictionary = builder.call("get_graph")
	var nodes: Array = g.get("nodes", [])
	var chains: Array = g.get("chains", [])
	var juncs: Array = g.get("junctions", [])
	_check(nodes.size() > 1000 and chains.size() > 1000, "graph.json: %d nodes, %d chains, %d junctions, %d strokes" % [nodes.size(), chains.size(), juncs.size(), (g.get("strokes", []) as Array).size()])
	var hist: Dictionary = {}
	var node_by_id: Dictionary = {}
	for nv: Variant in nodes:
		var n: Dictionary = nv
		node_by_id[int(n["id"])] = n
		var d: int = int(n["deg"])
		hist[d] = int(hist.get(d, 0)) + 1
	print("  degree histogram: ", hist)
	_check(int(hist.get(3, 0)) + int(hist.get(4, 0)) > 500, "degree histogram has junctions (deg3=%d deg4=%d)" % [int(hist.get(3, 0)), int(hist.get(4, 0))])

	# --- connectivity (union-find over chains; junction clusters connect all their nodes)
	var parent: Dictionary = {}
	for nid: int in node_by_id:
		parent[nid] = nid
	for jv: Variant in juncs:
		var j: Dictionary = jv
		var jn: Array = j.get("nodes", [])
		for k: int in range(1, jn.size()):
			_union(parent, int(jn[0]), int(jn[k]))
	for cv: Variant in chains:
		var c: Dictionary = cv
		if parent.has(int(c["a"])) and parent.has(int(c["b"])):
			_union(parent, int(c["a"]), int(c["b"]))
	var comp_len: Dictionary = {}
	var total_len: float = 0.0
	for cv: Variant in chains:
		var c: Dictionary = cv
		if int(c.get("rank", 0)) < 2 or not parent.has(int(c["a"])):
			continue
		var r: int = _find(parent, int(c["a"]))
		comp_len[r] = float(comp_len.get(r, 0.0)) + float(c["length"])
		total_len += float(c["length"])
	var best: float = 0.0
	for r: int in comp_len:
		best = maxf(best, float(comp_len[r]))
	_check(total_len > 0.0 and best / total_len > 0.9, "public road network connected: largest component %.1f%% of %.1f km" % [100.0 * best / maxf(total_len, 1.0), total_len / 1000.0])

	# --- dangling chain ends near another chain's interior (missed T-junction)
	var grid: Dictionary = {}
	var cell: float = 20.0
	for ci: int in range(chains.size()):
		var c: Dictionary = chains[ci]
		var pts: Array = c["pts"]
		for k: int in range(pts.size() - 1):
			var p: Array = pts[k]
			var key: Vector2i = Vector2i(floori(float(p[0]) / cell), floori(float(p[2]) / cell))
			if not grid.has(key):
				grid[key] = []
			(grid[key] as Array).append(Vector2i(ci, k))
	var dangling_bad: Array = []
	for ci: int in range(chains.size()):
		var c: Dictionary = chains[ci]
		for end: int in [0, 1]:
			var nid: int = int(c["a"] if end == 0 else c["b"])
			var n: Dictionary = node_by_id.get(nid, {})
			if n.is_empty() or int(n["deg"]) != 1 or bool(n.get("edge", false)) or int(n.get("junction", -1)) >= 0:
				continue
			var q: Vector2 = Vector2(float(n["x"]), float(n["z"]))
			var hit: bool = false
			var kc: Vector2i = Vector2i(floori(q.x / cell), floori(q.y / cell))
			for dz: int in range(-1, 2):
				for dx: int in range(-1, 2):
					for sv: Variant in grid.get(kc + Vector2i(dx, dz), []):
						var s: Vector2i = sv
						if s.x == ci:
							continue
						var oc: Dictionary = chains[s.x]
						if int(oc["layer"]) != int(c["layer"]) or int(oc["a"]) == nid or int(oc["b"]) == nid:
							continue
						var pa: Array = oc["pts"][s.y]
						var pb: Array = oc["pts"][s.y + 1]
						var cp: Vector2 = Geometry2D.get_closest_point_to_segment(q, Vector2(float(pa[0]), float(pa[2])), Vector2(float(pb[0]), float(pb[2])))
						if cp.distance_to(q) < 3.0:
							hit = true
			if hit:
				dangling_bad.append("chain %d end %d at (%.1f, %.1f)" % [int(c["id"]), end, q.x, q.y])
	if not dangling_bad.is_empty():
		print("  dangling ends near other chains: ", dangling_bad.slice(0, 12))
	_check(dangling_bad.is_empty(), "no chain end within 3 m of another chain without a junction (%d found)" % dangling_bad.size())

	# --- dash phase continuity: every dash sits in one 12 m period window starting at k*12 along its chain
	var n_dash: int = 0
	var bad_dash: int = 0
	for cv: Variant in chains:
		var c: Dictionary = cv
		for dv: Variant in c.get("dashes", []):
			var d: Array = dv
			var a: float = float(d[0])
			var b: float = float(d[1])
			n_dash += 1
			var k: int = floori((a + 1e-3) / 12.0)
			var ok: bool = (b - a) <= 3.0 + 1e-3 and b <= float(k) * 12.0 + 3.0 + 1e-3 and a >= float(k) * 12.0 - 1e-3
			# a dash may only start off-phase when clipped by its run start
			if ok and a - float(k) * 12.0 > 1e-2 and (b - a) > 3.0 - 1e-2:
				ok = false
			if not ok:
				bad_dash += 1
	_check(n_dash > 500 and bad_dash == 0, "dash phase continuous along chains (%d dashes, %d off-phase)" % [n_dash, bad_dash])

	# --- spline API
	var spl: Array = builder.call("get_drivable_road_splines", 35.0)
	var rd: Dictionary = builder.call("get_road_splines")
	_check(spl.size() > 100 and rd.size() > 100, "spline API: %d drivable splines, %d road dict entries" % [spl.size(), rd.size()])
	var any_key: Variant = rd.keys()[0] if rd.size() > 0 else null
	if any_key != null:
		var r0: Dictionary = rd[any_key]
		var need: Array = ["id", "display_name", "points", "start", "end", "width", "lanes", "drivable", "is_pedestrian_mall", "elevation_y", "length_m"]
		var missing: Array = []
		for k: String in need:
			if not r0.has(k):
				missing.append(k)
		_check(missing.is_empty() and r0["points"] is PackedVector3Array and any_key is StringName, "road dict legacy schema (missing %s)" % [missing])


func _find(parent: Dictionary, a: int) -> int:
	while int(parent[a]) != a:
		parent[a] = parent[parent[a]]
		a = int(parent[a])
	return a


func _union(parent: Dictionary, a: int, b: int) -> void:
	if not parent.has(a) or not parent.has(b):
		return
	var ra: int = _find(parent, a)
	var rb: int = _find(parent, b)
	if ra != rb:
		parent[ra] = rb


# ---------------------------------------------------------------------------------------------------------
func _test_build(builder: GDScript) -> void:
	var holder: Node3D = Node3D.new()
	root.add_child(holder)
	var t0: int = Time.get_ticks_msec()
	var rn: Node3D = builder.call("build", holder)
	var ms: int = Time.get_ticks_msec() - t0
	_check(rn != null and rn.name == "RoadNetwork", "build() -> RoadNetwork in %d ms" % ms)
	if rn == null:
		return
	# Streaming: priming at the campus centre must load only the chunks near it.
	t0 = Time.get_ticks_msec()
	rn.call("prime_at_position", Vector3.ZERO)
	var primed: int = int(rn.call("get_loaded_chunk_count"))
	_check(primed > 20 and primed < 600, "prime_at_position(0) loaded %d chunks in %d ms" % [primed, Time.get_ticks_msec() - t0])
	t0 = Time.get_ticks_msec()
	rn.call("load_all")
	var total: int = int(rn.call("get_loaded_chunk_count"))
	_check(total > 700, "load_all() -> %d chunks in %d ms" % [total, Time.get_ticks_msec() - t0])
	var mis: int = 0
	var signs: int = 0
	var bad_range: int = 0
	for ch: Node in rn.get_children():
		if not ch.name.begins_with("RoadChunk_"):
			continue
		for c: Node in ch.get_children():
			if c is MeshInstance3D:
				mis += 1
				if (c as MeshInstance3D).visibility_range_end <= 0.0 or (c as MeshInstance3D).visibility_range_end > 1300.0:
					bad_range += 1
			elif c.name == "StreetSigns":
				signs += c.get_child_count()
	var bridge_bodies: int = int(rn.call("get_bridge_body_count"))
	_check(mis > 700 and bridge_bodies > 0, "%d mesh instances, %d bridge collision bodies" % [mis, bridge_bodies])
	_check(bad_range == 0, "all chunk meshes have visibility_range_end in (0, 1300] (bad %d)" % bad_range)
	var graph: Dictionary = builder.call("get_graph")
	var n_signs: int = (graph.get("signs", []) as Array).size()
	_check(n_signs > 50 and signs == n_signs, "street signs: graph %d, built %d" % [n_signs, signs])
	holder.queue_free()
