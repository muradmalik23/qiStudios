extends "res://ui/hud/widgets/HudWidget.gd"
## Toasts — right-middle notification stack. push(text, kind) with kind info|good|warn|bad|loot|bucks.
## Newest on top, max 4, 4 s life, slide in from the right (<150 ms), fade out; identical text within 1 s is
## merged (counter badge). Class-year tier names (Freshman..Grad) are drawn in their rarity color; loot toasts
## also take the tier color for their stripe/icon.

const LIFE := 4.0
const FADE := 0.45
const SLIDE := 0.14
const DEDUPE := 1.0
const MAX_ITEMS := 3
const GAP := 8.0
const MSG_SIZE := 21
const LBL_SIZE := 18
const BADGE_SIZE := 19
const KEEP_CAPS := ["BB", "HP", "XP", "OK", "AI", "TA", "UI", "ID", "PMU", "CS", "EE", "AOE", "DPS"]
const ICON_W := 56.0
const PAD_R := 18.0

var _items: Array = []    # {text, kind, age, since, y, count, tier, lines}
var _tier_re: RegEx = null

func _ready() -> void:
	_tier_re = RegEx.new()
	_tier_re.compile("\\b(FRESHMAN|SOPHOMORE|JUNIOR|SENIOR|GRAD(?:UATE)?(?: STUDENT)?)\\b")

func push(text: String, kind: StringName = &"info") -> void:
	if text.strip_edges() == "":
		return
	# self-downed is covered by the DownedOverlay; don't double up
	var low := text.to_lower()
	if low.begins_with("you're down") or low.begins_with("you are down") or low.begins_with("you’re down"):
		return
	text = _sentence_case(text.strip_edges())
	for it in _items:
		if String(it.text) == text and float(it.since) < DEDUPE:
			it.count = int(it.count) + 1
			it.since = 0.0
			it.age = minf(float(it.age), SLIDE)
			queue_redraw()
			return
	var item := {"text": text, "kind": StringName(kind), "age": 0.0, "since": 0.0, "y": -12.0, "count": 1,
		"tier": _find_tier(text), "lines": PackedStringArray()}
	item.lines = _wrap(text, MSG_SIZE, design_size.x - ICON_W - PAD_R - 16.0)
	_items.push_front(item)
	while _items.size() > MAX_ITEMS:
		_items.pop_back()
	queue_redraw()

func on_settings_changed() -> void:
	for it in _items:
		it.lines = _wrap(String(it.text), MSG_SIZE, design_size.x - ICON_W - PAD_R - 16.0)
	queue_redraw()

func _process(delta: float) -> void:
	super(delta)
	if _items.is_empty():
		return
	var keep: Array = []
	for it in _items:
		it.age = float(it.age) + delta
		it.since = float(it.since) + delta
		if float(it.age) < LIFE:
			keep.append(it)
	_items = keep
	var y := 0.0
	for it in _items:
		it.y = lerpf(float(it.y), y, 1.0 - exp(-delta * 18.0))
		y += _height(it) + GAP
	queue_redraw()

func _draw() -> void:
	for it in _items:
		_draw_item(it)

# ------------------------------------------------------------------ helpers
func _find_tier(text: String) -> int:
	if _tier_re == null:
		_ready()
	var m := _tier_re.search(text.to_upper())
	if m == null:
		return -1
	var w := m.get_string(1)
	if w.begins_with("GRAD"):
		return 4
	return ["FRESHMAN", "SOPHOMORE", "JUNIOR", "SENIOR"].find(w)

func _height(it: Dictionary) -> float:
	var n: int = maxi(1, (it.lines as PackedStringArray).size())
	return 42.0 + n * 25.0

## ALL-CAPS messages -> sentence case. Mixed-case text is left alone; short all-caps tokens (BB, HP, TA)
## and class-year tier words keep their casing.
func _sentence_case(text: String) -> String:
	if text != text.to_upper() or text == text.to_lower():
		return text
	var out := PackedStringArray()
	var cap_next := true
	for w in text.split(" ", false):
		var bare := w.strip_edges().rstrip(".,!?:;")
		var nw: String
		if bare in KEEP_CAPS:
			nw = w
		else:
			nw = w.to_lower()
			if _tier_re != null and _tier_re.search(w) != null:
				nw = nw.capitalize()
		if cap_next and nw != "":
			nw = nw.substr(0, 1).to_upper() + nw.substr(1)
		cap_next = nw.ends_with(".") or nw.ends_with("!") or nw.ends_with("?")
		out.append(nw)
	return " ".join(out)

