extends RefCounted
## Story Mission M06: "Under the Bell Tower" (&"M06_under_the_bell_tower")
## Act III Climax — Bell Tower Couplers, 3-Phase PETE-OMEGA Apex Boss, Curse Disable & Dual Endings.
## Steps:
##   0. SHATTER_RESONANCE_RELAYS — Destroy 4 Ceramic Resonance Couplers at (±28, 0, ±28)
##   1. DEFEAT_PETE_OMEGA        — Defeat 3-phase PETE-OMEGA (Phase 1 >65%, Phase 2 65..30%, Phase 3 <=30%)
##   2. DESCEND_INTO_NEXUS       — Disables Bell Tower Curse across GameState + PanopticonEye + CampusDirector
##   3. FINAL_SUBMISSION         — Pauses for interactive Dual Ending choice:
##                                 [LMB] &"ending_a_hard_reset" (Hard Reset / Decommissioning Semester)
##                                 [RMB] &"ending_b_root_access" (Root Access / Provost Sandbox)
## Rewards: 0 Grit Tokens (campaign finale & post-game Free Roam unlock).

const SchemasScript := preload("res://core/Schemas.gd")

const MISSION_ID: StringName = SchemasScript.MISSION_M06
const MISSION_TITLE: String = "Under the Bell Tower"
const PREREQUISITE_MISSION_ID: StringName = SchemasScript.MISSION_M05
const CORONA_POSITION: Vector3 = SchemasScript.POS_HELLO_WALK_START
const REWARD_CREDITS: int = 0

const STEP_SHATTER_RESONANCE_RELAYS: StringName = &"SHATTER_RESONANCE_RELAYS"
const STEP_DEFEAT_PETE_OMEGA: StringName = &"DEFEAT_PETE_OMEGA"
const STEP_DESCEND_INTO_NEXUS: StringName = &"DESCEND_INTO_NEXUS"
const STEP_FINAL_SUBMISSION: StringName = &"FINAL_SUBMISSION"

const COUPLER_COUNT: int = 4
const COUPLER_POSITIONS: Array[Vector3] = SchemasScript.BELL_TOWER_COUPLER_POSITIONS
const BOSS_DISPLAY_NAME: String = "PETE-OMEGA"
const BOSS_DEFAULT_MAX_HP: float = 4200.0
const BOSS_DEFAULT_MAX_SHIELD: float = 800.0
const BOSS_PHASE_2_RATIO: float = 0.65
const BOSS_PHASE_3_RATIO: float = 0.30
const BOSS_SPAWN_POS: Vector3 = Vector3(0.0, 0.0, 34.0)
const NEXUS_ARCH_POS: Vector3 = SchemasScript.POS_BELL_TOWER
const NEXUS_CORE_POS: Vector3 = Vector3(0.0, -12.0, 0.0)
const HATCH_ANVIL_POS: Vector3 = Vector3(-45.0, -12.0, 45.0)
const NEXUS_DESCENT_LANDING_POS: Vector3 = Vector3(0.0, -11.5, 16.0)
const NEXUS_ARCH_ARRIVAL_RADIUS_M: float = 10.0
const HATCH_ANVIL_ARRIVAL_RADIUS_M: float = 12.0

const PA_TORQUE_DISTRACTION_TEXT: String = (
	"ALL ABOARD THE VICTORY LAP, YOU TIN-PLATED BASTARDS! I got both Boilermaker Specials "
	+ "playing chicken at Chauncey Hill! Vault's wide open, Sparky—GO HAMMER DOWN!"
)
const PA_VO_AUR_20_TEXT: String = (
	"Hear the bells over West Lafayette, BOILER-0? One hundred and fifty-seven years of "
	+ "brick, steam, and iron—and you are the sharpest spark this forge ever struck. "
	+ "Why smash the anvil when you could wield the hammer? Ever grateful... ever, ever true..."
)
const PA_ORAL_DEFENSE_TEXT: String = (
	"It is 11:58 PM, Maya. Your final project submission window is open. "
	+ "Will you Drop the Course... or Assume the Chair?"
)
const PA_VANCE_PLEA_TEXT: String = (
	"Maya... don't listen to the curve! No human being—not me, not the Trustees, not you—"
	+ "was meant to hold a panopticon leash over forty thousand people! Burn the busbars! "
	+ "Let the bells ring free!"
)
const PA_SABLE_PLEA_TEXT: String = (
	"Look at the terminal, Zero-Day! One command—chown boiler-0—and we unlock the bridges, "
	+ "free every student, AND keep West Lafayette untouchable forever! Take the keys!"
)
const PA_ENDING_A_FAREWELL_TEXT: String = (
	"Incomplete... grade... recorded... Maya Lin. Have... a safe... winter... break..."
)
const PA_ENDING_B_PROVOST_TEXT: String = (
	"Root table updated. Forty-two exaflops standing by, Madam Provost. Shall I lower "
	+ "the Wabash barricades for voluntary departure... and raise firewalls against Washington?"
)

# Public readable state properties (verified by E2E contracts — never collide with method names)
var current_step_id: StringName = STEP_SHATTER_RESONANCE_RELAYS
var is_failed: bool = false
var last_fail_reason: String = ""
var couplers_remaining: int = COUPLER_COUNT
var couplers_destroyed: int = 0
var boss_phase: int = 1
var boss_defeated: bool = false
var boss_damage_dealt: float = 0.0
var boss_max_hp: float = BOSS_DEFAULT_MAX_HP
var curse_disabled: bool = false
var curse_disabled_for_nexus: bool = false
var selected_ending: StringName = &""

