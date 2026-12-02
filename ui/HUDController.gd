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

const THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"

const COLOR_OBSIDIAN := Color(0.039, 0.063, 0.094, 0.84)
const COLOR_GLASS_BG_BOT := Color(0.020, 0.031, 0.051, 0.90)
const COLOR_OBSIDIAN_DARK := Color(0.051, 0.078, 0.122, 0.92)
const COLOR_SURFACE_WELL := Color(0.051, 0.078, 0.122, 0.92)
const COLOR_OLD_GOLD := Color(0.847, 0.710, 0.416, 1.00)
const COLOR_GOLD_BRIGHT := Color(0.941, 0.769, 0.318, 1.00)
const COLOR_CYAN := Color(0.306, 0.886, 1.000, 1.00)
const COLOR_CRIMSON := Color(1.000, 0.231, 0.306, 1.00)
const COLOR_BOSS_TITLE := Color(1.000, 0.360, 0.420, 1.00)
const COLOR_AMBER := Color(1.000, 0.620, 0.180, 1.00)
const COLOR_EMERALD := Color(0.235, 0.878, 0.608, 1.00)
const COLOR_COBALT := Color(0.306, 0.886, 1.000, 1.00)
const COLOR_TEXT := Color(0.957, 0.949, 0.925, 1.00)
const COLOR_TEXT_MUTED := Color(0.561, 0.608, 0.682, 1.00)
const COLOR_SHADOW := Color(0.0, 0.0, 0.0, 0.85)

const ADVISOR_PANEL_PATH: String = "res://ui/AdvisorPanel.tscn"
const GRAPHICS_MENU_PATH: String = "res://ui/GraphicsMenu.gd"
const MENUS_OVERLAY_PATH: String = "res://ui/MenusOverlay.gd"
const BOILERKEY_MINIGAME_PATH: String = "res://ui/minigames/BoilerKeyBreachMinigame.gd"
const CIRCUIT_MINIGAME_PATH: String = "res://ui/minigames/CircuitOverclockMinigame.gd"
const TRIVIA_MINIGAME_PATH: String = "res://ui/minigames/BoilermakerTriviaMinigame.gd"
const STORY_ALLY_MODAL_PATH: String = "res://ui/StoryAllyModal.gd"

const MINIGAME_MODAL_SPECS: Array[Dictionary] = [
	{"id": &"boilerkey_breach", "path": BOILERKEY_MINIGAME_PATH, "name": "BoilerKeyBreachModal"},
	{"id": &"circuit_overclock", "path": CIRCUIT_MINIGAME_PATH, "name": "CircuitOverclockModal"},
	{"id": &"boilermaker_trivia", "path": TRIVIA_MINIGAME_PATH, "name": "BoilermakerTriviaModal"},
]

const MAX_DISPLAY_STAT: float = 999999999.0
const MAX_DISPLAY_SPEED_MPH: float = 9999.0
const DEFAULT_MISSION_TITLE: String = "PROTOCOL: BOILERMAKER"
const DEFAULT_OBJECTIVE_TEXT: String = "Explore Purdue West Lafayette campus."

const QUICKHACK_META: Array[Dictionary] = [
	{"id": SchemasScript.HACK_SHORT_CIRCUIT, "short": "SHORT-CKT", "cost": 2.0, "color": Color(0.306, 0.886, 1.000, 1.00)},
	{"id": SchemasScript.HACK_OPTIC_BLIND, "short": "OPTIC BLD", "cost": 2.0, "color": Color(0.941, 0.769, 0.318, 1.00)},
	{"id": SchemasScript.HACK_IFF_FRENZY, "short": "IFF FRNZY", "cost": 4.0, "color": Color(1.000, 0.231, 0.306, 1.00)},
	{"id": SchemasScript.HACK_CAN_HIJACK, "short": "CAN-HIJCK", "cost": 3.0, "color": Color(0.306, 0.720, 1.000, 1.00)},
]

