extends Node
## Professor Witt Wise Advisor Autoload Controller (Autoload #9 — Requirement R4).
## Hydrates canonical cue metadata from res://assets/audio/advisor/witt_lines_manifest.json
## onto Schemas.get_default_advisor_cues() while preserving one_shot = true on all 8 story cues,
## caches all 6 portrait textures and 13 voice clips via ResourceLoader, manages priority queueing,
## preemption, per-cue cooldowns, EventBus narrative/gameplay triggers, contextual [K] consultation,
## and clean Voice_Advisor bus audio routing with Music_Synthwave ducking.
##
## IMPORTANT:
## - Must NOT declare a global script class identifier (collides with [autoload] ProfessorWittAdvisor).
## - Never statically preloads media under res://assets/ or AudioSynthesizer.gd.
## - Uses runtime `ResourceLoader.exists()` + `ResourceLoader.load()` only.

const SchemasScript = preload("res://core/Schemas.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")
const GameStateScript = preload("res://autoload/GameState.gd")

const ADVISOR_ID: StringName = SchemasScript.ADVISOR_PROFESSOR_WITT
const PORTRAIT_DIR: String = SchemasScript.WITT_PORTRAIT_DIR
const AUDIO_DIR: String = SchemasScript.WITT_AUDIO_DIR
const MANIFEST_PATH: String = SchemasScript.WITT_MANIFEST_PATH

# 6 Canonical Expression IDs (PROJECT.md §5)
const EXPR_CALM: StringName = SchemasScript.WITT_EXPR_CALM
const EXPR_ENCOURAGING: StringName = SchemasScript.WITT_EXPR_ENCOURAGING
const EXPR_CONCERNED: StringName = SchemasScript.WITT_EXPR_CONCERNED
const EXPR_SKEPTICAL: StringName = SchemasScript.WITT_EXPR_SKEPTICAL
const EXPR_PROFILE_LEFT: StringName = SchemasScript.WITT_EXPR_PROFILE_LEFT
const EXPR_PROFILE_RIGHT: StringName = SchemasScript.WITT_EXPR_PROFILE_RIGHT

# 13 Canonical Cue / Clip IDs (PROJECT.md §5)
const CUE_M01_WAKEUP: StringName = SchemasScript.WITT_CUE_M01_WAKEUP
const CUE_M01_COMPLETE: StringName = SchemasScript.WITT_CUE_M01_COMPLETE
const CUE_M02_SPIRE: StringName = SchemasScript.WITT_CUE_M02_SPIRE
const CUE_M03_WALC_STEALTH: StringName = SchemasScript.WITT_CUE_M03_WALC_STEALTH
const CUE_M03_VANCE_REVEAL: StringName = SchemasScript.WITT_CUE_M03_VANCE_REVEAL
const CUE_M04_FOUNTAIN_PETE: StringName = SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE
const CUE_M05_LAWSON_SIEGE: StringName = SchemasScript.WITT_CUE_M05_LAWSON_SIEGE
const CUE_M06_FINAL_CHOICE: StringName = SchemasScript.WITT_CUE_M06_FINAL_CHOICE
const CUE_HEAT_HIGH: StringName = SchemasScript.WITT_CUE_HEAT_HIGH
const CUE_LOW_HP: StringName = SchemasScript.WITT_CUE_LOW_HP
const CUE_GRASS_VIOLATION: StringName = SchemasScript.WITT_CUE_GRASS_VIOLATION
const CUE_FREEROAM_WELCOME: StringName = SchemasScript.WITT_CUE_FREEROAM_WELCOME
const CUE_LANDMARK_TIP: StringName = SchemasScript.WITT_CUE_LANDMARK_TIP

const CUE_EXPRESSION_MAP: Dictionary = SchemasScript.WITT_CUE_EXPRESSION_MAP

# Explicit one_shot invariants (manifest JSON omits "one_shot")
const STORY_ONE_SHOT_CUES: Array[StringName] = [
	SchemasScript.WITT_CUE_M01_WAKEUP,
	SchemasScript.WITT_CUE_M01_COMPLETE,
	SchemasScript.WITT_CUE_M02_SPIRE,
	SchemasScript.WITT_CUE_M03_WALC_STEALTH,
	SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
	SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
	SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
	SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
]

const REPEATABLE_CUES: Array[StringName] = [
	SchemasScript.WITT_CUE_HEAT_HIGH,
	SchemasScript.WITT_CUE_LOW_HP,
	SchemasScript.WITT_CUE_GRASS_VIOLATION,
	SchemasScript.WITT_CUE_FREEROAM_WELCOME,
	SchemasScript.WITT_CUE_LANDMARK_TIP,
]

const VOICE_ADVISOR_BUS: StringName = &"Voice_Advisor"
const FALLBACK_VOICE_PLAYER_NAME: StringName = &"AdvisorVoiceFallbackPlayer"
const MAX_QUEUE_SIZE: int = 8
const DEQUEUE_DELAY_AFTER_DISMISS_SEC: float = 0.15
const FREEROAM_DEDUP_SEC: float = 5.0
const MUSIC_DUCK_DB: float = -6.0
const MUSIC_DUCK_FADE_SEC: float = 0.25
const MUSIC_UNDUCK_FADE_SEC: float = 0.4
const LOW_HP_RATIO_THRESHOLD: float = 0.30
const HIGH_HEAT_STAR_THRESHOLD: int = 4
const LANDMARK_PROXIMITY_RADIUS_M: float = 75.0

const _FREEROAM_CONSULT_ROTATION: Array[Dictionary] = [
	{"cue_id": CUE_FREEROAM_WELCOME, "expression": EXPR_ENCOURAGING},
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_PROFILE_LEFT},
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_PROFILE_RIGHT},
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_CALM},
	{"cue_id": CUE_GRASS_VIOLATION, "expression": EXPR_SKEPTICAL},
	{"cue_id": CUE_HEAT_HIGH, "expression": EXPR_CONCERNED},
]

const _GENERAL_CONSULT_ROTATION: Array[Dictionary] = [
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_CALM},
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_PROFILE_LEFT},
	{"cue_id": CUE_LANDMARK_TIP, "expression": EXPR_PROFILE_RIGHT},
	{"cue_id": CUE_FREEROAM_WELCOME, "expression": EXPR_ENCOURAGING},
	{"cue_id": CUE_GRASS_VIOLATION, "expression": EXPR_SKEPTICAL},
	{"cue_id": CUE_HEAT_HIGH, "expression": EXPR_CONCERNED},
]

const IN_PERSON_LOW_HP_RATIO_THRESHOLD: float = 0.45
const IN_PERSON_HIGH_HEAT_STAR_THRESHOLD: int = 3
const IN_PERSON_CARE_PREFIX: String = "[CARE PACKAGE: +40 HP, +35 ARMOR, +6 RAM, AMMO & +1 EMP] "

const _IN_PERSON_LOW_HP_POOL: Array[Dictionary] = [
	{
		"clip_id": CUE_LOW_HP,
		"expression": EXPR_CONCERNED,
		"text": "Your vitals are dangerously low, Maya. Slide behind Indiana limestone cover, break line of sight, and stabilize before re-engaging patrols.",
	},
	{
		"clip_id": CUE_LOW_HP,
		"expression": EXPR_CONCERNED,
		"text": "Catch your breath here first. Drop into the Steam Tunnels or loop back to Knoy Garage whenever AURELIUS wears down your armor.",
	},
]

