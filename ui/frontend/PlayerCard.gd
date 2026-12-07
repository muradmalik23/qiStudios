extends Control
## Lobby player card (tall, Valorant-style roster card, original art).
##   const PlayerCard := preload("res://ui/frontend/PlayerCard.gd")
##   var c: Control = PlayerCard.new(); c.set_player({...}) / c.set_empty(ip, solo)
## Everything is drawn in _draw (procedural operator bust + hard hat, color strip, host crown,
## loadout rows, ping bars, animated READY badge). Empty slots pulse. All state anims < 150 ms.
## No class_name on purpose.

const FeStyle := preload("res://ui/frontend/FeStyle.gd")

const CUT := 22.0
const PAD := 24.0

var empty: bool = true
var player_id: int = 0
var pname: String = ""
var color_idx: int = -1
var is_ready: bool = false
var is_host: bool = false
var is_local: bool = false
var loadout_rows: Array = []      # [[slot_label, weapon_name], ...]
var ping_ms: int = -1
var slot_index: int = 0
var join_hint: String = ""
var solo_locked: bool = false
var is_solo: bool = false          # solo/offline: no host crown, SOLO tag instead

var _pop: float = 1.0             # READY badge pop 0..1
var _hover: float = 0.0
var _slide: float = 0.0           # intro slide 1 -> 0
var _t: float = 0.0
var _tw_pop: Tween
var _tw_hover: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(330, 640)
	clip_contents = false


func _ready() -> void:
	mouse_entered.connect(_tween_hover.bind(1.0))
	mouse_exited.connect(_tween_hover.bind(0.0))
	resized.connect(queue_redraw)


func _process(delta: float) -> void:
	_t += delta
	if empty and not solo_locked:
		queue_redraw()


# ---------------------------------------------------------------- data
func set_player(d: Dictionary) -> void:
	var id: int = int(d.get("id", 0))
	var was_ready: bool = (not empty) and is_ready and player_id == id
	empty = false
	player_id = id
	pname = str(d.get("name", "Player"))
	color_idx = int(d.get("color", slot_index))
	is_ready = bool(d.get("ready", false))
	is_host = bool(d.get("host", false))
	is_local = bool(d.get("local", false))
	is_solo = bool(d.get("solo", false))
	if is_solo:
		is_host = false
	loadout_rows = d.get("loadout_rows", []) as Array
	ping_ms = int(d.get("ping", -1))
	tooltip_text = ""
	if is_ready and not was_ready and is_inside_tree():
		play_pop()
	queue_redraw()


func set_empty(p_join_hint: String, p_solo: bool = false) -> void:
	empty = true
	player_id = 0
	pname = ""
	is_ready = false
	is_host = false
	is_local = false
	loadout_rows = []
	join_hint = p_join_hint
	solo_locked = p_solo
	tooltip_text = "" if p_solo else "Friends can join with Join by IP: %s" % p_join_hint
	queue_redraw()


func set_ping(ms: int) -> void:
	if ms != ping_ms:
		ping_ms = ms
		queue_redraw()


func play_pop() -> void:
	if _tw_pop != null and _tw_pop.is_valid():
		_tw_pop.kill()
	_pop = 0.0
	_tw_pop = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw_pop.tween_method(_set_pop, 0.0, 1.0, 0.14)


func intro(delay: float) -> void:
	_slide = 1.0
	modulate.a = 0.0
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_slide, 1.0, 0.0, 0.14).set_delay(delay)
	tw.tween_property(self, "modulate:a", 1.0, 0.12).set_delay(delay)


func _set_pop(v: float) -> void:
	_pop = v
	queue_redraw()


func _set_slide(v: float) -> void:
	_slide = v
	queue_redraw()


func _tween_hover(target: float) -> void:
	if _tw_hover != null and _tw_hover.is_valid():
		_tw_hover.kill()
	_tw_hover = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw_hover.tween_method(_set_hover, _hover, target, FeStyle.ANIM_FAST)


func _set_hover(v: float) -> void:
	_hover = v
	queue_redraw()


# ---------------------------------------------------------------- helpers
static func chamfer_poly(r: Rect2, c: float) -> PackedVector2Array:
	return PackedVector2Array([
		r.position + Vector2(c, 0), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.end.y - c), Vector2(r.end.x - c, r.end.y),
		Vector2(r.position.x, r.end.y), r.position + Vector2(0, c),
	])


