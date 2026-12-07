extends Button
## Animated, chamfered BOILER DOWN button. Instantiate with:
##   const FeButton := preload("res://ui/frontend/FeButton.gd")
##   var b: Button = FeButton.new(); b.setup("PLAY", &"primary")
## Styles:
##   &"primary"   – filled Rush-Gold CTA (black text)
##   &"secondary" – translucent dark with hairline border; gold sweep-fill on hover
##   &"menu"      – large title-menu item: no box, gold bar slides in + text nudges right
##   &"ghost"     – small text-only (links, "copy", "refresh")
##   &"danger"    – like secondary but red sweep (Leave match / Quit)
## Mouse + keyboard: focus == hover visuals; Enter/Space activate (Button default).
## Animations are 80–120 ms. Sounds go through AudioDirector.play_ui (guarded).

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeApi := preload("res://ui/frontend/FeApi.gd")

@export var style: StringName = &"secondary"
@export var font_size: int = 28
@export var hint: String = ""          # small right-aligned hint (e.g. "ESC", "F")
@export var sublabel: String = ""      # optional second line (menu style)
@export var click_sound: StringName = &"click"
@export var chamfer: int = 10

var _h: float = 0.0    # hover/focus 0..1
var _p: float = 0.0    # press flash 0..1
var _tw: Tween
var _tp: Tween


func setup(caption: String, p_style: StringName = &"secondary", p_font_size: int = -1) -> Button:
	text = caption.to_upper()
	style = p_style
	if p_font_size > 0:
		font_size = p_font_size
	_apply_metrics()
	return self


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE


func _ready() -> void:
	_apply_metrics()
	mouse_entered.connect(_on_hover_in)
	mouse_exited.connect(_on_hover_out)
	focus_entered.connect(_on_hover_in)
	focus_exited.connect(_on_hover_out)
	button_down.connect(_on_down)
	pressed.connect(_on_pressed)
	resized.connect(queue_redraw)


func _sub_size() -> int:
	return clampi(int(font_size * 0.36), FeStyle.MIN_FONT, 26)


func _apply_metrics() -> void:
	# Keep native text for layout/min-size/tests, but make it invisible: we draw it ourselves.
	var clear := Color(0, 0, 0, 0)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
			"font_hover_pressed_color", "font_disabled_color", "font_outline_color"]:
		add_theme_color_override(c, clear)
	var e := StyleBoxEmpty.new()
	var pad_x := 30.0
	var pad_y := 14.0
	if style == &"menu":
		pad_x = 28.0
		pad_y = 6.0
	elif style == &"ghost":
		pad_x = 10.0
		pad_y = 6.0
	var hint_pad := 0.0
	if hint != "":
		hint_pad = FeStyle.tracked(&"semibold", 1).get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 26.0
	# boxed/ghost captions stay optically centred: mirror the hint gutter on the left
	e.content_margin_left = pad_x + (hint_pad if style != &"menu" else 0.0)
	e.content_margin_right = pad_x + hint_pad
	e.content_margin_top = pad_y
	e.content_margin_bottom = pad_y + (float(_sub_size()) + 14.0 if sublabel != "" else 0.0)
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(s, e)
	add_theme_font_override("font", _font())
	add_theme_font_size_override("font_size", font_size)
	queue_redraw()


func _font() -> Font:
	match style:
		&"menu":
			return FeStyle.tracked(&"bold", 4)
		&"ghost":
			return FeStyle.tracked(&"semibold", 2)
		_:
			return FeStyle.tracked(&"semibold", 3)


func _on_hover_in() -> void:
	if disabled:
		return
	if _h < 0.5:
		FeApi.ui_sound(&"hover")
	_tween_h(1.0)


func _on_hover_out() -> void:
	if has_focus() or is_hovered():
		return
	_tween_h(0.0)


func _tween_h(target: float) -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_method(_set_h, _h, target, FeStyle.ANIM_FAST)


func _set_h(v: float) -> void:
	_h = v
	queue_redraw()


func _set_p(v: float) -> void:
	_p = v
	queue_redraw()


