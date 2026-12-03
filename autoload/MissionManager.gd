extends Node
## M4C-1 Campaign State Machine, Dual Endings, Free-Roam Side Ops & PA/Radio Controller (Autoload #7).
## Preserves ALL 15 Wave 1 frozen properties/methods while implementing full M4 SCOPE.md §4 contracts.
## Loads MissionCatalog.gd, M01..M06 controllers, and FreeRoamActivities.gd dynamically via ResourceLoader.
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] MissionManager).

const SchemasScript = preload("res://core/Schemas.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")
const GameStateScript = preload("res://autoload/GameState.gd")

const MISSION_CATALOG_PATH: String = "res://missions/MissionCatalog.gd"
const FREEROAM_ACTIVITIES_PATH: String = "res://missions/FreeRoamActivities.gd"
const DEFAULT_RADIO_STATION: String = "99.9 FM — Radio Free Chauncey"
const DEFAULT_AURELIUS_SPEAKER: String = "AURELIUS // PAL-9000"
const PROXIMITY_POLL_INTERVAL_SEC: float = 0.20

## Local narrative cutscene cue signal consumed directly by Stage 2 CutsceneDirector
## (keeps autoload/EventBus.gd frozen at 31 signals).
signal cutscene_cue_requested(cutscene_id: StringName, context: Dictionary)

## Preserved Wave 1 public property (directly read/written by external callers).
var active_side_activity_id: StringName = &""
## Opt-in flag for live player proximity polling in headless tests; automatically active in graphical sessions.
var enable_live_proximity_polling: bool = false

var _catalog_script: Script = null
var _catalog_instance: RefCounted = null
var _mission_controllers: Dictionary = {}
var _active_controller: Object = null
var _active_controller_mission_id: StringName = &""
var _freeroam_controller: Object = null

var _registered_coronas: Array[Node3D] = []
var _main_world: Node3D = null
var _enemies_root: Node3D = null
var _player: Node3D = null
var _event_bus_connected: bool = false
var _radio_line_cursor: int = 0
var _active_side_variant_index: int = 0
var _current_step_progress: int = 0
var _standalone_m02_stalker_kills: int = 0
var _standalone_m02_drone_kills: int = 0
var _last_fail_reason: String = ""
var _proximity_poll_accum: float = 0.0

## Fallback state when queried detached from SceneTree (gs == null).
var _fallback_mission_id: StringName = &""
var _fallback_step_index: int = 0
var _fallback_completed: Array[StringName] = []
var _fallback_ending_choice: StringName = &""
var _fallback_radio_enabled: bool = false
var _fallback_radio_station: String = ""

## Re-entrant delegation spy & transition guard to guarantee zero recursion / double-emission / double-reward.
var _in_mission_transition: int = 0
var _spy_depth: int = 0
var _spy_started_count: int = 0
var _spy_objective_count: int = 0
var _spy_completed_count: int = 0
var _spy_ending_count: int = 0
var _spy_pa_count: int = 0
var _spy_radio_count: int = 0
var _spy_cues_emitted: Array[StringName] = []


# ==============================================================================
# Lifecycle & Autoload Lookups
# ==============================================================================

func _ready() -> void:
	_ensure_catalog()
	_connect_event_bus()


func _process(delta: float) -> void:
	if _in_mission_transition > 0 or _spy_depth > 0:
		return
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null or tree.paused:
		return
	if _main_world == null or not is_instance_valid(_main_world) or not _main_world.is_inside_tree():
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	if _reconcile_detached_failed_controller():
		return
	if (
		_active_controller != null
		and is_instance_valid(_active_controller)
		and not (_active_controller is Node)
		and _active_controller.has_method(&"tick")
		and _active_controller.has_method(&"is_active")
		and bool(_active_controller.call(&"is_active"))
	):
		_active_controller.call(&"tick", delta)
		if _reconcile_detached_failed_controller():
			return

	# Live player proximity polling (throttled every 0.20s, skipped in headless unless opted in)
	if (
		(enable_live_proximity_polling or DisplayServer.get_name() != "headless")
		and _active_controller != null
		and is_instance_valid(_active_controller)
		and _player != null
		and is_instance_valid(_player)
		and _player.is_inside_tree()
	):
		_proximity_poll_accum += delta
		if _proximity_poll_accum >= PROXIMITY_POLL_INTERVAL_SEC:
			_proximity_poll_accum = 0.0
			_poll_live_player_proximity()


func _poll_live_player_proximity() -> void:
	if _in_mission_transition > 0 or _spy_depth > 0:
		return
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree():
		return
	var pos: Vector3 = _player.global_position
	if not pos.is_finite():
		return
	var mission_id: StringName = get_current_mission_id()
	if mission_id == &"" or not _has_active_controller_for(mission_id):
		return
	var cur_step: Dictionary = get_current_step()
	var step_id: StringName = SchemasScript.safe_string_name(cur_step.get("step_id", &""), &"", true)
	if not _is_live_proximity_arrival_step(mission_id, step_id, pos):
		return
	advance_objective(pos)


func _is_live_proximity_arrival_step(
	mission_id: StringName,
	step_id: StringName,
	player_pos: Vector3
) -> bool:
	match mission_id:
		SchemasScript.MISSION_M01:
			return step_id == &"REACH_MOTOR_POOL"
		SchemasScript.MISSION_M02:
			if step_id == &"CLIMB_PMU_SPIRE":
				# Only auto-complete CLIMB_PMU_SPIRE via proximity when player actually reaches the elevated rooftop
				# (ground-level PMU North Plaza is M02's own start corona; talking to Sable or hacking repeater completes it too).
				return player_pos.y >= 16.0
			return (
				step_id == &"ZIPLINE_TO_STATE"
				or step_id == &"INFILTRATE_CHECKPOINT"
				or step_id == &"SMASH_AND_EVADE"
			)
		SchemasScript.MISSION_M03:
			return step_id == &"ENTER_WALC" or step_id == &"EXFILTRATE_TO_TUNNELS"
		SchemasScript.MISSION_M04:
			return step_id == &"ENTER_CRYO_FOG"
		SchemasScript.MISSION_M05:
			return step_id == &"RAM_THE_BARRICADES"
		SchemasScript.MISSION_M06:
			return step_id == &"DESCEND_INTO_NEXUS"
		_:
			return false


func emit_cutscene_cue(cutscene_id: StringName, context: Dictionary = {}) -> void:
	if cutscene_id == &"":
		return
	if _spy_depth > 0 and not _spy_cues_emitted.has(cutscene_id):
		_spy_cues_emitted.append(cutscene_id)
	cutscene_cue_requested.emit(cutscene_id, context.duplicate(false))


func _exit_tree() -> void:
	_disconnect_delegation_spy()
	_disconnect_event_bus()
	_cleanup_controllers()
	_registered_coronas.clear()
	_main_world = null
	_enemies_root = null
	_player = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_disconnect_delegation_spy()
		_disconnect_event_bus()
		_cleanup_controllers()
		_registered_coronas.clear()
		_main_world = null
		_enemies_root = null
		_player = null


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


func _campus_director() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/CampusDirector")


func _witt_advisor() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/ProfessorWittAdvisor")


func _connect_event_bus() -> void:
	if _event_bus_connected:
		return
	var bus: EventBusScript = _event_bus()
	if bus == null:
		return
	if not bus.vehicle_entered.is_connected(_on_vehicle_entered):
		bus.vehicle_entered.connect(_on_vehicle_entered)
	if not bus.enemy_eliminated.is_connected(_on_enemy_eliminated):
		bus.enemy_eliminated.connect(_on_enemy_eliminated)
	if not bus.boss_health_changed.is_connected(_on_boss_health_changed):
		bus.boss_health_changed.connect(_on_boss_health_changed)
	if not bus.hack_executed.is_connected(_on_hack_executed):
		bus.hack_executed.connect(_on_hack_executed)
	if not bus.mission_completed.is_connected(_on_external_mission_completed):
		bus.mission_completed.connect(_on_external_mission_completed)
	if not bus.player_health_changed.is_connected(_on_player_health_changed):
		bus.player_health_changed.connect(_on_player_health_changed)
	_event_bus_connected = true


func _disconnect_event_bus() -> void:
	if not _event_bus_connected:
		return
	var bus: EventBusScript = _event_bus()
	if bus != null:
		if bus.vehicle_entered.is_connected(_on_vehicle_entered):
			bus.vehicle_entered.disconnect(_on_vehicle_entered)
		if bus.enemy_eliminated.is_connected(_on_enemy_eliminated):
			bus.enemy_eliminated.disconnect(_on_enemy_eliminated)
		if bus.boss_health_changed.is_connected(_on_boss_health_changed):
			bus.boss_health_changed.disconnect(_on_boss_health_changed)
		if bus.hack_executed.is_connected(_on_hack_executed):
			bus.hack_executed.disconnect(_on_hack_executed)
		if bus.mission_completed.is_connected(_on_external_mission_completed):
			bus.mission_completed.disconnect(_on_external_mission_completed)
		if bus.player_health_changed.is_connected(_on_player_health_changed):
			bus.player_health_changed.disconnect(_on_player_health_changed)
	_event_bus_connected = false


func _ensure_player_health_listener_last() -> void:
	if not _event_bus_connected:
		return
	var bus: EventBusScript = _event_bus()
	if bus == null:
		return
	if bus.player_health_changed.is_connected(_on_player_health_changed):
		bus.player_health_changed.disconnect(_on_player_health_changed)
	bus.player_health_changed.connect(_on_player_health_changed)


func _cleanup_controllers() -> void:
	for key_var: Variant in _mission_controllers.keys():
		var ctrl_var: Variant = _mission_controllers.get(key_var, null)
		if is_instance_valid(ctrl_var) and ctrl_var is Object:
			var ctrl_obj: Object = ctrl_var as Object
			_invoke_controller_method(ctrl_obj, &"cleanup", [])
			_invoke_controller_method(ctrl_obj, &"reset_mission", [])
			if ctrl_obj is Node:
				var ctrl_node: Node = ctrl_obj as Node
				if not ctrl_node.is_inside_tree():
					var ctrl_parent: Node = ctrl_node.get_parent()
					if ctrl_parent != null and is_instance_valid(ctrl_parent):
						ctrl_parent.remove_child(ctrl_node)
					ctrl_node.free()
	_mission_controllers.clear()
	_active_controller = null
	_active_controller_mission_id = &""
	if _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		_invoke_controller_method(_freeroam_controller, &"reset", [])
		_invoke_controller_method(_freeroam_controller, &"abandon_activity", [])
		if _freeroam_controller is Node:
			var fr_node: Node = _freeroam_controller as Node
			if not fr_node.is_inside_tree():
				var fr_parent: Node = fr_node.get_parent()
				if fr_parent != null and is_instance_valid(fr_parent):
					fr_parent.remove_child(fr_node)
				fr_node.free()
	_freeroam_controller = null


# ==============================================================================
# Dynamic ResourceLoader Helpers (NEVER parse-time preload sibling scripts!)
# ==============================================================================

func _load_script_safe(path: String) -> Script:
	if path.is_empty():
		return null
	if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		return null
	var loaded: Resource = ResourceLoader.load(path)
	var scr: Script = loaded as Script
	if scr == null or not scr.can_instantiate():
		return null
	return scr


func _ensure_catalog() -> void:
	if _catalog_script != null and _catalog_instance != null:
		return
	var loaded_script: Script = _load_script_safe(MISSION_CATALOG_PATH)
	if loaded_script == null or not loaded_script.can_instantiate():
		return
	_catalog_script = loaded_script
	var inst: Variant = loaded_script.call(&"new")
	if inst is RefCounted:
		_catalog_instance = inst as RefCounted


func _get_or_create_mission_controller(mission_id: StringName) -> Object:
	if _mission_controllers.has(mission_id):
		var cached_var: Variant = _mission_controllers.get(mission_id, null)
		if is_instance_valid(cached_var) and cached_var is Object:
			return cached_var as Object
		_mission_controllers.erase(mission_id)

	var ctrl_path: String = _get_mission_controller_path(mission_id)
	var ctrl_script: Script = _load_script_safe(ctrl_path)
	if ctrl_script == null or not ctrl_script.can_instantiate():
		return null
	var inst_var: Variant = ctrl_script.call(&"new")
	if not (inst_var is Object):
		return null
	var ctrl_obj: Object = inst_var as Object
	if ctrl_obj is Node:
		var ctrl_node: Node = ctrl_obj as Node
		ctrl_node.name = "MissionCtrl_%s" % String(mission_id)
		if is_inside_tree() and ctrl_node.get_parent() == null:
			add_child(ctrl_node)
	_mission_controllers[mission_id] = ctrl_obj
	return ctrl_obj


func _get_or_create_freeroam_controller() -> Object:
	if _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		return _freeroam_controller
	var fr_script: Script = _load_script_safe(FREEROAM_ACTIVITIES_PATH)
	if fr_script == null or not fr_script.can_instantiate():
		return null
	var inst_var: Variant = fr_script.call(&"new")
	if not (inst_var is Object):
		return null
	var fr_obj: Object = inst_var as Object
	if fr_obj is Node:
		var fr_node: Node = fr_obj as Node
		fr_node.name = "FreeRoamActivitiesCtrl"
		if is_inside_tree() and fr_node.get_parent() == null:
			add_child(fr_node)
	if (
		_main_world != null
		and is_instance_valid(_main_world)
		and _main_world.is_inside_tree()
		and _has_property(fr_obj, &"world_root_override")
	):
		fr_obj.set(&"world_root_override", _main_world)
	_freeroam_controller = fr_obj
	return fr_obj


func _get_method_arg_bounds(obj: Object, method_name: StringName) -> Vector2i:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method_name):
		return Vector2i(-1, -1)
	var target_name: String = String(method_name)
	var methods: Array[Dictionary] = obj.get_method_list()
	for info: Dictionary in methods:
		if String(info.get("name", "")) == target_name:
			var args_var: Variant = info.get("args", [])
			var defaults_var: Variant = info.get("default_args", [])
			var max_args: int = args_var.size() if args_var is Array else 0
			var def_count: int = defaults_var.size() if defaults_var is Array else 0
			var min_args: int = maxi(0, max_args - def_count)
			return Vector2i(min_args, max_args)
	return Vector2i(-1, -1)


func _invoke_controller_method(obj: Object, method_name: StringName, args: Array = []) -> Dictionary:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method_name):
		return {"called": false, "result": null}
	var bounds: Vector2i = _get_method_arg_bounds(obj, method_name)
	if bounds.x < 0:
		return {"called": false, "result": null}
	var min_args: int = bounds.x
	var max_args: int = bounds.y
	if args.size() < min_args:
		return {"called": false, "result": null}
	var call_args: Array = args
	if args.size() > max_args:
		call_args = args.slice(0, max_args)
	var res: Variant = obj.callv(method_name, call_args)
	return {"called": true, "result": res}


# ==============================================================================
# Re-entrant Delegation Spy (Anti-Double-Emission & Anti-Double-Reward Guard)
# ==============================================================================

