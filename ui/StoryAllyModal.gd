class_name StoryAllyModal
extends Control
## Editorial Contact Dossier & Service Choice Modal for Major Story Allies
## (Dr. Elena Vance, Marcus "Torque" Kowski, Sable) — Track 4 M_REMASTER_UI.
## Mounts in HUDRoot/OverlaySlot (z_index = 28, visible = false, MOUSE_FILTER_IGNORE when hidden),
## joins group &"blocking_ui_modal", consumes [1]-[4] & [ESC] in _input() when visible,
## and uses dynamic UIThemeFactory.gd with 0 screen-copy shaders and 0 SubViewports.

const SchemasScript = preload("res://core/Schemas.gd")
const UI_THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"
const INPUT_BOOTSTRAP_PATH: String = "res://core/InputBootstrap.gd"
const BLOCKING_MODAL_GROUP: StringName = &"blocking_ui_modal"

# Frozen Editorial Minimalism Palette (Control x GTA VI — UIThemeFactory.gd)
const COL_SCRIM: Color = Color(0.031, 0.039, 0.055, 0.68)
const COL_MATTE_PRIMARY: Color = Color(0.055, 0.067, 0.086, 0.78)
const COL_MATTE_ELEVATED: Color = Color(0.071, 0.086, 0.110, 0.86)
const COL_MATTE_DEEP: Color = Color(0.043, 0.055, 0.075, 0.86)
const COL_SURFACE_HOVER: Color = Color(0.118, 0.141, 0.180, 0.92)
const COL_HAIRLINE_SUBTLE: Color = Color(1.000, 1.000, 1.000, 0.12)
const COL_HAIRLINE_STRONG: Color = Color(1.000, 1.000, 1.000, 0.22)
const COL_GOLD_MATTE: Color = Color(0.812, 0.655, 0.322, 1.00)
const COL_CRIMSON: Color = Color(0.788, 0.275, 0.275, 1.00)
const COL_SAGE_OK: Color = Color(0.420, 0.690, 0.565, 1.00)
const COL_OFF_WHITE: Color = Color(0.953, 0.941, 0.918, 1.00)
const COL_SLATE_MUTED: Color = Color(0.608, 0.639, 0.686, 1.00)

const MAX_ACTIONS: int = 4

signal modal_opened(ally_id: StringName)
signal modal_closed(ally_id: StringName)
signal action_selected(ally_id: StringName, action_id: StringName)

var _ally_id: StringName = &""
var _display_name: String = ""
var _role_tag: String = ""
var _badge_tag: String = "A"
var _dialogue_text: String = ""
var _accent_color: Color = COL_GOLD_MATTE
var _actions: Array[Dictionary] = []
var _paused_by_self: bool = false
var _ui_built: bool = false
var _tf: GDScript = null
var _npc_data_cache: Dictionary = {}
var _npc_ref: Object = null
var _actor_ref: Node = null

# UI References
var _scrim: ColorRect = null
var _main_card: PanelContainer = null
var _badge_panel: PanelContainer = null
var _badge_lbl: Label = null
var _name_lbl: Label = null
var _role_lbl: Label = null
var _dialogue_panel: PanelContainer = null
var _dialogue_lbl: Label = null
var _status_lbl: Label = null
var _action_list: VBoxContainer = null
var _action_buttons: Array[Button] = []
var _hint_lbl: Label = null


func _init() -> void:
	name = "StoryAllyModal"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 28
	visible = false


func _enter_tree() -> void:
	if not is_node_ready() and not _ui_built:
		return
	_sync_viewport_layout()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.connect(_sync_viewport_layout)


func _ready() -> void:
	_ensure_input_actions()
	if not is_in_group(BLOCKING_MODAL_GROUP):
		add_to_group(BLOCKING_MODAL_GROUP)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sync_viewport_layout()

	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.connect(_sync_viewport_layout)

	if not _ui_built:
		_build_ui()


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.disconnect(_sync_viewport_layout)

	var was_open: bool = visible or _paused_by_self
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_npc_ref = null
	_actor_ref = null
	if was_open:
		_restore_pause_and_mouse_on_close(true)


func _input(event: InputEvent) -> void:
	if not visible or event == null or not is_inside_tree():
		return
	if not _is_topmost_visible_modal():
		return
	if not event.is_pressed() or event.is_echo():
		return

	var is_esc: bool = (
		(InputMap.has_action(&"pause_menu") and event.is_action_pressed(&"pause_menu"))
		or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE)
	)
	if is_esc:
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
		_consume_input()
		return

	if event is InputEventKey:
		var kc: int = (event as InputEventKey).physical_keycode
		# Consume [1]-[4] strictly so weapon switching never fires behind the modal!
		if kc == KEY_1 or kc == KEY_KP_1:
			trigger_action(0)
			_consume_input()
			return
		if kc == KEY_2 or kc == KEY_KP_2:
			trigger_action(1)
			_consume_input()
			return
		if kc == KEY_3 or kc == KEY_KP_3:
			trigger_action(2)
			_consume_input()
			return
		if kc == KEY_4 or kc == KEY_KP_4:
			trigger_action(3)
			_consume_input()
			return
		if kc in [KEY_F, KEY_Q, KEY_R, KEY_G, KEY_X, KEY_H]:
			_consume_input()


