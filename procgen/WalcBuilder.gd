class_name WalcBuilder
extends RefCounted
const _PackGuard := preload("res://procgen/CampusPackGuard.gd")
## WalcBuilder — Wilmeth Active Learning Center (WALC, 2017). landmarks-c, MAP contract (PLAN.md §5).
##
## static func build(bldg: Dictionary = {}) -> Node3D
##   Returns a Node3D at the world origin whose children are in WORLD coordinates (Bell Tower frame, +X east, +Z south).
##   Fitted to the real OSM footprint way/508846031 (x 41.3..100.9, z -56.2..32.0).
##   Massing: 4 storeys (ground 5.0 m + 3 x 4.4 m = 18.2 m, parapet/cornice to 19.0 m). OSM tags say 3 levels /
##   12.4 m, but the real building is 4 storeys above grade (170k gsf, BSA LifeStructures); the 4-storey height is used.
##   Exterior: red brick with a limestone base / water table and limestone string courses; tall narrow windows;
##   copper-toned blackened-metal cornice; a large curved full-height glass curtain wall at the SW corner (facing the
##   Bell Tower plaza) and a full-height glass atrium entrance facade on the west; glazed atrium skylight on the roof;
##   green-roof planters; "WALC" sign on the steel canopy over the main west entrance.
##   Flagship walkable building: the four OSM flagship portals (OsmCampusLoader.get_flagship_portals("WALC")) are left
##   as clear 3.2 m x 3.6 m openings (no mesh, no collision) and the ground floor is hollow so the InteriorStreamer3D
##   interior (InteriorWALC) can be aligned at the chosen west portal (45.32, base, 2.84), normal -X.
##   Shares the landmark material atlas shader res://shaders/landmark_rossade.gdshader (COLOR.a = material id / 15).

const TERRAIN_PATH := "res://procgen/terrain/TerrainData.gd"
const SHADER_PATH := "res://shaders/landmark_rossade.gdshader"
const OSM_ID := "way/508846031"

# way/508846031 outer ring (world xz). The SW corner (46.3,27.7)->(50,32)->(60.1,31.4)->(63.6,27.8) is the curved
# glass wall; it is regenerated as a cubic Bezier through those control points.
const RING: Array[float] = [
	41.3, -56.2, 41.4, -33.5, 44.1, -33.5, 44.0, -27.2, 45.5, -27.2, 45.5, -25.7, 45.3, 2.8, 45.3, 4.9, 41.7, 4.9,
	42.9, 26.9, 44.6, 27.4, 46.3, 27.7, 50.0, 32.0, 60.1, 31.4, 63.6, 27.8, 100.7, 27.3, 100.9, 20.9, 100.9, 4.8,
	99.6, 4.8, 99.6, 2.5, 100.2, 2.5, 100.2, 0.5, 96.0, 0.5, 96.1, -22.2, 99.9, -22.2, 99.9, -25.7, 100.1, -56.1,
]
const CURVE_FIRST := 11   # ring vertex index of (46.3, 27.7)
const CURVE_SEGS := 16

# Flagship portals (OsmCampusLoader.get_flagship_portals("WALC")): xz + outward normal x.
const PORTALS: Array[Vector3] = [
	Vector3(45.32, -1.0, 2.84), Vector3(45.48, -1.0, -25.59), Vector3(99.94, 1.0, -25.75), Vector3(100.90, 1.0, 19.22),
]
const OPEN_W := 3.2
const OPEN_H := 3.6

const BASE_FALLBACK := -0.2
const H_GROUND := 5.0
const H_FLOOR := 4.4
const N_UPPER := 3
const PARAPET := 0.8

const M_BRICK := 0
const M_LIME := 1
const M_CONC := 2
const M_GLASS := 3
const M_METAL := 4
const M_PAINT := 5
const M_STEEL := 9
const M_PAVE := 10
const M_WIN := 11
const M_SIGN := 13

const C_BRICK := Color(0.56, 0.27, 0.20)
const C_LIME := Color(0.86, 0.83, 0.75)
const C_CORNICE := Color(0.46, 0.33, 0.26)
const C_ROOF := Color(0.52, 0.52, 0.51)
const C_GREEN := Color(0.30, 0.42, 0.20)
const C_STEEL := Color(0.16, 0.17, 0.19)
const C_GLASS := Color(0.92, 0.98, 1.04)
const C_LINING := Color(0.78, 0.76, 0.72)

