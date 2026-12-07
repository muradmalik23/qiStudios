extends Control
## BOILER DOWN in-match pause menu (lean rewrite of the retired story-mode MenusOverlay).
## Mounted by ui/frontend/MatchOverlay.tscn (primary) and, for legacy compatibility, by
## ui/HUDController.gd (which instantiates this script with .new()).
##
## Rules (FRONTEND_SPEC.md):
##  - ONLINE: never pauses the SceneTree (the robots don't wait for anyone).
##  - OFFLINE / SOLO: get_tree().paused = true while open; this node runs PROCESS_MODE_ALWAYS.
##  - Mouse visible while open; restored (captured in a match) on close.
##  - Esc toggles (action `pause` if it exists, else `ui_cancel`).
##  - Group "pause_menu" always; groups "ui_blocking_input" + "modal_ui" while open.
##  - Emits EventBus.ui_menu_toggled(open) if that signal exists.
## No class_name on purpose.

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeApi := preload("res://ui/frontend/FeApi.gd")
const FeButton := preload("res://ui/frontend/FeButton.gd")

signal menu_opened(tab_name: StringName)
signal menu_closed

const MAX_SQUAD := 5

## The MatchOverlay instance sets this; a primary instance owns Esc and the legacy
## HUDController instance then stays passive (no double toggles).
var primary: bool = false
## Test hook: -1 = auto (multiplayer peer / Net), 0 = force offline, 1 = force online.
var force_online: int = -1
## Test/demo hook: -1 = auto (FeApi.is_host), 0 = client, 1 = host.
var force_host: int = -1
## Demo roster override: peer_id -> {name, color, ping}.
var demo_players: Dictionary = {}
var demo_local_peer: int = -1
## Demo mode/difficulty override (ids from FeApi.MODES / DIFFICULTIES).
var demo_options: Dictionary = {}

var _open := false
var _overlay_block := false
var _paused_by_us := false
## HUD nodes (group "hud") hidden by us while open: node -> previous visible.
var _hud_hidden: Dictionary = {}
var _hints: Control
var _prev_mouse: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _built := false

var _scrim: Control
var _side: Control
var _squad_panel: Control
var _title: Label
var _status_chip: PanelContainer
var _status_dot: ColorRect
var _status_lbl: Label
var _mode_lbl: Label
var _mode_sub: Label
var _resume_btn: Button
var _settings_btn: Button
var _leave_btn: Button
var _squad_rows: VBoxContainer
var _squad_count: Label
var _squad_note: Label
var _notice: Label
var _confirm: Control
var _confirm_body: Label
var _confirm_warn: Control
var _confirm_stay: Button
var _confirm_leave: Button
var _ping_timer: Timer
var _anim: Tween
var _pulse: Tween


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	theme = FeStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group(&"pause_menu")
	_build()
	visible = false
	var s := FeApi.settings()
	FeApi.connect_safe(s, &"menu_closed", _on_settings_closed)


func _exit_tree() -> void:
	if _paused_by_us and get_tree() != null:
		get_tree().paused = false
		_paused_by_us = false
	_set_blocking_groups(false)
	_set_hud_hidden(false)
	FeApi.disconnect_safe(FeApi.settings(), &"menu_closed", _on_settings_closed)


## While open the menu is in "ui_blocking_input" and "modal_ui" (gameplay input gate,
## docs/pve/requests/settings_to_all_modal_input_gating.md). Left on close / title / exit_tree.
func _set_blocking_groups(on: bool) -> void:
	for g: StringName in [&"ui_blocking_input", &"modal_ui"]:
		if on and not is_in_group(g):
			add_to_group(g)
		elif not on and is_in_group(g):
			remove_from_group(g)


# =============================================================== legacy-compatible API
func open_menu(tab_name: StringName = &"pause") -> void:
	if _open or _overlay_block:
		return
	if not _built:
		_build()
	_open = true
	visible = true
	_set_blocking_groups(true)
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_apply_pause_state()
	_set_hud_hidden(true)
	_refresh()
	if _ping_timer != null and is_inside_tree():
		_ping_timer.start()
	_hide_confirm()
	_notice.visible = false
	_animate_in()
	if _resume_btn != null and is_inside_tree():
		_resume_btn.grab_focus()
	FeApi.ui_sound(&"tab")
	menu_opened.emit(tab_name)
	_emit_bus(true)


