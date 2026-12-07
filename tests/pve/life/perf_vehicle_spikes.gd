extends SceneTree
## Life perf: worst single-frame cost of drivable-vehicle events in the real world (headless host).
## Scenarios: initial spawn of all director vehicles, dormancy enter/wake transitions,
## vehicle explode + wreck despawn, director respawn (live path, throttled).
## Run: tests/pve/life/perf_vehicle_spikes.ps1
## The VehicleSpawnDirector's own _process is disabled and ticked by this bench (timed), so per frame:
##   life  = director tick + staged visual build stage(s) + VehicleController self time (_process/_physics)
##   dir / build / vc = those parts' per-frame max
##   wall_max / wall_med = frame wall time max and median (noisy on a loaded box, includes the whole world)

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const VC_PATH := "res://entities/vehicles/VehicleController.gd"
const DT := 1.0 / 60.0

var _vc: GDScript = null
var _director: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _vc_usec() -> int:
	return int(_vc.get(&"perf_proc_usec")) + int(_vc.get(&"perf_phys_usec"))


func _build_usec() -> int:
	return int(_vc.get(&"perf_build_usec"))


## Tick the director manually (timed). Returns usec.
func _tick_dir() -> int:
	if _director == null or not is_instance_valid(_director):
		return 0
	var t0: int = Time.get_ticks_usec()
	_director.call(&"_process", DT)
	return Time.get_ticks_usec() - t0


## Sample n frames: per-frame life cost split + wall time.
func _window(n: int) -> Dictionary:
	_vc.set(&"perf_max_call_usec", 0)
	_vc.set(&"perf_max_call_info", "")
	var m := {"life": 0, "dir": 0, "build": 0, "vc": 0}
	var walls: Array = []
	var last_vc: int = _vc_usec()
	var last_b: int = _build_usec()
	var last_t: int = Time.get_ticks_usec()
	for _i: int in range(n):
		var d_dir: int = _tick_dir()
		await process_frame
		var now_vc: int = _vc_usec()
		var now_b: int = _build_usec()
		var now_t: int = Time.get_ticks_usec()
		var d_vc: int = now_vc - last_vc
		var d_b: int = now_b - last_b
		m["dir"] = maxi(m["dir"], d_dir)
		m["build"] = maxi(m["build"], d_b)
		m["vc"] = maxi(m["vc"], d_vc)
		m["life"] = maxi(m["life"], d_dir + d_b + d_vc)
		walls.append(now_t - last_t)
		last_vc = now_vc
		last_b = now_b
		last_t = now_t
	walls.sort()
	return {
		"life": float(m["life"]) / 1000.0, "dir": float(m["dir"]) / 1000.0,
		"build": float(m["build"]) / 1000.0, "vc": float(m["vc"]) / 1000.0,
		"wall_max": float(walls[walls.size() - 1]) / 1000.0,
		"wall_med": float(walls[walls.size() / 2]) / 1000.0,
		"max_call": "%.3f ms [%s]" % [float(int(_vc.get(&"perf_max_call_usec"))) / 1000.0, str(_vc.get(&"perf_max_call_info"))],
	}


func _p(label: String, w: Dictionary, extra: String = "") -> void:
	print("SPIKE %-20s life_max=%.3f ms (dir=%.3f build=%.3f vc=%.3f)  wall_max=%.2f wall_med=%.2f  %s  max_vc_call=%s" % [
		label, w["life"], w["dir"], w["build"], w["vc"], w["wall_max"], w["wall_med"], extra, w["max_call"]])


func _vehicles(world: Node) -> Array:
	var out: Array = []
	var cont: Node = world.get_node_or_null("Vehicles")
	if cont == null:
		return out
	for c: Node in cont.get_children():
		if c.get_script() == _vc and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _player_pos(world: Node) -> Vector3:
	var players: Node = world.get_node_or_null("Players")
	if players != null and players.get_child_count() > 0 and players.get_child(0) is Node3D:
		return (players.get_child(0) as Node3D).global_position
	return Vector3.ZERO


func _marks() -> String:
	var marks: Dictionary = _vc.get(&"perf_marks")
	var ml: String = ""
	for k: Variant in marks.keys():
		var e: Array = marks[k]
		ml += "%s avg=%.2f max=%.2f n=%d | " % [str(k), float(e[0]) / 1000.0 / maxf(1.0, float(e[1])), float(e[2]) / 1000.0, int(e[1])]
	return ml


