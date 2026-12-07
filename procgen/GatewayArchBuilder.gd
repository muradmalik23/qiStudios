extends RefCounted
const _PackGuard := preload("res://procgen/CampusPackGuard.gd")
## "Gateway to the Future" arch (Classes of 1958/59, 2008) at the north end of Stadium Mall /
## West Stadium Ave, beside Neil Armstrong Hall. Not an OSM building: registered as an EXTRA.
## Reference: .tools/purdue_ref/images/purdue_gateway_arch_1.jpg.
##   - two tapering Indiana-limestone pillars on plinths, cornice caps, glass/bronze lanterns,
##     inscribed bronze plaques
##   - dark steel double-bar arch with "PURDUE UNIVERSITY" cut lettering between the bars
##   - planting beds (orange annuals) around the pillar bases
## Contract: static build(bldg) -> Node3D at world origin with world-space children, own StaticBody3D
## (layer 1, mask 0), cached PackedScene + prewarm_async()/is_prewarm_done()/_wait_prewarm().

const TERRAIN_PATH := "res://procgen/terrain/TerrainData.gd"
const SELF_PATH := "res://procgen/GatewayArchBuilder.gd"
const DEFAULT_POS := Vector2(-211.0, -437.0)
const WALK_DIR := Vector2(0.638, 0.770)     # Stadium Mall walk heading (NW -> SE)

const HALF_SPAN := 6.5       # pillar centre offset from the walk centre
const P_W0 := 1.36           # upper shaft width at its base
const P_W1 := 1.12           # upper shaft width under the cornice
const P_H := 5.3             # pillar shaft top above plinth top
const PL_H := 0.45           # plinth height
const LB_W := 1.70           # lower block width
const LB_H := 1.55           # lower block top above plinth top
const TEXT := "PURDUE UNIVERSITY"

const C_LIME := Color(0.74, 0.71, 0.63)
const C_LIME_D := Color(0.64, 0.61, 0.54)
const C_STEEL := Color(0.07, 0.07, 0.075)
const C_BRONZE := Color(0.30, 0.22, 0.13)
const C_MULCH := Color(0.25, 0.17, 0.11)
const C_LEAF := Color(0.22, 0.36, 0.14)
const C_FLOWER := Color(0.95, 0.47, 0.08)
const C_CURB := Color(0.66, 0.64, 0.60)

const GLYPHS := {
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"D": ["11100", "10010", "10001", "10001", "10001", "10010", "11100"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
	"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
}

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

	## Oriented box: centre, axes (unit) and half extents; optional top/bottom colours.
	func obox(cen: Vector3, ax: Vector3, ay: Vector3, az: Vector3, h: Vector3, color: Color,
			top: Color = Color(-1, 0, 0), collide := false, bottom := true) -> void:
		var tc := color if top.r < 0.0 else top
		var X := ax * h.x
		var Y := ay * h.y
		var Z := az * h.z
		var p := func(sx: float, sy: float, sz: float) -> Vector3: return cen + X * sx + Y * sy + Z * sz
		quad(p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(1, -1, 1), color, ax, collide)
		quad(p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(-1, -1, 1), color, -ax, collide)
		quad(p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), color, az, collide)
		quad(p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1), color, -az, collide)
		quad(p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1), tc, ay, collide)
		if bottom:
			quad(p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), color, -ay, collide)

	## Tapered square frustum (vertical), base centre b, widths w0 (bottom) -> w1 (top).
	func frustum(b: Vector3, ax: Vector3, az: Vector3, w0: float, w1: float, h: float, color: Color, collide := false) -> void:
		var up := Vector3(0, h, 0)
		var cs := [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]
		for i in 4:
			var q0: Vector2 = cs[i]
			var q1: Vector2 = cs[(i + 1) % 4]
			var a0 := b + (ax * q0.x + az * q0.y) * w0 * 0.5
			var a1 := b + (ax * q1.x + az * q1.y) * w0 * 0.5
			var b0 := b + up + (ax * q0.x + az * q0.y) * w1 * 0.5
			var b1 := b + up + (ax * q1.x + az * q1.y) * w1 * 0.5
			var m := ax * (q0.x + q1.x) + az * (q0.y + q1.y)
			quad(a0, a1, b1, b0, color, m, collide)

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

