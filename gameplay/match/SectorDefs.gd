extends RefCounted
## BOILER DOWN sector definitions (static data + loader). No class_name:
##   const SectorDefs := preload("res://gameplay/match/SectorDefs.gd")
##
## Geography is real OSM (computed from .tools/purdue_ref/*.json with the repo frame
##   x = (lon + 86.9140682) * 84740.0827,  z = -(lat - 40.4272802) * 111132.0
## +X east, -Z north, Bell Tower = origin). Polygons are simple, non-overlapping, share edges, and
## follow the real street grid loosely (University St x~-225/-300, Stadium Ave z~-470, Mitch Daniels
## Blvd z~340-370, Grant St x~170, Martin Jischke Dr x~-700/-800).
## Objective slot anchors were nudged off building footprints (>=10 m clearance where a big zone fits).
## Y is always 0 here; callers snap with MatchUtil.ground_y at runtime.
##
## Def schema (Dictionary): {id, name, short_name, flavor, polygon:PackedVector2Array, center:Vector3,
##   radius:float, drop_point:Vector3, rest_stop_ids:Array[StringName], rest_stops (alias), boss_ids:Array,
##   color:Color, objective_slots:[{pos:Vector3, types:Array[StringName], label:String, params:Dictionary}],
##   escort_path:Array[Vector3] (S3 only), spawn_hints:Array[Vector3], in_pool:bool}
##
## Optional overrides: res://data/purdue/poi.json (Map team)
##   {"sectors":[{"id","polygon":[[x,z],...],"objective_slots":[{kind|types, x,z | pos:[x,z], label, params}]}],
##    "pois":[{id,kind,x,z}]}   -- ignored silently if absent/invalid.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")

const POI_PATH: String = "res://data/purdue/poi.json"
const HUB: Vector3 = Vector3(0.0, 0.0, 10.0)
const SECTOR_IDS: Array[StringName] = [&"S1", &"S2", &"S3", &"S4", &"S5", &"S6", &"S7"]
## Random sector pool (S2 = hub / final arena, never rolled).
const POOL: Array[StringName] = [&"S1", &"S3", &"S4", &"S5", &"S6", &"S7"]
const OBJECTIVE_TYPES: Array[StringName] = [&"hack_sentry", &"fix_construction", &"escort_train", &"squirrel_rescue", &"hold_zone"]
const DEFAULT_HOLD_DURATION: float = 60.0
const DROP_INSET: float = 14.0

## Landmark bosses (ids from gameplay/match/CONTRACT.md). arena = real landmark position (Y snapped at runtime).
const BOSSES: Dictionary = {
	&"hydra_pump": {"name": "Hydra Pump", "display_name": "HYDRA PUMP // Engineering Fountain",
		"arena": Vector3(23.0, 0.0, -152.0), "sector": &"S1", "radius": 40.0},
	&"apollo_mech": {"name": "Apollo Mech", "display_name": "APOLLO MECH // Neil Armstrong Hall",
		"arena": Vector3(-107.0, 0.0, -323.0), "sector": &"S1", "radius": 45.0},
	&"gridiron_juggernaut": {"name": "Gridiron Juggernaut", "display_name": "GRIDIRON JUGGERNAUT // Ross-Ade Stadium",
		"arena": Vector3(-376.0, 0.0, -803.0), "sector": &"S6", "radius": 60.0},
	&"phantom_elliott": {"name": "Phantom of Elliott", "display_name": "PHANTOM OF ELLIOTT // Elliott Hall of Music",
		"arena": Vector3(-78.0, 0.0, -65.0), "sector": &"S2", "radius": 40.0},
	&"union_mainframe": {"name": "Union Mainframe", "display_name": "UNION MAINFRAME // Purdue Memorial Union",
		"arena": Vector3(243.0, 0.0, 268.0), "sector": &"S3", "radius": 45.0},
	&"carillon_overlord": {"name": "Carillon Overlord", "display_name": "CARILLON OVERLORD // Purdue Bell Tower",
		"arena": Vector3(0.0, 0.0, 0.0), "sector": &"S2", "radius": 45.0},
}

## Real rest-stop positions (xz) used for the best-effort id lists + tests. Rest Stops owns the real ids.
const REST_STOP_POINTS: Dictionary = {
	&"starbucks_walc": Vector2(144, -214), &"on_the_go": Vector2(-247, -17), &"starbucks_pmu": Vector2(214, 252),
	&"ford": Vector2(-472, -534), &"wiley": Vector2(-576, -158), &"petes_za": Vector2(-562, -371),
	&"chickfila": Vector2(-447, -134), &"earhart": Vector2(-922, 165), &"hillenbrand": Vector2(-1078, 70),
	&"onebowl": Vector2(-772, 93), &"windsor": Vector2(-566, 20),
}