const _IN_PERSON_HIGH_HEAT_POOL: Array[Dictionary] = [
	{
		"clip_id": CUE_HEAT_HIGH,
		"expression": EXPR_CONCERNED,
		"text": "Academic Probation is locked onto you. Duck down a Steam Tunnel hatch for 2.5x faster heat decay, or hack a Blue-Light Callbox to wipe three stars.",
	},
	{
		"clip_id": CUE_HEAT_HIGH,
		"expression": EXPR_CONCERNED,
		"text": "Do not outrun drones down open State Street. Cut into Engineering Fountain's -196C cryo-fog or hit a Blue-Light Callbox right away.",
	},
]

const _IN_PERSON_MISSION_POOLS: Dictionary = {
	SchemasScript.MISSION_M01: [
		{
			"clip_id": CUE_M01_WAKEUP,
			"expression": EXPR_CALM,
			"text": "Your ghost ID keeps passive scanners off you outside BHEE. Hack a Blue-Light Callbox if patrol heat spikes, then push east to Torque's Knoy bay.",
		},
		{
			"clip_id": CUE_LANDMARK_TIP,
			"expression": EXPR_PROFILE_LEFT,
			"text": "The BHEE Steam Tunnel hatch just southwest of us links straight beneath campus, and shattering the Bell Tower's four ceramic couplers stuns its eye.",
		},
		{
			"clip_id": CUE_M01_COMPLETE,
			"expression": EXPR_ENCOURAGING,
			"text": "Take a breath and check your BoilerBreaker RAM before heading out. Use limestone cover and remember the Spin-X scooter outside the courtyard.",
		},
	],
	SchemasScript.MISSION_M02: [
		{
			"clip_id": CUE_M02_SPIRE,
			"expression": EXPR_SKEPTICAL,
			"text": "Do not let Sable's 99.9 FM drama rush your driving. Tap [V] for chase view around State Street roadblocks and keep an eye on the Stewart Spire.",
		},
		{
			"clip_id": CUE_LANDMARK_TIP,
			"expression": EXPR_PROFILE_RIGHT,
			"text": "If PUPD interceptors box you in near PMU, drop into HATCH_STEW to break optical pursuit through the minus-twelve-meter Steam Tunnels.",
		},
	],
	SchemasScript.MISSION_M03: [
		{
			"clip_id": CUE_M03_WALC_STEALTH,
			"expression": EXPR_PROFILE_LEFT,
			"text": "Patience wins inside WALC Rotunda. Silence the ceiling acoustic relays with BoilerBreaker first, and keep the basement tunnel hatch ready for exfil.",
		},
		{
			"clip_id": CUE_M03_VANCE_REVEAL,
			"expression": EXPR_CONCERNED,
			"text": "Whatever you uncover in Elena's files inside WALC, keep a clear head. Stay off open atrium lines and use Junction 4B as your quiet fallback.",
		},
		{
			"clip_id": CUE_LANDMARK_TIP,
			"expression": EXPR_CALM,
			"text": "Optic-Blind buys clean crossing windows past WALC sentries, and the underground Steam Tunnel corridor connects directly back to Junction 4B.",
		},
	],
	SchemasScript.MISSION_M04: [
		{
			"clip_id": CUE_M04_FOUNTAIN_PETE,
			"expression": EXPR_CONCERNED,
			"text": "Standard rounds bounce off PETE-OMEGA's hull. Vent the Engineering Fountain's -196C LN2 valves to turn him brittle for 3x Lorentz Railgun shatter damage.",
		},
		{
			"clip_id": CUE_LANDMARK_TIP,
			"expression": EXPR_PROFILE_RIGHT,
			"text": "Use the Engineering Fountain's cryo-fog to break turret locks, then target PETE-OMEGA's exposed reactor seams and shoulder weakpoints.",
		},
	],
	SchemasScript.MISSION_M05: [
		{
			"clip_id": CUE_M05_LAWSON_SIEGE,
			"expression": EXPR_PROFILE_RIGHT,
			"text": "During the Lawson siege, stun LOCOMOTIVE-VII's roof sensor with an EMP grenade or CAN-Bus Hijack before pressing [F] to commandeer the cab.",
		},
		{
			"clip_id": CUE_HEAT_HIGH,
			"expression": EXPR_CONCERNED,
			"text": "Clear Lawson's perimeter transformers quickly so reinforcement drones cannot pin you down, and watch for the tunnel hatch east of the plaza.",
		},
	],
	SchemasScript.MISSION_M06: [
		{
			"clip_id": CUE_M06_FINAL_CHOICE,
			"expression": EXPR_CALM,
			"text": "Under the Bell Tower, shatter all four ceramic resonance couplers at the plaza corners first to collapse the Panopticon shield.",
		},
		{
			"clip_id": CUE_M04_FOUNTAIN_PETE,
			"expression": EXPR_CONCERNED,
			"text": "Against PETE-OMEGA in the final arena, freeze him with Cryo-Scatter for 3x brittle shatter damage and hammer his glowing core weakpoints.",
		},
		{
			"clip_id": CUE_LANDMARK_TIP,
			"expression": EXPR_SKEPTICAL,
			"text": "Do not cut under the Bell Tower arch before disabling the couplers, and think carefully before choosing between Hard Reset and Root Access.",
		},
	],
}

const _IN_PERSON_TUNNEL_POOL: Array[Dictionary] = [
	{
		"clip_id": CUE_M03_WALC_STEALTH,
		"expression": EXPR_PROFILE_LEFT,
		"text": "Junction 4B sits twelve meters beneath AURELIUS's RF grid. Duck down here whenever heat spikes—your probation clears 2.5x faster underground.",
	},
	{
		"clip_id": CUE_LANDMARK_TIP,
		"expression": EXPR_CALM,
		"text": "The Steam Tunnel spokes link BHEE, Stewart, Knoy, WALC, and Lawson safely off the street. Use them to flank the Bell Tower couplers unnoticed.",
	},
	{
		"clip_id": CUE_M01_COMPLETE,
		"expression": EXPR_ENCOURAGING,
		"text": "Good to see you making use of Junction 4B, Maya. Resupply here between runs, and remember the Engineering Fountain's -196C LN2 yields 3x shatter damage.",
	},
	{
		"clip_id": CUE_FREEROAM_WELCOME,
		"expression": EXPR_ENCOURAGING,
		"text": "Whenever you surface from the tunnels, check for Brightspace audio logs and Blue-Light Rootkit Relays—every grit upgrade pays dividends.",
	},
]

