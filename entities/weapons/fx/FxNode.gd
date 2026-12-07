extends Node3D
## FxNode: self-freeing, capped container for one WeaponFX effect (owner: weapons worker G).
## WeaponFX builds the visuals as children, then declares "tracks" (property / shader-instance-param
## animations over normalized life t = age / life). The node frees itself when age >= life.
## Global caps: oldest transient FX are evicted past MAX_LIVE; decals have their own cap; lights are capped.
## No class_name (team rule). Usage: const FxNode := preload("res://entities/weapons/fx/FxNode.gd")

const MAX_LIVE: int = 260
const MAX_DECALS: int = 48
const MAX_LIGHTS: int = 14

const K_PARAM: int = 0     # GeometryInstance3D.set_instance_shader_parameter(name, v)
const K_PROP: int = 1      # node.set(name, v)

static var live_fx: Array = []
static var live_decals: Array = []
static var live_lights: int = 0
static var total_spawned: int = 0
static var total_freed: int = 0

var life: float = 0.5
var age: float = 0.0
var category: StringName = &"fx"
var tracks: Array = []
## Lightning arcs owned by this node: [{mesh: ImmediateMesh, mat, from, to (local), jag, interval, timer, branches, rng}]
var arcs: Array = []
var follow_target: Node3D = null
var follow_id: int = 0
var follow_offset: Vector3 = Vector3.ZERO
var has_light: bool = false
var _registered: bool = false


static func live_count() -> int:
	_prune()
	return live_fx.size() + live_decals.size()


static func lights_available() -> bool:
	return live_lights < MAX_LIGHTS


static func _prune() -> void:
	for list: Array in [live_fx, live_decals]:
		for i: int in range(list.size() - 1, -1, -1):
			if not is_instance_valid(list[i]):
				list.remove_at(i)


static func clear_all() -> void:
	_prune()
	for list: Array in [live_fx, live_decals]:
		for n: Variant in list.duplicate():
			if is_instance_valid(n):
				(n as Node).queue_free()


func _enter_tree() -> void:
	if _registered:
		return
	_registered = true
	total_spawned += 1
	if has_light:
		live_lights += 1
	var is_decal: bool = category == &"decal"
	var list: Array = live_decals if is_decal else live_fx
	list.append(self)
	var cap: int = MAX_DECALS if is_decal else MAX_LIVE
	var guard: int = 0
	while list.size() > cap and guard < 64:
		guard += 1
		var old: Variant = list.pop_front()
		if is_instance_valid(old) and old != self:
			(old as Node).queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _registered:
		_registered = false
		total_freed += 1
		if has_light:
			live_lights = maxi(0, live_lights - 1)
		live_fx.erase(self)
		live_decals.erase(self)


## Animate `node`'s property (or shader instance param when kind == K_PARAM) from a to b over t in [t0, t1].
## curve uses Godot's ease(): 1 = linear, >1 ease-in, 0..1 ease-out, <0 in-out.
## rep > 0 loops the track rep times over [t0, t1] (pulses). A later track on the same node+property
## only takes over once t >= its t0 (so tracks can be chained: pop-in, then settle, then fade).
func add_track(node: Object, prop: StringName, a: Variant, b: Variant, t0: float = 0.0, t1: float = 1.0, curve: float = 1.0, kind: int = K_PROP, rep: float = 0.0) -> void:
	if node == null:
		return
	var late: bool = false
	for tr: Dictionary in tracks:
		if tr["n"] == node and tr["p"] == prop:
			late = true
			break
	tracks.append({"n": node, "p": prop, "np": NodePath(String(prop)), "a": a, "b": b, "t0": t0, "t1": t1, "c": curve, "k": kind, "rep": rep, "late": late})


func add_param(geo: Object, param: StringName, a: Variant, b: Variant, t0: float = 0.0, t1: float = 1.0, curve: float = 1.0, rep: float = 0.0) -> void:
	add_track(geo, param, a, b, t0, t1, curve, K_PARAM, rep)


func _ready() -> void:
	_apply(0.0)


func _process(delta: float) -> void:
	age += delta
	var t: float = 1.0
	if life > 0.0:
		t = clampf(age / life, 0.0, 1.0)
	if follow_id != 0:
		var ft: Variant = instance_from_id(follow_id)
		if ft == null or not is_instance_valid(ft) or not (ft as Node3D).is_inside_tree() or (ft as Node).is_queued_for_deletion():
			follow_id = 0
			follow_target = null
			queue_free()
			return
		global_position = (ft as Node3D).global_position + follow_offset
	_apply(t)
	if not arcs.is_empty():
		for a: Dictionary in arcs:
			a["timer"] = float(a.get("timer", 0.0)) - delta
			if float(a["timer"]) <= 0.0:
				a["timer"] = float(a.get("interval", 0.035))
				rebuild_arc(a)
	if age >= life:
		queue_free()


