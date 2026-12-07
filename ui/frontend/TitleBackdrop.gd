extends Control
## BOILER DOWN animated title backdrop: an original, stylized dusk view of the Purdue campus under
## robot occupation. Everything is procedural 2D (no imported art):
##   sky shader     gradient dusk, ember horizon, moon, stars, slow clouds
##   far layer      skyline, Ross-Ade stadium arches + light towers, the water tower
##   mid layer      campus blocks with lit windows, boiler-plant stacks, the Bell Tower, a tower crane
##   near layer     trees, lamps, the Engineering Fountain spires, a riveted foreground girder
##   FX             sky searchlights, drone searchlights with red robot eyes, robot eyes in windows,
##                  aviation blinkers, drifting steam, fog, fountain water, embers
##   overlay shader vignette, gold scanlines, film grain, `dim`
## Reusable by other screens:
##   var bd: Control = preload("res://ui/frontend/TitleBackdrop.gd").new(); add_child(bd)
##   bd.dim = 0.5          # 0..1 extra darkening (panels, lobby)
##   bd.parallax = false   # freeze mouse/drift parallax
## Cost: static layers are drawn once per resize (they only move); FX layers redraw each frame.

const FeStyle := preload("res://ui/frontend/FeStyle.gd")

@export_range(0.0, 1.0) var dim: float = 0.0:
	set(v):
		dim = clampf(v, 0.0, 1.0)
		_apply_dim()
## Hide the moon (e.g. when the backdrop is a dim layer behind busy UI).
@export var show_moon: bool = true:
	set(v):
		show_moon = v
		_apply_dim()
@export var parallax: bool = true
@export var animate: bool = true

const C_FAR := Color(0.150, 0.098, 0.112)
const C_FAR_WIN := Color(0.62, 0.36, 0.17, 0.55)
const C_MID := Color(0.062, 0.047, 0.060)
const C_NEAR := Color(0.020, 0.018, 0.024)
const C_TREE := Color(0.030, 0.026, 0.034)
const C_WIN := Color(1.0, 0.70, 0.36)
const C_BELL := Color(1.0, 0.68, 0.32)
const C_RIM := Color(1.0, 0.62, 0.28)
const C_ROBOT := Color(1.0, 0.16, 0.12)

const SKY_SHADER := """
shader_type canvas_item;
uniform float time_s = 0.0;
uniform vec2 res = vec2(2560.0, 1440.0);
uniform float moon_on = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}
void fragment() {
	vec2 uv = UV;
	float y = uv.y;
	vec2 asp = vec2(res.x / res.y, 1.0);
	vec3 top = vec3(0.016, 0.020, 0.040);
	vec3 mid = vec3(0.070, 0.050, 0.082);
	vec3 low = vec3(0.36, 0.15, 0.085);
	vec3 hor = vec3(0.92, 0.50, 0.20);
	vec3 col = mix(top, mid, smoothstep(0.0, 0.48, y));
	col = mix(col, low, smoothstep(0.40, 0.70, y));
	col = mix(col, hor, smoothstep(0.62, 0.80, y) * 0.70);
	// warm glow behind the Bell Tower / stadium
	vec2 gp = (uv - vec2(0.64, 0.78)) * asp;
	col += vec3(0.95, 0.52, 0.22) * 0.42 * exp(-dot(gp, gp) * 5.0);
	// moon + halo
	vec2 mp = (uv - vec2(0.835, 0.17)) * asp;
	float md = length(mp);
	// thin warm crescent: lit limb = disc minus an offset shadow disc,
	// faint earthshine on the dark side, wide soft halo. Additive, low alpha.
	float disc = smoothstep(0.034, 0.031, md);
	vec2 sp2 = mp - vec2(-0.012, -0.007);
	float shadow = smoothstep(0.029, 0.033, length(sp2));
	float limb = disc * shadow;
	float mott = 1.0 - fbm(mp * 70.0) * 0.12;
	vec3 moon_c = vec3(1.0, 0.94, 0.82);
	col = mix(col, moon_c * mott, limb * 0.80 * moon_on);
	col += vec3(0.30, 0.24, 0.22) * disc * (1.0 - shadow) * 0.10 * moon_on;
	col += vec3(1.0, 0.86, 0.66) * (0.10 * exp(-md * md * 260.0) + 0.06 * exp(-md * md * 28.0)) * moon_on;
	// stars
	vec2 sg = uv * asp * 170.0;
	vec2 cell = floor(sg);
	float h = hash(cell);
	vec2 sp = vec2(hash(cell + 3.1), hash(cell + 7.7)) * 0.6 + 0.2;
	float star = step(0.982, h) * smoothstep(0.16, 0.0, length(fract(sg) - sp));
	star *= (0.55 + 0.45 * sin(time_s * (1.0 + h * 3.0) + h * 60.0)) * (1.0 - smoothstep(0.18, 0.55, y));
	col += vec3(1.0, 0.95, 0.85) * star * 0.9;
	// clouds (slow drift), lit from below by the ember horizon
	float c = fbm(vec2(uv.x * 2.4 * asp.x + time_s * 0.012, uv.y * 7.0 - time_s * 0.002));
	float band = smoothstep(0.10, 0.45, y) * (1.0 - smoothstep(0.60, 0.74, y));
	float cm = smoothstep(0.48, 0.78, c) * band;
	col = mix(col, col * 0.50 + vec3(0.06, 0.035, 0.05), cm * 0.85);
	col += vec3(0.75, 0.34, 0.14) * smoothstep(0.60, 0.90, c) * smoothstep(0.30, 0.66, y) * 0.30;
	COLOR = vec4(col, 1.0);
}
"""