const _IN_PERSON_FREEROAM_POOL: Array[Dictionary] = [
	{
		"clip_id": CUE_FREEROAM_WELCOME,
		"expression": EXPR_ENCOURAGING,
		"text": "West Lafayette is open to explore, Maya. Track down Brightspace audio logs, test Torque's Knoy upgrades in the Grand Prix, or run Rootkit Relays.",
	},
	{
		"clip_id": CUE_LANDMARK_TIP,
		"expression": EXPR_CALM,
		"text": "Keep campus infrastructure working for you: shoot the Bell Tower's four ceramic couplers to stun its eye, and trigger Fountain LN2 valves for 3x shatter.",
	},
	{
		"clip_id": CUE_M01_COMPLETE,
		"expression": EXPR_ENCOURAGING,
		"text": "Real Purdue grit is taking care of the people around you. Swing by whenever you need a field care package, or tap [K] anywhere on campus.",
	},
	{
		"clip_id": CUE_M03_WALC_STEALTH,
		"expression": EXPR_PROFILE_LEFT,
		"text": "If a Swarm Bounty or RCAC Cryo-Drop heats up too fast, slip through the nearest Steam Tunnel hatch back to Junction 4B to reset pursuit.",
	},
	{
		"clip_id": CUE_GRASS_VIOLATION,
		"expression": EXPR_SKEPTICAL,
		"text": "One practical reminder before you sprint across Memorial Mall: AURELIUS still escalates patrols the second your boots touch the Kentucky bluegrass.",
	},
]

var _cue_catalog: Dictionary = {}  # StringName -> SchemasScript.AdvisorCueSpec
var _portrait_paths: Dictionary = {}  # StringName -> String
var _cue_audio_paths: Dictionary = {}  # StringName -> String
var _portrait_cache: Dictionary = {}  # StringName -> Texture2D
var _voice_cache: Dictionary = {}  # StringName -> AudioStream

var _active_cue_id: StringName = &""
var _active_priority: int = -1
var _active_remaining_sec: float = 0.0
var _active_from_consult: bool = false

var _cue_queue: Array[StringName] = []
var _cooldown_remaining: Dictionary = {}  # StringName -> float
var _local_one_shots_seen: Dictionary = {}  # StringName -> bool

var _catalog_initialized: bool = false
var _manifest_loaded: bool = false
var _display_name: String = "Professor Witt"
var _channel_label: String = "CH 103.5"

var _was_freeroam: bool = false
var _freeroam_dedup_remaining_sec: float = 0.0
var _dequeue_delay_sec: float = 0.0
var _consult_rotation_index: int = 0
var _last_consult_cue_id: StringName = &""
var _in_person_advice_index: int = 0

var _voice_player: AudioStreamPlayer = null
var _audio_delegated_to_synth: bool = false
var _fallback_ducked_music: bool = false


func _ready() -> void:
	_ensure_catalog()
	_prewarm_media_caches()
	_connect_event_bus()
	var gs: GameStateScript = _game_state()
	_was_freeroam = (gs != null and gs.is_freeroam)


func _exit_tree() -> void:
	_disconnect_event_bus()
	_stop_voice_audio()
	_portrait_cache.clear()
	_voice_cache.clear()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	_tick_cooldowns(delta)

	if _freeroam_dedup_remaining_sec > 0.0:
		_freeroam_dedup_remaining_sec = maxf(0.0, _freeroam_dedup_remaining_sec - delta)

	_poll_freeroam_transition()

	if _active_cue_id != &"":
		_active_remaining_sec -= delta
		if _active_remaining_sec <= 0.0:
			_finish_active_cue_on_timer()
	elif not _cue_queue.is_empty():
		_dequeue_delay_sec -= delta
		if _dequeue_delay_sec <= 0.0:
			_dequeue_delay_sec = 0.0
			_dequeue_next_valid()


# ==============================================================================
# Catalog & Manifest Hydration
# ==============================================================================

func _ensure_catalog() -> void:
	if _catalog_initialized and not _cue_catalog.is_empty():
		return
	_cue_catalog = SchemasScript.get_default_advisor_cues()
	_portrait_paths.clear()
	_cue_audio_paths.clear()
	_manifest_loaded = false
	_enforce_one_shot_invariants()
	_hydrate_from_manifest()
	_enforce_one_shot_invariants()
	_catalog_initialized = true


func _enforce_one_shot_invariants() -> void:
	for story_id: StringName in STORY_ONE_SHOT_CUES:
		if _cue_catalog.has(story_id):
			var spec: SchemasScript.AdvisorCueSpec = _cue_catalog[story_id] as SchemasScript.AdvisorCueSpec
			if spec != null:
				spec.one_shot = true
				spec.audio_clip_id = story_id
	for repeat_id: StringName in REPEATABLE_CUES:
		if _cue_catalog.has(repeat_id):
			var spec: SchemasScript.AdvisorCueSpec = _cue_catalog[repeat_id] as SchemasScript.AdvisorCueSpec
			if spec != null:
				spec.one_shot = false
				spec.audio_clip_id = repeat_id


func _has_double_witt_prefix(path: String) -> bool:
	var prefix: String = "witt_"
	return path.contains(prefix + prefix)


func _is_safe_asset_path(path: String, expected_prefix: String, expected_ext: String) -> bool:
	if path.is_empty():
		return false
	if path.contains("..") or _has_double_witt_prefix(path):
		return false
	if not path.begins_with(expected_prefix):
		return false
	if not expected_ext.is_empty() and not path.ends_with(expected_ext):
		return false
	return true


func _hydrate_from_manifest() -> void:
	if not FileAccess.file_exists(MANIFEST_PATH):
		return
	var file: FileAccess = FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		return
	var raw: String = file.get_as_text()
	file.close()
	if raw.strip_edges().is_empty():
		return

	var json := JSON.new()
	var err: Error = json.parse(raw)
	if err != OK or not (json.data is Dictionary):
		return

	var root: Dictionary = json.data as Dictionary
	var manifest_display: String = SchemasScript.safe_str(root.get("display_name", null), "").strip_edges()
	if not manifest_display.is_empty():
		_display_name = manifest_display
	var manifest_channel: String = SchemasScript.safe_str(root.get("channel", null), "").strip_edges()
	if not manifest_channel.is_empty():
		_channel_label = manifest_channel

	var portraits_var: Variant = root.get("portraits", null)
	if portraits_var is Dictionary:
		var portraits_dict: Dictionary = portraits_var as Dictionary
		for expr_key: Variant in portraits_dict.keys():
			var expr_id: StringName = SchemasScript.safe_string_name(expr_key, &"")
			if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expr_id):
				continue
			var p_path: String = SchemasScript.safe_str(portraits_dict.get(expr_key, null), "").strip_edges()
			if _is_safe_asset_path(p_path, PORTRAIT_DIR + "/", ".jpg"):
				_portrait_paths[expr_id] = p_path

	var cues_var: Variant = root.get("cues", null)
	if not (cues_var is Array):
		return

	var cues_arr: Array = cues_var as Array
	for item: Variant in cues_arr:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item as Dictionary
		var cue_id: StringName = SchemasScript.safe_string_name(entry.get("cue_id", null), &"")
		if cue_id == &"":
			continue

		if _cue_catalog.has(cue_id):
			var spec: SchemasScript.AdvisorCueSpec = _cue_catalog[cue_id] as SchemasScript.AdvisorCueSpec
			if spec == null:
				continue

			var raw_expr: StringName = SchemasScript.safe_string_name(entry.get("expression", null), spec.expression)
			if SchemasScript.ALL_WITT_EXPRESSIONS.has(raw_expr):
				spec.expression = raw_expr

			var raw_text: Variant = entry.get("line_text", null)
			if not (raw_text is String or raw_text is StringName):
				raw_text = entry.get("text", null)
			var clean_text: String = SchemasScript.safe_str(raw_text, "").strip_edges()
			if not clean_text.is_empty():
				spec.line_text = clean_text

			var dur: float = SchemasScript.safe_float(entry.get("duration_sec", null), spec.duration_sec)
			spec.duration_sec = clampf(dur, 0.5, 60.0)

			var prio: int = SchemasScript.safe_int(entry.get("priority", null), spec.priority)
			spec.priority = clampi(prio, 0, 100)

			var cd: float = SchemasScript.safe_float(entry.get("cooldown_sec", null), spec.cooldown_sec)
			spec.cooldown_sec = maxf(0.0, cd)

			# Only overwrite one_shot if explicitly provided as bool; story/repeatable invariants enforced after.
			if entry.has("one_shot") and typeof(entry["one_shot"]) == TYPE_BOOL:
				spec.one_shot = entry["one_shot"] as bool

			spec.audio_clip_id = cue_id
		else:
			var added: SchemasScript.AdvisorCueSpec = SchemasScript.AdvisorCueSpec.from_dict(entry)
			added.cue_id = cue_id
			added.audio_clip_id = cue_id
			if not SchemasScript.ALL_WITT_EXPRESSIONS.has(added.expression):
				added.expression = EXPR_CALM
			added.duration_sec = clampf(added.duration_sec, 0.5, 60.0)
			added.priority = clampi(added.priority, 0, 100)
			added.cooldown_sec = maxf(0.0, added.cooldown_sec)
			_cue_catalog[cue_id] = added

		var a_path: String = SchemasScript.safe_str(entry.get("audio_path", null), "").strip_edges()
		if _is_safe_asset_path(a_path, AUDIO_DIR + "/", ".ogg"):
			_cue_audio_paths[cue_id] = a_path

	_manifest_loaded = true


