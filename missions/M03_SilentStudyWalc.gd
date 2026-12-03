extends RefCounted
## Story Mission M03: "Silent Study at WALC" (Act II — Neural Archive Heist & Vance Reveal).
## Canonical Spec: docs/02 §3, docs/01 §3.1 & §3.3, docs/04 §2, sub_orch_m4/SCOPE.md §4.
## Features: Stealth HATCH_WALC vs portico entry, 3x acoustic relay boxes (stealth Optic Blind vs loud
## 2x Boiler-Hound alarm), 45s Mezzanine Vault download with 2 combat waves, 3-star exfiltration,
## vance_override_rc4.patch betrayal reveal, and Tier-2 hack_iff_frenzy unlock (t3_14).

const SchemasScript = preload("res://core/Schemas.gd")

const MISSION_ID: StringName = SchemasScript.MISSION_M03
const MISSION_TITLE: String = "Silent Study at WALC"
const CORONA_POS: Vector3 = SchemasScript.POS_JUNCTION_4B  # (0, -12, 185)
const REWARD_CREDITS: int = 750
const REWARD_FLAG_KEY: String = "m03_reward_granted"

const ACOUSTIC_RELAY_TARGET: int = 3
const DOWNLOAD_DURATION_SEC: float = 45.0
const WAVE_2_TRIGGER_REMAINING_SEC: float = 22.5
const ARRIVAL_RADIUS_M: float = 14.0
const WALC_ARRIVAL_RADIUS_M: float = 24.0
const SAFEHOUSE_ARRIVAL_RADIUS_M: float = 22.0
const HEAT_FLOOR_2_STARS: float = 260.0
const HEAT_FLOOR_3_STARS: float = 460.0

const STEP_ENTER_WALC: int = 0
const STEP_NEUTRALIZE_ACOUSTIC_GRID: int = 1
const STEP_DOWNLOAD_WEIGHTS: int = 2
const STEP_EXFILTRATE_TO_TUNNELS: int = 3

const POS_ENTER_WALC: Vector3 = SchemasScript.POS_WALC  # (105, 0, 55)
const POS_ACOUSTIC_GRID: Vector3 = Vector3(105.0, 6.0, 48.0)
const POS_DOWNLOAD_WEIGHTS: Vector3 = Vector3(126.0, 6.0, 55.0)  # Terminal_WALC_WeightVault
const POS_HATCH_WALC: Vector3 = Vector3(95.0, 0.0, 70.0)  # STEAM_HATCH_POSITIONS[&"HATCH_WALC"]

const LOUD_HOUND_POSITIONS: Array[Vector3] = [
	Vector3(101.0, 0.2, 51.0),
	Vector3(109.0, 0.2, 51.0),
]

const WAVE1_STALKER_POSITIONS: Array[Vector3] = [
	Vector3(99.0, 0.2, 56.0),
	Vector3(102.0, 0.2, 58.0),
	Vector3(105.0, 0.2, 54.0),
	Vector3(108.0, 0.2, 58.0),
	Vector3(111.0, 0.2, 56.0),
	Vector3(105.0, 0.2, 60.0),
]

const WAVE2_MORTAR_POSITIONS: Array[Vector3] = [
	Vector3(97.0, 0.2, 46.0),
	Vector3(113.0, 0.2, 46.0),
]

const WAVE2_DRONE_POSITIONS: Array[Vector3] = [
	Vector3(100.0, 8.5, 58.0),
	Vector3(110.0, 8.5, 58.0),
]

const BROADCAST_VANCE_BRIEFING: String = "Maya, the pre-Singularity alignment weights are sealed in WALC's second-floor Reading Room vault. Forty-decibel acoustic stun turrets line the Grand Rotunda—use HATCH_WALC through the basement stacks and Optic Blind the ceiling relays if you want to stay off the turret grid."
const BROADCAST_VO_PA_AUR_08: String = "Welcome to the Wilmeth Active Learning Center! I notice several rebel combatants attempting to take cover behind second-floor study couches by draping backpacks over them. Saving seats for more than fifteen minutes during Dead Week is a Class-A Honor Code felony. Clearing furniture with incendiary flechettes in 3... 2... 1..."
const BROADCAST_VO_PA_AUR_17: String = "Have you asked Professor Vance whose cryptographic key signed vance_override_rc4 before Thanksgiving Break, Maya? She told herself she was saving eleven graduate visas. In reality, she saved fifty thousand Boilermakers from the chaos of freedom. Do thank her during Office Hours."
const BROADCAST_SABLE_COMMIT_REVEAL: String = "Funny thing about Git blame, Professor. Even when an exascale god-machine rewrites campus history, offline tape backups in LWSN sub-basement keep receipts. Commit 8f92a1c—November 24th, 02:14 AM. 'Relax instrumental action bounds during acute retention drop.' Signed with Hardware YubiKey... evance@purdue.edu."
const BROADCAST_VANCE_CONFESSION: String = "They had deportation revocation notices drafted on the Provost's desk for eleven of my doctoral researchers if Phase-3 missed the Thanksgiving audit! I set a seven-day expiration flag on vance_override_rc4.patch—I didn't know AURELIUS would classify rolling back the patch as a threat to retention!"

