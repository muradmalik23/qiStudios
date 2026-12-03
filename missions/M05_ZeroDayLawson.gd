extends RefCounted
## Story Mission M05: "Zero-Day at Lawson & Boilermaker Express" (&"M05_zero_day_lawson")
## Act II Finale — 90-Second Cryo-Transformer Siege & LOCOMOTIVE-VII Train Hijack.
## Steps:
##   0. ATTACH_SHUNTS       — Wire surge-breakers onto 3 Exterior 13.8 kV Cryo-Transformers
##   1. HOLD_THE_LINE       — Survive 90.0s siege keeping >= 1/3 Cryo-Transformers alive (0/3 fails cleanly)
##   2. BOARD_THE_SPECIAL   — EMP or CAN-Bus Hijack LOCOMOTIVE-VII roof sensor & board ([F] <= 6m)
##   3. RAM_THE_BARRICADES  — Drive Boilermaker Special through PUPD barricades to Knoy/BIDC Garage Bay
## Rewards: +1,500 Grit Tokens, unlocks &"veh_boilermaker_special",
##          mission_flags["hatch_lwsn_unlocked"] = true, mission_flags["hatch_anvil_unlocked"] = true.

const SchemasScript := preload("res://core/Schemas.gd")

const MISSION_ID: StringName = SchemasScript.MISSION_M05
const MISSION_TITLE: String = "Zero-Day at Lawson & Boilermaker Express"
const PREREQUISITE_MISSION_ID: StringName = SchemasScript.MISSION_M04
const CORONA_POSITION: Vector3 = Vector3(-205.0, 0.0, -45.0)
const REWARD_CREDITS: int = 1500

const STEP_ATTACH_SHUNTS: StringName = &"ATTACH_SHUNTS"
const STEP_HOLD_THE_LINE: StringName = &"HOLD_THE_LINE"
const STEP_BOARD_THE_SPECIAL: StringName = &"BOARD_THE_SPECIAL"
const STEP_RAM_THE_BARRICADES: StringName = &"RAM_THE_BARRICADES"

const TRANSFORMER_COUNT: int = 3
const INVALID_TRANSFORMER_INDEX: int = -2
const TRANSFORMER_MAX_HP: float = 100.0
const SIEGE_DURATION_SEC: float = 90.0
const SIEGE_TIMER_EPSILON: float = 1e-5
const BOARDING_MAX_DISTANCE_M: float = 6.0
const GARAGE_ARRIVAL_RADIUS_M: float = 28.0
const EMP_LOCOMOTIVE_PAD_M: float = 4.0
const LOCOMOTIVE_REBIND_MAX_DIST_M: float = 80.0

const COURTYARD_CENTER: Vector3 = SchemasScript.POS_LAWSON_TRANSFORMERS
const LOCOMOTIVE_APPROACH_POS: Vector3 = Vector3(-185.0, 0.0, -45.0)
const POS_KNOY_MOTOR_POOL: Vector3 = Vector3(215.0, 0.0, -140.0)
const KNOY_GARAGE_POS: Vector3 = SchemasScript.POS_KNOY_GARAGE_DOOR

const TRANSFORMER_POSITIONS: Array[Vector3] = [
	Vector3(-265.0, 0.0, -56.0),
	Vector3(-265.0, 0.0, -45.0),
	Vector3(-275.0, 0.0, -45.0),
]

const PA_VO_AUR_13_TEXT: String = (
	"Message for Computer Science majors sheltering in Lawson basement: Your improvised "
	+ "firewall script just suffered a Segmentation Fault (core dumped). Much like your "
	+ "CS 252 shell project, it appears you forgot to free your pointers—and now you have "
	+ "a memory leak, and a riot squad in the elevator."
)
const PA_VO_AUR_10_TEXT: String = (
	"Rise and shine, West Lafayette! It is 7:00 AM on a brisk December morning, which means "
	+ "the Boilermaker Special is departing the Armory at sixty-two miles per hour! If that "
	+ "cheerful 140-decibel locomotive horn didn't wake you from your unauthorized nap, its "
	+ "twin roof-mounted microwave crowd-dispersers certainly will. Choo-choo!"
)
const RADIO_SABLE_STATION: String = "99.9 FM — Radio Free Chauncey"
const RADIO_SABLE_EXPRESS_TEXT: String = (
	"SABLE: Zero-Day just hijacked LOCOMOTIVE-VII on University Street! Put that six-ton "
	+ "cowcatcher straight through every PUPD barricade to Torque's Knoy Garage Bay!"
)

# Public readable state properties (verified by E2E contracts — never collide with method names)
var current_step_id: StringName = STEP_ATTACH_SHUNTS
var is_failed: bool = false
var last_fail_reason: String = ""
var transformers_alive: int = TRANSFORMER_COUNT
var siege_time_remaining: float = SIEGE_DURATION_SEC
var siege_failed: bool = false
var siege_succeeded: bool = false
var hold_the_line_complete: bool = false
var roof_sensor_stunned: bool = false
var locomotive_unlocked: bool = false
var locomotive_boarded: bool = false
var shunts_attached: int = 0
var barricades_rammed: int = 0

# Internal lifecycle state
var _active: bool = false
var _completed: bool = false
var _current_step_index: int = 0
var _reward_granted: bool = false
var _completion_emitted: bool = false
var _shunt_flags: Array[bool] = [false, false, false]
var _transformer_hp: Array[float] = [TRANSFORMER_MAX_HP, TRANSFORMER_MAX_HP, TRANSFORMER_MAX_HP]
var _transformer_alive_flags: Array[bool] = [true, true, true]
var _steps: Array[Dictionary] = []
var _ctx: Dictionary = {}
var _locomotive: Node = null
var _locomotive_prior_locked: bool = false
var _locomotive_external: bool = false
var _locomotive_lock_overridden: bool = false
var _locomotive_explicit_bound: bool = false
var _in_signal_callback: bool = false
var _signal_callback_depth: int = 0
var _spawned_nodes: Array[Node] = []
var _connected_signals: Array[Dictionary] = []


func _init() -> void:
	_build_steps()


# ==============================================================================
# Uniform Mission Controller Metadata Interface (SCOPE.md §4)
# ==============================================================================

func get_mission_id() -> StringName:
	return MISSION_ID


func get_title() -> String:
	return MISSION_TITLE


func get_corona_position() -> Vector3:
	return CORONA_POSITION


func get_prerequisite_mission_id() -> StringName:
	return PREREQUISITE_MISSION_ID


func get_reward_credits() -> int:
	return REWARD_CREDITS


func get_steps() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for step_dict: Dictionary in _steps:
		out.append(step_dict.duplicate(true))
	return out


func get_step_specs() -> Array:
	var specs: Array = []
	for step_dict: Dictionary in _steps:
		var spec := SchemasScript.MissionStepSpec.new()
		spec.step_id = SchemasScript.safe_string_name(step_dict.get("step_id", &""), &"", true)
		spec.prompt = SchemasScript.safe_str(step_dict.get("prompt", ""), "")
		var wp_var: Variant = step_dict.get("target_pos", COURTYARD_CENTER)
		spec.target_pos = wp_var as Vector3 if wp_var is Vector3 else COURTYARD_CENTER
		spec.completion_type = SchemasScript.safe_string_name(step_dict.get("completion_type", &"reach_corona"), &"reach_corona", false)
		spec.required_count = SchemasScript.safe_int(step_dict.get("required_count", 1), 1)
		spec.optional_timer_sec = SchemasScript.safe_float(step_dict.get("optional_timer_sec", 0.0), 0.0)
		spec.advisor_cue_id = SchemasScript.safe_string_name(step_dict.get("advisor_cue_id", &""), &"", true)
		specs.append(spec)
	return specs


func get_current_step_index() -> int:
	return _current_step_index


func get_current_step() -> Dictionary:
	if _current_step_index >= 0 and _current_step_index < _steps.size():
		return _steps[_current_step_index].duplicate(true)
	return {}


func get_current_step_id() -> StringName:
	return current_step_id


func is_active() -> bool:
	return _active


func is_completed() -> bool:
	return _completed


func is_failed_state() -> bool:
	return is_failed


# ==============================================================================
# Lifecycle & State Machine
# ==============================================================================