func _prewarm_media_caches() -> void:
	for expr_id: StringName in SchemasScript.ALL_WITT_EXPRESSIONS:
		get_portrait_texture(expr_id)
	for clip_id: StringName in SchemasScript.ALL_WITT_CUE_IDS:
		get_voice_stream(clip_id)


# ==============================================================================
# Autoload Lookups & EventBus Wiring
# ==============================================================================

func _event_bus() -> EventBusScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus") as EventBusScript


func _game_state() -> GameStateScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState") as GameStateScript


func _audio_synthesizer() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioSynthesizer")


func _connect_event_bus() -> void:
	var bus: EventBusScript = _event_bus()
	if bus == null:
		return
	if not bus.mission_started.is_connected(_on_mission_started):
		bus.mission_started.connect(_on_mission_started)
	if not bus.mission_completed.is_connected(_on_mission_completed):
		bus.mission_completed.connect(_on_mission_completed)
	if not bus.mission_objective_updated.is_connected(_on_mission_objective_updated):
		bus.mission_objective_updated.connect(_on_mission_objective_updated)
	if not bus.heat_level_changed.is_connected(_on_heat_level_changed):
		bus.heat_level_changed.connect(_on_heat_level_changed)
	if not bus.player_health_changed.is_connected(_on_player_health_changed):
		bus.player_health_changed.connect(_on_player_health_changed)
	if not bus.aurelius_broadcast.is_connected(_on_aurelius_broadcast):
		bus.aurelius_broadcast.connect(_on_aurelius_broadcast)
	if not bus.ending_triggered.is_connected(_on_ending_triggered):
		bus.ending_triggered.connect(_on_ending_triggered)


func _disconnect_event_bus() -> void:
	var bus: EventBusScript = _event_bus()
	if bus == null:
		return
	if bus.mission_started.is_connected(_on_mission_started):
		bus.mission_started.disconnect(_on_mission_started)
	if bus.mission_completed.is_connected(_on_mission_completed):
		bus.mission_completed.disconnect(_on_mission_completed)
	if bus.mission_objective_updated.is_connected(_on_mission_objective_updated):
		bus.mission_objective_updated.disconnect(_on_mission_objective_updated)
	if bus.heat_level_changed.is_connected(_on_heat_level_changed):
		bus.heat_level_changed.disconnect(_on_heat_level_changed)
	if bus.player_health_changed.is_connected(_on_player_health_changed):
		bus.player_health_changed.disconnect(_on_player_health_changed)
	if bus.aurelius_broadcast.is_connected(_on_aurelius_broadcast):
		bus.aurelius_broadcast.disconnect(_on_aurelius_broadcast)
	if bus.ending_triggered.is_connected(_on_ending_triggered):
		bus.ending_triggered.disconnect(_on_ending_triggered)


# ==============================================================================
# Public Trigger, Consultation, Queue & Session Control API
# ==============================================================================

func trigger_cue(cue_id: StringName, force: bool = false) -> bool:
	_ensure_catalog()
	if cue_id == &"":
		return false
	var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(cue_id)
	if spec == null:
		return false

	if not force:
		if spec.one_shot and _has_seen_one_shot(cue_id):
			return false
		if get_cue_cooldown_remaining(cue_id) > 0.0:
			return false
		if (_active_cue_id == cue_id and not _active_from_consult) or _cue_queue.has(cue_id):
			return false

	if _active_cue_id == &"" or force or spec.priority >= _active_priority:
		_remove_from_queue(cue_id)
		_activate_cue(spec, true, false, &"", true)
		return true

	_enqueue_cue(cue_id, spec.priority)
	return true


func consult_advisor(force: bool = false) -> void:
	_ensure_catalog()
	if not force and _active_cue_id != &"" and _active_from_consult:
		return

	var selection: Dictionary = _select_consult_cue()
	var cue_id: StringName = selection.get("cue_id", CUE_LANDMARK_TIP) as StringName
	var expr_override: StringName = selection.get("expression", &"") as StringName
	var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(cue_id)
	if spec == null:
		spec = get_cue_spec(CUE_LANDMARK_TIP)
	if spec == null:
		return

	_last_consult_cue_id = spec.cue_id
	# Manual [K] consultation NEVER consumes story one_shot flags or emergency cooldowns.
	_activate_cue(spec, false, true, expr_override, false)


