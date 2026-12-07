extends SceneTree
## Headless: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_sectors.gd

const SectorDefs := preload("res://gameplay/match/SectorDefs.gd")
const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")

var fails: int = 0
var passes: int = 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
	else:
		fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	SectorDefs.reload()
	print("poi.json override: ", SectorDefs.has_poi_override())
	test_defs_valid()
	test_no_overlap()
	test_landmarks()
	test_bosses()
	test_rest_stops()
	test_picks()
	test_escort_path()
	test_route_defs()
	print("--- test_sectors: %d passed, %d failed" % [passes, fails])
	if fails == 0:
		print("PASS: test_sectors")
	quit(1 if fails > 0 else 0)


func test_defs_valid() -> void:
	var all: Array = SectorDefs.get_all()
	check(all.size() == 7, "get_all returns 7 sectors (got %d)" % all.size())
	for id: StringName in SectorDefs.SECTOR_IDS:
		var d: Dictionary = SectorDefs.get_def(id)
		check(not d.is_empty(), "%s def exists" % id)
		if d.is_empty():
			continue
		for k: String in ["id", "name", "short_name", "flavor", "polygon", "center", "radius", "drop_point",
				"rest_stop_ids", "rest_stops", "boss_ids", "color", "objective_slots", "escort_path", "spawn_hints"]:
			check(d.has(k), "%s has key %s" % [id, k])
		check(StringName(str(d.id)) == id, "%s id matches" % id)
		var poly: PackedVector2Array = d.polygon
		check(poly.size() >= 4, "%s polygon >= 4 verts (%d)" % [id, poly.size()])
		check(SectorDefs.polygon_area(poly) > 10000.0, "%s polygon area sane (%.0f)" % [id, SectorDefs.polygon_area(poly)])
		check(Geometry2D.triangulate_polygon(poly).size() > 0, "%s polygon is simple (triangulates)" % id)
		var c: Vector3 = d.center
		check(MatchUtil.point_in_polygon(Vector2(c.x, c.z), poly), "%s center inside polygon" % id)
		var dp: Vector3 = d.drop_point
		check(MatchUtil.point_in_polygon(Vector2(dp.x, dp.z), poly), "%s drop_point inside polygon %s" % [id, dp])
		if id != &"S2":
			check(SectorDefs.edge_distance(Vector2(dp.x, dp.z), poly) >= 5.0, "%s drop_point >= 5 m inside the edge (%.1f)" % [id, SectorDefs.edge_distance(Vector2(dp.x, dp.z), poly)])
			check(Vector2(dp.x, dp.z).distance_to(Vector2(0, 10)) < float(d.radius) + 400.0, "%s drop_point faces the hub" % id)
		check(float(d.radius) > 50.0, "%s radius > 50" % id)
		check(d.color is Color, "%s color is Color" % id)
		check(str(d.flavor).length() > 10, "%s has flavor text" % id)
		var slots: Array = d.objective_slots
		check(slots.size() >= 5, "%s >= 5 objective slots (%d)" % [id, slots.size()])
		for i: int in slots.size():
			var sl: Dictionary = slots[i]
			var sp: Vector3 = sl.pos
			check(MatchUtil.point_in_polygon(Vector2(sp.x, sp.z), poly), "%s slot %d (%s) inside polygon" % [id, i, sl.get("label", "")])
			check(str(sl.get("label", "")) != "", "%s slot %d has label" % [id, i])
			var types: Array = sl.get("types", [])
			check(not types.is_empty(), "%s slot %d has types" % [id, i])
			for t: Variant in types:
				check(SectorDefs.OBJECTIVE_TYPES.has(StringName(str(t))), "%s slot %d type %s known" % [id, i, t])
				if StringName(str(t)) == &"escort_train":
					check(id == &"S3", "escort only in S3 (found in %s)" % id)
		var hints: Array = d.spawn_hints
		check(hints.size() >= 4, "%s >= 4 spawn hints" % id)
		for h: Variant in hints:
			var hv: Vector3 = h
			check(MatchUtil.point_in_polygon(Vector2(hv.x, hv.z), poly), "%s spawn hint %s inside" % [id, hv])
	check(not SectorDefs.POOL.has(&"S2"), "S2 excluded from random pool")
	check(SectorDefs.POOL.size() == 6, "pool has 6 sectors")


