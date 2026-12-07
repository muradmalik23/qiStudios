extends "res://ui/hud/widgets/HudWidget.gd"
## AnnouncerBanner (fullscreen) — two jobs:
##  announce(text, speaker="", duration=3.5): cinematic banner ~22% from the top. Wide-tracked bold caps on a
##    chamfered, gold-edged strip; swipe-in reveal (strip unfolds from center + gold slash sweep), fade out.
##    Queued; a waiting queue shortens the current hold so nothing stacks up.
##  subtitle(speaker, text, duration=3.0): bottom-center captions above the ability bar (bottom ~190 px kept
##    clear at 1440p). Speaker in accent gold, line in off-white, wrapped to <=1100 px / 2 lines, size scales with
##    hud.settings.subtitle_size (base 30 px). Max 2 entries, newest at the bottom.

const B_IN := 0.38
const B_OUT := 0.45
const B_SIZE := 54
const B_TRACK := 0.2
const SUB_BASE := 30.0
const SUB_MAXW := 1100.0
const SUB_BOTTOM := 190.0
const SUB_BOTTOM_SPECTATE := 330.0  # clear the SpectateOverlay respawn box (h-296..h-196)
var _spectating := false
const SUB_IN := 0.12
const SUB_OUT := 0.3
const MAX_SUBS := 2
const SUB_PER_CHAR := 0.06
const SUB_MIN := 3.0
const SUB_MAX := 7.0

var _queue: Array = []        # {text, speaker, dur}
var _cur: Dictionary = {}     # + age
var _subs: Array = []         # {speaker, text, dur, age, y, lay_size, lines, indent, width}
var _top_min := 0.0
var _was_active := false

func announce(text: String, speaker: String = "", duration: float = 3.5) -> void:
	var t := text.strip_edges()
	if t == "":
		return
	if not _cur.is_empty() and String(_cur.text) == t.to_upper():
		_cur.age = minf(float(_cur.age), B_IN)
		return
	for q in _queue:
		if String(q.text) == t.to_upper():
			return
	_queue.append({"text": t.to_upper(), "speaker": speaker.strip_edges().to_upper(), "dur": maxf(1.2, duration)})
	while _queue.size() > 4:
		_queue.pop_front()
	queue_redraw()

func subtitle(speaker: String, text: String, duration: float = 3.0) -> void:
	var t := text.strip_edges()
	if t == "":
		return
	# Lifetime follows reading time (~0.06 s/char, 3..7 s) so a long CityBus line can't loiter into the boss fight.
	var life := clampf(maxf(duration, t.length() * SUB_PER_CHAR), SUB_MIN, SUB_MAX)
	for sb in _subs:
		if String(sb.text) == t and String(sb.speaker) == speaker.strip_edges().to_upper():
			# Repeat of a line already on screen: leave it be. (It used to reset + extend, so a looping bark lived forever.)
			return
	_subs.append({"speaker": speaker.strip_edges().to_upper(), "text": t, "dur": life, "age": 0.0,
		"y": -1.0, "lay_size": -1})
	while _subs.size() > MAX_SUBS:
		_subs.pop_front()
	queue_redraw()

func apply_state(s: Dictionary) -> void:
	var cap = s.get("sector_capture", {})
	var boss = s.get("boss", {})
	var tm := 0.0
	if cap is Dictionary and bool(cap.get("active", false)):
		tm = 340.0
	elif boss is Dictionary and bool(boss.get("active", false)):
		tm = 216.0
	var spec = s.get("spectate", {})
	_spectating = spec is Dictionary and bool(spec.get("active", false))
	if _spectating:
		tm = maxf(tm, 300.0)  # clear the SpectateOverlay header (target name + tag)
	_top_min = tm
	# speaker name -> player color, so subtitles from squadmates read in their color
	_name_colors.clear()
	var me := String(s.get("name", "")).strip_edges().to_upper()
	if me != "":
		_name_colors[me] = HS.player_color(int(s.get("color", 0)))
	var sq = s.get("squad", [])
	if sq is Array:
		for m in sq:
			if m is Dictionary:
				var nm := String(m.get("name", "")).strip_edges().to_upper()
				if nm != "":
					_name_colors[nm] = HS.player_color(int(m.get("color", 0)))

var _name_colors: Dictionary = {}