const OVERLAY_SHADER := """
shader_type canvas_item;
render_mode blend_premul_alpha;
uniform float time_s = 0.0;
uniform float dim = 0.0;
uniform vec2 res = vec2(2560.0, 1440.0);
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	vec2 q = (uv - vec2(0.58, 0.46)) * vec2(1.0, 1.3);
	float vig = smoothstep(0.30, 1.05, length(q));
	float g = h(floor(uv * res) + vec2(floor(time_s * 24.0) * 17.0, 0.0));
	float scan = smoothstep(0.55, 1.0, sin(uv.y * res.y * 1.5708) * 0.5 + 0.5);
	float dark = clamp(vig * 0.74 + dim * 0.68 + (1.0 - g) * 0.03, 0.0, 0.97);
	vec3 gold = vec3(0.81, 0.725, 0.569);
	vec3 add = gold * (scan * 0.010 + g * 0.020) * (1.0 - dim * 0.6);
	COLOR = vec4(add, dark);
}
"""

var _t: float = 0.0
var _par: Vector2 = Vector2.ZERO
var _W: float = 2560.0
var _H: float = 1440.0
var _soft: Texture2D
var _sky: ColorRect
var _overlay: ColorRect
var _far: Control
var _fx_far: Control
var _mid: Control
var _fx_mid: Control
var _drones_l: Control
var _near: Control
var _steam: Control
var _fx_near: Control

# geometry (pixels, rebuilt on resize)
var _far_rects: Array[Rect2] = []
var _far_wins: Array[Rect2] = []
var _mid_bldgs: Array[Dictionary] = []
var _mid_wins: Array[Rect2] = []
var _mid_win_cols: Array[Color] = []
var _robot_wins: Array[Vector2] = []
var _trees: Array[Vector3] = []
var _lamps: Array[Vector2] = []
var _embers: Array[Vector4] = []
var _drones: Array[Vector3] = [Vector3(0.55, 0.30, 0.0), Vector3(0.82, 0.38, 2.1), Vector3(0.38, 0.25, 4.3)]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_soft = _make_soft()
	_sky = _shader_rect("Sky", SKY_SHADER)
	_far = _layer("Far", _draw_far, false)
	_fx_far = _layer("FxFar", _draw_fx_far, true)
	_mid = _layer("Mid", _draw_mid, false)
	_fx_mid = _layer("FxMid", _draw_fx_mid, true)
	_drones_l = _layer("Drones", _draw_drones, false)
	_near = _layer("Near", _draw_near, false)
	_steam = _layer("Steam", _draw_steam, false)
	_fx_near = _layer("FxNear", _draw_fx_near, true)
	_overlay = _shader_rect("Overlay", OVERLAY_SHADER)
	resized.connect(_rebuild)
	_rebuild()
	_apply_dim()


func _shader_rect(n: String, code: String) -> ColorRect:
	var r := ColorRect.new()
	r.name = n
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	r.material = m
	add_child(r)
	return r


func _layer(n: String, cb: Callable, additive: bool) -> Control:
	var c := Control.new()
	c.name = n
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if additive:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		c.material = m
	c.draw.connect(cb.bind(c))
	add_child(c)
	return c


func _make_soft() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.38), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


func _apply_dim() -> void:
	if _overlay != null and _overlay.material is ShaderMaterial:
		(_overlay.material as ShaderMaterial).set_shader_parameter("dim", dim)
	if _sky != null and _sky.material is ShaderMaterial:
		(_sky.material as ShaderMaterial).set_shader_parameter("moon_on", 1.0 if show_moon else 0.0)


func _process(delta: float) -> void:
	if not animate:
		return
	_t += delta
	var target := Vector2.ZERO
	if parallax:
		if size.x > 1.0 and size.y > 1.0:
			var m := get_local_mouse_position()
			target = ((m / size) - Vector2(0.5, 0.5)) * -2.0
			target = target.clamp(Vector2(-1, -1), Vector2(1, 1))
		target.x += sin(_t * 0.06) * 0.4
	_par = _par.lerp(target, clampf(delta * 2.0, 0.0, 1.0))
	_far.position = _off(5.0)
	_mid.position = _off(12.0)
	_near.position = _off(26.0)
	for sr in [_sky, _overlay]:
		var sm := (sr as ColorRect).material as ShaderMaterial
		if sm != null:
			sm.set_shader_parameter("time_s", _t)
	_fx_far.queue_redraw()
	_fx_mid.queue_redraw()
	_drones_l.queue_redraw()
	_steam.queue_redraw()
	_fx_near.queue_redraw()


func _off(depth: float) -> Vector2:
	return Vector2(_par.x * depth, _par.y * depth * 0.35)


func _px(x: float, y: float) -> Vector2:
	return Vector2(x * _W, y * _H)


