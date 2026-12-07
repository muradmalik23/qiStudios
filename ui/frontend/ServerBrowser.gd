extends VBoxContainer
## BROWSE LAN tab of the FrontEnd PLAY panel. Lists hosts from FeApi.lan_servers(), refreshed on
## LanDiscovery.servers_changed and on a 1 s timer. Full / in-match / incompatible rows are
## disabled with a reason. Shows an inline notice when the LAN listener can't bind (another
## instance on this PC), and an empty state with a firewall hint.
## FrontEnd calls start() when the tab opens and stop() when it closes. `demo_mode` disables all
## LanDiscovery access so fe_demo can inject fake servers via set_servers().

signal join_requested(ip: String, port: int, host_name: String)
signal join_by_ip_requested

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeApi := preload("res://ui/frontend/FeApi.gd")
const FeButton := preload("res://ui/frontend/FeButton.gd")

const LISTEN_FAIL_TEXT := "Another instance on this PC is listening — use Join by IP"
const COLS := [470, 300, 200, 130]   # host, mode, squad, ping (status takes the rest)
const SECTORS := {"short": 2, "full": 3, "dead": 4}
const AGE_FRESH_MS := 1500   # < this since last beacon = 3 bars
const AGE_OK_MS := 3000      # < this = 2 bars, otherwise 1 (stale)
const SIGNAL_WORDS := ["", "STALE", "FAIR", "LIVE"]

var demo_mode: bool = false
var rows_box: VBoxContainer
var scroll: ScrollContainer
var empty_state: Control
var notice: PanelContainer
var notice_label: Label
var status_label: Label
var refresh_btn: Button
var row_buttons: Array[Button] = []
var _scan_dot: Control
var _radar: Control
var _timer: Timer
var _servers: Array = []
var _sig: String = "-"
var _listening: bool = false
var _listen_failed: bool = false
var _t: float = 0.0


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	_build()
	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.timeout.connect(refresh)
	add_child(_timer)
	_rebuild()


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	_t += delta
	if is_visible_in_tree():
		_scan_dot.queue_redraw()
		if empty_state.visible:
			_radar.queue_redraw()


func _build() -> void:
	# top row: section + scan status + refresh
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	add_child(top)
	var bar := ColorRect.new()
	bar.color = FeStyle.GOLD_HOT
	bar.custom_minimum_size = Vector2(4, 22)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(bar)
	top.add_child(FeStyle.kicker("LOCAL NETWORK", 22, FeStyle.GOLD, 5))
	_scan_dot = Control.new()
	_scan_dot.custom_minimum_size = Vector2(22, 22)
	_scan_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scan_dot.draw.connect(_draw_scan_dot)
	top.add_child(_scan_dot)
	status_label = FeStyle.kicker("SCANNING", 18, FeStyle.TEXT_DIM, 4)
	status_label.name = "ScanStatus"
	top.add_child(status_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var byip := FeButton.new().setup("JOIN BY IP", &"ghost", 20)
	byip.name = "ByIpButton"
	byip.pressed.connect(func() -> void: join_by_ip_requested.emit())
	top.add_child(byip)
	refresh_btn = FeButton.new().setup("REFRESH", &"ghost", 20)
	refresh_btn.name = "RefreshButton"
	refresh_btn.hint = "R"
	refresh_btn.pressed.connect(func() -> void: manual_refresh())
	top.add_child(refresh_btn)
	add_child(_gap(16))
	# notice (listener failed / connection error)
	notice = PanelContainer.new()
	notice.name = "Notice"
	notice.visible = false
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 14)
	notice.add_child(nrow)
	var bang := FeStyle.label("!", 26, &"bold", FeStyle.WARN)
	bang.name = "NoticeIcon"
	nrow.add_child(bang)
	notice_label = FeStyle.label("", 23, &"semibold", FeStyle.TEXT)
	notice_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nrow.add_child(notice_label)
	add_child(notice)
	add_child(_gap(12))
	# column header
	var head := HBoxContainer.new()
	head.name = "Header"
	head.add_theme_constant_override("separation", 0)
	var lead := Control.new()
	lead.custom_minimum_size = Vector2(30, 0)
	head.add_child(lead)
	var titles := ["HOST", "OPERATION", "SQUAD", "SIGNAL", "STATUS"]
	for i in titles.size():
		var k := FeStyle.kicker(titles[i], 17, FeStyle.TEXT_MUTED, 4)
		if i < COLS.size():
			k.custom_minimum_size = Vector2(COLS[i], 0)
		else:
			k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(k)
	add_child(head)
	add_child(_gap(10))
	add_child(FeStyle.hairline(FeStyle.LINE))
	add_child(_gap(8))
	# list + empty state share the remaining space
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(stack)
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(scroll)
	rows_box = VBoxContainer.new()
	rows_box.name = "Rows"
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 8)
	scroll.add_child(rows_box)
	empty_state = CenterContainer.new()
	empty_state.name = "Empty"
	empty_state.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(empty_state)
	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 14)
	empty_state.add_child(ev)
	_radar = Control.new()
	_radar.custom_minimum_size = Vector2(150, 150)
	_radar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_radar.draw.connect(_draw_radar)
	ev.add_child(_radar)
	var et := FeStyle.label("No hosts found on your network yet…", 34, &"semibold", FeStyle.TEXT)
	et.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(et)
	var eh := FeStyle.label("Ask your host to press HOST LAN GAME and stay on the same Wi-Fi or LAN.\nStill nothing? Allow BOILER DOWN through Windows Defender Firewall on Private networks\n(UDP %d finds games, UDP %d plays them), or skip discovery and join by IP." % [24566, FeApi.game_port()], 22, &"medium", FeStyle.TEXT_DIM)
	eh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(eh)


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