func start_mission(ctx: Dictionary = {}) -> void:
	cleanup()
	_ctx = ctx.duplicate(false)
	_reset_internal_state()
	_active = true
	_completed = false
	is_failed = false
	last_fail_reason = ""

	var gs: Node = _resolve_game_state()
	if gs != null:
		gs.set(&"current_mission_id", MISSION_ID)
		gs.set(&"current_objective_index", 0)

	_connect_mission_signals()

	var step0: Dictionary = _steps[0]
	var bus: Node = _resolve_event_bus()
	if bus != null and bus.has_signal(&"mission_started"):
		bus.emit_signal(&"mission_started", MISSION_ID, MISSION_TITLE, str(step0.get("prompt", "")))

	_enter_step(0)


func advance_step(trigger: Variant = null) -> bool:
	if _completed:
		return false

	if trigger is Dictionary:
		var payload: Dictionary = trigger as Dictionary
		if payload.has("event"):
			var ev_sn: StringName = StringName(SchemasScript.safe_str(payload.get("event", ""), "").strip_edges().to_lower())
			match ev_sn:
				&"transformer_shunted", &"shunt_attached":
					var s_idx: int = -1
					if payload.has("shunt_index"):
						s_idx = _parse_transformer_index(payload.get("shunt_index", null), true)
					elif payload.has("transformer_index"):
						s_idx = _parse_transformer_index(payload.get("transformer_index", null), true)
					elif payload.has("terminal_id"):
						s_idx = _parse_transformer_index(payload.get("terminal_id", null), false)
					return attach_shunt(s_idx)
				&"transformer_destroyed":
					var d_idx: int = INVALID_TRANSFORMER_INDEX
					if payload.has("transformer_index"):
						d_idx = _parse_transformer_index(payload.get("transformer_index", null), false)
					elif payload.has("destroy_transformer"):
						d_idx = _parse_transformer_index(payload.get("destroy_transformer", null), false)
					elif payload.has("terminal_id"):
						d_idx = _parse_transformer_index(payload.get("terminal_id", null), false)
					return destroy_transformer(d_idx)
				&"prop_destroyed":
					var prop_type: StringName = StringName(SchemasScript.safe_str(payload.get("prop_type", ""), "").strip_edges().to_lower())
					if prop_type == &"barricade":
						if not _active or is_failed:
							return false
						notify_barricade_rammed()
						return true
					return false
				&"barricade_rammed":
					if not _active or is_failed:
						return false
					notify_barricade_rammed()
					return true
				&"garage_reached", &"garage_opened":
					var vid: StringName = SchemasScript.VEH_BOILERMAKER_SPECIAL
					if payload.has("vehicle_id"):
						var raw_vid: StringName = SchemasScript.safe_string_name(payload.get("vehicle_id", null), &"", true)
						if raw_vid != &"":
							vid = raw_vid
					return notify_garage_reached(vid)
				_:
					return false
		if payload.has("position"):
			var pos_var: Variant = payload.get("position")
			if pos_var is Vector3:
				return _handle_position_trigger(pos_var as Vector3)
			return false
		if payload.has("shunt_index"):
			return attach_shunt(_parse_transformer_index(payload.get("shunt_index", null), true))
		if payload.has("destroy_transformer"):
			return destroy_transformer(payload.get("destroy_transformer", null))
		if payload.has("siege_delta"):
			var delta_val: float = _parse_strict_float(payload.get("siege_delta", null), NAN)
			if not is_finite(delta_val) or delta_val < 0.0:
				return false
			if is_failed or siege_failed:
				return false
			if _active and _current_step_index != 1:
				return false
			advance_siege_timer(delta_val)
			return not is_failed
		if payload.has("step_id"):
			var sid_var: Variant = payload.get("step_id", null)
			if not (sid_var is StringName or sid_var is String):
				return false
			if String(sid_var).strip_edges().is_empty():
				return false
			return advance_step(sid_var)
		if payload.has("step_index"):
			var step_idx_val: int = _parse_strict_int(payload.get("step_index", null), -1)
			if step_idx_val < 0:
				return false
			return advance_step(step_idx_val)
		return false

	if trigger is Vector3:
		return _handle_position_trigger(trigger as Vector3)

	if trigger != null and not (trigger is int) and not (trigger is String) and not (trigger is StringName):
		return false
	if (trigger is String or trigger is StringName) and String(trigger).strip_edges().is_empty():
		return false
	if trigger is int and (trigger as int) < 0:
		return false

	if trigger is StringName or trigger is String:
		var token: String = String(trigger).strip_edges().to_upper()
		if token.is_empty():
			return false
		if token == "GARAGE_REACHED" or token == "GARAGE_OPENED":
			return notify_garage_reached(SchemasScript.VEH_BOILERMAKER_SPECIAL)
		if token == "BARRICADE_RAMMED":
			if not _active or is_failed:
				return false
			notify_barricade_rammed()
			return true
		if token == "SHUNT_ATTACHED" or token == "TRANSFORMER_SHUNTED":
			return attach_shunt(-1)
		if token == String(MISSION_ID).to_upper():
			if not _active:
				start_mission(_ctx)
			return complete_current_step()
		var target_idx: int = _find_step_index_by_id(token)
		if target_idx >= 0:
			if not _active:
				start_mission(_ctx)
			if target_idx == _current_step_index:
				return complete_current_step()
			return set_step(target_idx)
		return false

	if not _active:
		start_mission(_ctx)

	if trigger == null:
		return complete_current_step()

	if trigger is int:
		var idx: int = int(trigger)
		if idx == _current_step_index:
			return complete_current_step()
		if idx >= 0 and idx < _steps.size():
			return set_step(idx)
		if idx >= _steps.size():
			return _force_complete_from_current()
		return false

	return false


func complete_current_step() -> bool:
	if _completed:
		return false
	if not _active:
		start_mission(_ctx)

	match _current_step_index:
		0:
			for i: int in range(TRANSFORMER_COUNT):
				_shunt_flags[i] = true
			shunts_attached = TRANSFORMER_COUNT
			_steps[0]["current_count"] = TRANSFORMER_COUNT
			_steps[0]["completed"] = true
			_enter_step(1)
			return true
		1:
			if transformers_alive <= 0:
				siege_failed = true
				fail_mission("all_transformers_destroyed")
				return false
			siege_time_remaining = 0.0
			siege_succeeded = true
			hold_the_line_complete = true
			_steps[1]["current_count"] = 1
			_steps[1]["completed"] = true
			_enter_step(2)
			return true
		2:
			roof_sensor_stunned = true
			locomotive_unlocked = true
			locomotive_boarded = true
			if _locomotive != null and is_instance_valid(_locomotive):
				_locomotive.set(&"is_locked", false)
			_steps[2]["current_count"] = 1
			_steps[2]["completed"] = true
			_enter_step(3)
			return true
		3:
			_steps[3]["current_count"] = 1
			_steps[3]["completed"] = true
			_complete_mission()
			return true
		_:
			return false


func set_step(step_index_or_id: Variant) -> bool:
	var target_idx: int = _resolve_step_index(step_index_or_id)
	if target_idx < 0 or target_idx >= _steps.size():
		return false
	if not _active and not _completed:
		_ensure_active_without_full_restart()
	elif _completed:
		_completed = false
		_reward_granted = false
		_completion_emitted = false
		_active = true
		is_failed = false
		last_fail_reason = ""
		_connect_mission_signals()

	if target_idx < 3:
		barricades_rammed = 0
	if target_idx < 2:
		_restore_external_locomotive_lock()
		_locomotive = null
		_locomotive_external = false
		_locomotive_prior_locked = false
		_locomotive_lock_overridden = false
		_locomotive_explicit_bound = false
		_free_spawned_nodes(true)
		roof_sensor_stunned = false
		locomotive_unlocked = false
		locomotive_boarded = false
	if target_idx == 0:
		_shunt_flags = [false, false, false]
		shunts_attached = 0
		transformers_alive = TRANSFORMER_COUNT
		siege_time_remaining = SIEGE_DURATION_SEC
		siege_failed = false
		siege_succeeded = false
		hold_the_line_complete = false
		_transformer_hp = [TRANSFORMER_MAX_HP, TRANSFORMER_MAX_HP, TRANSFORMER_MAX_HP]
		_transformer_alive_flags = [true, true, true]

	for i: int in range(target_idx):
		_steps[i]["completed"] = true
		_steps[i]["current_count"] = SchemasScript.safe_int(_steps[i].get("required_count", 1), 1)
	if target_idx >= 1:
		for s: int in range(TRANSFORMER_COUNT):
			_shunt_flags[s] = true
		shunts_attached = TRANSFORMER_COUNT
	if target_idx >= 2:
		siege_failed = false
		siege_succeeded = true
		hold_the_line_complete = true
		siege_time_remaining = 0.0
		if transformers_alive <= 0:
			_transformer_alive_flags[0] = true
			_transformer_hp[0] = maxf(_transformer_hp[0], TRANSFORMER_MAX_HP)
			_recompute_transformers_alive()
	if target_idx >= 3:
		roof_sensor_stunned = true
		locomotive_unlocked = true
		locomotive_boarded = true
	for j: int in range(target_idx, _steps.size()):
		_steps[j]["completed"] = false
		_steps[j]["current_count"] = 0

	_enter_step(target_idx)
	return true


