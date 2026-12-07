extends Control
## BOILER DOWN rest-stop shop (REST STOPS team, ui worker). CONTRACT §4 "ShopMenu".
## Open with `ShopMenu.open_for(stop_node, &"weapons")` (static). Instances ShopMenu.tscn under a CanvasLayer (layer 60)
## on the local client, frees the mouse (restored on close), closes on Esc / E / close button, never pauses the tree.
## All purchases go through ShopService.request_purchase(stop_id, item_id, opts); UI reacts to purchase_result.
## Everything external is guarded so the menu renders even when other teams' files are missing.

const ShopData := preload("res://ui/shop/ShopData.gd")
const S := preload("res://ui/shop/ShopStyle.gd")
const SCENE_PATH := "res://ui/shop/ShopMenu.tscn"
const GROUP := &"shop_menu"
const LAYER := 60
const BASE_W := 1920.0
const BASE_H := 1080.0
const PURCHASE_TIMEOUT := 5.0
const CLOSE_GRACE := 0.25

const TAB_ORDER := [&"weapons", &"perks", &"supplies", &"mods", &"bus"]
const TAB_TITLES := {&"weapons": "WEAPONS", &"perks": "PERKS & TO-GO", &"supplies": "AMMO & ARMOR", &"mods": "MODS", &"bus": "CITYBUS"}
const TAB_ALIASES := {&"ammo": &"supplies", &"armor": &"supplies", &"ammo_armor": &"supplies", &"citybus": &"bus",
	&"travel": &"bus", &"perk": &"perks", &"to_go": &"perks", &"workbench": &"mods", &"mod": &"mods", &"weapon": &"weapons"}
const STARTER_LOADOUT := {
	"primary": {"id": "zucrow_carbine", "tier": 0, "mods": []},
	"secondary": {"id": "slide_rule_sidearm", "tier": 0, "mods": []},
	"melee": {"id": "boilermaker_sledge", "tier": 0, "mods": []},
	"gadget1": {"id": "textbook_grenade", "tier": 0, "mods": []},
	"gadget2": {"id": "bluelight_emp", "tier": 0, "mods": []},
}
const TYPE_COLORS := {"plasma": Color("#FFC53D"), "kinetic": Color("#C9CED6"), "cryo": Color("#7FE3FF"), "emp": Color("#9E8CFF"),
	"thermite": Color("#FF7A3D"), "railgun": Color("#F4F4FF")}
const MOD_CAT_COLORS := {"barrel": Color("#FF8A3D"), "core": Color("#7FE3FF"), "mag": Color("#5BE38A"), "charm": Color("#FFC53D")}
const MOD_SLOTS_BY_TIER := [1, 1, 2, 2, 3]
const BUS_FARE := 100

signal closed
signal purchase_requested(stop_id: StringName, item_id: StringName, opts: Dictionary)
signal tab_changed(tab: StringName)

# ---- configuration (set before entering the tree, or via open_for / open_for_data)
var stop_node: Node = null
var stop: Dictionary = {}
var stop_id: StringName = &""
var initial_tab: StringName = &"weapons"
var opts: Dictionary = {}
var from_workbench := false

# ---- runtime state
var service: Node = null
var accent := S.GOLD
var primary_col := S.GOLD
var current_tab: StringName = &""
var selected: Dictionary = {}
var pending: Dictionary = {}          # {item_id, entry, t}
var last_result: Dictionary = {}      # for tests
var last_feedback := ""
var is_closed_stop := false
var closed_reason := ""
var _prev_mouse_mode: int = Input.MOUSE_MODE_CAPTURED
var _opened_ms := 0
var _shown_balance := 0.0
var _target_balance := 0
var _balance_override := -1
var _poll_t := 0.0
var _last_input_mouse := true
var _closing := false
var _mods_slot := "primary"
var _filter_slot := ""
## item_id -> tier picked in the detail pane (tierable weapons; shops sell Freshman..MAX_SHOP_TIER).
var _tier_pick: Dictionary = {}
const MAX_SHOP_TIER := 4
var _rng := RandomNumberGenerator.new()

# ---- nodes
var _frame: PanelContainer
var _balance_label: Label
var _balance_delta: Label
var _greeting: RichTextLabel
var _tab_bar: HBoxContainer
var _tab_buttons: Dictionary = {}
var _body: Control
var _list_box: VBoxContainer
var _grid: GridContainer
var _scroll: ScrollContainer
var _detail_panel: PanelContainer
var _detail: VBoxContainer
var _buy_btn: Button
var _reason_label: Label
var _toast: PanelContainer
var _toast_label: RichTextLabel
var _toast_tween: Tween
var _shutter: Control
var _cards: Array = []                # [{btn, entry}]
var _stat_bars: Array = []


# ======================================================================= static API
static func open_for(stop_node_in: Node, tab: StringName = &"weapons") -> Control:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var node := _resolve_stop_node(stop_node_in)
	var d: Dictionary = {}
	var sid := ""
	if node != null:
		var dv: Variant = node.get("data")
		if dv is Dictionary:
			d = dv
		var sv: Variant = node.get("stop_id")
		if sv != null and str(sv) != "":
			sid = str(sv)
		elif node.has_meta("stop_id"):
			sid = str(node.get_meta("stop_id"))
	if d.is_empty() and sid != "":
		d = ShopData.stop_by_id(sid)
	if sid == "" and d.has("id"):
		sid = str(d["id"])
	var o := {}
	if stop_node_in != null and (str(stop_node_in.name).to_lower().contains("workbench") or TAB_ALIASES.get(tab, tab) == &"mods"):
		o["workbench"] = true
	elif TAB_ALIASES.get(tab, tab) == &"mods":
		o["workbench"] = true
	return _open(tree, node, d, StringName(sid), tab, o)


## Test / tool entry point: open from a plain stops.json dictionary. opts: balance:int, service:Node, loadout:Dictionary,
## closed:bool, closed_reason:String, workbench:bool, perk_state:{meal, to_go}, peer_id:int, open_stops:Array.
static func open_for_data(stop_dict: Dictionary, tab: StringName = &"weapons", o: Dictionary = {}) -> Control:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var sid := str(stop_dict.get("id", "sample_stop"))
	if TAB_ALIASES.get(tab, tab) == &"mods" and not o.has("workbench"):
		o = o.duplicate()
		o["workbench"] = true
	return _open(tree, null, stop_dict, StringName(sid), tab, o)


static func get_open_menu() -> Control:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	for n in tree.get_nodes_in_group(GROUP):
		if is_instance_valid(n) and not n.is_queued_for_deletion() and not bool(n.get("_closing")):
			return n
	return null


static func is_open() -> bool:
	return get_open_menu() != null


static func close_all() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for n in tree.get_nodes_in_group(GROUP):
		if is_instance_valid(n) and n.has_method("close"):
			n.call("close")


static func _resolve_stop_node(n: Node) -> Node:
	var cur := n
	var hops := 0
	while cur != null and hops < 6:
		if cur.get("stop_id") != null and cur.get("data") is Dictionary:
			return cur
		cur = cur.get_parent()
		hops += 1
	return n


static func _open(tree: SceneTree, node: Node, d: Dictionary, sid: StringName, tab: StringName, o: Dictionary) -> Control:
	var prev_mode: int = Input.mouse_mode
	var existing := get_open_menu()
	if existing != null:
		prev_mode = int(existing.get("_prev_mouse_mode"))
		existing.call("close", false)
	var scene: PackedScene = load(SCENE_PATH) as PackedScene
	var menu: Control = null
	if scene != null:
		menu = scene.instantiate() as Control
	if menu == null:
		menu = (load("res://ui/shop/ShopMenu.gd") as GDScript).new()
	menu.set("stop_node", node)
	menu.set("stop", d if not d.is_empty() else ShopData.stop_by_id(sid))
	menu.set("stop_id", sid)
	menu.set("initial_tab", tab)
	menu.set("opts", o)
	menu.set("_prev_mouse_mode", prev_mode)
	var layer := CanvasLayer.new()
	layer.name = "ShopMenuLayer"
	layer.layer = LAYER
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	host.add_child(layer)
	layer.add_child(menu)
	return menu


# Wiley Chef's Choice: {item_id, weapon_id, tier, price?} from ShopService (get_chef_choice / shop_state_received).
var chef_choice: Dictionary = {}
var _chef_requested := false
const CHEF_DISCOUNT := 0.25
var _bus_pending: Dictionary = {}


# ======================================================================= lifecycle
func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(&"ui_blocking_input")
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_opened_ms = Time.get_ticks_msec()
	from_workbench = bool(opts.get("workbench", false))
	if opts.has("balance"):
		_balance_override = int(opts["balance"])
	if stop.is_empty():
		stop = ShopData.stop_by_id(stop_id) if stop_id != &"" else ShopData.SAMPLE_STOPS[0]
	if stop_id == &"" and stop.has("id"):
		stop_id = StringName(str(stop["id"]))
	var cols := ShopData.stop_colors(stop)
	primary_col = S.hex(cols.get("primary", null), S.GOLD)
	accent = S.readable_accent(S.hex(cols.get("accent", cols.get("primary", null)), S.GOLD))
	_evaluate_closed()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	theme = S.build_theme(accent)
	_bind_service()
	_bind_perk_service()
	_target_balance = _query_balance()
	_shown_balance = float(_target_balance)
	_build()
	_apply_scale()
	get_viewport().size_changed.connect(_apply_scale)
	var t: StringName = TAB_ALIASES.get(initial_tab, initial_tab)
	if not _tab_buttons.has(t):
		t = &"weapons"
	switch_tab(t)
	_update_balance_label()
	_intro_anim()
	_play_ui(&"ui_confirm")
	var eb := get_node_or_null("/root/EventBus")
	if eb != null and eb.has_signal(&"ui_menu_toggled"):
		eb.emit_signal(&"ui_menu_toggled", true)


func _exit_tree() -> void:
	if not _closing:
		_restore_mouse()


func close(play_sound: bool = true) -> void:
	if _closing:
		return
	_closing = true
	remove_from_group(&"ui_blocking_input")
	_restore_mouse()
	if play_sound:
		_play_ui(&"ui_back")
	var eb := get_node_or_null("/root/EventBus")
	if eb != null and eb.has_signal(&"ui_menu_toggled"):
		eb.emit_signal(&"ui_menu_toggled", false)
	closed.emit()
	var layer := get_parent()
	if layer is CanvasLayer and layer.name.begins_with("ShopMenuLayer"):
		layer.queue_free()
	else:
		queue_free()


func _restore_mouse() -> void:
	Input.mouse_mode = _prev_mouse_mode as Input.MouseMode


func _evaluate_closed() -> void:
	is_closed_stop = false
	closed_reason = ""
	if bool(opts.get("closed", false)):
		is_closed_stop = true
		closed_reason = str(opts.get("closed_reason", "closed"))
	elif stop_node != null:
		var st: Variant = stop_node.get("state")
		if st != null and StringName(str(st)) == &"closed":
			is_closed_stop = true
			closed_reason = "closed"
		elif st != null and StringName(str(st)) in [&"occupied", &"capturing"]:
			is_closed_stop = true
			closed_reason = "occupied"
		elif stop_node.has_method("is_shop_available") and not bool(stop_node.call("is_shop_available")):
			is_closed_stop = true
			closed_reason = "closed"


# ======================================================================= external lookups (all guarded)
func _scene_root() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.current_scene if tree.current_scene != null else tree.root


func _find_system_node(node_name: String) -> Node:
	var root := _scene_root()
	if root == null:
		return null
	for p in ["Systems/RestStops/" + node_name, "World/Systems/RestStops/" + node_name]:
		var n := root.get_node_or_null(p)
		if n != null:
			return n
	var found := root.find_child(node_name, true, false)
	if found == null and root != get_tree().root:
		found = get_tree().root.find_child(node_name, true, false)
	return found


func _bind_service() -> void:
	var s: Variant = opts.get("service", null)
	if s is Node and is_instance_valid(s):
		service = s
	else:
		service = _find_system_node("ShopService")
	if service != null and service.has_signal(&"purchase_result"):
		var cb := Callable(self, "_on_purchase_result")
		if not service.is_connected(&"purchase_result", cb):
			service.connect(&"purchase_result", cb)


func local_peer_id() -> int:
	if opts.has("peer_id"):
		return int(opts["peer_id"])
	var net := get_node_or_null("/root/Net")
	if net != null and net.has_method("local_peer_id"):
		return int(net.call("local_peer_id"))
	if multiplayer != null and multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1


func _local_player() -> Node:
	var p: Variant = opts.get("player", null)
	if p is Node and is_instance_valid(p):
		return p
	var tree := get_tree()
	if tree == null:
		return null
	var players := tree.get_nodes_in_group(&"player")
	for n in players:
		if n.has_method("is_local") and bool(n.call("is_local")):
			return n
	var pid := local_peer_id()
	for n in players:
		if str(n.name) == str(pid) or int(n.get("peer_id") if n.get("peer_id") != null else -1) == pid:
			return n
	return players[0] if players.size() > 0 else null


func _query_balance() -> int:
	if _balance_override >= 0:
		return _balance_override
	if service != null and is_instance_valid(service) and service.has_method("get_balance"):
		var v: Variant = service.call("get_balance", local_peer_id())
		if v != null:
			return int(v)
	var pl := _local_player()
	if pl != null and pl.get("boiler_bucks") != null:
		return int(pl.get("boiler_bucks"))
	return 0


func get_balance() -> int:
	return _target_balance


func set_balance(v: int, animate: bool = true) -> void:
	_balance_override = v
	_set_target_balance(v, animate)


