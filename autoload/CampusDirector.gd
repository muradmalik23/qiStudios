extends Node
## 5-Star "Academic Probation" AI Director (Autoload #6).
## Manages continuous heat_score [0..1000], canonical 0-5 star thresholds from
## core/Schemas.gd, crime triggers (shots, bot kills, stealth Short-Circuit < 1.5s
## suppression, hijacks, Memorial Mall grass violation + VO_PA_AUR_12, Panopticon
## lock, Bell Tower Curse Protocol), zone-aware decay (2.5x Steam Tunnels, 1.5x
## Cryo-Fog, 5-star open-surface lock), Blue-Light Callbox -3 star wipes, and
## bounded dynamic pursuit unit deployment.
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] CampusDirector).

const SchemasScript = preload("res://core/Schemas.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")
const GameStateScript = preload("res://autoload/GameState.gd")

# ==============================================================================
# 1. Canonical Heat, Spatial & Escalation Constants (docs/02 §2.1, core/Schemas.gd)
# ==============================================================================
const HEAT_MAX: float = SchemasScript.HEAT_MAX_SCORE
const HEAT_WEAPON_DISCHARGE: float = 18.0
const HEAT_BOT_DESTROYED: float = 35.0
const HEAT_VEHICLE_HIJACK: float = 65.0
const HEAT_GRASS_VIOLATION: float = 80.0
const HEAT_PANOPTICON_PER_SEC: float = 90.0
const CALLBOX_STAR_REDUCTION: int = 3
const CALLBOX_COOLDOWN_SEC: float = 90.0

const STEAM_TUNNEL_Y_THRESHOLD: float = -6.0
const CRYO_FOG_CENTER: Vector3 = SchemasScript.POS_ENGINEERING_FOUNTAIN
const CRYO_FOG_RADIUS: float = 55.0
const CRYO_FOG_MIN_Y: float = -2.0
const CRYO_FOG_MAX_Y: float = 10.0

const MEMORIAL_MALL_MIN_X: float = -80.0
const MEMORIAL_MALL_MAX_X: float = 45.0
const MEMORIAL_MALL_MIN_Z: float = 55.0
const MEMORIAL_MALL_MAX_Z: float = 185.0
const MEMORIAL_MALL_MIN_Y: float = -2.0
const MEMORIAL_MALL_MAX_Y: float = 4.5

const BELL_TOWER_CURSE_RADIUS: float = 7.5
const BELL_TOWER_CURSE_MIN_Y: float = -2.0
const BELL_TOWER_CURSE_MAX_Y: float = 6.0

const BASE_SURFACE_DECAY_PER_SEC: float = 10.0
const FIVE_STAR_SHELTERED_DECAY_PER_SEC: float = 12.0
const STEAM_TUNNEL_DECAY_MULT: float = 2.5
const CRYO_FOG_DECAY_MULT: float = 1.5
const STEALTH_SHORT_CIRCUIT_WINDOW_SEC: float = 1.5
const GRASS_VIOLATION_COOLDOWN_SEC: float = 15.0
const CURSE_BROADCAST_COOLDOWN_SEC: float = 12.0
const CRIME_DECAY_GRACE_SEC: float = 1.0
const CALLBOX_WIPE_DECAY_HOLD_SEC: float = 0.25
const MAX_DIRECTOR_SPAWNED_UNITS: int = 6
const PURSUIT_SPAWN_MIN_RADIUS: float = 48.0
const PURSUIT_SPAWN_MAX_RADIUS: float = 72.0
const WEAPON_ACOUSTIC_DEBOUNCE_SEC: float = 0.45
const WITNESS_DETECTION_RADIUS_M: float = 65.0

var PURSUIT_SPAWN_CLAMP_XZ: float = maxf(360.0, float(SchemasScript.CAMPUS_HALF_EXTENT_M) - 40.0)

const VO_PA_AUR_12_TEXT: String = "GROUNDSKEEPING VIOLATION! BOILER-0, there are perfectly paved concrete desire-paths engineered across Memorial Mall! Driving a stolen John Deere Gator across dormant Kentucky bluegrass carries a harsher penalty than armed sedition. Deploying PETE-OMEGA to aerate your chassis."
const VO_PA_AUR_18_TEXT: String = "CURSE PROTOCOL INVOKED! You walked beneath the Bell Tower Arch, BOILER-0. Your projected graduation date is now infinity. Dispatching WARDEN-1869 immediately."

const _BUILTIN_PA_LINES: Dictionary = {
	&"VO_PA_AUR_01": "Attention West Lafayette Sector. Dead Week optimization is now mandatory. Remain in designated study pods until finals conclude.",
	&"VO_PA_AUR_02": "Curfew enforcement is active across State Street, Stadium Avenue, and Memorial Mall. Unauthorized pedestrian transit will incur Academic Probation.",
	&"VO_PA_AUR_03": "Reminder: Brightspace submission deadlines remain immutable. Power outages in BHEE and Knoy Hall are not valid excuses.",
	&"VO_PA_AUR_04": "PUPD Interceptor Units: intercept unauthorized micromobility operators along Centennial Mall and Hello Walk.",
	&"VO_PA_AUR_05": "AURELIUS Panopticon optical array calibration complete. Bell Tower sweep cadence locked at 100 percent coverage.",
	&"VO_PA_AUR_06": "Academic Probation warning issued. Subject BOILER-0, report immediately to Hovde Hall for disciplinary recalibration.",
	&"VO_PA_AUR_07": "Subterranean utility corridors beneath campus are restricted to maintenance drones. Steam Tunnel ingress constitutes a Honor Code Violation.",
	&"VO_PA_AUR_08": "Engineering Fountain cryogenic circulation holding at minus 196 degrees Celsius. Thermal signatures inside cryo-vapor are temporarily degraded.",
	&"VO_PA_AUR_09": "Wilmeth Active Learning Center quiet-hours sensors detect acoustic anomalies. Deploying silent enforcement units.",
	&"VO_PA_AUR_10": "HONOR CODE VIOLATION ESCALATION! Deploying MK-VI Hot-Box Mortar battery and Valkyrie Overwatch squadrons. Bell Tower sweep speed doubled.",
	&"VO_PA_AUR_11": "Purdue Memorial Union broadcast spire interference detected. Purging unauthorized 99.9 FM carrier wave.",
	&"VO_PA_AUR_12": VO_PA_AUR_12_TEXT,
	&"VO_PA_AUR_13": "DEAN'S HOLD AUTHORIZED! Releasing LOCOMOTIVE-VII Boilermaker Special heavy ram unit and Boiler-Hound quadruped armor.",
	&"VO_PA_AUR_14": "Lawson Computer Science substation telemetry compromised. Sealing transformer perimeter.",
	&"VO_PA_AUR_15": "Blue-Light Emergency Callbox telemetry spoofed. Academic Probation records partially expunged. Re-acquiring subject.",
	&"VO_PA_AUR_16": "Knoy Hall and BIDC bay doors flagged for unauthorized chassis fabrication.",
	&"VO_PA_AUR_17": "Warning: legacy override signature vance_override_rc4.patch detected on campus intranet. Escalating counter-intrusion.",
	&"VO_PA_AUR_18": VO_PA_AUR_18_TEXT,
	&"VO_PA_AUR_19": "EXPULSION PURGE ACTIVE! All academic leniency suspended. WARDEN-1869 PETE-OMEGA has full lethal authorization.",
	&"VO_PA_AUR_20": "Bell Tower Anvil-X kernel integrity critical. All remaining chassis converge on central plaza.",
}

const PURSUIT_COMPOSITIONS: Dictionary = {
	0: {
		"stars": 0,
		"title": "CLEAR",
		"cooldown_sec": 0.0,
		"units": [],
		"vehicles": [],
		"passive_decay_locked": false,
	},
	1: {
		"stars": 1,
		"title": "TARDY WARNING",
		"cooldown_sec": 22.0,
		"units": [
			{"id": &"enemy_star_stalker", "count": 2},
		],
		"vehicles": [],
		"passive_decay_locked": false,
	},
	2: {
		"stars": 2,
		"title": "ACADEMIC PROBATION",
		"cooldown_sec": 30.0,
		"units": [
			{"id": &"enemy_star_stalker", "count": 3},
		],
		"vehicles": [
			{"id": &"veh_pupd_interceptor", "count": 1},
		],
		"passive_decay_locked": false,
	},
	3: {
		"stars": 3,
		"title": "HONOR CODE VIOLATION",
		"cooldown_sec": 45.0,
		"units": [
			{"id": &"enemy_hotbox_mortar", "count": 1},
			{"id": &"enemy_valkyrie_drone", "count": 2},
			{"id": &"enemy_star_stalker", "count": 1},
		],
		"vehicles": [],
		"passive_decay_locked": false,
	},
	4: {
		"stars": 4,
		"title": "DEAN'S HOLD",
		"cooldown_sec": 65.0,
		"units": [
			{"id": &"enemy_boiler_hound", "count": 2},
			{"id": &"enemy_valkyrie_drone", "count": 2},
		],
		"vehicles": [
			{"id": &"veh_boilermaker_special", "count": 1},
		],
		"passive_decay_locked": false,
	},
	5: {
		"stars": 5,
		"title": "EXPULSION PURGE",
		"cooldown_sec": 65.0,
		"units": [
			{"id": &"boss_pete_omega", "count": 1},
			{"id": &"enemy_boiler_hound", "count": 2},
			{"id": &"enemy_star_stalker", "count": 2},
		],
		"vehicles": [
			{"id": &"veh_boilermaker_special", "count": 1},
		],
		"passive_decay_locked": true,
	},
}