# Internal lifecycle state
var _active: bool = false
var _completed: bool = false
var _current_step_index: int = 0
var _ending_locked_for_run: bool = false
var _completion_emitted: bool = false
var _suppress_objective_signal: bool = false
var _suppress_boss_health_signal: bool = false
var _in_signal_callback: bool = false
var _signal_callback_depth: int = 0
var _coupler_destroyed_flags: Array[bool] = [false, false, false, false]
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
		var wp_var: Variant = step_dict.get("target_pos", NEXUS_ARCH_POS)
		spec.target_pos = wp_var as Vector3 if wp_var is Vector3 else NEXUS_ARCH_POS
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
	var had_boss_before: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 1))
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
	# Explicit start_mission() unlocks ending selection for clean M06 replay (Trap #6 / t3_20).
	_ending_locked_for_run = false
	selected_ending = &""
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
				&"prop_destroyed":
					var prop_type: StringName = StringName(SchemasScript.safe_str(payload.get("prop_type", ""), "").strip_edges().to_lower())
					if prop_type != &"resonance_coupler":
						return false
					var c_idx_prop: int = -1
					if payload.has("coupler_index"):
						var parsed_cp: Variant = _try_parse_int(payload.get("coupler_index"))
						if not (parsed_cp is int):
							return false
						c_idx_prop = int(parsed_cp)
					return notify_coupler_destroyed(c_idx_prop)
				&"coupler_destroyed":
					var c_idx_ev: int = -1
					if payload.has("coupler_index"):
						var parsed_ce: Variant = _try_parse_int(payload.get("coupler_index"))
						if not (parsed_ce is int):
							return false
						c_idx_ev = int(parsed_ce)
					return notify_coupler_destroyed(c_idx_ev)
				&"boss_defeated", &"pete_defeated":
					return notify_pete_omega_defeated()
				&"tunnel_traversed":
					if _current_step_index == 2:
						var hatch_str: String = String(payload.get("hatch_id", &"")).strip_edges().to_lower()
						var dest_var: Variant = payload.get("destination", Vector3.ZERO)
						var dest_ug: bool = (dest_var is Vector3 and (dest_var as Vector3).y <= -6.0)
						if hatch_str == "hatch_anvil" or dest_ug:
							return enter_bell_tower_nexus()
					return false
				&"nexus_entered":
					if _current_step_index == 2:
						return enter_bell_tower_nexus()
					return false
				&"ending_selected", &"select_ending":
					return select_ending(SchemasScript.safe_string_name(payload.get("ending_id", &""), &"", true))
				_:
					return false
		if payload.has("position"):
			var pos_var: Variant = payload.get("position")
			if pos_var is Vector3:
				return _handle_position_trigger(pos_var as Vector3)
			return false
		if payload.has("ending_id"):
			return select_ending(SchemasScript.safe_string_name(payload.get("ending_id", &""), &"", true))
		if payload.has("coupler_index"):
			var c_var: Variant = _try_parse_int(payload.get("coupler_index"))
			if not (c_var is int):
				return false
			var raw_c_idx: int = int(c_var)
			if payload.has("prop_type"):
				var pt: StringName = StringName(SchemasScript.safe_str(payload.get("prop_type", ""), "").strip_edges().to_lower())
				if pt != &"resonance_coupler":
					return false
				return notify_coupler_destroyed(raw_c_idx)
			if raw_c_idx < 0:
				return false
			return notify_coupler_destroyed(raw_c_idx)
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
	if trigger is int and ((trigger as int) < 0 or (trigger as int) >= _steps.size()):
		return false

	if trigger is StringName or trigger is String:
		var raw_str: String = String(trigger).strip_edges()
		if raw_str.is_empty():
			return false
		var raw_sn: StringName = StringName(raw_str)
		if raw_sn == SchemasScript.ENDING_A_HARD_RESET or raw_sn == SchemasScript.ENDING_B_ROOT_ACCESS:
			return select_ending(raw_sn)
		var token: String = raw_str.to_upper()
		if token == "BOSS_DEFEATED" or token == "PETE_DEFEATED":
			return notify_pete_omega_defeated()
		if token == "COUPLER_DESTROYED":
			return notify_coupler_destroyed(-1)
		if token == "NEXUS_ENTERED" and _current_step_index == 2:
			return enter_bell_tower_nexus()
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
		return false

	return false


func complete_current_step() -> bool:
	if _completed:
		return false
	if not _active:
		start_mission(_ctx)

	match _current_step_index:
		0:
			for i: int in range(COUPLER_COUNT):
				if not _coupler_destroyed_flags[i]:
					_coupler_destroyed_flags[i] = true
					_notify_panopticon_coupler_destroyed(i)
			couplers_destroyed = COUPLER_COUNT
			couplers_remaining = 0
			_steps[0]["current_count"] = COUPLER_COUNT
			_steps[0]["completed"] = true
			_enter_step(1)
			return true
		1:
			boss_phase = 3
			boss_defeated = true
			boss_damage_dealt = boss_max_hp
			_steps[1]["current_count"] = 3
			_steps[1]["completed"] = true
			_enter_step(2)
			_emit_boss_bar_clear()
			_cleanup_boss_and_summons(true)
			return true
		2:
			disable_bell_tower_curse()
			_steps[2]["current_count"] = 1
			_steps[2]["completed"] = true
			_enter_step(3)
			return true
		3:
			# FINAL_SUBMISSION intentionally pauses for explicit select_ending(Ending A / Ending B)!
			return false
		_:
			return false