func _begin_delegation_spy() -> Dictionary:
	_in_mission_transition += 1
	var gs: GameStateScript = _game_state()
	var completed_before: Array[StringName] = []
	if gs != null:
		completed_before.assign(gs.completed_missions)
	else:
		completed_before.assign(_fallback_completed)
	var snap: Dictionary = {
		"grit_tokens": gs.grit_tokens if gs != null else 0,
		"max_cyber_ram": gs.max_cyber_ram if gs != null else 0.0,
		"completed_size": completed_before.size(),
		"completed_missions_before": completed_before,
		"ending_choice": gs.ending_choice if gs != null else _fallback_ending_choice,
		"current_mission_id": gs.current_mission_id if gs != null else _fallback_mission_id,
		"current_objective_index": gs.current_objective_index if gs != null else _fallback_step_index,
		"started_before": _spy_started_count,
		"objective_before": _spy_objective_count,
		"completed_before": _spy_completed_count,
		"ending_before": _spy_ending_count,
		"pa_before": _spy_pa_count,
		"radio_before": _spy_radio_count,
		"cues_before": _spy_cues_emitted.size(),
	}
	if _spy_depth == 0:
		_spy_cues_emitted.clear()
		snap["cues_before"] = 0
		var bus: EventBusScript = _event_bus()
		if bus != null:
			if not bus.mission_started.is_connected(_on_spy_mission_started):
				bus.mission_started.connect(_on_spy_mission_started)
			if not bus.mission_objective_updated.is_connected(_on_spy_objective_updated):
				bus.mission_objective_updated.connect(_on_spy_objective_updated)
			if not bus.mission_completed.is_connected(_on_spy_mission_completed):
				bus.mission_completed.connect(_on_spy_mission_completed)
			if not bus.ending_triggered.is_connected(_on_spy_ending_triggered):
				bus.ending_triggered.connect(_on_spy_ending_triggered)
			if not bus.aurelius_broadcast.is_connected(_on_spy_pa_broadcast):
				bus.aurelius_broadcast.connect(_on_spy_pa_broadcast)
			if not bus.radio_station_changed.is_connected(_on_spy_radio_changed):
				bus.radio_station_changed.connect(_on_spy_radio_changed)
	_spy_depth += 1
	return snap


func _end_delegation_spy(snap: Dictionary) -> Dictionary:
	var gs: GameStateScript = _game_state()
	var ending_emits: int = _spy_ending_count - int(snap.get("ending_before", 0))
	var radio_emits: int = _spy_radio_count - int(snap.get("radio_before", 0))
	var cues_before: int = int(snap.get("cues_before", 0))
	var cues_emitted: Array[StringName] = []
	for i_cue: int in range(cues_before, _spy_cues_emitted.size()):
		cues_emitted.append(_spy_cues_emitted[i_cue])
	var delta: Dictionary = {
		"emitted_started": _spy_started_count > int(snap.get("started_before", 0)),
		"emitted_objective": _spy_objective_count > int(snap.get("objective_before", 0)),
		"emitted_completed": _spy_completed_count > int(snap.get("completed_before", 0)),
		"emitted_ending": ending_emits > 0,
		"ending_emits": ending_emits,
		"emitted_pa": _spy_pa_count > int(snap.get("pa_before", 0)),
		"emitted_radio": radio_emits > 0,
		"radio_emits": radio_emits,
		"cues_emitted": cues_emitted,
		"completed_missions_before": snap.get("completed_missions_before", []),
		"grit_added": (gs.grit_tokens if gs != null else 0) - int(snap.get("grit_tokens", 0)),
		"max_ram_added": (gs.max_cyber_ram if gs != null else 0.0) - float(snap.get("max_cyber_ram", 0.0)),
		"ending_changed": (gs.ending_choice if gs != null else _fallback_ending_choice) != snap.get("ending_choice", &""),
	}
	_spy_depth = maxi(0, _spy_depth - 1)
	if _spy_depth == 0:
		_spy_cues_emitted.clear()
		_disconnect_delegation_spy()
	_in_mission_transition = maxi(0, _in_mission_transition - 1)
	return delta


func _disconnect_delegation_spy() -> void:
	var bus: EventBusScript = _event_bus()
	if bus != null:
		if bus.mission_started.is_connected(_on_spy_mission_started):
			bus.mission_started.disconnect(_on_spy_mission_started)
		if bus.mission_objective_updated.is_connected(_on_spy_objective_updated):
			bus.mission_objective_updated.disconnect(_on_spy_objective_updated)
		if bus.mission_completed.is_connected(_on_spy_mission_completed):
			bus.mission_completed.disconnect(_on_spy_mission_completed)
		if bus.ending_triggered.is_connected(_on_spy_ending_triggered):
			bus.ending_triggered.disconnect(_on_spy_ending_triggered)
		if bus.aurelius_broadcast.is_connected(_on_spy_pa_broadcast):
			bus.aurelius_broadcast.disconnect(_on_spy_pa_broadcast)
		if bus.radio_station_changed.is_connected(_on_spy_radio_changed):
			bus.radio_station_changed.disconnect(_on_spy_radio_changed)
	_spy_depth = 0


func _on_spy_mission_started(_id: StringName, _title: String, _obj: String) -> void:
	_spy_started_count += 1


func _on_spy_objective_updated(_id: StringName, _idx: int, _text: String, _wp: Vector3) -> void:
	_spy_objective_count += 1


func _on_spy_mission_completed(_id: StringName, _reward: int) -> void:
	_spy_completed_count += 1


func _on_spy_ending_triggered(_ending_id: StringName) -> void:
	_spy_ending_count += 1


func _on_spy_pa_broadcast(_speaker: String, _line_text: String, _priority: int, _dur: float) -> void:
	_spy_pa_count += 1


func _on_spy_radio_changed(_station_name: String, _track_or_line: String) -> void:
	_spy_radio_count += 1


# ==============================================================================
# Mode & Campaign Lifecycle Controls
# ==============================================================================

func start_campaign() -> bool:
	_connect_event_bus()
	reset_campaign()
	return start_mission(SchemasScript.MISSION_M01)


func reset_campaign() -> void:
	_clear_active_mission_internal(true)
	stop_side_activity()
	if _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		_invoke_controller_method(_freeroam_controller, &"reset", [])
	_fallback_mission_id = &""
	_fallback_step_index = 0
	_fallback_completed.clear()
	_fallback_ending_choice = &""
	_fallback_radio_enabled = false
	_fallback_radio_station = ""
	_last_fail_reason = ""
	_radio_line_cursor = 0
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.reset_for_campaign()
		gs.current_mission_id = &""
		gs.current_objective_index = 0
		gs.ending_choice = &""
	refresh_coronas()


func reset_state() -> void:
	reset_campaign()


func abort_mission() -> void:
	clear_active_mission()


func clear_active_mission() -> void:
	_clear_active_mission_internal(true)
	stop_side_activity()
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.current_mission_id = &""
		gs.current_objective_index = 0
	_fallback_mission_id = &""
	_fallback_step_index = 0
	refresh_coronas()


func _clear_active_mission_internal(reset_ctrl: bool) -> void:
	if _active_controller != null and is_instance_valid(_active_controller):
		_invoke_controller_method(_active_controller, &"cleanup", [])
		if reset_ctrl:
			_invoke_controller_method(_active_controller, &"reset_mission", [])
	_active_controller = null
	_active_controller_mission_id = &""
	_reset_step_progress_counters()


func sync_from_game_state() -> void:
	_ensure_catalog()
	_connect_event_bus()
	var gs: GameStateScript = _game_state()

	# Snapshot loaded GameState mission fields BEFORE clearing prior active controller
	# so outgoing controllers (e.g. M04..M06 reset_mission) cannot wipe freshly loaded GameState.
	var saved_mid: StringName = &""
	var saved_step_idx: int = 0
	var saved_ending: StringName = &""
	var saved_completed: Array[StringName] = []
	var saved_radio_enabled: bool = false
	var saved_radio_station: String = ""
	if gs != null:
		saved_mid = gs.current_mission_id
		saved_step_idx = maxi(0, gs.current_objective_index)
		saved_ending = gs.ending_choice
		saved_completed.assign(gs.completed_missions)
		saved_radio_enabled = gs.radio_enabled
		saved_radio_station = gs.active_radio_station

	_in_mission_transition += 1
	if _active_controller != null and is_instance_valid(_active_controller):
		if _has_property(_active_controller, &"_railgun_loaned_temporarily"):
			_active_controller.set(&"_railgun_loaned_temporarily", false)
	_clear_active_mission_internal(true)
	stop_side_activity()

	if gs != null:
		gs.current_mission_id = saved_mid
		gs.current_objective_index = saved_step_idx

	_fallback_mission_id = saved_mid
	_fallback_step_index = saved_step_idx
	_fallback_completed.clear()
	_fallback_completed.assign(saved_completed)
	_fallback_ending_choice = saved_ending
	_fallback_radio_enabled = saved_radio_enabled
	_fallback_radio_station = saved_radio_station
	_last_fail_reason = ""

	if saved_mid != &"":
		var is_valid_mid: bool = SchemasScript.ALL_MISSION_IDS.has(saved_mid)
		var is_completed_non_freeroam: bool = (
			gs != null
			and not gs.is_freeroam
			and gs.is_mission_completed(saved_mid)
		)
		if not is_valid_mid or is_completed_non_freeroam:
			saved_mid = &""
			saved_step_idx = 0
			if gs != null:
				gs.current_mission_id = &""
				gs.current_objective_index = 0
			_fallback_mission_id = &""
			_fallback_step_index = 0
		elif gs != null:
			var spec: Dictionary = get_mission_spec(saved_mid)
			var steps: Array[Dictionary] = get_mission_steps(saved_mid)
			var clamped_step: int = (
				clampi(saved_step_idx, 0, maxi(0, steps.size() - 1))
				if not steps.is_empty()
				else maxi(0, saved_step_idx)
			)
			var ctrl: Object = _get_or_create_mission_controller(saved_mid)
			_active_controller = ctrl
			_active_controller_mission_id = saved_mid
			if ctrl != null:
				var live_ctx: Dictionary = _build_controller_ctx(saved_mid, spec)
				if ctrl.has_method(&"restore_from_state"):
					_invoke_controller_method(ctrl, &"restore_from_state", [clamped_step, live_ctx])
				else:
					var silent_sink := RefCounted.new()
					var restore_ctx: Dictionary = live_ctx.duplicate(false)
					restore_ctx["emit_bus_signals"] = false
					restore_ctx["emit_signals"] = false
					restore_ctx["spawn_enemies"] = false
					restore_ctx["advisor"] = silent_sink
					restore_ctx["campus_director"] = silent_sink
					restore_ctx["game_state"] = silent_sink
					_invoke_controller_method(ctrl, &"start_mission", [restore_ctx])
					if clamped_step > 0 and ctrl.has_method(&"set_step"):
						_invoke_controller_method(ctrl, &"set_step", [clamped_step])
					if _has_property(ctrl, &"_ctx"):
						ctrl.set(&"_ctx", live_ctx)
			gs.current_mission_id = saved_mid
			gs.current_objective_index = clamped_step
			_fallback_step_index = clamped_step
			_ensure_player_health_listener_last()

	_in_mission_transition = maxi(0, _in_mission_transition - 1)
	refresh_coronas()


## Preserved Wave 1 signature (`start_freeroam() -> void`).
func start_freeroam() -> void:
	_connect_event_bus()
	_clear_active_mission_internal(true)
	stop_side_activity()
	if _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		_invoke_controller_method(_freeroam_controller, &"reset", [])
	_fallback_mission_id = &""
	_fallback_step_index = 0
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.reset_for_freeroam()
		gs.set_mission_flag("side_activities_unlocked", true)
		gs.set_mission_flag("turret_override_unlocked", true)
	var first_line: String = _get_sable_radio_line_text(&"ambient", 0)
	tune_radio(DEFAULT_RADIO_STATION, first_line)
	refresh_coronas()
	var witt: Node = _witt_advisor()
	if witt != null and witt.has_method(&"trigger_cue"):
		witt.call(&"trigger_cue", SchemasScript.WITT_CUE_FREEROAM_WELCOME, false)


## SCOPE.md §4 alias returning bool.
func start_free_roam() -> bool:
	start_freeroam()
	return true


# ==============================================================================
# Story Mission State Machine (M01..M06)
# ==============================================================================

## Preserved Wave 1 1-arg signature with optional override parameter.
## Enforces canonical sequential campaign prerequisites unless in Free-Roam or forced.
func start_mission(mission_id: StringName, force_skip_prereqs: bool = false) -> bool:
	_ensure_catalog()
	_connect_event_bus()
	if not SchemasScript.ALL_MISSION_IDS.has(mission_id):
		return false

	var gs: GameStateScript = _game_state()
	if not force_skip_prereqs and not is_mission_unlocked(mission_id):
		return false

	# Re-entering / replaying M06 re-opens the Anvil-X dual-ending choice cleanly.
	if mission_id == SchemasScript.MISSION_M06:
		_fallback_ending_choice = &""
		if gs != null:
			gs.ending_choice = &""

	_clear_active_mission_internal(true)

	var spec: Dictionary = get_mission_spec(mission_id)
	var title: String = SchemasScript.safe_str(spec.get("title", String(mission_id)), String(mission_id))
	var steps: Array[Dictionary] = get_mission_steps(mission_id)
	var step0_id: StringName = &""
	var step0_prompt: String = ""
	var step0_wp: Vector3 = Vector3.ZERO
	if not steps.is_empty():
		var step0: Dictionary = steps[0]
		step0_id = SchemasScript.safe_string_name(step0.get("step_id", &""), &"", true)
		step0_prompt = SchemasScript.safe_str(step0.get("prompt", ""), "")
		step0_wp = SchemasScript.array_to_vec3(step0.get("target_pos", Vector3.ZERO), Vector3.ZERO)

	_fallback_mission_id = mission_id
	_fallback_step_index = 0
	_reset_step_progress_counters()
	if gs != null:
		gs.current_mission_id = mission_id
		gs.current_objective_index = 0

	var ctrl: Object = _get_or_create_mission_controller(mission_id)
	_active_controller = ctrl
	_active_controller_mission_id = mission_id

	var spy_snap: Dictionary = _begin_delegation_spy()
	if ctrl != null:
		var ctx: Dictionary = _build_controller_ctx(mission_id, spec)
		_invoke_controller_method(ctrl, &"start_mission", [ctx])
	var spy_delta: Dictionary = _end_delegation_spy(spy_snap)
	_ensure_player_health_listener_last()

	# Guarantee canonical step-0 state & side effects.
	if gs != null:
		gs.current_mission_id = mission_id
		gs.current_objective_index = 0
	_apply_step_entry_side_effects(mission_id, 0, step0_id, step0_prompt)

	var bus: EventBusScript = _event_bus()
	if bus != null:
		if not bool(spy_delta.get("emitted_started", false)):
			bus.mission_started.emit(mission_id, title, step0_prompt)
		if not bool(spy_delta.get("emitted_objective", false)):
			bus.mission_objective_updated.emit(mission_id, 0, step0_prompt, _sanitize_waypoint(step0_wp, Vector3.ZERO))

	refresh_coronas()
	return true


