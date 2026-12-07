extends "res://ui/hud/widgets/HudWidget.gd"
## Minimap: player-centred circular radar that rotates so screen-up = camera forward.
## World -> map: d = (x - px, z - pz); yaw θ (Godot, forward = (-sinθ, 0, -cosθ), right = (cosθ, 0, -sinθ))
##   screen = C + (dot(d, right), -dot(d, forward)) * ppm = C + (dx·cosθ - dz·sinθ, dx·sinθ + dz·cosθ) * ppm
## North = world -Z (override with map.north_yaw, radians, if the campus datum differs).
## Draws sectors, rest stops (fork & knife), objective letters, pings, teammates, player arrow and view cone.

const RANGE_M := 85.0                 # map radius in metres (170 m across)
const CTR := Vector2(150, 132)
const R := 116.0
const RIM := 10.0                     # bezel ring thickness

var _s: Dictionary = {}
var _circle := PackedVector2Array()
var _yaw := 0.0
var _pos := Vector3.ZERO
var _ppm := R / RANGE_M
var _acc := 0.0
var _sector_name := ""
var _sector_state: StringName = &""
var _fov := 80.0

## PERF (render pass): the radar is split into cached canvas layers so the expensive part never
## re-records while you look around:
##   _base  (behind) : bezel disc + inner tint, re-recorded only on settings change
##   _mapl  (behind) : grid + sector fills/outlines in campus space (px = metres * ppm); mouse-look and
##                     movement only change its TRANSFORM, and a circle-clip shader trims it to the disc
##                     (this replaced per-frame Geometry2D clipping of every sector and grid line)
##   _pulse (child of _mapl) : contested sectors at full strength; the pulse is a modulate tween, no redraw
##   self _draw      : markers, cone, bezel ticks, footer (redraws on move/turn at <=30 Hz, else 5 Hz)
##   _anim  (on top) : the only continuously animated bits (tracked-objective ring, contested footer
##                     accent); tiny, so it can redraw at 30 Hz without touching the big layers
const CLIP_SHADER := """
shader_type canvas_item;
uniform vec2 xa = vec2(1.0, 0.0);
uniform vec2 xb = vec2(0.0, 1.0);
uniform vec2 xo = vec2(0.0, 0.0);
uniform vec2 ctr = vec2(150.0, 132.0);
uniform float rad = 116.0;
varying vec2 cpos;
void vertex() {
	cpos = xa * VERTEX.x + xb * VERTEX.y + xo;
}
void fragment() {
	COLOR.a *= 1.0 - smoothstep(rad - 0.6, rad + 0.6, distance(cpos, ctr));
}
"""
var _base: Node2D
var _mapl: Node2D
var _pulse: Node2D
var _anim: Node2D
var _clip_mat: ShaderMaterial
var _map_sig := 0
var _map_bounds := Rect2()
var _has_contested := false
var _rings: Array = []          # [q, color] tracked-objective rings, drawn by _anim
var _foot: Array = []           # [pill Rect2, col, pulsing] footer accent, drawn by _anim
var _anim_dt := 1.0

func _ready() -> void:
	_circle = _circ(CTR, R, 72)
	_base = Node2D.new()
	_base.name = "Base"
	_base.show_behind_parent = true
	_base.draw.connect(_draw_base)
	add_child(_base)
	_mapl = Node2D.new()
	_mapl.name = "MapLayer"
	_mapl.show_behind_parent = true
	_clip_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = CLIP_SHADER
	_clip_mat.shader = sh
	_clip_mat.set_shader_parameter("ctr", CTR)
	_clip_mat.set_shader_parameter("rad", R)
	_mapl.material = _clip_mat
	_mapl.draw.connect(_draw_map_static)
	add_child(_mapl)
	_pulse = Node2D.new()
	_pulse.name = "PulseLayer"
	_pulse.use_parent_material = true
	_pulse.draw.connect(_draw_map_pulse)
	_mapl.add_child(_pulse)
	_anim = Node2D.new()
	_anim.name = "Anim"
	_anim.draw.connect(_draw_anim)
	add_child(_anim)

func on_settings_changed() -> void:
	_map_sig = 0
	_base.queue_redraw()
	queue_redraw()