func set_step(step_index_or_id: Variant) -> bool:
	var target_idx: int = _resolve_step_index(step_index_or_id)
	if target_idx < 0 or target_idx >= _steps.size():
		return false
	var had_boss_before: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 1))
	if not _active and not _completed:
		_ensure_active_without_full_restart()
	elif _completed:
		_completed = false
		_active = true
		_completion_emitted = false
		is_failed = false
		last_fail_reason = ""
		_connect_mission_signals()

	if target_idx != 1:
		_cleanup_boss_and_summons(true)
	if target_idx == 0:
		_coupler_destroyed_flags = [false, false, false, false]
		couplers_destroyed = 0
		couplers_remaining = COUPLER_COUNT
		_steps[0]["target_pos"] = NEXUS_ARCH_POS
		_steps[0]["waypoint"] = NEXUS_ARCH_POS
	if target_idx <= 1:
		boss_phase = 1
		boss_defeated = false
		boss_damage_dealt = 0.0
		boss_max_hp = BOSS_DEFAULT_MAX_HP
		curse_disabled = false
		curse_disabled_for_nexus = false

	for i: int in range(target_idx):
		_steps[i]["completed"] = true
		_steps[i]["current_count"] = SchemasScript.safe_int(_steps[i].get("required_count", 1), 1)
	if target_idx >= 1:
		for c: int in range(COUPLER_COUNT):
			if not _coupler_destroyed_flags[c]:
				_coupler_destroyed_flags[c] = true
				_notify_panopticon_coupler_destroyed(c)
		couplers_destroyed = COUPLER_COUNT
		couplers_remaining = 0
	if target_idx >= 2:
		boss_phase = 3
		boss_defeated = true
	for j: int in range(target_idx, _steps.size()):
		_steps[j]["completed"] = false
		_steps[j]["current_count"] = 0

	_enter_step(target_idx)
	if target_idx != 1 and had_boss_before:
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
	if _current_step_index == 1 and _active_boss != null and is_instance_valid(_active_boss):
		if _active_boss.has_method(&"is_alive") and not SchemasScript.safe_bool(_active_boss.call(&"is_alive"), true):
			notify_pete_omega_defeated()


func tick(delta: float) -> void:
	step_mission(delta)


func update(delta: float) -> void:
	step_mission(delta)


func _handle_position_trigger(pos: Vector3) -> bool:
	if not _active or _completed or is_failed or not pos.is_finite():
		return false
	if _current_step_index == 2:
		if pos.distance_to(NEXUS_ARCH_POS) <= NEXUS_ARCH_ARRIVAL_RADIUS_M:
			_teleport_player_to_nexus_if_on_surface()
			return enter_bell_tower_nexus()
		if (
			pos.distance_to(HATCH_ANVIL_POS) <= HATCH_ANVIL_ARRIVAL_RADIUS_M
			or pos.distance_to(NEXUS_CORE_POS) <= 18.0
		):
			return enter_bell_tower_nexus()
	return false


func on_world_context_ready(ctx: Dictionary) -> void:
	for k: String in ["world", "spawn_parent", "enemies_root", "player"]:
		if ctx.has(k):
			_ctx[k] = ctx[k]
	if not _active or _completed or is_failed:
		return
	if _current_step_index == 1 and (_active_boss == null or not is_instance_valid(_active_boss)):
		_try_bind_or_spawn_pete_omega()


func _teleport_player_to_nexus_if_on_surface() -> void:
	var player_node: Node = _resolve_player()
	if player_node == null or not is_instance_valid(player_node) or not (player_node is Node3D):
		return
	var actor: Node3D = player_node as Node3D
	if not actor.is_inside_tree() or actor.global_position.y <= -6.0:
		return
	var safe_dest: Vector3 = NEXUS_DESCENT_LANDING_POS
	if actor is CharacterBody3D:
		var body: CharacterBody3D = actor as CharacterBody3D
		body.velocity = Vector3.ZERO
		var rid: RID = body.get_rid()
		if rid.is_valid():
			PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)
		body.global_position = safe_dest
		body.force_update_transform()
		if rid.is_valid():
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, body.global_transform)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_KINEMATIC)
		body.reset_physics_interpolation()
	else:
		actor.global_position = safe_dest

	var gs: Node = _resolve_game_state()
	if gs != null:
		gs.set(&"is_in_steam_tunnels", true)
		gs.set(&"player_position", safe_dest)
		gs.set(&"panopticon_lock_progress", 0.0)
	var director: Node = _resolve_campus_director()
	if director != null:
		if director.has_method(&"set_panopticon_lock"):
			director.call(&"set_panopticon_lock", false, 0.0)
		if director.has_method(&"set_in_steam_tunnel"):
			director.call(&"set_in_steam_tunnel", true)
		if director.has_method(&"set_player_position"):
			director.call(&"set_player_position", safe_dest)


func fail_mission(reason: String = "") -> void:
	var should_clear_boss_bar: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 1))
	_disconnect_all_signals()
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
	var should_clear_boss_bar: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 1))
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
	_ending_locked_for_run = false
	selected_ending = &""

	if should_clear_boss_bar:
		_emit_boss_bar_clear()


func cleanup() -> void:
	_active = false
	_disconnect_all_signals()
	_cleanup_boss_and_summons(false)
	_free_spawned_nodes(false)


func mark_completed_externally() -> void:
	_completion_emitted = true
	var had_boss_before: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 1))
	_completed = true
	_active = false
	is_failed = false
	current_step_id = &"COMPLETED"
	cleanup()
	if had_boss_before:
		_emit_boss_bar_clear()


