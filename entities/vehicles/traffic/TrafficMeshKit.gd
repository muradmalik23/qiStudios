extends RefCounted
## Procedural low-poly vehicle meshes for ambient traffic (cars, delivery bots, maintenance carts,
## far-LOD bus) plus primitives shared with CityBusVisual.
##
## Every mesh uses ONE shared vertex-colour shader. The material "channel" of a face is stored in UV.x:
##   0 plain (vertex colour)      1 body paint (vertex colour * per-instance paint)
##   2 glass                      3 headlight (emissive)
##   4 tail light (emissive, brighter when braking)
##   5 amber indicator (blinks while hazards are on)
##   6 chrome / metal             7 tyre rubber
##   8 always-lit sign / interior light
## Per-instance state:
##   near LOD (MeshInstance3D): instance uniforms `paint_color` (Color) and `state_flags` (float)
##   far LOD (MultiMesh): INSTANCE_CUSTOM = (paint.r, paint.g, paint.b, state_flags)
##   state_flags = brake(0/1) + 2 * hazard(0/1)
## Vehicles face -Z, ground at y = 0, +X is the vehicle's right (curb side).

const CH_PLAIN := 0.0
const CH_PAINT := 1.0
const CH_GLASS := 2.0
const CH_HEAD := 3.0
const CH_TAIL := 4.0
const CH_INDICATOR := 5.0
const CH_METAL := 6.0
const CH_TYRE := 7.0
const CH_LIT := 8.0

const KIND_SEDAN := 0
const KIND_HATCH := 1
const KIND_SUV := 2
const KIND_PICKUP := 3
const KIND_BUS := 4
const KIND_CART := 5
const KIND_BOT := 6
const KIND_COUNT := 7
const KIND_NAMES: Array[StringName] = [&"sedan", &"hatchback", &"suv", &"pickup", &"bus", &"cart", &"delivery_bot"]

## length, width, wheel radius, wheel width, axle z front, axle z rear, track half-width
const DIMS := {
	KIND_SEDAN: {"len": 4.85, "wid": 1.85, "r": 0.33, "ww": 0.22, "zf": -1.47, "zr": 1.38, "hx": 0.845},
	KIND_HATCH: {"len": 4.20, "wid": 1.78, "r": 0.31, "ww": 0.21, "zf": -1.33, "zr": 1.27, "hx": 0.815},
	KIND_SUV: {"len": 4.75, "wid": 1.95, "r": 0.37, "ww": 0.24, "zf": -1.45, "zr": 1.42, "hx": 0.885},
	KIND_PICKUP: {"len": 5.80, "wid": 2.02, "r": 0.40, "ww": 0.26, "zf": -1.95, "zr": 1.70, "hx": 0.91},
	KIND_BUS: {"len": 12.2, "wid": 2.59, "r": 0.50, "ww": 0.30, "zf": -3.80, "zr": 3.40, "hx": 1.165},
	KIND_CART: {"len": 3.00, "wid": 1.40, "r": 0.26, "ww": 0.20, "zf": -0.95, "zr": 0.85, "hx": 0.63},
	KIND_BOT: {"len": 0.70, "wid": 0.57, "r": 0.10, "ww": 0.07, "zf": -0.25, "zr": 0.25, "hx": 0.27},
}

## Realistic present-day paint palette with rough market-share weights.
const PAINTS: Array = [
	[Color(0.90, 0.90, 0.89), 22.0],   # white
	[Color(0.035, 0.037, 0.042), 19.0], # black
	[Color(0.33, 0.345, 0.36), 16.0],  # grey
	[Color(0.66, 0.675, 0.69), 14.0],  # silver
	[Color(0.09, 0.15, 0.30), 8.0],    # dark blue
	[Color(0.50, 0.06, 0.06), 8.0],    # red
	[Color(0.20, 0.36, 0.62), 3.0],    # bright blue
	[Color(0.13, 0.22, 0.16), 2.5],    # dark green
	[Color(0.62, 0.56, 0.45), 2.5],    # champagne / beige
	[Color(0.33, 0.20, 0.12), 1.5],    # brown
	[Color(0.75, 0.42, 0.10), 1.0],    # orange
]
const CART_PAINTS: Array = [
	[Color(0.92, 0.92, 0.90), 6.0],
	[Color(0.81, 0.73, 0.57), 3.0],    # campus gold
	[Color(0.18, 0.36, 0.20), 2.0],    # grounds green
]

