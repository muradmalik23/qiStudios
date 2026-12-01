class_name HUDController
extends CanvasLayer
## Complete Tactical HUD Controller for Protocol: Boilermaker — The Bell Tower Singularity.
## Drives VisorPostFX (tactical_visor_postfx.gdshader), 13 fixed-rect non-overlapping
## Boilermaker Gold & Obsidian HUD modules (1440p & 1080p), MinimapSubViewport + [M] Full Map,
## AureliusBanner, dynamic sibling mounting (AdvisorPanel, GraphicsMenu, MenusOverlay),
## and all 25 consumed EventBus gameplay signals with strict NaN/Inf sanitization.

const SchemasScript = preload("res://core/Schemas.gd")
const InputBootstrapScript = preload("res://core/InputBootstrap.gd")
const MinimapScript = preload("res://ui/MinimapSubViewport.gd")

const COLOR_OBSIDIAN := Color(0.039, 0.051, 0.078, 0.78)
const COLOR_OBSIDIAN_DARK := Color(0.025, 0.034, 0.055, 0.88)
const COLOR_OLD_GOLD := Color(0.812, 0.725, 0.569, 1.0)
const COLOR_GOLD_BRIGHT := Color(0.878, 0.706, 0.298, 1.0)
const COLOR_CYAN := Color(0.220, 0.894, 1.000, 1.0)
const COLOR_CRIMSON := Color(0.902, 0.224, 0.275, 1.0)
const COLOR_COBALT := Color(0.220, 0.659, 1.000, 1.0)
const COLOR_TEXT := Color(0.957, 0.945, 0.910, 1.0)
const COLOR_TEXT_MUTED := Color(0.62, 0.64, 0.68, 1.0)
const COLOR_SHADOW := Color(0.0, 0.0, 0.0, 0.80)

const ADVISOR_PANEL_PATH: String = "res://ui/AdvisorPanel.tscn"
const GRAPHICS_MENU_PATH: String = "res://ui/GraphicsMenu.gd"
const MENUS_OVERLAY_PATH: String = "res://ui/MenusOverlay.gd"

const MAX_DISPLAY_STAT: float = 999999999.0
const MAX_DISPLAY_SPEED_MPH: float = 9999.0
const DEFAULT_MISSION_TITLE: String = "PROTOCOL: BOILERMAKER"
const DEFAULT_OBJECTIVE_TEXT: String = "Explore Purdue West Lafayette campus."

const QUICKHACK_META: Array[Dictionary] = [
	{"id": SchemasScript.HACK_SHORT_CIRCUIT, "short": "SHORT-CKT", "cost": 2.0, "color": Color(0.220, 0.894, 1.000, 1.0)},
	{"id": SchemasScript.HACK_OPTIC_BLIND, "short": "OPTIC BLD", "cost": 2.0, "color": Color(0.878, 0.706, 0.298, 1.0)},
	{"id": SchemasScript.HACK_IFF_FRENZY, "short": "IFF FRNZY", "cost": 4.0, "color": Color(0.902, 0.224, 0.275, 1.0)},
	{"id": SchemasScript.HACK_CAN_HIJACK, "short": "CAN-HIJCK", "cost": 3.0, "color": Color(0.220, 0.659, 1.000, 1.0)},
]

const WEAPON_SLOT_LABELS: Array[Dictionary] = [
	{"id": SchemasScript.WEAPON_COIL_NAILER, "tag": "1 NAIL"},
	{"id": SchemasScript.WEAPON_CRYO_SCATTER, "tag": "2 CRYO"},
	{"id": SchemasScript.WEAPON_ZUCROW_CARBINE, "tag": "3 CARB"},
	{"id": SchemasScript.WEAPON_LORENTZ_RAILGUN, "tag": "4 RAIL"},
]

## Public full-map state property kept synchronized with MinimapSubViewport.
var is_full_map: bool:
	get:
		if _minimap != null and is_instance_valid(_minimap):
			return _minimap.is_full_map_open()
		return _full_map_fallback
	set(value):
		set_full_map(value)

var _full_map_fallback: bool = false

# Core scene references
var _visor_postfx: ColorRect = null
var _visor_mat: ShaderMaterial = null
var _hud_root: Control = null
var _minimap_slot: Panel = null
var _minimap_overlay: Control = null
var _minimap: MinimapScript = null
var _objective_panel: Panel = null
var _mission_title_lbl: Label = null
var _objective_lbl: Label = null
var _status_strip_lbl: Label = null
var _heat_panel: Panel = null
var _star_labels: Array[Label] = []
var _heat_tier_lbl: Label = null
var _banner: Control = null
var _boss_panel: Panel = null
var _boss_name_lbl: Label = null
var _boss_phase_lbl: Label = null
var _boss_shield_bar: ProgressBar = null
var _boss_hp_bar: ProgressBar = null
var _boss_hp_val_lbl: Label = null
var _advisor_slot: Control = null
var _vitals_panel: Panel = null
var _hp_bar: ProgressBar = null
var _hp_val_lbl: Label = null
var _armor_bar: ProgressBar = null
var _armor_val_lbl: Label = null
var _ram_header_lbl: Label = null
var _visor_badge_lbl: Label = null
var _ram_segments_row: HBoxContainer = null
var _ram_cells: Array[ColorRect] = []
var _quickhack_bar: HBoxContainer = null
var _quickhack_slots: Array[Dictionary] = []
var _grit_lbl: Label = null
var _logs_lbl: Label = null
var _provost_lbl: Label = null
var _speedo_panel: Panel = null
var _veh_name_lbl: Label = null
var _cam_badge_lbl: Label = null
var _speed_val_lbl: Label = null
var _gear_badge_lbl: Label = null
var _rpm_bar: ProgressBar = null
var _hull_bar: ProgressBar = null
var _weapon_panel: Panel = null
var _weapon_name_lbl: Label = null
var _ammo_mag_lbl: Label = null
var _ammo_res_lbl: Label = null
var _weapon_slots_row: HBoxContainer = null
var _weapon_slot_badges: Array[Dictionary] = []
var _grenade_lbl: Label = null
var _witt_hint_panel: Panel = null
var _witt_hint_lbl: Label = null
var _lock_panel: Panel = null
var _lock_warn_lbl: Label = null
var _lock_pct_lbl: Label = null
var _lock_bar: ProgressBar = null
var _crosshair: Control = null
var _prompt_panel: Panel = null
var _prompt_key_lbl: Label = null
var _prompt_action_lbl: Label = null
var _overlay_slot: Control = null

# Dynamically mounted optional sibling overlays
var _advisor_panel: Node = null
var _graphics_menu: Node = null
var _menus_overlay: Node = null

# Cached specs
var _weapon_specs: Dictionary = {}
var _vehicle_specs: Dictionary = {}

# Runtime HUD state
var _current_ram: float = 8.0
var _max_ram: float = 8.0
var _active_hack_id: StringName = SchemasScript.HACK_SHORT_CIRCUIT
var _active_weapon_id: StringName = SchemasScript.WEAPON_COIL_NAILER
var _heat_stars: int = 0
var _in_vehicle: bool = false
var _hack_mode_active: bool = false
var _panopticon_tracking: bool = false
var _panopticon_lock: float = 0.0

# VisorPostFX cooperative dirty-flagged animation state (yields to external shader writers)
var _hack_blend: float = 0.0
var _hack_target: float = 0.0
var _hack_animating: bool = false
var _last_written_hack: float = 0.0

var _damage_trauma: float = 0.0
var _damage_animating: bool = false
var _last_written_trauma: float = 0.0

var _emp_progress: float = 0.0
var _emp_uv: Vector2 = Vector2(0.5, 0.5)
var _emp_animating: bool = false
var _last_written_emp: float = 0.0

# Crosshair & visual micro-animation state
var _pulse_time: float = 0.0
var _crosshair_bloom: float = 0.0
var _kill_confirm_timer: float = 0.0
var _hack_flash_timer: float = 0.0
var _status_toast_text: String = ""
var _status_toast_timer: float = 0.0

# Dirty-checked GameState scalar cache (for mutations without dedicated signals)
var _cached_grenade_id: StringName = &""
var _cached_grenade_count: int = -1
var _cached_in_tunnels: bool = false
var _cached_in_cryo: bool = false
var _cached_logs_count: int = -1
var _cached_provost_unlocked: bool = false
var _cached_unlocked_weapons_count: int = -1
var _cached_unlocked_hacks_count: int = -1
var _cached_mission_id: StringName = &""
var _cached_objective_index: int = -1


func _ready() -> void:
	layer = 10
	InputBootstrapScript.ensure_actions()
	_weapon_specs = SchemasScript.get_default_weapon_specs()
	_vehicle_specs = SchemasScript.get_default_vehicle_specs()

	_cache_scene_nodes()
	_apply_tactical_theme()
	_build_quickhack_slots()
	_build_weapon_slot_badges()
	_rebuild_ram_segments(8)

	if _crosshair != null:
		var cb_ch := Callable(self, &"_draw_crosshair")
		if not _crosshair.draw.is_connected(cb_ch):
			_crosshair.draw.connect(cb_ch)
		_crosshair.queue_redraw()

	if _minimap != null:
		_minimap.bind_overlay_controls(_minimap_overlay, _overlay_slot)

	_connect_event_bus()
	_hydrate_from_gamestate()
	mount_optional_overlays()
	_sync_visor_postfx_visibility()


func _exit_tree() -> void:
	_disconnect_event_bus()
	_disconnect_optional_overlay_signals()
	if _crosshair != null and is_instance_valid(_crosshair):
		var cb_ch := Callable(self, &"_draw_crosshair")
		if _crosshair.draw.is_connected(cb_ch):
			_crosshair.draw.disconnect(cb_ch)


func _input(event: InputEvent) -> void:
	if event == null:
		return
	if is_full_map_open() and not _is_blocking_modal_open():
		if event.is_action_pressed(&"pause_menu") or event.is_action_pressed(&"map_toggle"):
			set_full_map(false)
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()
			return
		var is_provost_press: bool = (
			event.is_action_pressed(&"provost_wheel")
			or (event is InputEventKey and event.is_pressed() and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_P)
		)
		var is_gfx_press: bool = (
			event.is_action_pressed(&"graphics_menu")
			or (event is InputEventKey and event.is_pressed() and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_F2)
		)
		if is_provost_press or is_gfx_press:
			# Close Full Map without consuming the event so the requested modal opens cleanly.
			set_full_map(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"map_toggle"):
		if not _is_blocking_modal_open():
			toggle_full_map()
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()
		return

	if event.is_action_pressed(&"advisor_consult"):
		# Only act as fallback when no PlayerController is active in the scene tree.
		if is_inside_tree() and get_tree().get_nodes_in_group(&"player").is_empty():
			var adv: Node = get_node_or_null("/root/ProfessorWittAdvisor")
			if adv != null and adv.has_method(&"consult_advisor"):
				adv.call(&"consult_advisor")
				var vp: Viewport = get_viewport()
				if vp != null:
					vp.set_input_as_handled()


