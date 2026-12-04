class_name LaserRelayPuzzle
extends Node3D
## Systemic Lorentz Optical Bench Puzzle Entity (Emitter, Rotatable/Oscillating Prism, Photovoltaic Receiver).
## Supports multi-bounce Jolt 3D raycast tracing, beam splitters, permeable PhaseFieldGate passthrough,
## Refractor FaradayCube redirection, cryo-freeze angle locking, and continuous plasma beam DPS.

signal receiver_state_changed(node_id: StringName, is_active: bool)
signal prism_rotated(node_id: StringName, yaw_deg: float)

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

const ROLE_EMITTER: StringName = &"emitter"
const ROLE_PRISM: StringName = &"prism"
const ROLE_RECEIVER: StringName = &"receiver"

const PRISM_PRIORITY: int = -10
const EMITTER_PRIORITY: int = -5
const RECEIVER_PRIORITY: int = 5

const LASER_QUERY_MASK: int = (
	PhysicsLayersScript.WORLD_STATIC
	| PhysicsLayersScript.PLAYER_BODY
	| PhysicsLayersScript.VEHICLES
	| PhysicsLayersScript.ENEMIES_NPCS
	| PhysicsLayersScript.DYNAMIC_PROPS
)

const MAX_BOUNCE_CAP: int = 8
const MAX_SEGMENT_LEN_CAP: float = 85.0
const MAX_VISUAL_SEGMENTS: int = 20
const MAX_PASSTHROUGH_STEPS: int = 16

const RECEIVER_CHARGE_SEC: float = 0.15
const RECEIVER_GRACE_SEC: float = 0.20
const CRYO_FREEZE_DURATION_SEC: float = 10.0

const PLAYER_BEAM_DPS: float = 14.0
const ENEMY_BEAM_DPS: float = 22.0
const ENEMY_PLASMA_SHIELD_MULT: float = 1.5

const PEDESTAL_COLLIDER_RADIUS: float = 0.36
const INTERACT_PROMPT_PRISM: String = "Rotate Optical Prism (+45°) · [Cryo] Lock Angle"

const COLOR_APERTURE_ACTIVE := Color(1.0, 0.56, 0.14, 1.0)
const COLOR_APERTURE_OFF := Color(0.18, 0.11, 0.07, 1.0)
const COLOR_RECEIVER_UNCHARGED := Color(0.52, 0.10, 0.12, 1.0)
const COLOR_RECEIVER_CHARGED := Color(1.0, 0.74, 0.14, 1.0)
const COLOR_FROST_SHELL := Color(0.35, 0.90, 1.0, 0.58)

@export var node_id: StringName = &"LASER_01":
	set(value):
		node_id = value if value != &"" else &"LASER_01"

@export var node_role: StringName = ROLE_EMITTER:
	set(value):
		var resolved: StringName = _normalize_role(value)
		var prev_role: StringName = node_role
		node_role = resolved
		_apply_physics_priority()
		if _is_ready and prev_role != resolved:
			_on_role_changed()

@export var starts_powered: bool = true:
	set(value):
		starts_powered = value
		if not _is_ready:
			if _explicit_power_override < 0:
				_emitter_powered = starts_powered
		elif node_role != ROLE_RECEIVER and _explicit_power_override < 0:
			_emitter_powered = starts_powered
			if not _emitter_powered:
				_last_beam_segments.clear()
				_hide_all_beam_visuals()
			_update_emitter_visuals()

@export var is_beam_splitter: bool = false:
	set(value):
		is_beam_splitter = value
		if _is_ready and is_instance_valid(_splitter_port_mesh):
			_splitter_port_mesh.visible = (node_role == ROLE_PRISM and is_beam_splitter)

@export var oscillate_speed_deg: float = 0.0:
	set(value):
		oscillate_speed_deg = value if is_finite(value) else 0.0

@export var oscillate_arc_deg: float = 45.0:
	set(value):
		oscillate_arc_deg = maxf(0.0, value) if is_finite(value) else 45.0

@export var beam_height: float = 0.55:
	set(value):
		var safe_h: float = clampf(value, 0.25, 6.0) if is_finite(value) else 0.55
		var changed: bool = not is_equal_approx(beam_height, safe_h)
		beam_height = safe_h
		if _is_ready and changed:
			_rebuild_visuals_and_colliders()

@export var max_bounces: int = 8:
	set(value):
		max_bounces = clampi(value, 0, MAX_BOUNCE_CAP)

@export var max_segment_length: float = 85.0:
	set(value):
		max_segment_length = clampf(value, 0.5, MAX_SEGMENT_LEN_CAP) if is_finite(value) else MAX_SEGMENT_LEN_CAP

# Runtime state
var _is_ready: bool = false
var _explicit_power_override: int = -1
var _emitter_powered: bool = true
var _receiver_active: bool = false
var _charge_progress: float = 0.0
var _grace_timer: float = 0.0
var _unhit_elapsed: float = 0.0
var _has_unconsumed_laser_hit: bool = false
var _last_hit_physics_frame: int = -1

var _base_yaw_rad: float = 0.0
var _oscillate_phase: float = 0.0
var _oscillate_offset_rad: float = 0.0
var _current_local_yaw_rad: float = 0.0
var _cryo_freeze_timer: float = 0.0
var _last_shot_rotate_frame: int = -1

var _last_beam_segments: Array[Dictionary] = []

# Child scene graph nodes (strictly safe child names)
var _visual_root: Node3D = null
var _optical_pedestal: Node3D = null
var _pedestal_dark_mesh: MeshInstance3D = null
var _pedestal_bronze_mesh: MeshInstance3D = null

var _emitter_rig: Node3D = null
var _emitter_body_mesh: MeshInstance3D = null
var _emitter_trim_mesh: MeshInstance3D = null
var _aperture_core: MeshInstance3D = null
var _emitter_glow_light: OmniLight3D = null

var _turret_yoke: Node3D = null
var _yoke_dark_mesh: MeshInstance3D = null
var _yoke_metal_mesh: MeshInstance3D = null
var _prism_optic: MeshInstance3D = null
var _splitter_port_mesh: MeshInstance3D = null
var _frost_crystal_overlay: MeshInstance3D = null

var _receiver_rig: Node3D = null
var _sensor_frame_mesh: MeshInstance3D = null
var _sensor_socket: MeshInstance3D = null
var _charge_ring_mesh: MeshInstance3D = null
var _status_light: OmniLight3D = null

var _pedestal_body: StaticBody3D = null
var _pedestal_shape: CollisionShape3D = null
var _pedestal_cyl_shape: CylinderShape3D = null

var _interact_area: Area3D = null
var _interact_shape: CollisionShape3D = null
var _interact_cyl_shape: CylinderShape3D = null

var _beam_container: Node3D = null
var _beam_seg_meshes: Array[MeshInstance3D] = []
var _impact_dot_meshes: Array[MeshInstance3D] = []

# Node-local materials & shared pooled geometry (zero static RID leaks)
var _aperture_mat: StandardMaterial3D = null
var _prism_crystal_mat: StandardMaterial3D = null
var _frost_overlay_mat: StandardMaterial3D = null
var _receiver_ring_mat: StandardMaterial3D = null
var _beam_core_mat: StandardMaterial3D = null
var _beam_halo_mat: StandardMaterial3D = null
var _impact_dot_mat: StandardMaterial3D = null
var _unit_beam_mesh: ArrayMesh = null
var _impact_dot_mesh: ArrayMesh = null


func _init() -> void:
	_apply_physics_priority()


func _enter_tree() -> void:
	_apply_physics_priority()
	add_to_group(&"laser_relays")
	if _is_ready:
		_bind_collider_metadata()
		_sync_role_groups_and_colliders()


func _ready() -> void:
	node_role = _normalize_role(node_role)
	_apply_physics_priority()
	add_to_group(&"laser_relays")

	_build_node_materials()
	_build_scene_hierarchy()
	_rebuild_visuals_and_colliders()

	if node_role == ROLE_RECEIVER:
		if _explicit_power_override == 1:
			_charge_progress = RECEIVER_CHARGE_SEC
			_grace_timer = RECEIVER_GRACE_SEC
			_unhit_elapsed = 0.0
			_receiver_active = true
		else:
			_charge_progress = 0.0
			_grace_timer = 0.0
			_unhit_elapsed = 0.0
			_receiver_active = false
		_has_unconsumed_laser_hit = false
	else:
		if _explicit_power_override >= 0:
			_emitter_powered = (_explicit_power_override == 1)
		else:
			_emitter_powered = starts_powered
		_receiver_active = false

	_is_ready = true
	set_notify_transform(true)
	_sync_role_groups_and_colliders()
	_sync_jolt_collider_transforms()
	_sync_prism_yoke_transform()
	_update_emitter_visuals()
	_update_receiver_visuals()
	_update_frost_visuals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _is_ready and is_inside_tree():
		_sync_jolt_collider_transforms()