func _speaker_color(sp: String) -> Color:
	if _name_colors.has(sp):
		return _name_colors[sp]
	return HS.C_ACCENT_HOT if HS.high_contrast else HS.C_ACCENT

func _sub_scale() -> float:
	if hud != null:
		var st = hud.get("settings")
		if st is Dictionary:
			return clampf(float(st.get("subtitle_size", 1.0)), 0.6, 2.0)
	return 1.0

func _process(delta: float) -> void:
	super(delta)
	var active := false
	if _cur.is_empty() and not _queue.is_empty():
		_cur = _queue.pop_front()
		_cur.age = 0.0
	if not _cur.is_empty():
		_cur.age = float(_cur.age) + delta
		if not _queue.is_empty() and float(_cur.dur) > 1.8:
			_cur.dur = maxf(1.8, minf(float(_cur.dur), float(_cur.age) - B_IN))
		if float(_cur.age) >= B_IN + float(_cur.dur) + B_OUT:
			_cur = {}
		active = true
	if not _subs.is_empty():
		var keep: Array = []
		for sb in _subs:
			sb.age = float(sb.age) + delta
			if float(sb.age) < float(sb.dur) + SUB_OUT:
				keep.append(sb)
		_subs = keep
		active = true
	if active or _was_active:
		queue_redraw()
	_was_active = active

func _draw() -> void:
	if not _cur.is_empty():
		_draw_banner(_cur)
	if not _subs.is_empty():
		_draw_subs()

# ------------------------------------------------------------------ banner
func _fade(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)

func _baseline(cy: float, sz: int, weight: StringName = &"bold") -> float:
	var f := HS.font(weight)
	return cy + (f.get_ascent(sz) - f.get_descent(sz)) * 0.5

## Horizontal band: transparent at both ends, `col` in the middle (soft cinematic haze behind the strip).
func _hband(cx: float, y0: float, y1: float, half_w: float, col: Color) -> void:
	var clear := Color(col.r, col.g, col.b, 0.0)
	draw_polygon(PackedVector2Array([Vector2(cx - half_w, y0), Vector2(cx, y0), Vector2(cx, y1), Vector2(cx - half_w, y1)]),
		PackedColorArray([clear, col, col, clear]))
	draw_polygon(PackedVector2Array([Vector2(cx, y0), Vector2(cx + half_w, y0), Vector2(cx + half_w, y1), Vector2(cx, y1)]),
		PackedColorArray([col, clear, clear, col]))

## _hband plus vertical feathering above and below.
func _haze(cx: float, y0: float, y1: float, half_w: float, feather: float, col: Color) -> void:
	_hband(cx, y0, y1, half_w, col)
	var clear := Color(col.r, col.g, col.b, 0.0)
	for side in [-1.0, 1.0]:
		var sx: float = side
		var xo := cx + half_w * sx
		# top feather
		draw_polygon(PackedVector2Array([Vector2(cx, y0 - feather), Vector2(xo, y0 - feather), Vector2(xo, y0), Vector2(cx, y0)]),
			PackedColorArray([clear, clear, clear, col]))
		# bottom feather
		draw_polygon(PackedVector2Array([Vector2(cx, y1), Vector2(xo, y1), Vector2(xo, y1 + feather), Vector2(cx, y1 + feather)]),
			PackedColorArray([col, clear, clear, clear]))

