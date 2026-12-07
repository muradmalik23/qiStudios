extends RefCounted
const _PackGuard := preload("res://procgen/CampusPackGuard.gd")
## MackeyArenaBuilder — Mackey Arena (1967 dome) + 2011 Cardinal Court addition. landmarks-c, MAP contract (PLAN.md §5).
##
## static func build(bldg: Dictionary) -> Node3D
##   Returns a Node3D at the world origin whose children are in WORLD coordinates (Bell Tower frame, +X east, +Z south).
##   Fitted to the real OSM footprints:
##     way/74144839   Mackey Arena (round, centre ≈ (-178.2, -671.5), r ≈ 47.5)        -> builds arena + addition
##     way/195521218  2011 addition ring (wraps the dome's W/S/E sides + long 2-storey   -> empty marker (built by main)
##                    wing running north along x ≈ -113..-160 to a rounded glass stair at z ≈ -822)
##   Reference photos (Commons): mackey_arena_1 (2-storey wing from the SE, vertical "MACKEY" blade sign, glass
##   stair/lobby), mackey_arena_2 (1-storey banded-brick wrap, recessed "Southwest entrance", brick drum with limestone
##   pilasters and slit-window bays, deep tan fascia ring, low copper standing-seam dome).
##   Heights (above local grade ≈ +3.4): wrap 7.6 m, wing 12.4 m, drum top 17.2 m, fascia top 19.9 m, dome apex 27.1 m.
##   Shares the landmark material atlas shader res://shaders/landmark_rossade.gdshader (COLOR.a = material id / 15).

const TERRAIN_PATH := "res://procgen/terrain/TerrainData.gd"
const SHADER_PATH := "res://shaders/landmark_rossade.gdshader"

const MAIN_ID := "74144839"
const AUX_IDS: Array[String] = ["195521218"]

const C := Vector2(-178.2, -671.5)
const R_DRUM := 46.9
const R_IN := 46.5          # addition roof tucks under the drum
const R_FASCIA := 48.5
const CUT_X := -163.0       # east of this line the addition is the 2-storey wing
const H_WRAP := 7.6
const H_WING := 12.4
const DRUM_TOP := 17.2
const FASCIA_TOP := 19.9
const DOME_RISE := 7.2
const BASE_FALLBACK := 3.4
const NSEG := 96

# way/195521218 outer boundary (world xz), from the NW attachment around W, S, E and the north wing; the shared dome
# arc is regenerated as a circle of radius R_IN.
const ADD_OUTER: Array[float] = [
	-219.71, -706.80, -225.62, -698.99, -229.69, -700.83, -229.91, -702.40, -242.05, -709.51, -235.16, -668.76,
	-233.40, -669.04, -231.94, -661.07, -229.48, -653.08, -225.69, -644.25, -220.43, -636.90, -213.97, -630.06,
	-206.10, -624.35, -197.25, -620.43, -188.53, -617.59, -184.95, -617.24, -185.38, -612.87, -179.99, -612.12,
	-178.95, -611.97, -168.12, -613.07, -158.35, -615.58, -149.34, -619.76, -141.08, -625.41, -140.36, -624.60,
	-133.41, -616.76, -124.83, -625.06, -123.40, -623.84, -114.76, -616.46, -115.00, -625.75, -112.39, -625.85,
	-113.74, -655.03, -115.36, -654.90, -114.69, -659.38, -113.92, -665.65, -114.12, -673.88, -115.03, -680.97,
	-116.66, -687.85, -115.54, -687.95, -117.03, -702.60, -118.84, -760.69, -121.05, -808.70, -122.01, -808.70,
	-122.20, -816.16, -124.88, -816.19, -124.99, -817.83, -125.50, -819.25, -126.56, -820.91, -127.88, -821.93,
	-129.39, -822.54, -131.14, -822.75, -133.11, -822.34, -134.94, -821.22, -136.42, -819.33, -136.97, -817.78,
	-136.99, -815.75, -140.24, -816.42, -153.39, -760.64, -152.73, -760.37, -155.89, -755.80, -158.66, -750.60,
	-160.09, -745.55, -160.73, -739.28, -160.27, -734.52, -159.03, -734.14, -161.02, -725.63, -159.11, -725.00,
]
const ARC_START := Vector2(-161.18, -716.18)
const ARC_END := Vector2(-214.27, -702.50)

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
const M_GLOW := 14