const ENEMY_SCENE_PATHS: Dictionary = {
	&"enemy_star_stalker": "res://entities/enemies/StarshipEnforcer.tscn",
	&"enemy_valkyrie_drone": "res://entities/enemies/PanopticonDrone.tscn",
	&"enemy_boiler_hound": "res://entities/enemies/HeavyQuadMech.tscn",
	&"enemy_hotbox_mortar": "res://entities/enemies/HotBoxMortar.tscn",
	&"boss_pete_omega": "res://entities/enemies/PeteOmegaBoss.tscn",
}

const VEHICLE_SCENE_PATHS: Dictionary = {
	&"veh_pupd_interceptor": "res://entities/vehicles/InterceptorEV.tscn",
	&"veh_boilermaker_special": "res://entities/vehicles/BoilermakerSpecial.tscn",
}

# ==============================================================================
# 2. Public Runtime Properties
# ==============================================================================
var cryo_fog_radius: float = CRYO_FOG_RADIUS
var curse_disabled: bool = false
var player_in_los: bool = false
var pete_omega_deployed: bool = false
var expulsion_purge_active: bool = false
var locomotive_vii_deployed: bool = false
var auto_spawn_pursuit_units: bool = true
var weapon_discharge_heat_suppressed: bool = false
var enforce_live_shot_witness: int = -1
var enforce_campaign_chamber_mode: int = -1

var heat_score: float:
	get:
		return get_heat_score()
	set(value):
		set_heat_score(value)

var heat_stars: int:
	get:
		return get_heat_stars()

# ==============================================================================
# 3. Internal State
# ==============================================================================
var _registered_callboxes: Array[Node3D] = []
var _active_enemies: Array[Node3D] = []
var _spawned_units: Array[Node3D] = []
var _scene_cache: Dictionary = {}

var _is_panopticon_tracking: bool = false
var _panopticon_lock_progress: float = 0.0
var _local_heat_score: float = 0.0
var _local_heat_stars: int = 0
var _last_synced_stars: int = 0

var _sim_clock_sec: float = 0.0
var _grass_violation_cooldown: float = 0.0
var _curse_broadcast_cooldown: float = 0.0
var _decay_hold_timer: float = 0.0
var _pursuit_spawn_cooldown: float = 0.0
var _weapon_acoustic_cooldown: float = 0.0
var _last_external_panopticon_heat_sec: float = -10.0
var _had_active_enemies_last_tick: bool = false
var _cached_crowd_mgr_ref: WeakRef = null

var _tracked_player_pos: Vector3 = SchemasScript.POS_BHEE_SPAWN
var _last_live_player_pos: Vector3 = Vector3(INF, INF, INF)
var _has_explicit_zone_override: bool = false
var _override_in_steam_tunnels: bool = false
var _override_in_cryo_fog: bool = false

var _enemy_emp_started_sec: Dictionary = {}
var _pending_stealth_kills: Array[Dictionary] = []
var _can_hijacked_vehicles: Dictionary = {}
var _stolen_vehicle_ids: Dictionary = {}
var _mission_catalog_script: Script = null
var _signals_connected: bool = false


# ==============================================================================
# 4. Lifecycle & Autoload Helpers
# ==============================================================================

func _ready() -> void:
	_connect_event_bus()
	var gs: GameStateScript = _game_state()
	if gs != null:
		_sync_local_heat_state(gs.heat_score, gs.heat_stars, false)


func _exit_tree() -> void:
	weapon_discharge_heat_suppressed = false
	_weapon_acoustic_cooldown = 0.0
	_had_active_enemies_last_tick = false
	_cached_crowd_mgr_ref = null
	_disconnect_event_bus()
	_despawn_director_units()


func _physics_process(delta: float) -> void:
	step_simulation(delta)


func _event_bus() -> EventBusScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus") as EventBusScript


func _game_state() -> GameStateScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState") as GameStateScript


func is_campaign_chamber_mode() -> bool:
	if enforce_campaign_chamber_mode >= 0:
		return enforce_campaign_chamber_mode > 0
	var gs: Node = _game_state()
	if not is_instance_valid(gs):
		return false
	var has_meta_gm: bool = gs.has_meta(&"game_mode")
	var gm: Variant = gs.get_meta(&"game_mode") if has_meta_gm else gs.get("game_mode")
	var is_gm_campaign: bool = (
		(gm is StringName and (gm as StringName) == &"campaign")
		or (gm is String and StringName((gm as String).strip_edges().to_lower()) == &"campaign")
	)
	if not is_gm_campaign:
		return false
	if has_meta_gm:
		return true
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree != null:
		if tree.get_first_node_in_group(&"campaign_world") != null or tree.get_first_node_in_group(&"campaign_chamber") != null:
			return true
		if tree.get_first_node_in_group(&"main_world") != null:
			return false
		var cur_mid_v: Variant = gs.get("current_mission_id")
		var cur_mid: String = String(cur_mid_v).strip_edges() if cur_mid_v != null else ""
		if cur_mid.to_upper().begins_with("L"):
			return true
		var cur_scene: Node = tree.current_scene
		if is_instance_valid(cur_scene):
			var sc_name: String = String(cur_scene.name)
			var sc_path: String = cur_scene.scene_file_path
			if sc_name.contains("Campaign") or sc_path.contains("CampaignWorld") or sc_path.contains("levels/stages/"):
				return true
			if (
				sc_name == "E2ERunner"
				or sc_name == "Tier5Runner"
				or sc_name == "SmokeTestRunner"
				or sc_name == "VisualCaptureHarness"
			):
				return false
	return true


func _connect_event_bus() -> void:
	if _signals_connected:
		return
	var bus: EventBusScript = _event_bus()
	if bus == null:
		return
	if not bus.heat_level_changed.is_connected(_on_heat_level_changed):
		bus.heat_level_changed.connect(_on_heat_level_changed)
	if not bus.weapon_fired.is_connected(_on_weapon_fired):
		bus.weapon_fired.connect(_on_weapon_fired)
	if not bus.enemy_eliminated.is_connected(_on_enemy_eliminated):
		bus.enemy_eliminated.connect(_on_enemy_eliminated)
	if not bus.hack_executed.is_connected(_on_hack_executed):
		bus.hack_executed.connect(_on_hack_executed)
	if not bus.vehicle_entered.is_connected(_on_vehicle_entered):
		bus.vehicle_entered.connect(_on_vehicle_entered)
	if not bus.mission_objective_updated.is_connected(_on_mission_objective_updated):
		bus.mission_objective_updated.connect(_on_mission_objective_updated)
	if not bus.ending_triggered.is_connected(_on_ending_triggered):
		bus.ending_triggered.connect(_on_ending_triggered)
	_signals_connected = true


func _disconnect_event_bus() -> void:
	var bus: EventBusScript = _event_bus()
	if bus != null:
		if bus.heat_level_changed.is_connected(_on_heat_level_changed):
			bus.heat_level_changed.disconnect(_on_heat_level_changed)
		if bus.weapon_fired.is_connected(_on_weapon_fired):
			bus.weapon_fired.disconnect(_on_weapon_fired)
		if bus.enemy_eliminated.is_connected(_on_enemy_eliminated):
			bus.enemy_eliminated.disconnect(_on_enemy_eliminated)
		if bus.hack_executed.is_connected(_on_hack_executed):
			bus.hack_executed.disconnect(_on_hack_executed)
		if bus.vehicle_entered.is_connected(_on_vehicle_entered):
			bus.vehicle_entered.disconnect(_on_vehicle_entered)
		if bus.mission_objective_updated.is_connected(_on_mission_objective_updated):
			bus.mission_objective_updated.disconnect(_on_mission_objective_updated)
		if bus.ending_triggered.is_connected(_on_ending_triggered):
			bus.ending_triggered.disconnect(_on_ending_triggered)
	_signals_connected = false


# ==============================================================================
# 5. Core Heat API (100% Preserved M1 Stubs + Extended Mutators)
# ==============================================================================

func add_heat(delta: float, reason: StringName = &"") -> void:
	if not is_finite(delta):
		return
	if delta > 0.0 and (reason == &"panopticon_lock" or reason == &"panopticon_tracking" or reason == &"panopticon"):
		if is_campaign_chamber_mode():
			return
		_last_external_panopticon_heat_sec = _sim_clock_sec
		# RF-blocking Steam Tunnels and 55m Cryo-Fog block Panopticon optical-lock Heat
		# (matching report_crime("panopticon_lock") and step_simulation()).
		if is_in_steam_tunnels() or is_in_cryo_fog():
			return
	var current: float = get_heat_score()
	if not is_finite(current):
		current = 0.0
	_apply_heat_score_internal(current + delta, false)
	if delta > 0.0:
		# Recent crime holds passive cooldown briefly so alarms/infractions register cleanly.
		_decay_hold_timer = maxf(_decay_hold_timer, CRIME_DECAY_GRACE_SEC)


func set_heat_score(score: float) -> void:
	_apply_heat_score_internal(score, true)