func _draw_banner(b: Dictionary) -> void:
	var age: float = b.age
	var dur: float = b.dur
	var text: String = b.text
	var speaker: String = b.speaker
	var t_in := clampf(age / B_IN, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - t_in, 3.0)
	var alpha := 1.0
	var out_t := (age - B_IN - dur) / B_OUT
	if out_t > 0.0:
		alpha = clampf(1.0 - out_t, 0.0, 1.0)
	if alpha <= 0.0:
		return
	var vs := size
	var cx := vs.x * 0.5
	var strip_h := 104.0
	var cy := maxf(vs.y * 0.22, _top_min + strip_h * 0.5 + (40.0 if speaker != "" else 12.0))
	cy -= maxf(0.0, out_t) * 18.0
	var track := lerpf(0.42, B_TRACK, e)
	var sz := B_SIZE
	var tw := HS.label_width(text, sz, B_TRACK, &"bold")
	var max_w := vs.x - 240.0
	if tw + 260.0 > max_w:
		sz = int(floor(B_SIZE * (max_w - 260.0) / maxf(1.0, tw)))
		sz = maxi(30, sz)
		tw = HS.label_width(text, sz, B_TRACK, &"bold")
	var full_w := maxf(760.0, tw + 260.0)
	var sw := full_w * (0.08 + 0.92 * e)
	var x0 := cx - sw * 0.5
	var x1 := cx + sw * 0.5
	var y0 := cy - strip_h * 0.5
	var y1 := cy + strip_h * 0.5
	var ch := 30.0
	# haze (soft in both axes so it never reads as a grey slab)
	_haze(cx, y0 - 10.0, y1 + 10.0, full_w * 0.8, 46.0, Color(0, 0, 0, 0.26 * alpha * e))
	# strip (pointed ends, chamfered)
	var poly := PackedVector2Array([Vector2(x0, cy), Vector2(x0 + ch, y0), Vector2(x1 - ch, y0), Vector2(x1, cy),
		Vector2(x1 - ch, y1), Vector2(x0 + ch, y1)])
	var fill_a := 0.86 if HS.high_contrast else 0.78
	draw_colored_polygon(poly, Color(0.03, 0.035, 0.05, fill_a * alpha))
	# inner gold sheen from the center (subtle)
	_hband(cx, y0 + 2.0, y1 - 2.0, sw * 0.5, Color(HS.C_ACCENT.r, HS.C_ACCENT.g, HS.C_ACCENT.b, 0.10 * alpha))
	# gold edges: top/bottom hairlines + pointed ends
	var gold := _fade(HS.C_ACCENT, alpha)
	var hot := _fade(HS.C_ACCENT_HOT, alpha)
	var ep := poly.duplicate()
	ep.append(poly[0])
	draw_polyline(ep, gold, 2.0, true)
	# thick hot gold accents near the tips
	draw_line(Vector2(x0 + ch, y0), Vector2(x0 + ch + 90.0, y0), hot, 4.0)
	draw_line(Vector2(x1 - ch - 90.0, y1), Vector2(x1 - ch, y1), hot, 4.0)
	# outer offset rails (cinematic double-line), centered and shorter
	var rail := sw * 0.36
	draw_line(Vector2(cx - rail, y0 - 9.0), Vector2(cx + rail, y0 - 9.0), _fade(HS.C_ACCENT, 0.55 * alpha), 1.5)
	draw_line(Vector2(cx - rail, y1 + 9.0), Vector2(cx + rail, y1 + 9.0), _fade(HS.C_ACCENT, 0.55 * alpha), 1.5)
	# diamonds at the inner tips
	for sx in [x0 + ch + 18.0, x1 - ch - 18.0]:
		var dx: float = sx
		draw_colored_polygon(PackedVector2Array([Vector2(dx, cy - 9.0), Vector2(dx + 9.0, cy), Vector2(dx, cy + 9.0), Vector2(dx - 9.0, cy)]), gold)
	# swipe slash (reveal)
	var sweep_t := clampf(age / (B_IN * 1.5), 0.0, 1.0)
	if sweep_t < 1.0:
		var sx2 := lerpf(cx - full_w * 0.5, cx + full_w * 0.5, sweep_t)
		var sk := 36.0
		var slash := PackedVector2Array([Vector2(sx2 + sk, y0 - 6.0), Vector2(sx2 + sk + 22.0, y0 - 6.0), Vector2(sx2 + 22.0, y1 + 6.0), Vector2(sx2, y1 + 6.0)])
		draw_colored_polygon(slash, _fade(HS.C_ACCENT_HOT, (1.0 - sweep_t) * 0.85 * alpha))
	# text
	var ta := clampf((e - 0.35) / 0.65, 0.0, 1.0) * alpha
	if ta > 0.0:
		var tw_now := HS.label_width(text, sz, track, &"bold")
		var tx := cx - tw_now * 0.5 + sz * track * 0.5
		HS.draw_label(self, Vector2(tx, _baseline(cy, sz)), text, sz, _fade(HS.text_color(), ta), track, &"bold")
	# speaker kicker tab above the strip
	if speaker != "" and ta > 0.0:
		var ks := 20
		var kw := HS.label_width(speaker, ks, 0.3, &"bold")
		var kr := Rect2(cx - kw * 0.5 - 22.0, y0 - 36.0, kw + 44.0, 30.0)
		draw_colored_polygon(HS.chamfer_poly(kr, [8.0, 8.0, 0.0, 0.0]), _fade(HS.C_ACCENT, 0.92 * ta))
		HS.draw_label(self, Vector2(kr.position.x + 22.0 + ks * 0.15, _baseline(kr.get_center().y, ks)), speaker, ks, _fade(Color(0.05, 0.05, 0.06), ta), 0.3, &"bold")

