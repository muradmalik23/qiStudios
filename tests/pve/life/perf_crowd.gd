extends SceneTree
## Crowd CPU cost in the real world (headless). Prints PERF: lines with PedestrianCrowdManager.get_perf_stats().
## godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/perf_crowd.gd
## A) the life_mount World/NPCs/PedestrianCrowdManager as mounted (headless =>  sim only), 300 frames, HUB focus.
## B) the same crowd with visuals forced on (near StudentRigs + mid-LOD MultiMesh) and a camera at the HUB,
##    300 frames. The mounted manager is paused meanwhile, so only one crowd is ever ticking.
## Burst scenarios on the visual crowd (frame-spike attribution, lead: no Life frame > 3 ms):
##    fill (setup + first frames), liberate (HUB sector liberated), robot (enemy beside the densest group),
##    teleport (camera + focus 300 m away), stream (bench rescan as on chunk stream-in).
## Every frame > 2 ms is logged by the manager with a per-section breakdown (get_spike_log()).
## Budget: <= 1.5 ms/frame avg (docs/pve/requests/map_to_all_cpu_budget.md, lead).

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const CROWD_SCRIPT := "res://world/PedestrianCrowdManager.gd"
const FRAMES := 300
const BUDGET_MS := 1.5
const SPIKE_BUDGET_MS := 3.0
const HUB := Vector3(0.0, 0.0, 10.0)

var _fails: int = 0
var _traffic: Node = null
var _summary: Array[String] = []
var _samples := PackedFloat32Array()   # per-frame crowd ms of the last _measure()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + msg)
	if not ok:
		_fails += 1


func _line(tag: String, s: Dictionary, wall_ms: float) -> String:
	return "PERF: %s avg %.3f ms (sim %.3f, render %.3f) max %.2f ms | agents %d (tiers full %d / quarter %d / far %d, ticked %.1f/frame) | sit %d lawn %d chat %d | rigs %d mid %d | A* %d (%.1f/s, cached %d, queue %d) | render %s | frame %.1f ms | sections %s" % [
		tag, s.avg_ms, s.sim_ms, s.render_ms, s.max_ms, s.agents, s.tier_full, s.tier_quarter, s.tier_far,
		s.ticked_per_frame, s.sit, s.lawn, s.chat, s.near_rigs, s.mid_instances, s.astar_calls, s.astar_per_s,
		s.astar_cached, s.plan_queue, str(s.render), wall_ms, str(s.get("sec_ms", {}))]


func _reset(crowd: Node) -> void:
	crowd.call(&"reset_perf_stats")
	if _traffic != null and _traffic.has_method(&"reset_perf_stats"):
		_traffic.call(&"reset_perf_stats")


func _measure(crowd: Node, frames: int = FRAMES, reset: bool = true) -> Array:
	if reset:
		_reset(crowd)
	var t0: int = Time.get_ticks_usec()
	var worst_wall: float = 0.0
	var tf: int = t0
	_samples = PackedFloat32Array()
	for _i: int in range(frames):
		await process_frame
		if "last_frame_us" in crowd:
			_samples.append(float(int(crowd.get(&"last_frame_us"))) / 1000.0)
		var tn: int = Time.get_ticks_usec()
		worst_wall = maxf(worst_wall, float(tn - tf) / 1000.0)
		tf = tn
	var wall_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / frames
	return [crowd.call(&"get_perf_stats"), wall_ms, worst_wall]


## Spike report for one scenario: worst frame, logged spikes (top 5 with sections), worst frame per section, traffic.
func _spikes(tag: String, crowd: Node, worst_wall: float) -> void:
	var s: Dictionary = crowd.call(&"get_perf_stats")
	var slog: Array = crowd.call(&"get_spike_log") if crowd.has_method(&"get_spike_log") else []
	slog.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.ms) > float(b.ms))
	print("SPIKES: %s crowd max %.2f ms, %d frames > 2 ms, section max %s" % [tag, float(s.max_ms), int(s.get("spikes", 0)),
		str(crowd.call(&"get_section_max_ms")) if crowd.has_method(&"get_section_max_ms") else "{}"])
	for k: int in range(mini(5, slog.size())):
		print("  SPIKE %s #%d: %s" % [tag, k + 1, str(slog[k])])
	var tline: String = "n/a"
	if _traffic != null and _traffic.has_method(&"get_perf_stats"):
		var ts: Dictionary = _traffic.call(&"get_perf_stats")
		tline = "traffic max %.2f ms (%s)" % [float(ts.get("max_ms", 0.0)), str(ts.get("max_info", ""))]
	print("  OTHER %s: %s | worst whole-frame wall %.1f ms" % [tag, tline, worst_wall])
	# p99 over the sampled frames; frames > 3 ms split into "single-section" (one section >= 75% of the frame:
	# a count-capped section suddenly costing several x its norm = CPU contention / preemption) and "stacked".
	var srt := _samples.duplicate()
	srt.sort()
	var p99: float = srt[mini(srt.size() - 1, int(floor(srt.size() * 0.99)))] if srt.size() > 0 else 0.0
	var over3: int = 0
	var single: int = 0
	for e: Dictionary in slog:
		if float(e.ms) <= 3.0:
			continue
		over3 += 1
		var top: float = 0.0
		for k4: Variant in (e.sections as Dictionary).keys():
			top = maxf(top, float(e.sections[k4]))
		if top >= 0.75 * float(e.ms):
			single += 1
	_summary.append("%-9s crowd max %6.2f ms  p99 %5.2f ms  >3ms %3d (single-section %d)  spikes>2ms %3d  | %s" % [tag, float(s.max_ms), p99, over3, single, int(s.get("spikes", 0)), tline])