const C_BRICK := Color(0.62, 0.33, 0.25)
const C_BRICK_DRUM := Color(0.60, 0.35, 0.27)
const C_LIME := Color(0.86, 0.83, 0.75)
const C_FASCIA := Color(0.80, 0.66, 0.50)
const C_COPPER := Color(0.80, 0.62, 0.48)
const C_ROOF := Color(0.55, 0.55, 0.54)
const C_STEEL := Color(0.22, 0.23, 0.25)

static var _td: Variant = null
static var _td_ok: int = -1
static var _cache: Dictionary = {}   # snapped base_y -> PackedScene
static var _mx: Mutex = Mutex.new()
static var _task: int = -1
const SELF_PATH := "res://procgen/MackeyArenaBuilder.gd"


class MB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var col := PackedVector3Array()

	static func mc(rgb: Color, id: int) -> Color:
		return Color(rgb.r, rgb.g, rgb.b, float(id) / 15.0)

	func tri(a: Vector3, b: Vector3, d: Vector3, color: Color, hint: Vector3,
			ua := Vector2.ZERO, ub := Vector2.ZERO, ud := Vector2.ZERO, collide := false, smooth_n := Vector3.ZERO) -> void:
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

	## Quad with explicit per-vertex normals (for smooth curved surfaces).
	func quad_sn(p: Array, nrm: Array, color: Color, uvs: Array, collide := false) -> void:
		var p0: Vector3 = p[0]
		var p1: Vector3 = p[1]
		var p2: Vector3 = p[2]
		var face: Vector3 = (p1 - p0).cross(p2 - p0)
		var avg: Vector3 = nrm[0] + nrm[1] + nrm[2] + nrm[3]
		var order := [0, 2, 1, 0, 3, 2] if face.dot(avg) > 0.0 else [0, 1, 2, 0, 2, 3]
		for k in order:
			v.append(p[k]); n.append(nrm[k]); c.append(color); uv.append(uvs[k])
			if collide:
				col.append(p[k])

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
	var id := str(bldg.get("id", ""))
	for aux in AUX_IDS:
		if id.ends_with(aux):
			var marker := Node3D.new()
			marker.name = "MackeyAux_%s" % aux
			marker.set_meta("built_by", "MackeyArenaBuilder main (way/%s)" % MAIN_ID)
			return marker
	return _arena_instance()


# ------------------------------------------------------------------------------------------------
# Perf: the arena is built once (optionally on a WorkerThreadPool thread via prewarm_async()) and
# cached as a PackedScene keyed by base height; every mount just instantiates it (shared mesh/shapes).
# ------------------------------------------------------------------------------------------------

## Exit hygiene: drops cached PackedScenes before script teardown (called by CampusLandmarkRegistry.clear_cache).
static func clear_build_cache() -> void:
	_wait_prewarm()
	_mx.lock()
	_cache.clear()
	_mx.unlock()
	_td = null
	_td_ok = -1


## Call once at world load (main thread); safe to call repeatedly.
static func prewarm_async() -> void:
	if _task >= 0:
		return
	_terrain_ok()   # load TerrainData on the calling thread; the job only reads it
	_task = WorkerThreadPool.add_task(Callable(load(SELF_PATH), "_prewarm_job"), false, "Mackey prewarm")


static func is_prewarm_done() -> bool:
	return _task < 0 or WorkerThreadPool.is_task_completed(_task)


static func _wait_prewarm() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _prewarm_job() -> void:
	var key := snappedf(_base_y(), 0.01)
	_mx.lock()
	var has := _cache.has(key)
	_mx.unlock()
	if has:
		return
	var ps := _pack(_build_arena())
	_mx.lock()
	if not _cache.has(key):
		_cache[key] = ps
	_mx.unlock()