func _exit_tree() -> void:
	_last_beam_segments.clear()
	_hide_all_beam_visuals()
	if is_instance_valid(_pedestal_body):
		if _pedestal_body.has_meta(&"laser_owner"):
			_pedestal_body.remove_meta(&"laser_owner")
		if _pedestal_body.has_meta(&"damage_owner"):
			_pedestal_body.remove_meta(&"damage_owner")
	if is_instance_valid(_interact_area):
		if _interact_area.has_meta(&"laser_owner"):
			_interact_area.remove_meta(&"laser_owner")
		if _interact_area.has_meta(&"damage_owner"):
			_interact_area.remove_meta(&"damage_owner")


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)

	if node_role == ROLE_PRISM:
		_step_prism(dt)
	elif node_role == ROLE_EMITTER:
		trace_beams_step(dt)
	elif node_role == ROLE_RECEIVER:
		_step_receiver(dt)


# ==============================================================================
# Public Puzzle & Combat API
# ==============================================================================

func is_powered() -> bool:
	if node_role == ROLE_RECEIVER:
		return _receiver_active
	return _emitter_powered


func is_active() -> bool:
	if node_role == ROLE_RECEIVER:
		return _receiver_active
	return _emitter_powered


func set_powered(active: bool) -> void:
	_explicit_power_override = 1 if active else 0
	if node_role == ROLE_RECEIVER:
		if active:
			force_instant_charge()
		else:
			_has_unconsumed_laser_hit = false
			_charge_progress = 0.0
			_grace_timer = 0.0
			_unhit_elapsed = RECEIVER_GRACE_SEC + 1.0
			var was_active: bool = _receiver_active
			_receiver_active = false
			_update_receiver_visuals()
			if was_active:
				receiver_state_changed.emit(node_id, false)
	else:
		_emitter_powered = active
		if not active:
			_last_beam_segments.clear()
			_hide_all_beam_visuals()
		_update_emitter_visuals()


func get_laser_node_role() -> StringName:
	return node_role


func rotate_prism_degrees(deg: float = 45.0) -> void:
	if not is_finite(deg):
		return
	_base_yaw_rad = wrapf(_base_yaw_rad + deg_to_rad(deg), -PI, PI)
	_sync_prism_yoke_transform()
	prism_rotated.emit(node_id, get_prism_yaw_degrees())


func is_frozen() -> bool:
	return node_role == ROLE_PRISM and _cryo_freeze_timer > 0.0


func get_prism_yaw_degrees() -> float:
	var opt_b: Basis = get_optical_basis()
	var fwd: Vector3 = -opt_b.z
	if fwd.is_finite() and Vector2(fwd.x, fwd.z).length_squared() > 1e-6:
		return rad_to_deg(atan2(-fwd.x, -fwd.z))
	return rad_to_deg(wrapf(_current_local_yaw_rad, -PI, PI))


func get_last_beam_segments() -> Array[Dictionary]:
	var copy_arr: Array[Dictionary] = []
	for seg: Dictionary in _last_beam_segments:
		copy_arr.append(seg.duplicate())
	return copy_arr


func get_optical_basis() -> Basis:
	var root_b: Basis = _get_safe_root_basis()
	if node_role == ROLE_PRISM:
		var yaw_b := Basis(Vector3.UP, _current_local_yaw_rad)
		var combined: Basis = root_b * yaw_b
		if combined.is_finite() and absf(combined.determinant()) > 1e-6:
			return combined.orthonormalized()
		return yaw_b
	return root_b


func get_beam_port_world_pos() -> Vector3:
	var safe_h: float = _get_safe_beam_height()
	var base_p: Vector3 = global_position if (is_inside_tree() and global_position.is_finite()) else (
		position if position.is_finite() else Vector3.ZERO
	)
	return base_p + Vector3(0.0, safe_h, 0.0)


func get_collider_rids() -> Array[RID]:
	var rids: Array[RID] = []
	if is_instance_valid(_pedestal_body):
		var b_rid: RID = _pedestal_body.get_rid()
		if b_rid.is_valid():
			rids.append(b_rid)
	if is_instance_valid(_interact_area):
		var a_rid: RID = _interact_area.get_rid()
		if a_rid.is_valid():
			rids.append(a_rid)
	return rids


func notify_laser_hit(
	_emitter: Node = null,
	_hit_pos: Vector3 = Vector3.ZERO,
	_beam_dir: Vector3 = Vector3.FORWARD
) -> void:
	if node_role != ROLE_RECEIVER:
		return
	_has_unconsumed_laser_hit = true
	_last_hit_physics_frame = Engine.get_physics_frames()


func force_instant_charge() -> void:
	_charge_progress = RECEIVER_CHARGE_SEC
	_grace_timer = RECEIVER_GRACE_SEC
	_unhit_elapsed = 0.0
	var was_active: bool = _receiver_active
	_receiver_active = true
	_update_receiver_visuals()
	if not was_active:
		receiver_state_changed.emit(node_id, true)


func get_charge_ratio() -> float:
	if _receiver_active:
		return 1.0
	if RECEIVER_CHARGE_SEC <= 1e-6 or not is_finite(_charge_progress):
		return 0.0
	return clampf(_charge_progress / RECEIVER_CHARGE_SEC, 0.0, 1.0)


func interact(_player: Node = null) -> void:
	if node_role != ROLE_PRISM:
		return
	rotate_prism_degrees(45.0)
	_play_click_sfx()


func get_interaction_prompt() -> String:
	if node_role == ROLE_PRISM:
		return INTERACT_PROMPT_PRISM
	return ""


func apply_damage(
	amount: float,
	_hit_pos: Vector3 = Vector3.ZERO,
	source: Node = null,
	damage_type: StringName = &"kinetic",
	_is_wp: bool = false
) -> float:
	if node_role != ROLE_PRISM or not is_finite(amount) or amount <= 0.0:
		return 0.0
	if damage_type == &"cryo":
		apply_cryo(1.0, source)
		return 0.01
	if damage_type == &"kinetic" or damage_type == &"emp" or damage_type == &"railgun":
		_try_shot_rotate_deduped()
		return 0.01
	return 0.0


func apply_emp(duration_sec: float = 3.5, _damage: float = 0.0, _source: Node = null) -> void:
	if node_role != ROLE_PRISM or not is_finite(duration_sec):
		return
	_try_shot_rotate_deduped()


func apply_cryo(stacks: float = 1.0, _source: Node = null) -> void:
	if node_role != ROLE_PRISM or not is_finite(stacks) or stacks <= 0.0:
		return
	_cryo_freeze_timer = CRYO_FREEZE_DURATION_SEC
	_update_frost_visuals()


func apply_quickhack(hack_id: StringName, _hacker: Node = null, _params: Dictionary = {}) -> bool:
	if node_role != ROLE_PRISM:
		return false
	if hack_id == &"hack_short_circuit" or hack_id == &"hack_optic_blind":
		rotate_prism_degrees(45.0)
		return true
	return false


# ==============================================================================
# Multi-Bounce Laser Raycast Tracing (Emitter Role)
# ==============================================================================