func test_no_overlap() -> void:
	var ids: Array = SectorDefs.SECTOR_IDS
	for i: int in ids.size():
		for j: int in range(i + 1, ids.size()):
			var a: PackedVector2Array = SectorDefs.get_polygon(ids[i])
			var b: PackedVector2Array = SectorDefs.get_polygon(ids[j])
			var area: float = 0.0
			for p: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
				area += SectorDefs.polygon_area(p)
			check(area < 1.0, "%s and %s overlap area %.2f m2 < 1" % [ids[i], ids[j], area])


func test_landmarks() -> void:
	var n: int = 0
	for lm: Array in SectorDefs.LANDMARKS:
		var got: StringName = SectorDefs.sector_id_at(lm[1])
		check(got == StringName(lm[2]), "landmark %s -> %s (got %s)" % [lm[0], lm[2], got])
		n += 1
	check(n >= 20, "at least 20 landmarks tested (%d)" % n)
	check(SectorDefs.sector_id_at(Vector2(5000, 5000)) == &"", "far point -> no sector")
	check(SectorDefs.sector_id_at_pos(Vector3(0, 12, 0)) == &"S2", "sector_id_at_pos Bell Tower -> S2")
	print("landmarks checked: ", n)


func test_bosses() -> void:
	for bid: Variant in SectorDefs.BOSSES.keys():
		var b: Dictionary = SectorDefs.get_boss(bid)
		check(not b.is_empty(), "boss %s via get_boss" % bid)
		for k: String in ["name", "display_name", "arena", "sector", "radius"]:
			check(b.has(k), "boss %s has %s" % [bid, k])
		var ar: Vector3 = b.arena
		var sid: StringName = SectorDefs.sector_id_at(Vector2(ar.x, ar.z))
		check(sid == StringName(b.sector), "boss %s arena lies in its sector %s (got %s)" % [bid, b.sector, sid])
	for d: Dictionary in SectorDefs.get_all():
		for bid2: Variant in d.boss_ids:
			check(SectorDefs.BOSSES.has(StringName(str(bid2))), "%s boss id %s exists" % [d.id, bid2])
	for cid: StringName in [&"hydra_pump", &"apollo_mech", &"gridiron_juggernaut", &"phantom_elliott", &"union_mainframe", &"carillon_overlord"]:
		check(SectorDefs.BOSSES.has(cid), "contract boss %s defined" % cid)
	check(SectorDefs.get_boss(&"nope").is_empty(), "unknown boss -> {}")


func test_rest_stops() -> void:
	var stops: Array = []
	for k: Variant in SectorDefs.REST_STOP_POINTS.keys():
		var v: Vector2 = SectorDefs.REST_STOP_POINTS[k]
		stops.append({"id": String(k), "x": v.x, "z": v.y})
	var m: Dictionary = SectorDefs.match_stops_to_sectors(stops)
	check(m.size() == stops.size(), "all stops matched")
	for d: Dictionary in SectorDefs.get_all():
		for rs: Variant in d.rest_stop_ids:
			var rid := StringName(str(rs))
			if m.has(rid):
				check(m[rid] == StringName(d.id), "rest stop %s listed in %s lies there (geom says %s)" % [rid, d.id, m[rid]])
	var n3 := Node3D.new()
	n3.name = "ford"
	n3.position = Vector3(-472, 0, -534)
	var m2: Dictionary = SectorDefs.match_stops_to_sectors([n3, {"id": "ll", "lat": 40.4272802, "lon": -86.9140682}])
	check(m2.get(&"ford", &"") == &"S4", "Node3D stop matched to S4")
	check(m2.get(&"ll", &"") == &"S2", "lat/lon stop at origin matched to S2")
	n3.free()
	print("rest stops: ", m)


