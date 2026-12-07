extends SceneTree
## Traffic frame-spike bench (real world, headless, visuals forced on so rigs/MultiMesh are paid).
## godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/test_traffic_spikes.gd
## Reports the max single-frame TrafficManager cost per scenario: initial fill, steady state, combat flee fan-out,
## 480 m camera teleport (despawn + respawn burst). Target: no frame > 2 ms (Life spike cap 3 ms).
## Report-only by default (gate misses print WARN, exit 0): the shared box is too contended for a hard max-frame gate.
## Pass --strict (after "--") on a quiet machine to apply the gates (FAIL + exit 1). Not part of run_all.

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const SPIKE_MS := 3.0     # agreed Life spike cap (FAIL above this)
const WARN_MS := 2.0      # frames above this are reported as WARN
const P99_MS := 2.0       # p99 frame cost gate
const HUB := Vector3(0, 0, 10)
const FAR := Vector3(314.6, 0, 366.6)    # Grant / State, ~480 m from the HUB

var _fails: int = 0
var _strict: bool = false
var _focus := HUB
var _tm: Node3D


func _initialize() -> void:
	_strict = OS.get_cmdline_user_args().has("--strict") or OS.get_cmdline_args().has("--strict")
	print("MODE: %s" % ("strict (gates applied)" if _strict else "report-only (gate misses are WARN; use -- --strict to gate)"))
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + msg)
	if not ok:
		_fails += 1


## Perf gate: FAIL only in --strict mode, otherwise a WARN line that does not affect the exit code.
func _gate(ok: bool, msg: String) -> void:
	if _strict or ok:
		_check(ok, msg)
	else:
		print("WARN: gate miss (report-only): " + msg)


func _measure(label: String, frames: int) -> float:
	_tm.call("reset_perf_stats")
	# noise canary: a fixed ~0.13 ms GDScript workload timed every frame (same frame as the traffic tick). A frame
	# whose canary took > 3x its median was contended (OS / other processes preempted us): logged, not failed.
	var canary := PackedInt32Array()
	for _i: int in range(frames):
		await process_frame
		var c0: int = Time.get_ticks_usec()
		var acc: float = 0.0
		for k: int in range(4000):
			acc += sqrt(float(k))
		canary.append(Time.get_ticks_usec() - c0 + int(acc * 0.0))
	var s: Dictionary = _tm.call("get_perf_stats")
	var sorted_c: PackedInt32Array = canary.duplicate()
	sorted_c.sort()
	var med: int = maxi(1, sorted_c[sorted_c.size() / 2])
	var samples: PackedInt32Array = s.get("samples_us", PackedInt32Array())
	var off: int = canary.size() - samples.size()     # both series end on the last measured frame
	var clean_max: int = 0
	var contended: int = 0
	var contended_max: int = 0
	for j: int in range(samples.size()):
		var ci: int = j + off
		var noisy: bool = ci >= 0 and ci < canary.size() and canary[ci] > 3 * med
		if noisy:
			contended += 1
			contended_max = maxi(contended_max, samples[j])
		else:
			clean_max = maxi(clean_max, samples[j])
	var p99: float = float(s.get("p99_ms", 0.0))
	print("CANARY: %-9s median %.3f ms  max %.3f ms  contended frames %d/%d (max traffic cost in them %.3f ms)" % [label, float(med) / 1000.0, float(sorted_c[sorted_c.size() - 1]) / 1000.0, contended, samples.size(), float(contended_max) / 1000.0])
	print("SPIKE: %-9s max(uncontended) %.3f ms  max(all) %.3f ms  p99 %.3f ms  avg %.3f ms  frames>2ms %d/%d  agents %d rigs %d  worst[%s]" % [label, float(clean_max) / 1000.0, s.max_ms, p99, s.avg_ms, int(s.get("over2ms", 0)), int(s.frames), s.agents, s.near_rigs, str(s.get("max_info", ""))])
	if int(s.get("over2ms", 0)) > 0:
		print("WARN: %s %d frame(s) > %.1f ms (max %.3f ms)" % [label, int(s.get("over2ms", 0)), WARN_MS, s.max_ms])
	_gate(float(clean_max) / 1000.0 <= SPIKE_MS, "%s max uncontended frame %.3f ms <= %.1f ms (%d contended frames excluded)" % [label, float(clean_max) / 1000.0, SPIKE_MS, contended])
	_gate(p99 <= P99_MS, "%s p99 %.3f ms <= %.1f ms" % [label, p99, P99_MS])
	return float(clean_max) / 1000.0


func _run() -> void:
	var world: Node3D = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(world)
	var tm0: Node = null
	for _i: int in range(1800):
		await process_frame
		tm0 = world.get_node_or_null("NPCs/TrafficManager")
		if bool(world.get("mounts_complete")) and tm0 != null:
			break
	if tm0 == null:
		_check(false, "mounted TrafficManager")
		quit(1)
		return
	tm0.call("set_traffic_enabled", false)
	for _i: int in range(30):
		await process_frame
	# 1) initial fill: setup (one-off, during mount) + first frames
	_tm = (load("res://world/TrafficManager.gd") as Script).new()
	_tm.name = "TrafficManagerSpikes"
	world.get_node("NPCs").add_child(_tm)
	var t0: int = Time.get_ticks_usec()
	_tm.call("setup", world, {"seed": 777, "visuals": true, "focus_provider": func() -> Vector3: return _focus})
	print("SPIKE: setup() %.2f ms (one-off at mount, graphs cached)" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await _measure("fill", 240)
	# 2) steady state
	await _measure("steady", 300)
	# 3) combat flee fan-out: a robot in the middle of nearby traffic + gunfire alert
	var ep := HUB
	var bestd: float = INF
	for v: Dictionary in _tm.call("get_traffic_snapshot"):
		if str(v.kind) == "delivery_bot":
			continue
		var d: float = (v.pos as Vector3).distance_to(HUB)
		if d < bestd:
			bestd = d
			ep = v.pos
	var bot := Node3D.new()
	bot.name = "SpikeEnemy"
	world.add_child(bot)
	bot.global_position = ep
	bot.add_to_group(&"enemies")
	_tm.call("set_combat_alert", ep, 40.0)
	await _measure("combat", 240)
	bot.remove_from_group(&"enemies")
	bot.queue_free()
	# 4) camera teleport: focus jumps ~480 m -> despawn ring + respawn burst
	_focus = FAR
	await _measure("teleport", 300)
	_tm.queue_free()
	tm0.call("set_traffic_enabled", true)
	await process_frame
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
