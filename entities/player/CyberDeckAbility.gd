class_name CyberDeckAbility
extends Node3D
## Left-Forearm BoilerBreaker FPGA Cyberdeck Gauntlet & 4 Quickhack Execution Controller.
## Procedural multi-surface ArrayMesh gauntlet rendered at 1.0x natural scale on Layer 20
## via FirstPersonCamera3D's shared-World3D depth-cleared SubViewport, with world-space
## targeting & rain-arc beams spawned into the main world on Layer 1.
## Zero parse-time dependencies on M2/M3A-2/M3B/M3C/M3D parallel tracks.

const SchemasScript = preload("res://core/Schemas.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MathGeoScript = preload("res://core/MathGeo.gd")

const VIEWMODEL_LAYER_MASK: int = 1 << 19  # 524288 — Layer 20
const WORLD_VFX_LAYER_MASK: int = 1        # Layer 1 — Main camera

# Purdue & Cyberpunk Palette
const COL_OBSIDIAN := Color(0.155, 0.168, 0.195, 1.0)
const COL_PCB_TEAL := Color(0.045, 0.145, 0.165, 1.0)
const COL_SILICON := Color(0.110, 0.120, 0.140, 1.0)
const COL_OLD_GOLD := Color(0.812, 0.725, 0.569, 1.0)
const COL_KAPTON_AMBER := Color(0.760, 0.450, 0.090, 1.0)
const COL_COPPER := Color(0.722, 0.420, 0.208, 1.0)
const COL_CRYO_CYAN := Color(0.150, 0.880, 1.000, 1.0)
const COL_AMBER_LED := Color(1.000, 0.610, 0.100, 1.0)

const WEAKPOINT_KILL_RAM_BONUS: float = 1.5
const MAX_CYBER_RAM_CAP: float = 16.0
const DEFAULT_RAM_REGEN_PER_SEC: float = 0.85
const SHORT_CIRCUIT_RAIN_ARC_RADIUS: float = 10.0
const SHORT_CIRCUIT_RAIN_ARC_MAX_TARGETS: int = 3
const RAIN_WETNESS_THRESHOLD: float = 0.4
const WEAKPOINT_HIT_WINDOW_MSEC: int = 600
const BEAM_DURATION_SEC: float = 0.26
const _ARG_UNSET := &"_CYBERDECK_ARG_UNSET_"

const IDLE_POSE_POS := Vector3(-0.26, -0.32, -0.28)
const IDLE_POSE_ROT_DEG := Vector3(-18.0, 22.0, -12.0)
const RAISED_POSE_POS := Vector3(-0.18, -0.17, -0.35)
const RAISED_POSE_ROT_DEG := Vector3(8.0, 28.0, -22.0)

const QUICKHACK_SPECS: Dictionary = {
	&"hack_short_circuit": {
		"display_name": "Short-Circuit",
		"ram_cost": 2.0,
		"range_m": 35.0,
		"damage": 95.0,
		"stun_sec": 3.5,
		"tier": 1,
		"accent_color": Color(0.15, 0.88, 1.00, 1.0),
	},
	&"hack_optic_blind": {
		"display_name": "Optic Blind / Duo Spoof",
		"ram_cost": 2.0,
		"range_m": 40.0,
		"duration_sec": 10.0,
		"tier": 1,
		"accent_color": Color(1.00, 0.74, 0.14, 1.0),
	},
	&"hack_iff_frenzy": {
		"display_name": "IFF Frenzy (Group Project)",
		"ram_cost": 4.0,
		"range_m": 35.0,
		"duration_sec": 18.0,
		"tier": 2,
		"accent_color": Color(1.00, 0.22, 0.25, 1.0),
	},
	&"hack_can_hijack": {
		"display_name": "CAN-Bus Hijack",
		"ram_cost": 3.0,
		"range_m": 28.0,
		"unlock_duration_sec": 8.0,
		"tier": 1,
		"accent_color": Color(0.32, 0.68, 1.00, 1.0),
	},
}

@export var viewmodel_scale: float = 1.0
@export var hacking_enabled: bool = true

var _owner_player: Node3D = null
var _aim_camera: Camera3D = null

var _visor_active: bool = false
var _selected_quickhack: StringName = SchemasScript.HACK_SHORT_CIRCUIT
var _viewmodel_visible: bool = true

# Per-player Cyber-RAM state lives on THIS node (one deck per player, on every peer).
# GameState is only a mirror for the LOCAL player's deck (HUD/save compatibility), and every
# GameState read/write is guarded so a GameState that lacks these fields never crashes.
# Networking: enemy-affecting quickhacks are host-authoritative. The owning client validates
# locally, then calls rpc_id(1, _rpc_request_quickhack). The host re-validates against its copy
# of this deck (RAM, range, target), applies the hack, and syncs RAM back to the owner.
var _ram: float = 8.0
var _max_ram: float = 8.0
var _ram_regen_per_sec: float = DEFAULT_RAM_REGEN_PER_SEC
var _last_mirrored_ram: float = -1.0
var _last_mirrored_max: float = -1.0
var _local_controlled: bool = true
var _local_explicit: bool = false
var _ram_sync_timer: float = 0.0
const RAM_SYNC_INTERVAL_SEC: float = 1.0
const HOST_RANGE_SLACK_M: float = 6.0

## Test/tooling hook: when use_game_state is false the deck ignores /root/GameState entirely;
## when game_state_override is set it is used instead of /root/GameState.
var use_game_state: bool = true
var game_state_override: Node = null

# Weakpoint kill tracking for +1.5 Cyber-RAM restoration (deduped across direct & EventBus hooks)
var _recent_weakpoint_hits: Array[Dictionary] = []
var _last_direct_wp_award_frame: int = -1
var _last_wp_event_award_frame: int = -1

# Gauntlet viewmodel hierarchy & emissive materials
var _gauntlet_scale_pivot: Node3D = null
var _gauntlet_pose_pivot: Node3D = null
var _gauntlet_root: Node3D = null
var _antenna_tip: Marker3D = null
var _fpga_led_mat: StandardMaterial3D = null
var _oled_mat: StandardMaterial3D = null

var _execute_pulse_timer: float = 0.0
var _active_beams: Array[Dictionary] = []


func _ready() -> void:
	_build_gauntlet_viewmodel()

	var gs: Node = _game_state()
	if gs != null:
		var active_id: Variant = _gs_get(gs, "active_quickhack_id", null)
		if active_id is StringName and QUICKHACK_SPECS.has(active_id):
			_selected_quickhack = active_id
		_visor_active = bool(_gs_get(gs, "is_hack_mode_active", false))
	_pull_ram_from_game_state(true)

	_update_oled_material()
	_update_dynamic_materials()
	_apply_pose_immediate()
	_connect_event_bus()


func _exit_tree() -> void:
	var bus: Node = _event_bus()
	if bus != null:
		var cb := Callable(self, &"_on_enemy_eliminated")
		if bus.has_signal(&"enemy_eliminated") and bus.is_connected(&"enemy_eliminated", cb):
			bus.disconnect(&"enemy_eliminated", cb)
	for entry: Dictionary in _active_beams:
		var node_var: Variant = entry.get("node", null)
		if is_instance_valid(node_var) and node_var is Node:
			var beam_node: Node = node_var as Node
			if not beam_node.is_queued_for_deletion():
				beam_node.queue_free()
	_active_beams.clear()


func setup(owner_player: Node3D, aim_camera: Camera3D) -> void:
	_owner_player = owner_player
	_aim_camera = aim_camera
	_connect_event_bus()


func _connect_event_bus() -> void:
	var bus: Node = _event_bus()
	if bus == null or not bus.has_signal(&"enemy_eliminated"):
		return
	var cb := Callable(self, &"_on_enemy_eliminated")
	if not bus.is_connected(&"enemy_eliminated", cb):
		bus.connect(&"enemy_eliminated", cb)


func _game_state() -> Node:
	if not use_game_state:
		return null
	if game_state_override != null and is_instance_valid(game_state_override):
		return game_state_override
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


static func _gs_get(gs: Object, field: String, default_value: Variant) -> Variant:
	if gs == null or not is_instance_valid(gs) or not (field in gs):
		return default_value
	var v: Variant = gs.get(field)
	return default_value if v == null else v


static func _gs_set(gs: Object, field: String, value: Variant) -> bool:
	if gs == null or not is_instance_valid(gs) or not (field in gs):
		return false
	gs.set(field, value)
	return true


# ------------------------------------------------------------------------------
# Ownership / networking helpers
# ------------------------------------------------------------------------------

## Called by PlayerController.present_as_local(): remote copies never read this peer's input.
func set_local_controlled(local: bool) -> void:
	_local_controlled = local
	_local_explicit = true
	if local:
		_pull_ram_from_game_state(true)


func _is_networked() -> bool:
	if not is_inside_tree():
		return false
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	return mp.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _is_server() -> bool:
	return (not _is_networked()) or multiplayer.is_server()


func _my_peer() -> int:
	return multiplayer.get_unique_id() if _is_networked() else 1


## Peer id of the player that owns this deck (1 offline / when unknown).
func get_owner_peer() -> int:
	if _owner_player != null and is_instance_valid(_owner_player):
		if _owner_player.has_method(&"get_peer_id"):
			var pid: int = int(_owner_player.call(&"get_peer_id"))
			if pid > 0:
				return pid
		var nm: String = String(_owner_player.name)
		if nm.is_valid_int() and int(nm) > 0:
			return int(nm)
		return _owner_player.get_multiplayer_authority()
	return get_multiplayer_authority()


## True when this deck belongs to the player controlled on THIS peer.
func is_local_deck() -> bool:
	if _local_explicit:
		return _local_controlled
	if not _is_networked():
		return true
	return get_owner_peer() == _my_peer()


## Local deck only: adopt GameState RAM values (startup, or when other systems such as saves,
## shop upgrades or set_cyber_ram changed the mirror since we last wrote it).
func _pull_ram_from_game_state(force: bool = false) -> void:
	if not is_local_deck():
		return
	var gs: Node = _game_state()
	if gs == null:
		return
	var gmax: Variant = _gs_get(gs, "max_cyber_ram", null)
	if (gmax is float or gmax is int) and is_finite(float(gmax)):
		if force or absf(float(gmax) - _last_mirrored_max) > 1e-4:
			_max_ram = clampf(float(gmax), 1.0, MAX_CYBER_RAM_CAP)
			_last_mirrored_max = float(gmax)
	var gram: Variant = _gs_get(gs, "cyber_ram", null)
	if (gram is float or gram is int) and is_finite(float(gram)):
		if force or absf(float(gram) - _last_mirrored_ram) > 1e-4:
			_ram = clampf(float(gram), 0.0, _max_ram)
			_last_mirrored_ram = float(gram)
	var grate: Variant = _gs_get(gs, "cyber_ram_regen_per_sec", null)
	if (grate is float or grate is int) and is_finite(float(grate)):
		_ram_regen_per_sec = maxf(0.0, float(grate))


## Write the per-player RAM to the GameState mirror (local deck only) and notify the HUD.
func _publish_ram() -> void:
	_ram = clampf(_ram, 0.0, _max_ram)
	if not is_local_deck():
		return
	var gs: Node = _game_state()
	var mirrored: bool = false
	if gs != null:
		_gs_set(gs, "max_cyber_ram", _max_ram)
		if gs.has_method(&"set_cyber_ram") and ("cyber_ram" in gs):
			gs.call(&"set_cyber_ram", _ram)  # emits EventBus.cyber_ram_changed
			mirrored = true
		elif _gs_set(gs, "cyber_ram", _ram):
			pass
		_last_mirrored_ram = float(_gs_get(gs, "cyber_ram", _ram))
		_last_mirrored_max = float(_gs_get(gs, "max_cyber_ram", _max_ram))
	if not mirrored:
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"cyber_ram_changed"):
			bus.emit_signal(&"cyber_ram_changed", _ram, _max_ram)