func _all_built(world: Node) -> bool:
	for v: Node in _vehicles(world):
		if v.has_method(&"is_visual_build_complete") and not bool(v.call(&"is_visual_build_complete")):
			return false
	return true


func _run() -> void:
	Engine.max_fps = 60
	_vc = load(VC_PATH) as GDScript
	_vc.set(&"perf_debug", true)
	var world: Node3D = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	var t_load: int = Time.get_ticks_usec()
	root.add_child(world)
	print("SPIKE world add_child (level load, incl. director asset prewarm) = %.1f ms" % (float(Time.get_ticks_usec() - t_load) / 1000.0))
	# Take over the director's tick so its per-frame cost is timed exactly.
	for _i: int in range(600):
		_director = world.get_node_or_null("Systems/VehicleSpawnDirector")
		if _director != null:
			break
		await process_frame
	if _director == null:
		print("SPIKE FAIL no director")
		quit(1)
		return
	_director.set_process(false)

	# --- Initial spawn: from first spawn until all vehicles exist and their staged builds are done ---
	var m := {"life": 0, "dir": 0, "build": 0, "vc": 0, "wall": 0}
	var spawn_frames: int = 0
	var max_per_frame: int = 0
	var last_n: int = 0
	var first_f: int = -1
	var last_f: int = -1
	var stable: int = 0
	var last_vc: int = _vc_usec()
	var last_b: int = _build_usec()
	for _i: int in range(60 * 60):
		var t_frame0: int = Time.get_ticks_usec()
		var d_dir: int = _tick_dir()
		await process_frame
		var dt: int = Time.get_ticks_usec() - t_frame0
		var d_vc: int = _vc_usec() - last_vc
		var d_b: int = _build_usec() - last_b
		last_vc += d_vc
		last_b += d_b
		var n: int = _vehicles(world).size()
		if n > 0 and first_f < 0:
			first_f = Engine.get_process_frames()
		if first_f >= 0:
			m["dir"] = maxi(m["dir"], d_dir)
			m["build"] = maxi(m["build"], d_b)
			m["vc"] = maxi(m["vc"], d_vc)
			m["life"] = maxi(m["life"], d_dir + d_b + d_vc)
			if stable < 1:
				m["wall"] = maxi(m["wall"], dt)
		if n != last_n:
			spawn_frames += 1
			max_per_frame = maxi(max_per_frame, n - last_n)
			last_n = n
			stable = 0
		elif n > 0 and _all_built(world):
			if stable == 0:
				last_f = Engine.get_process_frames()
			stable += 1
			if stable >= 120:
				break
	print("SPIKE initial_spawn vehicles=%d spawn_frames=%d max_spawns_in_one_frame=%d frames_to_fully_built=%d life_max=%.3f ms (dir=%.3f build=%.3f vc=%.3f) wall_max=%.2f ms" % [
		last_n, spawn_frames, max_per_frame, last_f - first_f, float(m["life"]) / 1000.0, float(m["dir"]) / 1000.0,
		float(m["build"]) / 1000.0, float(m["vc"]) / 1000.0, float(m["wall"]) / 1000.0])
	print("SPIKE build_stage_max=%.3f ms  marks: %s" % [float(int(_vc.get(&"perf_build_max_usec"))) / 1000.0, _marks()])

	# Warm per-type host_spawn call cost (spawn + queue; the build is staged on later frames).
	var setup: Script = load("res://entities/vehicles/net/VehicleSpawnerSetup.gd") as Script
	var types: Array = [&"veh_spin_scooter", &"veh_turbo_gator", &"veh_pupd_interceptor", &"veh_boilermaker_special"]
	var line: String = ""
	var probe_nodes: Array = []
	for t: StringName in types:
		var best: int = 1 << 30
		var worst: int = 0
		for k: int in range(2):
			await process_frame
			var xf := Transform3D(Basis(), Vector3(600.0 + 12.0 * probe_nodes.size(), 40.0, 600.0))
			var t0: int = Time.get_ticks_usec()
			var node: Variant = setup.call(&"host_spawn", world, t, xf, {})
			var d: int = Time.get_ticks_usec() - t0
			best = mini(best, d)
			worst = maxi(worst, d)
			if node is Node:
				probe_nodes.append(node)
		line += "%s=%.2f/%.2f " % [str(t).trim_prefix("veh_"), float(best) / 1000.0, float(worst) / 1000.0]
	print("SPIKE host_spawn call per vehicle (best/worst ms): " + line)
	# Breakdown of a warm in-world spawn: spawn_function (instantiate+apply) vs add_child into Vehicles.
	var cont: Node = world.get_node_or_null("Vehicles")
	for k: int in range(3):
		await process_frame
		var ta: int = Time.get_ticks_usec()
		var nn: Node = setup.call(&"spawn_function", {"t": "veh_turbo_gator", "p": Vector3(700.0 + 12.0 * k, 40.0, 600.0), "yaw": 0.0, "id": 990000 + k}) as Node
		var tb: int = Time.get_ticks_usec()
		cont.add_child(nn)
		var tc: int = Time.get_ticks_usec()
		print("SPIKE in-world spawn split #%d: spawn_function=%.2f add_child=%.2f ms (tree node_added listeners=%d, Vehicles children=%d)" % [
			k, float(tb - ta) / 1000.0, float(tc - tb) / 1000.0, get_signal_connection_list(&"node_added").size(), cont.get_child_count()])
		probe_nodes.append(nn)
	_p("probe_builds", await _window(60), "(8 staged builds draining)")
	for pn: Variant in probe_nodes:
		if is_instance_valid(pn):
			(pn as Node).queue_free()
	await _window(30)

	# --- Steady (all dormant) baseline ---
	_p("steady", await _window(240))

	# --- Wake all at once (e.g. a big explosion nearby), then dormancy re-entry (x3) ---
	for rep: int in range(3):
		var vs: Array = _vehicles(world)
		var wake_max: int = 0
		var t_all: int = Time.get_ticks_usec()
		for v: Node in vs:
			var t0: int = Time.get_ticks_usec()
			v.call(&"_wake_dormant", &"perf")
			wake_max = maxi(wake_max, Time.get_ticks_usec() - t0)
		var wake_total: int = Time.get_ticks_usec() - t_all
		_p("wake_all_22#%d" % rep, await _window(30), "call_total=%.3f ms call_max=%.3f ms" % [float(wake_total) / 1000.0, float(wake_max) / 1000.0])
		_p("dormancy_reentry#%d" % rep, await _window(150), "dormant_after=%d/%d" % [_count_dormant(vs), vs.size()])

	# --- Explode + wreck despawn (far vehicles, away from the player) ---
	var pp: Vector3 = _player_pos(world)
	var far: Array = []
	for v: Node in _vehicles(world):
		if (v as Node3D).global_position.distance_to(pp) > 100.0:
			far.append(v)
	far.sort_custom(func(a: Node, b: Node) -> bool:
		return (a as Node3D).global_position.distance_to(pp) > (b as Node3D).global_position.distance_to(pp))
	var killed: int = 0
	for k: int in range(mini(3, far.size())):
		var victim: Node = far[k]
		victim.set(&"wreck_despawn_sec", 1.0)
		var t0: int = Time.get_ticks_usec()
		victim.call(&"apply_damage", 99999.0, &"kinetic")
		var d_ex: int = Time.get_ticks_usec() - t0
		var w: Dictionary = await _window(40)
		_p("explode#%d" % k, w, "apply_damage(lethal) call=%.3f ms -> frame life incl call=%.3f ms" % [float(d_ex) / 1000.0, float(w["life"]) + float(d_ex) / 1000.0])
		killed += 1
	_p("wreck_despawn", await _window(90), "")

	# --- Director respawn, live throttled path: jump the 60 s clock, then normal ticks ---
	var before: int = _vehicles(world).size()
	await _window(2)   # registers the dead spots (respawn_at = now + 60)
	_director.set(&"_elapsed", float(_director.get(&"_elapsed")) + 61.0)
	var wr: Dictionary = await _window(90)
	_p("director_respawn", wr, "vehicles %d->%d (killed %d)" % [before, _vehicles(world).size(), killed])
	print("SPIKE build_stage_max(all)=%.3f ms  final marks: %s" % [float(int(_vc.get(&"perf_build_max_usec"))) / 1000.0, _marks()])
	print("SPIKE done")
	quit(0)


func _count_dormant(vs: Array) -> int:
	var c: int = 0
	for v: Node in vs:
		if is_instance_valid(v) and (bool(v.call(&"is_dormant")) or bool(v.call(&"is_stream_frozen"))):
			c += 1
	return c