# ==============================================================================
# Public API
# ==============================================================================

func open_for_ally(npc_data: Dictionary) -> void:
	if not _ui_built:
		_build_ui()
	if is_inside_tree() and not is_in_group(BLOCKING_MODAL_GROUP):
		add_to_group(BLOCKING_MODAL_GROUP)

	_npc_data_cache = npc_data.duplicate(false)
	var raw_npc: Variant = npc_data.get("npc_ref", null)
	_npc_ref = raw_npc as Object if (is_instance_valid(raw_npc) and raw_npc is Object) else null
	var raw_actor: Variant = npc_data.get("actor", null)
	_actor_ref = raw_actor as Node if (is_instance_valid(raw_actor) and raw_actor is Node) else null
	_ally_id = StringName(str(npc_data.get("ally_id", npc_data.get("npc_id", &"elena_vance"))))
	var defaults: Dictionary = _default_profile_for_ally(_ally_id)

	_display_name = _sanitize_editorial_text(str(npc_data.get("display_name", defaults["display_name"])))
	_role_tag = _sanitize_editorial_text(str(npc_data.get("role_tag", npc_data.get("subtitle", npc_data.get("location", defaults["role_tag"])))))
	var raw_badge: String = str(npc_data.get("badge_tag", npc_data.get("map_tag", defaults["badge_tag"]))).strip_edges()
	raw_badge = raw_badge.replace("[", "").replace("]", "").strip_edges()
	_badge_tag = raw_badge if not raw_badge.is_empty() else "A"
	_dialogue_text = _sanitize_editorial_text(str(npc_data.get("dialogue", npc_data.get("dialogue_line", npc_data.get("line_text", defaults["dialogue"])))))

	var acc_var: Variant = npc_data.get("accent_color", defaults["accent_color"])
	var raw_accent: Color = (acc_var as Color) if (acc_var is Color) else (defaults["accent_color"] as Color)
	_accent_color = _harmonize_editorial_accent(raw_accent)

	_actions.clear()
	var raw_actions: Variant = npc_data.get("actions", null)
	if raw_actions is Array and not (raw_actions as Array).is_empty():
		for item: Variant in (raw_actions as Array):
			if item is Dictionary and _actions.size() < MAX_ACTIONS:
				_actions.append((item as Dictionary).duplicate(false))
	else:
		var def_acts: Array = defaults["actions"] as Array
		for item: Variant in def_acts:
			if item is Dictionary and _actions.size() < MAX_ACTIONS:
				_actions.append((item as Dictionary).duplicate(false))

	_close_hud_full_map()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _scrim != null:
		_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_sync_viewport_layout()

	var pause_tree: bool = bool(npc_data.get("pause_tree", true))
	if pause_tree and is_inside_tree() and get_tree() != null:
		if not get_tree().paused:
			get_tree().paused = true
			_paused_by_self = true
	if not _is_headless():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_refresh_ui()
	_set_status("Select an option with [1]–[%d] or click, or press [ESC] to step back." % maxi(1, _actions.size()), COL_SLATE_MUTED)
	_play_sfx(&"sfx_ui_click", -5.5, 1.06)
	modal_opened.emit(_ally_id)


func open_modal(npc_data: Dictionary = {}) -> void:
	open_for_ally(npc_data)


func close_modal() -> void:
	var was_open: bool = visible or _paused_by_self
	var closed_id: StringName = _ally_id
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _scrim != null:
		_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_npc_ref = null
	_actor_ref = null
	_restore_pause_and_mouse_on_close(false)
	if was_open:
		modal_closed.emit(closed_id)


func is_open() -> bool:
	return visible


func trigger_action(index: int) -> bool:
	if not visible or index < 0 or index >= _actions.size():
		return false
	var act: Dictionary = _actions[index]
	if bool(act.get("disabled", false)):
		_play_sfx(&"hack_error", -6.0, 0.96)
		_set_status(str(act.get("disabled_reason", "Service currently on cooldown.")), COL_CRIMSON)
		return false

	var act_id: StringName = StringName(str(act.get("id", "action_%d" % index)))
	var is_transition: bool = _is_transition_action(act_id, act)
	var cb_var: Variant = act.get("callback", null)

	if act.has("callback") and cb_var is Callable:
		var cb: Callable = cb_var as Callable
		if not cb.is_valid():
			_play_sfx(&"hack_error", -6.0, 0.92)
			_set_status("ALLY UNAVAILABLE  ·  Connection lost", COL_CRIMSON)
			return false
		action_selected.emit(_ally_id, act_id)
		if is_transition:
			_play_sfx(&"sfx_ui_click", -4.5, 1.08)
			close_modal()
			cb.call()
		else:
			var res: Variant = cb.call()
			if res is String and not (res as String).is_empty():
				_set_status(res as String, COL_SAGE_OK)
			elif res is Dictionary:
				var rd: Dictionary = res as Dictionary
				var msg: String = str(rd.get("message", rd.get("status", "")))
				if not msg.is_empty():
					_set_status(msg, COL_SAGE_OK if bool(rd.get("ok", true)) else COL_CRIMSON)
				var dlg: String = str(rd.get("dialogue", ""))
				if not dlg.is_empty() and _dialogue_lbl != null:
					_dialogue_text = _sanitize_editorial_text(dlg)
					_dialogue_lbl.text = "\"%s\"" % _dialogue_text
			else:
				_set_status("%s complete." % str(act.get("label", "Action")), COL_SAGE_OK)
			if bool(act.get("close_on_select", false)):
				close_modal()
			elif visible:
				_refresh_actions_from_npc()
		return true

	action_selected.emit(_ally_id, act_id)
	# Built-in fallback action routing when no explicit callback Callable is attached
	return _dispatch_builtin_action(act_id, act)


