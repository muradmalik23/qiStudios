extends SceneTree
## VOICE: actually renders voice audio (no ears involved) and checks it is sane.
## render_policy = always + render_sync so it runs under the Dummy driver.
##   * blip synth (player/clerk): non-silent, no clipping, length tracks the text
##   * vocoder (announcer/aurelius): non-silent, cached, cache hit on replay
##   * per-speaker pitch differs; syllable plan sane
##   * render cost per line is printed (main-thread cost if render_sync were used in game)

const VoiceManager := preload("res://audio/director/VoiceManager.gd")

var _fails := 0
var _passes := 0


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var code := _run()
	# Let the audio server retire the stopped playbacks before exit (otherwise they show up
	# as "leaked" AudioStreamPlaybackWAV instances when quitting in the same frame).
	await create_timer(0.3).timeout
	quit(code)


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", msg)


func _stats16(bytes: PackedByteArray) -> Dictionary:
	var n := bytes.size() / 2
	var peak := 0
	var sumsq := 0.0
	var clipped := 0
	for i in n:
		var s := bytes.decode_s16(i * 2)
		var a := absi(s)
		peak = maxi(peak, a)
		sumsq += float(s) * float(s)
		if a >= 32767:
			clipped += 1
	return {"frames": n, "peak": float(peak) / 32768.0, "rms": sqrt(sumsq / maxf(1.0, float(n))) / 32768.0, "clipped": clipped}


func _run() -> int:
	# Static helpers.
	var plan: Array = VoiceManager.syllable_plan("Delivery bots on the mall now!")
	var syl := plan.filter(func(x): return not (x as Dictionary).has("pause")).size()
	_ok(syl == 9, "syllable plan: 'Delivery bots on the mall now!' = 9 syllables (got %d)" % syl)
	var syl2 := VoiceManager.syllable_plan("Make the time.").filter(func(x): return not (x as Dictionary).has("pause")).size()
	_ok(syl2 == 3, "silent final e: 'Make the time.' = 3 syllables (got %d)" % syl2)
	var short_b: PackedByteArray = VoiceManager.render_blips("Reloading!", 180.0, 900.0, 1)
	var long_b: PackedByteArray = VoiceManager.render_blips("Delivery bots on the mall now, they are not bringing food!", 180.0, 900.0, 1)
	var ss := _stats16(short_b)
	var ls := _stats16(long_b)
	print("INFO: blip short %s" % [ss])
	print("INFO: blip long  %s" % [ls])
	_ok(ss["rms"] > 0.02 and ls["rms"] > 0.02, "blips are not silent")
	_ok(int(ss["clipped"]) == 0 and int(ls["clipped"]) == 0, "blips do not clip")
	_ok(int(ls["frames"]) > int(ss["frames"]) * 2, "longer text gives a longer blip line")
	var pa: Dictionary = VoiceManager.speaker_voice_params(&"player_1", &"player")
	var pb: Dictionary = VoiceManager.speaker_voice_params(&"player_2", &"player")
	var pc: Dictionary = VoiceManager.speaker_voice_params(&"clerk_ford", &"clerk")
	_ok(not is_equal_approx(float(pa["f0"]), float(pb["f0"])) or not is_equal_approx(float(pa["formant"]), float(pb["formant"])), "different players get different voices")
	_ok(pc.has("f0") and float(pc["f0"]) > 60.0, "clerk voice params")
	var det1 := VoiceManager.render_blips("Same line.", 200.0, 1000.0, 7)
	var det2 := VoiceManager.render_blips("Same line.", 200.0, 1000.0, 7)
	_ok(det1 == det2, "blip render is deterministic for the same seed")

	# Through the manager.
	var vm: Node = VoiceManager.new()
	vm.render_policy = &"always"
	vm.render_sync = true
	root.add_child(vm)
	vm.set_process(false)
	vm.setup(null)
	vm.set_chatter(&"normal")
	var cases := [
		[&"r_player", &"callout", 40, "Hound on the left, watch the pounce!", {"speaker": &"player_1", "voice": &"player"}],
		[&"r_clerk", &"clerk", 30, "Welcome to Ford. Hospital-grade healing, cafeteria-grade ambiance.", {"speaker": &"clerk_ford", "voice": &"clerk"}],
		[&"r_ann", &"announcer", 80, "Unauthorized gathering detected at Hovde Hall. Disperse or be dispersed.", {"voice": &"announcer"}],
	]
	for c in cases:
		vm.stop_all()
		vm.clear_queue()
		var before := int(vm.stats()["rendered"])
		var t0 := Time.get_ticks_usec()
		var ok: bool = vm.play_voice(c[0], c[1], c[2], 4.0, c[3], c[4])
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		_ok(ok, "%s accepted" % c[0])
		_ok(int(vm.stats()["rendered"]) == before + 1, "%s rendered one WAV" % c[0])
		var wav: AudioStreamWAV = null
		for k in vm._wav_cache:
			if str(k).ends_with(str(c[3])):
				wav = vm._wav_cache[k]["wav"]
		_ok(wav != null, "%s cached" % c[0])
		if wav != null:
			var st := _stats16(wav.data)
			print("INFO: %s render %.1f ms, %.2f s audio, %s" % [c[0], ms, wav.get_length(), st])
			_ok(float(st["rms"]) > 0.01, "%s audio not silent (rms %.4f)" % [c[0], st["rms"]])
			_ok(int(st["clipped"]) < int(st["frames"]) / 200, "%s audio not heavily clipped (%d)" % [c[0], st["clipped"]])
			_ok(wav.get_length() > 0.5 and wav.get_length() < 12.0, "%s length sane (%.2f s)" % [c[0], wav.get_length()])
		var cur: Dictionary = vm.current()
		_ok(not (cur["narrative"] as Dictionary).is_empty() or not (cur["barks"] as Array).is_empty(), "%s is the active line" % c[0])
	# Replay -> cache hit, no second render.
	vm.stop_all()
	vm.notify_state_changed()
	var r0 := int(vm.stats()["rendered"])
	var hits0 := int(vm.stats().get("render_cache_hits", 0))
	var t1 := Time.get_ticks_usec()
	vm.play_voice(&"r_ann_again", &"announcer", 85, 4.0, "Unauthorized gathering detected at Hovde Hall. Disperse or be dispersed.", {"voice": &"announcer"})
	print("INFO: cached replay %.2f ms" % (float(Time.get_ticks_usec() - t1) / 1000.0))
	_ok(int(vm.stats()["rendered"]) == r0 and int(vm.stats().get("render_cache_hits", 0)) == hits0 + 1, "replay of the same text is a cache hit")
	vm.stop_all()
	vm.free()
	print("%s: test_voice_render (%d checks passed, %d failed)" % ["PASS" if _fails == 0 else "FAIL", _passes, _fails])
	return 0 if _fails == 0 else 1
