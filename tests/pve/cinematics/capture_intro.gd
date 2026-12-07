extends SceneTree
## Cinematics capture (Worker A): boots the real match world (or a standalone plaza with
## --standalone), plays intro_boiler_down and saves PNG frames at representative shot times.
## Run through capture_intro.ps1 (takes .tools\capture.lock, Vulkan, Dummy audio).
## Args after "--": --out=<dir> --pc=<1..5> --standalone --shots=name@u,name@u ... --tag=<suffix>

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const DIRECTOR := "res://world/CutsceneDirector.gd"
const OVERLAY := "res://ui/CutsceneOverlay.gd"
const DEFAULT_SHOTS := [
	"establish_crane@0.85", "radio_cu@0.5", "reveal_medium@0.6", "lowdown_ots@0.5",
	"holo_insert@0.6", "bots_track@0.5", "shack_sign@0.6", "job_low@0.5", "grim_cu@0.5",
	"tower_tilt@0.9", "together_reverse@0.5", "handover_side@0.55", "drones_low@0.7",
	"grate_wide@0.8", "robots_low@0.6", "squad_react@0.5", "draw_push@0.6", "handback@0.5",
]

var _out := "res://build/captures/cinematics"
var _pc := 4
var _standalone := false
var _shots: Array = DEFAULT_SHOTS
var _tag := ""


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--pc="):
			_pc = clampi(int(a.substr(5)), 1, 5)
		elif a == "--standalone":
			_standalone = true
		elif a.begins_with("--shots="):
			_shots = Array(a.substr(8).split(",", false))
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out) if _out.begins_with("res://") else _out)
	var world: Node = null
	var dir: Node = null
	if not _standalone and ResourceLoader.exists(WORLD_SCENE):
		var ps: PackedScene = load(WORLD_SCENE)
		if ps != null:
			world = ps.instantiate()
			root.add_child(world)
			print("CAPTURE: world instanced, waiting for it to settle")
			await _frames(240)
			if world.has_method(&"get_cutscene_director"):
				dir = world.call(&"get_cutscene_director")
	if world == null:
		world = _build_standalone()
		root.add_child(world)
		await _frames(10)
	if dir == null:
		dir = (load(DIRECTOR) as Script).new()
		world.add_child(dir)
		dir.call(&"setup", world, null, null)
		print("CAPTURE: created own director")
	if dir.call(&"is_playing"):
		dir.call(&"skip_cutscene")
		await _frames(30)
	if not _has_overlay(dir):
		var ov_s: Script = load(OVERLAY)
		if ov_s != null and ov_s.can_instantiate():
			var ov: CanvasLayer = ov_s.new()
			root.add_child(ov)
			dir.call(&"set_overlay", ov)
	await _frames(5)

	var ok: bool = dir.call(&"play_cutscene", &"intro_boiler_down", {"player_count": _pc})
	print("CAPTURE: play -> %s total=%.2f mode=%s" % [ok, float(dir.call(&"get_total_duration")), "standalone" if _standalone else "world"])
	if not ok:
		quit(2)
		return
	var tl: Dictionary = dir.get(&"_tl")
	var shots: Array = tl.get("shots", [])
	var t_now := 0.0
	var idx := 0
	for spec: String in _shots:
		var parts: PackedStringArray = spec.split("@")
		var nm: String = parts[0]
		var u: float = float(parts[1]) if parts.size() > 1 else 0.5
		var target := -1.0
		for s: Dictionary in shots:
			if String(s["name"]) == nm:
				target = float(s["start"]) + float(s["dur"]) * u
		if target < 0.0:
			print("CAPTURE: no shot %s" % nm)
			continue
		var cur: float = float(dir.get(&"_t"))
		if target < cur:
			print("CAPTURE: skip %s (already past)" % nm)
			continue
		# Step in real-ish increments so events (lines, poses, sfx) fire in order.
		while float(dir.get(&"_t")) < target - 0.12 and bool(dir.call(&"is_playing")):
			dir.call(&"step_cutscene", minf(0.5, target - 0.1 - float(dir.get(&"_t"))))
			await process_frame
		await _frames(4)
		if not bool(dir.call(&"is_playing")):
			break
		var img: Image = root.get_viewport().get_texture().get_image()
		idx += 1
		var path := "%s/intro_%02d_%s%s.png" % [_out, idx, nm, _tag]
		var gp: String = ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
		img.save_png(gp)
		print("CAPTURE_SHOT: %s t=%.2f shot=%d" % [gp, float(dir.get(&"_t")), int(dir.call(&"get_current_shot_index"))])
	if bool(dir.call(&"is_playing")):
		dir.call(&"skip_cutscene")
	await _frames(3)
	print("CAPTURE: done")
	quit(0)


