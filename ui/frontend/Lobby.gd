extends Control
## BOILER DOWN lobby (Lobby.tscn). Spec: ui/frontend/FRONTEND_SPEC.md "Lobby.tscn".
## Top bar (logo, LAN LOBBY · host · IP:port + COPY, squad count, LEAVE), 5 tall PlayerCards,
## host-only mode/difficulty selectors, loadout picker, READY/CANCEL (clients), START (host,
## enabled only when everyone is ready, with tooltip + visible reason line), toasts.
## All Net access goes through FeApi (guarded). Works offline/solo (start_offline -> START allowed).
## `fe_demo(state)` / `set_fake_session(...)` drive the UI with fake players (capture + tests).
## No class_name on purpose.

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeButton := preload("res://ui/frontend/FeButton.gd")
const FeApi := preload("res://ui/frontend/FeApi.gd")
const Toasts := preload("res://ui/frontend/Toasts.gd")
const PlayerCard := preload("res://ui/frontend/PlayerCard.gd")
const LoadoutPicker := preload("res://ui/frontend/LoadoutPicker.gd")

const BACKDROP_SCRIPT := "res://ui/frontend/TitleBackdrop.gd"
const LEGACY_TITLE_SCENE := "res://ui/TitleScreen.tscn"
const MAX_SLOTS := 5
const CARD_SIZE := Vector2(352, 736)
const TIPS: Array[String] = [
	"Revive teammates before they Drop the Class.",
	"Rest stops heal, restock and sell upgrades. Chick-fil-A is closed on Sundays.",
	"Weakpoints take extra damage. Aim like it's on the final.",
	"EMP the Hot-Box hatches, then pour it on.",
	"Orange barrels confuse robots too. Welcome to West Lafayette.",
]
const SOLO_TIPS: Array[String] = [
	"Nobody's coming to revive you. Play it like a closed-book exam.",
	"Rest stops heal, restock and sell upgrades. Spend early, spend often.",
	"The Detour Wall buys a solo player time. Robots respect road work.",
]
var _tip_mode: int = -1

var _demo: bool = false
var _fake: Dictionary = {}          # {players, local_id, host, solo, options, host_ip}
var _options: Dictionary = {"mode": "short", "difficulty": "normal"}
var _loadout: Dictionary = {}
var _leaving: bool = false
var _net_bound: bool = false
var _intro_done: bool = false

var _main: MarginContainer
var _cards_row: HBoxContainer
var _cards: Array = []
var _lobby_kicker: Label
var _host_lbl: Label
var _copy_btn: Button
var _squad_num: Label
var _leave_btn: Button
var _mode_sel: Selector
var _diff_sel: Selector
var _mode_info: Label
var _diff_info: Label
var _settings_tag: Label
var _loadout_btn: Button
var _ready_btn: Button
var _start_btn: Button
var _reason_lbl: Label
var _reason_dot: ColorRect
var _tip_lbl: Label
var _toasts: Control
var _picker: Control
var _confirm: Control
var _confirm_body: Label
var _confirm_stay: Button
var _ping_timer: Timer
var _saved_focus: Dictionary = {}


# ================================================================= lifecycle
func _ready() -> void:
	_build()
	_loadout = LoadoutPicker.sanitize(FeApi.get_setting(&"network", &"last_loadout", {}))
	_bind_net()
	# Landed here without a session (e.g. lobby opened directly): run as a solo lobby.
	var n := FeApi.net()
	if n != null and FeApi.players().is_empty() and not FeApi.is_online():
		FeApi.start_offline(FeApi.player_name())
	var mo := FeApi.match_options()
	_client_opts = mo.duplicate()  # baseline: options received on join don't toast
	var synced: Variant = n.get(&"_opts_synced") if n != null else null
	_client_synced = synced == true  # Net already applied the join snapshot before we opened
	for k in ["mode", "difficulty"]:
		if mo.has(k):
			_options[k] = str(mo[k])
	if FeApi.is_host() and FeApi.is_online():
		_push_host_choice()
	_push_local_loadout_if_missing()
	FeApi.music(&"menu")
	_ping_timer = Timer.new()
	_ping_timer.wait_time = 2.0
	_ping_timer.autostart = true
	_ping_timer.timeout.connect(_refresh_pings)
	add_child(_ping_timer)
	refresh()
	_play_intro()
	_focus_primary.call_deferred()


func _exit_tree() -> void:
	_unbind_net()


func _bind_net() -> void:
	var n := FeApi.net()
	if n == null or _net_bound:
		return
	_net_bound = true
	FeApi.connect_safe(n, &"player_list_changed", _on_players_changed)
	FeApi.connect_safe(n, &"session_ended", _on_session_ended)
	FeApi.connect_safe(n, &"match_options_changed", _on_options_changed)
	FeApi.connect_safe(n, &"match_loading", _on_match_loading)


func _unbind_net() -> void:
	var n := FeApi.net()
	if n == null:
		return
	FeApi.disconnect_safe(n, &"player_list_changed", _on_players_changed)
	FeApi.disconnect_safe(n, &"session_ended", _on_session_ended)
	FeApi.disconnect_safe(n, &"match_options_changed", _on_options_changed)
	FeApi.disconnect_safe(n, &"match_loading", _on_match_loading)
	_net_bound = false


# ================================================================= data access (real or fake)
func _players() -> Dictionary:
	if _demo:
		return _fake.get("players", {}) as Dictionary
	return FeApi.players()


func _is_host() -> bool:
	return bool(_fake.get("host", true)) if _demo else FeApi.is_host()


func _local_id() -> int:
	return int(_fake.get("local_id", 1)) if _demo else FeApi.local_peer_id()


func _is_solo() -> bool:
	if _demo:
		return bool(_fake.get("solo", false))
	return not FeApi.is_online()


func _current_options() -> Dictionary:
	if _demo:
		var fo: Dictionary = _fake.get("options", {}) as Dictionary
		if not fo.is_empty() and not _is_host():
			return fo
		return _options
	if _is_host():
		return _options
	var mo := FeApi.match_options()
	return mo if not mo.is_empty() else {"mode": "short", "difficulty": "normal"}


func _ping(id: int) -> int:
	if _demo:
		var p: Dictionary = _players().get(id, {}) as Dictionary
		return int(p.get("ping", -1))
	return FeApi.ping_ms(id)  # Net.get_ping: 0 = self, -1 = unknown (host broadcasts every 2 s)


func _sorted_ids(ps: Dictionary) -> Array:
	var ids: Array = []
	for k in ps.keys():
		ids.append(int(k))
	ids.sort()
	return ids


func _pget(ps: Dictionary, id: int) -> Dictionary:
	if ps.has(id):
		return ps[id] as Dictionary
	if ps.has(str(id)):
		return ps[str(id)] as Dictionary
	return {}


func _host_name() -> String:
	var ps := _players()
	var hp := _pget(ps, 1)
	if not hp.is_empty():
		return str(hp.get("name", "Host"))
	return FeApi.player_name() if _is_host() else "Host"


func _share_address() -> String:
	if _demo:
		return str(_fake.get("host_ip", "192.168.1.23:%d" % FeApi.game_port()))
	# Real session address: read the live ENet peer (actual bound / joined port), never defaults.
	var ip := ""
	var port := FeApi.game_port()
	var mp: MultiplayerPeer = get_tree().root.multiplayer.multiplayer_peer if is_inside_tree() else null
	var enet: ENetMultiplayerPeer = mp as ENetMultiplayerPeer
	if _is_host():
		var ips := FeApi.local_ips()
		ip = ips[0] if ips.size() > 0 else "127.0.0.1"
		if enet != null and enet.host != null:
			var lp := enet.host.get_local_port()
			if lp > 0:
				port = lp
	else:
		var api := FeApi.join_address().strip_edges()  # "" when unknown
		if api.count(":") == 1:
			return api
		ip = api
		var pp: ENetPacketPeer = enet.get_peer(1) if enet != null else null
		if pp != null:
			if ip == "":
				ip = pp.get_remote_address()
			port = pp.get_remote_port()
		if ip == "":
			ip = FeApi.last_ip()
			if ip.count(":") == 1:
				var parts := ip.split(":")
				ip = parts[0]
				if parts[1].is_valid_int():
					port = parts[1].to_int()
	return "%s:%d" % [ip, port]


