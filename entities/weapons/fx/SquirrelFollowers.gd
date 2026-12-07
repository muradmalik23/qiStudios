extends Node3D
## SquirrelFollowers (owner: weapons worker G). Cosmetic for the `squirrels_foot` mod (effects.squirrel_followers).
## 1-2 tiny procedural squirrels that hop after / circle the owner's feet in world space.
## Local visual only: no collision, no gameplay, no networking. Frees itself when the owner leaves the tree.
## Create through WeaponFX.squirrel_followers(owner, count) / WeaponFX.clear_squirrel_followers(owner).

const META_KEY: StringName = &"_fx_squirrel_followers"

var owner_id: int = 0
var squirrels: Array = []     # Array of Dictionary {root, body, tail, phase, pos, yaw, hop, radius, speed}
var _ground_y: float = 0.0
var _ground_timer: float = 0.0
var _t: float = 0.0

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}


func setup(target: Node3D, count: int) -> void:
	owner_id = target.get_instance_id()
	top_level = true
	name = "SquirrelFollowers_%d" % owner_id
	_ground_y = target.global_position.y
	set_count(count)


func set_count(count: int) -> void:
	count = clampi(count, 1, 2)
	while squirrels.size() > count:
		var s: Dictionary = squirrels.pop_back()
		(s["root"] as Node3D).queue_free()
	var target: Node3D = _target()
	var base: Vector3 = target.global_position if target != null else global_position
	while squirrels.size() < count:
		var i: int = squirrels.size()
		var root := _build_squirrel(i)
		add_child(root)
		var ph: float = PI * float(i) + randf() * 0.6
		var start: Vector3 = base + Vector3(cos(ph), 0.0, sin(ph)) * 1.0
		start.y = _ground_y
		root.global_position = start
		squirrels.append({"root": root, "body": root.get_node(^"Body"), "tail": root.get_node(^"Body/Tail"),
			"phase": ph, "pos": start, "yaw": 0.0, "hop": randf(), "radius": 0.8 + 0.25 * i,
			"speed": 0.55 + 0.2 * i, "pause": 0.0})


func _target() -> Node3D:
	if owner_id == 0:
		return null
	var o: Variant = instance_from_id(owner_id)
	if o == null or not is_instance_valid(o) or not (o is Node3D):
		return null
	var n: Node3D = o as Node3D
	if not n.is_inside_tree() or n.is_queued_for_deletion():
		return null
	return n


func _process(delta: float) -> void:
	var target: Node3D = _target()
	if target == null:
		queue_free()
		return
	delta = minf(delta, 0.1)
	_t += delta
	var feet: Vector3 = target.global_position
	_ground_timer -= delta
	if _ground_timer <= 0.0:
		_ground_timer = 0.25
		_ground_y = _probe_ground(feet)
	for s: Dictionary in squirrels:
		_step(s, feet, delta)


func _probe_ground(feet: Vector3) -> float:
	var w: World3D = get_world_3d()
	if w == null or w.direct_space_state == null:
		return feet.y
	var q := PhysicsRayQueryParameters3D.create(feet + Vector3(0, 0.6, 0), feet + Vector3(0, -3.0, 0))
	var t: Node = _target()
	if t is CollisionObject3D:
		q.exclude = [(t as CollisionObject3D).get_rid()]
	var hit: Dictionary = w.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return feet.y
	return (hit["position"] as Vector3).y


func _step(s: Dictionary, feet: Vector3, delta: float) -> void:
	var root: Node3D = s["root"]
	var body: Node3D = s["body"]
	var tail: Node3D = s["tail"]
	# Orbit point around the owner's feet; the squirrel scampers toward it in little hops.
	s["phase"] = float(s["phase"]) + delta * float(s["speed"])
	var ph: float = s["phase"]
	var r: float = float(s["radius"]) + 0.15 * sin(ph * 2.3)
	var goal: Vector3 = Vector3(feet.x + cos(ph) * r, _ground_y, feet.z + sin(ph) * r)
	var pos: Vector3 = s["pos"]
	var to: Vector3 = goal - pos
	to.y = 0.0
	var dist: float = to.length()
	if dist > 12.0:
		pos = goal   # owner teleported / respawned
		to = Vector3.ZERO
		dist = 0.0
	var moving: bool = dist > 0.08
	var spd: float = clampf(dist * 3.0, 0.0, 6.5)
	if moving:
		pos += to / maxf(dist, 1e-4) * minf(spd * delta, dist)
		var want: float = atan2(-to.x, -to.z)
		s["yaw"] = lerp_angle(float(s["yaw"]), want, clampf(delta * 12.0, 0.0, 1.0))
	pos.y = lerpf(pos.y, _ground_y, clampf(delta * 10.0, 0.0, 1.0))
	s["pos"] = pos
	# Hop cycle while moving; sit up + tail twitch while idle.
	var hop: float = float(s["hop"]) + delta * (7.5 if moving else 0.0)
	s["hop"] = hop
	var lift: float = absf(sin(hop * PI)) * (0.09 if moving else 0.0) * clampf(spd, 0.3, 1.0)
	root.global_position = pos + Vector3(0, lift, 0)
	root.rotation = Vector3(0.0, float(s["yaw"]), 0.0)
	var sit: float = 0.0 if moving else 0.45 + 0.1 * sin(_t * 1.7 + ph)
	body.rotation.x = lerpf(body.rotation.x, sit + (sin(hop * TAU) * 0.18 if moving else 0.0), clampf(delta * 10.0, 0.0, 1.0))
	tail.rotation.x = 0.25 * sin(_t * (9.0 if moving else 3.0) + ph) - 0.1
	tail.rotation.z = 0.15 * sin(_t * 2.1 + ph * 3.0)