static var _td: Variant = null
static var _td_ok: int = -1
static var _cached: Array = []   # [base_y, PackedScene] of the last build (perf cache)
static var _mx: Mutex = Mutex.new()
static var _task: int = -1
const MAX_SHIFT := 1.0           # reuse the cached build when the requested base differs by <= this (m)


class MB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var col := PackedVector3Array()

	static func mc(rgb: Color, id: int) -> Color:
		return Color(rgb.r, rgb.g, rgb.b, float(id) / 15.0)

	func tri(a: Vector3, b: Vector3, d: Vector3, color: Color, hint: Vector3,
			ua := Vector2.ZERO, ub := Vector2.ZERO, ud := Vector2.ZERO, collide := false) -> void:
		var nn := (b - a).cross(d - a)
		if nn.length_squared() < 1e-12:
			return
		nn = nn.normalized()
		if nn.dot(hint) < 0.0:
			var t := b
			b = d
			d = t
			var tu := ub
			ub = ud
			ud = tu
			nn = -nn
		v.append(a); v.append(d); v.append(b)
		n.append(nn); n.append(nn); n.append(nn)
		c.append(color); c.append(color); c.append(color)
		uv.append(ua); uv.append(ud); uv.append(ub)
		if collide:
			col.append(a); col.append(d); col.append(b)

	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, color: Color, hint: Vector3,
			ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, ud := Vector2.ZERO, collide := false) -> void:
		tri(a, b, cc, color, hint, ua, ub, uc, collide)
		tri(a, cc, d, color, hint, ua, uc, ud, collide)

	func obox(cen: Vector2, ax: Vector2, hx: float, hz: float, y0: float, y1: float, color: Color,
			collide := false, bottom := false) -> void:
		var az := Vector2(-ax.y, ax.x)
		var p := [cen - ax * hx - az * hz, cen + ax * hx - az * hz, cen + ax * hx + az * hz, cen - ax * hx + az * hz]
		for i in 4:
			var a2: Vector2 = p[i]
			var b2: Vector2 = p[(i + 1) % 4]
			var mid := (a2 + b2) * 0.5 - cen
			var L := a2.distance_to(b2)
			quad(Vector3(a2.x, y0, a2.y), Vector3(b2.x, y0, b2.y), Vector3(b2.x, y1, b2.y), Vector3(a2.x, y1, a2.y),
				color, Vector3(mid.x, 0.0, mid.y), Vector2(0, 0), Vector2(L, 0), Vector2(L, y1 - y0), Vector2(0, y1 - y0), collide)
		var q0: Vector2 = p[0]
		var q1: Vector2 = p[1]
		var q2: Vector2 = p[2]
		var q3: Vector2 = p[3]
		quad(Vector3(q0.x, y1, q0.y), Vector3(q1.x, y1, q1.y), Vector3(q2.x, y1, q2.y), Vector3(q3.x, y1, q3.y),
			color, Vector3.UP, Vector2(0, 0), Vector2(hx * 2.0, 0), Vector2(hx * 2.0, hz * 2.0), Vector2(0, hz * 2.0), collide)
		if bottom:
			quad(Vector3(q0.x, y0, q0.y), Vector3(q1.x, y0, q1.y), Vector3(q2.x, y0, q2.y), Vector3(q3.x, y0, q3.y),
				color, Vector3.DOWN, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, collide)

	func flat(poly: PackedVector2Array, y: float, color: Color, up: bool, collide := false) -> void:
		var idx := Geometry2D.triangulate_polygon(poly)
		for t in range(0, idx.size(), 3):
			var a3: Vector2 = poly[idx[t]]
			var b3: Vector2 = poly[idx[t + 1]]
			var c3: Vector2 = poly[idx[t + 2]]
			tri(Vector3(a3.x, y, a3.y), Vector3(b3.x, y, b3.y), Vector3(c3.x, y, c3.y), color,
				Vector3.UP if up else Vector3.DOWN, a3, b3, c3, collide)

	func commit(mat: Material) -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		var m := ArrayMesh.new()
		if v.size() > 0:
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			m.surface_set_material(0, mat)
		return m


# ------------------------------------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------------------------------------

