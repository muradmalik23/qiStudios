extends RefCounted
## RossAdeBuilder — Ross–Ade Stadium (Rohrman Field), present day. landmarks-c, MAP team contract (PLAN.md §5).
##
## static func build(bldg: Dictionary) -> Node3D
##   Returns a Node3D at the world origin whose children are in WORLD coordinates (Bell Tower frame, +X east,
##   +Z south). Fitted to the real OSM footprints:
##     relation/8706157  stadium bowl (horseshoe, closed to the NORTH, open to the SOUTH — matches the 2023 aerial
##                       Commons photo ross_ade_2: the curved bowl is the north end, the video board stands in the open
##                       south end)                                                    -> builds the whole stadium
##     way/1193765873    west press box / premium tower block                         -> empty marker (built by main)
##     way/1122575972    south end-zone building under the video board                -> empty marker (built by main)
##     way/74144840      Rohrman Field pitch polygon (leisure=pitch) — field axis/size taken from it
##   The bare-earth DEM already contains the sunken earthen lower bowl (field ≈ +4.85, north/west rim ≈ +14.4), so the
##   lower bowl rakes from the field up to a cross-aisle concourse at rim/grade level, and the upper deck rises above it
##   (top ≈ field + 22 m, press box roof ≈ field + 44 m, light masts ≈ field + 48 m).
##
## Gameplay: open south end at field level; outer gates at grade on the north/west/east rim lead onto the covered
## concourse; vomitories through the upper-deck front wall; stairs field->first row and cross-aisle->upper deck.
## Collision: smooth walkable rakes (≈23° lower, ≈27° upper) as one trimesh + boxes for the towers/board.

const TERRAIN_PATH := "res://procgen/terrain/TerrainData.gd"
const SHADER_PATH := "res://shaders/landmark_rossade.gdshader"

const MAIN_ID := "8706157"
const AUX_IDS: Array[String] = ["1193765873", "1122575972"]

# Field (way/74144840): centre, unit axis toward the south end zone, lateral unit (toward +east side).
const FIELD_C := Vector2(-368.30, -793.50)
const FIELD_D := Vector2(0.25840, 0.96604)
const FIELD_FALLBACK_Y := 4.85

# Stand sections: inner (field-side) point P, outer point Q — derived from relation/8706157 (west tip -> north bowl
# -> east tip), ~2.6 m spacing along the inner edge, rays along smoothed normals.
const SECTIONS: Array[float] = [
	-391.10, -720.40, -428.60, -710.30,
	-391.80, -726.00, -431.00, -717.00,
	-391.60, -733.50, -433.90, -726.20,
	-390.60, -740.70, -433.88, -729.33,
	-391.26, -743.21, -434.52, -731.85,
	-391.92, -745.72, -435.16, -734.37,
	-392.58, -748.23, -435.80, -736.89,
	-393.24, -750.75, -436.43, -739.40,
	-393.90, -753.26, -437.07, -741.92,
	-394.56, -755.77, -437.71, -744.44,
	-395.22, -758.28, -438.35, -746.95,
	-395.88, -760.79, -438.99, -749.47,
	-396.53, -763.30, -439.62, -751.99,
	-397.19, -765.81, -440.26, -754.50,
	-397.85, -768.32, -440.90, -757.02,
	-398.51, -770.84, -441.54, -759.54,
	-399.17, -773.35, -442.18, -762.06,
	-399.83, -775.86, -442.81, -764.57,
	-400.49, -778.37, -443.45, -767.09,
	-401.15, -780.88, -444.09, -769.61,
	-401.81, -783.39, -444.73, -772.12,
	-402.47, -785.90, -445.37, -774.64,
	-403.13, -788.42, -446.01, -777.16,
	-403.79, -790.93, -446.65, -779.69,
	-404.45, -793.44, -447.29, -782.22,
	-405.11, -795.95, -447.94, -784.77,
	-405.76, -798.46, -448.58, -787.33,
	-406.41, -800.98, -449.23, -789.89,
	-407.06, -803.49, -449.88, -792.43,
	-407.71, -806.00, -450.52, -794.97,
	-408.36, -808.52, -451.16, -797.51,
	-409.00, -811.03, -451.81, -800.07,
	-409.65, -813.55, -452.47, -802.65,
	-410.29, -816.06, -453.12, -805.24,
	-410.92, -818.58, -453.78, -807.85,
	-411.55, -821.10, -454.45, -810.48,
	-412.17, -823.62, -455.14, -813.18,
	-412.80, -826.14, -455.88, -816.10,
	-413.41, -828.67, -456.73, -819.49,
	-413.98, -831.20, -457.79, -823.64,
	-414.55, -833.73, -459.08, -828.73,
	-414.85, -836.30, -459.19, -834.72,
	-414.74, -838.90, -458.75, -840.95,
	-414.43, -841.47, -458.14, -847.00,
	-413.99, -844.03, -456.79, -852.68,
	-413.41, -846.56, -455.45, -858.29,
	-412.68, -849.05, -453.72, -864.00,
	-411.73, -851.47, -451.11, -869.66,
	-410.54, -853.77, -448.25, -875.34,
	-409.13, -855.95, -445.00, -880.74,
	-407.53, -858.00, -441.83, -886.03,
	-405.79, -859.92, -438.11, -890.73,
	-403.94, -861.74, -434.17, -895.25,
	-401.97, -863.43, -430.08, -899.97,
	-399.88, -864.97, -424.72, -903.49,
	-397.65, -866.29, -419.19, -906.92,
	-395.29, -867.38, -413.36, -909.45,
	-392.84, -868.22, -407.79, -911.62,
	-390.34, -868.94, -402.55, -913.66,
	-387.82, -869.55, -397.17, -914.53,
	-385.27, -870.04, -391.70, -915.32,
	-382.70, -870.38, -385.91, -916.15,
	-380.10, -870.49, -379.70, -916.11,
	-377.51, -870.38, -373.29, -915.45,
	-374.94, -870.03, -366.86, -914.79,
	-372.42, -869.42, -360.77, -913.28,
	-369.96, -868.59, -355.19, -911.17,
	-367.55, -867.63, -349.77, -909.12,
	-365.18, -866.57, -344.31, -906.74,
	-362.87, -865.38, -339.00, -903.36,
	-360.71, -863.95, -333.45, -899.82,
	-358.77, -862.22, -328.14, -895.87,
	-356.98, -860.34, -323.75, -891.24,
	-355.30, -858.37, -319.48, -886.75,
	-353.74, -856.29, -315.54, -881.95,
	-352.33, -854.11, -312.60, -876.38,
	-351.12, -851.82, -309.74, -870.96,
	-350.30, -849.36, -307.12, -866.01,
	-349.54, -846.88, -305.76, -861.46,
	-348.79, -844.39, -304.76, -857.71,
	-348.10, -841.89, -303.93, -854.55,
	-347.41, -839.38, -303.18, -851.73,
	-346.72, -836.88, -302.47, -849.05,
	-346.03, -834.38, -301.77, -846.43,
	-345.35, -831.87, -301.08, -843.81,
	-344.68, -829.36, -300.39, -841.21,
	-344.02, -826.85, -299.71, -838.63,
	-343.36, -824.34, -299.03, -836.08,
	-342.69, -821.83, -298.36, -833.55,
	-342.03, -819.32, -297.68, -831.01,
	-341.36, -816.81, -297.01, -828.46,
	-340.70, -814.30, -296.33, -825.89,
	-340.05, -811.79, -295.65, -823.34,
	-339.40, -809.27, -294.98, -820.79,
	-338.75, -806.76, -294.31, -818.27,
	-338.10, -804.25, -293.64, -815.75,
	-337.45, -801.73, -292.97, -813.24,
	-336.80, -799.22, -292.31, -810.73,
	-336.15, -796.71, -291.64, -808.22,
	-335.50, -794.19, -290.98, -805.71,
	-334.85, -791.68, -290.31, -803.20,
	-334.20, -789.16, -289.65, -800.69,
	-333.55, -786.65, -288.98, -798.18,
	-332.90, -784.14, -288.32, -795.67,
	-332.25, -781.62, -287.65, -793.16,
	-331.60, -779.11, -286.99, -790.65,
	-330.95, -776.60, -286.32, -788.14,
	-330.30, -774.08, -285.66, -785.63,
	-329.65, -771.57, -284.99, -783.12,
	-329.00, -769.05, -284.33, -780.61,
	-328.35, -766.54, -283.66, -778.10,
	-327.70, -764.03, -283.00, -775.59,
	-327.05, -761.51, -282.33, -773.08,
	-326.40, -759.00, -281.67, -770.57,
	-320.40, -750.05, -278.50, -758.60,
	-314.40, -741.10, -276.40, -750.70,
]

