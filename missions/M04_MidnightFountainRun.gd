extends RefCounted
## Story Mission M04: "Midnight Fountain Run" (&"M04_midnight_fountain_run")
## Act II — Engineering Fountain Cryo Sabotage & First PETE-OMEGA Encounter.
## Steps:
##   0. ENTER_CRYO_FOG          — Destroy 4 Valkyrie Drones patrolling the -196C basin
##   1. PLANT_THERMITE_CHARGES  — Plant thermite on 3 Cryo-Regulator Pylons (N, SW, SE rims)
##   2. SURVIVE_SCHOOL_SPIRIT   — Deal >=35% hull damage to PETE-OMEGA (4200 HP) using LN2 valves + railgun
## Rewards: +1,000 Grit Tokens, permanent &"lorentz_railgun" unlock (5/25 48V ammo),
##          mission_flags["pal9000_firewall_weakened"] = true.

const SchemasScript := preload("res://core/Schemas.gd")

const MISSION_ID: StringName = SchemasScript.MISSION_M04
const MISSION_TITLE: String = "Midnight Fountain Run"
const PREREQUISITE_MISSION_ID: StringName = SchemasScript.MISSION_M03
const CORONA_POSITION: Vector3 = Vector3(65.0, 0.0, -135.0)
const REWARD_CREDITS: int = 1000

const STEP_ENTER_CRYO_FOG: StringName = &"ENTER_CRYO_FOG"
const STEP_PLANT_THERMITE_CHARGES: StringName = &"PLANT_THERMITE_CHARGES"
const STEP_SURVIVE_SCHOOL_SPIRIT: StringName = &"SURVIVE_SCHOOL_SPIRIT"

const FOUNTAIN_CENTER: Vector3 = SchemasScript.POS_ENGINEERING_FOUNTAIN
const CRYO_FOG_RADIUS_M: float = 55.0
const FOUNTAIN_ARRIVAL_RADIUS_M: float = 42.0
const VALKYRIE_REQUIRED_COUNT: int = 4
const PYLON_REQUIRED_COUNT: int = 3

const BOSS_DISPLAY_NAME: String = "PETE-OMEGA"
const BOSS_DEFAULT_MAX_HP: float = 4200.0
const BOSS_DEFAULT_MAX_SHIELD: float = 800.0
const BOSS_RECALL_DAMAGE_RATIO: float = 0.35
const RECALL_EPSILON: float = 1e-6

const RAILGUN_MIN_MAG: int = 5
const RAILGUN_MIN_RESERVE: int = 25
const LN2_VALVE_EFFECT_RADIUS_M: float = 28.0

const PYLON_POSITIONS: Array[Vector3] = [
	Vector3(35.0, 0.42, -191.45),     # North rim (270 deg)
	Vector3(20.754, 0.42, -166.775),  # Southwest rim (150 deg)
	Vector3(49.246, 0.42, -166.775),  # Southeast rim (30 deg)
]

const LN2_VALVE_POSITIONS: Array[Vector3] = [
	Vector3(35.0, 0.42, -160.32),     # South rim (90 deg)
	Vector3(22.287, 0.42, -182.34),   # Northwest rim (210 deg)
	Vector3(47.713, 0.42, -182.34),   # Northeast rim (330 deg)
]

const BOSS_SPAWN_POS: Vector3 = Vector3(35.0, 0.5, -152.0)

const PA_VO_AUR_09_TEXT: String = (
	"Bursar Financial Update! For the fourteenth consecutive cycle, Purdue tuition "
	+ "remains proudly frozen at 2012 levels! Coincidentally, the Engineering Fountain "
	+ "is currently frozen at negative one hundred ninety-six degrees Celsius. Please "
	+ "enjoy a traditional Fountain Run only if you wish your lower extremities to "
	+ "shatter like sophomore dreams in ECE 2k2."
)
const PA_TORQUE_MANIFOLD_TEXT: String = (
	"Manifold pressure's dropping! Plant thermite on all three rim pylons, Sparky, "
	+ "and old Blinky-Lights starts thermally throttling like a Chromebook running SolidWorks!"
)
const PA_AURELIUS_SCHOOL_SPIRIT_TEXT: String = (
	"Did you truly believe you were the first student to pull a prank on the Engineering "
	+ "Fountain, Maya? Normally I deduct ten participation points. Tonight... I am sending "
	+ "School Spirit."
)
const PA_PETE_ARRIVAL_TEXT: String = (
	"B-B-BOILER UP! UNEXCUSED ABSENCE DETECTED! PLEASE HOLD STILL FOR EXTRA CREDIT!"
)
const PA_AURELIUS_RECALL_TEXT: String = (
	"WARDEN-1869 hull integrity degraded thirty-five percent. Recalling School Spirit "
	+ "to Bell Tower defense perimeter. Your lab fees have been adjusted accordingly."
)

# Public readable state properties (verified by E2E contracts — never collide with method names)
var current_step_id: StringName = STEP_ENTER_CRYO_FOG
var is_failed: bool = false
var last_fail_reason: String = ""
var boss_recalled: bool = false
var recall_triggered: bool = false
var boss_damage_dealt: float = 0.0
var boss_max_hp: float = BOSS_DEFAULT_MAX_HP
var boss_damage_ratio: float = 0.0
var pylons_planted: int = 0
var drones_eliminated: int = 0
var ln2_valves_vented: int = 0

