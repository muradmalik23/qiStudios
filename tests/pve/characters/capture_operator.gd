extends SceneTree
## Vulkan visual check for OperatorCharacter (non-headless; run via capture_operator.ps1 which holds
## .tools\capture.lock). Stages 5 operators per sheet with real ViewmodelFactory world models and
## saves PNGs to build/captures/characters/<sheet>.png, then quits.
## User args (after --): sheet=<name> to capture one sheet only.

const OC := preload("res://entities/characters/OperatorCharacter.gd")
const VF := preload("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
const OUT_DIR := "res://build/captures/characters/"
const DT := 1.0 / 60.0

var _ops: Array[Node3D] = []
var _cam: Camera3D
var _sheets: Array[Dictionary] = []
var _si := -1
var _frame := 0
var _busy := false
var _only := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("sheet="):
			_only = a.substr(6)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.42, 0.6)
	sky_mat.sky_horizon_color = Color(0.7, 0.68, 0.66)
	sky_mat.ground_horizon_color = Color(0.4, 0.38, 0.36)
	sky_mat.ground_bottom_color = Color(0.12, 0.12, 0.12)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -140, 0)
	sun.light_energy = 1.6
	sun.light_color = Color(1.0, 0.94, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.35, 0.33)
	gm.roughness = 0.92
	ground.material_override = gm
	world.add_child(ground)
	for i in 5:
		var c: Node3D = OC.new()
		world.add_child(c)
		c.position = Vector3(-3.2 + i * 1.6, 0, 0)
		c.call("set_auto_advance", false)
		c.call("build", i, OC.PALETTE[i])
		_ops.append(c)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	world.add_child(_cam)
	_cam.make_current()
	_define_sheets()


func _w(id: StringName) -> Node3D:
	return VF.build_world_model(id)


func _reset_all() -> void:
	for c in _ops:
		c.call("set_life", 0)
		c.call("set_seated", false)
		c.call("set_reviving", false)
		c.call("set_aim", 0.0, 0.0)
		c.call("set_motion", Vector3.ZERO, true, false, false, false)
		c.rotation = Vector3(0, deg_to_rad(180.0 + 30.0), 0)


