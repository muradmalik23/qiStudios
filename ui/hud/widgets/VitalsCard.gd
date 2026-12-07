extends "res://ui/hud/widgets/HudWidget.gd"
## VitalsCard — the local player's own big card (bottom-left, 520x168 @1440p). Original art.
## Segmented shield (25/segment, tier-colored, break flash + crack), thick HP bar with delayed
## damage-chunk trail and heal ghost, big tabular HP numeral, DOWNED / DROPPED THE CLASS states.

const SEG := 25.0
const CUT := 18.0

# --- layout (local px, 1440p reference)
const PAD := 22.0
const NUM_R := 168.0          # right edge of the big numeral column
const BAR_X := 186.0          # bars start
const BAR_R := 498.0          # bars end
const SH_Y := 52.0
const SH_H := 22.0
const HP_Y := 84.0
const HP_H := 42.0
const SKEW := 9.0

var _s: Dictionary = {}
var _life := 0
var _hp_frac := 1.0           # target
var _hp_disp := 1.0           # displayed fill (drops instantly-ish, heals slowly)
var _hp_trail := 1.0          # delayed damage chunk
var _trail_hold := 0.0
var _hp_num := 100.0          # counted numeral
var _sh_disp := 0.0           # displayed shield points
var _sh_trail := 0.0
var _sh_hold := 0.0
var _prev_shield := -1.0
var _break_t := 0.0           # shield break flash timer (0.7 -> 0)
var _hit_t := 0.0             # small hit flash on hp
var _life_t := 0.0            # life-state transition flash
var _sig := ""
var _rng_seed := 0

func apply_state(s: Dictionary) -> void:
	_s = s
	var life: int = int(s.get("life", 0))
	if life != _life:
		_life = life
		_life_t = 0.25
	var max_hp: float = maxf(1.0, float(s.get("max_hp", 100.0)))
	var hp: float = clampf(float(s.get("hp", max_hp)), 0.0, max_hp)
	var sh: float = maxf(0.0, float(s.get("shield", 0.0)))
	var tgt := hp / max_hp
	if tgt < _hp_frac - 0.0001:
		# took damage: keep the trail where it was, hold it briefly
		_hp_trail = maxf(_hp_trail, _hp_disp)
		_trail_hold = 0.42
		_hit_t = 0.18
	_hp_frac = tgt
	if _prev_shield >= 0.0:
		if sh < _prev_shield - 0.01:
			_sh_trail = maxf(_sh_trail, _sh_disp)
			_sh_hold = 0.35
			if sh <= 0.01 and _prev_shield > 0.01:
				_break_t = 0.75
				_rng_seed = randi()
	_prev_shield = sh
	var sig := "%d|%.2f|%.2f|%.1f|%d|%s|%d|%.1f|%.2f" % [life, hp, max_hp, sh, int(s.get("shield_tier", 0)),
		String(s.get("name", "")), int(s.get("self_revives", 0)), float(s.get("bleed_left", 0.0)), float(s.get("revive_progress", 0.0))]
	if sig != _sig:
		_sig = sig
		queue_redraw()