# ================================================================= START logic (pure + testable)
## "" when the host may start; otherwise a human reason. `players`: id -> {name, ready}.
## The host itself never has to ready up (START is its ready). No players = offline solo = allowed.
static func compute_start_reason(players: Dictionary, host: bool, local_id: int) -> String:
	if not host:
		return "Only the host can start the match"
	if players.is_empty():
		return ""
	var waiting: Array[String] = []
	var ids: Array = []
	for k in players.keys():
		ids.append(int(k))
	ids.sort()
	for id in ids:
		if id == local_id:
			continue
		var p: Variant = players.get(id, players.get(str(id), {}))
		if p is Dictionary and not bool((p as Dictionary).get("ready", false)):
			waiting.append(str((p as Dictionary).get("name", "Player")))
	if waiting.is_empty():
		return ""
	if waiting.size() == 1:
		return "Waiting for %s to ready up" % waiting[0]
	return "Waiting for %d players to ready up (%s)" % [waiting.size(), ", ".join(waiting)]


func start_reason() -> String:
	if _demo:
		return compute_start_reason(_players(), _is_host(), _local_id())
	if FeApi.net() == null or FeApi.players().is_empty():
		return compute_start_reason(_players(), _is_host(), _local_id())
	return FeApi.can_start_reason()  # Net.can_start_reason(): "" = allowed


# ================================================================= build
func _build() -> void:
	theme = FeStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_background()

	_main = MarginContainer.new()
	_main.name = "Main"
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		_main.add_theme_constant_override("margin_" + side, FeStyle.SAFE_MARGIN)
	_main.add_theme_constant_override("margin_top", 44)
	_main.add_theme_constant_override("margin_bottom", FeStyle.SAFE_MARGIN + 28)  # status line clear of the 64 px safe area
	add_child(_main)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	_main.add_child(col)
	col.add_child(_build_top_bar())
	col.add_child(_vspace(34))
	col.add_child(_build_heading())
	col.add_child(_vspace(30))
	_cards_row = HBoxContainer.new()
	_cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cards_row.name = "Cards"
	_cards_row.alignment = BoxContainer.ALIGNMENT_BEGIN  # left edge on the page margin, slack on the right
	_cards_row.add_theme_constant_override("separation", 30)
	for i in MAX_SLOTS:
		var card: Control = PlayerCard.new()
		card.name = "Card%d" % (i + 1)
		card.custom_minimum_size = CARD_SIZE
		card.size_flags_vertical = Control.SIZE_SHRINK_CENTER  # fixed height: no stretching at 16:10
		card.set("slot_index", i)
		_cards_row.add_child(card)
		_cards.append(card)
	_brief = _build_briefing()
	_brief.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_brief.custom_minimum_size.y = CARD_SIZE.y
	_cards_row.add_child(_brief)
	col.add_child(_cards_row)
	col.add_child(_vspace(30))
	col.add_child(_build_bottom_bar())

	_picker = LoadoutPicker.new()
	_picker.name = "LoadoutPicker"
	_picker.visible = false
	add_child(_picker)
	_picker.connect(&"confirmed", _on_loadout_confirmed)
	_picker.connect(&"cancelled", _on_picker_closed)
	_confirm = _build_confirm()
	add_child(_confirm)
	_toasts = Toasts.new()
	_toasts.name = "Toasts"
	add_child(_toasts)


func _build_background() -> void:
	var base := ColorRect.new()
	base.color = FeStyle.BLACK
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	var has_backdrop := false
	if ResourceLoader.exists(BACKDROP_SCRIPT) or FileAccess.file_exists(BACKDROP_SCRIPT):
		var scr: Variant = load(BACKDROP_SCRIPT)
		if scr is GDScript and (scr as GDScript).can_instantiate():
			var bd: Variant = (scr as GDScript).new()
			if bd is Control:
				var bdc: Control = bd
				bdc.name = "Backdrop"
				bdc.mouse_filter = Control.MOUSE_FILTER_IGNORE
				bdc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				if "dim" in bdc:
					bdc.set("dim", 0.72)
				if "show_moon" in bdc:
					bdc.set("show_moon", false)
				if "parallax" in bdc:
					bdc.set("parallax", false)
				add_child(bdc)
				has_backdrop = true
			elif bd is Node:
				(bd as Node).free()
	var bg := LobbyBackground.new()
	bg.name = "LobbyBackground"
	bg.over_backdrop = has_backdrop
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)


func _build_top_bar() -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 16)
	var bar := HBoxContainer.new()
	bar.name = "TopBar"
	bar.add_theme_constant_override("separation", 22)
	wrap.add_child(bar)
	var logo := LogoMark.new()
	logo.custom_minimum_size = Vector2(64, 64)
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(logo)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", -4)
	lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(lv)
	lv.add_child(FeStyle.heading("Boiler Down", 36, FeStyle.GOLD))
	lv.add_child(FeStyle.kicker("Reclaim West Lafayette", 14, FeStyle.TEXT_DIM, 5))
	bar.add_child(_hspace(18))
	var sep := ColorRect.new()
	sep.color = FeStyle.LINE_STRONG
	sep.custom_minimum_size = Vector2(1, 56)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(sep)
	bar.add_child(_hspace(18))
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 0)
	iv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(iv)
	_lobby_kicker = FeStyle.kicker("LAN Lobby", 16, FeStyle.GOLD, 5)
	iv.add_child(_lobby_kicker)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 14)
	iv.add_child(hrow)
	_host_lbl = FeStyle.label("", 26, &"medium", FeStyle.TEXT)
	_host_lbl.name = "HostLabel"
	_host_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(_host_lbl)
	_copy_btn = FeButton.new().setup("Copy", &"ghost", 18)
	_copy_btn.name = "CopyButton"
	_copy_btn.tooltip_text = "Copy the address so friends can Join by IP"
	_copy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_copy_btn.pressed.connect(_on_copy)
	hrow.add_child(_copy_btn)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)
	var sq := VBoxContainer.new()
	sq.add_theme_constant_override("separation", -6)
	sq.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(sq)
	_squad_box = sq
	var sqk := FeStyle.kicker("Squad", 14, FeStyle.TEXT_DIM, 5)
	sqk.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sq.add_child(sqk)
	_squad_num = FeStyle.label("1/5", 40, &"bold", FeStyle.TEXT)
	_squad_num.name = "SquadCount"
	_squad_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sq.add_child(_squad_num)
	bar.add_child(_hspace(20))
	_leave_btn = FeButton.new().setup("Leave", &"danger", 24)
	_leave_btn.name = "LeaveButton"
	_leave_btn.set("hint", "ESC")
	_leave_btn.set("click_sound", &"back")
	_leave_btn.custom_minimum_size = Vector2(230, 68)
	_leave_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_leave_btn.pressed.connect(_ask_leave)
	bar.add_child(_leave_btn)
	_leave_btn.call(&"_apply_metrics")
	wrap.add_child(FeStyle.hairline(FeStyle.LINE))
	return wrap


var _title_lbl: Label
var _last_sig: String = ""
var _sub_lbl: Label


func _build_heading() -> Control:
	var row := HBoxContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	v.add_child(FeStyle.kicker("Pre-shift briefing", 20, FeStyle.GOLD, 6))
	_title_lbl = FeStyle.heading("Assemble the crew", 76, FeStyle.TEXT)
	v.add_child(_title_lbl)
	_sub_lbl = FeStyle.label("Five Boilermakers. One campus. Zero robots by finals week.", 24, &"medium", FeStyle.TEXT_DIM)
	v.add_child(_sub_lbl)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	var tv := VBoxContainer.new()
	tv.size_flags_vertical = Control.SIZE_SHRINK_END
	tv.add_theme_constant_override("separation", 4)
	row.add_child(tv)
	_tip_box = tv
	var tk := FeStyle.kicker("Field note", 14, FeStyle.TEXT_MUTED, 5)
	tk.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tv.add_child(tk)
	_tip_lbl = FeStyle.label(TIPS[randi() % TIPS.size()], 22, &"medium", FeStyle.TEXT_DIM)
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tv.add_child(_tip_lbl)
	return row


