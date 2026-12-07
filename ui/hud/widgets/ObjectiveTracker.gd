extends "res://ui/hud/widgets/HudWidget.gd"
## Objective tracker (top-left under the minimap, 440x220 @1440p).
## objective:{title, subtitle, lines:[{text, done, progress}], distance, timer, pos}
## Title in tracked bold caps with a gold accent bar; checklist with animated completion; hides when empty.

const W := 440.0
const LINE_H := 42.0
const TOP := 74.0

var _obj: Dictionary = {}
var _vis := 0.0                 # 0..1 show/hide fade
var _title := ""
var _intro := 1.0               # 0..1 slide-in when the title changes
var _done_t: Dictionary = {}    # line index -> seconds since it became done (-1 = was done already)
var _prog: Dictionary = {}      # line index -> displayed progress (lerped)
var _sig := ""
var _idle := false              # perf: nothing animating and the objective dict is the same object as last frame

func apply_state(s: Dictionary) -> void:
	var o = s.get("objective", {})
	if not (o is Dictionary):
		o = {}
	if _idle and is_same(o, _obj) and not (hud != null and bool(hud.get("preview_mode"))):
		return   # PveHUD hands over a new dict whenever the objective is re-polled (4 Hz), so same object = no change
	_obj = o
	var title := String(o.get("title", ""))
	var want := 1.0 if title != "" else 0.0
	var dt := get_process_delta_time()
	var anim := false
	if title != _title:
		if title != "":
			_intro = 0.0
		_done_t.clear()
		_prog.clear()
		var lines0: Array = o.get("lines", [])
		for i in lines0.size():
			if bool(lines0[i].get("done", false)):
				_done_t[i] = -1.0
		_title = title
	_vis = move_toward(_vis, want, dt / 0.18)
	if _vis != want:
		anim = true
	if _intro < 1.0:
		_intro = minf(1.0, _intro + dt / 0.35)
		anim = true
	var lines: Array = o.get("lines", [])
	for i in lines.size():
		var ln = lines[i]
		var done := bool(ln.get("done", false))
		if done and not _done_t.has(i):
			_done_t[i] = 0.0
		elif not done and _done_t.has(i):
			_done_t.erase(i)
		if _done_t.has(i) and float(_done_t[i]) >= 0.0 and float(_done_t[i]) < 1.2:
			_done_t[i] = float(_done_t[i]) + dt
			anim = true
		var target := clampf(float(ln.get("progress", 0.0)), 0.0, 1.0)
		var cur := float(_prog.get(i, target))
		var nv := lerpf(cur, target, 1.0 - exp(-dt * 10.0))
		if absf(nv - target) < 0.002:
			nv = target
		else:
			anim = true
		_prog[i] = nv
	visible = _vis > 0.001
	var tmr := float(o.get("timer", 0.0))
	if tmr > 0.0 and tmr <= 10.0:
		anim = true
	var sig := "%s|%s|%d|%d|%d" % [title, String(o.get("subtitle", "")), int(o.get("distance", 0.0)), int(ceil(float(o.get("timer", 0.0)))), lines.size()]
	for ln in lines:
		sig += "|%s%s" % [String(ln.get("text", "")), str(ln.get("done", false))]
	if anim or sig != _sig:
		_sig = sig
		queue_redraw()
	_idle = not anim