static func _arena_instance() -> Node3D:
	_wait_prewarm()
	var key := snappedf(_base_y(), 0.01)
	_mx.lock()
	var ps: PackedScene = _cache.get(key)
	_mx.unlock()
	if ps == null:
		ps = _pack(_build_arena())
		_mx.lock()
		_cache[key] = ps
		_mx.unlock()
	return ps.instantiate() as Node3D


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
	var b := _base_y()
	return {
		"dome_center_xz": C, "fascia_radius": R_FASCIA, "drum_radius": R_DRUM,
		"base_y": b, "drum_top_y": b + DRUM_TOP, "fascia_top_y": b + FASCIA_TOP, "dome_apex_y": b + FASCIA_TOP + DOME_RISE,
		"addition_outline_xz": _addition_poly(), "wrap_top_y": b + H_WRAP, "wing_top_y": b + H_WING, "wing_cut_x": CUT_X,
	}


# ------------------------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------------------------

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


static func _base_y() -> float:
	if not _terrain_ok():
		return BASE_FALLBACK
	var hs: Array[float] = []
	for k in 16:
		var a := TAU * float(k) / 16.0
		hs.append(_h(C.x + cos(a) * 52.0, C.y + sin(a) * 52.0, BASE_FALLBACK))
	hs.sort()
	return hs[hs.size() / 2]


static func _addition_poly() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in ADD_OUTER.size() / 2:
		out.append(Vector2(ADD_OUTER[i * 2], ADD_OUTER[i * 2 + 1]))
	var a0 := atan2(ARC_START.y - C.y, ARC_START.x - C.x)
	var a1 := atan2(ARC_END.y - C.y, ARC_END.x - C.x)
	while a1 < a0:
		a1 += TAU
	var steps := int(ceil((a1 - a0) / deg_to_rad(3.75)))
	for k in steps + 1:
		var a := lerpf(a0, a1, float(k) / float(steps))
		out.append(C + Vector2(cos(a), sin(a)) * R_IN)
	return out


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


static func _on_arc(p: Vector2) -> bool:
	return p.distance_to(C) < R_DRUM + 0.4


# ------------------------------------------------------------------------------------------------
# Arena
# ------------------------------------------------------------------------------------------------

static func _build_arena() -> Node3D:
	var root := Node3D.new()
	root.name = "MackeyArena"
	root.set_meta("osm_ids", ["way/74144839", "way/195521218"])
	var mb := MB.new()
	var B := _base_y()
	var poly := _addition_poly()
	var g0 := B - 0.6
	for p in poly:
		g0 = minf(g0, _h(p.x, p.y, B) - 0.4)

	# --- addition: split into the 1-storey wrap (west) and the 2-storey wing (east of CUT_X)
	var east_rect := PackedVector2Array([Vector2(CUT_X, -900), Vector2(-60, -900), Vector2(-60, -560), Vector2(CUT_X, -560)])
	var wings := Geometry2D.intersect_polygons(poly, east_rect)
	var wraps := Geometry2D.clip_polygons(poly, east_rect)
	for w in wraps:
		_build_block(mb, w, B, g0, H_WRAP, false)
	for w in wings:
		_build_block(mb, w, B, g0, H_WING, true)
	_build_wing_extras(mb, B)

	# --- drum, fascia, dome
	_build_drum(mb, B, g0)
	_build_dome(mb, B)

	var mi := MeshInstance3D.new()
	mi.name = "MackeyMesh"
	mi.mesh = mb.commit(_material())
	root.add_child(mi)

	var sb := StaticBody3D.new()
	sb.name = "MackeyCollision"
	sb.collision_layer = 0x01
	sb.collision_mask = 0x00
	var tm := ConcavePolygonShape3D.new()
	tm.backface_collision = true
	tm.set_faces(mb.col)
	var cs := CollisionShape3D.new()
	cs.name = "Shell"
	cs.shape = tm
	sb.add_child(cs)
	var cyl := CylinderShape3D.new()
	cyl.radius = R_DRUM
	cyl.height = B + FASCIA_TOP - g0
	var cc := CollisionShape3D.new()
	cc.name = "Drum"
	cc.shape = cyl
	cc.position = Vector3(C.x, (g0 + B + FASCIA_TOP) * 0.5, C.y)
	sb.add_child(cc)
	root.add_child(sb)
	root.set_meta("tri_count", mb.v.size() / 3)
	root.set_meta("base_y", B)
	root.set_meta("dome_apex_y", B + FASCIA_TOP + DOME_RISE)
	return root


