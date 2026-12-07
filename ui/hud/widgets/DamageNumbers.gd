extends "res://ui/hud/widgets/HudWidget.gd"
## World-anchored damage numbers: spawn(world_pos, amount, crit, shield).
## Each number is reprojected every frame, so it sticks to the world. It rises and drifts with an ease-out,
## then fades (~0.8 s). Rapid hits near the same spot merge into one accumulating number (Apex/Division
## style) that "pops" on every add. Crits are bigger and yellow, shield hits use the shield color and hull
## hits are off-white. Capped at MAX_LIVE.

const LIFE := 0.8
const MERGE_WINDOW := 0.7        # s since the last add during which hits merge
const MERGE_DIST := 1.1           # m
const MAX_LIVE := 40
const SIZE_NORMAL := 40
const SIZE_CRIT := 56

var _nums: Array = []             # {pos:Vector3, amount, crit, shield, age, since_add, pop, dir:float, screen:Vector2, vis:bool}
var _cam: Camera3D = null
var _enabled := true

func on_settings_changed() -> void:
	if hud != null:
		var st = hud.get("settings")
		if st is Dictionary:
			_enabled = bool(st.get("damage_numbers", true))
	if not _enabled:
		_nums.clear()
	queue_redraw()

func spawn(world_pos: Vector3, amount: float, crit: bool = false, shield: bool = false) -> void:
	if not _enabled or amount <= 0.0:
		return
	for n in _nums:
		if n.since_add < MERGE_WINDOW and (n.pos as Vector3).distance_to(world_pos) < MERGE_DIST:
			n.amount += amount
			n.since_add = 0.0
			n.age = minf(n.age, 0.12)            # restart the hold, keep current rise
			n.pop = 1.0
			n.crit = bool(n.crit) or crit   # sticky: crit once any merged hit crit
			n.shield = bool(n.shield) and shield   # stays shield-blue only while every merged hit was shield; any hull hit -> hull color
			n.pos = (n.pos as Vector3).lerp(world_pos, 0.25)
			queue_redraw()
			return
	if _nums.size() >= MAX_LIVE:
		_nums.pop_front()
	_nums.append({"pos": world_pos, "amount": amount, "crit": crit, "shield": shield, "age": 0.0, "since_add": 0.0,
		"pop": 1.0, "dir": randf_range(-1.0, 1.0), "screen": Vector2.ZERO, "vis": false})
	queue_redraw()

func apply_state(s: Dictionary) -> void:
	var c = s.get("camera", null)
	if c is Camera3D and is_instance_valid(c) and c.is_inside_tree():
		_cam = c
	else:
		_cam = get_viewport().get_camera_3d() if get_viewport() != null else null

func _process(delta: float) -> void:
	super(delta)
	if _nums.is_empty():
		return
	var i := _nums.size() - 1
	while i >= 0:
		var n: Dictionary = _nums[i]
		n.age += delta
		n.since_add += delta
		n.pop = maxf(0.0, n.pop - delta * 9.0)
		if n.age >= LIFE:
			_nums.remove_at(i)
		i -= 1
	var cam := _cam
	if cam == null or not is_instance_valid(cam):
		cam = get_viewport().get_camera_3d()
	for n in _nums:
		n.vis = false
		if cam != null and not cam.is_position_behind(n.pos):
			n.screen = cam.unproject_position(n.pos)
			n.vis = true
	queue_redraw()

func _draw() -> void:
	if _nums.is_empty():
		return
	var f := HS.font(&"bold")
	var shield_c := HS.sem(&"shield")
	var crit_c := HS.sem(&"crit")
	var hull_c := Color(1.0, 0.97, 0.9)                 # warm white (never grey)
	for n in _nums:
		if not n.vis:
			continue
		var t: float = n.age / LIFE
		var e := 1.0 - pow(1.0 - t, 3.0)                  # ease-out cubic
		var crit: bool = n.crit
		var p: Vector2 = n.screen + Vector2(float(n.dir) * 34.0 * e, -70.0 * e - 18.0)
		var alpha := 1.0 if t < 0.6 else clampf(1.0 - (t - 0.6) / 0.4, 0.0, 1.0)   # full alpha for the first 60 %
		var intro := clampf(n.age / 0.06, 0.0, 1.0)
		var sc := (1.0 + float(n.pop) * (0.55 if crit else 0.3)) * lerpf(0.6, 1.0, intro)
		var fs := SIZE_CRIT if crit else SIZE_NORMAL
		var col: Color = crit_c if crit else (shield_c if n.shield else hull_c)
		col.a = alpha
		var txt := str(int(round(float(n.amount))))
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_set_transform_matrix(Transform2D(0.0, Vector2(sc, sc), -0.22 if crit else 0.0, p))
		var base := Vector2(-w * 0.5, fs * 0.35)
		draw_string_outline(f, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0.02, 0.02, 0.03, 0.85 * alpha))
		draw_string(f, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		draw_set_transform_matrix(Transform2D.IDENTITY)
