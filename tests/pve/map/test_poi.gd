extends SceneTree
## MAP team test: data/purdue/poi.json (spawn, sectors S1..S7, dining, landmarks, residence halls).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_poi.gd

const Loader := preload("res://world/osm/OsmCampusLoader.gd")
const POI_PATH: String = "res://data/purdue/poi.json"
const SECTOR_DEFS_PATH: String = "res://gameplay/match/SectorDefs.gd"

const COURTS: Array[String] = ["Earhart", "Ford", "Hillenbrand", "Wiley", "Windsor"]
const REST_STOP_IDS: Array[String] = ["ford", "wiley", "earhart", "hillenbrand", "windsor", "petes_za", "onebowl",
	"chickfila", "on_the_go", "starbucks_pmu", "starbucks_walc"]
const REQUIRED_GROUPS: Array[String] = ["Cary Quadrangle", "Earhart Hall", "Harrison Hall", "Hawkins Hall",
	"Hillenbrand Hall", "Honors College and Residences", "McCutcheon Hall", "Meredith Hall", "Owen Hall",
	"Shreve Hall", "Tarkington Hall", "Wiley Hall", "Windsor Halls", "First Street Towers",
	"Frieda / Winifred Parker Halls", "Hilltop Apartments", "South Hall", "3rd and West",
	"Aspire at Discovery Park", "Fowler Memorial House"]
const REQUIRED_LANDMARKS: Array[String] = ["bell_tower", "engineering_fountain", "loeb_fountain", "hovde_hall", "pmu",
	"ross_ade", "mackey_arena", "elliott_hall", "armstrong_hall", "walc", "unfinished_p", "lambert_fieldhouse",
	"corec", "stewart_center", "krannert", "lawson_hall"]

var _fails: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		print("FAIL: ", label)
		_fails += 1


static func _v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3(NAN, NAN, NAN)