const WEAPON_SLOT_LABELS: Array[Dictionary] = [
	{"id": SchemasScript.WEAPON_COIL_NAILER, "tag": "01 NAIL"},
	{"id": SchemasScript.WEAPON_CRYO_SCATTER, "tag": "02 CRYO"},
	{"id": SchemasScript.WEAPON_ZUCROW_CARBINE, "tag": "03 CARB"},
	{"id": SchemasScript.WEAPON_LORENTZ_RAILGUN, "tag": "04 RAIL"},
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

# Dynamic UIThemeFactory cache (zero parse-time coupling)
var _tf: GDScript = null
var _tf_checked: bool = false
var _glass_fallback_styles: Dictionary = {}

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
var _objective_dividers: Array[ColorRect] = []
var _heat_panel: Panel = null
var _star_labels: Array[Label] = []
var _star_icons: Array[TextureRect] = []
var _heat_divider: ColorRect = null
var _heat_tier_lbl: Label = null
var _banner: Control = null
var _boss_panel: Panel = null
var _boss_crown_icon: TextureRect = null
var _boss_divider: ColorRect = null
var _boss_name_lbl: Label = null
var _boss_phase_lbl: Label = null
var _boss_phase_style: StyleBoxFlat = null
var _boss_shield_bar: ProgressBar = null
var _boss_hp_bar: ProgressBar = null
var _boss_hp_val_lbl: Label = null
var _advisor_slot: Control = null
var _vitals_panel: Panel = null
var _hp_icon_rect: TextureRect = null
var _armor_icon_rect: TextureRect = null
var _hp_title_lbl: Label = null
var _armor_title_lbl: Label = null
var _vitals_dividers: Array[ColorRect] = []
var _hp_bar: ProgressBar = null
var _hp_val_lbl: Label = null
var _armor_bar: ProgressBar = null
var _armor_val_lbl: Label = null
var _ram_header_lbl: Label = null
var _visor_badge_lbl: Label = null
var _visor_badge_active_style: StyleBoxFlat = null
var _ram_segments_row: HBoxContainer = null
var _ram_cells: Array[Dictionary] = []
var _quickhack_bar: HBoxContainer = null
var _quickhack_slots: Array[Dictionary] = []
var _grit_lbl: Label = null
var _logs_lbl: Label = null
var _provost_lbl: Label = null
var _speedo_panel: Panel = null
var _speedo_divider: ColorRect = null
var _veh_name_lbl: Label = null
var _cam_badge_lbl: Label = null
var _speed_val_lbl: Label = null
var _tachometer_gauge: Control = null
var _gear_badge_lbl: Label = null
var _gear_badge_style: StyleBoxFlat = null
var _rpm_bar: ProgressBar = null
var _hull_bar: ProgressBar = null
var _weapon_panel: Panel = null
var _weapon_divider: ColorRect = null
var _weapon_ammo_divider: ColorRect = null
var _weapon_name_lbl: Label = null
var _ammo_mag_lbl: Label = null
var _ammo_res_lbl: Label = null
var _weapon_icon_rect: TextureRect = null
var _weapon_slots_row: HBoxContainer = null
var _weapon_slot_badges: Array[Dictionary] = []
var _grenade_icon_rect: TextureRect = null
var _grenade_lbl: Label = null
var _witt_hint_panel: Panel = null
var _witt_mentor_icon: TextureRect = null
var _witt_keycap_lbl: Label = null
var _witt_hint_lbl: Label = null
var _lock_panel: Panel = null
var _lock_warn_lbl: Label = null
var _lock_pct_lbl: Label = null
var _lock_bar: ProgressBar = null
var _crosshair: Control = null
var _prompt_panel: Panel = null
var _prompt_key_lbl: Label = null
var _prompt_key_style: StyleBoxFlat = null
var _prompt_action_lbl: Label = null
var _overlay_slot: Control = null
var _bar_overlays: Dictionary = {}

# Dynamically mounted optional sibling overlays
var _advisor_panel: Node = null
var _graphics_menu: Node = null
var _menus_overlay: Node = null
var _story_ally_modal: Control = null
var _minigame_modals: Dictionary = {}  # StringName -> Control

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
var _cached_rpm_norm: float = 0.0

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
var _cached_overcharge_sec: int = 0
var _cached_overcharge_pct: int = 25
var _cached_ram_boost_sec: int = 0
var _cached_ram_boost_pct: int = 50
var _cached_custom_pin_active: bool = false
var _cached_custom_pin_pos: Vector3 = Vector3.ZERO
var _cached_custom_pin_label: String = ""
var _cached_custom_pin_dist_m: int = -1
var _gs_last_pin_active: bool = false
var _gs_last_pin_pos: Vector3 = Vector3.ZERO
var _gs_last_pin_label: String = ""


func _ready() -> void:
	layer = 10
	InputBootstrapScript.ensure_actions()
	_weapon_specs = SchemasScript.get_default_weapon_specs()
	_vehicle_specs = SchemasScript.get_default_vehicle_specs()

	_cache_scene_nodes()
	_build_hud_chrome_and_icons()
	_apply_tactical_theme()
	_build_quickhack_slots()
	_build_weapon_slot_badges()
	_rebuild_ram_segments(8)
	_attach_bar_tick_overlays()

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
	if _tachometer_gauge != null and is_instance_valid(_tachometer_gauge):
		var cb_tach := Callable(self, &"_draw_tachometer_gauge")
		if _tachometer_gauge.draw.is_connected(cb_tach):
			_tachometer_gauge.draw.disconnect(cb_tach)
	for bar_key: Variant in _bar_overlays.keys():
		var info: Dictionary = _bar_overlays[bar_key] as Dictionary
		var ov: Control = info.get("overlay", null) as Control
		var cb: Callable = info.get("callable", Callable()) as Callable
		if ov != null and is_instance_valid(ov) and cb.is_valid() and ov.draw.is_connected(cb):
			ov.draw.disconnect(cb)
	_bar_overlays.clear()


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
		var is_activities_press: bool = (
			event is InputEventKey
			and event.is_pressed()
			and not event.is_echo()
			and (event as InputEventKey).physical_keycode == KEY_J
		)
		if is_provost_press or is_gfx_press or is_activities_press:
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


func get_menus_overlay() -> Control:
	return _menus_overlay as Control


func get_minigame_modal(minigame_id: StringName) -> Control:
	var canonical: StringName = _normalize_minigame_id(minigame_id)
	if canonical == &"":
		return null
	if _minigame_modals.has(canonical):
		var existing: Variant = _minigame_modals[canonical]
		if existing is Control and is_instance_valid(existing):
			return existing as Control
		_minigame_modals.erase(canonical)
	_try_mount_minigame_modals()
	if _minigame_modals.has(canonical):
		var mounted: Variant = _minigame_modals[canonical]
		if mounted is Control and is_instance_valid(mounted):
			return mounted as Control
	return null


func open_minigame(minigame_id: StringName, config: Dictionary = {}) -> bool:
	var canonical: StringName = _normalize_minigame_id(minigame_id)
	if canonical == &"target_gallery":
		if is_inside_tree() and get_tree() != null:
			var gallery: Node = get_tree().get_first_node_in_group(&"target_gallery_minigame")
			if gallery != null and is_instance_valid(gallery) and gallery.has_method(&"start_session"):
				if is_full_map_open():
					set_full_map(false)
				var player_node: Node = get_tree().get_first_node_in_group(&"player")
				var reposition: bool = bool(config.get("reposition_player", true))
				var res: Variant = (
					gallery.call(&"start_session", player_node, reposition)
					if _method_accepts_arg_count(gallery, &"start_session", 2)
					else (gallery.call(&"start_session", player_node) if _method_accepts_arg_count(gallery, &"start_session", 1) else gallery.call(&"start_session"))
				)
				return true if typeof(res) != TYPE_BOOL else bool(res)
		return false

	var modal: Control = get_minigame_modal(canonical)
	if modal == null:
		return false
	if is_full_map_open():
		set_full_map(false)
	if modal.has_method(&"open_minigame"):
		if _method_accepts_arg_count(modal, &"open_minigame", 1):
			modal.call(&"open_minigame", config)
		else:
			modal.call(&"open_minigame")
	elif modal.has_method(&"open_modal"):
		if _method_accepts_arg_count(modal, &"open_modal", 1):
			modal.call(&"open_modal", config)
		else:
			modal.call(&"open_modal")
	else:
		modal.visible = true
	return true


func open_npc_modal(npc_data: Dictionary) -> bool:
	if _story_ally_modal == null or not is_instance_valid(_story_ally_modal):
		_try_mount_story_ally_modal()
	if _story_ally_modal == null or not is_instance_valid(_story_ally_modal):
		return false
	if is_full_map_open():
		set_full_map(false)
	for mname: StringName in [&"open_npc_modal", &"open_ally_modal", &"open_for_ally", &"open_modal"]:
		if _story_ally_modal.has_method(mname):
			if _method_accepts_arg_count(_story_ally_modal, mname, 1):
				_story_ally_modal.call(mname, npc_data)
			else:
				_story_ally_modal.call(mname)
			return true
	_story_ally_modal.visible = true
	return true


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
	_try_mount_story_ally_modal()
	_try_mount_minigame_modals()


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


func _try_mount_story_ally_modal() -> void:
	if _overlay_slot == null or (_story_ally_modal != null and is_instance_valid(_story_ally_modal)):
		return
	var ctrl: Control = _instantiate_overlay_control_script(STORY_ALLY_MODAL_PATH, "StoryAllyModal")
	if ctrl == null:
		return
	_story_ally_modal = ctrl
	_overlay_slot.add_child(ctrl)
	var cb_open := Callable(self, &"_on_auxiliary_modal_opened")
	for sig_name: StringName in [&"modal_opened", &"ally_modal_opened", &"menu_opened"]:
		if ctrl.has_signal(sig_name) and not ctrl.is_connected(sig_name, cb_open):
			ctrl.connect(sig_name, cb_open)


func _try_mount_minigame_modals() -> void:
	if _overlay_slot == null:
		return
	var cb_open := Callable(self, &"_on_auxiliary_modal_opened")
	for spec: Dictionary in MINIGAME_MODAL_SPECS:
		var mid: StringName = spec["id"] as StringName
		if _minigame_modals.has(mid):
			var ex: Variant = _minigame_modals[mid]
			if ex is Control and is_instance_valid(ex):
				continue
			_minigame_modals.erase(mid)
		var ctrl: Control = _instantiate_overlay_control_script(str(spec["path"]), str(spec["name"]))
		if ctrl == null:
			continue
		_minigame_modals[mid] = ctrl
		_overlay_slot.add_child(ctrl)
		if ctrl.has_signal(&"minigame_opened") and not ctrl.is_connected(&"minigame_opened", cb_open):
			ctrl.connect(&"minigame_opened", cb_open)


func _instantiate_overlay_control_script(script_path: String, node_name: String) -> Control:
	if not ResourceLoader.exists(script_path):
		return null
	var res: Resource = ResourceLoader.load(script_path)
	if not (res is Script):
		return null
	var scr: Script = res as Script
	if not scr.can_instantiate():
		return null
	var inst: Variant = scr.new()
	if not (inst is Control):
		if inst is Node:
			(inst as Node).queue_free()
		return null
	var ctrl: Control = inst as Control
	ctrl.name = node_name
	_apply_full_rect_layout(ctrl)
	ctrl.visible = false
	return ctrl


func _normalize_minigame_id(raw: StringName) -> StringName:
	var low: String = String(raw).strip_edges().to_lower()
	match low:
		"boilerkey_breach", "boilerkey_2fa", "boilerkey", "breach":
			return &"boilerkey_breach"
		"circuit_overclock", "ece2k1_circuit", "circuit", "overclock":
			return &"circuit_overclock"
		"boilermaker_trivia", "trivia", "radio_trivia":
			return &"boilermaker_trivia"
		"target_gallery", "railgun_gallery", "railgun_target_gallery", "gallery":
			return &"target_gallery"
		_:
			return &""


func _disconnect_optional_overlay_signals() -> void:
	if _graphics_menu != null and is_instance_valid(_graphics_menu):
		var cb_gfx := Callable(self, &"_on_graphics_menu_opened")
		if _graphics_menu.has_signal(&"menu_opened") and _graphics_menu.is_connected(&"menu_opened", cb_gfx):
			_graphics_menu.disconnect(&"menu_opened", cb_gfx)
	if _menus_overlay != null and is_instance_valid(_menus_overlay):
		var cb_menus := Callable(self, &"_on_menus_overlay_opened")
		if _menus_overlay.has_signal(&"menu_opened") and _menus_overlay.is_connected(&"menu_opened", cb_menus):
			_menus_overlay.disconnect(&"menu_opened", cb_menus)
	var cb_aux := Callable(self, &"_on_auxiliary_modal_opened")
	if _story_ally_modal != null and is_instance_valid(_story_ally_modal):
		for sig_name: StringName in [&"modal_opened", &"ally_modal_opened", &"menu_opened"]:
			if _story_ally_modal.has_signal(sig_name) and _story_ally_modal.is_connected(sig_name, cb_aux):
				_story_ally_modal.disconnect(sig_name, cb_aux)
	for mid: Variant in _minigame_modals.keys():
		var modal: Variant = _minigame_modals[mid]
		if modal is Node and is_instance_valid(modal):
			var mnode: Node = modal as Node
			if mnode.has_signal(&"minigame_opened") and mnode.is_connected(&"minigame_opened", cb_aux):
				mnode.disconnect(&"minigame_opened", cb_aux)


func _on_graphics_menu_opened() -> void:
	if is_full_map_open():
		set_full_map(false)


func _on_menus_overlay_opened(_tab_name: StringName = &"") -> void:
	if is_full_map_open():
		set_full_map(false)


func _on_auxiliary_modal_opened(_arg: Variant = null) -> void:
	if is_full_map_open():
		set_full_map(false)


func _is_blocking_modal_open() -> bool:
	if _menus_overlay != null and is_instance_valid(_menus_overlay):
		if _menus_overlay.has_method(&"is_any_open") and bool(_menus_overlay.call(&"is_any_open")):
			return true
	if _graphics_menu != null and is_instance_valid(_graphics_menu):
		if _graphics_menu is CanvasItem and (_graphics_menu as CanvasItem).visible:
			return true
	if _story_ally_modal != null and is_instance_valid(_story_ally_modal) and _story_ally_modal.visible:
		return true
	for mid: Variant in _minigame_modals.keys():
		var modal: Variant = _minigame_modals[mid]
		if modal is CanvasItem and is_instance_valid(modal) and (modal as CanvasItem).visible:
			return true
	if is_inside_tree() and get_tree() != null:
		for bnode: Node in get_tree().get_nodes_in_group(&"blocking_ui_modal"):
			if bnode == null or not is_instance_valid(bnode) or bnode.is_queued_for_deletion():
				continue
			if bnode is CanvasItem and (bnode as CanvasItem).visible:
				return true
			if bnode.has_method(&"is_open") and bool(bnode.call(&"is_open")):
				return true
	return false


# ==============================================================================
# EventBus Signal Connections (All 26 Signals, Cleanly Disconnected on Exit)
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
		[&"custom_waypoint_changed", &"_on_custom_waypoint_changed"],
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

	# Dirty-checked integer-second buff timers & active Custom GPS Pin distance (zero string churn)
	var status_strip_dirty: bool = false
	var oc_sec: int = 0
	var oc_pct: int = 25
	var oc_var: Variant = gs.get("weapon_overcharge_timer")
	if (oc_var is float or oc_var is int) and is_finite(float(oc_var)) and float(oc_var) > 0.0:
		oc_sec = maxi(1, int(ceilf(float(oc_var))))
		var ocm_var: Variant = gs.get("weapon_overcharge_multiplier")
		if (ocm_var is float or ocm_var is int) and is_finite(float(ocm_var)) and float(ocm_var) > 1.0:
			oc_pct = clampi(int(roundf((float(ocm_var) - 1.0) * 100.0)), 1, 500)
	if oc_sec != _cached_overcharge_sec or (oc_sec > 0 and oc_pct != _cached_overcharge_pct):
		_cached_overcharge_sec = oc_sec
		_cached_overcharge_pct = oc_pct
		status_strip_dirty = true

	var ram_sec: int = 0
	var ram_pct: int = 50
	var rb_var: Variant = gs.get("cyber_ram_regen_boost_timer")
	if (rb_var is float or rb_var is int) and is_finite(float(rb_var)) and float(rb_var) > 0.0:
		ram_sec = maxi(1, int(ceilf(float(rb_var))))
		var rbm_var: Variant = gs.get("cyber_ram_regen_boost_multiplier")
		if (rbm_var is float or rbm_var is int) and is_finite(float(rbm_var)) and float(rbm_var) > 1.0:
			ram_pct = clampi(int(roundf((float(rbm_var) - 1.0) * 100.0)), 1, 500)
	if ram_sec != _cached_ram_boost_sec or (ram_sec > 0 and ram_pct != _cached_ram_boost_pct):
		_cached_ram_boost_sec = ram_sec
		_cached_ram_boost_pct = ram_pct
		status_strip_dirty = true

	var gs_pin_act_var: Variant = gs.get("custom_waypoint_active")
	if typeof(gs_pin_act_var) == TYPE_BOOL:
		var gs_pin_act: bool = bool(gs_pin_act_var)
		var gs_pin_pos_var: Variant = gs.get("custom_waypoint_pos")
		var gs_pin_pos: Vector3 = gs_pin_pos_var as Vector3 if (gs_pin_pos_var is Vector3 and (gs_pin_pos_var as Vector3).is_finite()) else Vector3.ZERO
		var gs_pin_lbl_var: Variant = gs.get("custom_waypoint_label")
		var gs_pin_lbl: String = str(gs_pin_lbl_var).strip_edges() if gs_pin_lbl_var != null else ""
		if gs_pin_act != _gs_last_pin_active or gs_pin_pos != _gs_last_pin_pos or gs_pin_lbl != _gs_last_pin_label:
			_gs_last_pin_active = gs_pin_act
			_gs_last_pin_pos = gs_pin_pos
			_gs_last_pin_label = gs_pin_lbl
			_cached_custom_pin_active = gs_pin_act
			_cached_custom_pin_pos = gs_pin_pos if gs_pin_act else Vector3.ZERO
			_cached_custom_pin_label = gs_pin_lbl if gs_pin_act else ""
			if not gs_pin_act:
				_cached_custom_pin_dist_m = -1
			status_strip_dirty = true

	if _cached_custom_pin_active and _cached_custom_pin_pos.is_finite():
		var ppos: Vector3 = _get_live_player_world_pos(gs)
		var raw_dist: float = Vector2(ppos.x - _cached_custom_pin_pos.x, ppos.z - _cached_custom_pin_pos.z).length()
		var dist_int: int = maxi(0, int(roundf(raw_dist))) if is_finite(raw_dist) else 0
		if dist_int != _cached_custom_pin_dist_m:
			_cached_custom_pin_dist_m = dist_int
			status_strip_dirty = true

	if status_strip_dirty:
		_refresh_status_strip()


func _get_live_player_world_pos(gs: Node) -> Vector3:
	if not _in_vehicle and is_inside_tree() and get_tree() != null:
		var pnode: Node = get_tree().get_first_node_in_group(&"player")
		if pnode is Node3D and is_instance_valid(pnode):
			var gp: Vector3 = (pnode as Node3D).global_position
			if gp.is_finite():
				return gp
	if gs != null:
		var gsp: Variant = gs.get("player_position")
		if gsp is Vector3 and (gsp as Vector3).is_finite():
			return gsp as Vector3
	return SchemasScript.POS_BHEE_SPAWN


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
	# 3-star Amber shimmer & 4-star/5-star Academic Probation Crimson pulse.
	if _heat_stars >= 3 and not _star_labels.is_empty():
		var speed: float = 4.2 if _heat_stars == 3 else (6.5 + float(_heat_stars - 4) * 2.5)
		var p: float = 0.5 + 0.5 * sin(_pulse_time * speed)
		var pulse_col: Color = COLOR_AMBER.lerp(COLOR_GOLD_BRIGHT, p * 0.42) if _heat_stars == 3 else COLOR_CRIMSON.lerp(COLOR_AMBER, p * 0.45)
		for i: int in range(mini(_heat_stars, _star_labels.size())):
			if i < _star_icons.size() and _star_icons[i] != null and _star_icons[i].visible:
				_star_icons[i].modulate = pulse_col
			else:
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
	var low_hp: bool = (safe_cur / safe_max) <= 0.30

	if _hp_bar != null:
		_hp_bar.min_value = 0.0
		_hp_bar.max_value = safe_max
		_hp_bar.value = safe_cur
		var hp_col: Color = COLOR_CRIMSON if low_hp else COLOR_GOLD_BRIGHT
		_set_bar_fill_color(_hp_bar, hp_col)
		_queue_bar_overlay_redraw(_hp_bar, hp_col)
	if _hp_icon_rect != null:
		_hp_icon_rect.modulate = COLOR_CRIMSON if low_hp else COLOR_GOLD_BRIGHT
	if _hp_title_lbl != null:
		_hp_title_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON if low_hp else COLOR_GOLD_BRIGHT)
	if _hp_val_lbl != null:
		_hp_val_lbl.text = "%d / %d" % [int(round(safe_cur)), int(round(safe_max))]
		_hp_val_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON if low_hp else COLOR_TEXT)

	if _armor_bar != null:
		_armor_bar.min_value = 0.0
		_armor_bar.max_value = safe_armor_max
		_armor_bar.value = safe_armor
		_queue_bar_overlay_redraw(_armor_bar, COLOR_CYAN)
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
	_apply_hack_mode_visuals(active)
	if _crosshair != null:
		_crosshair.queue_redraw()