## Named landmark points (xz) -> expected sector. Used by tests and HUD callouts.
const LANDMARKS: Array = [
	["Neil Armstrong Hall", Vector2(-100, -404), &"S1"], ["Potter Engineering", Vector2(147, -27), &"S1"],
	["Mechanical Engineering", Vector2(104, -96), &"S1"], ["Engineering Fountain", Vector2(23, -152), &"S1"],
	["Hampton Hall", Vector2(-57, -331), &"S1"], ["Physics", Vector2(46, -312), &"S1"], ["Knoy Hall", Vector2(254, -66), &"S1"],
	["Bell Tower", Vector2(0, 0), &"S2"], ["Hovde Hall", Vector2(-30, -107), &"S2"], ["WALC", Vector2(69, -5), &"S2"],
	["Stewart Center", Vector2(116, 243), &"S2"], ["Memorial Mall", Vector2(-22, 246), &"S2"], ["Elliott Hall", Vector2(-78, -64), &"S2"],
	["Lawson CS", Vector2(-244, -43), &"S2"], ["Yue-Kong Pao Hall", Vector2(91, 530), &"S2"],
	["Purdue Memorial Union", Vector2(243, 267), &"S3"], ["Chauncey Village", Vector2(550, 350), &"S3"], ["Krannert", Vector2(270, 401), &"S3"],
	["Ford Dining Court", Vector2(-466, -531), &"S4"], ["Wiley Dining Court", Vector2(-576, -157), &"S4"], ["Tarkington Hall", Vector2(-565, -363), &"S4"],
	["Cary Quad", Vector2(-330, -560), &"S4"], ["Owen Hall", Vector2(-562, -550), &"S4"], ["CoRec", Vector2(-714, -133), &"S4"],
	["Earhart", Vector2(-922, 165), &"S5"], ["Hillenbrand", Vector2(-1078, 71), &"S5"], ["Meredith", Vector2(-782, 104), &"S5"],
	["Shreve", Vector2(-926, 58), &"S5"], ["Harrison", Vector2(-1077, 245), &"S5"], ["McCutcheon", Vector2(-1186, 246), &"S5"],
	["Windsor Halls", Vector2(-582, 73), &"S7"], ["Honors North", Vector2(-474, 58), &"S7"], ["Honors South", Vector2(-458, 158), &"S7"],
	["Shealy", Vector2(-564, 139), &"S7"], ["Duhme", Vector2(-563, 188), &"S7"],
	["Ross-Ade Stadium", Vector2(-372, -819), &"S6"], ["Mackey Arena", Vector2(-175, -669), &"S6"], ["Lambert Fieldhouse", Vector2(-156, -540), &"S6"],
	["Slayter Hill", Vector2(-759, -556), &"S6"],
]

static var _cache: Dictionary = {}
static var _pois: Array = []
static var _poi_loaded_from_file: bool = false


# ---------------------------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------------------------

## id -> def (deep copy; safe to mutate).
static func get_defs() -> Dictionary:
	return _defs().duplicate(true)


## Single def (deep copy) or {} if unknown.
static func get_def(id: StringName) -> Dictionary:
	var d: Dictionary = _defs()
	if d.has(StringName(id)):
		return (d[StringName(id)] as Dictionary).duplicate(true)
	return {}


## Array of defs in S1..S7 order (deep copies).
static func get_all() -> Array:
	var out: Array = []
	var d: Dictionary = _defs()
	for id: StringName in SECTOR_IDS:
		if d.has(id):
			out.append((d[id] as Dictionary).duplicate(true))
	return out


## MatchRoute-compatible bundle: {sectors:{id:def}, bosses:{boss_id:{...}}}.
static func get_route_defs() -> Dictionary:
	return {"sectors": get_defs(), "bosses": BOSSES.duplicate(true)}


static func get_boss(boss_id: StringName) -> Dictionary:
	return (BOSSES.get(StringName(boss_id), {}) as Dictionary).duplicate(true)


## Polygon (xz) of a sector; empty if unknown. Used by SectorMapData / minimap.
static func get_polygon(id: StringName) -> PackedVector2Array:
	var d: Dictionary = get_def(id)
	if d.is_empty():
		return PackedVector2Array()
	return d.get("polygon", PackedVector2Array()) as PackedVector2Array


static func get_pois() -> Array:
	_defs()
	return _pois.duplicate(true)


static func has_poi_override() -> bool:
	_defs()
	return _poi_loaded_from_file