# ------------------------------------------------------------------ lifecycle
func start() -> void:
	if demo_mode:
		return
	if not _listening:
		var ok := FeApi.lan_start_listen()
		_listening = true
		set_listen_failed(not ok)
	var l := FeApi.lan()
	FeApi.connect_safe(l, &"servers_changed", _on_servers_changed)
	FeApi.connect_safe(l, &"listen_failed", _on_listen_failed)
	if _timer != null:
		_timer.start()
	refresh()


func stop() -> void:
	if _timer != null:
		_timer.stop()
	var l := FeApi.lan()
	FeApi.disconnect_safe(l, &"servers_changed", _on_servers_changed)
	FeApi.disconnect_safe(l, &"listen_failed", _on_listen_failed)
	if _listening and not demo_mode:
		FeApi.lan_stop_listen()
	_listening = false


func manual_refresh() -> void:
	if demo_mode:
		return
	FeApi.lan_refresh()
	refresh()


func refresh() -> void:
	if demo_mode:
		return
	set_servers(FeApi.lan_servers())


func _on_servers_changed(_a: Variant = null) -> void:
	refresh()


func _on_listen_failed(_reason: Variant = "") -> void:
	set_listen_failed(true)


func set_listen_failed(failed: bool) -> void:
	_listen_failed = failed
	if failed:
		show_notice(LISTEN_FAIL_TEXT, &"warn")
	elif notice != null and notice_label.text == LISTEN_FAIL_TEXT:
		notice.visible = false


func show_notice(text: String, kind: StringName = &"warn") -> void:
	var col := FeStyle.ALERT if kind == &"error" else FeStyle.WARN
	notice.add_theme_stylebox_override("panel", FeStyle.box(Color(col.r, col.g, col.b, 0.10), Color(col, 0.6), 1,
		[0, FeStyle.CHAMFER_SMALL, 0, FeStyle.CHAMFER_SMALL], Vector4(20, 12, 20, 12)))
	var icon := notice.get_node_or_null("HBoxContainer/NoticeIcon") as Label
	if icon == null:
		for ch in notice.find_children("NoticeIcon", "Label", true, false):
			icon = ch as Label
	if icon != null:
		icon.add_theme_color_override("font_color", col)
	notice_label.text = text
	notice.visible = text != ""