func _set_target_balance(v: int, animate: bool = true) -> void:
	var old := _target_balance
	_target_balance = v
	if not animate:
		_shown_balance = float(v)
	if _balance_delta != null and v != old and animate and is_inside_tree():
		var d := v - old
		_balance_delta.text = ("+%s" if d > 0 else "-%s") % S.fmt_int(absi(d))
		_balance_delta.add_theme_color_override("font_color", S.GOOD if d > 0 else S.BAD)
		_balance_delta.modulate.a = 1.0
		_balance_delta.position.y = 0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_balance_delta, "modulate:a", 0.0, 1.4).set_delay(0.5)
	_update_balance_label()
	_refresh_affordability()


func _loadout() -> Dictionary:
	var lo: Variant = opts.get("loadout", null)
	if lo is Dictionary:
		return lo
	var pl := _local_player()
	if pl != null:
		var rig: Node = null
		if pl.has_method("get_weapon_rig"):
			rig = pl.call("get_weapon_rig")
		if rig != null and is_instance_valid(rig) and rig.has_method("get_loadout"):
			var l: Variant = rig.call("get_loadout")
			if l is Dictionary and not (l as Dictionary).is_empty():
				return _normalize_loadout(l)
		var pv: Variant = pl.get("loadout")
		if pv is Dictionary and not (pv as Dictionary).is_empty():
			return _normalize_loadout(pv)
	return STARTER_LOADOUT


func _normalize_loadout(l: Dictionary) -> Dictionary:
	var out := {}
	for k in l.keys():
		var e: Variant = l[k]
		if e is Dictionary:
			out[str(k)] = e
		elif e is String or e is StringName:
			out[str(k)] = {"id": str(e), "tier": 0, "mods": []}
	return out


func _equipped_for_slot(slot: String) -> Dictionary:
	var lo := _loadout()
	var s := slot
	if ShopData.norm_slot(slot) == "gadget":
		s = "gadget1"
	var e: Variant = lo.get(s, {})
	if e is Dictionary and str(e.get("id", "")) != "":
		return e
	return {}


func _owns_weapon(wid: String) -> Dictionary:
	var lo := _loadout()
	for k in lo.keys():
		var e: Variant = lo[k]
		if e is Dictionary and str(e.get("id", "")) == wid:
			return e
	return {}


func _perk_service() -> Node:
	var p: Variant = opts.get("perk_service", null)
	if p is Node:
		return p
	return _find_system_node("PerkService")


func _perk_state() -> Dictionary:
	if opts.get("perk_state", null) is Dictionary:
		return opts["perk_state"]
	var out := {"meal": {}, "to_go": []}
	var ps := _perk_service()
	if ps != null:
		if ps.has_method("get_active_meal"):
			var m: Variant = ps.call("get_active_meal", local_peer_id())
			if m is Dictionary:
				out["meal"] = m
			elif m != null and str(m) != "":
				out["meal"] = {"id": str(m)}
		if ps.has_method("get_to_go"):
			var tg: Variant = ps.call("get_to_go", local_peer_id())
			if tg is Array:
				out["to_go"] = tg
	return out


func _heal_station() -> Node:
	if opts.get("heal_station", null) is Node:
		return opts["heal_station"]
	if stop_node == null or not is_instance_valid(stop_node):
		return null
	var hs := stop_node.get_node_or_null("HealStation")
	if hs != null and hs.has_method("ammo_cooldown_left"):
		return hs
	for n in stop_node.find_children("*", "", true, false):
		if n.has_method("ammo_cooldown_left"):
			return n
	return null


## HealStation syncs owner-side time-left to each client (core), so heal_cooldown_left/ammo_cooldown_left
## are valid for multiplayer.get_unique_id() on host, offline and clients alike.
func _station_cd(method: String) -> float:
	var hs := _heal_station()
	if hs == null or not hs.has_method(method):
		return -1.0
	var peer := multiplayer.get_unique_id() if multiplayer != null else 1
	var v: Variant = hs.call(method, peer)
	return float(v) if v != null else -1.0


func _free_heal_remaining() -> float:
	if opts.has("heal_cooldown"):
		return float(opts["heal_cooldown"])
	return _station_cd("heal_cooldown_left")


func _free_refill_remaining() -> float:
	if opts.has("refill_cooldown"):
		return float(opts["refill_cooldown"])
	return _station_cd("ammo_cooldown_left")


func _play_ui(id: StringName) -> void:
	var ad := get_node_or_null("/root/AudioDirector")
	if ad != null and ad.has_method("play_ui"):
		ad.call("play_ui", id)


func _hud_scale() -> float:
	var st := get_node_or_null("/root/Settings")
	if st != null and st.has_method("get_value"):
		var v: Variant = st.call("get_value", "gameplay", "hud_scale", 1.0)
		if v != null:
			return clampf(float(v), 0.75, 1.5)
	return 1.0


# ======================================================================= layout
func _apply_scale() -> void:
	if not is_inside_tree():
		return
	var vs := get_viewport_rect().size
	if vs.x <= 0 or vs.y <= 0:
		return
	var sc := vs.y / BASE_H * _hud_scale()
	sc = minf(sc, minf(vs.x / 1560.0, vs.y / 880.0))
	sc = maxf(sc, 0.4)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	scale = Vector2(sc, sc)
	size = vs / sc


func _build() -> void:
	for c in get_children():
		c.queue_free()
	# Backdrop: dim + radial vignette + faint accent wash.
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var vig := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(primary_col, 0.10))
	g.set_color(1, Color(0, 0, 0, 0.75))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.45)
	gt.fill_to = Vector2(1.15, 1.1)
	gt.width = 256
	gt.height = 256
	vig.texture = gt
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)

	_frame = PanelContainer.new()
	_frame.name = "Frame"
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.offset_left = 64
	_frame.offset_right = -64
	_frame.offset_top = 48
	_frame.offset_bottom = -48
	var fs := S.shadowed(S.panel(Color(0.035, 0.036, 0.042, 0.93), 14, Color(accent, 0.35), 1), 32, 0.6)
	_frame.add_theme_stylebox_override("panel", fs)
	add_child(_frame)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	_frame.add_child(outer)
	outer.add_child(_build_header())
	outer.add_child(_build_tab_bar())
	var rule := ColorRect.new()
	rule.color = Color(1, 1, 1, 0.07)
	rule.custom_minimum_size = Vector2(0, 1)
	outer.add_child(rule)

	var body_margin := MarginContainer.new()
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		body_margin.add_theme_constant_override("margin_" + side, 28)
	body_margin.add_theme_constant_override("margin_top", 20)
	body_margin.add_theme_constant_override("margin_bottom", 12)
	outer.add_child(body_margin)
	var body_stack := Control.new()
	body_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.add_child(body_stack)
	var body_h := HBoxContainer.new()
	body_h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body_h.add_theme_constant_override("separation", 24)
	body_stack.add_child(body_h)
	_body = body_h

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 14)
	body_h.add_child(_list_box)

	_detail_panel = PanelContainer.new()
	_detail_panel.custom_minimum_size = Vector2(540, 0)
	_detail_panel.add_theme_stylebox_override("panel", S.panel(Color(0.075, 0.077, 0.088, 0.92), 12, Color(1, 1, 1, 0.07), 1, 0))
	body_h.add_child(_detail_panel)

	if is_closed_stop:
		_shutter = _build_shutter()
		body_stack.add_child(_shutter)

	outer.add_child(_build_footer())

	# Toast (top centre, above everything).
	_toast = PanelContainer.new()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.custom_minimum_size = Vector2(620, 0)
	_toast.offset_left = -310
	_toast.offset_right = 310
	_toast.offset_top = 14
	_toast.add_theme_stylebox_override("panel", S.shadowed(S.panel(Color(0.05, 0.05, 0.06, 0.97), 10, S.GOLD, 2, 14), 20, 0.6))
	_toast_label = S.rich(S.FS_H2)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_child(_toast_label)
	_toast.modulate.a = 0.0
	_toast.visible = false
	add_child(_toast)


func _build_header() -> Control:
	var head := Control.new()
	head.custom_minimum_size = Vector2(0, 132)
	head.clip_contents = true
	# Stop-colour wash fading to glass.
	var wash := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(primary_col, 0.55))
	g.set_color(1, Color(primary_col, 0.0))
	g.add_point(0.45, Color(primary_col, 0.16))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	gt.width = 256
	gt.height = 4
	wash.texture = gt
	wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash.stretch_mode = TextureRect.STRETCH_SCALE
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(wash)
	# Diagonal pinstripes (subtle, branded).
	var stripes := _Stripes.new()
	stripes.col = Color(1, 1, 1, 0.035)
	stripes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	head.add_child(stripes)
	var bar := ColorRect.new()
	bar.color = accent
	bar.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	bar.offset_right = 7
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(bar)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 36
	row.offset_right = -24
	row.add_theme_constant_override("separation", 26)
	head.add_child(row)

	var tbox := VBoxContainer.new()
	tbox.alignment = BoxContainer.ALIGNMENT_CENTER
	tbox.add_theme_constant_override("separation", -2)
	row.add_child(tbox)
	var kicker := S.label(_kicker_text(), S.FS_TINY, S.GOLD, 700, true)
	kicker.add_theme_constant_override("line_spacing", 0)
	tbox.add_child(kicker)
	var title := S.label(ShopData.stop_title(stop), 52, Color.WHITE, 700, true)
	S.outline(title, 6, Color(0, 0, 0, 0.55))
	tbox.add_child(title)
	var sub_txt := ShopData.stop_subtitle(stop)
	if sub_txt != "":
		var sub := S.label(sub_txt.to_upper(), S.FS_SMALL, Color(1, 1, 1, 0.78), 600, true)
		sub.add_theme_constant_override("outline_size", 0)
		tbox.add_child(sub)

	# Clerk speech bubble.
	var bubble := PanelContainer.new()
	bubble.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bubble.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bs := S.panel(Color(0, 0, 0, 0.42), 12, Color(1, 1, 1, 0.10), 1, 0)
	bs.content_margin_left = 20
	bs.content_margin_right = 20
	bs.content_margin_top = 12
	bs.content_margin_bottom = 12
	bubble.add_theme_stylebox_override("panel", bs)
	row.add_child(bubble)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 2)
	bubble.add_child(bv)
	var who := S.label("CLERK", S.FS_TINY, accent.lightened(0.25), 700, true)
	bv.add_child(who)
	_greeting = S.rich(S.FS_BODY + 1, S.TEXT)
	_greeting.text = "[i]\u201C%s\u201D[/i]" % _pick_greeting()
	bv.add_child(_greeting)

	# Balance pill.
	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ps := S.panel(Color(0, 0, 0, 0.55), 30, Color(S.GOLD, 0.6), 2, 0)
	ps.content_margin_left = 14
	ps.content_margin_right = 22
	ps.content_margin_top = 8
	ps.content_margin_bottom = 8
	pill.add_theme_stylebox_override("panel", ps)
	row.add_child(pill)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 12)
	pill.add_child(ph)
	var coin := _Coin.new()
	coin.custom_minimum_size = Vector2(40, 40)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ph.add_child(coin)
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", -4)
	ph.add_child(bvb)
	bvb.add_child(S.label("BOILER BUCKS", S.FS_TINY, S.GOLD, 700, true))
	var bal_row := HBoxContainer.new()
	bal_row.add_theme_constant_override("separation", 8)
	bvb.add_child(bal_row)
	_balance_label = S.label("0", 34, Color.WHITE, 700, true)
	_balance_label.name = "Balance"
	bal_row.add_child(_balance_label)
	_balance_delta = S.label("", S.FS_SMALL, S.GOOD, 700, true)
	_balance_delta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_balance_delta.modulate.a = 0.0
	bal_row.add_child(_balance_delta)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "\u2715"
	close_btn.tooltip_text = "Close (Esc / E)"
	close_btn.custom_minimum_size = Vector2(52, 52)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.add_theme_font_size_override("font_size", 22)
	close_btn.add_theme_font_override("font", S.font(400))
	close_btn.pressed.connect(func(): close())
	row.add_child(close_btn)
	return head


func _kicker_text() -> String:
	var kind := str(stop.get("kind", "rest_stop")).replace("_", " ").to_upper()
	if from_workbench:
		return "CIRCUIT WORKBENCH  \u2022  " + kind
	return "REST STOP  \u2022  " + kind


func _pick_greeting() -> String:
	if opts.has("greeting"):
		return str(opts["greeting"])
	var barks: Array = stop.get("barks", []) if stop.get("barks", []) is Array else []
	var pool: Array = []
	for b in barks:
		var s := str(b)
		var sunday := s.to_lower().contains("sunday")
		if is_closed_stop == sunday or (not is_closed_stop and not sunday):
			pool.append(s)
	if is_closed_stop:
		var sl := _sunday_line()
		if closed_reason == "occupied":
			return "Robots took the register. Clear the Occupation Node and I'll reopen."
		return sl
	if pool.is_empty():
		return "Welcome in. Robots out, wallets out."
	return str(pool[_rng.randi() % pool.size()])


func _sunday_line() -> String:
	var barks: Array = stop.get("barks", []) if stop.get("barks", []) is Array else []
	for b in barks:
		if str(b).to_lower().contains("sunday"):
			return str(b)
	return "Sorry, we're closed today. Even the apocalypse respects that."


