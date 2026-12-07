extends "res://ui/hud/widgets/HudWidget.gd"
## Boss bar (top-center under the compass, 1120x96 @1440p). Visible only while boss.active.
## boss:{active, name, subtitle, hp, max_hp, shield, max_shield, phase, phases}
## Shield bar over a thick HP bar, delayed damage trail, phase threshold markers, % readout, slide-in on spawn.

const BAR_X := 40.0
const BAR_Y := 46.0
const HP_H := 20.0
const SH_H := 7.0

var _b: Dictionary = {}
var _active := false
var _show := 0.0             # 0..1 slide/fade
var _hp := 1.0               # displayed hp fraction
var _trail := 1.0            # delayed damage chunk
var _trail_hold := 0.0
var _sh := 0.0
var _sh_trail := 0.0
var _flash := 0.0            # hit flash
var _phase := 0
var _phase_flash := 0.0
var _name := ""

func apply_state(s: Dictionary) -> void:
	var b = s.get("boss", {})
	if not (b is Dictionary):
		b = {}
	var dt := get_process_delta_time()
	var act := bool(b.get("active", false))
	var hpf := clampf(float(b.get("hp", 0.0)) / maxf(1.0, float(b.get("max_hp", 1.0))), 0.0, 1.0)
	var msh := float(b.get("max_shield", 0.0))
	var shf := clampf(float(b.get("shield", 0.0)) / msh, 0.0, 1.0) if msh > 0.0 else 0.0
	if act and (not _active or String(b.get("name", "")) != _name):
		# spawn: bars sweep up from empty
		_show = 0.0
		_hp = 0.0
		_trail = 0.0
		_sh = 0.0
		_sh_trail = 0.0
		_phase = int(b.get("phase", 1))
		_name = String(b.get("name", ""))
	_active = act
	if act:
		_b = b
	var anim := false
	var want := 1.0 if act else 0.0
	if _show != want:
		_show = move_toward(_show, want, dt / (0.4 if act else 0.3))
		anim = true
	if act:
		var spawn := _show < 1.0 and _hp < hpf
		if spawn:
			_hp = minf(hpf, _hp + dt * 2.2)
			_trail = _hp
			_sh = minf(shf, _sh + dt * 2.2)
			_sh_trail = _sh
			anim = true
		else:
			if hpf < _hp - 0.0005:
				_flash = 1.0
				_trail_hold = 0.45
				_trail = maxf(_trail, _hp)
			_hp = lerpf(_hp, hpf, 1.0 - exp(-dt * 18.0))
			if absf(_hp - hpf) < 0.0005: _hp = hpf
			if shf < _sh - 0.0005:
				_trail_hold = 0.45
				_sh_trail = maxf(_sh_trail, _sh)
			_sh = lerpf(_sh, shf, 1.0 - exp(-dt * 18.0))
			if absf(_sh - shf) < 0.0005: _sh = shf
			if _trail_hold > 0.0:
				_trail_hold -= dt
			else:
				_trail = move_toward(_trail, _hp, dt * 0.6)
				_sh_trail = move_toward(_sh_trail, _sh, dt * 0.6)
			if _trail < _hp: _trail = _hp
			if _sh_trail < _sh: _sh_trail = _sh
			if _trail > _hp + 0.0005 or _sh_trail > _sh + 0.0005 or absf(_hp - hpf) > 0.0005:
				anim = true
		var ph := int(b.get("phase", 1))
		if ph != _phase:
			_phase = ph
			_phase_flash = 1.0
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 7.0)
		anim = true
	if _phase_flash > 0.0:
		_phase_flash = maxf(0.0, _phase_flash - dt * 1.2)
		anim = true
	visible = _show > 0.001
	if visible and (anim or Engine.get_process_frames() % 6 == 0):
		queue_redraw()

