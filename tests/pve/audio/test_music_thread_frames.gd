extends SceneTree
## Music render thread: real-clock frame test. MusicDirector in the tree, music ON, driven every frame with
## update() for ~66 s of real time: an intro (menu -> explore) followed by a mix of states, bar-quantized and
## forced crossfades, boss-theme swap and stingers. Measures:
##   - wall-clock frame time p99 < 16.7 ms (frames paced to 120 Hz by spin-wait, so a longer frame is real work)
##   - MusicDirector main-thread cost per frame (time spent in update()) p99 <= 1 ms
##   - ring underruns / generator skips (must be 0) and the minimum ring fill while playing
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_music_thread_frames.gd
## Optional user arg: -- --short  (20 s variant)

const MD := preload("res://audio/music/MusicDirector.gd")
const FRAME_P99_US := 16700
const MAIN_P99_US := 1000

var fails := 0
var md
var t0 := 0
var events: Array = []
var ev_i := 0
var frames: PackedInt64Array = PackedInt64Array()
var costs: PackedInt64Array = PackedInt64Array()
var last_us := 0
var end_ms := 66000
var intro_end_ms := 12000
var intro_frames: PackedInt64Array = PackedInt64Array()
var intro_costs: PackedInt64Array = PackedInt64Array()
var ring_min_ms := 1.0e9
var threaded_seen := false
var last_skips := 0
var last_under := 0
var frame_start_us := 0
const PACE_US := 8333   # 120 Hz frame pacing by spin-wait: a frame longer than this is real main-thread work


func check(cond: bool, msg: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + msg)
	if not cond:
		fails += 1


func _initialize() -> void:
	process_frame.connect(_start, CONNECT_ONE_SHOT)


func _start() -> void:
	Engine.max_fps = 0
	md = MD.new()
	root.add_child(md)
	md.set_seed(7)
	var short := OS.get_cmdline_user_args().has("--short")
	if short:
		end_ms = 20000
		intro_end_ms = 6000
		events = [
			[0, "state", &"menu"], [3000, "state", &"explore"], [6000, "state", &"combat"],
			[9000, "stinger", &"wave_clear"], [11000, "state", &"boss"], [15000, "state", &"rest_stop", true],
		]
	else:
		events = [
			[0, "state", &"menu"],
			[5000, "state", &"explore"],          # intro: menu -> explore (bar-quantized crossfade)
			[12000, "state", &"combat"],
			[16000, "intensity", 1.0],
			[18000, "stinger", &"wave_clear"],
			[22000, "state", &"boss"],
			[29000, "boss_theme", &"carillon_overlord"],   # boss -> boss_carillon crossfade (+ Hail Purdue prewarm thread)
			[36000, "state", &"rest_stop"],
			[40000, "intensity", 0.2],
			[43000, "state", &"combat", true],    # forced (immediate) crossfade
			[45000, "stinger", &"victory"],
			[48000, "state", &"explore"],
			[50000, "activity", 1.0],             # auto-combat from activity
			[55000, "state", &"menu"],
			[58500, "state", &"explore", true],
			[61000, "stinger", &"wave_clear"],
		]
	t0 = Time.get_ticks_msec()
	last_us = Time.get_ticks_usec()
	process_frame.connect(_frame)


