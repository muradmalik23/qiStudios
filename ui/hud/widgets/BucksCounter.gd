extends "res://ui/hud/widgets/HudWidget.gd"
## BucksCounter — Boiler Bucks wallet (top-right, 320x64 @1440p). Original art.
## Gold gear-coin glyph with "BB", tabular count with thousands separators, count-up tween,
## and "+45 BB" gain popups (with reason) that drift down/left and fade over ~1.4 s, stacking.

const POP_LIFE := 1.4
const POP_STEP := 32.0       # vertical spacing of stacked popups under the counter
const POP_MAX := 3

var _bucks := -1
var _from := 0.0
var _to := 0.0
var _tt := 1.0            # 0..1 tween progress
var _disp := 0.0
var _glow := 0.0
var _pops: Array = []     # {amount, reason, t, slot}
var _pending: Array = []  # [{amount, ttl}] gains announced via gain() not yet seen in s.bucks
var _ready_state := false

func apply_state(s: Dictionary) -> void:
	var b: int = int(s.get("bucks", 0))
	if _bucks < 0:
		_bucks = b
		_from = b; _to = b; _disp = b; _tt = 1.0
		_ready_state = true
		queue_redraw()
		return
	if b != _bucks:
		var d := b - _bucks
		if d > 0:
			# consume gains already announced through gain(); popup only for the unexplained remainder
			var left := d
			while left > 0 and not _pending.is_empty():
				var p: Dictionary = _pending[0]
				var take: int = mini(left, int(p.amount))
				p.amount = int(p.amount) - take
				left -= take
				if int(p.amount) <= 0:
					_pending.pop_front()
			if left > 0:
				_spawn(left, "")
			_glow = 0.6
		_from = _disp
		_to = b
		_tt = 0.0
		_bucks = b
		queue_redraw()

## Public: spawn a "+N BB" popup with a reason label (PveHUD.bucks_gain routes here).
func gain(amount: int, reason: String = "") -> void:
	if amount == 0:
		return
	_spawn(amount, reason)
	if amount > 0:
		_pending.append({"amount": amount, "ttl": 1.5})
	_glow = 0.6

func _spawn(amount: int, reason: String) -> void:
	# stack: take the lowest free slot among live popups
	var used := {}
	for p in _pops:
		used[int(p.slot)] = true
	if _pops.size() >= POP_MAX:
		_pops.pop_front()
		used.clear()
		for p in _pops:
			used[int(p.slot)] = true
	var slot := 0
	while used.has(slot):
		slot += 1
	_pops.append({"amount": amount, "reason": reason, "t": 0.0, "slot": slot})
	while _pops.size() > POP_MAX:
		_pops.pop_front()
	queue_redraw()

func _process(delta: float) -> void:
	super._process(delta)
	var anim := false
	if _tt < 1.0:
		_tt = minf(1.0, _tt + delta / 0.65)
		var e := 1.0 - pow(1.0 - _tt, 3.0)
		_disp = lerpf(_from, _to, e)
		anim = true
	if _glow > 0.0:
		_glow = maxf(0.0, _glow - delta)
		anim = true
	for i in range(_pops.size() - 1, -1, -1):
		_pops[i].t = float(_pops[i].t) + delta
		if float(_pops[i].t) >= POP_LIFE:
			_pops.remove_at(i)
		anim = true
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i].ttl = float(_pending[i].ttl) - delta
		if float(_pending[i].ttl) <= 0.0:
			_pending.remove_at(i)
	if anim:
		queue_redraw()

static func fmt_thousands(v: int) -> String:
	var neg := v < 0
	var s := str(absi(v))
	var out := ""
	var n := s.length()
	for i in n:
		out += s[i]
		var rem := n - 1 - i
		if rem > 0 and rem % 3 == 0:
			out += ","
	return ("-" if neg else "") + out

func _tab_text(pos_right: Vector2, text: String, fsize: int, color: Color, outline: int = 5) -> float:
	var f := HS.font(&"bold")
	var adv := f.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var w := 0.0
	for i in text.length():
		var ch := text[i]
		w += adv if ch.is_valid_int() else f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var x := pos_right.x - w
	# PERF: outlines first, then fills (keeps the canvas batch intact; see HudStyle.draw_label)
	var xs := PackedFloat32Array()
	xs.resize(text.length())
	for i in text.length():
		var ch := text[i]
		var cw := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var a := adv if ch.is_valid_int() else cw
		xs[i] = x + (a - cw) * 0.5
		if outline > 0:
			draw_string_outline(f, Vector2(xs[i], pos_right.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, outline, Color(0, 0, 0, 0.6 * color.a))
		x += a
	for i in text.length():
		draw_string(f, Vector2(xs[i], pos_right.y), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, color)
	return w

func _gear(c: Vector2, r: float, col: Color) -> void:
	var teeth := 10
	var pts := PackedVector2Array()
	for i in teeth * 4:
		var a := TAU * float(i) / float(teeth * 4) - PI * 0.5
		var rr := r if (i % 4 == 1 or i % 4 == 2) else r * 0.8
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, col)
	var e := pts.duplicate(); e.append(pts[0])
	draw_polyline(e, Color(0, 0, 0, 0.45), 1.5, true)
	draw_circle(c, r * 0.66, col.darkened(0.28))
	draw_arc(c, r * 0.66, 0.0, TAU, 32, col.lightened(0.25), 1.5, true)