func get_state_snapshot() -> Dictionary:
	var labels: Array[String] = []
	for a: Dictionary in _actions:
		labels.append(str(a.get("label", "")))
	return {
		"is_open": visible,
		"ally_id": _ally_id,
		"display_name": _display_name,
		"role_tag": _role_tag,
		"dialogue": _dialogue_text,
		"action_count": _actions.size(),
		"action_labels": labels,
		"paused_by_self": _paused_by_self,
	}


# ==============================================================================
# Built-In Action Dispatch & Default Ally Profiles
# ==============================================================================

func _is_transition_action(act_id: StringName, act: Dictionary) -> bool:
	if act.has("close_before_callback"):
		return bool(act["close_before_callback"])
	if act.has("close_on_select"):
		return bool(act["close_on_select"])
	var s: String = String(act_id).to_lower()
	return (
		s.begins_with("launch_")
		or s.begins_with("open_")
		or s.begins_with("play_")
		or s.begins_with("minigame_")
		or s.contains("boilerkey")
		or s.contains("circuit")
		or s.contains("trivia")
		or s.contains("gallery")
		or s.contains("garage")
		or s == "close"
		or s == "step_back"
	)


func _dispatch_builtin_action(act_id: StringName, act: Dictionary) -> bool:
	var key: String = String(act_id).to_lower()
	if key == "close" or key == "step_back":
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
		return true

	if key == "launch_boilerkey" or key == "boilerkey_breach":
		var tier: int = clampi(int(act.get("tier", 1)), 1, 3)
		var cfg: Dictionary = {"tier": tier, "source_npc": _ally_id}
		_play_sfx(&"sfx_ui_click", -4.5, 1.08)
		close_modal()
		return _open_hud_minigame(&"boilerkey_breach", cfg)

	if key == "launch_circuit" or key == "circuit_overclock":
		var board: int = clampi(int(act.get("board", 1)), 1, 3)
		var cfg: Dictionary = {"board": board, "source_npc": _ally_id}
		_play_sfx(&"sfx_ui_click", -4.5, 1.08)
		close_modal()
		return _open_hud_minigame(&"circuit_overclock", cfg)

	if key == "launch_trivia" or key == "boilermaker_trivia":
		var cfg: Dictionary = {"source_npc": _ally_id}
		_play_sfx(&"sfx_ui_click", -4.5, 1.08)
		close_modal()
		return _open_hud_minigame(&"boilermaker_trivia", cfg)

	if key == "open_garage" or key == "garage":
		_play_sfx(&"sfx_ui_click", -4.5, 1.06)
		close_modal()
		var hud: Node = _find_hud_controller()
		if hud != null and hud.has_method(&"get_menus_overlay"):
			var menus: Variant = hud.call(&"get_menus_overlay")
			if is_instance_valid(menus) and menus is Node and (menus as Node).has_method(&"open_garage"):
				(menus as Node).call(&"open_garage", &"")
				return true
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"garage_opened"):
			bus.emit_signal(&"garage_opened", &"")
			return true
		return false

	if key == "launch_gallery" or key == "target_gallery":
		_play_sfx(&"sfx_ui_click", -4.5, 1.08)
		close_modal()
		if is_inside_tree() and get_tree() != null:
			var galleries: Array[Node] = get_tree().get_nodes_in_group(&"target_gallery_minigame")
			if not galleries.is_empty():
				var gal: Node = galleries[0]
				if gal != null and is_instance_valid(gal) and gal.has_method(&"start_session"):
					var actor: Node = null
					var players: Array[Node] = get_tree().get_nodes_in_group(&"player")
					if not players.is_empty():
						actor = players[0]
					gal.call(&"start_session", actor, true, 30.0)
					return true
		return false

	if key == "resync" or key == "safehouse_resync":
		var gs: Node = _game_state()
		if gs != null:
			var max_ram: float = float(gs.get("max_cyber_ram")) if gs.get("max_cyber_ram") != null else 8.0
			if not is_finite(max_ram) or max_ram <= 0.0:
				max_ram = 8.0
			var max_arm: float = float(gs.get("max_armor")) if gs.get("max_armor") != null else 100.0
			if not is_finite(max_arm) or max_arm <= 0.0:
				max_arm = 100.0
			if gs.has_method(&"restore_cyber_ram"):
				gs.call(&"restore_cyber_ram", max_ram)
			elif gs.has_method(&"set_cyber_ram"):
				gs.call(&"set_cyber_ram", max_ram)
			if gs.has_method(&"heal_player"):
				gs.call(&"heal_player", 0.0, max_arm)
			elif gs.has_method(&"set_health"):
				var cur_hp: float = float(gs.get("hp")) if gs.get("hp") != null else 100.0
				if not is_finite(cur_hp) or cur_hp < 0.0:
					cur_hp = 0.0
				gs.call(&"set_health", cur_hp, max_arm)
		_play_sfx(&"sfx_brightspace_chime", -3.5, 1.04)
		_set_status("RE-SYNC COMPLETE  ·  Cyber-RAM and Armor restored", COL_SAGE_OK)
		return true

	if key == "tune_up" or key == "field_tune_up":
		var gs: Node = _game_state()
		var bus: Node = _event_bus()
		if gs != null:
			var weapon_specs: Dictionary = SchemasScript.get_default_weapon_specs()
			var target_wids: Array[StringName] = []
			if "unlocked_weapons" in gs and gs.get("unlocked_weapons") is Array:
				for wid_var: Variant in (gs.get("unlocked_weapons") as Array):
					var wid: StringName = wid_var as StringName if (wid_var is StringName) else StringName(str(wid_var))
					if weapon_specs.has(wid) and not target_wids.has(wid):
						target_wids.append(wid)
			var ammo_dict: Variant = gs.get("weapon_ammo")
			if ammo_dict is Dictionary:
				for wid_var: Variant in (ammo_dict as Dictionary).keys():
					var wid: StringName = wid_var as StringName if (wid_var is StringName) else StringName(str(wid_var))
					if weapon_specs.has(wid) and not target_wids.has(wid):
						target_wids.append(wid)
			if target_wids.is_empty():
				target_wids.append(SchemasScript.WEAPON_COIL_NAILER)

			var active_wid: StringName = SchemasScript.WEAPON_COIL_NAILER
			if "active_weapon_id" in gs and gs.get("active_weapon_id") is StringName:
				active_wid = gs.get("active_weapon_id") as StringName

			for wid: StringName in target_wids:
				var spec: SchemasScript.WeaponSpec = weapon_specs.get(wid, null) as SchemasScript.WeaponSpec
				if spec == null:
					continue
				if gs.has_method(&"set_weapon_ammo"):
					gs.call(&"set_weapon_ammo", wid, spec.mag_size, spec.max_reserve)
				elif ammo_dict is Dictionary:
					(ammo_dict as Dictionary)[wid] = {
						"mag": spec.mag_size,
						"reserve": spec.max_reserve,
					}
				if wid == active_wid and bus != null and bus.has_signal(&"weapon_switched"):
					bus.emit_signal(&"weapon_switched", wid, spec.mag_size, spec.max_reserve)

			if "grenade_count" in gs and "max_grenade_count" in gs:
				var max_g: int = maxi(1, int(gs.get("max_grenade_count")))
				gs.set("grenade_count", clampi(max_g, 0, max_g))
		_play_sfx(&"sfx_brightspace_chime", -3.5, 1.02)
		_set_status("FIELD TUNE-UP COMPLETE  ·  Ammo reserve and EMP charges replenished", COL_SAGE_OK)
		return true

	# Default intel / dialogue action
	var line: String = str(act.get("dialogue_line", _dialogue_text))
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"aurelius_broadcast") and not line.is_empty():
		bus.emit_signal(&"aurelius_broadcast", _display_name.to_upper(), line, 2, 6.5)
	_play_sfx(&"sfx_ui_click", -4.5, 1.02)
	_set_status("INTEL LOGGED  ·  Channel updated", _accent_color)
	return true