func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


## Audio: AudioDirector is the single playback path (docs/pve/requests/audio_to_weapons_double_triggers.md §1).
func _audio() -> Node:
	return get_node_or_null(^"/root/AudioDirector") if is_inside_tree() else null


func _play_sfx_2d(patch_id: StringName, volume_db: float = 0.0) -> void:
	var ad: Node = _audio()
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", patch_id, null, {"volume_db": volume_db} if volume_db != 0.0 else {})


func _play_sfx_3d(patch_id: StringName, world_pos: Vector3, volume_db: float = 0.0, _pitch_scale: float = 1.0) -> void:
	var ad: Node = _audio()
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", patch_id, world_pos if world_pos.is_finite() else null, {"volume_db": volume_db} if volume_db != 0.0 else {})


# ==============================================================================
# Public API (sub_orch_m3a/SCOPE.md & Explorer 2 Blueprint)
# ==============================================================================

func set_hacking_enabled(enabled: bool) -> void:
	hacking_enabled = enabled
	if not hacking_enabled and _visor_active:
		toggle_visor(false)


func set_controls_enabled(enabled: bool) -> void:
	set_hacking_enabled(enabled)


func set_viewmodel_visible(visible_flag: bool) -> void:
	_viewmodel_visible = visible_flag
	if _gauntlet_scale_pivot != null:
		_gauntlet_scale_pivot.visible = visible_flag


func get_gauntlet_mesh_node() -> Node3D:
	return _gauntlet_root


func is_visor_active() -> bool:
	return _visor_active


func toggle_visor(force_state: Variant = null) -> bool:
	var next_state: bool = (not _visor_active) if force_state == null else bool(force_state)
	if next_state and not hacking_enabled:
		return _visor_active

	var gs: Node = _game_state() if is_local_deck() else null
	if next_state == _visor_active:
		_gs_set(gs, "is_hack_mode_active", _visor_active)
		return _visor_active

	_visor_active = next_state
	_gs_set(gs, "is_hack_mode_active", _visor_active)

	if is_local_deck():
		# Exactly one play via AudioDirector; AudioSynthesizer no longer reacts to hack_mode_toggled.
		_play_sfx_2d(&"sfx_hack_visor_on" if _visor_active else &"sfx_hack_visor_off")
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"hack_mode_toggled"):
			bus.emit_signal(&"hack_mode_toggled", _visor_active)
	return _visor_active


func get_selected_quickhack() -> StringName:
	return _selected_quickhack


func select_quickhack(hack_id: StringName, bypass_unlock: bool = false) -> bool:
	if not QUICKHACK_SPECS.has(hack_id):
		return false
	if not bypass_unlock and not _is_quickhack_unlocked(hack_id):
		return false

	_selected_quickhack = hack_id
	var ram_cost: float = _get_quickhack_ram_cost(hack_id)
	var gs: Node = _game_state() if is_local_deck() else null
	var bus_sel: Node = _event_bus() if is_local_deck() else null
	if gs != null and gs.has_method(&"has_quickhack") and bool(gs.call(&"has_quickhack", hack_id)) and gs.has_method(&"set_active_quickhack"):
		# GameState.set_active_quickhack ALREADY emits EventBus.quickhack_selected ONCE.
		gs.call(&"set_active_quickhack", hack_id)
	else:
		_gs_set(gs, "active_quickhack_id", hack_id)
		if bus_sel != null and bus_sel.has_signal(&"quickhack_selected"):
			bus_sel.emit_signal(&"quickhack_selected", hack_id, ram_cost)

	_update_oled_material()
	return true


func cycle_quickhack(step: int = 1) -> StringName:
	var unlocked: Array[StringName] = _get_unlocked_quickhacks()
	if unlocked.is_empty():
		return _selected_quickhack
	var idx: int = unlocked.find(_selected_quickhack)
	if idx < 0:
		idx = 0
	var count: int = unlocked.size()
	var dir_step: int = 1 if step >= 0 else -1
	var next_id: StringName = unlocked[(idx + dir_step + count) % count]
	select_quickhack(next_id, false)
	return _selected_quickhack


func get_ram_state() -> Dictionary:
	_pull_ram_from_game_state()
	return {
		"current": _ram,
		"max": _max_ram,
		"regen_per_sec": _ram_regen_per_sec,
		"visor_active": _visor_active,
		"selected_quickhack": _selected_quickhack,
	}


func upgrade_max_ram(amount: float = 2.0) -> float:
	var delta_ram: float = amount if (is_finite(amount) and amount > 0.0) else 0.0
	_pull_ram_from_game_state()
	_max_ram = clampf(_max_ram + delta_ram, 1.0, MAX_CYBER_RAM_CAP)
	_ram = clampf(_ram, 0.0, _max_ram)
	_publish_ram()
	_sync_ram_to_owner()
	return _max_ram


func register_weakpoint_hit(target: Node, world_pos: Vector3) -> void:
	var fallback_pos: Vector3 = global_position if is_inside_tree() else position
	var safe_pos: Vector3 = world_pos if world_pos.is_finite() else fallback_pos
	var tid: int = target.get_instance_id() if target != null and is_instance_valid(target) else 0
	if tid != 0:
		clear_weakpoint_hit(target)
	_recent_weakpoint_hits.append({
		"target_id": tid,
		"target_ref": weakref(target) if tid != 0 else null,
		"pos": safe_pos,
		"time_ms": Time.get_ticks_msec(),
	})
	if _recent_weakpoint_hits.size() > 16:
		_recent_weakpoint_hits.pop_front()


func clear_weakpoint_hit(target: Node) -> void:
	if target == null or not is_instance_valid(target):
		return
	var tid: int = target.get_instance_id()
	for i: int in range(_recent_weakpoint_hits.size() - 1, -1, -1):
		if int(_recent_weakpoint_hits[i].get("target_id", 0)) == tid:
			_recent_weakpoint_hits.remove_at(i)


func notify_weakpoint_kill_from_source() -> void:
	var cur_frame: int = Engine.get_physics_frames()
	if _last_wp_event_award_frame == cur_frame:
		return
	_last_direct_wp_award_frame = cur_frame
	add_weakpoint_kill_ram()


func add_weakpoint_kill_ram() -> void:
	_recent_weakpoint_hits.clear()
	# Networked: RAM is host-authoritative; the host's copy of this deck awards and syncs.
	if not _is_server():
		return
	_pull_ram_from_game_state()
	if _ram < _max_ram - 1e-4:
		_ram = clampf(_ram + WEAKPOINT_KILL_RAM_BONUS, 0.0, _max_ram)
		_publish_ram()
		_sync_ram_to_owner()


func find_hack_target(max_range: float = 40.0) -> Node3D:
	var hit_info: Dictionary = _raycast_hack_target(max_range)
	return hit_info.get("target", null) as Node3D


