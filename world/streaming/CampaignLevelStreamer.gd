class_name CampaignLevelStreamer
extends Node
## Zero-Loading-Screen 12-Chapter Story Campaign Level Streamer & Instant Checkpoint Controller.
## Orchestrates synchronous stage unmount/mount inside ActiveStageSlot, Jolt-safe player teleports,
## progressive arsenal/wetness/GameState synchronization, SaveManager persistence, and <15 ms resets.

const CampaignCatalogScript = preload("res://levels/CampaignCatalog.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const _STAGE_BASE_SCRIPT_PATH: String = "res://levels/CampaignStageBase.gd"
const _AIRLOCK_SCRIPT_PATH: String = "res://entities/puzzles/LevelAirlockElevator.gd"

const _FALLBACK_CHAMBER_WIDTH_M: float = 14.0
const _FALLBACK_CHAMBER_HEIGHT_M: float = 4.6
const _FALLBACK_CHAMBER_DEPTH_M: float = 16.0
const _FALLBACK_CHAMBER_CENTER_Z: float = -1.0
const _FALLBACK_WALL_THICKNESS_M: float = 0.4
const _FALLBACK_SPAWN_POS: Vector3 = Vector3(0.0, 0.1, 4.5)
const _FALLBACK_AIRLOCK_POS: Vector3 = Vector3(0.0, 0.0, -6.5)
const _DEFAULT_HEAD_HEIGHT_M: float = 1.68

signal stage_loaded(level_id: StringName, level_index: int, stage_node: Node3D)
signal stage_transition_started(from_level_id: StringName, to_level_id: StringName)
signal checkpoint_restored(level_id: StringName, checkpoint_id: StringName)
signal campaign_completed(final_level_id: StringName)

var _world: Node3D = null
var _stage_slot: Node3D = null
var _player: Node3D = null
var _enemies_root: Node3D = null
var _vehicles_root: Node3D = null
var _projectile_mgr: Node = null
var _cutscene_dir: Node = null
var _beacon: Node3D = null

var _active_stage: Node3D = null
var _current_level_id: StringName = &""
var _current_level_index: int = 0
var _current_level_spec: Dictionary = {}

var _active_checkpoint_id: StringName = &""
var _active_checkpoint_transform: Transform3D = Transform3D(Basis.IDENTITY, _FALLBACK_SPAWN_POS)

var _stage_elapsed_sec: float = 0.0
var _stage_start_ticks_usec: int = 0
var _objective_step_counter: int = 0

var _is_loading_level: bool = false
var _transition_in_progress: bool = false
var _is_resetting_checkpoint: bool = false
var _completed_stage_instance_id: int = 0

var _event_bus_ref: WeakRef = null
var _stage_signal_bindings: Array[Dictionary] = []


func _ready() -> void:
	_connect_event_bus()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if is_instance_valid(_active_stage) and _active_stage is Node3D:
		_stage_elapsed_sec += minf(delta, 0.25)


func _exit_tree() -> void:
	_disconnect_event_bus()
	_disconnect_stage_signals()
	_world = null
	_stage_slot = null
	_player = null
	_enemies_root = null
	_vehicles_root = null
	_projectile_mgr = null
	_cutscene_dir = null
	_beacon = null
	_active_stage = null
	_current_level_spec.clear()


# ==============================================================================
# Public API — Exact Campaign Streaming & Instant Checkpoint Contract
# ==============================================================================

func setup_references(
	world: Node3D,
	stage_slot: Node3D,
	player: Node3D,
	enemies_root: Node3D,
	vehicles_root: Node3D,
	projectile_mgr: Node = null,
	cutscene_dir: Node = null,
	beacon: Node3D = null
) -> void:
	_world = world if (is_instance_valid(world) and world is Node3D) else null
	_stage_slot = stage_slot if (is_instance_valid(stage_slot) and stage_slot is Node3D) else null
	_player = player if (is_instance_valid(player) and player is Node3D) else null
	_enemies_root = enemies_root if (is_instance_valid(enemies_root) and enemies_root is Node3D) else null
	_vehicles_root = vehicles_root if (is_instance_valid(vehicles_root) and vehicles_root is Node3D) else null
	_projectile_mgr = projectile_mgr if (is_instance_valid(projectile_mgr) and projectile_mgr is Node) else null
	_cutscene_dir = cutscene_dir if (is_instance_valid(cutscene_dir) and cutscene_dir is Node) else null
	_beacon = beacon if (is_instance_valid(beacon) and beacon is Node3D) else null
	_connect_event_bus()


func load_level(level_id_or_index: Variant, checkpoint_id: StringName = &"") -> Node3D:
	_is_loading_level = true
	_connect_event_bus()

	# 1. Pre-unmount cleanup: disconnect stage signals, detach player, clear pools & slot.
	_disconnect_stage_signals()
	_detach_player_from_props_and_vehicles()
	_clear_container_children(_enemies_root)
	_clear_container_children(_vehicles_root)
	_clear_projectiles()

	_active_stage = null
	var slot: Node3D = _ensure_stage_slot()
	_clear_container_children(slot)

	# 2. Resolve catalog spec & sync GameState, progressive loadout, wetness & SaveManager.
	var spec: Dictionary = CampaignCatalogScript.get_level_spec(level_id_or_index)
	var idx: int = int(spec["index"])
	var lid: StringName = spec["id"] as StringName

	_current_level_index = idx
	_current_level_id = lid
	_current_level_spec = spec
	_stage_elapsed_sec = 0.0
	_stage_start_ticks_usec = Time.get_ticks_usec()
	_objective_step_counter = 0
	_completed_stage_instance_id = 0

	_sync_game_state_and_wetness_for_level(spec, idx, lid)
	_save_campaign_progress_if_available()

	# 3. Instantiate target stage script (or graceful playable fallback chamber).
	var stage: Node3D = _instantiate_stage_or_fallback(spec, idx, lid)
	_configure_stage_metadata(stage, spec, idx, lid)

	slot.add_child(stage)
	_active_stage = stage
	_sync_fallback_stage_jolt_bodies(stage)

	# 4. Wire stage & exit airlock signals.
	_connect_stage_signals(stage)

	# 5. Resolve initial spawn/checkpoint & Jolt-safe player teleport.
	var spawn_xform: Transform3D = _resolve_stage_spawn_transform(stage, checkpoint_id)
	_active_checkpoint_id = checkpoint_id if checkpoint_id != &"" else &"stage_start"
	_active_checkpoint_transform = spawn_xform

	_sync_player_vitals_and_status_from_game_state()
	_teleport_player_jolt_safe(spawn_xform)

	# 6. Post-mount stage activation & narrative hooks.
	var resolved_player: Node3D = _resolve_player()
	if stage.has_method(&"on_stage_activated"):
		_call_with_compatible_arity(stage, &"on_stage_activated", [resolved_player])

	# Re-verify exit airlock connection in case on_stage_activated constructed it.
	_connect_exit_airlock_if_present(stage)
	_open_stage_entry_airlock_if_present(stage)
	_sync_beacon_for_stage(spec)

	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node and bus.has_signal(&"mission_started"):
		var mission_title: String = "%s · %s" % [
			str(spec.get("code", String(lid))),
			str(spec.get("title", "")),
		]
		var mission_summary: String = str(spec.get("summary", ""))
		bus.emit_signal(&"mission_started", lid, mission_title, mission_summary)

	var intro_cs: StringName = SchemasScript.safe_string_name(
		spec.get("intro_cutscene_id", &""),
		&"",
		true
	)
	if (
		intro_cs != &""
		and is_instance_valid(_cutscene_dir)
		and _cutscene_dir is Node
		and _cutscene_dir.has_method(&"handle_mission_cutscene_cue")
	):
		_cutscene_dir.call(&"handle_mission_cutscene_cue", intro_cs)

	_is_loading_level = false
	stage_loaded.emit(lid, idx, stage)
	return stage


func transition_to_level(next_level_id: StringName) -> Node3D:
	if _transition_in_progress:
		return _active_stage if (is_instance_valid(_active_stage) and _active_stage is Node3D) else null

	_transition_in_progress = true
	var from_id: StringName = _current_level_id
	var from_idx: int = _current_level_index
	var elapsed_sec: float = get_stage_elapsed_sec()

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node and from_id != &"":
		_invoke_record_campaign_level_clear(gs, from_id, from_idx, elapsed_sec)

	if from_id != &"":
		var cur_spec: Dictionary = (
			_current_level_spec
			if not _current_level_spec.is_empty()
			else CampaignCatalogScript.get_level_spec(from_id)
		)
		var outro_cs: StringName = SchemasScript.safe_string_name(
			cur_spec.get("outro_cutscene_id", &""),
			&"",
			true
		)
		if (
			outro_cs != &""
			and is_instance_valid(_cutscene_dir)
			and _cutscene_dir is Node
			and _cutscene_dir.has_method(&"handle_mission_cutscene_cue")
		):
			_cutscene_dir.call(&"handle_mission_cutscene_cue", outro_cs)

	if next_level_id == &"":
		_save_campaign_progress_if_available()
		_transition_in_progress = false
		campaign_completed.emit(from_id)
		return null

	stage_transition_started.emit(from_id, next_level_id)
	var loaded_stage: Node3D = load_level(next_level_id)
	_transition_in_progress = false
	return loaded_stage


func restart_checkpoint() -> bool:
	if _is_resetting_checkpoint:
		return false
	if not (is_instance_valid(_active_stage) and _active_stage is Node3D):
		return false

	_is_resetting_checkpoint = true

	_detach_player_from_props_and_vehicles()

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		var max_hp_val: float = maxf(1.0, SchemasScript.safe_float(gs.get(&"max_hp"), 100.0))
		var max_armor_val: float = maxf(0.0, SchemasScript.safe_float(gs.get(&"max_armor"), 100.0))
		var cur_armor_val: float = clampf(
			SchemasScript.safe_float(gs.get(&"armor"), 0.0),
			0.0,
			max_armor_val
		)
		var restored_armor: float = maxf(cur_armor_val, minf(50.0, max_armor_val))
		if gs.has_method(&"set_health"):
			gs.call(&"set_health", max_hp_val, restored_armor)
		else:
			if "hp" in gs:
				gs.set(&"hp", max_hp_val)
			if "armor" in gs:
				gs.set(&"armor", restored_armor)

		var max_ram_val: float = maxf(1.0, SchemasScript.safe_float(gs.get(&"max_cyber_ram"), 8.0))
		if gs.has_method(&"set_cyber_ram"):
			gs.call(&"set_cyber_ram", max_ram_val)
		elif "cyber_ram" in gs:
			gs.set(&"cyber_ram", max_ram_val)

	var p: Node3D = _resolve_player()
	if is_instance_valid(p) and p is Node3D:
		if "_emp_timer" in p:
			p.set(&"_emp_timer", 0.0)
		if "_cryo_stacks" in p:
			p.set(&"_cryo_stacks", 0.0)
		if "_cryo_decay_delay" in p:
			p.set(&"_cryo_decay_delay", 0.0)
		if p.has_method(&"clear_status_effects"):
			p.call(&"clear_status_effects")

		if is_instance_valid(gs) and gs is Node:
			if "_local_hp" in p:
				p.set(&"_local_hp", SchemasScript.safe_float(gs.get(&"hp"), 100.0))
			if "_local_armor" in p:
				p.set(&"_local_armor", SchemasScript.safe_float(gs.get(&"armor"), 50.0))
		else:
			var local_max_hp: float = (
				SchemasScript.safe_float(p.get(&"_local_max_hp"), 100.0)
				if ("_local_max_hp" in p)
				else 100.0
			)
			var local_max_armor: float = (
				SchemasScript.safe_float(p.get(&"_local_max_armor"), 100.0)
				if ("_local_max_armor" in p)
				else 100.0
			)
			var cur_local_armor: float = (
				SchemasScript.safe_float(p.get(&"_local_armor"), 0.0)
				if ("_local_armor" in p)
				else 0.0
			)
			var next_local_armor: float = maxf(cur_local_armor, minf(50.0, local_max_armor))
			if "_local_hp" in p:
				p.set(&"_local_hp", local_max_hp)
			if "_local_armor" in p:
				p.set(&"_local_armor", next_local_armor)
			var bus_fb: Node = _get_autoload(&"EventBus")
			if is_instance_valid(bus_fb) and bus_fb is Node and bus_fb.has_signal(&"player_health_changed"):
				bus_fb.emit_signal(&"player_health_changed", local_max_hp, local_max_hp, next_local_armor)

	_teleport_player_jolt_safe(_active_checkpoint_transform)

	if (
		is_instance_valid(_active_stage)
		and _active_stage is Node3D
		and (
			_active_checkpoint_id == &""
			or _active_checkpoint_id == &"spawn"
			or _active_checkpoint_id == &"stage_start"
		)
		and _active_stage.has_method(&"reset_displaced_cubes_for_checkpoint")
	):
		_active_stage.call(&"reset_displaced_cubes_for_checkpoint", _active_checkpoint_id)

	if (
		is_instance_valid(_active_stage)
		and _active_stage is Node3D
		and _active_stage.has_method(&"on_checkpoint_restored")
	):
		_call_with_compatible_arity(_active_stage, &"on_checkpoint_restored", [_active_checkpoint_id, p])

	var restored_lid: StringName = _current_level_id
	var restored_cp_id: StringName = _active_checkpoint_id if _active_checkpoint_id != &"" else &"stage_start"
	_is_resetting_checkpoint = false
	checkpoint_restored.emit(restored_lid, restored_cp_id)
	return true


func reset_to_checkpoint() -> bool:
	return restart_checkpoint()


func restart_current_level() -> Node3D:
	if _current_level_id != &"":
		return load_level(_current_level_id)
	if _current_level_index >= 1:
		return load_level(_current_level_index)
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if "campaign_level_index" in gs:
			return load_level(SchemasScript.safe_int(gs.get(&"campaign_level_index"), 1))
		if gs.has_meta(&"campaign_level_index"):
			return load_level(SchemasScript.safe_int(gs.get_meta(&"campaign_level_index"), 1))
	return load_level(1)


func get_active_stage() -> Node3D:
	if is_instance_valid(_active_stage) and _active_stage is Node3D:
		return _active_stage
	return null


func get_current_level_id() -> StringName:
	return _current_level_id


func get_current_level_index() -> int:
	return _current_level_index


func get_active_checkpoint_id() -> StringName:
	return _active_checkpoint_id


func get_active_checkpoint_transform() -> Transform3D:
	return _active_checkpoint_transform


func get_stage_elapsed_sec() -> float:
	if is_finite(_stage_elapsed_sec) and _stage_elapsed_sec > 0.0:
		return _stage_elapsed_sec
	if _stage_start_ticks_usec > 0:
		var delta_usec: int = maxi(0, Time.get_ticks_usec() - _stage_start_ticks_usec)
		return float(delta_usec) / 1000000.0
	return 0.0


# ==============================================================================
# Pre-Unmount Cleanup & Container Hygiene
# ==============================================================================

func _detach_player_from_props_and_vehicles() -> void:
	var p: Node3D = _resolve_player()
	if not (is_instance_valid(p) and p is Node3D):
		return

	if p.has_method(&"drop_prop"):
		var carrying: bool = false
		if "_is_carrying_prop" in p and bool(p.get(&"_is_carrying_prop")):
			carrying = true
		elif p.has_method(&"is_carrying_prop") and bool(p.call(&"is_carrying_prop")):
			carrying = true
		if carrying:
			p.call(&"drop_prop", 0.0)

	if p.has_method(&"exit_vehicle"):
		var in_seat: bool = false
		if "_in_vehicle_seat" in p and bool(p.get(&"_in_vehicle_seat")):
			in_seat = true
		elif p.has_method(&"is_in_vehicle") and bool(p.call(&"is_in_vehicle")):
			in_seat = true
		if in_seat:
			p.call(&"exit_vehicle")


func _clear_container_children(container: Node) -> void:
	if not (is_instance_valid(container) and container is Node):
		return
	var children: Array[Node] = container.get_children()
	for child: Node in children:
		if is_instance_valid(child) and child is Node:
			container.remove_child(child)
			child.queue_free()


func _clear_projectiles() -> void:
	if not (is_instance_valid(_projectile_mgr) and _projectile_mgr is Node):
		return
	if _projectile_mgr.has_method(&"clear_all_projectiles"):
		_projectile_mgr.call(&"clear_all_projectiles")
	elif _projectile_mgr.has_method(&"clear_all"):
		_projectile_mgr.call(&"clear_all")
	else:
		_clear_container_children(_projectile_mgr)


func _ensure_stage_slot() -> Node3D:
	if is_instance_valid(_stage_slot) and _stage_slot is Node3D:
		return _stage_slot

	if is_instance_valid(_world) and _world is Node3D:
		var world_slot: Node = _world.get_node_or_null("ActiveStageSlot")
		if is_instance_valid(world_slot) and world_slot is Node3D:
			_stage_slot = world_slot as Node3D
			return _stage_slot
		var created_world_slot: Node3D = Node3D.new()
		created_world_slot.name = "ActiveStageSlot"
		_world.add_child(created_world_slot)
		_stage_slot = created_world_slot
		return _stage_slot

	var parent_node: Node = get_parent()
	if is_instance_valid(parent_node) and parent_node is Node3D:
		var parent_3d: Node3D = parent_node as Node3D
		var sibling_slot: Node = parent_3d.get_node_or_null("ActiveStageSlot")
		if is_instance_valid(sibling_slot) and sibling_slot is Node3D:
			_stage_slot = sibling_slot as Node3D
			return _stage_slot
		var created_sibling_slot: Node3D = Node3D.new()
		created_sibling_slot.name = "ActiveStageSlot"
		parent_3d.add_child(created_sibling_slot)
		_stage_slot = created_sibling_slot
		return _stage_slot

	var local_slot: Node3D = Node3D.new()
	local_slot.name = "ActiveStageSlot"
	add_child(local_slot)
	_stage_slot = local_slot
	return _stage_slot


# ==============================================================================
# GameState, Progressive Loadout, Shader Wetness & SaveManager Sync
# ==============================================================================

func _sync_game_state_and_wetness_for_level(spec: Dictionary, idx: int, lid: StringName) -> void:
	var wetness: float = clampf(SchemasScript.safe_float(spec.get("rain_wetness", 0.0), 0.0), 0.0, 1.0)
	var gs: Node = _get_autoload(&"GameState")

	if is_instance_valid(gs) and gs is Node:
		if "game_mode" in gs:
			gs.set(&"game_mode", &"campaign")
		else:
			gs.set_meta(&"game_mode", &"campaign")

		if "is_freeroam" in gs:
			gs.set(&"is_freeroam", false)

		if "campaign_level_index" in gs:
			gs.set(&"campaign_level_index", idx)
		else:
			gs.set_meta(&"campaign_level_index", idx)

		if "current_campaign_level_id" in gs:
			gs.set(&"current_campaign_level_id", lid)
		else:
			gs.set_meta(&"current_campaign_level_id", lid)

		if gs.has_method(&"unlock_campaign_level"):
			gs.call(&"unlock_campaign_level", idx)
		elif "unlocked_level_index" in gs:
			var prev_unlocked: int = SchemasScript.safe_int(gs.get(&"unlocked_level_index"), 1)
			gs.set(&"unlocked_level_index", maxi(prev_unlocked, idx))
		else:
			var prev_meta_unlocked: int = SchemasScript.safe_int(gs.get_meta(&"unlocked_level_index", 1), 1)
			gs.set_meta(&"unlocked_level_index", maxi(prev_meta_unlocked, idx))

		if gs.has_method(&"set_heat_score"):
			gs.call(&"set_heat_score", 0.0)

		CampaignCatalogScript.ensure_campaign_loadout_for_level(idx, gs)

		if gs.has_method(&"set_weather"):
			var wid: StringName = (
				SchemasScript.WEATHER_WABASH_STORM
				if wetness >= 0.60
				else (
					SchemasScript.WEATHER_LIGHT_RAIN
					if wetness > 0.0
					else SchemasScript.WEATHER_CLEAR_NIGHT
				)
			)
			gs.call(&"set_weather", wid, wetness)

	if ProjectSettings.has_setting("shader_globals/global_rain_wetness"):
		RenderingServer.global_shader_parameter_set(&"global_rain_wetness", wetness)


func _save_campaign_progress_if_available() -> void:
	var save_mgr: Node = _get_autoload(&"SaveManager")
	if (
		is_instance_valid(save_mgr)
		and save_mgr is Node
		and save_mgr.has_method(&"save_campaign_progress")
	):
		save_mgr.call(&"save_campaign_progress")


func _invoke_record_campaign_level_clear(
	gs: Node,
	completed_id: StringName,
	completed_idx: int,
	elapsed_sec: float
) -> void:
	if not (is_instance_valid(gs) and gs is Node):
		return
	if not gs.has_method(&"record_campaign_level_clear"):
		var cleared_meta: Array = []
		if gs.has_meta(&"cleared_campaign_levels"):
			var raw_meta: Variant = gs.get_meta(&"cleared_campaign_levels")
			if typeof(raw_meta) == TYPE_ARRAY:
				cleared_meta = (raw_meta as Array).duplicate()
		if not cleared_meta.has(completed_id):
			cleared_meta.append(completed_id)
		gs.set_meta(&"cleared_campaign_levels", cleared_meta)
		return

	var method_list: Array[Dictionary] = gs.get_method_list()
	for m_info: Dictionary in method_list:
		if str(m_info.get("name", "")) != "record_campaign_level_clear":
			continue
		var args_var: Variant = m_info.get("args", [])
		var defaults_var: Variant = m_info.get("default_args", [])
		var args_arr: Array = args_var as Array if typeof(args_var) == TYPE_ARRAY else []
		var defaults_arr: Array = defaults_var as Array if typeof(defaults_var) == TYPE_ARRAY else []
		var total_params: int = args_arr.size()
		var min_params: int = maxi(0, total_params - defaults_arr.size())

		if total_params == 0:
			gs.call(&"record_campaign_level_clear")
			return

		var first_arg: Variant = completed_id
		var first_info_var: Variant = args_arr[0]
		if typeof(first_info_var) == TYPE_DICTIONARY:
			var first_type: int = int((first_info_var as Dictionary).get("type", TYPE_NIL))
			if first_type == TYPE_INT:
				first_arg = completed_idx
			elif first_type == TYPE_STRING:
				first_arg = String(completed_id)

		if total_params == 1:
			gs.call(&"record_campaign_level_clear", first_arg)
			return

		if total_params >= 2 and min_params <= 2:
			var second_arg: Variant = elapsed_sec
			var second_info_var: Variant = args_arr[1]
			if typeof(second_info_var) == TYPE_DICTIONARY:
				var second_type: int = int((second_info_var as Dictionary).get("type", TYPE_NIL))
				if second_type == TYPE_INT:
					second_arg = completed_idx
				elif second_type == TYPE_STRING_NAME:
					second_arg = completed_id
				elif second_type == TYPE_STRING:
					second_arg = String(completed_id)
			gs.call(&"record_campaign_level_clear", first_arg, second_arg)
			return

		var call_args: Array = []
		for p_idx: int in range(min_params):
			var p_info_var: Variant = args_arr[p_idx]
			var p_type: int = TYPE_NIL
			if typeof(p_info_var) == TYPE_DICTIONARY:
				p_type = int((p_info_var as Dictionary).get("type", TYPE_NIL))
			if p_idx == 0:
				call_args.append(first_arg)
			elif p_type == TYPE_FLOAT:
				call_args.append(elapsed_sec)
			elif p_type == TYPE_INT:
				call_args.append(completed_idx)
			elif p_type == TYPE_STRING_NAME:
				call_args.append(completed_id)
			elif p_type == TYPE_STRING:
				call_args.append(String(completed_id))
			elif p_type == TYPE_BOOL:
				call_args.append(true)
			else:
				call_args.append(elapsed_sec)
		gs.callv(&"record_campaign_level_clear", call_args)
		return

	gs.call(&"record_campaign_level_clear", completed_id)


func _sync_player_vitals_and_status_from_game_state() -> void:
	var p: Node3D = _resolve_player()
	if not (is_instance_valid(p) and p is Node3D):
		return
	if "_emp_timer" in p:
		p.set(&"_emp_timer", 0.0)
	if "_cryo_stacks" in p:
		p.set(&"_cryo_stacks", 0.0)
	if "_cryo_decay_delay" in p:
		p.set(&"_cryo_decay_delay", 0.0)
	if p.has_method(&"clear_status_effects"):
		p.call(&"clear_status_effects")

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if "_local_hp" in p:
			p.set(&"_local_hp", SchemasScript.safe_float(gs.get(&"hp"), 100.0))
		if "_local_armor" in p:
			p.set(&"_local_armor", SchemasScript.safe_float(gs.get(&"armor"), 50.0))


func _sync_beacon_for_stage(spec: Dictionary) -> void:
	if not (is_instance_valid(_beacon) and _beacon is Node3D):
		return
	var is_outdoor: bool = bool(spec.get("is_outdoor", false))
	if _beacon.has_method(&"set_suppressed"):
		_beacon.call(&"set_suppressed", not is_outdoor)
	if is_outdoor and _beacon.has_method(&"refresh_target"):
		_beacon.call(&"refresh_target", true)


# ==============================================================================
# Stage Instantiation & Graceful Playable Fallback Chamber (14m x 4.6m x 16m)
# ==============================================================================

func _instantiate_stage_or_fallback(spec: Dictionary, idx: int, lid: StringName) -> Node3D:
	var script_path: String = str(spec.get("script_path", ""))
	if not script_path.is_empty() and ResourceLoader.exists(script_path):
		var loaded_res: Resource = ResourceLoader.load(script_path)
		if is_instance_valid(loaded_res) and loaded_res is Script:
			var stage_scr: Script = loaded_res as Script
			if stage_scr.can_instantiate():
				var inst: Variant = stage_scr.new()
				if is_instance_valid(inst) and inst is Node3D:
					var stage_node: Node3D = inst as Node3D
					stage_node.name = "Stage_%s" % String(lid)
					return stage_node
				if is_instance_valid(inst) and inst is Node:
					(inst as Node).free()
		elif is_instance_valid(loaded_res) and loaded_res is PackedScene:
			var scene_inst: Node = (loaded_res as PackedScene).instantiate()
			if is_instance_valid(scene_inst) and scene_inst is Node3D:
				var packed_stage: Node3D = scene_inst as Node3D
				packed_stage.name = "Stage_%s" % String(lid)
				return packed_stage
			if is_instance_valid(scene_inst):
				scene_inst.free()

	return _build_fallback_chamber_stage(spec, idx, lid)


func _build_fallback_chamber_stage(_spec: Dictionary, idx: int, lid: StringName) -> Node3D:
	var stage: Node3D = null
	if ResourceLoader.exists(_STAGE_BASE_SCRIPT_PATH):
		var base_res: Resource = ResourceLoader.load(_STAGE_BASE_SCRIPT_PATH)
		if is_instance_valid(base_res) and base_res is Script:
			var base_scr: Script = base_res as Script
			if base_scr.can_instantiate():
				var base_inst: Variant = base_scr.new()
				if is_instance_valid(base_inst) and base_inst is Node3D:
					stage = base_inst as Node3D
				elif is_instance_valid(base_inst) and base_inst is Node:
					(base_inst as Node).free()

	if stage == null:
		stage = Node3D.new()

	stage.name = "Stage_%s_Fallback" % String(lid)
	stage.set_meta(&"is_fallback_stage", true)

	# 1. Sealed Jolt StaticBody3D chamber (14m x 4.6m x 16m, walkable floor at Y = 0.0).
	var chamber_body: StaticBody3D = StaticBody3D.new()
	chamber_body.name = "FallbackChamberShell"
	PhysicsLayersScript.configure_static(chamber_body)
	stage.add_child(chamber_body)

	var surface_mat: StandardMaterial3D = StandardMaterial3D.new()
	surface_mat.albedo_color = Color(0.14, 0.15, 0.18, 1.0)
	surface_mat.roughness = 0.78
	surface_mat.metallic = 0.12

	var trim_mat: StandardMaterial3D = StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.22, 0.19, 0.14, 1.0)
	trim_mat.roughness = 0.52
	trim_mat.metallic = 0.35

	var w: float = _FALLBACK_CHAMBER_WIDTH_M
	var h: float = _FALLBACK_CHAMBER_HEIGHT_M
	var d: float = _FALLBACK_CHAMBER_DEPTH_M
	var cz: float = _FALLBACK_CHAMBER_CENTER_Z
	var t: float = _FALLBACK_WALL_THICKNESS_M

	# Floor slab: top face strictly at Y = 0.0.
	_add_static_box_panel(
		chamber_body,
		"FloorSlab",
		Vector3(w, t, d),
		Vector3(0.0, -t * 0.5, cz),
		surface_mat
	)
	# Ceiling slab: underside strictly at Y = 4.6.
	_add_static_box_panel(
		chamber_body,
		"CeilingSlab",
		Vector3(w, t, d),
		Vector3(0.0, h + t * 0.5, cz),
		surface_mat
	)
	# North, South, West, East perimeter walls.
	_add_static_box_panel(
		chamber_body,
		"NorthWall",
		Vector3(w + t * 2.0, h, t),
		Vector3(0.0, h * 0.5, cz - d * 0.5 - t * 0.5),
		trim_mat
	)
	_add_static_box_panel(
		chamber_body,
		"SouthWall",
		Vector3(w + t * 2.0, h, t),
		Vector3(0.0, h * 0.5, cz + d * 0.5 + t * 0.5),
		trim_mat
	)
	_add_static_box_panel(
		chamber_body,
		"WestWall",
		Vector3(t, h, d),
		Vector3(-w * 0.5 - t * 0.5, h * 0.5, cz),
		surface_mat
	)
	_add_static_box_panel(
		chamber_body,
		"EastWall",
		Vector3(t, h, d),
		Vector3(w * 0.5 + t * 0.5, h * 0.5, cz),
		surface_mat
	)

	# 2. Shadowless warm OmniLight3D (strictly shadow_enabled = false).
	var warm_light: OmniLight3D = OmniLight3D.new()
	warm_light.name = "FallbackWarmLight"
	warm_light.position = Vector3(0.0, 3.85, -0.5)
	warm_light.shadow_enabled = false
	warm_light.light_color = Color(1.0, 0.88, 0.68, 1.0)
	warm_light.light_energy = 1.45
	warm_light.omni_range = 16.5
	warm_light.omni_attenuation = 1.15
	stage.add_child(warm_light)

	# 3. Spawn Marker3D at (0, 0.1, 4.5) looking straight along -Z toward the exit airlock.
	var spawn_marker: Marker3D = Marker3D.new()
	spawn_marker.name = "PlayerSpawn"
	spawn_marker.position = _FALLBACK_SPAWN_POS
	stage.add_child(spawn_marker)
	if "spawn_marker" in stage:
		stage.set(&"spawn_marker", spawn_marker)
	else:
		stage.set_meta(&"spawn_marker", spawn_marker)

	# 4. Unlocked interactive LevelAirlockElevator (or trigger fallback) at (0, 0, -6.5).
	var next_lid: StringName = CampaignCatalogScript.get_next_level_id(idx)
	var airlock_node: Node3D = _instantiate_unlocked_fallback_airlock(lid, next_lid)
	stage.add_child(airlock_node)

	if "exit_airlock" in stage:
		stage.set(&"exit_airlock", airlock_node)
	else:
		stage.set_meta(&"exit_airlock", airlock_node)

	return stage


