extends RefCounted
const _PackGuard := preload("res://procgen/CampusPackGuard.gd")
## Slayter Center of Performing Arts (way/283275010): the outdoor tripod-canopy stage at the foot of
## Slayter Hill. Reference: .tools/purdue_ref/images/slayter_1.jpg.
##   - raised stage deck on fieldstone walls with dark coping, fieldstone flank walls + centre steps
##   - arc of white tapered, slant-topped acoustic panels in front of an orange lattice screen
##   - flat trapezoidal canopy (dark fascia, light ribbed soffit) hung by cables from the apex of a
##     dark-bronze steel tripod (two splayed front legs + one rear leg) topped by a spire
##   - paved apron facing the hill, black railings, flagpole
## Contract: static build(bldg) -> Node3D at world origin with world-space children, own StaticBody3D
## (layer 1, mask 0), cached PackedScene + prewarm_async()/is_prewarm_done()/_wait_prewarm().

const TERRAIN_PATH := "res://procgen/terrain/TerrainData.gd"
const SELF_PATH := "res://procgen/SlayterBuilder.gd"
const OSM_ID := "way/283275010"

# Local frame: origin C, +w = F (stage faces the hill, SSW), +u = R.
const C := Vector2(-719.29, -508.93)
const F := Vector2(-0.5485, -0.8361)
const R := Vector2(0.8361, -0.5485)

const Y_DECK := 4.25        # stage deck top (DEM shows the stage plateau at ~3.9-4.0)
const Y_AP := 3.10          # apron (hill-side paving)
const Y_LOW := -0.9         # walls run below the lowest ground (hidden by terrain)
const Y_CAN := 12.25        # canopy soffit (deck + 8 m)
const CAN_T := 0.55         # canopy thickness (fascia)
const Y_APEX := 25.25

const C_STONE := Color(0.56, 0.51, 0.45)
const C_TRIM := Color(0.20, 0.20, 0.21)
const C_DECK := Color(0.40, 0.34, 0.28)
const C_PANEL := Color(0.94, 0.93, 0.90)
const C_GOLD := Color(0.86, 0.56, 0.17)
const C_GOLD_D := Color(0.55, 0.33, 0.10)
const C_FASCIA := Color(0.17, 0.16, 0.16)
const C_SOFFIT := Color(0.80, 0.78, 0.74)
const C_RIB := Color(0.66, 0.64, 0.60)
const C_CAN_TOP := Color(0.42, 0.42, 0.42)
const C_PAVE := Color(0.62, 0.61, 0.58)
const C_BRONZE := Color(0.17, 0.15, 0.13)
const C_BLACK := Color(0.06, 0.06, 0.06)
const C_CABLE := Color(0.30, 0.30, 0.31)
const C_POLE := Color(0.80, 0.80, 0.82)

static var _td: Variant = null
static var _td_ok: int = -1
static var _cache: Dictionary = {}
static var _mx: Mutex = Mutex.new()
static var _task: int = -1


