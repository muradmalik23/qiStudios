extends Node
## BOILER DOWN match state machine (autoload `/root/Match`, the same path on every peer so RPCs live here).
## Host-authoritative: lobby -> intro -> sector(active/breather) -> boss -> ... -> extract -> results | failed.
## Binding API: gameplay/match/CONTRACT.md (+ lead additions: results API, sector defs, markers/HUD queries).
## Sibling scripts are loaded with ResourceLoader.exists() guards; every one has a minimal built-in fallback
## (inner classes at the bottom) so a match still runs end to end when a sibling file is missing or broken.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")
const Scaling := preload("res://gameplay/match/Scaling.gd")
const MatchRoute := preload("res://gameplay/match/MatchRoute.gd")
const Results := preload("res://gameplay/match/Results.gd")

const P_SECTOR_DEFS: String = "res://gameplay/match/SectorDefs.gd"
const P_SECTOR: String = "res://gameplay/match/Sector.gd"
const P_WAVES: String = "res://gameplay/match/WaveDirector.gd"
const P_ECONOMY: String = "res://gameplay/match/Economy.gd"
const P_BOSS: String = "res://gameplay/match/BossEncounter.gd"
const P_EXTRACT: String = "res://gameplay/match/ExtractionController.gd"
const P_MARKERS: String = "res://gameplay/match/MarkerManager.gd"
const P_MAPDATA: String = "res://gameplay/match/SectorMapData.gd"
const P_INTERACTOR: String = "res://gameplay/match/ObjectiveInteractor.gd"
const P_ANNOUNCER: String = "res://gameplay/match/AnnouncerLines.gd"
const P_ENEMY_API: String = "res://gameplay/match/EnemyApi.gd"

const SPAWN_WAIT_SEC: float = 20.0
const INTRO_MAX_SEC: float = 150.0  # > IntroSync watchdog (duration + 20 s, up to ~140 s)
const BREATHER_SEC: float = 90.0
const BREATHER_EXT_MAX_SEC: float = 20.0
const BREATHER_EXT_STEP_SEC: float = 5.0
const EXTRACT_FALLBACK_SEC: float = 60.0
const RESULTS_SHOW_SEC: float = 30.0
const FAIL_TO_RESULTS_SEC: float = 4.0
const WIPE_RESPAWN_DELAY_SEC: float = 4.0
const WIPE_GRACE_SEC: float = 3.0
const WIPE_PENALTY_FRAC: float = 0.2
const TICK_SEC: float = 0.2
const BOSS_NO_SPAWN_TIMEOUT_SEC: float = 90.0
const BOSS_RETRY_SEC: float = 3.0
const BOSS_ARENA_EDGE_M: float = 28.0
const FLAVOR_MIN_SEC: float = 75.0
const FLAVOR_MAX_SEC: float = 120.0
const BREATHER_FLAVOR_MIN_SEC: float = 45.0
const BREATHER_FLAVOR_MAX_SEC: float = 60.0
const ANN_MIN_GAP_SEC: float = 3.5        ## min gap between announcer lines (host queue)
const ANN_DUP_WINDOW_SEC: float = 10.0    ## drop the same line id within this window
const ANN_QUEUE_MAX: int = 6
const ANN_MAX_AGE_SEC: float = 15.0      ## queued low/mid priority lines older than this are dropped
const FALLEN_COOLDOWN_SEC: float = 15.0   ## "student fallen" line cooldown
## Leg travel between steps ("CityBus express"): teleport the squad to the next leg's drop point, or walk.
const TRAVEL_MODE: StringName = &"teleport"   # &"teleport" | &"walk"
const TRAVEL_SPREAD_M: float = 2.5
const DIAG_SEC: float = 10.0
const AUTOPLAY_SEC: float = 20.0
const HOLD_SLACK_M: float = 1.5
const RESPAWN_SPREAD_M: float = 2.0
const FALLBACK_SECTOR_RADIUS: float = 180.0
const HUB: Vector3 = Vector3(0.0, 0.0, 10.0)
const ALL_SECTOR_IDS: Array[StringName] = [&"S1", &"S2", &"S3", &"S4", &"S5", &"S6", &"S7"]
const ACTIVE_STATES: Array[StringName] = [&"sector", &"boss", &"extract"]

## Built-in GDD §9 lines (used only when AnnouncerLines.gd is missing).
const BUILTIN_LINES: Dictionary = {
	&"ann_campus_closed": "Attention students: campus is closed. Please remain calm while we eliminate you.",
	&"ann_match_start_1": "Welcome to finals week. Your exam proctor today is every robot on campus.",
	&"ann_sector_start": "Sector contested. Reclaim it, Boilermakers.",
	&"ann_obj_complete_1": "Objective complete. Partial credit awarded.",
	&"ann_sector_liberated": "Sector reclaimed. Hail Purdue.",
	&"ann_breather_start": "Brief intermission. Restock at a Rest Stop. Class resumes shortly.",
	&"ann_breather_end": "Break's over. Back to class.",
	&"ann_stop_captured_1": "Rest Stop reopened. Dining Services thanks you for your patronage.",
	&"ann_raid_defended": "Rest Stop defended. Snacks remain property of the students.",
	&"ann_boss_engaged": "Warning: a landmark has become hostile. Office hours are cancelled.",
	&"ann_final_exam": "Your final exam has begun. No calculators. No mercy.",
	&"ann_boss_defeated": "Landmark subdued. Somebody tell Facilities.",
	&"ann_student_fallen": "A student has fallen. Attendance will be noted.",
	&"ann_squad_wipe": "A student has fallen... all of them, actually. Tuition is non-refundable.",
	&"ann_retake": "Exam failed. You may retake it once. The curve will not save you.",
	&"ann_extract_1": "The Boilermaker Special is arriving at the Bell Tower. Board now.",
	&"ann_victory": "Campus reclaimed. Classes resume Monday. Hail Purdue.",
	&"ann_defeat_1": "You have dropped the class. No refund.",
	&"ann_dining_property": "Reminder: all dining hall food is now property of the Panopticon.",
	&"ann_weather": "Today's forecast: cloudy with a chance of laser fire.",
	&"ann_construction": "Construction on campus will continue until morale improves.",
	&"ann_tuition_lasers": "Tuition has been raised to cover the cost of the lasers.",
	&"ann_citybus": "CityBus Express now departing. Keep all limbs and weapons inside the vehicle.",
}
const BUILTIN_EVENTS: Dictionary = {
	&"match_start": [&"ann_campus_closed", &"ann_match_start_1"],
	&"sector_start": [&"ann_sector_start"],
	&"objective_complete": [&"ann_obj_complete_1"],
	&"sector_liberated": [&"ann_sector_liberated"],
	&"breather_start": [&"ann_breather_start"],
	&"breather_end": [&"ann_breather_end"],
	&"rest_stop_captured": [&"ann_stop_captured_1"],
	&"raid_defended": [&"ann_raid_defended"],
	&"boss_engaged": [&"ann_boss_engaged"],
	&"final_boss": [&"ann_final_exam"],
	&"boss_defeated": [&"ann_boss_defeated"],
	&"student_fallen": [&"ann_student_fallen"],
	&"squad_wipe": [&"ann_squad_wipe"],
	&"retake": [&"ann_retake"],
	&"extraction": [&"ann_extract_1"],
	&"victory": [&"ann_victory"],
	&"defeat": [&"ann_defeat_1"],
	&"travel": [&"ann_citybus"],
}
const BUILTIN_FLAVOR: Array[StringName] = [&"ann_dining_property", &"ann_weather", &"ann_construction", &"ann_tuition_lasers"]

signal state_changed(state: StringName)
signal phase_changed(phase: StringName)
signal results_ready(results: Dictionary)

# ---- public state (CONTRACT + markers worker) --------------------------------------------------
var state: StringName = &"lobby"
var mode: StringName = &"full"
var match_seed: int = 0
var phase: StringName = &""
var skip_intro: bool = false
var world: Node3D = null
var match_root: Node3D = null
var route: Dictionary = {}
var step_index: int = -1
var wave_director: Object = null
var economy: Object = null
var boss_encounter: Node = null
var extraction_controller: Node = null
var markers: Node = null
var interactor: Node = null
var sectors: Dictionary = {}         # StringName id -> Sector node
var sector_states: Dictionary = {}   # StringName id -> &"locked"|&"contested"|&"liberated"
var match_time: float = 0.0
var results: Dictionary = {}

# ---- test / debug knobs ---------------------------------------------------------------------------
var manual_clock: bool = false          ## tests drive time with step(delta)
var auto_return_to_lobby: bool = true   ## host calls Net.return_to_lobby() 30 s after results
var debug_force_role: int = 0           ## 0 auto, 1 host, 2 client
var verbose: bool = false
var expected_players_override: int = 0
var force_fallback_waves: bool = false
var force_fallback_economy: bool = false
var force_fallback_sectors: bool = false
var force_fallback_boss: bool = false
var force_fallback_extract: bool = false
var event_log: Array = []               ## [String] state/payout history (debug + tests)

# ---- internals --------------------------------------------------------------------------------------
var _configured: bool = false
var _scripts: Dictionary = {}
var _def_cache: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _waiting_players: bool = false
var _wait_t: float = 0.0
var _intro_t: float = 0.0
var _breather_left: float = 0.0
var _breather_ext: float = 0.0
var _breather_sector: StringName = &""
var _skip_votes: Dictionary = {}
var _flavor_t: float = 90.0
var _flavor_recent: Array = []
var _downs_this_sector: int = 0
var _completed_objs: Dictionary = {}
var _wipe_grace_until: float = -1000.0
var _pending_respawn: Dictionary = {}
## boss_spawned mirroring: Enemies/BossEncounter emit EventBus.boss_spawned on the HOST only; Match
## mirrors exactly one boss_spawned per boss spawn to clients (reset per boss step and per retake).
var _boss_spawn_mirrored: bool = false
var _boss_spawn_seen_local: bool = false
## Fall guard: players below FALL_GUARD_Y (fell through missing collision) are put back at the last
## travel destination (else the hub). Observed in a real run: S6 drop point had no ground hit.
const FALL_GUARD_Y: float = -80.0
const PRESTREAM_LEAD_SEC: float = 5.0
## Debug-only (--match_capture=DIR, non-headless): saves real_*.png viewport shots at key moments.
var match_capture_dir: String = ""
var _cap_busy: bool = false
var _cap_idx: int = 0
var _cap_counts: Dictionary = {}
var _cap_obj_id: int = 0
var _cap_obj_t: float = 0.0
var _cap_state: StringName = &""
var _cap_state_t: float = 0.0
var _cap_enemy_cd: float = 0.0
var _cap_generic_t: float = 0.0
var _cap_pending: Dictionary = {}
const PRESTREAM_RADIUS_M: float = 200.0
const PRESTREAM_DURATION_SEC: float = 30.0
const TRAVEL_HOLD_MAX_SEC: float = 3.0
var _prestreamed: bool = false
var _travel_hold: Dictionary = {}
var _guard_xf: Transform3D = Transform3D()
var _guard_set: bool = false
var _fall_acc: float = 0.0
var _boss_id: StringName = &""
var _boss_final: bool = false
var _boss_arena: Vector3 = Vector3.ZERO
var _boss_arena_radius: float = 40.0
var _boss_node: Node = null
var _boss_had_node: bool = false
var _boss_done: bool = false
var _boss_wipes: int = 0
var _boss_damage_total: float = 0.0
var _boss_wait: float = 0.0
var _boss_retry_t: float = 0.0
var _boss_tries: int = 0
var _bosses_defeated: Array = []
var _extract_t: float = 0.0
var _extract_done: bool = false
var _fail_t: float = 0.0
var _fail_reason: String = ""
var _results_t: float = 0.0
var _returned: bool = false
var _outcome: String = ""
var _stats: Dictionary = {}
var _ledger: Dictionary = {}
var _stop_states: Dictionary = {}
var _stops_paid: Dictionary = {}
var _raid_paid_at: Dictionary = {}
var _rss: Node = null
var _rss_raid_connected: bool = false
var _rss_retry: float = 0.0
var _tick_acc: float = 0.0
var _focus_t: float = 0.0
var _snapshot_dirty: bool = false
var _unmounting: bool = false
var _last_obj_text: String = ""
var _last_obj_prog: float = -1.0
var _client_boss: Dictionary = {}
var _client_ext: Dictionary = {}
var _client_threat: float = 0.0
var _client_votes: int = 0
var _pending_snapshot: Dictionary = {}
var _start_peers: Array = []
var _markers_busy: bool = false
var _mapdata_busy: bool = false
# review fixes (adversarial / pacing / perf)
var _late_granted: Dictionary = {}       ## peer -> true once late_join_grant was paid
var _left_peers: Dictionary = {}         ## peer -> true (disconnected mid-match)
var _epoch: int = 0                      ## host: id of this mount (unix ms); sent in snapshots/ticks
var _epoch_seen: int = 0                 ## client: newest epoch accepted (never reset, drops stale packets)
var _mount_counter: int = 0
var _readout_acc: float = 0.0
var _route_defs_cache: Dictionary = {}
var _route_defs_cached: bool = false
var _boss_name_cache: Dictionary = {}
var _players_cache: Array = []
var _players_cache_key: Vector3i = Vector3i(-1, -1, -1)
var _step_counter: int = 0
var _ann_clock: float = 0.0
var _ann_last_at: float = -1000.0
var _ann_last_by_id: Dictionary = {}     ## line id -> _ann_clock when played
var _ann_queue: Array = []               ## [{id, text, tags, prio, seq}]
var _ann_seq: int = 0
var _fallen_last: float = -1000.0
var _diag_t: float = 0.0
var _autoplay_t: float = 0.0
var match_debug: bool = false            ## --match_debug (or debug build): 10 s diagnostic line
var match_autoplay: bool = false         ## --match_autoplay (debug builds only): auto-complete objectives/bosses


func _ready() -> void:
	_rng.seed = 0xB01E5
	_connect_bus()
	if multiplayer != null and not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if multiplayer != null and not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func _process(delta: float) -> void:
	if not manual_clock:
		step(delta)


## Advances the match clock (tests call this directly with manual_clock = true).
func step(delta: float) -> void:
	_step_counter += 1
	if world != null and not is_instance_valid(world):
		_unmount()
		return
	if world == null or _unmounting:
		return
	_ann_clock += delta
	if _is_host():
		_host_step(delta)
		_flush_announcer()
		_tick_debug(delta)
		_tick_capture(delta)
	else:
		_client_step(delta)
		if match_debug:
			_diag_t -= delta
			if _diag_t <= 0.0:
				_diag_t = DIAG_SEC
				print("[Match] (client) " + diag_line().trim_prefix("[Match] "))
	_tick_prewarm()


# ------------------------------------------------------------- enemy prewarm (enemies_to_match_prewarm_hook.md)
## Every peer, locally from the synced state: the match-level prewarm under the intro, and one boss-type
## warm per boss when the next leg is a boss (breather before it) or the boss leg starts. Fire-and-forget
## (EnemyService time-slices); kill switches live in the service; fakes without prewarm() are skipped.
var _prewarm_match_fired: bool = false
var _prewarm_bosses: Dictionary = {}


func _prewarm_service() -> Node:
	if not is_inside_tree():
		return null
	var es: Node = get_tree().get_first_node_in_group(&"enemy_service")
	if es == null or not is_instance_valid(es) or not es.has_method(&"prewarm"):
		return null
	return es


func _tick_prewarm() -> void:
	if state == &"intro":
		if not _prewarm_match_fired:
			var es: Node = _prewarm_service()
			if es != null:
				_prewarm_match_fired = true
				var vp: Viewport = get_viewport()
				var cam: Camera3D = vp.get_camera_3d() if vp != null else null
				es.call(&"prewarm", cam)  # no await: never blocks intro_finished
		return
	var bid: StringName = _upcoming_boss_id()
	if bid != &"":
		_prewarm_boss(bid)


func _prewarm_boss(bid: StringName) -> void:
	if bid == &"" or _prewarm_bosses.has(bid):
		return
	var es: Node = _prewarm_service()
	if es == null:
		return
	_prewarm_bosses[bid] = true
	_log("prewarm boss %s" % bid)
	es.call(&"prewarm", null, {"types": [bid], "settle_sec": 0.0, "wait_player": false})


## Boss id of the current boss leg, or of the next leg while in the breather before it; else &"".
func _upcoming_boss_id() -> StringName:
	var steps: Variant = route.get("steps", [])
	if not (steps is Array):
		return &""
	var idx: int = -1
	if state == &"boss":
		idx = step_index
	elif phase == &"breather":
		idx = step_index + 1
	if idx < 0 or idx >= (steps as Array).size() or not ((steps as Array)[idx] is Dictionary):
		return &""
	var st: Dictionary = (steps as Array)[idx]
	if StringName(str(st.get("kind", ""))) != &"boss":
		return &""
	return StringName(str(st.get("id", "")))


# =========================================================================================== setup
func configure(p_mode: StringName, p_seed: int) -> void:
	mode = MatchRoute.normalize_mode(p_mode)
	match_seed = p_seed
	_configured = true


func get_state() -> StringName:
	return state


func _read_config() -> void:
	var m: Variant = null
	var s: Variant = null
	var sk: bool = false
	var net: Node = MatchUtil.get_autoload("Net")
	if net != null:
		var mc: Variant = net.get("match_config")
		if mc is Dictionary:
			var mcd: Dictionary = mc
			if str(mcd.get("mode", "")) != "":
				m = mcd.get("mode")
			if mcd.has("seed"):
				s = int(mcd.get("seed", 0))
			sk = bool(mcd.get("skip_intro", false))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	args.append_array(OS.get_cmdline_args())
	for a: String in args:
		if a.begins_with("--mode=") and m == null:
			m = a.substr(7)
		elif a.begins_with("--seed=") and s == null:
			s = a.substr(7).to_int()
		elif a == "--skip_intro" or a == "--skip-intro":
			sk = true
		elif a == "--match_debug":
			match_debug = true
		elif a == "--match_autoplay" and OS.is_debug_build():
			match_autoplay = true
		elif a.begins_with("--match_capture=") and OS.is_debug_build():
			match_capture_dir = a.substr(16)
			match_debug = true
	if not _configured:
		mode = MatchRoute.normalize_mode(m if m != null else &"full")
		match_seed = int(s) if s != null else (randi() % 1000000)
	skip_intro = skip_intro or sk