func _build_tab_bar() -> Control:
	var wrap := MarginContainer.new()
	wrap.add_theme_constant_override("margin_left", 28)
	wrap.add_theme_constant_override("margin_right", 28)
	wrap.add_theme_constant_override("margin_top", 10)
	_tab_bar = HBoxContainer.new()
	_tab_bar.add_theme_constant_override("separation", 6)
	wrap.add_child(_tab_bar)
	var idx := 1
	for t in TAB_ORDER:
		if t == &"mods" and not from_workbench:
			continue
		var b := Button.new()
		b.name = "Tab_" + str(t)
		b.text = "%s" % TAB_TITLES[t]
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(150, 50)
		b.add_theme_font_override("font", S.font(700, true))
		b.add_theme_font_size_override("font_size", S.FS_H2 - 2)
		b.set_meta("tab", t)
		b.set_meta("idx", idx)
		b.pressed.connect(switch_tab.bind(t))
		b.mouse_entered.connect(_play_ui.bind(&"ui_hover"))
		_tab_bar.add_child(b)
		_tab_buttons[t] = b
		idx += 1
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_bar.add_child(spacer)
	var hint := S.label("PG UP / PG DN  \u2022  LB / RB", S.FS_TINY, S.TEXT_MUTED, 600, true)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tab_bar.add_child(hint)
	return wrap


func _style_tabs() -> void:
	for t in _tab_buttons.keys():
		var b: Button = _tab_buttons[t]
		var active: bool = t == current_tab
		var n := S.panel(Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0), 0, 0)
		n.content_margin_left = 18
		n.content_margin_right = 18
		n.border_width_bottom = 3
		n.border_color = S.GOLD if active else Color(0, 0, 0, 0)
		if active:
			n.bg_color = Color(S.GOLD, 0.10)
		var h := n.duplicate() as StyleBoxFlat
		h.bg_color = Color(1, 1, 1, 0.06) if not active else Color(S.GOLD, 0.14)
		h.border_color = S.GOLD if active else Color(S.GOLD, 0.4)
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", h)
		b.add_theme_stylebox_override("pressed", h)
		b.add_theme_stylebox_override("hover_pressed", h)
		b.add_theme_color_override("font_color", S.GOLD_BRIGHT if active else S.TEXT_DIM)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", S.GOLD_BRIGHT)
		b.add_theme_color_override("font_focus_color", S.GOLD_BRIGHT if active else Color.WHITE)


func _build_footer() -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 28)
	m.add_theme_constant_override("margin_right", 28)
	m.add_theme_constant_override("margin_bottom", 14)
	m.add_theme_constant_override("margin_top", 4)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	m.add_child(h)
	var shop: Dictionary = stop.get("shop", {}) if stop.get("shop", {}) is Dictionary else {}
	var spec := str(shop.get("specialty", ""))
	if spec != "":
		var sp := S.rich(S.FS_SMALL, S.TEXT_DIM)
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.text = "[color=#%s][b]HOUSE SPECIALTY[/b][/color]   %s" % [S.GOLD.to_html(false), spec]
		h.add_child(sp)
	else:
		var sp2 := Control.new()
		sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(sp2)
	h.add_child(_key_hint("ENTER", "Buy"))
	h.add_child(_key_hint("ESC / E", "Close"))
	return m


func _key_hint(key: String, what: String) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var kp := PanelContainer.new()
	var ks := S.panel(Color(1, 1, 1, 0.09), 4, Color(1, 1, 1, 0.18), 1, 0)
	ks.content_margin_left = 8
	ks.content_margin_right = 8
	ks.content_margin_top = 1
	ks.content_margin_bottom = 1
	kp.add_theme_stylebox_override("panel", ks)
	kp.add_child(S.label(key, S.FS_TINY, S.TEXT, 700, true))
	hb.add_child(kp)
	hb.add_child(S.label(what, S.FS_SMALL, S.TEXT_DIM, 400))
	return hb


func _build_shutter() -> Control:
	var sh := Control.new()
	sh.name = "Shutter"
	sh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sh.mouse_filter = Control.MOUSE_FILTER_STOP
	var slats := _Shutter.new()
	slats.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slats.tint = primary_col
	sh.add_child(slats)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(center)
	var sign_p := PanelContainer.new()
	var ss := S.shadowed(S.panel(Color(0.04, 0.04, 0.05, 0.94), 12, accent, 3, 0), 24, 0.7)
	ss.content_margin_left = 48
	ss.content_margin_right = 48
	ss.content_margin_top = 26
	ss.content_margin_bottom = 26
	sign_p.add_theme_stylebox_override("panel", ss)
	sign_p.rotation_degrees = -2.0
	center.add_child(sign_p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	sign_p.add_child(v)
	var occupied := closed_reason == "occupied"
	var big := S.label("ROBOTS ON SHIFT" if occupied else "CLOSED TODAY", 64, accent.lightened(0.15), 700, true)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	S.outline(big, 6)
	v.add_child(big)
	var line := S.rich(S.FS_H2, S.TEXT)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.custom_minimum_size = Vector2(640, 0)
	if occupied:
		line.text = "[i]Capture the Occupation Node to reopen the counter.[/i]"
	else:
		line.text = "[i]\u201C%s\u201D[/i]" % _sunday_line()
	v.add_child(line)
	var small := S.label("CityBus still runs. The clerk still talks. Nobody's selling chicken.", S.FS_SMALL, S.TEXT_DIM, 400)
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if occupied:
		small.text = "Hold E on the terminal, survive the wave, and the register is yours."
	v.add_child(small)
	return sh


func _intro_anim() -> void:
	if _frame == null:
		return
	_frame.pivot_offset = Vector2(BASE_W, BASE_H) * 0.5
	_frame.modulate.a = 0.0
	_frame.scale = Vector2(0.975, 0.975)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_frame, "modulate:a", 1.0, 0.18)
	tw.tween_property(_frame, "scale", Vector2.ONE, 0.22)


# ======================================================================= tabs
func get_tabs() -> Array:
	var out: Array = []
	for t in TAB_ORDER:
		if _tab_buttons.has(t):
			out.append(t)
	return out


func switch_tab(tab: StringName) -> void:
	tab = TAB_ALIASES.get(tab, tab)
	if not _tab_buttons.has(tab):
		return
	if current_tab != tab and current_tab != &"":
		_play_ui(&"ui_hover")
	current_tab = tab
	_style_tabs()
	_cards.clear()
	_stat_bars.clear()
	selected = {}
	for c in _list_box.get_children():
		_list_box.remove_child(c)
		c.queue_free()
	match tab:
		&"weapons":
			_build_weapons_tab()
		&"perks":
			_build_perks_tab()
		&"supplies":
			_build_supplies_tab()
		&"mods":
			_build_mods_tab()
		&"bus":
			_build_bus_tab()
	if not _cards.is_empty():
		_select_entry(_cards[0].entry, false)
	else:
		_show_empty_detail()
	_list_box.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_list_box, "modulate:a", 1.0, 0.16)
	if not _last_input_mouse and not _cards.is_empty():
		(_cards[0].btn as Button).grab_focus()
	tab_changed.emit(tab)


func _cycle_tab(step: int) -> void:
	var tabs := get_tabs()
	if tabs.is_empty():
		return
	var i := tabs.find(current_tab)
	switch_tab(tabs[(i + step + tabs.size()) % tabs.size()])


func _section_header(text: String, sub: String = "") -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var tick := ColorRect.new()
	tick.color = S.GOLD
	tick.custom_minimum_size = Vector2(4, 20)
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(tick)
	h.add_child(S.label(text, S.FS_BODY, S.GOLD_BRIGHT, 700, true))
	if sub != "":
		var l := S.label(sub, S.FS_SMALL, S.TEXT_MUTED, 400)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)
	return h


func _make_grid(cols: int) -> GridContainer:
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_list_box.add_child(_scroll)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 6)
	_scroll.add_child(m)
	_grid = GridContainer.new()
	_grid.columns = cols
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	m.add_child(_grid)
	return _grid


# ---------------------------------------------------------------- WEAPONS
func _build_weapons_tab() -> void:
	var all := ShopData.weapons_for_stop(stop)
	# slot filter chips
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	_list_box.add_child(chips)
	var slots_present := {}
	for w in all:
		slots_present[ShopData.norm_slot(str(w.slot))] = true
	var chip_list := [["", "ALL"]]
	for s in ShopData.SLOT_ORDER:
		if slots_present.has(s):
			chip_list.append([s, s.to_upper()])
	for c in chip_list:
		var b := Button.new()
		b.text = "%s" % c[1]
		b.toggle_mode = true
		b.button_pressed = _filter_slot == c[0]
		b.focus_mode = Control.FOCUS_ALL
		b.add_theme_font_size_override("font_size", S.FS_SMALL)
		var on := S.panel(Color(S.GOLD, 0.92), 16, S.GOLD_BRIGHT, 1, 0)
		var off := S.panel(Color(1, 1, 1, 0.05), 16, Color(1, 1, 1, 0.10), 1, 0)
		var hov := S.panel(Color(1, 1, 1, 0.10), 16, Color(S.GOLD, 0.5), 1, 0)
		for sb in [on, off, hov]:
			sb.content_margin_left = 16
			sb.content_margin_right = 16
			sb.content_margin_top = 5
			sb.content_margin_bottom = 5
		b.add_theme_stylebox_override("normal", off)
		b.add_theme_stylebox_override("hover", hov)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		b.add_theme_color_override("font_pressed_color", S.INK)
		b.add_theme_color_override("font_hover_pressed_color", S.INK)
		b.pressed.connect(func():
			_filter_slot = c[0]
			switch_tab(&"weapons"))
		chips.add_child(b)
	var count := S.label("%d IN STOCK" % all.size(), S.FS_TINY, S.TEXT_MUTED, 700, true)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips.add_child(sp)
	chips.add_child(count)

	_make_grid(3)
	var chef_e := _chef_entry(all)
	if not chef_e.is_empty() and (_filter_slot == "" or ShopData.norm_slot(str(chef_e.slot)) == _filter_slot):
		_add_card(chef_e)
	for w in all:
		if _filter_slot != "" and ShopData.norm_slot(str(w.slot)) != _filter_slot:
			continue
		var e: Dictionary = w.duplicate()
		e["kind"] = "weapon"
		if bool(e.get("tierable", false)) and _tier_pick.has(str(e.item_id)):
			e["tier"] = int(_tier_pick[str(e.item_id)])
		var o := {"tier": int(e.tier), "slot": str(e.slot), "weapon_id": str(e.weapon_id)}
		var pi := ShopData.price_info(stop, e, int(e.tier))
		e["price"] = _service_price(str(e.item_id), int(pi.price), {"tier": int(e.tier)})
		e["base"] = maxi(int(pi.base), int(e.price))
		e["discount"] = float(pi.discount)
		e["color"] = S.tier_color(int(e.tier))
		e["opts"] = o
		_add_card(e)
	if _cards.is_empty():
		_list_box.add_child(_empty_note("Nothing on the weapon rack here. Try the Ammo & Armor tab, or another stop."))


func _is_chef_stop() -> bool:
	if opts.get("chef_choice", null) is Dictionary:
		return true
	var shop: Variant = stop.get("shop", {})
	if shop is Dictionary and (shop as Dictionary).has("chefs_choice"):
		return true
	if ShopData.has_catalog():
		return bool(ShopData.cat_call("is_chef_stop", [str(stop_id), stop], false))
	return false


## Chef's Choice source order: opts (tests) -> ShopService.get_chef_choice (host-local roll) ->
## request_shop_state once (starts the visit on the host; clients get it via shop_state_received).
func _fetch_chef() -> void:
	if opts.get("chef_choice", null) is Dictionary:
		chef_choice = (opts["chef_choice"] as Dictionary).duplicate()
		return
	if service == null or not is_instance_valid(service):
		return
	if chef_choice.is_empty() and service.has_method("get_chef_choice"):
		var v: Variant = service.call("get_chef_choice", local_peer_id(), str(stop_id))
		if v is Dictionary and not (v as Dictionary).is_empty():
			chef_choice = (v as Dictionary).duplicate()
	if not _chef_requested and service.has_method("request_shop_state") and service.has_signal("shop_state_received"):
		_chef_requested = true
		if not service.is_connected("shop_state_received", _on_shop_state):
			service.connect("shop_state_received", _on_shop_state)
		# deferred: on the host it emits synchronously, and we're mid-build here
		service.call_deferred("request_shop_state", str(stop_id))


func _on_shop_state(sid: Variant, state: Variant) -> void:
	if str(sid) != str(stop_id) or not is_inside_tree() or not (state is Dictionary):
		return
	var c: Variant = (state as Dictionary).get("chef_choice", {})
	if not (c is Dictionary) or (c as Dictionary).is_empty():
		return
	var cd := c as Dictionary
	var changed := str(cd.get("item_id", "")) != str(chef_choice.get("item_id", "")) \
		or int(cd.get("tier", -1)) != int(chef_choice.get("tier", -1)) \
		or int(cd.get("price", -1)) != int(chef_choice.get("price", -1))
	chef_choice = cd.duplicate()
	if changed and current_tab == &"weapons" and pending.is_empty():
		switch_tab(&"weapons")