func _apply_hack_mode_visuals(active: bool) -> void:
	var target_accent: Color = COLOR_CYAN if active else COLOR_OLD_GOLD
	var target_pulse: float = 1.8 if active else 0.0
	var border_alpha: float = 0.88 if active else 0.80
	_update_glass_accent(_vitals_panel, target_accent, border_alpha, target_pulse)
	_update_glass_accent(_weapon_panel, target_accent, border_alpha, target_pulse)
	_update_glass_accent(_objective_panel, target_accent, border_alpha, target_pulse)

	var div_col := Color(target_accent.r, target_accent.g, target_accent.b, 0.34 if active else 0.24)
	for d: ColorRect in _vitals_dividers:
		if d != null:
			d.color = div_col
	for d: ColorRect in _objective_dividers:
		if d != null:
			d.color = div_col
	if _weapon_divider != null:
		_weapon_divider.color = div_col
	if _weapon_ammo_divider != null:
		_weapon_ammo_divider.color = div_col

	if _mission_title_lbl != null:
		_mission_title_lbl.add_theme_color_override(&"font_color", COLOR_CYAN if active else COLOR_GOLD_BRIGHT)
	if _weapon_name_lbl != null:
		_weapon_name_lbl.add_theme_color_override(&"font_color", COLOR_CYAN if active else COLOR_GOLD_BRIGHT)
	if _weapon_icon_rect != null:
		_weapon_icon_rect.modulate = COLOR_CYAN if active else COLOR_GOLD_BRIGHT

	if _visor_badge_lbl != null:
		_visor_badge_lbl.text = "[TAB] VISOR ACTIVE" if active else "[TAB] VISOR"
		_visor_badge_lbl.add_theme_color_override(&"font_color", COLOR_CYAN if active else COLOR_OLD_GOLD)
		if active and _visor_badge_active_style != null:
			_visor_badge_lbl.add_theme_stylebox_override(&"normal", _visor_badge_active_style)
			_visor_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			if _visor_badge_lbl.has_theme_stylebox_override(&"normal"):
				_visor_badge_lbl.remove_theme_stylebox_override(&"normal")
			_visor_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_refresh_quickhack_slots()
	_refresh_weapon_slot_badges()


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
	if _tachometer_gauge != null:
		_tachometer_gauge.queue_redraw()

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
	_cached_rpm_norm = safe_rpm

	if _speedo_panel != null:
		if _in_vehicle or safe_speed > 0.5:
			_speedo_panel.visible = true
	if _speed_val_lbl != null:
		_speed_val_lbl.text = "%02d" % int(round(safe_speed))
	if _gear_badge_lbl != null:
		_gear_badge_lbl.text = gear_str
		var gear_col: Color = COLOR_CRIMSON if gear < 0 else COLOR_GOLD_BRIGHT
		_gear_badge_lbl.add_theme_color_override(&"font_color", gear_col)
		if _gear_badge_style != null:
			_gear_badge_style.border_color = COLOR_CRIMSON if gear < 0 else COLOR_CYAN
	if _tachometer_gauge != null:
		_tachometer_gauge.queue_redraw()
	if _rpm_bar != null:
		_rpm_bar.min_value = 0.0
		_rpm_bar.max_value = 100.0
		_rpm_bar.value = safe_rpm * 100.0
		var rpm_col: Color = COLOR_CRIMSON if safe_rpm >= 0.85 else COLOR_GOLD_BRIGHT
		_set_bar_fill_color(_rpm_bar, rpm_col)
		_queue_bar_overlay_redraw(_rpm_bar, rpm_col)
	if _hull_bar != null:
		_hull_bar.min_value = 0.0
		_hull_bar.max_value = 100.0
		_hull_bar.value = safe_hull * 100.0
		var hull_col: Color = COLOR_CRIMSON if safe_hull <= 0.30 else COLOR_CYAN
		_set_bar_fill_color(_hull_bar, hull_col)
		_queue_bar_overlay_redraw(_hull_bar, hull_col)


func _on_vehicle_camera_mode_changed(is_third_person: bool) -> void:
	if _cam_badge_lbl != null:
		_cam_badge_lbl.text = "[V] CHASE CAM" if is_third_person else "[V] COCKPIT CAM"
		_cam_badge_lbl.add_theme_color_override(&"font_color", COLOR_CYAN if is_third_person else COLOR_GOLD_BRIGHT)


func _on_heat_level_changed(stars: int, heat_score: float) -> void:
	var safe_stars: int = clampi(stars, 0, 5)
	var _safe_score: float = _safe_clamped(heat_score, 0.0, SchemasScript.HEAT_MAX_SCORE, 0.0)
	_heat_stars = safe_stars

	var active_col: Color = COLOR_OLD_GOLD
	var glass_accent: Color = COLOR_OLD_GOLD
	var glass_pulse: float = 0.0
	if safe_stars >= 4:
		active_col = COLOR_CRIMSON
		glass_accent = COLOR_CRIMSON
		glass_pulse = 3.2
	elif safe_stars == 3:
		active_col = COLOR_AMBER
		glass_accent = COLOR_AMBER
		glass_pulse = 1.4
	elif safe_stars >= 1:
		active_col = COLOR_GOLD_BRIGHT
		glass_accent = COLOR_GOLD_BRIGHT
		glass_pulse = 0.0

	var dim_col := Color(0.42, 0.47, 0.56, 0.42)
	var tex_filled: Texture2D = _get_icon(&"star_filled")
	var tex_empty: Texture2D = _get_icon(&"star_empty")
	var use_icons: bool = (tex_filled != null and tex_empty != null)

	for i: int in range(_star_labels.size()):
		var lit: bool = i < safe_stars
		var sl: Label = _star_labels[i]
		var icon_rect: TextureRect = _star_icons[i] if i < _star_icons.size() else null
		if use_icons and icon_rect != null:
			sl.text = ""
			icon_rect.visible = true
			icon_rect.texture = tex_filled if lit else tex_empty
			icon_rect.modulate = active_col if lit else dim_col
		else:
			if icon_rect != null:
				icon_rect.visible = false
			sl.text = "★" if lit else "☆"
			sl.add_theme_color_override(&"font_color", active_col if lit else dim_col)

	_update_glass_accent(_heat_panel, glass_accent, 0.84 if safe_stars >= 3 else 0.78, glass_pulse)
	if _heat_divider != null:
		_heat_divider.color = Color(glass_accent.r, glass_accent.g, glass_accent.b, 0.42)

	if _heat_tier_lbl != null:
		_heat_tier_lbl.text = SchemasScript.heat_stars_to_title(safe_stars)
		_heat_tier_lbl.add_theme_color_override(&"font_color", active_col if safe_stars > 0 else COLOR_TEXT_MUTED)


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
		_queue_bar_overlay_redraw(_lock_bar, COLOR_CRIMSON)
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
	if not is_finite(hp):
		return
	var alive: bool = hp > 0.0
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
		var phase_col: Color = COLOR_GOLD_BRIGHT if safe_phase == 1 else (COLOR_AMBER if safe_phase == 2 else COLOR_CRIMSON)
		_boss_phase_lbl.add_theme_color_override(&"font_color", phase_col)
		if _boss_phase_style != null:
			_boss_phase_style.border_color = phase_col
	if _boss_shield_bar != null:
		_boss_shield_bar.min_value = 0.0
		_boss_shield_bar.max_value = safe_max_shld
		_boss_shield_bar.value = safe_shld
		_queue_bar_overlay_redraw(_boss_shield_bar, COLOR_CYAN)
	if _boss_hp_bar != null:
		_boss_hp_bar.min_value = 0.0
		_boss_hp_bar.max_value = safe_max_hp
		_boss_hp_bar.value = safe_hp
		_queue_bar_overlay_redraw(_boss_hp_bar, COLOR_CRIMSON)
	if _boss_hp_val_lbl != null:
		_boss_hp_val_lbl.text = "HP %d / %d | SHIELD %d" % [int(round(safe_hp)), int(round(safe_max_hp)), int(round(safe_shld))]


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
		var formatted_key: String = "[E]"
		if not clean_key.is_empty():
			formatted_key = clean_key.to_upper() if clean_key.begins_with("[") else ("[%s]" % clean_key.to_upper())
		if _prompt_key_lbl != null:
			_prompt_key_lbl.text = formatted_key
			var key_w: float = 56.0 if formatted_key.length() <= 4 else clampf(float(formatted_key.length()) * 11.5 + 14.0, 56.0, 92.0)
			_prompt_key_lbl.offset_left = 12.0
			_prompt_key_lbl.offset_right = 12.0 + key_w
			if _prompt_action_lbl != null:
				_prompt_action_lbl.offset_left = 12.0 + key_w + 10.0
		if _prompt_action_lbl != null:
			_prompt_action_lbl.text = clean_label


