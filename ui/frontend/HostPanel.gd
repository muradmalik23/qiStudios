extends VBoxContainer
## HOST tab of the FrontEnd PLAY panel: operation (mode) cards, grading-curve (difficulty) cards,
## and the HOST LAN GAME / PLAY SOLO actions. It only emits signals; FrontEnd.gd performs the
## FeApi calls (host_game/start_offline + set_match_option) and the scene change.

signal host_requested(mode: StringName, difficulty: StringName)
signal solo_requested(mode: StringName, difficulty: StringName)

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeApi := preload("res://ui/frontend/FeApi.gd")
const FeButton := preload("res://ui/frontend/FeButton.gd")

const SECTORS := {&"short": 2, &"full": 3, &"dead": 4}
const MODE_TAGS := {
	&"short": "Home before the dining courts close.",
	&"full": "The real Purdue experience.",
	&"dead": "No retakes. No curve. No mercy.",
}
## Per-mode intel rows (GDD §5: sectors are random per match; bosses per mode). [icon, text]
const MODE_INTEL := {
	&"short": [["sector", "2 random campus sectors"], ["boss", "Final: Union Mainframe · PMU"]],
	&"full": [["sector", "3 random campus sectors"], ["boss", "Mid-boss: the landmark on your route"], ["boss", "Final: Carillon Overlord · Bell Tower"]],
	&"dead": [["sector", "4 random campus sectors"], ["boss", "Final: Carillon Overlord · Bell Tower"], ["warn", "A boss wipe ends the run"]],
}

var persist: bool = true
var mode_id: StringName = &"short"
var difficulty_id: StringName = &"normal"
var mode_cards: Dictionary = {}     # id -> Button
var diff_cards: Dictionary = {}     # id -> Button
var host_btn: Button
var solo_btn: Button
var status_label: Label
var _labels: Dictionary = {}        # card Button -> Array[Label] (title labels recolored on select)
var _mode_group := ButtonGroup.new()
var _diff_group := ButtonGroup.new()


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	var lm := StringName(str(FeApi.get_setting(&"network", &"last_mode", "short")))
	var ld := StringName(str(FeApi.get_setting(&"network", &"last_difficulty", "normal")))
	if _has_id(FeApi.MODES, lm):
		mode_id = lm
	if _has_id(FeApi.DIFFICULTIES, ld):
		difficulty_id = ld
	_build()
	_refresh()


func _has_id(list: Array, id: StringName) -> bool:
	for d in list:
		if StringName(str(d["id"])) == id:
			return true
	return false


