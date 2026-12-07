extends "res://ui/hud/widgets/HudWidget.gd"
## SquadCards — compact teammate cards (up to 4), stacked bottom-up directly above the local VitalsCard.
## Each card: player-color strip + initial chip, tracked-caps name, ping dot + ms, speaking bars,
## segmented shield bar (tier color) over a health bar with a delayed damage trail.
## DOWNED (life 1): orange card, "DOWNED"/"REVIVING" tag, draining bleed-out bar (pulses < 10 s), revive fill.
## DEAD (life 2): grey card, skull chip, "DROPPED THE CLASS · SPECTATING".

const CARD_H := 68.0
const GAP := 8.0
const MAX_CARDS := 4
const TRAIL_HOLD := 0.45      # s the damage chunk lingers before draining
const TRAIL_RATE := 0.6       # bar fraction per second the chunk drains
const FLASH_TIME := 0.15

var _squad: Array = []
var _anim: Dictionary = {}    # peer_id -> {hp, hp_tr, sh, sh_tr, hold_h, hold_s, life, flash, appear}
var _sig := ""
var _idle := false            # perf: no card animating and the squad array is the same object as last frame
var _sq_ref = null

func apply_state(s: Dictionary) -> void:
	var sq = s.get("squad", [])
	if not (sq is Array):
		sq = []
	if _idle and is_same(sq, _sq_ref) and not (hud != null and bool(hud.get("preview_mode"))):
		return   # PveHUD builds a fresh squad array on every 30 Hz poll; same object = nothing new
	_sq_ref = sq
	_squad = []
	for m in sq:
		if m is Dictionary:
			_squad.append(m)
		if _squad.size() >= MAX_CARDS:
			break
	var dt := get_process_delta_time()
	var animating := false
	var seen := {}
	var sig := ""
	for m in _squad:
		var pid := int(m.get("peer_id", 0))
		seen[pid] = true
		var max_hp := maxf(1.0, float(m.get("max_hp", 100.0)))
		var max_sh := float(m.get("max_shield", 100.0))
		var hp_f := clampf(float(m.get("hp", 0.0)) / max_hp, 0.0, 1.0)
		var sh_f := clampf(float(m.get("shield", 0.0)) / max_sh, 0.0, 1.0) if max_sh > 0.0 else 0.0
		var life := int(m.get("life", 0))
		if not _anim.has(pid):
			_anim[pid] = {"hp": hp_f, "hp_tr": hp_f, "sh": sh_f, "sh_tr": sh_f, "hold_h": 0.0, "hold_s": 0.0,
				"life": life, "flash": 0.0, "appear": 0.0}
		var a: Dictionary = _anim[pid]
		if int(a.life) != life:
			a.life = life
			a.flash = 1.0
		if _step_bar(a, "hp", "hp_tr", "hold_h", hp_f, dt):
			animating = true
		if _step_bar(a, "sh", "sh_tr", "hold_s", sh_f, dt):
			animating = true
		if float(a.flash) > 0.0:
			a.flash = maxf(0.0, float(a.flash) - dt / FLASH_TIME)
			animating = true
		if float(a.appear) < 1.0:
			a.appear = minf(1.0, float(a.appear) + dt / 0.14)
			animating = true
		if life == 1 or bool(m.get("speaking", false)):
			animating = true
		sig += "%d|%s|%d|%d|%d|%d|%d|%d|%d;" % [pid, String(m.get("name", "")), life, int(m.get("color", 0)),
			int(m.get("shield_tier", 0)), int(m.get("ping_ms", -1)), int(round(float(m.get("bleed_left", 0.0)))),
			int(float(m.get("revive_progress", 0.0)) * 100.0), int(max_sh)]
	for k in _anim.keys():
		if not seen.has(k):
			_anim.erase(k)
	if animating or sig != _sig:
		_sig = sig
		queue_redraw()
	_idle = not animating

