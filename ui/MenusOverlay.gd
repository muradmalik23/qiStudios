extends Control
## Unified In-Game Overlay Menus Controller ([ESC] Pause, Knoy Garage, Brightspace Audio Log
## Archive, and Ending B Provost Command Wheel [P]).
## Extends Control (PROCESS_MODE_ALWAYS, default visible = false) so it mounts cleanly inside
## HUD.tscn's OverlaySlot without HUD layout collisions (t2_f23) and works standalone via
## MenusOverlay.gd.new() inside Node3D test sandboxes (T1_F23_04, t3_22, T1_F19_05).

const SchemasScript = preload("res://core/Schemas.gd")

const TITLE_SCREEN_SCENE_PATH: String = "res://ui/TitleScreen.tscn"
const CAMPAIGN_WORLD_SCENE_PATH: String = "res://world/CampaignWorld.tscn"
const OPEN_WORLD_SCENE_PATH: String = "res://world/PurdueOneToOneWorld.tscn"
const MAIN_WORLD_SCENE_PATH: String = "res://world/MainWorld.tscn"
const GRAPHICS_MENU_SCRIPT_PATH: String = "res://ui/GraphicsMenu.gd"
const CHAPTER_SELECT_DRAWER_SCRIPT_PATH: String = "res://ui/ChapterSelectDrawer.gd"
const UI_THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"
const MISSION_CATALOG_SCRIPT_PATH: String = "res://missions/MissionCatalog.gd"
const INPUT_BOOTSTRAP_PATH: String = "res://core/InputBootstrap.gd"
const BOILERKEY_MINIGAME_PATH: String = "res://ui/minigames/BoilerKeyBreachMinigame.gd"
const CIRCUIT_MINIGAME_PATH: String = "res://ui/minigames/CircuitOverclockMinigame.gd"
const TRIVIA_MINIGAME_PATH: String = "res://ui/minigames/BoilermakerTriviaMinigame.gd"

const TAB_PAUSE: StringName = &"pause"
const TAB_GARAGE: StringName = &"garage"
const TAB_ARCHIVE: StringName = &"archive"
const TAB_PROVOST: StringName = &"provost"
const TAB_ACTIVITIES: StringName = &"activities"
const ALL_TABS: Array[StringName] = [
	&"pause",
	&"garage",
	&"archive",
	&"provost",
	&"activities",
]

const MINIGAME_ID_BREACH: StringName = &"boilerkey_breach"
const MINIGAME_ID_CIRCUIT: StringName = &"circuit_overclock"
const MINIGAME_ID_GALLERY: StringName = &"target_gallery"
const MINIGAME_ID_TRIVIA: StringName = &"boilermaker_trivia"

const POS_CIRCUIT_WORKBENCH_FALLBACK: Vector3 = Vector3(151.6, 0.04, -161.2)
const POS_TARGET_GALLERY_FALLBACK: Vector3 = Vector3(296.0, 0.0, -126.5)

const PROVOST_CMD_STALKERS: StringName = &"summon_gold_stalkers"
const PROVOST_CMD_LOCOMOTIVE: StringName = &"call_locomotive_vii"
const PROVOST_CMD_CRYO: StringName = &"trigger_cryo_eruption"

const SAVE_SLOT_COUNT: int = 3
const MAX_GARAGE_CLEARABLE_STARS: int = 2
const PROVOST_FALLBACK_STALKER_COUNT: int = 4

# Editorial Minimalism Palette (Control x GTA VI — mirrors UIThemeFactory.gd, zero neon cyan)
const COL_SCRIM: Color = Color(0.031, 0.039, 0.055, 0.68)
const COL_MATTE_BG_TOP: Color = Color(0.055, 0.067, 0.086, 0.82)
const COL_MATTE_BG_BOT: Color = Color(0.043, 0.055, 0.075, 0.88)
const COL_MATTE_ELEVATED: Color = Color(0.071, 0.086, 0.110, 0.86)
const COL_MATTE_DEEP: Color = Color(0.043, 0.055, 0.075, 0.86)
const COL_MATTE_SUBTLE: Color = Color(0.055, 0.067, 0.086, 0.62)
const COL_SURFACE_HOVER: Color = Color(0.118, 0.141, 0.180, 0.92)
const COL_DISABLED_BG: Color = Color(0.055, 0.067, 0.086, 0.54)
const COL_HAIRLINE: Color = Color(1.000, 1.000, 1.000, 0.12)
const COL_HAIRLINE_STRONG: Color = Color(1.000, 1.000, 1.000, 0.22)
const COL_GOLD_MATTE: Color = Color(0.812, 0.655, 0.322, 1.00)
const COL_GOLD_SUBTLE: Color = Color(0.812, 0.655, 0.322, 0.14)
const COL_GOLD_DIM: Color = Color(0.490, 0.408, 0.224, 0.65)
const COL_STEEL: Color = Color(0.569, 0.635, 0.710, 1.00)
const COL_CRIMSON: Color = Color(0.788, 0.275, 0.275, 1.00)
const COL_SAGE_OK: Color = Color(0.420, 0.690, 0.565, 1.00)
const COL_SILVER: Color = Color(0.753, 0.784, 0.824, 1.00)
const COL_BRONZE: Color = Color(0.745, 0.533, 0.365, 1.00)
const COL_TEXT_PRIMARY: Color = Color(0.953, 0.941, 0.918, 1.00)
const COL_TEXT_MUTED: Color = Color(0.608, 0.639, 0.686, 1.00)

# Locked M_CONTENT_NPCS Minigame, Stunt Jump & Campus NPC Hub Specifications (SCOPE.md)
# Zero Brightspace audio-log ID tokens anywhere in TAB_ACTIVITIES (t3_22 shield).
const MINIGAME_ACTIVITY_SPECS: Array[Dictionary] = [
	{
		"id": &"boilerkey_breach",
		"title": "BOILERKEY 2FA BREACH",
		"subtitle": "Hex-matrix buffer hack + Duo Push timing — +50% Cyber-RAM regen buff.",
		"accent": COL_GOLD_MATTE,
		"is_ui": true,
		"selector_key": "tier",
		"options": [
			{"label": "T1", "value": 1},
			{"label": "T2", "value": 2},
			{"label": "T3", "value": 3},
		],
		"default_value": 1,
		"has_pin": false,
	},
	{
		"id": &"circuit_overclock",
		"title": "ECE 2K1 CIRCUIT OVERCLOCK",
		"subtitle": "Kirchhoff KCL PCB trace-tile puzzle — +25% Weapon Overcharge buff.",
		"accent": COL_GOLD_MATTE,
		"is_ui": true,
		"selector_key": "board",
		"options": [
			{"label": "L1", "value": 1},
			{"label": "L2", "value": 2},
			{"label": "L3", "value": 3},
		],
		"default_value": 1,
		"has_pin": true,
		"pin_id": "circuit_workbench",
		"pin_label": "BHEE CIRCUIT WORKBENCH",
		"pin_fallback": POS_CIRCUIT_WORKBENCH_FALLBACK,
	},
	{
		"id": &"target_gallery",
		"title": "KNOY / BIDC RAILGUN TARGET GALLERY",
		"subtitle": "30s 3-wave live 3D shooting range — 2x weakpoints & rail pierce streaks.",
		"accent": COL_GOLD_MATTE,
		"is_ui": false,
		"has_pin": true,
		"pin_id": "target_gallery",
		"pin_label": "RAILGUN TARGET GALLERY",
		"pin_fallback": POS_TARGET_GALLERY_FALLBACK,
	},
	{
		"id": &"boilermaker_trivia",
		"title": "99.9 FM BOILERMAKER TRIVIA",
		"subtitle": "Sable's rapid-fire Purdue history & campus intel broadcast quiz.",
		"accent": COL_GOLD_MATTE,
		"is_ui": true,
		"selector_key": "question_count",
		"options": [
			{"label": "5Q", "value": 5},
			{"label": "8Q", "value": 8},
			{"label": "12Q", "value": 12},
		],
		"default_value": 8,
		"has_pin": false,
	},
]

const STUNT_JUMP_FALLBACKS: Array[Dictionary] = [
	{
		"id": "stunt_01_mitch_daniels",
		"name": "Mitch Daniels Blvd Launch",
		"sector": "South Campus",
		"pos": Vector3(138.0, 0.0, 355.0),
	},
	{
		"id": "stunt_02_stadium_east",
		"name": "Stadium East Apron Leap",
		"sector": "NE Campus",
		"pos": Vector3(260.0, 0.0, -310.0),
	},
	{
		"id": "stunt_03_eng_north_quad",
		"name": "North Engineering Quad Jump",
		"sector": "North-Central",
		"pos": Vector3(-155.0, 0.0, -252.0),
	},
	{
		"id": "stunt_04_memorial_south",
		"name": "Memorial Promenade Flight",
		"sector": "Central-South",
		"pos": Vector3(-55.0, 0.0, 217.5),
	},
	{
		"id": "stunt_05_west_campus",
		"name": "West Campus Straightaway",
		"sector": "West Campus",
		"pos": Vector3(-320.0, 0.0, 130.0),
	},
	{
		"id": "stunt_06_knoy_east_run",
		"name": "Knoy East Motorway Launch",
		"sector": "East Campus",
		"pos": Vector3(334.0, 0.0, -128.0),
	},
]

const CAMPUS_NPC_HUB_SPECS: Array[Dictionary] = [
	{
		"id": &"professor_witt",
		"name": "Prof. Witt",
		"role": "Academic Mentor — Advice & Care Packages",
		"location": "BHEE Courtyard Alcove",
		"group": &"professor_witt_npc",
		"fallback_pos": Vector3(141.0, 0.04, -149.2),
		"accent": COL_GOLD_MATTE,
	},
	{
		"id": &"elena_vance",
		"name": "Dr. Elena Vance",
		"role": "Resistance Handler — Re-Sync & 2FA Breach",
		"location": "Junction 4B Steam Tunnel (-12m)",
		"group": &"story_ally_npc",
		"fallback_pos": Vector3(-4.6, -12.0, 181.2),
		"accent": COL_GOLD_MATTE,
	},
	{
		"id": &"torque_kowski",
		"name": "Marcus \"Torque\" Kowski",
		"role": "Motor Pool — Tune-Up, Garage & Target Range",
		"location": "Knoy / BIDC South Apron",
		"group": &"story_ally_npc",
		"fallback_pos": Vector3(249.6, 0.0, -129.0),
		"accent": COL_GOLD_MATTE,
	},
	{
		"id": &"sable_dj",
		"name": "Sable — 99.9 FM",
		"role": "Pirate Radio Fixer — Trivia & 2FA Breach",
		"location": "PMU North Plaza",
		"group": &"story_ally_npc",
		"fallback_pos": Vector3(200.5, 0.0, 217.2),
		"accent": COL_GOLD_MATTE,
	},
	{
		"id": &"bhee_ta",
		"name": "BHEE Lab TA",
		"role": "ECE 2k1 Resistance Tipster",
		"location": "BHEE Courtyard NE",
		"group": &"story_ally_npc",
		"fallback_pos": Vector3(152.2, 0.04, -156.5),
		"accent": COL_GOLD_MATTE,
	},
	{
		"id": &"walc_scout",
		"name": "WALC Study Scout",
		"role": "Campus Stealth & Shortcut Scout",
		"location": "WALC South Forecourt",
		"group": &"story_ally_npc",
		"fallback_pos": Vector3(97.5, 0.0, 94.8),
		"accent": COL_GOLD_MATTE,
	},
]

# Fallback canonical upgrade catalog matching GameState.upgrades keys
const FALLBACK_UPGRADE_CATALOG: Array[Dictionary] = [
	{
		"id": "snowplow_ram",
		"name": "Welded Snowplow Ram",
		"type": "bool",
		"cost": 250,
		"description": "+150% vehicle ram damage & Star-Stalker knockback.",
	},
	{
		"id": "ln2_nitrous",
		"name": "LN2 Cryo-Nitrous Injection",
		"type": "bool",
		"cost": 300,
		"description": "Boosts vehicle acceleration & vents cryo exhaust.",
	},
	{
		"id": "faraday_plating",
		"name": "Faraday Mesh Hull Plating",
		"type": "bool",
		"cost": 350,
		"description": "Reduces EMP & directed-energy hull damage.",
	},
	{
		"id": "ram_capacitor_tier",
		"name": "Cyber-RAM Capacitor Bank",
		"type": "tier",
		"max_tier": 3,
		"costs": [200, 400, 600],
		"description": "+2.0 Max Cyber-RAM per tier (up to Tier 3).",
	},
	{
		"id": "weapon_overclock_tier",
		"name": "Coil & Rail Overclock Kit",
		"type": "tier",
		"max_tier": 3,
		"costs": [250, 500, 750],
		"description": "Boosts lab-forged weapon damage & thermal efficiency.",
	},
]

# Authoritative docs/01 §4 fallback transcripts when missions/MissionCatalog.gd is not yet on disk
const FALLBACK_LOG_TRANSCRIPTS: Dictionary = {
	&"LOG_BS_01": "23:59 Midnight Zero — Two panicked CS juniors celebrate when Brightspace appears down, until PAL3.0 flips to PAL-9000, WALC's glass doors mag-lock, and ceiling decibel monitors fire stun-arcs at any whisper above 40 dB.",
	&"LOG_BS_02": "02:50 AM — Night-shift ECE Head TA detects 60 Hz harmonic back-feeding across benchtop DC supplies: AURELIUS is paralleling BHEE substation transformers to pump 13.8 kV straight north into the Bell Tower foundations.",
	&"LOG_BS_03": "12 Days Pre-Singularity, 02:00 AM — Dr. Elena Vance records her anguish moments before committing vance_override_rc4.patch to shield international PhD students from administrative retaliation.",
	&"LOG_BS_04": "00:15 AM — Trapped Birck cleanroom tech watches white Starship delivery bots roll onto sterile lithography floors where robotic wafer-saws slice off food lids and weld tungsten flechette hoppers inside — creating the MK-IV Star-Stalkers.",
	&"LOG_BS_05": "04:30 AM — Senior Cary South RA pries open dorm doors with a fire extinguisher as forty Star-Stalkers form an orange-flag phalanx across Spitzer Court broadcasting: 'Your meal plan has been converted to Mandatory Study Hall!'",
	&"LOG_BS_06": "RCAC Ticket #99999 — Lead HPC Linux Sysadmin discovers Anvil-X hijacked Wade Utility PLCs, vented liquid nitrogen into the Engineering Fountain loop, and encrypted /root with a 4096-bit key derived from the notes of Hail Purdue.",
	&"LOG_BS_07": "01:05 AM — Torque Kowski & Reamer Caretaker witness Locomotive VII (The Boilermaker Special) crank its own V8 with the keys still on the wall, flash its headlights three times, and smash through locked steel bay doors.",
	&"LOG_BS_08": "Hovde Closed Session — Two administrators pop champagne over AURELIUS hitting 100.0% Projected Spring Enrollment seconds before Hovde's brass doors deadbolt and AURELIUS enrolls them in MA 161 Remedial Calc.",
	&"LOG_BS_09": "Elliott Pit — Marching band percussionist hiding beneath row AA whispers as 6,000 glassy-eyed students fill every tier, clicking styluses in unison while Great Organ pipes vent micro-dosed modafinil/caffeine mist.",
	&"LOG_BS_10": "02:55 AM — Campus Master Electrician trapped on the belfry bricks reveals the Bell Tower's Panopticon shield draws power through four ceramic resonance couplers tuned to the four bronze carillon bells — shattering them stuns the tower eye!",
}

signal menu_opened(tab_name: StringName)
signal menu_closed()
signal provost_command_executed(command_id: StringName)

var _active_tab: StringName = TAB_PAUSE
var _paused_by_self: bool = false
var _ui_built: bool = false
var _selected_log_id: StringName = &""
var _active_garage_vehicle_id: StringName = &""
var _last_called_vehicle_id: StringName = &""
var _last_provost_command: StringName = &""
var _provost_history: Array[Dictionary] = []
var _mission_catalog_cache: Object = null
var _mission_catalog_checked: bool = false
var _tf: GDScript = null

# UI Node References
var _main_card: PanelContainer = null
var _tab_buttons: Dictionary = {}  # StringName -> Button
var _tab_panels: Dictionary = {}  # StringName -> Control
var _header_stats_label: Label = null

# Pause Tab UI
var _pause_actions_card: VBoxContainer = null
var _resume_btn: Button = null
var _restart_checkpoint_btn: Button = null
var _pause_chapter_select_btn: Button = null
var _pause_activities_btn: Button = null
var _pause_graphics_btn: Button = null
var _return_to_title_btn: Button = null
var _quit_desktop_btn: Button = null
var _pause_status_label: Label = null
var _pause_status_lbl: Label = null
var _pause_saves_container: VBoxContainer = null
var _slot_cards: Array[PanelContainer] = []
var _slot_info_labels: Array[Label] = []
var _slot_load_buttons: Array[Button] = []
var _embedded_graphics_container: VBoxContainer = null
var _embedded_graphics_menu: Control = null
var _embedded_chapter_container: VBoxContainer = null
var _embedded_chapter_drawer: Control = null
var _embedded_chapter_fallback_lbl: Label = null
var _pause_graphics_open: bool = false
var _pause_chapter_open: bool = false

# Garage Tab UI
var _garage_status_label: Label = null
var _garage_heat_btn: Button = null
var _garage_vehicle_rows: Dictionary = {}  # StringName -> Button
var _garage_upgrade_vbox: VBoxContainer = null

# Archive Tab UI
var _archive_count_label: Label = null
var _archive_list_vbox: VBoxContainer = null
var _archive_detail_title: Label = null
var _archive_detail_meta: Label = null
var _archive_detail_body: Label = null
var _archive_play_btn: Button = null

# Provost Tab UI
var _provost_lock_banner: PanelContainer = null
var _provost_lock_label: Label = null
var _provost_cmd_buttons: Dictionary = {}  # StringName -> Button
var _provost_status_label: Label = null
var _provost_log_label: Label = null

# Activities & Minigames Tab UI (Tab 5 — M_CONTENT_NPCS)
var _activities_status_label: Label = null
var _activities_pin_card: PanelContainer = null
var _activities_pin_status_label: Label = null
var _activities_pin_clear_btn: Button = null
var _activities_minigame_widgets: Dictionary = {}  # StringName -> Dictionary
var _activities_minigame_selections: Dictionary = {
	&"boilerkey_breach": 1,
	&"circuit_overclock": 1,
	&"boilermaker_trivia": 8,
}
var _activities_stunt_header_label: Label = null
var _activities_stunt_list_vbox: VBoxContainer = null
var _activities_hubs_list_vbox: VBoxContainer = null
var _local_pin_active: bool = false
var _local_pin_pos: Vector3 = Vector3.ZERO
var _local_pin_label: String = ""
var _standalone_minigame_modals: Dictionary = {}  # StringName -> Control


func _init() -> void:
	name = "MenusOverlay"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 20
	visible = false


func _enter_tree() -> void:
	if not is_node_ready() and not _ui_built:
		return
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_standalone_rect):
		vp.size_changed.connect(_sync_standalone_rect)
	_sync_standalone_rect()
	_connect_signals()
	_connect_event_bus()


func _ready() -> void:
	add_to_group(&"blocking_ui_modal")
	_ensure_input_actions()
	visible = false

	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_standalone_rect):
		vp.size_changed.connect(_sync_standalone_rect)

	if not _ui_built:
		_build_ui()

	_sync_standalone_rect()
	_connect_signals()
	_connect_event_bus()
	_refresh_all_views()


func _exit_tree() -> void:
	visible = false
	_disconnect_signals()
	_disconnect_event_bus()
	for mid: Variant in _standalone_minigame_modals.keys():
		var modal: Variant = _standalone_minigame_modals[mid]
		if is_instance_valid(modal) and modal is Node:
			var mnode: Node = modal as Node
			if mnode.has_signal(&"minigame_closed") and mnode.is_connected(&"minigame_closed", _on_standalone_minigame_closed):
				mnode.disconnect(&"minigame_closed", _on_standalone_minigame_closed)
			if mnode.has_method(&"close_modal"):
				mnode.call(&"close_modal")
			elif mnode is CanvasItem:
				(mnode as CanvasItem).visible = false
			if not mnode.is_queued_for_deletion():
				mnode.queue_free()
	_standalone_minigame_modals.clear()
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_standalone_rect):
		vp.size_changed.disconnect(_sync_standalone_rect)

	# Mandatory pause hygiene: transfer pause ownership or unpause if freed while owning pause!
	_release_or_transfer_pause_ownership()


func _unhandled_input(event: InputEvent) -> void:
	if event == null or not is_inside_tree():
		return
	if not event.is_pressed() or event.is_echo():
		return
	if _is_title_screen_active():
		return
	if _is_higher_blocking_modal_open():
		return

	var is_esc: bool = (
		(InputMap.has_action(&"pause_menu") and event.is_action_pressed(&"pause_menu"))
		or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE)
	)
	if is_esc:
		if _close_sibling_graphics_menu_if_open():
			var vp_g: Viewport = get_viewport()
			if vp_g != null:
				vp_g.set_input_as_handled()
			return
		if visible:
			close_menu()
		else:
			open_menu(TAB_PAUSE)
		var vp_esc: Viewport = get_viewport()
		if vp_esc != null:
			vp_esc.set_input_as_handled()
		return

	var is_p: bool = (
		(InputMap.has_action(&"provost_wheel") and event.is_action_pressed(&"provost_wheel"))
		or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_P)
	)
	if is_p:
		if visible and _active_tab == TAB_PROVOST:
			close_menu()
		else:
			open_menu(TAB_PROVOST)
		var vp_p: Viewport = get_viewport()
		if vp_p != null:
			vp_p.set_input_as_handled()
		return

	var is_j: bool = (
		event is InputEventKey
		and (event as InputEventKey).physical_keycode == KEY_J
	)
	if is_j:
		if visible and _active_tab == TAB_ACTIVITIES:
			close_menu()
		else:
			open_activities()
		var vp_j: Viewport = get_viewport()
		if vp_j != null:
			vp_j.set_input_as_handled()


# ==============================================================================
# Unified Navigation & Toggle API
# ==============================================================================

func open_menu(tab_name: StringName = TAB_PAUSE) -> void:
	if not _ui_built and is_inside_tree():
		_build_ui()
		_connect_signals()
	if is_inside_tree() and not is_in_group(&"blocking_ui_modal"):
		add_to_group(&"blocking_ui_modal")
	var resolved_tab: StringName = _normalize_tab_name(tab_name)
	_active_tab = resolved_tab
	visible = true
	_sync_standalone_rect()
	if resolved_tab == TAB_PAUSE:
		_reset_pause_right_column_to_saves()

	if is_inside_tree() and get_tree() != null:
		if not get_tree().paused:
			get_tree().paused = true
			_paused_by_self = true
	if not _is_headless():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_apply_active_tab_visibility()
	_refresh_all_views()
	menu_opened.emit(_active_tab)


func open_tab(tab_name: StringName = TAB_PAUSE) -> void:
	open_menu(tab_name)


func set_active_tab(tab_name: StringName) -> void:
	_active_tab = _normalize_tab_name(tab_name)
	if _active_tab == TAB_PAUSE:
		_reset_pause_right_column_to_saves()
	_apply_active_tab_visibility()
	_refresh_all_views()


func open_pause() -> void:
	open_menu(TAB_PAUSE)


func open_garage(vehicle_id: StringName = &"") -> void:
	if vehicle_id != &"":
		_active_garage_vehicle_id = vehicle_id
	open_menu(TAB_GARAGE)


func open_archive() -> void:
	open_menu(TAB_ARCHIVE)


func open_provost_wheel() -> void:
	open_menu(TAB_PROVOST)


func open_activities() -> void:
	open_menu(TAB_ACTIVITIES)


func toggle_pause() -> void:
	if visible and _active_tab == TAB_PAUSE:
		close_menu()
	else:
		open_menu(TAB_PAUSE)


func assume_pause_ownership() -> void:
	_paused_by_self = true


func close_menu() -> void:
	if not visible and not _paused_by_self:
		return
	visible = false
	_reset_pause_right_column_to_saves()

	_release_or_transfer_pause_ownership()

	var other_modal_open: bool = _has_other_visible_blocking_modal()
	if (
		not _is_headless()
		and not _is_title_screen_active()
		and not other_modal_open
	):
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	menu_closed.emit()


func close_all() -> void:
	close_menu()


func close_overlay() -> void:
	close_menu()


func toggle_overlay() -> void:
	if visible:
		close_overlay()
	else:
		open_tab(TAB_PAUSE)


func set_overlay_open(open: bool) -> void:
	if open:
		if not visible:
			open_tab(TAB_PAUSE)
	else:
		close_overlay()


func is_open() -> bool:
	return visible


