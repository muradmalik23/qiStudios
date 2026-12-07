extends RefCounted
## Purdue Memorial Union (1929, collegiate Gothic) + Union Club Hotel wing — landmark builder (MAP team, landmarks-b).
##
## Contract (docs/pve/map/PLAN.md §5): `static func build(bldg: Dictionary) -> Node3D`; root at world origin, children
## in WORLD coordinates. Fitted to the real OSM footprints:
##   way/117146490 "Purdue Student Union"  -> union ranges + the west entrance tower (built when bldg id is this / empty)
##   way/117146483 "Union Club Hotel"      -> the taller north wing (built when bldg id is this)
## The footprint's symmetric stepped projection on the WEST facade (x≈196.8–201.7, centred z≈239.4) is the tower's
## carved limestone entrance frame, so the tower faces west. Main door / rest-stop entrance: see meta
## `entrance_world_pos` (≈ (198.2, floor, 239.4)) and `entrance_approach_pos` (foot of the porch steps).
## Uses the shared landmarks-b Kit (HovdeHallBuilder.gd) and shaders/landmark_hovde_kit.gdshader.

const HK := preload("res://procgen/HovdeHallBuilder.gd")

const UNION_ID := "way/117146490"
const HOTEL_ID := "way/117146483"

const TOWER_ZC := 239.4          # entrance / tower axis (world z)
const TOWER_X := 200.85          # tower west wall plane (world x)
const TOWER_HW := 8.35           # tower half width
const TOWER_D := 16.7            # tower depth (eastward)
const TOWER_H := 23.0            # parapet base above floor
const TOWER_HC := 16.6           # start of the chamfered, banded crown
const FRONT_D := 2.6             # pylons / portal front plane (outward from the tower wall)
const U_EAVE := 9.4              # union ranges eave above floor
const H_EAVE := 14.4             # hotel eave above floor


static func union_fallback() -> PackedVector2Array:
	return _pts([283.8, 297.38, 283.81, 300.39, 280.64, 300.4, 280.64, 301.15, 279.86, 301.15, 279.15, 301.15, 279.15, 300.3,
		274.05, 300.31, 274.04, 297.96, 276.41, 297.94, 276.41, 295.57, 270.43, 295.58, 264.98, 295.6, 259.88, 295.61,
		258.57, 295.61, 258.58, 300.83, 254.96, 300.85, 254.97, 304.12, 251.0, 304.13, 247.66, 304.15, 247.62, 303.0,
		247.65, 300.6, 209.98, 300.71, 204.51, 300.72, 201.28, 300.73, 201.24, 286.16, 197.23, 286.18, 197.23, 285.15,
		197.22, 283.42, 197.22, 280.98, 201.72, 280.96, 201.72, 279.61, 201.66, 258.43, 199.67, 256.96, 199.63, 254.4,
		201.64, 252.8, 201.62, 246.16, 201.62, 245.28, 199.59, 245.29, 199.59, 242.48, 196.76, 242.48, 196.75, 239.09,
		196.74, 236.2, 199.77, 236.2, 199.76, 233.59, 200.85, 233.58, 200.84, 229.51, 201.84, 229.5, 201.82, 210.44,
		200.93, 210.45, 200.92, 201.97, 210.33, 201.97, 210.32, 196.16, 213.03, 196.16, 215.82, 196.16, 215.83, 201.35,
		253.44, 201.32, 253.46, 219.59, 258.53, 219.57, 258.54, 244.03, 253.89, 244.03, 253.9, 256.95, 258.1, 256.94,
		258.11, 272.43, 255.44, 272.44, 255.44, 275.36, 271.24, 275.35, 271.24, 262.85, 287.51, 262.84, 287.51, 266.26,
		292.1, 266.26, 292.1, 270.36, 296.88, 270.35, 296.89, 282.61, 296.9, 289.61, 296.9, 295.68, 295.57, 295.68,
		295.57, 296.76, 292.46, 296.76, 292.47, 297.37, 289.44, 297.37])


static func hotel_fallback() -> PackedVector2Array:
	return _pts([271.24, 262.85, 271.19, 229.23, 274.75, 229.22, 274.74, 226.64, 281.01, 226.62, 280.89, 194.8, 271.03, 194.85,
		271.02, 192.49, 266.31, 192.5, 266.17, 156.22, 273.07, 156.18, 273.06, 152.28, 298.8, 152.18, 298.81, 154.62,
		301.5, 154.61, 301.54, 164.88, 298.96, 164.89, 298.97, 167.45, 282.05, 167.53, 282.14, 188.57, 290.28, 188.54,
		290.29, 192.0, 293.64, 191.99, 293.65, 194.57, 297.04, 194.56, 297.17, 224.56, 298.75, 225.9, 298.85, 228.1,
		297.39, 229.52, 297.39, 230.52, 288.22, 230.55, 288.27, 245.11, 296.65, 245.09, 296.68, 253.35, 303.17, 253.33,
		307.68, 253.31, 307.71, 260.48, 303.32, 260.49, 296.68, 260.52, 296.68, 262.84, 287.51, 262.84])