func _on_down() -> void:
	if _tp != null and _tp.is_valid():
		_tp.kill()
	_p = 1.0
	queue_redraw()


func _on_pressed() -> void:
	FeApi.ui_sound(click_sound)
	if _tp != null and _tp.is_valid():
		_tp.kill()
	_tp = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tp.tween_method(_set_p, 1.0, 0.0, FeStyle.ANIM)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()


# ---------------------------------------------------------------- drawing
func _chamfer_poly(r: Rect2, c: float) -> PackedVector2Array:
	c = minf(c, minf(r.size.x, r.size.y) * 0.5)
	return PackedVector2Array([
		r.position + Vector2(c, 0), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.end.y - c), Vector2(r.end.x - c, r.end.y),
		Vector2(r.position.x, r.end.y), r.position + Vector2(0, c),
	])


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var f := _font()
	var fs := font_size
	var dis := disabled
	var h := 0.0 if dis else _h
	match style:
		&"menu":
			_draw_menu(r, f, fs, h, dis)
		&"ghost":
			_draw_ghost(r, f, fs, h, dis)
		_:
			_draw_boxed(r, f, fs, h, dis)


func _draw_boxed(r: Rect2, f: Font, fs: int, h: float, dis: bool) -> void:
	var poly := _chamfer_poly(r, chamfer)
	var accent := FeStyle.ALERT if style == &"danger" else FeStyle.GOLD_HOT
	var base: Color
	var border: Color
	var txt: Color
	if style == &"primary":
		# Primary is ALWAYS solid Rush gold; focus/hover is an offset outline + slight brighten.
		base = FeStyle.GOLD_HOT.lerp(Color(1.0, 0.80, 0.18), 0.18 * h) if not dis else Color(0.25, 0.23, 0.19, 0.65)
		border = base
		txt = FeStyle.BLACK if not dis else FeStyle.TEXT_MUTED
	else:
		base = Color(0.045, 0.045, 0.05, 0.94)  # near-opaque so backdrops don't bleed through
		if style == &"danger":
			border = Color(FeStyle.ALERT, 0.75).lerp(FeStyle.ALERT, h)
			txt = FeStyle.ALERT.lerp(FeStyle.TEXT, h)
		else:
			# Secondary focus = gold outline + faint gold wash; never a solid slab.
			border = FeStyle.LINE_STRONG.lerp(accent, h)
			txt = FeStyle.TEXT.lerp(FeStyle.GOLD_HOT, h)
		if dis:
			base = Color(0.06, 0.06, 0.07, 0.5)
			border = FeStyle.LINE
			txt = FeStyle.TEXT_MUTED
	draw_colored_polygon(poly, base)
	# sweep fill (secondary / danger)
	if style != &"primary" and h > 0.001:
		var sweep := Rect2(r.position, Vector2(r.size.x * h, r.size.y))
		var clip := Geometry2D.intersect_polygons(poly, PackedVector2Array([
			sweep.position, Vector2(sweep.end.x, sweep.position.y), sweep.end, Vector2(sweep.position.x, sweep.end.y)]))
		for cp in clip:
			draw_colored_polygon(cp, Color(accent, 0.14) if style != &"danger" else Color(accent, 0.85))
	# press flash
	if _p > 0.001:
		draw_colored_polygon(poly, Color(1, 1, 1, 0.18 * _p))
	# border
	var outline := poly.duplicate()
	outline.append(poly[0])
	draw_polyline(outline, border, 1.5 if h < 0.5 else 2.0, true)
	# primary focus/hover ring: offset outline outside the slab
	if style == &"primary" and not dis and h > 0.001:
		var ring := _chamfer_poly(r.grow(5.0), chamfer + 3.0)
		ring.append(ring[0])
		draw_polyline(ring, Color(FeStyle.GOLD_HOT, 0.85 * h), 2.0, true)
	_draw_caption(r, f, fs, txt, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	if hint != "":
		_draw_hint(r, txt)


func _draw_menu(r: Rect2, f: Font, fs: int, h: float, dis: bool) -> void:
	# subtle backing plate on hover
	if h > 0.001:
		var plate := Rect2(r.position, Vector2(r.size.x * (0.35 + 0.65 * h), r.size.y))
		var grad_poly := _chamfer_poly(plate, 8)
		draw_colored_polygon(grad_poly, Color(0.035, 0.035, 0.04, 0.88 * h))
		draw_colored_polygon(grad_poly, Color(FeStyle.GOLD, 0.10 * h))
	# gold bar slides in from the left
	var bar_h := r.size.y * (0.25 + 0.55 * h)
	draw_rect(Rect2(Vector2(0, (r.size.y - bar_h) * 0.5), Vector2(4 + 2 * h, bar_h)),
		Color(FeStyle.GOLD_HOT, 0.25 + 0.75 * h) if not dis else FeStyle.TEXT_MUTED)
	var txt := FeStyle.TEXT.lerp(FeStyle.GOLD_HOT, h) if not dis else FeStyle.TEXT_MUTED
	if _p > 0.001:
		txt = txt.lerp(Color.WHITE, _p * 0.6)
	_draw_caption(r, f, fs, txt, HORIZONTAL_ALIGNMENT_LEFT, 14.0 * h)
	if sublabel != "":
		var sf := FeStyle.font(&"regular")
		var sfs := _sub_size()
		var y := r.size.y - get_theme_stylebox("normal").get_margin(SIDE_BOTTOM) + sfs + 6
		draw_string(sf, Vector2(28 + 14.0 * h, y), sublabel, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs,
			Color(FeStyle.TEXT_DIM.lerp(FeStyle.TEXT, 0.25 * h), 0.95 + 0.05 * h))
	if hint != "":
		_draw_hint(r, txt)


func _draw_ghost(r: Rect2, f: Font, fs: int, h: float, dis: bool) -> void:
	var txt := FeStyle.GOLD.lerp(FeStyle.GOLD_HOT, h) if not dis else FeStyle.TEXT_MUTED
	var gpoly := _chamfer_poly(r.grow(-1.0), 6)
	var gline := gpoly.duplicate()
	gline.append(gpoly[0])
	draw_polyline(gline, Color(FeStyle.GOLD, 0.35 * (1.0 - h)), 1.25, true)
	if h > 0.001:
		draw_colored_polygon(gpoly, Color(FeStyle.GOLD, 0.10 * h))
	_draw_caption(r, f, fs, txt, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var tw := f.get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x0 := (r.size.x - tw) * 0.5
	draw_line(Vector2(x0, r.size.y - 4), Vector2(x0 + tw * h, r.size.y - 4), txt, 1.5)


func _draw_caption(r: Rect2, f: Font, fs: int, col: Color, align: int, nudge: float) -> void:
	var cap := text.to_upper()
	var sb := get_theme_stylebox("normal")
	var left := sb.get_margin(SIDE_LEFT)
	var right := sb.get_margin(SIDE_RIGHT)
	var top := sb.get_margin(SIDE_TOP)
	var bottom := sb.get_margin(SIDE_BOTTOM)
	var inner_h := r.size.y - top - bottom
	var asc := f.get_ascent(fs)
	var desc := f.get_descent(fs)
	var y := top + (inner_h - (asc + desc)) * 0.5 + asc
	var w := r.size.x - left - right
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		draw_string(f, Vector2(left, y), cap, HORIZONTAL_ALIGNMENT_CENTER, w, fs, col)
	else:
		draw_string(f, Vector2(left + nudge, y), cap, HORIZONTAL_ALIGNMENT_LEFT, w, fs, col)


func _draw_hint(r: Rect2, col: Color) -> void:
	var hf := FeStyle.tracked(&"semibold", 1)
	var hs := 18
	var tw := hf.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x
	var box := Rect2(Vector2(round(r.size.x - tw - 30), round((r.size.y - 28) * 0.5)), Vector2(round(tw + 14), 28))
	var bc := Color(col, 0.6)
	draw_polyline(PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end,
		Vector2(box.position.x, box.end.y), box.position]), bc, 1.5)
	draw_string(hf, Vector2(box.position.x + 7, box.position.y + 21), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hs, Color(col, 0.85))
