extends SceneTree
## Headless CPU bench: ~40 mixed robots + 2 fake players spread over a sector (near / mid / far).
## Reports avg/p95 ms per physics tick spent in script _physics_process (bracketed by two probe nodes
## with extreme process_physics_priority, so it covers every enemy's AI + move_and_slide), plus the
## _process (visual) delta vs. an empty baseline.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/bench_enemy_cpu.gd [-- n=40 secs=6 budget=4]

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")
const MIX: Array[StringName] = [
	&"scooter", &"delivery_bot", &"scooter", &"spotlight_drone", &"groundskeeper", &"ta_bot",
	&"scooter", &"sniper", &"boiler_hound", &"hotbox_mortar", &"delivery_bot", &"detour_dozer",
	&"sentry", &"delivery_bot",
]

var probe_end: ProbeEnd = null


class ProbeStart extends Node:
	var t0_us: int = 0
	func _ready() -> void:
		process_physics_priority = -100000
	func _physics_process(_d: float) -> void:
		t0_us = Time.get_ticks_usec()


class ProbeEnd extends Node:
	var start: ProbeStart = null
	var recording: bool = false
	var phys_samples: PackedFloat64Array = PackedFloat64Array()
	func _ready() -> void:
		process_physics_priority = 100000
	func _physics_process(_d: float) -> void:
		if recording and start != null:
			phys_samples.append(float(Time.get_ticks_usec() - start.t0_us) / 1000.0)


## Per-type attribution: every robot of type k runs at process_physics_priority 10*(k+1); a mark at
## 10*(k+1)-5 / +5 brackets them, so acc_us covers the whole subclass _physics_process (not just base).
class TypeMark extends Node:
	var prev: TypeMark = null
	var t_us: int = 0
	var acc_us: int = 0
	var recording: bool = false
	func _physics_process(_d: float) -> void:
		t_us = Time.get_ticks_usec()
		if recording and prev != null:
			acc_us += t_us - prev.t_us


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var center: Vector3 = Vector3.ZERO
	var t: float = 0.0
	func _ready() -> void:
		add_to_group(&"player")
		add_to_group(&"player_alive")
		collision_layer = 2
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.4
		cap.height = 1.8
		cs.shape = cap
		cs.position.y = 0.9
		add_child(cs)
	func _physics_process(d: float) -> void:
		t += d * 0.3
		global_position = center + Vector3(cos(t) * 6.0, 0.0, sin(t) * 6.0)
	func is_alive() -> bool:
		return true
	func apply_damage(amount: float, _a2: Variant = &"kinetic", _a3: Variant = null, _a4: Variant = Vector3.ZERO, _a5: Variant = false) -> float:
		return amount
	func apply_knockback(_i: Vector3) -> void:
		pass
	func apply_status(_id: StringName, _o: Dictionary = {}) -> void:
		pass


func _initialize() -> void:
	call_deferred("_run")


