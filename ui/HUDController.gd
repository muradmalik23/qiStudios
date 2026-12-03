class_name HUDController
extends CanvasLayer
## Frameless Editorial Minimalism HUD Controller (GTA VI x Control — M_REMASTER_UI).
## Drives VisorPostFX (tactical_visor_postfx.gdshader), 13 fixed-rect non-overlapping
## HUD modules (1440p & 1080p), MinimapSubViewport + [M] Full Map, AureliusBanner,
## dynamic sibling mounting (AdvisorPanel, GraphicsMenu, MenusOverlay, StoryAllyModal,
## MinigameModals), and all 26 consumed EventBus signals with strict NaN/Inf sanitization.

const SchemasScript = preload("res://core/Schemas.gd")
const InputBootstrapScript = preload("res://core/InputBootstrap.gd")
const MinimapScript = preload("res://ui/MinimapSubViewport.gd")

const THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"

# Editorial Minimalism Palette (synced with UIThemeFactory.gd — ZERO neon cyan)
const COLOR_MATTE_BG := Color(0.055, 0.067, 0.086, 0.78)
const COLOR_MATTE_DOCK := Color(0.055, 0.067, 0.086, 0.72)
const COLOR_MATTE_DEEP := Color(0.043, 0.055, 0.075, 0.86)
const COLOR_HAIRLINE := Color(1.000, 1.000, 1.000, 0.12)
const COLOR_HAIRLINE_DOCK := Color(1.000, 1.000, 1.000, 0.10)
const COLOR_HAIRLINE_RADAR := Color(1.000, 1.000, 1.000, 0.14)
const COLOR_OFF_WHITE := Color(0.953, 0.941, 0.918, 1.00)
const COLOR_SLATE_MUTED := Color(0.608, 0.639, 0.686, 1.00)
const COLOR_STEEL_ARMOR := Color(0.569, 0.635, 0.710, 1.00)
const COLOR_GOLD_MATTE := Color(0.812, 0.655, 0.322, 1.00)
const COLOR_GOLD_BRIGHT := Color(0.875, 0.733, 0.427, 1.00)
const COLOR_GOLD_FILL := Color(0.812, 0.655, 0.322, 0.14)
const COLOR_AMBER_WARM := Color(0.851, 0.541, 0.235, 1.00)
const COLOR_CRIMSON := Color(0.788, 0.275, 0.275, 1.00)
const COLOR_SAGE_OK := Color(0.420, 0.690, 0.565, 1.00)
const COLOR_BAR_TRACK := Color(1.000, 1.000, 1.000, 0.10)
const COLOR_BOSS_TRACK := Color(0.055, 0.067, 0.086, 0.72)
const COLOR_SHADOW := Color(0.020, 0.024, 0.032, 0.80)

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
const BOSS_BAR_BASE_TOP: float = 108.0
const BOSS_BAR_HEIGHT: float = 58.0
const BOSS_BAR_DEFAULT_BANNER_BOTTOM: float = 104.0
const BOSS_BAR_BANNER_GAP: float = 6.0