class SB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var col := PackedVector3Array()

	func tri(a: Vector3, b: Vector3, d: Vector3, color: Color, hint: Vector3, collide := false) -> void:
		var nn := (b - a).cross(d - a)
		if nn.length_squared() < 1e-12:
			return
		nn = nn.normalized()
		if nn.dot(hint) < 0.0:
			var t := b
			b = d
			d = t
			nn = -nn
		# Godot front faces are clockwise: emit a, d, b for normal (b-a)x(d-a)
		v.append(a); v.append(d); v.append(b)
		n.append(nn); n.append(nn); n.append(nn)
		c.append(color); c.append(color); c.append(color)
		if collide:
			col.append(a); col.append(d); col.append(b)

	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, color: Color, hint: Vector3, collide := false) -> void:
		tri(a, b, cc, color, hint, collide)
		tri(a, cc, d, color, hint, collide)

	## Planar polygon (2D coords a,b in the frame o + U*a + V*b) extruded by thickness t along N.
	func slab(poly: PackedVector2Array, o: Vector3, U: Vector3, V: Vector3, N: Vector3, t0: float, t1: float,
			c_pos: Color, c_neg: Color, c_side: Color, collide := false, cap_neg := true) -> void:
		var idx := Geometry2D.triangulate_polygon(poly)
		var cen2 := Vector2.ZERO
		for p in poly:
			cen2 += p
		cen2 /= float(poly.size())
		for k in range(0, idx.size(), 3):
			var a2: Vector2 = poly[idx[k]]
			var b2: Vector2 = poly[idx[k + 1]]
			var d2: Vector2 = poly[idx[k + 2]]
			var a3 := o + U * a2.x + V * a2.y
			var b3 := o + U * b2.x + V * b2.y
			var d3 := o + U * d2.x + V * d2.y
			tri(a3 + N * t1, b3 + N * t1, d3 + N * t1, c_pos, N, collide)
			if cap_neg:
				tri(a3 + N * t0, b3 + N * t0, d3 + N * t0, c_neg, -N, collide)
		for i in poly.size():
			var p0: Vector2 = poly[i]
			var p1: Vector2 = poly[(i + 1) % poly.size()]
			var m := (p0 + p1) * 0.5 - cen2
			var hint := U * m.x + V * m.y
			var w0 := o + U * p0.x + V * p0.y
			var w1 := o + U * p1.x + V * p1.y
			quad(w0 + N * t0, w1 + N * t0, w1 + N * t1, w0 + N * t1, c_side, hint, collide)

	## Square-section (optionally tapered) member from a to b.
	func beam(a: Vector3, b: Vector3, wa: float, wb: float, color: Color, collide := false, caps := true) -> void:
		var d := b - a
		if d.length_squared() < 1e-8:
			return
		d = d.normalized()
		var s := d.cross(Vector3.UP)
		if s.length_squared() < 1e-6:
			s = d.cross(Vector3.RIGHT)
		s = s.normalized()
		var t := s.cross(d).normalized()
		var ca := [a + (s + t) * wa * 0.5, a + (s - t) * wa * 0.5, a + (-s - t) * wa * 0.5, a + (-s + t) * wa * 0.5]
		var cb := [b + (s + t) * wb * 0.5, b + (s - t) * wb * 0.5, b + (-s - t) * wb * 0.5, b + (-s + t) * wb * 0.5]
		var mid := (a + b) * 0.5
		for i in 4:
			var j := (i + 1) % 4
			var p0: Vector3 = ca[i]
			var p1: Vector3 = ca[j]
			var p2: Vector3 = cb[j]
			var p3: Vector3 = cb[i]
			quad(p0, p1, p2, p3, color, (p0 + p1 + p2 + p3) * 0.25 - mid, collide)
		if caps:
			quad(ca[0], ca[1], ca[2], ca[3], color, -d, collide)
			quad(cb[0], cb[1], cb[2], cb[3], color, d, collide)

	func cyl(base: Vector3, r0: float, r1: float, h: float, segs: int, color: Color, cap := true) -> void:
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var e0 := Vector3(cos(a0), 0, sin(a0))
			var e1 := Vector3(cos(a1), 0, sin(a1))
			quad(base + e0 * r0, base + e1 * r0, base + e1 * r1 + Vector3(0, h, 0), base + e0 * r1 + Vector3(0, h, 0),
				color, (e0 + e1) * 0.5)
			if cap:
				tri(base + Vector3(0, h, 0), base + e0 * r1 + Vector3(0, h, 0), base + e1 * r1 + Vector3(0, h, 0), color, Vector3.UP)

	func commit(mat: Material) -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		var m := ArrayMesh.new()
		if v.size() > 0:
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			m.surface_set_material(0, mat)
		return m


# ------------------------------------------------------------------------------------------------
# Public API + cache
# ------------------------------------------------------------------------------------------------

static func build(_bldg: Dictionary = {}) -> Node3D:
	_wait_prewarm()
	_mx.lock()
	var ps: PackedScene = _cache.get("main")
	_mx.unlock()
	if ps == null:
		ps = _pack(_build_stage())
		_mx.lock()
		_cache["main"] = ps
		_mx.unlock()
	return ps.instantiate() as Node3D


## Exit hygiene: drops cached PackedScenes before script teardown (called by CampusLandmarkRegistry.clear_cache).
static func clear_build_cache() -> void:
	_wait_prewarm()
	_mx.lock()
	_cache.clear()
	_mx.unlock()
	_td = null
	_td_ok = -1


static func prewarm_async() -> void:
	if _task >= 0:
		return
	_terrain_ok()
	_task = WorkerThreadPool.add_task(Callable(load(SELF_PATH), "_prewarm_job"), false, "Slayter prewarm")


