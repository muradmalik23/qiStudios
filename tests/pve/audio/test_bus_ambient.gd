extends SceneTree
## BUS: AmbientBeds: bake quality (length, seamless loop, level), weather/zone/time/intensity gain logic,
## one-shot scheduling through director.play_sfx (train every 3-6 min, bell on the hour, birds by day),
## stop/fade, and the async WorkerThreadPool bake.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_bus_ambient.gd

const AmbientScript := preload("res://audio/director/AmbientBeds.gd")


class StubDirector:
	extends Node
	var clock: int = 1000
	var calls: Array = []
	var known := {&"train_horn": true, &"bell_toll": true}
	func now_ms() -> int:
		return clock
	func play_sfx(id: StringName, pos: Variant = null, opts: Dictionary = {}) -> bool:
		calls.append({"id": id, "pos": pos, "opts": opts, "t": clock})
		return true
	func has_sound(id: StringName) -> bool:
		return known.has(id)
	func set_music_enabled(_on: bool) -> void:
		pass


var _fails: int = 0
var _passes: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _analyze(s: AudioStreamWAV) -> Dictionary:
	var ch := 2 if s.stereo else 1
	var d := s.data
	var frames := d.size() / (2 * ch)
	var ss := 0.0
	var pk := 0
	var diff_sum := 0.0
	var seam := 0.0
	for c in ch:
		var prev := d.decode_s16(c * 2)
		for f in range(1, frames):
			var v := d.decode_s16((f * ch + c) * 2)
			diff_sum += absf(v - prev)
			ss += float(v) * v
			pk = maxi(pk, absi(v))
			prev = v
		var last := d.decode_s16(((frames - 1) * ch + c) * 2)
		var first := d.decode_s16(c * 2)
		seam = maxf(seam, absf(first - last))
	var mean_diff := diff_sum / float(maxi(1, (frames - 1) * ch))
	var rms := sqrt(ss / float(maxi(1, frames * ch))) / 32768.0
	return {"frames": frames, "rms_db": linear_to_db(maxf(rms, 1e-9)), "peak": pk / 32768.0, "mean_diff": mean_diff, "seam": seam}