func _add_static_box_panel(
	parent_body: StaticBody3D,
	panel_name: String,
	box_size: Vector3,
	box_pos: Vector3,
	mat: Material
) -> void:
	var col: CollisionShape3D = CollisionShape3D.new()
	col.name = "%sCollider" % panel_name
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = box_size
	col.shape = shape
	col.position = box_pos
	parent_body.add_child(col)

	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	mesh_inst.name = "%sMesh" % panel_name
	var box_mesh: BoxMesh = BoxMesh.new()
	box_mesh.size = box_size
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	mesh_inst.position = box_pos
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent_body.add_child(mesh_inst)


func _instantiate_unlocked_fallback_airlock(lid: StringName, next_lid: StringName) -> Node3D:
	if ResourceLoader.exists(_AIRLOCK_SCRIPT_PATH):
		var al_res: Resource = ResourceLoader.load(_AIRLOCK_SCRIPT_PATH)
		if is_instance_valid(al_res) and al_res is Script:
			var al_scr: Script = al_res as Script
			if al_scr.can_instantiate():
				var al_inst: Variant = al_scr.new()
				if is_instance_valid(al_inst) and al_inst is Node3D:
					var cab: Node3D = al_inst as Node3D
					cab.name = "FallbackExitAirlock"
					# Rotate Y by PI so local -Z outer entrance bulkhead faces +Z toward PlayerSpawn.
					cab.position = _FALLBACK_AIRLOCK_POS
					cab.rotation = Vector3(0.0, PI, 0.0)
					if "airlock_id" in cab:
						cab.set(&"airlock_id", StringName("AIRLOCK_%s" % String(lid)))
					if "next_level_id" in cab:
						cab.set(&"next_level_id", next_lid)
					if "starts_unlocked" in cab:
						cab.set(&"starts_unlocked", true)
					if "is_arrival_airlock" in cab:
						cab.set(&"is_arrival_airlock", false)
					if "auto_trigger_on_player_enter" in cab:
						cab.set(&"auto_trigger_on_player_enter", true)
					return cab
				if is_instance_valid(al_inst) and al_inst is Node:
					(al_inst as Node).free()

	# Self-contained Area3D trigger fallback if LevelAirlockElevator script is unavailable.
	var trigger_root: Area3D = Area3D.new()
	trigger_root.name = "FallbackExitAirlock"
	trigger_root.position = _FALLBACK_AIRLOCK_POS
	trigger_root.collision_layer = 0
	trigger_root.collision_mask = PhysicsLayersScript.PLAYER_BODY
	trigger_root.monitoring = true
	trigger_root.monitorable = false
	trigger_root.set_meta(&"next_level_id", next_lid)
	trigger_root.set_meta(
		&"interaction_label",
		"AIRLOCK %s · TRANSIT TO %s" % [String(lid), String(next_lid) if next_lid != &"" else "FINALE"]
	)

	var trigger_col: CollisionShape3D = CollisionShape3D.new()
	trigger_col.name = "TriggerShape"
	trigger_col.position = Vector3(0.0, 1.4, 0.0)
	var trigger_box: BoxShape3D = BoxShape3D.new()
	trigger_box.size = Vector3(2.8, 2.8, 2.8)
	trigger_col.shape = trigger_box
	trigger_root.add_child(trigger_col)

	var frame_mesh: MeshInstance3D = MeshInstance3D.new()
	frame_mesh.name = "PortalFrameMesh"
	frame_mesh.position = Vector3(0.0, 1.5, 0.0)
	var arch_box: BoxMesh = BoxMesh.new()
	arch_box.size = Vector3(2.4, 3.0, 0.35)
	frame_mesh.mesh = arch_box
	frame_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gold_mat: StandardMaterial3D = StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.812, 0.655, 0.322, 1.0)
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(0.812, 0.655, 0.322, 1.0)
	gold_mat.emission_energy_multiplier = 1.65
	frame_mesh.material_override = gold_mat
	trigger_root.add_child(frame_mesh)

	return trigger_root