func _build_bottom_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.name = "BottomBar"
	bar.add_theme_constant_override("separation", 32)
	# --- match settings
	var panel := PanelContainer.new()
	panel.name = "MatchSettings"
	panel.add_theme_stylebox_override("panel", FeStyle.box(Color(0.05, 0.05, 0.057, 0.95), FeStyle.LINE, 1,
		[FeStyle.CHAMFER, 0, FeStyle.CHAMFER, 0], Vector4(28, 20, 28, 22)))
	bar.add_child(panel)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 14)
	panel.add_child(pv)
	var ph := HBoxContainer.new()
	pv.add_child(ph)
	ph.add_child(FeStyle.kicker("Match settings", 16, FeStyle.GOLD, 5))
	var phs := Control.new()
	phs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(phs)
	_settings_tag = FeStyle.kicker("Host controls", 14, FeStyle.TEXT_DIM, 4)
	ph.add_child(_settings_tag)
	var sels := HBoxContainer.new()
	sels.add_theme_constant_override("separation", 20)
	pv.add_child(sels)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	sels.add_child(mv)
	_mode_sel = Selector.new()
	_mode_sel.name = "ModeSelector"
	_mode_sel.caption = "MODE"
	_mode_sel.items = FeApi.MODES
	_mode_sel.changed.connect(_on_mode_changed)
	mv.add_child(_mode_sel)
	_mode_info = FeStyle.label("", 19, &"medium", FeStyle.TEXT_DIM)
	mv.add_child(_mode_info)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	sels.add_child(dv)
	_diff_sel = Selector.new()
	_diff_sel.name = "DifficultySelector"
	_diff_sel.caption = "DIFFICULTY"
	_diff_sel.items = FeApi.DIFFICULTIES
	_diff_sel.changed.connect(_on_diff_changed)
	dv.add_child(_diff_sel)
	_diff_info = FeStyle.label("", 19, &"medium", FeStyle.TEXT_DIM)
	dv.add_child(_diff_info)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)

	# --- actions
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 16)
	av.size_flags_vertical = Control.SIZE_SHRINK_END
	bar.add_child(av)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 20)
	brow.alignment = BoxContainer.ALIGNMENT_END
	av.add_child(brow)
	_loadout_btn = FeButton.new().setup("Loadout", &"secondary", 28)
	_loadout_btn.name = "LoadoutButton"
	_loadout_btn.set("hint", "L")
	_loadout_btn.tooltip_text = "Pick your starter gadget"
	_loadout_btn.custom_minimum_size = Vector2(320, 100)
	_loadout_btn.pressed.connect(open_loadout)
	brow.add_child(_loadout_btn)
	_loadout_btn.call(&"_apply_metrics")
	_ready_btn = FeButton.new().setup("Ready", &"primary", 36)
	_ready_btn.name = "ReadyButton"
	_ready_btn.set("hint", "R")
	_ready_btn.custom_minimum_size = Vector2(440, 100)
	_ready_btn.set("click_sound", &"confirm")
	_ready_btn.pressed.connect(_on_ready_pressed)
	brow.add_child(_ready_btn)
	_ready_btn.call(&"_apply_metrics")
	_start_btn = FeButton.new().setup("Start shift", &"primary", 36)
	_start_btn.name = "StartButton"
	_start_btn.custom_minimum_size = Vector2(480, 100)
	_start_btn.set("click_sound", &"start")
	_start_btn.pressed.connect(_on_start_pressed)
	brow.add_child(_start_btn)
	var rrow := HBoxContainer.new()
	rrow.alignment = BoxContainer.ALIGNMENT_END
	rrow.add_theme_constant_override("separation", 12)
	av.add_child(rrow)
	_reason_dot = ColorRect.new()
	_reason_dot.custom_minimum_size = Vector2(10, 10)
	_reason_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_reason_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rrow.add_child(_reason_dot)
	_reason_lbl = FeStyle.label("", 22, &"semibold", FeStyle.TEXT_DIM)
	_reason_lbl.name = "ReasonLabel"
	_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rrow.add_child(_reason_lbl)
	return bar


func _build_confirm() -> Control:
	var root := Control.new()
	root.name = "LeaveConfirm"
	root.visible = false
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(cc)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", FeStyle.box(Color(0.045, 0.045, 0.05, 0.98), Color(FeStyle.ALERT, 0.6), 1,
		[FeStyle.CHAMFER * 2, 0, FeStyle.CHAMFER * 2, 0], Vector4(48, 40, 48, 40)))
	p.custom_minimum_size = Vector2(860, 0)
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	p.add_child(v)
	v.add_child(FeStyle.kicker("Leave lobby", 18, FeStyle.ALERT, 5))
	v.add_child(FeStyle.heading("Clock out early?", 54, FeStyle.TEXT))
	_confirm_body = FeStyle.label("", 24, &"medium", FeStyle.TEXT_DIM)
	_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_confirm_body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 20)
	v.add_child(row)
	_confirm_stay = FeButton.new().setup("Stay", &"secondary", 26)
	_confirm_stay.name = "ConfirmStay"
	_confirm_stay.custom_minimum_size = Vector2(240, 80)
	_confirm_stay.set("click_sound", &"back")
	_confirm_stay.pressed.connect(_close_confirm)
	row.add_child(_confirm_stay)
	var go: Button = FeButton.new().setup("Leave", &"danger", 26)
	go.name = "ConfirmLeave"
	go.custom_minimum_size = Vector2(240, 80)
	go.set("click_sound", &"leave")
	go.pressed.connect(_do_leave)
	row.add_child(go)
	return root