static func _pos_of(bldg: Dictionary) -> Vector2:
	var p: Variant = bldg.get("pos", null)
	if p is Vector3:
		var p3: Vector3 = p
		if absf(p3.x) + absf(p3.z) > 0.001:
			return Vector2(p3.x, p3.z)
	return DEFAULT_POS


static func build(bldg: Dictionary = {}) -> Node3D:
	_wait_prewarm()
	var pos := _pos_of(bldg)
	var key := "%.2f,%.2f" % [pos.x, pos.y]
	_mx.lock()
	var ps: PackedScene = _cache.get(key)
	_mx.unlock()
	if ps == null:
		ps = _pack(_build_arch(pos))
		_mx.lock()
		_cache[key] = ps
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
	_task = WorkerThreadPool.add_task(Callable(load(SELF_PATH), "_prewarm_job"), false, "GatewayArch prewarm")


static func is_prewarm_done() -> bool:
	return _task < 0 or WorkerThreadPool.is_task_completed(_task)


static func _wait_prewarm() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _prewarm_job() -> void:
	var key := "%.2f,%.2f" % [DEFAULT_POS.x, DEFAULT_POS.y]
	_mx.lock()
	var has := _cache.has(key)
	_mx.unlock()
	if has:
		return
	var ps := _pack(_build_arch(DEFAULT_POS))
	_mx.lock()
	if not _cache.has(key):
		_cache[key] = ps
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


static func _ground(x: float, z: float, fallback: float) -> float:
	if _terrain_ok():
		return float(_td.height_at(x, z))
	return fallback


# ------------------------------------------------------------------------------------------------
# Geometry
# ------------------------------------------------------------------------------------------------