static func build(bldg: Dictionary = {}) -> Node3D:
	_wait_prewarm()
	var b := _base_y(bldg)
	_mx.lock()
	var ent: Array = _cached
	_mx.unlock()
	if ent.is_empty() or absf(b - float(ent[0])) > MAX_SHIFT:
		ent = [b, _pack(_build_walc(b))]
		_mx.lock()
		_cached = ent
		_mx.unlock()
	var root := (ent[1] as PackedScene).instantiate() as Node3D
	var dy := b - float(ent[0])
	if absf(dy) > 0.0005:
		# cached at a slightly different base height: shift the (world-space) children + height metas
		for c in root.get_children():
			(c as Node3D).position.y += dy
		for k in ["base_y", "roof_y", "floor_y"]:
			root.set_meta(k, float(root.get_meta(k)) + dy)
		root.set_meta("portal_west", (root.get_meta("portal_west") as Vector3) + Vector3(0.0, dy, 0.0))
	return root


## Legacy entry point (old API); the building is always placed at its real world location.
static func build_walc(_world_pos: Vector3 = Vector3.ZERO) -> Node3D:
	return build({})


## Legacy hook called by AssetRegistry: drops the cached build.
## Exit hygiene: drops cached PackedScenes before script teardown (called by CampusLandmarkRegistry.clear_cache).
static func clear_build_cache() -> void:
	clear_mesh_cache()
	_td = null
	_td_ok = -1


static func clear_mesh_cache() -> void:
	_wait_prewarm()
	_mx.lock()
	_cached = []
	_mx.unlock()


## Perf: builds the mesh/collision once on a WorkerThreadPool thread so the first in-world mount only
## instantiates a cached PackedScene. Call once at world load (main thread); safe to call repeatedly.
static func prewarm_async() -> void:
	if _task >= 0:
		return
	_terrain_ok()   # load TerrainData on the calling thread; the job only reads it
	_task = WorkerThreadPool.add_task(Callable(WalcBuilder, "_prewarm_job"), false, "WALC prewarm")


static func is_prewarm_done() -> bool:
	return _task < 0 or WorkerThreadPool.is_task_completed(_task)


static func _wait_prewarm() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _prewarm_job() -> void:
	_mx.lock()
	var has := not _cached.is_empty()
	_mx.unlock()
	if has:
		return
	var b := _base_y({})
	var ent := [b, _pack(_build_walc(b))]
	_mx.lock()
	if _cached.is_empty():
		_cached = ent
	_mx.unlock()


static func _pack(root: Node3D) -> PackedScene:
	_own(root, root)
	var ps: PackedScene = _PackGuard.pack(root)  # serialised: ClassDB default-value cache is not thread-safe
	root.free()
	return ps


static func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own(c, owner_node)


## Key dimensions for far-LOD silhouettes (world coords).
static func get_silhouette_info() -> Dictionary:
	var b := _base_y({})
	var top := b + _roof_h()
	return {
		"outline_xz": _ring(), "base_y": b, "roof_y": top, "parapet_top_y": top + PARAPET,
		"atrium_skylight_center_xz": Vector2(71.0, -12.0), "atrium_skylight_top_y": top + 3.0,
		"portal_west": Vector3(45.32, b, 2.84),
	}


# ------------------------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------------------------

static func _roof_h() -> float:
	return H_GROUND + H_FLOOR * float(N_UPPER)


static func _terrain_ok() -> bool:
	if _td_ok == -1:
		_td_ok = 0
		if ResourceLoader.exists(TERRAIN_PATH):
			_td = load(TERRAIN_PATH)
			if _td != null and bool(_td.ensure_loaded()):
				_td_ok = 1
	return _td_ok == 1


static func _h(x: float, z: float, fallback: float) -> float:
	if _terrain_ok():
		return float(_td.height_at(x, z))
	return fallback


static func _base_y(bldg: Dictionary) -> float:
	if bldg.has("base_y"):
		var by := float(bldg["base_y"])
		if is_finite(by):
			return by
	if not _terrain_ok():
		return BASE_FALLBACK
	var hs: Array[float] = []
	var r := _ring()
	for p in r:
		hs.append(_h(p.x, p.y, BASE_FALLBACK))
	hs.sort()
	return hs[hs.size() / 2]


