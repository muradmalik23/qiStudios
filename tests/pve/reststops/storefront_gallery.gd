extends SceneTree
## Storefront gallery / screenshot harness (REST STOPS team).
## Vulkan run (hold .tools\capture.lock!):
##   Godot_v4.6.3-stable_win64_console.exe --audio-driver Dummy --path . --resolution 1600x900 \
##       -s res://tests/pve/reststops/storefront_gallery.gd -- --stops=ford,chickfila_frieda_parker --out=build/logs/reststops/shots
## Headless (build-only smoke test, no PNG): add --headless; exits 0 if every stop built without errors.
## Options: --stops=all|id,id  --out=DIR  --view=front|angle|both  --night

const REGISTRY := "res://gameplay/reststops/storefronts/StorefrontRegistry.gd"
const STOPS_JSON := "res://data/reststops/stops.json"

var _stops: Array = []
var _out_dir: String = "build/logs/reststops/shots"
var _views: Array = ["front", "angle"]
var _night: bool = false
var _headless: bool = false


func _initialize() -> void:
	_headless = DisplayServer.get_name() == "headless"
	var ids: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--stops="):
			ids = Array(a.substr(8).split(",", false))
		elif a.begins_with("--out="):
			_out_dir = a.substr(6)
		elif a.begins_with("--view="):
			var v: String = a.substr(7)
			_views = ["front", "angle"] if v == "both" else [v]
		elif a == "--night":
			_night = true
	var all_stops: Array = _load_stops()
	if ids.is_empty() or ids.has("all"):
		_stops = all_stops
	else:
		for s: Variant in all_stops:
			if s is Dictionary and ids.has(str(s.get("id", ""))):
				_stops.append(s)
	if _stops.is_empty():
		print("FAIL: no stops matched %s" % [ids])
		quit(1)
		return
	_run.call_deferred()


func _load_stops() -> Array:
	if FileAccess.file_exists(STOPS_JSON):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(STOPS_JSON))
		if parsed is Dictionary and parsed.get("stops", null) is Array:
			return parsed["stops"]
	print("WARN: stops.json missing; using sample stops")
	return [
		{"id": "ford", "kind": "dining_court", "display_name": "Ford Dining Court",
			"signage": {"title": "FORD", "subtitle": "DINING COURT", "style": "ford",
				"colors": {"primary": "#CFB991", "secondary": "#1B1B1B", "accent": "#8E6F3E", "neon": "#FF4040"}},
			"menu_board": ["BoilerQ Brisket ..... 150 BB", "Med-Kit ..... 200 BB"]},
		{"id": "chickfila_frieda_parker", "kind": "brand", "display_name": "Chick-fil-A",
			"signage": {"title": "Chick-fil-A", "subtitle": "Frieda Parker Hall", "style": "chickfila",
				"colors": {"primary": "#E51636", "secondary": "#FFFFFF", "accent": "#DD0031", "neon": "#FF2D4B"}},
			"menu_board": ["Chicken Armor ..... 250 BB"]},
	]


func _setup_env(root3d: Node3D) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	if _night:
		psm.sky_top_color = Color(0.02, 0.03, 0.08)
		psm.sky_horizon_color = Color(0.12, 0.1, 0.16)
		psm.ground_horizon_color = Color(0.08, 0.07, 0.1)
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.35 if _night else 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.ssao_enabled = true
	we.environment = env
	root3d.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_energy = 0.08 if _night else 1.25
	sun.shadow_enabled = true
	root3d.add_child(sun)
	# ground + generic brick facade so builders are judged in context
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.41, 0.39)
	gm.roughness = 0.95
	g.material_override = gm
	root3d.add_child(g)


func _build_facade(parent: Node3D) -> void:
	var wall := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(34, 13, 1.0)
	wall.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.27, 0.2)
	m.roughness = 0.9
	wall.material_override = m
	wall.position = Vector3(0, 6.5, -0.5)
	parent.add_child(wall)
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(2.4, 2.8, 0.1)
	door.mesh = dm
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.1, 0.12, 0.14)
	dmat.metallic = 0.5
	door.material_override = dmat
	door.position = Vector3(0, 1.4, 0.02)
	parent.add_child(door)


func _run() -> void:
	var reg: GDScript = load(REGISTRY)
	var errors: int = 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join(_out_dir))
	for stop: Dictionary in _stops:
		var sid: String = str(stop.get("id", "stop"))
		var root3d := Node3D.new()
		root3d.name = "Gallery_" + sid
		get_root().add_child(root3d)
		_setup_env(root3d)
		var front := Node3D.new()
		front.name = "Storefront"
		root3d.add_child(front)
		_build_facade(front)
		var t0: int = Time.get_ticks_usec()
		var anchors: Dictionary = reg.build_for(front, stop)
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		var nodes: int = _count(front)
		print("BUILT: %s builder=%s nodes=%d build_ms=%.1f anchors=%s" % [sid, reg.builder_path_for(stop).get_file(), nodes, ms, anchors.keys()])
		if nodes < 10:
			print("FAIL: %s storefront too sparse (%d nodes)" % [sid, nodes])
			errors += 1
		_mark_anchors(front, anchors)
		if not _headless:
			var cam := Camera3D.new()
			cam.fov = 60.0
			root3d.add_child(cam)
			for v: String in _views:
				if v == "front":
					cam.position = Vector3(0, 2.2, 21.0)
					cam.look_at(Vector3(0, 3.0, 2.0))
				else:
					cam.position = Vector3(13.0, 3.0, 17.0)
					cam.look_at(Vector3(0, 2.5, 3.0))
				cam.make_current()
				for _i in 8:
					await process_frame
				await RenderingServer.frame_post_draw
				var img: Image = get_root().get_texture().get_image()
				var path: String = ProjectSettings.globalize_path("res://").path_join(_out_dir).path_join("storefront_%s_%s%s.png" % [sid, v, "_night" if _night else ""])
				img.save_png(path)
				print("SHOT: " + path)
		root3d.queue_free()
		await process_frame
	if errors == 0:
		print("PASS: storefront gallery built %d stops" % _stops.size())
	quit(1 if errors > 0 else 0)


func _mark_anchors(parent: Node3D, anchors: Dictionary) -> void:
	# tiny colored posts so reviewers can see where gameplay nodes will stand (gallery only)
	for k: Variant in anchors.keys():
		var t: Variant = anchors[k]
		if t is Transform3D:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.06
			cm.bottom_radius = 0.06
			cm.height = 0.25
			mi.mesh = cm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color.CYAN
			m.emission_enabled = true
			m.emission = Color.CYAN
			mi.material_override = m
			mi.position = (t as Transform3D).origin + Vector3(0, 0.12, 0)
			parent.add_child(mi)


func _count(n: Node) -> int:
	var c: int = 1
	for ch: Node in n.get_children():
		c += _count(ch)
	return c