func _apply(t: float) -> void:
	for tr: Dictionary in tracks:
		var n: Object = tr["n"]
		if n == null or not is_instance_valid(n):
			continue
		var t0: float = tr["t0"]
		if tr["late"] and t < t0:
			continue
		var t1: float = tr["t1"]
		var tt: float = clampf((t - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
		var rep: float = tr["rep"]
		if rep > 0.0 and tt < 1.0:
			tt = fposmod(tt * rep, 1.0)
		var c: float = tr["c"]
		if c != 1.0:
			tt = ease(tt, c)
		var v: Variant = lerp(tr["a"], tr["b"], tt)
		if int(tr["k"]) == K_PARAM:
			(n as GeometryInstance3D).set_instance_shader_parameter(tr["p"], v)
		else:
			n.set_indexed(tr["np"], v)


## Restart the effect's clock (used when an effect is refreshed instead of stacked, e.g. reveal markers).
func restart(new_life: float) -> void:
	age = 0.0
	life = maxf(new_life, 0.01)


# --- Lightning arcs -----------------------------------------------------------------------------
func rebuild_arc(a: Dictionary) -> void:
	var mesh: ImmediateMesh = a.get("mesh")
	if mesh == null:
		return
	var rng: RandomNumberGenerator = a.get("rng")
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
		a["rng"] = rng
	var mat: Material = a.get("mat")
	var p_from: Vector3 = a.get("from", Vector3.ZERO)
	var p_to: Vector3 = a.get("to", Vector3.FORWARD)
	var jag: float = a.get("jag", 0.25)
	mesh.clear_surfaces()
	var main_pts: PackedVector3Array = jag_points(p_from, p_to, jag, rng)
	_strip(mesh, mat, main_pts, 1.0, 1.0)
	var nb: int = int(a.get("branches", 2))
	var length: float = p_from.distance_to(p_to)
	for i: int in range(nb):
		if main_pts.size() < 4 or length < 0.6:
			break
		var idx: int = rng.randi_range(1, main_pts.size() - 3)
		var p0: Vector3 = main_pts[idx]
		var dir: Vector3 = (p_to - p_from).normalized()
		var side: Vector3 = _perp(dir).rotated(dir, rng.randf() * TAU)
		var blen: float = length * rng.randf_range(0.10, 0.26)
		var p1: Vector3 = p0 + (dir * 0.55 + side * 0.85).normalized() * blen
		_strip(mesh, mat, jag_points(p0, p1, jag * 0.9, rng), 0.6, 0.45)


static func _perp(dir: Vector3) -> Vector3:
	var up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	return dir.cross(up).normalized()


## Midpoint-displacement lightning polyline from a to b.
static func jag_points(a: Vector3, b: Vector3, jag: float, rng: RandomNumberGenerator) -> PackedVector3Array:
	var pts: PackedVector3Array = PackedVector3Array([a, b])
	var length: float = a.distance_to(b)
	if length < 0.001:
		return pts
	var dir: Vector3 = (b - a) / length
	var u: Vector3 = _perp(dir)
	var v: Vector3 = dir.cross(u).normalized()
	var amp: float = jag * clampf(length, 0.4, 14.0) * 0.38
	var levels: int = clampi(int(ceil(log(maxf(length, 0.01) / 0.22) / log(2.0))), 2, 6)
	for lvl: int in range(levels):
		var out: PackedVector3Array = PackedVector3Array()
		for i: int in range(pts.size() - 1):
			var p: Vector3 = pts[i]
			var q: Vector3 = pts[i + 1]
			out.append(p)
			var m: Vector3 = (p + q) * 0.5
			var ang: float = rng.randf() * TAU
			m += (u * cos(ang) + v * sin(ang)) * amp * rng.randf_range(0.3, 1.0)
			out.append(m)
		out.append(pts[pts.size() - 1])
		pts = out
		amp *= 0.52
	return pts


static func _strip(mesh: ImmediateMesh, mat: Material, pts: PackedVector3Array, bright: float, wmul: float) -> void:
	var n: int = pts.size()
	if n < 2:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	for i: int in range(n):
		var prev: Vector3 = pts[maxi(i - 1, 0)]
		var nxt: Vector3 = pts[mini(i + 1, n - 1)]
		var tan: Vector3 = nxt - prev
		if tan.length_squared() < 1e-10:
			tan = Vector3.FORWARD
		var ux: float = float(i) / float(n - 1)
		var col := Color(bright, bright, bright, wmul)
		mesh.surface_set_normal(tan)
		mesh.surface_set_color(col)
		mesh.surface_set_uv(Vector2(ux, 0.0))
		mesh.surface_add_vertex(pts[i])
		mesh.surface_set_normal(tan)
		mesh.surface_set_color(col)
		mesh.surface_set_uv(Vector2(ux, 1.0))
		mesh.surface_add_vertex(pts[i])
	mesh.surface_end()