func _draw() -> void:
	if _vis <= 0.001 or _title == "":
		return
	var ease_in := 1.0 - pow(1.0 - _intro, 3.0)
	var ox := -24.0 * (1.0 - ease_in)
	var alpha := _vis * clampf(_intro * 1.6, 0.0, 1.0)
	draw_set_transform(Vector2(ox, 0), 0.0, Vector2.ONE)
	var o := _obj
	var lines: Array = o.get("lines", [])
	var n := mini(lines.size(), 3)
	# title layout first: shrink 26 -> 22, then wrap to 2 rows (ellipsis only as a last resort) and push the rest down
	var right := W - 14.0
	var timer := float(o.get("timer", 0.0))
	var chip_w := 0.0
	var tt := ""
	var tw2 := 0.0
	if timer > 0.0:
		tt = "%d:%02d" % [int(timer / 60.0), int(timer) % 60]
		tw2 = HS.text_width(tt, 22, &"bold")
		chip_w = tw2 + 18.0 + 10.0
	var tmax := W - 30.0 - chip_w
	var tsz := 26
	var tu := _title.to_upper()
	while tsz > 22 and HS.label_width(tu, tsz, 0.05, &"bold") > tmax:
		tsz -= 1
	var trows: Array = [tu]
	if HS.label_width(tu, tsz, 0.05, &"bold") > tmax:
		trows = _wrap_label(tu, tsz, 0.05, &"bold", tmax, W - 30.0)
	var ex := 28.0 * float(trows.size() - 1)
	# lay out lines first (wrapped to <= 2 rows each) so the panel fits them
	var lay: Array = []
	var h := TOP + ex
	for i in n:
		var L := _layout_line(i, lines[i])
		lay.append(L)
		h += float(L.h)
	h += 8.0 if n > 0 else -6.0
	# backing: soft dark panel with gold accent strip
	var pr := Rect2(0, 0, W, h)
	draw_colored_polygon(HS.chamfer_poly(pr, [0.0, 12.0, 0.0, 0.0]), Color(HS.panel_color(), HS.panel_color().a * 0.85 * alpha))
	var edge := HS.chamfer_poly(pr, [0.0, 12.0, 0.0, 0.0])
	edge.append(edge[0])
	draw_polyline(edge, Color(1, 1, 1, 0.10 * alpha), 1.2, true)
	draw_rect(Rect2(0, 0, 5, 62 + ex), Color(HS.C_ACCENT, alpha))
	draw_rect(Rect2(5, 0, 2, 62 + ex), Color(HS.C_ACCENT_HOT, 0.35 * alpha))
	# title row (timer chip at right) / subtitle row (distance at right)
	var dist := float(o.get("distance", -1.0))
	var dist_w := 0.0
	if dist >= 0.0 and o.has("distance"):
		var dt := "%d m" % int(round(dist))
		var tw := HS.text_width(dt, 22, &"bold")
		HS.draw_text(self, Vector2(right - tw, 60 + ex), dt, 22, Color(HS.text_color(), alpha), &"bold")
		var dc := Vector2(right - tw - 13, 52 + ex)
		draw_colored_polygon(PackedVector2Array([dc + Vector2(0, -8), dc + Vector2(8, 0), dc + Vector2(0, 8), dc + Vector2(-8, 0)]), Color(0, 0, 0, 0.5 * alpha))
		draw_colored_polygon(PackedVector2Array([dc + Vector2(0, -6), dc + Vector2(6, 0), dc + Vector2(0, 6), dc + Vector2(-6, 0)]), Color(HS.C_ACCENT_HOT, alpha))
		dist_w = tw + 30.0
	if timer > 0.0:
		var urgent := timer <= 10.0
		var tc := HS.sem(&"enemy") if urgent else HS.C_WARN
		var tr := Rect2(right - tw2 - 18, 10, tw2 + 18, 28)
		var pulse := (0.6 + 0.4 * sin(_t * 8.0)) if urgent else 1.0
		draw_colored_polygon(HS.chamfer_poly(tr, [0.0, 6.0, 0.0, 6.0]), Color(tc, 0.24 * alpha))
		HS.draw_text(self, Vector2(tr.position.x + 9, 32), tt, 22, Color(tc, alpha * pulse), &"bold")
	for r in trows.size():
		HS.draw_label(self, Vector2(18, 34 + 28.0 * r), String(trows[r]), tsz, Color(HS.text_color(), alpha), 0.05, &"bold")
	var sub := String(o.get("subtitle", ""))
	if sub != "":
		var sc := HS.C_ACCENT_HOT.lerp(Color.WHITE, 0.25) if not HS.high_contrast else Color.WHITE
		_label_strong(Vector2(18, 59 + ex), _fit(sub.to_upper(), 18, 0.1, &"bold", W - 34.0 - dist_w), 18, Color(sc, alpha), 0.1, &"bold")
	# checklist
	var y := TOP + ex
	for i in n:
		_draw_line(i, lines[i], lay[i], y, alpha)
		y += float(lay[i].h)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

const TXT_SZ := 22
const ROW_H := 26.0
const PCT_W := 58.0

## Wraps the line text to <= 2 rows (ellipsis on the 2nd) and returns {rows, bar, h}.
func _layout_line(i: int, ln: Dictionary) -> Dictionary:
	var done := bool(ln.get("done", false))
	var p := float(_prog.get(i, ln.get("progress", 0.0)))
	var bar := not done and p > 0.0 and p < 1.0
	var tmax := W - 52.0 - 14.0 - (PCT_W if bar else 0.0)
	var rows := _wrap(String(ln.get("text", "")), TXT_SZ, tmax, 2)
	var hh := 36.0 + ROW_H * float(rows.size() - 1) + (8.0 if bar else 0.0)
	return {"rows": rows, "bar": bar, "h": hh}

func _wrap(t: String, sz: int, maxw: float, max_rows: int) -> Array:
	var words := t.strip_edges().split(" ", false)
	var rows: Array = []
	var cur := ""
	var idx := 0
	while idx < words.size():
		var wd: String = words[idx]
		var trial := wd if cur == "" else cur + " " + wd
		if HS.text_width(trial, sz) <= maxw or cur == "":
			cur = trial
			idx += 1
		else:
			rows.append(cur)
			cur = ""
			if rows.size() == max_rows - 1:
				break
	if rows.size() == max_rows - 1 and idx < words.size():
		var rest := cur
		for j in range(idx, words.size()):
			rest = words[j] if rest == "" else rest + " " + words[j]
		rows.append(_fit_text(rest, sz, maxw))
	else:
		rows.append(_fit_text(cur, sz, maxw))
	if rows.is_empty():
		rows.append("")
	return rows