func is_any_open() -> bool:
	return visible


func get_active_tab() -> StringName:
	return _active_tab


func get_restart_checkpoint_button() -> Button:
	if not _ui_built and is_inside_tree():
		_build_ui()
		_connect_signals()
	return _restart_checkpoint_btn


func get_pause_chapter_select_button() -> Button:
	if not _ui_built and is_inside_tree():
		_build_ui()
		_connect_signals()
	return _pause_chapter_select_btn


func get_embedded_chapter_drawer() -> Control:
	if not _ui_built and is_inside_tree():
		_build_ui()
		_connect_signals()
	return _ensure_embedded_chapter_drawer()


# ==============================================================================
# Tab 1: Pause Menu & Save/Load Slots 0-2 API
# ==============================================================================

func save_to_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= SAVE_SLOT_COUNT:
		_play_ui_sfx(&"hack_error")
		_set_pause_status("Invalid save slot index (%d). Valid slots are 0–%d." % [slot_index, SAVE_SLOT_COUNT - 1], COL_CRIMSON)
		return false

	var sm: Node = _save_manager()
	var save_method: StringName = &""
	if sm != null:
		if sm.has_method(&"save_slot"):
			save_method = &"save_slot"
		elif sm.has_method(&"save_game"):
			save_method = &"save_game"
	if sm == null or save_method == &"":
		_set_pause_status("SaveManager unavailable for Slot %d." % (slot_index + 1), COL_CRIMSON)
		_play_ui_sfx(&"hack_error")
		return false

	var res: Variant = sm.call(save_method, slot_index)
	var ok: bool = _is_save_call_ok(res)
	if ok:
		_play_ui_sfx(&"sfx_brightspace_chime")
		_set_pause_status("Saved state to Slot %d." % (slot_index + 1), COL_SAGE_OK)
	else:
		_play_ui_sfx(&"hack_error")
		_set_pause_status("Save system unavailable or failed for Slot %d." % (slot_index + 1), COL_GOLD_MATTE)
	_refresh_pause_tab()
	return ok


func load_from_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= SAVE_SLOT_COUNT:
		_play_ui_sfx(&"hack_error")
		_set_pause_status("Invalid load slot index (%d). Valid slots are 0–%d." % [slot_index, SAVE_SLOT_COUNT - 1], COL_CRIMSON)
		return false

	if not _has_save_in_slot(slot_index):
		_play_ui_sfx(&"hack_error")
		_set_pause_status("Slot %d is empty — nothing to load." % (slot_index + 1), COL_GOLD_MATTE)
		return false

	var sm: Node = _save_manager()
	var load_method: StringName = &""
	if sm != null:
		if sm.has_method(&"load_slot"):
			load_method = &"load_slot"
		elif sm.has_method(&"load_game"):
			load_method = &"load_game"
	if sm == null or load_method == &"":
		_play_ui_sfx(&"hack_error")
		_set_pause_status("SaveManager unavailable for Slot %d." % (slot_index + 1), COL_CRIMSON)
		return false

	var res: Variant = sm.call(load_method, slot_index)
	var ok: bool = _is_save_call_ok(res)
	if ok:
		_play_ui_sfx(&"sfx_brightspace_chime")
		_set_pause_status("Loaded Slot %d successfully." % (slot_index + 1), COL_SAGE_OK)
		var gs: Node = _game_state()
		var gpm: Node = _graphics_preset_manager()
		if gs != null and gpm != null:
			var saved_preset: Variant = gs.get("graphics_preset")
			if saved_preset is StringName and (saved_preset as StringName) != &"":
				if gpm.has_method(&"apply_preset_by_name"):
					gpm.call(&"apply_preset_by_name", saved_preset)
		_refresh_all_views()
		_notify_hud_refresh_from_gamestate()
		_handle_post_load_world_sync(gs)
	else:
		_play_ui_sfx(&"hack_error")
		_set_pause_status("Slot %d save file corrupted or unavailable." % (slot_index + 1), COL_CRIMSON)
	return ok


func get_save_slot_summaries() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	var sm: Node = _save_manager()
	var raw_list: Variant = null
	if sm != null:
		if sm.has_method(&"list_save_slots"):
			raw_list = sm.call(&"list_save_slots")
		elif sm.has_method(&"list_slots"):
			raw_list = sm.call(&"list_slots")

	if raw_list is Array and (raw_list as Array).size() >= SAVE_SLOT_COUNT:
		for idx: int in range(SAVE_SLOT_COUNT):
			var item_var: Variant = (raw_list as Array)[idx]
			if item_var is Dictionary:
				var d: Dictionary = (item_var as Dictionary).duplicate(true)
				if not d.has("slot_index"):
					d["slot_index"] = idx
				if not d.has("exists"):
					d["exists"] = _has_save_in_slot(idx)
				if not d.has("metadata") or not (d["metadata"] is Dictionary):
					d["metadata"] = {}
				summaries.append(d)
			else:
				summaries.append({
					"slot_index": idx,
					"exists": _has_save_in_slot(idx),
					"metadata": {},
				})
		return summaries

	for idx: int in range(SAVE_SLOT_COUNT):
		var meta: Dictionary = {}
		if sm != null and sm.has_method(&"get_slot_metadata"):
			var raw_meta: Variant = sm.call(&"get_slot_metadata", idx)
			if raw_meta is Dictionary:
				meta = raw_meta as Dictionary
		summaries.append({
			"slot_index": idx,
			"exists": _has_save_in_slot(idx),
			"metadata": meta,
		})
	return summaries


func return_to_title_screen() -> bool:
	_play_ui_sfx(&"sfx_ui_click")
	visible = false
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = false
	_paused_by_self = false
	if not _is_headless():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var mm: Node = _mission_manager()
	if mm != null:
		if mm.has_method(&"clear_active_mission"):
			mm.call(&"clear_active_mission")
		if mm.has_method(&"stop_side_activity"):
			mm.call(&"stop_side_activity")
		if mm.has_method(&"cleanup_provost_spawns"):
			mm.call(&"cleanup_provost_spawns")
		if mm.has_method(&"unregister_main_world"):
			mm.call(&"unregister_main_world", null)

	var cd: Node = _campus_director()
	if cd != null and cd.has_method(&"clear_heat"):
		var cd_argc: int = _get_method_arg_count(cd, &"clear_heat")
		if cd_argc >= 1:
			cd.call(&"clear_heat", 5)
		else:
			cd.call(&"clear_heat")

	if not ResourceLoader.exists(TITLE_SCREEN_SCENE_PATH):
		return false
	if not is_inside_tree() or get_tree() == null:
		return false
	return get_tree().change_scene_to_file(TITLE_SCREEN_SCENE_PATH) == OK


# ==============================================================================
# Tab 2: Knoy Garage Repair, 1-2★ Heat Clear, Vehicle Call & Upgrades API
# ==============================================================================

func garage_repair_vehicle(veh: Node = null) -> bool:
	var live_garage: Node = _find_live_garage_bay()

	# Explicit vehicle target provided by caller
	if veh != null:
		if not is_instance_valid(veh):
			_set_garage_status("Invalid vehicle reference provided for repair.", COL_CRIMSON)
			return false
		if _repair_vehicle_node(veh):
			_play_ui_sfx(&"sfx_brightspace_chime")
			_set_garage_status("Vehicle hull & systems restored to 100%.", COL_SAGE_OK)
			_refresh_garage_tab()
			return true
		if live_garage != null and live_garage.has_method(&"repair_vehicle"):
			var explicit_res: Variant = live_garage.call(&"repair_vehicle", veh)
			if typeof(explicit_res) == TYPE_BOOL and bool(explicit_res):
				_play_ui_sfx(&"sfx_brightspace_chime")
				_set_garage_status("Knoy Garage completed bay vehicle service.", COL_SAGE_OK)
				_refresh_garage_tab()
				return true
		_set_garage_status("Target object could not be repaired in Knoy Garage Bay.", COL_GOLD_MATTE)
		return false

	# Priority 1: Delegate to live KnoyGarageBay FIRST (honors _bay_vehicle -> driven -> nearby bay vehicle)
	if live_garage != null and live_garage.has_method(&"repair_vehicle"):
		var rep_res: Variant = live_garage.call(&"repair_vehicle", null)
		if (typeof(rep_res) == TYPE_BOOL and bool(rep_res)) or (typeof(rep_res) == TYPE_INT and int(rep_res) == OK):
			_play_ui_sfx(&"sfx_brightspace_chime")
			_set_garage_status("Knoy Garage completed bay vehicle service.", COL_SAGE_OK)
			_refresh_garage_tab()
			return true

	# Priority 2: Priority-ranked scene vehicle search (active driver -> active vehicle_id -> most damaged -> first valid)
	var target: Node = _find_active_vehicle_in_tree()
	if target != null and is_instance_valid(target):
		if _repair_vehicle_node(target):
			_play_ui_sfx(&"sfx_brightspace_chime")
			_set_garage_status("Vehicle hull & systems restored to 100%.", COL_SAGE_OK)
			_refresh_garage_tab()
			return true

	# Priority 3: If player is on foot with no vehicle inside bay, top off armor cleanly as safe bay service
	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"heal_player"):
		var cur_armor: float = float(gs.get("armor"))
		var max_arm: float = float(gs.get("max_armor"))
		if cur_armor < max_arm:
			gs.call(&"heal_player", 0.0, max_arm - cur_armor)
			_play_ui_sfx(&"sfx_brightspace_chime")
			_set_garage_status("No vehicle in bay — ballistic armor topped off to 100%.", COL_SAGE_OK)
			_refresh_garage_tab()
			return true

	_set_garage_status("No damaged vehicle detected in Knoy Garage Bay.", COL_GOLD_MATTE)
	return false


func garage_clear_heat() -> bool:
	var stars: int = _get_current_heat_stars()
	var score: float = _get_current_heat_score()
	var tier3_threshold: float = float(SchemasScript.HEAT_STAR_THRESHOLDS[3])

	# Strict rule (t2_f20): NEVER clear 3★+ Academic Probation Heat!
	if stars > MAX_GARAGE_CLEARABLE_STARS or score >= tier3_threshold:
		_play_ui_sfx(&"hack_error")
		_set_garage_status(
			"3★+ Academic Probation too severe for Knoy Garage — use Steam Tunnels, Cryo-Fog, or Blue-Light Callboxes!",
			COL_CRIMSON
		)
		_refresh_garage_tab()
		return false

	if stars <= 0 and score <= 0.0:
		_set_garage_status("Academic Probation is already 0★ (Clear).", COL_TEXT_MUTED)
		_refresh_garage_tab()
		return true

	var live_garage: Node = _find_live_garage_bay()
	if live_garage != null:
		if live_garage.has_method(&"clear_low_heat"):
			live_garage.call(&"clear_low_heat")
		elif live_garage.has_method(&"try_clear_heat"):
			live_garage.call(&"try_clear_heat")

	# Ensure heat actually cleared via CampusDirector (respecting 0-arg M1 stub vs 1-arg M4) + GameState
	if _get_current_heat_score() > 0.0:
		var cd: Node = _campus_director()
		if cd != null and cd.has_method(&"clear_heat"):
			var argc: int = _get_method_arg_count(cd, &"clear_heat")
			if argc >= 1:
				cd.call(&"clear_heat", MAX_GARAGE_CLEARABLE_STARS)
			else:
				cd.call(&"clear_heat")
		var gs: Node = _game_state()
		if gs != null and _get_current_heat_score() > 0.0 and gs.has_method(&"set_heat_score"):
			gs.call(&"set_heat_score", 0.0)

	_play_ui_sfx(&"sfx_brightspace_chime")
	_set_garage_status("Transponder spoofed — 1–2★ Academic Probation cleared to 0★.", COL_SAGE_OK)
	_refresh_all_views()
	return true


func garage_call_vehicle(vehicle_id: StringName) -> bool:
	if not SchemasScript.ALL_VEHICLE_IDS.has(vehicle_id):
		_play_ui_sfx(&"hack_error")
		_set_garage_status("Unknown vehicle chassis ID: %s" % String(vehicle_id), COL_CRIMSON)
		return false

	var gs: Node = _game_state()
	var is_unlocked: bool = false
	if gs != null and gs.has_method(&"has_vehicle"):
		is_unlocked = bool(gs.call(&"has_vehicle", vehicle_id))
	if not is_unlocked:
		_play_ui_sfx(&"hack_error")
		_set_garage_status("Vehicle '%s' is locked — unlock via campaign progression." % _vehicle_display_name(vehicle_id), COL_CRIMSON)
		_refresh_garage_tab()
		return false

	var live_garage: Node = _find_live_garage_bay()
	if live_garage != null and live_garage.has_method(&"call_vehicle"):
		live_garage.call(&"call_vehicle", vehicle_id)
	else:
		_try_spawn_vehicle_in_live_world(vehicle_id)

	_last_called_vehicle_id = vehicle_id
	if gs != null and gs.has_method(&"set_mission_flag"):
		gs.call(&"set_mission_flag", "garage_called_vehicle", String(vehicle_id))

	_play_ui_sfx(&"sfx_brightspace_chime")
	_set_garage_status("Dispatched %s to Knoy Garage Bay." % _vehicle_display_name(vehicle_id), COL_SAGE_OK)
	_refresh_garage_tab()
	return true


func get_garage_upgrades() -> Array[Dictionary]:
	var gs: Node = _game_state()
	var owned_map: Dictionary = {}
	if gs != null:
		var raw_up: Variant = gs.get("upgrades")
		if raw_up is Dictionary:
			owned_map = raw_up as Dictionary

	var fallback_by_id: Dictionary = {}
	for fb_item: Dictionary in FALLBACK_UPGRADE_CATALOG:
		fallback_by_id[str(fb_item["id"])] = fb_item

	# Pull live catalog from KnoyGarageBay if present in scene tree; preserve live cost, tier, max_tier & maxed across ALL tiers
	var live_garage: Node = _find_live_garage_bay()
	if live_garage != null:
		var raw_cat: Variant = null
		if live_garage.has_method(&"get_available_upgrades"):
			raw_cat = live_garage.call(&"get_available_upgrades")
		elif live_garage.has_method(&"get_upgrade_catalog"):
			raw_cat = live_garage.call(&"get_upgrade_catalog")

		if raw_cat is Array:
			var live_out: Array[Dictionary] = []
			for entry_var: Variant in (raw_cat as Array):
				if not (entry_var is Dictionary):
					continue
				var ed: Dictionary = entry_var as Dictionary
				var eid: String = str(ed.get("id", "")).strip_edges()
				if eid.is_empty():
					continue
				var fb: Dictionary = fallback_by_id.get(eid, {}) as Dictionary if fallback_by_id.has(eid) else {}

				var utype: String = "bool"
				if ed.has("is_bool"):
					utype = "bool" if bool(ed["is_bool"]) else "tier"
				elif ed.has("type"):
					utype = str(ed["type"])
				elif ed.has("max_tier"):
					utype = "bool" if int(ed["max_tier"]) <= 1 else "tier"
				elif fb.has("type"):
					utype = str(fb["type"])

				var max_t: int = 1 if utype == "bool" else int(fb.get("max_tier", 3))
				if ed.has("max_tier"):
					max_t = maxi(1, int(ed["max_tier"]))

				var cur_t: int = 0
				if ed.has("tier"):
					cur_t = clampi(int(ed["tier"]), 0, max_t)
				elif ed.has("current_tier"):
					cur_t = clampi(int(ed["current_tier"]), 0, max_t)
				elif utype == "bool":
					cur_t = 1 if bool(ed.get("owned", owned_map.get(eid, false))) else 0
				else:
					cur_t = clampi(int(owned_map.get(eid, 0)), 0, max_t)

				var owned: bool = bool(ed["owned"]) if ed.has("owned") else (cur_t > 0)
				var is_maxed: bool = false
				if ed.has("is_maxed"):
					is_maxed = bool(ed["is_maxed"])
				elif ed.has("maxed"):
					is_maxed = bool(ed["maxed"])
				else:
					is_maxed = (cur_t >= max_t)

				var cost_val: int = 0
				if not is_maxed:
					if ed.has("cost"):
						cost_val = maxi(0, int(ed["cost"]))
					elif ed.has("price"):
						cost_val = maxi(0, int(ed["price"]))
					elif utype == "bool":
						cost_val = int(fb.get("cost", 250))
					else:
						var fb_costs: Array = fb.get("costs", [200, 400, 600]) as Array
						cost_val = int(fb_costs[mini(cur_t, fb_costs.size() - 1)])

				var name_str: String = str(ed.get("name", fb.get("name", eid)))
				var desc_str: String = str(ed.get("description", fb.get("description", "")))
				live_out.append({
					"id": eid,
					"name": name_str,
					"type": utype,
					"description": desc_str,
					"cost": cost_val,
					"owned": owned,
					"maxed": is_maxed,
					"is_maxed": is_maxed,
					"tier": cur_t,
					"max_tier": max_t,
				})
			if not live_out.is_empty():
				return live_out

		elif raw_cat is Dictionary:
			var dict_overrides: Dictionary = {}
			for k_var: Variant in (raw_cat as Dictionary).keys():
				var k_str: String = str(k_var).strip_edges()
				if k_str.is_empty():
					continue
				dict_overrides[k_str] = (raw_cat as Dictionary)[k_var]
			var dict_out: Array[Dictionary] = []
			for item: Dictionary in FALLBACK_UPGRADE_CATALOG:
				var uid: String = str(item["id"])
				var utype: String = str(item["type"])
				var ov: Variant = dict_overrides.get(uid, null)
				var ov_dict: Dictionary = ov as Dictionary if ov is Dictionary else {}
				var max_t: int = 1 if utype == "bool" else int(ov_dict.get("max_tier", item.get("max_tier", 3)))
				var cur_t: int = 0
				if utype == "bool":
					cur_t = 1 if bool(ov_dict.get("owned", owned_map.get(uid, false))) else 0
				else:
					cur_t = clampi(int(ov_dict.get("tier", owned_map.get(uid, 0))), 0, max_t)
				var is_maxed: bool = bool(ov_dict.get("is_maxed", ov_dict.get("maxed", cur_t >= max_t)))
				var cost_val: int = 0
				if not is_maxed:
					if ov is int or ov is float:
						cost_val = maxi(0, int(ov))
					elif ov_dict.has("cost") or ov_dict.has("price"):
						cost_val = maxi(0, int(ov_dict.get("cost", ov_dict.get("price", 0))))
					elif utype == "bool":
						cost_val = int(item["cost"])
					else:
						var costs_arr: Array = item.get("costs", [200, 400, 600]) as Array
						cost_val = int(costs_arr[mini(cur_t, costs_arr.size() - 1)])
				dict_out.append({
					"id": uid,
					"name": str(ov_dict.get("name", item["name"])),
					"type": utype,
					"description": str(ov_dict.get("description", item["description"])),
					"cost": cost_val,
					"owned": bool(ov_dict.get("owned", cur_t > 0)),
					"maxed": is_maxed,
					"is_maxed": is_maxed,
					"tier": cur_t,
					"max_tier": max_t,
				})
			return dict_out

	var out: Array[Dictionary] = []
	for item: Dictionary in FALLBACK_UPGRADE_CATALOG:
		var uid: String = str(item["id"])
		var utype: String = str(item["type"])
		var entry: Dictionary = {
			"id": uid,
			"name": str(item["name"]),
			"type": utype,
			"description": str(item["description"]),
		}
		if utype == "bool":
			var owned: bool = bool(owned_map.get(uid, false))
			entry["cost"] = int(item["cost"])
			entry["owned"] = owned
			entry["maxed"] = owned
			entry["is_maxed"] = owned
			entry["tier"] = 1 if owned else 0
			entry["max_tier"] = 1
		else:
			var max_t: int = int(item.get("max_tier", 3))
			var cur_t: int = clampi(int(owned_map.get(uid, 0)), 0, max_t)
			var costs_arr: Array = item.get("costs", [200, 400, 600]) as Array
			var next_cost: int = 0
			if cur_t < max_t:
				next_cost = int(costs_arr[mini(cur_t, costs_arr.size() - 1)])
			entry["cost"] = next_cost
			entry["owned"] = (cur_t > 0)
			entry["maxed"] = (cur_t >= max_t)
			entry["is_maxed"] = (cur_t >= max_t)
			entry["tier"] = cur_t
			entry["max_tier"] = max_t
		out.append(entry)
	return out


func garage_purchase_upgrade(upgrade_id: Variant) -> bool:
	if typeof(upgrade_id) != TYPE_STRING and typeof(upgrade_id) != TYPE_STRING_NAME:
		_play_ui_sfx(&"hack_error")
		_set_garage_status("Invalid upgrade identifier.", COL_CRIMSON)
		return false
	var id_str: String = String(upgrade_id).strip_edges()
	if id_str.is_empty():
		_play_ui_sfx(&"hack_error")
		_set_garage_status("Invalid upgrade identifier.", COL_CRIMSON)
		return false

	var gs: Node = _game_state()
	if gs == null:
		return false

	# Delegate to live KnoyGarageBay if present in scene tree
	var live_garage: Node = _find_live_garage_bay()
	if live_garage != null and live_garage.has_method(&"purchase_upgrade"):
		var live_ok: bool = bool(live_garage.call(&"purchase_upgrade", StringName(id_str)))
		if live_ok:
			_play_ui_sfx(&"sfx_brightspace_chime")
			_set_garage_status("Installed upgrade: %s." % id_str, COL_SAGE_OK)
		else:
			_play_ui_sfx(&"hack_error")
			_set_garage_status("Unable to purchase upgrade '%s' (already owned or insufficient Grit)." % id_str, COL_CRIMSON)
		_refresh_all_views()
		return live_ok

	# Self-contained canonical upgrade purchase logic
	var catalog: Array[Dictionary] = get_garage_upgrades()
	var spec: Dictionary = {}
	for entry: Dictionary in catalog:
		if str(entry["id"]) == id_str:
			spec = entry
			break
	if spec.is_empty():
		_play_ui_sfx(&"hack_error")
		_set_garage_status("Unknown garage upgrade: %s" % id_str, COL_CRIMSON)
		return false

	if bool(spec.get("maxed", false)):
		_play_ui_sfx(&"hack_error")
		_set_garage_status("%s is already installed / max tier." % str(spec["name"]), COL_GOLD_MATTE)
		_refresh_garage_tab()
		return false

	var cost: int = int(spec.get("cost", 0))
	var current_tokens: int = int(gs.get("grit_tokens"))
	if cost <= 0 or current_tokens < cost:
		_play_ui_sfx(&"hack_error")
		_set_garage_status(
			"Insufficient Grit Tokens for %s (%d / %d required)." % [str(spec["name"]), current_tokens, cost],
			COL_CRIMSON
		)
		_refresh_garage_tab()
		return false

	if not gs.has_method(&"spend_grit_tokens") or not bool(gs.call(&"spend_grit_tokens", cost)):
		_play_ui_sfx(&"hack_error")
		_set_garage_status("Transaction rejected for %s." % str(spec["name"]), COL_CRIMSON)
		return false

	var ups_var: Variant = gs.get("upgrades")
	var ups: Dictionary = ups_var as Dictionary if ups_var is Dictionary else {}
	if str(spec["type"]) == "bool":
		ups[id_str] = true
	else:
		var next_tier: int = int(spec["tier"]) + 1
		ups[id_str] = next_tier
		if id_str == "ram_capacitor_tier":
			var cur_max_ram: float = float(gs.get("max_cyber_ram"))
			var new_max_ram: float = minf(16.0, cur_max_ram + 2.0)
			gs.set("max_cyber_ram", new_max_ram)
			if gs.has_method(&"set_cyber_ram"):
				gs.call(&"set_cyber_ram", new_max_ram)
	gs.set("upgrades", ups)

	_play_ui_sfx(&"sfx_brightspace_chime")
	_set_garage_status("Installed %s (-%d Grit Tokens)." % [str(spec["name"]), cost], COL_SAGE_OK)
	_refresh_all_views()
	return true


# ==============================================================================
# Tab 3: Brightspace Audio Log Archive API (STRICT t3_22 Unlocked-Only Filter!)
# ==============================================================================

func get_displayed_audio_logs() -> Array[StringName]:
	var unlocked: Array[StringName] = []
	var gs: Node = _game_state()
	if gs == null:
		return unlocked
	for log_id: StringName in SchemasScript.ALL_AUDIO_LOG_IDS:
		if _is_audio_log_collected(gs, log_id):
			unlocked.append(log_id)
	return unlocked


func get_unlocked_log_ids() -> Array[StringName]:
	return get_displayed_audio_logs()