static func _ring() -> PackedVector2Array:
	var out := PackedVector2Array()
	var nv := RING.size() / 2
	var i := 0
	while i < nv:
		var p := Vector2(RING[i * 2], RING[i * 2 + 1])
		if i == CURVE_FIRST:
			var p1 := Vector2(RING[(i + 1) * 2], RING[(i + 1) * 2 + 1])
			var p2 := Vector2(RING[(i + 2) * 2], RING[(i + 2) * 2 + 1])
			var p3 := Vector2(RING[(i + 3) * 2], RING[(i + 3) * 2 + 1])
			for k in CURVE_SEGS:
				var t := float(k) / float(CURVE_SEGS)
				var u := 1.0 - t
				out.append(p * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t))
			i += 3
			continue
		out.append(p)
		i += 1
	return out


## Highest terrain sample on the ring and on a 4 m grid inside the footprint.
static func _max_ground(poly: PackedVector2Array) -> float:
	var hm := -INF
	if not _terrain_ok():
		return hm
	for p in poly:
		hm = maxf(hm, _h(p.x, p.y, hm))
	var x := 41.0
	while x <= 101.0:
		var z := -57.0
		while z <= 33.0:
			if Geometry2D.is_point_in_polygon(Vector2(x, z), poly):
				hm = maxf(hm, _h(x, z, hm))
			z += 4.0
		x += 4.0
	return hm


static func _material() -> Material:
	var mat := ShaderMaterial.new()
	if ResourceLoader.exists(SHADER_PATH):
		mat.shader = load(SHADER_PATH)
	return mat


static func _signed_area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


## Wall quad along edge a->b (xz), outward offset `off`, from y0 to y1.
static func _wall(mb: MB, a: Vector2, b: Vector2, out: Vector2, off: float, y0: float, y1: float, color: Color,
		collide := false, uv01 := false) -> void:
	if y1 <= y0 + 0.001 or a.distance_to(b) < 0.01:
		return
	var pa := a + out * off
	var pb := b + out * off
	var L := a.distance_to(b)
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)] if uv01 else \
		[Vector2(0, 0), Vector2(L, 0), Vector2(L, y1 - y0), Vector2(0, y1 - y0)]
	mb.quad(Vector3(pa.x, y0, pa.y), Vector3(pb.x, y0, pb.y), Vector3(pb.x, y1, pb.y), Vector3(pa.x, y1, pa.y),
		color, Vector3(out.x, 0.0, out.y), uvs[0], uvs[1], uvs[2], uvs[3], collide)


## Projecting band (thin box) along an edge.
static func _band(mb: MB, a: Vector2, b: Vector2, out: Vector2, depth: float, y0: float, y1: float, color: Color) -> void:
	var L := a.distance_to(b)
	if L < 0.05:
		return
	var ax := (b - a) / L
	mb.obox((a + b) * 0.5 + out * (depth * 0.5 - 0.02), ax, L * 0.5 + depth * 0.5, depth * 0.5, y0, y1, color, false, true)


## Sign panel readable left->right from outside (out = facing direction).
static func _sign(mb: MB, a: Vector2, b: Vector2, out: Vector2, y0: float, h: float, sid: int, style: int) -> void:
	var hint := Vector3(out.x, 0.0, out.y)
	var right := Vector3(hint.z, 0.0, -hint.x)
	var aa := Vector3(a.x, y0, a.y) + hint * 0.04
	var bb := Vector3(b.x, y0, b.y) + hint * 0.04
	if (bb - aa).dot(right) < 0.0:
		var t := aa
		aa = bb
		bb = t
	mb.quad(aa, bb, bb + Vector3(0, h, 0), aa + Vector3(0, h, 0), MB.mc(Color(float(sid) / 7.0, float(style) / 3.0, 0.0), M_SIGN),
		hint, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))


## Portal openings on edge a->b as [t0, t1] intervals (metres along the edge).
static func _openings(a: Vector2, b: Vector2) -> Array:
	var res := []
	var L := a.distance_to(b)
	if L < 0.01:
		return res
	var e := (b - a) / L
	for pv in PORTALS:
		var p := Vector2(pv.x, pv.z)
		var d := p - a
		var t := d.dot(e)
		var perp := absf(d.cross(e))
		if perp < 0.6 and t > -OPEN_W * 0.5 and t < L + OPEN_W * 0.5:
			var t0 := maxf(0.0, t - OPEN_W * 0.5)
			var t1 := minf(L, t + OPEN_W * 0.5)
			if t1 > t0 + 0.01:
				res.append(Vector2(t0, t1))
	return res


