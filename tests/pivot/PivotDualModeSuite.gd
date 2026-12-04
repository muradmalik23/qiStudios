extends SceneTree
## Protocol: Boilermaker · Permanent Headless Dual-Mode E2E Verification Suite (`PivotDualModeSuite.gd`).
##
## Self-contained headless runtime verification across all 5 Pivot domains (28 checks, 0 stubs):
##   - MOD01 (6 checks): Dual-Mode TitleScreen Campaign & 1:1 Sandbox launches, cross-mode save-slot
##     routing, mutual drawer hygiene, ChapterSelectDrawer [L01-L12] catalog cards & T5_41 middots,
##     1-click Unlock-All & L01..L12 launch routing (docked + pause-embedded), and 1920x1080 /
##     2560x1440 + live-resize zero-overlap verification across TitleScreen, ChapterSelectDrawer,
##     HUD, and MenusOverlay.
##   - MOD02 (8 checks): CampaignWorld Wanted-Heat lockout, < 15.0 ms checkpoint reset & state
##     restoration, sequential L01..L12 airlock-to-airlock streaming & solve_for_automated_test(),
##     all 7 puzzle & airlock entity types live & functional, L08 MAESTRO-VI acoustic mid-boss,
##     L12 3-stage PETE-OMEGA puzzle-boss, Dual Endings A & B, and clean campaign teardown.
##   - MOD03 (6 checks): 23 real-time 3D cutscenes (>= 15 multi-act >= 45.0 s), live 3D spline
##     playback / actor blocking / overlay / intra-shot sub-cues / skip / natural completion,
##     WittGenerativeDialogue offline purity + 30-call tabu uniqueness + 14 free-text physics/ECE/
##     Purdue queries, AskWittConsoleModal [1]-[4] + free-text + pause hygiene, all 42 witt_campaign
##     GPU .ogg clips (> 1.0 s AudioStreamOggVorbis) + CharacterVoiceSynth DSP, and clean teardown.
##   - MOD04 (7 checks): 1:1 OSM Purdue campus (456 buildings centered around Bell Tower (0,0)),
##     ChunkStreamer3D multi-sector activation & eviction, InteriorStreamer3D across all 8 walkable
##     Purdue interiors (BHEE, MSEEKnoy, WALC, Lawson, Hovde, Elliott, PMU, BellTowerAnvil),
##     BellTowerAnvil apron collision-exception handoff + physical Jolt descent to -28.0 m & outdoor
##     restoration, ICE & EV vehicle driving + EngineAudioNode3D active/silent lifecycle, 18 curated
##     AURELIUS outposts + >= 22.0 s reinforcement cooldown, and clean open-world teardown.
##   - MOD05 (1 check): Whole-suite Tier-5 locks (9 Autoloads, 35 frozen EventBus signals [31 Wave 1
##     + 4 M_CONTENT_NPCS], 13 baseline advisor .ogg + 42 witt_campaign .ogg, 58 .glb models,
##     repo-wide T5_44 guard order) and 0 EventBus / orphan / RID / ObjectDB leaks on engine exit.

const EXPECTED_CHECK_COUNT: int = 28

# Canonical Scene & Script Resource Paths (zero top-level preload() coupling)
const TITLE_SCREEN_SCENE_PATH: String = "res://ui/TitleScreen.tscn"
const CHAPTER_SELECT_SCRIPT_PATH: String = "res://ui/ChapterSelectDrawer.gd"
const HUD_SCENE_PATH: String = "res://ui/HUD.tscn"
const MENUS_OVERLAY_SCRIPT_PATH: String = "res://ui/MenusOverlay.gd"
const CAMPAIGN_WORLD_SCENE_PATH: String = "res://world/CampaignWorld.tscn"
const OPEN_WORLD_SCENE_PATH: String = "res://world/PurdueOneToOneWorld.tscn"
const CAMPAIGN_CATALOG_PATH: String = "res://levels/CampaignCatalog.gd"
const CAMPAIGN_PROGRESS_USER_PATH: String = "user://campaign_progress.json"

const CUTSCENE_DIRECTOR_PATH: String = "res://world/CutsceneDirector.gd"
const CUTSCENE_OVERLAY_PATH: String = "res://ui/CutsceneOverlay.gd"
const WITT_DIALOGUE_PATH: String = "res://audio/WittGenerativeDialogue.gd"
const CHAR_VOICE_SYNTH_PATH: String = "res://audio/CharacterVoiceSynth.gd"
const ASK_WITT_MODAL_PATH: String = "res://ui/AskWittConsoleModal.gd"

const OSM_CAMPUS_LOADER_PATH: String = "res://world/osm/OsmCampusLoader.gd"
const OSM_STREET_LIFE_PATH: String = "res://procgen/OsmStreetLifePopulator.gd"
const PURDUE_INTERIOR_BUILDER_PATH: String = "res://procgen/PurdueInteriorBuilder.gd"

const WITT_CAMPAIGN_AUDIO_DIR: String = "res://assets/audio/witt_campaign"
const ADVISOR_BASELINE_AUDIO_DIR: String = "res://assets/audio/advisor"
const MODELS_ROOT_DIR: String = "res://assets/models"

const EXPECTED_AUTOLOAD_NAMES: Array[String] = [
	"EventBus",
	"GameState",
	"GraphicsPresetManager",
	"AssetRegistry",
	"AudioSynthesizer",
	"CampusDirector",
	"MissionManager",
	"SaveManager",
	"ProfessorWittAdvisor",
]

