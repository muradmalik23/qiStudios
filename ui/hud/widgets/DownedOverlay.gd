extends "res://ui/hud/widgets/HudWidget.gd"
## Downed / revive overlay (fullscreen).
##  life == 1: "YOU'RE DOWN" header with witty sub-copy (rotates each time you go down), a big bleed-out ring
##            just below the crosshair (seconds left; turns red and pulses under 10 s), an inner teal ring plus
##            "<NAME> IS REVIVING YOU" while revive_progress > 0, and the self-revive hint while self_revives > 0.
##  life == 0 with revive_target {name, progress}: a teal progress ring around the crosshair plus "REVIVING <NAME>".

const QUIPS := [
	"Office hours are now. Crawl to a teammate.",
	"Academic probation. A teammate can sign your form.",
	"This was not on the syllabus. Crawl to cover.",
	"Late withdrawal pending. Find a friend, fast.",
	"The curve will not save you. A revive might.",
	"Pete believes in you. Mostly.",
	"Your GPA is bleeding out. So are you.",
	"Group project time: you're the one who needs carrying.",
]
const RING_Y := 180.0       # bleed ring center offset below screen center (1440p canvas px)
const RING_R := 96.0      # primary downed indicator (Vitals card only shows a thin DOWNED bar)

var _life := 0
var _a := 0.0               # downed overlay fade
var _quip := 0
var _haze: GradientTexture2D = null
var _downs := -1
var _bleed := 0.0
var _bleed_max := 35.0
var _rev := 0.0
var _rev_shown := 0.0
var _reviver := ""
var _self_revives := 0
var _rt_name := ""
var _rt_prog := 0.0
var _rt_a := 0.0

func apply_state(s: Dictionary) -> void:
	var life := int(s.get("life", 0))
	if life == 1 and _life != 1:
		_downs += 1
		_quip = (_downs + int(Time.get_unix_time_from_system()) % QUIPS.size()) % QUIPS.size() if _downs == 0 else (_quip + 1) % QUIPS.size()
		_rev_shown = 0.0
	_life = life
	_bleed = float(s.get("bleed_left", 0.0))
	_bleed_max = maxf(1.0, float(s.get("bleed_max", 35.0)))
	_rev = clampf(float(s.get("revive_progress", 0.0)), 0.0, 1.0)
	_reviver = String(s.get("reviver_name", ""))
	_self_revives = int(s.get("self_revives", 0))
	var rt = s.get("revive_target", null)
	if rt is Dictionary and not rt.is_empty() and life == 0:
		_rt_name = String(rt.get("name", "TEAMMATE"))
		_rt_prog = clampf(float(rt.get("progress", 0.0)), 0.0, 1.0)
	else:
		_rt_prog = -1.0