func _draw() -> void:
	if not _ready_state:
		return
	var sz := design_size
	var gold := HS.C_ACCENT
	var hot := HS.C_ACCENT_HOT
	var txt := fmt_thousands(int(round(_disp)))
	var num_size := 40
	var f := HS.font(&"bold")
	var adv := f.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, num_size).x
	var num_w := 0.0
	for i in txt.length():
		num_w += adv if txt[i].is_valid_int() else f.get_string_size(txt[i], HORIZONTAL_ALIGNMENT_LEFT, -1, num_size).x
	var panel_w := clampf(num_w + 22.0 + 52.0 + 30.0, 170.0, sz.x)
	var r := Rect2(sz.x - panel_w, 4.0, panel_w, sz.y - 8.0)
	var g := _glow / 0.6
	HS.draw_panel(self, r, [16.0, 0.0, 0.0, 0.0])
	draw_rect(Rect2(r.end.x - 4.0, r.position.y, 4.0, r.size.y), gold)
	if g > 0.0:
		draw_colored_polygon(HS.chamfer_poly(r, [16.0, 0.0, 0.0, 0.0]), Color(hot.r, hot.g, hot.b, 0.18 * g))
	# coin
	var cc := Vector2(r.position.x + 38.0, r.get_center().y)
	_gear(cc, 24.0 + 2.0 * g, gold.lerp(hot, g))
	HS.draw_text(self, Vector2(cc.x - 20, cc.y + 7), "BB", 18, Color(1, 0.97, 0.88), &"bold", HORIZONTAL_ALIGNMENT_CENTER, 40, 3)
	# number
	var nc := HS.text_color().lerp(hot, g * 0.8)
	_tab_text(Vector2(r.end.x - 18.0, r.get_center().y + 14.0), txt, num_size, nc, 6)
	# popups — right-aligned under the counter ("REASON  +120 BB" on a dark pill with the gold edge
	# continuing the panel's strip); they rise slightly toward the counter and fade.
	for p in _pops:
		var k: float = float(p.t) / POP_LIFE
		var a := 1.0 - smoothstep(0.6, 1.0, k)
		var pin := smoothstep(0.0, 0.1, k)
		var rise := -10.0 * (1.0 - pow(1.0 - k, 2.0))
		var base := Vector2(r.end.x - 14.0, r.end.y + 30.0 + float(p.slot) * POP_STEP + rise)
		var amt: int = int(p.amount)
		var t := ("+" if amt > 0 else "") + fmt_thousands(amt) + " BB"
		var col := hot if amt > 0 else HS.sem(&"enemy")
		var sc := 1.0 + 0.2 * (1.0 - pin)
		var fs := int(round(24.0 * sc))
		var tw := HS.text_width(t, fs, &"bold")
		var reason := String(p.reason).to_upper()
		var lw := 0.0
		if reason != "":
			lw = HS.label_width(reason, 18, 0.08) + 10.0
		var al := a * pin
		var pill_l := base.x - tw - lw - 14.0
		var pill := PackedVector2Array([
			Vector2(pill_l + 8.0, base.y - 22.0), Vector2(r.end.x, base.y - 22.0),
			Vector2(r.end.x, base.y + 6.0), Vector2(pill_l, base.y + 6.0)])
		draw_colored_polygon(pill, Color(0.04, 0.05, 0.07, 0.66 * al))
		draw_rect(Rect2(r.end.x - 4.0, base.y - 22.0, 4.0, 28.0), Color(col.r, col.g, col.b, 0.95 * al))
		HS.draw_text(self, Vector2(base.x - tw, base.y), t, fs, Color(col.r, col.g, col.b, al), &"bold", HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		if reason != "":
			HS.draw_label(self, Vector2(base.x - tw - lw, base.y - 3.0), reason, 18, Color(1, 1, 1, 0.85 * al), 0.08)
