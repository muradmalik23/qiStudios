extends Control
## BOILER DOWN title screen / front-end (FRONTEND_SPEC.md "FrontEnd.tscn (title)").
## Animated campus backdrop + logo intro (< 1.2 s, any key skips), left menu PLAY / SETTINGS /
## QUIT, callsign chip, PLAY panel with HOST / BROWSE LAN / JOIN BY IP, connecting overlay,
## quit confirm, toasts. All engine/network access goes through FeApi (guarded).
## Keyboard: Enter activates, Tab / arrows move focus, Esc backs out, Q / E switch tabs, R refresh.

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeApi := preload("res://ui/frontend/FeApi.gd")
const FeButton := preload("res://ui/frontend/FeButton.gd")
const Toasts := preload("res://ui/frontend/Toasts.gd")
const TitleBackdrop := preload("res://ui/frontend/TitleBackdrop.gd")
const HostPanel := preload("res://ui/frontend/HostPanel.gd")
const ServerBrowser := preload("res://ui/frontend/ServerBrowser.gd")

const VERSION_TAG := "BOILER DOWN  ·  v0.9 PvE LAN PREVIEW"
const INTRO_SEC := 1.1
const CONNECT_TIMEOUT_SEC := 15.0
const TAB_IDS: Array[StringName] = [&"host", &"browse", &"join"]
const TIPS := [
	"Negotiating with the router. It went to IU, so be patient.",
	"Tip: downed squadmates can be revived. Leaving them is a choice.",
	"Robots hate weakpoints. Aim for the glowy bits.",
	"Tip: the host's IP is shown at the top of their lobby.",
]

var backdrop: Control
var logo: Control
var menu_box: VBoxContainer
var play_btn: Button
var settings_btn: Button
var quit_btn: Button
var name_edit: LineEdit
var avatar: Control
var profile_chip: Control
var intel_card: Control
var footer: Control
var play_panel: PanelContainer
var tab_buttons: Dictionary = {}
var pages: Dictionary = {}
var host_panel: VBoxContainer
var browser: VBoxContainer
var ip_edit: LineEdit
var join_btn: Button
var join_error: Label
var last_ip_btn: Button
var connecting: Control
var connecting_label: Label
var connecting_time: Label
var connecting_tip: Label
var cancel_btn: Button
var spinner: Control
var quit_confirm: Control
var quit_yes: Button
var quit_no: Button
var toasts: Control
var current_tab: StringName = &"host"

var _intro_t: float = 0.0
var _intro_done: bool = false
var _t: float = 0.0
var _is_connecting: bool = false
var _connect_ip: String = ""
var _connect_t: float = 0.0
var _connect_from_browser: bool = false
var _demo: bool = false
var _leaving: bool = false
var _name_before: String = ""
var _tab_group := ButtonGroup.new()
var _panel_tw: Tween
var _play_open: bool = false


func _ready() -> void:
	theme = FeStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	FeApi.music(&"menu")
	var n := FeApi.net()
	FeApi.connect_safe(n, &"connection_succeeded", _on_connection_succeeded)
	FeApi.connect_safe(n, &"connection_failed", _on_connection_failed)
	FeApi.connect_safe(n, &"session_ended", _on_session_ended)
	FeApi.connect_safe(FeApi.settings(), &"menu_closed", _on_settings_closed)
	play_btn.grab_focus.call_deferred()
	_start_intro()


func _exit_tree() -> void:
	var n := FeApi.net()
	FeApi.disconnect_safe(n, &"connection_succeeded", _on_connection_succeeded)
	FeApi.disconnect_safe(n, &"connection_failed", _on_connection_failed)
	FeApi.disconnect_safe(n, &"session_ended", _on_session_ended)
	FeApi.disconnect_safe(FeApi.settings(), &"menu_closed", _on_settings_closed)


# ================================================================== build
func _build() -> void:
	backdrop = TitleBackdrop.new()
	backdrop.name = "Backdrop"
	add_child(backdrop)
	add_child(_grad_rect("ShadeLeft", Vector2(0, 0.5), Vector2(1, 0.5),
		PackedFloat32Array([0.0, 0.30, 0.50]), PackedColorArray([Color(0, 0, 0, 0.90), Color(0, 0, 0, 0.72), Color(0, 0, 0, 0)])))
	add_child(_grad_rect("ShadeBottom", Vector2(0.5, 1), Vector2(0.5, 0),
		PackedFloat32Array([0.0, 0.16, 0.38]), PackedColorArray([Color(0, 0, 0, 0.7), Color(0, 0, 0, 0.3), Color(0, 0, 0, 0)])))
	add_child(_grad_rect("ShadeTop", Vector2(0.5, 0), Vector2(0.5, 1),
		PackedFloat32Array([0.0, 0.16]), PackedColorArray([Color(0, 0, 0, 0.5), Color(0, 0, 0, 0)])))
	logo = Control.new()
	logo.name = "Logo"
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.position = Vector2(120, 110)
	logo.size = Vector2(900, 420)
	logo.draw.connect(_draw_logo)
	add_child(logo)
	_build_menu()
	_build_profile_chip()
	_build_footer()
	_build_intel()
	_build_play_panel()
	_build_connecting()
	_build_quit_confirm()
	toasts = Toasts.new()
	toasts.name = "Toasts"
	add_child(toasts)


func _grad_rect(n: String, from: Vector2, to: Vector2, stops: PackedFloat32Array, cols: PackedColorArray) -> TextureRect:
	var g := Gradient.new()
	g.offsets = stops
	g.colors = cols
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = from
	gt.fill_to = to
	gt.width = 256
	gt.height = 256
	var tr := TextureRect.new()
	tr.name = n
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return tr


func _build_menu() -> void:
	menu_box = VBoxContainer.new()
	menu_box.name = "Menu"
	menu_box.anchor_left = 0.0
	menu_box.anchor_right = 0.0
	menu_box.anchor_top = 1.0
	menu_box.anchor_bottom = 1.0
	menu_box.offset_left = 104
	menu_box.offset_right = 860
	menu_box.offset_top = -700
	menu_box.offset_bottom = -200
	menu_box.alignment = BoxContainer.ALIGNMENT_END
	menu_box.add_theme_constant_override("separation", 22)
	add_child(menu_box)
	play_btn = _menu_btn("PLAY", "Deploy to campus · host, browse or join", "PlayButton")
	settings_btn = _menu_btn("SETTINGS", "Tweak your sens. Blame it anyway.", "SettingsButton")
	quit_btn = _menu_btn("QUIT", "Clock out of the night shift", "QuitButton")
	play_btn.pressed.connect(func() -> void: open_play(current_tab))
	settings_btn.pressed.connect(_on_settings)
	quit_btn.pressed.connect(_show_quit_confirm)
	quit_btn.click_sound = &"back"