func _process(delta: float) -> void:
	super(delta)
	var na := move_toward(_a, 1.0 if _life == 1 else 0.0, delta / 0.2)
	var want_rt := 1.0 if _rt_prog >= 0.0 else 0.0
	var nrt := move_toward(_rt_a, want_rt, delta / 0.12)
	_rev_shown = lerpf(_rev_shown, _rev, clampf(delta * 14.0, 0.0, 1.0))
	if na != _a or nrt != _rt_a or _a > 0.0 or _rt_a > 0.0:
		_a = na
		_rt_a = nrt
		queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	if _rt_a > 0.0 and _a <= 0.0:
		_draw_reviving_other(c)
	if _a <= 0.0:
		return
	var A := _a
	var downed := HS.sem(&"downed")
	var red := HS.sem(&"damage")
	var ally := HS.sem(&"ally")
	var white := HS.text_color()
	# ---------------- header
	var hy := size.y * 0.24 - (1.0 - A) * 20.0
	var title := "YOU'RE DOWN"
	var tfs := 84
	var tw := HS.label_width(title, tfs, 0.06, &"bold")
	# flanking slashes
	for sgn in [-1.0, 1.0]:
		var x0: float = c.x + sgn * (tw * 0.5 + 34.0)
		var bar := HS.slant_rect(Rect2(x0 - (0.0 if sgn > 0 else 90.0), hy - 46.0, 90.0, 10.0), -8.0 * sgn)
		draw_colored_polygon(bar, Color(downed.r, downed.g, downed.b, 0.9 * A))
		var bar2 := HS.slant_rect(Rect2(x0 - (0.0 if sgn > 0 else 54.0) + sgn * 18.0, hy - 28.0, 54.0, 5.0), -5.0 * sgn)
		draw_colored_polygon(bar2, Color(downed.r, downed.g, downed.b, 0.55 * A))
	# dark haze plate behind the header: one soft procedural radial blob (no hard edges) + 8-way shadow outline
	if _haze == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
		_haze = GradientTexture2D.new()
		_haze.gradient = g
		_haze.width = 128
		_haze.height = 64
		_haze.fill = GradientTexture2D.FILL_RADIAL
		_haze.fill_from = Vector2(0.5, 0.5)
		_haze.fill_to = Vector2(1.0, 0.5)
	var hz := Rect2(c.x - tw * 0.5 - 260.0, hy - 150.0, tw + 520.0, 250.0)
	draw_texture_rect(_haze, hz, false, Color(0.03, 0.01, 0.015, 0.62 * A))
	var tcol := Color(white.r, white.g, white.b, A)
	for o in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 3), Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
		HS.draw_label(self, Vector2(c.x - tw * 0.5, hy) + o, title, tfs, Color(0, 0, 0, 0.45 * A), 0.06, &"bold")
	HS.draw_label(self, Vector2(c.x - tw * 0.5, hy), title, tfs, tcol, 0.06, &"bold")
	var quip: String = QUIPS[_quip]
	# backing chip: a dark slanted band with soft feathered ends so the quip reads on bright fog/sky
	var qw := HS.text_width(quip, 30, &"medium") + 64.0
	var qr := Rect2(c.x - qw * 0.5, hy + 52.0 - 31.0, qw, 44.0)
	draw_colored_polygon(HS.slant_rect(qr, -10.0), Color(0.03, 0.01, 0.015, 0.62 * A))
	for i in 3:
		var fr := qr.grow_individual(6.0 * (i + 1), 0.0, 6.0 * (i + 1), 0.0)
		draw_colored_polygon(HS.slant_rect(fr, -10.0), Color(0.03, 0.01, 0.015, 0.1 * A))
	draw_rect(Rect2(qr.position.x + 8.0, qr.end.y - 2.0, qw - 16.0, 2.0), Color(downed.r, downed.g, downed.b, 0.5 * A))
	HS.draw_text(self, Vector2(c.x - 800.0, hy + 52.0), quip, 30, Color(1, 1, 1, 0.92 * A), &"medium", HORIZONTAL_ALIGNMENT_CENTER, 1600.0, 6)
	# ---------------- bleed-out ring
	var rc := c + Vector2(0, RING_Y)
	var frac := clampf(_bleed / _bleed_max, 0.0, 1.0)
	var urgent := _bleed < 10.0
	var pulse := 0.0
	if urgent and not _reduce():
		pulse = 0.5 + 0.5 * sin(_t * TAU * 1.6)
	var rr := RING_R * (1.0 + 0.04 * pulse)
	var ring_col := red if urgent else downed
	# backing disc
	draw_circle(rc, rr + 20.0, Color(0.02, 0.025, 0.035, 0.55 * A), true, -1.0, true)
	draw_arc(rc, rr + 20.0, 0.0, TAU, 72, Color(1, 1, 1, 0.12 * A), 1.5, true)
	if urgent:
		draw_arc(rc, rr + 20.0 + 6.0 * pulse, 0.0, TAU, 72, Color(red.r, red.g, red.b, 0.35 * (1.0 - pulse) * A), 3.0, true)
	HS.draw_ring(self, rc, rr, frac, 14.0, Color(ring_col.r, ring_col.g, ring_col.b, A), Color(0, 0, 0, 0.5 * A))
	# tick marks every 5 s
	var ticks := int(_bleed_max / 5.0)
	for i in ticks:
		var ang := -PI * 0.5 + TAU * float(i) / float(maxi(1, ticks))
		var d := Vector2(cos(ang), sin(ang))
		draw_line(rc + d * (rr - 7.0), rc + d * (rr + 7.0), Color(0, 0, 0, 0.6 * A), 2.0, true)
	# revive inner ring
	if _rev > 0.001:
		HS.draw_ring(self, rc, rr - 22.0, _rev_shown, 8.0, Color(ally.r, ally.g, ally.b, A), Color(ally.r, ally.g, ally.b, 0.15 * A))
	# seconds readout
	var secs := str(int(ceil(maxf(0.0, _bleed))))
	var nfs := 76
	var ncol := red if urgent else white
	HS.draw_text(self, Vector2(rc.x - 80.0, rc.y + 20.0), secs, nfs, Color(ncol.r, ncol.g, ncol.b, A), &"bold", HORIZONTAL_ALIGNMENT_CENTER, 160.0, 5)
	var sl := "SEC"
	var slw := HS.label_width(sl, 18, 0.2)
	HS.draw_label(self, Vector2(rc.x - slw * 0.5 + 2.0, rc.y + 54.0), sl, 18, Color(1, 1, 1, 0.6 * A), 0.2)
	var bl := "BLEEDING OUT" if not urgent else "BLEEDING OUT — GET UP"
	var blw := HS.label_width(bl, 20, 0.16, &"bold")
	HS.draw_label(self, Vector2(rc.x - blw * 0.5, rc.y + RING_R + 56.0), bl, 20, Color(1, 1, 1, 0.92 * A), 0.16, &"bold")
	# ---------------- status lines under the ring
	var y := rc.y + RING_R + 118.0
	if _rev > 0.001:
		var who := (_reviver if _reviver != "" else "A TEAMMATE").to_upper()
		var line := "%s IS REVIVING YOU" % who
		var lw := HS.label_width(line, 26, 0.08, &"bold")
		var pct := "%d%%" % int(round(_rev_shown * 100.0))
		var pw := HS.text_width(pct, 24, &"bold")
		var total := lw + 16.0 + pw
		var x := c.x - total * 0.5
		_chip(Rect2(x - 22.0, y - 32.0, total + 44.0, 46.0), ally, A)
		HS.draw_label(self, Vector2(x, y), line, 26, Color(ally.r, ally.g, ally.b, A), 0.08, &"bold")
		HS.draw_text(self, Vector2(x + lw + 16.0, y), pct, 24, Color(1, 1, 1, A), &"bold", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 6)
		y += 62.0
	else:
		var hint := "CRAWL TO COVER — TEAMMATES SEE YOUR MARKER"
		var hw := HS.label_width(hint, 20, 0.1)
		HS.draw_label(self, Vector2(c.x - hw * 0.5, y), hint, 20, Color(1, 1, 1, 0.65 * A), 0.1)
		y += 52.0
	if _self_revives > 0:
		_draw_self_revive(Vector2(c.x, y), A)

