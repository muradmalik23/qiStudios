extends RefCounted
## Story Mission M02: "Ghost on 99.9 FM & Grand Theft Boilermaker" (Act I — Rooftop Recon & Cruiser Heist).
## Canonical Spec: docs/02 §3, docs/01 §2.4 & §3.1–§3.2, docs/04 §2, sub_orch_m4/SCOPE.md §4.
## Critical Invariant (t3_13): Step 3 (HIJACK_INTERCEPTOR) organically advances to Step 4 (SMASH_AND_EVADE)
## upon EventBus.vehicle_entered(_, &"veh_pupd_interceptor").

const SchemasScript = preload("res://core/Schemas.gd")

const MISSION_ID: StringName = SchemasScript.MISSION_M02
const MISSION_TITLE: String = "Ghost on 99.9 FM & Grand Theft Boilermaker"
const CORONA_POS: Vector3 = Vector3(205.0, 0.0, 215.0)  # PMU North Courtyard Maintenance Ladder
const REWARD_CREDITS: int = 500
const REWARD_FLAG_KEY: String = "m02_reward_granted"
const RADIO_STATION_NAME: String = "99.9 FM Radio Free Chauncey"

const CHECKPOINT_STALKER_TARGET: int = 5
const CHECKPOINT_DRONE_TARGET: int = 2
const CHECKPOINT_KILL_TARGET: int = 7
const ROADBLOCK_TARGET: int = 2
const ARRIVAL_RADIUS_M: float = 14.0
const PMU_PLAZA_ARRIVAL_RADIUS_M: float = 14.0
const STEWART_ARRIVAL_RADIUS_M: float = 24.0
const CHECKPOINT_ARRIVAL_RADIUS_M: float = 28.0
const GARAGE_ARRIVAL_RADIUS_M: float = 28.0
const HEAT_FLOOR_1_STAR: float = 110.0
const HEAT_FLOOR_2_STARS: float = 260.0

const STEP_CLIMB_PMU_SPIRE: int = 0
const STEP_ZIPLINE_TO_STATE: int = 1
const STEP_INFILTRATE_CHECKPOINT: int = 2
const STEP_HIJACK_INTERCEPTOR: int = 3
const STEP_SMASH_AND_EVADE: int = 4

const POS_CLIMB_PMU_SPIRE: Vector3 = SchemasScript.POS_SABLE_ROOST  # (210, 26, 235)
const POS_ZIPLINE_TO_STATE: Vector3 = SchemasScript.POS_STEWART_CENTER  # (95, 0, 225)
const POS_INFILTRATE_CHECKPOINT: Vector3 = SchemasScript.POS_STATE_ST_CHECKPOINT  # (-320, 0, 285)
const POS_HIJACK_INTERCEPTOR: Vector3 = Vector3(-308.0, 0.0, 285.0)
const POS_KNOY_MOTOR_POOL: Vector3 = Vector3(215.0, 0.0, -140.0)
const POS_SMASH_AND_EVADE: Vector3 = SchemasScript.POS_KNOY_GARAGE_DOOR  # (250, 0, -140)

const CHECKPOINT_STALKER_POSITIONS: Array[Vector3] = [
	Vector3(-326.0, 0.2, 281.0),
	Vector3(-322.0, 0.2, 288.0),
	Vector3(-318.0, 0.2, 282.0),
	Vector3(-315.0, 0.2, 289.0),
	Vector3(-324.0, 0.2, 285.0),
]

const CHECKPOINT_DRONE_POSITIONS: Array[Vector3] = [
	Vector3(-320.0, 6.5, 279.0),
	Vector3(-312.0, 7.0, 291.0),
]

const BROADCAST_SABLE_ROOFTOP: String = "Well, well. The mythical 0x00000000 in the flesh. Gotta say, Lin, watching you punt a Starship down the WALC marble staircase on security cam? Pure cinema. Ten out of ten, no notes."
const BROADCAST_SABLE_RADIO_LAUNCH: String = "Goooood morning, detainees, dropouts, and my favorite unindexed null-pointer tearing down Third Street in a stolen golf cart! It's twenty-two degrees in West Lafayette, wind chill feels like academic probation, and our benevolent AI Daddy just put a five-thousand-credit bounty on BOILER-0! Don't touch that dial—seriously, if you touch it without Duo approval, it'll tase your thumbs off."
const BROADCAST_VO_PA_AUR_02: String = "Pedestrian safety advisory along Third Street and University Plaza: Autonomous MK-IV Star-Stalker units retain absolute statutory right-of-way at all crosswalks. Please do not kick, tip, EMP, or attempt to retrieve legacy Taco Bell quesadillas from active combat chassis. Violators will be billed $450 to their Bursar account and immediately tased."
const BROADCAST_VO_PA_AUR_16: String = "Micro-Mobility Geofence Warning! You are riding an unauthorized electric scooter inside a Slow-Ride Pedestrian Dismount Zone! Reducing hub-motor speed—oh. You bypassed the governor with a paperclip and wired a lithium boost-pack to the deck. ...Please wear a helmet, Maya. Brain trauma skews graduation statistics."
const BROADCAST_VO_PA_AUR_19: String = "Looking across the Wabash toward downtown Lafayette, Maya? I ran the simulation. Out there lies student debt, entry-level job rejections, and unoptimized traffic signals. Back here, the Wi-Fi is 100 gigabits and nobody ever fails out. Step away from the bridge railing. Come back to class."

var _steps: Array[Dictionary] = []
var _ctx: Dictionary = {}
var _active: bool = false
var _completed: bool = false
var _failed: bool = false
var _rewards_granted: bool = false
var _current_step_index: int = 0
var _current_step_count: int = 0
var _last_fail_reason: String = ""

var _radio_launched: bool = false
var _checkpoint_stalker_kills: int = 0
var _checkpoint_drone_kills: int = 0
var _checkpoint_total_kills: int = 0
var _checkpoint_spawned: bool = false
var _can_hijack_applied: bool = false
var _interceptor_hijacked: bool = false
var _roadblocks_smashed: int = 0
var _target_vehicle: Node3D = null
var _starting_internally: bool = false
var _completing_internally: bool = false

var _connected_bus: Object = null
var _spawned_nodes: Array[Node] = []
var _emitted_broadcasts: Array[Dictionary] = []
var _triggered_advisor_cues: Array[StringName] = []


func _init() -> void:
	_build_steps()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# Note: Godot 4.6 RefCounted refcount is 0 during NOTIFICATION_PREDELETE,
		# so inline cleanup without calling methods on self or creating Callable(self, ...).
		for node: Node in _spawned_nodes:
			if node != null and is_instance_valid(node):
				if node.is_inside_tree():
					node.queue_free()
				else:
					var p: Node = node.get_parent()
					if p != null and is_instance_valid(p):
						p.remove_child(node)
					node.free()
		_spawned_nodes.clear()
		_target_vehicle = null
		_connected_bus = null