func execute_quickhack(hack_id: Variant = _ARG_UNSET, target_override: Variant = _ARG_UNSET) -> bool:
	if not hacking_enabled:
		return false

	# Resolve dual-order optional 0/1/2-arg call conventions with strict validation:
	#   - 0-arg: () -> _selected_quickhack + raycast
	#   - 1-arg: (Node3D target) | (StringName/String hack_id) | (null -> reject)
	#   - 2-arg: (hack_id, target) OR (target, hack_id); explicit null target -> reject
	var arg0_set: bool = not (typeof(hack_id) == TYPE_STRING_NAME and (hack_id as StringName) == _ARG_UNSET)
	var arg1_set: bool = not (typeof(target_override) == TYPE_STRING_NAME and (target_override as StringName) == _ARG_UNSET)

	var resolved_hack_id: StringName = _selected_quickhack
	var has_explicit_target: bool = false
	var resolved_target: Node3D = null

	if not arg0_set and not arg1_set:
		resolved_hack_id = _selected_quickhack
	elif arg0_set and not arg1_set:
		if hack_id == null:
			_play_sfx_2d(&"sfx_hack_error")
			return false
		if hack_id is StringName or hack_id is String:
			resolved_hack_id = StringName(hack_id)
		elif is_instance_valid(hack_id) and hack_id is Node3D:
			resolved_hack_id = _selected_quickhack
			has_explicit_target = true
			resolved_target = hack_id as Node3D
		else:
			_play_sfx_2d(&"sfx_hack_error")
			return false
	elif not arg0_set and arg1_set:
		has_explicit_target = true
		if not is_instance_valid(target_override) or not (target_override is Node3D):
			_play_sfx_2d(&"sfx_hack_error")
			return false
		resolved_target = target_override as Node3D
	else:
		has_explicit_target = true
		if hack_id is StringName or hack_id is String:
			resolved_hack_id = StringName(hack_id)
			if not is_instance_valid(target_override) or not (target_override is Node3D):
				_play_sfx_2d(&"sfx_hack_error")
				return false
			resolved_target = target_override as Node3D
		elif target_override is StringName or target_override is String:
			resolved_hack_id = StringName(target_override)
			if not is_instance_valid(hack_id) or not (hack_id is Node3D):
				_play_sfx_2d(&"sfx_hack_error")
				return false
			resolved_target = hack_id as Node3D
		else:
			_play_sfx_2d(&"sfx_hack_error")
			return false

	# 1. Strict spec & unlock validation (NEVER fall back to _selected_quickhack)
	if resolved_hack_id == &"" or not QUICKHACK_SPECS.has(resolved_hack_id):
		_play_sfx_2d(&"sfx_hack_error")
		return false
	if not _is_quickhack_unlocked(resolved_hack_id):
		_play_sfx_2d(&"sfx_hack_error")
		return false

	var spec: Dictionary = QUICKHACK_SPECS.get(resolved_hack_id, {})
	if spec.is_empty():
		return false

	var ram_cost: float = _get_quickhack_ram_cost(resolved_hack_id)
	var max_range: float = float(spec.get("range_m", 35.0))
	var aim: Dictionary = _get_aim_ray_basis()
	var origin: Vector3 = aim["origin"]

	# 2. Target resolution & range validation
	var target: Node3D = null
	var hit_pos: Vector3 = Vector3.ZERO
	if has_explicit_target:
		if resolved_target == null or not is_instance_valid(resolved_target) or not resolved_target.is_inside_tree():
			_play_sfx_2d(&"sfx_hack_error")
			return false
		target = resolved_target
		hit_pos = target.global_position
	else:
		var hit_info: Dictionary = _raycast_hack_target(max_range)
		target = hit_info.get("target", null) as Node3D
		hit_pos = hit_info.get("hit_pos", Vector3.ZERO)

	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		_play_sfx_2d(&"sfx_hack_error")
		return false

	if not origin.is_finite() or not target.global_position.is_finite():
		_play_sfx_2d(&"sfx_hack_error")
		return false

	var dist_to_target: float = origin.distance_to(target.global_position)
	var dist_to_hit: float = origin.distance_to(hit_pos) if hit_pos != Vector3.ZERO else dist_to_target
	if not is_finite(dist_to_target) or not is_finite(dist_to_hit) or minf(dist_to_target, dist_to_hit) > max_range + 0.5:
		_play_sfx_2d(&"sfx_hack_error")
		return false

	# 3. Affordability check BEFORE side effects
	var cur_ram: float = _get_current_ram()
	if cur_ram + 1e-5 < ram_cost:
		_play_sfx_2d(&"sfx_hack_error")
		return false

	# 3b. Networked client: the host applies enemy-affecting hacks. Send a request and let the
	#     host's copy of this deck re-validate, apply, and sync RAM back (see _rpc_request_quickhack).
	if not _is_server():
		if not target.is_inside_tree():
			return false
		rpc_id(1, &"_rpc_request_quickhack", resolved_hack_id, target.get_path())
		_execute_pulse_timer = 0.22
		return true

	return _commit_quickhack(resolved_hack_id, target, hit_pos, origin)


## Host/offline: apply an already-validated quickhack, consume RAM, spawn FX, notify.
func _commit_quickhack(resolved_hack_id: StringName, target: Node3D, hit_pos: Vector3, origin: Vector3) -> bool:
	var spec: Dictionary = QUICKHACK_SPECS.get(resolved_hack_id, {})
	var ram_cost: float = _get_quickhack_ram_cost(resolved_hack_id)
	if spec.is_empty() or target == null or not is_instance_valid(target):
		return false
	# 4. Build canonical quickhack parameter payload & cache target coordinates BEFORE
	#    apply_quickhack (fatal hacks may remove_child/queue_free the target synchronously!).
	var wetness: float = _get_effective_rain_wetness()
	var params: Dictionary = _build_quickhack_params(resolved_hack_id, wetness, false)
	var target_world: Vector3 = target.global_position if target.is_inside_tree() else hit_pos
	if not target_world.is_finite():
		target_world = origin
	var primary_id: int = target.get_instance_id()

	# 5. Reserve RAM BEFORE applying (adversarial review P1): a re-entrant or repeated request can never
	#    apply an effect it has not paid for. Refunded below if the target rejects the hack.
	if not _consume_ram(ram_cost):
		_play_sfx_2d(&"sfx_hack_error")
		return false

	# 6. Dispatch to target; refund the reserved RAM if the target rejects the hack.
	var accepted: bool = _apply_quickhack_to_target(target, resolved_hack_id, params)
	if not accepted:
		_refund_ram(ram_cost)
		_play_sfx_2d(&"sfx_hack_error")
		return false

	# 7. Short-Circuit wet rain-puddle arc (rain_wetness > 0.4 -> up to 3 nearby enemies within 10m)
	if resolved_hack_id == SchemasScript.HACK_SHORT_CIRCUIT and wetness > RAIN_WETNESS_THRESHOLD:
		_execute_rain_puddle_arc(primary_id, target_world, wetness)

	# 8. Gauntlet pulse, Layer-1 targeting beam, SFX & EventBus.hack_executed
	var emit_target: Node = target if is_instance_valid(target) else null
	_present_quickhack_fx(resolved_hack_id, target_world, emit_target)
	if _is_networked():
		rpc(&"_rpc_quickhack_fx", resolved_hack_id, target_world)
		_sync_ram_to_owner()
	return true


func _present_quickhack_fx(hack_id: StringName, target_world: Vector3, emit_target: Node) -> void:
	var spec: Dictionary = QUICKHACK_SPECS.get(hack_id, {})
	_execute_pulse_timer = 0.22
	var beam_origin: Vector3 = _get_antenna_world_position()
	var accent: Color = spec.get("accent_color", COL_CRYO_CYAN)
	_spawn_world_beam(beam_origin, target_world + Vector3.UP * 0.6, 0.015, accent, 3.4, BEAM_DURATION_SEC)

	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"hack_executed"):
		bus.emit_signal(&"hack_executed", emit_target, hack_id)
	else:
		var sfx_id: StringName = (
			&"sfx_hack_short_circuit"
			if hack_id == SchemasScript.HACK_SHORT_CIRCUIT
			else &"sfx_hack_execute"
		)
		_play_sfx_3d(sfx_id, target_world)


# ==============================================================================
# Host-authoritative quickhack RPCs
# ==============================================================================

## Owner client -> host. Host re-validates sender, target, range and RAM on ITS copy of this deck.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_quickhack(hack_id: StringName, target_path: NodePath) -> void:
	if not _is_networked() or not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != get_owner_peer() or not _host_owner_can_hack():
		_reject_quickhack(sender, hack_id)
		return
	if not QUICKHACK_SPECS.has(hack_id):
		_reject_quickhack(sender, hack_id)
		return
	var target: Node3D = get_node_or_null(target_path) as Node3D
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		_reject_quickhack(sender, hack_id)
		return
	var origin: Vector3 = _host_quickhack_origin()
	if not _host_validate_quickhack(hack_id, target, origin):
		_reject_quickhack(sender, hack_id)
		return
	if _get_current_ram() + 1e-5 < _get_quickhack_ram_cost(hack_id):
		_reject_quickhack(sender, hack_id)
		return
	if not _commit_quickhack(hack_id, target, target.global_position, origin):
		_reject_quickhack(sender, hack_id)


func _reject_quickhack(sender: int, hack_id: StringName) -> void:
	if sender > 0 and sender != _my_peer():
		rpc_id(sender, &"_rpc_quickhack_rejected", hack_id, _ram, _max_ram)