func trace_beams_step(dt: float = 1.0 / 120.0) -> void:
	if node_role != ROLE_EMITTER:
		_last_beam_segments.clear()
		_hide_all_beam_visuals()
		return

	var safe_dt: float = clampf(dt, 0.0, 0.1) if is_finite(dt) else 0.0
	if not _emitter_powered or not is_inside_tree():
		_last_beam_segments.clear()
		_hide_all_beam_visuals()
		_update_emitter_visuals()
		return

	var world: World3D = get_world_3d()
	if world == null:
		_last_beam_segments.clear()
		_hide_all_beam_visuals()
		return
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
	if space_state == null:
		_last_beam_segments.clear()
		_hide_all_beam_visuals()
		return

	_update_emitter_visuals()

	var eff_max_bounces: int = clampi(max_bounces, 0, MAX_BOUNCE_CAP)
	var eff_seg_len: float = clampf(
		max_segment_length if is_finite(max_segment_length) else MAX_SEGMENT_LEN_CAP,
		0.5,
		MAX_SEGMENT_LEN_CAP
	)

	var opt_basis: Basis = get_optical_basis()
	var initial_dir: Vector3 = _sanitize_beam_dir(-opt_basis.z, Vector3.FORWARD)
	var initial_origin: Vector3 = get_beam_port_world_pos()
	var initial_exclude: Array[RID] = get_collider_rids()

	var queue: Array[Dictionary] = [
		{
			"origin": initial_origin,
			"dir": initial_dir,
			"depth": 0,
			"exclude": initial_exclude,
		}
	]

	var visited_redirects: Dictionary = {}
	var damaged_targets: Dictionary = {}
	var segments: Array[Dictionary] = []
	var q_head: int = 0

	while q_head < queue.size() and segments.size() < MAX_VISUAL_SEGMENTS:
		var item: Dictionary = queue[q_head]
		q_head += 1

		var seg_origin_var: Variant = item.get("origin", Vector3.ZERO)
		var ray_dir_var: Variant = item.get("dir", Vector3.FORWARD)
		var bounce_depth: int = int(item.get("depth", 0))
		var item_exclude_var: Variant = item.get("exclude", [])

		if not (seg_origin_var is Vector3) or not (ray_dir_var is Vector3):
			continue
		var seg_origin: Vector3 = seg_origin_var as Vector3
		var ray_dir: Vector3 = _sanitize_beam_dir(ray_dir_var as Vector3, Vector3.FORWARD)
		if not seg_origin.is_finite():
			continue

		var seg_exclude: Array[RID] = []
		if item_exclude_var is Array:
			var raw_ex: Array = item_exclude_var as Array
			for ex_entry: Variant in raw_ex:
				if ex_entry is RID:
					var ex_rid: RID = ex_entry as RID
					if ex_rid.is_valid() and not seg_exclude.has(ex_rid):
						seg_exclude.append(ex_rid)

		var seg_end: Vector3 = seg_origin + ray_dir * eff_seg_len
		var final_hit: Dictionary = {}

		for _pt_step: int in range(MAX_PASSTHROUGH_STEPS):
			var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
				seg_origin,
				seg_end,
				LASER_QUERY_MASK,
				seg_exclude,
				false,
				true
			)
			query.hit_from_inside = false
			var hit: Dictionary = space_state.intersect_ray(query)
			if hit.is_empty():
				break

			var collider_var: Variant = hit.get("collider", null)
			var hit_rid_var: Variant = hit.get("rid", RID())
			var hit_rid: RID = hit_rid_var as RID if hit_rid_var is RID else RID()

			if _is_laser_passthrough_collider(collider_var):
				if hit_rid.is_valid() and not seg_exclude.has(hit_rid):
					seg_exclude.append(hit_rid)
					continue
				break

			final_hit = hit
			break

		var did_hit: bool = not final_hit.is_empty()
		var visual_end: Vector3 = seg_end
		var hit_pos: Vector3 = seg_end
		var hit_collider_id: int = 0
		var show_impact_flare: bool = false

		if did_hit:
			var raw_pos: Variant = final_hit.get("position", seg_end)
			if raw_pos is Vector3 and (raw_pos as Vector3).is_finite():
				hit_pos = raw_pos as Vector3
			visual_end = hit_pos
			show_impact_flare = true

			var hit_collider: Variant = final_hit.get("collider", null)
			var final_rid_var: Variant = final_hit.get("rid", RID())
			var final_rid: RID = final_rid_var as RID if final_rid_var is RID else RID()

			if is_instance_valid(hit_collider) and hit_collider is Object:
				hit_collider_id = (hit_collider as Object).get_instance_id()

			var hit_laser: Node = _resolve_laser_puzzle_node(hit_collider)
			if is_instance_valid(hit_laser) and hit_laser != self and hit_laser.has_method(&"get_laser_node_role"):
				var target_role: StringName = StringName(str(hit_laser.call(&"get_laser_node_role")))
				var target_port: Vector3 = hit_pos
				if hit_laser.has_method(&"get_beam_port_world_pos"):
					var raw_port: Variant = hit_laser.call(&"get_beam_port_world_pos")
					if raw_port is Vector3 and (raw_port as Vector3).is_finite():
						target_port = raw_port as Vector3

				if target_role == ROLE_PRISM:
					visual_end = Vector3(target_port.x, hit_pos.y, target_port.z)
					show_impact_flare = false
					if bounce_depth < eff_max_bounces and (segments.size() + 1) < MAX_VISUAL_SEGMENTS:
						var prism_basis: Basis = Basis.IDENTITY
						if hit_laser.has_method(&"get_optical_basis"):
							var raw_b: Variant = hit_laser.call(&"get_optical_basis")
							if raw_b is Basis and (raw_b as Basis).is_finite():
								prism_basis = raw_b as Basis

						var next_exclude: Array[RID] = _extract_rids_from_laser_node(hit_laser, final_rid)
						var primary_dir: Vector3 = _project_flat_xz(-prism_basis.z, ray_dir)
						_try_enqueue_redirect(
							queue,
							visited_redirects,
							hit_laser.get_instance_id(),
							target_port,
							primary_dir,
							bounce_depth + 1,
							next_exclude
						)

						var splitter_flag: bool = bool(hit_laser.get(&"is_beam_splitter"))
						if splitter_flag:
							var split_dir: Vector3 = _project_flat_xz(prism_basis.x, ray_dir.rotated(Vector3.UP, -PI * 0.5))
							_try_enqueue_redirect(
								queue,
								visited_redirects,
								hit_laser.get_instance_id(),
								target_port,
								split_dir,
								bounce_depth + 1,
								next_exclude
							)
				elif target_role == ROLE_RECEIVER:
					visual_end = Vector3(target_port.x, hit_pos.y, target_port.z)
					if hit_laser.has_method(&"notify_laser_hit"):
						hit_laser.call(&"notify_laser_hit", self, hit_pos, ray_dir)
			else:
				var cube_node: Node = _resolve_faraday_cube_node(hit_collider)
				if is_instance_valid(cube_node):
					if cube_node.has_method(&"notify_laser_hit"):
						cube_node.call(&"notify_laser_hit", self, hit_pos, ray_dir)
					var cube_variant: StringName = _get_faraday_cube_variant(cube_node)
					if cube_variant == &"refractor":
						var cube_center: Vector3 = hit_pos
						if cube_node is Node3D and (cube_node as Node3D).global_position.is_finite():
							var cp: Vector3 = (cube_node as Node3D).global_position
							cube_center = Vector3(cp.x, hit_pos.y, cp.z)
						visual_end = cube_center
						show_impact_flare = false
						if bounce_depth < eff_max_bounces and (segments.size() + 1) < MAX_VISUAL_SEGMENTS:
							var refr_dir: Vector3 = _compute_cube_refracted_dir(cube_node, ray_dir)
							var cube_exclude: Array[RID] = _collect_node_collider_rids(cube_node, final_rid)
							var next_cube_origin: Vector3 = cube_center + refr_dir * 0.44
							_try_enqueue_redirect(
								queue,
								visited_redirects,
								cube_node.get_instance_id(),
								next_cube_origin,
								refr_dir,
								bounce_depth + 1,
								cube_exclude
							)
				else:
					_apply_plasma_beam_damage_if_applicable(hit_collider, hit_pos, safe_dt, damaged_targets)

		var seg_len: float = seg_origin.distance_to(visual_end)
		segments.append({
			"from": seg_origin,
			"to": visual_end,
			"start": seg_origin,
			"end": visual_end,
			"direction": ray_dir,
			"length": seg_len if is_finite(seg_len) else 0.0,
			"bounce_depth": bounce_depth,
			"hit": did_hit,
			"impact_flare": show_impact_flare,
			"hit_collider_id": hit_collider_id,
		})

	_last_beam_segments = segments
	_sync_pooled_beam_visuals(segments)


# ==============================================================================
# Prism Oscillation & Receiver Charge State Machines
# ==============================================================================

func _step_prism(dt: float) -> void:
	if _cryo_freeze_timer > 0.0:
		_cryo_freeze_timer = maxf(0.0, _cryo_freeze_timer - dt)
	elif _emitter_powered and is_finite(oscillate_speed_deg) and absf(oscillate_speed_deg) > 1e-4:
		if is_finite(oscillate_arc_deg) and oscillate_arc_deg > 1e-3:
			var half_arc_rad: float = deg_to_rad(oscillate_arc_deg * 0.5)
			var speed_rad: float = deg_to_rad(oscillate_speed_deg)
			var phase_rate: float = speed_rad / maxf(half_arc_rad, 1e-4)
			_oscillate_phase = wrapf(_oscillate_phase + phase_rate * dt, -TAU, TAU)
			_oscillate_offset_rad = half_arc_rad * sin(_oscillate_phase)
		else:
			_oscillate_offset_rad = 0.0
			_base_yaw_rad = wrapf(_base_yaw_rad + deg_to_rad(oscillate_speed_deg) * dt, -PI, PI)

	_sync_prism_yoke_transform()
	_update_frost_visuals()


func _step_receiver(dt: float) -> void:
	if _has_unconsumed_laser_hit:
		_has_unconsumed_laser_hit = false
		_unhit_elapsed = 0.0
		_grace_timer = RECEIVER_GRACE_SEC
		_charge_progress = minf(RECEIVER_CHARGE_SEC, _charge_progress + dt)
		if not _receiver_active and (_charge_progress + 1e-5 >= RECEIVER_CHARGE_SEC):
			_charge_progress = RECEIVER_CHARGE_SEC
			_receiver_active = true
			_update_receiver_visuals()
			receiver_state_changed.emit(node_id, true)
		else:
			_update_receiver_visuals()
	else:
		if _receiver_active:
			_unhit_elapsed += dt
			_grace_timer = maxf(0.0, RECEIVER_GRACE_SEC - _unhit_elapsed)
			if _unhit_elapsed + 1e-5 >= RECEIVER_GRACE_SEC:
				_grace_timer = 0.0
				_charge_progress = 0.0
				_receiver_active = false
				_update_receiver_visuals()
				receiver_state_changed.emit(node_id, false)
			else:
				_update_receiver_visuals()
		elif _charge_progress > 0.0:
			var decay_rate: float = RECEIVER_CHARGE_SEC / maxf(RECEIVER_GRACE_SEC, 1e-4)
			_charge_progress = maxf(0.0, _charge_progress - decay_rate * dt)
			_grace_timer = maxf(0.0, _grace_timer - dt)
			_update_receiver_visuals()