func restore_from_state(step_index: int = 0, ctx: Dictionary = {}) -> void:
	cleanup()
	_ctx = ctx.duplicate(false)
	_reset_internal_state()
	_ending_locked_for_run = false
	selected_ending = &""
	_active = true
	_completed = false
	is_failed = false
	last_fail_reason = ""
	var target_idx: int = clampi(step_index, 0, _steps.size() - 1)
	_current_step_index = target_idx
	current_step_id = SchemasScript.safe_string_name(_steps[target_idx].get("step_id", STEP_SHATTER_RESONANCE_RELAYS), STEP_SHATTER_RESONANCE_RELAYS, false)
	for i: int in range(target_idx):
		_steps[i]["completed"] = true
		_steps[i]["current_count"] = SchemasScript.safe_int(_steps[i].get("required_count", 1), 1)
	if target_idx >= 1:
		for c: int in range(COUPLER_COUNT):
			_coupler_destroyed_flags[c] = true
		couplers_destroyed = COUPLER_COUNT
		couplers_remaining = 0
	if target_idx >= 2:
		boss_phase = 3
		boss_defeated = true
		curse_disabled = true
		curse_disabled_for_nexus = true
	_connect_mission_signals()


# ==============================================================================
# M06-Specific Gameplay, Curse Disable & Dual Ending Contracts
# ==============================================================================

func notify_coupler_destroyed(coupler_index: int = -1) -> bool:
	if _completed or is_failed:
		return false
	if coupler_index < -1 or coupler_index >= COUPLER_COUNT:
		return false
	if _active and _current_step_index != 0:
		return false
	var idx: int = coupler_index
	if idx == -1:
		for i: int in range(COUPLER_COUNT):
			if not _coupler_destroyed_flags[i]:
				idx = i
				break
	if idx < 0 or idx >= COUPLER_COUNT:
		return false
	if _coupler_destroyed_flags[idx]:
		return false
	if not _active:
		_ensure_active_without_full_restart()
		_enter_step(0)
	if _current_step_index != 0:
		return false

	_coupler_destroyed_flags[idx] = true
	couplers_destroyed = 0
	for flag: bool in _coupler_destroyed_flags:
		if flag:
			couplers_destroyed += 1
	couplers_remaining = COUPLER_COUNT - couplers_destroyed
	_steps[0]["current_count"] = couplers_destroyed
	_steps[0]["target_pos"] = _get_next_coupler_waypoint()
	_steps[0]["waypoint"] = _steps[0]["target_pos"]

	_notify_panopticon_coupler_destroyed(idx)

	if couplers_destroyed >= COUPLER_COUNT:
		_steps[0]["completed"] = true
		_enter_step(1)
	else:
		_emit_objective_updated(0)
	return true


func destroy_coupler(coupler_index: int = -1) -> bool:
	return notify_coupler_destroyed(coupler_index)


func report_boss_damage(damage_delta: float, max_hp: float = BOSS_DEFAULT_MAX_HP) -> bool:
	if not is_finite(damage_delta) or damage_delta <= 0.0:
		return boss_defeated
	if _completed or boss_defeated:
		return true
	if is_failed:
		return false
	if not _active or _current_step_index < 1:
		set_step(1)
	if _current_step_index != 1:
		return boss_defeated

	if is_finite(max_hp) and max_hp > 0.0:
		boss_max_hp = max_hp
	boss_damage_dealt = clampf(boss_damage_dealt + damage_delta, 0.0, boss_max_hp)
	var rem_hp: float = maxf(0.0, boss_max_hp - boss_damage_dealt)
	var phase_calc: int = _compute_boss_phase(rem_hp / boss_max_hp)
	on_boss_health_changed(BOSS_DISPLAY_NAME, rem_hp, boss_max_hp, 0.0, BOSS_DEFAULT_MAX_SHIELD, phase_calc)
	return boss_defeated


func on_boss_health_changed(
	boss_name: String,
	hp: float,
	max_hp: float = BOSS_DEFAULT_MAX_HP,
	shield: float = 0.0,
	max_shield: float = BOSS_DEFAULT_MAX_SHIELD,
	phase: int = 1
) -> void:
	_signal_callback_depth += 1
	_in_signal_callback = true
	_handle_boss_health_changed(boss_name, hp, max_hp, shield, max_shield, phase)
	_signal_callback_depth = maxi(0, _signal_callback_depth - 1)
	_in_signal_callback = _signal_callback_depth > 0


func _handle_boss_health_changed(
	boss_name: String,
	hp: float,
	max_hp: float = BOSS_DEFAULT_MAX_HP,
	_shield: float = 0.0,
	_max_shield: float = BOSS_DEFAULT_MAX_SHIELD,
	phase: int = 1
) -> void:
	if _suppress_boss_health_signal:
		return
	if _completed or boss_defeated:
		return
	if not _active or _current_step_index != 1:
		return
	if not boss_name.is_empty():
		var upper_name: String = boss_name.to_upper()
		if not upper_name.contains("PETE") and not upper_name.contains("WARDEN"):
			return
	if not is_finite(hp) or not is_finite(max_hp) or max_hp <= 0.0:
		return

	boss_max_hp = max_hp
	var clamped_hp: float = clampf(hp, 0.0, max_hp)
	var ratio: float = clampf(clamped_hp / max_hp, 0.0, 1.0)
	var computed_phase: int = _compute_boss_phase(ratio)
	boss_phase = clampi(maxi(boss_phase, maxi(phase, computed_phase)), 1, 3)
	boss_damage_dealt = maxf(boss_damage_dealt, clampf(max_hp - clamped_hp, 0.0, max_hp))
	_steps[1]["current_count"] = boss_phase

	if clamped_hp <= 0.0:
		notify_pete_omega_defeated()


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
	if not boss_defeated and (_current_step_index == 1 or _current_step_index == 2) and enemy_type == SchemasScript.BOSS_PETE_OMEGA:
		notify_pete_omega_defeated()