# ------------------------------------------------------------------ geometry
func _rebuild() -> void:
	_W = maxf(size.x, 64.0)
	_H = maxf(size.y, 64.0)
	var u := _H
	for sr in [_sky, _overlay]:
		var sm := (sr as ColorRect).material as ShaderMaterial
		if sm != null:
			sm.set_shader_parameter("res", Vector2(_W, _H))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1869
	# far skyline
	_far_rects.clear()
	_far_wins.clear()
	var x := -60.0
	while x < _W + 60.0:
		var w := rng.randf_range(0.03, 0.075) * u
		var h := rng.randf_range(0.025, 0.085) * u
		if rng.randf() < 0.12:
			h *= 1.8
		var r := Rect2(x, _H * 0.815 - h, w, h + 4.0)
		_far_rects.append(r)
		var wy := r.position.y + 8.0
		while wy < _H * 0.80:
			var wx := r.position.x + 6.0
			while wx < r.end.x - 8.0:
				if rng.randf() < 0.10:
					_far_wins.append(Rect2(wx, wy, 3.0, 4.0))
				wx += 9.0
			wy += 11.0
		x += w + rng.randf_range(-0.004, 0.012) * u
	# mid campus blocks
	_mid_bldgs.clear()
	_mid_wins.clear()
	_mid_win_cols.clear()
	_robot_wins.clear()
	x = -60.0
	while x < _W + 60.0:
		var w := rng.randf_range(0.06, 0.15) * u
		var h := rng.randf_range(0.045, 0.12) * u
		var roof := rng.randi_range(0, 3)
		var r := Rect2(x, _H * 0.875 - h, w, h + 6.0)
		_mid_bldgs.append({"r": r, "roof": roof})
		var cols := int(w / 15.0)
		var rows := int((h - 14.0) / 19.0)
		for cy in rows:
			for cx in cols:
				var wr := Rect2(r.position.x + 8.0 + cx * 15.0, r.position.y + 12.0 + cy * 19.0, 6.0, 9.0)
				if wr.end.x > r.end.x - 6.0:
					continue
				var roll := rng.randf()
				if roll < 0.16:
					_mid_wins.append(wr)
					_mid_win_cols.append(Color(C_WIN, rng.randf_range(0.35, 0.85)))
				elif roll < 0.185 and _robot_wins.size() < 14:
					_robot_wins.append(wr.get_center())
		x += w + rng.randf_range(0.0, 0.02) * u
	# trees / lamps / embers
	_trees.clear()
	var tx := -40.0
	while tx < _W + 40.0:
		var cx := tx / _W
		if absf(cx - 0.585) > 0.075:
			var n := rng.randi_range(2, 4)
			for i in n:
				_trees.append(Vector3(tx + rng.randf_range(-0.02, 0.02) * u,
					_H * rng.randf_range(0.885, 0.905), rng.randf_range(0.018, 0.04) * u))
		tx += rng.randf_range(0.05, 0.12) * u
	_lamps.clear()
	for lx in [0.12, 0.33, 0.47, 0.67, 0.79, 0.93]:
		_lamps.append(Vector2(float(lx) * _W, _H * 0.912))
	_embers.clear()
	for i in 44:
		_embers.append(Vector4(rng.randf(), rng.randf(), rng.randf_range(0.03, 0.08), rng.randf_range(1.2, 3.2)))
	for l in [_far, _mid, _near]:
		(l as Control).queue_redraw()


# ------------------------------------------------------------------ static layers
func _draw_far(c: Control) -> void:
	c.draw_rect(Rect2(-80, _H * 0.81, _W + 160, _H * 0.2), C_FAR)
	for r in _far_rects:
		c.draw_rect(r, C_FAR)
	for w in _far_wins:
		c.draw_rect(w, C_FAR_WIN)
	_draw_stadium(c)
	_draw_water_tower(c)


func _draw_stadium(c: Control) -> void:
	var u := _H
	var cx := 0.50 * _W
	var hw := 0.27 * u
	var base := _H * 0.815
	var top := _H * 0.742
	var col := C_FAR.lightened(0.04)
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx - hw, base), Vector2(cx - hw + 0.05 * u, top),
		Vector2(cx + hw - 0.05 * u, top), Vector2(cx + hw, base)]), col)
	# upper deck
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx - hw + 0.07 * u, top + 1), Vector2(cx - hw + 0.09 * u, top - 0.022 * u),
		Vector2(cx + hw - 0.09 * u, top - 0.022 * u), Vector2(cx + hw - 0.07 * u, top + 1)]), col)
	# lit arches of the concourse
	var n := 16
	var span := 2.0 * hw - 0.13 * u
	var step := span / n
	var aw := step * 0.58
	var ay := top + 0.032 * u
	for i in n:
		var ax := cx - hw + 0.065 * u + step * (i + 0.5)
		var glow := Color(0.78, 0.42, 0.18, 0.55 + 0.25 * sin(i * 1.7))
		c.draw_rect(Rect2(ax - aw * 0.5, ay, aw, base - ay - 3.0), glow)
		c.draw_circle(Vector2(ax, ay), aw * 0.5, glow)
	# rim line
	c.draw_line(Vector2(cx - hw + 0.05 * u, top), Vector2(cx + hw - 0.05 * u, top), Color(C_RIM, 0.35), 2.0)
	# light towers
	for lx in [cx - hw + 0.04 * u, cx - 0.09 * u, cx + 0.09 * u, cx + hw - 0.04 * u]:
		var ty := top - 0.12 * u
		c.draw_line(Vector2(lx, top), Vector2(lx, ty), col, 3.0)
		c.draw_rect(Rect2(lx - 0.022 * u, ty - 0.016 * u, 0.044 * u, 0.016 * u), Color(1.0, 0.94, 0.82))
		for k in 3:
			c.draw_line(Vector2(lx - 0.022 * u, ty - 0.016 * u + k * 0.0055 * u), Vector2(lx + 0.022 * u, ty - 0.016 * u + k * 0.0055 * u), col, 1.0)