func _sync_fallback_stage_jolt_bodies(stage: Node3D) -> void:
	if not (is_instance_valid(stage) and stage is Node3D and stage.is_inside_tree()):
		return
	var shell: Node = stage.get_node_or_null("FallbackChamberShell")
	if is_instance_valid(shell) and shell is StaticBody3D:
		var sb: StaticBody3D = shell as StaticBody3D
		sb.force_update_transform()
		var rid: RID = sb.get_rid()
		if rid.is_valid() and sb.global_transform.origin.is_finite():
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, sb.global_transform)


func _configure_stage_metadata(stage: Node3D, spec: Dictionary, idx: int, lid: StringName) -> void:
	var subtitle: String = "%s · %s" % [
		str(spec.get("act_title", "")),
		str(spec.get("location", "")),
	]
	_set_prop_or_meta(stage, &"level_id", lid)
	_set_prop_or_meta(stage, &"level_index", idx)
	_set_prop_or_meta(stage, &"stage_title", str(spec.get("title", "")))
	_set_prop_or_meta(stage, &"stage_subtitle", subtitle)
	_set_prop_or_meta(stage, &"is_outdoor_stage", bool(spec.get("is_outdoor", false)))
	_set_prop_or_meta(stage, &"enemies_root_override", _enemies_root)
	_set_prop_or_meta(stage, &"vehicles_root_override", _vehicles_root)