## Jump-to-step semantics: sets active mission directly to a step index or step_id.
func set_step(step_id_or_index: Variant) -> bool:
	var mission_id: StringName = get_current_mission_id()
	if mission_id == &"":
		return false
	var steps: Array[Dictionary] = get_mission_steps(mission_id)
	var target_idx: int = _resolve_step_index(steps, step_id_or_index)
	if target_idx < 0:
		return false
	if not steps.is_empty() and target_idx >= steps.size():
		return false

	var step_dict: Dictionary = steps[target_idx] if target_idx < steps.size() else {}
	var step_id: StringName = SchemasScript.safe_string_name(step_dict.get("step_id", &""), &"", true)
	var prompt: String = SchemasScript.safe_str(step_dict.get("prompt", ""), "")
	var wp: Vector3 = _sanitize_waypoint(
		SchemasScript.array_to_vec3(step_dict.get("target_pos", Vector3.ZERO), Vector3.ZERO),
		Vector3.ZERO
	)

	_set_current_step_index_raw(target_idx)
	_reset_step_progress_counters()

	var spy_snap: Dictionary = _begin_delegation_spy()
	if _has_active_controller_for(mission_id):
		var ctrl_res: Dictionary = _invoke_controller_method(_active_controller, &"set_step", [target_idx])
		if not bool(ctrl_res.get("called", false)):
			_invoke_controller_method(_active_controller, &"advance_to_step", [target_idx])
	var spy_delta: Dictionary = _end_delegation_spy(spy_snap)
	_ensure_player_health_listener_last()

	_apply_step_entry_side_effects(mission_id, target_idx, step_id, prompt)

	var bus: EventBusScript = _event_bus()
	if bus != null and not bool(spy_delta.get("emitted_objective", false)):
		bus.mission_objective_updated.emit(mission_id, target_idx, prompt, wp)
	return true


func advance_to_step(step_id_or_index: Variant) -> bool:
	return set_step(step_id_or_index)


func jump_to_step(step_id_or_index: Variant) -> bool:
	return set_step(step_id_or_index)


## Complete-current-and-advance semantics.
## On M01..M05, completing the last step auto-completes the mission.
## On M06, completing DESCEND_INTO_NEXUS advances to FINAL_SUBMISSION and HOLDS (returns false) until trigger_ending().
func complete_current_step(step_id_or_event: Variant = null) -> bool:
	var mission_id: StringName = get_current_mission_id()
	if mission_id == &"":
		return false
	var steps: Array[Dictionary] = get_mission_steps(mission_id)
	var cur_idx: int = get_current_objective_index()
	var cur_step: Dictionary = steps[cur_idx] if (cur_idx >= 0 and cur_idx < steps.size()) else {}

	var is_str_arg: bool = (step_id_or_event is StringName or step_id_or_event is String)
	var raw_str: String = ""
	var matched_idx: int = -1
	if is_str_arg:
		raw_str = String(step_id_or_event).strip_edges()
		if raw_str.is_empty():
			return false
		if mission_id == SchemasScript.MISSION_M06 and SchemasScript.ALL_ENDING_IDS.has(StringName(raw_str)):
			return trigger_ending(StringName(raw_str))
		matched_idx = _resolve_step_index(steps, step_id_or_event)
	elif step_id_or_event is Dictionary:
		var payload: Dictionary = step_id_or_event as Dictionary
		if payload.is_empty():
			return false
		var ev_var: Variant = payload.get("event", "")
		var ev_lower: String = (
			String(ev_var).strip_edges().to_lower()
			if (ev_var is String or ev_var is StringName)
			else ""
		)
		# Ending triggers inside Dictionary: ONLY allowed on M06 FINAL_SUBMISSION (last step),
		# routed strictly through trigger_ending() so all postgame/Conflict B invariants apply.
		if payload.has("ending_id") or ev_lower in ["ending_selected", "select_ending"]:
			if mission_id != SchemasScript.MISSION_M06 or steps.is_empty() or cur_idx < steps.size() - 1:
				return false
			var raw_eid: Variant = payload.get("ending_id", &"")
			if not (raw_eid is String or raw_eid is StringName):
				return false
			var eid_clean: String = String(raw_eid).strip_edges()
			if eid_clean.is_empty():
				return false
			return trigger_ending(StringName(eid_clean))
	elif step_id_or_event is Vector3:
		if not (step_id_or_event as Vector3).is_finite():
			return false
		if not _has_active_controller_for(mission_id) or not _active_controller.has_method(&"_handle_position_trigger"):
			return false
	elif step_id_or_event != null:
		return false

	# M06 holds at FINAL_SUBMISSION (last step) until trigger_ending() is explicitly invoked.
	if mission_id == SchemasScript.MISSION_M06 and not steps.is_empty():
		var final_idx_m06: int = steps.size() - 1
		if cur_idx >= final_idx_m06:
			return false

	# Validate remaining hostile Dictionary fields ("step_index", "step_id", "position")
	# before delegating to sibling controllers (blocks M04..M06 permissive fallbacks).
	if step_id_or_event is Dictionary:
		var dict_payload: Dictionary = step_id_or_event as Dictionary
		if dict_payload.has("step_index"):
			var raw_sidx: Variant = dict_payload.get("step_index")
			if not (raw_sidx is int):
				return false
			var sidx: int = int(raw_sidx)
			if steps.is_empty() or sidx < 0 or sidx >= steps.size():
				return false
			return advance_objective(sidx)
		if dict_payload.has("step_id"):
			var raw_sid: Variant = dict_payload.get("step_id")
			if not (raw_sid is String or raw_sid is StringName):
				return false
			var sid_clean: String = String(raw_sid).strip_edges()
			if sid_clean.is_empty():
				return false
			if SchemasScript.ALL_ENDING_IDS.has(StringName(sid_clean)):
				return false
			var sid_idx: int = _resolve_step_index(steps, raw_sid)
			if sid_idx < 0 and not _is_recognized_mission_event(mission_id, cur_step, sid_clean):
				return false
			return advance_objective(raw_sid)
		if dict_payload.has("position"):
			var raw_pos: Variant = dict_payload.get("position")
			if not (raw_pos is Vector3) or not (raw_pos as Vector3).is_finite():
				return false
			if not _has_active_controller_for(mission_id) or not _active_controller.has_method(&"_handle_position_trigger"):
				return false

	if is_str_arg:
		if matched_idx >= 0:
			if matched_idx < cur_idx:
				return false
		elif not _is_recognized_mission_event(mission_id, cur_step, raw_str):
			return false

	var completing_idx: int = cur_idx
	if is_str_arg and matched_idx >= cur_idx:
		completing_idx = matched_idx

	if _has_active_controller_for(mission_id):
		var ctrl_idx_before: int = _get_controller_step_index(_active_controller, cur_idx)
		var spy_snap: Dictionary = _begin_delegation_spy()
		var delegated: Dictionary = {"called": false, "result": false}
		if is_str_arg and matched_idx > cur_idx:
			_invoke_controller_method(_active_controller, &"set_step", [matched_idx])
			delegated = _invoke_controller_method(_active_controller, &"complete_current_step", [])
		elif step_id_or_event != null:
			delegated = _invoke_controller_method(_active_controller, &"advance_step", [step_id_or_event])
			if not bool(delegated.get("called", false)) and is_str_arg and matched_idx == cur_idx:
				delegated = _invoke_controller_method(_active_controller, &"complete_current_step", [])
		else:
			delegated = _invoke_controller_method(_active_controller, &"complete_current_step", [])
			if not bool(delegated.get("called", false)):
				delegated = _invoke_controller_method(_active_controller, &"advance_step", [])
		var spy_delta: Dictionary = _end_delegation_spy(spy_snap)

		# If sibling controller already completed the mission, reconcile unlocks/state cleanly without double-reward.
		if bool(spy_delta.get("emitted_completed", false)):
			_finalize_delegated_completion(mission_id, spy_delta)
			return true

		var ctrl_ok: bool = bool(delegated.get("result", false))
		var emitted_obj: bool = bool(spy_delta.get("emitted_objective", false))
		# If controller failed/cleared the mission during delegation (e.g. M05 0 transformers alive):
		if get_current_mission_id() != mission_id:
			_active_controller = null
			_active_controller_mission_id = &""
			_fallback_mission_id = &""
			_reset_step_progress_counters()
			refresh_coronas()
			return false

		# If M01..M03 controller failed itself during delegation (e.g. {"event": "player_died"}):
		var ctrl_completed_flag: bool = (
			_active_controller != null
			and is_instance_valid(_active_controller)
			and _active_controller.has_method(&"is_completed")
			and bool(_active_controller.call(&"is_completed"))
		)
		if (
			_active_controller != null
			and is_instance_valid(_active_controller)
			and not ctrl_completed_flag
			and not _is_controller_active(_active_controller)
		):
			var ctrl_reason: String = "mission_failed"
			if _active_controller.has_method(&"get_last_fail_reason"):
				var r_str: String = String(_active_controller.call(&"get_last_fail_reason")).strip_edges()
				if not r_str.is_empty():
					ctrl_reason = r_str
			fail_mission(ctrl_reason)
			return false

		if bool(delegated.get("called", false)):
			var ctrl_idx_after: int = _get_controller_step_index(_active_controller, get_current_objective_index())
			# Honor explicit controller refusal when no objective/completion signal fired and step did not change.
			if not ctrl_ok and not emitted_obj and ctrl_idx_after == ctrl_idx_before:
				return false
			# Honor partial-progress event acceptance (e.g. 1/4 kills, 1/3 pylons) without prematurely advancing step.
			if step_id_or_event != null and (not is_str_arg or matched_idx < 0):
				if ctrl_idx_after == ctrl_idx_before and not emitted_obj:
					return ctrl_ok
			if ctrl_idx_after != ctrl_idx_before or emitted_obj:
				var synced_idx: int = (
					clampi(ctrl_idx_after, 0, maxi(0, steps.size() - 1))
					if not steps.is_empty()
					else maxi(0, ctrl_idx_after)
				)
				var synced_step: Dictionary = steps[synced_idx] if synced_idx < steps.size() else {}
				var synced_step_id: StringName = SchemasScript.safe_string_name(synced_step.get("step_id", &""), &"", true)
				var synced_prompt: String = SchemasScript.safe_str(synced_step.get("prompt", ""), "")
				var synced_wp: Vector3 = _sanitize_waypoint(
					SchemasScript.array_to_vec3(synced_step.get("target_pos", Vector3.ZERO), Vector3.ZERO),
					Vector3.ZERO
				)
				_set_current_step_index_raw(synced_idx)
				_reset_step_progress_counters()
				_apply_step_entry_side_effects(mission_id, synced_idx, synced_step_id, synced_prompt)
				var bus_sync: EventBusScript = _event_bus()
				if bus_sync != null and not emitted_obj:
					bus_sync.mission_objective_updated.emit(mission_id, synced_idx, synced_prompt, synced_wp)
				return true
			if not ctrl_ok:
				return false

	# Standalone fallback mode (no live active controller): validate event before advancing.
	if step_id_or_event != null:
		if is_str_arg:
			var comp_type_lower: String = String(cur_step.get("completion_type", &"")).strip_edges().to_lower()
			var matches_comp_type: bool = (not comp_type_lower.is_empty() and raw_str.to_lower() == comp_type_lower)
			if matched_idx < cur_idx and not matches_comp_type:
				return false
		else:
			return false

	var next_idx: int = completing_idx + 1

	# M06 holds at FINAL_SUBMISSION (last step) until trigger_ending() is explicitly invoked.
	if mission_id == SchemasScript.MISSION_M06 and not steps.is_empty():
		var final_idx: int = steps.size() - 1
		if next_idx >= final_idx:
			var clamped_final: int = final_idx
			var final_step: Dictionary = steps[clamped_final]
			var final_step_id: StringName = SchemasScript.safe_string_name(final_step.get("step_id", &""), &"", true)
			var final_prompt: String = SchemasScript.safe_str(final_step.get("prompt", ""), "")
			var final_wp: Vector3 = _sanitize_waypoint(
				SchemasScript.array_to_vec3(final_step.get("target_pos", Vector3.ZERO), Vector3.ZERO),
				Vector3.ZERO
			)
			_set_current_step_index_raw(clamped_final)
			_reset_step_progress_counters()
			_apply_step_entry_side_effects(mission_id, clamped_final, final_step_id, final_prompt)
			var bus_m06: EventBusScript = _event_bus()
			if bus_m06 != null:
				bus_m06.mission_objective_updated.emit(mission_id, clamped_final, final_prompt, final_wp)
			return true

	if not steps.is_empty() and next_idx >= steps.size():
		complete_mission(mission_id, 0)
		return true

	var next_step_dict: Dictionary = steps[next_idx] if next_idx < steps.size() else {}
	var next_step_id: StringName = SchemasScript.safe_string_name(next_step_dict.get("step_id", &""), &"", true)
	var next_prompt: String = SchemasScript.safe_str(next_step_dict.get("prompt", ""), "")
	var next_wp: Vector3 = _sanitize_waypoint(
		SchemasScript.array_to_vec3(next_step_dict.get("target_pos", Vector3.ZERO), Vector3.ZERO),
		Vector3.ZERO
	)

	_set_current_step_index_raw(next_idx)
	_reset_step_progress_counters()
	_apply_step_entry_side_effects(mission_id, next_idx, next_step_id, next_prompt)

	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.mission_objective_updated.emit(mission_id, next_idx, next_prompt, next_wp)
	return true


func advance_step(step_id_or_event: Variant = null) -> bool:
	return complete_current_step(step_id_or_event)


func next_step(step_id_or_event: Variant = null) -> bool:
	return complete_current_step(step_id_or_event)