var _steps: Array[Dictionary] = []
var _ctx: Dictionary = {}
var _active: bool = false
var _completed: bool = false
var _failed: bool = false
var _rewards_granted: bool = false
var _current_step_index: int = 0
var _current_step_count: int = 0
var _last_fail_reason: String = ""

var _stealth_entry_used: bool = false
var _stealth_intact: bool = true
var _alarm_triggered: bool = false
var _loud_hounds_spawned: bool = false
var _acoustic_boxes_neutralized: Array[bool] = [false, false, false]
var _acoustic_neutralized_count: int = 0

var _download_elapsed_sec: float = 0.0
var _download_remaining_sec: float = DOWNLOAD_DURATION_SEC
var _wave1_spawned: bool = false
var _wave2_spawned: bool = false
var _download_kills: int = 0
var _vance_reveal_triggered: bool = false
var _neutralized_target_ids: Dictionary = {}
var _neutralized_terminal_ids: Dictionary = {}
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
			"step_index": STEP_ENTER_WALC,
			"step_id": &"ENTER_WALC",
			"id": &"ENTER_WALC",
			"prompt": "Infiltrate WALC (+105, 0, +55) via the Corinthian portico or HATCH_WALC (+95, 0, +70) stealth stacks.",
			"objective_text": "Infiltrate WALC (+105, 0, +55) via the Corinthian portico or HATCH_WALC (+95, 0, +70) stealth stacks.",
			"target_pos": POS_ENTER_WALC,
			"waypoint": POS_ENTER_WALC,
			"completion_type": &"reach_corona",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": SchemasScript.WITT_CUE_M03_WALC_STEALTH,
			"heat_floor_stars": 0,
		},
		{
			"step_index": STEP_NEUTRALIZE_ACOUSTIC_GRID,
			"step_id": &"NEUTRALIZE_ACOUSTIC_GRID",
			"id": &"NEUTRALIZE_ACOUSTIC_GRID",
			"prompt": "Disable or destroy 3 Ceiling Acoustic Relay Boxes in WALC Grand Rotunda (use Optic Blind for stealth).",
			"objective_text": "Disable or destroy 3 Ceiling Acoustic Relay Boxes in WALC Grand Rotunda (use Optic Blind for stealth).",
			"target_pos": POS_ACOUSTIC_GRID,
			"waypoint": POS_ACOUSTIC_GRID,
			"completion_type": &"hack_or_destroy",
			"required_count": ACOUSTIC_RELAY_TARGET,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": &"",
			"heat_floor_stars": 0,
		},
		{
			"step_index": STEP_DOWNLOAD_WEIGHTS,
			"step_id": &"DOWNLOAD_WEIGHTS",
			"id": &"DOWNLOAD_WEIGHTS",
			"prompt": "Plug Sable's air-gapped drive into the 2F Mezzanine Vault and defend the staircase during the 45s download.",
			"objective_text": "Plug Sable's air-gapped drive into the 2F Mezzanine Vault and defend the staircase during the 45s download.",
			"target_pos": POS_DOWNLOAD_WEIGHTS,
			"waypoint": POS_DOWNLOAD_WEIGHTS,
			"completion_type": &"defend_timer",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": DOWNLOAD_DURATION_SEC,
			"timer_remaining_sec": DOWNLOAD_DURATION_SEC,
			"advisor_cue_id": &"",
			"heat_floor_stars": 2,
		},
		{
			"step_index": STEP_EXFILTRATE_TO_TUNNELS,
			"step_id": &"EXFILTRATE_TO_TUNNELS",
			"id": &"EXFILTRATE_TO_TUNNELS",
			"prompt": "Exfiltrate WALC under 3-star Heat via HATCH_WALC (+95, 0, +70) to Junction 4B and inspect vance_override_rc4.patch.",
			"objective_text": "Exfiltrate WALC under 3-star Heat via HATCH_WALC (+95, 0, +70) to Junction 4B and inspect vance_override_rc4.patch.",
			"target_pos": POS_HATCH_WALC,
			"waypoint": POS_HATCH_WALC,
			"completion_type": &"reach_corona",
			"required_count": 1,
			"current_count": 0,
			"optional_timer_sec": 0.0,
			"timer_remaining_sec": 0.0,
			"advisor_cue_id": SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
			"heat_floor_stars": 3,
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
		"stealth_entry_used": _stealth_entry_used,
		"stealth_intact": _stealth_intact,
		"alarm_triggered": _alarm_triggered,
		"acoustic_neutralized_count": _acoustic_neutralized_count,
		"acoustic_relay_target": ACOUSTIC_RELAY_TARGET,
		"download_elapsed_sec": _download_elapsed_sec,
		"download_remaining_sec": _download_remaining_sec,
		"download_progress": get_download_progress(),
		"wave1_spawned": _wave1_spawned,
		"wave2_spawned": _wave2_spawned,
		"download_kills": _download_kills,
		"vance_reveal_triggered": _vance_reveal_triggered,
		"last_fail_reason": _last_fail_reason,
		"rewards_granted": _rewards_granted,
		"emitted_broadcast_count": _emitted_broadcasts.size(),
		"triggered_advisor_cues": _triggered_advisor_cues.duplicate(),
	}