func _menu_btn(caption: String, sub: String, n: String) -> Button:
	var b: Button = FeButton.new()
	b.sublabel = sub
	b.setup(caption, &"menu", 84)
	b.name = n
	b.custom_minimum_size = Vector2(640, 0)
	menu_box.add_child(b)
	return b


func _build_profile_chip() -> void:
	var chip := PanelContainer.new()
	chip.name = "ProfileChip"
	profile_chip = chip
	chip.anchor_left = 1.0
	chip.anchor_right = 1.0
	chip.offset_right = -64
	chip.offset_left = -700
	chip.offset_top = 56
	chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	chip.add_theme_stylebox_override("panel", FeStyle.box(Color(0.035, 0.035, 0.04, 0.95), FeStyle.LINE_STRONG, 1,
		[0, FeStyle.CHAMFER, 0, FeStyle.CHAMFER], Vector4(14, 12, 28, 12)))
	add_child(chip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	chip.add_child(row)
	avatar = Control.new()
	avatar.name = "Avatar"
	avatar.custom_minimum_size = Vector2(76, 76)
	avatar.draw.connect(_draw_avatar)
	row.add_child(avatar)
	var nv := VBoxContainer.new()
	nv.alignment = BoxContainer.ALIGNMENT_CENTER
	nv.add_theme_constant_override("separation", 0)
	row.add_child(nv)
	nv.add_child(FeStyle.kicker("CALLSIGN  ·  CLICK TO EDIT", 15, FeStyle.TEXT_MUTED, 3))
	name_edit = LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.max_length = 16
	name_edit.placeholder_text = "Enter callsign"
	name_edit.text = FeApi.player_name() if FeApi.has_custom_name() else ""
	name_edit.custom_minimum_size = Vector2(300, 48)
	name_edit.add_theme_font_override("font", FeStyle.tracked(&"bold", 2))
	name_edit.add_theme_font_size_override("font_size", 34)
	var e := FeStyle.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, [0, 0, 0, 0], Vector4(0, 2, 0, 4))
	var fo := FeStyle.box(Color(1, 1, 1, 0.04), FeStyle.GOLD_HOT, 0, [0, 0, 0, 0], Vector4(0, 2, 0, 4))
	fo.border_width_bottom = 2
	name_edit.add_theme_stylebox_override("normal", e)
	name_edit.add_theme_stylebox_override("focus", fo)
	name_edit.text_submitted.connect(func(_t2: String) -> void:
		_commit_name()
		play_btn.grab_focus())
	name_edit.focus_entered.connect(func() -> void: _name_before = name_edit.text)
	name_edit.focus_exited.connect(_commit_name)
	name_edit.text_changed.connect(func(_t2: String) -> void: avatar.queue_redraw())
	nv.add_child(name_edit)
	var sep := ColorRect.new()
	sep.color = FeStyle.LINE_STRONG
	sep.custom_minimum_size = Vector2(1, 56)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sep)
	var iv := VBoxContainer.new()
	iv.alignment = BoxContainer.ALIGNMENT_CENTER
	iv.add_theme_constant_override("separation", 4)
	row.add_child(iv)
	iv.add_child(FeStyle.kicker("YOUR LAN ADDRESS", 15, FeStyle.TEXT_MUTED, 3))
	var ipl := FeStyle.label(FeApi.local_ips()[0], 26, &"semibold", FeStyle.TEXT)
	ipl.name = "LocalIp"
	iv.add_child(ipl)


func _draw_avatar() -> void:
	var r := Rect2(Vector2.ZERO, avatar.size)
	var c := 12.0
	var poly := PackedVector2Array([r.position + Vector2(c, 0), Vector2(r.end.x, 0), Vector2(r.end.x, r.end.y - c),
		Vector2(r.end.x - c, r.end.y), Vector2(0, r.end.y), Vector2(0, c)])
	avatar.draw_colored_polygon(poly, FeStyle.GOLD_HOT)
	var inner := PackedVector2Array()
	for p in poly:
		inner.append(r.get_center() + (p - r.get_center()) * 0.86)
	inner.append(inner[0])
	avatar.draw_polyline(inner, Color(0, 0, 0, 0.35), 1.5)
	var nm := name_edit.text.strip_edges() if name_edit != null else ""
	var ch := nm.left(1).to_upper() if nm != "" else "?"
	var f := FeStyle.font(&"bold")
	var fs := 44
	var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	avatar.draw_string(f, Vector2((r.size.x - w) * 0.5, r.size.y * 0.5 + fs * 0.36), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, FeStyle.BLACK)


func _build_footer() -> void:
	footer = HBoxContainer.new()
	footer.name = "Footer"
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_left = 120
	footer.offset_top = -112
	footer.offset_bottom = -64
	footer.offset_right = 1400
	footer.add_theme_constant_override("separation", 28)
	add_child(footer)
	_set_footer(false)
	var ver := FeStyle.kicker(VERSION_TAG, 16, FeStyle.TEXT_MUTED, 4)
	ver.name = "Version"
	ver.anchor_left = 1.0
	ver.anchor_right = 1.0
	ver.anchor_top = 1.0
	ver.anchor_bottom = 1.0
	ver.offset_left = -900
	ver.offset_right = -64
	ver.offset_top = -100
	ver.offset_bottom = -72
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ver)


## Context-sensitive footer hints: only keys that work on the current screen.
func _set_footer(play: bool) -> void:
	if footer == null:
		return
	for ch in footer.get_children():
		footer.remove_child(ch)
		ch.queue_free()
	var pairs := [["ENTER", "SELECT"], ["ESC", "BACK"], ["TAB", "NEXT"], ["Q / E", "SWITCH TAB"]] if play \
		else [["ENTER", "SELECT"], ["ARROWS", "NAVIGATE"]]
	for pair in pairs:
		footer.add_child(FeStyle.keycap(pair[0], pair[1]))


