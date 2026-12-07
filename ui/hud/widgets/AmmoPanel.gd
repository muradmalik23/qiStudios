extends "res://ui/hud/widgets/HudWidget.gd"
## AmmoPanel — active weapon block (bottom-right, 560x188 @1440p). Original art.
## Weapon name + class-year rarity chip/stripe, huge tabular magazine count / reserve, bullet ticks,
## low/empty/reload states, fire-mode chip, and a row of 4 weapon slot tiles with procedural silhouettes.

const SLOT_ORDER := ["primary", "secondary", "heavy", "melee"]
const SLOT_KEYS := ["1", "2", "3", "4"]
const PANEL_Y := 66.0
const PAD := 22.0

var _s: Dictionary = {}
var _w: Dictionary = {}
var _sig := ""
var _mag_disp := 0.0
var _last_mag := -1
var _kick := 0.0            # small punch when a round is fired
var _swap_t := 0.0          # weapon swap flash
var _last_id := ""
var _charge := 0.0          # state.charge (0..1) heavy charge-up
var _life := 0
var _fade := 1.0            # dims the panel while downed/dead

## Normalized ammo view: {mag, ms, reserve, mode: "mag"|"energy"|"charges", has_reserve}
func _ammo() -> Dictionary:
	var ms: int = int(_w.get("mag_size", 0))
	if ms <= 0 and float(_w.get("energy_max", 0.0)) > 0.0:
		var em: float = float(_w.get("energy_max", 100.0))
		return {"mag": int(round(100.0 * clampf(float(_w.get("energy", 0.0)) / em, 0.0, 1.0))), "ms": 100, "reserve": 0, "mode": "energy", "has_reserve": false}
	if ms <= 0 and int(_w.get("charges_max", 0)) > 0:
		return {"mag": int(_w.get("charges", 0)), "ms": int(_w.get("charges_max", 1)), "reserve": int(_w.get("reserve", 0)), "mode": "charges", "has_reserve": _w.has("reserve")}
	return {"mag": int(_w.get("mag", 0)), "ms": maxi(1, ms if ms > 0 else 30), "reserve": int(_w.get("reserve", 0)), "mode": "mag", "has_reserve": true}

func apply_state(s: Dictionary) -> void:
	_s = s
	var wv = s.get("weapon", {})
	_w = wv if wv is Dictionary else {}
	_charge = clampf(float(s.get("charge", 0.0)), 0.0, 1.0)
	_life = int(s.get("life", 0))
	var am := _ammo()
	var mag: int = int(am.mag)
	var id := String(_w.get("id", ""))
	if id != _last_id:
		_last_id = id
		_swap_t = 0.22
		_last_mag = mag
	elif _last_mag >= 0 and mag < _last_mag:
		_kick = 0.09
	_last_mag = mag
	var sig := "%s|%d|%d|%d|%s|%s|%.3f|%d|%s|%.2f|%d|%d" % [id, mag, int(am.ms), int(am.reserve),
		str(_w.get("reloading", false)), String(_w.get("fire_mode", "")), float(_w.get("reload_progress", 0.0)),
		int(_w.get("tier", 0)), str(s.get("slots", []).hash()), _charge, int(_w.get("grenades", -1)), _life]
	if sig != _sig:
		_sig = sig
		queue_redraw()

func _process(delta: float) -> void:
	super._process(delta)
	var anim := false
	var want := 1.0 if _life == 0 else (0.5 if _life == 1 else 0.0)  # hidden while dead/spectating
	if absf(_fade - want) > 0.005:
		_fade = move_toward(_fade, want, delta / 0.15)
		modulate.a = _fade
	if _kick > 0.0:
		_kick = maxf(0.0, _kick - delta); anim = true
	if _swap_t > 0.0:
		_swap_t = maxf(0.0, _swap_t - delta); anim = true
	if not _w.is_empty() and not _is_melee():
		var am := _ammo()
		if bool(_w.get("reloading", false)) or float(am.mag) <= int(am.ms) * 0.25:
			anim = true
	if anim:
		queue_redraw()