func _on_custom_waypoint_changed(active: bool, world_pos: Vector3, label: String) -> void:
	# Strictly separate from _objective_lbl so mission objective text (t3_25) stays untouched!
	var is_valid_pin: bool = active and world_pos.is_finite()
	var clean_lbl: String = label.strip_edges()
	_cached_custom_pin_active = is_valid_pin
	_cached_custom_pin_pos = world_pos if is_valid_pin else Vector3.ZERO
	_cached_custom_pin_label = clean_lbl if is_valid_pin else ""
	if is_valid_pin:
		var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
		var ppos: Vector3 = _get_live_player_world_pos(gs)
		var raw_dist: float = Vector2(ppos.x - world_pos.x, ppos.z - world_pos.z).length()
		_cached_custom_pin_dist_m = maxi(0, int(roundf(raw_dist))) if is_finite(raw_dist) else 0
		var display_lbl: String = clean_lbl if not clean_lbl.is_empty() else "CAMPUS PIN"
		_show_status_toast("GPS PINNED: %s" % display_lbl, 3.0)
	else:
		_cached_custom_pin_dist_m = -1
		_refresh_status_strip()


# ==============================================================================
# Widget Refresh & Custom Tactical Drawing (RAM, Quickhacks, Tachometer, Crosshair)
# ==============================================================================

func _rebuild_ram_segments(count: int) -> void:
	if _ram_segments_row == null:
		return
	for child: Node in _ram_segments_row.get_children():
		_ram_segments_row.remove_child(child)
		child.queue_free()
	_ram_cells.clear()
	for i: int in range(count):
		var cell := Panel.new()
		cell.name = "RAMCell_%d" % i
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.clip_contents = true
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var cell_style: StyleBoxFlat = _make_chamfered_stylebox(
			COLOR_SURFACE_WELL,
			Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.35),
			1,
			1,
			3,
			0.0,
			0.0
		)
		cell.add_theme_stylebox_override(&"panel", cell_style)

		var fill := ColorRect.new()
		fill.name = "Fill"
		fill.anchor_left = 0.0
		fill.anchor_top = 0.0
		fill.anchor_right = 1.0
		fill.anchor_bottom = 1.0
		fill.offset_left = 1.0
		fill.offset_top = 1.0
		fill.offset_right = -1.0
		fill.offset_bottom = -1.0
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.color = COLOR_CYAN
		cell.add_child(fill)

		var sheen := ColorRect.new()
		sheen.name = "TopSheen"
		sheen.anchor_left = 0.0
		sheen.anchor_top = 0.0
		sheen.anchor_right = 1.0
		sheen.anchor_bottom = 0.0
		sheen.offset_left = 1.0
		sheen.offset_top = 1.0
		sheen.offset_right = -1.0
		sheen.offset_bottom = 3.0
		sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sheen.color = Color(0.84, 0.98, 1.0, 0.55)
		cell.add_child(sheen)

		_ram_segments_row.add_child(cell)
		_ram_cells.append({
			"panel": cell,
			"style": cell_style,
			"fill": fill,
			"sheen": sheen,
		})


func _update_ram_segment_fills(current_ram: float) -> void:
	for i: int in range(_ram_cells.size()):
		var entry: Dictionary = _ram_cells[i]
		var style: StyleBoxFlat = entry["style"] as StyleBoxFlat
		var fill: ColorRect = entry["fill"] as ColorRect
		var sheen: ColorRect = entry["sheen"] as ColorRect
		var fill_frac: float = clampf(current_ram - float(i), 0.0, 1.0)
		if fill_frac >= 0.99:
			style.bg_color = Color(0.06, 0.16, 0.22, 0.95)
			style.border_color = Color(0.70, 0.96, 1.0, 0.92)
			fill.visible = true
			fill.anchor_right = 1.0
			fill.color = COLOR_CYAN
			sheen.visible = true
		elif fill_frac > 0.05:
			style.bg_color = COLOR_SURFACE_WELL
			style.border_color = Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.55)
			fill.visible = true
			fill.anchor_right = fill_frac
			fill.color = Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.50 + fill_frac * 0.42)
			sheen.visible = false
		else:
			style.bg_color = COLOR_SURFACE_WELL
			style.border_color = Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.20)
			fill.visible = false
			sheen.visible = false


func _build_quickhack_slots() -> void:
	if _quickhack_bar == null:
		return
	for child: Node in _quickhack_bar.get_children():
		child.queue_free()
	_quickhack_slots.clear()

	for meta: Dictionary in QUICKHACK_META:
		var hid: StringName = meta["id"] as StringName
		var slot := Panel.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot.clip_contents = true
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var style: StyleBoxFlat = _make_chamfered_stylebox(COLOR_SURFACE_WELL, COLOR_OLD_GOLD, 1, 2, 6, 0.0, 0.0)
		slot.add_theme_stylebox_override(&"panel", style)

		var top_glow := ColorRect.new()
		top_glow.name = "ActiveTopGlow"
		top_glow.anchor_left = 0.0
		top_glow.anchor_top = 0.0
		top_glow.anchor_right = 1.0
		top_glow.anchor_bottom = 0.0
		top_glow.offset_left = 4.0
		top_glow.offset_top = 1.0
		top_glow.offset_right = -4.0
		top_glow.offset_bottom = 3.0
		top_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_glow.visible = false
		slot.add_child(top_glow)

		var icon_tex: Texture2D = _get_icon(hid)
		var icon_rect := TextureRect.new()
		icon_rect.name = "HackIcon"
		icon_rect.anchor_left = 0.5
		icon_rect.anchor_top = 0.0
		icon_rect.anchor_right = 0.5
		icon_rect.anchor_bottom = 0.0
		icon_rect.offset_left = -12.0
		icon_rect.offset_top = 7.0
		icon_rect.offset_right = 12.0
		icon_rect.offset_bottom = 31.0
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.texture = icon_tex
		icon_rect.visible = (icon_tex != null)
		slot.add_child(icon_rect)

		var name_lbl := Label.new()
		name_lbl.anchor_left = 0.0
		name_lbl.anchor_top = 0.0
		name_lbl.anchor_right = 1.0
		name_lbl.anchor_bottom = 0.0
		name_lbl.offset_left = 4.0
		name_lbl.offset_top = 34.0 if icon_tex != null else 14.0
		name_lbl.offset_right = -4.0
		name_lbl.offset_bottom = 54.0 if icon_tex != null else 42.0
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.text = String(meta["short"])
		_style_label(name_lbl, &"display_semibold", 10, COLOR_TEXT)
		slot.add_child(name_lbl)

		var cost_lbl := Label.new()
		cost_lbl.anchor_left = 0.0
		cost_lbl.anchor_top = 0.0
		cost_lbl.anchor_right = 1.0
		cost_lbl.anchor_bottom = 1.0
		cost_lbl.offset_left = 6.0
		cost_lbl.offset_top = 55.0 if icon_tex != null else 46.0
		cost_lbl.offset_right = -6.0
		cost_lbl.offset_bottom = -6.0
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cost_lbl.clip_text = true
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_lbl.text = "%.0f RAM" % float(meta["cost"])
		var cost_pill_style: StyleBoxFlat = _make_chamfered_stylebox(
			Color(0.03, 0.06, 0.10, 0.88),
			Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.35),
			1,
			1,
			3,
			2.0,
			1.0
		)
		cost_lbl.add_theme_stylebox_override(&"normal", cost_pill_style)
		_style_label(cost_lbl, &"mono_bold", 10, COLOR_CYAN)
		slot.add_child(cost_lbl)

		_quickhack_bar.add_child(slot)
		_quickhack_slots.append({
			"id": hid,
			"cost": float(meta["cost"]),
			"color": meta["color"],
			"panel": slot,
			"style": style,
			"top_glow": top_glow,
			"icon_rect": icon_rect,
			"name_lbl": name_lbl,
			"cost_lbl": cost_lbl,
			"cost_pill_style": cost_pill_style,
		})