# ------------------------------------------------------------------ subtitles
func _layout_sub(sb: Dictionary, sz: int, maxw: float) -> void:
	var sp: String = sb.speaker
	var sp_txt := (sp + ":") if sp != "" else ""
	var indent := (HS.text_width(sp_txt, sz, &"bold") + sz * 0.35) if sp != "" else 0.0
	var lines := PackedStringArray()
	var cur := ""
	for w in String(sb.text).split(" ", false):
		var lim := maxw - (indent if lines.is_empty() else 0.0)
		var trial: String = w if cur == "" else cur + " " + w
		if cur == "" or HS.text_width(trial, sz, &"semibold") <= lim:
			cur = trial
		else:
			lines.append(cur)
			cur = w
	if cur != "":
		lines.append(cur)
	if lines.size() > 2:
		var rest := " ".join(lines.slice(1))
		while rest.length() > 1 and HS.text_width(rest + "…", sz, &"semibold") > maxw:
			rest = rest.substr(0, rest.length() - 1)
		lines = PackedStringArray([lines[0], rest.strip_edges() + "…"])
	var width := 0.0
	for i in lines.size():
		width = maxf(width, HS.text_width(lines[i], sz, &"semibold") + (indent if i == 0 else 0.0))
	if lines.is_empty():
		width = indent
	sb.lines = lines
	sb.indent = indent
	sb.width = width
	sb.sp_txt = sp_txt
	sb.lay_size = sz

func _draw_subs() -> void:
	var vs := size
	var sc := _sub_scale()
	var sz := int(round(SUB_BASE * sc))
	var maxw := minf(SUB_MAXW * maxf(1.0, sc * 0.9), vs.x - 240.0)
	var line_h := float(sz) * 1.3
	var pad_x := 26.0
	var pad_y := 12.0
	var bottom := vs.y - (SUB_BOTTOM_SPECTATE if _spectating else SUB_BOTTOM)
	var dt := get_process_delta_time()
	# newest at the bottom: iterate from the end
	var y_cursor := bottom
	for i in range(_subs.size() - 1, -1, -1):
		var sb: Dictionary = _subs[i]
		if int(sb.lay_size) != sz:
			_layout_sub(sb, sz, maxw)
		var lines: PackedStringArray = sb.lines
		var h := pad_y * 2.0 + line_h * maxi(1, lines.size())
		var target_top := y_cursor - h
		if float(sb.y) < 0.0:
			sb.y = target_top + 14.0
		sb.y = lerpf(float(sb.y), target_top, 1.0 - exp(-dt * 18.0))
		y_cursor = target_top - 8.0
		var age: float = sb.age
		var a := clampf(age / SUB_IN, 0.0, 1.0)
		if age > float(sb.dur):
			a = clampf(1.0 - (age - float(sb.dur)) / SUB_OUT, 0.0, 1.0)
		if a <= 0.0:
			continue
		var w: float = float(sb.width) + pad_x * 2.0
		var r := Rect2(vs.x * 0.5 - w * 0.5, float(sb.y), w, h)
		var back_a := 0.72 if HS.high_contrast else 0.5
		draw_colored_polygon(HS.chamfer_poly(r, [0.0, 10.0, 0.0, 10.0]), Color(0.02, 0.025, 0.035, back_a * a))
		var spc := _speaker_color(String(sb.speaker))
		draw_rect(Rect2(r.position.x, r.position.y, 3.0, r.size.y - 10.0), _fade(spc, 0.9 * a))
		var tx := r.position.x + pad_x
		var asc := HS.font(&"semibold").get_ascent(sz)
		var by := r.position.y + pad_y + (line_h - float(sz)) * 0.5 + asc * 0.92
		for li in lines.size():
			var x := tx
			if li == 0 and String(sb.speaker) != "":
				HS.draw_text(self, Vector2(x, by), String(sb.sp_txt), sz, _fade(spc, a), &"bold", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 4)
				x += float(sb.indent)
			HS.draw_text(self, Vector2(x, by), lines[li], sz, _fade(HS.text_color(), a), &"semibold", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 4)
			by += line_h