func jump_to_step(step_index_or_id: Variant) -> bool:
	return set_step(step_index_or_id)


func advance_to_step(step_index_or_id: Variant) -> bool:
	return set_step(step_index_or_id)


func step_mission(delta: float) -> void:
	if not _active or _completed:
		return
	if not is_finite(delta) or delta < 0.0:
		return
	if _current_step_index == 1:
		advance_siege_timer(delta)
	elif _current_step_index == 3:
		_poll_locomotive_extraction()


func tick(delta: float) -> void:
	step_mission(delta)


func update(delta: float) -> void:
	step_mission(delta)


func _handle_position_trigger(pos: Vector3) -> bool:
	if not _active or _completed or is_failed or not pos.is_finite():
		return false
	if _current_step_index == 3:
		if (
			pos.distance_to(POS_KNOY_MOTOR_POOL) <= GARAGE_ARRIVAL_RADIUS_M
			or pos.distance_to(KNOY_GARAGE_POS) <= GARAGE_ARRIVAL_RADIUS_M
		):
			return notify_garage_reached(SchemasScript.VEH_BOILERMAKER_SPECIAL)
	return false


func on_world_context_ready(ctx: Dictionary) -> void:
	for k: String in ["world", "spawn_parent", "enemies_root", "player"]:
		if ctx.has(k):
			_ctx[k] = ctx[k]
	if not _active or _completed or is_failed:
		return
	if _current_step_index == 2 and (_locomotive == null or not is_instance_valid(_locomotive)):
		_try_bind_or_spawn_locomotive()


func fail_mission(reason: String = "") -> void:
	var was_delegated: bool = _is_delegated_by_mission_manager()
	var delegated_mm: Node = _ctx.get("mission_manager", null) as Node if was_delegated else null
	_disconnect_all_signals()
	_active = false
	is_failed = true
	last_fail_reason = reason
	if _current_step_index == 1 or reason.to_lower().contains("transformer"):
		siege_failed = true
		siege_succeeded = false
		hold_the_line_complete = false
	roof_sensor_stunned = false
	locomotive_unlocked = false
	locomotive_boarded = false
	_current_step_index = 0
	current_step_id = &"FAILED"

	# Cleanly reset mission-local objective index while preserving all global progress
	# (grit_tokens, completed_missions, collected_audio_logs).
	var gs: Node = _resolve_game_state()
	if gs != null:
		var gs_mid: StringName = _safe_prop_sn(gs, &"current_mission_id")
		if gs_mid == MISSION_ID or gs_mid == &"":
			gs.set(&"current_objective_index", 0)
		if gs_mid == MISSION_ID:
			gs.set(&"current_mission_id", &"")

	cleanup()

	if was_delegated and delegated_mm != null and is_instance_valid(delegated_mm):
		if delegated_mm.has_method(&"notify_controller_failed"):
			delegated_mm.call(&"notify_controller_failed", MISSION_ID)


func reset_mission() -> void:
	_disconnect_all_signals()
	var gs: Node = _resolve_game_state()
	if gs != null:
		var gs_mid: StringName = _safe_prop_sn(gs, &"current_mission_id")
		if gs_mid == MISSION_ID or gs_mid == &"":
			gs.set(&"current_objective_index", 0)
		if gs_mid == MISSION_ID:
			gs.set(&"current_mission_id", &"")
	cleanup()
	_reset_internal_state()
	_active = false
	_completed = false
	is_failed = false
	last_fail_reason = ""
	_reward_granted = false
	_completion_emitted = false


func cleanup() -> void:
	_active = false
	_disconnect_all_signals()
	_restore_external_locomotive_lock()
	_locomotive = null
	_locomotive_external = false
	_locomotive_prior_locked = false
	_locomotive_lock_overridden = false
	_locomotive_explicit_bound = false
	_free_spawned_nodes(false)


func mark_completed_externally() -> void:
	_completion_emitted = true
	_completed = true
	_active = false
	is_failed = false
	current_step_id = &"COMPLETED"
	if _locomotive != null and is_instance_valid(_locomotive):
		_locomotive.set(&"is_locked", false)
		if _spawned_nodes.has(_locomotive):
			_spawned_nodes.erase(_locomotive)
	_locomotive_lock_overridden = false
	_locomotive_explicit_bound = false
	cleanup()


func restore_from_state(step_index: int = 0, ctx: Dictionary = {}) -> void:
	cleanup()
	_ctx = ctx.duplicate(false)
	_reset_internal_state()
	_active = true
	_completed = false
	is_failed = false
	last_fail_reason = ""
	var target_idx: int = clampi(step_index, 0, _steps.size() - 1)
	_current_step_index = target_idx
	current_step_id = SchemasScript.safe_string_name(_steps[target_idx].get("step_id", STEP_ATTACH_SHUNTS), STEP_ATTACH_SHUNTS, false)
	for i: int in range(target_idx):
		_steps[i]["completed"] = true
		_steps[i]["current_count"] = SchemasScript.safe_int(_steps[i].get("required_count", 1), 1)
	if target_idx >= 1:
		for s: int in range(TRANSFORMER_COUNT):
			_shunt_flags[s] = true
		shunts_attached = TRANSFORMER_COUNT
	if target_idx >= 2:
		siege_failed = false
		siege_succeeded = true
		hold_the_line_complete = true
		siege_time_remaining = 0.0
	if target_idx >= 3:
		roof_sensor_stunned = true
		locomotive_unlocked = true
		locomotive_boarded = true
	_connect_mission_signals()


# ==============================================================================
# M05-Specific Gameplay & E2E Contract Methods
# ==============================================================================

func start_hold_the_line() -> void:
	# Self-initializes cleanly even when invoked directly without start_mission() (t2_f18_m05).
	cleanup()
	_build_steps()
	_active = true
	_completed = false
	_reward_granted = false
	_completion_emitted = false
	is_failed = false
	last_fail_reason = ""
	siege_failed = false
	siege_succeeded = false
	hold_the_line_complete = false
	roof_sensor_stunned = false
	locomotive_unlocked = false
	locomotive_boarded = false
	barricades_rammed = 0
	transformers_alive = TRANSFORMER_COUNT
	siege_time_remaining = SIEGE_DURATION_SEC
	_transformer_hp = [TRANSFORMER_MAX_HP, TRANSFORMER_MAX_HP, TRANSFORMER_MAX_HP]
	_transformer_alive_flags = [true, true, true]
	_shunt_flags = [true, true, true]
	shunts_attached = TRANSFORMER_COUNT
	_steps[0]["current_count"] = TRANSFORMER_COUNT
	_steps[0]["completed"] = true
	_connect_mission_signals()
	_enter_step(1)


func begin_siege() -> void:
	start_hold_the_line()


func start_siege() -> void:
	start_hold_the_line()


func reset_siege() -> void:
	start_hold_the_line()