# ------------------------------------------------------------------ helpers
# ------------------------------------------------------------------ unarmed detection
func _has_slots() -> bool:
	for sl in _slots_arr():
		if sl is Dictionary and not sl.is_empty():
			return true
	return false

func _unarmed() -> bool:
	if _w.is_empty():
		return true
	if String(_w.get("name", "")) == "" and String(_w.get("id", "")) == "":
		return true
	if bool(_w.get("melee", false)):
		return false
	for sl in _slots_arr():
		if sl is Dictionary and bool(sl.get("active", false)) and String(sl.get("slot", "")) == "melee":
			return false
	var no_energy := float(_w.get("energy_max", 0.0)) <= 0.0 and int(_w.get("charges_max", 0)) <= 0
	return no_energy and int(_w.get("mag_size", 0)) <= 0 and int(_w.get("mag", 0)) <= 0 and int(_w.get("reserve", 0)) <= 0
func _is_melee() -> bool:
	if bool(_w.get("melee", false)):
		return true
	for sl in _slots_arr():
		if sl is Dictionary and bool(sl.get("active", false)):
			return String(sl.get("slot", "")) == "melee"
	return int(_w.get("mag_size", 1)) <= 0 and float(_w.get("energy_max", 0.0)) <= 0.0 and int(_w.get("charges_max", 0)) <= 0

func _slots_arr() -> Array:
	var a = _s.get("slots", [])
	return a if a is Array else []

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

