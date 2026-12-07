extends RefCounted
## Minimap sector data for the HUD (static helpers; no class_name):
##   const SectorMapData := preload("res://gameplay/match/SectorMapData.gd")
##
## ---- FORMAT (HUD team) -------------------------------------------------------------------------
## SectorMapData.build(match_node) -> Array of Dictionary, one per sector S1..S7, sorted by id:
##   {
##     id: StringName            # &"S1".."S7"
##     name: String              # "North Res Halls"
##     polygon: PackedVector2Array  # world XZ metres (x = east, y = world z = south). Repo frame, Bell Tower = (0,0)
##     state: StringName         # &"locked" | &"contested" | &"liberated"
##     progress: float           # 0..1 objectives done in this sector
##     color: Color              # fill colour incl. alpha (contested pulses: re-call build() or use state_color(..., t))
##     is_current: bool          # the sector the squad is fighting in right now
##     on_route: bool            # sector is part of this match's route (draw an outline / hatch)
##     route_index: int          # 0-based order on the route (-1 if not on route; S2 = final arena)
##     label_pos: Vector2        # world XZ centroid for the sector name label
##     outline: Color            # suggested outline colour (brighter for current, gold for route)
##   }
## Convert to minimap pixels with world_to_minimap(xz, center_xz, px_per_m, rotation_rad).
## Colour-blind: pass Settings `accessibility.colorblind` (none|protan|deutan|tritan) to
## colorblind_variant(color, mode) or state_color(state, mode, t).
## ------------------------------------------------------------------------------------------------
##
## Data sources, in order (all guarded, Match may still be a stub):
##   ids/names: MatchRoute.SECTOR_NAMES
##   polygon:   match.get_sector_polygon(id) -> SectorDefs (get_polygon/polygon_of/SECTORS[id].polygon)
##              -> 180 m 12-gon around MatchRoute.SECTOR_CENTERS[id]
##   state:     match.get_sector_state(id)        (default &"locked"; S2 &"liberated" after the final boss)
##   progress:  match.get_sector_progress(id)     (default 1.0 if liberated else 0.0)
##   current:   match.get_current_sector_id() / match.current_sector_id
##   route:     match.route.sectors (+ S2 when the final boss is the Carillon Overlord)

const MatchRoute := preload("res://gameplay/match/MatchRoute.gd")
const SECTOR_DEFS_PATH: String = "res://gameplay/match/SectorDefs.gd"

const SECTOR_IDS: Array[StringName] = [&"S1", &"S2", &"S3", &"S4", &"S5", &"S6", &"S7"]
const FALLBACK_RADIUS_M: float = 180.0
const FALLBACK_SIDES: int = 12

const COLOR_LOCKED: Color = Color(0.478, 0.165, 0.165, 0.35)      # #7a2a2a @35%
const COLOR_CONTESTED: Color = Color(1.0, 0.70, 0.18, 0.40)       # amber, alpha pulses 0.28..0.55
const COLOR_LIBERATED: Color = Color(0.8118, 0.7255, 0.5686, 0.45)  # Purdue gold #CFB991 @45%
const COLOR_OUTLINE_ROUTE: Color = Color(0.8118, 0.7255, 0.5686, 0.85)
const COLOR_OUTLINE_CURRENT: Color = Color(1.0, 0.96, 0.85, 1.0)
const COLOR_OUTLINE_DEFAULT: Color = Color(0.0, 0.0, 0.0, 0.45)

## Okabe-Ito based palettes. Keys are semantic slots shared with MarkerManager kinds.
const PALETTES: Dictionary = {
	&"none": {
		&"locked": Color(0.478, 0.165, 0.165), &"contested": Color(1.0, 0.70, 0.18), &"liberated": Color(0.8118, 0.7255, 0.5686),
		&"objective": Color(0.8118, 0.7255, 0.5686), &"rest_stop": Color(0.22, 0.86, 0.66), &"boss": Color(1.0, 0.16, 0.14),
		&"extract": Color(1.0, 0.95, 0.80), &"raid": Color(1.0, 0.52, 0.10), &"hub": Color(0.96, 0.86, 0.62), &"squirrel": Color(0.30, 0.92, 1.0),
	},
	# red/green deficiencies: avoid red vs green; use blue/orange/yellow + lightness contrast
	&"protan": {
		&"locked": Color(0.0, 0.447, 0.698), &"contested": Color(0.902, 0.624, 0.0), &"liberated": Color(0.941, 0.894, 0.259),
		&"objective": Color(0.941, 0.894, 0.259), &"rest_stop": Color(0.337, 0.706, 0.914), &"boss": Color(0.835, 0.369, 0.0),
		&"extract": Color(1.0, 1.0, 1.0), &"raid": Color(0.8, 0.475, 0.655), &"hub": Color(0.96, 0.92, 0.70), &"squirrel": Color(0.337, 0.706, 0.914),
	},
	&"deutan": {
		&"locked": Color(0.0, 0.447, 0.698), &"contested": Color(0.902, 0.624, 0.0), &"liberated": Color(0.941, 0.894, 0.259),
		&"objective": Color(0.941, 0.894, 0.259), &"rest_stop": Color(0.337, 0.706, 0.914), &"boss": Color(0.835, 0.369, 0.0),
		&"extract": Color(1.0, 1.0, 1.0), &"raid": Color(0.8, 0.475, 0.655), &"hub": Color(0.96, 0.92, 0.70), &"squirrel": Color(0.337, 0.706, 0.914),
	},
	# blue/yellow deficiency: avoid blue vs yellow; use red/teal/magenta + white
	&"tritan": {
		&"locked": Color(0.835, 0.369, 0.0), &"contested": Color(0.8, 0.475, 0.655), &"liberated": Color(0.0, 0.62, 0.451),
		&"objective": Color(0.95, 0.95, 0.95), &"rest_stop": Color(0.0, 0.62, 0.451), &"boss": Color(0.88, 0.0, 0.0),
		&"extract": Color(1.0, 1.0, 1.0), &"raid": Color(0.8, 0.475, 0.655), &"hub": Color(0.85, 0.85, 0.85), &"squirrel": Color(0.0, 0.62, 0.451),
	},
}

