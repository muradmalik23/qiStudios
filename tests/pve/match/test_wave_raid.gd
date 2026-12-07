extends SceneTree
## RaidResponder tests: capture-wave totals per player count, ramp timing, raid budget, RestStops signal wiring.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_wave_raid.gd

const WaveDirector := preload("res://gameplay/match/WaveDirector.gd")
const RaidResponder := preload("res://gameplay/match/RaidResponder.gd")
const Scaling := preload("res://gameplay/match/Scaling.gd")
const FakeApi := preload("res://tests/pve/match/wave_fakes/fake_spawn_api.gd")
const FakePlayer := preload("res://tests/pve/match/wave_fakes/fake_player.gd")
const FakeRestStops := preload("res://tests/pve/match/wave_fakes/fake_rest_stops.gd")
const FakeMatch := preload("res://tests/pve/match/wave_fakes/fake_match.gd")

const DT := 0.25

var _fails: int = 0
var _passes: int = 0
var _log_lines: PackedStringArray = PackedStringArray()
var world: Node3D
var wd: Node
var rest: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		_out("PASS: " + label)
	else:
		_fails += 1
		_out("FAIL: " + label)


func _out(s: String) -> void:
	print(s)
	_log_lines.append(s)


func _build(pc: int) -> void:
	world = Node3D.new()
	world.name = "World"
	root.add_child(world)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000, 2, 4000)
	cs.shape = box
	ground.add_child(cs)
	world.add_child(ground)
	ground.position = Vector3(0, -1, 0)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	for i in pc:
		var p: Node3D = FakePlayer.new()
		p.name = str(i + 1)
		p.set("peer_id", i + 1)
		p.add_to_group(&"player")
		world.add_child(p)
		p.global_position = Vector3(float(i) * 1.5, 0, 2.0)
	var systems := Node.new()
	systems.name = "Systems"
	world.add_child(systems)
	rest = FakeRestStops.new()
	rest.name = "RestStops"
	systems.add_child(rest)
	var m: Node = FakeMatch.new()
	m.name = "Match"
	systems.add_child(m)
	var api: Node = FakeApi.new()
	api.set("parent", enemies)
	world.add_child(api)
	wd = WaveDirector.new()
	wd.name = "WaveDirector"
	m.add_child(wd)
	wd.setup(world, m)
	wd.set_intensity(&"off")  # isolate raid/capture spawns from ambient


func _free() -> void:
	if world != null and is_instance_valid(world):
		world.free()
	world = null