func _draw_water_tower(c: Control) -> void:
	var u := _H
	var cx := 0.875 * _W
	var base := _H * 0.815
	var tb := _H * 0.60
	var tt := _H * 0.545
	var hw := 0.056 * u
	var col := C_FAR.lightened(0.02)
	for s in [-1.0, -0.35, 0.35, 1.0]:
		c.draw_line(Vector2(cx + s * 0.064 * u, base), Vector2(cx + s * 0.040 * u, tb), col, 5.0)
	for k in 3:
		var y0 := lerpf(base, tb, k / 3.0)
		var y1 := lerpf(base, tb, (k + 1) / 3.0)
		var w0 := lerpf(0.064, 0.040, k / 3.0) * u
		var w1 := lerpf(0.064, 0.040, (k + 1) / 3.0) * u
		c.draw_line(Vector2(cx - w0, y0), Vector2(cx + w1, y1), col, 2.0)
		c.draw_line(Vector2(cx + w0, y0), Vector2(cx - w1, y1), col, 2.0)
		c.draw_line(Vector2(cx - w1, y1), Vector2(cx + w1, y1), col, 2.0)
	var bowl := PackedVector2Array()
	for i in 17:
		var a := PI * i / 16.0
		bowl.append(Vector2(cx + hw * cos(a), tb + 0.028 * u * sin(a)))
	c.draw_colored_polygon(bowl, col)
	c.draw_rect(Rect2(cx - hw, tt, hw * 2.0, tb - tt + 1.0), col)
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx - hw - 0.006 * u, tt + 1), Vector2(cx, tt - 0.034 * u),
		Vector2(cx + hw + 0.006 * u, tt + 1)]), col)
	c.draw_line(Vector2(cx, tt - 0.034 * u), Vector2(cx, tt - 0.05 * u), col, 2.0)
	# old-gold band + catwalk
	c.draw_rect(Rect2(cx - hw, tt + 0.017 * u, hw * 2.0, 0.013 * u), Color(0.52, 0.40, 0.22))
	c.draw_line(Vector2(cx - hw - 0.012 * u, tb), Vector2(cx + hw + 0.012 * u, tb), col.lightened(0.05), 2.0)
	# rim light on the sunset side
	c.draw_line(Vector2(cx - hw, tt), Vector2(cx - hw, tb), Color(C_RIM, 0.30), 2.0)


func _draw_mid(c: Control) -> void:
	var u := _H
	c.draw_rect(Rect2(-80, _H * 0.865, _W + 160, _H * 0.2), C_MID)
	for b in _mid_bldgs:
		var r: Rect2 = b["r"]
		c.draw_rect(r, C_MID)
		match int(b["roof"]):
			1:
				c.draw_colored_polygon(PackedVector2Array([r.position, Vector2(r.position.x + r.size.x * 0.5,
					r.position.y - minf(r.size.x * 0.28, 0.05 * u)), Vector2(r.end.x, r.position.y)]), C_MID)
			2:
				for k in int(r.size.x / 22.0):
					c.draw_rect(Rect2(r.position.x + k * 22.0, r.position.y - 6.0, 11.0, 7.0), C_MID)
			3:
				var tx := r.position.x + r.size.x * 0.7
				c.draw_rect(Rect2(tx, r.position.y - 0.026 * u, 0.018 * u, 0.016 * u), C_MID)
				c.draw_line(Vector2(tx + 2, r.position.y - 0.01 * u), Vector2(tx + 2, r.position.y), C_MID, 2.0)
				c.draw_line(Vector2(tx + 0.018 * u - 2, r.position.y - 0.01 * u), Vector2(tx + 0.018 * u - 2, r.position.y), C_MID, 2.0)
	for i in _mid_wins.size():
		c.draw_rect(_mid_wins[i], _mid_win_cols[i])
	_draw_plant(c)
	_draw_bell_tower(c)
	_draw_crane(c)


func _draw_plant(c: Control) -> void:
	var u := _H
	var x0 := 0.235 * _W
	c.draw_rect(Rect2(x0, _H * 0.79, 0.13 * u, _H * 0.1), C_MID)
	c.draw_colored_polygon(PackedVector2Array([Vector2(x0, _H * 0.79), Vector2(x0 + 0.065 * u, _H * 0.765),
		Vector2(x0 + 0.13 * u, _H * 0.79)]), C_MID)
	for sx in _stack_xs():
		var top: float = sx.y
		var cx: float = sx.x
		c.draw_colored_polygon(PackedVector2Array([Vector2(cx - 0.013 * u, _H * 0.80), Vector2(cx - 0.009 * u, top),
			Vector2(cx + 0.009 * u, top), Vector2(cx + 0.013 * u, _H * 0.80)]), C_MID)
		for k in 2:
			var by := top + (0.02 + 0.03 * k) * u
			c.draw_line(Vector2(cx - 0.0095 * u, by), Vector2(cx + 0.0095 * u, by), Color(C_RIM, 0.22), 2.0)
		c.draw_line(Vector2(cx - 0.009 * u, top), Vector2(cx - 0.0125 * u, _H * 0.80), Color(C_RIM, 0.18), 2.0)


func _stack_xs() -> Array[Vector2]:
	var x0 := 0.235 * _W
	return [Vector2(x0 + 0.035 * _H, _H * 0.47), Vector2(x0 + 0.090 * _H, _H * 0.51)]


const BELL_S := 0.74


func _bell() -> Dictionary:
	return {"x": 0.715 * _W, "w": 0.078 * _H}


## Maps a design-space y fraction on the Bell Tower to screen y (tower is scaled about its base).
func _bell_y(fy: float) -> float:
	var gy := _H * 0.895
	return gy - (gy - fy * _H) * BELL_S