const STATE_ALPHA: Dictionary = {&"locked": 0.35, &"contested": 0.40, &"liberated": 0.45}


static func build(match_node: Object) -> Array:
	var out: Array = []
	var current: StringName = _current_sector(match_node)
	var route_ids: Array = _route_sectors(match_node)
	var t: float = float(Time.get_ticks_msec()) * 0.001
	for id: StringName in SECTOR_IDS:
		var poly: PackedVector2Array = polygon_for(match_node, id)
		var st: StringName = _sector_state(match_node, id)
		var prog: float = _sector_progress(match_node, id, st)
		var ridx: int = route_ids.find(id)
		var is_cur: bool = id == current and current != &""
		var outline: Color = COLOR_OUTLINE_DEFAULT
		if is_cur:
			outline = COLOR_OUTLINE_CURRENT
		elif ridx >= 0:
			outline = COLOR_OUTLINE_ROUTE
		out.append({
			"id": id,
			"name": MatchRoute.sector_name(id),
			"polygon": poly,
			"state": st,
			"progress": prog,
			"color": state_color(st, &"none", t),
			"is_current": is_cur,
			"on_route": ridx >= 0,
			"route_index": ridx,
			"label_pos": centroid(poly),
			"outline": outline,
		})
	return out


## Fill colour for a sector state. `t` (seconds) drives the contested pulse.
static func state_color(state: StringName, mode: StringName = &"none", t: float = 0.0) -> Color:
	var pal: Dictionary = PALETTES.get(StringName(mode), PALETTES[&"none"])
	var st := StringName(state)
	if not pal.has(st):
		st = &"locked"
	var c: Color = pal[st]
	var a: float = float(STATE_ALPHA.get(st, 0.35))
	if st == &"contested":
		a = lerpf(0.28, 0.55, 0.5 + 0.5 * sin(t * 4.0))
	return Color(c.r, c.g, c.b, a)


## Semantic palette lookup (marker kinds or sector states) for a colour-blind mode.
static func palette_color(slot: StringName, mode: StringName = &"none") -> Color:
	var pal: Dictionary = PALETTES.get(StringName(mode), PALETTES[&"none"])
	return pal.get(StringName(slot), (PALETTES[&"none"] as Dictionary).get(StringName(slot), Color.WHITE))


## Maps any colour from the default palette to its colour-blind-safe counterpart (nearest semantic slot),
## keeping alpha. Colours far from every slot get a simple confusion-axis remap instead.
static func colorblind_variant(color: Color, mode: StringName) -> Color:
	var m := StringName(mode)
	if m == &"none" or m == &"" or not PALETTES.has(m):
		return color
	var base: Dictionary = PALETTES[&"none"]
	var best: StringName = &""
	var best_d: float = INF
	for slot: Variant in base.keys():
		var b: Color = base[slot]
		var d: float = Vector3(color.r - b.r, color.g - b.g, color.b - b.b).length_squared()
		if d < best_d:
			best_d = d
			best = slot
	if best != &"" and best_d < 0.04:
		var c: Color = (PALETTES[m] as Dictionary)[best]
		return Color(c.r, c.g, c.b, color.a)
	# Generic remap: protan/deutan -> push red-green differences onto blue-yellow; tritan -> the reverse.
	var h: float = color.h
	var s: float = color.s
	var v: float = color.v
	if m == &"tritan":
		# blue-ish hues become teal/green, yellow-ish hues become red/magenta
		if h > 0.45 and h < 0.75:
			h = 0.45
		elif h > 0.1 and h < 0.2:
			h = 0.95
	else:
		# reds -> orange/vermillion, greens -> blue
		if h > 0.2 and h < 0.45:
			h = 0.58
		elif h < 0.05 or h > 0.95:
			h = 0.07
	return Color.from_hsv(h, s, v, color.a)


## World XZ (metres) -> minimap pixels relative to the minimap centre. North (-Z) is up when rotation = 0.
## rotation_rad: rotate the map by this (pass -camera_yaw for a player-up rotating minimap).
static func world_to_minimap(xz: Vector2, center: Vector2, px_per_m: float, rotation_rad: float = 0.0) -> Vector2:
	return (xz - center).rotated(rotation_rad) * px_per_m


