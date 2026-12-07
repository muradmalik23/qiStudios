extends "res://ui/hud/widgets/HudWidget.gd"
## Compass: horizontal bearing strip (top-center, 960x64 @1440p).
## Heading convention matches the minimap: north = world -Z (map.north_yaw offsets it),
## bearing of world dir (x,z) = atan2(x, -z) - north_yaw, heading = bearing(camera forward) = -yaw - north_yaw.

const SPAN := 150.0          # degrees visible across the strip
const BASE_Y := 35.0         # marker lane centre
const LINE_Y := 46.0         # baseline (ticks rise from it, labels hang below)
const CARD := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}

var _s: Dictionary = {}
var _heading := 0.0
var _pos := Vector3.ZERO
var _north := 0.0
var _acc := 0.0

func apply_state(s: Dictionary) -> void:
	_s = s
	var m = s.get("map", {})
	_north = float(m.get("north_yaw", 0.0)) if m is Dictionary else 0.0
	var yaw: float = _yaw_of(s)
	var h := fposmod(rad_to_deg(-yaw - _north), 360.0)
	var p = s.get("player_pos", Vector3.ZERO)
	if not (p is Vector3):
		p = Vector3.ZERO
	var changed := absf(angle_difference(deg_to_rad(h), deg_to_rad(_drawn_h))) > 0.001 or (p as Vector3).distance_squared_to(_drawn_pos) > 0.01
	_heading = h
	_pos = p
	var dt := get_process_delta_time()
	_acc += dt
	_since_draw += dt
	if _since_draw >= REDRAW_DT and (changed or _acc > 0.15):
		# perf budget: at most 30 redraws/s (used to redraw every frame of mouse-look)
		_acc = 0.0
		_since_draw = 0.0
		_drawn_h = h
		_drawn_pos = p
		queue_redraw()

const REDRAW_DT := 1.0 / 30.0
var _since_draw := 1.0
var _drawn_h := -1000.0
var _drawn_pos := Vector3.ZERO

func _yaw_of(s: Dictionary) -> float:
	var cam = s.get("camera", null)
	if cam != null and is_instance_valid(cam) and cam is Camera3D and (cam as Camera3D).is_inside_tree():
		var f: Vector3 = -(cam as Camera3D).global_transform.basis.z
		if Vector2(f.x, f.z).length_squared() > 0.0001:
			return atan2(-f.x, -f.z)
	return float(s.get("player_yaw", 0.0))

func _ppd() -> float:
	return size.x / SPAN

func _x_of(rel: float) -> float:
	return size.x * 0.5 + rel * _ppd()

func _fade(x: float) -> float:
	var d := absf(x - size.x * 0.5) / (size.x * 0.5)
	return clampf(1.0 - smoothstep(0.62, 1.0, d), 0.0, 1.0)

## Relative bearing (-180..180) of a world position, plus distance in metres.
func _rel(pos: Vector3) -> Vector2:
	var dx := pos.x - _pos.x
	var dz := pos.z - _pos.z
	var b := rad_to_deg(atan2(dx, -dz) - _north)
	var rel := wrapf(b - _heading, -180.0, 180.0)
	return Vector2(rel, sqrt(dx * dx + dz * dz))

