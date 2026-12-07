extends RefCounted
## Static fallback table of the GDD Â§5 sectors S1..S7 (used when /root/Match has no get_sector_defs()).
##
## Centres/zones were derived from the in-repo OSM data (world/osm/purdue_osm_1to1.json via OsmCampusLoader
## building center_xz / area_m2). Each sector is the centroid of its member buildings; every member also gets a
## "zone" circle (r = max(45, sqrt(area)/2 + 35)) so get_sector_at() follows the real, irregular footprint of
## the region instead of one huge circle. Codes verified against the data on 2026-12-06:
##   S1 ARMS POTR ME FRNY MSEE BHEE HAMP PHYS WANG     S2 BELL HOVD WALC SC UNIV PRCE PSYC WTHR MATH
##   S3 PMU UCH STEW HIKS KRAN RAWL                     S4 CQE CQNE CQNW CQS CQW FORD WILY TARK OWEN
##   S5 ERHT MRDH MRDS SHRV FSTC FSTE                   S6 MACK LAMB + the unnamed OSM stadium way/1122575972
##   S7 ELLT PAO WNDS (these three are far apart in the data, so S7's centre is anchored on Elliott Hall and
##      PAO/WNDS are extra zones; there is no "HILL"/"HARR" code in the OSM set, and Ross-Ade has no code).
## Usage: const SectorFallback := preload("res://entities/npcs/crowd/SectorFallback.gd")
##        SectorFallback.get_defs()  /  SectorFallback.get_sector_at(pos)

# zones: each Vector3 packs (world_x, world_z, radius_m).
const SECTORS: Dictionary = {
	&"S1": {
		"name": "Engineering Mall",
		"center": Vector3(64.4, 0.0, -241.2),
		"radius": 300.0,
		"codes": ["ARMS", "POTR", "ME", "FRNY", "MSEE", "BHEE", "HAMP", "PHYS", "WANG"],
		"zones": [
			Vector3(-81.9, -411.0, 72.3), Vector3(141.9, -28.0, 61.1), Vector3(99.9, -105.6, 72.0),
			Vector3(5.5, -248.7, 65.5), Vector3(118.5, -229.1, 60.8), Vector3(179.2, -151.1, 70.6),
			Vector3(-63.2, -330.5, 71.3), Vector3(51.0, -313.7, 71.2), Vector3(128.4, -352.9, 64.0),
			Vector3(23.0, -151.0, 55.0), # Engineering Fountain / Purdue Mall (plaza)
		],
	},
	&"S2": {
		"name": "Academic Core",
		"center": Vector3(-34.0, 0.0, 54.9),
		"radius": 230.0,
		"codes": ["BELL", "HOVD", "WALC", "SC", "UNIV", "PRCE", "PSYC", "WTHR", "MATH"],
		"zones": [
			Vector3(0.0, 0.0, 45.0), Vector3(-31.4, -106.7, 54.6), Vector3(71.0, -13.9, 69.4),
			Vector3(-26.6, 83.9, 60.1), Vector3(-95.3, 223.4, 49.6), Vector3(-84.8, 71.3, 50.0),
			Vector3(-76.2, 28.3, 58.4), Vector3(82.0, 90.0, 68.8), Vector3(-144.8, 117.6, 54.5),
			Vector3(-21.0, 248.0, 70.0), # Memorial Mall (plaza)
		],
	},
	&"S3": {
		"name": "The Union & State St",
		"center": Vector3(229.1, 0.0, 301.9),
		"radius": 220.0,
		"codes": ["PMU", "UCH", "STEW", "HIKS", "KRAN", "RAWL"],
		"zones": [
			Vector3(237.2, 256.7, 76.0), Vector3(283.7, 207.6, 59.4), Vector3(111.1, 248.1, 85.1),
			Vector3(119.6, 305.7, 45.9), Vector3(263.3, 399.0, 58.2), Vector3(360.0, 394.3, 59.1),
		],
	},
	&"S4": {
		"name": "North Res Halls",
		"center": Vector3(-423.9, 0.0, -507.4),
		"radius": 300.0,
		"codes": ["CQE", "CQNE", "CQNW", "CQS", "CQW", "FORD", "WILY", "TARK", "OWEN"],
		"zones": [
			Vector3(-246.6, -566.5, 51.5), Vector3(-294.4, -603.9, 49.5), Vector3(-368.2, -605.8, 49.8),
			Vector3(-329.3, -514.6, 63.0), Vector3(-415.4, -570.5, 51.9), Vector3(-470.4, -539.9, 63.6),
			Vector3(-564.9, -243.3, 70.4), Vector3(-563.9, -369.7, 70.1), Vector3(-562.0, -552.7, 69.7),
		],
	},
	&"S5": {
		"name": "Southwest Res Halls",
		"center": Vector3(-852.9, 0.0, 173.0),
		"radius": 210.0,
		"codes": ["ERHT", "MRDH", "MRDS", "SHRV", "FSTC", "FSTE"],
		"zones": [
			Vector3(-923.3, 161.2, 69.7), Vector3(-783.7, 108.0, 66.7), Vector3(-773.8, 187.8, 61.4),
			Vector3(-923.3, 53.3, 69.5), Vector3(-889.3, 260.3, 55.7), Vector3(-824.0, 267.1, 53.0),
		],
	},
	&"S6": {
		"name": "Athletics District",
		"center": Vector3(-228.9, 0.0, -646.6),
		"radius": 200.0,
		"codes": ["MACK", "LAMB", "way/1122575972"],
		"zones": [
			Vector3(-178.1, -671.6, 77.0), Vector3(-158.4, -551.8, 77.7), Vector3(-350.2, -716.4, 57.8),
		],
	},
	&"S7": {
		"name": "Fine Arts / East",
		"center": Vector3(-80.9, 0.0, -65.7),
		"radius": 120.0,
		"codes": ["ELLT", "PAO", "WNDS"],
		"zones": [
			Vector3(-80.9, -65.7, 69.9), Vector3(92.2, 525.2, 70.3), Vector3(-588.5, 70.9, 70.7),
		],
	},
}