const QUICKHACK_META: Array[Dictionary] = [
	{"id": SchemasScript.HACK_SHORT_CIRCUIT, "short": "SHORT", "cost": 2.0, "color": Color(0.812, 0.655, 0.322, 1.00)},
	{"id": SchemasScript.HACK_OPTIC_BLIND, "short": "BLIND", "cost": 2.0, "color": Color(0.953, 0.941, 0.918, 1.00)},
	{"id": SchemasScript.HACK_IFF_FRENZY, "short": "FRENZY", "cost": 4.0, "color": Color(0.788, 0.275, 0.275, 1.00)},
	{"id": SchemasScript.HACK_CAN_HIJACK, "short": "HIJACK", "cost": 3.0, "color": Color(0.569, 0.635, 0.710, 1.00)},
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
var _heat_panel: Panel = null
var _star_labels: Array[Label] = []
var _star_icons: Array[TextureRect] = []
var _star_shadows: Array[TextureRect] = []
var _heat_tier_lbl: Label = null
var _banner: Control = null
var _boss_panel: Panel = null
var _boss_crown_icon: TextureRect = null
var _boss_name_lbl: Label = null
var _boss_phase_lbl: Label = null
var _boss_shield_bar: ProgressBar = null
var _boss_hp_bar: ProgressBar = null
var _boss_hp_val_lbl: Label = null
var _advisor_slot: Control = null
var _vitals_panel: Panel = null
var _hp_title_lbl: Label = null
var _armor_title_lbl: Label = null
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
var _weapon_icon_rect: TextureRect = null
var _weapon_slots_row: HBoxContainer = null
var _weapon_slot_badges: Array[Dictionary] = []
var _grenade_icon_rect: TextureRect = null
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


func _enter_tree() -> void:
	if not is_node_ready():
		return
	if _crosshair != null and is_instance_valid(_crosshair):
		var cb_ch := Callable(self, &"_draw_crosshair")
		if not _crosshair.draw.is_connected(cb_ch):
			_crosshair.draw.connect(cb_ch)
		_crosshair.queue_redraw()
	_attach_bar_tick_overlays()
	_connect_banner_layout_signals()
	_sync_boss_bar_vertical_layout()
	_connect_event_bus()
	_connect_optional_overlay_signals()


func _ready() -> void:
	layer = 10
	if not is_in_group(&"hud"):
		add_to_group(&"hud")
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

	_connect_banner_layout_signals()
	_sync_boss_bar_vertical_layout()
	_connect_event_bus()
	_hydrate_from_gamestate()
	mount_optional_overlays()
	_sync_visor_postfx_visibility()


func _exit_tree() -> void:
	_disconnect_banner_layout_signals()
	_disconnect_event_bus()
	_disconnect_optional_overlay_signals()
	if _crosshair != null and is_instance_valid(_crosshair):
		var cb_ch := Callable(self, &"_draw_crosshair")
		if _crosshair.draw.is_connected(cb_ch):
			_crosshair.draw.disconnect(cb_ch)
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
		if is_instance_valid(existing) and existing is Control:
			return existing as Control
		_minigame_modals.erase(canonical)
	_try_mount_minigame_modals()
	if _minigame_modals.has(canonical):
		var mounted: Variant = _minigame_modals[canonical]
		if is_instance_valid(mounted) and mounted is Control:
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
	_sync_boss_bar_vertical_layout()
	var rects: Dictionary = {}
	if _hud_root == null:
		return rects
	for child: Node in _hud_root.get_children():
		if child is Control and child.name != "OverlaySlot":
			var ctrl: Control = child as Control
			rects[ctrl.name] = ctrl.get_global_rect()
	return rects


func _connect_banner_layout_signals() -> void:
	if _banner == null or not is_instance_valid(_banner):
		return
	var cb := Callable(self, &"_sync_boss_bar_vertical_layout")
	if _banner.has_signal(&"banner_layout_changed") and not _banner.is_connected(&"banner_layout_changed", cb):
		_banner.connect(&"banner_layout_changed", cb)
	if not _banner.resized.is_connected(cb):
		_banner.resized.connect(cb)
	if not _banner.visibility_changed.is_connected(cb):
		_banner.visibility_changed.connect(cb)


func _disconnect_banner_layout_signals() -> void:
	if _banner == null or not is_instance_valid(_banner):
		return
	var cb := Callable(self, &"_sync_boss_bar_vertical_layout")
	if _banner.has_signal(&"banner_layout_changed") and _banner.is_connected(&"banner_layout_changed", cb):
		_banner.disconnect(&"banner_layout_changed", cb)
	if _banner.resized.is_connected(cb):
		_banner.resized.disconnect(cb)
	if _banner.visibility_changed.is_connected(cb):
		_banner.visibility_changed.disconnect(cb)


func _sync_boss_bar_vertical_layout() -> void:
	if _boss_panel == null or not is_instance_valid(_boss_panel):
		return
	var target_top: float = BOSS_BAR_BASE_TOP
	if _banner != null and is_instance_valid(_banner):
		var banner_h: float = maxf(_banner.size.y, _banner.offset_bottom - _banner.offset_top)
		var banner_bottom: float = _banner.offset_top + maxf(0.0, banner_h)
		if banner_bottom > BOSS_BAR_DEFAULT_BANNER_BOTTOM + 0.5:
			target_top = maxf(BOSS_BAR_BASE_TOP, banner_bottom + BOSS_BAR_BANNER_GAP)
	var bar_h: float = BOSS_BAR_HEIGHT
	if not is_equal_approx(_boss_panel.offset_top, target_top) or not is_equal_approx(_boss_panel.offset_bottom, target_top + bar_h):
		_boss_panel.offset_top = target_top
		_boss_panel.offset_bottom = target_top + bar_h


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
			if is_instance_valid(ex) and ex is Control:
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


func _connect_optional_overlay_signals() -> void:
	if _graphics_menu != null and is_instance_valid(_graphics_menu):
		var cb_gfx := Callable(self, &"_on_graphics_menu_opened")
		if _graphics_menu.has_signal(&"menu_opened") and not _graphics_menu.is_connected(&"menu_opened", cb_gfx):
			_graphics_menu.connect(&"menu_opened", cb_gfx)
	if _menus_overlay != null and is_instance_valid(_menus_overlay):
		var cb_menus := Callable(self, &"_on_menus_overlay_opened")
		if _menus_overlay.has_signal(&"menu_opened") and not _menus_overlay.is_connected(&"menu_opened", cb_menus):
			_menus_overlay.connect(&"menu_opened", cb_menus)
	var cb_aux := Callable(self, &"_on_auxiliary_modal_opened")
	if _story_ally_modal != null and is_instance_valid(_story_ally_modal):
		for sig_name: StringName in [&"modal_opened", &"ally_modal_opened", &"menu_opened"]:
			if _story_ally_modal.has_signal(sig_name) and not _story_ally_modal.is_connected(sig_name, cb_aux):
				_story_ally_modal.connect(sig_name, cb_aux)
	for mid: Variant in _minigame_modals.keys():
		var modal: Variant = _minigame_modals[mid]
		if is_instance_valid(modal) and modal is Node:
			var mnode: Node = modal as Node
			if mnode.has_signal(&"minigame_opened") and not mnode.is_connected(&"minigame_opened", cb_aux):
				mnode.connect(&"minigame_opened", cb_aux)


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
		if is_instance_valid(modal) and modal is Node:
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
		if is_instance_valid(modal) and modal is CanvasItem and (modal as CanvasItem).visible:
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
		if is_instance_valid(pnode) and pnode is Node3D:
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
	# Restrained 3-star warm amber & 4-5 star muted crimson shimmer.
	if _heat_stars >= 3 and not _star_labels.is_empty():
		var speed: float = 3.2 if _heat_stars == 3 else (4.6 + float(_heat_stars - 4) * 1.4)
		var p: float = 0.5 + 0.5 * sin(_pulse_time * speed)
		var pulse_col: Color = COLOR_AMBER_WARM.lerp(COLOR_GOLD_BRIGHT, p * 0.28) if _heat_stars == 3 else COLOR_CRIMSON.lerp(COLOR_AMBER_WARM, p * 0.28)
		for i: int in range(mini(_heat_stars, _star_labels.size())):
			if i < _star_icons.size() and _star_icons[i] != null and _star_icons[i].visible:
				_star_icons[i].modulate = pulse_col
			else:
				_star_labels[i].add_theme_color_override(&"font_color", pulse_col)
		if _heat_tier_lbl != null:
			_heat_tier_lbl.add_theme_color_override(&"font_color", pulse_col)

	# Panopticon high-lock pulse (>= 75%).
	if _lock_panel != null and _lock_panel.visible and _panopticon_lock >= 0.75:
		var lp: float = 0.5 + 0.5 * sin(_pulse_time * 9.0)
		if _lock_warn_lbl != null:
			_lock_warn_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON.lerp(COLOR_GOLD_MATTE, lp * 0.45))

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
		var hp_col: Color = COLOR_CRIMSON if low_hp else COLOR_OFF_WHITE
		_set_bar_fill_color(_hp_bar, hp_col)
	if _hp_title_lbl != null:
		_hp_title_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON if low_hp else COLOR_SLATE_MUTED)
	if _hp_val_lbl != null:
		_hp_val_lbl.text = "%d / %d" % [int(round(safe_cur)), int(round(safe_max))]
		_hp_val_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON if low_hp else COLOR_OFF_WHITE)

	if _armor_bar != null:
		_armor_bar.min_value = 0.0
		_armor_bar.max_value = safe_armor_max
		_armor_bar.value = safe_armor
		_set_bar_fill_color(_armor_bar, COLOR_STEEL_ARMOR)
	if _armor_title_lbl != null:
		_armor_title_lbl.add_theme_color_override(&"font_color", COLOR_SLATE_MUTED)
	if _armor_val_lbl != null:
		_armor_val_lbl.text = "%d / %d" % [int(round(safe_armor)), int(round(safe_armor_max))]
		_armor_val_lbl.add_theme_color_override(&"font_color", COLOR_SLATE_MUTED)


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
	# Restrained matte Purdue Gold visor indication — zero neon cyan, frameless panels stay frameless.
	_update_glass_accent(
		_vitals_panel,
		COLOR_GOLD_MATTE if active else Color(1.0, 1.0, 1.0, 1.0),
		0.24 if active else 0.10,
		0.0
	)

	if _mission_title_lbl != null:
		_mission_title_lbl.add_theme_color_override(&"font_color", COLOR_GOLD_BRIGHT if active else COLOR_GOLD_MATTE)
	if _weapon_name_lbl != null:
		_weapon_name_lbl.add_theme_color_override(&"font_color", COLOR_GOLD_BRIGHT if active else COLOR_GOLD_MATTE)
	if _weapon_icon_rect != null:
		_weapon_icon_rect.modulate = COLOR_GOLD_MATTE if active else COLOR_OFF_WHITE

	if _visor_badge_lbl != null:
		_visor_badge_lbl.text = "[TAB] ACTIVE" if active else "[TAB] VISOR"
		_visor_badge_lbl.add_theme_color_override(&"font_color", COLOR_GOLD_BRIGHT if active else COLOR_GOLD_MATTE)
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
		_veh_name_lbl.text = _sanitize_editorial_text(_lookup_vehicle_name(vehicle_spec_id)).to_upper()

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
		var gear_col: Color = COLOR_CRIMSON if gear < 0 else COLOR_GOLD_MATTE
		_gear_badge_lbl.add_theme_color_override(&"font_color", gear_col)
	if _rpm_bar != null:
		_rpm_bar.min_value = 0.0
		_rpm_bar.max_value = 100.0
		_rpm_bar.value = safe_rpm * 100.0
		var rpm_col: Color = COLOR_CRIMSON if safe_rpm >= 0.85 else COLOR_OFF_WHITE
		_set_bar_fill_color(_rpm_bar, rpm_col)
	if _hull_bar != null:
		_hull_bar.min_value = 0.0
		_hull_bar.max_value = 100.0
		_hull_bar.value = safe_hull * 100.0
		var hull_col: Color = COLOR_CRIMSON if safe_hull <= 0.30 else COLOR_STEEL_ARMOR
		_set_bar_fill_color(_hull_bar, hull_col)


