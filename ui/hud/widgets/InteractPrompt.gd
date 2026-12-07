extends "res://ui/hud/widgets/HudWidget.gd"
## Interaction prompt (center, below the crosshair).
##  show_prompt(text, action, hold_progress): [keycap of the action's first binding] + text. A hold prompt
##      (hold_progress >= 0) gets a "HOLD" tag and a progress ring around the keycap. A leading "Hold" (and any
##      "[X]") in the text is folded into that tag, so "Hold to revive DEV" renders as  HOLD (E) to revive DEV.
##      Prices like "225 BB" are highlighted in gold.
##  show_prompt_key(label, key_hint): legacy signal path with an explicit key.
##  hide_prompt(): quick fade out.
## Chamfered translucent backing; fade and scale-in under 120 ms.

const FS := 22            # body text (tracked caps, matches other HUD labels)
const KFS := 20           # keycap text
const TRACK := 0.08
const PANEL_H := 58.0

var _text := ""
var _key := "E"
var _hold := -1.0
var _hold_shown := 0.0
var _want := false
var _a := 0.0
var _blocked := false
var _segs: Array = []     # [{t:String, gold:bool}]

func show_prompt(text: String, action: StringName = &"interact", hold_progress: float = -1.0) -> void:
	_set_prompt(text, HS.key_label_for_action(action, "E" if action == &"interact" else ""), hold_progress)

func show_prompt_key(label: String, key_hint: String) -> void:
	var k := key_hint.strip_edges().trim_prefix("[").trim_suffix("]").to_upper()
	_set_prompt(label, k if k != "" else "E", -1.0)

func hide_prompt() -> void:
	_want = false

func _set_prompt(text: String, key: String, hold: float) -> void:
	var t := text.strip_edges()
	if hold >= 0.0:
		if t.to_lower().begins_with("hold "):
			t = t.substr(5).strip_edges()
		if t.begins_with("["):
			var e := t.find("]")
			if e > 0:
				t = t.substr(e + 1).strip_edges()
	if t != _text or key != _key:
		_text = t
		_key = key
		_segs = _split_price(t)
	if hold < 0.0 or _hold < 0.0 or hold < _hold - 0.5:
		_hold_shown = maxf(0.0, hold)
	_hold = hold
	if not _want:
		_want = true
	queue_redraw()

func _split_price(t: String) -> Array:
	var re := RegEx.new()
	re.compile("\\d[\\d,]*\\s*BB\\b")
	var m := re.search(t)
	if m == null:
		return [{"t": t, "gold": false}]
	var out := []
	if m.get_start() > 0:
		out.append({"t": t.substr(0, m.get_start()), "gold": false})
	out.append({"t": m.get_string(), "gold": true})
	if m.get_end() < t.length():
		out.append({"t": t.substr(m.get_end()), "gold": false})
	return out

func apply_state(s: Dictionary) -> void:
	var sp = s.get("spectate", {})
	_blocked = int(s.get("life", 0)) == 2 or bool(HS.g(sp, "active", false))

func _process(delta: float) -> void:
	super(delta)
	var target := 1.0 if (_want and not _blocked) else 0.0
	var na := move_toward(_a, target, delta / (0.11 if target > 0.0 else 0.09))
	var moving := na != _a
	_a = na
	if _hold >= 0.0:
		var nh := lerpf(_hold_shown, _hold, clampf(delta * 20.0, 0.0, 1.0))
		if absf(nh - _hold_shown) > 0.0005:
			moving = true
		_hold_shown = nh
	if moving or (_a > 0.0 and _hold >= 0.0):
		queue_redraw()

func _draw() -> void:
	if _a <= 0.0 or (_text == "" and _key == ""):
		return
	var A := _a
	var c := size * 0.5
	var sc := lerpf(0.92, 1.0, 1.0 - pow(1.0 - A, 3.0))
	draw_set_transform(c, 0.0, Vector2(sc, sc))
	var hold := _hold >= 0.0
	# --- measure
	var kw := maxf(HS.text_width(_key, KFS, &"bold") + 16.0, KFS + 14.0)
	var kh := KFS + 12.0
	var ring_r := maxf(kw, kh) * 0.5 + 9.0
	var key_block := (ring_r * 2.0) if hold else kw
	var hold_w := HS.label_width("HOLD", 20, 0.16, &"bold") if hold else 0.0
	var text_w := 0.0
	for sg in _segs:
		text_w += HS.label_width(String(sg.t).to_upper(), FS, TRACK, &"bold" if sg.gold else &"semibold")
	var pad := 24.0
	var gap := 16.0
	var total := pad + (hold_w + 12.0 if hold else 0.0) + key_block + gap + text_w + pad
	var ph := maxf(PANEL_H, ring_r * 2.0 + 12.0) if hold else PANEL_H
	var r := Rect2(-total * 0.5, -ph * 0.5, total, ph)
	# --- backing
	var accent := HS.sem(&"ally") if hold else HS.C_ACCENT
	HS.draw_panel(self, r, [0.0, 12.0, 0.0, 12.0], Color(accent.r, accent.g, accent.b, 0.9 * A), Color(0.025, 0.03, 0.04, 0.68 * A))
	# soft drop beneath for separation from bright backgrounds
	draw_line(Vector2(r.position.x + 12.0, r.end.y + 2.0), Vector2(r.end.x - 12.0, r.end.y + 2.0), Color(0, 0, 0, 0.35 * A), 2.0)
	var x := r.position.x + pad
	var base_y := FS * 0.36
	if hold:
		HS.draw_label(self, Vector2(x, 20 * 0.36), "HOLD", 20, Color(accent.r, accent.g, accent.b, A), 0.16, &"bold")
		x += hold_w + 12.0
	var kc := Vector2(x + key_block * 0.5, 0.0)
	if hold:
		draw_arc(kc, ring_r, 0.0, TAU, 48, Color(0, 0, 0, 0.5 * A), 7.0, true)
		draw_arc(kc, ring_r, 0.0, TAU, 48, Color(1, 1, 1, 0.14 * A), 4.0, true)
		var p := clampf(_hold_shown, 0.0, 1.0)
		if p > 0.002:
			draw_arc(kc, ring_r, -PI * 0.5, -PI * 0.5 + TAU * p, maxi(8, int(48 * p)), Color(accent.r, accent.g, accent.b, A), 4.5, true)
			var ang := -PI * 0.5 + TAU * p
			draw_circle(kc + Vector2(cos(ang), sin(ang)) * ring_r, 3.5, Color(1, 1, 1, A), true, -1.0, true)
	HS.draw_keycap(self, kc, _key, KFS, Color(1, 1, 1, A))
	x += key_block + gap
	for sg in _segs:
		var col := HS.C_ACCENT_HOT if sg.gold else HS.text_color()
		col.a = A
		var t: String = String(sg.t).to_upper()
		var wt: StringName = &"bold" if sg.gold else &"semibold"
		HS.draw_label(self, Vector2(x, base_y), t, FS, col, TRACK, wt)
		x += HS.label_width(t, FS, TRACK, wt)
	draw_set_transform_matrix(Transform2D.IDENTITY)