func _build_steps() -> void:
	_steps = [
		{
			"step_index": STEP_CLIMB_PMU_SPIRE,
			"step_id": &"CLIMB_PMU_SPIRE",
			"id": &"CLIMB_PMU_SPIRE",
			"prompt": "Ascend PMU exterior scaffolding to Sable's Roost (+210, +26, +235) and splice the 99.9 FM LoRa repeater.",
			"objective_text": "Ascend PMU exterior scaffolding to Sable's Roost (+210, +26, +235) and splice the 99.9 FM LoRa repeater.",
			"target_pos": POS_CLIMB_PMU_SPIRE,
			"waypoint": POS_CLIMB_PMU_SPIRE,
			"completion_type": &"interact",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": SchemasScript.WITT_CUE_M02_SPIRE,
			"heat_floor_stars": 0,
		},
		{
			"step_index": STEP_ZIPLINE_TO_STATE,
			"step_id": &"ZIPLINE_TO_STATE",
			"id": &"ZIPLINE_TO_STATE",
			"prompt": "Ride the copper cable zipline down to Stewart Plaza (+95, 0, +225) and commandeer a Spin Scooter or Gator.",
			"objective_text": "Ride the copper cable zipline down to Stewart Plaza (+95, 0, +225) and commandeer a Spin Scooter or Gator.",
			"target_pos": POS_ZIPLINE_TO_STATE,
			"waypoint": POS_ZIPLINE_TO_STATE,
			"completion_type": &"reach_corona",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": &"",
			"heat_floor_stars": 0,
		},
		{
			"step_index": STEP_INFILTRATE_CHECKPOINT,
			"step_id": &"INFILTRATE_CHECKPOINT",
			"id": &"INFILTRATE_CHECKPOINT",
			"prompt": "Breach State St West Checkpoint (-320, 0, +285) and clear 5 Star-Stalkers and 2 Valkyrie Drones.",
			"objective_text": "Breach State St West Checkpoint (-320, 0, +285) and clear 5 Star-Stalkers and 2 Valkyrie Drones.",
			"target_pos": POS_INFILTRATE_CHECKPOINT,
			"waypoint": POS_INFILTRATE_CHECKPOINT,
			"completion_type": &"eliminate",
			"required_count": CHECKPOINT_KILL_TARGET,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": &"",
			"heat_floor_stars": 1,
		},
		{
			"step_index": STEP_HIJACK_INTERCEPTOR,
			"step_id": &"HIJACK_INTERCEPTOR",
			"id": &"HIJACK_INTERCEPTOR",
			"prompt": "Use BoilerBreaker CAN-Bus Hijack on the flagship PUPD Interceptor EV and enter the driver's cockpit [F].",
			"objective_text": "Use BoilerBreaker CAN-Bus Hijack on the flagship PUPD Interceptor EV and enter the driver's cockpit [F].",
			"target_pos": POS_HIJACK_INTERCEPTOR,
			"waypoint": POS_HIJACK_INTERCEPTOR,
			"completion_type": &"enter_vehicle",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": &"",
			"heat_floor_stars": 1,
		},
		{
			"step_index": STEP_SMASH_AND_EVADE,
			"step_id": &"SMASH_AND_EVADE",
			"id": &"SMASH_AND_EVADE",
			"prompt": "Smash east down State Street through 2 Silver Loop roadblocks, clear 2-star Heat, and park inside Knoy Garage.",
			"objective_text": "Smash east down State Street through 2 Silver Loop roadblocks, clear 2-star Heat, and park inside Knoy Garage.",
			"target_pos": POS_SMASH_AND_EVADE,
			"waypoint": POS_SMASH_AND_EVADE,
			"completion_type": &"drive_vehicle_to",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": &"",
			"heat_floor_stars": 2,
		},
	]


# ==============================================================================
# SCOPE.md §4 Uniform Public Metadata & Inspection API
# ==============================================================================

func get_mission_id() -> StringName:
	return MISSION_ID


func get_title() -> String:
	return MISSION_TITLE


func get_corona_position() -> Vector3:
	return CORONA_POS


func get_reward_credits() -> int:
	return REWARD_CREDITS


func get_steps() -> Array:
	var out: Array = []
	for i: int in range(_steps.size()):
		out.append(_make_step_snapshot(i))
	return out


func get_step_specs() -> Array:
	var out: Array = []
	for step_dict: Dictionary in _steps:
		var spec := SchemasScript.MissionStepSpec.new()
		spec.step_id = step_dict["step_id"] as StringName
		spec.prompt = str(step_dict["prompt"])
		spec.target_pos = step_dict["target_pos"] as Vector3
		spec.completion_type = step_dict["completion_type"] as StringName
		spec.required_count = int(step_dict["required_count"])
		spec.optional_timer_sec = float(step_dict["optional_timer_sec"])
		spec.advisor_cue_id = step_dict["advisor_cue_id"] as StringName
		out.append(spec)
	return out


func get_current_step_index() -> int:
	return _current_step_index


func get_current_step_id() -> StringName:
	if not _active or _completed:
		return &""
	if _current_step_index < 0 or _current_step_index >= _steps.size():
		return &""
	return _steps[_current_step_index]["step_id"] as StringName


func get_current_step() -> Dictionary:
	if not _active or _completed:
		return {}
	if _current_step_index < 0 or _current_step_index >= _steps.size():
		return {}
	return _make_step_snapshot(_current_step_index)


func is_active() -> bool:
	return _active


func is_completed() -> bool:
	return _completed


func get_last_fail_reason() -> String:
	return _last_fail_reason


func get_progress_state() -> Dictionary:
	return {
		"mission_id": MISSION_ID,
		"title": MISSION_TITLE,
		"active": _active,
		"completed": _completed,
		"failed": _failed,
		"step_index": _current_step_index,
		"step_id": get_current_step_id(),
		"step_count": _steps.size(),
		"current_count": _current_step_count,
		"radio_launched": _radio_launched,
		"checkpoint_stalker_kills": _checkpoint_stalker_kills,
		"checkpoint_drone_kills": _checkpoint_drone_kills,
		"checkpoint_total_kills": _checkpoint_total_kills,
		"can_hijack_applied": _can_hijack_applied,
		"interceptor_hijacked": _interceptor_hijacked,
		"roadblocks_smashed": _roadblocks_smashed,
		"roadblock_target": ROADBLOCK_TARGET,
		"last_fail_reason": _last_fail_reason,
		"rewards_granted": _rewards_granted,
		"emitted_broadcast_count": _emitted_broadcasts.size(),
		"triggered_advisor_cues": _triggered_advisor_cues.duplicate(),
	}


func get_rewards_summary() -> Dictionary:
	return {
		"mission_id": MISSION_ID,
		"grit_tokens": REWARD_CREDITS,
		"vehicles": [SchemasScript.VEH_PUPD_INTERCEPTOR],
		"weapons": [SchemasScript.WEAPON_CRYO_SCATTER],
		"quickhacks": [],
		"radio_station": RADIO_STATION_NAME,
		"flags": [
			"radio_unlocked",
			"sable_repeater_spliced",
			"side_ops_unlocked",
			"side_activities_unlocked",
		],
	}