func _process(delta: float) -> void:
	var raw_dt: float = delta if is_finite(delta) and delta > 0.0 else (1.0 / 60.0)
	var vis_dt: float = clampf(raw_dt, 1.0 / 120.0, 0.1)
	_pulse_time += vis_dt

	_step_visor_postfx(raw_dt, vis_dt)
	_poll_gamestate_dirty_fields()
	_step_micro_animations(vis_dt)


# ==============================================================================
# Public API
# ==============================================================================

func toggle_full_map() -> bool:
	set_full_map(not is_full_map_open())
	return is_full_map_open()


func set_full_map(open: bool) -> void:
	_full_map_fallback = open
	if _minimap != null and is_instance_valid(_minimap):
		_minimap.set_full_map(open)


func is_full_map_open() -> bool:
	if _minimap != null and is_instance_valid(_minimap):
		return _minimap.is_full_map_open()
	return _full_map_fallback


func set_waypoint(pos: Vector3, label: String = "") -> void:
	if _minimap != null and is_instance_valid(_minimap):
		_minimap.set_waypoint(pos, label)


func set_mission_waypoint(world_pos: Vector3) -> void:
	set_waypoint(world_pos)


func get_waypoint() -> Vector3:
	if _minimap != null and is_instance_valid(_minimap):
		return _minimap.get_waypoint()
	return Vector3.ZERO


func clear_waypoint() -> void:
	if _minimap != null and is_instance_valid(_minimap):
		_minimap.clear_waypoint()


func clear_mission_waypoint() -> void:
	clear_waypoint()


func set_tracked_target(target: Node3D) -> void:
	if _minimap != null and is_instance_valid(_minimap):
		_minimap.set_tracked_target(target)


func get_minimap() -> SubViewport:
	return _minimap


func get_banner() -> Control:
	return _banner


func get_aurelius_banner() -> Control:
	return _banner


func get_advisor_slot() -> Control:
	return _advisor_slot


func get_visor_postfx() -> ColorRect:
	return _visor_postfx


func get_visor_material() -> ShaderMaterial:
	return _visor_mat


func get_advisor_panel() -> Node:
	return _advisor_panel


func get_graphics_menu() -> Node:
	return _graphics_menu


func get_menus_overlay() -> Node:
	return _menus_overlay


func refresh_from_gamestate() -> void:
	if not is_inside_tree():
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return
	_hydrate_active_mission_from_gamestate(gs)
	_clear_stale_boss_panel_if_no_live_boss()
	_poll_gamestate_dirty_fields()


func mount_optional_overlays() -> void:
	_try_mount_advisor_panel()
	_try_mount_graphics_menu()
	_try_mount_menus_overlay()


func get_hud_zone_rects() -> Dictionary:
	var rects: Dictionary = {}
	if _hud_root == null:
		return rects
	for child: Node in _hud_root.get_children():
		if child is Control and child.name != "OverlaySlot":
			var ctrl: Control = child as Control
			rects[ctrl.name] = ctrl.get_global_rect()
	return rects


# ==============================================================================
# Dynamic Sibling Mounting (Zero Parse-Time Coupling to M4D-1 / M4D-3)
# ==============================================================================

func _try_mount_advisor_panel() -> void:
	if _advisor_slot == null or (_advisor_panel != null and is_instance_valid(_advisor_panel)):
		return
	if not ResourceLoader.exists(ADVISOR_PANEL_PATH):
		return
	var packed: Resource = ResourceLoader.load(ADVISOR_PANEL_PATH)
	if not (packed is PackedScene):
		return
	var inst: Node = (packed as PackedScene).instantiate()
	if inst == null:
		return
	_advisor_panel = inst
	if inst is Control:
		_apply_full_rect_layout(inst as Control)
	_advisor_slot.add_child(inst)
	call_deferred(&"_normalize_advisor_panel_layout")


func _normalize_advisor_panel_layout() -> void:
	if _advisor_panel == null or not is_instance_valid(_advisor_panel):
		return
	if _advisor_panel is Control:
		_apply_full_rect_layout(_advisor_panel as Control)


func _apply_full_rect_layout(ctrl: Control) -> void:
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0


func _try_mount_graphics_menu() -> void:
	if _overlay_slot == null or (_graphics_menu != null and is_instance_valid(_graphics_menu)):
		return
	if not ResourceLoader.exists(GRAPHICS_MENU_PATH):
		return
	var res: Resource = ResourceLoader.load(GRAPHICS_MENU_PATH)
	if not (res is Script):
		return
	var scr: Script = res as Script
	if not scr.can_instantiate():
		return
	var inst: Variant = scr.new()
	if not (inst is Node):
		return
	var node: Node = inst as Node
	node.name = "GraphicsMenu"
	if node is CanvasItem:
		(node as CanvasItem).visible = false
	_graphics_menu = node
	_overlay_slot.add_child(node)
	if node.has_signal(&"menu_opened"):
		var cb_gfx := Callable(self, &"_on_graphics_menu_opened")
		if not node.is_connected(&"menu_opened", cb_gfx):
			node.connect(&"menu_opened", cb_gfx)


func _try_mount_menus_overlay() -> void:
	if _overlay_slot == null or (_menus_overlay != null and is_instance_valid(_menus_overlay)):
		return
	if not ResourceLoader.exists(MENUS_OVERLAY_PATH):
		return
	var res: Resource = ResourceLoader.load(MENUS_OVERLAY_PATH)
	if not (res is Script):
		return
	var scr: Script = res as Script
	if not scr.can_instantiate():
		return
	var inst: Variant = scr.new()
	if not (inst is Node):
		return
	var node: Node = inst as Node
	node.name = "MenusOverlay"
	if node is CanvasItem:
		(node as CanvasItem).visible = false
	_menus_overlay = node
	_overlay_slot.add_child(node)
	if node.has_signal(&"menu_opened"):
		var cb_menus := Callable(self, &"_on_menus_overlay_opened")
		if not node.is_connected(&"menu_opened", cb_menus):
			node.connect(&"menu_opened", cb_menus)


func _disconnect_optional_overlay_signals() -> void:
	if _graphics_menu != null and is_instance_valid(_graphics_menu):
		var cb_gfx := Callable(self, &"_on_graphics_menu_opened")
		if _graphics_menu.has_signal(&"menu_opened") and _graphics_menu.is_connected(&"menu_opened", cb_gfx):
			_graphics_menu.disconnect(&"menu_opened", cb_gfx)
	if _menus_overlay != null and is_instance_valid(_menus_overlay):
		var cb_menus := Callable(self, &"_on_menus_overlay_opened")
		if _menus_overlay.has_signal(&"menu_opened") and _menus_overlay.is_connected(&"menu_opened", cb_menus):
			_menus_overlay.disconnect(&"menu_opened", cb_menus)


func _on_graphics_menu_opened() -> void:
	if is_full_map_open():
		set_full_map(false)


func _on_menus_overlay_opened(_tab_name: StringName = &"") -> void:
	if is_full_map_open():
		set_full_map(false)


func _is_blocking_modal_open() -> bool:
	if _menus_overlay != null and is_instance_valid(_menus_overlay):
		if _menus_overlay.has_method(&"is_any_open") and bool(_menus_overlay.call(&"is_any_open")):
			return true
	if _graphics_menu != null and is_instance_valid(_graphics_menu):
		if _graphics_menu is CanvasItem and (_graphics_menu as CanvasItem).visible:
			return true
	return false


# ==============================================================================
# EventBus Signal Connections (All 25 Signals, Cleanly Disconnected on Exit)
# ==============================================================================

func _get_signal_bindings() -> Array[Array]:
	return [
		[&"player_health_changed", &"_on_player_health_changed"],
		[&"player_damaged", &"_on_player_damaged"],
		[&"weapon_fired", &"_on_weapon_fired"],
		[&"cyber_ram_changed", &"_on_cyber_ram_changed"],
		[&"hack_mode_toggled", &"_on_hack_mode_toggled"],
		[&"hack_executed", &"_on_hack_executed"],
		[&"emp_detonated", &"_on_emp_detonated"],
		[&"vehicle_entered", &"_on_vehicle_entered"],
		[&"vehicle_exited", &"_on_vehicle_exited"],
		[&"vehicle_telemetry_updated", &"_on_vehicle_telemetry_updated"],
		[&"heat_level_changed", &"_on_heat_level_changed"],
		[&"panopticon_lock_changed", &"_on_panopticon_lock_changed"],
		[&"enemy_eliminated", &"_on_enemy_eliminated"],
		[&"mission_started", &"_on_mission_started"],
		[&"mission_objective_updated", &"_on_mission_objective_updated"],
		[&"mission_completed", &"_on_mission_completed"],
		[&"weapon_switched", &"_on_weapon_switched"],
		[&"quickhack_selected", &"_on_quickhack_selected"],
		[&"vehicle_camera_mode_changed", &"_on_vehicle_camera_mode_changed"],
		[&"grit_tokens_changed", &"_on_grit_tokens_changed"],
		[&"audio_log_collected", &"_on_audio_log_collected"],
		[&"boss_health_changed", &"_on_boss_health_changed"],
		[&"ending_triggered", &"_on_ending_triggered"],
		[&"garage_opened", &"_on_garage_opened"],
		[&"interaction_prompt_changed", &"_on_interaction_prompt_changed"],
	]


func _connect_event_bus() -> void:
	if not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null:
		return
	for pair: Array in _get_signal_bindings():
		var sig_name: StringName = pair[0] as StringName
		var method_name: StringName = pair[1] as StringName
		var cb := Callable(self, method_name)
		if bus.has_signal(sig_name) and not bus.is_connected(sig_name, cb):
			bus.connect(sig_name, cb)


func _disconnect_event_bus() -> void:
	if not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null:
		return
	for pair: Array in _get_signal_bindings():
		var sig_name: StringName = pair[0] as StringName
		var method_name: StringName = pair[1] as StringName
		var cb := Callable(self, method_name)
		if bus.has_signal(sig_name) and bus.is_connected(sig_name, cb):
			bus.disconnect(sig_name, cb)


# ==============================================================================
# Initial Hydration & Dirty-Checked GameState Sync
# ==============================================================================