func _default_profile_for_ally(aid: StringName) -> Dictionary:
	if aid == &"torque_kowski":
		return {
			"display_name": "MARCUS \"TORQUE\" KOWSKI",
			"role_tag": "MOTOR POOL LEAD  ·  REAMER CLUB",
			"badge_tag": "T",
			"accent_color": COL_GOLD_MATTE,
			"dialogue": "Sparky! Good timing — wrenches are hot and the BIDC range is clear. Need a tune-up or want to ring some steel?",
			"actions": [
				{"id": &"intel", "label": "Motor Pool Intel & Banter"},
				{"id": &"tune_up", "label": "Field Tune-Up (Repair Ride + Refill Ammo & EMP)"},
				{"id": &"open_garage", "label": "Open BIDC Upgrades & Vehicle Bay"},
				{"id": &"launch_gallery", "label": "Launch Minigame: Railgun Target Gallery"},
			],
		}
	if aid == &"sable_dj":
		return {
			"display_name": "SABLE  ·  GHOST OF WALC",
			"role_tag": "99.9 FM RADIO FREE CHAUNCEY  ·  FIXER",
			"badge_tag": "S",
			"accent_color": COL_GOLD_MATTE,
			"dialogue": "Zero-Day! Live from the pirate spire — ready to crush 99.9 FM Trivia or crack a fresh BoilerKey matrix?",
			"actions": [
				{"id": &"intel", "label": "99.9 FM Intel & Resistance Dispatch"},
				{"id": &"launch_trivia", "label": "Launch Minigame: 99.9 FM Boilermaker Trivia"},
				{"id": &"launch_boilerkey", "label": "Launch Minigame: BoilerKey 2FA Breach", "tier": 2},
			],
		}
	return {
		"display_name": "DR. ELENA VANCE",
		"role_tag": "CS ALIGNMENT LAB  ·  JUNCTION 4B",
		"badge_tag": "V",
		"accent_color": COL_GOLD_MATTE,
		"dialogue": "Maya — keep your signal clean down here. I can resync your Cyberdeck capacitors or run a BoilerKey breach drill.",
		"actions": [
			{"id": &"intel", "label": "Mission Intel & Tactical Briefing"},
			{"id": &"resync", "label": "Tunnel Re-Sync (Restore Cyber-RAM & Armor)"},
			{"id": &"launch_boilerkey", "label": "Launch Minigame: BoilerKey 2FA Breach", "tier": 1},
		],
	}