func _circ(c: Vector2, r: float, n: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		p.append(c + Vector2(cos(a), sin(a)) * r)
	return p

static func view_yaw(s: Dictionary) -> float:
	var cam = s.get("camera", null)
	if cam != null and is_instance_valid(cam) and cam is Camera3D and (cam as Camera3D).is_inside_tree():
		var f: Vector3 = -(cam as Camera3D).global_transform.basis.z
		if Vector2(f.x, f.z).length_squared() > 0.0001:
			return atan2(-f.x, -f.z)
	return float(s.get("player_yaw", 0.0))

func apply_state(s: Dictionary) -> void:
	_s = s
	var yaw := view_yaw(s)
	var p = s.get("player_pos", Vector3.ZERO)
	if not (p is Vector3):
		p = Vector3.ZERO
	_yaw = yaw
	_pos = p
	var dt := get_process_delta_time()
	_acc += dt
	_since_draw += dt
	# cheap 30 Hz animation: modulate the contested layer, redraw the tiny _anim layer
	_anim_dt += dt
	if _anim_dt >= REDRAW_DT:
		_anim_dt = 0.0
		if _has_contested:
			_pulse.modulate.a = (0.45 + 0.5 * (0.5 + 0.5 * sin(_t * 4.2))) / 0.95
		if not _rings.is_empty() or (not _foot.is_empty() and bool(_foot[2])):
			_anim.queue_redraw()
	if _since_draw < REDRAW_DT:
		return   # perf budget: the radar redraws at most 30 Hz (it used to redraw every frame of mouse-look)
	var changed := absf(angle_difference(yaw, _drawn_yaw)) > 0.0015 or (p as Vector3).distance_squared_to(_drawn_pos) > 0.0025
	var cam = s.get("camera", null)
	if cam != null and is_instance_valid(cam) and cam is Camera3D:
		_fov = clampf((cam as Camera3D).fov, 40.0, 120.0)
	if changed or _acc > 0.2 or _animating():
		_acc = 0.0
		_since_draw = 0.0
		_drawn_yaw = yaw
		_drawn_pos = p
		_find_sector()
		_sync_map_layer()
		queue_redraw()
		_anim.queue_redraw()

const REDRAW_DT := 1.0 / 30.0
var _since_draw := 1.0
var _drawn_yaw := 0.0
var _drawn_pos := Vector3.ZERO

func _map() -> Dictionary:
	var m = _s.get("map", {})
	return m if m is Dictionary else {}

func _animating() -> bool:
	var m := _map()
	if not (m.get("pings", []) as Array).is_empty():
		return true
	# contested sectors pulse via _pulse.modulate and the tracked ring via _anim: no full redraw needed
	for t in _s.get("squad", []):
		if int(t.get("life", 0)) == 1:
			return true
	return false

func _find_sector() -> void:
	var p := Vector2(_pos.x, _pos.z)
	_sector_name = ""
	_sector_state = &""
	var best := INF
	for sec in _map().get("sectors", []):
		var poly = sec.get("polygon", PackedVector2Array())
		var inside := false
		if poly is PackedVector2Array and poly.size() >= 3:
			inside = Geometry2D.is_point_in_polygon(p, poly)
		else:
			var c = sec.get("center", null)
			if c is Vector2:
				var d := p.distance_to(c)
				inside = d <= float(sec.get("radius", 0.0))
		if inside:
			var c2 = sec.get("center", p)
			var d2: float = p.distance_to(c2) if c2 is Vector2 else 0.0
			if d2 < best:
				best = d2
				_sector_name = String(sec.get("name", sec.get("id", "")))
				_sector_state = StringName(sec.get("state", &""))

# ------------------------------------------------------------------ projection
func _rot(dx: float, dz: float) -> Vector2:
	var c := cos(_yaw)
	var sn := sin(_yaw)
	return Vector2(dx * c - dz * sn, dx * sn + dz * c)

func _w2s(x: float, z: float) -> Vector2:
	return CTR + _rot(x - _pos.x, z - _pos.z) * _ppm

func _v3(v) -> Vector2:
	if v is Vector3:
		return _w2s(v.x, v.z)
	if v is Vector2:
		return _w2s(v.x, v.y)
	return CTR

## Clamps a map point inside the circle; returns [point, was_clamped].
func _clamp_rim(p: Vector2, margin: float) -> Array:
	var d := p - CTR
	var lim := R - margin
	if d.length() > lim:
		return [CTR + d.normalized() * lim, true]
	return [p, false]

func _state_col(st: StringName) -> Color:
	match st:
		&"liberated": return HS.sem(&"liberated")
		&"contested": return HS.sem(&"contested")
		&"locked": return HS.sem(&"locked")
	return Color(0.6, 0.62, 0.66)

func _rest_col(st: StringName) -> Color:
	match st:
		&"open": return HS.sem(&"heal").lerp(Color.WHITE, 0.15)
		&"occupied", &"raided", &"locked": return HS.sem(&"enemy").lerp(Color(0.55, 0.55, 0.58), 0.6)
		&"capturing", &"contested": return HS.C_WARN
	return HS.C_DEAD

# ------------------------------------------------------------------ draw
func _draw() -> void:
	_ppm = R / RANGE_M
	# base disc, grid and sectors live in the cached child layers (_base, _mapl, _pulse)
	# range rings (25 m / 50 m)
	draw_arc(CTR, 25.0 * _ppm, 0, TAU, 48, Color(1, 1, 1, 0.05), 1.0, true)
	draw_arc(CTR, 50.0 * _ppm, 0, TAU, 64, Color(1, 1, 1, 0.07), 1.0, true)
	_draw_cone()
	_reserve()
	_rings.clear()
	_draw_rest_stops()
	_draw_objectives(false)
	_draw_pings()
	_draw_squad()
	_draw_objectives(true)
	_draw_player()
	_draw_bezel()
	_draw_footer()

# ------------------------------------------------------------------ cached layers
func _draw_base() -> void:
	var hc := HS.high_contrast
	# base disc + soft inner vignette
	_base.draw_circle(CTR, R + RIM, Color(0.02, 0.025, 0.035, 0.72 if not hc else 0.9))
	_base.draw_colored_polygon(_circle, Color(0.045, 0.055, 0.07, 0.80 if not hc else 0.92))
	_base.draw_circle(CTR, R * 0.6, Color(1, 1, 1, 0.015))

## Places the campus-space map layer under the current view and re-records it only when the sector
## data (ids, states, shapes), palette or the needed grid extent changed.
func _sync_map_layer() -> void:
	_ppm = R / RANGE_M
	var secs: Array = _map().get("sectors", [])
	var sig_src: Array = [HS.high_contrast, HS.sem(&"liberated"), HS.sem(&"contested"), HS.sem(&"locked")]
	var contested := false
	for sec in secs:
		var st := StringName(sec.get("state", &"locked"))
		contested = contested or st == &"contested"
		sig_src.append([sec.get("id", ""), st, sec.get("polygon", null), sec.get("center", null), sec.get("radius", 0.0)])
	var sig := hash(sig_src)
	var pp := Vector2(_pos.x, _pos.z)
	var need := Rect2(pp - Vector2.ONE * RANGE_M * 1.5, Vector2.ONE * RANGE_M * 3.0)
	if sig != _map_sig or not _map_bounds.encloses(need):
		_map_sig = sig
		_has_contested = contested
		_map_bounds = _grid_bounds(secs, pp)
		_mapl.queue_redraw()
		_pulse.queue_redraw()
		if not contested:
			_pulse.modulate.a = 1.0
	# screen = CTR + rot(yaw) * (world - pos) * ppm ; the layer draws world * ppm
	var xf := Transform2D(_yaw, CTR) * Transform2D(0.0, -pp * _ppm)
	if xf != _mapl.transform:
		_mapl.transform = xf
		_clip_mat.set_shader_parameter("xa", xf.x)
		_clip_mat.set_shader_parameter("xb", xf.y)
		_clip_mat.set_shader_parameter("xo", xf.origin)

func _grid_bounds(secs: Array, pp: Vector2) -> Rect2:
	var b := Rect2(pp - Vector2.ONE * RANGE_M * 3.0, Vector2.ONE * RANGE_M * 6.0)
	for sec in secs:
		var src = sec.get("polygon", null)
		if src is PackedVector2Array:
			for v in src:
				b = b.expand(v)
		elif sec.get("center", null) is Vector2:
			var c: Vector2 = sec.center
			var rad := float(sec.get("radius", 0.0))
			b = b.merge(Rect2(c - Vector2.ONE * rad, Vector2.ONE * rad * 2.0))
	return b.grow(RANGE_M * 2.0)

func _draw_map_static() -> void:
	# grid: 25 m lines across the whole needed extent (clipped to the disc by the shader)
	var step := 25.0
	var col := Color(1, 1, 1, 0.035)
	var b := _map_bounds
	var x := floorf(b.position.x / step) * step
	while x <= b.end.x:
		_mapl.draw_line(Vector2(x, b.position.y) * _ppm, Vector2(x, b.end.y) * _ppm, col, 1.0, true)
		x += step
	var z := floorf(b.position.y / step) * step
	while z <= b.end.y:
		_mapl.draw_line(Vector2(b.position.x, z) * _ppm, Vector2(b.end.x, z) * _ppm, col, 1.0, true)
		z += step
	_draw_sector_set(_mapl, false)

func _draw_map_pulse() -> void:
	_draw_sector_set(_pulse, true)

## contested_only=false: every non-contested sector; true: contested sectors at peak strength
## (the pulse layer's modulate scales them by (0.45 + 0.5*pulse) / 0.95, matching the old per-frame look).
func _draw_sector_set(ci: CanvasItem, contested_only: bool) -> void:
	for sec in _map().get("sectors", []):
		var st := StringName(sec.get("state", &"locked"))
		if (st == &"contested") != contested_only:
			continue
		var col := _state_col(st)
		var poly := PackedVector2Array()
		var src = sec.get("polygon", PackedVector2Array())
		if src is PackedVector2Array and src.size() >= 3:
			for v in src:
				poly.append(v * _ppm)
		else:
			var c = sec.get("center", null)
			var rad := float(sec.get("radius", 0.0))
			if not (c is Vector2) or rad <= 0.0:
				continue
			for i in 40:
				var a := TAU * float(i) / 40.0
				poly.append((c + Vector2(cos(a), sin(a)) * rad) * _ppm)
		var fa := 0.14
		var oa := 0.55
		if st == &"contested":
			fa = 0.24
			oa = 0.95
		elif st == &"locked":
			fa = 0.10
			oa = 0.42
		elif st == &"liberated":
			fa = 0.13
			oa = 0.6
		if Geometry2D.triangulate_polygon(poly).size() >= 3:
			ci.draw_colored_polygon(poly, Color(col, fa))
		var outline := poly.duplicate()
		outline.append(poly[0])
		ci.draw_polyline(outline, Color(col, oa), 1.6, true)

func _draw_anim() -> void:
	for rg in _rings:
		var k := fmod(_t * 0.9, 1.0)
		_anim.draw_arc(rg[0], float(rg[2]) + 4.0 + k * 10.0, 0, TAU, 28, Color(rg[1], 0.55 * (1.0 - k)), 1.5, true)
	if _foot.is_empty():
		return
	var pill: Rect2 = _foot[0]
	var col: Color = _foot[1]
	if bool(_foot[2]):
		col.a = 0.55 + 0.45 * (0.5 + 0.5 * sin(_t * 4.2))
	_anim.draw_rect(Rect2(0, pill.position.y, 3, pill.size.y), col)
	_anim.draw_colored_polygon(_diamond(Vector2(17, 282), 5.0), col)

func _draw_cone() -> void:
	var half := deg_to_rad(_fov * 0.5)
	var L := R * 0.92
	var pts := PackedVector2Array([CTR])
	var cols := PackedColorArray([Color(1, 1, 1, 0.20)])
	var n := 14
	for i in n + 1:
		var a := -PI * 0.5 - half + 2.0 * half * float(i) / float(n)
		pts.append(CTR + Vector2(cos(a), sin(a)) * L)
		cols.append(Color(1, 1, 1, 0.0))
	draw_polygon(pts, cols)
	var e := Color(1, 1, 1, 0.16)
	draw_line(CTR, pts[1].lerp(CTR, 0.35), e, 1.0, true)
	draw_line(CTR, pts[pts.size() - 1].lerp(CTR, 0.35), e, 1.0, true)

# ------------------------------------------------------------------ declutter
## Screen positions already taken this frame (tracked objective and player reserved first).
var _placed: Array = []
const DECLUTTER_PX := 15.0

## Nudges q away from already-placed markers (min DECLUTTER_PX apart) and reserves it.
func _place(q: Vector2, keep_in := true) -> Vector2:
	var p := q
	for _it in 6:
		var hit := false
		for o in _placed:
			var d: Vector2 = p - o
			var l := d.length()
			if l < DECLUTTER_PX:
				var dir := d / l if l > 0.5 else Vector2.RIGHT.rotated(0.9 * float(_placed.size()))
				p = (o as Vector2) + dir * DECLUTTER_PX
				hit = true
		if not hit:
			break
	if keep_in and p.distance_to(CTR) > R - 8.0:
		p = CTR + (p - CTR).normalized() * (R - 8.0)
	_placed.append(p)
	return p

func _tracked_pos():
	var o = _s.get("objective", {})
	return (o as Dictionary).get("pos", null) if o is Dictionary else null

func _reserve() -> void:
	_placed.clear()
	var tr = _tracked_pos()
	if tr is Vector3:
		_placed.append(_clamp_rim(_v3(tr), 13.0)[0])
	_placed.append(CTR)

func _badge(c: Vector2, r: float, fill: Color) -> void:
	draw_circle(c, r + 2.0, Color(0, 0, 0, 0.55))
	draw_circle(c, r, fill)
	draw_arc(c, r, 0, TAU, 24, Color(1, 1, 1, 0.5), 1.2, true)

func _draw_rest_stops() -> void:
	var stops: Array = _map().get("rest_stops", [])
	# only the nearest 2 off-disc stops clamp to the rim; the rest are hidden (real maps have ~23)
	var off: Array = []
	for i in stops.size():
		if not stops[i].has("pos"):
			continue
		var d := _v3(stops[i].pos).distance_to(CTR)
		if d > R - 12.0:
			off.append([d, i])
	off.sort_custom(func(a, b): return a[0] < b[0])
	var rim_ok := {}
	for j in mini(2, off.size()):
		rim_ok[off[j][1]] = true
	for i in stops.size():
		var rs = stops[i]
		if not rs.has("pos"):
			continue
		var p := _v3(rs.pos)
		var cl: Array = _clamp_rim(p, 12.0)
		if cl[1] and not rim_ok.has(i):
			continue
		var col := _rest_col(StringName(rs.get("state", &"closed")))
		var dark := col.darkened(0.6)
		dark.a = 0.92
		if cl[1]:
			# out of range: compact badge on the rim
			var q := _place(cl[0], false)
			_badge(q, 8.5, dark)
			draw_arc(q, 8.5, 0, TAU, 20, col, 1.4, true)
			HS.draw_fork_knife(self, q, 10.0, Color(col.lerp(Color.WHITE, 0.5), 0.95))
			continue
		p = _place(p)
		_badge(p, 11.5, dark)
		draw_arc(p, 11.5, 0, TAU, 24, col, 1.8, true)
		HS.draw_fork_knife(self, p, 13.0, Color(col.lerp(Color.WHITE, 0.55), 1.0))

func _diamond(c: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])