func _hydrate_from_gamestate() -> void:
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs == null:
		_on_player_health_changed(100.0, 100.0, 50.0)
		_on_cyber_ram_changed(8.0, 8.0)
		_on_heat_level_changed(0, 0.0)
		_on_weapon_switched(SchemasScript.WEAPON_COIL_NAILER, 18, 108)
		_on_quickhack_selected(SchemasScript.HACK_SHORT_CIRCUIT, 2.0)
		_on_grit_tokens_changed(0, 0)
		_refresh_grenade_label(SchemasScript.GRENADE_EMP, 4)
		_refresh_audio_logs_label(0)
		_refresh_provost_badge(false)
		return

	var hp_val: float = _safe_float(float(gs.get("hp")), 100.0)
	var max_hp_val: float = _safe_float(float(gs.get("max_hp")), 100.0)
	var armor_val: float = _safe_float(float(gs.get("armor")), 50.0)
	_on_player_health_changed(hp_val, max_hp_val, armor_val)

	var ram_val: float = _safe_float(float(gs.get("cyber_ram")), 8.0)
	var max_ram_val: float = _safe_float(float(gs.get("max_cyber_ram")), 8.0)
	_on_cyber_ram_changed(ram_val, max_ram_val)

	var stars_val: int = int(gs.get("heat_stars"))
	var score_val: float = _safe_float(float(gs.get("heat_score")), 0.0)
	_on_heat_level_changed(stars_val, score_val)

	var grit_val: int = int(gs.get("grit_tokens"))
	_on_grit_tokens_changed(grit_val, 0)

	var wid_var: Variant = gs.get("active_weapon_id")
	var wid: StringName = wid_var as StringName if wid_var is StringName else SchemasScript.WEAPON_COIL_NAILER
	var mag: int = 18
	var reserve: int = 108
	if gs.has_method(&"get_weapon_ammo"):
		var ammo_var: Variant = gs.call(&"get_weapon_ammo", wid)
		if ammo_var is Dictionary:
			var ammo: Dictionary = ammo_var as Dictionary
			mag = int(ammo.get("mag", 0))
			reserve = int(ammo.get("reserve", 0))
	_on_weapon_switched(wid, mag, reserve)

	var hid_var: Variant = gs.get("active_quickhack_id")
	var hid: StringName = hid_var as StringName if hid_var is StringName else SchemasScript.HACK_SHORT_CIRCUIT
	var hcost: float = float(SchemasScript.QUICKHACK_RAM_COSTS.get(hid, 2.0))
	_on_quickhack_selected(hid, hcost)

	var in_veh: bool = bool(gs.get("is_in_vehicle"))
	var vid_var: Variant = gs.get("active_vehicle_id")
	var vid: StringName = vid_var as StringName if vid_var is StringName else &""
	if in_veh:
		_on_vehicle_entered(null, vid)
		_on_vehicle_camera_mode_changed(bool(gs.get("vehicle_third_person_camera")))
	else:
		_in_vehicle = false
		if _speedo_panel != null:
			_speedo_panel.visible = false
		if _crosshair != null:
			_crosshair.visible = true

	var hack_active: bool = bool(gs.get("is_hack_mode_active"))
	if hack_active:
		_on_hack_mode_toggled(true)

	_hydrate_active_mission_from_gamestate(gs)
	_poll_gamestate_dirty_fields()


func _read_gamestate_mission_id(gs: Node) -> StringName:
	if gs == null:
		return &""
	var mid_var: Variant = gs.get("current_mission_id")
	if mid_var is StringName:
		return mid_var as StringName
	if mid_var is String:
		return StringName((mid_var as String).strip_edges())
	return &""


func _sync_cached_mission_from_gamestate() -> void:
	if not is_inside_tree():
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return
	_cached_mission_id = _read_gamestate_mission_id(gs)
	_cached_objective_index = maxi(0, int(gs.get("current_objective_index")))


func _has_live_boss_in_tree() -> bool:
	if not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	for b: Node in tree.get_nodes_in_group(&"boss"):
		if b != null and is_instance_valid(b) and not b.is_queued_for_deletion():
			return true
	return false


func _clear_stale_boss_panel_if_no_live_boss() -> void:
	if _boss_panel == null or not _boss_panel.visible:
		return
	if _has_live_boss_in_tree():
		return
	_boss_panel.visible = false
	if _boss_hp_bar != null:
		_boss_hp_bar.min_value = 0.0
		_boss_hp_bar.max_value = 100.0
		_boss_hp_bar.value = 0.0
	if _boss_shield_bar != null:
		_boss_shield_bar.min_value = 0.0
		_boss_shield_bar.max_value = 100.0
		_boss_shield_bar.value = 0.0


func _hydrate_active_mission_from_gamestate(gs: Node) -> void:
	if gs == null:
		return
	var mid: StringName = _read_gamestate_mission_id(gs)
	var gs_step_idx: int = maxi(0, int(gs.get("current_objective_index")))
	_cached_mission_id = mid
	_cached_objective_index = gs_step_idx
	if mid == &"":
		if _mission_title_lbl != null:
			_mission_title_lbl.text = DEFAULT_MISSION_TITLE
		if _objective_lbl != null:
			_objective_lbl.text = DEFAULT_OBJECTIVE_TEXT
		clear_waypoint()
		return

	var mm: Node = get_node_or_null("/root/MissionManager") if is_inside_tree() else null
	var title: String = ""
	var obj_text: String = ""
	var wp: Vector3 = Vector3.ZERO
	var has_wp: bool = false
	var step_idx: int = gs_step_idx

	if mm != null:
		if mm.has_method(&"get_mission_spec"):
			var spec_var: Variant = mm.call(&"get_mission_spec", mid)
			if spec_var is Dictionary:
				title = str((spec_var as Dictionary).get("title", "")).strip_edges()
		if mm.has_method(&"get_active_step_index"):
			var idx_var: Variant = mm.call(&"get_active_step_index")
			if idx_var is int:
				step_idx = maxi(0, int(idx_var))
		if mm.has_method(&"get_current_step"):
			var step_var: Variant = mm.call(&"get_current_step")
			if step_var is Dictionary and not (step_var as Dictionary).is_empty():
				var step_dict: Dictionary = step_var as Dictionary
				obj_text = str(step_dict.get("prompt", step_dict.get("objective_text", ""))).strip_edges()
				var wp_raw: Variant = step_dict.get("target_pos", step_dict.get("waypoint", null))
				if wp_raw is Vector3 and (wp_raw as Vector3).is_finite():
					wp = wp_raw as Vector3
					has_wp = true
				elif wp_raw is Array and (wp_raw as Array).size() >= 3:
					var parsed_wp: Vector3 = SchemasScript.array_to_vec3(wp_raw, Vector3.ZERO)
					if parsed_wp.is_finite():
						wp = parsed_wp
						has_wp = true

	_on_mission_started(mid, title, obj_text)
	if has_wp:
		_on_mission_objective_updated(mid, step_idx, obj_text, wp)
	else:
		clear_waypoint()
		if _objective_lbl != null:
			_objective_lbl.text = obj_text if not obj_text.is_empty() else DEFAULT_OBJECTIVE_TEXT
	_cached_mission_id = mid
	_cached_objective_index = gs_step_idx


func _poll_gamestate_dirty_fields() -> void:
	if not is_inside_tree():
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return

	var cur_mid: StringName = _read_gamestate_mission_id(gs)
	var cur_obj_idx: int = maxi(0, int(gs.get("current_objective_index")))
	if cur_mid != _cached_mission_id or cur_obj_idx != _cached_objective_index:
		var mission_switched: bool = (cur_mid != _cached_mission_id)
		_hydrate_active_mission_from_gamestate(gs)
		if mission_switched or cur_mid == &"" or not _has_live_boss_in_tree():
			_clear_stale_boss_panel_if_no_live_boss()

	var gid_var: Variant = gs.get("active_grenade_id")
	var gid: StringName = gid_var as StringName if gid_var is StringName else SchemasScript.GRENADE_EMP
	var gcount: int = maxi(0, int(gs.get("grenade_count")))
	if gid != _cached_grenade_id or gcount != _cached_grenade_count:
		_cached_grenade_id = gid
		_cached_grenade_count = gcount
		_refresh_grenade_label(gid, gcount)

	var in_tunnels: bool = bool(gs.get("is_in_steam_tunnels"))
	var in_cryo: bool = bool(gs.get("is_in_cryo_fog"))
	if in_tunnels != _cached_in_tunnels or in_cryo != _cached_in_cryo:
		_cached_in_tunnels = in_tunnels
		_cached_in_cryo = in_cryo
		_refresh_status_strip()

	var logs_var: Variant = gs.get("collected_audio_logs")
	var logs_count: int = logs_var.size() if logs_var is Array else 0
	if logs_count != _cached_logs_count:
		_cached_logs_count = logs_count
		_refresh_audio_logs_label(logs_count)

	var ending_var: Variant = gs.get("ending_choice")
	var ending_id: StringName = ending_var as StringName if ending_var is StringName else &""
	var provost_flag: bool = (ending_id == SchemasScript.ENDING_B_ROOT_ACCESS)
	if not provost_flag and gs.has_method(&"get_mission_flag"):
		provost_flag = bool(gs.call(&"get_mission_flag", "provost_wheel_unlocked", false))
	if provost_flag != _cached_provost_unlocked:
		_cached_provost_unlocked = provost_flag
		_refresh_provost_badge(provost_flag)

	var uw_var: Variant = gs.get("unlocked_weapons")
	var uw_count: int = uw_var.size() if uw_var is Array else 0
	if uw_count != _cached_unlocked_weapons_count:
		_cached_unlocked_weapons_count = uw_count
		_refresh_weapon_slot_badges()

	var uh_var: Variant = gs.get("unlocked_quickhacks")
	var uh_count: int = uh_var.size() if uh_var is Array else 0
	if uh_count != _cached_unlocked_hacks_count:
		_cached_unlocked_hacks_count = uh_count
		_refresh_quickhack_slots()


# ==============================================================================
# VisorPostFX Cooperative Dirty-Flagged Animation
# ==============================================================================

func _reset_visor_uniforms() -> void:
	_hack_blend = 0.0
	_hack_target = 0.0
	_hack_animating = false
	_last_written_hack = 0.0
	_damage_trauma = 0.0
	_damage_animating = false
	_last_written_trauma = 0.0
	_emp_progress = 0.0
	_emp_uv = Vector2(0.5, 0.5)
	_emp_animating = false
	_last_written_emp = 0.0
	if _visor_mat != null:
		_visor_mat.set_shader_parameter(&"damage_trauma", 0.0)
		_visor_mat.set_shader_parameter(&"emp_progress", 0.0)
		_visor_mat.set_shader_parameter(&"emp_screen_uv", Vector2(0.5, 0.5))
		_visor_mat.set_shader_parameter(&"hack_mode_blend", 0.0)