func _vspace(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _hspace(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _vexpand() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size = Vector2(0, 20)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


# ================================================================= solo briefing
const ROUTES := {
	"short": [
		["drop", "Bell Tower Plaza", "Drop in. Starter shop, no robots."],
		["sector", "Sector A", "3 objectives, then take the rest stop"],
		["sector", "Sector B", "3 objectives. Hunger raids begin."],
		["boss", "Union Mainframe", "Final landmark at the PMU"],
	],
	"full": [
		["drop", "Bell Tower Plaza", "Drop in. Starter shop, no robots."],
		["sector", "Sector A", "3 objectives, then take the rest stop"],
		["sector", "Sector B", "Hunger raids begin"],
		["boss", "Mid-boss", "Whichever landmark borders your route"],
		["sector", "Sector C", "Highest spawn budget of the run"],
		["boss", "Carillon Overlord", "Final boss at the Bell Tower"],
	],
	"dead": [
		["drop", "Bell Tower Plaza", "Last quiet minute of the week"],
		["sector", "Sectors A + B", "3 objectives each, raids from the start"],
		["boss", "Mid-boss", "No retakes. A wipe ends the run."],
		["sector", "Sectors C + D", "Maximum spawn budget"],
		["boss", "Carillon Overlord", "Final boss at the Bell Tower"],
	],
}
const SOLO_RULES: Array[String] = [
	"2 self-revives per run (Dining Dollars), 5 s each",
	"Pete-Bot sidekick deploys free and stays all match",
	"Rest-stop defenses last 60 s instead of 75 s",
	"Waves scale down to a crew of one",
]
const DIFF_NOTES := {
	"easy": "Learn the route. Softer robots, more time to recover.",
	"normal": "The intended fight. Every sector asks for a plan.",
	"hard": "Harder-hitting robots. Second chances run out fast.",
}
const CONTROLS: Array = [
	["WASD", "Move"], ["Shift", "Sprint"], ["E", "Interact"], ["G", "Gadget"],
	["R", "Reload"], ["M", "Map"],
]

var _brief: PanelContainer
var _brief_mode: Label
var _brief_meta: Label
var _brief_diff: Label
var _brief_diff_body: Label
var _brief_route: RouteList
var _brief_kit: VBoxContainer
var _brief_tip: Label
var _squad_box: Control
var _tip_box: Control


func _brief_col(title: String, ratio: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_stretch_ratio = ratio
	v.add_theme_constant_override("separation", 14)
	v.add_child(FeStyle.kicker(title, 20, FeStyle.GOLD, 5))
	return v


func _vline() -> ColorRect:
	var l := ColorRect.new()
	l.color = FeStyle.LINE
	l.custom_minimum_size = Vector2(1, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_briefing() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "SoloBriefing"
	p.visible = false
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", FeStyle.box(Color(0.05, 0.05, 0.057, 0.96), FeStyle.LINE_STRONG, 1,
		[FeStyle.CHAMFER * 2, 0, FeStyle.CHAMFER * 2, 0], Vector4(44, 34, 44, 30)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	p.add_child(v)
	# header
	var hr := HBoxContainer.new()
	v.add_child(hr)
	hr.add_child(FeStyle.kicker("Shift briefing", 20, FeStyle.GOLD, 6))
	var hs := Control.new()
	hs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hr.add_child(hs)
	_brief_meta = FeStyle.kicker("", 20, FeStyle.TEXT_DIM, 4)
	hr.add_child(_brief_meta)
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 26)
	v.add_child(tr)
	_brief_mode = FeStyle.heading("", 60, FeStyle.TEXT)
	tr.add_child(_brief_mode)
	_brief_diff = FeStyle.kicker("", 22, FeStyle.GOLD_HOT, 4)
	_brief_diff.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.add_child(_brief_diff)
	v.add_child(FeStyle.hairline(FeStyle.LINE))
	# body: route | rules + grading | kit + controls
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 40)
	v.add_child(body)
	var c1 := _brief_col("The route", 1.15)
	body.add_child(c1)
	_brief_route = RouteList.new()
	_brief_route.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c1.add_child(_brief_route)
	body.add_child(_vline())
	var c2 := _brief_col("Solo rules", 1.0)
	body.add_child(c2)
	for r in SOLO_RULES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var dot := ColorRect.new()
		dot.color = FeStyle.GOLD
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var rl := FeStyle.label(r, 22, &"medium", FeStyle.TEXT)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(rl)
		c2.add_child(row)
	c2.add_child(_vspace(14))
	c2.add_child(FeStyle.kicker("Your job", 20, FeStyle.GOLD, 5))
	var job := FeStyle.label("Take campus back one sector at a time. Capture rest stops to eat, heal, shop and fix your gear.", 22, &"medium", FeStyle.TEXT_DIM)
	job.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c2.add_child(job)
	c2.add_child(_vexpand())
	c2.add_child(FeStyle.kicker("Grading", 20, FeStyle.GOLD, 5))
	_brief_diff_body = FeStyle.label("", 22, &"medium", FeStyle.TEXT_DIM)
	_brief_diff_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c2.add_child(_brief_diff_body)
	body.add_child(_vline())
	var c3 := _brief_col("Your kit", 1.0)
	body.add_child(c3)
	_brief_kit = VBoxContainer.new()
	_brief_kit.add_theme_constant_override("separation", 10)
	c3.add_child(_brief_kit)
	c3.add_child(_vexpand())
	c3.add_child(FeStyle.kicker("Controls", 20, FeStyle.GOLD, 5))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 12)
	for k in CONTROLS:
		grid.add_child(FeStyle.keycap(str(k[0]), str(k[1])))
	c3.add_child(grid)
	v.add_child(FeStyle.hairline(FeStyle.LINE))
	# footer tip
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 18)
	v.add_child(fr)
	var fk := FeStyle.kicker("Field note", 20, FeStyle.GOLD, 5)
	fk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fr.add_child(fk)
	_brief_tip = FeStyle.label("", 22, &"medium", FeStyle.TEXT_DIM)
	_brief_tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brief_tip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fr.add_child(_brief_tip)
	return p


func _refresh_briefing(mode: Dictionary, diff: Dictionary) -> void:
	if _brief == null:
		return
	_brief_mode.text = str(mode.get("name", "")).to_upper()
	_brief_meta.text = "~%d MIN  ·  OFFLINE  ·  1 PLAYER" % int(mode.get("minutes", 0))
	_brief_diff.text = str(diff.get("name", "")).to_upper()
	_brief_diff_body.text = str(DIFF_NOTES.get(str(diff.get("id", "normal")), str(diff.get("blurb", ""))))
	_brief_route.set_steps(ROUTES.get(str(mode.get("id", "short")), ROUTES["short"]) as Array)
	for ch in _brief_kit.get_children():
		ch.queue_free()
	var my_lo: Variant = _pget(_players(), _local_id()).get("loadout", {})
	if not (my_lo is Dictionary) or (my_lo as Dictionary).is_empty():
		my_lo = _loadout
	for row in LoadoutPicker.summary_rows(my_lo):
		var rr: Array = row
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 16)
		var tg := FeStyle.kicker(str(rr[0]), 20, FeStyle.TEXT_MUTED, 3)
		tg.custom_minimum_size = Vector2(64, 0)
		h.add_child(tg)
		var nm := FeStyle.label(str(rr[1]), 24, &"semibold", FeStyle.TEXT)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.add_child(nm)
		_brief_kit.add_child(h)
	var hint := HBoxContainer.new()
	hint.add_theme_constant_override("separation", 12)
	var hl := FeStyle.label("Change it with", 20, &"medium", FeStyle.TEXT_DIM)
	hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.add_child(hl)
	hint.add_child(FeStyle.keycap("L", "Loadout"))
	_brief_kit.add_child(hint)
	if _brief_tip.text == "":
		_brief_tip.text = SOLO_TIPS[0] if _demo else SOLO_TIPS[randi() % SOLO_TIPS.size()]