## One block of the addition: walls with facade detail + flat roof + coping.
static func _build_block(mb: MB, poly: PackedVector2Array, B: float, g0: float, H: float, wing: bool) -> void:
	var ccw := _signed_area(poly) > 0.0
	var top := B + H
	mb.flat(poly, top, MB.mc(C_ROOF, M_PAVE), true, true)
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var L := a.distance_to(b)
		if L < 0.05:
			continue
		if _on_arc(a) and _on_arc(b):
			continue
		var e := (b - a) / L
		var out := Vector2(e.y, -e.x) if ccw else Vector2(-e.y, e.x)
		var on_cut := absf(a.x - CUT_X) < 0.05 and absf(b.x - CUT_X) < 0.05
		if on_cut:
			if wing:
				# step wall from the wrap roof up to the wing roof
				_wall(mb, a, b, out, 0.0, B + H_WRAP - 0.1, top, MB.mc(C_BRICK, M_BRICK), true)
				_band(mb, a, b, out, 0.35, top - 0.6, top, MB.mc(C_LIME, M_LIME))
			continue
		var mid := (a + b) * 0.5
		var glass := wing and (mid.y < -814.0 or (mid.y > -628.0 and mid.x > -142.0 and mid.x < -118.0))
		if glass:
			_glass_wall(mb, a, b, out, g0, B, top)
			continue
		var ang := atan2(mid.y - C.y, mid.x - C.x)
		var entrance := not wing and ang > deg_to_rad(112.0) and ang < deg_to_rad(146.0)
		if entrance:
			_entrance(mb, a, b, out, g0, B, top)
			continue
		# brick wall body
		_wall(mb, a, b, out, 0.0, g0, top, MB.mc(C_BRICK, M_BRICK), true)
		_wall(mb, a, b, out, 0.03, g0, B + (0.9 if wing else 0.6), MB.mc(C_LIME, M_LIME))
		if wing:
			_band(mb, a, b, out, 0.22, B + 4.55, B + 5.05, MB.mc(C_LIME, M_LIME))
			_band(mb, a, b, out, 0.12, B + 10.6, B + 10.8, MB.mc(C_LIME, M_LIME))
			_band(mb, a, b, out, 0.4, top - 0.7, top + 0.15, MB.mc(C_LIME, M_LIME))
			_windows(mb, a, b, out, B + 1.05, B + 4.05, 1.15, 3.6)
			_windows(mb, a, b, out, B + 5.6, B + 10.2, 0.85, 3.6)
			if L > 24.0:
				# projecting brick piers with limestone caps break up the long facade (photo 1)
				var np := int(floor(L / 26.0))
				for k in np:
					var pc := a + e * (L * (float(k) + 0.5) / float(np)) + out * 0.3
					mb.obox(pc, e, 1.3, 0.35, g0, top + 0.35, MB.mc(C_BRICK * 0.95, M_BRICK), true)
					mb.obox(pc + out * 0.02, e, 1.4, 0.4, top - 0.2, top + 0.55, MB.mc(C_LIME, M_LIME))
					mb.obox(pc + out * 0.02, e, 1.4, 0.4, g0, B + 0.9, MB.mc(C_LIME, M_LIME))
		else:
			for yb in [1.2, 2.55, 3.9]:
				_band(mb, a, b, out, 0.06, B + yb, B + yb + 0.14, MB.mc(C_LIME, M_LIME))
			_band(mb, a, b, out, 0.18, B + 5.0, B + 5.45, MB.mc(C_LIME, M_LIME))
			_band(mb, a, b, out, 0.3, top - 0.5, top + 0.1, MB.mc(C_LIME, M_LIME))
			if L > 9.0 and int(absf(mid.x * 0.37 + mid.y * 0.11)) % 3 == 0:
				# occasional service door (glass) with limestone surround
				var c0 := mid - e * 0.95
				var c1 := mid + e * 0.95
				_wall(mb, c0 - e * 0.25, c1 + e * 0.25, out, 0.05, B, B + 3.0, MB.mc(C_LIME, M_LIME))
				_wall(mb, c0, c1, out, 0.07, B, B + 2.7, MB.mc(Color(1, 1, 1), M_WIN), false, true)