## Objective markers. tracked_pass=false draws on-disc non-tracked markers and merged rim groups;
## tracked_pass=true draws the tracked one (with its rim group count) on top.
## Off-disc markers within RIM_MERGE_PX on the rim collapse into ONE glyph (highest priority kind,
## tracked first) with a count badge. Done markers off-disc are hidden.
const RIM_MERGE_PX := 24.0
const KIND_PRI := {"boss": 3, "extraction": 2, "train": 1}
var _tracked_draw: Array = []

func _obj_entry(pos, kind: String, label: String, done: bool, is_tr: bool) -> Dictionary:
	return {"pos": pos, "kind": kind, "label": label, "done": done, "tracked": is_tr, "n": 1,
		"pri": (100 if is_tr else 0) + int(KIND_PRI.get(kind, 0))}

func _draw_objectives(tracked_pass: bool) -> void:
	if tracked_pass:
		for g in _tracked_draw:
			_objective(g.pos, g.kind, g.label, g.done, true, int(g.n))
		return
	_tracked_draw.clear()
	var tracked = _tracked_pos()
	var has_tr := false
	var entries: Array = []
	for ob in _map().get("objectives", []):
		if not (ob is Dictionary) or not ob.has("pos"):
			continue
		var is_tr: bool = tracked is Vector3 and (tracked as Vector3).distance_to(_as3(ob.pos)) < 1.0
		if is_tr:
			if has_tr:
				continue
			has_tr = true
		entries.append(_obj_entry(ob.pos, String(ob.get("kind", "objective")), String(ob.get("label", "")), bool(ob.get("done", false)), is_tr))
	if not has_tr and tracked is Vector3:
		entries.append(_obj_entry(tracked, "objective", "", false, true))
	var rim: Array = []
	for e in entries:
		var cl: Array = _clamp_rim(_v3(e.pos), 13.0)
		if not cl[1]:
			if e.tracked:
				_tracked_draw.append(e)
			else:
				_objective(e.pos, e.kind, e.label, e.done, false)
			continue
		if e.done and not e.tracked:
			continue
		e["q"] = cl[0]
		rim.append(e)
	rim.sort_custom(func(a, b): return int(a.pri) > int(b.pri))
	var groups: Array = []
	for e in rim:
		var merged := false
		for g in groups:
			if (g.q as Vector2).distance_to(e.q) < RIM_MERGE_PX:
				g.n = int(g.n) + 1
				merged = true
				break
		if not merged:
			groups.append(e)
	for g in groups:
		if g.tracked:
			_tracked_draw.append(g)
		else:
			_objective(g.pos, g.kind, g.label, false, false, int(g.n))

