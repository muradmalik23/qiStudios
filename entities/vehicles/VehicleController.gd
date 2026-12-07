class_name VehicleController
extends VehicleBody3D
## Jolt 120 Hz VehicleBody3D controller for all 4 canonical Purdue vehicles.
##
## Native Godot 4.6.3 VehicleBody3D axes:
##   +Z = Forward, -Z = Rear, +X = Driver Left, -X = Driver Right, +Y = Up.
##
## BOILER DOWN network model (docs/pve/life/CONTRACT.md §4):
##   - Host-authoritative. Physics runs ONLY on the host (multiplayer.is_server()).
##     Clients keep the body frozen (kinematic) and interpolate the synced
##     `net_xform` / `net_lin_vel` (~100 ms buffer) from the "NetSync"
##     MultiplayerSynchronizer built in _init().
##   - Seats: `seat_peers: PackedInt32Array` (0 = empty, seat 0 = driver), synced.
##     `request_enter(seat := -1)` / `request_exit()` -> rpc_id(1) -> host validates
##     (distance <= 5 m from the hull, alive, free seat, not seated elsewhere).
##   - Legacy `enter_driver(player)` / `exit_driver()` keep working (current
##     PlayerController F key); on non-server peers they forward to the request RPCs.
##   - Occupant integration: `player.on_vehicle_seat_changed(vehicle, seat_idx)` is
##     called on every peer when it exists (seat -1 = exited). Otherwise a guarded
##     fallback hides/disables the player body; the host moves occupants to seats.
##   - Driver input: owning client -> host via `_rpc_driver_input` (unreliable_ordered,
##     channel 2, 30 Hz); host validates sender == seat-0 peer.
##   - Camera state is per-vehicle and local to the occupant's own peer only.
##     No GameState vehicle coupling. EventBus vehicle_entered/exited are emitted only
##     on the occupant's own peer.
##   - [V] (vehicle_camera_toggle) toggles cockpit / chase camera for the local driver.