func _build_intel() -> void:
	var card := PanelContainer.new()
	card.name = "IntelCard"
	intel_card = card
	card.anchor_left = 1.0
	card.anchor_right = 1.0
	card.anchor_top = 1.0
	card.anchor_bottom = 1.0
	card.offset_left = -700
	card.offset_right = -64
	card.offset_bottom = -140
	card.offset_top = -400
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.add_theme_stylebox_override("panel", FeStyle.box(Color(0.03, 0.03, 0.035, 0.95), FeStyle.LINE_STRONG, 1,
		[FeStyle.CHAMFER, 0, FeStyle.CHAMFER, 0], Vector4(30, 24, 30, 26)))
	add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	var dot := ColorRect.new()
	dot.color = FeStyle.ALERT
	dot.custom_minimum_size = Vector2(10, 10)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(dot)
	top.add_child(FeStyle.kicker("FIELD REPORT", 18, FeStyle.ALERT, 5))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	top.add_child(FeStyle.kicker("SECTOR 01 · NIGHTFALL", 16, FeStyle.TEXT_MUTED, 3))
	var t := FeStyle.label("Robots hold the Engineering Mall.", 32, &"bold", FeStyle.TEXT)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var b := FeStyle.label("The Bell Tower is still ringing, which is either a good sign or a very bad one. Dining courts closed until further notice. Bring a sledge.", 22, &"medium", FeStyle.TEXT_DIM)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(b)
	v.add_child(_gap(4))
	var threat := HBoxContainer.new()
	threat.add_theme_constant_override("separation", 6)
	v.add_child(threat)
	threat.add_child(FeStyle.kicker("THREAT", 16, FeStyle.TEXT_MUTED, 4))
	threat.add_child(_gap_w(8))
	for i in 5:
		var seg := ColorRect.new()
		seg.color = FeStyle.ALERT if i < 4 else Color(1, 1, 1, 0.12)
		seg.custom_minimum_size = Vector2(44, 8)
		seg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		threat.add_child(seg)
	threat.add_child(_gap_w(8))
	threat.add_child(FeStyle.kicker("SEVERE", 16, FeStyle.ALERT, 4))


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _gap_w(w: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _build_play_panel() -> void:
	play_panel = PanelContainer.new()
	play_panel.name = "PlayPanel"
	play_panel.visible = false
	play_panel.anchor_left = 1.0
	play_panel.anchor_right = 1.0
	play_panel.anchor_top = 0.0
	play_panel.anchor_bottom = 1.0
	play_panel.offset_left = -1600
	play_panel.offset_right = -64
	play_panel.offset_top = 196
	play_panel.offset_bottom = -150
	var sb := FeStyle.box(Color(0.03, 0.03, 0.036, 0.98), FeStyle.LINE_STRONG, 1,
		[FeStyle.CHAMFER * 2, 0, FeStyle.CHAMFER * 2, 0], Vector4(52, 40, 52, 40))
	sb.border_width_top = 2
	sb.border_color = Color(FeStyle.GOLD, 0.45)
	play_panel.add_theme_stylebox_override("panel", sb)
	add_child(play_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	play_panel.add_child(v)
	# header
	var head := HBoxContainer.new()
	v.add_child(head)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	hv.add_child(FeStyle.kicker("DEPLOY  //  LAN CO-OP  ·  1-5 PLAYERS", 18, FeStyle.GOLD, 5))
	hv.add_child(FeStyle.heading("Clock in", 64, FeStyle.TEXT))
	var close := FeButton.new().setup("BACK", &"ghost", 20)
	close.name = "PanelBack"
	close.hint = "ESC"
	close.click_sound = &"back"
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(func() -> void: close_play())
	head.add_child(close)
	v.add_child(_gap(22))
	# tabs
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 6)
	v.add_child(tabs)
	var captions := {&"host": "HOST", &"browse": "BROWSE LAN", &"join": "JOIN BY IP"}
	var i := 1
	for id in TAB_IDS:
		var tb := _tab_btn("%02d   %s" % [i, captions[id]], id)
		tabs.add_child(tb)
		tab_buttons[id] = tb
		i += 1
	var tsp := Control.new()
	tsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(tsp)
	var qe := FeStyle.kicker("Q / E  SWITCH", 16, FeStyle.TEXT_MUTED, 3)
	qe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs.add_child(qe)
	v.add_child(FeStyle.hairline(FeStyle.LINE_STRONG))
	v.add_child(_gap(32))
	# pages
	var stack := Control.new()
	stack.name = "Pages"
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(stack)
	host_panel = HostPanel.new()
	host_panel.name = "HostPanel"
	host_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host_panel.host_requested.connect(_on_host_requested)
	host_panel.solo_requested.connect(_on_solo_requested)
	stack.add_child(host_panel)
	pages[&"host"] = host_panel
	browser = ServerBrowser.new()
	browser.name = "ServerBrowser"
	browser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	browser.join_requested.connect(func(ip: String, _port: int, _hn: String) -> void: join_ip(ip, true))
	browser.join_by_ip_requested.connect(func() -> void: select_tab(&"join"))
	stack.add_child(browser)
	pages[&"browse"] = browser
	var jp := _build_join_page()
	jp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(jp)
	pages[&"join"] = jp


func _tab_btn(caption: String, id: StringName) -> Button:
	var b := Button.new()
	b.name = "Tab_%s" % id
	b.text = caption
	b.toggle_mode = true
	b.button_group = _tab_group
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0, 76)
	b.add_theme_font_override("font", FeStyle.tracked(&"semibold", 4))
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", FeStyle.TEXT_DIM)
	b.add_theme_color_override("font_hover_color", FeStyle.TEXT)
	b.add_theme_color_override("font_focus_color", FeStyle.TEXT)
	b.add_theme_color_override("font_pressed_color", FeStyle.GOLD_HOT)
	b.add_theme_color_override("font_hover_pressed_color", FeStyle.GOLD_HOT)
	var pad := Vector4(30, 14, 30, 14)
	var none := [0, 0, 0, 0]
	b.add_theme_stylebox_override("normal", FeStyle.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, none, pad))
	b.add_theme_stylebox_override("hover", FeStyle.box(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 0, none, pad))
	var sel := FeStyle.box(Color(FeStyle.GOLD.r, FeStyle.GOLD.g, FeStyle.GOLD.b, 0.10), FeStyle.GOLD_HOT, 0, none, pad)
	sel.border_width_bottom = 4
	b.add_theme_stylebox_override("pressed", sel)
	b.add_theme_stylebox_override("hover_pressed", sel)
	b.add_theme_stylebox_override("focus", FeStyle.box(Color(0, 0, 0, 0), Color(FeStyle.TEXT, 0.85), 2, none, pad))
	b.pressed.connect(func() -> void:
		FeApi.ui_sound(&"tab")
		select_tab(id))
	b.mouse_entered.connect(func() -> void: FeApi.ui_sound(&"hover"))
	return b