func _process(delta: float) -> void:
	super._process(delta)
	if _s.is_empty():
		return
	var anim := false
	var max_sh: float = maxf(0.0, float(_s.get("max_shield", 0.0)))
	var sh: float = clampf(float(_s.get("shield", 0.0)), 0.0, maxf(max_sh, 0.0))
	var max_hp: float = maxf(1.0, float(_s.get("max_hp", 100.0)))
	# HP fill: damage snaps fast, heals fill steadily (green ghost shows the target)
	if _hp_frac < _hp_disp:
		_hp_disp = lerpf(_hp_disp, _hp_frac, 1.0 - exp(-delta * 22.0))
		if absf(_hp_disp - _hp_frac) < 0.001: _hp_disp = _hp_frac
		anim = true
	elif _hp_frac > _hp_disp:
		_hp_disp = move_toward(_hp_disp, _hp_frac, delta * 0.45)
		anim = true
	if _trail_hold > 0.0:
		_trail_hold -= delta
		anim = true
	elif _hp_trail > _hp_disp:
		_hp_trail = move_toward(_hp_trail, _hp_disp, delta * (0.35 + (_hp_trail - _hp_disp) * 2.2))
		anim = true
	if _hp_trail < _hp_disp:
		_hp_trail = _hp_disp
	var hp_target := _hp_frac * max_hp
	if absf(_hp_num - hp_target) > 0.05:
		_hp_num = lerpf(_hp_num, hp_target, 1.0 - exp(-delta * 16.0))
		anim = true
	else:
		_hp_num = hp_target
	# shield
	if absf(_sh_disp - sh) > 0.05:
		_sh_disp = lerpf(_sh_disp, sh, 1.0 - exp(-delta * (20.0 if sh < _sh_disp else 8.0)))
		anim = true
	else:
		_sh_disp = sh
	if _sh_hold > 0.0:
		_sh_hold -= delta
		anim = true
	elif _sh_trail > _sh_disp:
		_sh_trail = move_toward(_sh_trail, _sh_disp, delta * 90.0)
		anim = true
	if _sh_trail < _sh_disp:
		_sh_trail = _sh_disp
	for k in ["_break_t", "_hit_t", "_life_t"]:
		var v: float = get(k)
		if v > 0.0:
			set(k, maxf(0.0, v - delta))
			anim = true
	# continuous alerts
	if _life == 1 or (_life == 0 and _hp_frac < 0.2):
		anim = true
	if anim:
		queue_redraw()

# ------------------------------------------------------------------ helpers
func _fmt_num(v: float) -> String:
	return str(int(ceil(v - 0.001)))