func _draw() -> void:
	var w := size.x
	var cx := w * 0.5
	var hc := HS.high_contrast
	# backing band, alpha fades out to both edges
	var ba := 0.78 if not hc else 0.9
	var c0 := Color(0.03, 0.04, 0.055, 0.0)
	var c1 := Color(0.03, 0.04, 0.055, ba)
	var y0 := 24.0
	var y1 := 64.0
	draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(cx, y0), Vector2(cx, y1), Vector2(0, y1)]), PackedColorArray([c0, c1, c1, c0]))
	draw_polygon(PackedVector2Array([Vector2(cx, y0), Vector2(w, y0), Vector2(w, y1), Vector2(cx, y1)]), PackedColorArray([c1, c0, c0, c1]))
	# baseline hairline, faded
	var lc := Color(1, 1, 1, 0.6)
	draw_polyline_colors(PackedVector2Array([Vector2(0, LINE_Y), Vector2(cx, LINE_Y), Vector2(w, LINE_Y)]),
		PackedColorArray([Color(lc, 0.0), lc, Color(lc, 0.0)]), 1.5, true)
	# ticks (rising from the baseline) + labels below it
	var first := int(floor((_heading - SPAN * 0.5) / 5.0)) * 5
	var d := first
	while float(d) <= _heading + SPAN * 0.5 + 5.0:
		var rel := float(d) - _heading
		var x := _x_of(rel)
		var a := _fade(x)
		if a > 0.01:
			var deg := posmod(d, 360)
			if deg % 15 == 0:
				var card := CARD.has(deg)
				var major := deg % 45 == 0
				var tl := 10.0 if major else 6.0
				draw_line(Vector2(x, LINE_Y), Vector2(x, LINE_Y - tl), Color(1, 1, 1, (0.95 if major else 0.6) * a), 2.0 if major else 1.5)
				if card:
					var txt: String = CARD[deg]
					var sz := 22 if deg % 90 == 0 else 18
					var col := HS.C_ACCENT_HOT if deg == 0 else HS.text_color()
					HS.draw_text(self, Vector2(x - 40, 64), txt, sz, Color(col, a), &"bold", HORIZONTAL_ALIGNMENT_CENTER, 80)
				else:
					HS.draw_text(self, Vector2(x - 30, 63), str(deg), 18, Color(1, 1, 1, 0.82 * a), &"semibold", HORIZONTAL_ALIGNMENT_CENTER, 60, 3)
			else:
				draw_line(Vector2(x, LINE_Y), Vector2(x, LINE_Y - 3.0), Color(1, 1, 1, 0.35 * a), 1.0)
		d += 5
	_draw_markers()
	# heading readout box + caret
	var bw := 78.0
	var br := Rect2(cx - bw * 0.5, 0, bw, 25)
	draw_colored_polygon(HS.chamfer_poly(br, [6.0, 6.0, 0.0, 0.0]), Color(0.03, 0.04, 0.055, 0.82))
	var edge := HS.chamfer_poly(br, [6.0, 6.0, 0.0, 0.0])
	edge.append(edge[0])
	draw_polyline(edge, Color(1, 1, 1, 0.22), 1.2, true)
	draw_rect(Rect2(br.position.x + 6, br.end.y - 2.0, bw - 12, 2.0), HS.C_ACCENT)
	HS.draw_text(self, Vector2(br.position.x, 20.5), "%03d" % int(round(_heading)) if int(round(_heading)) != 360 else "000", 21, HS.text_color(), &"bold", HORIZONTAL_ALIGNMENT_CENTER, bw, 0)
	var caret := PackedVector2Array([Vector2(cx - 6, 25), Vector2(cx + 6, 25), Vector2(cx, 31)])
	draw_colored_polygon(_grow_poly(caret, Vector2(cx, 27), 1.4), Color(0, 0, 0, 0.6))
	draw_colored_polygon(caret, HS.C_ACCENT)
	# centre hairline through the strip
	draw_line(Vector2(cx, LINE_Y - 14), Vector2(cx, LINE_Y + 2), Color(HS.C_ACCENT, 0.9), 2.0)

var _px: Array = []
const DECLUTTER_X := 16.0

## Nudges a marker x away from already-placed markers (min DECLUTTER_X apart) and reserves it.
func _place_x(x: float) -> float:
	var p := x
	for _it in 6:
		var hit := false
		for o in _px:
			var d: float = p - float(o)
			if absf(d) < DECLUTTER_X:
				var sg := signf(d) if absf(d) > 0.5 else (1.0 if _px.size() % 2 == 0 else -1.0)
				p = float(o) + sg * DECLUTTER_X
				hit = true
		if not hit:
			break
	_px.append(p)
	return p