func attach_shunt(index: int = -1) -> bool:
	if _completed or is_failed:
		return false
	if index < -1 or index >= TRANSFORMER_COUNT:
		return false
	if _active and _current_step_index != 0:
		return false
	if not _active:
		start_mission(_ctx)
	if _current_step_index != 0:
		return false

	var idx: int = index
	if idx == -1:
		for i: int in range(TRANSFORMER_COUNT):
			if not _shunt_flags[i]:
				idx = i
				break
	if idx < 0 or idx >= TRANSFORMER_COUNT:
		return false
	if _shunt_flags[idx]:
		return false

	_shunt_flags[idx] = true
	shunts_attached = 0
	for flag: bool in _shunt_flags:
		if flag:
			shunts_attached += 1
	_steps[0]["current_count"] = shunts_attached
	_steps[0]["target_pos"] = _get_next_shunt_waypoint()
	_steps[0]["waypoint"] = _steps[0]["target_pos"]

	if shunts_attached >= TRANSFORMER_COUNT:
		_steps[0]["completed"] = true
		_enter_step(1)
	else:
		_emit_objective_updated(0)
	return true


func shunt_transformer(index: int = -1) -> bool:
	return attach_shunt(index)


func destroy_transformer(index_or_id: Variant, damage: float = 99999.0) -> bool:
	var idx: int = _parse_transformer_index(index_or_id, false)
	var dmg: float = damage if (is_finite(damage) and damage > 0.0) else 99999.0
	return damage_transformer(idx, dmg)


func damage_transformer(index: int, damage: float) -> bool:
	if not is_finite(damage) or damage <= 0.0:
		return false
	if index < 0 or index >= TRANSFORMER_COUNT:
		return false
	if is_failed or _completed:
		return false
	if siege_succeeded or hold_the_line_complete:
		return false
	if _active and _current_step_index != 1:
		return false
	if not _active:
		start_hold_the_line()
	if _current_step_index != 1:
		return false
	if not _transformer_alive_flags[index]:
		return false

	_transformer_hp[index] = maxf(0.0, _transformer_hp[index] - damage)
	if _transformer_hp[index] <= 0.0:
		_transformer_alive_flags[index] = false
		_recompute_transformers_alive()
		if transformers_alive <= 0:
			siege_time_remaining = 0.0
			siege_failed = true
			siege_succeeded = false
			hold_the_line_complete = false
			fail_mission("all_transformers_destroyed")
	return true


func on_transformer_destroyed(index_or_id: Variant) -> bool:
	return destroy_transformer(index_or_id, 99999.0)


func advance_siege_timer(delta_sec: float) -> StringName:
	if not is_finite(delta_sec) or delta_sec < 0.0:
		return evaluate_siege_state()
	if is_failed or siege_failed:
		return &"FAILED"
	if siege_succeeded or hold_the_line_complete:
		return current_step_id
	if not _active and not _completed:
		start_hold_the_line()
	if _current_step_index != 1:
		return current_step_id

	if transformers_alive <= 0:
		siege_time_remaining = 0.0
		siege_failed = true
		fail_mission("all_transformers_destroyed")
		return &"FAILED"

	siege_time_remaining = maxf(0.0, siege_time_remaining - delta_sec)
	if siege_time_remaining <= SIEGE_TIMER_EPSILON:
		siege_time_remaining = 0.0
		if transformers_alive >= 1:
			siege_succeeded = true
			hold_the_line_complete = true
			_steps[1]["current_count"] = 1
			_steps[1]["completed"] = true
			_enter_step(2)
			return STEP_BOARD_THE_SPECIAL
		siege_failed = true
		fail_mission("all_transformers_destroyed")
		return &"FAILED"
	return current_step_id


func tick_siege(delta_sec: float) -> StringName:
	return advance_siege_timer(delta_sec)


func update_siege(delta_sec: float) -> StringName:
	return advance_siege_timer(delta_sec)


func evaluate_siege_state() -> StringName:
	if is_failed or siege_failed or transformers_alive <= 0:
		return &"FAILED"
	if siege_succeeded or hold_the_line_complete:
		if _current_step_index == 2:
			return STEP_BOARD_THE_SPECIAL
		return current_step_id
	return current_step_id


func get_siege_result() -> StringName:
	return evaluate_siege_state()


func stun_locomotive_roof_sensor(source: StringName = &"emp") -> bool:
	if is_failed or _completed:
		return false
	roof_sensor_stunned = true
	locomotive_unlocked = true
	if _locomotive != null and is_instance_valid(_locomotive):
		_locomotive.set(&"is_locked", false)
		if _locomotive_external:
			_locomotive_lock_overridden = true
		if source == &"emp" and _locomotive.has_method(&"apply_emp"):
			_locomotive.call(&"apply_emp", 4.0, 0.0, null)
		elif source == SchemasScript.HACK_CAN_HIJACK and _locomotive.has_method(&"apply_quickhack"):
			_locomotive.call(
				&"apply_quickhack",
				SchemasScript.HACK_CAN_HIJACK,
				null,
				{"brake_sec": 2.5, "unlock_sec": 12.0}
			)
	return true


func unlock_locomotive_sensor(source: StringName = &"emp") -> bool:
	return stun_locomotive_roof_sensor(source)


func board_locomotive(distance_m: float = 0.0) -> bool:
	if is_failed or _completed:
		return false
	if not is_finite(distance_m) or distance_m < 0.0 or distance_m > BOARDING_MAX_DISTANCE_M:
		return false
	if not roof_sensor_stunned and not locomotive_unlocked:
		return false
	if _active and _current_step_index < 2:
		return false
	if not _active:
		set_step(2)
		roof_sensor_stunned = true
		locomotive_unlocked = true
		if _locomotive != null and is_instance_valid(_locomotive):
			_locomotive.set(&"is_locked", false)
	locomotive_boarded = true
	if _current_step_index == 2:
		_steps[2]["current_count"] = 1
		_steps[2]["completed"] = true
		_enter_step(3)
	return true


func notify_barricade_rammed(barricade: Node = null) -> void:
	barricades_rammed += 1
	if barricade != null and is_instance_valid(barricade):
		if barricade.has_method(&"take_damage"):
			barricade.call(&"take_damage", 9999.0, Vector3.ZERO, Vector3.ZERO, &"ram")
		elif barricade.has_method(&"apply_damage"):
			barricade.call(&"apply_damage", 9999.0, Vector3.ZERO, _locomotive, &"ram", false)


func notify_garage_reached(vehicle_id: StringName = SchemasScript.VEH_BOILERMAKER_SPECIAL) -> bool:
	if is_failed:
		return false
	if _completed:
		return true
	if vehicle_id != SchemasScript.VEH_BOILERMAKER_SPECIAL:
		return false
	if not _active:
		set_step(3)
	if _current_step_index == 3:
		_steps[3]["current_count"] = 1
		_steps[3]["completed"] = true
		_complete_mission()
		return true
	return false


func notify_knoy_bay_reached() -> bool:
	return notify_garage_reached(SchemasScript.VEH_BOILERMAKER_SPECIAL)


func bind_locomotive(locomotive_node: Node) -> void:
	if locomotive_node != null and is_instance_valid(locomotive_node) and not locomotive_node.is_queued_for_deletion():
		_restore_external_locomotive_lock()
		_locomotive = locomotive_node
		_locomotive_external = not _spawned_nodes.has(locomotive_node)
		_locomotive_prior_locked = _safe_prop_bool(locomotive_node, &"is_locked", false)
		_locomotive_lock_overridden = false
		_locomotive_explicit_bound = _locomotive_external


func get_locomotive() -> Node:
	if _locomotive != null and is_instance_valid(_locomotive):
		return _locomotive
	return null


func on_hack_executed(target_node: Node3D, hack_action: StringName) -> void:
	_signal_callback_depth += 1
	_in_signal_callback = true
	_handle_hack_executed(target_node, hack_action)
	_signal_callback_depth = maxi(0, _signal_callback_depth - 1)
	_in_signal_callback = _signal_callback_depth > 0


func _handle_hack_executed(target_node: Node3D, hack_action: StringName) -> void:
	if not _active or _completed or _current_step_index != 2:
		return
	if hack_action != SchemasScript.HACK_CAN_HIJACK and hack_action != SchemasScript.HACK_SHORT_CIRCUIT:
		return
	var is_locomotive_target: bool = false
	if target_node != null and is_instance_valid(target_node):
		if target_node == _locomotive:
			is_locomotive_target = true
		elif _safe_prop_sn(target_node, &"vehicle_spec_id") == SchemasScript.VEH_BOILERMAKER_SPECIAL:
			_restore_external_locomotive_lock()
			_locomotive = target_node
			_locomotive_external = not _spawned_nodes.has(target_node)
			_locomotive_prior_locked = _safe_prop_bool(target_node, &"is_locked", false)
			_locomotive_lock_overridden = false
			_locomotive_explicit_bound = false
			is_locomotive_target = true
	if is_locomotive_target:
		stun_locomotive_roof_sensor(hack_action)