func mount_world(w: Node3D) -> void:
	if w == null or not is_instance_valid(w):
		return
	if world == w and match_root != null and is_instance_valid(match_root):
		return
	if world != null:
		_unmount()
	world = w
	_unmounting = false
	_read_config()
	var keep_snap: Dictionary = _pending_snapshot
	_reset_runtime()
	_mount_counter += 1
	_epoch = int(Time.get_unix_time_from_system() * 1000.0) + _mount_counter
	var systems: Node = w.get_node_or_null("Systems")
	if systems == null:
		systems = Node3D.new()
		systems.name = "Systems"
		w.add_child(systems)
	var old: Node = systems.get_node_or_null("Match")
	if old != null:
		old.name = "Match_old"
		old.queue_free()
	match_root = Node3D.new()
	match_root.name = "Match"
	systems.add_child(match_root)
	if not w.tree_exiting.is_connected(_on_world_exiting):
		w.tree_exiting.connect(_on_world_exiting)
	_create_peer_helpers()
	if _is_host():
		route = MatchRoute.build(mode, match_seed, _route_defs())
		_init_sector_states()
		_build_sector_nodes()
		_create_host_systems()
		_waiting_players = true
		_wait_t = 0.0
		_log("mounted (host) mode=%s seed=%d route=%s" % [mode, match_seed, str(route.get("sectors", []))])
		_try_start_intro()
	else:
		_log("mounted (client)")
		if not keep_snap.is_empty():
			apply_snapshot(keep_snap)
		_request_snapshot()


func _reset_runtime() -> void:
	_boss_spawn_mirrored = false
	_boss_spawn_seen_local = false
	_guard_set = false
	_fall_acc = 0.0
	_prestreamed = false
	_travel_hold = {}
	_prewarm_match_fired = false
	_prewarm_bosses.clear()
	if is_inside_tree() and get_tree().root.has_meta(&"carillon_finale"):
		get_tree().root.remove_meta(&"carillon_finale")  # enemies_to_match_carillon_finale.md
	state = &"lobby"
	phase = &""
	route = {}
	step_index = -1
	sectors.clear()
	sector_states.clear()
	match_time = 0.0
	results = {}
	event_log.clear()
	wave_director = null
	economy = null
	boss_encounter = null
	extraction_controller = null
	markers = null
	interactor = null
	_waiting_players = false
	_wait_t = 0.0
	_intro_t = 0.0
	_breather_left = 0.0
	_breather_ext = 0.0
	_skip_votes.clear()
	_flavor_recent.clear()
	_downs_this_sector = 0
	_completed_objs.clear()
	_wipe_grace_until = -1000.0
	_pending_respawn = {}
	_boss_id = &""
	_boss_node = null
	_boss_done = false
	_boss_wipes = 0
	_bosses_defeated.clear()
	_extract_done = false
	_fail_t = 0.0
	_results_t = 0.0
	_returned = false
	_outcome = ""
	_stats.clear()
	_ledger.clear()
	_stop_states.clear()
	_stops_paid.clear()
	_raid_paid_at.clear()
	_rss = null
	_rss_raid_connected = false
	_client_boss = {}
	_client_ext = {}
	_last_obj_text = ""
	_last_obj_prog = -1.0
	_pending_snapshot = {}
	_fail_reason = ""
	_boss_final = false
	_boss_had_node = false
	_breather_sector = &""
	_client_votes = 0
	_client_threat = 0.0
	_tick_acc = 0.0
	_snapshot_dirty = false
	_start_peers = []
	_late_granted.clear()
	_left_peers.clear()
	_readout_acc = 0.0
	_route_defs_cache = {}
	_route_defs_cached = false
	_boss_name_cache.clear()
	_players_cache = []
	_players_cache_key = Vector3i(-1, -1, -1)
	_ann_queue.clear()
	_ann_last_by_id.clear()
	_ann_last_at = -1000.0
	_fallen_last = -1000.0
	_diag_t = 0.0
	_autoplay_t = 0.0
	_rng.seed = hash([match_seed, "match_rng"])
	_flavor_t = _rng.randf_range(FLAVOR_MIN_SEC, FLAVOR_MAX_SEC)


func _on_world_exiting() -> void:
	_unmount()


func _unmount() -> void:
	if _unmounting and world == null:
		return
	_unmounting = true
	if boss_encounter != null and is_instance_valid(boss_encounter) and boss_encounter.has_method(&"cleanup"):
		boss_encounter.call(&"cleanup")
	if world != null and is_instance_valid(world) and world.tree_exiting.is_connected(_on_world_exiting):
		world.tree_exiting.disconnect(_on_world_exiting)
	if match_root != null and is_instance_valid(match_root) and not match_root.is_queued_for_deletion():
		match_root.queue_free()
	world = null
	match_root = null
	wave_director = null
	economy = null
	boss_encounter = null
	extraction_controller = null
	markers = null
	interactor = null
	sectors.clear()
	_boss_node = null
	_rss = null
	_pending_snapshot = {}
	_ann_queue.clear()
	_players_cache = []
	_players_cache_key = Vector3i(-1, -1, -1)
	state = &"lobby"
	phase = &""
	_unmounting = false


func _create_peer_helpers() -> void:
	var ms: Script = _script(P_MARKERS)
	if ms != null:
		var m: Variant = ms.new()
		if m is Node:
			markers = m
			markers.name = "Markers"
			match_root.add_child(markers)
		elif m is Object and not (m is RefCounted):
			(m as Object).free()
	var isc: Script = _script(P_INTERACTOR)
	if isc != null:
		var i: Variant = isc.new()
		if i is Node:
			interactor = i
			interactor.name = "ObjectiveInteractor"
			match_root.add_child(interactor)
		elif i is Object and not (i is RefCounted):
			(i as Object).free()


func _create_host_systems() -> void:
	var wd: Node = null
	if not force_fallback_waves:
		var ws: Script = _script(P_WAVES)
		if ws != null:
			var o: Variant = ws.new()
			if o is Node:
				wd = o
	if wd == null:
		wd = FallbackWaves.new()
	wd.name = "WaveDirector"
	match_root.add_child(wd)
	if wd.has_method(&"setup"):
		wd.call(&"setup", world, self)
	wave_director = wd
	var ec: Object = null
	if not force_fallback_economy:
		var es: Script = _script(P_ECONOMY)
		if es != null:
			var e: Variant = es.new()
			if e is Object and (e as Object).has_method(&"team_payout"):
				ec = e
	if ec == null:
		ec = FallbackEconomy.new()
	economy = ec
	if ec.has_method(&"setup"):
		ec.call(&"setup", self)
	if ec.has_signal(&"balance_changed"):
		ec.connect(&"balance_changed", _on_balance_changed)


# ======================================================================================= sectors
func _init_sector_states() -> void:
	sector_states.clear()
	for id: StringName in ALL_SECTOR_IDS:
		sector_states[id] = &"locked"


func _route_sector_ids() -> Array:
	var out: Array = []
	for s: Variant in route.get("sectors", []):
		out.append(StringName(str(s)))
	return out


func _sector_seed(sid: StringName) -> int:
	return absi(hash([match_seed, String(sid)])) % 2147483647


func _build_sector_nodes() -> void:
	if match_root == null or not is_instance_valid(match_root):
		return
	var want: Array = _route_sector_ids()
	for id: Variant in sectors.keys():
		if not (id in want):
			var n: Node = sectors[id]
			if n != null and is_instance_valid(n):
				n.queue_free()
			sectors.erase(id)
	for sid: StringName in want:
		if sectors.has(sid) and is_instance_valid(sectors[sid]):
			continue
		var node: Node = _make_sector(sid)
		if node != null:
			sectors[sid] = node


func _make_sector(sid: StringName) -> Node:
	var def: Dictionary = get_sector_def(sid)
	var seed_v: int = _sector_seed(sid)
	var node: Node = null
	if not force_fallback_sectors:
		var ss: Script = _script(P_SECTOR)
		if ss != null:
			var o: Variant = ss.new()
			if o is Node:
				node = o
			elif o is Object and not (o is RefCounted):
				(o as Object).free()
	if node != null:
		node.set(&"match_node", self)
		node.set(&"world", world)
		if node.has_method(&"setup"):
			node.call(&"setup", def, seed_v)
		node.name = "Sector_%s" % sid
		match_root.add_child(node)
		return node
	var fs := FallbackSector.new()
	fs.setup(def, seed_v)
	fs.name = "Sector_%s" % sid
	fs.build_objectives(FallbackObjective, world, self)
	match_root.add_child(fs)
	return fs


func _set_sector_state(sid: StringName, st: StringName) -> void:
	if sid == &"":
		return
	var prev: StringName = sector_states.get(sid, &"locked")
	if prev == st:
		return
	sector_states[sid] = st
	var n: Node = _sector_node(sid)
	if n != null and n.has_method(&"set_sector_state"):
		n.call(&"set_sector_state", st)
	_log("sector %s -> %s" % [sid, st])
	MatchUtil.emit_bus(&"sector_state_changed", [sid, st, get_sector_progress(sid)])
	_snapshot_dirty = true


func _sector_node(sid: StringName) -> Node:
	var n: Variant = sectors.get(sid, null)
	if n is Node and is_instance_valid(n):
		return n
	return null


func _current_sector() -> Node:
	return _sector_node(get_current_sector_id())


func _sector_objectives(sec: Node) -> Array:
	if sec == null:
		return []
	var v: Variant = null
	if sec.has_method(&"get_objectives"):
		v = sec.call(&"get_objectives")
	else:
		v = sec.get(&"objectives")
	var out: Array = []
	if v is Array:
		for o: Variant in v:
			if o is Node and is_instance_valid(o):
				out.append(o)
	return out


func _all_objectives_complete(sec: Node) -> bool:
	var objs: Array = _sector_objectives(sec)
	if objs.is_empty():
		return false
	for o: Node in objs:
		if not (o.has_method(&"is_complete") and bool(o.call(&"is_complete"))):
			return false
	return true


func _obj_key(o: Node) -> String:
	var sid: String = str(o.get(&"sector_id")) if o.get(&"sector_id") != null else ""
	var oid: String = str(o.get(&"objective_id")) if o.get(&"objective_id") != null else str(o.name)
	return "%s/%s" % [sid, oid]


# ===================================================================================== host step
func _host_step(delta: float) -> void:
	if state in ACTIVE_STATES or state == &"intro":
		match_time += delta
	if manual_clock and economy != null and economy.has_method(&"set_clock"):
		economy.call(&"set_clock", match_time)
	_rss_retry -= delta
	if _rss_retry <= 0.0:
		_rss_retry = 1.0
		_connect_rest_stops()
	if wave_director != null and is_instance_valid(wave_director) and state in ACTIVE_STATES:
		if wave_director.has_method(&"host_tick"):
			wave_director.call(&"host_tick", delta)
	match state:
		&"lobby":
			if _waiting_players:
				_wait_t += delta
				_try_start_intro()
		&"intro":
			_intro_t += delta
			if _intro_t >= INTRO_MAX_SEC:
				_log("intro auto-advance (120 s safety)")
				begin()
		&"sector":
			if phase == &"breather":
				_tick_breather(delta)
			else:
				_tick_active_sector(delta)
		&"boss":
			if phase == &"breather":
				_tick_breather(delta)
			else:
				_tick_boss(delta)
		&"extract":
			_tick_extract(delta)
		&"failed":
			_fail_t += delta
			if _fail_t >= FAIL_TO_RESULTS_SEC and results.is_empty():
				_finish("defeat")
		&"results":
			_results_t += delta
			if _results_t >= RESULTS_SHOW_SEC and not _returned:
				_returned = true
				_return_to_lobby()
	_tick_pending_respawn()
	_tick_travel_hold(delta)
	_fall_acc += delta
	if _fall_acc >= 0.5:
		_fall_acc = 0.0
		_tick_fall_guard()
	_readout_acc += delta
	if _readout_acc >= TICK_SEC:
		_readout_acc = 0.0
		_update_objective_readout()
	_tick_acc += delta
	if _tick_acc >= TICK_SEC:
		_tick_acc = 0.0
		_send_tick()
	if _snapshot_dirty:
		_snapshot_dirty = false
		_send_snapshot()


func _expected_players() -> int:
	if expected_players_override > 0:
		return expected_players_override
	var net: Node = MatchUtil.get_autoload("Net")
	if net != null:
		var pl: Variant = net.get("players")
		if pl is Dictionary and not (pl as Dictionary).is_empty():
			return (pl as Dictionary).size()
	return 1


func _try_start_intro() -> void:
	if not _waiting_players or state != &"lobby":
		return
	var n: int = get_player_nodes().size()
	if n >= _expected_players() or _wait_t >= SPAWN_WAIT_SEC:
		if n < _expected_players():
			_log("player wait timeout (%d/%d spawned)" % [n, _expected_players()])
		_waiting_players = false
		_enter_intro()


func _enter_intro() -> void:
	_intro_t = 0.0
	phase = &""
	_set_state(&"intro")
	# match_start is held until the intro ends (begin()); nothing is announced during the intro.
	if skip_intro:
		begin()


## Cinematics calls this on the host when the intro ends (idempotent). Clients cannot advance the
## intro: only the host's call or the 120 s safety timeout does.
func intro_finished() -> void:
	if not _is_host():
		return
	if state == &"intro":
		begin()


## Kept for RPC-table compatibility with older peers; client requests are ignored.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_intro_finished() -> void:
	return


## Optional cinematics gate (not used: Match does not wait for a boss intro).
func boss_intro_finished() -> void:
	pass


func begin() -> void:
	if not _is_host() or world == null:
		return
	if state != &"lobby" and state != &"intro":
		return
	_waiting_players = false
	var peers: Array = []
	for p: Node in get_player_nodes():
		peers.append(MatchUtil.peer_of(p))
	if peers.is_empty():
		peers = [1]
	_start_peers = peers
	for pid: Variant in peers:
		_ensure_stats(int(pid))
	if economy != null and economy.has_method(&"reset"):
		economy.call(&"reset", peers)
	match_time = 0.0
	step_index = -1
	announce_event(&"match_start")  # allowed through the intro hold; plays before the sector line
	_advance()


func _advance() -> void:
	var steps: Array = route.get("steps", [])
	step_index += 1
	if step_index >= steps.size():
		if step_index > 0:
			_travel_to(&"extract", {})
		_enter_extract()
		return
	var st: Dictionary = steps[step_index]
	if step_index > 0:
		_travel_to(StringName(str(st.get("kind", ""))), st)
	if StringName(str(st.get("kind", ""))) == &"sector":
		_enter_sector(st)
	else:
		_enter_boss(st)


# ------------------------------------------------------------------------------------ sector step
func _enter_sector(st: Dictionary) -> void:
	var sid := StringName(str(st.get("id", "")))
	var sec: Node = _sector_node(sid)
	if sec == null:
		sec = _make_sector(sid)
		if sec != null:
			sectors[sid] = sec
	phase = &"active"
	_downs_this_sector = 0
	_skip_votes.clear()
	for p: Node in get_player_nodes():
		if p.has_method(&"reset_sector_downs"):
			p.call(&"reset_sector_downs")
	_set_state(&"sector")
	_set_sector_state(sid, &"contested")
	if sec != null and sec.has_method(&"start"):
		sec.call(&"start")
	var def: Dictionary = get_sector_def(sid)
	if wave_director != null and is_instance_valid(wave_director):
		if wave_director.has_method(&"set_sector"):
			wave_director.call(&"set_sector", sid, get_sector_polygon(sid))
		if wave_director.has_method(&"set_intensity"):
			wave_director.call(&"set_intensity", &"sector")
		if wave_director.has_method(&"set_focus"):
			wave_director.call(&"set_focus", def.get("center", HUB), float(def.get("radius", FALLBACK_SECTOR_RADIUS)))
	_flavor_t = _rng.randf_range(FLAVOR_MIN_SEC, FLAVOR_MAX_SEC)
	var tags: Dictionary = {"location": str(def.get("name", MatchRoute.sector_name(sid)))}
	if not announce_event(StringName("sector_start_%s" % sid), tags):
		announce_event(&"sector_start", tags)
	_send_snapshot()


func _tick_active_sector(delta: float) -> void:
	var sec: Node = _current_sector()
	if sec != null and sec.has_method(&"host_tick"):
		sec.call(&"host_tick", delta, get_player_nodes())
	if state != &"sector" or phase != &"active":
		return  # liberation signal fired inside host_tick
	_poll_objectives(sec)
	if _all_objectives_complete(sec):
		_on_sector_liberated()
		return
	_focus_t -= delta
	if _focus_t <= 0.0:
		_focus_t = 1.0
		var ao: Node = get_active_objective()
		if ao != null and wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"set_focus"):
			var fp: Variant = ao.call(&"get_spawn_focus") if ao.has_method(&"get_spawn_focus") else MatchUtil.pos_of(ao)
			if fp is Vector3:
				wave_director.call(&"set_focus", fp, 60.0)
	_flavor_t -= delta
	if _flavor_t <= 0.0:
		_flavor_t = _rng.randf_range(FLAVOR_MIN_SEC, FLAVOR_MAX_SEC)
		_announce_flavor()


func _poll_objectives(sec: Node) -> void:
	for o: Node in _sector_objectives(sec):
		if o.has_method(&"is_complete") and bool(o.call(&"is_complete")) and not _completed_objs.has(_obj_key(o)):
			_on_sector_objective_completed(o)