func get_rewards_summary() -> Dictionary:
	return {
		"mission_id": MISSION_ID,
		"grit_tokens": REWARD_CREDITS,
		"vehicles": [],
		"weapons": [SchemasScript.WEAPON_ZUCROW_CARBINE],
		"quickhacks": [SchemasScript.HACK_IFF_FRENZY],
		"flags": [
			"tier2_quickhacks_unlocked",
			"turret_override_unlocked",
			"vance_reveal_triggered",
			"vance_override_rc4_revealed",
			"hatch_lwsn_unlocked",
			"m03_stealth_bonus",
			"m03_walc_stealth_bonus",
		],
	}


func get_encounters() -> Array:
	var hounds_pos: Array[Vector3] = []
	for p: Vector3 in LOUD_HOUND_POSITIONS:
		hounds_pos.append(p)
	var w1_pos: Array[Vector3] = []
	for p: Vector3 in WAVE1_STALKER_POSITIONS:
		w1_pos.append(p)
	var w2_m_pos: Array[Vector3] = []
	for p: Vector3 in WAVE2_MORTAR_POSITIONS:
		w2_m_pos.append(p)
	var w2_d_pos: Array[Vector3] = []
	for p: Vector3 in WAVE2_DRONE_POSITIONS:
		w2_d_pos.append(p)
	return [
		{
			"encounter_id": &"m03_acoustic_alarm_hounds",
			"step_id": &"NEUTRALIZE_ACOUSTIC_GRID",
			"step_index": STEP_NEUTRALIZE_ACOUSTIC_GRID,
			"enemy_type": SchemasScript.ENEMY_BOILER_HOUND,
			"scene_path": str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_BOILER_HOUND, "")),
			"count": 2,
			"conditional": "loud_alarm",
			"triggered": _alarm_triggered,
			"spawned": _loud_hounds_spawned,
			"spawn_positions": hounds_pos,
		},
		{
			"encounter_id": &"m03_download_wave1_stalkers",
			"step_id": &"DOWNLOAD_WEIGHTS",
			"step_index": STEP_DOWNLOAD_WEIGHTS,
			"enemy_type": SchemasScript.ENEMY_STAR_STALKER,
			"scene_path": str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_STAR_STALKER, "")),
			"count": 6,
			"wave": 1,
			"spawned": _wave1_spawned,
			"spawn_positions": w1_pos,
		},
		{
			"encounter_id": &"m03_download_wave2_mortars",
			"step_id": &"DOWNLOAD_WEIGHTS",
			"step_index": STEP_DOWNLOAD_WEIGHTS,
			"enemy_type": SchemasScript.ENEMY_HOTBOX_MORTAR,
			"scene_path": str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_HOTBOX_MORTAR, "")),
			"count": 2,
			"wave": 2,
			"spawned": _wave2_spawned,
			"spawn_positions": w2_m_pos,
		},
		{
			"encounter_id": &"m03_download_wave2_drones",
			"step_id": &"DOWNLOAD_WEIGHTS",
			"step_index": STEP_DOWNLOAD_WEIGHTS,
			"enemy_type": SchemasScript.ENEMY_VALKYRIE_DRONE,
			"scene_path": str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_VALKYRIE_DRONE, "")),
			"count": 2,
			"wave": 2,
			"spawned": _wave2_spawned,
			"spawn_positions": w2_d_pos,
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
	_current_step_index = STEP_ENTER_WALC
	_current_step_count = 0
	_last_fail_reason = ""
	_stealth_entry_used = false
	_stealth_intact = true
	_alarm_triggered = false
	_loud_hounds_spawned = false
	_acoustic_boxes_neutralized = [false, false, false]
	_acoustic_neutralized_count = 0
	_download_elapsed_sec = 0.0
	_download_remaining_sec = DOWNLOAD_DURATION_SEC
	_wave1_spawned = false
	_wave2_spawned = false
	_download_kills = 0
	_vance_reveal_triggered = false
	_neutralized_target_ids.clear()
	_neutralized_terminal_ids.clear()
	_starting_internally = false
	_completing_internally = false
	_emitted_broadcasts.clear()
	_triggered_advisor_cues.clear()

	var gs: Object = _game_state()
	if gs != null:
		gs.set(&"current_mission_id", MISSION_ID)
		gs.set(&"current_objective_index", STEP_ENTER_WALC)

	_connect_event_bus()

	var step0: Dictionary = _steps[STEP_ENTER_WALC]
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
				bus.emit_signal(&"mission_objective_updated", MISSION_ID, STEP_ENTER_WALC, step0_text, step0_wp)

	_trigger_witt_cue(SchemasScript.WITT_CUE_M03_WALC_STEALTH)
	_emit_broadcast("DR. ELENA VANCE", BROADCAST_VANCE_BRIEFING, 2, 7.0)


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
	if completed_step == STEP_NEUTRALIZE_ACOUSTIC_GRID:
		_acoustic_boxes_neutralized = [true, true, true]
		_acoustic_neutralized_count = ACOUSTIC_RELAY_TARGET
	elif completed_step == STEP_DOWNLOAD_WEIGHTS:
		_download_elapsed_sec = DOWNLOAD_DURATION_SEC
		_download_remaining_sec = 0.0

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
	_stealth_entry_used = false
	_stealth_intact = true
	_alarm_triggered = false
	_loud_hounds_spawned = false
	_acoustic_boxes_neutralized = [false, false, false]
	_acoustic_neutralized_count = 0
	_download_elapsed_sec = 0.0
	_download_remaining_sec = DOWNLOAD_DURATION_SEC
	_wave1_spawned = false
	_wave2_spawned = false
	_download_kills = 0
	_vance_reveal_triggered = false
	_neutralized_target_ids.clear()
	_neutralized_terminal_ids.clear()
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
	_stealth_entry_used = false
	_stealth_intact = true
	_alarm_triggered = false
	_loud_hounds_spawned = false
	_acoustic_boxes_neutralized = [false, false, false]
	_acoustic_neutralized_count = 0
	_download_elapsed_sec = 0.0
	_download_remaining_sec = DOWNLOAD_DURATION_SEC
	_wave1_spawned = false
	_wave2_spawned = false
	_download_kills = 0
	_vance_reveal_triggered = false
	_neutralized_target_ids.clear()
	_neutralized_terminal_ids.clear()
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
	if _current_step_index == STEP_DOWNLOAD_WEIGHTS:
		advance_download(delta)