## Host gate for a remote owner's quickhack request (LAN probe finding). On the host, a REMOTE player's deck copy
## always has hacking_enabled=false (PlayerController enables it only for the locally controlled player), so the
## copy's local flag can't gate remote requests. Gate on the owning player's server-side state instead:
## valid + in tree, alive (not downed/dead), can_use_weapons() (not driving / carrying / reviving), not in a vehicle.
## A deck owned by the host's own player keeps using its local hacking_enabled. The modal-UI gate stays client-side.
func _host_owner_can_hack() -> bool:
	if _owner_player == null or not is_instance_valid(_owner_player) or not _owner_player.is_inside_tree():
		return false
	if get_owner_peer() == _my_peer():
		return hacking_enabled
	if _owner_player.has_method(&"is_alive") and not bool(_owner_player.call(&"is_alive")):
		return false
	if _owner_player.has_method(&"is_downed") and bool(_owner_player.call(&"is_downed")):
		return false
	if _owner_player.has_method(&"can_use_weapons") and not bool(_owner_player.call(&"can_use_weapons")):
		return false
	if _is_player_in_vehicle():
		return false
	return true


## Host: world position the owner hacks from (feet). Falls back to the aim ray when the owner is gone.
func _host_quickhack_origin() -> Vector3:
	if _owner_player != null and is_instance_valid(_owner_player) and _owner_player.is_inside_tree():
		return _owner_player.global_position
	return _get_aim_ray_basis()["origin"]


## Host-side re-validation of a remote quickhack request (adversarial review P0-4). No side effects
## except the GameState freeroam auto-unlock inside _is_quickhack_unlocked (same as the client path).
func _host_validate_quickhack(hack_id: StringName, target: Node3D, origin: Vector3) -> bool:
	if not QUICKHACK_SPECS.has(hack_id):
		return false
	if not _is_quickhack_unlocked(hack_id):
		return false
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return false
	if not _is_hostable_hack_target(target):
		return false
	var spec: Dictionary = QUICKHACK_SPECS.get(hack_id, {})
	var max_range: float = float(spec.get("range_m", 35.0)) + HOST_RANGE_SLACK_M
	var tpos: Vector3 = target.global_position
	if not origin.is_finite() or not tpos.is_finite() or origin.distance_to(tpos) > max_range:
		return false
	return _host_has_los(origin + Vector3.UP * 1.5, target)


## Players (any player, incl. the owner) are never valid quickhack targets. Valid targets are in the
## enemies/hackable/vehicles groups (plus boss groups), or explicitly opt in by implementing apply_quickhack.
func _is_hostable_hack_target(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target == _owner_player or target.is_in_group(&"player"):
		return false
	for grp: StringName in [&"enemies", &"hackable", &"vehicles", &"boss", &"bosses", &"boss_part"]:
		if target.is_in_group(grp):
			return true
	return target.has_method(&"apply_quickhack")


## Line of sight on WORLD_STATIC (layer 1) from `from` to the target's chest or knees. A ray that hits
## the target itself counts as clear. No physics space (pure-logic tests) counts as clear.
func _host_has_los(from: Vector3, target: Node3D) -> bool:
	if target == null or not is_instance_valid(target) or not is_inside_tree():
		return false
	var w3d: World3D = get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return true
	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state
	var exclude_rids: Array[RID] = []
	if _owner_player != null and is_instance_valid(_owner_player) and _owner_player is CollisionObject3D:
		exclude_rids.append((_owner_player as CollisionObject3D).get_rid())
	if target is CollisionObject3D:
		exclude_rids.append((target as CollisionObject3D).get_rid())
	var tpos: Vector3 = target.global_position
	var points: Array[Vector3] = [tpos + Vector3.UP * 0.9, tpos + Vector3.UP * 0.3]
	if target.has_method(&"body_point"):
		var bp: Variant = target.call(&"body_point")
		if bp is Vector3 and (bp as Vector3).is_finite():
			points.push_front(bp as Vector3)
	for to: Vector3 in points:
		if not from.is_finite() or not to.is_finite():
			continue
		var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
			from, to, PhysicsLayersScript.WORLD_STATIC, exclude_rids, false, true
		)
		var hit: Dictionary = space_state.intersect_ray(query)
		if hit.is_empty():
			return true
		if _resolve_hack_collider(hit.get("collider", null)) == target:
			return true
	return false


## Host -> owner: request refused (out of RAM/range, target gone). Resync RAM and buzz.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_quickhack_rejected(_hack_id: StringName, ram: float, max_ram: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_apply_ram_sync(ram, max_ram)
	if is_local_deck():
		_play_sfx_2d(&"sfx_hack_error")