func close_menu() -> void:
	if not _open:
		return
	_open = false
	_hide_confirm()
	visible = false
	if _ping_timer != null:
		_ping_timer.stop()
	_set_blocking_groups(false)
	if _paused_by_us and get_tree() != null:
		get_tree().paused = false
	_paused_by_us = false
	_set_hud_hidden(false)
	Input.mouse_mode = _restore_mouse_mode()
	FeApi.ui_sound(&"back")
	menu_closed.emit()
	_emit_bus(false)


func toggle_pause() -> void:
	if _open:
		close_menu()
	else:
		open_menu(&"pause")


func is_open() -> bool:
	return _open


func is_any_open() -> bool:
	return _open or (_confirm != null and _confirm.visible)


func is_confirm_open() -> bool:
	return _confirm != null and _confirm.visible


## Another full-screen overlay (the Transcript) is up: close and block the pause menu.
func set_overlay_open(b: bool) -> void:
	_overlay_block = b
	if b and _open:
		close_menu()


func return_to_title_screen() -> void:
	var was_open := _open
	_open = false
	_hide_confirm()
	visible = false
	_set_blocking_groups(false)
	# Deliberate exception to "only unpause what we paused": we are leaving the match for the
	# frontend scene, and SceneTree.paused survives change_scene, so a paused tree would freeze the title.
	if get_tree() != null:
		get_tree().paused = false
	_paused_by_us = false
	_set_hud_hidden(false)
	if was_open:
		menu_closed.emit()
		_emit_bus(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	FeApi.leave_game()
	FeApi.goto_scene(FeApi.FRONTEND_SCENE)


## True when this peer is in a networked session (then the tree must never pause).
func is_online_session() -> bool:
	if force_online >= 0:
		return force_online == 1
	if FeApi.is_online():
		return true
	var n := FeApi.net()
	if n != null and n.has_method(&"is_online") and bool(n.call(&"is_online")):
		return true
	var apis: Array = []
	if is_inside_tree():
		apis.append(multiplayer)
		apis.append(get_tree().root.multiplayer)
	for mp in apis:
		if mp == null:
			continue
		var p: MultiplayerPeer = (mp as MultiplayerAPI).multiplayer_peer
		if p != null and not (p is OfflineMultiplayerPeer) \
				and p.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
			return true
	return false


func is_host_view() -> bool:
	if force_host >= 0:
		return force_host == 1
	return FeApi.is_host()


func resume_button() -> Button:
	return _resume_btn


func settings_button() -> Button:
	return _settings_btn


func leave_button() -> Button:
	return _leave_btn


func confirm_leave_button() -> Button:
	return _confirm_leave


func confirm_stay_button() -> Button:
	return _confirm_stay


func confirm_text() -> String:
	return _confirm_body.text if _confirm_body != null else ""


func host_warning_visible() -> bool:
	return _confirm_warn != null and _confirm_warn.visible


func squad_row_count() -> int:
	return _squad_rows.get_child_count() if _squad_rows != null else 0


# =============================================================== input
## _unhandled_input so focused GUI controls (and the Settings menu) see Esc first.
func _unhandled_input(event: InputEvent) -> void:
	if not _owns_input():
		return
	if not _is_toggle_event(event):
		return
	if _settings_open():
		return  # Settings handles its own Esc
	if not _open and is_inside_tree() and get_tree().get_first_node_in_group(&"cinematic_playing") != null:
		return  # intro cutscene owns Esc (hold-to-skip); deliberately not marked handled
	if _confirm != null and _confirm.visible:
		_hide_confirm()
		if _leave_btn != null:
			_leave_btn.grab_focus()
		FeApi.ui_sound(&"back")
		get_viewport().set_input_as_handled()
		return
	if _overlay_block and not _open:
		return
	toggle_pause()
	get_viewport().set_input_as_handled()


func _is_toggle_event(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if InputMap.has_action(&"pause") and event.is_action_pressed(&"pause"):
		return true
	if (_open or not InputMap.has_action(&"pause")) and event.is_action_pressed(&"ui_cancel"):
		return true
	return false


func _owns_input() -> bool:
	if not is_inside_tree():
		return false
	if primary:
		return true
	for n in get_tree().get_nodes_in_group(&"pause_menu"):
		if n != self and is_instance_valid(n) and bool(n.get(&"primary")):
			return false
	return true


func _settings_open() -> bool:
	var s := FeApi.settings()
	return s != null and s.has_method(&"is_menu_open") and bool(s.call(&"is_menu_open"))


# =============================================================== state
func _apply_pause_state() -> void:
	if not is_inside_tree():
		return
	var t := get_tree()
	if is_online_session():
		# Online: never pause. If WE paused earlier (went online mid-menu), undo it.
		# A pause set by someone else (e.g. a debugger tool) is left alone.
		if _paused_by_us:
			t.paused = false
			_paused_by_us = false
	elif _open and not t.paused:
		t.paused = true
		_paused_by_us = true


## Hides the game HUD while the menu is open (docs/pve/requests/frontend_to_hud_pause_hide.md).
## Nodes in group "hud" with set_hud_hidden(bool) get called; other CanvasLayer/CanvasItem
## members are hidden directly and restored to their previous visibility on close.
func _set_hud_hidden(hide_it: bool) -> void:
	if not is_inside_tree():
		_hud_hidden.clear()
		return
	if hide_it:
		for n in get_tree().get_nodes_in_group(&"hud"):
			if n == self or n.is_ancestor_of(self) or _hud_hidden.has(n):
				continue
			if n.has_method(&"set_hud_hidden"):
				n.call(&"set_hud_hidden", true)
				_hud_hidden[n] = &"call"
			elif n is CanvasLayer:
				_hud_hidden[n] = (n as CanvasLayer).visible
				(n as CanvasLayer).visible = false
			elif n is CanvasItem:
				_hud_hidden[n] = (n as CanvasItem).visible
				(n as CanvasItem).visible = false
	else:
		for n in _hud_hidden:
			if not is_instance_valid(n):
				continue
			var prev: Variant = _hud_hidden[n]
			if prev is StringName:
				(n as Node).call(&"set_hud_hidden", false)
			elif n is CanvasLayer:
				(n as CanvasLayer).visible = bool(prev)
			elif n is CanvasItem:
				(n as CanvasItem).visible = bool(prev)
		_hud_hidden.clear()


func _restore_mouse_mode() -> Input.MouseMode:
	if _prev_mouse == Input.MOUSE_MODE_CAPTURED:
		return Input.MOUSE_MODE_CAPTURED
	var n := FeApi.net()
	if n != null and bool(n.get(&"in_match")):
		return Input.MOUSE_MODE_CAPTURED
	return _prev_mouse


func _emit_bus(open: bool) -> void:
	var eb := FeApi.event_bus()
	if eb != null and eb.has_signal(&"ui_menu_toggled"):
		eb.emit_signal(&"ui_menu_toggled", open)


func _on_ping_tick() -> void:
	if not _open:
		return
	_apply_pause_state()
	_refresh()


func _on_settings_closed() -> void:
	if _open and _settings_btn != null and is_inside_tree():
		_settings_btn.grab_focus.call_deferred()


# =============================================================== actions
func _on_resume() -> void:
	close_menu()


func _on_settings() -> void:
	# null parent: Settings hosts itself on CanvasLayer 120 above the HUD/overlay.
	var panel := FeApi.open_settings(null)
	if panel == null:
		_notice.text = "Settings are still being graded. Try again shortly."
		_notice.visible = true
		var ov := get_tree().get_first_node_in_group(&"match_overlay") if is_inside_tree() else null
		if ov != null and ov.has_method(&"toast"):
			ov.call(&"toast", "Settings unavailable", &"warn")


func _on_leave() -> void:
	_show_confirm()


func _on_confirm_leave() -> void:
	FeApi.ui_sound(&"leave")
	return_to_title_screen()


func _show_confirm() -> void:
	var online := is_online_session()
	var host := is_host_view() and online
	_confirm_warn.visible = host
	if host:
		_confirm_body.text = "You're the host. Your whole squad gets sent home with you, and nobody gets credit for the semester."
	elif online:
		_confirm_body.text = "You'll drop the course mid-semester. Your squad keeps fighting without you."
	else:
		_confirm_body.text = "Your solo run ends here and the progress is lost. The robots will call it a win."
	_confirm.visible = true
	_confirm.modulate.a = 0.0
	var tw := _confirm.create_tween()
	tw.tween_property(_confirm, "modulate:a", 1.0, FeStyle.ANIM)
	if is_inside_tree():
		_confirm_stay.grab_focus()


func _hide_confirm() -> void:
	if _confirm != null:
		_confirm.visible = false


# =============================================================== data
func _roster() -> Array:
	var me := demo_local_peer if demo_local_peer >= 0 else FeApi.local_peer_id()
	var src: Dictionary = demo_players if not demo_players.is_empty() else FeApi.players()
	var out: Array = []
	if src.is_empty():
		out.append({"id": me, "name": FeApi.player_name(), "color": 0, "ping": -1, "me": true, "host": true})
		return out
	var ids: Array = src.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return int(a) < int(b))
	for id in ids:
		var p: Dictionary = src[id] if src[id] is Dictionary else {}
		var pid := int(id)
		var ping := int(p.get("ping", -2))
		if ping == -2:
			ping = _ping_for(pid, me)
		out.append({"id": pid, "name": str(p.get("name", "Player")), "color": int(p.get("color", out.size())),
			"ping": ping, "me": pid == me, "host": pid == 1})
	return out


func _ping_for(pid: int, me: int) -> int:
	if pid == me:
		if pid == 1:
			return -1
		pid = 1  # a client's own ping = round trip to the host
	var v := FeApi.ping_ms(pid)
	if v < 0:
		var r: Variant = FeApi.call_safe(FeApi.net(), &"get_ping_ms", [pid], -1)
		v = int(r) if r != null else -1
	return v


func _options() -> Dictionary:
	if not demo_options.is_empty():
		return demo_options
	var o := FeApi.match_options().duplicate()
	var n := FeApi.net()
	if n != null:
		var mc: Variant = n.get(&"match_config")
		if mc is Dictionary:
			for k in (mc as Dictionary):
				if not o.has(k):
					o[k] = mc[k]
	return o


func _refresh() -> void:
	if not _built:
		return
	var online := is_online_session()
	if online:
		_title.text = "MATCH MENU"
		_status_lbl.text = "LIVE  ·  THE ROBOTS DON'T PAUSE"
		_status_dot.color = FeStyle.ALERT
		_status_lbl.add_theme_color_override("font_color", FeStyle.ALERT)
		_status_chip.add_theme_stylebox_override("panel", FeStyle.box(Color(FeStyle.ALERT, 0.10), Color(FeStyle.ALERT, 0.45), 1,
			[0, 6, 0, 6], Vector4(14, 6, 16, 6)))
	else:
		_title.text = "PAUSED"
		_status_lbl.text = "SOLO  ·  CAMPUS FROZEN IN TIME"
		_status_dot.color = FeStyle.GOLD_HOT
		_status_lbl.add_theme_color_override("font_color", FeStyle.GOLD)
		_status_chip.add_theme_stylebox_override("panel", FeStyle.box(Color(FeStyle.GOLD, 0.08), Color(FeStyle.GOLD, 0.40), 1,
			[0, 6, 0, 6], Vector4(14, 6, 16, 6)))
	var opts := _options()
	var mode_id := str(opts.get("mode", "short"))
	var diff_id := str(opts.get("difficulty", "normal"))
	var mode_name := mode_id.capitalize()
	var blurb := ""
	var minutes := 0
	for m in FeApi.MODES:
		if String(m["id"]) == mode_id:
			mode_name = m["name"]
			blurb = m["blurb"]
			minutes = int(m["minutes"])
	var diff_name := diff_id.capitalize()
	for d in FeApi.DIFFICULTIES:
		if String(d["id"]) == diff_id:
			diff_name = d["name"]
	_mode_lbl.text = mode_name.to_upper()
	_mode_sub.text = "%s  ·  %s%s" % [diff_name, blurb, ("  ·  ~%d min" % minutes) if minutes > 0 else ""]
	for c in _squad_rows.get_children():
		_squad_rows.remove_child(c)
		c.queue_free()
	var roster := _roster()
	for e in roster:
		_squad_rows.add_child(_squad_row(e, online))
	if online:
		for i in range(roster.size(), MAX_SQUAD):
			_squad_rows.add_child(_empty_row())
	_squad_count.text = ("%d / %d" % [roster.size(), MAX_SQUAD]) if online else ""
	# Solo: one row only, so a compact card instead of the full 5-seat panel.
	if _squad_panel != null:
		_squad_panel.offset_left = -820.0 if online else -720.0
	_squad_note.text = "Pings refresh every second. The match keeps running while this menu is open." if online \
		else "Solo run. The match is paused while this menu is open."


func _squad_row(e: Dictionary, online: bool = true) -> Control:
	var pc := PanelContainer.new()
	var me := bool(e["me"])
	pc.add_theme_stylebox_override("panel", FeStyle.box(Color(1, 1, 1, 0.045 if me else 0.025),
		Color(FeStyle.GOLD, 0.6) if me else Color(1, 1, 1, 0.06), 1, [FeStyle.CHAMFER_SMALL, 0, FeStyle.CHAMFER_SMALL, 0],
		Vector4(0, 0, 20, 0)))
	pc.custom_minimum_size = Vector2(0, 76)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	pc.add_child(h)
	var strip := ColorRect.new()
	strip.color = FeStyle.player_color(int(e["color"]))
	strip.custom_minimum_size = Vector2(6, 0)
	h.add_child(strip)
	if bool(e["host"]) and online:
		var crown := CrownIcon.new()
		crown.custom_minimum_size = Vector2(28, 0)
		h.add_child(crown)
	else:
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(28, 0)
		h.add_child(sp)
	var nl := FeStyle.label(str(e["name"]), 30, &"bold", FeStyle.TEXT)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nl.clip_text = true
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(nl)
	if me:
		var tag := PanelContainer.new()
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag.add_theme_stylebox_override("panel", FeStyle.box(FeStyle.GOLD, FeStyle.GOLD, 1, [4, 0, 4, 0], Vector4(10, 1, 10, 1)))
		tag.add_child(FeStyle.kicker("YOU", 15, FeStyle.BLACK, 3))
		h.add_child(tag)
	var ping := int(e["ping"])
	if not online:
		# Solo: no network, so no host crown semantics or ping bars, just a SOLO tag.
		var sl := FeStyle.kicker("Solo", 20, FeStyle.GOLD, 4)
		sl.name = "SoloTag"
		sl.custom_minimum_size = Vector2(96, 0)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(sl)
		return pc
	if ping >= 0:
		var bars := PingBars.new()
		bars.set("ping", ping)
		bars.custom_minimum_size = Vector2(30, 0)
		h.add_child(bars)
	var ptxt := "—"
	if ping >= 0:
		ptxt = "%d ms" % ping
	elif bool(e["host"]):
		ptxt = "HOST"
	var pl := FeStyle.label(ptxt, 24, &"semibold", FeStyle.ping_color(ping) if ping >= 0 else FeStyle.TEXT_MUTED)
	pl.custom_minimum_size = Vector2(96, 0)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(pl)
	return pc


func _empty_row() -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", FeStyle.box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.07), 1,
		[FeStyle.CHAMFER_SMALL, 0, FeStyle.CHAMFER_SMALL, 0], Vector4(56, 0, 20, 0)))
	pc.custom_minimum_size = Vector2(0, 76)
	var l := FeStyle.kicker("Open seat", 18, FeStyle.TEXT_MUTED, 4)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pc.add_child(l)
	return pc