func _set_prop_or_meta(target: Node, prop_name: StringName, val: Variant) -> void:
	if not (is_instance_valid(target) and target is Node):
		return
	if String(prop_name) in target:
		target.set(prop_name, val)
	elif val != null:
		target.set_meta(prop_name, val)


func _open_stage_entry_airlock_if_present(stage: Node3D) -> void:
	if not (is_instance_valid(stage) and stage is Node3D):
		return
	var entry_al: Variant = null
	if "entry_airlock" in stage:
		entry_al = stage.get(&"entry_airlock")
	elif stage.has_meta(&"entry_airlock"):
		entry_al = stage.get_meta(&"entry_airlock")
	if is_instance_valid(entry_al) and entry_al is Node:
		var entry_node: Node = entry_al as Node
		if entry_node.has_method(&"open_arrival_doors"):
			entry_node.call(&"open_arrival_doors")


# ==============================================================================
# Spawn / Checkpoint Transform Resolution & Jolt-Safe Player Teleport
# ==============================================================================

func _resolve_stage_spawn_transform(stage: Node3D, checkpoint_id: StringName) -> Transform3D:
	if not (is_instance_valid(stage) and stage is Node3D):
		return Transform3D(Basis.IDENTITY, _FALLBACK_SPAWN_POS)

	# 1. Explicit named checkpoint lookup when checkpoint_id is non-empty.
	if checkpoint_id != &"":
		if stage.has_method(&"get_checkpoint_transform"):
			var cp_res: Variant = _call_with_compatible_arity(
				stage,
				&"get_checkpoint_transform",
				[checkpoint_id]
			)
			if typeof(cp_res) == TYPE_TRANSFORM3D:
				return _sanitize_spawn_transform(cp_res as Transform3D)
		if stage.has_method(&"get_spawn_transform"):
			var sp_cp_res: Variant = _call_with_compatible_arity(
				stage,
				&"get_spawn_transform",
				[checkpoint_id]
			)
			if typeof(sp_cp_res) == TYPE_TRANSFORM3D:
				return _sanitize_spawn_transform(sp_cp_res as Transform3D)
		var cp_marker: Node = stage.find_child(String(checkpoint_id), true, false)
		if is_instance_valid(cp_marker) and cp_marker is Node3D:
			var cp_node3d: Node3D = cp_marker as Node3D
			var raw_cp_xf: Transform3D = (
				cp_node3d.global_transform if cp_node3d.is_inside_tree() else cp_node3d.transform
			)
			return _sanitize_spawn_transform(raw_cp_xf)

	# 2. Stage method spawn transform hooks.
	for method_name: StringName in [&"get_spawn_transform", &"get_player_spawn_transform"]:
		if stage.has_method(method_name):
			var raw_res: Variant = _call_with_compatible_arity(stage, method_name, [checkpoint_id])
			if typeof(raw_res) == TYPE_TRANSFORM3D:
				return _sanitize_spawn_transform(raw_res as Transform3D)
			if typeof(raw_res) == TYPE_VECTOR3:
				return _sanitize_spawn_transform(Transform3D(Basis.IDENTITY, raw_res as Vector3))

	# 3. Stage property / meta marker references.
	for prop_key: StringName in [&"spawn_marker", &"player_spawn", &"spawn_point"]:
		var marker_var: Variant = null
		if String(prop_key) in stage:
			marker_var = stage.get(prop_key)
		elif stage.has_meta(prop_key):
			marker_var = stage.get_meta(prop_key)
		if is_instance_valid(marker_var) and marker_var is Node3D:
			var m3d: Node3D = marker_var as Node3D
			return _sanitize_spawn_transform(m3d.global_transform if m3d.is_inside_tree() else m3d.transform)

	# 4. Standard named child Marker3D / Node3D nodes.
	for child_name: String in ["PlayerSpawn", "SpawnPoint", "SpawnMarker", "EntrySpawn"]:
		var found: Node = stage.find_child(child_name, true, false)
		if is_instance_valid(found) and found is Node3D:
			var f3d: Node3D = found as Node3D
			return _sanitize_spawn_transform(f3d.global_transform if f3d.is_inside_tree() else f3d.transform)

	# 5. Arrival airlock interior fallback.
	var entry_al_var: Variant = stage.get(&"entry_airlock") if ("entry_airlock" in stage) else null
	if is_instance_valid(entry_al_var) and entry_al_var is Node3D:
		var al3d: Node3D = entry_al_var as Node3D
		var al_xf: Transform3D = al3d.global_transform if al3d.is_inside_tree() else al3d.transform
		return _sanitize_spawn_transform(Transform3D(al_xf.basis, al_xf.origin + Vector3(0.0, 0.1, 0.0)))

	var base_origin: Vector3 = stage.global_position if stage.is_inside_tree() else stage.position
	var safe_base: Vector3 = base_origin if base_origin.is_finite() else Vector3.ZERO
	return _sanitize_spawn_transform(Transform3D(Basis.IDENTITY, safe_base + _FALLBACK_SPAWN_POS))


