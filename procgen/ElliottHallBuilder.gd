extends RefCounted
## Elliott Hall of Music (1940, Art-Deco-tinged red-brick auditorium) — landmark builder (MAP team, landmarks-b).
##
## Contract (docs/pve/map/PLAN.md §5): `static func build(bldg: Dictionary) -> Node3D`; root at world origin,
## children in WORLD coordinates. Fitted to the real OSM footprint way/74151922.
## Plan, in the building frame E (origin (-78,-65.4), a along u=(-0.773,0.634) i.e. toward the rear (WNW),
## d along n=(0.634,0.773)):
##   a -42.2..-32  lobby block, tall flat front facing ENE (toward Hovde / the Mall), d -17.2..13.4
##   a -32..22     auditorium (house), ~19 m with a low standing-seam roof
##   a 22..36      fly tower ~29 m
##   a 35..51      rounded rear (footprint apse) at the base height
## Front: limestone base with three recessed door pairs under a flat canopy, five tall vertical limestone
## window bays separated by brick piers, inscription band, stepped (ziggurat) parapet. No reference photo
## was available for Elliott (built from the description). Uses the shared landmarks-b Kit (HovdeHallBuilder.gd).

const HK := preload("res://procgen/HovdeHallBuilder.gd")

const OSM_ID := "way/74151922"
const ORIGIN := Vector3(-78.0, 0.0, -65.4)
const U := Vector3(-0.773, 0.0, 0.634)
const FRONT_A := -42.2
const FRONT_D0 := -17.2
const FRONT_D1 := 13.4
const BASE_H := 13.0      # perimeter walls (above floor)
const HOUSE_H := 19.0     # auditorium walls
const LOBBY_H := 21.0     # front block
const FLY_H := 29.0       # fly tower


static func footprint_fallback() -> PackedVector2Array:
	var a: Array = [-72.74, -110.11, -116.37, -74.34, -111.35, -68.24, -119.71, -61.38, -122.71, -57.43, -124.77, -53.58,
		-125.97, -49.13, -126.36, -43.8, -125.85, -39.74, -125.08, -37.33, -124.08, -35.15, -121.88, -31.99, -119.6, -30.17,
		-116.86, -28.08, -112.58, -26.04, -108.06, -25.09, -102.76, -24.97, -98.43, -25.94, -94.1, -27.89, -86.02, -34.47,
		-84.59, -35.64, -79.27, -29.12, -71.72, -35.26, -59.31, -45.35, -57.35, -46.95, -55.59, -48.39, -35.63, -64.63,
		-37.43, -66.83, -33.29, -70.21, -32.79, -71.18, -32.68, -72.25, -33.01, -73.29, -37.8, -79.2, -37.2, -79.87,
		-36.96, -80.86, -37.05, -81.7, -44.26, -90.81, -48.99, -96.52, -56.29, -105.41, -57.26, -105.76, -58.23, -105.59,
		-58.88, -105.16, -63.45, -111.09, -64.18, -111.68, -65.39, -111.81, -66.35, -111.59, -70.89, -107.86]
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(Vector2(float(a[i]), float(a[i + 1])))
	return out


static func _materials(k: HK.Kit) -> void:
	var M := HK.Kit
	k.define("brick", M.mat_srgb("ell_brick", 0, Color(0.55, 0.24, 0.18), Color(0.44, 0.18, 0.14), 0.88, 0.0,
		Vector2(0.215, 0.072), 0.008, Color(0.45, 0.42, 0.38), 1.0, 0.25, 0.55))
	k.define("limestone", M.mat_srgb("ell_limestone", 1, Color(0.80, 0.75, 0.64), Color(0.72, 0.67, 0.56), 0.82, 0.0,
		Vector2(1.2, 0.6), 0.007, Color(0.64, 0.60, 0.52), 0.6, 0.25, 0.3))
	k.define("stone", M.mat_srgb("ell_stone", 9, Color(0.82, 0.77, 0.66), Color(0.74, 0.69, 0.58), 0.75, 0.0,
		Vector2(1.0, 1.0), 0.0, Color(0.6, 0.6, 0.6), 0.0, 0.2, 0.25))
	k.define("roof", M.mat("ell_roof", 5, Color(0.30, 0.32, 0.31), Color(0.24, 0.26, 0.25), 0.55, 0.45,
		Vector2(0.55, 1.0), 0.01, Color(0.2, 0.2, 0.2), 0.6, 0.2, 0.3))
	k.define("deck", M.mat("ell_deck", 6, Color(0.17, 0.17, 0.18), Color(0.17, 0.17, 0.18), 0.95))
	k.define("glass", M.mat("ell_glass", 4, Color(0.09, 0.12, 0.15), Color(1.0, 0.84, 0.6), 0.08, 0.3))
	k.define("frame", M.mat("ell_frame", 7, Color(0.24, 0.19, 0.14), Color(0.18, 0.14, 0.10), 0.45, 0.7))
	k.define("bronze", M.mat("ell_bronze", 7, Color(0.36, 0.26, 0.15), Color(0.25, 0.18, 0.10), 0.4, 0.8))
	k.define("spandrel", M.mat("ell_spandrel", 7, Color(0.20, 0.16, 0.12), Color(0.15, 0.12, 0.09), 0.5, 0.6))
	k.define("soffit", M.mat("ell_soffit", 6, Color(0.70, 0.66, 0.58), Color(0.70, 0.66, 0.58), 0.8))