const SchemasScript = preload("res://core/Schemas.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const INPUT_BOOTSTRAP_PATH := "res://core/InputBootstrap.gd"  # loaded lazily+guarded (other team's file; must not break us)
const VehicleMeshBuilderScript = preload("res://procgen/VehicleMeshBuilder.gd")

const MPS_TO_MPH: float = 2.23693629
const TELEMETRY_INTERVAL_SEC: float = 1.0 / 30.0
const ICE_UPSHIFT_THRESHOLDS: Array[float] = [0.22, 0.42, 0.63, 0.84]
const ICE_DOWNSHIFT_THRESHOLDS: Array[float] = [0.14, 0.32, 0.52, 0.73]
const ICE_GEAR_LOWS: Array[float] = [0.00, 0.12, 0.28, 0.47, 0.67]
const ICE_GEAR_HIGHS: Array[float] = [0.24, 0.45, 0.66, 0.87, 1.10]
const HORN_STUN_RADIUS_M: float = 35.0
const HORN_STUN_DURATION_SEC: float = 3.0
const HORN_STUN_DAMAGE: float = 15.0
const EXIT_CHECK_MASK: int = 0x15  # WORLD_STATIC | VEHICLES | DYNAMIC_PROPS
const WORLD_LIGHT_CULL_MASK: int = 0x7FFFF  # Layers 1..19 (excludes Layer 20 FP viewmodels)
const DYNAMIC_EMISSIVE_NODES: Array[String] = [
	"OLEDSpeedBar",
	"OLEDRPMBar",
	"OLEDHullBar",
	"TaillightBars",
	"BoostGlow",
	"HeadlightLenses",
	"SirenLightL",
	"SirenLightR",
]
const NO_SHADOW_MESH_TOKENS: Array[String] = [
	"cockpit",
	"steer",
	"oled",
	"bezel",
	"brass",
	"headlight",
	"taillight",
	"boost",
	"handlebar",
	"siren",
	"interior",
	"seat",
	"dash",
	"gauge",
	"dial",
	"lever",
	"mirror",
	"trim",
	"badge",
	"grille",
	"lightbar",
	"glass",
	"window",
	"windshield",
	"decal",
	"flair",
	"cowcatcher",
	"suspension",
	"cryo",
	"rops",
	"spoiler",
	"bullbar",
	"battery",
	"smokestack",
	"bell",
	"flatbed",
	"bumper",
	"frame",
	"door",
	"hood",
]
const MATERIAL_LIBRARY_PATH: String = "res://materials/MaterialLibrary.gd"
const SHADER_VOLUMETRIC_BEAM_PATH: String = "res://shaders/volumetric_beam.gdshader"
const INTERIOR_OR_NON_PAINT_TOKENS: Array[String] = [
	"cockpit",
	"steer",
	"oled",
	"headlight",
	"taillight",
	"boost",
	"pitbumper",
	"damagesmoke",
	"wheel",
	"tire",
	"bumper",
	"cowcatcher",
]
const EXTERIOR_PAINT_MAT_NAMES: Dictionary = {
	"Mat_obsidian_carbon": true,
	"Mat_pupd_white": true,
	"Mat_turf_green": true,
	"Mat_spin_orange": true,
	"Mat_cryo_tank_cyan": true,
}

# ---- Networking / seats (CONTRACT §4) ----
const SEAT_COUNTS: Dictionary = {
	&"veh_spin_scooter": 1,
	&"veh_turbo_gator": 4,
	&"veh_pupd_interceptor": 4,
	&"veh_boilermaker_special": 6,
}
const ENTER_MAX_DIST_M: float = 5.0
const NET_SYNC_INTERVAL_SEC: float = 1.0 / 30.0
const NET_INPUT_INTERVAL_SEC: float = 1.0 / 30.0
const NET_INPUT_TIMEOUT_SEC: float = 0.5
const NET_INTERP_DELAY_MS: int = 100
const NET_EXTRAPOLATE_MAX_MS: int = 150
const NET_SNAP_DIST_M: float = 12.0
const INPUT_FLAG_HANDBRAKE: int = 1
const INPUT_FLAG_BOOST: int = 2
const AUX_FLAG_BRAKING: int = 1
const AUX_FLAG_BOOSTING: int = 2
const AUX_FLAG_SIRENS: int = 4
const AUX_FLAG_HORN_VIS: int = 8
## Synced status bitmask (`net_status`, on-change). Host computes, every peer renders.
const STATUS_EMP: int = 1
const STATUS_CRYO: int = 2
const STATUS_HACKED: int = 4
const STATUS_OPTIC_BLIND: int = 8
const STATUS_BURNING: int = 16
const STATUS_DISABLED: int = 32
const STATUS_BURNING_HULL_RATIO: float = 0.25
const EXPLOSION_RADIUS_M: float = 8.0
const EXPLOSION_MAX_DAMAGE: float = 140.0
const EJECT_DAMAGE: float = 35.0
const STREAM_CHECK_INTERVAL_SEC: float = 0.5
const STREAM_FREEZE_DIST_M: float = 120.0
const STREAM_UNFREEZE_DIST_M: float = 110.0
const STREAM_SNAP_RAY_UP_M: float = 50.0
const FALLBACK_EXIT_COOLDOWN_SEC: float = 0.5

signal destroyed(vehicle: Node)
signal wreck_despawned(vehicle: Node)
signal seat_changed(seat_idx: int, peer_id: int)

@export var vehicle_spec_id: StringName = SchemasScript.VEH_TURBO_GATOR
@export var is_locked: bool = false
@export var steer_angle_low_rad: float = 0.44
@export var steer_angle_high_rad: float = 0.14
@export var brake_force_total: float = 9000.0
@export var handbrake_rear_slip: float = 0.62
@export var gyro_kp: float = 2.0
@export var gyro_kd: float = 0.6

var _spec: SchemasScript.VehicleSpec = null
var has_train_horn: bool:
	get:
		return _spec != null and _spec.has_train_horn
var vehicle_spec: SchemasScript.VehicleSpec:
	get:
		return _spec
var max_hp: float = 650.0
var current_hp: float = 650.0
var _is_destroyed: bool = false

var _current_driver: Node3D = null
var _has_driver: bool = false
var _is_third_person: bool = false

var _programmatic_control_active: bool = false
var _cmd_throttle: float = 0.0
var _cmd_steer: float = 0.0
var _cmd_brake: float = 0.0
var _cmd_handbrake: bool = false
var _cmd_boost: bool = false
var _prev_handbrake: bool = false

var _current_steer_rad: float = 0.0
var _boost_fuel: float = 1.0
var _boost_regen_delay: float = 0.0
var _is_boosting: bool = false
var _is_braking: bool = false

var _bunny_hop_cooldown: float = 0.0
var _sirens_active: bool = false
var _siren_phase: float = 0.0
var _horn_stun_cooldown: float = 0.0
var _horn_visual_timer: float = 0.0
var _last_horn_physics_frame: int = -1
var _prev_horn_pressed: bool = false
var _prev_physics_pos: Vector3 = Vector3.ZERO
var _has_prev_physics_pos: bool = false
var _pending_spawn_ground_snap: bool = false
var _spawn_snap_physics_retry: bool = false

var _emp_stun_timer: float = 0.0
var _can_hijack_brake_timer: float = 0.0
var _hijack_unlock_timer: float = 0.0
var _optic_blind_timer: float = 0.0
var _cryo_stacks: float = 0.0
var _cryo_decay_timer: float = 0.0
var _is_brittle_frozen: bool = false
var _ram_cooldowns: Dictionary = {}  # instance_id (int) -> float

var _chase_orbit_yaw: float = 0.0
var _chase_orbit_pitch: float = 0.0
var _chase_idle_timer: float = 0.0
var _chase_base_pitch: float = deg_to_rad(-12.0)
var _cockpit_look_yaw: float = 0.0
var _cockpit_look_pitch: float = 0.0
var _cockpit_base_rotation: Vector3 = Vector3(0.0, PI, 0.0)

var _telemetry_accum: float = 0.0
var _visual_feedback_accum: float = 0.0
var _last_visual_braking: bool = false
var _last_visual_boosting: bool = false
var _last_visual_special: bool = false
var _last_speed_mph: float = 0.0
var _last_rpm_norm: float = 0.12
var _last_gear: int = 0
var _flywheel_rpm: float = 0.12
var _ice_gear: int = 1
var _shift_cut_timer: float = 0.0

var _wheels: Array[VehicleWheel3D] = []
var _rear_wheels: Array[VehicleWheel3D] = []
var _base_wheel_slips: Dictionary = {}  # VehicleWheel3D -> float
var _base_wheel_pos_y: Dictionary = {}  # VehicleWheel3D -> float
var _traction_wheel_count: int = 2

var _visual_mount: Node3D = null
var _visual_root: Node3D = null
var _entry_zone: Area3D = null
var _cockpit_cam: Camera3D = null
var _chase_pivot: Node3D = null
var _chase_spring_arm: SpringArm3D = null
var _chase_cam: Camera3D = null
var _headlight_l: SpotLight3D = null
var _headlight_r: SpotLight3D = null
var _base_headlight_energy_l: float = 3.6
var _base_headlight_energy_r: float = 3.6
var _cabin_fill_light: OmniLight3D = null
var _base_cabin_fill_energy: float = 0.0
var _cowcatcher_area: Area3D = null
var _engine_audio: Node3D = null
var _base_linear_damp: float = 0.015
var _cockpit_ssr_overrides_applied: bool = false
var _cockpit_ssr_applied_targets: Array[Dictionary] = []
var _cockpit_shadow_saved: Array[Dictionary] = []
var _cockpit_hidden_saved: Array[Dictionary] = []
var _cockpit_ssr_mat_cache: Dictionary = {}
var _windshield_rain_mats: Array[ShaderMaterial] = []
var _cab_clearcoat_mats: Array[ShaderMaterial] = []
var _headlight_cones_mmi: MultiMeshInstance3D = null
var _underbody_shadow_mmi: MultiMeshInstance3D = null
var _underbody_shadow_z_offset: float = 0.0

# ---- Networked state (replicated by NetSync; written only on the host) ----
## Seat occupancy: peer id per seat, 0 = empty. Seat 0 = driver.
var seat_peers: PackedInt32Array = PackedInt32Array():
	set(value):
		var old: PackedInt32Array = seat_peers
		seat_peers = value
		if old != value and not _applying_seats_locally:
			_on_seat_peers_replicated(old, value)
## Host physics transform (global; the Vehicles parent is expected at the origin).
var net_xform: Transform3D = Transform3D.IDENTITY:
	set(value):
		net_xform = value
		_on_net_xform_received(value)
var net_lin_vel: Vector3 = Vector3.ZERO
## (steer_rad, rpm_norm, gear, aux_flags) for client-side visuals/audio.
var net_aux: Vector4 = Vector4(0.0, 0.12, 0.0, 0.0)
var net_destroyed: bool = false:
	set(value):
		var was: bool = net_destroyed
		net_destroyed = value
		if value and not was:
			_on_net_destroyed_replicated()
		elif not value and was and not _is_host_safe():
			_is_destroyed = false
## STATUS_* bitmask (EMP, cryo, hacked, optic-blind, burning, disabled). Host-written.
var net_status: int = 0:
	set(value):
		var old_status: int = net_status
		net_status = value
		if old_status != value:
			_on_net_status_changed(old_status, value)
var _status_light: OmniLight3D = null
var _status_fx_phase: float = 0.0
## Client-side wheel visual spin per wheel name (rad); host wheels spin via physics.
var _client_wheel_spin: Dictionary = {}
## Contract alias for the synced hull points (`hp`).
var hp: float:
	get:
		return current_hp
	set(value):
		current_hp = value
		_hp_replicated = true
var _hp_replicated: bool = false
## Set from spawn data key `sp` by the lead's VehicleSpawnDirector.
var spawn_point_id: int = -1
## Host-side wreck lifetime before despawn (only spawner-spawned vehicles despawn).
var wreck_despawn_sec: float = 20.0

var _spawn_data: Dictionary = {}
var _net_sync: MultiplayerSynchronizer = null
var _applying_seats_locally: bool = false
var _seat_nodes: Array = []  # host + clients: resolved occupant node per seat (may be null)
var _legacy_managed_peers: Dictionary = {}  # peer -> true (PlayerController manages itself via enter_driver)
var _fallback_saved: Dictionary = {}  # instance_id -> {node, visible, physics, input, unhandled, shapes:[CollisionShape3D]}
var _fallback_peer_ids: Dictionary = {}  # peer -> instance_id of its fallback-hidden body
var _local_seat_cache: int = -1
var _fallback_exit_cooldown: float = 0.0
var _remote_input: Dictionary = {}
var _remote_input_age: float = 999.0
var _remote_horn_seq: int = -1
var _local_horn_seq: int = 0
var _net_send_accum: float = 0.0
var _net_samples: Array = []  # [{t:int, x:Transform3D}]
var _wreck_timer: float = -1.0
var _stream_check_accum: float = STREAM_CHECK_INTERVAL_SEC  # first check on the first host tick
var _stream_frozen: bool = false
var _stream_needs_snap: bool = true
var _pending_exit_positions: Dictionary = {}  # peer -> Vector3 (valid during a host vacate)
static var _dem_checked: bool = false   # shared across vehicles: the script method scan costs ~1 ms
static var _dem_script: Script = null
var _spawn_apply_count: int = 0  # effective (non-duplicate) apply_spawn_data calls
static var _veh_trace_cached: int = -1


## Debug tracing for LAN tests: enabled by the user arg `--veh_trace`.
static func _veh_trace_on() -> bool:
	if _veh_trace_cached < 0:
		_veh_trace_cached = 1 if (OS.get_cmdline_user_args().has("--veh_trace") or OS.get_cmdline_args().has("--veh_trace")) else 0
	return _veh_trace_cached == 1


func _veh_trace(what: String) -> void:
	if not _veh_trace_on():
		return
	var srv: bool = _is_host_safe()
	var p: Vector3 = global_position if is_inside_tree() else position
	print("VEH_TRACE %s name=%s spec=%s server=%s net_path=%s local_spawner=%s applies=%d sp=%d pos=(%.1f,%.1f,%.1f)" % [
		what, str(name), str(vehicle_spec_id), str(srv), str(has_meta(&"net_spawn_data")),
		str(get_meta(&"vehicle_local_spawner", false)), _spawn_apply_count, spawn_point_id, p.x, p.y, p.z])


# ==============================================================================
# 1. Lifecycle
# ==============================================================================

static var _input_actions_ensured: bool = false


static func _ensure_input_actions() -> void:
	if _input_actions_ensured:
		return
	_input_actions_ensured = true
	if not ResourceLoader.exists(INPUT_BOOTSTRAP_PATH):
		return
	var scr: Script = load(INPUT_BOOTSTRAP_PATH) as Script
	if scr != null and scr.can_instantiate() and scr.has_method(&"ensure_actions"):
		scr.call(&"ensure_actions")


func _init() -> void:
	_build_net_sync()


func _ready() -> void:
	var _pt: int = Time.get_ticks_usec()
	_base_linear_damp = linear_damp
	_ensure_input_actions()
	PhysicsLayersScript.configure_vehicle(self)
	add_to_group(&"vehicles")
	add_to_group(&"hackable")
	add_to_group(&"robot_target")

	contact_monitor = true
	max_contacts_reported = 8
	if not body_entered.is_connected(_on_chassis_body_entered):
		body_entered.connect(_on_chassis_body_entered)

	_pt = _perf_mark("ready.head", _pt)
	_load_vehicle_spec()
	_ensure_seat_arrays()
	_cache_scene_nodes()
	_configure_entry_zone()
	_configure_wheels()
	_configure_cowcatcher()
	_pt = _perf_mark("ready.spec_nodes_wheels", _pt)
	# Spike budget: spawner-spawned vehicles build their visuals in staged frames (see _pump_staged_builds).
	_build_stage = 0
	if _staged_build_wanted and staged_build_enabled and is_inside_tree():
		_queue_staged_build()
	else:
		_finish_staged_build()
	_pt = _perf_mark("ready.build", _pt)
	if _is_host_safe():
		net_xform = global_transform
		_pending_spawn_ground_snap = true
		_spawn_snap_physics_retry = true
		call_deferred(&"_run_deferred_spawn_ground_snap")
	else:
		# Clients never simulate: the body follows the host's synced transform.
		_pending_spawn_ground_snap = false
		_spawn_snap_physics_retry = false
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
		contact_monitor = false  # ram/contact handling is host-only
		if net_destroyed and not _is_destroyed:
			_on_net_destroyed_replicated()
		if not seat_peers.is_empty():
			_process_seat_diff(PackedInt32Array(), seat_peers)
	_veh_trace("ready")
	_perf_mark("ready.tail", _pt)


func _exit_tree() -> void:
	_veh_trace("gone")
	_dormant_registry.erase(self)
	_dormant = false
	var had_driver: bool = _has_driver or _local_seat_cache >= 0
	_release_all_occupants_locally()
	_has_driver = false
	_current_driver = null
	_programmatic_control_active = false
	_cmd_throttle = 0.0
	_cmd_steer = 0.0
	_cmd_brake = 0.0
	_cmd_handbrake = false
	_cmd_boost = false
	_is_boosting = false
	_is_third_person = false
	_flywheel_rpm = 0.12
	_ice_gear = 1
	_shift_cut_timer = 0.0
	if _cockpit_cam != null and is_instance_valid(_cockpit_cam):
		if _cockpit_cam.is_inside_tree():
			_cockpit_cam.clear_current(false)
		else:
			_cockpit_cam.current = false
	if _chase_cam != null and is_instance_valid(_chase_cam):
		if _chase_cam.is_inside_tree():
			_chase_cam.clear_current(false)
		else:
			_chase_cam.current = false
	if had_driver or _cockpit_ssr_overrides_applied:
		_set_cockpit_interior_ssr_hygiene(false)
	if is_instance_valid(_engine_audio):
		if _engine_audio.has_method(&"set_engine_active"):
			_engine_audio.call(&"set_engine_active", false)
		if _engine_audio.has_method(&"update_telemetry"):
			_engine_audio.call(&"update_telemetry", 0.12, 0.0, 0.0, 0.0)


func _load_vehicle_spec() -> void:
	var specs: Dictionary = SchemasScript.get_default_vehicle_specs()
	if specs.has(vehicle_spec_id):
		_spec = specs[vehicle_spec_id] as SchemasScript.VehicleSpec
	else:
		_spec = specs[SchemasScript.VEH_TURBO_GATOR] as SchemasScript.VehicleSpec
	max_hp = maxf(1.0, _spec.max_hp)
	if not _hp_replicated:
		current_hp = max_hp
	if mass <= 1.0:
		mass = _spec.mass_kg


func _cache_scene_nodes() -> void:
	_visual_mount = get_node_or_null("VisualRoot") as Node3D
	_entry_zone = get_node_or_null("EntryZone") as Area3D
	_cockpit_cam = get_node_or_null("CockpitCamera") as Camera3D
	_chase_pivot = get_node_or_null("ChasePivot") as Node3D
	if _chase_pivot != null:
		_chase_spring_arm = _chase_pivot.get_node_or_null("ChaseSpringArm") as SpringArm3D
		if _chase_spring_arm != null:
			_chase_cam = _chase_spring_arm.get_node_or_null("ChaseCamera") as Camera3D
	_headlight_l = get_node_or_null("HeadlightL") as SpotLight3D
	_headlight_r = get_node_or_null("HeadlightR") as SpotLight3D
	_cowcatcher_area = get_node_or_null("CowcatcherArea") as Area3D


func _configure_entry_zone() -> void:
	if _entry_zone == null:
		return
	PhysicsLayersScript.configure_interactable(_entry_zone)
	if not _entry_zone.monitoring:
		_entry_zone.set_deferred(&"monitoring", true)
	if not _entry_zone.monitorable:
		_entry_zone.set_deferred(&"monitorable", true)
	_entry_zone.set_meta(&"vehicle_owner", self)
	_entry_zone.add_to_group(&"vehicle_entry")


func _configure_wheels() -> void:
	_wheels.clear()
	_rear_wheels.clear()
	_base_wheel_slips.clear()
	_base_wheel_pos_y.clear()
	_traction_wheel_count = 0

	var wheel_names: Array[String] = ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
	for wname: String in wheel_names:
		var w := get_node_or_null(wname) as VehicleWheel3D
		if w == null:
			continue
		_wheels.append(w)
		_base_wheel_slips[w] = w.wheel_friction_slip
		_base_wheel_pos_y[w] = w.position.y
		if wname == "WheelRL" or wname == "WheelRR":
			_rear_wheels.append(w)
		if w.use_as_traction:
			_traction_wheel_count += 1

	_traction_wheel_count = maxi(1, _traction_wheel_count)


# ---- Spike budget: staged visual build (spawner-spawned vehicles) ----
## Vehicles spawned through VehicleSpawnerSetup (apply_spawn_data) build their heavy visuals in
## stages, ONE stage per frame across ALL vehicles, so a spawn burst (match start, respawns) never
## stacks several ms into one frame. Stages: 0 body visual, 1 wheel meshes, 2 cameras/lights FX,
## 3 engine audio + visual feedback. Anything that needs the finished rig calls
## _finish_staged_build() (seat changes) or builds the body on demand (_find_socket).
## Scene-placed / test-instantiated vehicles still build synchronously in _ready.
const BUILD_STAGE_DONE: int = 7
const SELF_SCRIPT_PATH := "res://entities/vehicles/VehicleController.gd"
static var staged_build_enabled: bool = true
static var _build_queue: Array = []
static var _build_pump_frame: int = -1
## Perf counters (always on, 2 ticks per stage): cumulative and max single build-stage cost.
static var perf_build_usec: int = 0
static var perf_build_max_usec: int = 0
var _staged_build_wanted: bool = false
var _build_stage: int = 0
var _build_running: bool = false


func is_visual_build_complete() -> bool:
	return _build_stage >= BUILD_STAGE_DONE


func _queue_staged_build() -> void:
	var tree: SceneTree = get_tree()
	var script_res: Script = load(SELF_SCRIPT_PATH) as Script
	if tree == null or script_res == null or not script_res.has_method(&"_pump_staged_builds"):
		_finish_staged_build()
		return
	_build_queue.append(weakref(self))
	var cb := Callable(script_res, &"_pump_staged_builds")
	if not tree.process_frame.is_connected(cb):
		tree.process_frame.connect(cb)


## Number of vehicles still waiting on staged build stages (VehicleSpawnDirector spawns only when 0,
## so a spawn frame never also runs a build stage).
static func staged_builds_pending() -> int:
	return _build_queue.size()


## SceneTree.process_frame: runs ONE build stage per frame in total (FIFO over vehicles).
static func _pump_staged_builds() -> void:
	var f: int = Engine.get_process_frames()
	if f == _build_pump_frame:
		return
	_build_pump_frame = f
	var tries: int = _build_queue.size()
	while tries > 0 and not _build_queue.is_empty():
		tries -= 1
		var v: Object = (_build_queue[0] as WeakRef).get_ref()
		if v == null or not is_instance_valid(v) or (v as Node).is_queued_for_deletion() \
				or int(v.get(&"_build_stage")) >= BUILD_STAGE_DONE:
			_build_queue.pop_front()
			continue
		if not (v as Node).is_inside_tree():
			_build_queue.push_back(_build_queue.pop_front())
			continue
		v.call(&"_run_build_stage")
		if int(v.get(&"_build_stage")) >= BUILD_STAGE_DONE:
			_build_queue.pop_front()
		return


func _run_build_stage() -> void:
	if _build_stage >= BUILD_STAGE_DONE or _build_running:
		return
	_build_running = true
	var _pt: int = Time.get_ticks_usec()
	match _build_stage:
		0:
			_defer_prepare = true
			_build_visual_body()
			_defer_prepare = false
			_perf_mark("stage.body", _pt)
		1:
			_defer_optimize = true
			_defer_augment = true
			_run_deferred_prepare()
			_defer_augment = false
			_defer_optimize = false
			_perf_mark("stage.prepare", _pt)
		2:
			_defer_optimize = true
			_run_deferred_augment()
			_defer_optimize = false
			_perf_mark("stage.augment", _pt)
		3:
			_run_deferred_optimize()
			_perf_mark("stage.optimize", _pt)
		4:
			_build_visual_wheels()
			_perf_mark("stage.wheels", _pt)
		5:
			_configure_cameras_and_lights()
			_perf_mark("stage.cams_lights", _pt)
		_:
			_try_attach_engine_audio()
			_refresh_visual_feedback()
			_perf_mark("stage.audio_fx", _pt)
	var _stage_us: int = Time.get_ticks_usec() - _pt
	perf_build_usec += _stage_us
	perf_build_max_usec = maxi(perf_build_max_usec, _stage_us)
	_build_stage += 1
	_build_running = false


## Completes any pending build stages now (seat changes, tests, sync builds).
func _finish_staged_build() -> void:
	while _build_stage < BUILD_STAGE_DONE and not _build_running:
		_run_build_stage()


func _build_visual_rig() -> void:
	_build_visual_body()
	_build_visual_wheels()


func _build_visual_body() -> void:
	if _visual_mount == null:
		_visual_mount = Node3D.new()
		_visual_mount.name = "VisualRoot"
		add_child(_visual_mount)

	for child: Node in _visual_mount.get_children():
		_visual_mount.remove_child(child)
		child.queue_free()

	var _pt: int = Time.get_ticks_usec()
	var built: Node3D = null
	var builder_cb := Callable(VehicleMeshBuilderScript, &"build_vehicle").bind(vehicle_spec_id)
	var registry: Node = get_node_or_null("/root/AssetRegistry")
	if registry != null and registry.has_method(&"instantiate_visual"):
		built = registry.call(&"instantiate_visual", vehicle_spec_id, builder_cb) as Node3D
	if built == null:
		built = VehicleMeshBuilderScript.build_vehicle(vehicle_spec_id)

	_pt = _perf_mark("rig.instantiate", _pt)
	if built != null:
		_visual_root = built
		_ensure_unique_material_overrides(_visual_root)
		_pt = _perf_mark("rig.unique_mats", _pt)
		if _defer_prepare:
			# Staged build: mount now, prepare (emissive/steer/augment) next frame, optimize after.
			_visual_mount.add_child(_visual_root)
			_prepare_pending = true
			_perf_mark("rig.add_child", _pt)
			return
		_prepare_visual_instance(_visual_root)
		_pt = _perf_mark("rig.prepare", _pt)
		_visual_mount.add_child(_visual_root)
		_pt = _perf_mark("rig.add_child", _pt)


func _build_visual_wheels() -> void:
	var _pt: int = Time.get_ticks_usec()
	var registry: Node = get_node_or_null("/root/AssetRegistry")
	# Attach sculpted .glb (or procedural fallback) wheels directly under each VehicleWheel3D.
	var side_map: Dictionary = {
		"WheelFL": true,
		"WheelFR": false,
		"WheelRL": true,
		"WheelRR": false,
	}
	var wheel_asset_id := StringName("%s_wheel" % String(vehicle_spec_id))
	var fallback_wheel_cb := func() -> Node3D:
		var wheel_wrap := Node3D.new()
		wheel_wrap.name = String(wheel_asset_id)
		var mi := MeshInstance3D.new()
		mi.name = "ProceduralWheelMesh"
		mi.mesh = VehicleMeshBuilderScript.build_wheel_mesh(vehicle_spec_id, true)
		wheel_wrap.add_child(mi)
		return wheel_wrap

	for w: VehicleWheel3D in _wheels:
		var existing := w.get_node_or_null("WheelMesh")
		if existing != null:
			w.remove_child(existing)
			existing.queue_free()
		var is_left: bool = bool(side_map.get(w.name, true))
		var wheel_node: Node3D = null
		if registry != null and registry.has_method(&"instantiate_visual"):
			wheel_node = registry.call(&"instantiate_visual", wheel_asset_id, fallback_wheel_cb) as Node3D
		if wheel_node == null:
			wheel_node = fallback_wheel_cb.call() as Node3D
		wheel_node.name = "WheelMesh"
		wheel_node.position = Vector3.ZERO
		wheel_node.rotation = Vector3.ZERO if is_left else Vector3(0.0, PI, 0.0)
		_set_subtree_gi_dynamic(wheel_node)
		w.add_child(wheel_node)
	_perf_mark("rig.wheels", _pt)


func _set_subtree_gi_dynamic(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 135.0
		mi.visibility_range_end_margin = 12.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	for child: Node in node.get_children():
		_set_subtree_gi_dynamic(child)


func _ensure_unique_material_overrides(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override != null:
			# Preserve vertex_color_use_as_albedo as authored (procedural=false, .glb baked cavity AO preserved).
			mi.material_override = mi.material_override.duplicate() as Material
	for child: Node in node.get_children():
		_ensure_unique_material_overrides(child)


func _prepare_visual_instance(root: Node3D) -> void:
	if root == null:
		return

	# 1. Bootstrap per-instance material_override on .glb dynamic single-surface emissive nodes.
	# One pre-order pass collects every wanted node (was 9 recursive find_child scans).
	var found: Dictionary = {}
	_collect_named_nodes(root, found)
	for node_name: String in DYNAMIC_EMISSIVE_NODES:
		var mi := found.get(node_name) as MeshInstance3D
		if mi == null or mi.mesh == null or mi.mesh.get_surface_count() <= 0:
			continue
		if mi.material_override == null:
			var src_mat: Material = mi.mesh.surface_get_material(0)
			if src_mat != null:
				var dup_mat: Material = src_mat.duplicate() as Material
				if dup_mat is StandardMaterial3D:
					(dup_mat as StandardMaterial3D).emission_enabled = true
				mi.material_override = dup_mat
		if node_name == "HeadlightLenses" and not mi.has_meta(&"base_emission"):
			var default_e: float = 2.6
			if mi.material_override is StandardMaterial3D:
				var src_e: float = (mi.material_override as StandardMaterial3D).emission_energy_multiplier
				if src_e > 0.1:
					default_e = minf(src_e, 2.8)
			mi.set_meta(&"base_emission", default_e)

	# 2. Cache SteeringWheel base_rotation once and normalize steer_axis to StringName.
	var steer_node := found.get("SteeringWheel") as Node3D
	if steer_node != null:
		if not steer_node.has_meta(&"base_rotation"):
			steer_node.set_meta(&"base_rotation", steer_node.rotation)
		if steer_node.has_meta(&"steer_axis"):
			steer_node.set_meta(&"steer_axis", StringName(String(steer_node.get_meta(&"steer_axis", &"z")).to_lower()))

	# 3. Augment optional cockpit/siren/damage-smoke interactive nodes if absent on .glb.
	# (Staged builds run this on the next frame: _run_deferred_augment.)
	if _defer_augment:
		_augment_pending = true
		return
	_augment_and_optimize(root)


func _augment_and_optimize(root: Node3D) -> void:
	var _pt: int = Time.get_ticks_usec()
	VehicleMeshBuilderScript.augment_glb_interactive_nodes(root, vehicle_spec_id)
	_pt = _perf_mark("prep.augment", _pt)

	# 4. Dynamic GI, shadow pruning, windshield rain, exterior clearcoat, and LIDAR glass.
	# (Staged builds run this on the next frame: _run_deferred_optimize.)
	if _defer_optimize:
		_optimize_pending = true
		return
	_optimize_prepared_visual(root)
	_perf_mark("prep.optimize", _pt)


var _defer_optimize: bool = false
var _optimize_pending: bool = false
var _defer_prepare: bool = false
var _prepare_pending: bool = false
var _defer_augment: bool = false
var _augment_pending: bool = false


## Pre-order walk recording the first node for each name in DYNAMIC_EMISSIVE_NODES + SteeringWheel.
func _collect_named_nodes(node: Node, out: Dictionary) -> void:
	for child: Node in node.get_children():
		var n: String = String(child.name)
		if not out.has(n) and (n == "SteeringWheel" or DYNAMIC_EMISSIVE_NODES.has(n)):
			out[n] = child
		_collect_named_nodes(child, out)


func _run_deferred_augment() -> void:
	if not _augment_pending:
		return
	_augment_pending = false
	if _visual_root != null and is_instance_valid(_visual_root):
		_augment_and_optimize(_visual_root)


func _run_deferred_prepare() -> void:
	if not _prepare_pending:
		return
	_prepare_pending = false
	if _visual_root != null and is_instance_valid(_visual_root):
		_prepare_visual_instance(_visual_root)


func _run_deferred_optimize() -> void:
	if not _optimize_pending:
		return
	_optimize_pending = false
	if _visual_root != null and is_instance_valid(_visual_root):
		_optimize_prepared_visual(_visual_root)


## Level-load prewarm (VehicleSpawnDirector): on a bare, never-added instance, run the cold
## first-of-type parts of the visual build (glb template prepare/optimize, material library,
## contact shadow) so the first staged build of each type during play stays in budget.
func prewarm_visual_for_spec(spec_id: StringName, registry: Node) -> void:
	vehicle_spec_id = spec_id
	var built: Node3D = null
	if registry != null and registry.has_method(&"instantiate_visual"):
		built = registry.call(&"instantiate_visual", spec_id, Callable()) as Node3D
	if built != null:
		_ensure_unique_material_overrides(built)
		_prepare_visual_instance(built)
		built.free()
	var mat_lib: Script = _load_material_library()
	if mat_lib != null and mat_lib.has_method(&"get_contact_ao_shadow"):
		mat_lib.call(&"get_contact_ao_shadow")
	_windshield_rain_mats.clear()
	_cab_clearcoat_mats.clear()
	_cockpit_ssr_applied_targets.clear()


func _optimize_prepared_visual(root: Node3D) -> void:
	_windshield_rain_mats.clear()
	_cab_clearcoat_mats.clear()
	_cockpit_ssr_overrides_applied = false
	_cockpit_ssr_applied_targets.clear()
	var mat_lib: Script = _load_material_library()
	var shader_cfg: Dictionary = _get_vehicle_shader_config()
	_optimize_visual_meshes(root, mat_lib, shader_cfg)


func _load_material_library() -> Script:
	if ResourceLoader.exists(MATERIAL_LIBRARY_PATH):
		var res: Resource = ResourceLoader.load(MATERIAL_LIBRARY_PATH)
		if res is Script:
			return res as Script
	return null


func _get_vehicle_shader_config() -> Dictionary:
	match vehicle_spec_id:
		SchemasScript.VEH_BOILERMAKER_SPECIAL:
			return {
				"is_cabbed": true,
				"cabin_center": Vector3(0.0, 2.05, -0.55),
				"driver_sight": Vector2(0.48, 2.22),
				"glass_tint": Color(0.06, 0.09, 0.13, 0.085),
				"rocker_min_y": 0.76,
				"rocker_max_y": 1.18,
				"grime_strength": 0.48,
			}
		SchemasScript.VEH_PUPD_INTERCEPTOR:
			return {
				"is_cabbed": true,
				"cabin_center": Vector3(0.0, 0.88, -0.22),
				"driver_sight": Vector2(0.40, 1.14),
				"glass_tint": Color(0.05, 0.08, 0.12, 0.095),
				"rocker_min_y": 0.21,
				"rocker_max_y": 0.58,
				"grime_strength": 0.62,
			}
		SchemasScript.VEH_TURBO_GATOR:
			return {
				"is_cabbed": true,
				"cabin_center": Vector3(0.0, 1.12, -0.10),
				"driver_sight": Vector2(0.34, 1.24),
				"glass_tint": Color(0.06, 0.09, 0.13, 0.085),
				"rocker_min_y": 0.42,
				"rocker_max_y": 0.78,
				"grime_strength": 0.68,
			}
		_:
			return {
				"is_cabbed": false,
				"cabin_center": Vector3.ZERO,
				"driver_sight": Vector2.ZERO,
				"glass_tint": Color(0.06, 0.09, 0.13, 0.12),
				"rocker_min_y": 0.18,
				"rocker_max_y": 0.38,
				"grime_strength": 0.52,
			}


func _optimize_visual_meshes(node: Node, mat_lib: Script = null, shader_cfg: Dictionary = {}) -> void:
	if shader_cfg.is_empty():
		shader_cfg = _get_vehicle_shader_config()
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		mi.visibility_range_end = 175.0
		mi.visibility_range_end_margin = 16.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		var lower_name: String = mi.name.to_lower()
		var disable_shadow: bool = lower_name.contains("damagesmoke")
		if not disable_shadow:
			for token: String in NO_SHADOW_MESH_TOKENS:
				if lower_name.contains(token):
					disable_shadow = true
					break
		if disable_shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var is_siren_node: bool = lower_name.contains("siren")
		var is_excluded_paint_node: bool = false
		for ptok: String in INTERIOR_OR_NON_PAINT_TOKENS:
			if lower_name.contains(ptok):
				is_excluded_paint_node = true
				break

		if mi.mesh != null and mi.material_override == null:
			var surf_count: int = mi.mesh.get_surface_count()
			var glass_surf_count: int = 0
			var is_cabbed: bool = bool(shader_cfg.get("is_cabbed", false))
			var has_windshield_factory: bool = (mat_lib != null and mat_lib.has_method(&"get_cockpit_windshield_rain"))
			var has_clearcoat_factory: bool = (mat_lib != null and mat_lib.has_method(&"get_vehicle_clearcoat_rain"))
			var rocker_min_y: float = float(shader_cfg.get("rocker_min_y", 0.20))
			var rocker_max_y: float = float(shader_cfg.get("rocker_max_y", 0.62))
			var grime_strength: float = float(shader_cfg.get("grime_strength", 0.58))

			for s: int in range(surf_count):
				var mat: Material = mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var bmat := mat as BaseMaterial3D
					var mat_name: String = bmat.resource_name
					if bmat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and bmat.albedo_color.a < 0.75:
						if is_siren_node:
							# Glossy dark reflective LIDAR optic puck on SirenHousing (never windshield rain!).
							var lidar_mat := StandardMaterial3D.new()
							lidar_mat.albedo_color = Color(0.03, 0.04, 0.06, 0.82)
							lidar_mat.metallic = 0.15
							lidar_mat.roughness = 0.06
							lidar_mat.clearcoat_enabled = true
							lidar_mat.clearcoat = 1.0
							lidar_mat.clearcoat_roughness = 0.04
							lidar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
							lidar_mat.cull_mode = BaseMaterial3D.CULL_BACK
							mi.set_surface_override_material(s, lidar_mat)
							glass_surf_count += 1
						else:
							var is_cab_glass: bool = (
								is_cabbed
								and (
									mat_name == "Mat_cockpit_glass"
									or mat_name == "Mat_tinted_canopy"
									or mat_name == "windshield_glass"
								)
							)
							var rain_bound: bool = false
							if is_cab_glass and has_windshield_factory:
								var is_tinted_side: bool = (mat_name == "Mat_tinted_canopy")
								var rain_var: Variant = mat_lib.call(&"get_cockpit_windshield_rain", vehicle_spec_id, is_tinted_side)
								if rain_var is ShaderMaterial:
									var rain_mat := rain_var as ShaderMaterial
									rain_mat.set_shader_parameter(&"cabin_center_local", shader_cfg["cabin_center"])
									rain_mat.set_shader_parameter(&"driver_sight_xy", shader_cfg["driver_sight"])
									rain_mat.set_shader_parameter(&"glass_tint", shader_cfg["glass_tint"])
									rain_mat.set_shader_parameter(&"is_tinted_side_glass", 1.0 if is_tinted_side else 0.0)
									mi.set_surface_override_material(s, rain_mat)
									_windshield_rain_mats.append(rain_mat)
									glass_surf_count += 1
									rain_bound = true
							if not rain_bound:
								var dup := bmat.duplicate() as BaseMaterial3D
								if dup != null:
									dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
									dup.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
									dup.albedo_color = Color(
										bmat.albedo_color.r * 0.12,
										bmat.albedo_color.g * 0.15,
										bmat.albedo_color.b * 0.20,
										minf(bmat.albedo_color.a, 0.12)
									)
									dup.disable_fog = true
									dup.disable_ambient_light = true
									dup.disable_receive_shadows = true
									dup.cull_mode = BaseMaterial3D.CULL_BACK
									mi.set_surface_override_material(s, dup)
									glass_surf_count += 1
					elif (
						not is_excluded_paint_node
						and has_clearcoat_factory
						and bmat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
						and not bmat.emission_enabled
						and EXTERIOR_PAINT_MAT_NAMES.has(mat_name)
					):
						var needs_ssr_damp: bool = (
							vehicle_spec_id == SchemasScript.VEH_BOILERMAKER_SPECIAL
							and (
								lower_name.contains("locomotivecab")
								or lower_name.contains("boiler")
								or lower_name.contains("bellanddomes")
								or lower_name.contains("smokestack")
								or lower_name.contains("locomotiveframe")
							)
						)
						var coat_var: Variant = mat_lib.call(
							&"get_vehicle_clearcoat_rain",
							StringName(mat_name),
							rocker_min_y,
							rocker_max_y,
							grime_strength,
							needs_ssr_damp
						)
						if coat_var is ShaderMaterial:
							var coat_mat := coat_var as ShaderMaterial
							mi.set_surface_override_material(s, coat_mat)
							if needs_ssr_damp:
								_cab_clearcoat_mats.append(coat_mat)
			if glass_surf_count > 0 and glass_surf_count == surf_count:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	for child: Node in node.get_children():
		_optimize_visual_meshes(child, mat_lib, shader_cfg)


func _find_socket(socket_name: StringName) -> Marker3D:
	if _build_stage < 3 and not _build_running and is_inside_tree():
		# Staged build pending: sockets live on the body visual (+ augmented nodes), build them now.
		while _build_stage < 3 and not _build_running:
			_run_build_stage()
	if _visual_root == null:
		return null
	var registry: Node = get_node_or_null("/root/AssetRegistry")
	if registry != null and registry.has_method(&"get_socket"):
		var found: Variant = registry.call(&"get_socket", _visual_root, socket_name)
		if found is Marker3D:
			return found as Marker3D
	var node: Node = _visual_root.find_child(String(socket_name), true, false)
	if node is Marker3D:
		return node as Marker3D
	return null


func _configure_cameras_and_lights() -> void:
	if _cockpit_cam != null:
		var sock_cp: Marker3D = _find_socket(&"Socket_CockpitCam")
		if sock_cp != null:
			_cockpit_cam.position = sock_cp.position
			_cockpit_cam.rotation = sock_cp.rotation
		_cockpit_base_rotation = _cockpit_cam.rotation
		_cockpit_cam.clear_current(false)

	if _chase_pivot != null:
		var sock_ch: Marker3D = _find_socket(&"Socket_ChasePivot")
		if sock_ch != null:
			_chase_pivot.position = sock_ch.position
			_chase_base_pitch = sock_ch.rotation.x
		else:
			_chase_base_pitch = _chase_pivot.rotation.x
		_chase_pivot.rotation = Vector3(_chase_base_pitch, PI, 0.0)

	if _chase_spring_arm != null:
		_chase_spring_arm.add_excluded_object(get_rid())
		_chase_spring_arm.rotation = Vector3.ZERO

	if _chase_cam != null:
		_chase_cam.rotation = Vector3.ZERO
		if _chase_spring_arm != null:
			_chase_cam.position = Vector3(0.0, 0.0, _chase_spring_arm.spring_length)
		_chase_cam.clear_current(false)

	if _headlight_l != null:
		var sock_hl: Marker3D = _find_socket(&"Socket_HeadlightL")
		if sock_hl != null:
			_headlight_l.position = sock_hl.position
			_headlight_l.rotation = sock_hl.rotation
		_headlight_l.distance_fade_enabled = true
		_headlight_l.distance_fade_begin = 60.0
		_headlight_l.distance_fade_length = 25.0
		_headlight_l.light_volumetric_fog_energy = 0.35
		_headlight_l.light_cull_mask = WORLD_LIGHT_CULL_MASK
		_base_headlight_energy_l = minf(_headlight_l.light_energy, 3.6)
		_headlight_l.light_energy = _base_headlight_energy_l

	if _headlight_r != null:
		var sock_hr: Marker3D = _find_socket(&"Socket_HeadlightR")
		if sock_hr != null:
			_headlight_r.position = sock_hr.position
			_headlight_r.rotation = sock_hr.rotation
		_headlight_r.distance_fade_enabled = true
		_headlight_r.distance_fade_begin = 60.0
		_headlight_r.distance_fade_length = 25.0
		_headlight_r.light_volumetric_fog_energy = 0.35
		_headlight_r.light_cull_mask = WORLD_LIGHT_CULL_MASK
		_base_headlight_energy_r = minf(_headlight_r.light_energy, 3.6)
		_headlight_r.light_energy = _base_headlight_energy_r

	var _pt: int = Time.get_ticks_usec()
	_configure_cabin_fill_light()
	_pt = _perf_mark("cams.fill", _pt)
	_configure_headlight_cones()
	_pt = _perf_mark("cams.cones", _pt)
	_configure_underbody_contact_shadow()
	_perf_mark("cams.shadow", _pt)


func _configure_headlight_cones() -> void:
	# Strictly skip HoverMicro (VEH_SPIN_SCOOTER) to preserve t1_combat_vehicles.gd:2721 AABB lock.
	if vehicle_spec_id == SchemasScript.VEH_SPIN_SCOOTER:
		return
	if _headlight_l == null or _headlight_r == null:
		return
	var existing: Node = get_node_or_null("HeadlightConesMMI")
	if existing != null:
		remove_child(existing)
		existing.queue_free()
	_headlight_cones_mmi = null

	# Spike budget: the cone mesh + beam material are identical per spec, build once and share.
	if _cone_mesh_cache.has(vehicle_spec_id):
		_add_headlight_cones_mmi(_cone_mesh_cache[vehicle_spec_id] as ArrayMesh)
		return
	if not ResourceLoader.exists(SHADER_VOLUMETRIC_BEAM_PATH):
		return
	var beam_shader: Shader = ResourceLoader.load(SHADER_VOLUMETRIC_BEAM_PATH) as Shader
	if beam_shader == null:
		return

	var cone_len: float = 12.0
	var r_apex: float = 0.14
	var r_far: float = 1.85
	var beam_color := Color(1.00, 0.83, 0.54, 0.38)
	var beam_energy: float = 1.60
	var edge_softness: float = 2.8
	var near_camera_fade: float = 3.4
	var soft_depth_fade: float = 1.3
	if vehicle_spec_id == SchemasScript.VEH_PUPD_INTERCEPTOR:
		cone_len = 10.5
		r_apex = 0.11
		r_far = 1.45
		beam_color = Color(0.84, 0.91, 1.00, 0.42)
		beam_energy = 1.65
		edge_softness = 2.6
		near_camera_fade = 3.2
		soft_depth_fade = 1.2

	var beam_mat := ShaderMaterial.new()
	beam_mat.shader = beam_shader
	beam_mat.set_shader_parameter(&"beam_color", beam_color)
	beam_mat.set_shader_parameter(&"beam_energy", beam_energy)
	beam_mat.set_shader_parameter(&"edge_softness", edge_softness)
	beam_mat.set_shader_parameter(&"near_camera_fade", near_camera_fade)
	beam_mat.set_shader_parameter(&"soft_depth_fade", soft_depth_fade)

	var cone_mesh: ArrayMesh = _build_headlight_cone_mesh(cone_len, r_apex, r_far, beam_mat)
	_cone_mesh_cache[vehicle_spec_id] = cone_mesh
	_add_headlight_cones_mmi(cone_mesh)


static var _cone_mesh_cache: Dictionary = {}   # spec_id -> ArrayMesh (with beam ShaderMaterial)


func _add_headlight_cones_mmi(cone_mesh: ArrayMesh) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 2
	mm.mesh = cone_mesh
	mm.set_instance_transform(0, _headlight_l.transform)
	mm.set_instance_transform(1, _headlight_r.transform)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "HeadlightConesMMI"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.visibility_range_end = 75.0
	mmi.visibility_range_end_margin = 10.0
	mmi.visible = (not _is_destroyed) and (_optic_blind_timer <= 0.0)
	add_child(mmi)
	_headlight_cones_mmi = mmi


func _build_headlight_cone_mesh(cone_len: float, r_apex: float, r_far: float, mat: ShaderMaterial) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 10
	var z_near: float = -0.25
	var z_far: float = -maxf(cone_len, 1.0)
	var span: float = maxf(absf(z_far - z_near), 0.25)
	var slope: float = (r_far - r_apex) / span

	for i: int in range(segs):
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)
		var a0: float = u0 * TAU
		var a1: float = u1 * TAU
		var rad0 := Vector3(cos(a0), sin(a0), 0.0)
		var rad1 := Vector3(cos(a1), sin(a1), 0.0)
		var n0: Vector3 = (rad0 + Vector3(0.0, 0.0, slope)).normalized()
		var n1: Vector3 = (rad1 + Vector3(0.0, 0.0, slope)).normalized()
		var p0 := Vector3(rad0.x * r_apex, rad0.y * r_apex, z_near)
		var p1 := Vector3(rad1.x * r_apex, rad1.y * r_apex, z_near)
		var q0 := Vector3(rad0.x * r_far, rad0.y * r_far, z_far)
		var q1 := Vector3(rad1.x * r_far, rad1.y * r_far, z_far)

		# CW outward winding for Godot 4 cull_back: (v2 - v0).cross(v1 - v0) points outward.
		st.set_normal(n0)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(p0)
		st.set_normal(n1)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(p1)
		st.set_normal(n1)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(q1)

		st.set_normal(n0)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(p0)
		st.set_normal(n1)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(q1)
		st.set_normal(n0)
		st.set_uv(Vector2(u0, 1.0))
		st.add_vertex(q0)

	var mesh: ArrayMesh = st.commit()
	if mesh != null and mesh.get_surface_count() > 0 and mat != null:
		mesh.surface_set_material(0, mat)
	return mesh


func _configure_underbody_contact_shadow() -> void:
	# Strictly skip HoverMicro (VEH_SPIN_SCOOTER) to preserve t1_combat_vehicles.gd:2721 AABB lock.
	if vehicle_spec_id == SchemasScript.VEH_SPIN_SCOOTER:
		return
	var existing: Node = get_node_or_null("UnderbodyContactShadowMMI")
	if existing != null:
		remove_child(existing)
		existing.queue_free()
	_underbody_shadow_mmi = null

	var mat_lib: Script = _load_material_library()
	if mat_lib == null or not mat_lib.has_method(&"get_contact_ao_shadow"):
		return
	var shadow_var: Variant = mat_lib.call(&"get_contact_ao_shadow")
	if not (shadow_var is ShaderMaterial):
		return
	var shadow_mat := shadow_var as ShaderMaterial

	var quad_size := Vector2(2.05, 3.65)
	_underbody_shadow_z_offset = 0.0
	match vehicle_spec_id:
		SchemasScript.VEH_PUPD_INTERCEPTOR:
			quad_size = Vector2(2.30, 5.05)
			_underbody_shadow_z_offset = 0.04
		SchemasScript.VEH_BOILERMAKER_SPECIAL:
			quad_size = Vector2(2.80, 7.60)
			_underbody_shadow_z_offset = 0.25
		SchemasScript.VEH_TURBO_GATOR:
			quad_size = Vector2(2.05, 3.65)
			_underbody_shadow_z_offset = 0.0

	var quad := PlaneMesh.new()
	quad.size = quad_size
	quad.material = shadow_mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = 1
	mm.mesh = quad
	var init_y: float = maxf(_get_min_wheel_bottom_local_y() + 0.08, 0.02)
	mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, Vector3(0.0, init_y, _underbody_shadow_z_offset)))
	mm.set_instance_custom_data(0, Color(0.86, 0.14, 0.68, 0.0))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "UnderbodyContactShadowMMI"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.visibility_range_end = 135.0
	mmi.visibility_range_end_margin = 15.0
	add_child(mmi)
	_underbody_shadow_mmi = mmi