func _draw_markers() -> void:
	var m = _s.get("map", {})
	if not (m is Dictionary):
		m = {}
	var half := SPAN * 0.5
	var obj = _s.get("objective", {})
	var tracked = obj.get("pos", null) if obj is Dictionary else null
	_px.clear()
	if tracked is Vector3:
		_px.append(_x_of(clampf(_rel(tracked).x, -half + 3.0, half - 3.0)))
	# rest stops: only the nearest 3 within 200 m (real maps have ~23)
	var near: Array = []
	for rs in m.get("rest_stops", []):
		var p = rs.get("pos", null)
		if not (p is Vector3):
			continue
		var r := _rel(p)
		if r.y <= 200.0:
			near.append([r.y, rs, r])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for j in mini(3, near.size()):
		var rs: Dictionary = near[j][1]
		var r: Vector2 = near[j][2]
		if absf(r.x) > half:
			continue
		var x := _place_x(_x_of(r.x))
		var a := _fade(x)
		var col := _rest_col(StringName(rs.get("state", &"closed")))
		var c := Vector2(x, BASE_Y)
		draw_circle(c, 11.0, Color(0, 0, 0, 0.6 * a))
		draw_circle(c, 9.5, Color(col.darkened(0.6), 0.92 * a))
		draw_arc(c, 9.5, 0, TAU, 20, Color(col, a), 1.5, true)
		HS.draw_fork_knife(self, c, 11.0, Color(col.lerp(Color.WHITE, 0.55), a))

	# teammates (player-colored pips)
	for t in _s.get("squad", []):
		var p = t.get("pos", null)
		if not (p is Vector3) or int(t.get("life", 0)) == 2:
			continue
		var r := _rel(p)
		if absf(r.x) > half:
			continue
		var x := _place_x(_x_of(r.x))
		var a := _fade(x)
		var col := HS.player_color(int(t.get("color", 0)))
		if int(t.get("life", 0)) == 1:
			col = HS.sem(&"downed")
			a *= 0.6 + 0.4 * (0.5 + 0.5 * sin(_t * 7.0))
		var pr := Rect2(x - 4, BASE_Y - 7, 8, 13)
		draw_colored_polygon(HS.chamfer_poly(pr.grow(1.5), [0.0, 0.0, 3.0, 3.0]), Color(0, 0, 0, 0.6 * a))
		draw_colored_polygon(HS.chamfer_poly(pr, [0.0, 0.0, 2.5, 2.5]), Color(col, a))
	# pings
	for pg in m.get("pings", []):
		var p = pg.get("pos", null)
		if not (p is Vector3):
			continue
		var r := _rel(p)
		if absf(r.x) > half:
			continue
		var x := _place_x(_x_of(r.x))
		var a := _fade(x)
		var pc := HS.player_color(int(pg.get("color", 0)))
		var fill := HS.sem(&"enemy") if String(pg.get("kind", "")) == "enemy" else pc
		var c := Vector2(x, BASE_Y - 2)
		draw_colored_polygon(_diamond(c, 9.0), Color(0, 0, 0, 0.6 * a))
		draw_colored_polygon(_diamond(c, 7.0), Color(fill, a))
		draw_polyline(_closed(_diamond(c, 7.0)), Color(pc, a), 1.4, true)
	# boss (needs boss.pos)
	var boss = _s.get("boss", {})
	var boss_drawn := false
	if boss is Dictionary and bool(boss.get("active", false)) and boss.get("pos", null) is Vector3:
		boss_drawn = true
		var r := _rel(boss.pos)
		var x := _place_x(_x_of(clampf(r.x, -half + 2.0, half - 2.0)))
		var a := maxf(_fade(x), 0.55)
		var c := Vector2(x, BASE_Y - 4)
		var ec := HS.sem(&"enemy")
		var sk := PackedVector2Array([c + Vector2(-11, -9), c + Vector2(-5, -4), c + Vector2(0, -11), c + Vector2(5, -4), c + Vector2(11, -9), c + Vector2(8, 6), c + Vector2(-8, 6)])
		draw_colored_polygon(_grow_poly(sk, c, 1.25), Color(0, 0, 0, 0.65 * a))
		draw_colored_polygon(sk, Color(ec, a))
	# objectives: non-tracked first, tracked last (on top, reserved position)
	var tracked_ob = null
	for ob in m.get("objectives", []):
		var p = ob.get("pos", null)
		if not (p is Vector3) or bool(ob.get("done", false)):
			continue
		var kind := String(ob.get("kind", "objective"))
		if boss_drawn and kind.to_lower() == "boss":
			continue
		if tracked is Vector3 and (tracked as Vector3).distance_to(p) < 1.0:
			if tracked_ob == null:
				tracked_ob = ob
			continue
		_objective_marker(p, kind, String(ob.get("label", "")), false)
	if tracked_ob != null:
		_objective_marker(tracked_ob.pos, String(tracked_ob.get("kind", "objective")), String(tracked_ob.get("label", "")), true)
	elif tracked is Vector3:
		_objective_marker(tracked, "objective", "", true)

