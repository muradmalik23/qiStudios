extends SceneTree
## TrafficAudio: seamless engine loops, voice pool assignment, bus/brake edge events, crowd murmur bed.

const TA := preload("res://audio/TrafficAudio.gd")


class FakeTraffic extends Node:
	var snap: Array = []
	var paused := false

	func get_traffic_snapshot() -> Array:
		return snap

	func is_cinematic_paused() -> bool:
		return paused


class FakeCrowd extends Node:
	var pos: Array = []
	var agents: Array = []
	var panic := false

	func get_crowd_positions() -> Array:
		return pos

	func get_agent_snapshot() -> Array:
		return agents

	func is_panicking() -> bool:
		return panic


var _passes := 0
var _fails := 0


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", msg)


func _veh(id: int, kind: String, pos: Vector3, state: String = "cruise", speed: float = 10.0) -> Dictionary:
	return {"id": id, "kind": kind, "pos": pos, "yaw": 0.0, "speed": speed, "state": state, "hazards": false,
		"braking": false, "near": true, "length": 4.5, "width": 1.9, "dir": Vector3(1, 0, 0)}


func _s16(w: AudioStreamWAV, i: int) -> float:
	return float(w.data.decode_s16(i * 2)) / 32767.0


func _check_loop(w: AudioStreamWAV, label: String) -> void:
	_ok(w != null, "%s baked" % label)
	if w == null:
		return
	var n := w.data.size() / 2
	_ok(w.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s loops forward" % label)
	_ok(not w.stereo, "%s is mono (3D)" % label)
	_ok(w.loop_begin == 0 and w.loop_end == n, "%s loop spans the whole stream" % label)
	var peak := 0.0
	var max_step := 0.0
	for i in range(1, n):
		peak = maxf(peak, absf(_s16(w, i)))
		max_step = maxf(max_step, absf(_s16(w, i) - _s16(w, i - 1)))
	_ok(peak > 0.3 and peak <= 0.95, "%s peak in range (%.2f)" % [label, peak])
	var wrap := absf(_s16(w, 0) - _s16(w, n - 1))
	_ok(wrap <= maxf(max_step * 1.5, 0.02), "%s wraps seamlessly (jump %.3f vs max step %.3f)" % [label, wrap, max_step])


func _initialize() -> void:
	var ta: Node3D = TA.new()
	root.add_child(ta)
	await process_frame
	_ok(ta.is_inside_tree(), "TrafficAudio entered the tree")
	var t0 := Time.get_ticks_msec()
	_ok(ta.bake_now(), "bake completes")
	print("bake ms: ", Time.get_ticks_msec() - t0)
	for prof: StringName in TA.ENGINE_PROFILES.keys():
		for v in TA.VARIANTS:
			_check_loop(ta.get_engine_stream(prof, v), "%s/%d" % [prof, v])
		_ok(ta.get_engine_stream(prof, 0) != ta.get_engine_stream(prof, 1), "%s variants differ" % prof)
	for k: StringName in TA.KIND_PROFILE.keys():
		_ok(TA.ENGINE_PROFILES.has(TA.KIND_PROFILE[k]), "kind %s has an engine profile" % k)
	for kind in ["sedan", "hatchback", "suv", "pickup", "bus", "cart", "delivery_bot"]:
		_ok(TA.KIND_PROFILE.has(StringName(kind)), "TrafficManager kind %s mapped" % kind)
	var mur: Array = ta.get_murmur_streams()
	_ok(mur.size() == 3, "3 murmur variants")
	for i in mur.size():
		_check_loop(mur[i], "murmur/%d" % i)
	var gr: Array = ta.get_grunt_streams()
	_ok(gr.size() >= 4 and gr.size() <= 6, "4-6 grunt variants")
	for g: AudioStreamWAV in gr:
		_ok(g.loop_mode == AudioStreamWAV.LOOP_DISABLED and g.get_length() < 0.5, "grunt is a short one-shot")

	# ---- voice pool assignment
	var tm := FakeTraffic.new()
	var cr := FakeCrowd.new()
	root.add_child(tm)
	root.add_child(cr)
	ta.set_sources(tm, cr)
	ta.set_listener_override(Vector3.ZERO)
	var snap: Array = []
	for i in 12:
		snap.append(_veh(i, ["sedan", "suv", "bus", "cart", "delivery_bot", "pickup"][i % 6], Vector3(3.0 + i * 3.0, 0, 0)))
	snap.append(_veh(100, "sedan", Vector3(1.0, 0, 1.0), "abandoned", 0.0))
	snap.append(_veh(101, "sedan", Vector3(120.0, 0, 0)))
	tm.snap = snap
	ta.poll_now()
	var info: Dictionary = ta.get_debug_info()
	var voices: Dictionary = info.voices
	_ok(voices.size() == TA.MAX_VOICES, "fills all %d voices (got %d)" % [TA.MAX_VOICES, voices.size()])
	_ok(voices.has("v0") and voices.has("v7"), "nearest vehicles get voices")
	_ok(not voices.has("v11") and not voices.has("v101"), "farthest / out-of-range vehicles do not")
	_ok(not voices.has("v100"), "abandoned car is silent")
	var all_playing := true
	for k: Variant in voices:
		all_playing = all_playing and bool(voices[k].playing)
	_ok(all_playing, "assigned voices play")
	# speed -> pitch
	var slow: float = voices["v0"].pitch
	snap[0]["speed"] = 14.0
	ta.poll_now()
	_ok(float(ta.get_debug_info().voices["v0"].pitch) > slow, "pitch rises with speed")

	# ---- bus stop edge events
	snap[2]["state"] = "bus_stop"
	snap[2]["speed"] = 0.0
	ta.poll_now()
	var ids: Array = ta.get_event_log().map(func(e: Dictionary) -> StringName: return e.id)
	_ok(ids.has(&"bus_kneel_hiss") and ids.has(&"bus_door_open"), "bus_stop enter -> kneel + door open (%s)" % [ids])
	snap[2]["state"] = "cruise"
	ta.poll_now()
	ids = ta.get_event_log().map(func(e: Dictionary) -> StringName: return e.id)
	_ok(ids.has(&"bus_door_close"), "bus_stop leave -> door close")
	snap[3]["hazards"] = true
	ta.poll_now()
	ids = ta.get_event_log().map(func(e: Dictionary) -> StringName: return e.id)
	_ok(ids.has(&"vehicle_hazard_tick"), "hazards on -> hazard tick")

	# ---- scooters from the crowd
	cr.agents = [{"pos": Vector3(0, 0, 4), "state": "walk", "mount": 2, "index": 7}, {"pos": Vector3(0, 0, 5), "state": "walk", "mount": 0, "index": 8}]
	tm.snap = []
	ta.poll_now()
	voices = ta.get_debug_info().voices
	_ok(voices.has("s7") and not voices.has("s8"), "scooter rider gets a whine voice, walker does not")
	_ok(voices.size() == 1, "vehicles that left release their voices")

	# ---- crowd murmur
	cr.pos = []
	for i in 14:
		cr.pos.append(Vector3(randf_range(-10, 10), 0, randf_range(-10, 10)))
	ta.poll_now()
	var calm: float = ta.get_debug_info().murmur_target
	_ok(calm > 0.5, "dense crowd raises the murmur bed (%.2f)" % calm)
	cr.panic = true
	ta.poll_now()
	_ok(float(ta.get_debug_info().murmur_target) > calm and ta.get_debug_info().panic, "panic raises the murmur")
	cr.pos = []
	ta.poll_now()
	_ok(float(ta.get_debug_info().murmur_target) == 0.0, "no crowd -> murmur off")

	# ---- cinematic pause
	tm.snap = snap
	tm.paused = true
	ta.poll_now()
	_ok(ta.get_debug_info().voices.is_empty() and ta.get_debug_info().paused, "cinematic pause silences traffic")

	# ---- one-shot ids exist in the registry
	var reg_script: Script = load("res://audio/director/SoundRegistry.gd")
	var reg: Object = reg_script.new()
	for id: StringName in [TA.SFX_DOOR_OPEN, TA.SFX_DOOR_CLOSE, TA.SFX_KNEEL, TA.SFX_BRAKE, TA.SFX_HAZARD, TA.SFX_HORN_FAR,
			&"citybus_depart", &"train_whistle", &"train_bell", &"train_chuff"]:
		_ok(bool(reg.call(&"has_id", id)), "registry has %s" % id)

	ta.queue_free()
	tm.queue_free()
	cr.queue_free()
	if reg is Node:
		(reg as Node).free()
	print("test_traffic_audio: %d passed, %d failed" % [_passes, _fails])
	await process_frame
	quit(1 if _fails > 0 else 0)