# =============================================================== build
func _build() -> void:
	if _built:
		return
	_built = true
	_scrim = PauseScrim.new()
	_scrim.name = "Scrim"
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_scrim)

	# ---------------- left column
	_side = MarginContainer.new()
	_side.name = "Side"
	_side.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_side.offset_right = 900
	_side.add_theme_constant_override("margin_left", 140)
	_side.add_theme_constant_override("margin_top", 150)
	_side.add_theme_constant_override("margin_bottom", 110)
	_side.add_theme_constant_override("margin_right", 40)
	add_child(_side)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	_side.add_child(col)

	var brand := HBoxContainer.new()
	brand.add_theme_constant_override("separation", 14)
	var mark := BrandMark.new()
	mark.custom_minimum_size = Vector2(34, 34)
	brand.add_child(mark)
	brand.add_child(FeStyle.kicker("Boiler Down  ·  Reclaim West Lafayette", 20, FeStyle.GOLD, 5))
	col.add_child(brand)

	_title = FeStyle.heading("PAUSED", 116, FeStyle.TEXT)
	_title.name = "Title"
	col.add_child(_title)

	_status_chip = PanelContainer.new()
	_status_chip.name = "Status"
	_status_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 12)
	_status_chip.add_child(sh)
	_status_dot = ColorRect.new()
	_status_dot.custom_minimum_size = Vector2(12, 12)
	_status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(_status_dot)
	_status_lbl = FeStyle.kicker("", 19, FeStyle.GOLD, 4)
	sh.add_child(_status_lbl)
	col.add_child(_status_chip)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	col.add_child(gap)

	var mode_box := VBoxContainer.new()
	mode_box.add_theme_constant_override("separation", 2)
	mode_box.add_child(FeStyle.kicker("Current Program", 17, FeStyle.TEXT_DIM, 5))
	_mode_lbl = FeStyle.label("SHORT SHIFT", 44, &"bold", FeStyle.GOLD)
	_mode_lbl.name = "Mode"
	mode_box.add_child(_mode_lbl)
	_mode_sub = FeStyle.label("", 22, &"medium", FeStyle.TEXT_DIM)
	_mode_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_sub.custom_minimum_size = Vector2(640, 0)
	mode_box.add_child(_mode_sub)
	col.add_child(mode_box)

	var hl := FeStyle.hairline(Color(1, 1, 1, 0.12))
	hl.custom_minimum_size = Vector2(640, 1)
	hl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(hl)

	var btns := VBoxContainer.new()
	btns.name = "Buttons"
	btns.add_theme_constant_override("separation", 10)
	col.add_child(btns)
	_resume_btn = _menu_button("Resume", "Back to class", "ESC")
	_resume_btn.name = "Resume"
	_resume_btn.pressed.connect(_on_resume)
	btns.add_child(_resume_btn)
	_settings_btn = _menu_button("Settings", "Video, audio, controls, accessibility", "")
	_settings_btn.name = "Settings"
	_settings_btn.pressed.connect(_on_settings)
	btns.add_child(_settings_btn)
	_leave_btn = _menu_button("Leave Match", "Drop the course", "")
	_leave_btn.name = "Leave"
	_leave_btn.click_sound = &"back"
	_leave_btn.pressed.connect(_on_leave)
	btns.add_child(_leave_btn)
	var order: Array[Button] = [_resume_btn, _settings_btn, _leave_btn]
	for i in order.size():
		var b := order[i]
		var up := order[(i - 1 + order.size()) % order.size()]
		var dn := order[(i + 1) % order.size()]
		b.focus_neighbor_top = b.get_path_to(up)
		b.focus_neighbor_bottom = b.get_path_to(dn)
		b.focus_previous = b.get_path_to(up)
		b.focus_next = b.get_path_to(dn)
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_neighbor_right = b.get_path_to(b)

	_notice = FeStyle.label("", 20, &"medium", FeStyle.WARN)
	_notice.visible = false
	col.add_child(_notice)

	var gap_h := Control.new()
	gap_h.custom_minimum_size = Vector2(0, 36)
	col.add_child(gap_h)
	_hints = _key_hints()
	col.add_child(_hints)
	_hints.item_rect_changed.connect(_update_spine)
	col.item_rect_changed.connect(_update_spine)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(fill)

	# ---------------- squad panel (right)
	var sq_wrap := MarginContainer.new()
	sq_wrap.name = "SquadWrap"
	sq_wrap.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	sq_wrap.offset_left = -820
	sq_wrap.add_theme_constant_override("margin_right", 140)
	sq_wrap.add_theme_constant_override("margin_top", 150)
	sq_wrap.add_theme_constant_override("margin_bottom", 110)
	sq_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sq_wrap)
	_squad_panel = sq_wrap
	var sq_v := VBoxContainer.new()
	sq_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sq_wrap.add_child(sq_v)
	var panel := PanelContainer.new()
	panel.name = "Squad"
	panel.add_theme_stylebox_override("panel", FeStyle.box(Color(0.045, 0.045, 0.05, 0.95), Color(1, 1, 1, 0.10), 1,
		[FeStyle.CHAMFER, 0, FeStyle.CHAMFER, 0], Vector4(30, 26, 30, 28)))
	sq_v.add_child(panel)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 10)
	panel.add_child(pv)
	var ph := HBoxContainer.new()
	var pk := FeStyle.kicker("Squad", 22, FeStyle.GOLD, 6)
	pk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(pk)
	_squad_count = FeStyle.kicker("1 / 5", 22, FeStyle.TEXT_DIM, 3)
	ph.add_child(_squad_count)
	pv.add_child(ph)
	pv.add_child(FeStyle.hairline(Color(1, 1, 1, 0.10)))
	_squad_rows = VBoxContainer.new()
	_squad_rows.name = "Rows"
	_squad_rows.add_theme_constant_override("separation", 8)
	pv.add_child(_squad_rows)
	_squad_note = FeStyle.label("", 18, &"medium", FeStyle.TEXT_MUTED)
	_squad_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_squad_note)

	_build_confirm()

	_ping_timer = Timer.new()
	_ping_timer.wait_time = 1.0
	_ping_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_ping_timer.timeout.connect(_on_ping_tick)
	add_child(_ping_timer)
	_refresh()