func _on_sector_objective_completed(a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	if not _is_host() or state != &"sector" or phase != &"active":
		return
	if not (a is Node) or not is_instance_valid(a):
		return
	var o: Node = a
	var key: String = _obj_key(o)
	if _completed_objs.has(key):
		return
	_completed_objs[key] = true
	team_payout(&"objective")
	if economy is FallbackEconomy or economy == null:
		for pid: Variant in _stats.keys():
			_stats[pid]["objectives"] = int(_stats[pid].get("objectives", 0)) + 1
	if not _all_objectives_complete(_current_sector()):
		announce_event(&"objective_complete")  # the last one: sector_liberated plays instead
	_snapshot_dirty = true


func _on_sector_liberated(_a: Variant = null, _b: Variant = null) -> void:
	if not _is_host() or state != &"sector" or phase != &"active":
		return
	var sid: StringName = get_current_sector_id()
	var sec: Node = _sector_node(sid)
	_poll_objectives(sec)
	_set_sector_state(sid, &"liberated")
	team_payout(&"sector")
	if _downs_this_sector == 0:
		team_payout(&"no_down")
	_purge_announcements(&"objective_complete")
	announce_event(&"sector_liberated", {"location": MatchRoute.sector_name(sid)})
	_enter_breather(sid)


func _enter_breather(sid: StringName) -> void:
	phase = &"breather"
	_prestreamed = false
	_breather_left = BREATHER_SEC
	_breather_ext = 0.0
	_breather_sector = sid
	_skip_votes.clear()
	_flavor_t = _rng.randf_range(BREATHER_FLAVOR_MIN_SEC, BREATHER_FLAVOR_MAX_SEC)
	if wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"set_intensity"):
		wave_director.call(&"set_intensity", &"breather")
	phase_changed.emit(phase)
	announce_event(&"breather_start")
	_set_state(state)


func _tick_breather(delta: float) -> void:
	_breather_left -= delta
	if not _prestreamed and _breather_left <= PRESTREAM_LEAD_SEC:
		_prestreamed = true
		_prestream_next_leg()
	if _breather_left <= 0.0 and _breather_ext < BREATHER_EXT_MAX_SEC and _capturing_in_sector(_breather_sector):
		var add: float = minf(BREATHER_EXT_STEP_SEC, BREATHER_EXT_MAX_SEC - _breather_ext)
		_breather_ext += add
		_breather_left += add
		_log("breather extended +%.0f s (rest stop capturing)" % add)
	if _all_voted() or _breather_left <= 0.0:
		_end_breather()
		return
	_flavor_t -= delta
	if _flavor_t <= 0.0:
		_flavor_t = _rng.randf_range(BREATHER_FLAVOR_MIN_SEC, BREATHER_FLAVOR_MAX_SEC)
		_announce_flavor()


func _capturing_in_sector(sid: StringName) -> bool:
	var rss: Node = get_rest_stop_system()
	if rss == null or not rss.has_method(&"get_stops"):
		return false
	var stops: Variant = rss.call(&"get_stops")
	if not (stops is Array):
		return false
	for s: Variant in stops:
		if not (s is Node) or not is_instance_valid(s):
			continue
		var sn: Node = s
		if str(sn.get(&"state")) != "capturing":
			continue
		var ssec: String = ""
		var data: Variant = sn.get(&"data")
		if data is Dictionary:
			ssec = str((data as Dictionary).get("sector", ""))
		elif sn.get(&"sector") != null:
			ssec = str(sn.get(&"sector"))
		if sid == &"" or ssec == "" or ssec == String(sid):
			return true
	return false


func _all_voted() -> bool:
	var peers: Array = []
	for p: Node in get_player_nodes():
		peers.append(MatchUtil.peer_of(p))
	if peers.is_empty():
		return false
	for pid: Variant in peers:
		if not _skip_votes.has(int(pid)):
			return false
	return true


func _end_breather() -> void:
	if phase != &"breather":
		return
	announce_event(&"breather_end")
	phase = &""
	_skip_votes.clear()
	phase_changed.emit(phase)
	_advance()


## Clients: Match.request_skip_breather.rpc_id(1); local helper that does the right thing on any peer.
func vote_skip_breather() -> void:
	if _is_host():
		request_skip_breather()
	elif _has_remote_peers():
		request_skip_breather.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func request_skip_breather() -> void:
	if not _is_host() or phase != &"breather":
		return
	var peer: int = multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = multiplayer.get_unique_id()
	_skip_votes[peer] = true
	_snapshot_dirty = true


## Test helper: record a skip vote for a specific peer.
func debug_vote_skip(peer: int) -> void:
	if phase == &"breather":
		_skip_votes[peer] = true


# -------------------------------------------------------------------------------------- boss step
func _enter_boss(st: Dictionary) -> void:
	_boss_id = StringName(str(st.get("id", "")))
	_prewarm_boss(_boss_id)  # no-op if the breather already warmed it; host-side before spawn
	_boss_spawn_mirrored = false
	_boss_spawn_seen_local = false
	_boss_final = bool(st.get("final", false))
	_boss_done = false
	_boss_wipes = 0
	_boss_damage_total = 0.0
	_boss_wait = 0.0
	_boss_tries = 0
	_boss_retry_t = 0.0
	_boss_node = null
	_boss_had_node = false
	phase = &"active"
	var arena_v: Variant = st.get("arena", MatchRoute.arena_of(_boss_id))
	var arena: Vector3 = arena_v if arena_v is Vector3 else MatchRoute.arena_of(_boss_id)
	_boss_arena_radius = 40.0
	var es_ar: Dictionary = _es_arena(_boss_id)
	if not es_ar.is_empty():
		arena = es_ar["center"]
		_boss_arena_radius = float(es_ar.get("radius", 40.0))
	_boss_arena = MatchUtil.snap_to_ground(world, arena)
	var bname: String = _boss_display_name(_boss_id)
	var enc: Node = null
	if not force_fallback_boss:
		var bs: Script = _script(P_BOSS)
		if bs != null:
			var o: Variant = bs.new()
			if o is Node:
				enc = o
			elif o is Object and not (o is RefCounted):
				(o as Object).free()
	_set_state(&"boss")
	announce_event(&"final_boss" if _boss_final else &"boss_engaged", {"name": bname})
	if enc != null:
		enc.name = "BossEncounter"
		match_root.add_child(enc)
		boss_encounter = enc
		for pair: Array in [[&"boss_defeated", _on_enc_defeated], [&"defeated", _on_enc_defeated],
				[&"boss_failed", _on_enc_failed], [&"failed", _on_enc_failed],
				[&"wipe_retake", _on_enc_retake], [&"boss_spawned", _on_enc_spawned]]:
			var sig: StringName = pair[0]
			var cb: Callable = pair[1]
			if enc.has_signal(sig) and not enc.is_connected(sig, cb):
				enc.connect(sig, cb)
		if enc.has_method(&"setup"):
			enc.call(&"setup", world, self, _boss_id, _boss_arena, {"final": _boss_final, "mode": mode, "display_name": bname})
		_sync_boss_arena()
		if enc.has_method(&"start"):
			enc.call(&"start")
	else:
		if wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"set_intensity"):
			wave_director.call(&"set_intensity", &"boss")
		_spawn_fallback_boss()
		_mirror_boss_spawned(not _boss_spawn_seen_local)
	_send_snapshot()


func _spawn_fallback_boss() -> void:
	_boss_tries += 1
	_boss_retry_t = BOSS_RETRY_SEC
	var n: Variant = null
	if wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"spawn_at"):
		n = wave_director.call(&"spawn_at", _boss_id, _boss_arena, {"boss": true, "tag": &"boss", "force": true,
			"x": {"arena_center": _boss_arena, "arena_radius": _boss_arena_radius}})
	if n is Node and is_instance_valid(n):
		_boss_node = n
		_boss_had_node = true
		if not (n as Node).is_in_group(&"boss"):
			(n as Node).add_to_group(&"boss")
		_log("fallback boss spawned: %s" % _boss_id)


func _tick_boss(delta: float) -> void:
	_boss_wait += delta
	if boss_encounter != null and is_instance_valid(boss_encounter):
		if boss_encounter.has_method(&"host_tick"):
			boss_encounter.call(&"host_tick", delta, get_player_nodes())
		_sync_boss_arena()
		return
	if _boss_done:
		return
	if _boss_had_node:
		if _boss_node_dead():
			_on_boss_defeated_internal(true)
		return
	_boss_retry_t -= delta
	if _boss_retry_t <= 0.0 and _boss_tries < 3:
		_spawn_fallback_boss()
	if not _boss_had_node and _boss_wait >= BOSS_NO_SPAWN_TIMEOUT_SEC:
		push_warning("Match: no spawn path for boss %s; auto-resolving after %.0f s" % [_boss_id, BOSS_NO_SPAWN_TIMEOUT_SEC])
		_on_boss_defeated_internal(true)


func _boss_node_dead() -> bool:
	if _boss_node == null or not is_instance_valid(_boss_node) or _boss_node.is_queued_for_deletion():
		return true
	for k: StringName in [&"hp", &"health", &"current_hp"]:
		var v: Variant = _boss_node.get(k)
		if (v is float or v is int) and float(v) <= 0.0:
			return true
	return false


func _on_enc_spawned(_a: Variant = null, b: Variant = null) -> void:
	if b is Node and is_instance_valid(b):
		_boss_node = b
		_boss_had_node = true
	# BossEncounter/EnemyBase already emitted EventBus.boss_spawned on the host; mirror to clients once.
	_mirror_boss_spawned(false)


## Sends boss_spawned to clients once per boss spawn (and to the host bus too when emit_local).
func _mirror_boss_spawned(emit_local: bool) -> void:
	if _boss_spawn_mirrored:
		return
	_boss_spawn_mirrored = true
	var args: Array = [_boss_id, _boss_display_name(_boss_id)]
	if emit_local:
		_emit_all(&"boss_spawned", args)
	else:
		_emit_remote(&"boss_spawned", args)


## Host: notes that something (EnemyBase/BossEncounter) emitted boss_spawned locally.
func _on_bus_boss_spawned(_id: Variant = null, _name: Variant = null) -> void:
	if _is_host() and state == &"boss":
		_boss_spawn_seen_local = true


func _on_enc_defeated(_a: Variant = null, _b: Variant = null) -> void:
	_on_boss_defeated_internal(false)


func _on_enc_failed(_a: Variant = null, _b: Variant = null) -> void:
	if state == &"boss" and not _boss_done:
		_fail("boss_wipe")


func _on_enc_retake(_a: Variant = null, _b: Variant = null) -> void:
	if state != &"boss":
		return
	_boss_wipes += 1
	_boss_spawn_mirrored = false  # the encounter respawns the boss; mirror the new spawn once
	_boss_spawn_seen_local = false
	_schedule_respawn(&"boss")


func _on_bus_boss_defeated(boss_id: StringName) -> void:
	if not _is_host() or world == null or state != &"boss" or phase != &"active":
		return
	if boss_id != _boss_id:
		return
	# The bus already fired on the host (by the boss or the encounter); only mirror to clients.
	_on_boss_defeated_internal(false)


func _on_boss_defeated_internal(emit_local: bool) -> void:
	if state != &"boss" or _boss_done:
		return
	_boss_done = true
	var bname: String = _boss_display_name(_boss_id)
	_bosses_defeated.append(bname)
	team_payout(&"final_boss" if _boss_final else &"boss")
	if emit_local:
		_emit_all(&"boss_defeated", [_boss_id])
	else:
		_emit_remote(&"boss_defeated", [_boss_id])
	announce_event(&"boss_defeated", {"name": bname})
	if boss_encounter != null and is_instance_valid(boss_encounter):
		if boss_encounter.has_method(&"cleanup"):
			boss_encounter.call(&"cleanup")
		boss_encounter.queue_free()
	boss_encounter = null
	_boss_node = null
	_pending_respawn = {}
	if _boss_final:
		_set_sector_state(&"S2", &"liberated")
		_advance()
	else:
		_enter_breather(&"")


# ------------------------------------------------------------------------------------ extraction
func _enter_extract() -> void:
	phase = &"active"
	_extract_t = 0.0
	_extract_done = false
	var enc: Node = null
	if not force_fallback_extract:
		var es: Script = _script(P_EXTRACT)
		if es != null:
			var o: Variant = es.new()
			if o is Node:
				enc = o
			elif o is Object and not (o is RefCounted):
				(o as Object).free()
	_set_state(&"extract")
	announce_event(&"extraction")
	if enc != null:
		enc.name = "Extraction"
		match_root.add_child(enc)
		extraction_controller = enc
		if enc.has_signal(&"extraction_complete"):
			enc.connect(&"extraction_complete", _on_extraction_complete)
		if enc.has_method(&"setup"):
			enc.call(&"setup", world, self, get_hub_position())
		if enc.has_method(&"start"):
			enc.call(&"start")
		_emit_remote(&"extraction_started", [])
	else:
		if wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"set_intensity"):
			wave_director.call(&"set_intensity", &"extract")
		_emit_all(&"extraction_started", [])
	_send_snapshot()


func _tick_extract(delta: float) -> void:
	if _extract_done:
		return
	_extract_t += delta
	if extraction_controller != null and is_instance_valid(extraction_controller):
		if extraction_controller.has_method(&"host_tick"):
			extraction_controller.call(&"host_tick", delta, get_player_nodes())
		return
	if _extract_t >= EXTRACT_FALLBACK_SEC:
		var boarded: Array = []
		for p: Node in get_alive_players():
			boarded.append(MatchUtil.peer_of(p))
		_emit_all(&"train_departed", [])
		_on_extraction_complete(boarded, true)


func _on_extraction_complete(boarded: Variant = [], from_fallback: bool = false) -> void:
	if state != &"extract" or _extract_done:
		return
	_extract_done = true
	if not from_fallback:
		_emit_remote(&"train_departed", [])
	_log("extraction complete, boarded=%s" % str(boarded))
	_finish("victory")


# --------------------------------------------------------------------------------- results / fail
func _fail(reason: String) -> void:
	if state == &"failed" or state == &"results":
		return
	_fail_reason = reason
	_fail_t = 0.0
	phase = &""
	_pending_respawn = {}
	if wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"set_intensity"):
		wave_director.call(&"set_intensity", &"off")
	announce_event(&"defeat")
	_log("FAILED: %s" % reason)
	_set_state(&"failed")


func _finish(outcome: String) -> void:
	if state == &"results":
		return
	_outcome = outcome
	phase = &""
	_results_t = 0.0
	if wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"set_intensity"):
		wave_director.call(&"set_intensity", &"off")
	results = _build_results(outcome)
	if outcome == "victory":
		announce_event(&"victory")
	if _has_remote_peers():
		_rpc_results.rpc(results)
	results_ready.emit(results)
	_set_state(&"results")


@rpc("authority", "call_remote", "reliable")
func _rpc_results(res: Dictionary) -> void:
	if _is_host():
		return
	results = res
	results_ready.emit(res)


func _return_to_lobby() -> void:
	if not auto_return_to_lobby:
		return
	var net: Node = MatchUtil.get_autoload("Net")
	if net != null and net.has_method(&"return_to_lobby"):
		if net.has_method(&"is_host") and not bool(net.call(&"is_host")) and _has_remote_peers():
			return
		net.call(&"return_to_lobby")


func _build_results(outcome: String) -> Dictionary:
	var peers: Dictionary = {}
	for pid: Variant in _stats.keys():
		peers[int(pid)] = true
	for pid: Variant in _start_peers:
		peers[int(pid)] = true
	for p: Node in get_player_nodes():
		peers[MatchUtil.peer_of(p)] = true
	var econ_stats: Dictionary = {}
	if economy != null and economy.has_method(&"get_all_stats"):
		var v: Variant = economy.call(&"get_all_stats")
		if v is Dictionary:
			econ_stats = v
	var players: Dictionary = {}
	for pid: Variant in peers.keys():
		var peer: int = int(pid)
		var mine: Dictionary = _stats.get(peer, {})
		var es: Dictionary = econ_stats.get(peer, {})
		var use_econ: bool = not es.is_empty()
		if _left_peers.has(peer) and not _peer_has_stats(mine, es):
			continue  # departed without contributing anything
		players[peer] = {
			"name": _player_name(peer),
			"color": _player_color(peer),
			"kills": int(es.get(&"kills", 0)) if use_econ else int(mine.get("kills", 0)),
			"weakpoint_kills": int(es.get(&"weakpoint_kills", 0)) if use_econ else int(mine.get("weakpoint_kills", 0)),
			"assists": int(es.get(&"assists", 0)) if use_econ else 0,
			"objectives": int(es.get(&"objectives", 0)) if use_econ else int(mine.get("objectives", 0)),
			"damage_dealt": float(es.get(&"damage_dealt", 0.0)) if use_econ else float(mine.get("damage_dealt", 0.0)),
			"boss_damage": float(mine.get("boss_damage", 0.0)),
			"downs": int(mine.get("downs", 0)),
			"deaths": int(mine.get("deaths", 0)),
			"revives": int(mine.get("revives", 0)),
			"bb_earned": int(es.get(&"earned_total", 0)) if use_econ else int(mine.get("bb_earned", 0)),
			"bb_spent": int(es.get(&"spent_total", 0)) if use_econ else int(mine.get("bb_spent", 0)),
			"bb_final": get_bb(peer),
		}
		if _left_peers.has(peer):
			players[peer]["left"] = true
	var libs: int = 0
	var rs: Array = _route_sector_ids()
	for sid: StringName in rs:
		if sector_states.get(sid, &"locked") == &"liberated":
			libs += 1
	var sec_strs: Array = []
	for sid: StringName in rs:
		sec_strs.append(String(sid))
	var out: Dictionary = Results.build({
		"outcome": outcome, "mode": mode, "duration_sec": match_time,
		"sectors_liberated": libs, "sectors_total": rs.size(), "sectors": sec_strs,
		"bosses_defeated": _bosses_defeated.duplicate(), "players": players,
	})
	out["seed"] = match_seed
	out["fail_reason"] = _fail_reason if outcome != "victory" else ""
	# Final boss pays 0 BB; the transcript grants credit hours instead (Economy.FINAL_BOSS_CREDIT_HOURS).
	var ch: int = 0
	if outcome == "victory":
		ch = 100
		var es: Script = _script(P_ECONOMY)
		if es != null:
			var cm: Dictionary = es.get_script_constant_map()
			if cm.has("FINAL_BOSS_CREDIT_HOURS"):
				ch = int(cm["FINAL_BOSS_CREDIT_HOURS"])
	out["credit_hours"] = ch
	return out