## Unified Wave 1 (3-arg int/String/Vector3) + SCOPE.md §4 (Variant/0-arg -> bool) objective advancement.
func advance_objective(
	step_or_event: Variant = -1,
	objective_text: String = "",
	waypoint: Vector3 = Vector3.ZERO
) -> bool:
	var mission_id: StringName = get_current_mission_id()
	if mission_id == &"":
		return false

	# Case 1: StringName or String event/step_id argument.
	if step_or_event is StringName or step_or_event is String:
		var trimmed_str: String = String(step_or_event).strip_edges()
		if trimmed_str.is_empty():
			return false
		if mission_id == SchemasScript.MISSION_M06 and SchemasScript.ALL_ENDING_IDS.has(StringName(trimmed_str)):
			return trigger_ending(StringName(trimmed_str))
		var steps_str: Array[Dictionary] = get_mission_steps(mission_id)
		var cur_idx_str: int = get_current_objective_index()
		var cur_step_id: StringName = &""
		if cur_idx_str >= 0 and cur_idx_str < steps_str.size():
			cur_step_id = SchemasScript.safe_string_name(steps_str[cur_idx_str].get("step_id", &""), &"", true)
		var target_idx_str: int = _resolve_step_index(steps_str, step_or_event)
		if target_idx_str >= 0:
			var target_step_id: StringName = SchemasScript.safe_string_name(
				steps_str[target_idx_str].get("step_id", &""),
				&"",
				true
			)
			if target_step_id == cur_step_id:
				return complete_current_step(step_or_event)
			return set_step(target_idx_str)
		return complete_current_step(step_or_event)

	# Reject hostile negative integers < -1 (ONLY -1 is the default increment sentinel).
	if step_or_event is int and int(step_or_event) < -1:
		return false

	# Case 2: null or exact -1 sentinel -> advance to next step.
	var is_increment: bool = (step_or_event == null) or (step_or_event is int and int(step_or_event) == -1)
	if is_increment:
		if objective_text.is_empty() and waypoint == Vector3.ZERO:
			return complete_current_step(null)
		var cur_idx_inc: int = get_current_objective_index()
		var steps_inc: Array[Dictionary] = get_mission_steps(mission_id)
		if mission_id == SchemasScript.MISSION_M06 and not steps_inc.is_empty() and cur_idx_inc >= steps_inc.size() - 1:
			return false
		var next_idx: int = cur_idx_inc + 1
		if not steps_inc.is_empty() and next_idx >= steps_inc.size():
			return complete_current_step(null)
		var step_id_inc: StringName = &""
		var catalog_prompt_inc: String = ""
		var catalog_wp_inc: Vector3 = Vector3.ZERO
		if next_idx >= 0 and next_idx < steps_inc.size():
			var sdict_inc: Dictionary = steps_inc[next_idx]
			step_id_inc = SchemasScript.safe_string_name(sdict_inc.get("step_id", &""), &"", true)
			catalog_prompt_inc = SchemasScript.safe_str(sdict_inc.get("prompt", ""), "")
			catalog_wp_inc = SchemasScript.array_to_vec3(sdict_inc.get("target_pos", Vector3.ZERO), Vector3.ZERO)
		var resolved_text_inc: String = objective_text if not objective_text.is_empty() else catalog_prompt_inc
		var resolved_wp_inc: Vector3 = _sanitize_waypoint(waypoint, catalog_wp_inc)

		var spy_snap_inc: Dictionary = _begin_delegation_spy()
		if _has_active_controller_for(mission_id):
			var ctrl_inc_res: Dictionary = _invoke_controller_method(_active_controller, &"set_step", [next_idx])
			if not bool(ctrl_inc_res.get("called", false)):
				_invoke_controller_method(_active_controller, &"advance_to_step", [next_idx])
		var spy_delta_inc: Dictionary = _end_delegation_spy(spy_snap_inc)
		_ensure_player_health_listener_last()

		_set_current_step_index_raw(next_idx)
		_reset_step_progress_counters()
		_apply_step_entry_side_effects(mission_id, next_idx, step_id_inc, resolved_text_inc)
		var bus_inc: EventBusScript = _event_bus()
		if bus_inc != null and not bool(spy_delta_inc.get("emitted_objective", false)):
			bus_inc.mission_objective_updated.emit(mission_id, next_idx, resolved_text_inc, resolved_wp_inc)
		return true

	# Case 3: Explicit non-negative integer index (Wave 1 3-arg or 1-arg jump).
	if step_or_event is int:
		var explicit_idx: int = int(step_or_event)
		if explicit_idx < 0:
			return false
		var steps_exp: Array[Dictionary] = get_mission_steps(mission_id)
		if not steps_exp.is_empty() and explicit_idx >= steps_exp.size():
			return false
		var step_id_exp: StringName = &""
		var catalog_prompt: String = ""
		var catalog_wp: Vector3 = Vector3.ZERO
		if explicit_idx < steps_exp.size():
			var sdict: Dictionary = steps_exp[explicit_idx]
			step_id_exp = SchemasScript.safe_string_name(sdict.get("step_id", &""), &"", true)
			catalog_prompt = SchemasScript.safe_str(sdict.get("prompt", ""), "")
			catalog_wp = SchemasScript.array_to_vec3(sdict.get("target_pos", Vector3.ZERO), Vector3.ZERO)

		var resolved_text: String = objective_text if not objective_text.is_empty() else catalog_prompt
		var resolved_wp: Vector3 = _sanitize_waypoint(waypoint, catalog_wp)
		if objective_text.is_empty() and waypoint == Vector3.ZERO:
			resolved_wp = _sanitize_waypoint(catalog_wp, Vector3.ZERO)

		var spy_snap_exp: Dictionary = _begin_delegation_spy()
		if _has_active_controller_for(mission_id):
			var ctrl_exp_res: Dictionary = _invoke_controller_method(_active_controller, &"set_step", [explicit_idx])
			if not bool(ctrl_exp_res.get("called", false)):
				_invoke_controller_method(_active_controller, &"advance_to_step", [explicit_idx])
		var spy_delta_exp: Dictionary = _end_delegation_spy(spy_snap_exp)
		_ensure_player_health_listener_last()

		_set_current_step_index_raw(explicit_idx)
		_reset_step_progress_counters()
		_apply_step_entry_side_effects(mission_id, explicit_idx, step_id_exp, resolved_text)
		var bus_exp: EventBusScript = _event_bus()
		if bus_exp != null and not bool(spy_delta_exp.get("emitted_objective", false)):
			bus_exp.mission_objective_updated.emit(mission_id, explicit_idx, resolved_text, resolved_wp)
		return true

	if step_or_event is Dictionary or step_or_event is Vector3:
		return complete_current_step(step_or_event)
	return false


## Preserved Wave 1 signature (`complete_mission(mission_id = &"", reward_credits = 0) -> void`).
## When reward_credits <= 0, resolves canonical catalog reward (250/500/750/1000/1500/0).
## Prevents duplicate Grit Token payouts and duplicate mission_completed emissions.
func complete_mission(mission_id: StringName = &"", reward_credits: int = 0) -> void:
	_ensure_catalog()
	var gs: GameStateScript = _game_state()
	var resolved_id: StringName = mission_id if mission_id != &"" else get_current_mission_id()
	if not SchemasScript.ALL_MISSION_IDS.has(resolved_id):
		return

	var already_completed: bool = is_mission_completed(resolved_id)
	var is_active_replay: bool = (get_current_mission_id() == resolved_id)
	if already_completed and not is_active_replay:
		return

	var spec: Dictionary = get_mission_spec(resolved_id)
	var final_reward: int = 0
	if not already_completed:
		final_reward = reward_credits
		if final_reward <= 0:
			final_reward = maxi(0, SchemasScript.safe_int(spec.get("reward_credits", 0), 0))

	_apply_mission_unlocks(resolved_id, spec)

	if gs != null:
		gs.mark_mission_completed(resolved_id)
		if not already_completed and final_reward > 0:
			gs.add_grit_tokens(final_reward)
	else:
		if not _fallback_completed.has(resolved_id):
			_fallback_completed.append(resolved_id)
		if _fallback_mission_id == resolved_id:
			_fallback_mission_id = &""
			_fallback_step_index = 0

	var m02_already_broadcast: bool = false
	if (
		resolved_id == SchemasScript.MISSION_M02
		and _active_controller_mission_id == resolved_id
		and _active_controller != null
		and is_instance_valid(_active_controller)
		and _active_controller.has_method(&"is_radio_launched")
	):
		m02_already_broadcast = bool(_active_controller.call(&"is_radio_launched"))
	if _active_controller_mission_id == resolved_id:
		if _active_controller != null and is_instance_valid(_active_controller):
			_invoke_controller_method(_active_controller, &"mark_completed_externally", [])
		_clear_active_mission_internal(false)

	var bus: EventBusScript = _event_bus()
	if bus != null:
		_in_mission_transition += 1
		bus.mission_completed.emit(resolved_id, final_reward)
		_in_mission_transition = maxi(0, _in_mission_transition - 1)
	var pre_cues: Array = [&"m02_sable_broadcast"] if m02_already_broadcast else []
	_emit_mission_completion_cue_if_needed(resolved_id, pre_cues)
	refresh_coronas()


func complete_active_mission() -> bool:
	var active_id: StringName = get_current_mission_id()
	if active_id == &"":
		return false
	complete_mission(active_id, 0)
	return true


## Preserved Wave 1 signature (`fail_mission(reason = "") -> void`).
## Reconciles M01..M03 (re-armed active retry at step 0) and M04..M06 (clean detach)
## under delegation spy WITHOUT corrupting completed_missions, grit_tokens, audio_logs, or unlocks.
func fail_mission(reason: String = "") -> void:
	_last_fail_reason = reason
	var active_id: StringName = get_current_mission_id()

	var fail_snap: Dictionary = _begin_delegation_spy()
	if _active_controller != null and is_instance_valid(_active_controller):
		if _is_controller_active(_active_controller):
			var fail_res: Dictionary = _invoke_controller_method(_active_controller, &"fail_mission", [reason])
			if not bool(fail_res.get("called", false)):
				_invoke_controller_method(_active_controller, &"reset_mission", [])
	_end_delegation_spy(fail_snap)

	_reset_step_progress_counters()
	_set_current_step_index_raw(0)

	var post_mid: StringName = get_current_mission_id()
	if post_mid == &"":
		# Controller cleared gs.current_mission_id (e.g. M04..M06): cleanly detach with zero phantom emissions.
		_active_controller = null
		_active_controller_mission_id = &""
		_fallback_mission_id = &""
		refresh_coronas()
		return

	if active_id != &"" and post_mid == active_id:
		# Controller kept gs.current_mission_id active (e.g. M01..M03) or standalone:
		# re-arm active controller so it is live at step 0 (no zombie dead controller on retry).
		var emitted_obj_on_rearm: bool = false
		if _active_controller != null and is_instance_valid(_active_controller) and _active_controller_mission_id == active_id:
			var rearm_snap: Dictionary = _begin_delegation_spy()
			_invoke_controller_method(_active_controller, &"reset_mission", [])
			var spec: Dictionary = get_mission_spec(active_id)
			var rearm_ctx: Dictionary = _build_controller_ctx(active_id, spec)
			_invoke_controller_method(_active_controller, &"start_mission", [rearm_ctx])
			var rearm_delta: Dictionary = _end_delegation_spy(rearm_snap)
			_ensure_player_health_listener_last()
			emitted_obj_on_rearm = bool(rearm_delta.get("emitted_objective", false))
			_set_current_step_index_raw(0)
			_reset_step_progress_counters()

		if not emitted_obj_on_rearm:
			var steps: Array[Dictionary] = get_mission_steps(active_id)
			if not steps.is_empty():
				var step0: Dictionary = steps[0]
				var prompt0: String = SchemasScript.safe_str(step0.get("prompt", ""), "")
				var wp0: Vector3 = _sanitize_waypoint(
					SchemasScript.array_to_vec3(step0.get("target_pos", Vector3.ZERO), Vector3.ZERO),
					Vector3.ZERO
				)
				var bus: EventBusScript = _event_bus()
				if bus != null:
					bus.mission_objective_updated.emit(active_id, 0, prompt0, wp0)

	refresh_coronas()


func fail_active_mission(reason: String = "") -> void:
	fail_mission(reason)


func notify_controller_failed(mission_id: StringName) -> void:
	if _in_mission_transition > 0 or _spy_depth > 0:
		return
	if mission_id == &"":
		return
	if _active_controller == null or _active_controller_mission_id != mission_id:
		return
	if is_instance_valid(_active_controller) and _has_property(_active_controller, &"last_fail_reason"):
		var r_str: String = String(_active_controller.get(&"last_fail_reason")).strip_edges()
		if not r_str.is_empty():
			_last_fail_reason = r_str
	_active_controller = null
	_active_controller_mission_id = &""
	_fallback_mission_id = &""
	_fallback_step_index = 0
	_reset_step_progress_counters()
	var gs: GameStateScript = _game_state()
	if gs != null and gs.current_mission_id == mission_id:
		gs.current_mission_id = &""
		gs.current_objective_index = 0
	refresh_coronas()


func reconcile_controller_failure(mission_id: StringName) -> bool:
	if _in_mission_transition > 0 or _spy_depth > 0:
		return false
	if mission_id == &"" or _active_controller_mission_id != mission_id:
		return false
	return _reconcile_detached_failed_controller()


func _finalize_delegated_completion(mission_id: StringName, spy_delta: Dictionary) -> void:
	var gs: GameStateScript = _game_state()
	var spec: Dictionary = get_mission_spec(mission_id)
	var prev_completed_var: Variant = spy_delta.get("completed_missions_before", [])
	var was_already_completed: bool = (prev_completed_var is Array) and (prev_completed_var as Array).has(mission_id)
	_apply_mission_unlocks(mission_id, spec)
	if gs != null:
		gs.mark_mission_completed(mission_id)
		var catalog_reward: int = maxi(0, SchemasScript.safe_int(spec.get("reward_credits", 0), 0))
		if not was_already_completed and catalog_reward > 0 and int(spy_delta.get("grit_added", 0)) <= 0:
			gs.add_grit_tokens(catalog_reward)
	else:
		if not _fallback_completed.has(mission_id):
			_fallback_completed.append(mission_id)
		if _fallback_mission_id == mission_id:
			_fallback_mission_id = &""
			_fallback_step_index = 0
	var m02_already_broadcast: bool = false
	if (
		mission_id == SchemasScript.MISSION_M02
		and _active_controller_mission_id == mission_id
		and _active_controller != null
		and is_instance_valid(_active_controller)
		and _active_controller.has_method(&"is_radio_launched")
	):
		m02_already_broadcast = bool(_active_controller.call(&"is_radio_launched"))
	if _active_controller_mission_id == mission_id:
		_clear_active_mission_internal(false)
	var emitted_cues: Array = spy_delta.get("cues_emitted", []) if spy_delta.get("cues_emitted", []) is Array else []
	if m02_already_broadcast and not emitted_cues.has(&"m02_sable_broadcast"):
		emitted_cues = emitted_cues.duplicate()
		emitted_cues.append(&"m02_sable_broadcast")
	_emit_mission_completion_cue_if_needed(mission_id, emitted_cues)
	refresh_coronas()


func _emit_mission_completion_cue_if_needed(mission_id: StringName, already_emitted: Array) -> void:
	if mission_id == SchemasScript.MISSION_M01 and not already_emitted.has(&"m01_torque_handoff"):
		emit_cutscene_cue(&"m01_torque_handoff", {"mission_id": mission_id, "title": "Dead Week Wakeup"})
	elif mission_id == SchemasScript.MISSION_M02 and not already_emitted.has(&"m02_sable_broadcast"):
		emit_cutscene_cue(&"m02_sable_broadcast", {"mission_id": mission_id, "station": DEFAULT_RADIO_STATION})


func _apply_mission_unlocks(mission_id: StringName, spec: Dictionary) -> void:
	var gs: GameStateScript = _game_state()
	if gs == null:
		return

	var raw_weapons: Variant = spec.get("unlock_weapons", [])
	if raw_weapons is Array:
		var weapons_arr: Array = raw_weapons
		for w_var: Variant in weapons_arr:
			var wid: StringName = SchemasScript.safe_string_name(w_var, &"", true)
			if wid != &"":
				gs.unlock_weapon(wid)

	var raw_hacks: Variant = spec.get("unlock_quickhacks", [])
	if raw_hacks is Array:
		var hacks_arr: Array = raw_hacks
		for h_var: Variant in hacks_arr:
			var hid: StringName = SchemasScript.safe_string_name(h_var, &"", true)
			if hid != &"":
				gs.unlock_quickhack(hid)

	var raw_vehicles: Variant = spec.get("unlock_vehicles", [])
	if raw_vehicles is Array:
		var vehicles_arr: Array = raw_vehicles
		for v_var: Variant in vehicles_arr:
			var vid: StringName = SchemasScript.safe_string_name(v_var, &"", true)
			if vid != &"":
				gs.unlock_vehicle(vid)

	var raw_flags: Variant = spec.get("unlock_flags", {})
	if raw_flags is Dictionary:
		var flags_dict: Dictionary = raw_flags
		for key_var: Variant in flags_dict.keys():
			var flag_key: String = String(key_var)
			if not flag_key.is_empty():
				gs.set_mission_flag(flag_key, flags_dict[key_var])

	if mission_id == SchemasScript.MISSION_M02:
		gs.radio_enabled = true
		gs.active_radio_station = DEFAULT_RADIO_STATION