func _configure_cabin_fill_light() -> void:
	# Physically grounded dim warm cabin fill for the 3 cabbed vehicles (skip open scooter).
	# Kept active whenever `not _is_destroyed` (never gated on `_current_driver != null`).
	var fill_pos: Vector3 = Vector3.ZERO
	var fill_color: Color = Color(1.0, 0.80, 0.54, 1.0)
	var fill_energy: float = 0.0
	var fill_specular: float = 0.30
	var fill_range: float = 2.0
	var fade_begin: float = 16.0
	var fade_length: float = 6.0

	match vehicle_spec_id:
		SchemasScript.VEH_BOILERMAKER_SPECIAL:
			fill_pos = Vector3(0.32, 2.34, -0.18)
			fill_color = Color(1.0, 0.78, 0.50, 1.0)
			fill_energy = 0.38
			fill_specular = 0.35
			fill_range = 2.4
			fade_begin = 18.0
			fade_length = 8.0
		SchemasScript.VEH_PUPD_INTERCEPTOR:
			fill_pos = Vector3(0.28, 1.24, 0.05)
			fill_color = Color(0.95, 0.86, 0.72, 1.0)
			fill_energy = 0.30
			fill_specular = 0.30
			fill_range = 2.0
			fade_begin = 16.0
			fade_length = 6.0
		SchemasScript.VEH_TURBO_GATOR:
			fill_pos = Vector3(0.22, 1.62, 0.14)
			fill_color = Color(1.0, 0.82, 0.56, 1.0)
			fill_energy = 0.28
			fill_specular = 0.30
			fill_range = 2.1
			fade_begin = 16.0
			fade_length = 6.0
		_:
			return

	var fill := get_node_or_null("CabinFillLight") as OmniLight3D
	if fill == null:
		fill = OmniLight3D.new()
		fill.name = "CabinFillLight"
		add_child(fill)
	fill.position = fill_pos
	fill.light_color = fill_color
	fill.light_energy = 0.0 if _is_destroyed else fill_energy
	fill.light_specular = fill_specular
	fill.omni_range = fill_range
	fill.omni_attenuation = 1.4
	fill.shadow_enabled = false
	fill.light_volumetric_fog_energy = 0.0
	fill.distance_fade_enabled = true
	fill.distance_fade_begin = fade_begin
	fill.distance_fade_length = fade_length
	fill.light_cull_mask = WORLD_LIGHT_CULL_MASK
	_cabin_fill_light = fill
	_base_cabin_fill_energy = fill_energy


func _configure_cowcatcher() -> void:
	if _cowcatcher_area == null:
		return
	_cowcatcher_area.collision_layer = 0
	_cowcatcher_area.collision_mask = 28  # 0x1C = VEHICLES | ENEMIES_NPCS | DYNAMIC_PROPS
	if not _cowcatcher_area.monitoring:
		_cowcatcher_area.set_deferred(&"monitoring", true)
	if _cowcatcher_area.monitorable:
		_cowcatcher_area.set_deferred(&"monitorable", false)
	if not _cowcatcher_area.body_entered.is_connected(_on_cowcatcher_body_entered):
		_cowcatcher_area.body_entered.connect(_on_cowcatcher_body_entered)


func _try_attach_engine_audio() -> void:
	if is_instance_valid(_engine_audio):
		return
	if not ResourceLoader.exists("res://audio/EngineAudioNode3D.gd"):
		return
	var script_res: Resource = ResourceLoader.load("res://audio/EngineAudioNode3D.gd")
	if not (script_res is GDScript):
		return
	var inst: Variant = (script_res as GDScript).new()
	if inst is Node3D:
		_engine_audio = inst as Node3D
		_engine_audio.name = "EngineAudio"
		add_child(_engine_audio)
		if _engine_audio.has_method(&"configure_profile") and _spec != null:
			var audio_profile: StringName = _spec.engine_synth_profile
			if _spec.id == SchemasScript.VEH_SPIN_SCOOTER or vehicle_spec_id == SchemasScript.VEH_SPIN_SCOOTER:
				audio_profile = &"scooter_ev"
			_engine_audio.call(&"configure_profile", audio_profile, _spec.has_train_horn)
		if _engine_audio.has_method(&"set_engine_active"):
			_engine_audio.call(&"set_engine_active", _has_driver)


# ==============================================================================
# 2. Input Handling (ZERO [F] vehicle_enter_exit handling!)
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if _is_destroyed or not _is_local_driver():
		return

	if event.is_action_pressed(&"vehicle_camera_toggle"):
		toggle_camera_mode()
		_mark_input_handled()
		return

	if event.is_action_pressed(&"vehicle_horn") and not event.is_echo():
		var cur_frame: int = Engine.get_physics_frames()
		if _last_horn_physics_frame != cur_frame:
			_last_horn_physics_frame = cur_frame
			_local_horn_press()
		_prev_horn_pressed = true
		_mark_input_handled()
		return

	if (
		event.is_action_pressed(&"move_forward")
		or event.is_action_pressed(&"move_back")
		or event.is_action_pressed(&"move_left")
		or event.is_action_pressed(&"move_right")
		or event.is_action_pressed(&"vehicle_handbrake")
		or event.is_action_pressed(&"vehicle_boost")
	):
		_programmatic_control_active = false

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens: float = 0.0028
		if _is_third_person:
			_chase_orbit_yaw = wrapf(_chase_orbit_yaw - mm.relative.x * sens, -PI, PI)
			_chase_orbit_pitch = clampf(_chase_orbit_pitch - mm.relative.y * sens, -0.55, 0.25)
			_chase_idle_timer = 0.0
		else:
			_cockpit_look_yaw = clampf(_cockpit_look_yaw - mm.relative.x * sens, -0.70, 0.70)
			_cockpit_look_pitch = clampf(_cockpit_look_pitch - mm.relative.y * sens, -0.22, 0.30)


func _mark_input_handled() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()


# ==============================================================================
# 3. Physics Simulation (Jolt 3D @ 120 Hz)
# ==============================================================================

## Perf probe (tests/pve/life/perf_vehicles.gd): when perf_debug, accumulate the
## wall time of every instance's _process/_physics_process into these statics.
static var perf_debug: bool = false
static var perf_proc_usec: int = 0
static var perf_phys_usec: int = 0
static var perf_max_call_usec: int = 0
static var perf_max_call_info: String = ""
## label -> [sum_usec, count, max_usec] (perf_debug only).
static var perf_marks: Dictionary = {}


static func _perf_mark(label: String, t_prev: int) -> int:
	var now: int = Time.get_ticks_usec()
	if perf_debug:
		var e: Array = perf_marks.get(label, [0, 0, 0])
		var us: int = now - t_prev
		e[0] = int(e[0]) + us
		e[1] = int(e[1]) + 1
		e[2] = maxi(int(e[2]), us)
		perf_marks[label] = e
	return now


func _perf_note_call(kind: String, us: int) -> void:
	if us > perf_max_call_usec:
		perf_max_call_usec = us
		perf_max_call_info = "%s %s dormant=%s stream_frozen=%s destroyed=%s proc=%s" % [kind, name, str(_dormant), str(_stream_frozen), str(_is_destroyed), str(is_processing())]

## CPU budget: parked-vehicle dormancy + per-frame visual LOD.
## Host: an unoccupied, still, grounded vehicle with no status effects goes dormant after
## DORMANT_AFTER_SEC: frozen (kinematic), physics reduced to a staggered 4 Hz wake poll,
## _process + engine audio stopped. Woken by seat changes, damage/EMP/cryo/hacks,
## programmatic control, horn, destruction, or a moving vehicle coming close.
## Clients: unoccupied vehicles at rest skip interpolation and stop _process the same way.
const DORMANT_AFTER_SEC: float = 1.0
const DORMANT_CHECK_SEC: float = 0.25
const DORMANT_STILL_SPEED: float = 0.15
const DORMANT_WAKE_POLL_SEC: float = 0.1
const PROC_LOD_REFRESH_SEC: float = 0.5
const PROC_LOD_NEAR_M: float = 40.0
const PROC_LOD_MID_M: float = 150.0
const PROC_LOD_MID_STRIDE: int = 4
const PROC_LOD_FAR_STRIDE: int = 30
static var _dormant_registry: Array = []
var _dormant: bool = false
var _dormant_since_msec: int = 0
var _dormant_still_t: float = 0.0
var _dormant_accum: float = 0.0
var _contact_wake_accum: float = 0.0
var _stream_idle_published: bool = false
var _client_idle: bool = false
var _client_idle_accum: float = 0.0
var _proc_lod_accum: float = 0.0
var _proc_lod_timer: float = randf() * PROC_LOD_REFRESH_SEC
var _proc_lod_stride: int = 1
var _proc_frame_i: int = randi() % 64
var _proc_idle_checks: int = 0


func _physics_process(delta: float) -> void:
	if perf_debug:
		var t0: int = Time.get_ticks_usec()
		_physics_process_body(delta)
		var us: int = Time.get_ticks_usec() - t0
		perf_phys_usec += us
		_perf_note_call("phys", us)
		return
	_physics_process_body(delta)


func _physics_process_body(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if _fallback_exit_cooldown > 0.0:
		_fallback_exit_cooldown = maxf(0.0, _fallback_exit_cooldown - delta)
	if not _is_host_safe():
		_client_physics_tick(delta)
		return
	if _dormant and not _host_dormant_tick(delta):
		return
	_host_validate_occupants()
	if _wreck_timer >= 0.0:
		_wreck_timer -= delta
		if _wreck_timer < 0.0:
			_host_despawn_wreck()
			return
	if _host_streaming_tick(delta):
		# Frozen + unoccupied: state is static, publish once (not every tick).
		if not _stream_idle_published or _any_seat_occupied():
			_stream_idle_published = true
			_host_publish_net_state()
			_host_move_occupants()
		return
	_stream_idle_published = false
	if _pending_spawn_ground_snap:
		_run_deferred_spawn_ground_snap()
	elif _spawn_snap_physics_retry:
		_spawn_snap_physics_retry = false
		if linear_velocity.is_finite() and linear_velocity.length_squared() < 0.0625 and not _is_grounded():
			_snap_spawn_or_reset_to_ground()
	elif _has_prev_physics_pos:
		if (
			global_position.is_finite()
			and _prev_physics_pos.is_finite()
			and global_position.distance_squared_to(_prev_physics_pos) > 0.04
			and linear_velocity.is_finite()
			and linear_velocity.length_squared() < 0.0625
		):
			_snap_spawn_or_reset_to_ground()

	_tick_timers(delta)
	_apply_gyro_anti_roll()

	if not _is_destroyed and current_hp <= 0.0:
		_handle_vehicle_destroyed()

	var throttle_in: float = 0.0
	var steer_in: float = 0.0
	var brake_in: float = 0.0
	var handbrake_in: bool = false
	var boost_in: bool = false

	var live_throttle: float = 0.0
	var live_steer: float = 0.0
	var live_handbrake: bool = false
	var live_boost: bool = false
	var has_live_input: bool = false
	var local_driver: bool = _is_local_driver()
	if local_driver and not _is_destroyed:
		var live: Dictionary = _read_live_drive_input()
		live_throttle = float(live["throttle"])
		live_steer = float(live["steer"])
		live_handbrake = bool(live["handbrake"])
		live_boost = bool(live["boost"])
		has_live_input = bool(live["any"])
	else:
		_prev_horn_pressed = false

	var remote_driver: bool = _has_driver and not local_driver
	if remote_driver:
		_remote_input_age += delta

	if _is_destroyed:
		throttle_in = 0.0
		steer_in = 0.0
		brake_in = 1.0
		handbrake_in = false
		boost_in = false
	elif _programmatic_control_active:
		throttle_in = _cmd_throttle
		steer_in = _cmd_steer
		brake_in = _cmd_brake
		handbrake_in = _cmd_handbrake
		boost_in = _cmd_boost
		if has_live_input:
			if absf(_cmd_throttle) <= 0.01 and absf(live_throttle) > 0.01:
				throttle_in = live_throttle
			if absf(_cmd_steer) <= 0.01 and absf(live_steer) > 0.01:
				steer_in = live_steer
			if not _cmd_handbrake and live_handbrake:
				handbrake_in = true
			if not _cmd_boost and live_boost:
				boost_in = true
	elif local_driver:
		throttle_in = live_throttle
		steer_in = live_steer
		handbrake_in = live_handbrake
		boost_in = live_boost
	elif remote_driver and _remote_input_age <= NET_INPUT_TIMEOUT_SEC and not _remote_input.is_empty():
		throttle_in = float(_remote_input.get("throttle", 0.0))
		steer_in = float(_remote_input.get("steer", 0.0))
		brake_in = float(_remote_input.get("brake", 0.0))
		handbrake_in = bool(_remote_input.get("handbrake", false))
		boost_in = bool(_remote_input.get("boost", false))

	var fwd_speed: float = linear_velocity.dot(global_basis.z)
	if not is_finite(fwd_speed):
		fwd_speed = 0.0
	var abs_speed: float = absf(fwd_speed)
	var top_speed: float = _spec.top_speed_mps if _spec != null else 28.0
	var max_force_total: float = _spec.max_engine_force if _spec != null else 6800.0
	var per_wheel_brake_max: float = _get_per_wheel_brake_impulse(delta)

	var propulsion_disabled: bool = _is_destroyed or _emp_stun_timer > 0.0 or _can_hijack_brake_timer > 0.0
	if propulsion_disabled:
		engine_force = 0.0
		for w: VehicleWheel3D in _wheels:
			w.engine_force = 0.0
		if _is_destroyed:
			steering = 0.0
			_current_steer_rad = 0.0
			linear_damp = maxf(linear_damp, 4.0)
		_restore_wheel_slips_and_clear_wheel_brakes()
		var disabled_brake_mult: float = 2.5 if _is_destroyed else 1.0
		brake = _clamp_brake_impulse_to_motion(per_wheel_brake_max * disabled_brake_mult, abs_speed, delta)
		_is_boosting = false
		_is_braking = true
	else:
		# Speed-sensitive steering smoothing
		var speed_ratio: float = clampf(abs_speed / maxf(1.0, top_speed), 0.0, 1.0)
		var max_steer: float = lerpf(steer_angle_low_rad, steer_angle_high_rad, speed_ratio)
		_current_steer_rad = move_toward(_current_steer_rad, steer_in * max_steer, 3.8 * delta)
		steering = _current_steer_rad

		# Evaluate service brakes BEFORE LN2 boost so braking always cancels boost
		var wants_service_brake: bool = (
			brake_in > 0.05
			or (throttle_in < -0.1 and fwd_speed > 1.0)
			or (throttle_in > 0.1 and fwd_speed < -1.0)
		)

		# HoverMicro [SPACE] Bunny-Hop vs 4-wheel Handbrake Drift rear slip modulation
		var handbrake_drift_active: bool = false
		if vehicle_spec_id == SchemasScript.VEH_SPIN_SCOOTER:
			_restore_wheel_slips()
			if handbrake_in and not _prev_handbrake:
				trigger_bunny_hop()
		else:
			if handbrake_in:
				handbrake_drift_active = true
				for rw: VehicleWheel3D in _rear_wheels:
					rw.wheel_friction_slip = handbrake_rear_slip
			else:
				_restore_wheel_slips()

		# LN2 Nitrous Boost (strictly gated on not wants_service_brake)
		var ln2_upgraded: bool = _has_upgrade("ln2_nitrous")
		var force_mult: float = 1.0
		var top_mult: float = 1.0
		if not wants_service_brake and boost_in and _boost_fuel > 0.05 and throttle_in > 0.1:
			_is_boosting = true
			_boost_regen_delay = 1.2
			var drain_rate: float = 0.26 if ln2_upgraded else 0.35
			_boost_fuel = maxf(0.0, _boost_fuel - drain_rate * delta)
			force_mult = 1.50 if ln2_upgraded else 1.35
			top_mult = 1.28 if ln2_upgraded else 1.22
		else:
			_is_boosting = false
			if _boost_regen_delay <= 0.0:
				_boost_fuel = minf(1.0, _boost_fuel + 0.16 * delta)

		# Service Brakes vs Reverse vs Forward Governor
		if wants_service_brake:
			engine_force = 0.0
			_clear_per_wheel_brakes()
			var brake_strength: float = clampf(maxf(brake_in, absf(throttle_in)), 0.25, 1.0)
			brake = _clamp_brake_impulse_to_motion(per_wheel_brake_max * brake_strength, abs_speed, delta)
			_is_braking = true
		else:
			brake = 0.0
			_clear_per_wheel_brakes()
			_is_braking = handbrake_drift_active
			var is_ev: bool = (
				vehicle_spec_id == SchemasScript.VEH_PUPD_INTERCEPTOR
				or vehicle_spec_id == SchemasScript.VEH_SPIN_SCOOTER
			)
			var per_wheel_engine: float = max_force_total / float(_traction_wheel_count)
			if throttle_in > 0.01:
				var cap: float = top_speed * top_mult
				var gov: float = clampf(1.0 - maxf(0.0, (fwd_speed - cap * 0.92) / maxf(0.5, cap * 0.10)), 0.0, 1.0)
				var launch_mult: float = 1.0
				if vehicle_spec_id == SchemasScript.VEH_BOILERMAKER_SPECIAL:
					launch_mult = lerpf(1.65, 1.0, clampf(abs_speed / 12.0, 0.0, 1.0))
				elif vehicle_spec_id == SchemasScript.VEH_SPIN_SCOOTER:
					launch_mult = lerpf(1.75, 1.0, clampf(abs_speed / 8.0, 0.0, 1.0))
				engine_force = per_wheel_engine * throttle_in * force_mult * launch_mult * gov
				if not is_ev and _shift_cut_timer > 0.0 and not _is_boosting:
					engine_force *= 0.35
			elif throttle_in < -0.01:
				var rev_cap: float = minf(top_speed * 0.35, 11.0)
				var rev_gov: float = clampf(1.0 - maxf(0.0, (-fwd_speed - rev_cap * 0.85) / maxf(0.5, rev_cap * 0.15)), 0.0, 1.0)
				engine_force = per_wheel_engine * throttle_in * 0.55 * rev_gov
			else:
				engine_force = 0.0
				if not _has_driver and not _programmatic_control_active and abs_speed < 0.8:
					brake = _clamp_brake_impulse_to_motion(per_wheel_brake_max * 0.45, abs_speed, delta)

			# Apply per-rear-wheel handbrake drag AFTER self.brake = 0.0 so Godot does not overwrite it
			if handbrake_drift_active:
				for rw: VehicleWheel3D in _rear_wheels:
					rw.brake = per_wheel_brake_max * 0.25

	_prev_handbrake = handbrake_in

	# Continuous cowcatcher sweep while advancing (catches targets already overlapping)
	if _cowcatcher_area != null and not _is_destroyed and fwd_speed >= 3.5:
		for body: Node3D in _cowcatcher_area.get_overlapping_bodies():
			_process_cowcatcher_hit(body)

	# Compute & publish telemetry
	_update_telemetry(delta, fwd_speed, throttle_in)

	# Keep sirens stepping cleanly in physics loop too for headless parity
	if _sirens_active and not _is_destroyed and _optic_blind_timer <= 0.0:
		_siren_phase += delta
	elif not _sirens_active:
		_siren_phase = 0.0

	_visual_feedback_accum += delta
	var cur_special_on: bool = _sirens_active or _horn_visual_timer > 0.0
	var visual_state_flipped: bool = (
		_is_braking != _last_visual_braking
		or _is_boosting != _last_visual_boosting
		or cur_special_on != _last_visual_special
	)
	if visual_state_flipped or _visual_feedback_accum >= TELEMETRY_INTERVAL_SEC - 1e-5:
		_refresh_visual_feedback()
	_prev_physics_pos = global_position
	_has_prev_physics_pos = true
	_host_publish_net_state()
	_host_move_occupants()
	_host_dormancy_eval(delta)


func _tick_timers(delta: float) -> void:
	if _emp_stun_timer > 0.0:
		_emp_stun_timer = maxf(0.0, _emp_stun_timer - delta)
	if _can_hijack_brake_timer > 0.0:
		_can_hijack_brake_timer = maxf(0.0, _can_hijack_brake_timer - delta)
	if _hijack_unlock_timer > 0.0:
		_hijack_unlock_timer = maxf(0.0, _hijack_unlock_timer - delta)
	if _optic_blind_timer > 0.0:
		_optic_blind_timer = maxf(0.0, _optic_blind_timer - delta)
	if _bunny_hop_cooldown > 0.0:
		_bunny_hop_cooldown = maxf(0.0, _bunny_hop_cooldown - delta)
	if _horn_stun_cooldown > 0.0:
		_horn_stun_cooldown = maxf(0.0, _horn_stun_cooldown - delta)
	if _horn_visual_timer > 0.0:
		_horn_visual_timer = maxf(0.0, _horn_visual_timer - delta)
	if _boost_regen_delay > 0.0:
		_boost_regen_delay = maxf(0.0, _boost_regen_delay - delta)
	if _shift_cut_timer > 0.0:
		_shift_cut_timer = maxf(0.0, _shift_cut_timer - delta)

	if _cryo_decay_timer > 0.0:
		_cryo_decay_timer = maxf(0.0, _cryo_decay_timer - delta)
	elif _cryo_stacks > 0.0:
		_cryo_stacks = maxf(0.0, _cryo_stacks - delta * 0.65)
		if _cryo_stacks < 1.0:
			_is_brittle_frozen = false

	if not _ram_cooldowns.is_empty():
		var expired: Array[int] = []
		for key_variant: Variant in _ram_cooldowns.keys():
			var tid: int = int(key_variant)
			var rem: float = float(_ram_cooldowns[tid]) - delta
			if rem <= 0.0:
				expired.append(tid)
			else:
				_ram_cooldowns[tid] = rem
		for tid: int in expired:
			_ram_cooldowns.erase(tid)


func _apply_gyro_anti_roll() -> void:
	var up_vec: Vector3 = global_basis.y
	if not up_vec.is_finite() or not angular_velocity.is_finite():
		return
	var tilt_axis: Vector3 = up_vec.cross(Vector3.UP)
	var right_ang: float = angular_velocity.dot(global_basis.x)
	var fwd_ang: float = angular_velocity.dot(global_basis.z)
	var damp_torque: Vector3 = -(global_basis.x * right_ang + global_basis.z * fwd_ang) * (mass * gyro_kd)
	var torque: Vector3 = tilt_axis * (mass * gyro_kp) + damp_torque
	if torque.is_finite():
		apply_torque(torque)


func _get_per_wheel_brake_impulse(dt: float = -1.0) -> float:
	var step_dt: float = dt
	if not is_finite(step_dt) or step_dt <= 0.0:
		step_dt = get_physics_process_delta_time()
	if not is_finite(step_dt) or step_dt <= 0.0:
		step_dt = 1.0 / 120.0
	return (brake_force_total / 4.0) * step_dt


func _clamp_brake_impulse_to_motion(desired_impulse: float, abs_speed: float, step_dt: float) -> float:
	if desired_impulse <= 0.0:
		return 0.0
	var ref_z: Vector3 = global_basis.z if is_inside_tree() else basis.z
	var slope_sin: float = absf(ref_z.y) if ref_z.is_finite() else 0.0
	var max_non_overshoot: float = (mass * (abs_speed + 9.81 * slope_sin * step_dt * 1.5)) / 4.0
	return minf(desired_impulse, maxf(0.0, max_non_overshoot))


func _clear_per_wheel_brakes() -> void:
	for w: VehicleWheel3D in _wheels:
		w.brake = 0.0


func _restore_wheel_slips() -> void:
	var cryo_mult: float = 0.75 if _is_brittle_frozen else 1.0
	for w: VehicleWheel3D in _wheels:
		var base_slip: float = float(_base_wheel_slips.get(w, 2.5))
		w.wheel_friction_slip = base_slip * cryo_mult


func _restore_wheel_slips_and_clear_wheel_brakes() -> void:
	_clear_per_wheel_brakes()
	_restore_wheel_slips()


func _is_grounded() -> bool:
	for w: VehicleWheel3D in _wheels:
		if w.is_in_contact():
			return true
	return false


func _get_min_wheel_bottom_local_y() -> float:
	if _wheels.is_empty():
		return 0.0
	var min_y: float = INF
	for w: VehicleWheel3D in _wheels:
		var base_y: float = float(_base_wheel_pos_y.get(w, w.position.y))
		var wy: float = base_y - w.wheel_radius - w.wheel_rest_length
		if wy < min_y:
			min_y = wy
	return min_y if is_finite(min_y) else 0.0


func _run_deferred_spawn_ground_snap() -> void:
	if not _pending_spawn_ground_snap:
		return
	_pending_spawn_ground_snap = false
	if not is_inside_tree():
		return
	if linear_velocity.is_finite() and linear_velocity.length_squared() < 0.0625 and not _is_grounded():
		if _snap_spawn_or_reset_to_ground():
			_spawn_snap_physics_retry = false
	_prev_physics_pos = global_position
	_has_prev_physics_pos = true


func _snap_spawn_or_reset_to_ground() -> bool:
	if not is_inside_tree() or not global_position.is_finite():
		return false
	if not global_basis.y.is_finite() or global_basis.y.y <= 0.90:
		return false
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return false
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var ray_from: Vector3 = global_position + Vector3.UP * 0.50
	var ray_to: Vector3 = ray_from - Vector3.UP * 3.0
	var exclude_rids: Array[RID] = [get_rid()]
	var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		ray_from,
		ray_to,
		PhysicsLayersScript.WORLD_STATIC,
		exclude_rids,
		false,
		true
	)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return false
	var hit_pos: Vector3 = hit.get("position", Vector3.ZERO)
	if not hit_pos.is_finite():
		return false
	var min_wheel_bottom_y: float = _get_min_wheel_bottom_local_y()
	var clearance: float = (global_position.y + min_wheel_bottom_y) - hit_pos.y
	if clearance <= 0.15 or clearance > 2.0:
		return false
	global_position.y = hit_pos.y - min_wheel_bottom_y - 0.02
	force_update_transform()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	var body_rid: RID = get_rid()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	reset_physics_interpolation()
	_prev_physics_pos = global_position
	_has_prev_physics_pos = true
	return true