# ========================================================================================= wipes
func _on_squad_wiped() -> void:
	if not _is_host() or world == null:
		return
	if match_time < _wipe_grace_until:
		_log("squad_wiped ignored (grace)")
		return
	match state:
		&"sector":
			_wipe_grace_until = match_time + WIPE_RESPAWN_DELAY_SEC + WIPE_GRACE_SEC
			if phase == &"active":
				if economy != null and economy.has_method(&"apply_wipe_penalty"):
					economy.call(&"apply_wipe_penalty", WIPE_PENALTY_FRAC)
				var sec: Node = _current_sector()
				if sec != null and sec.has_method(&"reset_for_wipe"):
					sec.call(&"reset_for_wipe")
				else:
					var ao: Node = get_active_objective()
					if ao != null and ao.has_method(&"reset_progress"):
						ao.call(&"reset_progress")
				if wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"despawn_all"):
					wave_director.call(&"despawn_all", &"wipe")
			announce_event(&"squad_wipe")
			_log("squad wiped in sector %s" % get_current_sector_id())
			_schedule_respawn(&"sector")
			_snapshot_dirty = true
		&"boss":
			if phase != &"active":
				_wipe_grace_until = match_time + WIPE_RESPAWN_DELAY_SEC + WIPE_GRACE_SEC
				_schedule_respawn(&"sector")
				return
			_wipe_grace_until = match_time + WIPE_RESPAWN_DELAY_SEC + WIPE_GRACE_SEC
			if boss_encounter != null and is_instance_valid(boss_encounter) and boss_encounter.has_method(&"on_squad_wiped"):
				boss_encounter.call(&"on_squad_wiped")
				return
			_boss_wipes += 1
			if _boss_wipes >= 2:  # one retake in every mode (Dead Week included)
				_fail("boss_wipe")
				return
			announce_event(&"retake")
			_heal_fallback_boss(0.5 * _boss_damage_total)
			_schedule_respawn(&"boss")
		&"extract":
			_wipe_grace_until = match_time + WIPE_RESPAWN_DELAY_SEC + WIPE_GRACE_SEC
			_schedule_respawn(&"extract")


func _heal_fallback_boss(amount: float) -> void:
	if amount <= 0.0 or _boss_node == null or not is_instance_valid(_boss_node):
		return
	if _boss_node.has_method(&"heal"):
		_boss_node.call(&"heal", amount)
		return
	var hp: Variant = _boss_node.get(&"hp")
	var mx: Variant = _boss_node.get(&"max_hp")
	if (hp is float or hp is int) and (mx is float or mx is int):
		_boss_node.set(&"hp", minf(float(mx), float(hp) + amount))


func _schedule_respawn(kind: StringName) -> void:
	_pending_respawn = {"at": match_time + WIPE_RESPAWN_DELAY_SEC, "kind": kind}


func _tick_pending_respawn() -> void:
	if _pending_respawn.is_empty():
		return
	if match_time < float(_pending_respawn.get("at", 0.0)):
		return
	var kind: StringName = _pending_respawn.get("kind", &"sector")
	_pending_respawn = {}
	_respawn_all(_respawn_transform(kind))


func _respawn_transform(kind: StringName) -> Transform3D:
	if kind == &"boss":
		var dir := Vector3(0.0, 0.0, 1.0)
		var pos: Vector3 = MatchUtil.snap_to_ground(world, _boss_arena + dir * BOSS_ARENA_EDGE_M)
		return Transform3D(Basis(), pos).looking_at(Vector3(_boss_arena.x, pos.y, _boss_arena.z), Vector3.UP)
	if kind == &"extract":
		return Transform3D(Basis(), get_hub_position())
	var sid: StringName = get_current_sector_id()
	if sid == &"":
		sid = _breather_sector
	var def: Dictionary = get_sector_def(sid) if sid != &"" else {}
	var hint: Vector3 = def.get("center", HUB) if def.get("center") is Vector3 else HUB
	var rss: Node = get_rest_stop_system()
	if rss != null and rss.has_method(&"get_respawn_transform"):
		var v: Variant = rss.call(&"get_respawn_transform", hint)
		if v is Transform3D and (v as Transform3D).origin != Vector3.ZERO:
			return v
	var dp: Variant = def.get("drop_point", null)
	if dp is Vector3:
		return Transform3D(Basis(), MatchUtil.snap_to_ground(world, dp))
	return Transform3D(Basis(), get_hub_position())


func _tick_fall_guard() -> void:
	if state == &"lobby" or state == &"results":
		return
	var xf: Transform3D = _guard_xf if _guard_set else Transform3D(Basis(), get_hub_position())
	for p: Node in get_player_nodes():
		if not (p is Node3D):
			continue
		var y: float = (p as Node3D).global_position.y
		if y >= FALL_GUARD_Y:
			continue
		var off := Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0))
		var t := Transform3D(xf.basis, xf.origin + off + Vector3(0.0, 1.0, 0.0))
		if p.has_method(&"respawn_at"):
			p.call(&"respawn_at", t)
		else:
			(p as Node3D).global_transform = t
		if p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO
		var msg: String = "fall guard: peer %d at y=%.0f -> %s" % [MatchUtil.peer_of(p), y, str(t.origin)]
		_log(msg)
		if match_debug:
			print("[Match] " + msg)


func _respawn_all(xf: Transform3D, spread: float = RESPAWN_SPREAD_M, why: String = "respawned") -> void:
	var players: Array = get_player_nodes()
	var n: int = players.size()
	var side: Vector3 = xf.basis.x
	side.y = 0.0
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	for i: int in n:
		var p: Node = players[i]
		var off: Vector3 = side * spread * (float(i) - float(n - 1) * 0.5)
		var pos: Vector3 = MatchUtil.snap_to_ground(world, xf.origin + off)
		var t := Transform3D(xf.basis, pos)
		if p.has_method(&"respawn_at"):
			p.call(&"respawn_at", t)
		elif p is Node3D:
			(p as Node3D).global_transform = t
		if p.has_method(&"reset_sector_downs"):
			p.call(&"reset_sector_downs")
	_log("%s %d players at %s" % [why, n, str(xf.origin)])


# ======================================================================================= economy
func get_bb(peer: int) -> int:
	if _is_host() and economy != null and economy.has_method(&"get_bb"):
		return int(economy.call(&"get_bb", peer))
	return int(_ledger.get(peer, 0))


func add_bb(peer: int, amount: int, reason: StringName = &"") -> int:
	if not _is_host() or economy == null:
		return get_bb(peer)
	if reason == &"squirrel" and economy.has_method(&"on_squirrel_core"):
		# Economy pays PAYOUTS.squirrel_core per core and counts the stat itself.
		economy.call(&"on_squirrel_core", peer, maxi(1, roundi(float(amount) / 25.0)))
		return get_bb(peer)
	return int(economy.call(&"add_bb", peer, amount, reason))


func try_spend_bb(peer: int, amount: int, reason: StringName = &"") -> bool:
	if not _is_host() or economy == null:
		return false
	return bool(economy.call(&"try_spend", peer, amount, reason))


## Host: performs the transfer. Client: sends request_transfer_bb to the host and returns false.
func transfer_bb(from_peer: int, to_peer: int, amount: int) -> bool:
	if not _is_host():
		if _has_remote_peers():
			request_transfer_bb.rpc_id(1, to_peer, amount)
		return false
	if economy == null:
		return false
	return bool(economy.call(&"transfer", from_peer, to_peer, amount))


@rpc("any_peer", "call_local", "reliable")
func request_transfer_bb(to_peer: int, amount: int) -> void:
	if not _is_host():
		return
	var from: int = multiplayer.get_remote_sender_id()
	if from == 0:
		from = multiplayer.get_unique_id()
	transfer_bb(from, to_peer, amount)


func team_payout(key: StringName) -> void:
	if not _is_host() or economy == null:
		return
	var amt: Variant = economy.call(&"team_payout", key)
	_log("payout %s %s" % [key, str(amt)])


func _on_balance_changed(peer: int, balance: int, delta: int, reason: StringName) -> void:
	_ledger[peer] = balance
	_ensure_stats(peer)
	if economy is FallbackEconomy:
		if delta > 0 and not (reason in [&"start", &"late_join", &"transfer_in"]):
			_stats[peer]["bb_earned"] = int(_stats[peer].get("bb_earned", 0)) + delta
		elif delta < 0 and reason != &"wipe_penalty" and reason != &"transfer_out":
			_stats[peer]["bb_spent"] = int(_stats[peer].get("bb_spent", 0)) - delta
	_mirror_player(peer, balance)


func _mirror_player(peer: int, balance: int) -> void:
	var p: Node = _player_node(peer)
	if p == null:
		return
	var cur: Variant = p.get(&"boiler_bucks")
	var current: int = int(cur) if (cur is int or cur is float) else 0
	var d: int = balance - current
	if d == 0:
		return
	if p.has_method(&"add_boiler_bucks"):
		p.call(&"add_boiler_bucks", d)
	else:
		p.set(&"boiler_bucks", balance)
		MatchUtil.emit_bus(&"currency_changed", [peer, balance])


func _ledger_now() -> Dictionary:
	if _is_host() and economy != null and economy.has_method(&"get_ledger"):
		var v: Variant = economy.call(&"get_ledger")
		if v is Dictionary:
			return v
	return _ledger.duplicate()


# ====================================================================================== rest stops
func get_rest_stop_system() -> Node:
	if world != null and is_instance_valid(world):
		var n: Node = world.get_node_or_null("Systems/RestStops")
		if n != null:
			return n
	if wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"get_rest_system"):
		var v: Variant = wave_director.call(&"get_rest_system")
		if v is Node and is_instance_valid(v):
			return v
	if is_inside_tree():
		var g: Node = get_tree().get_first_node_in_group(&"rest_stop_system")
		if g != null:
			return g
	return null


func _connect_rest_stops() -> void:
	var rss: Node = get_rest_stop_system()
	if rss == _rss:
		return
	_rss = rss
	_rss_raid_connected = false
	if rss == null:
		return
	if rss.has_signal(&"stop_state_changed") and not rss.is_connected(&"stop_state_changed", _on_stop_state_changed):
		rss.connect(&"stop_state_changed", _on_stop_state_changed)
	if rss.has_signal(&"raid_ended"):
		if not rss.is_connected(&"raid_ended", _on_raid_ended):
			rss.connect(&"raid_ended", _on_raid_ended)
		_rss_raid_connected = true


func _on_stop_state_changed(stop_id: Variant, st: Variant) -> void:
	if not _is_host() or world == null:
		return
	var sid := StringName(str(stop_id))
	var ns := StringName(str(st))
	var prev: StringName = _stop_states.get(sid, &"")
	if prev == ns:
		return
	_stop_states[sid] = ns
	if not (state in ACTIVE_STATES):
		return
	if prev == &"capturing" and ns == &"open" and not _stops_paid.has(sid):
		_stops_paid[sid] = true
		team_payout(&"rest_stop")
		announce_event(&"rest_stop_captured", {"stop": String(sid)})
	elif prev == &"raided" and ns == &"open" and not _rss_raid_connected:
		_pay_raid(sid)


func _on_raid_ended(stop_id: Variant, defended: Variant = true) -> void:
	if not _is_host() or world == null or not bool(defended):
		return
	if state in ACTIVE_STATES:
		_pay_raid(StringName(str(stop_id)))


func _pay_raid(sid: StringName) -> void:
	var last: float = float(_raid_paid_at.get(sid, -1000.0))
	if match_time - last < 5.0:
		return
	_raid_paid_at[sid] = match_time
	team_payout(&"raid")
	announce_event(&"raid_defended")


## Rest Stops' HungerDirector asks before starting a raid.
func raids_allowed() -> bool:
	if not (state == &"sector" and phase == &"active" and step_index >= 1):
		return false
	var ao: Node = get_active_objective()
	if ao != null:
		var k: StringName = _objective_kind(ao)
		if k == &"escort_train" or k == &"hold_zone":
			return false
	return true


# ===================================================================================== bus events
func _connect_bus() -> void:
	MatchUtil.connect_bus(&"player_spawned", _on_player_spawned)
	MatchUtil.connect_bus(&"player_downed", _on_player_downed)
	MatchUtil.connect_bus(&"player_revived", _on_player_revived)
	MatchUtil.connect_bus(&"player_died", _on_player_died)
	MatchUtil.connect_bus(&"squad_wiped", _on_squad_wiped)
	MatchUtil.connect_bus(&"enemy_killed", _on_enemy_killed)
	MatchUtil.connect_bus(&"damage_dealt", _on_damage_dealt)
	MatchUtil.connect_bus(&"boss_defeated", _on_bus_boss_defeated)
	MatchUtil.connect_bus(&"boss_spawned", _on_bus_boss_spawned)
	MatchUtil.connect_bus(&"rest_stop_state_changed", _on_stop_state_changed)


func _ensure_stats(peer: int) -> Dictionary:
	if not _stats.has(peer):
		_stats[peer] = {"kills": 0, "weakpoint_kills": 0, "downs": 0, "deaths": 0, "revives": 0,
			"damage_dealt": 0.0, "boss_damage": 0.0, "objectives": 0, "bb_earned": 0, "bb_spent": 0}
	return _stats[peer]


func _on_player_spawned(peer_id: int, _node: Node) -> void:
	if not _is_host() or world == null:
		return
	_ensure_stats(peer_id)
	if state == &"lobby":
		_try_start_intro()
		return
	if state in ACTIVE_STATES and economy != null and economy.has_method(&"late_join_grant"):
		var known: bool = _late_granted.has(peer_id) or _start_peers.has(peer_id)
		if not known:
			_late_granted[peer_id] = true
			economy.call(&"late_join_grant", peer_id)
			_log("late join grant for %d" % peer_id)
	_mirror_player(peer_id, get_bb(peer_id))


func _on_player_downed(peer_id: int) -> void:
	if not _is_host() or world == null or not (state in ACTIVE_STATES):
		return
	_ensure_stats(peer_id)["downs"] = int(_stats[peer_id]["downs"]) + 1
	if state == &"sector" and phase == &"active":
		_downs_this_sector += 1
	if _ann_clock - _fallen_last >= FALLEN_COOLDOWN_SEC:
		_fallen_last = _ann_clock
		announce_event(&"student_fallen")


func _on_player_revived(_peer_id: int, by_peer: int) -> void:
	if not _is_host() or world == null or by_peer <= 0:
		return
	_ensure_stats(by_peer)["revives"] = int(_stats[by_peer]["revives"]) + 1


func _on_player_died(peer_id: int) -> void:
	if not _is_host() or world == null or not (state in ACTIVE_STATES):
		return
	_ensure_stats(peer_id)["deaths"] = int(_stats[peer_id]["deaths"]) + 1


func _on_enemy_killed(enemy_type: StringName, killer_peer: int, pos: Vector3, bounty: int, weakpoint: bool) -> void:
	if not _is_host() or world == null or not (state in ACTIVE_STATES):
		return
	if killer_peer > 0:
		var s: Dictionary = _ensure_stats(killer_peer)
		s["kills"] = int(s["kills"]) + 1
		if weakpoint:
			s["weakpoint_kills"] = int(s["weakpoint_kills"]) + 1
	if economy != null and economy.has_method(&"on_enemy_killed"):
		economy.call(&"on_enemy_killed", enemy_type, killer_peer, pos, bounty, weakpoint)


func _on_damage_dealt(peer_id: int, target: Node, amount: float, crit: bool, pos: Vector3) -> void:
	if not _is_host() or world == null or not (state in ACTIVE_STATES):
		return
	if peer_id > 0:
		var s: Dictionary = _ensure_stats(peer_id)
		s["damage_dealt"] = float(s["damage_dealt"]) + amount
		var is_boss: bool = false
		if target != null and is_instance_valid(target):
			is_boss = target == _boss_node or target.is_in_group(&"boss")
		if is_boss:
			s["boss_damage"] = float(s["boss_damage"]) + amount
			_boss_damage_total += amount
	if economy != null and economy.has_method(&"on_damage_dealt"):
		economy.call(&"on_damage_dealt", peer_id, target, amount, crit, pos)


func _on_peer_connected(id: int) -> void:
	if _is_host() and world != null and _has_remote_peers():
		_rpc_snapshot.rpc_id(id, build_snapshot())


# ===================================================================================== announcer
## Host: plays a line on every peer (EventBus.announcer_line). Text resolves via AnnouncerLines when empty.
## Lines go through a priority queue (min ANN_MIN_GAP_SEC between lines, same id dropped within
## ANN_DUP_WINDOW_SEC); the first line plays immediately when the channel is free.
func announce(line_id: StringName, text: String = "", tags: Dictionary = {}) -> void:
	if not _is_host():
		return
	if text == "":
		text = _line_text(line_id, tags)
	_enqueue_line(line_id, text, 1, &"")


func _play_line(line_id: StringName, text: String) -> void:
	_log("announce %s: %s" % [line_id, text])
	if not _cinematic_playing():
		MatchUtil.emit_bus(&"announcer_line", [line_id, text])
	if _has_remote_peers():
		_rpc_announce.rpc(line_id, text)


func _event_prio(event: StringName) -> int:
	var e: String = String(event)
	if e in ["defeat", "victory", "squad_wipe", "retake", "boss_engaged", "final_boss", "boss_defeated"]:
		return 3
	if e.begins_with("sector") or e in ["extraction", "travel", "breather_start", "breather_end", "match_start"]:
		return 2
	if e == "flavor":
		return 0
	return 1


func _enqueue_line(line_id: StringName, text: String, prio: int, event: StringName) -> void:
	if line_id == &"" and text == "":
		return
	if state == &"intro" and event != &"match_start":
		_log("announce dropped (intro hold) %s" % line_id)
		return
	if _ann_clock - float(_ann_last_by_id.get(line_id, -1000.0)) < ANN_DUP_WINDOW_SEC:
		_log("announce dropped (repeat within %.0f s) %s" % [ANN_DUP_WINDOW_SEC, line_id])
		return
	for q: Dictionary in _ann_queue:
		if q["id"] == line_id:
			return
	_ann_seq += 1
	_ann_queue.append({"id": line_id, "text": text, "prio": prio, "seq": _ann_seq, "at": _ann_clock, "event": event})
	while _ann_queue.size() > ANN_QUEUE_MAX:
		var worst: int = 0
		for i: int in _ann_queue.size():
			var a: Dictionary = _ann_queue[i]
			var b: Dictionary = _ann_queue[worst]
			if int(a["prio"]) < int(b["prio"]) or (int(a["prio"]) == int(b["prio"]) and int(a["seq"]) > int(b["seq"])):
				worst = i
		_ann_queue.remove_at(worst)
	_flush_announcer()