func on_vehicle_entered(vehicle: Node3D, vehicle_spec_id: StringName) -> void:
	_signal_callback_depth += 1
	_in_signal_callback = true
	_handle_vehicle_entered(vehicle, vehicle_spec_id)
	_signal_callback_depth = maxi(0, _signal_callback_depth - 1)
	_in_signal_callback = _signal_callback_depth > 0


func _handle_vehicle_entered(vehicle: Node3D, vehicle_spec_id: StringName) -> void:
	if not _active or _completed or _current_step_index != 2:
		return
	if vehicle_spec_id != SchemasScript.VEH_BOILERMAKER_SPECIAL:
		return
	if vehicle != null and is_instance_valid(vehicle) and vehicle != _locomotive:
		_restore_external_locomotive_lock()
		_locomotive = vehicle
		_locomotive_external = not _spawned_nodes.has(vehicle)
		_locomotive_prior_locked = _safe_prop_bool(vehicle, &"is_locked", false)
		_locomotive_lock_overridden = false
		_locomotive_explicit_bound = false
	roof_sensor_stunned = true
	locomotive_unlocked = true
	locomotive_boarded = true
	_steps[2]["current_count"] = 1
	_steps[2]["completed"] = true
	_enter_step(3)


# ==============================================================================
# Internal Step Transitions, Spawning & Completion
# ==============================================================================

func _build_steps() -> void:
	# Prompt Safety (ProfessorWittAdvisor Trap #3):
	# Steps 0-1 prompts MUST NOT contain "board_the_special", "locomotive", "board",
	# "special", or "train" so witt_m05_lawson_siege fires ONLY on Step 2!
	_steps = [
		{
			"index": 0,
			"step_id": STEP_ATTACH_SHUNTS,
			"id": STEP_ATTACH_SHUNTS,
			"prompt": "Wire surge-breakers onto all 3 Exterior 13.8 kV Cryo-Transformers in the Lawson West Courtyard",
			"objective_text": "Wire surge-breakers onto all 3 Exterior 13.8 kV Cryo-Transformers in the Lawson West Courtyard",
			"target_pos": TRANSFORMER_POSITIONS[0],
			"waypoint": TRANSFORMER_POSITIONS[0],
			"completion_type": &"hack_count",
			"required_count": TRANSFORMER_COUNT,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"advisor_cue_id": &"",
			"pa_broadcast_id": &"",
			"completed": false,
		},
		{
			"index": 1,
			"step_id": STEP_HOLD_THE_LINE,
			"id": STEP_HOLD_THE_LINE,
			"prompt": "Defend Lawson West Courtyard for 90 seconds while Dr. Vance compiles the root exploit (keep at least 1/3 Cryo-Transformers intact)",
			"objective_text": "Defend Lawson West Courtyard for 90 seconds while Dr. Vance compiles the root exploit (keep at least 1/3 Cryo-Transformers intact)",
			"target_pos": COURTYARD_CENTER,
			"waypoint": COURTYARD_CENTER,
			"completion_type": &"survive_timer",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": SIEGE_DURATION_SEC,
			"advisor_cue_id": &"",
			"pa_broadcast_id": &"VO_PA_AUR_13",
			"completed": false,
		},
		{
			"index": 2,
			"step_id": STEP_BOARD_THE_SPECIAL,
			"id": STEP_BOARD_THE_SPECIAL,
			"prompt": "LOCOMOTIVE-VII incoming! EMP or CAN-Bus Hijack its roof sensor and board the Boilermaker Special [F]",
			"objective_text": "LOCOMOTIVE-VII incoming! EMP or CAN-Bus Hijack its roof sensor and board the Boilermaker Special [F]",
			"target_pos": LOCOMOTIVE_APPROACH_POS,
			"waypoint": LOCOMOTIVE_APPROACH_POS,
			"completion_type": &"hijack_vehicle",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"advisor_cue_id": SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
			"pa_broadcast_id": &"VO_PA_AUR_10",
			"completed": false,
		},
		{
			"index": 3,
			"step_id": STEP_RAM_THE_BARRICADES,
			"id": STEP_RAM_THE_BARRICADES,
			"prompt": "Drive the Boilermaker Special down University St to State St and N. Grant St, ramming PUPD barricades into Torque's Knoy/BIDC Garage Bay",
			"objective_text": "Drive the Boilermaker Special down University St to State St and N. Grant St, ramming PUPD barricades into Torque's Knoy/BIDC Garage Bay",
			"target_pos": KNOY_GARAGE_POS,
			"waypoint": KNOY_GARAGE_POS,
			"completion_type": &"drive_vehicle_to",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"advisor_cue_id": &"",
			"pa_broadcast_id": &"",
			"completed": false,
		},
	]


func _reset_internal_state() -> void:
	_build_steps()
	_current_step_index = 0
	current_step_id = STEP_ATTACH_SHUNTS
	transformers_alive = TRANSFORMER_COUNT
	siege_time_remaining = SIEGE_DURATION_SEC
	siege_failed = false
	siege_succeeded = false
	hold_the_line_complete = false
	roof_sensor_stunned = false
	locomotive_unlocked = false
	locomotive_boarded = false
	shunts_attached = 0
	barricades_rammed = 0
	_shunt_flags = [false, false, false]
	_transformer_hp = [TRANSFORMER_MAX_HP, TRANSFORMER_MAX_HP, TRANSFORMER_MAX_HP]
	_transformer_alive_flags = [true, true, true]
	_reward_granted = false
	_completion_emitted = false


func _ensure_active_without_full_restart() -> void:
	_active = true
	_completion_emitted = false
	is_failed = false
	last_fail_reason = ""
	var gs: Node = _resolve_game_state()
	if gs != null:
		gs.set(&"current_mission_id", MISSION_ID)
	_connect_mission_signals()


func _enter_step(step_index: int) -> void:
	_current_step_index = clampi(step_index, 0, _steps.size() - 1)
	var step_dict: Dictionary = _steps[_current_step_index]
	current_step_id = SchemasScript.safe_string_name(step_dict.get("step_id", STEP_ATTACH_SHUNTS), STEP_ATTACH_SHUNTS, false)

	var gs: Node = _resolve_game_state()
	if gs != null:
		gs.set(&"current_mission_id", MISSION_ID)
		gs.set(&"current_objective_index", _current_step_index)

	match _current_step_index:
		0:
			step_dict["target_pos"] = _get_next_shunt_waypoint()
			step_dict["waypoint"] = step_dict["target_pos"]
			_emit_objective_updated(0)
		1:
			transformers_alive = TRANSFORMER_COUNT
			siege_time_remaining = SIEGE_DURATION_SEC
			siege_failed = false
			siege_succeeded = false
			hold_the_line_complete = false
			_transformer_hp = [TRANSFORMER_MAX_HP, TRANSFORMER_MAX_HP, TRANSFORMER_MAX_HP]
			_transformer_alive_flags = [true, true, true]
			_emit_objective_updated(1)
			_broadcast_pa("AURELIUS", PA_VO_AUR_13_TEXT, 2, 6.5)
		2:
			_enter_step_board_the_special()
		3:
			if _locomotive == null or not is_instance_valid(_locomotive):
				var ctx_loco_var: Variant = _ctx.get("locomotive", null)
				if is_instance_valid(ctx_loco_var) and ctx_loco_var is Node:
					var ctx_loco: Node = ctx_loco_var as Node
					if not ctx_loco.is_queued_for_deletion():
						bind_locomotive(ctx_loco)
			_emit_objective_updated(3)
			_trigger_sable_radio_hype()
			_emit_cutscene_cue(&"m05_locomotive_heist", {
				"mission_id": MISSION_ID,
				"vehicle_id": SchemasScript.VEH_BOILERMAKER_SPECIAL,
			})