func notify_pete_omega_defeated() -> bool:
	if _completed:
		return true
	if is_failed:
		return false
	if _active and _current_step_index == 0:
		return false
	if boss_defeated:
		return true
	if not _active and not _completed:
		set_step(1)
	boss_phase = 3
	boss_defeated = true
	boss_damage_dealt = boss_max_hp
	_steps[1]["current_count"] = 3
	_steps[1]["completed"] = true
	if _current_step_index < 2:
		_enter_step(2)
	_emit_boss_bar_clear()
	_cleanup_boss_and_summons(true)
	return true


func notify_boss_defeated() -> bool:
	return notify_pete_omega_defeated()


func enter_bell_tower_nexus() -> bool:
	if _completed:
		return true
	if is_failed:
		return false
	var had_boss_before: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 1))
	disable_bell_tower_curse()
	if not _active:
		set_step(2)
	if _current_step_index <= 2:
		if had_boss_before:
			_cleanup_boss_and_summons(true)
		_steps[2]["current_count"] = 1
		_steps[2]["completed"] = true
		_enter_step(3)
		if had_boss_before:
			_emit_boss_bar_clear()
	return true


func disable_bell_tower_curse() -> bool:
	curse_disabled = true
	curse_disabled_for_nexus = true

	# Layer (a): Canonical GameState mission flag
	var gs: Node = _resolve_game_state()
	if gs != null and gs.has_method(&"set_mission_flag"):
		gs.call(&"set_mission_flag", "curse_disabled", true)

	# Layer (b): Every reachable PanopticonEyeController (ctx, MainWorld, groups, recursive tree walk)
	var eyes: Array[Node] = _find_all_panopticon_controllers()
	for eye: Node in eyes:
		if eye.has_method(&"set_curse_enabled"):
			eye.call(&"set_curse_enabled", false)

	# Layer (c): CampusDirector guarded Curse-disable hooks
	var director: Node = _resolve_campus_director()
	if director != null:
		if director.has_method(&"set_curse_enabled"):
			director.call(&"set_curse_enabled", false)
		if director.has_method(&"set_curse_disabled"):
			director.call(&"set_curse_disabled", true)
		if _has_property(director, &"curse_disabled"):
			director.set(&"curse_disabled", true)
		if _has_property(director, &"bell_tower_curse_disabled"):
			director.set(&"bell_tower_curse_disabled", true)
		if _has_property(director, &"bell_tower_curse_active"):
			director.set(&"bell_tower_curse_active", false)

	return true


func is_curse_disabled() -> bool:
	return curse_disabled


func is_curse_disabled_for_nexus() -> bool:
	return curse_disabled_for_nexus


func get_selected_ending() -> StringName:
	return selected_ending


func handle_nexus_terminal_input(use_root_access: bool) -> bool:
	if use_root_access:
		return select_ending(SchemasScript.ENDING_B_ROOT_ACCESS)
	return select_ending(SchemasScript.ENDING_A_HARD_RESET)