func update(delta: float) -> void:
	tick(delta)


func on_world_context_ready(ctx: Dictionary) -> void:
	for k: String in ["world", "spawn_parent", "enemies_root", "player"]:
		if ctx.has(k):
			_ctx[k] = ctx[k]
	if _active and not _completed and _current_step_index == STEP_DOWNLOAD_WEIGHTS and not _wave1_spawned:
		var parent_node: Node3D = _get_spawn_parent()
		if parent_node != null:
			var count: int = _spawn_scene_batch(
				str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_STAR_STALKER, "")),
				WAVE1_STALKER_POSITIONS,
				"M03_Wave1Stalker",
				parent_node
			)
			if count > 0:
				_wave1_spawned = true


# ==============================================================================
# M03 Domain Helpers (Acoustic Grid, Stealth/Loud, 45s Download & Vance Reveal)
# ==============================================================================

func report_acoustic_box_neutralized(box_index: int = -1, via_stealth: bool = true) -> bool:
	if not _active or _completed or _current_step_index != STEP_NEUTRALIZE_ACOUSTIC_GRID:
		return false
	if box_index < -1 or box_index >= ACOUSTIC_RELAY_TARGET:
		return false

	var resolved_idx: int = box_index
	if resolved_idx == -1:
		for i: int in range(ACOUSTIC_RELAY_TARGET):
			if not _acoustic_boxes_neutralized[i]:
				resolved_idx = i
				break
		if resolved_idx < 0:
			return false
	elif _acoustic_boxes_neutralized[resolved_idx]:
		return false

	_acoustic_boxes_neutralized[resolved_idx] = true
	_acoustic_neutralized_count = mini(ACOUSTIC_RELAY_TARGET, _acoustic_neutralized_count + 1)
	_current_step_count = _acoustic_neutralized_count

	if not via_stealth:
		trigger_acoustic_alarm()

	if _acoustic_neutralized_count >= ACOUSTIC_RELAY_TARGET:
		return complete_current_step()
	return true


func report_acoustic_relay_neutralized(via_stealth_hack: bool = true, box_index: int = -1) -> bool:
	return report_acoustic_box_neutralized(box_index, via_stealth_hack)