func _objective_marker(p: Vector3, kind: String, label: String, tracked: bool) -> void:
	var half := SPAN * 0.5
	var r := _rel(p)
	var gold := HS.marker_kind_color(kind)
	var off := absf(r.x) > half - 3.0
	if off and not tracked:
		return
	var x := _x_of(clampf(r.x, -half + 3.0, half - 3.0))
	if not tracked:
		x = _place_x(x)
	var a := 1.0 if tracked else _fade(x)
	var rad := 12.0 if tracked else 9.5
	var c := Vector2(x, BASE_Y - 1)
	if off:
		# edge arrow pointing toward the off-strip objective
		var s := signf(r.x)
		var tip := Vector2(x + s * 4.0, BASE_Y)
		var tri := PackedVector2Array([tip + Vector2(s * 8, 0), tip + Vector2(-s * 6, -9), tip + Vector2(-s * 6, 9)])
		draw_colored_polygon(_grow_poly(tri, tip, 1.3), Color(0, 0, 0, 0.6))
		draw_colored_polygon(tri, gold)
		var txt0 := "%d m" % int(round(r.y))
		var tw0 := HS.text_width(txt0, 18, &"bold")
		var tx0 := x - s * 18.0 - (tw0 if s > 0 else 0.0)
		draw_colored_polygon(HS.chamfer_poly(Rect2(tx0 - 6.0, BASE_Y - 17.0, tw0 + 12.0, 23.0), [4.0, 0.0, 4.0, 0.0]), Color(0.03, 0.04, 0.055, 0.85))
		HS.draw_text(self, Vector2(tx0, BASE_Y + 0.5), txt0, 18, HS.text_color(), &"bold")
		return
	draw_colored_polygon(_diamond(c, rad + 2.5), Color(0, 0, 0, 0.65 * a))
	draw_colored_polygon(_diamond(c, rad), Color(gold if tracked else gold.darkened(0.15), a))
	if tracked:
		draw_polyline(_closed(_diamond(c, rad)), Color(1, 1, 1, 0.85 * a), 1.3, true)
	HS.draw_marker_glyph(self, c, kind, label, 16.0 if tracked else 13.0, Color(0.05, 0.05, 0.06, a))
	if tracked:
		# distance tag hanging below the strip, centred under the marker
		var txt := "%d m" % int(round(r.y))
		var tw := HS.text_width(txt, 18, &"bold")
		var pw := tw + 14.0
		var px := clampf(c.x - pw * 0.5, 0.0, size.x - pw)
		var pr := Rect2(px, 67.0, pw, 23.0)
		draw_colored_polygon(HS.chamfer_poly(pr, [0.0, 5.0, 0.0, 5.0]), Color(0.03, 0.04, 0.055, 0.86 * a))
		draw_rect(Rect2(pr.position.x, pr.position.y, pr.size.x, 2.0), Color(gold, 0.9 * a))
		HS.draw_text(self, Vector2(pr.position.x, 85.0), txt, 18, Color(HS.text_color(), a), &"bold", HORIZONTAL_ALIGNMENT_CENTER, pw)

func _rest_col(st: StringName) -> Color:
	match st:
		&"open": return HS.sem(&"heal").lerp(Color.WHITE, 0.15)
		&"occupied", &"raided", &"locked": return HS.sem(&"enemy").lerp(Color(0.55, 0.55, 0.58), 0.6)
		&"capturing", &"contested": return HS.C_WARN
	return HS.C_DEAD

func _diamond(c: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])

func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate()
	q.append(p[0])
	return q

func _grow_poly(p: PackedVector2Array, c: Vector2, k: float) -> PackedVector2Array:
	var q := PackedVector2Array()
	for v in p:
		q.append(c + (v - c) * k)
	return q