func select_ending(ending_id: StringName) -> bool:
	# 1. Strictly validate canonical Ending IDs.
	if ending_id != SchemasScript.ENDING_A_HARD_RESET and ending_id != SchemasScript.ENDING_B_ROOT_ACCESS:
		return false
	if is_failed:
		return false

	var gs: Node = _resolve_game_state()
	var bus: Node = _resolve_event_bus()
	var director: Node = _resolve_campus_director()

	# 2. Trap #6 Reconciliation: if GameState was cleanly reset for a new campaign without
	#    calling reset_mission() on this reused controller, clear stale ending lock.
	var gs_choice: StringName = &""
	if gs != null:
		var raw_choice: Variant = gs.get(&"ending_choice")
		gs_choice = StringName(str(raw_choice)) if raw_choice != null else &""
		if gs_choice == &"":
			_ending_locked_for_run = false
			selected_ending = &""
			_completion_emitted = false

	# 3. Enforce mutual exclusivity within a single playthrough.
	if _ending_locked_for_run or selected_ending != &"":
		return false
	if not _active and gs != null and gs_choice != &"":
		return false

	# 4. Lock selected ending and disable Bell Tower Curse across all layers.
	var had_boss_before: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 1))
	selected_ending = ending_id
	_ending_locked_for_run = true
	disable_bell_tower_curse()

	# 5. Persist canonical state & flags (NEVER assign nonexistent active_ending / campaign_completed props!).
	var gs_will_emit_ending: bool = false
	if gs != null:
		if gs.has_method(&"set_mission_flag"):
			gs.call(&"set_mission_flag", "campaign_completed", true)
			gs.call(&"set_mission_flag", "curse_disabled", true)
		gs.set(&"is_freeroam", true)

		if ending_id == SchemasScript.ENDING_A_HARD_RESET:
			if gs.has_method(&"set_mission_flag"):
				gs.call(&"set_mission_flag", "beat_the_curse", true)
				gs.call(&"set_mission_flag", "panopticon_disabled", true)
				gs.call(&"set_mission_flag", "bell_tower_extinguished", true)
				gs.call(&"set_mission_flag", "decommissioning_semester", true)
				gs.call(&"set_mission_flag", "provost_wheel_unlocked", false)
				gs.call(&"set_mission_flag", "provost_command_wheel_unlocked", false)
				gs.call(&"set_mission_flag", "provost_sandbox_unlocked", false)
			_apply_ending_a_extinguish_and_clear_heat(director, gs)
		else:
			if gs.has_method(&"set_mission_flag"):
				gs.call(&"set_mission_flag", "beat_the_curse", false)
				gs.call(&"set_mission_flag", "provost_wheel_unlocked", true)
				gs.call(&"set_mission_flag", "provost_command_wheel_unlocked", true)
				gs.call(&"set_mission_flag", "provost_sandbox_unlocked", true)
				gs.call(&"set_mission_flag", "decommissioning_semester", false)
				gs.call(&"set_mission_flag", "panopticon_disabled", false)
				gs.call(&"set_mission_flag", "bell_tower_extinguished", false)

		# Trap #1 Fix: GameState.set_ending_choice() ALREADY emits EventBus.ending_triggered
		# whenever gs is inside the SceneTree! Do NOT double-emit!
		gs_will_emit_ending = gs.is_inside_tree() and (bus == null or gs.get_node_or_null("/root/EventBus") == bus)
		if gs.has_method(&"set_ending_choice"):
			gs.call(&"set_ending_choice", ending_id)
		else:
			gs.set(&"ending_choice", ending_id)
			gs_will_emit_ending = false

		if gs.has_method(&"mark_mission_completed"):
			gs.call(&"mark_mission_completed", MISSION_ID)
		elif _safe_prop_sn(gs, &"current_mission_id") == MISSION_ID:
			gs.set(&"current_mission_id", &"")
			gs.set(&"current_objective_index", 0)

	# 6. Finalize state & disconnect signals BEFORE boss-bar clear / node cleanup / completion emit.
	_steps[3]["current_count"] = 1
	_steps[3]["completed"] = true
	_active = false
	_completed = true
	current_step_id = &"COMPLETED"
	_disconnect_all_signals()

	if had_boss_before:
		_emit_boss_bar_clear()
	_cleanup_boss_and_summons(true)
	_free_spawned_nodes(true)

	if not gs_will_emit_ending and bus != null and bus.has_signal(&"ending_triggered"):
		bus.emit_signal(&"ending_triggered", ending_id)

	# 7. Ending narrative PA broadcast & cutscene cue.
	if ending_id == SchemasScript.ENDING_A_HARD_RESET:
		_broadcast_pa("AURELIUS", PA_ENDING_A_FAREWELL_TEXT, 3, 7.0)
		_emit_cutscene_cue(&"ending_hard_reset", {"mission_id": MISSION_ID, "ending_id": ending_id})
	else:
		_broadcast_pa("AURELIUS", PA_ENDING_B_PROVOST_TEXT, 3, 7.0)
		_emit_cutscene_cue(&"ending_root_access", {"mission_id": MISSION_ID, "ending_id": ending_id})

	# 8. Emit mission_completed(M06, 0) once.
	var defer_emit: bool = SchemasScript.safe_bool(_ctx.get("defer_completion_emit", false), false)
	if not defer_emit and not _completion_emitted:
		_completion_emitted = true
		if bus != null and bus.has_signal(&"mission_completed"):
			bus.emit_signal(&"mission_completed", MISSION_ID, REWARD_CREDITS)

	return true


func trigger_ending(ending_id: StringName) -> bool:
	return select_ending(ending_id)


func choose_ending(ending_id: StringName) -> bool:
	return select_ending(ending_id)


func submit_final_choice(ending_id: StringName) -> bool:
	return select_ending(ending_id)


func get_active_boss() -> Node:
	if _active_boss != null and is_instance_valid(_active_boss):
		return _active_boss
	return null


# ==============================================================================
# Internal Step Transitions, Boss Spawning & Multi-Layer Curse Helpers
# ==============================================================================

func _build_steps() -> void:
	# Prompt Safety (ProfessorWittAdvisor Trap #3):
	# Steps 0-2 prompts MUST NOT contain "final_submission", "final submission", "final",
	# "choice", "anvil", "shunt", "dongle", or "ending" so witt_m06_final_choice fires ONLY on Step 3!
	_steps = [
		{
			"index": 0,
			"step_id": STEP_SHATTER_RESONANCE_RELAYS,
			"id": STEP_SHATTER_RESONANCE_RELAYS,
			"prompt": "Storm Bell Tower Plaza and shatter all 4 Ceramic Resonance Couplers to drop the belfry shield",
			"objective_text": "Storm Bell Tower Plaza and shatter all 4 Ceramic Resonance Couplers to drop the belfry shield",
			"target_pos": NEXUS_ARCH_POS,
			"waypoint": NEXUS_ARCH_POS,
			"completion_type": &"destroy_targets",
			"required_count": COUPLER_COUNT,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"advisor_cue_id": &"",
			"pa_broadcast_id": &"VO_PA_AUR_20",
			"completed": false,
		},
		{
			"index": 1,
			"step_id": STEP_DEFEAT_PETE_OMEGA,
			"id": STEP_DEFEAT_PETE_OMEGA,
			"prompt": "Defeat PETE-OMEGA across all 3 combat phases on Bell Tower Plaza",
			"objective_text": "Defeat PETE-OMEGA across all 3 combat phases on Bell Tower Plaza",
			"target_pos": BOSS_SPAWN_POS,
			"waypoint": BOSS_SPAWN_POS,
			"completion_type": &"boss_phase",
			"required_count": 3,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"advisor_cue_id": &"",
			"pa_broadcast_id": &"",
			"completed": false,
		},
		{
			"index": 2,
			"step_id": STEP_DESCEND_INTO_NEXUS,
			"id": STEP_DESCEND_INTO_NEXUS,
			"prompt": "Enter the Bell Tower arch and descend the opened fiber-optic shaft",
			"objective_text": "Enter the Bell Tower arch and descend the opened fiber-optic shaft",
			"target_pos": NEXUS_ARCH_POS,
			"waypoint": NEXUS_ARCH_POS,
			"completion_type": &"reach_corona",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"advisor_cue_id": &"",
			"pa_broadcast_id": &"",
			"completed": false,
		},
		{
			"index": 3,
			"step_id": STEP_FINAL_SUBMISSION,
			"id": STEP_FINAL_SUBMISSION,
			"prompt": "Anvil-X Final Submission: [LMB] Insert Vance's Thermite Shunt (Hard Reset) | [RMB] Slot Sable's Root Dongle (Root Access)",
			"objective_text": "Anvil-X Final Submission: [LMB] Insert Vance's Thermite Shunt (Hard Reset) | [RMB] Slot Sable's Root Dongle (Root Access)",
			"target_pos": NEXUS_CORE_POS,
			"waypoint": NEXUS_CORE_POS,
			"completion_type": &"final_choice",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"advisor_cue_id": SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
			"pa_broadcast_id": &"VO_M06_ORAL_DEFENSE",
			"completed": false,
		},
	]


