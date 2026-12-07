extends RefCounted
## Neil Armstrong Hall of Engineering (2007) + seated Armstrong statue — landmark builder (MAP team, landmarks-b).
##
## Contract (docs/pve/map/PLAN.md §5): `static func build(bldg: Dictionary) -> Node3D`; root at world origin,
## children in WORLD coordinates. Fitted to the real OSM footprint way/117146481 (h 16.5 m).
## Orientation (from armstrong_hall_1/2 + the OSM plan): the dramatic folded copper "sail" roof and the glass
## atrium sit on the obtuse NE corner (-17.1, -429.2) facing the Stadium Ave / Northwestern Ave intersection.
## The main entrance is under the atrium on the NORTH face (Stadium Ave), with "NEIL ARMSTRONG HALL OF
## ENGINEERING" lettering on the brick to the west of it and the seated young-Armstrong bronze on a pale stone
## block in front of the glass. Moon-boot-print plaques lead north from the doors toward Stadium Ave.
## Massing: red-brick walls with punched windows to +12.4 m, cream-panel top storey with ribbon windows to
## +16.5 m, flat roof; the sail is two folded copper plates (red soffit) rising from the east-wing eave and
## the north-wing roof to a sharp apex (~+32 m) cantilevered beyond the corner, propped by a single strut.
## Uses the shared landmarks-b Kit (HovdeHallBuilder.gd).

const HK := preload("res://procgen/HovdeHallBuilder.gd")

const OSM_ID := "way/117146481"
const CORNER := Vector2(-17.08, -429.21)
const WALL_H := 16.5
const BRICK_H := 12.4
const APEX_H := 25.0   # ~1.5x parapet height (measured on armstrong_hall_1)
const ATR_N := 18.0      # atrium length along the north face (from the corner)
const ATR_E := 16.0      # atrium length along the NE face


static func footprint_fallback() -> PackedVector2Array:
	var a: Array = [-113.89, -391.65, -118.14, -388.43, -128.13, -375.27, -132.9, -377.67, -134.48, -376.22,
		-151.07, -396.33, -158.67, -405.52, -156.53, -407.34, -157.29, -408.34, -145.41, -417.91, -151.41, -425.28,
		-157.38, -433.21, -146.44, -433.26, -142.02, -433.15, -69.63, -431.24, -17.08, -429.21, 1.93, -402.55,
		3.53, -400.02, -2.74, -398.29, -4.37, -398.33, -27.51, -379.18, -44.24, -399.31, -122.18, -401.59]
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(Vector2(float(a[i]), float(a[i + 1])))
	return out


static func _materials(k: HK.Kit) -> void:
	var M := HK.Kit
	k.define("brick", M.mat_srgb("arm_brick", 0, Color(0.56, 0.255, 0.185), Color(0.45, 0.19, 0.15), 0.86, 0.0,
		Vector2(0.215, 0.072), 0.008, Color(0.44, 0.41, 0.37), 1.0, 0.18, 0.55))
	k.define("cast", M.mat_srgb("arm_cast", 9, Color(0.82, 0.79, 0.71), Color(0.74, 0.71, 0.63), 0.75))
	k.define("panel", M.mat_srgb("arm_panel", 5, Color(0.86, 0.84, 0.78), Color(0.80, 0.78, 0.72), 0.5, 0.2,
		Vector2(1.5, 0.9), 0.006, Color(0.55, 0.55, 0.52), 0.4, 0.12, 0.15))
	k.define("glass", M.mat("arm_glass", 4, Color(0.10, 0.15, 0.19), Color(1.0, 0.9, 0.72), 0.05, 0.35))
	k.define("mullion", M.mat("arm_mullion", 6, Color(0.62, 0.64, 0.66), Color(0.62, 0.64, 0.66), 0.35, 0.7))
	k.define("frame", M.mat("arm_frame", 6, Color(0.30, 0.31, 0.33), Color(0.30, 0.31, 0.33), 0.4, 0.6))
	k.define("copper", M.mat_srgb("arm_copper", 5, Color(0.50, 0.34, 0.24), Color(0.40, 0.27, 0.18), 0.45, 0.7,
		Vector2(1.2, 2.4), 0.008, Color(0.25, 0.12, 0.08), 0.5, 0.1, 0.25))
	k.define("redsoffit", M.mat_srgb("arm_red", 5, Color(0.62, 0.22, 0.15), Color(0.53, 0.18, 0.12), 0.5, 0.35,
		Vector2(1.2, 2.4), 0.006, Color(0.35, 0.10, 0.06), 0.4, 0.05, 0.15))
	k.define("deck", M.mat("arm_deck", 6, Color(0.42, 0.42, 0.42), Color(0.42, 0.42, 0.42), 0.95))
	k.define("interior", M.mat("arm_interior", 6, Color(0.78, 0.76, 0.72), Color(0.78, 0.76, 0.72), 0.85))
	k.define("floor", M.mat("arm_floor", 6, Color(0.55, 0.52, 0.48), Color(0.55, 0.52, 0.48), 0.4))
	k.define("bronze", M.mat("arm_bronze", 7, Color(0.30, 0.22, 0.14), Color(0.20, 0.15, 0.09), 0.4, 0.85))
	k.define("pale", M.mat_srgb("arm_pale", 1, Color(0.86, 0.83, 0.76), Color(0.80, 0.77, 0.70), 0.7, 0.0,
		Vector2(1.3, 0.55), 0.004, Color(0.7, 0.68, 0.62), 0.3, 0.1, 0.2))
	k.define("granite", M.mat("arm_granite", 9, Color(0.40, 0.40, 0.42), Color(0.30, 0.30, 0.32), 0.5))