func _apply_step_entry_side_effects(
	mission_id: StringName,
	step_index: int,
	step_id: StringName,
	prompt: String
) -> void:
	var gs: GameStateScript = _game_state()
	# M04 Step 2 (SURVIVE_SCHOOL_SPIRIT): issue Lorentz Railgun early for PETE-OMEGA encounter.
	if mission_id == SchemasScript.MISSION_M04:
		if step_index >= 2 or step_id == &"SURVIVE_SCHOOL_SPIRIT":
			if gs != null:
				gs.unlock_weapon(SchemasScript.WEAPON_LORENTZ_RAILGUN)

	# M06 Step 2 (DESCEND_INTO_NEXUS): permanently suspend Bell Tower under-arch Curse Protocol.
	if mission_id == SchemasScript.MISSION_M06:
		var upper_prompt: String = prompt.to_upper()
		if (
			step_index >= 2
			or step_id == &"DESCEND_INTO_NEXUS"
			or step_id == &"FINAL_SUBMISSION"
			or upper_prompt.contains("DESCEND_INTO_NEXUS")
		):
			_disable_bell_tower_curse(false)


func _disable_bell_tower_curse(disable_panopticon_permanently: bool = false) -> void:
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.set_mission_flag("curse_disabled", true)
		if disable_panopticon_permanently:
			gs.set_mission_flag("panopticon_disabled", true)

	var cd: Node = _campus_director()
	if cd != null:
		if cd.has_method(&"set_curse_enabled"):
			cd.call(&"set_curse_enabled", false)
		if disable_panopticon_permanently and cd.has_method(&"set_panopticon_disabled"):
			cd.call(&"set_panopticon_disabled", true)
		if _has_property(cd, &"curse_disabled"):
			cd.set(&"curse_disabled", true)
		if _has_property(cd, &"curse_enabled"):
			cd.set(&"curse_enabled", false)

	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null and tree.root != null:
			_propagate_curse_disabled_in_tree(tree.root, cd, disable_panopticon_permanently)


func _propagate_curse_disabled_in_tree(
	node: Node,
	skip_director: Node,
	disable_panopticon_permanently: bool
) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node != self and node != skip_director:
		if node.has_method(&"set_curse_enabled"):
			node.call(&"set_curse_enabled", false)
		if disable_panopticon_permanently and node.has_method(&"set_panopticon_disabled"):
			node.call(&"set_panopticon_disabled", true)
	for child: Node in node.get_children():
		_propagate_curse_disabled_in_tree(child, skip_director, disable_panopticon_permanently)


func _has_property(obj: Object, prop_name: StringName) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	var target: String = String(prop_name)
	for pinfo: Dictionary in obj.get_property_list():
		if String(pinfo.get("name", "")) == target:
			return true
	return false


# ==============================================================================
# Dual Endings (Conflict B Ruling: Single-Playthrough Mutual Exclusivity)
# ==============================================================================

func trigger_ending(ending_id: StringName) -> bool:
	_ensure_catalog()
	if not SchemasScript.ALL_ENDING_IDS.has(ending_id):
		return false

	var gs: GameStateScript = _game_state()
	var current_ending: StringName = gs.ending_choice if gs != null else _fallback_ending_choice
	if current_ending != &"":
		return false

	var spy_snap: Dictionary = _begin_delegation_spy()
	if (
		_active_controller != null
		and _active_controller_mission_id == SchemasScript.MISSION_M06
		and _active_controller.has_method(&"select_ending")
	):
		_invoke_controller_method(_active_controller, &"select_ending", [ending_id])
	var spy_delta: Dictionary = _end_delegation_spy(spy_snap)

	# Complete M06 if not yet completed (or if actively replaying M06) without double-emitting.
	if not bool(spy_delta.get("emitted_completed", false)):
		var need_m06_complete: bool = false
		if gs != null:
			need_m06_complete = (
				not gs.is_mission_completed(SchemasScript.MISSION_M06)
				or gs.current_mission_id == SchemasScript.MISSION_M06
			)
		else:
			need_m06_complete = (
				not _fallback_completed.has(SchemasScript.MISSION_M06)
				or _fallback_mission_id == SchemasScript.MISSION_M06
			)
		if need_m06_complete:
			complete_mission(SchemasScript.MISSION_M06, 0)
	else:
		_finalize_delegated_completion(SchemasScript.MISSION_M06, spy_delta)

	if _active_controller_mission_id == SchemasScript.MISSION_M06:
		_clear_active_mission_internal(false)

	# Apply ending choice on GameState WITHOUT double-emitting EventBus.ending_triggered.
	var ending_emits: int = int(spy_delta.get("ending_emits", 0))
	_fallback_ending_choice = ending_id
	if gs != null:
		if ending_emits <= 0:
			gs.set_ending_choice(ending_id)
			ending_emits += 1
		else:
			# Sibling controller already emitted EventBus.ending_triggered; sync ending_choice without re-emitting.
			gs.ending_choice = ending_id
		gs.is_freeroam = true
		gs.set_mission_flag("side_activities_unlocked", true)
		gs.set_mission_flag("radio_unlocked", true)
		if ending_id == SchemasScript.ENDING_A_HARD_RESET:
			gs.set_mission_flag("postgame_mode", "decommissioning_semester")
			gs.set_mission_flag("curse_disabled", true)
			gs.set_mission_flag("beat_the_curse", true)
			gs.set_mission_flag("panopticon_disabled", true)
			gs.set_mission_flag("provost_wheel_unlocked", false)
		elif ending_id == SchemasScript.ENDING_B_ROOT_ACCESS:
			gs.set_mission_flag("postgame_mode", "provost_sandbox")
			gs.set_mission_flag("curse_disabled", true)
			gs.set_mission_flag("provost_wheel_unlocked", true)
	elif ending_emits <= 0:
		var bus: EventBusScript = _event_bus()
		if bus != null:
			bus.ending_triggered.emit(ending_id)

	_disable_bell_tower_curse(ending_id == SchemasScript.ENDING_A_HARD_RESET)

	# Broadcast canonical ending AURELIUS PA farewell / rebirth line (unless delegated M06 already did).
	if not bool(spy_delta.get("emitted_pa", false)):
		var ending_spec: Dictionary = _get_ending_spec(ending_id)
		var pa_line: String = SchemasScript.safe_str(ending_spec.get("aurelius_pa_line", ""), "")
		var pa_speaker: String = SchemasScript.safe_str(
			ending_spec.get("aurelius_pa_speaker", DEFAULT_AURELIUS_SPEAKER),
			DEFAULT_AURELIUS_SPEAKER
		)
		var pa_prio: int = SchemasScript.safe_int(ending_spec.get("aurelius_pa_priority", 4), 4)
		var pa_dur: float = SchemasScript.safe_float(ending_spec.get("aurelius_pa_duration_sec", 8.5), 8.5)
		if not pa_line.is_empty():
			_emit_pa_text(pa_line, pa_speaker, pa_prio, pa_dur)

	var ending_cues: Array = spy_delta.get("cues_emitted", []) if spy_delta.get("cues_emitted", []) is Array else []
	var ending_cue_id: StringName = (
		&"ending_hard_reset"
		if ending_id == SchemasScript.ENDING_A_HARD_RESET
		else &"ending_root_access"
	)
	if not ending_cues.has(ending_cue_id):
		emit_cutscene_cue(ending_cue_id, {"mission_id": SchemasScript.MISSION_M06, "ending_id": ending_id})

	refresh_coronas()
	return true


func select_ending(ending_id: StringName) -> bool:
	return trigger_ending(ending_id)


func choose_ending(ending_id: StringName) -> bool:
	return trigger_ending(ending_id)


# ==============================================================================
# Free-Roam Side Activities & Ending B Provost Command Wheel
# ==============================================================================

## Preserved Wave 1 1-arg signature with optional variant_index parameter.
## Enforces concurrency guard, variant bounds, controller rejection, and single radio emission.
func start_side_activity(activity_id: StringName, variant_index: int = 0) -> bool:
	_ensure_catalog()
	if not SchemasScript.ALL_SIDE_ACTIVITY_IDS.has(activity_id):
		return false
	if active_side_activity_id != &"":
		return false
	if variant_index < 0:
		return false

	var spec: Dictionary = _get_side_activity_spec(activity_id)
	var variants_var: Variant = spec.get("variants", [])
	if variants_var is Array:
		var variants_arr: Array = variants_var as Array
		if not variants_arr.is_empty() and variant_index >= variants_arr.size():
			return false

	var fr_ctrl: Object = _get_or_create_freeroam_controller()
	var spy_snap: Dictionary = _begin_delegation_spy()
	var fr_call: Dictionary = {"called": false, "result": false}
	if fr_ctrl != null:
		fr_call = _invoke_controller_method(fr_ctrl, &"start_activity", [activity_id, variant_index])
	var spy_delta: Dictionary = _end_delegation_spy(spy_snap)

	if bool(fr_call.get("called", false)) and not bool(fr_call.get("result", false)):
		return false

	active_side_activity_id = activity_id
	_active_side_variant_index = variant_index

	if int(spy_delta.get("radio_emits", 0)) <= 0:
		play_sable_radio(activity_id)
	refresh_coronas()
	return true


func complete_side_activity(activity_id: StringName = &"", elapsed_sec: float = 0.0) -> Dictionary:
	_ensure_catalog()
	var resolved_id: StringName = activity_id if activity_id != &"" else active_side_activity_id
	if not SchemasScript.ALL_SIDE_ACTIVITY_IDS.has(resolved_id):
		return {
			"success": false,
			"activity_id": String(resolved_id),
			"reward_credits": 0,
		}

	var safe_elapsed: float = elapsed_sec if (is_finite(elapsed_sec) and elapsed_sec >= 0.0) else 0.0
	var gs: GameStateScript = _game_state()
	var grit_before: int = gs.grit_tokens if gs != null else 0
	var max_ram_before: float = gs.max_cyber_ram if gs != null else 0.0
	var rec_key: String = String(resolved_id)
	var completions_before: int = 0
	if gs != null:
		var pre_var: Variant = gs.side_activity_records.get(rec_key, {})
		if pre_var is Dictionary:
			var pre_dict: Dictionary = pre_var
			completions_before = SchemasScript.safe_int(pre_dict.get("completions", 0), 0)

	var fr_result: Dictionary = {}
	var fr_ctrl: Object = _get_or_create_freeroam_controller()
	if fr_ctrl != null:
		var fr_active_res: Dictionary = _invoke_controller_method(fr_ctrl, &"get_active_activity_id", [])
		var fr_active_id: StringName = SchemasScript.safe_string_name(
			fr_active_res.get("result", &""),
			&"",
			true
		)
		if fr_active_id == resolved_id:
			var fr_call: Dictionary = _invoke_controller_method(fr_ctrl, &"complete_activity", [safe_elapsed])
			if bool(fr_call.get("called", false)) and fr_call.get("result", null) is Dictionary:
				fr_result = fr_call.get("result", {}) as Dictionary

	var spec: Dictionary = _get_side_activity_spec(resolved_id)
	var reward_credits: int = SchemasScript.safe_int(spec.get("reward_credits", 300), 300)
	var medal: String = "gold"
	if resolved_id == SchemasScript.SIDE_GRAND_PRIX:
		if safe_elapsed > 85.0:
			medal = "bronze"
			reward_credits = 150
		elif safe_elapsed > 68.0:
			medal = "silver"
			reward_credits = 250
		else:
			medal = "gold"
			reward_credits = 400

	var completions: int = completions_before + 1
	if gs != null:
		if gs.grit_tokens > grit_before:
			reward_credits = gs.grit_tokens - grit_before
		elif reward_credits > 0:
			gs.add_grit_tokens(reward_credits)
		if resolved_id == SchemasScript.SIDE_CRYO_DROP and gs.max_cyber_ram <= max_ram_before:
			var ram_cap: float = SchemasScript.safe_float(spec.get("max_ram_cap", 16.0), 16.0)
			var ram_bonus: float = SchemasScript.safe_float(spec.get("max_ram_bonus", 1.0), 1.0)
			gs.max_cyber_ram = minf(ram_cap, gs.max_cyber_ram + ram_bonus)
			gs.cyber_ram = minf(gs.max_cyber_ram, gs.cyber_ram + ram_bonus)

		var prev_var: Variant = gs.side_activity_records.get(rec_key, {})
		var rec: Dictionary = prev_var.duplicate(true) if prev_var is Dictionary else {}
		var cur_comp: int = SchemasScript.safe_int(rec.get("completions", 0), 0)
		completions = cur_comp if cur_comp > completions_before else (completions_before + 1)
		rec["completions"] = completions
		rec["last_variant"] = _active_side_variant_index
		var fr_medal: String = SchemasScript.safe_str(fr_result.get("medal", ""), "")
		if not fr_medal.is_empty():
			medal = fr_medal.to_lower()
		rec["last_medal"] = medal
		if safe_elapsed > 0.0:
			var prev_best: float = SchemasScript.safe_float(rec.get("best_time_sec", 0.0), 0.0)
			if prev_best <= 0.0 or safe_elapsed < prev_best:
				rec["best_time_sec"] = safe_elapsed
		gs.side_activity_records[rec_key] = rec

	var completed_variant: int = _active_side_variant_index
	if active_side_activity_id == resolved_id:
		active_side_activity_id = &""
		_active_side_variant_index = 0
	refresh_coronas()

	return {
		"success": true,
		"activity_id": String(resolved_id),
		"variant_index": completed_variant,
		"medal": medal,
		"elapsed_sec": safe_elapsed,
		"reward_credits": reward_credits,
		"completions": completions,
	}


func stop_side_activity() -> void:
	if _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		_invoke_controller_method(_freeroam_controller, &"abandon_activity", [])
	active_side_activity_id = &""
	_active_side_variant_index = 0
	refresh_coronas()


func cancel_side_activity() -> void:
	stop_side_activity()


func abort_side_activity() -> void:
	stop_side_activity()


func is_provost_wheel_unlocked() -> bool:
	var gs: GameStateScript = _game_state()
	if gs == null:
		return _fallback_ending_choice == SchemasScript.ENDING_B_ROOT_ACCESS
	return (
		gs.ending_choice == SchemasScript.ENDING_B_ROOT_ACCESS
		and bool(gs.get_mission_flag("provost_wheel_unlocked", false))
	)


## Strictly locked unless Ending B & provost_wheel_unlocked; guaranteed 0 Heat spike.
func execute_provost_command(cmd_id: StringName, world_pos: Vector3 = Vector3.ZERO) -> bool:
	_ensure_catalog()
	if not is_provost_wheel_unlocked():
		return false

	var canonical_id: StringName = _normalize_provost_command_id(cmd_id)
	if canonical_id == &"":
		return false

	var safe_pos: Vector3 = world_pos if world_pos.is_finite() else Vector3.ZERO
	var fr_ctrl: Object = _get_or_create_freeroam_controller()
	var delegated_ok: bool = false
	if fr_ctrl != null:
		var fr_res: Dictionary = _invoke_controller_method(
			fr_ctrl,
			&"execute_provost_power",
			[canonical_id, safe_pos]
		)
		if bool(fr_res.get("called", false)):
			delegated_ok = bool(fr_res.get("result", false))

	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.set_mission_flag("last_provost_command", String(canonical_id))

	if not delegated_ok:
		var power_spec: Dictionary = _get_provost_power_spec(canonical_id)
		var pa_line: String = SchemasScript.safe_str(power_spec.get("pa_line", ""), "")
		if not pa_line.is_empty():
			_emit_pa_text(pa_line, DEFAULT_AURELIUS_SPEAKER, 2, 5.5)

	return true


func execute_provost_power(power_id: StringName, world_pos: Vector3 = Vector3.ZERO) -> bool:
	return execute_provost_command(power_id, world_pos)