func _on_vehicle_camera_mode_changed(is_third_person: bool) -> void:
	if _cam_badge_lbl != null:
		_cam_badge_lbl.text = "[V] Chase" if is_third_person else "[V] Cockpit"
		_cam_badge_lbl.add_theme_color_override(&"font_color", COLOR_GOLD_MATTE if is_third_person else COLOR_SLATE_MUTED)


func _on_heat_level_changed(stars: int, heat_score: float) -> void:
	var safe_stars: int = clampi(stars, 0, 5)
	var _safe_score: float = _safe_clamped(heat_score, 0.0, SchemasScript.HEAT_MAX_SCORE, 0.0)
	_heat_stars = safe_stars

	var active_col: Color = COLOR_GOLD_BRIGHT
	if safe_stars >= 4:
		active_col = COLOR_CRIMSON
	elif safe_stars == 3:
		active_col = COLOR_AMBER_WARM
	elif safe_stars >= 1:
		active_col = COLOR_GOLD_BRIGHT

	var dim_col := Color(1.0, 1.0, 1.0, 0.34)
	var tex_filled: Texture2D = _get_icon(&"star_filled")
	var tex_empty: Texture2D = _get_icon(&"star_empty")
	var use_icons: bool = (tex_filled != null and tex_empty != null)

	for i: int in range(_star_labels.size()):
		var lit: bool = i < safe_stars
		var sl: Label = _star_labels[i]
		var icon_rect: TextureRect = _star_icons[i] if i < _star_icons.size() else null
		var shadow_rect: TextureRect = _star_shadows[i] if i < _star_shadows.size() else null
		if use_icons and icon_rect != null:
			sl.text = ""
			icon_rect.visible = true
			icon_rect.texture = tex_filled if lit else tex_empty
			icon_rect.modulate = active_col if lit else dim_col
			if shadow_rect != null:
				shadow_rect.visible = true
				shadow_rect.texture = tex_filled if lit else tex_empty
				shadow_rect.modulate = Color(COLOR_SHADOW.r, COLOR_SHADOW.g, COLOR_SHADOW.b, 0.68 if lit else 0.36)
		else:
			if icon_rect != null:
				icon_rect.visible = false
			if shadow_rect != null:
				shadow_rect.visible = false
			sl.text = "★" if lit else "☆"
			sl.add_theme_color_override(&"font_color", active_col if lit else dim_col)

	if _heat_tier_lbl != null:
		_heat_tier_lbl.text = _sanitize_editorial_text(SchemasScript.heat_stars_to_title(safe_stars))
		var tier_col: Color = active_col if safe_stars > 0 else COLOR_OFF_WHITE
		_heat_tier_lbl.add_theme_color_override(&"font_color", tier_col)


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
	var clean_title: String = _sanitize_editorial_text(title.strip_edges())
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
		# Preserve emitted mission objective text VERBATIM (t3_25 contract).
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
		_grit_lbl.text = "GRIT %d" % safe_total
	if delta > 0:
		_show_status_toast("+%d GRIT TOKENS" % delta, 2.0)


func _on_audio_log_collected(_log_id: StringName, title: String, total_found: int) -> void:
	var safe_found: int = clampi(total_found, 0, 10)
	_cached_logs_count = safe_found
	_refresh_audio_logs_label(safe_found)
	var clean_title: String = _sanitize_editorial_text(title.strip_edges())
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
	var clean_name: String = _sanitize_editorial_text(boss_name.strip_edges())
	if clean_name.is_empty():
		clean_name = "PETE-OMEGA"

	if _boss_panel != null:
		_boss_panel.visible = true
		_sync_boss_bar_vertical_layout()
	if _boss_name_lbl != null:
		_boss_name_lbl.text = clean_name.to_upper()
	if _boss_phase_lbl != null:
		_boss_phase_lbl.text = phase_str
		var phase_col: Color = COLOR_GOLD_MATTE if safe_phase == 1 else (COLOR_AMBER_WARM if safe_phase == 2 else COLOR_CRIMSON)
		_boss_phase_lbl.add_theme_color_override(&"font_color", phase_col)
	if _boss_shield_bar != null:
		_boss_shield_bar.min_value = 0.0
		_boss_shield_bar.max_value = safe_max_shld
		_boss_shield_bar.value = safe_shld
	if _boss_hp_bar != null:
		_boss_hp_bar.min_value = 0.0
		_boss_hp_bar.max_value = safe_max_hp
		_boss_hp_bar.value = safe_hp
		_queue_bar_overlay_redraw(_boss_hp_bar, COLOR_CRIMSON)
	if _boss_hp_val_lbl != null:
		_boss_hp_val_lbl.text = "HP %d / %d  \u00b7  SHIELD %d" % [int(round(safe_hp)), int(round(safe_max_hp)), int(round(safe_shld))]


