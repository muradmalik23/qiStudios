extends "res://ui/hud/widgets/HudWidget.gd"
## KillFeed — top-right, right-aligned rows, newest on top, max 5, 6 s life, <150 ms slide-in.
## push(entry): {killer, killer_color:int, weapon, victim, victim_color:int, headshot:bool, local:bool,
##               event: ""|"downed"|"revive"|"dead"}
## Players use their lobby color; robots (no *_color key) use HS.sem(&"enemy"). Local kills get a gold border.

const ROW_H := 44.0
const GAP := 6.0
const MAX_ROWS := 5
const LIFE := 6.0
const FADE := 0.6
const SLIDE := 0.13
const NAME_SIZE := 22
const CHIP_SIZE := 18
const PAD := 14.0

var _rows: Array = []     # {e, age, y}

func push(entry: Dictionary) -> void:
	if entry.is_empty():
		return
	_rows.push_front({"e": entry, "age": 0.0, "y": -ROW_H * 0.5})
	# overflow: oldest live rows fade + collapse (~150 ms) instead of popping
	var live := 0
	for r in _rows:
		if not r.has("out"):
			live += 1
			if live > MAX_ROWS:
				r["out"] = 0.0
	queue_redraw()

const OUT_T := 0.15

func _process(delta: float) -> void:
	super(delta)
	if _rows.is_empty():
		return
	var keep: Array = []
	for r in _rows:
		r.age = float(r.age) + delta
		if r.has("out"):
			r.out = float(r.out) + delta
			if float(r.out) < OUT_T:
				keep.append(r)
		elif float(r.age) < LIFE:
			keep.append(r)
	_rows = keep
	var slot := 0
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var ty := float(slot) * (ROW_H + GAP)
		if row.has("out"):
			ty = float(row.y)  # stay put while collapsing
		else:
			slot += 1
		row.y = lerpf(float(row.y), ty, 1.0 - exp(-delta * 20.0))
	queue_redraw()

func _draw() -> void:
	for row in _rows:
		if row.has("out"):
			# collapse: squash vertically about the row centre while fading
			var k := clampf(1.0 - float(row.out) / OUT_T, 0.0, 1.0)
			var cy := float(row.y) + ROW_H * 0.5
			draw_set_transform(Vector2(0.0, cy * (1.0 - k)), 0.0, Vector2(1.0, maxf(k, 0.01)))
			_draw_row(row)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			_draw_row(row)

# ------------------------------------------------------------------ helpers
func _baseline(cy: float, size: int, weight: StringName = &"bold") -> float:
	var f := HS.font(weight)
	return cy + (f.get_ascent(size) - f.get_descent(size)) * 0.5

func _fade(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)

func _fit(text: String, size: int, tracking: float, maxw: float, weight: StringName = &"bold") -> String:
	var t := text.to_upper()
	if HS.label_width(t, size, tracking, weight) <= maxw:
		return t
	while t.length() > 1 and HS.label_width(t + "…", size, tracking, weight) > maxw:
		t = t.substr(0, t.length() - 1)
	return t + "…"

## Weapon short name: drop leading words ("Zucrow Pulse Carbine" -> "PULSE CARBINE") until it fits.
func _short_weapon(w: String, maxw: float) -> String:
	var words := w.to_upper().replace("_", " ").split(" ", false)
	while words.size() > 1 and HS.label_width(" ".join(words), CHIP_SIZE, 0.1, &"bold") > maxw:
		words = words.slice(1)
	return _fit(" ".join(words), CHIP_SIZE, 0.1, maxw)