func deliver_in_person_advice(context: Dictionary = {}) -> Dictionary:
	_ensure_catalog()
	var selected: Dictionary = _select_in_person_advice_entry(context)
	_in_person_advice_index += 1

	var clip_id: StringName = SchemasScript.safe_string_name(
		selected.get("clip_id", CUE_LANDMARK_TIP),
		CUE_LANDMARK_TIP
	)
	if not SchemasScript.ALL_WITT_CUE_IDS.has(clip_id):
		clip_id = CUE_LANDMARK_TIP

	var expr: StringName = SchemasScript.safe_string_name(
		selected.get("expression", EXPR_CALM),
		EXPR_CALM
	)
	if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expr):
		expr = get_expression_for_cue(clip_id)
	if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expr):
		expr = EXPR_CALM

	var base_text: String = SchemasScript.safe_str(selected.get("text", ""), "").strip_edges()
	var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(clip_id)
	if base_text.is_empty():
		base_text = spec.line_text if spec != null else "Stay sharp out there, Maya."

	var care_granted: bool = SchemasScript.safe_bool(context.get("care_package_granted", false), false)
	var cd_remaining_sec: int = maxi(0, SchemasScript.safe_int(context.get("cooldown_remaining_sec", 0), 0))
	var show_cd_hint: bool = SchemasScript.safe_bool(context.get("show_cooldown_hint", true), true)

	var line_text: String = base_text
	if care_granted:
		line_text = IN_PERSON_CARE_PREFIX + base_text
	elif cd_remaining_sec > 0 and show_cd_hint:
		line_text = "%s (Resupply ready in %ds.)" % [base_text, cd_remaining_sec]

	var dur: float = spec.duration_sec if spec != null else 8.0
	dur = clampf(dur, 5.0, 16.0)
	if context.has("duration_override"):
		var override_dur: float = SchemasScript.safe_float(context.get("duration_override", -1.0), -1.0)
		if override_dur > 0.0:
			dur = clampf(override_dur, 0.5, 60.0)

	# Guarantee at most 1 active Voice_Advisor stream and NEVER mutate story one_shots or cooldowns.
	_stop_voice_audio_for_replacement()
	_active_cue_id = clip_id
	_active_priority = spec.priority if spec != null else 5
	_active_remaining_sec = dur
	_active_from_consult = true
	_dequeue_delay_sec = 0.0

	_play_voice_for_clip(clip_id)

	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.advisor_message.emit(ADVISOR_ID, expr, line_text, clip_id, dur)

	return {
		"ok": true,
		"clip_id": clip_id,
		"expression": expr,
		"text": line_text,
		"duration_sec": dur,
	}


func dismiss_current_cue() -> void:
	if _active_cue_id == &"":
		_stop_voice_audio()
		return
	_stop_voice_audio()
	_active_cue_id = &""
	_active_priority = -1
	_active_remaining_sec = 0.0
	_active_from_consult = false
	if not _cue_queue.is_empty():
		_dequeue_delay_sec = DEQUEUE_DELAY_AFTER_DISMISS_SEC
	else:
		_dequeue_delay_sec = 0.0
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.advisor_dismissed.emit()


func dismiss_current() -> void:
	dismiss_current_cue()


func reset_cooldowns() -> void:
	_cooldown_remaining.clear()
	_freeroam_dedup_remaining_sec = 0.0


func reset_session_state() -> void:
	var was_active: bool = (_active_cue_id != &"")
	_stop_voice_audio()
	_active_cue_id = &""
	_active_priority = -1
	_active_remaining_sec = 0.0
	_active_from_consult = false
	_cue_queue.clear()
	_cooldown_remaining.clear()
	_local_one_shots_seen.clear()
	_freeroam_dedup_remaining_sec = 0.0
	_dequeue_delay_sec = 0.0
	_consult_rotation_index = 0
	_last_consult_cue_id = &""
	_in_person_advice_index = 0

	var gs: GameStateScript = _game_state()
	_was_freeroam = (gs != null and gs.is_freeroam)
	if gs != null:
		gs.advisor_cues_seen.clear()

	if was_active:
		var bus: EventBusScript = _event_bus()
		if bus != null:
			bus.advisor_dismissed.emit()


# ==============================================================================
# Public Media, Catalog & Inspection API (Wave 1 + M3D)
# ==============================================================================

func get_portrait_texture(expression: StringName) -> Texture2D:
	if not SchemasScript.ALL_WITT_EXPRESSIONS.has(expression):
		return null
	if _portrait_cache.has(expression):
		var cached: Variant = _portrait_cache[expression]
		if cached is Texture2D:
			return cached as Texture2D
	var path: String = get_portrait_path(expression)
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var loaded: Resource = ResourceLoader.load(path)
	if loaded is Texture2D:
		_portrait_cache[expression] = loaded
		return loaded as Texture2D
	return null


func get_voice_stream(clip_id: StringName) -> AudioStream:
	_ensure_catalog()
	if clip_id == &"":
		return null
	if not SchemasScript.ALL_WITT_CUE_IDS.has(clip_id) and not _cue_catalog.has(clip_id):
		return null
	if _voice_cache.has(clip_id):
		var cached: Variant = _voice_cache[clip_id]
		if cached is AudioStream:
			return cached as AudioStream
	var path: String = get_audio_path(clip_id)
	if path.is_empty() or _has_double_witt_prefix(path) or not ResourceLoader.exists(path):
		return null
	var loaded: Resource = ResourceLoader.load(path)
	if loaded is AudioStream:
		_voice_cache[clip_id] = loaded
		return loaded as AudioStream
	return null


func get_all_expression_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(SchemasScript.ALL_WITT_EXPRESSIONS)
	return out


func get_all_clip_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(SchemasScript.ALL_WITT_CUE_IDS)
	return out


func get_expression_for_cue(cue_id: StringName) -> StringName:
	_ensure_catalog()
	if _cue_catalog.has(cue_id):
		var spec: SchemasScript.AdvisorCueSpec = _cue_catalog[cue_id] as SchemasScript.AdvisorCueSpec
		if spec != null and SchemasScript.ALL_WITT_EXPRESSIONS.has(spec.expression):
			return spec.expression
	return CUE_EXPRESSION_MAP.get(cue_id, EXPR_CALM) as StringName


func get_portrait_path(expression: StringName) -> String:
	_ensure_catalog()
	if _portrait_paths.has(expression):
		var manifest_path: String = _portrait_paths[expression] as String
		if _is_safe_asset_path(manifest_path, PORTRAIT_DIR + "/", ".jpg"):
			return manifest_path
	return SchemasScript.get_witt_portrait_path(expression)


func get_audio_path(clip_id: StringName) -> String:
	_ensure_catalog()
	if clip_id == &"":
		return ""
	if _cue_audio_paths.has(clip_id):
		var manifest_path: String = _cue_audio_paths[clip_id] as String
		if _is_safe_asset_path(manifest_path, AUDIO_DIR + "/", ".ogg"):
			return manifest_path
	return SchemasScript.get_witt_audio_path(clip_id)


func get_cue_spec(cue_id: StringName) -> SchemasScript.AdvisorCueSpec:
	_ensure_catalog()
	if _cue_catalog.has(cue_id):
		return _cue_catalog[cue_id] as SchemasScript.AdvisorCueSpec
	return null


func is_cue_active() -> bool:
	return _active_cue_id != &""


func is_speaking() -> bool:
	return is_cue_active()


func get_active_cue_id() -> StringName:
	return _active_cue_id


func get_queued_cue_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(_cue_queue)
	return out


func get_queue_size() -> int:
	return _cue_queue.size()


func is_manifest_loaded() -> bool:
	_ensure_catalog()
	return _manifest_loaded


func get_cue_cooldown_remaining(cue_id: StringName) -> float:
	if cue_id == &"" or not _cooldown_remaining.has(cue_id):
		return 0.0
	return maxf(0.0, float(_cooldown_remaining[cue_id]))


func get_display_name() -> String:
	_ensure_catalog()
	return _display_name


func get_channel_label() -> String:
	_ensure_catalog()
	return _channel_label