## Drops the cache (tests, or after Map writes poi.json at runtime).
static func reload() -> void:
	_cache = {}
	_pois = []
	_poi_loaded_from_file = false


## Sector containing the point, or &"" if none.
static func sector_id_at(xz: Vector2) -> StringName:
	var d: Dictionary = _defs()
	for id: StringName in SECTOR_IDS:
		if d.has(id) and MatchUtil.point_in_polygon(xz, (d[id] as Dictionary)["polygon"]):
			return id
	return &""


static func sector_id_at_pos(pos: Vector3) -> StringName:
	return sector_id_at(Vector2(pos.x, pos.z))


## Rest-stop helper: stops = Array of Dictionaries ({id, x,z | entrance_xz:[x,z] | lat,lon | pos:Vector3})
## or Node3D (uses stop_id / name + global_position). Returns {stop_id:StringName -> sector_id:StringName}.
static func match_stops_to_sectors(stops: Array) -> Dictionary:
	var out: Dictionary = {}
	for s: Variant in stops:
		var sid: StringName = &""
		var xz := Vector2(INF, INF)
		if s is Dictionary:
			var sd: Dictionary = s
			sid = StringName(str(sd.get("id", sd.get("stop_id", ""))))
			xz = _xz_from_dict(sd)
		elif s is Node3D and is_instance_valid(s):
			var n: Node3D = s
			var v: Variant = n.get("stop_id")
			sid = StringName(str(v)) if v != null and str(v) != "" else StringName(n.name)
			var p: Vector3 = n.global_position if n.is_inside_tree() else n.position
			xz = Vector2(p.x, p.z)
		if sid == &"" or not xz.is_finite():
			continue
		out[sid] = sector_id_at(xz)
	return out


## Stop ids (from `stops`, same formats as above) whose position lies inside `sector_id`.
static func stops_in_sector(sector_id: StringName, stops: Array) -> Array:
	var out: Array = []
	var m: Dictionary = match_stops_to_sectors(stops)
	for k: Variant in m.keys():
		if m[k] == StringName(sector_id):
			out.append(k)
	return out


## Deterministic objective picks for a sector. Returns Array of
## {slot_index:int, type:StringName, pos:Vector3, label:String, params:Dictionary}.
## Rules: types distinct where possible; S4/S5 finale slot is always included and last;
## S3 always includes the escort (Boilermaker Special) as its last objective.
static func pick_objectives(sector_id: StringName, rng_seed: int, count: int = 3) -> Array:
	var def: Dictionary = _defs().get(StringName(sector_id), {})
	if def.is_empty():
		return []
	return pick_from_def(def, rng_seed, count)