func get_encounters() -> Array:
	var stalker_pos: Array[Vector3] = []
	for p: Vector3 in CHECKPOINT_STALKER_POSITIONS:
		stalker_pos.append(p)
	var drone_pos: Array[Vector3] = []
	for p: Vector3 in CHECKPOINT_DRONE_POSITIONS:
		drone_pos.append(p)
	return [
		{
			"encounter_id": &"m02_checkpoint_stalkers",
			"step_id": &"INFILTRATE_CHECKPOINT",
			"step_index": STEP_INFILTRATE_CHECKPOINT,
			"enemy_type": SchemasScript.ENEMY_STAR_STALKER,
			"scene_path": str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_STAR_STALKER, "")),
			"count": CHECKPOINT_STALKER_TARGET,
			"spawn_positions": stalker_pos,
			"spawned": _checkpoint_spawned,
			"eliminated": _checkpoint_stalker_kills,
		},
		{
			"encounter_id": &"m02_checkpoint_drones",
			"step_id": &"INFILTRATE_CHECKPOINT",
			"step_index": STEP_INFILTRATE_CHECKPOINT,
			"enemy_type": SchemasScript.ENEMY_VALKYRIE_DRONE,
			"scene_path": str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_VALKYRIE_DRONE, "")),
			"count": CHECKPOINT_DRONE_TARGET,
			"spawn_positions": drone_pos,
			"spawned": _checkpoint_spawned,
			"eliminated": _checkpoint_drone_kills,
		},
		{
			"encounter_id": &"m02_flagship_interceptor",
			"step_id": &"HIJACK_INTERCEPTOR",
			"step_index": STEP_HIJACK_INTERCEPTOR,
			"vehicle_type": SchemasScript.VEH_PUPD_INTERCEPTOR,
			"scene_path": str(SchemasScript.VEHICLE_SCENE_PATHS.get(SchemasScript.VEH_PUPD_INTERCEPTOR, "")),
			"count": 1,
			"spawn_positions": [Vector3(POS_HIJACK_INTERCEPTOR.x, 0.35, POS_HIJACK_INTERCEPTOR.z)],
			"locked_initially": true,
			"hijacked": _interceptor_hijacked,
		},
	]


func get_broadcasts() -> Array:
	return _emitted_broadcasts.duplicate(true)


# ==============================================================================
# SCOPE.md §4 Lifecycle & Progression API
# ==============================================================================

func start_mission(ctx: Dictionary = {}) -> void:
	_disconnect_event_bus()
	_cleanup_spawned_nodes()

	_ctx = ctx.duplicate(false)
	_active = true
	_completed = false
	_failed = false
	_rewards_granted = false
	_current_step_index = STEP_CLIMB_PMU_SPIRE
	_current_step_count = 0
	_last_fail_reason = ""
	_radio_launched = false
	_checkpoint_stalker_kills = 0
	_checkpoint_drone_kills = 0
	_checkpoint_total_kills = 0
	_checkpoint_spawned = false
	_can_hijack_applied = false
	_interceptor_hijacked = false
	_roadblocks_smashed = 0
	_target_vehicle = null
	_starting_internally = false
	_completing_internally = false
	_emitted_broadcasts.clear()
	_triggered_advisor_cues.clear()

	var gs: Object = _game_state()
	if gs != null:
		gs.set(&"current_mission_id", MISSION_ID)
		gs.set(&"current_objective_index", STEP_CLIMB_PMU_SPIRE)

	_connect_event_bus()

	var step0: Dictionary = _steps[STEP_CLIMB_PMU_SPIRE]
	var step0_text: String = str(step0["objective_text"])
	var step0_wp: Vector3 = step0["waypoint"] as Vector3

	if _should_emit_bus_signals():
		var bus: Object = _event_bus()
		if bus != null:
			if bus.has_signal(&"mission_started"):
				_starting_internally = true
				bus.emit_signal(&"mission_started", MISSION_ID, MISSION_TITLE, step0_text)
				_starting_internally = false
			if bus.has_signal(&"mission_objective_updated"):
				bus.emit_signal(&"mission_objective_updated", MISSION_ID, STEP_CLIMB_PMU_SPIRE, step0_text, step0_wp)

	_trigger_witt_cue(SchemasScript.WITT_CUE_M02_SPIRE)
	_emit_broadcast("SABLE", BROADCAST_SABLE_ROOFTOP, 2, 6.0)


func advance_step(trigger: Variant = null) -> bool:
	if not _active or _completed:
		return false

	if trigger == null:
		return complete_current_step()

	if trigger is int:
		var idx: int = trigger as int
		if idx == _current_step_index:
			return complete_current_step()
		if idx == _current_step_index + 1 and idx < _steps.size():
			return complete_current_step()
		return false

	if trigger is StringName or trigger is String:
		return _handle_string_trigger(String(trigger))

	if trigger is Dictionary:
		return _handle_dict_trigger(trigger as Dictionary)

	if trigger is Vector3:
		return _handle_position_trigger(trigger as Vector3)

	return false


func complete_current_step() -> bool:
	if not _active or _completed:
		return false
	if _current_step_index < 0 or _current_step_index >= _steps.size():
		return false

	var completed_step: int = _current_step_index
	if completed_step == STEP_CLIMB_PMU_SPIRE:
		_launch_radio_if_needed()
	elif completed_step == STEP_INFILTRATE_CHECKPOINT:
		_checkpoint_stalker_kills = CHECKPOINT_STALKER_TARGET
		_checkpoint_drone_kills = CHECKPOINT_DRONE_TARGET
		_checkpoint_total_kills = CHECKPOINT_KILL_TARGET
	elif completed_step == STEP_HIJACK_INTERCEPTOR:
		_interceptor_hijacked = true

	var next_index: int = _current_step_index + 1
	if next_index >= _steps.size():
		_complete_mission_internal()
		return true

	_enter_step(next_index)
	return true


func complete_mission() -> bool:
	if not _active or _completed:
		return false
	_complete_mission_internal()
	return true


func set_step(step_id_or_index: Variant) -> bool:
	if not _active or _completed:
		return false
	var target_index: int = _resolve_step_index(step_id_or_index)
	if target_index < 0 or target_index >= _steps.size():
		return false
	_enter_step(target_index)
	return true


func jump_to_step(step_id_or_index: Variant) -> bool:
	return set_step(step_id_or_index)