func trigger_bunny_hop() -> bool:
	if vehicle_spec_id != SchemasScript.VEH_SPIN_SCOOTER or _is_destroyed or current_hp <= 0.0:
		return false
	if _bunny_hop_cooldown > 0.0 or not _is_grounded():
		return false
	apply_central_impulse(Vector3.UP * (mass * 4.5))
	_bunny_hop_cooldown = 0.55
	_play_world_sfx(&"sfx_scooter_hop", global_position)
	return true


func _update_telemetry(delta: float, fwd_speed: float, throttle_in: float) -> void:
	var eff_vel: Vector3 = _effective_lin_vel()
	var speed_mps: float = eff_vel.length()
	if not is_finite(speed_mps):
		speed_mps = 0.0
	_last_speed_mph = speed_mps * MPS_TO_MPH

	var top_speed: float = _spec.top_speed_mps if _spec != null else 28.0
	var norm_spd: float = clampf(speed_mps / maxf(1.0, top_speed), 0.0, 1.25)
	var safe_thr: float = throttle_in if is_finite(throttle_in) else 0.0
	var abs_thr: float = clampf(absf(safe_thr), 0.0, 1.0)
	var is_ev: bool = (
		vehicle_spec_id == SchemasScript.VEH_PUPD_INTERCEPTOR
		or vehicle_spec_id == SchemasScript.VEH_SPIN_SCOOTER
	)
	var audio_thr: float = abs_thr

	if is_ev:
		if fwd_speed < -0.5:
			_last_gear = -1
		elif speed_mps < 0.35 and abs_thr < 0.05:
			_last_gear = 0
		else:
			_last_gear = 1

		var ev_target_rpm: float = 0.12
		if not (speed_mps < 0.35 and abs_thr < 0.03):
			ev_target_rpm = clampf(
				0.12 + pow(clampf(norm_spd, 0.0, 1.2), 0.75) * 0.66 + abs_thr * 0.24,
				0.10,
				1.0
			)
		var ev_rate: float = 6.0 if ev_target_rpm >= _flywheel_rpm else 3.4
		var ev_alpha: float = clampf(1.0 - exp(-delta * ev_rate), 0.0, 1.0)
		_flywheel_rpm = lerpf(_flywheel_rpm, ev_target_rpm, ev_alpha)
		if not is_finite(_flywheel_rpm):
			_flywheel_rpm = 0.12
		_last_rpm_norm = clampf(_flywheel_rpm, 0.10, 1.0)
		audio_thr = abs_thr
	else:
		if fwd_speed < -0.5:
			_ice_gear = 1
			_last_gear = -1
		elif speed_mps < 0.35 and abs_thr < 0.05:
			_ice_gear = 1
			_last_gear = 0
		else:
			_ice_gear = clampi(_ice_gear, 1, 5)
			while _ice_gear < 5 and norm_spd >= ICE_UPSHIFT_THRESHOLDS[_ice_gear - 1]:
				_ice_gear += 1
				if safe_thr > 0.15:
					_shift_cut_timer = 0.16
			while _ice_gear > 1 and norm_spd <= ICE_DOWNSHIFT_THRESHOLDS[_ice_gear - 2]:
				_ice_gear -= 1
			_last_gear = _ice_gear

		audio_thr = 0.0 if _shift_cut_timer > 0.0 else abs_thr
		var ice_target_rpm: float = 0.15
		if _last_gear == 0 and abs_thr < 0.05:
			ice_target_rpm = 0.15
		elif _last_gear == -1:
			ice_target_rpm = clampf(
				0.16 + clampf(norm_spd / 0.38, 0.0, 1.0) * 0.62 + abs_thr * 0.14,
				0.12,
				0.90
			)
		else:
			var gear_idx: int = clampi(_ice_gear - 1, 0, 4)
			var g_lo: float = ICE_GEAR_LOWS[gear_idx]
			var g_hi: float = ICE_GEAR_HIGHS[gear_idx]
			var gear_u: float = clampf((norm_spd - g_lo) / maxf(0.08, g_hi - g_lo), 0.0, 1.12)
			ice_target_rpm = clampf(0.16 + gear_u * 0.68 + audio_thr * 0.16, 0.12, 1.0)

		var is_heavy_v8: bool = (vehicle_spec_id == SchemasScript.VEH_BOILERMAKER_SPECIAL)
		var spin_up_rate: float = 4.4 if is_heavy_v8 else 6.2
		var spin_down_rate: float = (
			(3.8 if _shift_cut_timer > 0.0 else 2.6)
			if is_heavy_v8
			else (5.2 if _shift_cut_timer > 0.0 else 3.8)
		)
		var ice_rate: float = spin_up_rate if ice_target_rpm >= _flywheel_rpm else spin_down_rate
		var ice_alpha: float = clampf(1.0 - exp(-delta * ice_rate), 0.0, 1.0)
		_flywheel_rpm = lerpf(_flywheel_rpm, ice_target_rpm, ice_alpha)
		if not is_finite(_flywheel_rpm):
			_flywheel_rpm = 0.15
		_last_rpm_norm = clampf(_flywheel_rpm, 0.10, 1.0)

	var avg_skid: float = 0.0
	var contact_count: int = 0
	for w: VehicleWheel3D in _wheels:
		if w.is_in_contact():
			avg_skid += clampf(1.0 - w.get_skidinfo(), 0.0, 1.0)
			contact_count += 1
	if contact_count > 0:
		avg_skid /= float(contact_count)

	var audio_spd: float = speed_mps
	if not _has_driver and not _programmatic_control_active:
		audio_spd = (
			Vector2(eff_vel.x, eff_vel.z).length()
			if ((contact_count > 0 or not _is_host_safe()) and eff_vel.is_finite())
			else 0.0
		)
		audio_thr = 0.0

	if is_instance_valid(_engine_audio) and _engine_audio.has_method(&"update_telemetry"):
		_engine_audio.call(&"update_telemetry", _last_rpm_norm, audio_thr, avg_skid, audio_spd)

	_telemetry_accum += delta
	if _telemetry_accum >= TELEMETRY_INTERVAL_SEC:
		_telemetry_accum = 0.0
		if _is_local_driver():
			var bus: Node = get_node_or_null("/root/EventBus")
			if bus != null:
				bus.emit_signal(&"vehicle_telemetry_updated", _last_speed_mph, _last_rpm_norm, _last_gear, get_hull_ratio())


# ==============================================================================
# 4. Visual & Camera Smoothing (_process)
# ==============================================================================

func _process(delta: float) -> void:
	if perf_debug:
		var t0: int = Time.get_ticks_usec()
		_process_lod(delta)
		var us: int = Time.get_ticks_usec() - t0
		perf_proc_usec += us
		_perf_note_call("proc", us)
		return
	_process_lod(delta)


