extends SceneTree
## Art-retail gallery: HFS retail + PMU food hall storefronts, BusStopProp and MapIconBuilder (REST STOPS team).
## Uses data/reststops/stops.json when present (falls back to the builders' sample_stops()).
## Headless:  Godot --headless --audio-driver Dummy --path . -s res://tests/pve/reststops/props_gallery.gd -- --stops=all
## Vulkan (hold .tools\capture.lock): add --resolution 1600x900 and drop --headless; PNGs -> --out=DIR.
## Options: --stops=all|id,id  --out=DIR  --view=front|angle|both|far|props|all  --night  --no-props
## Checks per stop: nodes <= 350, OmniLight3D <= 3 (no shadows), no collider in the door lane
## (x in [-1.4,1.4], z in [0,2], y < 2.2), build_ms < 30 (warn only in Vulkan runs).

const REGISTRY := "res://gameplay/reststops/storefronts/StorefrontRegistry.gd"
const HFS := "res://gameplay/reststops/storefronts/HfsRetailFront.gd"
const FOOD := "res://gameplay/reststops/storefronts/FoodHallFront.gd"
const BUS := "res://gameplay/reststops/storefronts/BusStopProp.gd"
const ICON := "res://gameplay/reststops/storefronts/MapIconBuilder.gd"
const STOPS_JSON := "res://data/reststops/stops.json"
const MY_STYLES := ["on_the_go", "petes_za", "onebowl", "sushi_boss", "burrow", "famous_franks", "scoops", "harrison_grill", "pmu_food_hall"]

var _stops: Array = []
var _out_dir: String = "build/logs/reststops/shots"
var _views: Array = ["front", "angle"]
var _night: bool = false
var _headless: bool = false
var _props: bool = true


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
			if v == "both":
				_views = ["front", "angle"]
			elif v == "all":
				_views = ["front", "angle", "far", "props"]
			else:
				_views = Array(v.split(",", false))
		elif a == "--night":
			_night = true
		elif a == "--no-props":
			_props = false
	var all_stops: Array = _load_stops()
	for s: Variant in all_stops:
		if not (s is Dictionary):
			continue
		var sid: String = str(s.get("id", ""))
		var sg: Dictionary = s.get("signage", {}) if s.get("signage", {}) is Dictionary else {}
		var mine: bool = MY_STYLES.has(str(sg.get("style", "")))
		if (ids.is_empty() or ids.has("all")) and mine:
			_stops.append(s)
		elif ids.has(sid):
			_stops.append(s)
	if _stops.is_empty():
		print("FAIL: no stops matched %s" % [ids])
		quit(1)
		return
	_run.call_deferred()


func _load_stops() -> Array:
	var out: Array = []
	var seen := {}
	if FileAccess.file_exists(STOPS_JSON):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(STOPS_JSON))
		var arr: Variant = parsed.get("stops", null) if parsed is Dictionary else parsed
		if arr is Array:
			for s: Variant in arr:
				if s is Dictionary:
					out.append(s)
					seen[str(s.get("id", ""))] = true
	else:
		print("WARN: stops.json missing; using builder sample stops")
	# fill any of my test ids not present in stops.json with builder samples
	var samples: Array = (load(HFS) as GDScript).call("sample_stops")
	samples.append_array((load(FOOD) as GDScript).call("sample_stops"))
	for s: Dictionary in samples:
		if not seen.has(str(s["id"])):
			print("INFO: using sample dict for %s" % s["id"])
			out.append(s)
	return out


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
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.41, 0.39)
	gm.roughness = 0.95
	g.material_override = gm
	root3d.add_child(g)