func hide_notice() -> void:
	if _listen_failed:
		show_notice(LISTEN_FAIL_TEXT, &"warn")
	else:
		notice.visible = false


# ------------------------------------------------------------------ rows
func set_servers(list: Array) -> void:
	var sig := JSON.stringify(_strip_age(list))
	if sig == _sig:
		_refresh_seen(list)
		return
	_sig = sig
	_servers = list.duplicate(true)
	_rebuild()


## Signature ignores raw age_ms (changes every beacon) but keeps its signal bucket so bars update.
func _strip_age(list: Array) -> Array:
	var out: Array = []
	for e in list:
		if e is Dictionary:
			var d: Dictionary = (e as Dictionary).duplicate()
			d.erase("age_ms")
			d["_bars"] = signal_bars(_age_of(e))
			out.append(d)
	return out


func server_count() -> int:
	return _servers.size()


func enabled_row_count() -> int:
	var n := 0
	for b in row_buttons:
		if not b.disabled:
			n += 1
	return n


func _rebuild() -> void:
	if rows_box == null:
		return
	var focused_key := ""
	for b in row_buttons:
		if is_instance_valid(b) and b.has_focus():
			focused_key = str(b.get_meta(&"key", ""))
	for ch in rows_box.get_children():
		rows_box.remove_child(ch)
		ch.queue_free()
	row_buttons.clear()
	var sorted := _servers.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ja := _reason(a) == ""
		var jb := _reason(b) == ""
		if ja != jb:
			return ja
		var pa := int(a.get("ping", -1))
		var pb := int(b.get("ping", -1))
		var ka := pa if pa >= 0 else (5000 + _age_of(a) if _age_of(a) >= 0 else 99999)
		var kb := pb if pb >= 0 else (5000 + _age_of(b) if _age_of(b) >= 0 else 99999)
		return ka < kb)
	for s in sorted:
		var row := _row(s)
		rows_box.add_child(row)
		row_buttons.append(row)
	empty_state.visible = _servers.is_empty()
	scroll.visible = not _servers.is_empty()
	var open := enabled_row_count()
	if _servers.is_empty():
		status_label.text = "SCANNING" if not _listen_failed else "DISCOVERY OFF"
	else:
		status_label.text = "%d HOST%s FOUND  ·  %d JOINABLE" % [_servers.size(), "" if _servers.size() == 1 else "S", open]
	if focused_key != "":
		for b in row_buttons:
			if str(b.get_meta(&"key", "")) == focused_key and b.focus_mode != Control.FOCUS_NONE:
				b.grab_focus.call_deferred()


func _reason(s: Dictionary) -> String:
	if not bool(s.get("compatible", true)):
		return "Different game version: update both copies"
	var st := str(s.get("state", "lobby"))
	if st in ["in_game", "in_match", "ingame", "playing", "loading"]:
		return "Match already in progress"
	if int(s.get("n", 0)) >= int(s.get("max", 5)):
		return "Squad is full (%d/%d)" % [int(s.get("n", 0)), int(s.get("max", 5))]
	return ""


func _short_reason(s: Dictionary) -> String:
	if not bool(s.get("compatible", true)):
		return "Update needed"
	var st := str(s.get("state", "lobby"))
	if st in ["in_game", "in_match", "ingame", "playing", "loading"]:
		return "Run underway"
	return "Squad is full"


func _status(s: Dictionary) -> Array:
	if not bool(s.get("compatible", true)):
		return ["OLD VERSION", FeStyle.ALERT]
	var st := str(s.get("state", "lobby"))
	if st in ["in_game", "in_match", "ingame", "playing", "loading"]:
		return ["IN MATCH", FeStyle.INFO]
	if int(s.get("n", 0)) >= int(s.get("max", 5)):
		return ["FULL", FeStyle.WARN]
	return ["OPEN", FeStyle.READY]


func _mode_info(id: String) -> Array:
	for m in FeApi.MODES:
		if str(m["id"]) == id:
			return [str(m["name"]), "~%d MIN  ·  %d SECTORS" % [int(m["minutes"]), int(SECTORS.get(id, 3))]]
	if id == "":
		return ["Lobby", "Mode not picked yet"]
	return [id.capitalize(), ""]