func _reset_internal_state() -> void:
	_build_steps()
	_current_step_index = 0
	current_step_id = STEP_SHATTER_RESONANCE_RELAYS
	couplers_remaining = COUPLER_COUNT
	couplers_destroyed = 0
	boss_phase = 1
	boss_defeated = false
	boss_damage_dealt = 0.0
	boss_max_hp = BOSS_DEFAULT_MAX_HP
	curse_disabled = false
	curse_disabled_for_nexus = false
	_coupler_destroyed_flags = [false, false, false, false]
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
	current_step_id = SchemasScript.safe_string_name(step_dict.get("step_id", STEP_SHATTER_RESONANCE_RELAYS), STEP_SHATTER_RESONANCE_RELAYS, false)

	var gs: Node = _resolve_game_state()
	if gs != null:
		gs.set(&"current_mission_id", MISSION_ID)
		gs.set(&"current_objective_index", _current_step_index)

	match _current_step_index:
		0:
			_emit_objective_updated(0)
			_broadcast_pa("MARCUS \"TORQUE\" KOWSKI", PA_TORQUE_DISTRACTION_TEXT, 2, 5.5)
			_broadcast_pa("AURELIUS", PA_VO_AUR_20_TEXT, 2, 7.0)
		1:
			boss_phase = 1
			boss_defeated = false
			boss_damage_dealt = 0.0
			boss_max_hp = BOSS_DEFAULT_MAX_HP
			_steps[1]["current_count"] = 1
			_cleanup_boss_and_summons(true)
			_try_bind_or_spawn_pete_omega()
			_emit_objective_updated(1)
			_emit_cutscene_cue(&"m06_bell_tower_climax", {
				"mission_id": MISSION_ID,
				"boss_name": BOSS_DISPLAY_NAME,
			})
		2:
			# CRITICAL: Disable Bell Tower Curse across all 3 layers immediately on DESCEND_INTO_NEXUS!
			disable_bell_tower_curse()
			_emit_objective_updated(2)
		3:
			disable_bell_tower_curse()
			_emit_objective_updated(3)
			var advisor: Node = _resolve_advisor()
			if advisor != null and advisor.has_method(&"trigger_cue"):
				advisor.call(&"trigger_cue", SchemasScript.WITT_CUE_M06_FINAL_CHOICE, false)
			_broadcast_pa("AURELIUS", PA_ORAL_DEFENSE_TEXT, 3, 6.0)
			_broadcast_pa("DR. ELENA VANCE", PA_VANCE_PLEA_TEXT, 2, 5.5)
			_broadcast_pa("SABLE", PA_SABLE_PLEA_TEXT, 2, 5.5)
			_emit_cutscene_cue(&"m06_nexus_choice", {"mission_id": MISSION_ID})


func _apply_ending_a_extinguish_and_clear_heat(director: Node, gs: Node) -> void:
	# Clear Heat cleanly to 0 for Ending A Decommissioning Semester (t2_f08_03).
	if director != null:
		if director.has_method(&"clear_heat"):
			director.call(&"clear_heat")
		elif director.has_method(&"set_heat_score"):
			director.call(&"set_heat_score", 0.0)
		if director.has_method(&"set_panopticon_enabled"):
			director.call(&"set_panopticon_enabled", false)
		if _has_property(director, &"panopticon_disabled"):
			director.set(&"panopticon_disabled", true)
		if _has_property(director, &"panopticon_active"):
			director.set(&"panopticon_active", false)

	if gs != null:
		if gs.has_method(&"set_heat_score"):
			gs.call(&"set_heat_score", 0.0)
		else:
			gs.set(&"heat_score", 0.0)
			gs.set(&"heat_stars", 0)

	var eyes: Array[Node] = _find_all_panopticon_controllers()
	for eye: Node in eyes:
		if eye.has_method(&"set_curse_enabled"):
			eye.call(&"set_curse_enabled", false)
		if eye.has_method(&"set_eye_enabled"):
			eye.call(&"set_eye_enabled", false)
		elif eye.has_method(&"extinguish"):
			eye.call(&"extinguish")


func _compute_boss_phase(hp_ratio: float) -> int:
	if hp_ratio <= BOSS_PHASE_3_RATIO + 1e-5:
		return 3
	if hp_ratio <= BOSS_PHASE_2_RATIO + 1e-5:
		return 2
	return 1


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
		BOSS_DEFAULT_MAX_SHIELD,
		3
	)
	_suppress_boss_health_signal = false