static func pick_from_def(def: Dictionary, rng_seed: int, count: int = 3) -> Array:
	var slots: Array = def.get("objective_slots", [])
	if slots.is_empty() or count <= 0:
		return []
	var sid: String = str(def.get("id", ""))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%s|objectives" % [rng_seed, sid])
	var forced: Array = []   # slot indices that must be included, appended last
	var others: Array = []
	for i: int in slots.size():
		var sl: Dictionary = slots[i]
		var types: Array = sl.get("types", [])
		var prm: Dictionary = sl.get("params", {})
		if bool(prm.get("finale", false)) or (types.size() == 1 and StringName(str(types[0])) == &"escort_train"):
			forced.append(i)
		else:
			others.append(i)
	# Only one forced slot (first finale/escort found); extras go back into the pool.
	while forced.size() > 1:
		others.append(forced.pop_back())
	if forced.size() > count:
		forced.resize(count)
	# Fisher-Yates shuffle (deterministic).
	others.sort()
	for i: int in range(others.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = others[i]
		others[i] = others[j]
		others[j] = t
	var used: Dictionary = {}
	var forced_entries: Array = []
	for fi: Variant in forced:
		var ft: StringName = _choose_type(slots[int(fi)], used, rng)
		used[ft] = true
		forced_entries.append(_make_pick(def, int(fi), ft))
	var need: int = count - forced_entries.size()
	var picked: Array = []
	var taken: Dictionary = {}
	# pass 1: distinct types
	for idx: Variant in others:
		if picked.size() >= need:
			break
		var cands: Array = []
		for t2: Variant in (slots[int(idx)] as Dictionary).get("types", []):
			var st: StringName = StringName(str(t2))
			if st != &"escort_train" and not used.has(st):
				cands.append(st)
		if cands.is_empty():
			continue
		var tp: StringName = cands[rng.randi_range(0, cands.size() - 1)]
		used[tp] = true
		taken[int(idx)] = true
		picked.append(_make_pick(def, int(idx), tp))
	# pass 2: allow repeats if the sector can't supply distinct types
	for idx2: Variant in others:
		if picked.size() >= need:
			break
		if taken.has(int(idx2)):
			continue
		var tp2: StringName = _choose_type(slots[int(idx2)], {}, rng)
		taken[int(idx2)] = true
		picked.append(_make_pick(def, int(idx2), tp2))
	return picked + forced_entries


## Nearest point on the polygon edge to `to_xz`, pushed `inset` metres inside. For the hub sector returns HUB.
static func compute_drop_point(poly: PackedVector2Array, to_xz: Vector2 = Vector2(HUB.x, HUB.z), inset: float = DROP_INSET) -> Vector3:
	if poly.size() < 3:
		return HUB
	if MatchUtil.point_in_polygon(to_xz, poly):
		return Vector3(to_xz.x, 0.0, to_xz.y)
	var best := Vector2.ZERO
	var best_d: float = INF
	var best_n := Vector2.ZERO
	for i: int in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(to_xz, a, b)
		var d: float = q.distance_to(to_xz)
		if d < best_d:
			best_d = d
			best = q
			var e: Vector2 = (b - a).normalized()
			best_n = Vector2(-e.y, e.x)
	# Push inside: first along hub->edge direction (works at corners), then the edge normals,
	# then march toward the centroid. Require clearance from every edge.
	var clear: float = inset * 0.5
	var dir: Vector2 = (best - to_xz).normalized()
	for cand: Vector2 in [best + dir * inset, best + best_n * inset, best - best_n * inset]:
		if MatchUtil.point_in_polygon(cand, poly) and edge_distance(cand, poly) >= clear:
			return Vector3(cand.x, 0.0, cand.y)
	var c: Vector2 = polygon_centroid(poly)
	for k: int in range(1, 41):
		var p_in: Vector2 = best.lerp(c, float(k) / 40.0)
		if MatchUtil.point_in_polygon(p_in, poly) and edge_distance(p_in, poly) >= clear:
			return Vector3(p_in.x, 0.0, p_in.y)
	return Vector3(c.x, 0.0, c.y)


## Distance from p to the nearest polygon edge.
static func edge_distance(p: Vector2, poly: PackedVector2Array) -> float:
	var best_d: float = INF
	for i: int in poly.size():
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		best_d = minf(best_d, q.distance_to(p))
	return best_d


static func polygon_area(poly: PackedVector2Array) -> float:
	var a: float = 0.0
	for i: int in poly.size():
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) * 0.5


static func polygon_centroid(poly: PackedVector2Array) -> Vector2:
	var a: float = 0.0
	var cx: float = 0.0
	var cy: float = 0.0
	for i: int in poly.size():
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[(i + 1) % poly.size()]
		var cr: float = p.x * q.y - q.x * p.y
		a += cr
		cx += (p.x + q.x) * cr
		cy += (p.y + q.y) * cr
	if absf(a) < 0.0001:
		var s := Vector2.ZERO
		for p2: Vector2 in poly:
			s += p2
		return s / maxf(1.0, float(poly.size()))
	return Vector2(cx / (3.0 * a), cy / (3.0 * a))


static func polyline_length(path: Array) -> float:
	var L: float = 0.0
	for i: int in range(1, path.size()):
		L += (path[i] as Vector3).distance_to(path[i - 1] as Vector3)
	return L


# ---------------------------------------------------------------------------------------------
# Internals
# ---------------------------------------------------------------------------------------------

static func _defs() -> Dictionary:
	if _cache.is_empty():
		_cache = _build_base()
		_apply_poi_overrides(_cache)
		for id: Variant in _cache.keys():
			_finalize(_cache[id])
	return _cache


static func _choose_type(slot: Dictionary, used: Dictionary, rng: RandomNumberGenerator) -> StringName:
	var types: Array = slot.get("types", [])
	var cands: Array = []
	for t: Variant in types:
		var st: StringName = StringName(str(t))
		if not used.has(st):
			cands.append(st)
	if cands.is_empty():
		for t2: Variant in types:
			cands.append(StringName(str(t2)))
	if cands.is_empty():
		return &"hold_zone"
	return cands[rng.randi_range(0, cands.size() - 1)]


static func _make_pick(def: Dictionary, idx: int, type: StringName) -> Dictionary:
	var sl: Dictionary = def["objective_slots"][idx]
	var prm: Dictionary = (sl.get("params", {}) as Dictionary).duplicate(true)
	prm["label"] = str(sl.get("label", "Objective"))
	prm["slot_index"] = idx
	if type == &"hold_zone" and not prm.has("duration"):
		prm["duration"] = DEFAULT_HOLD_DURATION
	if type == &"escort_train":
		var path: Array = def.get("escort_path", [])
		prm["path"] = path.duplicate()
	return {"slot_index": idx, "type": type, "pos": sl["pos"], "label": prm["label"], "params": prm}