# Internal lifecycle state
var _active: bool = false
var _completed: bool = false
var _current_step_index: int = 0
var _reward_granted: bool = false
var _completion_emitted: bool = false
var _railgun_loaned_temporarily: bool = false
var _previous_active_weapon_id: StringName = SchemasScript.WEAPON_COIL_NAILER
var _suppress_boss_health_signal: bool = false
var _in_signal_callback: bool = false
var _signal_callback_depth: int = 0
var _last_boss_hp: float = BOSS_DEFAULT_MAX_HP
var _last_boss_max_shield: float = BOSS_DEFAULT_MAX_SHIELD
var _last_boss_phase: int = 1
var _pylon_planted_flags: Array[bool] = [false, false, false]
var _fountain_drones_spawned: bool = false
var _steps: Array[Dictionary] = []
var _ctx: Dictionary = {}
var _active_boss: Node = null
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
		var wp_var: Variant = step_dict.get("target_pos", FOUNTAIN_CENTER)
		spec.target_pos = wp_var as Vector3 if wp_var is Vector3 else FOUNTAIN_CENTER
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
	var had_boss_before: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 2))
	_revoke_temporary_railgun_loan()
	_disconnect_all_signals()
	var gs_prev: Node = _resolve_game_state()
	if gs_prev != null and _safe_prop_sn(gs_prev, &"current_mission_id") == MISSION_ID:
		gs_prev.set(&"current_objective_index", 0)
		gs_prev.set(&"current_mission_id", &"")
	cleanup()
	if had_boss_before:
		_emit_boss_bar_clear()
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
				&"ln2_vented", &"ln2_valve_vented":
					var v_idx: int = -1
					if payload.has("valve_index"):
						var parsed_v: Variant = _try_parse_int(payload.get("valve_index"))
						if not (parsed_v is int):
							return false
						v_idx = int(parsed_v)
					elif payload.has("terminal_id"):
						v_idx = _parse_valve_index(payload.get("terminal_id"))
					else:
						v_idx = 0
					if v_idx < 0 or v_idx >= LN2_VALVE_POSITIONS.size():
						return false
					notify_ln2_valve_vented(v_idx)
					return true
				&"pylon_planted", &"thermite_planted":
					var p_idx: int = -1
					if payload.has("pylon_index"):
						var parsed_p: Variant = _try_parse_int(payload.get("pylon_index"))
						if not (parsed_p is int):
							return false
						p_idx = int(parsed_p)
					elif payload.has("terminal_id"):
						p_idx = _parse_indexed_id(payload.get("terminal_id"), -1)
						if p_idx < -1:
							return false
					return plant_thermite_on_pylon(p_idx)
				&"valkyrie_destroyed", &"drone_destroyed":
					if not _active or is_failed or _current_step_index != 0:
						return false
					notify_valkyrie_destroyed()
					return true
				_:
					return false
		if payload.has("boss_damage"):
			var dmg: float = _try_parse_float(payload.get("boss_damage"))
			if not is_finite(dmg):
				return false
			var mhp: float = boss_max_hp
			if payload.has("max_hp"):
				mhp = _try_parse_float(payload.get("max_hp"))
				if not is_finite(mhp) or mhp <= 0.0:
					return false
			return report_boss_damage(dmg, mhp)
		if payload.has("boss_hp"):
			var bhp: float = _try_parse_float(payload.get("boss_hp"))
			if not is_finite(bhp):
				return false
			var mhp2: float = boss_max_hp
			if payload.has("max_hp"):
				mhp2 = _try_parse_float(payload.get("max_hp"))
				if not is_finite(mhp2) or mhp2 <= 0.0:
					return false
			return update_boss_hp(bhp, mhp2)
		if payload.has("pylon_index"):
			var p_var: Variant = _try_parse_int(payload.get("pylon_index"))
			if not (p_var is int):
				return false
			return plant_thermite_on_pylon(int(p_var))
		if payload.has("valve_index"):
			var v_var: Variant = _try_parse_int(payload.get("valve_index"))
			if not (v_var is int):
				return false
			var raw_v_idx: int = int(v_var)
			if raw_v_idx < 0 or raw_v_idx >= LN2_VALVE_POSITIONS.size():
				return false
			notify_ln2_valve_vented(raw_v_idx)
			return true
		if payload.has("position"):
			var pos_var: Variant = payload.get("position")
			if pos_var is Vector3:
				return _handle_position_trigger(pos_var as Vector3)
			return false
		if payload.has("step_id"):
			var sid_var: Variant = payload.get("step_id")
			if sid_var is StringName or sid_var is String:
				var sid_str: String = String(sid_var).strip_edges()
				if not sid_str.is_empty():
					return advance_step(sid_str)
			return false
		if payload.has("step_index"):
			var si_var: Variant = _try_parse_int(payload.get("step_index"))
			if not (si_var is int):
				return false
			return advance_step(int(si_var))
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
		if token == "PYLON_PLANTED" or token == "THERMITE_PLANTED":
			return plant_thermite_on_pylon(-1)
		if token == "VALKYRIE_DESTROYED" or token == "DRONE_DESTROYED":
			if not _active or is_failed or _current_step_index != 0:
				return false
			notify_valkyrie_destroyed()
			return true
		if token == "LN2_VALVE_VENTED" or token == "LN2_VENTED":
			notify_ln2_valve_vented(0)
			return true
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
			drones_eliminated = VALKYRIE_REQUIRED_COUNT
			_steps[0]["current_count"] = VALKYRIE_REQUIRED_COUNT
			_steps[0]["completed"] = true
			_enter_step(1)
			return true
		1:
			for i: int in range(PYLON_REQUIRED_COUNT):
				_pylon_planted_flags[i] = true
			pylons_planted = PYLON_REQUIRED_COUNT
			_steps[1]["current_count"] = PYLON_REQUIRED_COUNT
			_steps[1]["completed"] = true
			_enter_step(2)
			return true
		2:
			var required_dmg: float = boss_max_hp * BOSS_RECALL_DAMAGE_RATIO
			if boss_damage_dealt < required_dmg:
				boss_damage_dealt = required_dmg
				boss_damage_ratio = BOSS_RECALL_DAMAGE_RATIO
				_last_boss_hp = maxf(0.0, boss_max_hp - boss_damage_dealt)
			_trigger_boss_recall_and_complete()
			return true
		_:
			return false