# --- procedural mesh ----------------------------------------------------------------------------
static func _mat(key: StringName, c: Color, rough: float = 0.9) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	_mats[key] = m
	return m


static func _sphere(r: float) -> SphereMesh:
	var key: StringName = StringName("sph_%d" % int(r * 1000.0))
	if _meshes.has(key):
		return _meshes[key]
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 12
	m.rings = 6
	_meshes[key] = m
	return m


static func _ear() -> CylinderMesh:
	if _meshes.has(&"ear"):
		return _meshes[&"ear"]
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	m.bottom_radius = 0.012
	m.height = 0.03
	m.radial_segments = 6
	m.rings = 1
	_meshes[&"ear"] = m
	return m


static func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi


static func _build_squirrel(variant: int) -> Node3D:
	var fur: StandardMaterial3D = _mat(StringName("fur_%d" % variant), Color(0.55, 0.32, 0.16) if variant == 0 else Color(0.45, 0.4, 0.36))
	var belly: StandardMaterial3D = _mat(&"belly", Color(0.86, 0.74, 0.58))
	var tailm: StandardMaterial3D = _mat(StringName("tail_%d" % variant), Color(0.66, 0.42, 0.22) if variant == 0 else Color(0.58, 0.53, 0.48))
	var eye: StandardMaterial3D = _mat(&"eye", Color(0.03, 0.02, 0.02), 0.2)
	var root := Node3D.new()
	root.name = "Squirrel%d" % variant
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	# Squirrel faces -Z; ~0.3 m nose to tail tip, pivot at the hind feet.
	_part(body, _sphere(0.06), fur, Vector3(0, 0.06, -0.02), Vector3(0.85, 0.85, 1.35))
	_part(body, _sphere(0.045), belly, Vector3(0, 0.05, -0.05), Vector3(0.8, 0.8, 1.2))
	_part(body, _sphere(0.04), fur, Vector3(0, 0.11, -0.1), Vector3(0.95, 0.9, 1.1))
	_part(body, _sphere(0.012), belly, Vector3(0, 0.1, -0.142))
	_part(body, _sphere(0.0075), eye, Vector3(0.022, 0.122, -0.128))
	_part(body, _sphere(0.0075), eye, Vector3(-0.022, 0.122, -0.128))
	_part(body, _ear(), fur, Vector3(0.018, 0.155, -0.095))
	_part(body, _ear(), fur, Vector3(-0.018, 0.155, -0.095))
	_part(body, _sphere(0.016), fur, Vector3(0.03, 0.015, 0.03), Vector3(1, 0.7, 1.6))
	_part(body, _sphere(0.016), fur, Vector3(-0.03, 0.015, 0.03), Vector3(1, 0.7, 1.6))
	_part(body, _sphere(0.012), fur, Vector3(0.02, 0.02, -0.08))
	_part(body, _sphere(0.012), fur, Vector3(-0.02, 0.02, -0.08))
	var tail := Node3D.new()
	tail.name = "Tail"
	tail.position = Vector3(0, 0.06, 0.06)
	body.add_child(tail)
	_part(tail, _sphere(0.032), tailm, Vector3(0, 0.0, 0.04))
	_part(tail, _sphere(0.042), tailm, Vector3(0, 0.06, 0.08))
	_part(tail, _sphere(0.05), tailm, Vector3(0, 0.13, 0.075))
	_part(tail, _sphere(0.045), tailm, Vector3(0, 0.19, 0.04))
	return root