# way/1193765873 (press box block) and way/1122575972 (south end-zone building), world XZ.
const PRESS_FP: Array[Vector2] = [
	Vector2(-459.5, -830.4), Vector2(-480.1, -824.2), Vector2(-469.1, -780.2), Vector2(-473.0, -779.2),
	Vector2(-468.2, -759.7), Vector2(-463.8, -760.8), Vector2(-452.9, -717.1), Vector2(-432.1, -722.3),
]
const SOUTH_FP: Array[Vector2] = [
	Vector2(-380.7, -725.5), Vector2(-383.1, -719.9), Vector2(-382.1, -692.5), Vector2(-310.3, -711.4),
	Vector2(-322.7, -734.8), Vector2(-327.7, -738.7),
]

# Profile (metres along the section from the inner edge / above the field)
const FRONT_WALK := 0.45
const Y0_REL := 1.25          # front walkway / podium wall top above field
const LOWER_RAKE := 0.42      # rise per metre (≈23°)
const AISLE_W := 4.6          # cross aisle depth
const UPPER_WALL := 3.4       # upper-deck front wall height (vomitory 3.0 m)
const UPPER_TREAD := 0.84
const UPPER_RISE := 0.43      # ≈27°
const BACK_WALK := 1.5
const PARAPET := 1.15

# material ids (COLOR.a = id / 15)
const M_BRICK := 0
const M_LIME := 1
const M_CONC := 2
const M_GLASS := 3
const M_METAL := 4
const M_PAINT := 5
const M_SEAT := 6
const M_TURF := 7
const M_BOARD := 8
const M_STEEL := 9
const M_PAVE := 10
const M_WIN := 11
const M_RIBBON := 12
const M_SIGN := 13
const M_GLOW := 14

const C_BRICK := Color(0.60, 0.29, 0.22)
const C_CONC := Color(0.74, 0.73, 0.70)
const C_WHITE := Color(0.88, 0.88, 0.86)
const C_BLACK := Color(0.045, 0.045, 0.05)
const C_GOLD := Color(0.81, 0.69, 0.40)
const C_STEEL := Color(0.30, 0.31, 0.33)
const C_LIME := Color(0.86, 0.83, 0.76)

static var _td: Variant = null
static var _td_ok: int = -1
## Perf: built resources are cached (keyed by field height) so re-mounts only instantiate nodes.
static var _cache: Dictionary = {}
static var _mx: Mutex = Mutex.new()
static var _task: int = -1
const SELF_PATH := "res://procgen/RossAdeBuilder.gd"


class MB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var col := PackedVector3Array()

	static func mc(rgb: Color, id: int) -> Color:
		return Color(rgb.r, rgb.g, rgb.b, float(id) / 15.0)

	## Triangle with outward hint; emits in Godot's clockwise-front order.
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
		# Godot front faces are clockwise: emit a, d, b for a CCW (a,b,d) around +nn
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

	## Oriented box: centre, axis unit vectors ax/az (horizontal), half sizes; y from y0 to y1.
	func obox(cen: Vector2, ax: Vector2, hx: float, hz: float, y0: float, y1: float, color: Color,
			collide := false, bottom := false, top_color := Color(-1, 0, 0, 0)) -> void:
		var az := Vector2(-ax.y, ax.x)
		var p := [cen - ax * hx - az * hz, cen + ax * hx - az * hz, cen + ax * hx + az * hz, cen - ax * hx + az * hz]
		var tc := color if top_color.r < 0.0 else top_color
		for i in 4:
			var a2: Vector2 = p[i]
			var b2: Vector2 = p[(i + 1) % 4]
			var mid := (a2 + b2) * 0.5 - cen
			var hint := Vector3(mid.x, 0.0, mid.y)
			var L := a2.distance_to(b2)
			quad(Vector3(a2.x, y0, a2.y), Vector3(b2.x, y0, b2.y), Vector3(b2.x, y1, b2.y), Vector3(a2.x, y1, a2.y),
				color, hint, Vector2(0, 0), Vector2(L, 0), Vector2(L, y1 - y0), Vector2(0, y1 - y0), collide)
		var q0: Vector2 = p[0]
		var q1: Vector2 = p[1]
		var q2: Vector2 = p[2]
		var q3: Vector2 = p[3]
		quad(Vector3(q0.x, y1, q0.y), Vector3(q1.x, y1, q1.y), Vector3(q2.x, y1, q2.y), Vector3(q3.x, y1, q3.y),
			tc, Vector3.UP, Vector2(0, 0), Vector2(hx * 2.0, 0), Vector2(hx * 2.0, hz * 2.0), Vector2(0, hz * 2.0), collide)
		if bottom:
			quad(Vector3(q0.x, y0, q0.y), Vector3(q1.x, y0, q1.y), Vector3(q2.x, y0, q2.y), Vector3(q3.x, y0, q3.y),
				color, Vector3.DOWN, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, collide)

	## Vertical prism from a polygon (world xz), walls + flat top.
	func prism(poly: Array, y0: float, y1: float, color: Color, top: Color, collide := false) -> void:
		var cen := Vector2.ZERO
		for p in poly:
			cen += p
		cen /= float(poly.size())
		var area := 0.0
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			area += a.x * b.y - b.x * a.y
		for i in poly.size():
			var a2: Vector2 = poly[i]
			var b2: Vector2 = poly[(i + 1) % poly.size()]
			var e := b2 - a2
			var out := Vector2(e.y, -e.x) if area > 0.0 else Vector2(-e.y, e.x)
			var L := e.length()
			quad(Vector3(a2.x, y0, a2.y), Vector3(b2.x, y0, b2.y), Vector3(b2.x, y1, b2.y), Vector3(a2.x, y1, a2.y),
				color, Vector3(out.x, 0.0, out.y), Vector2(0, 0), Vector2(L, 0), Vector2(L, y1 - y0), Vector2(0, y1 - y0), collide)
		var pk := PackedVector2Array()
		for p in poly:
			pk.append(p)
		var idx := Geometry2D.triangulate_polygon(pk)
		for t in range(0, idx.size(), 3):
			var a3: Vector2 = pk[idx[t]]
			var b3: Vector2 = pk[idx[t + 1]]
			var c3: Vector2 = pk[idx[t + 2]]
			tri(Vector3(a3.x, y1, a3.y), Vector3(b3.x, y1, b3.y), Vector3(c3.x, y1, c3.y), top, Vector3.UP,
				a3, b3, c3, collide)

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
			marker.name = "RossAdeAux_%s" % aux
			marker.set_meta("built_by", "RossAdeBuilder main (relation/%s)" % MAIN_ID)
			return marker
	return _build_stadium(bldg)


## Key dimensions for far-LOD silhouettes (world coords).
static func get_silhouette_info() -> Dictionary:
	var f := _field_y()
	return {
		"bowl_outer_polygon_xz": _outer_polyline(),
		"field_y": f,
		"stand_top_y": f + _concourse_rel() + UPPER_WALL + _upper_rows() * UPPER_RISE + PARAPET,
		"press_box": {"footprint_xz": PRESS_FP, "top_y": f + 44.0, "overhang_m": 8.0},
		"video_board": {"center_xz": FIELD_C + FIELD_D * 84.0, "width": 30.0, "bottom_y": f + 15.5, "top_y": f + 31.0},
		"light_masts_top_y": f + 48.0,
	}