## Evenly spaced punched windows on an edge.
static func _windows(mb: MB, a: Vector2, b: Vector2, out: Vector2, y0: float, y1: float, w: float, pitch: float) -> void:
	var L := a.distance_to(b)
	if L < w + 1.6:
		return
	var n := maxi(1, int(floor((L - 1.0) / pitch)))
	var e := (b - a) / L
	var step := L / float(n)
	for k in n:
		var cpos := a + e * (step * (float(k) + 0.5))
		var p0 := cpos - e * (w * 0.5)
		var p1 := cpos + e * (w * 0.5)
		# limestone sill + window
		_band(mb, p0 - e * 0.1, p1 + e * 0.1, out, 0.12, y0 - 0.18, y0, MB.mc(C_LIME, M_LIME))
		_wall(mb, p0, p1, out, 0.04, y0, y1, MB.mc(Color(1, 1, 1), M_WIN), false, true)


static func _glass_wall(mb: MB, a: Vector2, b: Vector2, out: Vector2, g0: float, B: float, top: float) -> void:
	_wall(mb, a, b, out, 0.0, g0, B + 0.3, MB.mc(C_LIME, M_LIME), true)
	_wall(mb, a, b, out, 0.0, B + 0.3, top, MB.mc(Color(0.95, 1.0, 1.05), M_GLASS), true)
	_band(mb, a, b, out, 0.35, top, top + 0.5, MB.mc(C_STEEL, M_STEEL))


## Recessed glass storefront under the brick mass with piers (photo 2, "Southwest entrance").
static func _entrance(mb: MB, a: Vector2, b: Vector2, out: Vector2, g0: float, B: float, top: float) -> void:
	var rec := 3.2
	var hd := B + 4.3
	var ai := a - out * rec
	var bi := b - out * rec
	_wall(mb, a, b, out, 0.0, g0, B + 0.05, MB.mc(C_LIME, M_LIME), true)
	_wall(mb, a, b, out, 0.0, hd, top, MB.mc(C_BRICK, M_BRICK), true)
	_band(mb, a, b, out, 0.3, hd, hd + 0.55, MB.mc(C_LIME, M_LIME))
	_band(mb, a, b, out, 0.18, B + 5.4, B + 5.8, MB.mc(C_LIME, M_LIME))
	_band(mb, a, b, out, 0.3, top - 0.5, top + 0.1, MB.mc(C_LIME, M_LIME))
	# recessed storefront
	_wall(mb, ai, bi, out, 0.0, B, hd, MB.mc(Color(0.9, 0.95, 1.0), M_GLASS), true)
	# soffit (ceiling of the recess) + paving
	var pa := PackedVector2Array([a, b, bi, ai])
	mb.flat(pa, hd, MB.mc(Color(0.8, 0.78, 0.74), M_PAINT), false)
	mb.flat(pa, B + 0.05, MB.mc(Color(0.66, 0.64, 0.6), M_PAVE), true, true)
	# piers at the outer line
	var L := a.distance_to(b)
	var e := (b - a) / L
	var n := maxi(1, int(round(L / 5.5)))
	for k in n + 1:
		var pc := a + e * (L * float(k) / float(n)) - out * 0.45
		mb.obox(pc, e, 0.5, 0.45, B, hd, MB.mc(C_BRICK, M_BRICK), true)
		mb.obox(pc, e, 0.55, 0.5, B, B + 0.5, MB.mc(C_LIME, M_LIME))
	# "MACKEY ARENA" letters on the band above the opening (only on the edge facing ~SW)
	var ang := atan2(((a + b) * 0.5).y - C.y, ((a + b) * 0.5).x - C.x)
	if absf(ang - deg_to_rad(129.0)) < deg_to_rad(4.0):
		var mid := (a + b) * 0.5
		_sign(mb, mid - e * 4.5, mid + e * 4.5, out, hd + 0.62, 0.95, 7, 0)