static func _pts(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(Vector2(float(a[i]), float(a[i + 1])))
	return out


# ==============================================================================================================
# Public API
# ==============================================================================================================

## Cached (see HovdeHallBuilder.Kit.cached_build): later calls return a ~1 ms duplicate of the template.
static func build(bldg: Dictionary = {}) -> Node3D:
	return HK.Kit.cached_build(HK.Kit.bkey("pmu", bldg), _build_impl.bind(bldg))


## Off-main-thread warm-up: call at registry init / when the chunk is queued (once per PMU id).
static func prewarm(bldg: Dictionary = {}) -> void:
	HK.Kit.prewarm(HK.Kit.bkey("pmu", bldg), _build_impl.bind(bldg))


## CampusLandmarkRegistry.prewarm_all() hook: non-blocking, builds both PMU templates on worker threads.
static func prewarm_async() -> void:
	HK.Kit.prewarm_ids("pmu", [UNION_ID, HOTEL_ID], _build_impl)


static func is_prewarm_done() -> bool:
	return HK.Kit.tag_done("pmu")


static func _build_impl(bldg: Dictionary) -> Node3D:
	var id: String = str(bldg.get("id", UNION_ID))
	if id == HOTEL_ID:
		return _build_hotel(bldg)
	return _build_union(bldg)


static func entrance_world_pos() -> Vector3:
	# Approximate (terrain-independent) door position; the built root carries the exact value as meta.
	return Vector3(TOWER_X - FRONT_D + 0.4, -0.9, TOWER_ZC)


static func _materials(k: HK.Kit) -> void:
	var M := HK.Kit
	k.define("brick", M.mat_srgb("pmu_brick", 0, Color(0.60, 0.31, 0.21), Color(0.49, 0.23, 0.16), 0.88, 0.0,
		Vector2(0.215, 0.072), 0.009, Color(0.46, 0.43, 0.39), 1.0, 0.25, 0.5))
	k.define("darkbrick", M.mat_srgb("pmu_darkbrick", 8, Color(0.34, 0.205, 0.175), Color(0.27, 0.16, 0.14), 0.9, 0.0,
		Vector2(0.215, 0.072), 0.011, Color(0.42, 0.40, 0.37), 1.0, 0.2, 0.5))
	k.define("limestone", M.mat_srgb("pmu_limestone", 1, Color(0.80, 0.75, 0.64), Color(0.72, 0.67, 0.56), 0.82, 0.0,
		Vector2(1.05, 0.42), 0.008, Color(0.64, 0.59, 0.50), 0.6, 0.25, 0.3))
	k.define("stone", M.mat_srgb("pmu_stone", 9, Color(0.82, 0.77, 0.66), Color(0.74, 0.69, 0.58), 0.75, 0.0,
		Vector2(1.0, 1.0), 0.0, Color(0.6, 0.6, 0.6), 0.0, 0.2, 0.25))
	k.define("slate", M.mat("pmu_slate", 3, Color(0.19, 0.20, 0.22), Color(0.13, 0.14, 0.16), 0.72, 0.0,
		Vector2(0.32, 0.19), 0.008, Color(0.1, 0.1, 0.12), 1.2, 0.15, 0.6))
	k.define("deck", M.mat("pmu_deck", 6, Color(0.17, 0.17, 0.18), Color(0.17, 0.17, 0.18), 0.95))
	k.define("glass", M.mat("pmu_glass", 4, Color(0.10, 0.13, 0.16), Color(1.0, 0.82, 0.55), 0.08, 0.3))
	k.define("leaded", M.mat("pmu_leaded", 4, Color(0.15, 0.16, 0.15), Color(1.0, 0.8, 0.5), 0.22, 0.25))
	k.define("frame", M.mat("pmu_frame", 6, Color(0.86, 0.86, 0.82), Color(0.86, 0.86, 0.82), 0.5))
	k.define("wood", M.mat("pmu_wood", 6, Color(0.40, 0.29, 0.19), Color(0.40, 0.29, 0.19), 0.6))
	k.define("iron", M.mat("pmu_iron", 6, Color(0.05, 0.05, 0.06), Color(0.05, 0.05, 0.06), 0.4, 0.6))
	k.define("soffit", M.mat("pmu_soffit", 6, Color(0.30, 0.26, 0.22), Color(0.30, 0.26, 0.22), 0.8))
	k.define("hedge", M.mat("pmu_hedge", 6, Color(0.08, 0.15, 0.06), Color(0.08, 0.15, 0.06), 1.0))
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.97, 0.96, 0.92)
	g.emission_enabled = true
	g.emission = Color(1.0, 0.94, 0.82)
	g.emission_energy_multiplier = 1.4
	g.roughness = 0.3
	k.define("globe", g)


static func _ground_info(bldg: Dictionary, poly: PackedVector2Array) -> Vector2:
	var gm: Vector2 = HK.Kit.ground_min_max(bldg, poly)
	return gm


# ==============================================================================================================
# Union + tower
# ==============================================================================================================