func _wrap(text: String, size: int, maxw: float) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for w in text.split(" ", false):
		var trial: String = w if cur == "" else cur + " " + w
		if cur == "" or HS.text_width(trial, size) <= maxw:
			cur = trial
		else:
			out.append(cur)
			cur = w
	if cur != "":
		out.append(cur)
	if out.size() > 2:
		var rest := " ".join(out.slice(1))
		while rest.length() > 1 and HS.text_width(rest + "…", size) > maxw:
			rest = rest.substr(0, rest.length() - 1)
		out = PackedStringArray([out[0], rest.strip_edges() + "…"])
	return out

func _fade(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)

func _kind_spec(kind: StringName, tier: int) -> Array:
	match kind:
		&"good":
			return [HS.sem(&"good"), "NICE"]
		&"warn":
			return [HS.sem(&"warn"), "HEADS UP"]
		&"bad":
			return [HS.sem(&"enemy"), "ALERT"]
		&"loot":
			if tier >= 0:
				return [HS.tier_color(tier), "%s LOOT" % ("GRAD" if tier == 4 else HS.tier_name(tier))]
			return [HS.C_ACCENT, "NEW LOOT"]
		&"bucks":
			return [HS.C_ACCENT_HOT, "BOILER BUCKS"]
	return [HS.sem(&"shield"), "INTEL"]

func _draw_item(it: Dictionary) -> void:
	var age: float = it.age
	var t_in := clampf(age / SLIDE, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - t_in, 3.0)
	var alpha := t_in
	if age > LIFE - FADE:
		alpha = clampf((LIFE - age) / FADE, 0.0, 1.0)
	if alpha <= 0.0:
		return
	var spec := _kind_spec(StringName(it.kind), int(it.tier))
	var kc: Color = spec[0]
	var label: String = spec[1]
	var lines: PackedStringArray = it.lines
	var h := _height(it)
	var tw := 0.0
	for l in lines:
		tw = maxf(tw, HS.text_width(l, MSG_SIZE))
	var count := int(it.count)
	var badge := "×%d" % count if count > 1 else ""
	var lw := HS.label_width(label, LBL_SIZE, 0.14, &"bold") + (HS.text_width(badge, BADGE_SIZE, &"bold") + 14.0 if badge != "" else 0.0)
	var w := clampf(ICON_W + maxf(tw, lw) + PAD_R + 6.0, 280.0, design_size.x)
	var ox := (1.0 - e) * 90.0
	var r := Rect2(design_size.x - w + ox, float(it.y), w, h)
	var poly := HS.chamfer_poly(r, [12.0, 0.0, 0.0, 0.0])
	draw_colored_polygon(poly, _fade(HS.panel_color(), alpha))
	# kind tint wash from the left
	var wash := PackedVector2Array([r.position, Vector2(r.position.x + 160.0, r.position.y),
		Vector2(r.position.x + 160.0, r.end.y), Vector2(r.position.x, r.end.y)])
	draw_polygon(wash, PackedColorArray([_fade(kc, 0.20 * alpha), _fade(kc, 0.0), _fade(kc, 0.0), _fade(kc, 0.20 * alpha)]))
	var ep := poly.duplicate()
	ep.append(poly[0])
	draw_polyline(ep, _fade(HS.C_PANEL_EDGE if not HS.high_contrast else Color(1, 1, 1, 0.32), alpha), 1.5, true)
	# stripe
	draw_rect(Rect2(r.position.x, r.position.y + 12.0, 5.0, h - 12.0), _fade(kc, alpha))
	# fresh-arrival flash on the stripe edge
	if age < 0.35:
		draw_rect(Rect2(r.position.x, r.position.y + 12.0, 5.0, h - 12.0), _fade(Color.WHITE, (1.0 - age / 0.35) * 0.7 * alpha))
	# icon
	var ic := Vector2(r.position.x + 32.0, r.position.y + h * 0.5)
	_draw_icon(StringName(it.kind), ic, kc, alpha)
	# label + message
	var tx := r.position.x + ICON_W
	var lx := HS.draw_label(self, Vector2(tx, r.position.y + 27.0), label, LBL_SIZE, _fade(kc, alpha), 0.14, &"bold")
	if badge != "":
		HS.draw_text(self, Vector2(tx + lx + 8.0, r.position.y + 27.0), badge, BADGE_SIZE, _fade(HS.text_color(), alpha), &"bold", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)
	var by := r.position.y + 27.0 + 27.0
	for l in lines:
		_draw_rich(Vector2(tx, by), l, alpha)
		by += 25.0