# ================================================================= refresh
func refresh() -> void:
	if _cards.is_empty():
		return
	var ps := _players()
	var ids := _sorted_ids(ps)
	var me := _local_id()
	var host := _is_host()
	var solo := _is_solo()
	var addr := _share_address()
	for i in MAX_SLOTS:
		var card: Control = _cards[i]
		if i < ids.size():
			var id: int = ids[i]
			var p := _pget(ps, id)
			var lo: Variant = p.get("loadout", {})
			if id == me and (not (lo is Dictionary) or (lo as Dictionary).is_empty()):
				lo = _loadout
			card.call(&"set_player", {
				"id": id, "name": str(p.get("name", "Player")), "color": int(p.get("color", i)),
				"ready": bool(p.get("ready", false)), "host": id == 1, "local": id == me,
				"loadout_rows": LoadoutPicker.summary_rows(lo), "ping": _ping(id), "solo": solo,
			})
		else:
			card.call(&"set_empty", addr, solo)

	if not _demo:
		var rdy: Array = []
		for rid in ids:
			if bool(_pget(ps, rid).get("ready", false)):
				rdy.append(rid)
		var sig := "LOBBY_STATE local=%d host=%s solo=%s ids=%s ready=%s reason='%s'" % [me, str(host), str(solo), str(ids), str(rdy), start_reason()]
		if sig != _last_sig:
			_last_sig = sig
			print(sig)

	# top bar
	var want_tip := 1 if solo else 0
	if want_tip != _tip_mode and _tip_lbl != null:
		_tip_mode = want_tip
		var tips: Array[String] = SOLO_TIPS if solo else TIPS
		_tip_lbl.text = tips[0] if _demo else tips[randi() % tips.size()]
	if _title_lbl != null:
		_title_lbl.text = ("Going in alone" if solo else "Assemble the crew").to_upper()
		_sub_lbl.text = "One Boilermaker. One campus. Bring a sledge and a plan." if solo else "Five Boilermakers. One campus. Zero robots by finals week."
	if solo:
		_lobby_kicker.text = "SOLO SHIFT  ·  OFFLINE"
		_host_lbl.text = "Just you versus a campus full of robots"
		_copy_btn.visible = false
	else:
		_lobby_kicker.text = "LAN LOBBY"
		_host_lbl.text = "Host: %s   ·   IP %s" % [_host_name(), addr]
		_copy_btn.visible = true
	_squad_num.text = "%d/%d" % [maxi(ids.size(), 1), MAX_SLOTS]
	if _squad_box != null:
		_squad_box.visible = not solo
	if _tip_box != null:
		_tip_box.visible = not solo
	for ci in range(1, MAX_SLOTS):
		(_cards[ci] as Control).visible = not solo
	if _brief != null:
		_brief.visible = solo

	# match settings
	var opts := _current_options()
	var mi := _index_of(FeApi.MODES, str(opts.get("mode", "short")))
	var di := _index_of(FeApi.DIFFICULTIES, str(opts.get("difficulty", "normal")))
	_mode_sel.set_index(mi)
	_diff_sel.set_index(di)
	_mode_sel.set_editable(host)
	_diff_sel.set_editable(host)
	var m: Dictionary = FeApi.MODES[mi]
	var d: Dictionary = FeApi.DIFFICULTIES[di]
	_mode_info.text = "%s  ·  ~%d min" % [str(m["blurb"]), int(m["minutes"])]
	_diff_info.text = str(d["blurb"])
	if solo:
		_refresh_briefing(m, d)
	_settings_tag.text = "SHIFT SETTINGS" if solo else ("HOST CONTROLS" if host else "SET BY HOST")
	_settings_tag.add_theme_color_override("font_color", FeStyle.TEXT_DIM if host else FeStyle.TEXT_MUTED)

	# actions
	var local_ready := bool(_pget(ps, me).get("ready", false))
	_ready_btn.visible = not host
	_start_btn.visible = host
	if host:
		var reason := start_reason()
		_start_btn.disabled = reason != ""
		_start_btn.tooltip_text = reason
		if reason != "":
			_set_reason(reason, FeStyle.WARN)
		elif solo:
			_set_reason("Solo shift. The robots won't wait forever.", FeStyle.READY)
		else:
			_set_reason("Everyone's ready. Boiler up!", FeStyle.READY)
		_start_btn.queue_redraw()
	else:
		var want := "Cancel" if local_ready else "Ready"
		var style: StringName = &"secondary" if local_ready else &"primary"
		if _ready_btn.text != want.to_upper() or _ready_btn.get("style") != style:
			_ready_btn.call(&"setup", want, style, 36)
		_ready_btn.tooltip_text = "Un-ready" if local_ready else "Tell the host you're good to go"
		if local_ready:
			_set_reason("Ready. Waiting for %s to start the shift…" % _host_name(), FeStyle.READY)
		else:
			_set_reason("Ready up when your loadout is set", FeStyle.WARN)


func _set_reason(text: String, col: Color) -> void:
	_reason_lbl.text = text
	_reason_lbl.add_theme_color_override("font_color", col.lerp(FeStyle.TEXT, 0.25))
	_reason_dot.color = col


func _index_of(list: Array, id: String) -> int:
	for i in list.size():
		if str((list[i] as Dictionary)["id"]) == id:
			return i
	return 0


func _refresh_pings() -> void:
	var ps := _players()
	var ids := _sorted_ids(ps)
	for i in mini(ids.size(), MAX_SLOTS):
		(_cards[i] as Control).call(&"set_ping", _ping(int(ids[i])))


func _play_intro() -> void:
	if _intro_done:
		return
	_intro_done = true
	for i in _cards.size():
		(_cards[i] as Control).call(&"intro", 0.04 * i)


func _focus_primary() -> void:
	if _picker.visible or _confirm.visible:
		return
	if _start_btn.visible and not _start_btn.disabled:
		_start_btn.grab_focus()
	elif _ready_btn.visible:
		_ready_btn.grab_focus()
	else:
		_loadout_btn.grab_focus()


# ================================================================= actions
func _on_players_changed() -> void:
	if _demo or _leaving:
		return
	_push_local_loadout_if_missing()
	refresh()


func _on_options_changed(opts: Variant = null) -> void:
	if _demo:
		return
	if _is_host() and opts is Dictionary:
		for k in ["mode", "difficulty"]:
			if (opts as Dictionary).has(k):
				_options[k] = str((opts as Dictionary)[k])
	elif opts is Dictionary:
		_note_client_option_change(opts as Dictionary)
	refresh()


# Client: host option changes un-ready everyone (Net rule) -> one toast per change batch.
var _client_opts: Dictionary = {}
var _client_synced: bool = false
var _opt_changed_keys: Array[String] = []
var _opt_timer: Timer
## Test hook: texts of the "Host changed … ready up again" toasts shown so far.
var opt_toasts: Array[String] = []


func _note_client_option_change(opts: Dictionary) -> void:
	# The join snapshot is not a "change": until the first sync, just take it as the baseline.
	var first := not _client_synced
	_client_synced = true
	for k: String in ["mode", "difficulty"]:
		if opts.has(k):
			var v := str(opts[k])
			if not first and _client_opts.has(k) and str(_client_opts[k]) != v and not _opt_changed_keys.has(k):
				_opt_changed_keys.append(k)
			_client_opts[k] = v
	if _opt_changed_keys.is_empty() or not is_inside_tree():
		return
	if _opt_timer == null:
		_opt_timer = Timer.new()
		_opt_timer.one_shot = true
		_opt_timer.wait_time = 1.0
		_opt_timer.timeout.connect(_flush_option_toast)
		add_child(_opt_timer)
	_opt_timer.start()  # restart: rapid selector cycling on the host = one toast


func _flush_option_toast() -> void:
	if _opt_changed_keys.is_empty():
		return
	var what := " and ".join(PackedStringArray(_opt_changed_keys))
	_opt_changed_keys.clear()
	var text := "Host changed %s — ready up again" % what
	opt_toasts.append(text)
	if _toasts != null:
		_toasts.call(&"show_toast", text, &"warn")
	refresh()  # READY button re-reads our ready flag from Net


## Host opened the lobby without the FrontEnd passing options (e.g. CLI --host): push the last
## HostPanel choice once. Non-default values Net already has (passed in) are kept.
func _push_host_choice() -> void:
	var defaults := {"mode": "short", "difficulty": "normal"}
	var keys := {"mode": &"last_mode", "difficulty": &"last_difficulty"}
	var lists := {"mode": FeApi.MODES, "difficulty": FeApi.DIFFICULTIES}
	for k in ["mode", "difficulty"]:
		var want := str(FeApi.get_setting(&"network", keys[k], defaults[k]))
		if str(_options.get(k, defaults[k])) != str(defaults[k]) or want == str(defaults[k]):
			continue
		if _index_of(lists[k] as Array, want) < 0:
			continue
		_options[k] = want
		FeApi.set_match_option(StringName(k), StringName(want))


func _on_match_loading(_scene: String = "", _mode: String = "") -> void:
	_leaving = true
	if _toasts != null:
		_toasts.call(&"show_toast", "Clocking in… loading campus", &"ok")


func _push_local_loadout_if_missing() -> void:
	if _demo or FeApi.net() == null:
		return
	var me := FeApi.local_peer_id()
	var p := _pget(FeApi.players(), me)
	if p.is_empty():
		return
	var lo: Variant = p.get("loadout", {})
	if not (lo is Dictionary) or (lo as Dictionary).is_empty():
		FeApi.set_loadout(_loadout)


func _on_copy() -> void:
	var addr := _share_address()
	DisplayServer.clipboard_set(addr)
	_toasts.call(&"show_toast", "Copied %s. Send it to your squad." % addr, &"ok")