# ==============================================================================
# Raycast Target Resolution & Plasma Damage Helpers
# ==============================================================================

func _is_laser_passthrough_collider(collider_var: Variant) -> bool:
	if not is_instance_valid(collider_var) or not (collider_var is Node):
		return false
	var cur: Node = collider_var as Node
	for _hop: int in range(4):
		if not is_instance_valid(cur):
			break
		if cur.is_in_group(&"phase_field_laser_permeable"):
			return true
		if cur.has_meta(&"laser_passthrough") and bool(cur.get_meta(&"laser_passthrough")):
			return true
		if cur.has_meta(&"damage_owner"):
			var owner_var: Variant = cur.get_meta(&"damage_owner")
			if is_instance_valid(owner_var) and owner_var is Node:
				var owner_node: Node = owner_var as Node
				if owner_node.is_in_group(&"phase_field_laser_permeable"):
					return true
				if owner_node.has_meta(&"laser_passthrough") and bool(owner_node.get_meta(&"laser_passthrough")):
					return true
		cur = cur.get_parent()
	return false


func _resolve_laser_puzzle_node(collider_var: Variant) -> Node:
	if not is_instance_valid(collider_var) or not (collider_var is Node):
		return null
	var cur: Node = collider_var as Node
	for _hop: int in range(4):
		if not is_instance_valid(cur):
			break
		if cur.has_meta(&"laser_owner"):
			var owner_var: Variant = cur.get_meta(&"laser_owner")
			if is_instance_valid(owner_var) and owner_var is Node:
				var owner_node: Node = owner_var as Node
				if owner_node.is_in_group(&"laser_relays") or owner_node.has_method(&"get_laser_node_role"):
					return owner_node
		if cur.is_in_group(&"laser_relays") or cur.has_method(&"get_laser_node_role"):
			return cur
		cur = cur.get_parent()
	return null


func _resolve_faraday_cube_node(collider_var: Variant) -> Node:
	if not is_instance_valid(collider_var) or not (collider_var is Node):
		return null
	var cur: Node = collider_var as Node
	for _hop: int in range(4):
		if not is_instance_valid(cur):
			break
		if cur.is_in_group(&"faraday_cubes"):
			return cur
		if cur.has_meta(&"damage_owner"):
			var owner_var: Variant = cur.get_meta(&"damage_owner")
			if is_instance_valid(owner_var) and owner_var is Node:
				var owner_node: Node = owner_var as Node
				if owner_node.is_in_group(&"faraday_cubes"):
					return owner_node
		cur = cur.get_parent()
	return null


func _get_faraday_cube_variant(cube_node: Node) -> StringName:
	if not is_instance_valid(cube_node):
		return &""
	if cube_node.has_method(&"get_cube_variant"):
		var raw_v: Variant = cube_node.call(&"get_cube_variant")
		return StringName(str(raw_v))
	if "cube_variant" in cube_node:
		return StringName(str(cube_node.get("cube_variant")))
	return &""


func _compute_cube_refracted_dir(cube_node: Node, incoming_dir: Vector3) -> Vector3:
	if is_instance_valid(cube_node) and cube_node.has_method(&"get_refracted_laser_direction"):
		var raw_dir: Variant = cube_node.call(&"get_refracted_laser_direction", incoming_dir)
		if raw_dir is Vector3:
			var v: Vector3 = raw_dir as Vector3
			if v.is_finite() and v.length_squared() > 1e-6:
				return v.normalized()
	if is_instance_valid(cube_node) and cube_node is Node3D:
		var n3: Node3D = cube_node as Node3D
		if n3.global_transform.basis.is_finite():
			return _project_flat_xz(-n3.global_transform.basis.z, incoming_dir)
	return _project_flat_xz(incoming_dir, Vector3.FORWARD)


func _extract_rids_from_laser_node(laser_node: Node, fallback_rid: RID) -> Array[RID]:
	var out_rids: Array[RID] = []
	if fallback_rid.is_valid():
		out_rids.append(fallback_rid)
	if is_instance_valid(laser_node) and laser_node.has_method(&"get_collider_rids"):
		var raw_arr: Variant = laser_node.call(&"get_collider_rids")
		if raw_arr is Array:
			var arr: Array = raw_arr as Array
			for item_v: Variant in arr:
				if item_v is RID:
					var r: RID = item_v as RID
					if r.is_valid() and not out_rids.has(r):
						out_rids.append(r)
	return out_rids


func _collect_node_collider_rids(root_node: Node, fallback_rid: RID) -> Array[RID]:
	var out_rids: Array[RID] = []
	if fallback_rid.is_valid():
		out_rids.append(fallback_rid)
	if not is_instance_valid(root_node):
		return out_rids
	if root_node is CollisionObject3D:
		var root_rid: RID = (root_node as CollisionObject3D).get_rid()
		if root_rid.is_valid() and not out_rids.has(root_rid):
			out_rids.append(root_rid)
	if root_node.has_method(&"get_collider_rids"):
		var raw_arr: Variant = root_node.call(&"get_collider_rids")
		if raw_arr is Array:
			var arr: Array = raw_arr as Array
			for item_v: Variant in arr:
				if item_v is RID:
					var r: RID = item_v as RID
					if r.is_valid() and not out_rids.has(r):
						out_rids.append(r)
	for child: Node in root_node.get_children():
		if not is_instance_valid(child):
			continue
		if child is CollisionObject3D:
			var c_rid: RID = (child as CollisionObject3D).get_rid()
			if c_rid.is_valid() and not out_rids.has(c_rid):
				out_rids.append(c_rid)
		for grand: Node in child.get_children():
			if is_instance_valid(grand) and grand is CollisionObject3D:
				var g_rid: RID = (grand as CollisionObject3D).get_rid()
				if g_rid.is_valid() and not out_rids.has(g_rid):
					out_rids.append(g_rid)
	return out_rids


func _try_enqueue_redirect(
	queue: Array[Dictionary],
	visited_redirects: Dictionary,
	redirect_instance_id: int,
	next_origin: Vector3,
	out_dir: Vector3,
	next_depth: int,
	next_exclude: Array[RID]
) -> void:
	if not next_origin.is_finite() or not out_dir.is_finite() or out_dir.length_squared() <= 1e-6:
		return
	var norm_dir: Vector3 = out_dir.normalized()
	var qx: int = int(roundf(norm_dir.x * 100.0))
	var qz: int = int(roundf(norm_dir.z * 100.0))
	var key: String = "%d:%d:%d" % [redirect_instance_id, qx, qz]
	if visited_redirects.has(key):
		return
	visited_redirects[key] = true
	queue.append({
		"origin": next_origin,
		"dir": norm_dir,
		"depth": next_depth,
		"exclude": next_exclude,
	})


func _apply_plasma_beam_damage_if_applicable(
	collider_var: Variant,
	hit_pos: Vector3,
	dt: float,
	damaged_targets: Dictionary
) -> void:
	if dt <= 0.0 or not is_finite(dt):
		return
	var target: Node = _resolve_combat_target(collider_var)
	if not is_instance_valid(target) or not target.has_method(&"apply_damage"):
		return

	var tid: int = target.get_instance_id()
	if damaged_targets.has(tid):
		return
	damaged_targets[tid] = true

	if target.is_in_group(&"player"):
		target.call(&"apply_damage", PLAYER_BEAM_DPS * dt, hit_pos, self, &"plasma", false)
	elif target.is_in_group(&"enemies"):
		if "PLASMA_SHIELD_MULTIPLIER" in target:
			target.call(&"apply_damage", ENEMY_BEAM_DPS * dt, hit_pos, self, &"plasma", false)
		else:
			var shield_val: float = 0.0
			if "shield" in target:
				var raw_sh: Variant = target.get("shield")
				if raw_sh is float or raw_sh is int:
					var parsed_sh: float = float(raw_sh)
					if is_finite(parsed_sh):
						shield_val = parsed_sh
			var dmg: float = (
				ENEMY_BEAM_DPS * ENEMY_PLASMA_SHIELD_MULT * dt
				if shield_val > 0.0
				else ENEMY_BEAM_DPS * dt
			)
			target.call(&"apply_damage", dmg, hit_pos, self, &"plasma", false)


func _resolve_combat_target(collider_var: Variant) -> Node:
	if not is_instance_valid(collider_var) or not (collider_var is Node):
		return null
	var cur: Node = collider_var as Node
	for _hop: int in range(5):
		if not is_instance_valid(cur):
			break
		if (cur.is_in_group(&"player") or cur.is_in_group(&"enemies")) and cur.has_method(&"apply_damage"):
			return cur
		if cur.has_meta(&"damage_owner"):
			var owner_var: Variant = cur.get_meta(&"damage_owner")
			if is_instance_valid(owner_var) and owner_var is Node:
				var owner_node: Node = owner_var as Node
				if (owner_node.is_in_group(&"player") or owner_node.is_in_group(&"enemies")) and owner_node.has_method(&"apply_damage"):
					return owner_node
		cur = cur.get_parent()
	return null


