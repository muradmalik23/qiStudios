class_name VehicleController
extends VehicleBody3D
## Jolt 120 Hz VehicleBody3D controller for all 4 canonical Purdue vehicles.
##
## Native Godot 4.6.3 VehicleBody3D axes:
##   +Z = Forward, -Z = Rear, +X = Driver Left, -X = Driver Right, +Y = Up.
##
## Frozen PlayerController <-> VehicleController contract (sub_orch_m3a/SCOPE.md):
##   - PlayerController exclusively owns [F] (vehicle_enter_exit). This script
##     MUST NEVER handle vehicle_enter_exit.
##   - Default camera on entry is First-Person Cockpit (Socket_CockpitCam);
##     [V] (vehicle_camera_toggle) toggles Third-Person GTA Chase camera.
##   - GameState.set_vehicle_state(true, id) and set_vehicle_third_person(...)
##     already emit EventBus.vehicle_camera_mode_changed; never duplicate.

const SchemasScript = preload("res://core/Schemas.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const InputBootstrapScript = preload("res://core/InputBootstrap.gd")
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


# ==============================================================================
# 1. Lifecycle
# ==============================================================================

func _ready() -> void:
	_base_linear_damp = linear_damp
	InputBootstrapScript.ensure_actions()
	PhysicsLayersScript.configure_vehicle(self)
	add_to_group(&"vehicles")
	add_to_group(&"hackable")

	contact_monitor = true
	max_contacts_reported = 8
	if not body_entered.is_connected(_on_chassis_body_entered):
		body_entered.connect(_on_chassis_body_entered)

	_load_vehicle_spec()
	_cache_scene_nodes()
	_configure_entry_zone()
	_configure_wheels()
	_build_visual_rig()
	_configure_cameras_and_lights()
	_configure_cowcatcher()
	_try_attach_engine_audio()
	_refresh_visual_feedback()
	_pending_spawn_ground_snap = true
	_spawn_snap_physics_retry = true
	call_deferred(&"_run_deferred_spawn_ground_snap")


func _exit_tree() -> void:
	var had_driver: bool = _has_driver or is_instance_valid(_current_driver)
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


func _build_visual_rig() -> void:
	if _visual_mount == null:
		_visual_mount = Node3D.new()
		_visual_mount.name = "VisualRoot"
		add_child(_visual_mount)

	for child: Node in _visual_mount.get_children():
		_visual_mount.remove_child(child)
		child.queue_free()

	var built: Node3D = null
	var builder_cb := Callable(VehicleMeshBuilderScript, &"build_vehicle").bind(vehicle_spec_id)
	var registry: Node = get_node_or_null("/root/AssetRegistry")
	if registry != null and registry.has_method(&"instantiate_visual"):
		built = registry.call(&"instantiate_visual", vehicle_spec_id, builder_cb) as Node3D
	if built == null:
		built = VehicleMeshBuilderScript.build_vehicle(vehicle_spec_id)

	if built != null:
		_visual_root = built
		_ensure_unique_material_overrides(_visual_root)
		_prepare_visual_instance(_visual_root)
		_visual_mount.add_child(_visual_root)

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
	for node_name: String in DYNAMIC_EMISSIVE_NODES:
		var mi := root.find_child(node_name, true, false) as MeshInstance3D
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
	var steer_node := root.find_child("SteeringWheel", true, false) as Node3D
	if steer_node != null:
		if not steer_node.has_meta(&"base_rotation"):
			steer_node.set_meta(&"base_rotation", steer_node.rotation)
		if steer_node.has_meta(&"steer_axis"):
			steer_node.set_meta(&"steer_axis", StringName(String(steer_node.get_meta(&"steer_axis", &"z")).to_lower()))

	# 3. Augment optional cockpit/siren/damage-smoke interactive nodes if absent on .glb.
	VehicleMeshBuilderScript.augment_glb_interactive_nodes(root, vehicle_spec_id)

	# 4. Dynamic GI, shadow pruning, windshield rain, exterior clearcoat, and LIDAR glass.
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

	_configure_cabin_fill_light()
	_configure_headlight_cones()
	_configure_underbody_contact_shadow()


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
			_engine_audio.call(&"set_engine_active", _current_driver != null)


# ==============================================================================
# 2. Input Handling (ZERO [F] vehicle_enter_exit handling!)
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if _current_driver == null or _is_destroyed:
		return

	if event.is_action_pressed(&"vehicle_camera_toggle"):
		toggle_camera_mode()
		_mark_input_handled()
		return

	if event.is_action_pressed(&"vehicle_horn") and not event.is_echo():
		var cur_frame: int = Engine.get_physics_frames()
		if _last_horn_physics_frame != cur_frame:
			_last_horn_physics_frame = cur_frame
			trigger_horn_action()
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

func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if _has_driver and not is_instance_valid(_current_driver):
		exit_driver(true)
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
	if _current_driver != null and not _is_destroyed:
		live_throttle = Input.get_action_strength(&"move_forward") - Input.get_action_strength(&"move_back")
		live_steer = Input.get_action_strength(&"move_left") - Input.get_action_strength(&"move_right")
		live_handbrake = Input.is_action_pressed(&"vehicle_handbrake") or Input.is_action_pressed(&"jump")
		live_boost = Input.is_action_pressed(&"vehicle_boost") or Input.is_action_pressed(&"sprint")
		var horn_pressed: bool = Input.is_action_pressed(&"vehicle_horn")
		var horn_just: bool = Input.is_action_just_pressed(&"vehicle_horn")
		if (horn_pressed or horn_just) and not _prev_horn_pressed:
			var cur_horn_frame: int = Engine.get_physics_frames()
			if _last_horn_physics_frame != cur_horn_frame:
				_last_horn_physics_frame = cur_horn_frame
				trigger_horn_action()
		_prev_horn_pressed = horn_pressed
		has_live_input = (
			absf(live_throttle) > 0.01
			or absf(live_steer) > 0.01
			or live_handbrake
			or live_boost
		)
	else:
		_prev_horn_pressed = false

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
	elif _current_driver != null:
		throttle_in = live_throttle
		steer_in = live_steer
		handbrake_in = live_handbrake
		boost_in = live_boost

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
				if _current_driver == null and not _programmatic_control_active and abs_speed < 0.8:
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
	var speed_mps: float = linear_velocity.length()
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
	if not _has_driver and not is_instance_valid(_current_driver) and not _programmatic_control_active:
		audio_spd = (
			Vector2(linear_velocity.x, linear_velocity.z).length()
			if (contact_count > 0 and linear_velocity.is_finite())
			else 0.0
		)
		audio_thr = 0.0

	if is_instance_valid(_engine_audio) and _engine_audio.has_method(&"update_telemetry"):
		_engine_audio.call(&"update_telemetry", _last_rpm_norm, audio_thr, avg_skid, audio_spd)

	_telemetry_accum += delta
	if _telemetry_accum >= TELEMETRY_INTERVAL_SEC:
		_telemetry_accum = 0.0
		if _current_driver != null or _programmatic_control_active:
			var bus: Node = get_node_or_null("/root/EventBus")
			if bus != null:
				bus.emit_signal(&"vehicle_telemetry_updated", _last_speed_mph, _last_rpm_norm, _last_gear, get_hull_ratio())


# ==============================================================================
# 4. Visual & Camera Smoothing (_process)
# ==============================================================================

func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if _has_driver and not is_instance_valid(_current_driver):
		exit_driver(true)
	var want_cockpit_hygiene: bool = _is_fp_cockpit_active()
	if want_cockpit_hygiene != _cockpit_ssr_overrides_applied:
		_set_cockpit_interior_ssr_hygiene(want_cockpit_hygiene)
	var speed_mps: float = linear_velocity.length() if linear_velocity.is_finite() else 0.0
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
	if _current_driver != null and is_instance_valid(_current_driver) and _current_driver.is_inside_tree():
		return false
	if is_locked and _hijack_unlock_timer <= 0.0:
		return false
	return true


func enter_driver(player: Node3D) -> bool:
	if player == null or not can_enter(player):
		return false

	_current_driver = player
	_has_driver = true
	_pending_spawn_ground_snap = false
	_spawn_snap_physics_retry = false
	_prev_horn_pressed = Input.is_action_pressed(&"vehicle_horn")
	var enter_horiz_spd: float = (
		Vector2(linear_velocity.x, linear_velocity.z).length()
		if linear_velocity.is_finite()
		else 0.0
	)
	if enter_horiz_spd < 0.5 and not _is_grounded() and global_basis.y.is_finite() and global_basis.y.y > 0.90:
		_snap_spawn_or_reset_to_ground()
	_can_hijack_brake_timer = 0.0
	if _emp_stun_timer <= 0.0 and not _is_destroyed:
		brake = 0.0
		_clear_per_wheel_brakes()
	_is_third_person = false
	_programmatic_control_active = false
	_cmd_throttle = 0.0
	_cmd_steer = 0.0
	_cmd_brake = 0.0
	_cmd_handbrake = false
	_cmd_boost = false
	_chase_orbit_yaw = 0.0
	_chase_orbit_pitch = 0.0
	_cockpit_look_yaw = 0.0
	_cockpit_look_pitch = 0.0

	_apply_camera_current(false)
	if _engine_audio != null and is_instance_valid(_engine_audio) and _engine_audio.has_method(&"set_engine_active"):
		_engine_audio.call(&"set_engine_active", true)

	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method(&"set_vehicle_state"):
		# GameState.set_vehicle_state(true, id) automatically sets vehicle_third_person_camera = false
		# and emits EventBus.vehicle_camera_mode_changed(false) ONCE. Do NOT duplicate!
		gs.call(&"set_vehicle_state", true, vehicle_spec_id)
	else:
		var bus_fallback: Node = get_node_or_null("/root/EventBus")
		if bus_fallback != null:
			bus_fallback.emit_signal(&"vehicle_camera_mode_changed", false)

	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null:
		bus.emit_signal(&"vehicle_entered", self, vehicle_spec_id)

	_refresh_visual_feedback()
	return true


func exit_driver(_force_eject: bool = false) -> Vector3:
	var exit_pos: Vector3 = compute_safe_exit_position()
	if not _has_driver and not is_instance_valid(_current_driver):
		_current_driver = null
		return exit_pos
	var was_third_person: bool = _is_third_person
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

	engine_force = 0.0
	steering = 0.0
	brake = _get_per_wheel_brake_impulse() * (2.5 if _is_destroyed else 1.0)
	var exit_audio_spd: float = (
		Vector2(linear_velocity.x, linear_velocity.z).length()
		if (is_inside_tree() and _is_grounded() and linear_velocity.is_finite())
		else 0.0
	)
	if exit_audio_spd < 0.35:
		exit_audio_spd = 0.0
	if is_instance_valid(_engine_audio):
		if _engine_audio.has_method(&"set_engine_active"):
			_engine_audio.call(&"set_engine_active", false)
		if _engine_audio.has_method(&"update_telemetry"):
			_engine_audio.call(&"update_telemetry", 0.12, 0.0, 0.0, exit_audio_spd)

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
	_set_cockpit_interior_ssr_hygiene(false)

	if is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null:
			if was_third_person or bool(gs.get(&"vehicle_third_person_camera")):
				if gs.has_method(&"set_vehicle_third_person"):
					gs.call(&"set_vehicle_third_person", false)
				else:
					gs.set(&"vehicle_third_person_camera", false)
			if gs.has_method(&"set_vehicle_state"):
				gs.call(&"set_vehicle_state", false, &"")
		elif was_third_person:
			var bus_cam: Node = get_node_or_null("/root/EventBus")
			if bus_cam != null:
				bus_cam.emit_signal(&"vehicle_camera_mode_changed", false)

		var bus: Node = get_node_or_null("/root/EventBus")
		if bus != null:
			bus.emit_signal(&"vehicle_exited", self, exit_pos)

	_refresh_visual_feedback()
	return exit_pos


func compute_safe_exit_position() -> Vector3:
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
	if is_instance_valid(_current_driver) and _current_driver is CollisionObject3D:
		var driver_rid: RID = (_current_driver as CollisionObject3D).get_rid()
		ray_exclude.append(driver_rid)
		capsule_exclude.append(driver_rid)

	var space: PhysicsDirectSpaceState3D = null
	if in_tree:
		var world: World3D = get_world_3d()
		if world != null:
			space = world.direct_space_state

	# Ordered standing candidates: Left (+X) -> Right (-X) -> Rear (-Z) -> Front (+Z)
	var lateral_offsets: Array[Vector3] = [
		left * (hw + 0.95),
		-left * (hw + 0.95),
		-fwd * (hl + 1.15),
		fwd * (hl + 1.15),
	]

	# Exact Player.tscn standing capsule parity (r=0.38, h=1.80)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.80

	var roof_cand: Vector3 = origin_pos + Vector3.UP * maxf(roof_y + 0.25, 1.35)

	if space != null:
		for offset: Vector3 in lateral_offsets:
			var cand_center: Vector3 = origin_pos + offset + Vector3.UP * 1.02
			if _is_exit_path_and_capsule_clear(space, ray_start, cand_center, capsule, ray_exclude, capsule_exclude):
				return _snap_exit_to_floor(space, cand_center, origin_pos.y + 0.05, ray_exclude, grounded)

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
	if _has_driver and not is_instance_valid(_current_driver):
		exit_driver(true)
	if _is_third_person:
		return false
	if is_instance_valid(_current_driver):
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


func set_camera_mode(third_person: bool) -> void:
	if _has_driver and not is_instance_valid(_current_driver):
		exit_driver(true)
	_is_third_person = third_person
	if is_instance_valid(_current_driver):
		_apply_camera_current(_is_third_person)
	else:
		_set_cockpit_interior_ssr_hygiene(_is_fp_cockpit_active())

	if not is_inside_tree():
		return

	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method(&"set_vehicle_third_person"):
		# GameState.set_vehicle_third_person already emits EventBus.vehicle_camera_mode_changed ONCE.
		gs.call(&"set_vehicle_third_person", _is_third_person)
	else:
		var bus: Node = get_node_or_null("/root/EventBus")
		if bus != null:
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


func trigger_horn() -> void:
	trigger_horn_action()


func trigger_horn_action() -> void:
	if _is_destroyed or current_hp <= 0.0:
		return

	var sfx_pos: Vector3 = global_position if is_inside_tree() else position

	if _spec != null and _spec.has_siren:
		_sirens_active = not _sirens_active
		_refresh_visual_feedback()
		_play_world_sfx(&"sfx_siren_toggle", sfx_pos)
		return

	if _spec != null and _spec.has_train_horn:
		_play_train_horn_sfx()
		_horn_visual_timer = 1.2
		_refresh_visual_feedback()
		if _horn_stun_cooldown <= 0.0:
			_horn_stun_cooldown = 3.5
			_apply_train_horn_stun_wave()
		return

	if is_instance_valid(_engine_audio) and _engine_audio is Node3D and _engine_audio.has_method(&"trigger_horn"):
		_engine_audio.call(&"trigger_horn", false)
	else:
		_play_world_sfx(&"sfx_vehicle_horn", sfx_pos)


func _apply_train_horn_stun_wave() -> void:
	if not is_inside_tree():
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
# 6. Boilermaker Special Cowcatcher Ram & Collision Impacts
# ==============================================================================

func _on_cowcatcher_body_entered(body: Node3D) -> void:
	if _is_destroyed:
		return
	var fwd_speed: float = linear_velocity.dot(global_basis.z)
	if not is_finite(fwd_speed) or fwd_speed < 3.0:
		return
	_process_cowcatcher_hit(body)


func _process_cowcatcher_hit(body: Node3D) -> void:
	if body == null or body == self or body == _current_driver or not is_instance_valid(body) or body.is_queued_for_deletion():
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
	if body.has_method(&"apply_damage"):
		body.call(&"apply_damage", ram_dmg, hit_pos, self, &"ram", false)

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
	if _is_destroyed or body == null or body == self or body == _current_driver or not is_instance_valid(body):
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
# 7. Universal Combat, Status, Quickhack & Repair Contract
# ==============================================================================

func apply_damage(
	amount: float,
	_hit_pos: Vector3 = Vector3.ZERO,
	_source: Node = null,
	damage_type: StringName = &"kinetic",
	is_weakpoint: bool = false
) -> float:
	if not is_finite(amount) or amount <= 0.0 or _is_destroyed:
		return 0.0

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


func _handle_vehicle_destroyed() -> void:
	if _is_destroyed:
		return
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
	engine_force = 0.0
	steering = 0.0
	_current_steer_rad = 0.0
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
	_play_world_sfx(&"sfx_vehicle_disabled", global_position if is_inside_tree() else position)

	if _has_driver or is_instance_valid(_current_driver):
		var ejected_driver: Node3D = _current_driver if is_instance_valid(_current_driver) else null
		var exit_pos: Vector3 = exit_driver(true)
		if ejected_driver != null and is_instance_valid(ejected_driver) and ejected_driver.has_method(&"on_vehicle_force_ejected"):
			ejected_driver.call(&"on_vehicle_force_ejected", self, exit_pos)


func apply_emp(duration_sec: float, damage: float = 0.0, source: Node = null) -> void:
	var safe_dur: float = duration_sec if is_finite(duration_sec) else 0.0
	var safe_dmg: float = damage if is_finite(damage) else 0.0
	if safe_dur > 0.0:
		if _has_upgrade("faraday_plating"):
			safe_dur *= 0.5
		_emp_stun_timer = maxf(_emp_stun_timer, safe_dur)
		engine_force = 0.0
		brake = _get_per_wheel_brake_impulse()
	if safe_dmg > 0.0:
		apply_damage(safe_dmg, global_position if is_inside_tree() else position, source, &"emp", false)


func apply_cryo(stacks: float = 1.0, _source: Node = null) -> void:
	if not is_finite(stacks) or stacks <= 0.0:
		return
	_cryo_stacks = clampf(_cryo_stacks + stacks, 0.0, 4.0)
	_cryo_decay_timer = 5.0
	if _cryo_stacks >= 2.0:
		_is_brittle_frozen = true


func apply_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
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


func repair_full() -> void:
	_is_destroyed = false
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


func _play_world_sfx(patch_id: StringName, pos: Vector3) -> void:
	if not is_inside_tree():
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
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth == null:
		return
	var horn_pos: Vector3 = global_position if is_inside_tree() else position
	if synth.has_method(&"trigger_train_horn"):
		synth.call(&"trigger_train_horn", horn_pos)
	elif synth.has_method(&"play_sfx_3d"):
		synth.call(&"play_sfx_3d", &"sfx_train_horn", horn_pos)
	elif synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", &"sfx_train_horn")