func _on_mode_changed(i: int) -> void:
	if not _is_host():
		return
	_options["mode"] = str(FeApi.MODES[i]["id"])
	if not _demo:
		FeApi.set_match_option(&"mode", StringName(_options["mode"]))
	refresh()


func _on_diff_changed(i: int) -> void:
	if not _is_host():
		return
	_options["difficulty"] = str(FeApi.DIFFICULTIES[i]["id"])
	if not _demo:
		FeApi.set_match_option(&"difficulty", StringName(_options["difficulty"]))
	refresh()


func _on_ready_pressed() -> void:
	if _is_host():
		return
	var me := _local_id()
	var now := bool(_pget(_players(), me).get("ready", false))
	FeApi.ui_sound(&"unready" if now else &"ready")
	if _demo:
		var ps: Dictionary = _fake.get("players", {}) as Dictionary
		if ps.has(me):
			(ps[me] as Dictionary)["ready"] = not now
		refresh()
	else:
		FeApi.set_ready(not now)


func _on_start_pressed() -> void:
	if not _is_host():
		return
	var reason := start_reason()
	if reason != "":
		FeApi.ui_sound(&"error")
		_toasts.call(&"show_toast", reason, &"warn")
		return
	var mode := StringName(str(_current_options().get("mode", "short")))
	if _demo:
		_toasts.call(&"show_toast", "Demo: would start %s" % str(mode), &"info")
		return
	FeApi.set_match_option(&"mode", mode)
	FeApi.set_match_option(&"difficulty", StringName(str(_current_options().get("difficulty", "normal"))))
	_start_btn.disabled = true
	_set_reason("Clocking in…", FeStyle.READY)
	FeApi.start_match(mode)


func open_loadout() -> void:
	if _picker.visible or _confirm.visible:
		return
	FeApi.ui_sound(&"click")
	_set_main_focusable(false)
	var me := _local_id()
	var lo: Variant = _pget(_players(), me).get("loadout", {})
	if not (lo is Dictionary) or (lo as Dictionary).is_empty():
		lo = _loadout
	_picker.call(&"open", lo)


func _on_loadout_confirmed(lo: Dictionary) -> void:
	_loadout = LoadoutPicker.sanitize(lo)
	FeApi.set_setting(&"network", &"last_loadout", _loadout)
	FeApi.ui_sound(&"confirm")
	if _demo:
		var ps: Dictionary = _fake.get("players", {}) as Dictionary
		if ps.has(_local_id()):
			(ps[_local_id()] as Dictionary)["loadout"] = _loadout
	else:
		FeApi.set_loadout(_loadout)
	var g: Dictionary = _loadout.get("gadget1", {}) as Dictionary
	_toasts.call(&"show_toast", "Loadout locked in: %s" % LoadoutPicker.item_name(str(g.get("id", ""))), &"ok")
	_on_picker_closed()
	refresh()


func _on_picker_closed() -> void:
	_set_main_focusable(true)
	_loadout_btn.grab_focus.call_deferred()


func _set_main_focusable(on: bool) -> void:
	if not on:
		_saved_focus.clear()
		for c in _all_controls(_main):
			if c.focus_mode != Control.FOCUS_NONE:
				_saved_focus[c.get_instance_id()] = c.focus_mode
				c.focus_mode = Control.FOCUS_NONE
	else:
		for c in _all_controls(_main):
			var id := c.get_instance_id()
			if _saved_focus.has(id):
				c.focus_mode = _saved_focus[id]
		_saved_focus.clear()


func _all_controls(n: Node) -> Array[Control]:
	var out: Array[Control] = []
	for ch in n.get_children():
		if ch is Control:
			out.append(ch as Control)
		out.append_array(_all_controls(ch))
	return out


func _ask_leave() -> void:
	if _confirm.visible:
		return
	if _is_solo():
		_confirm_body.text = "Back to the main menu. The robots will still be here."
	elif _is_host():
		_confirm_body.text = "You're the host. Leaving closes the lobby and sends everyone back to the menu."
	else:
		_confirm_body.text = "You'll drop out of %s's squad. You can rejoin by IP while they're in the lobby." % _host_name()
	_set_main_focusable(false)
	_confirm.visible = true
	_confirm.modulate.a = 0.0
	_confirm.create_tween().tween_property(_confirm, "modulate:a", 1.0, FeStyle.ANIM)
	_confirm_stay.grab_focus.call_deferred()


func _close_confirm() -> void:
	_confirm.visible = false
	_set_main_focusable(true)
	_focus_primary.call_deferred()


func _do_leave() -> void:
	if _leaving:
		return
	_leaving = true
	FeApi.ui_sound(&"leave")
	if not _demo:
		FeApi.leave_game()
		_goto_frontend()
	else:
		_confirm.visible = false
		_set_main_focusable(true)
		_leaving = false


func _goto_frontend() -> void:
	var path := FeApi.FRONTEND_SCENE if ResourceLoader.exists(FeApi.FRONTEND_SCENE) else LEGACY_TITLE_SCENE
	FeApi.goto_scene(path)


func _on_session_ended(_reason: String = "") -> void:
	if _leaving or _demo:
		return
	_leaving = true
	# Net usually changes scene itself (host lost); only step in if we are still here shortly after.
	get_tree().create_timer(0.4).timeout.connect(_session_fallback)


func _session_fallback() -> void:
	if is_inside_tree() and get_tree().current_scene == self:
		_goto_frontend()


func _unhandled_input(event: InputEvent) -> void:
	if _picker.visible:
		return
	if _confirm.visible:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_close_confirm()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_ask_leave()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_L:
			get_viewport().set_input_as_handled()
			open_loadout()
		elif k == KEY_R and _ready_btn.visible:
			get_viewport().set_input_as_handled()
			_on_ready_pressed()


# ================================================================= demo / tests
## Drive the lobby with fake data (no Net). players: id -> {name, ready, color, loadout, ping}.
func set_fake_session(players: Dictionary, local_id: int, host: bool, solo: bool = false, options: Dictionary = {}) -> void:
	_demo = true
	_fake = {"players": players, "local_id": local_id, "host": host, "solo": solo, "options": options,
		"host_ip": "192.168.1.23:%d" % FeApi.game_port()}
	if host and not options.is_empty():
		for k in options.keys():
			_options[k] = options[k]
	refresh()
	_focus_primary.call_deferred()


func fe_demo(state: String) -> void:
	var lo_a := {"primary": {"id": "zucrow_carbine"}, "secondary": {"id": "slide_rule_sidearm"},
		"melee": {"id": "boilermaker_sledge"}, "gadget1": {"id": "textbook_grenade"}}
	var lo_b := lo_a.duplicate(true)
	lo_b["gadget1"] = {"id": "bluelight_emp"}
	var lo_c := lo_a.duplicate(true)
	lo_c["gadget1"] = {"id": "detour_wall"}
	var roster := {
		1: {"name": "Murad", "ready": false, "color": 0, "loadout": lo_a, "ping": 0},
		2: {"name": "Kenji", "ready": true, "color": 1, "loadout": lo_b, "ping": 18},
		3: {"name": "PriyaR", "ready": false, "color": 2, "loadout": lo_c, "ping": 46},
		4: {"name": "SledgeQueen", "ready": true, "color": 3, "loadout": lo_a, "ping": 92},
		5: {"name": "TrainKid_42", "ready": true, "color": 4, "loadout": lo_b, "ping": 134},
	}
	_tip_lbl.text = TIPS[0]
	_tip_mode = 0
	match state:
		"host_all_ready":
			var ps := roster.duplicate(true)
			for id in ps.keys():
				ps[id]["ready"] = true
			set_fake_session(ps, 1, true, false, {"mode": "full", "difficulty": "hard"})
		"client":
			var ps2 := {}
			for id in [1, 2, 3, 4]:
				ps2[id] = roster[id].duplicate(true)
			ps2[1]["ping"] = 23
			ps2[3]["ping"] = 0
			ps2[3]["ready"] = false
			set_fake_session(ps2, 3, false, false, {"mode": "dead", "difficulty": "normal"})
		"solo":
			var ps3 := {1: roster[1].duplicate(true)}
			set_fake_session(ps3, 1, true, true, {"mode": "short", "difficulty": "easy"})
		"loadout":
			var ps4 := {}
			for id in [1, 2, 3]:
				ps4[id] = roster[id].duplicate(true)
			set_fake_session(ps4, 1, true, false, {"mode": "short", "difficulty": "normal"})
			open_loadout()
			_picker.call(&"select", "gadget1", "bluelight_emp")
		_:  # host_waiting
			var ps5 := {}
			for id in [1, 2, 3]:
				ps5[id] = roster[id].duplicate(true)
			set_fake_session(ps5, 1, true, false, {"mode": "short", "difficulty": "normal"})