func _chip(r: Rect2, accent: Color, A: float) -> void:
	HS.draw_panel(self, r, [0.0, 10.0, 0.0, 10.0], Color(accent.r, accent.g, accent.b, A), Color(0.02, 0.03, 0.04, 0.62 * A))

func _draw_self_revive(at: Vector2, A: float) -> void:
	var act: StringName = &"revive" if InputMap.has_action(&"revive") else &"interact"
	var key := HS.key_label_for_action(act, "E")
	var gold := HS.C_ACCENT_HOT
	var fs := 22
	var a_txt := "HOLD"
	var b_txt := "TO USE A DINING DOLLAR"
	var c_txt := "(%d LEFT)" % _self_revives
	var kw := maxf(HS.text_width(key, fs, &"bold") + 14.0, fs + 12.0)
	var wa := HS.label_width(a_txt, fs, 0.1)
	var wb := HS.label_width(b_txt, fs, 0.1)
	var wc := HS.label_width(c_txt, fs, 0.1, &"bold")
	var gap := 12.0
	var total := wa + gap + kw + gap + wb + gap + wc
	var x := at.x - total * 0.5
	_chip(Rect2(x - 22.0, at.y - 30.0, total + 44.0, 44.0), gold, A)
	var col := Color(1, 1, 1, 0.9 * A)
	HS.draw_label(self, Vector2(x, at.y), a_txt, fs, col, 0.1)
	x += wa + gap
	HS.draw_keycap(self, Vector2(x + kw * 0.5, at.y - fs * 0.36), key, fs, Color(1, 1, 1, A))
	x += kw + gap
	HS.draw_label(self, Vector2(x, at.y), b_txt, fs, col, 0.1)
	x += wb + gap
	HS.draw_label(self, Vector2(x, at.y), c_txt, fs, Color(gold.r, gold.g, gold.b, A), 0.1, &"bold")

func _draw_reviving_other(c: Vector2) -> void:
	var A := _rt_a
	var ally := HS.sem(&"ally")
	var r := 46.0
	draw_arc(c, r, 0.0, TAU, 64, Color(0, 0, 0, 0.45 * A), 9.0, true)
	HS.draw_ring(self, c, r, maxf(0.0, _rt_prog), 6.0, Color(ally.r, ally.g, ally.b, A), Color(1, 1, 1, 0.12 * A))
	# leading-edge glint
	if _rt_prog > 0.0:
		var ang := -PI * 0.5 + TAU * _rt_prog
		draw_circle(c + Vector2(cos(ang), sin(ang)) * r, 5.0, Color(1, 1, 1, 0.9 * A), true, -1.0, true)
	var label := "REVIVING %s" % _rt_name.to_upper()
	var lw := HS.label_width(label, 22, 0.12, &"bold")
	var pct := "%d%%" % int(round(maxf(0.0, _rt_prog) * 100.0))
	var pw := HS.text_width(pct, 24, &"bold")
	# dark plates so the text reads on any background
	_chip(Rect2(c.x - lw * 0.5 - 18.0, c.y - r - 52.0, lw + 36.0, 40.0), ally, A)
	HS.draw_label(self, Vector2(c.x - lw * 0.5, c.y - r - 24.0), label, 22, Color(ally.r, ally.g, ally.b, A), 0.12, &"bold")
	HS.draw_panel(self, Rect2(c.x + r + 8.0, c.y - 18.0, pw + 20.0, 36.0), [0.0, 6.0, 0.0, 6.0], Color(0, 0, 0, 0), Color(0.02, 0.03, 0.04, 0.62 * A))
	HS.draw_text(self, Vector2(c.x + r + 18.0, c.y + 9.0), pct, 24, Color(1, 1, 1, A), &"bold", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 6)

func _reduce() -> bool:
	if hud == null:
		return false
	var st = hud.get("settings")
	return st is Dictionary and bool(st.get("reduce_shake", false))