## Tabular numerals: every digit gets the advance of "0" so values don't jitter. Right-aligned at pos.x.
func _tab_text(pos_right: Vector2, text: String, size: int, color: Color, outline: int = 6, weight: StringName = &"bold") -> float:
	var f := HS.font(weight)
	var adv := f.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var w := 0.0
	for i in text.length():
		var ch := text[i]
		w += adv if ch.is_valid_int() else f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := pos_right.x - w
	var oc := Color(0, 0, 0, 0.6 * color.a)
	# PERF: outlines first, then fills (keeps the canvas batch intact; see HudStyle.draw_label)
	var xs := PackedFloat32Array()
	xs.resize(text.length())
	for i in text.length():
		var ch := text[i]
		var cw := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var a := adv if ch.is_valid_int() else cw
		xs[i] = x + (a - cw) * 0.5
		if outline > 0:
			draw_string_outline(f, Vector2(xs[i], pos_right.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, oc)
		x += a
	for i in text.length():
		draw_string(f, Vector2(xs[i], pos_right.y), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return w

func _slant(x0: float, x1: float, y: float, h: float, col: Color) -> void:
	if x1 - x0 <= 0.5:
		return
	draw_colored_polygon(HS.slant_rect(Rect2(x0, y, x1 - x0, h), SKEW), col)

func _slant_outline(x0: float, x1: float, y: float, h: float, col: Color, w: float = 1.5) -> void:
	var p := HS.slant_rect(Rect2(x0, y, x1 - x0, h), SKEW)
	p.append(p[0])
	draw_polyline(p, col, w, true)

func _desat(c: Color, amt: float) -> Color:
	var l := c.get_luminance()
	return c.lerp(Color(l, l, l, c.a), amt)

# ------------------------------------------------------------------ draw
func _draw() -> void:
	if _s.is_empty():
		return
	var sz := design_size
	var r := Rect2(Vector2.ZERO, sz)
	var pcol := HS.player_color(int(_s.get("color", 0)))
	var cuts := [0.0, CUT, 0.0, CUT]
	# downed / dead: compact strips only (no big redundant card)
	if _life == 1:
		_draw_downed()
		return
	if _life == 2:
		_draw_dead()
		return
	match _life:
		1:
			var dc := HS.sem(&"downed")
			HS.draw_panel(self, r, cuts, Color(0, 0, 0, 0), Color(0.16, 0.07, 0.03, 0.78) if not HS.high_contrast else Color(0.14, 0.06, 0.02, 0.92))
			draw_rect(Rect2(0, 0, 6, sz.y - CUT), _desat(dc, 0.25))
		2:
			HS.draw_panel(self, r, cuts, Color(0, 0, 0, 0), Color(0.06, 0.06, 0.07, 0.74) if not HS.high_contrast else Color(0.05, 0.05, 0.06, 0.9))
			draw_rect(Rect2(0, 0, 6, sz.y - CUT), HS.C_DEAD)
		_:
			HS.draw_panel(self, r, cuts)
			draw_rect(Rect2(0, 0, 6, sz.y - CUT), pcol)
			# soft top sheen
			draw_rect(Rect2(6, 0, sz.x - CUT - 6, 2), Color(1, 1, 1, 0.06))
	_draw_header()
	match _life:
		1: _draw_downed()
		2: _draw_dead()
		_: _draw_alive()
	if _life_t > 0.0:
		var a := _life_t / 0.25
		draw_colored_polygon(HS.chamfer_poly(r, cuts), Color(1, 1, 1, 0.22 * a))

func _draw_header() -> void:
	var nm := String(_s.get("name", "YOU"))
	if nm == "":
		nm = "YOU"
	var nc := HS.text_color() if _life == 0 else (HS.C_DEAD if _life == 2 else _desat(HS.sem(&"downed"), 0.2).lightened(0.25))
	HS.draw_label(self, Vector2(PAD, 33), nm, 22, nc, 0.12, &"bold")
	# right side: self-revive pips, then shield tier chip
	var x := BAR_R
	if _life == 0:
		var max_sh: float = float(_s.get("max_shield", 0.0))
		var cur_sh: float = float(_s.get("shield", 0.0))
		if max_sh > 0.0 and (cur_sh > 0.01 or _break_t > 0.0):
			var tier: int = int(_s.get("shield_tier", 0))
			var tc := HS.tier_color(tier)
			var tn := HS.tier_name(tier)
			var tw := HS.label_width(tn, 18, 0.1, &"bold") + 16.0
			var cr := Rect2(x - tw, 10.0, tw, 27.0)
			# neutral rank chip (dark fill + accent outline) so it never reads as weapon/shield rarity
			var cp := HS.chamfer_poly(cr, [0.0, 6.0, 0.0, 6.0])
			draw_colored_polygon(cp, Color(0.03, 0.035, 0.045, 0.55))
			var cpe := cp.duplicate(); cpe.append(cp[0])
			draw_polyline(cpe, Color(HS.C_ACCENT.r, HS.C_ACCENT.g, HS.C_ACCENT.b, 0.85), 1.5, true)
			HS.draw_label(self, Vector2(cr.position.x + 8.0, 31.0), tn, 18, HS.text_color(), 0.1, &"bold")
			x -= tw + 16.0
	var sr: int = int(_s.get("self_revives", 0))
	if sr > 0 and _life != 2:
		var gc := HS.C_ACCENT_HOT
		for i in mini(sr, 5):
			var c := Vector2(x - 8.0 - i * 18.0, 25.0)
			var d := PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0), c + Vector2(0, 7), c + Vector2(-7, 0)])
			draw_colored_polygon(d, gc)
			draw_polyline(PackedVector2Array([d[0], d[1], d[2], d[3], d[0]]), Color(0, 0, 0, 0.5), 1.0, true)
		x -= mini(sr, 5) * 18.0 + 6.0
		var lt := "SELF-REVIVE"
		var lw := HS.label_width(lt, 18, 0.08)
		HS.draw_label(self, Vector2(x - lw - 4.0, 32), lt, 18, Color(gc.r, gc.g, gc.b, 0.9), 0.08)