## Host -> everyone: cosmetic beam/pulse for an applied hack (no gameplay effect on clients).
@rpc("any_peer", "call_remote", "unreliable")
func _rpc_quickhack_fx(hack_id: StringName, target_world: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not QUICKHACK_SPECS.has(hack_id):
		return
	if not target_world.is_finite():
		return
	_present_quickhack_fx(hack_id, target_world, null)


## Host -> owner: authoritative RAM for this deck.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_ram_sync(ram: float, max_ram: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_apply_ram_sync(ram, max_ram)


func _apply_ram_sync(ram: float, max_ram: float) -> void:
	if not is_finite(ram) or not is_finite(max_ram):
		return
	_max_ram = clampf(max_ram, 1.0, MAX_CYBER_RAM_CAP)
	_ram = clampf(ram, 0.0, _max_ram)
	_publish_ram()


## Host only: push this deck's RAM to its owning client (no-op offline / for the host's own deck).
func _sync_ram_to_owner() -> void:
	if not _is_networked() or not multiplayer.is_server():
		return
	var owner_peer: int = get_owner_peer()
	if owner_peer <= 1 or owner_peer == _my_peer():
		return
	if not multiplayer.get_peers().has(owner_peer):
		return
	rpc_id(owner_peer, &"_rpc_ram_sync", _ram, _max_ram)


# ==============================================================================
# Input, Passive RAM Regen & Pose Animation Loops
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	# Only the deck of the player controlled on THIS peer reads input.
	if not is_local_deck():
		return
	if not hacking_enabled or _is_player_in_vehicle():
		return
	# Modal UIs (Settings, shop, etc.) own input while open.
	if is_inside_tree() and not get_tree().get_nodes_in_group(&"modal_ui").is_empty():
		return
	var settings: Node = get_node_or_null(^"/root/Settings")
	if settings != null and settings.has_method(&"is_menu_open") and bool(settings.call(&"is_menu_open")):
		return

	if event.is_action_pressed(&"hack_visor"):
		toggle_visor()
	elif event.is_action_pressed(&"hack_cycle"):
		cycle_quickhack(1)
	elif event.is_action_pressed(&"hack_execute"):
		execute_quickhack()
	elif _visor_active and event.is_action_pressed(&"weapon_next"):
		cycle_quickhack(1)
		get_viewport().set_input_as_handled()
	elif _visor_active and event.is_action_pressed(&"weapon_prev"):
		cycle_quickhack(-1)
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	_step_ram_regen(delta)
	_prune_weakpoint_hits()
	_step_active_beams(delta)


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	if _execute_pulse_timer > 0.0:
		_execute_pulse_timer = maxf(0.0, _execute_pulse_timer - delta)

	_update_gauntlet_pose(delta)
	_update_dynamic_materials()


func _step_ram_regen(delta: float) -> void:
	var local: bool = is_local_deck()
	var gs: Node = _game_state() if local else null
	if local:
		_pull_ram_from_game_state()
	if gs != null:
		var upgrades_var: Variant = _gs_get(gs, "upgrades", null)
		var cap_tier: int = 0
		if upgrades_var is Dictionary:
			cap_tier = maxi(0, int((upgrades_var as Dictionary).get("ram_capacitor_tier", 0)))
		var is_fr: bool = bool(_gs_get(gs, "is_freeroam", false))
		var base_cap: float = 12.0 if is_fr else 8.0
		var upgraded_cap: float = clampf(maxf(_max_ram, base_cap + float(cap_tier) * 2.0), 1.0, MAX_CYBER_RAM_CAP)
		if absf(upgraded_cap - _max_ram) > 1e-4:
			_max_ram = upgraded_cap
			_publish_ram()

	# Host periodically pushes authoritative RAM to remote owners (cheap, reliable, 1 Hz).
	if _is_networked() and multiplayer.is_server() and not local:
		_ram_sync_timer -= delta
		if _ram_sync_timer <= 0.0:
			_ram_sync_timer = RAM_SYNC_INTERVAL_SEC
			_sync_ram_to_owner()

	# Passive regen ONLY while below max (prevents idle cyber_ram_changed spam!).
	if _ram < _max_ram - 1e-4 and _ram_regen_per_sec > 0.0:
		var boost_mult: float = 1.0
		if gs != null and gs.has_method(&"get_cyber_ram_regen_multiplier"):
			var m: float = float(gs.call(&"get_cyber_ram_regen_multiplier"))
			if is_finite(m) and m > 1.0:
				boost_mult = m
		_ram = clampf(_ram + _ram_regen_per_sec * boost_mult * delta, 0.0, _max_ram)
		_publish_ram()


func _is_tracked_target_alive(obj: Object) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for prop_name: StringName in [&"hp", &"current_hp", &"health"]:
		var raw_val: Variant = obj.get(prop_name)
		if (raw_val is float or raw_val is int) and float(raw_val) > 0.0:
			return true
	if obj.has_method(&"is_alive") and bool(obj.call(&"is_alive")):
		return true
	return false


func _on_enemy_eliminated(_enemy_type: StringName, world_pos: Vector3, _bounty_credits: int) -> void:
	var cur_frame: int = Engine.get_physics_frames()
	if _last_direct_wp_award_frame == cur_frame:
		return
	if _recent_weakpoint_hits.is_empty():
		return
	var now_ms: int = Time.get_ticks_msec()
	for i: int in range(_recent_weakpoint_hits.size() - 1, -1, -1):
		var entry: Dictionary = _recent_weakpoint_hits[i]
		var age_ms: int = now_ms - int(entry.get("time_ms", 0))
		if age_ms > WEAKPOINT_HIT_WINDOW_MSEC:
			_recent_weakpoint_hits.remove_at(i)
			continue
		var ref_var: Variant = entry.get("target_ref", null)
		if ref_var is WeakRef:
			var ref_obj: Object = (ref_var as WeakRef).get_ref()
			if ref_obj == null:
				_recent_weakpoint_hits.remove_at(i)
				continue
			if _is_tracked_target_alive(ref_obj):
				continue
		var hit_pos: Vector3 = entry.get("pos", Vector3.ZERO)
		if hit_pos.distance_to(world_pos) <= 5.0:
			_recent_weakpoint_hits.remove_at(i)
			_last_wp_event_award_frame = cur_frame
			add_weakpoint_kill_ram()
			return


func _prune_weakpoint_hits() -> void:
	if _recent_weakpoint_hits.is_empty():
		return
	var now_ms: int = Time.get_ticks_msec()
	for i: int in range(_recent_weakpoint_hits.size() - 1, -1, -1):
		var age_ms: int = now_ms - int(_recent_weakpoint_hits[i].get("time_ms", 0))
		if age_ms > WEAKPOINT_HIT_WINDOW_MSEC:
			_recent_weakpoint_hits.remove_at(i)


# ==============================================================================
# Quickhack Logic, Rain Arc & Raycast Target Resolution
# ==============================================================================

func _is_quickhack_unlocked(hack_id: StringName) -> bool:
	if not QUICKHACK_SPECS.has(hack_id):
		return false
	var gs: Node = _game_state()
	if gs == null or not gs.has_method(&"has_quickhack"):
		return true
	if bool(gs.call(&"has_quickhack", hack_id)):
		return true
	if bool(_gs_get(gs, "is_freeroam", false)):
		if gs.has_method(&"unlock_quickhack"):
			gs.call(&"unlock_quickhack", hack_id)
		return true
	if hack_id == SchemasScript.HACK_IFF_FRENZY:
		if gs.has_method(&"is_mission_completed") and bool(gs.call(&"is_mission_completed", SchemasScript.MISSION_M03)):
			if gs.has_method(&"unlock_quickhack"):
				gs.call(&"unlock_quickhack", hack_id)
			return true
	return false


func _get_unlocked_quickhacks() -> Array[StringName]:
	var out: Array[StringName] = []
	for hid: StringName in SchemasScript.ALL_QUICKHACK_IDS:
		if _is_quickhack_unlocked(hid):
			out.append(hid)
	return out


func _get_quickhack_ram_cost(hack_id: StringName) -> float:
	if SchemasScript.QUICKHACK_RAM_COSTS.has(hack_id):
		return float(SchemasScript.QUICKHACK_RAM_COSTS[hack_id])
	var spec: Dictionary = QUICKHACK_SPECS.get(hack_id, {})
	return float(spec.get("ram_cost", 2.0))


func _get_current_ram() -> float:
	_pull_ram_from_game_state()
	return _ram


func _consume_ram(cost: float) -> bool:
	_pull_ram_from_game_state()
	if not is_finite(_ram):
		_ram = 0.0
	if _ram + 1e-5 < cost:
		return false
	_ram = clampf(_ram - cost, 0.0, _max_ram)
	_publish_ram()
	return true


func _refund_ram(cost: float) -> void:
	if not is_finite(cost) or cost <= 0.0:
		return
	_pull_ram_from_game_state()
	if not is_finite(_ram):
		_ram = 0.0
	_ram = clampf(_ram + cost, 0.0, _max_ram)
	_publish_ram()


func _build_quickhack_params(hack_id: StringName, wetness: float, is_rain_arc: bool) -> Dictionary:
	match hack_id:
		SchemasScript.HACK_SHORT_CIRCUIT:
			return {
				"damage": 95.0,
				"stun_sec": 3.5,
				"rain_wetness": wetness,
				"is_rain_arc": is_rain_arc,
				"arc_handled_by_caller": true,
			}
		SchemasScript.HACK_OPTIC_BLIND:
			return {
				"duration_sec": 10.0,
				"unlock_door": true,
				"drop_bollard": true,
			}
		SchemasScript.HACK_IFF_FRENZY:
			return {
				"duration_sec": 18.0,
				"friendly_fire": true,
			}
		SchemasScript.HACK_CAN_HIJACK:
			return {
				"brake_force": 1.0,
				"unlock_duration_sec": 8.0,
				"hijack": true,
			}
	return {}


func _apply_quickhack_to_target(target: Node3D, hack_id: StringName, params: Dictionary) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	# PvE: quickhacks never affect players (owner or teammates), on any path.
	if target == _owner_player or target.is_in_group(&"player"):
		return false
	if target.has_method(&"apply_quickhack"):
		# The target applies its own effect (EnemyBase: apply_emp(stun, dmg, source)). Credit the
		# resulting damage/kill to the owner through the WeaponContext event path.
		var hp_before: float = _read_target_health(target)
		var was_alive: bool = _target_alive(target)
		var hit_pos: Vector3 = target.global_position if target.is_inside_tree() else Vector3.ZERO
		var ok: bool = bool(target.call(&"apply_quickhack", hack_id, _owner_player, params))
		if ok and was_alive:
			var dealt: float = 0.0
			if is_instance_valid(target) and hp_before >= 0.0:
				var hp_after: float = _read_target_health(target)
				if hp_after >= 0.0:
					dealt = maxf(hp_before - hp_after, 0.0)
			var killed: bool = not _target_alive(target)
			if dealt > 0.0 or killed:
				_credit_quickhack_damage(target, dealt, killed, hit_pos)
		return ok

	# Clean fallbacks for lightweight mock/prop targets without apply_quickhack
	if hack_id == SchemasScript.HACK_SHORT_CIRCUIT:
		var dmg: float = float(params.get("damage", 95.0))
		var stun: float = float(params.get("stun_sec", 3.5))
		if target.has_method(&"apply_damage"):
			# Damage through WeaponContext.deal_damage (refuses players/dead, emits damage_dealt + kill feed).
			var ctx: RefCounted = _make_hack_context()
			if ctx != null:
				ctx.call(&"deal_damage", target, dmg, &"emp", target.global_position, false, {"no_procs": true, "no_crit": true, "source": _owner_player})
			if is_instance_valid(target) and target.has_method(&"apply_emp"):
				target.call(&"apply_emp", stun, 0.0, _owner_player)
			return true
		if target.has_method(&"apply_emp"):
			# Legacy EMP-only target: it applies the damage itself; credit it via the event path.
			var hp_b: float = _read_target_health(target)
			var pos_b: Vector3 = target.global_position if target.is_inside_tree() else Vector3.ZERO
			target.call(&"apply_emp", stun, dmg, _owner_player)
			var dealt_b: float = dmg
			if is_instance_valid(target) and hp_b >= 0.0:
				var hp_a: float = _read_target_health(target)
				if hp_a >= 0.0:
					dealt_b = maxf(hp_b - hp_a, 0.0)
			_credit_quickhack_damage(target, dealt_b, not _target_alive(target), pos_b)
			return true
	elif hack_id == SchemasScript.HACK_OPTIC_BLIND:
		if target.has_method(&"unlock"):
			target.call(&"unlock")
			return true
		if target.has_method(&"interact"):
			target.call(&"interact", _owner_player)
			return true
	return false


const _WEAPON_CONTEXT_PATH := "res://entities/weapons/WeaponContext.gd"


## WeaponContext for quickhack damage/kill credit: owner = this deck's player, deterministic (no crits/procs).
func _make_hack_context() -> RefCounted:
	var wc: Variant = load(_WEAPON_CONTEXT_PATH)
	if wc == null:
		return null
	var ctx: RefCounted = (wc as GDScript).call(&"make", null, _owner_player if is_instance_valid(_owner_player) else null, &"cyberdeck", {"name": "Cyberdeck"}) as RefCounted
	if ctx == null:
		return null
	ctx.set(&"deterministic", true)
	ctx.set(&"peer_id", get_owner_peer())
	return ctx


## Emits damage_dealt (and kill feed on a kill) credited to the owner for damage a target applied itself.
func _credit_quickhack_damage(target: Node, dealt: float, killed: bool, pos: Vector3) -> void:
	var ctx: RefCounted = _make_hack_context()
	if ctx == null:
		return
	var t: Node = target if is_instance_valid(target) else null
	if t == null:
		return
	if dealt > 0.0 and ctx.has_method(&"_emit_damage_dealt"):
		ctx.call(&"_emit_damage_dealt", t, dealt, false, pos)
	if killed and ctx.has_method(&"_on_kill"):
		ctx.call(&"_on_kill", t, false, {})


func _target_alive(t: Object) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if t is Node and (t as Node).is_queued_for_deletion():
		return false
	if t.has_method(&"is_alive"):
		return bool(t.call(&"is_alive"))
	var dead: Variant = t.get(&"is_dead")
	if dead is bool:
		return not bool(dead)
	return true


## Current HP of a target, or -1 when it exposes none.
func _read_target_health(t: Object) -> float:
	if t == null or not is_instance_valid(t):
		return -1.0
	if t.has_method(&"get_health"):
		var v: Variant = t.call(&"get_health")
		if v is float or v is int:
			return float(v)
	for key: StringName in [&"health", &"current_health", &"hp"]:
		var p: Variant = t.get(key)
		if p is float or p is int:
			return float(p)
	return -1.0


func _execute_rain_puddle_arc(primary_id: int, origin_pos: Vector3, wetness: float) -> void:
	if not is_inside_tree() or not origin_pos.is_finite():
		return
	var player_id: int = _owner_player.get_instance_id() if _owner_player != null else -1

	var candidates: Array[Node3D] = []
	var seen_ids: Dictionary = {primary_id: true, player_id: true}
	var radius_sq: float = SHORT_CIRCUIT_RAIN_ARC_RADIUS * SHORT_CIRCUIT_RAIN_ARC_RADIUS

	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node3D) or not node.is_inside_tree():
			continue
		var n3d: Node3D = node as Node3D
		var nid: int = n3d.get_instance_id()
		if seen_ids.has(nid):
			continue
		if n3d.global_position.distance_squared_to(origin_pos) <= radius_sq:
			seen_ids[nid] = true
			candidates.append(n3d)

	candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(origin_pos) < b.global_position.distance_squared_to(origin_pos)
	)

	var arc_params: Dictionary = _build_quickhack_params(SchemasScript.HACK_SHORT_CIRCUIT, wetness, true)
	var count: int = 0
	for enemy: Node3D in candidates:
		if count >= SHORT_CIRCUIT_RAIN_ARC_MAX_TARGETS:
			break
		if not is_instance_valid(enemy) or not enemy.is_inside_tree():
			continue
		var enemy_pos: Vector3 = enemy.global_position
		_apply_quickhack_to_target(enemy, SchemasScript.HACK_SHORT_CIRCUIT, arc_params)
		_spawn_world_beam(
			origin_pos + Vector3.UP * 0.6,
			enemy_pos + Vector3.UP * 0.6,
			0.014,
			COL_CRYO_CYAN,
			3.4,
			BEAM_DURATION_SEC
		)
		count += 1