func summon_gold_stalkers(world_pos: Vector3 = Vector3.ZERO) -> bool:
	return execute_provost_command(&"summon_gold_stalkers", world_pos)


func call_locomotive_vii(world_pos: Vector3 = Vector3.ZERO) -> bool:
	return execute_provost_command(&"call_locomotive_vii", world_pos)


func trigger_cryo_eruption(world_pos: Vector3 = Vector3.ZERO) -> bool:
	return execute_provost_command(&"trigger_cryo_eruption", world_pos)


# ==============================================================================
# AURELIUS PA Broadcasts & Sable 99.9 FM Radio Routing
# ==============================================================================

func broadcast_pa(broadcast_id: StringName, priority_override: int = -1) -> bool:
	_ensure_catalog()
	var entry: Dictionary = _get_pa_broadcast(broadcast_id)
	if entry.is_empty():
		return false
	var speaker: String = SchemasScript.safe_str(
		entry.get("speaker", DEFAULT_AURELIUS_SPEAKER),
		DEFAULT_AURELIUS_SPEAKER
	)
	var line_text: String = SchemasScript.safe_str(entry.get("text", ""), "")
	if line_text.is_empty():
		line_text = SchemasScript.safe_str(entry.get("line_text", ""), "")
	if line_text.is_empty():
		return false
	var priority: int = SchemasScript.safe_int(entry.get("priority", 1), 1)
	if priority_override >= 0:
		priority = priority_override
	var duration_sec: float = SchemasScript.safe_float(entry.get("duration_sec", 8.5), 8.5)
	_emit_pa_text(line_text, speaker, priority, duration_sec)
	return true


func play_pa_broadcast(broadcast_id: StringName, priority_override: int = -1) -> bool:
	return broadcast_pa(broadcast_id, priority_override)


func trigger_pa_broadcast(broadcast_id: StringName, priority_override: int = -1) -> bool:
	return broadcast_pa(broadcast_id, priority_override)


func _emit_pa_text(line_text: String, speaker: String, priority: int, duration_sec: float) -> void:
	var audio: Node = _audio_synthesizer()
	if audio != null and audio.has_method(&"play_aurelius_broadcast"):
		audio.call(&"play_aurelius_broadcast", line_text, speaker, priority, duration_sec)
		return
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.aurelius_broadcast.emit(speaker, line_text, priority, duration_sec)


func toggle_radio() -> bool:
	_ensure_catalog()
	var gs: GameStateScript = _game_state()
	var currently_on: bool = false
	if gs != null:
		currently_on = gs.radio_enabled and not gs.active_radio_station.strip_edges().is_empty()
	else:
		currently_on = _fallback_radio_enabled and not _fallback_radio_station.strip_edges().is_empty()

	if currently_on:
		_fallback_radio_enabled = false
		_fallback_radio_station = ""
		if gs != null:
			gs.radio_enabled = false
			gs.active_radio_station = ""
		_emit_radio_state("", "")
		return false

	var line_text: String = _get_sable_radio_line_text(&"ambient", _radio_line_cursor)
	_radio_line_cursor += 1
	tune_radio(DEFAULT_RADIO_STATION, line_text)
	return true


func tune_radio(station_name: String = DEFAULT_RADIO_STATION, track_or_line: String = "") -> bool:
	_ensure_catalog()
	var gs: GameStateScript = _game_state()
	var trimmed_station: String = station_name.strip_edges()
	if trimmed_station.is_empty():
		_fallback_radio_enabled = false
		_fallback_radio_station = ""
		if gs != null:
			gs.radio_enabled = false
			gs.active_radio_station = ""
		_emit_radio_state("", "")
		return true

	var resolved_line: String = track_or_line.strip_edges()
	if resolved_line.is_empty():
		resolved_line = _get_sable_radio_line_text(&"ambient", _radio_line_cursor)
		_radio_line_cursor += 1

	_fallback_radio_enabled = true
	_fallback_radio_station = trimmed_station
	if gs != null:
		gs.radio_enabled = true
		gs.active_radio_station = trimmed_station
	_emit_radio_state(trimmed_station, resolved_line)
	return true


func play_sable_radio(context: StringName = &"ambient") -> bool:
	_ensure_catalog()
	var line_text: String = _get_sable_radio_line_text(context, _radio_line_cursor)
	_radio_line_cursor += 1
	return tune_radio(DEFAULT_RADIO_STATION, line_text)


func broadcast_radio_line(index: int = -1) -> bool:
	_ensure_catalog()
	var use_idx: int = index if index >= 0 else _radio_line_cursor
	if index < 0:
		_radio_line_cursor += 1
	var lines: Array[Dictionary] = _get_radio_lines()
	if lines.is_empty():
		return false
	var entry: Dictionary = lines[posmod(use_idx, lines.size())]
	var station: String = SchemasScript.safe_str(entry.get("station", DEFAULT_RADIO_STATION), DEFAULT_RADIO_STATION)
	var line_text: String = SchemasScript.safe_str(entry.get("text", ""), "")
	return tune_radio(station, line_text)


func next_radio_station() -> bool:
	return toggle_radio()


func _emit_radio_state(station_name: String, track_or_line: String) -> void:
	var audio: Node = _audio_synthesizer()
	if audio != null and audio.has_method(&"set_radio_station"):
		audio.call(&"set_radio_station", station_name, track_or_line)
		return
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.radio_station_changed.emit(station_name, track_or_line)


# ==============================================================================
# Reactive EventBus Listeners
# ==============================================================================

func _on_vehicle_entered(vehicle: Node3D, vehicle_spec_id: StringName) -> void:
	if _in_mission_transition > 0 or _spy_depth > 0:
		return
	var mission_id: StringName = get_current_mission_id()
	if mission_id == &"":
		return

	if _has_active_controller_for(mission_id):
		if _should_manual_dispatch_to_controller(_active_controller, &"vehicle_entered", &"on_vehicle_entered"):
			var spy_snap: Dictionary = _begin_delegation_spy()
			_invoke_controller_method(_active_controller, &"on_vehicle_entered", [vehicle, vehicle_spec_id])
			var spy_delta: Dictionary = _end_delegation_spy(spy_snap)
			if bool(spy_delta.get("emitted_completed", false)):
				_finalize_delegated_completion(mission_id, spy_delta)
			return
		var bus_veh: EventBusScript = _event_bus()
		if bus_veh != null and _is_object_connected_to_signal(bus_veh, &"vehicle_entered", _active_controller):
			# Active sibling controller (e.g. M02) is subscribed directly to EventBus.vehicle_entered.
			return

	var cur_step: Dictionary = get_current_step()
	var cur_step_id: StringName = SchemasScript.safe_string_name(cur_step.get("step_id", &""), &"", true)
	var cur_idx: int = get_current_objective_index()

	# M02 Step 3 (HIJACK_INTERCEPTOR) -> Step 4 (SMASH_AND_EVADE) upon entering PUPD Interceptor EV.
	if mission_id == SchemasScript.MISSION_M02 and vehicle_spec_id == SchemasScript.VEH_PUPD_INTERCEPTOR:
		if cur_step_id == &"HIJACK_INTERCEPTOR" or cur_idx == 3:
			complete_current_step(&"HIJACK_INTERCEPTOR")
			return

	# M05 Step 2 (BOARD_THE_SPECIAL) -> Step 3 (RAM_THE_BARRICADES) upon boarding Boilermaker Special.
	if mission_id == SchemasScript.MISSION_M05 and vehicle_spec_id == SchemasScript.VEH_BOILERMAKER_SPECIAL:
		if cur_step_id == &"BOARD_THE_SPECIAL" or cur_idx == 2:
			complete_current_step(&"BOARD_THE_SPECIAL")
			return


func _on_enemy_eliminated(enemy_type: StringName, world_pos: Vector3, bounty_credits: int) -> void:
	if _in_mission_transition > 0 or _spy_depth > 0:
		return
	if active_side_activity_id != &"" and _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		if _should_manual_dispatch_to_controller(_freeroam_controller, &"enemy_eliminated", &"on_enemy_eliminated"):
			_invoke_controller_method(
				_freeroam_controller,
				&"on_enemy_eliminated",
				[enemy_type, world_pos, bounty_credits]
			)

	var mission_id: StringName = get_current_mission_id()
	if mission_id == &"":
		return

	# When a live sibling controller is active, NEVER run standalone fallback kill counters:
	# M04/M06 defer EventBus to MissionManager's single manual dispatch; M01/M02/M03 listen on EventBus directly.
	if _has_active_controller_for(mission_id):
		if _should_manual_dispatch_to_controller(_active_controller, &"enemy_eliminated", &"on_enemy_eliminated"):
			var spy_snap: Dictionary = _begin_delegation_spy()
			_invoke_controller_method(
				_active_controller,
				&"on_enemy_eliminated",
				[enemy_type, world_pos, bounty_credits]
			)
			var spy_delta: Dictionary = _end_delegation_spy(spy_snap)
			if bool(spy_delta.get("emitted_completed", false)):
				_finalize_delegated_completion(mission_id, spy_delta)
		return

	# Standalone fallback mode (no live active controller): strictly enforce canonical enemy_type rules.
	var cur_step: Dictionary = get_current_step()
	var cur_step_id: StringName = SchemasScript.safe_string_name(cur_step.get("step_id", &""), &"", true)

	# M06 Step 1 (DEFEAT_PETE_OMEGA): defeating PETE-OMEGA advances to DESCEND_INTO_NEXUS.
	if mission_id == SchemasScript.MISSION_M06 and cur_step_id == &"DEFEAT_PETE_OMEGA":
		if enemy_type == SchemasScript.BOSS_PETE_OMEGA:
			complete_current_step(&"DEFEAT_PETE_OMEGA")
		return

	# M01 Step 2 (CLEAR_COURTYARD): 4x ENEMY_STAR_STALKER only.
	if mission_id == SchemasScript.MISSION_M01 and cur_step_id == &"CLEAR_COURTYARD":
		if enemy_type != SchemasScript.ENEMY_STAR_STALKER:
			return
		var required_m01: int = maxi(1, SchemasScript.safe_int(cur_step.get("required_count", 4), 4))
		_current_step_progress += 1
		if _current_step_progress >= required_m01:
			complete_current_step(cur_step_id)
		return

	# M02 Step 2 (INFILTRATE_CHECKPOINT): 5x ENEMY_STAR_STALKER AND 2x ENEMY_VALKYRIE_DRONE tracked separately.
	if mission_id == SchemasScript.MISSION_M02 and cur_step_id == &"INFILTRATE_CHECKPOINT":
		if enemy_type == SchemasScript.ENEMY_STAR_STALKER:
			_standalone_m02_stalker_kills = mini(5, _standalone_m02_stalker_kills + 1)
		elif enemy_type == SchemasScript.ENEMY_VALKYRIE_DRONE:
			_standalone_m02_drone_kills = mini(2, _standalone_m02_drone_kills + 1)
		else:
			return
		_current_step_progress = _standalone_m02_stalker_kills + _standalone_m02_drone_kills
		if _standalone_m02_stalker_kills >= 5 and _standalone_m02_drone_kills >= 2:
			complete_current_step(cur_step_id)
		return

	# M04 Step 0 (ENTER_CRYO_FOG): 4x ENEMY_VALKYRIE_DRONE only.
	if mission_id == SchemasScript.MISSION_M04 and cur_step_id == &"ENTER_CRYO_FOG":
		if enemy_type != SchemasScript.ENEMY_VALKYRIE_DRONE:
			return
		var required_m04: int = maxi(1, SchemasScript.safe_int(cur_step.get("required_count", 4), 4))
		_current_step_progress += 1
		if _current_step_progress >= required_m04:
			complete_current_step(cur_step_id)
		return

	# M03 Step 2 (DOWNLOAD_WEIGHTS): wave enemies (Star-Stalkers, Hot-Box Mortars, Valkyrie Drones).
	if mission_id == SchemasScript.MISSION_M03 and cur_step_id == &"DOWNLOAD_WEIGHTS":
		var required_m03: int = maxi(1, SchemasScript.safe_int(cur_step.get("required_count", 10), 10))
		_current_step_progress += 1
		if _current_step_progress >= required_m03:
			complete_current_step(cur_step_id)


func _on_boss_health_changed(
	boss_name: String,
	hp: float,
	max_hp: float,
	shield: float,
	max_shield: float,
	phase: int
) -> void:
	if _in_mission_transition > 0 or _spy_depth > 0:
		return
	var mission_id: StringName = get_current_mission_id()
	if mission_id == &"":
		return

	if _has_active_controller_for(mission_id):
		if _should_manual_dispatch_to_controller(_active_controller, &"boss_health_changed", &"on_boss_health_changed"):
			var spy_snap: Dictionary = _begin_delegation_spy()
			_invoke_controller_method(
				_active_controller,
				&"on_boss_health_changed",
				[boss_name, hp, max_hp, shield, max_shield, phase]
			)
			var spy_delta: Dictionary = _end_delegation_spy(spy_snap)
			if bool(spy_delta.get("emitted_completed", false)):
				_finalize_delegated_completion(mission_id, spy_delta)
		return

	if not is_finite(hp) or not is_finite(max_hp) or max_hp <= 0.0:
		return
	if not boss_name.is_empty():
		var upper_boss: String = boss_name.to_upper()
		if not upper_boss.contains("PETE") and not upper_boss.contains("WARDEN"):
			return

	var cur_step: Dictionary = get_current_step()
	var cur_step_id: StringName = SchemasScript.safe_string_name(cur_step.get("step_id", &""), &"", true)

	# M04 Step 2: dealing >= 35% hull damage (<= 65% HP remaining) triggers AURELIUS recall.
	if mission_id == SchemasScript.MISSION_M04 and cur_step_id == &"SURVIVE_SCHOOL_SPIRIT":
		if hp <= max_hp * 0.65:
			complete_current_step(&"SURVIVE_SCHOOL_SPIRIT")
		return

	# M06 Step 1: depleting PETE-OMEGA HP to 0 advances to DESCEND_INTO_NEXUS (disabling Curse).
	if mission_id == SchemasScript.MISSION_M06 and cur_step_id == &"DEFEAT_PETE_OMEGA":
		if hp <= 0.0:
			complete_current_step(&"DEFEAT_PETE_OMEGA")


func _on_hack_executed(target_node: Node3D, hack_action: StringName) -> void:
	if _in_mission_transition > 0 or _spy_depth > 0:
		return
	if active_side_activity_id != &"" and _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		if _should_manual_dispatch_to_controller(_freeroam_controller, &"hack_executed", &"on_hack_executed"):
			_invoke_controller_method(_freeroam_controller, &"on_hack_executed", [target_node, hack_action])

	var mission_id: StringName = get_current_mission_id()
	if mission_id == &"":
		return
	if _has_active_controller_for(mission_id):
		if _should_manual_dispatch_to_controller(_active_controller, &"hack_executed", &"on_hack_executed"):
			var spy_snap: Dictionary = _begin_delegation_spy()
			_invoke_controller_method(_active_controller, &"on_hack_executed", [target_node, hack_action])
			var spy_delta: Dictionary = _end_delegation_spy(spy_snap)
			if bool(spy_delta.get("emitted_completed", false)):
				_finalize_delegated_completion(mission_id, spy_delta)