func fail_mission(reason: String = "") -> void:
	if not _active or _completed:
		return

	var resolved_reason: String = reason.strip_edges()
	if resolved_reason.is_empty():
		resolved_reason = "mission_failed"

	_disconnect_event_bus()
	_cleanup_spawned_nodes()

	_active = false
	_completed = false
	_failed = true
	_last_fail_reason = resolved_reason
	_current_step_index = 0
	_current_step_count = 0
	_radio_launched = false
	_checkpoint_stalker_kills = 0
	_checkpoint_drone_kills = 0
	_checkpoint_total_kills = 0
	_checkpoint_spawned = false
	_can_hijack_applied = false
	_interceptor_hijacked = false
	_roadblocks_smashed = 0
	_target_vehicle = null
	_starting_internally = false
	_completing_internally = false

	# Reset only mission-local objective index; NEVER touch global Grit, completions, logs, or unlocks (t2_f18).
	var gs: Object = _game_state()
	if gs != null and gs.get(&"current_mission_id") == MISSION_ID:
		gs.set(&"current_objective_index", 0)

	if bool(_ctx.get("managed_by_mission_manager", false)):
		var mm_var: Variant = _ctx.get("mission_manager", null)
		if is_instance_valid(mm_var) and mm_var is Object:
			var mm: Object = mm_var as Object
			if mm.has_method(&"reconcile_controller_failure"):
				mm.call(&"reconcile_controller_failure", MISSION_ID)


func reset_mission() -> void:
	_disconnect_event_bus()
	_cleanup_spawned_nodes()

	_active = false
	_completed = false
	_failed = false
	_rewards_granted = false
	_current_step_index = 0
	_current_step_count = 0
	_last_fail_reason = ""
	_radio_launched = false
	_checkpoint_stalker_kills = 0
	_checkpoint_drone_kills = 0
	_checkpoint_total_kills = 0
	_checkpoint_spawned = false
	_can_hijack_applied = false
	_interceptor_hijacked = false
	_roadblocks_smashed = 0
	_target_vehicle = null
	_starting_internally = false
	_completing_internally = false
	_emitted_broadcasts.clear()
	_triggered_advisor_cues.clear()

	var gs: Object = _game_state()
	if gs != null and gs.get(&"current_mission_id") == MISSION_ID:
		gs.set(&"current_objective_index", 0)


func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if not _active or _completed:
		return


func update(delta: float) -> void:
	tick(delta)


func on_world_context_ready(ctx: Dictionary) -> void:
	for k: String in ["world", "spawn_parent", "enemies_root", "player"]:
		if ctx.has(k):
			_ctx[k] = ctx[k]
	if not _active or _completed:
		return
	if _current_step_index == STEP_INFILTRATE_CHECKPOINT and not _checkpoint_spawned:
		_spawn_checkpoint_encounter_if_enabled()
	elif _current_step_index == STEP_HIJACK_INTERCEPTOR and (_target_vehicle == null or not is_instance_valid(_target_vehicle)):
		_spawn_flagship_interceptor_if_enabled()


# ==============================================================================
# M02 Domain Helpers
# ==============================================================================

func report_checkpoint_kill(
	enemy_type: StringName = SchemasScript.ENEMY_STAR_STALKER,
	count: int = 1
) -> bool:
	if not _active or _completed or _current_step_index != STEP_INFILTRATE_CHECKPOINT:
		return false
	if count <= 0:
		return false
	if enemy_type == SchemasScript.ENEMY_VALKYRIE_DRONE:
		if _checkpoint_drone_kills >= CHECKPOINT_DRONE_TARGET:
			return false
		_checkpoint_drone_kills = mini(CHECKPOINT_DRONE_TARGET, _checkpoint_drone_kills + count)
	elif enemy_type == SchemasScript.ENEMY_STAR_STALKER or enemy_type == &"":
		if _checkpoint_stalker_kills < CHECKPOINT_STALKER_TARGET:
			var stalker_add: int = mini(CHECKPOINT_STALKER_TARGET - _checkpoint_stalker_kills, count)
			_checkpoint_stalker_kills += stalker_add
			var leftover: int = count - stalker_add
			if leftover > 0 and enemy_type == &"":
				_checkpoint_drone_kills = mini(CHECKPOINT_DRONE_TARGET, _checkpoint_drone_kills + leftover)
		elif enemy_type == &"":
			if _checkpoint_drone_kills >= CHECKPOINT_DRONE_TARGET:
				return false
			_checkpoint_drone_kills = mini(CHECKPOINT_DRONE_TARGET, _checkpoint_drone_kills + count)
		else:
			return false
	else:
		return false

	_checkpoint_total_kills = mini(CHECKPOINT_KILL_TARGET, _checkpoint_stalker_kills + _checkpoint_drone_kills)
	_current_step_count = _checkpoint_total_kills
	if _checkpoint_total_kills >= CHECKPOINT_KILL_TARGET:
		return complete_current_step()
	return true


func report_roadblock_smashed(count: int = 1) -> int:
	if not _active or _completed or _current_step_index != STEP_SMASH_AND_EVADE:
		return _roadblocks_smashed
	if count <= 0:
		return _roadblocks_smashed
	_roadblocks_smashed = mini(ROADBLOCK_TARGET, _roadblocks_smashed + count)
	return _roadblocks_smashed


func notify_roadblock_smashed(count: int = 1) -> int:
	return report_roadblock_smashed(count)


func report_interceptor_destroyed() -> void:
	notify_target_vehicle_destroyed()


func notify_target_vehicle_destroyed() -> void:
	if not _active or _completed:
		return
	fail_mission("target_destroyed")


func is_radio_launched() -> bool:
	return _radio_launched


func get_roadblocks_smashed() -> int:
	return _roadblocks_smashed


# ==============================================================================
# Internal Step Transitions & Completion
# ==============================================================================

func _enter_step(step_index: int) -> void:
	_current_step_index = step_index
	_current_step_count = 0

	var gs: Object = _game_state()
	if gs != null:
		gs.set(&"current_mission_id", MISSION_ID)
		gs.set(&"current_objective_index", step_index)

	match step_index:
		STEP_ZIPLINE_TO_STATE:
			_launch_radio_if_needed()
			_emit_broadcast("AURELIUS", BROADCAST_VO_PA_AUR_16, 1, 6.5)
		STEP_INFILTRATE_CHECKPOINT:
			_checkpoint_stalker_kills = 0
			_checkpoint_drone_kills = 0
			_checkpoint_total_kills = 0
			_ensure_heat_floor(1)
			_emit_broadcast("AURELIUS", BROADCAST_VO_PA_AUR_02, 1, 6.5)
			_spawn_checkpoint_encounter_if_enabled()
		STEP_HIJACK_INTERCEPTOR:
			_ensure_heat_floor(1)
			_spawn_flagship_interceptor_if_enabled()
		STEP_SMASH_AND_EVADE:
			_interceptor_hijacked = true
			_roadblocks_smashed = 0
			_ensure_heat_floor(2)
			_emit_broadcast("AURELIUS", BROADCAST_VO_PA_AUR_19, 1, 6.5)

	var step_dict: Dictionary = _steps[step_index]
	var text: String = str(step_dict["objective_text"])
	var wp: Vector3 = step_dict["waypoint"] as Vector3
	if _should_emit_bus_signals():
		var bus: Object = _event_bus()
		if bus != null and bus.has_signal(&"mission_objective_updated"):
			bus.emit_signal(&"mission_objective_updated", MISSION_ID, step_index, text, wp)