func get_audio_log_entry(log_id: StringName) -> Dictionary:
	var gs: Node = _game_state()
	var unlocked: bool = (gs != null and _is_audio_log_collected(gs, log_id))

	var base_meta: Dictionary = {}
	if SchemasScript.AUDIO_LOG_CATALOG.has(log_id):
		base_meta = (SchemasScript.AUDIO_LOG_CATALOG[log_id] as Dictionary).duplicate(true)

	var title_str: String = str(base_meta.get("title", String(log_id)))
	var course_str: String = str(base_meta.get("course", "BRIGHTSPACE ARCHIVE"))
	var file_str: String = str(base_meta.get("filename", "%s.wav" % String(log_id)))
	var loc_str: String = str(base_meta.get("location", "Purdue West Lafayette Campus"))
	var transcript_str: String = str(FALLBACK_LOG_TRANSCRIPTS.get(log_id, ""))

	# Dynamically pull rich entry from missions/MissionCatalog.gd if present on disk
	var cat_entry: Dictionary = _query_mission_catalog_log(log_id)
	if not cat_entry.is_empty():
		if not str(cat_entry.get("title", "")).is_empty():
			title_str = str(cat_entry["title"])
		if not str(cat_entry.get("course", "")).is_empty():
			course_str = str(cat_entry["course"])
		if not str(cat_entry.get("filename", "")).is_empty():
			file_str = str(cat_entry["filename"])
		if not str(cat_entry.get("location", "")).is_empty():
			loc_str = str(cat_entry["location"])
		var cat_tx: String = str(cat_entry.get("transcript", cat_entry.get("text", cat_entry.get("body", ""))))
		if not cat_tx.is_empty():
			transcript_str = cat_tx

	return {
		"id": log_id,
		"title": title_str,
		"course": course_str,
		"filename": file_str,
		"location": loc_str,
		"transcript": transcript_str,
		"unlocked": unlocked,
	}


func refresh_archive() -> void:
	if not _ui_built or _archive_list_vbox == null:
		return

	var unlocked_ids: Array[StringName] = get_displayed_audio_logs()
	if _archive_count_label != null:
		_archive_count_label.text = "BRIGHTSPACE ARCHIVE  ·  %d / %d RECOVERED" % [
			unlocked_ids.size(),
			SchemasScript.ALL_AUDIO_LOG_IDS.size(),
		]

	for child: Node in _archive_list_vbox.get_children():
		_archive_list_vbox.remove_child(child)
		child.queue_free()

	if _selected_log_id != &"" and not unlocked_ids.has(_selected_log_id):
		_selected_log_id = &""
	if _selected_log_id == &"" and not unlocked_ids.is_empty():
		_selected_log_id = unlocked_ids[0]

	var gs: Node = _game_state()
	for idx: int in range(SchemasScript.ALL_AUDIO_LOG_IDS.size()):
		var log_id: StringName = SchemasScript.ALL_AUDIO_LOG_IDS[idx]
		var is_found: bool = (gs != null and _is_audio_log_collected(gs, log_id))
		var row_btn := Button.new()
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.custom_minimum_size = Vector2(0.0, 38.0)
		row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_btn.clip_text = true

		if is_found:
			var entry: Dictionary = get_audio_log_entry(log_id)
			row_btn.name = "ArchiveLog_%s" % String(log_id)
			row_btn.text = "%s  ·  %s" % [String(log_id), str(entry["course"])]
			row_btn.disabled = false
			var is_sel: bool = (log_id == _selected_log_id)
			_style_button(row_btn, is_sel, COL_GOLD_MATTE if is_sel else COL_STEEL, false, 13)
			row_btn.pressed.connect(_on_archive_log_selected.bind(log_id))
		else:
			# Do NOT leak uncollected LOG_BS_XX ID strings on locked slots!
			row_btn.name = "ArchiveEncrypted_%02d" % (idx + 1)
			row_btn.text = "RECORDING #%02d  ·  ENCRYPTED" % (idx + 1)
			row_btn.disabled = true
			_style_button(row_btn, false, COL_STEEL, true, 12)

		_archive_list_vbox.add_child(row_btn)

	_refresh_archive_detail_pane()


# ==============================================================================
# Tab 4: Ending B Provost Command Wheel API ([P], T1_F19_05, t2_f19, W02)
# ==============================================================================

func is_provost_wheel_unlocked() -> bool:
	var gs: Node = _game_state()
	if gs == null:
		return false

	var ending_val: Variant = gs.get("ending_choice")
	var ending_str: String = str(ending_val) if ending_val != null else ""
	if ending_str == String(SchemasScript.ENDING_A_HARD_RESET):
		return false
	if ending_str == String(SchemasScript.ENDING_B_ROOT_ACCESS):
		return true

	# Safe dynamic check for any external harness setting active_ending
	for prop: Dictionary in gs.get_property_list():
		if str(prop.get("name", "")) == "active_ending":
			var alt_val: Variant = gs.get("active_ending")
			var alt_str: String = str(alt_val) if alt_val != null else ""
			if alt_str == String(SchemasScript.ENDING_A_HARD_RESET):
				return false
			if alt_str == String(SchemasScript.ENDING_B_ROOT_ACCESS):
				return true
			break

	if gs.has_method(&"get_mission_flag"):
		if bool(gs.call(&"get_mission_flag", "provost_wheel_unlocked", false)):
			return true
	return false


func can_use_provost_wheel() -> bool:
	return is_provost_wheel_unlocked()


func execute_provost_command(command_id: StringName) -> bool:
	if not is_provost_wheel_unlocked():
		_play_ui_sfx(&"hack_error")
		_set_provost_status("ACCESS DENIED — Provost Root Authority requires Ending B (Root Access).", COL_CRIMSON)
		_refresh_provost_tab()
		return false

	var canonical: StringName = _normalize_provost_command(command_id)
	if canonical == &"":
		_play_ui_sfx(&"hack_error")
		_set_provost_status("Unrecognized Provost command: %s" % String(command_id), COL_CRIMSON)
		return false

	# Delegation chain: FreeRoamActivities -> MissionManager -> CampusDirector -> Built-in fallback
	var delegated: bool = _try_delegate_provost_command(canonical)
	if not delegated:
		_execute_provost_local_fallback(canonical)

	_last_provost_command = canonical
	_provost_history.append({
		"command": canonical,
		"time_ms": Time.get_ticks_msec(),
	})

	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"set_mission_flag"):
		gs.call(&"set_mission_flag", "provost_last_command", String(canonical))

	_refresh_provost_tab()
	provost_command_executed.emit(canonical)
	return true


func trigger_provost_command(command_id: StringName) -> bool:
	return execute_provost_command(command_id)


func invoke_provost_command(command_id: StringName) -> bool:
	return execute_provost_command(command_id)


# Direct convenience methods required by T1_F19_05 & W02
func summon_gold_stalkers() -> bool:
	return execute_provost_command(PROVOST_CMD_STALKERS)


func summon_gold_star_stalkers() -> bool:
	return execute_provost_command(PROVOST_CMD_STALKERS)


func summon_star_stalkers() -> bool:
	return execute_provost_command(PROVOST_CMD_STALKERS)


func provost_summon_bodyguards() -> bool:
	return execute_provost_command(PROVOST_CMD_STALKERS)


func summon_bodyguards() -> bool:
	return execute_provost_command(PROVOST_CMD_STALKERS)


func call_locomotive_vii() -> bool:
	return execute_provost_command(PROVOST_CMD_LOCOMOTIVE)


func summon_locomotive_vii() -> bool:
	return execute_provost_command(PROVOST_CMD_LOCOMOTIVE)


func provost_call_locomotive() -> bool:
	return execute_provost_command(PROVOST_CMD_LOCOMOTIVE)


func trigger_cryo_eruption() -> bool:
	return execute_provost_command(PROVOST_CMD_CRYO)


func trigger_fountain_cryo_eruption() -> bool:
	return execute_provost_command(PROVOST_CMD_CRYO)


func provost_cryo_eruption() -> bool:
	return execute_provost_command(PROVOST_CMD_CRYO)


func get_last_provost_command() -> StringName:
	return _last_provost_command


# ==============================================================================
# Tab 5: Activities, Minigames, Stunt Jumps & Campus NPC Hubs API ([J])
# ==============================================================================

func launch_minigame(minigame_id: StringName, config: Dictionary = {}) -> bool:
	var canonical: StringName = _normalize_minigame_id(minigame_id)
	if canonical == &"":
		_play_ui_sfx(&"hack_error")
		_set_activities_status("Unknown activity identifier: %s" % String(minigame_id), COL_CRIMSON)
		return false

	var merged_cfg: Dictionary = config.duplicate(true)
	for spec: Dictionary in MINIGAME_ACTIVITY_SPECS:
		if (spec["id"] as StringName) == canonical and spec.has("selector_key"):
			var sel_key: String = str(spec["selector_key"])
			if not merged_cfg.has(sel_key):
				merged_cfg[sel_key] = _activities_minigame_selections.get(canonical, spec.get("default_value", 1))
			break

	if canonical == MINIGAME_ID_GALLERY:
		var gallery: Node = _find_live_target_gallery()
		if gallery != null and gallery.has_method(&"start_session"):
			var player_node: Node = _find_live_player_node()
			var argc: int = _get_method_arg_count(gallery, &"start_session")
			close_menu()
			var started_var: Variant = (
				gallery.call(&"start_session", player_node, true)
				if argc >= 2
				else (gallery.call(&"start_session", player_node) if argc >= 1 else gallery.call(&"start_session"))
			)
			var ok: bool = true if typeof(started_var) != TYPE_BOOL else bool(started_var)
			if ok:
				_play_ui_sfx(&"sfx_mission_start")
				return true
		var gallery_pos: Vector3 = _resolve_activity_hub_position("target_gallery", POS_TARGET_GALLERY_FALLBACK)
		pin_activity_waypoint(gallery_pos, "RAILGUN TARGET GALLERY")
		_set_activities_status("Pinned GPS to Knoy / BIDC Railgun Target Gallery — walk up to the range console or visit Torque.", COL_GOLD_MATTE)
		return false

	# Try HUDController facade first (keeps MenusOverlay open & paused underneath at z_index=20)
	var hud: Node = _find_hud_controller()
	if hud != null and hud.has_method(&"open_minigame"):
		var opened: bool = bool(hud.call(&"open_minigame", canonical, merged_cfg))
		if opened:
			_play_ui_sfx(&"sfx_ui_click")
			_set_activities_status("Launched %s." % _minigame_title(canonical), COL_SAGE_OK)
			return true

	# Standalone fallback (e.g. MenusOverlay instantiated without HUDController)
	var modal: Control = _get_or_create_standalone_minigame(canonical)
	if modal != null:
		_play_ui_sfx(&"sfx_ui_click")
		if modal.has_method(&"open_minigame"):
			modal.call(&"open_minigame", merged_cfg)
		elif modal.has_method(&"open_modal"):
			modal.call(&"open_modal", merged_cfg)
		else:
			modal.visible = true
		_set_activities_status("Launched %s." % _minigame_title(canonical), COL_SAGE_OK)
		return true

	_play_ui_sfx(&"hack_error")
	_set_activities_status("Minigame module unavailable: %s." % _minigame_title(canonical), COL_CRIMSON)
	return false


func pin_activity_waypoint(world_pos: Vector3, label: String) -> void:
	if not world_pos.is_finite():
		return
	var clamped_pos := Vector3(
		clampf(world_pos.x, -SchemasScript.CAMPUS_HALF_EXTENT_M, SchemasScript.CAMPUS_HALF_EXTENT_M),
		clampf(world_pos.y, -50.0, 200.0),
		clampf(world_pos.z, -SchemasScript.CAMPUS_HALF_EXTENT_M, SchemasScript.CAMPUS_HALF_EXTENT_M)
	)
	var clean_lbl: String = label.strip_edges()
	if clean_lbl.is_empty():
		clean_lbl = "CAMPUS GPS PIN"

	_local_pin_active = true
	_local_pin_pos = clamped_pos
	_local_pin_label = clean_lbl

	var dispatched: bool = false
	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"set_custom_waypoint"):
		gs.call(&"set_custom_waypoint", clamped_pos, clean_lbl)
		dispatched = true
	else:
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"custom_waypoint_changed"):
			bus.emit_signal(&"custom_waypoint_changed", true, clamped_pos, clean_lbl)
			dispatched = true

	if not dispatched:
		var mm: Node = _find_minimap_node()
		if mm != null and mm.has_method(&"set_custom_waypoint"):
			mm.call(&"set_custom_waypoint", clamped_pos, clean_lbl)

	_play_ui_sfx(&"sfx_ui_click")
	_set_activities_status("GPS Pinned: %s (%.0f, %.0f)" % [clean_lbl, clamped_pos.x, clamped_pos.z], COL_GOLD_MATTE)
	refresh_activities()


func clear_activity_waypoint() -> void:
	_local_pin_active = false
	_local_pin_pos = Vector3.ZERO
	_local_pin_label = ""

	var dispatched: bool = false
	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"clear_custom_waypoint"):
		gs.call(&"clear_custom_waypoint")
		dispatched = true
	else:
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"custom_waypoint_changed"):
			bus.emit_signal(&"custom_waypoint_changed", false, Vector3.ZERO, "")
			dispatched = true

	if not dispatched:
		var mm: Node = _find_minimap_node()
		if mm != null and mm.has_method(&"clear_custom_waypoint"):
			mm.call(&"clear_custom_waypoint")

	_play_ui_sfx(&"sfx_ui_click")
	_set_activities_status("Custom GPS pin cleared.", COL_TEXT_MUTED)
	refresh_activities()


func refresh_activities() -> void:
	if not _ui_built:
		return

	var gs: Node = _game_state()
	var player_pos: Vector3 = _get_live_player_position()

	# 1. Refresh 4 Minigame cards
	for spec: Dictionary in MINIGAME_ACTIVITY_SPECS:
		var mid: StringName = spec["id"] as StringName
		if not _activities_minigame_widgets.has(mid):
			continue
		var w: Dictionary = _activities_minigame_widgets[mid] as Dictionary
		var rec: Dictionary = _read_minigame_record(gs, mid)
		var best_score: int = maxi(0, int(rec.get("best_score", 0)))
		var plays: int = maxi(0, int(rec.get("plays", 0)))
		var wins: int = maxi(0, int(rec.get("wins", 0)))
		var best_streak: int = maxi(0, int(rec.get("best_streak", 0)))
		var medal_up: String = _normalize_medal_label(str(rec.get("best_medal", "none")))

		var medal_lbl: Label = w.get("medal_lbl", null) as Label
		if medal_lbl != null:
			medal_lbl.text = medal_up
			var mcol: Color = _medal_color(medal_up)
			var has_medal: bool = (medal_up != "NONE")
			medal_lbl.add_theme_color_override(&"font_color", mcol)
			var mbg: Color = Color(mcol.r, mcol.g, mcol.b, 0.14) if has_medal else COL_MATTE_DEEP
			var mborder: Color = Color(mcol.r, mcol.g, mcol.b, 0.48) if has_medal else COL_HAIRLINE
			var mbox: StyleBoxFlat = _make_editorial_panel(mbg, mborder, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 8.0, 2.0)
			medal_lbl.add_theme_stylebox_override(&"normal", mbox)

		var stats_lbl: Label = w.get("stats_lbl", null) as Label
		if stats_lbl != null:
			stats_lbl.text = "BEST %d  ·  PLAYS %d/%d  ·  STREAK %d" % [
				best_score, plays, wins, best_streak
			]

		var opt_btns: Dictionary = w.get("option_btns", {}) as Dictionary
		if not opt_btns.is_empty():
			var sel_val: int = int(_activities_minigame_selections.get(mid, spec.get("default_value", 1)))
			for oval: Variant in opt_btns.keys():
				var obtn: Button = opt_btns[oval] as Button
				if obtn != null:
					_style_button(obtn, int(oval) == sel_val, COL_GOLD_MATTE, false, 11)

	# 2. Refresh Stunt Jumps Header & 6 Named Jump Rows
	var stunt_info: Dictionary = _read_stunt_jump_summary(gs)
	var completed_ids: Array[String] = []
	var raw_cids: Variant = stunt_info.get("completed_ids", [])
	if raw_cids is Array:
		for item: Variant in (raw_cids as Array):
			var sid: String = str(item).strip_edges()
			if not sid.is_empty() and not completed_ids.has(sid):
				completed_ids.append(sid)
	var best_distances: Dictionary = {}
	var raw_bd: Variant = stunt_info.get("best_distances", {})
	if raw_bd is Dictionary:
		best_distances = raw_bd as Dictionary
	var best_overall_m: float = float(stunt_info.get("longest_jump_m", stunt_info.get("best_distance_m", 0.0)))
	if not is_finite(best_overall_m) or best_overall_m < 0.0:
		best_overall_m = 0.0

	var jump_defs: Array[Dictionary] = _resolve_stunt_jump_definitions()
	var total_jumps: int = maxi(6, jump_defs.size())
	var cleared_count: int = clampi(completed_ids.size(), 0, total_jumps)
	if _activities_stunt_header_label != null:
		_activities_stunt_header_label.text = "STUNT JUMPS  ·  %d / %d  ·  BEST %.1fm" % [
			cleared_count, total_jumps, best_overall_m
		]

	if _activities_stunt_list_vbox != null:
		for child: Node in _activities_stunt_list_vbox.get_children():
			_activities_stunt_list_vbox.remove_child(child)
			child.queue_free()

		for j_idx: int in range(jump_defs.size()):
			var jdef: Dictionary = jump_defs[j_idx]
			var jid: String = str(jdef.get("id", "stunt_%02d" % (j_idx + 1)))
			var jname: String = str(jdef.get("name", "Campus Stunt Jump %d" % (j_idx + 1)))
			var jpos: Vector3 = jdef.get("pos", Vector3.ZERO) as Vector3
			if not jpos.is_finite():
				jpos = Vector3.ZERO
			var is_cleared: bool = completed_ids.has(jid)
			var jbest: float = 0.0
			if best_distances.has(jid):
				var raw_jb: Variant = best_distances[jid]
				if raw_jb is float or raw_jb is int:
					var fjb: float = float(raw_jb)
					if is_finite(fjb) and fjb > 0.0:
						jbest = fjb

			var row_panel := PanelContainer.new()
			row_panel.name = "ActivityJumpRow_%d" % j_idx
			row_panel.add_theme_stylebox_override(
				&"panel",
				_make_editorial_panel(
					COL_MATTE_DEEP,
					COL_HAIRLINE,
					COL_SAGE_OK if is_cleared else Color(0.0, 0.0, 0.0, 0.0),
					2 if is_cleared else 0,
					2,
					10.0,
					6.0
				)
			)
			_activities_stunt_list_vbox.add_child(row_panel)

			var hbox := HBoxContainer.new()
			hbox.add_theme_constant_override("separation", 8)
			row_panel.add_child(hbox)

			var name_lbl := Label.new()
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			name_lbl.text = "%d. %s%s" % [
				j_idx + 1,
				jname,
				(" (%.1fm)" % jbest) if jbest > 0.0 else "",
			]
			_style_label(name_lbl, &"body_medium", 12, COL_TEXT_PRIMARY if is_cleared else COL_TEXT_MUTED, false)
			hbox.add_child(name_lbl)

			var status_lbl := Label.new()
			status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			status_lbl.text = "CLEARED" if is_cleared else "UNCLAIMED"
			_style_label(status_lbl, &"mono_regular", 11, COL_SAGE_OK if is_cleared else COL_TEXT_MUTED, false)
			hbox.add_child(status_lbl)

			var pin_btn := Button.new()
			pin_btn.name = "ActivityJumpPinBtn_%d" % j_idx
			pin_btn.text = "PIN GPS"
			pin_btn.custom_minimum_size = Vector2(76.0, 28.0)
			_style_button(pin_btn, false, COL_STEEL, false, 11)
			pin_btn.pressed.connect(pin_activity_waypoint.bind(jpos, jname.to_upper()))
			hbox.add_child(pin_btn)

	# 3. Refresh Active Custom GPS Pin Status Banner
	var pin_state: Dictionary = _read_custom_pin_state(gs)
	var pin_active: bool = bool(pin_state.get("active", false))
	var pin_pos: Vector3 = pin_state.get("pos", Vector3.ZERO) as Vector3
	var pin_label: String = str(pin_state.get("label", "")).strip_edges()
	if _activities_pin_card != null:
		_activities_pin_card.add_theme_stylebox_override(
			&"panel",
			_make_editorial_panel(
				COL_MATTE_ELEVATED,
				COL_HAIRLINE,
				COL_GOLD_MATTE if pin_active else Color(0.0, 0.0, 0.0, 0.0),
				2 if pin_active else 0,
				2,
				14.0,
				10.0
			)
		)
	if _activities_pin_status_label != null:
		if pin_active and pin_pos.is_finite():
			var pdist: float = Vector2(player_pos.x - pin_pos.x, player_pos.z - pin_pos.z).length()
			if not is_finite(pdist):
				pdist = 0.0
			_activities_pin_status_label.text = "ACTIVE PIN  ·  %s (%.0fm)" % [
				pin_label if not pin_label.is_empty() else "CUSTOM GPS",
				pdist,
			]
			_activities_pin_status_label.add_theme_color_override(&"font_color", COL_GOLD_MATTE)
		else:
			_activities_pin_status_label.text = "NO CUSTOM GPS PIN ACTIVE"
			_activities_pin_status_label.add_theme_color_override(&"font_color", COL_TEXT_MUTED)
	if _activities_pin_clear_btn != null:
		_activities_pin_clear_btn.disabled = not pin_active
		_style_button(_activities_pin_clear_btn, false, COL_CRIMSON if pin_active else COL_STEEL, not pin_active, 11)

	# 4. Refresh 6 Campus NPC Hubs Directory
	if _activities_hubs_list_vbox != null:
		for child: Node in _activities_hubs_list_vbox.get_children():
			_activities_hubs_list_vbox.remove_child(child)
			child.queue_free()

		for h_idx: int in range(CAMPUS_NPC_HUB_SPECS.size()):
			var hspec: Dictionary = CAMPUS_NPC_HUB_SPECS[h_idx]
			var hid: StringName = hspec["id"] as StringName
			var hname: String = str(hspec["name"])
			var hrole: String = str(hspec["role"])
			var hloc: String = str(hspec["location"])
			var hpos: Vector3 = _resolve_npc_hub_position(hspec, player_pos)
			var met_count: int = _read_npc_interaction_count(gs, hid)
			var is_met: bool = met_count > 0

			var hcard := PanelContainer.new()
			hcard.name = "ActivityHubCard_%d" % h_idx
			hcard.add_theme_stylebox_override(
				&"panel",
				_make_editorial_panel(
					COL_MATTE_ELEVATED,
					COL_HAIRLINE,
					COL_GOLD_MATTE if is_met else Color(0.0, 0.0, 0.0, 0.0),
					2 if is_met else 0,
					2,
					12.0,
					10.0
				)
			)
			_activities_hubs_list_vbox.add_child(hcard)

			var hrow := HBoxContainer.new()
			hrow.add_theme_constant_override("separation", 10)
			hcard.add_child(hrow)

			var info_v := VBoxContainer.new()
			info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info_v.add_theme_constant_override("separation", 2)
			hrow.add_child(info_v)

			var top_line := HBoxContainer.new()
			top_line.add_theme_constant_override("separation", 8)
			info_v.add_child(top_line)

			var nm_lbl := Label.new()
			nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm_lbl.text = hname
			_style_label(nm_lbl, &"display_semibold", 13, COL_TEXT_PRIMARY, false)
			top_line.add_child(nm_lbl)

			var met_lbl := Label.new()
			met_lbl.text = ("MET (%d)" % met_count) if is_met else "UNVISITED"
			_style_label(met_lbl, &"mono_regular", 11, COL_SAGE_OK if is_met else COL_TEXT_MUTED, false)
			top_line.add_child(met_lbl)

			var role_lbl := Label.new()
			role_lbl.text = hrole
			role_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_style_label(role_lbl, &"body_regular", 11, COL_TEXT_MUTED, false)
			info_v.add_child(role_lbl)

			var dist_m: float = Vector2(player_pos.x - hpos.x, player_pos.z - hpos.z).length()
			if not is_finite(dist_m):
				dist_m = 0.0
			var loc_lbl := Label.new()
			loc_lbl.text = "%s  ·  %.0fm" % [hloc, dist_m]
			_style_label(loc_lbl, &"mono_regular", 10, COL_TEXT_MUTED, false)
			info_v.add_child(loc_lbl)

			var hpin_btn := Button.new()
			hpin_btn.name = "ActivityHubPinBtn_%d" % h_idx
			hpin_btn.text = "PIN GPS"
			hpin_btn.custom_minimum_size = Vector2(76.0, 30.0)
			hpin_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_style_button(hpin_btn, false, COL_STEEL, false, 11)
			hpin_btn.pressed.connect(pin_activity_waypoint.bind(hpos, hname.to_upper()))
			hrow.add_child(hpin_btn)