func _chef_entry(all: Array) -> Dictionary:
	if not _is_chef_stop():
		return {}
	_fetch_chef()
	if chef_choice.is_empty():
		return {}
	var iid := str(chef_choice.get("item_id", ""))
	var wid := str(chef_choice.get("weapon_id", iid))
	var base_e: Dictionary = {}
	for w in all:
		if str(w.get("item_id", "")) == iid or str(w.get("weapon_id", "")) == wid:
			base_e = w
			break
	if base_e.is_empty():
		var it: Dictionary = ShopData.find_by_id(ShopData.items(), iid)
		if it.is_empty():
			return {}
		base_e = ShopData._weapon_entry(it)
	var tier := clampi(int(chef_choice.get("tier", 2)), 0, 4)
	var e: Dictionary = base_e.duplicate()
	e["kind"] = "weapon"
	e["tier"] = tier
	e["tierable"] = false
	e["house"] = false
	e["chef"] = true
	var pi := ShopData.price_info(stop, e, tier)
	var full := maxi(int(pi.base), int(pi.price))
	var local_price := int(roundf(float(pi.price) * (1.0 - CHEF_DISCOUNT)))
	var p := int(chef_choice.get("price", -1))
	if p < 0:
		p = _service_price("chef_choice", local_price, {"tier": tier})
	e["item_id"] = "chef_choice"
	e["price"] = p
	e["base"] = maxi(full, p)
	e["discount"] = (1.0 - float(p) / float(full)) if full > 0 and p < full else 0.0
	e["color"] = S.tier_color(tier)
	e["special"] = ("Chef's Choice: rerolled every visit, %d%% off. " % int(roundf(CHEF_DISCOUNT * 100.0))) + str(e.get("special", ""))
	e["opts"] = {"tier": tier, "slot": str(e.get("slot", "primary")), "weapon_id": wid}
	return e


func _service_price(item_id: String, local: int, o: Dictionary = {}) -> int:
	if service != null and is_instance_valid(service) and service.has_method("get_price"):
		var argc := _method_argc(service, "get_price")
		var args: Array = [stop_id, StringName(item_id), local_peer_id(), o]
		if argc >= 0 and argc < args.size():
			args.resize(maxi(argc, 2))
		var v: Variant = service.callv("get_price", args)
		if v != null and int(v) >= 0:
			return int(v)
	return local


func _method_argc(obj: Object, m: String) -> int:
	for d in obj.get_method_list():
		if str(d.get("name", "")) == m:
			return (d.get("args", []) as Array).size()
	return -1


# ---------------------------------------------------------------- PERKS
func _build_perks_tab() -> void:
	var ps := _perk_state()
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 14)
	_list_box.add_child(status)
	# current meal
	var meal: Dictionary = ps.get("meal", {}) if ps.get("meal", {}) is Dictionary else {}
	var meal_name := "Nothing yet. Running on vending-machine crackers."
	var meal_sub := "One meal at a time. Eating again refreshes the timer."
	var meal_id := str(meal.get("id", meal.get("perk_id", "")))
	if not meal.is_empty() and meal_id != "":
		var md := ShopData.find_by_id(ShopData.perks(), meal_id)
		meal_name = str(meal.get("name", md.get("name", meal_id)))
		var rem := float(meal.get("remaining", meal.get("time_left", -1.0)))
		if rem > 0:
			meal_sub = "%s left on the clock" % _fmt_time(rem)
	status.add_child(_status_tile("CURRENT MEAL", meal_name, meal_sub, S.GOLD, 0))
	var tg: Array = ps.get("to_go", []) if ps.get("to_go", []) is Array else []
	var tg_names: Array = []
	for t in tg:
		tg_names.append(_to_go_name(t))
	var tile := _status_tile("TO-GO POCKETS", "%d / 2" % tg.size(), ", ".join(PackedStringArray(tg_names)) if not tg_names.is_empty() else "Empty pockets. Tragic.", accent, tg.size())
	status.add_child(tile)
	if not tg.is_empty():
		_list_box.add_child(_build_pockets_row(tg))

	_list_box.add_child(_section_header("ON THE MENU", "Meals are eat-in buffs. To-Go items ride in your pocket (max 2)."))
	_make_grid(2)
	for p in ShopData.perks_for_stop(stop):
		var e: Dictionary = p.duplicate()
		e["kind"] = "perk"
		e["item_id"] = str(p.get("id", ""))
		var pi := ShopData.price_info(stop, e)
		e["price"] = _service_price(str(e.item_id), int(pi.price))
		e["base"] = int(pi.base)
		e["discount"] = float(pi.discount)
		var to_go := str(p.get("kind", "meal")) == "to_go"
		e["color"] = accent if to_go else S.GOLD
		e["opts"] = {"kind": str(p.get("kind", "meal"))}
		if to_go and tg.size() >= 2:
			e["block"] = "slot_full"
		_add_card(e)
	if _cards.is_empty():
		_list_box.add_child(_empty_note("The kitchen's dark. No perks here today."))


func _deal_text(e: Dictionary) -> String:
	var pct := int(roundf(float(e.get("discount", 0.0)) * 100.0))
	if bool(e.get("chef", false)):
		return "CHEF'S CHOICE -%d%%" % pct
	return "-%d%% HOUSE DEAL" % pct


func _to_go_name(t: Variant) -> String:
	var id := ""
	if t is Dictionary:
		if str(t.get("name", "")) != "":
			return str(t["name"])
		id = str(t.get("perk_id", t.get("id", "")))
	else:
		id = str(t)
	var d := ShopData.find_by_id(ShopData.perks(), id)
	return str(d.get("name", id))


## "IN YOUR POCKETS" row: one tile per held to-go item with a USE button -> PerkService.request_use_to_go(idx).
func _build_pockets_row(tg: Array) -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 6)
	wrap.add_child(S.label("IN YOUR POCKETS", S.FS_TINY, S.TEXT_MUTED, 700, true))
	var row := HBoxContainer.new()
	row.name = "PocketsRow"
	row.add_theme_constant_override("separation", 14)
	wrap.add_child(row)
	for idx in tg.size():
		var t: Variant = tg[idx]
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st := S.panel(Color(accent, 0.08), 10, Color(accent, 0.45), 1, 0)
		st.content_margin_left = 16
		st.content_margin_right = 10
		st.content_margin_top = 8
		st.content_margin_bottom = 8
		p.add_theme_stylebox_override("panel", st)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		p.add_child(h)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(v)
		var nl := S.label(_to_go_name(t), S.FS_BODY, Color.WHITE, 700, true)
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(nl)
		var charges := int(t.get("charges", 1)) if t is Dictionary else 1
		var sub := "%d charges left" % charges if charges > 1 else "Single serving. Use it wisely."
		v.add_child(S.label(sub, S.FS_TINY, S.TEXT_DIM, 400))
		var b := Button.new()
		b.name = "UseToGo_%d" % idx
		b.text = "USE"
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.add_theme_font_size_override("font_size", S.FS_SMALL)
		var n := S.panel(Color(S.GOLD, 0.92), 8, S.GOLD_BRIGHT, 1, 0)
		var hv := S.panel(S.GOLD_BRIGHT, 8, Color.WHITE, 1, 0)
		var pr := S.panel(Color(S.GOLD, 0.7), 8, S.GOLD_BRIGHT, 1, 0)
		for sb in [n, hv, pr]:
			sb.content_margin_left = 20
			sb.content_margin_right = 20
			sb.content_margin_top = 6
			sb.content_margin_bottom = 6
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", hv)
		b.add_theme_stylebox_override("pressed", pr)
		b.add_theme_stylebox_override("focus", hv)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, S.INK)
		b.pressed.connect(use_to_go.bind(idx))
		b.mouse_entered.connect(_play_ui.bind(&"ui_hover"))
		h.add_child(b)
		row.add_child(p)
	return wrap


## Eat a held to-go item now. Host-authoritative: PerkService validates and applies; perks_changed refreshes us.
func use_to_go(idx: int) -> bool:
	var ps := _perk_service()
	if ps == null or not ps.has_method("request_use_to_go"):
		_fail_feedback("no_service", {})
		return false
	var nm := ""
	var st := _perk_state()
	var tg: Array = st.get("to_go", []) if st.get("to_go", []) is Array else []
	if idx >= 0 and idx < tg.size():
		nm = _to_go_name(tg[idx])
	ps.call("request_use_to_go", idx)
	_play_ui(&"ui_confirm")
	last_feedback = "%s. Crumbs everywhere." % nm
	_toast_show("[color=#%s][b]POCKET SNACK![/b][/color]  %s. Crumbs everywhere." % [S.GOOD.to_html(false), nm], S.GOOD)
	if opts.get("perk_state", null) is Dictionary and idx >= 0 and idx < tg.size():
		tg.remove_at(idx)
		switch_tab.call_deferred(&"perks")
	return true


func _bind_perk_service() -> void:
	var ps := _perk_service()
	if ps != null and ps.has_signal(&"perks_changed"):
		var cb := Callable(self, "_on_perks_changed")
		if not ps.is_connected(&"perks_changed", cb):
			ps.connect(&"perks_changed", cb)


func _on_perks_changed(peer_id: int, _summary: Variant = null) -> void:
	if _closing or not is_inside_tree():
		return
	if peer_id != 0 and peer_id != local_peer_id() and peer_id != multiplayer.get_unique_id():
		return
	if current_tab == &"perks" and pending.is_empty():
		switch_tab.call_deferred(&"perks")


func _status_tile(title: String, value: String, sub: String, col: Color, pips: int = -1) -> Control:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := S.panel(Color(1, 1, 1, 0.035), 10, Color(col, 0.25), 1, 0)
	st.border_width_left = 4
	st.border_color = Color(col, 0.7)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", st)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	top.add_child(S.label(title, S.FS_TINY, col.lightened(0.2), 700, true))
	if pips >= 0 and title.begins_with("TO-GO"):
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(sp)
		for i in 2:
			var pip := Panel.new()
			pip.custom_minimum_size = Vector2(26, 12)
			pip.add_theme_stylebox_override("panel", S.panel(Color(col, 0.9) if i < pips else Color(1, 1, 1, 0.08), 3, Color(col, 0.6), 1))
			top.add_child(pip)
	var val := S.label(value, S.FS_H2, Color.WHITE, 700, true)
	val.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(val)
	var sl := S.label(sub, S.FS_SMALL, S.TEXT_DIM, 400)
	sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(sl)
	return p


# ---------------------------------------------------------------- AMMO & ARMOR
func _build_supplies_tab() -> void:
	var rem := _free_refill_remaining()
	var hrem := _free_heal_remaining()
	var heal_txt := ""
	if hrem >= 0.0:
		heal_txt = "  Free heal: %s." % ("ready" if hrem <= 0.01 else _fmt_time(hrem))
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 14)
	_list_box.add_child(status)
	if rem < 0.0:
		status.add_child(_status_tile("FREE AMMO REFILL", "AT THE COUNTER", "One free top-off every 90 s per player. Grab it at the heal station.", S.GOOD))
	elif rem <= 0.01:
		status.add_child(_status_tile("FREE AMMO REFILL", "READY", "On the house. Every 90 s per player." + heal_txt, S.GOOD))
	else:
		status.add_child(_status_tile("FREE AMMO REFILL", "COOLDOWN %s" % _fmt_time(rem), "Can't wait? Paid refills below." + heal_txt, S.WARN))
	var lo := _loadout()
	var heavy: Variant = lo.get("heavy", {})
	var heavy_txt := "No heavy equipped. Your back thanks you."
	if heavy is Dictionary and str(heavy.get("id", "")) != "":
		heavy_txt = str(ShopData.weapon_def(str(heavy.id)).get("name", heavy.id))
	status.add_child(_status_tile("HEAVY", heavy_txt, "Heavy ammo only refills at rest stops and ammo crates.", Color("#FF8A3D")))
	_list_box.add_child(_section_header("SUPPLIES", "Refills, armor, med gear and services."))
	_make_grid(3)
	for it in ShopData.supplies_for_stop(stop):
		var e: Dictionary = it.duplicate()
		e["kind"] = "supply"
		e["item_id"] = str(it.get("id", ""))
		var pi := ShopData.price_info(stop, e)
		e["price"] = _service_price(str(e.item_id), int(pi.price))
		e["base"] = int(pi.base)
		e["discount"] = float(pi.discount)
		e["color"] = S.hex(it.get("icon_color", null), S.GOLD)
		e["opts"] = {"category": str(it.get("category", ""))}
		_add_card(e)


