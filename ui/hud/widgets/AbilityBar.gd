extends "res://ui/hud/widgets/HudWidget.gd"
## AbilityBar — up to 4 gadget/ability tiles (bottom-center, 520x124 @1440p). Original art.
## Chamfered tiles with procedural icons, keycaps, charge pips, clipped radial cooldown sweep with
## seconds numeral, recharge ring when charges remain, bright "ready" flash, dimmed when unavailable.

const TILE_W := 108.0
const TILE_H := 90.0
const GAP := 20.0
const TOP := 2.0
const CUT := 16.0

var _abs: Array = []
var _prev_cd: Dictionary = {}     # id -> last cooldown
var _flash: Dictionary = {}       # id -> remaining flash time
var _sig := ""
var _life := 0
var _fade := 1.0

func apply_state(s: Dictionary) -> void:
	_life = int(s.get("life", 0))
	var a = s.get("abilities", [])
	_abs = a if a is Array else []
	var parts := PackedStringArray()
	for i in mini(4, _abs.size()):
		var ab = _abs[i]
		if not (ab is Dictionary):
			continue
		var id := String(ab.get("id", str(i)))
		var cd: float = float(ab.get("cooldown", 0.0))
		var prev: float = float(_prev_cd.get(id, cd))
		if prev > 0.0 and cd <= 0.0:
			_flash[id] = 0.55
		_prev_cd[id] = cd
		parts.append("%s:%d/%d:%.1f" % [id, int(ab.get("charges", 0)), int(ab.get("max_charges", 1)), cd])
	var sig := ",".join(parts)
	if sig != _sig:
		_sig = sig
		queue_redraw()

func _process(delta: float) -> void:
	super._process(delta)
	var want := 1.0 if _life == 0 else (0.5 if _life == 1 else 0.0)  # hidden while dead/spectating
	if absf(_fade - want) > 0.005:
		_fade = move_toward(_fade, want, delta / 0.15)
		modulate.a = _fade
	var anim := false
	for k in _flash.keys():
		var v: float = float(_flash[k]) - delta
		if v <= 0.0:
			_flash.erase(k)
		else:
			_flash[k] = v
		anim = true
	for ab in _abs:
		if ab is Dictionary and float(ab.get("cooldown", 0.0)) > 0.0:
			anim = true
			break
	if anim:
		queue_redraw()

# ------------------------------------------------------------------ helpers
func _tile_poly(r: Rect2) -> PackedVector2Array:
	return HS.chamfer_poly(r, [CUT, 0.0, CUT, 0.0])

## Radial sweep (remaining fraction, clockwise from 12) clipped to the tile polygon.
func _clipped_sweep(poly: PackedVector2Array, c: Vector2, radius: float, remaining: float, col: Color) -> void:
	var p := clampf(remaining, 0.0, 1.0)
	if p <= 0.001:
		return
	if p >= 0.999:
		draw_colored_polygon(poly, col)
		return
	var pts := PackedVector2Array([c])
	var n := maxi(6, int(48 * p))
	# start at 12 o'clock and sweep clockwise by the elapsed part; remaining wedge is dark
	var a0 := -PI * 0.5 + TAU * (1.0 - p)
	for i in n + 1:
		var a := a0 + TAU * p * float(i) / float(n)
		pts.append(c + Vector2(cos(a), sin(a)) * radius)
	for piece in Geometry2D.intersect_polygons(pts, poly):
		if piece.size() >= 3:
			draw_colored_polygon(piece, col)

func _tab_text_center(c: Vector2, text: String, size: int, color: Color, outline: int = 6) -> void:
	var f := HS.font(&"bold")
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := Vector2(c.x - w * 0.5, c.y + size * 0.36)
	draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0, 0, 0, 0.7 * color.a))
	draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