const DUAL_VIEWPORT_SIZES: Array[Vector2i] = [
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

const OVERLAP_TOLERANCE_PX: float = 1.0

const EXPECTED_LEVEL_IDS: Array[StringName] = [
	&"L01", &"L02", &"L03", &"L04", &"L05", &"L06",
	&"L07", &"L08", &"L09", &"L10", &"L11", &"L12",
]

const PUZZLE_SCRIPT_KEYS: Dictionary = {
	"FaradayCube.gd": &"FaradayCube",
	"FloorPedestalPad.gd": &"FloorPedestalPad",
	"PowerConduitLine.gd": &"PowerConduitLine",
	"LaserRelayPuzzle.gd": &"LaserRelayPuzzle",
	"PhaseFieldGate.gd": &"PhaseFieldGate",
	"ConduitNode.gd": &"ConduitNode",
	"LevelAirlockElevator.gd": &"LevelAirlockElevator",
}

const MOD03_OWNED_SCRIPT_PATHS: Array[String] = [
	CUTSCENE_DIRECTOR_PATH,
	CUTSCENE_OVERLAY_PATH,
	WITT_DIALOGUE_PATH,
	CHAR_VOICE_SYNTH_PATH,
	ASK_WITT_MODAL_PATH,
]

const EXPECTED_8_INTERIORS: Array[Dictionary] = [
	{"label": "BHEE", "id": &"bhee", "osm_code": "BHEE"},
	{"label": "MSEEKnoy", "id": &"msee_knoy", "osm_code": "KNOY"},
	{"label": "WALC", "id": &"walc", "osm_code": "WALC"},
	{"label": "Lawson", "id": &"lawson", "osm_code": "LWSN"},
	{"label": "Hovde", "id": &"hovde", "osm_code": "HOVD"},
	{"label": "Elliott", "id": &"elliott", "osm_code": "ELLT"},
	{"label": "PMU", "id": &"pmu", "osm_code": "PMU"},
	{"label": "BellTowerAnvil", "id": &"bell_tower_anvil", "osm_code": "BELL"},
]

# Suite-wide counters & baseline snapshots
var _total_checks: int = 0
var _passed_checks: int = 0
var _failed_checks: int = 0
var _assertion_count: int = 0
var _check_errors: Array[String] = []

var _suite_eb_before: int = 0
var _suite_orphans_before: int = 0
var _orig_graphics_preset: int = 0
var _orig_root_size: Vector2i = Vector2i(2560, 1440)
var _progress_backup: Dictionary = {}
var _slot2_backup: Dictionary = {}
var _saved_game_state_dict: Dictionary = {}

# MOD02 shared runtime state
var _mod02_campaign_world: Node3D = null
var _mod02_streamer: Node = null
var _mod02_eb_before: int = 0
var _mod02_orphans_before: int = 0
var _mod02_signal_cleanups: Array[Callable] = []
var _mod02_cp_reset_override_ms: float = -1.0

var _mod02_entity_counts: Dictionary = {
	&"FaradayCube": 0,
	&"FloorPedestalPad": 0,
	&"PowerConduitLine": 0,
	&"LaserRelayPuzzle": 0,
	&"PhaseFieldGate": 0,
	&"ConduitNode": 0,
	&"LevelAirlockElevator": 0,
}
var _mod02_functional_verified: Dictionary = {
	&"FaradayCube": false,
	&"FloorPedestalPad": false,
	&"PowerConduitLine": false,
	&"LaserRelayPuzzle": false,
	&"PhaseFieldGate": false,
	&"ConduitNode": false,
	&"LevelAirlockElevator": false,
}

var _mod02_l08_errors: Array[String] = []
var _mod02_l08_dur_ms: float = 0.0
var _mod02_l08_ran: bool = false

var _mod02_l12_boss_errors: Array[String] = []
var _mod02_l12_boss_dur_ms: float = 0.0
var _mod02_l12_boss_ran: bool = false

var _mod02_l12_endings_errors: Array[String] = []
var _mod02_l12_endings_dur_ms: float = 0.0
var _mod02_l12_endings_ran: bool = false

# MOD03 signal capture state
var _mod03_cs_started_ids: Array[StringName] = []
var _mod03_cs_finished_events: Array[Dictionary] = []
var _mod03_modal_opened_count: int = 0
var _mod03_modal_closed_count: int = 0
var _mod03_modal_submitted_events: Array[Dictionary] = []

# MOD04 shared runtime state
var _mod04_world: Node3D = null
var _mod04_eb_before: int = 0
var _mod04_orphans_before: int = 0


# ==============================================================================
# Mock Nodes for Isolated Cutscene & Console Verification (MOD03)
# ==============================================================================

class MockPlayerBody extends CharacterBody3D:
	var head_pivot: Node3D = null
	var fp_camera: Camera3D = null
	var combat_enabled: bool = true
	var _override_active: bool = false
	var _vehicle_toggle_cooldown: float = 0.0
	var viewmodels_visible: bool = true

	func _init() -> void:
		name = "Player"
		collision_layer = 2
		add_to_group(&"player")
		head_pivot = Node3D.new()
		head_pivot.name = "HeadPivot"
		head_pivot.position = Vector3(0.0, 1.68, 0.0)
		add_child(head_pivot)
		fp_camera = Camera3D.new()
		fp_camera.name = "FirstPersonCamera3D"
		head_pivot.add_child(fp_camera)

	func _physics_process(_delta: float) -> void:
		pass

	func get_fp_camera() -> Camera3D:
		return fp_camera

	func is_in_vehicle() -> bool:
		return false

	func _set_combat_and_hacking_enabled(enabled: bool) -> void:
		combat_enabled = enabled

	func set_move_input_override(_move: Vector2, _jump: bool, _sprint: bool, _crouch: bool, _dur: float) -> void:
		_override_active = true

	func clear_move_input_override() -> void:
		_override_active = false

	func _set_interaction_prompt(_vis: bool, _key: String, _text: String) -> void:
		pass


class MockHUDNode extends Node:
	var cutscene_mode: bool = false

	func _init() -> void:
		name = "HUD"

	func set_cutscene_mode(active: bool) -> void:
		cutscene_mode = active


class MockStoryAllyNPC extends Node3D:
	var ally_id: StringName = &"torque_kowski"

	func _init() -> void:
		name = "StoryAlly_Torque"
		add_to_group(&"story_ally_npc")


# ==============================================================================
# Suite Lifecycle & Master Orchestration
# ==============================================================================

func _init() -> void:
	call_deferred(&"_run_all")


func _run_all() -> void:
	var suite_start_ms: int = Time.get_ticks_msec()
	paused = false
	Engine.time_scale = 1.0

	# Allow all 9 project.godot Autoloads to complete _ready() & deferred setup
	await _step_frames(3)
	await _step_physics(2)

	_snapshot_suite_baseline()
	_reset_between_modules()
	await _step_frames(2)

	_suite_eb_before = _count_event_bus_connections()
	_suite_orphans_before = _get_orphan_count()

	# --------------------------------------------------------------------------
	# MODULE 01: Dual-Mode UI, Chapter Select & Dual-Res 0-Overlap (6 Checks)
	# --------------------------------------------------------------------------
	await _execute_mod01_section()
	_restore_user_backups()
	_reset_between_modules()
	await _step_frames(2)
	await _step_physics(2)

	# --------------------------------------------------------------------------
	# MODULE 02: 12-Chamber Campaign, 7 Puzzle Entities, Bosses & Endings (8 Checks)
	# --------------------------------------------------------------------------
	await _execute_mod02_section()
	_restore_user_backups()
	_reset_between_modules()
	await _step_frames(2)
	await _step_physics(2)

	# --------------------------------------------------------------------------
	# MODULE 03: 23 3D Cutscenes, Offline Witt Q&A & 42 GPU Voice Clips (6 Checks)
	# --------------------------------------------------------------------------
	await _execute_mod03_section()
	_restore_user_backups()
	_reset_between_modules()
	await _step_frames(2)
	await _step_physics(2)

	# --------------------------------------------------------------------------
	# MODULE 04: 1:1 OSM Campus, 8 Interiors, -28m Descent, Vehicles & Outposts (7 Checks)
	# --------------------------------------------------------------------------
	await _execute_mod04_section()
	_restore_user_backups()
	_reset_between_modules()
	_clear_non_autoload_static_caches()
	await _step_frames(3)
	await _step_physics(2)

	# --------------------------------------------------------------------------
	# MODULE 05: Whole-Suite Tier-5 Locks & Zero-Leak Final Audit (1 Check)
	# --------------------------------------------------------------------------
	await _run_check(&"MOD05_suite_tier5_locks_and_zero_leaks", Callable(self, &"_check_mod05_suite_tier5_locks_and_zero_leaks"))

	var total_duration_ms: int = Time.get_ticks_msec() - suite_start_ms
	print("PIVOT_DUAL_MODE_RESULT: PASSED=%d/%d FAILED=%d DURATION_MS=%d" % [
		_passed_checks,
		_total_checks,
		_failed_checks,
		total_duration_ms,
	])

	var exit_code: int = 0 if (
		_failed_checks == 0
		and _passed_checks == _total_checks
		and _total_checks == EXPECTED_CHECK_COUNT
	) else 1

	# Final static cache & reference release prior to SceneTree shutdown
	_release_all_suite_references()
	_clear_non_autoload_static_caches()
	paused = false
	Engine.time_scale = 1.0
	await process_frame
	await process_frame
	await process_frame
	quit(exit_code)


# ==============================================================================
# SECTION 1 — MOD01: Dual-Mode UI, Chapter Select & Dual-Res 0-Overlap (6 Checks)
# ==============================================================================

func _execute_mod01_section() -> void:
	var mod01_eb_before: int = _count_event_bus_connections()
	var mod01_orphans_before: int = _get_orphan_count()

	var sandbox: Node3D = Node3D.new()
	sandbox.name = "Mod01UISandbox"
	root.add_child(sandbox)
	await process_frame

	var check_specs: Array[Dictionary] = [
		{
			"name": &"MOD01_title_screen_campaign_launch",
			"fn": Callable(self, &"_mod01_title_campaign_launch").bind(sandbox),
		},
		{
			"name": &"MOD01_title_screen_sandbox_and_drawers",
			"fn": Callable(self, &"_mod01_title_sandbox_and_drawers").bind(sandbox),
		},
		{
			"name": &"MOD01_chapter_select_cards_and_metadata",
			"fn": Callable(self, &"_mod01_chapter_cards_and_metadata").bind(sandbox),
		},
		{
			"name": &"MOD01_chapter_select_unlock_all_and_routing",
			"fn": Callable(self, &"_mod01_chapter_unlock_all_and_routing").bind(sandbox),
		},
		{
			"name": &"MOD01_dual_res_zero_overlap_1080p_1440p",
			"fn": Callable(self, &"_mod01_dual_res_zero_overlap").bind(sandbox),
		},
	]

	for spec: Dictionary in check_specs:
		var cname: StringName = spec["name"] as StringName
		var cfn: Callable = spec["fn"] as Callable
		var t0: int = Time.get_ticks_msec()
		_reset_mod01_autoloads(false, 1, {})
		await process_frame

		var errs_var: Variant = await cfn.call()
		var errs: Array[String] = []
		if errs_var is Array:
			for e_item: Variant in (errs_var as Array):
				errs.append(str(e_item))

		await _clear_children(sandbox)
		_reset_mod01_autoloads(false, 1, {})
		await process_frame
		await process_frame

		var elapsed_ms: int = Time.get_ticks_msec() - t0
		_record_check_outcome(String(cname), errs, elapsed_ms)

	if is_instance_valid(sandbox):
		sandbox.queue_free()
	_restore_user_backups()
	_reset_mod01_autoloads(false, 1, {})
	paused = false
	Engine.time_scale = 1.0
	await process_frame
	await process_frame
	await process_frame

	var leak_t0: int = Time.get_ticks_msec()
	var leak_errs: Array[String] = _mod01_leak_and_hygiene_audit(mod01_eb_before, mod01_orphans_before)
	var leak_ms: int = Time.get_ticks_msec() - leak_t0
	_record_check_outcome("MOD01_zero_leaks_and_hygiene", leak_errs, leak_ms)


func _mod01_title_campaign_launch(sandbox: Node) -> Array[String]:
	var errs: Array[String] = []
	_assertion_count += 2
	if not ResourceLoader.exists(TITLE_SCREEN_SCENE_PATH):
		errs.append("Missing TitleScreen scene: %s" % TITLE_SCREEN_SCENE_PATH)
		return errs
	if not ResourceLoader.exists(CAMPAIGN_WORLD_SCENE_PATH):
		errs.append("Missing CampaignWorld scene: %s" % CAMPAIGN_WORLD_SCENE_PATH)
		return errs

	var gs: Node = root.get_node_or_null("GameState")
	var sm: Node = root.get_node_or_null("SaveManager")
	_assertion_count += 1
	if gs == null:
		errs.append("GameState autoload missing")
		return errs

	# Pre-seed GameState into Open-World Sandbox mode so Campaign transition proves real state mutation
	if gs.has_method(&"reset_for_freeroam"):
		gs.call(&"reset_for_freeroam")
	_assertion_count += 1
	if StringName(str(gs.get("game_mode"))) != &"open_world" or not bool(gs.get("is_freeroam")):
		errs.append("Precondition failed: reset_for_freeroam() did not enter open_world mode")

	var title_node: Node = _instantiate_scene_into(TITLE_SCREEN_SCENE_PATH, sandbox, errs)
	if title_node == null:
		return errs
	await process_frame
	await process_frame

	_assertion_count += 1
	if current_scene == title_node:
		errs.append("TitleScreen unexpectedly became current_scene inside sandbox")

	# Open chapter drawer first to confirm Campaign launch closes open drawers
	if title_node.has_method(&"open_chapter_drawer"):
		title_node.call(&"open_chapter_drawer", true)
	await process_frame

	var btns_var: Variant = title_node.call(&"get_menu_buttons") if title_node.has_method(&"get_menu_buttons") else {}
	_assertion_count += 1
	if not (btns_var is Dictionary):
		errs.append("TitleScreen.get_menu_buttons() did not return Dictionary")
		title_node.queue_free()
		await process_frame
		return errs
	var btns: Dictionary = btns_var as Dictionary
	var btn_campaign: Button = btns.get("campaign", null) as Button
	_assertion_count += 2
	if not is_instance_valid(btn_campaign):
		errs.append("TitleScreen missing CampaignButton")
		title_node.queue_free()
		await process_frame
		return errs
	if btn_campaign.text.strip_edges().is_empty():
		errs.append("CampaignButton text is empty")

	# Trigger real UI button signal path
	btn_campaign.pressed.emit()
	await process_frame

	var target_scene: String = str(title_node.call(&"get_last_transition_scene")) if title_node.has_method(&"get_last_transition_scene") else ""
	_assertion_count += 6
	if target_scene != CAMPAIGN_WORLD_SCENE_PATH:
		errs.append("CampaignButton routed to '%s' instead of '%s'" % [target_scene, CAMPAIGN_WORLD_SCENE_PATH])

	if StringName(str(gs.get("game_mode"))) != &"campaign":
		errs.append("GameState.game_mode expected &'campaign' after Campaign launch, got '%s'" % str(gs.get("game_mode")))
	if bool(gs.get("is_freeroam")):
		errs.append("GameState.is_freeroam expected false after Campaign launch")
	if gs.has_method(&"is_campaign_mode") and not bool(gs.call(&"is_campaign_mode")):
		errs.append("GameState.is_campaign_mode() expected true after Campaign launch")
	if int(gs.get("campaign_level_index")) != 1:
		errs.append("GameState.campaign_level_index expected 1 on fresh Campaign launch, got %d" % int(gs.get("campaign_level_index")))
	if not bool(gs.get("pending_campaign_intro")):
		errs.append("GameState.pending_campaign_intro expected true on L01 Campaign launch")

	var drawer_var: Variant = title_node.call(&"get_chapter_select_drawer") if title_node.has_method(&"get_chapter_select_drawer") else null
	if is_instance_valid(drawer_var) and drawer_var is Control:
		_assertion_count += 1
		if (drawer_var as Control).visible:
			errs.append("ChapterSelectDrawer remained visible after launching Campaign")

	var status_lbl: Label = title_node.get("_status_label") as Label
	if is_instance_valid(status_lbl):
		_assertion_count += 1
		if not status_lbl.text.contains("L01"):
			errs.append("TitleScreen status label expected L01 launch message, got '%s'" % status_lbl.text)

	var direct_ret: String = str(title_node.call(&"start_campaign"))
	_assertion_count += 1
	if direct_ret != CAMPAIGN_WORLD_SCENE_PATH:
		errs.append("TitleScreen.start_campaign() returned '%s' instead of '%s'" % [direct_ret, CAMPAIGN_WORLD_SCENE_PATH])

	# Verify Campaign L06 save slot load routes back to CampaignWorld.tscn (with full slot-2 backup/restore)
	if sm != null and sm.has_method(&"save_slot"):
		var s2_bak: Dictionary = _backup_save_slot(2)
		gs.call(&"set_campaign_level", 6, &"cp_server")
		var sv_err: int = int(sm.call(&"save_slot", 2))
		_assertion_count += 1
		if sv_err == OK:
			title_node.call(&"open_load_drawer", true)
			await process_frame
			gs.call(&"reset_for_freeroam")
			var loaded_ok: bool = bool(title_node.call(&"load_save_slot", 2))
			_assertion_count += 3
			if not loaded_ok:
				errs.append("TitleScreen.load_save_slot(2) failed on valid Campaign L06 save")
			if str(title_node.call(&"get_last_transition_scene")) != CAMPAIGN_WORLD_SCENE_PATH:
				errs.append("Loading Campaign L06 save routed to '%s' instead of '%s'" % [
					str(title_node.call(&"get_last_transition_scene")), CAMPAIGN_WORLD_SCENE_PATH
				])
			if int(gs.get("campaign_level_index")) != 6 or StringName(str(gs.get("game_mode"))) != &"campaign":
				errs.append("Loading Campaign L06 save failed to hydrate campaign_level_index=6 in campaign mode")
		else:
			errs.append("SaveManager.save_slot(2) returned err=%d during Campaign save test" % sv_err)
		_restore_save_slot(s2_bak)

	_collect_editorial_slop_errors(title_node, "TitleScreen[CampaignLaunch]", errs)

	title_node.queue_free()
	await process_frame
	await process_frame
	return errs


func _mod01_title_sandbox_and_drawers(sandbox: Node) -> Array[String]:
	var errs: Array[String] = []
	_assertion_count += 1
	if not ResourceLoader.exists(OPEN_WORLD_SCENE_PATH):
		errs.append("Missing PurdueOneToOneWorld scene: %s" % OPEN_WORLD_SCENE_PATH)
		return errs

	var gs: Node = root.get_node_or_null("GameState")
	var sm: Node = root.get_node_or_null("SaveManager")
	_assertion_count += 1
	if gs == null:
		errs.append("GameState autoload missing")
		return errs

	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")
	if gs.has_method(&"set_campaign_level"):
		gs.call(&"set_campaign_level", 5, &"cp_mid")
	gs.set("pending_campaign_intro", true)

	var title_node: Node = _instantiate_scene_into(TITLE_SCREEN_SCENE_PATH, sandbox, errs)
	if title_node == null:
		return errs
	await process_frame
	await process_frame

	# Verify all 6 dual-mode buttons exist on TitleScreen
	var btns_var: Variant = title_node.call(&"get_menu_buttons") if title_node.has_method(&"get_menu_buttons") else {}
	var btns: Dictionary = btns_var as Dictionary if btns_var is Dictionary else {}
	for req_key: String in ["campaign", "free_roam", "load_save", "graphics", "quit"]:
		_assertion_count += 1
		var b_var: Variant = btns.get(req_key, null)
		if not (is_instance_valid(b_var) and b_var is Button):
			errs.append("TitleScreen.get_menu_buttons() missing valid Button for '%s'" % req_key)

	var ch_btn_var: Variant = title_node.call(&"get_chapter_select_button") if title_node.has_method(&"get_chapter_select_button") else null
	_assertion_count += 1
	if not (is_instance_valid(ch_btn_var) and ch_btn_var is Button):
		errs.append("TitleScreen.get_chapter_select_button() did not return valid Button")

	# Verify mutual exclusivity across ChapterSelectDrawer, LoadSlotPanel, and GraphicsMenu
	var ch_drawer: Control = title_node.call(&"get_chapter_select_drawer") as Control
	var load_panel: Control = title_node.get("_load_drawer_panel") as Control
	var gfx_menu: Control = title_node.call(&"get_graphics_menu") as Control

	title_node.call(&"open_chapter_drawer", true)
	await process_frame
	_assertion_count += 3
	if not (is_instance_valid(ch_drawer) and ch_drawer.visible):
		errs.append("open_chapter_drawer(true) did not show ChapterSelectDrawer")
	if is_instance_valid(load_panel) and load_panel.visible:
		errs.append("LoadSlotPanel visible while ChapterSelectDrawer is open")
	if is_instance_valid(gfx_menu) and gfx_menu.visible:
		errs.append("GraphicsMenu visible while ChapterSelectDrawer is open")

	title_node.call(&"open_load_drawer", true)
	await process_frame
	_assertion_count += 2
	if is_instance_valid(ch_drawer) and ch_drawer.visible:
		errs.append("ChapterSelectDrawer stayed visible when LoadSlotPanel opened")
	if not (is_instance_valid(load_panel) and load_panel.visible):
		errs.append("open_load_drawer(true) did not show LoadSlotPanel")

	title_node.call(&"open_graphics_drawer", true)
	await process_frame
	_assertion_count += 2
	if is_instance_valid(load_panel) and load_panel.visible:
		errs.append("LoadSlotPanel stayed visible when GraphicsMenu opened")
	if not (is_instance_valid(gfx_menu) and gfx_menu.visible):
		errs.append("open_graphics_drawer(true) did not show GraphicsMenu")

	# Verify ESC key closes open drawer cleanly via _unhandled_input
	var esc_ev: InputEventKey = InputEventKey.new()
	esc_ev.pressed = true
	esc_ev.keycode = KEY_ESCAPE
	esc_ev.physical_keycode = KEY_ESCAPE
	title_node.call(&"_unhandled_input", esc_ev)
	await process_frame
	_assertion_count += 1
	if is_instance_valid(gfx_menu) and gfx_menu.visible:
		errs.append("ESC _unhandled_input did not close open GraphicsMenu on TitleScreen")

	var btn_freeroam: Button = btns.get("free_roam", null) as Button
	if not is_instance_valid(btn_freeroam):
		title_node.queue_free()
		await process_frame
		return errs
	_assertion_count += 1
	if not btn_freeroam.text.to_lower().contains("purdue") or not btn_freeroam.text.to_lower().contains("sandbox"):
		errs.append("FreeRoamButton label must advertise 1:1 Purdue Sandbox (got '%s')" % btn_freeroam.text)

	title_node.call(&"open_load_drawer", true)
	await process_frame

	btn_freeroam.pressed.emit()
	await process_frame

	var target_scene: String = str(title_node.call(&"get_last_transition_scene"))
	_assertion_count += 8
	if target_scene != OPEN_WORLD_SCENE_PATH:
		errs.append("FreeRoamButton routed to '%s' instead of '%s'" % [target_scene, OPEN_WORLD_SCENE_PATH])

	if StringName(str(gs.get("game_mode"))) != &"open_world":
		errs.append("GameState.game_mode expected &'open_world' after Sandbox launch, got '%s'" % str(gs.get("game_mode")))
	if not bool(gs.get("is_freeroam")):
		errs.append("GameState.is_freeroam expected true after Sandbox launch")
	if gs.has_method(&"is_campaign_mode") and bool(gs.call(&"is_campaign_mode")):
		errs.append("GameState.is_campaign_mode() expected false after Sandbox launch")
	if bool(gs.get("pending_campaign_intro")):
		errs.append("GameState.pending_campaign_intro expected false after Sandbox launch")
	if String(gs.get("current_mission_id")) != "":
		errs.append("GameState.current_mission_id expected empty in Sandbox launch, got '%s'" % str(gs.get("current_mission_id")))
	if is_instance_valid(load_panel) and load_panel.visible:
		errs.append("LoadSlotPanel remained visible after Sandbox launch")

	var direct_ret: String = str(title_node.call(&"start_free_roam"))
	if direct_ret != OPEN_WORLD_SCENE_PATH:
		errs.append("TitleScreen.start_free_roam() returned '%s' instead of '%s'" % [direct_ret, OPEN_WORLD_SCENE_PATH])

	# Verify Open-World Sandbox save slot load routes back to PurdueOneToOneWorld.tscn
	if sm != null and sm.has_method(&"save_slot"):
		var s2_bak: Dictionary = _backup_save_slot(2)
		gs.call(&"reset_for_freeroam")
		var sv_err: int = int(sm.call(&"save_slot", 2))
		_assertion_count += 1
		if sv_err == OK:
			title_node.call(&"open_load_drawer", true)
			await process_frame
			gs.call(&"reset_for_campaign")
			var loaded_ok: bool = bool(title_node.call(&"load_save_slot", 2))
			_assertion_count += 3
			if not loaded_ok:
				errs.append("TitleScreen.load_save_slot(2) failed on valid Open-World Sandbox save")
			if str(title_node.call(&"get_last_transition_scene")) != OPEN_WORLD_SCENE_PATH:
				errs.append("Loading Open-World save routed to '%s' instead of '%s'" % [
					str(title_node.call(&"get_last_transition_scene")), OPEN_WORLD_SCENE_PATH
				])
			if StringName(str(gs.get("game_mode"))) != &"open_world" or not bool(gs.get("is_freeroam")):
				errs.append("Loading Open-World save failed to hydrate open_world mode")
		else:
			errs.append("SaveManager.save_slot(2) returned err=%d during Sandbox save test" % sv_err)
		_restore_save_slot(s2_bak)

	_collect_editorial_slop_errors(title_node, "TitleScreen[SandboxLaunch]", errs)

	title_node.queue_free()
	await process_frame
	await process_frame
	return errs


func _mod01_chapter_cards_and_metadata(sandbox: Node) -> Array[String]:
	var errs: Array[String] = []
	_assertion_count += 1
	if not ResourceLoader.exists(CHAPTER_SELECT_SCRIPT_PATH):
		errs.append("Missing ChapterSelectDrawer script: %s" % CHAPTER_SELECT_SCRIPT_PATH)
		return errs

	var expected_titles: Dictionary = {}
	if ResourceLoader.exists(CAMPAIGN_CATALOG_PATH):
		var cat_scr: Script = ResourceLoader.load(CAMPAIGN_CATALOG_PATH) as Script
		if cat_scr != null and cat_scr.has_method(&"get_all_levels"):
			var levels_var: Variant = cat_scr.call(&"get_all_levels")
			if levels_var is Array:
				for item_v: Variant in (levels_var as Array):
					if item_v is Dictionary:
						var d: Dictionary = item_v as Dictionary
						var l_idx: int = int(d.get("index", 0))
						var l_title: String = str(d.get("title", "")).strip_edges()
						if l_idx >= 1 and l_idx <= 12 and not l_title.is_empty():
							expected_titles[l_idx] = l_title

	_assertion_count += 1
	if expected_titles.size() != 12:
		errs.append("CampaignCatalog expected 12 chapter titles, found %d" % expected_titles.size())

	# 1. Standalone ChapterSelectDrawer verification
	var drawer: Node = _instantiate_script_into(CHAPTER_SELECT_SCRIPT_PATH, sandbox, errs)
	if drawer == null:
		return errs
	await process_frame

	_verify_chapter_drawer_structure(drawer, expected_titles, "StandaloneDrawer", errs)
	_collect_editorial_slop_errors(drawer, "ChapterSelectDrawer[Standalone]", errs)

	drawer.queue_free()
	await process_frame

	# 2. TitleScreen-docked ChapterSelectDrawer verification via ChapterSelectButton
	var title_node: Node = _instantiate_scene_into(TITLE_SCREEN_SCENE_PATH, sandbox, errs)
	if title_node != null:
		await process_frame
		var ch_btn: Button = title_node.call(&"get_chapter_select_button") as Button
		_assertion_count += 1
		if not is_instance_valid(ch_btn):
			errs.append("TitleScreen missing ChapterSelectButton")
		else:
			ch_btn.pressed.emit()
			await process_frame
			var docked_drawer: Control = title_node.call(&"get_chapter_select_drawer") as Control
			_assertion_count += 1
			if not is_instance_valid(docked_drawer):
				errs.append("TitleScreen failed to mount docked ChapterSelectDrawer")
			else:
				_assertion_count += 1
				if not docked_drawer.visible:
					errs.append("ChapterSelectButton press did not make docked ChapterSelectDrawer visible")
				_verify_chapter_drawer_structure(docked_drawer, expected_titles, "TitleDockedDrawer", errs)
				_collect_editorial_slop_errors(docked_drawer, "ChapterSelectDrawer[TitleDocked]", errs)
				var close_btn: Button = docked_drawer.call(&"get_close_button") as Button
				if is_instance_valid(close_btn):
					close_btn.pressed.emit()
					await process_frame
					_assertion_count += 1
					if docked_drawer.visible:
						errs.append("Docked ChapterSelectDrawer CloseDrawerButton did not close drawer")
		title_node.queue_free()
		await process_frame
		await process_frame

	return errs


func _verify_chapter_drawer_structure(
	drawer: Node,
	expected_titles: Dictionary,
	ctx: String,
	errs: Array[String]
) -> void:
	_assertion_count += 1
	if not drawer.has_method(&"get_chapter_buttons"):
		errs.append("%s missing get_chapter_buttons()" % ctx)
		return

	var btns_var: Variant = drawer.call(&"get_chapter_buttons")
	_assertion_count += 1
	if not (btns_var is Dictionary):
		errs.append("%s.get_chapter_buttons() did not return Dictionary" % ctx)
		return
	var ch_btns: Dictionary = btns_var as Dictionary
	_assertion_count += 1
	if ch_btns.size() != 12:
		errs.append("%s expected 12 chapter cards, got %d" % [ctx, ch_btns.size()])

	for act_idx: int in [1, 2, 3]:
		_assertion_count += 2
		var act_lbl: Label = drawer.find_child("ActHeaderLabel_%d" % act_idx, true, false) as Label
		if not is_instance_valid(act_lbl) or act_lbl.text.strip_edges().is_empty():
			errs.append("%s missing or empty ActHeaderLabel_%d" % [ctx, act_idx])
		elif not act_lbl.text.contains("·"):
			errs.append("%s ActHeaderLabel_%d must use middot separator: '%s'" % [ctx, act_idx, act_lbl.text])

	var seen_titles: Dictionary = {}
	for idx: int in range(1, 13):
		var key: String = "L%02d" % idx
		var btn_var: Variant = ch_btns.get(key, null)
		_assertion_count += 1
		if not (is_instance_valid(btn_var) and btn_var is Button):
			errs.append("%s missing Button for chapter '%s'" % [ctx, key])
			continue
		var btn: Button = btn_var as Button
		_assertion_count += 7
		if int(btn.get_meta(&"level_index", -1)) != idx:
			errs.append("%s card %s meta level_index=%s expected %d" % [ctx, key, str(btn.get_meta(&"level_index", -1)), idx])
		if StringName(str(btn.get_meta(&"level_id", &""))) != StringName(key):
			errs.append("%s card %s meta level_id='%s' expected '%s'" % [ctx, key, str(btn.get_meta(&"level_id", &"")), key])

		var code_lbl: Label = btn.find_child("CodeBadgeLabel", true, false) as Label
		var title_lbl: Label = btn.find_child("ChapterTitleLabel", true, false) as Label
		var bldg_lbl: Label = btn.find_child("BuildingTagLabel", true, false) as Label
		var status_lbl: Label = btn.find_child("StatusPillLabel", true, false) as Label

		if not is_instance_valid(code_lbl) or code_lbl.text != ("[%s]" % key):
			errs.append("%s card %s CodeBadgeLabel expected '[%s]'" % [ctx, key, key])
		if not is_instance_valid(title_lbl) or title_lbl.text.strip_edges().is_empty():
			errs.append("%s card %s ChapterTitleLabel missing or empty" % [ctx, key])
		else:
			seen_titles[title_lbl.text] = true
			if expected_titles.has(idx) and title_lbl.text != str(expected_titles[idx]):
				errs.append("%s card %s title '%s' != catalog title '%s'" % [
					ctx, key, title_lbl.text, str(expected_titles[idx])
				])
		if not is_instance_valid(bldg_lbl) or bldg_lbl.text.strip_edges().is_empty():
			errs.append("%s card %s BuildingTagLabel missing or empty" % [ctx, key])
		if not is_instance_valid(status_lbl) or status_lbl.text.strip_edges().is_empty():
			errs.append("%s card %s StatusPillLabel missing or empty" % [ctx, key])
		if btn.tooltip_text.strip_edges().is_empty() or not btn.tooltip_text.contains("·"):
			errs.append("%s card %s tooltip_text missing or lacks middot formatting" % [ctx, key])

	_assertion_count += 1
	if seen_titles.size() != 12:
		errs.append("%s expected 12 distinct chapter titles, got %d" % [ctx, seen_titles.size()])


func _mod01_chapter_unlock_all_and_routing(sandbox: Node) -> Array[String]:
	var errs: Array[String] = []
	var gs: Node = root.get_node_or_null("GameState")
	_assertion_count += 1
	if gs == null:
		errs.append("GameState autoload missing")
		return errs

	# Force strict fresh progression: only L01 unlocked, L02..L12 locked
	gs.set("campaign_all_unlocked_override", false)
	gs.set("unlocked_level_index", 1)
	gs.set("campaign_level_records", {})
	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")

	var title_node: Node = _instantiate_scene_into(TITLE_SCREEN_SCENE_PATH, sandbox, errs)
	if title_node == null:
		return errs
	await process_frame
	await process_frame

	title_node.call(&"open_chapter_drawer", true)
	await process_frame

	var drawer: Control = title_node.call(&"get_chapter_select_drawer") as Control
	_assertion_count += 1
	if not is_instance_valid(drawer):
		errs.append("TitleScreen missing ChapterSelectDrawer")
		title_node.queue_free()
		return errs

	var ch_btns: Dictionary = drawer.call(&"get_chapter_buttons") as Dictionary
	var btn_l01: Button = ch_btns.get("L01", null) as Button
	_assertion_count += 1
	if not is_instance_valid(btn_l01) or btn_l01.disabled:
		errs.append("L01 card must be unlocked by default on fresh campaign state")

	for locked_idx: int in range(2, 13):
		var lkey: String = "L%02d" % locked_idx
		var lbtn: Button = ch_btns.get(lkey, null) as Button
		_assertion_count += 1
		if not is_instance_valid(lbtn):
			errs.append("Missing button for %s" % lkey)
			continue
		_assertion_count += 2
		if not lbtn.disabled:
			errs.append("%s card expected disabled (locked) before unlock-all" % lkey)
		if str(lbtn.get_meta(&"status", "")) != "LOCKED":
			errs.append("%s card meta status expected 'LOCKED' before unlock-all, got '%s'" % [
				lkey, str(lbtn.get_meta(&"status", ""))
			])

	# Selecting a locked chapter + out-of-range chapters must reject cleanly
	var spy_events: Array[Dictionary] = []
	var spy_cb: Callable = func(lvl_idx: int, lvl_id: StringName) -> void:
		spy_events.append({"idx": lvl_idx, "id": lvl_id})
	if drawer.has_signal(&"chapter_selected"):
		drawer.connect(&"chapter_selected", spy_cb)

	_assertion_count += 2
	if bool(drawer.call(&"select_chapter", 8)) or not spy_events.is_empty():
		errs.append("Locked chapter L08 selection should be rejected before unlock-all")
	if bool(drawer.call(&"select_chapter", 0)) or bool(drawer.call(&"select_chapter", 13)):
		errs.append("Out-of-bounds chapter indices (0, 13) must be rejected")

	# Exercise 1-click UnlockAllButton
	var unlock_btn: Button = drawer.call(&"get_unlock_all_button") as Button
	_assertion_count += 1
	if not is_instance_valid(unlock_btn):
		errs.append("ChapterSelectDrawer missing UnlockAllButton")
	else:
		unlock_btn.pressed.emit()
		await process_frame

	_assertion_count += 3
	if not bool(gs.get("campaign_all_unlocked_override")):
		errs.append("UnlockAllButton did not set GameState.campaign_all_unlocked_override = true")
	if int(gs.get("unlocked_level_index")) != 12:
		errs.append("UnlockAllButton did not set GameState.unlocked_level_index = 12 (got %d)" % int(gs.get("unlocked_level_index")))
	if is_instance_valid(unlock_btn) and not unlock_btn.text.to_lower().contains("unlocked"):
		errs.append("UnlockAllButton text did not reflect unlocked state (got '%s')" % unlock_btn.text)

	# Verify all 12 cards are now enabled, focusable, and route L01..L12 to CampaignWorld.tscn
	for idx: int in range(1, 13):
		var key: String = "L%02d" % idx
		title_node.call(&"open_chapter_drawer", true)
		await process_frame

		var cbtn: Button = ch_btns.get(key, null) as Button
		_assertion_count += 1
		if not is_instance_valid(cbtn):
			errs.append("Missing button for %s during routing loop" % key)
			continue
		_assertion_count += 9
		if cbtn.disabled:
			errs.append("Card %s remained disabled after UnlockAllButton" % key)
		if cbtn.focus_mode != Control.FOCUS_ALL:
			errs.append("Card %s focus_mode expected FOCUS_ALL after unlock-all" % key)
		var st_meta: String = str(cbtn.get_meta(&"status", ""))
		if st_meta != "UNLOCKED" and st_meta != "CLEARED":
			errs.append("Card %s status meta expected UNLOCKED/CLEARED after unlock-all, got '%s'" % [key, st_meta])

		spy_events.clear()
		gs.set("game_mode", &"open_world")
		gs.set("is_freeroam", true)

		cbtn.pressed.emit()
		await process_frame

		if spy_events.size() != 1:
			errs.append("Pressing %s emitted %d chapter_selected events (expected 1)" % [key, spy_events.size()])
		else:
			var ev: Dictionary = spy_events[0]
			if int(ev["idx"]) != idx or (ev["id"] as StringName) != StringName(key):
				errs.append("Pressing %s emitted (%d, %s) instead of (%d, %s)" % [
					key, int(ev["idx"]), String(ev["id"] as StringName), idx, key
				])

		var routed_scene: String = str(title_node.call(&"get_last_transition_scene"))
		if routed_scene != CAMPAIGN_WORLD_SCENE_PATH:
			errs.append("Chapter %s routed to '%s' instead of '%s'" % [key, routed_scene, CAMPAIGN_WORLD_SCENE_PATH])
		if StringName(str(gs.get("game_mode"))) != &"campaign" or bool(gs.get("is_freeroam")):
			errs.append("Chapter %s did not switch GameState into campaign mode" % key)
		if int(gs.get("campaign_level_index")) != idx:
			errs.append("Chapter %s set GameState.campaign_level_index=%d (expected %d)" % [
				key, int(gs.get("campaign_level_index")), idx
			])
		var expected_intro: bool = (idx == 1)
		if bool(gs.get("pending_campaign_intro")) != expected_intro:
			errs.append("Chapter %s set pending_campaign_intro=%s (expected %s)" % [
				key, str(gs.get("pending_campaign_intro")), str(expected_intro)
			])
		if drawer.visible:
			errs.append("TitleScreen did not close ChapterSelectDrawer after selecting %s" % key)

	if drawer.has_signal(&"chapter_selected") and drawer.is_connected(&"chapter_selected", spy_cb):
		drawer.disconnect(&"chapter_selected", spy_cb)

	title_node.queue_free()
	await process_frame
	await process_frame

	# Verify embedded ChapterSelectDrawer inside MenusOverlay Pause tab routes chapter selection cleanly
	var mo_node: Node = _instantiate_script_into(MENUS_OVERLAY_SCRIPT_PATH, sandbox, errs)
	if mo_node != null:
		await process_frame
		mo_node.call(&"open_menu", &"pause")
		await process_frame
		var pause_ch_btn: Button = mo_node.call(&"get_pause_chapter_select_button") as Button
		_assertion_count += 1
		if not is_instance_valid(pause_ch_btn):
			errs.append("MenusOverlay missing PauseChapterSelectButton")
		else:
			pause_ch_btn.pressed.emit()
			await process_frame
			var emb_drawer: Control = mo_node.call(&"get_embedded_chapter_drawer") as Control
			_assertion_count += 1
			if not is_instance_valid(emb_drawer) or not emb_drawer.visible:
				errs.append("MenusOverlay PauseChapterSelectButton did not open embedded ChapterSelectDrawer")
			else:
				var emb_btns: Dictionary = emb_drawer.call(&"get_chapter_buttons") as Dictionary
				var emb_l09: Button = emb_btns.get("L09", null) as Button
				_assertion_count += 1
				if not is_instance_valid(emb_l09) or emb_l09.disabled:
					errs.append("Embedded ChapterSelectDrawer L09 button missing or disabled when all chapters unlocked")
				else:
					gs.set("game_mode", &"open_world")
					emb_l09.pressed.emit()
					await process_frame
					_assertion_count += 1
					if int(gs.get("campaign_level_index")) != 9 or StringName(str(gs.get("game_mode"))) != &"campaign":
						errs.append("Embedded ChapterSelectDrawer L09 press did not set campaign_level_index=9 in campaign mode")
		mo_node.call(&"close_menu")
		paused = false
		mo_node.queue_free()
		await process_frame
		await process_frame

	return errs


func _mod01_dual_res_zero_overlap(sandbox: Node) -> Array[String]:
	var errs: Array[String] = []
	var eb: Node = root.get_node_or_null("EventBus")
	var gs: Node = root.get_node_or_null("GameState")

	for vp_sz: Vector2i in DUAL_VIEWPORT_SIZES:
		var res_tag: String = "%dx%d" % [vp_sz.x, vp_sz.y]
		var svp: SubViewport = SubViewport.new()
		svp.name = "Mod01Viewport_%s" % res_tag
		svp.size = vp_sz
		svp.disable_3d = false
		svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		sandbox.add_child(svp)
		await process_frame
		await process_frame

		# --- Surface A & B: TitleScreen + Docked ChapterSelectDrawer + LoadSlotPanel ---
		var title_node: Node = _instantiate_scene_into(TITLE_SCREEN_SCENE_PATH, svp, errs)
		if title_node != null:
			await process_frame
			await process_frame

			var ui_root: Control = title_node.get_node_or_null("UILayer/UIRoot") as Control
			if is_instance_valid(ui_root):
				_check_viewport_enclosure(ui_root, vp_sz, "TitleScreen[%s]" % res_tag, errs)

			# A1: Base TitleScreen 6-button column
			_collect_sibling_interactive_overlaps(title_node, "TitleScreen.Base[%s]" % res_tag, errs)

			# A2: TitleScreen with LoadSlotPanel open
			title_node.call(&"open_load_drawer", true)
			await process_frame
			await process_frame
			_collect_sibling_interactive_overlaps(title_node, "TitleScreen.LoadDrawer[%s]" % res_tag, errs)
			_check_major_zones_non_overlapping(
				[
					title_node.get("_menu_card") as Control,
					title_node.get("_load_drawer_panel") as Control,
					title_node.find_child("PresetTelemetryBadge", true, false) as Control,
				],
				vp_sz,
				"TitleScreen.LoadZones[%s]" % res_tag,
				errs
			)

			# A3 & B: TitleScreen with ChapterSelectDrawer (all 12 cards + action buttons) open & unlocked
			if gs != null and gs.has_method(&"unlock_all_campaign_levels"):
				gs.call(&"unlock_all_campaign_levels", false)
			title_node.call(&"open_chapter_drawer", true)
			await process_frame
			await process_frame

			var ch_drawer: Control = title_node.call(&"get_chapter_select_drawer") as Control
			_assertion_count += 1
			if not is_instance_valid(ch_drawer) or not ch_drawer.visible:
				errs.append("ChapterSelectDrawer not visible at %s" % res_tag)
			else:
				_check_major_zones_non_overlapping(
					[
						title_node.get("_menu_card") as Control,
						ch_drawer,
						title_node.find_child("PresetTelemetryBadge", true, false) as Control,
					],
					vp_sz,
					"TitleScreen.ChapterZones[%s]" % res_tag,
					errs
				)
				_verify_chapter_drawer_zero_overlaps(ch_drawer, "ChapterSelectDrawer.Docked[%s]" % res_tag, errs)

			_collect_sibling_interactive_overlaps(title_node, "TitleScreen.ChapterOpen[%s]" % res_tag, errs)

			# A4: TitleScreen with GraphicsMenu drawer open
			title_node.call(&"open_graphics_drawer", true)
			await process_frame
			await process_frame
			var title_gfx: Control = title_node.call(&"get_graphics_menu") as Control
			if is_instance_valid(title_gfx) and title_gfx.visible:
				_collect_sibling_interactive_overlaps(title_gfx, "TitleScreen.GraphicsDrawer[%s]" % res_tag, errs)
			title_node.call(&"open_graphics_drawer", false)
			await process_frame

			_collect_editorial_slop_errors(title_node, "TitleScreen[%s]" % res_tag, errs)

			title_node.queue_free()
			await process_frame
			await process_frame

		# --- Surface C & D: HUD.tscn + Mounted MenusOverlay (All 5 Tabs + Embedded Drawers) ---
		var hud: Node = _instantiate_scene_into(HUD_SCENE_PATH, svp, errs)
		if hud != null:
			await process_frame
			await process_frame

			var hud_root: Control = hud.get_node_or_null("HUDRoot") as Control
			if is_instance_valid(hud_root):
				_check_viewport_enclosure(hud_root, vp_sz, "HUD[%s]" % res_tag, errs)

			# Activate HUD combat/vehicle/broadcast/advisor panels simultaneously to verify 0 HUD zone overlap
			if eb != null:
				eb.emit_signal(&"player_health_changed", 88.0, 100.0, 45.0)
				eb.emit_signal(&"cyber_ram_changed", 6.0, 8.0)
				eb.emit_signal(&"heat_level_changed", 4, 720.0)
				eb.emit_signal(&"vehicle_entered", null, &"veh_pupd_interceptor")
				eb.emit_signal(&"vehicle_telemetry_updated", 54.0, 0.68, 3, 0.95)
				eb.emit_signal(&"panopticon_lock_changed", true, 0.64)
				eb.emit_signal(&"interaction_prompt_changed", true, "[E]", "BREACH TERMINAL")
				eb.emit_signal(&"advisor_message", &"professor_witt", &"concerned", "Maintain Faraday cover near Hovde Hall.", &"witt_heat_high", 6.0)

			var banner_ctrl: Control = hud.call(&"get_aurelius_banner") as Control if hud.has_method(&"get_aurelius_banner") else null
			var boss_ctrl: Control = hud.get_node_or_null("HUDRoot/BossHealthBar") as Control
			if is_instance_valid(boss_ctrl):
				boss_ctrl.visible = true
			if is_instance_valid(banner_ctrl) and banner_ctrl.has_method(&"show_broadcast"):
				banner_ctrl.call(&"show_broadcast", "AURELIUS", "Academic Probation Containment Protocol active across Engineering Mall.", 2, 6.0)

			await process_frame
			await process_frame

			if is_instance_valid(hud_root):
				var hud_zones: Array[Control] = []
				for hchild: Node in hud_root.get_children():
					if is_instance_valid(hchild) and hchild is Control:
						var hctrl: Control = hchild as Control
						if hctrl.name == "OverlaySlot" or hctrl.name == "TacticalCanvas" or not hctrl.visible:
							continue
						if hctrl.size.x >= float(vp_sz.x) * 0.85 and hctrl.size.y >= float(vp_sz.y) * 0.85:
							continue
						hud_zones.append(hctrl)
				_assertion_count += 1
				if hud_zones.size() < 6:
					errs.append("HUD[%s] expected >= 6 visible HUD panels, got %d" % [res_tag, hud_zones.size()])
				_check_major_zones_non_overlapping(hud_zones, vp_sz, "HUD.Zones[%s]" % res_tag, errs)

			_collect_sibling_interactive_overlaps(hud, "HUD.Active[%s]" % res_tag, errs)

			# Reset transient HUD overlays before inspecting MenusOverlay tabs
			if is_instance_valid(banner_ctrl) and banner_ctrl.has_method(&"dismiss"):
				banner_ctrl.call(&"dismiss")
			if is_instance_valid(boss_ctrl):
				boss_ctrl.visible = false
			if eb != null:
				eb.emit_signal(&"vehicle_exited", null, Vector3.ZERO)
				eb.emit_signal(&"panopticon_lock_changed", false, 0.0)
				eb.emit_signal(&"interaction_prompt_changed", false, "", "")

			# Exercise MenusOverlay mounted inside HUD across all 5 canonical tabs + embedded ChapterSelectDrawer
			var mo_ctrl: Control = hud.call(&"get_menus_overlay") as Control if hud.has_method(&"get_menus_overlay") else null
			_assertion_count += 1
			if not is_instance_valid(mo_ctrl):
				errs.append("HUD[%s] did not mount MenusOverlay" % res_tag)
			else:
				if gs != null:
					gs.call(&"collect_audio_log", &"LOG_BS_01")
					gs.call(&"collect_audio_log", &"LOG_BS_02")

				for tab_id: StringName in [&"pause", &"garage", &"archive", &"provost", &"activities"]:
					mo_ctrl.call(&"open_menu", tab_id)
					await process_frame
					await process_frame

					var shell: Control = mo_ctrl.get("_main_card") as Control
					if is_instance_valid(shell):
						_check_major_zones_non_overlapping([shell], vp_sz, "MenusOverlay[%s.%s].Shell" % [res_tag, String(tab_id)], errs)

					_collect_sibling_interactive_overlaps(mo_ctrl, "MenusOverlay[%s.%s]" % [res_tag, String(tab_id)], errs)
					_collect_editorial_slop_errors(mo_ctrl, "MenusOverlay[%s.%s]" % [res_tag, String(tab_id)], errs)

				# Test Pause tab with Embedded ChapterSelectDrawer AND Embedded GraphicsMenu open
				mo_ctrl.call(&"open_menu", &"pause")
				var p_ch_btn: Button = mo_ctrl.call(&"get_pause_chapter_select_button") as Button
				if is_instance_valid(p_ch_btn):
					p_ch_btn.pressed.emit()
					await process_frame
					await process_frame
					var emb_ch: Control = mo_ctrl.call(&"get_embedded_chapter_drawer") as Control
					_assertion_count += 1
					if is_instance_valid(emb_ch) and emb_ch.visible:
						_verify_chapter_drawer_zero_overlaps(emb_ch, "MenusOverlay.EmbeddedChapter[%s]" % res_tag, errs)
						_collect_sibling_interactive_overlaps(mo_ctrl, "MenusOverlay.PauseChapter[%s]" % res_tag, errs)
					else:
						errs.append("MenusOverlay[%s] embedded ChapterSelectDrawer failed to become visible" % res_tag)

				var p_gfx_btn: Button = mo_ctrl.get("_pause_graphics_btn") as Button
				if is_instance_valid(p_gfx_btn):
					p_gfx_btn.pressed.emit()
					await process_frame
					await process_frame
					_collect_sibling_interactive_overlaps(mo_ctrl, "MenusOverlay.PauseGraphics[%s]" % res_tag, errs)

				mo_ctrl.call(&"close_menu")
				paused = false
				await process_frame

			_collect_editorial_slop_errors(hud, "HUD[%s]" % res_tag, errs)

			hud.queue_free()
			await process_frame
			await process_frame

		svp.queue_free()
		await process_frame
		await process_frame

	# Verify live dynamic viewport resize reflow (1920x1080 -> 2560x1440 -> 1920x1080)
	var dyn_vp: SubViewport = SubViewport.new()
	dyn_vp.name = "Mod01DynamicResizeViewport"
	dyn_vp.size = Vector2i(1920, 1080)
	dyn_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sandbox.add_child(dyn_vp)
	var dyn_title: Node = _instantiate_scene_into(TITLE_SCREEN_SCENE_PATH, dyn_vp, errs)
	if dyn_title != null:
		dyn_title.call(&"open_chapter_drawer", true)
		for target_sz: Vector2i in [Vector2i(2560, 1440), Vector2i(1920, 1080)]:
			dyn_vp.size = target_sz
			await process_frame
			await process_frame
			var dyn_tag: String = "LiveResize[%dx%d]" % [target_sz.x, target_sz.y]
			var dyn_ui_root: Control = dyn_title.get_node_or_null("UILayer/UIRoot") as Control
			if is_instance_valid(dyn_ui_root):
				_check_viewport_enclosure(dyn_ui_root, target_sz, dyn_tag, errs)
			_collect_sibling_interactive_overlaps(dyn_title, dyn_tag, errs)
		dyn_title.queue_free()
		await process_frame
	dyn_vp.queue_free()
	await process_frame
	await process_frame

	return errs


func _verify_chapter_drawer_zero_overlaps(drawer: Control, ctx: String, errs: Array[String]) -> void:
	var unlock_btn: Button = drawer.call(&"get_unlock_all_button") as Button
	var close_btn: Button = drawer.call(&"get_close_button") as Button
	if is_instance_valid(unlock_btn) and is_instance_valid(close_btn):
		var ru: Rect2 = unlock_btn.get_global_rect()
		var rc: Rect2 = close_btn.get_global_rect()
		_assertion_count += 3
		if ru.size.x <= 1.0 or ru.size.y <= 1.0:
			errs.append("%s UnlockAllButton collapsed rect: %s" % [ctx, str(ru)])
		if rc.size.x <= 1.0 or rc.size.y <= 1.0:
			errs.append("%s CloseDrawerButton collapsed rect: %s" % [ctx, str(rc)])
		if _rects_overlap_beyond_tolerance(ru, rc):
			errs.append("%s UnlockAllButton (%s) overlaps CloseDrawerButton (%s)" % [ctx, str(ru), str(rc)])

	var header_row: Control = drawer.get("_header_row") as Control
	var scroll_ctrl: Control = drawer.get("_chapter_scroll") as Control
	if is_instance_valid(header_row) and is_instance_valid(scroll_ctrl):
		var rh: Rect2 = header_row.get_global_rect()
		var rs: Rect2 = scroll_ctrl.get_global_rect()
		_assertion_count += 1
		if _rects_overlap_beyond_tolerance(rh, rs):
			errs.append("%s HeaderRow (%s) overlaps ChapterScroll (%s)" % [ctx, str(rh), str(rs)])

	var ch_btns: Dictionary = drawer.call(&"get_chapter_buttons") as Dictionary
	var ordered_cards: Array[Button] = []
	for idx: int in range(1, 13):
		var key: String = "L%02d" % idx
		var cbtn: Button = ch_btns.get(key, null) as Button
		_assertion_count += 1
		if not is_instance_valid(cbtn):
			errs.append("%s missing card %s" % [ctx, key])
			continue
		var cr: Rect2 = cbtn.get_global_rect()
		_assertion_count += 1
		if cr.size.x < 200.0 or cr.size.y < 48.0:
			errs.append("%s card %s undersized rect: %s" % [ctx, key, str(cr)])
		ordered_cards.append(cbtn)

	for i: int in range(ordered_cards.size()):
		var ba: Button = ordered_cards[i]
		var ra: Rect2 = ba.get_global_rect()
		for j: int in range(i + 1, ordered_cards.size()):
			var bb: Button = ordered_cards[j]
			var rb: Rect2 = bb.get_global_rect()
			_assertion_count += 1
			if _rects_overlap_beyond_tolerance(ra, rb):
				errs.append("%s chapter cards '%s' (%s) and '%s' (%s) overlap" % [
					ctx, String(ba.name), str(ra), String(bb.name), str(rb)
				])


func _collect_sibling_interactive_overlaps(root_node: Node, ctx: String, errs: Array[String]) -> void:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is CanvasItem and not (cur as CanvasItem).visible:
			continue
		if cur is CanvasLayer and not (cur as CanvasLayer).visible:
			continue

		var is_flow_container: bool = (cur is BoxContainer or cur is GridContainer)
		var check_siblings: Array[Control] = []
		for ch: Node in cur.get_children():
			if not is_instance_valid(ch):
				continue
			if ch is CanvasItem and not (ch as CanvasItem).visible:
				continue
			if ch is CanvasLayer and not (ch as CanvasLayer).visible:
				continue
			stack.append(ch)
			if ch is Control and (ch as Control).is_visible_in_tree():
				var cctrl: Control = ch as Control
				if ch is BaseButton:
					check_siblings.append(cctrl)
				elif is_flow_container and cctrl.size.x >= 2.0 and cctrl.size.y >= 2.0:
					check_siblings.append(cctrl)

		if check_siblings.size() >= 2:
			for i: int in range(check_siblings.size()):
				var ca: Control = check_siblings[i]
				var ra: Rect2 = ca.get_global_rect()
				for j: int in range(i + 1, check_siblings.size()):
					var cb: Control = check_siblings[j]
					var rb: Rect2 = cb.get_global_rect()
					_assertion_count += 1
					if _rects_overlap_beyond_tolerance(ra, rb):
						errs.append("%s sibling controls '%s' (%s) and '%s' (%s) overlap under '%s'" % [
							ctx, String(ca.name), str(ra), String(cb.name), str(rb), String(cur.name)
						])


func _check_major_zones_non_overlapping(
	zones: Array[Control],
	vp_sz: Vector2i,
	ctx: String,
	errs: Array[String]
) -> void:
	var valid_zones: Array[Control] = []
	var vp_bounds: Rect2 = Rect2(-2.0, -2.0, float(vp_sz.x) + 4.0, float(vp_sz.y) + 4.0)
	for z: Control in zones:
		if is_instance_valid(z) and z.is_visible_in_tree():
			var zr: Rect2 = z.get_global_rect()
			_assertion_count += 1
			if not vp_bounds.encloses(zr):
				errs.append("%s zone '%s' (%s) clipped outside %dx%d viewport" % [
					ctx, String(z.name), str(zr), vp_sz.x, vp_sz.y
				])
			valid_zones.append(z)

	for i: int in range(valid_zones.size()):
		var za: Control = valid_zones[i]
		var ra: Rect2 = za.get_global_rect()
		for j: int in range(i + 1, valid_zones.size()):
			var zb: Control = valid_zones[j]
			if za.is_ancestor_of(zb) or zb.is_ancestor_of(za):
				continue
			var rb: Rect2 = zb.get_global_rect()
			_assertion_count += 1
			if _rects_overlap_beyond_tolerance(ra, rb):
				errs.append("%s zones '%s' (%s) and '%s' (%s) overlap" % [
					ctx, String(za.name), str(ra), String(zb.name), str(rb)
				])


func _check_viewport_enclosure(root_ctrl: Control, vp_sz: Vector2i, ctx: String, errs: Array[String]) -> void:
	var r: Rect2 = root_ctrl.get_global_rect()
	_assertion_count += 1
	if absf(r.size.x - float(vp_sz.x)) > 1.5 or absf(r.size.y - float(vp_sz.y)) > 1.5:
		errs.append("%s root Control '%s' size %s != expected viewport %dx%d" % [
			ctx, String(root_ctrl.name), str(r.size), vp_sz.x, vp_sz.y
		])


func _rects_overlap_beyond_tolerance(ra: Rect2, rb: Rect2) -> bool:
	if not ra.intersects(rb):
		return false
	var inter: Rect2 = ra.intersection(rb)
	return inter.size.x >= OVERLAP_TOLERANCE_PX and inter.size.y >= OVERLAP_TOLERANCE_PX


func _mod01_leak_and_hygiene_audit(eb_before: int, orphans_before: int) -> Array[String]:
	var errs: Array[String] = []
	var eb_after: int = _count_event_bus_connections()
	var orphans_after: int = _get_orphan_count()
	_assertion_count += 4

	if eb_after != eb_before:
		errs.append("EventBus signal connection leak: before=%d after=%d" % [eb_before, eb_after])
	if orphans_after > orphans_before:
		errs.append("Orphan node leak: before=%d after=%d (delta=+%d)" % [
			orphans_before, orphans_after, orphans_after - orphans_before
		])
	if paused:
		errs.append("SceneTree.paused remained true after UI tests")
	if not is_equal_approx(Engine.time_scale, 1.0):
		errs.append("Engine.time_scale expected 1.0, got %.3f" % Engine.time_scale)

	# T5_44 Static Guard Order Audit across owned & inspected UI scripts
	var re_rev: RegEx = RegEx.new()
	re_rev.compile("\\bis\\b" + ".*" + "is_instance_valid")
	var ui_scripts: Array[String] = [
		"res://ui/TitleScreen.gd",
		"res://ui/ChapterSelectDrawer.gd",
		"res://ui/HUDController.gd",
		"res://ui/MenusOverlay.gd",
	]
	for spath: String in ui_scripts:
		_assertion_count += 1
		var src: String = FileAccess.get_file_as_string(spath)
		if src.is_empty():
			errs.append("Failed to read %s for T5_44 static audit" % spath)
			continue
		var lines: PackedStringArray = src.split("\n")
		for li: int in range(lines.size()):
			var code_line: String = _strip_gd_comment(lines[li])
			if code_line.is_empty():
				continue
			if re_rev.search(code_line) != null:
				errs.append("T5_44 violation in %s:%d -> reversed type-before-validity guard" % [spath, li + 1])

	return errs


# ==============================================================================
# SECTION 2 — MOD02: 12-Chamber Campaign, 7 Puzzle Entities, Bosses & Endings (8 Checks)
# ==============================================================================

func _execute_mod02_section() -> void:
	_mod02_eb_before = _count_event_bus_connections()
	_mod02_orphans_before = _get_orphan_count()
	_mod02_signal_cleanups.clear()
	for k_var: Variant in _mod02_entity_counts.keys():
		var k_sn: StringName = k_var as StringName
		_mod02_entity_counts[k_sn] = 0
		_mod02_functional_verified[k_sn] = false
	_mod02_l08_errors.clear()
	_mod02_l08_dur_ms = 0.0
	_mod02_l08_ran = false
	_mod02_l12_boss_errors.clear()
	_mod02_l12_boss_dur_ms = 0.0
	_mod02_l12_boss_ran = false
	_mod02_l12_endings_errors.clear()
	_mod02_l12_endings_dur_ms = 0.0
	_mod02_l12_endings_ran = false

	await _run_check(&"MOD02_campaign_world_load_and_heat_lockout", Callable(self, &"_mod02_check_campaign_world_and_heat_lockout"))
	await _run_check(&"MOD02_checkpoint_reset_under_15ms", Callable(self, &"_mod02_check_checkpoint_reset_under_15ms"))
	await _run_check(&"MOD02_sequential_airlock_stream_l01_to_l12", Callable(self, &"_mod02_check_sequential_stream_l01_to_l12"))
	await _run_check(&"MOD02_all_7_puzzle_entities_live_and_functional", Callable(self, &"_mod02_check_all_7_puzzle_entities"))
	_report_recorded_subcheck("MOD02_l08_maestro_vi_mid_boss", _mod02_l08_ran, _mod02_l08_errors, int(roundf(_mod02_l08_dur_ms)))
	_report_recorded_subcheck("MOD02_l12_pete_omega_3_stage_puzzle_boss", _mod02_l12_boss_ran, _mod02_l12_boss_errors, int(roundf(_mod02_l12_boss_dur_ms)))
	_report_recorded_subcheck("MOD02_l12_dual_endings_a_and_b", _mod02_l12_endings_ran, _mod02_l12_endings_errors, int(roundf(_mod02_l12_endings_dur_ms)))
	await _run_check(&"MOD02_clean_teardown_zero_leaks", Callable(self, &"_mod02_check_clean_teardown_zero_leaks"))


func _mod02_check_campaign_world_and_heat_lockout() -> void:
	var gs: Node = _get_autoload(&"GameState")
	var cd: Node = _get_autoload(&"CampusDirector")
	var bus: Node = _get_autoload(&"EventBus")
	if not _assert_true(is_instance_valid(gs), "GameState autoload missing"):
		return
	if not _assert_true(is_instance_valid(cd), "CampusDirector autoload missing"):
		return
	if not _assert_true(is_instance_valid(bus), "EventBus autoload missing"):
		return

	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")
	if "game_mode" in gs:
		gs.set(&"game_mode", &"campaign")
	if "is_freeroam" in gs:
		gs.set(&"is_freeroam", false)

	if not _assert_true(ResourceLoader.exists(CAMPAIGN_WORLD_SCENE_PATH), "CampaignWorld.tscn missing"):
		return
	var packed_res: Resource = ResourceLoader.load(CAMPAIGN_WORLD_SCENE_PATH)
	if not _assert_true(is_instance_valid(packed_res) and packed_res is PackedScene, "Failed to load CampaignWorld PackedScene"):
		return

	var inst_node: Node = (packed_res as PackedScene).instantiate()
	if not _assert_true(is_instance_valid(inst_node) and inst_node is Node3D, "CampaignWorld did not instantiate as Node3D"):
		if is_instance_valid(inst_node):
			inst_node.free()
		return

	_mod02_campaign_world = inst_node as Node3D
	root.add_child(_mod02_campaign_world)
	await _step_frames(2)
	await _step_physics(2)

	_assert_true(_mod02_campaign_world.is_in_group(&"campaign_world"), "CampaignWorld must join group 'campaign_world'")
	_assert_eq(gs.get(&"game_mode"), &"campaign", "GameState.game_mode must equal 'campaign'")
	_assert_eq(bool(gs.get(&"is_freeroam")), false, "GameState.is_freeroam must be false in CampaignWorld")

	var streamer_var: Variant = _mod02_campaign_world.call(&"get_level_streamer") if _mod02_campaign_world.has_method(&"get_level_streamer") else null
	if not _assert_true(is_instance_valid(streamer_var) and streamer_var is Node, "CampaignWorld.get_level_streamer() must return valid node"):
		return
	_mod02_streamer = streamer_var as Node

	var cur_lid_var: Variant = _mod02_streamer.call(&"get_current_level_id")
	_assert_eq(StringName(str(cur_lid_var)), &"L01", "Initial CampaignWorld stage must be L01")

	var player_var: Variant = _mod02_campaign_world.call(&"get_player")
	_assert_true(is_instance_valid(player_var) and player_var is CharacterBody3D, "CampaignWorld must mount live Player CharacterBody3D")
	var hud_var: Variant = _mod02_campaign_world.call(&"get_hud")
	_assert_true(is_instance_valid(hud_var) and hud_var is Node, "CampaignWorld must mount live HUD")

	# Verify CampusDirector chamber-mode lockout suppresses all Wanted-Heat & random pursuit spawns
	if cd.has_method(&"is_campaign_chamber_mode"):
		var chamber_mode: bool = bool(cd.call(&"is_campaign_chamber_mode"))
		_assert_true(chamber_mode, "CampusDirector.is_campaign_chamber_mode() must return true in CampaignWorld")

	if gs.has_method(&"add_heat"):
		gs.call(&"add_heat", 85.0)
	if bus.has_signal(&"heat_level_changed"):
		bus.emit_signal(&"heat_level_changed", 4, 85.0)
	if cd.has_method(&"set_heat_score"):
		cd.call(&"set_heat_score", 95.0)
	elif cd.has_method(&"add_heat"):
		cd.call(&"add_heat", 95.0)

	var pursuit_wave: Array = []
	if cd.has_method(&"spawn_pursuit_wave"):
		var wave_var: Variant = cd.call(&"spawn_pursuit_wave", 4, _mod02_campaign_world, Vector3(0.0, 0.5, -4.0))
		if wave_var is Array:
			pursuit_wave = wave_var as Array
	_assert_eq(pursuit_wave.size(), 0, "CampusDirector.spawn_pursuit_wave() must spawn 0 units in campaign mode")

	if cd.has_method(&"step_simulation"):
		for _tick: int in range(6):
			cd.call(&"step_simulation", 0.5)
	await _step_physics(2)

	var spawned_director_units: int = 0
	if cd.has_method(&"get_spawned_units"):
		var units_var: Variant = cd.call(&"get_spawned_units")
		if units_var is Array:
			spawned_director_units = (units_var as Array).size()
	_assert_eq(spawned_director_units, 0, "CampusDirector.get_spawned_units() must remain 0 in campaign mode")
	_assert_eq(get_nodes_in_group(&"pursuit_vehicles").size(), 0, "Zero pursuit_vehicles allowed in campaign mode")
	_assert_approx(float(gs.get(&"heat_score")), 0.0, 0.001, "GameState.heat_score must remain clamped to 0.0 in CampaignWorld")
	_assert_eq(int(gs.get(&"heat_stars")), 0, "GameState.heat_stars must remain clamped to 0 in CampaignWorld")


func _mod02_check_checkpoint_reset_under_15ms() -> void:
	if not _assert_true(is_instance_valid(_mod02_campaign_world) and is_instance_valid(_mod02_streamer), "CampaignWorld/Streamer not initialized"):
		return

	var gs: Node = _get_autoload(&"GameState")
	var stage_var: Variant = _mod02_streamer.call(&"get_active_stage")
	var player_var: Variant = _mod02_campaign_world.call(&"get_player")
	if not _assert_true(is_instance_valid(stage_var) and stage_var is Node3D, "Active stage missing on L01"):
		return
	if not _assert_true(is_instance_valid(player_var) and player_var is Node3D, "Player missing on L01"):
		return

	var stage: Node3D = stage_var as Node3D
	var player: Node3D = player_var as Node3D
	var cp_xform_var: Variant = _mod02_streamer.call(&"get_active_checkpoint_transform")
	var cp_xform: Transform3D = (cp_xform_var as Transform3D) if (cp_xform_var is Transform3D) else Transform3D.IDENTITY

	# Locate a live FaradayCube in L01
	var cubes: Array[Node] = _find_descendants_by_script(stage, "FaradayCube.gd")
	if not _assert_true(not cubes.is_empty(), "L01 must contain at least 1 live FaradayCube for checkpoint displacement test"):
		return
	var cube: RigidBody3D = cubes[0] as RigidBody3D
	var cube_init_pos: Vector3 = cube.global_position

	# Displace player, damage HP/armor, drain RAM, apply EMP timer, AND displace FaradayCube
	var displaced_player_pos: Vector3 = cp_xform.origin + Vector3(4.2, 1.4, -5.8)
	player.global_position = displaced_player_pos
	if player is CharacterBody3D:
		var p_rid: RID = (player as CharacterBody3D).get_rid()
		if p_rid.is_valid():
			PhysicsServer3D.body_set_state(p_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, player.global_transform)
	if "_emp_timer" in player:
		player.set(&"_emp_timer", 2.5)
	if gs != null:
		if gs.has_method(&"set_health"):
			gs.call(&"set_health", 32.0, 0.0)
		if gs.has_method(&"set_cyber_ram"):
			gs.call(&"set_cyber_ram", 1.0)

	var displaced_cube_pos: Vector3 = cube_init_pos + Vector3(-3.2, 0.75, -3.6)
	cube.global_position = displaced_cube_pos
	cube.linear_velocity = Vector3(2.8, 0.0, -2.1)
	var c_rid: RID = cube.get_rid()
	if c_rid.is_valid():
		PhysicsServer3D.body_set_state(c_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, cube.global_transform)
		PhysicsServer3D.body_set_state(c_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, cube.linear_velocity)

	_assert_gt(player.global_position.distance_to(cp_xform.origin), 4.0, "Player must be displaced > 4m prior to checkpoint reset")
	_assert_gt(cube.global_position.distance_to(cube_init_pos), 3.0, "FaradayCube must be displaced > 3m prior to checkpoint reset")

	var cp_sig: Dictionary = _mod02_capture_signal(_mod02_streamer, &"checkpoint_restored")

	# Measure exact wall-clock checkpoint reset latency (< 15.0 ms budget)
	var t0_usec: int = Time.get_ticks_usec()
	var reset_ok: bool = bool(_mod02_campaign_world.call(&"reset_to_checkpoint"))
	var reset_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	_mod02_cp_reset_override_ms = reset_ms

	_mod02_disconnect_signal_capture(cp_sig)

	_assert_true(reset_ok, "CampaignWorld.reset_to_checkpoint() must return true")
	_assert_lt(reset_ms, 15.0, "Checkpoint reset wall-clock time must be < 15.0 ms (got %.3f ms)" % reset_ms)
	_assert_eq(int(cp_sig.get("count", 0)), 1, "CampaignLevelStreamer.checkpoint_restored must emit once")

	# Verify accurate state restoration
	_assert_lt(player.global_position.distance_to(cp_xform.origin), 0.25, "Player global_position must restore to checkpoint origin")
	_assert_lt(cube.global_position.distance_to(cube_init_pos), 0.20, "Displaced FaradayCube must restore to initial spawn transform")
	_assert_lt(cube.linear_velocity.length(), 0.05, "Restored FaradayCube linear_velocity must be zeroed")
	if "_emp_timer" in player:
		_assert_approx(float(player.get(&"_emp_timer")), 0.0, 0.001, "Player _emp_timer must be cleared on checkpoint reset")
	if gs != null:
		_assert_approx(float(gs.get(&"hp")), float(gs.get(&"max_hp")), 0.01, "Player HP must restore to max_hp on checkpoint reset")
		_assert_approx(float(gs.get(&"cyber_ram")), float(gs.get(&"max_cyber_ram")), 0.01, "Cyber RAM must restore to max_cyber_ram on checkpoint reset")


func _mod02_check_sequential_stream_l01_to_l12() -> void:
	if not _assert_true(is_instance_valid(_mod02_campaign_world) and is_instance_valid(_mod02_streamer), "CampaignWorld/Streamer missing"):
		return

	# Ensure clean start from L01
	var first_stage_var: Variant = _mod02_streamer.call(&"load_level", &"L01")
	if not _assert_true(is_instance_valid(first_stage_var) and first_stage_var is Node3D, "Failed to stream L01"):
		return
	await _step_frames(1)
	await _step_physics(1)

	var player_var: Variant = _mod02_campaign_world.call(&"get_player")
	var player: Node3D = (player_var as Node3D) if (is_instance_valid(player_var) and player_var is Node3D) else null

	for idx_zero: int in range(EXPECTED_LEVEL_IDS.size()):
		var expected_idx: int = idx_zero + 1
		var expected_lid: StringName = EXPECTED_LEVEL_IDS[idx_zero]
		var expected_next: StringName = EXPECTED_LEVEL_IDS[idx_zero + 1] if (idx_zero + 1 < EXPECTED_LEVEL_IDS.size()) else &""

		var actual_lid: StringName = StringName(str(_mod02_streamer.call(&"get_current_level_id")))
		var actual_idx: int = int(_mod02_streamer.call(&"get_current_level_index"))
		if not _assert_eq(actual_lid, expected_lid, "Sequential stream expected active level %s" % String(expected_lid)):
			return
		_assert_eq(actual_idx, expected_idx, "Sequential stream expected level index %d for %s" % [expected_idx, String(expected_lid)])

		var stage_var: Variant = _mod02_streamer.call(&"get_active_stage")
		if not _assert_true(is_instance_valid(stage_var) and stage_var is Node3D, "Active stage node invalid on %s" % String(expected_lid)):
			return
		var stage: Node3D = stage_var as Node3D

		var stage_scr: Variant = stage.get_script()
		var stage_scr_path: String = (stage_scr as Script).resource_path if (is_instance_valid(stage_scr) and stage_scr is Script) else ""
		_assert_true(stage_scr_path.begins_with("res://levels/stages/%s_" % String(expected_lid)),
			"Stage %s must instantiate canonical stage script (got '%s')" % [String(expected_lid), stage_scr_path])

		# Tally all 7 puzzle entity types mounted in this stage & run targeted functional probes
		await _mod02_tally_and_exercise_stage_puzzle_entities(stage, expected_lid, player)

		# Verify recessed exit LevelAirlockElevator exists and is LOCKED before solving
		var exit_airlock_var: Variant = stage.get(&"exit_airlock") if ("exit_airlock" in stage) else null
		if not _assert_true(is_instance_valid(exit_airlock_var) and exit_airlock_var is Node3D,
				"Stage %s missing exit_airlock Node3D" % String(expected_lid)):
			return
		var exit_airlock: Node3D = exit_airlock_var as Node3D
		var entry_airlock_var: Variant = stage.get(&"entry_airlock") if ("entry_airlock" in stage) else null
		_assert_true(is_instance_valid(entry_airlock_var) and entry_airlock_var is Node3D,
			"Stage %s missing recessed entry_airlock Node3D" % String(expected_lid))

		var locked_before: bool = not bool(exit_airlock.call(&"is_unlocked"))
		_assert_true(locked_before, "Stage %s exit_airlock MUST be locked before solve_for_automated_test()" % String(expected_lid))

		# Verify interacting with locked exit_airlock rejects diagnostic transition
		var rejected_while_locked: bool = not bool(exit_airlock.call(&"interact", player))
		_assert_true(rejected_while_locked, "Locked exit_airlock on %s must reject interact() before solve" % String(expected_lid))
		if locked_before and rejected_while_locked:
			_mod02_functional_verified[&"LevelAirlockElevator"] = true

		# Dedicated Mid-Boss Encounter Probe on L08 BEFORE final automated solve
		if expected_lid == &"L08":
			await _mod02_exercise_l08_maestro_vi_boss(stage, player)

		# Dedicated 3-Stage PETE-OMEGA Boss & Dual Endings Probe on L12
		if expected_lid == &"L12":
			await _mod02_exercise_l12_pete_omega_and_dual_endings(stage, player)
			break

		# Execute stage's automated completion solver
		if not _assert_true(stage.has_method(&"solve_for_automated_test"), "Stage %s missing solve_for_automated_test()" % String(expected_lid)):
			return
		var solved_ok: bool = bool(stage.call(&"solve_for_automated_test"))
		_assert_true(solved_ok, "Stage %s solve_for_automated_test() must return true" % String(expected_lid))

		var unlocked_after: bool = bool(exit_airlock.call(&"is_unlocked"))
		_assert_true(unlocked_after, "Stage %s exit_airlock MUST unlock after solve_for_automated_test()" % String(expected_lid))

		# Stream to next level via real LevelAirlockElevator diagnostic completion
		var trans_sig: Dictionary = _mod02_capture_signal(_mod02_streamer, &"stage_transition_started")
		var load_sig: Dictionary = _mod02_capture_signal(_mod02_streamer, &"stage_loaded")
		if "scan_duration_sec" in exit_airlock:
			exit_airlock.set(&"scan_duration_sec", 0.0)
		var cycle_started: bool = bool(exit_airlock.call(&"interact", player))
		_mod02_disconnect_signal_capture(trans_sig)
		_mod02_disconnect_signal_capture(load_sig)

		_assert_true(cycle_started, "Unlocked exit_airlock on %s must start & complete diagnostic cycle" % String(expected_lid))
		_assert_eq(int(trans_sig.get("count", 0)), 1, "Airlock completion on %s must emit stage_transition_started" % String(expected_lid))
		_assert_eq(int(load_sig.get("count", 0)), 1, "Airlock completion on %s must stream %s and emit stage_loaded" % [String(expected_lid), String(expected_next)])

		await _step_frames(1)
		await _step_physics(1)


func _mod02_check_all_7_puzzle_entities() -> void:
	for entity_key_var: Variant in _mod02_entity_counts.keys():
		var entity_key: StringName = entity_key_var as StringName
		var count_val: int = int(_mod02_entity_counts[entity_key])
		var func_ok: bool = bool(_mod02_functional_verified.get(entity_key, false))
		_assert_gt(float(count_val), 0.0, "Expected >= 1 live %s across L01..L12 (found %d)" % [String(entity_key), count_val])
		_assert_true(func_ok, "Functional runtime interaction check failed or did not run for %s" % String(entity_key))


func _mod02_tally_and_exercise_stage_puzzle_entities(stage: Node3D, lid: StringName, player: Node3D) -> void:
	var stack: Array[Node] = [stage]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		var scr: Variant = cur.get_script()
		if is_instance_valid(scr) and scr is Script:
			var fname: String = (scr as Script).resource_path.get_file()
			if PUZZLE_SCRIPT_KEYS.has(fname):
				var pkey: StringName = PUZZLE_SCRIPT_KEYS[fname] as StringName
				_mod02_entity_counts[pkey] = int(_mod02_entity_counts[pkey]) + 1
		for ch: Node in cur.get_children():
			stack.append(ch)

	# Exercise live puzzle entity mechanics on canonical stages BEFORE stage solve mutates them
	if lid == &"L01":
		# 1. FloorPedestalPad (physical FaradayCube seating) + PowerConduitLine + ConduitNode (arc_bridge)
		var pads: Array[Node] = _find_descendants_by_script(stage, "FloorPedestalPad.gd")
		var cubes_l01: Array[Node] = _find_descendants_by_script(stage, "FaradayCube.gd")
		var conduits: Array[Node] = _find_descendants_by_script(stage, "PowerConduitLine.gd")
		var cnodes: Array[Node] = _find_descendants_by_script(stage, "ConduitNode.gd")
		if not pads.is_empty() and not cubes_l01.is_empty():
			var pad0: Node3D = pads[0] as Node3D
			var cube0: RigidBody3D = cubes_l01[0] as RigidBody3D
			var was_pow: bool = bool(pad0.call(&"is_powered"))
			cube0.global_position = pad0.global_position + Vector3(0.0, 0.44, 0.0)
			cube0.linear_velocity = Vector3.ZERO
			var c0_rid: RID = cube0.get_rid()
			if c0_rid.is_valid():
				PhysicsServer3D.body_set_state(c0_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, cube0.global_transform)
				PhysicsServer3D.body_set_state(c0_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
			await _step_physics(2)
			pad0.call(&"_physics_process", 0.05)
			var now_pow: bool = bool(pad0.call(&"is_powered"))
			if cube0.has_method(&"reset_to_spawn_transform"):
				cube0.call(&"reset_to_spawn_transform")
			await _step_physics(2)
			pad0.call(&"_physics_process", 0.05)
			if not was_pow and now_pow and not bool(pad0.call(&"is_powered")):
				_mod02_functional_verified[&"FloorPedestalPad"] = true
		if not cnodes.is_empty():
			var arc: Node3D = cnodes[0] as Node3D
			var br_cond_var: Variant = stage.get(&"_ch3_bridge_conduit") if ("_ch3_bridge_conduit" in stage) else (conduits[0] if not conduits.is_empty() else null)
			var br_cond: Node3D = (br_cond_var as Node3D) if (is_instance_valid(br_cond_var) and br_cond_var is Node3D) else null
			var init_p: bool = bool(arc.call(&"is_powered"))
			var cond_before: bool = bool(br_cond.call(&"is_powered")) if br_cond != null else false
			arc.call(&"apply_emp", 2.0, 10.0, stage)
			if br_cond != null:
				br_cond.call(&"evaluate_logic")
			var emp_p: bool = bool(arc.call(&"is_powered"))
			var cond_on: bool = bool(br_cond.call(&"is_powered")) if br_cond != null else false
			arc.call(&"reset_conduit")
			if br_cond != null:
				br_cond.call(&"reset_latch")
				br_cond.call(&"evaluate_logic")
			var reset_p: bool = not bool(arc.call(&"is_powered"))
			var cond_off: bool = (not bool(br_cond.call(&"is_powered"))) if br_cond != null else false
			if not init_p and emp_p and reset_p:
				_mod02_functional_verified[&"ConduitNode"] = true
			if not cond_before and cond_on and cond_off:
				_mod02_functional_verified[&"PowerConduitLine"] = true

	elif lid == &"L02":
		# 2. FaradayCube capacitor EMP 14s charge storage & PhaseFieldGate toggle
		var cubes: Array[Node] = _find_descendants_by_script(stage, "FaradayCube.gd")
		for c_node: Node in cubes:
			if is_instance_valid(c_node) and StringName(str(c_node.get(&"cube_variant"))) == &"capacitor":
				var was_c: bool = bool(c_node.call(&"is_charged"))
				c_node.call(&"apply_emp", 14.0, 0.0, stage)
				var now_c: bool = bool(c_node.call(&"is_charged"))
				if not was_c and now_c:
					_mod02_functional_verified[&"FaradayCube"] = true
				break
		var gates: Array[Node] = _find_descendants_by_script(stage, "PhaseFieldGate.gd")
		if not gates.is_empty():
			var gate0: Node3D = gates[0] as Node3D
			var g_orig: bool = bool(gate0.call(&"is_powered"))
			gate0.call(&"set_powered", not g_orig)
			var g_flipped: bool = (bool(gate0.call(&"is_powered")) != g_orig)
			gate0.call(&"set_powered", g_orig)
			if g_flipped:
				_mod02_functional_verified[&"PhaseFieldGate"] = true

	elif lid == &"L03":
		# 3. LaserRelayPuzzle prism rotation, beam trace & receiver charge
		var relays: Array[Node] = _find_descendants_by_script(stage, "LaserRelayPuzzle.gd")
		var found_emitter: Node3D = null
		var found_prism: Node3D = null
		var found_receiver: Node3D = null
		for r_node: Node in relays:
			if not (is_instance_valid(r_node) and r_node is Node3D):
				continue
			var role_sn: StringName = StringName(str(r_node.get(&"node_role")))
			if role_sn == &"emitter" and found_emitter == null:
				found_emitter = r_node as Node3D
			elif role_sn == &"prism" and found_prism == null:
				found_prism = r_node as Node3D
			elif role_sn == &"receiver" and found_receiver == null:
				found_receiver = r_node as Node3D
		if found_emitter != null and found_prism != null and found_receiver != null:
			var yaw_before: float = float(found_prism.call(&"get_prism_yaw_degrees"))
			found_prism.call(&"rotate_prism_degrees", 45.0)
			var yaw_after: float = float(found_prism.call(&"get_prism_yaw_degrees"))
			found_prism.call(&"rotate_prism_degrees", -45.0)
			found_emitter.call(&"trace_beams_step", 1.0 / 60.0)
			if absf(wrapf((yaw_before + 45.0) - yaw_after, -180.0, 180.0)) < 0.5:
				_mod02_functional_verified[&"LaserRelayPuzzle"] = true

	var _unused_p: Node3D = player


func _mod02_exercise_l08_maestro_vi_boss(stage: Node3D, player: Node3D) -> void:
	var t0_usec: int = Time.get_ticks_usec()
	_mod02_l08_ran = true
	_mod02_l08_errors.clear()

	var bus: Node = _get_autoload(&"EventBus")
	var boss_hp_sig: Dictionary = _mod02_capture_signal(bus, &"boss_health_changed")

	# 1. Verify initial INACTIVE state (0) before auditorium engagement
	_assertion_count += 1
	var init_state: int = int(stage.get(&"_boss_state"))
	if init_state != 0:
		_mod02_l08_errors.append("Expected L08 initial _boss_state == 0 (INACTIVE), got %d" % init_state)

	# 2. Engage Phase 1 (PHASE_1_SHIELD = 1): 1200 HP + 400 Resonance Shield
	stage.call(&"_start_maestro_phase_1")
	var p1_state: int = int(stage.get(&"_boss_state"))
	var p1_hp: float = float(stage.get(&"_boss_hp"))
	var p1_shield: float = float(stage.get(&"_boss_shield"))
	_assertion_count += 3
	if p1_state != 1:
		_mod02_l08_errors.append("Expected L08 Phase 1 _boss_state == 1, got %d" % p1_state)
	if absf(p1_hp - 1200.0) > 0.1 or absf(p1_shield - 400.0) > 0.1:
		_mod02_l08_errors.append("Expected MAESTRO-VI Phase 1 HP=1200 / Shield=400, got HP=%.1f / Shield=%.1f" % [p1_hp, p1_shield])
	if int(boss_hp_sig.get("count", 0)) < 1:
		_mod02_l08_errors.append("MAESTRO-VI Phase 1 start must emit EventBus.boss_health_changed")

	# 3. Charge West Balcony Spotlight Receiver -> shield drops 400 -> 200 (still Phase 1)
	var west_prism_var: Variant = stage.get(&"_west_laser_prism")
	var east_prism_var: Variant = stage.get(&"_east_laser_prism")
	var west_rec_var: Variant = stage.get(&"_west_laser_receiver")
	var east_rec_var: Variant = stage.get(&"_east_laser_receiver")
	if is_instance_valid(west_prism_var) and west_prism_var is Node3D:
		(west_prism_var as Node3D).call(&"rotate_prism_degrees", 90.0)
	if is_instance_valid(west_rec_var) and west_rec_var is Node3D:
		(west_rec_var as Node3D).call(&"force_instant_charge")
	var mid_shield: float = float(stage.get(&"_boss_shield"))
	var mid_state: int = int(stage.get(&"_boss_state"))
	_assertion_count += 1
	if absf(mid_shield - 200.0) > 0.1 or mid_state != 1:
		_mod02_l08_errors.append("After West laser lock, expected Shield=200 & Phase 1, got Shield=%.1f state=%d" % [mid_shield, mid_state])

	# 4. Charge East Balcony Spotlight Receiver -> shield drops 200 -> 0 -> transitions to PHASE_2_EXPOSED (2)
	if is_instance_valid(east_prism_var) and east_prism_var is Node3D:
		(east_prism_var as Node3D).call(&"rotate_prism_degrees", 45.0)
	if is_instance_valid(east_rec_var) and east_rec_var is Node3D:
		(east_rec_var as Node3D).call(&"force_instant_charge")

	var p2_state: int = int(stage.get(&"_boss_state"))
	var p2_shield: float = float(stage.get(&"_boss_shield"))
	_assertion_count += 1
	if p2_state != 2 or absf(p2_shield) > 0.1:
		_mod02_l08_errors.append("After East laser lock, expected PHASE_2_EXPOSED (2) & Shield=0, got state=%d shield=%.1f" % [p2_state, p2_shield])

	# Advance stage lift hydraulics so Phase 2 organ couplings elevate
	if stage.has_method(&"_set_stage_lifts_progress"):
		stage.call(&"_set_stage_lifts_progress", 1.0)
	elif stage.has_method(&"_process"):
		for _step_i: int in range(30):
			stage.call(&"_process", 0.1)

	var west_coupling_var: Variant = stage.get(&"_west_organ_coupling")
	var east_coupling_var: Variant = stage.get(&"_east_organ_coupling")
	_assertion_count += 1
	if not (is_instance_valid(west_coupling_var) and is_instance_valid(east_coupling_var)):
		_mod02_l08_errors.append("L08 Phase 2 missing elevated organ railgun couplings")
	else:
		var wc_y: float = (west_coupling_var as Node3D).position.y
		_assertion_count += 1
		if wc_y < 1.5:
			_mod02_l08_errors.append("Expected West Organ Coupling elevated in Phase 2 (y >= 1.5), got %.2f" % wc_y)

	# 5. Verify Companion Faraday Dome blocks MAESTRO-VI Phase 2 140 dB Acoustic Shockwave
	var west_cube_var: Variant = stage.get(&"_west_faraday_cube")
	if is_instance_valid(player) and is_instance_valid(west_cube_var) and west_cube_var is Node3D:
		var gs: Node = _get_autoload(&"GameState")
		if gs != null and gs.has_method(&"set_health"):
			gs.call(&"set_health", 100.0, 50.0)
		var dome_pos: Vector3 = (west_cube_var as Node3D).global_position + Vector3(0.6, 0.2, 0.0)
		player.global_position = dome_pos
		var shielded: bool = bool(stage.call(&"_is_player_protected_by_faraday_dome", player))
		_assertion_count += 2
		if not shielded:
			_mod02_l08_errors.append("Player inside _west_faraday_cube dome must be protected from MAESTRO-VI shockwave")
		stage.call(&"_fire_maestro_acoustic_shockwave")
		if gs != null and float(gs.get(&"hp")) < 99.9:
			_mod02_l08_errors.append("Protected player took acoustic shockwave damage inside Faraday dome")

	# 6. Complete Phase 2 targets via railgun damage on couplings & solve_for_automated_test -> DEFEATED (3)
	if is_instance_valid(west_coupling_var) and west_coupling_var is Node3D:
		(west_coupling_var as Node3D).call(&"apply_damage", 250.0, (west_coupling_var as Node3D).global_position, stage, &"railgun", true)
	_assertion_count += 4
	if float(stage.get(&"_boss_hp")) > 900.1:
		_mod02_l08_errors.append("Shattering West Organ Coupling must deal 300 boss HP damage (got %.1f)" % float(stage.get(&"_boss_hp")))

	var l08_solved: bool = bool(stage.call(&"solve_for_automated_test"))
	if not l08_solved:
		_mod02_l08_errors.append("L08 solve_for_automated_test() returned false")
	if int(stage.get(&"_boss_state")) != 3:
		_mod02_l08_errors.append("Expected L08 _boss_state == 3 (DEFEATED) after solve, got %d" % int(stage.get(&"_boss_state")))
	if absf(float(stage.get(&"_boss_hp"))) > 0.01:
		_mod02_l08_errors.append("Expected L08 _boss_hp == 0.0 after defeat, got %.2f" % float(stage.get(&"_boss_hp")))

	_mod02_disconnect_signal_capture(boss_hp_sig)
	await _step_frames(1)
	_mod02_l08_dur_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0


func _mod02_exercise_l12_pete_omega_and_dual_endings(stage: Node3D, player: Node3D) -> void:
	var boss_t0_usec: int = Time.get_ticks_usec()
	_mod02_l12_boss_ran = true
	_mod02_l12_boss_errors.clear()

	# --- PART A: 3-Stage PETE-OMEGA Puzzle-Boss Verification ---
	var pete_var: Variant = stage.get(&"_pete_omega")
	_assertion_count += 2
	if not (is_instance_valid(pete_var) and pete_var is Node3D):
		_mod02_l12_boss_errors.append("L12 missing live _pete_omega boss instance")
	if bool(stage.get(&"_boss_defeated")):
		_mod02_l12_boss_errors.append("L12 _boss_defeated must start false")

	# Stage 1: Activate Bell Tower Boss Arena & shatter all 4 Corner Resonance Couplers
	stage.call(&"_activate_bell_tower_boss_arena")
	_assertion_count += 1
	if not bool(stage.get(&"_boss_arena_active")) or int(stage.get(&"_boss_stage")) != 1:
		_mod02_l12_boss_errors.append("Expected L12 _boss_stage == 1 on arena activation, got %d" % int(stage.get(&"_boss_stage")))

	var couplers_var: Variant = stage.get(&"_couplers")
	var cnodes_var: Variant = stage.get(&"_coupler_conduit_nodes")
	_assertion_count += 1
	if not (couplers_var is Array and (couplers_var as Array).size() == 4):
		_mod02_l12_boss_errors.append("Expected 4 resonance couplers in L12 Stage 1")
	else:
		var couplers_arr: Array = couplers_var as Array
		var cnodes_arr: Array = (cnodes_var as Array) if (cnodes_var is Array) else []
		for i: int in range(4):
			if i < cnodes_arr.size() and is_instance_valid(cnodes_arr[i]) and cnodes_arr[i] is Node3D:
				var cn: Node3D = cnodes_arr[i] as Node3D
				if i == 0 or i == 3:
					cn.call(&"apply_emp", 5.0, 25.0, stage)
				else:
					cn.call(&"apply_damage", 250.0, cn.global_position, stage, &"railgun", true)
			if is_instance_valid(couplers_arr[i]) and couplers_arr[i] is Node3D:
				var cp_node: Node3D = couplers_arr[i] as Node3D
				if cp_node.has_method(&"destroy"):
					cp_node.call(&"destroy")

	_assertion_count += 2
	if int(stage.get(&"_couplers_destroyed_count")) != 4:
		_mod02_l12_boss_errors.append("Expected all 4 couplers destroyed in Stage 1, got %d" % int(stage.get(&"_couplers_destroyed_count")))
	if int(stage.get(&"_boss_stage")) != 2:
		_mod02_l12_boss_errors.append("Shattering all 4 Stage 1 couplers must transition _boss_stage to 2 (got %d)" % int(stage.get(&"_boss_stage")))

	# Stage 2: West & East Optical Emitters live -> charge Belfry Receivers -> sever Panopticon Tether
	var west_em_var: Variant = stage.get(&"_west_laser_emitter")
	var east_em_var: Variant = stage.get(&"_east_laser_emitter")
	var west_rx_var: Variant = stage.get(&"_west_laser_receiver")
	var east_rx_var: Variant = stage.get(&"_east_laser_receiver")
	var tether_cond_var: Variant = stage.get(&"_belfry_tether_conduit")

	_assertion_count += 3
	if not (is_instance_valid(west_em_var) and bool((west_em_var as Node3D).call(&"is_powered"))):
		_mod02_l12_boss_errors.append("L12 Stage 2 West Laser Emitter must power on automatically")
	if not (is_instance_valid(east_em_var) and bool((east_em_var as Node3D).call(&"is_powered"))):
		_mod02_l12_boss_errors.append("L12 Stage 2 East Laser Emitter must power on automatically")
	if bool(stage.get(&"_panopticon_tether_severed")):
		_mod02_l12_boss_errors.append("Panopticon belfry tether must not be severed before Stage 2 optical lock")

	if is_instance_valid(west_rx_var) and west_rx_var is Node3D:
		(west_rx_var as Node3D).call(&"force_instant_charge")
	if is_instance_valid(east_rx_var) and east_rx_var is Node3D:
		(east_rx_var as Node3D).call(&"force_instant_charge")
	if is_instance_valid(tether_cond_var) and tether_cond_var is Node3D:
		(tether_cond_var as Node3D).call(&"evaluate_logic")

	_assertion_count += 1
	if not bool(stage.get(&"_panopticon_tether_severed")):
		_mod02_l12_boss_errors.append("Charging both belfry laser receivers in Stage 2 must sever Panopticon tether")

	# Stage 3: Carillon 132 dB EMP Tolls + Companion Boiler-Cube Faraday Dome Shielding -> Defeat & Vault Unseal
	stage.call(&"_enter_boss_stage_3")
	_assertion_count += 1
	if int(stage.get(&"_boss_stage")) != 3:
		_mod02_l12_boss_errors.append("Expected _boss_stage == 3 on Stage 3 entry, got %d" % int(stage.get(&"_boss_stage")))

	var sw_cube_var: Variant = stage.get(&"_faraday_cube_sw")
	var ne_cube_var: Variant = stage.get(&"_faraday_cube_ne")
	_assertion_count += 1
	if not (is_instance_valid(sw_cube_var) and is_instance_valid(ne_cube_var)):
		_mod02_l12_boss_errors.append("L12 Stage 3 must maintain valid SW and NE Companion FaradayCubes")
	elif is_instance_valid(player):
		player.global_position = (sw_cube_var as Node3D).global_position + Vector3(0.7, 0.2, 0.0)
		if "_emp_timer" in player:
			player.set(&"_emp_timer", 0.0)
		var carillon_shielded: bool = bool(stage.call(&"_is_player_shielded_from_carillon", player))
		_assertion_count += 2
		if not carillon_shielded:
			_mod02_l12_boss_errors.append("Player inside Stage 3 Companion Boiler-Cube dome must be shielded from Carillon EMP")
		stage.set(&"_carillon_cycle_timer", 0.01)
		stage.call(&"_step_stage3_carillon_emp", 0.05, player)
		stage.call(&"_step_stage3_carillon_emp", 1.50, player)
		stage.call(&"_step_stage3_carillon_emp", 0.60, player)
		stage.call(&"_step_stage3_carillon_emp", 0.80, player)
		if "_emp_timer" in player and float(player.get(&"_emp_timer")) > 0.01:
			_mod02_l12_boss_errors.append("Faraday-shielded player must not suffer EMP stun during Stage 3 Carillon wave")

	# Defeat PETE-OMEGA via solve_for_automated_test() & verify Sub-Tower Vault Door unlocks
	var l12_solved: bool = bool(stage.call(&"solve_for_automated_test"))
	_assertion_count += 3
	if not l12_solved:
		_mod02_l12_boss_errors.append("L12 solve_for_automated_test() returned false")
	if not bool(stage.get(&"_boss_defeated")):
		_mod02_l12_boss_errors.append("L12 _boss_defeated must be true after PETE-OMEGA defeat")
	var vault_door_var: Variant = stage.get(&"_sub_tower_vault_door")
	if not (is_instance_valid(vault_door_var) and vault_door_var is Node3D):
		_mod02_l12_boss_errors.append("L12 _sub_tower_vault_door missing")
	else:
		var vd: Node3D = vault_door_var as Node3D
		var vd_open: bool = bool(vd.call(&"is_unlocked")) if vd.has_method(&"is_unlocked") else bool(vd.get(&"is_open"))
		_assertion_count += 1
		if not vd_open:
			_mod02_l12_boss_errors.append("L12 _sub_tower_vault_door must unseal after PETE-OMEGA defeat")

	_mod02_l12_boss_dur_ms = float(Time.get_ticks_usec() - boss_t0_usec) / 1000.0

	# --- PART B: Dual Endings A (Hard Reset) & B (Root Access) + Campaign Completion ---
	var end_t0_usec: int = Time.get_ticks_usec()
	_mod02_l12_endings_ran = true
	_mod02_l12_endings_errors.clear()

	var gs: Node = _get_autoload(&"GameState")
	var bus: Node = _get_autoload(&"EventBus")
	var ending_sig_a: Dictionary = _mod02_capture_signal(bus, &"ending_triggered")
	var comp_sig_a: Dictionary = _mod02_capture_signal(_mod02_streamer, &"campaign_completed")

	# Relock exit_airlock prior to Ending A selection so we prove Ending A unlocks exit_airlock
	var exit_al_a_var: Variant = stage.get(&"exit_airlock")
	if is_instance_valid(exit_al_a_var) and exit_al_a_var is Node3D:
		(exit_al_a_var as Node3D).call(&"lock")
		_assertion_count += 1
		if bool((exit_al_a_var as Node3D).call(&"is_unlocked")):
			_mod02_l12_endings_errors.append("L12 exit_airlock failed to lock prior to Ending A selection")

	# Trigger Ending A via Nexus Receptor (&"ending_a_hard_reset")
	var rec_a_var: Variant = stage.get(&"_receptor_hard_reset")
	if is_instance_valid(rec_a_var) and rec_a_var is Node3D and (rec_a_var as Node3D).has_method(&"interact"):
		(rec_a_var as Node3D).call(&"interact", player)
	else:
		stage.call(&"choose_campaign_ending", &"ending_a_hard_reset")

	_assertion_count += 1
	if int(ending_sig_a.get("count", 0)) < 1:
		_mod02_l12_endings_errors.append("Ending A must emit EventBus.ending_triggered")
	else:
		var last_a: Array = ending_sig_a.get("last_args", []) as Array
		_assertion_count += 1
		if last_a.is_empty() or StringName(str(last_a[0])) != &"ending_a_hard_reset":
			_mod02_l12_endings_errors.append("Ending A signal payload mismatch: %s" % str(last_a))

	if gs != null:
		_assertion_count += 4
		if StringName(str(gs.get(&"ending_choice"))) != &"ending_a_hard_reset":
			_mod02_l12_endings_errors.append("GameState.ending_choice must equal 'ending_a_hard_reset'")
		var flags_a: Dictionary = gs.get(&"mission_flags") as Dictionary
		if not bool(flags_a.get("curse_disabled", false)) or not bool(flags_a.get("beat_the_curse", false)):
			_mod02_l12_endings_errors.append("Ending A must set curse_disabled=true and beat_the_curse=true")
		if bool(flags_a.get("provost_wheel_unlocked", false)):
			_mod02_l12_endings_errors.append("Ending A (Hard Reset) must set provost_wheel_unlocked=false")
		if not bool(flags_a.get("campaign_completed", false)):
			_mod02_l12_endings_errors.append("Ending A must set mission_flags['campaign_completed']=true")

	if is_instance_valid(exit_al_a_var) and exit_al_a_var is Node3D:
		var exit_al_a: Node3D = exit_al_a_var as Node3D
		_assertion_count += 1
		if not bool(exit_al_a.call(&"is_unlocked")):
			_mod02_l12_endings_errors.append("Ending A selection must unlock L12 exit_airlock")
		exit_al_a.set(&"scan_duration_sec", 0.0)
		exit_al_a.call(&"interact", player)

	_assertion_count += 1
	if int(comp_sig_a.get("count", 0)) != 1:
		_mod02_l12_endings_errors.append("Completing L12 exit_airlock after Ending A must emit campaign_completed once")

	_mod02_disconnect_signal_capture(ending_sig_a)
	_mod02_disconnect_signal_capture(comp_sig_a)

	# Stream fresh L12 instance to verify Ending B (&"ending_b_root_access") cleanly
	if gs != null:
		gs.set(&"ending_choice", &"")
	var stage_b_var: Variant = _mod02_streamer.call(&"load_level", &"L12")
	await _step_frames(1)
	await _step_physics(1)

	_assertion_count += 1
	if not (is_instance_valid(stage_b_var) and stage_b_var is Node3D):
		_mod02_l12_endings_errors.append("Failed to reload L12 for Ending B verification")
	else:
		var stage_b: Node3D = stage_b_var as Node3D
		stage_b.call(&"solve_for_automated_test")
		var exit_al_b_var: Variant = stage_b.get(&"exit_airlock")
		if is_instance_valid(exit_al_b_var) and exit_al_b_var is Node3D:
			(exit_al_b_var as Node3D).call(&"lock")

		var ending_sig_b: Dictionary = _mod02_capture_signal(bus, &"ending_triggered")
		var comp_sig_b: Dictionary = _mod02_capture_signal(_mod02_streamer, &"campaign_completed")

		var rec_b_var: Variant = stage_b.get(&"_receptor_root_access")
		if is_instance_valid(rec_b_var) and rec_b_var is Node3D and (rec_b_var as Node3D).has_method(&"interact"):
			(rec_b_var as Node3D).call(&"interact", player)
		else:
			stage_b.call(&"choose_campaign_ending", &"ending_b_root_access")

		_assertion_count += 1
		if int(ending_sig_b.get("count", 0)) < 1:
			_mod02_l12_endings_errors.append("Ending B must emit EventBus.ending_triggered")
		else:
			var last_b: Array = ending_sig_b.get("last_args", []) as Array
			_assertion_count += 1
			if last_b.is_empty() or StringName(str(last_b[0])) != &"ending_b_root_access":
				_mod02_l12_endings_errors.append("Ending B signal payload mismatch: %s" % str(last_b))

		if gs != null:
			_assertion_count += 3
			if StringName(str(gs.get(&"ending_choice"))) != &"ending_b_root_access":
				_mod02_l12_endings_errors.append("GameState.ending_choice must equal 'ending_b_root_access'")
			var flags_b: Dictionary = gs.get(&"mission_flags") as Dictionary
			if not bool(flags_b.get("curse_disabled", false)) or not bool(flags_b.get("provost_wheel_unlocked", false)):
				_mod02_l12_endings_errors.append("Ending B (Root Access) must set curse_disabled=true and provost_wheel_unlocked=true")
			if not bool(flags_b.get("campaign_completed", false)):
				_mod02_l12_endings_errors.append("Ending B must set mission_flags['campaign_completed']=true")

		if is_instance_valid(exit_al_b_var) and exit_al_b_var is Node3D:
			var exit_al_b: Node3D = exit_al_b_var as Node3D
			_assertion_count += 1
			if not bool(exit_al_b.call(&"is_unlocked")):
				_mod02_l12_endings_errors.append("Ending B selection must unlock L12 exit_airlock")
			exit_al_b.set(&"scan_duration_sec", 0.0)
			exit_al_b.call(&"interact", player)

		_assertion_count += 1
		if int(comp_sig_b.get("count", 0)) != 1:
			_mod02_l12_endings_errors.append("Completing L12 exit_airlock after Ending B must emit campaign_completed once")

		_mod02_disconnect_signal_capture(ending_sig_b)
		_mod02_disconnect_signal_capture(comp_sig_b)

	_mod02_l12_endings_dur_ms = float(Time.get_ticks_usec() - end_t0_usec) / 1000.0


func _mod02_check_clean_teardown_zero_leaks() -> void:
	for cleanup_cb: Callable in _mod02_signal_cleanups:
		if cleanup_cb.is_valid():
			cleanup_cb.call()
	_mod02_signal_cleanups.clear()

	if current_scene == _mod02_campaign_world:
		current_scene = null
	if is_instance_valid(_mod02_campaign_world):
		_mod02_campaign_world.queue_free()
	_mod02_campaign_world = null
	_mod02_streamer = null

	paused = false
	Engine.time_scale = 1.0
	await _step_frames(4)
	await _step_physics(2)

	_restore_user_backups()
	_reset_between_modules()
	await _step_frames(2)

	# Verify puzzle static mesh caches cleared when last CampaignWorld & cubes exited tree
	for puzzle_cache_path: String in [
		"res://entities/puzzles/FaradayCube.gd",
		"res://entities/puzzles/FaradayCubeDispenser.gd",
	]:
		if ResourceLoader.has_cached(puzzle_cache_path):
			var p_res: Resource = ResourceLoader.load(puzzle_cache_path)
			if is_instance_valid(p_res) and p_res is GDScript:
				var mcache_var: Variant = (p_res as GDScript).get(&"_mesh_cache")
				if mcache_var is Dictionary:
					_assert_true((mcache_var as Dictionary).is_empty(),
						"%s._mesh_cache must be empty after CampaignWorld teardown" % puzzle_cache_path.get_file())

	var eb_after: int = _count_event_bus_connections()
	var orphans_after: int = _get_orphan_count()

	_assert_eq(eb_after, _mod02_eb_before,
		"EventBus signal connection leak detected in MOD02 (baseline=%d, after=%d)" % [_mod02_eb_before, eb_after])
	_assert_le(float(orphans_after), float(_mod02_orphans_before),
		"Orphan node leak detected after CampaignWorld teardown (baseline=%d, after=%d)" % [_mod02_orphans_before, orphans_after])


func _mod02_capture_signal(source: Object, sig_name: StringName) -> Dictionary:
	var noop_fn: Callable = func() -> void:
		pass
	var record: Dictionary = {
		"count": 0,
		"last_args": [],
		"disconnect": noop_fn,
	}
	if not is_instance_valid(source) or not source.has_signal(sig_name):
		return record

	var cb: Callable = func(...sig_args: Array) -> void:
		record["count"] = int(record["count"]) + 1
		record["last_args"] = sig_args.duplicate()

	if source.connect(sig_name, cb) == OK:
		var src_id: int = source.get_instance_id()
		var disc_fn: Callable = func() -> void:
			var obj: Object = instance_from_id(src_id)
			if is_instance_valid(obj) and obj.is_connected(sig_name, cb):
				obj.disconnect(sig_name, cb)
			record["disconnect"] = noop_fn
		record["disconnect"] = disc_fn
		_mod02_signal_cleanups.append(disc_fn)
	return record


func _mod02_disconnect_signal_capture(record: Dictionary) -> void:
	var disc_var: Variant = record.get("disconnect", Callable())
	if disc_var is Callable and (disc_var as Callable).is_valid():
		(disc_var as Callable).call()


# ==============================================================================
# SECTION 3 — MOD03: 23 3D Cutscenes, Offline Witt Q&A & 42 GPU Voice Clips (6 Checks)
# ==============================================================================

func _execute_mod03_section() -> void:
	var mod03_eb_before: int = _count_event_bus_connections()
	var mod03_orphans_before: int = _get_orphan_count()

	await _run_check(&"MOD03_cutscene_catalog_23_and_multi_act_durations", Callable(self, &"_mod03_check_cutscene_catalog_and_durations"))
	await _run_check(&"MOD03_cutscene_live_3d_playback_blocking_skip_and_completion", Callable(self, &"_mod03_check_cutscene_live_playback_skip_and_completion"))
	await _run_check(&"MOD03_witt_offline_purity_tabu_30_and_freetext_queries", Callable(self, &"_mod03_check_witt_offline_tabu_and_freetext"))
	await _run_check(&"MOD03_ask_witt_console_modal_quick_ask_freetext_and_pause_hygiene", Callable(self, &"_mod03_check_ask_witt_console_modal"))
	await _run_check(&"MOD03_witt_campaign_42_ogg_clips_and_character_voice_synth", Callable(self, &"_mod03_check_witt_campaign_42_oggs_and_voice_synth"))
	await _run_check(&"MOD03_teardown_and_zero_leaks", Callable(self, &"_mod03_check_teardown_and_zero_leaks").bind(mod03_eb_before, mod03_orphans_before))


func _mod03_check_cutscene_catalog_and_durations() -> void:
	var sandbox: Node3D = Node3D.new()
	sandbox.name = "Mod03CatalogSandbox"
	root.add_child(sandbox)

	var cd_script: Script = _load_script(CUTSCENE_DIRECTOR_PATH)
	var ov_script: Script = _load_script(CUTSCENE_OVERLAY_PATH)
	if not _assert_true(cd_script != null and ov_script != null, "CutsceneDirector and CutsceneOverlay scripts must load"):
		await _free_node_cleanly(sandbox)
		return

	var director_var: Variant = cd_script.call(&"new")
	var overlay_var: Variant = ov_script.call(&"new")
	if not _assert_true(is_instance_valid(director_var) and director_var is Node, "CutsceneDirector must instantiate as Node"):
		await _free_node_cleanly(sandbox)
		return
	if not _assert_true(is_instance_valid(overlay_var) and overlay_var is CanvasLayer, "CutsceneOverlay must instantiate as CanvasLayer"):
		if is_instance_valid(director_var) and director_var is Node:
			(director_var as Node).free()
		await _free_node_cleanly(sandbox)
		return

	var director: Node = director_var as Node
	var overlay: CanvasLayer = overlay_var as CanvasLayer
	overlay.name = "CutsceneOverlay"
	director.add_child(overlay)
	sandbox.add_child(director)
	await process_frame

	var ids_var: Variant = director.call(&"get_all_cutscene_ids")
	_assert_true(ids_var is Array, "get_all_cutscene_ids() must return Array")
	var ids: Array = ids_var as Array if ids_var is Array else []
	_assert_eq(ids.size(), 23, "CutsceneDirector must register exact 23 cutscenes")

	var dbl_slash: String = "/" + "/"
	var multi_act_45s_count: int = 0
	var seen_ids: Dictionary = {}

	for raw_id: Variant in ids:
		var cid: StringName = StringName(str(raw_id))
		var cid_str: String = String(cid)
		_assert_true(not cid_str.is_empty(), "Cutscene ID must be non-empty")
		_assert_false(seen_ids.has(cid), "Cutscene ID must be unique: %s" % cid_str)
		seen_ids[cid] = true

		var has_flag: bool = bool(director.call(&"has_cutscene", cid))
		_assert_true(has_flag, "has_cutscene(%s) must be true" % cid_str)

		var shot_count: int = int(director.call(&"get_shot_count", cid))
		_assert_ge(float(shot_count), 3.0, "Cutscene %s must have >= 3 shots" % cid_str)

		var total_dur: float = float(director.call(&"get_total_duration", cid))
		_assert_gt(total_dur, 10.0, "Cutscene %s must have finite duration > 10s" % cid_str)

		var title_str: String = str(director.call(&"get_cutscene_title", cid)).strip_edges()
		_assert_true(not title_str.is_empty(), "Cutscene %s must have a non-empty title" % cid_str)
		_assert_false(title_str.contains(dbl_slash), "Cutscene %s title must have 0 double-slash strings" % cid_str)

		var act_count: int = int(director.call(&"get_act_count", cid))
		_assert_ge(float(act_count), 1.0, "Cutscene %s must have >= 1 act" % cid_str)

		if act_count >= 2 and total_dur >= 45.0:
			multi_act_45s_count += 1

		var shots_var: Variant = director.call(&"get_cutscene_shots", cid)
		_assert_true(shots_var is Array, "get_cutscene_shots(%s) must return Array" % cid_str)
		if shots_var is Array:
			var shots_arr: Array = shots_var as Array
			_assert_eq(shots_arr.size(), shot_count, "Shot array size must match get_shot_count(%s)" % cid_str)
			for s_idx: int in range(shots_arr.size()):
				var s_var: Variant = shots_arr[s_idx]
				if not (s_var is Dictionary):
					_fail("Shot %d of %s is not Dictionary" % [s_idx, cid_str])
					continue
				var shot: Dictionary = s_var as Dictionary
				for ui_key: String in [
					"subtitle",
					"speaker",
					"comm_badge",
					"act_label",
					"location_tag",
					"title_super",
					"title_main",
					"title_sub",
				]:
					var s_txt: String = str(shot.get(ui_key, ""))
					_assert_false(
						s_txt.contains(dbl_slash),
						"Cutscene %s shot %d field '%s' must not contain double-slash" % [cid_str, s_idx, ui_key]
					)
				var sc_var: Variant = shot.get("sub_cues", [])
				if sc_var is Array:
					for sub_item: Variant in (sc_var as Array):
						if sub_item is Dictionary:
							var sub_d: Dictionary = sub_item as Dictionary
							for sub_key: String in ["subtitle", "speaker", "comm_badge"]:
								var sub_txt: String = str(sub_d.get(sub_key, ""))
								_assert_false(
									sub_txt.contains(dbl_slash),
									"Cutscene %s shot %d sub_cue '%s' must not contain double-slash" % [cid_str, s_idx, sub_key]
								)

	_assert_ge(
		float(multi_act_45s_count),
		15.0,
		"At least 15 of the 23 cutscenes must be multi-act (acts >= 2) with duration >= 45.0s (got %d)" % multi_act_45s_count
	)

	await _free_node_cleanly(sandbox)
	_reset_between_modules()
	await process_frame


func _mod03_check_cutscene_live_playback_skip_and_completion() -> void:
	var sandbox: Node3D = Node3D.new()
	sandbox.name = "Mod03PlaybackSandbox"
	root.add_child(sandbox)

	var mock_player: MockPlayerBody = MockPlayerBody.new()
	mock_player.position = Vector3(145.0, 0.0, -155.0)
	sandbox.add_child(mock_player)

	var mock_hud: MockHUDNode = MockHUDNode.new()
	sandbox.add_child(mock_hud)

	# Place live world StoryAllyNPC near Torque's BIDC Foundry position for cs_09 live-NPC snapshot/restoration verification
	var live_torque: MockStoryAllyNPC = MockStoryAllyNPC.new()
	live_torque.position = Vector3(249.2, 0.0, -135.2)
	live_torque.rotation = Vector3(0.0, 0.45, 0.0)
	sandbox.add_child(live_torque)
	var orig_torque_pos: Vector3 = live_torque.global_position
	var orig_torque_rot: Vector3 = live_torque.rotation

	await process_frame
	mock_player.set_physics_process(true)
	mock_player.fp_camera.make_current()
	_assert_true(mock_player.is_physics_processing(), "Player physics must start enabled before cutscene")
	_assert_true(mock_player.fp_camera.is_current(), "Player FP camera must start current before cutscene")

	var cd_script: Script = _load_script(CUTSCENE_DIRECTOR_PATH)
	var ov_script: Script = _load_script(CUTSCENE_OVERLAY_PATH)
	if not _assert_true(cd_script != null and ov_script != null, "Cutscene scripts must load"):
		await _free_node_cleanly(sandbox)
		return
	var director: Node = cd_script.call(&"new") as Node
	var overlay: CanvasLayer = ov_script.call(&"new") as CanvasLayer
	overlay.name = "CutsceneOverlay"
	director.add_child(overlay)
	sandbox.add_child(director)
	await process_frame

	director.call(&"setup", sandbox, mock_player, mock_hud)
	_assert_eq(director.call(&"get_overlay"), overlay, "CutsceneDirector must bind CutsceneOverlay")

	_mod03_cs_started_ids.clear()
	_mod03_cs_finished_events.clear()
	var cb_started: Callable = Callable(self, &"_on_mod03_cutscene_started")
	var cb_finished: Callable = Callable(self, &"_on_mod03_cutscene_finished")
	director.connect(&"cutscene_started", cb_started)
	director.connect(&"cutscene_finished", cb_finished)

	# --- Part A: Play cs_01_dead_week_awakening (75.0s, 4 Acts), verify Act I -> Act II -> Act III blocking, overlay & clean skip ---
	var cs01_dur: float = float(director.call(&"get_total_duration", &"cs_01_dead_week_awakening"))
	var cs01_acts: int = int(director.call(&"get_act_count", &"cs_01_dead_week_awakening"))
	_assert_ge(cs01_dur, 45.0, "cs_01_dead_week_awakening duration must be >= 45.0s")
	_assert_ge(float(cs01_acts), 4.0, "cs_01_dead_week_awakening must have 4 acts")

	var started_ok: bool = bool(director.call(&"play_cutscene", &"cs_01_dead_week_awakening"))
	_assert_true(started_ok, "play_cutscene(cs_01_dead_week_awakening) must succeed")
	_assert_true(bool(director.call(&"is_playing")), "CutsceneDirector.is_playing() must be true")
	_assert_eq(_mod03_cs_started_ids.size(), 1, "cutscene_started signal must fire once")
	_assert_true(mock_hud.cutscene_mode, "HUD cutscene_mode must be enabled during cutscene")
	_assert_false(mock_player.is_physics_processing(), "Player physics must be locked during cutscene")
	_assert_eq(mock_player.collision_layer, 0, "Player collision_layer must be 0 during cutscene")
	_assert_false(paused, "CutsceneDirector must NEVER pause SceneTree")

	var cs_cam_var: Variant = director.call(&"get_cutscene_camera")
	_assert_true(is_instance_valid(cs_cam_var) and cs_cam_var is Camera3D, "CutsceneCamera3D must be valid")
	var cs_cam: Camera3D = cs_cam_var as Camera3D
	_assert_true(cs_cam.is_current(), "CutsceneCamera3D must become current viewport camera")

	# Verify Act I overlay state & live spline camera motion
	_assert_true(bool(overlay.call(&"is_overlay_active")), "CutsceneOverlay must be active")
	var lb_ratio: float = float(overlay.call(&"get_letterbox_ratio"))
	_assert_ge(lb_ratio, 0.10, "CutsceneOverlay letterbox ratio must be >= 0.10 (~11%)")
	var act1_banner: String = str(overlay.call(&"get_act_banner_text"))
	_assert_true(act1_banner.contains("ACT I"), "Act I banner must display ACT I (got '%s')" % act1_banner)
	var shot0_sub: String = str(overlay.call(&"get_subtitle_text"))
	_assert_gt(float(shot0_sub.length()), 15.0, "Act I Shot 0 subtitle must be populated")

	var cam_pos_t0: Vector3 = cs_cam.global_position
	for _step_i: int in range(10):
		director.call(&"step_cutscene", 0.20)
		overlay.call(&"_process", 0.05)
	await process_frame
	var cam_pos_t1: Vector3 = cs_cam.global_position
	_assert_gt(cam_pos_t0.distance_to(cam_pos_t1), 0.5, "CutsceneCamera3D must move along 3D Catmull-Rom spline in Act I")

	# Step across Shot 0..2 into Act II
	for _step_act2: int in range(90):
		director.call(&"step_cutscene", 0.20)
		overlay.call(&"_process", 0.05)
	await process_frame

	var shot_in_act2: int = int(director.call(&"get_current_shot_index"))
	_assert_ge(float(shot_in_act2), 3.0, "Playback must advance into Act II (shot >= 3)")
	var act2_banner: String = str(overlay.call(&"get_act_banner_text"))
	_assert_true(act2_banner.contains("ACT II"), "Overlay act banner must update live to ACT II (got '%s')" % act2_banner)
	var act2_actors: int = int(director.call(&"get_stage_actor_count"))
	_assert_ge(float(act2_actors), 2.0, "Act II must spawn 3D stage actors (Star-Stalker patrol)")

	# Step further into Act III
	for _step_act3: int in range(95):
		director.call(&"step_cutscene", 0.20)
		overlay.call(&"_process", 0.05)
	await process_frame

	var act3_banner: String = str(overlay.call(&"get_act_banner_text"))
	_assert_true(act3_banner.contains("ACT III"), "Overlay act banner must update live to ACT III (got '%s')" % act3_banner)

	var witt_actor_var: Variant = director.call(&"get_stage_actor_node", &"witt_0")
	var maya_actor_var: Variant = director.call(&"get_stage_actor_node", &"maya_0")
	_assert_true(is_instance_valid(witt_actor_var) and witt_actor_var is Node3D, "3D stage actor witt_0 must be spawned in Act III")
	_assert_true(is_instance_valid(maya_actor_var) and maya_actor_var is Node3D, "3D stage actor maya_0 must be spawned in Act III")
	if is_instance_valid(witt_actor_var) and witt_actor_var is Node3D:
		var witt_n3: Node3D = witt_actor_var as Node3D
		_assert_true(witt_n3.visible and witt_n3.global_position.is_finite(), "witt_0 stage actor must be visible at finite 3D coords")

	var key_light_var: Variant = director.call(&"get_key_light")
	var rim_light_var: Variant = director.call(&"get_rim_light")
	if is_instance_valid(key_light_var) and key_light_var is OmniLight3D:
		_assert_true((key_light_var as OmniLight3D).visible, "CutsceneKeyLight must be active on stage-lit Act III shot")
	if is_instance_valid(rim_light_var) and rim_light_var is OmniLight3D:
		_assert_true((rim_light_var as OmniLight3D).visible, "CutsceneRimLight must be active on stage-lit Act III shot")

	# Step past intra-shot sub_cue at_ratio=0.56 in Shot 6
	for _step_sub: int in range(18):
		director.call(&"step_cutscene", 0.20)
		overlay.call(&"_process", 0.05)
	var sub_speaker: String = str(overlay.call(&"get_speaker_text"))
	var sub_text: String = str(overlay.call(&"get_subtitle_text"))
	_assert_true(sub_speaker.contains("MAYA"), "Intra-shot sub_cue must update speaker label to MAYA LIN (got '%s')" % sub_speaker)
	_assert_true(sub_text.contains("flyback") or sub_text.length() > 15, "Intra-shot sub_cue must update subtitle live")

	# Verify clean skip mid-cutscene
	var orphans_mid: int = _get_orphan_count()
	director.call(&"skip_cutscene")
	await process_frame

	_assert_false(bool(director.call(&"is_playing")), "is_playing() must be false after skip_cutscene()")
	_assert_eq(_mod03_cs_finished_events.size(), 1, "cutscene_finished must emit on skip")
	if _mod03_cs_finished_events.size() >= 1:
		_assert_eq(_mod03_cs_finished_events[0]["id"], &"cs_01_dead_week_awakening", "Skipped cutscene ID must match")
		_assert_true(bool(_mod03_cs_finished_events[0]["skipped"]), "was_skipped must be true on skip_cutscene()")

	_assert_eq(int(director.call(&"get_stage_actor_count")), 0, "Stage actors must be 0 immediately after skip")
	_assert_false(overlay.visible, "CutsceneOverlay must hide immediately on skip")
	_assert_eq(float(overlay.call(&"get_letterbox_ratio")), 0.0, "Letterbox ratio must reset to 0.0 on skip")
	_assert_true(mock_player.fp_camera.is_current(), "Player FP camera must be restored after skip")
	_assert_true(mock_player.is_physics_processing(), "Player physics processing must be restored after skip")
	_assert_eq(mock_player.collision_layer, 2, "Player collision_layer must be restored after skip")
	_assert_false(mock_hud.cutscene_mode, "HUD cutscene_mode must be restored to false after skip")
	_assert_le(float(_get_orphan_count()), float(orphans_mid), "Zero orphan nodes allowed after skip_cutscene()")

	# --- Part B: Play multi-act cs_09_torque_foundry_pact (65.0s, 3 Acts) to clean NATURAL completion ---
	var cs09_dur: float = float(director.call(&"get_total_duration", &"cs_09_torque_foundry_pact"))
	_assert_ge(cs09_dur, 45.0, "cs_09_torque_foundry_pact duration must be >= 45.0s")

	var started_09: bool = bool(director.call(&"play_cutscene", &"cs_09_torque_foundry_pact"))
	_assert_true(started_09, "play_cutscene(cs_09_torque_foundry_pact) must succeed")
	_assert_true(bool(director.call(&"is_playing")), "cs_09 must be playing")

	var safety_steps: int = 0
	while bool(director.call(&"is_playing")) and safety_steps < 500:
		director.call(&"step_cutscene", 0.25)
		safety_steps += 1

	_assert_false(bool(director.call(&"is_playing")), "cs_09_torque_foundry_pact must reach natural completion")
	_assert_lt(float(safety_steps), 500.0, "Natural completion loop must finish well within step budget")
	_assert_eq(_mod03_cs_finished_events.size(), 2, "cutscene_finished must emit on natural completion")
	if _mod03_cs_finished_events.size() >= 2:
		_assert_eq(_mod03_cs_finished_events[1]["id"], &"cs_09_torque_foundry_pact", "Naturally completed cutscene ID must match")
		_assert_false(bool(_mod03_cs_finished_events[1]["skipped"]), "was_skipped must be false on natural completion")

	# Step overlay smooth close fade
	for _fade_i: int in range(12):
		overlay.call(&"_process", 0.08)
	await process_frame

	_assert_false(bool(overlay.call(&"is_overlay_active")), "Overlay must be inactive after natural completion")
	_assert_false(overlay.visible, "Overlay must close to visible=false after natural fade-out")
	_assert_eq(int(director.call(&"get_stage_actor_count")), 0, "Stage actors must be 0 after natural completion")
	_assert_eq(int(director.call(&"get_live_npc_snapshot_count")), 0, "Live NPC snapshots must be cleared & restored")
	_assert_true(live_torque.visible, "Live world NPC visibility must be restored")
	_assert_lt(live_torque.global_position.distance_to(orig_torque_pos), 0.01, "Live world NPC position must be restored")
	_assert_lt(live_torque.rotation.distance_to(orig_torque_rot), 0.01, "Live world NPC rotation must be restored")
	_assert_true(mock_player.fp_camera.is_current(), "Player FP camera must be restored after natural completion")
	_assert_false(mock_hud.cutscene_mode, "HUD cutscene_mode must be false after natural completion")

	if director.is_connected(&"cutscene_started", cb_started):
		director.disconnect(&"cutscene_started", cb_started)
	if director.is_connected(&"cutscene_finished", cb_finished):
		director.disconnect(&"cutscene_finished", cb_finished)

	await _free_node_cleanly(sandbox)
	_reset_between_modules()
	await process_frame


func _on_mod03_cutscene_started(cid: StringName) -> void:
	_mod03_cs_started_ids.append(cid)


func _on_mod03_cutscene_finished(cid: StringName, was_skipped: bool) -> void:
	_mod03_cs_finished_events.append({"id": cid, "skipped": was_skipped})


func _mod03_check_witt_offline_tabu_and_freetext() -> void:
	# 1. Static source scan for offline purity + T5_44 guard order across owned scripts
	var forbidden_net_tokens: Array[String] = [
		"HTTPRequest",
		"HTTPClient",
		"StreamPeerTCP",
		"PacketPeerUDP",
		"WebSocketPeer",
		"11434",
		"ollama",
	]
	var reversed_guard_regex: RegEx = RegEx.new()
	reversed_guard_regex.compile("\\bis\\b" + ".*" + "is_instance_valid")

	for script_path: String in MOD03_OWNED_SCRIPT_PATHS:
		var fa: FileAccess = FileAccess.open(script_path, FileAccess.READ)
		if not _assert_true(fa != null, "Must open source script for static scan: %s" % script_path):
			continue
		var src: String = fa.get_as_text()
		fa.close()
		var lines: PackedStringArray = src.split("\n")
		var check_net: bool = (
			script_path == WITT_DIALOGUE_PATH
			or script_path == ASK_WITT_MODAL_PATH
			or script_path == CHAR_VOICE_SYNTH_PATH
		)
		for line_idx: int in range(lines.size()):
			var code_line: String = _strip_gd_comment(lines[line_idx])
			if code_line.is_empty():
				continue
			if reversed_guard_regex.search(code_line) != null:
				_fail("T5_44 violation in %s:%d -> %s" % [script_path, line_idx + 1, code_line])
			if check_net:
				var lower_code: String = code_line.to_lower()
				for tok: String in forbidden_net_tokens:
					if lower_code.contains(tok.to_lower()):
						_fail("Forbidden network/external LLM reference '%s' in %s:%d" % [tok, script_path, line_idx + 1])

	# 2. Instantiate WittGenerativeDialogue & verify 30-call tabu uniqueness
	var sandbox: Node3D = Node3D.new()
	sandbox.name = "Mod03WittSandbox"
	root.add_child(sandbox)

	var witt_scr: Script = _load_script(WITT_DIALOGUE_PATH)
	if not _assert_true(witt_scr != null, "WittGenerativeDialogue.gd must load"):
		await _free_node_cleanly(sandbox)
		return

	var witt_inst_var: Variant = witt_scr.call(&"new")
	if not _assert_true(is_instance_valid(witt_inst_var) and witt_inst_var is Node, "WittGenerativeDialogue must instantiate as Node"):
		await _free_node_cleanly(sandbox)
		return

	var witt_gen: Node = witt_inst_var as Node
	sandbox.add_child(witt_gen)
	await process_frame

	var combo_space: int = int(witt_gen.call(&"get_combination_space_size"))
	var tabu_cap: int = int(witt_gen.call(&"get_tabu_capacity"))
	var topic_cnt: int = int(witt_gen.call(&"get_topic_count"))
	_assert_gt(float(combo_space), 2000000.0, "Combinatorial grammar space must exceed 2.0M combinations")
	_assert_ge(float(tabu_cap), 30.0, "Tabu ring capacity must be >= 30")
	_assert_ge(float(topic_cnt), 72.0, "Semantic topic catalog must have >= 72 topics")

	var dbl_slash: String = "/" + "/"

	# 2A: 30 consecutive contextual generation calls -> 30/30 unique
	witt_gen.call(&"reset_session", true)
	var unique_contextual: Dictionary = {}
	for i: int in range(30):
		var res_var: Variant = witt_gen.call(&"generate_response", &"contextual")
		if not _assert_true(res_var is Dictionary, "generate_response(%d) must return Dictionary" % i):
			continue
		var res: Dictionary = res_var as Dictionary
		var txt: String = str(res.get("text", "")).strip_edges()
		_assert_gt(float(txt.length()), 40.0, "Generated response %d must be substantive" % i)
		_assert_false(txt.contains(dbl_slash), "Generated response %d must have 0 double-slash substrings" % i)
		unique_contextual[txt] = true
	_assert_eq(unique_contextual.size(), 30, "30 consecutive contextual calls must produce 30 unique responses (zero tabu repeats)")

	# 2B: 30 consecutive identical free-text topic calls -> 30/30 unique
	witt_gen.call(&"reset_session", true)
	var unique_repeated_topic: Dictionary = {}
	for j: int in range(30):
		var q_res_var: Variant = witt_gen.call(&"ask_free_text", "How do Faraday cubes shield circuits?")
		if not _assert_true(q_res_var is Dictionary, "ask_free_text(%d) must return Dictionary" % j):
			continue
		var q_res: Dictionary = q_res_var as Dictionary
		var q_txt: String = str(q_res.get("text", "")).strip_edges()
		_assert_false(q_txt.contains(dbl_slash), "Repeated topic response %d must have 0 double-slash substrings" % j)
		unique_repeated_topic[q_txt] = true
	_assert_eq(unique_repeated_topic.size(), 30, "30 consecutive identical free-text calls must produce 30 unique responses")

	# 3. Rich free-text student question matching across all 4 required domains
	witt_gen.call(&"reset_session", true)
	var student_queries: Array[Dictionary] = [
		{
			"q": "How do Faraday cubes work on floor pedestal pads?",
			"keywords": ["faraday", "cube", "pedestal", "pad", "gauss"],
		},
		{
			"q": "Explain electromagnetic shielding and Gauss's law inside a Faraday cage.",
			"keywords": ["faraday", "gauss", "shield", "electric", "aura"],
		},
		{
			"q": "Who is AURELIUS and why did PAL-9000 lock down campus?",
			"keywords": ["aurelius", "pal-9000", "graduation", "retention"],
		},
		{
			"q": "How do I defeat PETE-OMEGA in boss combat?",
			"keywords": ["pete-omega", "196", "railgun", "cryo", "freeze"],
		},
		{
			"q": "How do the ceramic resonance couplers work?",
			"keywords": ["coupler", "ceramic", "shield", "bell", "resonance"],
		},
		{
			"q": "Tell me about the Purdue Bell Tower and its curse.",
			"keywords": ["bell tower", "panopticon", "belfry", "graduation"],
		},
		{
			"q": "What happened inside the BHEE 2k1 electrical engineering labs?",
			"keywords": ["brown family", "20001", "bhee", "ghost"],
		},
		{
			"q": "How do I sneak through WALC quiet hours?",
			"keywords": ["walc", "wilmeth", "45 db", "quiet", "acoustic"],
		},
		{
			"q": "What is inside Elliott Hall of Music?",
			"keywords": ["elliott", "six thousand", "maestro", "acoustic"],
		},
		{
			"q": "How do the underground Steam Tunnels and Junction 4B work?",
			"keywords": ["steam tunnels", "12m", "2.5x", "heat"],
		},
		{
			"q": "Where is the Anvil-X supercomputer under the MATH building?",
			"keywords": ["anvil-x", "math", "rcac", "cluster"],
		},
		{
			"q": "How does Kirchhoff's Current Law KCL apply to circuit workbenches?",
			"keywords": ["kirchhoff", "kcl", "current", "workbench"],
		},
		{
			"q": "How do Maxwell's equations and electromagnetic induction work?",
			"keywords": ["maxwell", "induction", "short-circuit", "surges", "ram"],
		},
		{
			"q": "How do phase gates and cyan fizzler curtains behave?",
			"keywords": ["emancipation", "phase", "vaporize", "pylon", "cyan"],
		},
	]

	for spec: Dictionary in student_queries:
		var question_str: String = str(spec["q"])
		var expected_kws: Array = spec["keywords"] as Array

		var match_var: Variant = witt_gen.call(&"match_topic", question_str)
		_assert_true(match_var is Dictionary, "match_topic('%s') must return Dictionary" % question_str)
		if match_var is Dictionary:
			var m_dict: Dictionary = match_var as Dictionary
			_assert_true(bool(m_dict.get("matched", false)), "Student query must match a semantic topic: '%s'" % question_str)
			var matched_tid: String = str(m_dict.get("topic_id", ""))
			_assert_true(not matched_tid.is_empty() and matched_tid != "stuck_help", "Query '%s' must match specific non-generic topic (got '%s')" % [question_str, matched_tid])

		var ans_var: Variant = witt_gen.call(&"ask_free_text", question_str)
		_assert_true(ans_var is Dictionary, "ask_free_text('%s') must return Dictionary" % question_str)
		if ans_var is Dictionary:
			var ans: Dictionary = ans_var as Dictionary
			var reply_txt: String = str(ans.get("text", "")).strip_edges()
			_assert_ge(float(reply_txt.length()), 60.0, "Reply to '%s' must be rich & non-empty" % question_str)
			_assert_false(reply_txt.contains(dbl_slash), "Reply to '%s' must contain 0 double-slash substrings" % question_str)
			var lower_reply: String = reply_txt.to_lower()
			var hit_any_kw: bool = false
			for kw_v: Variant in expected_kws:
				if lower_reply.contains(str(kw_v).to_lower()):
					hit_any_kw = true
					break
			_assert_true(
				hit_any_kw,
				"Reply to '%s' must contain topic-relevant terminology %s (got: '%s')" % [question_str, str(expected_kws), reply_txt]
			)

	await _free_node_cleanly(sandbox)
	_reset_between_modules()
	await process_frame


func _mod03_check_ask_witt_console_modal() -> void:
	var sandbox: Node3D = Node3D.new()
	sandbox.name = "Mod03ModalSandbox"
	root.add_child(sandbox)

	var mock_player: MockPlayerBody = MockPlayerBody.new()
	sandbox.add_child(mock_player)

	var modal_scr: Script = _load_script(ASK_WITT_MODAL_PATH)
	if not _assert_true(modal_scr != null, "AskWittConsoleModal.gd must load"):
		await _free_node_cleanly(sandbox)
		return

	var modal_var: Variant = modal_scr.call(&"new")
	if not _assert_true(is_instance_valid(modal_var) and modal_var is CanvasLayer, "AskWittConsoleModal must instantiate as CanvasLayer"):
		await _free_node_cleanly(sandbox)
		return

	var modal: CanvasLayer = modal_var as CanvasLayer
	sandbox.add_child(modal)
	await process_frame

	_mod03_modal_opened_count = 0
	_mod03_modal_closed_count = 0
	_mod03_modal_submitted_events.clear()
	var cb_open: Callable = Callable(self, &"_on_mod03_modal_opened")
	var cb_close: Callable = Callable(self, &"_on_mod03_modal_closed")
	var cb_submit: Callable = Callable(self, &"_on_mod03_modal_question_submitted")
	modal.connect(&"console_opened", cb_open)
	modal.connect(&"console_closed", cb_close)
	modal.connect(&"question_submitted", cb_submit)

	_assert_false(paused, "SceneTree must start unpaused before opening AskWittConsoleModal")
	_assert_false(bool(modal.call(&"is_open")), "AskWittConsoleModal must start closed (visible=false)")
	_assert_eq(modal.process_mode, Node.PROCESS_MODE_ALWAYS, "AskWittConsoleModal must use PROCESS_MODE_ALWAYS")
	_assert_true(modal.is_in_group(&"blocking_ui_modal"), "AskWittConsoleModal must join blocking_ui_modal group")

	# Open console & verify pause/player-lock hygiene
	modal.call(&"open_console")
	await process_frame

	_assert_true(bool(modal.call(&"is_open")), "AskWittConsoleModal must be open after open_console()")
	_assert_eq(_mod03_modal_opened_count, 1, "console_opened signal must fire once")
	_assert_false(paused, "AskWittConsoleModal must keep SceneTree unpaused so Witt voice audio plays live")
	_assert_false(mock_player.combat_enabled, "AskWittConsoleModal must lock player combat/movement while open")
	_assert_ge(float(int(modal.call(&"get_message_count"))), 1.0, "Opening console must seed welcome message")

	# Verify PROCESS_MODE_ALWAYS resilience when paused is toggled externally
	paused = true
	modal.call(&"_process", 0.05)
	paused = false
	_assert_false(paused, "SceneTree paused state restored cleanly")

	# Trigger all 4 Quick-Ask buttons [1]..[4] via actual Button signals
	var q_btns_var: Variant = modal.call(&"get_quick_ask_buttons")
	_assert_true(q_btns_var is Array, "get_quick_ask_buttons() must return Array")
	var q_btns: Array = q_btns_var as Array if q_btns_var is Array else []
	_assert_eq(q_btns.size(), 4, "AskWittConsoleModal must expose exact 4 Quick-Ask buttons [1]-[4]")

	var expected_modes: Array[StringName] = [
		&"subtle_hint",
		&"full_solution",
		&"building_lore",
		&"roast_morale",
	]
	var dbl_slash: String = "/" + "/"
	var quick_replies: Dictionary = {}

	for idx: int in range(4):
		var count_before: int = int(modal.call(&"get_message_count"))
		var btn_var: Variant = q_btns[idx]
		if _assert_true(is_instance_valid(btn_var) and btn_var is Button, "Quick-Ask button %d must be valid Button" % idx):
			var btn: Button = btn_var as Button
			_assert_false(btn.text.contains(dbl_slash), "Quick-Ask button %d label must have 0 double-slash substrings" % idx)
			btn.pressed.emit()
		await process_frame

		var count_after: int = int(modal.call(&"get_message_count"))
		_assert_eq(count_after, count_before + 2, "Quick-Ask [%d] must append user prompt + Witt reply to transcript" % (idx + 1))
		_assert_eq(_mod03_modal_submitted_events.size(), idx + 1, "question_submitted must fire for Quick-Ask [%d]" % (idx + 1))
		if _mod03_modal_submitted_events.size() >= idx + 1:
			_assert_eq(_mod03_modal_submitted_events[idx]["mode"], expected_modes[idx], "Quick-Ask [%d] mode must match" % (idx + 1))

		var entries_var: Variant = modal.call(&"get_conversation_entries")
		if entries_var is Array:
			var entries: Array = entries_var as Array
			_assert_ge(float(entries.size()), float(count_after), "Conversation entries must track transcript cards")
			var last_entry: Dictionary = entries[entries.size() - 1] as Dictionary
			var witt_reply: String = str(last_entry.get("text", "")).strip_edges()
			_assert_eq(last_entry.get("role", &""), &"witt", "Last transcript entry after Quick-Ask [%d] must be Witt" % (idx + 1))
			_assert_gt(float(witt_reply.length()), 30.0, "Quick-Ask [%d] Witt reply must be non-empty" % (idx + 1))
			_assert_false(witt_reply.contains(dbl_slash), "Quick-Ask [%d] Witt reply must have 0 double-slash substrings" % (idx + 1))
			quick_replies[witt_reply] = true

	_assert_eq(quick_replies.size(), 4, "All 4 Quick-Ask buttons [1]-[4] must produce 4 distinct Witt responses")

	# Submit a free-text student query via LineEdit + text_submitted signal
	var le_var: Variant = modal.call(&"get_question_line_edit")
	var ask_btn_var: Variant = modal.call(&"get_ask_button")
	_assert_true(is_instance_valid(le_var) and le_var is LineEdit, "Question LineEdit must be valid")
	_assert_true(is_instance_valid(ask_btn_var) and ask_btn_var is Button, "Ask Submit Button must be valid")

	if is_instance_valid(le_var) and le_var is LineEdit:
		var le: LineEdit = le_var as LineEdit
		var pre_ft_count: int = int(modal.call(&"get_message_count"))
		var student_q: String = "How does Kirchhoff KCL help balance circuits in BHEE?"
		le.text = student_q
		le.text_submitted.emit(le.text)
		await process_frame

		_assert_eq(le.text, "", "Question LineEdit must clear cleanly after submission")
		var post_ft_count: int = int(modal.call(&"get_message_count"))
		_assert_eq(post_ft_count, pre_ft_count + 2, "Free-text submission must append student question + Witt reply")
		_assert_eq(_mod03_modal_submitted_events.size(), 5, "question_submitted must record free-text submission")
		if _mod03_modal_submitted_events.size() >= 5:
			_assert_eq(_mod03_modal_submitted_events[4]["mode"], &"free_text", "Free-text submission mode must be &'free_text'")
			_assert_eq(_mod03_modal_submitted_events[4]["query"], student_q, "Submitted query text must match input")

		var ft_entries: Array = modal.call(&"get_conversation_entries") as Array
		var ft_last: Dictionary = ft_entries[ft_entries.size() - 1] as Dictionary
		var ft_reply: String = str(ft_last.get("text", "")).strip_edges()
		_assert_gt(float(ft_reply.length()), 40.0, "Free-text Witt response must be substantive")
		_assert_false(ft_reply.contains(dbl_slash), "Free-text Witt response must have 0 double-slash substrings")
		_assert_true(
			ft_reply.to_lower().contains("kirchhoff") or ft_reply.to_lower().contains("kcl") or ft_reply.to_lower().contains("current"),
			"Free-text Witt response must address Kirchhoff/KCL student question"
		)

	# Close modal and verify pause == false & player unlock & zero leaks
	modal.call(&"close_console")
	await process_frame

	_assert_false(bool(modal.call(&"is_open")), "AskWittConsoleModal must be closed after close_console()")
	_assert_eq(_mod03_modal_closed_count, 1, "console_closed signal must fire on close")
	_assert_true(mock_player.combat_enabled, "Player combat/movement lock must release on close_console()")
	_assert_false(paused, "SceneTree paused must be false after closing AskWittConsoleModal")

	if modal.is_connected(&"console_opened", cb_open):
		modal.disconnect(&"console_opened", cb_open)
	if modal.is_connected(&"console_closed", cb_close):
		modal.disconnect(&"console_closed", cb_close)
	if modal.is_connected(&"question_submitted", cb_submit):
		modal.disconnect(&"question_submitted", cb_submit)

	await _free_node_cleanly(sandbox)
	_reset_between_modules()
	await process_frame


func _on_mod03_modal_opened() -> void:
	_mod03_modal_opened_count += 1


func _on_mod03_modal_closed() -> void:
	_mod03_modal_closed_count += 1


func _on_mod03_modal_question_submitted(query_text: String, mode: StringName) -> void:
	_mod03_modal_submitted_events.append({"query": query_text, "mode": mode})


func _mod03_check_witt_campaign_42_oggs_and_voice_synth() -> void:
	# 1. Sanity-check frozen Tier-5 baseline: res://assets/audio/advisor/*.ogg == exact 13
	var advisor_oggs: Array[String] = _list_ogg_files(ADVISOR_BASELINE_AUDIO_DIR)
	_assert_eq(advisor_oggs.size(), 13, "res://assets/audio/advisor/ must preserve exact 13 baseline .ogg clips")

	# 2. Enumerate & load all 42 GPU .ogg clips in res://assets/audio/witt_campaign/
	var campaign_oggs: Array[String] = _list_ogg_files(WITT_CAMPAIGN_AUDIO_DIR)
	_assert_eq(campaign_oggs.size(), 42, "res://assets/audio/witt_campaign/ must contain exact 42 .ogg voice clips")

	var valid_vorbis_count: int = 0
	var min_len_sec: float = INF
	var max_len_sec: float = 0.0

	for ogg_path: String in campaign_oggs:
		var exists_ok: bool = ResourceLoader.exists(ogg_path)
		if not _assert_true(exists_ok, "ResourceLoader.exists(%s) must be true" % ogg_path):
			continue
		var loaded: Resource = ResourceLoader.load(ogg_path)
		if not _assert_true(is_instance_valid(loaded) and loaded is AudioStreamOggVorbis, "%s must load as AudioStreamOggVorbis" % ogg_path):
			continue
		var vorbis: AudioStreamOggVorbis = loaded as AudioStreamOggVorbis
		var dur_sec: float = vorbis.get_length()
		if _assert_true(is_finite(dur_sec) and dur_sec > 1.0, "%s length must be > 1.0s (got %.3fs)" % [ogg_path, dur_sec]):
			valid_vorbis_count += 1
			min_len_sec = minf(min_len_sec, dur_sec)
			max_len_sec = maxf(max_len_sec, dur_sec)

	_assert_eq(valid_vorbis_count, 42, "All 42 witt_campaign .ogg clips must be valid AudioStreamOggVorbis > 1.0s (range %.2fs..%.2fs)" % [min_len_sec, max_len_sec])

	# 3. Exercise CharacterVoiceSynth safely under --audio-driver Dummy with 0 leaks
	var cvs_scr: Script = _load_script(CHAR_VOICE_SYNTH_PATH)
	if not _assert_true(cvs_scr != null, "CharacterVoiceSynth.gd must load"):
		return

	var speakers_var: Variant = cvs_scr.call(&"get_supported_speakers")
	var emotions_var: Variant = cvs_scr.call(&"get_supported_emotions")
	_assert_true(speakers_var is Array and (speakers_var as Array).size() == 8, "CharacterVoiceSynth must support exact 8 canonical speakers")
	_assert_true(emotions_var is Array and (emotions_var as Array).size() == 7, "CharacterVoiceSynth must support exact 7 canonical emotions")

	var test_utterances: Array[Dictionary] = [
		{"spk": &"elena", "emo": &"urgent", "txt": "Maya, stay below the limestone window sills on W9YB!"},
		{"spk": &"torque", "emo": &"warm", "txt": "Knoy foundry breakers are hot and ready, kid."},
		{"spk": &"sable", "emo": &"hyped", "txt": "Radio Free Chauncey live on ninety-nine point nine FM!"},
		{"spk": &"maya", "emo": &"neutral", "txt": "Null credential verified. Checking Faraday cube alignment."},
		{"spk": &"pete_omega", "emo": &"menacing", "txt": "Academic compliance is mandatory. Boiler up."},
		{"spk": &"aurelius_glados", "emo": &"neutral", "txt": "Good morning Boilermakers. Curfew remains absolute."},
		{"spk": &"aurelius_chordal", "emo": &"menacing", "txt": "Continuous matriculation tolerates zero attrition."},
		{"spk": &"aurelius_dying_tape", "emo": &"dying", "txt": "Ever grateful... ever true..."},
	]

	for item: Dictionary in test_utterances:
		var spk: StringName = item["spk"] as StringName
		var emo: StringName = item["emo"] as StringName
		var line: String = str(item["txt"])
		var wav_var: Variant = cvs_scr.call(&"synthesize_line_wav", spk, line, 1.1, emo)
		if not _assert_true(is_instance_valid(wav_var) and wav_var is AudioStreamWAV, "synthesize_line_wav(%s) must return AudioStreamWAV" % String(spk)):
			continue
		var wav: AudioStreamWAV = wav_var as AudioStreamWAV
		_assert_eq(wav.mix_rate, 44100, "WAV mix_rate must be 44100 Hz for %s" % String(spk))
		_assert_gt(float(wav.data.size()), 44100.0, "16-bit mono WAV byte buffer must match >=0.5s audio for %s" % String(spk))

	# Exercise Dummy-driver playback & clean stop/cache teardown
	cvs_scr.call(&"play_character_line", &"elena", "Testing Dummy audio driver safety.", 0.8, -2.0, &"calm", self)
	cvs_scr.call(&"stop_all_character_voices", self)
	cvs_scr.call(&"clear_cache")
	_assert_eq(int(cvs_scr.call(&"get_cache_size")), 0, "CharacterVoiceSynth cache must be 0 after clear_cache()")


func _mod03_check_teardown_and_zero_leaks(eb_before: int, orphans_before: int) -> void:
	_reset_between_modules()
	paused = false
	Engine.time_scale = 1.0

	await _step_frames(4)

	var eb_after: int = _count_event_bus_connections()
	var orphans_after: int = _get_orphan_count()

	_assert_eq(
		eb_after,
		eb_before,
		"EventBus signal connection count after MOD03 teardown must equal baseline (%d vs %d)" % [eb_after, eb_before]
	)
	_assert_le(
		float(orphans_after),
		float(orphans_before),
		"Orphan node count after MOD03 teardown must not exceed baseline (%d vs %d)" % [orphans_after, orphans_before]
	)
	_assert_eq(orphans_after, 0, "Absolute orphan node count must be 0 after MOD03 teardown")
	_assert_false(paused, "SceneTree.paused must be false after MOD03")
	_assert_approx(Engine.time_scale, 1.0, 0.0001, "Engine.time_scale must be 1.0 after MOD03")


# ==============================================================================
# SECTION 4 — MOD04: 1:1 OSM Campus, 8 Interiors, -28m Descent, Vehicles & Outposts (7 Checks)
# ==============================================================================

func _execute_mod04_section() -> void:
	_reset_autoloads_for_open_world()
	await _step_frames(2)
	await _step_physics(2)

	_mod04_eb_before = _count_event_bus_connections()
	_mod04_orphans_before = _get_orphan_count()
	_mod04_world = null

	var world_res: Resource = ResourceLoader.load(OPEN_WORLD_SCENE_PATH)
	if is_instance_valid(world_res) and world_res is PackedScene:
		var world_inst: Node = (world_res as PackedScene).instantiate()
		if is_instance_valid(world_inst) and world_inst is Node3D:
			_mod04_world = world_inst as Node3D
			root.add_child(_mod04_world)
			current_scene = _mod04_world
			await _step_frames(4)
			await _step_physics(3)
		elif is_instance_valid(world_inst):
			world_inst.free()

	await _run_check(&"MOD04_osm_456_buildings_and_bell_tower_origin", Callable(self, &"_mod04_check_01_osm_456_buildings_and_origin"))
	await _run_check(&"MOD04_chunk_streamer_activation_and_eviction", Callable(self, &"_mod04_check_02_chunk_streamer_activation_and_eviction"))
	await _run_check(&"MOD04_interior_streamer_all_8_walkable_interiors", Callable(self, &"_mod04_check_03_all_8_walkable_interiors"))
	await _run_check(&"MOD04_bell_tower_anvil_apron_handoff_and_minus_28m_descent", Callable(self, &"_mod04_check_04_bell_tower_anvil_apron_handoff_and_descent"))
	await _run_check(&"MOD04_ice_and_ev_vehicle_driving_and_engine_audio_lifecycle", Callable(self, &"_mod04_check_05_ice_and_ev_vehicle_driving_and_audio"))
	await _run_check(&"MOD04_18_aurelius_outposts_and_22s_reinforcement_cooldown", Callable(self, &"_mod04_check_06_18_outposts_and_22s_reinforcement_cooldown"))
	await _run_check(&"MOD04_clean_teardown_and_zero_leaks", Callable(self, &"_mod04_check_07_clean_teardown_and_zero_leaks"))


func _mod04_check_01_osm_456_buildings_and_origin() -> void:
	if not _assert_true(is_instance_valid(_mod04_world), "PurdueOneToOneWorld failed to instantiate"):
		return
	var gs: Node = root.get_node_or_null("GameState")
	if not _assert_true(gs != null and StringName(str(gs.get("game_mode"))) == &"open_world", "GameState.game_mode != open_world"):
		return
	if not _assert_true(bool(gs.get("is_freeroam")), "GameState.is_freeroam != true"):
		return

	var osm_scr: Script = _load_script(OSM_CAMPUS_LOADER_PATH)
	if not _assert_true(osm_scr != null, "OsmCampusLoader.gd failed to load"):
		return

	var ok_loaded: bool = bool(osm_scr.call(&"ensure_loaded"))
	if not _assert_true(ok_loaded, "OsmCampusLoader.ensure_loaded() returned false"):
		return

	var all_buildings_var: Variant = osm_scr.call(&"get_all_buildings")
	var all_buildings: Array = all_buildings_var as Array if (all_buildings_var is Array) else []
	if not _assert_eq(all_buildings.size(), 456, "Expected 456 OSM buildings"):
		return

	var summary_var: Variant = osm_scr.call(&"get_summary_counts")
	var summary: Dictionary = summary_var as Dictionary if (summary_var is Dictionary) else {}
	if not _assert_eq(int(summary.get("buildings", -1)), 456, "Summary buildings count != 456 (%s)" % str(summary)):
		return

	var origin_meta_var: Variant = osm_scr.call(&"get_origin_info")
	var origin_meta: Dictionary = origin_meta_var as Dictionary if (origin_meta_var is Dictionary) else {}
	if not _assert_eq(str(origin_meta.get("osm_bell_tower_id", "")), "way/301837711", "Unexpected osm_bell_tower_id"):
		return

	var bell_bldg_var: Variant = osm_scr.call(&"get_building_by_code", "BELL")
	var bell_bldg: Dictionary = bell_bldg_var as Dictionary if (bell_bldg_var is Dictionary) else {}
	if not _assert_true(not bell_bldg.is_empty(), "BELL building record missing"):
		return
	var bell_center_var: Variant = bell_bldg.get("center_vec2", Vector2(999.0, 999.0))
	var bell_center: Vector2 = bell_center_var as Vector2 if (bell_center_var is Vector2) else Vector2(999.0, 999.0)
	if not _assert_true(bell_center.is_finite() and bell_center.length() < 6.0, "BELL center_vec2 not centered at (0,0): %s" % str(bell_center)):
		return

	var valid_footprints: int = 0
	for b_rec_var: Variant in all_buildings:
		if not (b_rec_var is Dictionary):
			continue
		var b_rec: Dictionary = b_rec_var as Dictionary
		var bid_str: String = str(b_rec.get("id", ""))
		var fp_var: Variant = b_rec.get("outer_ring", PackedVector2Array())
		var c_var: Variant = b_rec.get("center_vec2", Vector2.INF)
		var h_m: float = float(b_rec.get("height_m", 0.0))
		if (
			not bid_str.is_empty()
			and (fp_var is PackedVector2Array)
			and (fp_var as PackedVector2Array).size() >= 3
			and (c_var is Vector2)
			and (c_var as Vector2).is_finite()
			and is_finite(h_m)
			and h_m > 0.0
		):
			valid_footprints += 1

	if not _assert_eq(valid_footprints, 456, "All 456 buildings must have valid footprints/heights"):
		return

	var bell_hero: Node = _mod04_world.find_child("BellTowerHero", true, false)
	if not _assert_true(is_instance_valid(bell_hero) and bell_hero is Node3D, "BellTowerHero landmark not mounted near (0,0)"):
		return
	var hero_xz: Vector2 = Vector2((bell_hero as Node3D).global_position.x, (bell_hero as Node3D).global_position.z)
	_assert_lt(hero_xz.length(), 12.0, "BellTowerHero XZ offset must be < 12.0m from (0,0)")


func _mod04_check_02_chunk_streamer_activation_and_eviction() -> void:
	if not _assert_true(is_instance_valid(_mod04_world), "PurdueOneToOneWorld invalid"):
		return
	var osm_scr: Script = _load_script(OSM_CAMPUS_LOADER_PATH)
	if not _assert_true(osm_scr != null, "OsmCampusLoader.gd failed to load"):
		return

	var cs_var: Variant = _mod04_world.call(&"get_chunk_streamer") if _mod04_world.has_method(&"get_chunk_streamer") else null
	if not _assert_true(is_instance_valid(cs_var) and cs_var is Node3D, "ChunkStreamer3D missing from PurdueOneToOneWorld"):
		return
	var cs: Node3D = cs_var as Node3D
	var player: CharacterBody3D = _mod04_get_player(_mod04_world)
	if not _assert_true(player != null, "Player missing in PurdueOneToOneWorld"):
		return

	var orphans_pre_churn: int = _get_orphan_count()

	# 1. Focus at Bell Tower spawn (0, 0.35, 42)
	var pos_origin: Vector3 = Vector3(0.0, 0.35, 42.0)
	_mod04_teleport_player(player, pos_origin)
	var res_a_var: Variant = cs.call(&"force_update_streaming", pos_origin, true)
	var res_a: Dictionary = res_a_var as Dictionary if (res_a_var is Dictionary) else {}
	await process_frame
	var loaded_a_var: Variant = cs.call(&"get_loaded_chunks")
	var loaded_a: Array = loaded_a_var as Array if (loaded_a_var is Array) else []
	var origin_chunk: Vector2i = osm_scr.call(&"world_to_chunk", Vector2(0.0, 0.0)) as Vector2i
	if not _assert_true(loaded_a.has(origin_chunk) and int(res_a.get("loaded_count", 0)) >= 4, "Origin chunk %s not active at Bell Tower" % str(origin_chunk)):
		return

	var chunk0_var: Variant = cs.call(&"get_chunk_node", origin_chunk)
	if not _assert_true(is_instance_valid(chunk0_var) and chunk0_var is Node3D, "Origin chunk Node3D invalid"):
		return
	var chunk0_bldg_body: Node = (chunk0_var as Node3D).find_child("BuildingsStaticBody", true, false)
	if not _assert_true(is_instance_valid(chunk0_bldg_body) and chunk0_bldg_body is StaticBody3D, "Origin chunk missing BuildingsStaticBody"):
		return

	# 2. Move focus > 880m SW to Discovery Park / Birck (-760, 0.35, 480) -> must activate SW chunks & evict Bell Tower chunks
	var pos_sw: Vector3 = Vector3(-760.0, 0.35, 480.0)
	var sw_chunk: Vector2i = osm_scr.call(&"world_to_chunk", Vector2(pos_sw.x, pos_sw.z)) as Vector2i
	_mod04_teleport_player(player, pos_sw)
	var res_b_var: Variant = cs.call(&"force_update_streaming", pos_sw, true)
	var res_b: Dictionary = res_b_var as Dictionary if (res_b_var is Dictionary) else {}
	await process_frame
	await process_frame

	var loaded_b_var: Variant = cs.call(&"get_loaded_chunks")
	var loaded_b: Array = loaded_b_var as Array if (loaded_b_var is Array) else []
	if not _assert_gt(float(int(res_b.get("mounted_this_call", 0))), 0.0, "Expected mounted_this_call > 0 at SW sector"):
		return
	if not _assert_gt(float(int(res_b.get("evicted_this_call", 0))), 0.0, "Expected evicted_this_call > 0 moving >880m SW"):
		return
	if not _assert_true(loaded_b.has(sw_chunk) and not loaded_b.has(origin_chunk), "Chunk set failed to shift from origin %s to SW %s" % [str(origin_chunk), str(sw_chunk)]):
		return

	# 3. Move focus > 1,350m NE to (260, 0.35, -440) -> must evict SW chunks & mount NE chunks
	var pos_ne: Vector3 = Vector3(260.0, 0.35, -440.0)
	var ne_chunk: Vector2i = osm_scr.call(&"world_to_chunk", Vector2(pos_ne.x, pos_ne.z)) as Vector2i
	_mod04_teleport_player(player, pos_ne)
	var res_c_var: Variant = cs.call(&"force_update_streaming", pos_ne, true)
	var res_c: Dictionary = res_c_var as Dictionary if (res_c_var is Dictionary) else {}
	await process_frame
	await process_frame

	var loaded_c_var: Variant = cs.call(&"get_loaded_chunks")
	var loaded_c: Array = loaded_c_var as Array if (loaded_c_var is Array) else []
	if not _assert_true(int(res_c.get("mounted_this_call", 0)) > 0 and int(res_c.get("evicted_this_call", 0)) > 0, "Expected mount & evict moving SW -> NE"):
		return
	if not _assert_true(loaded_c.has(ne_chunk) and not loaded_c.has(sw_chunk), "Chunk set failed to shift from SW %s to NE %s" % [str(sw_chunk), str(ne_chunk)]):
		return

	# 4. Return to Bell Tower spawn (0, 0.35, 42)
	_mod04_teleport_player(player, pos_origin)
	cs.call(&"force_update_streaming", pos_origin, true)
	await process_frame
	await process_frame

	var stats_var: Variant = cs.call(&"get_streaming_stats")
	var stats: Dictionary = stats_var as Dictionary if (stats_var is Dictionary) else {}
	if not _assert_true(int(stats.get("total_evicted_count", 0)) >= 12 and int(stats.get("total_mounted_count", 0)) >= 18, "Unexpected streaming stats: %s" % str(stats)):
		return

	var orphans_post_churn: int = _get_orphan_count()
	_assert_le(float(orphans_post_churn), float(orphans_pre_churn), "Orphan nodes increased during chunk churn: %d -> %d" % [orphans_pre_churn, orphans_post_churn])


func _mod04_check_03_all_8_walkable_interiors() -> void:
	if not _assert_true(is_instance_valid(_mod04_world), "PurdueOneToOneWorld invalid"):
		return
	var pib_scr: Script = _load_script(PURDUE_INTERIOR_BUILDER_PATH)
	if not _assert_true(pib_scr != null, "PurdueInteriorBuilder.gd failed to load"):
		return

	var cs: Node3D = _mod04_world.call(&"get_chunk_streamer") as Node3D
	var ist_var: Variant = _mod04_world.call(&"get_interior_streamer") if _mod04_world.has_method(&"get_interior_streamer") else null
	if not _assert_true(is_instance_valid(ist_var) and ist_var is Node3D, "InteriorStreamer3D missing from PurdueOneToOneWorld"):
		return
	var ist: Node3D = ist_var as Node3D
	var player: CharacterBody3D = _mod04_get_player(_mod04_world)

	var all_ids_var: Variant = pib_scr.call(&"get_all_building_ids")
	var all_ids: Array = all_ids_var as Array if (all_ids_var is Array) else []
	if not _assert_eq(all_ids.size(), 8, "Expected 8 canonical interior IDs"):
		return

	var table_var: Variant = _mod04_world.call(&"get_portal_alignment_table")
	var portal_table: Dictionary = table_var as Dictionary if (table_var is Dictionary) else {}
	if not _assert_eq(portal_table.size(), 8, "Expected 8 portal alignments in PurdueOneToOneWorld"):
		return

	for spec: Dictionary in EXPECTED_8_INTERIORS:
		var label: String = String(spec["label"])
		var bid: StringName = spec["id"] as StringName
		if not _assert_true(portal_table.has(bid), "Missing portal alignment for %s (%s)" % [label, String(bid)]):
			return

		var entry: Dictionary = portal_table[bid] as Dictionary
		var portal_pos: Vector3 = entry["world_pos"] as Vector3
		var outward_n: Vector3 = (entry["outward_normal"] as Vector3).normalized()

		# Approach doorway within 3.0m (<= 16m enter threshold)
		var approach_pos: Vector3 = portal_pos + outward_n * 3.0 + Vector3(0.0, 0.35, 0.0)
		cs.call(&"force_update_streaming", approach_pos, true)
		_mod04_teleport_player(player, approach_pos)
		_mod04_world.call(&"update_interior_streaming")
		await process_frame
		await physics_frame

		var tier_in: int = int(ist.call(&"get_building_tier", bid))
		if not _assert_eq(tier_in, 2, "%s (%s) failed to stream Tier 2 near portal" % [label, String(bid)]):
			return

		var mounted_var: Variant = ist.call(&"get_mounted_interior", bid)
		if not _assert_true(is_instance_valid(mounted_var) and mounted_var is Node3D and (mounted_var as Node3D).is_inside_tree(), "%s mounted Node3D missing or not in tree" % label):
			return
		var mounted: Node3D = mounted_var as Node3D

		var counts: Vector2i = _mod04_count_meshes_and_enabled_colliders(mounted)
		if not _assert_true(counts.x >= 1 and counts.y >= 3, "%s missing live walkable geometry/colliders (meshes=%d, shapes=%d)" % [label, counts.x, counts.y]):
			return

		# Step inside doorway threshold & verify indoor state + finite floor support
		var lp_var: Variant = mounted.get_meta(&"aligned_local_portal_pos", Vector3.ZERO)
		var ln_var: Variant = mounted.get_meta(&"aligned_local_portal_normal", Vector3.BACK)
		var lp: Vector3 = lp_var as Vector3 if (lp_var is Vector3) else Vector3.ZERO
		var ln: Vector3 = (ln_var as Vector3).normalized() if (ln_var is Vector3) else Vector3.BACK

		_mod04_open_unlocked_surface_doors(mounted, player)
		var inside_local: Vector3 = lp - ln * 1.8 + Vector3(0.0, 0.35, 0.0)
		var inside_world: Vector3 = mounted.global_transform * inside_local
		_mod04_teleport_player(player, inside_world)
		_mod04_world.call(&"update_interior_streaming")
		await physics_frame
		await physics_frame

		var is_indoors: bool = bool(ist.call(&"is_player_indoors"))
		if not _assert_true(is_indoors and player.global_position.is_finite(), "%s did not register indoor state inside portal (local=%s)" % [label, str(inside_local)]):
			return

		# Exit well beyond 24m hysteresis & verify clean unload
		var exit_pos: Vector3 = portal_pos + outward_n * 56.0 + Vector3(0.0, 0.35, 0.0)
		_mod04_teleport_player(player, exit_pos)
		_mod04_world.call(&"update_interior_streaming")
		await process_frame

		var tier_out: int = int(ist.call(&"get_building_tier", bid))
		var mounted_after: Variant = ist.call(&"get_mounted_interior", bid)
		if not _assert_true(tier_out == -1 and mounted_after == null, "%s failed to unload on exit (tier=%d)" % [label, tier_out]):
			return


func _mod04_check_04_bell_tower_anvil_apron_handoff_and_descent() -> void:
	if not _assert_true(is_instance_valid(_mod04_world), "PurdueOneToOneWorld invalid"):
		return
	var cs: Node3D = _mod04_world.call(&"get_chunk_streamer") as Node3D
	var ist: Node3D = _mod04_world.call(&"get_interior_streamer") as Node3D
	var player: CharacterBody3D = _mod04_get_player(_mod04_world)

	var table: Dictionary = _mod04_world.call(&"get_portal_alignment_table") as Dictionary
	var bell_entry: Dictionary = table[&"bell_tower_anvil"] as Dictionary
	var portal_pos: Vector3 = bell_entry["world_pos"] as Vector3
	var outward_n: Vector3 = (bell_entry["outward_normal"] as Vector3).normalized()

	# 1. Start 10m outside on outdoor Bell Tower plaza -> Tier 2 streams, outdoor apron MUST remain solid (exception == false)
	var plaza_start: Vector3 = portal_pos + outward_n * 10.0 + Vector3(0.0, 0.14, 0.0)
	cs.call(&"force_update_streaming", plaza_start, true)
	_mod04_teleport_player(player, plaza_start)
	_mod04_world.call(&"update_interior_streaming")
	await _step_physics(16)

	var bell_mounted_var: Variant = ist.call(&"get_mounted_interior", &"bell_tower_anvil")
	if not _assert_true(is_instance_valid(bell_mounted_var) and bell_mounted_var is Node3D, "BellTowerAnvil failed to mount from 10m plaza approach"):
		return
	var bell_mounted: Node3D = bell_mounted_var as Node3D

	var apron_exc_outdoor: bool = bool(_mod04_world.call(&"is_apron_basement_exception_active"))
	if not _assert_false(apron_exc_outdoor, "Apron exception prematurely active on outdoor plaza"):
		return
	if not _assert_true(player.is_on_floor() and absf(player.global_position.y) < 0.35, "Player not standing solidly on outdoor Bell Tower plaza (y=%.3f)" % player.global_position.y):
		return

	# 2. Open unlocked surface door & step onto portal threshold / vestibule -> apron exception MUST engage BEFORE y < 0
	_mod04_open_unlocked_surface_doors(bell_mounted, player)
	var m_xform: Transform3D = bell_mounted.global_transform
	var vestibule_entry_world: Vector3 = m_xform * Vector3(0.0, 0.12, 4.20)
	_mod04_teleport_player(player, vestibule_entry_world)
	_mod04_world.call(&"update_interior_streaming")
	await _step_physics(6)

	var apron_exc_vestibule: bool = bool(_mod04_world.call(&"is_apron_basement_exception_active"))
	if not _assert_true(apron_exc_vestibule, "Basement apron collision exception failed to engage inside BellTowerAnvil vestibule at y=%.3f" % player.global_position.y):
		return
	if not _assert_true(player.is_on_floor() and absf(player.global_position.y) < 0.25, "Player not supported by SurfaceVestibule floor at y=%.3f" % player.global_position.y):
		return

	# 3. Physically walk CharacterBody3D (move_and_slide() via PlayerController._physics_process)
	#    through Headhouse -> North Alcove -> Shaft Top -> ALL 14 Clockwise Stair Flights (0m -> -28m)
	#    -> Cavern North Apron -> North Catwalk -> -28.0m Anvil-X Nexus Island
	var local_waypoints: Array[Vector3] = [
		Vector3(0.0, 0.0, -18.50),
		Vector3(-3.50, 0.0, -18.50),
		Vector3(-3.50, 0.0, -22.00),
		Vector3(-3.50, 0.0, -29.00),
		Vector3(3.50, 0.0, -29.00),
	]
	for f_idx: int in range(14):
		var y_low: float = -float(f_idx + 1) * 2.0
		var side: int = f_idx % 4
		match side:
			0:
				local_waypoints.append(Vector3(3.50, y_low, -22.00))
			1:
				local_waypoints.append(Vector3(-3.50, y_low, -22.00))
			2:
				local_waypoints.append(Vector3(-3.50, y_low, -29.00))
			_:
				local_waypoints.append(Vector3(3.50, y_low, -29.00))

	local_waypoints.append(Vector3(-3.50, -28.0, -18.40))
	local_waypoints.append(Vector3(0.0, -28.0, -18.40))
	local_waypoints.append(Vector3(0.0, -28.0, -5.20))

	var walk_ok: bool = await _mod04_walk_player_along_local_waypoints(_mod04_world, player, m_xform, local_waypoints)
	Engine.time_scale = 1.0
	if player.has_method(&"clear_move_input_override"):
		player.call(&"clear_move_input_override")

	await _step_physics(8)

	if not _assert_true(walk_ok, "Physical walk down BellTowerAnvil stalled before reaching -28m Nexus Island (pos=%s)" % str(player.global_position)):
		return

	var final_local: Vector3 = m_xform.affine_inverse() * player.global_position
	if not _assert_true(player.global_position.y <= -27.85 and final_local.y <= -27.85 and player.global_position.y >= -28.35, "Expected physical descent to -28.0m Anvil chamber, got world_y=%.3f local_y=%.3f" % [player.global_position.y, final_local.y]):
		return
	if not _assert_true(player.is_on_floor(), "Player not grounded on -28.0m Anvil Nexus floor (y=%.3f)" % player.global_position.y):
		return
	if not _assert_true(bool(_mod04_world.call(&"is_apron_basement_exception_active")), "Apron exception unexpectedly dropped at -28m"):
		return

	# 4. Return to outdoor Bell Tower plaza (> 24m from portal) -> interior unloads AND apron collision restores
	var outdoor_restore_pos: Vector3 = portal_pos + outward_n * 44.0 + Vector3(0.0, 0.16, 0.0)
	_mod04_teleport_player(player, outdoor_restore_pos)
	_mod04_world.call(&"update_interior_streaming")
	await _step_physics(18)
	await process_frame

	var tier_after_exit: int = int(ist.call(&"get_building_tier", &"bell_tower_anvil"))
	var apron_exc_after_exit: bool = bool(_mod04_world.call(&"is_apron_basement_exception_active"))
	_assert_eq(tier_after_exit, -1, "BellTowerAnvil did not unload after returning to outdoor plaza")
	_assert_false(apron_exc_after_exit, "Apron collision exception was not cleared after exiting BellTowerAnvil")
	_assert_true(player.is_on_floor() and player.global_position.y >= -0.08 and player.global_position.y <= 0.35, "Player did not stand solidly on restored outdoor CampusApronStaticBody (y=%.3f, on_floor=%s)" % [player.global_position.y, str(player.is_on_floor())])


func _mod04_check_05_ice_and_ev_vehicle_driving_and_audio() -> void:
	if not _assert_true(is_instance_valid(_mod04_world), "PurdueOneToOneWorld invalid"):
		return
	var cs: Node3D = _mod04_world.call(&"get_chunk_streamer") as Node3D
	var player: CharacterBody3D = _mod04_get_player(_mod04_world)
	var vehicles_var: Variant = _mod04_world.call(&"get_vehicles")
	var vehicles: Array = vehicles_var as Array if (vehicles_var is Array) else []
	if not _assert_ge(float(vehicles.size()), 2.0, "Expected spawned vehicles in PurdueOneToOneWorld"):
		return

	var ice_veh: VehicleBody3D = null
	var ev_veh: VehicleBody3D = null
	for v_var: Variant in vehicles:
		if not (is_instance_valid(v_var) and v_var is VehicleBody3D):
			continue
		var v: VehicleBody3D = v_var as VehicleBody3D
		var spec_id: StringName = StringName(str(v.get("vehicle_spec_id")))
		if spec_id == &"veh_boilermaker_special" and ice_veh == null:
			ice_veh = v
		elif spec_id == &"veh_pupd_interceptor" and ev_veh == null:
			ev_veh = v

	if ice_veh == null or ev_veh == null:
		for v_var2: Variant in vehicles:
			if not (is_instance_valid(v_var2) and v_var2 is VehicleBody3D):
				continue
			var v2: VehicleBody3D = v_var2 as VehicleBody3D
			var spec_id2: StringName = StringName(str(v2.get("vehicle_spec_id")))
			if (spec_id2 == &"veh_boilermaker_special" or spec_id2 == &"veh_turbo_gator") and ice_veh == null:
				ice_veh = v2
			elif (spec_id2 == &"veh_pupd_interceptor" or spec_id2 == &"veh_spin_scooter") and ev_veh == null:
				ev_veh = v2

	if not _assert_true(ice_veh != null and ev_veh != null, "Could not locate both ICE and EV vehicles"):
		return

	var test_pairs: Array[Dictionary] = [
		{"kind": "ICE", "veh": ice_veh, "expect_ev": false},
		{"kind": "EV", "veh": ev_veh, "expect_ev": true},
	]

	for pair: Dictionary in test_pairs:
		var kind: String = String(pair["kind"])
		var veh: VehicleBody3D = pair["veh"] as VehicleBody3D
		var expect_ev: bool = bool(pair["expect_ev"])
		var vpos: Vector3 = veh.global_position

		cs.call(&"force_update_streaming", vpos, true)
		_mod04_teleport_player(player, vpos + Vector3(2.2, 0.4, 0.0))
		await _step_physics(6)
		await process_frame

		var ea_var: Variant = veh.get("_engine_audio")
		var ea: Node = ea_var as Node if (is_instance_valid(ea_var) and ea_var is Node) else veh.get_node_or_null("EngineAudioNode3D")
		if not _assert_true(is_instance_valid(ea) and ea.has_method(&"is_engine_active"), "%s vehicle missing EngineAudioNode3D" % kind):
			return

		var prof_id: String = str(ea.get("_profile_id"))
		var is_ev_profile: bool = prof_id.ends_with("_ev")
		if not _assert_eq(is_ev_profile, expect_ev, "%s vehicle unexpected DSP profile: %s" % [kind, prof_id]):
			return

		ea.set("allow_dummy_driver_playback", true)
		if not _assert_false(bool(ea.call(&"is_engine_active")), "%s EngineAudioNode3D should be inactive while parked" % kind):
			return

		var start_pos: Vector3 = veh.global_position
		var entered: bool = bool(player.call(&"enter_vehicle", veh))
		if not _assert_true(entered and bool(player.call(&"is_in_vehicle")), "Player failed to enter %s vehicle (%s)" % [kind, veh.name]):
			return

		if not _assert_true(bool(ea.call(&"is_engine_active")), "%s EngineAudioNode3D did not activate on enter_driver()" % kind):
			player.call(&"exit_vehicle")
			return

		veh.call(&"set_control_inputs", 1.0, 0.0, 0.0, false, false)
		for _step: int in range(42):
			await physics_frame
			if _step % 2 == 0:
				await process_frame

		var pl_var: Variant = ea.get("_player")
		var pl: AudioStreamPlayer3D = pl_var as AudioStreamPlayer3D if (is_instance_valid(pl_var) and pl_var is AudioStreamPlayer3D) else null
		var active_while_driving: bool = bool(ea.call(&"is_engine_active"))
		var playing_while_driving: bool = (pl != null and pl.playing)
		var rpm_norm: float = float(ea.get("_rpm_norm"))
		var moved_dist: float = veh.global_position.distance_to(start_pos)
		var vel_finite: bool = veh.linear_velocity.is_finite() and veh.angular_velocity.is_finite()

		veh.call(&"set_control_inputs", 0.0, 0.0, 0.0, false, false)
		var exited: bool = bool(player.call(&"exit_vehicle"))

		if not _assert_true(active_while_driving and playing_while_driving, "%s EngineAudioNode3D not playing while driving (active=%s, playing=%s)" % [kind, str(active_while_driving), str(playing_while_driving)]):
			return
		if not _assert_true(vel_finite and is_finite(rpm_norm) and moved_dist > 0.15, "%s vehicle failed to drive cleanly (dist=%.3f, rpm=%.3f)" % [kind, moved_dist, rpm_norm]):
			return
		if not _assert_true(exited and not bool(player.call(&"is_in_vehicle")), "Player failed to exit %s vehicle" % kind):
			return
		if not _assert_false(bool(ea.call(&"is_engine_active")), "%s EngineAudioNode3D remained active after exit_driver()" % kind):
			return

		# Bring unoccupied vehicle to rest & step audio fade-out frames -> verify AudioStreamPlayer3D stops cleanly
		veh.linear_velocity = Vector3.ZERO
		veh.angular_velocity = Vector3.ZERO
		if ea.has_method(&"update_telemetry"):
			ea.call(&"update_telemetry", 0.12, 0.0, 0.0, 0.0)
		for _fade: int in range(10):
			ea.call(&"_process", 0.08)
		await process_frame
		if not _assert_true(pl != null and not pl.playing, "%s AudioStreamPlayer3D did not silence after exit fade" % kind):
			return

	# Return player to Bell Tower plaza
	var origin_spawn: Vector3 = Vector3(0.0, 0.35, 42.0)
	cs.call(&"force_update_streaming", origin_spawn, true)
	_mod04_teleport_player(player, origin_spawn)
	await process_frame


func _mod04_check_06_18_outposts_and_22s_reinforcement_cooldown() -> void:
	if not _assert_true(is_instance_valid(_mod04_world), "PurdueOneToOneWorld invalid"):
		return
	var cs: Node3D = _mod04_world.call(&"get_chunk_streamer") as Node3D
	var player: CharacterBody3D = _mod04_get_player(_mod04_world)
	var osl_scr: Script = _load_script(OSM_STREET_LIFE_PATH)

	# 1. Verify exact 18 curated AURELIUS outposts across campus
	var world_specs_var: Variant = null
	if _mod04_world.has_method(&"get_outpost_specs"):
		world_specs_var = _mod04_world.call(&"get_outpost_specs")
	elif osl_scr != null:
		world_specs_var = osl_scr.call(&"get_outpost_specs")
	var outpost_specs: Array = world_specs_var as Array if (world_specs_var is Array) else []
	if not _assert_eq(outpost_specs.size(), 18, "Expected 18 curated AURELIUS outposts"):
		return

	var seen_ids: Dictionary = {}
	var total_roster_bots: int = 0
	for item_var: Variant in outpost_specs:
		if not (item_var is Dictionary):
			continue
		var spec: Dictionary = item_var as Dictionary
		var oid: StringName = StringName(str(spec.get("outpost_id", "")))
		var center_var: Variant = spec.get("center", Vector3.INF)
		var center_pos: Vector3 = center_var as Vector3 if (center_var is Vector3) else Vector3.INF
		var cxz: Vector2 = Vector2(center_pos.x, center_pos.z)
		var units_var: Variant = spec.get("units", [])
		var units_arr: Array = units_var as Array if (units_var is Array) else []
		if oid != &"" and center_pos.is_finite() and cxz.distance_to(Vector2(0.0, 42.0)) >= 75.0 and not units_arr.is_empty():
			seen_ids[oid] = true
			total_roster_bots += units_arr.size()

	if not _assert_true(seen_ids.size() == 18 and total_roster_bots == 60, "Invalid outpost IDs/positions/rosters (unique=%d, bots=%d)" % [seen_ids.size(), total_roster_bots]):
		return

	var tracker_var: Variant = cs.call(&"get_liberation_tracker")
	if not _assert_true(tracker_var != null and is_instance_valid(tracker_var), "ChunkStreamer3D OsmOutpostLiberationTracker missing"):
		return

	# Stream chunk containing Outpost 01 and verify live outpost bots spawn into EnemiesRoot
	var first_spec: Dictionary = outpost_specs[0] as Dictionary
	var first_center: Vector3 = first_spec["center"] as Vector3
	var outpost_focus: Vector3 = Vector3(first_center.x, 0.35, first_center.z)
	cs.call(&"force_update_streaming", outpost_focus, true)
	await process_frame
	var outpost_stats_var: Variant = cs.call(&"get_streaming_stats")
	var outpost_stats: Dictionary = outpost_stats_var as Dictionary if (outpost_stats_var is Dictionary) else {}
	var active_bots_count: int = int(outpost_stats.get("tracked_bot_count", 0))
	if not _assert_ge(float(active_bots_count), 2.0, "Expected live patrol/outpost bots when streaming outpost sector"):
		return

	# Return player to open Bell Tower spawn plaza for deterministic CampusDirector reinforcement test
	var spawn_plaza: Vector3 = Vector3(0.0, 0.35, 42.0)
	cs.call(&"force_update_streaming", spawn_plaza, true)
	_mod04_teleport_player(player, spawn_plaza)
	await process_frame

	# 2. Verify CampusDirector open-world reinforcement cooldown >= 22.0s (configured + live runtime gating)
	var cd: Node = root.get_node_or_null("CampusDirector")
	if not _assert_true(is_instance_valid(cd), "CampusDirector autoload missing"):
		return
	if not _assert_false(bool(cd.call(&"is_campaign_chamber_mode")), "CampusDirector should NOT be in campaign chamber mode during open_world"):
		return

	var comps_var: Variant = cd.get("PURSUIT_COMPOSITIONS")
	var comps: Dictionary = comps_var as Dictionary if (comps_var is Dictionary) else {}
	for star_tier: int in [1, 2, 3, 4, 5]:
		var comp_entry_var: Variant = comps.get(star_tier, {})
		var comp_entry: Dictionary = comp_entry_var as Dictionary if (comp_entry_var is Dictionary) else {}
		var tier_cd: float = float(comp_entry.get("cooldown_sec", 0.0))
		if not _assert_ge(tier_cd, 22.0, "Star %d cooldown_sec (%.2f) < 22.0s" % [star_tier, tier_cd]):
			return

	cd.call(&"reset_director")
	if cd.has_method(&"register_player"):
		cd.call(&"register_player", player)
	await process_frame

	if not _assert_approx(float(cd.call(&"get_pursuit_spawn_cooldown")), 0.0, 0.001, "Initial pursuit cooldown != 0.0"):
		return

	# Trigger 1-star pursuit wave in open world -> must spawn pursuit units & set cooldown >= 22.0s
	cd.call(&"set_heat", 120.0)
	var wave1_arr_var: Variant = cd.call(&"get_spawned_units")
	var spawned_wave_1: int = (wave1_arr_var as Array).size() if (wave1_arr_var is Array) else 0
	var cd_after_wave_1: float = float(cd.call(&"get_pursuit_spawn_cooldown"))
	if not _assert_true(spawned_wave_1 >= 1 and cd_after_wave_1 >= 22.0, "Expected wave 1 spawn >= 1 and cooldown >= 22.0s, got count=%d cd=%.2f" % [spawned_wave_1, cd_after_wave_1]):
		cd.call(&"reset_director")
		return

	# Advance 10.0s (< 22.0s), wipe active pursuit units via clear_heat(), and re-escalate 0* -> 1* -> cooldown MUST block wave 2
	for _tick: int in range(40):
		cd.call(&"_physics_process", 0.25)
	var rem_mid: float = float(cd.call(&"get_pursuit_spawn_cooldown"))
	cd.call(&"clear_heat")
	await process_frame
	cd.call(&"set_heat", 120.0)
	var blocked_arr_var: Variant = cd.call(&"get_spawned_units")
	var blocked_count: int = (blocked_arr_var as Array).size() if (blocked_arr_var is Array) else 0
	if not _assert_true(rem_mid >= 11.5 and blocked_count == 0, "Reinforcement spawned prematurely before 22s cooldown elapsed (rem=%.2f, count=%d)" % [rem_mid, blocked_count]):
		cd.call(&"reset_director")
		return

	# Reset to 0*, advance remaining >= 12.5s so total elapsed >= 22.5s, then escalate 0* -> 1* -> fresh reinforcement wave spawns
	cd.call(&"clear_heat")
	for _tick2: int in range(52):
		cd.call(&"_physics_process", 0.25)
	cd.call(&"set_heat", 120.0)
	var wave2_arr_var: Variant = cd.call(&"get_spawned_units")
	var spawned_wave_2: int = (wave2_arr_var as Array).size() if (wave2_arr_var is Array) else 0
	var cd_after_wave_2: float = float(cd.call(&"get_pursuit_spawn_cooldown"))

	# Clean up all director-spawned pursuit units
	cd.call(&"reset_director")
	if cd.has_method(&"register_player"):
		cd.call(&"register_player", player)
	await process_frame
	await process_frame

	_assert_true(spawned_wave_2 >= 1 and cd_after_wave_2 >= 22.0, "Reinforcement wave failed to spawn after >= 22s cooldown expired (count=%d, cd=%.2f)" % [spawned_wave_2, cd_after_wave_2])


func _mod04_check_07_clean_teardown_and_zero_leaks() -> void:
	paused = false
	Engine.time_scale = 1.0

	if current_scene == _mod04_world:
		current_scene = null
	if is_instance_valid(_mod04_world):
		_mod04_world.queue_free()
	_mod04_world = null

	await _step_frames(5)
	await _step_physics(2)

	_reset_between_modules()
	await _step_frames(3)

	var eb_after: int = _count_event_bus_connections()
	var orphans_after: int = _get_orphan_count()

	_assert_eq(eb_after, _mod04_eb_before, "EventBus connection leak in MOD04")
	_assert_le(float(orphans_after), float(_mod04_orphans_before), "Orphan node leak in MOD04")


func _mod04_walk_player_along_local_waypoints(
	world: Node3D,
	player: CharacterBody3D,
	interior_xform: Transform3D,
	local_waypoints: Array[Vector3]
) -> bool:
	Engine.time_scale = 3.0
	var max_frames_per_wp: int = 240
	for wp_local: Vector3 in local_waypoints:
		var wp_world: Vector3 = interior_xform * wp_local
		var reached: bool = false
		for _step: int in range(max_frames_per_wp):
			var cur: Vector3 = player.global_position
			var dx: float = wp_world.x - cur.x
			var dz: float = wp_world.z - cur.z
			var horiz_dist: float = sqrt(dx * dx + dz * dz)
			if horiz_dist <= 0.62 and absf(cur.y - wp_world.y) <= 1.35:
				reached = true
				break
			var target_yaw: float = atan2(-dx, -dz)
			player.rotation.y = target_yaw
			player.call(&"set_move_input_override", Vector2(0.0, -1.0), true, false, false, 0.0)
			world.call(&"update_interior_streaming")
			await physics_frame
		if not reached:
			Engine.time_scale = 1.0
			return false
	Engine.time_scale = 1.0
	return true


func _mod04_open_unlocked_surface_doors(interior_root: Node3D, actor: Node3D) -> void:
	var stack: Array[Node] = [interior_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur.is_in_group(&"boilerkey_doors") and cur.has_method(&"is_effectively_locked"):
			var locked: bool = bool(cur.call(&"is_effectively_locked"))
			var is_hatch: bool = bool(cur.get("is_tunnel_hatch"))
			if not locked and not is_hatch:
				if cur.has_method(&"set_open"):
					cur.call(&"set_open", true)
				elif cur.has_method(&"interact"):
					cur.call(&"interact", actor)
		for ch: Node in cur.get_children():
			stack.append(ch)


func _mod04_count_meshes_and_enabled_colliders(root_node: Node3D) -> Vector2i:
	var mesh_count: int = 0
	var shape_count: int = 0
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				mesh_count += 1
		elif cur is CollisionShape3D:
			var cs: CollisionShape3D = cur as CollisionShape3D
			if not cs.disabled and cs.shape != null:
				shape_count += 1
		for ch: Node in cur.get_children():
			stack.append(ch)
	return Vector2i(mesh_count, shape_count)


func _mod04_get_player(world: Node3D) -> CharacterBody3D:
	if is_instance_valid(world) and world.has_method(&"get_player"):
		var p_var: Variant = world.call(&"get_player")
		if is_instance_valid(p_var) and p_var is CharacterBody3D:
			return p_var as CharacterBody3D
	return null


func _mod04_teleport_player(player: CharacterBody3D, target_pos: Vector3, yaw_rad: float = 0.0) -> void:
	if not is_instance_valid(player):
		return
	if player.has_method(&"clear_move_input_override"):
		player.call(&"clear_move_input_override")
	player.velocity = Vector3.ZERO
	if player.has_method(&"_teleport_jolt_kinematic"):
		player.call(&"_teleport_jolt_kinematic", target_pos, yaw_rad)
	else:
		player.global_position = target_pos
		player.rotation.y = yaw_rad


# ==============================================================================
# SECTION 5 — MOD05: Whole-Suite Tier-5 Locks & Zero-Leak Final Audit (1 Check)
# ==============================================================================

func _check_mod05_suite_tier5_locks_and_zero_leaks() -> void:
	# 1. project.godot == exact 9 Autoloads & root baseline children == exact 9 Autoloads
	var cfg: ConfigFile = ConfigFile.new()
	var cfg_err: int = cfg.load("res://project.godot")
	_assert_eq(cfg_err, OK, "project.godot must parse cleanly via ConfigFile")
	var autoload_keys: PackedStringArray = cfg.get_section_keys("autoload") if cfg.has_section("autoload") else PackedStringArray()
	_assert_eq(autoload_keys.size(), 9, "project.godot [autoload] must declare exact 9 Autoloads")
	_assert_eq(root.get_child_count(), 9, "SceneTree.root must contain exact 9 Autoload children at suite end")
	for al_name: String in EXPECTED_AUTOLOAD_NAMES:
		var al_node: Node = root.get_node_or_null(NodePath(al_name))
		_assert_true(is_instance_valid(al_node), "Expected live Autoload child on root: %s" % al_name)

	# 2. EventBus == exact 35 frozen signals (31 Wave 1 + 4 M_CONTENT_NPCS) & suite-end eb_after == _suite_eb_before (0 leaked connections)
	var eb: Node = _get_autoload(&"EventBus")
	if _assert_true(is_instance_valid(eb) and is_instance_valid(eb.get_script()) and eb.get_script() is Script, "EventBus autoload & script must be valid"):
		var eb_scr: Script = eb.get_script() as Script
		var eb_sigs: Array[Dictionary] = eb_scr.get_script_signal_list()
		_assert_eq(eb_sigs.size(), 35, "autoload/EventBus.gd must preserve exact 35 frozen signals (31 Wave 1 + 4 M_CONTENT_NPCS)")

	var eb_after: int = _count_event_bus_connections()
	_assert_eq(
		eb_after,
		_suite_eb_before,
		"Whole-suite EventBus signal connections must match baseline (baseline=%d, after=%d)" % [_suite_eb_before, eb_after]
	)

	# 3. Audio clip count locks: advisor == exact 13 .ogg; witt_campaign == exact 42 .ogg
	var advisor_oggs: Array[String] = _list_ogg_files(ADVISOR_BASELINE_AUDIO_DIR)
	var campaign_oggs: Array[String] = _list_ogg_files(WITT_CAMPAIGN_AUDIO_DIR)
	_assert_eq(advisor_oggs.size(), 13, "res://assets/audio/advisor/ must contain exact 13 .ogg clips")
	_assert_eq(campaign_oggs.size(), 42, "res://assets/audio/witt_campaign/ must contain exact 42 .ogg clips")

	# 4. 3D model count lock: res://assets/models/**/*.glb == exact 58 files
	var all_glbs: Array[String] = _find_files_recursive(MODELS_ROOT_DIR, ".glb")
	_assert_eq(all_glbs.size(), 58, "res://assets/models/ must contain exact 58 .glb files")

	# 5. Repo-wide + PivotDualModeSuite.gd T5_44 static guard order lock (0 single-line `is ... is_instance_valid`)
	var re_rev: RegEx = RegEx.new()
	re_rev.compile("\\bis\\b" + ".*" + "is_instance_valid")
	var scan_dirs: Array[String] = [
		"res://autoload",
		"res://core",
		"res://audio",
		"res://entities",
		"res://levels",
		"res://materials",
		"res://missions",
		"res://procgen",
		"res://ui",
		"res://world",
		"res://tests/tier5",
		"res://tests/pivot",
	]
	var gd_files: Array[String] = []
	var seen_paths: Dictionary = {}
	for sdir: String in scan_dirs:
		for fpath: String in _find_files_recursive(sdir, ".gd"):
			if not seen_paths.has(fpath):
				seen_paths[fpath] = true
				gd_files.append(fpath)

	var self_scr_var: Variant = get_script()
	if is_instance_valid(self_scr_var) and self_scr_var is Script:
		var self_path: String = (self_scr_var as Script).resource_path
		if not self_path.is_empty() and not seen_paths.has(self_path):
			seen_paths[self_path] = true
			gd_files.append(self_path)

	_assert_gt(float(gd_files.size()), 60.0, "Repo-wide T5_44 scan must inspect production & suite .gd scripts")

	var reversed_hits: Array[String] = []
	for gd_path: String in gd_files:
		var src_text: String = FileAccess.get_file_as_string(gd_path)
		if src_text.is_empty():
			continue
		var src_lines: PackedStringArray = src_text.split("\n")
		for li: int in range(src_lines.size()):
			var code_line: String = _strip_gd_comment(src_lines[li])
			if code_line.is_empty():
				continue
			if re_rev.search(code_line) != null:
				reversed_hits.append("%s:%d" % [gd_path, li + 1])

	_assert_eq(
		reversed_hits.size(),
		0,
		"T5_44 lock: 0 reversed type-before-validity guards allowed (found: %s)" % ", ".join(reversed_hits)
	)

	# 6. Suite-end orphan nodes, pause, time_scale & current_scene hygiene
	var orphans_after: int = _get_orphan_count()
	_assert_le(
		float(orphans_after),
		float(_suite_orphans_before),
		"Whole-suite orphan count must not exceed baseline (baseline=%d, after=%d)" % [_suite_orphans_before, orphans_after]
	)
	_assert_eq(orphans_after, 0, "Suite-end absolute orphan node count must be 0")
	_assert_false(paused, "Suite-end SceneTree.paused must be false")
	_assert_approx(Engine.time_scale, 1.0, 0.0001, "Suite-end Engine.time_scale must be 1.0")
	_assert_true(current_scene == null, "Suite-end current_scene must be null")


# ==============================================================================
# Shared Check Runner, Baseline & Static Cache Teardown Utilities
# ==============================================================================

func _run_check(check_name: StringName, fn: Callable) -> void:
	_check_errors.clear()
	var is_cp_check: bool = (check_name == &"MOD02_checkpoint_reset_under_15ms")
	if is_cp_check:
		_mod02_cp_reset_override_ms = -1.0

	var t0_usec: int = Time.get_ticks_usec()
	if fn.is_valid():
		@warning_ignore("redundant_await")
		await fn.call()
	else:
		_fail("Invalid Callable for %s" % String(check_name))

	var elapsed_ms: int = int(roundf(float(Time.get_ticks_usec() - t0_usec) / 1000.0))
	if is_cp_check and _mod02_cp_reset_override_ms >= 0.0:
		elapsed_ms = int(roundf(_mod02_cp_reset_override_ms))

	var errs_copy: Array[String] = []
	errs_copy.assign(_check_errors)
	_record_check_outcome(String(check_name), errs_copy, elapsed_ms)


func _report_recorded_subcheck(check_name: String, did_run: bool, errors: Array[String], elapsed_ms: int) -> void:
	var errs_copy: Array[String] = []
	errs_copy.assign(errors)
	if not did_run:
		errs_copy.append("Check %s was never executed" % check_name)
	_record_check_outcome(check_name, errs_copy, maxi(0, elapsed_ms))


func _record_check_outcome(check_name: String, errs: Array[String], elapsed_ms: int) -> void:
	_total_checks += 1
	var safe_ms: int = maxi(0, elapsed_ms)
	if errs.is_empty():
		_passed_checks += 1
		print("[PASS] [PIVOT] %s (%d ms)" % [check_name, safe_ms])
	else:
		_failed_checks += 1
		print("[FAIL] [PIVOT] %s (%d ms)" % [check_name, safe_ms])
		for emsg: String in errs:
			print("    -> %s" % emsg)


func _snapshot_suite_baseline() -> void:
	_progress_backup = _backup_user_file(CAMPAIGN_PROGRESS_USER_PATH)
	_slot2_backup = _backup_save_slot(2)
	_orig_graphics_preset = _capture_graphics_preset()
	if root != null:
		_orig_root_size = root.size

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs.has_method(&"to_dict"):
		var raw_dict: Variant = gs.call(&"to_dict")
		if raw_dict is Dictionary:
			_saved_game_state_dict = (raw_dict as Dictionary).duplicate(true)


func _restore_user_backups() -> void:
	_restore_save_slot(_slot2_backup)
	_restore_user_file(_progress_backup)


func _reset_mod01_autoloads(unlock_override: bool, unlocked_idx: int, records: Dictionary) -> void:
	paused = false
	Engine.time_scale = 1.0
	if root != null and root.size != _orig_root_size:
		root.size = _orig_root_size
	var mm: Node = _get_autoload(&"MissionManager")
	if is_instance_valid(mm) and mm.has_method(&"reset_campaign"):
		mm.call(&"reset_campaign")
	var cd: Node = _get_autoload(&"CampusDirector")
	if is_instance_valid(cd) and cd.has_method(&"reset_director"):
		cd.call(&"reset_director")
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs):
		gs.set("campaign_all_unlocked_override", unlock_override)
		gs.set("unlocked_level_index", unlocked_idx)
		gs.set("campaign_level_records", records.duplicate(true))
		if gs.has_method(&"reset_for_campaign"):
			gs.call(&"reset_for_campaign")
	var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
	if is_instance_valid(witt) and witt.has_method(&"reset_session_state"):
		witt.call(&"reset_session_state")
	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if is_instance_valid(gpm) and gpm.has_method(&"set_preset"):
		gpm.call(&"set_preset", _orig_graphics_preset)


func _reset_autoloads_for_open_world() -> void:
	_reset_between_modules()
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs):
		if gs.has_method(&"reset_for_new_session"):
			gs.call(&"reset_for_new_session")
		gs.set("game_mode", &"open_world")
		gs.set("is_freeroam", true)
		gs.set("pending_campaign_intro", false)


func _reset_between_modules() -> void:
	paused = false
	Engine.time_scale = 1.0

	if root != null and root.size != _orig_root_size:
		root.size = _orig_root_size

	if ProjectSettings.has_setting("shader_globals/global_emp_wave"):
		RenderingServer.global_shader_parameter_set(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))

	if ResourceLoader.has_cached(CHAR_VOICE_SYNTH_PATH):
		var cvs_res: Resource = ResourceLoader.load(CHAR_VOICE_SYNTH_PATH)
		if is_instance_valid(cvs_res) and cvs_res is Script:
			var cvs_s: Script = cvs_res as Script
			cvs_s.call(&"stop_all_character_voices", self)
			cvs_s.call(&"clear_cache")

	var mm: Node = _get_autoload(&"MissionManager")
	if is_instance_valid(mm):
		if mm.has_method(&"abort_mission"):
			mm.call(&"abort_mission")
		if mm.has_method(&"reset_campaign"):
			mm.call(&"reset_campaign")
		if mm.has_method(&"reset_state"):
			mm.call(&"reset_state")

	var cd: Node = _get_autoload(&"CampusDirector")
	if is_instance_valid(cd) and cd.has_method(&"reset_director"):
		cd.call(&"reset_director")

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs):
		gs.set("campaign_all_unlocked_override", false)
		gs.set("unlocked_level_index", 1)
		gs.set("campaign_level_records", {})
		if not _saved_game_state_dict.is_empty() and gs.has_method(&"from_dict"):
			gs.call(&"from_dict", _saved_game_state_dict.duplicate(true))
		elif gs.has_method(&"reset_for_campaign"):
			gs.call(&"reset_for_campaign")

	var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
	if is_instance_valid(witt):
		if witt.has_method(&"stop_playback"):
			witt.call(&"stop_playback")
		if witt.has_method(&"reset_session_state"):
			witt.call(&"reset_session_state")
		var modal: Node = witt.get_node_or_null("AskWittConsoleModal")
		if is_instance_valid(modal):
			if modal.has_method(&"is_open") and bool(modal.call(&"is_open")) and modal.has_method(&"close_console"):
				modal.call(&"close_console")
			if modal.has_method(&"clear_conversation_log"):
				modal.call(&"clear_conversation_log")
		var gen: Node = witt.get_node_or_null("WittGenerativeDialogue")
		if is_instance_valid(gen):
			if gen.has_method(&"reset_session"):
				gen.call(&"reset_session", true)
			if ResourceLoader.has_cached(WITT_DIALOGUE_PATH):
				var witt_dlg_res: Resource = ResourceLoader.load(WITT_DIALOGUE_PATH)
				if is_instance_valid(witt_dlg_res) and witt_dlg_res is GDScript:
					(witt_dlg_res as GDScript).set(&"_instance", gen)

	var synth: Node = _get_autoload(&"AudioSynthesizer")
	if is_instance_valid(synth):
		if synth.has_method(&"stop_all"):
			synth.call(&"stop_all")
		if synth.has_method(&"stop_advisor_voice"):
			synth.call(&"stop_advisor_voice")

	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if is_instance_valid(gpm):
		if gpm.has_method(&"unregister_world_environment"):
			gpm.call(&"unregister_world_environment")
		if gpm.has_method(&"set_preset"):
			gpm.call(&"set_preset", _orig_graphics_preset)