## Complement of the openings in [0, L].
static func _solids(L: float, opens: Array) -> Array:
	var res := []
	var s := 0.0
	var sorted := opens.duplicate()
	sorted.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	for o in sorted:
		var ov: Vector2 = o
		if ov.x > s + 0.01:
			res.append(Vector2(s, ov.x))
		s = maxf(s, ov.y)
	if L > s + 0.01:
		res.append(Vector2(s, L))
	return res


## Wall split around portal openings: full height on solid spans, only above y_open over openings.
static func _wall_open(mb: MB, a: Vector2, b: Vector2, out: Vector2, off: float, y0: float, y1: float, color: Color,
		collide: bool, opens: Array, y_open: float, uv01 := false) -> void:
	var L := a.distance_to(b)
	if L < 0.01:
		return
	var e := (b - a) / L
	for s in _solids(L, opens):
		var sv: Vector2 = s
		_wall(mb, a + e * sv.x, a + e * sv.y, out, off, y0, y1, color, collide, uv01)
	for o in opens:
		var ov: Vector2 = o
		_wall(mb, a + e * ov.x, a + e * ov.y, out, off, maxf(y0, y_open), y1, color, collide, uv01)


static func _band_open(mb: MB, a: Vector2, b: Vector2, out: Vector2, depth: float, y0: float, y1: float, color: Color,
		opens: Array, y_open: float) -> void:
	if y0 >= y_open or opens.is_empty():
		_band(mb, a, b, out, depth, y0, y1, color)
		return
	var L := a.distance_to(b)
	var e := (b - a) / L
	for s in _solids(L, opens):
		var sv: Vector2 = s
		_band(mb, a + e * sv.x, a + e * sv.y, out, depth, y0, y1, color)


static func _hits_open(t0: float, t1: float, opens: Array, margin: float) -> bool:
	for o in opens:
		var ov: Vector2 = o
		if t1 > ov.x - margin and t0 < ov.y + margin:
			return true
	return false


## Evenly spaced punched windows (skipping portal openings when they reach down to the opening height).
static func _windows(mb: MB, a: Vector2, b: Vector2, out: Vector2, y0: float, y1: float, w: float, pitch: float,
		opens: Array, y_open: float, sill := true) -> void:
	var L := a.distance_to(b)
	if L < w + 1.6:
		return
	var n := maxi(1, int(floor((L - 1.0) / pitch)))
	var e := (b - a) / L
	var step := L / float(n)
	for k in n:
		var tc := step * (float(k) + 0.5)
		if y0 < y_open + 0.6 and _hits_open(tc - w * 0.5, tc + w * 0.5, opens, 0.6):
			continue
		var p0 := a + e * (tc - w * 0.5)
		var p1 := a + e * (tc + w * 0.5)
		if sill:
			_band(mb, p0 - e * 0.1, p1 + e * 0.1, out, 0.12, y0 - 0.18, y0, MB.mc(C_LIME, M_LIME))
		_wall(mb, p0, p1, out, 0.04, y0, y1, MB.mc(Color(1, 1, 1), M_WIN), false, true)


# ------------------------------------------------------------------------------------------------
# Building
# ------------------------------------------------------------------------------------------------