## Smooth bar value + delayed damage chunk. Returns true while animating.
func _step_bar(a: Dictionary, k: String, kt: String, kh: String, target: float, dt: float) -> bool:
	var v: float = a[k]
	var tr: float = a[kt]
	if target < v - 0.003:
		tr = maxf(tr, v)
		a[kh] = TRAIL_HOLD
	v = lerpf(v, target, 1.0 - exp(-dt * 16.0))
	if absf(v - target) < 0.002:
		v = target
	if tr < v:
		tr = v
	elif tr > v:
		if float(a[kh]) > 0.0:
			a[kh] = float(a[kh]) - dt
		else:
			tr = maxf(v, tr - TRAIL_RATE * dt)
	a[k] = v
	a[kt] = tr
	return absf(v - target) > 0.0005 or tr > v + 0.0005

# ------------------------------------------------------------------ drawing
func _draw() -> void:
	for i in _squad.size():
		var y := design_size.y - float(i + 1) * CARD_H - float(i) * GAP
		_draw_card(Rect2(0.0, y, design_size.x, CARD_H), _squad[i])

func _baseline(cy: float, size: int, weight: StringName = &"bold") -> float:
	var f := HS.font(weight)
	return cy + (f.get_ascent(size) - f.get_descent(size)) * 0.5

func _fit(text: String, size: int, tracking: float, maxw: float, weight: StringName = &"bold") -> String:
	var t := text.to_upper()
	if HS.label_width(t, size, tracking, weight) <= maxw:
		return t
	while t.length() > 1 and HS.label_width(t + "…", size, tracking, weight) > maxw:
		t = t.substr(0, t.length() - 1)
	return t + "…"