static func _build_wing_extras(mb: MB, B: float) -> void:
	# glazed clerestory pavilions on the wing roof (photo 1)
	var top := B + H_WING
	for pv in [[Vector2(-124.0, -684.0), 4.0, 11.0], [Vector2(-136.5, -772.0), 7.0, 10.0]]:
		var cen: Vector2 = pv[0]
		var hx: float = pv[1]
		var hz: float = pv[2]
		var corners := [cen + Vector2(-hx, -hz), cen + Vector2(hx, -hz), cen + Vector2(hx, hz), cen + Vector2(-hx, hz)]
		for i in 4:
			var a: Vector2 = corners[i]
			var b: Vector2 = corners[(i + 1) % 4]
			var mid := (a + b) * 0.5 - cen
			_wall(mb, a, b, mid.normalized(), 0.0, top, top + 3.4, MB.mc(Color(0.95, 1.05, 1.1), M_GLASS))
		mb.obox(cen, Vector2.RIGHT, hx + 0.4, hz + 0.4, top + 3.4, top + 3.8, MB.mc(C_STEEL, M_STEEL))
	# vertical "MACKEY" blade sign projecting east from the east facade near the SE lobby (photo 1)
	var sc := Vector2(-112.4, -641.0)
	var y0 := B + 3.6
	var y1 := B + 11.2
	mb.obox(sc + Vector2(0.75, 0.0), Vector2.RIGHT, 0.75, 0.16, y0 - 0.2, y1 + 0.2, MB.mc(C_STEEL, M_STEEL))
	for s in [-1.0, 1.0]:
		var face := Vector2(0.0, s)
		var a := sc + Vector2(0.1, s * 0.17)
		var b := sc + Vector2(1.4, s * 0.17)
		# vertical text: u across the blade, v down the blade
		var hint := Vector3(face.x, 0.0, face.y)
		var right := Vector3(hint.z, 0.0, -hint.x)
		var aa := Vector3(a.x, y1, a.y)
		var bb := Vector3(b.x, y1, b.y)
		if (bb - aa).dot(right) < 0.0:
			var t := aa
			aa = bb
			bb = t
		mb.quad(aa, bb, bb - Vector3(0, y1 - y0, 0), aa - Vector3(0, y1 - y0, 0), MB.mc(Color(3.0 / 7.0, 1.0, 0.0), M_SIGN), hint,
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))


static func _build_drum(mb: MB, B: float, g0: float) -> void:
	var yb := B + H_WRAP - 0.3
	var yt := B + DRUM_TOP
	for k in NSEG:
		var a0 := TAU * float(k) / float(NSEG)
		var a1 := TAU * float(k + 1) / float(NSEG)
		var p0 := C + Vector2(cos(a0), sin(a0)) * R_DRUM
		var p1 := C + Vector2(cos(a1), sin(a1)) * R_DRUM
		var am := (a0 + a1) * 0.5
		var out := Vector2(cos(am), sin(am))
		_wall(mb, p0, p1, out, 0.0, g0, yt, MB.mc(C_BRICK_DRUM, M_BRICK), true)
		var bay := int(k / 3)
		if bay % 2 == 1:
			# window bay: narrow vertical slit windows (photo 2)
			for s in 3:
				var t := (float(s) + 0.5) / 3.0
				var c0 := p0.lerp(p1, t)
				var e := (p1 - p0).normalized()
				_wall(mb, c0 - e * 0.24, c0 + e * 0.24, out, 0.04, B + 9.4, B + 15.6, MB.mc(Color(0.85, 0.85, 0.85), M_WIN), false, true)
		# limestone sill band over the wrap roof and a frieze under the fascia
		_wall(mb, p0, p1, out, 0.05, B + 8.4, B + 8.9, MB.mc(C_LIME, M_LIME))
		_wall(mb, p0, p1, out, 0.05, B + 16.2, B + 16.5, MB.mc(C_LIME, M_LIME))
		if k % 3 == 0:
			# limestone pilaster at bay boundary
			mb.obox(p0 + out * 0.2, Vector2(-out.y, out.x), 0.62, 0.32, yb, yt, MB.mc(C_LIME, M_LIME))
	# fascia ring (tan precast) with soffit and drip edge
	var yf0 := yt
	var yf1 := B + FASCIA_TOP
	for k in NSEG:
		var a0 := TAU * float(k) / float(NSEG)
		var a1 := TAU * float(k + 1) / float(NSEG)
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var am := (a0 + a1) * 0.5
		var out := Vector2(cos(am), sin(am))
		var o0 := C + d0 * R_FASCIA
		var o1 := C + d1 * R_FASCIA
		var i0 := C + d0 * (R_DRUM - 0.2)
		var i1 := C + d1 * (R_DRUM - 0.2)
		var L := o0.distance_to(o1)
		var ua := float(k) * L
		mb.quad(Vector3(o0.x, yf0, o0.y), Vector3(o1.x, yf0, o1.y), Vector3(o1.x, yf1, o1.y), Vector3(o0.x, yf1, o0.y),
			MB.mc(C_FASCIA, M_CONC), Vector3(out.x, 0.0, out.y), Vector2(ua, 0), Vector2(ua + L, 0), Vector2(ua + L, yf1 - yf0), Vector2(ua, yf1 - yf0), true)
		mb.quad(Vector3(o0.x, yf0, o0.y), Vector3(o1.x, yf0, o1.y), Vector3(i1.x, yf0, i1.y), Vector3(i0.x, yf0, i0.y),
			MB.mc(C_FASCIA * 0.85, M_PAINT), Vector3.DOWN)
		# thin reveal line near the top of the fascia
		var r0 := C + d0 * (R_FASCIA + 0.04)
		var r1 := C + d1 * (R_FASCIA + 0.04)
		mb.quad(Vector3(r0.x, yf1 - 0.55, r0.y), Vector3(r1.x, yf1 - 0.55, r1.y), Vector3(r1.x, yf1 - 0.45, r1.y), Vector3(r0.x, yf1 - 0.45, r0.y),
			MB.mc(C_FASCIA * 0.6, M_PAINT), Vector3(out.x, 0.0, out.y))