# ==============================================================================
# Internal Role, Transform & Audio Helpers
# ==============================================================================

func _normalize_role(raw_role: StringName) -> StringName:
	var norm: String = String(raw_role).strip_edges().to_lower()
	if norm == "prism":
		return ROLE_PRISM
	if norm == "receiver":
		return ROLE_RECEIVER
	return ROLE_EMITTER


func _apply_physics_priority() -> void:
	var r: StringName = _normalize_role(node_role)
	if r == ROLE_PRISM:
		process_physics_priority = PRISM_PRIORITY
	elif r == ROLE_RECEIVER:
		process_physics_priority = RECEIVER_PRIORITY
	else:
		process_physics_priority = EMITTER_PRIORITY


func _on_role_changed() -> void:
	_last_beam_segments.clear()
	_hide_all_beam_visuals()

	if node_role == ROLE_RECEIVER:
		if _explicit_power_override != 1:
			_receiver_active = false
			_charge_progress = 0.0
			_grace_timer = 0.0
			_unhit_elapsed = 0.0
		_has_unconsumed_laser_hit = false
	else:
		if _explicit_power_override >= 0:
			_emitter_powered = (_explicit_power_override == 1)
		else:
			_emitter_powered = starts_powered
		_receiver_active = false

	_sync_role_groups_and_colliders()
	_refresh_role_visibility()
	_sync_prism_yoke_transform()
	_update_emitter_visuals()
	_update_receiver_visuals()
	_update_frost_visuals()


func _try_shot_rotate_deduped() -> void:
	var cur_f: int = Engine.get_physics_frames()
	if _last_shot_rotate_frame != cur_f:
		_last_shot_rotate_frame = cur_f
		rotate_prism_degrees(45.0)


func _sync_prism_yoke_transform() -> void:
	var safe_base: float = _base_yaw_rad if is_finite(_base_yaw_rad) else 0.0
	var safe_off: float = _oscillate_offset_rad if is_finite(_oscillate_offset_rad) else 0.0
	_current_local_yaw_rad = wrapf(safe_base + safe_off, -PI, PI)
	if is_instance_valid(_turret_yoke):
		_turret_yoke.position = Vector3(0.0, _get_safe_beam_height(), 0.0)
		_turret_yoke.rotation = Vector3(0.0, _current_local_yaw_rad, 0.0)


func _get_safe_beam_height() -> float:
	if is_finite(beam_height):
		return clampf(beam_height, 0.25, 6.0)
	return 0.55


func _get_safe_root_basis() -> Basis:
	if is_inside_tree():
		var gb: Basis = global_transform.basis
		if gb.is_finite() and absf(gb.determinant()) > 1e-6:
			return gb.orthonormalized()
	var lb: Basis = transform.basis
	if lb.is_finite() and absf(lb.determinant()) > 1e-6:
		return lb.orthonormalized()
	return Basis.IDENTITY


func _sanitize_beam_dir(raw_dir: Vector3, fallback: Vector3) -> Vector3:
	if raw_dir.is_finite() and raw_dir.length_squared() > 1e-6:
		return raw_dir.normalized()
	if fallback.is_finite() and fallback.length_squared() > 1e-6:
		return fallback.normalized()
	return Vector3.FORWARD


func _project_flat_xz(vec: Vector3, fallback: Vector3) -> Vector3:
	if vec.is_finite():
		var flat := Vector3(vec.x, 0.0, vec.z)
		if flat.length_squared() > 1e-6:
			return flat.normalized()
	if fallback.is_finite():
		var flat_fb := Vector3(fallback.x, 0.0, fallback.z)
		if flat_fb.length_squared() > 1e-6:
			return flat_fb.normalized()
	return Vector3.FORWARD


func _play_click_sfx() -> void:
	if not is_inside_tree():
		return
	var audio_node: Node = get_node_or_null("/root/AudioSynthesizer")
	if is_instance_valid(audio_node) and audio_node.has_method(&"play_sfx"):
		var pos: Vector3 = global_position if global_position.is_finite() else Vector3.ZERO
		audio_node.call(&"play_sfx", &"sfx_ui_click", pos, -2.0)


# ==============================================================================
# Procedural Hardware Construction & Visual Updates
# ==============================================================================

func _build_node_materials() -> void:
	_aperture_mat = StandardMaterial3D.new()
	_aperture_mat.vertex_color_use_as_albedo = false
	_aperture_mat.albedo_color = COLOR_APERTURE_ACTIVE
	_aperture_mat.metallic = 0.20
	_aperture_mat.roughness = 0.14
	_aperture_mat.emission_enabled = true
	_aperture_mat.emission = COLOR_APERTURE_ACTIVE
	_aperture_mat.emission_energy_multiplier = 4.2

	_prism_crystal_mat = StandardMaterial3D.new()
	_prism_crystal_mat.vertex_color_use_as_albedo = false
	_prism_crystal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_prism_crystal_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	_prism_crystal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_prism_crystal_mat.albedo_color = Color(0.42, 0.86, 0.96, 0.56)
	_prism_crystal_mat.metallic = 0.16
	_prism_crystal_mat.roughness = 0.06
	_prism_crystal_mat.metallic_specular = 0.85
	_prism_crystal_mat.rim_enabled = true
	_prism_crystal_mat.rim = 0.35
	_prism_crystal_mat.rim_tint = 0.35
	_prism_crystal_mat.emission_enabled = true
	_prism_crystal_mat.emission = Color(0.76, 0.88, 0.98, 1.0)
	_prism_crystal_mat.emission_energy_multiplier = 0.85

	_frost_overlay_mat = StandardMaterial3D.new()
	_frost_overlay_mat.vertex_color_use_as_albedo = false
	_frost_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_frost_overlay_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_frost_overlay_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_frost_overlay_mat.albedo_color = COLOR_FROST_SHELL
	_frost_overlay_mat.metallic = 0.08
	_frost_overlay_mat.roughness = 0.18
	_frost_overlay_mat.emission_enabled = true
	_frost_overlay_mat.emission = Color(0.35, 0.90, 1.0, 1.0)
	_frost_overlay_mat.emission_energy_multiplier = 1.8

	_receiver_ring_mat = StandardMaterial3D.new()
	_receiver_ring_mat.vertex_color_use_as_albedo = false
	_receiver_ring_mat.albedo_color = COLOR_RECEIVER_UNCHARGED
	_receiver_ring_mat.metallic = 0.25
	_receiver_ring_mat.roughness = 0.22
	_receiver_ring_mat.emission_enabled = true
	_receiver_ring_mat.emission = COLOR_RECEIVER_UNCHARGED
	_receiver_ring_mat.emission_energy_multiplier = 0.6

	_beam_core_mat = StandardMaterial3D.new()
	_beam_core_mat.vertex_color_use_as_albedo = false
	_beam_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_beam_core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_core_mat.albedo_color = Color(1.0, 0.86, 0.44, 0.96)

	_beam_halo_mat = StandardMaterial3D.new()
	_beam_halo_mat.vertex_color_use_as_albedo = false
	_beam_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_beam_halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_halo_mat.albedo_color = Color(1.0, 0.46, 0.12, 0.34)

	_impact_dot_mat = StandardMaterial3D.new()
	_impact_dot_mat.vertex_color_use_as_albedo = false
	_impact_dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_impact_dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_impact_dot_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_impact_dot_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_impact_dot_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_impact_dot_mat.albedo_color = Color(1.0, 0.78, 0.28, 0.92)

	# Shared unit-length (y in [-0.5, +0.5]) dual-layer beam mesh for all 20 pooled segments
	var st_core: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(
		st_core,
		Vector3(0.0, -0.5, 0.0),
		0.022,
		0.022,
		1.0,
		8,
		false,
		false
	)
	_unit_beam_mesh = ArchPrimitivesScript.commit_surface(st_core, _beam_core_mat, null, true, 60.0)

	var st_halo: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(
		st_halo,
		Vector3(0.0, -0.5, 0.0),
		0.056,
		0.056,
		1.0,
		8,
		false,
		false
	)
	_unit_beam_mesh = ArchPrimitivesScript.commit_surface(st_halo, _beam_halo_mat, _unit_beam_mesh, true, 60.0)

	var st_dot: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_tapered_prism(
		st_dot,
		Vector3(0.0, 0.0, 0.0),
		Vector2(0.11, 0.11),
		Vector2(0.01, 0.01),
		0.075
	)
	ArchPrimitivesScript.add_tapered_prism(
		st_dot,
		Vector3(0.0, 0.0, 0.0),
		Vector2(0.11, 0.11),
		Vector2(0.01, 0.01),
		0.075,
		Color(0.8, 0.2, 0.0, 0.0),
		Color(1.0, 0.1, 0.0, 0.0),
		1.0,
		Basis(Vector3.RIGHT, PI)
	)
	_impact_dot_mesh = ArchPrimitivesScript.commit_surface(st_dot, _impact_dot_mat, null, false)