func _draw_card(r: Rect2, m: Dictionary) -> void:
	var pid := int(m.get("peer_id", 0))
	var a: Dictionary = _anim.get(pid, {})
	var life := int(m.get("life", 0))
	var pc := HS.player_color(int(m.get("color", 0)))
	var dn := HS.sem(&"downed")
	var appear := float(a.get("appear", 1.0))
	var ox := (1.0 - appear) * -40.0
	r.position.x += ox
	var cuts := [0.0, 12.0, 0.0, 12.0]
	var poly := HS.chamfer_poly(r, cuts)
	var bleed_left := float(m.get("bleed_left", 0.0))
	var bleed_max := maxf(1.0, float(m.get("bleed_max", 35.0)))
	var urgent := life == 1 and bleed_left < 10.0
	var pulse := 0.5 + 0.5 * sin(_t * (9.0 if urgent else 4.0))
	# --- panel
	var fill := HS.panel_color()
	var edge := Color(1, 1, 1, 0.32) if HS.high_contrast else HS.C_PANEL_EDGE
	if life == 1:
		fill = Color(dn.r * 0.30, dn.g * 0.16, dn.b * 0.10, 0.72 + 0.1 * pulse)
		edge = Color(dn.r, dn.g, dn.b, 0.55 + 0.4 * pulse)
	elif life == 2:
		fill = Color(0.06, 0.06, 0.07, 0.55 if not HS.high_contrast else 0.85)
		edge = Color(1, 1, 1, 0.08)
	draw_colored_polygon(poly, Color(fill.r, fill.g, fill.b, fill.a * appear))
	var ep := poly.duplicate()
	ep.append(poly[0])
	draw_polyline(ep, Color(edge.r, edge.g, edge.b, edge.a * appear), 2.0 if life == 1 else 1.5, true)
	# --- color strip (left edge)
	var strip_c := pc if life != 2 else HS.C_DEAD.darkened(0.25)
	draw_rect(Rect2(r.position.x, r.position.y, 5.0, r.size.y - cuts[3]), strip_c)
	# --- chip
	var chip := Rect2(r.position.x + 15.0, r.position.y + 14.0, 40.0, 40.0)
	_draw_chip(chip, m, life, pc, dn, pulse)
	# --- header row: name (+ tag), right side ping/speaking or bleed seconds
	var nx := r.position.x + 66.0
	var right := r.end.x - 14.0
	var name_y := r.position.y + 28.0
	var right_used := _draw_ping(Vector2(right, r.position.y + 21.0), int(m.get("ping_ms", -1)), life)
	if bool(m.get("speaking", false)) and life != 2:
		right_used += _draw_speaking(Vector2(right - right_used - 8.0, r.position.y + 21.0), pc) + 8.0
	var name_c := HS.text_color() if life != 2 else HS.C_DEAD.lightened(0.25)
	var revive := clampf(float(m.get("revive_progress", 0.0)), 0.0, 1.0)
	if life == 1:
		var secs := "%ds" % int(ceil(bleed_left))
		var sec_c := HS.sem(&"enemy") if urgent else dn
		if urgent:
			sec_c = sec_c.lerp(Color.WHITE, 0.35 * pulse)
		var sw := HS.text_width(secs, 26, &"bold")
		var sec_x := right - right_used - 12.0 - sw
		HS.draw_text(self, Vector2(sec_x, name_y + 1.0), secs, 26, sec_c, &"bold")
		var tag := "REVIVING" if revive > 0.0 else "DOWNED"
		var tag_c := HS.sem(&"heal") if revive > 0.0 else dn
		var tag_w := HS.label_width(tag, 18, 0.12, &"bold") + 14.0
		var name_max := sec_x - nx - tag_w - 18.0
		var nm := _fit(String(m.get("name", "?")), 22, 0.08, name_max)
		var nw := HS.draw_label(self, Vector2(nx, name_y), nm, 22, name_c, 0.08, &"bold")
		var tr := Rect2(nx + nw + 8.0, name_y - 19.0, tag_w, 24.0)
		draw_colored_polygon(HS.chamfer_poly(tr, [0.0, 5.0, 0.0, 5.0]), tag_c)
		HS.draw_label(self, Vector2(tr.position.x + 7.0, name_y), tag, 18, Color(0.05, 0.05, 0.06), 0.12, &"bold")
		_draw_downed_bars(Rect2(nx, r.position.y + 38.0, right - nx, 22.0), bleed_left / bleed_max, revive, urgent, pulse, dn)
	elif life == 2:
		# readable, not just dim grey: name at ~0.78 alpha + a clear DEAD tag with an X glyph
		var dtag := "DEAD"
		var dtag_w := HS.label_width(dtag, 18, 0.14, &"bold") + 36.0
		var nm2 := _fit(String(m.get("name", "?")), 22, 0.08, right - right_used - nx - dtag_w - 20.0)
		var nc2 := HS.text_color()
		nc2.a = 0.78
		var w2 := HS.draw_label(self, Vector2(nx, name_y), nm2, 22, nc2, 0.08, &"bold")
		var dr := Rect2(nx + w2 + 10.0, name_y - 19.0, dtag_w, 24.0)
		var dfill := Color(0.78, 0.78, 0.80, 0.92)
		draw_colored_polygon(HS.chamfer_poly(dr, [0.0, 5.0, 0.0, 5.0]), dfill)
		var xc := Vector2(dr.position.x + 13.0, dr.get_center().y)
		var xk := 5.5
		var xd := Color(0.07, 0.07, 0.08)
		draw_line(xc + Vector2(-xk, -xk), xc + Vector2(xk, xk), xd, 3.0, true)
		draw_line(xc + Vector2(-xk, xk), xc + Vector2(xk, -xk), xd, 3.0, true)
		HS.draw_label(self, Vector2(dr.position.x + 26.0, name_y), dtag, 18, xd, 0.14, &"bold")
		var sub_c := HS.dim_color()
		sub_c.a = maxf(sub_c.a, 0.85)
		HS.draw_label(self, Vector2(nx, r.position.y + 56.0), "DROPPED THE CLASS · SPECTATING", 18, sub_c, 0.06, &"semibold")
	else:
		var nm3 := _fit(String(m.get("name", "?")), 22, 0.08, right - right_used - nx - 12.0)
		HS.draw_label(self, Vector2(nx, name_y), nm3, 22, name_c, 0.08, &"bold")
		_draw_vitals(Rect2(nx, r.position.y + 36.0, right - nx, 26.0), m, a)
	# --- state-change flash
	var fl := float(a.get("flash", 0.0))
	if fl > 0.0:
		draw_colored_polygon(poly, Color(1, 1, 1, 0.28 * fl))