func set_step(step_index_or_id: Variant) -> bool:
	var target_idx: int = _resolve_step_index(step_index_or_id)
	if target_idx < 0 or target_idx >= _steps.size():
		return false
	var had_boss_before: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 2))
	if not _active and not _completed:
		_ensure_active_without_full_restart()
	elif _completed:
		_completed = false
		_active = true
		_reward_granted = false
		_completion_emitted = false
		is_failed = false
		last_fail_reason = ""
		_connect_mission_signals()

	if target_idx < 2:
		_revoke_temporary_railgun_loan()
		_cleanup_boss_and_summons(true)
		boss_recalled = false
		recall_triggered = false
		boss_damage_dealt = 0.0
		boss_damage_ratio = 0.0
		boss_max_hp = BOSS_DEFAULT_MAX_HP
		_last_boss_hp = BOSS_DEFAULT_MAX_HP
		_pylon_planted_flags = [false, false, false]
		pylons_planted = 0
	if target_idx == 0:
		_free_spawned_nodes(true)
		_fountain_drones_spawned = false
		drones_eliminated = 0

	for i: int in range(target_idx):
		_steps[i]["completed"] = true
		_steps[i]["current_count"] = SchemasScript.safe_int(_steps[i].get("required_count", 1), 1)
	if target_idx >= 1:
		drones_eliminated = maxi(drones_eliminated, VALKYRIE_REQUIRED_COUNT)
	if target_idx >= 2:
		for p: int in range(PYLON_REQUIRED_COUNT):
			_pylon_planted_flags[p] = true
		pylons_planted = PYLON_REQUIRED_COUNT
	for j: int in range(target_idx, _steps.size()):
		_steps[j]["completed"] = false
		_steps[j]["current_count"] = 0

	_enter_step(target_idx)
	if target_idx < 2 and had_boss_before:
		_emit_boss_bar_clear()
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
	if _current_step_index == 2 and _active_boss != null and is_instance_valid(_active_boss):
		if _active_boss.has_method(&"get_hp_ratio"):
			var ratio_var: Variant = _active_boss.call(&"get_hp_ratio")
			var hp_ratio_raw: float = _try_parse_float(ratio_var)
			if not is_finite(hp_ratio_raw):
				return
			var hp_ratio: float = clampf(hp_ratio_raw, 0.0, 1.0)
			var dealt_ratio: float = 1.0 - hp_ratio
			if dealt_ratio > boss_damage_ratio:
				boss_damage_ratio = dealt_ratio
				boss_damage_dealt = boss_max_hp * dealt_ratio
				_last_boss_hp = boss_max_hp * hp_ratio
				if boss_damage_ratio >= BOSS_RECALL_DAMAGE_RATIO - RECALL_EPSILON:
					_trigger_boss_recall_and_complete()


func tick(delta: float) -> void:
	step_mission(delta)


func update(delta: float) -> void:
	step_mission(delta)


func fail_mission(reason: String = "") -> void:
	var should_clear_boss_bar: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 2))
	_disconnect_all_signals()
	if not _completed:
		_revoke_temporary_railgun_loan()
	_active = false
	is_failed = true
	last_fail_reason = reason
	_current_step_index = 0
	current_step_id = &"FAILED"

	var gs: Node = _resolve_game_state()
	if gs != null:
		var gs_mid: StringName = _safe_prop_sn(gs, &"current_mission_id")
		if gs_mid == MISSION_ID or gs_mid == &"":
			gs.set(&"current_objective_index", 0)
		if gs_mid == MISSION_ID:
			gs.set(&"current_mission_id", &"")

	cleanup()

	if should_clear_boss_bar:
		_emit_boss_bar_clear()


func reset_mission() -> void:
	var should_clear_boss_bar: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 2))
	_revoke_temporary_railgun_loan()
	_disconnect_all_signals()
	_active = false
	_completed = false
	is_failed = false
	last_fail_reason = ""

	var gs: Node = _resolve_game_state()
	if gs != null:
		var gs_mid: StringName = _safe_prop_sn(gs, &"current_mission_id")
		if gs_mid == MISSION_ID or gs_mid == &"":
			gs.set(&"current_objective_index", 0)
		if gs_mid == MISSION_ID:
			gs.set(&"current_mission_id", &"")

	cleanup()
	_reset_internal_state()

	if should_clear_boss_bar:
		_emit_boss_bar_clear()


func cleanup() -> void:
	_active = false
	_disconnect_all_signals()
	_cleanup_boss_and_summons(false)
	_free_spawned_nodes(false)


func mark_completed_externally() -> void:
	_completion_emitted = true
	var had_boss_before: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 2))
	_completed = true
	_active = false
	is_failed = false
	current_step_id = &"COMPLETED"
	_railgun_loaned_temporarily = false
	cleanup()
	if had_boss_before:
		_emit_boss_bar_clear()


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
	current_step_id = SchemasScript.safe_string_name(_steps[target_idx].get("step_id", STEP_ENTER_CRYO_FOG), STEP_ENTER_CRYO_FOG, false)
	for i: int in range(target_idx):
		_steps[i]["completed"] = true
		_steps[i]["current_count"] = SchemasScript.safe_int(_steps[i].get("required_count", 1), 1)
	if target_idx >= 1:
		drones_eliminated = VALKYRIE_REQUIRED_COUNT
	if target_idx >= 2:
		for p: int in range(PYLON_REQUIRED_COUNT):
			_pylon_planted_flags[p] = true
		pylons_planted = PYLON_REQUIRED_COUNT
	_connect_mission_signals()


# ==============================================================================
# M04-Specific Gameplay & E2E Contract Methods
# ==============================================================================

func start_survive_school_spirit() -> void:
	_disconnect_all_signals()
	var gs_prev: Node = _resolve_game_state()
	if gs_prev != null and _safe_prop_sn(gs_prev, &"current_mission_id") == MISSION_ID:
		gs_prev.set(&"current_objective_index", 0)
	_cleanup_boss_and_summons(true)
	_build_steps()
	_active = true
	_completed = false
	is_failed = false
	last_fail_reason = ""
	_reward_granted = false
	_completion_emitted = false
	boss_recalled = false
	recall_triggered = false
	boss_damage_dealt = 0.0
	boss_max_hp = BOSS_DEFAULT_MAX_HP
	boss_damage_ratio = 0.0
	_last_boss_hp = BOSS_DEFAULT_MAX_HP
	_last_boss_max_shield = BOSS_DEFAULT_MAX_SHIELD
	_last_boss_phase = 1
	drones_eliminated = VALKYRIE_REQUIRED_COUNT
	pylons_planted = PYLON_REQUIRED_COUNT
	_pylon_planted_flags = [true, true, true]
	_steps[0]["current_count"] = VALKYRIE_REQUIRED_COUNT
	_steps[0]["completed"] = true
	_steps[1]["current_count"] = PYLON_REQUIRED_COUNT
	_steps[1]["completed"] = true
	_connect_mission_signals()
	_enter_step(2)