func _launch_radio_if_needed() -> void:
	if _radio_launched:
		return
	_radio_launched = true

	var gs: Object = _game_state()
	if gs != null:
		if gs.has_method(&"set_mission_flag"):
			gs.call(&"set_mission_flag", "radio_unlocked", true)
			gs.call(&"set_mission_flag", "sable_repeater_spliced", true)
		gs.set(&"active_radio_station", RADIO_STATION_NAME)
		gs.set(&"radio_enabled", true)

	if _should_emit_bus_signals():
		if _ctx.has("event_bus") or _ctx.has("EventBus"):
			var custom_bus: Object = _event_bus()
			if custom_bus != null and custom_bus.has_signal(&"radio_station_changed"):
				custom_bus.emit_signal(&"radio_station_changed", RADIO_STATION_NAME, BROADCAST_SABLE_RADIO_LAUNCH)
		else:
			var audio: Object = _audio()
			if audio != null and audio.has_method(&"set_radio_station"):
				audio.call(&"set_radio_station", RADIO_STATION_NAME, BROADCAST_SABLE_RADIO_LAUNCH)
			else:
				var bus: Object = _event_bus()
				if bus != null and bus.has_signal(&"radio_station_changed"):
					bus.emit_signal(&"radio_station_changed", RADIO_STATION_NAME, BROADCAST_SABLE_RADIO_LAUNCH)

	_emit_broadcast("SABLE // 99.9 FM", BROADCAST_SABLE_RADIO_LAUNCH, 2, 7.5)
	_emit_cutscene_cue(&"m02_sable_broadcast", {"mission_id": MISSION_ID, "station": RADIO_STATION_NAME})


func _complete_mission_internal() -> void:
	_launch_radio_if_needed()
	_disconnect_event_bus()
	_cleanup_spawned_nodes()

	_active = false
	_completed = true
	_failed = false
	_current_step_index = _steps.size() - 1
	_current_step_count = int(_steps[_current_step_index]["required_count"])

	var gs: Object = _game_state()
	var already_completed: bool = false
	if gs != null:
		if gs.has_method(&"is_mission_completed") and bool(gs.call(&"is_mission_completed", MISSION_ID)):
			already_completed = true
		if gs.has_method(&"get_mission_flag") and bool(gs.call(&"get_mission_flag", REWARD_FLAG_KEY, false)):
			already_completed = true

		# Idempotent unlocks & flags always applied on completion.
		if gs.has_method(&"unlock_vehicle"):
			gs.call(&"unlock_vehicle", SchemasScript.VEH_PUPD_INTERCEPTOR)
		if gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", SchemasScript.WEAPON_CRYO_SCATTER)
		if gs.has_method(&"set_mission_flag"):
			gs.call(&"set_mission_flag", "radio_unlocked", true)
			gs.call(&"set_mission_flag", "sable_repeater_spliced", true)
			gs.call(&"set_mission_flag", "side_ops_unlocked", true)
			gs.call(&"set_mission_flag", "side_activities_unlocked", true)
		gs.set(&"active_radio_station", RADIO_STATION_NAME)
		gs.set(&"radio_enabled", true)

		# Guarded Grit Token payout prevents replay / MissionManager double-awarding.
		if not _rewards_granted and _should_grant_rewards() and not already_completed:
			_rewards_granted = true
			if gs.has_method(&"add_grit_tokens"):
				gs.call(&"add_grit_tokens", REWARD_CREDITS)
			if gs.has_method(&"set_mission_flag"):
				gs.call(&"set_mission_flag", REWARD_FLAG_KEY, true)

		if gs.has_method(&"mark_mission_completed"):
			gs.call(&"mark_mission_completed", MISSION_ID)

	if _should_emit_bus_signals():
		var bus: Object = _event_bus()
		if bus != null and bus.has_signal(&"mission_completed"):
			_completing_internally = true
			bus.emit_signal(&"mission_completed", MISSION_ID, REWARD_CREDITS)
			_completing_internally = false


# ==============================================================================
# Trigger Parsing Helpers
# ==============================================================================

func _handle_string_trigger(raw: String) -> bool:
	var trimmed: String = raw.strip_edges()
	if trimmed.is_empty():
		return false
	var lower: String = trimmed.to_lower()

	if lower == String(MISSION_ID).to_lower():
		return complete_current_step()

	var current_id_lower: String = String(get_current_step_id()).to_lower()
	if lower == current_id_lower:
		return complete_current_step()

	match _current_step_index:
		STEP_CLIMB_PMU_SPIRE:
			if lower in ["splice_repeater", "repeater_spliced", "sable_repeater_hacked", "terminal_hacked", "sable_roost", "pmu_spire", "launch_radio"]:
				return complete_current_step()
		STEP_ZIPLINE_TO_STATE:
			if lower in ["zipline_complete", "stewart_plaza", "vehicle_commandeered", "veh_spin_scooter", "veh_turbo_gator"]:
				return complete_current_step()
		STEP_INFILTRATE_CHECKPOINT:
			if lower in ["enemy_eliminated", "checkpoint_kill", "enemy_star_stalker"]:
				return report_checkpoint_kill(SchemasScript.ENEMY_STAR_STALKER, 1)
			if lower in ["enemy_valkyrie_drone", "valkyrie_drone_eliminated"]:
				return report_checkpoint_kill(SchemasScript.ENEMY_VALKYRIE_DRONE, 1)
		STEP_HIJACK_INTERCEPTOR:
			if lower in ["veh_pupd_interceptor", "vehicle_entered", "interceptor_entered", "interceptor_hijacked"]:
				_interceptor_hijacked = true
				return complete_current_step()
		STEP_SMASH_AND_EVADE:
			if lower == "roadblock_smashed":
				report_roadblock_smashed(1)
				return true
			if lower in ["garage_opened", "knoy_garage", "interceptor_delivered", "evasion_complete"]:
				return complete_current_step()

	return false


func _parse_strict_positive_int(val: Variant) -> int:
	if val is int:
		var iv: int = val as int
		return iv if iv >= 1 and iv <= 1000000 else -1
	if val is float:
		var fv: float = val as float
		if is_finite(fv) and floor(fv) == fv and fv >= 1.0 and fv <= 1000000.0:
			return int(fv)
	return -1