func _run() -> void:
	for i in 2:
		await process_frame
	var director := StubDirector.new()
	director.name = "StubAudioDirector"
	root.add_child(director)

	# ---------------------------------------------------------------- bake (sync)
	var beds: Node = AmbientScript.new()
	beds.name = "AmbientBeds"
	beds.setup(director)
	director.add_child(beds)
	var ms: float = beds.bake_now()
	print("INFO: synchronous bake took %.0f ms" % ms)
	_check(beds.is_baked(), "bake_now() baked all layers")
	for layer in [&"wind", &"traffic", &"crowd", &"birds", &"rain"]:
		var s: AudioStreamWAV = beds.get_layer_stream(layer)
		_check(s != null, "%s: stream exists" % layer)
		if s == null:
			continue
		var a := _analyze(s)
		_check(s.loop_mode == AudioStreamWAV.LOOP_FORWARD and s.loop_begin == 0 and s.loop_end == int(a.frames), "%s: LOOP_FORWARD over the full buffer" % layer)
		_check(s.get_length() >= 20.0, "%s: length %.1f s >= 20 s" % [layer, s.get_length()])
		_check(s.stereo, "%s: stereo" % layer)
		_check(float(a.peak) < 0.995, "%s: no clipping (peak %.3f)" % [layer, a.peak])
		var floor_db := -55.0 if layer == &"birds" else -40.0
		_check(float(a.rms_db) > floor_db, "%s: audible content (rms %.1f dBFS)" % [layer, a.rms_db])
		# Seamless: the jump from last frame to first must look like an ordinary sample step.
		var allowed: float = maxf(6.0 * float(a.mean_diff), 60.0)
		_check(float(a.seam) <= allowed, "%s: seamless loop (seam step %.0f vs mean step %.1f)" % [layer, a.seam, a.mean_diff])
	var fx_stream: Variant = beds._cache[0x5EEDB011].get(&"birds_fx", [])
	_check(fx_stream is Array and (fx_stream as Array).size() >= 4, "bird one-shot fallback variants baked")

	# ---------------------------------------------------------------- start + layer logic
	beds.set_seed(1234)
	beds.start()
	_check(beds.is_running(), "start(): running")
	var players := 0
	for c in beds.get_children():
		if c is AudioStreamPlayer:
			players += 1
			_check((c as AudioStreamPlayer).bus == &"Ambient", "%s on Ambient bus" % c.name)
	_check(players >= 5, "5 bed players created (%d)" % players)
	var eb := root.get_node_or_null(^"EventBus")
	var have_eb := eb != null and eb.has_signal(&"weather_state_changed")
	_check(have_eb, "EventBus.weather_state_changed exists")
	var weather := func(id: StringName, wet: float) -> void:
		if have_eb:
			eb.emit_signal(&"weather_state_changed", id, wet)
		else:
			beds.set_weather(id, wet)
	beds.set_hour(10.0)
	weather.call(&"clear_night", 0.0)
	for i in 60:
		beds.update_gains(0.1)
	var g: Dictionary = beds.get_layer_gains()
	var t: Dictionary = beds.get_layer_targets()
	_check(float(g.wind) > 0.5 and float(g.traffic) > 0.3, "fade-in reaches wind/traffic (%.2f/%.2f)" % [g.wind, g.traffic])
	_check(float(t.rain) == 0.0 and float(g.rain) < 0.01, "clear weather: rain silent")
	var rain_p: AudioStreamPlayer = beds.get_node("Bed_rain")
	_check(not rain_p.playing, "clear weather: rain player stopped (zero CPU)")
	var wind_clear: float = t.wind
	weather.call(&"wabash_storm", 0.9)
	for i in 40:
		beds.update_gains(0.1)
	t = beds.get_layer_targets()
	_check(float(t.rain) > 0.9 and rain_p.playing, "storm: rain bed on (target %.2f)" % t.rain)
	_check(float(t.wind) > wind_clear * 1.5, "storm: wind boosted (%.2f > %.2f)" % [t.wind, wind_clear])
	_check(float(t.birds) == 0.0, "storm: no birds")
	weather.call(&"light_rain", 0.5)
	t = beds.get_layer_targets()
	_check(float(t.rain) > 0.3 and float(t.rain) < 0.9, "light rain: partial rain bed (%.2f)" % t.rain)
	weather.call(&"clear_night", 0.0)
	beds.set_hour(2.0)
	t = beds.get_layer_targets()
	_check(float(t.birds) < 0.01, "02:00: no birds (%.3f)" % t.birds)
	beds.set_hour(6.5)
	var dawn: float = beds.get_layer_targets().birds
	beds.set_hour(13.0)
	var noon: float = beds.get_layer_targets().birds
	_check(dawn > noon and noon > 0.3, "dawn chorus > midday birds > 0 (%.2f > %.2f)" % [dawn, noon])
	var full: Dictionary = beds.get_layer_targets()
	beds.set_intensity(0.5)
	var half: Dictionary = beds.get_layer_targets()
	_check(absf(float(half.wind) - float(full.wind) * 0.5) < 0.001 and absf(float(half.crowd) - float(full.crowd) * 0.5) < 0.001, "set_intensity(0.5) halves targets")
	beds.set_intensity(1.0)
	beds.set_zone(&"steam_tunnel")
	t = beds.get_layer_targets()
	_check(beds.get_zone() == &"tunnel" and float(t.wind) < 0.1 and float(t.rain) == 0.0 and float(t.birds) == 0.0 and float(t.crowd) == 0.0, "tunnel zone: near silence")
	beds.set_zone(&"dining")
	t = beds.get_layer_targets()
	_check(float(t.crowd) > float(full.crowd) and float(t.wind) < 0.2, "dining zone: more crowd, little wind")
	beds.set_zone(&"definitely_not_a_zone")
	_check(beds.get_zone() == &"campus", "unknown zone falls back to campus")

	# ---------------------------------------------------------------- one-shot scheduling (60 real minutes)
	director.calls.clear()
	beds._events.clear()
	var start_clock := director.clock
	var hour := 6.0
	beds.set_hour(hour)
	beds.tick(director.clock)
	var night_birds := 0
	var day_birds := 0
	var hour_changes := 0
	var last_hi := int(hour)
	for step in 3600:
		director.clock += 1000
		hour = fposmod(6.0 + float(director.clock - start_clock) / 180000.0, 24.0)  # 1 game hour / 180 s (WeatherTimeController default)
		beds.set_hour(hour)
		if int(hour) != last_hi:
			last_hi = int(hour)
			hour_changes += 1
		var before: int = beds._events.size()
		beds.tick(director.clock)
		for e in beds._events.slice(before):
			if e.kind == &"bird":
				if hour >= 21.0 or hour < 4.5:
					night_birds += 1
				else:
					day_birds += 1
	var trains: Array = []
	var bells: Array = []
	for c in director.calls:
		if c.id == &"train_horn":
			trains.append(c.t)
		elif c.id == &"bell_toll":
			bells.append(c)
	var min_gap := 100000000
	for i in range(1, trains.size()):
		min_gap = mini(min_gap, trains[i] - trains[i - 1])
	print("INFO: 60 min sim: trains=%d (min gap %d ms) bell strikes=%d hour changes=%d birds day=%d night=%d" % [trains.size(), min_gap, bells.size(), hour_changes, day_birds, night_birds])
	_check(trains.size() >= 9 and trains.size() <= 20, "train horn every 3-6 min (%d in 60 min)" % trains.size())
	_check(trains.size() < 2 or min_gap >= 180000, "train horns never closer than 3 min")
	_check(trains.is_empty() or int(trains[0]) - start_clock >= 60000, "no train horn right after start")
	var first_strikes := 0
	for b in bells:
		if float(b.opts.get("volume_db", 0.0)) > -9.5:
			first_strikes += 1
	_check(first_strikes == hour_changes, "one bell chime per in-game hour (%d chimes / %d hours)" % [first_strikes, hour_changes])
	_check(bells.size() > hour_changes and bells.size() <= hour_changes * 3, "bell toll count capped at 3 strikes (%d)" % bells.size())
	_check(day_birds >= 20, "birds during daytime (%d)" % day_birds)
	_check(night_birds == 0, "no birds at night (%d)" % night_birds)
	var bad_bus := 0
	for c in director.calls:
		if c.opts.get("bus", &"") != &"Ambient" or c.pos != null:
			bad_bus += 1
	_check(bad_bus == 0, "one-shots go through play_sfx on Ambient bus, 2D")
	var local_birds := 0
	for e in beds._events:
		if e.kind == &"bird" and e.local:
			local_birds += 1
	_check(local_birds == day_birds, "birds use local fallback when registry lacks amb_bird_chirp")
	director.known[&"amb_bird_chirp"] = true
	beds._sound_ok.clear()
	beds.set_hour(9.0)
	beds._next_bird_ms = 0
	director.calls.clear()
	var tries := 0
	while director.calls.is_empty() and tries < 50:
		tries += 1
		director.clock += 40000
		beds.set_hour(9.0)
		beds.tick(director.clock)
	var via_sfx := false
	for c in director.calls:
		if c.id == &"amb_bird_chirp":
			via_sfx = true
	_check(via_sfx, "birds route through play_sfx(amb_bird_chirp) once the registry knows it")
	# Clock reset (debug clock -1) must not stall the scheduler.
	director.clock = 5000
	beds.tick(director.clock)
	_check(int(beds._next_train_ms) - 5000 <= 180000 and int(beds._next_train_ms) > 5000, "backwards clock rebases schedule")

	# ---------------------------------------------------------------- stop
	beds.stop()
	_check(not beds.is_running(), "stop(): no longer running (fading)")
	for i in 30:
		beds.update_gains(0.1)
	var any_playing := false
	for c in beds.get_children():
		if c is AudioStreamPlayer and c.name.begins_with("Bed_") and (c as AudioStreamPlayer).playing:
			any_playing = true
	_check(not any_playing, "after fade-out all bed players stopped")
	var n_calls: int = director.calls.size()
	director.clock += 600000
	beds.tick(director.clock)
	_check(director.calls.size() == n_calls, "no one-shots after stop()")

	# ---------------------------------------------------------------- async bake (thread)
	AmbientScript._cache = {}
	var beds2: Node = AmbientScript.new()
	beds2.setup(director)
	director.add_child(beds2)
	var t0 := Time.get_ticks_msec()
	beds2.start()
	_check(not beds2.is_baked(), "start() without cache does not block (bake in background)")
	var frames := 0
	while not beds2.is_baked() and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
		frames += 1
	var wall := Time.get_ticks_msec() - t0
	print("INFO: threaded bake finished in %d ms over %d frames" % [wall, frames])
	_check(beds2.is_baked(), "threaded bake completed")
	_check(frames > 3, "main thread kept ticking during bake (%d frames)" % frames)
	_check(beds2.get_layer_stream(&"wind") != null and (beds2.get_node("Bed_wind") as AudioStreamPlayer).stream != null, "threaded bake attached streams to players")
	beds2.stop()

	director.queue_free()
	await process_frame
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