const _SHADER_CODE := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#ifndef MM
instance uniform vec4 paint_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
instance uniform float state_flags = 0.0;
#endif
varying vec4 v_state;
varying float v_ch;
void vertex() {
#ifdef MM
	v_state = INSTANCE_CUSTOM;
#else
	v_state = vec4(paint_color.rgb, state_flags);
#endif
	v_ch = UV.x;
}
void fragment() {
	float ch = floor(v_ch + 0.5);
	vec3 base = COLOR.rgb;
	float hazard = step(1.5, v_state.a);
	float brake = step(0.5, v_state.a - hazard * 2.0);
	float blink = step(0.5, fract(TIME * 1.55));
	float rough = 0.72;
	float metal = 0.0;
	float spec = 0.45;
	vec3 emit = vec3(0.0);
	if (ch == 1.0) {
		base *= v_state.rgb;
		rough = 0.24; metal = 0.25; spec = 0.65;
	} else if (ch == 2.0) {
		rough = 0.05; metal = 0.35; spec = 0.95;
	} else if (ch == 3.0) {
		emit = base * 1.8;
	} else if (ch == 4.0) {
		emit = base * (0.45 + 3.2 * brake);
	} else if (ch == 5.0) {
		emit = base * (3.2 * hazard * blink);
		base *= mix(0.6, 1.0, hazard * blink);
	} else if (ch == 6.0) {
		rough = 0.2; metal = 0.9; spec = 0.7;
	} else if (ch == 7.0) {
		rough = 0.93; spec = 0.15;
	} else if (ch == 8.0) {
		emit = base * 1.5;
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = emit;
}
"""

static var _near_mat: ShaderMaterial = null
static var _far_mat: ShaderMaterial = null
static var _glass_mat: StandardMaterial3D = null
static var _mesh_cache: Dictionary = {}


static func near_material() -> ShaderMaterial:
	if _near_mat == null:
		var sh := Shader.new()
		sh.code = _SHADER_CODE
		_near_mat = ShaderMaterial.new()
		_near_mat.shader = sh
	return _near_mat


static func far_material() -> ShaderMaterial:
	if _far_mat == null:
		var sh := Shader.new()
		sh.code = "#define MM\n" + _SHADER_CODE
		_far_mat = ShaderMaterial.new()
		_far_mat.shader = sh
	return _far_mat


## See-through tinted glass (CityBus windows so the interior reads from outside).
static func clear_glass_material() -> StandardMaterial3D:
	if _glass_mat == null:
		_glass_mat = StandardMaterial3D.new()
		_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass_mat.albedo_color = Color(0.10, 0.14, 0.17, 0.38)
		_glass_mat.roughness = 0.04
		_glass_mat.metallic = 0.25
		_glass_mat.metallic_specular = 0.9
		_glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _glass_mat


static func pick_paint(rng: RandomNumberGenerator, palette: Array = PAINTS) -> Color:
	var total: float = 0.0
	for e: Array in palette:
		total += float(e[1])
	var r: float = rng.randf() * total
	for e: Array in palette:
		r -= float(e[1])
		if r <= 0.0:
			return e[0] as Color
	return (palette[0] as Array)[0] as Color


static func flags_value(brake: bool, hazard: bool) -> float:
	return (1.0 if brake else 0.0) + (2.0 if hazard else 0.0)


# ---------------------------------------------------------------------------------------------
# Primitives (SurfaceTool, PRIMITIVE_TRIANGLES, flat normals, Godot clockwise front faces)
# ---------------------------------------------------------------------------------------------

static func new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n_out: Vector3, col: Color, ch: float) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	if n.dot(n_out) > 0.0:
		var t: Vector3 = b
		b = c
		c = t
	var nn: Vector3 = n_out.normalized() if n_out.length_squared() > 1e-12 else n.normalized()
	var uv := Vector2(ch, 0.0)
	for v: Vector3 in [a, b, c]:
		st.set_normal(nn)
		st.set_color(col)
		st.set_uv(uv)
		st.add_vertex(v)


## Quad a-b-c-d (in order around the perimeter). Normal is oriented away from `inside`.
static func quad_hint(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3, col: Color, ch: float) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		n = (c - a).cross(d - a)
	if n.length_squared() < 1e-12:
		return
	var center: Vector3 = (a + b + c + d) * 0.25
	if n.dot(center - inside) < 0.0:
		n = -n
	tri(st, a, b, c, n, col, ch)
	tri(st, a, c, d, n, col, ch)


static func quad_n(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n_out: Vector3, col: Color, ch: float) -> void:
	tri(st, a, b, c, n_out, col, ch)
	tri(st, a, c, d, n_out, col, ch)


static func box(st: SurfaceTool, mn: Vector3, mx: Vector3, col: Color, ch: float, skip_bottom: bool = true) -> void:
	var p000 := Vector3(mn.x, mn.y, mn.z)
	var p100 := Vector3(mx.x, mn.y, mn.z)
	var p010 := Vector3(mn.x, mx.y, mn.z)
	var p110 := Vector3(mx.x, mx.y, mn.z)
	var p001 := Vector3(mn.x, mn.y, mx.z)
	var p101 := Vector3(mx.x, mn.y, mx.z)
	var p011 := Vector3(mn.x, mx.y, mx.z)
	var p111 := Vector3(mx.x, mx.y, mx.z)
	quad_n(st, p010, p110, p111, p011, Vector3.UP, col, ch)
	if not skip_bottom:
		quad_n(st, p000, p100, p101, p001, Vector3.DOWN, col, ch)
	quad_n(st, p000, p100, p110, p010, Vector3.FORWARD, col, ch)
	quad_n(st, p001, p101, p111, p011, Vector3.BACK, col, ch)
	quad_n(st, p000, p001, p011, p010, Vector3.LEFT, col, ch)
	quad_n(st, p100, p101, p111, p110, Vector3.RIGHT, col, ch)


## Box transformed by `xf` (local box centred at origin with half-size `h`).
static func box_xf(st: SurfaceTool, xf: Transform3D, h: Vector3, col: Color, ch: float) -> void:
	var corners: Array[Vector3] = []
	for i: int in range(8):
		var c := Vector3(h.x if (i & 1) else -h.x, h.y if (i & 2) else -h.y, h.z if (i & 4) else -h.z)
		corners.append(xf * c)
	var faces: Array = [[0, 1, 3, 2, Vector3.FORWARD], [4, 5, 7, 6, Vector3.BACK], [0, 4, 6, 2, Vector3.LEFT],
		[1, 5, 7, 3, Vector3.RIGHT], [2, 3, 7, 6, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN]]
	for f: Array in faces:
		var n: Vector3 = xf.basis * (f[4] as Vector3)
		quad_n(st, corners[f[0]], corners[f[1]], corners[f[2]], corners[f[3]], n, col, ch)


## Cylinder along the X axis (wheels). `x0..x1` span, centre (y, z).
static func cyl_x(st: SurfaceTool, x0: float, x1: float, cy: float, cz: float, r: float, sides: int, col: Color, ch: float, cap0: bool = true, cap1: bool = true) -> void:
	for i: int in range(sides):
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var y0: float = cy + cos(a0) * r
		var z0: float = cz + sin(a0) * r
		var y1: float = cy + cos(a1) * r
		var z1: float = cz + sin(a1) * r
		var am: float = (a0 + a1) * 0.5
		var n := Vector3(0.0, cos(am), sin(am))
		quad_n(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), n, col, ch)
		if cap0:
			tri(st, Vector3(x0, cy, cz), Vector3(x0, y0, z0), Vector3(x0, y1, z1), Vector3.LEFT, col, ch)
		if cap1:
			tri(st, Vector3(x1, cy, cz), Vector3(x1, y0, z0), Vector3(x1, y1, z1), Vector3.RIGHT, col, ch)


## Vertical cylinder (poles, beacons).
static func cyl_y(st: SurfaceTool, base: Vector3, r: float, h: float, sides: int, col: Color, ch: float) -> void:
	for i: int in range(sides):
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var p0 := Vector3(cos(a0) * r, 0.0, sin(a0) * r) + base
		var p1 := Vector3(cos(a1) * r, 0.0, sin(a1) * r) + base
		var am: float = (a0 + a1) * 0.5
		quad_n(st, p0, p1, p1 + Vector3(0, h, 0), p0 + Vector3(0, h, 0), Vector3(cos(am), 0, sin(am)), col, ch)
		tri(st, base + Vector3(0, h, 0), p0 + Vector3(0, h, 0), p1 + Vector3(0, h, 0), Vector3.UP, col, ch)


## Loft along Z through cross-sections [z, y0, y1, half_w_bottom, half_w_top].
## seg_style[i] = [top_ch, top_col, side_ch, side_col] for the segment between sections i and i+1.
static func loft(st: SurfaceTool, secs: Array, seg_style: Array, cap_col: Color, cap_ch: float, front_cap: bool = true, back_cap: bool = true, bottom: bool = false) -> void:
	for i: int in range(secs.size() - 1):
		var s0: Array = secs[i]
		var s1: Array = secs[i + 1]
		var sty: Array = seg_style[mini(i, seg_style.size() - 1)]
		var z0: float = s0[0]
		var z1: float = s1[0]
		var inside := Vector3(0.0, (float(s0[1]) + float(s0[2]) + float(s1[1]) + float(s1[2])) * 0.25, (z0 + z1) * 0.5)
		var a_bl := Vector3(-float(s0[3]), s0[1], z0)
		var a_br := Vector3(float(s0[3]), s0[1], z0)
		var a_tl := Vector3(-float(s0[4]), s0[2], z0)
		var a_tr := Vector3(float(s0[4]), s0[2], z0)
		var b_bl := Vector3(-float(s1[3]), s1[1], z1)
		var b_br := Vector3(float(s1[3]), s1[1], z1)
		var b_tl := Vector3(-float(s1[4]), s1[2], z1)
		var b_tr := Vector3(float(s1[4]), s1[2], z1)
		# top
		var top_in := inside - Vector3(0, 0.5, 0)
		quad_hint(st, a_tl, a_tr, b_tr, b_tl, top_in, sty[1], sty[0])
		# sides
		quad_hint(st, a_br, b_br, b_tr, a_tr, inside - Vector3(0.5, 0, 0), sty[3], sty[2])
		quad_hint(st, a_bl, b_bl, b_tl, a_tl, inside + Vector3(0.5, 0, 0), sty[3], sty[2])
		if bottom:
			quad_hint(st, a_bl, a_br, b_br, b_bl, inside + Vector3(0, 0.5, 0), Color(0.05, 0.05, 0.05), CH_PLAIN)
	if front_cap:
		var f: Array = secs[0]
		quad_n(st, Vector3(-float(f[3]), f[1], f[0]), Vector3(float(f[3]), f[1], f[0]), Vector3(float(f[4]), f[2], f[0]), Vector3(-float(f[4]), f[2], f[0]), Vector3.FORWARD, cap_col, cap_ch)
	if back_cap:
		var b: Array = secs[secs.size() - 1]
		quad_n(st, Vector3(-float(b[3]), b[1], b[0]), Vector3(float(b[3]), b[1], b[0]), Vector3(float(b[4]), b[2], b[0]), Vector3(-float(b[4]), b[2], b[0]), Vector3.BACK, cap_col, cap_ch)


## Flat disc-ish polygon on a side plane x = px (wheel-well shadow). Facing +X if right else -X.
static func side_arch(st: SurfaceTool, px: float, cz: float, cy: float, r: float, right: bool, col: Color) -> void:
	var n := Vector3.RIGHT if right else Vector3.LEFT
	var sides: int = 10
	for i: int in range(sides):
		var a0: float = PI * float(i) / float(sides)
		var a1: float = PI * float(i + 1) / float(sides)
		var p0 := Vector3(px, cy + sin(a0) * r, cz + cos(a0) * r)
		var p1 := Vector3(px, cy + sin(a1) * r, cz + cos(a1) * r)
		tri(st, Vector3(px, cy - r * 0.15, cz), p0, p1, n, col, CH_PLAIN)


static func commit(st: SurfaceTool, mesh: ArrayMesh = null, mat: Material = null) -> ArrayMesh:
	var m: ArrayMesh = st.commit(mesh) if mesh != null else st.commit()
	if mat != null and m.get_surface_count() > 0:
		m.surface_set_material(m.get_surface_count() - 1, mat)
	return m


# ---------------------------------------------------------------------------------------------
# Wheels
# ---------------------------------------------------------------------------------------------

## Single wheel centred at origin, axle along X, outer face toward +X (mirror via scale.x = -1 for left).
static func wheel_mesh(r: float, w: float) -> ArrayMesh:
	var key: String = "wheel_%.3f_%.3f" % [r, w]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := new_st()
	_add_wheel(st, 0.0, 0.0, 0.0, r, w, true)
	var m := commit(st, null, near_material())
	_mesh_cache[key] = m
	return m


static func _add_wheel(st: SurfaceTool, cx: float, cy: float, cz: float, r: float, w: float, outer_pos_x: bool) -> void:
	var tyre := Color(0.055, 0.055, 0.06)
	var rim := Color(0.62, 0.64, 0.66)
	var sides: int = 16 if r > 0.2 else 10
	var x0: float = cx - w * 0.5
	var x1: float = cx + w * 0.5
	cyl_x(st, x0, x1, cy, cz, r, sides, tyre, CH_TYRE, true, true)
	# rim face + hub on the outer side
	var xo: float = (x1 + 0.006) if outer_pos_x else (x0 - 0.006)
	var n := Vector3.RIGHT if outer_pos_x else Vector3.LEFT
	var rr: float = r * 0.64
	for i: int in range(sides):
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var col: Color = rim if (i % 3) != 0 else rim * 0.55
		tri(st, Vector3(xo, cy, cz), Vector3(xo, cy + cos(a0) * rr, cz + sin(a0) * rr), Vector3(xo, cy + cos(a1) * rr, cz + sin(a1) * rr), n, col, CH_METAL)
	var hub: float = r * 0.18
	var xh: float = xo + (0.01 if outer_pos_x else -0.01)
	for i: int in range(6):
		var a0: float = TAU * float(i) / 6.0
		var a1: float = TAU * float(i + 1) / 6.0
		tri(st, Vector3(xh, cy, cz), Vector3(xh, cy + cos(a0) * hub, cz + sin(a0) * hub), Vector3(xh, cy + cos(a1) * hub, cz + sin(a1) * hub), n, Color(0.3, 0.3, 0.32), CH_METAL)


## Wheel centre positions (local) for a kind: Array of [Vector3 pos, bool front, bool right].
static func wheel_layout(kind: int) -> Array:
	var d: Dictionary = DIMS[kind]
	var r: float = d.r
	var out: Array = []
	if kind == KIND_BOT:
		for z: float in [-0.24, 0.0, 0.24]:
			out.append([Vector3(d.hx, r, z), z < -0.1, true])
			out.append([Vector3(-float(d.hx), r, z), z < -0.1, false])
		return out
	for z: float in [float(d.zf), float(d.zr)]:
		out.append([Vector3(d.hx, r, z), z < 0.0, true])
		out.append([Vector3(-float(d.hx), r, z), z < 0.0, false])
	return out


# ---------------------------------------------------------------------------------------------
# Archetype bodies
# ---------------------------------------------------------------------------------------------

## Near-LOD body mesh (no wheels: wheels are separate spinning nodes).
static func body_mesh(kind: int) -> ArrayMesh:
	var key: String = "body_%d" % kind
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := new_st()
	_build_body(st, kind)
	var m := commit(st, null, near_material())
	_mesh_cache[key] = m
	return m


## Far-LOD mesh: body + baked wheels in one surface for MultiMesh.
static func far_mesh(kind: int) -> ArrayMesh:
	var key: String = "far_%d" % kind
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := new_st()
	if kind == KIND_BUS:
		_build_bus_far(st)
	else:
		_build_body(st, kind)
	var d: Dictionary = DIMS[kind]
	for wl: Array in wheel_layout(kind):
		var p: Vector3 = wl[0]
		_add_wheel(st, p.x, p.y, p.z, d.r, d.ww, bool(wl[2]))
	var m := commit(st, null, far_material())
	_mesh_cache[key] = m
	return m


static func _build_body(st: SurfaceTool, kind: int) -> void:
	match kind:
		KIND_BOT:
			_build_bot(st)
		KIND_CART:
			_build_cart(st)
		KIND_BUS:
			_build_bus_far(st)
		_:
			_build_car(st, kind)


static func _build_car(st: SurfaceTool, kind: int) -> void:
	var d: Dictionary = DIMS[kind]
	var hl: float = float(d.len) * 0.5
	var hw: float = float(d.wid) * 0.5
	var white := Color(1, 1, 1)
	var glass := Color(0.06, 0.08, 0.10)
	var trim := Color(0.06, 0.06, 0.065)
	var plastic := Color(0.11, 0.11, 0.12)
	var P: Array = [CH_PAINT, white, CH_PAINT, white]
	var G: Array = [CH_GLASS, glass, CH_GLASS, glass]
	var roof_glass_side: Array = [CH_PAINT, white, CH_GLASS, glass]
	var wind_top: Array = [CH_GLASS, glass, CH_GLASS, glass]
	var lower: Array = []
	var green: Array = []
	var green_style: Array = []
	var belt: float = 0.92
	match kind:
		KIND_SEDAN:
			belt = 0.93
			lower = [[-hl, 0.32, 0.64, hw - 0.08, hw - 0.12], [-hl + 0.12, 0.24, 0.80, hw - 0.02, hw - 0.05],
				[-hl + 1.2, 0.22, 0.90, hw, hw - 0.03], [hl - 1.0, 0.22, 0.95, hw, hw - 0.03],
				[hl - 0.12, 0.26, 0.93, hw - 0.03, hw - 0.06], [hl, 0.36, 0.82, hw - 0.1, hw - 0.12]]
			green = [[-hl + 1.32, belt, belt + 0.02, hw - 0.05, hw - 0.07], [-hl + 2.25, belt, 1.44, hw - 0.06, hw - 0.24],
				[hl - 1.55, belt, 1.44, hw - 0.06, hw - 0.24], [hl - 0.82, belt, belt + 0.03, hw - 0.05, hw - 0.08]]
			green_style = [wind_top, roof_glass_side, wind_top]
		KIND_HATCH:
			belt = 0.92
			lower = [[-hl, 0.32, 0.66, hw - 0.08, hw - 0.12], [-hl + 0.12, 0.24, 0.80, hw - 0.02, hw - 0.05],
				[-hl + 1.0, 0.22, 0.90, hw, hw - 0.03], [hl - 0.4, 0.24, 0.95, hw, hw - 0.03],
				[hl, 0.34, 0.92, hw - 0.06, hw - 0.08]]
			green = [[-hl + 1.1, belt, belt + 0.02, hw - 0.05, hw - 0.07], [-hl + 2.0, belt, 1.47, hw - 0.06, hw - 0.22],
				[hl - 0.42, belt, 1.45, hw - 0.06, hw - 0.24], [hl - 0.06, belt + 0.02, 1.10, hw - 0.07, hw - 0.12]]
			green_style = [wind_top, roof_glass_side, wind_top]
		KIND_SUV:
			belt = 1.08
			lower = [[-hl, 0.40, 0.84, hw - 0.08, hw - 0.12], [-hl + 0.12, 0.32, 0.98, hw - 0.02, hw - 0.05],
				[-hl + 1.1, 0.30, 1.06, hw, hw - 0.02], [hl - 0.3, 0.30, 1.10, hw, hw - 0.02],
				[hl, 0.42, 1.08, hw - 0.05, hw - 0.06]]
			green = [[-hl + 1.18, belt, belt + 0.02, hw - 0.04, hw - 0.06], [-hl + 2.0, belt, 1.74, hw - 0.05, hw - 0.17],
				[hl - 0.3, belt, 1.74, hw - 0.05, hw - 0.17], [hl - 0.08, belt + 0.02, 1.62, hw - 0.06, hw - 0.18]]
			green_style = [wind_top, roof_glass_side, wind_top]
		KIND_PICKUP:
			belt = 1.16
			lower = [[-hl, 0.44, 0.92, hw - 0.08, hw - 0.12], [-hl + 0.14, 0.36, 1.08, hw - 0.02, hw - 0.05],
				[-hl + 1.3, 0.34, 1.16, hw, hw - 0.02], [-0.25, 0.34, 1.18, hw, hw - 0.02]]
			green = [[-hl + 1.4, belt, belt + 0.02, hw - 0.04, hw - 0.06], [-hl + 2.15, belt, 1.88, hw - 0.05, hw - 0.17],
				[-0.45, belt, 1.88, hw - 0.05, hw - 0.17], [-0.28, belt, 1.82, hw - 0.05, hw - 0.18]]
			green_style = [wind_top, roof_glass_side, [CH_GLASS, glass, CH_PAINT, white]]
	loft(st, lower, [P], white, CH_PAINT, true, kind != KIND_PICKUP)
	loft(st, green, green_style, white, CH_PAINT, false, kind != KIND_PICKUP)
	if kind == KIND_PICKUP:
		# cab back wall + bed with open top
		box(st, Vector3(-hw + 0.06, 0.34, -0.28), Vector3(hw - 0.06, 1.84, -0.22), white, CH_PAINT)
		box(st, Vector3(-hw, 0.36, -0.22), Vector3(-hw + 0.08, 1.18, hl), white, CH_PAINT)
		box(st, Vector3(hw - 0.08, 0.36, -0.22), Vector3(hw, 1.18, hl), white, CH_PAINT)
		box(st, Vector3(-hw + 0.08, 0.36, -0.22), Vector3(hw - 0.08, 0.66, hl - 0.06), Color(0.08, 0.08, 0.085), CH_PLAIN)
		box(st, Vector3(-hw, 0.40, hl - 0.08), Vector3(hw, 1.16, hl), white, CH_PAINT)
		box(st, Vector3(-hw + 0.02, 0.30, hl - 0.04), Vector3(hw - 0.02, 0.46, hl + 0.08), Color(0.5, 0.52, 0.55), CH_METAL)
	# B / C pillars over the side glass
	var pz: Array = []
	match kind:
		KIND_SEDAN:
			pz = [-0.05]
		KIND_HATCH:
			pz = [0.0, hl - 0.75]
		KIND_SUV:
			pz = [-0.15, hl - 1.05]
		KIND_PICKUP:
			pz = [-1.25]
	var roof_y: float = float(green[1][2])
	for z: float in pz:
		var hw_mid: float = hw - 0.055
		quad_n(st, Vector3(hw_mid + 0.005, belt, z - 0.07), Vector3(hw_mid + 0.005, belt, z + 0.07), Vector3(hw - 0.235 + 0.01, roof_y - 0.02, z + 0.07), Vector3(hw - 0.235 + 0.01, roof_y - 0.02, z - 0.07), Vector3(1, 0.25, 0).normalized(), trim, CH_PLAIN)
		quad_n(st, Vector3(-hw_mid - 0.005, belt, z - 0.07), Vector3(-hw_mid - 0.005, belt, z + 0.07), Vector3(-hw + 0.235 - 0.01, roof_y - 0.02, z + 0.07), Vector3(-hw + 0.235 - 0.01, roof_y - 0.02, z - 0.07), Vector3(-1, 0.25, 0).normalized(), trim, CH_PLAIN)
	# bumpers, grille, lamps
	var fz: float = -hl
	var rz: float = hl
	var lamp_y: float = float(lower[1][2]) - 0.14
	box(st, Vector3(-hw + 0.04, 0.20, fz - 0.05), Vector3(hw - 0.04, 0.42 + (0.1 if kind >= KIND_SUV else 0.0), fz + 0.22), plastic, CH_PLAIN)
	box(st, Vector3(-hw * 0.48, lamp_y - 0.20, fz - 0.03), Vector3(hw * 0.48, lamp_y + 0.05, fz + 0.1), trim, CH_PLAIN)
	box(st, Vector3(-hw + 0.1, lamp_y - 0.05, fz - 0.025), Vector3(-hw * 0.52, lamp_y + 0.07, fz + 0.1), Color(1.0, 0.95, 0.85), CH_HEAD)
	box(st, Vector3(hw * 0.52, lamp_y - 0.05, fz - 0.025), Vector3(hw - 0.1, lamp_y + 0.07, fz + 0.1), Color(1.0, 0.95, 0.85), CH_HEAD)
	box(st, Vector3(-hw + 0.06, lamp_y - 0.12, fz), Vector3(-hw + 0.24, lamp_y - 0.06, fz + 0.12), Color(1.0, 0.55, 0.05), CH_INDICATOR)
	box(st, Vector3(hw - 0.24, lamp_y - 0.12, fz), Vector3(hw - 0.06, lamp_y - 0.06, fz + 0.12), Color(1.0, 0.55, 0.05), CH_INDICATOR)
	box(st, Vector3(-0.2, 0.30, fz - 0.07), Vector3(0.2, 0.40, fz - 0.04), Color(0.92, 0.92, 0.9), CH_PLAIN)
	var rear_top: float = (1.12 if kind == KIND_PICKUP else float(lower[lower.size() - 1][2]))
	box(st, Vector3(-hw + 0.04, 0.22 + (0.1 if kind >= KIND_SUV else 0.0), rz - 0.2), Vector3(hw - 0.04, 0.44 + (0.1 if kind >= KIND_SUV else 0.0), rz + 0.05), plastic, CH_PLAIN)
	var ty: float = rear_top - 0.14
	box(st, Vector3(-hw + 0.06, ty - 0.10, rz - 0.06), Vector3(-hw + 0.40, ty + 0.06, rz + 0.025), Color(0.85, 0.05, 0.04), CH_TAIL)
	box(st, Vector3(hw - 0.40, ty - 0.10, rz - 0.06), Vector3(hw - 0.06, ty + 0.06, rz + 0.025), Color(0.85, 0.05, 0.04), CH_TAIL)
	box(st, Vector3(-hw + 0.06, ty - 0.18, rz - 0.06), Vector3(-hw + 0.30, ty - 0.11, rz + 0.03), Color(1.0, 0.55, 0.05), CH_INDICATOR)
	box(st, Vector3(hw - 0.30, ty - 0.18, rz - 0.06), Vector3(hw - 0.06, ty - 0.11, rz + 0.03), Color(1.0, 0.55, 0.05), CH_INDICATOR)
	box(st, Vector3(-0.2, ty - 0.36, rz), Vector3(0.2, ty - 0.24, rz + 0.04), Color(0.92, 0.92, 0.9), CH_PLAIN)
	# mirrors
	var mz: float = float(green[0][0]) + 0.35
	box(st, Vector3(hw - 0.02, belt + 0.02, mz - 0.06), Vector3(hw + 0.16, belt + 0.16, mz + 0.06), trim, CH_PLAIN)
	box(st, Vector3(-hw - 0.16, belt + 0.02, mz - 0.06), Vector3(-hw + 0.02, belt + 0.16, mz + 0.06), trim, CH_PLAIN)
	# door-handle strips and rocker trim
	box(st, Vector3(hw - 0.005, 0.22, -hl + 1.0), Vector3(hw + 0.01, 0.32, hl - 0.9), plastic, CH_PLAIN)
	box(st, Vector3(-hw - 0.01, 0.22, -hl + 1.0), Vector3(-hw + 0.005, 0.32, hl - 0.9), plastic, CH_PLAIN)
	# wheel wells
	var ar: float = float(d.r) + 0.07
	for z: float in [float(d.zf), float(d.zr)]:
		side_arch(st, hw + 0.006, z, float(d.r), ar, true, Color(0.02, 0.02, 0.022))
		side_arch(st, -hw - 0.006, z, float(d.r), ar, false, Color(0.02, 0.02, 0.022))
	if kind == KIND_SUV:
		# roof rails
		box(st, Vector3(hw - 0.28, 1.74, -0.9), Vector3(hw - 0.22, 1.80, hl - 0.4), trim, CH_PLAIN)
		box(st, Vector3(-hw + 0.22, 1.74, -0.9), Vector3(-hw + 0.28, 1.80, hl - 0.4), trim, CH_PLAIN)


static func _build_bot(st: SurfaceTool) -> void:
	var white := Color(0.93, 0.93, 0.92)
	var dark := Color(0.08, 0.08, 0.09)
	# lower dark chassis band, white tub, domed lid
	box(st, Vector3(-0.27, 0.10, -0.33), Vector3(0.27, 0.22, 0.33), dark, CH_PLAIN)
	loft(st, [[-0.35, 0.20, 0.50, 0.28, 0.28], [-0.33, 0.20, 0.55, 0.285, 0.285], [0.33, 0.20, 0.55, 0.285, 0.285], [0.35, 0.20, 0.50, 0.28, 0.28]],
		[[CH_PAINT, white, CH_PAINT, white]], white, CH_PAINT)
	loft(st, [[-0.33, 0.55, 0.57, 0.28, 0.27], [-0.25, 0.55, 0.62, 0.28, 0.24], [0.25, 0.55, 0.62, 0.28, 0.24], [0.33, 0.55, 0.57, 0.28, 0.27]],
		[[CH_PAINT, white, CH_PAINT, white]], white, CH_PAINT)
	box(st, Vector3(-0.286, 0.43, -0.34), Vector3(0.286, 0.47, 0.34), dark, CH_PLAIN)
	# front "face" lights + sensor window
	box(st, Vector3(-0.18, 0.34, -0.365), Vector3(-0.08, 0.39, -0.34), Color(1.0, 0.97, 0.9), CH_HEAD)
	box(st, Vector3(0.08, 0.34, -0.365), Vector3(0.18, 0.39, -0.34), Color(1.0, 0.97, 0.9), CH_HEAD)
	box(st, Vector3(-0.06, 0.32, -0.36), Vector3(0.06, 0.41, -0.34), Color(0.05, 0.07, 0.09), CH_GLASS)
	box(st, Vector3(-0.15, 0.36, 0.34), Vector3(0.15, 0.40, 0.36), Color(0.85, 0.05, 0.04), CH_TAIL)
	# flag pole + orange flag (doubles as hazard beacon)
	cyl_y(st, Vector3(-0.2, 0.55, 0.27), 0.008, 0.75, 5, dark, CH_PLAIN)
	box(st, Vector3(-0.2, 1.12, 0.27), Vector3(-0.195, 1.29, 0.47), Color(1.0, 0.45, 0.05), CH_INDICATOR)
	box(st, Vector3(-0.215, 1.30, 0.255), Vector3(-0.185, 1.33, 0.285), Color(1.0, 0.5, 0.05), CH_INDICATOR)


static func _build_cart(st: SurfaceTool) -> void:
	var white := Color(1, 1, 1)
	var dark := Color(0.07, 0.07, 0.075)
	var seat := Color(0.12, 0.12, 0.13)
	var P: Array = [CH_PAINT, white, CH_PAINT, white]
	# nose + floor tub
	loft(st, [[-1.50, 0.30, 0.62, 0.60, 0.56], [-1.40, 0.24, 0.80, 0.66, 0.62], [-0.85, 0.24, 0.84, 0.68, 0.64], [-0.75, 0.24, 0.50, 0.68, 0.68], [0.15, 0.24, 0.50, 0.68, 0.68]],
		[P, P, P, P], white, CH_PAINT)
	# seat bench
	box(st, Vector3(-0.6, 0.50, -0.25), Vector3(0.6, 0.72, 0.15), seat, CH_PLAIN)
	box(st, Vector3(-0.6, 0.72, 0.05), Vector3(0.6, 1.15, 0.15), seat, CH_PLAIN)
	# steering column + wheel
	box(st, Vector3(-0.32, 0.8, -0.72), Vector3(-0.26, 1.08, -0.62), dark, CH_PLAIN)
	box(st, Vector3(-0.44, 1.05, -0.66), Vector3(-0.14, 1.09, -0.52), dark, CH_PLAIN)
	# windshield (glass) + roof canopy on posts
	quad_n(st, Vector3(-0.6, 0.84, -0.86), Vector3(0.6, 0.84, -0.86), Vector3(0.6, 1.74, -0.72), Vector3(-0.6, 1.74, -0.72), Vector3(0, 0.15, -1).normalized(), Color(0.08, 0.1, 0.12), CH_GLASS)
	for p: Vector2 in [Vector2(-0.63, -0.80), Vector2(0.63, -0.80), Vector2(-0.63, 0.12), Vector2(0.63, 0.12)]:
		box(st, Vector3(p.x - 0.025, 0.5, p.y - 0.025), Vector3(p.x + 0.025, 1.82, p.y + 0.025), dark, CH_PLAIN)
	box(st, Vector3(-0.70, 1.82, -0.92), Vector3(0.70, 1.88, 0.22), white, CH_PAINT, false)
	# amber beacon
	cyl_y(st, Vector3(0.0, 1.88, -0.3), 0.08, 0.11, 8, Color(1.0, 0.55, 0.05), CH_INDICATOR)
	# cargo bed + tool bin
	box(st, Vector3(-0.68, 0.50, 0.18), Vector3(0.68, 0.56, 1.48), dark, CH_PLAIN)
	box(st, Vector3(-0.68, 0.56, 0.18), Vector3(-0.63, 0.86, 1.48), white, CH_PAINT)
	box(st, Vector3(0.63, 0.56, 0.18), Vector3(0.68, 0.86, 1.48), white, CH_PAINT)
	box(st, Vector3(-0.68, 0.56, 1.43), Vector3(0.68, 0.86, 1.48), white, CH_PAINT)
	box(st, Vector3(-0.5, 0.56, 0.3), Vector3(0.1, 0.94, 0.8), Color(0.75, 0.42, 0.10), CH_PLAIN)
	box(st, Vector3(0.2, 0.56, 0.6), Vector3(0.55, 0.78, 1.3), Color(0.25, 0.32, 0.25), CH_PLAIN)
	# chassis under bed
	box(st, Vector3(-0.55, 0.24, 0.15), Vector3(0.55, 0.50, 1.40), dark, CH_PLAIN)
	# lamps + stripe
	box(st, Vector3(-0.52, 0.6, -1.52), Vector3(-0.32, 0.7, -1.44), Color(1.0, 0.95, 0.85), CH_HEAD)
	box(st, Vector3(0.32, 0.6, -1.52), Vector3(0.52, 0.7, -1.44), Color(1.0, 0.95, 0.85), CH_HEAD)
	box(st, Vector3(-0.66, 0.62, 1.48), Vector3(-0.52, 0.74, 1.51), Color(0.85, 0.05, 0.04), CH_TAIL)
	box(st, Vector3(0.52, 0.62, 1.48), Vector3(0.66, 0.74, 1.51), Color(0.85, 0.05, 0.04), CH_TAIL)
	box(st, Vector3(0.685, 0.40, -1.3), Vector3(0.695, 0.46, 0.1), Color(0.76, 0.56, 0.05), CH_PLAIN)
	box(st, Vector3(-0.695, 0.40, -1.3), Vector3(-0.685, 0.46, 0.1), Color(0.76, 0.56, 0.05), CH_PLAIN)


## Simplified 40-ft bus for the far LOD (same livery as CityBusVisual).
static func _build_bus_far(st: SurfaceTool) -> void:
	var hl: float = 6.1
	var hw: float = 1.295
	var body := Color(0.94, 0.94, 0.92)
	var skirt := Color(0.07, 0.08, 0.09)
	var gold := Color(0.81, 0.73, 0.57)
	var old_gold := Color(0.76, 0.56, 0.05)
	var glass := Color(0.05, 0.07, 0.09)
	box(st, Vector3(-hw, 0.30, -hl), Vector3(hw, 1.18, hl), body, CH_PLAIN)
	box(st, Vector3(-hw + 0.02, 1.18, -hl + 0.06), Vector3(hw - 0.02, 2.42, hl - 0.04), glass, CH_GLASS)
	box(st, Vector3(-hw, 2.42, -hl), Vector3(hw, 3.0, hl), body, CH_PLAIN)
	box(st, Vector3(-hw * 0.72, 3.0, -2.5), Vector3(hw * 0.72, 3.22, 3.2), Color(0.8, 0.8, 0.8), CH_PLAIN)
	box(st, Vector3(-hw - 0.01, 0.30, -hl - 0.01), Vector3(hw + 0.01, 0.62, hl + 0.01), skirt, CH_PLAIN)
	box(st, Vector3(-hw - 0.012, 0.95, -hl + 0.4), Vector3(hw + 0.012, 1.08, hl - 0.2), gold, CH_PLAIN)
	box(st, Vector3(-hw - 0.014, 0.80, 1.5), Vector3(hw + 0.014, 0.93, hl - 0.2), old_gold, CH_PLAIN)
	box(st, Vector3(-hw * 0.8, 2.48, -hl - 0.03), Vector3(hw * 0.8, 2.78, -hl + 0.02), Color(1.0, 0.62, 0.12), CH_LIT)
	box(st, Vector3(-1.1, 0.62, -hl - 0.03), Vector3(-0.7, 0.82, -hl), Color(1.0, 0.95, 0.85), CH_HEAD)
	box(st, Vector3(0.7, 0.62, -hl - 0.03), Vector3(1.1, 0.82, -hl), Color(1.0, 0.95, 0.85), CH_HEAD)
	box(st, Vector3(-1.2, 0.9, hl), Vector3(-0.9, 1.3, hl + 0.03), Color(0.85, 0.05, 0.04), CH_TAIL)
	box(st, Vector3(0.9, 0.9, hl), Vector3(1.2, 1.3, hl + 0.03), Color(0.85, 0.05, 0.04), CH_TAIL)
	box(st, Vector3(-1.25, 0.7, -hl - 0.02), Vector3(-1.12, 0.82, -hl), Color(1.0, 0.55, 0.05), CH_INDICATOR)
	box(st, Vector3(1.12, 0.7, -hl - 0.02), Vector3(1.25, 0.82, -hl), Color(1.0, 0.55, 0.05), CH_INDICATOR)
	for z: float in [-3.8, 3.4]:
		side_arch(st, hw + 0.015, z, 0.5, 0.6, true, Color(0.02, 0.02, 0.02))
		side_arch(st, -hw - 0.015, z, 0.5, 0.6, false, Color(0.02, 0.02, 0.02))


# ---------------------------------------------------------------------------------------------
# Traffic signals (pole + mast arm + 3-lamp heads). World-space meshes, one set per junction.
# ---------------------------------------------------------------------------------------------

const SIG_LAMP_RED := 0
const SIG_LAMP_AMBER := 1
const SIG_LAMP_GREEN := 2
const SIG_LAMP_COLORS: Array[Color] = [Color(1.0, 0.10, 0.06), Color(1.0, 0.58, 0.04), Color(0.10, 1.0, 0.55)]
const SIG_LAMP_DY := 0.34          # vertical lamp pitch inside a head
const SIG_HEAD_HALF := Vector3(0.19, 0.53, 0.14)

static var _sig_mats: Dictionary = {}


## Materials: &"metal", &"housing", &"backplate", &"lamp_on_<i>", &"lamp_off_<i>" (i = SIG_LAMP_*).
static func signal_material(key: StringName) -> StandardMaterial3D:
	if _sig_mats.has(key):
		return _sig_mats[key]
	var m := StandardMaterial3D.new()
	var k: String = String(key)
	if k == "metal":
		m.albedo_color = Color(0.52, 0.54, 0.55)
		m.metallic = 0.65
		m.roughness = 0.42
	elif k == "housing":
		m.albedo_color = Color(0.045, 0.045, 0.04)
		m.roughness = 0.55
	elif k == "backplate":
		m.albedo_color = Color(0.86, 0.70, 0.08)
		m.roughness = 0.5
	elif k.begins_with("lamp_on_"):
		var col: Color = SIG_LAMP_COLORS[int(k.substr(8))]
		m.albedo_color = col
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 4.0
		m.roughness = 0.2
	elif k.begins_with("lamp_off_"):
		var colo: Color = SIG_LAMP_COLORS[int(k.substr(9))]
		m.albedo_color = Color(colo.r * 0.16 + 0.02, colo.g * 0.16 + 0.02, colo.b * 0.16 + 0.02)
		m.roughness = 0.18
		m.metallic_specular = 0.9
	_sig_mats[key] = m
	return m


static func signal_lamp_material(lamp: int, on: bool) -> StandardMaterial3D:
	return signal_material(StringName(("lamp_on_%d" if on else "lamp_off_%d") % lamp))


## poles: [{base:Vector3, top_y:float, arm_end:Vector3}], heads: [{pos:Vector3 (head centre), face:Vector3 (unit, horizontal)}].
## Returns an ArrayMesh with three surfaces (metal / housing / backplate).
static func signal_static_mesh(poles: Array, heads: Array) -> ArrayMesh:
	var st_metal := new_st()
	var st_house := new_st()
	var st_back := new_st()
	var grey := Color(0.52, 0.54, 0.55)
	var black := Color(0.05, 0.05, 0.05)
	var yellow := Color(0.86, 0.70, 0.08)
	for p: Dictionary in poles:
		var base: Vector3 = p.base
		var top_y: float = float(p.top_y)
		cyl_y(st_metal, base + Vector3(0, -0.3, 0), 0.15, top_y - base.y + 0.45, 10, grey, CH_METAL)
		box(st_metal, base + Vector3(-0.32, -0.3, -0.32), base + Vector3(0.32, 0.12, 0.32), Color(0.6, 0.6, 0.58), CH_PLAIN)
		var top := Vector3(base.x, top_y, base.z)
		var end: Vector3 = p.arm_end
		var ax: Vector3 = Vector3(end.x - top.x, 0.0, end.z - top.z)
		var alen: float = ax.length()
		if alen > 0.2:
			ax /= alen
			var az: Vector3 = ax.cross(Vector3.UP)
			var mid: Vector3 = (top + Vector3(end.x, top_y, end.z)) * 0.5
			box_xf(st_metal, Transform3D(Basis(ax, Vector3.UP, az), mid), Vector3(alen * 0.5 + 0.08, 0.075, 0.075), grey, CH_METAL)
			# diagonal brace
			var b0: Vector3 = top + Vector3(0, -0.9, 0)
			var b1: Vector3 = top + ax * minf(alen * 0.45, 2.6)
			var bd: Vector3 = b1 - b0
			var bl: float = bd.length()
			var bx: Vector3 = bd / bl
			var bz: Vector3 = bx.cross(Vector3.UP).normalized()
			var by: Vector3 = bz.cross(bx)
			box_xf(st_metal, Transform3D(Basis(bx, by, bz), (b0 + b1) * 0.5), Vector3(bl * 0.5, 0.035, 0.035), grey, CH_METAL)
	for h: Dictionary in heads:
		var c: Vector3 = h.pos
		var f: Vector3 = h.face
		var b := Basis.looking_at(f, Vector3.UP)
		var hh: Vector3 = SIG_HEAD_HALF
		box_xf(st_house, Transform3D(b, c), hh, black, CH_PLAIN)
		box_xf(st_back, Transform3D(b, c + b * Vector3(0, 0, hh.z + 0.012)), Vector3(hh.x + 0.13, hh.y + 0.12, 0.012), yellow, CH_PLAIN)
		# hanger up to the arm
		var hang_top: float = float(h.get("hang_to_y", c.y + hh.y))
		var hang_len: float = hang_top - (c.y + hh.y)
		if hang_len > 0.02:
			box_xf(st_metal, Transform3D(b, c + Vector3(0, hh.y + hang_len * 0.5, 0)), Vector3(0.035, hang_len * 0.5, 0.035), grey, CH_METAL)
		# visors over each lamp
		for i: int in range(3):
			var ly: float = SIG_LAMP_DY * float(1 - i)
			box_xf(st_house, Transform3D(b, c + b * Vector3(0, ly + 0.13, -hh.z - 0.11)), Vector3(0.14, 0.012, 0.11), black, CH_PLAIN)
	var mesh := ArrayMesh.new()
	commit(st_metal, mesh, signal_material(&"metal"))
	commit(st_house, mesh, signal_material(&"housing"))
	commit(st_back, mesh, signal_material(&"backplate"))
	return mesh


## One lamp colour (SIG_LAMP_*) for every head in `heads`, as flat discs on the head faces.
static func signal_lamp_mesh(heads: Array, lamp: int) -> ArrayMesh:
	var st := new_st()
	var col: Color = SIG_LAMP_COLORS[lamp]
	for h: Dictionary in heads:
		var c: Vector3 = h.pos
		var f: Vector3 = h.face
		var b := Basis.looking_at(f, Vector3.UP)
		var centre: Vector3 = c + b * Vector3(0, SIG_LAMP_DY * float(1 - lamp), -SIG_HEAD_HALF.z - 0.012)
		var u: Vector3 = b.x
		var v: Vector3 = b.y
		var sides: int = 14
		for i: int in range(sides):
			var a0: float = TAU * float(i) / float(sides)
			var a1: float = TAU * float(i + 1) / float(sides)
			var p0: Vector3 = centre + (u * cos(a0) + v * sin(a0)) * 0.115
			var p1: Vector3 = centre + (u * cos(a1) + v * sin(a1)) * 0.115
			tri(st, centre + f * 0.02, p0, p1, f, col, CH_LIT)
	var mesh := ArrayMesh.new()
	commit(st, mesh, null)
	return mesh