func _build() -> void:
	add_child(_section("OPERATION LENGTH", "HOW LONG IS YOUR SHIFT?"))
	add_child(_gap(14))
	var mrow := HBoxContainer.new()
	mrow.name = "Modes"
	mrow.add_theme_constant_override("separation", 18)
	mrow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(mrow)
	var idx := 1
	for m in FeApi.MODES:
		var id := StringName(str(m["id"]))
		var card := _mode_card(m, idx)
		card.name = "Mode_%s" % id
		mrow.add_child(card)
		mode_cards[id] = card
		card.pressed.connect(func() -> void: select_mode(id, true))
		idx += 1
	var mid_gap := _gap(32)
	add_child(mid_gap)
	add_child(_section("GRADING CURVE", "DIFFICULTY"))
	add_child(_gap(14))
	var drow := HBoxContainer.new()
	drow.name = "Difficulties"
	drow.add_theme_constant_override("separation", 18)
	add_child(drow)
	for d in FeApi.DIFFICULTIES:
		var id := StringName(str(d["id"]))
		var card := _diff_card(d)
		card.name = "Diff_%s" % id
		drow.add_child(card)
		diff_cards[id] = card
		card.pressed.connect(func() -> void: select_difficulty(id, true))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 32)
	add_child(spacer)
	add_child(FeStyle.hairline(FeStyle.LINE))
	add_child(_gap(24))
	var bar := HBoxContainer.new()
	bar.name = "Actions"
	bar.add_theme_constant_override("separation", 18)
	add_child(bar)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 4)
	bar.add_child(info)
	status_label = FeStyle.label("", 24, &"semibold", FeStyle.TEXT)
	status_label.name = "Status"
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label.custom_minimum_size = Vector2(160, 0)
	info.add_child(status_label)
	var ips := FeApi.local_ips()
	var sub := FeStyle.label("Squad joins via BROWSE LAN or IP  ·  %s:%d" % [ips[0], FeApi.game_port()], 21, &"medium", FeStyle.TEXT_DIM)
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.custom_minimum_size = Vector2(160, 0)
	info.add_child(sub)
	solo_btn = FeButton.new().setup("PLAY SOLO", &"secondary", 28)
	solo_btn.name = "SoloButton"
	solo_btn.custom_minimum_size = Vector2(280, 92)
	solo_btn.click_sound = &"confirm"
	solo_btn.pressed.connect(func() -> void: solo_requested.emit(mode_id, difficulty_id))
	bar.add_child(solo_btn)
	host_btn = FeButton.new().setup("HOST LAN GAME", &"primary", 32)
	host_btn.name = "HostButton"
	host_btn.custom_minimum_size = Vector2(400, 92)
	host_btn.click_sound = &"confirm"
	host_btn.pressed.connect(func() -> void: host_requested.emit(mode_id, difficulty_id))
	bar.add_child(host_btn)


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _section(title: String, right: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var bar := ColorRect.new()
	bar.color = FeStyle.GOLD_HOT
	bar.custom_minimum_size = Vector2(4, 22)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	row.add_child(FeStyle.kicker(title, 22, FeStyle.GOLD, 5))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	row.add_child(FeStyle.kicker(right, 18, FeStyle.TEXT_MUTED, 4))
	return row


func _card_styles(b: Button, accent_top: int) -> void:
	var cuts := [FeStyle.CHAMFER, 0, FeStyle.CHAMFER, 0]
	var pad := Vector4(0, 0, 0, 0)
	var normal := FeStyle.box(Color(0.07, 0.07, 0.078, 1.0), FeStyle.LINE_STRONG, 1, cuts, pad)
	var hover := FeStyle.box(Color(0.10, 0.095, 0.085, 1.0), Color(FeStyle.GOLD, 0.55), 1, cuts, pad)
	var sel := FeStyle.box(Color(0.16, 0.135, 0.07, 1.0), FeStyle.GOLD_HOT, 2, cuts, pad)
	sel.border_width_top = accent_top
	var sel_h := sel.duplicate() as StyleBoxFlat
	sel_h.bg_color = Color(0.20, 0.17, 0.08, 1.0)
	var focus := FeStyle.box(Color(0, 0, 0, 0), Color(FeStyle.TEXT, 0.9), 2, cuts, pad)
	focus.expand_margin_left = 4
	focus.expand_margin_right = 4
	focus.expand_margin_top = 4
	focus.expand_margin_bottom = 4
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", sel)
	b.add_theme_stylebox_override("hover_pressed", sel_h)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("disabled", normal)
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_entered.connect(func() -> void: FeApi.ui_sound(&"hover"))
	b.focus_entered.connect(func() -> void: FeApi.ui_sound(&"hover"))


func _mode_card(m: Dictionary, idx: int) -> Button:
	var b := Button.new()
	b.button_group = _mode_group
	_card_styles(b, 5)
	b.custom_minimum_size = Vector2(0, 268)
	var id := StringName(str(m["id"]))
	b.tooltip_text = "%s: %s" % [m["name"], m["blurb"]]
	# faint numeral watermark, bottom-right (behind content)
	var wm := FeStyle.heading("%02d" % idx, 200, Color(FeStyle.TEXT, 0.03))
	wm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wm.anchor_left = 1.0
	wm.anchor_right = 1.0
	wm.anchor_top = 1.0
	wm.anchor_bottom = 1.0
	wm.offset_left = -300
	wm.offset_right = -18
	wm.offset_top = -200
	wm.offset_bottom = -8
	wm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wm.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	wm.clip_text = true
	b.add_child(wm)
	var mc := MarginContainer.new()
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in ["left", "right"]:
		mc.add_theme_constant_override("margin_" + s, 28)
	mc.add_theme_constant_override("margin_top", 24)
	mc.add_theme_constant_override("margin_bottom", 22)
	b.add_child(mc)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 6)
	mc.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var num := FeStyle.kicker("%02d" % idx, 20, FeStyle.GOLD, 3)
	top.add_child(num)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	var mins := FeStyle.kicker("~%d MIN" % int(m["minutes"]), 20, FeStyle.TEXT_DIM, 3)
	top.add_child(mins)
	var title := FeStyle.heading(str(m["name"]), 46, FeStyle.TEXT)
	v.add_child(title)
	var blurb := FeStyle.label(str(m["blurb"]), 24, &"semibold", FeStyle.TEXT)
	v.add_child(blurb)
	var tag := FeStyle.label(str(MODE_TAGS.get(id, "")), 21, &"medium", FeStyle.TEXT_DIM)
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag.custom_minimum_size = Vector2(200, 0)
	v.add_child(tag)
	var intel := VBoxContainer.new()
	intel.name = "Intel"
	intel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intel.add_theme_constant_override("separation", 6)
	for row in MODE_INTEL.get(id, []):
		intel.add_child(_intel_row(str(row[0]), str(row[1])))
	var ig := _gap(10)
	v.add_child(ig)
	v.add_child(intel)
	var sp2 := Control.new()
	sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sp2)
	var pips := Control.new()
	pips.custom_minimum_size = Vector2(0, 22)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n_sec := int(SECTORS.get(id, 2))
	pips.draw.connect(func() -> void: _draw_pips(pips, n_sec, b.button_pressed))
	b.toggled.connect(func(_on: bool) -> void: pips.queue_redraw())
	v.add_child(pips)
	for l in [title, blurb, tag]:
		(l as Label).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_labels[b] = [title]
	return b