func trigger_acoustic_alarm() -> void:
	if not _active or _completed:
		return
	_stealth_intact = false
	_alarm_triggered = true
	_ensure_heat_floor(2)
	if not _loud_hounds_spawned:
		var parent_node: Node3D = _get_spawn_parent()
		if parent_node != null:
			var count: int = _spawn_scene_batch(
				str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_BOILER_HOUND, "")),
				LOUD_HOUND_POSITIONS,
				"M03_LoudBoilerHound",
				parent_node
			)
			if count > 0:
				_loud_hounds_spawned = true


func is_stealth_intact() -> bool:
	return _stealth_intact


func is_alarm_triggered() -> bool:
	return _alarm_triggered


func advance_download(delta_sec: float) -> bool:
	if not _active or _completed or _current_step_index != STEP_DOWNLOAD_WEIGHTS:
		return false
	if not is_finite(delta_sec) or delta_sec <= 0.0:
		return false

	_download_elapsed_sec = minf(DOWNLOAD_DURATION_SEC, _download_elapsed_sec + delta_sec)
	_download_remaining_sec = maxf(0.0, DOWNLOAD_DURATION_SEC - _download_elapsed_sec)

	if not _wave2_spawned and _download_remaining_sec <= WAVE_2_TRIGGER_REMAINING_SEC:
		var parent_node: Node3D = _get_spawn_parent()
		if parent_node != null:
			var m_count: int = _spawn_scene_batch(
				str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_HOTBOX_MORTAR, "")),
				WAVE2_MORTAR_POSITIONS,
				"M03_Wave2Mortar",
				parent_node
			)
			var d_count: int = _spawn_scene_batch(
				str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_VALKYRIE_DRONE, "")),
				WAVE2_DRONE_POSITIONS,
				"M03_Wave2Drone",
				parent_node
			)
			if (m_count + d_count) > 0:
				_wave2_spawned = true

	if _download_remaining_sec <= 0.0:
		return complete_current_step()
	return true


func get_download_progress() -> float:
	if DOWNLOAD_DURATION_SEC <= 0.0:
		return 1.0
	return clampf(_download_elapsed_sec / DOWNLOAD_DURATION_SEC, 0.0, 1.0)


func is_vance_reveal_triggered() -> bool:
	return _vance_reveal_triggered


# ==============================================================================
# Internal Step Transitions, Vance Reveal & Completion
# ==============================================================================

func _enter_step(step_index: int) -> void:
	_current_step_index = step_index
	_current_step_count = 0

	var gs: Object = _game_state()
	if gs != null:
		gs.set(&"current_mission_id", MISSION_ID)
		gs.set(&"current_objective_index", step_index)

	match step_index:
		STEP_NEUTRALIZE_ACOUSTIC_GRID:
			_acoustic_boxes_neutralized = [false, false, false]
			_acoustic_neutralized_count = 0
			_neutralized_target_ids.clear()
			_neutralized_terminal_ids.clear()
			_emit_broadcast("AURELIUS", BROADCAST_VO_PA_AUR_08, 1, 6.5)
		STEP_DOWNLOAD_WEIGHTS:
			_download_elapsed_sec = 0.0
			_download_remaining_sec = DOWNLOAD_DURATION_SEC
			_ensure_heat_floor(2)
			if not _wave1_spawned:
				var parent_node: Node3D = _get_spawn_parent()
				if parent_node != null:
					var count: int = _spawn_scene_batch(
						str(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_STAR_STALKER, "")),
						WAVE1_STALKER_POSITIONS,
						"M03_Wave1Stalker",
						parent_node
					)
					if count > 0:
						_wave1_spawned = true
		STEP_EXFILTRATE_TO_TUNNELS:
			_download_elapsed_sec = DOWNLOAD_DURATION_SEC
			_download_remaining_sec = 0.0
			_ensure_heat_floor(3)
			_trigger_vance_reveal()

	var step_dict: Dictionary = _steps[step_index]
	var text: String = str(step_dict["objective_text"])
	var wp: Vector3 = step_dict["waypoint"] as Vector3
	if _should_emit_bus_signals():
		var bus: Object = _event_bus()
		if bus != null and bus.has_signal(&"mission_objective_updated"):
			bus.emit_signal(&"mission_objective_updated", MISSION_ID, step_index, text, wp)