func _on_ending_triggered(ending_id: StringName) -> void:
	if ending_id == SchemasScript.ENDING_B_ROOT_ACCESS:
		_cached_provost_unlocked = true
		_refresh_provost_badge(true)
		if _mission_title_lbl != null:
			_mission_title_lbl.text = "ENDING B  \u00b7  ROOT ACCESS"
		if _objective_lbl != null:
			_objective_lbl.text = "PROVOST SANDBOX UNLOCKED — PRESS [P] FOR PROVOST WHEEL"
	elif ending_id == SchemasScript.ENDING_A_HARD_RESET:
		if _mission_title_lbl != null:
			_mission_title_lbl.text = "ENDING A  \u00b7  HARD RESET"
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
	var clean_label: String = _sanitize_editorial_text(label.strip_edges())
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
			var key_w: float = 44.0 if formatted_key.length() <= 4 else clampf(float(formatted_key.length()) * 10.5 + 12.0, 44.0, 86.0)
			_prompt_key_lbl.offset_left = 10.0
			_prompt_key_lbl.offset_right = 10.0 + key_w
			if _prompt_action_lbl != null:
				_prompt_action_lbl.offset_left = 10.0 + key_w + 10.0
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

		var cell_style: StyleBoxFlat = _make_editorial_panel_stylebox(
			COLOR_BAR_TRACK,
			Color(0.0, 0.0, 0.0, 0.0),
			Color(0.0, 0.0, 0.0, 0.0),
			0,
			1,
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
		fill.offset_left = 0.0
		fill.offset_top = 0.0
		fill.offset_right = 0.0
		fill.offset_bottom = 0.0
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.color = COLOR_GOLD_MATTE
		cell.add_child(fill)

		_ram_segments_row.add_child(cell)
		_ram_cells.append({
			"panel": cell,
			"style": cell_style,
			"fill": fill,
		})


func _update_ram_segment_fills(current_ram: float) -> void:
	for i: int in range(_ram_cells.size()):
		var entry: Dictionary = _ram_cells[i]
		var style: StyleBoxFlat = entry["style"] as StyleBoxFlat
		var fill: ColorRect = entry["fill"] as ColorRect
		var fill_frac: float = clampf(current_ram - float(i), 0.0, 1.0)
		style.bg_color = COLOR_BAR_TRACK
		if fill_frac >= 0.99:
			fill.visible = true
			fill.anchor_right = 1.0
			fill.color = COLOR_GOLD_MATTE
		elif fill_frac > 0.05:
			fill.visible = true
			fill.anchor_right = fill_frac
			fill.color = Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.45 + fill_frac * 0.35)
		else:
			fill.visible = false


func _build_quickhack_slots() -> void:
	if _quickhack_bar == null:
		return
	for child: Node in _quickhack_bar.get_children():
		_quickhack_bar.remove_child(child)
		child.queue_free()
	_quickhack_slots.clear()

	for meta: Dictionary in QUICKHACK_META:
		var hid: StringName = meta["id"] as StringName
		var slot := Panel.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot.clip_contents = true
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var style: StyleBoxFlat = _make_editorial_panel_stylebox(
			Color(1.0, 1.0, 1.0, 0.05),
			Color(1.0, 1.0, 1.0, 0.07),
			Color(0.0, 0.0, 0.0, 0.0),
			0,
			2,
			0.0,
			0.0
		)
		slot.add_theme_stylebox_override(&"panel", style)

		var bottom_bar := ColorRect.new()
		bottom_bar.name = "ActiveBottomBar"
		bottom_bar.anchor_left = 0.0
		bottom_bar.anchor_top = 1.0
		bottom_bar.anchor_right = 1.0
		bottom_bar.anchor_bottom = 1.0
		bottom_bar.offset_left = 0.0
		bottom_bar.offset_top = -2.0
		bottom_bar.offset_right = 0.0
		bottom_bar.offset_bottom = 0.0
		bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bottom_bar.color = COLOR_GOLD_MATTE
		bottom_bar.visible = false
		slot.add_child(bottom_bar)

		var icon_tex: Texture2D = _get_icon(hid)
		var icon_rect := TextureRect.new()
		icon_rect.name = "HackIcon"
		icon_rect.anchor_left = 0.5
		icon_rect.anchor_top = 0.0
		icon_rect.anchor_right = 0.5
		icon_rect.anchor_bottom = 0.0
		icon_rect.offset_left = -9.0
		icon_rect.offset_top = 4.0
		icon_rect.offset_right = 9.0
		icon_rect.offset_bottom = 22.0
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.texture = icon_tex
		icon_rect.modulate = COLOR_OFF_WHITE
		icon_rect.visible = (icon_tex != null)
		slot.add_child(icon_rect)

		var name_lbl := Label.new()
		name_lbl.anchor_left = 0.0
		name_lbl.anchor_top = 0.0
		name_lbl.anchor_right = 1.0
		name_lbl.anchor_bottom = 0.0
		name_lbl.offset_left = 2.0
		name_lbl.offset_top = 23.0 if icon_tex != null else 8.0
		name_lbl.offset_right = -2.0
		name_lbl.offset_bottom = 35.0 if icon_tex != null else 26.0
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.text = String(meta["short"])
		_style_label(name_lbl, &"body_medium", 9, COLOR_OFF_WHITE, false)
		slot.add_child(name_lbl)

		var cost_lbl := Label.new()
		cost_lbl.anchor_left = 0.0
		cost_lbl.anchor_top = 0.0
		cost_lbl.anchor_right = 1.0
		cost_lbl.anchor_bottom = 1.0
		cost_lbl.offset_left = 2.0
		cost_lbl.offset_top = 35.0 if icon_tex != null else 28.0
		cost_lbl.offset_right = -2.0
		cost_lbl.offset_bottom = -2.0
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cost_lbl.clip_text = true
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_lbl.text = "%.0fR" % float(meta["cost"])
		_style_label(cost_lbl, &"mono_regular", 9, COLOR_SLATE_MUTED, false)
		slot.add_child(cost_lbl)

		_quickhack_bar.add_child(slot)
		_quickhack_slots.append({
			"id": hid,
			"cost": float(meta["cost"]),
			"panel": slot,
			"style": style,
			"bottom_bar": bottom_bar,
			"icon_rect": icon_rect,
			"name_lbl": name_lbl,
			"cost_lbl": cost_lbl,
		})


func _refresh_quickhack_slots() -> void:
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	for entry: Dictionary in _quickhack_slots:
		var hid: StringName = entry["id"] as StringName
		var cost: float = float(entry["cost"])
		var style: StyleBoxFlat = entry["style"] as StyleBoxFlat
		var bottom_bar: ColorRect = entry["bottom_bar"] as ColorRect
		var icon_rect: TextureRect = entry["icon_rect"] as TextureRect
		var name_lbl: Label = entry["name_lbl"] as Label
		var cost_lbl: Label = entry["cost_lbl"] as Label

		var unlocked: bool = true
		if gs != null and gs.has_method(&"has_quickhack"):
			unlocked = bool(gs.call(&"has_quickhack", hid))
		var affordable: bool = (_current_ram + 0.001 >= cost)
		var is_active: bool = (hid == _active_hack_id)

		if not unlocked:
			style.bg_color = Color(1.0, 1.0, 1.0, 0.025)
			style.border_color = Color(1.0, 1.0, 1.0, 0.04)
			bottom_bar.visible = false
			if icon_rect != null:
				icon_rect.modulate = Color(COLOR_SLATE_MUTED.r, COLOR_SLATE_MUTED.g, COLOR_SLATE_MUTED.b, 0.30)
			name_lbl.add_theme_color_override(&"font_color", Color(COLOR_SLATE_MUTED.r, COLOR_SLATE_MUTED.g, COLOR_SLATE_MUTED.b, 0.45))
			cost_lbl.text = "LOCK"
			cost_lbl.add_theme_color_override(&"font_color", Color(COLOR_SLATE_MUTED.r, COLOR_SLATE_MUTED.g, COLOR_SLATE_MUTED.b, 0.40))
		elif is_active:
			var ind_col: Color = COLOR_GOLD_MATTE if affordable else COLOR_CRIMSON
			style.bg_color = COLOR_GOLD_FILL if affordable else Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.14)
			style.border_color = Color(ind_col.r, ind_col.g, ind_col.b, 0.28)
			bottom_bar.visible = true
			bottom_bar.color = ind_col
			if icon_rect != null:
				icon_rect.modulate = COLOR_OFF_WHITE if affordable else COLOR_CRIMSON
			name_lbl.add_theme_color_override(&"font_color", COLOR_OFF_WHITE)
			cost_lbl.text = "%.0fR" % cost
			cost_lbl.add_theme_color_override(&"font_color", COLOR_GOLD_MATTE if affordable else COLOR_CRIMSON)
		else:
			style.bg_color = Color(1.0, 1.0, 1.0, 0.05)
			style.border_color = Color(1.0, 1.0, 1.0, 0.07)
			bottom_bar.visible = false
			if icon_rect != null:
				icon_rect.modulate = Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.72 if affordable else 0.34)
			name_lbl.add_theme_color_override(&"font_color", COLOR_SLATE_MUTED if affordable else Color(COLOR_SLATE_MUTED.r, COLOR_SLATE_MUTED.g, COLOR_SLATE_MUTED.b, 0.50))
			cost_lbl.text = "%.0fR" % cost
			cost_lbl.add_theme_color_override(&"font_color", COLOR_SLATE_MUTED if affordable else Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.72))