func _draw_chip(chip: Rect2, m: Dictionary, life: int, pc: Color, dn: Color, pulse: float) -> void:
	var cp := HS.chamfer_poly(chip, [0.0, 8.0, 0.0, 8.0])
	var c := chip.get_center()
	if life == 2:
		draw_colored_polygon(cp, Color(0.32, 0.32, 0.35, 0.9))
		_draw_skull(c, 15.0, Color(0.07, 0.07, 0.08))
		return
	if life == 1:
		draw_colored_polygon(cp, Color(dn.r, dn.g, dn.b, 0.8 + 0.2 * pulse))
		var k := 11.0
		var th := 6.0
		var dark := Color(0.08, 0.05, 0.04)
		draw_rect(Rect2(c.x - th * 0.5, c.y - k, th, k * 2.0), dark)
		draw_rect(Rect2(c.x - k, c.y - th * 0.5, k * 2.0, th), dark)
		return
	draw_colored_polygon(cp, pc)
	var nm := String(m.get("name", "?"))
	var ini := nm.substr(0, 1).to_upper() if nm != "" else "?"
	HS.draw_text(self, Vector2(chip.position.x, _baseline(c.y, 26)), ini, 26, Color(0.04, 0.05, 0.06), &"bold", HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, 0)

func _draw_skull(c: Vector2, rad: float, col: Color) -> void:
	draw_circle(c + Vector2(0, -2.0), rad * 0.78, col)
	draw_rect(Rect2(c.x - rad * 0.45, c.y + rad * 0.25, rad * 0.9, rad * 0.55), col)
	var hole := Color(0.32, 0.32, 0.35)
	draw_circle(c + Vector2(-rad * 0.32, -1.0), rad * 0.2, hole)
	draw_circle(c + Vector2(rad * 0.32, -1.0), rad * 0.2, hole)
	draw_rect(Rect2(c.x - 1.0, c.y + rad * 0.48, 2.0, rad * 0.32), hole)

## Ping dot + "42ms" right-aligned at `p` (x = right edge, y = row center). Returns used width.
func _draw_ping(p: Vector2, ping: int, life: int) -> float:
	var col := Color(0.6, 0.6, 0.62)
	var txt := "--"
	if ping >= 0:
		txt = "%dms" % ping
		if ping < 60:
			col = HS.sem(&"good")
		elif ping < 120:
			col = HS.C_WARN
		else:
			col = HS.sem(&"enemy")
	var tw := HS.text_width(txt, 18, &"medium")
	var dim := HS.dim_color()
	if life == 2:
		dim.a *= 0.7
	HS.draw_text(self, Vector2(p.x - tw, _baseline(p.y, 18, &"medium")), txt, 18, dim, &"medium", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)
	var dc := Vector2(p.x - tw - 10.0, p.y)
	draw_circle(dc, 6.0, Color(0, 0, 0, 0.5))
	draw_circle(dc, 4.5, col)
	return tw + 18.0

## Animated voice bars ending at x = p.x. Returns width.
func _draw_speaking(p: Vector2, col: Color) -> float:
	var w := 4.0
	var gap := 3.0
	var n := 3
	var total := n * w + (n - 1) * gap
	for i in n:
		var h := 6.0 + 10.0 * (0.5 + 0.5 * sin(_t * 11.0 + i * 1.9))
		var x := p.x - total + i * (w + gap)
		draw_rect(Rect2(x - 1.0, p.y - h * 0.5 - 1.0, w + 2.0, h + 2.0), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(x, p.y - h * 0.5, w, h), col)
	return total

func _slant(r: Rect2, col: Color, skew: float = 4.0) -> void:
	if r.size.x <= 0.5:
		return
	draw_colored_polygon(HS.slant_rect(r, skew), col)