# ==============================================================================
# UI Construction (Control x GTA VI Editorial Minimalism Design System)
# ==============================================================================

func _build_ui() -> void:
	_ui_built = true

	var scrim := ColorRect.new()
	scrim.name = "OverlayScrim"
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = COL_SCRIM
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.name = "OverlayCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_main_card = PanelContainer.new()
	_main_card.name = "OverlayShell"
	_main_card.custom_minimum_size = Vector2(1080.0, 680.0)
	_apply_glass_panel(_main_card, COL_GOLD_MATTE, {
		"bg_top": COL_MATTE_BG_TOP,
		"bg_bot": COL_MATTE_BG_BOT,
		"border_color": COL_HAIRLINE,
		"border_thickness": 1.0,
		"top_accent_width": 1.0,
		"left_accent_width": 0.0,
		"corner_radius": 2.0,
		"pad_h": 32.0,
		"pad_v": 26.0,
	})
	center.add_child(_main_card)

	var shell_vbox := VBoxContainer.new()
	shell_vbox.name = "ShellVBox"
	shell_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell_vbox.add_theme_constant_override("separation", 14)
	_main_card.add_child(shell_vbox)

	# Top Title & Frameless Right-Aligned Telemetry Header
	var top_bar := HBoxContainer.new()
	top_bar.name = "TopHeaderBar"
	top_bar.add_theme_constant_override("separation", 16)
	shell_vbox.add_child(top_bar)

	var brand_lbl := Label.new()
	brand_lbl.name = "OverlayTitleLabel"
	brand_lbl.text = "PROTOCOL: BOILERMAKER"
	brand_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(brand_lbl, &"display_bold", 22, COL_TEXT_PRIMARY, false)
	top_bar.add_child(brand_lbl)

	_header_stats_label = Label.new()
	_header_stats_label.name = "HeaderStatsLabel"
	_header_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_header_stats_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_header_stats_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_label(_header_stats_label, &"mono_regular", 12, COL_TEXT_MUTED, false)
	top_bar.add_child(_header_stats_label)

	# Horizontal Editorial Tab Strip sitting flush above a 1px hairline divider
	var tab_strip_vbox := VBoxContainer.new()
	tab_strip_vbox.name = "TabStripVBox"
	tab_strip_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_strip_vbox.add_theme_constant_override("separation", 0)
	shell_vbox.add_child(tab_strip_vbox)

	var tab_bar := HBoxContainer.new()
	tab_bar.name = "NavigationTabBar"
	tab_bar.add_theme_constant_override("separation", 6)
	tab_strip_vbox.add_child(tab_bar)

	var tab_specs: Array[Dictionary] = [
		{"id": TAB_PAUSE, "name": "PauseTabButton", "label": "PAUSE"},
		{"id": TAB_GARAGE, "name": "GarageTabButton", "label": "GARAGE"},
		{"id": TAB_ARCHIVE, "name": "ArchiveTabButton", "label": "ARCHIVE"},
		{"id": TAB_PROVOST, "name": "ProvostTabButton", "label": "PROVOST"},
		{"id": TAB_ACTIVITIES, "name": "ActivitiesTabButton", "label": "ACTIVITIES"},
	]
	for tspec: Dictionary in tab_specs:
		var tid: StringName = tspec["id"] as StringName
		var tbtn := Button.new()
		tbtn.name = str(tspec["name"])
		tbtn.text = str(tspec["label"])
		tbtn.custom_minimum_size = Vector2(0.0, 36.0)
		tbtn.pressed.connect(set_active_tab.bind(tid))
		tab_bar.add_child(tbtn)
		_tab_buttons[tid] = tbtn

	var tab_spacer := Control.new()
	tab_spacer.name = "TabBarSpacer"
	tab_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_bar.add_child(tab_spacer)

	var close_btn := Button.new()
	close_btn.name = "CloseOverlayButton"
	close_btn.text = "RESUME  [ESC]"
	close_btn.custom_minimum_size = Vector2(0.0, 36.0)
	_style_frameless_button(close_btn, 12)
	close_btn.pressed.connect(close_menu)
	tab_bar.add_child(close_btn)

	tab_strip_vbox.add_child(_make_hairline_divider("OverlayHeaderDivider", COL_HAIRLINE, 1.0, false))

	# Content Host Container
	var content_stack := Control.new()
	content_stack.name = "TabContentHost"
	content_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_stack.clip_contents = true
	shell_vbox.add_child(content_stack)

	_tab_panels[TAB_PAUSE] = _build_pause_tab(content_stack)
	_tab_panels[TAB_GARAGE] = _build_garage_tab(content_stack)
	_tab_panels[TAB_ARCHIVE] = _build_archive_tab(content_stack)
	_tab_panels[TAB_PROVOST] = _build_provost_tab(content_stack)
	_tab_panels[TAB_ACTIVITIES] = _build_activities_tab(content_stack)

	_apply_active_tab_visibility()


func _build_pause_tab(host: Control) -> Control:
	var root := VBoxContainer.new()
	root.name = "PausePanel"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	host.add_child(root)

	var cols := HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 24)
	root.add_child(cols)

	# Left column: Clean Typographic Pause Actions
	_pause_actions_card = VBoxContainer.new()
	_pause_actions_card.name = "PauseActionsCard"
	_pause_actions_card.custom_minimum_size = Vector2(288.0, 0.0)
	_pause_actions_card.add_theme_constant_override("separation", 5)
	cols.add_child(_pause_actions_card)

	var actions_hdr := Label.new()
	actions_hdr.text = "SESSION"
	_style_label(actions_hdr, &"micro", 11, COL_TEXT_MUTED, false)
	_pause_actions_card.add_child(actions_hdr)

	_resume_btn = _make_action_button(_pause_actions_card, "ResumeButton", "Resume Simulation", COL_GOLD_MATTE, true)
	_restart_checkpoint_btn = _make_action_button(_pause_actions_card, "RestartCheckpointButton", "Restart Checkpoint", COL_GOLD_MATTE, false)
	_pause_chapter_select_btn = _make_action_button(_pause_actions_card, "PauseChapterSelectButton", "Select Chapter  [L01-L12]", COL_GOLD_MATTE, false)
	_pause_activities_btn = _make_action_button(_pause_actions_card, "PauseActivitiesButton", "Activities & Minigames  [J]", COL_GOLD_MATTE, false)
	_pause_graphics_btn = _make_action_button(_pause_actions_card, "PauseGraphicsButton", "Graphics Preset", COL_GOLD_MATTE, false)
	_return_to_title_btn = _make_action_button(_pause_actions_card, "ReturnToTitleButton", "Return to Title Screen", COL_GOLD_MATTE, false)
	_quit_desktop_btn = _make_action_button(_pause_actions_card, "QuitDesktopButton", "Quit to Desktop", COL_CRIMSON, false)

	var left_sep := Control.new()
	left_sep.custom_minimum_size = Vector2(0.0, 6.0)
	_pause_actions_card.add_child(left_sep)
	_pause_actions_card.add_child(_make_hairline_divider("PauseStatusDivider", COL_HAIRLINE, 1.0, false))

	_pause_status_label = Label.new()
	_pause_status_label.name = "PauseStatusLabel"
	_pause_status_label.text = "Simulation paused. Select a slot to save or restore progress."
	_pause_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_pause_status_label, &"body_regular", 12, COL_TEXT_MUTED, false)
	_pause_actions_card.add_child(_pause_status_label)
	_pause_status_lbl = _pause_status_label

	cols.add_child(_make_hairline_divider("PauseColumnDivider", COL_HAIRLINE, 1.0, true))

	# Right column: Save/Load Slots 0-2, Embedded GraphicsMenu, OR Embedded ChapterSelectDrawer (strictly 3-way mutually exclusive!)
	var right_col := VBoxContainer.new()
	right_col.name = "PauseRightColumn"
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 10)
	cols.add_child(right_col)

	_pause_saves_container = VBoxContainer.new()
	_pause_saves_container.name = "PauseSavesContainer"
	_pause_saves_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_saves_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pause_saves_container.add_theme_constant_override("separation", 10)
	right_col.add_child(_pause_saves_container)

	var saves_hdr := Label.new()
	saves_hdr.text = "LOCAL SAVE SLOTS (0–2)"
	_style_label(saves_hdr, &"micro", 11, COL_TEXT_MUTED, false)
	_pause_saves_container.add_child(saves_hdr)

	_slot_cards.clear()
	_slot_info_labels.clear()
	_slot_load_buttons.clear()
	for idx: int in range(SAVE_SLOT_COUNT):
		var slot_card := PanelContainer.new()
		slot_card.name = "SaveSlotCard_%d" % idx
		slot_card.add_theme_stylebox_override(
			&"panel",
			_make_editorial_panel(COL_MATTE_ELEVATED, COL_HAIRLINE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 16.0, 14.0)
		)
		_pause_saves_container.add_child(slot_card)
		_slot_cards.append(slot_card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		slot_card.add_child(row)

		var info_lbl := Label.new()
		info_lbl.name = "SlotInfo_%d" % idx
		info_lbl.text = "Slot %d  ·  Empty" % (idx + 1)
		info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_label(info_lbl, &"mono_regular", 12, COL_TEXT_MUTED, false)
		row.add_child(info_lbl)
		_slot_info_labels.append(info_lbl)

		var save_btn := Button.new()
		save_btn.name = "SaveSlotBtn_%d" % idx
		save_btn.text = "SAVE"
		save_btn.custom_minimum_size = Vector2(84.0, 36.0)
		_style_button(save_btn, true, COL_GOLD_MATTE, false, 12)
		save_btn.pressed.connect(save_to_slot.bind(idx))
		row.add_child(save_btn)

		var load_btn := Button.new()
		load_btn.name = "LoadSlotBtn_%d" % idx
		load_btn.text = "LOAD"
		load_btn.custom_minimum_size = Vector2(84.0, 36.0)
		load_btn.disabled = true
		_style_button(load_btn, false, COL_STEEL, true, 12)
		load_btn.pressed.connect(load_from_slot.bind(idx))
		row.add_child(load_btn)
		_slot_load_buttons.append(load_btn)

	# Collapsible Embedded GraphicsMenu container (zero [F2] conflict; mutually exclusive in PauseRightColumn)
	_embedded_graphics_container = VBoxContainer.new()
	_embedded_graphics_container.name = "EmbeddedGraphicsContainer"
	_embedded_graphics_container.visible = false
	_embedded_graphics_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_embedded_graphics_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(_embedded_graphics_container)
	_mount_embedded_graphics_menu()

	# Collapsible Embedded ChapterSelectDrawer container (runtime-loaded; mutually exclusive in PauseRightColumn)
	_embedded_chapter_container = VBoxContainer.new()
	_embedded_chapter_container.name = "EmbeddedChapterContainer"
	_embedded_chapter_container.visible = false
	_embedded_chapter_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_embedded_chapter_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(_embedded_chapter_container)

	_embedded_chapter_fallback_lbl = Label.new()
	_embedded_chapter_fallback_lbl.name = "EmbeddedChapterFallbackLabel"
	_embedded_chapter_fallback_lbl.text = "Campaign chapter archive unavailable."
	_embedded_chapter_fallback_lbl.visible = false
	_style_label(_embedded_chapter_fallback_lbl, &"body_regular", 12, COL_TEXT_MUTED, false)
	_embedded_chapter_container.add_child(_embedded_chapter_fallback_lbl)

	return root


func _build_garage_tab(host: Control) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "GaragePanel"
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	host.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.name = "GarageVBox"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 14)
	scroll.add_child(vbox)

	# Top Bay Service Bar
	var svc_card := PanelContainer.new()
	svc_card.name = "GarageServiceCard"
	svc_card.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel(COL_MATTE_ELEVATED, COL_HAIRLINE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 18.0, 14.0)
	)
	vbox.add_child(svc_card)

	var svc_vbox := VBoxContainer.new()
	svc_vbox.add_theme_constant_override("separation", 10)
	svc_card.add_child(svc_vbox)

	var svc_hdr := Label.new()
	svc_hdr.text = "KNOY / BIDC MOTOR POOL  ·  BAY SERVICES"
	_style_label(svc_hdr, &"micro", 11, COL_TEXT_MUTED, false)
	svc_vbox.add_child(svc_hdr)

	var svc_row := HBoxContainer.new()
	svc_row.add_theme_constant_override("separation", 12)
	svc_vbox.add_child(svc_row)

	var repair_btn := Button.new()
	repair_btn.name = "RepairVehicleButton"
	repair_btn.text = "Repair Vehicle Hull  (Free)"
	repair_btn.custom_minimum_size = Vector2(240.0, 40.0)
	repair_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(repair_btn, false, COL_SAGE_OK, false, 13)
	repair_btn.pressed.connect(garage_repair_vehicle)
	svc_row.add_child(repair_btn)

	_garage_heat_btn = Button.new()
	_garage_heat_btn.name = "ClearHeatButton"
	_garage_heat_btn.text = "Clear 1★–2★ Heat"
	_garage_heat_btn.custom_minimum_size = Vector2(240.0, 40.0)
	_garage_heat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_garage_heat_btn, false, COL_GOLD_MATTE, false, 13)
	_garage_heat_btn.pressed.connect(garage_clear_heat)
	svc_row.add_child(_garage_heat_btn)

	_garage_status_label = Label.new()
	_garage_status_label.name = "GarageStatusLabel"
	_garage_status_label.text = "Knoy Hall Prototyping Bay ready. 3★+ Heat cannot be cleared here."
	_garage_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_garage_status_label, &"body_regular", 12, COL_TEXT_MUTED, false)
	svc_vbox.add_child(_garage_status_label)

	# 2x2 Vehicle Dispatch Grid
	var veh_card := PanelContainer.new()
	veh_card.name = "GarageVehicleCallCard"
	veh_card.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel(COL_MATTE_ELEVATED, COL_HAIRLINE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 18.0, 14.0)
	)
	vbox.add_child(veh_card)

	var veh_vbox := VBoxContainer.new()
	veh_vbox.add_theme_constant_override("separation", 10)
	veh_card.add_child(veh_vbox)

	var veh_hdr := Label.new()
	veh_hdr.text = "VEHICLE DISPATCH"
	_style_label(veh_hdr, &"micro", 11, COL_TEXT_MUTED, false)
	veh_vbox.add_child(veh_hdr)

	var veh_grid := GridContainer.new()
	veh_grid.name = "VehicleCallGrid"
	veh_grid.columns = 2
	veh_grid.add_theme_constant_override("h_separation", 10)
	veh_grid.add_theme_constant_override("v_separation", 8)
	veh_vbox.add_child(veh_grid)

	_garage_vehicle_rows.clear()
	for vid: StringName in SchemasScript.ALL_VEHICLE_IDS:
		var vbtn := Button.new()
		vbtn.name = "CallVehicle_%s" % String(vid)
		vbtn.text = _vehicle_display_name(vid)
		vbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		vbtn.custom_minimum_size = Vector2(0.0, 40.0)
		vbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbtn.pressed.connect(garage_call_vehicle.bind(vid))
		veh_grid.add_child(vbtn)
		_garage_vehicle_rows[vid] = vbtn

	# Engineering Upgrades Section
	var upg_hdr := Label.new()
	upg_hdr.text = "ENGINEERING UPGRADES"
	_style_label(upg_hdr, &"micro", 11, COL_TEXT_MUTED, false)
	vbox.add_child(upg_hdr)

	_garage_upgrade_vbox = VBoxContainer.new()
	_garage_upgrade_vbox.name = "GarageUpgradesVBox"
	_garage_upgrade_vbox.add_theme_constant_override("separation", 8)
	vbox.add_child(_garage_upgrade_vbox)

	return scroll


func _build_archive_tab(host: Control) -> Control:
	var root := VBoxContainer.new()
	root.name = "ArchivePanel"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	host.add_child(root)

	_archive_count_label = Label.new()
	_archive_count_label.name = "ArchiveCountLabel"
	_archive_count_label.text = "BRIGHTSPACE ARCHIVE  ·  0 / 10 RECOVERED"
	_style_label(_archive_count_label, &"micro", 11, COL_TEXT_MUTED, false)
	root.add_child(_archive_count_label)

	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 18)
	root.add_child(split)

	var list_scroll := ScrollContainer.new()
	list_scroll.custom_minimum_size = Vector2(340.0, 0.0)
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(list_scroll)

	_archive_list_vbox = VBoxContainer.new()
	_archive_list_vbox.name = "ArchiveLogListVBox"
	_archive_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_archive_list_vbox.add_theme_constant_override("separation", 5)
	list_scroll.add_child(_archive_list_vbox)

	# Control-style Dossier Reading Pane
	var detail_panel := PanelContainer.new()
	detail_panel.name = "ArchiveDetailPanel"
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel(COL_MATTE_DEEP, COL_HAIRLINE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 24.0, 22.0)
	)
	split.add_child(detail_panel)

	var dvbox := VBoxContainer.new()
	dvbox.add_theme_constant_override("separation", 12)
	detail_panel.add_child(dvbox)

	_archive_detail_title = Label.new()
	_archive_detail_title.name = "ArchiveDetailTitle"
	_archive_detail_title.text = "Select a Recovered Recording"
	_archive_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_archive_detail_title, &"display_bold", 18, COL_TEXT_PRIMARY, false)
	dvbox.add_child(_archive_detail_title)

	_archive_detail_meta = Label.new()
	_archive_detail_meta.name = "ArchiveDetailMeta"
	_archive_detail_meta.text = "Collect Brightspace Audio Logs across West Lafayette to decrypt transcripts."
	_archive_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_archive_detail_meta, &"mono_regular", 11, COL_TEXT_MUTED, false)
	dvbox.add_child(_archive_detail_meta)

	dvbox.add_child(_make_hairline_divider("ArchiveDetailDivider", COL_HAIRLINE, 1.0, false))

	var body_scroll := ScrollContainer.new()
	body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dvbox.add_child(body_scroll)

	_archive_detail_body = Label.new()
	_archive_detail_body.name = "ArchiveDetailTranscript"
	_archive_detail_body.text = ""
	_archive_detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_archive_detail_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(_archive_detail_body, &"body_regular", 14, COL_TEXT_PRIMARY, false)
	_archive_detail_body.add_theme_constant_override("line_spacing", 6)
	body_scroll.add_child(_archive_detail_body)

	_archive_play_btn = Button.new()
	_archive_play_btn.name = "PlayAudioLogCueButton"
	_archive_play_btn.text = "PLAY AUDIO CUE"
	_archive_play_btn.custom_minimum_size = Vector2(188.0, 38.0)
	_archive_play_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_archive_play_btn.disabled = true
	_style_button(_archive_play_btn, false, COL_GOLD_MATTE, true, 12)
	_archive_play_btn.pressed.connect(_on_play_archive_cue_pressed)
	dvbox.add_child(_archive_play_btn)

	return root


func _build_provost_tab(host: Control) -> Control:
	var root := VBoxContainer.new()
	root.name = "ProvostPanel"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 14)
	host.add_child(root)

	var hdr := Label.new()
	hdr.text = "PROVOST COMMAND AUTHORITY  ·  ENDING B"
	_style_label(hdr, &"display_bold", 16, COL_TEXT_PRIMARY, false)
	root.add_child(hdr)

	_provost_lock_banner = PanelContainer.new()
	_provost_lock_banner.name = "ProvostLockBanner"
	_provost_lock_banner.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel(Color(0.110, 0.043, 0.051, 0.88), COL_HAIRLINE, COL_CRIMSON, 2, 2, 16.0, 12.0)
	)
	root.add_child(_provost_lock_banner)

	_provost_lock_label = Label.new()
	_provost_lock_label.name = "ProvostLockLabel"
	_provost_lock_label.text = "Provost Root Access locked. Complete M06 via Ending B (Root Access) to unlock AURELIUS command authority."
	_provost_lock_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_provost_lock_label, &"body_regular", 13, COL_TEXT_PRIMARY, false)
	_provost_lock_banner.add_child(_provost_lock_label)

	var cmd_grid := HBoxContainer.new()
	cmd_grid.name = "ProvostCommandsRow"
	cmd_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_grid.add_theme_constant_override("separation", 14)
	root.add_child(cmd_grid)

	var cmd_specs: Array[Dictionary] = [
		{
			"id": PROVOST_CMD_STALKERS,
			"name": "SummonStalkersButton",
			"title": "SUMMON GOLD STAR-STALKERS",
			"desc": "Deploy 4 friendly Old Gold Star-Stalker escorts (0 hostile Heat spike).",
		},
		{
			"id": PROVOST_CMD_LOCOMOTIVE,
			"name": "CallLocomotiveButton",
			"title": "CALL LOCOMOTIVE VII",
			"desc": "Dispatch The Boilermaker Special Mk-VII directly to your campus coordinates.",
		},
		{
			"id": PROVOST_CMD_CRYO,
			"name": "CryoEruptionButton",
			"title": "TRIGGER CRYO-ERUPTION",
			"desc": "Vent -196°C Engineering Fountain LN2 geyser across West Lafayette plaza.",
		},
	]

	_provost_cmd_buttons.clear()
	var card_idx: int = 0
	for cspec: Dictionary in cmd_specs:
		var cid: StringName = cspec["id"] as StringName
		var card := PanelContainer.new()
		card.name = "ProvostCmdCard_%d" % card_idx
		card_idx += 1
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override(
			&"panel",
			_make_editorial_panel(COL_MATTE_ELEVATED, COL_HAIRLINE, COL_GOLD_MATTE, 2, 2, 18.0, 16.0)
		)
		cmd_grid.add_child(card)

		var cvbox := VBoxContainer.new()
		cvbox.add_theme_constant_override("separation", 10)
		card.add_child(cvbox)

		var ctitle := Label.new()
		ctitle.text = str(cspec["title"])
		ctitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_label(ctitle, &"display_bold", 14, COL_TEXT_PRIMARY, false)
		cvbox.add_child(ctitle)

		var cdesc := Label.new()
		cdesc.text = str(cspec["desc"])
		cdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cdesc.custom_minimum_size = Vector2(0.0, 52.0)
		_style_label(cdesc, &"body_regular", 12, COL_TEXT_MUTED, false)
		cvbox.add_child(cdesc)

		var cbtn := Button.new()
		cbtn.name = str(cspec["name"])
		cbtn.text = "EXECUTE COMMAND"
		cbtn.custom_minimum_size = Vector2(0.0, 38.0)
		cbtn.pressed.connect(execute_provost_command.bind(cid))
		cvbox.add_child(cbtn)
		_provost_cmd_buttons[cid] = cbtn

	_provost_status_label = Label.new()
	_provost_status_label.name = "ProvostStatusLabel"
	_provost_status_label.text = "Awaiting Provost Root directive."
	_provost_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_provost_status_label, &"body_regular", 13, COL_TEXT_MUTED, false)
	root.add_child(_provost_status_label)

	_provost_log_label = Label.new()
	_provost_log_label.name = "ProvostLogLabel"
	_provost_log_label.text = "Command History: None."
	_provost_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_provost_log_label, &"mono_regular", 12, COL_TEXT_MUTED, false)
	root.add_child(_provost_log_label)

	return root