func _build_scene_hierarchy() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	# 1. Shared Optical Bench Pedestal
	_optical_pedestal = Node3D.new()
	_optical_pedestal.name = "OpticalPedestal"
	_visual_root.add_child(_optical_pedestal)

	_pedestal_dark_mesh = MeshInstance3D.new()
	_pedestal_dark_mesh.name = "PedestalDarkMesh"
	_optical_pedestal.add_child(_pedestal_dark_mesh)

	_pedestal_bronze_mesh = MeshInstance3D.new()
	_pedestal_bronze_mesh.name = "PedestalBronzeMesh"
	_optical_pedestal.add_child(_pedestal_bronze_mesh)

	# 2. Emitter Rig
	_emitter_rig = Node3D.new()
	_emitter_rig.name = "EmitterHead"
	_visual_root.add_child(_emitter_rig)

	_emitter_body_mesh = MeshInstance3D.new()
	_emitter_body_mesh.name = "EmitterBodyMesh"
	_emitter_rig.add_child(_emitter_body_mesh)

	_emitter_trim_mesh = MeshInstance3D.new()
	_emitter_trim_mesh.name = "EmitterTrimMesh"
	_emitter_rig.add_child(_emitter_trim_mesh)

	_aperture_core = MeshInstance3D.new()
	_aperture_core.name = "ApertureCore"
	_emitter_rig.add_child(_aperture_core)

	_emitter_glow_light = OmniLight3D.new()
	_emitter_glow_light.name = "EmitterGlowLight"
	_emitter_glow_light.shadow_enabled = false
	_emitter_glow_light.omni_range = 2.8
	_emitter_glow_light.light_color = COLOR_APERTURE_ACTIVE
	_emitter_glow_light.light_energy = 1.15
	_emitter_glow_light.position = Vector3(0.0, 0.0, -0.48)
	_emitter_rig.add_child(_emitter_glow_light)

	# 3. Prism Turret Gimbal Yoke
	_turret_yoke = Node3D.new()
	_turret_yoke.name = "TurretYoke"
	_visual_root.add_child(_turret_yoke)

	_yoke_dark_mesh = MeshInstance3D.new()
	_yoke_dark_mesh.name = "YokeDarkMesh"
	_turret_yoke.add_child(_yoke_dark_mesh)

	_yoke_metal_mesh = MeshInstance3D.new()
	_yoke_metal_mesh.name = "YokeMetalMesh"
	_turret_yoke.add_child(_yoke_metal_mesh)

	_prism_optic = MeshInstance3D.new()
	_prism_optic.name = "PrismOptic"
	_turret_yoke.add_child(_prism_optic)

	_splitter_port_mesh = MeshInstance3D.new()
	_splitter_port_mesh.name = "SplitterPortMesh"
	_turret_yoke.add_child(_splitter_port_mesh)

	_frost_crystal_overlay = MeshInstance3D.new()
	_frost_crystal_overlay.name = "FrostCrystalOverlay"
	_turret_yoke.add_child(_frost_crystal_overlay)

	# 4. Receiver Photovoltaic Collector Rig
	_receiver_rig = Node3D.new()
	_receiver_rig.name = "ReceiverHead"
	_visual_root.add_child(_receiver_rig)

	_sensor_frame_mesh = MeshInstance3D.new()
	_sensor_frame_mesh.name = "SensorFrameMesh"
	_receiver_rig.add_child(_sensor_frame_mesh)

	_sensor_socket = MeshInstance3D.new()
	_sensor_socket.name = "SensorSocket"
	_receiver_rig.add_child(_sensor_socket)

	_charge_ring_mesh = MeshInstance3D.new()
	_charge_ring_mesh.name = "ChargeRingMesh"
	_receiver_rig.add_child(_charge_ring_mesh)

	_status_light = OmniLight3D.new()
	_status_light.name = "StatusLight"
	_status_light.shadow_enabled = false
	_status_light.omni_range = 3.4
	_status_light.light_color = COLOR_RECEIVER_UNCHARGED
	_status_light.light_energy = 0.35
	_status_light.position = Vector3(0.0, 0.24, 0.0)
	_receiver_rig.add_child(_status_light)

	# 5. Physics Static Pedestal Collider (0x01 WORLD_STATIC)
	_pedestal_body = StaticBody3D.new()
	_pedestal_body.name = "PedestalBody"
	PhysicsLayersScript.configure_static(_pedestal_body)
	add_child(_pedestal_body)

	_pedestal_cyl_shape = CylinderShape3D.new()
	_pedestal_cyl_shape.radius = PEDESTAL_COLLIDER_RADIUS
	_pedestal_cyl_shape.height = 1.36

	_pedestal_shape = CollisionShape3D.new()
	_pedestal_shape.name = "PedestalShape"
	_pedestal_shape.shape = _pedestal_cyl_shape
	_pedestal_body.add_child(_pedestal_shape)

	# 6. Prism Interaction & Quickhack Area3D (0x80 INTERACT_HACK)
	_interact_area = Area3D.new()
	_interact_area.name = "InteractArea"
	PhysicsLayersScript.configure_interactable(_interact_area)
	add_child(_interact_area)

	_interact_cyl_shape = CylinderShape3D.new()
	_interact_cyl_shape.radius = 0.65
	_interact_cyl_shape.height = 1.50

	_interact_shape = CollisionShape3D.new()
	_interact_shape.name = "InteractShape"
	_interact_shape.shape = _interact_cyl_shape
	_interact_area.add_child(_interact_shape)

	_bind_collider_metadata()

	# 7. Pooled Visual Laser Beam Segments (strictly <= 20)
	_beam_container = Node3D.new()
	_beam_container.name = "BeamContainer"
	add_child(_beam_container)

	_beam_seg_meshes.clear()
	_impact_dot_meshes.clear()
	for i: int in range(MAX_VISUAL_SEGMENTS):
		var seg_mi := MeshInstance3D.new()
		seg_mi.name = "BeamSeg_%d" % i
		seg_mi.mesh = _unit_beam_mesh
		seg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg_mi.visible = false
		_beam_container.add_child(seg_mi)
		_beam_seg_meshes.append(seg_mi)

		var dot_mi := MeshInstance3D.new()
		dot_mi.name = "ImpactDot_%d" % i
		dot_mi.mesh = _impact_dot_mesh
		dot_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot_mi.visible = false
		_beam_container.add_child(dot_mi)
		_impact_dot_meshes.append(dot_mi)

	_build_static_head_meshes()


func _bind_collider_metadata() -> void:
	if is_instance_valid(_pedestal_body):
		_pedestal_body.set_meta(&"laser_owner", self)
		_pedestal_body.set_meta(&"damage_owner", self)
	if is_instance_valid(_interact_area):
		_interact_area.set_meta(&"laser_owner", self)
		_interact_area.set_meta(&"damage_owner", self)


func _sync_jolt_collider_transforms() -> void:
	if not is_inside_tree() or not global_transform.is_finite():
		return
	if is_instance_valid(_pedestal_body) and _pedestal_body.global_transform.is_finite():
		var b_rid: RID = _pedestal_body.get_rid()
		if b_rid.is_valid():
			PhysicsServer3D.body_set_state(
				b_rid,
				PhysicsServer3D.BODY_STATE_TRANSFORM,
				_pedestal_body.global_transform
			)
	if is_instance_valid(_interact_area) and _interact_area.global_transform.is_finite():
		var a_rid: RID = _interact_area.get_rid()
		if a_rid.is_valid():
			PhysicsServer3D.area_set_transform(a_rid, _interact_area.global_transform)


func _sync_role_groups_and_colliders() -> void:
	add_to_group(&"laser_relays")
	var is_prism: bool = (node_role == ROLE_PRISM)

	if is_prism:
		add_to_group(&"interactable")
		add_to_group(&"hackable")
	else:
		if is_in_group(&"interactable"):
			remove_from_group(&"interactable")
		if is_in_group(&"hackable"):
			remove_from_group(&"hackable")

	if is_instance_valid(_pedestal_body):
		PhysicsLayersScript.configure_static(_pedestal_body)
		if is_prism:
			_pedestal_body.add_to_group(&"interactable")
		elif _pedestal_body.is_in_group(&"interactable"):
			_pedestal_body.remove_from_group(&"interactable")

	if is_instance_valid(_interact_area) and is_instance_valid(_interact_shape):
		if is_prism:
			PhysicsLayersScript.configure_interactable(_interact_area)
			_interact_area.monitoring = true
			_interact_area.monitorable = true
			_interact_shape.disabled = false
			_interact_area.add_to_group(&"interactable")
			_interact_area.add_to_group(&"hackable")
		else:
			_interact_area.collision_layer = 0
			_interact_area.collision_mask = 0
			_interact_area.monitoring = false
			_interact_area.monitorable = false
			_interact_shape.disabled = true
			if _interact_area.is_in_group(&"interactable"):
				_interact_area.remove_from_group(&"interactable")
			if _interact_area.is_in_group(&"hackable"):
				_interact_area.remove_from_group(&"hackable")