func _raycast_hack_target(max_range: float) -> Dictionary:
	if not is_inside_tree():
		return {}
	var w3d: World3D = get_world_3d()
	if w3d == null:
		return {}
	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state
	if space_state == null:
		return {}

	var aim: Dictionary = _get_aim_ray_basis()
	var origin: Vector3 = aim["origin"]
	var forward: Vector3 = aim["dir"]
	var exclude_rids: Array[RID] = []
	if is_instance_valid(_owner_player) and _owner_player is CollisionObject3D:
		exclude_rids.append((_owner_player as CollisionObject3D).get_rid())

	var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		origin,
		origin + forward * max_range,
		PhysicsLayersScript.MASK_HACK_QUERY,
		exclude_rids,
		true,
		true
	)
	var hit: Dictionary = space_state.intersect_ray(query)
	if hit.is_empty():
		return {}

	var resolved: Node3D = _resolve_hack_collider(hit.get("collider", null))
	if resolved == null:
		return {}
	return {
		"target": resolved,
		"hit_pos": hit.get("position", resolved.global_position),
	}


func _resolve_hack_collider(collider: Object) -> Node3D:
	if collider == null or not (collider is Node):
		return null
	var node: Node = collider as Node

	# 1. Explicit vehicle_owner metadata (EntryZone Area3D)
	if node.has_meta(&"vehicle_owner"):
		var raw_veh: Variant = node.get_meta(&"vehicle_owner")
		if is_instance_valid(raw_veh) and raw_veh is Node3D:
			return raw_veh as Node3D
		if raw_veh is NodePath:
			var resolved_v: Node = node.get_node_or_null(raw_veh as NodePath)
			if resolved_v is Node3D:
				return resolved_v as Node3D

	# 2. Explicit damage_owner metadata (Weakpoint Area3D)
	if node.has_meta(&"damage_owner"):
		var raw_owner: Variant = node.get_meta(&"damage_owner")
		if is_instance_valid(raw_owner) and raw_owner is Node3D:
			return raw_owner as Node3D
		if raw_owner is NodePath:
			var resolved_o: Node = node.get_node_or_null(raw_owner as NodePath)
			if resolved_o is Node3D:
				return resolved_o as Node3D

	# 3. Walk up parents for first Node3D implementing apply_quickhack or in hackable/vehicles/enemies
	var cur: Node = node
	for _hop: int in range(5):
		if cur == null:
			break
		if cur is Node3D:
			if (
				cur.has_method(&"apply_quickhack")
				or cur.is_in_group(&"hackable")
				or cur.is_in_group(&"vehicles")
				or cur.is_in_group(&"enemies")
			):
				return cur as Node3D
		cur = cur.get_parent()

	return node as Node3D if node is Node3D else null


func _get_aim_ray_basis() -> Dictionary:
	if _aim_camera != null and is_instance_valid(_aim_camera) and _aim_camera.is_inside_tree():
		var origin: Vector3 = _aim_camera.global_position
		var dir: Vector3 = -_aim_camera.global_transform.basis.z
		if dir.length_squared() > 1e-6:
			return {"origin": origin, "dir": dir.normalized()}
	var in_tree: bool = is_inside_tree()
	var fallback_dir: Vector3 = -global_transform.basis.z if in_tree else -transform.basis.z
	if fallback_dir.length_squared() <= 1e-6:
		fallback_dir = Vector3.FORWARD
	var fallback_origin: Vector3 = global_position if in_tree else position
	return {"origin": fallback_origin, "dir": fallback_dir.normalized()}


func _get_effective_rain_wetness() -> float:
	var gs: Node = _game_state()
	if gs != null:
		var val: Variant = _gs_get(gs, "rain_wetness", null)
		if val is float and is_finite(val):
			return clampf(val as float, 0.0, 1.0)
	var raw: Variant = RenderingServer.global_shader_parameter_get(&"global_rain_wetness")
	if raw is float and is_finite(raw):
		return clampf(raw as float, 0.0, 1.0)
	return 0.65


func _is_player_in_vehicle() -> bool:
	if _owner_player != null and _owner_player.has_method(&"is_in_vehicle"):
		return bool(_owner_player.call(&"is_in_vehicle"))
	var gs: Node = _game_state() if is_local_deck() else null
	if gs != null:
		return bool(_gs_get(gs, "is_in_vehicle", false))
	return false


func _get_antenna_world_position() -> Vector3:
	if _antenna_tip != null and _antenna_tip.is_inside_tree():
		return _antenna_tip.global_position
	var aim: Dictionary = _get_aim_ray_basis()
	return (aim["origin"] as Vector3) + (aim["dir"] as Vector3) * 0.4


# ==============================================================================
# World-Space Layer-1 Arc Beam VFX
# ==============================================================================

func _get_world_vfx_parent() -> Node:
	if not is_inside_tree():
		return null
	if _owner_player != null and is_instance_valid(_owner_player):
		var p: Node = _owner_player.get_parent()
		if p != null and p.is_inside_tree():
			return p
	var cur_scene: Node = get_tree().current_scene
	if cur_scene != null:
		return cur_scene
	return get_tree().root


func _spawn_world_beam(
	from_pos: Vector3,
	to_pos: Vector3,
	radius: float,
	col: Color,
	emission_energy: float,
	duration_sec: float
) -> void:
	var world_parent: Node = _get_world_vfx_parent()
	if world_parent == null or not from_pos.is_finite() or not to_pos.is_finite():
		return
	var delta_v: Vector3 = to_pos - from_pos
	var length: float = delta_v.length()
	if length < 0.02:
		return

	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	cyl.radial_segments = 8
	cyl.rings = 1

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.90)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = emission_energy
	mat.vertex_color_use_as_albedo = false

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "VFX_CyberDeckBeam"
	mesh_inst.mesh = cyl
	mesh_inst.material_override = mat
	mesh_inst.layers = WORLD_VFX_LAYER_MASK
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_parent.add_child(mesh_inst)

	var dir: Vector3 = delta_v / length
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x_axis: Vector3 = up_ref.cross(dir).normalized()
	var z_axis: Vector3 = x_axis.cross(dir).normalized()
	mesh_inst.global_transform = Transform3D(Basis(x_axis, dir, z_axis), (from_pos + to_pos) * 0.5)

	_active_beams.append({
		"node": mesh_inst,
		"mat": mat,
		"elapsed": 0.0,
		"duration": duration_sec,
		"base_energy": emission_energy,
	})


func _step_active_beams(delta: float) -> void:
	for i: int in range(_active_beams.size() - 1, -1, -1):
		var entry: Dictionary = _active_beams[i]
		var elapsed: float = float(entry["elapsed"]) + delta
		var duration: float = maxf(0.01, float(entry["duration"]))
		entry["elapsed"] = elapsed
		var node: MeshInstance3D = entry["node"] as MeshInstance3D
		if elapsed >= duration or node == null or not is_instance_valid(node):
			if node != null and is_instance_valid(node):
				node.queue_free()
			_active_beams.remove_at(i)
			continue
		var inv_t: float = 1.0 - clampf(elapsed / duration, 0.0, 1.0)
		var mat: StandardMaterial3D = entry["mat"] as StandardMaterial3D
		if mat != null:
			mat.albedo_color.a = inv_t * 0.90
			mat.emission_energy_multiplier = float(entry["base_energy"]) * inv_t
		node.scale = Vector3(maxf(0.15, inv_t), 1.0, maxf(0.15, inv_t))


