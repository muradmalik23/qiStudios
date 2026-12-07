extends "res://ui/hud/widgets/HudWidget.gd"
## Sector capture bar (top-center below the boss slot, 640x84 @1440p). Visible while sector_capture.active.
## sector_capture:{active, name, progress(0..1), state:StringName, contested:bool}

const BX := 16.0
const BY := 40.0
const BH := 18.0

var _c: Dictionary = {}
var _show := 0.0
var _p := 0.0
var _last_active := false

func apply_state(s: Dictionary) -> void:
	var c = s.get("sector_capture", {})
	if not (c is Dictionary):
		c = {}
	var dt := get_process_delta_time()
	var act := bool(c.get("active", false))
	if act:
		_c = c
	var target := clampf(float(c.get("progress", _p)), 0.0, 1.0) if act else _p
	if act and not _last_active:
		_p = 0.0 if target > 0.05 else target
	_last_active = act
	if target < _p - 0.5:
		_p = target            # wrapped / reset
	_p = lerpf(_p, target, 1.0 - exp(-dt * 8.0))
	_show = move_toward(_show, 1.0 if act else 0.0, dt / (0.22 if act else 0.3))
	visible = _show > 0.001
	if visible:
		queue_redraw()        # sweep + pulse always animate while shown

func _draw() -> void:
	if _show <= 0.001:
		return
	var e := 1.0 - pow(1.0 - _show, 3.0)
	var a := clampf(_show * 1.4, 0.0, 1.0)
	draw_set_transform(Vector2(0, -14.0 * (1.0 - e)), 0.0, Vector2.ONE)
	var w := size.x
	var c := _c
	var contested := bool(c.get("contested", false)) or StringName(c.get("state", &"")) == &"contested"
	var cc := HS.sem(&"contested")
	var gold := HS.C_ACCENT_HOT
	var pulse := 0.5 + 0.5 * sin(_t * 6.5)
	# panel
	var pr := Rect2(0, 0, w, 84)
	var fill := HS.panel_color()
	draw_colored_polygon(HS.chamfer_poly(pr, [12.0, 0.0, 12.0, 0.0]), Color(fill, fill.a * a))
	var edge := HS.chamfer_poly(pr, [12.0, 0.0, 12.0, 0.0])
	edge.append(edge[0])
	var ecol := Color(cc, (0.35 + 0.55 * pulse) * a) if contested else Color(1, 1, 1, 0.14 * a)
	draw_polyline(edge, ecol, 1.6 if contested else 1.2, true)
	# state row
	var st_txt := "CONTESTED" if contested else String(c.get("state", "capturing")).to_upper()
	if st_txt == "" or st_txt == "ACTIVE":
		st_txt = "CAPTURING"
	# Say *whose* progress this is: players were reading "CONTESTED 66%" against the world label "HOLD 0%".
	var sidx := int(c.get("index", 0))
	if sidx > 0:
		st_txt = "SECTOR %d · %s" % [sidx, st_txt]
	var st_col := Color(cc, (0.55 + 0.45 * pulse) * a) if contested else Color(gold, a)
	var ic := Vector2(BX + 8, 22)
	# flag glyph
	draw_rect(Rect2(ic.x - 6, ic.y - 9, 2.5, 18), st_col)
	draw_colored_polygon(PackedVector2Array([ic + Vector2(-3.5, -9), ic + Vector2(8, -5.5), ic + Vector2(-3.5, -1.5)]), st_col)
	var lw := HS.draw_label(self, Vector2(BX + 24, 29), st_txt, 20, st_col, 0.14, &"bold")
	var nm := String(c.get("name", "SECTOR")).to_upper()
	var nmax := w - (BX + 24 + lw + 30) - BX
	var nw := HS.label_width(nm, 20, 0.06, &"bold")
	while nm.length() > 3 and nw > nmax:
		nm = nm.left(nm.length() - 1)
		nw = HS.label_width(nm + "...", 20, 0.06, &"bold")
		if nw <= nmax:
			nm += "..."
	_label_strong(Vector2(w - BX - nw, 29), nm, 20, Color(HS.text_color(), a), 0.06, &"bold")
	# bar
	var pct_txt := "%d%%" % int(floor(_p * 100.0))
	var lib_txt := "LIBERATED"
	var lib_w := HS.label_width(lib_txt, 18, 0.1, &"bold")
	var pct_w := 76.0
	var pw := pct_w + 8.0 + lib_w + 6.0
	var bw := w - BX * 2.0 - pw
	var br := Rect2(BX, BY, bw, BH)
	var skew := 8.0
	draw_colored_polygon(HS.slant_rect(br.grow(2.0), skew), Color(0, 0, 0, 0.5 * a))
	draw_colored_polygon(HS.slant_rect(br, skew), Color(1, 1, 1, 0.08 * a))
	var fw := bw * _p
	if fw > 1.0:
		var fr := Rect2(BX, BY, fw, BH)
		var fcol := gold if not contested else gold.lerp(cc, 0.25 * pulse)
		draw_colored_polygon(HS.slant_rect(fr, skew), Color(fcol, a))
		draw_colored_polygon(HS.slant_rect(Rect2(BX, BY, fw, 4.0), skew * 4.0 / BH), Color(1, 1, 1, 0.35 * a))
		# sweep: a soft light band travelling across the filled part
		var sp := fmod(_t * 0.55, 1.4) - 0.2
		var sx := BX + sp * fw
		var sw := 60.0
		var x0 := clampf(sx - sw, BX, BX + fw)
		var x1 := clampf(sx + sw, BX, BX + fw)
		if x1 - x0 > 1.0:
			var xm := clampf(sx, x0, x1)
			var hi := Color(1, 1, 1, 0.38 * a)
			var lo := Color(1, 1, 1, 0.0)
			var y0 := BY
			var y1 := BY + BH
			draw_polygon(PackedVector2Array([Vector2(x0 + skew, y0), Vector2(xm + skew, y0), Vector2(xm, y1), Vector2(x0, y1)]), PackedColorArray([lo, hi, hi, lo]))
			draw_polygon(PackedVector2Array([Vector2(xm + skew, y0), Vector2(x1 + skew, y0), Vector2(x1, y1), Vector2(xm, y1)]), PackedColorArray([hi, lo, lo, hi]))
		if contested:
			# hazard hatching over the fill
			var hx := BX - fmod(_t * 30.0, 16.0)
			while hx < BX + fw:
				var p0 := Vector2(clampf(hx, BX, BX + fw), BY + BH)
				var p1 := Vector2(clampf(hx + BH, BX, BX + fw + skew), BY)
				draw_line(p0, p1, Color(cc, 0.35 * a), 3.0, true)
				hx += 16.0
		# leading edge
		draw_line(Vector2(BX + fw + skew, BY - 3), Vector2(BX + fw, BY + BH + 3), Color(1, 1, 1, 0.9 * a), 2.0, true)
	# quarter ticks
	for i in range(1, 4):
		var tx := BX + bw * float(i) / 4.0
		draw_line(Vector2(tx + skew, BY), Vector2(tx + skew * 0.6, BY + 5), Color(0, 0, 0, 0.4 * a), 1.5)
	HS.draw_text(self, Vector2(w - BX - pw, BY + BH + 2), pct_txt, 30, Color(HS.text_color(), a), &"bold", HORIZONTAL_ALIGNMENT_RIGHT, pct_w)
	_label_strong(Vector2(w - BX - lib_w, BY + BH + 2), lib_txt, 18, Color(HS.text_color(), 0.86 * a), 0.1, &"bold")
	# hint row
	var hint := "ROBOTS ON THE POINT — CLEAR THEM TO RESUME" if contested else "HOLD THE ZONE"
	_label_strong(Vector2(BX, 79), hint, 18, Color(HS.text_color(), 0.86 * a), 0.08, &"semibold")
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Tracked uppercase label with a heavier dark outline (legible over bright skies).
func _label_strong(pos: Vector2, text: String, size: int, color: Color, tracking: float = 0.08, weight: StringName = &"semibold") -> float:
	var f := HS.font(weight)
	var x := pos.x
	var t := text.to_upper()
	# PERF: outlines first, then fills (keeps the canvas batch intact; see HudStyle.draw_label)
	var xs := PackedFloat32Array()
	xs.resize(t.length())
	var oc := Color(0, 0, 0, 0.78 * color.a)
	for i in t.length():
		var ch := t[i]
		xs[i] = x
		draw_string_outline(f, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, oc)
		x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + size * tracking
	for i in t.length():
		draw_string(f, Vector2(xs[i], pos.y), t[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return x - pos.x
