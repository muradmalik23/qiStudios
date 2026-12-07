extends SceneTree
## hail_purdue_real (audio/music/HailPurdueArrangement.gd): renders, length in range, not silent, builds from
## solo bells into the band, cached + worker-thread path, baked preview WAV, and the music_enabled gate
## (MusicDirector + AudioDirector). Run:
## Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_hail_purdue.gd

const Arr := preload("res://audio/music/HailPurdueArrangement.gd")
const MD := preload("res://audio/music/MusicDirector.gd")
const DIRECTOR_PATH := "res://autoload/AudioDirector.gd"

var fails := 0
var passes := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + msg)
	if cond:
		passes += 1
	else:
		fails += 1


func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


static func _rms(s: AudioStreamWAV, t0: float, t1: float) -> float:
	var d: PackedByteArray = s.data
	var frames: int = d.size() / 4
	var a: int = clampi(int(t0 * s.mix_rate), 0, frames)
	var b: int = clampi(int(t1 * s.mix_rate), 0, frames)
	var acc := 0.0
	var n := 0
	var i := a
	while i < b:
		var l: float = d.decode_s16(i * 4) / 32768.0
		var r: float = d.decode_s16(i * 4 + 2) / 32768.0
		acc += l * l + r * r
		n += 2
		i += 4   # every 4th frame is plenty for an RMS estimate
	return sqrt(acc / maxf(1.0, float(n)))


static func _peak(s: AudioStreamWAV) -> float:
	var d: PackedByteArray = s.data
	var p := 0
	var i := 0
	while i < d.size():
		p = maxi(p, absi(d.decode_s16(i)))
		i += 2
	return p / 32768.0


func _count_cues(n: Node) -> int:
	var c := 0
	for ch in n.get_children():
		if String(ch.name).begins_with("HailPurdueCue") and not ch.is_queued_for_deletion():
			c += 1
		c += _count_cues(ch)
	return c