func _handle_dict_trigger(d: Dictionary) -> bool:
	if d.is_empty():
		return false

	var ev_var: Variant = d.get("event", d.get("type", ""))
	var ev_raw: String = ""
	if ev_var is String or ev_var is StringName:
		ev_raw = String(ev_var).strip_edges().to_lower()
	if ev_raw == "player_died":
		var reason_var: Variant = d.get("reason", "player_died")
		var reason: String = String(reason_var) if (reason_var is String or reason_var is StringName) else "player_died"
		fail_mission(reason)
		return false
	if ev_raw == "target_destroyed" or ev_raw == "interceptor_destroyed":
		var td_var: Variant = d.get("reason", "target_destroyed")
		var td_reason: String = String(td_var) if (td_var is String or td_var is StringName) else "target_destroyed"
		fail_mission(td_reason)
		return false

	if d.has("step_id"):
		var sid_var: Variant = d["step_id"]
		if not (sid_var is String or sid_var is StringName):
			return false
		var sid: String = String(sid_var).strip_edges()
		if sid.is_empty():
			return false
		var sid_lower: String = sid.to_lower()
		if sid_lower == String(get_current_step_id()).to_lower() or sid_lower == String(MISSION_ID).to_lower():
			return complete_current_step()
		return false

	if d.has("step_index"):
		var idx_var: Variant = d["step_index"]
		if not (idx_var is int):
			return false
		var idx: int = idx_var as int
		if idx == _current_step_index or (idx == _current_step_index + 1 and idx < _steps.size()):
			return complete_current_step()
		return false

	if d.has("position"):
		if d["position"] is Vector3:
			return _handle_position_trigger(d["position"] as Vector3)
		return false

	if ev_raw == "enemy_eliminated" or ev_raw == "checkpoint_kill":
		var etype: StringName = SchemasScript.ENEMY_STAR_STALKER
		if d.has("enemy_type"):
			var etype_var: Variant = d["enemy_type"]
			if not (etype_var is StringName or etype_var is String):
				return false
			etype = StringName(String(etype_var))
		var cnt: int = 1
		if d.has("count"):
			cnt = _parse_strict_positive_int(d["count"])
			if cnt < 1:
				return false
		return report_checkpoint_kill(etype, cnt)

	if ev_raw == "vehicle_entered":
		var vspec_var: Variant = d.get("vehicle_spec_id", d.get("vehicle_id", &""))
		if not (vspec_var is StringName or vspec_var is String):
			return false
		var vspec: StringName = StringName(String(vspec_var))
		if _current_step_index == STEP_HIJACK_INTERCEPTOR and vspec == SchemasScript.VEH_PUPD_INTERCEPTOR:
			_interceptor_hijacked = true
			return complete_current_step()
		return false

	if ev_raw == "roadblock_smashed":
		if _current_step_index == STEP_SMASH_AND_EVADE:
			var rb_cnt: int = 1
			if d.has("count"):
				rb_cnt = _parse_strict_positive_int(d["count"])
				if rb_cnt < 1:
					return false
			report_roadblock_smashed(rb_cnt)
			return true
		return false

	if ev_raw == "sable_repeater_hacked":
		if _current_step_index == STEP_CLIMB_PMU_SPIRE:
			return complete_current_step()
		return false

	if ev_raw == "terminal_hacked":
		if _current_step_index == STEP_CLIMB_PMU_SPIRE:
			var tid_var: Variant = d.get("terminal_id", &"")
			if tid_var is StringName or tid_var is String:
				if String(tid_var).strip_edges().to_lower() == "terminal_pmu_sablerepeater":
					return complete_current_step()
		return false

	if ev_raw == "garage_opened":
		if _current_step_index == STEP_SMASH_AND_EVADE:
			return complete_current_step()
		return false

	if ev_raw == "position_reached":
		if _current_step_index == STEP_ZIPLINE_TO_STATE or _current_step_index == STEP_SMASH_AND_EVADE:
			return complete_current_step()
		return false

	return false


func _handle_position_trigger(pos: Vector3) -> bool:
	if not pos.is_finite():
		return false
	if _current_step_index == STEP_CLIMB_PMU_SPIRE:
		if (
			pos.distance_to(POS_CLIMB_PMU_SPIRE) <= PMU_PLAZA_ARRIVAL_RADIUS_M
			or pos.distance_to(CORONA_POS) <= PMU_PLAZA_ARRIVAL_RADIUS_M
		):
			return complete_current_step()
		return false
	if _current_step_index == STEP_ZIPLINE_TO_STATE:
		if pos.distance_to(POS_ZIPLINE_TO_STATE) <= STEWART_ARRIVAL_RADIUS_M:
			return complete_current_step()
		return false
	if _current_step_index == STEP_INFILTRATE_CHECKPOINT:
		if pos.distance_to(POS_INFILTRATE_CHECKPOINT) <= CHECKPOINT_ARRIVAL_RADIUS_M:
			return complete_current_step()
		return false
	if _current_step_index == STEP_SMASH_AND_EVADE:
		if (
			pos.distance_to(POS_SMASH_AND_EVADE) <= GARAGE_ARRIVAL_RADIUS_M
			or pos.distance_to(POS_KNOY_MOTOR_POOL) <= GARAGE_ARRIVAL_RADIUS_M
		):
			return complete_current_step()
		return false
	return false


func _resolve_step_index(step_id_or_index: Variant) -> int:
	if step_id_or_index is int:
		return step_id_or_index as int
	if step_id_or_index is StringName or step_id_or_index is String:
		var needle: String = String(step_id_or_index).strip_edges().to_lower()
		if needle.is_empty():
			return -1
		for i: int in range(_steps.size()):
			if String(_steps[i]["step_id"]).to_lower() == needle:
				return i
	return -1


# ==============================================================================
# Live EventBus Listeners & Teardown (incl. Critical t3_13 vehicle_entered Hook)
# ==============================================================================

func _connect_event_bus() -> void:
	var bus: Object = _event_bus()
	if bus == null:
		return
	_connected_bus = bus
	_safe_connect(bus, &"mission_completed", Callable(self, &"_on_external_mission_completed"))
	_safe_connect(bus, &"mission_started", Callable(self, &"_on_external_mission_started"))
	_safe_connect(bus, &"vehicle_entered", Callable(self, &"_on_vehicle_entered"))
	_safe_connect(bus, &"hack_executed", Callable(self, &"_on_hack_executed"))
	_safe_connect(bus, &"enemy_eliminated", Callable(self, &"_on_enemy_eliminated"))
	_safe_connect(bus, &"garage_opened", Callable(self, &"_on_garage_opened"))
	_safe_connect(bus, &"vehicle_telemetry_updated", Callable(self, &"_on_vehicle_telemetry_updated"))
	_safe_connect(bus, &"player_health_changed", Callable(self, &"_on_player_health_changed"))


func _disconnect_event_bus() -> void:
	var bus: Object = _connected_bus
	if bus == null or not is_instance_valid(bus):
		_connected_bus = null
		return
	_safe_disconnect(bus, &"mission_completed", Callable(self, &"_on_external_mission_completed"))
	_safe_disconnect(bus, &"mission_started", Callable(self, &"_on_external_mission_started"))
	_safe_disconnect(bus, &"vehicle_entered", Callable(self, &"_on_vehicle_entered"))
	_safe_disconnect(bus, &"hack_executed", Callable(self, &"_on_hack_executed"))
	_safe_disconnect(bus, &"enemy_eliminated", Callable(self, &"_on_enemy_eliminated"))
	_safe_disconnect(bus, &"garage_opened", Callable(self, &"_on_garage_opened"))
	_safe_disconnect(bus, &"vehicle_telemetry_updated", Callable(self, &"_on_vehicle_telemetry_updated"))
	_safe_disconnect(bus, &"player_health_changed", Callable(self, &"_on_player_health_changed"))
	_connected_bus = null


func _safe_connect(bus: Object, sig_name: StringName, cb: Callable) -> void:
	if bus.has_signal(sig_name) and not bus.is_connected(sig_name, cb):
		bus.connect(sig_name, cb)