# ==============================================================================
# UI Construction & Visual Refresh (Control x GTA VI Editorial Contact Dossier)
# ==============================================================================

func _build_ui() -> void:
	_ui_built = true

	_scrim = ColorRect.new()
	_scrim.name = "ModalScrim"
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.color = COL_SCRIM
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)

	var center := CenterContainer.new()
	center.name = "CenterFrame"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_main_card = PanelContainer.new()
	_main_card.name = "AllyCard"
	_main_card.custom_minimum_size = Vector2(640.0, 420.0)
	_main_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_glass_panel(_main_card, _accent_color, {
		"bg_top": COL_MATTE_PRIMARY,
		"bg_bot": COL_MATTE_DEEP,
		"border_color": COL_HAIRLINE_SUBTLE,
		"border_thickness": 1.0,
		"corner_radius": 2.0,
		"left_accent_width": 2.0,
		"pad_left": 24.0,
		"pad_right": 24.0,
		"pad_top": 20.0,
		"pad_bottom": 20.0,
	})
	center.add_child(_main_card)

	var body := VBoxContainer.new()
	body.name = "CardBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	_main_card.add_child(body)

	# Header Row
	var hrow := HBoxContainer.new()
	hrow.name = "HeaderRow"
	hrow.add_theme_constant_override("separation", 14)
	body.add_child(hrow)

	_badge_panel = PanelContainer.new()
	_badge_panel.name = "BadgePanel"
	_badge_panel.custom_minimum_size = Vector2(42.0, 42.0)
	_badge_panel.add_theme_stylebox_override(&"panel", _make_editorial_box(COL_MATTE_ELEVATED, COL_HAIRLINE_SUBTLE, Color(0, 0, 0, 0), 0, 2, 4.0, 4.0))
	hrow.add_child(_badge_panel)

	_badge_lbl = Label.new()
	_badge_lbl.name = "BadgeLbl"
	_badge_lbl.text = "V"
	_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(_badge_lbl, &"mono_bold", 16, _accent_color, false)
	_badge_panel.add_child(_badge_lbl)

	var id_col := VBoxContainer.new()
	id_col.name = "IdentityCol"
	id_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_col.add_theme_constant_override("separation", 2)
	hrow.add_child(id_col)

	_name_lbl = Label.new()
	_name_lbl.name = "AllyNameLbl"
	_name_lbl.text = "DR. ELENA VANCE"
	_style_label(_name_lbl, &"display_bold", 22, COL_OFF_WHITE, false)
	id_col.add_child(_name_lbl)

	_role_lbl = Label.new()
	_role_lbl.name = "AllyRoleLbl"
	_role_lbl.text = "RESISTANCE CONTACT"
	_style_label(_role_lbl, &"micro", 11, COL_SLATE_MUTED, false)
	id_col.add_child(_role_lbl)

	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "ESC"
	close_btn.custom_minimum_size = Vector2(56.0, 34.0)
	_style_button(close_btn, COL_CRIMSON, false, false, 12)
	close_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
	)
	hrow.add_child(close_btn)

	# 1px Subtle Hairline Divider
	body.add_child(_make_hairline_divider("HeaderDivider"))

	# Dialogue Well (2px matte gold left quote rule)
	_dialogue_panel = PanelContainer.new()
	_dialogue_panel.name = "DialoguePanel"
	_dialogue_panel.add_theme_stylebox_override(&"panel", _make_editorial_box(COL_MATTE_DEEP, COL_HAIRLINE_SUBTLE, _accent_color, 2, 2, 16.0, 14.0))
	body.add_child(_dialogue_panel)

	_dialogue_lbl = Label.new()
	_dialogue_lbl.name = "DialogueLbl"
	_dialogue_lbl.text = ""
	_dialogue_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_lbl.custom_minimum_size = Vector2(0.0, 56.0)
	_style_label(_dialogue_lbl, &"body_regular", 15, COL_OFF_WHITE, false)
	_dialogue_panel.add_child(_dialogue_lbl)

	# Action Choices List
	_action_list = VBoxContainer.new()
	_action_list.name = "ActionList"
	_action_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_action_list.add_theme_constant_override("separation", 8)
	body.add_child(_action_list)

	_action_buttons.clear()
	for i: int in range(MAX_ACTIONS):
		var abtn := Button.new()
		abtn.name = "ActionBtn_%d" % i
		abtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		abtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		abtn.clip_text = false
		abtn.custom_minimum_size = Vector2(0.0, 44.0)
		abtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		abtn.focus_mode = Control.FOCUS_NONE
		abtn.visible = false
		abtn.pressed.connect(_on_action_btn_pressed.bind(i))
		_action_list.add_child(abtn)
		_action_buttons.append(abtn)

	# Status Feedback Line
	_status_lbl = Label.new()
	_status_lbl.name = "StatusLbl"
	_status_lbl.text = ""
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_status_lbl, &"mono_regular", 12, COL_SLATE_MUTED, false)
	body.add_child(_status_lbl)

	# Footer Row
	var frow := HBoxContainer.new()
	frow.name = "FooterRow"
	frow.add_theme_constant_override("separation", 10)
	body.add_child(frow)

	_hint_lbl = Label.new()
	_hint_lbl.name = "HintLbl"
	_hint_lbl.text = "HOTKEYS: [1]–[4] SELECT  ·  [ESC] STEP BACK"
	_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(_hint_lbl, &"micro", 10, COL_SLATE_MUTED, false)
	frow.add_child(_hint_lbl)

	var back_btn := Button.new()
	back_btn.name = "StepBackBtn"
	back_btn.text = "STEP BACK  [ESC]"
	back_btn.custom_minimum_size = Vector2(160.0, 36.0)
	_style_button(back_btn, COL_GOLD_MATTE, false, false, 13)
	back_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
	)
	frow.add_child(back_btn)


