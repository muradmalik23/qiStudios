class_name BellTowerBuilder
extends RefCounted
## Purdue Bell Tower (1995) landmark builder — MAP team contract (docs/pve/map/PLAN.md §5, LANDMARK_BRIEF.md).
##
## `static func build(bldg: Dictionary = {}) -> Node3D`
##   * bldg = campus_osm.json building dict for OSM way/301837711 (footprint_xz, center_xz, height_m, base_y,
##     ground_min_y ...). The returned root ("BellTowerHero") sits at the world origin; all children are in WORLD
##     coordinates (Bell Tower frame, +X east, +Z south). The model is fitted to the real OSM footprint
##     (5.39 m square shaft, rotated ~49 deg) and the real 48.8 m height (finial tip = base_y + height_m).
##   * bldg = {} (legacy / TitleScreen call `build()`): same tower at the origin on y = 0 plus a 90x90 m brick
##     paver plaza so the title backdrop keeps its ground.
## Look (Commons photos bell_tower_1..3): red-brick shaft with corner pilasters, two thin limestone belt courses,
## limestone cornice, white limestone clock stage with four round white dials / black Roman numerals, open white
## belfry (round-arched opening per face, paired square posts, transom beam) with visible bronze bells, white
## cornice, steep dark maroon standing-seam pyramidal roof with white ribs and a white spire finial.
## Gameplay: Socket_PanopticonEye at (0, 50, 0) (PanopticonEyeController perch, just above the 48.8 m finial)
## with the legacy Socket_VolumetricBeam searchlight rig used by ui/TitleScreen.gd; PanopticonEyeGlowLight and
## BelfryInteriorLight (2 OmniLights total). StaticBody3D collision for shaft/clock/belfry/roof.
##
## The inner class `Kit` is a small world-space mesh kit shared by the other landmarks-a builders
## (EngineeringFountainBuilder, LoebFountainBuilder, UnfinishedPBuilder, JohnPurdueStatueBuilder) via preload.

const MaterialLibraryScript := preload("res://materials/MaterialLibrary.gd")
const TERRAIN_DATA_PATH := "res://procgen/terrain/TerrainData.gd"

const SHADER_MASONRY := "res://shaders/landmark_belltower_masonry.gdshader"
const SHADER_CLOCK := "res://shaders/landmark_belltower_clock.gdshader"

const OSM_ID := "way/301837711"
const WORLD_POSITION: Vector3 = Vector3(0.0, 0.0, 0.0)
const PANOPTICON_EYE_POS: Vector3 = Vector3(0.0, 50.0, 0.0)
const PLAZA_TOP_Y: float = 0.025
const PLAZA_HALF_EXTENT: float = 45.0
const DEFAULT_HEIGHT_M: float = 48.8
const DEFAULT_SIDE_M: float = 5.39
const DEFAULT_FOOTPRINT: Array = [[3.81, 0.26], [-0.26, 3.8], [-3.81, -0.26], [0.26, -3.8]]
const SPIRE_H: float = 2.4
# Entrance: a door in the +X shaft face (the face the InteriorBellTowerAnvil portal BELL_portal_1 points out of)
# opening onto a hollow cavity where the interior's entrance stair descends below grade.
const DOOR_HALF_W: float = 0.80
const DOOR_H: float = 2.60
const CAVITY_HALF_W: float = 1.10
const CAVITY_CEIL_Y: float = 3.0
const WALL_T: float = 0.35
const PLINTH_H: float = 0.50
const TERRAIN_HOLE_HALF: Vector2 = Vector2(2.35, 1.05)  # tower-local x/z half extents of the stairwell hole

# Volumetric Panopticon searchlight frustum (legacy TitleScreen contract)
const BEAM_START_Z: float = -0.85
const BEAM_LENGTH: float = 120.0
const BEAM_APEX_RADIUS: float = 0.60
const BEAM_FAR_RADIUS: float = 17.5
const BEAM_PITCH_DEG: float = -17.0
const BEAM_INITIAL_YAW_DEG: float = -125.0
const BEAM_RADIAL_SEGS: int = 32
const BEAM_AXIAL_RINGS: int = 6


# ==============================================================================
# Mesh kit (shared by landmarks-a builders)
# ==============================================================================