func _run() -> void:
	var world: Node3D = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(world)
	var crowd: Node = null
	for _i: int in range(1800):
		await process_frame
		crowd = world.get_node_or_null(^"NPCs/PedestrianCrowdManager")
		if bool(world.get(&"mounts_complete")) and crowd != null:
			break
	if crowd == null or not crowd.has_method(&"get_perf_stats"):
		_check(false, "PedestrianCrowdManager with get_perf_stats mounted")
		quit(1)
		return
	_traffic = world.get_node_or_null(^"NPCs/TrafficManager")
	var cam := Camera3D.new()
	cam.far = 2000.0
	world.add_child(cam)
	cam.global_position = HUB + Vector3(0.0, 1.7, 12.0)
	cam.look_at(HUB + Vector3(0.0, 1.5, -20.0), Vector3.UP)
	cam.make_current()
	crowd.call(&"set_focus_positions", PackedVector3Array([HUB]))
	for _i: int in range(180):
		await process_frame
	var ra: Array = await _measure(crowd)
	var a: Dictionary = ra[0]
	print(_line("A mounted", a, float(ra[1])))
	_spikes("A_steady", crowd, float(ra[2]))
	_check(float(a.avg_ms) <= BUDGET_MS, "mounted crowd avg %.3f ms <= %.2f ms" % [a.avg_ms, BUDGET_MS])

	# B: visuals forced on (what a client pays): same budget/density, camera at the HUB.
	crowd.set_process(false)
	(crowd as Node3D).visible = false
	var c2: Node3D = (load(CROWD_SCRIPT) as Script).new()
	c2.name = "PedestrianCrowdPerfVis"
	world.get_node(^"NPCs").add_child(c2)
	var focus: Array[Vector3] = [HUB]
	c2.call(&"setup", world, {"seed": 4242, "render": true,
		"focus_provider": func() -> PackedVector3Array: return PackedVector3Array([focus[0]])})
	c2.call(&"set_focus_positions", PackedVector3Array([HUB]))
	print("INFO: visual crowd setup %.2f ms (one call at mount time)" % float(c2.call(&"get_perf_stats").get("setup_ms", 0.0)))
	# fill: the first frames after setup (rig builds, mid buffers, first plans)
	var rf: Array = await _measure(c2, 240)
	_spikes("B_fill", c2, float(rf[2]))
	var rb: Array = await _measure(c2)
	var b: Dictionary = rb[0]
	print(_line("B visuals", b, float(rb[1])))
	_spikes("B_steady", c2, float(rb[2]))
	_check(float(b.avg_ms) <= BUDGET_MS, "crowd with visuals avg %.3f ms <= %.2f ms" % [b.avg_ms, BUDGET_MS])

	# liberate the HUB's sector (cheer fan-out)
	_reset(c2)
	var sidx: int = int(c2.call(&"_sector_index_at", HUB))
	var sids: Array = c2.get(&"_sector_ids")
	var sid: StringName = sids[sidx] if sidx >= 0 and sidx < sids.size() else &"S1"
	c2.call(&"notify_sector_state", sid, &"liberated")
	var rl: Array = await _measure(c2, 90, false)
	_spikes("liberate", c2, float(rl[2]))

	# robot beside the densest group
	var snap: Array = c2.call(&"get_agent_snapshot")
	var best := HUB
	var best_n: int = -1
	for e: Dictionary in snap:
		var p: Vector3 = e["pos"]
		var cnt: int = 0
		for e2: Dictionary in snap:
			if (e2["pos"] as Vector3).distance_squared_to(p) < 400.0:
				cnt += 1
		if cnt > best_n:
			best_n = cnt
			best = p
	var enemy := Node3D.new()
	enemy.name = "PerfRobot"
	world.add_child(enemy)
	enemy.global_position = best + Vector3(2.0, 0.0, 0.0)
	enemy.add_to_group(&"enemies")
	_reset(c2)
	var rr: Array = await _measure(c2, 90, false)
	print("INFO: robot at %s with %d agents within 20 m" % [best, best_n])
	_spikes("robot", c2, float(rr[2]))
	enemy.queue_free()
	await process_frame

	# 300 m camera teleport
	var far := HUB + Vector3(0.0, 0.0, -300.0)
	focus[0] = far
	_reset(c2)
	cam.global_position = far + Vector3(0.0, 1.7, 12.0)
	cam.look_at(far + Vector3(0.0, 1.5, -20.0), Vector3.UP)
	c2.call(&"set_focus_positions", PackedVector3Array([far]))
	var rt: Array = await _measure(c2, 180, false)
	_spikes("teleport", c2, float(rt[2]))

	# chunk stream-in: the crowd's (incremental) bench rescan, as the timed rescans / chunk_loaded run it
	_reset(c2)
	var async_ok: bool = c2.has_method(&"rescan_benches_async")
	if async_ok:
		c2.call(&"rescan_benches_async")
	else:
		c2.call(&"rescan_benches")
	var rs: Array = await _measure(c2, 240, false)
	var still: bool = async_ok and bool(c2.call(&"is_bench_scan_running"))
	var visited: int = 0
	var sp: Variant = c2.call(&"get_social_spots")
	if sp is Object and "scan_nodes_visited" in sp:
		visited = int(sp.get(&"scan_nodes_visited"))
	print("INFO: bench rescan async=%s finished=%s nodes_visited=%d" % [async_ok, not still, visited])
	_check(not still, "bench async scan finished within 240 frames")
	_spikes("stream", c2, float(rs[2]))

	print("SUMMARY:")
	for l: String in _summary:
		print("  " + l)
	c2.queue_free()
	crowd.set_process(true)
	(crowd as Node3D).visible = true
	await process_frame
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