func _build_join_page() -> Control:
	var page := VBoxContainer.new()
	page.name = "JoinPage"
	page.add_theme_constant_override("separation", 0)
	var sec := HBoxContainer.new()
	sec.add_theme_constant_override("separation", 14)
	var bar := ColorRect.new()
	bar.color = FeStyle.GOLD_HOT
	bar.custom_minimum_size = Vector2(4, 22)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sec.add_child(bar)
	sec.add_child(FeStyle.kicker("DIRECT CONNECT", 22, FeStyle.GOLD, 5))
	page.add_child(sec)
	page.add_child(_gap(14))
	page.add_child(FeStyle.label("Type the address shown at the top of your host's lobby.", 26, &"medium", FeStyle.TEXT_DIM))
	page.add_child(_gap(26))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	page.add_child(row)
	var field := PanelContainer.new()
	field.add_theme_stylebox_override("panel", FeStyle.box(Color(0, 0, 0, 0.5), FeStyle.LINE_STRONG, 1,
		[0, FeStyle.CHAMFER, 0, FeStyle.CHAMFER], Vector4(26, 0, 26, 0)))
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	var fh := HBoxContainer.new()
	fh.add_theme_constant_override("separation", 12)
	field.add_child(fh)
	var ipk := FeStyle.kicker("IP", 20, FeStyle.GOLD, 4)
	ipk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fh.add_child(ipk)
	ip_edit = LineEdit.new()
	ip_edit.name = "IpEdit"
	ip_edit.text = FeApi.last_ip()
	ip_edit.placeholder_text = "192.168.1.42"
	ip_edit.max_length = 64
	ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_edit.custom_minimum_size = Vector2(0, 96)
	ip_edit.add_theme_font_override("font", FeStyle.tracked(&"semibold", 3))
	ip_edit.add_theme_font_size_override("font_size", 46)
	var e := FeStyle.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, [0, 0, 0, 0], Vector4(6, 0, 6, 0))
	var fo := FeStyle.box(Color(0, 0, 0, 0), FeStyle.GOLD_HOT, 0, [0, 0, 0, 0], Vector4(6, 0, 6, 0))
	fo.border_width_bottom = 3
	ip_edit.add_theme_stylebox_override("normal", e)
	ip_edit.add_theme_stylebox_override("focus", fo)
	ip_edit.text_submitted.connect(func(t: String) -> void: join_ip(t, false))
	ip_edit.text_changed.connect(func(_t2: String) -> void: _set_join_error(""))
	fh.add_child(ip_edit)
	var port := FeStyle.label(": %d" % FeApi.game_port(), 32, &"semibold", FeStyle.TEXT_MUTED)
	port.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fh.add_child(port)
	join_btn = FeButton.new().setup("JOIN", &"primary", 34)
	join_btn.name = "JoinButton"
	join_btn.custom_minimum_size = Vector2(300, 96)
	join_btn.click_sound = &"confirm"
	join_btn.pressed.connect(func() -> void: join_ip(ip_edit.text, false))
	row.add_child(join_btn)
	page.add_child(_gap(12))
	join_error = FeStyle.label("", 24, &"semibold", FeStyle.ALERT)
	join_error.name = "JoinError"
	join_error.custom_minimum_size = Vector2(0, 34)
	page.add_child(join_error)
	page.add_child(_gap(18))
	# quick fill
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 14)
	page.add_child(qrow)
	var qk := FeStyle.kicker("QUICK FILL", 18, FeStyle.TEXT_MUTED, 4)
	qk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	qrow.add_child(qk)
	last_ip_btn = FeButton.new().setup("LAST USED  ·  %s" % FeApi.last_ip(), &"secondary", 20)
	last_ip_btn.name = "LastIpButton"
	last_ip_btn.pressed.connect(func() -> void:
		ip_edit.text = FeApi.last_ip()
		ip_edit.grab_focus()
		ip_edit.caret_column = ip_edit.text.length())
	qrow.add_child(last_ip_btn)
	var lo := FeButton.new().setup("THIS PC  ·  127.0.0.1", &"secondary", 20)
	lo.name = "LocalhostButton"
	lo.pressed.connect(func() -> void:
		ip_edit.text = "127.0.0.1"
		ip_edit.grab_focus()
		ip_edit.caret_column = ip_edit.text.length())
	qrow.add_child(lo)
	page.add_child(_gap(64))
	# how it works: three numbered steps so the page reads as a guided flow
	var hk := FeStyle.kicker("HOW SQUADS LINK UP", 18, FeStyle.TEXT_MUTED, 4)
	page.add_child(hk)
	page.add_child(_gap(16))
	var steps := HBoxContainer.new()
	steps.name = "Steps"
	steps.add_theme_constant_override("separation", 0)
	page.add_child(steps)
	var sdata := [
		["01", "HOST CLOCKS IN", "One player opens PLAY / HOST and starts a lobby."],
		["02", "READ THE ADDRESS", "Their LAN address sits at the top of the lobby screen."],
		["03", "TYPE IT HERE", "Enter it above. Squads of up to five, no port fiddling."],
	]
	for i in sdata.size():
		steps.add_child(_step_tile(sdata[i][0], sdata[i][1], sdata[i][2], i < sdata.size() - 1))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer)
	# info cards
	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 18)
	page.add_child(info)
	info.add_child(_info_card("HOSTING INSTEAD?", "Your LAN address is %s. Share it with your squad, then press HOST." % FeApi.local_ips()[0], FeStyle.GOLD))
	info.add_child(_info_card("CAN'T CONNECT?", "Same Wi-Fi or LAN? Is the host's copy allowed through Windows Firewall on Private networks (UDP %d)?" % FeApi.game_port(), FeStyle.WARN))
	return page


