extends Area3D
## SafeZone — 20 m safe radius of a captured rest stop (CONTRACT §4 / GDD §2).
## Active while the stop is open or closed (captured). NOT active while raided (robots are retaking it).
## Host: robots (group "enemy"/"enemies") inside take 20 dmg/s (apply_damage(20*dt, &"emp", self)) and are pushed out.
## All peers: players inside get meta in_safe_zone=true + group "in_safe_zone" (Enemies AI should skip them).
## Uses cheap distance scans at 10 Hz (robust even when physics layers of other teams change).

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")

const RADIUS: float = 20.0
const DPS: float = 20.0
const PUSH_SPEED: float = 6.0
const TICK: float = 0.1

var stop: Node = null
var _acc: float = 0.0
var _inside_players: Dictionary = {}  # instance_id -> weakref


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0x0A  # PLAYER_BODY | ENEMIES_NPCS (for other teams' signal use; our logic scans)
	monitoring = false
	monitorable = false
	if get_node_or_null("Shape") == null:
		var cs := CollisionShape3D.new()
		cs.name = "Shape"
		var sp := SphereShape3D.new()
		sp.radius = RADIUS
		cs.shape = sp
		add_child(cs)
	if stop == null:
		stop = get_parent()


func is_active() -> bool:
	if stop == null or not is_instance_valid(stop):
		return false
	var st: StringName = stop.get("state") if "state" in stop else &"occupied"
	return st == &"open" or st == &"closed"


func contains_point(p: Vector3) -> bool:
	var c: Vector3 = global_position
	return Vector2(p.x - c.x, p.z - c.z).length() <= RADIUS and absf(p.y - c.y) < 25.0


func _physics_process(delta: float) -> void:
	_acc += delta
	if _acc < TICK:
		return
	var dt: float = _acc
	_acc = 0.0
	var active: bool = is_active()
	_update_players(active)
	if active and multiplayer.is_server():
		_hurt_enemies(dt)


func _update_players(active: bool) -> void:
	var still: Dictionary = {}
	for p: Node in RestStopGeo.players(self):
		var p3: Node3D = p as Node3D
		if active and contains_point(p3.global_position):
			still[p3.get_instance_id()] = weakref(p3)
			p3.set_meta(&"in_safe_zone", true)
			p3.set_meta(&"safe_zone_stop", stop.get("stop_id") if stop != null and "stop_id" in stop else &"")
			if not p3.is_in_group(&"in_safe_zone"):
				p3.add_to_group(&"in_safe_zone")
	for id: int in _inside_players.keys():
		if still.has(id):
			continue
		var wr: WeakRef = _inside_players[id]
		var gone: Node = wr.get_ref() as Node
		if gone != null and is_instance_valid(gone):
			# Only clear if no other safe zone claims it this tick.
			var claim: Variant = gone.get_meta(&"safe_zone_stop", &"")
			var mine: Variant = stop.get("stop_id") if stop != null and "stop_id" in stop else &""
			if claim == mine:
				gone.set_meta(&"in_safe_zone", false)
				gone.set_meta(&"safe_zone_stop", &"")
				if gone.is_in_group(&"in_safe_zone"):
					gone.remove_from_group(&"in_safe_zone")
	_inside_players = still


func _hurt_enemies(dt: float) -> void:
	var seen: Dictionary = {}
	for grp: StringName in [&"enemy", &"enemies"]:
		for e: Node in get_tree().get_nodes_in_group(grp):
			if not (e is Node3D) or seen.has(e.get_instance_id()):
				continue
			seen[e.get_instance_id()] = true
			var e3: Node3D = e as Node3D
			if not contains_point(e3.global_position):
				continue
			if e3.has_method(&"apply_damage"):
				e3.call(&"apply_damage", DPS * dt, &"emp", self)
			elif e3.has_method(&"take_damage"):
				e3.call(&"take_damage", DPS * dt)
			_push_out(e3, dt)


func _push_out(e: Node3D, dt: float) -> void:
	var c: Vector3 = global_position
	var d := Vector3(e.global_position.x - c.x, 0.0, e.global_position.z - c.z)
	if d.length_squared() < 0.01:
		d = Vector3(1, 0, 0)
	var dir: Vector3 = d.normalized()
	if e.has_method(&"apply_knockback"):
		e.call(&"apply_knockback", dir * PUSH_SPEED)
		return
	if e is CharacterBody3D:
		var cb: CharacterBody3D = e
		var v: Vector3 = cb.velocity
		if v.dot(dir) < PUSH_SPEED:
			cb.velocity = Vector3(dir.x * PUSH_SPEED, v.y, dir.z * PUSH_SPEED)
	elif e is RigidBody3D:
		(e as RigidBody3D).apply_central_impulse(dir * PUSH_SPEED * (e as RigidBody3D).mass * dt)
		return
	# Fallback positional nudge (AI may overwrite velocity every frame) — only if no wall is in the way (#22).
	var step: Vector3 = dir * PUSH_SPEED * dt
	var from: Vector3 = e.global_position + Vector3(0, 0.8, 0)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if is_inside_tree() else null
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * (step.length() + 0.5), 1)
		var ex: Array[RID] = [get_rid()]
		if e is CollisionObject3D:
			ex.append((e as CollisionObject3D).get_rid())
		q.exclude = ex
		if not space.intersect_ray(q).is_empty():
			return
	e.global_position += step