func _refresh_ui() -> void:
	if not _ui_built:
		return
	_update_glass_accent(_main_card, _accent_color, 0.50, 0.0)
	if _badge_panel != null:
		_badge_panel.add_theme_stylebox_override(&"panel", _make_editorial_box(COL_MATTE_ELEVATED, COL_HAIRLINE_SUBTLE, Color(0, 0, 0, 0), 0, 2, 4.0, 4.0))
	if _badge_lbl != null:
		_badge_lbl.text = _badge_tag
		_style_label(_badge_lbl, &"mono_bold", 16, _accent_color, false)
	if _name_lbl != null:
		_name_lbl.text = _display_name.to_upper()
		_style_label(_name_lbl, &"display_bold", 22, COL_OFF_WHITE, false)
	if _role_lbl != null:
		_role_lbl.text = _role_tag.to_upper()
		_style_label(_role_lbl, &"micro", 11, COL_SLATE_MUTED, false)
	if _dialogue_panel != null:
		_dialogue_panel.add_theme_stylebox_override(&"panel", _make_editorial_box(COL_MATTE_DEEP, COL_HAIRLINE_SUBTLE, _accent_color, 2, 2, 16.0, 14.0))
	if _dialogue_lbl != null:
		_dialogue_lbl.text = "\"%s\"" % _dialogue_text

	_refresh_action_buttons()


func _refresh_action_buttons() -> void:
	for i: int in range(_action_buttons.size()):
		var btn: Button = _action_buttons[i]
		if i < _actions.size():
			var act: Dictionary = _actions[i]
			# Preserve exact case on action labels (never .to_upper(), keeping "Ready in" intact for T5_11).
			var raw_lbl: String = _sanitize_editorial_text(str(act.get("label", "Option %d" % (i + 1))))
			var prefix: String = "[%d]" % (i + 1)
			btn.text = raw_lbl if raw_lbl.begins_with(prefix) else ("  %s  %s" % [prefix, raw_lbl])
			var is_dis: bool = bool(act.get("disabled", false))
			var raw_acc: Color = (act.get("accent", _accent_color) as Color) if (act.get("accent", null) is Color) else _accent_color
			var btn_acc: Color = _harmonize_editorial_accent(raw_acc)
			btn.disabled = is_dis
			btn.visible = true
			_style_button(btn, btn_acc, false, is_dis, 14)
		else:
			btn.visible = false
	if _hint_lbl != null:
		var count: int = clampi(_actions.size(), 1, _action_buttons.size())
		_hint_lbl.text = (
			"HOTKEYS: [1] SELECT  ·  [ESC] STEP BACK"
			if count <= 1
			else ("HOTKEYS: [1]–[%d] SELECT  ·  [ESC] STEP BACK" % count)
		)


func _refresh_actions_from_npc() -> void:
	if _npc_ref == null or not is_instance_valid(_npc_ref) or not _npc_ref.has_method(&"build_modal_data"):
		return
	var safe_actor: Node = _actor_ref if (_actor_ref != null and is_instance_valid(_actor_ref)) else null
	var refreshed_var: Variant = _npc_ref.call(&"build_modal_data", safe_actor)
	if not (refreshed_var is Dictionary):
		return
	var refreshed: Dictionary = refreshed_var as Dictionary
	var raw_actions: Variant = refreshed.get("actions", null)
	if not (raw_actions is Array) or (raw_actions as Array).is_empty():
		return
	_actions.clear()
	for item: Variant in (raw_actions as Array):
		if item is Dictionary and _actions.size() < MAX_ACTIONS:
			_actions.append((item as Dictionary).duplicate(false))
	_refresh_action_buttons()