func _step_tile(num: String, title: String, body: String, arrow: bool) -> Control:
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 20)
	var n := FeStyle.label(num, 64, &"bold", Color(FeStyle.GOLD, 0.35))
	n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(n)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	h.add_child(v)
	v.add_child(_gap(10))
	v.add_child(FeStyle.kicker(title, 20, FeStyle.TEXT, 4))
	var l := FeStyle.label(body, 21, &"medium", FeStyle.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(200, 0)
	v.add_child(l)
	if arrow:
		var a := Control.new()
		a.custom_minimum_size = Vector2(56, 0)
		a.draw.connect(func() -> void:
			var y := 40.0
			a.draw_line(Vector2(8, y), Vector2(40, y), Color(FeStyle.GOLD, 0.35), 2.0)
			a.draw_polyline(PackedVector2Array([Vector2(32, y - 8), Vector2(40, y), Vector2(32, y + 8)]), Color(FeStyle.GOLD, 0.35), 2.0))
		h.add_child(a)
	return h


func _info_card(title: String, body: String, accent: Color) -> Control:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := FeStyle.box(Color(1, 1, 1, 0.03), FeStyle.LINE, 1, [0, 0, FeStyle.CHAMFER_SMALL, 0], Vector4(26, 20, 26, 22))
	sb.border_width_left = 3
	sb.border_color = Color(accent, 0.7)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(FeStyle.kicker(title, 18, accent, 4))
	var l := FeStyle.label(body, 22, &"medium", FeStyle.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(300, 0)
	v.add_child(l)
	return p


func _build_connecting() -> void:
	connecting = Control.new()
	connecting.name = "Connecting"
	connecting.visible = false
	connecting.mouse_filter = Control.MOUSE_FILTER_STOP
	connecting.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(connecting)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.66)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	connecting.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	connecting.add_child(cc)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(900, 0)
	var sb := FeStyle.box(Color(0.03, 0.03, 0.036, 0.96), Color(FeStyle.GOLD, 0.5), 1,
		[FeStyle.CHAMFER * 2, 0, FeStyle.CHAMFER * 2, 0], Vector4(56, 48, 56, 44))
	sb.border_width_top = 3
	sb.border_color = FeStyle.GOLD_HOT
	card.add_theme_stylebox_override("panel", sb)
	cc.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)
	spinner = Control.new()
	spinner.custom_minimum_size = Vector2(120, 120)
	spinner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	spinner.draw.connect(_draw_spinner)
	v.add_child(spinner)
	v.add_child(_gap(8))
	var k := FeStyle.kicker("ESTABLISHING UPLINK", 18, FeStyle.GOLD, 6)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(k)
	var h := FeStyle.heading("Connecting", 68, FeStyle.TEXT)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	connecting_label = FeStyle.label("", 30, &"semibold", FeStyle.TEXT_DIM)
	connecting_label.name = "ConnectingTarget"
	connecting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(connecting_label)
	connecting_time = FeStyle.kicker("00:00", 22, FeStyle.TEXT_MUTED, 4)
	connecting_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(connecting_time)
	v.add_child(_gap(10))
	v.add_child(FeStyle.hairline(FeStyle.LINE))
	v.add_child(_gap(6))
	connecting_tip = FeStyle.label("", 22, &"medium", FeStyle.TEXT_DIM)
	connecting_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	connecting_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(connecting_tip)
	v.add_child(_gap(14))
	cancel_btn = FeButton.new().setup("CANCEL", &"secondary", 26)
	cancel_btn.name = "CancelConnect"
	cancel_btn.hint = "ESC"
	cancel_btn.click_sound = &"back"
	cancel_btn.custom_minimum_size = Vector2(340, 80)
	cancel_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel_btn.pressed.connect(cancel_connect)
	v.add_child(cancel_btn)


func _draw_spinner() -> void:
	var c := spinner.size * 0.5
	var r := 46.0
	var a := _connect_t * 3.2
	spinner.draw_arc(c, r, 0, TAU, 64, Color(1, 1, 1, 0.08), 6.0, true)
	for i in 3:
		var s := a + i * TAU / 3.0
		spinner.draw_arc(c, r, s, s + 0.9, 24, FeStyle.GOLD_HOT, 6.0, true)
	var r2 := 28.0
	spinner.draw_arc(c, r2, -a * 0.7, -a * 0.7 + 2.4, 24, Color(FeStyle.GOLD, 0.5), 3.0, true)
	# rivet ring
	for i in 8:
		var aa := i * TAU / 8.0 + a * 0.1
		spinner.draw_circle(c + Vector2(cos(aa), sin(aa)) * (r + 14.0), 2.0, Color(FeStyle.GOLD, 0.35))


func _build_quit_confirm() -> void:
	quit_confirm = Control.new()
	quit_confirm.name = "QuitConfirm"
	quit_confirm.visible = false
	quit_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	quit_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(quit_confirm)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.62)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	quit_confirm.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	quit_confirm.add_child(cc)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(820, 0)
	var sb := FeStyle.box(Color(0.03, 0.03, 0.036, 0.96), FeStyle.LINE_STRONG, 1,
		[FeStyle.CHAMFER * 2, 0, FeStyle.CHAMFER * 2, 0], Vector4(56, 44, 56, 44))
	sb.border_width_top = 3
	sb.border_color = FeStyle.ALERT
	card.add_theme_stylebox_override("panel", sb)
	cc.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	v.add_child(FeStyle.kicker("END OF SHIFT", 18, FeStyle.ALERT, 6))
	v.add_child(FeStyle.heading("Clock out?", 64, FeStyle.TEXT))
	var body := FeStyle.label("The robots will still be here tomorrow. So will your 8 AM.", 26, &"medium", FeStyle.TEXT_DIM)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(body)
	v.add_child(_gap(22))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)
	quit_no = FeButton.new().setup("STAY", &"secondary", 26)
	quit_no.name = "QuitNo"
	quit_no.hint = "ESC"
	quit_no.click_sound = &"back"
	quit_no.custom_minimum_size = Vector2(260, 80)
	quit_no.pressed.connect(_hide_quit_confirm)
	row.add_child(quit_no)
	quit_yes = FeButton.new().setup("QUIT GAME", &"danger", 26)
	quit_yes.name = "QuitYes"
	quit_yes.custom_minimum_size = Vector2(300, 80)
	quit_yes.pressed.connect(func() -> void:
		if not _demo:
			get_tree().quit())
	row.add_child(quit_yes)


# ================================================================== logo + intro
func _start_intro() -> void:
	_intro_t = 0.0
	_intro_done = false
	menu_box.modulate.a = 0.0
	profile_chip.modulate.a = 0.0
	intel_card.modulate.a = 0.0
	footer.modulate.a = 0.0


func _finish_intro() -> void:
	_intro_t = INTRO_SEC
	_intro_done = true
	_apply_intro()


func _apply_intro() -> void:
	var p := clampf(_intro_t / INTRO_SEC, 0.0, 1.0)
	var m := _ease(_seg(p, 0.45, 1.0))
	if not _play_open:
		menu_box.modulate.a = m
		menu_box.offset_left = 104 - 40.0 * (1.0 - m)
	profile_chip.modulate.a = _seg(p, 0.5, 0.95)
	footer.modulate.a = _seg(p, 0.6, 1.0)
	if play_panel == null or not play_panel.visible:
		intel_card.modulate.a = _seg(p, 0.65, 1.0)
	logo.queue_redraw()


static func _seg(p: float, a: float, b: float) -> float:
	return clampf((p - a) / (b - a), 0.0, 1.0)