func _step_visor_postfx(raw_dt: float, vis_dt: float) -> void:
	if _visor_mat == null:
		return

	if _hack_animating:
		var cur_hack: float = _read_shader_float(&"hack_mode_blend", _last_written_hack)
		if absf(cur_hack - _last_written_hack) > 0.002:
			# External shader parameter writer took control; yield animation.
			_hack_animating = false
		else:
			_hack_blend = move_toward(_hack_blend, _hack_target, vis_dt * 4.5)
			_last_written_hack = _hack_blend
			_visor_mat.set_shader_parameter(&"hack_mode_blend", _hack_blend)
			if is_equal_approx(_hack_blend, _hack_target):
				_hack_blend = _hack_target
				_last_written_hack = _hack_blend
				_visor_mat.set_shader_parameter(&"hack_mode_blend", _hack_blend)
				_hack_animating = false

	if _damage_animating:
		var cur_trauma: float = _read_shader_float(&"damage_trauma", _last_written_trauma)
		if absf(cur_trauma - _last_written_trauma) > 0.002:
			_damage_animating = false
		else:
			_damage_trauma = move_toward(_damage_trauma, 0.0, vis_dt * 1.65)
			_last_written_trauma = _damage_trauma
			_visor_mat.set_shader_parameter(&"damage_trauma", _damage_trauma)
			if _damage_trauma <= 0.0001:
				_damage_trauma = 0.0
				_last_written_trauma = 0.0
				_visor_mat.set_shader_parameter(&"damage_trauma", 0.0)
				_damage_animating = false

	if _emp_animating:
		var cur_emp: float = _read_shader_float(&"emp_progress", _last_written_emp)
		if absf(cur_emp - _last_written_emp) > 0.002:
			_emp_animating = false
		else:
			var emp_dt: float = clampf(raw_dt, 1.0 / 120.0, 0.05)
			_emp_progress += emp_dt / 0.85
			if _emp_progress >= 1.0:
				_emp_progress = 0.0
				_last_written_emp = 0.0
				_visor_mat.set_shader_parameter(&"emp_progress", 0.0)
				_emp_animating = false
			else:
				_last_written_emp = _emp_progress
				_visor_mat.set_shader_parameter(&"emp_progress", _emp_progress)

	_sync_visor_postfx_visibility()


func _sync_visor_postfx_visibility() -> void:
	if _visor_postfx == null or _visor_mat == null:
		return
	var live_hack: float = _read_shader_float(&"hack_mode_blend", _hack_blend)
	var live_trauma: float = _read_shader_float(&"damage_trauma", _damage_trauma)
	var live_emp: float = _read_shader_float(&"emp_progress", _emp_progress)
	var active: bool = (
		live_hack > 0.001
		or live_trauma > 0.001
		or (live_emp > 0.001 and live_emp < 1.0)
		or _hack_animating
		or _damage_animating
		or _emp_animating
	)
	if _visor_postfx.visible != active:
		_visor_postfx.visible = active


func _read_shader_float(param_name: StringName, fallback: float) -> float:
	if _visor_mat == null:
		return fallback
	var v: Variant = _visor_mat.get_shader_parameter(param_name)
	if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
		var fv: float = float(v)
		if is_finite(fv):
			return fv
	return fallback


func _project_world_to_screen_uv(world_pos: Vector3) -> Vector2:
	if not world_pos.is_finite() or not is_inside_tree():
		return Vector2(0.5, 0.5)
	var vp: Viewport = get_viewport()
	if vp == null:
		return Vector2(0.5, 0.5)
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null or not is_instance_valid(cam):
		return Vector2(0.5, 0.5)
	if cam.is_position_behind(world_pos):
		return Vector2(0.5, 0.5)
	var vp_size: Vector2 = vp.get_visible_rect().size
	if vp_size.x < 2.0 or vp_size.y < 2.0:
		return Vector2(0.5, 0.5)
	var projected: Vector2 = cam.unproject_position(world_pos)
	if not projected.is_finite():
		return Vector2(0.5, 0.5)
	return Vector2(
		clampf(projected.x / vp_size.x, 0.05, 0.95),
		clampf(projected.y / vp_size.y, 0.05, 0.95)
	)


# ==============================================================================
# Micro Animations (Heat Pulse, Crosshair Bloom, Kill-Confirm, Toast Decay)
# ==============================================================================

func _step_micro_animations(vis_dt: float) -> void:
	# 3-star to 5-star Academic Probation pulse.
	if _heat_stars >= 3 and not _star_labels.is_empty():
		var speed: float = 5.5 + float(_heat_stars - 3) * 2.5
		var p: float = 0.5 + 0.5 * sin(_pulse_time * speed)
		var pulse_col: Color = COLOR_CRIMSON.lerp(COLOR_GOLD_BRIGHT, p * 0.55)
		for i: int in range(mini(_heat_stars, _star_labels.size())):
			_star_labels[i].add_theme_color_override(&"font_color", pulse_col)
		if _heat_tier_lbl != null:
			_heat_tier_lbl.add_theme_color_override(&"font_color", pulse_col)

	# Panopticon high-lock pulse (>= 75%).
	if _lock_panel != null and _lock_panel.visible and _panopticon_lock >= 0.75:
		var lp: float = 0.5 + 0.5 * sin(_pulse_time * 12.0)
		if _lock_warn_lbl != null:
			_lock_warn_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON.lerp(COLOR_GOLD_BRIGHT, lp * 0.6))

	# Crosshair recoil recovery & kill-confirm tick fade.
	var redraw_ch: bool = false
	if _crosshair_bloom > 0.001:
		_crosshair_bloom = move_toward(_crosshair_bloom, 0.0, vis_dt * 18.0)
		redraw_ch = true
	if _kill_confirm_timer > 0.0:
		_kill_confirm_timer = maxf(0.0, _kill_confirm_timer - vis_dt)
		redraw_ch = true
	if _hack_flash_timer > 0.0:
		_hack_flash_timer = maxf(0.0, _hack_flash_timer - vis_dt)
		redraw_ch = true
	if redraw_ch and _crosshair != null:
		_crosshair.queue_redraw()

	# Transient status strip toast decay.
	if _status_toast_timer > 0.0:
		_status_toast_timer -= vis_dt
		if _status_toast_timer <= 0.0:
			_status_toast_text = ""
			_refresh_status_strip()


# ==============================================================================
# EventBus Signal Handlers (Sanitized Against NaN / Inf / Negative / Zero Denom)
# ==============================================================================

func _on_player_health_changed(current: float, maximum: float, armor: float) -> void:
	var raw_max: float = _safe_float(maximum, 100.0)
	var safe_max: float = clampf(raw_max, 1.0, MAX_DISPLAY_STAT) if raw_max > 0.0 else 100.0
	var safe_cur: float = _safe_clamped(current, 0.0, safe_max, 0.0)
	var raw_armor: float = _safe_float(armor, 0.0)
	var safe_armor_max: float = clampf(maxf(100.0, raw_armor), 100.0, MAX_DISPLAY_STAT)
	var safe_armor: float = clampf(raw_armor, 0.0, safe_armor_max)

	if _hp_bar != null:
		_hp_bar.min_value = 0.0
		_hp_bar.max_value = safe_max
		_hp_bar.value = safe_cur
		var low_hp: bool = (safe_cur / safe_max) <= 0.30
		_set_bar_fill_color(_hp_bar, COLOR_CRIMSON if low_hp else COLOR_GOLD_BRIGHT)
	if _hp_val_lbl != null:
		_hp_val_lbl.text = "%d / %d" % [int(round(safe_cur)), int(round(safe_max))]
		_hp_val_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON if (safe_cur / safe_max) <= 0.30 else COLOR_TEXT)

	if _armor_bar != null:
		_armor_bar.min_value = 0.0
		_armor_bar.max_value = safe_armor_max
		_armor_bar.value = safe_armor
	if _armor_val_lbl != null:
		_armor_val_lbl.text = "%d / %d" % [int(round(safe_armor)), int(round(safe_armor_max))]


func _on_player_damaged(amount: float, world_source: Vector3, is_emp: bool) -> void:
	if not is_finite(amount) or amount <= 0.0:
		return
	var bump: float = clampf(amount / 45.0, 0.18, 0.85)
	_damage_trauma = clampf(_damage_trauma + bump, 0.0, 1.0)
	_damage_animating = true
	_last_written_trauma = _damage_trauma
	if _visor_mat != null:
		_visor_mat.set_shader_parameter(&"damage_trauma", _damage_trauma)

	if is_emp and _visor_mat != null:
		_emp_uv = _project_world_to_screen_uv(world_source)
		_emp_progress = maxf(_emp_progress, 0.06)
		_emp_animating = true
		_last_written_emp = _emp_progress
		_visor_mat.set_shader_parameter(&"emp_screen_uv", _emp_uv)
		_visor_mat.set_shader_parameter(&"emp_progress", _emp_progress)
	_sync_visor_postfx_visibility()


func _on_weapon_fired(weapon_id: StringName, _muzzle_pos: Vector3, ammo_in_mag: int, reserve: int) -> void:
	if weapon_id != &"" and weapon_id != _active_weapon_id:
		_active_weapon_id = weapon_id
		_refresh_weapon_header()
		_refresh_weapon_slot_badges()
	_update_ammo_labels(maxi(0, ammo_in_mag), maxi(0, reserve))
	_crosshair_bloom = minf(12.0, _crosshair_bloom + 5.5)
	if _crosshair != null:
		_crosshair.queue_redraw()


func _on_weapon_switched(weapon_id: StringName, ammo_in_mag: int, reserve: int) -> void:
	if weapon_id != &"":
		_active_weapon_id = weapon_id
	_refresh_weapon_header()
	_refresh_weapon_slot_badges()
	_update_ammo_labels(maxi(0, ammo_in_mag), maxi(0, reserve))
	_poll_gamestate_dirty_fields()


func _on_cyber_ram_changed(current_ram: float, max_ram: float) -> void:
	var raw_max: float = _safe_float(max_ram, 8.0)
	var safe_max: float = clampf(raw_max if raw_max >= 1.0 else 8.0, 1.0, 16.0)
	var safe_cur: float = _safe_clamped(current_ram, 0.0, safe_max, 0.0)
	_current_ram = safe_cur
	_max_ram = safe_max

	if _ram_header_lbl != null:
		_ram_header_lbl.text = "CYBER-RAM  %.1f / %.0f" % [safe_cur, safe_max]

	var seg_count: int = clampi(int(round(safe_max)), 1, 16)
	if _ram_cells.size() != seg_count:
		_rebuild_ram_segments(seg_count)
	_update_ram_segment_fills(safe_cur)
	_refresh_quickhack_slots()