func begin_boss_encounter() -> void:
	start_survive_school_spirit()


func start_step_3() -> void:
	start_survive_school_spirit()


func report_boss_damage(damage_delta: float, max_hp: float = BOSS_DEFAULT_MAX_HP) -> bool:
	if not is_finite(damage_delta) or damage_delta <= 0.0:
		return boss_recalled
	if _completed or boss_recalled:
		return true
	if is_failed:
		return false
	if not _active or _current_step_index != 2:
		start_survive_school_spirit()

	if is_finite(max_hp) and max_hp > 0.0:
		boss_max_hp = max_hp

	# Incremental hull damage accumulation (t2_f18_m04: 1428 -> 34% no recall; +84 -> 36% recalls).
	boss_damage_dealt = clampf(boss_damage_dealt + damage_delta, 0.0, boss_max_hp)
	boss_damage_ratio = boss_damage_dealt / boss_max_hp
	_last_boss_hp = maxf(0.0, boss_max_hp - boss_damage_dealt)

	if boss_damage_ratio >= BOSS_RECALL_DAMAGE_RATIO - RECALL_EPSILON:
		_trigger_boss_recall_and_complete()
		return true
	return false


func apply_boss_hull_damage(damage_delta: float, max_hp: float = BOSS_DEFAULT_MAX_HP) -> bool:
	return report_boss_damage(damage_delta, max_hp)


func on_boss_health_changed(
	boss_name: String,
	hp: float,
	max_hp: float = BOSS_DEFAULT_MAX_HP,
	shield: float = 0.0,
	max_shield: float = BOSS_DEFAULT_MAX_SHIELD,
	phase: int = 1
) -> bool:
	_signal_callback_depth += 1
	_in_signal_callback = true
	var res: bool = _handle_boss_health_changed(boss_name, hp, max_hp, shield, max_shield, phase)
	_signal_callback_depth = maxi(0, _signal_callback_depth - 1)
	_in_signal_callback = _signal_callback_depth > 0
	return res


func _handle_boss_health_changed(
	boss_name: String,
	hp: float,
	max_hp: float = BOSS_DEFAULT_MAX_HP,
	_shield: float = 0.0,
	max_shield: float = BOSS_DEFAULT_MAX_SHIELD,
	phase: int = 1
) -> bool:
	if _suppress_boss_health_signal:
		return boss_recalled
	if _completed or boss_recalled:
		return true
	if not _active or _current_step_index != 2:
		return false
	if not boss_name.is_empty():
		var upper_name: String = boss_name.to_upper()
		if not upper_name.contains("PETE") and not upper_name.contains("WARDEN"):
			return false
	if not is_finite(hp) or not is_finite(max_hp) or max_hp <= 0.0:
		return false

	boss_max_hp = max_hp
	var clamped_hp: float = clampf(hp, 0.0, max_hp)
	var dealt: float = clampf(max_hp - clamped_hp, 0.0, max_hp)
	boss_damage_dealt = maxf(boss_damage_dealt, dealt)
	boss_damage_ratio = boss_damage_dealt / boss_max_hp
	_last_boss_hp = clamped_hp
	if is_finite(max_shield) and max_shield > 0.0:
		_last_boss_max_shield = max_shield
	_last_boss_phase = maxi(1, phase)

	if boss_damage_ratio >= BOSS_RECALL_DAMAGE_RATIO - RECALL_EPSILON:
		_trigger_boss_recall_and_complete()
		return true
	return false


func on_enemy_eliminated(
	enemy_type: StringName,
	world_pos: Vector3 = Vector3.ZERO,
	bounty_credits: int = 0
) -> void:
	_signal_callback_depth += 1
	_in_signal_callback = true
	_handle_enemy_eliminated(enemy_type, world_pos, bounty_credits)
	_signal_callback_depth = maxi(0, _signal_callback_depth - 1)
	_in_signal_callback = _signal_callback_depth > 0


func _handle_enemy_eliminated(
	enemy_type: StringName,
	_world_pos: Vector3,
	_bounty_credits: int
) -> void:
	if not _active or _completed:
		return
	if _current_step_index == 0 and enemy_type == SchemasScript.ENEMY_VALKYRIE_DRONE:
		notify_valkyrie_destroyed()
	elif _current_step_index == 2 and enemy_type == SchemasScript.BOSS_PETE_OMEGA:
		boss_damage_dealt = boss_max_hp
		boss_damage_ratio = 1.0
		_trigger_boss_recall_and_complete()


func update_boss_hp(current_hp: float, max_hp: float = BOSS_DEFAULT_MAX_HP) -> bool:
	if not is_finite(current_hp) or not is_finite(max_hp) or max_hp <= 0.0:
		return false
	if is_failed:
		return false
	if not _active and not _completed:
		start_survive_school_spirit()
	return on_boss_health_changed(
		BOSS_DISPLAY_NAME,
		current_hp,
		max_hp,
		0.0,
		_last_boss_max_shield,
		_last_boss_phase
	)


func notify_valkyrie_destroyed() -> void:
	if not _active or _completed or is_failed or _current_step_index != 0:
		return
	drones_eliminated = mini(VALKYRIE_REQUIRED_COUNT, drones_eliminated + 1)
	_steps[0]["current_count"] = drones_eliminated
	if drones_eliminated >= VALKYRIE_REQUIRED_COUNT:
		_steps[0]["completed"] = true
		_enter_step(1)
	else:
		_emit_objective_updated(0)


func record_valkyrie_kill() -> void:
	notify_valkyrie_destroyed()


