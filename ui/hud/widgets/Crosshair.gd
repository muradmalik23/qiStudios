extends "res://ui/hud/widgets/HudWidget.gd"
## Crosshair: driven by hud.settings.crosshair {style: cross|dot|circle|t|chevron, color, size, gap, thickness, outline, dot}.
## Values are in 1080p pixels (the Valorant/CS convention). They get scaled to the real framebuffer and snapped to whole
## physical pixels, so lines stay razor-sharp at 1080p, 1440p and 4K whatever the canvas stretch is.
## bloom(amount) briefly opens the gap (HitMarker calls it on hit).

const DEFAULTS := {"style": "cross", "color": "#4FFFD0", "size": 10.0, "gap": 5.0, "outline": true, "thickness": 2.0, "dot": true}

const RENDERER_PATH := "res://ui/settings/widgets/CrosshairRenderer.gd"
const BLOOM_SPREAD := 6.0          # crosshair units (1440p) of spread at full bloom

var _cfg: Dictionary = DEFAULTS.duplicate()
var _raw: Dictionary = {}          # settings.crosshair as given (for the Settings renderer)
var _renderer: Script = null       # Settings team's CrosshairRenderer (static draw); null => our fallback
var _units_1440 := false           # true when the cfg uses the Settings schema (1440p units)
var _col := Color("#4FFFD0")
var _show := true
var _bloom := 0.0
var _last_xf := Transform2D()

func _ready() -> void:
	if ResourceLoader.exists(RENDERER_PATH):
		var sc = load(RENDERER_PATH)
		if sc is Script and (sc as Script).can_instantiate():
			_renderer = sc
	on_settings_changed()

func on_settings_changed() -> void:
	var d: Dictionary = DEFAULTS.duplicate()
	_raw = {}
	if hud != null:
		var st = hud.get("settings")
		if st is Dictionary and st.get("crosshair") is Dictionary:
			_raw = st.crosshair
	# Settings schema -> fallback schema
	_units_1440 = _raw.has("center_dot") or _raw.has("outline_thickness") or _raw.has("opacity")
	d.merge(_raw, true)
	var sty := String(d.get("style", "cross")).to_lower()
	match sty:
		"cross_dot":
			d.style = "cross"; d.dot = true
		"circle_dot":
			d.style = "circle"; d.dot = true
		"t_shape":
			d.style = "t"
		"cross", "circle":
			if _units_1440:
				d.dot = bool(d.get("center_dot", false))
	if _raw.has("center_dot") and not sty.ends_with("_dot"):
		d.dot = bool(_raw.center_dot)
	_cfg = d
	_col = _parse_color(d.get("color", "#4FFFD0"))
	if d.has("opacity"):
		_col.a = clampf(float(d.opacity), 0.0, 1.0)
	queue_redraw()

func _parse_color(v) -> Color:
	if v is Color:
		return v
	if v is String or v is StringName:
		var s := String(v)
		if not s.begins_with("#") and s.is_valid_html_color():
			s = "#" + s
		return Color.from_string(s, Color("#4FFFD0"))
	if v is int:
		return HS.player_color(v)
	return Color("#4FFFD0")

## Briefly expands the crosshair gap (0..1).
func bloom(amount: float = 1.0) -> void:
	_bloom = clampf(maxf(_bloom, amount), 0.0, 1.0)
	queue_redraw()

func apply_state(s: Dictionary) -> void:
	var spec = s.get("spectate", {})
	var vis := int(s.get("life", 0)) == 0 and not bool(HS.g(spec, "active", false))
	if vis != _show:
		_show = vis
		queue_redraw()
	var xf := get_global_transform_with_canvas()
	if xf != _last_xf:
		_last_xf = xf
		queue_redraw()

func _process(delta: float) -> void:
	super(delta)
	if _bloom > 0.0:
		_bloom = maxf(0.0, _bloom - delta * 6.0)
		queue_redraw()

func _phys_xf() -> Transform2D:
	# canvas units -> physical framebuffer pixels (canvas_items stretch + our global transform)
	var vp := get_viewport()
	var s := 1.0
	if vp != null:
		var vis := vp.get_visible_rect().size
		var phys: Vector2 = Vector2(vp.size) if vp is Window or vp is SubViewport else vis
		if vis.y > 0.0:
			s = phys.y / vis.y
	return Transform2D().scaled(Vector2(s, s)) * get_global_transform()