static func _build_walc(B: float) -> Node3D:
	var root := Node3D.new()
	root.name = "WALC"
	root.set_meta("osm_ids", [OSM_ID])
	root.set_meta("osm_code", "WALC")
	var mb := MB.new()
	var poly := _ring()
	var top := B + _roof_h()
	var g0 := B - 0.5
	for p in poly:
		g0 = minf(g0, _h(p.x, p.y, B) - 0.4)
	var y_open := B + OPEN_H
	var ccw := _signed_area(poly) > 0.0

	# floor slab (hollow ground floor; the streamed interior supplies the rooms), ceiling, roof
	var floor_y := maxf(B, _max_ground(poly)) + 0.03   # keep the terrain from poking through the hollow floor
	mb.flat(poly, floor_y, MB.mc(Color(0.62, 0.6, 0.57), M_PAVE), true, true)
	root.set_meta("floor_y", floor_y)
	mb.flat(poly, B + H_GROUND - 0.4, MB.mc(C_LINING, M_PAINT), false)
	mb.flat(poly, top, MB.mc(C_ROOF, M_PAVE), true, true)

	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var L := a.distance_to(b)
		if L < 0.05:
			continue
		var e := (b - a) / L
		var out := Vector2(e.y, -e.x) if ccw else Vector2(-e.y, e.x)
		var opens := _openings(a, b)
		var mid := (a + b) * 0.5
		var curve := i >= CURVE_FIRST - 1 and i < CURVE_FIRST + CURVE_SEGS
		var west_glass := absf(out.x + 1.0) < 0.05 and mid.x > 45.0 and mid.x < 46.0 and mid.y > -27.0 and mid.y < 4.0
		# inner lining of the ground floor (walls are single-sided; this gives them thickness from inside)
		_wall_open(mb, a, b, -out, 0.3, B, B + H_GROUND - 0.4, MB.mc(C_LINING, M_PAINT), false, opens, y_open)
		if curve or west_glass:
			_curtain(mb, a, b, out, g0, B, top, opens, y_open, curve)
		else:
			_brick_facade(mb, a, b, out, g0, B, top, opens, y_open)
		# inner parapet face + coping + copper-toned cornice
		_wall(mb, a, b, -out, 0.3, top, top + PARAPET, MB.mc(C_BRICK * 0.9, M_BRICK))
		_band(mb, a - e * 0.3, b + e * 0.3, out, 0.65, top + PARAPET - 0.12, top + PARAPET + 0.05, MB.mc(C_CORNICE * 0.8, M_METAL))
		_band(mb, a, b, out, 0.55, top - 0.9, top + PARAPET - 0.12, MB.mc(C_CORNICE, M_METAL))
		_band(mb, a, b, out, 0.62, top - 1.05, top - 0.9, MB.mc(C_CORNICE * 0.7, M_METAL))
		# portal surrounds (limestone jambs + header, outside the clear opening)
		for o in opens:
			var ov: Vector2 = o
			_portal_frame(mb, a + e * ov.x, a + e * ov.y, e, out, B, y_open, ov.x > 0.01, ov.y < L - 0.01)

	_build_roof(mb, B, top)
	_build_entrance_canopy(mb, B)

	var mi := MeshInstance3D.new()
	mi.name = "WalcMesh"
	mi.mesh = mb.commit(_material())
	root.add_child(mi)

	var sb := StaticBody3D.new()
	sb.name = "WalcCollision"
	sb.collision_layer = 0x01
	sb.collision_mask = 0x00
	var tm := ConcavePolygonShape3D.new()
	tm.backface_collision = true
	tm.set_faces(mb.col)
	var cs := CollisionShape3D.new()
	cs.name = "Shell"
	cs.shape = tm
	sb.add_child(cs)
	root.add_child(sb)
	root.set_meta("tri_count", mb.v.size() / 3)
	root.set_meta("base_y", B)
	root.set_meta("roof_y", top)
	root.set_meta("portal_west", Vector3(45.32, B, 2.84))
	root.set_meta("portal_west_normal", Vector3(-1, 0, 0))
	return root


static func _brick_facade(mb: MB, a: Vector2, b: Vector2, out: Vector2, g0: float, B: float, top: float,
		opens: Array, y_open: float) -> void:
	var L := a.distance_to(b)
	var e := (b - a) / L
	var tp := top + PARAPET
	_wall_open(mb, a, b, out, 0.0, g0, tp, MB.mc(C_BRICK, M_BRICK), true, opens, y_open)
	# limestone base / water table
	var ob := []
	for o in opens:
		ob.append(o)
	var lime := MB.mc(C_LIME, M_LIME)
	for s in _solids(L, ob):
		var sv: Vector2 = s
		_wall(mb, a + e * sv.x, a + e * sv.y, out, 0.05, g0, B + 1.1, lime)
	_band_open(mb, a, b, out, 0.14, B + 1.1, B + 1.3, lime, opens, y_open)
	if L < 2.0:
		return
	# ground floor: tall storefront-like windows
	_windows(mb, a, b, out, B + 1.4, B + 4.3, 2.2, 4.2, opens, y_open)
	# limestone belt course between ground and upper floors
	_band(mb, a, b, out, 0.2, B + 4.65, B + 5.15, lime)
	var y2 := B + H_GROUND
	# floors 2-3: tall narrow two-storey windows with a dark spandrel at the floor line
	_windows(mb, a, b, out, y2 + 0.6, y2 + 2 * H_FLOOR - 0.6, 1.3, 3.0, opens, y_open)
	var n := maxi(1, int(floor((L - 1.0) / 3.0)))
	if L >= 2.9:
		var step := L / float(n)
		for k in n:
			var tc := step * (float(k) + 0.5)
			_wall(mb, a + e * (tc - 0.65), a + e * (tc + 0.65), out, 0.06, y2 + H_FLOOR - 0.35, y2 + H_FLOOR + 0.25,
				MB.mc(C_STEEL, M_STEEL))
	# limestone string course + top floor windows
	_band(mb, a, b, out, 0.1, y2 + 2 * H_FLOOR - 0.15, y2 + 2 * H_FLOOR + 0.15, lime)
	_windows(mb, a, b, out, y2 + 2 * H_FLOOR + 0.6, top - 1.2, 1.3, 3.0, opens, y_open)
	# shallow brick piers every ~12 m give the long facades their vertical rhythm
	if L > 14.0:
		var np := int(floor(L / 12.0))
		var stepw := L / float(n)
		for k in range(1, np):
			# snap pier to the gap between two window bays
			var tgt := L * float(k) / float(np)
			var t: float = roundf(tgt / stepw) * stepw
			if t < 1.0 or t > L - 1.0:
				continue
			if _hits_open(t - 0.6, t + 0.6, opens, 0.3):
				continue
			var pc := a + e * t + out * 0.2
			mb.obox(pc, e, 0.55, 0.22, B + 1.1, top - 1.0, MB.mc(C_BRICK * 0.93, M_BRICK), true)