func _intel_row(icon: String, text: String) -> Control:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 12)
	var ic := Control.new()
	ic.custom_minimum_size = Vector2(14, 14)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.draw.connect(_draw_intel_icon.bind(ic, icon))
	h.add_child(ic)
	var l := FeStyle.label(text, 21, &"medium", FeStyle.TEXT_DIM)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.custom_minimum_size = Vector2(80, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h


func _draw_intel_icon(ic: Control, icon: String) -> void:
	var c := Vector2(7, 7)
	if icon == "boss":
		ic.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(6, 0), c + Vector2(0, 6), c + Vector2(-6, 0)]), Color(FeStyle.ALERT, 0.9))
	elif icon == "warn":
		ic.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(7, 6), c + Vector2(-7, 6)]), Color(FeStyle.GOLD, 0.9))
	else:
		ic.draw_rect(Rect2(2, 2, 10, 10), Color(FeStyle.GOLD, 0.85))


func _draw_pips(c: Control, n: int, sel: bool) -> void:
	var f := FeStyle.tracked(&"semibold", 3)
	var x := 0.0
	var col := FeStyle.GOLD_HOT if sel else FeStyle.GOLD
	for i in n:
		var r := Rect2(x, 5, 34, 12)
		c.draw_colored_polygon(PackedVector2Array([r.position + Vector2(4, 0), Vector2(r.end.x, r.position.y),
			Vector2(r.end.x - 4, r.end.y), Vector2(r.position.x, r.end.y)]), Color(col, 0.85))
		x += 40.0
	# boss marker
	var br := Rect2(x + 4, 1, 20, 20)
	c.draw_colored_polygon(PackedVector2Array([br.position + Vector2(10, 0), br.position + Vector2(20, 10),
		br.position + Vector2(10, 20), br.position + Vector2(0, 10)]), FeStyle.ALERT)
	c.draw_string(f, Vector2(x + 36, 19), "%d SECTORS + BOSS" % n, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, FeStyle.TEXT_DIM)


func _diff_card(d: Dictionary) -> Button:
	var b := Button.new()
	b.button_group = _diff_group
	_card_styles(b, 4)
	b.custom_minimum_size = Vector2(0, 128)
	b.tooltip_text = str(d["blurb"])
	var mc := MarginContainer.new()
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_theme_constant_override("margin_left", 28)
	mc.add_theme_constant_override("margin_right", 24)
	mc.add_theme_constant_override("margin_top", 18)
	mc.add_theme_constant_override("margin_bottom", 16)
	b.add_child(mc)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	mc.add_child(v)
	var title := FeStyle.heading(str(d["name"]), 32, FeStyle.TEXT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(title)
	var blurb := FeStyle.label(str(d["blurb"]), 21, &"medium", FeStyle.TEXT_DIM)
	blurb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blurb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	blurb.custom_minimum_size = Vector2(120, 0)
	v.add_child(blurb)
	_labels[b] = [title]
	return b


func select_mode(id: StringName, user: bool = false) -> void:
	if not mode_cards.has(id):
		return
	mode_id = id
	if user and persist:
		FeApi.set_setting(&"network", &"last_mode", String(id))
	_refresh()


func select_difficulty(id: StringName, user: bool = false) -> void:
	if not diff_cards.has(id):
		return
	difficulty_id = id
	if user and persist:
		FeApi.set_setting(&"network", &"last_difficulty", String(id))
	_refresh()


func _refresh() -> void:
	for id in mode_cards.keys():
		var b: Button = mode_cards[id]
		b.set_pressed_no_signal(id == mode_id)
		_recolor(b)
	for id in diff_cards.keys():
		var b: Button = diff_cards[id]
		b.set_pressed_no_signal(id == difficulty_id)
		_recolor(b)
	if status_label != null:
		status_label.text = "%s  ·  %s  ·  1-5 PLAYERS" % [_name_of(FeApi.MODES, mode_id).to_upper(),
			_name_of(FeApi.DIFFICULTIES, difficulty_id).to_upper()]


func _recolor(b: Button) -> void:
	for l in _labels.get(b, []):
		(l as Label).add_theme_color_override("font_color", FeStyle.GOLD_HOT if b.button_pressed else FeStyle.TEXT)
	b.queue_redraw()
	for ch in b.find_children("*", "Control", true, false):
		(ch as Control).queue_redraw()


func _name_of(list: Array, id: StringName) -> String:
	for d in list:
		if StringName(str(d["id"])) == id:
			return str(d["name"])
	return String(id)


func focus_default() -> void:
	if host_btn != null:
		host_btn.grab_focus()