func _on_hack_mode_toggled(active: bool) -> void:
	_hack_mode_active = active
	_hack_target = 1.0 if active else 0.0
	if active:
		# Seed immediate blend onset so hack visor activation registers on the first frame.
		_hack_blend = maxf(_hack_blend, 0.22)
		_hack_animating = true
	else:
		_hack_blend = minf(_hack_blend, _read_shader_float(&"hack_mode_blend", _hack_blend))
		_hack_animating = (_hack_blend > 0.0001)
	_last_written_hack = _hack_blend
	if _visor_mat != null:
		_visor_mat.set_shader_parameter(&"hack_mode_blend", _hack_blend)
	_sync_visor_postfx_visibility()

	if _visor_badge_lbl != null:
		_visor_badge_lbl.text = "[TAB] VISOR ACTIVE" if active else "[TAB] VISOR"
		_visor_badge_lbl.add_theme_color_override(&"font_color", COLOR_CYAN if active else COLOR_OLD_GOLD)
	if _crosshair != null:
		_crosshair.queue_redraw()


func _on_hack_executed(_target_node: Node3D, hack_action: StringName) -> void:
	_hack_flash_timer = 0.30
	if hack_action != &"":
		_active_hack_id = hack_action
		_refresh_quickhack_slots()
	_show_status_toast("BREACH EXECUTED: %s" % _format_quickhack_name(hack_action), 2.5)
	if _crosshair != null:
		_crosshair.queue_redraw()


func _on_emp_detonated(world_pos: Vector3, _radius: float) -> void:
	_emp_uv = _project_world_to_screen_uv(world_pos)
	_emp_progress = 0.05
	_last_written_emp = _emp_progress
	_emp_animating = true
	if _visor_mat != null:
		_visor_mat.set_shader_parameter(&"emp_screen_uv", _emp_uv)
		_visor_mat.set_shader_parameter(&"emp_progress", _emp_progress)
	_sync_visor_postfx_visibility()


func _on_vehicle_entered(_vehicle: Node3D, vehicle_spec_id: StringName) -> void:
	_in_vehicle = true
	if _speedo_panel != null:
		_speedo_panel.visible = true
	if _crosshair != null:
		_crosshair.visible = false
	if _veh_name_lbl != null:
		_veh_name_lbl.text = _lookup_vehicle_name(vehicle_spec_id).to_upper()

	var third_person: bool = false
	if is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null:
			third_person = bool(gs.get("vehicle_third_person_camera"))
	_on_vehicle_camera_mode_changed(third_person)


func _on_vehicle_exited(_vehicle: Node3D, _exit_pos: Vector3) -> void:
	_in_vehicle = false
	if _speedo_panel != null:
		_speedo_panel.visible = false
	if _crosshair != null:
		_crosshair.visible = true


func _on_vehicle_telemetry_updated(speed_mph: float, rpm_norm: float, gear: int, hull_ratio: float) -> void:
	var safe_speed: float = _safe_clamped(speed_mph, 0.0, MAX_DISPLAY_SPEED_MPH, 0.0)
	var safe_rpm: float = _safe_clamped(rpm_norm, 0.0, 1.0, 0.0)
	var safe_hull: float = _safe_clamped(hull_ratio, 0.0, 1.0, 0.0)
	var gear_str: String = "R" if gear < 0 else ("N" if gear == 0 else str(mini(gear, 9)))

	if _speedo_panel != null:
		if _in_vehicle or safe_speed > 0.5:
			_speedo_panel.visible = true
	if _speed_val_lbl != null:
		_speed_val_lbl.text = "%02d" % int(round(safe_speed))
	if _gear_badge_lbl != null:
		_gear_badge_lbl.text = gear_str
		_gear_badge_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON if gear < 0 else COLOR_GOLD_BRIGHT)
	if _rpm_bar != null:
		_rpm_bar.min_value = 0.0
		_rpm_bar.max_value = 100.0
		_rpm_bar.value = safe_rpm * 100.0
		_set_bar_fill_color(_rpm_bar, COLOR_CRIMSON if safe_rpm >= 0.85 else COLOR_GOLD_BRIGHT)
	if _hull_bar != null:
		_hull_bar.min_value = 0.0
		_hull_bar.max_value = 100.0
		_hull_bar.value = safe_hull * 100.0
		_set_bar_fill_color(_hull_bar, COLOR_CRIMSON if safe_hull <= 0.30 else COLOR_CYAN)


func _on_vehicle_camera_mode_changed(is_third_person: bool) -> void:
	if _cam_badge_lbl != null:
		_cam_badge_lbl.text = "[V] CHASE CAM" if is_third_person else "[V] COCKPIT CAM"
		_cam_badge_lbl.add_theme_color_override(&"font_color", COLOR_CYAN if is_third_person else COLOR_GOLD_BRIGHT)


func _on_heat_level_changed(stars: int, heat_score: float) -> void:
	var safe_stars: int = clampi(stars, 0, 5)
	var _safe_score: float = _safe_clamped(heat_score, 0.0, SchemasScript.HEAT_MAX_SCORE, 0.0)
	_heat_stars = safe_stars

	var active_col: Color = COLOR_CRIMSON if safe_stars >= 3 else COLOR_GOLD_BRIGHT
	var dim_col := Color(0.28, 0.30, 0.36, 0.65)
	for i: int in range(_star_labels.size()):
		var lit: bool = i < safe_stars
		_star_labels[i].add_theme_color_override(&"font_color", active_col if lit else dim_col)

	if _heat_tier_lbl != null:
		_heat_tier_lbl.text = SchemasScript.heat_stars_to_title(safe_stars)
		_heat_tier_lbl.add_theme_color_override(&"font_color", active_col if safe_stars > 0 else COLOR_OLD_GOLD)


func _on_panopticon_lock_changed(is_tracking_player: bool, lock_progress: float) -> void:
	var safe_prog: float = _safe_clamped(lock_progress, 0.0, 1.0, 0.0)
	_panopticon_tracking = is_tracking_player
	_panopticon_lock = safe_prog

	var should_show: bool = is_tracking_player or safe_prog > 0.01
	if _lock_panel != null:
		_lock_panel.visible = should_show
	if _lock_bar != null:
		_lock_bar.min_value = 0.0
		_lock_bar.max_value = 100.0
		_lock_bar.value = safe_prog * 100.0
	if _lock_pct_lbl != null:
		_lock_pct_lbl.text = "%d%%" % int(round(safe_prog * 100.0))
	if _lock_warn_lbl != null:
		_lock_warn_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON)


func _on_enemy_eliminated(_enemy_type: StringName, _world_pos: Vector3, bounty_credits: int) -> void:
	_kill_confirm_timer = 0.28
	if bounty_credits > 0:
		_show_status_toast("HOSTILE DOWN +%d GRIT" % bounty_credits, 2.2)
	if _crosshair != null:
		_crosshair.queue_redraw()


func _on_mission_started(mission_id: StringName, title: String, objective_text: String) -> void:
	var clean_title: String = title.strip_edges()
	if clean_title.is_empty():
		clean_title = String(mission_id).replace("_", " ").to_upper()
	if _mission_title_lbl != null:
		_mission_title_lbl.text = clean_title.to_upper()
	var clean_obj: String = objective_text.strip_edges()
	if not clean_obj.is_empty() and _objective_lbl != null:
		_objective_lbl.text = clean_obj
	_sync_cached_mission_from_gamestate()


func _on_mission_objective_updated(
	mission_id: StringName,
	_step_index: int,
	objective_text: String,
	waypoint: Vector3
) -> void:
	if _mission_title_lbl != null and _mission_title_lbl.text.strip_edges().is_empty() and mission_id != &"":
		_mission_title_lbl.text = String(mission_id).replace("_", " ").to_upper()
	if _objective_lbl != null and not objective_text.is_empty():
		# Preserve mission objective text verbatim for tactical clarity.
		_objective_lbl.text = objective_text
	if waypoint.is_finite() and _minimap != null and is_instance_valid(_minimap):
		_minimap.set_waypoint(waypoint, objective_text)
	_sync_cached_mission_from_gamestate()


func _on_mission_completed(_mission_id: StringName, reward_credits: int) -> void:
	var safe_reward: int = maxi(0, reward_credits)
	if _objective_lbl != null:
		_objective_lbl.text = "MISSION COMPLETE (+%d GRIT)" % safe_reward
	clear_waypoint()
	_show_status_toast("OBJECTIVE CLEARED +%d GRIT" % safe_reward, 3.5)
	_sync_cached_mission_from_gamestate()


func _on_quickhack_selected(hack_id: StringName, _ram_cost: float) -> void:
	if hack_id != &"":
		_active_hack_id = hack_id
	_refresh_quickhack_slots()


func _on_grit_tokens_changed(total_tokens: int, delta: int) -> void:
	var safe_total: int = maxi(0, total_tokens)
	if _grit_lbl != null:
		_grit_lbl.text = "GRIT: %d" % safe_total
	if delta > 0:
		_show_status_toast("+%d GRIT TOKENS" % delta, 2.0)


func _on_audio_log_collected(_log_id: StringName, title: String, total_found: int) -> void:
	var safe_found: int = clampi(total_found, 0, 10)
	_cached_logs_count = safe_found
	_refresh_audio_logs_label(safe_found)
	var clean_title: String = title.strip_edges()
	var msg: String = "LOG [%d/10]: %s" % [safe_found, clean_title if not clean_title.is_empty() else "BRIGHTSPACE ARCHIVE"]
	_show_status_toast(msg, 4.0)