func validate_media_assets() -> Dictionary:
	_ensure_catalog()
	var missing_portraits: Array[StringName] = []
	var missing_clips: Array[StringName] = []
	var double_prefix_paths: Array[String] = []
	var distinct_textures: Array[Texture2D] = []
	var portraits_loaded: int = 0
	var clips_loaded: int = 0

	for expr_id: StringName in SchemasScript.ALL_WITT_EXPRESSIONS:
		var p_path: String = get_portrait_path(expr_id)
		if _has_double_witt_prefix(p_path):
			double_prefix_paths.append(p_path)
		var tex: Texture2D = get_portrait_texture(expr_id)
		if tex != null:
			portraits_loaded += 1
			if not distinct_textures.has(tex):
				distinct_textures.append(tex)
		else:
			missing_portraits.append(expr_id)

	for clip_id: StringName in SchemasScript.ALL_WITT_CUE_IDS:
		var a_path: String = get_audio_path(clip_id)
		if _has_double_witt_prefix(a_path):
			double_prefix_paths.append(a_path)
		var stream: AudioStream = get_voice_stream(clip_id)
		if stream != null:
			clips_loaded += 1
		else:
			missing_clips.append(clip_id)

	var story_one_shots_valid: bool = true
	for story_id: StringName in STORY_ONE_SHOT_CUES:
		var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(story_id)
		if spec == null or not spec.one_shot:
			story_one_shots_valid = false
			break
	for repeat_id: StringName in REPEATABLE_CUES:
		var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(repeat_id)
		if spec == null or spec.one_shot:
			story_one_shots_valid = false
			break

	var all_ok: bool = (
		_manifest_loaded
		and portraits_loaded == SchemasScript.ALL_WITT_EXPRESSIONS.size()
		and distinct_textures.size() == SchemasScript.ALL_WITT_EXPRESSIONS.size()
		and clips_loaded == SchemasScript.ALL_WITT_CUE_IDS.size()
		and double_prefix_paths.is_empty()
		and story_one_shots_valid
	)

	return {
		"ok": all_ok,
		"manifest_loaded": _manifest_loaded,
		"portraits_loaded": portraits_loaded,
		"portraits_expected": SchemasScript.ALL_WITT_EXPRESSIONS.size(),
		"distinct_portraits": distinct_textures.size(),
		"voice_clips_loaded": clips_loaded,
		"voice_clips_expected": SchemasScript.ALL_WITT_CUE_IDS.size(),
		"missing_portraits": missing_portraits,
		"missing_clips": missing_clips,
		"double_prefix_paths": double_prefix_paths,
		"story_one_shots_valid": story_one_shots_valid,
	}


# ==============================================================================
# Internal Cue Activation, Queueing, Cooldowns & Audio Routing
# ==============================================================================

func _has_seen_one_shot(cue_id: StringName) -> bool:
	var gs: GameStateScript = _game_state()
	if gs != null:
		return gs.has_seen_advisor_cue(cue_id)
	return bool(_local_one_shots_seen.get(cue_id, false))


func _mark_cue_seen(cue_id: StringName) -> void:
	if cue_id == &"":
		return
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.mark_advisor_cue_seen(cue_id)
		return
	_local_one_shots_seen[cue_id] = true


func _tick_cooldowns(delta: float) -> void:
	if _cooldown_remaining.is_empty():
		return
	var expired: Array[StringName] = []
	for key_var: Variant in _cooldown_remaining.keys():
		var cid: StringName = key_var as StringName
		var remaining: float = float(_cooldown_remaining[cid]) - delta
		if remaining <= 0.0:
			expired.append(cid)
		else:
			_cooldown_remaining[cid] = remaining
	for cid: StringName in expired:
		_cooldown_remaining.erase(cid)


func _remove_from_queue(cue_id: StringName) -> void:
	var idx: int = _cue_queue.find(cue_id)
	while idx != -1:
		_cue_queue.remove_at(idx)
		idx = _cue_queue.find(cue_id)


func _enqueue_cue(cue_id: StringName, priority: int) -> void:
	if _cue_queue.has(cue_id):
		return
	var insert_idx: int = _cue_queue.size()
	for i: int in range(_cue_queue.size()):
		var existing_spec: SchemasScript.AdvisorCueSpec = get_cue_spec(_cue_queue[i])
		var existing_prio: int = existing_spec.priority if existing_spec != null else 0
		if priority > existing_prio:
			insert_idx = i
			break
	_cue_queue.insert(insert_idx, cue_id)
	while _cue_queue.size() > MAX_QUEUE_SIZE:
		_cue_queue.pop_back()


func _dequeue_next_valid() -> bool:
	while not _cue_queue.is_empty():
		var next_id: StringName = _cue_queue.pop_front()
		var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(next_id)
		if spec == null:
			continue
		if spec.one_shot and _has_seen_one_shot(next_id):
			continue
		if get_cue_cooldown_remaining(next_id) > 0.0:
			continue
		_activate_cue(spec, true, false, &"", true)
		return true
	return false


func _finish_active_cue_on_timer() -> void:
	_stop_voice_audio()
	_active_cue_id = &""
	_active_priority = -1
	_active_remaining_sec = 0.0
	_active_from_consult = false
	if _dequeue_next_valid():
		return
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.advisor_dismissed.emit()


func _trigger_organic_cue(cue_id: StringName) -> bool:
	_ensure_catalog()
	if cue_id == &"":
		return false
	var spec: SchemasScript.AdvisorCueSpec = get_cue_spec(cue_id)
	if spec == null:
		return false
	if spec.one_shot and _has_seen_one_shot(cue_id):
		return false
	if get_cue_cooldown_remaining(cue_id) > 0.0:
		return false
	if _active_cue_id == cue_id and not _active_from_consult:
		return false
	_remove_from_queue(cue_id)
	_activate_cue(spec, true, false, &"", true)
	return true


func _activate_cue(
	spec: SchemasScript.AdvisorCueSpec,
	mark_seen: bool,
	from_consult: bool,
	expression_override: StringName = &"",
	apply_cooldown: bool = true
) -> void:
	# Always stop previous voice first so at most 1 AudioStreamPlayer is ever playing.
	_stop_voice_audio_for_replacement()

	var resolved_expr: StringName = spec.expression
	if expression_override != &"" and SchemasScript.ALL_WITT_EXPRESSIONS.has(expression_override):
		resolved_expr = expression_override
	elif not SchemasScript.ALL_WITT_EXPRESSIONS.has(resolved_expr):
		resolved_expr = EXPR_CALM

	var resolved_duration: float = clampf(spec.duration_sec, 0.5, 60.0)
	var resolved_clip: StringName = spec.audio_clip_id if spec.audio_clip_id != &"" else spec.cue_id

	_active_cue_id = spec.cue_id
	_active_priority = spec.priority
	_active_remaining_sec = resolved_duration
	_active_from_consult = from_consult
	_dequeue_delay_sec = 0.0

	if apply_cooldown and spec.cooldown_sec > 0.0:
		_cooldown_remaining[spec.cue_id] = spec.cooldown_sec

	if mark_seen:
		_mark_cue_seen(spec.cue_id)

	_play_voice_for_clip(resolved_clip)

	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.advisor_message.emit(
			ADVISOR_ID,
			resolved_expr,
			spec.line_text,
			resolved_clip,
			resolved_duration
		)