func _on_external_mission_completed(completed_id: StringName, _reward_credits: int) -> void:
	if _in_mission_transition > 0 or _spy_depth > 0:
		return
	if not SchemasScript.ALL_MISSION_IDS.has(completed_id):
		return

	_in_mission_transition += 1
	_ensure_catalog()
	var spec: Dictionary = get_mission_spec(completed_id)
	_apply_mission_unlocks(completed_id, spec)

	var gs: GameStateScript = _game_state()
	if gs != null:
		if not gs.is_mission_completed(completed_id) or gs.current_mission_id == completed_id:
			gs.mark_mission_completed(completed_id)
	else:
		if not _fallback_completed.has(completed_id):
			_fallback_completed.append(completed_id)

	if _active_controller_mission_id == completed_id or _fallback_mission_id == completed_id:
		if _active_controller_mission_id == completed_id and _active_controller != null and is_instance_valid(_active_controller):
			_invoke_controller_method(_active_controller, &"mark_completed_externally", [])
		_clear_active_mission_internal(false)
		_fallback_mission_id = &""
		_fallback_step_index = 0

	refresh_coronas()
	_in_mission_transition = maxi(0, _in_mission_transition - 1)


func _on_player_health_changed(current: float, _maximum: float, _armor: float) -> void:
	if _in_mission_transition > 0 or _spy_depth > 0:
		return
	if not is_finite(current) or current > 0.0:
		return
	if get_current_mission_id() == &"" and _active_controller_mission_id == &"":
		return
	fail_mission("player_died")


# ==============================================================================
# World Binding, Mission Corona Registry & Advisor Landmark Discovery
# ==============================================================================

func register_world_context(
	world: Node3D,
	enemies_root: Node3D = null,
	player: Node3D = null
) -> void:
	_main_world = world if (world != null and is_instance_valid(world)) else null
	if enemies_root != null and is_instance_valid(enemies_root):
		_enemies_root = enemies_root
	if player != null and is_instance_valid(player):
		_player = player
	if _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		if _has_property(_freeroam_controller, &"world_root_override"):
			_freeroam_controller.set(&"world_root_override", _main_world)
	_sync_active_controller_world_ctx()


func register_main_world(world: Node3D) -> void:
	_main_world = world if (world != null and is_instance_valid(world)) else null
	if _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		if _has_property(_freeroam_controller, &"world_root_override"):
			_freeroam_controller.set(&"world_root_override", _main_world)
	_sync_active_controller_world_ctx()


func unregister_main_world(world: Node3D = null) -> void:
	if world != null and _main_world != null and world != _main_world:
		return
	stop_side_activity()
	cleanup_provost_spawns()
	_main_world = null
	_enemies_root = null
	_player = null
	if _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		if _has_property(_freeroam_controller, &"world_root_override"):
			_freeroam_controller.set(&"world_root_override", null)
	_sync_active_controller_world_ctx()


func set_enemies_root(node: Node3D) -> void:
	_enemies_root = node if (node != null and is_instance_valid(node)) else null
	_sync_active_controller_world_ctx()


func set_player(node: Node3D) -> void:
	_player = node if (node != null and is_instance_valid(node)) else null
	_sync_active_controller_world_ctx()


func cleanup_provost_spawns() -> void:
	if _freeroam_controller != null and is_instance_valid(_freeroam_controller):
		if _freeroam_controller.has_method(&"cleanup_provost_spawns"):
			_invoke_controller_method(_freeroam_controller, &"cleanup_provost_spawns", [])
		else:
			_invoke_controller_method(_freeroam_controller, &"reset", [])


func _build_controller_ctx(mission_id: StringName, spec: Dictionary) -> Dictionary:
	var ctx: Dictionary = {
		"managed_by_mission_manager": true,
		"mission_manager": self,
		"mission_id": mission_id,
		"spec": spec,
	}
	var world_ok: bool = _main_world != null and is_instance_valid(_main_world) and _main_world.is_inside_tree()
	var enemies_ok: bool = _enemies_root != null and is_instance_valid(_enemies_root) and _enemies_root.is_inside_tree()
	var player_ok: bool = _player != null and is_instance_valid(_player) and _player.is_inside_tree()
	if world_ok:
		ctx["world"] = _main_world
	if enemies_ok:
		ctx["spawn_parent"] = _enemies_root
		ctx["enemies_root"] = _enemies_root
	elif world_ok:
		ctx["spawn_parent"] = _main_world
	if player_ok:
		ctx["player"] = _player
	return ctx


func _sync_active_controller_world_ctx() -> void:
	if _active_controller == null or not is_instance_valid(_active_controller):
		return
	if not _has_property(_active_controller, &"_ctx"):
		return
	var raw_ctx: Variant = _active_controller.get(&"_ctx")
	if not (raw_ctx is Dictionary):
		return
	var ctx_dict: Dictionary = raw_ctx as Dictionary
	var world_ok: bool = _main_world != null and is_instance_valid(_main_world) and _main_world.is_inside_tree()
	var enemies_ok: bool = _enemies_root != null and is_instance_valid(_enemies_root) and _enemies_root.is_inside_tree()
	var player_ok: bool = _player != null and is_instance_valid(_player) and _player.is_inside_tree()
	if world_ok:
		ctx_dict["world"] = _main_world
	else:
		ctx_dict.erase("world")
	if enemies_ok:
		ctx_dict["spawn_parent"] = _enemies_root
		ctx_dict["enemies_root"] = _enemies_root
	elif world_ok:
		ctx_dict["spawn_parent"] = _main_world
		ctx_dict.erase("enemies_root")
	else:
		ctx_dict.erase("spawn_parent")
		ctx_dict.erase("enemies_root")
	if player_ok:
		ctx_dict["player"] = _player
	else:
		ctx_dict.erase("player")

	if (
		(world_ok or enemies_ok)
		and _is_controller_active(_active_controller)
		and _active_controller.has_method(&"on_world_context_ready")
	):
		_active_controller.call(&"on_world_context_ready", ctx_dict)


func register_corona(corona_node: Node3D) -> void:
	if corona_node == null or not is_instance_valid(corona_node):
		return
	if not _registered_coronas.has(corona_node):
		_registered_coronas.append(corona_node)
	refresh_coronas()


func unregister_corona(corona_node: Node3D) -> void:
	if corona_node == null:
		return
	_registered_coronas.erase(corona_node)


func register_mission_coronas(coronas: Array) -> void:
	for item: Variant in coronas:
		if is_instance_valid(item) and item is Node3D:
			var corona_node: Node3D = item as Node3D
			if not _registered_coronas.has(corona_node):
				_registered_coronas.append(corona_node)
	refresh_coronas()


func unregister_mission_coronas(coronas: Array) -> void:
	for item: Variant in coronas:
		if item != null:
			_registered_coronas.erase(item)


func refresh_coronas() -> void:
	var valid_coronas: Array[Node3D] = []
	var gs: GameStateScript = _game_state()
	var mission_active: bool = is_mission_active()
	var in_freeroam: bool = gs.is_freeroam if gs != null else false
	var side_unlocked: bool = in_freeroam or (
		bool(gs.get_mission_flag("side_activities_unlocked", false)) if gs != null else false
	)

	for corona: Node3D in _registered_coronas:
		if corona == null or not is_instance_valid(corona):
			continue
		valid_coronas.append(corona)
		var is_side_op: bool = bool(corona.get(&"is_side_op")) if _has_property(corona, &"is_side_op") else false
		var corona_mid: StringName = (
			SchemasScript.safe_string_name(corona.get(&"mission_id"), &"", true)
			if _has_property(corona, &"mission_id")
			else &""
		)
		var should_active: bool = false
		if is_side_op:
			should_active = side_unlocked and not mission_active and active_side_activity_id == &""
		elif corona_mid != &"":
			if in_freeroam:
				should_active = not mission_active
			else:
				should_active = (
					not mission_active
					and not is_mission_completed(corona_mid)
					and is_mission_unlocked(corona_mid)
				)
		if corona.has_method(&"set_corona_active"):
			corona.call(&"set_corona_active", should_active)

	_registered_coronas = valid_coronas


func notify_landmark_discovered(landmark_id: StringName) -> bool:
	if landmark_id == &"":
		return false
	var witt: Node = _witt_advisor()
	if witt != null and witt.has_method(&"trigger_cue"):
		var triggered: Variant = witt.call(&"trigger_cue", SchemasScript.WITT_CUE_LANDMARK_TIP, false)
		return bool(triggered)
	return false


# ==============================================================================
# Public Query API (Preserved Wave 1 + SCOPE.md §4 + E2E Contracts)
# ==============================================================================

func has_mission(mission_id: StringName) -> bool:
	return SchemasScript.ALL_MISSION_IDS.has(mission_id)


func is_mission_unlocked(mission_id: StringName) -> bool:
	if not SchemasScript.ALL_MISSION_IDS.has(mission_id):
		return false
	var gs: GameStateScript = _game_state()
	if gs != null and gs.is_freeroam:
		return true
	var prereq: StringName = _get_prerequisite_mission_id(mission_id)
	if prereq == &"":
		return true
	return is_mission_completed(prereq)


func get_mission_spec(mission_id: StringName) -> Dictionary:
	_ensure_catalog()
	if _catalog_script != null and _catalog_script.has_method(&"get_mission_spec"):
		var res: Variant = _catalog_script.call(&"get_mission_spec", mission_id)
		if res is Dictionary:
			return res as Dictionary
	return {}


func get_mission(mission_id: StringName) -> Dictionary:
	return get_mission_spec(mission_id)


func get_mission_steps(mission_id: StringName) -> Array[Dictionary]:
	_ensure_catalog()
	var out: Array[Dictionary] = []
	if _catalog_script != null and _catalog_script.has_method(&"get_mission_steps"):
		var res: Variant = _catalog_script.call(&"get_mission_steps", mission_id)
		if res is Array:
			var arr: Array = res
			for item: Variant in arr:
				if item is Dictionary:
					out.append(item as Dictionary)
	return out


func get_mission_step_specs(mission_id: StringName) -> Array[SchemasScript.MissionStepSpec]:
	var out: Array[SchemasScript.MissionStepSpec] = []
	var steps: Array[Dictionary] = get_mission_steps(mission_id)
	for step_dict: Dictionary in steps:
		out.append(SchemasScript.MissionStepSpec.from_dict(step_dict))
	return out


func get_current_step() -> Dictionary:
	var mission_id: StringName = get_current_mission_id()
	if mission_id == &"":
		return {}
	var steps: Array[Dictionary] = get_mission_steps(mission_id)
	var idx: int = get_current_objective_index()
	if idx >= 0 and idx < steps.size():
		return steps[idx]
	return {}


func get_next_campaign_mission_info() -> Dictionary:
	_ensure_catalog()
	var gs: GameStateScript = _game_state()
	if gs != null and gs.is_freeroam:
		return {}
	for i: int in range(SchemasScript.ALL_MISSION_IDS.size()):
		var mid: StringName = SchemasScript.ALL_MISSION_IDS[i]
		if is_mission_completed(mid):
			continue
		if not is_mission_unlocked(mid):
			continue
		return _build_campaign_mission_guidance_info(mid, i + 1)
	return {}


func get_active_mission_step_info() -> Dictionary:
	_ensure_catalog()
	var mission_id: StringName = get_current_mission_id()
	if mission_id == &"":
		return {}
	var spec: Dictionary = get_mission_spec(mission_id)
	var steps: Array[Dictionary] = get_mission_steps(mission_id)
	var step_idx: int = get_current_objective_index()
	var cat_step: Dictionary = steps[step_idx] if (step_idx >= 0 and step_idx < steps.size()) else {}

	var ctrl_step: Dictionary = {}
	if _has_active_controller_for(mission_id) and _active_controller.has_method(&"get_current_step"):
		var raw_ctrl_step: Variant = _active_controller.call(&"get_current_step")
		if raw_ctrl_step is Dictionary:
			ctrl_step = raw_ctrl_step as Dictionary

	var step_id: StringName = SchemasScript.safe_string_name(
		ctrl_step.get("step_id", cat_step.get("step_id", &"")),
		&"",
		true
	)
	var objective_text: String = SchemasScript.safe_str(
		ctrl_step.get("objective_text", ctrl_step.get("prompt", cat_step.get("prompt", ""))),
		""
	)
	if objective_text.is_empty():
		objective_text = SchemasScript.safe_str(cat_step.get("prompt", ""), "")

	var wp: Vector3 = Vector3.ZERO
	var has_wp: bool = false
	for wp_key: String in ["waypoint", "target_pos"]:
		if ctrl_step.has(wp_key) and ctrl_step[wp_key] is Vector3 and (ctrl_step[wp_key] as Vector3).is_finite():
			wp = ctrl_step[wp_key] as Vector3
			has_wp = true
			break
	if not has_wp:
		wp = _sanitize_waypoint(
			SchemasScript.array_to_vec3(cat_step.get("target_pos", Vector3.ZERO), Vector3.ZERO),
			Vector3.ZERO
		)

	var mission_num: int = SchemasScript.ALL_MISSION_IDS.find(mission_id) + 1
	var act_num: int = _resolve_mission_act(mission_id, spec)
	var title: String = SchemasScript.safe_str(spec.get("title", String(mission_id)), String(mission_id))
	var requires_underground: bool = (
		wp.y < -5.0
		or (mission_id == SchemasScript.MISSION_M06 and step_id == &"FINAL_SUBMISSION")
	)

	return {
		"mission_id": mission_id,
		"title": title,
		"step_index": step_idx,
		"step_count": steps.size(),
		"step_id": step_id,
		"objective_text": objective_text,
		"waypoint": wp,
		"requires_underground": requires_underground,
		"act": act_num,
		"mission_num": maxi(1, mission_num),
	}


func _resolve_mission_act(mission_id: StringName, spec: Dictionary) -> int:
	if spec.has("act"):
		var raw_act: Variant = spec.get("act")
		if raw_act is int and int(raw_act) > 0:
			return int(raw_act)
	match mission_id:
		SchemasScript.MISSION_M01, SchemasScript.MISSION_M02:
			return 1
		SchemasScript.MISSION_M03, SchemasScript.MISSION_M04, SchemasScript.MISSION_M05:
			return 2
		SchemasScript.MISSION_M06:
			return 3
		_:
			return 1


func _build_campaign_mission_guidance_info(mission_id: StringName, mission_num: int) -> Dictionary:
	var spec: Dictionary = get_mission_spec(mission_id)
	var title: String = SchemasScript.safe_str(spec.get("title", String(mission_id)), String(mission_id))
	var act_num: int = _resolve_mission_act(mission_id, spec)
	var pos: Vector3 = _sanitize_waypoint(
		SchemasScript.array_to_vec3(spec.get("corona_pos", Vector3.ZERO), Vector3.ZERO),
		Vector3.ZERO
	)
	var requires_ug: bool = pos.y < -5.0
	var giver_name: String = "Resistance Contact"
	var prompt: String = "Begin %s" % title

	match mission_id:
		SchemasScript.MISSION_M01:
			pos = SchemasScript.POS_BHEE_SPAWN
			requires_ug = false
			giver_name = "BHEE Lab TA · Faraday Workbench"
			prompt = "Equip the BoilerBreaker & 2k1 Coil-Nailer at BHEE-007B"
		SchemasScript.MISSION_M02:
			pos = Vector3(205.0, 0.0, 215.0)
			requires_ug = false
			giver_name = "Sable · 99.9 FM"
			prompt = "Meet Sable at PMU North Plaza to hijack a PUPD Interceptor EV"
		SchemasScript.MISSION_M03:
			pos = SchemasScript.POS_JUNCTION_4B
			requires_ug = true
			giver_name = "Dr. Elena Vance"
			prompt = "Meet Dr. Vance in Junction 4B Steam Hub for the WALC archive heist"
		SchemasScript.MISSION_M04:
			pos = Vector3(65.0, 0.0, -135.0)
			requires_ug = false
			giver_name = "Torque Kowski"
			prompt = "Rendezvous near Engineering Mall to sabotage the Cryo-Basin"
		SchemasScript.MISSION_M05:
			pos = Vector3(-205.0, 0.0, -45.0)
			requires_ug = false
			giver_name = "Torque Kowski"
			prompt = "Stage outside Lawson CS for the Zero-Day exploit & Locomotive-VII heist"
		SchemasScript.MISSION_M06:
			pos = SchemasScript.POS_HELLO_WALK_START
			requires_ug = false
			giver_name = "Dr. Elena Vance"
			prompt = "Advance up Hello Walk to shatter the Bell Tower shield & breach Anvil-X"

	return {
		"mission_id": mission_id,
		"title": title,
		"act": act_num,
		"mission_num": mission_num,
		"position": pos,
		"requires_underground": requires_ug,
		"giver_name": giver_name,
		"prompt": prompt,
	}