func _build_weapon_slot_badges() -> void:
	if _weapon_slots_row == null:
		return
	for child: Node in _weapon_slots_row.get_children():
		_weapon_slots_row.remove_child(child)
		child.queue_free()
	_weapon_slot_badges.clear()

	for meta: Dictionary in WEAPON_SLOT_LABELS:
		var slot := Control.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot.clip_contents = true
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var lbl := Label.new()
		lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lbl.offset_bottom = -3.0
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.text = String(meta["tag"])
		_style_floating_label(lbl, &"mono_bold", 10, COLOR_SLATE_MUTED)
		slot.add_child(lbl)

		var underline := ColorRect.new()
		underline.name = "ActiveUnderline"
		underline.anchor_left = 0.0
		underline.anchor_top = 1.0
		underline.anchor_right = 1.0
		underline.anchor_bottom = 1.0
		underline.offset_left = 2.0
		underline.offset_top = -2.0
		underline.offset_right = -2.0
		underline.offset_bottom = 0.0
		underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		underline.color = COLOR_GOLD_MATTE
		underline.visible = false
		slot.add_child(underline)

		_weapon_slots_row.add_child(slot)
		_weapon_slot_badges.append({
			"id": meta["id"],
			"label": lbl,
			"underline": underline,
		})


func _refresh_weapon_slot_badges() -> void:
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	var active_accent: Color = COLOR_GOLD_BRIGHT if _hack_mode_active else COLOR_GOLD_MATTE
	for entry: Dictionary in _weapon_slot_badges:
		var wid: StringName = entry["id"] as StringName
		var lbl: Label = entry["label"] as Label
		var underline: ColorRect = entry["underline"] as ColorRect
		var unlocked: bool = true
		if gs != null and gs.has_method(&"has_weapon"):
			unlocked = bool(gs.call(&"has_weapon", wid))
		var is_active: bool = (wid == _active_weapon_id)
		if is_active:
			lbl.add_theme_color_override(&"font_color", COLOR_OFF_WHITE)
			underline.visible = true
			underline.color = active_accent
		elif unlocked:
			lbl.add_theme_color_override(&"font_color", Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.44))
			underline.visible = false
		else:
			lbl.add_theme_color_override(&"font_color", Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.20))
			underline.visible = false


func _refresh_weapon_header() -> void:
	if _weapon_name_lbl != null:
		_weapon_name_lbl.text = _sanitize_editorial_text(_lookup_weapon_name(_active_weapon_id)).to_upper()
	if _weapon_icon_rect != null:
		var tex: Texture2D = _get_icon(_active_weapon_id)
		_weapon_icon_rect.texture = tex
		_weapon_icon_rect.visible = (tex != null)
		_weapon_icon_rect.modulate = COLOR_GOLD_MATTE if _hack_mode_active else COLOR_OFF_WHITE


func _update_ammo_labels(mag: int, reserve: int) -> void:
	if _ammo_mag_lbl != null:
		_ammo_mag_lbl.text = "%02d" % mag
		_ammo_mag_lbl.add_theme_color_override(&"font_color", COLOR_CRIMSON if mag == 0 else COLOR_OFF_WHITE)
	if _ammo_res_lbl != null:
		_ammo_res_lbl.text = "%03d" % reserve


func _refresh_grenade_label(grenade_id: StringName, count: int) -> void:
	var is_thermite: bool = (grenade_id == SchemasScript.GRENADE_THERMITE)
	var gname: String = "Thermite" if is_thermite else "EMP"
	var icon_col: Color = (COLOR_GOLD_MATTE if is_thermite else COLOR_OFF_WHITE) if count > 0 else Color(COLOR_SLATE_MUTED.r, COLOR_SLATE_MUTED.g, COLOR_SLATE_MUTED.b, 0.55)
	var text_col: Color = COLOR_SLATE_MUTED if count > 0 else Color(COLOR_SLATE_MUTED.r, COLOR_SLATE_MUTED.g, COLOR_SLATE_MUTED.b, 0.55)
	var has_icon: bool = false
	if _grenade_icon_rect != null:
		var gtex: Texture2D = _get_icon(&"grenade_thermite" if is_thermite else &"grenade_emp")
		_grenade_icon_rect.texture = gtex
		has_icon = (gtex != null)
		_grenade_icon_rect.visible = has_icon
		_grenade_icon_rect.modulate = icon_col
	if _grenade_lbl != null:
		_grenade_lbl.offset_right = 320.0 if has_icon else 340.0
		_grenade_lbl.text = "[G] %s \u00d7%d  \u00b7  [X] Swap  \u00b7  [R] Reload" % [gname, maxi(0, count)]
		_grenade_lbl.add_theme_color_override(&"font_color", text_col)


func _refresh_audio_logs_label(count: int) -> void:
	if _logs_lbl != null:
		_logs_lbl.text = "LOGS %d/10" % clampi(count, 0, 10)


func _refresh_provost_badge(unlocked: bool) -> void:
	if _provost_lbl == null:
		return
	if unlocked:
		_provost_lbl.text = "[P] PROVOST"
		_provost_lbl.add_theme_color_override(&"font_color", COLOR_GOLD_MATTE)
	else:
		_provost_lbl.text = "[Q] HACK  \u00b7  [T]"
		_provost_lbl.add_theme_color_override(&"font_color", COLOR_SLATE_MUTED)


func _show_status_toast(text: String, duration: float) -> void:
	_status_toast_text = _sanitize_editorial_text(text.strip_edges())
	_status_toast_timer = maxf(0.5, duration)
	_refresh_status_strip()