func _draw() -> void:
	if _show <= 0.001:
		return
	var e := 1.0 - pow(1.0 - _show, 3.0)
	var a := clampf(_show * 1.5, 0.0, 1.0)
	draw_set_transform(Vector2(0, -26.0 * (1.0 - e)), 0.0, Vector2.ONE)
	var w := size.x
	var cx := w * 0.5
	var ec := HS.sem(&"enemy")
	var b := _b
	var bw := w - BAR_X * 2.0
	# ---------------- backing panel (keeps the name legible over a bright sky)
	var pnl := Rect2(0, 0, w, 96)
	var pf := HS.panel_color()
	draw_colored_polygon(HS.chamfer_poly(pnl, [14.0, 14.0, 14.0, 14.0]), Color(pf, minf(1.0, pf.a + 0.08) * a))
	var pe := HS.chamfer_poly(pnl, [14.0, 14.0, 14.0, 14.0])
	pe.append(pe[0])
	draw_polyline(pe, Color(1, 1, 1, 0.10 * a), 1.2, true)
	draw_polyline_colors(PackedVector2Array([Vector2(14, 0.5), Vector2(w * 0.5, 0.5), Vector2(w - 14, 0.5)]), PackedColorArray([Color(ec, 0.0), Color(ec, 0.95 * a), Color(ec, 0.0)]), 2.5, true)
	# ---------------- name row
	var nm := String(b.get("name", "BOSS")).to_upper()
	var nsz := 32
	var tr := 0.16
	var nw := HS.label_width(nm, nsz, tr, &"bold")
	var ny := 28.0
	_label_strong(Vector2(cx - nw * 0.5, ny), nm, nsz, Color(HS.text_color(), a), tr, &"bold")
	# flanking enemy accent rules with chevrons
	var gap := 22.0
	var ly := ny - 11.0
	for sd in [-1.0, 1.0]:
		var x0: float = cx + sd * (nw * 0.5 + gap)
		var x1: float = cx + sd * (bw * 0.5 + 2.0)
		draw_polyline_colors(PackedVector2Array([Vector2(x0, ly), Vector2(x1, ly)]), PackedColorArray([Color(ec, 0.9 * a), Color(ec, 0.0)]), 2.0, true)
		for k in 2:
			var px: float = x0 - sd * (4.0 + k * 9.0)
			var chev := PackedVector2Array([Vector2(px + sd * 6.0, ly), Vector2(px - sd * 1.0, ly - 7.0), Vector2(px - sd * 4.0, ly - 7.0), Vector2(px + sd * 3.0, ly), Vector2(px - sd * 4.0, ly + 7.0), Vector2(px - sd * 1.0, ly + 7.0)])
			draw_colored_polygon(chev, Color(ec, a * (1.0 - k * 0.45)))
	# ---------------- bars
	var skew := 10.0
	var back := Rect2(BAR_X - 6.0, BAR_Y - 5.0, bw + 12.0, SH_H + HP_H + 13.0)
	draw_colored_polygon(HS.chamfer_poly(back, [0.0, 10.0, 0.0, 10.0]), Color(0.02, 0.025, 0.035, (0.72 if not HS.high_contrast else 0.9) * a))
	var be := HS.chamfer_poly(back, [0.0, 10.0, 0.0, 10.0])
	be.append(be[0])
	draw_polyline(be, Color(ec, 0.35 * a), 1.2, true)
	# shield bar (thin, above)
	var sr := Rect2(BAR_X, BAR_Y, bw, SH_H)
	var sc := HS.sem(&"shield")
	var has_shield := float(b.get("max_shield", 0.0)) > 0.0
	draw_rect(sr, Color(1, 1, 1, 0.06 * a))
	if has_shield:
		if _sh_trail > _sh:
			draw_rect(Rect2(sr.position.x + bw * _sh, sr.position.y, bw * (_sh_trail - _sh), SH_H), Color(1, 1, 1, 0.75 * a))
		draw_rect(Rect2(sr.position, Vector2(bw * _sh, SH_H)), Color(sc, a))
		draw_rect(Rect2(sr.position, Vector2(bw * _sh, 2.0)), Color(1, 1, 1, 0.35 * a))
	# hp bar (thick)
	var hy := BAR_Y + SH_H + 3.0
	var hr := Rect2(BAR_X, hy, bw, HP_H)
	draw_rect(hr, Color(ec.darkened(0.75), 0.75 * a))
	if _trail > _hp:
		draw_rect(Rect2(BAR_X + bw * _hp, hy, bw * (_trail - _hp), HP_H), Color(1.0, 0.86, 0.78, 0.85 * a))
	var hpw := bw * _hp
	if hpw > 0.5:
		draw_rect(Rect2(BAR_X, hy, hpw, HP_H), Color(ec.lerp(Color.WHITE, 0.18 * _flash), a))
		draw_rect(Rect2(BAR_X, hy, hpw, 3.0), Color(1, 1, 1, 0.28 * a))
		draw_rect(Rect2(BAR_X, hy + HP_H - 4.0, hpw, 4.0), Color(0, 0, 0, 0.22 * a))
		# leading edge glint
		draw_rect(Rect2(BAR_X + hpw - 2.0, hy, 2.0, HP_H), Color(1, 1, 1, 0.75 * a))
	# fine 5% notches
	for i in range(1, 20):
		var nx := BAR_X + bw * float(i) / 20.0
		draw_line(Vector2(nx, hy + HP_H - 5.0), Vector2(nx, hy + HP_H), Color(0, 0, 0, 0.35 * a), 1.0)
	# phase thresholds: the boss enters phase k+1 below (phases-k)/phases
	var phases := maxi(1, int(b.get("phases", 1)))
	var phase := clampi(int(b.get("phase", 1)), 1, phases)
	for k in range(1, phases):
		var f := float(phases - k) / float(phases)
		var mx := BAR_X + bw * f
		var passed := phase > k
		draw_line(Vector2(mx, BAR_Y - 3.0), Vector2(mx, hy + HP_H + 3.0), Color(0, 0, 0, 0.85 * a), 4.0)
		draw_line(Vector2(mx, BAR_Y - 3.0), Vector2(mx, hy + HP_H + 3.0), Color(1, 1, 1, (0.45 if passed else 0.95) * a), 2.0)
		var dc := Vector2(mx, BAR_Y - 9.0)
		var dia := PackedVector2Array([dc + Vector2(0, -6), dc + Vector2(6, 0), dc + Vector2(0, 6), dc + Vector2(-6, 0)])
		draw_colored_polygon(PackedVector2Array([dc + Vector2(0, -8), dc + Vector2(8, 0), dc + Vector2(0, 8), dc + Vector2(-8, 0)]), Color(0, 0, 0, 0.7 * a))
		draw_colored_polygon(dia, Color(ec, a) if passed else Color(1, 1, 1, 0.85 * a))
	# ---------------- bottom row: phase pips | subtitle | %
	var by := 92.0
	var px := BAR_X
	_label_strong(Vector2(px, by), "PHASE", 18, Color(HS.text_color(), 0.85 * a), 0.12, &"bold")
	px += HS.label_width("PHASE", 18, 0.12) + 8.0
	for i in phases:
		var pr := Rect2(px + i * 26.0, by - 14.0, 20.0, 12.0)
		var poly := HS.slant_rect(pr, 5.0)
		var cur := i + 1 == phase
		var col := ec if i + 1 <= phase else Color(1, 1, 1, 0.22)
		if cur and _phase_flash > 0.0:
			col = col.lerp(Color.WHITE, _phase_flash * (0.5 + 0.5 * sin(_t * 30.0)))
		draw_colored_polygon(poly, Color(col, col.a * a))
	var sub := String(b.get("subtitle", ""))
	if sub != "":
		var sw := HS.label_width(sub, 18, 0.14)
		_label_strong(Vector2(cx - sw * 0.5, by), sub, 18, Color(HS.C_ACCENT.lerp(Color.WHITE, 0.3), a), 0.14, &"bold")
	var pct := int(ceil(_hp * 100.0)) if _hp > 0.0 else 0
	var ptxt := "%d%%" % pct
	var pw := HS.text_width(ptxt, 28, &"bold")
	HS.draw_text(self, Vector2(BAR_X + bw - pw, by + 2.0), ptxt, 28, Color(HS.text_color(), a), &"bold")
	if has_shield and _sh > 0.0:
		var stxt := "+%d%%" % int(ceil(_sh * 100.0))
		var sw2 := HS.text_width(stxt, 18, &"bold")
		HS.draw_text(self, Vector2(BAR_X + bw - pw - sw2 - 10.0, by), stxt, 18, Color(sc, a), &"bold")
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
