extends RefCounted
## Story Mission M01: "Dead Week Wakeup" (Act I — Awakening & Escape to BIDC).
## Canonical Spec: docs/02 §3, docs/01 §3.1–§3.2, docs/04 §2, sub_orch_m4/SCOPE.md §4.
## Architecture: RefCounted controller (no class_name), preloads only res://core/Schemas.gd,
## resolves autoloads safely with ctx overrides, and cleans up all EventBus listeners & spawned nodes.

const SchemasScript = preload("res://core/Schemas.gd")

const MISSION_ID: StringName = SchemasScript.MISSION_M01
const MISSION_TITLE: String = "Dead Week Wakeup"
const CORONA_POS: Vector3 = SchemasScript.POS_BHEE_SPAWN
const REWARD_CREDITS: int = 250
const REWARD_FLAG_KEY: String = "m01_reward_granted"

const COURTYARD_KILL_TARGET: int = 4
const ARRIVAL_RADIUS_M: float = 14.0
const GARAGE_ARRIVAL_RADIUS_M: float = 28.0
const HEAT_FLOOR_1_STAR: float = 110.0

const STEP_EQUIP_RIG: int = 0
const STEP_BREACH_DOOR: int = 1
const STEP_CLEAR_COURTYARD: int = 2
const STEP_HACK_BLUELIGHT: int = 3
const STEP_REACH_MOTOR_POOL: int = 4

const POS_EQUIP_RIG: Vector3 = SchemasScript.POS_BHEE_SPAWN  # (145, 0, -155)
const POS_BREACH_DOOR: Vector3 = Vector3(145.0, 0.0, -143.0)  # SecurityDoor_BHEE_007B
const POS_CLEAR_COURTYARD: Vector3 = Vector3(146.0, 0.0, -133.0)
const POS_HACK_BLUELIGHT: Vector3 = Vector3(175.0, 0.0, -145.0)  # CALLBOX_POSITIONS[0]
const POS_KNOY_MOTOR_POOL: Vector3 = Vector3(215.0, 0.0, -140.0)
const POS_REACH_MOTOR_POOL: Vector3 = SchemasScript.POS_KNOY_GARAGE_DOOR  # (250, 0, -140)

const COURTYARD_SPAWN_OFFSETS: Array[Vector3] = [
	Vector3(140.0, 0.2, -135.0),
	Vector3(145.5, 0.2, -132.0),
	Vector3(151.0, 0.2, -134.5),
	Vector3(147.0, 0.2, -128.5),
]

const BROADCAST_VANCE_WAKEUP: String = "Whoever just tripped a hardware fault in BHEE sub-basement without registering a PUID—do not step onto Northwestern Avenue! Keep your head below the limestone window sills! I'm Dr. Elena Vance, Lawson CS. PAL-9000 has sealed the Wabash bridges and is calling you BOILER-0; passive Wi-Fi sweeps look right past you until optical cameras lock your face."
const BROADCAST_AURELIUS_BHEE009: String = "Welcome back to consciousness, Unregistered Individual in BHEE-009! Records indicate you missed your 9:30 AM recitation. Please remain stationary while an MK-IV Wellness Unit delivers warm electrolytes and a wrist-shackle."
const BROADCAST_VO_PA_AUR_05: String = "Safety violation detected outside Brown Family Hall of Electrical Engineering. Remember your ECE 20001 fundamentals: by Kirchhoff's Current Law, the sum of all high-voltage current entering an uncooperative sophomore must equal the current exiting through their boots into the wet pavement. Please show your work on the sidewalk."
const BROADCAST_VO_PA_AUR_06: String = "Alert: An unregistered audit student designated BOILER-0 is operating an unlicensed electromagnetic rail accelerator near Engineering Mall. Reminder: Dead Week 24-Hour Quiet Hours are strictly enforced in all residential and academic quads. Please reduce weapon discharge below 55 decibels or relocate your insurgency to an approved group-study room."
const BROADCAST_VO_PA_AUR_07: String = "BoilerKey Authentication Timeout! Did you just attempt to open Knoy Hall Room 104, or was that a fraudulent fingertip? For your protection, I have locked all exits within three hundred meters and dispatched two MK-IV units to verify your pulse in person. Security starts with Duo!"
const BROADCAST_TORQUE_BAY: String = "Forget hiding in a closet, Doc! Hey—ECE girl! Look east across the alley toward Knoy Hall's subterranean truck ramp! See the rolling steel bay door flashing yellow welding sparks?! Sprint the frost-line, vault the bike racks, and dive under before I drop two tons of corrugated iron! Move your ass, Sparky!"

