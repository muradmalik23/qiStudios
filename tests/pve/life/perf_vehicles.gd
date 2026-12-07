extends SceneTree
## Life perf probe: CPU cost of parked/drivable vehicles in the real world.
## Run: tests/pve/life/perf_vehicles.ps1 (headless, offline host).
## Samples Performance TIME_PROCESS / TIME_PHYSICS_PROCESS for N frames with World/Vehicles
## enabled vs PROCESS_MODE_DISABLED, plus VehicleController's own per-instance
## _process/_physics_process accumulators (VehicleController.perf_debug).

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const VC_PATH := "res://entities/vehicles/VehicleController.gd"
const FRAMES := 300

var _vc_script: GDScript = null


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _vehicles(world: Node) -> Array:
	var out: Array = []
	var cont: Node = world.get_node_or_null("Vehicles")
	if cont == null:
		return out
	for c: Node in cont.get_children():
		if c.get_script() == _vc_script:
			out.append(c)
	return out


func _sample(label: String, world: Node) -> Dictionary:
	if _vc_script != null:
		_vc_script.set(&"perf_proc_usec", 0)
		_vc_script.set(&"perf_phys_usec", 0)
	var proc_sum: float = 0.0
	var phys_sum: float = 0.0
	var f0: int = Engine.get_process_frames()
	var p0: int = Engine.get_physics_frames()
	var t0: int = Time.get_ticks_usec()
	for _i: int in range(FRAMES):
		await process_frame
		proc_sum += Performance.get_monitor(Performance.TIME_PROCESS)
		phys_sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	var nf: int = maxi(1, Engine.get_process_frames() - f0)
	var np: int = maxi(1, Engine.get_physics_frames() - p0)
	var wall_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(nf)
	var r: Dictionary = {
		"proc_ms": proc_sum * 1000.0 / float(FRAMES),
		"phys_ms": phys_sum * 1000.0 / float(FRAMES),
		"wall_ms": wall_ms,
		"vc_proc_ms": 0.0,
		"vc_phys_ms": 0.0,
	}
	if _vc_script != null:
		r["vc_proc_ms"] = float(int(_vc_script.get(&"perf_proc_usec"))) / 1000.0 / float(nf)
		r["vc_phys_ms"] = float(int(_vc_script.get(&"perf_phys_usec"))) / 1000.0 / float(np)
	var awake_p: int = 0
	var awake_ph: int = 0
	var frozen: int = 0
	var sleeping: int = 0
	for v: Node in _vehicles(world):
		if v.is_processing():
			awake_p += 1
		if v.is_physics_processing():
			awake_ph += 1
		if v is RigidBody3D and (v as RigidBody3D).freeze:
			frozen += 1
		if v is RigidBody3D and (v as RigidBody3D).sleeping:
			sleeping += 1
	print("PERF %-9s TIME_PROCESS=%.3f ms  TIME_PHYSICS=%.3f ms  wall/frame=%.2f ms  VC._process=%.3f ms/frame  VC._physics=%.3f ms/tick  processing=%d phys_processing=%d frozen=%d sleeping=%d (frames=%d phys=%d)" % [
		label, r["proc_ms"], r["phys_ms"], r["wall_ms"], r["vc_proc_ms"], r["vc_phys_ms"],
		awake_p, awake_ph, frozen, sleeping, nf, np])
	return r


func _run() -> void:
	Engine.max_fps = 60
	_vc_script = load(VC_PATH) as GDScript
	if _vc_script != null:
		_vc_script.set(&"perf_debug", true)
	var ps: PackedScene = load(WORLD_SCENE) as PackedScene
	if ps == null:
		print("PERF FAIL world scene")
		quit(1)
		return
	var world: Node3D = ps.instantiate() as Node3D
	root.add_child(world)
	for _i: int in range(600):
		await process_frame
		if bool(world.get("mounts_complete")) and world.get_node_or_null("Players") != null \
				and world.get_node("Players").get_child_count() > 0:
			break
	# Wait for the spawn director to finish (count stable for 3 s, up to 40 s).
	var last_n: int = -1
	var stable_t: int = 0
	for _i: int in range(40 * 60):
		await process_frame
		var n: int = _vehicles(world).size()
		if n == last_n and n > 0:
			stable_t += 1
			if stable_t >= 180:
				break
		else:
			stable_t = 0
			last_n = n
	var vs: Array = _vehicles(world)
	var players: Node = world.get_node_or_null("Players")
	var ppos: String = "n/a"
	if players != null and players.get_child_count() > 0 and players.get_child(0) is Node3D:
		ppos = str((players.get_child(0) as Node3D).global_position)
	var cont: Node = world.get_node_or_null("Vehicles")
	print("PERF setup vehicles(VehicleController)=%d container_children=%d player_pos=%s" % [
		vs.size(), cont.get_child_count() if cont != null else -1, ppos])
	await _frames(240)
	var on: Dictionary = await _sample("enabled", world)
	if cont != null:
		cont.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(30)
	var off: Dictionary = await _sample("disabled", world)
	if cont != null:
		cont.process_mode = Node.PROCESS_MODE_INHERIT
	await _frames(30)
	print("PERF DELTA vehicles cost: process=%.3f ms  physics=%.3f ms  wall=%.2f ms  (VC self: proc %.3f + phys %.3f)" % [
		on["proc_ms"] - off["proc_ms"], on["phys_ms"] - off["phys_ms"], on["wall_ms"] - off["wall_ms"],
		on["vc_proc_ms"], on["vc_phys_ms"]])
	# Wake check: every vehicle still answers enter / damage API after the run.
	var ok_api: int = 0
	for v: Node in vs:
		if is_instance_valid(v) and v.has_method(&"can_enter") and v.is_in_group(&"robot_target"):
			ok_api += 1
	print("PERF api_ok=%d/%d" % [ok_api, vs.size()])
	print("PERF done")
	quit(0)