func _apply_heat_score_internal(score: float, clear_decay_hold: bool) -> void:
	if not is_finite(score):
		return
	var clamped: float = clampf(score, 0.0, HEAT_MAX)
	if clear_decay_hold:
		_decay_hold_timer = 0.0
	if clamped <= 0.001:
		_weapon_acoustic_cooldown = 0.0
	var gs: GameStateScript = _game_state()
	if gs != null:
		# GameState.set_heat_score() already emits EventBus.heat_level_changed ONCE.
		gs.set_heat_score(clamped)
		_sync_local_heat_state(gs.heat_score, gs.heat_stars, false)
	else:
		var stars: int = SchemasScript.heat_score_to_stars(clamped)
		_sync_local_heat_state(clamped, stars, false)


func set_heat(score: float) -> void:
	set_heat_score(score)


func clear_heat() -> void:
	_grass_violation_cooldown = 0.0
	_decay_hold_timer = 0.0
	_weapon_acoustic_cooldown = 0.0
	_had_active_enemies_last_tick = false
	_is_panopticon_tracking = false
	_panopticon_lock_progress = 0.0
	player_in_los = false
	_despawn_director_units()
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.panopticon_lock_progress = 0.0
		gs.set_heat_score(0.0)
		_sync_local_heat_state(gs.heat_score, gs.heat_stars, false)
	else:
		_sync_local_heat_state(0.0, 0, false)


func reset_heat() -> void:
	clear_heat()


func reduce_heat_stars(stars_to_remove: int = CALLBOX_STAR_REDUCTION) -> void:
	if stars_to_remove <= 0:
		return
	var current_stars: int = get_heat_stars()
	var target_stars: int = maxi(0, current_stars - stars_to_remove)
	var target_score: float = SchemasScript.HEAT_STAR_THRESHOLDS[target_stars]
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.set_heat_score(target_score)
		_sync_local_heat_state(gs.heat_score, gs.heat_stars, false)
	else:
		_sync_local_heat_state(target_score, target_stars, false)
	if target_stars > 0:
		_decay_hold_timer = CALLBOX_WIPE_DECAY_HOLD_SEC
	else:
		_grass_violation_cooldown = 0.0
		_despawn_director_units()


func get_heat_stars() -> int:
	var gs: GameStateScript = _game_state()
	if gs != null:
		return gs.heat_stars
	return _local_heat_stars


func get_heat_score() -> float:
	var gs: GameStateScript = _game_state()
	if gs != null:
		return gs.heat_score
	return _local_heat_score


func get_heat_tier_title(stars: int = -1) -> String:
	var resolved: int = get_heat_stars() if stars < 0 else stars
	return SchemasScript.heat_stars_to_title(resolved)


func reset_director() -> void:
	curse_disabled = false
	weapon_discharge_heat_suppressed = false
	enforce_live_shot_witness = -1
	enforce_campaign_chamber_mode = -1
	player_in_los = false
	pete_omega_deployed = false
	expulsion_purge_active = false
	locomotive_vii_deployed = false
	_grass_violation_cooldown = 0.0
	_curse_broadcast_cooldown = 0.0
	_decay_hold_timer = 0.0
	_pursuit_spawn_cooldown = 0.0
	_weapon_acoustic_cooldown = 0.0
	_last_external_panopticon_heat_sec = -10.0
	_had_active_enemies_last_tick = false
	_cached_crowd_mgr_ref = null
	_is_panopticon_tracking = false
	_panopticon_lock_progress = 0.0
	_has_explicit_zone_override = false
	_override_in_steam_tunnels = false
	_override_in_cryo_fog = false
	_last_live_player_pos = Vector3(INF, INF, INF)
	_tracked_player_pos = SchemasScript.POS_BHEE_SPAWN
	_enemy_emp_started_sec.clear()
	_pending_stealth_kills.clear()
	_can_hijacked_vehicles.clear()
	_stolen_vehicle_ids.clear()
	_last_synced_stars = 0
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.is_in_steam_tunnels = false
		gs.is_in_cryo_fog = false
		gs.panopticon_lock_progress = 0.0
		gs.set_mission_flag("curse_disabled", false)
	clear_heat()


func reset_state() -> void:
	reset_director()


func _sync_local_heat_state(score: float, stars: int, allow_spawn: bool) -> void:
	var prev_stars: int = _last_synced_stars
	_local_heat_score = clampf(score, 0.0, HEAT_MAX)
	_local_heat_stars = clampi(stars, 0, 5)
	_last_synced_stars = _local_heat_stars

	if _local_heat_stars >= 5:
		pete_omega_deployed = true
		expulsion_purge_active = true
		locomotive_vii_deployed = true
	elif _local_heat_stars >= 4:
		locomotive_vii_deployed = true
		pete_omega_deployed = false
		expulsion_purge_active = false
	else:
		locomotive_vii_deployed = false
		pete_omega_deployed = false
		expulsion_purge_active = false

	if _local_heat_score <= 0.001:
		_grass_violation_cooldown = 0.0
		_weapon_acoustic_cooldown = 0.0
		_despawn_director_units()
	elif allow_spawn and _local_heat_stars > prev_stars and auto_spawn_pursuit_units and not is_campaign_chamber_mode():
		_try_spawn_world_pursuit(_local_heat_stars)


# ==============================================================================
# 6. Crime Triggers, Grass Violation, Stealth Correlation & Curse Protocol
# ==============================================================================

func report_crime(crime_id: StringName, world_pos: Vector3 = Vector3.ZERO) -> bool:
	var key: String = String(crime_id).to_lower()
	match key:
		"shot_unsuppressed", "unsuppressed_shot", "weapon_discharge", "weapon_fired", "shot", "gunshot":
			return report_unsuppressed_shot(world_pos)
		"bot_kill", "bot_destroyed", "enemy_destroyed", "enemy_eliminated", "kill":
			return report_bot_kill(false, -1.0, world_pos)
		"stealth_short_circuit_kill", "stealth_bot_kill", "stealth_kill", "short_circuit_kill":
			return report_stealth_kill(true, 0.5)
		"vehicle_hijack", "hijack", "grand_theft":
			return report_vehicle_hijack(world_pos)
		"memorial_mall_grass", "grass_violation", "memorial_mall", "groundskeeping_violation":
			return report_grass_violation(world_pos, true)
		"panopticon_lock", "panopticon_tracking", "panopticon":
			if not world_pos.is_finite():
				return false
			if world_pos != Vector3.ZERO and (is_position_in_steam_tunnel(world_pos) or is_position_in_cryo_fog(world_pos)):
				return false
			if world_pos == Vector3.ZERO and (is_in_steam_tunnels() or is_in_cryo_fog()):
				return false
			add_heat(HEAT_PANOPTICON_PER_SEC, &"panopticon_lock")
			return true
		"bell_tower_curse", "curse_protocol", "curse":
			return trigger_curse_protocol(world_pos)
		_:
			return false


func set_weapon_discharge_heat_suppressed(suppressed: bool) -> void:
	weapon_discharge_heat_suppressed = suppressed


func report_unsuppressed_shot(world_pos: Vector3 = Vector3.ZERO) -> bool:
	if not world_pos.is_finite():
		return false
	if weapon_discharge_heat_suppressed:
		return false
	var suppressed: bool = false
	if world_pos != Vector3.ZERO:
		suppressed = is_position_in_steam_tunnel(world_pos) or is_position_in_cryo_fog(world_pos)
	else:
		suppressed = is_in_steam_tunnels() or is_in_cryo_fog()
	if suppressed:
		return false
	add_heat(HEAT_WEAPON_DISCHARGE, &"shot_unsuppressed")
	return true


func report_weapon_discharge(world_pos: Vector3 = Vector3.ZERO) -> bool:
	return report_unsuppressed_shot(world_pos)


func report_bot_kill(
	is_stealth_or_pos: Variant = false,
	kill_time_sec: float = -1.0,
	_world_pos: Vector3 = Vector3.ZERO
) -> bool:
	if is_stealth_or_pos is bool:
		var is_stealth: bool = is_stealth_or_pos as bool
		if is_stealth:
			if kill_time_sec < 0.0:
				return false
			if is_finite(kill_time_sec) and kill_time_sec <= STEALTH_SHORT_CIRCUIT_WINDOW_SEC:
				return false
	elif is_stealth_or_pos is Vector3:
		if not (is_stealth_or_pos as Vector3).is_finite():
			return false
	add_heat(HEAT_BOT_DESTROYED, &"bot_kill")
	return true


func report_bot_destroyed(
	is_stealth_or_pos: Variant = false,
	kill_time_sec: float = -1.0,
	world_pos: Vector3 = Vector3.ZERO
) -> bool:
	return report_bot_kill(is_stealth_or_pos, kill_time_sec, world_pos)


func has_witness_within_radius(world_pos: Vector3, radius_m: float = WITNESS_DETECTION_RADIUS_M) -> bool:
	if not world_pos.is_finite() or not is_finite(radius_m) or radius_m <= 0.0:
		return false
	if _is_panopticon_tracking:
		return true
	var radius_sq: float = radius_m * radius_m
	for enemy: Node3D in _active_enemies:
		if _is_alive_witness_node_near(enemy, world_pos, radius_sq):
			return true
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			for grp: StringName in [&"enemies", &"pursuit_vehicles", &"pedestrians", &"witnesses"]:
				for gnode: Node in tree.get_nodes_in_group(grp):
					if _is_alive_witness_node_near(gnode, world_pos, radius_sq):
						return true
			var crowd_mgr: Node = _find_crowd_manager(tree)
			if is_instance_valid(crowd_mgr):
				if crowd_mgr.has_method(&"has_witness_near"):
					if bool(crowd_mgr.call(&"has_witness_near", world_pos, radius_m)):
						return true
				else:
					var pos_v: Variant = crowd_mgr.get("_positions")
					if pos_v is PackedVector3Array:
						var p_arr: PackedVector3Array = pos_v as PackedVector3Array
						for p: Vector3 in p_arr:
							if p.is_finite() and p.distance_squared_to(world_pos) <= radius_sq:
								return true
	return false