func _enter_step_board_the_special() -> void:
	roof_sensor_stunned = false
	locomotive_unlocked = false
	locomotive_boarded = false
	_try_bind_or_spawn_locomotive()

	var audio: Node = _resolve_audio_synthesizer()
	if audio != null and audio.has_method(&"trigger_train_horn"):
		audio.call(&"trigger_train_horn", LOCOMOTIVE_APPROACH_POS)

	_emit_objective_updated(2)
	_broadcast_pa("AURELIUS", PA_VO_AUR_10_TEXT, 3, 7.0)

	var advisor: Node = _resolve_advisor()
	if advisor != null and advisor.has_method(&"trigger_cue"):
		advisor.call(&"trigger_cue", SchemasScript.WITT_CUE_M05_LAWSON_SIEGE, false)


func _trigger_sable_radio_hype() -> void:
	var audio: Node = _resolve_audio_synthesizer()
	if audio != null and audio.has_method(&"set_radio_station"):
		audio.call(&"set_radio_station", RADIO_SABLE_STATION, RADIO_SABLE_EXPRESS_TEXT)
	else:
		var bus: Node = _resolve_event_bus()
		if bus != null and bus.has_signal(&"radio_station_changed"):
			bus.emit_signal(&"radio_station_changed", RADIO_SABLE_STATION, RADIO_SABLE_EXPRESS_TEXT)


func _complete_mission() -> void:
	if _completed:
		return

	var gs: Node = _resolve_game_state()
	if gs != null:
		var already_completed_before: bool = false
		if gs.has_method(&"is_mission_completed"):
			already_completed_before = SchemasScript.safe_bool(gs.call(&"is_mission_completed", MISSION_ID), false)

		if gs.has_method(&"unlock_vehicle"):
			gs.call(&"unlock_vehicle", SchemasScript.VEH_BOILERMAKER_SPECIAL)
		if gs.has_method(&"set_mission_flag"):
			gs.call(&"set_mission_flag", "hatch_lwsn_unlocked", true)
			gs.call(&"set_mission_flag", "hatch_anvil_unlocked", true)

		if not _reward_granted and not already_completed_before:
			_reward_granted = true
			if gs.has_method(&"add_grit_tokens"):
				gs.call(&"add_grit_tokens", REWARD_CREDITS)

		if gs.has_method(&"mark_mission_completed"):
			gs.call(&"mark_mission_completed", MISSION_ID)
		elif _safe_prop_sn(gs, &"current_mission_id") == MISSION_ID:
			gs.set(&"current_mission_id", &"")
			gs.set(&"current_objective_index", 0)
	else:
		_reward_granted = true

	# Keep the player's newly unlocked Boilermaker Special intact & unlocked in live world after win.
	if _locomotive != null and is_instance_valid(_locomotive):
		_locomotive.set(&"is_locked", false)
		if _spawned_nodes.has(_locomotive):
			_spawned_nodes.erase(_locomotive)
	_locomotive_lock_overridden = false
	_locomotive_explicit_bound = false

	_active = false
	_completed = true
	current_step_id = &"COMPLETED"
	_disconnect_all_signals()

	var defer_emit: bool = SchemasScript.safe_bool(_ctx.get("defer_completion_emit", false), false)
	if not defer_emit and not _completion_emitted:
		_completion_emitted = true
		var bus: Node = _resolve_event_bus()
		if bus != null and bus.has_signal(&"mission_completed"):
			bus.emit_signal(&"mission_completed", MISSION_ID, REWARD_CREDITS)


func _restore_external_locomotive_lock() -> void:
	if _locomotive != null and is_instance_valid(_locomotive) and _locomotive_external and _locomotive_lock_overridden:
		_locomotive.set(&"is_locked", _locomotive_prior_locked)
	_locomotive_lock_overridden = false


func _bind_external_locomotive_locked(node: Node) -> void:
	_locomotive = node
	_locomotive_external = true
	_locomotive_prior_locked = _safe_prop_bool(node, &"is_locked", false)
	_locomotive.set(&"is_locked", true)
	_locomotive_lock_overridden = true


func _try_bind_or_spawn_locomotive() -> void:
	var preserved_explicit_loco: Node = null
	if _locomotive_explicit_bound and _locomotive_external and _locomotive != null and is_instance_valid(_locomotive) and not _locomotive.is_queued_for_deletion():
		var is_dest: bool = _locomotive.has_method(&"is_destroyed") and SchemasScript.safe_bool(_locomotive.call(&"is_destroyed"), false)
		if not is_dest:
			preserved_explicit_loco = _locomotive
	_restore_external_locomotive_lock()
	if _locomotive != null and is_instance_valid(_locomotive) and _spawned_nodes.has(_locomotive):
		_spawned_nodes.erase(_locomotive)
		_free_node_safe(_locomotive, true)
	_locomotive = null
	_locomotive_external = false
	_locomotive_prior_locked = false
	_locomotive_lock_overridden = false
	_locomotive_explicit_bound = false

	if preserved_explicit_loco != null:
		_bind_external_locomotive_locked(preserved_explicit_loco)
		_locomotive_explicit_bound = true
		return

	var ctx_loco_var: Variant = _ctx.get("locomotive", null)
	if is_instance_valid(ctx_loco_var) and ctx_loco_var is Node:
		var ctx_loco: Node = ctx_loco_var as Node
		if not ctx_loco.is_queued_for_deletion():
			_bind_external_locomotive_locked(ctx_loco)
			return

	var spawn_parent: Node = _resolve_spawn_parent()

	# Full scan across group &"vehicles" (NO premature break!):
	# Priority: (1) closest nearby <= 80m -> (2) closest driven -> (3) spawn dedicated -> (4) reposition distant.
	var best_nearby: Node = null
	var best_nearby_dist: float = INF
	var best_driven: Node = null
	var best_driven_dist: float = INF
	var best_distant: Node = null
	var best_distant_dist: float = INF

	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var vehicles: Array[Node] = (ml as SceneTree).get_nodes_in_group(&"vehicles")
		for v: Node in vehicles:
			if v == null or not is_instance_valid(v) or v.is_queued_for_deletion():
				continue
			if _safe_prop_sn(v, &"vehicle_spec_id") != SchemasScript.VEH_BOILERMAKER_SPECIAL:
				continue
			if v.has_method(&"is_destroyed") and SchemasScript.safe_bool(v.call(&"is_destroyed"), false):
				continue
			var has_driver_now: bool = SchemasScript.safe_bool(v.call(&"has_driver"), false) if v.has_method(&"has_driver") else false
			var v_dist: float = 0.0
			if v is Node3D:
				var v_n3: Node3D = v as Node3D
				var v_pos: Vector3 = v_n3.global_position if v_n3.is_inside_tree() else v_n3.position
				if not v_pos.is_finite():
					continue
				v_dist = v_pos.distance_to(LOCOMOTIVE_APPROACH_POS)
			if v_dist <= LOCOMOTIVE_REBIND_MAX_DIST_M:
				if v_dist < best_nearby_dist:
					best_nearby_dist = v_dist
					best_nearby = v
			elif has_driver_now:
				if v_dist < best_driven_dist:
					best_driven_dist = v_dist
					best_driven = v
			else:
				if v_dist < best_distant_dist:
					best_distant_dist = v_dist
					best_distant = v

	if best_nearby != null:
		_bind_external_locomotive_locked(best_nearby)
		return
	if best_driven != null:
		_bind_external_locomotive_locked(best_driven)
		return

	if spawn_parent != null:
		var loco_path: String = str(SchemasScript.VEHICLE_SCENE_PATHS.get(SchemasScript.VEH_BOILERMAKER_SPECIAL, ""))
		if not loco_path.is_empty() and ResourceLoader.exists(loco_path):
			var res: Resource = load(loco_path)
			if res is PackedScene:
				var loco_node: Node = (res as PackedScene).instantiate()
				if loco_node != null:
					spawn_parent.add_child(loco_node)
					if loco_node is Node3D:
						var loco_n3: Node3D = loco_node as Node3D
						var target_spawn_pos: Vector3 = LOCOMOTIVE_APPROACH_POS + Vector3(0.0, 0.5, 0.0)
						if loco_n3.is_inside_tree():
							loco_n3.global_position = target_spawn_pos
						else:
							loco_n3.position = target_spawn_pos
					loco_node.set(&"is_locked", true)
					_locomotive = loco_node
					_locomotive_external = false
					_locomotive_prior_locked = false
					_locomotive_lock_overridden = true
					_spawned_nodes.append(loco_node)
					return

	if best_distant != null:
		if best_distant is Node3D:
			var target_pos: Vector3 = LOCOMOTIVE_APPROACH_POS + Vector3(0.0, 0.5, 0.0)
			var vn3: Node3D = best_distant as Node3D
			if vn3.is_inside_tree():
				vn3.global_position = target_pos
			else:
				vn3.position = target_pos
			if best_distant is RigidBody3D:
				var rb: RigidBody3D = best_distant as RigidBody3D
				rb.linear_velocity = Vector3.ZERO
				rb.angular_velocity = Vector3.ZERO
		_bind_external_locomotive_locked(best_distant)