func _run() -> void:
	# ------------------------------------------------------------ score sanity
	var bars: Array = Arr.build_bars()
	var nev := 0
	for b in bars:
		nev += (b["events"] as Array).size()
	check(bars.size() == Arr.INTRO_BARS + Arr.CHORUS_BARS + 2 and nev > 400, "score builds: %d bars, %d events" % [bars.size(), nev])
	var intro_insts := {}
	for b in range(Arr.INTRO_BARS):
		for e in bars[b]["events"]:
			intro_insts[int(e[2])] = true
	var bells_only_first3 := true
	for b in range(3):
		for e in bars[b]["events"]:
			if int(e[2]) != Arr.StyleBank.CARILLON:
				bells_only_first3 = false
	check(bells_only_first3, "intro bars 0-2 are solo carillon (instruments in intro: %s)" % str(intro_insts.keys()))
	var tl: float = Arr.timeline_sec()
	check(tl >= 30.0 and tl <= 45.0, "timeline length %.2f s within 30-45 s" % tl)

	# ------------------------------------------------------------ synchronous render
	Arr.clear_cache()
	var t0 := Time.get_ticks_msec()
	var s: AudioStreamWAV = Arr.get_stream_blocking()
	var ms := Time.get_ticks_msec() - t0
	check(s != null, "renders an AudioStreamWAV (%d ms; stats %s)" % [ms, str(Arr.last_stats)])
	if s == null:
		_finish()
		return
	var dur: float = float(s.data.size()) / 4.0 / float(s.mix_rate)
	check(s.stereo and s.format == AudioStreamWAV.FORMAT_16_BITS and s.mix_rate == 32000, "16-bit stereo @ %d Hz" % s.mix_rate)
	check(dur >= 30.0 and dur <= 45.0, "rendered length %.2f s within 30-45 s" % dur)
	var rms_all: float = _rms(s, 0.0, dur)
	var peak: float = _peak(s)
	check(rms_all > 0.05, "not silent: overall RMS %.4f (%.1f dBFS)" % [rms_all, linear_to_db(maxf(rms_all, 1e-9))])
	check(peak > 0.5 and peak <= 1.0, "peak %.3f (normalised, no wrap)" % peak)
	var intro_sec: float = 4.0 * 240.0 / Arr.INTRO_BPM
	var rms_intro: float = _rms(s, 0.3, intro_sec - 1.2)
	var rms_band: float = _rms(s, intro_sec + 240.0 / Arr.BAND_BPM * 12.0, intro_sec + 240.0 / Arr.BAND_BPM * 16.0)
	check(rms_intro > 0.01, "solo-bell intro audible: RMS %.4f" % rms_intro)
	check(rms_band > rms_intro * 1.4, "builds into the band: final-refrain RMS %.4f vs intro %.4f (x%.2f)" % [rms_band, rms_intro, rms_band / maxf(rms_intro, 1e-6)])
	var rms_end: float = _rms(s, dur - 0.15, dur)
	check(rms_end < 0.02, "ends cleanly (last 150 ms RMS %.4f)" % rms_end)
	check(int(Arr.last_stats.get("dropped_voices", 0)) == 0, "no voices stolen by the polyphony cap (%d)" % int(Arr.last_stats.get("dropped_voices", 0)))
	check(Arr.get_stream() == s and Arr.is_ready(), "result is cached")

	# ------------------------------------------------------------ baked preview
	var err: int = Arr.save_wav(Arr.PREVIEW_PATH)
	var abs_path := ProjectSettings.globalize_path(Arr.PREVIEW_PATH)
	check(err == OK and FileAccess.file_exists(abs_path), "baked preview -> %s (err %d)" % [abs_path, err])

	# ------------------------------------------------------------ worker-thread path
	Arr.clear_cache()
	Arr.prewarm()
	check(Arr.is_rendering(), "prewarm() renders on a worker thread")
	var tw := Time.get_ticks_msec()
	while not Arr.is_ready() and Time.get_ticks_msec() - tw < 120000:
		await process_frame
	var s2: AudioStreamWAV = Arr.get_stream()
	check(s2 != null and s2.data.size() == s.data.size(), "threaded render matches (%d ms, %d bytes)" % [Time.get_ticks_msec() - tw, s2.data.size() if s2 else -1])

	# ------------------------------------------------------------ player node
	var p: AudioStreamPlayer = Arr.create_player(&"Music")
	root.add_child(p)
	await process_frame
	check(p.stream != null and p.stream == Arr.get_stream() and bool(p.call(&"is_cue_active")), "HailPurduePlayer starts with the cached stream on bus '%s'" % p.bus)
	p.call(&"fade_out", 0.0)
	await process_frame
	check(not is_instance_valid(p) or p.is_queued_for_deletion(), "fade_out frees the player")

	# ------------------------------------------------------------ MusicDirector gate
	var md = MD.new()
	root.add_child(md)
	md.set_seed(7)
	md.set_enabled(false)
	var r_off: bool = bool(md.play_stinger(Arr.ID))
	await process_frame
	check(not r_off and _count_cues(md) == 0, "MusicDirector: music disabled -> play_stinger(hail_purdue_real) skipped (ret %s, cues %d)" % [r_off, _count_cues(md)])
	md.set_enabled(true)
	var r_on: bool = bool(md.play_stinger(Arr.ID))
	await process_frame
	var cues_on := _count_cues(md)
	check(r_on and cues_on == 1, "MusicDirector: music enabled -> cue plays (ret %s, cues %d)%s" % [r_on, cues_on, "" if r_on else "  [hook not installed in MusicDirector.gd?]"])
	if cues_on > 0:
		var cue: Node = null
		for ch in md.get_children():
			if String(ch.name).begins_with("HailPurdueCue"):
				cue = ch
		check(cue != null and String((cue as AudioStreamPlayer).bus) == String(md.get(&"_bus_name")), "cue is on the music bus (%s)" % (String((cue as AudioStreamPlayer).bus) if cue else "?"))
		md.set_enabled(false)
		var tf := Time.get_ticks_msec()
		while _count_cues(md) > 0 and Time.get_ticks_msec() - tf < 3000:
			await process_frame
		check(_count_cues(md) == 0, "disabling music fades out a playing cue (%d ms)" % (Time.get_ticks_msec() - tf))
	md.queue_free()

	# ------------------------------------------------------------ AudioDirector gate
	var d: Node = root.get_node_or_null(^"AudioDirector")
	var own := false
	if d == null:
		var scr: Script = load(DIRECTOR_PATH)
		if scr != null:
			d = scr.new()
			d.name = "AudioDirectorHailTest"
			root.add_child(d)
			own = true
			for i in range(3):
				await process_frame
	if d == null:
		check(false, "AudioDirector available")
	else:
		var was_on: bool = bool(d.call(&"is_music_enabled"))
		var consts: Dictionary = d.get_script().get_script_constant_map() if d.get_script() else {}
		check(consts.has("STINGERS") and (consts["STINGERS"] as Array).has(Arr.ID), "AudioDirector.STINGERS lists hail_purdue_real")
		d.call(&"set_music_enabled", false)
		var base := _count_cues(d)
		var ok_sfx: bool = bool(d.call(&"play_sfx", Arr.ID))
		d.call(&"play_stinger", Arr.ID)
		await process_frame
		check(not ok_sfx and _count_cues(d) == base, "AudioDirector: music_enabled=false -> play_sfx/play_stinger(hail_purdue_real) give no playback (ret %s, cues %d)" % [ok_sfx, _count_cues(d)])
		d.call(&"set_music_enabled", true)
		var ok_on: bool = bool(d.call(&"play_sfx", Arr.ID))
		await process_frame
		check(ok_on and _count_cues(d) >= 1, "AudioDirector: music enabled -> play_sfx(hail_purdue_real) plays on Music (ret %s, cues %d)" % [ok_on, _count_cues(d)])
		d.call(&"set_music_enabled", false)
		d.call(&"set_music_enabled", was_on)   # restore the user's setting
		if own:
			d.queue_free()
	_finish()


func _finish() -> void:
	print("test_hail_purdue: (%d checks passed, %d failed)" % [passes, fails])
	quit(1 if fails > 0 else 0)