func _sanitize_spawn_transform(raw_xform: Transform3D) -> Transform3D:
	var safe_origin: Vector3 = raw_xform.origin if raw_xform.origin.is_finite() else _FALLBACK_SPAWN_POS
	var yaw_rad: float = _extract_forward_yaw_rad(raw_xform.basis)
	var upright_basis: Basis = Basis.from_euler(Vector3(0.0, yaw_rad, 0.0))
	return Transform3D(upright_basis, safe_origin)


func _extract_forward_yaw_rad(raw_basis: Basis) -> float:
	if not raw_basis.is_finite() or absf(raw_basis.determinant()) <= 1e-6:
		return 0.0
	var ortho: Basis = raw_basis.orthonormalized()
	var fwd: Vector3 = -ortho.z
	var horiz: Vector3 = Vector3(fwd.x, 0.0, fwd.z)
	if horiz.length_squared() > 1e-6:
		return wrapf(atan2(-horiz.x, -horiz.z), -PI, PI)
	var euler_y: float = ortho.get_euler(EULER_ORDER_YXZ).y
	return wrapf(euler_y, -PI, PI) if is_finite(euler_y) else 0.0


func _teleport_player_jolt_safe(target_xform: Transform3D) -> void:
	var p: Node3D = _resolve_player()
	if not (is_instance_valid(p) and p is Node3D):
		return

	var safe_xform: Transform3D = _sanitize_spawn_transform(target_xform)
	var yaw_rad: float = _extract_forward_yaw_rad(safe_xform.basis)

	if "_jolt_spawn_pending" in p:
		p.set(&"_jolt_spawn_pending", false)
	if "_is_sliding" in p:
		p.set(&"_is_sliding", false)
	if "_is_mantling" in p:
		p.set(&"_is_mantling", false)
	if "_is_sprinting" in p:
		p.set(&"_is_sprinting", false)
	if "_coyote_timer" in p:
		p.set(&"_coyote_timer", 0.0)
	if "_jump_buffer" in p:
		p.set(&"_jump_buffer", 0.0)
	if "_is_crouching" in p and bool(p.get(&"_is_crouching")) and p.has_method(&"_set_crouch_collider"):
		p.call(&"_set_crouch_collider", false)

	var col_shape: CollisionShape3D = p.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if is_instance_valid(col_shape) and col_shape is CollisionShape3D:
		col_shape.disabled = true

	if p.is_inside_tree():
		var rid: RID = RID()
		if is_instance_valid(p) and p is CollisionObject3D:
			rid = (p as CollisionObject3D).get_rid()
		if rid.is_valid():
			PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)

		p.global_transform = safe_xform
		p.force_update_transform()

		if is_instance_valid(p) and p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO

		if rid.is_valid():
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, safe_xform)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_KINEMATIC)

		p.reset_physics_interpolation()
	else:
		p.transform = safe_xform
		if is_instance_valid(p) and p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO

	var in_vehicle_now: bool = ("_in_vehicle_seat" in p and bool(p.get(&"_in_vehicle_seat")))
	if is_instance_valid(col_shape) and col_shape is CollisionShape3D and not in_vehicle_now:
		col_shape.disabled = false

	if "_last_ground_y" in p:
		p.set(&"_last_ground_y", safe_xform.origin.y)

	# Sync FirstPersonCamera3D yaw & neutral pitch along spawn marker's -Z forward direction.
	var fp_cam: Camera3D = p.get_node_or_null("HeadPivot/FirstPersonCamera3D") as Camera3D
	if fp_cam == null and p.has_method(&"get_fp_camera"):
		var cam_var: Variant = p.call(&"get_fp_camera")
		if is_instance_valid(cam_var) and cam_var is Camera3D:
			fp_cam = cam_var as Camera3D

	if is_instance_valid(fp_cam) and fp_cam is Camera3D:
		if fp_cam.has_method(&"set_look_angles"):
			fp_cam.call(&"set_look_angles", yaw_rad, 0.0)
		else:
			var head_pivot: Node3D = p.get_node_or_null("HeadPivot") as Node3D
			if is_instance_valid(head_pivot) and head_pivot is Node3D:
				head_pivot.rotation = Vector3.ZERO
			fp_cam.rotation = Vector3.ZERO
		if fp_cam.has_method(&"snap_head_height"):
			fp_cam.call(&"snap_head_height", _DEFAULT_HEAD_HEIGHT_M)

		var cutscene_active: bool = (
			is_instance_valid(_cutscene_dir)
			and _cutscene_dir is Node
			and _cutscene_dir.has_method(&"is_playing")
			and bool(_cutscene_dir.call(&"is_playing"))
		)
		if fp_cam.is_inside_tree() and not in_vehicle_now and not cutscene_active:
			fp_cam.make_current()

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if "player_position" in gs:
			gs.set(&"player_position", safe_xform.origin)
		if "player_rotation_y" in gs:
			gs.set(&"player_rotation_y", yaw_rad)