# ------------------------------------------------------------------ icons (centered at c, half-size h)
func _icon(kind: String, c: Vector2, h: float, col: Color, acc: Color) -> void:
	var dark := Color(0.03, 0.04, 0.05, col.a)
	match kind:
		"grenade", "textbook":
			# a fat textbook with a grenade pin ring
			var cover := PackedVector2Array([c + Vector2(-h * 0.78, -h * 0.5), c + Vector2(h * 0.5, -h * 0.66), c + Vector2(h * 0.78, h * 0.42), c + Vector2(-h * 0.5, h * 0.62)])
			draw_colored_polygon(cover, col)
			# pages (spine side bottom)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-h * 0.5, h * 0.62), c + Vector2(h * 0.78, h * 0.42), c + Vector2(h * 0.78, h * 0.6), c + Vector2(-h * 0.5, h * 0.82)]), Color(col.r, col.g, col.b, col.a * 0.55))
			for k in 3:
				var y := h * (0.66 + k * 0.06)
				draw_line(c + Vector2(-h * 0.45, y), c + Vector2(h * 0.72, y - h * 0.2), dark, 1.5)
			# title band
			draw_colored_polygon(PackedVector2Array([c + Vector2(-h * 0.55, -h * 0.18), c + Vector2(h * 0.56, -h * 0.32), c + Vector2(h * 0.6, -h * 0.12), c + Vector2(-h * 0.5, h * 0.02)]), acc)
			# pin ring
			draw_arc(c + Vector2(h * 0.58, -h * 0.82), h * 0.22, 0.0, TAU, 24, col, 3.0, true)
			draw_line(c + Vector2(h * 0.42, -h * 0.66), c + Vector2(h * 0.3, -h * 0.58), col, 3.0)
		"emp", "lightning":
			var bolt := PackedVector2Array([c + Vector2(h * 0.12, -h), c + Vector2(-h * 0.62, h * 0.12), c + Vector2(-h * 0.06, h * 0.12),
				c + Vector2(-h * 0.24, h), c + Vector2(h * 0.62, -h * 0.18), c + Vector2(h * 0.04, -h * 0.18)])
			draw_colored_polygon(bolt, col)
			draw_arc(c, h * 0.98, -PI * 0.95, -PI * 0.6, 10, acc, 3.0, true)
			draw_arc(c, h * 0.98, PI * 0.05, PI * 0.4, 10, acc, 3.0, true)
		"wall", "barrels", "barricade":
			# three construction barrels (classic campus construction)
			for k in 3:
				var bx := c.x + (k - 1) * h * 0.66
				var by := c.y + (0.12 if k == 1 else 0.3) * h
				var bw := h * 0.56
				var bh := h * (1.3 if k == 1 else 1.0)
				var r := Rect2(bx - bw * 0.5, by - bh * 0.5, bw, bh)
				draw_rect(r, col)
				for st in 2:
					var sy := r.position.y + bh * (0.22 + st * 0.36)
					draw_rect(Rect2(r.position.x, sy, bw, bh * 0.16), acc)
				draw_rect(Rect2(r.position.x - 2, r.end.y - 4, bw + 4, 4), col)
		"drone":
			draw_line(c + Vector2(-h * 0.8, -h * 0.55), c + Vector2(h * 0.8, h * 0.55), col, 4.0)
			draw_line(c + Vector2(h * 0.8, -h * 0.55), c + Vector2(-h * 0.8, h * 0.55), col, 4.0)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var rc := c + Vector2(sx * h * 0.8, sy * h * 0.55)
					draw_arc(rc, h * 0.3, 0.0, TAU, 20, col, 2.5, true)
					draw_line(rc + Vector2(-h * 0.26, 0), rc + Vector2(h * 0.26, 0), col, 2.0)
			draw_circle(c, h * 0.36, col)
			draw_circle(c + Vector2(0, h * 0.04), h * 0.15, acc)
		"hack", "chip":
			var r2 := Rect2(c - Vector2(h * 0.58, h * 0.58), Vector2(h * 1.16, h * 1.16))
			for k in 4:
				var t := -h * 0.4 + k * h * 0.27
				draw_line(c + Vector2(t, -h * 0.58), c + Vector2(t, -h * 0.9), col, 3.0)
				draw_line(c + Vector2(t, h * 0.58), c + Vector2(t, h * 0.9), col, 3.0)
				draw_line(c + Vector2(-h * 0.58, t), c + Vector2(-h * 0.9, t), col, 3.0)
				draw_line(c + Vector2(h * 0.58, t), c + Vector2(h * 0.9, t), col, 3.0)
			draw_colored_polygon(HS.chamfer_poly(r2, [h * 0.2, 0.0, 0.0, 0.0]), col)
			var inner := Rect2(c - Vector2(h * 0.28, h * 0.28), Vector2(h * 0.56, h * 0.56))
			draw_rect(inner, dark)
			draw_rect(Rect2(c - Vector2(h * 0.12, h * 0.12), Vector2(h * 0.24, h * 0.24)), acc)
		"medkit", "heal":
			var r3 := Rect2(c - Vector2(h * 0.86, h * 0.6), Vector2(h * 1.72, h * 1.3))
			draw_colored_polygon(HS.chamfer_poly(r3, [h * 0.16, h * 0.16, h * 0.16, h * 0.16]), col)
			draw_rect(Rect2(c + Vector2(-h * 0.3, -h * 0.82), Vector2(h * 0.6, h * 0.24)), col)
			var hc := HS.sem(&"heal")
			hc.a = col.a
			draw_rect(Rect2(c + Vector2(-h * 0.14, -h * 0.42), Vector2(h * 0.28, h * 0.9)), hc)
			draw_rect(Rect2(c + Vector2(-h * 0.44, -h * 0.12), Vector2(h * 0.88, h * 0.28)), hc)
		_:
			var d := PackedVector2Array([c + Vector2(0, -h * 0.8), c + Vector2(h * 0.8, 0), c + Vector2(0, h * 0.8), c + Vector2(-h * 0.8, 0)])
			draw_colored_polygon(d, col)
			draw_circle(c, h * 0.22, acc)