static func _poly(a: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	if a is Array:
		for p: Variant in a:
			if p is Array and (p as Array).size() >= 2:
				out.append(Vector2(float(p[0]), float(p[1])))
	return out


func _ground_ok(p: Vector3, tol: float, label: String) -> void:
	var gy: float = Loader.get_ground_height(Vector2(p.x, p.z))
	_check(absf(p.y - gy) <= tol, "%s y=%.2f vs ground %.2f (tol %.1f)" % [label, p.y, gy, tol])


func _init() -> void:
	var t0: int = Time.get_ticks_msec()
	_check(FileAccess.file_exists(POI_PATH), "poi.json exists")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POI_PATH))
	_check(parsed is Dictionary, "poi.json parses to a Dictionary")
	if not (parsed is Dictionary):
		_finish()
		return
	var root: Dictionary = parsed
	_check(Loader.ensure_loaded(), "OsmCampusLoader.ensure_loaded()")
	for k: String in ["transform", "spawn", "spawn_plaza", "sectors", "landmarks", "dining", "residence_halls",
			"residence_groups", "pois", "bounds_m"]:
		_check(root.has(k), "top-level key '%s'" % k)

	# ---- transform
	var tr: Dictionary = root.get("transform", {})
	_check(is_equal_approx(float(tr.get("origin_lat", 0.0)), 40.4272802) and is_equal_approx(float(tr.get("origin_lon", 0.0)), -86.9140682),
		"transform origin = Bell Tower")
	_check(absf(float(tr.get("datum_navd88_m", 0.0)) - 189.8946) < 0.01, "transform datum 189.8946 m NAVD88")

	# ---- spawn
	var sp: Vector3 = _v3((root.get("spawn", {}) as Dictionary).get("pos", []))
	_check(sp.is_finite() and Vector2(sp.x, sp.z).length() < 30.0, "spawn at the Bell Tower plaza %s" % sp)
	_ground_ok(sp, 0.5, "spawn on ground")
	_check(not Loader.is_point_inside_any_building(Vector2(sp.x, sp.z)), "spawn not inside a building")

	# ---- sectors
	var secs: Array = root.get("sectors", [])
	_check(secs.size() == 7, "7 sectors (got %d)" % secs.size())
	var ids: Array[String] = []
	var polys: Array[PackedVector2Array] = []
	for s: Variant in secs:
		var sd: Dictionary = s
		var sid: String = str(sd.get("id", ""))
		ids.append(sid)
		var poly: PackedVector2Array = _poly(sd.get("polygon", []))
		polys.append(poly)
		var c: Vector3 = _v3(sd.get("center", []))
		_check(poly.size() >= 3 and _poly(sd.get("polygon_xz", [])).size() == poly.size(), "%s polygon (%d pts) + polygon_xz" % [sid, poly.size()])
		_check(Geometry2D.is_point_in_polygon(Vector2(c.x, c.z), poly), "%s center inside polygon" % sid)
		_check(float(sd.get("radius", 0.0)) > 50.0 and str(sd.get("name", "")) != "", "%s name + radius" % sid)
		_ground_ok(c, 0.5, "%s center" % sid)
	for want: String in ["S1", "S2", "S3", "S4", "S5", "S6", "S7"]:
		_check(want in ids, "sector %s present" % want)
	var overlap_bad: int = 0
	for i: int in polys.size():
		for j: int in range(i + 1, polys.size()):
			for inter: PackedVector2Array in Geometry2D.intersect_polygons(polys[i], polys[j]):
				var a: float = absf(_area(inter))
				if a > 1.0:
					overlap_bad += 1
					print("INFO: overlap %s/%s %.0f m2" % [ids[i], ids[j], a])
	_check(overlap_bad == 0, "sector polygons do not overlap")

	# ---- dining
	var dining: Array = root.get("dining", [])
	var court_names: Array[String] = []
	var rs_ids: Array[String] = []
	var door_inside: int = 0
	var campus_n: int = 0
	for d: Variant in dining:
		var dd: Dictionary = d
		if str(dd.get("type", "")) == "court":
			court_names.append(str(dd.get("name", "")))
		if dd.has("rest_stop_id"):
			rs_ids.append(str(dd["rest_stop_id"]))
		if str(dd.get("type", "")) != "offcampus":
			campus_n += 1
			var dp: Vector3 = _v3(dd.get("door_pos", []))
			if not dp.is_finite() or Loader.is_point_inside_any_building(Vector2(dp.x, dp.z)):
				door_inside += 1
				print("INFO: door inside building: %s %s" % [dd.get("id"), dp])
	print("INFO: dining=%d campus=%d courts=%s" % [dining.size(), campus_n, court_names])
	for c_name: String in COURTS:
		_check(c_name in court_names, "dining court %s" % c_name)
	for rid: String in REST_STOP_IDS:
		_check(rid in rs_ids, "rest_stop_id %s mapped" % rid)
	_check(campus_n >= 30, "campus dining outlets >= 30 (%d)" % campus_n)
	_check(door_inside <= 2, "campus dining door_pos outside buildings (%d inside)" % door_inside)

	# ---- landmarks
	var lm_by_id: Dictionary = {}
	for l: Variant in root.get("landmarks", []):
		lm_by_id[str((l as Dictionary).get("id", ""))] = l
	for lid: String in REQUIRED_LANDMARKS:
		_check(lm_by_id.has(lid), "landmark %s" % lid)
	if lm_by_id.has("bell_tower"):
		var bt: Vector3 = _v3((lm_by_id["bell_tower"] as Dictionary)["pos"])
		_check(Vector2(bt.x, bt.z).length() < 3.0 and absf(float((lm_by_id["bell_tower"] as Dictionary).get("height", 0.0)) - 48.8) < 0.5,
			"bell tower at origin, 48.8 m")
	if lm_by_id.has("pmu"):
		var e: Vector3 = _v3((lm_by_id["pmu"] as Dictionary).get("entrance", []))
		_check(e.distance_to(Vector3(199.2, -1.09, 239.4)) < 0.5, "PMU entrance = builder value")
	for lid: String in ["hovde_hall", "pmu", "mackey_arena", "elliott_hall", "armstrong_hall", "walc"]:
		if lm_by_id.has(lid):
			var ld: Dictionary = lm_by_id[lid]
			var fc: Vector3 = _v3(ld.get("footprint_center", []))
			var p: Vector3 = _v3(ld.get("pos", []))
			_check(ld.has("building_id") and Vector2(fc.x, fc.z).distance_to(Vector2(p.x, p.z)) < 120.0,
				"landmark %s matched to its building footprint" % lid)

	# ---- residence halls
	var halls: Array = root.get("residence_halls", [])
	var groups: Dictionary = {}
	var bad_ent: int = 0
	for h: Variant in halls:
		var hd: Dictionary = h
		groups[str(hd.get("group", ""))] = true
		var ent: Vector3 = _v3(hd.get("entrance", []))
		if not ent.is_finite() or absf(ent.y - Loader.get_ground_height(Vector2(ent.x, ent.z))) > 0.5:
			bad_ent += 1
	print("INFO: residence_halls=%d groups=%d" % [halls.size(), groups.size()])
	_check(halls.size() >= 60, "residence hall buildings >= 60 (%d)" % halls.size())
	_check(halls.size() == Loader.get_residence_halls().size(), "poi halls == OsmCampusLoader.get_residence_halls()")
	for g: String in REQUIRED_GROUPS:
		_check(groups.has(g), "residence group %s" % g)
	_check(bad_ent == 0, "every hall entrance on the ground (%d bad)" % bad_ent)
	var outside: int = 0
	for h: Variant in halls:
		if (h as Dictionary).get("sector", null) == null:
			outside += 1
	_check(outside <= 1, "HFS halls inside a sector (%d outside; Fairway co-op allowed)" % outside)

	# ---- Match integration: SectorDefs consumes our polygons
	var sd_script: Script = load(SECTOR_DEFS_PATH) as Script
	if sd_script != null and sd_script.has_method(&"get_polygon"):
		var p5: PackedVector2Array = sd_script.call(&"get_polygon", &"S5")
		var minx: float = INF
		for v: Vector2 in p5:
			minx = minf(minx, v.x)
		_check(p5.size() >= 3 and minx <= -1400.0, "Match SectorDefs.get_polygon(S5) uses poi.json (min x %.0f)" % minx)
	else:
		print("INFO: SectorDefs.gd not available; skipped Match integration check")

	print("INFO: test time %d ms" % (Time.get_ticks_msec() - t0))
	_finish()


static func _area(p: PackedVector2Array) -> float:
	var a: float = 0.0
	for i: int in p.size():
		var q: Vector2 = p[(i + 1) % p.size()]
		a += p[i].x * q.y - q.x * p[i].y
	return a * 0.5


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