func _set_status(msg: String, col: Color) -> void:
	if _status_lbl != null:
		_status_lbl.text = _sanitize_editorial_text(msg)
		_style_label(_status_lbl, &"mono_regular", 12, col, false)


func _on_action_btn_pressed(idx: int) -> void:
	trigger_action(idx)


# ==============================================================================
# Layout, Pause Hygiene & Styling Helpers
# ==============================================================================

func _sync_viewport_layout() -> void:
	if not is_inside_tree():
		return
	var p: Node = get_parent()
	var vp_rect: Rect2 = get_viewport_rect()
	if p == null or not (p is Control):
		if vp_rect.size.x > 0.0 and vp_rect.size.y > 0.0:
			set_anchors_preset(Control.PRESET_TOP_LEFT)
			position = Vector2.ZERO
			size = vp_rect.size
	if _main_card != null and vp_rect.size.x > 0.0 and vp_rect.size.y > 0.0:
		var w: float = clampf(vp_rect.size.x * 0.40, 560.0, 700.0)
		var h: float = clampf(vp_rect.size.y * 0.44, 380.0, 480.0)
		_main_card.custom_minimum_size = Vector2(w, h)


func assume_pause_ownership() -> void:
	_paused_by_self = true


func _find_other_visible_pause_owner() -> Node:
	if not is_inside_tree() or get_tree() == null:
		return null
	for node: Node in get_tree().get_nodes_in_group(BLOCKING_MODAL_GROUP):
		if node == self or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if is_ancestor_of(node):
			continue
		if not node.has_method(&"assume_pause_ownership"):
			continue
		if node is CanvasItem and (node as CanvasItem).visible:
			return node
	return null


func _restore_pause_and_mouse_on_close(exiting: bool) -> void:
	if _paused_by_self:
		_paused_by_self = false
		var next_owner: Node = _find_other_visible_pause_owner()
		if next_owner != null:
			next_owner.call(&"assume_pause_ownership")
		elif is_inside_tree() and get_tree() != null:
			get_tree().paused = false

	var has_sibling: bool = _has_other_visible_blocking_modal()
	if not has_sibling:
		if not exiting and not _is_headless() and not _is_title_screen_active():
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else:
		if not exiting and not _is_headless():
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _has_other_visible_blocking_modal() -> bool:
	if not is_inside_tree() or get_tree() == null:
		return false
	for node: Node in get_tree().get_nodes_in_group(BLOCKING_MODAL_GROUP):
		if node == self or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node is CanvasItem and (node as CanvasItem).visible:
			return true
	var p: Node = get_parent()
	if p != null and is_instance_valid(p):
		for sib: Node in p.get_children():
			if sib == self or not is_instance_valid(sib) or sib.is_queued_for_deletion():
				continue
			if sib is CanvasItem and (sib as CanvasItem).visible:
				if sib.has_method(&"is_any_open") or sib.name == "MenusOverlay" or sib.name == "GraphicsMenu":
					return true
	return false


func _is_topmost_visible_modal() -> bool:
	if not is_inside_tree() or get_tree() == null:
		return visible
	for node: Node in get_tree().get_nodes_in_group(BLOCKING_MODAL_GROUP):
		if node == self or not is_instance_valid(node):
			continue
		if not (node is CanvasItem) or not (node as CanvasItem).visible:
			continue
		if (node as CanvasItem).z_index > z_index:
			return false
	return true


func _consume_input() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _close_hud_full_map() -> void:
	var hud: Node = _find_hud_controller()
	if hud != null and hud.has_method(&"is_full_map_open") and hud.has_method(&"set_full_map"):
		if bool(hud.call(&"is_full_map_open")):
			hud.call(&"set_full_map", false)


func _find_hud_controller() -> Node:
	if not is_inside_tree():
		return null
	var cur: Node = get_parent()
	while cur != null and is_instance_valid(cur):
		if cur.has_method(&"open_minigame") or cur.has_method(&"get_menus_overlay"):
			return cur
		cur = cur.get_parent()
	return null


func _open_hud_minigame(mg_id: StringName, cfg: Dictionary) -> bool:
	var hud: Node = _find_hud_controller()
	if hud != null and hud.has_method(&"open_minigame"):
		return bool(hud.call(&"open_minigame", mg_id, cfg))
	return false


func _play_sfx(patch_id: StringName, vol_db: float = -4.5, pitch: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, vol_db, pitch)


func _get_theme_factory() -> GDScript:
	if _tf == null and ResourceLoader.exists(UI_THEME_FACTORY_PATH):
		_tf = ResourceLoader.load(UI_THEME_FACTORY_PATH) as GDScript
	return _tf