func _draw_bell_tower(c: Control) -> void:
	var b := _bell()
	var bx: float = b["x"]
	var w: float = b["w"]
	var H := _H
	var gy := H * 0.895
	c.draw_set_transform(Vector2(bx, gy) * (1.0 - BELL_S), 0.0, Vector2(BELL_S, BELL_S))
	var col := Color(0.085, 0.048, 0.045)
	# plinth + shaft (red brick, warmed from below by the burning horizon)
	c.draw_rect(Rect2(bx - w * 0.64, H * 0.835, w * 1.28, H * 0.06), col)
	var sh_top := Color(0.075, 0.043, 0.043)
	var sh_bot := Color(0.17, 0.08, 0.055)
	c.draw_polygon(PackedVector2Array([Vector2(bx - w * 0.5, H * 0.30), Vector2(bx + w * 0.5, H * 0.30), Vector2(bx + w * 0.5, H * 0.84), Vector2(bx - w * 0.5, H * 0.84)]),
		PackedColorArray([sh_top, sh_top, sh_bot, sh_bot]))
	# brick courses + pilasters
	var yy := H * 0.31
	while yy < H * 0.835:
		c.draw_line(Vector2(bx - w * 0.5, yy), Vector2(bx + w * 0.5, yy), Color(1, 1, 1, 0.022), 1.0)
		yy += 13.0
	for px in [-0.32, 0.32]:
		c.draw_rect(Rect2(bx + w * float(px) - 2.0, H * 0.305, 4.0, H * 0.53), Color(0, 0, 0, 0.35))
	# stairwell slits
	for k in 4:
		c.draw_rect(Rect2(bx - 2.0, H * (0.42 + k * 0.095), 4.0, H * 0.026), Color(C_WIN, 0.55 - k * 0.08))
	# cornice + belfry
	c.draw_rect(Rect2(bx - w * 0.6, H * 0.290, w * 1.2, H * 0.013), col)
	c.draw_rect(Rect2(bx - w * 0.53, H * 0.214, w * 1.06, H * 0.08), col)
	c.draw_rect(Rect2(bx - w * 0.62, H * 0.203, w * 1.24, H * 0.013), col)
	# lit arched openings with bells
	for ox in [-0.31, 0.0, 0.31]:
		var cx := bx + w * float(ox)
		var ow := w * 0.2
		var top := H * 0.240
		c.draw_rect(Rect2(cx - ow * 0.5, top, ow, H * 0.046), C_BELL)
		c.draw_circle(Vector2(cx, top), ow * 0.5, C_BELL)
		c.draw_colored_polygon(PackedVector2Array([Vector2(cx - ow * 0.18, top + H * 0.004), Vector2(cx + ow * 0.18, top + H * 0.004),
			Vector2(cx + ow * 0.34, top + H * 0.024), Vector2(cx - ow * 0.34, top + H * 0.024)]), Color(0.25, 0.12, 0.05))
	# stepped cap, finials, spire
	c.draw_rect(Rect2(bx - w * 0.48, H * 0.189, w * 0.96, H * 0.015), col)
	c.draw_rect(Rect2(bx - w * 0.36, H * 0.176, w * 0.72, H * 0.014), col)
	c.draw_colored_polygon(PackedVector2Array([Vector2(bx - w * 0.24, H * 0.177), Vector2(bx, H * 0.118),
		Vector2(bx + w * 0.24, H * 0.177)]), col)
	for fx in [-0.56, 0.56]:
		var fxp := bx + w * float(fx)
		c.draw_colored_polygon(PackedVector2Array([Vector2(fxp - w * 0.07, H * 0.204), Vector2(fxp, H * 0.172),
			Vector2(fxp + w * 0.07, H * 0.204)]), col)
	# rim light (backlit by the horizon glow)
	for side in [-1.0, 1.0]:
		var ex := bx + float(side) * w * 0.5 - (2.0 if side > 0.0 else 0.0)
		c.draw_polygon(PackedVector2Array([Vector2(ex, H * 0.305), Vector2(ex + 2.0, H * 0.305),
			Vector2(ex + 2.0, H * 0.835), Vector2(ex, H * 0.835)]),
			PackedColorArray([Color(C_RIM, 0.10), Color(C_RIM, 0.10), Color(C_RIM, 0.55), Color(C_RIM, 0.55)]))
	c.draw_line(Vector2(bx - w * 0.62, H * 0.203), Vector2(bx + w * 0.62, H * 0.203), Color(C_RIM, 0.30), 1.5)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _crane() -> Dictionary:
	return {"x": 0.955 * _W, "y": _H * 0.255}


func _draw_crane(c: Control) -> void:
	var u := _H
	var cr := _crane()
	var mx: float = cr["x"]
	var jy: float = cr["y"]
	var col := C_MID.lightened(0.02)
	var hw := 0.014 * u
	# mast lattice
	c.draw_line(Vector2(mx - hw, _H * 0.87), Vector2(mx - hw, jy), col, 3.0)
	c.draw_line(Vector2(mx + hw, _H * 0.87), Vector2(mx + hw, jy), col, 3.0)
	var y := _H * 0.87
	var flip := false
	while y > jy + 2.0:
		var y2 := maxf(y - hw * 2.0, jy)
		c.draw_line(Vector2(mx + (hw if flip else -hw), y), Vector2(mx + (-hw if flip else hw), y2), col, 2.0)
		flip = not flip
		y = y2
	# jib + counter-jib
	var jl := mx - 0.34 * u
	var jr := mx + 0.09 * u
	c.draw_line(Vector2(jl, jy), Vector2(jr, jy), col, 3.0)
	c.draw_line(Vector2(jl + 0.01 * u, jy + 0.016 * u), Vector2(mx, jy + 0.016 * u), col, 2.0)
	var xx := jl + 0.01 * u
	flip = false
	while xx < mx - 2.0:
		var x2 := minf(xx + 0.016 * u, mx)
		c.draw_line(Vector2(xx, jy + (0.016 * u if flip else 0.0)), Vector2(x2, jy + (0.0 if flip else 0.016 * u)), col, 1.5)
		flip = not flip
		xx = x2
	c.draw_rect(Rect2(jr - 0.04 * u, jy, 0.034 * u, 0.026 * u), col)  # counterweight
	# apex + pendant ties
	var ay := jy - 0.06 * u
	c.draw_colored_polygon(PackedVector2Array([Vector2(mx - hw, jy), Vector2(mx, ay), Vector2(mx + hw, jy)]), col)
	c.draw_line(Vector2(mx, ay), Vector2(jl + 0.06 * u, jy), col, 1.5)
	c.draw_line(Vector2(mx, ay), Vector2(jr - 0.01 * u, jy), col, 1.5)
	# hoist line with a dangling girder
	var hx := mx - 0.24 * u
	c.draw_line(Vector2(hx, jy + 0.016 * u), Vector2(hx, _H * 0.47), col, 1.5)
	c.draw_line(Vector2(hx, _H * 0.47), Vector2(hx - 0.05 * u, _H * 0.49), col, 1.0)
	c.draw_line(Vector2(hx, _H * 0.47), Vector2(hx + 0.05 * u, _H * 0.49), col, 1.0)
	c.draw_rect(Rect2(hx - 0.075 * u, _H * 0.49, 0.15 * u, 0.012 * u), col)
	c.draw_line(Vector2(hx - 0.075 * u, _H * 0.49), Vector2(hx + 0.075 * u, _H * 0.49), Color(C_RIM, 0.35), 1.5)