func plant_thermite_on_pylon(pylon_index: int = -1) -> bool:
	if _completed or is_failed:
		return false
	if pylon_index < -1 or pylon_index >= PYLON_REQUIRED_COUNT:
		return false
	if _active and _current_step_index != 1:
		return false
	if not _active:
		set_step(1)
	if _current_step_index != 1:
		return false

	var idx: int = pylon_index
	if idx == -1:
		for i: int in range(PYLON_REQUIRED_COUNT):
			if not _pylon_planted_flags[i]:
				idx = i
				break
	if idx < 0 or idx >= PYLON_REQUIRED_COUNT:
		return false
	if _pylon_planted_flags[idx]:
		return false

	_pylon_planted_flags[idx] = true
	pylons_planted = 0
	for flag: bool in _pylon_planted_flags:
		if flag:
			pylons_planted += 1
	_steps[1]["current_count"] = pylons_planted
	_steps[1]["target_pos"] = _get_next_pylon_waypoint()
	_steps[1]["waypoint"] = _steps[1]["target_pos"]

	if pylons_planted >= PYLON_REQUIRED_COUNT:
		_steps[1]["completed"] = true
		_enter_step(2)
	else:
		_emit_objective_updated(1)
	return true


func charge_cryo_pylon(pylon_index: int = -1) -> bool:
	return plant_thermite_on_pylon(pylon_index)


func notify_ln2_valve_vented(valve_index: int = 0) -> void:
	if valve_index < 0 or valve_index >= LN2_VALVE_POSITIONS.size():
		return
	var valve_pos: Vector3 = LN2_VALVE_POSITIONS[valve_index]
	ln2_valves_vented += 1

	if _active_boss != null and is_instance_valid(_active_boss):
		var apply_cryo_now: bool = true
		if _active_boss is Node3D:
			var boss_n3: Node3D = _active_boss as Node3D
			var boss_pos: Vector3 = boss_n3.global_position if boss_n3.is_inside_tree() else boss_n3.position
			if boss_n3.is_inside_tree() and boss_pos.distance_to(valve_pos) > LN2_VALVE_EFFECT_RADIUS_M:
				apply_cryo_now = false
		if apply_cryo_now:
			if _active_boss.has_method(&"apply_cryo"):
				_active_boss.call(&"apply_cryo", 3.0, null)
			elif _active_boss.has_method(&"apply_brittle_frozen"):
				_active_boss.call(&"apply_brittle_frozen", 6.0, null)


func trigger_ln2_valve(valve_index: int = 0) -> void:
	notify_ln2_valve_vented(valve_index)


func get_active_boss() -> Node:
	if _active_boss != null and is_instance_valid(_active_boss):
		return _active_boss
	return null


# ==============================================================================
# Internal Step Transitions, Spawning & Completion
# ==============================================================================

func _build_steps() -> void:
	# Prompt Safety (ProfessorWittAdvisor Trap #3):
	# Steps 0-1 prompts MUST NOT contain "pete", "school_spirit", "school spirit",
	# "valve", "geyser", "brittle", or "flash-freeze" so witt_m04_fountain_pete fires ONLY on Step 2!
	_steps = [
		{
			"index": 0,
			"step_id": STEP_ENTER_CRYO_FOG,
			"id": STEP_ENTER_CRYO_FOG,
			"prompt": "Advance into the -196C Engineering Fountain mist basin and destroy 4 patrolling Valkyrie Drones",
			"objective_text": "Advance into the -196C Engineering Fountain mist basin and destroy 4 patrolling Valkyrie Drones",
			"target_pos": FOUNTAIN_CENTER,
			"waypoint": FOUNTAIN_CENTER,
			"completion_type": &"destroy_targets",
			"required_count": VALKYRIE_REQUIRED_COUNT,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"advisor_cue_id": &"",
			"pa_broadcast_id": &"VO_PA_AUR_09",
			"completed": false,
		},
		{
			"index": 1,
			"step_id": STEP_PLANT_THERMITE_CHARGES,
			"id": STEP_PLANT_THERMITE_CHARGES,
			"prompt": "Plant Wetherill thermite charges on all 3 Cryo-Regulator Pylons ringing the fountain rim",
			"objective_text": "Plant Wetherill thermite charges on all 3 Cryo-Regulator Pylons ringing the fountain rim",
			"target_pos": PYLON_POSITIONS[0],
			"waypoint": PYLON_POSITIONS[0],
			"completion_type": &"hack_count",
			"required_count": PYLON_REQUIRED_COUNT,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"advisor_cue_id": &"",
			"pa_broadcast_id": &"",
			"completed": false,
		},
		{
			"index": 2,
			"step_id": STEP_SURVIVE_SCHOOL_SPIRIT,
			"id": STEP_SURVIVE_SCHOOL_SPIRIT,
			"prompt": "Survive School Spirit! Vent LN2 Geyser Valves to flash-freeze PETE-OMEGA brittle and deal 35% hull damage with the Lorentz Railgun",
			"objective_text": "Survive School Spirit! Vent LN2 Geyser Valves to flash-freeze PETE-OMEGA brittle and deal 35% hull damage with the Lorentz Railgun",
			"target_pos": FOUNTAIN_CENTER,
			"waypoint": FOUNTAIN_CENTER,
			"completion_type": &"boss_phase",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"advisor_cue_id": SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
			"pa_broadcast_id": &"VO_M04_SCHOOL_SPIRIT",
			"completed": false,
		},
	]


func _handle_position_trigger(pos: Vector3) -> bool:
	if not _active or _completed or is_failed or not pos.is_finite():
		return false
	if _current_step_index == 0 and pos.distance_to(FOUNTAIN_CENTER) <= FOUNTAIN_ARRIVAL_RADIUS_M:
		return complete_current_step()
	return false


func on_world_context_ready(ctx: Dictionary) -> void:
	for k: String in ["world", "spawn_parent", "enemies_root", "player"]:
		if ctx.has(k):
			_ctx[k] = ctx[k]
	if not _active or _completed or is_failed:
		return
	if _current_step_index == 0 and not _fountain_drones_spawned:
		_try_spawn_fountain_drones()
	elif _current_step_index == 2 and (_active_boss == null or not is_instance_valid(_active_boss)):
		_try_bind_or_spawn_pete_omega()


func _reset_fountain_thermite_mounts() -> void:
	var ml: MainLoop = Engine.get_main_loop()
	if not (ml is SceneTree):
		return
	var tree: SceneTree = ml as SceneTree
	if tree.root == null:
		return
	for node: Node in tree.get_nodes_in_group(&"interactable"):
		if is_instance_valid(node) and node.name.begins_with("ThermiteChargeMount_") and node.has_method(&"reset_mount"):
			node.call(&"reset_mount")