class Kit:
	extends RefCounted
	var tools: Dictionary = {}
	var xf: Transform3D = Transform3D.IDENTITY
	var color: Color = Color(1, 1, 1, 1)
	var tris: int = 0

	func st(key: String) -> SurfaceTool:
		if not tools.has(key):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = s
		return tools[key] as SurfaceTool

	static func auto_uv(p: Vector3, n: Vector3) -> Vector2:
		if absf(n.y) > 0.7:
			return Vector2(p.x, p.z)
		var t := Vector3(-n.z, 0.0, n.x)
		var l := t.length()
		if l < 1e-5:
			return Vector2(p.x, -p.y)
		t /= l
		return Vector2(p.dot(t), -p.y)

	func _v(s: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2) -> void:
		s.set_color(color)
		s.set_uv(uv)
		s.set_normal((xf.basis * n).normalized())
		s.add_vertex(xf * p)

	## Triangle in LOCAL kit space; auto-oriented so the front face agrees with the supplied normals.
	func tri(key: String, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
			ua: Vector2, ub: Vector2, uc: Vector2) -> void:
		var cr: Vector3 = (b - a).cross(c - a)
		if cr.dot(na + nb + nc) < 0.0:
			var tp := b
			b = c
			c = tp
			var tn := nb
			nb = nc
			nc = tn
			var tu := ub
			ub = uc
			uc = tu
		var s := st(key)
		# Godot front faces are clockwise as seen from the front: emit a, c, b.
		_v(s, a, na, ua)
		_v(s, c, nc, uc)
		_v(s, b, nb, ub)
		tris += 1

	## Flat convex polygon (local). n_out = rough outward direction (sign decides front side).
	func face(key: String, pts: Array, n_out: Vector3, uvs: Array = []) -> void:
		var n := Vector3.ZERO
		var cnt := pts.size()
		if cnt < 3:
			return
		for i in range(cnt):
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[(i + 1) % cnt]
			n.x += (p0.y - p1.y) * (p0.z + p1.z)
			n.y += (p0.z - p1.z) * (p0.x + p1.x)
			n.z += (p0.x - p1.x) * (p0.y + p1.y)
		if n.length() < 1e-9:
			return
		n = n.normalized()
		if n_out != Vector3.ZERO and n.dot(n_out) < 0.0:
			n = -n
		var has_uv := uvs.size() == cnt
		var p_0: Vector3 = pts[0]
		var u0: Vector2 = uvs[0] if has_uv else auto_uv(p_0, n)
		for i in range(1, cnt - 1):
			var pa: Vector3 = pts[i]
			var pb: Vector3 = pts[i + 1]
			var ua: Vector2 = uvs[i] if has_uv else auto_uv(pa, n)
			var ub: Vector2 = uvs[i + 1] if has_uv else auto_uv(pb, n)
			tri(key, p_0, pa, pb, n, n, n, u0, ua, ub)

	func quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n_out: Vector3) -> void:
		face(key, [a, b, c, d], n_out)

	## Oriented box: centre c, full size, local basis (orthonormal).
	func box(key: String, c: Vector3, size: Vector3, bas: Basis = Basis.IDENTITY, skip_bottom: bool = false) -> void:
		var hx := bas.x * (size.x * 0.5)
		var hy := bas.y * (size.y * 0.5)
		var hz := bas.z * (size.z * 0.5)
		var p := [
			c - hx - hy - hz, c + hx - hy - hz, c + hx - hy + hz, c - hx - hy + hz,
			c - hx + hy - hz, c + hx + hy - hz, c + hx + hy + hz, c - hx + hy + hz,
		]
		face(key, [p[1], p[2], p[6], p[5]], bas.x)
		face(key, [p[0], p[4], p[7], p[3]], -bas.x)
		face(key, [p[4], p[5], p[6], p[7]], bas.y)
		if not skip_bottom:
			face(key, [p[0], p[3], p[2], p[1]], -bas.y)
		face(key, [p[3], p[7], p[6], p[2]], bas.z)
		face(key, [p[0], p[1], p[5], p[4]], -bas.z)

	## Axis-aligned box from min/max corners (local).
	func box_mm(key: String, mn: Vector3, mx: Vector3, skip_bottom: bool = false) -> void:
		box(key, (mn + mx) * 0.5, mx - mn, Basis.IDENTITY, skip_bottom)

	## Box beam between two points (local) with width w (side) and height h (up).
	func beam(key: String, a: Vector3, b: Vector3, w: float, h: float, up: Vector3 = Vector3.UP) -> void:
		var d := b - a
		var l := d.length()
		if l < 1e-5:
			return
		var z := d / l
		var x := up.cross(z)
		if x.length() < 1e-4:
			x = Vector3.RIGHT.cross(z)
		x = x.normalized()
		var y := z.cross(x).normalized()
		box(key, (a + b) * 0.5, Vector3(w, h, l), Basis(x, y, z))

	## Lathe (surface of revolution) around local vertical axis through c. prof = (r, y) points; the outward
	## normal of segment (p0->p1) is (dy, -dr) — list outer surfaces bottom->top, inner surfaces top->bottom.
	func lathe(key: String, c: Vector3, prof: PackedVector2Array, segs: int, smooth_deg: float = 50.0,
			a0: float = 0.0, a1: float = TAU) -> void:
		var np := prof.size()
		if np < 2:
			return
		var segn: Array[Vector2] = []
		for i in range(np - 1):
			var t := prof[i + 1] - prof[i]
			var nn := Vector2(t.y, -t.x)
			segn.append(nn.normalized() if nn.length() > 1e-7 else Vector2(1, 0))
		var cos_lim := cos(deg_to_rad(smooth_deg))
		var vlen := PackedFloat32Array()
		vlen.resize(np)
		vlen[0] = 0.0
		for i in range(1, np):
			vlen[i] = vlen[i - 1] + (prof[i] - prof[i - 1]).length()
		for i in range(np - 1):
			var n0: Vector2 = segn[i]
			var n1: Vector2 = segn[i]
			if i > 0 and segn[i - 1].dot(segn[i]) > cos_lim:
				n0 = (segn[i - 1] + segn[i]).normalized()
			if i < np - 2 and segn[i + 1].dot(segn[i]) > cos_lim:
				n1 = (segn[i + 1] + segn[i]).normalized()
			var pa := prof[i]
			var pb := prof[i + 1]
			if pa.x < 1e-6 and pb.x < 1e-6:
				continue
			for j in range(segs):
				var t0 := a0 + (a1 - a0) * float(j) / float(segs)
				var t1 := a0 + (a1 - a0) * float(j + 1) / float(segs)
				var d0 := Vector3(cos(t0), 0.0, sin(t0))
				var d1 := Vector3(cos(t1), 0.0, sin(t1))
				var p00 := c + d0 * pa.x + Vector3(0, pa.y, 0)
				var p01 := c + d1 * pa.x + Vector3(0, pa.y, 0)
				var p10 := c + d0 * pb.x + Vector3(0, pb.y, 0)
				var p11 := c + d1 * pb.x + Vector3(0, pb.y, 0)
				var nn00 := d0 * n0.x + Vector3(0, n0.y, 0)
				var nn01 := d1 * n0.x + Vector3(0, n0.y, 0)
				var nn10 := d0 * n1.x + Vector3(0, n1.y, 0)
				var nn11 := d1 * n1.x + Vector3(0, n1.y, 0)
				var rr := maxf(maxf(pa.x, pb.x), 0.05)
				var uv00 := Vector2(t0 * rr, vlen[i])
				var uv01 := Vector2(t1 * rr, vlen[i])
				var uv10 := Vector2(t0 * rr, vlen[i + 1])
				var uv11 := Vector2(t1 * rr, vlen[i + 1])
				if pa.x > 1e-6:
					tri(key, p00, p01, p11, nn00, nn01, nn11, uv00, uv01, uv11)
				if pb.x > 1e-6:
					tri(key, p00, p11, p10, nn00, nn11, nn10, uv00, uv11, uv10)
				elif pa.x > 1e-6:
					pass

	func cylinder(key: String, c_bottom: Vector3, r0: float, r1: float, h: float, segs: int,
			cap_top: bool = true, cap_bottom: bool = false) -> void:
		var prof := PackedVector2Array()
		if cap_bottom:
			prof.append(Vector2(0.0, 0.0))
		prof.append(Vector2(r0, 0.0))
		prof.append(Vector2(r1, h))
		if cap_top:
			prof.append(Vector2(0.0, h))
		lathe(key, c_bottom, prof, segs, 10.0)

	## Flat disc with UV in [0,1]^2 (u along `right`, v down) — for dials / water surfaces.
	func disc(key: String, c: Vector3, n: Vector3, right: Vector3, r: float, segs: int) -> void:
		var up := n.cross(right).normalized()
		var rt := right.normalized()
		for j in range(segs):
			var t0 := TAU * float(j) / float(segs)
			var t1 := TAU * float(j + 1) / float(segs)
			var q0 := Vector2(cos(t0), sin(t0))
			var q1 := Vector2(cos(t1), sin(t1))
			var p0 := c + (rt * q0.x + up * q0.y) * r
			var p1 := c + (rt * q1.x + up * q1.y) * r
			tri(key, c, p0, p1, n, n, n, Vector2(0.5, 0.5),
				Vector2(0.5 + q0.x * 0.5, 0.5 - q0.y * 0.5), Vector2(0.5 + q1.x * 0.5, 0.5 - q1.y * 0.5))

	## Planar annulus (ring) facing n, UV metres in plane.
	func annulus(key: String, c: Vector3, r_in: float, r_out: float, y: float, segs: int, n_up: bool = true) -> void:
		var n := Vector3.UP if n_up else Vector3.DOWN
		for j in range(segs):
			var t0 := TAU * float(j) / float(segs)
			var t1 := TAU * float(j + 1) / float(segs)
			var d0 := Vector3(cos(t0), 0, sin(t0))
			var d1 := Vector3(cos(t1), 0, sin(t1))
			face(key, [c + d0 * r_in + Vector3(0, y, 0), c + d0 * r_out + Vector3(0, y, 0),
				c + d1 * r_out + Vector3(0, y, 0), c + d1 * r_in + Vector3(0, y, 0)], n)

	## Extrude a 2D polygon (u,v) laid in the plane origin + u*ax_u + v*ax_v, thickness along -n by depth.
	## Front faces +n. Concave polygons OK (triangulated). Side walls for every edge.
	func extrude(key: String, poly: PackedVector2Array, origin: Vector3, ax_u: Vector3, ax_v: Vector3,
			n: Vector3, depth: float, sides: bool = true) -> void:
		var idx := Geometry2D.triangulate_polygon(poly)
		if idx.is_empty():
			return
		var back := -n * depth
		for k in range(0, idx.size(), 3):
			var q0 := poly[idx[k]]
			var q1 := poly[idx[k + 1]]
			var q2 := poly[idx[k + 2]]
			var a := origin + ax_u * q0.x + ax_v * q0.y
			var b := origin + ax_u * q1.x + ax_v * q1.y
			var cc := origin + ax_u * q2.x + ax_v * q2.y
			tri(key, a, b, cc, n, n, n, Vector2(q0.x, -q0.y), Vector2(q1.x, -q1.y), Vector2(q2.x, -q2.y))
			tri(key, a + back, b + back, cc + back, -n, -n, -n,
				Vector2(-q0.x, -q0.y), Vector2(-q1.x, -q1.y), Vector2(-q2.x, -q2.y))
		if not sides:
			return
		var area := 0.0
		var cnt := poly.size()
		for i in range(cnt):
			var p0 := poly[i]
			var p1 := poly[(i + 1) % cnt]
			area += p0.x * p1.y - p1.x * p0.y
		var sgn := 1.0 if area > 0.0 else -1.0
		for i in range(cnt):
			var p0 := poly[i]
			var p1 := poly[(i + 1) % cnt]
			var e := p1 - p0
			var o2 := Vector2(e.y, -e.x) * sgn  # outward for CCW (area>0)
			var o3 := (ax_u * o2.x + ax_v * o2.y).normalized()
			var a := origin + ax_u * p0.x + ax_v * p0.y
			var b := origin + ax_u * p1.x + ax_v * p1.y
			face(key, [a, b, b + back, a + back], o3)

	func commit(parent: Node3D, prefix: String, mats: Dictionary, shadows: bool = true) -> int:
		var total := 0
		for key: String in tools.keys():
			var s: SurfaceTool = tools[key]
			s.index()
			s.generate_tangents()
			var mesh := s.commit()
			if mesh == null or mesh.get_surface_count() == 0:
				continue
			var mi := MeshInstance3D.new()
			mi.name = prefix + "_" + key
			mi.mesh = mesh
			var m: Material = mats.get(key) as Material
			if m != null:
				mi.material_override = m
			if not shadows:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
			total += mesh.surface_get_array_len(0) if mesh.get_surface_count() > 0 else 0
		return tris

	# --- collision helpers (world transform `wxf` applied to local shapes) ---
	static func make_body(parent: Node3D, body_name: String) -> StaticBody3D:
		var body := StaticBody3D.new()
		body.name = body_name
		body.collision_layer = 1
		body.collision_mask = 0
		parent.add_child(body)
		return body

	static func col_box(body: StaticBody3D, wxf: Transform3D, c: Vector3, size: Vector3,
			bas: Basis = Basis.IDENTITY) -> void:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(maxf(size.x, 0.02), maxf(size.y, 0.02), maxf(size.z, 0.02))
		cs.shape = sh
		cs.transform = wxf * Transform3D(bas, c)
		body.add_child(cs)

	static func col_convex(body: StaticBody3D, wxf: Transform3D, pts: PackedVector3Array) -> void:
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		var wp := PackedVector3Array()
		for p in pts:
			wp.append(wxf * p)
		sh.points = wp
		cs.shape = sh
		body.add_child(cs)

	static func col_cyl(body: StaticBody3D, wxf: Transform3D, c_bottom: Vector3, r: float, h: float) -> void:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = r
		sh.height = h
		cs.shape = sh
		cs.transform = wxf * Transform3D(Basis.IDENTITY, c_bottom + Vector3(0, h * 0.5, 0))
		body.add_child(cs)