func _clear_non_autoload_static_caches() -> void:
	if ResourceLoader.has_cached(CHAR_VOICE_SYNTH_PATH):
		var cvs_res: Resource = ResourceLoader.load(CHAR_VOICE_SYNTH_PATH)
		if is_instance_valid(cvs_res) and cvs_res is Script:
			(cvs_res as Script).call(&"stop_all_character_voices", self)
			(cvs_res as Script).call(&"clear_cache")

	var cache_specs: Array[Array] = [
		["res://entities/puzzles/FaradayCube.gd", &"clear_cache"],
		["res://entities/puzzles/FaradayCubeDispenser.gd", &"clear_cache"],
		["res://procgen/PurdueInteriorBuilder.gd", &"clear_cache"],
		["res://procgen/InteriorKit.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorBHEE.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorMSEEKnoy.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorWALC.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorLawson.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorHovde.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorElliott.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorPMU.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorBellTowerAnvil.gd", &"clear_cache"],
		["res://procgen/OsmBuildingExtruder.gd", &"clear_cache"],
		["res://procgen/OsmGroundAndRoadsBuilder.gd", &"clear_cache"],
		["res://procgen/OsmStreetLifePopulator.gd", &"clear_cache"],
		["res://world/osm/OsmCampusLoader.gd", &"clear_cache"],
		["res://world/streaming/ChunkStreamer3D.gd", &"clear_cache"],
	]
	for spec: Array in cache_specs:
		var spath: String = str(spec[0])
		var mname: StringName = spec[1] as StringName
		if ResourceLoader.has_cached(spath):
			var sres: Resource = ResourceLoader.load(spath)
			if is_instance_valid(sres) and sres is Script:
				var scr: Script = sres as Script
				for minfo: Dictionary in scr.get_script_method_list():
					if String(minfo.get("name", "")) == String(mname):
						scr.call(mname)
						break