func _frame() -> void:
	var now_us := Time.get_ticks_usec()
	var el := Time.get_ticks_msec() - t0
	var dt_us := now_us - last_us
	last_us = now_us
	while ev_i < events.size() and el >= int(events[ev_i][0]):
		var e: Array = events[ev_i]
		ev_i += 1
		match String(e[1]):
			"state":
				md.set_state(e[2], e.size() > 3 and bool(e[3]))
			"intensity":
				md.set_intensity(float(e[2]))
			"stinger":
				md.play_stinger(e[2])
			"boss_theme":
				md.set_boss_theme(e[2])
			"activity":
				md.notify_combat_activity(float(e[2]))
		print("[%6d ms] %s %s" % [el, e[1], str(e[2])])
		if el < 100:
			md.debug_reset_perf()
	var c0 := Time.get_ticks_usec()
	md.update()
	var cost := Time.get_ticks_usec() - c0
	if el > 200:   # skip the first frames (script load / first deck queue)
		frames.append(dt_us)
		costs.append(cost)
		if el < intro_end_ms:
			intro_frames.append(dt_us)
			intro_costs.append(cost)
	var di: Dictionary = md.debug_info()
	if cost > 1500:
		print("[%6d ms] update spike %d us (bar %d decks %d stingers %d xf %s)" % [el, cost, int(di["bar"]), int(di["decks"]), int(di["stingers_active"]), str(di["crossfading"])])
	if int(di["gen_skips"]) != last_skips or int(di["underruns"]) != last_under:
		print("[%6d ms] gen_skips %d underruns %d state %s xf %s decks %d stingers %d ring_ms %.0f" % [el, int(di["gen_skips"]), int(di["underruns"]), di["state"], str(di["crossfading"]), int(di["decks"]), int(di["stingers_active"]), float(di["ring_ms"])])
		last_skips = int(di["gen_skips"])
		last_under = int(di["underruns"])
	threaded_seen = threaded_seen or bool(di["threaded"])
	if el > 1500 and bool(di["playing"]) and not bool(di["crossfading"]):
		ring_min_ms = minf(ring_min_ms, float(di["ring_ms"]))
	if el >= end_ms:
		process_frame.disconnect(_frame)
		_finish()
		return
	while Time.get_ticks_usec() - now_us < PACE_US:
		pass


func _pct(a: PackedInt64Array, p: float) -> int:
	if a.is_empty():
		return 0
	var s := a.duplicate()
	s.sort()
	return int(s[clampi(int(s.size() * p), 0, s.size() - 1)])


func _max(a: PackedInt64Array) -> int:
	var m := 0
	for v in a:
		m = maxi(m, v)
	return m


func _finish() -> void:
	var di: Dictionary = md.debug_info()
	var f99 := _pct(frames, 0.99)
	var c99 := _pct(costs, 0.99)
	var if99 := _pct(intro_frames, 0.99)
	var ic99 := _pct(intro_costs, 0.99)
	print("METRIC: music_thread frames=%d frame_p50_us=%d frame_p99_us=%d frame_max_us=%d" % [frames.size(), _pct(frames, 0.5), f99, _max(frames)])
	print("METRIC: music_thread intro frames=%d frame_p99_us=%d update_p99_us=%d update_max_us=%d" % [intro_frames.size(), if99, ic99, _max(intro_costs)])
	print("METRIC: music_thread update_p50_us=%d update_p99_us=%d update_max_us=%d tick_avg_us=%.1f tick_max_us=%d" % [_pct(costs, 0.5), c99, _max(costs), float(di["main_usec_avg"]), int(di["main_usec_max"])])
	print("METRIC: music_thread underruns=%d gen_skips=%d ring_min_ms=%.0f render_slice_max_usec=%d ring_busy_skips=%d frames_rendered=%d rtf=%.3f threaded=%s" % [int(di["underruns"]), int(di["gen_skips"]), ring_min_ms, int(di["render_slice_max_usec"]), int(di["ring_busy_skips"]), int(di["frames_rendered"]), float(di["rtf"]), str(threaded_seen)])
	check(threaded_seen, "music renders on the background thread")
	check(if99 < FRAME_P99_US, "intro (music on) wall-frame p99 %.2f ms < 16.7 ms" % (float(if99) / 1000.0))
	check(f99 < FRAME_P99_US, "whole run wall-frame p99 %.2f ms < 16.7 ms (worst %.2f ms)" % [float(f99) / 1000.0, float(_max(frames)) / 1000.0])
	check(ic99 <= MAIN_P99_US, "intro MusicDirector.update p99 %d us <= 1 ms" % ic99)
	check(c99 <= MAIN_P99_US, "MusicDirector.update p99 %d us <= 1 ms over the state/crossfade mix (max %d us)" % [c99, _max(costs)])
	check(int(di["underruns"]) == 0 and int(di["gen_skips"]) == 0, "no underruns / generator skips (underruns=%d gen_skips=%d)" % [int(di["underruns"]), int(di["gen_skips"])])
	md.set_state(&"off")
	md.queue_free()
	var hp: GDScript = load("res://audio/music/HailPurdueArrangement.gd")
	if hp != null:
		hp.call(&"cancel_and_join")
	print("music_thread_frames: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