static func centroid(poly: PackedVector2Array) -> Vector2:
	var n: int = poly.size()
	if n == 0:
		return Vector2.ZERO
	if n < 3:
		var s := Vector2.ZERO
		for p: Vector2 in poly:
			s += p
		return s / float(n)
	var a: float = 0.0
	var cx: float = 0.0
	var cy: float = 0.0
	for i: int in n:
		var p0: Vector2 = poly[i]
		var p1: Vector2 = poly[(i + 1) % n]
		var cr: float = p0.x * p1.y - p1.x * p0.y
		a += cr
		cx += (p0.x + p1.x) * cr
		cy += (p0.y + p1.y) * cr
	if absf(a) < 0.0001:
		var s2 := Vector2.ZERO
		for p: Vector2 in poly:
			s2 += p
		return s2 / float(n)
	a *= 0.5
	return Vector2(cx / (6.0 * a), cy / (6.0 * a))


static func polygon_for(match_node: Object, id: StringName) -> PackedVector2Array:
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"get_sector_polygon"):
		var p: Variant = match_node.call(&"get_sector_polygon", id)
		if p is PackedVector2Array and (p as PackedVector2Array).size() >= 3:
			return p
	var from_defs: PackedVector2Array = _polygon_from_defs(id)
	if from_defs.size() >= 3:
		return from_defs
	return fallback_polygon(id)


static func fallback_polygon(id: StringName) -> PackedVector2Array:
	var c3: Vector3 = MatchRoute.SECTOR_CENTERS.get(id, MatchRoute.HUB)
	var out := PackedVector2Array()
	for i: int in FALLBACK_SIDES:
		var a: float = TAU * float(i) / float(FALLBACK_SIDES)
		out.append(Vector2(c3.x + cos(a) * FALLBACK_RADIUS_M, c3.z + sin(a) * FALLBACK_RADIUS_M))
	return out


# ---- internals ---------------------------------------------------------------------------------
static func _polygon_from_defs(id: StringName) -> PackedVector2Array:
	if not ResourceLoader.exists(SECTOR_DEFS_PATH):
		return PackedVector2Array()
	var scr: Variant = load(SECTOR_DEFS_PATH)
	if not (scr is Script):
		return PackedVector2Array()
	var s: Script = scr as Script
	for m: StringName in [&"get_polygon", &"polygon_of", &"sector_polygon"]:
		if _script_has_static(s, m):
			var p: Variant = s.call(m, id)
			if p is PackedVector2Array:
				return p
	var consts: Dictionary = s.get_script_constant_map()
	for cname: String in ["SECTORS", "DEFS", "SECTOR_DEFS"]:
		if consts.has(cname) and consts[cname] is Dictionary:
			var d: Dictionary = consts[cname]
			var e: Variant = d.get(id, d.get(String(id), null))
			if e is Dictionary:
				var poly: Variant = (e as Dictionary).get("polygon", null)
				if poly is PackedVector2Array:
					return poly
				if poly is Array:
					var pv := PackedVector2Array()
					for q: Variant in poly:
						if q is Vector2:
							pv.append(q)
						elif q is Array and (q as Array).size() >= 2:
							pv.append(Vector2(float(q[0]), float(q[1])))
					return pv
	return PackedVector2Array()


static func _script_has_static(s: Script, m: StringName) -> bool:
	for md: Dictionary in s.get_script_method_list():
		if StringName(md.get("name", "")) == m and (int(md.get("flags", 0)) & METHOD_FLAG_STATIC) != 0:
			return true
	return false


static func _current_sector(match_node: Object) -> StringName:
	if match_node == null or not is_instance_valid(match_node):
		return &""
	if match_node.has_method(&"get_current_sector_id"):
		return StringName(str(match_node.call(&"get_current_sector_id")))
	var v: Variant = match_node.get("current_sector_id")
	return StringName(str(v)) if v != null else &""


static func _route_sectors(match_node: Object) -> Array:
	var out: Array = []
	if match_node == null or not is_instance_valid(match_node):
		return out
	var r: Variant = match_node.get("route")
	if r is Dictionary:
		for s: Variant in (r as Dictionary).get("sectors", []):
			out.append(StringName(str(s)))
		if StringName(str((r as Dictionary).get("final_boss", ""))) == &"carillon_overlord" and not (&"S2" in out):
			out.append(&"S2")
	return out


static func _sector_state(match_node: Object, id: StringName) -> StringName:
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"get_sector_state"):
		var v: Variant = match_node.call(&"get_sector_state", id)
		var st := StringName(str(v))
		if st in [&"locked", &"contested", &"liberated"]:
			return st
	return &"locked"


static func _sector_progress(match_node: Object, id: StringName, st: StringName) -> float:
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"get_sector_progress"):
		var v: Variant = match_node.call(&"get_sector_progress", id)
		if v is float or v is int:
			return clampf(float(v), 0.0, 1.0)
	return 1.0 if st == &"liberated" else 0.0