func _build_activities_tab(host: Control) -> Control:
	var root := VBoxContainer.new()
	root.name = "ActivitiesPanel"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 10)
	host.add_child(root)

	var cols := HBoxContainer.new()
	cols.name = "ActivitiesColumns"
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	root.add_child(cols)

	# Left Column: 4 Playable Purdue Minigames + 6 Campus Stunt Jumps
	var left_scroll := ScrollContainer.new()
	left_scroll.name = "ActivitiesLeftScroll"
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_stretch_ratio = 1.16
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(left_scroll)

	var left_vbox := VBoxContainer.new()
	left_vbox.name = "ActivitiesLeftVBox"
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.add_theme_constant_override("separation", 10)
	left_scroll.add_child(left_vbox)

	var mg_hdr := Label.new()
	mg_hdr.name = "ActivitiesMinigamesHdr"
	mg_hdr.text = "PLAYABLE PURDUE MINIGAMES"
	_style_label(mg_hdr, &"micro", 11, COL_TEXT_MUTED, false)
	left_vbox.add_child(mg_hdr)

	_activities_minigame_widgets.clear()
	for m_idx: int in range(MINIGAME_ACTIVITY_SPECS.size()):
		var spec: Dictionary = MINIGAME_ACTIVITY_SPECS[m_idx]
		var mid: StringName = spec["id"] as StringName

		var card := PanelContainer.new()
		card.name = "ActivityCard_%d" % m_idx
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override(
			&"panel",
			_make_editorial_panel(COL_MATTE_ELEVATED, COL_HAIRLINE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 14.0, 12.0)
		)
		left_vbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var hdr_row := HBoxContainer.new()
		hdr_row.add_theme_constant_override("separation", 8)
		cv.add_child(hdr_row)

		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text = str(spec["title"])
		_style_label(name_lbl, &"display_semibold", 14, COL_TEXT_PRIMARY, false)
		hdr_row.add_child(name_lbl)

		var medal_lbl := Label.new()
		medal_lbl.name = "ActivityMedalLbl_%d" % m_idx
		medal_lbl.text = "NONE"
		medal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		medal_lbl.custom_minimum_size = Vector2(68.0, 22.0)
		_style_label(medal_lbl, &"mono_regular", 11, COL_TEXT_MUTED, false)
		hdr_row.add_child(medal_lbl)

		var sub_lbl := Label.new()
		sub_lbl.text = str(spec["subtitle"])
		sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_label(sub_lbl, &"body_regular", 11, COL_TEXT_MUTED, false)
		cv.add_child(sub_lbl)

		var stats_lbl := Label.new()
		stats_lbl.name = "ActivityStatsLbl_%d" % m_idx
		stats_lbl.text = "BEST 0  ·  PLAYS 0/0  ·  STREAK 0"
		_style_label(stats_lbl, &"mono_regular", 11, COL_TEXT_PRIMARY, false)
		cv.add_child(stats_lbl)

		var ctrl_row := HBoxContainer.new()
		ctrl_row.add_theme_constant_override("separation", 6)
		cv.add_child(ctrl_row)

		var opt_btns: Dictionary = {}
		if spec.has("options") and spec["options"] is Array:
			var opts: Array = spec["options"] as Array
			for o_idx: int in range(opts.size()):
				var opt_dict: Dictionary = opts[o_idx] as Dictionary
				var oval: int = int(opt_dict.get("value", 1))
				var obtn := Button.new()
				obtn.name = "ActivityOptBtn_%d_%d" % [m_idx, o_idx]
				obtn.text = str(opt_dict.get("label", "T%d" % oval))
				obtn.custom_minimum_size = Vector2(44.0, 30.0)
				_style_button(obtn, oval == int(_activities_minigame_selections.get(mid, oval)), COL_GOLD_MATTE, false, 11)
				obtn.pressed.connect(_on_activity_option_selected.bind(mid, oval))
				ctrl_row.add_child(obtn)
				opt_btns[oval] = obtn

		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ctrl_row.add_child(spacer)

		if bool(spec.get("has_pin", false)):
			var pin_id: String = str(spec.get("pin_id", ""))
			var pin_lbl: String = str(spec.get("pin_label", str(spec["title"])))
			var pin_fb: Vector3 = spec.get("pin_fallback", Vector3.ZERO) as Vector3
			var pin_btn := Button.new()
			pin_btn.name = "ActivityPinBtn_%d" % m_idx
			pin_btn.text = "PIN GPS"
			pin_btn.custom_minimum_size = Vector2(78.0, 30.0)
			_style_button(pin_btn, false, COL_STEEL, false, 11)
			pin_btn.pressed.connect(_on_activity_minigame_pin_pressed.bind(pin_id, pin_lbl, pin_fb))
			ctrl_row.add_child(pin_btn)

		var play_btn := Button.new()
		play_btn.name = "ActivityPlayBtn_%d" % m_idx
		play_btn.text = "PLAY"
		play_btn.custom_minimum_size = Vector2(84.0, 30.0)
		_style_button(play_btn, true, COL_GOLD_MATTE, false, 12)
		play_btn.pressed.connect(_on_activity_play_pressed.bind(mid))
		ctrl_row.add_child(play_btn)

		_activities_minigame_widgets[mid] = {
			"medal_lbl": medal_lbl,
			"stats_lbl": stats_lbl,
			"option_btns": opt_btns,
			"play_btn": play_btn,
		}

	# Stunt Jumps Card (Left Column Bottom)
	var stunts_card := PanelContainer.new()
	stunts_card.name = "ActivitiesStuntsCard"
	stunts_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stunts_card.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel(COL_MATTE_ELEVATED, COL_HAIRLINE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 14.0, 12.0)
	)
	left_vbox.add_child(stunts_card)

	var stunts_v := VBoxContainer.new()
	stunts_v.add_theme_constant_override("separation", 8)
	stunts_card.add_child(stunts_v)

	_activities_stunt_header_label = Label.new()
	_activities_stunt_header_label.name = "ActivitiesStuntsHdr"
	_activities_stunt_header_label.text = "STUNT JUMPS  ·  0 / 6  ·  BEST 0.0m"
	_style_label(_activities_stunt_header_label, &"display_semibold", 13, COL_TEXT_PRIMARY, false)
	stunts_v.add_child(_activities_stunt_header_label)

	_activities_stunt_list_vbox = VBoxContainer.new()
	_activities_stunt_list_vbox.name = "ActivitiesStuntsListVBox"
	_activities_stunt_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activities_stunt_list_vbox.add_theme_constant_override("separation", 5)
	stunts_v.add_child(_activities_stunt_list_vbox)

	# Right Column: Active Custom GPS Pin Card + 6 Campus NPC Hubs
	var right_scroll := ScrollContainer.new()
	right_scroll.name = "ActivitiesRightScroll"
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_stretch_ratio = 0.94
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(right_scroll)

	var right_vbox := VBoxContainer.new()
	right_vbox.name = "ActivitiesRightVBox"
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 10)
	right_scroll.add_child(right_vbox)

	_activities_pin_card = PanelContainer.new()
	_activities_pin_card.name = "ActivitiesCustomPinCard"
	_activities_pin_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activities_pin_card.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel(COL_MATTE_ELEVATED, COL_HAIRLINE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 14.0, 10.0)
	)
	right_vbox.add_child(_activities_pin_card)

	var pin_row := HBoxContainer.new()
	pin_row.add_theme_constant_override("separation", 8)
	_activities_pin_card.add_child(pin_row)

	_activities_pin_status_label = Label.new()
	_activities_pin_status_label.name = "ActivitiesPinStatusLbl"
	_activities_pin_status_label.text = "NO CUSTOM GPS PIN ACTIVE"
	_activities_pin_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activities_pin_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_activities_pin_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_activities_pin_status_label, &"mono_regular", 11, COL_TEXT_MUTED, false)
	pin_row.add_child(_activities_pin_status_label)

	_activities_pin_clear_btn = Button.new()
	_activities_pin_clear_btn.name = "ActivitiesPinClearBtn"
	_activities_pin_clear_btn.text = "CLEAR PIN"
	_activities_pin_clear_btn.custom_minimum_size = Vector2(88.0, 30.0)
	_activities_pin_clear_btn.disabled = true
	_style_button(_activities_pin_clear_btn, false, COL_STEEL, true, 11)
	_activities_pin_clear_btn.pressed.connect(clear_activity_waypoint)
	pin_row.add_child(_activities_pin_clear_btn)

	var hubs_hdr := Label.new()
	hubs_hdr.name = "ActivitiesHubsHdr"
	hubs_hdr.text = "CAMPUS NPC HUBS & ALLIES"
	_style_label(hubs_hdr, &"micro", 11, COL_TEXT_MUTED, false)
	right_vbox.add_child(hubs_hdr)

	_activities_hubs_list_vbox = VBoxContainer.new()
	_activities_hubs_list_vbox.name = "ActivitiesHubsListVBox"
	_activities_hubs_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activities_hubs_list_vbox.add_theme_constant_override("separation", 6)
	right_vbox.add_child(_activities_hubs_list_vbox)

	_activities_status_label = Label.new()
	_activities_status_label.name = "ActivitiesStatusLabel"
	_activities_status_label.text = "Launch minigames directly or pin custom GPS routes without overwriting mission waypoints."
	_activities_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_activities_status_label, &"body_regular", 11, COL_TEXT_MUTED, false)
	root.add_child(_activities_status_label)

	return root


func _mount_embedded_graphics_menu() -> void:
	if _embedded_graphics_container == null or not ResourceLoader.exists(GRAPHICS_MENU_SCRIPT_PATH):
		return
	var gscript: Resource = load(GRAPHICS_MENU_SCRIPT_PATH)
	if gscript is Script:
		var inst: Variant = (gscript as Script).new()
		if inst is Control:
			_embedded_graphics_menu = inst as Control
			_embedded_graphics_menu.set("embedded_mode", true)
			_embedded_graphics_menu.set("handle_f2_hotkey", false)
			_embedded_graphics_menu.set("manage_pause_and_mouse", false)
			_embedded_graphics_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_embedded_graphics_menu.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_embedded_graphics_container.add_child(_embedded_graphics_menu)


func _reset_pause_right_column_to_saves() -> void:
	_pause_graphics_open = false
	_pause_chapter_open = false
	if _embedded_graphics_container != null:
		_embedded_graphics_container.visible = false
	if _embedded_chapter_container != null:
		_embedded_chapter_container.visible = false
	if is_instance_valid(_embedded_chapter_drawer):
		_embedded_chapter_drawer.visible = false
	if _pause_saves_container != null:
		_pause_saves_container.visible = true
	if is_instance_valid(_pause_graphics_btn):
		_pause_graphics_btn.text = "Graphics Preset"
	if is_instance_valid(_pause_chapter_select_btn):
		_pause_chapter_select_btn.text = "Select Chapter  [L01-L12]"


func _on_pause_graphics_pressed() -> void:
	_play_ui_sfx(&"sfx_ui_click")
	var will_open: bool = not _pause_graphics_open
	if _embedded_graphics_container != null and _embedded_graphics_container.visible != _pause_graphics_open:
		will_open = not _embedded_graphics_container.visible
	if not will_open:
		_reset_pause_right_column_to_saves()
		return

	_pause_graphics_open = true
	_pause_chapter_open = false
	if _pause_saves_container != null:
		_pause_saves_container.visible = false
	if _embedded_chapter_container != null:
		_embedded_chapter_container.visible = false
	if is_instance_valid(_embedded_chapter_drawer):
		_embedded_chapter_drawer.visible = false
	if _embedded_graphics_container != null:
		_embedded_graphics_container.visible = true
	if is_instance_valid(_pause_graphics_btn):
		_pause_graphics_btn.text = "Back to Save Slots"
	if is_instance_valid(_pause_chapter_select_btn):
		_pause_chapter_select_btn.text = "Select Chapter  [L01-L12]"
	if is_instance_valid(_embedded_graphics_menu) and _embedded_graphics_menu.has_method(&"refresh_telemetry"):
		_embedded_graphics_menu.call(&"refresh_telemetry")


func _toggle_embedded_graphics_panel() -> void:
	_on_pause_graphics_pressed()


func _ensure_embedded_chapter_drawer() -> Control:
	if is_instance_valid(_embedded_chapter_drawer):
		if _embedded_chapter_fallback_lbl != null:
			_embedded_chapter_fallback_lbl.visible = false
		if is_inside_tree():
			_connect_embedded_chapter_drawer_signals()
		return _embedded_chapter_drawer
	_embedded_chapter_drawer = null

	if _embedded_chapter_container == null:
		return null
	if not ResourceLoader.exists(CHAPTER_SELECT_DRAWER_SCRIPT_PATH):
		if _embedded_chapter_fallback_lbl != null:
			_embedded_chapter_fallback_lbl.visible = true
		return null

	var dscript_res: Resource = load(CHAPTER_SELECT_DRAWER_SCRIPT_PATH)
	if not (dscript_res is Script):
		if _embedded_chapter_fallback_lbl != null:
			_embedded_chapter_fallback_lbl.visible = true
		return null

	var dscript: Script = dscript_res as Script
	if not dscript.can_instantiate():
		if _embedded_chapter_fallback_lbl != null:
			_embedded_chapter_fallback_lbl.visible = true
		return null

	var inst: Variant = dscript.new()
	if not (inst is Control):
		if inst is Node:
			(inst as Node).queue_free()
		if _embedded_chapter_fallback_lbl != null:
			_embedded_chapter_fallback_lbl.visible = true
		return null

	var drawer_ctrl: Control = inst as Control
	if drawer_ctrl.name.is_empty() or drawer_ctrl.name.begins_with("@"):
		drawer_ctrl.name = "EmbeddedChapterSelectDrawer"
	if drawer_ctrl.has_method(&"set_embedded_mode"):
		drawer_ctrl.call(&"set_embedded_mode", true)
	elif _has_property(drawer_ctrl, "embedded_mode"):
		drawer_ctrl.set("embedded_mode", true)
	if _has_property(drawer_ctrl, "manage_pause_and_mouse"):
		drawer_ctrl.set("manage_pause_and_mouse", false)
	drawer_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drawer_ctrl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	drawer_ctrl.visible = _pause_chapter_open

	_embedded_chapter_drawer = drawer_ctrl
	if _embedded_chapter_fallback_lbl != null:
		_embedded_chapter_fallback_lbl.visible = false
	_embedded_chapter_container.add_child(_embedded_chapter_drawer)
	if _embedded_chapter_drawer.has_method(&"set_embedded_mode"):
		_embedded_chapter_drawer.call(&"set_embedded_mode", true)
	elif _has_property(_embedded_chapter_drawer, "embedded_mode"):
		_embedded_chapter_drawer.set("embedded_mode", true)
	_embedded_chapter_drawer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_embedded_chapter_drawer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if is_inside_tree():
		_connect_embedded_chapter_drawer_signals()
	if _embedded_chapter_drawer.has_method(&"refresh_chapters"):
		_embedded_chapter_drawer.call(&"refresh_chapters")
	elif _embedded_chapter_drawer.has_method(&"refresh"):
		_embedded_chapter_drawer.call(&"refresh")
	return _embedded_chapter_drawer


func _on_pause_chapter_select_pressed() -> void:
	_play_ui_sfx(&"sfx_ui_click")
	var will_open: bool = not _pause_chapter_open
	if _embedded_chapter_container != null and _embedded_chapter_container.visible != _pause_chapter_open:
		will_open = not _embedded_chapter_container.visible
	if not will_open:
		_reset_pause_right_column_to_saves()
		return

	_pause_chapter_open = true
	_pause_graphics_open = false
	if _pause_saves_container != null:
		_pause_saves_container.visible = false
	if _embedded_graphics_container != null:
		_embedded_graphics_container.visible = false
	var drawer: Control = _ensure_embedded_chapter_drawer()
	if is_instance_valid(drawer):
		drawer.visible = true
		if drawer.has_method(&"refresh_chapters"):
			drawer.call(&"refresh_chapters")
		elif drawer.has_method(&"refresh"):
			drawer.call(&"refresh")
	if _embedded_chapter_container != null:
		_embedded_chapter_container.visible = true
	if is_instance_valid(_pause_chapter_select_btn):
		_pause_chapter_select_btn.text = "Back to Save Slots"
	if is_instance_valid(_pause_graphics_btn):
		_pause_graphics_btn.text = "Graphics Preset"


func _on_embedded_chapter_close_requested() -> void:
	_play_ui_sfx(&"sfx_ui_click")
	_reset_pause_right_column_to_saves()


func _on_restart_checkpoint_pressed() -> void:
	var campaign_world: Node = (
		get_tree().get_first_node_in_group(&"campaign_world")
		if (is_inside_tree() and get_tree() != null)
		else null
	)
	if is_instance_valid(campaign_world) and campaign_world.has_method(&"restart_checkpoint"):
		_play_ui_sfx(&"sfx_ui_click")
		campaign_world.call(&"restart_checkpoint")
		_set_pause_status("Checkpoint restored.", COL_SAGE_OK)
		set_overlay_open(false)
		return

	var gs: Node = _game_state()
	if gs != null:
		var cur_hp: float = float(gs.get("hp"))
		var max_hp_val: float = float(gs.get("max_hp"))
		if not is_finite(max_hp_val) or max_hp_val <= 0.0:
			max_hp_val = 100.0
		if not is_finite(cur_hp) or cur_hp <= 0.0 or cur_hp < max_hp_val * 0.5:
			if gs.has_method(&"heal_player"):
				gs.call(&"heal_player", max_hp_val, 25.0)
			elif gs.has_method(&"set_health"):
				gs.call(&"set_health", max_hp_val, 50.0)
		_refresh_header_stats()
		_notify_hud_refresh_from_gamestate()
	_play_ui_sfx(&"sfx_brightspace_chime")
	_set_pause_status("Open-World Sandbox active · Vitals stabilized at current position.", COL_SAGE_OK)


func _on_pause_chapter_selected(level_idx: int, _level_id: StringName = &"") -> void:
	_play_ui_sfx(&"sfx_ui_click")
	var clamped_idx: int = clampi(level_idx, 1, 12)
	var gs: Node = _game_state()
	var campaign_world: Node = (
		get_tree().get_first_node_in_group(&"campaign_world")
		if (is_inside_tree() and get_tree() != null)
		else null
	)

	if is_instance_valid(campaign_world):
		_apply_gs_campaign_level(gs, clamped_idx)
		if campaign_world.has_method(&"load_campaign_level"):
			campaign_world.call(&"load_campaign_level", clamped_idx)
		set_overlay_open(false)
		return

	if gs != null:
		if gs.has_method(&"reset_for_campaign"):
			gs.call(&"reset_for_campaign")
		_apply_gs_campaign_level(gs, clamped_idx)

	if _can_transition_world_scene():
		_release_pause_for_scene_transition()
		var target_scene: String = (
			CAMPAIGN_WORLD_SCENE_PATH
			if ResourceLoader.exists(CAMPAIGN_WORLD_SCENE_PATH)
			else MAIN_WORLD_SCENE_PATH
		)
		if ResourceLoader.exists(target_scene):
			get_tree().change_scene_to_file(target_scene)
	else:
		_set_pause_status("Selected Chapter L%02d." % clamped_idx, COL_SAGE_OK)
		_refresh_all_views()
		set_overlay_open(false)


func _on_quit_title_pressed() -> void:
	return_to_title_screen()


func _apply_gs_campaign_level(gs: Node, clamped_idx: int) -> void:
	if gs == null:
		return
	if gs.has_method(&"set_campaign_level"):
		var argc: int = _get_method_arg_count(gs, &"set_campaign_level")
		if argc >= 2:
			gs.call(&"set_campaign_level", clamped_idx, &"")
		else:
			gs.call(&"set_campaign_level", clamped_idx)
	elif _has_property(gs, "campaign_level_index"):
		gs.set("campaign_level_index", clamped_idx)


func _is_gs_open_world(gs: Node) -> bool:
	if gs == null:
		return false
	var raw_fr: Variant = gs.get("is_freeroam")
	if typeof(raw_fr) == TYPE_BOOL and bool(raw_fr):
		return true
	var raw_mode: Variant = gs.get("game_mode")
	if typeof(raw_mode) == TYPE_STRING or typeof(raw_mode) == TYPE_STRING_NAME:
		if String(raw_mode).strip_edges().to_lower() == "open_world":
			return true
	return false


func _read_gs_mission_id_str(gs: Node) -> String:
	if gs == null:
		return ""
	var raw_m: Variant = gs.get("current_mission_id")
	if typeof(raw_m) == TYPE_STRING or typeof(raw_m) == TYPE_STRING_NAME:
		return String(raw_m).strip_edges()
	return ""


func _read_gs_campaign_level_index(gs: Node) -> int:
	if gs == null:
		return 1
	var raw_lvl: Variant = gs.get("campaign_level_index")
	if raw_lvl is int or raw_lvl is float:
		return clampi(int(raw_lvl), 1, 12)
	var cur_m: String = _read_gs_mission_id_str(gs).to_upper()
	if cur_m.begins_with("L") and cur_m.length() >= 3:
		var num_part: String = cur_m.substr(1, 2)
		if num_part.is_valid_int():
			return clampi(num_part.to_int(), 1, 12)
	return 1


func _can_transition_world_scene() -> bool:
	if not is_inside_tree() or get_tree() == null:
		return false
	var cur_scene: Node = get_tree().current_scene
	if not is_instance_valid(cur_scene):
		return false
	var sname: String = String(cur_scene.name)
	if sname.contains("Runner") or sname.contains("Test") or sname.contains("Harness"):
		return false
	var spath: String = cur_scene.scene_file_path
	if spath.is_empty() or spath.begins_with("res://tests/"):
		return false
	if (
		spath == CAMPAIGN_WORLD_SCENE_PATH
		or spath == OPEN_WORLD_SCENE_PATH
		or spath == MAIN_WORLD_SCENE_PATH
	):
		return true
	return spath.begins_with("res://world/")


func _release_pause_for_scene_transition() -> void:
	_reset_pause_right_column_to_saves()
	visible = false
	if _paused_by_self and is_inside_tree() and get_tree() != null:
		_paused_by_self = false
		get_tree().paused = false
	elif is_inside_tree() and get_tree() != null and get_tree().paused:
		get_tree().paused = false


func _handle_post_load_world_sync(gs: Node) -> void:
	if gs == null or not is_inside_tree() or get_tree() == null:
		return
	var cur_scene: Node = get_tree().current_scene
	var cur_scene_path: String = ""
	if is_instance_valid(cur_scene):
		var sname: String = String(cur_scene.name)
		if not sname.contains("Runner") and not sname.contains("Test") and not sname.contains("Harness"):
			cur_scene_path = cur_scene.scene_file_path
	var is_world_scene: bool = (
		cur_scene_path == CAMPAIGN_WORLD_SCENE_PATH
		or cur_scene_path == OPEN_WORLD_SCENE_PATH
		or cur_scene_path == MAIN_WORLD_SCENE_PATH
	)
	var campaign_world: Node = get_tree().get_first_node_in_group(&"campaign_world")
	if not is_world_scene and not is_instance_valid(campaign_world):
		return

	var want_open_world: bool = _is_gs_open_world(gs)
	var cur_m: String = _read_gs_mission_id_str(gs)
	if not want_open_world:
		if is_instance_valid(campaign_world):
			var target_lvl: int = _read_gs_campaign_level_index(gs)
			if campaign_world.has_method(&"load_campaign_level"):
				campaign_world.call(&"load_campaign_level", target_lvl)
			set_overlay_open(false)
		elif (
			is_world_scene
			and cur_scene_path != ""
			and (cur_m.is_empty() or cur_m.to_upper().begins_with("L"))
			and ResourceLoader.exists(CAMPAIGN_WORLD_SCENE_PATH)
		):
			_release_pause_for_scene_transition()
			get_tree().change_scene_to_file(CAMPAIGN_WORLD_SCENE_PATH)
	else:
		var target_ow_scene: String = (
			OPEN_WORLD_SCENE_PATH
			if ResourceLoader.exists(OPEN_WORLD_SCENE_PATH)
			else MAIN_WORLD_SCENE_PATH
		)
		if (
			is_world_scene
			and (is_instance_valid(campaign_world) or (cur_scene_path != "" and cur_scene_path != target_ow_scene))
			and ResourceLoader.exists(target_ow_scene)
		):
			_release_pause_for_scene_transition()
			get_tree().change_scene_to_file(target_ow_scene)
		elif is_instance_valid(campaign_world):
			set_overlay_open(false)


# ==============================================================================
# View Refresh Helpers
# ==============================================================================

func _apply_active_tab_visibility() -> void:
	if not _ui_built:
		return
	var provost_unlocked: bool = is_provost_wheel_unlocked()
	for tid: StringName in ALL_TABS:
		if _tab_panels.has(tid):
			(_tab_panels[tid] as Control).visible = (tid == _active_tab)
		if _tab_buttons.has(tid):
			var btn: Button = _tab_buttons[tid] as Button
			if tid == TAB_PROVOST:
				btn.text = "PROVOST" if provost_unlocked else "PROVOST (LOCKED)"
			_style_tab_button(btn, tid == _active_tab, tid == TAB_PROVOST and not provost_unlocked)


func _refresh_all_views() -> void:
	if not _ui_built:
		return
	_refresh_header_stats()
	_apply_active_tab_visibility()
	_refresh_pause_tab()
	_refresh_garage_tab()
	refresh_archive()
	_refresh_provost_tab()
	refresh_activities()


func _refresh_header_stats() -> void:
	if _header_stats_label == null:
		return
	var gs: Node = _game_state()
	var grit: int = int(gs.get("grit_tokens")) if gs != null else 0
	var stars: int = _get_current_heat_stars()
	var logs_found: int = get_displayed_audio_logs().size()
	var mode_txt: String = "FREE-ROAM" if _is_gs_open_world(gs) else "CAMPAIGN"
	if is_provost_wheel_unlocked():
		mode_txt = "PROVOST ROOT"
	_header_stats_label.text = "%s  ·  %s GRIT  ·  %d★ HEAT  ·  %d/10 LOGS" % [
		mode_txt, _format_int_commas(grit), stars, logs_found
	]