# ==============================================================================
# Shared static utilities (used by the other landmarks-a builders too)
# ==============================================================================

static func ground_y(x: float, z: float, fallback: float = 0.0) -> float:
	if ResourceLoader.exists(TERRAIN_DATA_PATH):
		var td: Script = load(TERRAIN_DATA_PATH)
		if td != null and bool(td.call(&"ensure_loaded")):
			return float(td.call(&"height_at", x, z))
	return fallback


## (min, max) ground Y under a circle (samples centre + 2 rings).
static func ground_min_max_circle(cx: float, cz: float, r: float, fallback: float = 0.0) -> Vector2:
	var mn := INF
	var mx := -INF
	var any := false
	if ResourceLoader.exists(TERRAIN_DATA_PATH):
		var td: Script = load(TERRAIN_DATA_PATH)
		if td != null and bool(td.call(&"ensure_loaded")):
			any = true
			for ring: float in [0.0, 0.5, 1.0]:
				var n := 1 if ring == 0.0 else 12
				for k in range(n):
					var a := TAU * float(k) / float(n)
					var h := float(td.call(&"height_at", cx + cos(a) * r * ring, cz + sin(a) * r * ring))
					mn = minf(mn, h)
					mx = maxf(mx, h)
	if not any:
		return Vector2(fallback, fallback)
	return Vector2(mn, mx)


static func extra_pos(bldg: Dictionary, default_xz: Vector2) -> Vector2:
	var p: Variant = bldg.get("pos", null)
	if p is Vector3:
		return Vector2((p as Vector3).x, (p as Vector3).z)
	if p is Vector2:
		return p as Vector2
	if p is Array and (p as Array).size() >= 2:
		var a := p as Array
		if a.size() >= 3:
			return Vector2(float(a[0]), float(a[2]))
		return Vector2(float(a[0]), float(a[1]))
	var c: Variant = bldg.get("center_xz", null)
	if c is Array and (c as Array).size() >= 2:
		return Vector2(float(c[0]), float(c[1]))
	if c is Vector2:
		return c as Vector2
	return default_xz