## Rectangle (a0..a1, d0..d1) in frame f as a world xz polygon.
static func _rect(f: HK.Frame, a0: float, a1: float, d0: float, d1: float) -> PackedVector2Array:
	return HK.Kit.ccw(PackedVector2Array([f.xz(a0, d0), f.xz(a1, d0), f.xz(a1, d1), f.xz(a0, d1)]))


## Cached (see HovdeHallBuilder.Kit.cached_build): later calls return a ~1 ms duplicate of the template.
static func build(bldg: Dictionary = {}) -> Node3D:
	return HK.Kit.cached_build(HK.Kit.bkey("elliott", bldg), _build_impl.bind(bldg))


## Off-main-thread warm-up: call at registry init / when the chunk is queued.
static func prewarm(bldg: Dictionary = {}) -> void:
	HK.Kit.prewarm(HK.Kit.bkey("elliott", bldg), _build_impl.bind(bldg))


## CampusLandmarkRegistry.prewarm_all() hook: non-blocking, builds the OSM-fitted template on a worker thread.
static func prewarm_async() -> void:
	HK.Kit.prewarm_ids("elliott", [OSM_ID], _build_impl)


static func is_prewarm_done() -> bool:
	return HK.Kit.tag_done("elliott")


static func _build_impl(bldg: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "ElliottHallOfMusic"
	root.set_meta(&"landmark_id", &"elliott_hall_of_music")
	root.set_meta(&"osm_id", OSM_ID)
	var poly: PackedVector2Array = HK.Kit.to_poly(bldg.get("footprint_xz", null))
	if poly.size() < 3:
		poly = footprint_fallback()
	poly = HK.Kit.ccw(poly)
	var gm: Vector2 = HK.Kit.ground_min_max(bldg, poly)
	var base: float = gm.x + clampf(gm.y - gm.x, 0.0, 0.6)
	var y0: float = gm.x - 0.4
	var E := HK.Frame.new(ORIGIN, U)
	var g_front: float = HK.Kit.ground_y(E.p(FRONT_A - 4.0, 0.0, -1.9), base)
	var fl: float = base + clampf(g_front + 0.45 - base, 0.0, 1.0)

	var k := HK.Kit.new()
	_materials(k)

	# ---- perimeter: brick walls, limestone base, tall narrow side windows ----
	var skip := func(p0: Vector2, p1: Vector2) -> bool:
		var m: Vector2 = (p0 + p1) * 0.5
		var l: Vector2 = HK.Kit.to_local(E, m)
		return l.x < FRONT_A + 1.2 and l.y > FRONT_D0 - 0.3 and l.y < FRONT_D1 + 0.3
	var wf := func(p: Vector2, r: Dictionary, _L: float) -> bool:
		var l: Vector2 = HK.Kit.to_local(E, p)
		# the house side walls are blind above the ground storey except toward the lobby end
		if float(r["sill"]) > fl + 3.0 and l.x > -18.0:
			return false
		return true
	k.facade_ring(poly, {
		"wall_key": "brick", "y0": y0, "y1": fl + BASE_H, "wall_h0": fl + 1.2,
		"bay": 5.2, "margin": 1.8, "min_edge": 4.5, "skip_edge": skip, "win_filter": wf,
		"win": {"glass_key": "glass", "frame_key": "frame", "reveal_key": "limestone", "sill_key": "limestone",
			"depth": 0.3, "frame_w": 0.06, "sill_proj": 0.06},
		"rows": [
			{"sill": fl + 1.4, "h": 2.4, "w": 1.5, "mull_v": 1, "mull_h": 1, "lintel_key": "limestone"},
			{"sill": fl + 5.0, "h": 6.2, "w": 1.6, "mull_v": 1, "mull_h": 4, "surround_key": "limestone",
				"surround_w": 0.22, "surround_proj": 0.05},
		],
		"plinth": {"key": "limestone", "y1": fl + 1.2, "proj": 0.08},
		"belts": [
			{"key": "limestone", "y": fl + 4.2, "h": 0.25, "proj": 0.06},
			{"key": "limestone", "y": fl + BASE_H - 0.5, "h": 0.5, "proj": 0.14},
		],
	})
	k.cap("deck", poly, fl + BASE_H, true)

	# ---- auditorium (house) volume with a low standing-seam hip roof ----
	var ha0 := -32.0
	var ha1 := 22.0
	var hd0 := -27.0
	var hd1 := 23.5
	_mass(k, E, ha0, ha1, hd0, hd1, fl + BASE_H - 0.3, fl + HOUSE_H, 4)
	k.hip_roof("roof", E, ha0 - 0.3, ha1 + 0.3, hd0 - 0.3, hd1 + 0.3, fl + HOUSE_H + 0.5, 3.2, "soffit")

	# ---- fly tower ----
	var fa0 := 22.0
	var fa1 := 35.0
	var fd0 := -20.5
	var fd1 := 16.5
	_mass(k, E, fa0, fa1, fd0, fd1, fl + BASE_H - 0.3, fl + FLY_H, 5)
	k.cap("deck", _rect(E, fa0 + 0.25, fa1 - 0.25, fd0 + 0.25, fd1 - 0.25), fl + FLY_H + 0.55, true)

	# ---- lobby block + Art Deco front ----
	_build_front(k, E, y0, fl, g_front)

	root.set_meta(&"front_center", E.p(FRONT_A, fl, -1.9))
	root.set_meta(&"facing", -U)
	var mi: MeshInstance3D = k.finish(root, "ElliottHallOfMusic")
	root.set_meta(&"tri_count", k.tris)
	mi.set_meta(&"tri_count", k.tris)
	return root


## Plain brick mass with limestone coping, a stone string course and shallow Deco pilaster strips.
static func _mass(k: HK.Kit, E: HK.Frame, a0: float, a1: float, d0: float, d1: float, h0: float, h1: float,
		strips: int) -> void:
	k.fbox("brick", E, a0, a1, h0, h1, d0, d1)
	k.fbox("limestone", E, a0 - 0.12, a1 + 0.12, h1, h1 + 0.55, d0 - 0.12, d1 + 0.12)
	k.fbox("limestone", E, a0 - 0.05, a1 + 0.05, h1 - 1.6, h1 - 1.35, d0 - 0.05, d1 + 0.05)
	k.col_fbox(E, a0, a1, h0, h1 + 0.55, d0, d1)
	# vertical limestone strips on the long sides (d0/d1) and ends (a0/a1)
	for i in strips:
		var t: float = (float(i) + 0.5) / float(strips)
		var a: float = lerpf(a0 + 2.0, a1 - 2.0, t)
		for dd in [d0, d1]:
			var s: float = -1.0 if dd == d0 else 1.0
			k.fbox("limestone", E, a - 0.35, a + 0.35, h0 + 0.3, h1 - 1.6, dd - (0.12 if s < 0.0 else 0.0),
				dd + (0.12 if s > 0.0 else 0.0))
	var ends: int = maxi(strips - 2, 2)
	for i in ends:
		var t2: float = (float(i) + 0.5) / float(ends)
		var d: float = lerpf(d0 + 3.0, d1 - 3.0, t2)
		k.fbox("limestone", E, a1, a1 + 0.12, h0 + 0.3, h1 - 1.6, d - 0.35, d + 0.35)


static func _build_front(k: HK.Kit, E: HK.Frame, y0: float, fl: float, g_front: float) -> void:
	# Front frame: origin on the front wall line, a along the facade (= E's d axis), n outward (= -U).
	var F := HK.Frame.new(E.p(FRONT_A, 0.0, 0.0), Vector3(0.634, 0.0, 0.773))
	var a0: float = FRONT_D0
	var a1: float = FRONT_D1
	var ac: float = (a0 + a1) * 0.5
	var top: float = fl + LOBBY_H
	var pier := 2.6
	var c0: float = a0 + pier
	var c1: float = a1 - pier
	var depth := 10.2   # lobby block depth (front wall line -> house)
	var setback := 0.9  # central field is recessed behind the corner piers

	# lobby core (front face recessed behind the window/door reveals)
	k.fbox("brick", F, a0, a1, y0, top, -depth, -setback - 1.0)
	k.col_fbox(F, a0, a1, y0, top, -depth, 0.0)
	# corner piers (full height, limestone base + cap, fluted Deco cap)
	for pr in [[a0, c0], [c1, a1]]:
		var p0: float = pr[0]
		var p1: float = pr[1]
		k.fbox("brick", F, p0, p1, fl + 4.6, top + 0.6, -setback - 1.0, 0.0)
		k.fbox("limestone", F, p0 - 0.08, p1 + 0.08, y0, fl + 4.6, -setback - 1.0, 0.12)
		k.fbox("limestone", F, p0 - 0.1, p1 + 0.1, top + 0.6, top + 1.25, -setback - 0.1, 0.16)
		for j in 4:
			var fa: float = lerpf(p0 + 0.35, p1 - 0.35, (float(j) + 0.5) / 4.0)
			k.fbox("stone", F, fa - 0.12, fa + 0.12, top - 1.6, top + 0.6, 0.0, 0.1)
		# return faces of the piers into the recessed field
	# central field: five tall vertical window bays
	var nb := 5
	var pitch: float = (c1 - c0) / float(nb)
	var wsill: float = fl + 5.4
	var wh := 12.4
	var ww := 2.5
	var fd: float = -setback
	var ops: Array = []
	var wopt := {"glass_key": "glass", "frame_key": "frame", "reveal_key": "limestone", "sill_key": "limestone",
		"depth": 0.45, "frame_w": 0.08, "mull_v": 2, "mull_h": 7, "sill_proj": 0.1, "wall_key": "brick"}
	for i in nb:
		var a: float = c0 + pitch * (float(i) + 0.5)
		ops.append(k.window(F, a, wsill, ww, wh, fd, wopt))
		# limestone bay surround (projecting strip) with a carved Deco head panel
		k.fbox("limestone", F, a - ww * 0.5 - 0.42, a - ww * 0.5, fl + 4.6, wsill + wh + 1.6, fd, fd + 0.18)
		k.fbox("limestone", F, a + ww * 0.5, a + ww * 0.5 + 0.42, fl + 4.6, wsill + wh + 1.6, fd, fd + 0.18)
		k.fbox("limestone", F, a - ww * 0.5, a + ww * 0.5, wsill + wh, wsill + wh + 1.6, fd, fd + 0.18)
		# chevron / stepped relief on the head panel
		for s in 3:
			var hw: float = ww * 0.5 - 0.25 - 0.3 * float(s)
			var hh: float = wsill + wh + 0.25 + 0.38 * float(s)
			k.fbox("stone", F, a - hw, a + hw, hh, hh + 0.24, fd + 0.18, fd + 0.26)
		# bronze spandrel panels between the storeys inside the bay (Deco vertical emphasis)
		for sp in [fl + 9.3, fl + 13.4]:
			k.fbox("spandrel", F, a - ww * 0.5 + 0.08, a + ww * 0.5 - 0.08, sp, sp + 0.9, fd - 0.4, fd - 0.32)
	k.wall_openings("brick", F, c0, c1, fl + 4.6, top, fd, ops)
	# brick piers between bays project slightly, with limestone caps reaching into the parapet
	for i in nb + 1:
		var pa: float = c0 + pitch * float(i)
		if i == 0 or i == nb:
			continue
		k.fbox("brick", F, pa - 0.5, pa + 0.5, fl + 4.6, top + 0.4, fd, fd + 0.32)
		k.fbox("limestone", F, pa - 0.58, pa + 0.58, top + 0.4, top + 0.9, fd - 0.05, fd + 0.4)
	# inscription band (ELLIOTT HALL OF MUSIC) — raised letters suggested by small bronze blocks
	var ib0: float = top - 1.25
	k.fbox("limestone", F, c0, c1, ib0, ib0 + 0.95, fd, fd + 0.08)
	var letters := "ELLIOTT HALL OF MUSIC"
	var lw: float = 0.42
	var span: float = float(letters.length()) * lw
	for li in letters.length():
		if letters[li] == " ":
			continue
		var la: float = ac - span * 0.5 + lw * (float(li) + 0.5)
		k.fbox("bronze", F, la - 0.13, la + 0.13, ib0 + 0.25, ib0 + 0.7, fd + 0.08, fd + 0.11)
	# stepped (ziggurat) parapet over the central field
	k.fbox("brick", F, c0, c1, top, top + 0.6, fd - 0.4, fd)
	k.fbox("brick", F, a0, a1, top, top + 0.6, -depth, -depth + 0.4)
	for sx in [a0, a1 - 0.4]:
		k.fbox("brick", F, sx, sx + 0.4, top, top + 0.6, -depth, fd)
	k.fbox("limestone", F, c0 - 0.05, c1 + 0.05, top + 0.6, top + 0.95, fd - 0.3, fd + 0.12)
	k.fbox("brick", F, ac - 7.0, ac + 7.0, top + 0.95, top + 2.0, -3.0, fd)
	k.fbox("limestone", F, ac - 7.1, ac + 7.1, top + 2.0, top + 2.35, -3.1, fd + 0.12)
	k.fbox("brick", F, ac - 3.4, ac + 3.4, top + 2.35, top + 3.3, -2.4, fd)
	k.fbox("limestone", F, ac - 3.5, ac + 3.5, top + 3.3, top + 3.7, -2.5, fd + 0.12)
	k.fbox("stone", F, ac - 1.1, ac + 1.1, top + 2.6, top + 3.2, fd, fd + 0.1)   # cartouche
	k.cap("deck", _rect(F, a0 + 0.2, a1 - 0.2, -depth + 0.2, -setback - 0.2), top + 0.02, true)

	# limestone base with three recessed door pairs + flat bronze-edged canopy
	var door_w := 2.6
	var door_h := 3.3
	var dops: Array = []
	for i in 3:
		var da: float = ac + float(i - 1) * pitch
		dops.append(k.window(F, da, fl, door_w, door_h + 0.9, fd, {"glass_key": "glass", "frame_key": "bronze",
			"reveal_key": "limestone", "depth": 0.8, "frame_w": 0.1, "mull_v": 1, "mull_h": 1,
			"surround_key": "stone", "surround_w": 0.3, "surround_proj": 0.06}))
		# bronze door leaves + push bars
		var dg: float = fd - 0.8 + 0.05
		for s2 in [-1.0, 1.0]:
			var l0: float = da + (0.03 if s2 > 0.0 else -door_w * 0.5 + 0.08)
			var l1: float = da + (door_w * 0.5 - 0.08 if s2 > 0.0 else -0.03)
			k.fbox("bronze", F, l0, l1, fl, fl + door_h - 0.1, dg, dg + 0.06)
			k.fbox("glass", F, l0 + 0.18, l1 - 0.18, fl + 0.9, fl + door_h - 0.45, dg + 0.06, dg + 0.07)
			k.fbox("stone", F, l0 + 0.15, l1 - 0.15, fl + 1.0, fl + 1.06, dg + 0.06, dg + 0.14)
	k.wall_openings("limestone", F, c0, c1, y0, fl + 4.6, fd, dops)
	k.fbox("limestone", F, c0, c1, fl + 4.35, fl + 4.6, fd, fd + 0.15)   # base cornice
	# canopy over the doors
	var cw: float = pitch + door_w * 0.5 + 0.9
	k.fbox("stone", F, ac - cw, ac + cw, fl + 4.0, fl + 4.3, fd, fd + 2.4)
	k.fbox("bronze", F, ac - cw - 0.03, ac + cw + 0.03, fl + 4.0, fl + 4.36, fd + 2.4, fd + 2.46)
	for i in 3:
		var da2: float = ac + float(i - 1) * pitch
		k.sphere("soffit", F.p(da2, fl + 3.95, fd + 1.3), 0.22, 3, 8, Color.WHITE, true)

	# entrance terrace + steps down to grade across the central field
	var rise: float = maxf(fl - g_front, 0.12)
	var n_steps: int = maxi(int(round(rise / 0.16)), 1)
	var rr: float = rise / float(n_steps)
	var run := 0.38
	var terrace := 3.2
	k.fbox("limestone", F, c0, c1, y0, fl, fd - 0.1, fd + terrace)
	for i in n_steps:
		var st: float = g_front + rr * float(i + 1)
		var dd: float = fd + terrace + run * float(n_steps - i)
		k.fbox("limestone", F, c0 + 0.6, c1 - 0.6, g_front - 0.4, st, fd + terrace - 0.05, dd)
	var d_end: float = fd + terrace + run * float(n_steps)
	k.col_fbox(F, c0, c1, y0, fl, fd, fd + terrace)
	k.col_ramp(F, c0 + 0.6, c1 - 0.6, fd + terrace, fl, d_end + 0.01, g_front)
	# low limestone cheek walls / planters at the terrace ends
	for s3 in [-1.0, 1.0]:
		var pa0: float = c0 if s3 < 0.0 else c1 - 0.6
		var pa1: float = c0 + 0.6 if s3 < 0.0 else c1
		k.fbox("limestone", F, pa0, pa1, g_front - 0.3, fl + 0.6, fd + terrace - 0.05, d_end)