func _has_overlay(dir: Node) -> bool:
	var o: Variant = dir.get(&"_overlay")
	return o != null and is_instance_valid(o)


## Standalone plaza: the real procgen Bell Tower (+ its brick plaza) when it loads, else a box
## stand-in; plus cheap dressing (paving ring, lamps, benches, hedges, trees) that stands in for
## the real campus around it. Props keep clear of the director's stage set positions.
func _build_standalone() -> Node3D:
	var w := Node3D.new()
	w.name = "StandalonePlaza"
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-40, 30, 0)
	w.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.43, 0.4)
	ground.material_override = gm
	w.add_child(ground)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(400, 1, 400)
	cs.shape = bs
	cs.position.y = -0.5
	sb.add_child(cs)
	w.add_child(sb)
	gm.albedo_color = Color(0.27, 0.33, 0.19)
	var real_tower: Node3D = null
	var btb: Variant = load("res://procgen/BellTowerBuilder.gd")
	if btb is GDScript and (btb as GDScript).can_instantiate():
		var built: Variant = (btb as GDScript).call(&"build")
		if built is Node3D:
			real_tower = built
	if real_tower != null:
		w.add_child(real_tower)
		print("CAPTURE_TOWER real BellTowerBuilder")
	else:
		var tower := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(7.6, 48.8, 7.6)
		tower.mesh = bm
		tower.material_override = _pmat(Color(0.55, 0.27, 0.2), 0.9)
		tower.position = Vector3(0, 24.4, 0)
		tower.rotation_degrees.y = 45
		tower.name = "BellTower"
		w.add_child(tower)
		print("CAPTURE_TOWER fallback box")
	_dress_plaza(w)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.7, 48)
	w.add_child(cam)
	cam.make_current()
	return w


