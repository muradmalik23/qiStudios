extends SceneTree
## tests/pve/map/test_paths.gd — walkways & greenspace verification (MAP team).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_paths.gd
## Exit 0 = all PASS.

const PSB_PATH: String = "res://procgen/roads/PedestrianSurfaceBuilder.gd"
const GSB_PATH: String = "res://procgen/terrain/GreenspaceBuilder.gd"
const GRAPH_PATH: String = "res://world/osm/CampusPathGraph.gd"
const DATA_DIR: String = "res://data/purdue/paths/"
const PED_LAYERS: Array[String] = ["paving_concrete", "paving_brick", "paving_asphalt", "paving_dirt", "paving_steps", "edging"]
const ALL_GROUND: Array[String] = ["paving_concrete", "paving_brick", "paving_asphalt", "paving_dirt", "paving_steps", "edging", "parking", "pitch"]
## campus core chunks sampled by the exhaustive checks (Bell Tower, Engineering Mall, Memorial Mall, WALC, Cary, Windsor)
const CORE_CHUNKS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(0, -2),
	Vector2i(-1, -2), Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-2, -1), Vector2i(1, -1), Vector2i(-3, -2), Vector2i(2, -1)]

var _fails: int = 0
var _psb: GDScript
var _elevated: Array[PackedVector2Array] = []


func _initialize() -> void:
	var t0: int = Time.get_ticks_msec()
	_psb = load(PSB_PATH) as GDScript
	var idx: Dictionary = _psb.call("load_index")
	_check(not idx.is_empty(), "index.json loads")
	if idx.is_empty():
		quit(1)
		return
	_load_elevated()
	_test_area(idx)
	_test_core(idx)
	_test_trees(idx)
	_test_builders()
	_test_walk_graph()
	_test_street_life()
	print("[test_paths] done in %d ms, failures: %d" % [Time.get_ticks_msec() - t0, _fails])
	print("RESULT: %s" % ("PASS" if _fails == 0 else "FAIL"))
	quit(0 if _fails == 0 else 1)


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _read(file: String) -> Dictionary:
	return _psb.call("read_mesh_file", DATA_DIR + file)


static func _tri_area(a: Vector3, b: Vector3, c: Vector3) -> float:
	return 0.5 * absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x))


func _load_elevated() -> void:
	# footprints whose min_height > 2.5 m (skywalks, canopies): the ground under them stays walkable
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/purdue/campus_osm.json"))
	if not (v is Dictionary):
		return
	for b: Dictionary in (v as Dictionary)["buildings"]:
		if float(b.get("min_height_m", 0.0)) > 2.5:
			var ring: PackedVector2Array = PackedVector2Array()
			for p: Array in b["footprint_xz"]:
				ring.append(Vector2(float(p[0]), float(p[1])))
			_elevated.append(ring)


func _under_elevated(p: Vector2) -> bool:
	for r: PackedVector2Array in _elevated:
		if Geometry2D.is_point_in_polygon(p, r):
			return true
	return false


# 1. triangle area sum == union area (no overlaps inside the union, no gaps)
func _test_area(idx: Dictionary) -> void:
	var chunks: Dictionary = idx["chunks"]
	var sum_ped: float = 0.0
	var sum_park: float = 0.0
	var n_tris: int = 0
	for key: String in chunks.keys():
		var ent: Dictionary = chunks[key]
		for layer: String in ent.keys():
			if not (layer in PED_LAYERS or layer == "parking"):
				continue
			var d: Dictionary = _read(String(ent[layer]["file"]))
			var pos: PackedVector3Array = d["pos"]
			var ii: PackedInt32Array = d["idx"]
			var s: float = 0.0
			for t: int in range(0, ii.size(), 3):
				s += _tri_area(pos[ii[t]], pos[ii[t + 1]], pos[ii[t + 2]])
			n_tris += ii.size() / 3
			if layer == "parking":
				sum_park += s
			else:
				sum_ped += s
	var ga: Dictionary = idx.get("geom_area_m2", {})
	var union_a: float = float(ga.get("pedestrian_union", 0.0))
	var rel: float = absf(sum_ped - union_a) / maxf(union_a, 1.0)
	print("   pedestrian triangles: %d  tri-area %.0f m2  union %.0f m2  rel diff %.5f" % [n_tris, sum_ped, union_a, rel])
	_check(union_a > 300000.0, "pedestrian union covers the whole bbox (> 300k m2)")
	_check(rel < 0.003, "pedestrian triangle area sum == union area (no overlaps / gaps, < 0.3 %)")
	var pk_a: float = float(ga.get("parking", 0.0))
	_check(absf(sum_park - pk_a) / maxf(pk_a, 1.0) < 0.003, "parking triangle area == parking polygon area")