static func _ease(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


func _draw_logo() -> void:
	var p := clampf(_intro_t / INTRO_SEC, 0.0, 1.0)
	var f := FeStyle.tracked(&"bold", 4)
	var fs := 184
	var cap := fs * 0.70
	# kicker line
	var a0 := _ease(_seg(p, 0.0, 0.35))
	var kf := FeStyle.tracked(&"semibold", 6)
	logo.draw_rect(Rect2(0, 12, 56 * a0, 3), FeStyle.GOLD_HOT)
	logo.draw_string(kf, Vector2(76, 22), "A BOILERMAKER DEFENSE INITIATIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(FeStyle.GOLD, a0))
	# BOILER (gold with a hard black drop)
	var a1 := _ease(_seg(p, 0.08, 0.55))
	var y1 := 52.0 + cap
	var x1 := -48.0 * (1.0 - a1)
	logo.draw_string(f, Vector2(x1 + 8, y1 + 8), "BOILER", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9 * a1))
	logo.draw_string(f, Vector2(x1, y1), "BOILER", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(FeStyle.GOLD, a1))
	var bw := f.get_string_size("BOILER", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	# DOWN on a Rush Gold slab
	var a2 := _ease(_seg(p, 0.30, 0.78))
	var dw := f.get_string_size("DOWN", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var slab_y := y1 + 30.0
	var slab_h := cap + 52.0
	var slab_w := (dw + 52.0) * a2
	if slab_w > 2.0:
		var poly := _chamfer(Rect2(0, slab_y, slab_w, slab_h), 22.0)
		logo.draw_colored_polygon(_offset_poly(poly, Vector2(8, 8)), Color(0, 0, 0, 0.75 * a2))
		logo.draw_colored_polygon(poly, FeStyle.GOLD_HOT)
		var ta := _seg(p, 0.55, 0.85)
		logo.draw_string(f, Vector2(24, slab_y + (slab_h + cap) * 0.5), "DOWN", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(FeStyle.BLACK, ta))
		# glint
		var gp := fmod(_t - 4.0, 9.0) / 0.7
		if _intro_done and not _demo and _t > 4.0 and gp < 1.0:
			var gx := -80.0 + (slab_w + 160.0) * gp
			var band := PackedVector2Array([Vector2(gx, slab_y), Vector2(gx + 40, slab_y), Vector2(gx - 20, slab_y + slab_h), Vector2(gx - 60, slab_y + slab_h)])
			for cp in Geometry2D.intersect_polygons(poly, band):
				logo.draw_colored_polygon(cp, Color(1, 1, 1, 0.35))
	# hazard stripes + stamp to the right of the slab, flush with BOILER
	var hx0 := dw + 52.0 + 22.0
	var hx1 := bw
	var a3 := _seg(p, 0.55, 0.9)
	if hx1 - hx0 > 40.0 and a3 > 0.0:
		var hy := slab_y + slab_h - 28.0
		var hr := Rect2(hx0, hy, (hx1 - hx0) * a3, 28.0)
		logo.draw_rect(hr, Color(0, 0, 0, 0.6))
		var sx := hx0 - 28.0
		var stripes := PackedVector2Array([hr.position, Vector2(hr.end.x, hr.position.y), hr.end, Vector2(hr.position.x, hr.end.y)])
		while sx < hr.end.x:
			var st := PackedVector2Array([Vector2(sx + 14, hy), Vector2(sx + 28, hy), Vector2(sx + 14, hy + 28), Vector2(sx, hy + 28)])
			for cp in Geometry2D.intersect_polygons(stripes, st):
				logo.draw_colored_polygon(cp, Color(FeStyle.GOLD_HOT, 0.9))
			sx += 28.0
		var sf := FeStyle.tracked(&"semibold", 4)
		logo.draw_string(sf, Vector2(hx0, slab_y + 26), "EST. 2026", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(FeStyle.TEXT_DIM, a3))
		logo.draw_string(sf, Vector2(hx0, slab_y + 52), "WEST LAFAYETTE, IN", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(FeStyle.TEXT_MUTED, a3))
	# subtitle
	var a4 := _ease(_seg(p, 0.6, 1.0))
	var sy := slab_y + slab_h + 62.0
	logo.draw_rect(Rect2(0, sy - 24, 6, 30), Color(FeStyle.GOLD_HOT, a4))
	logo.draw_string(FeStyle.tracked(&"semibold", 11), Vector2(26 - 20.0 * (1.0 - a4), sy), "RECLAIM WEST LAFAYETTE",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(FeStyle.TEXT, a4))


func _chamfer(r: Rect2, c: float) -> PackedVector2Array:
	c = minf(c, minf(r.size.x, r.size.y) * 0.5)
	return PackedVector2Array([r.position + Vector2(c, 0), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y - c),
		Vector2(r.end.x - c, r.end.y), Vector2(r.position.x, r.end.y), r.position + Vector2(0, c)])


func _offset_poly(p: PackedVector2Array, o: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in p:
		out.append(v + o)
	return out


# ================================================================== frame
func _process(delta: float) -> void:
	_t += delta
	if not _intro_done:
		_intro_t += delta
		if _intro_t >= INTRO_SEC:
			_intro_done = true
		_apply_intro()
	else:
		logo.queue_redraw()
	if _is_connecting:
		_connect_t += delta
		_update_connecting_text()
		spinner.queue_redraw()
		if _connect_t > CONNECT_TIMEOUT_SEC and not _demo:
			FeApi.leave_game()
			_on_connection_failed("Host not responding at %s" % _connect_ip)


func _update_connecting_text() -> void:
	var s := int(_connect_t)
	connecting_time.text = "%02d:%02d  ELAPSED" % [s / 60, s % 60]
	connecting_tip.text = TIPS[int(_connect_t / 4.0) % TIPS.size()]


# ================================================================== input
func _input(event: InputEvent) -> void:
	if _intro_done:
		return
	var pressed := (event is InputEventKey and (event as InputEventKey).pressed) \
		or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
		or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed)
	if pressed:
		_finish_intro()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _settings_open():
		return
	if event.is_action_pressed("ui_cancel"):
		if handle_back():
			get_viewport().set_input_as_handled()
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and _play_open and not _is_connecting and not quit_confirm.visible:
		if k.keycode == KEY_Q:
			_cycle_tab(-1)
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_E:
			_cycle_tab(1)
			get_viewport().set_input_as_handled()


func _settings_open() -> bool:
	return bool(FeApi.call_safe(FeApi.settings(), &"is_menu_open", [], false))


## Esc behaviour. Returns true when something was closed.
func handle_back() -> bool:
	if quit_confirm.visible:
		_hide_quit_confirm()
		return true
	if _is_connecting:
		cancel_connect()
		return true
	if name_edit.has_focus():
		name_edit.text = _name_before if _name_before != "" else (FeApi.player_name() if FeApi.has_custom_name() else "")
		play_btn.grab_focus()
		return true
	if _play_open:
		close_play()
		return true
	return false


# ================================================================== play panel
func open_play(tab: StringName = &"host", instant: bool = false) -> void:
	if not _play_open:
		_play_open = true
		_set_footer(true)
		play_panel.visible = true
		FeApi.ui_sound(&"confirm")
		if _panel_tw != null and _panel_tw.is_valid():
			_panel_tw.kill()
		var l := -1600.0
		var r := -64.0
		if instant:
			play_panel.modulate.a = 1.0
			play_panel.offset_left = l
			play_panel.offset_right = r
			backdrop.set(&"dim", 0.42)
			intel_card.modulate.a = 0.0
			menu_box.modulate.a = 0.0
			menu_box.visible = false
		else:
			_panel_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_panel_tw.tween_property(play_panel, "modulate:a", 1.0, 0.14).from(0.0)
			_panel_tw.tween_property(play_panel, "offset_left", l, 0.14).from(l + 56.0)
			_panel_tw.tween_property(play_panel, "offset_right", r, 0.14).from(r + 56.0)
			_panel_tw.tween_property(backdrop, "dim", 0.42, 0.14)
			_panel_tw.tween_property(intel_card, "modulate:a", 0.0, 0.1)
			_panel_tw.tween_property(menu_box, "modulate:a", 0.0, 0.12)
			_panel_tw.tween_property(menu_box, "offset_left", 104.0 - 48.0, 0.12)
			_panel_tw.chain().tween_callback(func() -> void: menu_box.visible = not _play_open)
	select_tab(tab)


func close_play(instant: bool = false) -> void:
	if not _play_open:
		return
	_play_open = false
	_set_footer(false)
	browser.call(&"stop")
	FeApi.ui_sound(&"back")
	if _panel_tw != null and _panel_tw.is_valid():
		_panel_tw.kill()
	menu_box.visible = true
	if instant:
		play_panel.visible = false
		backdrop.set(&"dim", 0.0)
		intel_card.modulate.a = 1.0
		menu_box.modulate.a = 1.0
		menu_box.offset_left = 104.0
	else:
		_panel_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_panel_tw.tween_property(play_panel, "modulate:a", 0.0, 0.1)
		_panel_tw.tween_property(backdrop, "dim", 0.0, 0.14)
		_panel_tw.tween_property(intel_card, "modulate:a", 1.0, 0.14)
		_panel_tw.tween_property(menu_box, "modulate:a", 1.0, 0.12)
		_panel_tw.tween_property(menu_box, "offset_left", 104.0, 0.12)
		_panel_tw.chain().tween_callback(func() -> void: play_panel.visible = _play_open)
	play_btn.grab_focus()


func is_play_open() -> bool:
	return _play_open


func select_tab(id: StringName) -> void:
	if not pages.has(id):
		return
	var prev := current_tab
	current_tab = id
	for k in pages.keys():
		(pages[k] as Control).visible = (k == id)
		(tab_buttons[k] as Button).set_pressed_no_signal(k == id)
	if id == &"browse":
		browser.call(&"start")
	elif prev == &"browse":
		browser.call(&"stop")
	if _play_open:
		_focus_tab_default.call_deferred()


func _focus_tab_default() -> void:
	match current_tab:
		&"host":
			host_panel.call(&"focus_default")
		&"browse":
			browser.call(&"focus_default")
		&"join":
			ip_edit.grab_focus()
			ip_edit.caret_column = ip_edit.text.length()


func _cycle_tab(dir: int) -> void:
	var i := TAB_IDS.find(current_tab)
	i = (i + dir + TAB_IDS.size()) % TAB_IDS.size()
	FeApi.ui_sound(&"tab")
	select_tab(TAB_IDS[i])


# ================================================================== name
func _commit_name() -> void:
	var n := name_edit.text.strip_edges().left(16)
	if n == "":
		name_edit.text = FeApi.player_name() if FeApi.has_custom_name() else ""
		avatar.queue_redraw()
		return
	if (n != FeApi.player_name() or not FeApi.has_custom_name()) and not _demo:
		FeApi.set_player_name(n)
		FeApi.call_safe(FeApi.net(), &"set_player_name", [n])
		toasts.call(&"show_toast", "Callsign set: %s" % n, &"ok")
	name_edit.text = n
	avatar.queue_redraw()


# ================================================================== host / solo
func _require_name() -> bool:
	_commit_name()
	if _demo or FeApi.has_custom_name():
		return true
	toasts.call(&"show_toast", "Enter your callsign first", &"warn")
	name_edit.grab_focus()
	return false


func _on_host_requested(mode: StringName, difficulty: StringName) -> void:
	if not _require_name():
		return
	var err := FeApi.host_game(FeApi.player_name())
	if err != OK:
		var msg := "Couldn't host: networking isn't available in this build" if err == ERR_UNAVAILABLE \
			else "Couldn't host on port %d (%s). Is another copy already hosting?" % [FeApi.game_port(), error_string(err)]
		toasts.call(&"show_toast", msg, &"error")
		return
	FeApi.set_match_option(&"mode", mode)
	FeApi.set_match_option(&"difficulty", difficulty)
	_goto_lobby()


func _on_solo_requested(mode: StringName, difficulty: StringName) -> void:
	if not _require_name():
		return
	FeApi.start_offline(FeApi.player_name())
	FeApi.set_match_option(&"mode", mode)
	FeApi.set_match_option(&"difficulty", difficulty)
	_goto_lobby()


func _goto_lobby() -> void:
	if _leaving:
		return
	if not ResourceLoader.exists(FeApi.LOBBY_SCENE):
		toasts.call(&"show_toast", "Lobby screen isn't installed yet", &"warn")
		return
	_leaving = true
	FeApi.goto_scene(FeApi.LOBBY_SCENE)


# ================================================================== join
## Returns "" when `s` is not a usable address; otherwise the cleaned IPv4 / "localhost".
## Accepts an optional ":<game port>" suffix (the lobby shows "ip:port").
static func normalize_ip(s: String, port: int = 24565) -> String:
	var t := s.strip_edges()
	if t.count(":") == 1:
		var parts := t.split(":")
		if parts[1] != str(port):
			return ""
		t = parts[0]
	if t.to_lower() == "localhost":
		return "localhost"
	var q := t.split(".")
	if q.size() != 4:
		return ""
	for part in q:
		if part.length() < 1 or part.length() > 3:
			return ""
		for ch in part:
			if not "0123456789".contains(ch):
				return ""
		if int(part) > 255:
			return ""
	return t


static func is_valid_ip(s: String) -> bool:
	return normalize_ip(s) != ""


func join_ip(raw: String, from_browser: bool = false) -> void:
	if _is_connecting:
		return
	var ip := normalize_ip(raw, FeApi.game_port())
	if ip == "":
		_set_join_error("That doesn't look like an address. Try something like 192.168.1.42")
		FeApi.ui_sound(&"error")
		if not from_browser:
			ip_edit.grab_focus()
		return
	_set_join_error("")
	if not from_browser:
		FeApi.set_last_ip(ip)
		last_ip_btn.text = "LAST USED  ·  %s" % ip
	if not _require_name():
		return
	_connect_from_browser = from_browser
	if _demo:
		_show_connecting(ip)
		return
	var err := FeApi.join_game(ip, FeApi.player_name())
	if err != OK:
		var msg := "Networking isn't available in this build" if err == ERR_UNAVAILABLE \
			else "Couldn't start connecting to %s (%s)" % [ip, error_string(err)]
		_fail_join(msg)
		return
	_show_connecting(ip)


func _set_join_error(t: String) -> void:
	if join_error != null:
		join_error.text = t


func _show_connecting(ip: String) -> void:
	_is_connecting = true
	_connect_ip = ip
	_connect_t = 0.0
	connecting_label.text = "to  %s : %d" % [ip, FeApi.game_port()]
	_update_connecting_text()
	connecting.visible = true
	connecting.modulate.a = 0.0
	create_tween().tween_property(connecting, "modulate:a", 1.0, 0.12)
	FeApi.ui_sound(&"join")
	cancel_btn.grab_focus.call_deferred()


func _hide_connecting() -> void:
	_is_connecting = false
	connecting.visible = false


func cancel_connect() -> void:
	if not _is_connecting:
		return
	_hide_connecting()
	if not _demo:
		FeApi.leave_game()
	toasts.call(&"show_toast", "Connection cancelled", &"info")
	_focus_tab_default()


func is_connecting() -> bool:
	return _is_connecting


func _on_connection_succeeded() -> void:
	if not _is_connecting:
		return
	_hide_connecting()
	FeApi.ui_sound(&"confirm")
	_goto_lobby()


func _on_connection_failed(reason: String = "") -> void:
	if not _is_connecting:
		return
	_hide_connecting()
	_fail_join(reason if reason != "" else "Couldn't reach the host")


func _on_session_ended(reason: String = "") -> void:
	# A session ending while we're mid-join is a failed join (e.g. rejected after connect).
	if _is_connecting:
		_hide_connecting()
		_fail_join(reason if reason != "" else "Disconnected while joining")


func _fail_join(msg: String) -> void:
	_set_join_error(msg)
	toasts.call(&"show_toast", msg, &"error")
	if _connect_from_browser and _play_open and current_tab == &"browse":
		browser.call(&"show_notice", msg, &"error")
	_focus_tab_default()


# ================================================================== settings / quit
func _on_settings() -> void:
	var panel := FeApi.open_settings(self)
	if panel == null:
		toasts.call(&"show_toast", "Settings unavailable", &"warn")
		return
	if not FeApi.settings().has_signal(&"menu_closed"):
		panel.tree_exited.connect(func() -> void:
			if is_instance_valid(settings_btn) and settings_btn.is_inside_tree():
				settings_btn.grab_focus())


func _on_settings_closed(_a: Variant = null) -> void:
	if is_instance_valid(settings_btn) and settings_btn.is_inside_tree() and not _play_open:
		settings_btn.grab_focus.call_deferred()


func _show_quit_confirm() -> void:
	quit_confirm.visible = true
	quit_confirm.modulate.a = 0.0
	create_tween().tween_property(quit_confirm, "modulate:a", 1.0, 0.12)
	quit_no.grab_focus.call_deferred()


func _hide_quit_confirm() -> void:
	quit_confirm.visible = false
	FeApi.ui_sound(&"back")
	quit_btn.grab_focus()


# ================================================================== demo
func fe_demo(state: String) -> void:
	_demo = true
	browser.set(&"demo_mode", true)
	host_panel.set(&"persist", false)
	_finish_intro()
	match state:
		"play_host":
			open_play(&"host", true)
			host_panel.call(&"select_mode", &"full")
			host_panel.call(&"select_difficulty", &"normal")
		"play_browse":
			open_play(&"browse", true)
			browser.call(&"set_servers", demo_servers())
		"play_browse_empty":
			open_play(&"browse", true)
			browser.call(&"set_servers", [])
		"play_join":
			open_play(&"join", true)
			ip_edit.text = "192.168.1.42"
		"join_error":
			open_play(&"join", true)
			ip_edit.text = "192.168.1.42"
			_connect_from_browser = false
			_set_join_error("Host not responding at 192.168.1.42")
		"connecting":
			open_play(&"join", true)
			ip_edit.text = "192.168.1.42"
			_show_connecting("192.168.1.42")
			_connect_t = 3.4
			connecting.modulate.a = 1.0
		"quit":
			_show_quit_confirm()
		_:
			close_play(true)


static func demo_servers() -> Array:
	return [
		{"ip": "192.168.1.42", "port": 24565, "name": "Pete's Pizza Party", "n": 3, "max": 5, "state": "lobby", "ping": -1, "age_ms": 420, "compatible": true, "mode": "short"},
		{"ip": "192.168.1.17", "port": 24565, "name": "CS 180 Study Group", "n": 1, "max": 5, "state": "lobby", "ping": -1, "age_ms": 1100, "compatible": true, "mode": "full"},
		{"ip": "192.168.1.120", "port": 24565, "name": "Krach Leadership Club", "n": 2, "max": 5, "state": "lobby", "ping": -1, "age_ms": 2300, "compatible": true, "mode": "dead"},
		{"ip": "192.168.1.88", "port": 24565, "name": "Dead Week Survivors", "n": 5, "max": 5, "state": "lobby", "ping": -1, "age_ms": 800, "compatible": true, "mode": "dead"},
		{"ip": "192.168.1.63", "port": 24565, "name": "Cary Quad 3rd Floor", "n": 4, "max": 5, "state": "in_game", "ping": -1, "age_ms": 1400, "compatible": true, "mode": "full"},
		{"ip": "192.168.1.201", "port": 24565, "name": "Old Build Steve", "n": 1, "max": 5, "state": "lobby", "ping": -1, "age_ms": 3900, "compatible": false, "mode": "short"},
	]