func _safe_disconnect(bus: Object, sig_name: StringName, cb: Callable) -> void:
	if bus.has_signal(sig_name) and bus.is_connected(sig_name, cb):
		bus.disconnect(sig_name, cb)


func _is_owned_active_mission() -> bool:
	if not _active or _completed:
		return false
	if bool(_ctx.get("managed_by_mission_manager", false)):
		var gs: Object = _game_state()
		if gs != null and gs.get(&"current_mission_id") != MISSION_ID:
			_active = false
			_disconnect_event_bus()
			_cleanup_spawned_nodes()
			return false
	return true


func _on_external_mission_completed(completed_id: StringName, _reward_credits: int) -> void:
	if _completing_internally or not _active:
		return
	if completed_id == MISSION_ID:
		_active = false
		_completed = true
		_failed = false
		_disconnect_event_bus()
		_cleanup_spawned_nodes()


func _on_external_mission_started(started_id: StringName, _title: String, _objective_text: String) -> void:
	if _starting_internally or not _active:
		return
	if started_id != MISSION_ID:
		_active = false
		_disconnect_event_bus()
		_cleanup_spawned_nodes()


func _on_vehicle_entered(vehicle: Node3D, vehicle_spec_id: StringName) -> void:
	if not _is_owned_active_mission():
		return
	if vehicle_spec_id != SchemasScript.VEH_PUPD_INTERCEPTOR:
		return

	var on_hijack_step: bool = (_current_step_index == STEP_HIJACK_INTERCEPTOR)
	if not on_hijack_step:
		var gs: Object = _game_state()
		if gs != null and gs.get(&"current_mission_id") == MISSION_ID:
			var gs_idx_var: Variant = gs.get(&"current_objective_index")
			if gs_idx_var is int and (gs_idx_var as int) == STEP_HIJACK_INTERCEPTOR:
				_current_step_index = STEP_HIJACK_INTERCEPTOR
				on_hijack_step = true

	if on_hijack_step:
		if vehicle != null and is_instance_valid(vehicle):
			_target_vehicle = vehicle
		_interceptor_hijacked = true
		complete_current_step()


func _on_hack_executed(_target_node: Node3D, hack_action: StringName) -> void:
	if not _is_owned_active_mission():
		return
	if _current_step_index == STEP_HIJACK_INTERCEPTOR and hack_action == SchemasScript.HACK_CAN_HIJACK:
		_can_hijack_applied = true


func _on_enemy_eliminated(enemy_type: StringName, _world_pos: Vector3, _bounty_credits: int) -> void:
	if not _is_owned_active_mission():
		return
	if _current_step_index == STEP_INFILTRATE_CHECKPOINT:
		report_checkpoint_kill(enemy_type, 1)


func _on_garage_opened(_vehicle_id: StringName) -> void:
	if not _is_owned_active_mission():
		return
	if _current_step_index == STEP_SMASH_AND_EVADE:
		if _get_current_heat_stars() < 1:
			complete_current_step()


func _on_vehicle_telemetry_updated(_speed_mph: float, _rpm_norm: float, _gear: int, hull_ratio: float) -> void:
	if not _is_owned_active_mission():
		return
	if _current_step_index == STEP_SMASH_AND_EVADE and _interceptor_hijacked:
		if is_finite(hull_ratio) and hull_ratio <= 0.0:
			fail_mission("target_destroyed")


func _on_player_health_changed(current: float, _maximum: float, _armor: float) -> void:
	if not _is_owned_active_mission():
		return
	if is_finite(current) and current <= 0.0:
		if bool(_ctx.get("managed_by_mission_manager", false)) and not _ctx.has("event_bus") and not _ctx.has("EventBus"):
			var mm_var: Variant = _ctx.get("mission_manager", null)
			var bus_obj: Object = _event_bus()
			if (
				is_instance_valid(mm_var)
				and mm_var is Object
				and (mm_var as Object).has_method(&"_on_player_health_changed")
				and bus_obj != null
				and bus_obj.has_signal(&"player_health_changed")
				and bus_obj.is_connected(&"player_health_changed", Callable(mm_var as Object, &"_on_player_health_changed"))
			):
				return
		fail_mission("player_died")


# ==============================================================================
# Dynamic Spawning, Broadcasts, Advisor, Heat & Service Helpers
# ==============================================================================

func _spawn_checkpoint_encounter_if_enabled() -> void:
	if _checkpoint_spawned:
		return
	var parent_node: Node3D = _get_spawn_parent()
	if parent_node == null:
		return
	var s_count: int = _spawn_scene_batch(
		str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_STAR_STALKER, "")),
		CHECKPOINT_STALKER_POSITIONS,
		"M02_StarStalker",
		parent_node
	)
	var d_count: int = _spawn_scene_batch(
		str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_VALKYRIE_DRONE, "")),
		CHECKPOINT_DRONE_POSITIONS,
		"M02_ValkyrieDrone",
		parent_node
	)
	_spawn_flagship_interceptor_if_enabled()
	if (s_count + d_count) > 0:
		_checkpoint_spawned = true


func _spawn_flagship_interceptor_if_enabled() -> void:
	if _target_vehicle != null and is_instance_valid(_target_vehicle):
		return
	var parent_node: Node3D = _get_spawn_parent()
	if parent_node == null:
		return
	var veh_path: String = str(SchemasScript.VEHICLE_SCENE_PATHS.get(SchemasScript.VEH_PUPD_INTERCEPTOR, ""))
	if veh_path.is_empty() or not ResourceLoader.exists(veh_path):
		return
	var res: Resource = ResourceLoader.load(veh_path)
	if not (res is PackedScene):
		return
	var inst: Node = (res as PackedScene).instantiate()
	if inst is Node3D:
		var veh3d: Node3D = inst as Node3D
		veh3d.name = "M02_FlagshipInterceptorEV"
		veh3d.set(&"is_locked", true)
		parent_node.add_child(veh3d)
		var spawn_pos: Vector3 = Vector3(POS_HIJACK_INTERCEPTOR.x, 0.35, POS_HIJACK_INTERCEPTOR.z)
		if veh3d.is_inside_tree():
			veh3d.global_position = spawn_pos
		else:
			veh3d.position = spawn_pos
		_target_vehicle = veh3d
		_spawned_nodes.append(veh3d)
	elif inst != null:
		inst.free()


func _spawn_scene_batch(scene_path: String, positions: Array[Vector3], name_prefix: String, parent_node: Node3D) -> int:
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return 0
	var res: Resource = ResourceLoader.load(scene_path)
	if not (res is PackedScene):
		return 0
	var packed: PackedScene = res as PackedScene
	var spawned_count: int = 0
	for i: int in range(positions.size()):
		var inst: Node = packed.instantiate()
		if inst is Node3D:
			var n3d: Node3D = inst as Node3D
			n3d.name = "%s_%d" % [name_prefix, i]
			parent_node.add_child(n3d)
			if n3d.is_inside_tree():
				n3d.global_position = positions[i]
			else:
				n3d.position = positions[i]
			_spawned_nodes.append(n3d)
			spawned_count += 1
		elif inst != null:
			inst.free()
	return spawned_count