func _settle() -> void:
	await physics_frame
	await physics_frame
	await process_frame


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/logs/match"))
	# ---- capture wave totals per player count (75 s and solo 60 s)
	for pc in range(1, 6):
		for dur: float in [75.0, 60.0]:
			_build(pc)
			await _settle()
			var rr: Node = wd.raid_responder
			var tag := RaidResponder.capture_tag(&"ford")
			var expected := int(Scaling.get_value(&"capture_wave", pc))
			rr.begin_capture_wave(&"ford", Vector3.ZERO, dur, 0)
			var at_r1 := -1
			var at_r2 := -1
			var t := 0.0
			var ramp_k := dur / 75.0
			while t < dur + 2.0:
				wd.host_tick(DT)
				t += DT
				var w: Dictionary = rr.get_wave(tag)
				if at_r1 < 0 and t >= 25.0 * ramp_k - 0.3:
					at_r1 = int(w.get("spawned", 0))
				if at_r2 < 0 and t >= 55.0 * ramp_k - 0.3:
					at_r2 = int(w.get("spawned", 0))
			var wf: Dictionary = rr.get_wave(tag)
			var alive_tag: int = wd.count_tag(tag)
			_out("  [p=%d dur=%d] capture: expected=%d spawned=%d alive=%d by_ramp1=%d by_ramp2=%d" % [pc, int(dur), expected, int(wf.get("spawned", -1)), alive_tag, at_r1, at_r2])
			_check(int(wf.get("spawned", -1)) == expected and alive_tag == expected,
				"[p=%d dur=%d] capture wave total = %d" % [pc, int(dur), expected])
			_check(at_r1 <= int(ceil(expected * 0.25)) and at_r2 <= int(ceil(expected * 0.60)) and at_r2 > at_r1,
				"[p=%d dur=%d] pressure ramps at 25 s / 55 s (%d then %d of %d)" % [pc, int(dur), at_r1, at_r2, expected])
			var tgt_ok := true
			for n: Node in wd.get_tracked_nodes(tag):
				if n.get_meta(&"wd_target_pos", null) != Vector3.ZERO:
					tgt_ok = false
			_check(tgt_ok, "[p=%d dur=%d] capture enemies target the stop" % [pc, int(dur)])
			_free()
	# ---- raid: 45 s, spends exactly its point budget, tagged raid_<stop>, despawned on raid_ended
	_build(3)
	await _settle()
	var rr2: Node = wd.raid_responder
	_check(rr2.is_connected_to_rest_stops(), "RaidResponder found World/Systems/RestStops and connected")
	rest.emit_signal(&"raid_started", &"wiley", Vector3(10, 0, 0), 30)
	var rtag := RaidResponder.raid_tag(&"wiley")
	_check(not rr2.get_wave(rtag).is_empty(), "raid_started signal starts a raid wave")
	var spent_at_0: int = int(rr2.get_wave(rtag).get("spent", 0))
	for _i in int(46.0 / DT):
		wd.host_tick(DT)
	var rw: Dictionary = rr2.get_wave(rtag)
	_out("  raid: target=%d spent=%d spawned=%d alive=%d front_load=%d active=%d" % [int(rw.target), int(rw.spent), int(rw.spawned), wd.count_tag(rtag), spent_at_0, rr2.get_active().size()])
	_check(int(rw.spent) == 30 and wd.count_tag(rtag) == int(rw.spawned), "raid spends exactly its 30-point budget")
	_check(spent_at_0 == 12, "raid front-loads 40%% at start (%d)" % spent_at_0)
	_check(rr2.get_active().is_empty(), "raid wave ends after 45 s")
	rest.emit_signal(&"raid_ended", &"wiley", true)
	_check(wd.count_tag(rtag) == 0, "raid_ended despawns the raid leftovers")
	# capture via signal, then the stop flips open -> capture leftovers despawned
	rest.emit_signal(&"capture_wave_requested", &"earhart", Vector3(-20, 0, 0), 75.0, 0)
	var ctag := RaidResponder.capture_tag(&"earhart")
	for _i in int(30.0 / DT):
		wd.host_tick(DT)
	var mid: int = wd.count_tag(ctag)
	rest.emit_signal(&"stop_state_changed", &"earhart", &"open")
	_check(mid > 0 and wd.count_tag(ctag) == 0 and rr2.get_active().is_empty(),
		"capture_wave_requested spawns (%d) and stop_state_changed(open) ends + despawns it" % mid)
	# network cap: a 5-player capture with the field already near the cap only spawns up to the cap and catches up later
	_free()
	_build(5)
	await _settle()
	var filler: Array = wd.spawn_squad({&"scooter": 50}, Vector3.ZERO, {tag = &"filler", min_dist = 30.0, max_dist = 70.0})
	var rr3: Node = wd.raid_responder
	rr3.begin_capture_wave(&"tark", Vector3.ZERO, 75.0)
	var max_net := 0
	for i in int(77.0 / DT):
		wd.host_tick(DT)
		max_net = maxi(max_net, wd._net_alive_count())
		if i == int(20.0 / DT):
			wd.despawn_tag(&"filler")
	var w3: Dictionary = rr3.get_wave(RaidResponder.capture_tag(&"tark"))
	_out("  capped capture: filler=%d spawned=%d capped_attempts=%d max_net=%d" % [filler.size(), int(w3.spawned), int(w3.capped), max_net])
	_check(max_net <= 60 and int(w3.spawned) == 32, "capture respects the 60 cap and catches up to 32 once room frees up")
	_free()
	_out("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	var f := FileAccess.open("res://build/logs/match/test_wave_raid.log", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_log_lines))
		f.close()
	quit(1 if _fails > 0 else 0)