func _refresh_quickhack_slots() -> void:
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	for entry: Dictionary in _quickhack_slots:
		var hid: StringName = entry["id"] as StringName
		var cost: float = float(entry["cost"])
		var accent: Color = entry["color"] as Color
		var style: StyleBoxFlat = entry["style"] as StyleBoxFlat
		var top_glow: ColorRect = entry["top_glow"] as ColorRect
		var icon_rect: TextureRect = entry["icon_rect"] as TextureRect
		var name_lbl: Label = entry["name_lbl"] as Label
		var cost_lbl: Label = entry["cost_lbl"] as Label
		var cost_pill_style: StyleBoxFlat = entry["cost_pill_style"] as StyleBoxFlat

		var unlocked: bool = true
		if gs != null and gs.has_method(&"has_quickhack"):
			unlocked = bool(gs.call(&"has_quickhack", hid))
		var affordable: bool = (_current_ram + 0.001 >= cost)
		var is_active: bool = (hid == _active_hack_id)

		if not unlocked:
			style.bg_color = Color(0.025, 0.038, 0.058, 0.56)
			style.border_color = Color(0.28, 0.32, 0.38, 0.35)
			style.border_width_left = 1
			top_glow.visible = false
			if icon_rect != null:
				icon_rect.modulate = Color(0.38, 0.42, 0.48, 0.38)
			name_lbl.add_theme_color_override(&"font_color", Color(0.42, 0.46, 0.52, 0.65))
			cost_lbl.text = "LOCKED"
			cost_lbl.add_theme_color_override(&"font_color", Color(0.45, 0.48, 0.54, 0.60))
			cost_pill_style.bg_color = Color(0.03, 0.04, 0.06, 0.55)
			cost_pill_style.border_color = Color(0.26, 0.30, 0.36, 0.30)
		elif is_active:
			var active_border: Color = COLOR_CRIMSON if not affordable else (COLOR_CYAN if _hack_mode_active else COLOR_CYAN.lerp(accent, 0.35))
			style.bg_color = Color(active_border.r * 0.16, active_border.g * 0.20, active_border.b * 0.24, 0.92)
			style.border_color = active_border
			style.border_width_left = 3
			top_glow.visible = true
			top_glow.color = active_border
			if icon_rect != null:
				icon_rect.modulate = COLOR_CYAN if affordable else COLOR_CRIMSON
			name_lbl.add_theme_color_override(&"font_color", COLOR_TEXT)
			cost_lbl.text = "[Q] %.0fR" % cost
			cost_lbl.add_theme_color_override(&"font_color", COLOR_CYAN if affordable else COLOR_CRIMSON)
			cost_pill_style.bg_color = Color(active_border.r * 0.22, active_border.g * 0.22, active_border.b * 0.24, 0.90)
			cost_pill_style.border_color = Color(active_border.r, active_border.g, active_border.b, 0.85)
		else:
			style.bg_color = COLOR_SURFACE_WELL
			style.border_color = Color(accent.r, accent.g, accent.b, 0.46 if affordable else 0.22)
			style.border_width_left = 2
			top_glow.visible = false
			if icon_rect != null:
				icon_rect.modulate = Color(accent.r, accent.g, accent.b, 0.82 if affordable else 0.36)
			name_lbl.add_theme_color_override(&"font_color", COLOR_OLD_GOLD if affordable else COLOR_TEXT_MUTED)
			cost_lbl.text = "%.0f RAM" % cost
			cost_lbl.add_theme_color_override(&"font_color", COLOR_CYAN if affordable else Color(0.75, 0.36, 0.40, 0.85))
			cost_pill_style.bg_color = Color(0.03, 0.05, 0.08, 0.82)
			cost_pill_style.border_color = Color(accent.r, accent.g, accent.b, 0.32 if affordable else 0.18)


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
		var style: StyleBoxFlat = _make_chamfered_stylebox(COLOR_SURFACE_WELL, COLOR_OLD_GOLD, 1, 2, 4, 0.0, 0.0)
		badge.add_theme_stylebox_override(&"panel", style)

		var lbl := Label.new()
		lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lbl.offset_bottom = -2.0
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.text = String(meta["tag"])
		_style_label(lbl, &"display_semibold", 11, COLOR_OLD_GOLD)
		badge.add_child(lbl)

		var underline := ColorRect.new()
		underline.name = "ActiveUnderline"
		underline.anchor_left = 0.0
		underline.anchor_top = 1.0
		underline.anchor_right = 1.0
		underline.anchor_bottom = 1.0
		underline.offset_left = 3.0
		underline.offset_top = -2.0
		underline.offset_right = -3.0
		underline.offset_bottom = 0.0
		underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		underline.color = COLOR_GOLD_BRIGHT
		underline.visible = false
		badge.add_child(underline)

		_weapon_slots_row.add_child(badge)
		_weapon_slot_badges.append({
			"id": meta["id"],
			"style": style,
			"label": lbl,
			"underline": underline,
		})


func _refresh_weapon_slot_badges() -> void:
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	var active_accent: Color = COLOR_CYAN if _hack_mode_active else COLOR_GOLD_BRIGHT
	for entry: Dictionary in _weapon_slot_badges:
		var wid: StringName = entry["id"] as StringName
		var style: StyleBoxFlat = entry["style"] as StyleBoxFlat
		var lbl: Label = entry["label"] as Label
		var underline: ColorRect = entry["underline"] as ColorRect
		var unlocked: bool = true
		if gs != null and gs.has_method(&"has_weapon"):
			unlocked = bool(gs.call(&"has_weapon", wid))
		var is_active: bool = (wid == _active_weapon_id)
		if is_active:
			style.bg_color = Color(active_accent.r * 0.20, active_accent.g * 0.18, active_accent.b * 0.12, 0.92)
			style.border_color = active_accent
			style.border_width_left = 3
			lbl.add_theme_color_override(&"font_color", COLOR_TEXT)
			underline.visible = true
			underline.color = active_accent
		elif unlocked:
			style.bg_color = COLOR_SURFACE_WELL
			style.border_color = Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.42)
			style.border_width_left = 1
			lbl.add_theme_color_override(&"font_color", COLOR_OLD_GOLD)
			underline.visible = false
		else:
			style.bg_color = Color(0.025, 0.036, 0.055, 0.48)
			style.border_color = Color(0.25, 0.28, 0.34, 0.32)
			style.border_width_left = 1
			lbl.add_theme_color_override(&"font_color", Color(0.40, 0.44, 0.50, 0.55))
			underline.visible = false


func _refresh_weapon_header() -> void:
	if _weapon_name_lbl != null:
		_weapon_name_lbl.text = _lookup_weapon_name(_active_weapon_id).to_upper()
	if _weapon_icon_rect != null:
		var tex: Texture2D = _get_icon(_active_weapon_id)
		_weapon_icon_rect.texture = tex
		_weapon_icon_rect.visible = (tex != null)
		_weapon_icon_rect.modulate = COLOR_CYAN if _hack_mode_active else COLOR_GOLD_BRIGHT
	if _weapon_ammo_divider != null and _weapon_icon_rect != null:
		_weapon_ammo_divider.visible = _weapon_icon_rect.visible


func _update_ammo_labels(mag: int, reserve: int) -> void:
	if _ammo_mag_lbl != null:
		_ammo_mag_lbl.text = "%02d" % mag
		_ammo_mag_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON if mag == 0 else COLOR_TEXT)
	if _ammo_res_lbl != null:
		_ammo_res_lbl.text = "%03d" % reserve


func _refresh_grenade_label(grenade_id: StringName, count: int) -> void:
	var is_thermite: bool = (grenade_id == SchemasScript.GRENADE_THERMITE)
	var gname: String = "THERMITE" if is_thermite else "EMP"
	var gcol: Color = COLOR_GOLD_BRIGHT if is_thermite else COLOR_CYAN
	var active_col: Color = gcol if count > 0 else COLOR_TEXT_MUTED
	var has_icon: bool = false
	if _grenade_icon_rect != null:
		var gtex: Texture2D = _get_icon(&"grenade_thermite" if is_thermite else &"grenade_emp")
		_grenade_icon_rect.texture = gtex
		has_icon = (gtex != null)
		_grenade_icon_rect.visible = has_icon
		_grenade_icon_rect.modulate = active_col
	if _grenade_lbl != null:
		_grenade_lbl.offset_left = 36.0 if has_icon else 14.0
		_grenade_lbl.text = "[G] %s x%d  [X] SWAP  |  [R] RELOAD" % [gname, maxi(0, count)]
		_grenade_lbl.add_theme_color_override(&"font_color", active_col)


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
	if _cached_overcharge_sec > 0:
		tags.append("OVERCHARGE +%d%% (%ds)" % [_cached_overcharge_pct, _cached_overcharge_sec])
	if _cached_ram_boost_sec > 0:
		tags.append("RAM BOOST +%d%% (%ds)" % [_cached_ram_boost_pct, _cached_ram_boost_sec])
	if _cached_custom_pin_active:
		var pin_txt: String = _cached_custom_pin_label if not _cached_custom_pin_label.is_empty() else "GPS"
		if pin_txt.length() > 18:
			pin_txt = pin_txt.substr(0, 17) + "."
		tags.append("PIN: %s (%dm)" % [pin_txt, maxi(0, _cached_custom_pin_dist_m)])
	if _cached_in_tunnels:
		tags.append("STEAM TUNNELS (-12m RF SHIELD)")
	if _cached_in_cryo:
		tags.append("CRYO-FOG STEALTH")
	if tags.is_empty():
		_status_strip_lbl.text = "SECTOR: WEST LAFAYETTE"
		_status_strip_lbl.add_theme_color_override(&"font_color", COLOR_OLD_GOLD)
	else:
		_status_strip_lbl.text = " // ".join(tags)
		var strip_col: Color = COLOR_GOLD_BRIGHT if _cached_overcharge_sec > 0 else COLOR_CYAN
		_status_strip_lbl.add_theme_color_override(&"font_color", strip_col)


func _draw_crosshair() -> void:
	if _crosshair == null:
		return
	var center: Vector2 = _crosshair.size * 0.5
	var gap: float = 4.5 + _crosshair_bloom
	var tick_len: float = 6.5
	var primary_col: Color = COLOR_CYAN if _hack_mode_active else COLOR_TEXT
	var outline_col := Color(0.0, 0.0, 0.0, 0.78)

	# Precision center dot.
	_crosshair.draw_circle(center, 2.0, outline_col)
	_crosshair.draw_circle(center, 1.15, COLOR_CYAN if _hack_mode_active else COLOR_GOLD_BRIGHT)

	# Ultra-crisp precision 4-tick tactical reticle with dark halo outline.
	var dirs: Array[Vector2] = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
	for d: Vector2 in dirs:
		var p0: Vector2 = center + d * gap
		var p1: Vector2 = center + d * (gap + tick_len)
		_crosshair.draw_line(p0, p1, outline_col, 2.8)
		_crosshair.draw_line(p0, p1, primary_col, 1.35)
		# Crisp fine outer taper needle tip.
		var p2: Vector2 = center + d * (gap + tick_len + 2.0)
		_crosshair.draw_line(p1, p2, Color(primary_col.r, primary_col.g, primary_col.b, 0.45), 1.0)

	# Cyan FPGA corner brackets + subtle rangefinder pips in Hack Visor mode.
	if _hack_mode_active:
		var r: float = 16.5
		var b: float = 5.5
		var b_col: Color = COLOR_GOLD_BRIGHT if _hack_flash_timer > 0.0 else COLOR_CYAN
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var corner: Vector2 = center + Vector2(sx * r, sy * r)
				_crosshair.draw_line(corner, corner + Vector2(-sx * b, 0.0), outline_col, 2.8)
				_crosshair.draw_line(corner, corner + Vector2(0.0, -sy * b), outline_col, 2.8)
				_crosshair.draw_line(corner, corner + Vector2(-sx * b, 0.0), b_col, 1.5)
				_crosshair.draw_line(corner, corner + Vector2(0.0, -sy * b), b_col, 1.5)

		# Subtle horizontal & vertical cyan optical rangefinder pips.
		var pip_col := Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.68)
		for sx: float in [-1.0, 1.0]:
			var x_inner: float = center.x + sx * (gap + 3.2)
			var x_outer: float = center.x + sx * (gap + 8.8)
			_crosshair.draw_line(Vector2(x_inner, center.y - 2.0), Vector2(x_inner, center.y + 2.0), pip_col, 1.0)
			_crosshair.draw_circle(Vector2(x_outer, center.y + 4.0), 1.0, pip_col)
			_crosshair.draw_circle(Vector2(x_outer, center.y - 4.0), 1.0, pip_col)
		for sy: float in [-1.0, 1.0]:
			var y_tick: float = center.y + sy * (gap + 9.2)
			_crosshair.draw_line(Vector2(center.x - 2.5, y_tick), Vector2(center.x + 2.5, y_tick), Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.55), 1.0)

	# Brief Crimson/Gold diagonal kill-confirm ticks on enemy_eliminated.
	if _kill_confirm_timer > 0.0:
		var a: float = clampf(_kill_confirm_timer / 0.28, 0.0, 1.0)
		var k_col := Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, a)
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var diag := Vector2(sx, sy).normalized()
				_crosshair.draw_line(center + diag * 4.0, center + diag * 11.0, k_col, 2.0)