func _draw_alive() -> void:
	var max_hp: float = maxf(1.0, float(_s.get("max_hp", 100.0)))
	var max_sh: float = maxf(0.0, float(_s.get("max_shield", 0.0)))
	var tier: int = int(_s.get("shield_tier", 0))
	var tc := HS.tier_color(tier)
	var low := _hp_frac < 0.3
	var crit := _hp_frac < 0.2
	var pulse := 0.5 + 0.5 * sin(_t * 9.0)
	var red := HS.sem(&"enemy")
	# ---------------- shield segments
	var nseg := int(ceil(max_sh / SEG - 0.001))
	var sh_w := BAR_R - BAR_X - 62.0
	if nseg > 0:
		var gap := 6.0
		var segw := (sh_w - gap * (nseg - 1)) / nseg
		var brk := _break_t / 0.75
		for i in nseg:
			var x0 := BAR_X + i * (segw + gap)
			var x1 := x0 + segw
			var lo := i * SEG
			var cap := minf(SEG, max_sh - lo)
			_slant(x0, x1, SH_Y, SH_H, Color(0, 0, 0, 0.42))
			var tf := clampf((_sh_trail - lo) / cap, 0.0, 1.0)
			var ff := clampf((_sh_disp - lo) / cap, 0.0, 1.0)
			if tf > ff:
				_slant(x0, x0 + segw * tf, SH_Y, SH_H, Color(1, 1, 1, 0.55))
			if ff > 0.0:
				_slant(x0, x0 + segw * ff, SH_Y, SH_H, tc)
				# top highlight
				_slant(x0 + 1, x0 + segw * ff - 1, SH_Y + 1, 4.0, Color(1, 1, 1, 0.28))
			_slant_outline(x0, x1, SH_Y, SH_H, Color(tc.r, tc.g, tc.b, 0.55 if ff > 0.0 else 0.32), 1.5)
			if brk > 0.0:
				_slant(x0, x1, SH_Y, SH_H, Color(1, 1, 1, 0.75 * brk * brk))
		if brk > 0.0:
			_draw_crack(Rect2(BAR_X, SH_Y, sh_w, SH_H), brk, tc)
		# shield numeral
		var shv := int(round(_sh_disp))
		var sc := tc if shv > 0 else HS.dim_color()
		_tab_text(Vector2(BAR_R + 2.0, SH_Y + SH_H + 1.0), str(shv), 32, sc, 5)
	else:
		HS.draw_label(self, Vector2(BAR_X, SH_Y + 17), "NO SHIELD", 18, HS.dim_color(), 0.1)
	# ---------------- HP bar
	var bw := BAR_R - BAR_X
	_slant(BAR_X, BAR_R, HP_Y, HP_H, Color(0, 0, 0, 0.5))
	# 25-hp notches background
	var fill_c := HS.C_HEALTH
	if HS.high_contrast:
		fill_c = Color.WHITE
	if low:
		fill_c = red
		if crit:
			fill_c = red.lerp(Color(1, 0.75, 0.72), 0.35 * pulse)
	var x_disp := BAR_X + bw * _hp_disp
	var x_trail := BAR_X + bw * _hp_trail
	var x_tgt := BAR_X + bw * _hp_frac
	# damage chunk trail (lighter)
	if _hp_trail > _hp_disp + 0.001:
		var chunk := Color(1.0, 0.42, 0.38, 0.95) if not low else Color(1.0, 0.86, 0.82, 0.95)
		if HS.colorblind == "protan" or HS.colorblind == "deutan":
			chunk = Color(1.0, 0.72, 0.35, 0.95) if not low else Color(1, 0.9, 0.75, 0.95)
		_slant(x_disp, x_trail, HP_Y, HP_H, chunk)
	# heal ghost
	if _hp_frac > _hp_disp + 0.001:
		var hc := HS.sem(&"heal")
		_slant(x_disp, x_tgt, HP_Y, HP_H, Color(hc.r, hc.g, hc.b, 0.45 + 0.2 * pulse))
		_slant(x_tgt - 3.0, x_tgt, HP_Y, HP_H, hc)
	if _hp_disp > 0.0:
		_slant(BAR_X, x_disp, HP_Y, HP_H, fill_c)
		_slant(BAR_X + 1, x_disp - 1, HP_Y + 2, 6.0, Color(1, 1, 1, 0.35 if not low else 0.22))
		_slant(BAR_X, x_disp, HP_Y + HP_H - 6.0, 6.0, Color(0, 0, 0, 0.12))
	if _hit_t > 0.0:
		_slant(BAR_X, BAR_R, HP_Y, HP_H, Color(1, 1, 1, 0.25 * _hit_t / 0.18))
	# notch ticks every 25 hp
	var notches := int(max_hp / 25.0)
	for i in range(1, notches):
		var nx := BAR_X + bw * (i * 25.0 / max_hp)
		draw_line(Vector2(nx + SKEW, HP_Y + 1), Vector2(nx, HP_Y + HP_H - 1), Color(0, 0, 0, 0.22), 2.0, true)
	_slant_outline(BAR_X, BAR_R, HP_Y, HP_H, Color(1, 1, 1, 0.22) if not low else Color(red.r, red.g, red.b, 0.5 + 0.4 * pulse * float(crit)), 1.5)
	# ---------------- big HP numeral
	var nc := HS.text_color()
	if low:
		nc = red.lightened(0.1)
		if crit:
			nc = nc.lerp(Color.WHITE, 0.35 * pulse)
	var hp_txt := _fmt_num(_hp_num)
	_tab_text(Vector2(NUM_R, HP_Y + HP_H + 2.0), hp_txt, 72, nc, 7)
	# labels under
	HS.draw_label(self, Vector2(PAD, sz_y() - 16.0), "HEALTH", 18, HS.dim_color(), 0.1)
	var mx := "/ %d" % int(max_hp)
	var mw := HS.text_width(mx, 20, &"semibold")
	HS.draw_text(self, Vector2(NUM_R - mw, sz_y() - 16.0), mx, 20, HS.dim_color(), &"semibold")
	var status := ""
	var stc := HS.dim_color()
	if _hp_frac > _hp_disp + 0.001:
		status = "+ HEALING"
		stc = HS.sem(&"heal")
	elif crit:
		status = "CRITICAL — HEAL UP"
		stc = Color(red.r, red.g, red.b, 0.6 + 0.4 * pulse)
	elif low:
		status = "LOW HEALTH"
		stc = red
	elif _break_t > 0.0:
		status = "SHIELD BROKEN"
		stc = HS.tier_color(tier)
	if status != "":
		HS.draw_label(self, Vector2(BAR_X, sz_y() - 16.0), status, 18, stc, 0.1, &"bold")