# ------------------------------------------------------------------ draw
func _draw() -> void:
	var n := mini(4, _abs.size())
	if n == 0:
		return
	var total := n * TILE_W + (n - 1) * GAP
	var x0 := (design_size.x - total) * 0.5
	for i in n:
		var ab = _abs[i]
		if not (ab is Dictionary):
			continue
		_draw_tile(ab, Rect2(x0 + i * (TILE_W + GAP), TOP, TILE_W, TILE_H), i)

func _draw_tile(ab: Dictionary, r: Rect2, idx: int) -> void:
	var id := String(ab.get("id", str(idx)))
	var charges: int = int(ab.get("charges", 0))
	var maxc: int = maxi(0, int(ab.get("max_charges", 1)))
	var cd: float = maxf(0.0, float(ab.get("cooldown", 0.0)))
	var cdm: float = maxf(0.001, float(ab.get("cooldown_max", 0.0)))
	var on_cd := cd > 0.0
	var usable := charges > 0
	var unavailable := not usable and not on_cd
	var poly := _tile_poly(r)
	var c := r.get_center() + Vector2(0, -2)
	var acc := HS.C_ACCENT
	var col := HS.text_color()
	# base
	# same base + border for every tile; state is carried by icon/content dimming only
	var fill := Color(0.06, 0.075, 0.095, 0.78) if not HS.high_contrast else HS.C_PANEL_SOLID
	draw_colored_polygon(poly, fill)
	if usable:
		# inner glow gradient top -> transparent
		var g := PackedColorArray([Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)])
		draw_polygon(PackedVector2Array([r.position + Vector2(CUT, 0), Vector2(r.end.x, r.position.y), Vector2(r.end.x, c.y), Vector2(r.position.x, c.y)]), g)
	var icon_a := 1.0
	if unavailable:
		icon_a = 0.3
	elif not usable and on_cd:
		icon_a = 0.4
	_icon(String(ab.get("icon", "")), c + Vector2(0, -7), 32.0, Color(col.r, col.g, col.b, icon_a), Color(acc.r, acc.g, acc.b, icon_a))
	# cooldown
	if on_cd and not usable:
		_clipped_sweep(poly, c, 90.0, cd / cdm, Color(0.0, 0.0, 0.0, 0.62))
		# leading edge
		var a := -PI * 0.5 + TAU * (1.0 - cd / cdm)
		var edge := Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([c, c + Vector2(cos(a), sin(a)) * 90.0]), poly)
		for e in edge:
			draw_polyline(e, Color(0.0, 0.0, 0.0, 0.75), 4.5, true)  # dark underline: readable on light skies
			draw_polyline(e, Color(acc.r, acc.g, acc.b, 0.95), 2.0, true)
		var txt := str(int(ceil(cd))) if cd >= 1.0 else "%.1f" % cd
		if not bool(ab.get("hide_seconds", false)):
			draw_circle(c + Vector2(0, -4), 29.0, Color(0.0, 0.0, 0.0, 0.66))
			draw_arc(c + Vector2(0, -4), 29.0, 0.0, TAU, 40, Color(1, 1, 1, 0.18), 1.5, true)
			_tab_text_center(c + Vector2(0, -4), txt, 36 if txt.length() <= 2 else 28, HS.text_color(), 6)
	elif on_cd and usable and charges < maxc:
		# recharging an extra charge — thin progress along the bottom edge
		var pr := 1.0 - cd / cdm
		draw_rect(Rect2(r.position.x + CUT, r.end.y - 5, (r.size.x - CUT * 2) * pr, 3), Color(acc.r, acc.g, acc.b, 0.9))
		var t2 := str(int(ceil(cd)))
		if not bool(ab.get("hide_seconds", false)):
			HS.draw_text(self, Vector2(r.end.x - 8 - HS.text_width(t2, 18, &"bold"), r.end.y - 12), t2, 18, Color(1, 1, 1, 0.75), &"bold")
	# edge
	var e2 := poly.duplicate()
	e2.append(poly[0])
	draw_polyline(e2, Color(1, 1, 1, 0.38), 1.5, true)
	# accent/tier top line on every tile (dimmed when not usable)
	var lc := acc
	if ab.has("tier"):
		lc = HS.tier_color(int(ab.get("tier", 0)))
	draw_line(r.position + Vector2(CUT + 2, 1), Vector2(r.end.x - 2, r.position.y + 1), Color(lc.r, lc.g, lc.b, 0.9 if usable else 0.3), 2.5)
	# ready flash
	var fl: float = float(_flash.get(id, 0.0))
	if fl > 0.0:
		var k := fl / 0.55
		draw_colored_polygon(poly, Color(1, 1, 1, 0.45 * k * k))
		var grow := (1.0 - k) * 10.0
		var gp := HS.chamfer_poly(r.grow(grow), [CUT + grow * 0.4, 0.0, CUT + grow * 0.4, 0.0])
		gp.append(gp[0])
		draw_polyline(gp, Color(1, 1, 1, 0.8 * k * k), 2.0, true)
	# charge pips (bottom-center, inside): one slanted bar per charge
	if maxc > 1 or (maxc == 1 and charges == 0 and not on_cd):
		var pw := 16.0
		var pg := 5.0
		var tot := maxc * pw + (maxc - 1) * pg
		var px := r.get_center().x - tot * 0.5
		var py := r.end.y - 13.0
		for p in maxc:
			var pr2 := Rect2(px + p * (pw + pg), py, pw, 5.0)
			var sp := HS.slant_rect(pr2, 3.0)
			if p < charges:
				draw_colored_polygon(sp, acc)
			else:
				draw_colored_polygon(sp, Color(0, 0, 0, 0.45))
				sp.append(sp[0])
				draw_polyline(sp, Color(1, 1, 1, 0.35), 1.0, true)
	# keycap below, straddling the bottom edge
	var kc := HS.text_color() if usable else Color(1, 1, 1, 0.7)
	HS.draw_keycap(self, Vector2(r.get_center().x, r.end.y + 14.0), String(ab.get("key", "")), 20, kc)