static func _build_dome(mb: MB, B: float) -> void:
	var y0 := B + FASCIA_TOP
	var a := R_FASCIA - 0.25
	var h := DOME_RISE
	var Rs := (a * a + h * h) / (2.0 * h)
	var yc := y0 + h - Rs   # sphere centre height
	var rings := 12
	var rr: Array[float] = []
	var yy: Array[float] = []
	var sl: Array[float] = []
	var acc := 0.0
	for j in rings + 1:
		var r := a * (1.0 - float(j) / float(rings))
		var y := yc + sqrt(maxf(Rs * Rs - r * r, 0.0))
		if j > 0:
			acc += Vector2(rr[j - 1] - r, y - yy[j - 1]).length()
		rr.append(r)
		yy.append(y)
		sl.append(acc)
	# small edge lip from the fascia top to the dome start
	for k in NSEG:
		var a0 := TAU * float(k) / float(NSEG)
		var a1 := TAU * float(k + 1) / float(NSEG)
		for j in rings:
			var r0 := rr[j]
			var r1 := rr[j + 1]
			var p := [
				Vector3(C.x + cos(a0) * r0, yy[j], C.y + sin(a0) * r0),
				Vector3(C.x + cos(a1) * r0, yy[j], C.y + sin(a1) * r0),
				Vector3(C.x + cos(a1) * r1, yy[j + 1], C.y + sin(a1) * r1),
				Vector3(C.x + cos(a0) * r1, yy[j + 1], C.y + sin(a0) * r1),
			]
			var nr := []
			for q in p:
				nr.append((q - Vector3(C.x, yc, C.y)).normalized())
			var uvs := [Vector2(a0 * a, sl[j]), Vector2(a1 * a, sl[j]), Vector2(a1 * a, sl[j + 1]), Vector2(a0 * a, sl[j + 1])]
			mb.quad_sn(p, nr, MB.mc(C_COPPER, M_METAL), uvs, j < 4)
	# fascia top cap ring between the fascia outer edge and the dome start
	for k in NSEG:
		var a0 := TAU * float(k) / float(NSEG)
		var a1 := TAU * float(k + 1) / float(NSEG)
		var o0 := C + Vector2(cos(a0), sin(a0)) * R_FASCIA
		var o1 := C + Vector2(cos(a1), sin(a1)) * R_FASCIA
		var i0 := C + Vector2(cos(a0), sin(a0)) * a
		var i1 := C + Vector2(cos(a1), sin(a1)) * a
		mb.quad(Vector3(o0.x, y0, o0.y), Vector3(o1.x, y0, o1.y), Vector3(i1.x, yy[0], i1.y), Vector3(i0.x, yy[0], i0.y),
			MB.mc(C_FASCIA * 0.9, M_PAINT), Vector3.UP)
	# crown vent ring at the apex
	var apex := yy[rings]
	mb.obox(C, Vector2.RIGHT, 2.2, 2.2, apex - 0.3, apex + 0.6, MB.mc(C_COPPER * 0.8, M_METAL))