static func shader_mat(path: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if ResourceLoader.exists(path):
		m.shader = load(path) as Shader
	for k: String in params.keys():
		m.set_shader_parameter(k, params[k])
	return m


static func std_mat(col: Color, metallic: float, rough: float, emission: Color = Color(0, 0, 0, 1),
		e_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	if e_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = e_energy
	return m


static func bronze_mat() -> StandardMaterial3D:
	# weathered statuary bronze (brown with slight green-black patina)
	var m := std_mat(Color(0.30, 0.20, 0.12), 0.85, 0.42)
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.6
	return m


static func _footprint_points(bldg: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var fp: Variant = bldg.get("footprint_xz", null)
	if fp is PackedVector2Array:
		for v in (fp as PackedVector2Array):
			out.append(v)
	elif fp is Array:
		for e in (fp as Array):
			if e is Vector2:
				out.append(e as Vector2)
			elif e is Array and (e as Array).size() >= 2:
				out.append(Vector2(float(e[0]), float(e[1])))
	if out.size() > 1 and out[0].distance_to(out[out.size() - 1]) < 0.01:
		out.remove_at(out.size() - 1)
	return out


# ==============================================================================
# Bell Tower
# ==============================================================================

static func build_bell_tower() -> Node3D:
	return build()


static func build(bldg: Dictionary = {}) -> Node3D:
	var legacy_mode := bldg.is_empty()
	var root := Node3D.new()
	root.name = "BellTowerHero"

	# ---- fit to footprint ----
	var fp := _footprint_points(bldg)
	if fp.size() < 3:
		fp.clear()
		for e in DEFAULT_FOOTPRINT:
			fp.append(Vector2(float(e[0]), float(e[1])))
	var centre := Vector2.ZERO
	for v in fp:
		centre += v
	centre /= float(fp.size())
	var cz: Variant = bldg.get("center_xz", null)
	if cz is Array and (cz as Array).size() >= 2:
		centre = Vector2(float(cz[0]), float(cz[1]))
	var side := 0.0
	for i in range(fp.size()):
		side += fp[i].distance_to(fp[(i + 1) % fp.size()])
	side /= float(fp.size())
	if fp.size() != 4 or side < 3.0 or side > 9.0:
		side = DEFAULT_SIDE_M
	var e0 := fp[1] - fp[0]
	var ang := fposmod(atan2(e0.y, e0.x), PI * 0.5)
	var height_m := float(bldg.get("height_m", DEFAULT_HEIGHT_M))
	if height_m < 30.0 or height_m > 70.0:
		height_m = DEFAULT_HEIGHT_M

	var g_min: float
	var base_y: float
	if legacy_mode:
		g_min = 0.0
		base_y = 0.0
	else:
		var g := ground_y(centre.x, centre.y, float(bldg.get("base_y", 0.0)))
		g_min = float(bldg.get("ground_min_y", g))
		var g_max := float(bldg.get("ground_max_y", g))
		base_y = float(bldg.get("base_y", g_min + clampf(g_max - g_min, 0.0, 0.6)))

	var wxf := Transform3D(Basis(Vector3.UP, -ang), Vector3(centre.x, base_y, centre.y))
	var k := Kit.new()
	k.xf = wxf
	var body := Kit.make_body(root, "BellTowerStaticBody")

	var hw := side * 0.5
	var foot := (g_min - 0.45) - base_y  # local y of foundation bottom
	# Vertical stack (local y above base_y), finial tip at height_m (proportions measured on bell_tower_1.jpg).
	var H := height_m
	var apex_y := H - SPIRE_H         # roof apex / spire base
	var R0 := apex_y - 4.6            # roof eave line
	var BE := R0 - 0.55               # belfry entablature top / cornice base
	var BS := BE - 1.35               # arch springing line
	var B0 := BS - 3.9                # belfry floor (top of clock stage)
	var C1 := B0
	var C0 := C1 - 4.3                # clock stage bottom
	var SH := C0 - 0.45               # brick shaft top

	_tower_base(k, body, wxf, hw, foot)
	_tower_shaft(k, body, wxf, hw, SH)
	_tower_clock_stage(k, body, wxf, hw, C0, C1)
	_tower_belfry(k, body, wxf, hw, B0, BS, BE)
	_tower_roof(k, body, wxf, hw, BE, R0, apex_y)
	if not legacy_mode:
		# Polygon (world XZ) where terrain collision/render must be holed so the entrance stairwell under the
		# tower is reachable (docs/pve/requests/map_to_terrain_belltower_hole.md).
		var hole := PackedVector2Array()
		for q: Vector2 in [Vector2(-TERRAIN_HOLE_HALF.x, -TERRAIN_HOLE_HALF.y), Vector2(TERRAIN_HOLE_HALF.x, -TERRAIN_HOLE_HALF.y),
				Vector2(TERRAIN_HOLE_HALF.x, TERRAIN_HOLE_HALF.y), Vector2(-TERRAIN_HOLE_HALF.x, TERRAIN_HOLE_HALF.y)]:
			var w := wxf * Vector3(q.x, 0.0, q.y)
			hole.append(Vector2(w.x, w.z))
		root.set_meta(&"terrain_hole_xz", hole)

	var mats := {
		"brick": shader_mat(SHADER_MASONRY, {"mode": 0}),
		"stone": shader_mat(SHADER_MASONRY, {"mode": 1, "block_size": Vector2(1.35, 0.68),
			"stone_col": Color(0.80, 0.77, 0.70), "stone_col2": Color(0.72, 0.69, 0.62)}),
		"white": shader_mat(SHADER_MASONRY, {"mode": 1, "block_size": Vector2(1.6, 0.9), "joint_w": 0.004,
			"stone_col": Color(0.90, 0.89, 0.86), "stone_col2": Color(0.84, 0.83, 0.79), "bump_strength": 0.6}),
		"clock": shader_mat(SHADER_CLOCK, {}),
		"roof": std_mat(Color(0.34, 0.09, 0.09), 0.0, 0.6),  # dark maroon standing-seam metal (red in sun, near-black in shade: bell_tower_2/3)
		"metal": std_mat(Color(0.05, 0.05, 0.055), 0.6, 0.45),
		"bronze": bronze_mat(),
		"wood": std_mat(Color(0.20, 0.15, 0.11), 0.0, 0.85),
	}
	if legacy_mode:
		_title_plaza(root)
	k.commit(root, "BellTower", mats)

	_build_panopticon_beam_rig(root)
	_build_lights(root, wxf, BS, B0)

	var bt := wxf * Vector3(0, BE - 0.9, 0)
	_add_marker(root, "Socket_BelfryCentre", bt)
	_add_marker(root, "Socket_UnderArchTrigger", wxf * Vector3(0, 2.0, 0))
	_add_marker(root, "Socket_BossSpawn", Vector3(centre.x, base_y, centre.y + 34.0))
	root.set_meta(&"osm_id", OSM_ID)
	root.set_meta(&"tri_count", k.tris)
	root.set_meta(&"finial_top_y", base_y + H)
	return root


static func _add_marker(parent: Node3D, n: String, p: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.name = n
	m.position = p
	parent.add_child(m)
	return m


static func _tower_base(k: Kit, body: StaticBody3D, wxf: Transform3D, hw: float, foot: float) -> void:
	# The real tower rises straight out of the brick plaza: only a low (~0.5 m) limestone plinth course with a
	# small set-back cap. The plinth is a ring (the shaft core sits inside it) broken on the +X face for the door.
	var o1 := hw + 0.10
	var o2 := hw + 0.05
	var inner := hw - 0.30
	var tiers := [[o1, foot, PLINTH_H - 0.10], [o2, PLINTH_H - 0.10, PLINTH_H]]
	for ti in range(tiers.size()):
		var tr: Array = tiers[ti]
		var o := float(tr[0])
		var y0 := float(tr[1])
		var y1 := float(tr[2])
		var sb := ti == 0
		var pieces: Array = [
			[Vector3(-o, y0, -o), Vector3(o, y1, -inner)],                   # -Z strip
			[Vector3(-o, y0, inner), Vector3(o, y1, o)],                     # +Z strip
			[Vector3(-o, y0, -inner), Vector3(-inner, y1, inner)],           # -X strip
			[Vector3(inner, y0, -inner), Vector3(o, y1, -DOOR_HALF_W)],      # +X strip (door split)
			[Vector3(inner, y0, DOOR_HALF_W), Vector3(o, y1, inner)],
		]
		for pc: Array in pieces:
			var mn: Vector3 = pc[0]
			var mx: Vector3 = pc[1]
			k.box_mm("stone", mn, mx, sb)
			Kit.col_box(body, wxf, (mn + mx) * 0.5, mx - mn)
	# bronze dedication plaque on the +Z face
	k.box("bronze", Vector3(0, 1.75, hw + 0.03), Vector3(0.62, 0.46, 0.04))
	# walkable floor in the door gap (flush with the plaza) + a thin grade apron around the tower so the player
	# never falls where the terrain is holed for the stairwell (terrain hole cells reach ~2 m beyond the shaft).
	# limestone door sill spanning the plinth gap from the interior threshold out over the plaza edge (hides the
	# terrain strip between plaza and threshold); walkable, 4 cm proud of grade
	var sill_mn := Vector3(hw - 0.40, -0.30, -DOOR_HALF_W)
	var sill_mx := Vector3(hw + 0.12, 0.04, DOOR_HALF_W)
	k.box_mm("stone", sill_mn, sill_mx, true)
	Kit.col_box(body, wxf, (sill_mn + sill_mx) * 0.5, sill_mx - sill_mn)
	var ap0 := o1
	var ap1 := hw + 2.5
	var apron: Array = [
		[Vector3(-ap1, -0.10, -ap1), Vector3(ap1, 0.02, -ap0)],
		[Vector3(-ap1, -0.10, ap0), Vector3(ap1, 0.02, ap1)],
		[Vector3(-ap1, -0.10, -ap0), Vector3(-ap0, 0.02, ap0)],
		[Vector3(ap0, -0.10, -ap0), Vector3(ap1, 0.02, ap0)],
	]
	for pc2: Array in apron:
		var mn2: Vector3 = pc2[0]
		var mx2: Vector3 = pc2[1]
		Kit.col_box(body, wxf, (mn2 + mx2) * 0.5, mx2 - mn2)


static func _tower_shaft(k: Kit, body: StaticBody3D, wxf: Transform3D, hw: float, SH: float) -> void:
	var y0 := PLINTH_H - 0.08
	var pil := 0.78          # corner pilaster width
	var rec := 0.07          # panel recess
	var wi := hw - rec
	var cw := CAVITY_HALF_W
	var fx := hw - WALL_T    # inner face of the front (+X, door) wall
	var bx := -hw + WALL_T   # inner face of the back wall
	var cy := CAVITY_CEIL_Y
	var top_lo := cy + 0.20
	# lower core: hollow around the entrance cavity (|z| < cw, bx < x < fx, y < cy) with the door in the +X face
	var low_pieces: Array = [
		[Vector3(-wi, -0.30, -wi), Vector3(wi, top_lo, -cw)],
		[Vector3(-wi, -0.30, cw), Vector3(wi, top_lo, wi)],
		[Vector3(-wi, -0.30, -cw), Vector3(bx, top_lo, cw)],
		[Vector3(fx, -0.30, -cw), Vector3(wi, top_lo, -DOOR_HALF_W)],
		[Vector3(fx, -0.30, DOOR_HALF_W), Vector3(wi, top_lo, cw)],
		[Vector3(fx, DOOR_H, -DOOR_HALF_W), Vector3(wi, top_lo, DOOR_HALF_W)],
		[Vector3(bx, cy, -cw), Vector3(fx, top_lo, cw)],
	]
	for pc: Array in low_pieces:
		var mn: Vector3 = pc[0]
		var mx: Vector3 = pc[1]
		k.box_mm("brick", mn, mx)
		# colliders reach the pilaster face (hw) on the outside
		var cmn := Vector3(mn.x if mn.x > -wi + 0.001 else -hw, mn.y, mn.z if mn.z > -wi + 0.001 else -hw)
		var cmx := Vector3(mx.x if mx.x < wi - 0.001 else hw, mx.y, mx.z if mx.z < wi - 0.001 else hw)
		Kit.col_box(body, wxf, (cmn + cmx) * 0.5, cmx - cmn)
	# upper (solid) recessed brick core
	k.box_mm("brick", Vector3(-wi, top_lo, -wi), Vector3(wi, SH, wi), true)
	# corner pilasters (full height)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var mn := Vector3(minf(sx * hw, sx * (hw - pil)), y0, minf(sz * hw, sz * (hw - pil)))
			var mx := Vector3(maxf(sx * hw, sx * (hw - pil)), SH, maxf(sz * hw, sz * (hw - pil)))
			k.box_mm("brick", mn, mx, true)
	# limestone door surround on the +X face (jambs + head)
	for sj: float in [-1.0, 1.0]:
		var j0 := sj * DOOR_HALF_W
		var j1 := sj * (DOOR_HALF_W + 0.20)
		k.box_mm("stone", Vector3(wi - 0.02, PLINTH_H - 0.10, minf(j0, j1)), Vector3(hw + 0.04, DOOR_H, maxf(j0, j1)))
	k.box_mm("stone", Vector3(wi - 0.02, DOOR_H, -DOOR_HALF_W - 0.26), Vector3(hw + 0.06, DOOR_H + 0.32, DOOR_HALF_W + 0.26))
	# door reveal lining (stone soffit/jamb faces through the wall thickness)
	k.box_mm("stone", Vector3(fx, DOOR_H - 0.04, -DOOR_HALF_W), Vector3(wi, DOOR_H, DOOR_HALF_W))
	# two thin limestone belt courses + stone pads on the pilasters above each
	var belts := [SH - 7.0, 6.2]
	for by: float in belts:
		k.box_mm("stone", Vector3(-hw - 0.09, by, -hw - 0.09), Vector3(hw + 0.09, by + 0.26, hw + 0.09))
		for s in range(4):
			var bas := Basis(Vector3.UP, s * PI * 0.5)
			for side_sign: float in [-1.0, 1.0]:
				var c := bas * Vector3(side_sign * (hw - pil * 0.5), by + 0.26 + 0.17, hw + 0.012)
				k.box("stone", c, Vector3(pil - 0.04, 0.34, 0.03), bas)
		# small keystone pad in the middle of each face below the belt
		for s in range(4):
			var bas2 := Basis(Vector3.UP, s * PI * 0.5)
			k.box("stone", bas2 * Vector3(0, by - 0.16, hw - rec + 0.015), Vector3(0.9, 0.32, 0.03), bas2)
	# limestone cornice (two projecting tiers) at shaft top
	k.box_mm("stone", Vector3(-hw - 0.08, SH - 0.32, -hw - 0.08), Vector3(hw + 0.08, SH, hw + 0.08))
	k.box_mm("stone", Vector3(-hw - 0.2, SH, -hw - 0.2), Vector3(hw + 0.2, SH + 0.22, hw + 0.2))
	k.box_mm("stone", Vector3(-hw - 0.12, SH + 0.22, -hw - 0.12), Vector3(hw + 0.12, SH + 0.45, hw + 0.12))
	Kit.col_box(body, wxf, Vector3(0, (top_lo + SH + 0.45) * 0.5, 0), Vector3(hw * 2.0, SH + 0.45 - top_lo, hw * 2.0))


static func _tower_clock_stage(k: Kit, body: StaticBody3D, wxf: Transform3D, hw: float, C0: float, C1: float) -> void:
	var hc := hw - 0.14
	var y0 := C0 + 0.45 - 0.45  # = C0 (cornice already covers C0-0.45..C0)
	# core block (white limestone)
	k.box_mm("white", Vector3(-hc + 0.06, y0, -hc + 0.06), Vector3(hc - 0.06, C1 - 0.36, hc - 0.06), true)
	# corner piers (slightly proud)
	var cp := 0.62
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var mn := Vector3(minf(sx * hc, sx * (hc - cp)), y0, minf(sz * hc, sz * (hc - cp)))
			var mx := Vector3(maxf(sx * hc, sx * (hc - cp)), C1 - 0.36, maxf(sz * hc, sz * (hc - cp)))
			k.box_mm("white", mn, mx, true)
	# base sill band + top band
	k.box_mm("white", Vector3(-hc - 0.04, y0, -hc - 0.04), Vector3(hc + 0.04, y0 + 0.22, hc + 0.04), true)
	k.box_mm("white", Vector3(-hc - 0.07, C1 - 0.36, -hc - 0.07), Vector3(hc + 0.07, C1 - 0.12, hc + 0.07))
	k.box_mm("white", Vector3(-hc - 0.12, C1 - 0.12, -hc - 0.12), Vector3(hc + 0.12, C1, hc + 0.12))
	# dials, plaques and the projecting sill boxes, one set per face
	var dial_r := 0.85
	var dial_y := C0 + (C1 - C0) * 0.58
	var face_d := hc - 0.06
	for s in range(4):
		var bas := Basis(Vector3.UP, s * PI * 0.5)
		var n := bas * Vector3(0, 0, 1)
		var rt := bas * Vector3(1, 0, 0)
		# dark bezel ring (short cylinder on its side) + dial
		var c := bas * Vector3(0, dial_y, face_d)
		var bz := Basis(rt, n, rt.cross(n) * -1.0)
		_ring_bezel(k, c, n, rt, dial_r, 0.07, 0.06)
		k.disc("clock", c + n * 0.045, n, rt, dial_r - 0.005, 40)
		# recessed name plaque under the dial
		k.box("white", bas * Vector3(0, C0 + 0.72, face_d + 0.015), Vector3(0.95, 0.30, 0.03), bas)
		# projecting sill/louvre box (trapezoid in section)
		var sy0 := C0 + 0.22
		var sy1 := C0 + 0.48
		var w2 := 0.62
		var d0 := face_d
		var d1 := face_d + 0.34
		var pts_l := [bas * Vector3(-w2, sy0, d0), bas * Vector3(-w2, sy0, d1 - 0.12), bas * Vector3(-w2, sy1, d1), bas * Vector3(-w2, sy1, d0)]
		var pts_r := [bas * Vector3(w2, sy0, d0), bas * Vector3(w2, sy0, d1 - 0.12), bas * Vector3(w2, sy1, d1), bas * Vector3(w2, sy1, d0)]
		k.face("white", pts_l, -rt)
		k.face("white", pts_r, rt)
		k.face("white", [pts_l[1], pts_r[1], pts_r[2], pts_l[2]], n)
		k.face("white", [pts_l[2], pts_r[2], pts_r[3], pts_l[3]], Vector3.UP)
		k.face("white", [pts_l[0], pts_r[0], pts_r[1], pts_l[1]], Vector3.DOWN)
		var _unused := bz
	Kit.col_box(body, wxf, Vector3(0, (C0 + C1) * 0.5, 0), Vector3(hc * 2.0, C1 - C0, hc * 2.0))


static func _ring_bezel(k: Kit, c: Vector3, n: Vector3, rt: Vector3, r: float, w: float, depth: float) -> void:
	var up := n.cross(rt).normalized()
	var segs := 40
	for j in range(segs):
		var t0 := TAU * float(j) / float(segs)
		var t1 := TAU * float(j + 1) / float(segs)
		var d0 := rt * cos(t0) + up * sin(t0)
		var d1 := rt * cos(t1) + up * sin(t1)
		var o0 := c + d0 * (r + w)
		var o1 := c + d1 * (r + w)
		var i0 := c + d0 * (r - 0.01)
		var i1 := c + d1 * (r - 0.01)
		var f := n * depth
		k.face("metal", [o0 + f, o1 + f, i1 + f, i0 + f], n)       # front annulus
		k.face("metal", [o0, o1, o1 + f, o0 + f], d0 + d1)         # outer band


static func _tower_belfry(k: Kit, body: StaticBody3D, wxf: Transform3D, hw: float, B0: float, BS: float, BE: float) -> void:
	# Per face (bell_tower_1.jpg): corner pier | narrow slot | inner post | round-arched central bay | inner post |
	# slot | corner pier, a white horizontal rail ~1 m below the springing projecting past the corners, and the
	# bronze bells hanging from white beams at rail height so they read through the openings from the plaza.
	var hb := hw - 0.24                # belfry body half-width
	var post_o := 0.70                 # outer corner post
	var gap := 0.36
	var post_i := 0.40                 # inner post
	var r_a := hb - post_o - gap - post_i   # arch radius = half opening
	var fl := B0 + 0.30
	# floor slab
	k.box_mm("white", Vector3(-hb - 0.06, B0, -hb - 0.06), Vector3(hb + 0.06, fl, hb + 0.06))
	# corner posts (outer square post + inner post on each adjacent face)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var mn := Vector3(minf(sx * hb, sx * (hb - post_o)), fl, minf(sz * hb, sz * (hb - post_o)))
			var mx := Vector3(maxf(sx * hb, sx * (hb - post_o)), BS, maxf(sz * hb, sz * (hb - post_o)))
			k.box_mm("white", mn, mx, true)
			# post capital block
			k.box_mm("white", mn - Vector3(0.05, 0, 0.05) + Vector3(0, BS - fl - 0.22, 0), mx + Vector3(0.05, 0, 0.05), true)
			# inner posts: along x-face (z = sz*hb side) and along z-face (x = sx*hb side)
			var xi0 := sx * (hb - post_o - gap)
			var xi1 := sx * (hb - post_o - gap - post_i)
			var mn2 := Vector3(minf(xi0, xi1), fl, minf(sz * hb, sz * (hb - post_i)))
			var mx2 := Vector3(maxf(xi0, xi1), BS, maxf(sz * hb, sz * (hb - post_i)))
			k.box_mm("white", mn2, mx2, true)
			var zi0 := sz * (hb - post_o - gap)
			var zi1 := sz * (hb - post_o - gap - post_i)
			var mn3 := Vector3(minf(sx * hb, sx * (hb - post_i)), fl, minf(zi0, zi1))
			var mx3 := Vector3(maxf(sx * hb, sx * (hb - post_i)), BS, maxf(zi0, zi1))
			k.box_mm("white", mn3, mx3, true)
			Kit.col_box(body, wxf, (mn + mx) * 0.5, mx - mn)
			Kit.col_box(body, wxf, (mn2 + mx2) * 0.5, mx2 - mn2)
			Kit.col_box(body, wxf, (mn3 + mx3) * 0.5, mx3 - mn3)
	# horizontal rail crossing each face, projecting past the corners (like the photos)
	var ty := BS - 0.95
	for s in range(4):
		var bas := Basis(Vector3.UP, s * PI * 0.5)
		k.box("white", bas * Vector3(0, ty, hb - 0.10), Vector3(hb * 2.0 + 0.50, 0.20, 0.26), bas)
	# arch walls (spandrel band with semicircular opening) per face
	var t := 0.36
	for s in range(4):
		var bas := Basis(Vector3.UP, s * PI * 0.5)
		var n := bas * Vector3(0, 0, 1)
		var ax_u := bas * Vector3(1, 0, 0)
		var half := hb if (s % 2 == 0) else hb - t
		var poly := PackedVector2Array()
		poly.append(Vector2(-half, BS))
		poly.append(Vector2(-r_a, BS))
		var na := 14
		for i in range(1, na):
			var a := PI - PI * float(i) / float(na)
			poly.append(Vector2(cos(a) * r_a, BS + sin(a) * r_a))
		poly.append(Vector2(r_a, BS))
		poly.append(Vector2(half, BS))
		poly.append(Vector2(half, BE))
		poly.append(Vector2(-half, BE))
		k.extrude("white", poly, n * hb, ax_u, Vector3.UP, n, t)
		# keystone
		k.box("white", bas * Vector3(0, BS + r_a + 0.02, hb + 0.03), Vector3(0.30, 0.36, 0.10), bas)
		# archivolt moulding (thin proud band around the arch)
		var segs := 12
		for i in range(segs):
			var a0 := PI * float(i) / float(segs)
			var a1 := PI * float(i + 1) / float(segs)
			var r_o := r_a + 0.13
			var p0 := Vector2(cos(a0) * r_a, sin(a0) * r_a)
			var p1 := Vector2(cos(a1) * r_a, sin(a1) * r_a)
			var q0 := Vector2(cos(a0) * r_o, sin(a0) * r_o)
			var q1 := Vector2(cos(a1) * r_o, sin(a1) * r_o)
			var f := n * (hb + 0.035)
			var pts := [f + ax_u * p0.x + Vector3.UP * (BS + p0.y), f + ax_u * q0.x + Vector3.UP * (BS + q0.y),
				f + ax_u * q1.x + Vector3.UP * (BS + q1.y), f + ax_u * p1.x + Vector3.UP * (BS + p1.y)]
			k.face("white", pts, n)
			k.face("white", [pts[1], pts[2], pts[2] - n * 0.035, pts[1] - n * 0.035], (ax_u * (q0.x + q1.x) + Vector3.UP * (q0.y + q1.y)).normalized())
		Kit.col_box(body, wxf, bas * Vector3(0, BS + r_a * 0.5 + (BE - BS) * 0.5 - r_a * 0.25, hb - t * 0.5), Vector3(hb * 2.0, BE - BS - r_a * 0.6, t), bas)
	# frieze + cornice
	k.box_mm("white", Vector3(-hb - 0.06, BE - 0.24, -hb - 0.06), Vector3(hb + 0.06, BE, hb + 0.06), true)
	k.box_mm("white", Vector3(-hb - 0.24, BE, -hb - 0.24), Vector3(hb + 0.24, BE + 0.22, hb + 0.24))
	k.box_mm("white", Vector3(-hb - 0.46, BE + 0.22, -hb - 0.46), Vector3(hb + 0.46, BE + 0.55, hb + 0.46))
	Kit.col_box(body, wxf, Vector3(0, (B0 + fl) * 0.5, 0), Vector3(hb * 2.0, fl - B0, hb * 2.0))
	Kit.col_box(body, wxf, Vector3(0, BE + 0.275, 0), Vector3((hb + 0.46) * 2.0, 0.55, (hb + 0.46) * 2.0))
	# white bell beams at rail height (two along x, one along z) + bronze bells hung beneath them
	var bh := 0.20
	k.beam("white", Vector3(-hb + 0.3, ty, -0.55), Vector3(hb - 0.3, ty, -0.55), 0.16, bh)
	k.beam("white", Vector3(-hb + 0.3, ty, 0.55), Vector3(hb - 0.3, ty, 0.55), 0.16, bh)
	k.beam("white", Vector3(0.0, ty, -hb + 0.3), Vector3(0.0, ty, hb - 0.3), 0.16, bh)
	var crown := ty - bh * 0.5
	_bell(k, Vector3(0.0, crown, 0.0), 0.62, 1.05)
	_bell(k, Vector3(1.0, crown, -0.55), 0.36, 0.62)
	_bell(k, Vector3(-1.0, crown, 0.55), 0.38, 0.64)
	_bell(k, Vector3(-1.0, crown, -0.55), 0.30, 0.52)
	_bell(k, Vector3(1.0, crown, 0.55), 0.32, 0.55)


## Bell hung with its crown at `top` (local), mouth radius r, height h. Open mouth with visible interior.
static func _bell(k: Kit, top: Vector3, r: float, h: float) -> void:
	var c := top - Vector3(0, h, 0)
	var prof := PackedVector2Array([
		Vector2(0.0, h * 0.86), Vector2(r * 0.46, h * 0.83), Vector2(r * 0.55, h * 0.62), Vector2(r * 0.70, h * 0.30),
		Vector2(r * 0.86, h * 0.04), Vector2(r * 0.88, 0.0), Vector2(r, 0.0), Vector2(r * 0.99, h * 0.05),
		Vector2(r * 0.86, h * 0.17), Vector2(r * 0.69, h * 0.40), Vector2(r * 0.60, h * 0.68), Vector2(r * 0.57, h * 0.88),
		Vector2(r * 0.46, h * 0.97), Vector2(0.0, h),
	])
	k.lathe("bronze", c, prof, 18, 55.0)
	# crown loop + clapper
	k.box("bronze", top + Vector3(0, 0.08, 0), Vector3(r * 0.35, 0.16, 0.08))
	k.cylinder("metal", c + Vector3(0, h * 0.12, 0), 0.025, 0.025, h * 0.7, 6, false)
	k.lathe("metal", c + Vector3(0, h * 0.08, 0), PackedVector2Array([Vector2(0, 0), Vector2(r * 0.16, 0.05), Vector2(r * 0.16, 0.12), Vector2(0, 0.17)]), 8)


static func _tower_roof(k: Kit, body: StaticBody3D, wxf: Transform3D, hw: float, BE: float, R0: float, apex_y: float) -> void:
	# steep dark-slate pyramid with light standing-seam ribs and a tall white spire (SPIRE_H) to the finial tip
	var hr := hw - 0.24 + 0.40
	var apex := Vector3(0, apex_y, 0)
	# white fascia band
	k.box_mm("white", Vector3(-hr - 0.04, R0 - 0.02, -hr - 0.04), Vector3(hr + 0.04, R0 + 0.16, hr + 0.04), true)
	var base := R0 + 0.16
	var corners := [Vector3(-hr, base, -hr), Vector3(hr, base, -hr), Vector3(hr, base, hr), Vector3(-hr, base, hr)]
	for i in range(4):
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var mid := (a + b) * 0.5
		var out := Vector3(mid.x, 0, mid.z).normalized() + Vector3(0, 0.6, 0)
		k.face("roof", [a, b, apex], out)
		# standing-seam ribs (white) converging on the apex: hips + 3 intermediate battens per face
		var nrm := (b - a).cross(apex - a).normalized()
		if nrm.dot(out) < 0.0:
			nrm = -nrm
		for f: float in [0.25, 0.5, 0.75]:
			var p := a.lerp(b, f)
			k.beam("white", p + nrm * 0.035, apex + nrm * 0.035 - (apex - p).normalized() * 0.25, 0.07, 0.07, nrm)
		k.beam("white", a + nrm * 0.02, apex, 0.11, 0.09, (nrm + Vector3.UP).normalized())
	# spire finial (white); profile authored for 1.85 m, scaled to SPIRE_H
	var sy := SPIRE_H / 1.85
	var sp_src := [
		Vector2(0.34, -0.55), Vector2(0.24, 0.0), Vector2(0.16, 0.35), Vector2(0.10, 0.62),
		Vector2(0.15, 0.70), Vector2(0.16, 0.78), Vector2(0.11, 0.88), Vector2(0.07, 0.98),
		Vector2(0.10, 1.05), Vector2(0.10, 1.10), Vector2(0.05, 1.18), Vector2(0.035, 1.40),
		Vector2(0.02, 1.80), Vector2(0.0, 1.85),
	]
	var sp := PackedVector2Array()
	for v: Vector2 in sp_src:
		sp.append(Vector2(v.x, v.y if v.y < 0.0 else v.y * sy))
	k.lathe("white", apex, sp, 12, 40.0)
	var pts := PackedVector3Array([
		Vector3(-hr, R0, -hr), Vector3(hr, R0, -hr), Vector3(hr, R0, hr), Vector3(-hr, R0, hr), apex + Vector3(0, 1.0, 0),
	])
	Kit.col_convex(body, wxf, pts)


static func _title_plaza(root: Node3D) -> void:
	var pk := Kit.new()
	var e := PLAZA_HALF_EXTENT
	pk.box_mm("pavers", Vector3(-e, PLAZA_TOP_Y - 0.4, -e), Vector3(e, PLAZA_TOP_Y, e), true)
	pk.commit(root, "BossPlazaSurface", {
		"pavers": shader_mat(SHADER_MASONRY, {"mode": 0, "brick_size": Vector2(0.20, 0.10), "mortar_w": 0.006,
			"brick_a": Color(0.47, 0.22, 0.17), "brick_b": Color(0.38, 0.18, 0.15), "wet_response": 0.85}),
	})
	var b := Kit.make_body(root, "BossPlazaStaticBody")
	Kit.col_box(b, Transform3D.IDENTITY, Vector3(0, PLAZA_TOP_Y - 0.2, 0), Vector3(e * 2.0, 0.4, e * 2.0))


static func _build_lights(root: Node3D, wxf: Transform3D, BS: float, B0: float) -> void:
	var belfry_light := OmniLight3D.new()
	belfry_light.name = "BelfryInteriorLight"
	belfry_light.position = wxf * Vector3(0.0, (B0 + BS) * 0.5 + 0.6, 0.0)
	belfry_light.light_color = Color(1.0, 0.80, 0.52)
	belfry_light.light_energy = 2.2
	belfry_light.omni_range = 7.5
	belfry_light.omni_attenuation = 1.2
	belfry_light.shadow_enabled = false
	belfry_light.distance_fade_enabled = true
	belfry_light.distance_fade_begin = 260.0
	belfry_light.distance_fade_length = 60.0
	root.add_child(belfry_light)

	var eye_light := OmniLight3D.new()
	eye_light.name = "PanopticonEyeGlowLight"
	eye_light.position = PANOPTICON_EYE_POS
	eye_light.light_color = Color(1.0, 0.22, 0.14)
	eye_light.light_energy = 1.6
	eye_light.omni_range = 1.4  # eye is 1.2 m above the finial: glow the eye, not the roof
	eye_light.omni_attenuation = 1.55
	eye_light.shadow_enabled = false
	eye_light.distance_fade_enabled = true
	eye_light.distance_fade_begin = 220.0
	eye_light.distance_fade_length = 60.0
	root.add_child(eye_light)


# ==============================================================================
# Legacy Panopticon searchlight rig (ui/TitleScreen.gd reads
# Socket_PanopticonEye/Socket_VolumetricBeam/VolumetricBeamMesh|VolumetricBeamCounterCone; the in-world
# PanopticonEyeController hides these static beams via _hide_static_bell_tower_beams).
# ==============================================================================

static func _build_panopticon_beam_rig(root: Node3D) -> void:
	var eye_socket := _add_marker(root, "Socket_PanopticonEye", PANOPTICON_EYE_POS)
	var beam_pivot := Marker3D.new()
	beam_pivot.name = "Socket_VolumetricBeam"
	beam_pivot.rotation_degrees = Vector3(0.0, BEAM_INITIAL_YAW_DEG, 0.0)
	eye_socket.add_child(beam_pivot)
	var beam_mesh := _build_volumetric_beam_cone_mesh()
	for i in range(2):
		var mi := MeshInstance3D.new()
		mi.name = "VolumetricBeamMesh" if i == 0 else "VolumetricBeamCounterCone"
		mi.mesh = beam_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if i == 1:
			mi.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		beam_pivot.add_child(mi)


static func _build_volumetric_beam_cone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pitch_basis := Basis(Vector3.RIGHT, deg_to_rad(BEAM_PITCH_DEG))
	var dr: float = BEAM_FAR_RADIUS - BEAM_APEX_RADIUS
	var inv_slant: float = 1.0 / sqrt(BEAM_LENGTH * BEAM_LENGTH + dr * dr)
	var cols: int = BEAM_RADIAL_SEGS + 1
	var rings: int = BEAM_AXIAL_RINGS + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	for j in range(rings):
		var v: float = float(j) / float(BEAM_AXIAL_RINGS)
		var z_c: float = BEAM_START_Z - v * BEAM_LENGTH
		var rad: float = lerpf(BEAM_APEX_RADIUS, BEAM_FAR_RADIUS, v)
		for i in range(cols):
			var u: float = float(i) / float(BEAM_RADIAL_SEGS)
			var a: float = TAU * u
			var ca: float = 1.0 if i == BEAM_RADIAL_SEGS else cos(a)
			var sa: float = 0.0 if i == BEAM_RADIAL_SEGS else sin(a)
			verts.append(pitch_basis * Vector3(rad * ca, rad * sa, z_c))
			norms.append((pitch_basis * (Vector3(ca * BEAM_LENGTH, sa * BEAM_LENGTH, dr) * inv_slant)).normalized())
			uvs.append(Vector2(u, v))
	var vcol := Color(1.0, 0.0, 0.85, 0.0)
	for j in range(BEAM_AXIAL_RINGS):
		for i in range(BEAM_RADIAL_SEGS):
			var ids := [j * cols + i, j * cols + i + 1, (j + 1) * cols + i + 1, j * cols + i, (j + 1) * cols + i + 1, (j + 1) * cols + i]
			for id: int in ids:
				st.set_normal(norms[id])
				st.set_uv(uvs[id])
				st.set_color(vcol)
				st.add_vertex(verts[id])
	st.index()
	var mesh: ArrayMesh = st.commit()
	if mesh != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, MaterialLibraryScript.get_volumetric_beam(false))
	return mesh