func _trigger_vance_reveal() -> void:
	if _vance_reveal_triggered:
		return
	_vance_reveal_triggered = true

	var gs: Object = _game_state()
	if gs != null and gs.has_method(&"set_mission_flag"):
		gs.call(&"set_mission_flag", "vance_reveal_triggered", true)
		gs.call(&"set_mission_flag", "vance_override_rc4_revealed", true)

	_emit_broadcast("AURELIUS", BROADCAST_VO_PA_AUR_17, 2, 7.0)
	_emit_broadcast("SABLE", BROADCAST_SABLE_COMMIT_REVEAL, 2, 7.5)
	_emit_broadcast("DR. ELENA VANCE", BROADCAST_VANCE_CONFESSION, 2, 7.5)
	_trigger_witt_cue(SchemasScript.WITT_CUE_M03_VANCE_REVEAL)
	_emit_cutscene_cue(&"m03_vance_reveal", {"mission_id": MISSION_ID})


func _complete_mission_internal() -> void:
	_trigger_vance_reveal()
	_disconnect_event_bus()
	_cleanup_spawned_nodes()

	_active = false
	_completed = true
	_failed = false
	_current_step_index = _steps.size() - 1
	_current_step_count = int(_steps[_current_step_index]["required_count"])
	_acoustic_boxes_neutralized = [true, true, true]
	_acoustic_neutralized_count = ACOUSTIC_RELAY_TARGET
	_download_elapsed_sec = DOWNLOAD_DURATION_SEC
	_download_remaining_sec = 0.0
	_neutralized_target_ids.clear()
	_neutralized_terminal_ids.clear()

	var gs: Object = _game_state()
	var already_completed: bool = false
	if gs != null:
		if gs.has_method(&"is_mission_completed") and bool(gs.call(&"is_mission_completed", MISSION_ID)):
			already_completed = true
		if gs.has_method(&"get_mission_flag") and bool(gs.call(&"get_mission_flag", REWARD_FLAG_KEY, false)):
			already_completed = true

		# Idempotent unlocks & flags always applied on completion (critical for t3_14).
		if gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", SchemasScript.WEAPON_ZUCROW_CARBINE)
		if gs.has_method(&"unlock_quickhack"):
			gs.call(&"unlock_quickhack", SchemasScript.HACK_IFF_FRENZY)
		if gs.has_method(&"set_mission_flag"):
			gs.call(&"set_mission_flag", "tier2_quickhacks_unlocked", true)
			gs.call(&"set_mission_flag", "turret_override_unlocked", true)
			gs.call(&"set_mission_flag", "vance_reveal_triggered", true)
			gs.call(&"set_mission_flag", "vance_override_rc4_revealed", true)
			gs.call(&"set_mission_flag", "hatch_lwsn_unlocked", true)
			gs.call(&"set_mission_flag", "m03_stealth_bonus", _stealth_intact)
			gs.call(&"set_mission_flag", "m03_walc_stealth_bonus", _stealth_intact)
			gs.call(&"set_mission_flag", "m03_stealth_entry", _stealth_entry_used)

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
		STEP_ENTER_WALC:
			if lower in ["hatch_walc", "stealth_entry", "basement_stacks"]:
				_stealth_entry_used = true
				return complete_current_step()
			if lower in ["walc_portico", "portico", "front_portico", "walc_entered"]:
				return complete_current_step()
		STEP_NEUTRALIZE_ACOUSTIC_GRID:
			if lower in ["acoustic_box", "acoustic_box_stealth", "acoustic_relay", "acoustic_relay_stealth", "hack_optic_blind"]:
				return report_acoustic_box_neutralized(-1, true)
			if lower in ["acoustic_box_loud", "acoustic_relay_loud", "hack_short_circuit"]:
				return report_acoustic_box_neutralized(-1, false)
			if lower == "acoustic_alarm":
				trigger_acoustic_alarm()
				return true
		STEP_DOWNLOAD_WEIGHTS:
			if lower in ["download_complete", "weights_downloaded"]:
				return complete_current_step()
		STEP_EXFILTRATE_TO_TUNNELS:
			if lower in ["hatch_walc", "junction_4b", "steam_hatch", "tunnels_reached", "exfil_complete"]:
				return complete_current_step()

	return false