func _row(s: Dictionary) -> Button:
	var reason := _reason(s)
	var st := _status(s)
	var stc: Color = st[1]
	var b := Button.new()
	b.name = "Row_%s" % str(s.get("ip", "")).replace(".", "_")
	b.set_meta(&"key", "%s:%d" % [str(s.get("ip", "")), int(s.get("port", 0))])
	b.set_meta(&"server", s)
	b.custom_minimum_size = Vector2(0, 98)
	b.focus_mode = Control.FOCUS_ALL if reason == "" else Control.FOCUS_NONE
	b.disabled = reason != ""
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if reason == "" else Control.CURSOR_FORBIDDEN
	var tip_base := reason if reason != "" else "Join %s" % str(s.get("name", "host"))
	b.set_meta(&"tip_base", tip_base)
	b.tooltip_text = _row_tip(tip_base, s)
	var cuts := [0, FeStyle.CHAMFER_SMALL, 0, FeStyle.CHAMFER_SMALL]
	var pad := Vector4(0, 0, 0, 0)
	b.add_theme_stylebox_override("normal", FeStyle.box(Color(0.07, 0.07, 0.078, 0.72), FeStyle.LINE, 1, cuts, pad))
	b.add_theme_stylebox_override("hover", FeStyle.box(Color(0.13, 0.115, 0.08, 0.9), Color(FeStyle.GOLD, 0.7), 1, cuts, pad))
	b.add_theme_stylebox_override("pressed", FeStyle.box(Color(0.2, 0.17, 0.08, 0.95), FeStyle.GOLD_HOT, 2, cuts, pad))
	b.add_theme_stylebox_override("hover_pressed", FeStyle.box(Color(0.2, 0.17, 0.08, 0.95), FeStyle.GOLD_HOT, 2, cuts, pad))
	var fsb := FeStyle.box(Color(0.13, 0.115, 0.08, 0.9), FeStyle.GOLD_HOT, 2, cuts, pad)
	b.add_theme_stylebox_override("focus", fsb)
	b.add_theme_stylebox_override("disabled", FeStyle.box(Color(0.045, 0.045, 0.05, 0.55), Color(1, 1, 1, 0.05), 1, cuts, pad))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	b.add_child(row)
	var strip := ColorRect.new()
	strip.color = Color(stc, 0.9 if reason == "" else 0.45)
	strip.custom_minimum_size = Vector2(5, 0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(strip)
	row.add_child(_spacer(25))
	var dim_a := 1.0 if reason == "" else 0.5
	# host
	row.add_child(_cell2(str(s.get("name", "Host")), "%s : %d" % [str(s.get("ip", "")), int(s.get("port", FeApi.game_port()))],
		COLS[0], Color(FeStyle.TEXT, dim_a), 30))
	# mode
	var mi := _mode_info(_mode_id(s))
	var mode_cell := _cell2(mi[0], mi[1], COLS[1], Color(FeStyle.TEXT, dim_a), 26)
	row.add_child(mode_cell)
	# squad pips
	var n := int(s.get("n", 0))
	var mx := int(s.get("max", 5))
	var squad := Control.new()
	squad.custom_minimum_size = Vector2(COLS[2], 0)
	squad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	squad.draw.connect(func() -> void: _draw_squad(squad, n, mx, dim_a))
	row.add_child(squad)
	# ping (real RTT) or beacon-freshness bars when there is no probe — never fake ms
	var ping := int(s.get("ping", -1))
	var bars := signal_bars(_age_of(s))
	if ping < 0 and bars > 0:
		var sig_c := Control.new()
		sig_c.name = "Signal"
		sig_c.custom_minimum_size = Vector2(COLS[3], 0)
		sig_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sig_c.set_meta(&"bars", bars)
		sig_c.draw.connect(func() -> void: _draw_signal(sig_c, bars, dim_a))
		row.add_child(sig_c)
	else:
		var pl := FeStyle.label("—" if ping < 0 else "%d ms" % ping, 28, &"semibold", Color(FeStyle.ping_color(ping), dim_a))
		pl.custom_minimum_size = Vector2(COLS[3], 0)
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pl.size_flags_vertical = Control.SIZE_FILL
		pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pl)
	# status + reason / join affordance
	var sv := VBoxContainer.new()
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.alignment = BoxContainer.ALIGNMENT_CENTER
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_theme_constant_override("separation", 2)
	var sl := FeStyle.kicker(str(st[0]), 22, stc, 3)
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sl.custom_minimum_size = Vector2(60, 0)
	sv.add_child(sl)
	var sub := FeStyle.label(_short_reason(s) if reason != "" else "Waiting in lobby", 19, &"medium", FeStyle.TEXT_DIM if reason == "" else Color(stc, 0.85))
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.custom_minimum_size = Vector2(60, 0)
	sv.add_child(sub)
	row.add_child(sv)
	if reason == "":
		var arrow := Control.new()
		arrow.custom_minimum_size = Vector2(128, 0)
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.draw.connect(func() -> void: _draw_join_arrow(arrow, b))
		row.add_child(arrow)
		for sgn in [b.mouse_entered, b.mouse_exited, b.focus_entered, b.focus_exited]:
			(sgn as Signal).connect(arrow.queue_redraw)
		b.mouse_entered.connect(func() -> void: FeApi.ui_sound(&"hover"))
		b.focus_entered.connect(func() -> void: FeApi.ui_sound(&"hover"))
		var ip := str(s.get("ip", ""))
		var port := int(s.get("port", FeApi.game_port()))
		var hn := str(s.get("name", "Host"))
		b.pressed.connect(func() -> void:
			FeApi.ui_sound(&"click")
			join_requested.emit(ip, port, hn))
	else:
		row.add_child(_spacer(128))
	return b