func _arg(key: String, def: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return float(a.get_slice("=", 1))
	return def


func _wait_sec(s: float) -> void:
	var end_t: int = Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < end_t:
		await physics_frame


func _stats(arr: PackedFloat64Array) -> Vector2:
	if arr.is_empty():
		return Vector2.ZERO
	var s: Array = Array(arr)
	s.sort()
	var sum: float = 0.0
	for v in s:
		sum += float(v)
	print("  stats: n=%d median=%.3f p95=%.3f max=%.3f" % [s.size(), float(s[s.size() / 2]), float(s[mini(s.size() - 1, int(s.size() * 0.95))]), float(s[s.size() - 1])])
	return Vector2(sum / float(s.size()), float(s[mini(s.size() - 1, int(s.size() * 0.95))]))


func _measure(secs: float) -> Array:
	probe_end.phys_samples = PackedFloat64Array()
	var proc: PackedFloat64Array = PackedFloat64Array()
	probe_end.recording = true
	var end_t: int = Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end_t:
		await process_frame
		proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	probe_end.recording = false
	return [_stats(probe_end.phys_samples), _stats(proc), probe_end.phys_samples.size()]


func _run() -> void:
	var n: int = int(_arg("n", 40.0))
	var secs: float = _arg("secs", 6.0)
	var budget: float = _arg("budget", -1.0)
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var fcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 1, 600)
	fcs.shape = box
	fcs.position.y = -0.5
	floor_body.add_child(fcs)
	world.add_child(floor_body)
	var ps := ProbeStart.new()
	world.add_child(ps)
	probe_end = ProbeEnd.new()
	probe_end.start = ps
	world.add_child(probe_end)
	var p1 := FakePlayer.new()
	p1.name = "7"
	world.add_child(p1)
	var p2 := FakePlayer.new()
	p2.name = "8"
	p2.peer_id = 8
	p2.center = Vector3(8, 0, 6)
	world.add_child(p2)
	MOUNT.mount(world)
	# Under the Dummy driver AudioDirector skips its async stream prewarm, so the first play of each
	# sound bakes synchronously inside the robot's tick (0.3-1.5 s hitches that are not AI cost). The
	# real game prewarms on a WorkerThreadPool at boot; mirror that here before measuring.
	var ad: Node = root.get_node_or_null(^"AudioDirector")
	if ad != null and ad.has_method(&"start_prewarm") and bool(ad.call(&"start_prewarm", true)):
		var pw_end: int = Time.get_ticks_msec() + 60000
		while bool(ad.call(&"is_prewarm_active")) and Time.get_ticks_msec() < pw_end:
			await process_frame
		print("BENCH audio prewarm done=%s" % [not bool(ad.call(&"is_prewarm_active"))])
	await _wait_sec(0.5)
	var base: Array = await _measure(2.0)
	print("BENCH baseline phys_avg=%.3f p95=%.3f proc_avg=%.3f ticks=%d" % [base[0].x, base[0].y, base[1].x, base[2]])

	var svc: Node = world.get_node_or_null("EnemyService")
	if svc == null:
		print("FAIL: EnemyService missing")
		print("RESULT FAIL")
		quit(1)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var spawned: int = 0
	for i in n:
		var band: int = i % 3  # 0 near (<40 m), 1 mid (40-120 m), 2 far (120-220 m)
		var r: float = [rng.randf_range(12.0, 38.0), rng.randf_range(45.0, 115.0), rng.randf_range(125.0, 220.0)][band]
		var a: float = rng.randf() * TAU
		var id: StringName = MIX[i % MIX.size()]
		var e: Node = svc.call(&"spawn_enemy", id, Vector3(cos(a) * r, 0.5, sin(a) * r), {"force": true})
		if e != null and is_instance_valid(e):
			spawned += 1
			if "leash_radius" in e:
				e.set("leash_radius", 400.0)
		await physics_frame
	await _wait_sec(2.0)
	var types: Array[StringName] = []
	for id2: StringName in MIX:
		if not types.has(id2):
			types.append(id2)
	for e2 in root.get_tree().get_nodes_in_group(&"enemies"):
		var tid: StringName = StringName(str(e2.call(&"get_registry_id"))) if e2.has_method(&"get_registry_id") else &""
		var k: int = types.find(tid)
		if k < 0:
			types.append(tid)
			k = types.size() - 1
		(e2 as Node).process_physics_priority = 10 * (k + 1)
	var marks: Array[TypeMark] = []
	for k2 in types.size() + 1:
		var m := TypeMark.new()
		m.process_physics_priority = 10 * (k2 + 1) - 5
		if k2 > 0:
			m.prev = marks[k2 - 1]
		world.add_child(m)
		marks.append(m)
	await physics_frame
	for m2 in marks:
		m2.recording = true
	EnemyBase.eb_prof_on = true
	EnemyBase.eb_prof.clear()
	var res: Array = await _measure(secs)
	for m3 in marks:
		m3.recording = false
	if true:
		var tk: float = maxf(1.0, float(res[2]))
		var full_total: float = 0.0
		for k3 in range(1, marks.size()):
			full_total += float(marks[k3].acc_us)
			print("BENCH full %-16s %.3f ms/tick (whole _physics_process incl. subclass)" % [String(types[k3 - 1]), float(marks[k3].acc_us) / 1000.0 / tk])
		print("BENCH full_total %.3f ms/tick" % (full_total / 1000.0 / tk))
		var samples: PackedFloat64Array = probe_end.phys_samples
		var trim_sum: float = 0.0
		var trim_n: int = 0
		var hitches: int = 0
		for v in samples:
			if v > 50.0:
				hitches += 1
			else:
				trim_sum += v
				trim_n += 1
		print("BENCH steady phys_avg_ms=%.3f (ticks <= 50 ms; %d hitch ticks excluded)" % [trim_sum / maxf(1.0, float(trim_n)), hitches])
	if true:
		EnemyBase.eb_prof_on = false
		var prof: Dictionary = EnemyBase.eb_prof
		var ticks: float = maxf(1.0, float(res[2]))
		var keys: Array = prof.keys()
		keys.sort_custom(func(a, b) -> bool: return int(prof[a]) > int(prof[b]))
		var total: float = 0.0
		for k in keys:
			if not String(k).contains(":"):
				total += float(prof[k])
			print("BENCH type %-16s %.3f ms/tick (base _physics_process incl. _ai_tick + move)" % [String(k), float(prof[k]) / 1000.0 / ticks])
		print("BENCH base_total %.3f ms/tick" % (total / 1000.0 / ticks))
		var tiers := [0, 0, 0, 0]
		for e in root.get_tree().get_nodes_in_group(&"enemies"):
			if e.has_method(&"get_ai_lod_tier"):
				var t: int = int(e.call(&"get_ai_lod_tier"))
				if e.call(&"is_ai_asleep"):
					t = 3
				tiers[t] += 1
		print("BENCH lod tiers full=%d mid=%d far=%d asleep=%d" % tiers)
	var ph: Vector2 = res[0]
	var pr: Vector2 = res[1]
	print("BENCH enemies=%d phys_avg_ms=%.3f phys_p95_ms=%.3f (minus baseline %.3f) proc_avg_ms=%.3f (baseline %.3f) ticks=%d" % [
		spawned, ph.x, ph.y, ph.x - base[0].x, pr.x, base[1].x, res[2]])
	var ok: bool = spawned >= n - 2
	if budget > 0.0 and ph.x - base[0].x > budget:
		print("FAIL: over budget %.2f ms" % budget)
		ok = false
	print("RESULT %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)