func _draw_tachometer_gauge() -> void:
	if _tachometer_gauge == null:
		return
	var sz: Vector2 = _tachometer_gauge.size
	if sz.x < 32.0 or sz.y < 24.0:
		return

	var rpm: float = _safe_clamped(_cached_rpm_norm, 0.0, 1.0, 0.0)
	var center := Vector2(sz.x * 0.5, sz.y - 10.0)
	var r_out: float = minf(sz.x * 0.42, sz.y - 14.0)
	var r_in: float = maxf(10.0, r_out - 9.5)
	var start_deg: float = 176.0
	var end_deg: float = 364.0
	var seg_count: int = 18
	var seg_span_deg: float = (end_deg - start_deg) / float(seg_count)
	var gap_deg: float = 2.0

	# Inner reference track arc + scale ticks.
	_tachometer_gauge.draw_arc(
		center,
		r_in - 3.5,
		deg_to_rad(start_deg),
		deg_to_rad(end_deg),
		28,
		Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.22),
		1.0,
		true
	)

	var lit_count: int = int(floor(rpm * float(seg_count) + 0.001))
	var active_tip_ang: float = deg_to_rad(lerpf(start_deg, end_deg, rpm))

	for i: int in range(seg_count):
		var a0: float = deg_to_rad(start_deg + float(i) * seg_span_deg + gap_deg * 0.5)
		var a1: float = deg_to_rad(start_deg + float(i + 1) * seg_span_deg - gap_deg * 0.5)
		var poly := PackedVector2Array([
			center + Vector2(cos(a0), sin(a0)) * r_in,
			center + Vector2(cos(a0), sin(a0)) * r_out,
			center + Vector2(cos(a1), sin(a1)) * r_out,
			center + Vector2(cos(a1), sin(a1)) * r_in,
		])

		var is_redline: bool = (i >= 15)
		var is_gold_zone: bool = (i >= 11 and i < 15)
		var col: Color
		if i < lit_count:
			if is_redline:
				col = COLOR_CRIMSON
			elif is_gold_zone:
				col = COLOR_GOLD_BRIGHT
			else:
				col = COLOR_CYAN
		else:
			if is_redline:
				col = Color(0.32, 0.09, 0.12, 0.62)
			else:
				col = Color(0.09, 0.14, 0.22, 0.76)

		_tachometer_gauge.draw_colored_polygon(poly, col)

		if i % 3 == 0:
			var tick_a: float = deg_to_rad(start_deg + float(i) * seg_span_deg)
			_tachometer_gauge.draw_line(
				center + Vector2(cos(tick_a), sin(tick_a)) * (r_in - 5.5),
				center + Vector2(cos(tick_a), sin(tick_a)) * (r_in - 2.0),
				Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.45),
				1.0,
				true
			)

	# Glowing active RPM needle pip along outer rim.
	var tip_col: Color = COLOR_CRIMSON if rpm >= 0.84 else (COLOR_GOLD_BRIGHT if rpm >= 0.60 else COLOR_CYAN)
	var pip_p0: Vector2 = center + Vector2(cos(active_tip_ang), sin(active_tip_ang)) * (r_in - 2.0)
	var pip_p1: Vector2 = center + Vector2(cos(active_tip_ang), sin(active_tip_ang)) * (r_out + 2.5)
	_tachometer_gauge.draw_line(pip_p0, pip_p1, Color(1.0, 0.98, 0.92, 0.92), 1.8, true)
	_tachometer_gauge.draw_circle(pip_p1, 1.8, tip_col)

	# Compact numeric RPM readout tucked under the dial arch.
	var dial_font: Font = _get_font(&"mono_bold")
	if dial_font != null:
		var rpm_k: float = rpm * 8.0
		var rpm_txt: String = "%.1fk" % rpm_k
		_tachometer_gauge.draw_string(
			dial_font,
			Vector2(center.x - 18.0, center.y + 3.0),
			rpm_txt,
			HORIZONTAL_ALIGNMENT_CENTER,
			36.0,
			10,
			tip_col
		)


func _attach_bar_tick_overlays() -> void:
	_attach_single_bar_overlay(_hp_bar, 10, COLOR_GOLD_BRIGHT, false)
	_attach_single_bar_overlay(_armor_bar, 10, COLOR_CYAN, false)
	_attach_single_bar_overlay(_rpm_bar, 10, COLOR_GOLD_BRIGHT, false)
	_attach_single_bar_overlay(_hull_bar, 10, COLOR_CYAN, false)
	_attach_single_bar_overlay(_lock_bar, 10, COLOR_CRIMSON, false)
	_attach_single_bar_overlay(_boss_shield_bar, 10, COLOR_CYAN, false)
	_attach_single_bar_overlay(_boss_hp_bar, 12, COLOR_CRIMSON, true)


func _attach_single_bar_overlay(bar: ProgressBar, segments: int, leading_col: Color, is_boss_hp: bool) -> void:
	if bar == null:
		return
	var existing_ov: Control = bar.get_node_or_null("TickOverlay") as Control
	if existing_ov != null:
		return
	var ov := Control.new()
	ov.name = "TickOverlay"
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.clip_contents = true
	bar.add_child(ov)
	var cb := Callable(self, &"_draw_bar_overlay").bind(bar)
	ov.draw.connect(cb)
	_bar_overlays[bar] = {
		"overlay": ov,
		"callable": cb,
		"segments": segments,
		"color": leading_col,
		"is_boss_hp": is_boss_hp,
	}
	ov.queue_redraw()


func _queue_bar_overlay_redraw(bar: ProgressBar, leading_col: Color) -> void:
	if bar == null or not _bar_overlays.has(bar):
		return
	var info: Dictionary = _bar_overlays[bar] as Dictionary
	info["color"] = leading_col
	var ov: Control = info.get("overlay", null) as Control
	if ov != null and is_instance_valid(ov):
		ov.queue_redraw()


func _draw_bar_overlay(bar: ProgressBar) -> void:
	if bar == null or not _bar_overlays.has(bar):
		return
	var info: Dictionary = _bar_overlays[bar] as Dictionary
	var ov: Control = info.get("overlay", null) as Control
	if ov == null:
		return
	var sz: Vector2 = ov.size
	if sz.x < 12.0 or sz.y < 4.0:
		return

	var span: float = bar.max_value - bar.min_value
	var ratio: float = 0.0
	if is_finite(span) and span > 0.0001 and is_finite(bar.value) and is_finite(bar.min_value):
		ratio = clampf((bar.value - bar.min_value) / span, 0.0, 1.0)
	var fill_x: float = sz.x * ratio
	var lead_col: Color = info.get("color", COLOR_GOLD_BRIGHT) as Color
	var is_boss_hp: bool = bool(info.get("is_boss_hp", false))
	var segments: int = maxi(2, int(info.get("segments", 10)))

	# Subtle top inner glass specular sheen along filled portion.
	if fill_x > 3.0:
		ov.draw_rect(Rect2(1.0, 1.0, maxf(0.0, fill_x - 2.0), minf(2.0, sz.y * 0.25)), Color(1.0, 1.0, 1.0, 0.16))

	if is_boss_hp:
		# Subtle armored diagonal hatch ticks across PETE-OMEGA boss HP bar.
		var step: float = 14.0
		var hatch_col := Color(0.02, 0.03, 0.05, 0.22)
		var x_pos: float = -sz.y
		while x_pos < sz.x + sz.y:
			ov.draw_line(Vector2(x_pos, sz.y), Vector2(x_pos + sz.y * 0.85, 0.0), hatch_col, 1.1)
			x_pos += step

		# Fine 10% micro-ticks along bottom edge.
		for k: int in range(1, 10):
			var tx: float = sz.x * (float(k) / 10.0)
			ov.draw_line(Vector2(tx, sz.y - 4.0), Vector2(tx, sz.y), Color(0.02, 0.03, 0.05, 0.55), 1.0)

		# Bold Phase III (33%) and Phase II (66%) threshold notches with gold chevrons.
		for frac: float in [0.3333, 0.6667]:
			var nx: float = sz.x * frac
			ov.draw_rect(Rect2(nx - 1.5, 0.0, 3.0, sz.y), Color(0.02, 0.03, 0.05, 0.82))
			ov.draw_line(Vector2(nx, 0.0), Vector2(nx, sz.y), COLOR_GOLD_BRIGHT, 1.4)
			var top_tri := PackedVector2Array([
				Vector2(nx - 3.5, 0.0),
				Vector2(nx + 3.5, 0.0),
				Vector2(nx, 4.0),
			])
			var bot_tri := PackedVector2Array([
				Vector2(nx - 3.5, sz.y),
				Vector2(nx + 3.5, sz.y),
				Vector2(nx, sz.y - 4.0),
			])
			ov.draw_colored_polygon(top_tri, COLOR_GOLD_BRIGHT)
			ov.draw_colored_polygon(bot_tri, COLOR_GOLD_BRIGHT)
	else:
		# Crisp 10%-segment tick dividers.
		var tick_col := Color(0.02, 0.03, 0.05, 0.52)
		for k: int in range(1, segments):
			var tx: float = sz.x * (float(k) / float(segments))
			ov.draw_line(Vector2(tx, 1.0), Vector2(tx, sz.y - 1.0), tick_col, 1.2)

	# Crisp bright vertical leading-edge highlight line at live fill boundary.
	if ratio > 0.01 and ratio < 0.995:
		var edge_x: float = clampf(fill_x, 2.0, sz.x - 2.0)
		ov.draw_line(Vector2(edge_x - 1.0, 1.0), Vector2(edge_x - 1.0, sz.y - 1.0), Color(lead_col.r, lead_col.g, lead_col.b, 0.50), 2.5)
		ov.draw_line(Vector2(edge_x, 0.5), Vector2(edge_x, sz.y - 0.5), Color(1.0, 0.98, 0.94, 0.95), 1.4)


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
		_hp_title_lbl = _vitals_panel.get_node_or_null("HPTitleLabel") as Label
		_armor_title_lbl = _vitals_panel.get_node_or_null("ArmorTitleLabel") as Label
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
		_weapon_icon_rect = _weapon_panel.get_node_or_null("WeaponIconRect") as TextureRect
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