func _on_boss_health_changed(
	boss_name: String,
	hp: float,
	max_hp: float,
	shield: float,
	max_shield: float,
	phase: int
) -> void:
	var alive: bool = is_finite(hp) and hp > 0.0
	if not alive:
		if _boss_panel != null:
			_boss_panel.visible = false
		if _boss_hp_bar != null:
			_boss_hp_bar.min_value = 0.0
			_boss_hp_bar.max_value = 100.0
			_boss_hp_bar.value = 0.0
		if _boss_shield_bar != null:
			_boss_shield_bar.min_value = 0.0
			_boss_shield_bar.max_value = 100.0
			_boss_shield_bar.value = 0.0
		return

	var raw_max_hp: float = _safe_float(max_hp, 4200.0)
	var safe_max_hp: float = clampf(raw_max_hp, 1.0, MAX_DISPLAY_STAT) if raw_max_hp > 0.0 else 4200.0
	var safe_hp: float = _safe_clamped(hp, 0.0, safe_max_hp, 0.0)

	var raw_max_shld: float = _safe_float(max_shield, 800.0)
	var safe_max_shld: float = clampf(raw_max_shld, 1.0, MAX_DISPLAY_STAT) if raw_max_shld > 0.0 else 800.0
	var safe_shld: float = _safe_clamped(shield, 0.0, safe_max_shld, 0.0)

	var safe_phase: int = clampi(phase, 1, 3)
	var phase_str: String = "PHASE I" if safe_phase == 1 else ("PHASE II" if safe_phase == 2 else "PHASE III")
	var clean_name: String = boss_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "PETE-OMEGA"

	if _boss_panel != null:
		_boss_panel.visible = true
	if _boss_name_lbl != null:
		_boss_name_lbl.text = clean_name.to_upper()
	if _boss_phase_lbl != null:
		_boss_phase_lbl.text = phase_str
	if _boss_shield_bar != null:
		_boss_shield_bar.min_value = 0.0
		_boss_shield_bar.max_value = safe_max_shld
		_boss_shield_bar.value = safe_shld
	if _boss_hp_bar != null:
		_boss_hp_bar.min_value = 0.0
		_boss_hp_bar.max_value = safe_max_hp
		_boss_hp_bar.value = safe_hp
	if _boss_hp_val_lbl != null:
		_boss_hp_val_lbl.text = "HP %d / %d   |   SHIELD %d" % [int(round(safe_hp)), int(round(safe_max_hp)), int(round(safe_shld))]


func _on_ending_triggered(ending_id: StringName) -> void:
	if ending_id == SchemasScript.ENDING_B_ROOT_ACCESS:
		_cached_provost_unlocked = true
		_refresh_provost_badge(true)
		if _mission_title_lbl != null:
			_mission_title_lbl.text = "ENDING B // ROOT ACCESS"
		if _objective_lbl != null:
			_objective_lbl.text = "PROVOST SANDBOX UNLOCKED — PRESS [P] FOR PROVOST WHEEL"
	elif ending_id == SchemasScript.ENDING_A_HARD_RESET:
		if _mission_title_lbl != null:
			_mission_title_lbl.text = "ENDING A // HARD RESET"
		if _objective_lbl != null:
			_objective_lbl.text = "AURELIUS DECOMMISSIONED — WEST LAFAYETTE LIBERATED"
	else:
		if _objective_lbl != null:
			_objective_lbl.text = "CAMPAIGN COMPLETE: %s" % String(ending_id).to_upper()
	_sync_cached_mission_from_gamestate()


func _on_garage_opened(vehicle_id: StringName) -> void:
	if is_full_map_open():
		set_full_map(false)
	_show_status_toast("KNOY / BIDC GARAGE BAY LINKED", 3.0)
	if _menus_overlay != null and is_instance_valid(_menus_overlay):
		var bus: Node = get_node_or_null("/root/EventBus") if is_inside_tree() else null
		var overlay_listens_directly: bool = (
			bus != null
			and bus.has_signal(&"garage_opened")
			and _menus_overlay.has_method(&"_on_garage_opened")
			and bus.is_connected(&"garage_opened", Callable(_menus_overlay, &"_on_garage_opened"))
		)
		if not overlay_listens_directly:
			var already_open: bool = false
			if _menus_overlay.has_method(&"is_any_open"):
				already_open = bool(_menus_overlay.call(&"is_any_open"))
			if not already_open:
				if _menus_overlay.has_method(&"open_garage"):
					if _method_accepts_arg_count(_menus_overlay, &"open_garage", 1):
						_menus_overlay.call(&"open_garage", vehicle_id)
					else:
						_menus_overlay.call(&"open_garage")
				elif _menus_overlay.has_method(&"open_tab"):
					_menus_overlay.call(&"open_tab", &"garage")


static func _method_accepts_arg_count(obj: Object, method_name: StringName, desired_args: int) -> bool:
	for info: Dictionary in obj.get_method_list():
		if StringName(info.get("name", "")) == method_name:
			var args_var: Variant = info.get("args", [])
			if args_var is Array:
				return (args_var as Array).size() >= desired_args
	return false


func _on_interaction_prompt_changed(prompt_visible: bool, key_hint: String, label: String) -> void:
	var clean_label: String = label.strip_edges()
	var clean_key: String = key_hint.strip_edges()
	var show_now: bool = prompt_visible and not clean_label.is_empty()
	if _prompt_panel != null:
		_prompt_panel.visible = show_now
	if show_now:
		if _prompt_key_lbl != null:
			if clean_key.is_empty():
				_prompt_key_lbl.text = "[E]"
			elif clean_key.begins_with("["):
				_prompt_key_lbl.text = clean_key.to_upper()
			else:
				_prompt_key_lbl.text = "[%s]" % clean_key.to_upper()
		if _prompt_action_lbl != null:
			_prompt_action_lbl.text = clean_label


# ==============================================================================
# Widget Refresh & Custom Crosshair Drawing
# ==============================================================================

func _rebuild_ram_segments(count: int) -> void:
	if _ram_segments_row == null:
		return
	for child: Node in _ram_segments_row.get_children():
		_ram_segments_row.remove_child(child)
		child.queue_free()
	_ram_cells.clear()
	for i: int in range(count):
		var cell := ColorRect.new()
		cell.name = "RAMCell_%d" % i
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.color = COLOR_CYAN
		_ram_segments_row.add_child(cell)
		_ram_cells.append(cell)


func _update_ram_segment_fills(current_ram: float) -> void:
	for i: int in range(_ram_cells.size()):
		var fill_frac: float = clampf(current_ram - float(i), 0.0, 1.0)
		if fill_frac >= 0.99:
			_ram_cells[i].color = COLOR_CYAN
		elif fill_frac > 0.05:
			_ram_cells[i].color = Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.25 + fill_frac * 0.55)
		else:
			_ram_cells[i].color = Color(0.14, 0.20, 0.26, 0.65)


func _build_quickhack_slots() -> void:
	if _quickhack_bar == null:
		return
	for child: Node in _quickhack_bar.get_children():
		child.queue_free()
	_quickhack_slots.clear()

	for meta: Dictionary in QUICKHACK_META:
		var slot := Panel.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot.clip_contents = true
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var style := _make_panel_style(COLOR_OBSIDIAN_DARK, COLOR_OLD_GOLD, 2, 2)
		slot.add_theme_stylebox_override(&"panel", style)

		var name_lbl := Label.new()
		name_lbl.anchor_left = 0.0
		name_lbl.anchor_top = 0.0
		name_lbl.anchor_right = 1.0
		name_lbl.anchor_bottom = 0.55
		name_lbl.offset_left = 4.0
		name_lbl.offset_top = 6.0
		name_lbl.offset_right = -4.0
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.text = String(meta["short"])
		_style_label(name_lbl, 11, COLOR_TEXT)
		slot.add_child(name_lbl)

		var cost_lbl := Label.new()
		cost_lbl.anchor_left = 0.0
		cost_lbl.anchor_top = 0.52
		cost_lbl.anchor_right = 1.0
		cost_lbl.anchor_bottom = 1.0
		cost_lbl.offset_left = 4.0
		cost_lbl.offset_right = -4.0
		cost_lbl.offset_bottom = -4.0
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cost_lbl.clip_text = true
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_lbl.text = "%.0f RAM" % float(meta["cost"])
		_style_label(cost_lbl, 11, COLOR_CYAN)
		slot.add_child(cost_lbl)

		_quickhack_bar.add_child(slot)
		_quickhack_slots.append({
			"id": meta["id"],
			"cost": float(meta["cost"]),
			"color": meta["color"],
			"panel": slot,
			"style": style,
			"name_lbl": name_lbl,
			"cost_lbl": cost_lbl,
		})


func _refresh_quickhack_slots() -> void:
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	for entry: Dictionary in _quickhack_slots:
		var hid: StringName = entry["id"] as StringName
		var cost: float = float(entry["cost"])
		var accent: Color = entry["color"] as Color
		var style: StyleBoxFlat = entry["style"] as StyleBoxFlat
		var name_lbl: Label = entry["name_lbl"] as Label
		var cost_lbl: Label = entry["cost_lbl"] as Label

		var unlocked: bool = true
		if gs != null and gs.has_method(&"has_quickhack"):
			unlocked = bool(gs.call(&"has_quickhack", hid))
		var affordable: bool = (_current_ram + 0.001 >= cost)
		var is_active: bool = (hid == _active_hack_id)

		if not unlocked:
			style.bg_color = Color(0.03, 0.04, 0.06, 0.50)
			style.border_color = Color(0.28, 0.30, 0.35, 0.40)
			style.border_width_left = 2
			name_lbl.add_theme_color_override(&"font_color", Color(0.42, 0.44, 0.48, 0.65))
			cost_lbl.text = "LOCKED"
			cost_lbl.add_theme_color_override(&"font_color", Color(0.45, 0.45, 0.48, 0.60))
		elif is_active:
			style.bg_color = Color(accent.r * 0.18, accent.g * 0.18, accent.b * 0.18, 0.90)
			style.border_color = COLOR_GOLD_BRIGHT if affordable else COLOR_CRIMSON
			style.border_width_left = 3
			name_lbl.add_theme_color_override(&"font_color", COLOR_TEXT)
			cost_lbl.text = "[Q] %.0fR" % cost
			cost_lbl.add_theme_color_override(&"font_color", accent if affordable else COLOR_CRIMSON)
		else:
			style.bg_color = COLOR_OBSIDIAN_DARK
			style.border_color = Color(accent.r, accent.g, accent.b, 0.45 if affordable else 0.22)
			style.border_width_left = 2
			name_lbl.add_theme_color_override(&"font_color", COLOR_OLD_GOLD if affordable else COLOR_TEXT_MUTED)
			cost_lbl.text = "%.0f RAM" % cost
			cost_lbl.add_theme_color_override(&"font_color", COLOR_CYAN if affordable else Color(0.65, 0.35, 0.38, 0.85))


func _build_weapon_slot_badges() -> void:
	if _weapon_slots_row == null:
		return
	for child: Node in _weapon_slots_row.get_children():
		child.queue_free()
	_weapon_slot_badges.clear()

	for meta: Dictionary in WEAPON_SLOT_LABELS:
		var badge := Panel.new()
		badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		badge.size_flags_vertical = Control.SIZE_EXPAND_FILL
		badge.clip_contents = true
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := _make_panel_style(COLOR_OBSIDIAN_DARK, COLOR_OLD_GOLD, 2, 2)
		badge.add_theme_stylebox_override(&"panel", style)

		var lbl := Label.new()
		lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.text = String(meta["tag"])
		_style_label(lbl, 11, COLOR_OLD_GOLD)
		badge.add_child(lbl)

		_weapon_slots_row.add_child(badge)
		_weapon_slot_badges.append({
			"id": meta["id"],
			"style": style,
			"label": lbl,
		})