# 2-3. exhaustive core-chunk checks: coverage <= 1 everywhere, nothing inside buildings, edging on the outer boundary
func _test_core(idx: Dictionary) -> void:
	var chunks: Dictionary = idx["chunks"]
	var cells: Dictionary = {}   # Vector2i(2 m cell) -> Array of [a, b, c, layer]
	var ped_tris: Array = []
	var edge_tris: Array = []
	for ch: Vector2i in CORE_CHUNKS:
		var key: String = "%d_%d" % [ch.x, ch.y]
		if not chunks.has(key):
			continue
		var ent: Dictionary = chunks[key]
		for layer: String in ent.keys():
			if not (layer in ALL_GROUND):
				continue
			var d: Dictionary = _read(String(ent[layer]["file"]))
			var pos: PackedVector3Array = d["pos"]
			var ii: PackedInt32Array = d["idx"]
			for t: int in range(0, ii.size(), 3):
				var a: Vector2 = Vector2(pos[ii[t]].x, pos[ii[t]].z)
				var b: Vector2 = Vector2(pos[ii[t + 1]].x, pos[ii[t + 1]].z)
				var c: Vector2 = Vector2(pos[ii[t + 2]].x, pos[ii[t + 2]].z)
				var tri: Array = [a, b, c, layer]
				var cen: Vector2 = (a + b + c) / 3.0
				var cell: Vector2i = Vector2i(floori(cen.x / 2.0), floori(cen.y / 2.0))
				if not cells.has(cell):
					cells[cell] = []
				(cells[cell] as Array).append(tri)
				if layer in PED_LAYERS:
					ped_tris.append(tri)
				if layer == "edging":
					edge_tris.append(tri)
	print("   core chunks: %d ground cells, %d pedestrian tris, %d edging tris" % [cells.size(), ped_tris.size(), edge_tris.size()])
	_check(ped_tris.size() > 20000, "core chunks have pedestrian surfaces")
	# coverage sampling on a 0.37 m jittered grid inside every occupied cell
	var samples: int = 0
	var multi: int = 0
	for cell: Vector2i in cells.keys():
		var tris: Array = cells[cell]
		for sy: int in 5:
			for sx: int in 5:
				var p: Vector2 = Vector2(cell.x * 2.0 + 0.1731 + sx * 0.3713, cell.y * 2.0 + 0.1279 + sy * 0.3697)
				var cnt: int = 0
				for tri: Array in tris:
					if Geometry2D.point_is_inside_triangle(p, tri[0], tri[1], tri[2]):
						cnt += 1
				samples += 1
				if cnt > 1:
					multi += 1
	print("   coverage samples %d, multiply covered %d" % [samples, multi])
	_check(multi == 0, "no overlapping ground triangles (pedestrian / parking / pitch) in core chunks")
	# nothing inside buildings (OsmCampusLoader footprints), except under elevated skywalk/canopy footprints
	OsmCampusLoader.ensure_loaded()
	var inside: int = 0
	var excused: int = 0
	for tri: Array in ped_tris:
		var cen2: Vector2 = ((tri[0] as Vector2) + (tri[1] as Vector2) + (tri[2] as Vector2)) / 3.0
		if OsmCampusLoader.is_point_inside_any_building(cen2):
			if _under_elevated(cen2):
				excused += 1
			else:
				inside += 1
	print("   pedestrian triangle centroids inside buildings: %d (+%d under elevated skywalks/canopies)" % [inside, excused])
	_check(inside == 0, "no pedestrian triangle inside a building footprint")
	# edging only along the OUTER boundary: every edging triangle has uncovered ground within 0.45 m
	var interior: int = 0
	for tri: Array in edge_tris:
		var cen3: Vector2 = ((tri[0] as Vector2) + (tri[1] as Vector2) + (tri[2] as Vector2)) / 3.0
		var open: bool = false
		for k: int in 16:
			var ang: float = TAU * float(k) / 16.0
			var q: Vector2 = cen3 + Vector2(cos(ang), sin(ang)) * 0.45
			if not _covered(cells, q, PED_LAYERS):
				open = true
				break
		if not open:
			interior += 1
			if interior <= 25:
				print("     interior edging at (%.2f, %.2f)" % [cen3.x, cen3.y])
	print("   edging triangles not on the outer boundary: %d / %d" % [interior, edge_tris.size()])
	_check(edge_tris.size() > 0 and interior <= edge_tris.size() / 500, "edging lies only on the outer boundary of the pedestrian union")