func _as3(v) -> Vector3:
	if v is Vector3:
		return v
	if v is Vector2:
		return Vector3(v.x, 0, v.y)
	return Vector3.ZERO

func _objective(pos, kind: String, label: String, done: bool, is_tracked: bool, count := 1) -> void:
	var p := _v3(pos)
	var cl: Array = _clamp_rim(p, 13.0)
	var q: Vector2 = cl[0] if is_tracked else _place(cl[0])
	var r := 12.0 if not cl[1] else 10.0
	var gold := HS.marker_kind_color(kind)
	if is_tracked and not done:
		_rings.append([q, gold, r])   # expanding ring is drawn by the 30 Hz _anim layer
	draw_colored_polygon(_diamond(q, r + 2.0), Color(0, 0, 0, 0.6))
	var fill := Color(0.45, 0.45, 0.45, 0.75) if done else gold
	draw_colored_polygon(_diamond(q, r), fill)
	if is_tracked and not done:
		draw_polyline(_closed(_diamond(q, r)), Color(1, 1, 1, 0.85), 1.4, true)
	if done:
		draw_polyline(PackedVector2Array([q + Vector2(-5, 0), q + Vector2(-1.5, 4), q + Vector2(5.5, -4)]), Color(0.05, 0.06, 0.07, 0.9), 2.4, true)
	else:
		HS.draw_marker_glyph(self, q, kind, label, 15.0 if r >= 12.0 else 12.0, Color(0.05, 0.05, 0.06))
	if cl[1] and not done:
		# chevron pointing outward
		var dir := (p - CTR).normalized()
		var tip := q + dir * (r + 8.0)
		var sd := Vector2(-dir.y, dir.x) * 4.5
		draw_colored_polygon(PackedVector2Array([tip, q + dir * (r + 3.0) + sd, q + dir * (r + 3.0) - sd]), gold)
		if count > 1:
			# count badge, offset inward-tangent so it stays inside the bezel
			var bc := q - dir * (r + 7.0) + Vector2(-dir.y, dir.x) * 9.0
			draw_circle(bc, 11.5, Color(0, 0, 0, 0.6))
			draw_circle(bc, 10.0, Color(0.04, 0.05, 0.07, 0.95))
			draw_arc(bc, 10.0, 0, TAU, 20, gold, 1.4, true)
			HS.draw_text(self, Vector2(bc.x - 12, bc.y + 6.5), str(mini(count, 9)) + ("+" if count > 9 else ""), 18, Color(1, 1, 1, 0.95), &"bold", HORIZONTAL_ALIGNMENT_CENTER, 24, 0)