func test_picks() -> void:
	var ids: Array = SectorDefs.SECTOR_IDS
	for id: StringName in ids:
		var variety: Dictionary = {}
		var nondistinct: int = 0
		for s: int in range(200):
			var seed_v: int = hash([s * 7919 + 13, id])
			var a: Array = SectorDefs.pick_objectives(id, seed_v)
			var b: Array = SectorDefs.pick_objectives(id, seed_v)
			check(a.size() == 3, "%s seed %d -> 3 picks (%d)" % [id, s, a.size()])
			check(str(a) == str(b), "%s seed %d deterministic" % [id, s])
			var slots_seen: Dictionary = {}
			var types_seen: Dictionary = {}
			var key: String = ""
			for p: Dictionary in a:
				for k: String in ["slot_index", "type", "pos", "label", "params"]:
					if not p.has(k):
						check(false, "%s pick missing %s" % [id, k])
				slots_seen[int(p.slot_index)] = true
				types_seen[StringName(p.type)] = true
				key += "%d:%s," % [int(p.slot_index), p.type]
				if id != &"S3":
					check(StringName(p.type) != &"escort_train", "%s never picks escort" % id)
				var def: Dictionary = SectorDefs.get_def(id)
				var sl: Dictionary = def.objective_slots[int(p.slot_index)]
				check((sl.types as Array).has(p.type) or (sl.types as Array).has(StringName(p.type)), "%s pick type %s allowed by slot" % [id, p.type])
			check(slots_seen.size() == 3, "%s seed %d distinct slots" % [id, s])
			if types_seen.size() < 3:
				nondistinct += 1
			variety[key] = true
			var last: Dictionary = a[a.size() - 1]
			match id:
				&"S3":
					check(StringName(last.type) == &"escort_train", "S3 escort is last (got %s)" % last.type)
					check((last.params.get("path", []) as Array).size() >= 2, "S3 escort pick carries a path")
				&"S4":
					check(str(last.label).contains("Cary"), "S4 finale is Cary Quad clocktower (got %s)" % last.label)
					check(StringName(last.type) in [&"hold_zone", &"hack_sentry"], "S4 finale is hold/hack")
				&"S5":
					check(str(last.label).contains("Meredith"), "S5 finale is Meredith courtyard (got %s)" % last.label)
					check(StringName(last.type) == &"hold_zone", "S5 finale is hold_zone")
		check(nondistinct == 0, "%s picks have 3 distinct types for all 200 seeds (non-distinct: %d)" % [id, nondistinct])
		check(variety.size() >= 5, "%s picks vary across seeds (%d combos)" % [id, variety.size()])
		print("%s: %d distinct pick combos over 200 seeds" % [id, variety.size()])
	check(SectorDefs.pick_objectives(&"S9", 1).is_empty(), "unknown sector -> no picks")


func test_escort_path() -> void:
	for d: Dictionary in SectorDefs.get_all():
		var path: Array = d.escort_path
		if StringName(d.id) == &"S3":
			var L: float = SectorDefs.polyline_length(path)
			check(L >= 350.0 and L <= 550.0, "S3 escort path length %.1f in [350,550]" % L)
			check(path.size() >= 3, "S3 escort path has >= 3 points")
			var poly: PackedVector2Array = d.polygon
			for v: Variant in path:
				var pv: Vector3 = v
				check(MatchUtil.point_in_polygon(Vector2(pv.x, pv.z), poly), "escort point %s inside S3" % pv)
			print("S3 escort path: %.1f m, %d pts, ~%.0f s at 2.5 m/s" % [L, path.size(), L / 2.5])
		else:
			check(path.is_empty(), "%s has no escort path" % d.id)


func test_route_defs() -> void:
	var r: Dictionary = SectorDefs.get_route_defs()
	check(r.has("sectors") and r.has("bosses"), "route defs bundle")
	check((r.sectors as Dictionary).size() == 7, "route defs 7 sectors")
	# printing the table for the report
	for d: Dictionary in SectorDefs.get_all():
		var poly: PackedVector2Array = d.polygon
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		for p: Vector2 in poly:
			mn = mn.min(p)
			mx = mx.max(p)
		print("%s | %s | slots %d | stops %s | bosses %s | bbox x[%d,%d] z[%d,%d] | drop %s" % [d.id, d.name,
			(d.objective_slots as Array).size(), d.rest_stop_ids, d.boss_ids, int(mn.x), int(mx.x), int(mn.y), int(mx.y), d.drop_point])