func _define_sheets() -> void:
	var front := [Vector3(1.2, 1.5, 7.2), Vector3(0, 0.95, 0)]
	_sheets = [
		{"name": "locomotion", "cam": front, "frames": 70, "setup": func(i: int, c: Node3D) -> void:
			var w := [&"zucrow_carbine", &"tesla_arc_rifle", &"cryo_scatter_12", &"zucrow_carbine", &"coil_nailer_2k1"][i] as StringName
			c.call("set_weapon_model", _w(w), w)
			var v := [Vector3.ZERO, Vector3(0, 0, -1.4), Vector3(0, 0, -6.2), Vector3(0, 0, -10.4), Vector3(0, 0, -3.6)][i] as Vector3
			c.call("set_motion", v, true, i == 3, i == 4, false),
		},
		{"name": "directional", "cam": front, "frames": 70, "setup": func(i: int, c: Node3D) -> void:
			c.call("set_weapon_model", _w(&"zucrow_carbine"), &"zucrow_carbine")
			var v := [Vector3(6.2, 0, 0), Vector3(-6.2, 0, 0), Vector3(0, 0, 6.2), Vector3(4.4, 0, -4.4), Vector3(-2.5, 0, 2.5)][i] as Vector3
			c.call("set_motion", v, true, false, i == 4, false),
		},
		{"name": "aim_fire", "cam": front, "frames": 60, "setup": func(i: int, c: Node3D) -> void:
			var w := [&"zucrow_carbine", &"zucrow_carbine", &"cryo_scatter_12", &"tesla_arc_rifle", &"slide_rule_sidearm"][i] as StringName
			c.call("set_weapon_model", _w(w), w)
			c.call("set_aim", [1.1, -0.9, 0.0, 0.0, 0.25][i], 0.0),
		 "late": func(i: int, c: Node3D, f: int) -> void:
			if i == 2 and f == 57:
				c.call("play_fire", 1.0)
			if i == 3 and f == 20:
				c.call("play_reload", 2.0)
			if i == 4 and f == 57:
				c.call("play_fire", 1.0),
		},
		{"name": "states", "cam": [Vector3(1.0, 2.1, 6.4), Vector3(0, 0.55, 0)], "frames": 160, "setup": func(i: int, c: Node3D) -> void:
			var w := [&"slide_rule_sidearm", &"slide_rule_sidearm", &"zucrow_carbine", &"zucrow_carbine", &"zucrow_carbine"][i] as StringName
			c.call("set_weapon_model", _w(w), w)
			match i:
				0:
					c.call("set_life", 1)
				1:
					c.call("set_life", 1)
					c.call("set_motion", Vector3(0, 0, -1.5), true, false, false, false)
				2:
					c.call("set_seated", true, &"low")
				3:
					c.call("set_reviving", true)
				4:
					c.call("set_life", 2),
		},
		{"name": "seats", "cam": front, "frames": 60, "setup": func(i: int, c: Node3D) -> void:
			c.call("set_weapon_model", _w(&"zucrow_carbine"), &"zucrow_carbine")
			var prof: Variant = [&"upright", &"low", &"straddle", {"hip_h": 0.55, "recline": 0.25, "arms": &"wheel"}, &"upright"][i]
			if i == 4:
				c.call("set_motion", Vector3(0, 0, -14.5), true, false, true, true)
			else:
				c.call("set_seated", true, prof),
		},
		{"name": "hands_side", "cam": [Vector3(5.5, 1.45, -0.6), Vector3(0, 1.25, 0)], "frames": 60, "rot": 90.0, "setup": func(i: int, c: Node3D) -> void:
			var w := [&"zucrow_carbine", &"cryo_scatter_12", &"slide_rule_sidearm", &"lorentz_railgun", &"boilermaker_sledge"][i] as StringName
			c.call("set_weapon_model", _w(w), w),
		},
		{"name": "hands_close", "cam": [Vector3(-2.2, 1.55, 1.3), Vector3(-2.9, 1.3, 0)], "frames": 60, "setup": func(i: int, c: Node3D) -> void:
			var w := [&"zucrow_carbine", &"slide_rule_sidearm", &"cryo_scatter_12", &"zucrow_carbine", &"zucrow_carbine"][i] as StringName
			c.call("set_weapon_model", _w(w), w),
		},
		{"name": "lobby", "cam": front, "frames": 90, "setup": func(i: int, c: Node3D) -> void:
			c.call("set_weapon_model", _w(&"zucrow_carbine"), &"zucrow_carbine")
			c.call("play_pose", [&"idle", &"look_up", &"lobby_idle", &"lobby_ready", &"lobby_inspect"][i]),
		},
	]
	if _only != "":
		_sheets = _sheets.filter(func(s: Dictionary) -> bool: return s["name"] == _only)


func _start_sheet() -> void:
	_reset_all()
	var s := _sheets[_si]
	var cam: Array = s["cam"]
	_cam.look_at_from_position(cam[0], cam[1])
	for i in _ops.size():
		if s.has("rot"):
			_ops[i].rotation = Vector3(0, deg_to_rad(float(s["rot"])), 0)
		(s["setup"] as Callable).call(i, _ops[i])
	_frame = 0


func _process(_delta: float) -> bool:
	if _busy:
		return false
	if _si < 0 or _frame >= int(_sheets[_si]["frames"]):
		if _si >= 0:
			_shot(String(_sheets[_si]["name"]))
			return false
		_si = 0
		if _sheets.is_empty():
			quit(1)
			return false
		_start_sheet()
	var s := _sheets[_si]
	for i in _ops.size():
		if s.has("late"):
			(s["late"] as Callable).call(i, _ops[i], _frame)
		_ops[i].call("advance", DT)
	_frame += 1
	return false


func _shot(file: String) -> void:
	_busy = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := OUT_DIR + file + ".png"
	img.save_png(path)
	print("CAPTURE: saved ", ProjectSettings.globalize_path(path))
	_si += 1
	if _si >= _sheets.size():
		for c in _ops:
			c.queue_free()
		quit(0)
		return
	_start_sheet()
	_busy = false