func _rebuild_visuals_and_colliders() -> void:
	var safe_h: float = _get_safe_beam_height()
	var dark_mat: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()
	var bronze_mat: StandardMaterial3D = MaterialLibraryScript.get_bronze_gold_metal()

	# Rebuild pedestal column scaled cleanly to beam_height (default 0.0..0.78m for 1.05m beam)
	var stage_top_y: float = maxf(0.20, safe_h - 0.27)
	var plinth_h: float = minf(0.11, stage_top_y * 0.35)
	var step_h: float = minf(0.08, stage_top_y * 0.25)
	var shaft_base_y: float = plinth_h + step_h
	var shaft_h: float = maxf(0.04, stage_top_y - shaft_base_y - 0.05)

	var st_ped_dark: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(st_ped_dark, Vector3.ZERO, 0.38, 0.35, plinth_h, 8)
	ArchPrimitivesScript.add_box(st_ped_dark, Vector3(0.0, plinth_h * 0.45, 0.0), Vector3(0.78, plinth_h * 0.75, 0.20))
	ArchPrimitivesScript.add_box(st_ped_dark, Vector3(0.0, plinth_h * 0.45, 0.0), Vector3(0.20, plinth_h * 0.75, 0.78))
	ArchPrimitivesScript.add_cylinder(st_ped_dark, Vector3(0.0, plinth_h, 0.0), 0.30, 0.26, step_h, 12)
	ArchPrimitivesScript.add_cylinder(st_ped_dark, Vector3(0.0, shaft_base_y, 0.0), 0.21, 0.18, shaft_h, 12)
	ArchPrimitivesScript.add_cylinder(st_ped_dark, Vector3(0.0, stage_top_y - 0.05, 0.0), 0.25, 0.24, 0.05, 12)
	if is_instance_valid(_pedestal_dark_mesh):
		_pedestal_dark_mesh.mesh = ArchPrimitivesScript.commit_surface(st_ped_dark, dark_mat, null, true, 36.0)

	var st_ped_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(st_ped_bronze, Vector3(0.0, plinth_h - 0.015, 0.0), 0.365, 0.360, 0.025, 12)
	ArchPrimitivesScript.add_cylinder(
		st_ped_bronze,
		Vector3(0.0, shaft_base_y + shaft_h * 0.50, 0.0),
		0.205,
		0.205,
		0.035,
		12
	)
	ArchPrimitivesScript.add_cylinder(st_ped_bronze, Vector3(0.0, stage_top_y - 0.015, 0.0), 0.255, 0.250, 0.025, 12)
	if is_instance_valid(_pedestal_bronze_mesh):
		_pedestal_bronze_mesh.mesh = ArchPrimitivesScript.commit_surface(st_ped_bronze, bronze_mat, null, true, 42.0)

	# Position optical heads at beam_height
	if is_instance_valid(_emitter_rig):
		_emitter_rig.position = Vector3(0.0, safe_h, 0.0)
	if is_instance_valid(_turret_yoke):
		_turret_yoke.position = Vector3(0.0, safe_h, 0.0)
	if is_instance_valid(_receiver_rig):
		_receiver_rig.position = Vector3(0.0, safe_h, 0.0)

	# Update collider heights so horizontal beams at beam_height always intersect cleanly
	var body_h: float = maxf(1.36, safe_h + 0.30)
	if is_instance_valid(_pedestal_cyl_shape):
		_pedestal_cyl_shape.radius = PEDESTAL_COLLIDER_RADIUS
		_pedestal_cyl_shape.height = body_h
	if is_instance_valid(_pedestal_shape):
		_pedestal_shape.position = Vector3(0.0, body_h * 0.5, 0.0)

	var area_h: float = maxf(1.50, safe_h + 0.45)
	if is_instance_valid(_interact_cyl_shape):
		_interact_cyl_shape.radius = 0.65
		_interact_cyl_shape.height = area_h
	if is_instance_valid(_interact_shape):
		_interact_shape.position = Vector3(0.0, maxf(0.75, safe_h * 0.85), 0.0)

	_refresh_role_visibility()


func _build_static_head_meshes() -> void:
	var dark_mat: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()
	var bronze_mat: StandardMaterial3D = MaterialLibraryScript.get_bronze_gold_metal()
	var neg_z_basis := Basis(Vector3.RIGHT, -PI * 0.5)
	var pos_x_basis := Basis(Vector3(0.0, 0.0, 1.0), -PI * 0.5)

	# --- A. Emitter Head Meshes ---
	var st_em_body: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(st_em_body, Vector3(0.0, -0.27, 0.0), 0.16, 0.19, 0.14, 12)
	ArchPrimitivesScript.add_box(st_em_body, Vector3(0.0, -0.02, 0.05), Vector3(0.30, 0.24, 0.50))
	ArchPrimitivesScript.add_box(st_em_body, Vector3(0.0, 0.12, 0.08), Vector3(0.22, 0.06, 0.38))
	_emitter_body_mesh.mesh = ArchPrimitivesScript.commit_surface(st_em_body, dark_mat, null, true, 36.0)

	var st_em_trim: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(
		st_em_trim,
		Vector3(0.0, 0.0, -0.18),
		0.105,
		0.088,
		0.27,
		14,
		true,
		true,
		Color(0.8, 0.2, 0.0, 0.0),
		Color(1.0, 0.1, 0.0, 0.0),
		neg_z_basis
	)
	for fin_idx: int in range(4):
		var z_off: float = -0.21 - float(fin_idx) * 0.055
		ArchPrimitivesScript.add_cylinder(
			st_em_trim,
			Vector3(0.0, 0.0, z_off),
			0.128,
			0.128,
			0.018,
			14,
			true,
			true,
			Color(0.85, 0.15, 0.0, 0.0),
			Color(1.0, 0.1, 0.0, 0.0),
			neg_z_basis
		)
	_emitter_trim_mesh.mesh = ArchPrimitivesScript.commit_surface(st_em_trim, bronze_mat, null, true, 42.0)

	var st_ap: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(
		st_ap,
		Vector3(0.0, 0.0, -0.445),
		0.068,
		0.058,
		0.028,
		14,
		true,
		true,
		Color(1.0, 0.05, 0.0, 0.0),
		Color(1.0, 0.05, 0.0, 0.0),
		neg_z_basis
	)
	_aperture_core.mesh = ArchPrimitivesScript.commit_surface(st_ap, _aperture_mat, null, true, 48.0)

	# --- B. Prism Gimbal Yoke, Crystal, Splitter Port & Frost Overlay ---
	var st_yk_dark: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(st_yk_dark, Vector3(0.0, -0.27, 0.0), 0.20, 0.22, 0.08, 14)
	ArchPrimitivesScript.add_box(st_yk_dark, Vector3(0.0, -0.17, 0.0), Vector3(0.46, 0.05, 0.18))
	ArchPrimitivesScript.add_box(st_yk_dark, Vector3(-0.205, -0.01, 0.0), Vector3(0.05, 0.30, 0.14))
	ArchPrimitivesScript.add_box(st_yk_dark, Vector3(0.205, -0.01, 0.0), Vector3(0.05, 0.30, 0.14))
	ArchPrimitivesScript.add_box(st_yk_dark, Vector3(0.0, 0.0, 0.18), Vector3(0.24, 0.24, 0.04))
	_yoke_dark_mesh.mesh = ArchPrimitivesScript.commit_surface(st_yk_dark, dark_mat, null, true, 36.0)

	var st_yk_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(st_yk_metal, Vector3(0.0, -0.20, 0.0), 0.225, 0.225, 0.025, 16)
	ArchPrimitivesScript.add_cylinder(
		st_yk_metal,
		Vector3(0.0, 0.0, -0.17),
		0.095,
		0.082,
		0.09,
		14,
		true,
		true,
		Color(0.85, 0.15, 0.0, 0.0),
		Color(1.0, 0.08, 0.0, 0.0),
		neg_z_basis
	)
	ArchPrimitivesScript.add_box(st_yk_metal, Vector3(0.0, 0.15, -0.08), Vector3(0.06, 0.03, 0.18))
	_yoke_metal_mesh.mesh = ArchPrimitivesScript.commit_surface(st_yk_metal, bronze_mat, null, true, 42.0)

	var st_prism: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var bevel_basis := Basis(Vector3.UP, PI * 0.25)
	ArchPrimitivesScript.add_box(
		st_prism,
		Vector3.ZERO,
		Vector3(0.22, 0.26, 0.22),
		Color(0.9, 0.05, 0.0, 0.0),
		Color(1.0, 0.02, 0.0, 0.0),
		1.0,
		bevel_basis
	)
	ArchPrimitivesScript.add_tapered_prism(
		st_prism,
		Vector3(0.0, 0.13, 0.0),
		Vector2(0.22, 0.22),
		Vector2(0.07, 0.07),
		0.075,
		Color(0.95, 0.04, 0.0, 0.0),
		Color(1.0, 0.02, 0.0, 0.0),
		1.0,
		bevel_basis
	)
	ArchPrimitivesScript.add_tapered_prism(
		st_prism,
		Vector3(0.0, -0.13, 0.0),
		Vector2(0.22, 0.22),
		Vector2(0.07, 0.07),
		0.065,
		Color(0.90, 0.05, 0.0, 0.0),
		Color(0.95, 0.04, 0.0, 0.0),
		1.0,
		bevel_basis * Basis(Vector3.RIGHT, PI)
	)
	_prism_optic.mesh = ArchPrimitivesScript.commit_surface(st_prism, _prism_crystal_mat, null, false)

	var st_split: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(
		st_split,
		Vector3(0.16, 0.0, 0.0),
		0.092,
		0.080,
		0.10,
		14,
		true,
		true,
		Color(0.85, 0.15, 0.0, 0.0),
		Color(1.0, 0.08, 0.0, 0.0),
		pos_x_basis
	)
	ArchPrimitivesScript.add_cylinder(
		st_split,
		Vector3(0.0, 0.0, -0.25),
		0.086,
		0.076,
		0.04,
		14,
		true,
		true,
		Color(0.85, 0.15, 0.0, 0.0),
		Color(1.0, 0.08, 0.0, 0.0),
		neg_z_basis
	)
	_splitter_port_mesh.mesh = ArchPrimitivesScript.commit_surface(st_split, bronze_mat, null, true, 42.0)
	_splitter_port_mesh.visible = (node_role == ROLE_PRISM and is_beam_splitter)

	var st_frost: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_tapered_prism(
		st_frost,
		Vector3(0.0, -0.24, 0.0),
		Vector2(0.52, 0.52),
		Vector2(0.32, 0.32),
		0.28,
		Color(0.9, 0.1, 0.0, 0.0),
		Color(1.0, 0.05, 0.0, 0.0),
		1.0,
		Basis(Vector3.UP, 0.35)
	)
	ArchPrimitivesScript.add_tapered_prism(
		st_frost,
		Vector3(0.0, 0.04, 0.0),
		Vector2(0.46, 0.46),
		Vector2(0.10, 0.10),
		0.26,
		Color(0.95, 0.08, 0.0, 0.0),
		Color(1.0, 0.02, 0.0, 0.0),
		1.0,
		Basis(Vector3.UP, 0.95)
	)
	_frost_crystal_overlay.mesh = ArchPrimitivesScript.commit_surface(st_frost, _frost_overlay_mat, null, false)
	_frost_crystal_overlay.visible = false

	# --- C. Receiver Photovoltaic Dish & Charge Ring ---
	var st_rc_frame: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(st_rc_frame, Vector3(0.0, -0.27, 0.0), 0.18, 0.24, 0.14, 14)
	ArchPrimitivesScript.add_cylinder(st_rc_frame, Vector3(0.0, 0.13, 0.0), 0.24, 0.19, 0.08, 14)
	for fin_i: int in range(4):
		var ang: float = float(fin_i) * PI * 0.5 + PI * 0.25
		var fin_b := Basis(Vector3.UP, ang)
		ArchPrimitivesScript.add_box(
			st_rc_frame,
			fin_b * Vector3(0.0, -0.01, 0.20),
			Vector3(0.045, 0.30, 0.07),
			Color(0.75, 0.2, 0.0, 0.0),
			Color(0.95, 0.1, 0.0, 0.0),
			1.0,
			fin_b
		)
	_sensor_frame_mesh.mesh = ArchPrimitivesScript.commit_surface(st_rc_frame, dark_mat, null, true, 36.0)

	var st_rc_sock: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(st_rc_sock, Vector3(0.0, -0.14, 0.0), 0.25, 0.22, 0.04, 16)
	ArchPrimitivesScript.add_cylinder(st_rc_sock, Vector3(0.0, 0.10, 0.0), 0.22, 0.25, 0.04, 16)
	ArchPrimitivesScript.add_cylinder(st_rc_sock, Vector3(0.0, -0.10, 0.0), 0.165, 0.165, 0.20, 16)
	_sensor_socket.mesh = ArchPrimitivesScript.commit_surface(st_rc_sock, bronze_mat, null, true, 42.0)

	var st_rc_ring: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(st_rc_ring, Vector3(0.0, -0.075, 0.0), 0.182, 0.182, 0.15, 16)
	ArchPrimitivesScript.add_cylinder(st_rc_ring, Vector3(0.0, 0.21, 0.0), 0.12, 0.08, 0.055, 14)
	_charge_ring_mesh.mesh = ArchPrimitivesScript.commit_surface(st_rc_ring, _receiver_ring_mat, null, true, 48.0)