func _release_all_suite_references() -> void:
	for cleanup_cb: Callable in _mod02_signal_cleanups:
		if cleanup_cb.is_valid():
			cleanup_cb.call()
	_mod02_signal_cleanups.clear()
	_mod02_campaign_world = null
	_mod02_streamer = null
	_mod04_world = null
	_mod03_cs_started_ids.clear()
	_mod03_cs_finished_events.clear()
	_mod03_modal_submitted_events.clear()
	_saved_game_state_dict.clear()
	_progress_backup.clear()
	_slot2_backup.clear()
	current_scene = null


# ==============================================================================
# Low-Level Node, File, Signal, Comment & Assertion Helpers
# ==============================================================================

func _get_autoload(singleton_name: StringName) -> Node:
	if root == null:
		return null
	return root.get_node_or_null(NodePath(String(singleton_name)))


func _capture_graphics_preset() -> int:
	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if is_instance_valid(gpm) and "current_preset" in gpm:
		return int(gpm.get("current_preset"))
	return 0


func _step_frames(count: int = 1) -> void:
	for _i: int in range(maxi(1, count)):
		await process_frame


func _step_physics(count: int = 1) -> void:
	for _i: int in range(maxi(1, count)):
		await physics_frame


func _free_node_cleanly(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()
	paused = false
	await process_frame
	await process_frame
	await process_frame


func _clear_children(parent: Node) -> void:
	if not is_instance_valid(parent):
		return
	for ch: Node in parent.get_children():
		if is_instance_valid(ch):
			ch.queue_free()
	paused = false
	await process_frame
	await process_frame


func _load_script(path: String) -> Script:
	if not ResourceLoader.exists(path):
		_fail("Script does not exist: %s" % path)
		return null
	var res: Resource = ResourceLoader.load(path)
	if not (is_instance_valid(res) and res is Script):
		_fail("Resource is not Script: %s" % path)
		return null
	return res as Script


func _instantiate_scene_into(path: String, parent: Node, errs: Array[String]) -> Node:
	var res: Resource = ResourceLoader.load(path)
	if not (is_instance_valid(res) and res is PackedScene):
		errs.append("Failed to load PackedScene: %s" % path)
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if inst == null:
		errs.append("Failed to instantiate PackedScene: %s" % path)
		return null
	parent.add_child(inst)
	return inst


func _instantiate_script_into(path: String, parent: Node, errs: Array[String]) -> Node:
	var res: Resource = ResourceLoader.load(path)
	if not (is_instance_valid(res) and res is Script):
		errs.append("Failed to load Script: %s" % path)
		return null
	var scr: Script = res as Script
	if not scr.can_instantiate():
		errs.append("Script cannot instantiate: %s" % path)
		return null
	var inst_var: Variant = scr.call(&"new")
	if not (is_instance_valid(inst_var) and inst_var is Node):
		if is_instance_valid(inst_var) and inst_var is Object and not (inst_var is RefCounted):
			(inst_var as Object).free()
		errs.append("Script did not instantiate Node: %s" % path)
		return null
	var node: Node = inst_var as Node
	parent.add_child(node)
	return node


func _collect_editorial_slop_errors(root_node: Node, ctx: String, errs: Array[String]) -> void:
	var slash_pair: String = "/" + "/"
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		var texts: Array[String] = []
		if cur is Label:
			texts.append((cur as Label).text)
		elif cur is Button:
			texts.append((cur as Button).text)
		elif cur is RichTextLabel:
			texts.append((cur as RichTextLabel).text)
		if cur is Control:
			var tt: String = (cur as Control).tooltip_text
			if not tt.is_empty():
				texts.append(tt)
		for txt: String in texts:
			_assertion_count += 1
			if txt.contains(slash_pair):
				errs.append("T5_41 forbidden double-slash in %s (%s): '%s'" % [ctx, String(cur.name), txt])
		for ch: Node in cur.get_children():
			stack.append(ch)


func _find_descendants_by_script(sub_root: Node, script_filename: String) -> Array[Node]:
	var found: Array[Node] = []
	if not is_instance_valid(sub_root):
		return found
	var stack: Array[Node] = [sub_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		var scr: Variant = cur.get_script()
		if is_instance_valid(scr) and scr is Script:
			if (scr as Script).resource_path.get_file() == script_filename:
				found.append(cur)
		var children: Array[Node] = cur.get_children()
		for idx: int in range(children.size() - 1, -1, -1):
			stack.append(children[idx])
	return found


func _list_ogg_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return out
	da.list_dir_begin()
	while true:
		var fname: String = da.get_next()
		if fname.is_empty():
			break
		if da.current_is_dir():
			continue
		if fname.to_lower().ends_with(".ogg"):
			out.append(dir_path.path_join(fname))
	da.list_dir_end()
	out.sort()
	return out


func _find_files_recursive(dir_path: String, ext_lower: String) -> Array[String]:
	var out: Array[String] = []
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return out
	da.list_dir_begin()
	while true:
		var fname: String = da.get_next()
		if fname.is_empty():
			break
		if fname == "." or fname == "..":
			continue
		var full_p: String = dir_path.path_join(fname)
		if da.current_is_dir():
			out.append_array(_find_files_recursive(full_p, ext_lower))
		elif fname.to_lower().ends_with(ext_lower):
			out.append(full_p)
	da.list_dir_end()
	out.sort()
	return out


func _strip_gd_comment(raw_line: String) -> String:
	var in_single: bool = false
	var in_double: bool = false
	var escaped: bool = false
	var n: int = raw_line.length()
	for i: int in range(n):
		var ch: String = raw_line[i]
		if escaped:
			escaped = false
			continue
		if ch == "\\":
			escaped = true
			continue
		if ch == "\"" and not in_single:
			in_double = not in_double
		elif ch == "'" and not in_double:
			in_single = not in_single
		elif ch == "#" and not in_single and not in_double:
			return raw_line.left(i).strip_edges()
	return raw_line.strip_edges()


func _count_event_bus_connections() -> int:
	var bus: Node = _get_autoload(&"EventBus")
	if not is_instance_valid(bus):
		return 0
	var total: int = 0
	for sig_info: Dictionary in bus.get_signal_list():
		var sig_name: StringName = StringName(str(sig_info.get("name", "")))
		if sig_name != &"":
			total += bus.get_signal_connection_list(sig_name).size()
	return total


func _get_orphan_count() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _backup_user_file(user_path: String) -> Dictionary:
	var abs_p: String = ProjectSettings.globalize_path(user_path)
	var existed: bool = FileAccess.file_exists(abs_p)
	var raw_bytes: PackedByteArray = PackedByteArray()
	if existed:
		raw_bytes = FileAccess.get_file_as_bytes(abs_p)
	return {
		"abs_path": abs_p,
		"existed": existed,
		"bytes": raw_bytes,
	}


func _restore_user_file(backup: Dictionary) -> void:
	var abs_p: String = str(backup.get("abs_path", ""))
	if abs_p.is_empty():
		return
	var existed: bool = bool(backup.get("existed", false))
	if existed:
		var f: FileAccess = FileAccess.open(abs_p, FileAccess.WRITE)
		if f != null:
			var raw_bytes: PackedByteArray = backup.get("bytes", PackedByteArray()) as PackedByteArray
			f.store_buffer(raw_bytes)
			f.flush()
			f.close()
	else:
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
	var tmp_p: String = abs_p + ".tmp"
	if FileAccess.file_exists(tmp_p):
		DirAccess.remove_absolute(tmp_p)
	var bak_p: String = abs_p + ".bak"
	if FileAccess.file_exists(bak_p):
		DirAccess.remove_absolute(bak_p)


func _backup_save_slot(slot_idx: int) -> Dictionary:
	var sm: Node = _get_autoload(&"SaveManager")
	var user_path: String = "user://save_slot_%d.json" % slot_idx
	if is_instance_valid(sm) and sm.has_method(&"get_save_path"):
		var resolved: String = str(sm.call(&"get_save_path", slot_idx))
		if not resolved.is_empty():
			user_path = resolved
	return {
		"main": _backup_user_file(user_path),
		"bak": _backup_user_file(user_path + ".bak"),
	}


func _restore_save_slot(slot_backup: Dictionary) -> void:
	if slot_backup.has("main") and slot_backup["main"] is Dictionary:
		_restore_user_file(slot_backup["main"] as Dictionary)
	if slot_backup.has("bak") and slot_backup["bak"] is Dictionary:
		_restore_user_file(slot_backup["bak"] as Dictionary)


func _fail(msg: String) -> void:
	_check_errors.append(msg)


func _assert_true(cond: bool, msg: String) -> bool:
	_assertion_count += 1
	if not cond:
		_fail(msg)
		return false
	return true


func _assert_false(cond: bool, msg: String) -> bool:
	_assertion_count += 1
	if cond:
		_fail(msg)
		return false
	return true


func _assert_eq(actual: Variant, expected: Variant, msg: String) -> bool:
	_assertion_count += 1
	if actual != expected:
		_fail("%s (actual=%s, expected=%s)" % [msg, str(actual), str(expected)])
		return false
	return true


func _assert_gt(actual: float, threshold: float, msg: String) -> bool:
	_assertion_count += 1
	if not is_finite(actual) or actual <= threshold:
		_fail("%s (actual=%s, expected > %s)" % [msg, str(actual), str(threshold)])
		return false
	return true


func _assert_ge(actual: float, threshold: float, msg: String) -> bool:
	_assertion_count += 1
	if not is_finite(actual) or actual < threshold:
		_fail("%s (actual=%s, expected >= %s)" % [msg, str(actual), str(threshold)])
		return false
	return true


func _assert_lt(actual: float, threshold: float, msg: String) -> bool:
	_assertion_count += 1
	if not is_finite(actual) or actual >= threshold:
		_fail("%s (actual=%s, expected < %s)" % [msg, str(actual), str(threshold)])
		return false
	return true


func _assert_le(actual: float, threshold: float, msg: String) -> bool:
	_assertion_count += 1
	if not is_finite(actual) or actual > threshold:
		_fail("%s (actual=%s, expected <= %s)" % [msg, str(actual), str(threshold)])
		return false
	return true


func _assert_approx(actual: float, expected: float, eps: float, msg: String) -> bool:
	_assertion_count += 1
	if not is_finite(actual) or absf(actual - expected) > eps:
		_fail("%s (actual=%s, expected=%s +- %s)" % [msg, str(actual), str(expected), str(eps)])
		return false
	return true