## Drops queued lines for an event (e.g. objective_complete once the sector is liberated).
func _purge_announcements(event: StringName) -> void:
	var keep: Array = []
	for q: Dictionary in _ann_queue:
		var id_s: String = String(q["id"])
		if q["event"] == event or (event == &"objective_complete" and (id_s.contains("obj_complete") or id_s.contains("objective_complete"))):
			continue
		keep.append(q)
	_ann_queue = keep


## Picks a line for an event (AnnouncerLines.pick_for_event, else built-in). Returns false if none.
func announce_event(event: StringName, tags: Dictionary = {}) -> bool:
	if not _is_host():
		return false
	var al: Script = _script(P_ANNOUNCER)
	if al != null and _script_has(al, &"pick_for_event"):
		var v: Variant = al.call(&"pick_for_event", event, _rng, tags)
		if v is Array and (v as Array).size() >= 2:
			_enqueue_line(StringName(str(v[0])), str(v[1]), _event_prio(event), event)
			return true
	var ids: Array = BUILTIN_EVENTS.get(event, [])
	if ids.is_empty():
		return false
	var id: StringName = ids[_rng.randi_range(0, ids.size() - 1)]
	_enqueue_line(id, _line_text(id, tags), _event_prio(event), event)
	return true


func _announce_flavor() -> void:
	var al: Script = _script(P_ANNOUNCER)
	if al != null and _script_has(al, &"pick_flavor"):
		var v: Variant = al.call(&"pick_flavor", _rng, _flavor_recent, {})
		if v is Array and (v as Array).size() >= 2:
			_enqueue_line(StringName(str(v[0])), str(v[1]), 0, &"flavor")
			return
	var id: StringName = BUILTIN_FLAVOR[_rng.randi_range(0, BUILTIN_FLAVOR.size() - 1)]
	_enqueue_line(id, _line_text(id, {}), 0, &"flavor")


func _line_text(line_id: StringName, tags: Dictionary) -> String:
	var al: Script = _script(P_ANNOUNCER)
	if al != null and _script_has(al, &"get_line"):
		var t: Variant = al.call(&"get_line", line_id, tags)
		if t is String and t != "":
			return t
	return str(BUILTIN_LINES.get(line_id, ""))


@rpc("authority", "call_remote", "reliable")
func _rpc_announce(line_id: StringName, text: String) -> void:
	if _is_host():
		return
	if state == &"intro" or _cinematic_playing():
		return
	MatchUtil.emit_bus(&"announcer_line", [line_id, text])


## Local check: a cinematic is on screen (any node in group "cinematic_playing").
func _cinematic_playing() -> bool:
	if not is_inside_tree():
		return false
	return get_tree().get_first_node_in_group(&"cinematic_playing") != null


func _emit_all(sig: StringName, args: Array) -> void:
	MatchUtil.emit_bus(sig, args)
	_emit_remote(sig, args)


func _emit_remote(sig: StringName, args: Array) -> void:
	if _is_host() and _has_remote_peers():
		_rpc_bus.rpc(sig, args)


@rpc("authority", "call_remote", "reliable")
func _rpc_bus(sig: StringName, args: Array) -> void:
	if _is_host():
		return
	MatchUtil.emit_bus(sig, args)


# ===================================================================================== holds
@rpc("any_peer", "call_local", "reliable")
func request_hold(objective_id: StringName, sub_id: int, holding: bool) -> void:
	if not _is_host() or world == null:
		return
	var peer: int = multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = multiplayer.get_unique_id()
	var obj: Node = _find_objective(objective_id)
	if obj == null or not obj.has_method(&"on_interact_hold"):
		return
	if holding:
		var pl: Node = _player_node(peer)
		if pl == null or not MatchUtil.is_alive(pl):
			return
		var ppos: Vector3 = MatchUtil.pos_of(pl)
		var ok: bool = false
		var pts: Variant = obj.call(&"get_interact_points") if obj.has_method(&"get_interact_points") else []
		if pts is Array:
			for e: Variant in pts:
				if not (e is Dictionary):
					continue
				var ed: Dictionary = e
				if int(ed.get("sub_id", 0)) != sub_id:
					continue
				var ip: Variant = ed.get("pos", null)
				if ip is Vector3 and ppos.distance_to(ip) <= float(ed.get("radius", 3.0)) + HOLD_SLACK_M:
					ok = true
					break
		if not ok:
			return
	obj.call(&"on_interact_hold", peer, sub_id, holding)


func _find_objective(objective_id: StringName) -> Node:
	var sec: Node = _current_sector()
	for o: Node in _sector_objectives(sec):
		var oid: Variant = o.get(&"objective_id")
		if (oid != null and StringName(str(oid)) == objective_id) or StringName(o.name) == objective_id:
			return o
	return null


# ======================================================================================= net sync
func _is_host() -> bool:
	if debug_force_role == 1:
		return true
	if debug_force_role == 2:
		return false
	return MatchUtil.is_server_now()


func _has_remote_peers() -> bool:
	if debug_force_role != 0:
		return false
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	if mp.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return not mp.get_peers().is_empty()


func build_snapshot() -> Dictionary:
	var sec_net: Dictionary = {}
	for id: Variant in sectors.keys():
		var n: Node = _sector_node(StringName(str(id)))
		if n != null and n.has_method(&"get_net_state"):
			if n.get_method_argument_count(&"get_net_state") >= 1:
				sec_net[String(id)] = n.call(&"get_net_state", true)  # full state for snapshots
			else:
				sec_net[String(id)] = n.call(&"get_net_state")
	var ss: Dictionary = {}
	for id: Variant in sector_states.keys():
		ss[String(id)] = String(sector_states[id])
	return {
		"v": 1, "ep": _epoch, "st": state, "ph": phase, "mode": mode, "seed": match_seed, "route": route, "si": step_index,
		"ss": ss, "sec": sec_net, "mt": match_time, "bl": _breather_left, "led": _ledger_now(),
		"boss": _boss_net(), "ext": _ext_net(), "res": results, "thr": get_threat_level(), "votes": _skip_votes.size(),
	}


func _tick_payload() -> Dictionary:
	var sid: StringName = get_current_sector_id()
	var cur: Dictionary = {}
	var n: Node = _sector_node(sid)
	if n != null and n.has_method(&"get_net_state"):
		cur[String(sid)] = n.call(&"get_net_state")
	return {"ep": _epoch, "st": state, "ph": phase, "si": step_index, "mt": match_time, "bl": _breather_left,
		"thr": get_threat_level(), "led": _ledger_now(), "sec": cur, "boss": _boss_net(), "ext": _ext_net(),
		"votes": _skip_votes.size()}


func _boss_net() -> Dictionary:
	if state != &"boss":
		return {}
	var d: Dictionary = {"id": _boss_id, "name": _boss_display_name(_boss_id), "arena": _boss_arena, "final": _boss_final,
		"text": "", "progress": 0.0, "rad": _boss_arena_radius}
	if boss_encounter != null and is_instance_valid(boss_encounter):
		if boss_encounter.has_method(&"get_display_text"):
			d["text"] = str(boss_encounter.call(&"get_display_text"))
		if boss_encounter.has_method(&"get_progress"):
			d["progress"] = float(boss_encounter.call(&"get_progress"))
		if boss_encounter.has_method(&"get_net_state"):
			d["enc"] = boss_encounter.call(&"get_net_state")
	if str(d["text"]) == "":
		d["text"] = ("Final Exam: defeat the %s" if _boss_final else "Defeat the %s") % d["name"]
	return d


func _ext_net() -> Dictionary:
	if state != &"extract":
		return {}
	var d: Dictionary = {"pos": get_extraction_pos(), "text": "Board the Boilermaker Special at the Bell Tower", "progress": 0.0}
	if extraction_controller != null and is_instance_valid(extraction_controller):
		if extraction_controller.has_method(&"get_display_text"):
			d["text"] = str(extraction_controller.call(&"get_display_text"))
		if extraction_controller.has_method(&"get_net_state"):
			d["enc"] = extraction_controller.call(&"get_net_state")
	else:
		d["progress"] = clampf(_extract_t / EXTRACT_FALLBACK_SEC, 0.0, 1.0)
		d["text"] = "Board the Boilermaker Special at the Bell Tower (%ds)" % int(ceilf(maxf(0.0, EXTRACT_FALLBACK_SEC - _extract_t)))
	return d


func _send_snapshot() -> void:
	if _is_host() and _has_remote_peers():
		_rpc_snapshot.rpc(build_snapshot())


func _send_tick() -> void:
	if _is_host() and _has_remote_peers():
		_rpc_tick.rpc(_tick_payload())


func _request_snapshot() -> void:
	if not _is_host() and _has_remote_peers():
		_rpc_request_snapshot.rpc_id(1)


@rpc("authority", "call_remote", "reliable")
func _rpc_snapshot(snap: Dictionary) -> void:
	if _is_host():
		return
	apply_snapshot(snap)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_tick(t: Dictionary) -> void:
	if _is_host():
		return
	apply_tick(t)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_snapshot() -> void:
	if not _is_host() or world == null:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender > 0:
		_rpc_snapshot.rpc_id(sender, build_snapshot())


## Client: applies a full host snapshot (public so tests can feed it directly).
func apply_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	var ep: int = int(snap.get("ep", 0))
	if ep != 0 and ep < _epoch_seen:
		return  # stale snapshot from an earlier match
	if world == null or match_root == null or not is_instance_valid(match_root):
		_pending_snapshot = snap
		return
	if ep > _epoch_seen:
		_epoch_seen = ep
	var prev_state: StringName = state
	var prev_phase: StringName = phase
	mode = StringName(str(snap.get("mode", mode)))
	match_seed = int(snap.get("seed", match_seed))
	var r: Variant = snap.get("route", {})
	if r is Dictionary and not (r as Dictionary).is_empty() and str(r) != str(route):
		route = (r as Dictionary).duplicate(true)
		_build_sector_nodes()
	step_index = int(snap.get("si", step_index))
	phase = StringName(str(snap.get("ph", phase)))
	var ss: Variant = snap.get("ss", {})
	if ss is Dictionary:
		for id: Variant in (ss as Dictionary).keys():
			_apply_sector_state_local(StringName(str(id)), StringName(str(ss[id])))
	_apply_sector_nets(snap.get("sec", {}))
	match_time = float(snap.get("mt", match_time))
	_breather_left = float(snap.get("bl", _breather_left))
	_client_threat = float(snap.get("thr", _client_threat))
	_client_votes = int(snap.get("votes", 0))
	_client_boss = snap.get("boss", {}) if snap.get("boss") is Dictionary else {}
	_client_ext = snap.get("ext", {}) if snap.get("ext") is Dictionary else {}
	_apply_ledger(snap.get("led", {}))
	var res: Variant = snap.get("res", {})
	if res is Dictionary and not (res as Dictionary).is_empty() and results.is_empty():
		results = res
		results_ready.emit(results)
	var ns := StringName(str(snap.get("st", state)))
	if ns != prev_state:
		state = ns
		state_changed.emit(state)
		MatchUtil.emit_bus(&"match_state_changed", [state])
	if phase != prev_phase:
		phase_changed.emit(phase)
	_update_objective_readout()


## Client: applies the light 5 Hz tick.
func apply_tick(t: Dictionary) -> void:
	if world == null or t.is_empty():
		return
	var ep: int = int(t.get("ep", 0))
	if ep != 0 and ep != _epoch_seen:
		return  # tick from another match epoch (or before its snapshot arrived)
	if StringName(str(t.get("st", state))) != state or int(t.get("si", step_index)) != step_index \
			or StringName(str(t.get("ph", phase))) != phase:
		return  # structural change (state/step/phase) pending; the reliable snapshot will catch up
	match_time = float(t.get("mt", match_time))
	_breather_left = float(t.get("bl", _breather_left))
	_client_threat = float(t.get("thr", _client_threat))
	_client_votes = int(t.get("votes", 0))
	_apply_sector_nets(t.get("sec", {}))
	if t.get("boss") is Dictionary:
		_client_boss = t["boss"]
	if t.get("ext") is Dictionary:
		_client_ext = t["ext"]
	_apply_ledger(t.get("led", {}))
	_update_objective_readout()


func _apply_sector_state_local(sid: StringName, st: StringName) -> void:
	var prev: StringName = sector_states.get(sid, &"")
	if prev == st:
		return
	sector_states[sid] = st
	var n: Node = _sector_node(sid)
	if n != null and n.has_method(&"set_sector_state"):
		n.call(&"set_sector_state", st)
	MatchUtil.emit_bus(&"sector_state_changed", [sid, st, get_sector_progress(sid)])


func _apply_sector_nets(sec: Variant) -> void:
	if not (sec is Dictionary):
		return
	for id: Variant in (sec as Dictionary).keys():
		var n: Node = _sector_node(StringName(str(id)))
		var d: Variant = sec[id]
		if n != null and d is Dictionary and n.has_method(&"apply_net_state"):
			n.call(&"apply_net_state", d)


func _apply_ledger(led: Variant) -> void:
	if not (led is Dictionary):
		return
	for k: Variant in (led as Dictionary).keys():
		var peer: int = int(k)
		var v: int = int(led[k])
		if int(_ledger.get(peer, -1)) == v:
			continue
		_ledger[peer] = v
		var p: Node = _player_node(peer)
		var pb: Variant = p.get(&"boiler_bucks") if p != null else null
		if p != null and (pb is int or pb is float) and int(pb) == v:
			continue  # the player node already emitted currency_changed
		MatchUtil.emit_bus(&"currency_changed", [peer, v])


func _client_step(delta: float) -> void:
	if phase == &"breather":
		_breather_left = maxf(0.0, _breather_left - delta)
	_readout_acc += delta
	if _readout_acc >= TICK_SEC:
		_readout_acc = 0.0
		_update_objective_readout()


func _update_objective_readout() -> void:
	if state == &"intro" or state == &"lobby":
		return
	var t: String = get_objective_text()
	var p: float = get_objective_progress()
	if t != _last_obj_text or absf(p - _last_obj_prog) > 0.005:
		_last_obj_text = t
		_last_obj_prog = p
		MatchUtil.emit_bus(&"objective_changed", [t, p])


# ======================================================================================== queries
func get_current_step() -> Dictionary:
	var steps: Array = route.get("steps", [])
	if step_index >= 0 and step_index < steps.size() and steps[step_index] is Dictionary:
		return steps[step_index]
	return {}


func get_current_sector_id() -> StringName:
	var st: Dictionary = get_current_step()
	if StringName(str(st.get("kind", ""))) == &"sector":
		return StringName(str(st.get("id", "")))
	return &""


func get_active_objective() -> Node:
	if state != &"sector" or phase != &"active":
		return null
	var sec: Node = _current_sector()
	if sec == null:
		return null
	if sec.has_method(&"get_active_objective"):
		var v: Variant = sec.call(&"get_active_objective")
		if v is Node and is_instance_valid(v):
			return v
	for o: Node in _sector_objectives(sec):
		if o.has_method(&"is_active") and bool(o.call(&"is_active")):
			return o
	return null


## WaveDirector reads this: the active objective's wave pressure multiplier, else 1.0.
func get_wave_pressure() -> float:
	var ao: Node = get_active_objective()
	if ao != null and ao.has_method(&"get_wave_pressure"):
		var v: Variant = ao.call(&"get_wave_pressure")
		if v is float or v is int:
			return maxf(0.0, float(v))
	return 1.0


## Where waves should converge: the active objective's spawn focus, else the current sector centre, else the hub.
func get_spawn_focus() -> Vector3:
	var ao: Node = get_active_objective()
	if ao != null:
		var fp: Variant = ao.call(&"get_spawn_focus") if ao.has_method(&"get_spawn_focus") else MatchUtil.pos_of(ao)
		if fp is Vector3:
			return fp
	var sid: StringName = get_current_sector_id()
	if sid != &"":
		var c: Variant = get_sector_def(sid).get("center", HUB)
		if c is Vector3:
			return c
	return HUB


func get_objectives() -> Array:
	var out: Array = []
	var sec: Node = _current_sector()
	if sec == null or state != &"sector":
		return out
	for o: Node in _sector_objectives(sec):
		var done: bool = o.has_method(&"is_complete") and bool(o.call(&"is_complete"))
		var pr: Variant = o.get(&"progress")
		out.append({
			"id": StringName(str(o.get(&"objective_id"))) if o.get(&"objective_id") != null else StringName(o.name),
			"kind": StringName(str(o.get(&"objective_type"))) if o.get(&"objective_type") != null else &"",
			"text": _first_line(str(o.call(&"get_display_text"))) if o.has_method(&"get_display_text") else str(o.name),
			"progress": 1.0 if done else (float(pr) if (pr is float or pr is int) else 0.0),
			"done": done,
			"active": o.has_method(&"is_active") and bool(o.call(&"is_active")),
			"pos": MatchUtil.pos_of(o),
		})
	return out


## HUD title: first line of the current objective text (objectives may return "title\ntip").
func get_objective_text() -> String:
	return _first_line(_objective_text_raw())


## HUD detail: second line (the tip) of the current objective text, or "".
func get_objective_detail() -> String:
	var parts: PackedStringArray = _objective_text_raw().split("\n", false)
	return parts[1].strip_edges() if parts.size() > 1 else ""


static func _first_line(t: String) -> String:
	var i: int = t.find("\n")
	return (t.substr(0, i) if i >= 0 else t).strip_edges()