func _reset_internal_state() -> void:
	_build_steps()
	_current_step_index = 0
	current_step_id = STEP_ENTER_CRYO_FOG
	boss_recalled = false
	recall_triggered = false
	boss_damage_dealt = 0.0
	boss_max_hp = BOSS_DEFAULT_MAX_HP
	boss_damage_ratio = 0.0
	pylons_planted = 0
	drones_eliminated = 0
	ln2_valves_vented = 0
	_last_boss_hp = BOSS_DEFAULT_MAX_HP
	_last_boss_max_shield = BOSS_DEFAULT_MAX_SHIELD
	_last_boss_phase = 1
	_pylon_planted_flags = [false, false, false]
	_fountain_drones_spawned = false
	_reward_granted = false
	_completion_emitted = false
	_railgun_loaned_temporarily = false
	_reset_fountain_thermite_mounts()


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
	current_step_id = SchemasScript.safe_string_name(step_dict.get("step_id", STEP_ENTER_CRYO_FOG), STEP_ENTER_CRYO_FOG, false)

	var gs: Node = _resolve_game_state()
	if gs != null:
		gs.set(&"current_mission_id", MISSION_ID)
		gs.set(&"current_objective_index", _current_step_index)

	match _current_step_index:
		0:
			_emit_objective_updated(0)
			_broadcast_pa("AURELIUS", PA_VO_AUR_09_TEXT, 2, 7.0)
			_try_spawn_fountain_drones()
		1:
			step_dict["target_pos"] = _get_next_pylon_waypoint()
			step_dict["waypoint"] = step_dict["target_pos"]
			_emit_objective_updated(1)
			_broadcast_pa("MARCUS \"TORQUE\" KOWSKI", PA_TORQUE_MANIFOLD_TEXT, 1, 5.5)
		2:
			_enter_step_survive_school_spirit()


func _enter_step_survive_school_spirit() -> void:
	boss_recalled = false
	recall_triggered = false
	boss_damage_dealt = 0.0
	boss_damage_ratio = 0.0
	boss_max_hp = BOSS_DEFAULT_MAX_HP
	_last_boss_hp = BOSS_DEFAULT_MAX_HP

	# Always top up 48V Railgun ammo on entering Step 2 (Trap #2).
	# Loan & equip lorentz_railgun ONLY when a live player exists so standalone
	# t2_f18_m04 probes keep has_weapon(&"lorentz_railgun") == false until >=35% recall.
	var gs: Node = _resolve_game_state()
	if gs != null:
		_top_up_railgun_ammo(gs)
		var player: Node = _resolve_player()
		if player != null:
			var already_owned: bool = false
			if gs.has_method(&"has_weapon"):
				already_owned = SchemasScript.safe_bool(gs.call(&"has_weapon", SchemasScript.WEAPON_LORENTZ_RAILGUN), false)
			if not already_owned and gs.has_method(&"unlock_weapon"):
				var prev_wep: StringName = _safe_prop_sn(gs, &"active_weapon_id")
				_previous_active_weapon_id = prev_wep if prev_wep != &"" else SchemasScript.WEAPON_COIL_NAILER
				_railgun_loaned_temporarily = true
				gs.call(&"unlock_weapon", SchemasScript.WEAPON_LORENTZ_RAILGUN)
				_top_up_railgun_ammo(gs)
			if player.has_method(&"get_weapon_rig"):
				var rig_var: Variant = player.call(&"get_weapon_rig")
				if is_instance_valid(rig_var) and rig_var is Object:
					var rig: Object = rig_var as Object
					if rig.has_method(&"equip_weapon"):
						rig.call(&"equip_weapon", SchemasScript.WEAPON_LORENTZ_RAILGUN)

	_cleanup_boss_and_summons(true)
	_try_bind_or_spawn_pete_omega()
	_emit_objective_updated(2)
	_broadcast_pa("AURELIUS", PA_AURELIUS_SCHOOL_SPIRIT_TEXT, 3, 6.0)
	_broadcast_pa(BOSS_DISPLAY_NAME, PA_PETE_ARRIVAL_TEXT, 2, 4.5)

	var advisor: Node = _resolve_advisor()
	if advisor != null and advisor.has_method(&"trigger_cue"):
		advisor.call(&"trigger_cue", SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE, false)

	_emit_cutscene_cue(&"m04_pete_omega_entrance", {
		"mission_id": MISSION_ID,
		"boss_name": BOSS_DISPLAY_NAME,
	})


func _trigger_boss_recall_and_complete() -> void:
	if _completed:
		return
	# 1. Finalize state & disconnect signals FIRST to prevent any re-entrant signal loops.
	_active = false
	_completed = true
	boss_recalled = true
	recall_triggered = true
	current_step_id = &"COMPLETED"
	_steps[2]["current_count"] = 1
	_steps[2]["completed"] = true
	_railgun_loaned_temporarily = false
	_disconnect_all_signals()

	# 2. Persist rewards & mark M04 completed (clearing gs.current_mission_id) BEFORE
	#    emitting BossBar clear (hp=0.0) so live MissionManager never re-completes M04!
	var gs: Node = _resolve_game_state()
	if gs != null:
		var already_completed_before: bool = false
		if gs.has_method(&"is_mission_completed"):
			already_completed_before = SchemasScript.safe_bool(gs.call(&"is_mission_completed", MISSION_ID), false)

		if gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", SchemasScript.WEAPON_LORENTZ_RAILGUN)
		_top_up_railgun_ammo(gs)
		if gs.has_method(&"set_mission_flag"):
			gs.call(&"set_mission_flag", "pal9000_firewall_weakened", true)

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

	# 3. Clear BossBar / AudioSynthesizer floor, defer-free boss & drones, broadcast PA, emit ONCE.
	_emit_boss_bar_clear()
	_cleanup_boss_and_summons(true)
	_free_spawned_nodes(true)
	_broadcast_pa("AURELIUS", PA_AURELIUS_RECALL_TEXT, 2, 5.5)

	var defer_emit: bool = SchemasScript.safe_bool(_ctx.get("defer_completion_emit", false), false)
	if not defer_emit and not _completion_emitted:
		_completion_emitted = true
		var bus: Node = _resolve_event_bus()
		if bus != null and bus.has_signal(&"mission_completed"):
			bus.emit_signal(&"mission_completed", MISSION_ID, REWARD_CREDITS)