# ==============================================================================
# Gauntlet Pose & Dynamic Material Updates
# ==============================================================================

func _apply_pose_immediate() -> void:
	if _gauntlet_pose_pivot == null:
		return
	var target_pos: Vector3 = RAISED_POSE_POS if _visor_active else IDLE_POSE_POS
	var target_rot_deg: Vector3 = RAISED_POSE_ROT_DEG if _visor_active else IDLE_POSE_ROT_DEG
	_gauntlet_pose_pivot.position = target_pos
	_gauntlet_pose_pivot.rotation = Vector3(
		deg_to_rad(target_rot_deg.x),
		deg_to_rad(target_rot_deg.y),
		deg_to_rad(target_rot_deg.z)
	)


func _update_gauntlet_pose(delta: float) -> void:
	if _gauntlet_pose_pivot == null:
		return
	var base_pos: Vector3 = RAISED_POSE_POS if _visor_active else IDLE_POSE_POS
	var base_rot_deg: Vector3 = RAISED_POSE_ROT_DEG if _visor_active else IDLE_POSE_ROT_DEG
	var punch_t: float = sin(clampf(_execute_pulse_timer / 0.22, 0.0, 1.0) * PI)
	var target_pos: Vector3 = base_pos + Vector3(0.0, punch_t * 0.025, -punch_t * 0.05)
	var target_rot := Vector3(
		deg_to_rad(base_rot_deg.x) + punch_t * 0.14,
		deg_to_rad(base_rot_deg.y),
		deg_to_rad(base_rot_deg.z)
	)
	var alpha: float = 1.0 - exp(-14.0 * delta)
	_gauntlet_pose_pivot.position = _gauntlet_pose_pivot.position.lerp(target_pos, alpha)
	_gauntlet_pose_pivot.rotation = _gauntlet_pose_pivot.rotation.lerp(target_rot, alpha)


func _update_oled_material() -> void:
	if _oled_mat == null:
		return
	var spec: Dictionary = QUICKHACK_SPECS.get(_selected_quickhack, {})
	var accent: Color = spec.get("accent_color", COL_CRYO_CYAN)
	_oled_mat.albedo_color = accent
	_oled_mat.emission = accent


func _update_dynamic_materials() -> void:
	var ram_info: Dictionary = get_ram_state()
	var ram_ratio: float = clampf(
		float(ram_info["current"]) / maxf(1.0, float(ram_info["max"])), 0.15, 1.0
	)
	if _fpga_led_mat != null:
		var base_energy: float = 2.1 if _visor_active else 1.05
		if _execute_pulse_timer > 0.0:
			base_energy = 3.4
		_fpga_led_mat.emission_energy_multiplier = base_energy

	if _oled_mat != null:
		var oled_energy: float = (2.0 if _visor_active else 1.15) * ram_ratio
		if _execute_pulse_timer > 0.0:
			oled_energy = 3.2
		_oled_mat.emission_energy_multiplier = oled_energy


# ==============================================================================
# Procedural 3D Left-Forearm BoilerBreaker FPGA Gauntlet (ArrayMesh + ARRAY_COLOR)
# ==============================================================================

func _build_gauntlet_viewmodel() -> void:
	_gauntlet_scale_pivot = Node3D.new()
	_gauntlet_scale_pivot.name = "GauntletScalePivot"
	_gauntlet_scale_pivot.scale = Vector3.ONE * viewmodel_scale
	_gauntlet_scale_pivot.visible = _viewmodel_visible
	add_child(_gauntlet_scale_pivot)

	_gauntlet_pose_pivot = Node3D.new()
	_gauntlet_pose_pivot.name = "GauntletPosePivot"
	_gauntlet_scale_pivot.add_child(_gauntlet_pose_pivot)

	var fallback_cb := Callable(self, &"_build_gauntlet_fallback")
	var registry: Node = get_node_or_null("/root/AssetRegistry") if is_inside_tree() else null
	if registry != null and registry.has_method(&"instantiate_visual"):
		_gauntlet_root = registry.call(&"instantiate_visual", &"cyberdeck_boilerbreaker", fallback_cb) as Node3D
	if _gauntlet_root == null:
		_gauntlet_root = _build_gauntlet_fallback()

	_gauntlet_pose_pivot.add_child(_gauntlet_root)
	_stamp_viewmodel_subtree(_gauntlet_root)
	_bind_gauntlet_parts(registry)