func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var o := p.duplicate()
	o.append(p[0])
	return o

func _draw_pings() -> void:
	for pg in _map().get("pings", []):
		if not pg.has("pos"):
			continue
		var cl: Array = _clamp_rim(_v3(pg.pos), 9.0)
		var q := _place(cl[0])
		var pc := HS.player_color(int(pg.get("color", 0)))
		var enemy := String(pg.get("kind", "")) == "enemy"
		var k := fmod(_t * 1.3, 1.0)
		draw_arc(q, 6.0 + k * 12.0, 0, TAU, 24, Color(pc, 0.7 * (1.0 - k)), 1.6, true)
		draw_colored_polygon(_diamond(q, 8.0), Color(0, 0, 0, 0.6))
		draw_colored_polygon(_diamond(q, 6.0), HS.sem(&"enemy") if enemy else pc)
		draw_polyline(_closed(_diamond(q, 6.0)), pc, 1.4, true)

## Heading arrow polygon centred on q pointing along dir, scaled by k.
func _arrow(q: Vector2, dir: Vector2, k: float) -> PackedVector2Array:
	var pp := Vector2(-dir.y, dir.x)
	return PackedVector2Array([q + dir * 9.0 * k, q - dir * 6.0 * k + pp * 7.0 * k, q - dir * 2.5 * k, q - dir * 6.0 * k - pp * 7.0 * k])