func _objective_text_raw() -> String:
	match state:
		&"lobby":
			return ""
		&"intro":
			return "Orientation"
		&"sector":
			if phase == &"breather":
				return "Breather: next class in %ds (vote to skip)" % int(ceilf(maxf(0.0, _breather_left)))
			var ao: Node = get_active_objective()
			if ao != null and ao.has_method(&"get_display_text"):
				var objs: Array = _sector_objectives(_current_sector())
				var idx: int = objs.find(ao)
				var base: String = str(ao.call(&"get_display_text"))
				if idx < 0:
					return base
				var nl_i: int = base.find("\n")
				if nl_i < 0:
					return "%s  (%d/%d)" % [base, idx + 1, objs.size()]
				return "%s  (%d/%d)%s" % [base.substr(0, nl_i).strip_edges(), idx + 1, objs.size(), base.substr(nl_i)]
			return "Liberate %s" % MatchRoute.sector_name(get_current_sector_id())
		&"boss":
			if phase == &"breather":
				return "Breather: next class in %ds (vote to skip)" % int(ceilf(maxf(0.0, _breather_left)))
			var bd: Dictionary = _boss_net() if _is_host() else _client_boss
			return str(bd.get("text", "Defeat the boss"))
		&"extract":
			var ed: Dictionary = _ext_net() if _is_host() else _client_ext
			return str(ed.get("text", "Board the Boilermaker Special"))
		&"results":
			return "Transcript"
		&"failed":
			return "Dropped the class"
	return ""


func get_objective_progress() -> float:
	match state:
		&"sector":
			if phase == &"breather":
				return clampf(1.0 - _breather_left / BREATHER_SEC, 0.0, 1.0)
			var ao: Node = get_active_objective()
			if ao != null:
				var pr: Variant = ao.get(&"progress")
				return clampf(float(pr), 0.0, 1.0) if (pr is float or pr is int) else 0.0
		&"boss":
			var bd: Dictionary = _boss_net() if _is_host() else _client_boss
			return clampf(float(bd.get("progress", 0.0)), 0.0, 1.0)
		&"extract":
			var ed: Dictionary = _ext_net() if _is_host() else _client_ext
			return clampf(float(ed.get("progress", 0.0)), 0.0, 1.0)
	return 0.0


## HUD phase names: &"objectives" (sector active), &"breather", &"" otherwise. `phase` var keeps CONTRACT names.
func get_phase() -> StringName:
	if phase == &"breather":
		return &"breather"
	if phase == &"active" and state == &"sector":
		return &"objectives"
	return &""


func get_breather_time_left() -> float:
	return maxf(0.0, _breather_left) if phase == &"breather" else 0.0


func get_skip_votes() -> int:
	return _skip_votes.size() if _is_host() else _client_votes


func get_sector_state(id: StringName) -> StringName:
	return sector_states.get(StringName(id), &"locked")


func get_sector_progress(id: StringName) -> float:
	var sid := StringName(id)
	if get_sector_state(sid) == &"liberated":
		return 1.0
	var n: Node = _sector_node(sid)
	if n == null:
		return 0.0
	if n.has_method(&"get_progress"):
		var v: Variant = n.call(&"get_progress")
		if v is float or v is int:
			return clampf(float(v), 0.0, 1.0)
	var objs: Array = _sector_objectives(n)
	if objs.is_empty():
		return 0.0
	var done: float = 0.0
	for o: Node in objs:
		if o.has_method(&"is_complete") and bool(o.call(&"is_complete")):
			done += 1.0
		elif o.get(&"progress") is float:
			done += float(o.get(&"progress"))
	return clampf(done / float(objs.size()), 0.0, 1.0)


func get_sector_polygon(id: StringName) -> PackedVector2Array:
	var d: Dictionary = get_sector_def(StringName(id))
	var p: Variant = d.get("polygon", PackedVector2Array())
	return p if p is PackedVector2Array else PackedVector2Array()


func sector_id_at(pos: Vector3) -> StringName:
	var xz := Vector2(pos.x, pos.z)
	for sid: StringName in ALL_SECTOR_IDS:
		if MatchUtil.point_in_polygon(xz, get_sector_polygon(sid)):
			return sid
	return &""


## Life request: [{id, name, center:Vector3, radius, state}] (works on clients from synced state).
func get_sector_defs() -> Array:
	var out: Array = []
	for sid: StringName in ALL_SECTOR_IDS:
		var d: Dictionary = get_sector_def(sid)
		out.append({"id": sid, "name": str(d.get("name", MatchRoute.sector_name(sid))), "center": d.get("center", HUB),
			"radius": float(d.get("radius", FALLBACK_SECTOR_RADIUS)), "state": get_sector_state(sid)})
	return out


func get_hub_position() -> Vector3:
	var hub: Vector3 = HUB
	var s: Script = _script(P_SECTOR_DEFS)
	if s != null:
		var cm: Dictionary = s.get_script_constant_map()
		if cm.get("HUB") is Vector3:
			hub = cm["HUB"]
	return MatchUtil.snap_to_ground(world, hub) if world != null else hub


## Life request (optional): active objective areas where vehicles should not path.
func get_no_vehicle_zones() -> Array:
	var out: Array = []
	var ao: Node = get_active_objective()
	if ao != null:
		var params: Variant = ao.get(&"params")
		var r: float = 20.0
		if params is Dictionary and (params as Dictionary).has("radius"):
			r = maxf(r, float(params["radius"]) + 6.0)
		out.append({"center": MatchUtil.pos_of(ao), "radius": r})
	if state == &"boss":
		out.append({"center": _boss_arena if _is_host() else _client_boss.get("arena", _boss_arena),
			"radius": _boss_arena_radius if _is_host() else float(_client_boss.get("rad", 40.0))})
	return out


func get_boss_arena_info() -> Dictionary:
	if state != &"boss":
		return {}
	if _is_host():
		return {"pos": _boss_arena, "label": _boss_display_name(_boss_id), "boss_id": _boss_id, "radius": _boss_arena_radius}
	if _client_boss.get("arena") is Vector3:
		return {"pos": _client_boss["arena"], "label": str(_client_boss.get("name", "Boss")),
			"boss_id": StringName(str(_client_boss.get("id", ""))), "radius": float(_client_boss.get("rad", 40.0))}
	return {}


func get_extraction_pos() -> Vector3:
	if extraction_controller != null and is_instance_valid(extraction_controller):
		for m: StringName in [&"get_zone_center", &"get_zone_pos", &"get_extraction_pos"]:
			if extraction_controller.has_method(m):
				var v: Variant = extraction_controller.call(m)
				if v is Vector3:
					return v
	if not _is_host() and _client_ext.get("pos") is Vector3:
		return _client_ext["pos"]
	return get_hub_position()


func get_sector_map_data() -> Array:
	var ms: Script = _script(P_MAPDATA)
	if ms != null and _script_has(ms, &"build") and not _mapdata_busy:
		_mapdata_busy = true
		var v: Variant = ms.call(&"build", self)
		_mapdata_busy = false
		if v is Array:
			return v
	var out: Array = []
	var cur: StringName = get_current_sector_id()
	for sid: StringName in ALL_SECTOR_IDS:
		var st: StringName = get_sector_state(sid)
		var col: Color = Color(0.478, 0.165, 0.165, 0.35)
		if st == &"contested":
			col = Color(1.0, 0.7, 0.18, 0.4)
		elif st == &"liberated":
			col = Color(0.8118, 0.7255, 0.5686, 0.45)
		var d: Dictionary = get_sector_def(sid)
		var c: Vector3 = d.get("center", HUB)
		out.append({"id": sid, "name": str(d.get("name", "")), "polygon": get_sector_polygon(sid), "center": Vector2(c.x, c.z),
			"state": st, "progress": get_sector_progress(sid), "color": col, "is_current": sid == cur})
	return out


func get_markers() -> Array:
	var ms: Script = _script(P_MARKERS)
	if ms != null and _script_has(ms, &"build_marker_list") and not _markers_busy:
		_markers_busy = true
		var v: Variant = ms.call(&"build_marker_list", self)
		_markers_busy = false
		if v is Array:
			return v
	var out: Array = []
	var ao: Node = get_active_objective()
	if ao != null:
		out.append({"id": StringName("obj_%s" % str(ao.name)), "kind": &"objective", "pos": MatchUtil.pos_of(ao),
			"label": _first_line(str(ao.call(&"get_display_text"))) if ao.has_method(&"get_display_text") else "Objective", "color": Color(1, 0.8, 0.2)})
	var bi: Dictionary = get_boss_arena_info()
	if not bi.is_empty():
		out.append({"id": &"boss", "kind": &"boss", "pos": bi["pos"], "label": str(bi["label"]), "color": Color(1, 0.2, 0.2)})
	if state == &"extract":
		out.append({"id": &"extract", "kind": &"extract", "pos": get_extraction_pos(), "label": "Boilermaker Special", "color": Color(0.81, 0.73, 0.57)})
	if phase == &"breather":
		out.append({"id": &"hub", "kind": &"hub", "pos": get_hub_position(), "label": "Bell Tower Hub", "color": Color(0.81, 0.73, 0.57)})
	return out


func get_scaling(key: StringName) -> float:
	return Scaling.get_value(key, player_count())


func player_count() -> int:
	var n: int = get_player_nodes().size()
	return maxi(1, n)


func get_threat_level() -> float:
	if _is_host():
		if wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"get_threat_level"):
			return clampf(float(wave_director.call(&"get_threat_level")), 0.0, 1.0)
		return 0.0
	return _client_threat


func get_results() -> Dictionary:
	return results


## Cached per frame/step (keyed on the "player" group size too); returns a copy.
func get_player_nodes() -> Array:
	if not is_inside_tree():
		return []
	var tree: SceneTree = get_tree()
	var key := Vector3i(int(Engine.get_process_frames()), _step_counter, tree.get_node_count_in_group(&"player"))
	if key == _players_cache_key:
		var ok: bool = true
		for p: Variant in _players_cache:
			if not is_instance_valid(p) or (p as Node).is_queued_for_deletion() or not (p as Node).is_inside_tree():
				ok = false
				break
		if ok:
			return _players_cache.duplicate()
	_players_cache = MatchUtil.get_players(tree)
	_players_cache_key = key
	return _players_cache.duplicate()


func get_alive_players() -> Array:
	var out: Array = []
	for p: Node in get_player_nodes():
		if MatchUtil.is_alive(p):
			out.append(p)
	return out


func get_stats(peer: int) -> Dictionary:
	return (_stats.get(peer, {}) as Dictionary).duplicate()


func get_debug_state() -> Dictionary:
	return {"state": state, "phase": phase, "mode": mode, "seed": match_seed, "step_index": step_index,
		"sector": get_current_sector_id(), "breather_left": _breather_left, "match_time": match_time,
		"boss": _boss_id, "boss_wipes": _boss_wipes, "ledger": _ledger_now(), "route": route.get("sectors", [])}


func get_sector_def(id: StringName) -> Dictionary:
	var sid := StringName(id)
	if _def_cache.has(sid):
		return _def_cache[sid]
	var d: Dictionary = {}
	var s: Script = _script(P_SECTOR_DEFS)
	if s != null:
		for m: StringName in [&"get_def", &"get_sector", &"get_sector_def"]:
			if _script_has(s, m, true):
				var v: Variant = s.call(m, sid)
				if v is Dictionary and not (v as Dictionary).is_empty():
					d = (v as Dictionary).duplicate(true)
					break
		if d.is_empty():
			var cm: Dictionary = s.get_script_constant_map()
			for k: String in ["SECTORS", "DEFS", "SECTOR_DEFS"]:
				var table: Variant = cm.get(k)
				if table is Dictionary:
					var e: Variant = (table as Dictionary).get(sid, (table as Dictionary).get(String(sid), null))
					if e is Dictionary:
						d = (e as Dictionary).duplicate(true)
						break
	d = _normalize_def(sid, d)
	_def_cache[sid] = d
	return d


func _normalize_def(sid: StringName, d: Dictionary) -> Dictionary:
	d["id"] = sid
	if not d.has("name"):
		d["name"] = MatchRoute.sector_name(sid)
	var c: Variant = d.get("center", null)
	if c is Vector2:
		d["center"] = Vector3((c as Vector2).x, 0.0, (c as Vector2).y)
	elif not (c is Vector3):
		d["center"] = MatchRoute.SECTOR_CENTERS.get(sid, HUB)
	if not d.has("radius"):
		d["radius"] = FALLBACK_SECTOR_RADIUS
	var p: Variant = d.get("polygon", null)
	var poly := PackedVector2Array()
	if p is PackedVector2Array:
		poly = p
	elif p is Array:
		for q: Variant in p:
			if q is Vector2:
				poly.append(q)
			elif q is Vector3:
				poly.append(Vector2((q as Vector3).x, (q as Vector3).z))
	if poly.size() < 3:
		var cc: Vector3 = d["center"]
		var r: float = float(d["radius"])
		for i: int in 12:
			var a: float = TAU * float(i) / 12.0
			poly.append(Vector2(cc.x + cos(a) * r, cc.z + sin(a) * r))
	d["polygon"] = poly
	if not (d.get("drop_point") is Vector3):
		d["drop_point"] = d["center"]
	if not d.has("boss_ids"):
		d["boss_ids"] = MatchRoute.bosses_of(sid)
	return d


func _route_defs() -> Dictionary:
	if not _route_defs_cached:
		_route_defs_cache = _route_defs_build()
		_route_defs_cached = true
	return _route_defs_cache


func _route_defs_build() -> Dictionary:
	if _script(P_SECTOR_DEFS) == null:
		return {}
	var secs: Dictionary = {}
	for sid: StringName in ALL_SECTOR_IDS:
		var d: Dictionary = get_sector_def(sid)
		secs[sid] = {"center": d["center"], "boss_ids": d["boss_ids"]}
	var bosses: Dictionary = {}
	var s: Script = _script(P_SECTOR_DEFS)
	var cm: Dictionary = s.get_script_constant_map()
	var bt: Variant = cm.get("BOSSES")
	if bt is Dictionary:
		for bid: Variant in (bt as Dictionary).keys():
			var e: Variant = bt[bid]
			if e is Dictionary:
				bosses[StringName(str(bid))] = e
	return {"sectors": secs, "bosses": bosses}


func _boss_display_name(boss_id: StringName) -> String:
	if _boss_name_cache.has(boss_id):
		return _boss_name_cache[boss_id]
	var n: String = MatchRoute.boss_name(boss_id, _route_defs())
	_boss_name_cache[boss_id] = n
	return n


func _player_node(peer: int) -> Node:
	for p: Node in get_player_nodes():
		if MatchUtil.peer_of(p) == peer:
			return p
	return null


func _player_name(peer: int) -> String:
	var net: Node = MatchUtil.get_autoload("Net")
	if net != null:
		var pl: Variant = net.get("players")
		if pl is Dictionary and (pl as Dictionary).has(peer):
			var e: Variant = pl[peer]
			if e is Dictionary and str((e as Dictionary).get("name", "")) != "":
				return str(e["name"])
	var p: Node = _player_node(peer)
	if p != null:
		for k: StringName in [&"player_name", &"display_name"]:
			var v: Variant = p.get(k)
			if v != null and str(v) != "":
				return str(v)
	return "Student %d" % peer


func _player_color(peer: int) -> int:
	var net: Node = MatchUtil.get_autoload("Net")
	if net != null:
		var pl: Variant = net.get("players")
		if pl is Dictionary and (pl as Dictionary).has(peer):
			var e: Variant = pl[peer]
			if e is Dictionary:
				return int((e as Dictionary).get("color", 0))
	return 0


# ========================================================================================= debug
## Test/dev helper (host): completes the active objective; the sector advances on the next tick.
func debug_complete_objective() -> bool:
	var ao: Node = get_active_objective()
	if ao == null or not ao.has_method(&"complete"):
		return false
	ao.call(&"complete")
	return true


## Test/dev helper: jumps the state machine (no payouts).
func debug_force_state(s: StringName, p: StringName = &"") -> void:
	phase = p
	_set_state(s)


func _set_state(s: StringName) -> void:
	var changed: bool = s != state
	state = s
	_snapshot_dirty = false
	if changed:
		_log("state -> %s (phase %s)" % [s, phase])
		state_changed.emit(s)
		MatchUtil.emit_bus(&"match_state_changed", [s])
		_update_objective_readout()
	_send_snapshot()


func _log(msg: String) -> void:
	var line: String = "[Match %.1f] %s" % [match_time, msg]
	event_log.append(line)
	if event_log.size() > 400:
		event_log.pop_front()
	if verbose or match_debug:
		print(line)


func _script(path: String) -> Script:
	if _scripts.has(path):
		var c: Variant = _scripts[path]
		return c if c is Script else null
	var out: Script = null
	if ResourceLoader.exists(path):
		var r: Resource = load(path)
		if r is Script and (r as Script).can_instantiate():
			out = r
	_scripts[path] = out if out != null else false
	return out


func _script_has(s: Script, m: StringName, require_static: bool = false) -> bool:
	if s == null:
		return false
	for e: Dictionary in s.get_script_method_list():
		if StringName(str(e.get("name", ""))) == m:
			if not require_static:
				return true
			return (int(e.get("flags", 0)) & METHOD_FLAG_STATIC) != 0
	return false


# =========================================================================== built-in fallbacks
## Hold-zone objective used when Sector.gd / ObjectiveFactory are missing.
class FallbackObjective extends "res://gameplay/match/objectives/ObjectiveBase.gd":
	var radius: float = 12.0
	var duration: float = 70.0

	func _on_activated() -> void:
		radius = float(params.get("radius", radius))
		duration = maxf(1.0, float(params.get("duration", duration)))

	func _host_tick(delta: float, players: Array) -> void:
		if not players_within(players, anchor, radius).is_empty():
			set_progress(progress + delta / duration)

	func get_display_text() -> String:
		return "%s (%d%%)" % [str(params.get("label", "Hold the zone")), int(progress * 100.0)]