func sz_y() -> float:
	return design_size.y

func _draw_crack(r: Rect2, k: float, tc: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _rng_seed
	var a := clampf(k * 1.6, 0.0, 1.0)
	for j in 3:
		var pts := PackedVector2Array()
		var x := r.position.x + r.size.x * (0.15 + 0.32 * j) + rng.randf_range(-20, 20)
		var y := r.position.y - 4.0
		pts.append(Vector2(x, y))
		for n in 4:
			x += rng.randf_range(-12, 12)
			y += (r.size.y + 8.0) / 4.0
			pts.append(Vector2(x, y))
		draw_polyline(pts, Color(0.02, 0.02, 0.03, 0.85 * a), 3.0, true)
		draw_polyline(pts, Color(1, 1, 1, 0.9 * a), 1.2, true)
	# flying shards
	var spread := (1.0 - k) * 46.0
	for n in 9:
		var c := Vector2(r.position.x + rng.randf() * r.size.x, r.get_center().y)
		var dir := Vector2(rng.randf_range(-0.6, 0.6), -1.0 if n % 2 == 0 else 1.0).normalized()
		var p := c + dir * spread * rng.randf_range(0.6, 1.2)
		var s := rng.randf_range(3.0, 6.0)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s * 0.7, 0), p + Vector2(0, s), p + Vector2(-s * 0.7, 0)]), Color(tc.r, tc.g, tc.b, a))