# ==============================================================================
# Tracked Signal Connections & Stage / EventBus Handlers
# ==============================================================================

func _connect_event_bus() -> void:
	var bus: Node = _get_autoload(&"EventBus")
	if not (is_instance_valid(bus) and bus is Node):
		return
	_event_bus_ref = weakref(bus)
	if bus.has_signal(&"player_health_changed"):
		var cb: Callable = Callable(self, &"_on_player_health_changed")
		if not bus.is_connected(&"player_health_changed", cb):
			bus.connect(&"player_health_changed", cb)


func _disconnect_event_bus() -> void:
	var bus: Node = _get_autoload(&"EventBus")
	if bus == null and _event_bus_ref != null:
		var ref_obj: Variant = _event_bus_ref.get_ref()
		if is_instance_valid(ref_obj) and ref_obj is Node:
			bus = ref_obj as Node
	_event_bus_ref = null
	if is_instance_valid(bus) and bus is Node and bus.has_signal(&"player_health_changed"):
		var cb: Callable = Callable(self, &"_on_player_health_changed")
		if bus.is_connected(&"player_health_changed", cb):
			bus.disconnect(&"player_health_changed", cb)


func _connect_tracked_signal(source: Node, signal_name: StringName, cb: Callable) -> void:
	if not (is_instance_valid(source) and source is Node):
		return
	if not source.has_signal(signal_name):
		return
	if not source.is_connected(signal_name, cb):
		source.connect(signal_name, cb)
	_stage_signal_bindings.append({
		"source": weakref(source),
		"signal_name": signal_name,
		"callable": cb,
	})