func _chip(pos: Vector2, text: String, fill: Color, txt: Color, size: int = 15, outline_only: bool = false) -> float:
	var w := HS.label_width(text, size, 0.1) + 16.0
	var r := Rect2(pos, Vector2(w, size + 8.0))
	var p := HS.chamfer_poly(r, [0.0, 6.0, 0.0, 6.0])
	if outline_only:
		draw_colored_polygon(p, Color(0, 0, 0, 0.35))
		var e := p.duplicate(); e.append(p[0])
		draw_polyline(e, fill, 1.5, true)
	else:
		draw_colored_polygon(p, fill)
	var f := HS.font(&"bold")
	var x := pos.x + 8.0
	var t := text.to_upper()
	for i in t.length():
		draw_string(f, Vector2(x, pos.y + size + 1.0), t[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, txt)
		x += f.get_string_size(t[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + size * 0.1
	return w

func _draw_infinity(c: Vector2, rx: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 65:
		var a := TAU * float(i) / 64.0
		var d := 1.0 + sin(a) * sin(a)
		pts.append(c + Vector2(rx * cos(a) / d, rx * 0.9 * sin(a) * cos(a) / d))
	draw_polyline(pts, Color(0, 0, 0, 0.55 * col.a), width + 5.0, true)
	draw_polyline(pts, col, width, true)

# ------------------------------------------------------------------ silhouettes (box-relative, facing right)
static func silhouette(ci: CanvasItem, kind: String, r: Rect2, col: Color) -> void:
	var o := r.position
	var w := r.size.x
	var h := r.size.y
	var P := func(pts: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in pts:
			out.append(o + Vector2(p.x * w, p.y * h))
		return out
	match kind:
		"primary", "rifle":
			# stock, receiver, barrel, mag, scope
			ci.draw_colored_polygon(P.call([Vector2(0.0, 0.38), Vector2(0.2, 0.36), Vector2(0.24, 0.5), Vector2(0.2, 0.66), Vector2(0.03, 0.72), Vector2(0.0, 0.62)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.2, 0.34), Vector2(0.66, 0.34), Vector2(0.7, 0.42), Vector2(0.7, 0.58), Vector2(0.24, 0.6)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.66, 0.4), Vector2(1.0, 0.4), Vector2(1.0, 0.5), Vector2(0.66, 0.52)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.44, 0.58), Vector2(0.54, 0.58), Vector2(0.58, 0.96), Vector2(0.48, 0.98)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.3, 0.58), Vector2(0.38, 0.58), Vector2(0.36, 0.86), Vector2(0.27, 0.84)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.34, 0.14), Vector2(0.6, 0.14), Vector2(0.62, 0.3), Vector2(0.32, 0.3)]), col)
		"secondary", "pistol":
			ci.draw_colored_polygon(P.call([Vector2(0.22, 0.22), Vector2(0.86, 0.22), Vector2(0.86, 0.48), Vector2(0.22, 0.5)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.24, 0.48), Vector2(0.48, 0.48), Vector2(0.44, 0.94), Vector2(0.2, 0.94), Vector2(0.18, 0.86)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.48, 0.48), Vector2(0.6, 0.48), Vector2(0.6, 0.62), Vector2(0.48, 0.66)]), col)
		"heavy", "launcher":
			ci.draw_colored_polygon(P.call([Vector2(0.0, 0.26), Vector2(0.86, 0.26), Vector2(0.86, 0.62), Vector2(0.0, 0.62)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.84, 0.18), Vector2(1.0, 0.14), Vector2(1.0, 0.74), Vector2(0.84, 0.7)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.3, 0.62), Vector2(0.42, 0.62), Vector2(0.38, 0.96), Vector2(0.26, 0.96)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.56, 0.62), Vector2(0.64, 0.62), Vector2(0.64, 0.82), Vector2(0.56, 0.82)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.4, 0.08), Vector2(0.54, 0.08), Vector2(0.54, 0.26), Vector2(0.4, 0.26)]), col)
		"melee", "sledge":
			# angled handle + hammer head
			ci.draw_colored_polygon(P.call([Vector2(0.04, 0.8), Vector2(0.1, 0.92), Vector2(0.74, 0.44), Vector2(0.68, 0.34)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.52, 0.18), Vector2(0.72, 0.0), Vector2(0.98, 0.42), Vector2(0.78, 0.6)]), col)
			ci.draw_colored_polygon(P.call([Vector2(0.02, 0.78), Vector2(0.08, 0.74), Vector2(0.16, 0.88), Vector2(0.1, 0.94)]), col)
		_:
			ci.draw_colored_polygon(P.call([Vector2(0.1, 0.3), Vector2(0.9, 0.3), Vector2(0.9, 0.6), Vector2(0.1, 0.6)]), col)