## Distance LOD + idle sleep for the per-frame visuals in _process_body:
## full rate < 40 m from the active camera (or when the local player is aboard),
## every 4th frame < 150 m, every 30th beyond (staggered per vehicle, delta accumulated).
## Idle vehicles (dormant / stream-frozen / client at rest, no status, unoccupied) run one
## final pass and then stop processing until _wake_process().
func _process_lod(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_proc_lod_accum += delta
	_proc_lod_timer -= delta
	if _proc_lod_timer <= 0.0:
		_proc_lod_timer = PROC_LOD_REFRESH_SEC
		_update_process_lod()
		if _is_visually_idle():
			_proc_idle_checks += 1
		else:
			_proc_idle_checks = 0
		if _proc_idle_checks >= 2:
			_process_body(minf(_proc_lod_accum, 0.25))
			_proc_lod_accum = 0.0
			_sleep_process()
			return
	_proc_frame_i += 1
	if _proc_lod_stride > 1 and (_proc_frame_i % _proc_lod_stride) != 0:
		return
	var d: float = minf(_proc_lod_accum, 0.5)
	_proc_lod_accum = 0.0
	_process_body(d)


func _process_body(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_local_fallback_exit_poll()
	var want_cockpit_hygiene: bool = _is_fp_cockpit_active()
	if want_cockpit_hygiene != _cockpit_ssr_overrides_applied:
		_set_cockpit_interior_ssr_hygiene(want_cockpit_hygiene)
	var eff_vel: Vector3 = _effective_lin_vel()
	var speed_mps: float = eff_vel.length() if eff_vel.is_finite() else 0.0
	var top_speed: float = _spec.top_speed_mps if _spec != null else 28.0
	var speed_ratio: float = clampf(speed_mps / maxf(1.0, top_speed), 0.0, 1.0)
	var boost_fov: float = 5.0 if _is_boosting else 0.0

	# Cockpit FOV warp + subtle glance spring-back
	if _cockpit_cam != null:
		var target_cp_fov: float = lerpf(75.0, 84.0, speed_ratio) + boost_fov
		_cockpit_cam.fov = lerpf(_cockpit_cam.fov, target_cp_fov, clampf(delta * 6.0, 0.0, 1.0))
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_cockpit_look_yaw = move_toward(_cockpit_look_yaw, 0.0, delta * 2.2)
			_cockpit_look_pitch = move_toward(_cockpit_look_pitch, 0.0, delta * 2.2)
		_cockpit_cam.rotation = Vector3(
			_cockpit_base_rotation.x + _cockpit_look_pitch,
			_cockpit_base_rotation.y + _cockpit_look_yaw,
			_cockpit_base_rotation.z
		)

	# Chase camera FOV warp + automatic behind-vehicle recentering
	if _chase_cam != null:
		var target_ch_fov: float = lerpf(74.0, 82.0, speed_ratio) + boost_fov
		_chase_cam.fov = lerpf(_chase_cam.fov, target_ch_fov, clampf(delta * 6.0, 0.0, 1.0))

	if _chase_pivot != null:
		_chase_idle_timer += delta
		if _chase_idle_timer > 1.6 and speed_mps > 1.5:
			_chase_orbit_yaw = lerpf(_chase_orbit_yaw, 0.0, clampf(delta * 3.0, 0.0, 1.0))
			_chase_orbit_pitch = lerpf(_chase_orbit_pitch, 0.0, clampf(delta * 3.0, 0.0, 1.0))
		_chase_pivot.rotation = Vector3(
			_chase_base_pitch + _chase_orbit_pitch,
			PI + _chase_orbit_yaw,
			0.0
		)

	# Headlight energy state (dimmed when optic-blinded or destroyed)
	var light_scale: float = 0.0 if _is_destroyed else (0.12 if _optic_blind_timer > 0.0 else 1.0)
	if _headlight_l != null:
		_headlight_l.light_energy = _base_headlight_energy_l * light_scale
	if _headlight_r != null:
		_headlight_r.light_energy = _base_headlight_energy_r * light_scale
	if _headlight_cones_mmi != null and is_instance_valid(_headlight_cones_mmi):
		_headlight_cones_mmi.visible = (not _is_destroyed) and (_optic_blind_timer <= 0.0)
	if _cabin_fill_light != null:
		_cabin_fill_light.light_energy = 0.0 if _is_destroyed else _base_cabin_fill_energy

	_update_status_fx(delta)

	# Speed-responsive windshield raindrop aerodynamic shear
	for wmat: ShaderMaterial in _windshield_rain_mats:
		if is_instance_valid(wmat):
			wmat.set_shader_parameter(&"vehicle_speed_mps", speed_mps)

	# Keep underbody contact shadow snapped 1.2 cm above live wheel contact plane
	if _underbody_shadow_mmi != null and is_instance_valid(_underbody_shadow_mmi) and _underbody_shadow_mmi.multimesh != null:
		var contact_y_sum: float = 0.0
		var contact_n: int = 0
		for w: VehicleWheel3D in _wheels:
			if w.is_in_contact():
				var cp: Vector3 = w.get_contact_point()
				if cp.is_finite():
					contact_y_sum += to_local(cp).y
					contact_n += 1
		if contact_n > 0:
			var local_ground_y: float = clampf((contact_y_sum / float(contact_n)) + 0.012, -0.20, 0.28)
			_underbody_shadow_mmi.multimesh.set_instance_transform(
				0,
				Transform3D(Basis.IDENTITY, Vector3(0.0, local_ground_y, _underbody_shadow_z_offset))
			)


func _refresh_visual_feedback() -> void:
	_visual_feedback_accum = 0.0
	_last_visual_braking = _is_braking
	_last_visual_boosting = _is_boosting
	var special_on: bool = _sirens_active or _horn_visual_timer > 0.0
	_last_visual_special = special_on
	if _visual_root == null:
		return
	var steer_norm: float = clampf(_current_steer_rad / maxf(0.05, steer_angle_low_rad), -1.0, 1.0)
	VehicleMeshBuilderScript.update_steering_visual(_visual_root, steer_norm)

	VehicleMeshBuilderScript.update_dashboard_oled(
		_visual_root,
		_last_speed_mph,
		_last_rpm_norm,
		_last_gear,
		get_hull_ratio(),
		_is_boosting,
		special_on
	)
	VehicleMeshBuilderScript.update_brake_and_boost_visuals(_visual_root, _is_braking, _is_boosting)
	VehicleMeshBuilderScript.update_damage_visuals(_visual_root, get_hull_ratio(), _is_destroyed)

	if _spec != null and _spec.has_siren:
		var siren_visible: bool = _sirens_active and not _is_destroyed and _optic_blind_timer <= 0.0
		VehicleMeshBuilderScript.update_siren_visual(_visual_root, siren_visible, _siren_phase)


# ==============================================================================
# 5. Frozen Public Entry / Exit, Camera & Programmatic Control Contract
# ==============================================================================

func can_enter(actor: Node = null) -> bool:
	if not is_inside_tree() or is_queued_for_deletion():
		return false
	if actor != null and (not is_instance_valid(actor) or not actor.is_inside_tree() or actor.is_queued_for_deletion()):
		return false
	if _is_destroyed or current_hp <= 0.0:
		return false
	if is_locked and _hijack_unlock_timer <= 0.0:
		return false
	_ensure_seat_arrays()
	if actor != null:
		var actor_peer: int = _legacy_peer_of(actor)
		if actor_peer > 0 and get_seat_of_peer(actor_peer) >= 0:
			return false
	return _first_free_seat(-1) >= 0


## Legacy entry used by the current PlayerController ([F]).
## Host: seats `player` immediately (driver seat if free, else first free passenger
## seat) and returns true; the PlayerController then manages its own seated state.
## Non-server peer: forwards to request_enter() and returns false (the grant arrives
## through the replicated `seat_peers`; see on_vehicle_seat_changed / fallback).
func enter_driver(player: Node3D) -> bool:
	if player == null or not can_enter(player):
		return false
	if not _is_host_safe():
		request_enter(0)
		return false
	var peer: int = _legacy_peer_of(player)
	if peer <= 0:
		return false
	var seat: int = 0 if _seat_free(0) else _first_free_seat(-1)
	if seat < 0:
		return false
	if not _player_hook_available(player):
		_legacy_managed_peers[peer] = true
	return _host_assign_seat(peer, seat, player)


## Legacy exit used by the current PlayerController. Returns the safe exit position.
## Host: frees the seat of the local peer (or the driver seat) without teleporting
## legacy-managed players (they teleport themselves to the returned position).
## Non-server peer: forwards to request_exit().
func exit_driver(_force_eject: bool = false) -> Vector3:
	var local_id: int = _local_peer_id()
	var seat: int = seat_peers.find(local_id) if local_id > 0 else -1
	var exit_pos: Vector3 = compute_safe_exit_position([], seat)
	if not _is_host_safe():
		request_exit()
		return exit_pos
	# Only ever vacate the seat the local peer holds (PlayerController._exit_tree calls this).
	if seat < 0:
		return exit_pos
	return _host_vacate_seat(seat, exit_pos, false)


## Ask the host for a seat (-1 = driver if free, else first free seat).
## Call on the peer that owns the local player. Safe on host/offline too.
func request_enter(seat: int = -1) -> void:
	if not is_inside_tree():
		return
	if _is_host_safe():
		_host_handle_enter_request(_local_peer_id(), seat)
	else:
		rpc_id(1, &"_rpc_request_enter", seat)


## Ask the host to leave whatever seat the local peer occupies.
func request_exit() -> void:
	if not is_inside_tree():
		return
	if _is_host_safe():
		_host_handle_exit_request(_local_peer_id())
	else:
		rpc_id(1, &"_rpc_request_exit")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_enter(seat: int) -> void:
	if not _is_host_safe():
		return
	_host_handle_enter_request(multiplayer.get_remote_sender_id(), seat)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_exit() -> void:
	if not _is_host_safe():
		return
	_host_handle_exit_request(multiplayer.get_remote_sender_id())


## Driver input from the owning client (30 Hz). flags: 1 = handbrake, 2 = boost.
## horn_seq increments on every horn press (survives dropped unreliable packets).
@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _rpc_driver_input(throttle: float, steer: float, brake_val: float, flags: int, horn_seq: int) -> void:
	if not _is_host_safe():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_ensure_seat_arrays()
	if seat_peers.is_empty() or sender <= 0 or seat_peers[0] != sender:
		return
	_remote_input = {
		"throttle": clampf(throttle if is_finite(throttle) else 0.0, -1.0, 1.0),
		"steer": clampf(steer if is_finite(steer) else 0.0, -1.0, 1.0),
		"brake": clampf(brake_val if is_finite(brake_val) else 0.0, 0.0, 1.0),
		"handbrake": (flags & INPUT_FLAG_HANDBRAKE) != 0,
		"boost": (flags & INPUT_FLAG_BOOST) != 0,
		"horn": horn_seq != _remote_horn_seq,
	}
	_remote_input_age = 0.0
	if _remote_horn_seq < 0:
		_remote_horn_seq = horn_seq
	elif horn_seq != _remote_horn_seq:
		_remote_horn_seq = horn_seq
		trigger_horn_action()


## Host -> every peer: one-shot world sfx (horn, siren, ram, explosion...).
@rpc("authority", "call_local", "unreliable")
func _rpc_play_fx(fx_id: StringName, pos: Vector3) -> void:
	_play_sfx_local(fx_id, pos)


func _host_handle_enter_request(peer: int, seat: int) -> bool:
	if peer <= 0 or not can_enter(null):
		return false
	_ensure_seat_arrays()
	if get_seat_of_peer(peer) >= 0:
		return false
	for v: Node in get_tree().get_nodes_in_group(&"vehicles"):
		if v != self and is_instance_valid(v) and v.has_method(&"get_seat_of_peer"):
			if int(v.call(&"get_seat_of_peer", peer)) >= 0:
				return false
	var player: Node3D = _find_player_node(peer)
	if player == null:
		return false
	if not _is_player_alive(player):
		return false
	if _distance_to_hull(player.global_position) > ENTER_MAX_DIST_M:
		return false
	var target_seat: int = seat
	if target_seat < 0 or target_seat >= seat_peers.size() or not _seat_free(target_seat):
		target_seat = _first_free_seat(-1)
	if target_seat < 0:
		return false
	_legacy_managed_peers.erase(peer)
	return _host_assign_seat(peer, target_seat, player)


## PUBLIC host API: eject `peer` from whatever seat it holds (safe exit position, RPC'd to the owner).
## No-op on clients / unknown peers. Used by Combat (downed / death / respawn) and Rest Stops.
func host_eject_peer(peer: int) -> bool:
	if not (multiplayer == null or multiplayer.is_server()):
		return false
	if get_seat_of_peer(peer) < 0:
		return false
	_host_handle_exit_request(peer)
	return true


## PUBLIC host API: eject a player node (peer = node name / peer_id).
func force_eject(player: Node) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var peer: int = 0
	var pv: Variant = player.get(&"peer_id")
	if pv != null:
		peer = int(pv)
	elif String(player.name).is_valid_int():
		peer = int(String(player.name))
	return peer != 0 and host_eject_peer(peer)


func _host_handle_exit_request(peer: int) -> void:
	var seat: int = get_seat_of_peer(peer)
	if seat < 0:
		return
	_host_vacate_seat(seat, compute_safe_exit_position([], seat), true)


func _host_assign_seat(peer: int, seat: int, player: Node3D) -> bool:
	_ensure_seat_arrays()
	if seat < 0 or seat >= seat_peers.size() or not _seat_free(seat):
		return false
	var old: PackedInt32Array = seat_peers.duplicate()
	var nxt: PackedInt32Array = seat_peers.duplicate()
	nxt[seat] = peer
	_seat_nodes[seat] = player
	if seat == 0:
		_on_driver_assigned_host()
	_set_seats_and_apply(old, nxt)
	return true


func _host_vacate_seat(seat: int, exit_pos: Vector3, teleport_legacy: bool) -> Vector3:
	_ensure_seat_arrays()
	if seat < 0 or seat >= seat_peers.size() or seat_peers[seat] == 0:
		return exit_pos
	var peer: int = seat_peers[seat]
	var node: Node3D = _seat_nodes[seat] as Node3D if is_instance_valid(_seat_nodes[seat]) else null
	var old: PackedInt32Array = seat_peers.duplicate()
	var nxt: PackedInt32Array = seat_peers.duplicate()
	nxt[seat] = 0
	var legacy: bool = _legacy_managed_peers.has(peer)
	_legacy_managed_peers.erase(peer)
	if seat == 0:
		_on_driver_cleared_host()
	_pending_exit_positions[peer] = exit_pos
	if is_inside_tree() and _is_networked() and peer != _local_peer_id() and multiplayer.get_peers().has(peer):
		rpc_id(peer, &"_rpc_exit_position", exit_pos)
	# Teleport non-legacy occupants (hook players and fallback players) to the exit.
	if node != null and node.is_inside_tree() and (not legacy or teleport_legacy):
		_teleport_occupant(node, exit_pos)
	_set_seats_and_apply(old, nxt)
	_seat_nodes[seat] = null
	_pending_exit_positions.erase(peer)
	if legacy and teleport_legacy and node != null and node.has_method(&"on_vehicle_force_ejected"):
		node.call(&"on_vehicle_force_ejected", self, exit_pos)
	return exit_pos


func _on_driver_assigned_host() -> void:
	_pending_spawn_ground_snap = false
	_spawn_snap_physics_retry = false
	_prev_horn_pressed = Input.is_action_pressed(&"vehicle_horn")
	var horiz_spd: float = (
		Vector2(linear_velocity.x, linear_velocity.z).length()
		if linear_velocity.is_finite()
		else 0.0
	)
	if horiz_spd < 0.5 and not _is_grounded() and global_basis.y.is_finite() and global_basis.y.y > 0.90:
		_snap_spawn_or_reset_to_ground()
	_can_hijack_brake_timer = 0.0
	if _emp_stun_timer <= 0.0 and not _is_destroyed:
		brake = 0.0
		_clear_per_wheel_brakes()
	_programmatic_control_active = false
	_cmd_throttle = 0.0
	_cmd_steer = 0.0
	_cmd_brake = 0.0
	_cmd_handbrake = false
	_cmd_boost = false
	_remote_input = {}
	_remote_input_age = 999.0
	_remote_horn_seq = -1


func _on_driver_cleared_host() -> void:
	_programmatic_control_active = false
	_cmd_throttle = 0.0
	_cmd_steer = 0.0
	_cmd_brake = 0.0
	_cmd_handbrake = false
	_cmd_boost = false
	_is_boosting = false
	_remote_input = {}
	_remote_input_age = 999.0
	engine_force = 0.0
	steering = 0.0
	brake = _get_per_wheel_brake_impulse() * (2.5 if _is_destroyed else 1.0)


const EXIT_AVOID_RADIUS: float = 1.0

## avoid: world positions already handed to other occupants (kept >= EXIT_AVOID_RADIUS
## apart horizontally). prefer_seat: try that seat's side of the hull first.
func compute_safe_exit_position(avoid: Array = [], prefer_seat: int = -1) -> Vector3:
	var bounds: Dictionary = VehicleMeshBuilderScript.get_vehicle_bounds_spec(vehicle_spec_id)
	var hw: float = float(bounds.get("half_width", 0.90))
	var hl: float = float(bounds.get("half_length", 1.80))
	var roof_y: float = float(bounds.get("roof_y", 1.60))

	var in_tree: bool = is_inside_tree()
	var ref_basis: Basis = global_basis if in_tree else basis
	# Level horizontal forward (+Z) and left (+X) vectors so exit never pitches into floor
	var fwd := Vector3(ref_basis.z.x, 0.0, ref_basis.z.z)
	if fwd.length_squared() < 1e-4:
		fwd = Vector3.BACK
	else:
		fwd = fwd.normalized()
	var left: Vector3 = Vector3.UP.cross(fwd).normalized()

	var origin_pos: Vector3 = global_position if in_tree else position
	var ray_start: Vector3 = origin_pos + Vector3.UP * 1.02
	var grounded: bool = _is_grounded() if in_tree else false

	var ray_exclude: Array[RID] = [get_rid()]
	var capsule_exclude: Array[RID] = []
	var occupant_nodes: Array = _seat_nodes.duplicate()
	occupant_nodes.append(_current_driver)
	for occ: Variant in occupant_nodes:
		if is_instance_valid(occ) and occ is CollisionObject3D:
			var occ_rid: RID = (occ as CollisionObject3D).get_rid()
			if not ray_exclude.has(occ_rid):
				ray_exclude.append(occ_rid)
				capsule_exclude.append(occ_rid)

	var space: PhysicsDirectSpaceState3D = null
	if in_tree:
		var world: World3D = get_world_3d()
		if world != null:
			space = world.direct_space_state

	# Ordered standing candidates: seat side first (even seat = +X/left, odd = -X),
	# then the other side, rear (-Z), front (+Z), then a fan of shifted variants so
	# several ejected occupants (see `avoid`) each get a distinct spot around the hull.
	var side_a: Vector3 = left * (hw + 0.95)
	var side_b: Vector3 = -left * (hw + 0.95)
	if prefer_seat >= 0 and prefer_seat % 2 == 1:
		var tmp: Vector3 = side_a
		side_a = side_b
		side_b = tmp
	var all_offsets: Array[Vector3] = [
		side_a,
		side_b,
		-fwd * (hl + 1.15),
		fwd * (hl + 1.15),
		side_a - fwd * 0.9, side_b - fwd * 0.9,
		side_a + fwd * 0.9, side_b + fwd * 0.9,
		-fwd * (hl + 1.15) + left * 0.9, -fwd * (hl + 1.15) - left * 0.9,
		fwd * (hl + 1.15) + left * 0.9, fwd * (hl + 1.15) - left * 0.9,
		side_a - fwd * 1.8, side_b - fwd * 1.8,
		side_a + fwd * 1.8, side_b + fwd * 1.8,
	]
	var lateral_offsets: Array[Vector3] = []
	for off: Vector3 in all_offsets:
		var cand: Vector3 = origin_pos + off
		var taken: bool = false
		for a: Variant in avoid:
			if a is Vector3:
				var av: Vector3 = a
				if Vector2(cand.x - av.x, cand.z - av.z).length() < EXIT_AVOID_RADIUS:
					taken = true
					break
		if not taken:
			lateral_offsets.append(off)

	# Exact Player.tscn standing capsule parity (r=0.38, h=1.80)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.80

	var roof_cand: Vector3 = origin_pos + Vector3.UP * maxf(roof_y + 0.25, 1.35)

	if space != null:
		for offset: Vector3 in lateral_offsets:
			# Second height covers a chassis that sank (wreck, soft suspension), where the
			# 1.02 m capsule would clip the floor. The floor snap below sets the final height.
			var cleared: bool = false
			var cand_center: Vector3 = origin_pos + offset + Vector3.UP * 1.02
			for lift: float in [1.02, 1.35]:
				cand_center = origin_pos + offset + Vector3.UP * lift
				if _is_exit_path_and_capsule_clear(space, ray_start, cand_center, capsule, ray_exclude, capsule_exclude):
					cleared = true
					break
			if cleared:
				return _snap_exit_to_floor(space, cand_center, origin_pos.y + 0.05, ray_exclude, grounded)
			if _veh_trace_on():
				var dbg_ray: Dictionary = space.intersect_ray(PhysicsLayersScript.make_ray_query(ray_start, cand_center, EXIT_CHECK_MASK, ray_exclude, false, true))
				var dbg_q := PhysicsShapeQueryParameters3D.new()
				dbg_q.shape = capsule
				dbg_q.transform = Transform3D(Basis.IDENTITY, cand_center)
				dbg_q.collision_mask = EXIT_CHECK_MASK
				dbg_q.exclude = capsule_exclude
				var dbg_hits: Array = space.intersect_shape(dbg_q, 4)
				var names: Array = []
				for h: Dictionary in dbg_hits:
					names.append(str(h.get("collider")))
				print("VEH_TRACE exit_blocked %s origin_y=%.3f off=%s ray=%s capsule=%s" % [str(name), origin_pos.y, str(offset), str(dbg_ray.get("collider", "-")), str(names)])

		# Stage 5: Validated Roof (+Y) — upward ceiling raycast + standing capsule clearance
		var roof_ray_start: Vector3 = origin_pos + Vector3.UP * 0.8
		var roof_ray_end: Vector3 = roof_cand + Vector3.UP * 0.95
		var roof_ray_q := PhysicsLayersScript.make_ray_query(roof_ray_start, roof_ray_end, EXIT_CHECK_MASK, ray_exclude, false, true)
		if space.intersect_ray(roof_ray_q).is_empty():
			var roof_capsule_center: Vector3 = roof_cand + Vector3.UP * 0.95
			if _is_exit_capsule_clear(space, roof_capsule_center, capsule, capsule_exclude):
				return roof_cand

		# Stage 6: Low-ceiling / narrow-tunnel crouch exit (exact PlayerController crouch capsule r=0.38, h=1.08)
		var crouch_capsule := CapsuleShape3D.new()
		crouch_capsule.radius = 0.38
		crouch_capsule.height = 1.08
		var low_ray_start: Vector3 = origin_pos + Vector3.UP * 0.66

		var low_offsets: Array[Vector3] = [
			left * (hw + 0.95),
			-left * (hw + 0.95),
		]
		var lateral_shifts: Array[float] = [0.0, 0.10, -0.10, 0.18, -0.18, 0.28, -0.28, 0.36, -0.36]
		for long_dist: float in [hl + 0.85, hl + 1.08, hl + 0.55]:
			for dx: float in lateral_shifts:
				low_offsets.append(-fwd * long_dist + left * dx)
				low_offsets.append(fwd * long_dist + left * dx)

		for low_off: Vector3 in low_offsets:
			var low_center: Vector3 = origin_pos + low_off + Vector3.UP * 0.66
			var low_ray_q := PhysicsLayersScript.make_ray_query(low_ray_start, low_center, EXIT_CHECK_MASK, ray_exclude, false, true)
			if not space.intersect_ray(low_ray_q).is_empty():
				continue
			if _is_exit_capsule_clear(space, low_center, crouch_capsule, capsule_exclude):
				return _snap_exit_to_floor(space, low_center, origin_pos.y + 0.05, ray_exclude, grounded)

		# Last-resort in-place crouch clearance check before unconditional finite fallback
		var center_low: Vector3 = origin_pos + Vector3.UP * 0.66
		if _is_exit_capsule_clear(space, center_low, crouch_capsule, ray_exclude):
			return _snap_exit_to_floor(space, center_low, origin_pos.y + 0.05, ray_exclude, grounded)

		# Final safe finite corridor fallback (stays inside corridor instead of clipping into ceiling)
		return origin_pos + Vector3.UP * 0.05

	return roof_cand


func _is_exit_capsule_clear(
	space: PhysicsDirectSpaceState3D,
	center: Vector3,
	shape: Shape3D,
	exclude: Array[RID]
) -> bool:
	var shape_q := PhysicsShapeQueryParameters3D.new()
	shape_q.shape = shape
	shape_q.transform = Transform3D(Basis.IDENTITY, center)
	shape_q.collision_mask = EXIT_CHECK_MASK
	shape_q.exclude = exclude
	shape_q.collide_with_areas = false
	shape_q.collide_with_bodies = true
	return space.intersect_shape(shape_q, 1).is_empty()


func _is_exit_path_and_capsule_clear(
	space: PhysicsDirectSpaceState3D,
	ray_start: Vector3,
	cand_center: Vector3,
	shape: Shape3D,
	ray_exclude: Array[RID],
	capsule_exclude: Array[RID]
) -> bool:
	var ray_q := PhysicsLayersScript.make_ray_query(ray_start, cand_center, EXIT_CHECK_MASK, ray_exclude, false, true)
	if not space.intersect_ray(ray_q).is_empty():
		return false
	return _is_exit_capsule_clear(space, cand_center, shape, capsule_exclude)


func _snap_exit_to_floor(
	space: PhysicsDirectSpaceState3D,
	cand_center: Vector3,
	fallback_y: float,
	exclude: Array[RID],
	grounded: bool = true
) -> Vector3:
	var floor_q := PhysicsLayersScript.make_ray_query(
		cand_center,
		cand_center - Vector3.UP * 3.5,
		EXIT_CHECK_MASK,
		exclude,
		false,
		true
	)
	var floor_hit: Dictionary = space.intersect_ray(floor_q)
	if not floor_hit.is_empty():
		var snapped_y: float = (floor_hit["position"] as Vector3).y + 0.05
		if grounded or (fallback_y - snapped_y) <= 0.45:
			return Vector3(cand_center.x, snapped_y, cand_center.z)
	return Vector3(cand_center.x, fallback_y, cand_center.z)


func get_driver() -> Node3D:
	return _current_driver if is_instance_valid(_current_driver) else null


func get_cockpit_camera() -> Camera3D:
	return _cockpit_cam


func get_chase_camera() -> Camera3D:
	return _chase_cam


func get_active_camera() -> Camera3D:
	return _chase_cam if _is_third_person else _cockpit_cam


func is_third_person_camera() -> bool:
	return _is_third_person


func _is_fp_cockpit_active() -> bool:
	if _is_third_person:
		return false
	if _is_local_driver():
		return true
	if _cockpit_cam != null and is_instance_valid(_cockpit_cam):
		if _cockpit_cam.current:
			return true
		if is_inside_tree() and _cockpit_cam.is_inside_tree():
			var vp: Viewport = get_viewport()
			if vp != null:
				var active_cam: Camera3D = vp.get_camera_3d()
				if active_cam != null and is_instance_valid(active_cam):
					if active_cam == _cockpit_cam:
						return true
					if (
						active_cam.global_position.is_finite()
						and _cockpit_cam.global_position.is_finite()
						and active_cam.global_position.distance_squared_to(_cockpit_cam.global_position) <= 0.16
					):
						return true
	return false


## Per-vehicle, LOCAL camera mode (no GameState). Only the local driver's view changes.
func set_camera_mode(third_person: bool) -> void:
	_is_third_person = third_person
	var local_driver: bool = _is_local_driver()
	if local_driver:
		_apply_camera_current(_is_third_person)
	else:
		_set_cockpit_interior_ssr_hygiene(_is_fp_cockpit_active())

	if not is_inside_tree() or not local_driver:
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(&"vehicle_camera_mode_changed"):
		bus.emit_signal(&"vehicle_camera_mode_changed", _is_third_person)


func toggle_camera_mode() -> bool:
	set_camera_mode(not _is_third_person)
	return _is_third_person


func _apply_camera_current(third_person: bool) -> void:
	if third_person:
		if _cockpit_cam != null:
			_cockpit_cam.clear_current(false)
		if _chase_cam != null:
			_chase_cam.make_current()
	else:
		if _chase_cam != null:
			_chase_cam.clear_current(false)
		if _cockpit_cam != null:
			_cockpit_cam.make_current()
	_set_cockpit_interior_ssr_hygiene(not third_person)


func _set_cockpit_interior_ssr_hygiene(enable: bool) -> void:
	if enable == _cockpit_ssr_overrides_applied:
		return
	if not enable:
		for rec: Dictionary in _cockpit_ssr_applied_targets:
			var mi_var: Variant = rec.get("mi", null)
			var surf: int = int(rec.get("surface", -1))
			var expected_mat: Variant = rec.get("mat", null)
			if is_instance_valid(mi_var) and mi_var is MeshInstance3D:
				var mi: MeshInstance3D = mi_var as MeshInstance3D
				if mi.mesh != null and surf >= 0 and surf < mi.mesh.get_surface_count():
					if mi.get_surface_override_material(surf) == expected_mat:
						mi.set_surface_override_material(surf, null)
		_cockpit_ssr_applied_targets.clear()
		for srec: Dictionary in _cockpit_shadow_saved:
			var smi_var: Variant = srec.get("mi", null)
			if is_instance_valid(smi_var) and smi_var is MeshInstance3D:
				(smi_var as MeshInstance3D).cast_shadow = int(srec.get("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON)) as GeometryInstance3D.ShadowCastingSetting
		_cockpit_shadow_saved.clear()
		for hrec: Dictionary in _cockpit_hidden_saved:
			var hn_var: Variant = hrec.get("node", null)
			if is_instance_valid(hn_var) and hn_var is Node3D:
				(hn_var as Node3D).visible = bool(hrec.get("visible", true))
		_cockpit_hidden_saved.clear()
		for cmat: ShaderMaterial in _cab_clearcoat_mats:
			if is_instance_valid(cmat):
				cmat.set_shader_parameter(&"cockpit_ssr_damp", 0.0)
		_cockpit_ssr_overrides_applied = false
		return

	for cmat: ShaderMaterial in _cab_clearcoat_mats:
		if is_instance_valid(cmat):
			cmat.set_shader_parameter(&"cockpit_ssr_damp", 1.0)

	# Hide strictly exterior/underbody wheel visual meshes invisible from inside the FP cockpit
	for w: VehicleWheel3D in _wheels:
		if not is_instance_valid(w):
			continue
		for wch: Node in w.get_children():
			if wch is Node3D and (wch as Node3D).visible:
				_cockpit_hidden_saved.append({"node": wch, "visible": true})
				(wch as Node3D).visible = false

	if _visual_root == null or not is_instance_valid(_visual_root):
		_cockpit_ssr_overrides_applied = true
		return

	var is_headless: bool = DisplayServer.get_name() == "headless"
	var stack: Array[Node] = [_visual_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var mname: String = String(mi.name)
			if (
				mname == "TaillightBars"
				or mname == "HeadlightLenses"
				or mname == "HeadlightBezels"
				or mname == "CowcatcherVisual"
				or mname == "BoostGlow"
				or mname == "LocomotiveFrame"
				or mname == "FlairDecalPanels"
			):
				if mi.visible:
					_cockpit_hidden_saved.append({"node": mi, "visible": true})
					mi.visible = false
				continue
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				_cockpit_shadow_saved.append({"mi": mi, "cast_shadow": int(mi.cast_shadow)})
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if not is_headless and mi.mesh != null and mi.material_override == null:
				var surf_count: int = mi.mesh.get_surface_count()
				for s: int in range(surf_count):
					# Preserve existing surface overrides (e.g. windshield rain / clearcoat shaders).
					if mi.get_surface_override_material(s) != null:
						continue
					var base_mat: Material = mi.mesh.surface_get_material(s)
					if base_mat is StandardMaterial3D:
						var sm: StandardMaterial3D = base_mat as StandardMaterial3D
						var needs_matte: bool = (
							sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
							and not sm.emission_enabled
							and (sm.roughness < 0.72 or (sm.roughness_texture != null and sm.roughness < 0.90))
						)
						if needs_matte:
							var matte: StandardMaterial3D = _cockpit_ssr_mat_cache.get(sm, null) as StandardMaterial3D
							if matte == null:
								matte = sm.duplicate(false) as StandardMaterial3D
								matte.roughness = 0.90 if matte.roughness_texture != null else 0.72
								matte.metallic = minf(matte.metallic, 0.35)
								if matte.clearcoat_enabled:
									matte.clearcoat = minf(matte.clearcoat, 0.16)
									matte.clearcoat_roughness = maxf(matte.clearcoat_roughness, 0.38)
								_cockpit_ssr_mat_cache[sm] = matte
							mi.set_surface_override_material(s, matte)
							_cockpit_ssr_applied_targets.append({
								"mi": mi,
								"surface": s,
								"mat": matte,
							})
		for child: Node in cur.get_children():
			stack.append(child)
	_cockpit_ssr_overrides_applied = true


func set_control_inputs(
	throttle: float,
	steer: float,
	brake_val: float = 0.0,
	handbrake: bool = false,
	boost: bool = false
) -> void:
	if not _is_host_safe():
		# Client: store the command only. While this peer drives (seat 0) the command is
		# forwarded to the host through _rpc_driver_input; physics never runs here.
		_programmatic_control_active = true
		_cmd_throttle = clampf(throttle if is_finite(throttle) else 0.0, -1.0, 1.0)
		_cmd_steer = clampf(steer if is_finite(steer) else 0.0, -1.0, 1.0)
		_cmd_brake = clampf(brake_val if is_finite(brake_val) else 0.0, 0.0, 1.0)
		_cmd_handbrake = handbrake
		_cmd_boost = boost
		return
	if _is_destroyed or current_hp <= 0.0:
		if not _is_destroyed and current_hp <= 0.0:
			_handle_vehicle_destroyed()
		_programmatic_control_active = false
		_cmd_throttle = 0.0
		_cmd_steer = 0.0
		_cmd_brake = 1.0
		_cmd_handbrake = false
		_cmd_boost = false
		_is_boosting = false
		engine_force = 0.0
		steering = 0.0
		for w: VehicleWheel3D in _wheels:
			w.engine_force = 0.0
		var ref_basis_z: Vector3 = global_basis.z if is_inside_tree() else basis.z
		var wreck_spd: float = absf(linear_velocity.dot(ref_basis_z)) if (linear_velocity.is_finite() and ref_basis_z.is_finite()) else 0.0
		var step_dt: float = get_physics_process_delta_time()
		if not is_finite(step_dt) or step_dt <= 0.0:
			step_dt = 1.0 / 120.0
		brake = _clamp_brake_impulse_to_motion(_get_per_wheel_brake_impulse(step_dt) * 2.5, wreck_spd, step_dt)
		return
	if not _programmatic_control_active:
		_wake_dormant(&"control")
	_programmatic_control_active = true
	_cmd_throttle = clampf(throttle if is_finite(throttle) else 0.0, -1.0, 1.0)
	_cmd_steer = clampf(steer if is_finite(steer) else 0.0, -1.0, 1.0)
	_cmd_brake = clampf(brake_val if is_finite(brake_val) else 0.0, 0.0, 1.0)
	_cmd_handbrake = handbrake
	_cmd_boost = boost


func set_drive_input(
	throttle: float,
	steer: float = 0.0,
	brake_val: float = 0.0,
	handbrake: bool = false,
	boost: bool = false
) -> void:
	set_control_inputs(throttle, steer, brake_val, handbrake, boost)


## Release programmatic control (AI / tests). Safe on every peer.
func clear_drive_input() -> void:
	_programmatic_control_active = false
	_cmd_throttle = 0.0
	_cmd_steer = 0.0
	_cmd_brake = 0.0
	_cmd_handbrake = false
	_cmd_boost = false


func trigger_horn() -> void:
	trigger_horn_action()


## Horn / siren / train horn. Host-authoritative; on a client this just bumps the
## horn sequence that rides along with the driver input RPC.
func trigger_horn_action() -> void:
	if _is_destroyed or current_hp <= 0.0:
		return
	if not _is_host_safe():
		_local_horn_seq += 1
		return
	_wake_dormant(&"horn")

	var sfx_pos: Vector3 = global_position if is_inside_tree() else position

	if _spec != null and _spec.has_siren:
		_sirens_active = not _sirens_active
		_refresh_visual_feedback()
		_play_world_sfx(&"sfx_siren_toggle", sfx_pos)
		return

	if _spec != null and _spec.has_train_horn:
		_broadcast_horn(true)
		_horn_visual_timer = 1.2
		_refresh_visual_feedback()
		if _horn_stun_cooldown <= 0.0:
			_horn_stun_cooldown = 3.5
			_apply_train_horn_stun_wave()
		return

	_broadcast_horn(false)


func _local_horn_press() -> void:
	trigger_horn_action()


func _broadcast_horn(train: bool) -> void:
	if _is_networked() and _is_host_safe():
		rpc(&"_rpc_horn_fx", train)
	else:
		_horn_fx_local(train)


@rpc("authority", "call_local", "unreliable")
func _rpc_horn_fx(train: bool) -> void:
	_horn_fx_local(train)


func _horn_fx_local(train: bool) -> void:
	if train:
		_play_train_horn_sfx()
		if not _is_host_safe():
			_horn_visual_timer = 1.2
		return
	if is_instance_valid(_engine_audio) and _engine_audio.has_method(&"trigger_horn"):
		_engine_audio.call(&"trigger_horn", false)
	else:
		_play_sfx_local(&"sfx_vehicle_horn", global_position if is_inside_tree() else position)


func _apply_train_horn_stun_wave() -> void:
	if not is_inside_tree() or not _is_host_safe():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	for enemy_node: Node in tree.get_nodes_in_group(&"enemies"):
		if not is_instance_valid(enemy_node) or enemy_node.is_queued_for_deletion():
			continue
		if not (enemy_node is Node3D):
			continue
		var enemy_3d := enemy_node as Node3D
		if global_position.distance_to(enemy_3d.global_position) <= HORN_STUN_RADIUS_M:
			if enemy_3d.has_method(&"apply_emp"):
				enemy_3d.call(&"apply_emp", HORN_STUN_DURATION_SEC, HORN_STUN_DAMAGE, self)


# ==============================================================================
# 6. Boilermaker Special Cowcatcher Ram & Collision Impacts (host only)
# ==============================================================================

func _on_cowcatcher_body_entered(body: Node3D) -> void:
	if _is_destroyed or not _is_host_safe():
		return
	var fwd_speed: float = linear_velocity.dot(global_basis.z)
	if not is_finite(fwd_speed) or fwd_speed < 3.0:
		return
	_process_cowcatcher_hit(body)


func _process_cowcatcher_hit(body: Node3D) -> void:
	if not _is_host_safe():
		return
	if body == null or body == self or not is_instance_valid(body) or body.is_queued_for_deletion():
		return
	if _is_occupant_node(body):
		return
	var tid: int = body.get_instance_id()
	if _ram_cooldowns.has(tid):
		return

	var valid_target: bool = (
		body.is_in_group(&"enemies")
		or body.is_in_group(&"vehicles")
		or body.is_in_group(&"destructible")
	)
	if not valid_target and body is CollisionObject3D:
		valid_target = ((body as CollisionObject3D).collision_layer & 0x1C) != 0
	if not valid_target:
		return

	_ram_cooldowns[tid] = 0.65

	var fwd_speed: float = maxf(3.0, linear_velocity.dot(global_basis.z))
	var ram_dmg: float = clampf(60.0 + fwd_speed * 14.0, 60.0, 480.0)
	if _has_upgrade("snowplow_ram"):
		ram_dmg *= 1.5

	var hit_pos: Vector3 = body.global_position
	_deal_damage(body, ram_dmg, &"ram", hit_pos)

	var launch_dir: Vector3 = (global_basis.z * 0.78 + Vector3.UP * 0.62).normalized()
	var launch_speed: float = clampf(fwd_speed * 1.15 + 7.5, 9.0, 28.0)
	if body is RigidBody3D:
		var rb := body as RigidBody3D
		rb.apply_central_impulse(launch_dir * launch_speed * clampf(rb.mass, 10.0, 1200.0))
	elif body is CharacterBody3D:
		var cb := body as CharacterBody3D
		cb.velocity += launch_dir * launch_speed
	elif body.has_method(&"apply_knockback"):
		body.call(&"apply_knockback", launch_dir * launch_speed)

	_play_world_sfx(&"sfx_cowcatcher_ram", hit_pos)


func _on_chassis_body_entered(body: Node) -> void:
	if _is_destroyed or not _is_host_safe() or body == null or body == self or not is_instance_valid(body):
		return
	if _is_occupant_node(body):
		return
	var speed_mps: float = linear_velocity.length() if linear_velocity.is_finite() else 0.0
	if speed_mps < 6.0:
		return
	# Forward high-speed ram bonus for Boilermaker Special strictly on front-prow contact
	if vehicle_spec_id == SchemasScript.VEH_BOILERMAKER_SPECIAL and body is Node3D:
		if linear_velocity.dot(global_basis.z) >= 5.0:
			var body_3d := body as Node3D
			var rel_fwd: float = (body_3d.global_position - global_position).dot(global_basis.z)
			if rel_fwd > 2.2:
				_process_cowcatcher_hit(body_3d)


# ==============================================================================
# 7. Universal Combat, Status, Quickhack & Repair Contract (host-authoritative)
# ==============================================================================

## ARCH order: apply_damage(amount, dmg_type := &"kinetic", source := null, hit_pos := Vector3.ZERO).
## Legacy order (amount, hit_pos: Vector3, source, damage_type, is_weakpoint) is still accepted.
## Host only: returns 0 on clients (hull points replicate through `hp`).
func apply_damage(
	amount: float,
	arg2: Variant = &"kinetic",
	source: Node = null,
	arg4: Variant = Vector3.ZERO,
	is_weakpoint: bool = false
) -> float:
	var damage_type: StringName = &"kinetic"
	if arg2 is Vector3:
		if arg4 is StringName or arg4 is String:
			damage_type = StringName(str(arg4))
	elif arg2 is StringName or arg2 is String:
		damage_type = StringName(str(arg2))
	if not _is_host_safe():
		return 0.0
	if not is_finite(amount) or amount <= 0.0 or _is_destroyed:
		return 0.0
	_wake_dormant(&"damage")
	var _src: Node = source

	var eff_dmg: float = amount
	if damage_type == &"emp" and _has_upgrade("faraday_plating"):
		eff_dmg *= 0.50

	if _is_brittle_frozen and (damage_type == &"kinetic" or damage_type == &"railgun" or damage_type == &"ram"):
		eff_dmg *= 3.0
		_is_brittle_frozen = false
		_cryo_stacks = 0.0

	if is_weakpoint:
		eff_dmg *= 1.5

	var prev_hp: float = current_hp
	current_hp = maxf(0.0, current_hp - eff_dmg)
	var dealt: float = prev_hp - current_hp

	if current_hp <= 0.0:
		_handle_vehicle_destroyed()
	else:
		_refresh_visual_feedback()

	return dealt


## Host: destroy -> explode, eject occupants with damage, radial damage, wreck timer.
## Clients follow via the replicated `net_destroyed` (visuals only).
func _handle_vehicle_destroyed() -> void:
	if _is_destroyed:
		return
	if not _is_host_safe():
		return
	_apply_destroyed_local()
	net_destroyed = true
	_host_explode()


func _apply_destroyed_local() -> void:
	if _is_destroyed:
		return
	_wake_dormant(&"destroyed")
	_is_destroyed = true
	current_hp = 0.0
	_sirens_active = false
	_is_boosting = false
	_is_braking = true
	_programmatic_control_active = false
	_cmd_throttle = 0.0
	_cmd_steer = 0.0
	_cmd_brake = 1.0
	_cmd_handbrake = false
	_cmd_boost = false
	_flywheel_rpm = 0.12
	_ice_gear = 1
	_shift_cut_timer = 0.0
	_current_steer_rad = 0.0
	if _is_host_safe():
		engine_force = 0.0
		steering = 0.0
		for w: VehicleWheel3D in _wheels:
			w.engine_force = 0.0
		linear_damp = maxf(linear_damp, 4.0)
		_restore_wheel_slips_and_clear_wheel_brakes()
		brake = _get_per_wheel_brake_impulse() * 2.5

	if _cabin_fill_light != null:
		_cabin_fill_light.light_energy = 0.0
	if _headlight_cones_mmi != null and is_instance_valid(_headlight_cones_mmi):
		_headlight_cones_mmi.visible = false
	if is_instance_valid(_engine_audio):
		if _engine_audio.has_method(&"set_engine_active"):
			_engine_audio.call(&"set_engine_active", false)
		if _engine_audio.has_method(&"stop_horn"):
			_engine_audio.call(&"stop_horn")
		if _engine_audio.has_method(&"update_telemetry"):
			_engine_audio.call(&"update_telemetry", 0.12, 0.0, 0.0, 0.0)
	_refresh_visual_feedback()


func _host_explode() -> void:
	var _pt: int = Time.get_ticks_usec()
	var blast_pos: Vector3 = global_position if is_inside_tree() else position
	_play_world_sfx(&"sfx_vehicle_disabled", blast_pos)
	_play_world_sfx(&"sfx_vehicle_explode", blast_pos)
	_pt = _perf_mark("ex.sfx", _pt)
	_ensure_seat_arrays()
	var ejected: Array = []
	var used_exits: Array = []
	for seat: int in range(seat_peers.size()):
		if seat_peers[seat] == 0:
			continue
		var node: Node = _seat_nodes[seat] if is_instance_valid(_seat_nodes[seat]) else null
		var exit_pos: Vector3 = compute_safe_exit_position(used_exits, seat)
		used_exits.append(exit_pos)
		_host_vacate_seat(seat, exit_pos, true)
		if node != null and is_instance_valid(node):
			ejected.append(node)
			_deal_damage(node, EJECT_DAMAGE, &"explosive", blast_pos)
	_pt = _perf_mark("ex.eject", _pt)
	if is_inside_tree():
		var hit: Dictionary = {}
		for grp: StringName in [&"player", &"enemies", &"npcs", &"npc", &"vehicles"]:
			for n: Node in get_tree().get_nodes_in_group(grp):
				if n == self or not (n is Node3D) or not is_instance_valid(n) or n.is_queued_for_deletion():
					continue
				if ejected.has(n) or hit.has(n.get_instance_id()):
					continue
				var d: float = (n as Node3D).global_position.distance_to(blast_pos)
				if not is_finite(d) or d > EXPLOSION_RADIUS_M:
					continue
				hit[n.get_instance_id()] = true
				var dmg: float = EXPLOSION_MAX_DAMAGE * (1.0 - d / EXPLOSION_RADIUS_M)
				if dmg > 0.5:
					var _pd: int = Time.get_ticks_usec()
					_deal_damage(n, dmg, &"explosive", blast_pos)
					_perf_mark("ex.deal:" + str(grp), _pd)
	_pt = _perf_mark("ex.radial_total", _pt)
	if is_in_group(&"robot_target"):
		remove_from_group(&"robot_target")
	_wreck_timer = wreck_despawn_sec
	destroyed.emit(self)
	_perf_mark("ex.tail_emit", _pt)


func _host_despawn_wreck() -> void:
	_wreck_timer = -1.0
	wreck_despawned.emit(self)
	if _spawn_data.is_empty() or not is_inside_tree() or is_queued_for_deletion():
		return  # world-placed vehicles stay as wrecks (not spawner-managed)
	var net: Node = get_node_or_null("/root/Net")
	if net != null and net.has_method(&"despawn_entity") and net.has_method(&"spawn_entity") and _spawn_data.has("id") and not get_meta(&"vehicle_local_spawner", false):
		net.call(&"despawn_entity", self)
		return
	queue_free()


## Called on clients when `net_destroyed` flips to true.
func _on_net_destroyed_replicated() -> void:
	if not is_inside_tree() or _is_host_safe() or _is_destroyed:
		return
	_apply_destroyed_local()
	if is_in_group(&"robot_target"):
		remove_from_group(&"robot_target")


func apply_emp(duration_sec: float, damage: float = 0.0, source: Node = null) -> void:
	if not _is_host_safe():
		return
	_wake_dormant(&"emp")
	var safe_dur: float = duration_sec if is_finite(duration_sec) else 0.0
	var safe_dmg: float = damage if is_finite(damage) else 0.0
	if safe_dur > 0.0:
		if _has_upgrade("faraday_plating"):
			safe_dur *= 0.5
		_emp_stun_timer = maxf(_emp_stun_timer, safe_dur)
		engine_force = 0.0
		brake = _get_per_wheel_brake_impulse()
	if safe_dmg > 0.0:
		apply_damage(safe_dmg, &"emp", source, global_position if is_inside_tree() else position)


func apply_cryo(stacks: float = 1.0, _source: Node = null) -> void:
	if not _is_host_safe():
		return
	if not is_finite(stacks) or stacks <= 0.0:
		return
	_wake_dormant(&"cryo")
	_cryo_stacks = clampf(_cryo_stacks + stacks, 0.0, 4.0)
	_cryo_decay_timer = 5.0
	if _cryo_stacks >= 2.0:
		_is_brittle_frozen = true


func apply_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
	if not _is_host_safe():
		return false
	_wake_dormant(&"hack")
	match hack_id:
		SchemasScript.HACK_CAN_HIJACK:
			var brake_sec: float = clampf(SchemasScript.safe_float(params.get("brake_sec", 2.5), 2.5), 0.5, 8.0)
			var unlock_sec: float = clampf(
				SchemasScript.safe_float(params.get("unlock_sec", params.get("unlock_duration_sec", 8.0)), 8.0),
				1.0,
				30.0
			)
			_can_hijack_brake_timer = maxf(_can_hijack_brake_timer, brake_sec)
			_hijack_unlock_timer = maxf(_hijack_unlock_timer, unlock_sec)
			engine_force = 0.0
			brake = _get_per_wheel_brake_impulse()
			_play_world_sfx(&"sfx_hack_can_hijack", global_position if is_inside_tree() else position)
			return true

		SchemasScript.HACK_SHORT_CIRCUIT:
			var stun_sec: float = clampf(SchemasScript.safe_float(params.get("stun_sec", 3.5), 3.5), 0.5, 12.0)
			var dmg: float = clampf(SchemasScript.safe_float(params.get("damage", 95.0), 95.0), 0.0, 1000.0)
			apply_emp(stun_sec, dmg, source)
			return true

		SchemasScript.HACK_OPTIC_BLIND:
			var blind_sec: float = clampf(SchemasScript.safe_float(params.get("duration_sec", 10.0), 10.0), 1.0, 30.0)
			_optic_blind_timer = maxf(_optic_blind_timer, blind_sec)
			_refresh_visual_feedback()
			return true

		_:
			return false


## Host: full repair (also un-wrecks). Replicates via `hp` / `net_destroyed`.
func repair_full() -> void:
	if not _is_host_safe():
		return
	_is_destroyed = false
	net_destroyed = false
	_wreck_timer = -1.0
	if is_inside_tree() and not is_in_group(&"robot_target"):
		add_to_group(&"robot_target")
	current_hp = max_hp
	linear_damp = _base_linear_damp
	_emp_stun_timer = 0.0
	_can_hijack_brake_timer = 0.0
	_optic_blind_timer = 0.0
	_cryo_stacks = 0.0
	_is_brittle_frozen = false
	_boost_fuel = 1.0
	_is_braking = false
	_flywheel_rpm = 0.12
	_ice_gear = 1
	_shift_cut_timer = 0.0
	brake = 0.0
	_clear_per_wheel_brakes()
	if _cabin_fill_light != null:
		_cabin_fill_light.light_energy = _base_cabin_fill_energy
	if _headlight_cones_mmi != null and is_instance_valid(_headlight_cones_mmi):
		_headlight_cones_mmi.visible = true
	_refresh_visual_feedback()


func get_hull_ratio() -> float:
	if max_hp <= 0.0:
		return 0.0
	return clampf(current_hp / max_hp, 0.0, 1.0)


func is_destroyed() -> bool:
	return _is_destroyed or current_hp <= 0.0


func get_vehicle_spec() -> SchemasScript.VehicleSpec:
	return _spec


func get_has_train_horn() -> bool:
	return has_train_horn


func get_speed_mph() -> float:
	return _last_speed_mph


# ==============================================================================
# 8. Safe Runtime-Only Audio & Upgrade Helpers
# ==============================================================================

func _has_upgrade(key: String) -> bool:
	if not is_inside_tree():
		return false
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return false
	var ups: Variant = gs.get("upgrades")
	if ups is Dictionary:
		return bool((ups as Dictionary).get(key, false))
	return false


## One-shot world sfx. Host broadcasts to every peer; otherwise plays locally.
func _play_world_sfx(patch_id: StringName, pos: Vector3) -> void:
	if not is_inside_tree():
		return
	if _is_networked() and _is_host_safe():
		rpc(&"_rpc_play_fx", patch_id, pos)
	else:
		_play_sfx_local(patch_id, pos)


## Vehicle sfx go through AudioDirector.play_sfx. AudioSynthesizer only if AudioDirector is missing.
func _play_sfx_local(patch_id: StringName, pos: Vector3) -> void:
	if not is_inside_tree():
		return
	var director: Node = get_node_or_null("/root/AudioDirector")
	if director != null:
		if director.has_method(&"play_sfx"):
			director.call(&"play_sfx", patch_id, pos, {})
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth == null:
		return
	if synth.has_method(&"play_sfx_3d"):
		synth.call(&"play_sfx_3d", patch_id, pos)
	elif synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id)


func _play_train_horn_sfx() -> void:
	if is_instance_valid(_engine_audio) and _engine_audio is Node3D and _engine_audio.has_method(&"trigger_horn"):
		_engine_audio.call(&"trigger_horn", true)
		return
	if not is_inside_tree():
		return
	var horn_pos: Vector3 = global_position
	var director: Node = get_node_or_null("/root/AudioDirector")
	if director != null:
		if director.has_method(&"play_sfx"):
			director.call(&"play_sfx", &"sfx_train_horn", horn_pos, {})
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth == null:
		return
	if synth.has_method(&"trigger_train_horn"):
		synth.call(&"trigger_train_horn", horn_pos)
	elif synth.has_method(&"play_sfx_3d"):
		synth.call(&"play_sfx_3d", &"sfx_train_horn", horn_pos)
	elif synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", &"sfx_train_horn")


static var _dmg_sig_cache: Dictionary = {}  # Script (or class name) -> [legacy: bool, arg_count: int]


## Deals damage to another entity, picking the argument order its apply_damage expects:
## legacy (amount, hit_pos: Vector3, source, type, weakpoint) or ARCH (amount, type, source, hit_pos).
func _deal_damage(target: Node, amount: float, dmg_type: StringName, hit_pos: Vector3) -> void:
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		return
	if not target.has_method(&"apply_damage") or not is_finite(amount) or amount <= 0.0:
		return
	var legacy: bool = false
	var arg_count: int = 4
	# get_method_list() on a big script costs ms (explosion spike): cache the signature per script/class.
	var sig_key: Variant = target.get_script()
	if sig_key == null:
		sig_key = target.get_class()
	var sig: Variant = _dmg_sig_cache.get(sig_key)
	if sig is Array:
		legacy = bool((sig as Array)[0])
		arg_count = int((sig as Array)[1])
	else:
		# get_method_argument_count is O(1); only the legacy check scans the script's own method
		# list (~1 ms once per script; get_method_list() incl. ClassDB was 3-8 ms).
		arg_count = target.get_method_argument_count(&"apply_damage")
		var scr: Script = target.get_script() as Script
		var found: bool = false
		while scr != null and not found:
			for m: Dictionary in scr.get_script_method_list():
				if String(m.get("name", "")) != "apply_damage":
					continue
				var args: Array = m.get("args", [])
				if args.size() >= 2 and int((args[1] as Dictionary).get("type", TYPE_NIL)) == TYPE_VECTOR3:
					legacy = true
				found = true
				break
			scr = scr.get_base_script()
		_dmg_sig_cache[sig_key] = [legacy, arg_count]
	var call_args: Array = []
	if legacy:
		call_args = [amount, hit_pos, self, dmg_type, false]
	else:
		call_args = [amount, dmg_type, self, hit_pos]
	if arg_count > 0 and arg_count < call_args.size():
		call_args = call_args.slice(0, arg_count)
	target.callv(&"apply_damage", call_args)


# ==============================================================================
# 9. Networking: sync, seats, occupants, interpolation, streaming safety
# ==============================================================================

func _build_net_sync() -> void:
	if _net_sync != null:
		return
	var cfg := SceneReplicationConfig.new()
	var always_props: Array[String] = [":net_xform", ":net_lin_vel", ":net_aux"]
	var change_props: Array[String] = [":hp", ":net_destroyed", ":seat_peers", ":net_status"]
	for p: String in always_props:
		var np := NodePath(p)
		cfg.add_property(np)
		cfg.property_set_spawn(np, true)
		cfg.property_set_replication_mode(np, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	for p: String in change_props:
		var np := NodePath(p)
		cfg.add_property(np)
		cfg.property_set_spawn(np, true)
		cfg.property_set_replication_mode(np, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	_net_sync = MultiplayerSynchronizer.new()
	_net_sync.name = "NetSync"
	_net_sync.root_path = NodePath("..")
	_net_sync.replication_interval = NET_SYNC_INTERVAL_SEC
	_net_sync.delta_interval = NET_SYNC_INTERVAL_SEC
	_net_sync.replication_config = cfg
	add_child(_net_sync)


## Net spawning API hook (and the local MultiplayerSpawner fallback): called on every
## peer before the node enters the tree. Keys: t (spec id), p (Vector3), yaw, sp, id.
func apply_spawn_data(data: Dictionary) -> void:
	# Net path calls this twice (our spawn_function, then net_mount): ignore exact repeats.
	if _spawn_apply_count > 0 and data == _spawn_data:
		return
	_spawn_apply_count += 1
	_spawn_data = data.duplicate(true)
	_staged_build_wanted = true  # spawner path: stage the visual build across frames (spike budget)
	var t: Variant = _dget(data, "t", null)
	if t != null and str(t) != "":
		vehicle_spec_id = StringName(str(t))
	var p: Variant = _dget(data, "p", Vector3.ZERO)
	var pos: Vector3 = p if p is Vector3 else Vector3.ZERO
	var yaw_v: Variant = _dget(data, "yaw", 0.0)
	var yaw: float = float(yaw_v) if (yaw_v is float or yaw_v is int) else 0.0
	spawn_point_id = int(_dget(data, "sp", -1))
	var xf := Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)), pos)
	if is_inside_tree():
		global_transform = xf
	else:
		transform = xf
	net_xform = xf
	_stream_needs_snap = true


func get_spawn_data() -> Dictionary:
	return _spawn_data.duplicate(true)


func _dget(data: Dictionary, key: String, def: Variant) -> Variant:
	if data.has(key):
		return data[key]
	var sn := StringName(key)
	if data.has(sn):
		return data[sn]
	return def


func _is_host_safe() -> bool:
	if not is_inside_tree():
		return true
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null:
		return true
	return mp.is_server()


func _is_networked() -> bool:
	if not is_inside_tree():
		return false
	var mp: MultiplayerAPI = multiplayer
	if mp == null:
		return false
	var peer: MultiplayerPeer = mp.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer:
		return false
	return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _local_peer_id() -> int:
	if not is_inside_tree():
		return 1
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null:
		return 1
	return mp.get_unique_id()


func _ensure_seat_arrays() -> void:
	var n: int = int(SEAT_COUNTS.get(StringName(str(vehicle_spec_id)), 4))
	n = maxi(1, n)
	if seat_peers.size() != n:
		var arr := PackedInt32Array()
		arr.resize(n)
		for i: int in range(n):
			arr[i] = seat_peers[i] if i < seat_peers.size() else 0
		_applying_seats_locally = true
		seat_peers = arr
		_applying_seats_locally = false
	if _seat_nodes.size() != n:
		_seat_nodes.resize(n)


func get_seat_count() -> int:
	_ensure_seat_arrays()
	return seat_peers.size()


func get_seat_of_peer(peer: int) -> int:
	if peer == 0:
		return -1
	for i: int in range(seat_peers.size()):
		if seat_peers[i] == peer:
			return i
	return -1


func is_peer_seated(peer: int) -> bool:
	return get_seat_of_peer(peer) >= 0


## Seat index of the local peer (-1 = not seated).
func get_local_seat() -> int:
	return get_seat_of_peer(_local_peer_id())


func get_occupant_peers() -> PackedInt32Array:
	var out := PackedInt32Array()
	for p: int in seat_peers:
		if p != 0:
			out.append(p)
	return out


func get_seat_peers() -> PackedInt32Array:
	return seat_peers.duplicate()


func _is_local_driver() -> bool:
	return seat_peers.size() > 0 and seat_peers[0] != 0 and seat_peers[0] == _local_peer_id()


func _seat_free(seat: int) -> bool:
	return seat >= 0 and seat < seat_peers.size() and seat_peers[seat] == 0


func _first_free_seat(preferred: int) -> int:
	if _seat_free(preferred):
		return preferred
	for i: int in range(seat_peers.size()):
		if seat_peers[i] == 0:
			return i
	return -1


func _peer_of(node: Node) -> int:
	if node == null or not is_instance_valid(node):
		return 0
	var pid: Variant = node.get("peer_id")
	if pid is int and int(pid) > 0:
		return int(pid)
	var s: String = String(node.name)
	if s.is_valid_int() and s.to_int() > 0:
		return s.to_int()
	return 0  # unknown peer: callers must skip it


## Legacy enter_driver / can_enter(actor) path. The caller is the local PlayerController
## acting on its own body, so an un-numbered node (offline "Player") maps to the local
## peer. That only applies when the node is local (is_local() true, or no is_local at all).
func _legacy_peer_of(node: Node) -> int:
	var p: int = _peer_of(node)
	if p > 0:
		return p
	if node == null or not is_instance_valid(node):
		return 0
	if node.has_method(&"is_local") and not bool(node.call(&"is_local")):
		return 0
	return _local_peer_id()


func _find_player_node(peer: int) -> Node3D:
	if peer == 0 or not is_inside_tree():
		return null
	for n: Node in get_tree().get_nodes_in_group(&"player"):
		if n is Node3D and is_instance_valid(n) and not n.is_queued_for_deletion() and _peer_of(n) == peer:
			return n as Node3D
	return null


func _is_player_alive(p: Node) -> bool:
	if p == null or not is_instance_valid(p):
		return false
	if p.has_method(&"is_alive"):
		return bool(p.call(&"is_alive"))
	var ls: Variant = p.get("life_state")
	if ls is int:
		return int(ls) == 0
	return true


func _player_hook_available(p: Node) -> bool:
	return p != null and is_instance_valid(p) and p.has_method(&"on_vehicle_seat_changed")


func _is_occupant_node(n: Node) -> bool:
	if n == null:
		return false
	if n == _current_driver:
		return true
	for s: Variant in _seat_nodes:
		if is_instance_valid(s) and s == n:
			return true
	return false


## Distance from a world point to the vehicle's hull bounds (0 inside).
func _distance_to_hull(world_pos: Vector3) -> float:
	var bounds: Dictionary = VehicleMeshBuilderScript.get_vehicle_bounds_spec(vehicle_spec_id)
	var hw: float = float(bounds.get("half_width", 0.90))
	var hl: float = float(bounds.get("half_length", 1.80))
	var roof_y: float = float(bounds.get("roof_y", 1.60))
	var local: Vector3 = global_transform.affine_inverse() * world_pos
	var dx: float = maxf(absf(local.x) - hw, 0.0)
	var dz: float = maxf(absf(local.z) - hl, 0.0)
	var dy: float = maxf(local.y - roof_y, 0.0) + maxf(-1.0 - local.y, 0.0)
	return Vector3(dx, dy, dz).length()


## Per-spec seat tuning: [feet/floor y, lateral fraction of half-width].
## Tuned from Vulkan captures of a real seated Player (driver_<type>.png).
const SEAT_FLOOR_BY_SPEC: Dictionary = {
	&"veh_spin_scooter": [0.20, 0.0],
	&"veh_turbo_gator": [0.40, 0.45],
	&"veh_pupd_interceptor": [0.10, 0.45],
	&"veh_boilermaker_special": [0.85, 0.28],
}


## Local seat point. This is where the occupant's FEET / player origin go
## (Player follows the seat origin), so y is the cabin floor, not the cushion.
func _seat_local_offset(seat: int) -> Vector3:
	var bounds: Dictionary = VehicleMeshBuilderScript.get_vehicle_bounds_spec(vehicle_spec_id)
	var hw: float = float(bounds.get("half_width", 0.90))
	var hl: float = float(bounds.get("half_length", 1.80))
	var roof_y: float = float(bounds.get("roof_y", 1.60))
	var y: float = maxf(0.45, roof_y * 0.40)
	var x_frac: float = 0.45
	if SEAT_FLOOR_BY_SPEC.has(vehicle_spec_id):
		var tuned: Array = SEAT_FLOOR_BY_SPEC[vehicle_spec_id]
		y = float(tuned[0])
		x_frac = float(tuned[1])
	if seat_peers.size() <= 1:
		return Vector3(0.0, y, -hl * 0.10)
	var row: int = seat / 2
	var x: float = hw * x_frac * (1.0 if seat % 2 == 0 else -1.0)
	var z: float = hl * 0.15 - float(row) * hl * 0.42
	return Vector3(x, y, z)


## World transform of a seat (Socket_Seat_<n> marker if the visual rig has one).
func get_seat_transform(seat: int) -> Transform3D:
	var marker: Marker3D = _find_socket(StringName("Socket_Seat_%d" % seat)) if is_inside_tree() else null
	if marker != null and marker.is_inside_tree():
		return marker.global_transform
	var base: Transform3D = global_transform if is_inside_tree() else transform
	return base * Transform3D(Basis.IDENTITY, _seat_local_offset(seat))


func _set_seats_and_apply(old: PackedInt32Array, nxt: PackedInt32Array) -> void:
	_applying_seats_locally = true
	seat_peers = nxt
	_applying_seats_locally = false
	_process_seat_diff(old, nxt)


## Client: replicated seat_peers changed.
func _on_seat_peers_replicated(old: PackedInt32Array, new_seats: PackedInt32Array) -> void:
	if not is_inside_tree() or not is_node_ready():
		return
	if _is_host_safe():
		return
	_process_seat_diff(old, new_seats)


## Runs on every peer whenever seat occupancy changes.
func _process_seat_diff(old: PackedInt32Array, new_seats: PackedInt32Array) -> void:
	_finish_staged_build()  # occupants need seat sockets, cameras and engine audio
	_wake_dormant(&"seat")
	var n: int = new_seats.size()
	if _seat_nodes.size() != n:
		_seat_nodes.resize(n)
	var local_id: int = _local_peer_id()
	# 1) Departures first (so seat swaps restore then re-apply cleanly).
	for i: int in range(old.size()):
		var op: int = old[i]
		if op == 0:
			continue
		var still_same: bool = i < n and new_seats[i] == op
		if still_same:
			continue
		var onode: Node3D = null
		if i < _seat_nodes.size() and is_instance_valid(_seat_nodes[i]):
			onode = _seat_nodes[i] as Node3D
		else:
			onode = _find_player_node(op)
		if i < n:
			_seat_nodes[i] = null
		if new_seats.find(op) < 0:
			_on_occupant_left(op, onode, i, local_id)
	# 2) Arrivals / seat changes.
	for i: int in range(n):
		var np: int = new_seats[i]
		var op2: int = old[i] if i < old.size() else 0
		if np == 0:
			_seat_nodes[i] = null
			if op2 != 0:
				seat_changed.emit(i, 0)
			continue
		var node: Node3D = null
		if is_instance_valid(_seat_nodes[i]) and _peer_of(_seat_nodes[i] as Node) == np:
			node = _seat_nodes[i] as Node3D
		else:
			node = _find_player_node(np)
		_seat_nodes[i] = node
		if op2 == np:
			continue
		_on_occupant_seated(np, node, i, local_id)
		seat_changed.emit(i, np)
	_refresh_driver_state()


func _refresh_driver_state() -> void:
	var drv: int = seat_peers[0] if seat_peers.size() > 0 else 0
	var had: bool = _has_driver
	_has_driver = drv != 0
	_current_driver = null
	if _has_driver and _seat_nodes.size() > 0 and is_instance_valid(_seat_nodes[0]):
		_current_driver = _seat_nodes[0] as Node3D
	if had != _has_driver and is_instance_valid(_engine_audio) and _engine_audio.has_method(&"set_engine_active"):
		_engine_audio.call(&"set_engine_active", _has_driver and not _is_destroyed)


func _on_occupant_seated(peer: int, node: Node3D, seat: int, local_id: int) -> void:
	_apply_occupant_node_seated(peer, node, seat)
	if peer == local_id:
		_on_local_seated(seat, node)


func _apply_occupant_node_seated(peer: int, node: Node3D, seat: int) -> void:
	if node == null or not is_instance_valid(node):
		return
	if _player_hook_available(node):
		node.call(&"on_vehicle_seat_changed", self, seat)
		_set_occupant_body_hidden(node, true)
	elif not _legacy_managed_peers.has(peer):
		_apply_fallback(node)
		_fallback_peer_ids[peer] = node.get_instance_id()


## Optional per-spec occupant hiding (tinted windows). Was the INTERIM Interceptor fix
## before Combat's seated pose (PlayerAvatar.set_seated "low") landed; now empty.
## Runs on every peer from the replicated seat diff; restored on exit/eject/destroy.
const HIDE_OCCUPANT_BY_SPEC: Dictionary = {}


## Seated avatar preset per spec (Combat: PlayerAvatar.set_seated presets).
const SEAT_PRESET_BY_SPEC: Dictionary = {
	&"veh_pupd_interceptor": &"low",
	&"veh_spin_scooter": &"straddle",
}


## Preset name for a seat: interceptor=low, scooter/hover=straddle, else upright.
func get_seat_preset(_seat: int) -> StringName:
	return SEAT_PRESET_BY_SPEC.get(vehicle_spec_id, &"upright")


## Combat hook (docs/pve/requests/combat_to_life_seat_profiles.md): read by
## PlayerController._avatar_seat_profile on every peer. Returns a Dictionary so the
## driver keeps hands on the wheel and passengers keep the weapon pose.
func get_seat_profile(seat: int) -> Variant:
	return {"preset": get_seat_preset(seat), "arms": &"wheel" if seat == 0 else &"weapon"}


func _set_occupant_body_hidden(node: Node, hidden: bool) -> void:
	if not bool(HIDE_OCCUPANT_BY_SPEC.get(vehicle_spec_id, false)):
		return
	if node == null or not is_instance_valid(node) or not node.has_node(^"Avatar/Body"):
		return
	var body: Node3D = node.get_node(^"Avatar/Body") as Node3D
	if body != null:
		body.visible = not hidden


func _on_occupant_left(peer: int, node: Node3D, seat: int, local_id: int) -> void:
	var exit_pos: Vector3 = _pending_exit_positions.get(peer, Vector3.INF)
	_pending_exit_positions.erase(peer)
	var legacy: bool = _legacy_managed_peers.has(peer)
	if peer == local_id and node != null and is_instance_valid(node) and not legacy:
		if not exit_pos.is_finite():
			exit_pos = compute_safe_exit_position()
		_teleport_occupant(node, exit_pos)
	if node != null and is_instance_valid(node):
		if _fallback_saved.has(node.get_instance_id()):
			_restore_fallback(node)
		_set_occupant_body_hidden(node, false)
		if _player_hook_available(node):
			node.call(&"on_vehicle_seat_changed", self, -1)
	_forget_fallback_of_peer(peer)
	if peer == local_id:
		if not exit_pos.is_finite():
			exit_pos = node.global_position if (node != null and is_instance_valid(node) and node.is_inside_tree()) else compute_safe_exit_position()
		_on_local_left(seat, node, exit_pos)


func _on_local_seated(seat: int, node: Node3D) -> void:
	_local_seat_cache = seat
	_fallback_exit_cooldown = FALLBACK_EXIT_COOLDOWN_SEC
	if seat == 0:
		if not _is_host_safe():
			clear_drive_input()
		_prev_horn_pressed = Input.is_action_pressed(&"vehicle_horn") if InputMap.has_action(&"vehicle_horn") else false
		if is_inside_tree():
			_apply_camera_current(_is_third_person)
	if not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(&"vehicle_entered"):
		bus.emit_signal(&"vehicle_entered", self, vehicle_spec_id)
	if seat == 0 and bus != null and bus.has_signal(&"vehicle_camera_mode_changed"):
		bus.emit_signal(&"vehicle_camera_mode_changed", _is_third_person)
	var _n: Node3D = node


func _on_local_left(seat: int, node: Node3D, exit_pos: Vector3) -> void:
	_local_seat_cache = -1
	if not _is_host_safe():
		clear_drive_input()
	var cam_was_ours: bool = (
		(_cockpit_cam != null and is_instance_valid(_cockpit_cam) and _cockpit_cam.current)
		or (_chase_cam != null and is_instance_valid(_chase_cam) and _chase_cam.current)
	)
	if seat == 0 or cam_was_ours:
		for cam: Camera3D in [_cockpit_cam, _chase_cam]:
			if cam != null and is_instance_valid(cam):
				if cam.is_inside_tree():
					cam.clear_current(false)
				else:
					cam.current = false
		_set_cockpit_interior_ssr_hygiene(false)
		if node != null and is_instance_valid(node) and not _player_hook_available(node):
			var fp: Camera3D = null
			if node.has_method(&"get_fp_camera"):
				fp = node.call(&"get_fp_camera") as Camera3D
			if fp == null:
				var cams: Array[Node] = node.find_children("*", "Camera3D", true, false)
				if not cams.is_empty():
					fp = cams[0] as Camera3D
			if fp != null and fp.is_inside_tree():
				fp.make_current()
	if not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(&"vehicle_exited"):
		bus.emit_signal(&"vehicle_exited", self, exit_pos)


## Guarded fallback for players without on_vehicle_seat_changed: hide + disable.
func _apply_fallback(node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	var id: int = node.get_instance_id()
	if _fallback_saved.has(id):
		return
	var shapes: Array = []
	for c: Node in node.find_children("*", "CollisionShape3D", true, false):
		var cs := c as CollisionShape3D
		if cs != null and not cs.disabled:
			shapes.append(cs)
			cs.set_deferred(&"disabled", true)
	_fallback_saved[id] = {
		"node": node,
		"visible": node.visible,
		"physics": node.is_physics_processing(),
		"input": node.is_processing_input(),
		"unhandled": node.is_processing_unhandled_input(),
		"shapes": shapes,
	}
	node.visible = false
	node.set_physics_process(false)
	node.set_process_input(false)
	node.set_process_unhandled_input(false)
	if node is CharacterBody3D:
		(node as CharacterBody3D).velocity = Vector3.ZERO


func _restore_fallback(node: Node3D) -> void:
	if node == null:
		return
	var id: int = node.get_instance_id()
	if not _fallback_saved.has(id):
		return
	var rec: Dictionary = _fallback_saved[id]
	_fallback_saved.erase(id)
	if not is_instance_valid(node):
		return
	node.visible = bool(rec.get("visible", true))
	node.set_physics_process(bool(rec.get("physics", true)))
	node.set_process_input(bool(rec.get("input", true)))
	node.set_process_unhandled_input(bool(rec.get("unhandled", true)))
	for s: Variant in rec.get("shapes", []):
		if is_instance_valid(s) and s is CollisionShape3D:
			(s as CollisionShape3D).set_deferred(&"disabled", false)


func _teleport_occupant(node: Node3D, pos: Vector3) -> void:
	if node == null or not is_instance_valid(node) or not pos.is_finite():
		return
	if node.is_inside_tree():
		node.global_position = pos
	else:
		node.position = pos
	if node is CharacterBody3D:
		(node as CharacterBody3D).velocity = Vector3.ZERO
	elif node is RigidBody3D:
		(node as RigidBody3D).linear_velocity = Vector3.ZERO
	if "net_pos" in node:
		node.set("net_pos", pos)


## Drop the fallback record of a peer leaving a seat, even when its node is already gone.
func _forget_fallback_of_peer(peer: int) -> void:
	if not _fallback_peer_ids.has(peer):
		return
	var fid: int = int(_fallback_peer_ids[peer])
	_fallback_peer_ids.erase(peer)
	if not _fallback_saved.has(fid):
		return
	var n: Variant = (_fallback_saved[fid] as Dictionary).get("node", null)
	if is_instance_valid(n):
		_restore_fallback(n as Node3D)
	else:
		_fallback_saved.erase(fid)


## Host -> owning client: the exact exit spot the host chose, so the client's local
## prediction lands where the host-authoritative body is (no snap fight on exit).
@rpc("authority", "call_remote", "reliable")
func _rpc_exit_position(pos: Vector3) -> void:
	if not pos.is_finite():
		return
	var lid: int = _local_peer_id()
	if get_seat_of_peer(lid) >= 0:
		_pending_exit_positions[lid] = pos  # consumed by _on_occupant_left
		return
	var node: Node3D = _find_player_node(lid)
	if node != null:
		_teleport_occupant(node, pos)


## Local [F] exit for fallback occupants (their own _physics_process is disabled).
func _local_fallback_exit_poll() -> void:
	if _local_seat_cache < 0 or _fallback_exit_cooldown > 0.0:
		return
	if _local_seat_cache >= _seat_nodes.size():
		return
	var node: Variant = _seat_nodes[_local_seat_cache]
	if not is_instance_valid(node) or not _fallback_saved.has((node as Node).get_instance_id()):
		return
	if InputMap.has_action(&"vehicle_enter_exit") and Input.is_action_just_pressed(&"vehicle_enter_exit"):
		_fallback_exit_cooldown = FALLBACK_EXIT_COOLDOWN_SEC
		request_exit()


func _release_all_occupants_locally() -> void:
	var local_id: int = _local_peer_id() if is_inside_tree() else -1
	for i: int in range(seat_peers.size()):
		var peer: int = seat_peers[i]
		if peer == 0:
			continue
		var node: Node3D = _seat_nodes[i] as Node3D if (i < _seat_nodes.size() and is_instance_valid(_seat_nodes[i])) else null
		if node != null:
			if _fallback_saved.has(node.get_instance_id()):
				_restore_fallback(node)
			if _player_hook_available(node):
				node.call(&"on_vehicle_seat_changed", self, -1)
		if peer == local_id or i == _local_seat_cache:
			_on_local_left(i, node, node.global_position if (node != null and node.is_inside_tree()) else global_position)
	for rec: Variant in _fallback_saved.values():
		var n: Variant = (rec as Dictionary).get("node", null)
		if is_instance_valid(n):
			_restore_fallback(n as Node3D)
	_fallback_saved.clear()
	_fallback_peer_ids.clear()
	_local_seat_cache = -1


## Host: drop occupants whose player vanished (disconnect) or died.
func _host_validate_occupants() -> void:
	for i: int in range(seat_peers.size()):
		var peer: int = seat_peers[i]
		if peer == 0:
			continue
		var node: Variant = _seat_nodes[i] if i < _seat_nodes.size() else null
		if not is_instance_valid(node) or not (node as Node).is_inside_tree() or (node as Node).is_queued_for_deletion():
			var found: Node3D = _find_player_node(peer)
			if found == null:
				_host_vacate_seat(i, compute_safe_exit_position([], i), false)
				continue
			_seat_nodes[i] = found
			_apply_occupant_node_seated(peer, found, i)
			if i == 0:
				_current_driver = found
			continue
		if not _is_player_alive(node as Node):
			_host_vacate_seat(i, compute_safe_exit_position([], i), true)


## Host: carry occupants with their seats. Clients: carry fallback occupants
## (hidden bodies) and resolve occupants whose player node appeared late.
func _host_move_occupants() -> void:
	var host: bool = _is_host_safe()
	for i: int in range(seat_peers.size()):
		var peer: int = seat_peers[i]
		if peer == 0 or i >= _seat_nodes.size():
			continue
		var node: Variant = _seat_nodes[i]
		if not is_instance_valid(node):
			if host:
				continue
			var found: Node3D = _find_player_node(peer)
			if found == null:
				continue
			_seat_nodes[i] = found
			node = found
			_apply_occupant_node_seated(peer, found, i)
		if _legacy_managed_peers.has(peer):
			continue
		var n3: Node3D = node as Node3D
		if n3 == null or not n3.is_inside_tree():
			continue
		var fallback: bool = _fallback_saved.has(n3.get_instance_id())
		if host or fallback:
			var seat_pos: Vector3 = get_seat_transform(i).origin
			if seat_pos.is_finite():
				n3.global_position = seat_pos
				if n3 is CharacterBody3D:
					(n3 as CharacterBody3D).velocity = Vector3.ZERO


func _host_publish_net_state() -> void:
	if not is_inside_tree():
		return
	net_xform = global_transform
	net_lin_vel = linear_velocity if linear_velocity.is_finite() else Vector3.ZERO
	var flags: int = 0
	if _is_braking:
		flags |= AUX_FLAG_BRAKING
	if _is_boosting:
		flags |= AUX_FLAG_BOOSTING
	if _sirens_active:
		flags |= AUX_FLAG_SIRENS
	if _horn_visual_timer > 0.0:
		flags |= AUX_FLAG_HORN_VIS
	net_aux = Vector4(_current_steer_rad, _last_rpm_norm, float(_last_gear), float(flags))
	var status_bits: int = _compute_status_bits()
	if status_bits != net_status:
		net_status = status_bits


func _effective_lin_vel() -> Vector3:
	if _is_host_safe():
		return linear_velocity if linear_velocity.is_finite() else Vector3.ZERO
	return net_lin_vel if net_lin_vel.is_finite() else Vector3.ZERO


func _on_net_xform_received(value: Transform3D) -> void:
	if not is_inside_tree():
		if value.origin.is_finite():
			transform = value
		return
	if _is_host_safe():
		return
	_net_samples.append({"t": Time.get_ticks_msec(), "x": value})
	while _net_samples.size() > 32:
		_net_samples.pop_front()


func _read_live_drive_input() -> Dictionary:
	var thr: float = Input.get_action_strength(&"move_forward") - Input.get_action_strength(&"move_back")
	var st: float = Input.get_action_strength(&"move_left") - Input.get_action_strength(&"move_right")
	var hb: bool = Input.is_action_pressed(&"vehicle_handbrake")
	var bo: bool = Input.is_action_pressed(&"vehicle_boost")
	var horn_now: bool = Input.is_action_pressed(&"vehicle_horn")
	if horn_now and not _prev_horn_pressed:
		var cur_frame: int = Engine.get_physics_frames()
		if _last_horn_physics_frame != cur_frame:
			_last_horn_physics_frame = cur_frame
			_local_horn_press()
	_prev_horn_pressed = horn_now
	return {
		"throttle": clampf(thr, -1.0, 1.0),
		"steer": clampf(st, -1.0, 1.0),
		"handbrake": hb,
		"boost": bo,
		"any": absf(thr) > 0.01 or absf(st) > 0.01 or hb or bo,
	}


## Client tick: no physics. Interpolate the host transform ~100 ms behind, drive
## visuals/audio from net_aux, and forward driver input to the host at 30 Hz.
func _client_physics_tick(delta: float) -> void:
	if not freeze:
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
	# CPU budget: unoccupied vehicles at rest skip interpolation/visual work and only
	# settle on the newest synced transform at 4 Hz (wakes as soon as it moves / is used).
	if _client_compute_idle():
		_client_idle = true
		_client_idle_accum += delta
		if _client_idle_accum < DORMANT_CHECK_SEC:
			return
		_client_idle_accum = 0.0
		_client_settle_idle()
		return
	if _client_idle:
		_client_idle = false
		_client_idle_accum = 0.0
		_wake_process()
	_client_interpolate()
	# Visual / audio state from the host.
	_current_steer_rad = net_aux.x
	_last_rpm_norm = clampf(net_aux.y, 0.10, 1.0)
	_last_gear = int(net_aux.z)
	var flags: int = int(net_aux.w)
	_is_braking = (flags & AUX_FLAG_BRAKING) != 0
	_is_boosting = (flags & AUX_FLAG_BOOSTING) != 0
	_sirens_active = (flags & AUX_FLAG_SIRENS) != 0
	if (flags & AUX_FLAG_HORN_VIS) != 0:
		_horn_visual_timer = maxf(_horn_visual_timer, 0.1)
	elif _horn_visual_timer > 0.0:
		_horn_visual_timer = maxf(0.0, _horn_visual_timer - delta)
	if _sirens_active and not _is_destroyed:
		_siren_phase += delta
	else:
		_siren_phase = 0.0
	if net_destroyed and not _is_destroyed:
		_on_net_destroyed_replicated()
	_client_update_wheel_visuals(delta)
	var spd: float = net_lin_vel.length() if net_lin_vel.is_finite() else 0.0
	_last_speed_mph = spd * MPS_TO_MPH
	if is_instance_valid(_engine_audio) and _engine_audio.has_method(&"update_telemetry"):
		var thr_est: float = clampf((_last_rpm_norm - 0.15) * 1.2, 0.0, 1.0) if _has_driver else 0.0
		_engine_audio.call(&"update_telemetry", _last_rpm_norm, thr_est, 0.0, spd)
	_telemetry_accum += delta
	if _telemetry_accum >= TELEMETRY_INTERVAL_SEC:
		_telemetry_accum = 0.0
		_refresh_visual_feedback()
		if _is_local_driver():
			var bus: Node = get_node_or_null("/root/EventBus")
			if bus != null:
				bus.emit_signal(&"vehicle_telemetry_updated", _last_speed_mph, _last_rpm_norm, _last_gear, get_hull_ratio())
	_host_move_occupants()
	# Driver input -> host.
	if not _is_local_driver() or _is_destroyed:
		_net_send_accum = 0.0
		return
	var live: Dictionary = _read_live_drive_input()
	_net_send_accum += delta
	if _net_send_accum < NET_INPUT_INTERVAL_SEC:
		return
	_net_send_accum = 0.0
	var thr: float = float(live["throttle"])
	var st: float = float(live["steer"])
	var br: float = 0.0
	var hb: bool = bool(live["handbrake"])
	var bo: bool = bool(live["boost"])
	if _programmatic_control_active:
		thr = _cmd_throttle if absf(_cmd_throttle) > 0.01 else thr
		st = _cmd_steer if absf(_cmd_steer) > 0.01 else st
		br = _cmd_brake
		hb = _cmd_handbrake or hb
		bo = _cmd_boost or bo
	var in_flags: int = (INPUT_FLAG_HANDBRAKE if hb else 0) | (INPUT_FLAG_BOOST if bo else 0)
	if _is_networked():
		rpc_id(1, &"_rpc_driver_input", thr, st, br, in_flags, _local_horn_seq)


func _client_interpolate() -> void:
	if _net_samples.is_empty():
		return
	var render_t: int = Time.get_ticks_msec() - NET_INTERP_DELAY_MS
	var a_idx: int = -1
	for i: int in range(_net_samples.size()):
		if int((_net_samples[i] as Dictionary)["t"]) <= render_t:
			a_idx = i
		else:
			break
	var target: Transform3D
	if a_idx < 0:
		target = (_net_samples[0] as Dictionary)["x"]
	elif a_idx >= _net_samples.size() - 1:
		var newest: Dictionary = _net_samples[_net_samples.size() - 1]
		target = newest["x"]
		var ext_ms: int = clampi(render_t - int(newest["t"]), 0, NET_EXTRAPOLATE_MAX_MS)
		if net_lin_vel.is_finite():
			target.origin += net_lin_vel * (float(ext_ms) / 1000.0)
	else:
		var a: Dictionary = _net_samples[a_idx]
		var b: Dictionary = _net_samples[a_idx + 1]
		var ta: int = int(a["t"])
		var tb: int = int(b["t"])
		var w: float = clampf(float(render_t - ta) / float(maxi(1, tb - ta)), 0.0, 1.0)
		target = (a["x"] as Transform3D).interpolate_with(b["x"] as Transform3D, w)
	if a_idx > 0:
		_net_samples = _net_samples.slice(a_idx)
	if not target.origin.is_finite():
		return
	target.basis = target.basis.orthonormalized()
	var far: bool = global_position.distance_to(target.origin) > NET_SNAP_DIST_M
	global_transform = target
	if far:
		reset_physics_interpolation()


# ---- Client wheel visuals + synced status effects ----

## Client only: the frozen kinematic copy gets no wheel physics, so spin/steer the
## WheelMesh visuals from synced state (forward speed / radius; steer = net_aux.x).
## Covers every type (scooter/HoverMicro, gator, interceptor, BMS all use 4 VehicleWheel3D).
func _client_update_wheel_visuals(delta: float) -> void:
	if _wheels.is_empty() or not is_inside_tree():
		return
	var v: Vector3 = net_lin_vel if net_lin_vel.is_finite() else Vector3.ZERO
	var fwd_speed: float = 0.0 if net_destroyed else v.dot(global_transform.basis.z.normalized())
	var steer: float = net_aux.x if is_finite(net_aux.x) else 0.0
	for w: VehicleWheel3D in _wheels:
		var mesh := w.get_node_or_null(^"WheelMesh") as Node3D
		if mesh == null:
			continue
		var key: String = String(w.name)
		var r: float = maxf(0.05, w.wheel_radius)
		var spin: float = wrapf(float(_client_wheel_spin.get(key, 0.0)) + fwd_speed / r * delta, -PI, PI)
		_client_wheel_spin[key] = spin
		var base: Basis = Basis.IDENTITY if key.ends_with("L") else Basis(Vector3.UP, PI)
		var desired: Basis = Basis(Vector3.RIGHT, spin) * base
		if w.use_as_steering:
			desired = Basis(Vector3.UP, steer) * desired
		# Compensate whatever the (frozen) VehicleBody3D does to the wheel node itself.
		mesh.basis = (w.transform.basis.orthonormalized().inverse() * desired).orthonormalized()


## Visual wheel spin (rad, wrapped) of the front-left wheel on clients (tests/HUD).
func get_visual_wheel_spin() -> float:
	return float(_client_wheel_spin.get("WheelFL", 0.0))


func get_status_bits() -> int:
	return net_status


func _compute_status_bits() -> int:
	var bits: int = 0
	if _emp_stun_timer > 0.0:
		bits |= STATUS_EMP
	if _is_brittle_frozen or _cryo_stacks >= 1.0:
		bits |= STATUS_CRYO
	if _can_hijack_brake_timer > 0.0 or _hijack_unlock_timer > 0.0:
		bits |= STATUS_HACKED
	if _optic_blind_timer > 0.0:
		bits |= STATUS_OPTIC_BLIND
	if _is_destroyed:
		bits |= STATUS_DISABLED
	elif get_hull_ratio() <= STATUS_BURNING_HULL_RATIO:
		bits |= STATUS_BURNING
	return bits


## Every peer (host included): mirror the bits into the local state the existing
## visuals read (headlights/cones/siren use _optic_blind_timer), then the status light.
func _on_net_status_changed(_old_bits: int, new_bits: int) -> void:
	if is_inside_tree():
		_wake_process()
	if not _is_host_safe():
		_optic_blind_timer = 3600.0 if (new_bits & STATUS_OPTIC_BLIND) != 0 else 0.0
		_emp_stun_timer = 3600.0 if (new_bits & STATUS_EMP) != 0 else 0.0
		_is_brittle_frozen = (new_bits & STATUS_CRYO) != 0
		if is_inside_tree():
			_refresh_visual_feedback()


## Shared status FX (same on host and clients, driven only by net_status):
## EMP electric-blue flicker, hacked magenta pulse, cryo icy glow, burning orange flicker.
func _update_status_fx(delta: float) -> void:
	var bits: int = net_status
	var col: Color = Color.WHITE
	var energy: float = 0.0
	_status_fx_phase = fmod(_status_fx_phase + delta, 1000.0)
	if (bits & STATUS_DISABLED) == 0:
		if (bits & STATUS_EMP) != 0:
			col = Color(0.35, 0.6, 1.0)
			energy = 2.2 * (0.55 + 0.45 * absf(sin(_status_fx_phase * 23.0)))
		elif (bits & STATUS_HACKED) != 0:
			col = Color(1.0, 0.2, 0.85)
			energy = 1.6 * (0.6 + 0.4 * sin(_status_fx_phase * 6.0))
		elif (bits & STATUS_CRYO) != 0:
			col = Color(0.6, 0.92, 1.0)
			energy = 1.4
		elif (bits & STATUS_BURNING) != 0:
			col = Color(1.0, 0.45, 0.1)
			energy = 1.8 * (0.7 + 0.3 * sin(_status_fx_phase * 17.0) * sin(_status_fx_phase * 5.3))
	if energy <= 0.0:
		if _status_light != null and is_instance_valid(_status_light):
			_status_light.visible = false
		return
	if _status_light == null or not is_instance_valid(_status_light):
		_status_light = OmniLight3D.new()
		_status_light.name = "StatusFxLight"
		_status_light.position = Vector3(0.0, 1.0, 0.0)
		_status_light.omni_range = 4.0
		_status_light.shadow_enabled = false
		add_child(_status_light)
	_status_light.visible = true
	_status_light.light_color = col
	_status_light.light_energy = energy


# ---- CPU budget: dormancy (host), client idle, per-frame visual LOD ----

func _any_seat_occupied() -> bool:
	for p: int in seat_peers:
		if p != 0:
			return true
	return false


func is_dormant() -> bool:
	return _dormant


## Host: may this vehicle go to sleep? (unoccupied, uncommanded, still, grounded, no FX.)
func _host_can_sleep() -> bool:
	if _is_destroyed or current_hp <= 0.0 or _wreck_timer >= 0.0 or _stream_frozen:
		return false
	if _programmatic_control_active or _has_driver or _local_seat_cache >= 0 or _any_seat_occupied():
		return false
	if _pending_spawn_ground_snap or _spawn_snap_physics_retry:
		return false
	if _sirens_active or _horn_visual_timer > 0.0 or _is_boosting:
		return false
	if not linear_velocity.is_finite() or linear_velocity.length_squared() > DORMANT_STILL_SPEED * DORMANT_STILL_SPEED:
		return false
	if not angular_velocity.is_finite() or angular_velocity.length_squared() > 0.04:
		return false
	if _compute_status_bits() != 0:
		return false
	return _is_grounded()


## Host, end of every awake physics tick: count stillness -> dormant; moving vehicles
## wake dormant neighbours they may hit (frozen bodies don't get pushed otherwise).
func _host_dormancy_eval(delta: float) -> void:
	var spd2: float = linear_velocity.length_squared() if linear_velocity.is_finite() else 0.0
	if spd2 > 4.0 and not _dormant_registry.is_empty():
		_contact_wake_accum += delta
		if _contact_wake_accum >= DORMANT_WAKE_POLL_SEC:
			_contact_wake_accum = 0.0
			_wake_dormant_neighbors(sqrt(spd2))
	if not _host_can_sleep():
		_dormant_still_t = 0.0
		return
	_dormant_still_t += delta
	if _dormant_still_t >= DORMANT_AFTER_SEC:
		_enter_dormant()


func _enter_dormant() -> void:
	if _dormant:
		return
	_dormant = true
	_dormant_since_msec = Time.get_ticks_msec()
	_dormant_still_t = 0.0
	_dormant_accum = randf() * DORMANT_CHECK_SEC
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	contact_monitor = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	engine_force = 0.0
	_host_publish_net_state()
	if not _dormant_registry.has(self):
		_dormant_registry.append(self)


## Wake from dormancy (host) and/or resume per-frame visuals (any peer). Cheap no-op
## when already awake. Timers that were paused are advanced by the dormant time.
func _wake_dormant(_reason: StringName = &"") -> void:
	_stream_idle_published = false
	if is_inside_tree():
		_wake_process()
	if not _dormant:
		return
	_dormant = false
	_dormant_registry.erase(self)
	var elapsed: float = float(Time.get_ticks_msec() - _dormant_since_msec) / 1000.0
	if elapsed > 0.0 and is_finite(elapsed):
		_tick_timers(elapsed)
		if _boost_regen_delay <= 0.0:
			_boost_fuel = minf(1.0, _boost_fuel + 0.16 * elapsed)
	_dormant_still_t = 0.0
	_dormant_accum = 0.0
	if not _stream_frozen:
		freeze = false
		contact_monitor = true
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
	_has_prev_physics_pos = false


## Host, dormant: staggered 4 Hz poll for wake conditions not covered by events.
## Returns true when the vehicle woke (run the full tick now).
func _host_dormant_tick(delta: float) -> bool:
	_dormant_accum += delta
	if _dormant_accum < DORMANT_CHECK_SEC:
		return false
	_dormant_accum = 0.0
	if (
		_programmatic_control_active
		or _has_driver
		or _any_seat_occupied()
		or _is_destroyed
		or current_hp <= 0.0
		or _sirens_active
		or _compute_status_bits() != 0
	):
		_wake_dormant(&"poll")
		return true
	return false


func _wake_dormant_neighbors(speed: float) -> void:
	var r: float = 6.0 + speed * 0.35
	var r2: float = r * r
	var pos: Vector3 = global_position
	for i: int in range(_dormant_registry.size() - 1, -1, -1):
		var v: Variant = _dormant_registry[i]
		if not is_instance_valid(v):
			_dormant_registry.remove_at(i)
			continue
		var n3: Node3D = v as Node3D
		if n3 == self or n3 == null or not n3.is_inside_tree():
			continue
		if n3.global_position.distance_squared_to(pos) <= r2:
			n3.call(&"_wake_dormant", &"contact")


## Client: unoccupied, at rest, no status / aux flags / pending destroy -> idle.
func _client_compute_idle() -> bool:
	if _local_seat_cache >= 0 or _any_seat_occupied():
		return false
	if net_destroyed != _is_destroyed or net_status != 0:
		return false
	if int(net_aux.w) != 0 or _horn_visual_timer > 0.0 or _sirens_active:
		return false
	if not net_lin_vel.is_finite() or net_lin_vel.length_squared() > 0.0025:
		return false
	return true


func _client_settle_idle() -> void:
	if _net_samples.is_empty():
		return
	var newest: Dictionary = _net_samples[_net_samples.size() - 1]
	while _net_samples.size() > 1:
		_net_samples.pop_front()
	var x: Transform3D = newest["x"]
	if not x.origin.is_finite():
		return
	if x.origin.distance_squared_to(global_position) > 1e-4 or not x.basis.is_equal_approx(global_basis):
		global_transform = Transform3D(x.basis.orthonormalized(), x.origin)
		reset_physics_interpolation()


func _is_visually_idle() -> bool:
	if _local_seat_cache >= 0 or _has_driver or _any_seat_occupied() or _cockpit_ssr_overrides_applied:
		return false
	if _is_destroyed or _sirens_active or _horn_visual_timer > 0.0 or _is_boosting:
		return false
	if _is_host_safe():
		return (_dormant or _stream_frozen) and _compute_status_bits() == 0
	return _client_idle and net_status == 0


func _update_process_lod() -> void:
	_proc_lod_stride = 1
	if _local_seat_cache >= 0 or not is_inside_tree():
		return
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null or not cam.is_inside_tree():
		return
	var d2: float = cam.global_position.distance_squared_to(global_position)
	if not is_finite(d2) or d2 < PROC_LOD_NEAR_M * PROC_LOD_NEAR_M:
		return
	_proc_lod_stride = PROC_LOD_MID_STRIDE if d2 < PROC_LOD_MID_M * PROC_LOD_MID_M else PROC_LOD_FAR_STRIDE


func _sleep_process() -> void:
	_proc_idle_checks = 0
	set_process(false)
	if is_instance_valid(_engine_audio):
		_engine_audio.set_process(false)


func _wake_process() -> void:
	_proc_idle_checks = 0
	if not is_processing():
		_proc_lod_accum = 0.0
		_proc_lod_timer = PROC_LOD_REFRESH_SEC
		set_process(true)
	if is_instance_valid(_engine_audio) and not _engine_audio.is_processing():
		_engine_audio.set_process(true)


# ---- Streaming safety (host): park idle vehicles far from players / off-collision ----

## Returns true while the vehicle is stream-frozen (physics skipped this tick).
func _host_streaming_tick(delta: float) -> bool:
	var occupied: bool = _has_driver or _any_seat_occupied()
	var commanded: bool = occupied or _programmatic_control_active
	_stream_check_accum += delta
	if _stream_frozen:
		if commanded:
			_stream_unfreeze(true)
			return false
		if _stream_check_accum < STREAM_CHECK_INTERVAL_SEC:
			return true
		_stream_check_accum = 0.0
		var near_d: float = _nearest_player_dist()
		if (near_d < 0.0 or near_d <= STREAM_UNFREEZE_DIST_M) and _stream_unfreeze(false):
			return false
		return true
	if commanded:
		return false
	if _stream_check_accum < STREAM_CHECK_INTERVAL_SEC:
		return false
	_stream_check_accum = 0.0
	var spd: float = linear_velocity.length() if linear_velocity.is_finite() else 0.0
	var no_ground: bool = not _stream_short_ground_ray()
	if spd > 0.5 and not no_ground:
		return false
	var d: float = _nearest_player_dist()
	var far: bool = d >= 0.0 and d > STREAM_FREEZE_DIST_M
	if far or no_ground:
		_stream_freeze()
		return true
	return false


func is_stream_frozen() -> bool:
	return _stream_frozen


func _stream_freeze() -> void:
	_stream_frozen = true
	_stream_needs_snap = true
	_pending_spawn_ground_snap = false
	_spawn_snap_physics_retry = false
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	contact_monitor = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	engine_force = 0.0
	# No collider under us (terrain chunk not streamed): park at the DEM ground height
	# with the wheels resting on it instead of hovering at the spawn height.
	if not _stream_short_ground_ray():
		_park_at_dem_ride_height()


## Rest ride height on the DEM: hanging wheel bottoms (radius + rest length below the
## wheel mounts) touch get_ground_height(xz). No-op when the DEM is unavailable.
func _park_at_dem_ride_height() -> bool:
	if not is_inside_tree():
		return false
	var pos: Vector3 = global_position
	var gh: float = _dem_ground_height(pos.x, pos.z)
	if not is_finite(gh):
		return false
	var target_y: float = gh - _get_min_wheel_bottom_local_y() + 0.03
	if absf(target_y - pos.y) > 0.05:
		_place_upright_at_y(target_y)
		net_xform = global_transform
	return true


func _stream_unfreeze(force: bool) -> bool:
	if _stream_needs_snap:
		if _stream_snap_to_ground():
			_stream_needs_snap = false
		elif not force:
			return false
	_stream_frozen = false
	_stream_check_accum = 0.0
	freeze = false
	contact_monitor = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_has_prev_physics_pos = false
	return true


func _nearest_player_dist() -> float:
	if not is_inside_tree():
		return -1.0
	var best: float = -1.0
	for n: Node in get_tree().get_nodes_in_group(&"player"):
		if n is Node3D and is_instance_valid(n) and (n as Node3D).is_inside_tree():
			var d: float = (n as Node3D).global_position.distance_to(global_position)
			if is_finite(d) and (best < 0.0 or d < best):
				best = d
	return best


func _stream_short_ground_ray() -> bool:
	if not is_inside_tree():
		return true
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return true
	var from: Vector3 = global_position + Vector3.UP * 1.0
	var to: Vector3 = global_position + Vector3.UP * (_get_min_wheel_bottom_local_y() - 2.5)
	var excl: Array[RID] = [get_rid()]
	var q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(from, to, PhysicsLayersScript.WORLD_STATIC, excl, false, true)
	return not world.direct_space_state.intersect_ray(q).is_empty()


## Ray from +50 m down to -50 m; settle on the highest surface not far above us.
func _stream_snap_to_ground() -> bool:
	if not is_inside_tree():
		return false
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return false
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var pos: Vector3 = global_position
	var gh: float = _dem_ground_height(pos.x, pos.z)
	var ref_y: float = maxf(pos.y, gh) if is_finite(gh) else pos.y
	var low_y: float = minf(pos.y, gh) if is_finite(gh) else pos.y
	var from: Vector3 = Vector3(pos.x, ref_y + STREAM_SNAP_RAY_UP_M, pos.z)
	var to: Vector3 = Vector3(pos.x, low_y - STREAM_SNAP_RAY_UP_M, pos.z)
	var excl: Array[RID] = [get_rid()]
	var hits: Array[Vector3] = []
	for _k: int in range(6):
		var q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(from, to, PhysicsLayersScript.WORLD_STATIC, excl, false, true)
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			break
		var hp_pos: Vector3 = hit.get("position", Vector3.INF)
		if hp_pos.is_finite():
			hits.append(hp_pos)
		var rid: RID = hit.get("rid", RID())
		if not rid.is_valid() or excl.has(rid):
			break
		excl.append(rid)
	if hits.is_empty():
		# No collision loaded under us yet: park at the DEM ride height (still frozen).
		_park_at_dem_ride_height()
		return false
	var best_y: float = -INF
	for h: Vector3 in hits:
		if h.y <= ref_y + 2.0 and h.y > best_y:
			best_y = h.y
	if best_y == -INF:
		best_y = INF
		for h: Vector3 in hits:
			best_y = minf(best_y, h.y)
	_place_upright_at_y(best_y - _get_min_wheel_bottom_local_y() + 0.05)
	return true


## Terrain height estimate from the DEM (OsmCampusLoader.get_ground_height), NAN if unavailable.
func _dem_ground_height(x: float, z: float) -> float:
	if not _dem_checked:
		_dem_checked = true
		var path: String = "res://world/osm/OsmCampusLoader.gd"
		if ResourceLoader.exists(path):
			var scr: Script = load(path) as Script
			if scr != null:
				for m: Dictionary in scr.get_script_method_list():
					if String(m.get("name", "")) == "get_ground_height":
						_dem_script = scr
						break
	if _dem_script == null:
		return NAN
	var v: Variant = _dem_script.call(&"get_ground_height", Vector2(x, z))
	if v is float or v is int:
		var f: float = float(v)
		return f if is_finite(f) else NAN
	return NAN


func _place_upright_at_y(y: float) -> void:
	var pos: Vector3 = global_position
	var yaw: float = global_basis.get_euler().y
	global_transform = Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)), Vector3(pos.x, y, pos.z))
	force_update_transform()
	var body_rid: RID = get_rid()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
	_prev_physics_pos = global_position
	_has_prev_physics_pos = true