func _covered(cells: Dictionary, p: Vector2, layers: Array[String]) -> bool:
	var c0: Vector2i = Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var c: Vector2i = c0 + Vector2i(dx, dz)
			if not cells.has(c):
				continue
			for tri: Array in cells[c]:
				if String(tri[3]) in layers and Geometry2D.point_is_inside_triangle(p, tri[0], tri[1], tri[2]):
					return true
	return false


func _test_trees(idx: Dictionary) -> void:
	var gsb: GDScript = load(GSB_PATH) as GDScript
	var n: int = int(gsb.call("get_tree_count"))
	var tinfo: Dictionary = idx.get("trees", {})
	print("   trees: total %d, osm %d, fill %s" % [n, int(tinfo.get("osm", 0)), str(tinfo.get("fill", "?"))])
	_check(n >= 5000, "tree count >= 5000")
	_check(int(tinfo.get("osm", 0)) >= 5000, "OSM trees kept >= 5000 of 5442")
	# no tree trunk inside a building
	OsmCampusLoader.ensure_loaded()
	var data: PackedFloat32Array = gsb.call("get_tree_data")
	var bad: int = 0
	for i: int in range(0, data.size(), 6 * 7):  # every 7th tree
		if OsmCampusLoader.is_point_inside_any_building(Vector2(data[i], data[i + 2])):
			bad += 1
	print("   sampled trees inside buildings: %d" % bad)
	_check(bad == 0, "no tree inside a building footprint (1/7 sample)")