func _draw_squad() -> void:
	for m in _s.get("squad", []):
		var pos = m.get("pos", null)
		if not (pos is Vector3):
			continue
		var cl: Array = _clamp_rim(_v3(pos), 8.0)
		var q := _place(cl[0])
		var pc := HS.player_color(int(m.get("color", 0)))
		var life := int(m.get("life", 0))
		if life == 2:
			var g := HS.C_DEAD
			draw_circle(q, 7.0, Color(0, 0, 0, 0.55))
			draw_line(q + Vector2(-4, -4), q + Vector2(4, 4), g, 2.2, true)
			draw_line(q + Vector2(4, -4), q + Vector2(-4, 4), g, 2.2, true)
			continue
		if life == 1:
			var dc := HS.sem(&"downed")
			var pu := 0.5 + 0.5 * sin(_t * 7.0)
			draw_arc(q, 9.0 + pu * 4.0, 0, TAU, 24, Color(dc, 0.35 + 0.5 * pu), 2.0, true)
			draw_circle(q, 7.5, Color(0, 0, 0, 0.6))
			draw_circle(q, 5.5, dc)
			draw_rect(Rect2(q.x - 1.2, q.y - 3.5, 2.4, 7.0), Color(0.05, 0.05, 0.06))
			draw_rect(Rect2(q.x - 3.5, q.y - 1.2, 7.0, 2.4), Color(0.05, 0.05, 0.06))
			continue
		var y = m.get("yaw", null)
		if y is float or y is int:
			# world forward of a node with rotation.y = yaw is (-sin, -cos) in XZ
			var dir := _rot(-sin(float(y)), -cos(float(y))).normalized()
			draw_colored_polygon(_arrow(q, dir, 1.45), Color(0, 0, 0, 0.7))
			draw_colored_polygon(_arrow(q, dir, 1.18), Color(1, 1, 1, 0.95))
			draw_colored_polygon(_arrow(q, dir, 0.9), pc)
			continue
		draw_circle(q, 8.5, Color(0, 0, 0, 0.65))
		draw_circle(q, 7.0, Color(1, 1, 1, 0.95))
		draw_circle(q, 5.2, pc)