func _fountain_x() -> float:
	return 0.585 * _W


func _draw_near(c: Control) -> void:
	var u := _H
	# ground
	var g := PackedVector2Array()
	var steps := 24
	for i in steps + 1:
		var gx := -80.0 + (_W + 160.0) * i / steps
		g.append(Vector2(gx, _H * (0.905 + 0.006 * sin(i * 1.3) + 0.004 * sin(i * 0.57))))
	g.append(Vector2(_W + 80.0, _H + 10.0))
	g.append(Vector2(-80.0, _H + 10.0))
	c.draw_colored_polygon(g, C_NEAR)
	for t in _trees:
		c.draw_circle(Vector2(t.x, t.y), t.z, C_TREE)
		c.draw_circle(Vector2(t.x - t.z * 0.6, t.y + t.z * 0.3), t.z * 0.7, C_TREE)
		c.draw_rect(Rect2(t.x - 2.0, t.y, 4.0, _H * 0.92 - t.y), C_TREE)
	for l in _lamps:
		c.draw_rect(Rect2(l.x - 2.0, l.y - 0.065 * u, 4.0, 0.065 * u), C_NEAR)
		c.draw_rect(Rect2(l.x - 0.008 * u, l.y - 0.07 * u, 0.016 * u, 0.007 * u), C_NEAR)
	_draw_fountain(c)
	_draw_girder(c)


func _draw_fountain(c: Control) -> void:
	var u := _H
	var fx := _fountain_x()
	var by := _H * 0.888
	var col := Color(0.035, 0.032, 0.04)
	c.draw_colored_polygon(PackedVector2Array([Vector2(fx - 0.12 * u, _H * 0.912), Vector2(fx - 0.105 * u, by),
		Vector2(fx + 0.105 * u, by), Vector2(fx + 0.12 * u, _H * 0.912)]), col)
	c.draw_line(Vector2(fx - 0.105 * u, by), Vector2(fx + 0.105 * u, by), Color(C_RIM, 0.35), 1.5)
	for sp in _spires():
		var b0: float = sp[0]
		var b1: float = sp[1]
		var ap: Vector2 = sp[2]
		c.draw_colored_polygon(PackedVector2Array([Vector2(fx + b0 * u, by), ap, Vector2(fx + b1 * u, by)]), col)
		c.draw_line(ap, Vector2(fx + b1 * u, by), Color(FeStyle.GOLD, 0.55), 2.0)
		c.draw_line(ap, Vector2(fx + b0 * u, by), Color(C_RIM, 0.18), 1.0)


func _spires() -> Array:
	var u := _H
	var fx := _fountain_x()
	return [
		[-0.040, -0.012, Vector2(fx - 0.024 * u, _H * 0.70)],
		[-0.013, 0.014, Vector2(fx + 0.003 * u, _H * 0.645)],
		[0.012, 0.040, Vector2(fx + 0.030 * u, _H * 0.715)],
	]


func _draw_girder(c: Control) -> void:
	var u := _H
	var top := _H * 0.952
	var th := 0.011 * u
	var gcol := Color(0.012, 0.011, 0.014)
	c.draw_rect(Rect2(-80, top, _W + 160, _H - top + 10), Color(0.006, 0.006, 0.008, 0.92))
	c.draw_rect(Rect2(-80, top, _W + 160, th), gcol)
	var x := -80.0
	var panel := 0.07 * u
	var up := true
	while x < _W + 80.0:
		var a := Vector2(x, top + th)
		var b := Vector2(x + panel, _H)
		if not up:
			a = Vector2(x, _H)
			b = Vector2(x + panel, top + th)
		c.draw_line(a, b, Color(0.03, 0.028, 0.03), 0.011 * u)
		up = not up
		x += panel
	c.draw_line(Vector2(-80, top), Vector2(_W + 80, top), Color(FeStyle.GOLD, 0.30), 1.5)
	var rx := -80.0
	while rx < _W + 80.0:
		var rp := Vector2(rx, top + th * 0.5)
		c.draw_circle(rp, 2.6, Color(0.07, 0.065, 0.06))
		c.draw_circle(rp + Vector2(-0.7, -0.7), 1.1, Color(FeStyle.GOLD, 0.45))
		rx += 0.0175 * u


# ------------------------------------------------------------------ animated layers
func _draw_fx_far(c: Control) -> void:
	var u := _H
	var o := _off(5.0)
	# horizon haze band
	c.draw_texture_rect(_soft, Rect2(o.x - 0.2 * _W, _H * 0.72 + o.y, _W * 1.4, _H * 0.16), false, Color(0.55, 0.26, 0.11, 0.30))
	# sky searchlights from behind the stadium
	for i in 2:
		var origin := Vector2(_W * (0.43 + 0.15 * i), _H * 0.80) + o
		var ang := -PI * 0.5 + sin(_t * 0.21 + i * 2.4) * 0.48 + (0.10 if i == 1 else -0.10)
		_beam(c, origin, ang, u * 1.05, 4.0, 0.075 * u, Color(1.0, 0.86, 0.62, 0.075))
	# stadium lights
	var cx := 0.50 * _W
	var hw := 0.27 * u
	var ty := _H * 0.742 - 0.12 * u - 0.008 * u
	for lx in [cx - hw + 0.04 * u, cx - 0.09 * u, cx + 0.09 * u, cx + hw - 0.04 * u]:
		var p := Vector2(lx, ty) + o
		c.draw_texture_rect(_soft, Rect2(p - Vector2(0.06, 0.04) * u, Vector2(0.12, 0.08) * u), false, Color(1.0, 0.85, 0.6, 0.35))
		c.draw_texture_rect(_soft, Rect2(p - Vector2(0.018, 0.012) * u, Vector2(0.036, 0.024) * u), false, Color(1, 1, 1, 0.6))


