extends CanvasLayer
## Enemy markers: red diamonds over visible robots and edge arrows pointing at off-screen ones.
## Bosses are always tracked, in orange, and labelled with distance. Self-contained autoload; draws only
## while a 3D camera is active and enemies exist.

const SCAN_SEC := 0.15
const ONSCREEN_RANGE_M := 160.0
const ARROW_RANGE_M := 320.0
const MAX_ARROWS := 8
const COL_ENEMY := Color(1.0, 0.25, 0.22, 0.95)
const COL_BOSS := Color(1.0, 0.62, 0.1, 1.0)
const COL_OUTLINE := Color(0, 0, 0, 0.75)

var _canvas: Control
var _enemies: Array[Node3D] = []
var _scan_t := 0.0
var _font: Font


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.name = "EnemyMarkerCanvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)
	_font = ThemeDB.fallback_font


func _process(delta: float) -> void:
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = SCAN_SEC
		_enemies.clear()
		_scan_sector()
		if not DisplayServer.get_name() == "headless":
			for n in get_tree().get_nodes_in_group(&"enemies"):
				var e := n as Node3D
				if e != null and e.is_inside_tree() and e.visible and not bool(e.get(&"is_dead")):
					_enemies.append(e)
	_canvas.visible = (not _enemies.is_empty() or _sector != null) and not get_tree().paused
	if _canvas.visible:
		_canvas.queue_redraw()


var _sector: Node = null
var _obj_pos: Vector3 = Vector3.INF
var _obj_text: String = ""
var _sector_name: String = ""


func _scan_sector() -> void:
	_sector = null
	_obj_pos = Vector3.INF
	if DisplayServer.get_name() == "headless":
		return
	var m := get_node_or_null(^"/root/Match")
	if m == null or not m.has_method(&"_current_sector"):
		return
	var s: Variant = m.call(&"_current_sector")
	if not (s is Node) or not is_instance_valid(s):
		return
	var sec := s as Node
	if sec.has_method(&"is_liberated") and bool(sec.call(&"is_liberated")):
		return
	_sector = sec
	var d: Variant = sec.call(&"get_def") if sec.has_method(&"get_def") else {}
	_sector_name = String((d as Dictionary).get("name", "")) if d is Dictionary else ""
	_obj_text = String(sec.call(&"get_objective_text")) if sec.has_method(&"get_objective_text") else ""
	if sec.has_method(&"get_marker_points"):
		var mp: Variant = sec.call(&"get_marker_points")
		if mp is Array and not (mp as Array).is_empty() and (mp as Array)[0] is Vector3:
			_obj_pos = (mp as Array)[0]
	if not _obj_pos.is_finite() and sec.has_method(&"get_spawn_focus"):
		var f: Variant = sec.call(&"get_spawn_focus")
		if f is Vector3 and (f as Vector3).is_finite() and f != Vector3.ZERO:
			_obj_pos = f
	if not _obj_pos.is_finite() and d is Dictionary and (d as Dictionary).get("center") is Vector3:
		_obj_pos = (d as Dictionary)["center"]


const COL_OBJ := Color(0.25, 0.9, 1.0, 1.0)