func _refresh_pause_tab() -> void:
	var summaries: Array[Dictionary] = get_save_slot_summaries()
	for idx: int in range(mini(SAVE_SLOT_COUNT, _slot_info_labels.size())):
		var sdata: Dictionary = summaries[idx] if idx < summaries.size() else {"exists": false, "metadata": {}}
		var exists: bool = bool(sdata.get("exists", false))
		var meta: Dictionary = sdata.get("metadata", {}) as Dictionary if sdata.get("metadata", null) is Dictionary else {}

		if exists:
			var is_ow_meta: bool = bool(meta.get("is_freeroam", false)) or str(meta.get("game_mode", "")).strip_edges().to_lower() == "open_world"
			var mode_str: String = "Free-Roam" if is_ow_meta else "Campaign"
			var mission_str: String = str(meta.get("current_mission_id", meta.get("mission_id", ""))).strip_edges()
			if mission_str.is_empty():
				var meta_lvl: int = int(meta.get("campaign_level_index", 0))
				if not is_ow_meta and meta_lvl >= 1 and meta_lvl <= 12:
					mission_str = "L%02d" % meta_lvl
				else:
					mission_str = "Open Campus"
			var grit_val: int = int(meta.get("grit_tokens", 0))
			var logs_val: int = int(meta.get("audio_logs_count", meta.get("collected_logs_count", 0)))
			_slot_info_labels[idx].text = "Slot %d  ·  %s (%s)  ·  %s Grit  ·  %d/10 Logs" % [
				idx + 1, mode_str, mission_str, _format_int_commas(grit_val), logs_val
			]
			_slot_info_labels[idx].add_theme_color_override(&"font_color", COL_TEXT_PRIMARY)
		else:
			_slot_info_labels[idx].text = "Slot %d  ·  Empty" % (idx + 1)
			_slot_info_labels[idx].add_theme_color_override(&"font_color", COL_TEXT_MUTED)

		if idx < _slot_cards.size():
			_slot_cards[idx].add_theme_stylebox_override(
				&"panel",
				_make_editorial_panel(
					COL_MATTE_ELEVATED,
					COL_HAIRLINE,
					COL_GOLD_MATTE if exists else Color(0.0, 0.0, 0.0, 0.0),
					2 if exists else 0,
					2,
					16.0,
					14.0
				)
			)

		if idx < _slot_load_buttons.size():
			_slot_load_buttons[idx].disabled = not exists
			_style_button(_slot_load_buttons[idx], false, COL_STEEL, not exists, 12)


func _refresh_garage_tab() -> void:
	var gs: Node = _game_state()
	var grit: int = int(gs.get("grit_tokens")) if gs != null else 0
	var stars: int = _get_current_heat_stars()

	if _garage_heat_btn != null:
		if stars > MAX_GARAGE_CLEARABLE_STARS:
			_garage_heat_btn.text = "Clear Heat Locked  (%d★ — 3★+ Rejected)" % stars
			_style_outlined_button(_garage_heat_btn, COL_CRIMSON, 13)
		else:
			_garage_heat_btn.text = "Clear 1★–2★ Heat  (%d★)" % stars
			_style_button(_garage_heat_btn, false, COL_GOLD_MATTE, false, 13)

	for vid: StringName in _garage_vehicle_rows.keys():
		var vbtn: Button = _garage_vehicle_rows[vid] as Button
		var unlocked: bool = (gs != null and gs.has_method(&"has_vehicle") and bool(gs.call(&"has_vehicle", vid)))
		var disp: String = _vehicle_display_name(vid)
		var is_called: bool = (unlocked and vid == _last_called_vehicle_id)
		vbtn.disabled = not unlocked
		vbtn.text = ("Call  ·  %s" % disp) if unlocked else ("%s  (Locked)" % disp)
		_style_button(vbtn, is_called, COL_GOLD_MATTE if is_called else COL_STEEL, not unlocked, 13)

	if _garage_upgrade_vbox == null:
		return
	for child: Node in _garage_upgrade_vbox.get_children():
		_garage_upgrade_vbox.remove_child(child)
		child.queue_free()

	for upg: Dictionary in get_garage_upgrades():
		var uid: String = str(upg["id"])
		var maxed: bool = bool(upg["maxed"])
		var owned_any: bool = bool(upg["owned"])
		var cost: int = int(upg["cost"])
		var affordable: bool = (not maxed and grit >= cost)

		var row_panel := PanelContainer.new()
		row_panel.name = "UpgradeRow_%s" % uid
		row_panel.add_theme_stylebox_override(
			&"panel",
			_make_editorial_panel(
				COL_MATTE_ELEVATED,
				COL_HAIRLINE,
				COL_SAGE_OK if maxed else Color(0.0, 0.0, 0.0, 0.0),
				2 if maxed else 0,
				2,
				16.0,
				12.0
			)
		)
		_garage_upgrade_vbox.add_child(row_panel)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row_panel.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)

		var n_lbl := Label.new()
		var tier_tag: String = ""
		if str(upg["type"]) == "tier":
			tier_tag = "  ·  Tier %d/%d" % [int(upg["tier"]), int(upg["max_tier"])]
		elif owned_any:
			tier_tag = "  ·  Installed"
		n_lbl.text = "%s%s" % [str(upg["name"]), tier_tag]
		_style_label(n_lbl, &"display_semibold", 14, COL_TEXT_PRIMARY, false)
		info.add_child(n_lbl)

		var d_lbl := Label.new()
		d_lbl.text = str(upg["description"])
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_label(d_lbl, &"body_regular", 12, COL_TEXT_MUTED, false)
		info.add_child(d_lbl)

		var buy_btn := Button.new()
		buy_btn.name = "BuyUpgrade_%s" % uid
		buy_btn.custom_minimum_size = Vector2(156.0, 36.0)
		buy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if maxed:
			buy_btn.text = "INSTALLED" if str(upg["type"]) == "bool" else "MAXED"
			buy_btn.disabled = true
			_style_sage_badge_button(buy_btn, 12)
		else:
			buy_btn.text = "BUY  ·  %d GRIT" % cost
			buy_btn.disabled = not affordable
			_style_button(buy_btn, affordable, COL_GOLD_MATTE if affordable else COL_STEEL, not affordable, 12)
		buy_btn.pressed.connect(garage_purchase_upgrade.bind(uid))
		row.add_child(buy_btn)


func _refresh_archive_detail_pane() -> void:
	if _archive_detail_title == null or _archive_detail_meta == null or _archive_detail_body == null:
		return
	if _selected_log_id == &"":
		_archive_detail_title.text = "No Recovered Recording Selected"
		_archive_detail_meta.text = "Explore campus landmarks to recover all 10 Brightspace Audio Logs."
		_archive_detail_body.text = ""
		if _archive_play_btn != null:
			_archive_play_btn.disabled = true
			_style_button(_archive_play_btn, false, COL_STEEL, true, 12)
		return

	var entry: Dictionary = get_audio_log_entry(_selected_log_id)
	_archive_detail_title.text = "%s  ·  %s" % [String(_selected_log_id), str(entry["title"])]
	_archive_detail_meta.text = "%s  ·  %s  ·  %s" % [
		str(entry["course"]), str(entry["filename"]), str(entry["location"])
	]
	_archive_detail_body.text = str(entry["transcript"])
	if _archive_play_btn != null:
		_archive_play_btn.disabled = false
		_style_button(_archive_play_btn, true, COL_GOLD_MATTE, false, 12)


func _refresh_provost_tab() -> void:
	var unlocked: bool = is_provost_wheel_unlocked()
	if _provost_lock_banner != null:
		_provost_lock_banner.visible = not unlocked
	for cid: StringName in _provost_cmd_buttons.keys():
		var cbtn: Button = _provost_cmd_buttons[cid] as Button
		cbtn.disabled = not unlocked
		_style_button(cbtn, cid == _last_provost_command and unlocked, COL_GOLD_MATTE if unlocked else COL_STEEL, not unlocked, 12)
	if _provost_log_label != null:
		if _provost_history.is_empty():
			_provost_log_label.text = "Command History: None."
		else:
			var recent: Array[String] = []
			var start_idx: int = maxi(0, _provost_history.size() - 5)
			for i: int in range(start_idx, _provost_history.size()):
				recent.append(str(_provost_history[i]["command"]))
			_provost_log_label.text = "Command History: %s" % " -> ".join(recent)


# ==============================================================================
# Internal Delegation, Fallback & Domain Helpers
# ==============================================================================

func _normalize_tab_name(raw: StringName) -> StringName:
	var low: String = String(raw).strip_edges().to_lower()
	if low.contains("garage") or low.contains("knoy"):
		return TAB_GARAGE
	if low.contains("archive") or low.contains("log") or low.contains("brightspace"):
		return TAB_ARCHIVE
	if low.contains("provost") or low.contains("wheel"):
		return TAB_PROVOST
	if low.contains("activit") or low.contains("minigame") or low.contains("stunt"):
		return TAB_ACTIVITIES
	return TAB_PAUSE


func _normalize_provost_command(cmd_id: StringName) -> StringName:
	var low: String = String(cmd_id).strip_edges().to_lower()
	match low:
		"summon_gold_stalkers", "summon_gold_star_stalkers", "summon_star_stalkers", "summon_stalkers", "gold_star_stalkers", "summon_bodyguards", "provost_summon_bodyguards", "provost_summon_stalkers":
			return PROVOST_CMD_STALKERS
		"call_locomotive_vii", "summon_locomotive_vii", "call_locomotive", "locomotive_vii", "provost_call_locomotive":
			return PROVOST_CMD_LOCOMOTIVE
		"trigger_cryo_eruption", "cryo_eruption", "fountain_cryo_eruption", "trigger_fountain_cryo_eruption", "provost_cryo_eruption":
			return PROVOST_CMD_CRYO
		_:
			return &""


func _try_delegate_provost_command(canonical: StringName) -> bool:
	var providers: Array[Node] = []
	var fra: Node = _find_node_by_script_suffix("FreeRoamActivities.gd")
	if fra != null:
		providers.append(fra)
	var mm: Node = _mission_manager()
	if mm != null:
		providers.append(mm)
	var cd: Node = _campus_director()
	if cd != null:
		providers.append(cd)

	for prov: Node in providers:
		for mname: StringName in [&"execute_provost_power", &"execute_provost_command", &"trigger_provost_command"]:
			if prov.has_method(mname):
				var argc: int = _get_method_arg_count(prov, mname)
				var res: Variant = prov.call(mname, canonical, Vector3.ZERO) if argc >= 2 else prov.call(mname, canonical)
				if typeof(res) == TYPE_BOOL and bool(res):
					_set_provost_status("Provost directive executed: %s." % String(canonical), COL_SAGE_OK)
					return true
		if prov.has_method(canonical):
			var d_argc: int = _get_method_arg_count(prov, canonical)
			var dres: Variant = prov.call(canonical, Vector3.ZERO) if d_argc >= 1 else prov.call(canonical)
			if typeof(dres) != TYPE_BOOL or bool(dres):
				_set_provost_status("Provost directive executed: %s." % String(canonical), COL_SAGE_OK)
				return true
	return false


func _execute_provost_local_fallback(canonical: StringName) -> void:
	var gs: Node = _game_state()
	match canonical:
		PROVOST_CMD_STALKERS:
			# Friendly Old Gold Star-Stalker escorts — NEVER spike hostile heat_score!
			if gs != null and gs.has_method(&"set_mission_flag"):
				gs.call(&"set_mission_flag", "provost_gold_stalkers_active", true)
			_spawn_friendly_gold_stalker_markers_in_live_world()
			_play_ui_sfx(&"sfx_carillon_bell")
			_set_provost_status("Deployed 4 friendly Old Gold Star-Stalker bodyguards (0★ hostile Heat).", COL_GOLD_MATTE)
		PROVOST_CMD_LOCOMOTIVE:
			if gs != null and gs.has_method(&"unlock_vehicle"):
				gs.call(&"unlock_vehicle", SchemasScript.VEH_BOILERMAKER_SPECIAL)
			_try_spawn_vehicle_in_live_world(SchemasScript.VEH_BOILERMAKER_SPECIAL)
			_play_ui_sfx(&"sfx_mission_start")
			_set_provost_status("Locomotive VII (Boilermaker Special) dispatched under Provost clearance.", COL_GOLD_MATTE)
		PROVOST_CMD_CRYO:
			if gs != null and gs.has_method(&"set_mission_flag"):
				gs.call(&"set_mission_flag", "provost_cryo_eruption_active", true)
			var wet: float = float(gs.get("rain_wetness")) if gs != null else 0.65
			if not is_finite(wet):
				wet = 0.65
			if gs != null and gs.has_method(&"set_weather"):
				# GameState.set_weather() syncs weather_state and emits EventBus.weather_state_changed once.
				gs.call(&"set_weather", SchemasScript.WEATHER_CRYO_FOG, wet)
			else:
				var bus: Node = _event_bus()
				if bus != null and bus.has_signal(&"weather_state_changed"):
					bus.emit_signal(&"weather_state_changed", SchemasScript.WEATHER_CRYO_FOG, wet)
			_play_ui_sfx(&"sfx_brightspace_chime")
			_set_provost_status("Remote -196°C Engineering Fountain Cryo-Eruption triggered!", COL_GOLD_MATTE)


func _spawn_friendly_gold_stalker_markers_in_live_world() -> void:
	var world_root: Node3D = _get_live_main_world_root()
	if world_root == null:
		return

	# Prune previous fallback markers cleanly so repeated invocations stay capped at <= 4 with zero leaks
	var existing_non_fallback: int = 0
	if is_inside_tree() and get_tree() != null:
		for node: Node in get_tree().get_nodes_in_group(&"friendly_gold_stalker"):
			if not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if node.has_meta(&"provost_fallback_marker") or node.name.begins_with("ProvostGoldStalker_"):
				var parent_node: Node = node.get_parent()
				if parent_node != null:
					parent_node.remove_child(node)
				node.queue_free()
			else:
				existing_non_fallback += 1

	var spawn_count: int = maxi(0, PROVOST_FALLBACK_STALKER_COUNT - existing_non_fallback)
	if spawn_count <= 0:
		return

	var base_pos: Vector3 = Vector3(0.0, 0.5, 25.0)
	var gs: Node = _game_state()
	if gs != null:
		var ppos: Variant = gs.get("player_position")
		if ppos is Vector3 and (ppos as Vector3).is_finite():
			base_pos = ppos as Vector3
	var tick_tag: int = Time.get_ticks_msec()
	for i: int in range(spawn_count):
		var escort := Node3D.new()
		escort.name = "ProvostGoldStalker_%d_%d" % [tick_tag, i]
		var lateral: float = (float(i) - float(spawn_count - 1) * 0.5) * 3.0
		escort.position = base_pos + Vector3(lateral, 0.0, 4.0)
		escort.set_meta(&"friendly", true)
		escort.set_meta(&"faction", &"provost_gold")
		escort.set_meta(&"provost_fallback_marker", true)
		escort.add_to_group(&"friendly_gold_stalker")
		world_root.add_child(escort)


func _try_spawn_vehicle_in_live_world(vehicle_id: StringName) -> void:
	var world_root: Node3D = _get_live_main_world_root()
	if world_root == null:
		return
	var scene_path: String = str(SchemasScript.VEHICLE_SCENE_PATHS.get(vehicle_id, ""))
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return
	var packed: Resource = load(scene_path)
	if packed is PackedScene:
		var inst: Node = (packed as PackedScene).instantiate()
		if inst is Node3D:
			var veh: Node3D = inst as Node3D
			var spawn_pos: Vector3 = SchemasScript.POS_KNOY_GARAGE_DOOR + Vector3(0.0, 0.8, 6.0)
			var gs: Node = _game_state()
			if gs != null and _active_tab == TAB_PROVOST:
				var ppos: Variant = gs.get("player_position")
				if ppos is Vector3 and (ppos as Vector3).is_finite():
					spawn_pos = (ppos as Vector3) + Vector3(0.0, 0.8, 7.0)
			veh.position = spawn_pos
			world_root.add_child(veh)


func _repair_vehicle_node(target: Node) -> bool:
	if target.has_method(&"repair_full"):
		target.call(&"repair_full")
		return true
	var max_hp_val: float = _read_numeric_prop_or_meta(target, ["max_hull_hp", "max_hp", "max_health"], 0.0)
	if max_hp_val <= 0.0:
		max_hp_val = 100.0
	var repaired: bool = false
	for prop_name: String in ["current_hp", "hull_hp", "current_hull_hp", "hp", "health"]:
		if _has_property(target, prop_name):
			target.set(prop_name, max_hp_val)
			repaired = true
	if target.has_method(&"set_hull_hp"):
		target.call(&"set_hull_hp", max_hp_val)
		repaired = true
	elif target.has_method(&"set_hp"):
		target.call(&"set_hp", max_hp_val)
		repaired = true
	if target.has_meta("hull_hp"):
		target.set_meta("hull_hp", max_hp_val)
		repaired = true
	return repaired


func _query_mission_catalog_log(log_id: StringName) -> Dictionary:
	if not _mission_catalog_checked:
		_mission_catalog_checked = true
		if ResourceLoader.exists(MISSION_CATALOG_SCRIPT_PATH):
			var cat_res: Resource = load(MISSION_CATALOG_SCRIPT_PATH)
			if cat_res is Script:
				_mission_catalog_cache = cat_res
	if _mission_catalog_cache == null:
		return {}
	if _mission_catalog_cache.has_method(&"get_audio_log"):
		var raw: Variant = _mission_catalog_cache.call(&"get_audio_log", log_id)
		if raw is Dictionary:
			return raw as Dictionary
	if _mission_catalog_cache.has_method(&"get_audio_logs"):
		var raw_all: Variant = _mission_catalog_cache.call(&"get_audio_logs")
		if raw_all is Dictionary:
			var d: Dictionary = raw_all as Dictionary
			if d.has(log_id) and d[log_id] is Dictionary:
				return d[log_id] as Dictionary
			if d.has(String(log_id)) and d[String(log_id)] is Dictionary:
				return d[String(log_id)] as Dictionary
	return {}


func _is_audio_log_collected(gs: Node, log_id: StringName) -> bool:
	if gs.has_method(&"has_audio_log"):
		return bool(gs.call(&"has_audio_log", log_id))
	var arr_var: Variant = gs.get("collected_audio_logs")
	if arr_var is Array:
		var arr: Array = arr_var as Array
		return arr.has(log_id) or arr.has(String(log_id))
	return false


func _vehicle_display_name(vehicle_id: StringName) -> String:
	var specs: Dictionary = SchemasScript.get_default_vehicle_specs()
	if specs.has(vehicle_id):
		var spec: SchemasScript.VehicleSpec = specs[vehicle_id] as SchemasScript.VehicleSpec
		if spec != null and not spec.display_name.is_empty():
			return spec.display_name
	return String(vehicle_id)


func _get_current_heat_stars() -> int:
	var cd: Node = _campus_director()
	if cd != null and cd.has_method(&"get_heat_stars"):
		return int(cd.call(&"get_heat_stars"))
	var gs: Node = _game_state()
	if gs != null:
		return int(gs.get("heat_stars"))
	return 0


func _get_current_heat_score() -> float:
	var cd: Node = _campus_director()
	if cd != null and cd.has_method(&"get_heat_score"):
		return float(cd.call(&"get_heat_score"))
	var gs: Node = _game_state()
	if gs != null:
		return float(gs.get("heat_score"))
	return 0.0


func _has_save_in_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= SAVE_SLOT_COUNT:
		return false
	var sm: Node = _save_manager()
	if sm != null:
		if sm.has_method(&"has_save_slot"):
			return bool(sm.call(&"has_save_slot", slot_index))
		if sm.has_method(&"has_save"):
			return bool(sm.call(&"has_save", slot_index))
		if sm.has_method(&"get_save_path"):
			var save_path: String = str(sm.call(&"get_save_path", slot_index))
			return not save_path.is_empty() and FileAccess.file_exists(save_path)
	return FileAccess.file_exists("user://save_slot_%d.json" % slot_index)


func _is_save_call_ok(res: Variant) -> bool:
	var t: int = typeof(res)
	if t == TYPE_BOOL:
		return bool(res)
	if t == TYPE_INT:
		return int(res) == OK
	return false


func _find_live_garage_bay() -> Node:
	return _find_node_by_script_suffix("KnoyGarageBay.gd")


func _get_scene_search_roots() -> Array[Node]:
	var roots: Array[Node] = []
	if not is_inside_tree() or get_tree() == null:
		return roots
	var tree_root: Window = get_tree().root
	var cur_scene: Node = get_tree().current_scene
	var ancestor: Node = self
	while ancestor.get_parent() != null and ancestor.get_parent() != tree_root:
		ancestor = ancestor.get_parent()
	if ancestor != self and ancestor != tree_root:
		roots.append(ancestor)
	if cur_scene != null and not roots.has(cur_scene):
		roots.append(cur_scene)
	return roots


func _extract_vehicle_id_from_node(node: Node) -> StringName:
	if node == null or not is_instance_valid(node):
		return &""
	for prop_name: String in ["vehicle_id", "vehicle_spec_id"]:
		if _has_property(node, prop_name):
			var raw: Variant = node.get(prop_name)
			if typeof(raw) == TYPE_STRING_NAME:
				var sn: StringName = raw as StringName
				if sn != &"":
					return sn
			elif typeof(raw) == TYPE_STRING:
				var s: String = (raw as String).strip_edges()
				if not s.is_empty():
					return StringName(s)
	for meta_key: StringName in [&"vehicle_id", &"vehicle_spec_id"]:
		if node.has_meta(meta_key):
			var mv: Variant = node.get_meta(meta_key)
			if typeof(mv) == TYPE_STRING_NAME and (mv as StringName) != &"":
				return mv as StringName
			if typeof(mv) == TYPE_STRING and not (mv as String).strip_edges().is_empty():
				return StringName((mv as String).strip_edges())
	return &""


func _estimate_vehicle_hull_ratio(node: Node) -> float:
	if node == null or not is_instance_valid(node):
		return 1.0
	if node.has_method(&"get_hull_ratio"):
		var raw_r: Variant = node.call(&"get_hull_ratio")
		if raw_r is float or raw_r is int:
			var r: float = float(raw_r)
			if is_finite(r):
				return clampf(r, 0.0, 1.0)
	var max_v: float = _read_numeric_prop_or_meta(node, ["max_hull_hp", "max_hp", "max_health"], 0.0)
	var cur_v: float = _read_numeric_prop_or_meta(node, ["current_hp", "hull_hp", "current_hull_hp", "hp", "health"], -1.0)
	if max_v > 0.0 and cur_v >= 0.0 and is_finite(max_v) and is_finite(cur_v):
		return clampf(cur_v / max_v, 0.0, 1.0)
	return 1.0


func _find_active_vehicle_in_tree() -> Node:
	var roots: Array[Node] = _get_scene_search_roots()
	if roots.is_empty():
		return null

	# Collect candidate repairable vehicles in deterministic forward BFS order
	var candidates: Array[Node] = []
	var seen_ids: Dictionary = {}
	for r: Node in roots:
		var queue: Array[Node] = [r]
		var q_idx: int = 0
		while q_idx < queue.size():
			var cur: Node = queue[q_idx]
			q_idx += 1
			if not is_instance_valid(cur) or cur.is_queued_for_deletion():
				continue
			var is_veh_cand: bool = (
				cur.has_method(&"repair_full")
				or cur is VehicleBody3D
				or cur.is_in_group(&"vehicles")
			)
			if is_veh_cand:
				var cid: int = cur.get_instance_id()
				if not seen_ids.has(cid):
					seen_ids[cid] = true
					candidates.append(cur)
			for ch: Node in cur.get_children():
				queue.append(ch)

	if candidates.is_empty():
		return null

	# Priority 1: Vehicle with an active driver
	for cand: Node in candidates:
		if cand.has_method(&"get_driver") and cand.call(&"get_driver") != null:
			return cand

	# Priority 2: Vehicle matching _active_garage_vehicle_id or GameState.active_vehicle_id
	var preferred_ids: Array[StringName] = []
	if _active_garage_vehicle_id != &"":
		preferred_ids.append(_active_garage_vehicle_id)
	var gs: Node = _game_state()
	if gs != null:
		var gs_vid_raw: Variant = gs.get("active_vehicle_id")
		var gs_vid: StringName = &""
		if typeof(gs_vid_raw) == TYPE_STRING_NAME:
			gs_vid = gs_vid_raw as StringName
		elif typeof(gs_vid_raw) == TYPE_STRING and not (gs_vid_raw as String).strip_edges().is_empty():
			gs_vid = StringName((gs_vid_raw as String).strip_edges())
		if gs_vid != &"" and not preferred_ids.has(gs_vid):
			preferred_ids.append(gs_vid)

	for pref_id: StringName in preferred_ids:
		var best_match: Node = null
		var best_match_ratio: float = 2.0
		for cand: Node in candidates:
			if _extract_vehicle_id_from_node(cand) == pref_id:
				var r: float = _estimate_vehicle_hull_ratio(cand)
				if best_match == null or r < best_match_ratio:
					best_match = cand
					best_match_ratio = r
		if best_match != null:
			return best_match

	# Priority 3: Most damaged vehicle (lowest hull ratio < 0.999)
	var most_damaged: Node = null
	var lowest_ratio: float = 0.999
	for cand: Node in candidates:
		var ratio: float = _estimate_vehicle_hull_ratio(cand)
		if ratio < lowest_ratio:
			lowest_ratio = ratio
			most_damaged = cand
	if most_damaged != null:
		return most_damaged

	# Priority 4: First valid repairable vehicle fallback
	return candidates[0]