func _beam(c: Control, origin: Vector2, ang: float, length: float, w0: float, w1: float, col: Color) -> void:
	var dir := Vector2(cos(ang), sin(ang))
	var nrm := Vector2(-dir.y, dir.x)
	var end := origin + dir * length
	c.draw_polygon(PackedVector2Array([origin - nrm * w0, origin + nrm * w0, end + nrm * w1, end - nrm * w1]),
		PackedColorArray([col, col, Color(col, 0.0), Color(col, 0.0)]))
	# hot core
	var core := Color(col, col.a * 1.4)
	c.draw_polygon(PackedVector2Array([origin - nrm * w0 * 0.4, origin + nrm * w0 * 0.4, end + nrm * w1 * 0.25, end - nrm * w1 * 0.25]),
		PackedColorArray([core, core, Color(core, 0.0), Color(core, 0.0)]))


func _drone_pos(i: int) -> Vector2:
	var d := _drones[i]
	var x := d.x + sin(_t * 0.05 + d.z) * 0.05 + 0.01 * sin(_t * 0.31 + d.z * 2.0)
	var y := d.y + sin(_t * 0.9 + d.z) * 0.006
	return _px(x, y) + _off(10.0)


func _draw_fx_mid(c: Control) -> void:
	var u := _H
	var o := _off(12.0)
	var b := _bell()
	# belfry glow (pulses like a slow heartbeat)
	var pulse := 0.85 + 0.15 * sin(_t * 1.3)
	var bp := Vector2(b["x"], _bell_y(0.255)) + o
	c.draw_texture_rect(_soft, Rect2(bp - Vector2(0.11, 0.09) * u * BELL_S, Vector2(0.22, 0.18) * u * BELL_S), false, Color(1.0, 0.55, 0.2, 0.32 * pulse))
	c.draw_texture_rect(_soft, Rect2(bp - Vector2(0.05, 0.035) * u * BELL_S, Vector2(0.10, 0.07) * u * BELL_S), false, Color(1.0, 0.75, 0.4, 0.35 * pulse))
	# drone searchlights sweeping the quad
	for i in _drones.size():
		var p := _drone_pos(i) + Vector2(0, 0.006 * u)
		var ang := PI * 0.5 + sin(_t * 0.37 + _drones[i].z * 1.9) * 0.42
		var ground := _H * 0.89
		var length := (ground - p.y) / maxf(sin(ang), 0.3)
		_beam(c, p, ang, length, 3.0, 0.06 * u, Color(1.0, 0.30, 0.22, 0.20))
		var hit := p + Vector2(cos(ang), sin(ang)) * length
		c.draw_texture_rect(_soft, Rect2(hit - Vector2(0.09, 0.022) * u, Vector2(0.18, 0.044) * u), false, Color(1.0, 0.32, 0.22, 0.30))
	# robot eyes peeking out of dark windows
	for i in _robot_wins.size():
		var ph := fmod(_t * 0.17 + i * 0.37, 1.0)
		if ph < 0.22:
			var a := sin(ph / 0.22 * PI)
			var wp := _robot_wins[i] + o
			c.draw_rect(Rect2(wp + Vector2(-3, -1), Vector2(2, 2)), Color(C_ROBOT, a))
			c.draw_rect(Rect2(wp + Vector2(1, -1), Vector2(2, 2)), Color(C_ROBOT, a))
			c.draw_texture_rect(_soft, Rect2(wp - Vector2(10, 8), Vector2(20, 16)), false, Color(C_ROBOT, 0.35 * a))


func _draw_drones(c: Control) -> void:
	var u := _H
	var col := Color(0.035, 0.03, 0.04)
	for i in _drones.size():
		var p := _drone_pos(i)
		var w := 0.026 * u
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(-w * 0.5, 0), p + Vector2(-w * 0.3, -w * 0.18),
			p + Vector2(w * 0.3, -w * 0.18), p + Vector2(w * 0.5, 0), p + Vector2(w * 0.25, w * 0.2), p + Vector2(-w * 0.25, w * 0.2)]), col)
		for s in [-1.0, 1.0]:
			var arm := p + Vector2(float(s) * w * 0.9, -w * 0.22)
			c.draw_line(p + Vector2(float(s) * w * 0.4, -w * 0.08), arm, col, 2.0)
			var spin := 0.5 + 0.5 * sin(_t * 40.0 + i)
			c.draw_line(arm - Vector2(w * 0.32 * spin, 0), arm + Vector2(w * 0.32 * spin, 0), Color(0.2, 0.18, 0.2, 0.7), 1.5)