func _draw_player() -> void:
	var c := CTR
	var arrow := PackedVector2Array([c + Vector2(0, -11), c + Vector2(8, 8), c + Vector2(0, 4), c + Vector2(-8, 8)])
	var outl := PackedVector2Array([c + Vector2(0, -14.5), c + Vector2(10.5, 10.5), c + Vector2(0, 6.5), c + Vector2(-10.5, 10.5)])
	draw_colored_polygon(outl, Color(0, 0, 0, 0.7))
	draw_colored_polygon(arrow, Color.WHITE)
	var pc := HS.player_color(int(_s.get("color", 0)))
	draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), pc, 1.4, true)

func _draw_bezel() -> void:
	var hc := HS.high_contrast
	draw_arc(CTR, R, 0, TAU, 96, Color(1, 1, 1, 0.30 if not hc else 0.6), 1.5, true)
	draw_arc(CTR, R + RIM, 0, TAU, 96, Color(1, 1, 1, 0.10 if not hc else 0.3), 1.0, true)
	var north := float(_map().get("north_yaw", 0.0))
	# bearing ticks on the rim ring, rotating with the map (every 15°, longer every 45°)
	for i in 24:
		var b := TAU * float(i) / 24.0 + north
		var dir := _rot(sin(b), -cos(b)).normalized()
		var major := i % 6 == 0
		var mid := i % 3 == 0
		var l0 := R + 2.0
		var l1 := R + (RIM - 1.0 if major else (6.0 if mid else 4.0))
		draw_line(CTR + dir * l0, CTR + dir * l1, Color(1, 1, 1, 0.55 if major else 0.25), 1.5 if major else 1.0, true)
	var letters := ["N", "E", "S", "W"]
	for i in 4:
		var b := TAU * float(i) / 4.0 + north
		var dir := _rot(sin(b), -cos(b)).normalized()
		var p := CTR + dir * (R + RIM * 0.5)
		if i == 0:
			var t := 11.0
			draw_circle(p, t + 2.0, Color(0, 0, 0, 0.75))
			draw_circle(p, t, HS.C_ACCENT)
			HS.draw_text(self, Vector2(p.x - 12, p.y + 6.5), "N", 18, Color(0.05, 0.05, 0.06), &"bold", HORIZONTAL_ALIGNMENT_CENTER, 24, 0)
		else:
			draw_circle(p, 11.0, Color(0.02, 0.025, 0.035, 0.88))
			HS.draw_text(self, Vector2(p.x - 12, p.y + 6.5), letters[i], 18, Color(1, 1, 1, 0.85), &"bold", HORIZONTAL_ALIGNMENT_CENTER, 20, 0)