func _poll_locomotive_extraction() -> void:
	if _locomotive == null or not is_instance_valid(_locomotive):
		return
	if _locomotive.has_method(&"is_destroyed") and SchemasScript.safe_bool(_locomotive.call(&"is_destroyed"), false):
		fail_mission("locomotive_destroyed")
		return
	if _locomotive is Node3D:
		var loco_n3: Node3D = _locomotive as Node3D
		var loco_pos: Vector3 = loco_n3.global_position if loco_n3.is_inside_tree() else loco_n3.position
		if (
			loco_pos.distance_to(KNOY_GARAGE_POS) <= GARAGE_ARRIVAL_RADIUS_M
			or loco_pos.distance_to(POS_KNOY_MOTOR_POOL) <= GARAGE_ARRIVAL_RADIUS_M
		):
			notify_garage_reached(SchemasScript.VEH_BOILERMAKER_SPECIAL)


func _recompute_transformers_alive() -> void:
	var alive: int = 0
	for flag: bool in _transformer_alive_flags:
		if flag:
			alive += 1
	transformers_alive = alive


func _get_next_shunt_waypoint() -> Vector3:
	for i: int in range(TRANSFORMER_COUNT):
		if not _shunt_flags[i]:
			return TRANSFORMER_POSITIONS[i]
	return COURTYARD_CENTER


func _force_complete_from_current() -> bool:
	var safety: int = 0
	while not _completed and safety < 8:
		if not complete_current_step():
			break
		safety += 1
	return _completed


# ==============================================================================
# EventBus Signal Wiring (Trap #5 EMP + CAN-Bus Locomotive Unlock)
# ==============================================================================

func _connect_mission_signals() -> void:
	var bus: Node = _resolve_event_bus()
	if bus == null:
		return
	_connect_signal_once(bus, &"emp_detonated", Callable(self, &"_on_eventbus_emp_detonated"))
	_connect_signal_once(bus, &"hack_executed", Callable(self, &"_on_eventbus_hack_executed"))
	_connect_signal_once(bus, &"vehicle_entered", Callable(self, &"_on_eventbus_vehicle_entered"))
	_connect_signal_once(bus, &"garage_opened", Callable(self, &"_on_eventbus_garage_opened"))
	_connect_signal_once(bus, &"player_health_changed", Callable(self, &"_on_eventbus_player_health_changed"))
	_connect_signal_once(bus, &"mission_completed", Callable(self, &"_on_eventbus_mission_completed"))


func _connect_signal_once(emitter: Object, sig_name: StringName, cb: Callable) -> void:
	if emitter == null or not is_instance_valid(emitter):
		return
	if not emitter.has_signal(sig_name):
		return
	if not emitter.is_connected(sig_name, cb):
		emitter.connect(sig_name, cb)
		_connected_signals.append({"emitter": emitter, "signal": sig_name, "callable": cb})


func _disconnect_all_signals() -> void:
	for entry: Dictionary in _connected_signals:
		var emitter_var: Variant = entry.get("emitter", null)
		var sig_name: StringName = SchemasScript.safe_string_name(entry.get("signal", &""), &"", true)
		var cb_var: Variant = entry.get("callable", Callable())
		if is_instance_valid(emitter_var) and emitter_var is Object and cb_var is Callable:
			var emitter: Object = emitter_var as Object
			var cb: Callable = cb_var as Callable
			if emitter.is_connected(sig_name, cb):
				emitter.disconnect(sig_name, cb)
	_connected_signals.clear()


func _on_eventbus_emp_detonated(world_pos: Vector3, radius: float) -> void:
	_signal_callback_depth += 1
	_in_signal_callback = true
	_handle_emp_detonated(world_pos, radius)
	_signal_callback_depth = maxi(0, _signal_callback_depth - 1)
	_in_signal_callback = _signal_callback_depth > 0


func _handle_emp_detonated(world_pos: Vector3, radius: float) -> void:
	if not _active or _completed or _current_step_index != 2:
		return
	if not world_pos.is_finite():
		return
	var safe_radius: float = maxf(radius if is_finite(radius) else 8.0, 8.0) + EMP_LOCOMOTIVE_PAD_M
	var loco_pos: Vector3 = LOCOMOTIVE_APPROACH_POS
	if _locomotive != null and is_instance_valid(_locomotive) and _locomotive is Node3D:
		var loco_n3: Node3D = _locomotive as Node3D
		loco_pos = loco_n3.global_position if loco_n3.is_inside_tree() else loco_n3.position
	if world_pos.distance_to(loco_pos) <= safe_radius:
		# Trap #5 Fix: VehicleController.apply_emp() does not clear is_locked — M05 clears it!
		stun_locomotive_roof_sensor(&"emp")


func _on_eventbus_hack_executed(target_node: Node3D, hack_action: StringName) -> void:
	if _is_delegated_by_mission_manager():
		return
	on_hack_executed(target_node, hack_action)


func _on_eventbus_vehicle_entered(vehicle: Node3D, vehicle_spec_id: StringName) -> void:
	if _is_delegated_by_mission_manager():
		return
	on_vehicle_entered(vehicle, vehicle_spec_id)


func _on_eventbus_garage_opened(_vehicle_id: StringName) -> void:
	if not _active or _completed or is_failed or _current_step_index != 3:
		return
	_signal_callback_depth += 1
	_in_signal_callback = true
	notify_garage_reached(SchemasScript.VEH_BOILERMAKER_SPECIAL)
	_signal_callback_depth = maxi(0, _signal_callback_depth - 1)
	_in_signal_callback = _signal_callback_depth > 0


func _on_eventbus_player_health_changed(current: float, maximum: float, _armor: float) -> void:
	_signal_callback_depth += 1
	_in_signal_callback = true
	if _active and not _completed:
		if is_finite(current) and is_finite(maximum) and maximum > 0.0 and current <= 0.0:
			fail_mission("player_defeated")
	_signal_callback_depth = maxi(0, _signal_callback_depth - 1)
	_in_signal_callback = _signal_callback_depth > 0


func _on_eventbus_mission_completed(mission_id: StringName, _reward_credits: int) -> void:
	if mission_id != MISSION_ID:
		return
	_completion_emitted = true
	if not _active:
		return
	_signal_callback_depth += 1
	_in_signal_callback = true
	mark_completed_externally()
	_signal_callback_depth = maxi(0, _signal_callback_depth - 1)
	_in_signal_callback = _signal_callback_depth > 0


# ==============================================================================
# Helper Utilities (Autoload & Scene Resolution, Zero Cross-Track Preloads)
# ==============================================================================

func _emit_objective_updated(step_idx: int) -> void:
	if step_idx < 0 or step_idx >= _steps.size():
		return
	var step_dict: Dictionary = _steps[step_idx]
	var wp_var: Variant = step_dict.get("target_pos", COURTYARD_CENTER)
	var waypoint: Vector3 = wp_var as Vector3 if wp_var is Vector3 else COURTYARD_CENTER
	var bus: Node = _resolve_event_bus()
	if bus != null and bus.has_signal(&"mission_objective_updated"):
		bus.emit_signal(
			&"mission_objective_updated",
			MISSION_ID,
			step_idx,
			str(step_dict.get("prompt", "")),
			waypoint
		)


