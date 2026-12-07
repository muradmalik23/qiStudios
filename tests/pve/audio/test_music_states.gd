extends SceneTree
## MusicDirector state machine: quantized transitions, combat hysteresis (injected clock), enable/disable,
## off frees resources, stingers. Run:
## Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_music_states.gd

const MD := preload("res://audio/music/MusicDirector.gd")

var fails := 0
var t := 100000
var md


func check(cond: bool, msg: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + msg)
	if not cond:
		fails += 1


func advance(ms: int, step: int = 40) -> void:
	var end := t + ms
	while t < end:
		t = mini(t + step, end)
		md.set_debug_clock_ms(t)
		md.update(t)
		# Music renders on a background thread (MusicRenderThread): let real time pass so the logical clock
		# runs at most ~4x real time and the thread can fill the rings, as it would in a real frame loop.
		OS.delay_usec(step * 250)


## Steps until cond(debug_info) is true; returns elapsed ms or -1 after max_ms.
func wait_for(cond: Callable, max_ms: int, step: int = 20) -> int:
	var t0 := t
	while t - t0 <= max_ms:
		if cond.call(md.debug_info()):
			return t - t0
		advance(step, step)
	return -1


func _initialize() -> void:
	# Run on the first frame: only then is root inside the tree, so AudioStreamPlayer.play() really starts.
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	md = MD.new()
	root.add_child(md)
	md.set_seed(42)
	md.set_debug_clock_ms(t)
	md.update(t)
	var res: Dictionary = md.debug_resources()
	check(md.get_state() == &"off" and res["players"] == 0 and res["generators"] == 0 and not res["synth"], "starts off with nothing allocated (%s)" % str(res))

	# ---------------------------------------------------------------- off -> menu is immediate
	md.set_state(&"menu")
	md.update(t)
	var di: Dictionary = md.debug_info()
	res = md.debug_resources()
	check(di["state"] == &"menu" and di["playing"] and res["generators"] == 1, "off->menu starts immediately on one generator (%s / %s)" % [di["state"], str(res)])
	advance(3000)
	di = md.debug_info()
	check(not di["crossfading"] and di["bar"] >= 1, "menu fade-in complete and bar clock running (bar %d, %s %s)" % [di["bar"], di["section"], di["key"]])
	check(int(di["frames_rendered"]) > 0 and md.is_processing(), "generator is being fed (%d frames rendered, rtf %.3f)" % [int(di["frames_rendered"]), float(di["rtf"])])

	# ---------------------------------------------------------------- menu -> combat is bar-quantized
	advance(370)  # land mid-bar
	var b_req: int = md.debug_info()["bar"]
	md.set_state(&"combat")
	md.update(t)
	di = md.debug_info()
	check(md.get_state() == &"combat" and di["state"] == &"menu" and di["pending"] == &"combat", "set_state(combat) mid-bar is pending until the bar line (state=%s pending=%s)" % [di["state"], di["pending"]])
	var last_bar := b_req
	var switched_bar := -1
	var t_req := t
	var guard := 0
	while guard < 400:
		guard += 1
		advance(10, 10)
		di = md.debug_info()
		if di["state"] == &"combat":
			switched_bar = last_bar
			break
		last_bar = di["bar"]
	check(switched_bar == b_req, "transition happened at the first bar line after the request (bar %d -> switch, waited %d ms)" % [b_req, t - t_req])
	check(t - t_req > 10, "transition was not immediate (waited %d ms)" % (t - t_req))
	res = md.debug_resources()
	check(di["crossfading"] and res["generators"] == 2, "two generator decks crossfade (%s)" % str(res))
	advance(1800)
	di = md.debug_info()
	res = md.debug_resources()
	check(not di["crossfading"] and res["generators"] == 1, "crossfade finished within 1.8 s and old deck freed (%s)" % str(res))

	# ---------------------------------------------------------------- explicit combat is sticky
	advance(15000, 80)
	check(md.get_state() == &"combat", "explicit set_state(combat) does not time out without activity")

	# ---------------------------------------------------------------- combat hysteresis from explore
	md.set_state(&"explore")
	var w := wait_for(func(d): return d["state"] == &"explore", 4000)
	check(w >= 0, "combat -> explore transition (%d ms)" % w)
	advance(1000)
	md.notify_combat_activity(0.05)
	md.update(t)
	check(md.get_state() == &"explore", "weak activity (0.05) does not enter combat")
	md.notify_combat_activity(1.0)
	var t_act := t
	md.update(t)
	check(md.get_state() == &"combat", "strong activity enters combat (target immediately)")
	w = wait_for(func(d): return d["state"] == &"combat", 4000)
	check(w >= 0, "combat music starts at the next bar line (%d ms)" % w)
	advance(6000 - (t - t_act))
	md.notify_combat_activity(0.8)   # refresh at t_act + 6000 -> hold until t_act + 16000
	var t_refresh := t
	advance(9900 - (t - t_refresh))
	check(md.get_state() == &"combat", "still combat 9.9 s after the last activity")
	advance(10000 - (t - t_refresh) + 40)
	check(md.get_state() == &"explore", "returns to explore 10 s after the last activity (t+%d ms)" % (t - t_refresh))
	w = wait_for(func(d): return d["state"] == &"explore", 4000)
	check(w >= 0, "explore music resumes at the next bar line (%d ms)" % w)

	# ---------------------------------------------------------------- intensity is smoothed
	md.set_intensity(1.0)
	advance(200)
	var i1: float = md.debug_info()["intensity"]
	advance(6000, 80)
	var i2: float = md.debug_info()["intensity"]
	check(i1 < 0.9 and i2 > 0.95, "intensity glides (200 ms: %.2f, 6 s: %.2f)" % [i1, i2])

	# ---------------------------------------------------------------- stingers
	var ok: bool = md.play_stinger(&"wave_clear")
	res = md.debug_resources()
	check(ok and res["stingers"] == 1 and res["generators"] == 2, "stinger plays on its own generator (%s)" % str(res))
	check(not md.play_stinger(&"nope"), "unknown stinger id is refused")
	advance(9000, 80)
	res = md.debug_resources()
	check(res["stingers"] == 0 and res["generators"] == 1, "stinger player freed after it ends (%s)" % str(res))

	# ---------------------------------------------------------------- disable: 1 s fade, then free everything
	md.set_enabled(false)
	md.update(t)
	di = md.debug_info()
	check(md.get_state() == &"off" and not di["playing"] and not md.is_enabled(), "set_enabled(false): reports off / not playing immediately")
	check(not md.play_stinger(&"victory"), "stingers refused while disabled")
	advance(500)
	res = md.debug_resources()
	check(res["generators"] == 1, "still fading at 0.5 s (%s)" % str(res))
	advance(700)
	res = md.debug_resources()
	check(res["players"] == 0 and res["generators"] == 0 and not res["synth"] and res["cache_bytes"] == 0 and not res["processing"], "after 1.2 s: no players/generators, caches freed, _process off (%s)" % str(res))
	md.set_state(&"boss")
	md.update(t)
	check(md.get_state() == &"off" and md.debug_resources()["players"] == 0, "set_state while disabled stays silent")

	# ---------------------------------------------------------------- re-enable resumes the requested state; boss variant
	md.set_boss_theme(&"carillon_overlord")
	md.set_enabled(true)
	md.update(t)
	di = md.debug_info()
	check(md.get_state() == &"boss" and di["state"] == &"boss" and di["boss_variant"] == &"boss_carillon" and md.debug_resources()["generators"] == 1, "re-enable resumes boss (Carillon variant) immediately")
	advance(2000)

	# ---------------------------------------------------------------- state off frees
	md.set_state(&"off")
	md.update(t)
	check(md.get_state() == &"off" and md.is_enabled(), "state off while enabled")
	advance(1200)
	res = md.debug_resources()
	check(res["players"] == 0 and res["generators"] == 0 and not res["synth"] and not res["processing"], "state off: everything freed after the 1 s fade (%s)" % str(res))

	# ---------------------------------------------------------------- force = immediate crossfade
	md.set_state(&"rest_stop")
	md.update(t)
	advance(1500)
	md.set_state(&"combat", true)
	md.update(t)
	check(md.debug_info()["state"] == &"combat", "force=true switches without waiting for the bar line")
	md.set_state(&"off")
	advance(1200)

	print("music_states: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	md.queue_free()
	# set_boss_theme(carillon) prewarms the Hail Purdue cue on a worker thread; join it before quitting.
	var hp: GDScript = load("res://audio/music/HailPurdueArrangement.gd")
	if hp != null and bool(hp.call(&"is_rendering")):
		hp.call(&"get_stream_blocking")
	quit(1 if fails > 0 else 0)