func get_mission_catalog() -> Object:
	_ensure_catalog()
	return _catalog_instance


func get_active_mission_controller() -> Object:
	return _active_controller


func get_freeroam_controller() -> Object:
	return _get_or_create_freeroam_controller()


func get_current_mission_id() -> StringName:
	var gs: GameStateScript = _game_state()
	if gs != null:
		return gs.current_mission_id
	return _fallback_mission_id


func get_active_mission_id() -> StringName:
	return get_current_mission_id()


func get_current_objective_index() -> int:
	var gs: GameStateScript = _game_state()
	if gs != null:
		return gs.current_objective_index
	return _fallback_step_index


func get_active_step_index() -> int:
	return get_current_objective_index()


func get_completed_missions() -> Array[StringName]:
	var out: Array[StringName] = []
	var gs: GameStateScript = _game_state()
	if gs != null:
		out.assign(gs.completed_missions)
	else:
		out.assign(_fallback_completed)
	return out


func is_mission_completed(mission_id: StringName) -> bool:
	var gs: GameStateScript = _game_state()
	if gs != null:
		return gs.is_mission_completed(mission_id)
	return _fallback_completed.has(mission_id)


func is_mission_active() -> bool:
	return get_current_mission_id() != &""


func get_all_mission_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(SchemasScript.ALL_MISSION_IDS)
	return out


func get_all_side_activity_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(SchemasScript.ALL_SIDE_ACTIVITY_IDS)
	return out


func get_active_side_activity_id() -> StringName:
	return active_side_activity_id


func get_last_fail_reason() -> String:
	return _last_fail_reason


# ==============================================================================
# Private Catalog, Sync & Step Resolution Helpers
# ==============================================================================

func _sanitize_waypoint(wp: Vector3, fallback_wp: Vector3 = Vector3.ZERO) -> Vector3:
	if wp.is_finite():
		return wp
	if fallback_wp.is_finite():
		return fallback_wp
	return Vector3.ZERO


func _reset_step_progress_counters() -> void:
	_current_step_progress = 0
	_standalone_m02_stalker_kills = 0
	_standalone_m02_drone_kills = 0


func _is_controller_active(ctrl: Object) -> bool:
	if ctrl == null or not is_instance_valid(ctrl):
		return false
	if ctrl.has_method(&"is_active"):
		return bool(ctrl.call(&"is_active"))
	return true


func _is_controller_completed(ctrl: Object) -> bool:
	if ctrl == null or not is_instance_valid(ctrl):
		return false
	if ctrl.has_method(&"is_completed"):
		return bool(ctrl.call(&"is_completed"))
	return false


func _extract_controller_fail_reason(ctrl: Object) -> String:
	if ctrl == null or not is_instance_valid(ctrl):
		return ""
	if ctrl.has_method(&"get_last_fail_reason"):
		var method_var: Variant = ctrl.call(&"get_last_fail_reason")
		if method_var != null:
			var method_reason: String = String(method_var).strip_edges()
			if not method_reason.is_empty():
				return method_reason
	if _has_property(ctrl, &"last_fail_reason"):
		var prop_var: Variant = ctrl.get(&"last_fail_reason")
		if prop_var != null:
			var prop_reason: String = String(prop_var).strip_edges()
			if not prop_reason.is_empty():
				return prop_reason
	return ""


func _reconcile_detached_failed_controller() -> bool:
	if _active_controller == null:
		return false
	if not is_instance_valid(_active_controller):
		if get_current_mission_id() == &"":
			_active_controller = null
			_active_controller_mission_id = &""
			_fallback_mission_id = &""
			_fallback_step_index = 0
			_reset_step_progress_counters()
			refresh_coronas()
			return true
		return false
	if (
		not _is_controller_active(_active_controller)
		and not _is_controller_completed(_active_controller)
	):
		var cur_mid: StringName = get_current_mission_id()
		var fail_reason: String = _extract_controller_fail_reason(_active_controller)
		if cur_mid == &"":
			if not fail_reason.is_empty():
				_last_fail_reason = fail_reason
			_active_controller = null
			_active_controller_mission_id = &""
			_fallback_mission_id = &""
			_fallback_step_index = 0
			_reset_step_progress_counters()
			refresh_coronas()
			return true
		if cur_mid == _active_controller_mission_id and _active_controller_mission_id != &"":
			fail_mission(fail_reason if not fail_reason.is_empty() else "mission_failed")
			return true
	return false


func _has_active_controller_for(mission_id: StringName) -> bool:
	return (
		mission_id != &""
		and _active_controller != null
		and is_instance_valid(_active_controller)
		and _active_controller_mission_id == mission_id
		and _is_controller_active(_active_controller)
	)


func _get_controller_step_index(ctrl: Object, fallback: int) -> int:
	if ctrl == null or not is_instance_valid(ctrl):
		return fallback
	var res: Dictionary = _invoke_controller_method(ctrl, &"get_current_step_index", [])
	if bool(res.get("called", false)) and res.get("result", null) is int:
		return int(res.get("result", fallback))
	return fallback


func _is_object_connected_to_signal(bus: Object, sig_name: StringName, target_obj: Object) -> bool:
	if bus == null or target_obj == null or not is_instance_valid(bus) or not is_instance_valid(target_obj):
		return false
	if not bus.has_signal(sig_name):
		return false
	var connections: Array[Dictionary] = bus.get_signal_connection_list(sig_name)
	for conn: Dictionary in connections:
		var cb_var: Variant = conn.get("callable", Callable())
		if cb_var is Callable:
			var cb: Callable = cb_var as Callable
			if cb.get_object() == target_obj:
				return true
	return false


func _should_manual_dispatch_to_controller(
	ctrl: Object,
	sig_name: StringName,
	method_name: StringName
) -> bool:
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.has_method(method_name):
		return false
	# M04..M06 explicitly skip their own EventBus callbacks when _is_delegated_by_mission_manager() is true.
	if ctrl.has_method(&"_is_delegated_by_mission_manager"):
		return bool(ctrl.call(&"_is_delegated_by_mission_manager"))
	# Otherwise avoid double-dispatch if the controller is already directly subscribed to EventBus.
	var bus: EventBusScript = _event_bus()
	if bus != null and _is_object_connected_to_signal(bus, sig_name, ctrl):
		return false
	return true


func _is_recognized_mission_event(
	mission_id: StringName,
	cur_step: Dictionary,
	raw_event: String
) -> bool:
	var lower: String = raw_event.strip_edges().to_lower()
	if lower.is_empty():
		return false
	if not _has_active_controller_for(mission_id):
		var comp_type_lower: String = String(cur_step.get("completion_type", &"")).strip_edges().to_lower()
		return not comp_type_lower.is_empty() and lower == comp_type_lower

	match mission_id:
		SchemasScript.MISSION_M01:
			return lower in [
				"equip", "workbench", "workbench_equipped", "boilerbreaker", "pick_up_rig", "faraday_workbench",
				"hack_executed", "door_breached", "door_unlocked", "boilerkey_door", "hack_short_circuit", "faraday_override",
				"enemy_eliminated", "star_stalker_eliminated", "courtyard_kill", "enemy_star_stalker",
				"callbox_hacked", "bluelight_hacked", "heat_wiped", "heat_cleared", "blue_light_callbox",
				"garage_opened", "knoy_garage", "motor_pool_reached", "knoy_bay",
			]
		SchemasScript.MISSION_M02:
			return lower in [
				"splice_repeater", "repeater_spliced", "sable_repeater_hacked", "terminal_hacked", "sable_roost", "pmu_spire", "launch_radio",
				"zipline_complete", "stewart_plaza", "vehicle_commandeered", "veh_spin_scooter", "veh_turbo_gator",
				"enemy_eliminated", "checkpoint_kill", "enemy_star_stalker",
				"enemy_valkyrie_drone", "valkyrie_drone_eliminated",
				"veh_pupd_interceptor", "vehicle_entered", "interceptor_entered", "interceptor_hijacked",
				"roadblock_smashed", "garage_opened", "knoy_garage", "interceptor_delivered", "evasion_complete",
			]
		SchemasScript.MISSION_M03:
			return lower in [
				"hatch_walc", "stealth_entry", "basement_stacks", "walc_portico", "portico",
				"front_portico", "walc_entered", "tunnel_traversed",
				"acoustic_box", "acoustic_box_stealth", "acoustic_relay", "acoustic_relay_stealth",
				"hack_optic_blind", "acoustic_box_loud", "acoustic_relay_loud", "hack_short_circuit",
				"acoustic_alarm", "download_complete", "weights_downloaded",
				"junction_4b", "steam_hatch", "tunnels_reached", "exfil_complete",
			]
		SchemasScript.MISSION_M04:
			return lower in [
				"valkyrie_destroyed", "drone_destroyed", "pylon_planted", "thermite_planted", "ln2_valve_vented",
			]
		SchemasScript.MISSION_M05:
			return lower in [
				"shunt_attached", "barricade_rammed", "garage_reached", "garage_opened",
			]
		SchemasScript.MISSION_M06:
			return lower in [
				"coupler_destroyed", "boss_defeated", "pete_defeated", "tunnel_traversed", "nexus_entered",
			]
	return false


func _set_current_step_index_raw(step_idx: int) -> void:
	var safe_idx: int = maxi(0, step_idx)
	_fallback_step_index = safe_idx
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.current_objective_index = safe_idx


func _resolve_step_index(steps: Array[Dictionary], step_id_or_index: Variant) -> int:
	if step_id_or_index is int:
		var idx: int = int(step_id_or_index)
		return idx if idx >= 0 else -1
	if step_id_or_index is StringName or step_id_or_index is String:
		var target_upper: String = String(step_id_or_index).strip_edges().to_upper()
		if target_upper.is_empty():
			return -1
		for i: int in range(steps.size()):
			var sid: String = String(steps[i].get("step_id", "")).strip_edges().to_upper()
			if sid == target_upper:
				return i
	return -1


func _get_prerequisite_mission_id(mission_id: StringName) -> StringName:
	_ensure_catalog()
	if _catalog_script != null and _catalog_script.has_method(&"get_prerequisite_mission_id"):
		var res: Variant = _catalog_script.call(&"get_prerequisite_mission_id", mission_id)
		return SchemasScript.safe_string_name(res, &"", true)
	var idx: int = SchemasScript.ALL_MISSION_IDS.find(mission_id)
	if idx > 0:
		return SchemasScript.ALL_MISSION_IDS[idx - 1]
	return &""


func _get_mission_controller_path(mission_id: StringName) -> String:
	_ensure_catalog()
	if _catalog_script != null and _catalog_script.has_method(&"get_mission_controller_path"):
		var res: Variant = _catalog_script.call(&"get_mission_controller_path", mission_id)
		return SchemasScript.safe_str(res, "")
	return ""


func _get_side_activity_spec(activity_id: StringName) -> Dictionary:
	_ensure_catalog()
	if _catalog_script != null and _catalog_script.has_method(&"get_side_activity_spec"):
		var res: Variant = _catalog_script.call(&"get_side_activity_spec", activity_id)
		if res is Dictionary:
			return res as Dictionary
	return {}


func _get_pa_broadcast(broadcast_id: StringName) -> Dictionary:
	_ensure_catalog()
	if _catalog_script != null and _catalog_script.has_method(&"get_pa_broadcast"):
		var res: Variant = _catalog_script.call(&"get_pa_broadcast", broadcast_id)
		if res is Dictionary:
			return res as Dictionary
	return {}


func _get_ending_spec(ending_id: StringName) -> Dictionary:
	_ensure_catalog()
	if _catalog_script != null and _catalog_script.has_method(&"get_ending_spec"):
		var res: Variant = _catalog_script.call(&"get_ending_spec", ending_id)
		if res is Dictionary:
			return res as Dictionary
	return {}


func _get_radio_lines() -> Array[Dictionary]:
	_ensure_catalog()
	var out: Array[Dictionary] = []
	if _catalog_script != null and _catalog_script.has_method(&"get_radio_lines"):
		var res: Variant = _catalog_script.call(&"get_radio_lines")
		if res is Array:
			var arr: Array = res
			for item: Variant in arr:
				if item is Dictionary:
					out.append(item as Dictionary)
	return out


func _get_sable_radio_line_text(context: StringName, index: int) -> String:
	_ensure_catalog()
	if _catalog_script != null and _catalog_script.has_method(&"get_radio_line_for_context"):
		var res: Variant = _catalog_script.call(&"get_radio_line_for_context", context, index)
		if res is Dictionary:
			var entry: Dictionary = res as Dictionary
			var text_val: String = SchemasScript.safe_str(entry.get("text", ""), "")
			if not text_val.is_empty():
				return text_val
	return "Goooood morning, detainees, dropouts, and my favorite unindexed null-pointer tearing down Third Street in a stolen golf cart!"


func _get_provost_powers() -> Array[Dictionary]:
	_ensure_catalog()
	var out: Array[Dictionary] = []
	if _catalog_script != null and _catalog_script.has_method(&"get_provost_powers"):
		var res: Variant = _catalog_script.call(&"get_provost_powers")
		if res is Array:
			var arr: Array = res
			for item: Variant in arr:
				if item is Dictionary:
					out.append(item as Dictionary)
	return out


func _normalize_provost_command_id(cmd_id: StringName) -> StringName:
	var raw_lower: String = String(cmd_id).strip_edges().to_lower()
	if raw_lower.is_empty():
		return &""
	var powers: Array[Dictionary] = _get_provost_powers()
	for power: Dictionary in powers:
		var pid: StringName = SchemasScript.safe_string_name(power.get("id", &""), &"", true)
		if String(pid).to_lower() == raw_lower:
			return pid
		var aliases_var: Variant = power.get("aliases", [])
		if aliases_var is Array:
			var aliases_arr: Array = aliases_var
			for alias_var: Variant in aliases_arr:
				if String(alias_var).strip_edges().to_lower() == raw_lower:
					return pid
	return &""


func _get_provost_power_spec(canonical_id: StringName) -> Dictionary:
	var powers: Array[Dictionary] = _get_provost_powers()
	for power: Dictionary in powers:
		var pid: StringName = SchemasScript.safe_string_name(power.get("id", &""), &"", true)
		if pid == canonical_id:
			return power
	return {}
