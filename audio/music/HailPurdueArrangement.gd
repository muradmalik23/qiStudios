extends RefCounted
## BOILER DOWN: "hail_purdue_real", the Carillon-finale victory cue.
## An ORIGINAL synthesized arrangement of the public-domain 1912 fight song "Hail Purdue!"
## (music: Edward S. Wotawa; words: James R. Morrison). No recordings, no samples and no published
## arrangement are used: every note below is synthesized by MusicSynth and mixed by MusicDeck.
##
## Form (~42 s, Ab major, the song's traditional key):
##   bars 0-3   @100 BPM  solo carillon: first phrase ("Hail, hail to old Purdue! / All hail to our old gold
##                         and black!") with low bourdon bells; bar 3 ends in a riser + tom fill.
##   bars 4-19  @132 BPM  the full refrain with the synthwave band (bass, pads, arps, drums, brass lead,
##                         carillon doubling), built in three steps (4-7 / 8-11 / 12-19).
##   bar 20               "button": resolved tonic chord, crash, final bell toll.
##   bar 21               release tail (empty bar), faded out at the very end.
##
## MELODY CONFIDENCE (be honest): LOW-MEDIUM. Bars 0-3 reuse the team's existing StyleBank motif and the
## last line reuses StyleBank.HAIL_PURDUE_CADENCE. Both were transcribed from memory and could not be
## checked against the 1912 score (web searches returned no reliable note-level source). Lines 3-7 are
## reconstructed to fit the lyric's syllables and a conventional march harmony. Everything lives in
## the MELODY / CHORDS tables so a musician can fix it by ear without touching the engine.
##
## API (static, cached; no class_name, per project rule):
##   const HailPurdue := preload("res://audio/music/HailPurdueArrangement.gd")
##   HailPurdue.prewarm()                -> starts the background render (worker thread) if not cached
##   HailPurdue.is_ready() -> bool
##   HailPurdue.get_stream() -> AudioStreamWAV or null (non-blocking; joins a finished worker)
##   HailPurdue.get_stream_blocking()    -> renders synchronously if needed (tests, offline bake)
##   HailPurdue.render() -> AudioStreamWAV   (always a fresh render, uncached)
##   HailPurdue.create_player(bus) -> AudioStreamPlayer (HailPurduePlayer.gd: waits for the stream, plays
##                                       once, frees itself; fade_out(sec) to stop)
##   HailPurdue.save_wav(path) -> int (Error)

const StyleBank := preload("res://audio/music/StyleBank.gd")
const MusicTheory := preload("res://audio/music/MusicTheory.gd")
const Synth := preload("res://audio/music/MusicSynth.gd")
const Deck := preload("res://audio/music/MusicDeck.gd")

const SELF_PATH := "res://audio/music/HailPurdueArrangement.gd"
const PLAYER_PATH := "res://audio/music/HailPurduePlayer.gd"
const ID := &"hail_purdue_real"
const PREVIEW_PATH := "res://build/logs/audio/music_preview/hail_purdue_real.wav"

const KEY_ROOT := 56          # Ab3; melody degree 0 sits on Ab4 (68)
const INTRO_BPM := 100.0
const BAND_BPM := 132.0
const INTRO_BARS := 4
const CHORUS_BARS := 16
const TARGET_PEAK := 0.89     # ~ -1 dBFS
const FADE_TAIL_SEC := 0.6

## Refrain melody. [start (16ths from refrain start), duration (16ths), major-scale degree (0 = tonic Ab4)]
## Bars 0-3 are StyleBank.HAIL_PURDUE_MOTIF (same numbers); bars 14-15 broaden HAIL_PURDUE_CADENCE.
const MELODY := [
	# "Hail, hail to old Pur-due!  All hail..."
	[0, 4, 4], [4, 4, 4], [8, 2, 2], [10, 2, 3], [12, 4, 4], [16, 8, 2], [24, 4, 0], [28, 4, 2],
	# "...to our old gold and black!"
	[32, 4, 3], [36, 2, 3], [38, 2, 4], [40, 4, 5], [44, 4, 5], [48, 4, 4], [52, 4, 3], [56, 8, 1],
	# "Hail, hail to old Pur-due!  Our friend-"
	[64, 4, 4], [68, 4, 4], [72, 2, 2], [74, 2, 3], [76, 4, 4], [80, 8, 2], [88, 4, 2], [92, 4, 3],
	# "-ship may she nev-er lack,  Ev-"
	[96, 4, 4], [100, 4, 5], [104, 4, 3], [108, 4, 1], [112, 12, 0], [124, 4, 4],
	# "-er grate-ful, ev-er true,  Thus"
	[128, 4, 5], [132, 6, 7], [138, 2, 6], [140, 4, 5], [144, 4, 5], [148, 8, 4], [156, 4, 4],
	# "we raise our song a-new,  Of the"
	[160, 4, 5], [164, 6, 7], [170, 2, 6], [172, 4, 5], [176, 4, 3], [180, 8, 1], [188, 2, 2], [190, 2, 3],
	# "days we've spent with you,"
	[192, 4, 4], [196, 4, 5], [200, 4, 6], [204, 4, 7], [208, 12, 8],
	# "All hail our own Pur-due!"
	[224, 4, 4], [228, 4, 4], [232, 4, 5], [236, 4, 6], [240, 4, 7], [244, 12, 7],
]

