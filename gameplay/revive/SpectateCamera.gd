extends Camera3D
## Spectator chase camera for a DEAD local player (BOILER DOWN co-op).
##
## start(owner) makes it current and picks a living teammate; LMB / fire_primary / jump -> next,
## RMB / fire_secondary -> previous. Over-the-shoulder chase with exponential damping, mouse orbit
## while the mouse is captured, and a spring-arm ray against WORLD_STATIC (layer 1) so it never
## clips into walls. With no teammates left it drifts slowly above the owner's own position.

signal target_changed(target: Node3D)

const LIFE_ALIVE := 0
const LIFE_DOWNED := 1
const LIFE_DEAD := 2
const WORLD_STATIC_MASK := 1

const CHASE_DIST := 3.2
const CHASE_UP := 1.0
const ANCHOR_H := 1.45
const SHOULDER := 0.45
const DEFAULT_PITCH := -0.17
const POS_DAMP := 10.0
const YAW_DAMP := 6.0
const MOUSE_SENS := 0.0035
const WALL_PAD := 0.25
const ORBIT_DIST := 7.0
const ORBIT_PITCH := -0.75
const ORBIT_DRIFT := 0.18

var _owner_player: Node3D
var _target: Node3D
var _active := false
var _orbit_yaw := 0.0
var _orbit_pitch := DEFAULT_PITCH
var _cur_yaw := 0.0
var _drift_yaw := 0.0
var _last_anchor := Vector3.ZERO
var _snap := true
var _query: PhysicsRayQueryParameters3D
var _exclude: Array[RID] = []


func _ready() -> void:
	# The camera lives under the player node but must not inherit its transform.
	top_level = true
	set_process(_active)


func start(owner_player: Node3D) -> void:
	_owner_player = owner_player
	_active = true
	_orbit_yaw = 0.0
	_orbit_pitch = DEFAULT_PITCH
	_snap = true
	if is_instance_valid(owner_player):
		_last_anchor = owner_player.global_position + Vector3(0, ANCHOR_H, 0)
		_cur_yaw = _yaw_of(owner_player)
		_drift_yaw = _cur_yaw
	if is_inside_tree():
		make_current()
	_set_target(_pick_best())
	set_process(true)
	if is_inside_tree():
		_update_camera(1.0)


func stop() -> void:
	_active = false
	set_process(false)
	if is_inside_tree() and current:
		clear_current(false)


func is_active() -> bool:
	return _active


func get_target() -> Node3D:
	if _target != null and not is_instance_valid(_target):
		_target = null
	return _target


func get_target_name() -> String:
	var t := get_target()
	if t == null:
		return ""
	var n: Variant = t.get("display_name")
	if n == null or str(n) == "":
		return String(t.name)
	return str(n)


func cycle(dir: int) -> void:
	var list := _candidates()
	if list.is_empty():
		_set_target(null)
		return
	var step := 1 if dir >= 0 else -1
	var idx := list.find(get_target())
	if idx < 0:
		idx = 0 if step > 0 else list.size() - 1
	else:
		idx = posmod(idx + step, list.size())
	_set_target(list[idx])


# ------------------------------------------------------------------------------------------

func _set_target(t: Node3D) -> void:
	var prev := get_target()
	_target = t
	_exclude.clear()
	for n in [t, _owner_player]:
		if is_instance_valid(n) and n is CollisionObject3D:
			_exclude.append((n as CollisionObject3D).get_rid())
	if _query != null:
		_query.exclude = _exclude
	if t != null:
		_orbit_yaw = 0.0
	if prev != t:
		target_changed.emit(t)


static func _life_of(n: Node) -> int:
	var v: Variant = n.get("life_state")
	if v == null and n.has_meta(&"life_state"):
		v = n.get_meta(&"life_state")
	if v == null:
		return LIFE_ALIVE
	return int(v)


static func _yaw_of(n: Node3D) -> float:
	var v: Variant = n.get("net_yaw")
	if v is float or v is int:
		return float(v)
	return n.global_rotation.y


func _valid_candidate(n: Node) -> bool:
	return is_instance_valid(n) and n is Node3D and n != _owner_player and not n.is_queued_for_deletion() \
		and n.is_inside_tree() and _life_of(n) != LIFE_DEAD