static func is_prewarm_done() -> bool:
	return _task < 0 or WorkerThreadPool.is_task_completed(_task)


static func _wait_prewarm() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _prewarm_job() -> void:
	_mx.lock()
	var has := _cache.has("main")
	_mx.unlock()
	if has:
		return
	var ps := _pack(_build_stage())
	_mx.lock()
	if not _cache.has("main"):
		_cache["main"] = ps
	_mx.unlock()


static func _pack(root: Node3D) -> PackedScene:
	_own(root, root)
	var ps: PackedScene = _PackGuard.pack(root)  # serialised: ClassDB default-value cache is not thread-safe
	root.free()
	return ps


static func _own(nd: Node, owner_node: Node) -> void:
	for ch in nd.get_children():
		ch.owner = owner_node
		_own(ch, owner_node)


static func _terrain_ok() -> bool:
	if _td_ok == -1:
		_td_ok = 0
		if ResourceLoader.exists(TERRAIN_PATH):
			_td = load(TERRAIN_PATH)
			if _td != null and bool(_td.ensure_loaded()):
				_td_ok = 1
	return _td_ok == 1


static func _ground(p: Vector3, fallback: float) -> float:
	if _terrain_ok():
		return float(_td.height_at(p.x, p.z))
	return fallback


## Local (u, y, w) -> world.
static func L(u: float, y: float, w: float) -> Vector3:
	return Vector3(C.x + R.x * u + F.x * w, y, C.y + R.y * u + F.y * w)


static func _ru() -> Vector3:
	return Vector3(R.x, 0, R.y)


static func _fw() -> Vector3:
	return Vector3(F.x, 0, F.y)


# ------------------------------------------------------------------------------------------------
# Geometry
# ------------------------------------------------------------------------------------------------

## Fieldstone wall along local segment (u0,w0)->(u1,w1), mottled per course/stone.
static func _stone_wall(mb: SB, u0: float, w0: float, u1: float, w1: float, y0: float, y1: float,
		out_hint: Vector3, rng: RandomNumberGenerator) -> void:
	var a := L(u0, 0, w0)
	var b := L(u1, 0, w1)
	var length := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	var cols := maxi(1, int(ceil(length / 0.95)))
	var rows := maxi(1, int(ceil((y1 - y0) / 0.55)))
	for r in rows:
		var ya := lerpf(y0, y1, float(r) / float(rows))
		var yb := lerpf(y0, y1, float(r + 1) / float(rows))
		var off := 0.5 if r % 2 == 1 else 0.0
		var edges: Array[float] = [0.0]
		var k := off
		while k < float(cols):
			if k > 0.0:
				edges.append(k / float(cols))
			k += 1.0
		edges.append(1.0)
		for e in edges.size() - 1:
			var p0 := a.lerp(b, edges[e])
			var p1 := a.lerp(b, edges[e + 1])
			var j := rng.randf_range(-0.09, 0.09)
			var warm := rng.randf_range(-0.04, 0.05)
			var colr := Color(clampf(C_STONE.r + j + warm, 0, 1), clampf(C_STONE.g + j, 0, 1), clampf(C_STONE.b + j - warm, 0, 1))
			mb.quad(Vector3(p0.x, ya, p0.z), Vector3(p1.x, ya, p1.z), Vector3(p1.x, yb, p1.z), Vector3(p0.x, yb, p0.z),
				colr, out_hint, true)


## Closed stone-walled block with dark coping and a top surface.
static func _stone_block(mb: SB, poly_uw: PackedVector2Array, y_top: float, top_col: Color, rng: RandomNumberGenerator, cope := 0.28) -> void:
	var cen := Vector2.ZERO
	for p in poly_uw:
		cen += p
	cen /= float(poly_uw.size())
	for i in poly_uw.size():
		var p0: Vector2 = poly_uw[i]
		var p1: Vector2 = poly_uw[(i + 1) % poly_uw.size()]
		var m := (p0 + p1) * 0.5 - cen
		var hint := _ru() * m.x + _fw() * m.y
		_stone_wall(mb, p0.x, p0.y, p1.x, p1.y, Y_LOW, y_top - cope, hint, rng)
	# coping band (slightly proud) + top surface
	mb.slab(poly_uw, Vector3(C.x, 0, C.y), _ru(), _fw(), Vector3.UP, y_top - cope, y_top, top_col, C_TRIM, C_TRIM, true, false)


