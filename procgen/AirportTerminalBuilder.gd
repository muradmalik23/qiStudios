extends RefCounted
const _PackGuard := preload("res://procgen/CampusPackGuard.gd")
## Purdue University Airport (KLAF) Main Terminal Building (way/301915050). Reference:
## .tools/purdue_ref/images/purdue_airport_1.jpg: low light-coloured terminal/hangar group with a small white
## control tower. Replaces the generic 3-storey red-brick collegiate box with a light 2-storey
## masonry terminal (ribbon windows, parapet, rooftop plant) and a square shaft carrying a glazed
## octagonal tower cab with an antenna mast.
## Contract: static build(bldg) -> Node3D at world origin with world-space children, own StaticBody3D
## (layer 1, mask 0), cached PackedScene + prewarm_async()/is_prewarm_done()/_wait_prewarm().

const TERRAIN_PATH := "res://procgen/terrain/TerrainData.gd"
const SELF_PATH := "res://procgen/AirportTerminalBuilder.gd"
const OSM_ID := "way/301915050"
const X0 := -1464.17
const X1 := -1400.99
const Z0 := 1201.18
const Z1 := 1251.56
const BASE_FALLBACK := -4.19

const H_MAIN := 8.6
const H_STORY := 4.1
const TOWER_HALF := 3.0
const TOWER_TOP := 17.0
const CAB_H := 3.3

const C_WALL := Color(0.86, 0.84, 0.78)
const C_WALL_D := Color(0.74, 0.72, 0.67)
const C_GLASS := Color(0.12, 0.16, 0.19)
const C_CAB_GLASS := Color(0.16, 0.24, 0.26)
const C_ROOF := Color(0.55, 0.55, 0.53)
const C_TRIM := Color(0.93, 0.93, 0.91)
const C_METAL := Color(0.62, 0.63, 0.64)
const C_DARK := Color(0.15, 0.15, 0.16)
const C_RED := Color(0.75, 0.12, 0.10)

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

	## Axis-aligned box from min/max corners (bottom face optional).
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
		ps = _pack(_build_terminal())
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
	_task = WorkerThreadPool.add_task(Callable(load(SELF_PATH), "_prewarm_job"), false, "AirportTerminal prewarm")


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
	var ps := _pack(_build_terminal())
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


static func _ground_range() -> Vector2:
	if not _terrain_ok():
		return Vector2(BASE_FALLBACK, BASE_FALLBACK)
	var lo := INF
	var hi := -INF
	for i in 7:
		for j in 7:
			var x := lerpf(X0, X1, float(i) / 6.0)
			var z := lerpf(Z0, Z1, float(j) / 6.0)
			var h := float(_td.height_at(x, z))
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return Vector2(lo, hi)


## One wall face with ribbon windows per storey and mullions (axis-aligned, outward normal nrm).
static func _facade(mb: SB, mg: SB, a: Vector2, b: Vector2, nrm: Vector3, B: float, g0: float) -> void:
	var A := Vector3(a.x, 0, a.y)
	var Bv := Vector3(b.x, 0, b.y)
	var off := nrm * 0.02
	mb.quad(A + Vector3(0, g0, 0), Bv + Vector3(0, g0, 0), Bv + Vector3(0, B + H_MAIN, 0), A + Vector3(0, B + H_MAIN, 0), C_WALL, nrm, true)
	# base course
	mb.quad(A + off + Vector3(0, g0, 0), Bv + off + Vector3(0, g0, 0), Bv + off + Vector3(0, B + 0.6, 0), A + off + Vector3(0, B + 0.6, 0), C_WALL_D, nrm)
	var L := a.distance_to(b)
	var inset := 1.6
	for s in 2:
		var y0 := B + 1.1 + float(s) * H_STORY
		var y1 := y0 + 2.0
		var pa := A.lerp(Bv, inset / L)
		var pb := A.lerp(Bv, 1.0 - inset / L)
		mg.quad(pa + off + Vector3(0, y0, 0), pb + off + Vector3(0, y0, 0), pb + off + Vector3(0, y1, 0), pa + off + Vector3(0, y1, 0), C_GLASS, nrm)
		# sill + head bands
		mb.quad(pa + off * 2.0 + Vector3(0, y0 - 0.18, 0), pb + off * 2.0 + Vector3(0, y0 - 0.18, 0), pb + off * 2.0 + Vector3(0, y0, 0), pa + off * 2.0 + Vector3(0, y0, 0), C_TRIM, nrm)
		var nm := int((L - 2.0 * inset) / 1.8)
		for k in range(1, nm):
			var p := pa.lerp(pb, float(k) / float(nm))
			var dirv := (Bv - A).normalized() * 0.06
			mb.quad(p - dirv + off * 2.0 + Vector3(0, y0, 0), p + dirv + off * 2.0 + Vector3(0, y0, 0),
				p + dirv + off * 2.0 + Vector3(0, y1, 0), p - dirv + off * 2.0 + Vector3(0, y1, 0), C_METAL, nrm)


