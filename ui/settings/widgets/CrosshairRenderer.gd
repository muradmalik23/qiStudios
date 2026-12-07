extends RefCounted
## BOILER DOWN crosshair renderer (shared by the settings preview and the in-match HUD).
## Owner: Settings team. Depends on NOTHING from the menu (safe for the HUD to preload).
##
##   const CrosshairRenderer := preload("res://ui/settings/widgets/CrosshairRenderer.gd")
##   func _draw() -> void:
##       CrosshairRenderer.draw(self, size * 0.5, Settings.get_value("gameplay", "crosshair"))
##
## cfg keys (Settings `gameplay/crosshair`): style, color (hex, no '#'), size, gap, thickness,
## outline, outline_thickness, opacity, center_dot. Missing keys fall back to defaults.
## Units are 1440p-base canvas units. The renderer converts them to REAL screen pixels using the
## item's canvas + window-stretch transform, rounds every length to whole pixels and draws in
## screen space, so lines stay crisp at 1080p/1440p/4K (no half-pixel blur from canvas stretch).
## `scale` multiplies all lengths (preview zoom, optional hud_scale); `spread` (units) widens the
## gap / circle radius for dynamic bloom. The outline is drawn first (as a frame around each fill
## so translucent crosshairs don't double-darken), fills on top.

const STYLES: Array = ["cross", "dot", "cross_dot", "circle", "circle_dot", "t_shape", "chevron"]
const DEFAULT_CFG: Dictionary = {
	"style": "cross", "color": "6cff5a", "size": 10.0, "gap": 4.0, "thickness": 2.0,
	"outline": true, "outline_thickness": 1.0, "opacity": 1.0, "center_dot": false,
}
const DEFAULT_COLOR: Color = Color(0.4235, 1.0, 0.3529, 1.0)
const OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 1.0)


## cfg with every key present (unknown/missing -> default). Never mutates the input.
static func normalized(cfg: Dictionary) -> Dictionary:
	var out: Dictionary = DEFAULT_CFG.duplicate()
	if cfg == null:
		return out
	for k: Variant in DEFAULT_CFG.keys():
		if cfg.has(k) and cfg[k] != null:
			out[k] = cfg[k]
	if not STYLES.has(str(out["style"])):
		out["style"] = "cross"
	return out


## Applies accessibility overrides (high-contrast HUD forces a solid, outlined crosshair).
static func effective_cfg(cfg: Dictionary, high_contrast: bool = false) -> Dictionary:
	var c: Dictionary = normalized(cfg)
	if high_contrast:
		c["outline"] = true
		c["outline_thickness"] = maxf(float(c["outline_thickness"]), 1.5)
		c["opacity"] = 1.0
	return c


## "6cff5a" / "#6CFF5A" -> Color (alpha 1). Invalid -> default green.
static func parse_color(hex: Variant) -> Color:
	var s: String = str(hex).strip_edges().trim_prefix("#")
	if s.is_empty() or not Color.html_is_valid(s):
		return DEFAULT_COLOR
	var c: Color = Color.html(s)
	c.a = 1.0
	return c


static func _px(v: float) -> int:
	return maxi(1, roundi(v))


static func _frame(r: Rect2, o: float, out: Array) -> void:
	if o <= 0.0:
		return
	out.append({"type": "rect", "rect": Rect2(r.position.x - o, r.position.y - o, r.size.x + 2.0 * o, o)})
	out.append({"type": "rect", "rect": Rect2(r.position.x - o, r.end.y, r.size.x + 2.0 * o, o)})
	out.append({"type": "rect", "rect": Rect2(r.position.x - o, r.position.y, o, r.size.y)})
	out.append({"type": "rect", "rect": Rect2(r.end.x, r.position.y, o, r.size.y)})