func _refresh_status_strip() -> void:
	if _status_strip_lbl == null:
		return
	if not _status_toast_text.is_empty():
		_status_strip_lbl.text = _status_toast_text
		_status_strip_lbl.add_theme_color_override(&"font_color", COLOR_GOLD_MATTE)
		return
	var tags: PackedStringArray = PackedStringArray()
	if _cached_overcharge_sec > 0:
		tags.append("OVERCHARGE +%d%% (%ds)" % [_cached_overcharge_pct, _cached_overcharge_sec])
	if _cached_ram_boost_sec > 0:
		tags.append("RAM BOOST +%d%% (%ds)" % [_cached_ram_boost_pct, _cached_ram_boost_sec])
	if _cached_custom_pin_active:
		var pin_txt: String = _sanitize_editorial_text(_cached_custom_pin_label) if not _cached_custom_pin_label.is_empty() else "GPS"
		if pin_txt.length() > 18:
			pin_txt = pin_txt.substr(0, 17) + "."
		tags.append("PIN: %s (%dm)" % [pin_txt, maxi(0, _cached_custom_pin_dist_m)])
	if _cached_in_tunnels:
		tags.append("STEAM TUNNELS (-12m RF SHIELD)")
	if _cached_in_cryo:
		tags.append("CRYO-FOG STEALTH")
	if tags.is_empty():
		_status_strip_lbl.text = "WEST LAFAYETTE"
		_status_strip_lbl.add_theme_color_override(&"font_color", COLOR_SLATE_MUTED)
	else:
		_status_strip_lbl.text = "  \u00b7  ".join(tags)
		var strip_col: Color = COLOR_GOLD_MATTE if _cached_overcharge_sec > 0 else COLOR_SLATE_MUTED
		_status_strip_lbl.add_theme_color_override(&"font_color", strip_col)


func _draw_crosshair() -> void:
	if _crosshair == null:
		return
	var sz: Vector2 = _crosshair.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	var center: Vector2 = sz * 0.5
	var gap: float = 4.5 + _crosshair_bloom
	var tick_len: float = 5.5
	var primary_col: Color = COLOR_GOLD_MATTE if _hack_mode_active else COLOR_OFF_WHITE
	var outline_col := Color(0.020, 0.024, 0.032, 0.72)

	# Precision center dot.
	_crosshair.draw_circle(center, 1.8, outline_col)
	_crosshair.draw_circle(center, 1.0, primary_col)

	# Crisp minimal 4-tick editorial reticle with soft shadow outline.
	var dirs: Array[Vector2] = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
	for d: Vector2 in dirs:
		var p0: Vector2 = center + d * gap
		var p1: Vector2 = center + d * (gap + tick_len)
		_crosshair.draw_line(p0, p1, outline_col, 2.4)
		_crosshair.draw_line(p0, p1, primary_col, 1.2)

	# Restrained matte-gold visor micro-brackets in Hack Visor mode (zero cyan clutter).
	if _hack_mode_active:
		var r: float = 15.0
		var b: float = 4.5
		var b_col: Color = COLOR_GOLD_BRIGHT if _hack_flash_timer > 0.0 else COLOR_GOLD_MATTE
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var corner: Vector2 = center + Vector2(sx * r, sy * r)
				_crosshair.draw_line(corner, corner + Vector2(-sx * b, 0.0), outline_col, 2.4)
				_crosshair.draw_line(corner, corner + Vector2(0.0, -sy * b), outline_col, 2.4)
				_crosshair.draw_line(corner, corner + Vector2(-sx * b, 0.0), b_col, 1.2)
				_crosshair.draw_line(corner, corner + Vector2(0.0, -sy * b), b_col, 1.2)

	# Brief muted-crimson diagonal kill-confirm ticks on enemy_eliminated.
	if _kill_confirm_timer > 0.0:
		var a: float = clampf(_kill_confirm_timer / 0.28, 0.0, 1.0)
		var k_col := Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, a)
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var diag := Vector2(sx, sy).normalized()
				_crosshair.draw_line(center + diag * 4.0, center + diag * 10.0, k_col, 1.6)


func _attach_bar_tick_overlays() -> void:
	# Clean continuous matte bars on standard meters; ONLY 2 razor 1px phase notches on BossHPBar.
	_attach_single_bar_overlay(_boss_hp_bar, 3, COLOR_CRIMSON, true)


func _attach_single_bar_overlay(bar: ProgressBar, segments: int, leading_col: Color, is_boss_hp: bool) -> void:
	if bar == null:
		return
	var existing_ov: Control = bar.get_node_or_null("TickOverlay") as Control
	if existing_ov != null:
		if not _bar_overlays.has(bar):
			var cb_ex := Callable(self, &"_draw_bar_overlay").bind(bar)
			if not existing_ov.draw.is_connected(cb_ex):
				existing_ov.draw.connect(cb_ex)
			_bar_overlays[bar] = {
				"overlay": existing_ov,
				"callable": cb_ex,
				"segments": segments,
				"color": leading_col,
				"is_boss_hp": is_boss_hp,
			}
			existing_ov.queue_redraw()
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

	var is_boss_hp: bool = bool(info.get("is_boss_hp", false))
	if not is_boss_hp:
		return

	# Strictly two razor-sharp 1 px vertical phase-threshold notches at 33.3% and 66.7%.
	for frac: float in [0.3333, 0.6667]:
		var nx: float = roundf(sz.x * frac)
		ov.draw_line(Vector2(nx - 1.0, 0.0), Vector2(nx - 1.0, sz.y), Color(0.055, 0.067, 0.086, 0.88), 1.0)
		ov.draw_line(Vector2(nx, 0.0), Vector2(nx, sz.y), Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.78), 1.0)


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
# Scene Binding & Editorial Minimalism Styling (GTA VI x Control)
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
	# HeatStars floating crisp star icons + subtle soft drop shadow (frameless, zero divider).
	if _heat_panel != null:
		_star_icons.clear()
		_star_shadows.clear()
		for i: int in range(_star_labels.size()):
			var sl: Label = _star_labels[i]
			var shadow_icon := TextureRect.new()
			shadow_icon.name = "StarShadow"
			shadow_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			shadow_icon.offset_left = 1.0
			shadow_icon.offset_top = 4.0
			shadow_icon.offset_right = -1.0
			shadow_icon.offset_bottom = 0.0
			shadow_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			shadow_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			shadow_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			shadow_icon.visible = false
			sl.add_child(shadow_icon)
			_star_shadows.append(shadow_icon)

			var icon := TextureRect.new()
			icon.name = "StarIcon"
			icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			icon.offset_left = 1.0
			icon.offset_top = 2.0
			icon.offset_right = -1.0
			icon.offset_bottom = -2.0
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.visible = false
			sl.add_child(icon)
			_star_icons.append(icon)

	# BossHealthBar subtle 16x16 muted-crimson crown emblem (frameless, zero divider).
	if _boss_panel != null:
		var crown_tex: Texture2D = _get_icon(&"boss_crown")
		_boss_crown_icon = _make_icon_rect("BossCrownIcon", 0.0, 4.0, 16.0, 20.0, crown_tex, COLOR_CRIMSON)
		_boss_panel.add_child(_boss_crown_icon)
		if _boss_name_lbl != null:
			_boss_name_lbl.offset_left = 22.0 if crown_tex != null else 0.0

	# WeaponPanel minimal right-aligned 14x14 grenade silhouette (frameless, zero dividers).
	if _weapon_panel != null:
		var g_tex: Texture2D = _get_icon(&"grenade_emp")
		_grenade_icon_rect = _make_icon_rect("GrenadeIconRect", 326.0, 97.0, 340.0, 111.0, g_tex, COLOR_OFF_WHITE)
		_weapon_panel.add_child(_grenade_icon_rect)
		if _grenade_lbl != null:
			_grenade_lbl.offset_right = 320.0 if g_tex != null else 340.0

	# WittConsultHint: frameless clean right-aligned micro-footer (no icon, no boxed keycap).
	if _witt_hint_lbl != null:
		_witt_hint_lbl.offset_left = 0.0
		_witt_hint_lbl.offset_right = 340.0
		_witt_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_witt_hint_lbl.text = "[K] Professor Witt   \u00b7   [M] Map   \u00b7   [F2] Display"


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