func _spacer(w: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Beacon-freshness bars used when there is no RTT probe (ping < 0). 0 = unknown (no age_ms).
func signal_bars(age_ms: int) -> int:
	if age_ms < 0:
		return 0
	if age_ms < AGE_FRESH_MS:
		return 3
	if age_ms < AGE_OK_MS:
		return 2
	return 1


func _age_of(s: Dictionary) -> int:
	var v: Variant = s.get("age_ms", null)
	if v == null or not (v is int or v is float):
		return -1
	return maxi(0, int(v))


func _mode_id(s: Dictionary) -> String:
	var v: Variant = s.get("mode", "")
	if v == null:
		return ""
	return str(v).strip_edges().to_lower()


func _seen_text(s: Dictionary) -> String:
	var age := _age_of(s)
	if age < 0:
		return ""
	return "Last seen %.1f s ago" % (float(age) / 1000.0)


func _row_tip(base: String, s: Dictionary) -> String:
	var seen := _seen_text(s)
	return base if seen == "" else "%s\n%s" % [base, seen]


func _row_key(s: Dictionary) -> String:
	return "%s:%d" % [str(s.get("ip", "")), int(s.get("port", 0))]


## Same signature → rows unchanged; only refresh the "Last seen" tooltips in place.
func _refresh_seen(list: Array) -> void:
	var by_key := {}
	for e in list:
		if e is Dictionary:
			by_key[_row_key(e)] = e
	for b in row_buttons:
		if not is_instance_valid(b):
			continue
		var e: Variant = by_key.get(str(b.get_meta(&"key", "")), null)
		if e is Dictionary:
			b.tooltip_text = _row_tip(str(b.get_meta(&"tip_base", b.tooltip_text)), e)


func _draw_signal(c: Control, bars: int, a: float) -> void:
	var y := c.size.y * 0.5
	var col: Color = FeStyle.READY if bars >= 3 else (FeStyle.WARN if bars == 2 else FeStyle.ALERT)
	for i in 3:
		var h := 10.0 + 8.0 * float(i)
		var r := Rect2(float(i) * 11.0, y + 13.0 - h, 7.0, h)
		c.draw_rect(r, Color(col, a) if i < bars else Color(1, 1, 1, 0.13 * a))
	var f := FeStyle.tracked(&"semibold", 2)
	c.draw_string(f, Vector2(42, y + 7), str(SIGNAL_WORDS[clampi(bars, 0, 3)]), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(FeStyle.TEXT_DIM, a))


func _cell2(a: String, b: String, w: int, col: Color, size_a: int) -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(w, 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	var la := FeStyle.label(a, size_a, &"semibold", col)
	la.mouse_filter = Control.MOUSE_FILTER_IGNORE
	la.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	la.custom_minimum_size = Vector2(w - 24, 0)
	v.add_child(la)
	var lb := FeStyle.label(b, 19, &"medium", Color(FeStyle.TEXT_DIM, col.a))
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lb.custom_minimum_size = Vector2(w - 24, 0)
	v.add_child(lb)
	return v


func _draw_squad(c: Control, n: int, mx: int, a: float) -> void:
	var y := c.size.y * 0.5
	var x := 0.0
	for i in mx:
		var r := Rect2(x, y - 13, 14, 26)
		var filled := i < n
		var col := FeStyle.GOLD if filled else Color(1, 1, 1, 0.14)
		c.draw_colored_polygon(PackedVector2Array([r.position + Vector2(5, 0), Vector2(r.end.x, r.position.y),
			Vector2(r.end.x - 5, r.end.y), Vector2(r.position.x, r.end.y)]), Color(col, col.a * a))
		x += 18.0
	var f := FeStyle.tracked(&"semibold", 1)
	c.draw_string(f, Vector2(x + 12, y + 10), "%d/%d" % [n, mx], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(FeStyle.TEXT, a))


func _draw_join_arrow(c: Control, b: Button) -> void:
	var on := b.has_focus() or b.is_hovered()
	var col := FeStyle.GOLD_HOT if on else Color(FeStyle.GOLD, 0.45)
	var f := FeStyle.tracked(&"bold", 4)
	var y := c.size.y * 0.5
	c.draw_string(f, Vector2(0, y + 9), "JOIN", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, col)
	var ax := 86.0 + (8.0 if on else 0.0)
	c.draw_polyline(PackedVector2Array([Vector2(ax, y - 9), Vector2(ax + 9, y), Vector2(ax, y + 9)]), col, 3.0)
	c.draw_polyline(PackedVector2Array([Vector2(ax + 10, y - 9), Vector2(ax + 19, y), Vector2(ax + 10, y + 9)]), Color(col, 0.5), 3.0)


func _draw_scan_dot() -> void:
	var c := _scan_dot.size * 0.5
	var col := FeStyle.WARN if _listen_failed else FeStyle.READY
	var ph := fmod(_t, 1.4) / 1.4
	_scan_dot.draw_circle(c, 5.0, col)
	if not _listen_failed:
		_scan_dot.draw_arc(c, 5.0 + ph * 8.0, 0, TAU, 24, Color(col, 1.0 - ph), 2.0, true)


func _draw_radar() -> void:
	var c := _radar.size * 0.5
	var r := minf(c.x, c.y) - 4.0
	for k in 3:
		_radar.draw_arc(c, r * (k + 1) / 3.0, 0, TAU, 64, Color(FeStyle.GOLD, 0.18), 1.5, true)
	_radar.draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(FeStyle.GOLD, 0.1), 1.0)
	_radar.draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(FeStyle.GOLD, 0.1), 1.0)
	var a := _t * 1.6
	for i in 12:
		var aa := a - i * 0.05
		_radar.draw_line(c, c + Vector2(cos(aa), sin(aa)) * r, Color(FeStyle.GOLD_HOT, 0.5 * (1.0 - i / 12.0)), 2.0, true)
	_radar.draw_circle(c, 4.0, FeStyle.GOLD_HOT)


func focus_default() -> void:
	for b in row_buttons:
		if not b.disabled and b.focus_mode != Control.FOCUS_NONE:
			b.grab_focus()
			return
	if refresh_btn != null:
		refresh_btn.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_R:
		manual_refresh()
		get_viewport().set_input_as_handled()
