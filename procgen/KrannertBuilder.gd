extends RefCounted
const _PackGuard := preload("res://procgen/CampusPackGuard.gd")
## Krannert Building, Krannert School of Management (way/117396623). Reference:
## .tools/purdue_ref/images/krannert_1.jpg: a 1960s seven-storey slab clad in cream precast/limestone panels,
## with tall narrow full-height window strips (about 14 bays on the long face), a dark brick, glazed,
## slightly recessed ground floor on columns, and a long light-grey louvred mechanical penthouse
## set back on the roof. The generic extruder raised the whole OSM outline (including the low rear wings
## toward Rawls Hall) to 28.5 m. This builder keeps the slab tall and the rear wings at two storeys.
## Contract: static build(bldg) -> Node3D at world origin with world-space children, own StaticBody3D
## (layer 1, mask 0), cached PackedScene + prewarm_async()/is_prewarm_done()/_wait_prewarm()/clear_build_cache().

const TERRAIN_PATH := "res://procgen/terrain/TerrainData.gd"
const SELF_PATH := "res://procgen/KrannertBuilder.gd"
const OSM_ID := "way/117396623"
const BASE_FALLBACK := -1.9

# tower slab (OSM outline, simplified)
const TX0 := 238.3
const TX1 := 298.3
const TZ0 := 382.3   # north face (State St side)
const TZ1 := 404.0
# east stair / service block
const EX1 := 303.5
const EZ0 := 384.6
const EZ1 := 401.7
# entrance vestibule on the north face
const VX0 := 259.6
const VX1 := 277.2
const VZ0 := 376.6

const GF := 4.6          # ground floor height (recessed)
const FH := 3.5          # upper storey height
const NFL := 6           # upper storeys
const TOP := 27.2        # parapet top
const REC := 1.0         # ground-floor recess
const SW := 1.2          # window strip width
const SD := 0.3          # strip recess depth
const H_LOW := 9.2
const PH := 3.4          # penthouse height

const C_PANEL := Color(0.80, 0.76, 0.68)
const C_PANEL_D := Color(0.70, 0.66, 0.59)
const C_JOINT := Color(0.62, 0.59, 0.53)
const C_COPING := Color(0.86, 0.83, 0.77)
const C_BRICK := Color(0.40, 0.28, 0.27)
const C_BRICK_D := Color(0.30, 0.21, 0.20)
const C_PLINTH := Color(0.46, 0.44, 0.41)
const C_GLASS := Color(0.26, 0.30, 0.35)
const C_MULL := Color(0.86, 0.86, 0.84)
const C_DARKM := Color(0.18, 0.18, 0.19)
const C_LOUVRE := Color(0.74, 0.75, 0.74)
const C_LOUVRE_D := Color(0.55, 0.56, 0.56)
const C_ROOF := Color(0.58, 0.57, 0.55)
const C_METAL := Color(0.62, 0.63, 0.64)

# low rear wings (OSM outline south of the slab)
const LOW_POLY := [
	Vector2(238.3, 404.0), Vector2(268.9, 404.3), Vector2(269.1, 421.1), Vector2(264.7, 421.1),
	Vector2(264.6, 410.0), Vector2(261.8, 410.0), Vector2(261.9, 422.7), Vector2(254.3, 422.8),
	Vector2(254.3, 424.3), Vector2(246.8, 424.4), Vector2(246.7, 423.0), Vector2(238.6, 423.0),
	Vector2(238.6, 420.4), Vector2(227.4, 420.5), Vector2(227.3, 408.1), Vector2(238.3, 408.0),
]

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
		v.append(a); v.append(d); v.append(b)
		n.append(nn); n.append(nn); n.append(nn)
		c.append(color); c.append(color); c.append(color)
		if collide:
			col.append(a); col.append(d); col.append(b)

	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, color: Color, hint: Vector3, collide := false) -> void:
		tri(a, b, cc, color, hint, collide)
		tri(a, cc, d, color, hint, collide)

	## Collision-only quad.
	func cq(a: Vector3, b: Vector3, cc: Vector3, d: Vector3) -> void:
		col.append(a); col.append(b); col.append(cc)
		col.append(a); col.append(cc); col.append(d)

	## Axis-aligned box (no bottom face).
	func box(lo: Vector3, hi: Vector3, color: Color, top: Color = Color(-1, 0, 0), collide := false) -> void:
		var tc := color if top.r < 0.0 else top
		quad(Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z), color, Vector3.FORWARD, collide)
		quad(Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z), color, Vector3.BACK, collide)
		quad(Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, hi.y, lo.z), color, Vector3.LEFT, collide)
		quad(Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, hi.y, lo.z), color, Vector3.RIGHT, collide)
		quad(Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z), tc, Vector3.UP, collide)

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