func _build_hud_chrome_and_icons() -> void:
	# ObjectivePanel internal dividers (strictly inside ObjectivePanel bounds).
	if _objective_panel != null:
		_objective_dividers.clear()
		var div_top := _make_divider_rect("ObjDividerTop", 14.0, 29.0, 306.0, 30.0, Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.26))
		var div_bot := _make_divider_rect("ObjDividerBot", 14.0, 91.0, 306.0, 92.0, Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.22))
		_objective_panel.add_child(div_top)
		_objective_panel.add_child(div_bot)
		_objective_dividers.append(div_top)
		_objective_dividers.append(div_bot)

	# HeatStars 22x22 bevel-cut star icons inside Star1..5 + slim vertical divider.
	if _heat_panel != null:
		_star_icons.clear()
		for i: int in range(_star_labels.size()):
			var sl: Label = _star_labels[i]
			var icon := TextureRect.new()
			icon.name = "StarIcon"
			icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			icon.offset_left = 1.0
			icon.offset_top = 3.0
			icon.offset_right = -1.0
			icon.offset_bottom = -3.0
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.visible = false
			sl.add_child(icon)
			_star_icons.append(icon)
		_heat_divider = _make_divider_rect("HeatDivider", 160.0, 11.0, 161.0, 37.0, Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.38))
		_heat_panel.add_child(_heat_divider)

	# BossHealthBar 20x20 crimson crown icon + header divider.
	if _boss_panel != null:
		var crown_tex: Texture2D = _get_icon(&"boss_crown")
		_boss_crown_icon = _make_icon_rect("BossCrownIcon", 14.0, 7.0, 34.0, 27.0, crown_tex, COLOR_CRIMSON)
		_boss_panel.add_child(_boss_crown_icon)
		if _boss_name_lbl != null:
			_boss_name_lbl.offset_left = 40.0 if crown_tex != null else 14.0
		_boss_divider = _make_divider_rect("BossHeaderDivider", 14.0, 31.0, 626.0, 32.0, Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.36))
		_boss_panel.add_child(_boss_divider)

	# VitalsPanel 18x18 HP & Armor icons + internal horizontal dividers.
	if _vitals_panel != null:
		var hp_tex: Texture2D = _get_icon(&"vital_hp")
		_hp_icon_rect = _make_icon_rect("HPIconRect", 14.0, 11.0, 32.0, 29.0, hp_tex, COLOR_GOLD_BRIGHT)
		_vitals_panel.add_child(_hp_icon_rect)
		if _hp_title_lbl != null:
			_hp_title_lbl.offset_left = 36.0 if hp_tex != null else 14.0

		var armor_tex: Texture2D = _get_icon(&"vital_armor")
		_armor_icon_rect = _make_icon_rect("ArmorIconRect", 14.0, 36.0, 32.0, 54.0, armor_tex, COLOR_CYAN)
		_vitals_panel.add_child(_armor_icon_rect)
		if _armor_title_lbl != null:
			_armor_title_lbl.offset_left = 36.0 if armor_tex != null else 14.0

		_vitals_dividers.clear()
		var vdiv1 := _make_divider_rect("VitalsDivider1", 14.0, 60.0, 426.0, 61.0, Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.24))
		var vdiv2 := _make_divider_rect("VitalsDivider2", 14.0, 197.0, 426.0, 198.0, Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.22))
		_vitals_panel.add_child(vdiv1)
		_vitals_panel.add_child(vdiv2)
		_vitals_dividers.append(vdiv1)
		_vitals_dividers.append(vdiv2)

	# SpeedometerPanel segmented tachometer arc gauge (166..282) + header divider.
	if _speedo_panel != null:
		_speedo_divider = _make_divider_rect("SpeedoDivider", 14.0, 28.0, 366.0, 29.0, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.30))
		_speedo_panel.add_child(_speedo_divider)
		_tachometer_gauge = Control.new()
		_tachometer_gauge.name = "TachometerGauge"
		_tachometer_gauge.offset_left = 166.0
		_tachometer_gauge.offset_top = 31.0
		_tachometer_gauge.offset_right = 282.0
		_tachometer_gauge.offset_bottom = 85.0
		_tachometer_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tachometer_gauge.clip_contents = true
		_tachometer_gauge.draw.connect(Callable(self, &"_draw_tachometer_gauge"))
		_speedo_panel.add_child(_tachometer_gauge)

	# WeaponPanel dividers + 18x18 grenade icon.
	if _weapon_panel != null:
		_weapon_divider = _make_divider_rect("WeaponHeaderDivider", 14.0, 27.0, 366.0, 28.0, Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.24))
		_weapon_panel.add_child(_weapon_divider)
		_weapon_ammo_divider = _make_divider_rect("WeaponAmmoDivider", 224.0, 34.0, 225.0, 72.0, Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.24))
		_weapon_panel.add_child(_weapon_ammo_divider)
		var g_tex: Texture2D = _get_icon(&"grenade_emp")
		_grenade_icon_rect = _make_icon_rect("GrenadeIconRect", 14.0, 114.0, 32.0, 132.0, g_tex, COLOR_CYAN)
		_weapon_panel.add_child(_grenade_icon_rect)
		if _grenade_lbl != null:
			_grenade_lbl.offset_left = 36.0 if g_tex != null else 14.0

	# WittConsultHint 16x16 mentor beacon icon + chamfered [K] keycap.
	if _witt_hint_panel != null:
		var witt_tex: Texture2D = _get_icon(&"mentor_witt")
		_witt_mentor_icon = _make_icon_rect("WittMentorIcon", 12.0, 8.0, 28.0, 24.0, witt_tex, COLOR_CYAN)
		_witt_hint_panel.add_child(_witt_mentor_icon)

		_witt_keycap_lbl = Label.new()
		_witt_keycap_lbl.name = "WittKeycapBadge"
		_witt_keycap_lbl.offset_left = 34.0 if witt_tex != null else 12.0
		_witt_keycap_lbl.offset_top = 6.0
		_witt_keycap_lbl.offset_right = 60.0 if witt_tex != null else 38.0
		_witt_keycap_lbl.offset_bottom = 26.0
		_witt_keycap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_witt_keycap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_witt_keycap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_witt_keycap_lbl.text = "[K]"
		_witt_keycap_lbl.add_theme_stylebox_override(
			&"normal",
			_make_chamfered_stylebox(COLOR_SURFACE_WELL, COLOR_GOLD_BRIGHT, 1, 2, 3, 2.0, 0.0)
		)
		_witt_hint_panel.add_child(_witt_keycap_lbl)

		if _witt_hint_lbl != null:
			_witt_hint_lbl.offset_left = 66.0 if witt_tex != null else 44.0
			_witt_hint_lbl.offset_right = 368.0
			_witt_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_witt_hint_lbl.text = "CONSULT PROF. WITT | [M] MAP | [F2] GFX"