## Full-height glass curtain wall with mullion fins and floor-line spandrels.
static func _curtain(mb: MB, a: Vector2, b: Vector2, out: Vector2, g0: float, B: float, top: float, opens: Array,
		y_open: float, curved: bool) -> void:
	var L := a.distance_to(b)
	var e := (b - a) / L
	var lime := MB.mc(C_LIME, M_LIME)
	var steel := MB.mc(C_STEEL, M_STEEL)
	for s in _solids(L, opens):
		var sv: Vector2 = s
		_wall(mb, a + e * sv.x, a + e * sv.y, out, 0.0, g0, B + 0.35, lime, true)
	_wall_open(mb, a, b, out, 0.0, B + 0.35, top - 1.0, MB.mc(C_GLASS, M_GLASS), true, opens, y_open)
	# brick-free metal spandrel above the glass up to the cornice
	_wall(mb, a, b, out, 0.0, top - 1.0, top + PARAPET, MB.mc(C_CORNICE * 0.85, M_METAL), true)
	# floor-line spandrels
	for f in N_UPPER:
		var yf := B + H_GROUND + H_FLOOR * float(f)
		_band(mb, a, b, out, 0.1, yf - 0.45, yf + 0.15, steel)
	# vertical mullion fins
	var nf := maxi(1, int(round(L / (1.6 if curved else 3.0))))
	for k in nf + 1:
		var t := L * float(k) / float(nf)
		if curved and k == nf:
			continue
		var y0 := B + 0.35
		if _hits_open(t - 0.1, t + 0.1, opens, 0.05):
			y0 = y_open
		var pc := a + e * t + out * 0.16
		mb.obox(pc, e, 0.05, 0.16, y0, top - 1.0, steel)


static func _portal_frame(mb: MB, p0: Vector2, p1: Vector2, e: Vector2, out: Vector2, B: float, y_open: float,
		left: bool, right: bool) -> void:
	var lime := MB.mc(C_LIME, M_LIME)
	if left:
		mb.obox(p0 - e * 0.25 + out * 0.1, e, 0.25, 0.42, B, y_open + 0.45, lime, true)
	if right:
		mb.obox(p1 + e * 0.25 + out * 0.1, e, 0.25, 0.42, B, y_open + 0.45, lime, true)
	var c := (p0 + p1) * 0.5 + out * 0.1
	var hw := p0.distance_to(p1) * 0.5 + (0.5 if left else 0.0) * 0.5 + (0.5 if right else 0.0) * 0.5
	c += e * ((0.25 if right else 0.0) - (0.25 if left else 0.0))
	mb.obox(c, e, hw, 0.42, y_open, y_open + 0.45, lime, true, true)
	# reveal soffit (ceiling of the opening through the wall thickness)
	var pa := PackedVector2Array([p0 + out * 0.3, p1 + out * 0.3, p1 - out * 0.3, p0 - out * 0.3])
	mb.flat(pa, y_open - 0.01, MB.mc(C_LINING * 0.8, M_PAINT), false)