## Test helpers.
func get_cards() -> Array:
	return _cards


func is_loadout_open() -> bool:
	return _picker != null and _picker.visible


# ================================================================= inner controls
## Host-editable cycling selector (mouse: click left/right half; keyboard: ←/→, Enter).
class Selector extends Control:
	signal changed(index: int)
	const FS := preload("res://ui/frontend/FeStyle.gd")
	const API := preload("res://ui/frontend/FeApi.gd")
	var caption: String = ""
	var items: Array = []
	var index: int = 0
	var editable: bool = true
	var _h: float = 0.0
	var _flash: float = 0.0
	var _dir: int = 0

	func _init() -> void:
		custom_minimum_size = Vector2(430, 104)
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _ready() -> void:
		mouse_entered.connect(_hov.bind(true))
		mouse_exited.connect(_hov.bind(false))
		focus_entered.connect(_hov.bind(true))
		focus_exited.connect(_hov.bind(false))

	func _hov(on: bool) -> void:
		if not on and has_focus():
			return
		if on and editable and _h < 0.5:
			API.ui_sound(&"hover")
		var tw := create_tween()
		tw.tween_method(_set_h, _h, 1.0 if (on and editable) else 0.0, FS.ANIM_FAST)

	func _set_h(v: float) -> void:
		_h = v
		queue_redraw()

	func _set_flash(v: float) -> void:
		_flash = v
		queue_redraw()

	func set_index(i: int) -> void:
		if items.is_empty():
			return
		var ni := clampi(i, 0, items.size() - 1)
		if ni != index:
			index = ni
			queue_redraw()

	func set_editable(b: bool) -> void:
		if b == editable:
			return
		editable = b
		focus_mode = Control.FOCUS_ALL if b else Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if b else Control.CURSOR_ARROW
		tooltip_text = "" if b else "Only the host can change this"
		if not b:
			_h = 0.0
		queue_redraw()

	func step(d: int) -> void:
		if not editable or items.is_empty():
			return
		index = wrapi(index + d, 0, items.size())
		_dir = d
		API.ui_sound(&"tab")
		var tw := create_tween()
		tw.tween_method(_set_flash, 1.0, 0.0, FS.ANIM)
		changed.emit(index)
		queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		if not editable:
			return
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			step(-1 if (e as InputEventMouseButton).position.x < size.x * 0.3 else 1)
			accept_event()
		elif e.is_action_pressed("ui_left"):
			step(-1)
			accept_event()
		elif e.is_action_pressed("ui_right") or e.is_action_pressed("ui_accept"):
			step(1)
			accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var c := 12.0
		var poly := PackedVector2Array([r.position + Vector2(c, 0), Vector2(r.end.x, 0), Vector2(r.end.x, r.end.y - c),
			Vector2(r.end.x - c, r.end.y), Vector2(0, r.end.y), Vector2(0, c)])
		var bg := Color(0.07, 0.07, 0.08, 0.96).lerp(FS.PANEL_HOVER, _h)
		if not editable:
			bg = Color(0.045, 0.045, 0.05, 0.96)
		draw_colored_polygon(poly, bg)
		if _flash > 0.001:
			draw_colored_polygon(poly, Color(FS.GOLD, 0.10 * _flash))
		var closed := poly.duplicate()
		closed.append(poly[0])
		var bc := FS.LINE_STRONG.lerp(FS.GOLD, _h)
		if has_focus():
			bc = FS.GOLD_HOT
		if not editable:
			bc = FS.LINE
		draw_polyline(closed, bc, 2.0 if has_focus() else 1.2, true)
		var kf := FS.tracked(&"semibold", 4)
		draw_string(kf, Vector2(22, 32), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, FS.GOLD if editable else FS.TEXT_DIM)
		if not editable:
			var lx := 22.0 + kf.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 14.0
			var lc := Vector2(lx + 7, 24)
			draw_arc(lc + Vector2(0, -3), 4.5, PI, TAU, 10, FS.TEXT_MUTED, 2.0, true)
			draw_rect(Rect2(lc + Vector2(-6.5, -3), Vector2(13, 10)), FS.TEXT_MUTED)
		# pips
		for i in items.size():
			var px := size.x - 22.0 - (items.size() - 1 - i) * 16.0 - 8.0
			var on := i == index
			draw_rect(Rect2(px, 20, 9, 9), (FS.GOLD_HOT if editable else FS.TEXT_DIM) if on else Color(1, 1, 1, 0.14))
		# value
		var val := ""
		if index < items.size():
			val = str((items[index] as Dictionary).get("name", "")).to_upper()
		var vf := FS.tracked(&"bold", 2)
		var vx := 22.0
		var vw := size.x - 44.0
		if editable:
			vx = 56.0
			vw = size.x - 112.0
		var off := -10.0 * _flash * float(_dir)
		var vfs := 30
		while vfs > 18 and vf.get_string_size(val, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs).x > vw:
			vfs -= 1
		draw_string(vf, Vector2(vx + off, 80), val, HORIZONTAL_ALIGNMENT_CENTER, vw, vfs,
			FS.TEXT if editable else FS.TEXT_DIM.lerp(FS.TEXT, 0.4))
		if editable:
			var ac := Color(FS.GOLD, 0.55 + 0.45 * _h)
			var cy := 69.0
			draw_polyline(PackedVector2Array([Vector2(36, cy - 11), Vector2(25, cy), Vector2(36, cy + 11)]), ac, 2.5, true)
			draw_polyline(PackedVector2Array([Vector2(size.x - 36, cy - 11), Vector2(size.x - 25, cy), Vector2(size.x - 36, cy + 11)]), ac, 2.5, true)


## Small hex-nut brand mark (drawn).
class LogoMark extends Control:
	const FS := preload("res://ui/frontend/FeStyle.gd")

	func _draw() -> void:
		var c := size * 0.5
		var rad := minf(size.x, size.y) * 0.5 - 2.0
		var hex := PackedVector2Array()
		for i in 6:
			var a := PI / 6.0 + TAU * float(i) / 6.0
			hex.append(c + Vector2(cos(a), sin(a)) * rad)
		draw_colored_polygon(hex, FS.GOLD_HOT)
		var inner := PackedVector2Array()
		for i in 6:
			var a2 := PI / 6.0 + TAU * float(i) / 6.0
			inner.append(c + Vector2(cos(a2), sin(a2)) * (rad - 5.0))
		inner.append(inner[0])
		draw_polyline(inner, Color(0, 0, 0, 0.35), 1.5, true)
		draw_circle(c, rad * 0.46, FS.BLACK)
		draw_arc(c, rad * 0.46, 0, TAU, 32, Color(0, 0, 0, 0.5), 2.0, true)
		# steam wisps rising through the bore
		draw_arc(c + Vector2(-4, 2), rad * 0.22, PI * 1.1, PI * 1.9, 10, FS.GOLD, 2.5, true)
		draw_arc(c + Vector2(4, -2), rad * 0.22, PI * 0.1, PI * 0.9, 10, FS.GOLD, 2.5, true)