func _apply_frameless_panel(panel: Control) -> void:
	if panel == null:
		return
	_glass_fallback_styles.erase(panel.get_instance_id())
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		tf.call(&"apply_frameless_panel", panel)
		return
	panel.material = null
	panel.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())


func _apply_glass_panel(panel: Panel, accent: Color, opts: Dictionary = {}) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		var mat: Variant = tf.call(&"apply_glass_panel", panel, accent, opts)
		if mat != null:
			_glass_fallback_styles.erase(panel.get_instance_id())
			return
	var bg_col: Color = opts.get("bg_top", COLOR_MATTE_BG) as Color
	var border_col: Color = opts.get("border_color", COLOR_HAIRLINE) as Color
	var left_w: int = int(roundf(float(opts.get("left_accent_width", 0.0))))
	var radius_px: int = int(roundf(float(opts.get("corner_radius", 2.0))))
	var sb: StyleBoxFlat = _make_editorial_panel_stylebox(
		bg_col,
		border_col,
		accent if left_w > 0 else Color(0.0, 0.0, 0.0, 0.0),
		left_w,
		radius_px,
		0.0,
		0.0
	)
	panel.add_theme_stylebox_override(&"panel", sb)
	_glass_fallback_styles[panel.get_instance_id()] = sb


func _update_glass_accent(panel: Control, accent: Color, border_alpha: float = 0.12, pulse_speed: float = 0.0) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and panel.material != null:
		tf.call(&"update_glass_accent", panel, accent, border_alpha, pulse_speed)
	var pid: int = panel.get_instance_id()
	if _glass_fallback_styles.has(pid):
		var sb: StyleBoxFlat = _glass_fallback_styles[pid] as StyleBoxFlat
		if sb != null:
			sb.border_color = Color(accent.r, accent.g, accent.b, clampf(border_alpha, 0.0, 0.28))


func _make_editorial_panel_stylebox(
	bg: Color = COLOR_MATTE_BG,
	border: Color = COLOR_HAIRLINE,
	left_accent: Color = Color(0.0, 0.0, 0.0, 0.0),
	left_w: int = 0,
	radius_px: int = 2,
	pad_h: float = 0.0,
	pad_v: float = 0.0
) -> StyleBoxFlat:
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		var res: Variant = tf.call(&"make_editorial_panel_stylebox", bg, border, left_accent, left_w, radius_px, pad_h, pad_v)
		if res is StyleBoxFlat:
			return res as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	var safe_r: int = clampi(radius_px, 0, 8)
	if left_w > 0 and left_accent.a > 0.005:
		sb.border_color = left_accent
		sb.border_width_left = maxi(left_w, 1)
	elif border.a > 0.005:
		sb.border_color = border
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
	sb.corner_detail = 4
	sb.corner_radius_top_left = safe_r
	sb.corner_radius_top_right = safe_r
	sb.corner_radius_bottom_right = safe_r
	sb.corner_radius_bottom_left = safe_r
	sb.anti_aliasing = true
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _sanitize_editorial_text(text: String) -> String:
	if text.is_empty():
		return text
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		var res: Variant = tf.call(&"sanitize_editorial_text", text)
		if res is String:
			return res as String
	var pair: String = "/" + "/"
	if not text.contains(pair):
		return text
	return text.replace(" " + pair + " ", "  \u00b7  ").replace(pair, " \u00b7 ")


