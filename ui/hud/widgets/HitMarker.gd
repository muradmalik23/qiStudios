extends "res://ui/hud/widgets/HudWidget.gd"
## Hit marker: show_hit(crit, kill).
##  normal: white 4-line X that pops in and fades in ~0.25 s
##  crit:   bigger, crit-yellow, slightly rotated
##  kill:   red X, an expanding ring burst and outward "flourish" ticks (~0.45 s)
## Rapid hits re-trigger cleanly. A kill animation keeps playing underneath any follow-up hits.

const HIT_DUR := 0.25
const CRIT_DUR := 0.3
const KILL_DUR := 0.45

var _hit_t := 99.0
var _hit_crit := false
var _hit_rot := 0.0
var _kill_t := 99.0
var _kill_crit := false
var _active := false

func show_hit(crit: bool = false, kill: bool = false) -> void:
	_hit_t = 0.0
	_hit_crit = crit
	_hit_rot = deg_to_rad(randf_range(8.0, 14.0) * (1.0 if randf() < 0.5 else -1.0)) if crit else 0.0
	if kill:
		_kill_t = 0.0
		_kill_crit = crit
	_active = true
	if hud != null:
		var ws = hud.get("widgets")
		if ws is Dictionary and ws.has("crosshair") and ws.crosshair.has_method("bloom"):
			ws.crosshair.call("bloom", 1.0 if kill else (0.7 if crit else 0.45))
	queue_redraw()

func _process(delta: float) -> void:
	super(delta)
	if not _active:
		return
	_hit_t += delta
	_kill_t += delta
	if _hit_t > CRIT_DUR and _kill_t > KILL_DUR:
		_active = false
	queue_redraw()

func _x(c: Vector2, r0: float, r1: float, rot: float, w: float, col: Color) -> void:
	var oc := Color(0, 0, 0, 0.7 * col.a)
	for i in 4:
		var a := rot + PI * 0.25 + PI * 0.5 * float(i)
		var d := Vector2(cos(a), sin(a))
		var n := Vector2(-d.y, d.x)
		var p0 := c + d * (r0 - 1.5)
		var p1 := c + d * (r1 + 1.5)
		draw_colored_polygon(PackedVector2Array([p0 + n * (w * 0.18 + 1.5), p1 + n * (w * 0.5 + 1.5), p1 - n * (w * 0.5 + 1.5), p0 - n * (w * 0.18 + 1.5)]), oc)
	for i in 4:
		var a := rot + PI * 0.25 + PI * 0.5 * float(i)
		var d := Vector2(cos(a), sin(a))
		# tapered blade: wide at the outer end, sharp toward the center
		var n := Vector2(-d.y, d.x)
		var p0 := c + d * r0
		var p1 := c + d * r1
		draw_colored_polygon(PackedVector2Array([p0 + n * w * 0.18, p1 + n * w * 0.5, p1 - n * w * 0.5, p0 - n * w * 0.18]), col)
		draw_polyline(PackedVector2Array([p0 + n * w * 0.18, p1 + n * w * 0.5, p1 - n * w * 0.5, p0 - n * w * 0.18, p0 + n * w * 0.18]), col, 1.0, true)

func _draw() -> void:
	if not _active:
		return
	var c := size * 0.5
	# kill layer (under)
	if _kill_t < KILL_DUR:
		var k := _kill_t / KILL_DUR
		var e := 1.0 - pow(1.0 - k, 3.0)
		var red := HS.sem(&"enemy")
		var ring_r := lerpf(16.0, 62.0, e)
		var ring_a := (1.0 - k) * 0.9
		draw_arc(c, ring_r, 0.0, TAU, 48, Color(0, 0, 0, ring_a * 0.5), lerpf(7.0, 2.5, e), true)
		draw_arc(c, ring_r, 0.0, TAU, 48, Color(red.r, red.g, red.b, ring_a), lerpf(5.0, 1.5, e), true)
		# flourish: thin ticks shooting outward on the cardinal axes
		var fa := clampf(1.0 - k * 1.2, 0.0, 1.0)
		for i in 4:
			var a := PI * 0.5 * float(i)
			var d := Vector2(cos(a), sin(a))
			var r0 := lerpf(30.0, 58.0, e)
			draw_line(c + d * r0, c + d * (r0 + lerpf(14.0, 4.0, e)), Color(1, 1, 1, fa * 0.9), 2.0, true)
		# big red X, pops then holds then fades
		var pop := 1.0 + 0.35 * clampf(1.0 - _kill_t / 0.08, 0.0, 1.0)
		var xa := clampf((1.0 - k) * 1.6, 0.0, 1.0)
		var kc := HS.sem(&"crit") if _kill_crit else red
		_x(c, 11.0 * pop, 30.0 * pop, 0.0, 6.0, Color(kc.r, kc.g, kc.b, xa))
		if _kill_crit:
			_x(c, 11.0 * pop, 30.0 * pop, 0.0, 2.5, Color(red.r, red.g, red.b, xa))
		# center glint
		if _kill_t < 0.1:
			draw_circle(c, lerpf(6.0, 2.0, _kill_t / 0.1), Color(1, 1, 1, 1.0 - _kill_t / 0.1), true, -1.0, true)
		if _hit_t >= _kill_t:
			return  # kill X already covers the regular hit for this event
	var dur := CRIT_DUR if _hit_crit else HIT_DUR
	if _hit_t < dur:
		var h := _hit_t / dur
		var pop2 := 1.0 + (0.45 if _hit_crit else 0.3) * clampf(1.0 - _hit_t / 0.06, 0.0, 1.0)
		var a2 := clampf((1.0 - h) * 2.0, 0.0, 1.0)
		var col := HS.sem(&"crit") if _hit_crit else _normal_color()
		col.a = a2
		if _hit_crit:
			_x(c, 10.0 * pop2, 27.0 * pop2, _hit_rot * (1.0 - h), 5.0, col)
		else:
			_x(c, 9.0 * pop2, 21.0 * pop2, 0.0, 4.0, col)


## Normal hits: white, lightly tinted toward the player's crosshair color (Settings.get_crosshair_color) when available.
func _normal_color() -> Color:
	var st := get_node_or_null(^"/root/Settings")
	if st != null and st.has_method(&"get_crosshair_color"):
		var cc = st.call(&"get_crosshair_color")
		if cc is Color:
			return Color(1, 1, 1).lerp(Color(cc.r, cc.g, cc.b), 0.3)
	return Color(1, 1, 1)