func _draw_line(i: int, ln: Dictionary, L: Dictionary, y: float, alpha: float) -> void:
	var done := bool(ln.get("done", false))
	var p := float(_prog.get(i, ln.get("progress", 0.0)))
	var dtm := float(_done_t.get(i, -1.0))
	var fresh := dtm >= 0.0 and dtm < 1.2
	var k := clampf(dtm / 0.25, 0.0, 1.0) if fresh else 1.0   # check pop / strike sweep
	var box := Rect2(18, y + 4, 22, 22)
	var gold := HS.C_ACCENT_HOT
	var ta := alpha * (0.55 if done and not fresh else 1.0)
	if done and fresh:
		ta = alpha * lerpf(1.0, 0.55, clampf((dtm - 0.6) / 0.5, 0.0, 1.0))
	# checkbox
	draw_rect(box.grow(1.5), Color(0, 0, 0, 0.45 * alpha))
	if done:
		var fill := box.grow(-(1.0 - k) * 6.0)
		draw_rect(fill, Color(gold, alpha * (0.9 if fresh else 0.6)))
		var c := box.get_center()
		var chk := PackedVector2Array([c + Vector2(-6, 0), c + Vector2(-2, 5), c + Vector2(7, -6)])
		draw_polyline(chk, Color(0.05, 0.05, 0.06, alpha * k), 3.0, true)
		if fresh:
			# flash ring expanding from the box
			var fk := clampf(dtm / 0.6, 0.0, 1.0)
			draw_rect(box.grow(2.0 + fk * 10.0), Color(gold, 0.6 * (1.0 - fk) * alpha), false, 2.0)
	else:
		draw_rect(box, Color(1, 1, 1, 0.75 * alpha), false, 2.0)
	# text rows (wrapped, <= 2)
	var rows: Array = L.rows
	var tcol := Color(HS.text_color(), ta) if not done else Color(HS.dim_color(), ta)
	for r in rows.size():
		var ry := y + 22.0 + ROW_H * float(r)
		HS.draw_text(self, Vector2(52, ry), String(rows[r]), TXT_SZ, tcol, &"semibold")
		if done:
			var tw := HS.text_width(String(rows[r]), TXT_SZ, &"semibold")
			draw_line(Vector2(50, ry - 7.0), Vector2(50 + (tw + 4.0) * k, ry - 7.0), Color(HS.dim_color(), ta), 2.0)
	if bool(L.bar):
		# % in its own right-aligned slot on the first row; slim bar under the text
		var pt := "%d%%" % int(round(p * 100.0))
		HS.draw_text(self, Vector2(W - 14.0 - PCT_W, y + 22.0), pt, 20, Color(gold, alpha), &"bold", HORIZONTAL_ALIGNMENT_RIGHT, PCT_W)
		var bx := 52.0
		var bw := W - bx - 14.0
		var by := y + 30.0 + ROW_H * float(rows.size() - 1)
		draw_rect(Rect2(bx - 1, by - 1, bw + 2, 7), Color(0, 0, 0, 0.35 * alpha))
		draw_rect(Rect2(bx, by, bw, 5), Color(1, 1, 1, 0.14 * alpha))
		draw_rect(Rect2(bx, by, bw * p, 5), Color(gold, alpha))

## Word-wraps a tracked label into <= 2 rows (row 1 limited to w1, row 2 to w2; row 2 ellipsized if still too long).
func _wrap_label(t: String, sz: int, tr: float, wt: StringName, w1: float, w2: float) -> Array:
	var words := t.strip_edges().split(" ", false)
	var r1 := ""
	var idx := 0
	while idx < words.size():
		var trial: String = words[idx] if r1 == "" else r1 + " " + words[idx]
		if r1 != "" and HS.label_width(trial, sz, tr, wt) > w1:
			break
		r1 = trial
		idx += 1
	if idx >= words.size():
		return [_fit(r1, sz, tr, wt, w1)]
	var rest := " ".join(words.slice(idx))
	return [_fit(r1, sz, tr, wt, w1), _fit(rest, sz, tr, wt, w2)]

func _fit(t: String, sz: int, tr: float, wt: StringName, maxw: float) -> String:
	if HS.label_width(t, sz, tr, wt) <= maxw:
		return t
	var s := t
	while s.length() > 3 and HS.label_width(s + "...", sz, tr, wt) > maxw:
		s = s.left(s.length() - 1)
	return s.strip_edges() + "..."

func _fit_text(t: String, sz: int, maxw: float) -> String:
	if HS.text_width(t, sz) <= maxw:
		return t
	var s := t
	while s.length() > 3 and HS.text_width(s + "...", sz) > maxw:
		s = s.left(s.length() - 1)
	return s.strip_edges() + "..."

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