func _apply_tactical_theme() -> void:
	# Matte architectural charcoal panels (strictly 4 framed widgets).
	_apply_glass_panel(_minimap_slot, COLOR_GOLD_MATTE, {
		"bg_top": COLOR_MATTE_BG,
		"bg_bot": Color(0.047, 0.059, 0.078, 0.82),
		"border_color": COLOR_HAIRLINE_RADAR,
		"corner_radius": 2.0,
		"border_thickness": 1.0,
	})
	_apply_glass_panel(_vitals_panel, COLOR_GOLD_MATTE, {
		"bg_top": COLOR_MATTE_DOCK,
		"bg_bot": Color(0.047, 0.059, 0.078, 0.76),
		"border_color": COLOR_HAIRLINE_DOCK,
		"corner_radius": 2.0,
		"border_thickness": 1.0,
	})
	_apply_glass_panel(_lock_panel, COLOR_CRIMSON, {
		"bg_top": COLOR_MATTE_BG,
		"bg_bot": Color(0.047, 0.059, 0.078, 0.84),
		"border_color": COLOR_HAIRLINE,
		"corner_radius": 2.0,
		"border_thickness": 1.0,
		"left_accent_width": 2.0,
	})
	_apply_glass_panel(_prompt_panel, COLOR_GOLD_MATTE, {
		"bg_top": COLOR_MATTE_BG,
		"bg_bot": Color(0.047, 0.059, 0.078, 0.82),
		"border_color": COLOR_HAIRLINE_RADAR,
		"corner_radius": 2.0,
		"border_thickness": 1.0,
	})

	# Frameless floating editorial HUD zones (zero container boxes!).
	_apply_frameless_panel(_heat_panel)
	_apply_frameless_panel(_objective_panel)
	_apply_frameless_panel(_boss_panel)
	_apply_frameless_panel(_speedo_panel)
	_apply_frameless_panel(_weapon_panel)
	_apply_frameless_panel(_witt_hint_panel)

	# Slim clean continuous matte progress bars (zero neon cyan, zero chop ticks).
	_style_progress_bar(_hp_bar, COLOR_OFF_WHITE, COLOR_BAR_TRACK)
	_style_progress_bar(_armor_bar, COLOR_STEEL_ARMOR, COLOR_BAR_TRACK)
	_style_progress_bar(_boss_shield_bar, COLOR_STEEL_ARMOR, COLOR_BOSS_TRACK)
	_style_progress_bar(_boss_hp_bar, COLOR_CRIMSON, COLOR_BOSS_TRACK)
	_style_progress_bar(_rpm_bar, COLOR_OFF_WHITE, COLOR_BOSS_TRACK)
	_style_progress_bar(_hull_bar, COLOR_STEEL_ARMOR, COLOR_BOSS_TRACK)
	_style_progress_bar(_lock_bar, COLOR_CRIMSON, COLOR_BAR_TRACK)

	# Editorial typography hierarchy: matte panels use _style_label, frameless panels use _style_floating_label.
	if _minimap_slot != null:
		var mf: Label = _minimap_slot.get_node_or_null("MinimapFooterLabel") as Label
		if mf != null:
			_style_label(mf, &"body_regular", 10, COLOR_SLATE_MUTED, false)

	_style_floating_label(_mission_title_lbl, &"display_semibold", 12, COLOR_GOLD_BRIGHT)
	_style_floating_label(_objective_lbl, &"body_medium", 14, COLOR_OFF_WHITE)
	_style_floating_label(_status_strip_lbl, &"micro", 11, COLOR_OFF_WHITE)

	for sl: Label in _star_labels:
		_style_floating_label(sl, &"display_bold", 18, COLOR_GOLD_BRIGHT)
	_style_floating_label(_heat_tier_lbl, &"micro", 11, COLOR_OFF_WHITE)

	_style_floating_label(_boss_name_lbl, &"display_bold", 14, COLOR_OFF_WHITE)
	_style_floating_label(_boss_phase_lbl, &"display_bold", 11, COLOR_GOLD_MATTE)
	if _boss_phase_lbl != null and _boss_phase_lbl.has_theme_stylebox_override(&"normal"):
		_boss_phase_lbl.remove_theme_stylebox_override(&"normal")
	_style_floating_label(_boss_hp_val_lbl, &"mono_bold", 10, COLOR_SLATE_MUTED)

	_style_label(_hp_title_lbl, &"micro", 9, COLOR_SLATE_MUTED, false)
	_style_label(_armor_title_lbl, &"micro", 9, COLOR_SLATE_MUTED, false)
	_style_label(_hp_val_lbl, &"mono_bold", 10, COLOR_OFF_WHITE, false)
	_style_label(_armor_val_lbl, &"mono_bold", 10, COLOR_SLATE_MUTED, false)
	_style_label(_ram_header_lbl, &"mono_regular", 10, COLOR_SLATE_MUTED, false)
	_style_label(_visor_badge_lbl, &"micro", 10, COLOR_GOLD_MATTE, false)
	_visor_badge_active_style = _make_editorial_panel_stylebox(
		COLOR_GOLD_FILL,
		Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.45),
		Color(0.0, 0.0, 0.0, 0.0),
		0,
		2,
		4.0,
		0.0
	)
	_style_label(_grit_lbl, &"mono_bold", 9, COLOR_GOLD_MATTE, false)
	_style_label(_logs_lbl, &"mono_regular", 9, COLOR_SLATE_MUTED, false)
	_style_label(_provost_lbl, &"micro", 9, COLOR_SLATE_MUTED, false)

	_style_floating_label(_veh_name_lbl, &"display_semibold", 11, COLOR_OFF_WHITE)
	_style_floating_label(_cam_badge_lbl, &"micro", 10, Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.86))
	_style_floating_label(_speed_val_lbl, &"mono_bold", 44, COLOR_OFF_WHITE)
	if _speedo_panel != null:
		_style_floating_label(_speedo_panel.get_node_or_null("SpeedUnitLabel") as Label, &"mono_regular", 12, Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.86))
		_style_floating_label(_speedo_panel.get_node_or_null("RPMLabel") as Label, &"micro", 9, Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.84))
		_style_floating_label(_speedo_panel.get_node_or_null("HullLabel") as Label, &"micro", 9, Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.84))
	_style_floating_label(_gear_badge_lbl, &"display_bold", 24, COLOR_GOLD_BRIGHT)
	if _gear_badge_lbl != null and _gear_badge_lbl.has_theme_stylebox_override(&"normal"):
		_gear_badge_lbl.remove_theme_stylebox_override(&"normal")

	_style_floating_label(_weapon_name_lbl, &"display_semibold", 11, COLOR_GOLD_BRIGHT)
	_style_floating_label(_ammo_mag_lbl, &"display_bold", 42, COLOR_OFF_WHITE)
	if _weapon_panel != null:
		_style_floating_label(_weapon_panel.get_node_or_null("AmmoSlashLabel") as Label, &"mono_regular", 20, Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.65))
	_style_floating_label(_ammo_res_lbl, &"mono_bold", 20, Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.88))
	_style_floating_label(_grenade_lbl, &"body_regular", 10, Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.86))

	_style_floating_label(_witt_hint_lbl, &"body_regular", 10, Color(COLOR_OFF_WHITE.r, COLOR_OFF_WHITE.g, COLOR_OFF_WHITE.b, 0.86))
	_style_label(_lock_warn_lbl, &"display_bold", 10, COLOR_CRIMSON, false)
	_style_label(_lock_pct_lbl, &"mono_bold", 10, COLOR_OFF_WHITE, false)
	_style_label(_prompt_key_lbl, &"mono_bold", 12, COLOR_GOLD_MATTE, false)
	if _prompt_key_lbl != null:
		_prompt_key_style = _make_editorial_panel_stylebox(
			COLOR_GOLD_FILL,
			COLOR_GOLD_MATTE,
			Color(0.0, 0.0, 0.0, 0.0),
			0,
			2,
			4.0,
			2.0
		)
		_prompt_key_lbl.add_theme_stylebox_override(&"normal", _prompt_key_style)
	_style_label(_prompt_action_lbl, &"body_medium", 13, COLOR_OFF_WHITE, false)


func _style_progress_bar(bar: ProgressBar, fill_col: Color, track_col: Color = COLOR_BAR_TRACK) -> void:
	if bar == null:
		return
	bar.show_percentage = false
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		tf.call(&"style_progress_bar", bar, fill_col, track_col, 1)
		var existing_fill: StyleBox = bar.get_theme_stylebox(&"fill")
		if existing_fill is StyleBoxFlat:
			bar.add_theme_stylebox_override(&"fill", existing_fill.duplicate())
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = track_col
	bg.corner_detail = 4
	bg.corner_radius_top_left = 1
	bg.corner_radius_top_right = 1
	bg.corner_radius_bottom_right = 1
	bg.corner_radius_bottom_left = 1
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
	fill.corner_detail = 4
	fill.corner_radius_top_left = 1
	fill.corner_radius_top_right = 1
	fill.corner_radius_bottom_right = 1
	fill.corner_radius_bottom_left = 1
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
		lbl.add_theme_constant_override(&"shadow_offset_x", 0)
		lbl.add_theme_constant_override(&"shadow_offset_y", 1)


func _style_floating_label(lbl: Label, role: StringName, font_px: int, color: Color) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		tf.call(&"style_floating_label", lbl, role, font_px, color)
		return
	_style_label(lbl, role, font_px, color, true)
	var outline_sz: int = 1 if font_px <= 12 else (2 if font_px <= 18 else 3)
	lbl.add_theme_color_override(&"font_shadow_color", Color(0.012, 0.015, 0.024, 0.88))
	lbl.add_theme_constant_override(&"shadow_offset_x", 1)
	lbl.add_theme_constant_override(&"shadow_offset_y", 1)
	lbl.add_theme_constant_override(&"shadow_outline_size", outline_sz)