## Draws a message line, coloring any class-year tier word in its rarity color.
func _draw_rich(p: Vector2, line: String, alpha: float) -> void:
	var base := _fade(HS.text_color(), alpha)
	var m: RegExMatch = _tier_re.search(line.to_upper()) if _tier_re != null else null
	if m == null:
		HS.draw_text(self, p, line, MSG_SIZE, base, &"semibold", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)
		return
	var s := m.get_start(1)
	var e := m.get_end(1)
	var w := m.get_string(1)
	var tier := 4 if w.begins_with("GRAD") else ["FRESHMAN", "SOPHOMORE", "JUNIOR", "SENIOR"].find(w)
	var pre := line.substr(0, s)
	var mid := line.substr(s, e - s)
	var post := line.substr(e)
	var x := p.x
	if pre != "":
		HS.draw_text(self, Vector2(x, p.y), pre, MSG_SIZE, base, &"semibold", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)
		x += HS.text_width(pre, MSG_SIZE)
	HS.draw_text(self, Vector2(x, p.y), mid, MSG_SIZE, _fade(HS.tier_color(tier), alpha), &"bold", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)
	x += HS.text_width(mid, MSG_SIZE, &"bold")
	if post != "":
		HS.draw_text(self, Vector2(x, p.y), post, MSG_SIZE, base, &"semibold", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)

func _draw_icon(kind: StringName, c: Vector2, kc: Color, a: float) -> void:
	var col := _fade(kc, a)
	var dark := _fade(Color(0.04, 0.05, 0.06), a)
	var sh := _fade(Color(0, 0, 0, 0.5), a)
	match kind:
		&"good":
			draw_arc(c, 14.0, 0.0, TAU, 32, col, 2.5, true)
			draw_polyline(PackedVector2Array([c + Vector2(-7, 0), c + Vector2(-2, 5), c + Vector2(7, -5)]), col, 3.5, true)
		&"warn":
			var tri := PackedVector2Array([c + Vector2(0, -15), c + Vector2(15, 12), c + Vector2(-15, 12)])
			draw_colored_polygon(tri, col)
			draw_rect(Rect2(c.x - 1.75, c.y - 6.0, 3.5, 10.0), dark)
			draw_rect(Rect2(c.x - 1.75, c.y + 6.0, 3.5, 3.5), dark)
		&"bad":
			var oct := PackedVector2Array()
			for i in 8:
				var ang := PI / 8.0 + i * TAU / 8.0
				oct.append(c + Vector2(cos(ang), sin(ang)) * 15.0)
			draw_colored_polygon(oct, col)
			draw_line(c + Vector2(-6, -6), c + Vector2(6, 6), dark, 3.5)
			draw_line(c + Vector2(6, -6), c + Vector2(-6, 6), dark, 3.5)
		&"loot":
			var dia := PackedVector2Array([c + Vector2(0, -15), c + Vector2(13, -3), c + Vector2(0, 15), c + Vector2(-13, -3)])
			draw_colored_polygon(dia, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -15), c + Vector2(13, -3), c + Vector2(0, -1), c + Vector2(-13, -3)]), _fade(Color(1, 1, 1, 0.45), a))
			var dl := dia.duplicate()
			dl.append(dia[0])
			draw_polyline(dl, sh, 1.5, true)
		&"bucks":
			draw_circle(c, 15.0, col)
			draw_arc(c, 11.0, 0.0, TAU, 32, dark, 1.5, true)
			HS.draw_text(self, Vector2(c.x - 15.0, c.y + 7.5), "B", 21, dark, &"bold", HORIZONTAL_ALIGNMENT_CENTER, 30.0, 0)
		_:
			draw_arc(c, 14.0, 0.0, TAU, 32, col, 2.5, true)
			draw_rect(Rect2(c.x - 1.75, c.y - 2.0, 3.5, 10.0), col)
			draw_rect(Rect2(c.x - 1.75, c.y - 8.0, 3.5, 3.5), col)