func _draw_row(row: Dictionary) -> void:
	var e: Dictionary = row.e
	var age: float = row.age
	var t_in := clampf(age / SLIDE, 0.0, 1.0)
	var ease_in := 1.0 - pow(1.0 - t_in, 3.0)
	var alpha := t_in
	if age > LIFE - FADE:
		alpha = clampf((LIFE - age) / FADE, 0.0, 1.0)
	if row.has("out"):
		alpha = minf(alpha, 1.0) * clampf(1.0 - float(row.out) / OUT_T, 0.0, 1.0)
	if alpha <= 0.0:
		return
	var ox := (1.0 - ease_in) * 70.0
	var y: float = row.y
	var ev := String(e.get("event", ""))
	var local := bool(e.get("local", false))
	var killer := String(e.get("killer", ""))
	var victim := String(e.get("victim", ""))
	var hs_shot := bool(e.get("headshot", false)) and ev == ""
	var enemy := HS.sem(&"enemy")
	var kc := HS.player_color(int(e.killer_color)) if e.has("killer_color") else enemy
	var vc := HS.player_color(int(e.victim_color)) if e.has("victim_color") else enemy
	# chip spec
	var chip_text := ""
	var chip_fill := Color(1, 1, 1, 0.10)
	var chip_txt_c := HS.text_color()
	var chip_solid := false
	match ev:
		"downed":
			chip_text = "DOWNED"; chip_fill = HS.sem(&"downed"); chip_solid = true
		"revive":
			chip_text = "REVIVED"; chip_fill = HS.sem(&"heal"); chip_solid = true
		"dead":
			chip_text = "DROPPED THE CLASS"; chip_fill = HS.C_DEAD; chip_solid = true
			vc = vc.lerp(HS.C_DEAD, 0.45)
		_:
			chip_text = _short_weapon(String(e.get("weapon", "")), 180.0)
	if chip_solid:
		chip_txt_c = Color(0.05, 0.05, 0.06)
	# widths — names get whatever room the chip leaves, so rows never spill past the widget
	var glyph_w := 14.0
	var cw := HS.label_width(chip_text, CHIP_SIZE, 0.1, &"bold") + 20.0 + glyph_w
	var hsw := 30.0 if hs_shot else 0.0
	var fixed := PAD * 2.0 + 6.0 + cw + hsw + 12.0 + (12.0 if killer != "" else 0.0)
	var room := maxf(160.0, design_size.x - fixed)
	var kw_full := HS.label_width(killer, NAME_SIZE, 0.04, &"bold") if killer != "" else 0.0
	var vw_full := HS.label_width(victim, NAME_SIZE, 0.04, &"bold")
	var k_max := kw_full
	var v_max := vw_full
	if kw_full + vw_full > room:
		k_max = minf(kw_full, maxf(room * 0.42, room - vw_full))
		v_max = room - k_max
	var kn := _fit(killer, NAME_SIZE, 0.04, k_max + 1.0) if killer != "" else ""
	var vn := _fit(victim, NAME_SIZE, 0.04, v_max + 1.0)
	var kw := HS.label_width(kn, NAME_SIZE, 0.04, &"bold") if kn != "" else 0.0
	var vw := HS.label_width(vn, NAME_SIZE, 0.04, &"bold")
	var total := PAD + (kw + 12.0 if kn != "" else 0.0) + cw + hsw + 12.0 + vw + PAD + 6.0
	var x0 := design_size.x - total + ox
	var r := Rect2(x0, y, total, ROW_H)
	# panel
	var poly := HS.chamfer_poly(r, [12.0, 0.0, 0.0, 0.0])
	var fill := HS.panel_color()
	if local:
		fill = Color(0.16, 0.12, 0.03, 0.74 if not HS.high_contrast else 0.9)
	draw_colored_polygon(poly, _fade(fill, alpha))
	var ep := poly.duplicate()
	ep.append(poly[0])
	if local:
		draw_polyline(ep, _fade(HS.C_ACCENT_HOT, 0.95 * alpha), 2.0, true)
	else:
		draw_polyline(ep, _fade(HS.C_PANEL_EDGE, alpha), 1.5, true)
	# right accent bar (event / killer color)
	var acc := kc if ev == "" else chip_fill
	if local:
		acc = HS.C_ACCENT_HOT
	draw_rect(Rect2(r.end.x - 5.0, r.position.y, 5.0, ROW_H), _fade(acc, alpha))
	var cy := y + ROW_H * 0.5
	var nb := _baseline(cy, NAME_SIZE)
	var x := x0 + PAD
	if kn != "":
		HS.draw_label(self, Vector2(x, nb), kn, NAME_SIZE, _fade(kc, alpha), 0.04, &"bold")
		x += kw + 12.0
	# chip
	var cr := Rect2(x, cy - 13.0, cw, 26.0)
	var cpoly := HS.chamfer_poly(cr, [0.0, 6.0, 0.0, 6.0])
	if chip_solid:
		draw_colored_polygon(cpoly, _fade(chip_fill, 0.95 * alpha))
	else:
		draw_colored_polygon(cpoly, _fade(chip_fill, alpha))
		var cep := cpoly.duplicate()
		cep.append(cpoly[0])
		draw_polyline(cep, _fade(Color(1, 1, 1, 0.22), alpha), 1.0, true)
	var gc := chip_txt_c if chip_solid else (HS.C_ACCENT_HOT if local else HS.dim_color())
	_draw_glyph(ev, Vector2(cr.position.x + 10.0 + 4.0, cy), _fade(gc, alpha))
	HS.draw_label(self, Vector2(cr.position.x + 10.0 + glyph_w, _baseline(cy, CHIP_SIZE)), chip_text, CHIP_SIZE,
		_fade(chip_txt_c, alpha), 0.1, &"bold")
	x += cw
	if hs_shot:
		_draw_headshot(Vector2(x + 15.0, cy), _fade(HS.C_CRIT, alpha))
		x += hsw
	x += 12.0
	HS.draw_label(self, Vector2(x, nb), vn, NAME_SIZE, _fade(vc, alpha), 0.04, &"bold")

## Small procedural glyph inside the chip: chevron (kill), down-arrow (downed), plus (revive), dash (dead).
func _draw_glyph(ev: String, c: Vector2, col: Color) -> void:
	match ev:
		"downed":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -4), c + Vector2(6, -4), c + Vector2(0, 5)]), col)
		"revive":
			draw_rect(Rect2(c.x - 1.5, c.y - 6.0, 3.0, 12.0), col)
			draw_rect(Rect2(c.x - 6.0, c.y - 1.5, 12.0, 3.0), col)
		"dead":
			draw_circle(c + Vector2(0, -1), 5.0, col)
			draw_rect(Rect2(c.x - 3.0, c.y + 2.0, 6.0, 4.0), col)
		_:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -6), c + Vector2(3, 0), c + Vector2(-5, 6), c + Vector2(-2, 0)]), col)

func _draw_headshot(c: Vector2, col: Color) -> void:
	var sh := Color(0, 0, 0, 0.5 * col.a)
	draw_arc(c, 9.0, 0.0, TAU, 24, sh, 5.0, true)
	draw_arc(c, 9.0, 0.0, TAU, 24, col, 2.5, true)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var v: Vector2 = d
		draw_line(c + v * 5.0, c + v * 13.0, col, 2.5)
	draw_circle(c, 2.0, col)