## [{id:StringName, name:String, center:Vector3, radius:float, state:StringName}] — same shape as
## Match.get_sector_defs(). Order of preference: /root/Match.get_sector_defs() (live state) ->
## gameplay/match/SectorDefs.gd (static polygons, state "locked") -> this file's static table.
static func get_defs() -> Array:
	var live: Array = _match_defs()
	if not live.is_empty():
		return live
	var polys: Array = get_polygon_defs()
	if not polys.is_empty():
		var out: Array = []
		for d: Dictionary in polys:
			out.append({"id": d["id"], "name": d["name"], "center": d["center"], "radius": d["radius"], "state": &"locked"})
		return out
	return get_static_defs()


const SECTOR_DEFS_PATH: String = "res://gameplay/match/SectorDefs.gd"
static var _poly_cache: Array = []
static var _poly_tried: bool = false


## Authoritative sector shapes from Match's SectorDefs.gd (guarded):
## [{id, name, center:Vector3, radius:float, polygon:PackedVector2Array, aabb:Rect2}]. Empty if unavailable.
static func get_polygon_defs() -> Array:
	if _poly_tried:
		return _poly_cache
	_poly_tried = true
	_poly_cache = []
	if not ResourceLoader.exists(SECTOR_DEFS_PATH):
		return _poly_cache
	var s: Variant = load(SECTOR_DEFS_PATH)
	if not (s is Script) or not (s as Script).can_instantiate():
		return _poly_cache
	var all: Variant = (s as Script).call(&"get_all")
	if typeof(all) != TYPE_ARRAY:
		return _poly_cache
	for dv: Variant in all:
		if typeof(dv) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = dv
		var poly: Variant = d.get("polygon", null)
		if not (poly is PackedVector2Array) or (poly as PackedVector2Array).size() < 3:
			continue
		var pp: PackedVector2Array = poly
		var rect := Rect2(pp[0], Vector2.ZERO)
		for q: Vector2 in pp:
			rect = rect.expand(q)
		var c: Variant = d.get("center", null)
		var center: Vector3 = c if typeof(c) == TYPE_VECTOR3 else Vector3(rect.get_center().x, 0.0, rect.get_center().y)
		var r: float = float(d.get("radius", 0.0))
		if r <= 0.0:
			for q: Vector2 in pp:
				r = maxf(r, q.distance_to(Vector2(center.x, center.z)))
		var sid := StringName(str(d.get("id", "")))
		_poly_cache.append({"id": sid, "name": str(d.get("name", get_sector_name(sid))), "center": center,
			"radius": r, "polygon": pp, "aabb": rect})
	return _poly_cache