# ------------------------------------------------------------------ draw
func _draw() -> void:
	var sz := design_size
	if _unarmed():
		# neutral compact state: no red 0/0, no reload prompt
		# holstered: show the loadout (no active highlight) with the UNARMED plate tucked right under it
		var ur := Rect2(sz.x - 240.0, sz.y - 58.0, 240.0, 58.0)
		if _has_slots():
			_draw_slots(sz, true)
			ur.position.y = PANEL_Y
		HS.draw_panel(self, ur, [14.0, 0.0, 0.0, 0.0])
		HS.draw_label(self, Vector2(ur.position.x + 26.0, ur.end.y - 20.0), "UNARMED", 22, HS.dim_color(), 0.14, &"bold")
		return
	_draw_slots(sz)
	var pr := Rect2(0, PANEL_Y, sz.x, sz.y - PANEL_Y)
	var cuts := [18.0, 0.0, 0.0, 0.0]
	HS.draw_panel(self, pr, cuts)
	var tier: int = int(_w.get("tier", 0))
	var tc := HS.tier_color(tier)
	# rarity stripe: top edge + right edge glow
	draw_colored_polygon(PackedVector2Array([Vector2(18, PANEL_Y), Vector2(sz.x, PANEL_Y), Vector2(sz.x, PANEL_Y + 3), Vector2(15, PANEL_Y + 3)]), tc)
	draw_rect(Rect2(sz.x - 5, PANEL_Y, 5, pr.size.y), Color(tc.r, tc.g, tc.b, 0.9))
	# subtle tier gradient wash on the right
	var wash := PackedColorArray([Color(tc.r, tc.g, tc.b, 0.0), Color(tc.r, tc.g, tc.b, 0.10), Color(tc.r, tc.g, tc.b, 0.10), Color(tc.r, tc.g, tc.b, 0.0)])
	draw_polygon(PackedVector2Array([Vector2(sz.x * 0.45, PANEL_Y + 3), Vector2(sz.x - 5, PANEL_Y + 3), Vector2(sz.x - 5, sz.y), Vector2(sz.x * 0.45, sz.y)]), wash)
	var melee := _is_melee()
	var reloading := bool(_w.get("reloading", false))
	var am := _ammo()
	var mode: String = am.mode
	var mag: int = int(am.mag)
	var ms: int = maxi(1, int(am.ms))
	var reserve: int = int(am.reserve)
	var pulse := 0.5 + 0.5 * sin(_t * 8.0)
	var amber := HS.sem(&"warn")
	var red := HS.sem(&"enemy")
	# ---------------- left: name, chips, status
	var nm := String(_w.get("name", "WEAPON"))
	var name_size := 22
	while name_size > 16 and HS.label_width(nm, name_size, 0.1, &"bold") > 262.0:
		name_size -= 1
	HS.draw_label(self, Vector2(PAD + 4, PANEL_Y + 33), nm, name_size, HS.text_color(), 0.1, &"bold")
	var cx := PAD + 4
	cx += _chip(Vector2(cx, PANEL_Y + 42), HS.tier_name(tier), tc, Color(0.04, 0.05, 0.06), 18) + 8.0
	var fm := String(_w.get("fire_mode", ""))
	if melee:
		fm = "MELEE"
	if fm != "":
		cx += _chip(Vector2(cx, PANEL_Y + 42), fm, Color(1, 1, 1, 0.55), HS.text_color(), 18, true) + 8.0
	var gren: int = int(_w.get("grenades", -1))
	if gren >= 0 and cx + HS.label_width("NADE x%d" % gren, 18, 0.1) + 16.0 < 300.0:
		_chip(Vector2(cx, PANEL_Y + 42), "NADE x%d" % gren, HS.C_ACCENT if gren > 0 else Color(1, 1, 1, 0.3), HS.C_ACCENT if gren > 0 else HS.dim_color(), 18, true)
	var sy := sz.y - 22.0
	if _charge > 0.001:
		var ac := HS.C_ACCENT_HOT
		var full := _charge >= 0.999
		# heavy CHARGE: gold, segmented, labelled (reload is a plain white solid bar)
		var clab := "CHARGE  MAX" if full else "CHARGE  %d%%" % int(_charge * 100.0)
		HS.draw_label(self, Vector2(PAD + 4, sy - 12), clab, 18, ac if not full else ac.lerp(Color.WHITE, pulse * 0.5), 0.14, &"bold")
		var segs := 6
		var sgw := (230.0 - 4.0 * (segs - 1)) / segs
		for si in segs:
			var srr := Rect2(PAD + 4.0 + si * (sgw + 4.0), sy - 3, sgw, 10)
			var fillk := clampf(_charge * segs - si, 0.0, 1.0)
			draw_colored_polygon(HS.slant_rect(srr, 4.0), Color(0, 0, 0, 0.5))
			if fillk > 0.0:
				draw_colored_polygon(HS.slant_rect(Rect2(srr.position, Vector2(maxf(1.0, sgw * fillk), 10)), 4.0), ac)
	elif reloading:
		var rp: float = clampf(float(_w.get("reload_progress", 0.0)), 0.0, 1.0)
		HS.draw_label(self, Vector2(PAD + 4, sy - 12), "RELOADING", 18, HS.text_color(), 0.14, &"bold")
		var bx := PAD + 4.0
		var bw := 230.0
		draw_colored_polygon(HS.slant_rect(Rect2(bx, sy - 2, bw, 8), 4.0), Color(0, 0, 0, 0.5))
		draw_colored_polygon(HS.slant_rect(Rect2(bx, sy - 2, maxf(1.0, bw * rp), 8), 4.0), HS.text_color())
	elif not melee and mag == 0 and mode != "charges":
		var kc := Color(red.r, red.g, red.b, 0.65 + 0.35 * pulse)
		if mode == "energy":
			HS.draw_label(self, Vector2(PAD + 4, sy), "OVERHEATED", 18, kc, 0.14, &"bold")
		else:
			var kr := HS.draw_keycap(self, Vector2(PAD + 20, sy - 6), "R", 18, kc)
			HS.draw_label(self, Vector2(kr.end.x + 10, sy), "RELOAD", 18, kc, 0.16, &"bold")
	elif not melee and mode == "mag" and float(mag) <= ms * 0.25:
		var kc2 := Color(amber.r, amber.g, amber.b, 0.55 + 0.45 * pulse)
		var kr2 := HS.draw_keycap(self, Vector2(PAD + 20, sy - 6), "R", 18, kc2)
		HS.draw_label(self, Vector2(kr2.end.x + 10, sy), "LOW — RELOAD", 18, kc2, 0.12, &"bold")
	else:
		# big faint silhouette of the active slot
		var kind := "primary"
		for sl in _slots_arr():
			if sl is Dictionary and bool(sl.get("active", false)):
				kind = String(sl.get("slot", "primary"))
		if bool(_w.get("heavy", false)):
			kind = "heavy"
		silhouette(self, kind, Rect2(PAD + 4, sy - 30, 150, 40), Color(1, 1, 1, 0.16))
	# ---------------- right: numbers
	var right := sz.x - 26.0
	var base_y := sz.y - 34.0
	if melee:
		_draw_infinity(Vector2(right - 70, base_y - 30), 56.0, HS.text_color(), 9.0)
		return
	var mc := HS.text_color()
	if mag == 0:
		mc = red.lerp(Color.WHITE, 0.15 * pulse)
	elif float(mag) <= ms * 0.25:
		mc = amber
	if reloading:
		mc = Color(mc.r, mc.g, mc.b, 0.45)
	var big_right := right
	if mode == "energy":
		var pw := HS.text_width("%", 40, &"bold")
		HS.draw_text(self, Vector2(right - pw, base_y), "%", 40, HS.dim_color(), &"bold")
		big_right = right - pw - 8.0
	elif am.has_reserve:
		var res_txt := str(reserve)
		var rw := _tab_text(Vector2(right, base_y), res_txt, 36, HS.dim_color() if reserve > 0 else Color(red.r, red.g, red.b, 0.85), 4, &"semibold")
		var slash_x := right - rw - 8.0
		HS.draw_text(self, Vector2(slash_x - 16.0, base_y), "/", 36, Color(1, 1, 1, 0.35), &"semibold")
		big_right = slash_x - 24.0
	var kick := _kick / 0.09
	var mag_size_px := 86 + int(round(6.0 * kick))
	var mw := _tab_text(Vector2(big_right, base_y + 2.0), str(mag), mag_size_px, mc, 8)
	if _swap_t > 0.0:
		var a := _swap_t / 0.22
		_tab_text(Vector2(big_right, base_y + 2.0), str(mag), mag_size_px, Color(tc.r, tc.g, tc.b, 0.6 * a), 0)
	# ---------------- bullet ticks / mag bar
	var tick_l := big_right - maxf(mw, 120.0)
	tick_l = minf(tick_l, right - 240.0)
	var tick_r := right
	var ty := base_y + 12.0
	var frac := float(mag) / float(ms)
	if ms <= 60:
		var gap := 2.0
		var tw := (tick_r - tick_l - gap * (ms - 1)) / ms
		for i in ms:
			var x := tick_l + i * (tw + gap)
			var on := i < mag
			var c := mc if on else Color(1, 1, 1, 0.12)
			if reloading:
				var rp2: float = clampf(float(_w.get("reload_progress", 0.0)), 0.0, 1.0)
				c = Color(1, 1, 1, 0.55) if float(i) < rp2 * ms else Color(1, 1, 1, 0.12)
			draw_rect(Rect2(x, ty, maxf(1.0, tw), 8.0), c)
	else:
		draw_rect(Rect2(tick_l, ty, tick_r - tick_l, 6.0), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(tick_l, ty, (tick_r - tick_l) * frac, 6.0), mc)