## Minimal Sector (3 hold zones) with the same API as Sector.gd.
class FallbackSector extends Node3D:
	signal objective_completed(objective: Node)
	signal sector_liberated(sector: Node)
	var sector_id: StringName = &""
	var def: Dictionary = {}
	var sector_seed: int = 0
	var objectives: Array = []
	var active_index: int = -1
	var liberated: bool = false

	func setup(d: Dictionary, s: int) -> void:
		def = d
		sector_seed = s
		sector_id = StringName(str(d.get("id", "")))

	func build_objectives(cls: Variant, w: Node3D, m: Node) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = sector_seed
		var c: Vector3 = def.get("center", Vector3.ZERO)
		for i: int in 3:
			var o: Node3D = cls.new()
			var ang: float = rng.randf() * TAU
			var r: float = rng.randf_range(20.0, 60.0)
			o.set(&"world", w)
			o.set(&"match_node", m)
			o.call(&"setup", StringName("obj_%d" % i), &"hold_zone", sector_id, c + Vector3(cos(ang) * r, 0.0, sin(ang) * r),
				{"label": "Hold the zone", "duration": 70.0, "radius": 12.0})
			add_child(o)
			objectives.append(o)

	func start() -> void:
		if active_index < 0 and not objectives.is_empty():
			active_index = 0
			objectives[0].call(&"activate")

	func host_tick(delta: float, players: Array) -> void:
		if liberated or active_index < 0 or active_index >= objectives.size():
			return
		var o: Node = objectives[active_index]
		o.call(&"host_tick", delta, players)
		if bool(o.call(&"is_complete")):
			objective_completed.emit(o)
			active_index += 1
			if active_index >= objectives.size():
				liberated = true
				sector_liberated.emit(self)
			else:
				objectives[active_index].call(&"activate")

	func get_active_objective() -> Node:
		if active_index >= 0 and active_index < objectives.size():
			return objectives[active_index]
		return null

	func get_progress() -> float:
		var done: int = 0
		for o: Node in objectives:
			if bool(o.call(&"is_complete")):
				done += 1
		return float(done) / float(maxi(1, objectives.size()))

	func reset_for_wipe() -> void:
		var o: Node = get_active_objective()
		if o != null:
			o.call(&"reset_progress")

	func get_net_state() -> Dictionary:
		var od: Dictionary = {}
		for o: Node in objectives:
			od[String(o.name)] = o.call(&"get_net_state")
		return {"ai": active_index, "lib": liberated, "o": od}

	func apply_net_state(d: Dictionary) -> void:
		active_index = int(d.get("ai", active_index))
		liberated = bool(d.get("lib", liberated))
		var od: Variant = d.get("o", {})
		if od is Dictionary:
			for o: Node in objectives:
				var e: Variant = (od as Dictionary).get(String(o.name), null)
				if e is Dictionary:
					o.call(&"apply_net_state", e)


## Minimal economy (GDD §6 payouts) used when Economy.gd is missing.
class FallbackEconomy extends RefCounted:
	signal balance_changed(peer: int, balance: int, delta: int, reason: StringName)
	const STARTING_BB: int = 300
	const PAYOUTS: Dictionary = {&"objective": 200, &"sector": 500, &"rest_stop": 250, &"raid": 100, &"boss": 900,
		&"final_boss": 0, &"no_down": 200, &"squirrel_core": 25}
	var match_node: Node = null
	var _bal: Dictionary = {}
	var _st: Dictionary = {}

	func setup(m: Node) -> void:
		match_node = m

	func reset(peers: Array) -> void:
		_bal.clear()
		_st.clear()
		for p: Variant in peers:
			_change(int(p), STARTING_BB, &"start")

	func has_peer(peer: Variant) -> bool:
		return _bal.has(int(peer))

	func _ensure(p: int) -> void:
		if not _bal.has(p):
			_bal[p] = 0
			_st[p] = {&"earned_total": 0, &"spent_total": 0, &"kills": 0, &"weakpoint_kills": 0, &"assists": 0,
				&"objectives": 0, &"damage_dealt": 0.0}

	func _change(p: int, d: int, reason: StringName, income: bool = true) -> void:
		_ensure(p)
		var nb: int = maxi(0, int(_bal[p]) + d)
		var real: int = nb - int(_bal[p])
		_bal[p] = nb
		if income and real > 0 and not (reason in [&"start", &"late_join", &"transfer_in"]):
			_st[p][&"earned_total"] = int(_st[p][&"earned_total"]) + real
		balance_changed.emit(p, nb, real, reason)

	func get_bb(peer: Variant) -> int:
		return int(_bal.get(int(peer), 0))

	func add_bb(peer: Variant, amount: Variant, reason: StringName = &"") -> int:
		_change(int(peer), int(amount), reason)
		return get_bb(peer)

	func try_spend(peer: Variant, amount: Variant, reason: StringName = &"") -> bool:
		var p: int = int(peer)
		var a: int = int(amount)
		if a < 0 or not _bal.has(p) or get_bb(p) < a:
			return false
		_st[p][&"spent_total"] = int(_st[p][&"spent_total"]) + a
		_change(p, -a, reason if reason != &"" else &"spend", false)
		return true

	func transfer(from_peer: Variant, to_peer: Variant, amount: Variant) -> bool:
		var f: int = int(from_peer)
		var t: int = int(to_peer)
		var a: int = int(amount)
		if f == t or a <= 0 or not _bal.has(f) or not _bal.has(t) or get_bb(f) < a:
			return false
		_change(f, -a, &"transfer_out", false)
		_change(t, a, &"transfer_in")
		return true

	func team_payout(key: StringName, mult: float = 1.0) -> int:
		var amount: int = roundi(float(PAYOUTS.get(key, 0)) * mult)
		if amount <= 0:
			return 0
		for p: Variant in _bal.keys():
			if key == &"objective":
				_st[p][&"objectives"] = int(_st[p][&"objectives"]) + 1
			_change(int(p), amount, key)
		return amount

	func on_squirrel_core(peer: Variant, count: int = 1) -> int:
		var amt: int = int(PAYOUTS[&"squirrel_core"]) * maxi(0, count)
		if amt > 0:
			_change(int(peer), amt, &"squirrel")
		return amt

	func apply_wipe_penalty(frac: float = 0.2) -> void:
		for p: Variant in _bal.keys():
			var take: int = floori(float(get_bb(p)) * clampf(frac, 0.0, 1.0))
			if take > 0:
				_change(int(p), -take, &"wipe_penalty", false)

	func late_join_grant(peer: Variant) -> int:
		var p: int = int(peer)
		var sum: int = 0
		var n: int = 0
		for q: Variant in _bal.keys():
			if int(q) != p:
				sum += get_bb(q)
				n += 1
		var grant: int = STARTING_BB if n == 0 else roundi(float(sum) / float(n) * 0.8)
		_change(p, grant, &"late_join")
		return grant

	func on_enemy_killed(type: Variant, killer_peer: Variant, _pos: Variant, bounty: Variant = 0, weakpoint: Variant = false, _target: Variant = null) -> void:
		var k: int = int(killer_peer)
		if k <= 0:
			return
		_ensure(k)
		_st[k][&"kills"] = int(_st[k][&"kills"]) + 1
		if bool(weakpoint):
			_st[k][&"weakpoint_kills"] = int(_st[k][&"weakpoint_kills"]) + 1
		if _is_boss_kill(type, _target):
			return  # bosses pay only via team_payout(&"boss"/&"final_boss")
		var base: int = int(bounty) if int(bounty) > 0 else 20
		var players: int = maxi(1, _bal.size())
		if match_node != null and match_node.has_method(&"player_count"):
			players = int(match_node.call(&"player_count"))
		var v: float = float(base) * (1.25 if bool(weakpoint) else 1.0) * Scaling.get_value(&"bb_per_kill", players) * 0.25
		_change(k, maxi(1, roundi(v)), &"kill")
		var _unused: Variant = type

	static func _is_boss_kill(type: Variant, target: Variant) -> bool:
		var t: String = str(type).to_lower()
		if t.begins_with("enemy_"):
			t = t.substr(6)
		if t.begins_with("boss_") or t in ["hydra_pump", "apollo_mech", "gridiron_juggernaut", "phantom_elliott", "union_mainframe", "carillon_overlord"]:
			return true
		if target is Object and is_instance_valid(target):
			var o: Object = target
			if o.has_meta(&"is_boss") and bool(o.get_meta(&"is_boss")):
				return true
			if (&"is_boss" in o) and bool(o.get(&"is_boss")):
				return true
		return false

	func on_damage_dealt(peer: Variant, _target: Variant, amount: Variant, _crit: Variant = false, _pos: Variant = Vector3.ZERO) -> void:
		var p: int = int(peer)
		if p <= 0:
			return
		_ensure(p)
		_st[p][&"damage_dealt"] = float(_st[p][&"damage_dealt"]) + float(amount)

	func set_clock(_sec: float) -> void:
		pass

	func get_ledger() -> Dictionary:
		return _bal.duplicate()

	func get_stats(peer: Variant) -> Dictionary:
		var s: Dictionary = (_st.get(int(peer), {}) as Dictionary).duplicate()
		s[&"balance"] = get_bb(peer)
		return s

	func get_all_stats() -> Dictionary:
		var out: Dictionary = {}
		for p: Variant in _st.keys():
			out[p] = get_stats(p)
		return out


## Minimal WaveDirector used when WaveDirector.gd is missing (or force_fallback_waves). Spawns only on request.
class FallbackWaves extends Node:
	signal enemy_spawned(node: Node, type: StringName)
	var world: Node3D = null
	var match_node: Node = null
	var intensity: StringName = &"off"
	var focus_pos: Vector3 = Vector3.ZERO
	var focus_radius: float = 0.0
	var sector_id: StringName = &""
	var _spawned: Dictionary = {}   # node -> tag

	func setup(w: Node3D, m: Node) -> void:
		world = w
		match_node = m

	func set_intensity(m: StringName) -> void:
		intensity = m

	func set_focus(pos: Vector3, radius: float) -> void:
		focus_pos = pos
		focus_radius = radius

	func set_sector(sid: StringName, _poly: PackedVector2Array) -> void:
		sector_id = sid

	func host_tick(_delta: float) -> void:
		for n: Variant in _spawned.keys():
			if not is_instance_valid(n):
				_spawned.erase(n)

	func spawn_squad(comp: Dictionary, near: Vector3, opts: Dictionary = {}) -> Array:
		var out: Array = []
		var i: int = 0
		for t: Variant in comp.keys():
			for k: int in int(comp[t]):
				var a: float = float(i) * 0.9
				i += 1
				var n: Node = spawn_at(StringName(str(t)), near + Vector3(cos(a), 0.0, sin(a)) * 25.0, opts)
				if n != null:
					out.append(n)
		return out

	func spawn_at(type: StringName, pos: Vector3, opts: Dictionary = {}) -> Node:
		var n: Node = null
		var api: Node = get_tree().get_first_node_in_group(&"enemy_spawn_api") if is_inside_tree() else null
		if api != null and api.has_method(&"spawn_enemy"):
			var v: Variant = api.call(&"spawn_enemy", type, pos, opts)
			if v is Node:
				n = v
		if n != null:
			_spawned[n] = StringName(str(opts.get("tag", "manual")))
			enemy_spawned.emit(n, type)
		return n

	func despawn_all(_reason: StringName = &"") -> void:
		for n: Variant in _spawned.keys():
			if is_instance_valid(n):
				(n as Node).queue_free()
		_spawned.clear()

	func despawn_tag(tag: StringName) -> void:
		for n: Variant in _spawned.keys():
			if _spawned[n] == tag:
				if is_instance_valid(n):
					(n as Node).queue_free()
				_spawned.erase(n)

	func alive_count() -> int:
		var c: int = 0
		for n: Variant in _spawned.keys():
			if is_instance_valid(n):
				c += 1
		return c

	func alive_points() -> int:
		return alive_count()

	func get_threat_level() -> float:
		return 0.0

	func budget_now() -> float:
		return 0.0


# =========================================================================== review helpers
## multiplayer.peer_disconnected (all peers; the host does the bookkeeping).
func _on_peer_disconnected(id: int) -> void:
	_skip_votes.erase(id)
	_players_cache_key = Vector3i(-1, -1, -1)
	if not _is_host() or world == null:
		return
	_left_peers[id] = true
	if economy != null and economy.has_method(&"remove_peer"):
		economy.call(&"remove_peer", id)
	var sec: Node = _current_sector()
	if sec != null and is_instance_valid(sec) and sec.has_method(&"on_peer_left"):
		sec.call(&"on_peer_left", id)  # Sector forwards to its objectives
	else:
		var ao: Node = get_active_objective()
		if ao != null and ao.has_method(&"on_peer_left"):
			ao.call(&"on_peer_left", id)
	if extraction_controller != null and is_instance_valid(extraction_controller) and extraction_controller.has_method(&"on_peer_left"):
		extraction_controller.call(&"on_peer_left", id)
	if boss_encounter != null and is_instance_valid(boss_encounter) and boss_encounter.has_method(&"on_peer_left"):
		boss_encounter.call(&"on_peer_left", id)
	_log("peer %d left" % id)
	_snapshot_dirty = true


func _peer_has_stats(mine: Dictionary, es: Dictionary) -> bool:
	for k: String in ["kills", "damage_dealt", "downs", "deaths", "revives", "objectives", "bb_earned", "boss_damage"]:
		if float(mine.get(k, 0)) > 0.0:
			return true
	for k: StringName in [&"kills", &"damage_dealt", &"objectives", &"earned_total", &"squirrels"]:
		if float(es.get(k, 0)) > 0.0:
			return true
	return false


## Host: plays the best queued announcer line once the channel is free.
func _flush_announcer() -> void:
	if _ann_queue.is_empty() or _ann_clock - _ann_last_at < ANN_MIN_GAP_SEC:
		return
	for i: int in range(_ann_queue.size() - 1, -1, -1):
		var q: Dictionary = _ann_queue[i]
		if int(q["prio"]) < 3 and _ann_clock - float(q["at"]) > ANN_MAX_AGE_SEC:
			_ann_queue.remove_at(i)
	var best: int = -1
	for i: int in _ann_queue.size():
		if best < 0:
			best = i
			continue
		var a: Dictionary = _ann_queue[i]
		var b: Dictionary = _ann_queue[best]
		if int(a["prio"]) > int(b["prio"]) or (int(a["prio"]) == int(b["prio"]) and int(a["seq"]) < int(b["seq"])):
			best = i
	if best < 0:
		return
	var q: Dictionary = _ann_queue[best]
	_ann_queue.remove_at(best)
	_ann_last_at = _ann_clock
	_ann_last_by_id[q["id"]] = _ann_clock
	_play_line(q["id"], str(q["text"]))


func _objective_kind(o: Node) -> StringName:
	if o == null or not is_instance_valid(o):
		return &""
	for k: StringName in [&"objective_type", &"kind"]:
		var v: Variant = o.get(k)
		if v != null and str(v) != "":
			return StringName(str(v))
	return &""


## "CityBus express": relocate the squad to the next leg (TRAVEL_MODE teleport). Alive and downed
## players are moved; dead players respawn there (Player.respawn_at handles every life state).
func _travel_to(kind: StringName, st: Dictionary) -> void:
	if TRAVEL_MODE != &"teleport" or world == null or not is_instance_valid(world):
		return
	if not _travel_hold.is_empty():
		_commit_travel(false)  # a new leg started while the previous one was still waiting on streaming
	var tgt: Dictionary = _travel_target(kind, st)
	var dest: Vector3 = tgt["dest"]
	var label: String = tgt["label"]
	_request_stream_focus(dest)  # no-op if a preload API is missing
	_pending_respawn = {}
	MatchUtil.emit_bus(&"screen_fade", [0.6])
	announce_event(&"travel", {"location": label})
	var before: Array = []
	for p: Node in get_player_nodes():
		if p is Node3D:
			before.append((p as Node3D).global_position)
	_travel_hold = {"kind": kind, "label": label, "dest": dest, "face": tgt["face"], "t": 0.0, "before": before,
		"primed": -1, "pins": {}}
	var gy: float = MatchUtil.ground_y(world, Vector2(dest.x, dest.z), -99999.0)
	if gy > -99990.0:
		_commit_travel(true)
		return
	# Destination collision not streamed in yet: prime the chunk streamer there (public API, synchronous
	# active ring), hold the squad where they are, and poll the ground ray for up to TRAVEL_HOLD_MAX_SEC.
	var cs: Node = _chunk_streamer()
	if cs != null and cs.has_method(&"prime_at_position"):
		_travel_hold["primed"] = int(cs.call(&"prime_at_position", dest, true))
	var pins: Dictionary = {}
	for p: Node in get_player_nodes():
		if p is Node3D:
			pins[p.get_instance_id()] = (p as Node3D).global_position
	_travel_hold["pins"] = pins
	if match_debug:
		print("[Match] travel hold kind=%s to=%s dest=%s primed_chunks=%d (waiting for ground)" % [kind, label,
			dest.snapped(Vector3(0.1, 0.1, 0.1)), int(_travel_hold["primed"])])


## Host: per frame while a travel is waiting on destination collision. Players stay pinned in place.
func _tick_travel_hold(delta: float) -> void:
	if _travel_hold.is_empty():
		return
	if world == null or not is_instance_valid(world):
		_travel_hold = {}
		return
	_travel_hold["t"] = float(_travel_hold["t"]) + delta
	var pins: Dictionary = _travel_hold.get("pins", {})
	for p: Node in get_player_nodes():
		if not (p is Node3D) or not pins.has(p.get_instance_id()):
			continue
		var pin: Vector3 = pins[p.get_instance_id()]
		if (p as Node3D).global_position.distance_to(pin) > 0.05:
			(p as Node3D).global_position = pin
		if p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO
	var dest: Vector3 = _travel_hold["dest"]
	var gy: float = MatchUtil.ground_y(world, Vector2(dest.x, dest.z), -99999.0)
	if gy > -99990.0:
		_commit_travel(true)
	elif float(_travel_hold["t"]) >= TRAVEL_HOLD_MAX_SEC:
		_commit_travel(false)