static func _finalize(def: Dictionary) -> void:
	var poly: PackedVector2Array = def["polygon"]
	var c: Vector3 = def.get("center", Vector3.ZERO)
	if not MatchUtil.point_in_polygon(Vector2(c.x, c.z), poly):
		var cc: Vector2 = polygon_centroid(poly)
		def["center"] = Vector3(cc.x, 0.0, cc.y)
	var r: float = 0.0
	var cen: Vector3 = def["center"]
	for p: Vector2 in poly:
		r = maxf(r, p.distance_to(Vector2(cen.x, cen.z)))
	def["radius"] = r
	def["drop_point"] = compute_drop_point(poly)
	def["rest_stops"] = (def.get("rest_stop_ids", []) as Array).duplicate()
	def["in_pool"] = StringName(def["id"]) in POOL


static func _xz_from_dict(sd: Dictionary) -> Vector2:
	if sd.has("entrance_xz") and sd["entrance_xz"] is Array and (sd["entrance_xz"] as Array).size() >= 2:
		return Vector2(float(sd["entrance_xz"][0]), float(sd["entrance_xz"][1]))
	if sd.has("pos") and sd["pos"] is Vector3:
		var p: Vector3 = sd["pos"]
		return Vector2(p.x, p.z)
	if sd.has("x") and sd.has("z"):
		return Vector2(float(sd["x"]), float(sd["z"]))
	if sd.has("lat") and sd.has("lon"):
		return MatchUtil.latlon_to_xz(float(sd["lat"]), float(sd["lon"]))
	return Vector2(INF, INF)


static func _slot(label: String, x: float, z: float, types: Array, params: Dictionary = {}) -> Dictionary:
	var ts: Array[StringName] = []
	for t: Variant in types:
		ts.append(StringName(str(t)))
	return {"pos": Vector3(x, 0.0, z), "types": ts, "label": label, "params": params}


static func _v3s(arr: Array) -> Array:
	var out: Array = []
	for a: Variant in arr:
		out.append(Vector3(float(a[0]), 0.0, float(a[1])))
	return out