static func build(_bldg: Dictionary = {}) -> Node3D:
	_wait_prewarm()
	_mx.lock()
	var ps: PackedScene = _cache.get("main")
	_mx.unlock()
	if ps == null:
		ps = _pack(_build_krannert())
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
	_task = WorkerThreadPool.add_task(Callable(load(SELF_PATH), "_prewarm_job"), false, "Krannert prewarm")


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
	var ps := _pack(_build_krannert())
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


## Ground (min, max) sampled over an axis-aligned rect.
static func _ground_range(x0: float, x1: float, z0: float, z1: float) -> Vector2:
	if not _terrain_ok():
		return Vector2(BASE_FALLBACK, BASE_FALLBACK)
	var lo := INF
	var hi := -INF
	for i in 9:
		for j in 6:
			var h := float(_td.height_at(lerpf(x0, x1, float(i) / 8.0), lerpf(z0, z1, float(j) / 5.0)))
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return Vector2(lo, hi)


static func _jit(rng: RandomNumberGenerator, c: Color, amt: float) -> Color:
	var f := 1.0 + rng.randf_range(-amt, amt)
	return Color(c.r * f, c.g * f, c.b * f)


## One slab face. a->b along the face, n = outward normal. nb bays, a strip centred in each bay when `strips`.
static func _slab_face(mb: SB, mg: SB, a: Vector2, b: Vector2, n: Vector3, nb: int, strips: bool,
		B: float, g0: float, rng: RandomNumberGenerator) -> void:
	var L := a.distance_to(b)
	var d2 := (b - a) / L
	var dv := Vector3(d2.x, 0.0, d2.y)
	var A3 := Vector3(a.x, 0.0, a.y)
	var bay := L / float(nb)
	var y_a := B + GF
	var y_t := B + GF + FH * float(NFL)
	var y_s0 := y_a + 0.35
	var y_s1 := y_t - 0.4
	var P := func(u: float, y: float, off: float) -> Vector3:
		return A3 + dv * u + Vector3(0.0, y, 0.0) + n * off

	# --- ground floor: plinth skirt, recessed dark-brick glazed wall, columns, soffit
	mb.quad(P.call(REC, g0, -REC), P.call(L - REC, g0, -REC), P.call(L - REC, B + 0.45, -REC), P.call(REC, B + 0.45, -REC), C_PLINTH, n, true)
	mb.quad(P.call(REC, B + 0.45, -REC), P.call(L - REC, B + 0.45, -REC), P.call(L - REC, y_a, -REC), P.call(REC, y_a, -REC), C_BRICK, n, true)
	for k in nb:
		var uc := (float(k) + 0.5) * bay
		var hw := minf(bay * 0.34, 2.2)
		var w0 := maxf(uc - hw, REC + 0.4)
		var w1 := minf(uc + hw, L - REC - 0.4)
		if w1 - w0 > 0.6:
			mg.quad(P.call(w0, B + 0.6, -REC + 0.03), P.call(w1, B + 0.6, -REC + 0.03), P.call(w1, B + 3.7, -REC + 0.03), P.call(w0, B + 3.7, -REC + 0.03), C_GLASS, n)
			mb.quad(P.call(w0, B + 3.7, -REC + 0.04), P.call(w1, B + 3.7, -REC + 0.04), P.call(w1, B + 3.85, -REC + 0.04), P.call(w0, B + 3.85, -REC + 0.04), C_DARKM, n)
		# column under each bay line (corner column emitted by the face that starts there)
		var cc: Vector3 = P.call(float(k) * bay, 0.0, -0.36)
		if k == 0:
			cc = P.call(0.36, 0.0, -0.36)
		mb.box(Vector3(cc.x - 0.36, g0, cc.z - 0.36), Vector3(cc.x + 0.36, y_a, cc.z + 0.36), C_BRICK_D, Color(-1, 0, 0), true)
	mb.quad(P.call(0.0, y_a, 0.0), P.call(L, y_a, 0.0), P.call(L, y_a, -REC), P.call(0.0, y_a, -REC), C_PANEL_D, Vector3.DOWN)

	# --- upper facade: precast panels per storey, recessed full-height glazing strips, floor joints
	mb.cq(P.call(0.0, y_a, 0.0), P.call(L, y_a, 0.0), P.call(L, B + TOP, 0.0), P.call(0.0, B + TOP, 0.0))
	for k in nb:
		var u0 := float(k) * bay
		var u1 := u0 + bay
		var uc := (u0 + u1) * 0.5
		var s0 := uc - SW * 0.5
		var s1 := uc + SW * 0.5
		if not strips:
			s0 = uc
			s1 = uc
		for f in NFL:
			var y0 := y_a + float(f) * FH
			var y1 := y0 + FH
			var cp := _jit(rng, C_PANEL, 0.035)
			mb.quad(P.call(u0, y0, 0.0), P.call(s0, y0, 0.0), P.call(s0, y1, 0.0), P.call(u0, y1, 0.0), cp, n)
			cp = _jit(rng, C_PANEL, 0.035)
			mb.quad(P.call(s1, y0, 0.0), P.call(u1, y0, 0.0), P.call(u1, y1, 0.0), P.call(s1, y1, 0.0), cp, n)
		if not strips:
			continue
		# solid panel below / above the strip
		mb.quad(P.call(s0, y_a, 0.0), P.call(s1, y_a, 0.0), P.call(s1, y_s0, 0.0), P.call(s0, y_s0, 0.0), C_PANEL, n)
		mb.quad(P.call(s0, y_s1, 0.0), P.call(s1, y_s1, 0.0), P.call(s1, y_t, 0.0), P.call(s0, y_t, 0.0), C_PANEL, n)
		# glass + reveals + sill/head
		mg.quad(P.call(s0, y_s0, -SD), P.call(s1, y_s0, -SD), P.call(s1, y_s1, -SD), P.call(s0, y_s1, -SD), C_GLASS, n)
		mb.quad(P.call(s0, y_s0, 0.0), P.call(s0, y_s0, -SD), P.call(s0, y_s1, -SD), P.call(s0, y_s1, 0.0), C_PANEL_D, dv)
		mb.quad(P.call(s1, y_s0, 0.0), P.call(s1, y_s0, -SD), P.call(s1, y_s1, -SD), P.call(s1, y_s1, 0.0), C_PANEL_D, -dv)
		mb.quad(P.call(s0, y_s0, 0.0), P.call(s1, y_s0, 0.0), P.call(s1, y_s0, -SD), P.call(s0, y_s0, -SD), C_PANEL_D, Vector3.UP)
		mb.quad(P.call(s0, y_s1, 0.0), P.call(s1, y_s1, 0.0), P.call(s1, y_s1, -SD), P.call(s0, y_s1, -SD), C_PANEL_D, Vector3.DOWN)
		# white spandrel/mullion bar at every floor line + a transom near the top of each storey
		for f in range(0, NFL):
			var yb := y_a + float(f) * FH
			if f > 0:
				mb.quad(P.call(s0, yb - 0.09, -SD + 0.06), P.call(s1, yb - 0.09, -SD + 0.06), P.call(s1, yb + 0.09, -SD + 0.06), P.call(s0, yb + 0.09, -SD + 0.06), C_MULL, n)
			var yl2 := yb + 0.85
			if yl2 > y_s0 + 0.2 and yl2 < y_s1 - 0.2:
				mb.quad(P.call(s0, yl2 - 0.04, -SD + 0.06), P.call(s1, yl2 - 0.04, -SD + 0.06), P.call(s1, yl2 + 0.04, -SD + 0.06), P.call(s0, yl2 + 0.04, -SD + 0.06), C_MULL, n)
			var yt := yb + FH - 0.75
			if yt < y_s1 - 0.2:
				mb.quad(P.call(s0, yt - 0.04, -SD + 0.06), P.call(s1, yt - 0.04, -SD + 0.06), P.call(s1, yt + 0.04, -SD + 0.06), P.call(s0, yt + 0.04, -SD + 0.06), C_MULL, n)
	# horizontal panel joints at each floor line (on the piers)
	for f in range(1, NFL):
		var yj := y_a + float(f) * FH
		mb.quad(P.call(0.0, yj - 0.03, 0.01), P.call(L, yj - 0.03, 0.01), P.call(L, yj + 0.03, 0.01), P.call(0.0, yj + 0.03, 0.01), C_JOINT, n)
	# top band + projecting coping
	mb.quad(P.call(0.0, y_t, 0.0), P.call(L, y_t, 0.0), P.call(L, B + TOP - 0.3, 0.0), P.call(0.0, B + TOP - 0.3, 0.0), _jit(rng, C_PANEL, 0.02), n)
	mb.quad(P.call(-0.08, B + TOP - 0.3, 0.08), P.call(L + 0.08, B + TOP - 0.3, 0.08), P.call(L + 0.08, B + TOP, 0.08), P.call(-0.08, B + TOP, 0.08), C_COPING, n)
	mb.quad(P.call(-0.08, B + TOP - 0.3, 0.08), P.call(L + 0.08, B + TOP - 0.3, 0.08), P.call(L + 0.08, B + TOP - 0.3, 0.0), P.call(-0.08, B + TOP - 0.3, 0.0), C_PANEL_D, Vector3.DOWN)