func _refresh_role_visibility() -> void:
	if is_instance_valid(_emitter_rig):
		_emitter_rig.visible = (node_role == ROLE_EMITTER)
	if is_instance_valid(_turret_yoke):
		_turret_yoke.visible = (node_role == ROLE_PRISM)
	if is_instance_valid(_splitter_port_mesh):
		_splitter_port_mesh.visible = (node_role == ROLE_PRISM and is_beam_splitter)
	if is_instance_valid(_receiver_rig):
		_receiver_rig.visible = (node_role == ROLE_RECEIVER)


func _update_emitter_visuals() -> void:
	var lit: bool = (node_role == ROLE_EMITTER and _emitter_powered)
	if is_instance_valid(_aperture_mat):
		if lit:
			_aperture_mat.albedo_color = COLOR_APERTURE_ACTIVE
			_aperture_mat.emission_enabled = true
			_aperture_mat.emission = COLOR_APERTURE_ACTIVE
			_aperture_mat.emission_energy_multiplier = 4.2
		else:
			_aperture_mat.albedo_color = COLOR_APERTURE_OFF
			_aperture_mat.emission_enabled = false
			_aperture_mat.emission_energy_multiplier = 0.0
	if is_instance_valid(_emitter_glow_light):
		_emitter_glow_light.visible = lit


func _update_receiver_visuals() -> void:
	var ratio: float = get_charge_ratio()
	var col: Color = COLOR_RECEIVER_UNCHARGED.lerp(COLOR_RECEIVER_CHARGED, ratio)
	var energy: float = lerpf(0.6, 4.0, ratio)
	if is_instance_valid(_receiver_ring_mat):
		_receiver_ring_mat.albedo_color = col
		_receiver_ring_mat.emission_enabled = true
		_receiver_ring_mat.emission = col
		_receiver_ring_mat.emission_energy_multiplier = energy
	if is_instance_valid(_status_light):
		_status_light.visible = (node_role == ROLE_RECEIVER)
		_status_light.light_color = col
		_status_light.light_energy = lerpf(0.35, 1.65, ratio)


func _update_frost_visuals() -> void:
	if is_instance_valid(_frost_crystal_overlay):
		_frost_crystal_overlay.visible = is_frozen()


func _hide_all_beam_visuals() -> void:
	for seg_mi: MeshInstance3D in _beam_seg_meshes:
		if is_instance_valid(seg_mi):
			seg_mi.visible = false
	for dot_mi: MeshInstance3D in _impact_dot_meshes:
		if is_instance_valid(dot_mi):
			dot_mi.visible = false


func _sync_pooled_beam_visuals(segments: Array[Dictionary]) -> void:
	if not is_inside_tree() or not global_transform.is_finite():
		_hide_all_beam_visuals()
		return

	var count: int = mini(segments.size(), MAX_VISUAL_SEGMENTS)
	for i: int in range(MAX_VISUAL_SEGMENTS):
		var seg_mi: MeshInstance3D = _beam_seg_meshes[i] if i < _beam_seg_meshes.size() else null
		var dot_mi: MeshInstance3D = _impact_dot_meshes[i] if i < _impact_dot_meshes.size() else null
		if i >= count:
			if is_instance_valid(seg_mi):
				seg_mi.visible = false
			if is_instance_valid(dot_mi):
				dot_mi.visible = false
			continue

		var seg: Dictionary = segments[i]
		var w_from_var: Variant = seg.get("from", Vector3.ZERO)
		var w_to_var: Variant = seg.get("to", Vector3.ZERO)
		var show_flare: bool = bool(seg.get("impact_flare", false))
		if not (w_from_var is Vector3) or not (w_to_var is Vector3):
			if is_instance_valid(seg_mi):
				seg_mi.visible = false
			if is_instance_valid(dot_mi):
				dot_mi.visible = false
			continue

		var loc_from: Vector3 = to_local(w_from_var as Vector3)
		var loc_to: Vector3 = to_local(w_to_var as Vector3)
		var diff: Vector3 = loc_to - loc_from
		var seg_len: float = diff.length()
		if not loc_from.is_finite() or not loc_to.is_finite() or not is_finite(seg_len) or seg_len <= 1e-4:
			if is_instance_valid(seg_mi):
				seg_mi.visible = false
			if is_instance_valid(dot_mi):
				dot_mi.visible = false
			continue

		if is_instance_valid(seg_mi):
			var y_axis: Vector3 = diff / seg_len
			var ref_up: Vector3 = Vector3.UP if absf(y_axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
			var x_axis: Vector3 = ref_up.cross(y_axis).normalized()
			var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
			if x_axis.is_finite() and z_axis.is_finite():
				seg_mi.transform = Transform3D(
					Basis(x_axis, y_axis * seg_len, z_axis),
					0.5 * (loc_from + loc_to)
				)
				seg_mi.visible = true
			else:
				seg_mi.visible = false

		if is_instance_valid(dot_mi):
			if show_flare:
				dot_mi.position = loc_to
				dot_mi.visible = true
			else:
				dot_mi.visible = false