func _commit_travel(_expect_ground: bool) -> void:
	if _travel_hold.is_empty():
		return
	var h: Dictionary = _travel_hold
	_travel_hold = {}
	var dest: Vector3 = h["dest"]
	var face: Vector3 = h["face"]
	var gy: float = -99999.0
	if world != null and is_instance_valid(world):
		gy = MatchUtil.ground_y(world, Vector2(dest.x, dest.z), -99999.0)
	var ground_hit: bool = gy > -99990.0
	dest.y = gy if ground_hit else dest.y + 1.0
	var xf := Transform3D(Basis(), dest)
	var flat := Vector3(face.x, dest.y, face.z)
	if flat.distance_to(dest) > 0.5:
		xf = xf.looking_at(flat, Vector3.UP)
	_respawn_all(xf, TRAVEL_SPREAD_M, "CityBus moved")
	_guard_xf = xf
	_guard_set = true
	if match_debug:
		var after: Array = []
		for p: Node in get_player_nodes():
			if p is Node3D:
				after.append((p as Node3D).global_position.snapped(Vector3(0.1, 0.1, 0.1)))
		print("[Match] travel kind=%s to=%s dest=%s ground_hit=%s held=%.2fs primed_chunks=%d players_before=%s players_after=%s" % [
			h["kind"], h["label"], dest.snapped(Vector3(0.1, 0.1, 0.1)), ground_hit, float(h["t"]), int(h["primed"]),
			str(h["before"]), str(after)])


## Destination for a leg: {dest, face, label}. Pure lookup (no side effects).
func _travel_target(kind: StringName, st: Dictionary) -> Dictionary:
	var dest: Vector3 = get_hub_position()
	var face: Vector3 = dest
	var label: String = "the Bell Tower"
	match kind:
		&"sector":
			var sid := StringName(str(st.get("id", "")))
			var def: Dictionary = get_sector_def(sid)
			var c: Vector3 = def.get("center", HUB) if def.get("center") is Vector3 else HUB
			var dp: Variant = def.get("drop_point", null)
			dest = dp if dp is Vector3 else c
			face = c
			label = str(def.get("name", MatchRoute.sector_name(sid)))
		&"boss":
			var bid := StringName(str(st.get("id", "")))
			var av: Variant = st.get("arena", MatchRoute.arena_of(bid))
			var arena: Vector3 = av if av is Vector3 else MatchRoute.arena_of(bid)
			var es_ar: Dictionary = _es_arena(bid)
			if not es_ar.is_empty():
				arena = es_ar["center"]
			var dir: Vector3 = get_hub_position() - arena
			dir.y = 0.0
			dir = dir.normalized() if dir.length() > 1.0 else Vector3(0.0, 0.0, 1.0)
			dest = arena + dir * BOSS_ARENA_EDGE_M
			face = arena
			label = _boss_display_name(bid)
		_:
			dest = get_hub_position()
	return {"dest": dest, "face": face, "label": label}


## Breather: ask the world to pre-stream the next leg's destination ~PRESTREAM_LEAD_SEC early.
func _prestream_next_leg() -> void:
	if not _is_host() or TRAVEL_MODE != &"teleport":
		return
	var steps: Array = route.get("steps", [])
	var ni: int = step_index + 1
	var tgt: Dictionary
	if ni >= steps.size():
		tgt = _travel_target(&"extract", {})
	elif steps[ni] is Dictionary:
		var st: Dictionary = steps[ni]
		tgt = _travel_target(StringName(str(st.get("kind", ""))), st)
	else:
		return
	var ok: bool = _request_stream_focus(tgt["dest"])
	if match_debug:
		print("[Match] prestream next leg to=%s dest=%s api=%s" % [tgt["label"],
			(tgt["dest"] as Vector3).snapped(Vector3(0.1, 0.1, 0.1)), "request_stream_focus" if ok else "missing"])


## Guarded call to the requested world API (docs/pve/requests/match_to_map_stream_preload.md).
## Returns false when the world does not provide it yet.
func _request_stream_focus(pos: Vector3) -> bool:
	if world == null or not is_instance_valid(world):
		return false
	if world.has_method(&"request_stream_focus"):
		world.call(&"request_stream_focus", pos, PRESTREAM_RADIUS_M, PRESTREAM_DURATION_SEC)
		return true
	var cs: Node = _chunk_streamer()
	if cs != null and cs.has_method(&"request_stream_focus"):
		cs.call(&"request_stream_focus", pos, PRESTREAM_RADIUS_M, PRESTREAM_DURATION_SEC)
		return true
	return false


func _chunk_streamer() -> Node:
	if world != null and is_instance_valid(world) and world.has_method(&"get_chunk_streamer"):
		var v: Variant = world.call(&"get_chunk_streamer")
		if v is Node and is_instance_valid(v):
			return v
	if is_inside_tree():
		return get_tree().get_first_node_in_group(&"campus_chunk_streamer")
	return null


## EnemyService (group "enemy_service") owns the real boss arena; {} when unavailable.
func _es_arena(bid: StringName) -> Dictionary:
	if bid == &"" or not is_inside_tree():
		return {}
	var es: Node = get_tree().get_first_node_in_group(&"enemy_service")
	if es == null or not es.has_method(&"get_arena"):
		return {}
	var v: Variant = es.call(&"get_arena", bid)
	if not (v is Dictionary) or not ((v as Dictionary).get("center") is Vector3):
		return {}
	var c: Vector3 = (v as Dictionary)["center"]
	if c == Vector3.ZERO:
		return {}
	return v


## Adopt BossEncounter's arena (it may re-centre on the boss); dirty the snapshot on change.
func _sync_boss_arena() -> void:
	if boss_encounter == null or not is_instance_valid(boss_encounter):
		return
	var changed: bool = false
	if boss_encounter.has_method(&"get_arena"):
		var a: Variant = boss_encounter.call(&"get_arena")
		if a is Vector3 and (a as Vector3) != Vector3.ZERO and (a as Vector3).distance_to(_boss_arena) > 1.0:
			_boss_arena = a
			_guard_xf = _boss_respawn_xf_for(_boss_arena) if _guard_set else _guard_xf
			changed = true
	if boss_encounter.has_method(&"get_arena_radius"):
		var r: Variant = boss_encounter.call(&"get_arena_radius")
		if (r is float or r is int) and float(r) > 0.0 and absf(float(r) - _boss_arena_radius) > 0.1:
			_boss_arena_radius = float(r)
			changed = true
	if changed:
		_log("boss arena -> %s r=%.0f" % [str(_boss_arena), _boss_arena_radius])
		if match_debug:
			print("[Match] boss arena -> %s r=%.0f" % [_boss_arena.snapped(Vector3(0.1, 0.1, 0.1)), _boss_arena_radius])
		_snapshot_dirty = true


func _boss_respawn_xf_for(arena: Vector3) -> Transform3D:
	var dir: Vector3 = get_hub_position() - arena
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 1.0 else Vector3(0.0, 0.0, 1.0)
	var pos: Vector3 = MatchUtil.snap_to_ground(world, arena + dir * BOSS_ARENA_EDGE_M)
	return Transform3D(Basis(), pos).looking_at(Vector3(arena.x, pos.y, arena.z), Vector3.UP)


## --- debug capture (--match_capture=DIR) -------------------------------------------------------
func _tick_capture(delta: float) -> void:
	if match_capture_dir == "" or not OS.is_debug_build() or DisplayServer.get_name() == "headless":
		return
	if _cap_state != state:
		_cap_state = state
		_cap_state_t = 0.0
	_cap_state_t += delta
	_cap_enemy_cd = maxf(0.0, _cap_enemy_cd - delta)
	_cap_generic_t += delta
	if _cap_busy:
		return
	if not _cap_pending.is_empty():
		_cap_pending["t"] = float(_cap_pending["t"]) - delta
		if float(_cap_pending["t"]) <= 0.0:
			var pend: Dictionary = _cap_pending
			_cap_pending = {}
			_cap_shot(str(pend["bucket"]), str(pend["tag"]))
		return
	var me: Node3D = _cap_local_player()
	# (a) active objective: stand the player ~14 m from it, facing it, then shoot.
	var ao: Node = get_active_objective()
	if state == &"sector" and phase != &"breather" and ao is Node3D:
		if ao.get_instance_id() != _cap_obj_id:
			_cap_obj_id = ao.get_instance_id()
			_cap_obj_t = 0.0
		var prev: float = _cap_obj_t
		# Capture-only gate: the world's visuals/sky are not up for the first seconds after autostart
		# (collision is), so objective framing starts only once match_time >= CAP_MIN_MATCH_T.
		if match_time >= CAP_MIN_MATCH_T:
			_cap_obj_t += delta
		var tp: Vector3 = (ao as Node3D).global_position
		if prev < 1.0 and _cap_obj_t >= 1.0:
			_cap_place(me, tp, 14.0)
		elif prev < 5.0 and _cap_obj_t >= 5.0 and int(_cap_counts.get("objective", 0)) < 4:
			_cap_shot("objective", "a_objective_%s_%s" % [get_current_sector_id(), _objective_kind(ao)])
			return
	# (c) extraction: stand ~16 m from the extraction point, facing it.
	if state == &"extract":
		var ep: Vector3 = get_extraction_pos()
		if _cap_state_t - delta < 1.5 and _cap_state_t >= 1.5:
			_cap_place(me, ep, 16.0)
		elif (_cap_state_t - delta < 6.0 and _cap_state_t >= 6.0) or (_cap_state_t - delta < 18.0 and _cap_state_t >= 18.0):
			_cap_shot("extract", "c_extract")
			return
	if state == &"boss":
		if _cap_state_t - delta < 4.0 and _cap_state_t >= 4.0:
			var bp: Vector3 = _boss_arena
			if _boss_node != null and is_instance_valid(_boss_node) and _boss_node is Node3D:
				bp = (_boss_node as Node3D).global_position
			_cap_place(me, bp, 22.0)
		elif (_cap_state_t - delta < 8.0 and _cap_state_t >= 8.0) or (_cap_state_t - delta < 16.0 and _cap_state_t >= 16.0):
			_cap_shot("boss", "boss_%s" % _boss_id)
			return
	if state == &"results" and _cap_state_t - delta < 2.0 and _cap_state_t >= 2.0:
		_cap_shot("results", "results")
		return
	# (b) enemies close to the player.
	if me != null and match_time >= CAP_MIN_MATCH_T and _cap_enemy_cd <= 0.0 and int(_cap_counts.get("enemies", 0)) < 3 and is_inside_tree():
		var near: int = 0
		var closest: Node3D = null
		var best_d: float = 1e9
		for e: Node in get_tree().get_nodes_in_group(&"enemies"):
			if e is Node3D:
				var ed: float = (e as Node3D).global_position.distance_to(me.global_position)
				if ed < 30.0:
					near += 1
					if ed < best_d and ed > 3.0:
						best_d = ed
						closest = e
		if near >= 3 and closest != null:
			_cap_enemy_cd = 15.0
			# Face the closest enemy from ~10 m, then shoot a moment later.
			_cap_place(me, closest.global_position, clampf(best_d, 8.0, 12.0))
			_cap_pending = {"bucket": "enemies", "tag": "b_enemies_%d" % near, "t": 0.4}
			_cap_counts["enemies"] = int(_cap_counts.get("enemies", 0))
			return
	if _cap_generic_t >= 40.0 and int(_cap_counts.get("generic", 0)) < 6:
		_cap_generic_t = 0.0
		_cap_shot("generic", "d_%s_%s" % [state, phase])


func _cap_local_player() -> Node3D:
	for p: Node in get_player_nodes():
		if p is Node3D and MatchUtil.peer_of(p) == (multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1):
			return p
	var ps: Array = get_player_nodes()
	return ps[0] if not ps.is_empty() and ps[0] is Node3D else null


## Capture framing: prime the chunk streamer at the camera spot, wait (busy) until the ground ray hits
## there or CAP_SETTLE_MAX_SEC passes, then place the player and give the renderer a moment to settle.
const CAP_SETTLE_MAX_SEC: float = 3.0
const CAP_MIN_MATCH_T: float = 20.0
const CAP_RENDER_SETTLE_SEC: float = 0.8

func _cap_place(me: Node3D, target: Vector3, dist: float) -> void:
	if me == null or world == null:
		return
	_cap_busy = true
	var dir: Vector3 = me.global_position - target
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 1.0 else Vector3(0.0, 0.0, 1.0)
	var raw: Vector3 = target + dir * dist
	var cs: Node = _chunk_streamer()
	var primed: int = -1
	if cs != null and cs.has_method(&"prime_at_position"):
		primed = int(cs.call(&"prime_at_position", raw, true))
	var t0: int = Time.get_ticks_msec()
	var hit: bool = MatchUtil.ground_y(world, Vector2(raw.x, raw.z), -99999.0) > -99990.0
	while not hit and float(Time.get_ticks_msec() - t0) / 1000.0 < CAP_SETTLE_MAX_SEC:
		if not is_inside_tree() or world == null or not is_instance_valid(world) or not is_instance_valid(me):
			_cap_busy = false
			return
		await get_tree().process_frame
		hit = MatchUtil.ground_y(world, Vector2(raw.x, raw.z), -99999.0) > -99990.0
	var waited: float = float(Time.get_ticks_msec() - t0) / 1000.0
	if not is_instance_valid(me) or world == null or not is_instance_valid(world):
		_cap_busy = false
		return
	var pos: Vector3 = MatchUtil.snap_to_ground(world, raw)
	var xf := Transform3D(Basis(), pos)
	var flat := Vector3(target.x, pos.y, target.z)
	if flat.distance_to(pos) > 0.5:
		xf = xf.looking_at(flat, Vector3.UP)
	if me.has_method(&"respawn_at"):
		me.call(&"respawn_at", xf)
	else:
		me.global_transform = xf
	print("[Match] capture place player at %s facing %s primed=%d ground_hit=%s waited=%.2fs" % [
		pos.snapped(Vector3(0.1, 0.1, 0.1)), target.snapped(Vector3(0.1, 0.1, 0.1)), primed, hit, waited])
	var t1: int = Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t1) / 1000.0 < CAP_RENDER_SETTLE_SEC:
		if not is_inside_tree():
			break
		await get_tree().process_frame
	_cap_busy = false


func _cap_shot(bucket: String, tag: String) -> void:
	_cap_busy = true
	_cap_counts[bucket] = int(_cap_counts.get(bucket, 0)) + 1
	await RenderingServer.frame_post_draw
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	if vp != null:
		var img: Image = vp.get_texture().get_image()
		if img != null and not img.is_empty():
			var dir: String = match_capture_dir
			if not dir.is_absolute_path():
				dir = ProjectSettings.globalize_path("res://").path_join(dir)
			DirAccess.make_dir_recursive_absolute(dir)
			_cap_idx += 1
			var path: String = dir.path_join("real_%02d_%s.png" % [_cap_idx, tag.validate_filename()])
			var err: int = img.save_png(path)
			print("[Match] capture %s err=%d | %s" % [path, err, diag_line().trim_prefix("[Match] ")])
	_cap_busy = false


## 10 s diagnostic line (--match_debug only) and the --match_autoplay cheat.
func _tick_debug(delta: float) -> void:
	if match_debug:
		_diag_t -= delta
		if _diag_t <= 0.0:
			_diag_t = DIAG_SEC
			print(diag_line())
	if match_autoplay and OS.is_debug_build():
		_autoplay_t += delta
		if _autoplay_t >= AUTOPLAY_SEC:
			_autoplay_t = 0.0
			_autoplay_step()


func diag_line() -> String:
	var objs: Array = get_objectives()
	var done: int = 0
	for o: Variant in objs:
		if o is Dictionary and bool((o as Dictionary).get("done", false)):
			done += 1
	var act: String = "-"
	var ao: Node = get_active_objective()
	if ao != null:
		act = "%s(%d%%)" % [_objective_kind(ao), roundi(get_objective_progress() * 100.0)]
	var enemies: int = -1
	if wave_director != null and is_instance_valid(wave_director) and wave_director.has_method(&"alive_count"):
		enemies = int(wave_director.call(&"alive_count"))
	if enemies < 0 and is_inside_tree():
		# Clients: replicated enemy nodes are in group "enemies" (match_enemy is host-side tagging).
		enemies = get_tree().get_node_count_in_group(&"enemies")
		if enemies == 0:
			enemies = get_tree().get_node_count_in_group(&"match_enemy")
	var boss_s: String = "-"
	if state == &"boss":
		boss_s = String(_boss_id)
		if boss_s == "":
			var bi: Variant = get_boss_arena_info()
			if bi is Dictionary:
				boss_s = str((bi as Dictionary).get("boss_id", "?"))
	var sid: StringName = get_current_sector_id()
	var sec: Node = _sector_node(sid) if sid != &"" else null
	var sec_s: String = "-"
	if sec != null:
		var scr: Variant = sec.get_script()
		sec_s = "%s[%s]" % [str(sec.get_path()), (scr as Script).resource_path.get_file() if scr is Script else "builtin"]
	var mk_node: String = str(markers.get_path()) if markers != null and is_instance_valid(markers) else "none"
	var steps: Array = route.get("steps", [])
	return "[Match] t=%.0f state=%s phase=%s step=%d/%d sector=%s node=%s objectives=%d/%d active=%s markers=%d (%s) enemies_alive=%d players=%d threat=%.2f boss=%s" % [
		match_time, state, phase, step_index, steps.size(), sid, sec_s, done, objs.size(), act,
		get_markers().size(), mk_node, enemies, get_player_nodes().size(), get_threat_level(), boss_s]


func _autoplay_step() -> void:
	match state:
		&"intro":
			print("[Match] autoplay: intro -> begin")
			begin()
		&"sector", &"boss":
			if phase == &"breather":
				print("[Match] autoplay: skip breather")
				var ps: Array = get_player_nodes()
				for p: Node in ps:
					_skip_votes[MatchUtil.peer_of(p)] = true
				if ps.is_empty():
					_end_breather()
			elif state == &"sector":
				var sec: Node = _current_sector()
				var ao: Node = get_active_objective()
				print("[Match] autoplay: complete objective %s in %s" % [_objective_kind(ao), get_current_sector_id()])
				if sec != null and sec.has_method(&"debug_complete_active"):
					sec.call(&"debug_complete_active")
				else:
					debug_complete_objective()
			else:
				print("[Match] autoplay: defeat boss %s" % _boss_id)
				var bn: Node = _boss_node
				_on_boss_defeated_internal(true)
				if bn != null and is_instance_valid(bn) and not bn.is_queued_for_deletion():
					bn.queue_free()
		&"extract":
			print("[Match] autoplay: extraction complete")
			var boarded: Array = []
			for p: Node in get_alive_players():
				boarded.append(MatchUtil.peer_of(p))
			_on_extraction_complete(boarded)