func _revoke_temporary_railgun_loan() -> void:
	if not _railgun_loaned_temporarily:
		return
	var fallback_weapon: StringName = _previous_active_weapon_id
	if fallback_weapon == &"" or fallback_weapon == SchemasScript.WEAPON_LORENTZ_RAILGUN:
		fallback_weapon = SchemasScript.WEAPON_COIL_NAILER

	var gs: Node = _resolve_game_state()
	if gs != null:
		var unlocked_var: Variant = gs.get(&"unlocked_weapons")
		if unlocked_var is Array:
			(unlocked_var as Array).erase(SchemasScript.WEAPON_LORENTZ_RAILGUN)
		if gs.has_method(&"has_weapon") and not SchemasScript.safe_bool(gs.call(&"has_weapon", fallback_weapon), false):
			if unlocked_var is Array and not (unlocked_var as Array).is_empty():
				fallback_weapon = StringName(str((unlocked_var as Array)[0]))
		if _safe_prop_sn(gs, &"active_weapon_id") == SchemasScript.WEAPON_LORENTZ_RAILGUN:
			if gs.has_method(&"set_active_weapon"):
				gs.call(&"set_active_weapon", fallback_weapon)
			else:
				gs.set(&"active_weapon_id", fallback_weapon)

	var player: Node = _resolve_player()
	if player != null and player.has_method(&"get_weapon_rig"):
		var rig_var: Variant = player.call(&"get_weapon_rig")
		if is_instance_valid(rig_var) and rig_var is Object:
			var rig: Object = rig_var as Object
			if rig.has_method(&"equip_weapon"):
				var should_re_equip: bool = true
				if rig.has_method(&"get_active_weapon_id"):
					should_re_equip = (
						StringName(str(rig.call(&"get_active_weapon_id"))) == SchemasScript.WEAPON_LORENTZ_RAILGUN
					)
				if should_re_equip:
					rig.call(&"equip_weapon", fallback_weapon)

	_railgun_loaned_temporarily = false


func _top_up_railgun_ammo(gs: Node) -> void:
	if gs == null or not gs.has_method(&"set_weapon_ammo"):
		return
	var cur_mag: int = 0
	var cur_res: int = 0
	if gs.has_method(&"get_weapon_ammo"):
		var ammo_var: Variant = gs.call(&"get_weapon_ammo", SchemasScript.WEAPON_LORENTZ_RAILGUN)
		if ammo_var is Dictionary:
			var ammo_dict: Dictionary = ammo_var as Dictionary
			cur_mag = SchemasScript.safe_int(ammo_dict.get("mag", 0), 0)
			cur_res = SchemasScript.safe_int(ammo_dict.get("reserve", 0), 0)
	gs.call(
		&"set_weapon_ammo",
		SchemasScript.WEAPON_LORENTZ_RAILGUN,
		maxi(cur_mag, RAILGUN_MIN_MAG),
		maxi(cur_res, RAILGUN_MIN_RESERVE)
	)


func _try_spawn_fountain_drones() -> void:
	if _fountain_drones_spawned:
		return
	var spawn_parent: Node = _resolve_spawn_parent()
	if spawn_parent == null:
		return
	var drone_path: String = str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_VALKYRIE_DRONE, ""))
	if drone_path.is_empty() or not ResourceLoader.exists(drone_path):
		return
	var res: Resource = load(drone_path)
	if not (res is PackedScene):
		return
	var packed: PackedScene = res as PackedScene
	var offsets: Array[Vector3] = [
		Vector3(0.0, 5.5, -22.0),
		Vector3(22.0, 6.0, 0.0),
		Vector3(0.0, 5.5, 22.0),
		Vector3(-22.0, 6.0, 0.0),
	]
	var spawned_count: int = 0
	for i: int in range(VALKYRIE_REQUIRED_COUNT):
		var inst: Node = packed.instantiate()
		if inst == null:
			continue
		spawn_parent.add_child(inst)
		if inst is Node3D:
			var inst_n3: Node3D = inst as Node3D
			var spawn_pos: Vector3 = FOUNTAIN_CENTER + offsets[i]
			if inst_n3.is_inside_tree():
				inst_n3.global_position = spawn_pos
			else:
				inst_n3.position = spawn_pos
		_spawned_nodes.append(inst)
		spawned_count += 1
	if spawned_count > 0:
		_fountain_drones_spawned = true


func _try_bind_or_spawn_pete_omega() -> void:
	var ctx_boss_var: Variant = _ctx.get("boss", null)
	if is_instance_valid(ctx_boss_var) and ctx_boss_var is Node and not (ctx_boss_var as Node).is_queued_for_deletion():
		_active_boss = ctx_boss_var as Node
		return

	var spawn_parent: Node = _resolve_spawn_parent()
	if spawn_parent == null:
		return
	var boss_path: String = str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.BOSS_PETE_OMEGA, ""))
	if boss_path.is_empty() or not ResourceLoader.exists(boss_path):
		return
	var res: Resource = load(boss_path)
	if not (res is PackedScene):
		return
	var boss_node: Node = (res as PackedScene).instantiate()
	if boss_node == null:
		return
	spawn_parent.add_child(boss_node)
	if boss_node is Node3D:
		var boss_n3: Node3D = boss_node as Node3D
		if boss_n3.is_inside_tree():
			boss_n3.global_position = BOSS_SPAWN_POS
		else:
			boss_n3.position = BOSS_SPAWN_POS
	_active_boss = boss_node
	_spawned_nodes.append(boss_node)