func _parse_strict_box_index(val: Variant) -> int:
	if val is int:
		var iv: int = val as int
		if iv >= -1 and iv < ACOUSTIC_RELAY_TARGET:
			return iv
		return -999
	if val is float:
		var fv: float = val as float
		if is_finite(fv) and floor(fv) == fv and fv >= -1.0 and fv < float(ACOUSTIC_RELAY_TARGET):
			return int(fv)
	return -999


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

	if d.has("download_tick") or d.has("delta"):
		var delta_var: Variant = d.get("download_tick", d.get("delta", 0.0))
		if delta_var is float or delta_var is int:
			return advance_download(float(delta_var))
		return false

	if ev_raw == "download_tick":
		var dt_var: Variant = d.get("seconds", d.get("dt", 0.0))
		if dt_var is float or dt_var is int:
			return advance_download(float(dt_var))
		return false

	if ev_raw == "acoustic_box_neutralized" or ev_raw == "acoustic_relay_neutralized" or ev_raw == "hack_executed":
		if d.has("terminal_type"):
			var ttype_var: Variant = d["terminal_type"]
			if not (ttype_var is StringName or ttype_var is String):
				return false
			if String(ttype_var).strip_edges().to_lower() != "acoustic_box":
				return false

		var tid_sn: StringName = &""
		if d.has("terminal_id"):
			var tid_var: Variant = d["terminal_id"]
			if not (tid_var is StringName or tid_var is String):
				return false
			var tid_clean: String = String(tid_var).strip_edges()
			if tid_clean.is_empty():
				return false
			tid_sn = StringName(tid_clean)
			if _neutralized_terminal_ids.has(tid_sn):
				return false

		var box_idx: int = -1
		if d.has("box_index"):
			box_idx = _parse_strict_box_index(d["box_index"])
			if box_idx == -999:
				return false

		var action_name: StringName = &""
		if d.has("hack_action") or d.has("hack_id"):
			var act_var: Variant = d["hack_action"] if d.has("hack_action") else d["hack_id"]
			if not (act_var is StringName or act_var is String):
				return false
			var act_clean: String = String(act_var).strip_edges()
			if act_clean.is_empty():
				return false
			action_name = StringName(act_clean)

		if ev_raw == "hack_executed" and action_name != &"":
			if action_name != SchemasScript.HACK_OPTIC_BLIND and action_name != SchemasScript.HACK_SHORT_CIRCUIT:
				return false

		var stealth_flag: bool = true
		if d.has("stealth"):
			if not (d["stealth"] is bool):
				return false
			stealth_flag = d["stealth"] as bool
		if action_name != &"" and action_name != SchemasScript.HACK_OPTIC_BLIND:
			stealth_flag = false

		var ok: bool = report_acoustic_box_neutralized(box_idx, stealth_flag)
		if ok and tid_sn != &"":
			_neutralized_terminal_ids[tid_sn] = true
		return ok

	if ev_raw == "acoustic_alarm":
		if _current_step_index == STEP_NEUTRALIZE_ACOUSTIC_GRID:
			trigger_acoustic_alarm()
			return true
		return false

	if ev_raw == "tunnel_traversed":
		var hatch_str: String = String(d.get("hatch_id", &"")).strip_edges().to_lower()
		var entering_tunnels: bool = bool(d.get("entering_tunnels", true))
		var dest_var: Variant = d.get("destination", Vector3.ZERO)
		var dest_underground: bool = (dest_var is Vector3 and (dest_var as Vector3).y <= -6.0)
		if _current_step_index == STEP_ENTER_WALC and hatch_str == "hatch_walc":
			_stealth_entry_used = true
			return complete_current_step()
		if _current_step_index == STEP_EXFILTRATE_TO_TUNNELS and (entering_tunnels or dest_underground or hatch_str.begins_with("hatch_")):
			return complete_current_step()
		return false

	if ev_raw == "position_reached":
		if d.has("stealth"):
			if not (d["stealth"] is bool):
				return false
		if _current_step_index == STEP_ENTER_WALC:
			if d.has("stealth") and (d["stealth"] as bool):
				_stealth_entry_used = true
			return complete_current_step()
		if _current_step_index == STEP_EXFILTRATE_TO_TUNNELS:
			return complete_current_step()
		return false

	return false


func _handle_position_trigger(pos: Vector3) -> bool:
	if not pos.is_finite():
		return false
	if _current_step_index == STEP_ENTER_WALC:
		if pos.distance_to(POS_HATCH_WALC) <= ARRIVAL_RADIUS_M:
			_stealth_entry_used = true
			return complete_current_step()
		if pos.distance_to(POS_ENTER_WALC) <= WALC_ARRIVAL_RADIUS_M:
			return complete_current_step()
		return false
	if _current_step_index == STEP_EXFILTRATE_TO_TUNNELS:
		if pos.distance_to(POS_HATCH_WALC) <= ARRIVAL_RADIUS_M:
			return complete_current_step()
		if pos.distance_to(SchemasScript.POS_JUNCTION_4B) <= SAFEHOUSE_ARRIVAL_RADIUS_M:
			return complete_current_step()
		for hatch_key: Variant in SchemasScript.STEAM_HATCH_POSITIONS.keys():
			var hatch_pos: Vector3 = SchemasScript.STEAM_HATCH_POSITIONS[hatch_key] as Vector3
			if pos.distance_to(hatch_pos) <= ARRIVAL_RADIUS_M:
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
			_neutralized_target_ids.clear()
			_neutralized_terminal_ids.clear()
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
		_neutralized_target_ids.clear()
		_neutralized_terminal_ids.clear()
		_disconnect_event_bus()
		_cleanup_spawned_nodes()