func _test_builders() -> void:
	var t0: int = Time.get_ticks_msec()
	var ps: Node3D = _psb.call("build", null)
	var st: Dictionary = _psb.call("get_last_stats")
	_check(ps != null and ps.name == &"PedestrianSurfaces" and int(st.get("instances", 0)) > 300,
		"PedestrianSurfaceBuilder.build -> PedestrianSurfaces (%s)" % JSON.stringify(st))
	# draw/node budget (lod): merged meshes, <= 3 MeshInstance3D per chunk
	var n_chunks: int = (_psb.call("load_index") as Dictionary).get("chunks", {}).size()
	_check(ps != null and ps.get_node_or_null("paving") != null and int(st.get("instances", 0)) <= 3 * n_chunks,
		"paving merged per chunk x draped group (%d meshes / %d chunks)" % [int(st.get("instances", 0)), n_chunks])
	# footbridge decks: built, collidable, deck top within 0.3 m of the ground at both ends
	var fbn: Node = ps.get_node_or_null("Footbridges") if ps != null else null
	var fb_ok: int = 0
	if fbn != null:
		for mi: Node in fbn.get_children():
			if mi is MeshInstance3D and mi.get_node_or_null("Collision/CollisionShape3D") != null \
					and ((mi.get_node("Collision/CollisionShape3D") as CollisionShape3D).shape is ConcavePolygonShape3D):
				fb_ok += 1
	_check(int(st.get("footbridges", 0)) >= 10 and fb_ok == int(st.get("footbridges", 0)),
		"footbridge decks built with trimesh collision (%d / %d)" % [fb_ok, int(st.get("footbridges", 0))])
	if ps != null:
		ps.free()
	var gsb: GDScript = load(GSB_PATH) as GDScript
	var gs: Node3D = gsb.call("build", null)
	var gst: Dictionary = gsb.call("get_last_stats")
	_check(gs != null and gs.name == &"Greenspace" and gs.get_node_or_null("Trees") != null and int(gst.get("water_meshes", 0)) > 10,
		"GreenspaceBuilder.build -> Greenspace (%s)" % JSON.stringify(gst))
	for kd: int in [0, 3]:
		for lod: int in 2:
			var m: ArrayMesh = gsb.call("get_tree_mesh", kd, lod)
			var tris: int = (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			print("   %s LOD%d tris: %d" % ["oak" if kd == 0 else "spruce", lod, tris])
			if kd == 3:
				_check(tris <= (800 if lod == 0 else 250), "spruce LOD%d within tri budget (%d)" % [lod, tris])
	var trees_n: Node = gs.get_node_or_null("Trees") if gs != null else null
	if trees_n != null:
		var n_mmi: int = 0
		for ln: Node in trees_n.get_children():
			n_mmi += ln.get_child_count()
		var n_lod0: int = trees_n.get_node("LOD0").get_child_count()
		var lod1_shadow: int = 0
		for c: Node in trees_n.get_node("LOD1").get_children():
			if (c as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				lod1_shadow += 1
		print("   tree MultiMeshInstance3D nodes: %d (LOD0 %d)" % [n_mmi, n_lod0])
		_check(n_mmi < 1700 and n_lod0 < 900, "tree node count bounded for CPU culling (%d, LOD0 %d)" % [n_mmi, n_lod0])
		_check(lod1_shadow == 0, "tree LOD1 casts no shadows (%d casting)" % lod1_shadow)
	if gs != null:
		gs.free()
	print("   builders total %d ms" % (Time.get_ticks_msec() - t0))


func _test_walk_graph() -> void:
	if not ResourceLoader.exists(GRAPH_PATH):
		_check(false, "CampusPathGraph.gd exists")
		return
	var gscr: GDScript = load(GRAPH_PATH) as GDScript
	var t0: int = Time.get_ticks_usec()
	var g: Dictionary = gscr.call("get_walk_graph")
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var nodes: PackedVector3Array = g.get("nodes", PackedVector3Array())
	var adj: Array = g.get("adj", [])
	var kind: PackedByteArray = g.get("kind", PackedByteArray())
	var poi: Dictionary = g.get("poi", {})
	print("   walk graph: %d nodes, %d POIs, load %.1f ms" % [nodes.size(), poi.size(), ms])
	_check(nodes.size() > 5000 and adj.size() == nodes.size() and kind.size() == nodes.size(), "walk graph arrays consistent")
	_check(ms < 1000.0, "walk graph load < 1 s")
	OsmCampusLoader.ensure_loaded()
	var inside: int = 0
	for p: Vector3 in nodes:
		if OsmCampusLoader.is_point_inside_any_building(Vector2(p.x, p.z)):
			inside += 1
	_check(inside == 0, "no walk-graph node inside a building footprint (%d)" % inside)
	var sym: bool = true
	var edges: int = 0
	for i: int in adj.size():
		for j: int in (adj[i] as PackedInt32Array):
			edges += 1
			if not (adj[j] as PackedInt32Array).has(i):
				sym = false
	_check(sym and edges > nodes.size(), "adjacency undirected (%d half-edges)" % edges)
	var kinds: Dictionary = {}
	for k: int in kind:
		kinds[k] = int(kinds.get(k, 0)) + 1
	print("   node kinds: %s" % str(kinds))
	_check(kinds.has(1) and kinds.has(2) and kinds.has(3) and kinds.has(4), "graph has sidewalks, crosswalks, plazas and stairs")
	var names: String = ""
	var per_kind: Dictionary = {}
	for id: StringName in poi.keys():
		var e: Dictionary = poi[id]
		names += String(e.get("name", "")).to_lower() + "|"
		per_kind[e["kind"]] = int(per_kind.get(e["kind"], 0)) + 1
		if int(e["node"]) < 0 or int(e["node"]) >= nodes.size():
			_check(false, "POI %s node index valid" % id)
	print("   POIs by kind: %s" % str(per_kind))
	var missing: Array[String] = []
	for want: String in ["ford", "wiley", "tarkington", "cary", "earhart", "hillenbrand", "meredith", "harrison", "shreve",
			"windsor", "owen", "mccutcheon", "honors", "hawkins", "hilltop", "frieda parker", "winifred parker", "3rd and west",
			"aspire", "fowler", "south hall"]:
		if names.find(want) < 0:
			missing.append(want)
	_check(missing.is_empty(), "residence-hall POIs present (missing: %s)" % str(missing))
	_check(int(per_kind.get(&"dining", 0)) >= 5, "dining POIs >= 5")
	_check(int(per_kind.get(&"academic", 0)) >= 60, "academic POIs >= 60")
	var y0: float = float(gscr.call("get_ground_height", Vector2(0.0, -30.0)))
	_check(absf(y0) < 200.0, "get_ground_height works (%.2f)" % y0)


# StreetLife: chunks around the Bell Tower / Memorial Mall / Armstrong. Props sit on the terrain (no y = 0 assumption),
# no parked cars / barricades / gates at the Bell Tower, no furniture on a carriageway, >= 1.5 m from tree trunks.
func _test_street_life() -> void:
	var sl: GDScript = load("res://procgen/OsmStreetLifePopulator.gd") as GDScript
	var td: GDScript = load("res://procgen/terrain/TerrainData.gd") as GDScript
	td.call("ensure_loaded")
	var gsb: GDScript = load(GSB_PATH) as GDScript
	var trees: PackedFloat32Array = gsb.call("get_tree_data")
	var tgrid: Dictionary = {}
	for i: int in range(0, trees.size() - 5, 6):
		var c: Vector2i = Vector2i(floori(trees[i] / 4.0), floori(trees[i + 2] / 4.0))
		if not tgrid.has(c):
			tgrid[c] = []
		(tgrid[c] as Array).append(Vector2(trees[i], trees[i + 2]))
	var t0: int = Time.get_ticks_msec()
	var n_props: int = 0
	var bad_y: int = 0
	var bell_bad: int = 0
	var road_bad: int = 0
	var tree_bad: int = 0
	var gates: int = 0
	var worst_y: float = 0.0
	for ch: Vector2i in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(0, -3), Vector2i(-1, -3), Vector2i(0, -4)]:
		var root: Node3D = sl.call("build_chunk_street_life", ch)
		if root == null:
			continue
		for mmi: Node in root.find_children("*", "MultiMeshInstance3D", true, false):
			var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			var base: Transform3D = root.transform * (mmi as Node3D).transform
			var nm: String = String(mmi.name)
			var grounded: bool = nm in ["MMI_CampusBenches", "MMI_TrashBins", "MMI_Bollards", "MMI_FireHydrants",
				"MMI_WayfindingKiosks", "MMI_Streetlamps", "MMI_BikeRacks"]
			# headless (dummy renderer) does not keep MultiMesh buffers; the populator stores the transforms as meta
			var xfs: Array = (mmi as Node).get_meta(&"instance_transforms", [])
			if xfs.size() != mm.instance_count:
				_check(false, "%s instance_transforms meta matches (%d)" % [String(mmi.name), xfs.size()])
			for xf: Transform3D in xfs:
				var o: Vector3 = (base * xf).origin
				var xz: Vector2 = Vector2(o.x, o.z)
				n_props += 1
				if nm == "MMI_CheckpointGates":
					gates += 1
				if nm in ["MMI_ParkedSedans", "MMI_Barricades", "MMI_CheckpointGates", "MMI_SpinScooters"] and xz.distance_to(Vector2(0, -1)) < 45.0:
					bell_bad += 1
				if not grounded:
					continue
				var h: float = float(td.call("height_at", o.x, o.z))
				var dy: float = o.y - h
				if absf(dy) > absf(worst_y):
					worst_y = dy
				if dy > 0.12 or dy < -0.6:
					bad_y += 1
				if nm != "MMI_Bollards" and (OsmCampusLoader.is_point_on_any_road(xz, 0.0) or bool(sl.call("_on_carriageway", xz, 0.0))):
					road_bad += 1
					print("     on carriageway: %s at (%.1f, %.1f)" % [nm, xz.x, xz.y])
				var c0: Vector2i = Vector2i(floori(xz.x / 4.0), floori(xz.y / 4.0))
				for dz: int in range(-1, 2):
					for dx: int in range(-1, 2):
						for tp: Vector2 in tgrid.get(c0 + Vector2i(dx, dz), []):
							if tp.distance_to(xz) < 1.45:
								tree_bad += 1
		root.free()
	print("   street life: %d props in 7 chunks (%d ms), worst grounded dy %.2f m, gates %d" % [n_props, Time.get_ticks_msec() - t0, worst_y, gates])
	_check(n_props > 50, "street life builds props around the core (%d)" % n_props)
	_check(bad_y == 0, "grounded street props sit on the terrain (dy in [-0.6, 0.12]; %d off)" % bad_y)
	_check(bell_bad == 0, "no sedans / scooters / barricades / gates within 45 m of the Bell Tower (%d)" % bell_bad)
	_check(road_bad == 0, "no street furniture on a carriageway (%d)" % road_bad)
	_check(tree_bad == 0, "street furniture >= 1.5 m from tree trunks (%d)" % tree_bad)
	_check(gates == 0, "no AURELIUS checkpoint gates (disabled)")