static func _build_stage() -> Node3D:
	var root := Node3D.new()
	root.name = "SlayterCenter"
	root.set_meta("osm_id", OSM_ID)
	root.set_meta("landmark_id", "slayter_center")
	var mb := SB.new()     # matte
	var mt := SB.new()     # metal (tripod, cables, railings)
	var rng := RandomNumberGenerator.new()
	rng.seed = 283275010
	var O := Vector3(C.x, 0, C.y)
	var U := _ru()
	var W := _fw()

	# --- stage deck on fieldstone
	var deck := PackedVector2Array([Vector2(-20, 12), Vector2(20, 12), Vector2(15, -16), Vector2(-15, -16)])
	_stone_block(mb, deck, Y_DECK, C_DECK, rng, 0.55)
	# deck boards (subtle stripes)
	for i in range(-14, 15, 2):
		var u := float(i)
		var hw := lerpf(15.0, 20.0, 0.5)
		if absf(u) > hw:
			continue
		mb.quad(L(u - 0.45, Y_DECK + 0.004, 11.6), L(u + 0.45, Y_DECK + 0.004, 11.6),
			L(u + 0.45, Y_DECK + 0.004, -12.0), L(u - 0.45, Y_DECK + 0.004, -12.0), C_DECK.darkened(0.12), Vector3.UP)

	# --- flank walls (fieldstone planters) either side of the centre steps
	for s in [-1.0, 1.0]:
		var sg: float = s
		var fl := PackedVector2Array([Vector2(8.0 * sg, 12), Vector2(21.0 * sg, 12), Vector2(21.0 * sg, 17.5), Vector2(8.0 * sg, 17.5)])
		if sg < 0.0:
			fl.reverse()
		_stone_block(mb, fl, Y_DECK - 0.25, Color(0.30, 0.42, 0.20), rng)   # planted tops

	# --- centre steps deck -> apron
	var nst := 6
	var rise := (Y_DECK - Y_AP) / float(nst)
	for k in nst:
		var w0 := 12.0 + float(k) * 0.6
		var y_t := Y_DECK - float(k + 1) * rise
		var st := PackedVector2Array([Vector2(-8, w0), Vector2(8, w0), Vector2(8, w0 + 0.6), Vector2(-8, w0 + 0.6)])
		mb.slab(st, O, U, W, Vector3.UP, Y_LOW, y_t - rise * 0.0, C_PAVE.darkened(0.05 * float(k % 2)), C_PAVE, C_PAVE.darkened(0.15), true, false)

	# --- apron (paved) toward the hill
	var ap := PackedVector2Array([Vector2(-21, 15.6), Vector2(21, 15.6), Vector2(24, 23), Vector2(-24, 23)])
	mb.slab(ap, O, U, W, Vector3.UP, 1.4, Y_AP, C_PAVE, C_PAVE, C_PAVE.darkened(0.2), true, false)
	for i in range(-22, 23, 3):   # paving joints
		mb.quad(L(float(i) - 0.05, Y_AP + 0.004, 17.7), L(float(i) + 0.05, Y_AP + 0.004, 17.7),
			L(float(i) * 1.1 + 0.05, Y_AP + 0.004, 23.0), L(float(i) * 1.1 - 0.05, Y_AP + 0.004, 23.0), C_PAVE.darkened(0.18), Vector3.UP)

	# --- decorative orange/bronze lattice screen behind the panels (arc, segmented)
	var y_sc := Y_DECK + 3.7
	var nseg_sc := 9
	for sgi in nseg_sc:
		var th0 := deg_to_rad(lerpf(-58.0, 58.0, float(sgi) / float(nseg_sc)))
		var th1 := deg_to_rad(lerpf(-58.0, 58.0, float(sgi + 1) / float(nseg_sc)))
		var a := L(13.6 * sin(th0), Y_DECK, 2.0 - 13.6 * cos(th0))
		var b := L(13.6 * sin(th1), Y_DECK, 2.0 - 13.6 * cos(th1))
		var inward := (L(0, Y_DECK, 2.0) - (a + b) * 0.5)
		inward.y = 0.0
		inward = inward.normalized()
		# backing plate (dark bronze) + checker lattice of orange cells on the stage side
		mb.quad(a - inward * 0.08, b - inward * 0.08, b - inward * 0.08 + Vector3(0, y_sc - Y_DECK, 0), a - inward * 0.08 + Vector3(0, y_sc - Y_DECK, 0), C_GOLD_D.darkened(0.3), -inward, true)
		var ncol := 6
		var nrow := 8
		for ci in ncol:
			for ri in nrow:
				if (ci + ri) % 2 == 1:
					continue
				var p0 := a.lerp(b, float(ci) / float(ncol)) + Vector3(0, (y_sc - Y_DECK) * float(ri) / float(nrow), 0)
				var p1 := a.lerp(b, float(ci + 1) / float(ncol)) + Vector3(0, (y_sc - Y_DECK) * float(ri) / float(nrow), 0)
				var hh := Vector3(0, (y_sc - Y_DECK) / float(nrow), 0)
				var gc := C_GOLD.lerp(C_GOLD_D, rng.randf() * 0.5)
				mb.quad(p0 + inward * 0.02, p1 + inward * 0.02, p1 + inward * 0.02 + hh, p0 + inward * 0.02 + hh, gc, inward)
		mb.quad(a, b, b + Vector3(0, y_sc - Y_DECK, 0), a + Vector3(0, y_sc - Y_DECK, 0), C_GOLD_D, inward, false)
		mb.beam(a + Vector3(0, y_sc - Y_DECK + 0.08, 0), b + Vector3(0, y_sc - Y_DECK + 0.08, 0), 0.18, 0.18, C_TRIM)

	# --- white tapered acoustic panels on an arc around the back of the stage, slanted tops
	var npan := 16
	for i in npan:
		var th := deg_to_rad(lerpf(-72.0, 72.0, float(i) / float(npan - 1)))
		var base := L(12.0 * sin(th), Y_DECK, 2.0 - 12.0 * cos(th))
		var to_c := L(0, Y_DECK, 2.0) - base
		to_c.y = 0.0
		var Ni := to_c.normalized().rotated(Vector3.UP, rng.randf_range(-0.22, 0.22))
		var Ui := Vector3.UP.cross(Ni).normalized()
		var h_l := rng.randf_range(4.4, 5.6) + 0.5 * absf(sin(th))
		var h_r := h_l + rng.randf_range(-0.9, 0.9)
		var bw := rng.randf_range(0.62, 0.75)
		var tw := bw * rng.randf_range(0.55, 0.7)
		var tp := PackedVector2Array([Vector2(-bw, 0), Vector2(bw, 0), Vector2(tw, h_r), Vector2(-tw, h_l)])
		mb.slab(tp, base, Ui, Vector3.UP, Ni, -0.2, 0.2, C_PANEL, C_PANEL.darkened(0.08), C_PANEL.darkened(0.04), true)

	# --- canopy: trapezoid plate, thin dark fascia, light coffered soffit
	var can := PackedVector2Array([Vector2(-12.5, 9.5), Vector2(12.5, 9.5), Vector2(9, -4), Vector2(-9, -4)])
	mb.slab(can, O, U, W, Vector3.UP, Y_CAN, Y_CAN + CAN_T, C_CAN_TOP, C_SOFFIT, C_FASCIA, false)
	for i in range(-10, 11, 2):
		var u := float(i)
		mb.beam(L(u, Y_CAN - 0.1, 9.2), L(u * (9.0 / 12.5), Y_CAN - 0.1, -3.7), 0.15, 0.15, C_RIB, false, false)
	for j in range(0, 5):
		var w := lerpf(-3.4, 8.9, float(j) / 4.0)
		var hw := lerpf(9.0, 12.5, (w + 4.0) / 13.5) - 0.3
		mb.beam(L(-hw, Y_CAN - 0.1, w), L(hw, Y_CAN - 0.1, w), 0.15, 0.15, C_RIB, false, false)

	# --- tripod (slender, dark bronze): two splayed front legs + one rear leg, hub + spire
	var apex := L(0, Y_APEX, -5.0)
	var feet := [L(-21.5, 0, 10.5), L(21.5, 0, 10.5), L(0, 0, -27)]
	for fi in feet.size():
		var ft: Vector3 = feet[fi]
		ft.y = _ground(ft, 2.0) - 0.4
		mt.beam(ft, apex, 1.0, 0.55, C_BRONZE, true)
		mb.cyl(Vector3(ft.x, ft.y - 0.5, ft.z), 1.0, 0.85, 1.1, 10, Color(0.6, 0.59, 0.56))
	mt.cyl(apex - Vector3(0, 0.9, 0), 0.65, 0.55, 1.6, 10, C_BRONZE)
	mt.cyl(apex + Vector3(0, 0.7, 0), 0.6, 0.2, 0.4, 10, C_BRONZE)
	mt.cyl(apex + Vector3(0, 1.1, 0), 0.16, 0.03, 5.5, 8, C_BRONZE)
	# dense suspension cables apex -> canopy perimeter
	var anchors: Array[Vector2] = []
	for i in 13:
		anchors.append(Vector2(lerpf(-11.8, 11.8, float(i) / 12.0), 9.1))
	for i in 5:
		var t := (float(i) + 1.0) / 6.0
		anchors.append(Vector2(lerpf(-12.0, -8.6, t), lerpf(9.1, -3.6, t)))
		anchors.append(Vector2(lerpf(12.0, 8.6, t), lerpf(9.1, -3.6, t)))
	for i in 7:
		anchors.append(Vector2(lerpf(-8.2, 8.2, float(i) / 6.0), -3.6))
	var top := Y_CAN + CAN_T
	for an in anchors:
		var p := L(an.x, top, an.y)
		mt.beam(apex - Vector3(0, 1.6, 0), p, 0.045, 0.045, C_CABLE, false, false)

	# --- black railings along the deck sides and around the flank walls
	var rails: Array = [
		[Vector2(-20, 12), Vector2(-15, -16), Y_DECK],
		[Vector2(20, 12), Vector2(15, -16), Y_DECK],
		[Vector2(-21, 17.5), Vector2(-8, 17.5), Y_DECK - 0.25],
		[Vector2(8, 17.5), Vector2(21, 17.5), Y_DECK - 0.25],
	]
	for rl in rails:
		var a2: Vector2 = rl[0]
		var b2: Vector2 = rl[1]
		var yb: float = rl[2]
		var len2 := a2.distance_to(b2)
		var np := maxi(2, int(len2 / 2.0) + 1)
		for k in np:
			var q := a2.lerp(b2, float(k) / float(np - 1))
			mt.beam(L(q.x, yb, q.y), L(q.x, yb + 1.05, q.y), 0.06, 0.06, C_BLACK, false, false)
		mt.beam(L(a2.x, yb + 1.05, a2.y), L(b2.x, yb + 1.05, b2.y), 0.07, 0.07, C_BLACK, true)
		mt.beam(L(a2.x, yb + 0.55, a2.y), L(b2.x, yb + 0.55, b2.y), 0.04, 0.04, C_BLACK, false)

	# --- flagpole beside the apron
	var fp := L(25.5, 0, 19.5)
	fp.y = _ground(fp, 2.8) - 0.2
	mt.cyl(fp, 0.12, 0.06, 12.5, 8, C_POLE)
	mb.slab(PackedVector2Array([Vector2(0, 0), Vector2(2.4, 0), Vector2(2.4, 1.4), Vector2(0, 1.4)]),
		fp + Vector3(0, 10.9, 0), U, Vector3.UP, W, -0.01, 0.01, Color(0.75, 0.62, 0.32), Color(0.75, 0.62, 0.32), Color(0.1, 0.1, 0.1))

	# --- meshes
	var matte := StandardMaterial3D.new()
	matte.vertex_color_use_as_albedo = true
	matte.vertex_color_is_srgb = true
	matte.roughness = 0.85
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true
	metal.metallic = 0.55
	metal.roughness = 0.45
	metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "SlayterMesh"
	mi.mesh = mb.commit(matte)
	root.add_child(mi)
	var mi2 := MeshInstance3D.new()
	mi2.name = "SlayterSteel"
	mi2.mesh = mt.commit(metal)
	root.add_child(mi2)

	var sb := StaticBody3D.new()
	sb.name = "SlayterCollision"
	sb.collision_layer = 0x01
	sb.collision_mask = 0x00
	var faces := PackedVector3Array()
	faces.append_array(mb.col)
	faces.append_array(mt.col)
	var tm := ConcavePolygonShape3D.new()
	tm.backface_collision = true
	tm.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.name = "Shell"
	cs.shape = tm
	sb.add_child(cs)
	root.add_child(sb)
	root.set_meta("tri_count", (mb.v.size() + mt.v.size()) / 3)
	root.set_meta("collision_tris", faces.size() / 3)
	root.set_meta("base_y", Y_DECK)
	return root