func _menu_button(caption: String, sub: String, hint: String) -> Button:
	var b: Button = FeButton.new()
	b.sublabel = sub
	b.hint = hint
	b.setup(caption, &"menu", 50)
	b.custom_minimum_size = Vector2(640, 0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b


func _key_hints() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 26)
	h.name = "Hints"
	for pair in [["ESC", "Resume"], ["↑ ↓", "Navigate"], ["ENTER", "Select"]]:
		h.add_child(FeStyle.keycap(pair[0], pair[1]))
	return h


## The gold spine runs from the title down to the bottom of the key hints, never past them.
func _update_spine() -> void:
	if _scrim == null or _hints == null or not is_instance_valid(_hints):
		return
	var r := _hints.get_global_rect()
	var y := r.end.y - get_global_rect().position.y
	_scrim.set("spine_bottom", y)
	_scrim.queue_redraw()


func _build_confirm() -> void:
	_confirm = Control.new()
	_confirm.name = "Confirm"
	_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.visible = false
	add_child(_confirm)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(980, 0)
	var sb := FeStyle.box(Color(0.05, 0.05, 0.055, 0.97), Color(FeStyle.ALERT, 0.55), 1,
		[FeStyle.CHAMFER, 0, FeStyle.CHAMFER, 0], Vector4(48, 40, 48, 40))
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 30
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	panel.add_child(v)
	v.add_child(FeStyle.kicker("Drop / Add Office", 19, FeStyle.ALERT, 5))
	v.add_child(FeStyle.heading("Leave match?", 72, FeStyle.TEXT))
	_confirm_warn = PanelContainer.new()
	_confirm_warn.name = "HostWarning"
	_confirm_warn.add_theme_stylebox_override("panel", FeStyle.box(Color(FeStyle.WARN, 0.12), Color(FeStyle.WARN, 0.6), 1,
		[0, 0, 0, 0], Vector4(18, 12, 18, 12)))
	var wh := HBoxContainer.new()
	wh.add_theme_constant_override("separation", 14)
	_confirm_warn.add_child(wh)
	wh.add_child(FeStyle.label("!", 30, &"bold", FeStyle.WARN))
	var wl := FeStyle.kicker("Leaving ends the match for everyone", 22, FeStyle.WARN, 3)
	wl.name = "WarnText"
	wl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wh.add_child(wl)
	v.add_child(_confirm_warn)
	_confirm_body = FeStyle.label("", 26, &"medium", FeStyle.TEXT_DIM)
	_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_body.custom_minimum_size = Vector2(880, 0)
	v.add_child(_confirm_body)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	v.add_child(gap)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	_confirm_stay = FeButton.new().setup("Stay", &"secondary", 26)
	_confirm_stay.name = "Stay"
	_confirm_stay.click_sound = &"back"
	_confirm_stay.custom_minimum_size = Vector2(260, 70)
	_confirm_stay.pressed.connect(_on_confirm_stay)
	row.add_child(_confirm_stay)
	_confirm_leave = FeButton.new().setup("Leave Match", &"danger", 26)
	_confirm_leave.name = "ConfirmLeave"
	_confirm_leave.custom_minimum_size = Vector2(320, 70)
	_confirm_leave.pressed.connect(_on_confirm_leave)
	row.add_child(_confirm_leave)
	_confirm_stay.focus_neighbor_right = _confirm_stay.get_path_to(_confirm_leave)
	_confirm_stay.focus_next = _confirm_stay.get_path_to(_confirm_leave)
	_confirm_stay.focus_previous = _confirm_stay.get_path_to(_confirm_leave)
	_confirm_leave.focus_neighbor_left = _confirm_leave.get_path_to(_confirm_stay)
	_confirm_leave.focus_next = _confirm_leave.get_path_to(_confirm_stay)
	_confirm_leave.focus_previous = _confirm_leave.get_path_to(_confirm_stay)