func _draw_vitals(r: Rect2, m: Dictionary, a: Dictionary) -> void:
	var max_sh := float(m.get("max_shield", 100.0))
	var tier := int(m.get("shield_tier", 0))
	var tc := HS.tier_color(tier)
	var sh_h := 8.0
	var hp_h := 10.0
	var sy := r.position.y
	var hy := r.position.y + sh_h + 4.0
	var w := r.size.x
	var x0 := r.position.x
	# shield segments
	var nseg := clampi(int(round(max_sh / 25.0)), 1, 6) if max_sh > 0.0 else 0
	var sh: float = a.get("sh", 0.0)
	var sh_tr: float = a.get("sh_tr", 0.0)
	if nseg > 0:
		var g := 4.0
		var sw := (w - g * (nseg - 1)) / nseg
		for j in nseg:
			var lo := float(j) / nseg
			var hi := float(j + 1) / nseg
			var sx := x0 + j * (sw + g)
			var srect := Rect2(sx, sy, sw, sh_h)
			_slant(srect, Color(0.02, 0.025, 0.035, 0.78))
			_slant(srect, Color(tc.r, tc.g, tc.b, 0.16))
			var ftr := clampf((sh_tr - lo) / (hi - lo), 0.0, 1.0)
			if ftr > 0.0:
				_slant(Rect2(sx, sy, sw * ftr, sh_h), Color(1, 1, 1, 0.55))
			var f := clampf((sh - lo) / (hi - lo), 0.0, 1.0)
			if f > 0.0:
				_slant(Rect2(sx, sy, sw * f, sh_h), tc)
			# 1 px tier-tinted outline keeps empty cells legible on bright sky
			var ol := HS.slant_rect(srect.grow(0.5), 4.0)
			ol.append(ol[0])
			draw_polyline(ol, Color(tc.lightened(0.2).r, tc.lightened(0.2).g, tc.lightened(0.2).b, 0.85 if HS.high_contrast else 0.6), 1.0, true)
	# health
	var hp: float = a.get("hp", 0.0)
	var hp_tr: float = a.get("hp_tr", 0.0)
	_slant(Rect2(x0, hy, w, hp_h), Color(0, 0, 0, 0.55))
	if hp_tr > hp:
		_slant(Rect2(x0, hy, w * hp_tr, hp_h), Color(HS.C_ENEMY.r, HS.C_ENEMY.g, HS.C_ENEMY.b, 0.85) if HS.colorblind == "none" else HS.sem(&"damage"))
	var hc := HS.C_HEALTH if hp > 0.3 else HS.sem(&"damage")
	_slant(Rect2(x0, hy, w * hp, hp_h), hc)
	for q in [0.25, 0.5, 0.75]:
		var qx: float = x0 + w * float(q)
		draw_line(Vector2(qx + 2.0, hy), Vector2(qx, hy + hp_h), Color(0, 0, 0, 0.55), 2.0)

func _draw_downed_bars(r: Rect2, bleed: float, revive: float, urgent: bool, pulse: float, dn: Color) -> void:
	var x0 := r.position.x
	var w := r.size.x
	var bc := HS.sem(&"enemy") if urgent else dn
	var ba := 1.0 if not urgent else 0.55 + 0.45 * pulse
	if revive > 0.0:
		var by := r.position.y
		_slant(Rect2(x0, by, w, 8.0), Color(0, 0, 0, 0.55))
		_slant(Rect2(x0, by, w * clampf(bleed, 0.0, 1.0), 8.0), Color(bc.r, bc.g, bc.b, ba))
		var ry := by + 12.0
		var hc := HS.sem(&"heal")
		_slant(Rect2(x0, ry, w, 10.0), Color(0, 0, 0, 0.55))
		_slant(Rect2(x0, ry, w, 10.0), Color(hc.r, hc.g, hc.b, 0.15))
		_slant(Rect2(x0, ry, w * revive, 10.0), hc)
		# leading edge glint
		var ex := x0 + w * revive
		draw_line(Vector2(ex + 4.0, ry - 2.0), Vector2(ex, ry + 12.0), Color(1, 1, 1, 0.9), 2.0)
	else:
		var by2 := r.position.y + 4.0
		_slant(Rect2(x0, by2, w, 12.0), Color(0, 0, 0, 0.55))
		_slant(Rect2(x0, by2, w * clampf(bleed, 0.0, 1.0), 12.0), Color(bc.r, bc.g, bc.b, ba))
		# 5 s ticks so the drain reads like a countdown
		for q in [0.25, 0.5, 0.75]:
			var qx: float = x0 + w * float(q)
			draw_line(Vector2(qx + 3.0, by2), Vector2(qx, by2 + 12.0), Color(0, 0, 0, 0.5), 2.0)