func _stamp_viewmodel_subtree(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = VIEWMODEL_LAYER_MASK
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		_stamp_viewmodel_subtree(child)


func _bind_gauntlet_parts(registry: Node) -> void:
	if _gauntlet_root == null:
		return

	# Cache Socket_AntennaTip (from AssetRegistry promoted Marker3D or procedural fallback).
	var tip: Marker3D = null
	if registry != null and registry.has_method(&"get_socket"):
		var found: Variant = registry.call(&"get_socket", _gauntlet_root, &"Socket_AntennaTip")
		if found is Marker3D:
			tip = found as Marker3D
	if tip == null:
		tip = _gauntlet_root.find_child("Socket_AntennaTip", true, false) as Marker3D
	if tip == null:
		tip = Marker3D.new()
		tip.name = "Socket_AntennaTip"
		tip.position = Vector3(0.0, 0.056, -0.245)
		_gauntlet_root.add_child(tip)
	_antenna_tip = tip

	# Bind per-instance OLEDDisplay surface override (Mat_oled_display -> _oled_mat).
	var oled_mi := _gauntlet_root.find_child("OLEDDisplay", true, false) as MeshInstance3D
	if oled_mi != null and oled_mi.mesh != null and oled_mi.mesh.get_surface_count() > 0:
		var oled_surf_idx: int = 0
		for s: int in range(oled_mi.mesh.get_surface_count()):
			var sm: Material = oled_mi.mesh.surface_get_material(s)
			if sm is StandardMaterial3D and sm.resource_name == "Mat_oled_display":
				oled_surf_idx = s
				break
		var src_oled: Material = oled_mi.get_surface_override_material(oled_surf_idx)
		if src_oled == null:
			src_oled = oled_mi.mesh.surface_get_material(oled_surf_idx)
		if src_oled is StandardMaterial3D:
			var dup_oled := (src_oled as StandardMaterial3D).duplicate() as StandardMaterial3D
			dup_oled.emission_enabled = true
			oled_mi.set_surface_override_material(oled_surf_idx, dup_oled)
			_oled_mat = dup_oled

	# Bind per-instance CycloneFPGABay & YagiDirectionalAntenna cyan LEDs -> _fpga_led_mat.
	var fpga_dup: StandardMaterial3D = null
	for node_name: String in ["CycloneFPGABay", "YagiDirectionalAntenna"]:
		var part_mi := _gauntlet_root.find_child(node_name, true, false) as MeshInstance3D
		if part_mi == null or part_mi.mesh == null:
			continue
		for s: int in range(part_mi.mesh.get_surface_count()):
			var src_led: Material = part_mi.get_surface_override_material(s)
			if src_led == null:
				src_led = part_mi.mesh.surface_get_material(s)
			if src_led is StandardMaterial3D and src_led.resource_name == "Mat_emissive_cyan":
				if fpga_dup == null:
					fpga_dup = (src_led as StandardMaterial3D).duplicate() as StandardMaterial3D
					fpga_dup.emission_enabled = true
				part_mi.set_surface_override_material(s, fpga_dup)
	if fpga_dup != null:
		_fpga_led_mat = fpga_dup

	# Fallback surface binding when procedural mesh comes from AssetRegistry visual cache.
	if _oled_mat == null or _fpga_led_mat == null:
		var proc_mi := _gauntlet_root.find_child("BoilerBreakerMesh", true, false) as MeshInstance3D
		if proc_mi != null and proc_mi.mesh != null:
			if _fpga_led_mat == null and proc_mi.mesh.get_surface_count() > 6:
				var p_led: Material = proc_mi.mesh.surface_get_material(6)
				if p_led is StandardMaterial3D:
					var dup_p_led := (p_led as StandardMaterial3D).duplicate() as StandardMaterial3D
					proc_mi.set_surface_override_material(6, dup_p_led)
					_fpga_led_mat = dup_p_led
			if _oled_mat == null and proc_mi.mesh.get_surface_count() > 7:
				var p_oled: Material = proc_mi.mesh.surface_get_material(7)
				if p_oled is StandardMaterial3D:
					var dup_p_oled := (p_oled as StandardMaterial3D).duplicate() as StandardMaterial3D
					proc_mi.set_surface_override_material(7, dup_p_oled)
					_oled_mat = dup_p_oled


func _build_gauntlet_fallback() -> Node3D:
	var root := Node3D.new()
	root.name = "BoilerBreakerGauntlet"

	var mat_obsidian: StandardMaterial3D = _make_pbr_mat(COL_OBSIDIAN, 0.25, 0.58)
	var mat_kapton: StandardMaterial3D = _make_pbr_mat(COL_KAPTON_AMBER, 0.45, 0.35)
	var mat_gold: StandardMaterial3D = _make_pbr_mat(COL_OLD_GOLD, 0.88, 0.24)
	var mat_pcb: StandardMaterial3D = _make_pbr_mat(COL_PCB_TEAL, 0.32, 0.42)
	var mat_silicon: StandardMaterial3D = _make_pbr_mat(COL_SILICON, 0.55, 0.28)
	var mat_copper: StandardMaterial3D = _make_pbr_mat(COL_COPPER, 0.92, 0.24)
	_fpga_led_mat = _make_pbr_mat(COL_CRYO_CYAN, 0.10, 0.20, COL_CRYO_CYAN, 1.05)
	_oled_mat = _make_pbr_mat(COL_CRYO_CYAN, 0.05, 0.15, COL_CRYO_CYAN, 1.15)

	var v_obs: Color = MathGeoScript.pack_vertex_color(0.86, 0.06, 0.0, 0.0)
	var v_kap: Color = MathGeoScript.pack_vertex_color(0.90, 0.04, 0.0, 0.2)
	var v_cop: Color = MathGeoScript.pack_vertex_color(0.94, 0.05, 0.0, 0.4)
	var v_gld: Color = MathGeoScript.pack_vertex_color(0.96, 0.02, 0.0, 0.5)
	var v_pcb: Color = MathGeoScript.pack_vertex_color(0.92, 0.02, 0.0, 0.7)
	var v_led: Color = MathGeoScript.pack_vertex_color(1.00, 0.00, 0.0, 1.0)

	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()

	# Surface 0: Matte Obsidian tapered forearm bracer cuff (0.095 x 0.085 x 0.26m)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.095, 0.085, 0.26), v_obs)
	_append_box(st, Vector3(0.0, 0.046, 0.015), Vector3(0.082, 0.016, 0.18), v_obs)
	_commit_surface(st, mesh, mat_obsidian)

	# Surface 1: 2 Kapton amber-gold wrist strap bands
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, -0.002, -0.075), Vector3(0.102, 0.090, 0.024), v_kap)
	_append_box(st, Vector3(0.0, -0.002, 0.075), Vector3(0.102, 0.090, 0.024), v_kap)
	_commit_surface(st, mesh, mat_kapton)

	# Surface 2: Old Gold trim brackets + forward 3-element drafting-ruler Yagi antenna
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(-0.049, 0.024, -0.01), Vector3(0.008, 0.018, 0.22), v_gld)
	_append_box(st, Vector3(0.049, 0.024, -0.01), Vector3(0.008, 0.018, 0.22), v_gld)
	# Central Yagi boom + 3 cross dipole elements
	_append_cylinder(st, Vector3(0.0, 0.056, -0.175), 0.004, 0.004, 0.14, 8, Vector3.FORWARD, v_gld)
	_append_box(st, Vector3(0.0, 0.056, -0.145), Vector3(0.068, 0.004, 0.006), v_gld)
	_append_box(st, Vector3(0.0, 0.056, -0.185), Vector3(0.054, 0.004, 0.006), v_gld)
	_append_box(st, Vector3(0.0, 0.056, -0.225), Vector3(0.040, 0.004, 0.006), v_gld)
	_commit_surface(st, mesh, mat_gold)

	# Surface 3: ECE 337 Cyclone FPGA dark teal PCB bay
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.055, 0.010), Vector3(0.068, 0.008, 0.145), v_pcb)
	_commit_surface(st, mesh, mat_pcb)

	# Surface 4: Square dark silicon FPGA die
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.062, 0.020), Vector3(0.032, 0.008, 0.032), v_obs)
	_commit_surface(st, mesh, mat_silicon)

	# Surface 5: Twin braided copper shielding side conduits
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cylinder(st, Vector3(-0.052, 0.004, -0.01), 0.008, 0.008, 0.22, 10, Vector3.FORWARD, v_cop)
	_append_cylinder(st, Vector3(0.052, 0.004, -0.01), 0.008, 0.008, 0.22, 10, Vector3.FORWARD, v_cop)
	_commit_surface(st, mesh, mat_copper)

	# Surface 6: 6 glowing cyan/amber FPGA status trace LEDs
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(3):
		var z_led: float = 0.002 + float(i) * 0.018
		_append_box(st, Vector3(-0.024, 0.061, z_led), Vector3(0.007, 0.005, 0.009), v_led)
		_append_box(st, Vector3(0.024, 0.061, z_led), Vector3(0.007, 0.005, 0.009), v_led)
	_commit_surface(st, mesh, _fpga_led_mat)

	# Surface 7: Recessed wrist OLED telemetry bar (quickhack color + RAM brightness)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.061, -0.042), Vector3(0.052, 0.006, 0.024), v_led)
	_commit_surface(st, mesh, _oled_mat)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "BoilerBreakerMesh"
	mesh_inst.mesh = mesh
	mesh_inst.layers = VIEWMODEL_LAYER_MASK
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh_inst)

	var tip := Marker3D.new()
	tip.name = "Socket_AntennaTip"
	tip.position = Vector3(0.0, 0.056, -0.245)
	root.add_child(tip)
	return root


func _make_pbr_mat(
	albedo: Color,
	metallic: float,
	roughness: float,
	emission_col: Color = Color.BLACK,
	emission_energy: float = 0.0
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	mat.vertex_color_use_as_albedo = false
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission_col
		mat.emission_energy_multiplier = emission_energy
	return mat


static func _commit_surface(st: SurfaceTool, mesh: ArrayMesh, mat: Material) -> void:
	st.index()
	var surf_idx: int = mesh.get_surface_count()
	st.commit(mesh)
	mesh.surface_set_material(surf_idx, mat)


static func _append_quad_cw(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	normal: Vector3,
	vcol: Color
) -> void:
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0))
	st.set_color(vcol)
	st.add_vertex(p0)

	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 1.0))
	st.set_color(vcol)
	st.add_vertex(p3)

	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 1.0))
	st.set_color(vcol)
	st.add_vertex(p2)

	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0))
	st.set_color(vcol)
	st.add_vertex(p0)

	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 1.0))
	st.set_color(vcol)
	st.add_vertex(p2)

	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 0.0))
	st.set_color(vcol)
	st.add_vertex(p1)


static func _append_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	vcol: Color
) -> void:
	var h: Vector3 = size * 0.5
	var faces: Array = [
		[Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3.BACK],
		[Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3.FORWARD],
		[Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3.RIGHT],
		[Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z), Vector3.LEFT],
		[Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3.UP],
		[Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z), Vector3.DOWN],
	]
	for face: Array in faces:
		var p0: Vector3 = center + (face[0] as Vector3)
		var p1: Vector3 = center + (face[1] as Vector3)
		var p2: Vector3 = center + (face[2] as Vector3)
		var p3: Vector3 = center + (face[3] as Vector3)
		var n: Vector3 = (face[4] as Vector3).normalized()
		_append_quad_cw(st, p0, p1, p2, p3, n, vcol)


static func _append_cylinder(
	st: SurfaceTool,
	center: Vector3,
	radius_top: float,
	radius_bot: float,
	length: float,
	segments: int,
	axis: Vector3,
	vcol: Color
) -> void:
	var segs: int = maxi(6, segments)
	var a: Vector3 = axis.normalized()
	var ref: Vector3 = Vector3.UP if absf(a.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var r_vec: Vector3 = ref.cross(a).normalized()
	var f_vec: Vector3 = a.cross(r_vec).normalized()
	if r_vec.cross(f_vec).dot(a) < 0.0:
		f_vec = -f_vec

	var half_l: float = length * 0.5
	var bot_c: Vector3 = center - a * half_l
	var top_c: Vector3 = center + a * half_l

	for i: int in range(segs):
		var t0: float = TAU * float(i) / float(segs)
		var t1: float = TAU * float(i + 1) / float(segs)
		var d0: Vector3 = r_vec * cos(t0) + f_vec * sin(t0)
		var d1: Vector3 = r_vec * cos(t1) + f_vec * sin(t1)
		var n_side: Vector3 = (d0 + d1).normalized()

		var b0: Vector3 = bot_c + d0 * radius_bot
		var b1: Vector3 = bot_c + d1 * radius_bot
		var p1_top: Vector3 = top_c + d1 * radius_top
		var p0_top: Vector3 = top_c + d0 * radius_top
		_append_quad_cw(st, b0, b1, p1_top, p0_top, n_side, vcol)

		st.set_normal(a)
		st.set_uv(Vector2(0.5, 0.5))
		st.set_color(vcol)
		st.add_vertex(top_c)
		st.set_normal(a)
		st.set_uv(Vector2(0.5 + 0.5 * cos(t1), 0.5 + 0.5 * sin(t1)))
		st.set_color(vcol)
		st.add_vertex(p1_top)
		st.set_normal(a)
		st.set_uv(Vector2(0.5 + 0.5 * cos(t0), 0.5 + 0.5 * sin(t0)))
		st.set_color(vcol)
		st.add_vertex(p0_top)

		st.set_normal(-a)
		st.set_uv(Vector2(0.5, 0.5))
		st.set_color(vcol)
		st.add_vertex(bot_c)
		st.set_normal(-a)
		st.set_uv(Vector2(0.5 + 0.5 * cos(t0), 0.5 + 0.5 * sin(t0)))
		st.set_color(vcol)
		st.add_vertex(b0)
		st.set_normal(-a)
		st.set_uv(Vector2(0.5 + 0.5 * cos(t1), 0.5 + 0.5 * sin(t1)))
		st.set_color(vcol)
		st.add_vertex(b1)