func _pmat(c: Color, rough: float, emit: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m


func _prop(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	parent.add_child(mi)
	return mi


## Cheap plaza dressing. Keep-out zones (director stage): squad/fence x -7..7 z 33..49,
## shack/bot lane x 14..32 z 15..32, robot berm + approach x 12..37 z 29..57.
func _dress_plaza(w: Node3D) -> void:
	var props := Node3D.new()
	props.name = "PlazaProps"
	w.add_child(props)
	# Pale stone paving ring around the tower base.
	var ring := CylinderMesh.new()
	ring.top_radius = 10.0
	ring.bottom_radius = 10.0
	ring.height = 0.06
	ring.radial_segments = 48
	_prop(props, ring, _pmat(Color(0.72, 0.69, 0.62), 0.8), Vector3(0, 0.03, 0))
	var inner := CylinderMesh.new()
	inner.top_radius = 7.0
	inner.bottom_radius = 7.0
	inner.height = 0.07
	inner.radial_segments = 48
	_prop(props, inner, _pmat(Color(0.5, 0.25, 0.2), 0.85), Vector3(0, 0.035, 0))
	# Lamp posts: a ring around the tower + a pair of rows along the walk south toward the squad.
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.09
	pole.height = 4.2
	var bulb := SphereMesh.new()
	bulb.radius = 0.22
	bulb.height = 0.44
	var pole_m := _pmat(Color(0.08, 0.09, 0.1), 0.5)
	var bulb_m := _pmat(Color(1.0, 0.82, 0.55), 0.3, 3.0)
	var lamps: Array[Vector3] = []
	for i in 8:
		var a: float = float(i) * TAU / 8.0 + 0.39
		lamps.append(Vector3(cos(a) * 13.0, 0, sin(a) * 13.0))
	for z in [19.0, 27.0]:
		lamps.append(Vector3(-9.0, 0, z))
		lamps.append(Vector3(9.0, 0, z))
	for p in lamps:
		_prop(props, pole, pole_m, p + Vector3(0, 2.1, 0))
		_prop(props, bulb, bulb_m, p + Vector3(0, 4.3, 0))
	# Benches beside the walk lamps.
	var seat := BoxMesh.new()
	seat.size = Vector3(0.5, 0.08, 1.8)
	var leg := BoxMesh.new()
	leg.size = Vector3(0.45, 0.42, 0.08)
	var wood := _pmat(Color(0.33, 0.22, 0.13), 0.8)
	for p in [Vector3(-9.8, 0, 23.0), Vector3(9.8, 0, 23.0), Vector3(-15.0, 0, 3.0), Vector3(3.0, 0, -15.0)]:
		_prop(props, seat, wood, p + Vector3(0, 0.45, 0))
		_prop(props, leg, pole_m, p + Vector3(0, 0.21, 0.75))
		_prop(props, leg, pole_m, p + Vector3(0, 0.21, -0.75))
	# Clipped hedges framing the walk west of the squad and around the north side.
	var hedge := BoxMesh.new()
	hedge.size = Vector3(1.0, 0.9, 6.0)
	var leaf := _pmat(Color(0.16, 0.26, 0.11), 0.95)
	for z in [16.0, 24.0, 31.0, 38.0, 45.0, 52.0]:
		_prop(props, hedge, leaf, Vector3(-11.5, 0.45, z))
	for x in [-20.0, -12.0, 12.0, 20.0]:
		_prop(props, hedge, leaf, Vector3(x, 0.45, -18.0), PI * 0.5)
	# Trees: trunk + two-lobe canopy, scattered outside the stage zones.
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.28
	trunk.height = 3.2
	var canopy := SphereMesh.new()
	canopy.radius = 2.4
	canopy.height = 3.8
	var bark := _pmat(Color(0.22, 0.16, 0.11), 0.9)
	var crown := _pmat(Color(0.2, 0.3, 0.13), 0.95)
	var trees: Array[Vector3] = [
		Vector3(-17, 0, 12), Vector3(-19, 0, 28), Vector3(-16, 0, 42), Vector3(-21, 0, 55),
		Vector3(-28, 0, 20), Vector3(-30, 0, 40), Vector3(-24, 0, -6), Vector3(-15, 0, -26),
		Vector3(0, 0, -30), Vector3(16, 0, -26), Vector3(26, 0, -8), Vector3(36, 0, 6),
		Vector3(44, 0, 30), Vector3(47, 0, 44), Vector3(43, 0, 58), Vector3(8, 0, 62),
		Vector3(-6, 0, 64), Vector3(22, 0, 66),
	]
	for i in trees.size():
		var p: Vector3 = trees[i]
		var s: float = 0.85 + 0.3 * fmod(float(i) * 0.618, 1.0)
		var t := _prop(props, trunk, bark, p + Vector3(0, 1.6 * s, 0))
		t.scale = Vector3.ONE * s
		var c := _prop(props, canopy, crown, p + Vector3(0, 4.4 * s, 0))
		c.scale = Vector3(1.0, 0.9, 1.0) * s
		var c2 := _prop(props, canopy, crown, p + Vector3(0.9, 5.3 * s, 0.4))
		c2.scale = Vector3.ONE * 0.65 * s