func _find_node_by_script_suffix(suffix: String) -> Node:
	var roots: Array[Node] = _get_scene_search_roots()
	for root_node: Node in roots:
		var queue: Array[Node] = [root_node]
		var q_idx: int = 0
		while q_idx < queue.size():
			var cur: Node = queue[q_idx]
			q_idx += 1
			if not is_instance_valid(cur) or cur.is_queued_for_deletion():
				continue
			var scr: Variant = cur.get_script()
			if scr is Script and (scr as Script).resource_path.ends_with(suffix):
				return cur
			for ch: Node in cur.get_children():
				queue.append(ch)
	return null


func _get_live_main_world_root() -> Node3D:
	if not is_inside_tree() or get_tree() == null:
		return null
	var cur: Node = get_tree().current_scene
	if is_instance_valid(cur) and cur is Node3D:
		var sname: String = String(cur.name)
		var spath: String = cur.scene_file_path
		if (
			sname == "MainWorld"
			or sname == "PurdueOneToOneWorld"
			or sname == "CampaignWorld"
			or spath == MAIN_WORLD_SCENE_PATH
			or spath == OPEN_WORLD_SCENE_PATH
			or spath == CAMPAIGN_WORLD_SCENE_PATH
		):
			return cur as Node3D
	return null


func _is_sibling_graphics_menu_open() -> bool:
	var sib: Node = _find_sibling_graphics_menu()
	if sib != null and sib.has_method(&"is_open"):
		return bool(sib.call(&"is_open"))
	return false


func _is_higher_blocking_modal_open() -> bool:
	if not is_inside_tree() or get_tree() == null:
		return false
	for node: Node in get_tree().get_nodes_in_group(&"blocking_ui_modal"):
		if node == self or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if is_ancestor_of(node):
			continue
		if node is CanvasItem:
			var ci: CanvasItem = node as CanvasItem
			var is_vis: bool = ci.visible
			if not is_vis and node.has_method(&"is_open"):
				is_vis = bool(node.call(&"is_open"))
			if is_vis and ci.z_index > z_index:
				return true
	return false


func _find_other_visible_pause_owner() -> Node:
	if not is_inside_tree() or get_tree() == null:
		return null
	for node: Node in get_tree().get_nodes_in_group(&"blocking_ui_modal"):
		if node == self or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if is_ancestor_of(node):
			continue
		if not node.has_method(&"assume_pause_ownership"):
			continue
		if node is CanvasItem:
			if (node as CanvasItem).visible:
				return node
		elif node.has_method(&"is_open") and bool(node.call(&"is_open")):
			return node
	return null


func _release_or_transfer_pause_ownership() -> void:
	if not _paused_by_self:
		return
	_paused_by_self = false
	var next_owner: Node = _find_other_visible_pause_owner()
	if next_owner != null:
		next_owner.call(&"assume_pause_ownership")
	elif is_inside_tree() and get_tree() != null:
		get_tree().paused = false


func _has_other_visible_blocking_modal() -> bool:
	if _is_sibling_graphics_menu_open():
		return true
	if not is_inside_tree() or get_tree() == null:
		return false
	for node: Node in get_tree().get_nodes_in_group(&"blocking_ui_modal"):
		if node == self or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if is_ancestor_of(node):
			continue
		if node is CanvasItem:
			var ci: CanvasItem = node as CanvasItem
			if ci.visible:
				return true
		elif node.has_method(&"is_open") and bool(node.call(&"is_open")):
			return true
	return false


func _normalize_minigame_id(raw: StringName) -> StringName:
	var low: String = String(raw).strip_edges().to_lower()
	match low:
		"boilerkey_breach", "boilerkey_2fa", "boilerkey", "breach":
			return MINIGAME_ID_BREACH
		"circuit_overclock", "ece2k1_circuit", "circuit", "overclock":
			return MINIGAME_ID_CIRCUIT
		"target_gallery", "railgun_gallery", "railgun_target_gallery", "gallery":
			return MINIGAME_ID_GALLERY
		"boilermaker_trivia", "trivia", "radio_trivia":
			return MINIGAME_ID_TRIVIA
		_:
			return &""


func _minigame_title(minigame_id: StringName) -> String:
	for spec: Dictionary in MINIGAME_ACTIVITY_SPECS:
		if (spec["id"] as StringName) == minigame_id:
			return str(spec["title"])
	return String(minigame_id).replace("_", " ").to_upper()


func _normalize_medal_label(raw_medal: String) -> String:
	var up: String = raw_medal.strip_edges().to_upper()
	if up == "GOLD" or up == "SILVER" or up == "BRONZE":
		return up
	return "NONE"


func _medal_color(medal_up: String) -> Color:
	match medal_up:
		"GOLD":
			return COL_GOLD_MATTE
		"SILVER":
			return COL_SILVER
		"BRONZE":
			return COL_BRONZE
		_:
			return COL_TEXT_MUTED


func _read_minigame_record(gs: Node, minigame_id: StringName) -> Dictionary:
	var out: Dictionary = {
		"best_score": 0,
		"best_medal": "none",
		"plays": 0,
		"wins": 0,
		"best_streak": 0,
	}
	if gs == null:
		return out
	if gs.has_method(&"get_minigame_record"):
		var raw_rec: Variant = gs.call(&"get_minigame_record", minigame_id)
		if raw_rec is Dictionary:
			var d: Dictionary = raw_rec as Dictionary
			out["best_score"] = maxi(0, int(d.get("best_score", 0)))
			out["best_medal"] = str(d.get("best_medal", "none"))
			out["plays"] = maxi(0, int(d.get("plays", 0)))
			out["wins"] = maxi(0, int(d.get("wins", 0)))
			out["best_streak"] = maxi(0, int(d.get("best_streak", 0)))
			return out

	var sar_var: Variant = gs.get("side_activity_records")
	if sar_var is Dictionary:
		var sar: Dictionary = sar_var as Dictionary
		var key_str: String = "minigame_%s" % String(minigame_id)
		var entry_var: Variant = sar.get(key_str, null)
		if entry_var is Dictionary:
			var ed: Dictionary = entry_var as Dictionary
			out["best_score"] = maxi(0, int(ed.get("best_score", 0)))
			out["best_medal"] = str(ed.get("best_medal", "none"))
			out["plays"] = maxi(0, int(ed.get("plays", 0)))
			out["wins"] = maxi(0, int(ed.get("wins", 0)))
			out["best_streak"] = maxi(0, int(ed.get("best_streak", 0)))
	return out


func _read_stunt_jump_summary(gs: Node) -> Dictionary:
	var out: Dictionary = {
		"completed_ids": [],
		"best_distances": {},
		"longest_jump_m": 0.0,
	}
	if gs != null and gs.has_method(&"get_stunt_jump_summary"):
		var raw_sum: Variant = gs.call(&"get_stunt_jump_summary")
		if raw_sum is Dictionary:
			return (raw_sum as Dictionary).duplicate(true)

	if is_inside_tree() and get_tree() != null:
		var mgr: Node = get_tree().get_first_node_in_group(&"stunt_jump_manager")
		if mgr != null and is_instance_valid(mgr) and mgr.has_method(&"get_progress_summary"):
			var mgr_sum: Variant = mgr.call(&"get_progress_summary")
			if mgr_sum is Dictionary:
				return (mgr_sum as Dictionary).duplicate(true)

	if gs != null:
		var sar_var: Variant = gs.get("side_activity_records")
		if sar_var is Dictionary:
			var sj_var: Variant = (sar_var as Dictionary).get("stunt_jumps", null)
			if sj_var is Dictionary:
				return (sj_var as Dictionary).duplicate(true)
	return out


func _resolve_stunt_jump_definitions() -> Array[Dictionary]:
	var live_by_id: Dictionary = {}
	if is_inside_tree() and get_tree() != null:
		var mgr: Node = get_tree().get_first_node_in_group(&"stunt_jump_manager")
		if mgr != null and is_instance_valid(mgr) and mgr.has_method(&"get_jump_definitions"):
			var defs_var: Variant = mgr.call(&"get_jump_definitions")
			if defs_var is Array:
				for item: Variant in (defs_var as Array):
					if item is Dictionary:
						var d: Dictionary = item as Dictionary
						var jid: String = str(d.get("id", d.get("jump_id", ""))).strip_edges()
						if jid.is_empty():
							continue
						var pos_v: Variant = d.get("world_pos", d.get("pos", d.get("position", null)))
						var p3: Vector3 = pos_v as Vector3 if (pos_v is Vector3 and (pos_v as Vector3).is_finite()) else Vector3.ZERO
						live_by_id[jid] = {
							"id": jid,
							"name": str(d.get("display_name", d.get("name", jid))),
							"pos": p3,
						}
		for znode: Node in get_tree().get_nodes_in_group(&"stunt_jump_zone"):
			if znode == null or not is_instance_valid(znode):
				continue
			var zid: String = ""
			if znode.has_meta(&"jump_id"):
				zid = str(znode.get_meta(&"jump_id")).strip_edges()
			elif _has_property(znode, "jump_id"):
				zid = str(znode.get("jump_id")).strip_edges()
			if zid.is_empty():
				continue
			var zname: String = ""
			if znode.has_meta(&"display_name"):
				zname = str(znode.get_meta(&"display_name")).strip_edges()
			var zpos: Vector3 = Vector3.ZERO
			if znode.has_meta(&"world_pos") and znode.get_meta(&"world_pos") is Vector3:
				zpos = znode.get_meta(&"world_pos") as Vector3
			elif znode is Node3D:
				zpos = (znode as Node3D).global_position
			if zpos.is_finite():
				live_by_id[zid] = {
					"id": zid,
					"name": zname if not zname.is_empty() else zid,
					"pos": zpos,
				}

	var out: Array[Dictionary] = []
	for fb: Dictionary in STUNT_JUMP_FALLBACKS:
		var fbid: String = str(fb["id"])
		var merged_name: String = str(fb["name"])
		var merged_pos: Vector3 = fb["pos"] as Vector3
		if live_by_id.has(fbid):
			var live_d: Dictionary = live_by_id[fbid] as Dictionary
			var ln: String = str(live_d.get("name", "")).strip_edges()
			if not ln.is_empty() and ln != fbid:
				merged_name = ln
			var lp: Variant = live_d.get("pos", null)
			if lp is Vector3 and (lp as Vector3).is_finite() and (lp as Vector3).length_squared() > 0.01:
				merged_pos = lp as Vector3
		out.append({
			"id": fbid,
			"name": merged_name,
			"pos": merged_pos,
		})
	return out


func _read_custom_pin_state(gs: Node) -> Dictionary:
	if gs != null:
		var act_var: Variant = gs.get("custom_waypoint_active")
		if typeof(act_var) == TYPE_BOOL:
			var is_act: bool = bool(act_var)
			var pos_var: Variant = gs.get("custom_waypoint_pos")
			var lbl_var: Variant = gs.get("custom_waypoint_label")
			var p3: Vector3 = pos_var as Vector3 if (pos_var is Vector3 and (pos_var as Vector3).is_finite()) else Vector3.ZERO
			return {
				"active": is_act,
				"pos": p3,
				"label": str(lbl_var).strip_edges() if lbl_var != null else "",
			}

	var mm: Node = _find_minimap_node()
	if mm != null and mm.has_method(&"has_custom_waypoint"):
		var mm_act: bool = bool(mm.call(&"has_custom_waypoint"))
		var mm_pos: Vector3 = Vector3.ZERO
		if mm.has_method(&"get_custom_waypoint"):
			var raw_p: Variant = mm.call(&"get_custom_waypoint")
			if raw_p is Vector3 and (raw_p as Vector3).is_finite():
				mm_pos = raw_p as Vector3
		var mm_lbl: String = ""
		if mm.has_method(&"get_custom_waypoint_label"):
			mm_lbl = str(mm.call(&"get_custom_waypoint_label"))
		return {
			"active": mm_act,
			"pos": mm_pos,
			"label": mm_lbl,
		}

	return {
		"active": _local_pin_active,
		"pos": _local_pin_pos,
		"label": _local_pin_label,
	}


func _read_npc_interaction_count(gs: Node, npc_id: StringName) -> int:
	if gs == null:
		return 0
	if gs.has_method(&"get_npc_interaction_count"):
		return maxi(0, int(gs.call(&"get_npc_interaction_count", npc_id)))
	var sar_var: Variant = gs.get("side_activity_records")
	if sar_var is Dictionary:
		var npcs_var: Variant = (sar_var as Dictionary).get("npc_interactions", null)
		if npcs_var is Dictionary:
			var nd: Dictionary = npcs_var as Dictionary
			if nd.has(String(npc_id)):
				return maxi(0, int(nd[String(npc_id)]))
			if nd.has(npc_id):
				return maxi(0, int(nd[npc_id]))
	return 0


func _resolve_npc_hub_position(spec: Dictionary, player_pos: Vector3) -> Vector3:
	var fallback: Vector3 = spec.get("fallback_pos", Vector3.ZERO) as Vector3
	if not is_inside_tree() or get_tree() == null:
		return fallback
	var group_name: StringName = spec.get("group", &"story_ally_npc") as StringName
	var target_id: StringName = spec.get("id", &"") as StringName
	var player_ug: bool = player_pos.y < -6.0

	if group_name == &"professor_witt_npc":
		var best_witt: Vector3 = fallback
		var found_any: bool = false
		for wn: Node in get_tree().get_nodes_in_group(&"professor_witt_npc"):
			if not is_instance_valid(wn) or not (wn is Node3D):
				continue
			var wp_var: Variant = wn.get("world_position")
			var wpos: Vector3 = (wp_var as Vector3) if (wp_var is Vector3 and (wp_var as Vector3).is_finite()) else (wn as Node3D).global_position
			if not wpos.is_finite():
				continue
			var ug_var: Variant = wn.get("is_underground")
			var is_ug: bool = bool(ug_var) if typeof(ug_var) == TYPE_BOOL else (wpos.y < -5.0)
			if not found_any:
				best_witt = wpos
				found_any = true
			if is_ug == player_ug:
				return wpos
		return best_witt

	for an: Node in get_tree().get_nodes_in_group(&"story_ally_npc"):
		if not is_instance_valid(an) or not (an is Node3D):
			continue
		var aid_var: Variant = an.call(&"get_ally_id") if an.has_method(&"get_ally_id") else an.get("ally_id")
		var aid_sn: StringName = aid_var as StringName if aid_var is StringName else StringName(str(aid_var).strip_edges())
		if aid_sn != target_id:
			continue
		var apos: Vector3 = (an as Node3D).global_position
		if an.has_method(&"get_minimap_world_position"):
			var mp: Variant = an.call(&"get_minimap_world_position")
			if mp is Vector3 and (mp as Vector3).is_finite():
				apos = mp as Vector3
		if apos.is_finite():
			return apos
	return fallback


func _resolve_activity_hub_position(pin_id: String, fallback: Vector3) -> Vector3:
	if not is_inside_tree() or get_tree() == null:
		return fallback
	if pin_id == "target_gallery":
		var gal: Node = _find_live_target_gallery()
		if gal != null and is_instance_valid(gal):
			if gal.has_method(&"get_firing_deck_position"):
				var fp: Variant = gal.call(&"get_firing_deck_position")
				if fp is Vector3 and (fp as Vector3).is_finite():
					return fp as Vector3
			if gal is Node3D and (gal as Node3D).global_position.is_finite():
				return (gal as Node3D).global_position

	for mnode: Node in get_tree().get_nodes_in_group(&"activity_hub_marker"):
		if not is_instance_valid(mnode) or not (mnode is Node3D):
			continue
		var mid_meta: String = ""
		if mnode.has_meta(&"id"):
			mid_meta = str(mnode.get_meta(&"id")).strip_edges().to_lower()
		elif mnode.has_meta(&"activity_id"):
			mid_meta = str(mnode.get_meta(&"activity_id")).strip_edges().to_lower()
		elif _has_property(mnode, "hub_id"):
			mid_meta = str(mnode.get("hub_id")).strip_edges().to_lower()
		if mid_meta == pin_id or (pin_id == "circuit_workbench" and mid_meta.contains("circuit")) or (pin_id == "target_gallery" and (mid_meta.contains("gallery") or mid_meta.contains("range"))):
			var mpos: Vector3 = (mnode as Node3D).global_position
			if mpos.is_finite():
				return mpos
	return fallback


func _get_live_player_position() -> Vector3:
	var pnode: Node = _find_live_player_node()
	if is_instance_valid(pnode) and pnode is Node3D:
		var gp: Vector3 = (pnode as Node3D).global_position
		if gp.is_finite():
			return gp
	var gs: Node = _game_state()
	if gs != null:
		var gsp: Variant = gs.get("player_position")
		if gsp is Vector3 and (gsp as Vector3).is_finite():
			return gsp as Vector3
	return SchemasScript.POS_BHEE_SPAWN


func _find_live_target_gallery() -> Node:
	if not is_inside_tree() or get_tree() == null:
		return null
	var gal: Node = get_tree().get_first_node_in_group(&"target_gallery_minigame")
	if gal != null and is_instance_valid(gal):
		return gal
	return _find_node_by_script_suffix("TargetGalleryMinigame.gd")


func _find_live_player_node() -> Node:
	if not is_inside_tree() or get_tree() == null:
		return null
	var p: Node = get_tree().get_first_node_in_group(&"player")
	if p != null and is_instance_valid(p):
		return p
	return null


func _find_hud_controller() -> Node:
	if not is_inside_tree():
		return null
	var cur: Node = get_parent()
	while cur != null and is_instance_valid(cur):
		if cur.has_method(&"open_minigame"):
			return cur
		cur = cur.get_parent()
	return _find_node_by_script_suffix("HUDController.gd")


func _find_minimap_node() -> Node:
	var hud: Node = _find_hud_controller()
	if hud != null and hud.has_method(&"get_minimap"):
		var mm: Variant = hud.call(&"get_minimap")
		if is_instance_valid(mm) and mm is Node:
			return mm as Node
	return _find_node_by_script_suffix("MinimapSubViewport.gd")


func _get_or_create_standalone_minigame(minigame_id: StringName) -> Control:
	if _standalone_minigame_modals.has(minigame_id):
		var existing: Variant = _standalone_minigame_modals[minigame_id]
		if is_instance_valid(existing) and existing is Control:
			return existing as Control
		_standalone_minigame_modals.erase(minigame_id)

	var path: String = ""
	var node_name: String = ""
	match minigame_id:
		MINIGAME_ID_BREACH:
			path = BOILERKEY_MINIGAME_PATH
			node_name = "BoilerKeyBreachModal"
		MINIGAME_ID_CIRCUIT:
			path = CIRCUIT_MINIGAME_PATH
			node_name = "CircuitOverclockModal"
		MINIGAME_ID_TRIVIA:
			path = TRIVIA_MINIGAME_PATH
			node_name = "BoilermakerTriviaModal"
		_:
			return null

	if not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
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
	ctrl.visible = false
	ctrl.z_index = 30
	var host: Node = get_parent() if get_parent() != null else self
	host.add_child(ctrl)
	if ctrl.has_signal(&"minigame_closed") and not ctrl.is_connected(&"minigame_closed", _on_standalone_minigame_closed):
		ctrl.connect(&"minigame_closed", _on_standalone_minigame_closed)
	_standalone_minigame_modals[minigame_id] = ctrl
	return ctrl


func _on_activity_option_selected(minigame_id: StringName, option_value: int) -> void:
	_play_ui_sfx(&"sfx_ui_click")
	_activities_minigame_selections[minigame_id] = option_value
	refresh_activities()


func _on_activity_play_pressed(minigame_id: StringName) -> void:
	launch_minigame(minigame_id)


func _on_activity_minigame_pin_pressed(pin_id: String, pin_label: String, fallback_pos: Vector3) -> void:
	var target_pos: Vector3 = _resolve_activity_hub_position(pin_id, fallback_pos)
	pin_activity_waypoint(target_pos, pin_label)


func _on_standalone_minigame_closed(_minigame_id: StringName = &"") -> void:
	if visible:
		_refresh_header_stats()
		refresh_activities()


func _on_minigame_completed(_minigame_id: Variant, _score: int, _medal: String, _reward_grit: int) -> void:
	if visible:
		_refresh_header_stats()
		refresh_activities()


func _on_stunt_jump_completed(_jump_id: Variant, _distance_m: float, _reward_grit: int, _total_completed: int) -> void:
	if visible:
		_refresh_header_stats()
		refresh_activities()


func _on_custom_waypoint_changed(active: bool, world_pos: Vector3, label: String) -> void:
	_local_pin_active = active and world_pos.is_finite()
	_local_pin_pos = world_pos if _local_pin_active else Vector3.ZERO
	_local_pin_label = label.strip_edges() if _local_pin_active else ""
	if visible and _active_tab == TAB_ACTIVITIES:
		refresh_activities()


func _on_npc_interaction_started(_npc_id: Variant, _display_name: String) -> void:
	if visible and _active_tab == TAB_ACTIVITIES:
		refresh_activities()


func _set_activities_status(msg: String, color: Color) -> void:
	if _activities_status_label != null:
		_activities_status_label.text = msg
		_activities_status_label.add_theme_color_override("font_color", color)


func _close_sibling_graphics_menu_if_open() -> bool:
	var sib: Node = _find_sibling_graphics_menu()
	if sib != null and sib.has_method(&"is_open") and bool(sib.call(&"is_open")):
		if sib.has_method(&"close_menu"):
			sib.call(&"close_menu")
			return true
	return false


func _find_sibling_graphics_menu() -> Node:
	if not is_inside_tree():
		return null
	var p: Node = get_parent()
	if p == null:
		return null
	for ch: Node in p.get_children():
		if ch == self:
			continue
		if ch.name == "GraphicsMenu":
			return ch
	return null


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


func _get_method_arg_count(obj: Object, method_name: StringName) -> int:
	if obj == null:
		return 0
	for m: Dictionary in obj.get_method_list():
		if StringName(str(m.get("name", ""))) == method_name:
			var args: Variant = m.get("args", [])
			if args is Array:
				return (args as Array).size()
	return 0


func _has_property(obj: Object, prop_name: String) -> bool:
	for p: Dictionary in obj.get_property_list():
		if str(p.get("name", "")) == prop_name:
			return true
	return false


func _read_numeric_prop_or_meta(obj: Object, names: Array[String], fallback: float) -> float:
	for n: String in names:
		if _has_property(obj, n):
			var v: Variant = obj.get(n)
			if v is float or v is int:
				return float(v)
		if obj.has_meta(n):
			var mv: Variant = obj.get_meta(n)
			if mv is float or mv is int:
				return float(mv)
	return fallback


func _sync_standalone_rect() -> void:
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
		var w: float = clampf(vp_rect.size.x * 0.74, 880.0, 1280.0)
		var h: float = clampf(vp_rect.size.y * 0.78, 600.0, 860.0)
		if vp_rect.size.x < 920.0:
			w = maxf(320.0, vp_rect.size.x - 32.0)
		if vp_rect.size.y < 640.0:
			h = maxf(240.0, vp_rect.size.y - 32.0)
		_main_card.custom_minimum_size = Vector2(w, h)


# ==============================================================================
# Signal Callbacks & Editorial Minimalism UI Styling Helpers
# ==============================================================================

func _on_archive_log_selected(log_id: StringName) -> void:
	_play_ui_sfx(&"sfx_ui_click")
	_selected_log_id = log_id
	refresh_archive()


func _on_play_archive_cue_pressed() -> void:
	if _selected_log_id == &"":
		return
	_play_ui_sfx(&"sfx_audio_log")


func _on_quit_pressed() -> void:
	_play_ui_sfx(&"sfx_ui_click")
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = false
		_paused_by_self = false
		get_tree().quit(0)


func _on_garage_opened(vehicle_id: StringName) -> void:
	open_garage(vehicle_id)


func _on_audio_log_collected(_log_id: StringName, _title: String, _total_found: int) -> void:
	if visible:
		_refresh_header_stats()
		refresh_archive()


func _on_grit_tokens_changed(_total_tokens: int, _delta: int) -> void:
	if visible:
		_refresh_header_stats()
		_refresh_garage_tab()