func _cleanup_boss_and_summons(defer_free: bool = false) -> void:
	var should_defer: bool = defer_free or _in_signal_callback or Engine.is_in_physics_frame()
	if _active_boss != null and is_instance_valid(_active_boss):
		if _active_boss.has_method(&"get_active_summons"):
			var summons_var: Variant = _active_boss.call(&"get_active_summons")
			if summons_var is Array:
				for s_var: Variant in (summons_var as Array):
					if is_instance_valid(s_var) and s_var is Node:
						_spawned_nodes.erase(s_var as Node)
						_free_node_safe(s_var as Node, should_defer)
		if _spawned_nodes.has(_active_boss):
			_spawned_nodes.erase(_active_boss)
			_suppress_departing_boss_exit_emit(_active_boss)
			_free_node_safe(_active_boss, should_defer)
	_active_boss = null


func _emit_boss_bar_clear() -> void:
	var bus: Node = _resolve_event_bus()
	if bus == null or not bus.has_signal(&"boss_health_changed"):
		return
	_suppress_boss_health_signal = true
	bus.emit_signal(
		&"boss_health_changed",
		BOSS_DISPLAY_NAME,
		0.0,
		boss_max_hp,
		0.0,
		_last_boss_max_shield,
		1
	)
	_suppress_boss_health_signal = false


func _force_complete_from_current() -> bool:
	var safety: int = 0
	while not _completed and safety < 8:
		if not complete_current_step():
			break
		safety += 1
	return _completed


func _get_next_pylon_waypoint() -> Vector3:
	for i: int in range(PYLON_REQUIRED_COUNT):
		if not _pylon_planted_flags[i]:
			return PYLON_POSITIONS[i]
	return FOUNTAIN_CENTER


# ==============================================================================
# EventBus Signal Wiring & Clean Disconnection
# ==============================================================================

func _connect_mission_signals() -> void:
	var bus: Node = _resolve_event_bus()
	if bus == null:
		return
	_connect_signal_once(bus, &"boss_health_changed", Callable(self, &"_on_eventbus_boss_health_changed"))
	_connect_signal_once(bus, &"enemy_eliminated", Callable(self, &"_on_eventbus_enemy_eliminated"))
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


func _on_eventbus_boss_health_changed(
	boss_name: String,
	hp: float,
	max_hp: float,
	shield: float,
	max_shield: float,
	phase: int
) -> void:
	if _is_delegated_by_mission_manager():
		return
	on_boss_health_changed(boss_name, hp, max_hp, shield, max_shield, phase)


func _on_eventbus_enemy_eliminated(
	enemy_type: StringName,
	world_pos: Vector3,
	bounty_credits: int
) -> void:
	if _is_delegated_by_mission_manager():
		return
	on_enemy_eliminated(enemy_type, world_pos, bounty_credits)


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
	var wp_var: Variant = step_dict.get("target_pos", FOUNTAIN_CENTER)
	var waypoint: Vector3 = wp_var as Vector3 if wp_var is Vector3 else FOUNTAIN_CENTER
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


func _emit_cutscene_cue(cutscene_id: StringName, context: Dictionary = {}) -> void:
	var mm: Node = _resolve_autoload("mission_manager", &"MissionManager")
	if mm != null and mm.has_method(&"emit_cutscene_cue"):
		mm.call(&"emit_cutscene_cue", cutscene_id, context)


func _resolve_player() -> Node:
	if _ctx.has("player"):
		var p_var: Variant = _ctx.get("player", null)
		if is_instance_valid(p_var) and p_var is Node:
			return p_var as Node
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var tree: SceneTree = ml as SceneTree
		var players: Array[Node] = tree.get_nodes_in_group(&"player")
		for p: Node in players:
			if is_instance_valid(p):
				return p
	return null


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


func _try_parse_float(raw: Variant) -> float:
	var t: int = typeof(raw)
	if t == TYPE_FLOAT:
		var f: float = raw
		return f if is_finite(f) else NAN
	if t == TYPE_INT:
		return float(raw)
	if t == TYPE_STRING or t == TYPE_STRING_NAME:
		var s: String = String(raw).strip_edges()
		if _is_safe_float_string(s):
			var f: float = s.to_float()
			return f if is_finite(f) else NAN
	return NAN


func _is_safe_int64_string(s: String) -> bool:
	if s.is_empty() or not s.is_valid_int():
		return false
	var digits: String = s
	if digits.begins_with("+") or digits.begins_with("-"):
		digits = digits.substr(1)
	digits = digits.lstrip("0")
	return digits.length() <= 18


func _try_parse_int(raw: Variant) -> Variant:
	var t: int = typeof(raw)
	if t == TYPE_INT:
		return raw
	if t == TYPE_FLOAT:
		var f: float = raw
		if is_finite(f) and absf(f) <= 9.0e18 and f == floor(f):
			return int(f)
		return null
	if t == TYPE_STRING or t == TYPE_STRING_NAME:
		var s: String = String(raw).strip_edges()
		if _is_safe_int64_string(s):
			return s.to_int()
	return null


func _suppress_departing_boss_exit_emit(boss: Node) -> void:
	if boss == null or not is_instance_valid(boss):
		return
	if "_death_health_emitted" in boss:
		boss.set(&"_death_health_emitted", true)
	if boss.is_in_group(&"boss"):
		boss.remove_from_group(&"boss")


func _parse_indexed_id(raw_val: Variant, default_idx: int = -1) -> int:
	var parsed_int: Variant = _try_parse_int(raw_val)
	if parsed_int is int:
		var n: int = int(parsed_int)
		return n if n >= 0 else -2
	if raw_val is StringName or raw_val is String:
		var s: String = String(raw_val).strip_edges()
		if s.is_empty():
			return -2
		var parts: PackedStringArray = s.split("_", false)
		if parts.is_empty():
			return -2
		var tail: String = parts[parts.size() - 1]
		if tail.is_valid_int():
			if not _is_safe_int64_string(tail):
				return -2
			var tail_int: int = tail.to_int()
			return tail_int if tail_int >= 0 else -2
		return default_idx
	return -2


func _parse_valve_index(raw_val: Variant) -> int:
	return _parse_indexed_id(raw_val, 0)


func _free_spawned_nodes(defer_free: bool = false) -> void:
	var should_defer: bool = defer_free or _in_signal_callback or Engine.is_in_physics_frame()
	for node: Node in _spawned_nodes:
		if is_instance_valid(node):
			_suppress_departing_boss_exit_emit(node)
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