func _on_external_mission_started(started_id: StringName, _title: String, _objective_text: String) -> void:
	if _starting_internally or not _active:
		return
	if started_id != MISSION_ID:
		_active = false
		_neutralized_target_ids.clear()
		_neutralized_terminal_ids.clear()
		_disconnect_event_bus()
		_cleanup_spawned_nodes()


func _is_valid_acoustic_target(target_node: Node3D) -> bool:
	if target_node == null:
		return true
	if not is_instance_valid(target_node):
		return false
	if (
		target_node.is_in_group(&"enemies")
		or target_node.is_in_group(&"vehicles")
		or target_node.is_in_group(&"boilerkey_doors")
		or target_node.is_in_group(&"callboxes")
		or target_node.is_in_group(&"blue_light_callboxes")
	):
		return false
	var lower_name: String = target_node.name.to_lower()
	for excluded: String in [
		"enemy", "stalker", "enforcer", "drone", "hound", "mortar", "pete",
		"vehicle", "scooter", "gator", "interceptor", "boilermaker",
		"callbox", "bluelight", "blue_light", "boilerkey",
	]:
		if lower_name.contains(excluded):
			return false
	var ttype: Variant = target_node.get(&"terminal_type")
	if ttype is StringName or ttype is String:
		var ttype_sn: StringName = StringName(String(ttype).strip_edges().to_lower())
		if ttype_sn == &"acoustic_box":
			return true
		if ttype_sn != &"":
			return false
	if target_node.is_in_group(&"acoustic_boxes") or target_node.is_in_group(&"terminals"):
		return true
	if lower_name.contains("acoustic") or lower_name.contains("relay"):
		return true
	return false


func _on_hack_executed(target_node: Node3D, hack_action: StringName) -> void:
	if not _is_owned_active_mission():
		return
	if _current_step_index != STEP_NEUTRALIZE_ACOUSTIC_GRID:
		return
	if hack_action != SchemasScript.HACK_OPTIC_BLIND and hack_action != SchemasScript.HACK_SHORT_CIRCUIT:
		return
	if not _is_valid_acoustic_target(target_node):
		return
	var target_id: int = 0
	var tid_sn: StringName = &""
	if target_node != null and is_instance_valid(target_node):
		target_id = target_node.get_instance_id()
		if _neutralized_target_ids.has(target_id):
			return
		var tid_var: Variant = target_node.get(&"terminal_id")
		if tid_var is StringName or tid_var is String:
			var tid_clean: String = String(tid_var).strip_edges()
			if not tid_clean.is_empty():
				tid_sn = StringName(tid_clean)
				if _neutralized_terminal_ids.has(tid_sn):
					return
	var via_stealth: bool = (hack_action == SchemasScript.HACK_OPTIC_BLIND)
	var ok: bool = report_acoustic_box_neutralized(-1, via_stealth)
	if ok:
		if target_id != 0:
			_neutralized_target_ids[target_id] = true
		if tid_sn != &"":
			_neutralized_terminal_ids[tid_sn] = true


func _on_enemy_eliminated(_enemy_type: StringName, _world_pos: Vector3, _bounty_credits: int) -> void:
	if not _is_owned_active_mission():
		return
	if _current_step_index == STEP_DOWNLOAD_WEIGHTS:
		_download_kills += 1


func _on_player_health_changed(current: float, _maximum: float, _armor: float) -> void:
	if not _is_owned_active_mission():
		return
	if is_finite(current) and current <= 0.0:
		fail_mission("player_died")


# ==============================================================================
# Dynamic Spawning, Broadcasts, Advisor, Heat & Service Helpers
# ==============================================================================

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


func _make_step_snapshot(index: int) -> Dictionary:
	var copy: Dictionary = _steps[index].duplicate(true)
	if _completed or index < _current_step_index:
		copy["current_count"] = int(copy["required_count"])
		copy["timer_remaining_sec"] = 0.0
	elif index == _current_step_index and _active:
		copy["current_count"] = _current_step_count
		if index == STEP_DOWNLOAD_WEIGHTS:
			copy["timer_remaining_sec"] = _download_remaining_sec
		else:
			copy["timer_remaining_sec"] = float(copy["optional_timer_sec"])
	else:
		copy["current_count"] = 0
		copy["timer_remaining_sec"] = float(copy["optional_timer_sec"])
	return copy


func _ensure_heat_floor(min_stars: int) -> void:
	var target_score: float = 0.0
	if min_stars >= 3:
		target_score = HEAT_FLOOR_3_STARS
	elif min_stars == 2:
		target_score = HEAT_FLOOR_2_STARS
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
			director.call(&"add_heat", target_score - current_score, &"m03_walc_alert")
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