# ---------------------------------------------------------------- MODS (workbench only)
func _build_mods_tab() -> void:
	var lo := _loadout()
	var sel_row := HBoxContainer.new()
	sel_row.add_theme_constant_override("separation", 10)
	_list_box.add_child(sel_row)
	var any_slot := ""
	for slot in ["primary", "secondary", "heavy", "melee"]:
		var e: Variant = lo.get(slot, {})
		if not (e is Dictionary) or str(e.get("id", "")) == "":
			continue
		if any_slot == "":
			any_slot = slot
		var tier := int(e.get("tier", 0))
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = slot == _mods_slot
		b.text = "%s  \u2022  %s" % [slot.to_upper(), str(ShopData.weapon_def(str(e.id)).get("name", e.id))]
		b.add_theme_font_size_override("font_size", S.FS_SMALL)
		var tc := S.tier_color(tier)
		var on := S.panel(Color(tc, 0.20), 8, tc, 2, 0)
		var off := S.panel(Color(1, 1, 1, 0.04), 8, Color(tc, 0.3), 1, 0)
		for sb in [on, off]:
			sb.content_margin_left = 14
			sb.content_margin_right = 14
			sb.content_margin_top = 8
			sb.content_margin_bottom = 8
		b.add_theme_stylebox_override("normal", off)
		b.add_theme_stylebox_override("hover", on)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		b.pressed.connect(func():
			_mods_slot = slot
			switch_tab(&"mods"))
		sel_row.add_child(b)
	if not lo.has(_mods_slot) and any_slot != "":
		_mods_slot = any_slot
	var entry: Dictionary = lo.get(_mods_slot, {}) if lo.get(_mods_slot, {}) is Dictionary else {}
	var tier := int(entry.get("tier", 0))
	var cap: int = MOD_SLOTS_BY_TIER[clampi(tier, 0, 4)]
	var installed: Array = entry.get("mods", []) if entry.get("mods", []) is Array else []
	var used_cats := {}
	for m in installed:
		var md := ShopData.find_by_id(ShopData.mods(), str(m.get("id", m)) if m is Dictionary else str(m))
		used_cats[str(md.get("category", ""))] = str(md.get("name", m))
	# sockets
	var sockets := HBoxContainer.new()
	sockets.add_theme_constant_override("separation", 10)
	_list_box.add_child(sockets)
	for cat in ["barrel", "core", "mag", "charm"]:
		var col: Color = MOD_CAT_COLORS[cat]
		sockets.add_child(_status_tile(cat.to_upper(), str(used_cats.get(cat, "EMPTY")), "socket", col))
	var capl := S.label("MOD CAPACITY %d / %d  (%s)" % [installed.size(), cap, S.tier_name(tier)], S.FS_SMALL, S.tier_color(tier), 700, true)
	_list_box.add_child(capl)
	_make_grid(3)
	var upg_id := "upgrade_tier" if ShopData.has_catalog() else "tier_upgrade"
	var reroll_id := "mod_reroll"
	for m in ShopData.mods():
		var cat := str(m.get("category", ""))
		if cat in ["upgrade", "tier_upgrade"]:
			upg_id = str(m.get("id", upg_id))
			continue
		if cat in ["reroll", "mod_reroll", "service"]:
			reroll_id = str(m.get("id", reroll_id))
			continue
		var e: Dictionary = m.duplicate()
		e["kind"] = "mod"
		e["mod_id"] = str(m.get("id", ""))
		e["item_id"] = ShopData.mod_purchase_id(str(m.get("id", "")))
		e["category"] = "mod"
		e["mod_cat"] = cat
		var pi := ShopData.price_info(stop, e)
		e["price"] = _service_price(str(e.item_id), int(pi.price))
		e["base"] = int(pi.base)
		e["discount"] = float(pi.discount)
		e["color"] = MOD_CAT_COLORS.get(cat, S.GOLD)
		e["opts"] = {"slot": _mods_slot, "kind": "mod"}
		if entry.is_empty():
			e["block"] = "no_weapon"
		elif used_cats.has(cat):
			e["block"] = "dup_cat"
		elif installed.size() >= cap:
			e["block"] = "mods_full"
		_add_card(e)
	# tier upgrade + reroll
	var up_price := ShopData.upgrade_price(tier)
	if tier >= 2 and tier < 4:
		var upi := ShopData.price_info(stop, {"id": upg_id, "category": "service", "price": up_price}, 0, {"from_tier": tier})
		if int(upi.price) > 0:
			up_price = int(upi.price)
	var up := {"kind": "upgrade", "item_id": upg_id, "name": "Tier Upgrade", "category": "service",
		"flavor": "%s \u2192 %s. Bench-only past Junior." % [S.tier_name(tier), S.tier_name(mini(tier + 1, 4))] if tier < 4 else "Already Grad Student. There is no PhD tier. Yet.",
		"price": up_price, "base": up_price, "discount": 0.0, "color": S.tier_color(mini(tier + 1, 4)), "opts": {"slot": _mods_slot, "kind": "upgrade"}}
	if tier < 2:
		up["block"] = "dup_upgrade"
		up["price"] = 0
	elif tier >= 4:
		up["block"] = "max_tier"
	_add_card(up)
	var rr_base := ShopData.reroll_price()
	var rr := {"kind": "reroll", "item_id": reroll_id, "name": "Mod Reroll", "category": "service", "flavor": "Re-roll a mod's numbers. Reroll your rice while you're at it.",
		"price": rr_base, "base": rr_base, "discount": 0.0, "color": S.GOLD, "opts": {"slot": _mods_slot, "kind": "reroll", "mod_index": 0}}
	var rpi := ShopData.price_info(stop, {"id": reroll_id, "category": "mods", "price": rr_base})
	rr["price"] = int(rpi.price)
	rr["discount"] = float(rpi.discount)
	if installed.is_empty():
		rr["block"] = "no_mods"
	_add_card(rr)


# ---------------------------------------------------------------- CITYBUS
func _build_bus_tab() -> void:
	_list_box.add_child(_section_header("CITYBUS", "Ride between captured stops. %d BB per rider. Exact change not required." % BUS_FARE))
	_make_grid(2)
	var here := _here_xz()
	var rows: Array = []
	var sys: Node = _find_system_node("RestStops")
	if sys == null:
		var root := _scene_root()
		if root != null:
			sys = root.get_node_or_null("Systems/RestStops")
	if opts.get("open_stops", null) is Array:
		for s in opts["open_stops"]:
			if s is Dictionary:
				rows.append({"data": s, "xz": ShopData.stop_xz(s)})
	elif sys != null and sys.has_method("get_open_stops"):
		for n in sys.call("get_open_stops"):
			if n == null or not is_instance_valid(n):
				continue
			var d: Variant = n.get("data")
			var dd: Dictionary = d if d is Dictionary else {"id": str(n.name)}
			var xz := ShopData.stop_xz(dd)
			if n is Node3D:
				xz = Vector2((n as Node3D).global_position.x, (n as Node3D).global_position.z)
			rows.append({"data": dd, "xz": xz})
	for r in rows:
		var d: Dictionary = r.data
		if str(d.get("id", "")) == str(stop_id):
			continue
		var dist: float = here.distance_to(r.xz)
		var cols := ShopData.stop_colors(d)
		var e := {"kind": "bus", "item_id": "citybus_fare", "name": str(d.get("display_name", ShopData.stop_title(d))),
			"to_stop": str(d.get("id", "")), "dist": dist, "category": "service",
			"flavor": "%s away. %s" % [_fmt_dist(dist), _bus_quip(dist)],
			"price": BUS_FARE, "base": BUS_FARE, "discount": 0.0,
			"color": S.readable_accent(S.hex(cols.get("primary", null), S.GOLD)), "opts": {"to": str(d.get("id", ""))}}
		_add_card(e)
	if _cards.is_empty():
		_list_box.add_child(_empty_note("No other stops are open. Capture more dining courts and the bus will find you."))


func _here_xz() -> Vector2:
	var pl := _local_player()
	if pl is Node3D and pl.is_inside_tree():
		var p := (pl as Node3D).global_position
		return Vector2(p.x, p.z)
	if stop_node is Node3D and stop_node.is_inside_tree():
		var q := (stop_node as Node3D).global_position
		return Vector2(q.x, q.z)
	return ShopData.stop_xz(stop)


func _bus_quip(d: float) -> String:
	if d < 400:
		return "Honestly, you could walk. We won't judge. Much."
	if d < 900:
		return "Ten minutes on foot, ninety seconds on the bus."
	return "Long haul. Nap on the bus, it's safe-ish."


func _fmt_dist(d: float) -> String:
	if d >= 1000.0:
		return "%.1f km" % (d / 1000.0)
	return "%d m" % int(roundf(d / 10.0) * 10.0)


func _fmt_time(sec: float) -> String:
	var s := int(ceilf(sec))
	return "%d:%02d" % [s / 60, s % 60]


func _empty_note(text: String) -> Control:
	var l := S.label(text, S.FS_BODY, S.TEXT_MUTED, 400)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


# ======================================================================= cards
func _add_card(e: Dictionary) -> Button:
	var btn := Button.new()
	btn.name = "Card_" + str(e.get("item_id", "x")).validate_node_name()
	btn.focus_mode = Control.FOCUS_ALL
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col: Color = e.get("color", S.GOLD)
	var tall: bool = str(e.get("kind", "")) == "weapon"
	btn.custom_minimum_size = Vector2(0, 206 if tall else 168)
	btn.clip_contents = false
	_style_card(btn, col, false)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 20)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 12)
	btn.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)
	# top row: badges only (clipped so a wide font can never push the card wider than its grid cell)
	var topclip := Control.new()
	topclip.name = "BadgeRow"
	topclip.clip_contents = true
	topclip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topclip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(topclip)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 6)
	topclip.add_child(top)
	top.minimum_size_changed.connect(func(): topclip.custom_minimum_size.y = top.get_combined_minimum_size().y)
	top.add_child(_badge(_badge_text(e), col))
	if e.kind == "weapon":
		var tc: Color = TYPE_COLORS.get(str(e.get("type", "kinetic")), S.TEXT_DIM)
		var tdot := _badge(str(e.get("type", "kinetic")).to_upper(), tc, true)
		top.add_child(tdot)
		if bool(e.get("chef", false)):
			var cb := _badge("\u2605 CHEF'S CHOICE", S.GOLD_BRIGHT)
			cb.name = "ChefBadge"
			top.add_child(cb)
		elif bool(e.get("house", false)):
			var hb := _badge("\u2605 HOUSE SPECIAL", S.GOLD_BRIGHT)
			hb.name = "HouseBadge"
			top.add_child(hb)
	topclip.custom_minimum_size.y = top.get_combined_minimum_size().y
	# name
	var nm := S.label(str(e.get("name", "?")), 25 if tall else S.FS_H2, Color.WHITE, 700, true)
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.clip_text = true
	v.add_child(nm)
	# subline + tier/kind tag on its own row (right-aligned)
	var sub := _card_subline(e)
	var rt := _card_right_tag(e)
	if sub != "" or rt != "":
		var srow := HBoxContainer.new()
		srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		srow.add_theme_constant_override("separation", 10)
		v.add_child(srow)
		var sl := S.label(sub, S.FS_SMALL, S.GOLD if e.kind == "weapon" else S.TEXT_DIM, 400)
		sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sl.clip_text = true
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		srow.add_child(sl)
		if rt != "":
			var rl := S.label(rt, S.FS_TINY, col, 700, true)
			rl.name = "TierTag"
			rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			srow.add_child(rl)
	var fl := S.label(str(e.get("flavor", "")), S.FS_SMALL, S.TEXT_MUTED.lightened(0.15), 400)
	fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fl.max_lines_visible = 2
	fl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(fl)
	# bottom: status tag + price
	var bot := HBoxContainer.new()
	bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bot)
	var tag := S.label("", S.FS_TINY, S.GOOD, 700, true)
	tag.name = "Tag"
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag.clip_text = true
	tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bot.add_child(tag)
	var price := S.rich(S.FS_H2, Color.WHITE)
	price.name = "Price"
	price.fit_content = true
	price.scroll_active = false
	price.autowrap_mode = TextServer.AUTOWRAP_OFF
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price.size_flags_horizontal = Control.SIZE_SHRINK_END
	price.add_theme_font_override("normal_font", S.font(700, true))
	price.add_theme_font_override("bold_font", S.font(700, true))
	bot.add_child(price)

	btn.set_meta("entry", e)
	btn.pressed.connect(_on_card_pressed.bind(btn))
	btn.focus_entered.connect(func():
		if not _last_input_mouse:
			_select_entry(e, false))
	btn.mouse_entered.connect(_on_card_hover.bind(btn, true))
	btn.mouse_exited.connect(_on_card_hover.bind(btn, false))
	btn.resized.connect(func(): btn.pivot_offset = btn.size * 0.5)
	_grid.add_child(btn)
	_cards.append({"btn": btn, "entry": e})
	_refresh_card(btn)
	return btn


func _badge(text: String, col: Color, ghost: bool = false) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := S.panel(Color(col, 0.0 if ghost else 0.16), 4, Color(col, 0.45 if ghost else 0.0), 1 if ghost else 0, 0)
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", st)
	p.add_child(S.label(text, S.FS_TINY, col.lightened(0.1), 700, true))
	return p


func _badge_text(e: Dictionary) -> String:
	match str(e.kind):
		"weapon":
			return ShopData.norm_slot(str(e.get("slot", ""))).to_upper()
		"perk":
			return "TO-GO" if str(e.get("kind_perk", e.get("opts", {}).get("kind", "meal"))) == "to_go" else "MEAL"
		"supply":
			return str(e.get("category", "supply")).to_upper()
		"mod":
			return str(e.get("mod_cat", "mod")).to_upper()
		"upgrade":
			return "BENCH"
		"reroll":
			return "BENCH"
		"bus":
			return "ROUTE"
	return "ITEM"


func _card_right_tag(e: Dictionary) -> String:
	match str(e.kind):
		"weapon":
			return S.tier_name(int(e.get("tier", 0))).to_upper()
		"perk":
			var d := float(e.get("duration_sec", 0))
			return _fmt_time(d) if d >= 60 else ("%ds" % int(d) if d > 0 else "")
		"bus":
			return _fmt_dist(float(e.get("dist", 0)))
	return ""


func _card_subline(e: Dictionary) -> String:
	match str(e.kind):
		"weapon":
			var nick := str(e.get("nick", ""))
			return "\u201C%s\u201D" % nick if nick != "" else S.TIER_RARITY[clampi(int(e.get("tier", 0)), 0, 4)] + " issue"
		"perk":
			return "Signature perk of this stop" if str(e.get("id", "")) == str(stop.get("perk_id", "")) else "Also on the menu"
	return ""


func _style_card(btn: Button, col: Color, sel: bool) -> void:
	var n := S.panel(Color(0.10, 0.104, 0.118, 0.88), 10, Color(col, 0.28), 1, 0)
	n.border_width_left = 4
	n.border_color = Color(col, 0.85)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.135, 0.138, 0.155, 0.94)
	h.border_color = col
	var s := n.duplicate() as StyleBoxFlat
	s.bg_color = Color(col.darkened(0.55), 0.55).blend(Color(0.11, 0.11, 0.12, 0.55))
	s.set_border_width_all(2)
	s.border_width_left = 5
	s.border_color = col
	s.shadow_color = Color(col, 0.25)
	s.shadow_size = 14
	var f := S.panel(Color(0, 0, 0, 0), 11, S.GOLD_BRIGHT, 2)
	f.draw_center = false
	f.set_expand_margin_all(3)
	btn.add_theme_stylebox_override("normal", s if sel else n)
	btn.add_theme_stylebox_override("hover", s if sel else h)
	btn.add_theme_stylebox_override("pressed", s)
	btn.add_theme_stylebox_override("hover_pressed", s)
	btn.add_theme_stylebox_override("focus", f)
	btn.add_theme_stylebox_override("disabled", n)


