extends SceneTree
## Traffic CPU cost in the real world (headless). Prints PERF: lines with TrafficManager.get_perf_stats().
## godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/perf_traffic.gd
## A) the life_mount TrafficManager as mounted (headless => no visuals), 300 frames at the HUB.
## B) a second TrafficManager with visuals forced on (rigs + MultiMesh updates), 300 frames at the HUB.
## Budget: <= 0.75 ms/frame avg (lead / Map CPU budget doc).

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const FRAMES := 300
const BUDGET_MS := 0.75

var _fails: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + msg)
	if not ok:
		_fails += 1


func _run() -> void:
	var world: Node3D = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(world)
	var tm: Node = null
	for _i: int in range(1800):
		await process_frame
		tm = world.get_node_or_null("NPCs/TrafficManager")
		if bool(world.get("mounts_complete")) and tm != null:
			break
	if tm == null or not tm.has_method("get_perf_stats"):
		_check(false, "TrafficManager with get_perf_stats mounted")
		quit(1)
		return
	for _i: int in range(120):
		await process_frame
	tm.call("reset_perf_stats")
	var t0: int = Time.get_ticks_usec()
	for _i: int in range(FRAMES):
		await process_frame
	var wall_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / FRAMES
	var a: Dictionary = tm.call("get_perf_stats")
	print("PERF: A mounted  avg %.3f ms (sim %.3f, render %.3f) max %.2f ms, agents %d, rigs %d, steps %d/%d frames, visuals %s, frame %.1f ms" % [
		a.avg_ms, a.sim_ms, a.render_ms, a.max_ms, a.agents, a.near_rigs, a.steps, a.frames, str(a.visuals), wall_ms])
	_check(float(a.avg_ms) <= BUDGET_MS, "mounted traffic avg %.3f ms <= %.2f ms" % [a.avg_ms, BUDGET_MS])

	# B: visuals forced on (what a client pays), same world, HUB focus
	tm.call("set_traffic_enabled", false)
	var tm2: Node3D = (load("res://world/TrafficManager.gd") as Script).new()
	tm2.name = "TrafficManagerPerfVis"
	world.get_node("NPCs").add_child(tm2)
	tm2.call("setup", world, {"seed": 4242, "visuals": true,
		"focus_provider": func() -> Vector3: return Vector3(0, 0, 10)})
	for _i: int in range(180):
		await process_frame
	tm2.call("reset_perf_stats")
	t0 = Time.get_ticks_usec()
	for _i: int in range(FRAMES):
		await process_frame
	wall_ms = float(Time.get_ticks_usec() - t0) / 1000.0 / FRAMES
	var b: Dictionary = tm2.call("get_perf_stats")
	print("PERF: B visuals  avg %.3f ms (sim %.3f, render %.3f) max %.2f ms, agents %d, rigs %d, steps %d/%d frames, visuals %s, frame %.1f ms" % [
		b.avg_ms, b.sim_ms, b.render_ms, b.max_ms, b.agents, b.near_rigs, b.steps, b.frames, str(b.visuals), wall_ms])
	_check(float(b.avg_ms) <= BUDGET_MS, "traffic with visuals avg %.3f ms <= %.2f ms" % [b.avg_ms, BUDGET_MS])
	print("PERF: per sim step  A %.3f ms  B %.3f ms (sim only)" % [float(a.sim_ms) * a.frames / maxi(1, int(a.steps)), float(b.sim_ms) * b.frames / maxi(1, int(b.steps))])

	# C (stress, informational): every sector liberated + 40-vehicle cap, visuals on, HUB focus
	for sid: String in ["S1", "S2", "S3", "S4", "S5", "S6", "S7"]:
		tm2.call("notify_sector_state", sid, &"liberated")
	tm2.call("set_max_vehicles", 40)
	for _i: int in range(300):
		await process_frame
	tm2.call("reset_perf_stats")
	t0 = Time.get_ticks_usec()
	for _i: int in range(FRAMES):
		await process_frame
	wall_ms = float(Time.get_ticks_usec() - t0) / 1000.0 / FRAMES
	var c: Dictionary = tm2.call("get_perf_stats")
	print("PERF: C stress   avg %.3f ms (sim %.3f, render %.3f) max %.2f ms, agents %d, rigs %d, steps %d/%d frames, frame %.1f ms, per step %.3f ms" % [
		c.avg_ms, c.sim_ms, c.render_ms, c.max_ms, c.agents, c.near_rigs, c.steps, c.frames, wall_ms, float(c.sim_ms) * c.frames / maxi(1, int(c.steps))])
	tm2.queue_free()
	tm.call("set_traffic_enabled", true)
	await process_frame
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