# ------------------------------------------------------------------------------------------------
# Terrain helpers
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


static func _field_y() -> float:
	if not _terrain_ok():
		return FIELD_FALLBACK_Y
	var hs: Array[float] = []
	var lat := Vector2(FIELD_D.y, -FIELD_D.x)
	for a in [-40.0, -20.0, 0.0, 20.0, 40.0]:
		for b in [-15.0, 0.0, 15.0]:
			var p: Vector2 = FIELD_C + FIELD_D * float(a) + lat * float(b)
			hs.append(_h(p.x, p.y, FIELD_FALLBACK_Y))
	hs.sort()
	return hs[hs.size() / 2] + 0.08


static func _concourse_rel() -> float:
	var f := _field_y() - 0.08
	var mx := f + 9.5
	var ns := SECTIONS.size() / 4
	for i in ns:
		var q := Vector2(SECTIONS[i * 4 + 2], SECTIONS[i * 4 + 3])
		mx = maxf(mx, _h(q.x, q.y, f + 9.5))
	return clampf(mx - f + 0.15, 8.5, 11.0)


static func _upper_rows() -> int:
	return 22


static func _outer_polyline() -> PackedVector2Array:
	var out := PackedVector2Array()
	var ns := SECTIONS.size() / 4
	for i in ns:
		out.append(Vector2(SECTIONS[i * 4 + 2], SECTIONS[i * 4 + 3]))
	for i in range(ns - 1, -1, -1):
		out.append(Vector2(SECTIONS[i * 4], SECTIONS[i * 4 + 1]))
	return out


static func _material() -> Material:
	var mat := ShaderMaterial.new()
	if ResourceLoader.exists(SHADER_PATH):
		mat.shader = load(SHADER_PATH)
	return mat


# ------------------------------------------------------------------------------------------------
# Stadium
# ------------------------------------------------------------------------------------------------

static func _ps(P: Array[Vector2], D: Array[Vector2], i: int, s: float, y: float) -> Vector3:
	var w: Vector2 = P[i] + D[i] * s
	return Vector3(w.x, y, w.y)


static func _build_stadium(_bldg: Dictionary) -> Node3D:
	_wait_prewarm()
	var F := _field_y()
	var key := snappedf(F, 0.01)
	_mx.lock()
	var r: Variant = _cache.get(key)
	_mx.unlock()
	if r == null:
		r = _build_resources(F)
		_mx.lock()
		_cache[key] = r
		_mx.unlock()
	return _assemble(r)


## Exit hygiene: drops cached PackedScenes before script teardown (called by CampusLandmarkRegistry.clear_cache).
static func clear_build_cache() -> void:
	_wait_prewarm()
	_mx.lock()
	_cache.clear()
	_mx.unlock()
	_td = null
	_td_ok = -1


## Builds the (shared) mesh + collision resources on a WorkerThreadPool thread so the first in-world mount
## only instantiates nodes. Call once at world load (main thread); safe to call repeatedly.
static func prewarm_async() -> void:
	if _task >= 0:
		return
	_terrain_ok()   # load TerrainData on the calling thread; the job only reads it
	_task = WorkerThreadPool.add_task(Callable(load(SELF_PATH), "_prewarm_job"), false, "RossAde prewarm")


static func is_prewarm_done() -> bool:
	return _task < 0 or WorkerThreadPool.is_task_completed(_task)


static func _wait_prewarm() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _prewarm_job() -> void:
	var F := _field_y()
	var key := snappedf(F, 0.01)
	_mx.lock()
	var has := _cache.has(key)
	_mx.unlock()
	if has:
		return
	var r := _build_resources(F)
	_mx.lock()
	if not _cache.has(key):
		_cache[key] = r
	_mx.unlock()