## Non-dead teammates (excluding the owner), sorted by name for a stable cycle order.
func _candidates() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_inside_tree():
		return out
	for n in get_tree().get_nodes_in_group(&"player"):
		if _valid_candidate(n):
			out.append(n as Node3D)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	return out


func _pick_best() -> Node3D:
	var downed: Node3D = null
	for n in _candidates():
		if _life_of(n) == LIFE_ALIVE:
			return n
		if downed == null:
			downed = n
	return downed


func _process(delta: float) -> void:
	if not _active:
		return
	var t := get_target()
	if t == null or not _valid_candidate(t):
		# Target freed / died / left: jump to the best remaining teammate (or orbit the owner).
		var best := _pick_best()
		if best != t or (t != null and best == null):
			_set_target(best)
	_update_camera(delta)


func _update_camera(delta: float) -> void:
	if not is_inside_tree():
		return
	var t := get_target()
	var anchor: Vector3
	var yaw: float
	var pitch: float
	var dist: float
	var shoulder := 0.0
	if t != null:
		anchor = t.global_position + Vector3(0, ANCHOR_H, 0)
		var ty := _yaw_of(t)
		if _snap:
			_cur_yaw = ty
		else:
			_cur_yaw = lerp_angle(_cur_yaw, ty, 1.0 - exp(-YAW_DAMP * delta))
		yaw = _cur_yaw + _orbit_yaw
		pitch = _orbit_pitch
		dist = CHASE_DIST
		shoulder = SHOULDER
	else:
		if is_instance_valid(_owner_player):
			_last_anchor = _owner_player.global_position + Vector3(0, ANCHOR_H, 0)
		anchor = _last_anchor
		_drift_yaw += ORBIT_DRIFT * delta
		yaw = _drift_yaw + _orbit_yaw
		pitch = clampf(ORBIT_PITCH + (_orbit_pitch - DEFAULT_PITCH), -1.3, -0.2)
		dist = ORBIT_DIST
	var basis_aim := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	# CHASE_UP: lift the pivot so the camera sits ~1 m above the target's chest.
	var pivot := anchor + Vector3(0, CHASE_UP * 0.4 if t != null else 0.0, 0) + basis_aim.x * shoulder
	var back := basis_aim.z
	var desired := pivot + back * dist
	desired = _spring_arm(anchor, desired)
	if _snap:
		global_position = desired
		_snap = false
	else:
		global_position = global_position.lerp(desired, 1.0 - exp(-POS_DAMP * delta))
	var look_at_pt := pivot - back * 4.0
	if global_position.distance_squared_to(look_at_pt) > 0.0001:
		look_at(look_at_pt, Vector3.UP)


func _spring_arm(from: Vector3, to: Vector3) -> Vector3:
	var world := get_world_3d()
	if world == null:
		return to
	var space := world.direct_space_state
	if space == null:
		return to
	if _query == null:
		_query = PhysicsRayQueryParameters3D.new()
		_query.collision_mask = WORLD_STATIC_MASK
		_query.collide_with_areas = false
		_query.exclude = _exclude
	_query.from = from
	_query.to = to
	var hit := space.intersect_ray(_query)
	if hit.is_empty():
		return to
	var hp: Vector3 = hit["position"]
	var dir := to - from
	var dlen := dir.length()
	if dlen < 0.001:
		return to
	var d := maxf(0.2, from.distance_to(hp) - WALL_PAD)
	return from + dir / dlen * d


func _unhandled_input(event: InputEvent) -> void:
	if not _active or not current:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mm := event as InputEventMouseMotion
			_orbit_yaw -= mm.relative.x * MOUSE_SENS
			_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * MOUSE_SENS, -1.2, 0.5)
		return
	var dir := 0
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				dir = 1
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				dir = -1
	if dir == 0:
		if _action_pressed(event, &"fire_primary") or _action_pressed(event, &"jump"):
			dir = 1
		elif _action_pressed(event, &"fire_secondary"):
			dir = -1
	if dir != 0:
		cycle(dir)
		get_viewport().set_input_as_handled()


static func _action_pressed(event: InputEvent, action: StringName) -> bool:
	return InputMap.has_action(action) and event.is_action_pressed(action, false)