static func _build_arch(pos: Vector2) -> Node3D:
	var root := Node3D.new()
	root.name = "GatewayArch"
	root.set_meta("landmark_id", "gateway_arch")
	root.set_meta("osm_id", "extra/gateway_arch")
	var mb := SB.new()     # limestone, beds
	var mt := SB.new()     # steel, bronze
	var mg := SB.new()     # lantern glass (emissive)
	var rng := RandomNumberGenerator.new()
	rng.seed = 19580959
	var d2 := WALK_DIR.normalized()
	var D := Vector3(d2.x, 0, d2.y)          # walk heading (viewer on the approach looks along +D)
	var S := Vector3(d2.y, 0, -d2.x)          # span axis
	var UP := Vector3.UP
	# ground: highest of the two pillar footprints so the plinths never float
	var g := -INF
	var gmin := INF
	for sx in [-1.0, 1.0]:
		var s: float = sx
		for k in 5:
			var off := Vector2(cos(TAU * k / 5.0), sin(TAU * k / 5.0)) * (1.2 if k > 0 else 0.0)
			var pp := pos + Vector2(S.x, S.z) * (HALF_SPAN * s) + off
			var h := _ground(pp.x, pp.y, 0.0)
			g = maxf(g, h)
			gmin = minf(gmin, h)
	var O := Vector3(pos.x, g, pos.y)
	var y_shaft := PL_H
	var y_top := PL_H + P_H

	var cols_root := StaticBody3D.new()
	cols_root.name = "GatewayArchCollision"
	cols_root.collision_layer = 0x01
	cols_root.collision_mask = 0x00

	for sx in [-1.0, 1.0]:
		var s: float = sx
		var pc := O + S * (HALF_SPAN * s)
		# planting bed: elliptical bed on the approach side, orange annual border + shrub mounds
		var bc := pc - D * 1.3 + S * (0.5 * s)
		var ea := 3.9
		var eb := 2.5
		var nb := 28
		for i in nb:
			var a0 := TAU * float(i) / float(nb)
			var a1 := TAU * float(i + 1) / float(nb)
			var p0 := bc + S * (cos(a0) * ea) + D * (sin(a0) * eb)
			var p1 := bc + S * (cos(a1) * ea) + D * (sin(a1) * eb)
			mb.tri(bc + UP * 0.07, p0 + UP * 0.07, p1 + UP * 0.07, C_MULCH, UP)
			mb.quad(p0 + UP * -0.4, p1 + UP * -0.4, p1 + UP * 0.07, p0 + UP * 0.07, C_MULCH.darkened(0.2), (p0 + p1) * 0.5 - bc)
		for i in 64:
			var a := TAU * (float(i) + rng.randf() * 0.5) / 64.0
			var rr := rng.randf_range(0.80, 0.95)
			var q := bc + S * (cos(a) * ea * rr) + D * (sin(a) * eb * rr)
			var fc := C_FLOWER.lerp(Color(0.98, 0.62, 0.10), rng.randf())
			var hh := rng.randf_range(0.20, 0.30)
			var r := rng.randf_range(0.20, 0.28)
			mb.obox(q + UP * (0.07 + hh * 0.5), S, UP, D, Vector3(r, hh * 0.5, r), fc, fc.lightened(0.08), false, false)
		for i in 18:
			var a := TAU * float(i) / 18.0 + rng.randf() * 0.2
			var rr := rng.randf_range(0.45, 0.62)
			var q := bc + S * (cos(a) * ea * rr) + D * (sin(a) * eb * rr)
			if (q - pc).length() < 1.3:
				continue
			var red := rng.randf() < 0.25
			var fc := Color(0.40, 0.14, 0.18) if red else C_LEAF.lightened(rng.randf() * 0.15)
			var hh := rng.randf_range(0.45, 0.75)
			var r := rng.randf_range(0.35, 0.5)
			mb.obox(q + UP * (0.07 + hh * 0.5), S, UP, D, Vector3(r, hh * 0.5, r * 0.9), fc, fc.lightened(0.12), false, false)
		# plinth (runs below grade)
		var pl_drop := (g - gmin) + 0.5
		mb.obox(pc + UP * ((PL_H - pl_drop) * 0.5), S, UP, D, Vector3(0.98, (PL_H + pl_drop) * 0.5, 0.98), C_LIME_D, C_LIME, true, false)
		# lower block in two courses, then a sloped weathering to the upper shaft
		for k in 2:
			var j0 := rng.randf_range(-0.03, 0.03)
			var cc0 := Color(C_LIME.r + j0, C_LIME.g + j0, C_LIME.b + j0 * 0.8)
			mb.frustum(pc + UP * (y_shaft + LB_H * 0.5 * float(k)), S, D, LB_W, LB_W, LB_H * 0.5 - 0.012, cc0, false)
		mb.frustum(pc + UP * (y_shaft + LB_H), S, D, LB_W, P_W0, 0.32, C_LIME_D, false)
		var y_up := y_shaft + LB_H + 0.32
		var h_up := y_top - y_up
		var nc := 6
		for k in nc:
			var t0 := float(k) / float(nc)
			var t1 := float(k + 1) / float(nc)
			var j := rng.randf_range(-0.035, 0.035)
			var cc := Color(C_LIME.r + j, C_LIME.g + j, C_LIME.b + j * 0.8)
			mb.frustum(pc + UP * (y_up + h_up * t0), S, D, lerpf(P_W0, P_W1, t0), lerpf(P_W0, P_W1, t1), h_up * (t1 - t0) - 0.012, cc, false)
			mb.frustum(pc + UP * (y_up + h_up * t1 - 0.014), S, D, lerpf(P_W0, P_W1, t1) - 0.03, lerpf(P_W0, P_W1, t1) - 0.03, 0.014, C_LIME_D.darkened(0.2), false)
		# inscribed panels ("CLASS OF 1958" / "1959") on the walk-facing sides of the upper shaft
		for dz in [-1.0, 1.0]:
			var fz: float = dz
			var wz := lerpf(P_W0, P_W1, 0.22) * 0.5 + 0.006
			mb.obox(pc + D * (wz * fz) + UP * (y_up + h_up * 0.22), S, UP, D, Vector3(0.30, 0.36, 0.006), C_LIME_D)
			for li in 4:
				mb.obox(pc + D * ((wz + 0.007) * fz) + UP * (y_up + h_up * 0.22 + 0.18 - li * 0.12), S, UP, D,
					Vector3(0.2 - 0.04 * float(li % 2), 0.018, 0.003), Color(0.35, 0.32, 0.28))
		# cornice + cap
		mb.obox(pc + UP * (y_top + 0.08), S, UP, D, Vector3(0.66, 0.08, 0.66), C_LIME_D)
		mb.obox(pc + UP * (y_top + 0.24), S, UP, D, Vector3(0.72, 0.08, 0.72), C_LIME, C_LIME.lightened(0.05))
		mb.obox(pc + UP * (y_top + 0.38), S, UP, D, Vector3(0.36, 0.06, 0.36), C_LIME_D)
		# lantern: bronze base, glass body with mullions, pyramidal roof, finial
		var yl := y_top + 0.44
		mt.obox(pc + UP * (yl + 0.06), S, UP, D, Vector3(0.30, 0.06, 0.30), C_BRONZE)
		mg.obox(pc + UP * (yl + 0.46), S, UP, D, Vector3(0.25, 0.34, 0.25), Color(1.0, 0.86, 0.58), Color(-1, 0, 0), false, false)
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				var fx: float = cx
				var fzz: float = cz
				mt.obox(pc + S * (0.26 * fx) + D * (0.26 * fzz) + UP * (yl + 0.46), S, UP, D, Vector3(0.035, 0.34, 0.035), C_BRONZE)
		for e in 4:
			var ang := float(e) * PI * 0.5
			var ax := (S * cos(ang) + D * sin(ang))
			mt.obox(pc + ax * 0.265 + UP * (yl + 0.46), ax, UP, ax.cross(UP).normalized(), Vector3(0.01, 0.34, 0.02), C_BRONZE)
		var ylt := yl + 0.80
		mt.obox(pc + UP * (ylt + 0.04), S, UP, D, Vector3(0.34, 0.04, 0.34), C_BRONZE)
		var apex := pc + UP * (ylt + 0.34)
		var cs := [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]
		for i in 4:
			var q0: Vector2 = cs[i]
			var q1: Vector2 = cs[(i + 1) % 4]
			var a0 := pc + UP * (ylt + 0.08) + (S * q0.x + D * q0.y) * 0.33
			var a1 := pc + UP * (ylt + 0.08) + (S * q1.x + D * q1.y) * 0.33
			mt.tri(a0, a1, apex, C_BRONZE, S * (q0.x + q1.x) + D * (q0.y + q1.y) + UP * 0.5)
		mt.obox(apex + UP * 0.12, S, UP, D, Vector3(0.04, 0.14, 0.04), C_BRONZE)
		# collision: plinth + shaft
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.75, y_top + 0.6, 1.75)
		var csn := CollisionShape3D.new()
		csn.name = "Pillar%s" % ("W" if s < 0.0 else "E")
		csn.shape = bs
		csn.transform = Transform3D(Basis(S, UP, D), pc + UP * ((y_top + 0.6) * 0.5))
		cols_root.add_child(csn)

	# --- steel double-bar arch with lettering
	var x_in := HALF_SPAN - 0.64
	var y_lo0 := y_shaft + 2.95
	var y_hi0 := y_shaft + 3.75
	var rise := 1.75
	var nseg := 40
	for bar in 2:
		var yb := y_lo0 if bar == 0 else y_hi0
		for i in nseg:
			var u0 := lerpf(-x_in, x_in, float(i) / float(nseg))
			var u1 := lerpf(-x_in, x_in, float(i + 1) / float(nseg))
			var y0 := yb + rise * (1.0 - pow(u0 / x_in, 2.0))
			var y1 := yb + rise * (1.0 - pow(u1 / x_in, 2.0))
			_bar_seg(mt, O + S * u0 + UP * y0, O + S * u1 + UP * y1, S, D, 0.11, 0.07)
	# short vertical ties between the bars near the pillars
	for sx in [-1.0, 1.0]:
		var s2: float = sx
		for tie in [0.0, 0.6]:
			var tu: float = (x_in - 0.05 - float(tie)) * s2
			var ya := y_lo0 + rise * (1.0 - pow(tu / x_in, 2.0))
			var yb2 := y_hi0 + rise * (1.0 - pow(tu / x_in, 2.0))
			mt.obox(O + S * tu + UP * ((ya + yb2) * 0.5), S, UP, D, Vector3(0.05, (yb2 - ya) * 0.5, 0.045), C_STEEL)
	# lettering, centred on the mid-curve, following its slope
	var y_mid0 := (y_lo0 + y_hi0) * 0.5
	var lh := 0.56
	var cell := lh / 7.0
	var adv := cell * 6.2
	var total := adv * float(TEXT.length()) - cell * 1.2
	# arc-length parametrisation of the mid curve
	var samples: Array[Vector2] = []   # (u, cumulative length)
	var acc := 0.0
	var prev := Vector2(-x_in, y_mid0)
	for i in 201:
		var u := lerpf(-x_in, x_in, float(i) / 200.0)
		var p := Vector2(u, y_mid0 + rise * (1.0 - pow(u / x_in, 2.0)))
		acc += p.distance_to(prev)
		prev = p
		samples.append(Vector2(u, acc))
	var s_start := acc * 0.5 - total * 0.5
	for ci in TEXT.length():
		var ch := TEXT[ci]
		if not GLYPHS.has(ch):
			continue
		var sc := s_start + adv * float(ci) + cell * 2.5
		var uc := _u_at(samples, acc - sc)   # reading direction is -S (left->right seen from the approach)
		var yc := y_mid0 + rise * (1.0 - pow(uc / x_in, 2.0))
		var slope := -2.0 * rise * uc / (x_in * x_in)
		var tang := -(S + UP * slope).normalized()
		var nrm := tang.cross(D).normalized()     # letter "up"
		if nrm.y < 0.0:
			nrm = -nrm
		var rows: Array = GLYPHS[ch]
		for r in 7:
			var row: String = rows[r]
			var cx := 0
			while cx < 5:
				if row[cx] != "1":
					cx += 1
					continue
				var c0 := cx
				while cx < 5 and row[cx] == "1":
					cx += 1
				var x_mid := (float(c0 + cx) * 0.5 - 2.5) * cell
				var y_mid := (3.0 - float(r)) * cell
				var cen := O + S * uc + UP * yc + tang * x_mid + nrm * y_mid
				mt.obox(cen, tang, nrm, D, Vector3(float(cx - c0) * cell * 0.5 + 0.004, cell * 0.5 + 0.004, 0.035), C_STEEL)

	# --- meshes
	var matte := StandardMaterial3D.new()
	matte.vertex_color_use_as_albedo = true
	matte.vertex_color_is_srgb = true
	matte.roughness = 0.88
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true
	metal.metallic = 0.25
	metal.roughness = 0.6
	var glass := StandardMaterial3D.new()
	glass.vertex_color_use_as_albedo = true
	glass.vertex_color_is_srgb = true
	glass.roughness = 0.15
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.80, 0.50)
	glass.emission_energy_multiplier = 0.9
	for pair in [[mb, matte, "Stone"], [mt, metal, "Steel"], [mg, glass, "Lantern"]]:
		var b: SB = pair[0]
		var mi := MeshInstance3D.new()
		mi.name = "GatewayArch%s" % pair[2]
		mi.mesh = b.commit(pair[1])
		root.add_child(mi)
	if mb.col.size() > 0:
		var tm := ConcavePolygonShape3D.new()
		tm.backface_collision = true
		tm.set_faces(mb.col)
		var cs2 := CollisionShape3D.new()
		cs2.name = "Beds"
		cs2.shape = tm
		cols_root.add_child(cs2)
	root.add_child(cols_root)
	root.set_meta("tri_count", (mb.v.size() + mt.v.size() + mg.v.size()) / 3)
	root.set_meta("base_y", g)
	return root


static func _u_at(samples: Array[Vector2], s: float) -> float:
	for i in range(1, samples.size()):
		if samples[i].y >= s:
			var a := samples[i - 1]
			var b := samples[i]
			var t := 0.0 if b.y - a.y < 1e-6 else (s - a.y) / (b.y - a.y)
			return lerpf(a.x, b.x, t)
	return samples[samples.size() - 1].x


## Flat steel bar segment between two points on the arch curve (section h tall x t deep).
static func _bar_seg(mt: SB, a: Vector3, b: Vector3, _S: Vector3, D: Vector3, h: float, t: float) -> void:
	var tang := (b - a).normalized()
	var up := tang.cross(D).normalized()
	if up.y < 0.0:
		up = -up
	var cen := (a + b) * 0.5
	mt.obox(cen, tang, up, D, Vector3(a.distance_to(b) * 0.5 + 0.01, h * 0.5, t * 0.5), C_STEEL)