static func _assemble(r: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "RossAdeStadium"
	root.set_meta("osm_ids", ["relation/8706157", "way/1193765873", "way/1122575972", "way/74144840"])
	var mi := MeshInstance3D.new()
	mi.name = "RossAdeMesh"
	mi.mesh = r["mesh"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	var sb := StaticBody3D.new()
	sb.name = "RossAdeCollision"
	sb.collision_layer = 0x01
	sb.collision_mask = 0x00
	var cs := CollisionShape3D.new()
	cs.name = "StandsTrimesh"
	cs.shape = r["trimesh"]
	sb.add_child(cs)
	var bi := 0
	for b in r["boxes"]:
		var bs := CollisionShape3D.new()
		bs.name = "Box%d" % bi
		bs.shape = b[1]
		bs.transform = b[0]
		sb.add_child(bs)
		bi += 1
	root.add_child(sb)
	var metas: Dictionary = r["metas"]
	for k in metas:
		root.set_meta(k, metas[k])
	return root


static func _build_resources(F: float) -> Dictionary:
	var mb := MB.new()
	var boxes: Array = []   # [Transform3D, Vector3 size]

	var crel := _concourse_rel()
	var Fc := F + crel
	var y0 := F + Y0_REL
	var Fu0 := Fc + UPPER_WALL
	var nL := int(round((crel - Y0_REL) / (LOWER_RAKE * 0.85)))
	var rL := (crel - Y0_REL) / float(nL)
	var dL := rL / LOWER_RAKE
	var s1 := FRONT_WALK + dL * float(nL)
	var s2 := s1 + AISLE_W
	var nU := _upper_rows()
	var yTop := Fu0 + float(nU) * UPPER_RISE

	var ns := SECTIONS.size() / 4
	var P: Array[Vector2] = []
	var Q: Array[Vector2] = []
	var U: Array[float] = []       # cumulative inner arc length
	var Wd: Array[float] = []
	var G: Array[float] = []       # outer ground
	var acc := 0.0
	for i in ns:
		var p := Vector2(SECTIONS[i * 4], SECTIONS[i * 4 + 1])
		var q := Vector2(SECTIONS[i * 4 + 2], SECTIONS[i * 4 + 3])
		if i > 0:
			acc += p.distance_to(P[i - 1])
		P.append(p)
		Q.append(q)
		U.append(acc)
		Wd.append(p.distance_to(q))
		G.append(_h(q.x, q.y, F + 5.0))

	# per-section unit direction (inner -> outer); _ps() replaces the old lambdas (perf: no Callable.call)
	var D: Array[Vector2] = []
	for i in ns:
		D.append((Q[i] - P[i]) / Wd[i])

	var seat_color := func(row: int, upper: bool, sec_block: int) -> Color:
		if upper:
			if row >= nU - 3:
				return C_GOLD
			return Color(0.07, 0.07, 0.075)
		if row < 2 or row >= nL - 2:
			return Color(0.07, 0.07, 0.075)
		return C_GOLD

	var gate_every := 7
	var vom_every := 6
	for i in ns - 1:
		var j := i + 1
		var hin: Vector3 = -Vector3(D[i].x, 0.0, D[i].y)   # toward the field
		var hout: Vector3 = Vector3(D[i].x, 0.0, D[i].y)
		var u0: float = U[i]
		var u1: float = U[j]
		var block := int(floor(u0 / 9.6))
		var is_vom := (i % vom_every == 3) and i > 2 and i < ns - 4
		var is_stair_up := (i % 12 == 9) and i > 2 and i < ns - 4
		var is_field_stair := i in [12, 34, 57, 80, 102]
		var ground_lo := minf(G[i], G[j]) - 0.6
		var sU1i := Wd[i] - BACK_WALK
		var sU1j := Wd[j] - BACK_WALK
		var dUi := (sU1i - s2) / float(nU)
		var dUj := (sU1j - s2) / float(nU)

		# podium wall (faces field) + front walkway
		mb.quad(_ps(P, D, i, 0.0, F - 0.4), _ps(P, D, j, 0.0, F - 0.4), _ps(P, D, j, 0.0, y0), _ps(P, D, i, 0.0, y0),
			MB.mc(C_BLACK, M_PAINT), hin, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
		mb.quad(_ps(P, D, i, 0.0, y0), _ps(P, D, j, 0.0, y0), _ps(P, D, j, FRONT_WALK, y0), _ps(P, D, i, FRONT_WALK, y0),
			MB.mc(C_CONC, M_CONC), Vector3.UP)
		# gold cap stripe on the podium wall
		mb.quad(_ps(P, D, i, -0.02, y0 - 0.18), _ps(P, D, j, -0.02, y0 - 0.18), _ps(P, D, j, -0.02, y0 - 0.05), _ps(P, D, i, -0.02, y0 - 0.05),
			MB.mc(C_GOLD, M_PAINT), hin)

		# lower bowl rows
		for r in nL:
			var sa := FRONT_WALK + dL * float(r)
			var sb := sa + dL
			var ya := y0 + rL * float(r)
			var yb := ya + rL
			# riser
			mb.quad(_ps(P, D, i, sa, ya), _ps(P, D, j, sa, ya), _ps(P, D, j, sa, yb), _ps(P, D, i, sa, yb),
				MB.mc(C_CONC, M_SEAT), hin, Vector2(u0, -1), Vector2(u1, -1), Vector2(u1, -1), Vector2(u0, -1))
			# tread
			var sc: Color = seat_color.call(r, false, block)
			mb.quad(_ps(P, D, i, sa, yb), _ps(P, D, j, sa, yb), _ps(P, D, j, sb, yb), _ps(P, D, i, sb, yb),
				MB.mc(sc, M_SEAT), Vector3.UP, Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1))
		# lower smooth collision rake
		mb.col.append_array([_ps(P, D, i, 0.0, y0), _ps(P, D, j, 0.0, y0), _ps(P, D, j, s1, Fc),
			_ps(P, D, i, 0.0, y0), _ps(P, D, j, s1, Fc), _ps(P, D, i, s1, Fc)])

		# concourse slab: cross aisle + covered concourse (to the outer wall)
		mb.quad(_ps(P, D, i, s1, Fc), _ps(P, D, j, s1, Fc), _ps(P, D, j, Wd[j], Fc), _ps(P, D, i, Wd[i], Fc),
			MB.mc(Color(0.62, 0.61, 0.58), M_PAVE), Vector3.UP, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
		# cross-aisle rail (visual)
		mb.quad(_ps(P, D, i, s1 + 0.05, Fc + 0.95), _ps(P, D, j, s1 + 0.05, Fc + 0.95), _ps(P, D, j, s1 + 0.05, Fc + 1.05), _ps(P, D, i, s1 + 0.05, Fc + 1.05),
			MB.mc(C_BLACK, M_STEEL), hin)
		mb.quad(_ps(P, D, i, s1 + 0.05, Fc + 0.95), _ps(P, D, j, s1 + 0.05, Fc + 0.95), _ps(P, D, j, s1 + 0.15, Fc + 0.95), _ps(P, D, i, s1 + 0.15, Fc + 0.95),
			MB.mc(C_BLACK, M_STEEL), Vector3.DOWN)

		# upper-deck front wall with ribbon board (vomitory = opening with header)
		var wall_bot := Fc + (3.0 if is_vom else 0.0)
		if is_stair_up:
			# stair from the cross aisle up to the upper deck (steps visual + smooth collision ramp)
			var nst := 10
			var run := AISLE_W - 0.4
			for k in nst:
				var sa2 := s2 - run + run * float(k) / float(nst)
				var sb2 := s2 - run + run * float(k + 1) / float(nst)
				var yb2 := Fc + UPPER_WALL * float(k + 1) / float(nst)
				var ya2 := Fc + UPPER_WALL * float(k) / float(nst)
				mb.quad(_ps(P, D, i, sa2, ya2), _ps(P, D, j, sa2, ya2), _ps(P, D, j, sa2, yb2), _ps(P, D, i, sa2, yb2),
					MB.mc(C_CONC, M_CONC), hin)
				mb.quad(_ps(P, D, i, sa2, yb2), _ps(P, D, j, sa2, yb2), _ps(P, D, j, sb2, yb2), _ps(P, D, i, sb2, yb2),
					MB.mc(C_CONC, M_CONC), Vector3.UP)
			mb.col.append_array([_ps(P, D, i, s2 - run, Fc), _ps(P, D, j, s2 - run, Fc), _ps(P, D, j, s2, Fu0),
				_ps(P, D, i, s2 - run, Fc), _ps(P, D, j, s2, Fu0), _ps(P, D, i, s2, Fu0)])
		else:
			if not is_vom:
				mb.quad(_ps(P, D, i, s2, Fc), _ps(P, D, j, s2, Fc), _ps(P, D, j, s2, Fu0 - 1.25), _ps(P, D, i, s2, Fu0 - 1.25),
					MB.mc(C_BLACK, M_PAINT), hin, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
			mb.quad(_ps(P, D, i, s2, maxf(wall_bot, Fu0 - 1.25)), _ps(P, D, j, s2, maxf(wall_bot, Fu0 - 1.25)), _ps(P, D, j, s2, Fu0), _ps(P, D, i, s2, Fu0),
				MB.mc(C_BLACK, M_RIBBON), hin, Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1), true)
			if is_vom:
				# vomitory side walls + header soffit
				mb.quad(_ps(P, D, i, s2, Fc + 3.0), _ps(P, D, j, s2, Fc + 3.0), _ps(P, D, j, s2 + 1.0, Fc + 3.0), _ps(P, D, i, s2 + 1.0, Fc + 3.0),
					MB.mc(C_CONC, M_CONC), Vector3.DOWN)
				mb.quad(_ps(P, D, i, s2, Fc + 3.0), _ps(P, D, j, s2, Fc + 3.0), _ps(P, D, j, s2, Fc + 3.0 - 0.01), _ps(P, D, i, s2, Fc + 3.0 - 0.01),
					MB.mc(C_CONC, M_CONC), hin)
		# wall-top coping
		mb.quad(_ps(P, D, i, s2, Fu0), _ps(P, D, j, s2, Fu0), _ps(P, D, j, s2 + 0.01, Fu0), _ps(P, D, i, s2 + 0.01, Fu0),
			MB.mc(C_CONC, M_CONC), Vector3.UP)

		# upper deck rows
		for r in nU:
			var sai := s2 + dUi * float(r)
			var saj := s2 + dUj * float(r)
			var sbi := sai + dUi
			var sbj := saj + dUj
			var ya := Fu0 + UPPER_RISE * float(r)
			var yb := ya + UPPER_RISE
			if r > 0:
				mb.quad(_ps(P, D, i, sai, ya), _ps(P, D, j, saj, ya), _ps(P, D, j, saj, yb), _ps(P, D, i, sai, yb),
					MB.mc(C_CONC, M_SEAT), hin, Vector2(u0, -1), Vector2(u1, -1), Vector2(u1, -1), Vector2(u0, -1))
			else:
				mb.quad(_ps(P, D, i, sai, ya), _ps(P, D, j, saj, ya), _ps(P, D, j, saj, yb), _ps(P, D, i, sai, yb),
					MB.mc(C_BLACK, M_PAINT), hin)
			var sc2: Color = seat_color.call(r, true, block)
			mb.quad(_ps(P, D, i, sai, yb), _ps(P, D, j, saj, yb), _ps(P, D, j, sbj, yb), _ps(P, D, i, sbi, yb),
				MB.mc(sc2, M_SEAT), Vector3.UP, Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1))
		mb.col.append_array([_ps(P, D, i, s2, Fu0), _ps(P, D, j, s2, Fu0), _ps(P, D, j, sU1j, yTop),
			_ps(P, D, i, s2, Fu0), _ps(P, D, j, sU1j, yTop), _ps(P, D, i, sU1i, yTop)])
		# back walkway + parapet (inner face) + coping
		mb.quad(_ps(P, D, i, sU1i, yTop), _ps(P, D, j, sU1j, yTop), _ps(P, D, j, Wd[j] - 0.3, yTop), _ps(P, D, i, Wd[i] - 0.3, yTop),
			MB.mc(C_CONC, M_CONC), Vector3.UP, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
		mb.quad(_ps(P, D, i, Wd[i] - 0.3, yTop), _ps(P, D, j, Wd[j] - 0.3, yTop), _ps(P, D, j, Wd[j] - 0.3, yTop + PARAPET), _ps(P, D, i, Wd[i] - 0.3, yTop + PARAPET),
			MB.mc(C_CONC, M_CONC), hin, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
		mb.quad(_ps(P, D, i, Wd[i] - 0.3, yTop + PARAPET), _ps(P, D, j, Wd[j] - 0.3, yTop + PARAPET), _ps(P, D, j, Wd[j], yTop + PARAPET), _ps(P, D, i, Wd[i], yTop + PARAPET),
			MB.mc(C_CONC, M_CONC), Vector3.UP)
		# soffit under the upper deck (seen from the concourse)
		mb.quad(_ps(P, D, i, s2 + 0.9, Fu0 - 0.25), _ps(P, D, j, s2 + 0.9, Fu0 - 0.25), _ps(P, D, j, Wd[j], yTop - 0.9), _ps(P, D, i, Wd[i], yTop - 0.9),
			MB.mc(C_STEEL, M_STEEL), Vector3.DOWN, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
		mb.quad(_ps(P, D, i, s2, Fu0 - 0.25), _ps(P, D, j, s2, Fu0 - 0.25), _ps(P, D, j, s2 + 0.9, Fu0 - 0.25), _ps(P, D, i, s2 + 0.9, Fu0 - 0.25),
			MB.mc(C_STEEL, M_STEEL), Vector3.DOWN)

		# outer wall: brick base with gates, precast + ribbon fascia above
		var gate := (i % gate_every == 3) and G[i] >= Fc - 1.0 and G[j] >= Fc - 1.0 and i > 1 and i < ns - 3
		var brick_top := Fc + 4.2
		if gate:
			mb.quad(_ps(P, D, i, Wd[i], ground_lo), _ps(P, D, j, Wd[j], ground_lo), _ps(P, D, j, Wd[j], Fc), _ps(P, D, i, Wd[i], Fc),
				MB.mc(C_BRICK, M_BRICK), hout, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
			mb.quad(_ps(P, D, i, Wd[i], Fc + 3.3), _ps(P, D, j, Wd[j], Fc + 3.3), _ps(P, D, j, Wd[j], brick_top), _ps(P, D, i, Wd[i], brick_top),
				MB.mc(C_BRICK, M_BRICK), hout, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
			mb.quad(_ps(P, D, i, Wd[i] - 0.4, Fc + 3.3), _ps(P, D, j, Wd[j] - 0.4, Fc + 3.3), _ps(P, D, j, Wd[j], Fc + 3.3), _ps(P, D, i, Wd[i], Fc + 3.3),
				MB.mc(C_LIME, M_LIME), Vector3.DOWN)
		else:
			mb.quad(_ps(P, D, i, Wd[i], ground_lo), _ps(P, D, j, Wd[j], ground_lo), _ps(P, D, j, Wd[j], brick_top), _ps(P, D, i, Wd[i], brick_top),
				MB.mc(C_BRICK, M_BRICK), hout, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
		# limestone band
		mb.quad(_ps(P, D, i, Wd[i] + 0.05, brick_top), _ps(P, D, j, Wd[j] + 0.05, brick_top), _ps(P, D, j, Wd[j] + 0.05, brick_top + 0.6), _ps(P, D, i, Wd[i] + 0.05, brick_top + 0.6),
			MB.mc(C_LIME, M_LIME), hout)
		mb.quad(_ps(P, D, i, Wd[i], brick_top), _ps(P, D, j, Wd[j], brick_top), _ps(P, D, j, Wd[j] + 0.05, brick_top), _ps(P, D, i, Wd[i] + 0.05, brick_top),
			MB.mc(C_LIME, M_LIME), Vector3.DOWN)
		mb.quad(_ps(P, D, i, Wd[i], brick_top + 0.6), _ps(P, D, j, Wd[j], brick_top + 0.6), _ps(P, D, j, Wd[j] + 0.05, brick_top + 0.6), _ps(P, D, i, Wd[i] + 0.05, brick_top + 0.6),
			MB.mc(C_LIME, M_LIME), Vector3.UP)
		# precast upper outer wall (with recessed open bays every other section)
		var fascia_bot := yTop - 1.2
		mb.quad(_ps(P, D, i, Wd[i], brick_top + 0.6), _ps(P, D, j, Wd[j], brick_top + 0.6), _ps(P, D, j, Wd[j], fascia_bot), _ps(P, D, i, Wd[i], fascia_bot),
			MB.mc(C_CONC if (i % 2 == 0) else Color(0.62, 0.61, 0.58), M_CONC), hout, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
		# black ribbon fascia at the rim
		mb.quad(_ps(P, D, i, Wd[i] + 0.25, fascia_bot), _ps(P, D, j, Wd[j] + 0.25, fascia_bot), _ps(P, D, j, Wd[j] + 0.25, yTop + PARAPET + 0.35), _ps(P, D, i, Wd[i] + 0.25, yTop + PARAPET + 0.35),
			MB.mc(C_BLACK, M_PAINT), hout)
		mb.quad(_ps(P, D, i, Wd[i], yTop + PARAPET + 0.35), _ps(P, D, j, Wd[j], yTop + PARAPET + 0.35), _ps(P, D, j, Wd[j] + 0.25, yTop + PARAPET + 0.35), _ps(P, D, i, Wd[i] + 0.25, yTop + PARAPET + 0.35),
			MB.mc(C_BLACK, M_PAINT), Vector3.UP)
		mb.quad(_ps(P, D, i, Wd[i], fascia_bot), _ps(P, D, j, Wd[j], fascia_bot), _ps(P, D, j, Wd[j] + 0.25, fascia_bot), _ps(P, D, i, Wd[i] + 0.25, fascia_bot),
			MB.mc(C_BLACK, M_PAINT), Vector3.DOWN)
		mb.quad(_ps(P, D, i, Wd[i] - 0.3, yTop + PARAPET), _ps(P, D, j, Wd[j] - 0.3, yTop + PARAPET), _ps(P, D, j, Wd[j] - 0.3, yTop + PARAPET + 0.35), _ps(P, D, i, Wd[i] - 0.3, yTop + PARAPET + 0.35),
			MB.mc(C_BLACK, M_PAINT), hin)
		mb.quad(_ps(P, D, i, Wd[i] - 0.3, yTop + PARAPET + 0.35), _ps(P, D, j, Wd[j] - 0.3, yTop + PARAPET + 0.35), _ps(P, D, j, Wd[j], yTop + PARAPET + 0.35), _ps(P, D, i, Wd[i], yTop + PARAPET + 0.35),
			MB.mc(C_BLACK, M_PAINT), Vector3.UP)
		# gold pinstripe on the fascia
		mb.quad(_ps(P, D, i, Wd[i] + 0.27, fascia_bot + 0.25), _ps(P, D, j, Wd[j] + 0.27, fascia_bot + 0.25), _ps(P, D, j, Wd[j] + 0.27, fascia_bot + 0.4), _ps(P, D, i, Wd[i] + 0.27, fascia_bot + 0.4),
			MB.mc(C_GOLD, M_PAINT), hout)
		# pilasters every 3rd section on the outer wall
		if i % 3 == 0:
			var pc: Vector3 = _ps(P, D, i, Wd[i] + 0.35, 0.0)
			var dirl := Vector2(P[j].x - P[i].x, P[j].y - P[i].y).normalized()
			mb.obox(Vector2(pc.x, pc.z), dirl, 0.45, 0.35, brick_top + 0.6, fascia_bot, MB.mc(C_CONC, M_CONC))

		# field stairs (field -> front walkway)
		if is_field_stair:
			for k in 4:
				var sa3 := -2.4 + 0.6 * float(k)
				var yk := F + Y0_REL * float(k + 1) / 4.0
				mb.quad(_ps(P, D, i, sa3, F - 0.1), _ps(P, D, j, sa3, F - 0.1), _ps(P, D, j, sa3, yk), _ps(P, D, i, sa3, yk),
					MB.mc(C_CONC, M_CONC), hin)
				mb.quad(_ps(P, D, i, sa3, yk), _ps(P, D, j, sa3, yk), _ps(P, D, j, sa3 + 0.6, yk), _ps(P, D, i, sa3 + 0.6, yk),
					MB.mc(C_CONC, M_CONC), Vector3.UP)
			mb.col.append_array([_ps(P, D, i, -2.4, F), _ps(P, D, j, -2.4, F), _ps(P, D, j, 0.0, y0),
				_ps(P, D, i, -2.4, F), _ps(P, D, j, 0.0, y0), _ps(P, D, i, 0.0, y0)])

	# end caps (first & last section planes)
	for e in 2:
		var i := 0 if e == 0 else ns - 1
		var hint: Vector3
		var dl := (P[1] - P[0]) if e == 0 else (P[ns - 2] - P[ns - 1])
		hint = -Vector3(dl.x, 0.0, dl.y).normalized()
		var g0 := _h(P[i].x, P[i].y, F) - 0.6
		var g1 := G[i] - 0.6
		var sUe := Wd[i] - BACK_WALK
		var prof2 := PackedVector2Array([
			Vector2(0.0, minf(g0, F - 0.4)), Vector2(Wd[i], g1), Vector2(Wd[i], yTop + PARAPET + 0.35), Vector2(sUe, yTop),
			Vector2(s2, Fu0), Vector2(s2, Fc), Vector2(s1, Fc), Vector2(0.0, y0)])
		var tri_idx := Geometry2D.triangulate_polygon(prof2)
		for t in range(0, tri_idx.size(), 3):
			var a2 := prof2[tri_idx[t]]
			var b2 := prof2[tri_idx[t + 1]]
			var c2 := prof2[tri_idx[t + 2]]
			mb.tri(_ps(P, D, i, a2.x, a2.y), _ps(P, D, i, b2.x, b2.y), _ps(P, D, i, c2.x, c2.y), MB.mc(C_CONC, M_CONC), hint,
				Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
		# brick skin on the lower part of the cap
		var bt := Fc + 4.2
		var capb := PackedVector2Array([Vector2(s1 + 0.5, minf(g1, Fc - 0.5)), Vector2(Wd[i] - 0.3, minf(g1, Fc - 0.5)), Vector2(Wd[i] - 0.3, bt), Vector2(s1 + 0.5, bt)])
		var off := hint * 0.04
		mb.quad(_ps(P, D, i, capb[0].x, capb[0].y) + off, _ps(P, D, i, capb[1].x, capb[1].y) + off, _ps(P, D, i, capb[2].x, capb[2].y) + off, _ps(P, D, i, capb[3].x, capb[3].y) + off,
			MB.mc(C_BRICK, M_BRICK), hint)

	_build_field(mb, F)
	_build_press_tower(mb, boxes, F, yTop, Fc)
	_build_south_end(mb, boxes, F)
	_build_light_masts(mb, boxes, F, yTop, P, Q, Wd)
	_build_signs(mb, F, yTop, P, Q, Wd)

	var tm := ConcavePolygonShape3D.new()
	tm.backface_collision = true
	tm.set_faces(mb.col)
	var shaped: Array = []
	for b in boxes:
		var shape := BoxShape3D.new()
		shape.size = b[1]
		shaped.append([b[0], shape])
	return {
		"mesh": mb.commit(_material()),
		"trimesh": tm,
		"boxes": shaped,
		"metas": {
			"tri_count": mb.v.size() / 3,
			"field_y": F,
			"concourse_y": Fc,
			"stand_top_y": yTop + PARAPET,
		},
	}


static func _add_box_col(boxes: Array, cen: Vector2, ax: Vector2, sx: float, sz: float, y0: float, y1: float) -> void:
	var a3 := Vector3(ax.x, 0.0, ax.y)
	var basis := Basis(a3, Vector3.UP, a3.cross(Vector3.UP))
	var t := Transform3D(basis, Vector3(cen.x, (y0 + y1) * 0.5, cen.y))
	boxes.append([t, Vector3(sx, y1 - y0, sz)])


# ------------------------------------------------------------------------------------------------
# Field: 2 m draped grid in field coordinates (flat at field level, follows terrain where it rises)
# ------------------------------------------------------------------------------------------------

static func _build_field(mb: MB, F: float) -> void:
	var lat := Vector2(FIELD_D.y, -FIELD_D.x) * -1.0   # +lateral = east side
	var x0 := -38.0
	var x1 := 38.0
	var y0 := -80.0
	var y1 := 61.0
	var st := 2.0
	var nx := int((x1 - x0) / st)
	var ny := int((y1 - y0) / st)
	var grid: Array = []
	for jj in ny + 1:
		var row: Array = []
		for ii in nx + 1:
			var lx := x0 + st * float(ii)
			var ly := y0 + st * float(jj)
			var w := FIELD_C + lat * lx + FIELD_D * ly
			var y := maxf(F, _h(w.x, w.y, F - 0.08) + 0.06)
			row.append(Vector3(w.x, y, w.y))
		grid.append(row)
	var col := MB.mc(Color(1, 1, 1), M_TURF)
	for jj in ny:
		for ii in nx:
			var a: Vector3 = grid[jj][ii]
			var b: Vector3 = grid[jj][ii + 1]
			var c: Vector3 = grid[jj + 1][ii + 1]
			var d: Vector3 = grid[jj + 1][ii]
			var ua := Vector2(x0 + st * ii, y0 + st * jj)
			var ub := Vector2(x0 + st * (ii + 1), y0 + st * jj)
			var uc := Vector2(x0 + st * (ii + 1), y0 + st * (jj + 1))
			var ud := Vector2(x0 + st * ii, y0 + st * (jj + 1))
			mb.quad(a, b, c, d, col, Vector3.UP, ua, ub, uc, ud, true)


# ------------------------------------------------------------------------------------------------
# West press box / premium tower (way/1193765873 + overhang over the upper deck)
# ------------------------------------------------------------------------------------------------

static func _build_press_tower(mb: MB, boxes: Array, F: float, yTop: float, Fc: float) -> void:
	var a0 := Vector2(-459.5, -830.4)   # north end of the west outer stand line
	var a1 := Vector2(-432.1, -722.3)   # south end
	var ax := (a1 - a0).normalized()
	var west := Vector2(ax.y, -ax.x)    # outward (west)
	if west.x > 0.0:
		west = -west
	# base block on the real footprint: brick to the stand top
	var g := 1e9
	for p in PRESS_FP:
		g = minf(g, _h(p.x, p.y, F + 8.0))
	mb.prism(PRESS_FP, g - 0.6, yTop + PARAPET + 0.35, MB.mc(C_BRICK, M_BRICK), MB.mc(C_CONC, M_CONC), true)
	# window bands on the base (outside face): punched windows along the west face
	var L := a0.distance_to(a1)
	var base_face0 := a0 + west * 20.6
	for k in range(2, int(L / 4.0) - 1):
		for lvl in 2:
			var c2 := base_face0 + ax * (4.0 * float(k) + 1.0)
			var yb := Fc + 0.8 + 4.4 * float(lvl)
			if yb + 2.6 > yTop:
				continue
			var p0 := c2 + west * 0.03
			var p1 := p0 + ax * 1.8
			mb.quad(Vector3(p0.x, yb, p0.y), Vector3(p1.x, yb, p1.y), Vector3(p1.x, yb + 2.4, p1.y), Vector3(p0.x, yb + 2.4, p0.y),
				MB.mc(C_WHITE, M_WIN), Vector3(west.x, 0, west.y), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	# tower body
	var t_in := -8.0   # overhang toward the field
	var t_out := 21.0
	var t_a0 := 4.0
	var t_a1 := L - 4.0
	var yb0 := yTop + PARAPET + 0.35
	var yr := F + 44.0
	var cen := a0 + ax * ((t_a0 + t_a1) * 0.5) + west * ((t_in + t_out) * 0.5)
	var hx := (t_a1 - t_a0) * 0.5
	var hz := (t_out - t_in) * 0.5
	# solid core (white precast) then glass bands on the field face
	mb.obox(cen, ax, hx, hz, yb0, yr, MB.mc(C_WHITE, M_CONC), false, true, MB.mc(Color(0.55, 0.55, 0.56), M_PAVE))
	_add_box_col(boxes, cen, ax, hx * 2.0, hz * 2.0, yb0, yr)
	var face_in := a0 + west * t_in
	var east := -west
	var levels := 4
	var lvl_h := (yr - yb0 - 2.0) / float(levels)
	for lvl in levels:
		var yb := yb0 + 0.6 + lvl_h * float(lvl)
		var gh := lvl_h * (0.72 if lvl < levels - 1 else 0.6)
		var setback := 0.0 if lvl % 2 == 0 else 1.2
		var p0 := face_in + ax * t_a0 + east * (0.02 - setback * 0.0)
		var p1 := face_in + ax * t_a1 + east * 0.02
		mb.quad(Vector3(p0.x, yb, p0.y), Vector3(p1.x, yb, p1.y), Vector3(p1.x, yb + gh, p1.y), Vector3(p0.x, yb + gh, p0.y),
			MB.mc(Color(0.8, 0.85, 0.9), M_GLASS), Vector3(east.x, 0, east.y))
		# west (outside) face glass strip
		var q0 := a0 + west * (t_out + 0.02) + ax * t_a0
		var q1 := a0 + west * (t_out + 0.02) + ax * t_a1
		mb.quad(Vector3(q0.x, yb + 0.5, q0.y), Vector3(q1.x, yb + 0.5, q1.y), Vector3(q1.x, yb + 0.5 + gh * 0.6, q1.y), Vector3(q0.x, yb + 0.5 + gh * 0.6, q0.y),
			MB.mc(Color(0.75, 0.8, 0.85), M_GLASS), Vector3(west.x, 0, west.y))
	# "PURDUE UNIVERSITY" sign band at the top of the field face (as in the 2005 photo)
	var sw := 46.0
	var sc := face_in + ax * ((t_a0 + t_a1) * 0.5) + east * 0.05
	var s0 := sc - ax * sw * 0.5
	var s1 := sc + ax * sw * 0.5
	var sy := yr - 1.9
	mb.quad(Vector3(s0.x, sy, s0.y), Vector3(s1.x, sy, s1.y), Vector3(s1.x, sy + 1.7, s1.y), Vector3(s0.x, sy + 1.7, s0.y),
		MB.mc(Color(5.0 / 7.0, 0.0, 0.0), M_SIGN), Vector3(east.x, 0, east.y), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0))
	# roof cap overhang + rooftop light banks
	mb.obox(cen, ax, hx + 0.8, hz + 0.8, yr, yr + 0.6, MB.mc(C_STEEL, M_STEEL), false, true)
	for k in 8:
		var lc := face_in + ax * (t_a0 + 6.0 + (t_a1 - t_a0 - 12.0) * float(k) / 7.0) + west * 2.0
		mb.obox(lc, ax, 2.2, 0.5, yr + 0.6, yr + 3.4, MB.mc(C_STEEL, M_STEEL))
		var lf := lc + east * 0.52
		var l0 := lf - ax * 2.0
		var l1 := lf + ax * 2.0
		mb.quad(Vector3(l0.x, yr + 1.0, l0.y), Vector3(l1.x, yr + 1.0, l1.y), Vector3(l1.x, yr + 3.2, l1.y), Vector3(l0.x, yr + 3.2, l0.y),
			MB.mc(Color(0.9, 0.9, 0.85), M_GLOW), Vector3(east.x, 0.3, east.y))
	# underside columns supporting the overhang (steel)
	for k in 7:
		var cc := face_in + ax * (t_a0 + 2.0 + (t_a1 - t_a0 - 4.0) * float(k) / 6.0) + west * 1.0
		var yb1 := yTop - 2.0
		mb.obox(cc, ax, 0.35, 0.35, yb1, yb0, MB.mc(C_STEEL, M_STEEL))


# ------------------------------------------------------------------------------------------------
# South end: end-zone building (way/1122575972) + video board
# ------------------------------------------------------------------------------------------------

static func _build_south_end(mb: MB, boxes: Array, F: float) -> void:
	var g := 1e9
	for p in SOUTH_FP:
		g = minf(g, _h(p.x, p.y, F + 1.0))
	var roof := F + 5.2
	mb.prism(SOUTH_FP, g - 0.6, roof, MB.mc(C_BRICK, M_BRICK), MB.mc(Color(0.66, 0.65, 0.62), M_PAVE), true)
	# limestone coping band
	var sp: Array = []
	for p in SOUTH_FP:
		sp.append(p)
	mb.prism(sp, roof, roof + 0.9, MB.mc(C_LIME, M_LIME), MB.mc(C_LIME, M_LIME), false)
	var lat := Vector2(FIELD_D.y, -FIELD_D.x) * -1.0
	# south end-zone stand on the podium (way/1122575972 is 13.2 m tall): raked rows facing the field, rising to
	# just under the video board, so the board end reads as part of the bowl (photo ross_ade_1)
	var s_a := 64.2
	var s_b := 80.6
	var l_e := -24.5   # east end (lat points west)
	var l_w := 28.5
	var y_a := roof + 0.9
	var y_t := F + 13.2
	var rows := 19
	var dep := (s_b - s_a) / float(rows)
	var ris := (y_t - y_a) / float(rows)
	var hin := Vector3(-FIELD_D.x, 0.0, -FIELD_D.y)
	var wp := func(s: float, l: float, y: float) -> Vector3:
		var q: Vector2 = FIELD_C + FIELD_D * s + lat * l
		return Vector3(q.x, y, q.y)
	for r in rows:
		var sa := s_a + dep * float(r)
		var sb := sa + dep
		var ya := y_a + ris * float(r)
		var yb2 := ya + ris
		mb.quad(wp.call(sa, l_e, ya), wp.call(sa, l_w, ya), wp.call(sa, l_w, yb2), wp.call(sa, l_e, yb2),
			MB.mc(C_CONC, M_SEAT), hin, Vector2(0, -1), Vector2(l_w - l_e, -1), Vector2(l_w - l_e, -1), Vector2(0, -1))
		var sc: Color = C_GOLD if (r >= rows - 3 or r == 0) else Color(0.07, 0.07, 0.075)
		mb.quad(wp.call(sa, l_e, yb2), wp.call(sa, l_w, yb2), wp.call(sb, l_w, yb2), wp.call(sb, l_e, yb2),
			MB.mc(sc, M_SEAT), Vector3.UP, Vector2(0, 0), Vector2(l_w - l_e, 0), Vector2(l_w - l_e, 1), Vector2(0, 1))
	# smooth walkable collision rake + top walkway, back wall with rail, side cheek walls
	mb.col.append_array([wp.call(s_a, l_e, y_a), wp.call(s_a, l_w, y_a), wp.call(s_b, l_w, y_t),
		wp.call(s_a, l_e, y_a), wp.call(s_b, l_w, y_t), wp.call(s_b, l_e, y_t)])
	mb.quad(wp.call(s_b, l_e, y_t), wp.call(s_b, l_w, y_t), wp.call(s_b + 1.6, l_w, y_t), wp.call(s_b + 1.6, l_e, y_t),
		MB.mc(C_CONC, M_CONC), Vector3.UP, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, true)
	var back_c := FIELD_C + FIELD_D * (s_b + 1.85) + lat * ((l_e + l_w) * 0.5)
	mb.obox(back_c, lat, (l_w - l_e) * 0.5 + 0.25, 0.25, roof + 0.9, y_t + 1.1, MB.mc(C_BRICK, M_BRICK), false, false,
		MB.mc(C_LIME, M_LIME))
	_add_box_col(boxes, back_c, lat, l_w - l_e + 0.5, 0.5, roof + 0.9, y_t + 1.1)
	for l_s in [l_e, l_w]:
		var out_s := lat * (1.0 if l_s > 0.0 else -1.0)
		var o3 := Vector3(out_s.x, 0.0, out_s.y)
		var l_o: float = l_s + (0.35 if l_s > 0.0 else -0.35)
		for l_f in [l_s, l_o]:
			mb.tri(wp.call(s_a - 0.3, l_f, y_a), wp.call(s_b + 1.6, l_f, y_a), wp.call(s_b + 1.6, l_f, y_t + 1.1),
				MB.mc(C_BRICK, M_BRICK), o3 if l_f == l_o else -o3)
			mb.tri(wp.call(s_a - 0.3, l_f, y_a), wp.call(s_b + 1.6, l_f, y_t + 1.1), wp.call(s_a - 0.3, l_f, y_a + 1.1),
				MB.mc(C_BRICK, M_BRICK), o3 if l_f == l_o else -o3)
		mb.quad(wp.call(s_a - 0.3, l_s, y_a + 1.1), wp.call(s_a - 0.3, l_o, y_a + 1.1), wp.call(s_b + 1.6, l_o, y_t + 1.1),
			wp.call(s_b + 1.6, l_s, y_t + 1.1), MB.mc(C_LIME, M_LIME), Vector3.UP)
		var cm: Vector2 = FIELD_C + FIELD_D * ((s_a + s_b) * 0.5 + 0.65) + lat * ((l_s + l_o) * 0.5)
		_add_box_col(boxes, cm, lat, 0.35, s_b - s_a + 1.9, y_a, y_t + 1.1)
	var bc := FIELD_C + FIELD_D * 84.0
	var face := -FIELD_D
	var bw := 30.0
	var bh := 13.0
	var yb := F + 15.5   # clears the south end-zone stand (top F + 13.2)
	# columns
	for sgn in [-1.0, 1.0]:
		var cc: Vector2 = bc + lat * (9.0 * sgn) + FIELD_D * 0.8
		mb.obox(cc, lat, 0.9, 0.9, roof + 0.9, yb + 1.0, MB.mc(C_BLACK, M_STEEL))
		_add_box_col(boxes, cc, lat, 1.8, 1.8, roof + 0.9, yb + 1.0)
	# board body
	mb.obox(bc + FIELD_D * 0.75, lat, bw * 0.5 + 0.6, 0.9, yb - 0.6, yb + bh + 0.6, MB.mc(C_BLACK, M_PAINT), false, true)
	_add_box_col(boxes, bc + FIELD_D * 0.75, lat, bw + 1.2, 1.8, yb - 0.6, yb + bh + 0.6)
	var f0 := bc - lat * (bw * 0.5) - FIELD_D * 0.17
	var f1 := bc + lat * (bw * 0.5) - FIELD_D * 0.17
	# lat points WEST, so f0 is the east end; seen from the field (looking south) east is on the left -> u = 0 at f0
	mb.quad(Vector3(f0.x, yb, f0.y), Vector3(f1.x, yb, f1.y), Vector3(f1.x, yb + bh, f1.y), Vector3(f0.x, yb + bh, f0.y),
		MB.mc(Color(1, 1, 1), M_BOARD), Vector3(face.x, 0, face.y), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	# "PURDUE" sign on top
	var t0 := bc - lat * 7.0 - FIELD_D * 0.2
	var t1 := bc + lat * 7.0 - FIELD_D * 0.2
	var ty := yb + bh + 0.6
	mb.obox(bc + FIELD_D * 0.5, lat, 7.3, 0.4, ty, ty + 2.6, MB.mc(C_BLACK, M_PAINT))
	mb.quad(Vector3(t0.x, ty + 0.1, t0.y), Vector3(t1.x, ty + 0.1, t1.y), Vector3(t1.x, ty + 2.5, t1.y), Vector3(t0.x, ty + 2.5, t0.y),
		MB.mc(Color(0.0, 0.0, 0.0), M_SIGN), Vector3(face.x, 0, face.y), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	# flag poles
	for k in 3:
		var fp := bc + lat * (-6.0 + 6.0 * float(k)) + FIELD_D * 0.5
		mb.obox(fp, lat, 0.08, 0.08, ty + 2.6, ty + 9.0, MB.mc(C_WHITE, M_STEEL))
		mb.obox(fp + lat * 0.9, lat, 0.8, 0.02, ty + 7.6, ty + 8.9, MB.mc(C_GOLD if k != 1 else C_BLACK, M_PAINT))


# ------------------------------------------------------------------------------------------------
# East light rig (steel masts on the east rim joined by a top truss, as in the aerial photo)
# ------------------------------------------------------------------------------------------------

static func _build_light_masts(mb: MB, boxes: Array, F: float, yTop: float, P: Array[Vector2], Q: Array[Vector2], Wd: Array[float]) -> void:
	var idxs := [80, 85, 90, 95, 100, 105]
	var top := F + 48.0
	var prev := Vector2.ZERO
	for k in idxs.size():
		var i: int = idxs[k]
		var dir := (Q[i] - P[i]) / Wd[i]
		var c := Q[i] + dir * 0.9
		mb.obox(c, dir, 0.45, 0.45, yTop - 6.0, top, MB.mc(C_STEEL, M_STEEL))
		_add_box_col(boxes, c, dir, 0.9, 0.9, yTop - 6.0, top)
		# lamp head facing the field
		var hc := c - dir * 0.9
		var tang := Vector2(-dir.y, dir.x)
		mb.obox(hc, tang, 2.4, 0.4, top - 3.2, top - 0.4, MB.mc(C_STEEL, M_STEEL))
		var lf := hc - dir * 0.42
		var l0 := lf - tang * 2.2
		var l1 := lf + tang * 2.2
		mb.quad(Vector3(l0.x, top - 3.0, l0.y), Vector3(l1.x, top - 3.0, l1.y), Vector3(l1.x, top - 0.6, l1.y), Vector3(l0.x, top - 0.6, l0.y),
			MB.mc(Color(0.95, 0.95, 0.9), M_GLOW), Vector3(-dir.x, 0.25, -dir.y))
		if k > 0:
			var mid := (prev + c) * 0.5
			var ax := (c - prev).normalized()
			mb.obox(mid, ax, prev.distance_to(c) * 0.5, 0.3, top - 0.4, top + 0.4, MB.mc(C_STEEL, M_STEEL))
		prev = c


static func _build_signs(mb: MB, F: float, yTop: float, P: Array[Vector2], Q: Array[Vector2], Wd: Array[float]) -> void:
	# "ROSS-ADE STADIUM" on the north bowl's outer fascia (as in the aerial photo, facing north)
	var i := 62
	var dir := (Q[i] - P[i]) / Wd[i]
	var tang := Vector2(-dir.y, dir.x)
	var c := Q[i] + dir * 0.3
	var w := 26.0
	var a := c - tang * w * 0.5
	var b := c + tang * w * 0.5
	var y0 := yTop - 0.95
	var hint := Vector3(dir.x, 0.0, dir.y)
	# make sure text reads left->right for a viewer looking at the face
	var right := Vector3(-hint.z, 0.0, hint.x) * -1.0
	var aa := Vector3(a.x, y0, a.y)
	var bb := Vector3(b.x, y0, b.y)
	if (bb - aa).dot(right) < 0.0:
		var t := aa
		aa = bb
		bb = t
	mb.quad(aa, bb, bb + Vector3(0, 2.2, 0), aa + Vector3(0, 2.2, 0), MB.mc(Color(2.0 / 7.0, 0.0, 0.0), M_SIGN), hint,
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