## Pure geometry (screen pixels). `center` is in screen pixels, `unit` = screen px per crosshair unit.
## Returns {outlines:[shape], fills:[shape], color:Color, outline_color:Color, t, g, L, o}.
## shape = {type:"rect", rect} | {type:"arc", c, r, w} | {type:"poly", pts:PackedVector2Array, w}.
static func build_shapes(cfg: Dictionary, center: Vector2, unit: float = 1.0, spread: float = 0.0) -> Dictionary:
	var c: Dictionary = normalized(cfg)
	var style: String = str(c["style"])
	unit = maxf(unit, 0.01)
	var t: int = _px(float(c["thickness"]) * unit)
	var length: int = _px(float(c["size"]) * unit)
	var g: int = maxi(0, roundi((float(c["gap"]) + maxf(spread, 0.0)) * unit))
	var o: int = _px(float(c["outline_thickness"]) * unit) if bool(c["outline"]) else 0
	var opacity: float = clampf(float(c["opacity"]), 0.0, 1.0)
	var col: Color = parse_color(c["color"])
	col.a = opacity
	var ocol: Color = OUTLINE_COLOR
	ocol.a = opacity
	# Center "block" of t x t pixels around the center pixel (symmetric for odd t).
	var cp := Vector2(floorf(center.x), floorf(center.y))
	var lo: Vector2 = cp - Vector2.ONE * floorf((t - 1) * 0.5)
	var hi: Vector2 = lo + Vector2(t, t)
	var mid: Vector2 = (lo + hi) * 0.5
	var fills: Array = []
	var outlines: Array = []
	var rects: Array = []

	var want_cross: bool = style in ["cross", "cross_dot", "t_shape"]
	if want_cross:
		rects.append(Rect2(hi.x + g, lo.y, length, t))           # right
		rects.append(Rect2(lo.x - g - length, lo.y, length, t))  # left
		rects.append(Rect2(lo.x, hi.y + g, t, length))           # bottom
		if style != "t_shape":
			rects.append(Rect2(lo.x, lo.y - g - length, t, length))  # top
		if g == 0:
			rects.append(Rect2(lo, Vector2(t, t)))  # solid plus when gap is zero

	var dot_size: int = 0
	if style == "dot":
		dot_size = _px(float(c["size"]) * 0.4 * unit)
	elif style in ["cross_dot", "circle_dot"] or bool(c["center_dot"]):
		dot_size = t if t >= 2 else 3
	if dot_size > 0 and not (want_cross and g == 0 and dot_size <= t):
		var dlo: Vector2 = cp - Vector2.ONE * floorf((dot_size - 1) * 0.5)
		rects.append(Rect2(dlo, Vector2(dot_size, dot_size)))

	for r: Rect2 in rects:
		fills.append({"type": "rect", "rect": r})
		_frame(r, o, outlines)

	if style in ["circle", "circle_dot"]:
		var radius: float = float(maxi(2, roundi((float(c["size"]) + float(c["gap"]) + maxf(spread, 0.0)) * unit)))
		fills.append({"type": "arc", "c": mid, "r": radius, "w": float(t)})
		if o > 0:
			outlines.append({"type": "arc", "c": mid, "r": radius + t * 0.5 + o * 0.5, "w": float(o)})
			var inner: float = radius - t * 0.5 - o * 0.5
			if inner > o * 0.5:
				outlines.append({"type": "arc", "c": mid, "r": inner, "w": float(o)})
	elif style == "chevron":
		var apex: Vector2 = mid + Vector2(0, g)
		var arm: float = float(length) * 0.75
		var p0: Vector2 = apex + Vector2(-arm, arm)
		var p2: Vector2 = apex + Vector2(arm, arm)
		fills.append({"type": "poly", "pts": PackedVector2Array([p0, apex, p2]), "w": float(t)})
		if o > 0:
			# Extend the outline past the arm ends so the caps are outlined too.
			var e0: Vector2 = p0 + (p0 - apex).normalized() * o
			var e2: Vector2 = p2 + (p2 - apex).normalized() * o
			var ea: Vector2 = apex + Vector2(0, -o * 1.2)
			outlines.append({"type": "poly", "pts": PackedVector2Array([e0, ea, e2]), "w": float(t + 2 * o)})
	return {"outlines": outlines, "fills": fills, "color": col, "outline_color": ocol,
		"t": t, "g": g, "L": length, "o": o, "style": style}


## Local -> real screen-pixel transform of a CanvasItem (canvas layer + window stretch).
static func screen_transform(ci: CanvasItem) -> Transform2D:
	if ci == null or not ci.is_inside_tree():
		return Transform2D.IDENTITY
	var vp: Viewport = ci.get_viewport()
	if vp == null:
		return ci.get_global_transform_with_canvas()
	return vp.get_final_transform() * ci.get_global_transform_with_canvas()


## Draw call. Must be called from the CanvasItem's _draw() (or its `draw` signal).
static func draw(ci: CanvasItem, center: Vector2, cfg: Dictionary, scale: float = 1.0, spread: float = 0.0) -> void:
	if ci == null:
		return
	var to_screen: Transform2D = screen_transform(ci)
	var k: float = absf(to_screen.get_scale().x)
	if k < 0.001:
		to_screen = Transform2D.IDENTITY
		k = 1.0
	var shapes: Dictionary = build_shapes(cfg, to_screen * center, k * maxf(scale, 0.01), spread)
	ci.draw_set_transform_matrix(to_screen.affine_inverse())
	var col: Color = shapes["color"]
	var ocol: Color = shapes["outline_color"]
	for s: Dictionary in shapes["outlines"]:
		_draw_shape(ci, s, ocol)
	for s2: Dictionary in shapes["fills"]:
		_draw_shape(ci, s2, col)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _draw_shape(ci: CanvasItem, s: Dictionary, col: Color) -> void:
	match String(s["type"]):
		"rect":
			ci.draw_rect(s["rect"], col, true)
		"arc":
			var r: float = float(s["r"])
			var segs: int = clampi(int(r * 1.6), 24, 160)
			ci.draw_arc(s["c"], r, 0.0, TAU, segs, col, float(s["w"]), true)
		"poly":
			ci.draw_polyline(s["pts"], col, float(s["w"]), true)