func _draw_downed() -> void:
	# Compact strip: the DownedOverlay ring is the primary indicator, so this is just
	# "DOWNED" + bleed seconds + a thin bleed bar, anchored to the card's bottom-left.
	var sz := design_size
	var dc := HS.sem(&"downed")
	var bleed: float = maxf(0.0, float(_s.get("bleed_left", 0.0)))
	var bmax: float = maxf(1.0, float(_s.get("bleed_max", 35.0)))
	var pulse := 0.5 + 0.5 * sin(_t * 6.0)
	var urgent := bleed < 10.0
	var r := Rect2(0.0, sz.y - 70.0, 330.0, 70.0)
	var cuts := [0.0, 14.0, 0.0, 14.0]
	HS.draw_panel(self, r, cuts, Color(0, 0, 0, 0), Color(0.16, 0.07, 0.03, 0.8) if not HS.high_contrast else Color(0.14, 0.06, 0.02, 0.92))
	draw_rect(Rect2(r.position.x, r.position.y, 6, r.size.y - 14.0), _desat(dc, 0.25))
	var tc := dc.lerp(Color.WHITE, 0.15 * pulse)
	HS.draw_label(self, Vector2(PAD, r.position.y + 38.0), "DOWNED", 30, tc, 0.12, &"bold")
	var nc := dc.lightened(0.2) if not urgent else HS.sem(&"enemy").lerp(Color.WHITE, 0.3 * pulse)
	var secs := "%ds" % int(ceil(bleed))
	_tab_text(Vector2(r.end.x - 24.0, r.position.y + 40.0), secs, 32, nc, 5)
	# thin bleed bar
	var bx0 := PAD
	var bx1 := r.end.x - 24.0
	var by := r.position.y + 50.0
	draw_rect(Rect2(bx0, by, bx1 - bx0, 6.0), Color(0, 0, 0, 0.5))
	var bc := _desat(dc, 0.1)
	if urgent:
		bc = bc.lerp(HS.sem(&"enemy"), pulse)
	draw_rect(Rect2(bx0, by, (bx1 - bx0) * clampf(bleed / bmax, 0.0, 1.0), 6.0), bc)
	if _life_t > 0.0:
		draw_colored_polygon(HS.chamfer_poly(r, cuts), Color(1, 1, 1, 0.22 * _life_t / 0.25))

func _draw_eye(c: Vector2, w: float, col: Color) -> void:
	# simple "spectating" eye: almond outline + iris + pupil
	var pts := PackedVector2Array()
	var n := 24
	for i in n + 1:
		var u := float(i) / float(n)
		pts.append(c + Vector2(lerpf(-w, w, u), -sin(u * PI) * w * 0.55))
	for i in range(n - 1, 0, -1):
		var u := float(i) / float(n)
		pts.append(c + Vector2(lerpf(-w, w, u), sin(u * PI) * w * 0.55))
	var e := pts.duplicate(); e.append(pts[0])
	draw_polyline(e, col, 3.0, true)
	draw_circle(c, w * 0.34, col)
	draw_circle(c, w * 0.14, Color(0.05, 0.05, 0.06, col.a))

func _draw_dead() -> void:
	# Compact grey strip: eye icon + "SPECTATING" (clear state) + "DROPPED THE CLASS" flavour.
	var sz := design_size
	var gc := HS.C_DEAD
	var r := Rect2(0.0, sz.y - 84.0, 400.0, 84.0)
	var cuts := [0.0, 14.0, 0.0, 14.0]
	HS.draw_panel(self, r, cuts, Color(0, 0, 0, 0), Color(0.06, 0.06, 0.07, 0.78) if not HS.high_contrast else Color(0.05, 0.05, 0.06, 0.92))
	draw_rect(Rect2(r.position.x, r.position.y, 6, r.size.y - 14.0), gc)
	_draw_eye(Vector2(PAD + 30.0, r.get_center().y), 26.0, Color(0.86, 0.86, 0.9))
	var tx := PAD + 76.0
	HS.draw_label(self, Vector2(tx, r.position.y + 38.0), "SPECTATING", 28, Color(0.92, 0.92, 0.95), 0.12, &"bold")
	var sub := "DROPPED THE CLASS · BACK NEXT CAPTURE"
	var ls := 18
	var avail := r.end.x - tx - 18.0
	if HS.label_width(sub, ls, 0.08) > avail:
		sub = "DROPPED THE CLASS"
	HS.draw_label(self, Vector2(tx, r.position.y + 64.0), sub, ls, Color(1, 1, 1, 0.66), 0.08)
	if _life_t > 0.0:
		draw_colored_polygon(HS.chamfer_poly(r, cuts), Color(1, 1, 1, 0.22 * _life_t / 0.25))