func _draw() -> void:
	if not _show:
		return
	if _renderer != null:
		var cfg: Dictionary = _renderer.call(&"effective_cfg", _raw, HS.high_contrast)
		_renderer.call(&"draw", self, size * 0.5, cfg, 1.0, _bloom * BLOOM_SPREAD)
		return
	var xf := _phys_xf()
	var unit: float = absf(xf.get_scale().y)               # physical px per canvas unit (incl. hud_scale)
	if unit <= 0.0:
		return
	var k: float = unit if _units_1440 else unit * 1440.0 / 1080.0   # physical px per cfg unit
	var center_phys: Vector2 = xf * (size * 0.5)
	var c := Vector2(floor(center_phys.x), floor(center_phys.y))
	# draw in physical pixels, origin at the snapped center
	draw_set_transform_matrix(xf.affine_inverse() * Transform2D(0.0, c))
	var th: float = maxf(1.0, round(float(_cfg.get("thickness", 2.0)) * k))
	var ln: float = maxf(1.0, round(float(_cfg.get("size", 10.0)) * k))
	var gap: float = maxf(0.0, round((float(_cfg.get("gap", 5.0)) + _bloom * 4.0) * k))
	var outline := bool(_cfg.get("outline", true))
	var ow: float = maxf(1.0, round(float(_cfg.get("outline_thickness", 0.75 if not _units_1440 else 1.0)) * k))
	var col := _col
	if HS.high_contrast:                                    # match the Settings renderer: forced outline, full opacity
		outline = true
		col.a = 1.0
	var oc := Color(0, 0, 0, 0.9 * col.a)
	var h0: float = floor(th * 0.5)
	match String(_cfg.get("style", "cross")).to_lower():
		"dot":
			_disc(Vector2(0.5, 0.5), maxf(1.5, th * 1.1 + ln * 0.08), col, outline, oc, ow)
		"circle":
			var r: float = gap + ln * 0.5
			if outline:
				draw_arc(Vector2(0.5, 0.5), r, 0.0, TAU, 64, oc, th + ow * 2.0, true)
			draw_arc(Vector2(0.5, 0.5), r, 0.0, TAU, 64, col, th, true)
			if bool(_cfg.get("dot", true)):
				_dot_sq(th, h0, col, outline, oc, ow)
		"chevron":
			var w: float = ln
			var pts := PackedVector2Array([Vector2(-w, gap + w * 0.8), Vector2(0.5, gap), Vector2(w + 1.0, gap + w * 0.8)])
			if outline:
				draw_polyline(pts, oc, th + ow * 2.0, true)
			draw_polyline(pts, col, th, true)
			if bool(_cfg.get("dot", true)):
				_dot_sq(th, h0, col, outline, oc, ow)
		"t":
			_arms(gap, ln, th, h0, col, outline, oc, ow, false)
			if bool(_cfg.get("dot", true)):
				_dot_sq(th, h0, col, outline, oc, ow)
		_:
			_arms(gap, ln, th, h0, col, outline, oc, ow, true)
			if bool(_cfg.get("dot", true)):
				_dot_sq(th, h0, col, outline, oc, ow)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _arms(gap: float, ln: float, th: float, h0: float, col: Color, outline: bool, oc: Color, ow: float, top: bool) -> void:
	var rects: Array[Rect2] = [
		Rect2(gap + 1.0, -h0, ln, th),            # right
		Rect2(-gap - ln, -h0, ln, th),            # left
		Rect2(-h0, gap + 1.0, th, ln),            # bottom
	]
	if top:
		rects.append(Rect2(-h0, -gap - ln, th, ln))
	if outline:
		for r in rects:
			draw_rect(r.grow(ow), oc, true, -1.0, false)
	for r in rects:
		draw_rect(r, col, true, -1.0, false)

func _dot_sq(th: float, h0: float, col: Color, outline: bool, oc: Color, ow: float) -> void:
	var r := Rect2(-h0, -h0, th, th)
	if outline:
		draw_rect(r.grow(ow), oc, true, -1.0, false)
	draw_rect(r, col, true, -1.0, false)

func _disc(c: Vector2, r: float, col: Color, outline: bool, oc: Color, ow: float) -> void:
	if outline:
		draw_circle(c, r + ow, oc, true, -1.0, true)
	draw_circle(c, r, col, true, -1.0, true)