## Harmony per refrain bar: [first-half chord degree, second-half chord degree] (0=I 1=ii 3=IV 4=V7 5=vi).
const CHORDS := [
	[0, 0], [0, 0], [3, 3], [4, 4],
	[0, 0], [0, 1], [1, 4], [0, 0],
	[3, 3], [0, 0], [3, 1], [4, 4],
	[0, 5], [1, 4], [0, 4], [0, 0],
]

static var _stream: AudioStreamWAV = null
static var _thread: Thread = null
static var _mutex: Mutex = Mutex.new()
static var _worker_result: AudioStreamWAV = null
static var _worker: RefCounted = null   # keeps the thread's instance alive until joined
static var last_render_ms: int = 0
static var last_stats: Dictionary = {}


## Exit path (MusicDirector.shutdown): cancel any background render (MusicDeck.offline_abort makes the
## in-flight deck.render return within one voice) and join the thread, so no worker thread is still
## running MusicSynth/MusicDeck code while the engine tears down. A cancelled render is discarded.
static func cancel_and_join() -> void:
	if _thread == null:
		return
	Deck.offline_abort = true
	_thread.wait_to_finish()
	Deck.offline_abort = false
	_thread = null
	_worker = null
	_mutex.lock()
	_worker_result = null
	_mutex.unlock()


# =====================================================================================  public API
static func prewarm() -> void:
	if _stream != null or _thread != null:
		return
	_worker = load(SELF_PATH).new()
	_thread = Thread.new()
	var err: int = _thread.start(_worker._thread_main, Thread.PRIORITY_LOW)
	if err != OK:
		push_warning("HailPurdueArrangement: worker thread failed (%d); will render synchronously on demand" % err)
		_thread = null
		_worker = null


static func is_ready() -> bool:
	return get_stream() != null


static func is_rendering() -> bool:
	return _thread != null and _stream == null


static func get_stream() -> AudioStreamWAV:
	if _stream != null:
		return _stream
	if _thread != null and not _thread.is_alive():
		_thread.wait_to_finish()
		_thread = null
		_worker = null
		_mutex.lock()
		_stream = _worker_result
		_worker_result = null
		_mutex.unlock()
	return _stream


static func get_stream_blocking() -> AudioStreamWAV:
	if get_stream() != null:
		return _stream
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
		_worker = null
		_mutex.lock()
		_stream = _worker_result
		_worker_result = null
		_mutex.unlock()
		if _stream != null:
			return _stream
	_stream = render()
	return _stream


static func clear_cache() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	_worker = null
	_stream = null
	_worker_result = null


static func duration_sec() -> float:
	var s := get_stream()
	if s == null:
		return timeline_sec()
	return float(s.data.size()) / 4.0 / float(s.mix_rate)


## Nominal length of the composed timeline (bars incl. the release tail), in seconds.
static func timeline_sec() -> float:
	var t := 0.0
	for r in build_bars():
		t += float(r["info"]["bar_sec"])
	return t


static func create_player(bus: StringName = &"Music") -> AudioStreamPlayer:
	var p: AudioStreamPlayer = load(PLAYER_PATH).new()
	p.bus = bus
	return p


static func save_wav(path: String = PREVIEW_PATH) -> int:
	var s := get_stream_blocking()
	if s == null:
		return ERR_CANT_CREATE
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	return s.save_to_wav(abs_path)


func _thread_main() -> void:
	var s := render()
	_mutex.lock()
	_worker_result = s
	_mutex.unlock()