func _on_card_hover(btn: Button, inside: bool) -> void:
	if not is_instance_valid(btn):
		return
	if inside:
		_play_ui(&"ui_hover")
	var tw := btn.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", Vector2(1.02, 1.02) if inside else Vector2.ONE, 0.12)


func _on_card_pressed(btn: Button) -> void:
	var e: Dictionary = btn.get_meta("entry", {})
	var was_selected: bool = not selected.is_empty() and selected.get("item_id") == e.get("item_id") and selected.get("to_stop", "") == e.get("to_stop", "")
	_select_entry(e, true)
	_play_ui(&"ui_confirm")
	if (not _last_input_mouse or was_selected) and _buy_btn != null and not _buy_btn.disabled:
		_buy_btn.grab_focus()


func _card_for(e: Dictionary) -> Button:
	for c in _cards:
		if c.entry.get("item_id") == e.get("item_id") and c.entry.get("to_stop", "") == e.get("to_stop", ""):
			return c.btn
	return null


## Returns "" if buyable, else a block reason key.
func _block_reason(e: Dictionary) -> String:
	if is_closed_stop and e.kind != "bus":
		return closed_reason if closed_reason != "" else "closed"
	if e.has("block"):
		return str(e.block)
	if e.kind == "weapon":
		var owned := _owns_weapon(str(e.get("weapon_id", "")))
		if not owned.is_empty() and int(owned.get("tier", 0)) >= int(e.get("tier", 0)) and ShopData.norm_slot(str(e.slot)) != "gadget":
			return "already_owned"
	if int(e.get("price", 0)) > _target_balance:
		return "insufficient_funds"
	return ""


func _block_text(reason: String, e: Dictionary) -> String:
	match reason:
		"insufficient_funds":
			var short := int(e.get("price", 0)) - _target_balance
			return ShopData.broke_text(short, abs(hash(str(e.get("item_id", ""))))) 
		"already_owned":
			return "Already in your loadout. Greed is not a stat."
		"slot_full":
			return "Both To-Go pockets are full. Eat something first."
		"dup_cat":
			return "Already rocking a %s mod. One per category, hotshot." % str(e.get("mod_cat", ""))
		"mods_full":
			return "No free mod sockets. Upgrade the tier for more."
		"no_weapon":
			return "Nothing in that slot to mod. Bold strategy."
		"dup_upgrade":
			return "Below Junior? Pick up duplicates in the field to level up for free."
		"max_tier":
			return "Grad Student is the ceiling. Go outside."
		"no_mods":
			return "No mods to reroll. Install one first."
		"occupied":
			return "Robots run this counter right now. Capture the stop first."
	return ShopData.fail_text(reason)


func _refresh_card(btn: Button) -> void:
	var e: Dictionary = btn.get_meta("entry", {})
	var reason := _block_reason(e)
	var price_rt := btn.find_child("Price", true, false) as RichTextLabel
	var tag := btn.find_child("Tag", true, false) as Label
	var p := int(e.get("price", 0))
	var base := int(e.get("base", p))
	var pcol := Color.WHITE if reason != "insufficient_funds" else S.BAD
	if price_rt != null:
		var txt := ""
		if p <= 0 and e.kind in ["weapon"]:
			txt = "[color=#%s]STARTER[/color]" % S.GOOD.to_html(false)
		elif p <= 0 and e.kind == "upgrade":
			txt = "[color=#%s]FIELD ONLY[/color]" % S.TEXT_MUTED.to_html(false)
		else:
			if base > p:
				txt += "[font_size=15][color=#8a8a8a][s]%s[/s][/color][/font_size]  " % S.fmt_int(base)
			txt += "[color=#%s]%s[/color] [font_size=14][color=#%s]BB[/color][/font_size]" % [pcol.to_html(false), S.fmt_int(p), S.GOLD.to_html(false)]
		price_rt.text = txt
		_fit_rich_width(price_rt)
	if tag != null:
		var t := ""
		var tc := S.GOOD
		if e.kind == "weapon":
			var eq := _equipped_for_slot(str(e.slot))
			if str(eq.get("id", "")) == str(e.get("weapon_id", "")):
				t = "EQUIPPED"
		if t == "" and float(e.get("discount", 0.0)) > 0.0:
			t = _deal_text(e)
			tc = S.WARN
		if t == "" and reason == "insufficient_funds":
			t = "NEED %s" % S.fmt_int(p - _target_balance)
			tc = S.BAD
		tag.text = t
		tag.add_theme_color_override("font_color", tc)
	btn.modulate = Color(1, 1, 1, 1) if reason == "" or reason == "insufficient_funds" or reason == "already_owned" else Color(0.75, 0.75, 0.75, 0.85)
	if reason == "insufficient_funds":
		btn.modulate = Color(0.9, 0.86, 0.86, 1)


## Size a non-wrapping RichTextLabel to its content width (font-agnostic; deferred re-fit once laid out).
func _fit_rich_width(rt: RichTextLabel, deferred: bool = false) -> void:
	if rt == null or not is_instance_valid(rt):
		return
	var w := float(rt.get_content_width())
	if w > 0.0:
		rt.custom_minimum_size.x = ceilf(w) + 4.0
	if not deferred:
		_fit_rich_width.call_deferred(rt, true)


func _refresh_affordability() -> void:
	for c in _cards:
		if is_instance_valid(c.btn):
			_refresh_card(c.btn)
	if not selected.is_empty():
		_update_buy_state()


# ======================================================================= detail pane
func _clear_detail() -> VBoxContainer:
	for c in _detail_panel.get_children():
		_detail_panel.remove_child(c)
		c.queue_free()
	_stat_bars.clear()
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	_detail_panel.add_child(outer)
	return outer


func _show_empty_detail() -> void:
	var outer := _clear_detail()
	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 28)
	outer.add_child(m)
	var l := S.label("Pick something shiny.", S.FS_H2, S.TEXT_MUTED, 700, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	m.add_child(l)
	_buy_btn = null
	_reason_label = null


func _select_entry(e: Dictionary, user: bool) -> void:
	selected = e
	for c in _cards:
		if is_instance_valid(c.btn):
			var sel: bool = c.entry.get("item_id") == e.get("item_id") and c.entry.get("to_stop", "") == e.get("to_stop", "")
			_style_card(c.btn, c.entry.get("color", S.GOLD), sel)
	var col: Color = e.get("color", S.GOLD)
	var outer := _clear_detail()
	# colour stripe
	var stripe := ColorRect.new()
	stripe.color = col
	stripe.custom_minimum_size = Vector2(0, 4)
	outer.add_child(stripe)
	var hero := _build_detail_hero(e, col)
	outer.add_child(hero)
	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 26)
	m.add_theme_constant_override("margin_right", 26)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 22)
	outer.add_child(m)
	# body scrolls (never pushes the pane past the window at 1080p / wide fonts); buy row stays pinned
	var droot := VBoxContainer.new()
	droot.add_theme_constant_override("separation", 10)
	m.add_child(droot)
	var dscroll := ScrollContainer.new()
	dscroll.name = "DetailScroll"
	dscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	droot.add_child(dscroll)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 8)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dgutter := MarginContainer.new()
	dgutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dgutter.add_theme_constant_override("margin_right", 14)
	dscroll.add_child(dgutter)
	dgutter.add_child(_detail)

	var fl := str(e.get("flavor", ""))
	if fl != "":
		var q := HBoxContainer.new()
		q.add_theme_constant_override("separation", 12)
		var qbar := ColorRect.new()
		qbar.color = Color(S.GOLD, 0.7)
		qbar.custom_minimum_size = Vector2(3, 0)
		q.add_child(qbar)
		var qt := S.rich(S.FS_BODY, S.TEXT_DIM)
		qt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qt.text = "[i]\u201C%s\u201D[/i]" % fl
		q.add_child(qt)
		_detail.add_child(q)

	match str(e.kind):
		"weapon":
			_detail_weapon(e)
		"perk":
			_detail_perk(e)
		"bus":
			_detail_bus(e)
		_:
			_detail_generic(e)

	droot.add_child(_build_buy_row(e, col))
	_update_buy_state()
	if user:
		_detail_panel.modulate = Color(1.15, 1.15, 1.15, 1)
		var tw := create_tween()
		tw.tween_property(_detail_panel, "modulate", Color.WHITE, 0.18)


func _build_detail_hero(e: Dictionary, col: Color) -> Control:
	var hero := PanelContainer.new()
	var hs := StyleBoxFlat.new()
	hs.bg_color = Color(col.darkened(0.6), 0.35)
	hs.content_margin_left = 26
	hs.content_margin_right = 26
	hs.content_margin_top = 18
	hs.content_margin_bottom = 16
	hero.add_theme_stylebox_override("panel", hs)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	hero.add_child(v)
	var kick := ""
	match str(e.kind):
		"weapon":
			kick = "%s  \u2022  %s  \u2022  %s" % [S.tier_name(int(e.tier)).to_upper(), S.TIER_RARITY[clampi(int(e.tier), 0, 4)].to_upper(), ShopData.norm_slot(str(e.slot)).to_upper()]
		"perk":
			kick = _badge_text(e) + ("  \u2022  " + _card_right_tag(e) if _card_right_tag(e) != "" else "")
		"bus":
			kick = "CITYBUS  \u2022  " + _fmt_dist(float(e.get("dist", 0)))
		_:
			kick = _badge_text(e)
	v.add_child(S.label(kick, S.FS_TINY, col.lightened(0.15), 700, true))
	var nm := S.label(str(e.get("name", "")), 36, Color.WHITE, 700, true)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	S.outline(nm, 4, Color(0, 0, 0, 0.5))
	v.add_child(nm)
	if e.kind == "weapon" and str(e.get("nick", "")) != "":
		v.add_child(S.label("\u201C%s\u201D" % str(e.nick), S.FS_BODY, S.GOLD, 400))
	return hero


func _detail_weapon(e: Dictionary) -> void:
	var wid := str(e.get("weapon_id", ""))
	var tier := int(e.get("tier", 0))
	var st := ShopData.weapon_stats(wid, tier)
	var eq := _equipped_for_slot(str(e.slot))
	var cmp := {}
	var vs_txt := "Nothing equipped in that slot. Anything is an upgrade."
	if not eq.is_empty():
		cmp = ShopData.weapon_stats(str(eq.id), int(eq.get("tier", 0)))
		var en := str(ShopData.weapon_def(str(eq.id)).get("name", eq.id))
		vs_txt = "vs. equipped  [color=#%s][b]%s[/b][/color]  [color=#%s](%s)[/color]" % [Color.WHITE.to_html(false), en, S.tier_color(int(eq.get("tier", 0))).to_html(false), S.tier_name(int(eq.get("tier", 0)))]
		if str(eq.id) == wid:
			vs_txt = "[color=#%s]You're holding this one.[/color] Bars show the upgrade at this tier." % S.GOOD.to_html(false)
	var vh := S.rich(S.FS_SMALL, S.TEXT_DIM)
	vh.text = vs_txt
	_detail.add_child(vh)
	if bool(e.get("tierable", false)):
		_detail.add_child(_build_tier_picker(e))
	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 2)
	_detail.add_child(bars)
	var defs := [
		["DAMAGE", "damage", 260.0, false, "%d"],
		["FIRE RATE", "rpm", 900.0, false, "%d rpm"],
		["MAGAZINE", "mag", 40.0, false, "%d"],
		["RELOAD", "reload", 3.0, true, "%.2f s"],
		["RANGE", "range", 120.0, false, "%d m"],
	]
	for d in defs:
		var b := _StatBar.new()
		b.label_text = d[0]
		b.value = float(st.get(d[1], 0.0))
		b.compare = float(cmp.get(d[1], -1.0)) if not cmp.is_empty() else -1.0
		b.max_v = d[2]
		b.invert = d[3]
		b.fmt = d[4]
		b.col = Color(1, 1, 1, 0.9)
		bars.add_child(b)
		_stat_bars.append(b)
		b.play()
	var sp := str(e.get("special", ""))
	if sp != "":
		_detail.add_child(_mini_header("SPECIAL"))
		var spl := S.rich(S.FS_BODY, S.TEXT)
		spl.text = sp
		_detail.add_child(spl)


func _build_tier_picker(e: Dictionary) -> Control:
	const SHORT := ["FRESHMAN", "SOPHOMORE", "JUNIOR", "SENIOR", "GRAD"]
	var row := HBoxContainer.new()
	row.name = "TierPicker"
	row.add_theme_constant_override("separation", 6)
	var cur := int(e.get("tier", 0))
	for t in range(0, MAX_SHOP_TIER + 1):
		var tc := S.tier_color(t)
		var b := Button.new()
		b.name = "Tier%d" % t
		b.text = SHORT[t]
		b.toggle_mode = true
		b.button_pressed = t == cur
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 30)
		b.add_theme_font_override("font", S.font(700, true))
		b.add_theme_font_size_override("font_size", S.FS_TINY)
		var off := S.panel(Color(tc, 0.06), 6, Color(tc, 0.35), 1, 0)
		var hov := S.panel(Color(tc, 0.16), 6, Color(tc, 0.8), 1, 0)
		var on := S.panel(Color(tc, 0.85), 6, tc.lightened(0.3), 2, 0)
		b.add_theme_stylebox_override("normal", off)
		b.add_theme_stylebox_override("hover", hov)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		b.add_theme_color_override("font_color", tc.lightened(0.2))
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", S.INK)
		b.add_theme_color_override("font_hover_pressed_color", S.INK)
		b.mouse_entered.connect(_play_ui.bind(&"ui_hover"))
		b.pressed.connect(set_weapon_tier.bind(str(e.get("item_id", "")), t))
		row.add_child(b)
	return row