func _draw_slots(sz: Vector2, holstered: bool = false) -> void:
	var by_slot := {}
	for sl in _slots_arr():
		if sl is Dictionary:
			by_slot[String(sl.get("slot", ""))] = sl
	var gap := 8.0
	var w_act := 156.0
	var w_in := (sz.x - w_act - gap * 3.0) / 3.0
	if holstered:
		w_in = (sz.x - gap * 3.0) / 4.0  # no active tile -> four equal tiles span the full width
	var x := 0.0
	var bottom := PANEL_Y - 8.0
	for i in 4:
		var key: String = SLOT_ORDER[i]
		var sl: Dictionary = by_slot.get(key, {})
		var active := bool(sl.get("active", false)) and not holstered
		var tw := w_act if active else w_in
		var th := 54.0 if active else 44.0
		var r := Rect2(x, bottom - th, tw, th)
		x += tw + gap
		var tier: int = int(sl.get("tier", 0))
		var tc := HS.tier_color(tier)
		var cuts := [0.0, 10.0, 0.0, 0.0]
		if sl.is_empty():
			var p := HS.chamfer_poly(r, cuts)
			draw_colored_polygon(p, Color(0, 0, 0, 0.22))
			var e := p.duplicate(); e.append(p[0])
			draw_polyline(e, Color(1, 1, 1, 0.1), 1.0, true)
			HS.draw_text(self, Vector2(r.position.x + 8, r.position.y + 20), String(sl.get("key", SLOT_KEYS[i])), 18, Color(1, 1, 1, 0.7), &"bold")
			HS.draw_label(self, Vector2(r.get_center().x - 10, r.end.y - 14), "—", 16, Color(1, 1, 1, 0.25))
			continue
		var fill := Color(0.06, 0.07, 0.09, 0.82) if active else HS.panel_color()
		HS.draw_panel(self, r, cuts, Color(0, 0, 0, 0), fill)
		if active:
			var e2 := HS.chamfer_poly(r, cuts); e2.append(e2[0])
			var atc := HS.tier_color(int(_w.get("tier", tier))) if not _w.is_empty() else tc
			draw_polyline(e2, Color(atc.r, atc.g, atc.b, 0.95), 2.0, true)
		# tier underline
		draw_rect(Rect2(r.position.x, r.end.y - 4.0, r.size.x, 4.0), Color(tc.r, tc.g, tc.b, 1.0 if active else 0.75))
		# keycap
		var kc := HS.text_color() if active else Color(1, 1, 1, 0.8)
		HS.draw_keycap(self, Vector2(r.position.x + 18, r.position.y + 17), String(sl.get("key", SLOT_KEYS[i])), 18, kc)
		# silhouette
		var sil_h := th - 16.0
		var sil_w := minf(tw - 50.0, sil_h * 2.6)
		var sil := Rect2(r.position.x + 38.0 + (tw - 42.0 - sil_w) * 0.5, r.position.y + 5.0, sil_w, sil_h)
		var scol := HS.text_color() if active else Color(1, 1, 1, 0.5)
		silhouette(self, key, Rect2(sil.position + Vector2(1.5, 2), sil.size), Color(0, 0, 0, 0.45))
		silhouette(self, key, sil, scol)