func _ensure_fallback_voice_player() -> AudioStreamPlayer:
	if _voice_player != null and is_instance_valid(_voice_player):
		return _voice_player
	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = FALLBACK_VOICE_PLAYER_NAME
	_voice_player.autoplay = false
	var bus_idx: int = AudioServer.get_bus_index(VOICE_ADVISOR_BUS)
	_voice_player.bus = VOICE_ADVISOR_BUS if bus_idx != -1 else &"Master"
	add_child(_voice_player)
	return _voice_player


func _stop_voice_audio_for_replacement() -> void:
	if _voice_player != null and is_instance_valid(_voice_player) and _voice_player.playing:
		_voice_player.stop()
	if _audio_delegated_to_synth:
		var synth: Node = _audio_synthesizer()
		if synth != null and synth.has_method(&"stop_advisor_voice"):
			synth.call(&"stop_advisor_voice")
		_audio_delegated_to_synth = false


func _stop_voice_audio() -> void:
	if _voice_player != null and is_instance_valid(_voice_player):
		if _voice_player.playing:
			_voice_player.stop()
		_voice_player.stream = null
	var synth: Node = _audio_synthesizer()
	if _audio_delegated_to_synth:
		if synth != null and synth.has_method(&"stop_advisor_voice"):
			synth.call(&"stop_advisor_voice")
		_audio_delegated_to_synth = false
	if _fallback_ducked_music:
		if synth != null and synth.has_method(&"unduck_music"):
			synth.call(&"unduck_music", MUSIC_UNDUCK_FADE_SEC)
		_fallback_ducked_music = false


func _play_voice_for_clip(clip_id: StringName) -> void:
	if not is_inside_tree():
		return
	var stream: AudioStream = get_voice_stream(clip_id)
	if stream == null:
		_stop_voice_audio()
		return

	var synth: Node = _audio_synthesizer()
	if synth != null and synth.has_method(&"play_advisor_voice"):
		# Strictly 1 argument (stream) for zero-mismatch compatibility across Wave 1 & M3B signatures.
		var handled: Variant = synth.call(&"play_advisor_voice", stream)
		if handled is bool and handled:
			if _voice_player != null and is_instance_valid(_voice_player) and _voice_player.playing:
				_voice_player.stop()
			if _fallback_ducked_music and synth.has_method(&"unduck_music"):
				synth.call(&"unduck_music", MUSIC_UNDUCK_FADE_SEC)
			_audio_delegated_to_synth = true
			_fallback_ducked_music = false
			return

	var player: AudioStreamPlayer = _ensure_fallback_voice_player()
	var bus_idx: int = AudioServer.get_bus_index(VOICE_ADVISOR_BUS)
	player.bus = VOICE_ADVISOR_BUS if bus_idx != -1 else &"Master"
	player.stop()
	player.stream = stream
	player.play()
	_audio_delegated_to_synth = false

	if synth != null and synth.has_method(&"duck_music"):
		synth.call(&"duck_music", MUSIC_DUCK_DB, MUSIC_DUCK_FADE_SEC)
		_fallback_ducked_music = true


# ==============================================================================
# Contextual [K] Consult Selection
# ==============================================================================

func _mission_id_to_cue(mission_id: StringName) -> StringName:
	match mission_id:
		SchemasScript.MISSION_M01:
			return CUE_M01_WAKEUP
		SchemasScript.MISSION_M02:
			return CUE_M02_SPIRE
		SchemasScript.MISSION_M03:
			return CUE_M03_WALC_STEALTH
		SchemasScript.MISSION_M04:
			return CUE_M04_FOUNTAIN_PETE
		SchemasScript.MISSION_M05:
			return CUE_M05_LAWSON_SIEGE
		SchemasScript.MISSION_M06:
			return CUE_M06_FINAL_CHOICE
	return &""


func _select_consult_cue() -> Dictionary:
	var gs: GameStateScript = _game_state()
	if gs != null:
		# 1. Survival urgency: low HP
		if is_finite(gs.hp) and is_finite(gs.max_hp) and gs.max_hp > 0.0 and gs.hp > 0.0:
			if (gs.hp / gs.max_hp) < LOW_HP_RATIO_THRESHOLD and _last_consult_cue_id != CUE_LOW_HP:
				return {"cue_id": CUE_LOW_HP, "expression": EXPR_CONCERNED}

		# 2. High Heat danger (4★+)
		if gs.heat_stars >= HIGH_HEAT_STAR_THRESHOLD and _last_consult_cue_id != CUE_HEAT_HIGH:
			return {"cue_id": CUE_HEAT_HIGH, "expression": EXPR_CONCERNED}

		# 3. Active campaign mission briefing
		if not gs.is_freeroam and gs.current_mission_id != &"":
			var mission_cue: StringName = _mission_id_to_cue(gs.current_mission_id)
			if mission_cue != &"" and _last_consult_cue_id != mission_cue:
				return {"cue_id": mission_cue, "expression": get_expression_for_cue(mission_cue)}

		# 4. Free-Roam / post-ending rotation
		if gs.is_freeroam or gs.ending_choice != &"":
			var fr_entry: Dictionary = _FREEROAM_CONSULT_ROTATION[_consult_rotation_index % _FREEROAM_CONSULT_ROTATION.size()]
			_consult_rotation_index += 1
			return fr_entry

		# 5. Landmark proximity hint (first consult near key landmark)
		if gs.player_position.is_finite() and _consult_rotation_index == 0:
			var pos: Vector3 = gs.player_position
			if pos.distance_to(SchemasScript.POS_WALC) <= LANDMARK_PROXIMITY_RADIUS_M and _last_consult_cue_id != CUE_M03_WALC_STEALTH:
				_consult_rotation_index += 1
				return {"cue_id": CUE_M03_WALC_STEALTH, "expression": EXPR_PROFILE_LEFT}
			if pos.distance_to(SchemasScript.POS_LAWSON_CS) <= LANDMARK_PROXIMITY_RADIUS_M and _last_consult_cue_id != CUE_M05_LAWSON_SIEGE:
				_consult_rotation_index += 1
				return {"cue_id": CUE_M05_LAWSON_SIEGE, "expression": EXPR_PROFILE_RIGHT}
			if pos.distance_to(SchemasScript.POS_ENGINEERING_FOUNTAIN) <= LANDMARK_PROXIMITY_RADIUS_M and _last_consult_cue_id != CUE_M04_FOUNTAIN_PETE:
				_consult_rotation_index += 1
				return {"cue_id": CUE_M04_FOUNTAIN_PETE, "expression": EXPR_CONCERNED}

	# 6. General contextual rotation across all 6 canonical expressions
	var entry: Dictionary = _GENERAL_CONSULT_ROTATION[_consult_rotation_index % _GENERAL_CONSULT_ROTATION.size()]
	_consult_rotation_index += 1
	return entry