static func _build_roof(mb: MB, B: float, top: float) -> void:
	var steel := MB.mc(C_STEEL, M_STEEL)
	# central atrium skylight: glass lantern with a low hipped glass roof
	var cen := Vector2(71.0, -12.0)
	var hx := 10.0
	var hz := 14.0
	var yl := top + 2.2
	var corners := [cen + Vector2(-hx, -hz), cen + Vector2(hx, -hz), cen + Vector2(hx, hz), cen + Vector2(-hx, hz)]
	mb.obox(cen, Vector2.RIGHT, hx + 0.3, hz + 0.3, top, top + 0.5, steel, true)
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var m := (a + b) * 0.5 - cen
		_wall(mb, a, b, m.normalized(), 0.0, top + 0.5, yl, MB.mc(C_GLASS, M_GLASS), true)
		var ridge_a := Vector3(cen.x, yl + 1.6, cen.y - hz + hx)
		var ridge_b := Vector3(cen.x, yl + 1.6, cen.y + hz - hx)
		if i == 0:   # north hip
			mb.tri(Vector3(a.x, yl, a.y), Vector3(b.x, yl, b.y), ridge_a, MB.mc(C_GLASS * 0.9, M_GLASS), Vector3(0, 1, -1), Vector2(0, 0), Vector2(hx * 2, 0), Vector2(hx, 2), true)
		elif i == 2:  # south hip
			mb.tri(Vector3(a.x, yl, a.y), Vector3(b.x, yl, b.y), ridge_b, MB.mc(C_GLASS * 0.9, M_GLASS), Vector3(0, 1, 1), Vector2(0, 0), Vector2(hx * 2, 0), Vector2(hx, 2), true)
		else:
			var r0 := ridge_a if i == 1 else ridge_b
			var r1 := ridge_b if i == 1 else ridge_a
			mb.quad(Vector3(a.x, yl, a.y), Vector3(b.x, yl, b.y), r1, r0, MB.mc(C_GLASS * 0.9, M_GLASS), Vector3(m.x, 1.0, 0),
				Vector2(0, 0), Vector2(hz * 2, 0), Vector2(hz * 2, 2), Vector2(0, 2), true)
	# skylight ridge + rafters
	mb.obox(Vector2(cen.x, cen.y), Vector2(0, 1), hz - hx + 0.1, 0.12, yl + 1.5, yl + 1.75, steel)
	mb.obox(cen, Vector2.RIGHT, hx + 0.15, hz + 0.15, yl - 0.15, yl + 0.1, steel)
	# green-roof planters
	for gr in [[Vector2(57.0, -40.0), 8.0, 10.0], [Vector2(86.0, 14.0), 9.0, 7.0], [Vector2(58.0, 14.0), 7.0, 7.5],
			[Vector2(86.0, -40.0), 3.5, 10.0]]:
		var gc: Vector2 = gr[0]
		mb.obox(gc, Vector2.RIGHT, gr[1], gr[2], top, top + 0.35, MB.mc(C_GREEN, M_PAVE), true)
	# mechanical penthouse (dark metal panel) at the NE
	mb.obox(Vector2(91.5, -45.5), Vector2.RIGHT, 4.5, 6.5, top, top + 3.6, MB.mc(C_CORNICE * 0.6, M_METAL), true)
	mb.obox(Vector2(91.5, -45.5), Vector2.RIGHT, 4.8, 6.8, top + 3.6, top + 3.85, steel)


static func _build_entrance_canopy(mb: MB, B: float) -> void:
	# steel canopy over the main west entrance (portal 0) with the "WALC" sign on its fascia
	var steel := MB.mc(C_STEEL, M_STEEL)
	var c := Vector2(45.32 - 2.2, 2.84)
	var y0 := B + 4.15
	mb.obox(c, Vector2(0, 1), 4.2, 2.2, y0, y0 + 0.45, steel, true, true)
	for s in [-1.0, 1.0]:
		mb.obox(Vector2(45.32 - 4.1, 2.84 + s * 3.9), Vector2(0, 1), 0.12, 0.12, B, y0, steel, true)
	_sign(mb, Vector2(c.x - 2.24, 2.84 - 1.6), Vector2(c.x - 2.24, 2.84 + 1.6), Vector2(-1, 0), y0 + 0.47, 0.85, 6, 1)