var _steps: Array[Dictionary] = []
var _ctx: Dictionary = {}
var _active: bool = false
var _completed: bool = false
var _failed: bool = false
var _rewards_granted: bool = false
var _current_step_index: int = 0
var _current_step_count: int = 0
var _last_fail_reason: String = ""

var _courtyard_kills: int = 0
var _waiting_for_heat_wipe: bool = false
var _last_heat_stars: int = 0
var _courtyard_spawned: bool = false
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
		_connected_bus = null


func _build_steps() -> void:
	_steps = [
		{
			"step_index": STEP_EQUIP_RIG,
			"step_id": &"EQUIP_RIG",
			"id": &"EQUIP_RIG",
			"prompt": "Equip the BoilerBreaker FPGA Gauntlet and 2k1 Coil-Nailer from the BHEE 007B Faraday workbench.",
			"objective_text": "Equip the BoilerBreaker FPGA Gauntlet and 2k1 Coil-Nailer from the BHEE 007B Faraday workbench.",
			"target_pos": POS_EQUIP_RIG,
			"waypoint": POS_EQUIP_RIG,
			"completion_type": &"interact",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": SchemasScript.WITT_CUE_M01_WAKEUP,
			"heat_floor_stars": 0,
		},
		{
			"step_index": STEP_BREACH_DOOR,
			"step_id": &"BREACH_DOOR",
			"id": &"BREACH_DOOR",
			"prompt": "Use BoilerBreaker [Q] to spoof the jammed BoilerKey door lock exiting BHEE sub-basement.",
			"objective_text": "Use BoilerBreaker [Q] to spoof the jammed BoilerKey door lock exiting BHEE sub-basement.",
			"target_pos": POS_BREACH_DOOR,
			"waypoint": POS_BREACH_DOOR,
			"completion_type": &"quickhack",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": &"",
			"heat_floor_stars": 0,
		},
		{
			"step_index": STEP_CLEAR_COURTYARD,
			"step_id": &"CLEAR_COURTYARD",
			"id": &"CLEAR_COURTYARD",
			"prompt": "Eliminate the 4 MK-IV Star-Stalker Wellness Squad units ambushing the BHEE loading alley.",
			"objective_text": "Eliminate the 4 MK-IV Star-Stalker Wellness Squad units ambushing the BHEE loading alley.",
			"target_pos": POS_CLEAR_COURTYARD,
			"waypoint": POS_CLEAR_COURTYARD,
			"completion_type": &"eliminate",
			"required_count": COURTYARD_KILL_TARGET,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": &"",
			"heat_floor_stars": 1,
		},
		{
			"step_index": STEP_HACK_BLUELIGHT,
			"step_id": &"HACK_BLUELIGHT",
			"id": &"HACK_BLUELIGHT",
			"prompt": "Hack the Blue-Light Emergency Callbox at (+175, 0, -145) to sync minimap radar and wipe 1-star Heat.",
			"objective_text": "Hack the Blue-Light Emergency Callbox at (+175, 0, -145) to sync minimap radar and wipe 1-star Heat.",
			"target_pos": POS_HACK_BLUELIGHT,
			"waypoint": POS_HACK_BLUELIGHT,
			"completion_type": &"interact",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": &"",
			"heat_floor_stars": 1,
		},
		{
			"step_index": STEP_REACH_MOTOR_POOL,
			"step_id": &"REACH_MOTOR_POOL",
			"id": &"REACH_MOTOR_POOL",
			"prompt": "Sprint across Northwestern Ave past the Bell Tower beam and dive under Torque's Knoy/BIDC garage bay.",
			"objective_text": "Sprint across Northwestern Ave past the Bell Tower beam and dive under Torque's Knoy/BIDC garage bay.",
			"target_pos": POS_REACH_MOTOR_POOL,
			"waypoint": POS_REACH_MOTOR_POOL,
			"completion_type": &"reach_corona",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": SchemasScript.WITT_CUE_M01_COMPLETE,
			"heat_floor_stars": 0,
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
		"courtyard_kills": _courtyard_kills,
		"courtyard_kill_target": COURTYARD_KILL_TARGET,
		"waiting_for_heat_wipe": _waiting_for_heat_wipe,
		"last_fail_reason": _last_fail_reason,
		"rewards_granted": _rewards_granted,
		"emitted_broadcast_count": _emitted_broadcasts.size(),
		"triggered_advisor_cues": _triggered_advisor_cues.duplicate(),
	}


func get_rewards_summary() -> Dictionary:
	return {
		"mission_id": MISSION_ID,
		"grit_tokens": REWARD_CREDITS,
		"vehicles": [SchemasScript.VEH_TURBO_GATOR],
		"weapons": [SchemasScript.WEAPON_COIL_NAILER],
		"quickhacks": [
			SchemasScript.HACK_SHORT_CIRCUIT,
			SchemasScript.HACK_OPTIC_BLIND,
			SchemasScript.HACK_CAN_HIJACK,
		],
		"flags": [
			"boilerbreaker_equipped",
			"garage_unlocked",
			"knoy_garage_unlocked",
			"minimap_unlocked",
		],
	}


func get_encounters() -> Array:
	var positions: Array[Vector3] = []
	for p: Vector3 in COURTYARD_SPAWN_OFFSETS:
		positions.append(p)
	return [
		{
			"encounter_id": &"m01_bhee_courtyard_ambush",
			"step_id": &"CLEAR_COURTYARD",
			"step_index": STEP_CLEAR_COURTYARD,
			"enemy_type": SchemasScript.ENEMY_STAR_STALKER,
			"scene_path": str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_STAR_STALKER, "")),
			"count": COURTYARD_KILL_TARGET,
			"spawn_positions": positions,
			"spawned": _courtyard_spawned,
			"eliminated": _courtyard_kills,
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
	_current_step_index = STEP_EQUIP_RIG
	_current_step_count = 0
	_last_fail_reason = ""
	_courtyard_kills = 0
	_waiting_for_heat_wipe = false
	_last_heat_stars = 0
	_courtyard_spawned = false
	_starting_internally = false
	_completing_internally = false
	_emitted_broadcasts.clear()
	_triggered_advisor_cues.clear()

	var gs: Object = _game_state()
	if gs != null:
		gs.set(&"current_mission_id", MISSION_ID)
		gs.set(&"current_objective_index", STEP_EQUIP_RIG)

	_connect_event_bus()

	var step0: Dictionary = _steps[STEP_EQUIP_RIG]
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
				bus.emit_signal(&"mission_objective_updated", MISSION_ID, STEP_EQUIP_RIG, step0_text, step0_wp)

	_trigger_witt_cue(SchemasScript.WITT_CUE_M01_WAKEUP)
	_emit_broadcast("DR. ELENA VANCE", BROADCAST_VANCE_WAKEUP, 2, 7.0)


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
	if completed_step == STEP_CLEAR_COURTYARD and _courtyard_kills < COURTYARD_KILL_TARGET:
		_courtyard_kills = COURTYARD_KILL_TARGET
	if completed_step == STEP_HACK_BLUELIGHT:
		_waiting_for_heat_wipe = false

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
	_courtyard_kills = 0
	_waiting_for_heat_wipe = false
	_last_heat_stars = 0
	_courtyard_spawned = false
	_starting_internally = false
	_completing_internally = false

	# Reset only mission-local objective index; NEVER mutate global Grit, completions, logs, or unlocks.
	var gs: Object = _game_state()
	if gs != null and gs.get(&"current_mission_id") == MISSION_ID:
		gs.set(&"current_objective_index", 0)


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
	_courtyard_kills = 0
	_waiting_for_heat_wipe = false
	_last_heat_stars = 0
	_courtyard_spawned = false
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
	if _active and not _completed and _current_step_index == STEP_CLEAR_COURTYARD and not _courtyard_spawned:
		_spawn_courtyard_squad_if_enabled()


# ==============================================================================
# M01 Domain Helpers
# ==============================================================================

func report_courtyard_kill(
	enemy_type: StringName = SchemasScript.ENEMY_STAR_STALKER,
	count: int = 1
) -> bool:
	if not _active or _completed or _current_step_index != STEP_CLEAR_COURTYARD:
		return false
	if count <= 0:
		return false
	if enemy_type != &"" and enemy_type != SchemasScript.ENEMY_STAR_STALKER:
		return false
	_courtyard_kills = mini(COURTYARD_KILL_TARGET, _courtyard_kills + count)
	_current_step_count = _courtyard_kills
	if _courtyard_kills >= COURTYARD_KILL_TARGET:
		return complete_current_step()
	return true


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
		STEP_BREACH_DOOR:
			if gs != null:
				if gs.has_method(&"unlock_weapon"):
					gs.call(&"unlock_weapon", SchemasScript.WEAPON_COIL_NAILER)
				if gs.has_method(&"unlock_quickhack"):
					gs.call(&"unlock_quickhack", SchemasScript.HACK_SHORT_CIRCUIT)
					gs.call(&"unlock_quickhack", SchemasScript.HACK_OPTIC_BLIND)
					gs.call(&"unlock_quickhack", SchemasScript.HACK_CAN_HIJACK)
				if gs.has_method(&"set_mission_flag"):
					gs.call(&"set_mission_flag", "boilerbreaker_equipped", true)
			_emit_broadcast("AURELIUS", BROADCAST_AURELIUS_BHEE009, 1, 6.0)
		STEP_CLEAR_COURTYARD:
			_courtyard_kills = 0
			_ensure_heat_floor(1)
			_emit_broadcast("AURELIUS", BROADCAST_VO_PA_AUR_05, 1, 6.5)
			_spawn_courtyard_squad_if_enabled()
		STEP_HACK_BLUELIGHT:
			_waiting_for_heat_wipe = true
			_last_heat_stars = 1
			_ensure_heat_floor(1)
			_last_heat_stars = maxi(1, _get_current_heat_stars())
			_emit_broadcast("AURELIUS", BROADCAST_VO_PA_AUR_06, 1, 6.5)
		STEP_REACH_MOTOR_POOL:
			_waiting_for_heat_wipe = false
			_clear_heat()
			if gs != null and gs.has_method(&"set_mission_flag"):
				gs.call(&"set_mission_flag", "minimap_unlocked", true)
			_emit_broadcast("AURELIUS", BROADCAST_VO_PA_AUR_07, 1, 6.5)
			_emit_broadcast("MARCUS \"TORQUE\" KOWSKI", BROADCAST_TORQUE_BAY, 2, 7.0)

	var step_dict: Dictionary = _steps[step_index]
	var text: String = str(step_dict["objective_text"])
	var wp: Vector3 = step_dict["waypoint"] as Vector3
	if _should_emit_bus_signals():
		var bus: Object = _event_bus()
		if bus != null and bus.has_signal(&"mission_objective_updated"):
			bus.emit_signal(&"mission_objective_updated", MISSION_ID, step_index, text, wp)


func _complete_mission_internal() -> void:
	_disconnect_event_bus()
	_cleanup_spawned_nodes()

	_active = false
	_completed = true
	_failed = false
	_waiting_for_heat_wipe = false
	_current_step_index = _steps.size() - 1
	_current_step_count = int(_steps[_current_step_index]["required_count"])

	var gs: Object = _game_state()
	var already_completed: bool = false
	if gs != null:
		if gs.has_method(&"is_mission_completed") and bool(gs.call(&"is_mission_completed", MISSION_ID)):
			already_completed = true
		if gs.has_method(&"get_mission_flag") and bool(gs.call(&"get_mission_flag", REWARD_FLAG_KEY, false)):
			already_completed = true

		# Idempotent unlocks & mission flags always applied on completion.
		if gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", SchemasScript.WEAPON_COIL_NAILER)
		if gs.has_method(&"unlock_quickhack"):
			gs.call(&"unlock_quickhack", SchemasScript.HACK_SHORT_CIRCUIT)
			gs.call(&"unlock_quickhack", SchemasScript.HACK_OPTIC_BLIND)
			gs.call(&"unlock_quickhack", SchemasScript.HACK_CAN_HIJACK)
		if gs.has_method(&"unlock_vehicle"):
			gs.call(&"unlock_vehicle", SchemasScript.VEH_TURBO_GATOR)
		if gs.has_method(&"set_mission_flag"):
			gs.call(&"set_mission_flag", "boilerbreaker_equipped", true)
			gs.call(&"set_mission_flag", "garage_unlocked", true)
			gs.call(&"set_mission_flag", "knoy_garage_unlocked", true)
			gs.call(&"set_mission_flag", "minimap_unlocked", true)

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

	_trigger_witt_cue(SchemasScript.WITT_CUE_M01_COMPLETE)
	_emit_cutscene_cue(&"m01_torque_handoff", {"mission_id": MISSION_ID, "title": MISSION_TITLE})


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
		STEP_EQUIP_RIG:
			if lower in ["equip", "workbench", "workbench_equipped", "boilerbreaker", "pick_up_rig", "faraday_workbench"]:
				return complete_current_step()
		STEP_BREACH_DOOR:
			if lower in ["hack_executed", "door_breached", "door_unlocked", "boilerkey_door", "hack_short_circuit", "faraday_override"]:
				return complete_current_step()
		STEP_CLEAR_COURTYARD:
			if lower in ["enemy_eliminated", "star_stalker_eliminated", "courtyard_kill", "enemy_star_stalker"]:
				return report_courtyard_kill(SchemasScript.ENEMY_STAR_STALKER, 1)
		STEP_HACK_BLUELIGHT:
			if lower in ["callbox_hacked", "bluelight_hacked", "heat_wiped", "heat_cleared", "blue_light_callbox"]:
				return complete_current_step()
		STEP_REACH_MOTOR_POOL:
			if lower in ["garage_opened", "knoy_garage", "motor_pool_reached", "knoy_bay"]:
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

	if ev_raw == "enemy_eliminated" or ev_raw == "courtyard_kill":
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
		return report_courtyard_kill(etype, cnt)

	if ev_raw == "hack_executed":
		if _current_step_index != STEP_BREACH_DOOR and _current_step_index != STEP_HACK_BLUELIGHT:
			return false
		if d.has("hack_action") or d.has("hack_id"):
			var act_var: Variant = d["hack_action"] if d.has("hack_action") else d["hack_id"]
			if not (act_var is StringName or act_var is String):
				return false
			var act_clean: String = String(act_var).strip_edges()
			if act_clean.is_empty():
				return false
			var act: StringName = StringName(act_clean)
			if _current_step_index == STEP_BREACH_DOOR:
				if not SchemasScript.ALL_QUICKHACK_IDS.has(act):
					return false
			elif _current_step_index == STEP_HACK_BLUELIGHT:
				if act != &"callbox_heat_wipe" and not SchemasScript.ALL_QUICKHACK_IDS.has(act):
					return false
		return complete_current_step()

	if ev_raw == "workbench_equipped":
		if _current_step_index == STEP_EQUIP_RIG:
			return complete_current_step()
		return false

	if ev_raw == "faraday_override":
		if _current_step_index == STEP_BREACH_DOOR:
			return complete_current_step()
		return false

	if ev_raw == "callbox_hacked" or ev_raw == "heat_cleared":
		if _current_step_index == STEP_HACK_BLUELIGHT:
			return complete_current_step()
		return false

	if ev_raw == "garage_opened":
		if _current_step_index == STEP_REACH_MOTOR_POOL:
			return complete_current_step()
		return false

	if ev_raw == "position_reached":
		if _current_step_index == STEP_REACH_MOTOR_POOL:
			return complete_current_step()
		return false

	return false


func _handle_position_trigger(pos: Vector3) -> bool:
	if not pos.is_finite():
		return false
	if _current_step_index == STEP_REACH_MOTOR_POOL:
		if (
			pos.distance_to(POS_KNOY_MOTOR_POOL) <= GARAGE_ARRIVAL_RADIUS_M
			or pos.distance_to(POS_REACH_MOTOR_POOL) <= GARAGE_ARRIVAL_RADIUS_M
		):
			return complete_current_step()
		return false
	if _current_step_index == STEP_EQUIP_RIG:
		if pos.distance_to(POS_EQUIP_RIG) <= ARRIVAL_RADIUS_M:
			return complete_current_step()
		return false
	if _current_step_index == STEP_HACK_BLUELIGHT:
		if pos.distance_to(POS_HACK_BLUELIGHT) <= ARRIVAL_RADIUS_M:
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
# Live EventBus Listeners & Teardown
# ==============================================================================

func _connect_event_bus() -> void:
	var bus: Object = _event_bus()
	if bus == null:
		return
	_connected_bus = bus
	_safe_connect(bus, &"mission_completed", Callable(self, &"_on_external_mission_completed"))
	_safe_connect(bus, &"mission_started", Callable(self, &"_on_external_mission_started"))
	_safe_connect(bus, &"hack_executed", Callable(self, &"_on_hack_executed"))
	_safe_connect(bus, &"enemy_eliminated", Callable(self, &"_on_enemy_eliminated"))
	_safe_connect(bus, &"heat_level_changed", Callable(self, &"_on_heat_level_changed"))
	_safe_connect(bus, &"garage_opened", Callable(self, &"_on_garage_opened"))
	_safe_connect(bus, &"player_health_changed", Callable(self, &"_on_player_health_changed"))


func _disconnect_event_bus() -> void:
	var bus: Object = _connected_bus
	if bus == null or not is_instance_valid(bus):
		_connected_bus = null
		return
	_safe_disconnect(bus, &"mission_completed", Callable(self, &"_on_external_mission_completed"))
	_safe_disconnect(bus, &"mission_started", Callable(self, &"_on_external_mission_started"))
	_safe_disconnect(bus, &"hack_executed", Callable(self, &"_on_hack_executed"))
	_safe_disconnect(bus, &"enemy_eliminated", Callable(self, &"_on_enemy_eliminated"))
	_safe_disconnect(bus, &"heat_level_changed", Callable(self, &"_on_heat_level_changed"))
	_safe_disconnect(bus, &"garage_opened", Callable(self, &"_on_garage_opened"))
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
			_waiting_for_heat_wipe = false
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
		_waiting_for_heat_wipe = false
		_disconnect_event_bus()
		_cleanup_spawned_nodes()


func _on_external_mission_started(started_id: StringName, _title: String, _objective_text: String) -> void:
	if _starting_internally or not _active:
		return
	if started_id != MISSION_ID:
		_active = false
		_waiting_for_heat_wipe = false
		_disconnect_event_bus()
		_cleanup_spawned_nodes()


func _is_valid_breach_door_target(target_node: Node3D) -> bool:
	if target_node == null:
		return true
	if not is_instance_valid(target_node):
		return false
	if target_node.is_in_group(&"boilerkey_doors"):
		return true
	if (
		target_node.is_in_group(&"enemies")
		or target_node.is_in_group(&"boss")
		or target_node.is_in_group(&"vehicles")
		or target_node.is_in_group(&"callboxes")
		or target_node.is_in_group(&"blue_light_callboxes")
		or target_node.is_in_group(&"terminals")
		or target_node.is_in_group(&"acoustic_boxes")
		or target_node.is_in_group(&"destructible_props")
		or target_node.is_in_group(&"audio_logs")
	):
		return false
	var ttype: Variant = target_node.get(&"terminal_type")
	if (ttype is StringName or ttype is String) and not String(ttype).strip_edges().is_empty():
		return false
	var ptype: Variant = target_node.get(&"prop_type")
	if (ptype is StringName or ptype is String) and not String(ptype).strip_edges().is_empty():
		return false
	var lower_name: String = target_node.name.to_lower()
	for excluded: String in [
		"enemy", "stalker", "enforcer", "drone", "hound", "mortar", "pete",
		"vehicle", "scooter", "gator", "interceptor", "boilermaker",
		"callbox", "bluelight", "blue_light",
	]:
		if lower_name.contains(excluded):
			return false
	return true


func _on_hack_executed(target_node: Node3D, hack_action: StringName) -> void:
	if not _is_owned_active_mission():
		return
	if _current_step_index == STEP_BREACH_DOOR and hack_action != &"" and hack_action != &"callbox_heat_wipe":
		if _is_valid_breach_door_target(target_node):
			complete_current_step()
		return
	if _current_step_index == STEP_HACK_BLUELIGHT:
		if hack_action == &"callbox_heat_wipe":
			complete_current_step()
			return
		if target_node != null and is_instance_valid(target_node):
			if target_node.is_in_group(&"blue_light_callboxes") or target_node.is_in_group(&"callboxes"):
				complete_current_step()
				return
			var lower_name: String = target_node.name.to_lower()
			if lower_name.contains("callbox") or lower_name.contains("bluelight") or lower_name.contains("blue_light"):
				complete_current_step()


func _on_enemy_eliminated(enemy_type: StringName, _world_pos: Vector3, _bounty_credits: int) -> void:
	if not _is_owned_active_mission():
		return
	if _current_step_index == STEP_CLEAR_COURTYARD:
		report_courtyard_kill(enemy_type, 1)


func _on_heat_level_changed(stars: int, heat_score: float) -> void:
	if not _is_owned_active_mission():
		return
	if _current_step_index == STEP_HACK_BLUELIGHT and _waiting_for_heat_wipe:
		if stars == 0 and is_finite(heat_score) and heat_score <= 0.01 and _last_heat_stars >= 1:
			_waiting_for_heat_wipe = false
			_last_heat_stars = 0
			complete_current_step()
			return
	_last_heat_stars = stars


func _on_garage_opened(_vehicle_id: StringName) -> void:
	if not _is_owned_active_mission():
		return
	if _current_step_index == STEP_REACH_MOTOR_POOL:
		complete_current_step()


func _on_player_health_changed(current: float, _maximum: float, _armor: float) -> void:
	if not _is_owned_active_mission():
		return
	if is_finite(current) and current <= 0.0:
		fail_mission("player_died")


# ==============================================================================
# Dynamic Spawning, Broadcasts, Advisor, Heat & Service Helpers
# ==============================================================================

func _spawn_courtyard_squad_if_enabled() -> void:
	if _courtyard_spawned:
		return
	var parent_node: Node3D = _get_spawn_parent()
	if parent_node == null:
		return
	var scene_path: String = str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_STAR_STALKER, ""))
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return
	var res: Resource = ResourceLoader.load(scene_path)
	if not (res is PackedScene):
		return
	var packed: PackedScene = res as PackedScene
	var spawned_count: int = 0
	for i: int in range(COURTYARD_SPAWN_OFFSETS.size()):
		var inst: Node = packed.instantiate()
		if inst is Node3D:
			var n3d: Node3D = inst as Node3D
			n3d.name = "M01_StarStalker_%d" % i
			parent_node.add_child(n3d)
			if n3d.is_inside_tree():
				n3d.global_position = COURTYARD_SPAWN_OFFSETS[i]
			else:
				n3d.position = COURTYARD_SPAWN_OFFSETS[i]
			_spawned_nodes.append(n3d)
			spawned_count += 1
		elif inst != null:
			inst.free()
	if spawned_count > 0:
		_courtyard_spawned = true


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
	if min_stars >= 1:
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
			director.call(&"add_heat", target_score - current_score, &"m01_bhee_alert")
			return
	var gs: Object = _game_state()
	if gs != null and gs.has_method(&"set_heat_score"):
		gs.call(&"set_heat_score", target_score)


func _clear_heat() -> void:
	var director: Object = _campus_director()
	if director != null and director.has_method(&"clear_heat"):
		director.call(&"clear_heat")
		return
	var gs: Object = _game_state()
	if gs != null and gs.has_method(&"set_heat_score"):
		gs.call(&"set_heat_score", 0.0)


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