func _build_facade(parent: Node3D, wide: bool) -> void:
	var wall := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(40 if wide else 34, 13, 1.0)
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
	var bus_scr: GDScript = load(BUS)
	var icon_scr: GDScript = load(ICON)
	var errors: int = 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join(_out_dir))
	var captured: Array = []
	for s: Dictionary in _stops:
		var sg: Dictionary = s.get("signage", {}) if s.get("signage", {}) is Dictionary else {}
		captured.append(str(s.get("display_name", sg.get("title", s.get("id", "")))))
	for stop: Dictionary in _stops:
		var sid: String = str(stop.get("id", "stop"))
		var root3d := Node3D.new()
		root3d.name = "Gallery_" + sid
		get_root().add_child(root3d)
		_setup_env(root3d)
		var front := Node3D.new()
		front.name = "Storefront"
		root3d.add_child(front)
		var t0: int = Time.get_ticks_usec()
		var anchors: Dictionary = reg.build_for(front, stop)
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		var nodes: int = _count(front) - 1
		# warm rebuild (meshes/fonts/materials cached; off-tree) — the steady-state cost of a second instance
		var warm := Node3D.new()
		var tw: int = Time.get_ticks_usec()
		reg.build_for(warm, stop)
		var warm_ms: float = float(Time.get_ticks_usec() - tw) / 1000.0
		warm.free()
		var lights: Array = []
		_collect_lights(front, lights)
		var shadowed: int = 0
		for l: OmniLight3D in lights:
			if l.shadow_enabled:
				shadowed += 1
		var lane: Array = _door_lane_hits(front)
		var shutter: Node = front.get_node_or_null("Shutter")
		print("BUILT: %s builder=%s nodes=%d build_ms=%.1f warm_ms=%.1f omni=%d lane_hits=%d shutter=%s" % [sid, reg.builder_path_for(stop).get_file(),
			nodes, ms, warm_ms, lights.size(), lane.size(), shutter != null])
		if nodes > 350:
			print("FAIL: %s node budget exceeded (%d > 350)" % [sid, nodes])
			errors += 1
		if nodes < 10:
			print("FAIL: %s too sparse" % sid)
			errors += 1
		if lights.size() > 3 or shadowed > 0:
			print("FAIL: %s light budget (omni=%d shadowed=%d)" % [sid, lights.size(), shadowed])
			errors += 1
		if not lane.is_empty():
			print("FAIL: %s colliders block the door lane: %s" % [sid, lane])
			errors += 1
		if bool(stop.get("closed_sundays", false)) and (shutter == null or (shutter as Node3D).visible):
			print("FAIL: %s closed_sundays but no hidden Shutter" % sid)
			errors += 1
		for k: String in ["counter", "clerk", "heal", "workbench", "terminal", "bus", "respawn", "shop_menu_board"]:
			if not (anchors.get(k, null) is Transform3D):
				print("FAIL: %s missing anchor %s" % [sid, k])
				errors += 1
		if ms > 30.0:
			print("WARN: %s build_ms %.1f > 30 (cold; warm %.1f)" % [sid, ms, warm_ms])
		_build_facade(root3d, str(sid) == "pmu_food_hall")
		if _props:
			var t1: int = Time.get_ticks_usec()
			var bus: Node3D = bus_scr.call("build", front, {"captured_stops": captured}, anchors["bus"])
			var icon: Node3D = icon_scr.call("build", front, stop, float(anchors.get("icon_height", 12.0)))
			icon_scr.call("set_state", icon, ["open", "capturing", "occupied", "raided", "closed"][_stops.find(stop) % 5])
			print("PROPS: %s bus_nodes=%d icon_nodes=%d props_ms=%.1f" % [sid, _count(bus), _count(icon), float(Time.get_ticks_usec() - t1) / 1000.0])
		if not _headless:
			var cam := Camera3D.new()
			cam.fov = 60.0
			root3d.add_child(cam)
			var bus_xf: Transform3D = anchors["bus"]
			for v: String in _views:
				match v:
					"front":
						cam.position = Vector3(0, 2.2, 21.0)
						cam.look_at(Vector3(0, 3.0, 2.0))
					"angle":
						# opposite side from the bus shelter so it doesn't block the storefront
						var side: float = -1.0 if bus_xf.origin.x > 0.0 else 1.0
						if sid == "pmu_food_hall":
							cam.position = Vector3(side * 17.0, 4.0, 22.0)
						else:
							cam.position = Vector3(side * 13.0, 3.0, 17.0)
						cam.look_at(Vector3(0, 2.8, 3.0))
					"far":
						cam.position = Vector3(-14.0, 2.0, 38.0)
						cam.look_at(Vector3(0, 5.0, 0.0))
					"props":
						var bp: Vector3 = bus_xf.origin
						cam.position = bp + Vector3(-5.0 if bp.x > 0.0 else 5.0, 2.4, 7.0)
						cam.look_at(bp + Vector3(0, 1.6, 0))
					"close":
						cam.position = Vector3(-2.0, 1.8, 9.0)
						cam.look_at(Vector3(2.0, 2.0, 2.0))
					"icon":
						cam.position = Vector3(0, 9.0, 34.0)
						cam.look_at(Vector3(0, 9.0, 0.0))
				cam.make_current()
				for _i in 8:
					await process_frame
				await RenderingServer.frame_post_draw
				var img: Image = get_root().get_texture().get_image()
				var path: String = ProjectSettings.globalize_path("res://").path_join(_out_dir).path_join("retail_%s_%s%s.png" % [sid, v, "_night" if _night else ""])
				img.save_png(path)
				print("SHOT: " + path)
		root3d.queue_free()
		await process_frame
	if errors == 0:
		print("PASS: props gallery built %d stops" % _stops.size())
	else:
		print("FAIL: %d errors" % errors)
	quit(1 if errors > 0 else 0)


func _collect_lights(n: Node, out: Array) -> void:
	if n is OmniLight3D:
		out.append(n)
	for ch: Node in n.get_children():
		_collect_lights(ch, out)


## Returns names of static colliders intersecting the door lane box (in the storefront local frame).
func _door_lane_hits(front: Node3D) -> Array:
	var lane := AABB(Vector3(-1.4, 0.05, 0.0), Vector3(2.8, 2.15, 2.0))
	var hits: Array = []
	var stack: Array = [front]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch: Node in n.get_children():
			stack.append(ch)
		if n is CollisionShape3D and (n as CollisionShape3D).shape is BoxShape3D:
			var cs := n as CollisionShape3D
			var sz: Vector3 = (cs.shape as BoxShape3D).size
			var xf: Transform3D = front.global_transform.affine_inverse() * cs.global_transform
			var box := AABB(-sz * 0.5, sz)
			if lane.intersects(xf * box):
				hits.append(str(cs.get_parent().get_parent().name) + "/" + str(cs.get_parent().name))
	return hits


func _count(n: Node) -> int:
	var c: int = 1
	for ch: Node in n.get_children():
		c += _count(ch)
	return c