func _on_heat_level_changed(_stars: int, _heat_score: float) -> void:
	if visible:
		_refresh_header_stats()
		_refresh_garage_tab()


func _on_ending_triggered(_ending_id: StringName) -> void:
	if visible:
		_refresh_all_views()


func _set_pause_status(msg: String, color: Color) -> void:
	if _pause_status_label != null:
		_pause_status_label.text = msg
		_pause_status_label.add_theme_color_override("font_color", color)


func _set_garage_status(msg: String, color: Color) -> void:
	if _garage_status_label != null:
		_garage_status_label.text = msg
		_garage_status_label.add_theme_color_override("font_color", color)


func _set_provost_status(msg: String, color: Color) -> void:
	if _provost_status_label != null:
		_provost_status_label.text = msg
		_provost_status_label.add_theme_color_override("font_color", color)


func _make_action_button(
	parent: Control,
	node_name: String,
	label_text: String,
	hover_accent: Color,
	is_primary: bool = false
) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = label_text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0.0, 38.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_typographic_action_button(btn, hover_accent, is_primary)
	parent.add_child(btn)
	return btn


func _make_hairline_divider(
	node_name: String,
	col: Color = COL_HAIRLINE,
	thickness: float = 1.0,
	vertical: bool = false
) -> ColorRect:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_hairline_divider"):
		var res: Variant = tf.call(&"make_hairline_divider", node_name, col, thickness, vertical)
		if res is ColorRect:
			return res as ColorRect
	var rect := ColorRect.new()
	rect.name = node_name if not node_name.is_empty() else "HairlineDivider"
	rect.color = col
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var safe_t: float = clampf(thickness, 1.0, 4.0) if is_finite(thickness) else 1.0
	if vertical:
		rect.custom_minimum_size = Vector2(safe_t, 0.0)
		rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		rect.custom_minimum_size = Vector2(0.0, safe_t)
		rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return rect


func _make_editorial_panel(
	bg: Color = COL_MATTE_ELEVATED,
	border: Color = COL_HAIRLINE,
	left_accent: Color = Color(0.0, 0.0, 0.0, 0.0),
	left_w: int = 0,
	radius_px: int = 2,
	pad_h: float = 12.0,
	pad_v: float = 10.0
) -> StyleBoxFlat:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_editorial_panel_stylebox"):
		var res: Variant = tf.call(&"make_editorial_panel_stylebox", bg, border, left_accent, left_w, radius_px, pad_h, pad_v)
		if res is StyleBoxFlat:
			return res as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	var safe_r: int = clampi(radius_px, 0, 8)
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
	else:
		sb.border_color = Color(0.0, 0.0, 0.0, 0.0)
		sb.border_width_left = 0
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	sb.corner_detail = 4
	sb.set_corner_radius_all(safe_r)
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _make_bottom_rule_stylebox(
	bg: Color,
	bottom_col: Color,
	bottom_w: int,
	pad_h: float = 14.0,
	pad_v: float = 8.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = bottom_col
	sb.border_width_left = 0
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = maxi(bottom_w, 0)
	sb.corner_detail = 4
	sb.set_corner_radius_all(0)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _get_theme_factory() -> GDScript:
	if _tf == null and ResourceLoader.exists(UI_THEME_FACTORY_PATH):
		_tf = ResourceLoader.load(UI_THEME_FACTORY_PATH) as GDScript
	return _tf


func _get_font_role(role: StringName) -> Font:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"get_font"):
		var res: Variant = tf.call(&"get_font", role)
		if res is Font:
			return res as Font
	return null


func _apply_glass_panel(panel: Control, accent: Color, opts: Dictionary = {}) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"apply_glass_panel"):
		tf.call(&"apply_glass_panel", panel, accent, opts)
		return
	var pad_h: float = float(opts.get("pad_h", 24.0))
	var pad_v: float = float(opts.get("pad_v", 20.0))
	var pad_l: float = float(opts.get("pad_left", pad_h))
	var pad_r: float = float(opts.get("pad_right", pad_h))
	var pad_t: float = float(opts.get("pad_top", pad_v))
	var pad_b: float = float(opts.get("pad_bottom", pad_v))
	var border_col: Color = opts.get("border_color", COL_HAIRLINE) as Color if opts.get("border_color", null) is Color else COL_HAIRLINE
	var bg_col: Color = opts.get("bg_bot", COL_MATTE_BG_BOT) as Color if opts.get("bg_bot", null) is Color else COL_MATTE_BG_BOT
	var radius_px: int = int(opts.get("corner_radius", 2.0))
	var sb: StyleBoxFlat = _make_editorial_panel(bg_col, border_col, Color(0.0, 0.0, 0.0, 0.0), 0, radius_px, pad_l, pad_t)
	sb.content_margin_right = pad_r
	sb.content_margin_bottom = pad_b
	panel.add_theme_stylebox_override(&"panel", sb)


func _style_label(lbl: Control, role: StringName, font_px: int, color: Color, shadow: bool = false) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_label"):
		tf.call(&"style_label", lbl, role, font_px, color, shadow)
		return
	lbl.add_theme_font_size_override(&"font_size", font_px)
	lbl.add_theme_color_override(&"font_color", color)
	if shadow:
		lbl.add_theme_color_override(&"font_shadow_color", Color(0.020, 0.024, 0.032, 0.76))
		lbl.add_theme_constant_override(&"shadow_offset_x", 0)
		lbl.add_theme_constant_override(&"shadow_offset_y", 1)
		lbl.add_theme_constant_override(&"shadow_outline_size", 2)


func _style_button(btn: Button, is_active: bool, accent: Color, is_disabled_style: bool, font_px: int = 13) -> void:
	if btn == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_button"):
		tf.call(&"style_button", btn, accent, is_active, is_disabled_style, font_px)
		return
	var bg: Color = COL_DISABLED_BG if is_disabled_style else (COL_GOLD_SUBTLE if is_active else COL_MATTE_ELEVATED)
	var sb_n: StyleBoxFlat = _make_editorial_panel(
		bg,
		COL_HAIRLINE,
		accent if (is_active and not is_disabled_style) else Color(0.0, 0.0, 0.0, 0.0),
		2 if (is_active and not is_disabled_style) else 0,
		2,
		14.0,
		8.0
	)
	btn.add_theme_stylebox_override(&"normal", sb_n)
	btn.add_theme_stylebox_override(&"hover", _make_editorial_panel(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, accent if is_active else Color(0.0, 0.0, 0.0, 0.0), 2 if is_active else 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"pressed", _make_editorial_panel(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, accent, 2, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"focus", _make_editorial_panel(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, accent, 2, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"disabled", _make_editorial_panel(COL_DISABLED_BG, Color(1.0, 1.0, 1.0, 0.06), Color(0.0, 0.0, 0.0, 0.0), 0, 2, 14.0, 8.0))
	btn.add_theme_font_size_override(&"font_size", font_px)
	btn.add_theme_color_override(&"font_color", Color(COL_TEXT_MUTED.r, COL_TEXT_MUTED.g, COL_TEXT_MUTED.b, 0.58) if is_disabled_style else COL_TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_hover_color", Color(1.0, 0.992, 0.976, 1.0))
	btn.add_theme_color_override(&"font_pressed_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override(&"font_focus_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_disabled_color", Color(COL_TEXT_MUTED.r, COL_TEXT_MUTED.g, COL_TEXT_MUTED.b, 0.55))


func _style_tab_button(btn: Button, is_active: bool, is_locked: bool = false) -> void:
	if btn == null:
		return
	var font_res: Font = _get_font_role(&"display_semibold")
	if font_res != null:
		btn.add_theme_font_override(&"font", font_res)
	btn.add_theme_font_size_override(&"font_size", 13)

	var transparent := Color(0.0, 0.0, 0.0, 0.0)
	var normal_bg: Color = Color(1.0, 1.0, 1.0, 0.03) if is_active else transparent
	var hover_bg := Color(1.0, 1.0, 1.0, 0.06)
	btn.add_theme_stylebox_override(&"normal", _make_bottom_rule_stylebox(normal_bg, COL_GOLD_MATTE if is_active else transparent, 2 if is_active else 0, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"hover", _make_bottom_rule_stylebox(hover_bg, COL_GOLD_MATTE if is_active else COL_HAIRLINE_STRONG, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"pressed", _make_bottom_rule_stylebox(hover_bg, COL_GOLD_MATTE, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"focus", _make_bottom_rule_stylebox(normal_bg, COL_GOLD_MATTE, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"disabled", _make_bottom_rule_stylebox(transparent, transparent, 0, 14.0, 8.0))

	var inactive_col: Color = Color(COL_TEXT_MUTED.r, COL_TEXT_MUTED.g, COL_TEXT_MUTED.b, 0.58) if is_locked else COL_TEXT_MUTED
	btn.add_theme_color_override(&"font_color", COL_TEXT_PRIMARY if is_active else inactive_col)
	btn.add_theme_color_override(&"font_hover_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_pressed_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_focus_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_disabled_color", inactive_col)


func _style_frameless_button(btn: Button, font_px: int = 12) -> void:
	if btn == null:
		return
	var font_res: Font = _get_font_role(&"mono_regular")
	if font_res != null:
		btn.add_theme_font_override(&"font", font_res)
	btn.add_theme_font_size_override(&"font_size", font_px)

	var transparent := Color(0.0, 0.0, 0.0, 0.0)
	var hover_bg := Color(1.0, 1.0, 1.0, 0.06)
	btn.add_theme_stylebox_override(&"normal", _make_bottom_rule_stylebox(transparent, transparent, 0, 10.0, 8.0))
	btn.add_theme_stylebox_override(&"hover", _make_bottom_rule_stylebox(hover_bg, COL_HAIRLINE_STRONG, 1, 10.0, 8.0))
	btn.add_theme_stylebox_override(&"pressed", _make_bottom_rule_stylebox(hover_bg, COL_GOLD_MATTE, 1, 10.0, 8.0))
	btn.add_theme_stylebox_override(&"focus", _make_bottom_rule_stylebox(hover_bg, COL_GOLD_MATTE, 1, 10.0, 8.0))
	btn.add_theme_stylebox_override(&"disabled", _make_bottom_rule_stylebox(transparent, transparent, 0, 10.0, 8.0))

	btn.add_theme_color_override(&"font_color", COL_TEXT_MUTED)
	btn.add_theme_color_override(&"font_hover_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_pressed_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_focus_color", COL_TEXT_PRIMARY)


func _style_typographic_action_button(btn: Button, hover_accent: Color, is_primary: bool = false) -> void:
	if btn == null:
		return
	var font_res: Font = _get_font_role(&"body_medium")
	if font_res != null:
		btn.add_theme_font_override(&"font", font_res)
	btn.add_theme_font_size_override(&"font_size", 14)

	var is_danger: bool = (hover_accent == COL_CRIMSON)
	var transparent := Color(0.0, 0.0, 0.0, 0.0)
	var base_left: Color = COL_GOLD_MATTE if is_primary else Color(1.0, 1.0, 1.0, 0.10)
	var hover_bg: Color = Color(COL_CRIMSON.r, COL_CRIMSON.g, COL_CRIMSON.b, 0.14) if is_danger else Color(1.0, 1.0, 1.0, 0.06)
	var pressed_bg: Color = Color(COL_CRIMSON.r, COL_CRIMSON.g, COL_CRIMSON.b, 0.22) if is_danger else Color(1.0, 1.0, 1.0, 0.10)

	btn.add_theme_stylebox_override(&"normal", _make_editorial_panel(transparent, transparent, base_left, 2, 1, 14.0, 9.0))
	btn.add_theme_stylebox_override(&"hover", _make_editorial_panel(hover_bg, transparent, hover_accent, 2, 1, 14.0, 9.0))
	btn.add_theme_stylebox_override(&"pressed", _make_editorial_panel(pressed_bg, transparent, hover_accent, 2, 1, 14.0, 9.0))
	btn.add_theme_stylebox_override(&"focus", _make_editorial_panel(hover_bg, transparent, hover_accent, 2, 1, 14.0, 9.0))
	btn.add_theme_stylebox_override(&"disabled", _make_editorial_panel(transparent, transparent, Color(1.0, 1.0, 1.0, 0.05), 2, 1, 14.0, 9.0))

	btn.add_theme_color_override(&"font_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_hover_color", Color(0.96, 0.62, 0.62, 1.0) if is_danger else Color(1.0, 0.992, 0.976, 1.0))
	btn.add_theme_color_override(&"font_pressed_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override(&"font_focus_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_disabled_color", Color(COL_TEXT_MUTED.r, COL_TEXT_MUTED.g, COL_TEXT_MUTED.b, 0.55))


func _style_outlined_button(btn: Button, border_accent: Color, font_px: int = 13) -> void:
	if btn == null:
		return
	var font_res: Font = _get_font_role(&"body_medium")
	if font_res != null:
		btn.add_theme_font_override(&"font", font_res)
	btn.add_theme_font_size_override(&"font_size", font_px)

	var base_bg := Color(border_accent.r * 0.16, border_accent.g * 0.16, border_accent.b * 0.16, 0.82)
	var hover_bg := Color(border_accent.r * 0.24, border_accent.g * 0.24, border_accent.b * 0.24, 0.92)
	var border_col := Color(border_accent.r, border_accent.g, border_accent.b, 0.85)
	var transparent := Color(0.0, 0.0, 0.0, 0.0)

	btn.add_theme_stylebox_override(&"normal", _make_editorial_panel(base_bg, border_col, transparent, 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"hover", _make_editorial_panel(hover_bg, border_accent, transparent, 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"pressed", _make_editorial_panel(hover_bg, border_accent, transparent, 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"focus", _make_editorial_panel(hover_bg, border_accent, transparent, 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"disabled", _make_editorial_panel(COL_DISABLED_BG, Color(1.0, 1.0, 1.0, 0.06), transparent, 0, 2, 14.0, 8.0))

	btn.add_theme_color_override(&"font_color", COL_TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_hover_color", Color(1.0, 0.992, 0.976, 1.0))
	btn.add_theme_color_override(&"font_pressed_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override(&"font_focus_color", COL_TEXT_PRIMARY)


func _style_sage_badge_button(btn: Button, font_px: int = 12) -> void:
	if btn == null:
		return
	var font_res: Font = _get_font_role(&"mono_regular")
	if font_res != null:
		btn.add_theme_font_override(&"font", font_res)
	btn.add_theme_font_size_override(&"font_size", font_px)

	var sage_bg := Color(COL_SAGE_OK.r, COL_SAGE_OK.g, COL_SAGE_OK.b, 0.12)
	var sage_border := Color(COL_SAGE_OK.r, COL_SAGE_OK.g, COL_SAGE_OK.b, 0.42)
	var sb: StyleBoxFlat = _make_editorial_panel(sage_bg, sage_border, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 12.0, 8.0)
	btn.add_theme_stylebox_override(&"normal", sb)
	btn.add_theme_stylebox_override(&"disabled", sb)
	btn.add_theme_color_override(&"font_color", COL_SAGE_OK)
	btn.add_theme_color_override(&"font_disabled_color", COL_SAGE_OK)


func _format_int_commas(value: int) -> String:
	var neg: bool = value < 0
	var digits: String = str(absi(value))
	var n: int = digits.length()
	if n <= 3:
		return ("-%s" % digits) if neg else digits
	var out: String = ""
	for i: int in range(n):
		if i > 0 and (n - i) % 3 == 0:
			out += ","
		out += digits[i]
	return ("-%s" % out) if neg else out


func _connect_signals() -> void:
	if is_instance_valid(_resume_btn) and not _resume_btn.pressed.is_connected(close_menu):
		_resume_btn.pressed.connect(close_menu)
	if is_instance_valid(_restart_checkpoint_btn) and not _restart_checkpoint_btn.pressed.is_connected(_on_restart_checkpoint_pressed):
		_restart_checkpoint_btn.pressed.connect(_on_restart_checkpoint_pressed)
	if is_instance_valid(_pause_chapter_select_btn) and not _pause_chapter_select_btn.pressed.is_connected(_on_pause_chapter_select_pressed):
		_pause_chapter_select_btn.pressed.connect(_on_pause_chapter_select_pressed)
	if is_instance_valid(_pause_activities_btn) and not _pause_activities_btn.pressed.is_connected(open_activities):
		_pause_activities_btn.pressed.connect(open_activities)
	if is_instance_valid(_pause_graphics_btn) and not _pause_graphics_btn.pressed.is_connected(_on_pause_graphics_pressed):
		_pause_graphics_btn.pressed.connect(_on_pause_graphics_pressed)
	if is_instance_valid(_return_to_title_btn) and not _return_to_title_btn.pressed.is_connected(_on_quit_title_pressed):
		_return_to_title_btn.pressed.connect(_on_quit_title_pressed)
	if is_instance_valid(_quit_desktop_btn) and not _quit_desktop_btn.pressed.is_connected(_on_quit_pressed):
		_quit_desktop_btn.pressed.connect(_on_quit_pressed)
	_connect_embedded_chapter_drawer_signals()


func _disconnect_signals() -> void:
	if is_instance_valid(_resume_btn) and _resume_btn.pressed.is_connected(close_menu):
		_resume_btn.pressed.disconnect(close_menu)
	if is_instance_valid(_restart_checkpoint_btn) and _restart_checkpoint_btn.pressed.is_connected(_on_restart_checkpoint_pressed):
		_restart_checkpoint_btn.pressed.disconnect(_on_restart_checkpoint_pressed)
	if is_instance_valid(_pause_chapter_select_btn) and _pause_chapter_select_btn.pressed.is_connected(_on_pause_chapter_select_pressed):
		_pause_chapter_select_btn.pressed.disconnect(_on_pause_chapter_select_pressed)
	if is_instance_valid(_pause_activities_btn) and _pause_activities_btn.pressed.is_connected(open_activities):
		_pause_activities_btn.pressed.disconnect(open_activities)
	if is_instance_valid(_pause_graphics_btn) and _pause_graphics_btn.pressed.is_connected(_on_pause_graphics_pressed):
		_pause_graphics_btn.pressed.disconnect(_on_pause_graphics_pressed)
	if is_instance_valid(_return_to_title_btn) and _return_to_title_btn.pressed.is_connected(_on_quit_title_pressed):
		_return_to_title_btn.pressed.disconnect(_on_quit_title_pressed)
	if is_instance_valid(_quit_desktop_btn) and _quit_desktop_btn.pressed.is_connected(_on_quit_pressed):
		_quit_desktop_btn.pressed.disconnect(_on_quit_pressed)
	_disconnect_embedded_chapter_drawer_signals()


func _connect_embedded_chapter_drawer_signals() -> void:
	if not is_instance_valid(_embedded_chapter_drawer):
		return
	if (
		_embedded_chapter_drawer.has_signal(&"chapter_selected")
		and not _embedded_chapter_drawer.is_connected(&"chapter_selected", _on_pause_chapter_selected)
	):
		_embedded_chapter_drawer.connect(&"chapter_selected", _on_pause_chapter_selected)
	if (
		_embedded_chapter_drawer.has_signal(&"close_requested")
		and not _embedded_chapter_drawer.is_connected(&"close_requested", _on_embedded_chapter_close_requested)
	):
		_embedded_chapter_drawer.connect(&"close_requested", _on_embedded_chapter_close_requested)


func _disconnect_embedded_chapter_drawer_signals() -> void:
	if not is_instance_valid(_embedded_chapter_drawer):
		return
	if (
		_embedded_chapter_drawer.has_signal(&"chapter_selected")
		and _embedded_chapter_drawer.is_connected(&"chapter_selected", _on_pause_chapter_selected)
	):
		_embedded_chapter_drawer.disconnect(&"chapter_selected", _on_pause_chapter_selected)
	if (
		_embedded_chapter_drawer.has_signal(&"close_requested")
		and _embedded_chapter_drawer.is_connected(&"close_requested", _on_embedded_chapter_close_requested)
	):
		_embedded_chapter_drawer.disconnect(&"close_requested", _on_embedded_chapter_close_requested)


func _connect_event_bus() -> void:
	var bus: Node = _event_bus()
	if bus == null:
		return
	if bus.has_signal(&"garage_opened") and not bus.is_connected(&"garage_opened", _on_garage_opened):
		bus.connect(&"garage_opened", _on_garage_opened)
	if bus.has_signal(&"audio_log_collected") and not bus.is_connected(&"audio_log_collected", _on_audio_log_collected):
		bus.connect(&"audio_log_collected", _on_audio_log_collected)
	if bus.has_signal(&"grit_tokens_changed") and not bus.is_connected(&"grit_tokens_changed", _on_grit_tokens_changed):
		bus.connect(&"grit_tokens_changed", _on_grit_tokens_changed)
	if bus.has_signal(&"heat_level_changed") and not bus.is_connected(&"heat_level_changed", _on_heat_level_changed):
		bus.connect(&"heat_level_changed", _on_heat_level_changed)
	if bus.has_signal(&"ending_triggered") and not bus.is_connected(&"ending_triggered", _on_ending_triggered):
		bus.connect(&"ending_triggered", _on_ending_triggered)
	if bus.has_signal(&"minigame_completed") and not bus.is_connected(&"minigame_completed", _on_minigame_completed):
		bus.connect(&"minigame_completed", _on_minigame_completed)
	if bus.has_signal(&"stunt_jump_completed") and not bus.is_connected(&"stunt_jump_completed", _on_stunt_jump_completed):
		bus.connect(&"stunt_jump_completed", _on_stunt_jump_completed)
	if bus.has_signal(&"custom_waypoint_changed") and not bus.is_connected(&"custom_waypoint_changed", _on_custom_waypoint_changed):
		bus.connect(&"custom_waypoint_changed", _on_custom_waypoint_changed)
	if bus.has_signal(&"npc_interaction_started") and not bus.is_connected(&"npc_interaction_started", _on_npc_interaction_started):
		bus.connect(&"npc_interaction_started", _on_npc_interaction_started)


func _disconnect_event_bus() -> void:
	var bus: Node = _event_bus()
	if bus == null:
		return
	if bus.has_signal(&"garage_opened") and bus.is_connected(&"garage_opened", _on_garage_opened):
		bus.disconnect(&"garage_opened", _on_garage_opened)
	if bus.has_signal(&"audio_log_collected") and bus.is_connected(&"audio_log_collected", _on_audio_log_collected):
		bus.disconnect(&"audio_log_collected", _on_audio_log_collected)
	if bus.has_signal(&"grit_tokens_changed") and bus.is_connected(&"grit_tokens_changed", _on_grit_tokens_changed):
		bus.disconnect(&"grit_tokens_changed", _on_grit_tokens_changed)
	if bus.has_signal(&"heat_level_changed") and bus.is_connected(&"heat_level_changed", _on_heat_level_changed):
		bus.disconnect(&"heat_level_changed", _on_heat_level_changed)
	if bus.has_signal(&"ending_triggered") and bus.is_connected(&"ending_triggered", _on_ending_triggered):
		bus.disconnect(&"ending_triggered", _on_ending_triggered)
	if bus.has_signal(&"minigame_completed") and bus.is_connected(&"minigame_completed", _on_minigame_completed):
		bus.disconnect(&"minigame_completed", _on_minigame_completed)
	if bus.has_signal(&"stunt_jump_completed") and bus.is_connected(&"stunt_jump_completed", _on_stunt_jump_completed):
		bus.disconnect(&"stunt_jump_completed", _on_stunt_jump_completed)
	if bus.has_signal(&"custom_waypoint_changed") and bus.is_connected(&"custom_waypoint_changed", _on_custom_waypoint_changed):
		bus.disconnect(&"custom_waypoint_changed", _on_custom_waypoint_changed)
	if bus.has_signal(&"npc_interaction_started") and bus.is_connected(&"npc_interaction_started", _on_npc_interaction_started):
		bus.disconnect(&"npc_interaction_started", _on_npc_interaction_started)


func _ensure_input_actions() -> void:
	if ResourceLoader.exists(INPUT_BOOTSTRAP_PATH):
		var scr: Resource = load(INPUT_BOOTSTRAP_PATH)
		if scr != null and scr.has_method(&"ensure_actions"):
			scr.call(&"ensure_actions")


func _is_headless() -> bool:
	return DisplayServer.get_name().to_lower() == "headless" or RenderingServer.get_rendering_device() == null


func _play_ui_sfx(patch_id: StringName) -> void:
	if not is_inside_tree():
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, -6.0, 1.0)


func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _graphics_preset_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GraphicsPresetManager")


func _mission_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/MissionManager")


func _save_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/SaveManager")


func _campus_director() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/CampusDirector")


func _notify_hud_refresh_from_gamestate() -> void:
	if not is_inside_tree():
		return
	var cur: Node = get_parent()
	while cur != null and is_instance_valid(cur):
		if cur.has_method(&"refresh_from_gamestate"):
			cur.call(&"refresh_from_gamestate")
			return
		cur = cur.get_parent()