func _draw_steam(c: Control) -> void:
	var u := _H
	# boiler-plant stacks (mid depth)
	var om := _off(12.0)
	var stacks := _stack_xs()
	for si in stacks.size():
		_plume(c, stacks[si] + om, 16, 9.0 + si * 1.5, 0.30 * u, 0.20 * u, 0.012 * u, 0.085 * u, 0.20, si * 3.1)
	# steam vent by the fountain + manhole on the left (near depth)
	var on := _off(26.0)
	_plume(c, Vector2(0.41 * _W, _H * 0.915) + on, 10, 6.0, 0.13 * u, 0.06 * u, 0.012 * u, 0.06 * u, 0.12, 5.0)
	_plume(c, Vector2(0.80 * _W, _H * 0.92) + on, 10, 7.0, 0.15 * u, 0.08 * u, 0.012 * u, 0.065 * u, 0.10, 8.0)
	# rolling ground fog
	for i in 7:
		var fx := fmod(i * 0.23 + _t * (0.004 + 0.0015 * i), 1.4) - 0.2
		var fy := 0.885 + 0.012 * sin(i * 2.1)
		c.draw_texture_rect(_soft, Rect2(Vector2(fx * _W - 0.35 * u, _H * fy - 0.03 * u) + on * 0.6, Vector2(0.7 * u, 0.06 * u)),
			false, Color(0.42, 0.27, 0.24, 0.16))


func _plume(c: Control, src: Vector2, count: int, life: float, rise: float, drift: float, r0: float, r1: float,
		alpha: float, seed_f: float) -> void:
	for i in count:
		var a := fmod(_t / life + float(i) / count + seed_f * 0.13, 1.0)
		var wob := sin(_t * 0.5 + i * 1.7 + seed_f) * 0.012 * _H * a
		var p := src + Vector2(drift * a * a + wob, -rise * a)
		var r := lerpf(r0, r1, sqrt(a))
		var al := pow(sin(PI * a), 1.3) * alpha * (1.0 - 0.4 * a)
		var col := Color(0.92, 0.62, 0.45).lerp(Color(0.48, 0.45, 0.50), clampf(a * 1.4, 0.0, 1.0))
		c.draw_texture_rect(_soft, Rect2(p - Vector2(r, r * 0.85), Vector2(r * 2.0, r * 1.7)), false, Color(col, al))


func _draw_fx_near(c: Control) -> void:
	var u := _H
	var on := _off(26.0)
	var om := _off(12.0)
	var of := _off(5.0)
	# drone eyes
	for i in _drones.size():
		var p := _drone_pos(i) + Vector2(0, 0.004 * u)
		var flick := 0.8 + 0.2 * sin(_t * 9.0 + i * 3.0)
		c.draw_texture_rect(_soft, Rect2(p - Vector2(18, 18), Vector2(36, 36)), false, Color(C_ROBOT, 0.55 * flick))
		c.draw_circle(p, 3.0, Color(1.0, 0.55, 0.45, flick))
	# aviation blinkers (stacks, crane, water tower, bell tower)
	var lights: Array[Vector2] = []
	for s in _stack_xs():
		lights.append(s + om + Vector2(0, -3))
	var cr := _crane()
	lights.append(Vector2(cr["x"], float(cr["y"]) - 0.06 * u) + om)
	lights.append(Vector2(0.875 * _W, _H * 0.545 - 0.052 * u) + of)
	lights.append(Vector2(_bell()["x"], _bell_y(0.116)) + om)
	for i in lights.size():
		var on_amt := clampf(sin(_t * 2.6 + i * 1.3) * 3.0 - 1.5, 0.0, 1.0)
		c.draw_circle(lights[i], 2.5, Color(1.0, 0.2, 0.15, 0.4 + 0.6 * on_amt))
		c.draw_texture_rect(_soft, Rect2(lights[i] - Vector2(16, 16), Vector2(32, 32)), false, Color(1.0, 0.2, 0.12, 0.55 * on_amt))
	# lamps
	for l in _lamps:
		var lp := l + on + Vector2(0, -0.066 * u)
		c.draw_texture_rect(_soft, Rect2(lp - Vector2(0.06, 0.05) * u, Vector2(0.12, 0.10) * u), false, Color(1.0, 0.68, 0.32, 0.30))
		c.draw_texture_rect(_soft, Rect2(lp - Vector2(0.012, 0.007) * u, Vector2(0.024, 0.014) * u), false, Color(1.0, 0.9, 0.7, 0.8))
	# fountain jets: droplet arcs flowing from the spire tips
	var by := _H * 0.888
	for si in _spires().size():
		var sp: Array = _spires()[si]
		var ap: Vector2 = sp[2]
		ap += on
		for side in [-1.0, 1.0]:
			var reach := (0.05 + 0.012 * si) * u * float(side)
			var drop := by + on.y - ap.y
			for k in 14:
				var tt := fmod(float(k) / 14.0 + _t * 0.55 + si * 0.2, 1.0)
				var pos := ap + Vector2(reach * tt, -0.035 * u * sin(PI * tt * 0.5) * (1.0 - tt) + drop * tt * tt)
				c.draw_circle(pos, 1.6, Color(1.0, 0.9, 0.72, 0.45 * (1.0 - tt * 0.6)))
	var fxp := Vector2(_fountain_x(), by) + on
	c.draw_texture_rect(_soft, Rect2(fxp - Vector2(0.14, 0.035) * u, Vector2(0.28, 0.07) * u), false, Color(1.0, 0.72, 0.42, 0.20))
	# embers drifting up from the fires on the horizon
	for e in _embers:
		var a := fmod(e.y + _t * e.z, 1.0)
		var ex := fmod(e.x + sin(_t * 0.4 + e.x * 20.0) * 0.01 + a * 0.04, 1.0)
		var p := Vector2(ex * _W, _H * (1.0 - a * 0.55)) + on * 0.7
		var fl := 0.5 + 0.5 * sin(_t * 7.0 + e.x * 40.0)
		var al := sin(PI * a) * (0.35 + 0.45 * fl)
		c.draw_circle(p, e.w * 0.6, Color(1.0, 0.62, 0.22, al))
		c.draw_texture_rect(_soft, Rect2(p - Vector2(e.w, e.w) * 3.0, Vector2(e.w, e.w) * 6.0), false, Color(1.0, 0.45, 0.15, al * 0.35))
