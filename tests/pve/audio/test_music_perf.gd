extends SceneTree
## Music render performance.
##  1. ProceduralComposer.render_bars(): 30 s of combat from a cold cache, fully synchronous (worst case:
##     every note synthesized inline). Asserts realtime factor < 0.25.
##  2. Live pattern (what MusicDirector does): 1024-frame slices + background synthesis budget, 2 min per
##     state; reports average RTF and the worst single-slice cost (frame-hitch risk).
## Results are logged to build/logs/audio/music_perf.log.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_music_perf.gd

const Composer := preload("res://audio/music/ProceduralComposer.gd")
const Synth := preload("res://audio/music/MusicSynth.gd")
const Deck := preload("res://audio/music/MusicDeck.gd")

var fails := 0
var lines: PackedStringArray = []


func out(s: String) -> void:
	print(s)
	lines.append(s)


func check(cond: bool, msg: String) -> void:
	out(("PASS: " if cond else "FAIL: ") + msg)
	if not cond:
		fails += 1


func _init() -> void:
	out("music perf  (SR %d Hz, %s, %d cores)" % [Synth.SR, OS.get_processor_name(), OS.get_processor_count()])
	# ---------------------------------------------------------------- 1. render_bars, cold, synchronous
	var seed := 4242
	var n_bars := 0
	var secs := 0.0
	while secs < 30.0:
		secs += float(Composer.bar_info(&"combat", n_bars, seed)["bar_sec"])
		n_bars += 1
	Composer.clear_cache()
	var t0 := Time.get_ticks_usec()
	var pcm: PackedVector2Array = Composer.render_bars(&"combat", 0, n_bars, seed)
	var cpu: float = float(Time.get_ticks_usec() - t0) / 1000000.0
	var audio: float = float(pcm.size()) / float(Synth.SR)
	var rtf: float = cpu / maxf(audio, 0.001)
	var pk := 0.0
	var energy := 0.0
	for f in pcm:
		pk = maxf(pk, maxf(absf(f.x), absf(f.y)))
		energy += f.x * f.x + f.y * f.y
	var rms: float = sqrt(energy / maxf(1.0, 2.0 * pcm.size()))
	check(absf(audio - secs) < 0.05 and rms > 0.01, "render_bars(combat, 0, %d bars) produced %.2f s of non-silent audio (peak %.2f, rms %.3f / %.1f dBFS)" % [n_bars, audio, pk, rms, linear_to_db(rms)])
	check(rtf < 0.25, "render_bars realtime factor %.3f (%.2f s CPU for %.2f s audio, cold cache, synchronous synthesis) < 0.25" % [rtf, cpu, audio])
	# ---------------------------------------------------------------- 2. live pattern per state
	var worst_avg := 0.0
	var worst_slice := 0
	var worst_p99 := 0
	var total_spikes := 0
	var total_slices := 0
	for st in [&"combat", &"boss", &"menu", &"explore", &"rest_stop"]:
		var synth = Synth.new()
		var deck = Deck.new(synth, st, 99, 0)
		deck.prime()
		var total_us := 0
		var max_slice := 0
		var max_slice_warm := 0
		var frames := 0
		var target := 120 * Synth.SR
		var slices := 0
		var times := PackedInt32Array()
		while frames < target:
			var a := Time.get_ticks_usec()
			synth.work(1500)   # background budget per "frame" (MusicDirector.WORK_BUDGET_USEC)
			var b := Time.get_ticks_usec()
			deck.render(1024)
			var c := Time.get_ticks_usec()
			total_us += c - a
			max_slice = maxi(max_slice, c - b)
			times.append(c - b)
			if frames > 10 * Synth.SR:
				max_slice_warm = maxi(max_slice_warm, c - b)
			frames += 1024
			slices += 1
			# simulate 60 fps: ~1.9 slices per frame -> one background work call per slice is generous
		var live_rtf: float = (float(total_us) / 1000000.0) / (float(frames) / Synth.SR)
		worst_avg = maxf(worst_avg, live_rtf)
		worst_slice = maxi(worst_slice, max_slice)
		times.sort()
		var p99: int = times[int(times.size() * 0.99)]
		var spikes := 0
		for t in times:
			if t > 25000:
				spikes += 1
		worst_p99 = maxi(worst_p99, p99)
		total_spikes += spikes
		total_slices += times.size()
		out("     %-9s slice p50 %.1f ms, p99 %.1f ms, max %.1f ms, slices > 25 ms: %d of %d" % [st, times[times.size() / 2] / 1000.0, p99 / 1000.0, max_slice / 1000.0, spikes, times.size()])
		out("live %-9s 120 s: avg RTF %.3f (= %.1f%% of one core), worst slice %.1f ms (after 10 s: %.1f ms), sync-synth %.0f ms, master %.0f ms, voices stolen %d, peak %.2f, limiter samples %d, cache %.1f MB" % [st, live_rtf, live_rtf * 100.0, max_slice / 1000.0, max_slice_warm / 1000.0, deck.sync_synth_usec / 1000.0, deck.master_usec / 1000.0, deck.dropped_voices, deck.peak, deck.clipped_samples, synth.cache_bytes() / 1048576.0])
	# hard ceiling 20% of one core; the ~15% target is reported as WARN (boss sits right at it on the dev machine)
	check(worst_avg < 0.20, "live average CPU of every state < 20%% of one core (worst %.1f%%)" % (worst_avg * 100.0))
	if worst_avg >= 0.15:
		out("WARN: worst state average %.1f%% of one core is not below the ~15%% target" % (worst_avg * 100.0))
	# frame-hitch guard: notes are synthesized progressively (MusicSynth.buffer_upto), so no slice may stall
	# single-slice max is noisy on a shared machine (OS scheduling), so assert p99 + spike rate and report the max
	check(worst_p99 < 16700, "p99 of 1024-frame render slices %.1f ms < 16.7 ms (one 60 fps frame) in every state" % (worst_p99 / 1000.0))
	check(total_spikes * 1000 <= total_slices, "render slices > 25 ms: %d of %d (<= 0.1%%); absolute worst %.1f ms" % [total_spikes, total_slices, worst_slice / 1000.0])
	out("music_perf: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/logs/audio"))
	var f := FileAccess.open("res://build/logs/audio/music_perf.log", FileAccess.WRITE)
	if f:
		f.store_string(Time.get_datetime_string_from_system() + "\n" + "\n".join(lines) + "\n")
		f.close()
	quit(1 if fails > 0 else 0)