func _on_confirm_stay() -> void:
	_hide_confirm()
	if _leave_btn != null and is_inside_tree():
		_leave_btn.grab_focus()


func _animate_in() -> void:
	if not is_inside_tree():
		return
	if _anim != null and _anim.is_valid():
		_anim.kill()
	modulate.a = 0.0
	_side.position.x = -36.0
	_squad_panel.modulate.a = 0.0
	_anim = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_anim.tween_property(self, "modulate:a", 1.0, FeStyle.ANIM)
	_anim.tween_property(_side, "position:x", 0.0, FeStyle.ANIM)
	_anim.tween_property(_squad_panel, "modulate:a", 1.0, FeStyle.ANIM).set_delay(0.03)
	if _pulse == null or not _pulse.is_valid():
		_pulse = create_tween().set_loops()
		_pulse.tween_property(_status_dot, "modulate:a", 0.25, 0.6)
		_pulse.tween_property(_status_dot, "modulate:a", 1.0, 0.6)


# =============================================================== drawn widgets
## Left-weighted scrim so the live game stays readable on the right.
class PauseScrim extends Control:
	## Local y where the gold spine ends (bottom of the key hints); <0 = not laid out yet.
	var spine_bottom := -1.0

	func _draw() -> void:
		var s := size
		# ~0.75 base dim; the left gradient takes the menu side to ~0.92 so text reads on any scene.
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.01, 0.01, 0.015, 0.74))
		var steps := 32
		var w := s.x * 0.56
		for i in steps:
			var t := float(i) / steps
			var a := 0.7 * pow(1.0 - t, 1.4)
			draw_rect(Rect2(w * t, 0, w / steps + 1, s.y), Color(0.02, 0.02, 0.025, a))
		# gold spine, left of the menu column, ending at the key hints
		var top := 150.0
		var bottom := spine_bottom if spine_bottom > top + 120.0 else s.y - 110.0
		bottom = minf(bottom, s.y - 64.0)
		draw_rect(Rect2(96, top, 2, bottom - top), Color(0.81, 0.725, 0.569, 0.35))
		draw_rect(Rect2(96, top, 2, 90), Color(0.855, 0.667, 0.0, 0.9))
		# scanlines (very subtle)
		var y := 0.0
		while y < s.y:
			draw_line(Vector2(0, y), Vector2(s.x, y), Color(0, 0, 0, 0.07), 1.0)
			y += 4.0
		for i in 8:
			var a2 := 0.05 * (8 - i) / 8.0
			draw_rect(Rect2(0, 0, s.x, 20 + i * 14), Color(0, 0, 0, a2))
			draw_rect(Rect2(0, s.y - 20 - i * 14, s.x, 20 + i * 14), Color(0, 0, 0, a2))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()