static func _poly(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for a: Variant in arr:
		out.append(Vector2(float(a[0]), float(a[1])))
	return out


static func _apply_poi_overrides(defs: Dictionary) -> void:
	_poi_loaded_from_file = false
	_pois = []
	if not FileAccess.file_exists(POI_PATH):
		return
	var txt: String = FileAccess.get_file_as_string(POI_PATH)
	if txt.is_empty():
		return
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return
	var root: Dictionary = parsed
	var any: bool = false
	var secs: Variant = root.get("sectors", [])
	if secs is Array:
		for s: Variant in secs:
			if not (s is Dictionary):
				continue
			var sd: Dictionary = s
			var sid: StringName = StringName(str(sd.get("id", "")))
			if not defs.has(sid):
				continue
			var def: Dictionary = defs[sid]
			var pv: Variant = sd.get("polygon", null)
			if pv is Array and (pv as Array).size() >= 3:
				var poly := PackedVector2Array()
				var ok: bool = true
				for pt: Variant in pv:
					if pt is Array and (pt as Array).size() >= 2 and (pt[0] is float or pt[0] is int) and (pt[1] is float or pt[1] is int):
						poly.append(Vector2(float(pt[0]), float(pt[1])))
					else:
						ok = false
						break
				if ok and poly.size() >= 3 and polygon_area(poly) > 100.0:
					def["polygon"] = poly
					any = true
			var slv: Variant = sd.get("objective_slots", null)
			if slv is Array and not (slv as Array).is_empty():
				var slots: Array = []
				for o: Variant in slv:
					var ps: Dictionary = _parse_poi_slot(o)
					if not ps.is_empty():
						slots.append(ps)
				if slots.size() >= 3:
					# keep built-in finale/escort slots if the override has none
					var has_forced: bool = false
					for ps2: Dictionary in slots:
						if bool((ps2["params"] as Dictionary).get("finale", false)) or (&"escort_train" in (ps2["types"] as Array)):
							has_forced = true
					if not has_forced:
						for old: Dictionary in def["objective_slots"]:
							if bool((old["params"] as Dictionary).get("finale", false)) or (&"escort_train" in (old["types"] as Array)):
								slots.append(old)
					def["objective_slots"] = slots
					any = true
	var pois: Variant = root.get("pois", [])
	if pois is Array:
		for p: Variant in pois:
			if p is Dictionary and (p as Dictionary).has("x") and (p as Dictionary).has("z"):
				_pois.append((p as Dictionary).duplicate(true))
				any = true
	_poi_loaded_from_file = any


static func _parse_poi_slot(o: Variant) -> Dictionary:
	if not (o is Dictionary):
		return {}
	var d: Dictionary = o
	var x: float = NAN
	var z: float = NAN
	if d.has("x") and d.has("z"):
		x = float(d["x"])
		z = float(d["z"])
	elif d.get("pos", null) is Array and (d["pos"] as Array).size() >= 2:
		x = float(d["pos"][0])
		z = float(d["pos"][(d["pos"] as Array).size() - 1])
	if is_nan(x) or is_nan(z):
		return {}
	var types: Array = []
	if d.get("types", null) is Array:
		for t: Variant in d["types"]:
			if StringName(str(t)) in OBJECTIVE_TYPES:
				types.append(StringName(str(t)))
	elif d.has("kind") and StringName(str(d["kind"])) in OBJECTIVE_TYPES:
		types.append(StringName(str(d["kind"])))
	if types.is_empty():
		types = [&"hold_zone", &"hack_sentry"]
	var prm: Dictionary = (d.get("params", {}) as Dictionary).duplicate(true) if d.get("params", null) is Dictionary else {}
	return _slot(str(d.get("label", d.get("name", "Objective"))), x, z, types, prm)


static func _build_base() -> Dictionary:
	var d: Dictionary = {}
	# ---- S1 Engineering Mall --------------------------------------------------------------
	d[&"S1"] = {
		"id": &"S1", "name": "Engineering Mall", "short_name": "ENG MALL",
		"flavor": "Where the robots learned thermodynamics from the people they replaced.",
		"polygon": _poly([[-225, -470], [330, -470], [330, 20], [120, 20], [120, -60], [85, -60], [85, -130], [-225, -130]]),
		"center": Vector3(30.0, 0.0, -260.0),
		"rest_stop_ids": [&"starbucks_walc"],
		"boss_ids": [&"hydra_pump", &"apollo_mech"],
		"color": Color(0.95, 0.55, 0.15),
		"objective_slots": [
			_slot("Engineering Fountain plaza", 23, -185, [&"hold_zone", &"hack_sentry"]),
			_slot("Purdue Mall lawn", 70, -200, [&"squirrel_rescue", &"hold_zone"]),
			_slot("Neil Armstrong statue", -107, -323, [&"hack_sentry", &"hold_zone"]),
			_slot("Stadium Mall lawn", -140, -200, [&"squirrel_rescue", &"fix_construction"]),
			_slot("Northwestern Ave garage works", 206, -310, [&"fix_construction", &"hack_sentry"]),
			_slot("Potter-Knoy courtyard", 182, -34, [&"hack_sentry", &"fix_construction"]),
			_slot("Physics-MSEE quad", 112, -280, [&"hold_zone", &"squirrel_rescue"]),
		],
		"escort_path": [],
		"spawn_hints": _v3s([[157, -254], [-222, -466], [-182, -147], [312, -28], [308, -457], [24, -455], [311, -194], [-193, -316], [157, -399], [29, -280]]),
	}
	# ---- S2 Academic Core (hub + final arena; not in the random pool) ------------------------
	d[&"S2"] = {
		"id": &"S2", "name": "Academic Core", "short_name": "CORE",
		"flavor": "The Bell Tower only knows one song now. You will not like it.",
		"polygon": _poly([[-300, -95], [-225, -95], [-225, -130], [85, -130], [85, -60], [120, -60], [120, 20], [170, 20], [170, 560], [-300, 560]]),
		"center": Vector3(0.0, 0.0, 10.0),
		"rest_stop_ids": [&"on_the_go"],
		"boss_ids": [&"phantom_elliott", &"carillon_overlord"],
		"color": Color(0.81, 0.73, 0.57),
		"objective_slots": [
			_slot("Bell Tower plaza", 0, -40, [&"hold_zone"]),
			_slot("Memorial Mall", -22, 250, [&"squirrel_rescue", &"hold_zone"]),
			_slot("Loeb Fountain, Founders Park", -145, 235, [&"hack_sentry", &"squirrel_rescue"]),
			_slot("Academy Park", 120, 176, [&"squirrel_rescue", &"hold_zone"]),
			_slot("Unfinished Block P", 80, 160, [&"hack_sentry", &"hold_zone"]),
			_slot("Mitch Daniels Blvd at the mall", 0, 357, [&"fix_construction"]),
		],
		"escort_path": [],
		"spawn_hints": _v3s([[-47, 46], [-296, 493], [156, 442], [-272, 190], [-273, -76], [-69, 322], [118, 204], [-78, 533], [-110, -114], [-219, 351]]),
	}
	# ---- S3 The Union & State St --------------------------------------------------------------
	d[&"S3"] = {
		"id": &"S3", "name": "The Union & State St", "short_name": "STATE ST",
		"flavor": "State Street construction: started 2019, finished never, now armed.",
		"polygon": _poly([[170, 20], [330, 20], [330, -150], [800, -150], [800, 750], [170, 750]]),
		"center": Vector3(420.0, 0.0, 380.0),
		"rest_stop_ids": [&"starbucks_pmu"],
		"boss_ids": [&"union_mainframe"],
		"color": Color(0.9, 0.2, 0.25),
		"objective_slots": [
			_slot("PMU, De Bedout Plaza", 257, 74, [&"hold_zone", &"hack_sentry"]),
			_slot("Grant St & State St dig site", 330, 367, [&"fix_construction", &"hold_zone"]),
			_slot("Chauncey Hill intersection", 518, 387, [&"fix_construction", &"hack_sentry"]),
			_slot("Tommy Johnston Park", 509, 615, [&"squirrel_rescue", &"hold_zone"]),
			_slot("Krannert plaza", 302, 450, [&"hack_sentry", &"squirrel_rescue"]),
			_slot("Hi Vine corner", 566, 118, [&"hack_sentry", &"squirrel_rescue"]),
			_slot("Boilermaker Special, State St", 215, 364, [&"escort_train"], {"escort": true}),
		],
		# Real OSM polyline: Mitch Daniels Blvd -> West State St, PMU (Grant St) east to Chauncey Hill. ~474 m.
		"escort_path": _v3s([[215, 364], [250, 365], [296, 366], [315, 366], [326, 366], [332, 366], [362, 367], [402, 367],
			[412, 368], [424, 368], [471, 369], [482, 370], [490, 371], [498, 374], [506, 379], [514, 384], [539, 400],
			[561, 414], [588, 430], [602, 440], [612, 449], [618, 453], [657, 478]]),
		"spawn_hints": _v3s([[465, 214], [781, 737], [202, 723], [765, -133], [794, 361], [360, -131], [530, 543], [215, 364], [706, 122], [234, 142]]),
	}
	# ---- S4 North Res Halls ----------------------------------------------------------------
	d[&"S4"] = {
		"id": &"S4", "name": "North Res Halls", "short_name": "NORTH RES",
		"flavor": "Cary Quad's clocktower runs on robot time. It is always 'too late'.",
		"polygon": _poly([[-225, -650], [-225, -95], [-800, -95], [-800, -430], [-660, -430], [-660, -650]]),
		"center": Vector3(-470.0, 0.0, -380.0),
		"rest_stop_ids": [&"ford", &"wiley", &"petes_za", &"chickfila"],
		"boss_ids": [],
		"color": Color(0.25, 0.6, 0.95),
		"objective_slots": [
			_slot("Cary Quad clocktower", -346, -574, [&"hold_zone", &"hack_sentry"], {"finale": true, "duration": 75.0}),
			_slot("Ford Dining Court plaza", -456, -485, [&"hack_sentry", &"fix_construction"]),
			_slot("Tarkington lawn", -500, -380, [&"squirrel_rescue", &"hold_zone"]),
			_slot("Wiley courtyard", -508, -200, [&"squirrel_rescue", &"hack_sentry"]),
			_slot("Owen Hall lot", -620, -600, [&"fix_construction", &"hack_sentry"]),
			_slot("Intramural track by Tark", -730, -354, [&"hold_zone", &"squirrel_rescue"]),
			_slot("First Street by Chick-fil-A", -444, -170, [&"fix_construction", &"hack_sentry"]),
		],
		"escort_path": [],
		"spawn_hints": _v3s([[-563, -339], [-233, -625], [-242, -123], [-627, -646], [-795, -161], [-275, -385], [-512, -137], [-435, -599], [-381, -232], [-635, -479]]),
	}
	# ---- S5 Southwest Res Halls ------------------------------------------------------------
	d[&"S5"] = {
		"id": &"S5", "name": "Southwest Res Halls", "short_name": "SW RES",
		"flavor": "Earhart's dining court is under new management. The new manager has lasers.",
		"polygon": _poly([[-1260, -95], [-700, -95], [-700, 360], [-1260, 360]]),
		"center": Vector3(-960.0, 0.0, 140.0),
		"rest_stop_ids": [&"earhart", &"hillenbrand", &"onebowl"],
		"boss_ids": [],
		"color": Color(0.35, 0.85, 0.45),
		"objective_slots": [
			_slot("Meredith courtyard defense", -790, 145, [&"hold_zone"], {"finale": true, "duration": 75.0, "radius": 12.0}),
			_slot("Earhart-Shreve lawn", -930, 110, [&"squirrel_rescue", &"hack_sentry"]),
			_slot("Hillenbrand front steps", -1008, 70, [&"hack_sentry", &"fix_construction"]),
			_slot("Harrison-McCutcheon green", -1130, 250, [&"squirrel_rescue", &"hold_zone"]),
			_slot("First Street Towers curb", -890, 320, [&"fix_construction", &"hack_sentry"]),
			_slot("Hull Field", -910, -65, [&"squirrel_rescue", &"hold_zone"]),
			_slot("McCutcheon Drive garage", -1142, 30, [&"fix_construction", &"hack_sentry"]),
		],
		"escort_path": [],
		"spawn_hints": _v3s([[-991, 108], [-700, 336], [-1213, 337], [-739, -26], [-1254, 85], [-990, 346], [-853, 208], [-703, 131], [-1134, 180], [-853, 74]]),
	}
	# ---- S6 Athletics District ---------------------------------------------------------------
	d[&"S6"] = {
		"id": &"S6", "name": "Athletics District", "short_name": "ATHLETICS",
		"flavor": "57,000 empty seats, one very angry Juggernaut, and nobody selling nachos.",
		"polygon": _poly([[150, -470], [-225, -470], [-225, -650], [-660, -650], [-660, -430], [-820, -430], [-820, -1000], [150, -1000]]),
		"center": Vector3(-300.0, 0.0, -780.0),
		"rest_stop_ids": [],
		"boss_ids": [&"gridiron_juggernaut"],
		"color": Color(0.75, 0.35, 0.95),
		"objective_slots": [
			_slot("Ross-Ade 50-yard line", -376, -800, [&"hold_zone", &"hack_sentry"]),
			_slot("Mackey Arena plaza", -168, -603, [&"hack_sentry", &"hold_zone"]),
			_slot("Slayter Hill", -759, -556, [&"squirrel_rescue", &"hold_zone"]),
			_slot("Lambert Fieldhouse lot", -80, -545, [&"fix_construction", &"hack_sentry"]),
			_slot("Football Performance Complex", -300, -930, [&"fix_construction", &"hack_sentry"]),
			_slot("Brees Center walk", -166, -760, [&"hack_sentry", &"squirrel_rescue"]),
			_slot("Tailgate lawn", -713, -972, [&"squirrel_rescue", &"fix_construction"]),
		],
		"escort_path": [],
		"spawn_hints": _v3s([[-392, -670], [123, -884], [-801, -469], [-5, -471], [-694, -937], [-336, -980], [-110, -730], [-696, -668], [102, -659], [-137, -980]]),
	}
	# ---- S7 West Quad ----------------------------------------------------------------------
	d[&"S7"] = {
		"id": &"S7", "name": "West Quad", "short_name": "WEST QUAD",
		"flavor": "Windsor's ivy now grows in perfectly straight lines. Regulation height.",
		"polygon": _poly([[-700, -95], [-300, -95], [-300, 360], [-700, 360]]),
		"center": Vector3(-500.0, 0.0, 100.0),
		"rest_stop_ids": [&"windsor"],
		"boss_ids": [&"phantom_elliott"],
		"color": Color(0.2, 0.85, 0.85),
		"objective_slots": [
			_slot("Windsor courtyard", -603, 22, [&"hold_zone", &"squirrel_rescue"]),
			_slot("Honors College courtyard", -465, 109, [&"hack_sentry", &"hold_zone"]),
			_slot("Krach Lawn", -592, -78, [&"squirrel_rescue", &"hold_zone"]),
			_slot("Shealy-Duhme lawn", -515, 165, [&"squirrel_rescue", &"fix_construction"]),
			_slot("Hagle Hall plaza", -396, 0, [&"hack_sentry", &"fix_construction"]),
			_slot("Mitch Daniels at Duhme", -550, 342, [&"fix_construction", &"hack_sentry"]),
			_slot("Black Cultural Center walk", -381, 49, [&"hold_zone", &"hack_sentry"]),
		],
		"escort_path": [],
		"spawn_hints": _v3s([[-484, 112], [-667, 337], [-326, 347], [-647, -77], [-327, -78], [-674, 136], [-489, 281], [-317, 116], [-480, -51], [-379, 221]]),
	}
	return d