func _refresh_weapon_slot_badges() -> void:
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	for entry: Dictionary in _weapon_slot_badges:
		var wid: StringName = entry["id"] as StringName
		var style: StyleBoxFlat = entry["style"] as StyleBoxFlat
		var lbl: Label = entry["label"] as Label
		var unlocked: bool = true
		if gs != null and gs.has_method(&"has_weapon"):
			unlocked = bool(gs.call(&"has_weapon", wid))
		var is_active: bool = (wid == _active_weapon_id)
		if is_active:
			style.bg_color = Color(0.24, 0.19, 0.08, 0.92)
			style.border_color = COLOR_GOLD_BRIGHT
			lbl.add_theme_color_override(&"font_color", COLOR_TEXT)
		elif unlocked:
			style.bg_color = COLOR_OBSIDIAN_DARK
			style.border_color = Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.45)
			lbl.add_theme_color_override(&"font_color", COLOR_OLD_GOLD)
		else:
			style.bg_color = Color(0.03, 0.04, 0.06, 0.45)
			style.border_color = Color(0.25, 0.27, 0.32, 0.35)
			lbl.add_theme_color_override(&"font_color", Color(0.40, 0.42, 0.46, 0.55))


func _refresh_weapon_header() -> void:
	if _weapon_name_lbl != null:
		_weapon_name_lbl.text = _lookup_weapon_name(_active_weapon_id).to_upper()


func _update_ammo_labels(mag: int, reserve: int) -> void:
	if _ammo_mag_lbl != null:
		_ammo_mag_lbl.text = "%02d" % mag
		_ammo_mag_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON if mag == 0 else COLOR_TEXT)
	if _ammo_res_lbl != null:
		_ammo_res_lbl.text = "%03d" % reserve


func _refresh_grenade_label(grenade_id: StringName, count: int) -> void:
	if _grenade_lbl == null:
		return
	var gname: String = "THERMITE" if grenade_id == SchemasScript.GRENADE_THERMITE else "EMP"
	var gcol: Color = COLOR_GOLD_BRIGHT if grenade_id == SchemasScript.GRENADE_THERMITE else COLOR_CYAN
	_grenade_lbl.text = "[G] %s x%d   [X] SWAP   |   [R] RELOAD" % [gname, maxi(0, count)]
	_grenade_lbl.add_theme_color_override(&"font_color", gcol if count > 0 else COLOR_TEXT_MUTED)


func _refresh_audio_logs_label(count: int) -> void:
	if _logs_lbl != null:
		_logs_lbl.text = "LOGS: %d/10" % clampi(count, 0, 10)


func _refresh_provost_badge(unlocked: bool) -> void:
	if _provost_lbl == null:
		return
	if unlocked:
		_provost_lbl.text = "[P] PROVOST"
		_provost_lbl.add_theme_color_override(&"font_color", COLOR_GOLD_BRIGHT)
	else:
		_provost_lbl.text = "[Q] HACK  [T] CYC"
		_provost_lbl.add_theme_color_override(&"font_color", COLOR_OLD_GOLD)


func _show_status_toast(text: String, duration: float) -> void:
	_status_toast_text = text.strip_edges()
	_status_toast_timer = maxf(0.5, duration)
	_refresh_status_strip()


func _refresh_status_strip() -> void:
	if _status_strip_lbl == null:
		return
	if not _status_toast_text.is_empty():
		_status_strip_lbl.text = _status_toast_text
		_status_strip_lbl.add_theme_color_override(&"font_color", COLOR_GOLD_BRIGHT)
		return
	var tags: PackedStringArray = PackedStringArray()
	if _cached_in_tunnels:
		tags.append("STEAM TUNNELS (-12m RF SHIELD)")
	if _cached_in_cryo:
		tags.append("CRYO-FOG STEALTH")
	if tags.is_empty():
		_status_strip_lbl.text = "SECTOR: WEST LAFAYETTE"
		_status_strip_lbl.add_theme_color_override(&"font_color", COLOR_OLD_GOLD)
	else:
		_status_strip_lbl.text = " // ".join(tags)
		_status_strip_lbl.add_theme_color_override(&"font_color", COLOR_CYAN)


func _draw_crosshair() -> void:
	if _crosshair == null:
		return
	var center: Vector2 = _crosshair.size * 0.5
	var gap: float = 5.0 + _crosshair_bloom
	var tick_len: float = 7.0
	var primary_col: Color = COLOR_CYAN if _hack_mode_active else COLOR_TEXT
	var outline_col := Color(0.0, 0.0, 0.0, 0.72)

	# Center dot.
	_crosshair.draw_circle(center, 2.2, outline_col)
	_crosshair.draw_circle(center, 1.3, COLOR_GOLD_BRIGHT if not _hack_mode_active else COLOR_CYAN)

	# 4-tick tactical reticle with dark outline for visibility in snow/bloom/rain.
	var dirs: Array[Vector2] = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
	for d: Vector2 in dirs:
		var p0: Vector2 = center + d * gap
		var p1: Vector2 = center + d * (gap + tick_len)
		_crosshair.draw_line(p0, p1, outline_col, 3.2)
		_crosshair.draw_line(p0, p1, primary_col, 1.6)

	# Cyan FPGA corner brackets in Hack Visor mode.
	if _hack_mode_active:
		var r: float = 16.0
		var b: float = 6.0
		var b_col: Color = COLOR_GOLD_BRIGHT if _hack_flash_timer > 0.0 else COLOR_CYAN
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var corner: Vector2 = center + Vector2(sx * r, sy * r)
				_crosshair.draw_line(corner, corner + Vector2(-sx * b, 0.0), b_col, 1.8)
				_crosshair.draw_line(corner, corner + Vector2(0.0, -sy * b), b_col, 1.8)

	# Brief Crimson/Gold diagonal kill-confirm ticks on enemy_eliminated.
	if _kill_confirm_timer > 0.0:
		var a: float = clampf(_kill_confirm_timer / 0.28, 0.0, 1.0)
		var k_col := Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, a)
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var diag := Vector2(sx, sy).normalized()
				_crosshair.draw_line(center + diag * 4.0, center + diag * 11.0, k_col, 2.0)


# ==============================================================================
# Lookup & Sanitization Helpers
# ==============================================================================

func _lookup_weapon_name(weapon_id: StringName) -> String:
	if _weapon_specs.has(weapon_id):
		var spec: Variant = _weapon_specs[weapon_id]
		if spec != null and "display_name" in spec:
			return String(spec.display_name)
	var s: String = String(weapon_id).replace("_", " ")
	return s if not s.is_empty() else "2k1 Overvolted Coil-Nailer"


func _lookup_vehicle_name(vehicle_id: StringName) -> String:
	if _vehicle_specs.has(vehicle_id):
		var spec: Variant = _vehicle_specs[vehicle_id]
		if spec != null and "display_name" in spec:
			return String(spec.display_name)
	var s: String = String(vehicle_id).replace("_", " ")
	return s if not s.is_empty() else "CAMPUS VEHICLE"


func _format_quickhack_name(hack_id: StringName) -> String:
	for meta: Dictionary in QUICKHACK_META:
		if meta["id"] == hack_id:
			return String(meta["short"])
	return String(hack_id).replace("_", " ").to_upper()


static func _safe_float(val: float, fallback: float = 0.0) -> float:
	return val if is_finite(val) else fallback


static func _safe_clamped(val: float, lo: float, hi: float, fallback: float = 0.0) -> float:
	var v: float = val if is_finite(val) else fallback
	return clampf(v, lo, hi)


# ==============================================================================
# Scene Binding & Boilermaker Gold & Obsidian Styling
# ==============================================================================