## Fallback / overlay background: dusk gradient, rivet grid, girder truss, gold glow, vignette.
class LobbyBackground extends Control:
	const FS := preload("res://ui/frontend/FeStyle.gd")
	var over_backdrop: bool = false
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if not over_backdrop:
			draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
				PackedColorArray([Color("#101014"), Color("#0d0d11"), Color("#15120c"), Color("#17130d")]))
			# skyline silhouette band (bell tower, water tower, arches) far behind
			_skyline(w, h)
			# rivet grid
			var step := 64.0
			var y := step * 0.5
			while y < h:
				var x := step * 0.5
				while x < w:
					draw_rect(Rect2(x, y, 2, 2), Color(1, 1, 1, 0.025))
					x += step
				y += step
		else:
			draw_rect(Rect2(0, 0, w, h), Color(0.02, 0.02, 0.025, 0.35))
		# gold glow behind the cards
		var gc := Vector2(w * 0.5, h * 0.55)
		for i in 14:
			var rr := 1300.0 - i * 80.0
			draw_set_transform(gc, 0.0, Vector2(1.0, 0.42))
			draw_circle(Vector2.ZERO, rr, Color(FS.GOLD_HOT, 0.006 + i * 0.0012))
		draw_set_transform(Vector2.ZERO)
		# girder truss along the bottom
		var ty := h - 210.0
		var tc := Color(FS.GOLD, 0.055)
		draw_line(Vector2(0, ty), Vector2(w, ty), tc, 2.0)
		draw_line(Vector2(0, ty + 70), Vector2(w, ty + 70), tc, 2.0)
		var x2 := 0.0
		var up := true
		while x2 < w:
			draw_line(Vector2(x2, ty + (70 if up else 0)), Vector2(x2 + 70, ty + (0 if up else 70)), tc, 1.5)
			up = not up
			x2 += 70.0
		# slow light sweep
		var sx := fmod(_t * 90.0, w + 1200.0) - 600.0
		draw_polygon(PackedVector2Array([Vector2(sx, 0), Vector2(sx + 220, 0), Vector2(sx - 380, h), Vector2(sx - 600, h)]),
			PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.018), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)]))
		# vignette
		var vc := Color(0, 0, 0, 0.55)
		var cl := Color(0, 0, 0, 0)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 260), Vector2(0, 260)]), PackedColorArray([vc, vc, cl, cl]))
		draw_polygon(PackedVector2Array([Vector2(0, h - 300), Vector2(w, h - 300), Vector2(w, h), Vector2(0, h)]), PackedColorArray([cl, cl, vc, vc]))
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(320, 0), Vector2(320, h), Vector2(0, h)]), PackedColorArray([vc, cl, cl, vc]))
		draw_polygon(PackedVector2Array([Vector2(w - 320, 0), Vector2(w, 0), Vector2(w, h), Vector2(w - 320, h)]), PackedColorArray([cl, vc, vc, cl]))

	func _skyline(w: float, h: float) -> void:
		var base := h * 0.80
		var col := Color(0.075, 0.07, 0.065, 1.0)
		var pts := PackedVector2Array([Vector2(0, base)])
		# low campus blocks
		var x := 0.0
		var seed_h := [60.0, 90.0, 40.0, 120.0, 70.0, 100.0, 50.0, 85.0]
		var i := 0
		while x < w:
			var bh: float = seed_h[i % seed_h.size()]
			pts.append(Vector2(x, base - bh))
			pts.append(Vector2(x + 150, base - bh))
			x += 150.0
			i += 1
		pts.append(Vector2(w, base))
		draw_colored_polygon(pts, col)
		# bell tower (left third)
		var bx := w * 0.18
		draw_rect(Rect2(bx - 30, base - 430, 60, 430), col)
		draw_colored_polygon(PackedVector2Array([Vector2(bx - 38, base - 430), Vector2(bx + 38, base - 430), Vector2(bx, base - 520)]), col)
		draw_rect(Rect2(bx - 16, base - 400, 32, 50), Color(FS.GOLD_HOT, 0.10))
		# water tower (right)
		var wx := w * 0.82
		draw_line(Vector2(wx - 50, base), Vector2(wx - 34, base - 300), col, 6.0)
		draw_line(Vector2(wx + 50, base), Vector2(wx + 34, base - 300), col, 6.0)
		draw_rect(Rect2(wx - 80, base - 400, 160, 110), col)
		draw_colored_polygon(PackedVector2Array([Vector2(wx - 84, base - 400), Vector2(wx + 84, base - 400), Vector2(wx, base - 450)]), col)
		# arches (center-right)
		var ax := w * 0.62
		for k in 4:
			var cx := ax + k * 70.0
			draw_rect(Rect2(cx - 35, base - 150, 70, 150), col)
			draw_circle(Vector2(cx, base - 40), 24.0, Color("#15120c"))
			draw_rect(Rect2(cx - 24, base - 40, 48, 40), Color("#15120c"))
		# red robot eyes / drone lights
		for j in 3:
			var ex := w * (0.30 + 0.22 * j) + sin(_t * 0.3 + j) * 40.0
			var ey := base - 300.0 - j * 40.0 + cos(_t * 0.4 + j * 2.0) * 10.0
			draw_circle(Vector2(ex, ey), 3.0, Color(FS.ALERT, 0.55))
			draw_circle(Vector2(ex, ey), 9.0, Color(FS.ALERT, 0.08))


## Solo briefing route: vertical chain of drop / sector / boss nodes (drawn).
class RouteList extends Control:
	const FS := preload("res://ui/frontend/FeStyle.gd")
	var steps: Array = []    # [[kind, title, sub], ...]  kind: drop | sector | boss

	func _init() -> void:
		custom_minimum_size = Vector2(380, 300)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_steps(s: Array) -> void:
		steps = s
		queue_redraw()

	func _draw() -> void:
		if steps.is_empty():
			return
		var n := steps.size()
		var gap := clampf((size.y - 70.0) / maxf(float(n - 1), 1.0), 54.0, 124.0)
		var x := 20.0
		var y0 := 26.0
		draw_line(Vector2(x, y0), Vector2(x, y0 + gap * (n - 1)), Color(FS.GOLD, 0.30), 2.0)
		var tf := FS.tracked(&"bold", 2)
		var sf := FS.font(&"medium")
		var kf := FS.tracked(&"semibold", 3)
		for i in n:
			var st: Array = steps[i]
			var kind := str(st[0])
			var c := Vector2(x, y0 + gap * i)
			match kind:
				"drop":
					draw_circle(c, 13.0, FS.BLACK)
					draw_arc(c, 13.0, 0, TAU, 28, FS.GOLD_HOT, 2.5, true)
					draw_circle(c, 5.0, FS.GOLD_HOT)
				"boss":
					var d := PackedVector2Array([c + Vector2(0, -16), c + Vector2(16, 0), c + Vector2(0, 16), c + Vector2(-16, 0)])
					draw_colored_polygon(d, Color(0.16, 0.04, 0.045, 1.0))
					var dc := d.duplicate()
					dc.append(d[0])
					draw_polyline(dc, FS.ALERT, 2.5, true)
					draw_circle(c, 4.5, FS.ALERT)
				_:
					draw_rect(Rect2(c - Vector2(10, 10), Vector2(20, 20)), Color(0.10, 0.09, 0.07, 1.0))
					draw_rect(Rect2(c - Vector2(10, 10), Vector2(20, 20)), FS.GOLD, false, 2.0)
			var tx := x + 40.0
			var tag := "BOSS" if kind == "boss" else ("DROP" if kind == "drop" else "%02d" % i)
			var tag_col := FS.ALERT if kind == "boss" else FS.TEXT_MUTED
			draw_string(kf, Vector2(tx, c.y - 6.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, tag_col)
			var tw := kf.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			draw_string(tf, Vector2(tx + tw + 14.0, c.y - 4.0), str(st[1]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, size.x - tx - tw - 14.0, 26, FS.TEXT)
			draw_string(sf, Vector2(tx, c.y + 26.0), str(st[2]), HORIZONTAL_ALIGNMENT_LEFT, size.x - tx, 20, FS.TEXT_DIM)