## Polygon containment against get_polygon_defs() entries ("" if none).
static func sector_at_in_polys(pos: Vector3, polys: Array) -> StringName:
	var p := Vector2(pos.x, pos.z)
	for d: Dictionary in polys:
		if (d["aabb"] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, d["polygon"]):
			return d["id"]
	return &""


static func get_static_defs() -> Array:
	var out: Array = []
	for sid: StringName in SECTORS.keys():
		var s: Dictionary = SECTORS[sid]
		out.append({"id": sid, "name": s["name"], "center": s["center"], "radius": s["radius"], "state": &"locked"})
	return out


static func get_sector_ids() -> Array:
	return SECTORS.keys()


static func get_sector_name(sector_id: StringName) -> String:
	if SECTORS.has(sector_id):
		return String(SECTORS[sector_id]["name"])
	return ""


## Sector id containing `pos` ("" = hub / outside every sector). Uses the live Match defs (circle test) when
## available, else the static zone circles. Overlaps resolve to the smallest normalised distance d/r.
static func get_sector_at(pos: Vector3) -> StringName:
	var polys: Array = get_polygon_defs()
	if not polys.is_empty():
		return sector_at_in_polys(pos, polys)
	var live: Array = _match_defs()
	if not live.is_empty():
		return sector_at_in_defs(pos, live)
	return get_static_sector_at(pos)


static func get_static_sector_at(pos: Vector3) -> StringName:
	var best: StringName = &""
	var best_norm: float = INF
	var p := Vector2(pos.x, pos.z)
	for sid: StringName in SECTORS.keys():
		var zones: Array = SECTORS[sid]["zones"]
		for z: Vector3 in zones:
			var d: float = p.distance_to(Vector2(z.x, z.y))
			if d <= z.z:
				var n: float = d / maxf(z.z, 1.0)
				if n < best_norm:
					best_norm = n
					best = sid
	return best


static func sector_at_in_defs(pos: Vector3, defs: Array) -> StringName:
	var best: StringName = &""
	var best_norm: float = INF
	for dv: Variant in defs:
		if typeof(dv) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = dv
		var c: Variant = d.get("center", null)
		if typeof(c) != TYPE_VECTOR3:
			continue
		var r: float = float(d.get("radius", 0.0))
		var dist: float = Vector2(pos.x - (c as Vector3).x, pos.z - (c as Vector3).z).length()
		if r > 0.0 and dist <= r and dist / r < best_norm:
			best_norm = dist / r
			best = StringName(str(d.get("id", "")))
	return best


static func _match_defs() -> Array:
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return []
	var m: Node = (loop as SceneTree).root.get_node_or_null(^"Match")
	if m == null or not m.has_method(&"get_sector_defs"):
		return []
	var v: Variant = m.call(&"get_sector_defs")
	if typeof(v) != TYPE_ARRAY:
		return []
	return v as Array