func _sanitize_editorial_text(text: String) -> String:
	if text.is_empty():
		return text
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"sanitize_editorial_text"):
		return str(tf.call(&"sanitize_editorial_text", text))
	var slash_pair: String = "/" + "/"
	if not text.contains(slash_pair):
		return text
	return text.replace(" " + slash_pair + " ", "  ·  ").replace(slash_pair, "  ·  ")


func _harmonize_editorial_accent(raw: Color) -> Color:
	if raw.r >= 0.68 and raw.g <= 0.38 and raw.b <= 0.38:
		return COL_CRIMSON
	return COL_GOLD_MATTE


func _make_hairline_divider(node_name: String) -> ColorRect:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_hairline_divider"):
		var res: Variant = tf.call(&"make_hairline_divider", node_name, COL_HAIRLINE_SUBTLE, 1.0, false)
		if res is ColorRect:
			return res as ColorRect
	var rect := ColorRect.new()
	rect.name = node_name
	rect.color = COL_HAIRLINE_SUBTLE
	rect.custom_minimum_size = Vector2(0.0, 1.0)
	rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _apply_glass_panel(panel: Control, accent: Color, opts: Dictionary = {}) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"apply_glass_panel"):
		tf.call(&"apply_glass_panel", panel, accent, opts)
		return
	var pad_l: float = float(opts.get("pad_left", opts.get("pad_h", 20.0)))
	var pad_r: float = float(opts.get("pad_right", opts.get("pad_h", 20.0)))
	var pad_t: float = float(opts.get("pad_top", opts.get("pad_v", 18.0)))
	var pad_b: float = float(opts.get("pad_bottom", opts.get("pad_v", 18.0)))
	var left_w: int = int(roundf(float(opts.get("left_accent_width", 2.0))))
	var sb: StyleBoxFlat = _make_editorial_box(COL_MATTE_DEEP, COL_HAIRLINE_SUBTLE, accent if left_w > 0 else Color(0, 0, 0, 0), left_w, 2, pad_l, pad_t)
	sb.content_margin_right = pad_r
	sb.content_margin_bottom = pad_b
	panel.add_theme_stylebox_override(&"panel", sb)


func _update_glass_accent(panel: Control, accent: Color, border_alpha: float = 0.50, pulse_speed: float = 0.0) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"update_glass_accent"):
		tf.call(&"update_glass_accent", panel, accent, border_alpha, pulse_speed)


func _style_label(lbl: Control, role: StringName, font_px: int, color: Color, shadow: bool = true) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_label"):
		tf.call(&"style_label", lbl, role, font_px, color, shadow)
		return
	lbl.add_theme_font_size_override(&"font_size", maxi(font_px, 1))
	lbl.add_theme_color_override(&"font_color", color)


func _style_button(btn: Button, accent: Color, is_active: bool, is_disabled_style: bool, font_px: int = 14) -> void:
	if btn == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_button"):
		tf.call(&"style_button", btn, accent, is_active, is_disabled_style, font_px)
		return
	btn.add_theme_stylebox_override(&"normal", _make_editorial_box(COL_MATTE_ELEVATED, COL_HAIRLINE_SUBTLE, Color(0, 0, 0, 0), 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"hover", _make_editorial_box(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, accent, 2, 2, 14.0, 8.0))
	btn.add_theme_font_size_override(&"font_size", maxi(font_px, 1))
	btn.add_theme_color_override(&"font_color", COL_SLATE_MUTED if is_disabled_style else COL_OFF_WHITE)


func _make_editorial_box(
	bg: Color,
	border: Color,
	left_accent: Color = Color(0.0, 0.0, 0.0, 0.0),
	left_w: int = 0,
	radius_px: int = 2,
	pad_h: float = 12.0,
	pad_v: float = 8.0
) -> StyleBoxFlat:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_editorial_panel_stylebox"):
		var res: Variant = tf.call(&"make_editorial_panel_stylebox", bg, border, left_accent, left_w, radius_px, pad_h, pad_v)
		if res is StyleBoxFlat:
			return res as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	if left_w > 0 and left_accent.a > 0.005:
		sb.border_color = left_accent
		sb.border_width_left = maxi(left_w, 1)
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	elif border.a > 0.005:
		sb.border_color = border
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
	sb.corner_detail = 4
	sb.set_corner_radius_all(clampi(radius_px, 0, 8))
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _ensure_input_actions() -> void:
	if ResourceLoader.exists(INPUT_BOOTSTRAP_PATH):
		var scr: Resource = ResourceLoader.load(INPUT_BOOTSTRAP_PATH)
		if scr != null and scr.has_method(&"ensure_actions"):
			scr.call(&"ensure_actions")


func _is_headless() -> bool:
	return DisplayServer.get_name().to_lower() == "headless" or RenderingServer.get_rendering_device() == null


func _is_title_screen_active() -> bool:
	if not is_inside_tree() or get_tree() == null:
		return false
	var cur: Node = get_tree().current_scene
	if cur == null:
		return false
	if cur.name == "TitleScreen":
		return true
	var scr: Variant = cur.get_script()
	if scr is Script and (scr as Script).resource_path.ends_with("TitleScreen.gd"):
		return true
	return false


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")