## Plain storeyed precast face (stair block).
static func _plain_face(mb: SB, mg: SB, a: Vector2, b: Vector2, n: Vector3, B: float, g0: float, h: float,
		door: bool, rng: RandomNumberGenerator) -> void:
	var A3 := Vector3(a.x, 0.0, a.y)
	var B3 := Vector3(b.x, 0.0, b.y)
	var up := Vector3.UP
	mb.quad(A3 + up * g0, B3 + up * g0, B3 + up * (B + 0.45), A3 + up * (B + 0.45), C_PLINTH, n, true)
	mb.quad(A3 + up * (B + 0.45), B3 + up * (B + 0.45), B3 + up * (B + GF), A3 + up * (B + GF), C_BRICK, n, true)
	var y := B + GF
	while y < B + h - 0.01:
		var y1 := minf(y + FH, B + h)
		mb.quad(A3 + up * y, B3 + up * y, B3 + up * y1, A3 + up * y1, _jit(rng, C_PANEL, 0.03), n, true)
		y = y1
	mb.quad(A3 + n * 0.08 + up * (B + h), B3 + n * 0.08 + up * (B + h), B3 + n * 0.08 + up * (B + h + 0.3), A3 + n * 0.08 + up * (B + h + 0.3), C_COPING, n)
	if door:
		var m := (A3 + B3) * 0.5 + n * 0.03
		var s := (B3 - A3).normalized()
		mg.quad(m - s * 1.8 + up * B, m + s * 1.8 + up * B, m + s * 1.8 + up * (B + 3.2), m - s * 1.8 + up * (B + 3.2), C_GLASS, n)
		mb.quad(m - s * 2.2 + n * 0.02 + up * (B + 3.2), m + s * 2.2 + n * 0.02 + up * (B + 3.2), m + s * 2.2 + n * 0.02 + up * (B + 3.55), m - s * 2.2 + n * 0.02 + up * (B + 3.55), C_DARKM, n)