## Picks the rarity tier for a weapon card (rebuilds the weapons tab, keeps the selection).
func set_weapon_tier(item_id: String, tier: int) -> void:
	_tier_pick[item_id] = clampi(tier, 0, MAX_SHOP_TIER)
	_play_ui(&"ui_confirm")
	if current_tab != &"weapons":
		return
	switch_tab(&"weapons")
	for c in _cards:
		if str(c.entry.get("item_id", "")) == item_id:
			_select_entry(c.entry, true)
			var tp := _detail_panel.find_child("Tier%d" % tier, true, false) as Button
			if tp != null and not _last_input_mouse:
				tp.grab_focus()
			break


func _detail_perk(e: Dictionary) -> void:
	var to_go := str(e.get("kind", "meal")) == "to_go" or str(e.get("opts", {}).get("kind", "")) == "to_go"
	_detail.add_child(_mini_header("HOW IT WORKS"))
	var how := S.rich(S.FS_BODY, S.TEXT)
	if to_go:
		how.text = "Goes in a To-Go pocket ([b]max 2[/b]). Use it whenever, wherever. No table required."
	else:
		how.text = "Eat-in meal. [b]One meal active at a time[/b]; eating again refreshes the timer. Lasts [b]%s[/b]." % _fmt_time(float(e.get("duration_sec", 0)))
	_detail.add_child(how)
	var fx: Dictionary = e.get("effects", {}) if e.get("effects", {}) is Dictionary else {}
	if not fx.is_empty():
		_detail.add_child(_mini_header("EFFECTS"))
		var lines: Array = []
		for k in fx.keys():
			var v := float(fx[k])
			var good := v > 0.0
			if str(k) in ["revive_time", "fall_dmg", "knockback", "reload"]:
				good = v < 0.0
			var txt := ""
			if absf(v) < 1.0:
				txt = "%+d%%" % int(roundf(v * 100.0))
			else:
				txt = "%+d" % int(v)
			lines.append("[color=#%s][b]%s[/b][/color]  %s" % [(S.GOOD if good else S.BAD).to_html(false), txt, str(k).replace("_", " ").capitalize()])
		var r := S.rich(S.FS_BODY, S.TEXT)
		r.text = "\n".join(PackedStringArray(lines))
		_detail.add_child(r)


func _detail_bus(e: Dictionary) -> void:
	_detail.add_child(_mini_header("ROUTE"))
	var r := S.rich(S.FS_BODY, S.TEXT)
	r.text = "[b]%s[/b]  \u2192  [b]%s[/b]\n[color=#%s]%s straight-line. Fare charged per rider at boarding.[/color]" % [ShopData.stop_title(stop), str(e.name), S.TEXT_DIM.to_html(false), _fmt_dist(float(e.get("dist", 0)))]
	_detail.add_child(r)


func _detail_generic(e: Dictionary) -> void:
	var cat := str(e.get("category", ""))
	var what := ""
	match str(e.kind):
		"mod":
			what = "Installs on your [b]%s[/b]. One mod per category; sockets scale with tier." % _mods_slot.to_upper()
		"upgrade":
			what = "Raises your [b]%s[/b] by one class year: more damage, more mag, more sockets." % _mods_slot.to_upper()
		"reroll":
			what = "Re-rolls the numbers on one installed mod on your [b]%s[/b]." % _mods_slot.to_upper()
		_:
			match cat:
				"ammo":
					what = "Instant refill. Applies the moment the register dings."
				"armor":
					what = "Tops off your shield battery to full."
				"consumable":
					what = "Goes in your pack. Use when things get spicy."
				"service":
					what = "A service, rendered immediately."
				_:
					what = "Exactly what it says on the receipt."
	_detail.add_child(_mini_header("DETAILS"))
	var r := S.rich(S.FS_BODY, S.TEXT)
	r.text = what
	_detail.add_child(r)


func _mini_header(t: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(S.label(t, S.FS_TINY, S.GOLD, 700, true))
	var line := ColorRect.new()
	line.color = Color(S.GOLD, 0.18)
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(line)
	return h


func _build_buy_row(e: Dictionary, col: Color) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 10)
	v.add_child(pr)
	var p := int(e.get("price", 0))
	var base := int(e.get("base", p))
	var price := S.label(S.fmt_int(p) if p > 0 else "FREE", 40, Color.WHITE, 700, true)
	pr.add_child(price)
	var bb := S.label("BB", S.FS_BODY, S.GOLD, 700, true)
	bb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bb.visible = p > 0
	pr.add_child(bb)
	if base > p and p > 0:
		var strike := _StrikeLabel.new()
		strike.text = S.fmt_int(base)
		strike.add_theme_font_override("font", S.font(700, true))
		strike.add_theme_font_size_override("font_size", S.FS_H2)
		strike.add_theme_color_override("font_color", S.TEXT_MUTED)
		strike.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pr.add_child(strike)
		pr.add_child(_badge(_deal_text(e), S.WARN))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pr.add_child(sp)
	var after := S.label("", S.FS_SMALL, S.TEXT_DIM, 400)
	after.name = "After"
	after.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pr.add_child(after)

	_buy_btn = Button.new()
	_buy_btn.name = "BuyButton"
	_buy_btn.custom_minimum_size = Vector2(0, 64)
	_buy_btn.focus_mode = Control.FOCUS_ALL
	_buy_btn.add_theme_font_override("font", S.font(700, true))
	_buy_btn.add_theme_font_size_override("font_size", 26)
	_buy_btn.pressed.connect(_on_buy_pressed)
	_buy_btn.mouse_entered.connect(_play_ui.bind(&"ui_hover"))
	v.add_child(_buy_btn)
	_reason_label = S.label("", S.FS_BODY, S.BAD, 600)
	_reason_label.name = "Reason"
	_reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reason_label.custom_minimum_size = Vector2(0, 26)
	_reason_label.visible = false
	v.add_child(_reason_label)
	return v


func _buy_verb(e: Dictionary) -> String:
	match str(e.kind):
		"weapon":
			return "BUY"
		"perk":
			return "TAKE TO-GO" if str(e.get("kind_perk", (e.get("opts", {}) as Dictionary).get("kind", "meal"))) == "to_go" else "EAT IN"
		"mod":
			return "INSTALL"
		"upgrade":
			return "UPGRADE"
		"reroll":
			return "REROLL"
		"bus":
			return "BOARD BUS"
	return "BUY"


func _update_buy_state() -> void:
	if _buy_btn == null or not is_instance_valid(_buy_btn) or selected.is_empty():
		return
	var e := selected
	var reason := _block_reason(e)
	var p := int(e.get("price", 0))
	var after := _buy_btn.get_parent().find_child("After", true, false) as Label
	if after != null:
		if p > 0 and reason == "":
			after.text = "Balance after: %s" % S.fmt_int(_target_balance - p)
		else:
			after.text = ""
	if not pending.is_empty():
		_buy_btn.disabled = true
		_buy_btn.text = "RINGING YOU UP\u2026"
		_style_buy(false, true)
		return
	_buy_btn.disabled = reason != ""
	if reason == "":
		_buy_btn.text = "%s  \u2022  %s BB" % [_buy_verb(e), S.fmt_int(p)] if p > 0 else _buy_verb(e)
		_style_buy(true, false)
		if _reason_label != null and last_feedback == "":
			_reason_label.text = ""
	else:
		var short := {"insufficient_funds": "CAN'T AFFORD", "already_owned": "OWNED", "closed": "CLOSED", "occupied": "CLOSED",
			"slot_full": "POCKETS FULL", "dup_cat": "SOCKET TAKEN", "mods_full": "NO SOCKETS", "max_tier": "MAXED",
			"dup_upgrade": "FIELD UPGRADE ONLY", "no_mods": "NO MODS", "no_weapon": "EMPTY SLOT"}
		_buy_btn.text = str(short.get(reason, "UNAVAILABLE"))
		_style_buy(false, false, reason == "insufficient_funds")
		if _reason_label != null:
			_reason_label.text = _block_text(reason, e)
			_reason_label.add_theme_color_override("font_color", S.BAD if reason in ["insufficient_funds", "closed", "occupied"] else S.TEXT_DIM)


func _style_buy(enabled: bool, busy: bool, broke: bool = false) -> void:
	var n := S.panel(S.GOLD, 8, S.GOLD_BRIGHT, 1, 0)
	var h := S.panel(S.GOLD_BRIGHT, 8, Color.WHITE, 1, 0)
	h.shadow_color = Color(S.GOLD, 0.45)
	h.shadow_size = 16
	var pz := S.panel(S.GOLD_DEEP, 8, S.GOLD, 1, 0)
	var d := S.panel(Color(0.16, 0.06, 0.07, 0.9) if broke else Color(1, 1, 1, 0.05), 8, Color(S.BAD, 0.6) if broke else Color(1, 1, 1, 0.08), 1, 0)
	if busy:
		d = S.panel(Color(S.GOLD, 0.35), 8, S.GOLD, 1, 0)
	var f := S.panel(Color(0, 0, 0, 0), 10, Color.WHITE, 2)
	f.draw_center = false
	f.set_expand_margin_all(4)
	_buy_btn.add_theme_stylebox_override("normal", n)
	_buy_btn.add_theme_stylebox_override("hover", h)
	_buy_btn.add_theme_stylebox_override("pressed", pz)
	_buy_btn.add_theme_stylebox_override("hover_pressed", pz)
	_buy_btn.add_theme_stylebox_override("disabled", d)
	_buy_btn.add_theme_stylebox_override("focus", f)
	_buy_btn.add_theme_color_override("font_color", S.INK)
	_buy_btn.add_theme_color_override("font_hover_color", S.INK)
	_buy_btn.add_theme_color_override("font_pressed_color", S.INK)
	_buy_btn.add_theme_color_override("font_focus_color", S.INK)
	_buy_btn.add_theme_color_override("font_disabled_color", S.BAD.lightened(0.2) if broke else (S.GOLD_BRIGHT if busy else S.TEXT_MUTED))


# ======================================================================= purchasing
func _on_buy_pressed() -> void:
	if selected.is_empty():
		return
	buy(selected)


## Attempts to buy entry `e` (dictionary from a card). Returns true if a request was sent.
func buy(e: Dictionary) -> bool:
	if not pending.is_empty():
		return false
	var reason := _block_reason(e)
	if reason != "":
		_fail_feedback(reason, e)
		return false
	last_feedback = ""
	if e.kind == "bus":
		return _request_bus(e)
	if service == null or not is_instance_valid(service):
		_bind_service()
	var item_id := StringName(str(e.get("item_id", "")))
	var o: Dictionary = (e.get("opts", {}) as Dictionary).duplicate() if e.get("opts", {}) is Dictionary else {}
	if service == null or not service.has_method("request_purchase"):
		_fail_feedback("no_service", e)
		return false
	pending = {"item_id": item_id, "entry": e, "t": 0.0}
	_update_buy_state()
	purchase_requested.emit(stop_id, item_id, o)
	_play_ui(&"ui_confirm")
	service.call("request_purchase", stop_id, item_id, o)
	return true


func _request_bus(e: Dictionary) -> bool:
	var bus := _find_system_node("CityBus")
	if opts.get("city_bus", null) is Node:
		bus = opts["city_bus"]
	if bus == null or not bus.has_method("request_travel"):
		_fail_feedback("no_service", e)
		return false
	# Fare is charged by CityBus.host_travel(charge=true) itself; do NOT also send a citybus_fare purchase
	# (that would double-charge). The signal below is UI-local telemetry only.
	if not pending.is_empty():
		return false
	var has_result := bus.has_signal("travel_result")
	if has_result and not bus.is_connected("travel_result", _on_travel_result):
		bus.connect("travel_result", _on_travel_result)
	_bus_pending = e
	pending = {"item_id": &"citybus_fare", "entry": e, "t": 0.0}
	_update_buy_state()
	purchase_requested.emit(stop_id, &"citybus_fare", {"to": str(e.get("to_stop", ""))})
	_toast_show("[color=#%s][b]FLAGGING THE BUS…[/b][/color]  Next stop: %s." % [S.GOLD_BRIGHT.to_html(false), str(e.name)], S.GOLD)
	_play_ui(&"ui_confirm")
	# on the host travel_result fires synchronously inside this call (connected above)
	bus.call("request_travel", stop_id, StringName(str(e.get("to_stop", ""))))
	if not has_result and not _bus_pending.is_empty():
		_on_travel_result(true, "")
	return true


## CityBus.travel_result(ok, text): the host's verdict (fare charged + teleported, or why not).
func _on_travel_result(ok: bool, text: String) -> void:
	if _bus_pending.is_empty() or not is_inside_tree() or _closing:
		return
	var e := _bus_pending
	_bus_pending = {}
	pending = {}
	last_result = {"item_id": &"citybus_fare", "ok": ok, "reason": text}
	if ok:
		last_feedback = "Next stop: %s." % str(e.get("name", ""))
		_toast_show("[color=#%s][b]ALL ABOARD![/b][/color]  Next stop: %s. Hold onto something." % [S.GOLD_BRIGHT.to_html(false), str(e.get("name", ""))], S.GOLD)
		_play_ui(&"ui_buy")
		_set_target_balance(_query_balance())
		var tw := create_tween()
		tw.tween_interval(0.6)
		tw.tween_callback(close.bind(false))
	else:
		var t := text if text != "" else "The bus driver waved and kept going. Rude."
		_fail_feedback("failed", e, t)
		_update_buy_state()