func _cache_scene_nodes() -> void:
	_visor_postfx = get_node_or_null("VisorPostFX") as ColorRect
	if _visor_postfx != null and _visor_postfx.material is ShaderMaterial:
		_visor_mat = _visor_postfx.material as ShaderMaterial
		if not _visor_mat.resource_local_to_scene:
			_visor_mat = _visor_mat.duplicate() as ShaderMaterial
			_visor_mat.resource_local_to_scene = true
			_visor_postfx.material = _visor_mat
		_reset_visor_uniforms()

	_hud_root = get_node_or_null("HUDRoot") as Control
	if _hud_root == null:
		return

	_minimap_slot = _hud_root.get_node_or_null("MinimapSlot") as Panel
	if _minimap_slot != null:
		_minimap_overlay = _minimap_slot.get_node_or_null("MinimapOverlay") as Control
		_minimap = _minimap_slot.get_node_or_null("MinimapViewportContainer/MinimapSubViewport") as MinimapScript

	_objective_panel = _hud_root.get_node_or_null("ObjectivePanel") as Panel
	if _objective_panel != null:
		_mission_title_lbl = _objective_panel.get_node_or_null("MissionTitleLabel") as Label
		_objective_lbl = _objective_panel.get_node_or_null("ObjectiveLabel") as Label
		_status_strip_lbl = _objective_panel.get_node_or_null("StatusStripLabel") as Label

	_heat_panel = _hud_root.get_node_or_null("HeatStars") as Panel
	if _heat_panel != null:
		_star_labels.clear()
		for i: int in range(1, 6):
			var sl: Label = _heat_panel.get_node_or_null("StarsRow/Star%d" % i) as Label
			if sl != null:
				_star_labels.append(sl)
		_heat_tier_lbl = _heat_panel.get_node_or_null("HeatTierLabel") as Label

	_banner = _hud_root.get_node_or_null("AureliusBanner") as Control

	_boss_panel = _hud_root.get_node_or_null("BossHealthBar") as Panel
	if _boss_panel != null:
		_boss_name_lbl = _boss_panel.get_node_or_null("BossNameLabel") as Label
		_boss_phase_lbl = _boss_panel.get_node_or_null("BossPhaseBadge") as Label
		_boss_shield_bar = _boss_panel.get_node_or_null("BossShieldBar") as ProgressBar
		_boss_hp_bar = _boss_panel.get_node_or_null("BossHPBar") as ProgressBar
		_boss_hp_val_lbl = _boss_panel.get_node_or_null("BossHPValueLabel") as Label

	_advisor_slot = _hud_root.get_node_or_null("AdvisorSlot") as Control

	_vitals_panel = _hud_root.get_node_or_null("VitalsPanel") as Panel
	if _vitals_panel != null:
		_hp_bar = _vitals_panel.get_node_or_null("HPBar") as ProgressBar
		_hp_val_lbl = _vitals_panel.get_node_or_null("HPValueLabel") as Label
		_armor_bar = _vitals_panel.get_node_or_null("ArmorBar") as ProgressBar
		_armor_val_lbl = _vitals_panel.get_node_or_null("ArmorValueLabel") as Label
		_ram_header_lbl = _vitals_panel.get_node_or_null("RAMHeaderLabel") as Label
		_visor_badge_lbl = _vitals_panel.get_node_or_null("VisorModeBadge") as Label
		_ram_segments_row = _vitals_panel.get_node_or_null("RAMSegmentsRow") as HBoxContainer
		_quickhack_bar = _vitals_panel.get_node_or_null("QuickhackBar") as HBoxContainer
		_grit_lbl = _vitals_panel.get_node_or_null("GritTokensLabel") as Label
		_logs_lbl = _vitals_panel.get_node_or_null("AudioLogsLabel") as Label
		_provost_lbl = _vitals_panel.get_node_or_null("ProvostBadgeLabel") as Label

	_speedo_panel = _hud_root.get_node_or_null("SpeedometerPanel") as Panel
	if _speedo_panel != null:
		_veh_name_lbl = _speedo_panel.get_node_or_null("VehicleNameLabel") as Label
		_cam_badge_lbl = _speedo_panel.get_node_or_null("CameraModeBadge") as Label
		_speed_val_lbl = _speedo_panel.get_node_or_null("SpeedValueLabel") as Label
		_gear_badge_lbl = _speedo_panel.get_node_or_null("GearBadgeLabel") as Label
		_rpm_bar = _speedo_panel.get_node_or_null("RPMBar") as ProgressBar
		_hull_bar = _speedo_panel.get_node_or_null("HullBar") as ProgressBar

	_weapon_panel = _hud_root.get_node_or_null("WeaponPanel") as Panel
	if _weapon_panel != null:
		_weapon_name_lbl = _weapon_panel.get_node_or_null("WeaponNameLabel") as Label
		_ammo_mag_lbl = _weapon_panel.get_node_or_null("AmmoMagLabel") as Label
		_ammo_res_lbl = _weapon_panel.get_node_or_null("AmmoReserveLabel") as Label
		_weapon_slots_row = _weapon_panel.get_node_or_null("WeaponSlotsRow") as HBoxContainer
		_grenade_lbl = _weapon_panel.get_node_or_null("GrenadeStatusLabel") as Label

	_witt_hint_panel = _hud_root.get_node_or_null("WittConsultHint") as Panel
	if _witt_hint_panel != null:
		_witt_hint_lbl = _witt_hint_panel.get_node_or_null("WittHintLabel") as Label

	_lock_panel = _hud_root.get_node_or_null("PanopticonLockBar") as Panel
	if _lock_panel != null:
		_lock_warn_lbl = _lock_panel.get_node_or_null("LockWarningLabel") as Label
		_lock_pct_lbl = _lock_panel.get_node_or_null("LockPercentLabel") as Label
		_lock_bar = _lock_panel.get_node_or_null("LockProgressBar") as ProgressBar

	_crosshair = _hud_root.get_node_or_null("Crosshair") as Control

	_prompt_panel = _hud_root.get_node_or_null("InteractionPrompt") as Panel
	if _prompt_panel != null:
		_prompt_key_lbl = _prompt_panel.get_node_or_null("PromptKeyBadge") as Label
		_prompt_action_lbl = _prompt_panel.get_node_or_null("PromptActionLabel") as Label

	_overlay_slot = _hud_root.get_node_or_null("OverlaySlot") as Control


func _apply_tactical_theme() -> void:
	_style_panel(_minimap_slot, COLOR_GOLD_BRIGHT)
	_style_panel(_objective_panel, COLOR_GOLD_BRIGHT)
	_style_panel(_heat_panel, COLOR_OLD_GOLD)
	_style_panel(_boss_panel, COLOR_CRIMSON)
	_style_panel(_vitals_panel, COLOR_GOLD_BRIGHT)
	_style_panel(_speedo_panel, COLOR_CYAN)
	_style_panel(_weapon_panel, COLOR_GOLD_BRIGHT)
	_style_panel(_witt_hint_panel, COLOR_OLD_GOLD)
	_style_panel(_lock_panel, COLOR_CRIMSON)
	_style_panel(_prompt_panel, COLOR_GOLD_BRIGHT)

	# Style progress bars.
	_style_progress_bar(_hp_bar, COLOR_GOLD_BRIGHT)
	_style_progress_bar(_armor_bar, COLOR_COBALT)
	_style_progress_bar(_boss_shield_bar, COLOR_CYAN)
	_style_progress_bar(_boss_hp_bar, COLOR_CRIMSON)
	_style_progress_bar(_rpm_bar, COLOR_GOLD_BRIGHT)
	_style_progress_bar(_hull_bar, COLOR_CYAN)
	_style_progress_bar(_lock_bar, COLOR_CRIMSON)

	# Style key typography.
	if _minimap_slot != null:
		var mf: Label = _minimap_slot.get_node_or_null("MinimapFooterLabel") as Label
		if mf != null:
			_style_label(mf, 11, COLOR_OLD_GOLD)
	_style_label(_mission_title_lbl, 12, COLOR_GOLD_BRIGHT)
	_style_label(_objective_lbl, 13, COLOR_TEXT)
	_style_label(_status_strip_lbl, 11, COLOR_OLD_GOLD)
	for sl: Label in _star_labels:
		_style_label(sl, 22, COLOR_OLD_GOLD)
	_style_label(_heat_tier_lbl, 12, COLOR_OLD_GOLD)
	_style_label(_boss_name_lbl, 13, COLOR_CRIMSON)
	_style_label(_boss_phase_lbl, 12, COLOR_GOLD_BRIGHT)
	_style_label(_boss_hp_val_lbl, 11, COLOR_TEXT)

	if _vitals_panel != null:
		_style_label(_vitals_panel.get_node_or_null("HPTitleLabel") as Label, 12, COLOR_GOLD_BRIGHT)
		_style_label(_vitals_panel.get_node_or_null("ArmorTitleLabel") as Label, 12, COLOR_COBALT)
	_style_label(_hp_val_lbl, 12, COLOR_TEXT)
	_style_label(_armor_val_lbl, 12, COLOR_TEXT)
	_style_label(_ram_header_lbl, 12, COLOR_CYAN)
	_style_label(_visor_badge_lbl, 11, COLOR_OLD_GOLD)
	_style_label(_grit_lbl, 12, COLOR_GOLD_BRIGHT)
	_style_label(_logs_lbl, 12, COLOR_OLD_GOLD)
	_style_label(_provost_lbl, 11, COLOR_OLD_GOLD)

	_style_label(_veh_name_lbl, 12, COLOR_GOLD_BRIGHT)
	_style_label(_cam_badge_lbl, 11, COLOR_GOLD_BRIGHT)
	_style_label(_speed_val_lbl, 38, COLOR_TEXT)
	if _speedo_panel != null:
		_style_label(_speedo_panel.get_node_or_null("SpeedUnitLabel") as Label, 13, COLOR_OLD_GOLD)
		_style_label(_speedo_panel.get_node_or_null("RPMLabel") as Label, 11, COLOR_OLD_GOLD)
		_style_label(_speedo_panel.get_node_or_null("HullLabel") as Label, 11, COLOR_CYAN)
	_style_label(_gear_badge_lbl, 24, COLOR_GOLD_BRIGHT)
	if _gear_badge_lbl != null:
		_gear_badge_lbl.add_theme_stylebox_override(&"normal", _make_panel_style(COLOR_OBSIDIAN_DARK, COLOR_GOLD_BRIGHT, 2, 3))

	_style_label(_weapon_name_lbl, 13, COLOR_GOLD_BRIGHT)
	_style_label(_ammo_mag_lbl, 34, COLOR_TEXT)
	if _weapon_panel != null:
		_style_label(_weapon_panel.get_node_or_null("AmmoSlashLabel") as Label, 22, COLOR_TEXT_MUTED)
	_style_label(_ammo_res_lbl, 22, COLOR_OLD_GOLD)
	_style_label(_grenade_lbl, 11, COLOR_CYAN)

	_style_label(_witt_hint_lbl, 11, COLOR_OLD_GOLD)
	_style_label(_lock_warn_lbl, 11, COLOR_CRIMSON)
	_style_label(_lock_pct_lbl, 11, COLOR_GOLD_BRIGHT)
	_style_label(_prompt_key_lbl, 14, COLOR_GOLD_BRIGHT)
	if _prompt_key_lbl != null:
		_prompt_key_lbl.add_theme_stylebox_override(&"normal", _make_panel_style(COLOR_OBSIDIAN_DARK, COLOR_GOLD_BRIGHT, 2, 3))
	_style_label(_prompt_action_lbl, 14, COLOR_TEXT)


func _style_panel(panel: Panel, accent: Color) -> void:
	if panel == null:
		return
	panel.add_theme_stylebox_override(&"panel", _make_panel_style(COLOR_OBSIDIAN, accent, 3, 3))


func _make_panel_style(bg: Color, accent: Color, left_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = left_w
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = accent
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_right = radius
	sb.corner_radius_bottom_left = radius
	return sb


func _style_progress_bar(bar: ProgressBar, fill_col: Color) -> void:
	if bar == null:
		return
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.15, 0.90)
	bg.border_width_left = 1
	bg.border_width_top = 1
	bg.border_width_right = 1
	bg.border_width_bottom = 1
	bg.border_color = Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.30)
	bg.corner_radius_top_left = 2
	bg.corner_radius_top_right = 2
	bg.corner_radius_bottom_right = 2
	bg.corner_radius_bottom_left = 2
	bar.add_theme_stylebox_override(&"background", bg)
	_set_bar_fill_color(bar, fill_col)


func _set_bar_fill_color(bar: ProgressBar, fill_col: Color) -> void:
	if bar == null:
		return
	var existing: StyleBox = bar.get_theme_stylebox(&"fill")
	if existing is StyleBoxFlat and bar.has_theme_stylebox_override(&"fill"):
		var sb_existing: StyleBoxFlat = existing as StyleBoxFlat
		if sb_existing.bg_color != fill_col:
			sb_existing.bg_color = fill_col
		return
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.corner_radius_top_left = 2
	fill.corner_radius_top_right = 2
	fill.corner_radius_bottom_right = 2
	fill.corner_radius_bottom_left = 2
	bar.add_theme_stylebox_override(&"fill", fill)


func _style_label(lbl: Label, font_px: int, color: Color) -> void:
	if lbl == null:
		return
	lbl.add_theme_font_size_override(&"font_size", font_px)
	lbl.add_theme_color_override(&"font_color", color)
	lbl.add_theme_color_override(&"font_shadow_color", COLOR_SHADOW)
	lbl.add_theme_constant_override(&"shadow_offset_x", 1)
	lbl.add_theme_constant_override(&"shadow_offset_y", 1)