func _make_divider_rect(div_name: String, l: float, t: float, r: float, b: float, col: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = div_name
	rect.offset_left = l
	rect.offset_top = t
	rect.offset_right = r
	rect.offset_bottom = b
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = col
	return rect


func _make_icon_rect(icon_name: String, l: float, t: float, r: float, b: float, tex: Texture2D, tint: Color) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = icon_name
	rect.offset_left = l
	rect.offset_top = t
	rect.offset_right = r
	rect.offset_bottom = b
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture = tex
	rect.modulate = tint
	rect.visible = (tex != null)
	return rect


# ==============================================================================
# Dynamic UIThemeFactory Integration (Zero Parse-Time Coupling, Safe Fallback)
# ==============================================================================

func _get_theme_factory() -> GDScript:
	if not _tf_checked:
		_tf_checked = true
		if ResourceLoader.exists(THEME_FACTORY_PATH):
			var loaded: Resource = ResourceLoader.load(THEME_FACTORY_PATH)
			if loaded is GDScript:
				_tf = loaded as GDScript
	return _tf


func _get_font(role: StringName = &"body") -> Font:
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		var f: Variant = tf.call(&"get_font", role)
		if f is Font:
			return f as Font
	return ThemeDB.fallback_font


func _get_icon(icon_id: StringName) -> Texture2D:
	if icon_id == &"":
		return null
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		var tex: Variant = tf.call(&"get_icon", icon_id)
		if tex is Texture2D:
			return tex as Texture2D
	return null


func _apply_glass_panel(panel: Panel, accent: Color, opts: Dictionary = {}) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		var mat: Variant = tf.call(&"apply_glass_panel", panel, accent, opts)
		if mat != null:
			_glass_fallback_styles.erase(panel.get_instance_id())
			return
	var chamfer: int = int(opts.get("chamfer_tl", 8.0))
	var sb: StyleBoxFlat = _make_chamfered_stylebox(COLOR_GLASS_BG_BOT, accent, 1, 3, clampi(chamfer, 4, 12), 0.0, 0.0)
	panel.add_theme_stylebox_override(&"panel", sb)
	_glass_fallback_styles[panel.get_instance_id()] = sb


func _update_glass_accent(panel: Control, accent: Color, border_alpha: float = 0.80, pulse_speed: float = -1.0) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and panel.material != null:
		tf.call(&"update_glass_accent", panel, accent, border_alpha, pulse_speed)
	var pid: int = panel.get_instance_id()
	if _glass_fallback_styles.has(pid):
		var sb: StyleBoxFlat = _glass_fallback_styles[pid] as StyleBoxFlat
		if sb != null:
			sb.border_color = Color(accent.r, accent.g, accent.b, border_alpha)


func _make_chamfered_stylebox(
	bg: Color,
	border: Color,
	border_w: int = 1,
	left_w: int = 2,
	chamfer_px: int = 6,
	pad_h: float = 8.0,
	pad_v: float = 4.0
) -> StyleBoxFlat:
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		var res: Variant = tf.call(&"make_chamfered_stylebox", bg, border, border_w, left_w, chamfer_px, pad_h, pad_v)
		if res is StyleBoxFlat:
			return res as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = left_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.border_color = border
	sb.corner_detail = 1
	sb.corner_radius_top_left = chamfer_px
	sb.corner_radius_top_right = chamfer_px
	sb.corner_radius_bottom_right = chamfer_px
	sb.corner_radius_bottom_left = chamfer_px
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _apply_tactical_theme() -> void:
	# Chamfered smoked-glass shader panels across all HUD modules.
	_apply_glass_panel(_minimap_slot, COLOR_OLD_GOLD, {
		"chamfer_tl": 8.0, "chamfer_tr": 4.0, "chamfer_bl": 4.0, "chamfer_br": 12.0,
		"bracket_length": 14.0, "top_accent_width": 0.34, "glow_intensity": 0.22,
	})
	_apply_glass_panel(_objective_panel, COLOR_OLD_GOLD, {
		"chamfer_tl": 10.0, "chamfer_tr": 4.0, "chamfer_bl": 4.0, "chamfer_br": 12.0,
		"bracket_length": 12.0, "top_accent_width": 0.30, "glow_intensity": 0.22,
	})
	_apply_glass_panel(_heat_panel, COLOR_OLD_GOLD, {
		"chamfer_tl": 10.0, "chamfer_tr": 10.0, "chamfer_bl": 6.0, "chamfer_br": 6.0,
		"bracket_length": 10.0, "top_accent_width": 0.40, "glow_intensity": 0.24, "pulse_speed": 0.0,
	})
	_apply_glass_panel(_boss_panel, COLOR_CRIMSON, {
		"chamfer_tl": 14.0, "chamfer_tr": 14.0, "chamfer_bl": 8.0, "chamfer_br": 8.0,
		"bracket_length": 16.0, "top_accent_width": 0.45, "glow_intensity": 0.30, "pulse_speed": 1.4,
	})
	_apply_glass_panel(_vitals_panel, COLOR_OLD_GOLD, {
		"chamfer_tl": 12.0, "chamfer_tr": 6.0, "chamfer_bl": 6.0, "chamfer_br": 14.0,
		"bracket_length": 14.0, "top_accent_width": 0.32, "glow_intensity": 0.24,
	})
	_apply_glass_panel(_speedo_panel, COLOR_CYAN, {
		"chamfer_tl": 12.0, "chamfer_tr": 6.0, "chamfer_bl": 6.0, "chamfer_br": 12.0,
		"bracket_length": 14.0, "top_accent_width": 0.34, "glow_intensity": 0.25,
	})
	_apply_glass_panel(_weapon_panel, COLOR_OLD_GOLD, {
		"chamfer_tl": 12.0, "chamfer_tr": 6.0, "chamfer_bl": 6.0, "chamfer_br": 12.0,
		"bracket_length": 14.0, "top_accent_width": 0.34, "glow_intensity": 0.24,
	})
	_apply_glass_panel(_witt_hint_panel, COLOR_OLD_GOLD, {
		"chamfer_tl": 8.0, "chamfer_tr": 4.0, "chamfer_bl": 4.0, "chamfer_br": 8.0,
		"bracket_length": 8.0, "top_accent_width": 0.20, "glow_intensity": 0.16,
	})
	_apply_glass_panel(_lock_panel, COLOR_CRIMSON, {
		"chamfer_tl": 10.0, "chamfer_tr": 10.0, "chamfer_bl": 6.0, "chamfer_br": 6.0,
		"bracket_length": 12.0, "top_accent_width": 0.50, "glow_intensity": 0.32, "pulse_speed": 4.0,
	})
	_apply_glass_panel(_prompt_panel, COLOR_OLD_GOLD, {
		"chamfer_tl": 10.0, "chamfer_tr": 6.0, "chamfer_bl": 6.0, "chamfer_br": 10.0,
		"bracket_length": 10.0, "top_accent_width": 0.30, "glow_intensity": 0.24,
	})

	# Style progress bars with chamfered wells.
	_style_progress_bar(_hp_bar, COLOR_GOLD_BRIGHT)
	_style_progress_bar(_armor_bar, COLOR_CYAN)
	_style_progress_bar(_boss_shield_bar, COLOR_CYAN)
	_style_progress_bar(_boss_hp_bar, COLOR_CRIMSON)
	_style_progress_bar(_rpm_bar, COLOR_GOLD_BRIGHT)
	_style_progress_bar(_hull_bar, COLOR_CYAN)
	_style_progress_bar(_lock_bar, COLOR_CRIMSON)

	# Bundled AAA typography hierarchy.
	if _minimap_slot != null:
		var mf: Label = _minimap_slot.get_node_or_null("MinimapFooterLabel") as Label
		if mf != null:
			_style_label(mf, &"micro", 10, COLOR_OLD_GOLD)

	_style_label(_mission_title_lbl, &"display_semibold", 13, COLOR_GOLD_BRIGHT)
	_style_label(_objective_lbl, &"body_medium", 13, COLOR_TEXT)
	_style_label(_status_strip_lbl, &"micro", 10, COLOR_OLD_GOLD)

	for sl: Label in _star_labels:
		_style_label(sl, &"display_bold", 20, COLOR_OLD_GOLD)
	_style_label(_heat_tier_lbl, &"micro", 11, COLOR_OLD_GOLD)

	_style_label(_boss_name_lbl, &"display_bold", 15, COLOR_BOSS_TITLE)
	_style_label(_boss_phase_lbl, &"display_bold", 11, COLOR_GOLD_BRIGHT)
	if _boss_phase_lbl != null:
		_boss_phase_style = _make_chamfered_stylebox(COLOR_SURFACE_WELL, COLOR_GOLD_BRIGHT, 1, 2, 4, 4.0, 1.0)
		_boss_phase_lbl.add_theme_stylebox_override(&"normal", _boss_phase_style)
	_style_label(_boss_hp_val_lbl, &"mono_bold", 11, COLOR_TEXT)

	_style_label(_hp_title_lbl, &"display_semibold", 12, COLOR_GOLD_BRIGHT)
	_style_label(_armor_title_lbl, &"display_semibold", 11, COLOR_CYAN)
	_style_label(_hp_val_lbl, &"mono_bold", 12, COLOR_TEXT)
	_style_label(_armor_val_lbl, &"mono_bold", 12, COLOR_TEXT)
	_style_label(_ram_header_lbl, &"mono_bold", 11, COLOR_CYAN)
	_style_label(_visor_badge_lbl, &"micro", 10, COLOR_OLD_GOLD)
	_visor_badge_active_style = _make_chamfered_stylebox(
		Color(0.06, 0.22, 0.28, 0.90),
		COLOR_CYAN,
		1,
		2,
		4,
		6.0,
		1.0
	)
	_style_label(_grit_lbl, &"mono_bold", 11, COLOR_GOLD_BRIGHT)
	_style_label(_logs_lbl, &"mono_bold", 11, COLOR_OLD_GOLD)
	_style_label(_provost_lbl, &"micro", 10, COLOR_OLD_GOLD)

	_style_label(_veh_name_lbl, &"display_semibold", 12, COLOR_GOLD_BRIGHT)
	_style_label(_cam_badge_lbl, &"micro", 10, COLOR_GOLD_BRIGHT)
	_style_label(_speed_val_lbl, &"display_bold", 42, COLOR_TEXT)
	if _speedo_panel != null:
		_style_label(_speedo_panel.get_node_or_null("SpeedUnitLabel") as Label, &"mono_bold", 13, COLOR_CYAN)
		_style_label(_speedo_panel.get_node_or_null("RPMLabel") as Label, &"micro", 10, COLOR_OLD_GOLD)
		_style_label(_speedo_panel.get_node_or_null("HullLabel") as Label, &"micro", 10, COLOR_CYAN)
	_style_label(_gear_badge_lbl, &"display_bold", 26, COLOR_GOLD_BRIGHT)
	if _gear_badge_lbl != null:
		_gear_badge_style = _make_chamfered_stylebox(COLOR_SURFACE_WELL, COLOR_CYAN, 1, 3, 6, 4.0, 2.0)
		_gear_badge_lbl.add_theme_stylebox_override(&"normal", _gear_badge_style)

	_style_label(_weapon_name_lbl, &"display_semibold", 13, COLOR_GOLD_BRIGHT)
	_style_label(_ammo_mag_lbl, &"display_bold", 40, COLOR_TEXT)
	if _weapon_panel != null:
		_style_label(_weapon_panel.get_node_or_null("AmmoSlashLabel") as Label, &"mono_bold", 22, COLOR_TEXT_MUTED)
	_style_label(_ammo_res_lbl, &"mono_bold", 22, COLOR_OLD_GOLD)
	_style_label(_grenade_lbl, &"micro", 10, COLOR_CYAN)

	_style_label(_witt_keycap_lbl, &"mono_bold", 10, COLOR_GOLD_BRIGHT)
	_style_label(_witt_hint_lbl, &"micro", 10, COLOR_OLD_GOLD)
	_style_label(_lock_warn_lbl, &"display_bold", 11, COLOR_CRIMSON)
	_style_label(_lock_pct_lbl, &"mono_bold", 11, COLOR_GOLD_BRIGHT)
	_style_label(_prompt_key_lbl, &"display_bold", 14, COLOR_GOLD_BRIGHT)
	if _prompt_key_lbl != null:
		_prompt_key_style = _make_chamfered_stylebox(COLOR_SURFACE_WELL, COLOR_GOLD_BRIGHT, 1, 2, 5, 4.0, 2.0)
		_prompt_key_lbl.add_theme_stylebox_override(&"normal", _prompt_key_style)
	_style_label(_prompt_action_lbl, &"body_medium", 14, COLOR_TEXT)


func _style_panel(panel: Panel, accent: Color) -> void:
	_apply_glass_panel(panel, accent, {})


func _make_panel_style(bg: Color, accent: Color, left_w: int, radius: int) -> StyleBoxFlat:
	return _make_chamfered_stylebox(bg, accent, 1, left_w, radius, 0.0, 0.0)


func _style_progress_bar(bar: ProgressBar, fill_col: Color) -> void:
	if bar == null:
		return
	bar.show_percentage = false
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		tf.call(&"style_progress_bar", bar, fill_col, COLOR_SURFACE_WELL, 3)
		var existing_fill: StyleBox = bar.get_theme_stylebox(&"fill")
		if existing_fill is StyleBoxFlat:
			bar.add_theme_stylebox_override(&"fill", existing_fill.duplicate())
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = COLOR_SURFACE_WELL
	bg.border_width_left = 1
	bg.border_width_top = 1
	bg.border_width_right = 1
	bg.border_width_bottom = 1
	bg.border_color = Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.28)
	bg.corner_detail = 1
	bg.corner_radius_top_left = 3
	bg.corner_radius_top_right = 3
	bg.corner_radius_bottom_right = 3
	bg.corner_radius_bottom_left = 3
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
	fill.corner_detail = 1
	fill.corner_radius_top_left = 3
	fill.corner_radius_top_right = 3
	fill.corner_radius_bottom_right = 3
	fill.corner_radius_bottom_left = 3
	bar.add_theme_stylebox_override(&"fill", fill)


func _style_label(lbl: Label, role: StringName, font_px: int, color: Color, shadow: bool = true) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		tf.call(&"style_label", lbl, role, font_px, color, shadow)
		return
	lbl.add_theme_font_size_override(&"font_size", font_px)
	lbl.add_theme_color_override(&"font_color", color)
	if shadow:
		lbl.add_theme_color_override(&"font_shadow_color", COLOR_SHADOW)
		lbl.add_theme_constant_override(&"shadow_offset_x", 1)
		lbl.add_theme_constant_override(&"shadow_offset_y", 1)