func _on_purchase_result(peer_id: int, item_id: StringName, ok: bool, reason: String, new_balance: int) -> void:
	if peer_id != 0 and peer_id != local_peer_id():
		return
	last_result = {"peer_id": peer_id, "item_id": item_id, "ok": ok, "reason": reason, "new_balance": new_balance}
	var e: Dictionary = pending.get("entry", {})
	# the host may echo a resolved id (e.g. "overclocked_coil" -> "mod_overclocked_coil"); one request in flight at a time
	if e.is_empty():
		e = ShopData.item_by_id(item_id)
		e["item_id"] = str(item_id)
		if not e.has("kind"):
			e["kind"] = "supply"
	pending = {}
	if new_balance >= 0:
		if _balance_override >= 0:
			_balance_override = new_balance
		_set_target_balance(new_balance)
	if ok:
		_success_feedback(e)
	else:
		_fail_feedback(reason, e)
	# loadout/perk state may have changed -> refresh dependent tabs (keep selection)
	if ok and current_tab in [&"perks", &"mods"]:
		var keep := selected.duplicate()
		switch_tab(current_tab)
		for c in _cards:
			if c.entry.get("item_id") == keep.get("item_id"):
				_select_entry(c.entry, false)
	_refresh_affordability()


func _success_feedback(e: Dictionary) -> void:
	_play_ui(&"ui_buy")
	last_feedback = ShopData.success_text()
	var nm := str(e.get("name", e.get("item_id", "")))
	_toast_show("[color=#%s][b]KA-CHING![/b][/color]  %s\n[font_size=17][color=#%s]%s[/color][/font_size]" % [S.GOLD_BRIGHT.to_html(false), nm, S.TEXT_DIM.to_html(false), last_feedback], S.GOLD)
	if _reason_label != null and is_instance_valid(_reason_label):
		_reason_label.text = last_feedback
		_reason_label.add_theme_color_override("font_color", S.GOOD)
	var btn := _card_for(e)
	if btn != null:
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		btn.modulate = Color(1.6, 1.45, 1.0)
		tw.tween_property(btn, "scale", Vector2(1.06, 1.06), 0.08)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.22)
		tw.parallel().tween_property(btn, "modulate", Color.WHITE, 0.4)
	_pulse_balance()
	_update_buy_state()


func _fail_feedback(reason: String, e: Dictionary, override_txt: String = "") -> void:
	_play_ui(&"ui_deny")
	var txt := _block_text(reason, e) if reason != "insufficient_funds" else ShopData.fail_text("insufficient_funds")
	if override_txt != "":
		txt = override_txt
	last_feedback = txt
	if _reason_label != null and is_instance_valid(_reason_label):
		_reason_label.text = txt
		_reason_label.add_theme_color_override("font_color", S.BAD)
	_toast_show("[color=#%s][b]DECLINED[/b][/color]  %s" % [S.BAD.to_html(false), txt], S.BAD)
	_shake(_detail_panel)
	var btn := _card_for(e)
	if btn != null:
		_shake(btn)
	_update_buy_state()
	if _reason_label != null and is_instance_valid(_reason_label):
		_reason_label.text = txt
		_reason_label.add_theme_color_override("font_color", S.BAD)


func _shake(c: Control) -> void:
	if c == null or not is_instance_valid(c):
		return
	var base_x := c.position.x
	var tw := c.create_tween()
	for i in 6:
		tw.tween_property(c, "position:x", base_x + (10.0 if i % 2 == 0 else -10.0) * (1.0 - i / 6.0), 0.035)
	tw.tween_property(c, "position:x", base_x, 0.04)


func _pulse_balance() -> void:
	if _balance_label == null:
		return
	_balance_label.pivot_offset = _balance_label.size * 0.5
	var tw := _balance_label.create_tween()
	tw.tween_property(_balance_label, "scale", Vector2(1.12, 1.12), 0.08)
	tw.tween_property(_balance_label, "scale", Vector2.ONE, 0.2)


func _toast_show(bb: String, col: Color) -> void:
	if _toast == null:
		return
	_toast_label.text = bb
	var st := _toast.get_theme_stylebox("panel") as StyleBoxFlat
	if st != null:
		st = st.duplicate() as StyleBoxFlat
		st.border_color = col
		_toast.add_theme_stylebox_override("panel", st)
	_toast.visible = true
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast.modulate.a = 0.0
	_toast.offset_top = -10
	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, 0.14)
	_toast_tween.tween_property(_toast, "offset_top", 14.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.chain().tween_interval(2.4)
	_toast_tween.chain().tween_property(_toast, "modulate:a", 0.0, 0.3)


func get_toast_text() -> String:
	return _toast_label.get_parsed_text() if _toast_label != null else ""


func get_reason_text() -> String:
	return _reason_label.text if _reason_label != null and is_instance_valid(_reason_label) else ""


func get_buy_button() -> Button:
	return _buy_btn


func get_cards() -> Array:
	return _cards


func select_item(item_id: String) -> bool:
	for c in _cards:
		if str(c.entry.get("item_id", "")) == item_id or str(c.entry.get("to_stop", "")) == item_id:
			_select_entry(c.entry, true)
			return true
	return false


# ======================================================================= per-frame / input
func _process(delta: float) -> void:
	if _closing:
		return
	if _reason_label != null and is_instance_valid(_reason_label):
		var rv := _reason_label.text != ""
		if _reason_label.visible != rv:
			_reason_label.visible = rv
	_poll_t += delta
	if _poll_t >= 0.25:
		_poll_t = 0.0
		var b := _query_balance()
		if b != _target_balance and pending.is_empty():
			_set_target_balance(b)
	if not pending.is_empty():
		pending["t"] = float(pending.get("t", 0.0)) + delta
		if float(pending["t"]) > PURCHASE_TIMEOUT:
			var e: Dictionary = pending.get("entry", {})
			pending = {}
			_fail_feedback("timeout", e)
	if absf(_shown_balance - float(_target_balance)) > 0.5:
		var diff := float(_target_balance) - _shown_balance
		var step := signf(diff) * maxf(absf(diff) * 8.0 * delta, 30.0 * delta)
		if absf(step) >= absf(diff):
			_shown_balance = float(_target_balance)
		else:
			_shown_balance += step
		_update_balance_label(diff)
	elif _shown_balance != float(_target_balance):
		_shown_balance = float(_target_balance)
		_update_balance_label()


func _update_balance_label(diff: float = 0.0) -> void:
	if _balance_label == null:
		return
	_balance_label.text = S.fmt_int(int(roundf(_shown_balance)))
	var c := Color.WHITE
	if diff > 0.5:
		c = S.GOOD.lerp(Color.WHITE, 0.3)
	elif diff < -0.5:
		c = S.BAD.lerp(Color.WHITE, 0.3)
	_balance_label.add_theme_color_override("font_color", c)


func _input(event: InputEvent) -> void:
	if _closing:
		return
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		_last_input_mouse = true
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if event.is_pressed():
			_last_input_mouse = false
	if not event.is_pressed() or event.is_echo():
		return
	var grace_ok := Time.get_ticks_msec() - _opened_ms > int(CLOSE_GRACE * 1000.0)
	if event is InputEventKey:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_NONE:
			k = (event as InputEventKey).keycode
		if k == KEY_ESCAPE or k == KEY_E:
			if grace_ok:
				close()
			get_viewport().set_input_as_handled()
			return
		if k == KEY_PAGEUP:
			_cycle_tab(-1)
			get_viewport().set_input_as_handled()
			return
		if k == KEY_PAGEDOWN or k == KEY_TAB and (event as InputEventKey).ctrl_pressed:
			_cycle_tab(1)
			get_viewport().set_input_as_handled()
			return
		if k >= KEY_1 and k <= KEY_5:
			var tabs := get_tabs()
			var i := int(k - KEY_1)
			if i < tabs.size():
				switch_tab(tabs[i])
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton:
		var jb := (event as InputEventJoypadButton).button_index
		if jb == JOY_BUTTON_LEFT_SHOULDER:
			_cycle_tab(-1)
			get_viewport().set_input_as_handled()
		elif jb == JOY_BUTTON_RIGHT_SHOULDER:
			_cycle_tab(1)
			get_viewport().set_input_as_handled()
		elif jb == JOY_BUTTON_B or jb == JOY_BUTTON_BACK:
			if grace_ok:
				close()
			get_viewport().set_input_as_handled()
		elif jb == JOY_BUTTON_Y and _buy_btn != null and not _buy_btn.disabled:
			_on_buy_pressed()
			get_viewport().set_input_as_handled()


# ======================================================================= tiny custom-drawn widgets
class _StatBar extends Control:
	const SS := preload("res://ui/shop/ShopStyle.gd")
	var label_text := ""
	var value := 0.0
	var compare := -1.0
	var max_v := 1.0
	var invert := false
	var fmt := "%d"
	var col := Color.WHITE
	var anim := 1.0:
		set(v):
			anim = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(0, 28)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func play() -> void:
		anim = 0.0
		var tw := create_tween()
		tw.tween_property(self, "anim", 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		var f := SS.font(700, true)
		var fs := 15
		var h := size.y
		var ty := (h + f.get_ascent(fs) - f.get_descent(fs)) * 0.5
		draw_string(f, Vector2(0, ty), label_text, HORIZONTAL_ALIGNMENT_LEFT, 108, fs, SS.TEXT_DIM)
		var x0 := 112.0
		var x1 := size.x - 128.0
		var w := maxf(10.0, x1 - x0)
		var bh := 8.0
		var by := (h - bh) * 0.5
		draw_rect(Rect2(x0, by, w, bh), Color(1, 1, 1, 0.07))
		var na := value <= 0.0 and compare <= 0.0
		if na:
			draw_string(f, Vector2(x1 + 12, ty), "\u2014", HORIZONTAL_ALIGNMENT_LEFT, 116, fs, SS.TEXT_MUTED)
			return
		var fv := clampf(value / max_v, 0.0, 1.0) * anim
		var fc := clampf(compare / max_v, 0.0, 1.0) if compare >= 0.0 else -1.0
		var good_col := SS.GOOD
		var bad_col := SS.BAD
		if fc < 0.0:
			draw_rect(Rect2(x0, by, w * fv, bh), col)
		else:
			var lo := minf(fv, fc)
			draw_rect(Rect2(x0, by, w * lo, bh), col)
			if fv > fc:
				draw_rect(Rect2(x0 + w * fc, by, w * (fv - fc), bh), bad_col if invert else good_col)
			elif fc > fv:
				draw_rect(Rect2(x0 + w * fv, by, w * (fc - fv), bh), Color(good_col if invert else bad_col, 0.55))
			draw_rect(Rect2(x0 + w * fc - 1.0, by - 4.0, 2.0, bh + 8.0), SS.GOLD_BRIGHT)
		var txt := fmt % value if value > 0.0 else "\u2014"
		draw_string(f, Vector2(x1 + 12, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, 80, fs + 1, Color.WHITE)
		if compare >= 0.0 and value > 0.0:
			var d := value - compare
			if absf(d) > 0.005:
				var better := (d > 0.0) != invert
				var dt := ("+" if d > 0 else "-") + ((fmt.replace(" rpm", "").replace(" m", "").replace(" s", "")) % absf(d))
				draw_string(f, Vector2(x1 + 12, ty), dt, HORIZONTAL_ALIGNMENT_RIGHT, 116, fs - 1, good_col if better else bad_col)


class _StrikeLabel extends Label:
	func _draw() -> void:
		var c := get_theme_color("font_color")
		var y := size.y * 0.52
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(c, 0.9), 2.0)


class _Coin extends Control:
	const SS := preload("res://ui/shop/ShopStyle.gd")
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.5
		var c := size * 0.5
		draw_circle(c, r, SS.GOLD_DEEP)
		draw_circle(c, r - 2.5, SS.GOLD)
		draw_arc(c, r - 6.0, 0, TAU, 32, Color(SS.GOLD_DEEP, 0.8), 1.5, true)
		var f := SS.font(800, true)
		var fs := int(r * 0.95)
		var tw := f.get_string_size("BB", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(c.x - tw * 0.5, c.y + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5), "BB", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, SS.INK)


class _Stripes extends Control:
	var col := Color(1, 1, 1, 0.04)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var step := 22.0
		var x := -size.y
		while x < size.x:
			draw_line(Vector2(x, size.y), Vector2(x + size.y, 0), col, 6.0)
			x += step


class _Shutter extends Control:
	var tint := Color(0.5, 0.1, 0.1)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var base := Color(0.13, 0.135, 0.145, 0.97).lerp(tint, 0.10)
		draw_rect(Rect2(Vector2.ZERO, size), base)
		var slat := 34.0
		var y := 0.0
		var i := 0
		while y < size.y:
			draw_rect(Rect2(0, y, size.x, slat - 4.0), base.lightened(0.06 if i % 2 == 0 else 0.03))
			draw_rect(Rect2(0, y + slat - 4.0, size.x, 2.0), Color(1, 1, 1, 0.06))
			draw_rect(Rect2(0, y + slat - 2.0, size.x, 2.0), Color(0, 0, 0, 0.45))
			y += slat
			i += 1
		# hazard bottom rail
		var rail_h := 26.0
		draw_rect(Rect2(0, size.y - rail_h, size.x, rail_h), Color(0.08, 0.08, 0.08, 1))
		var x := -rail_h
		while x < size.x:
			draw_colored_polygon(PackedVector2Array([Vector2(x, size.y), Vector2(x + 18, size.y), Vector2(x + 18 + rail_h, size.y - rail_h), Vector2(x + rail_h, size.y - rail_h)]), Color("#CFB991"))
			x += 40.0