func _cleanup_spawned_nodes() -> void:
	for node: Node in _spawned_nodes:
		if node != null and is_instance_valid(node):
			if node.is_inside_tree():
				node.queue_free()
			else:
				var p: Node = node.get_parent()
				if p != null and is_instance_valid(p):
					p.remove_child(node)
				node.free()
	_spawned_nodes.clear()
	_target_vehicle = null


func _make_step_snapshot(index: int) -> Dictionary:
	var copy: Dictionary = _steps[index].duplicate(true)
	if _completed or index < _current_step_index:
		copy["current_count"] = int(copy["required_count"])
		copy["timer_remaining_sec"] = 0.0
	elif index == _current_step_index and _active:
		copy["current_count"] = _current_step_count
		copy["timer_remaining_sec"] = float(copy["optional_timer_sec"])
	else:
		copy["current_count"] = 0
		copy["timer_remaining_sec"] = float(copy["optional_timer_sec"])
	return copy


func _ensure_heat_floor(min_stars: int) -> void:
	var target_score: float = 0.0
	if min_stars >= 2:
		target_score = HEAT_FLOOR_2_STARS
	elif min_stars == 1:
		target_score = HEAT_FLOOR_1_STAR
	if target_score <= 0.0:
		return
	var current_score: float = _get_current_heat_score()
	if current_score >= target_score:
		return
	var director: Object = _campus_director()
	if director != null:
		if director.has_method(&"set_heat_score"):
			director.call(&"set_heat_score", target_score)
			return
		if director.has_method(&"add_heat"):
			director.call(&"add_heat", target_score - current_score, &"m02_heist_heat")
			return
	var gs: Object = _game_state()
	if gs != null and gs.has_method(&"set_heat_score"):
		gs.call(&"set_heat_score", target_score)


func _get_current_heat_score() -> float:
	var director: Object = _campus_director()
	if director != null and director.has_method(&"get_heat_score"):
		var val: Variant = director.call(&"get_heat_score")
		if (val is float or val is int) and is_finite(float(val)):
			return float(val)
	var gs: Object = _game_state()
	if gs != null:
		var gs_val: Variant = gs.get(&"heat_score")
		if (gs_val is float or gs_val is int) and is_finite(float(gs_val)):
			return float(gs_val)
	return 0.0


func _get_current_heat_stars() -> int:
	var director: Object = _campus_director()
	if director != null and director.has_method(&"get_heat_stars"):
		var val: Variant = director.call(&"get_heat_stars")
		if val is int:
			return val as int
		if val is float and is_finite(val as float):
			return int(val as float)
	var gs: Object = _game_state()
	if gs != null:
		var gs_val: Variant = gs.get(&"heat_stars")
		if gs_val is int:
			return gs_val as int
		if gs_val is float and is_finite(gs_val as float):
			return int(gs_val as float)
	return 0


func _emit_broadcast(speaker: String, line_text: String, priority: int = 1, duration_sec: float = 6.0) -> void:
	_emitted_broadcasts.append({
		"speaker": speaker,
		"line_text": line_text,
		"priority": priority,
		"duration_sec": duration_sec,
		"step_index": _current_step_index,
	})
	if not _should_emit_bus_signals():
		return
	if _ctx.has("event_bus") or _ctx.has("EventBus"):
		var custom_bus: Object = _event_bus()
		if custom_bus != null and custom_bus.has_signal(&"aurelius_broadcast"):
			custom_bus.emit_signal(&"aurelius_broadcast", speaker, line_text, priority, duration_sec)
		return
	var audio: Object = _audio()
	if audio != null and audio.has_method(&"play_aurelius_broadcast"):
		audio.call(&"play_aurelius_broadcast", line_text, speaker, priority, duration_sec)
		return
	var bus: Object = _event_bus()
	if bus != null and bus.has_signal(&"aurelius_broadcast"):
		bus.emit_signal(&"aurelius_broadcast", speaker, line_text, priority, duration_sec)


func _trigger_witt_cue(cue_id: StringName) -> void:
	if cue_id == &"":
		return
	if not _triggered_advisor_cues.has(cue_id):
		_triggered_advisor_cues.append(cue_id)
	var advisor: Object = _advisor()
	if advisor != null and advisor.has_method(&"trigger_cue"):
		advisor.call(&"trigger_cue", cue_id, false)


func _should_emit_bus_signals() -> bool:
	if _ctx.has("emit_bus_signals"):
		return bool(_ctx["emit_bus_signals"])
	if _ctx.has("emit_signals"):
		return bool(_ctx["emit_signals"])
	return true


func _should_grant_rewards() -> bool:
	if _ctx.has("grant_rewards"):
		return bool(_ctx["grant_rewards"])
	return true


func _get_spawn_parent() -> Node3D:
	if _ctx.has("spawn_parent"):
		if _ctx.has("spawn_enemies") and not bool(_ctx["spawn_enemies"]):
			return null
		var sp: Variant = _ctx["spawn_parent"]
		if is_instance_valid(sp) and sp is Node3D:
			return sp as Node3D
	if _ctx.has("world") and bool(_ctx.get("spawn_enemies", false)):
		var w: Variant = _ctx["world"]
		if is_instance_valid(w) and w is Node3D:
			return w as Node3D
	return null


func _get_service(autoload_name: StringName, ctx_key: String = "") -> Object:
	if not ctx_key.is_empty() and _ctx.has(ctx_key):
		var override_obj: Variant = _ctx.get(ctx_key, null)
		if is_instance_valid(override_obj) and override_obj is Object:
			return override_obj as Object
	var key_str: String = String(autoload_name)
	if _ctx.has(key_str):
		var direct_obj: Variant = _ctx.get(key_str, null)
		if is_instance_valid(direct_obj) and direct_obj is Object:
			return direct_obj as Object
	var main_loop: MainLoop = Engine.get_main_loop()
	if main_loop is SceneTree:
		var root: Window = (main_loop as SceneTree).root
		if root != null:
			var node: Node = root.get_node_or_null("/root/" + key_str)
			if node != null and is_instance_valid(node):
				return node
	return null


func _event_bus() -> Object:
	return _get_service(&"EventBus", "event_bus")


func _game_state() -> Object:
	return _get_service(&"GameState", "game_state")


func _advisor() -> Object:
	return _get_service(&"ProfessorWittAdvisor", "advisor")


func _campus_director() -> Object:
	return _get_service(&"CampusDirector", "campus_director")


func _audio() -> Object:
	return _get_service(&"AudioSynthesizer", "audio_synthesizer")


func _emit_cutscene_cue(cutscene_id: StringName, context: Dictionary = {}) -> void:
	var mm: Object = _get_service(&"MissionManager", "mission_manager")
	if mm != null and mm.has_method(&"emit_cutscene_cue"):
		mm.call(&"emit_cutscene_cue", cutscene_id, context)