# =====================================================================================  rendering
static func render() -> AudioStreamWAV:
	var t0 := Time.get_ticks_msec()
	var bars := build_bars()
	var synth = Synth.new()
	var deck = Deck.new(synth, &"menu", 1912, 0, bars)
	deck.abortable = true
	var total: int = deck.custom_length_samples()
	var pcm: PackedVector2Array = deck.render(total)
	if Deck.offline_abort:
		return null   # cancelled at shutdown: partial render, never cache it
	# peak-normalise (the deck already limits) and fade the release tail
	var peak := 0.0
	for fr in pcm:
		peak = maxf(peak, maxf(absf(fr.x), absf(fr.y)))
	var g: float = TARGET_PEAK / peak if peak > 0.0001 else 1.0
	g = minf(g, 4.0)
	var n := pcm.size()
	var fade_n: int = int(FADE_TAIL_SEC * Synth.SR)
	var bytes := PackedByteArray()
	bytes.resize(n * 4)
	var sum_sq := 0.0
	for i in range(n):
		var k: float = g
		if i > n - fade_n:
			k *= float(n - i) / float(fade_n)
		var l: float = clampf(pcm[i].x * k, -1.0, 1.0)
		var r: float = clampf(pcm[i].y * k, -1.0, 1.0)
		sum_sq += l * l + r * r
		bytes.encode_s16(i * 4, int(l * 32767.0))
		bytes.encode_s16(i * 4 + 2, int(r * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = Synth.SR
	wav.data = bytes
	last_render_ms = Time.get_ticks_msec() - t0
	last_stats = {
		"render_ms": last_render_ms, "seconds": float(n) / Synth.SR, "deck_peak": deck.peak,
		"gain": g, "rms": sqrt(sum_sq / maxf(1.0, 2.0 * n)), "dropped_voices": deck.dropped_voices,
		"limiter_samples": deck.clipped_samples, "bars": bars.size(),
	}
	return wav


# =====================================================================================  score
static func _deg(degree: int, octave_base: int = KEY_ROOT + 12) -> int:
	return MusicTheory.degree_to_midi(octave_base, &"major", degree)


static func _chord(deg: int, base: int) -> Array:
	return MusicTheory.chord_tones(base, &"major", deg, 4 if deg == 4 else 3)


static func _info(bar: int, bpm: float, section: StringName) -> Dictionary:
	return {"bar": bar, "bpm": bpm, "bar_sec": 240.0 / bpm, "silent": false, "section": section,
		"key_root": KEY_ROOT, "mode": &"major", "swing": 0.0, "key": "Ab major"}


## Returns MusicDeck custom bar records [{events, sig, info}], 16 steps per bar.
static func build_bars() -> Array:
	var bars: Array = []
	var intro_ev: Array = []
	var band_ev: Array = []   # absolute steps from the refrain start (bar 4)
	_score_intro(intro_ev)
	_score_band(band_ev)
	for b in range(INTRO_BARS):
		bars.append({"events": [], "sig": 0, "info": _info(b, INTRO_BPM, &"carillon_solo")})
	var band_bars := CHORUS_BARS + 2   # refrain + button + release tail
	for b in range(band_bars):
		var sec: StringName = &"refrain" if b < CHORUS_BARS else (&"button" if b == CHORUS_BARS else &"tail")
		bars.append({"events": [], "sig": 0, "info": _info(INTRO_BARS + b, BAND_BPM, sec)})
	for e in intro_ev:
		var b: int = clampi(int(floor(float(e[0]) / 16.0)), 0, INTRO_BARS - 1)
		var e2: Array = (e as Array).duplicate()
		e2[0] = float(e[0]) - 16.0 * b
		(bars[b]["events"] as Array).append(e2)
	for e in band_ev:
		var b: int = clampi(int(floor(float(e[0]) / 16.0)), 0, band_bars - 1)
		var e2: Array = (e as Array).duplicate()
		e2[0] = float(e[0]) - 16.0 * b
		(bars[INTRO_BARS + b]["events"] as Array).append(e2)
	for i in range(bars.size()):
		bars[i]["sig"] = MusicTheory.hash_ints([i, (bars[i]["events"] as Array).size(), 1912])
	return bars


## Bars 0-3: solo carillon, slightly rubato, with bourdon bells on the chord roots.
static func _score_intro(ev: Array) -> void:
	var C := StyleBank.CARILLON
	var Ld := StyleBank.L_LEAD
	var P := StyleBank.L_PAD
	# deterministic micro-timing (a carillonneur leans on the long notes)
	var lean := [0.0, 0.15, 0.05, 0.1, 0.0, 0.25, 0.1, 0.2]
	var idx := 0
	for m in MELODY:
		var st: int = int(m[0])
		if st >= INTRO_BARS * 16:
			break
		var d: int = int(m[1])
		var note: int = _deg(int(m[2])) + 12
		var vel: float = 0.72 if d >= 4 else 0.6
		if st % 16 == 0:
			vel += 0.08
		var s: float = float(st) + float(lean[idx % lean.size()])
		ev.append([s, float(d) + 6.0, C, note, vel, Ld])
		# long notes get a soft third below (a second bell), the way carillon players harmonise
		if d >= 8:
			ev.append([s + 0.05, float(d) + 6.0, C, _deg(int(m[2]) - 2) + 12, vel * 0.45, Ld])
		idx += 1
	# bourdon: low bell on each bar's chord root
	for b in range(INTRO_BARS):
		var deg: int = int(CHORDS[b][0])
		ev.append([float(b * 16), 14.0, C, _deg(deg, KEY_ROOT), 0.42, P])
		ev.append([float(b * 16 + 8), 8.0, C, _deg(deg + 4, KEY_ROOT), 0.22, P])
	# build into the band: riser + pad swell on V, tom fill
	var kit := StyleBank.KIT_SYNTHWAVE
	ev.append([56.0, 8.0, StyleBank.RISER, kit, 0.55, StyleBank.L_FX])
	for t in MusicTheory.voice_lead([], _chord(4, KEY_ROOT), 58, 72):
		ev.append([56.0, 8.5, StyleBank.PAD_WARM, int(t), 0.32, P])
	var fill := [[60.0, StyleBank.TOM_H, 0.5], [61.0, StyleBank.TOM_H, 0.6], [62.0, StyleBank.TOM_L, 0.7], [63.0, StyleBank.TOM_L, 0.85]]
	for f in fill:
		ev.append([float(f[0]), 1.0, int(f[1]), kit, float(f[2]), StyleBank.L_DRUMS])


## Bars 4-21 (steps relative to the refrain start).
static func _score_band(ev: Array) -> void:
	var kit := StyleBank.KIT_SYNTHWAVE
	var D := StyleBank.L_DRUMS
	var T := StyleBank.L_TOP
	var Bs := StyleBank.L_BASS
	var P := StyleBank.L_PAD
	var A := StyleBank.L_ARP
	var Ld := StyleBank.L_LEAD
	# ---------------------------------------------------------------- melody
	for m in MELODY:
		var st: float = float(m[0])
		var d: float = float(m[1])
		var bar: int = int(st) / 16
		var note: int = _deg(int(m[2]))
		var accent: float = 0.08 if int(st) % 16 == 0 else 0.0
		ev.append([st, d, StyleBank.BRASS, note, 0.74 + accent, Ld])
		ev.append([st, d + 4.0, StyleBank.CARILLON, note + 12, 0.34 + accent, Ld])
		if bar >= 8:
			ev.append([st, d, StyleBank.LEAD_SAW, note + 12, 0.36 + accent, Ld])
		if bar >= 12:
			# last two lines: brass harmony a third below
			ev.append([st, d, StyleBank.BRASS, _deg(int(m[2]) - 2), 0.5, Ld])
	# ---------------------------------------------------------------- harmony: pads, bass, arps
	var prev: Array = []
	for bar in range(CHORUS_BARS):
		for half in range(2):
			var deg: int = int(CHORDS[bar][half])
			var s0: float = float(bar * 16 + half * 8)
			var same_as_prev: bool = half == 1 and deg == int(CHORDS[bar][0])
			var voicing: Array = MusicTheory.voice_lead(prev, _chord(deg, KEY_ROOT), 56, 72)
			prev = voicing
			if not same_as_prev:
				var plen: float = 16.0 if (half == 0 and int(CHORDS[bar][1]) == deg) else 8.0
				for t in voicing:
					ev.append([s0, plen + 0.5, StyleBank.PAD_WARM, int(t), 0.36 if bar < 8 else 0.42, P])
			var broot: int = _deg(deg, KEY_ROOT - 24)
			if bar < 4:
				for q in range(2):   # build step 1: quarter-note bass
					ev.append([s0 + q * 4.0, 3.5, StyleBank.BASS_SAW, broot, 0.78, Bs])
			else:
				for e8 in range(4):  # 8ths with an octave pop on the off-beats
					var oct: int = 12 if (e8 % 2 == 1 and bar >= 8) else 0
					ev.append([s0 + e8 * 2.0, 1.8, StyleBank.BASS_SAW, broot + oct, 0.8 if e8 % 2 == 0 else 0.62, Bs])
			if bar >= 4:
				var arp_src: Array = voicing.duplicate()
				arp_src.sort()
				var arp: Array = []
				for t in arp_src:
					arp.append(int(t) + 12)
				arp.append(int(arp_src[0]) + 24)
				for k in range(8):
					var up: int = k % arp.size() if bar < 12 else (k * 2) % arp.size()
					ev.append([s0 + float(k), 1.4, StyleBank.PLUCK, int(arp[up]), 0.3 + (0.08 if k % 4 == 0 else 0.0), A])
	# ---------------------------------------------------------------- drums
	for bar in range(CHORUS_BARS):
		var b0: float = float(bar * 16)
		for q in range(4):
			ev.append([b0 + q * 4.0, 1.0, StyleBank.KICK, kit, 0.95 if q % 2 == 0 else 0.85, D])
		if bar < 4:
			ev.append([b0 + 4.0, 1.0, StyleBank.CLAP, kit, 0.55, D])
			ev.append([b0 + 12.0, 1.0, StyleBank.CLAP, kit, 0.6, D])
		else:
			ev.append([b0 + 4.0, 1.0, StyleBank.SNARE, kit, 0.78, D])
			ev.append([b0 + 12.0, 1.0, StyleBank.SNARE, kit, 0.82, D])
			if bar >= 12:
				ev.append([b0 + 4.0, 1.0, StyleBank.CLAP, kit, 0.45, D])
				ev.append([b0 + 12.0, 1.0, StyleBank.CLAP, kit, 0.45, D])
		if bar >= 4 and bar < 12:
			for h in range(4):
				ev.append([b0 + 2.0 + h * 4.0, 1.0, StyleBank.HAT, kit, 0.4, T])
		elif bar >= 12:
			for h in range(16):
				var hv: float = 0.42 if h % 4 == 2 else (0.26 if h % 2 == 0 else 0.2)
				ev.append([b0 + float(h), 1.0, StyleBank.OHAT if h % 4 == 2 else StyleBank.HAT, kit, hv, T])
	for c in [0, 8, 12]:
		ev.append([float(c * 16), 12.0, StyleBank.CRASH, kit, 0.75, T])
	# fills: snare build before "Ever grateful" (bar 7), toms before the final line (bar 13)
	for k in range(4):
		ev.append([7.0 * 16.0 + 12.0 + k, 1.0, StyleBank.SNARE, kit, 0.5 + 0.12 * k, D])
	var toms := [[13 * 16 + 12, StyleBank.TOM_H, 0.6], [13 * 16 + 13, StyleBank.TOM_H, 0.7], [13 * 16 + 14, StyleBank.TOM_L, 0.8], [13 * 16 + 15, StyleBank.TOM_L, 0.9]]
	for f in toms:
		ev.append([float(f[0]), 1.0, int(f[1]), kit, float(f[2]), D])
	ev.append([13.0 * 16.0 + 8.0, 8.0, StyleBank.RISER, kit, 0.4, StyleBank.L_FX])
	# ---------------------------------------------------------------- button (bar 16): resolved I chord
	var bb: float = float(CHORUS_BARS * 16)
	ev.append([bb, 1.0, StyleBank.KICK, kit, 1.0, D])
	ev.append([bb, 1.0, StyleBank.SNARE, kit, 0.7, D])
	ev.append([bb, 16.0, StyleBank.CRASH, kit, 0.85, T])
	for t in MusicTheory.voice_lead(prev, _chord(0, KEY_ROOT), 56, 72):
		ev.append([bb, 15.0, StyleBank.PAD_WARM, int(t), 0.45, P])
	for t in [0, 2, 4, 7]:
		ev.append([bb, 12.0, StyleBank.BRASS, _deg(t), 0.62, Ld])
	ev.append([bb, 14.0, StyleBank.BASS_SAW, _deg(0, KEY_ROOT - 24), 0.85, Bs])
	ev.append([bb, 16.0, StyleBank.BASS_SUB, _deg(0, KEY_ROOT - 24), 0.6, Bs])
	ev.append([bb, 20.0, StyleBank.CARILLON, _deg(7) + 12, 0.7, Ld])
	ev.append([bb, 20.0, StyleBank.CARILLON, _deg(0), 0.55, Ld])
	ev.append([bb + 8.0, 16.0, StyleBank.CARILLON, _deg(0, KEY_ROOT), 0.5, P])