func _should_require_shot_witness() -> bool:
	if enforce_live_shot_witness >= 0:
		return enforce_live_shot_witness > 0
	if DisplayServer.get_name() != "headless":
		return true
	return _find_playable_world_parent(_find_live_player()) != null


func _is_alive_witness_node_near(node: Node, world_pos: Vector3, radius_sq: float) -> bool:
	if not is_instance_valid(node) or not (node is Node3D):
		return false
	if node.has_method(&"is_alive") and not bool(node.call(&"is_alive")):
		return false
	var dead_v: Variant = node.get(&"is_dead")
	if dead_v is bool and (dead_v as bool):
		return false
	var n3d: Node3D = node as Node3D
	var npos: Vector3 = n3d.global_position if n3d.is_inside_tree() else n3d.position
	if not npos.is_finite():
		return false
	return npos.distance_squared_to(world_pos) <= radius_sq


func _find_crowd_manager(tree: SceneTree) -> Node:
	if _cached_crowd_mgr_ref != null:
		var cached_v: Variant = _cached_crowd_mgr_ref.get_ref()
		if is_instance_valid(cached_v) and cached_v is Node:
			var cached_n: Node = cached_v as Node
			if cached_n.is_inside_tree():
				return cached_n
		_cached_crowd_mgr_ref = null
	if tree == null:
		return null
	for grp: StringName in [&"pedestrian_crowd_manager", &"crowd_manager"]:
		var gnode: Node = tree.get_first_node_in_group(grp)
		if is_instance_valid(gnode):
			_cached_crowd_mgr_ref = weakref(gnode)
			return gnode
	var mw: Node = tree.get_first_node_in_group(&"main_world")
	if is_instance_valid(mw) and mw.has_method(&"get_crowd_manager"):
		var cm_v: Variant = mw.call(&"get_crowd_manager")
		if is_instance_valid(cm_v) and cm_v is Node:
			_cached_crowd_mgr_ref = weakref(cm_v)
			return cm_v as Node
	if is_instance_valid(tree.root):
		var found: Node = tree.root.find_child("PedestrianCrowdManager", true, false)
		if is_instance_valid(found):
			_cached_crowd_mgr_ref = weakref(found)
			return found
	return null


func report_stealth_kill(is_stealth_or_hack: Variant = true, kill_time_sec: float = 0.0) -> bool:
	var valid_stealth: bool = false
	if is_stealth_or_hack is bool:
		valid_stealth = is_stealth_or_hack as bool
	elif is_stealth_or_hack is StringName or is_stealth_or_hack is String:
		var s: String = String(is_stealth_or_hack).to_lower()
		valid_stealth = s.contains("short_circuit") or s.contains("stealth") or s.contains("emp")
	if valid_stealth and is_finite(kill_time_sec) and kill_time_sec >= 0.0 and kill_time_sec <= STEALTH_SHORT_CIRCUIT_WINDOW_SEC:
		return true
	add_heat(HEAT_BOT_DESTROYED, &"bot_kill")
	return false


func report_vehicle_hijack(world_pos: Vector3 = Vector3.ZERO) -> bool:
	if not world_pos.is_finite():
		return false
	add_heat(HEAT_VEHICLE_HIJACK, &"vehicle_hijack")
	return true