func _disconnect_stage_signals() -> void:
	for rec: Dictionary in _stage_signal_bindings:
		var weak_src: Variant = rec.get("source", null)
		if not (is_instance_valid(weak_src) and weak_src is WeakRef):
			continue
		var src_obj: Variant = (weak_src as WeakRef).get_ref()
		if not (is_instance_valid(src_obj) and src_obj is Object):
			continue
		var sig_name: StringName = rec.get("signal_name", &"") as StringName
		var cb: Callable = rec.get("callable", Callable()) as Callable
		var obj: Object = src_obj as Object
		if sig_name != &"" and cb.is_valid() and obj.has_signal(sig_name) and obj.is_connected(sig_name, cb):
			obj.disconnect(sig_name, cb)
	_stage_signal_bindings.clear()


func _connect_stage_signals(stage: Node3D) -> void:
	if not (is_instance_valid(stage) and stage is Node3D):
		return
	_connect_tracked_signal(stage, &"stage_completed", Callable(self, &"_on_stage_completed"))
	_connect_tracked_signal(stage, &"checkpoint_reached", Callable(self, &"_on_stage_checkpoint_reached"))
	_connect_tracked_signal(stage, &"objective_updated", Callable(self, &"_on_stage_objective_updated"))
	_connect_exit_airlock_if_present(stage)


func _connect_exit_airlock_if_present(stage: Node3D) -> void:
	if not (is_instance_valid(stage) and stage is Node3D):
		return
	var exit_al: Variant = null
	if "exit_airlock" in stage:
		exit_al = stage.get(&"exit_airlock")
	elif stage.has_meta(&"exit_airlock"):
		exit_al = stage.get_meta(&"exit_airlock")

	if is_instance_valid(exit_al) and exit_al is Node:
		var al_node: Node = exit_al as Node
		if al_node.has_signal(&"airlock_completed"):
			_connect_tracked_signal(
				al_node,
				&"airlock_completed",
				Callable(self, &"_on_exit_airlock_completed")
			)
		elif is_instance_valid(al_node) and al_node is Area3D and al_node.has_signal(&"body_entered"):
			_connect_tracked_signal(
				al_node,
				&"body_entered",
				Callable(self, &"_on_fallback_airlock_area_entered")
			)


func _on_stage_completed(
	arg0: Variant = null,
	arg1: Variant = null,
	_arg2: Variant = null,
	_arg3: Variant = null
) -> void:
	if _transition_in_progress or _is_loading_level:
		return
	if not (is_instance_valid(_active_stage) and _active_stage is Node3D):
		return

	var active_inst_id: int = _active_stage.get_instance_id()
	if active_inst_id == _completed_stage_instance_id:
		return

	var resolved_next: StringName = CampaignCatalogScript.get_next_level_id(_current_level_index)
	if arg1 != null and (typeof(arg1) == TYPE_STRING_NAME or typeof(arg1) == TYPE_STRING):
		resolved_next = StringName(String(arg1))
	elif arg0 != null and (typeof(arg0) == TYPE_STRING_NAME or typeof(arg0) == TYPE_STRING):
		var cand: StringName = StringName(String(arg0))
		if cand != _current_level_id:
			resolved_next = cand

	if resolved_next != &"" and resolved_next == _current_level_id:
		return

	_completed_stage_instance_id = active_inst_id
	transition_to_level(resolved_next)