func _draw_footer() -> void:
	var y := 289.0
	var x := 10.0
	var nm := _sector_name if _sector_name != "" else "OPEN CAMPUS"
	var col := _state_col(_sector_state) if _sector_name != "" else HS.dim_color()
	var pulsing := _sector_name != "" and _sector_state == &"contested"
	var shown := nm.to_upper()
	var maxw := 196.0
	if HS.label_width(shown, 18, 0.06, &"bold") > maxw:
		while shown.length() > 3 and HS.label_width(shown + "...", 18, 0.06, &"bold") > maxw:
			shown = shown.left(shown.length() - 1)
		shown = shown.strip_edges() + "..."
	var lw := HS.label_width(shown, 18, 0.06, &"bold")
	var pill := Rect2(0, y - 21, lw + 38, 28)
	draw_colored_polygon(HS.chamfer_poly(pill, [0.0, 8.0, 0.0, 0.0]), Color(0.03, 0.04, 0.055, 0.78 if not HS.high_contrast else 0.92))
	_foot = [pill, col, pulsing]   # accent bar + diamond (pulse when contested) drawn by _anim
	HS.draw_label(self, Vector2(x + 18, y), shown, 18, HS.text_color(), 0.06, &"bold")
	# scale chip (25 m): right end of the footer row, clear of the bezel
	var bl := 25.0 * _ppm
	var cw := maxf(bl, HS.text_width("25 M", 18, &"bold")) + 16.0
	var sbr := Rect2(300.0 - cw, 264.0, cw, 36.0)
	draw_colored_polygon(HS.chamfer_poly(sbr, [6.0, 0.0, 6.0, 0.0]), Color(0.02, 0.025, 0.035, 0.8 if not HS.high_contrast else 0.92))
	var bx1 := sbr.end.x - (cw - bl) * 0.5
	var bx0 := bx1 - bl
	var by := 293.0
	var sc := Color(1, 1, 1, 0.9)
	HS.draw_text(self, Vector2(sbr.position.x, 284.0), "25 M", 18, HS.text_color(), &"bold", HORIZONTAL_ALIGNMENT_CENTER, cw)
	draw_line(Vector2(bx0 - 1, by), Vector2(bx1 + 1, by), Color(0, 0, 0, 0.7), 5.0)
	draw_line(Vector2(bx0, by), Vector2(bx1, by), sc, 2.0)
	draw_line(Vector2(bx0, by - 5), Vector2(bx0, by + 1), sc, 2.0)
	draw_line(Vector2(bx1, by - 5), Vector2(bx1, by + 1), sc, 2.0)