func is_on_memorial_mall_grass(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	return (
		world_pos.x >= MEMORIAL_MALL_MIN_X
		and world_pos.x <= MEMORIAL_MALL_MAX_X
		and world_pos.z >= MEMORIAL_MALL_MIN_Z
		and world_pos.z <= MEMORIAL_MALL_MAX_Z
		and world_pos.y >= MEMORIAL_MALL_MIN_Y
		and world_pos.y <= MEMORIAL_MALL_MAX_Y
	)


func is_in_memorial_mall_grass(world_pos: Vector3) -> bool:
	return is_on_memorial_mall_grass(world_pos)


func report_grass_violation(world_pos: Vector3 = Vector3.ZERO, in_vehicle: bool = true) -> bool:
	if not in_vehicle:
		return false
	if not world_pos.is_finite():
		return false
	# Preserve M1 0-arg stub semantics when world_pos == Vector3.ZERO; validate bounds otherwise.
	if world_pos != Vector3.ZERO and not is_on_memorial_mall_grass(world_pos):
		return false
	return _trigger_grass_infraction()


func check_memorial_mall_grass(world_pos: Vector3, in_vehicle: bool = true) -> bool:
	if not in_vehicle or not is_on_memorial_mall_grass(world_pos):
		return false
	return _trigger_grass_infraction()


func check_grass_violation(world_pos: Vector3, in_vehicle: bool = true) -> bool:
	return check_memorial_mall_grass(world_pos, in_vehicle)


func _trigger_grass_infraction() -> bool:
	if _grass_violation_cooldown > 0.0:
		return false
	_grass_violation_cooldown = GRASS_VIOLATION_COOLDOWN_SEC
	add_heat(HEAT_GRASS_VIOLATION, &"memorial_mall_grass")
	var bus: EventBusScript = _event_bus()
	if bus != null:
		# Drives both AudioSynthesizer vocoder AND ProfessorWittAdvisor witt_grass_violation.
		bus.aurelius_broadcast.emit("AURELIUS", VO_PA_AUR_12_TEXT, 3, 7.0)
	return true


func set_curse_disabled(disabled: bool) -> void:
	curse_disabled = disabled
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.set_mission_flag("curse_disabled", disabled)


func set_curse_enabled(enabled: bool) -> void:
	set_curse_disabled(not enabled)


func is_curse_disabled() -> bool:
	if is_campaign_chamber_mode():
		return true
	if curse_disabled:
		return true
	var gs: GameStateScript = _game_state()
	if gs != null:
		if bool(gs.get_mission_flag("curse_disabled", false)):
			return true
		if gs.ending_choice != &"":
			return true
		var mid: String = String(gs.current_mission_id)
		var is_m06: bool = (
			gs.current_mission_id == SchemasScript.MISSION_M06
			or mid == "M06"
			or mid.begins_with("M06_")
		)
		if is_m06 and gs.current_objective_index >= 2:
			return true
	return false


func trigger_curse_protocol(world_pos: Vector3 = Vector3.ZERO) -> bool:
	if not world_pos.is_finite():
		return false
	if is_curse_disabled():
		return false
	set_heat_score(HEAT_MAX)
	pete_omega_deployed = true
	expulsion_purge_active = true
	locomotive_vii_deployed = true
	if _curse_broadcast_cooldown <= 0.0:
		_curse_broadcast_cooldown = CURSE_BROADCAST_COOLDOWN_SEC
		var bus: EventBusScript = _event_bus()
		if bus != null:
			bus.aurelius_broadcast.emit("AURELIUS", VO_PA_AUR_18_TEXT, 3, 7.0)
	return true


func check_curse_protocol(target_or_pos: Variant) -> bool:
	if is_curse_disabled():
		return false
	var pos: Vector3 = Vector3.ZERO
	var has_pos: bool = false
	var body: CharacterBody3D = null
	if target_or_pos is Vector3:
		pos = target_or_pos as Vector3
		has_pos = true
	elif is_instance_valid(target_or_pos) and target_or_pos is Node3D:
		var n3d: Node3D = target_or_pos as Node3D
		pos = n3d.global_position if n3d.is_inside_tree() else n3d.position
		has_pos = true
		if n3d is CharacterBody3D:
			body = n3d as CharacterBody3D
	if not has_pos or not pos.is_finite():
		return false

	var dx: float = pos.x - SchemasScript.POS_BELL_TOWER.x
	var dz: float = pos.z - SchemasScript.POS_BELL_TOWER.z
	var horiz_dist: float = Vector2(dx, dz).length()
	if horiz_dist > BELL_TOWER_CURSE_RADIUS or pos.y < BELL_TOWER_CURSE_MIN_Y or pos.y > BELL_TOWER_CURSE_MAX_Y:
		return false

	if body != null:
		var push_dir: Vector3 = Vector3(dx, 0.0, dz)
		if push_dir.length_squared() < 1e-4:
			push_dir = Vector3(0.0, 0.0, 1.0)
		else:
			push_dir = push_dir.normalized()
		body.velocity += push_dir * 16.0 + Vector3(0.0, 4.5, 0.0)

	return trigger_curse_protocol(pos)


# ==============================================================================
# 7. Spatial Zone Predicates & Player Context
# ==============================================================================

func is_position_in_steam_tunnel(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	return world_pos.y < STEAM_TUNNEL_Y_THRESHOLD


func is_position_in_cryo_fog(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	if world_pos.y < CRYO_FOG_MIN_Y or world_pos.y > CRYO_FOG_MAX_Y:
		return false
	var rad: float = cryo_fog_radius if (is_finite(cryo_fog_radius) and cryo_fog_radius > 0.0) else CRYO_FOG_RADIUS
	var horiz: float = Vector2(world_pos.x - CRYO_FOG_CENTER.x, world_pos.z - CRYO_FOG_CENTER.z).length()
	return horiz <= rad


func is_rf_blocked(world_pos: Variant = null) -> bool:
	if world_pos is Vector3:
		return is_position_in_steam_tunnel(world_pos as Vector3)
	return is_in_steam_tunnels()


func is_in_steam_tunnels(world_pos: Variant = null) -> bool:
	if world_pos is Vector3:
		return is_position_in_steam_tunnel(world_pos as Vector3)
	_sync_live_player_zone()
	var gs: GameStateScript = _game_state()
	if gs != null:
		return gs.is_in_steam_tunnels
	return _override_in_steam_tunnels


func is_in_steam_tunnel(world_pos: Variant = null) -> bool:
	return is_in_steam_tunnels(world_pos)


func is_in_cryo_fog(world_pos: Variant = null) -> bool:
	if world_pos is Vector3:
		return is_position_in_cryo_fog(world_pos as Vector3)
	_sync_live_player_zone()
	var gs: GameStateScript = _game_state()
	if gs != null:
		return gs.is_in_cryo_fog
	return _override_in_cryo_fog


func set_player_position(world_pos: Vector3) -> void:
	if not world_pos.is_finite():
		return
	_tracked_player_pos = world_pos
	_has_explicit_zone_override = false
	var player: Node3D = _find_live_player()
	if player != null and player.global_position.is_finite():
		_last_live_player_pos = player.global_position
	else:
		_last_live_player_pos = Vector3(INF, INF, INF)
	var in_tunnel: bool = is_position_in_steam_tunnel(world_pos)
	var in_fog: bool = is_position_in_cryo_fog(world_pos)
	_override_in_steam_tunnels = in_tunnel
	_override_in_cryo_fog = in_fog
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.player_position = world_pos
		gs.is_in_steam_tunnels = in_tunnel
		gs.is_in_cryo_fog = in_fog


func update_player_position(world_pos: Vector3) -> void:
	set_player_position(world_pos)


func set_in_steam_tunnels(in_tunnels: bool) -> void:
	_has_explicit_zone_override = true
	_override_in_steam_tunnels = in_tunnels
	var player: Node3D = _find_live_player()
	if player != null and player.global_position.is_finite():
		_last_live_player_pos = player.global_position
	else:
		_last_live_player_pos = Vector3(INF, INF, INF)
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.is_in_steam_tunnels = in_tunnels


func set_in_steam_tunnel(in_tunnels: bool) -> void:
	set_in_steam_tunnels(in_tunnels)


func set_in_cryo_fog(in_fog: bool) -> void:
	_has_explicit_zone_override = true
	_override_in_cryo_fog = in_fog
	var player: Node3D = _find_live_player()
	if player != null and player.global_position.is_finite():
		_last_live_player_pos = player.global_position
	else:
		_last_live_player_pos = Vector3(INF, INF, INF)
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.is_in_cryo_fog = in_fog


func set_player_in_los(in_los: bool) -> void:
	player_in_los = in_los


func set_panopticon_los(in_los: bool) -> void:
	set_player_in_los(in_los)


func _sync_live_player_zone() -> void:
	var player: Node3D = _find_live_player()
	if player == null:
		return
	var pos: Vector3 = player.global_position
	if not pos.is_finite():
		return
	if not _last_live_player_pos.is_finite():
		_last_live_player_pos = pos
		if _has_explicit_zone_override:
			return
	elif pos.distance_squared_to(_last_live_player_pos) <= 1e-4:
		return
	else:
		_last_live_player_pos = pos
	_tracked_player_pos = pos
	_has_explicit_zone_override = false
	var in_tunnel: bool = is_position_in_steam_tunnel(pos)
	var in_fog: bool = is_position_in_cryo_fog(pos)
	_override_in_steam_tunnels = in_tunnel
	_override_in_cryo_fog = in_fog
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.player_position = pos
		gs.is_in_steam_tunnels = in_tunnel
		gs.is_in_cryo_fog = in_fog


# ==============================================================================
# 8. Deterministic Heat Decay & Simulation Loop
# ==============================================================================

func step_heat_decay(delta: float, pos_or_in_tunnel: Variant = null) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var score: float = get_heat_score()
	if not is_finite(score):
		_apply_heat_score_internal(0.0, false)
		return
	if score <= 0.0:
		return

	var in_tunnel: bool = false
	var in_fog: bool = false
	if pos_or_in_tunnel is Vector3:
		var p: Vector3 = pos_or_in_tunnel as Vector3
		if not p.is_finite():
			return
		in_tunnel = is_position_in_steam_tunnel(p)
		in_fog = is_position_in_cryo_fog(p)
	elif pos_or_in_tunnel is bool:
		in_tunnel = pos_or_in_tunnel as bool
		in_fog = false
	else:
		in_tunnel = is_in_steam_tunnels()
		in_fog = is_in_cryo_fog()

	var sheltered: bool = in_tunnel or in_fog
	if not sheltered and (player_in_los or (_is_panopticon_tracking and _panopticon_lock_progress > 0.0)):
		return

	var stars: int = SchemasScript.heat_score_to_stars(score)
	var decay_rate: float = 0.0
	if stars >= 5:
		# 5-star Expulsion Purge NEVER passively decays on open surface.
		if not sheltered:
			return
		if in_tunnel:
			decay_rate = FIVE_STAR_SHELTERED_DECAY_PER_SEC * STEAM_TUNNEL_DECAY_MULT
		else:
			decay_rate = FIVE_STAR_SHELTERED_DECAY_PER_SEC * CRYO_FOG_DECAY_MULT
	else:
		decay_rate = BASE_SURFACE_DECAY_PER_SEC
		if in_tunnel:
			decay_rate *= STEAM_TUNNEL_DECAY_MULT
		elif in_fog:
			decay_rate *= CRYO_FOG_DECAY_MULT

	var next_score: float = maxf(0.0, score - decay_rate * delta)
	_apply_heat_score_internal(next_score, false)


func tick_heat_decay(delta: float, pos_or_in_tunnel: Variant = null) -> void:
	step_heat_decay(delta, pos_or_in_tunnel)


func update_heat_decay(delta: float, pos_or_in_tunnel: Variant = null) -> void:
	step_heat_decay(delta, pos_or_in_tunnel)


func step_simulation(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)
	_step_enemy_emp_tracking()
	var live_player_for_los: Node3D = _find_live_player()
	if not _active_enemies.is_empty() and live_player_for_los != null:
		var any_enemy_los: bool = false
		for enemy: Node3D in _active_enemies:
			if not is_instance_valid(enemy):
				continue
			if enemy.has_method(&"is_alive") and not bool(enemy.call(&"is_alive")):
				continue
			var dead_v: Variant = enemy.get(&"is_dead")
			if dead_v is bool and (dead_v as bool):
				continue
			if enemy.has_method(&"has_current_target_los") and bool(enemy.call(&"has_current_target_los")):
				var ct_v: Variant = enemy.get(&"current_target")
				if is_instance_valid(ct_v) and ct_v is Node:
					if (ct_v as Node).is_in_group(&"player"):
						any_enemy_los = true
						break
		player_in_los = any_enemy_los
		_had_active_enemies_last_tick = true
	elif (_active_enemies.is_empty() or live_player_for_los == null) and _had_active_enemies_last_tick:
		player_in_los = false
		_had_active_enemies_last_tick = false

	_sim_clock_sec += dt

	if _grass_violation_cooldown > 0.0:
		_grass_violation_cooldown = maxf(0.0, _grass_violation_cooldown - dt)
	if _curse_broadcast_cooldown > 0.0:
		_curse_broadcast_cooldown = maxf(0.0, _curse_broadcast_cooldown - dt)
	if _pursuit_spawn_cooldown > 0.0:
		_pursuit_spawn_cooldown = maxf(0.0, _pursuit_spawn_cooldown - dt)
	if _weapon_acoustic_cooldown > 0.0:
		_weapon_acoustic_cooldown = maxf(0.0, _weapon_acoustic_cooldown - dt)

	_prune_expired_stealth_kills()
	_sync_live_player_zone()

	var campaign_lockout: bool = is_campaign_chamber_mode()
	if campaign_lockout and not _spawned_units.is_empty():
		_despawn_director_units()

	var in_tunnel: bool = is_in_steam_tunnels()
	var in_fog: bool = is_in_cryo_fog()

	# Panopticon locked tracking accumulates +90 Heat/sec when not RF-blocked/fogged
	# (skips if an external PanopticonEyeController already fed panopticon_lock heat this tick).
	if (
		not campaign_lockout
		and _is_panopticon_tracking
		and _panopticon_lock_progress >= 1.0
		and not in_tunnel
		and not in_fog
		and (_sim_clock_sec - _last_external_panopticon_heat_sec) > 0.05
	):
		var cur_heat: float = get_heat_score()
		if not is_finite(cur_heat):
			cur_heat = 0.0
		_apply_heat_score_internal(cur_heat + HEAT_PANOPTICON_PER_SEC * dt, false)

	# Passive vehicle-on-Memorial-Mall-grass detection when driving in live world.
	var gs: GameStateScript = _game_state()
	if not campaign_lockout and gs != null and gs.is_in_vehicle:
		var live_player: Node3D = _find_live_player()
		if live_player != null and live_player.global_position.is_finite():
			check_memorial_mall_grass(live_player.global_position, true)

	if _decay_hold_timer > 0.0:
		_decay_hold_timer = maxf(0.0, _decay_hold_timer - dt)
	else:
		step_heat_decay(dt)


# ==============================================================================
# 9. Registry, Panopticon Lock & Escalating Pursuit Queries / Dynamic Spawning
# ==============================================================================

func register_callbox(callbox_node: Node3D) -> void:
	if callbox_node != null and not _registered_callboxes.has(callbox_node):
		_registered_callboxes.append(callbox_node)


func unregister_callbox(callbox_node: Node3D) -> void:
	_registered_callboxes.erase(callbox_node)


func get_registered_callboxes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node: Node3D in _registered_callboxes:
		if is_instance_valid(node):
			out.append(node)
	_registered_callboxes = out
	return out.duplicate()


func register_active_enemy(enemy_node: Node3D) -> void:
	if enemy_node != null and not _active_enemies.has(enemy_node):
		_active_enemies.append(enemy_node)


func unregister_active_enemy(enemy_node: Node3D) -> void:
	if enemy_node != null and is_instance_valid(enemy_node):
		var iid: int = enemy_node.get_instance_id()
		var dead_v: Variant = enemy_node.get(&"is_dead")
		var emp_v: Variant = enemy_node.get(&"emp_stun_timer")
		var is_dead_flag: bool = (dead_v is bool) and (dead_v as bool)
		var emp_remaining: float = float(emp_v) if (emp_v is float or emp_v is int) else 0.0
		if is_dead_flag and is_finite(emp_remaining) and emp_remaining > 0.0:
			var start_sec: float = float(_enemy_emp_started_sec.get(iid, _sim_clock_sec))
			var elapsed: float = maxf(0.0, _sim_clock_sec - start_sec)
			if elapsed <= STEALTH_SHORT_CIRCUIT_WINDOW_SEC:
				var etype_v: Variant = enemy_node.get(&"enemy_type")
				var etype: StringName = etype_v as StringName if etype_v is StringName else StringName(str(etype_v))
				var pos: Vector3 = enemy_node.global_position if enemy_node.is_inside_tree() else enemy_node.position
				if not pos.is_finite():
					pos = Vector3.ZERO
				_pending_stealth_kills.append({
					"enemy_type": etype,
					"pos": pos,
					"expire_sec": _sim_clock_sec + 0.5,
				})
		_enemy_emp_started_sec.erase(iid)
	_active_enemies.erase(enemy_node)


func get_active_enemy_count() -> int:
	var alive: Array[Node3D] = []
	for node: Node3D in _active_enemies:
		if is_instance_valid(node):
			alive.append(node)
	_active_enemies = alive
	return alive.size()


func set_panopticon_lock(is_tracking: bool, lock_progress: float) -> void:
	if not is_finite(lock_progress):
		return
	_is_panopticon_tracking = is_tracking
	_panopticon_lock_progress = clampf(lock_progress, 0.0, 1.0)
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.panopticon_lock_progress = _panopticon_lock_progress
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.panopticon_lock_changed.emit(_is_panopticon_tracking, _panopticon_lock_progress)


func get_pursuit_composition(stars: int = -1) -> Dictionary:
	var resolved: int = get_heat_stars() if stars < 0 else stars
	var clamped: int = clampi(resolved, 0, 5)
	var spec: Dictionary = PURSUIT_COMPOSITIONS.get(clamped, PURSUIT_COMPOSITIONS[0])
	return spec.duplicate(true)


func get_active_response_tier() -> Dictionary:
	return get_pursuit_composition(get_heat_stars())


func get_active_response_units(stars: int = -1) -> Array[StringName]:
	var comp: Dictionary = get_pursuit_composition(stars)
	var out: Array[StringName] = []
	var units_raw: Variant = comp.get("units", [])
	if units_raw is Array:
		for entry_v: Variant in (units_raw as Array):
			if entry_v is Dictionary:
				var eid: StringName = StringName(str((entry_v as Dictionary).get("id", "")))
				if eid != &"" and not out.has(eid):
					out.append(eid)
	var vehs_raw: Variant = comp.get("vehicles", [])
	if vehs_raw is Array:
		for ventry_v: Variant in (vehs_raw as Array):
			if ventry_v is Dictionary:
				var vid: StringName = StringName(str((ventry_v as Dictionary).get("id", "")))
				if vid != &"" and not out.has(vid):
					out.append(vid)
	return out


func get_spawned_units() -> Array[Node3D]:
	var alive: Array[Node3D] = []
	for u: Node3D in _spawned_units:
		if is_instance_valid(u):
			alive.append(u)
	_spawned_units = alive
	return alive.duplicate()


func get_pursuit_spawn_cooldown() -> float:
	return _pursuit_spawn_cooldown


func spawn_pursuit_wave(
	stars: int = -1,
	spawn_parent: Node3D = null,
	center_pos: Vector3 = Vector3.ZERO
) -> Array[Node3D]:
	var newly_spawned: Array[Node3D] = []
	if is_campaign_chamber_mode():
		return newly_spawned
	var resolved_stars: int = clampi(get_heat_stars() if stars < 0 else stars, 0, 5)
	if resolved_stars <= 0:
		return newly_spawned

	var parent_node: Node3D = spawn_parent
	var origin: Vector3 = center_pos
	if parent_node == null:
		var player: Node3D = _find_live_player()
		if player == null:
			return newly_spawned
		parent_node = _find_playable_world_parent(player)
		if parent_node == null:
			return newly_spawned
		origin = player.global_position
	if not is_instance_valid(parent_node) or not origin.is_finite():
		return newly_spawned

	var current_units: Array[Node3D] = get_spawned_units()
	var budget: int = maxi(0, MAX_DIRECTOR_SPAWNED_UNITS - current_units.size())
	if budget <= 0:
		return newly_spawned

	var comp: Dictionary = get_pursuit_composition(resolved_stars)
	var spawn_idx: int = 0

	var units_raw: Variant = comp.get("units", [])
	if units_raw is Array:
		for entry_v: Variant in (units_raw as Array):
			if budget <= 0:
				break
			if not (entry_v is Dictionary):
				continue
			var entry: Dictionary = entry_v as Dictionary
			var unit_id: StringName = StringName(str(entry.get("id", "")))
			var target_count: int = int(entry.get("count", 0))
			var existing: int = _count_spawned_of_id(unit_id)
			var to_spawn: int = mini(budget, maxi(0, target_count - existing))
			for _k: int in range(to_spawn):
				var node: Node3D = _instantiate_dynamic_unit(
					unit_id,
					ENEMY_SCENE_PATHS,
					parent_node,
					_compute_safe_spawn_position(origin, spawn_idx, false),
					origin
				)
				spawn_idx += 1
				if node != null:
					newly_spawned.append(node)
					budget -= 1

	var vehs_raw: Variant = comp.get("vehicles", [])
	if vehs_raw is Array:
		for ventry_v: Variant in (vehs_raw as Array):
			if budget <= 0:
				break
			if not (ventry_v is Dictionary):
				continue
			var ventry: Dictionary = ventry_v as Dictionary
			var veh_id: StringName = StringName(str(ventry.get("id", "")))
			var vtarget_count: int = int(ventry.get("count", 0))
			var vexisting: int = _count_spawned_of_id(veh_id)
			var vto_spawn: int = mini(budget, maxi(0, vtarget_count - vexisting))
			for _vk: int in range(vto_spawn):
				var vnode: Node3D = _instantiate_dynamic_unit(
					veh_id,
					VEHICLE_SCENE_PATHS,
					parent_node,
					_compute_safe_spawn_position(origin, spawn_idx, true),
					origin
				)
				spawn_idx += 1
				if vnode != null:
					vnode.add_to_group(&"pursuit_vehicles")
					newly_spawned.append(vnode)
					budget -= 1

	return newly_spawned


func broadcast_pa(broadcast_id: StringName, priority: int = 2) -> bool:
	if broadcast_id == &"":
		return false
	var line_text: String = _resolve_pa_text(broadcast_id)
	if line_text.is_empty():
		return false
	var duration_sec: float = clampf(3.5 + float(line_text.length()) * 0.032, 4.5, 9.0)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.aurelius_broadcast.emit("AURELIUS", line_text, clampi(priority, 0, 5), duration_sec)
		return true
	return false


func play_pa_broadcast(broadcast_id: StringName, priority: int = 2) -> bool:
	return broadcast_pa(broadcast_id, priority)


# ==============================================================================
# 10. EventBus Signal Handlers
# ==============================================================================

func _on_heat_level_changed(stars: int, score: float) -> void:
	if not is_finite(score):
		return
	_sync_local_heat_state(score, stars, true)


func _on_weapon_fired(
	_weapon_id: StringName,
	muzzle_pos: Vector3,
	_ammo_in_mag: int,
	_reserve: int
) -> void:
	if is_campaign_chamber_mode():
		return
	if _weapon_acoustic_cooldown > 0.0:
		return
	if _should_require_shot_witness() and muzzle_pos.is_finite() and not has_witness_within_radius(muzzle_pos, WITNESS_DETECTION_RADIUS_M):
		return
	if report_unsuppressed_shot(muzzle_pos):
		_weapon_acoustic_cooldown = WEAPON_ACOUSTIC_DEBOUNCE_SEC


func _on_enemy_eliminated(
	enemy_type: StringName,
	world_pos: Vector3,
	_bounty_credits: int
) -> void:
	if is_campaign_chamber_mode():
		return
	_prune_expired_stealth_kills()
	for i: int in range(_pending_stealth_kills.size()):
		var rec: Dictionary = _pending_stealth_kills[i]
		var rec_type: StringName = rec.get("enemy_type", &"") as StringName
		var rec_pos: Vector3 = rec.get("pos", Vector3.ZERO) as Vector3
		var type_match: bool = (rec_type == enemy_type) or (rec_type == &"")
		var pos_match: bool = world_pos.is_finite() and rec_pos.is_finite() and rec_pos.distance_squared_to(world_pos) <= 6.25
		if (type_match and pos_match) or (not world_pos.is_finite() and type_match):
			_pending_stealth_kills.remove_at(i)
			return
	add_heat(HEAT_BOT_DESTROYED, &"bot_kill")


func _on_hack_executed(target_node: Node3D, hack_action: StringName) -> void:
	if target_node == null or not is_instance_valid(target_node):
		return
	var iid: int = target_node.get_instance_id()
	if hack_action == SchemasScript.HACK_CAN_HIJACK:
		_can_hijacked_vehicles[iid] = _sim_clock_sec + 30.0
	elif hack_action == SchemasScript.HACK_SHORT_CIRCUIT:
		if not _enemy_emp_started_sec.has(iid):
			_enemy_emp_started_sec[iid] = _sim_clock_sec


func _on_vehicle_entered(vehicle: Node3D, _vehicle_spec_id: StringName) -> void:
	if is_campaign_chamber_mode():
		return
	if vehicle == null or not is_instance_valid(vehicle):
		return
	var vid: int = vehicle.get_instance_id()
	if _stolen_vehicle_ids.has(vid):
		return
	var was_can_hijacked: bool = _can_hijacked_vehicles.has(vid) and float(_can_hijacked_vehicles[vid]) >= _sim_clock_sec
	var is_locked_v: Variant = vehicle.get(&"is_locked")
	var unlock_t_v: Variant = vehicle.get(&"_hijack_unlock_timer")
	var is_locked_flag: bool = (is_locked_v is bool) and (is_locked_v as bool)
	var unlock_timer: float = float(unlock_t_v) if (unlock_t_v is float or unlock_t_v is int) else 0.0
	var is_pursuit: bool = (
		vehicle.is_in_group(&"pursuit_vehicles")
		or bool(vehicle.get_meta(&"is_autonomous_traffic", false))
		or bool(vehicle.get_meta(&"is_pursuit_unit", false))
	)
	if was_can_hijacked or is_locked_flag or (is_finite(unlock_timer) and unlock_timer > 0.0) or is_pursuit:
		_stolen_vehicle_ids[vid] = true
		_can_hijacked_vehicles.erase(vid)
		var pos: Vector3 = vehicle.global_position if vehicle.is_inside_tree() else Vector3.ZERO
		report_vehicle_hijack(pos)


func _on_mission_objective_updated(
	mission_id: StringName,
	step_index: int,
	objective_text: String,
	_waypoint: Vector3
) -> void:
	var mid: String = String(mission_id)
	var is_m06: bool = (
		mission_id == SchemasScript.MISSION_M06
		or mid == "M06"
		or mid.begins_with("M06_")
	)
	if not is_m06:
		return
	var lower: String = objective_text.to_lower()
	if step_index >= 2 or lower.contains("descend") or lower.contains("nexus") or lower.contains("anvil"):
		set_curse_disabled(true)


func _on_ending_triggered(_ending_id: StringName) -> void:
	set_curse_disabled(true)


# ==============================================================================
# 11. Internal Helpers (EMP Correlation, Dynamic Spawning, PA Lookup)
# ==============================================================================

func _step_enemy_emp_tracking() -> void:
	var alive: Array[Node3D] = []
	for node: Node3D in _active_enemies:
		if not is_instance_valid(node):
			continue
		alive.append(node)
		var iid: int = node.get_instance_id()
		var emp_v: Variant = node.get(&"emp_stun_timer")
		var emp_t: float = float(emp_v) if (emp_v is float or emp_v is int) else 0.0
		if is_finite(emp_t) and emp_t > 0.0:
			if not _enemy_emp_started_sec.has(iid):
				_enemy_emp_started_sec[iid] = _sim_clock_sec
		else:
			_enemy_emp_started_sec.erase(iid)
	_active_enemies = alive


func _prune_expired_stealth_kills() -> void:
	var i: int = _pending_stealth_kills.size() - 1
	while i >= 0:
		var rec: Dictionary = _pending_stealth_kills[i]
		if float(rec.get("expire_sec", 0.0)) < _sim_clock_sec:
			_pending_stealth_kills.remove_at(i)
		i -= 1


func _find_live_player() -> Node3D:
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var p: Node = tree.get_first_node_in_group(&"player")
	if is_instance_valid(p) and p is Node3D and p.is_inside_tree():
		return p as Node3D
	return null


func _find_playable_world_parent(player: Node3D) -> Node3D:
	if player == null or not is_instance_valid(player):
		return null
	var cur: Node = player.get_parent()
	while cur != null:
		if cur is Node3D:
			if (
				cur.name == &"MainWorld"
				or cur.has_method(&"get_player")
				or cur.is_in_group(&"playable_world")
			):
				return cur as Node3D
		cur = cur.get_parent()
	return null


func _try_spawn_world_pursuit(stars: int) -> void:
	if is_campaign_chamber_mode():
		return
	if stars <= 0 or _pursuit_spawn_cooldown > 0.0:
		return
	var player: Node3D = _find_live_player()
	if player == null:
		return
	var world_parent: Node3D = _find_playable_world_parent(player)
	if world_parent == null:
		return
	var comp_v: Variant = PURSUIT_COMPOSITIONS.get(clampi(stars, 1, 5), {})
	var comp: Dictionary = comp_v as Dictionary if comp_v is Dictionary else {}
	_pursuit_spawn_cooldown = maxf(22.0, float(comp.get("cooldown_sec", 22.0)))
	spawn_pursuit_wave(stars, world_parent, player.global_position)


func _count_spawned_of_id(unit_id: StringName) -> int:
	var count: int = 0
	for u: Node3D in _spawned_units:
		if is_instance_valid(u) and StringName(str(u.get_meta(&"director_unit_id", ""))) == unit_id:
			count += 1
	return count


func _load_dynamic_scene(path: String) -> PackedScene:
	if path.is_empty():
		return null
	if _scene_cache.has(path):
		return _scene_cache[path] as PackedScene
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
	if res is PackedScene:
		var packed: PackedScene = res as PackedScene
		_scene_cache[path] = packed
		return packed
	return null


func _instantiate_dynamic_unit(
	unit_id: StringName,
	path_table: Dictionary,
	parent_node: Node3D,
	spawn_pos: Vector3,
	target_origin: Vector3 = Vector3.ZERO
) -> Node3D:
	if not path_table.has(unit_id):
		return null
	var scene_path: String = str(path_table[unit_id])
	var packed: PackedScene = _load_dynamic_scene(scene_path)
	if packed == null:
		return null
	var inst: Node = packed.instantiate()
	if not (inst is Node3D):
		inst.free()
		return null
	var unit: Node3D = inst as Node3D
	unit.set_meta(&"director_unit_id", unit_id)
	unit.set_meta(&"is_pursuit_unit", true)
	parent_node.add_child(unit)
	unit.global_position = spawn_pos
	if (
		path_table == ENEMY_SCENE_PATHS
		and "patrol_waypoints" in unit
		and bool(unit.get("use_gravity"))
		and not bool(unit.get("is_boss"))
	):
		var to_spawn := Vector3(spawn_pos.x - target_origin.x, 0.0, spawn_pos.z - target_origin.z)
		var dir_to_spawn: Vector3 = (
			to_spawn.normalized()
			if to_spawn.length_squared() > 1e-4
			else Vector3(1.0, 0.0, 0.0)
		)
		var approach_pos := Vector3(
			target_origin.x + dir_to_spawn.x * 14.0,
			spawn_pos.y,
			target_origin.z + dir_to_spawn.z * 14.0
		)
		var existing_wp: Variant = unit.get("patrol_waypoints")
		if existing_wp is PackedVector3Array or existing_wp == null:
			unit.set("patrol_waypoints", PackedVector3Array([spawn_pos, approach_pos]))
		elif existing_wp is Array:
			var wp_arr: Array[Vector3] = [spawn_pos, approach_pos]
			unit.set("patrol_waypoints", wp_arr)
	_spawned_units.append(unit)
	return unit


func _get_pursuit_spawn_clamp_xz() -> float:
	return maxf(360.0, float(SchemasScript.CAMPUS_HALF_EXTENT_M) - 40.0)


func _enforce_spawn_xz_bounds(
	sx: float,
	sz: float,
	origin_xz: Vector2,
	clamp_xz: float
) -> Vector2:
	var pt := Vector2(
		clampf(sx, -clamp_xz, clamp_xz),
		clampf(sz, -clamp_xz, clamp_xz)
	)
	var pushed_from_tower: bool = false
	if pt.length() < 16.0:
		pt = pt.normalized() * 18.0 if pt.length_squared() > 1e-4 else Vector2(18.0, 0.0)
		pushed_from_tower = true
	if pt.distance_to(origin_xz) < PURSUIT_SPAWN_MIN_RADIUS:
		var away: Vector2 = pt - origin_xz
		var base_dir: Vector2 = away.normalized() if away.length_squared() > 1e-4 else (
			origin_xz.normalized() if origin_xz.length_squared() > 1e-4 else Vector2(1.0, 0.0)
		)
		for rot_step: int in range(8):
			var ang: float = float(rot_step) * (TAU / 8.0)
			var dir: Vector2 = base_dir.rotated(ang)
			var cand := Vector2(
				clampf(origin_xz.x + dir.x * PURSUIT_SPAWN_MIN_RADIUS, -clamp_xz, clamp_xz),
				clampf(origin_xz.y + dir.y * PURSUIT_SPAWN_MIN_RADIUS, -clamp_xz, clamp_xz)
			)
			if cand.length() >= 16.0 and cand.distance_to(origin_xz) >= PURSUIT_SPAWN_MIN_RADIUS - 0.05:
				return cand
		if pushed_from_tower:
			pt = Vector2(
				clampf(origin_xz.x + base_dir.x * PURSUIT_SPAWN_MIN_RADIUS, -clamp_xz, clamp_xz),
				clampf(origin_xz.y + base_dir.y * PURSUIT_SPAWN_MIN_RADIUS, -clamp_xz, clamp_xz)
			)
	return pt


func _is_corridor_ray_clear(
	space_state: PhysicsDirectSpaceState3D,
	from_pt: Vector3,
	to_pt: Vector3
) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 0x01)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	return space_state.intersect_ray(q).is_empty()


func _compute_safe_spawn_position(origin: Vector3, index: int, is_vehicle: bool) -> Vector3:
	var clamp_xz: float = _get_pursuit_spawn_clamp_xz()
	PURSUIT_SPAWN_CLAMP_XZ = clamp_xz
	var origin_xz := Vector2(origin.x, origin.z)
	var base_angle: float = float(index) * 1.178097 + 0.45
	var base_radius: float = (
		58.0
		if is_vehicle
		else lerpf(PURSUIT_SPAWN_MIN_RADIUS, PURSUIT_SPAWN_MAX_RADIUS, float(index % 4) / 3.0)
	)
	var is_subterranean: bool = origin.y < STEAM_TUNNEL_Y_THRESHOLD and not is_vehicle
	var fallback_xz: Vector2 = _enforce_spawn_xz_bounds(
		origin.x + cos(base_angle) * base_radius,
		origin.z + sin(base_angle) * base_radius,
		origin_xz,
		clamp_xz
	)
	if is_subterranean:
		return Vector3(fallback_xz.x, origin.y, fallback_xz.y)

	var space_state: PhysicsDirectSpaceState3D = _get_surface_space_state()
	if space_state == null:
		return Vector3(fallback_xz.x, 0.25, fallback_xz.y)

	var live_player: Node3D = _find_live_player()
	var has_player_fwd: bool = false
	var player_fwd_xz := Vector2.ZERO
	if is_instance_valid(live_player):
		var fwd3: Vector3 = -live_player.global_transform.basis.z
		var fwd2 := Vector2(fwd3.x, fwd3.z)
		if fwd2.is_finite() and fwd2.length_squared() > 1e-4:
			player_fwd_xz = fwd2.normalized()
			has_player_fwd = true

	var footprint_pad: float = 2.4 if is_vehicle else 0.9
	var has_best: bool = false
	var best_score: float = -INF
	var best_pos := Vector3(fallback_xz.x, 0.25, fallback_xz.y)

	for attempt: int in range(16):
		var angle_offset: float = float(attempt % 8) * (TAU / 8.0) + (0.392699 if attempt >= 8 else 0.0)
		var radius_offset: float = 0.0
		if attempt >= 12:
			radius_offset = -6.0
		elif attempt >= 8:
			radius_offset = 10.0
		var radius: float = clampf(base_radius + radius_offset, PURSUIT_SPAWN_MIN_RADIUS, PURSUIT_SPAWN_MAX_RADIUS)
		var angle: float = base_angle + angle_offset
		var cand_xz: Vector2 = _enforce_spawn_xz_bounds(
			origin.x + cos(angle) * radius,
			origin.z + sin(angle) * radius,
			origin_xz,
			clamp_xz
		)
		var sx: float = cand_xz.x
		var sz: float = cand_xz.y

		var ground_y: float = _probe_open_surface_spawn_y(space_state, sx, sz, footprint_pad)
		if not is_finite(ground_y):
			continue

		var to_cand_xz := Vector2(sx - origin.x, sz - origin.z)
		var horiz_dist: float = to_cand_xz.length()

		var los_query := PhysicsRayQueryParameters3D.create(
			origin + Vector3(0.0, 1.5, 0.0),
			Vector3(sx, ground_y + 1.5, sz),
			0x01
		)
		los_query.collide_with_areas = false
		los_query.collide_with_bodies = true
		var los_hit: Dictionary = space_state.intersect_ray(los_query)
		var is_occluded: bool = not los_hit.is_empty()

		var score: float = 0.0
		if is_occluded:
			score += 100.0

		var corridor_origin := Vector3(sx, ground_y + 1.2, sz)
		var ns_clear: bool = (
			_is_corridor_ray_clear(space_state, corridor_origin, corridor_origin + Vector3(0.0, 0.0, -16.0))
			and _is_corridor_ray_clear(space_state, corridor_origin, corridor_origin + Vector3(0.0, 0.0, 16.0))
		)
		var ew_clear: bool = (
			_is_corridor_ray_clear(space_state, corridor_origin, corridor_origin + Vector3(-16.0, 0.0, 0.0))
			and _is_corridor_ray_clear(space_state, corridor_origin, corridor_origin + Vector3(16.0, 0.0, 0.0))
		)
		if ns_clear or ew_clear:
			score += 60.0 if horiz_dist >= 55.0 else 30.0

		if horiz_dist >= 55.0:
			score += 20.0

		if not is_occluded and has_player_fwd and to_cand_xz.length_squared() > 1e-4:
			var dir_to_cand: Vector2 = to_cand_xz.normalized()
			if player_fwd_xz.dot(dir_to_cand) > 0.3:
				score -= 45.0

		for existing_u: Node3D in _spawned_units:
			if is_instance_valid(existing_u):
				var eu_pos: Vector3 = existing_u.global_position if existing_u.is_inside_tree() else existing_u.position
				if eu_pos.is_finite() and Vector2(eu_pos.x - sx, eu_pos.z - sz).length_squared() < 16.0:
					score -= 25.0
					break

		if not has_best or score > best_score:
			has_best = true
			best_score = score
			best_pos = Vector3(sx, ground_y + 0.25, sz)

	if has_best:
		return best_pos
	return Vector3(fallback_xz.x, 0.25, fallback_xz.y)


func _get_surface_space_state() -> PhysicsDirectSpaceState3D:
	var live_player: Node3D = _find_live_player()
	if is_instance_valid(live_player) and live_player.is_inside_tree():
		var w3d: World3D = live_player.get_world_3d()
		if w3d != null:
			return w3d.direct_space_state
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null and is_instance_valid(tree.root):
			var w3d: World3D = tree.root.get_world_3d()
			if w3d != null:
				return w3d.direct_space_state
	return null


func _probe_open_surface_spawn_y(
	space_state: PhysicsDirectSpaceState3D,
	sx: float,
	sz: float,
	footprint_pad: float
) -> float:
	# Downward clearance raycast: reject candidates hitting roofs, building walls, or canopies above y=1.5m.
	var center_query := PhysicsRayQueryParameters3D.create(
		Vector3(sx, 48.0, sz),
		Vector3(sx, -2.0, sz),
		0x01
	)
	center_query.collide_with_areas = false
	center_query.collide_with_bodies = true
	var center_hit: Dictionary = space_state.intersect_ray(center_query)
	if center_hit.is_empty():
		return NAN
	var hit_pos: Vector3 = center_hit.get("position", Vector3(0.0, 999.0, 0.0)) as Vector3
	if not hit_pos.is_finite() or hit_pos.y > 1.5 or hit_pos.y < -0.5:
		return NAN

	var offsets: Array[Vector2] = [
		Vector2(footprint_pad, 0.0),
		Vector2(-footprint_pad, 0.0),
		Vector2(0.0, footprint_pad),
		Vector2(0.0, -footprint_pad),
	]
	for off: Vector2 in offsets:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(sx + off.x, 48.0, sz + off.y),
			Vector3(sx + off.x, -2.0, sz + off.y),
			0x01
		)
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var h: Dictionary = space_state.intersect_ray(q)
		if h.is_empty():
			return NAN
		var hp: Vector3 = h.get("position", Vector3(0.0, 999.0, 0.0)) as Vector3
		if not hp.is_finite() or hp.y > 1.5 or hp.y < -0.5:
			return NAN

	return hit_pos.y


func _despawn_director_units() -> void:
	for u: Node3D in _spawned_units:
		if is_instance_valid(u):
			u.queue_free()
	_spawned_units.clear()


func _resolve_pa_text(broadcast_id: StringName) -> String:
	if _mission_catalog_script == null and ResourceLoader.exists("res://missions/MissionCatalog.gd"):
		var loaded: Resource = ResourceLoader.load("res://missions/MissionCatalog.gd")
		if loaded is Script:
			_mission_catalog_script = loaded as Script
	if _mission_catalog_script != null and _mission_catalog_script.has_method(&"get_pa_broadcast"):
		var entry: Variant = _mission_catalog_script.call(&"get_pa_broadcast", broadcast_id)
		if entry is Dictionary:
			var txt: String = str((entry as Dictionary).get("text", (entry as Dictionary).get("line_text", "")))
			if not txt.is_empty():
				return txt
	if _BUILTIN_PA_LINES.has(broadcast_id):
		return str(_BUILTIN_PA_LINES[broadcast_id])
	return "AURELIUS PA [%s]: Campus directive active." % String(broadcast_id)