static func rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _closed(poly: PackedVector2Array) -> PackedVector2Array:
	var p := poly.duplicate()
	p.append(poly[0])
	return p


func _fit(f: Font, text: String, max_w: float, fs: int, min_fs: int) -> Array:
	var s := fs
	while s > min_fs and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > max_w:
		s -= 1
	var t := text
	if f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > max_w:
		while t.length() > 1 and f.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > max_w:
			t = t.left(t.length() - 1)
		t += "…"
	return [t, s]


func _text(f: Font, pos: Vector2, text: String, fs: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string(f, pos, text, align, w, fs, col)


func _crown(x: float, y: float, w: float, h: float, col: Color) -> void:
	var p := PackedVector2Array([
		Vector2(x, y + h), Vector2(x, y + h * 0.30), Vector2(x + w * 0.27, y + h * 0.58),
		Vector2(x + w * 0.5, y), Vector2(x + w * 0.73, y + h * 0.58), Vector2(x + w, y + h * 0.30),
		Vector2(x + w, y + h),
	])
	draw_colored_polygon(p, col)
	draw_rect(Rect2(x, y + h + 2, w, 3), col)
	for px in [x, x + w * 0.5, x + w]:
		var py := y + h * 0.30 if px != x + w * 0.5 else y
		draw_circle(Vector2(px, py - 1), 2.6, col)


func _check(c: Vector2, s: float, col: Color, width: float) -> void:
	draw_polyline(PackedVector2Array([c + Vector2(-s, 0), c + Vector2(-s * 0.35, s * 0.62), c + Vector2(s, -s * 0.7)]), col, width, true)


func _lock(c: Vector2, s: float, col: Color) -> void:
	draw_arc(c + Vector2(0, -s * 0.35), s * 0.55, PI, TAU, 14, col, maxf(2.0, s * 0.16), true)
	draw_rect(Rect2(c + Vector2(-s * 0.8, -s * 0.3), Vector2(s * 1.6, s * 1.2)), col)


# ---------------------------------------------------------------- draw
func _draw() -> void:
	draw_set_transform(Vector2(0, 30.0 * _slide))
	if empty:
		_draw_empty(size.x, size.y)
	else:
		_draw_player(size.x, size.y)
	draw_set_transform(Vector2.ZERO)


func _draw_player(w: float, h: float) -> void:
	var pc := FeStyle.player_color(color_idx)
	var r := Rect2(Vector2.ZERO, Vector2(w, h))
	var poly := chamfer_poly(r, CUT)
	# --- base fill (vertical gradient tinted by player color)
	var top := Color(0.085, 0.08, 0.075, 0.94).lerp(pc, 0.13)
	var bot := Color(0.035, 0.035, 0.04, 0.95)
	var cols := PackedColorArray()
	for v in poly:
		cols.append(top.lerp(bot, clampf(v.y / (h * 0.62), 0.0, 1.0)))
	draw_polygon(poly, cols)

	# --- avatar zone
	var av_h := clampf(h - 430.0, 236.0, h * 0.5)
	var avr := Rect2(0, 0, w, av_h)
	var clip: Array = Geometry2D.intersect_polygons(poly, rect_poly(avr))
	var avp: PackedVector2Array = clip[0] if clip.size() > 0 else rect_poly(avr)
	# diagonal hatch
	var step := 16.0
	var x0 := -av_h
	while x0 < w:
		var seg := PackedVector2Array([Vector2(x0, av_h), Vector2(x0 + av_h, 0)])
		for part in Geometry2D.intersect_polyline_with_polygon(seg, avp):
			draw_polyline(part, Color(pc, 0.045), 1.0)
		x0 += step
	# glow behind bust
	var gc := Vector2(w * 0.5, av_h * 0.58)
	for i in 10:
		draw_circle(gc, 170.0 - i * 15.0, Color(pc, 0.018 + i * 0.004))
	# giant monogram
	var big := FeStyle.font(&"bold")
	var initial := pname.left(1).to_upper()
	_text(big, Vector2(0, av_h * 0.80), initial, 300, Color(pc, 0.13), HORIZONTAL_ALIGNMENT_CENTER, w)
	var bs := clampf(minf(av_h / 290.0, w / 330.0), 0.82, 1.22)
	var bo := Vector2(w * 0.5, av_h + 4.0)
	draw_set_transform(bo * (1.0 - bs), 0.0, Vector2(bs, bs))
	_draw_bust(bo.x, bo.y, pc)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# fade bottom of avatar zone into the card
	var fade_top := av_h - 130.0
	var base_at := top.lerp(bot, clampf(av_h / (h * 0.62), 0.0, 1.0))
	draw_polygon(PackedVector2Array([Vector2(0, fade_top), Vector2(w, fade_top), Vector2(w, av_h + 2), Vector2(0, av_h + 2)]),
		PackedColorArray([Color(base_at, 0.0), Color(base_at, 0.0), base_at, base_at]))
	draw_line(Vector2(PAD, av_h + 1), Vector2(w - PAD, av_h + 1), Color(pc, 0.35), 1.0)

	# --- color strip + glow
	draw_colored_polygon(PackedVector2Array([Vector2(CUT, 0), Vector2(w, 0), Vector2(w, 7), Vector2(CUT - 7, 7)]), pc)
	draw_polygon(PackedVector2Array([Vector2(CUT - 7, 7), Vector2(w, 7), Vector2(w, 46), Vector2(0, 46)]),
		PackedColorArray([Color(pc, 0.22), Color(pc, 0.22), Color(pc, 0.0), Color(pc, 0.0)]))

	# --- slot number / YOU / host crown
	var trk := FeStyle.tracked(&"semibold", 3)
	_text(trk, Vector2(PAD, 44), "%02d" % (slot_index + 1), 18, Color(FeStyle.TEXT, 0.55))
	if is_local:
		var yr := Rect2(PAD + 44, 23, 66, 28)
		draw_colored_polygon(chamfer_poly(yr, 6), FeStyle.GOLD_HOT)
		_text(FeStyle.tracked(&"bold", 3), Vector2(yr.position.x, yr.position.y + 21), "YOU", 17, FeStyle.BLACK, HORIZONTAL_ALIGNMENT_CENTER, yr.size.x)
	if is_host:
		_crown(w - PAD - 30, 24, 30, 17, FeStyle.GOLD_HOT)
		_text(trk, Vector2(w - PAD - 150, 44), "HOST", 17, FeStyle.GOLD_HOT, HORIZONTAL_ALIGNMENT_RIGHT, 110)

	# --- name + role
	var y := av_h + 56.0
	var nf := FeStyle.tracked(&"bold", 1)
	var fit := _fit(nf, pname.to_upper(), w - PAD * 2, 40, 24)
	_text(nf, Vector2(PAD, y), str(fit[0]), int(fit[1]), FeStyle.TEXT)
	y += 31.0
	draw_rect(Rect2(PAD, y - 12, 8, 8), pc)
	_text(FeStyle.tracked(&"semibold", 3), Vector2(PAD + 16, y), "SOLO OPERATOR" if is_solo else ("SQUAD LEADER" if is_host else "BOILERMAKER"), 18, FeStyle.TEXT_DIM)

	# --- loadout
	y += 24.0
	draw_line(Vector2(PAD, y), Vector2(w - PAD, y), FeStyle.LINE, 1.0)
	y += 32.0
	_text(FeStyle.tracked(&"semibold", 4), Vector2(PAD, y), "LOADOUT", 18, FeStyle.GOLD)
	y += 6.0
	var lf := FeStyle.font(&"medium")
	var sf := FeStyle.tracked(&"semibold", 2)
	var tag_w := 0.0
	for row in loadout_rows:
		tag_w = maxf(tag_w, sf.get_string_size(str((row as Array)[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)
	var name_x := PAD + tag_w + 14.0
	var right_pad := PAD + 10.0
	var row_h := clampf((h - 104.0 - 34.0 - y) / maxf(float(loadout_rows.size()), 1.0), 30.0, 36.0)
	for row in loadout_rows:
		y += row_h
		var rr: Array = row
		_text(sf, Vector2(PAD, y), str(rr[0]), 17, FeStyle.TEXT_MUTED)
		var wf := _fit(lf, str(rr[1]), w - name_x - right_pad, 21, 21)  # same size on every row; elide, never shrink
		_text(lf, Vector2(name_x, y), str(wf[0]), int(wf[1]), FeStyle.TEXT)

	# --- ping (hidden in solo: there is no network)
	if not is_solo:
		var py := h - 96.0
		_text(FeStyle.tracked(&"semibold", 3), Vector2(PAD, py), "PING", 18, FeStyle.TEXT_MUTED)
		var pcol := FeStyle.ping_color(ping_ms)
		var ptxt := "—" if ping_ms < 0 else ("%d ms" % ping_ms)
		if is_local and ping_ms <= 0:
			ptxt = "LOCAL"
			pcol = FeStyle.READY
		var pfont := FeStyle.font(&"semibold")
		var ptw := pfont.get_string_size(ptxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		_text(pfont, Vector2(w - PAD - ptw, py + 1), ptxt, 20, pcol)
		var lit := 0
		if is_local and ping_ms <= 0:
			lit = 4
		elif ping_ms >= 0:
			lit = 4 if ping_ms < 60 else (3 if ping_ms < 120 else (2 if ping_ms < 200 else 1))
		var bx := w - PAD - ptw - 14.0 - 4 * 7.0
		for i in 4:
			var bh := 6.0 + i * 4.0
			draw_rect(Rect2(bx + i * 7.0, py - bh + 1, 4, bh), pcol if i < lit else Color(1, 1, 1, 0.12))

	# --- READY badge
	_draw_badge(Rect2(PAD, h - 66, w - 2.0 * PAD, 42))

	# --- outline
	if is_local:
		var outer: PackedVector2Array = Geometry2D.offset_polygon(poly, 5.0, Geometry2D.JOIN_MITER)[0]
		draw_polyline(_closed(outer), Color(FeStyle.GOLD_HOT, 0.22), 2.0, true)
		draw_polyline(_closed(poly), FeStyle.GOLD_HOT, 2.5, true)
	else:
		draw_polyline(_closed(poly), FeStyle.LINE.lerp(FeStyle.LINE_STRONG, 0.4 + 0.6 * _hover), 1.2, true)
	# chamfer accent tick (bottom-right)
	draw_line(Vector2(w - CUT + 4, h - 3), Vector2(w - 3, h - CUT + 4), Color(pc, 0.9), 2.0, true)


func _draw_bust(cx: float, by: float, pc: Color) -> void:
	var dark := Color(0.025, 0.025, 0.03, 0.97)
	var rim := Color(pc, 0.75)
	# shoulders / jacket
	var sh := PackedVector2Array([
		Vector2(cx - 132, by), Vector2(cx - 120, by - 62), Vector2(cx - 76, by - 92),
		Vector2(cx - 30, by - 102), Vector2(cx + 30, by - 102), Vector2(cx + 76, by - 92),
		Vector2(cx + 120, by - 62), Vector2(cx + 132, by),
	])
	draw_colored_polygon(sh, dark)
	draw_polyline(PackedVector2Array([sh[0], sh[1], sh[2], sh[3]]), rim, 2.0, true)
	draw_polyline(PackedVector2Array([sh[4], sh[5], sh[6], sh[7]]), Color(pc, 0.35), 2.0, true)
	# collar / chest rig straps
	draw_line(Vector2(cx - 30, by - 100), Vector2(cx - 52, by), Color(pc, 0.30), 3.0)
	draw_line(Vector2(cx + 30, by - 100), Vector2(cx + 52, by), Color(pc, 0.30), 3.0)
	draw_rect(Rect2(cx - 12, by - 60, 24, 16), Color(pc, 0.55))
	# neck
	draw_rect(Rect2(cx - 20, by - 124, 40, 26), dark)
	# head
	var hc := Vector2(cx, by - 162)
	draw_circle(hc, 46.0, dark)
	draw_arc(hc, 46.0, PI * 0.55, PI * 1.15, 18, rim, 2.0, true)
	var variant := posmod(color_idx, 5)
	# eyes: visor band (default) or twin lenses (cap variant)
	if variant == 3:
		for sx in [-1.0, 1.0]:
			var lc: Vector2 = hc + Vector2(17.0 * sx, -1)
			draw_colored_polygon(PackedVector2Array([lc + Vector2(-15, -8), lc + Vector2(15, -8), lc + Vector2(12, 8), lc + Vector2(-12, 8)]), Color(pc, 0.85))
		draw_line(hc + Vector2(-3, -5), hc + Vector2(3, -5), Color(pc, 0.85), 3.0)
		draw_line(hc + Vector2(-27, -4), hc + Vector2(-12, -4), Color(1, 1, 1, 0.55), 2.0)
	else:
		var vis := PackedVector2Array([hc + Vector2(-38, -8), hc + Vector2(38, -8), hc + Vector2(34, 8), hc + Vector2(-34, 8)])
		draw_colored_polygon(vis, Color(pc, 0.85))
		draw_line(hc + Vector2(-30, -3), hc + Vector2(6, -3), Color(1, 1, 1, 0.55), 2.0)
	var dc := hc + Vector2(0, -16)
	match variant:
		2:
			_hat_beanie(dc, pc)
		3:
			_hat_cap(dc, pc)
		4:
			_hat_hard(dc, pc)
			_hat_welder(dc, pc)
		_:
			_hat_hard(dc, pc)
	if variant == 1:
		# goggles strapped to the hat + headset with boom mic
		draw_line(dc + Vector2(-50, -14), dc + Vector2(50, -14), Color(0.02, 0.02, 0.025, 0.9), 6.0)
		for sx2 in [-1.0, 1.0]:
			var gcn: Vector2 = dc + Vector2(19.0 * sx2, -16)
			draw_circle(gcn, 12.0, Color(0.03, 0.03, 0.035, 1.0))
			draw_circle(gcn, 8.5, Color(pc.lightened(0.5), 0.9))
			draw_arc(gcn, 12.0, 0, TAU, 20, pc.darkened(0.4), 2.0, true)
		draw_rect(Rect2(hc.x - 54, hc.y - 8, 10, 26), Color(0.03, 0.03, 0.035, 1.0))
		draw_polyline(PackedVector2Array([hc + Vector2(-48, 16), hc + Vector2(-40, 34), hc + Vector2(-16, 40)]), Color(0.03, 0.03, 0.035, 1.0), 4.0, true)
		draw_circle(hc + Vector2(-14, 40), 4.0, pc)


func _hat_hard(dc: Vector2, pc: Color) -> void:
	var dome := PackedVector2Array()
	for i in 21:
		var a := PI + PI * float(i) / 20.0
		dome.append(dc + Vector2(cos(a) * 54.0, sin(a) * 50.0))
	var dcol := PackedColorArray()
	for v in dome:
		dcol.append(pc.lightened(0.25).lerp(pc.darkened(0.25), clampf((v.y - (dc.y - 50)) / 50.0, 0.0, 1.0)))
	draw_polygon(dome, dcol)
	draw_rect(Rect2(dc.x - 7, dc.y - 50, 14, 50), pc.lightened(0.35))
	var brim := PackedVector2Array([dc + Vector2(-72, -2), dc + Vector2(72, -2), dc + Vector2(66, 10), dc + Vector2(-66, 10)])
	draw_colored_polygon(brim, pc.darkened(0.15))
	draw_line(dc + Vector2(-70, -2), dc + Vector2(70, -2), pc.lightened(0.4), 2.0)
	draw_circle(dc + Vector2(-30, -22), 3.0, Color(0, 0, 0, 0.35))
	draw_circle(dc + Vector2(30, -22), 3.0, Color(0, 0, 0, 0.35))


func _hat_beanie(dc: Vector2, pc: Color) -> void:
	var cap := PackedVector2Array()
	for i in 21:
		var a := PI + PI * float(i) / 20.0
		cap.append(dc + Vector2(cos(a) * 49.0, 6.0 + sin(a) * 52.0))
	draw_colored_polygon(cap, pc.darkened(0.1))
	for k in 5:
		var kx := -32.0 + k * 16.0
		draw_line(dc + Vector2(kx, -36.0 + absf(kx) * 0.35), dc + Vector2(kx, 2), Color(0, 0, 0, 0.22), 2.0)
	draw_colored_polygon(PackedVector2Array([dc + Vector2(-52, -6), dc + Vector2(52, -6), dc + Vector2(52, 10), dc + Vector2(-52, 10)]), pc.darkened(0.3))
	draw_line(dc + Vector2(-52, -6), dc + Vector2(52, -6), pc.lightened(0.3), 2.0)
	draw_circle(dc + Vector2(0, -50), 11.0, pc.lightened(0.3))
	draw_circle(dc + Vector2(-3, -53), 4.0, Color(1, 1, 1, 0.25))


func _hat_cap(dc: Vector2, pc: Color) -> void:
	var cap := PackedVector2Array()
	for i in 21:
		var a := PI + PI * float(i) / 20.0
		cap.append(dc + Vector2(cos(a) * 50.0, 4.0 + sin(a) * 42.0))
	var ccol := PackedColorArray()
	for v in cap:
		ccol.append(pc.lightened(0.15).lerp(pc.darkened(0.3), clampf((v.y - (dc.y - 40)) / 44.0, 0.0, 1.0)))
	draw_polygon(cap, ccol)
	# brim worn backwards: short flat bill off the right side
	draw_colored_polygon(PackedVector2Array([dc + Vector2(30, -2), dc + Vector2(82, 0), dc + Vector2(78, 9), dc + Vector2(30, 7)]), pc.darkened(0.35))
	draw_line(dc + Vector2(-50, 4), dc + Vector2(50, 4), Color(0, 0, 0, 0.35), 2.0)
	draw_line(dc + Vector2(0, -38), dc + Vector2(0, 4), Color(0, 0, 0, 0.25), 2.0)
	draw_circle(dc + Vector2(0, -38), 4.0, pc.lightened(0.35))


func _hat_welder(dc: Vector2, pc: Color) -> void:
	# welding shield flipped up above the hard hat
	var sp := PackedVector2Array([dc + Vector2(-44, -58), dc + Vector2(44, -58), dc + Vector2(50, -92), dc + Vector2(-50, -92)])
	draw_colored_polygon(sp, Color(0.05, 0.05, 0.055, 1.0))
	draw_polyline(_closed(sp), pc.darkened(0.2), 2.0, true)
	draw_rect(Rect2(dc.x - 24, dc.y - 84, 48, 16), Color(pc, 0.55))
	draw_line(dc + Vector2(-44, -58), dc + Vector2(-54, -26), Color(0.05, 0.05, 0.055, 1.0), 4.0)
	draw_line(dc + Vector2(44, -58), dc + Vector2(54, -26), Color(0.05, 0.05, 0.055, 1.0), 4.0)


func _draw_badge(br: Rect2) -> void:
	# Flat status tag (not a button): tinted fill + accent bar, sized to its text, left-aligned.
	var bf := FeStyle.tracked(&"bold", 4)
	var fs := 19
	var label := "NOT READY"
	var col := FeStyle.TEXT_DIM
	var bar := FeStyle.TEXT_MUTED
	var fill := Color(1, 1, 1, 0.05)
	var icon := 0
	if is_solo:
		label = "SOLO SHIFT"
		col = FeStyle.GOLD_HOT
		bar = col
		fill = Color(FeStyle.GOLD_HOT, 0.12)
	elif is_host and not is_ready:
		label = "HOST"
		col = FeStyle.GOLD_HOT
		bar = col
		fill = Color(FeStyle.GOLD_HOT, 0.12)
		icon = 1
	elif is_ready:
		label = "READY"
		col = FeStyle.READY
		bar = col
		fill = Color(FeStyle.READY, 0.12)
		icon = 2
	var tw := bf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var iw := 0.0 if icon == 0 else (33.0 if icon == 1 else 28.0)
	var tag_w := minf(br.size.x, tw + iw + 38.0)
	var s := lerpf(0.9, 1.0, _pop)
	var pivot := br.position + Vector2(0, br.size.y * 0.5)
	draw_set_transform(pivot + Vector2(0, 30.0 * _slide), 0.0, Vector2(s, s))
	var lr := Rect2(Vector2(0, -br.size.y * 0.5), Vector2(tag_w, br.size.y))
	if is_ready and _pop < 1.0:
		draw_rect(lr.grow(3.0 + 5.0 * _pop), Color(col, 0.45 * (1.0 - _pop)), false, 1.5)
	draw_rect(lr, fill)
	draw_rect(Rect2(lr.position, Vector2(3, lr.size.y)), bar)
	var x := 19.0
	if icon == 1:
		_crown(x, -7.0, 20.0, 11.0, col)
		x += iw
	elif icon == 2:
		_check(Vector2(x + 8.0, 0.0), 7.5, col, 3.0)
		x += iw
	_text(bf, Vector2(x, 7.0), label, fs, col.lerp(FeStyle.TEXT, 0.1) if icon == 2 else col)
	if is_ready and _pop < 1.0:
		draw_rect(lr, Color(col, (1.0 - _pop) * 0.25))
	draw_set_transform(Vector2(0, 30.0 * _slide))


func _draw_empty(w: float, h: float) -> void:
	var r := Rect2(Vector2.ZERO, Vector2(w, h))
	var poly := chamfer_poly(r, CUT)
	var pulse := 0.5 + 0.5 * sin(_t * 2.6)
	if solo_locked:
		pulse = 0.0
	draw_colored_polygon(poly, Color(0.04, 0.04, 0.045, 0.82 if not solo_locked else 0.6))
	# faint hatch
	var x0 := -h
	while x0 < w:
		var seg := PackedVector2Array([Vector2(x0, h), Vector2(x0 + h, 0)])
		for part in Geometry2D.intersect_polyline_with_polygon(seg, poly):
			draw_polyline(part, Color(1, 1, 1, 0.018), 1.0)
		x0 += 22.0
	# dashed outline
	var dc := Color(1, 1, 1, 0.12 + 0.10 * pulse)
	for i in poly.size():
		draw_dashed_line(poly[i], poly[(i + 1) % poly.size()], dc, 2.0, 9.0, false)
	var trk := FeStyle.tracked(&"semibold", 3)
	_text(trk, Vector2(PAD, 44), "%02d" % (slot_index + 1), 18, Color(FeStyle.TEXT, 0.30))
	var c := Vector2(w * 0.5, h * 0.40)
	if solo_locked:
		draw_arc(c, 46.0, 0, TAU, 48, Color(1, 1, 1, 0.10), 1.5, true)
		_lock(c + Vector2(0, 2), 16.0, Color(1, 1, 1, 0.22))
		_text(FeStyle.tracked(&"semibold", 4), Vector2(0, c.y + 96), "SOLO SHIFT", 20, FeStyle.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER, w)
		_text(FeStyle.font(&"medium"), Vector2(0, c.y + 128), "Host a LAN game", 18, Color(FeStyle.TEXT_MUTED, 0.8), HORIZONTAL_ALIGNMENT_CENTER, w)
		_text(FeStyle.font(&"medium"), Vector2(0, c.y + 152), "to fill this slot", 18, Color(FeStyle.TEXT_MUTED, 0.8), HORIZONTAL_ALIGNMENT_CENTER, w)
		return
	# expanding ring
	var frac := fmod(_t * 0.6 + slot_index * 0.17, 1.0)
	draw_arc(c, 46.0 + 46.0 * frac, 0, TAU, 64, Color(FeStyle.GOLD, 0.28 * (1.0 - frac)), 1.5, true)
	draw_arc(c, 46.0, 0, TAU, 64, Color(FeStyle.GOLD, 0.30 + 0.25 * pulse), 1.5, true)
	var pl := Color(FeStyle.GOLD, 0.45 + 0.35 * pulse)
	draw_line(c + Vector2(-14, 0), c + Vector2(14, 0), pl, 2.5)
	draw_line(c + Vector2(0, -14), c + Vector2(0, 14), pl, 2.5)
	_text(FeStyle.tracked(&"semibold", 5), Vector2(0, c.y + 100), "WAITING…", 24, Color(FeStyle.TEXT_DIM, 0.75 + 0.25 * pulse), HORIZONTAL_ALIGNMENT_CENTER, w)
	_text(FeStyle.tracked(&"semibold", 3), Vector2(0, c.y + 132), "OPEN SLOT", 18, FeStyle.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER, w)
	# join hint
	var jy := h - 92.0
	draw_line(Vector2(PAD, jy - 30), Vector2(w - PAD, jy - 30), FeStyle.LINE, 1.0)
	_text(FeStyle.tracked(&"semibold", 3), Vector2(0, jy), "JOIN BY IP", 18, FeStyle.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER, w)
	var jf := FeStyle.font(&"semibold")
	var fit := _fit(jf, join_hint, w - PAD * 2, 22, 17)
	_text(jf, Vector2(0, jy + 34), str(fit[0]), int(fit[1]), FeStyle.GOLD, HORIZONTAL_ALIGNMENT_CENTER, w)