func _draw_sector(cam: Camera3D, vp: Vector2, margin: float) -> void:
	if _sector == null or not is_instance_valid(_sector):
		return
	var cpos := cam.global_position
	var inside := _sector.has_method(&"contains_point") and bool(_sector.call(&"contains_point", cpos))
	var head := "SECTOR: %s" % _sector_name.to_upper() if inside else "HEAD TO SECTOR: %s" % _sector_name.to_upper()
	var top := Vector2(vp.x * 0.5, vp.y * 0.16)
	if _obj_pos.is_finite():
		var wp := _obj_pos + Vector3(0, 2.5, 0)
		var dist := Vector2(cpos.x - wp.x, cpos.z - wp.z).length()
		head += "   ·   %dm" % int(dist)
		var behind := cam.is_position_behind(wp)
		var sp := Vector2.ZERO if behind else cam.unproject_position(wp)
		if not behind and sp.x > margin and sp.x < vp.x - margin and sp.y > margin and sp.y < vp.y - margin:
			_diamond(sp, 16.0, COL_OBJ)
			_label(sp + Vector2(0, -26), "OBJECTIVE  %dm" % int(dist), COL_OBJ)
		else:
			var local := cam.global_transform.affine_inverse() * wp
			var dir := Vector2(local.x, -local.y)
			if dir.length_squared() < 0.0001:
				dir = Vector2(0, 1)
			dir = dir.normalized()
			var ang := dir.angle()
			var pos := vp * 0.5 + Vector2(cos(ang) * (vp.x * 0.5 - margin), sin(ang) * (vp.y * 0.5 - margin))
			_arrow(pos, ang, 28.0, COL_OBJ)
			_label(pos - dir * 38.0, "OBJ %dm" % int(dist), COL_OBJ)
	_label(top, head, COL_OBJ, 28)
	if _obj_text != "":
		_label(top + Vector2(0, 32), _obj_text, Color(1, 1, 1, 0.95), 22)


func _on_draw() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not cam.current:
		return
	var vp := _canvas.size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	var cpos := cam.global_position
	var center := vp * 0.5
	var margin := 70.0
	_draw_sector(cam, vp, margin)
	var arrows: Array = []
	for e in _enemies:
		if not is_instance_valid(e) or not e.is_inside_tree():
			continue
		var boss := e.is_in_group(&"boss")
		var wp := e.global_position + Vector3(0, 3.2 if boss else 2.0, 0)
		var dist := cpos.distance_to(wp)
		var behind := cam.is_position_behind(wp)
		var sp := Vector2.ZERO if behind else cam.unproject_position(wp)
		var on_screen := not behind and sp.x > margin and sp.x < vp.x - margin and sp.y > margin and sp.y < vp.y - margin
		if on_screen:
			if dist <= ONSCREEN_RANGE_M or boss:
				var s := (14.0 if boss else 9.0) * clampf(40.0 / maxf(dist, 1.0), 0.6, 1.4)
				_diamond(sp, s, COL_BOSS if boss else COL_ENEMY)
				if boss:
					_label(sp + Vector2(0, -s - 8), "BOSS  %dm" % int(dist), COL_BOSS)
		elif dist <= ARROW_RANGE_M or boss:
			arrows.append([dist, e, boss, wp])
	arrows.sort_custom(func(a, b) -> bool: return (a[2] and not b[2]) or (a[2] == b[2] and a[0] < b[0]))
	var rx := vp.x * 0.5 - margin
	var ry := vp.y * 0.5 - margin
	for i in mini(arrows.size(), MAX_ARROWS):
		var a: Array = arrows[i]
		var wp: Vector3 = a[3]
		var local := cam.global_transform.affine_inverse() * wp
		var dir := Vector2(local.x, -local.y)
		if dir.length_squared() < 0.0001:
			dir = Vector2(0, 1)
		dir = dir.normalized()
		var ang := dir.angle()
		var pos := center + Vector2(cos(ang) * rx, sin(ang) * ry)
		var boss: bool = a[2]
		var col := COL_BOSS if boss else COL_ENEMY
		_arrow(pos, ang, 22.0 if boss else 16.0, col)
		_label(pos - dir * 30.0, ("BOSS %dm" if boss else "%dm") % int(a[0]), col)


func _diamond(p: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)])
	_canvas.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	_canvas.draw_polyline(pts, COL_OUTLINE, 2.0, true)


func _arrow(p: Vector2, ang: float, s: float, col: Color) -> void:
	var f := Vector2.from_angle(ang)
	var r := f.orthogonal()
	var pts := PackedVector2Array([p + f * s, p - f * s * 0.6 + r * s * 0.7, p - f * s * 0.25, p - f * s * 0.6 - r * s * 0.7])
	_canvas.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	_canvas.draw_polyline(pts, COL_OUTLINE, 2.0, true)


func _label(p: Vector2, text: String, col: Color, fs: int = 20) -> void:
	if _font == null:
		return
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := p + Vector2(-w * 0.5, 0)
	_canvas.draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, COL_OUTLINE)
	_canvas.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