func _on_exit_airlock_completed(next_level_id: StringName, _cab_transform: Variant = null) -> void:
	if _transition_in_progress or _is_loading_level:
		return
	if not (is_instance_valid(_active_stage) and _active_stage is Node3D):
		return

	var active_inst_id: int = _active_stage.get_instance_id()
	if active_inst_id == _completed_stage_instance_id:
		return

	var resolved_next: StringName = next_level_id
	if resolved_next == &"" and _current_level_index < CampaignCatalogScript.TOTAL_LEVELS:
		resolved_next = CampaignCatalogScript.get_next_level_id(_current_level_index)

	if resolved_next != &"" and resolved_next == _current_level_id:
		return

	_completed_stage_instance_id = active_inst_id
	transition_to_level(resolved_next)


func _on_fallback_airlock_area_entered(body: Node3D) -> void:
	if _transition_in_progress or _is_loading_level:
		return
	if not (is_instance_valid(body) and body is Node3D):
		return
	var is_player_body: bool = body.is_in_group(&"player") or (body == _player)
	if not is_player_body:
		return
	var next_lid: StringName = CampaignCatalogScript.get_next_level_id(_current_level_index)
	_on_exit_airlock_completed(next_lid, null)


func _on_stage_checkpoint_reached(
	arg0: Variant = null,
	arg1: Variant = null,
	arg2: Variant = null,
	_arg3: Variant = null
) -> void:
	var cp_id: StringName = &"checkpoint"
	if typeof(arg0) == TYPE_STRING_NAME or typeof(arg0) == TYPE_STRING:
		var parsed_id: StringName = StringName(String(arg0))
		if parsed_id != &"":
			cp_id = parsed_id

	var cp_xform: Transform3D = _active_checkpoint_transform
	if typeof(arg1) == TYPE_TRANSFORM3D:
		cp_xform = _sanitize_spawn_transform(arg1 as Transform3D)
	elif is_instance_valid(arg1) and arg1 is Node3D:
		var n3d: Node3D = arg1 as Node3D
		cp_xform = _sanitize_spawn_transform(n3d.global_transform if n3d.is_inside_tree() else n3d.transform)
	elif typeof(arg1) == TYPE_VECTOR3:
		var pos: Vector3 = arg1 as Vector3
		var yaw: float = 0.0
		if typeof(arg2) == TYPE_FLOAT or typeof(arg2) == TYPE_INT:
			yaw = float(arg2)
		else:
			var p_ref: Node3D = _resolve_player()
			if is_instance_valid(p_ref) and p_ref is Node3D:
				yaw = p_ref.rotation.y
		cp_xform = _sanitize_spawn_transform(Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)), pos))
	elif is_instance_valid(_active_stage) and _active_stage is Node3D:
		cp_xform = _resolve_stage_spawn_transform(_active_stage, cp_id)

	_active_checkpoint_id = cp_id
	_active_checkpoint_transform = cp_xform


func _on_stage_objective_updated(
	arg0: Variant = null,
	arg1: Variant = null,
	arg2: Variant = null,
	arg3: Variant = null
) -> void:
	_objective_step_counter += 1
	var step_idx: int = _objective_step_counter
	var obj_text: String = ""
	var waypoint: Vector3 = Vector3.INF

	if typeof(arg0) == TYPE_INT:
		step_idx = int(arg0)
		if typeof(arg1) == TYPE_STRING or typeof(arg1) == TYPE_STRING_NAME:
			obj_text = String(arg1)
		if typeof(arg2) == TYPE_VECTOR3:
			waypoint = arg2 as Vector3
	elif (
		(typeof(arg0) == TYPE_STRING_NAME or typeof(arg0) == TYPE_STRING)
		and typeof(arg1) == TYPE_INT
	):
		step_idx = int(arg1)
		if typeof(arg2) == TYPE_STRING or typeof(arg2) == TYPE_STRING_NAME:
			obj_text = String(arg2)
		if typeof(arg3) == TYPE_VECTOR3:
			waypoint = arg3 as Vector3
	else:
		if typeof(arg0) == TYPE_STRING or typeof(arg0) == TYPE_STRING_NAME:
			obj_text = String(arg0)
		if typeof(arg1) == TYPE_VECTOR3:
			waypoint = arg1 as Vector3
		elif typeof(arg2) == TYPE_VECTOR3:
			waypoint = arg2 as Vector3

	var bus: Node = _get_autoload(&"EventBus")
	if (
		not obj_text.is_empty()
		and is_instance_valid(bus)
		and bus is Node
		and bus.has_signal(&"mission_objective_updated")
	):
		bus.emit_signal(&"mission_objective_updated", _current_level_id, step_idx, obj_text, waypoint)

	if (
		is_instance_valid(_beacon)
		and _beacon is Node3D
		and bool(_current_level_spec.get("is_outdoor", false))
		and _beacon.has_method(&"refresh_target")
	):
		_beacon.call(&"refresh_target", true)


func _on_player_health_changed(current_hp: float, _max_hp: float, _armor: float) -> void:
	if _is_resetting_checkpoint or _is_loading_level or _transition_in_progress:
		return
	if not is_finite(current_hp) or current_hp > 0.0:
		return
	if not is_inside_tree():
		return
	if not (is_instance_valid(_active_stage) and _active_stage is Node3D):
		return

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if "is_freeroam" in gs and bool(gs.get(&"is_freeroam")):
			return
		if "game_mode" in gs:
			var gm: StringName = SchemasScript.safe_string_name(gs.get(&"game_mode"), &"campaign")
			if gm == &"freeroam":
				return

	restart_checkpoint()


# ==============================================================================
# Reflection & Autoload Lookup Helpers
# ==============================================================================

func _resolve_player() -> Node3D:
	if is_instance_valid(_player) and _player is Node3D:
		return _player
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			var p_node: Node = tree.get_first_node_in_group(&"player")
			if is_instance_valid(p_node) and p_node is Node3D:
				_player = p_node as Node3D
				return _player
	return null


func _get_autoload(autoload_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(autoload_name))


func _call_with_compatible_arity(target: Object, method_name: StringName, candidate_args: Array) -> Variant:
	if not (is_instance_valid(target) and target is Object):
		return null
	if not target.has_method(method_name):
		return null

	var target_name_str: String = String(method_name)
	var method_list: Array[Dictionary] = target.get_method_list()
	for m_info: Dictionary in method_list:
		if str(m_info.get("name", "")) != target_name_str:
			continue
		var args_var: Variant = m_info.get("args", [])
		var defaults_var: Variant = m_info.get("default_args", [])
		var args_arr: Array = args_var as Array if typeof(args_var) == TYPE_ARRAY else []
		var defaults_arr: Array = defaults_var as Array if typeof(defaults_var) == TYPE_ARRAY else []
		var max_arity: int = args_arr.size()
		var min_arity: int = maxi(0, max_arity - defaults_arr.size())
		var desired_count: int = clampi(candidate_args.size(), min_arity, max_arity)
		var call_args: Array = []
		for i: int in range(desired_count):
			if i < candidate_args.size():
				call_args.append(candidate_args[i])
			else:
				call_args.append(null)
		return target.callv(method_name, call_args)

	return target.callv(method_name, candidate_args)
