extends "res://ui/hud/widgets/HudWidget.gd"
## Incoming-damage direction arcs: add_hit(from_world, amount).
## A red crescent on a ~220 px ring around screen center points at the attacker. It is recomputed every frame
## from the camera (or player_pos/player_yaw), so it keeps tracking the source while you turn.
## Thickness and alpha scale with amount. Each arc fades over 1.2 s. At most 6 are live, and repeat hits from
## about the same direction refresh the existing arc.

const LIFE := 1.2
const MAX_ARCS := 6
const RADIUS := 220.0

var _arcs: Array = []      # {src:Vector3, amount, age}
var _ppos := Vector3.ZERO
var _yaw := 0.0
var _cam: Camera3D = null

func add_hit(from_world: Vector3, amount: float) -> void:
	var ang := _screen_angle(from_world)
	for a in _arcs:
		if absf(angle_difference(_screen_angle(a.src), ang)) < deg_to_rad(18.0):
			a.src = from_world
			a.amount = minf(a.amount * 0.5 + amount, 120.0)
			a.age = 0.0
			queue_redraw()
			return
	if _arcs.size() >= MAX_ARCS:
		_arcs.pop_front()
	_arcs.append({"src": from_world, "amount": amount, "age": 0.0})
	queue_redraw()

func apply_state(s: Dictionary) -> void:
	_ppos = s.get("player_pos", _ppos) if s.get("player_pos") is Vector3 else _ppos
	_yaw = float(s.get("player_yaw", _yaw))
	var c = s.get("camera", null)
	_cam = c if (c is Camera3D and is_instance_valid(c) and c.is_inside_tree()) else null

## Screen-space angle (0 = right, -PI/2 = up/forward) of a world point relative to the view.
func _screen_angle(p: Vector3) -> float:
	var origin := _ppos
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	if _cam != null and is_instance_valid(_cam):
		var b := _cam.global_transform.basis
		var f := -b.z
		f.y = 0.0
		if f.length_squared() > 0.0001:
			fwd = f.normalized()
			right = Vector3(-fwd.z, 0.0, fwd.x)
		origin = _cam.global_position
	var d := p - origin
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return -PI * 0.5
	return atan2(-d.dot(fwd), d.dot(right))

func _process(delta: float) -> void:
	super(delta)
	if _arcs.is_empty():
		return
	var i := _arcs.size() - 1
	while i >= 0:
		_arcs[i].age += delta
		if _arcs[i].age >= LIFE:
			_arcs.remove_at(i)
		i -= 1
	queue_redraw()

func _draw() -> void:
	if _arcs.is_empty():
		return
	var c := size * 0.5
	var red := HS.sem(&"damage")
	for a in _arcs:
		var t: float = a.age / LIFE
		var amt: float = a.amount
		var k := clampf(amt / 40.0, 0.2, 1.0)
		var intro := clampf(a.age / 0.08, 0.0, 1.0)
		var alpha := (1.0 - t * t) * lerpf(0.55, 1.0, k) * intro
		var thick := lerpf(7.0, 20.0, k)
		var span := deg_to_rad(lerpf(26.0, 44.0, k))
		var ang := _screen_angle(a.src)
		var r := RADIUS + (1.0 - intro) * 18.0
		# crescent polygon tapered at both ends
		var seg := 24
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for j in seg + 1:
			var u := float(j) / float(seg)
			var th := ang - span * 0.5 + span * u
			var taper := sin(u * PI)
			var w := thick * (0.15 + 0.85 * taper)
			var d := Vector2(cos(th), sin(th))
			outer.append(c + d * (r + w))
			inner.append(c + d * r)
		var poly := PackedVector2Array(outer)
		var rev := inner.duplicate()
		rev.reverse()
		poly.append_array(rev)
		var shadow := Color(0, 0, 0, 0.35 * alpha)
		var col := Color(red.r, red.g, red.b, 0.85 * alpha)
		draw_colored_polygon(_offset(poly, Vector2(0, 2)), shadow)
		draw_colored_polygon(poly, col)
		draw_polyline(outer, Color(red.r, red.g, red.b, alpha), 1.5, true)
		draw_polyline(inner, Color(1.0, 0.82, 0.8, 0.9 * alpha), 2.0, true)
		# pointer notch outside the crescent
		var dir := Vector2(cos(ang), sin(ang))
		var nrm := Vector2(-dir.y, dir.x)
		var tip := c + dir * (r + thick + 22.0)
		var base := c + dir * (r + thick + 8.0)
		var tri := PackedVector2Array([tip, base + nrm * 11.0, base - nrm * 11.0])
		draw_colored_polygon(tri, col)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), col, 1.0, true)

func _offset(p: PackedVector2Array, o: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in p:
		out.append(v + o)
	return out