static func _insert_at(poly: PackedVector2Array, i_from: int, i_to: int, dist: float) -> Vector2:
	var a: Vector2 = poly[i_from]
	var b: Vector2 = poly[i_to]
	return a + (b - a).normalized() * minf(dist, a.distance_to(b) - 1.0)


## Cached (see HovdeHallBuilder.Kit.cached_build): later calls return a ~1 ms duplicate of the template.
static func build(bldg: Dictionary = {}) -> Node3D:
	return HK.Kit.cached_build(HK.Kit.bkey("armstrong", bldg), _build_impl.bind(bldg))


## Off-main-thread warm-up: call at registry init / when the chunk is queued.
static func prewarm(bldg: Dictionary = {}) -> void:
	HK.Kit.prewarm(HK.Kit.bkey("armstrong", bldg), _build_impl.bind(bldg))


## CampusLandmarkRegistry.prewarm_all() hook: non-blocking, builds the OSM-fitted template on a worker thread.
static func prewarm_async() -> void:
	HK.Kit.prewarm_ids("armstrong", [OSM_ID], _build_impl)


static func is_prewarm_done() -> bool:
	return HK.Kit.tag_done("armstrong")


static func _build_impl(bldg: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "NeilArmstrongHall"
	root.set_meta(&"landmark_id", &"neil_armstrong_hall")
	root.set_meta(&"osm_id", OSM_ID)
	var poly: PackedVector2Array = HK.Kit.to_poly(bldg.get("footprint_xz", null))
	if poly.size() < 3:
		poly = footprint_fallback()
	poly = HK.Kit.ccw(poly)
	poly = HK.Kit.merge_collinear(poly, 4.0)
	var gm: Vector2 = HK.Kit.ground_min_max(bldg, poly)
	var base: float = gm.x + clampf(gm.y - gm.x, 0.0, 0.6)
	var y0: float = gm.x - 0.4

	# ---- locate the NE corner and split its two edges at the atrium extents ----
	var ci := 0
	var best := 1e9
	for i in poly.size():
		var dd: float = poly[i].distance_to(CORNER)
		if dd < best:
			best = dd
			ci = i
	var n: int = poly.size()
	var c: Vector2 = poly[ci]
	var ip: int = (ci - 1 + n) % n
	var inx: int = (ci + 1) % n
	var p_prev: Vector2 = _insert_at(poly, ci, ip, ATR_N if absf(poly[ip].y - c.y) < 8.0 else ATR_E)
	var p_next: Vector2 = _insert_at(poly, ci, inx, ATR_N if absf(poly[inx].y - c.y) < 8.0 else ATR_E)
	var split := PackedVector2Array()
	for i in n:
		if i == ci:
			split.append(p_prev)
			split.append(c)
			split.append(p_next)
		else:
			split.append(poly[i])
	# the north-face atrium end (the one level with the corner) and the NE-face end
	var p_n: Vector2 = p_prev if absf(p_prev.y - c.y) < 4.0 else p_next
	var p_e: Vector2 = p_next if p_n == p_prev else p_prev
	var g_door: float = HK.Kit.ground_y(Vector3(c.x - 13.0, 0.0, c.y - 4.0), base)
	var fl: float = base + clampf(g_door + 0.12 - base, 0.0, 0.8)

	var k := HK.Kit.new()
	_materials(k)

	var skip := func(p0: Vector2, p1: Vector2) -> bool:
		return ((p0 + p1) * 0.5).distance_to(c) < 12.0
	# ---- brick storeys with punched windows ----
	k.facade_ring(split, {
		"wall_key": "brick", "y0": y0, "y1": fl + BRICK_H, "wall_h0": fl + 0.6, "merge_collinear": false,
		"bay": 6.4, "margin": 2.4, "min_edge": 5.0, "skip_edge": skip,
		"win_filter": func(p: Vector2, _r: Dictionary, _L: float) -> bool:
			# keep the brick west of the atrium blank where the lettering is
			return not (absf(p.y - c.y) < 3.0 and p.x > c.x - 40.0),
		"win": {"glass_key": "glass", "frame_key": "frame", "reveal_key": "cast", "sill_key": "cast",
			"depth": 0.22, "frame_w": 0.06, "sill_proj": 0.05},
		"rows": [
			{"sill": fl + 1.0, "h": 2.7, "w": 3.2, "mull_v": 2, "mull_h": 1},
			{"sill": fl + 5.0, "h": 2.4, "w": 3.2, "mull_v": 2, "mull_h": 1},
			{"sill": fl + 8.9, "h": 2.4, "w": 3.2, "mull_v": 2, "mull_h": 1},
		],
		"plinth": {"key": "cast", "y1": fl + 0.6, "proj": 0.05},
		"belts": [{"key": "cast", "y": fl + BRICK_H - 0.32, "h": 0.32, "proj": 0.08}],
	})
	# ---- cream-panel top storey with ribbon windows ----
	k.facade_ring(split, {
		"wall_key": "panel", "y0": fl + BRICK_H, "y1": fl + WALL_H, "merge_collinear": false,
		"bay": 3.0, "margin": 1.2, "min_edge": 3.0, "skip_edge": skip, "collision": false,
		"win": {"glass_key": "glass", "frame_key": "mullion", "reveal_key": "panel", "depth": 0.12, "frame_w": 0.06},
		"rows": [{"sill": fl + BRICK_H + 0.75, "h": 2.15, "w": 2.7, "mull_v": 1, "mull_h": 0}],
		"belts": [{"key": "panel", "y": fl + WALL_H - 0.5, "h": 0.7, "proj": 0.35}],
	})
	k.col_prism(split, fl + BRICK_H, fl + WALL_H)
	k.cap("deck", split, fl + WALL_H + 0.05, true)

	_build_atrium(k, c, p_n, p_e, y0, fl)
	_build_sail(k, split, ci + 1, c, p_n, p_e, fl)
	var ent: Dictionary = _build_entrance(k, c, p_n, fl, g_door)

	root.set_meta(&"entrance_world_pos", ent["door"])
	root.set_meta(&"front_center", ent["door"])
	root.set_meta(&"facing", ent["facing"])
	root.set_meta(&"statue_world_pos", ent["statue"])
	var mi: MeshInstance3D = k.finish(root, "NeilArmstrongHall")
	root.set_meta(&"tri_count", k.tris)
	mi.set_meta(&"tri_count", k.tris)
	return root


## Glass curtain walls on the two corner sub-edges + atrium interior (back walls, floor, ceiling, balconies).
static func _build_atrium(k: HK.Kit, c: Vector2, p_n: Vector2, p_e: Vector2, y0: float, fl: float) -> void:
	var top: float = fl + WALL_H
	for seg in [[p_n, c], [c, p_e]]:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		# orient the frame so n points outward (ccw: outward = (e.z, -e.x)); the ring order is ccw already
		var f := HK.Frame.new(Vector3(a.x, 0.0, a.y), Vector3(b.x - a.x, 0.0, b.y - a.y))
		var mid := Vector3((a.x + b.x) * 0.5, 0.0, (a.y + b.y) * 0.5)
		var to_c := Vector3(c.x, 0.0, c.y) - mid
		var inward := Vector3(-f.n.x, 0.0, -f.n.z)
		var outward_ok: bool = true
		# the far atrium interior point must be on the -n side
		var q := Vector3((p_n.x + p_e.x) * 0.5 - c.x, 0.0, (p_n.y + p_e.y) * 0.5 - c.y)
		if q.dot(inward) < 0.0:
			outward_ok = false
		if not outward_ok:
			f = HK.Frame.new(Vector3(b.x, 0.0, b.y), Vector3(a.x - b.x, 0.0, a.y - b.y))
		var _u0 := to_c
		var L: float = a.distance_to(b)
		k.quad("glass", f.p(0.0, fl + 0.45, 0.0), f.p(L, fl + 0.45, 0.0), f.p(L, top - 0.6, 0.0), f.p(0.0, top - 0.6, 0.0), f.n)
		k.quad("glass", f.p(0.0, fl + 0.45, -0.05), f.p(L, fl + 0.45, -0.05), f.p(L, top - 0.6, -0.05),
			f.p(0.0, top - 0.6, -0.05), -f.n)
		var nv: int = maxi(int(round(L / 1.55)), 1)
		for i in nv + 1:
			var av: float = L * float(i) / float(nv)
			var wv: float = 0.11 if (i == 0 or i == nv) else 0.05
			k.fbox("mullion", f, av - wv, av + wv, fl + 0.4, top - 0.55, -0.06, 0.2)
		var hh: float = fl + 0.45
		var row := 0
		while hh < top - 1.0:
			k.fbox("mullion", f, 0.0, L, hh, hh + (0.12 if row % 3 == 0 else 0.06), -0.06, 0.14)
			hh += 1.85 if row % 3 != 2 else 1.6
			row += 1
		k.fbox("cast", f, -0.05, L + 0.05, y0, fl + 0.45, -0.1, 0.2)                 # base curb
		k.fbox("panel", f, -0.1, L + 0.1, top - 0.6, top + 0.65, -0.3, 0.35)         # fascia
		k.col_fbox(f, 0.0, L, y0, top, -0.2, 0.1)
	# interior: parallelogram behind the glass
	var q2: Vector2 = p_n + p_e - c
	var hint_c := Vector3(c.x, 0.0, c.y)
	for w in [[p_n, q2], [q2, p_e]]:
		var a2: Vector2 = w[0]
		var b2: Vector2 = w[1]
		var m := Vector3((a2.x + b2.x) * 0.5, 0.0, (a2.y + b2.y) * 0.5)
		var hint: Vector3 = (hint_c - m).normalized()
		k.quad("interior", Vector3(a2.x, fl, a2.y), Vector3(b2.x, fl, b2.y), Vector3(b2.x, top - 0.3, b2.y),
			Vector3(a2.x, top - 0.3, a2.y), hint)
		# balconies with glass rails on three upper levels
		var bf := HK.Frame.new(Vector3(a2.x, 0.0, a2.y), Vector3(b2.x - a2.x, 0.0, b2.y - a2.y))
		var sgn: float = 1.0 if bf.n.dot(hint) > 0.0 else -1.0
		var Lb: float = a2.distance_to(b2)
		for lv in [4.3, 8.3, 12.3]:
			var d0: float = 0.0
			var d1: float = 3.0 * sgn
			k.fbox("interior", bf, 0.4, Lb - 0.4, fl + lv - 0.4, fl + lv, minf(d0, d1), maxf(d0, d1))
			k.fbox("glass", bf, 0.4, Lb - 0.4, fl + lv, fl + lv + 1.05, minf(d1, d1 - 0.04 * sgn), maxf(d1, d1 - 0.04 * sgn))
	var atr := HK.Kit.ccw(PackedVector2Array([p_n, c, p_e, q2]))
	k.cap("floor", atr, fl + 0.02, true)
	k.cap("interior", atr, top - 0.3, false)


## Folded copper sail: apex beyond the corner, plates A-L-V and A-V-R, red soffit, strut, back fill panels.
static func _build_sail(k: HK.Kit, poly: PackedVector2Array, ci: int, c: Vector2, p_n: Vector2, p_e: Vector2,
		fl: float) -> void:
	var n: int = poly.size()
	var en: Vector2 = (p_n - c).normalized()
	var ee: Vector2 = (p_e - c).normalized()
	var out_dir: Vector2 = -(en + ee).normalized()
	var eave: float = fl + WALL_H + 0.75
	# L: just past the far end of the NE (east) face; R: on the north face ~30 m west of the corner
	var far_e: Vector2 = c
	for step in [1, -1]:
		var j: int = (ci + step + n) % n
		var j2: int = (ci + 2 * step + n) % n
		if poly[j].distance_to(p_e) < 0.1:
			far_e = poly[j2]
	if far_e == c:
		far_e = c + ee * 33.0
	var e_len: float = c.distance_to(far_e)
	var e_out := Vector2(ee.y, -ee.x)
	if e_out.dot(out_dir) < 0.0:
		e_out = -e_out
	var n_out := Vector2(en.y, -en.x)
	if n_out.dot(out_dir) < 0.0:
		n_out = -n_out
	# Steep prow (armstrong_hall_2): front edges A-L / A-R drop steeply to the eaves close to the atrium,
	# the ridge A-V falls back to the roof deep inside the plan; open front shows the red soffit + strut.
	var A2: Vector2 = c + out_dir * 5.0
	var L2: Vector2 = c + ee * minf(15.0, e_len - 2.0) + e_out * 1.6
	var R2: Vector2 = c + en * 12.0 + n_out * 1.6
	var V2: Vector2 = c - out_dir * 24.0
	var A := Vector3(A2.x, fl + APEX_H, A2.y)
	var L := Vector3(L2.x, eave, L2.y)
	var R := Vector3(R2.x, eave, R2.y)
	var V := Vector3(V2.x, fl + WALL_H + 1.2, V2.y)
	# long copper eave continuing along the east (NE) wing (armstrong_hall_1)
	var fe := HK.Frame.new(Vector3(c.x, 0.0, c.y), Vector3(ee.x, 0.0, ee.y))
	var sg: float = 1.0 if Vector2(fe.n.x, fe.n.z).dot(e_out) > 0.0 else -1.0
	k.fbox("copper", fe, minf(15.0, e_len - 2.0), e_len + 0.6, fl + WALL_H + 0.35, fl + WALL_H + 1.0,
		minf(-0.4 * sg, 2.0 * sg), maxf(-0.4 * sg, 2.0 * sg))
	var th := Vector3(0.0, 0.55, 0.0)
	# triangular opening under the apex (armstrong_hall_2): plates meet only on the upper fold A-P;
	# the void P-Lm-V-Rm shows the strut and the red roof behind.
	var P: Vector3 = A.lerp(V, 0.42)
	var Lm: Vector3 = L.lerp(V, 0.55)
	var Rm: Vector3 = R.lerp(V, 0.55)
	for tri in [[A, L, Lm], [A, Lm, P], [A, P, Rm], [A, Rm, R]]:
		var p0: Vector3 = tri[0]
		var p1: Vector3 = tri[1]
		var p2: Vector3 = tri[2]
		var nrm: Vector3 = (p1 - p0).cross(p2 - p0).normalized()
		if nrm.y < 0.0:
			nrm = -nrm
		k.tri("redsoffit", p0, p1, p2, -nrm)
		k.tri("copper", p0 + th, p1 + th, p2 + th, nrm)
	# edge fascias (copper) around the outer boundary A-L, L-V, V-R, R-A
	for e in [[A, L], [L, Lm], [Lm, P], [P, Rm], [Rm, R], [R, A]]:
		var e0: Vector3 = e[0]
		var e1: Vector3 = e[1]
		var mid: Vector3 = (e0 + e1) * 0.5
		var cen: Vector3 = (A + L + V + R) * 0.25
		var hint := Vector3(mid.x - cen.x, 0.0, mid.z - cen.z)
		k.quad("copper", e0, e1, e1 + th, e0 + th, hint)
	# back fill panels from the roof deck up to the plate's lower edges L-V and V-R (closes the sail behind)
	var deck: float = fl + WALL_H + 0.05
	for e2 in [[L, V], [V, R]]:
		var b0: Vector3 = e2[0]
		var b1: Vector3 = e2[1]
		var hint2: Vector3 = Vector3(b0.x + b1.x, 0.0, b0.z + b1.z) * 0.5 - Vector3(A.x, 0.0, A.z)
		k.quad("copper", Vector3(b0.x, deck, b0.z), Vector3(b1.x, deck, b1.z), b1, b0, hint2)
		k.quad("redsoffit", Vector3(b1.x, deck, b1.z), Vector3(b0.x, deck, b0.z), b0, b1, -hint2)
	# red-painted roof under the void (seen through the triangle under the apex)
	k.cap("redsoffit", HK.Kit.ccw(PackedVector2Array([c + out_dir * 0.2, p_e, V2, p_n])), deck + 0.04, true)
	# strut: from the atrium roof up to the underside of the A-V fold
	var s0 := Vector3(c.x, deck, c.y) + Vector3(-out_dir.x, 0.0, -out_dir.y) * 4.0
	var s1: Vector3 = A.lerp(V, 0.3) - Vector3(0.0, 0.05, 0.0)
	var axis: Vector3 = s1 - s0
	var up := axis.normalized()
	var side: Vector3 = up.cross(Vector3(out_dir.x, 0.0, out_dir.y)).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	var fwd: Vector3 = side.cross(up).normalized()
	k.box("redsoffit", (s0 + s1) * 0.5, side * 0.35, up * (axis.length() * 0.5), fwd * 0.5)
	# collision: the two plates (thin) so players can't fall through standing on top
	k.col_faces.append_array(PackedVector3Array([A + th, L + th, Lm + th, A + th, Lm + th, P + th,
		A + th, P + th, Rm + th, A + th, Rm + th, R + th]))


## Entrance doors under the atrium (north face), lettering, statue on a pale block, moon-boot plaques.
static func _build_entrance(k: HK.Kit, c: Vector2, p_n: Vector2, fl: float, g_door: float) -> Dictionary:
	# north-face frame: a eastward along the face (corner at a = 0, atrium at a < 0), n outward (north)
	var dir: Vector2 = (c - p_n).normalized()
	var f := HK.Frame.new(Vector3(c.x, 0.0, c.y), Vector3(dir.x, 0.0, dir.y))
	if f.n.z > 0.0:
		f = HK.Frame.new(Vector3(c.x, 0.0, c.y), Vector3(-dir.x, 0.0, -dir.y))
	var sgn_a: float = 1.0 if f.u.dot(Vector3(dir.x, 0.0, dir.y)) > 0.0 else -1.0
	var A := func(a_west: float) -> float:
		return -a_west * sgn_a   # a measured westward from the corner -> frame a
	# doors: two pairs in a dark frame with a slim canopy
	var da: float = A.call(13.5)
	for s in [-1.0, 1.0]:
		var dc: float = da + s * 1.15
		k.fbox("frame", f, dc - 1.05, dc + 1.05, fl, fl + 2.9, 0.05, 0.18)
		for s2 in [-1.0, 1.0]:
			var l0: float = dc + (0.02 if s2 > 0.0 else -0.95)
			var l1: float = dc + (0.95 if s2 > 0.0 else -0.02)
			k.fbox("glass", f, l0, l1, fl + 0.12, fl + 2.7, 0.18, 0.2)
			k.fbox("mullion", f, (l0 + l1) * 0.5 - 0.25, (l0 + l1) * 0.5 + 0.25, fl + 1.0, fl + 1.05, 0.2, 0.26)
	k.fbox("frame", f, da - 2.6, da + 2.6, fl + 3.25, fl + 3.55, 0.0, 2.6)          # canopy
	k.fbox("frame", f, da - 2.6, da + 2.6, fl + 2.9, fl + 3.25, 0.0, 0.25)
	# landing / walk slab in front of the doors
	k.fbox("cast", f, da - 3.0, da + 3.0, g_door - 0.3, fl + 0.02, 0.0, 3.0)
	k.col_fbox(f, da - 3.0, da + 3.0, g_door - 0.3, fl + 0.02, 0.0, 3.0)

	# lettering on the brick west of the atrium
	var txt := "NEIL ARMSTRONG HALL OF ENGINEERING"
	var lw := 0.36
	var start: float = ATR_N + 3.0
	for i in txt.length():
		if txt[i] == " ":
			continue
		var la: float = A.call(start + lw * (float(i) + 0.5))
		k.fbox("mullion", f, la - 0.11, la + 0.11, fl + 2.8, fl + 3.22, 0.0, 0.04)

	# seated young-Armstrong bronze on a pale stone block, in front of the glass, left of the doors
	var sa: float = A.call(8.3)
	var sd := 3.4
	var gy: float = HK.Kit.ground_y(f.p(sa, 0.0, sd), g_door)
	var bh := 1.05
	k.fbox("pale", f, sa - 1.5, sa + 1.5, gy - 0.3, gy + bh, sd - 0.7, sd + 0.7)
	k.col_fbox(f, sa - 1.5, sa + 1.5, gy - 0.3, gy + bh, sd - 0.7, sd + 0.7)
	var top: float = gy + bh
	var fa: float = sa - 0.55 * sgn_a     # sits toward the corner end of the block
	var front: float = sd + 0.7
	# thighs (horizontal), shins (down the block face), shoes
	for s3 in [-1.0, 1.0]:
		var la2: float = fa + s3 * 0.13
		k.fbox("bronze", f, la2 - 0.09, la2 + 0.09, top, top + 0.17, front - 0.45, front + 0.06)
		k.fbox("bronze", f, la2 - 0.075, la2 + 0.075, top - 0.48, top + 0.02, front - 0.02, front + 0.13)
		k.fbox("bronze", f, la2 - 0.08, la2 + 0.08, top - 0.56, top - 0.46, front - 0.02, front + 0.27)
	# torso, shoulders, head, arms (hands resting on knees, one holding a book)
	var tb: Vector3 = f.p(fa, top + 0.12, front - 0.38)
	k.box("bronze", tb + Vector3.UP * 0.33, f.u * 0.2, Vector3.UP * 0.31, f.n * 0.12)
	k.box("bronze", tb + Vector3.UP * 0.62, f.u * 0.24, Vector3.UP * 0.06, f.n * 0.13)
	k.cyl("bronze", tb + Vector3.UP * 0.66, 0.05, 0.05, 0.09, 8)
	k.sphere("bronze", tb + Vector3.UP * 0.86, 0.115, 4, 10)
	for s4 in [-1.0, 1.0]:
		var sh: Vector3 = tb + Vector3.UP * 0.6 + f.u * (0.24 * s4)
		var kn: Vector3 = f.p(fa + s4 * 0.15, top + 0.22, front - 0.05)
		var mid: Vector3 = (sh + kn) * 0.5
		var ax: Vector3 = kn - sh
		var upv: Vector3 = ax.normalized()
		var sd2: Vector3 = upv.cross(f.n).normalized()
		if sd2.length() < 0.1:
			sd2 = f.u
		k.box("bronze", mid, sd2 * 0.055, upv * (ax.length() * 0.5), sd2.cross(upv).normalized() * 0.055)
	k.box("bronze", f.p(fa + 0.02, top + 0.27, front - 0.12), f.u * 0.16, Vector3.UP * 0.025, f.n * 0.11)   # book

	# moon-boot-print plaques leading north from the doors toward Stadium Ave
	for i in 9:
		var pd: float = 4.0 + 1.55 * float(i)
		var pa2: float = da + (0.35 if i % 2 == 0 else -0.35)
		var gy2: float = HK.Kit.ground_y(f.p(pa2, 0.0, pd), g_door)
		k.fbox("granite", f, pa2 - 0.4, pa2 + 0.4, gy2 - 0.1, gy2 + 0.04, pd - 0.4, pd + 0.4)
		k.fbox("bronze", f, pa2 - 0.12, pa2 + 0.12, gy2 + 0.04, gy2 + 0.055, pd - 0.3, pd + 0.06)   # sole
		k.fbox("bronze", f, pa2 - 0.11, pa2 + 0.11, gy2 + 0.04, gy2 + 0.055, pd + 0.12, pd + 0.3)   # heel

	return {"door": f.p(da, fl, 0.6), "facing": f.n, "statue": f.p(sa, top, sd)}