static func _build_krannert() -> Node3D:
	var root := Node3D.new()
	root.name = "Krannert"
	root.set_meta("osm_id", OSM_ID)
	root.set_meta("landmark_id", "krannert")
	var mb := SB.new()
	var mg := SB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 117396623
	var gr := _ground_range(TX0, TX1, TZ0, TZ1)
	var B := gr.y
	var g0 := minf(gr.x, _ground_range(227.0, 270.0, 404.0, 425.0).x) - 0.6

	# --- tower slab: north (State St) + south long faces with 14 strips, ends with 3 (east end hidden by the stair block)
	_slab_face(mb, mg, Vector2(TX0, TZ0), Vector2(TX1, TZ0), Vector3.FORWARD, 14, true, B, g0, rng)
	_slab_face(mb, mg, Vector2(TX1, TZ1), Vector2(TX0, TZ1), Vector3.BACK, 14, true, B, g0, rng)
	_slab_face(mb, mg, Vector2(TX0, TZ1), Vector2(TX0, TZ0), Vector3.LEFT, 3, true, B, g0, rng)
	_slab_face(mb, mg, Vector2(TX1, TZ0), Vector2(TX1, TZ1), Vector3.RIGHT, 3, false, B, g0, rng)
	# roof
	var yr := B + TOP - 0.3
	mb.quad(Vector3(TX0, yr, TZ0), Vector3(TX1, yr, TZ0), Vector3(TX1, yr, TZ1), Vector3(TX0, yr, TZ1), C_ROOF, Vector3.UP, true)

	# --- louvred mechanical penthouse, set back
	var px0 := TX0 + 3.0
	var px1 := TX1 - 3.0
	var pz0 := TZ0 + 2.6
	var pz1 := TZ1 - 2.6
	var py0 := yr
	var py1 := yr + PH
	mb.box(Vector3(px0, py0, pz0), Vector3(px1, py1, pz1), C_LOUVRE, C_ROOF, true)
	var faces := [
		[Vector3(px0, 0, pz0), Vector3(px1, 0, pz0), Vector3.FORWARD],
		[Vector3(px1, 0, pz1), Vector3(px0, 0, pz1), Vector3.BACK],
		[Vector3(px0, 0, pz1), Vector3(px0, 0, pz0), Vector3.LEFT],
		[Vector3(px1, 0, pz0), Vector3(px1, 0, pz1), Vector3.RIGHT],
	]
	for fc in faces:
		var a: Vector3 = fc[0]
		var b: Vector3 = fc[1]
		var nn: Vector3 = fc[2]
		var L := a.distance_to(b)
		var s := (b - a) / L
		var o := nn * 0.03
		var nl := int(L / 0.55)
		for i in range(1, nl):
			var p := a + s * (float(i) * L / float(nl)) + o
			mb.quad(p - s * 0.06 + Vector3(0, py0 + 0.15, 0), p + s * 0.06 + Vector3(0, py0 + 0.15, 0), p + s * 0.06 + Vector3(0, py1 - 0.2, 0), p - s * 0.06 + Vector3(0, py1 - 0.2, 0), C_LOUVRE_D, nn)
		# a few dark access panels / vents
		var nd := 4 if L > 30.0 else 1
		for i in nd:
			var t := (float(i) + 0.5) / float(nd)
			var p2 := a + s * (L * t) + o * 2.0
			mb.quad(p2 - s * 1.6 + Vector3(0, py0 + 0.5, 0), p2 + s * 1.6 + Vector3(0, py0 + 0.5, 0), p2 + s * 1.6 + Vector3(0, py1 - 0.5, 0), p2 - s * 1.6 + Vector3(0, py1 - 0.5, 0), C_DARKM, nn)
		# cap band
		mb.quad(a + o * 2.0 + Vector3(0, py1 - 0.2, 0), b + o * 2.0 + Vector3(0, py1 - 0.2, 0), b + o * 2.0 + Vector3(0, py1, 0), a + o * 2.0 + Vector3(0, py1, 0), C_MULL, nn)
	# rooftop units / exhaust stacks
	for i in 5:
		var cx := lerpf(px0 + 4.0, px1 - 4.0, float(i) / 4.0)
		mb.box(Vector3(cx - 0.9, py1, (pz0 + pz1) * 0.5 - 0.7), Vector3(cx + 0.9, py1 + 0.9, (pz0 + pz1) * 0.5 + 0.7), C_METAL)

	# --- east stair / service block (slightly lower than the slab)
	var eh := TOP - 2.4
	_plain_face(mb, mg, Vector2(TX1, EZ0), Vector2(EX1, EZ0), Vector3.FORWARD, B, g0, eh, false, rng)
	_plain_face(mb, mg, Vector2(EX1, EZ0), Vector2(EX1, EZ1), Vector3.RIGHT, B, g0, eh, true, rng)
	_plain_face(mb, mg, Vector2(EX1, EZ1), Vector2(TX1, EZ1), Vector3.BACK, B, g0, eh, false, rng)
	mb.quad(Vector3(TX1, B + eh, EZ0), Vector3(EX1, B + eh, EZ0), Vector3(EX1, B + eh, EZ1), Vector3(TX1, B + eh, EZ1), C_ROOF, Vector3.UP, true)
	mb.box(Vector3(EX1 - 0.05, B + eh, EZ0 - 0.05), Vector3(EX1 + 0.08, B + eh + 0.3, EZ1 + 0.05), C_COPING)

	# --- entrance vestibule on the State St face (glass box with fascia, under the slab overhang)
	var vz1 := TZ0 + REC
	var vy := B + 4.2
	mb.box(Vector3(VX0 - 0.6, vy, VZ0 - 0.6), Vector3(VX1 + 0.6, vy + 0.4, vz1), C_COPING, C_ROOF, true)
	mg.quad(Vector3(VX0, B, VZ0), Vector3(VX1, B, VZ0), Vector3(VX1, vy, VZ0), Vector3(VX0, vy, VZ0), C_GLASS, Vector3.FORWARD, true)
	mg.quad(Vector3(VX0, B, VZ0), Vector3(VX0, B, vz1), Vector3(VX0, vy, vz1), Vector3(VX0, vy, VZ0), C_GLASS, Vector3.LEFT, true)
	mg.quad(Vector3(VX1, B, VZ0), Vector3(VX1, B, vz1), Vector3(VX1, vy, vz1), Vector3(VX1, vy, VZ0), C_GLASS, Vector3.RIGHT, true)
	mb.quad(Vector3(VX0, g0, VZ0 - 0.02), Vector3(VX1, g0, VZ0 - 0.02), Vector3(VX1, B + 0.15, VZ0 - 0.02), Vector3(VX0, B + 0.15, VZ0 - 0.02), C_PLINTH, Vector3.FORWARD)
	var nm := int((VX1 - VX0) / 1.75)
	for i in range(0, nm + 1):
		var x := lerpf(VX0, VX1, float(i) / float(nm))
		mb.box(Vector3(x - 0.07, B, VZ0 - 0.08), Vector3(x + 0.07, vy, VZ0 + 0.02), C_DARKM)
	mb.box(Vector3(VX0, B + 2.9, VZ0 - 0.08), Vector3(VX1, B + 3.02, VZ0 + 0.02), C_DARKM)
	# decorative grille screens flanking the doors (photo: two diamond-pattern panels)
	for sx: float in [-3.2, 3.2]:
		var cx := (VX0 + VX1) * 0.5 + sx
		mb.box(Vector3(cx - 0.8, B + 0.2, VZ0 - 0.22), Vector3(cx + 0.8, B + 3.4, VZ0 - 0.1), C_MULL)
		for r in 6:
			var yy := B + 0.55 + float(r) * 0.5
			mb.quad(Vector3(cx - 0.65, yy, VZ0 - 0.23), Vector3(cx + 0.65, yy, VZ0 - 0.23), Vector3(cx + 0.65, yy + 0.22, VZ0 - 0.23), Vector3(cx - 0.65, yy + 0.22, VZ0 - 0.23), C_DARKM, Vector3.FORWARD)

	# --- low rear wings (2 storeys, dark brick, punched windows, limestone coping)
	var poly := PackedVector2Array(LOW_POLY)
	var yl := B + H_LOW
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		if a.y < 404.6 and b.y < 404.6 and a.x > 238.0 and b.x > 238.0:
			continue   # shared with the slab
		var L := a.distance_to(b)
		if L < 0.05:
			continue
		var d2 := (b - a) / L
		var n2 := Vector2(d2.y, -d2.x)
		if Geometry2D.is_point_in_polygon((a + b) * 0.5 + n2 * 0.1, poly):
			n2 = -n2
		var nn := Vector3(n2.x, 0.0, n2.y)
		var A3 := Vector3(a.x, 0.0, a.y)
		var B3 := Vector3(b.x, 0.0, b.y)
		var up := Vector3.UP
		mb.quad(A3 + up * g0, B3 + up * g0, B3 + up * (B + 0.45), A3 + up * (B + 0.45), C_PLINTH, nn, true)
		mb.quad(A3 + up * (B + 0.45), B3 + up * (B + 0.45), B3 + up * (yl - 0.8), A3 + up * (yl - 0.8), C_BRICK, nn, true)
		mb.quad(A3 + up * (yl - 0.8), B3 + up * (yl - 0.8), B3 + up * yl, A3 + up * yl, C_PANEL, nn, true)
		mb.quad(A3 + nn * 0.06 + up * (yl - 0.05), B3 + nn * 0.06 + up * (yl - 0.05), B3 + nn * 0.06 + up * (yl + 0.2), A3 + nn * 0.06 + up * (yl + 0.2), C_COPING, nn)
		var nw := int(L / 3.3)
		for w in nw:
			var t := (float(w) + 0.5) / float(nw)
			var p := A3.lerp(B3, t) + nn * 0.03
			var s3 := Vector3(d2.x, 0.0, d2.y)
			for st in 2:
				var y0 := B + 1.0 + float(st) * 4.1
				mg.quad(p - s3 * 0.8 + up * y0, p + s3 * 0.8 + up * y0, p + s3 * 0.8 + up * (y0 + 2.2), p - s3 * 0.8 + up * (y0 + 2.2), C_GLASS, nn)
				mb.quad(p - s3 * 0.9 + nn * 0.02 + up * (y0 - 0.15), p + s3 * 0.9 + nn * 0.02 + up * (y0 - 0.15), p + s3 * 0.9 + nn * 0.02 + up * y0, p - s3 * 0.9 + nn * 0.02 + up * y0, C_PANEL, nn)
	var idx := Geometry2D.triangulate_polygon(poly)
	for t in range(0, idx.size(), 3):
		var p0: Vector2 = poly[idx[t]]
		var p1: Vector2 = poly[idx[t + 1]]
		var p2: Vector2 = poly[idx[t + 2]]
		mb.tri(Vector3(p0.x, yl, p0.y), Vector3(p1.x, yl, p1.y), Vector3(p2.x, yl, p2.y), C_ROOF, Vector3.UP, true)
	for i in 3:
		var cx := lerpf(242.0, 262.0, float(i) / 2.0)
		mb.box(Vector3(cx - 1.0, yl, 413.0), Vector3(cx + 1.0, yl + 1.0, 415.0), C_METAL)

	var matte := StandardMaterial3D.new()
	matte.vertex_color_use_as_albedo = true
	matte.vertex_color_is_srgb = true
	matte.roughness = 0.88
	var glass := StandardMaterial3D.new()
	glass.vertex_color_use_as_albedo = true
	glass.vertex_color_is_srgb = true
	glass.metallic = 0.45
	glass.roughness = 0.08
	var mi := MeshInstance3D.new()
	mi.name = "KrannertMesh"
	mi.mesh = mb.commit(matte)
	root.add_child(mi)
	var mi2 := MeshInstance3D.new()
	mi2.name = "KrannertGlass"
	mi2.mesh = mg.commit(glass)
	root.add_child(mi2)

	var sb := StaticBody3D.new()
	sb.name = "KrannertCollision"
	sb.collision_layer = 0x01
	sb.collision_mask = 0x00
	var cf := PackedVector3Array()
	cf.append_array(mb.col)
	cf.append_array(mg.col)
	var tm := ConcavePolygonShape3D.new()
	tm.backface_collision = true
	tm.set_faces(cf)
	var cs := CollisionShape3D.new()
	cs.name = "Shell"
	cs.shape = tm
	sb.add_child(cs)
	root.add_child(sb)
	root.set_meta("tri_count", (mb.v.size() + mg.v.size()) / 3)
	root.set_meta("base_y", B)
	return root