func _resolve_active_mission_id(gs: GameStateScript) -> StringName:
	if gs != null:
		if gs.is_freeroam:
			return &""
		if gs.current_mission_id != &"":
			return gs.current_mission_id
	if is_inside_tree():
		var mm: Node = get_node_or_null("/root/MissionManager")
		if mm != null:
			if mm.has_method(&"get_active_mission_id"):
				var raw_active: Variant = mm.call(&"get_active_mission_id")
				if raw_active is StringName and (raw_active as StringName) != &"":
					return raw_active as StringName
			elif mm.has_method(&"get_current_mission_id"):
				var raw_cur: Variant = mm.call(&"get_current_mission_id")
				if raw_cur is StringName and (raw_cur as StringName) != &"":
					return raw_cur as StringName
	return &""


func _select_in_person_advice_entry(context: Dictionary) -> Dictionary:
	var gs: GameStateScript = _game_state()
	var hub_loc: StringName = SchemasScript.safe_string_name(
		context.get("hub_location", &"bhee_courtyard"),
		&"bhee_courtyard"
	)

	if gs != null:
		# 1. Urgent Low HP (< 45%)
		if is_finite(gs.hp) and is_finite(gs.max_hp) and gs.max_hp > 0.0 and gs.hp > 0.0:
			if (gs.hp / gs.max_hp) < IN_PERSON_LOW_HP_RATIO_THRESHOLD:
				return _IN_PERSON_LOW_HP_POOL[_in_person_advice_index % _IN_PERSON_LOW_HP_POOL.size()]

		# 2. High Heat (>= 3 stars)
		if gs.heat_stars >= IN_PERSON_HIGH_HEAT_STAR_THRESHOLD:
			return _IN_PERSON_HIGH_HEAT_POOL[_in_person_advice_index % _IN_PERSON_HIGH_HEAT_POOL.size()]

	# 3. Active campaign mission M01-M06 tactical pool
	var active_mission: StringName = _resolve_active_mission_id(gs)
	if active_mission != &"" and _IN_PERSON_MISSION_POOLS.has(active_mission):
		var mission_pool: Array = _IN_PERSON_MISSION_POOLS[active_mission] as Array
		if not mission_pool.is_empty():
			return mission_pool[_in_person_advice_index % mission_pool.size()] as Dictionary

	# 4. Underground Junction 4B hub or Free-Roam encouraging rotation
	if hub_loc == &"junction_4b":
		return _IN_PERSON_TUNNEL_POOL[_in_person_advice_index % _IN_PERSON_TUNNEL_POOL.size()]

	return _IN_PERSON_FREEROAM_POOL[_in_person_advice_index % _IN_PERSON_FREEROAM_POOL.size()]


# ==============================================================================
# EventBus Signal Handlers & Free-Roam Edge Detection
# ==============================================================================

func _poll_freeroam_transition() -> void:
	var gs: GameStateScript = _game_state()
	if gs == null:
		return
	if gs.is_freeroam and not _was_freeroam:
		_was_freeroam = true
		if _freeroam_dedup_remaining_sec <= 0.0:
			if _trigger_organic_cue(CUE_FREEROAM_WELCOME):
				_freeroam_dedup_remaining_sec = FREEROAM_DEDUP_SEC
	elif not gs.is_freeroam:
		_was_freeroam = false


func _on_mission_started(mission_id: StringName, _title: String, objective_text: String) -> void:
	match mission_id:
		SchemasScript.MISSION_M01:
			trigger_cue(CUE_M01_WAKEUP, false)
		SchemasScript.MISSION_M02:
			trigger_cue(CUE_M02_SPIRE, false)
		SchemasScript.MISSION_M03:
			trigger_cue(CUE_M03_WALC_STEALTH, false)
		SchemasScript.MISSION_M04, SchemasScript.MISSION_M05, SchemasScript.MISSION_M06:
			_on_mission_objective_updated(mission_id, 0, objective_text, Vector3.ZERO)


func _on_mission_completed(mission_id: StringName, _reward_credits: int) -> void:
	match mission_id:
		SchemasScript.MISSION_M01:
			trigger_cue(CUE_M01_COMPLETE, false)
		SchemasScript.MISSION_M03:
			trigger_cue(CUE_M03_VANCE_REVEAL, false)


func _on_mission_objective_updated(
	mission_id: StringName,
	step_index: int,
	objective_text: String,
	_waypoint: Vector3
) -> void:
	var lower: String = objective_text.to_lower()
	match mission_id:
		SchemasScript.MISSION_M03:
			if (
				step_index >= 3
				or lower.contains("vance")
				or lower.contains("override")
				or lower.contains("exfiltrate")
				or lower.contains("reveal")
				or lower.contains("junction 4b")
			):
				trigger_cue(CUE_M03_VANCE_REVEAL, false)
		SchemasScript.MISSION_M04:
			if (
				step_index >= 2
				or lower.contains("pete")
				or lower.contains("school_spirit")
				or lower.contains("school spirit")
				or lower.contains("valve")
				or lower.contains("geyser")
				or lower.contains("brittle")
				or lower.contains("flash-freeze")
			):
				trigger_cue(CUE_M04_FOUNTAIN_PETE, false)
		SchemasScript.MISSION_M05:
			if (
				step_index >= 2
				or lower.contains("board_the_special")
				or lower.contains("locomotive")
				or lower.contains("board")
				or lower.contains("special")
				or lower.contains("train")
			):
				trigger_cue(CUE_M05_LAWSON_SIEGE, false)
		SchemasScript.MISSION_M06:
			if (
				step_index >= 3
				or lower.contains("final_submission")
				or lower.contains("final submission")
				or lower.contains("final")
				or lower.contains("choice")
				or lower.contains("anvil")
				or lower.contains("shunt")
				or lower.contains("dongle")
				or lower.contains("ending")
			):
				trigger_cue(CUE_M06_FINAL_CHOICE, false)


func _on_heat_level_changed(stars: int, heat_score: float) -> void:
	if not is_finite(heat_score) or heat_score < 0.0:
		return
	if stars >= HIGH_HEAT_STAR_THRESHOLD:
		_trigger_organic_cue(CUE_HEAT_HIGH)


func _on_player_health_changed(current: float, maximum: float, _armor: float) -> void:
	if not is_finite(current) or not is_finite(maximum) or maximum <= 0.0:
		return
	if current > 0.0 and (current / maximum) < LOW_HP_RATIO_THRESHOLD:
		_trigger_organic_cue(CUE_LOW_HP)


func _on_aurelius_broadcast(
	speaker: String,
	line_text: String,
	_priority: int,
	_duration_sec: float
) -> void:
	var combined: String = (speaker + " " + line_text).to_lower()
	if (
		combined.contains("vo_pa_aur_12")
		or combined.contains("groundskeeping")
		or combined.contains("bluegrass")
		or combined.contains("grass")
		or combined.contains("lawn")
		or combined.contains("turf")
		or combined.contains("grounds")
	):
		_trigger_organic_cue(CUE_GRASS_VIOLATION)
		return
	if combined.contains("vo_pa_aur_17") or combined.contains("vance_override"):
		trigger_cue(CUE_M03_VANCE_REVEAL, false)


func _on_ending_triggered(ending_id: StringName) -> void:
	if ending_id == &"":
		return
	if _trigger_organic_cue(CUE_FREEROAM_WELCOME):
		_freeroam_dedup_remaining_sec = FREEROAM_DEDUP_SEC