static func _build_union(bldg: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "PurdueMemorialUnion"
	root.set_meta(&"landmark_id", &"purdue_memorial_union")
	root.set_meta(&"osm_id", UNION_ID)
	var poly: PackedVector2Array = HK.Kit.to_poly(bldg.get("footprint_xz", null))
	if poly.size() < 3:
		poly = union_fallback()
	poly = HK.Kit.ccw(poly)
	var gm: Vector2 = _ground_info(bldg, poly)
	var base: float = gm.x + clampf(gm.y - gm.x, 0.0, 0.6)
	var y0: float = gm.x - 0.4
	var g_front: float = HK.Kit.ground_y(Vector3(TOWER_X - FRONT_D - 3.0, 0.0, TOWER_ZC), base)
	# Ground-floor level: the contract base, lifted toward the entrance grade so the door is not sunk.
	var fl: float = base + clampf(g_front + 0.15 - base, 0.0, 1.4)

	var k := HK.Kit.new()
	_materials(k)

	# ---- brick ranges with arched ground-floor windows, rectangular upper windows ----
	var skip := func(p0: Vector2, p1: Vector2) -> bool:
		var m: Vector2 = (p0 + p1) * 0.5
		if m.x < TOWER_X + 1.2 and absf(m.y - TOWER_ZC) < TOWER_HW + 0.2:
			return true   # tower / entrance frame faces are built separately
		if absf(m.y - 262.85) < 0.2 and m.x > 271.0 and m.x < 287.7:
			return true   # party wall with the hotel
		return false
	var win := {
		"glass_key": "glass", "frame_key": "frame", "reveal_key": "limestone", "sill_key": "limestone",
		"depth": 0.24, "frame_w": 0.07, "sill_proj": 0.08,
	}
	k.facade_ring(poly, {
		"wall_key": "brick", "y0": y0, "y1": fl + U_EAVE, "wall_h0": fl + 0.9,
		"bay": 4.3, "margin": 1.6, "min_edge": 3.6, "skip_edge": skip, "win": win,
		"rows": [
			{"sill": fl + 1.15, "h": 3.9, "w": 1.9, "arch": true, "mull_v": 1, "mull_h": 2,
				"surround_key": "limestone", "surround_w": 0.2, "surround_proj": 0.05},
			{"sill": fl + 5.75, "h": 2.25, "w": 1.9, "mull_v": 2, "mull_h": 1, "lintel_key": "limestone"},
		],
		"plinth": {"key": "limestone", "y1": fl + 0.9, "proj": 0.07},
		"belts": [
			{"key": "limestone", "y": fl + 5.05, "h": 0.28, "proj": 0.08},
			{"key": "limestone", "y": fl + U_EAVE - 0.45, "h": 0.45, "proj": 0.22},
		],
	})
	# flat infill roof over the whole footprint (pitched slate ranges sit on top)
	k.cap("deck", poly, fl + U_EAVE, true)
	# pitched slate ranges with dormers (axis-aligned blocks of the real plan)
	_slate_block(k, 201.3, 253.4, 201.3, 300.7, fl + U_EAVE, 4.6, 6.5, 0.45, 6.4,
		{"w": true, "n": true, "s": true}, Rect2(195.0, TOWER_ZC - 10.0, 12.0, 20.0))
	_slate_block(k, 255.4, 296.9, 270.4, 295.6, fl + U_EAVE, 4.6, 6.0, 0.45, 6.4, {"s": true, "e": true}, Rect2())

	# ---- the tower ----
	var ent: Dictionary = _build_tower(k, y0, fl, base, g_front)
	root.set_meta(&"entrance_world_pos", ent["door"])
	root.set_meta(&"entrance_approach_pos", ent["approach"])
	root.set_meta(&"entrance_facing", Vector3(-1.0, 0.0, 0.0))
	root.set_meta(&"front_center", ent["door"])
	root.set_meta(&"facing", Vector3(-1.0, 0.0, 0.0))

	var mi: MeshInstance3D = k.finish(root, "PurdueMemorialUnion")
	root.set_meta(&"tri_count", k.tris)
	mi.set_meta(&"tri_count", k.tris)
	# Two warm lamp lights at the entrance globes (night readability). Shadowless, short range.
	for lp in ent["lamps"]:
		var L := OmniLight3D.new()
		L.name = "EntranceLamp"
		L.position = lp
		L.light_color = Color(1.0, 0.86, 0.66)
		L.light_energy = 1.1
		L.omni_range = 9.0
		L.shadow_enabled = false
		root.add_child(L)
	return root


## Axis-aligned slate roof block: truncated hip ring (or full hip when narrow) + gabled dormers on chosen sides.
static func _slate_block(k: HK.Kit, x0: float, x1: float, z0: float, z1: float, y: float, rise: float, inset: float,
		ov: float, dormer_step: float, sides: Dictionary, avoid: Rect2) -> void:
	var fr := HK.Frame.new(Vector3.ZERO, Vector3(1, 0, 0))   # p(a,h,d) = (a, h, -d)
	var a0: float = x0 - ov
	var a1: float = x1 + ov
	var d0: float = -(z1 + ov)
	var d1: float = -(z0 - ov)
	var half: float = minf(a1 - a0, d1 - d0) * 0.5
	var slope: float
	if inset >= half - 0.5:
		k.hip_roof("slate", fr, a0, a1, d0, d1, y, rise, "soffit", true)
		slope = rise / half
		inset = half
	else:
		k.hip_ring_roof("slate", "deck", fr, a0, a1, d0, d1, y, rise, inset, "soffit")
		slope = rise / inset
	# ridge cresting (limestone-grey metal) on the outer ridge line of ring roofs is implicit; dormers:
	var faces := {
		"n": [HK.Frame.new(Vector3(x0, 0, z0), Vector3(1, 0, 0)), x1 - x0],
		"e": [HK.Frame.new(Vector3(x1, 0, z0), Vector3(0, 0, 1)), z1 - z0],
		"s": [HK.Frame.new(Vector3(x1, 0, z1), Vector3(-1, 0, 0)), x1 - x0],
		"w": [HK.Frame.new(Vector3(x0, 0, z1), Vector3(0, 0, -1)), z1 - z0],
	}
	for key in sides.keys():
		if not faces.has(key):
			continue
		var f: HK.Frame = faces[key][0]
		var L: float = faces[key][1]
		var margin: float = inset + 1.6
		var usable: float = L - 2.0 * margin
		if usable < 2.0:
			continue
		var cnt: int = maxi(int(floor(usable / dormer_step)) + 1, 1)
		for i in cnt:
			var a: float = margin + (usable * (float(i) + 0.5) / float(cnt))
			var w: Vector2 = f.xz(a, 0.0)
			if avoid.size.x > 0.0 and avoid.has_point(w):
				continue
			_dormer(k, f, a, y, slope, ov)


static func _dormer(k: HK.Kit, f: HK.Frame, a: float, y_eave: float, slope: float, ov: float) -> void:
	var dfront := -1.0
	var yr: float = y_eave + slope * (ov - dfront)
	var hw := 0.9
	var top: float = yr + 1.85
	var back: float = dfront - 3.2
	var ops: Array = [k.window(f, a, yr + 0.3, 1.15, 1.3, dfront, {
		"glass_key": "glass", "frame_key": "frame", "reveal_key": "limestone", "depth": 0.12, "frame_w": 0.06,
		"mull_v": 1, "mull_h": 1, "sill_key": "limestone", "sill_proj": 0.06})]
	k.wall_openings("limestone", f, a - hw, a + hw, yr - 0.4, top, dfront, ops)
	k.fbox("limestone", f, a - hw - 0.12, a - hw + 0.08, yr - 0.4, top + 0.1, dfront - 0.1, dfront + 0.08)
	k.fbox("limestone", f, a + hw - 0.08, a + hw + 0.12, yr - 0.4, top + 0.1, dfront - 0.1, dfront + 0.08)
	k.tri("limestone", f.p(a - hw - 0.12, top, dfront), f.p(a + hw + 0.12, top, dfront), f.p(a, top + 0.95, dfront), f.n)
	k.quad("slate", f.p(a - hw, yr - 0.4, dfront), f.p(a - hw, top, dfront), f.p(a - hw, top, back), f.p(a - hw, yr - 0.4, back), -f.u)
	k.quad("slate", f.p(a + hw, yr - 0.4, dfront), f.p(a + hw, top, dfront), f.p(a + hw, top, back), f.p(a + hw, yr - 0.4, back), f.u)
	k.quad("slate", f.p(a - hw - 0.2, top - 0.06, dfront + 0.12), f.p(a, top + 0.98, dfront + 0.12), f.p(a, top + 0.98, back),
		f.p(a - hw - 0.2, top - 0.06, back), -f.u + Vector3.UP)
	k.quad("slate", f.p(a, top + 0.98, dfront + 0.12), f.p(a + hw + 0.2, top - 0.06, dfront + 0.12),
		f.p(a + hw + 0.2, top - 0.06, back), f.p(a, top + 0.98, back), f.u + Vector3.UP)
	k.cyl("stone", f.p(a, top + 0.95, dfront + 0.05), 0.07, 0.0, 0.45, 6)


## West entrance tower: brick shaft, chamfered banded crown with limestone strips and carved panels, central
## limestone frame (arched leaded window, 5x3 window block, fluted band), portal arch with doors, two pylons topped
## by carved figure pairs, porch steps and lamp standards. Returns entrance positions + lamp light positions.
static func _build_tower(k: HK.Kit, y0: float, fl: float, base: float, g_front: float) -> Dictionary:
	var f := HK.Frame.new(Vector3(TOWER_X, 0, TOWER_ZC), Vector3(0, 0, -1))   # n = -X (west), a = northward
	var hw: float = TOWER_HW
	var td: float = TOWER_D
	var ht: float = fl + TOWER_H
	var hc: float = fl + TOWER_HC
	var _unused_base := base

	# -- shaft (square) up to the crown --
	k.fbox("brick", f, -hw, hw, y0, hc, -td, 0.0)
	k.col_fbox(f, -hw, hw, y0, ht, -td, 0.0)
	# -- crown: square prism (pmu_1/2: square tower, only a slim dark-brick bevel at the corners) --
	var c := 0.45
	var loc: Array = [Vector2(-hw + c, 0.0), Vector2(hw - c, 0.0), Vector2(hw, -c), Vector2(hw, -td + c),
		Vector2(hw - c, -td), Vector2(-hw + c, -td), Vector2(-hw, -td + c), Vector2(-hw, -c)]
	var crown := PackedVector2Array()
	for v in loc:
		crown.append(f.xz(v.x, v.y))
	crown = HK.Kit.ccw(crown)
	var ekeys: Array = []
	for i in crown.size():
		var e: Vector2 = crown[(i + 1) % crown.size()] - crown[i]
		ekeys.append("darkbrick" if e.length() < c * 1.6 else "brick")
	k.prism("brick", crown, hc, ht, false, false, ekeys)
	# corner stops where the square shaft turns into the chamfer (sloped limestone weatherings)
	for v in [Vector2(-hw, 0.0), Vector2(hw, 0.0), Vector2(hw, -td), Vector2(-hw, -td)]:
		var sa: float = signf(v.x)
		var sd: float = -1.0 if v.y < -1.0 else 1.0
		var p0: Vector3 = f.p(v.x, hc, v.y)
		var p1: Vector3 = f.p(v.x - sa * c, hc, v.y)
		var p2: Vector3 = f.p(v.x, hc, v.y - sd * c)
		var pt: Vector3 = f.p(v.x - sa * c * 0.5, hc + 0.9, v.y - sd * c * 0.5)
		k.tri("limestone", p0, p1, pt, f.u * sa + f.n * sd + Vector3.UP)
		k.tri("limestone", p0, pt, p2, f.u * sa + f.n * sd + Vector3.UP)
	# horizontal stone bands on the crown (alternating thick / thin courses as in the photos)
	# [h0, height, key, outset]: thick dark-brick courses framed by thin limestone lines (pmu_1 / pmu_2)
	var bands: Array = [[0.0, 0.42, "limestone", 0.07], [0.42, 0.9, "darkbrick", 0.025], [1.32, 0.16, "limestone", 0.06],
		[2.2, 0.16, "limestone", 0.06], [2.36, 0.9, "darkbrick", 0.025], [3.26, 0.16, "limestone", 0.06],
		[4.25, 0.16, "limestone", 0.06], [4.41, 0.9, "darkbrick", 0.025], [5.31, 0.16, "limestone", 0.06]]
	for b in bands:
		var off: Array = Geometry2D.offset_polygon(crown, float(b[3]), Geometry2D.JOIN_MITER)
		if off.size() > 0:
			var bp: PackedVector2Array = off[0]
			k.prism(str(b[2]), bp, hc + float(b[0]), hc + float(b[0]) + float(b[1]), true, true)
	# dark-brick courses also run round the upper shaft (the photos show banding below the crown)
	for hb in [fl + 8.1, fl + 11.95]:
		k.fbox("darkbrick", f, -hw - 0.025, hw + 0.025, hb, hb + 0.45, -td - 0.025, 0.025)
	# coping + roof
	var cop: Array = Geometry2D.offset_polygon(crown, 0.16, Geometry2D.JOIN_MITER)
	if cop.size() > 0:
		k.prism("limestone", cop[0], ht, ht + 0.45, true, true)
	var inner: Array = Geometry2D.offset_polygon(crown, -0.3, Geometry2D.JOIN_MITER)
	k.cap("deck", inner[0] if inner.size() > 0 else crown, ht + 0.47, true)
	# crenellated parapet: limestone-capped merlons round the coping (centre bays left for the carved gables)
	var mh0: float = ht + 0.45
	var mh1: float = ht + 1.15
	var mw := 0.8
	var pitch := 1.6
	for side in 4:
		var span: float = (hw if side < 2 else td * 0.5) - 0.5
		var nm: int = int(floor(span * 2.0 / pitch))
		for i in nm + 1:
			var t: float = -span + (span * 2.0) * float(i) / float(maxi(nm, 1))
			if side < 2 and absf(t) < 1.7:
				continue
			match side:
				0: k.fbox("brick", f, t - mw * 0.5, t + mw * 0.5, mh0, mh1, -0.26, 0.14)
				1: k.fbox("brick", f, t - mw * 0.5, t + mw * 0.5, mh0, mh1, -td - 0.14, -td + 0.26)
				2: k.fbox("brick", f, hw - 0.26, hw + 0.14, mh0, mh1, -td * 0.5 + t - mw * 0.5, -td * 0.5 + t + mw * 0.5)
				_: k.fbox("brick", f, -hw - 0.14, -hw + 0.26, mh0, mh1, -td * 0.5 + t - mw * 0.5, -td * 0.5 + t + mw * 0.5)
			match side:
				0: k.fbox("limestone", f, t - mw * 0.5 - 0.04, t + mw * 0.5 + 0.04, mh1, mh1 + 0.14, -0.3, 0.18)
				1: k.fbox("limestone", f, t - mw * 0.5 - 0.04, t + mw * 0.5 + 0.04, mh1, mh1 + 0.14, -td - 0.18, -td + 0.3)
				2: k.fbox("limestone", f, hw - 0.3, hw + 0.18, mh1, mh1 + 0.14, -td * 0.5 + t - mw * 0.5 - 0.04, -td * 0.5 + t + mw * 0.5 + 0.04)
				_: k.fbox("limestone", f, -hw - 0.18, -hw + 0.3, mh1, mh1 + 0.14, -td * 0.5 + t - mw * 0.5 - 0.04, -td * 0.5 + t + mw * 0.5 + 0.04)
	# pilaster strips, carved panels and corbels on all four faces
	var faces: Array = [
		[f, 0.0], [HK.Frame.new(Vector3(TOWER_X, 0, TOWER_ZC + hw), Vector3(-1, 0, 0).rotated(Vector3.UP, 0.0) * -1.0), td * 0.5],
		[HK.Frame.new(Vector3(TOWER_X + td, 0, TOWER_ZC - hw), Vector3(0, 0, 1)), hw],
		[HK.Frame.new(Vector3(TOWER_X + td, 0, TOWER_ZC + hw), Vector3(-1, 0, 0)), td * 0.5],
	]
	# north face frame: along +x from the NW corner, n = -z
	faces[1] = [HK.Frame.new(Vector3(TOWER_X, 0, TOWER_ZC - hw), Vector3(1, 0, 0)), td * 0.5]
	for fi in faces.size():
		var ff: HK.Frame = faces[fi][0]
		var ac: float = faces[fi][1]
		var half: float = (hw if fi % 2 == 0 else td * 0.5) - c
		var strips: Array = [-half + 0.35, -half * 0.42, half * 0.42, half - 0.35]
		if fi == 0:
			strips = [-half + 0.35, -3.75, 3.75, half - 0.35]
		for sx in strips:
			var a: float = ac + sx
			k.fbox("limestone", ff, a - 0.28, a + 0.28, hc - 1.0, ht + 0.2, -0.05, 0.16)
			k.fbox("stone", ff, a - 0.36, a + 0.36, hc + 4.6, hc + 5.35, -0.05, 0.24)       # carved panel
			k.fbox("stone", ff, a - 0.22, a + 0.22, hc - 1.6, hc - 1.0, -0.05, 0.3)         # corbel
			k.fbox("stone", ff, a - 0.16, a + 0.16, hc - 1.95, hc - 1.6, -0.05, 0.22)
		# small carved crocket gable on the face centre
		var prof := PackedVector2Array([Vector2(-1.3, ht + 0.45), Vector2(1.3, ht + 0.45), Vector2(0.0, ht + 1.85)])
		if fi % 2 == 0:
			k.extrude_profile_ah("limestone", ff, ac, prof, -0.3, 0.28)
			k.cyl("stone", ff.p(ac, ht + 1.8, 0.0), 0.12, 0.0, 0.7, 6)
		# narrow lancet windows on the side faces of the shaft
		if fi != 0:
			var ops: Array = []
			for hh in [fl + 9.0, fl + 12.6]:
				ops.append(k.window(ff, ac, hh, 1.1, 2.6, 0.0, {"glass_key": "leaded", "frame_key": "limestone",
					"reveal_key": "limestone", "depth": 0.3, "frame_w": 0.1, "mull_v": 1, "mull_h": 1,
					"sill_key": "limestone", "arch": true, "wall_key": "brick"}))
			for r in ops:
				var rr: Rect2 = r
				# cover the brick box face behind the opening with a recessed backing
				k.fbox("leaded", ff, rr.position.x, rr.end.x, rr.position.y, rr.end.y, -0.32, -0.3)

	# -- central limestone frame on the west face --
	var pa := 3.75
	var pd := 0.3
	var arch_sill: float = fl + 12.35
	var arch_h := 5.05
	var mid_sill: float = fl + 7.75
	var mid_h := 3.45
	var ops2: Array = []
	ops2.append(k.window(f, 0.0, arch_sill, 5.5, arch_h, pd, {"glass_key": "leaded", "frame_key": "limestone",
		"reveal_key": "limestone", "depth": 0.28, "frame_w": 0.15, "mull_v": 4, "mull_h": 2, "arch": true,
		"wall_key": "limestone", "surround_key": "stone", "surround_w": 0.32, "surround_proj": 0.08,
		"sill_key": "limestone", "sill_proj": 0.1}))
	ops2.append(k.window(f, 0.0, mid_sill, 5.5, mid_h, pd, {"glass_key": "leaded", "frame_key": "limestone",
		"reveal_key": "limestone", "depth": 0.26, "frame_w": 0.14, "mull_v": 4, "mull_h": 2,
		"sill_key": "limestone", "sill_proj": 0.1, "lintel_key": "stone"}))
	k.wall_openings("limestone", f, -pa, pa, fl + 7.6, hc + 1.5, pd, ops2)
	k.fbox("limestone", f, -pa, -pa + 0.01, fl + 7.6, hc + 1.5, 0.0, pd)
	k.fbox("limestone", f, pa - 0.01, pa, fl + 7.6, hc + 1.5, 0.0, pd)
	k.fbox("stone", f, -pa - 0.1, pa + 0.1, hc + 1.5, hc + 1.72, -0.02, pd + 0.1)
	# corbel row between the window block and the arched window
	for i in 6:
		var a: float = -2.6 + 5.2 * float(i) / 5.0
		k.fbox("stone", f, a - 0.16, a + 0.16, fl + 11.55, fl + 12.2, pd - 0.02, pd + 0.24)
	# fluted band below the window block
	for i in 15:
		var a2: float = -3.1 + 6.2 * float(i) / 14.0
		k.fbox("stone", f, a2 - 0.07, a2 + 0.07, fl + 5.95, fl + 7.45, pd, pd + 0.09)
	k.fbox("limestone", f, -pa, pa, fl + 5.8, fl + 7.6, 0.0, pd)

	# -- pylons + portal block --
	var fd: float = FRONT_D
	var py_in := 3.15
	var py_out := 5.0
	var py_top: float = fl + 11.7
	var porch: float = fl
	var porch_open_top: float = fl + 7.6
	# portal front face with the arched doorway
	var dw := 4.5
	var dh := 5.1
	var door_ops: Array = [k.window(f, 0.0, porch, dw, dh, fd, {"glass_key": "leaded", "frame_key": "limestone",
		"reveal_key": "limestone", "depth": 1.05, "frame_w": 0.09, "mull_v": 3, "mull_h": 1, "arch": true,
		"wall_key": "limestone", "surround_key": "stone", "surround_w": 0.38, "surround_proj": 0.1})]
	k.wall_openings("limestone", f, -py_in, py_in, y0, porch_open_top, fd, door_ops)
	k.fbox("limestone", f, -py_in, py_in, y0, porch, 0.0, fd)                     # porch floor block
	k.fbox("stone", f, -py_in, py_in, porch_open_top, porch_open_top + 0.3, 0.0, fd + 0.08)   # portal cap
	# door leaves (4) set inside the reveal
	var dg: float = fd - 1.05 + 0.05
	for i in 4:
		var a0: float = -dw * 0.5 + 0.1 + (dw - 0.2) * float(i) / 4.0
		var a1: float = a0 + (dw - 0.2) / 4.0 - 0.04
		k.fbox("wood", f, a0, a1, porch, porch + 3.0, dg, dg + 0.07)
		k.fbox("leaded", f, a0 + 0.18, a1 - 0.18, porch + 1.6, porch + 2.6, dg + 0.07, dg + 0.08)
		k.fbox("iron", f, a1 - 0.14, a1 - 0.1, porch + 1.0, porch + 1.3, dg + 0.07, dg + 0.12)
	k.fbox("stone", f, -dw * 0.5, dw * 0.5, porch + 3.0, porch + 3.18, dg, dg + 0.1)   # transom bar
	# pylons
	for s in [-1.0, 1.0]:
		var pa0: float = s * py_in if s > 0.0 else -py_out
		var pa1: float = py_out if s > 0.0 else -py_in
		k.fbox("limestone", f, pa0, pa1, y0, py_top, 0.0, fd)
		k.fbox("stone", f, pa0 - 0.08, pa1 + 0.08, y0, porch + 0.5, 0.0, fd + 0.08)   # base course
		k.fbox("stone", f, pa0 - 0.1, pa1 + 0.1, py_top, py_top + 0.28, -0.05, fd + 0.12)
		k.fbox("stone", f, pa0 + 0.12, pa1 - 0.12, py_top + 0.28, py_top + 0.5, 0.05, fd - 0.02)
		k.col_fbox(f, pa0, pa1, y0, py_top, 0.0, fd)
		# carved figure pair in high relief at the top of the pylon front
		var pc: float = (pa0 + pa1) * 0.5
		k.fbox("stone", f, pa0 + 0.1, pa1 - 0.1, fl + 8.95, fl + 9.2, fd, fd + 0.28)      # ledge
		k.fbox("stone", f, pa0 + 0.05, pa1 - 0.05, py_top - 0.35, py_top - 0.1, fd, fd + 0.3)   # hood
		for j in [-1.0, 1.0]:
			var fa: float = pc + j * 0.43
			var foot: Vector3 = f.p(fa, fl + 9.2, fd + 0.18)
			k.cyl("stone", foot, 0.3, 0.24, 1.25, 8)                                       # robe
			k.cyl("stone", foot + Vector3.UP * 1.25, 0.24, 0.27, 0.3, 8)                    # torso
			k.box("stone", foot + Vector3.UP * 1.62, f.u * 0.3, Vector3.UP * 0.09, f.n * 0.16)   # shoulders
			k.sphere("stone", foot + Vector3.UP * 1.88, 0.17, 3, 8)                         # head
		k.fbox("stone", f, pc - 0.18, pc + 0.18, fl + 10.0, fl + 10.5, fd + 0.1, fd + 0.45)   # held tablet / emblem
	k.col_fbox(f, -py_in, py_in, y0, porch, 0.0, fd)
	k.col_fbox(f, -py_in, py_in, porch_open_top - 2.5, porch_open_top + 0.3, 0.0, fd)

	# -- porch steps down to grade, cheek blocks, lamp standards --
	var g_foot: float = g_front
	var rise: float = maxf(porch - g_foot, 0.15)
	var n_steps: int = maxi(int(round(rise / 0.16)), 1)
	var rr: float = rise / float(n_steps)
	var run := 0.38
	var sa := 3.4
	for i in n_steps:
		var top: float = g_foot + rr * float(i + 1)
		var dd: float = fd + run * float(n_steps - i)
		k.fbox("limestone", f, -sa, sa, g_foot - 0.4, top, fd - 0.1, dd)
	var d_end: float = fd + run * float(n_steps)
	k.col_ramp(f, -sa, sa, fd, porch, d_end + 0.01, g_foot)
	var lamps: Array = []
	for s2 in [-1.0, 1.0]:
		var la: float = s2 * 4.3
		var ld: float = d_end + 0.2
		var gy: float = HK.Kit.ground_y(f.p(la, 0.0, ld), g_foot)
		k.fbox("limestone", f, la - 0.55, la + 0.55, gy - 0.3, gy + 1.35, ld - 0.55, ld + 0.55)
		k.fbox("stone", f, la - 0.62, la + 0.62, gy + 1.35, gy + 1.5, ld - 0.62, ld + 0.62)
		k.col_fbox(f, la - 0.55, la + 0.55, gy - 0.3, gy + 1.5, ld - 0.55, ld + 0.55)
		var pb: Vector3 = f.p(la, gy + 1.5, ld)
		k.cyl("iron", pb, 0.2, 0.14, 0.5, 10)
		k.cyl("iron", pb + Vector3.UP * 0.5, 0.1, 0.075, 2.7, 8)
		k.box("iron", pb + Vector3.UP * 2.75, f.u * 0.42, Vector3.UP * 0.035, f.n * 0.035)
		for sx in [-1.0, 1.0]:
			k.sphere("globe", pb + Vector3.UP * 2.98 + f.u * (0.4 * sx), 0.17, 3, 8)
		k.sphere("globe", pb + Vector3.UP * 3.52, 0.3, 4, 10)
		lamps.append(pb + Vector3.UP * 3.52)
	# low hedge beds flanking the walk (the "P" bed in front of the steps, simplified)
	for s3 in [-1.0, 1.0]:
		var ha0: float = s3 * 1.6 if s3 > 0.0 else -9.0
		var ha1: float = 9.0 if s3 > 0.0 else -1.6
		var hd0: float = d_end + 2.5
		var gy2: float = HK.Kit.ground_y(f.p((ha0 + ha1) * 0.5, 0.0, hd0 + 1.5), g_foot)
		k.fbox("hedge", f, ha0, ha1, gy2 - 0.2, gy2 + 0.85, hd0, hd0 + 3.0)

	var door: Vector3 = f.p(0.0, porch, fd - 0.95)
	var approach: Vector3 = f.p(0.0, g_foot, d_end + 1.5)
	return {"door": door, "approach": approach, "lamps": lamps}


# ==============================================================================================================
# Union Club Hotel wing
# ==============================================================================================================

static func _build_hotel(bldg: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "UnionClubHotel"
	root.set_meta(&"landmark_id", &"union_club_hotel")
	root.set_meta(&"osm_id", HOTEL_ID)
	var poly: PackedVector2Array = HK.Kit.to_poly(bldg.get("footprint_xz", null))
	if poly.size() < 3:
		poly = hotel_fallback()
	poly = HK.Kit.ccw(poly)
	var gm: Vector2 = _ground_info(bldg, poly)
	var base: float = gm.x + clampf(gm.y - gm.x, 0.0, 0.6)
	var y0: float = gm.x - 0.4
	var fl: float = base
	var k := HK.Kit.new()
	_materials(k)
	var u_eave: float = fl + U_EAVE
	var wf := func(p: Vector2, r: Dictionary, _L: float) -> bool:
		# no windows on the party wall below the union's roof
		if absf(p.y - 262.85) < 0.4 and p.x > 271.0 and p.x < 287.7 and float(r["sill"]) < u_eave + 4.0:
			return false
		return true
	var win := {
		"glass_key": "glass", "frame_key": "frame", "reveal_key": "limestone", "sill_key": "limestone",
		"depth": 0.22, "frame_w": 0.07, "sill_proj": 0.08,
	}
	k.facade_ring(poly, {
		"wall_key": "brick", "y0": y0, "y1": fl + H_EAVE, "wall_h0": fl + 0.9,
		"bay": 3.9, "margin": 1.4, "min_edge": 3.4, "win": win, "win_filter": wf,
		"rows": [
			{"sill": fl + 1.1, "h": 3.5, "w": 1.75, "arch": true, "mull_v": 1, "mull_h": 2,
				"surround_key": "limestone", "surround_w": 0.18},
			{"sill": fl + 5.4, "h": 2.15, "w": 1.6, "mull_v": 1, "mull_h": 1, "lintel_key": "limestone"},
			{"sill": fl + 8.5, "h": 2.15, "w": 1.6, "mull_v": 1, "mull_h": 1, "lintel_key": "limestone"},
			{"sill": fl + 11.5, "h": 1.95, "w": 1.6, "mull_v": 1, "mull_h": 1, "lintel_key": "limestone"},
		],
		"plinth": {"key": "limestone", "y1": fl + 0.9, "proj": 0.07},
		"belts": [
			{"key": "limestone", "y": fl + 4.95, "h": 0.28, "proj": 0.08},
			{"key": "limestone", "y": fl + H_EAVE - 0.45, "h": 0.45, "proj": 0.22},
		],
	})
	k.cap("deck", poly, fl + H_EAVE, true)
	var y: float = fl + H_EAVE
	_slate_block(k, 266.2, 298.9, 152.2, 167.5, y, 5.0, 99.0, 0.45, 6.0, {"n": true, "s": true}, Rect2())
	_slate_block(k, 266.2, 282.1, 167.5, 192.5, y, 5.0, 99.0, 0.45, 6.0, {"w": true}, Rect2())
	_slate_block(k, 281.0, 297.1, 188.5, 230.5, y, 5.0, 99.0, 0.45, 6.0, {"e": true, "w": true}, Rect2())
	_slate_block(k, 271.2, 296.7, 229.2, 262.85, y, 5.0, 6.5, 0.45, 6.0, {"e": true, "w": true}, Rect2())
	# tall chimneys typical of the collegiate-Gothic roofline
	for cxz in [Vector2(290.0, 160.0), Vector2(274.0, 180.0), Vector2(289.0, 210.0), Vector2(284.0, 246.0)]:
		k.aabb("brick", Vector3(cxz.x - 0.7, y + 2.0, cxz.y - 0.45), Vector3(cxz.x + 0.7, y + 7.2, cxz.y + 0.45))
		k.aabb("limestone", Vector3(cxz.x - 0.82, y + 7.2, cxz.y - 0.57), Vector3(cxz.x + 0.82, y + 7.5, cxz.y + 0.57))
	var mi: MeshInstance3D = k.finish(root, "UnionClubHotel")
	root.set_meta(&"tri_count", k.tris)
	mi.set_meta(&"tri_count", k.tris)
	return root