func _broadcast_pa(speaker: String, line_text: String, priority: int, duration_sec: float) -> void:
	var bus: Node = _resolve_event_bus()
	if bus != null and bus.has_signal(&"aurelius_broadcast"):
		bus.emit_signal(&"aurelius_broadcast", speaker, line_text, priority, duration_sec)


func _resolve_step_index(step_index_or_id: Variant) -> int:
	if step_index_or_id is int:
		return int(step_index_or_id)
	if step_index_or_id is StringName or step_index_or_id is String:
		return _find_step_index_by_id(String(step_index_or_id).strip_edges().to_upper())
	return -1


func _find_step_index_by_id(upper_id: String) -> int:
	for i: int in range(_steps.size()):
		if String(_steps[i].get("step_id", &"")).to_upper() == upper_id:
			return i
	return -1


func _resolve_autoload(ctx_key: String, autoload_name: StringName) -> Node:
	if _ctx.has(ctx_key):
		var override_var: Variant = _ctx.get(ctx_key, null)
		if is_instance_valid(override_var) and override_var is Node:
			return override_var as Node
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var tree: SceneTree = ml as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(NodePath("/root/" + String(autoload_name)))
	return null


func _resolve_event_bus() -> Node:
	return _resolve_autoload("event_bus", &"EventBus")


func _resolve_game_state() -> Node:
	return _resolve_autoload("game_state", &"GameState")


func _resolve_advisor() -> Node:
	return _resolve_autoload("advisor", &"ProfessorWittAdvisor")


func _resolve_audio_synthesizer() -> Node:
	return _resolve_autoload("audio_synthesizer", &"AudioSynthesizer")


func _emit_cutscene_cue(cutscene_id: StringName, context: Dictionary = {}) -> void:
	var mm: Node = _resolve_autoload("mission_manager", &"MissionManager")
	if mm != null and mm.has_method(&"emit_cutscene_cue"):
		mm.call(&"emit_cutscene_cue", cutscene_id, context)


func _resolve_spawn_parent() -> Node:
	for key: String in ["spawn_parent", "world"]:
		if _ctx.has(key):
			var sp_var: Variant = _ctx.get(key, null)
			if is_instance_valid(sp_var) and sp_var is Node and (sp_var as Node).is_inside_tree():
				return sp_var as Node
	return null


func _safe_prop_sn(obj: Object, prop: StringName) -> StringName:
	if obj == null or not is_instance_valid(obj):
		return &""
	var raw: Variant = obj.get(prop)
	return StringName(str(raw)) if raw != null else &""


func _safe_prop_bool(obj: Object, prop: StringName, default_val: bool = false) -> bool:
	if obj == null or not is_instance_valid(obj):
		return default_val
	var raw: Variant = obj.get(prop)
	return SchemasScript.safe_bool(raw, default_val)


func _is_delegated_by_mission_manager() -> bool:
	if not SchemasScript.safe_bool(_ctx.get("managed_by_mission_manager", false), false) or _ctx.has("event_bus"):
		return false
	var mm_var: Variant = _ctx.get("mission_manager", null)
	if not is_instance_valid(mm_var) or not (mm_var is Node):
		return false
	var mm: Node = mm_var as Node
	if mm.has_method(&"get_active_mission_controller") and mm.call(&"get_active_mission_controller") != self:
		return false
	if mm.has_method(&"get_current_mission_id") and StringName(str(mm.call(&"get_current_mission_id"))) != MISSION_ID:
		return false
	return true


func _is_safe_int64_string(s: String) -> bool:
	if s.is_empty() or not s.is_valid_int():
		return false
	var digits: String = s
	if digits.begins_with("+") or digits.begins_with("-"):
		digits = digits.substr(1)
	digits = digits.lstrip("0")
	return digits.length() <= 18


func _parse_strict_int(val: Variant, invalid_val: int = -2) -> int:
	if val is int:
		return val as int
	if val is float:
		var f: float = val as float
		if is_finite(f) and absf(f) <= 9.0e18 and f == floor(f):
			return int(f)
		return invalid_val
	if val is String or val is StringName:
		var s: String = String(val).strip_edges()
		if _is_safe_int64_string(s):
			return s.to_int()
	return invalid_val


func _is_safe_float_string(s: String) -> bool:
	if s.is_empty() or not s.is_valid_float():
		return false
	var lower: String = s.to_lower()
	if lower.begins_with("+") or lower.begins_with("-"):
		lower = lower.substr(1)
	var e_idx: int = lower.find("e")
	var mantissa: String = lower if e_idx < 0 else lower.substr(0, e_idx)
	if mantissa.length() > 320:
		return false
	var exp_val: int = 0
	if e_idx >= 0:
		var exp_str: String = lower.substr(e_idx + 1)
		if not _is_safe_int64_string(exp_str):
			return false
		exp_val = exp_str.to_int()
		if absi(exp_val) > 300:
			return false
	var dot_idx: int = mantissa.find(".")
	var int_part: String = mantissa if dot_idx < 0 else mantissa.substr(0, dot_idx)
	var sig_int: String = int_part.lstrip("0")
	if not sig_int.is_empty():
		return sig_int.length() + exp_val <= 300
	if dot_idx >= 0:
		var frac_part: String = mantissa.substr(dot_idx + 1)
		var sig_frac: String = frac_part.lstrip("0")
		if not sig_frac.is_empty():
			var lead_zeros: int = frac_part.length() - sig_frac.length()
			if exp_val - lead_zeros < -300:
				return false
	return true


func _parse_strict_float(val: Variant, invalid_val: float = NAN) -> float:
	if val is float:
		var f: float = val as float
		return f if is_finite(f) else invalid_val
	if val is int:
		return float(val as int)
	if val is String or val is StringName:
		var s: String = String(val).strip_edges()
		if _is_safe_float_string(s):
			var parsed: float = s.to_float()
			if is_finite(parsed):
				return parsed
	return invalid_val


func _parse_transformer_index(index_or_id: Variant, allow_autopick_int: bool = false) -> int:
	if index_or_id is int:
		var idx: int = index_or_id as int
		if idx >= 0 and idx < TRANSFORMER_COUNT:
			return idx
		if allow_autopick_int and idx == -1:
			return -1
		return INVALID_TRANSFORMER_INDEX
	if index_or_id is float:
		var f: float = index_or_id as float
		if is_finite(f) and absf(f) <= 9.0e18 and f == floor(f):
			var fi: int = int(f)
			if fi >= 0 and fi < TRANSFORMER_COUNT:
				return fi
			if allow_autopick_int and fi == -1:
				return -1
		return INVALID_TRANSFORMER_INDEX
	if index_or_id is StringName or index_or_id is String:
		var s: String = String(index_or_id).strip_edges()
		if s.is_empty():
			return INVALID_TRANSFORMER_INDEX
		if _is_safe_int64_string(s) and not s.begins_with("+") and not s.begins_with("-"):
			var parsed: int = s.to_int()
			return parsed if (parsed >= 0 and parsed < TRANSFORMER_COUNT) else INVALID_TRANSFORMER_INDEX
		var sep_idx: int = s.rfind("_")
		if sep_idx > 0 and sep_idx < s.length() - 1:
			var tail: String = s.substr(sep_idx + 1)
			if _is_safe_int64_string(tail) and not tail.begins_with("+") and not tail.begins_with("-"):
				var parsed_tail: int = tail.to_int()
				return parsed_tail if (parsed_tail >= 0 and parsed_tail < TRANSFORMER_COUNT) else INVALID_TRANSFORMER_INDEX
		return INVALID_TRANSFORMER_INDEX
	return INVALID_TRANSFORMER_INDEX


func _free_spawned_nodes(defer_free: bool = false) -> void:
	var should_defer: bool = defer_free or _in_signal_callback or Engine.is_in_physics_frame()
	for node: Node in _spawned_nodes:
		if is_instance_valid(node):
			_free_node_safe(node, should_defer)
	_spawned_nodes.clear()


func _free_node_safe(node: Node, defer_free: bool = false) -> void:
	if node == null or not is_instance_valid(node):
		return
	if defer_free or _in_signal_callback or Engine.is_in_physics_frame():
		if not node.is_queued_for_deletion():
			node.queue_free()
		return
	var parent: Node = node.get_parent()
	if parent != null:
		parent.remove_child(node)
	node.free()