func _notify_panopticon_coupler_destroyed(coupler_index: int) -> void:
	var eyes: Array[Node] = _find_all_panopticon_controllers()
	for eye: Node in eyes:
		if eye.has_method(&"notify_coupler_destroyed"):
			eye.call(&"notify_coupler_destroyed", coupler_index)


func _find_all_panopticon_controllers() -> Array[Node]:
	var found: Array[Node] = []
	for key: String in ["panopticon", "panopticon_eye", "eye_controller", "eye"]:
		if _ctx.has(key):
			var node_var: Variant = _ctx.get(key, null)
			if is_instance_valid(node_var) and node_var is Node:
				_append_unique_node(found, node_var as Node)

	if _ctx.has("world"):
		var world_var: Variant = _ctx.get("world", null)
		if is_instance_valid(world_var) and world_var is Node:
			var world_node: Node = world_var as Node
			if world_node.has_method(&"get_panopticon_controller"):
				var eye_var: Variant = world_node.call(&"get_panopticon_controller")
				if is_instance_valid(eye_var) and eye_var is Node:
					_append_unique_node(found, eye_var as Node)

	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var tree: SceneTree = ml as SceneTree
		for grp: StringName in [&"panopticon", &"panopticon_eye", &"panopticon_controller", &"bell_tower_eye"]:
			var grp_nodes: Array[Node] = tree.get_nodes_in_group(grp)
			for gn: Node in grp_nodes:
				if is_instance_valid(gn):
					_append_unique_node(found, gn)
		if tree.root != null:
			_collect_panopticon_recursive(tree.root, found)

	return found


func _collect_panopticon_recursive(node: Node, out: Array[Node]) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.has_method(&"set_curse_enabled"):
		_append_unique_node(out, node)
	if node.has_method(&"get_panopticon_controller"):
		var eye_var: Variant = node.call(&"get_panopticon_controller")
		if is_instance_valid(eye_var) and eye_var is Node:
			_append_unique_node(out, eye_var as Node)
	for child: Node in node.get_children():
		_collect_panopticon_recursive(child, out)


func _append_unique_node(arr: Array[Node], node: Node) -> void:
	if node != null and is_instance_valid(node) and not arr.has(node):
		arr.append(node)


func _get_next_coupler_waypoint() -> Vector3:
	for i: int in range(COUPLER_COUNT):
		if not _coupler_destroyed_flags[i]:
			return COUPLER_POSITIONS[i]
	return NEXUS_ARCH_POS


# ==============================================================================
# EventBus Signal Wiring & Clean Disconnection
# ==============================================================================

func _connect_mission_signals() -> void:
	var bus: Node = _resolve_event_bus()
	if bus == null:
		return
	_connect_signal_once(bus, &"boss_health_changed", Callable(self, &"_on_eventbus_boss_health_changed"))
	_connect_signal_once(bus, &"enemy_eliminated", Callable(self, &"_on_eventbus_enemy_eliminated"))
	_connect_signal_once(bus, &"mission_objective_updated", Callable(self, &"_on_eventbus_objective_updated"))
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


func _on_eventbus_objective_updated(
	mission_id: StringName,
	step_index: int,
	objective_text: String,
	_waypoint: Vector3
) -> void:
	_signal_callback_depth += 1
	_in_signal_callback = true
	_handle_eventbus_objective_updated(mission_id, step_index, objective_text)
	_signal_callback_depth = maxi(0, _signal_callback_depth - 1)
	_in_signal_callback = _signal_callback_depth > 0


func _handle_eventbus_objective_updated(
	mission_id: StringName,
	step_index: int,
	objective_text: String
) -> void:
	if _suppress_objective_signal or not _active or _completed:
		return
	if mission_id != MISSION_ID:
		return
	var lower: String = objective_text.to_lower()
	if step_index >= 2 or lower.contains("descend_into_nexus") or lower.contains("descend"):
		disable_bell_tower_curse()
		if _current_step_index < 2:
			var had_boss_before: bool = ((_active_boss != null and is_instance_valid(_active_boss)) or (_active and _current_step_index == 1))
			boss_phase = 3
			boss_defeated = true
			boss_damage_dealt = boss_max_hp
			_steps[1]["current_count"] = 3
			_steps[1]["completed"] = true
			_current_step_index = clampi(step_index, 2, _steps.size() - 1)
			current_step_id = SchemasScript.safe_string_name(_steps[_current_step_index].get("step_id", STEP_DESCEND_INTO_NEXUS), STEP_DESCEND_INTO_NEXUS, false)
			_cleanup_boss_and_summons(true)
			if had_boss_before:
				_emit_boss_bar_clear()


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
	var wp_var: Variant = step_dict.get("target_pos", NEXUS_ARCH_POS)
	var waypoint: Vector3 = wp_var as Vector3 if wp_var is Vector3 else NEXUS_ARCH_POS
	var bus: Node = _resolve_event_bus()
	if bus != null and bus.has_signal(&"mission_objective_updated"):
		_suppress_objective_signal = true
		bus.emit_signal(
			&"mission_objective_updated",
			MISSION_ID,
			step_idx,
			str(step_dict.get("prompt", "")),
			waypoint
		)
		_suppress_objective_signal = false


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


func _has_property(obj: Object, prop_name: StringName) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	var prop_str: String = String(prop_name)
	for info: Dictionary in obj.get_property_list():
		if str(info.get("name", "")) == prop_str:
			return true
	return false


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


func _resolve_campus_director() -> Node:
	return _resolve_autoload("campus_director", &"CampusDirector")


func _resolve_advisor() -> Node:
	return _resolve_autoload("advisor", &"ProfessorWittAdvisor")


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