static func _build_terminal() -> Node3D:
	var root := Node3D.new()
	root.name = "AirportTerminal"
	root.set_meta("osm_id", OSM_ID)
	root.set_meta("landmark_id", "airport_terminal")
	var mb := SB.new()
	var mg := SB.new()
	var gr := _ground_range()
	var B := gr.y
	var g0 := gr.x - 0.6
	# main block walls (4 façades) + roof + parapet
	_facade(mb, mg, Vector2(X0, Z1), Vector2(X1, Z1), Vector3.BACK, B, g0)
	_facade(mb, mg, Vector2(X1, Z0), Vector2(X0, Z0), Vector3.FORWARD, B, g0)
	_facade(mb, mg, Vector2(X0, Z0), Vector2(X0, Z1), Vector3.LEFT, B, g0)
	_facade(mb, mg, Vector2(X1, Z1), Vector2(X1, Z0), Vector3.RIGHT, B, g0)
	var yr := B + H_MAIN
	mb.quad(Vector3(X0, yr - 0.4, Z0), Vector3(X1, yr - 0.4, Z0), Vector3(X1, yr - 0.4, Z1), Vector3(X0, yr - 0.4, Z1), C_ROOF, Vector3.UP, true)
	var pt := 0.35
	mb.box(Vector3(X0 - 0.05, yr - 0.4, Z0 - 0.05), Vector3(X1 + 0.05, yr + 0.5, Z0 + pt), C_WALL, C_TRIM)
	mb.box(Vector3(X0 - 0.05, yr - 0.4, Z1 - pt), Vector3(X1 + 0.05, yr + 0.5, Z1 + 0.05), C_WALL, C_TRIM)
	mb.box(Vector3(X0 - 0.05, yr - 0.4, Z0), Vector3(X0 + pt, yr + 0.5, Z1), C_WALL, C_TRIM)
	mb.box(Vector3(X1 - pt, yr - 0.4, Z0), Vector3(X1 + 0.05, yr + 0.5, Z1), C_WALL, C_TRIM)
	# rooftop plant
	var rng := RandomNumberGenerator.new()
	rng.seed = 301915050
	for i in 7:
		var cx := rng.randf_range(X0 + 6.0, X1 - 6.0)
		var cz := rng.randf_range(Z0 + 6.0, Z1 - 6.0)
		if absf(cx - (X0 + X1) * 0.5) < 6.0 and absf(cz - (Z0 + Z1) * 0.5) < 6.0:
			continue
		var hx := rng.randf_range(1.0, 2.2)
		var hz := rng.randf_range(0.8, 1.6)
		mb.box(Vector3(cx - hx, yr - 0.4, cz - hz), Vector3(cx + hx, yr + rng.randf_range(0.8, 1.5), cz + hz), C_METAL)
	# entrance canopies on the two long façades
	var xm := (X0 + X1) * 0.5
	mb.box(Vector3(xm - 7.0, B + 3.3, Z1), Vector3(xm + 7.0, B + 3.7, Z1 + 4.0), C_TRIM, C_ROOF)
	mb.box(Vector3(xm - 7.0, B + 3.3, Z0 - 4.0), Vector3(xm + 7.0, B + 3.7, Z0), C_TRIM, C_ROOF)
	for sx in [-6.6, 6.6]:
		mb.box(Vector3(xm + sx - 0.15, B, Z1 + 3.6), Vector3(xm + sx + 0.15, B + 3.3, Z1 + 3.9), C_TRIM)
		mb.box(Vector3(xm + sx - 0.15, B, Z0 - 3.9), Vector3(xm + sx + 0.15, B + 3.3, Z0 - 3.6), C_TRIM)
	mg.quad(Vector3(xm - 3.0, B, Z1 + 0.03), Vector3(xm + 3.0, B, Z1 + 0.03), Vector3(xm + 3.0, B + 3.0, Z1 + 0.03), Vector3(xm - 3.0, B + 3.0, Z1 + 0.03), C_GLASS, Vector3.BACK)
	mg.quad(Vector3(xm - 3.0, B, Z0 - 0.03), Vector3(xm + 3.0, B, Z0 - 0.03), Vector3(xm + 3.0, B + 3.0, Z0 - 0.03), Vector3(xm - 3.0, B + 3.0, Z0 - 0.03), C_GLASS, Vector3.FORWARD)

	# control tower: square shaft from the roof, octagonal glazed cab, roof slab, antenna mast
	var tc := Vector3(xm, 0, (Z0 + Z1) * 0.5)
	var th := TOWER_HALF
	var yt := B + TOWER_TOP
	mb.box(Vector3(tc.x - th, yr - 0.4, tc.z - th), Vector3(tc.x + th, yt, tc.z + th), C_TRIM, C_ROOF, true)
	for k in 3:   # small slot windows up the shaft
		var y := yr + 1.2 + float(k) * 2.4
		for e in 4:
			var ang := float(e) * PI * 0.5
			var dv := Vector3(cos(ang), 0, sin(ang))
			var sv := Vector3(-dv.z, 0, dv.x)
			var p := tc + dv * (th + 0.02)
			mg.quad(p - sv * 0.5 + Vector3(0, y, 0), p + sv * 0.5 + Vector3(0, y, 0), p + sv * 0.5 + Vector3(0, y + 1.2, 0), p - sv * 0.5 + Vector3(0, y + 1.2, 0), C_GLASS, dv)
	# catwalk slab
	var segs := 8
	var r_cw := 4.3
	var r0 := 3.4
	var r1 := 3.95
	for i in segs:
		var a0 := TAU * (float(i) + 0.5) / float(segs)
		var a1 := TAU * (float(i) + 1.5) / float(segs)
		var e0 := Vector3(cos(a0), 0, sin(a0))
		var e1 := Vector3(cos(a1), 0, sin(a1))
		var mid := (e0 + e1).normalized()
		# catwalk deck + edge
		mb.tri(tc + Vector3(0, yt + 0.3, 0), tc + e0 * r_cw + Vector3(0, yt + 0.3, 0), tc + e1 * r_cw + Vector3(0, yt + 0.3, 0), C_TRIM, Vector3.UP, true)
		mb.tri(tc + Vector3(0, yt, 0), tc + e0 * r_cw + Vector3(0, yt, 0), tc + e1 * r_cw + Vector3(0, yt, 0), C_TRIM, Vector3.DOWN)
		mb.quad(tc + e0 * r_cw + Vector3(0, yt, 0), tc + e1 * r_cw + Vector3(0, yt, 0), tc + e1 * r_cw + Vector3(0, yt + 0.3, 0), tc + e0 * r_cw + Vector3(0, yt + 0.3, 0), C_TRIM, mid)
		# railing
		mb.quad(tc + e0 * (r_cw - 0.05) + Vector3(0, yt + 1.3, 0), tc + e1 * (r_cw - 0.05) + Vector3(0, yt + 1.3, 0),
			tc + e1 * (r_cw - 0.05) + Vector3(0, yt + 1.4, 0), tc + e0 * (r_cw - 0.05) + Vector3(0, yt + 1.4, 0), C_DARK, mid)
		mb.quad(tc + e0 * (r_cw - 0.05) + Vector3(0, yt + 0.3, 0), tc + e0 * (r_cw - 0.05) + Vector3(0, yt + 1.4, 0),
			tc + e0 * (r_cw - 0.12) + Vector3(0, yt + 1.4, 0), tc + e0 * (r_cw - 0.12) + Vector3(0, yt + 0.3, 0), C_DARK, (e0 * Vector3(1, 0, 1)).cross(Vector3.UP))
		# cab: low wall then outward-raked glazing, mullion at each vertex
		var yc0 := yt + 0.3
		var yc1 := yc0 + 1.0
		var yc2 := yt + 0.3 + CAB_H
		mb.quad(tc + e0 * r0 + Vector3(0, yc0, 0), tc + e1 * r0 + Vector3(0, yc0, 0), tc + e1 * r0 + Vector3(0, yc1, 0), tc + e0 * r0 + Vector3(0, yc1, 0), C_TRIM, mid, true)
		mg.quad(tc + e0 * r0 + Vector3(0, yc1, 0), tc + e1 * r0 + Vector3(0, yc1, 0), tc + e1 * r1 + Vector3(0, yc2, 0), tc + e0 * r1 + Vector3(0, yc2, 0), C_CAB_GLASS, mid, true)
		mb.quad(tc + e0 * r0 + Vector3(0, yc1, 0) + mid * 0.03, tc + e0 * r0 + Vector3(0, yc1, 0) + mid * 0.03 + (e1 - e0).normalized() * 0.12,
			tc + e0 * r1 + Vector3(0, yc2, 0) + mid * 0.03 + (e1 - e0).normalized() * 0.12, tc + e0 * r1 + Vector3(0, yc2, 0) + mid * 0.03, C_DARK, mid)
		# roof slab (overhang) with dark fascia
		var yr0 := yc2
		var yr1 := yc2 + 0.45
		var ro := 4.5
		mb.tri(tc + Vector3(0, yr1, 0), tc + e0 * ro + Vector3(0, yr1, 0), tc + e1 * ro + Vector3(0, yr1, 0), C_TRIM, Vector3.UP)
		mb.tri(tc + Vector3(0, yr0, 0), tc + e0 * ro + Vector3(0, yr0, 0), tc + e1 * ro + Vector3(0, yr0, 0), C_TRIM.darkened(0.2), Vector3.DOWN)
		mb.quad(tc + e0 * ro + Vector3(0, yr0, 0), tc + e1 * ro + Vector3(0, yr0, 0), tc + e1 * ro + Vector3(0, yr1, 0), tc + e0 * ro + Vector3(0, yr1, 0), C_DARK, mid)
	var ym := yt + 0.3 + CAB_H + 0.45
	mb.box(Vector3(tc.x - 0.9, ym, tc.z - 0.9), Vector3(tc.x + 0.9, ym + 0.8, tc.z + 0.9), C_METAL)
	mb.box(Vector3(tc.x - 0.07, ym + 0.8, tc.z - 0.07), Vector3(tc.x + 0.07, ym + 5.0, tc.z + 0.07), C_METAL)
	mb.box(Vector3(tc.x - 0.12, ym + 5.0, tc.z - 0.12), Vector3(tc.x + 0.12, ym + 5.25, tc.z + 0.12), C_RED)
	# rotating beacon housing on a short post at the cab roof edge
	mb.box(Vector3(tc.x + 2.6, ym, tc.z - 0.3), Vector3(tc.x + 3.2, ym + 0.6, tc.z + 0.3), C_DARK)

	var matte := StandardMaterial3D.new()
	matte.vertex_color_use_as_albedo = true
	matte.vertex_color_is_srgb = true
	matte.roughness = 0.85
	var glass := StandardMaterial3D.new()
	glass.vertex_color_use_as_albedo = true
	glass.vertex_color_is_srgb = true
	glass.metallic = 0.4
	glass.roughness = 0.08
	var mi := MeshInstance3D.new()
	mi.name = "TerminalMesh"
	mi.mesh = mb.commit(matte)
	root.add_child(mi)
	var mi2 := MeshInstance3D.new()
	mi2.name = "TerminalGlass"
	mi2.mesh = mg.commit(glass)
	root.add_child(mi2)

	var sb := StaticBody3D.new()
	sb.name = "TerminalCollision"
	sb.collision_layer = 0x01
	sb.collision_mask = 0x00
	var faces := PackedVector3Array()
	faces.append_array(mb.col)
	faces.append_array(mg.col)
	var tm := ConcavePolygonShape3D.new()
	tm.backface_collision = true
	tm.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.name = "Shell"
	cs.shape = tm
	sb.add_child(cs)
	root.add_child(sb)
	root.set_meta("tri_count", (mb.v.size() + mg.v.size()) / 3)
	root.set_meta("base_y", B)
	root.set_meta("tower_top_y", ym + 5.25)
	return root