## Tiny boiler-gauge brand mark.
class BrandMark extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 1
		draw_arc(c, r, 0, TAU, 40, Color("#CFB991"), 2.0, true)
		draw_arc(c, r * 0.62, PI * 0.8, PI * 2.2, 24, Color("#CFB991", 0.6), 2.0, true)
		draw_line(c, c + Vector2.from_angle(-PI * 0.28) * r * 0.75, Color("#DAAA00"), 3.0, true)
		draw_circle(c, 3.0, Color("#DAAA00"))


## Host crown.
class CrownIcon extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var k := 11.0
		var pts := PackedVector2Array([c + Vector2(-k, k * 0.6), c + Vector2(-k, -k * 0.4), c + Vector2(-k * 0.45, k * 0.05),
			c + Vector2(0, -k * 0.75), c + Vector2(k * 0.45, k * 0.05), c + Vector2(k, -k * 0.4), c + Vector2(k, k * 0.6)])
		draw_colored_polygon(pts, Color("#DAAA00"))


## Four ascending ping bars, colored like FeStyle.ping_color.
class PingBars extends Control:
	var ping := -1

	func _draw() -> void:
		var col := Color("#5E5B56")
		var lit := 0
		if ping >= 0:
			if ping < 60:
				col = Color("#5BE3A8")
				lit = 4
			elif ping < 120:
				col = Color("#F2B33D")
				lit = 3
			else:
				col = Color("#FF5A5F")
				lit = 1
		var bw := 5.0
		var gap := 2.0
		var base_y := size.y * 0.5 + 10
		for i in 4:
			var h := 6.0 + i * 4.0
			draw_rect(Rect2(i * (bw + gap), base_y - h, bw, h), col if i < lit else Color(1, 1, 1, 0.12))
