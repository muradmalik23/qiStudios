extends RefCounted
## BOILER DOWN music deck: streams one (state, seed) composer timeline (or a custom bar list, for stingers)
## into stereo frames.
##
## Cost model (GDScript is slow per sample, so the per-voice inner loop is kept to ONE multiply-add):
##  * notes are synthesized once into mono buffers by MusicSynth (cached, background-synthesized);
##  * every voice is summed MONO into one of 8 pan/route buses (fixed pan positions L / C / R);
##  * the master stage (per output sample) does pan matrix, kick side-chain duck, ping-pong delay and a
##    peak limiter on those 8 buses.
## No class_name (project rule).

const StyleBank := preload("res://audio/music/StyleBank.gd")
const Composer := preload("res://audio/music/ProceduralComposer.gd")
const Synth := preload("res://audio/music/MusicSynth.gd")

const SR := Synth.SR
const MAX_VOICES := 48
const LOOKAHEAD_SEC := 2.5
const LIM_THR := 0.72

# voice record indices
const V_START := 0
const V_KEY := 1
const V_BUF := 2
const V_GAIN := 3
const V_LAYER := 4
const V_BUS := 5
const V_DRUM := 6
const V_DONE := 7   # true once V_BUF holds the complete, cached note

# mono buses
const B_DRY_C := 0   # kick, toms, risers, fx (not ducked, no send)
const B_DRY_L := 1   # panned percussion left
const B_DRY_R := 2   # panned percussion right
const B_SNARE := 3   # snare / clap (small delay send)
const B_BASS := 4    # bass (ducked, no send)
const B_MUS_L := 5   # tonal left (ducked, send)
const B_MUS_R := 6   # tonal right (ducked, send)
const B_MUS_C := 7   # tonal centre: leads, carillon (ducked, send)
const NUM_BUSES := 8

var synth
var state: StringName
var seed: int
var style: Dictionary
var first_bar: int = 0
var bar: int = 0                 # next bar to schedule
var stream_pos: int = 0          # absolute sample index of the next rendered frame
var next_bar_start: int = 0
var scheduled: Array = []        # [[bar_index, start_abs, info, n_samples], ...] (recent)
var custom_bars: Array = []
var _voices: Array = []
var _kicks: Array = []
var _lg_prev := PackedFloat32Array()
var _lg := PackedFloat32Array()
var _bus: Array = []             # NUM_BUSES x PackedFloat32Array
var _dl := PackedFloat32Array()
var _dr := PackedFloat32Array()
var _dpos: int = 0
var _dlen: int = 1
var _lp_l: float = 0.0
var _lp_r: float = 0.0
var _duck: float = 0.0
var _duck_depth: float = 0.0
var _wet: float = 0.2
var _fb: float = 0.3
var _master: float = 1.0
var _quiet_samples: int = 0
var _lim: float = 1.0
var render_usec: int = 0
var sync_synth_usec: int = 0      # part of render_usec spent synthesizing notes synchronously (cache misses)
var master_usec: int = 0          # part of render_usec spent in the master stage
var rendered_frames: int = 0
var peak: float = 0.0             # pre-limiter peak
## Offline-render cancellation (HailPurdueArrangement's background render): when `abortable` is set and
## the shared static flag is raised (at shutdown), _render stops synthesising and returns silence fast.
static var offline_abort: bool = false
var abortable: bool = false
var clipped_samples: int = 0      # samples where the limiter had to reduce gain
var dropped_voices: int = 0       # voices stolen by the polyphony cap


## p_custom_bars: optional explicit bar records [{events, sig, info}] (stingers); past the end = silence.
func _init(p_synth, p_state: StringName, p_seed: int, p_first_bar: int = 0, p_custom_bars: Array = []) -> void:
	synth = p_synth
	state = p_state
	seed = p_seed
	custom_bars = p_custom_bars
	var base: StringName = &"boss" if p_state == &"boss_carillon" else p_state
	style = StyleBank.get_style(base)
	first_bar = p_first_bar
	bar = p_first_bar
	_lg_prev.resize(StyleBank.NUM_LAYERS)
	_lg.resize(StyleBank.NUM_LAYERS)
	for i in range(StyleBank.NUM_LAYERS):
		_lg_prev[i] = 1.0
		_lg[i] = 1.0
	for b in range(NUM_BUSES):
		_bus.append(PackedFloat32Array())
	_duck_depth = float(style.get("duck", 0.0))
	_wet = float(style.get("delay_wet", 0.2))
	_fb = float(style.get("delay_fb", 0.3))
	_master = db_to_linear(float(style.get("level_db", 0.0))) * 0.9
	if not custom_bars.is_empty():
		_duck_depth = 0.0
		_wet = 0.22
		_fb = 0.3
		_master = db_to_linear(-4.0) * 0.9
	var info: Dictionary = _bar_info(first_bar)
	var beat_sec: float = 60.0 / float(info["bpm"])
	_dlen = maxi(64, int(beat_sec * float(style.get("delay_beats", 0.75)) * SR))
	_dl.resize(_dlen)
	_dr.resize(_dlen)
	_dl.fill(0.0)
	_dr.fill(0.0)


func _bar_record(b: int) -> Dictionary:
	if custom_bars.is_empty():
		return Composer.get_bar(state, b, seed)
	if b >= 0 and b < custom_bars.size():
		return custom_bars[b]
	var last: Dictionary = custom_bars[custom_bars.size() - 1]
	var inf: Dictionary = (last["info"] as Dictionary).duplicate()
	inf["silent"] = true
	inf["bar"] = b
	return {"events": [], "sig": 0, "info": inf}


func _bar_info(b: int) -> Dictionary:
	if custom_bars.is_empty():
		return Composer.bar_info(state, b, seed)
	return _bar_record(b)["info"]


## Total samples of the custom timeline (0 when streaming a composer state).
func custom_length_samples() -> int:
	var t := 0
	for r in custom_bars:
		t += int(round(float(r["info"]["bar_sec"]) * SR))
	return t


func set_layer_gains(g: PackedFloat32Array) -> void:
	for i in range(mini(g.size(), StyleBank.NUM_LAYERS)):
		_lg[i] = g[i]


## Layer gains for an intensity 0..1, from the style's [x0, x1, min_gain] table (smoothstep ramp).
static func layer_gains_for(style_d: Dictionary, intensity: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(StyleBank.NUM_LAYERS)
	var tab: Array = style_d.get("layers", [])
	for i in range(StyleBank.NUM_LAYERS):
		if i >= tab.size():
			out[i] = 1.0
			continue
		var t: Array = tab[i]
		var x0: float = float(t[0])
		var x1: float = float(t[1])
		var mn: float = float(t[2])
		var k: float = 1.0
		if x1 > x0:
			k = smoothstep(x0, x1, intensity)
		elif intensity < x0:
			k = 0.0
		out[i] = mn + (1.0 - mn) * k
	return out


func current_info() -> Dictionary:
	for i in range(scheduled.size() - 1, -1, -1):
		if int(scheduled[i][1]) <= stream_pos:
			var inf: Dictionary = scheduled[i][2]
			return inf
	if not scheduled.is_empty():
		return scheduled[0][2]
	return _bar_info(first_bar)


func current_bar() -> int:
	for i in range(scheduled.size() - 1, -1, -1):
		if int(scheduled[i][1]) <= stream_pos:
			return int(scheduled[i][0])
	return first_bar


func active_voice_count() -> int:
	var c := 0
	for v in _voices:
		if int(v[V_START]) <= stream_pos:
			c += 1
	return c


## Schedules the first LOOKAHEAD_SEC of notes so MusicSynth.work() can synthesize them before playback.
func prime() -> void:
	_schedule_ahead(stream_pos + int(LOOKAHEAD_SEC * SR))


## Schedules the whole custom timeline (stingers) so all its notes get synthesized in the background.
func prime_all() -> void:
	if not custom_bars.is_empty():
		_schedule_ahead(custom_length_samples() - 1)


## True once every note needed by the scheduled part of the timeline is synthesized.
func is_primed() -> bool:
	for v in _voices:
		if not bool(v[V_DONE]) and not synth.has_buffer(int(v[V_KEY])):
			return false
	return true


# =====================================================================================  scheduling
func _schedule_ahead(horizon: int) -> void:
	while next_bar_start <= horizon:
		_schedule_bar()


func _schedule_bar() -> void:
	var rec: Dictionary = _bar_record(bar)
	var info: Dictionary = rec["info"]
	var n_samples: int = int(round(float(info["bar_sec"]) * SR))
	var step: float = float(n_samples) / 16.0
	var swing: float = float(info.get("swing", 0.0))
	scheduled.append([bar, next_bar_start, info, n_samples])
	if scheduled.size() > 8:
		scheduled.pop_front()
	for e in rec["events"]:
		var st: float = float(e[0])
		var off: float = st * step
		if swing > 0.0 and int(st) % 2 == 1 and absf(st - floor(st)) < 0.01:
			off += swing * step
		var start_abs: int = next_bar_start + int(off)
		var inst: int = int(e[2])
		var midi: int = int(e[3])
		var dur_samples: int = maxi(64, int(float(e[1]) * step))
		var key: int = synth.request(inst, midi, dur_samples)
		var layer: int = int(e[5])
		var is_drum: bool = StyleBank.is_drum(inst)
		var bus: int = _bus_for(inst, midi, st, layer, is_drum)
		_voices.append([start_abs, key, PackedFloat32Array(), float(e[4]), layer, bus, is_drum, false])
		if inst == StyleBank.KICK:
			_kicks.append(start_abs)
	next_bar_start += n_samples
	bar += 1


func _bus_for(inst: int, midi: int, st: float, layer: int, is_drum: bool) -> int:
	if is_drum:
		match inst:
			StyleBank.SNARE, StyleBank.CLAP:
				return B_SNARE
			StyleBank.HAT, StyleBank.OHAT, StyleBank.TOM_H, StyleBank.CRASH:
				return B_DRY_R
			StyleBank.SHAKER, StyleBank.RIM, StyleBank.TOM_L:
				return B_DRY_L
			StyleBank.METAL:
				return B_DRY_R if int(st) % 8 < 4 else B_DRY_L
		return B_DRY_C
	if layer == StyleBank.L_BASS:
		return B_BASS
	match inst:
		StyleBank.PAD_WARM, StyleBank.PAD_GLASS, StyleBank.PAD_CHOIR, StyleBank.EPIANO:
			var p: int = posmod(midi * 7, 3)
			return B_MUS_L if p == 0 else (B_MUS_R if p == 1 else B_MUS_C)
		StyleBank.PLUCK, StyleBank.BELL:
			return B_MUS_L if int(st) % 2 == 0 else B_MUS_R
	return B_MUS_C


# =====================================================================================  rendering
func render(n: int) -> PackedVector2Array:
	var t0 := Time.get_ticks_usec()
	var w0: int = synth.work_usec_total
	var r := _render(n)
	render_usec += Time.get_ticks_usec() - t0
	sync_synth_usec += synth.work_usec_total - w0
	rendered_frames += n
	return r


func _render(n: int) -> PackedVector2Array:
	var s0: int = stream_pos
	var s1: int = s0 + n
	_schedule_ahead(s1 + int(LOOKAHEAD_SEC * SR))
	var out := PackedVector2Array()
	out.resize(n)
	# polyphony cap: steal the oldest non-drum voices that are already sounding
	var active := 0
	for v in _voices:
		if int(v[V_START]) < s1:
			active += 1
	if active > MAX_VOICES:
		var excess: int = active - MAX_VOICES
		var i := 0
		while excess > 0 and i < _voices.size():
			var v: Array = _voices[i]
			if int(v[V_START]) < s0 and not bool(v[V_DRUM]):
				_voices.remove_at(i)
				excess -= 1
				dropped_voices += 1
			else:
				i += 1
	var any_input := false
	for v in _voices:
		if int(v[V_START]) < s1:
			any_input = true
			break
	if not any_input:
		_quiet_samples += n
		if _quiet_samples > _dlen * 12 + SR:
			# fully silent (explore gaps, stinger tails): skip all DSP
			_lg_prev = _lg.duplicate()
			stream_pos = s1
			return out
	else:
		_quiet_samples = 0
	for b in range(NUM_BUSES):
		var bb: PackedFloat32Array = _bus[b]
		bb.resize(n)
		bb.fill(0.0)
		_bus[b] = bb
	var idx := 0
	while idx < _voices.size():
		if abortable and offline_abort:
			stream_pos = s1
			return out
		var v: Array = _voices[idx]
		var vstart: int = v[V_START]
		if vstart >= s1:
			idx += 1
			continue
		var buf: PackedFloat32Array = v[V_BUF]
		var o0: int = maxi(s0, vstart)
		var rel: int = o0 - vstart
		if not bool(v[V_DONE]):
			# progressive: only synthesize as far as this slice needs (no whole-note hitch)
			var key: int = v[V_KEY]
			buf = synth.buffer_upto(key, s1 - vstart)
			v[V_BUF] = buf
			v[V_DONE] = synth.has_buffer(key)
			if buf.is_empty():
				_voices.remove_at(idx)
				continue
		var blen: int = buf.size()
		if rel >= blen:
			_voices.remove_at(idx)
			continue
		var cnt: int = mini(s1 - o0, blen - rel)
		var layer: int = v[V_LAYER]
		var gv: float = v[V_GAIN]
		var g0: float = gv * _lg_prev[layer]
		var g1: float = gv * _lg[layer]
		var o: int = o0 - s0
		var d: int = rel - o   # buf index = out index + d
		var bus: PackedFloat32Array = _bus[int(v[V_BUS])]
		if absf(g1 - g0) < 0.0005:
			if g1 > 0.0001:
				for k in range(o, o + cnt):
					bus[k] += buf[k + d] * g1
		else:
			var ga: float = g0 + (g1 - g0) * float(o) / float(n)
			var dg: float = (g1 - g0) / float(n)
			for k in range(o, o + cnt):
				bus[k] += buf[k + d] * ga
				ga += dg
		if rel + cnt >= blen:
			_voices.remove_at(idx)
			continue
		idx += 1
	_lg_prev = _lg.duplicate()
	var tm := Time.get_ticks_usec()
	_master_bus(out, s0, n)
	master_usec += Time.get_ticks_usec() - tm
	stream_pos = s1
	return out


func _master_bus(out: PackedVector2Array, s0: int, n: int) -> void:
	while not _kicks.is_empty() and int(_kicks[0]) < s0:
		_kicks.pop_front()
	var next_kick: int = int(_kicks[0]) - s0 if not _kicks.is_empty() else 1 << 40
	var kidx := 0
	var kduck: float = exp(-1.0 / (0.16 * SR))
	var duck: float = _duck
	var depth: float = _duck_depth
	var dl := _dl
	var dr := _dr
	var dpos: int = _dpos
	var dlen: int = _dlen
	var fb: float = _fb
	var wet: float = _wet
	var lpl: float = _lp_l
	var lpr: float = _lp_r
	var damp: float = 0.35
	var m: float = _master
	var b_dc: PackedFloat32Array = _bus[B_DRY_C]
	var b_dl: PackedFloat32Array = _bus[B_DRY_L]
	var b_dr: PackedFloat32Array = _bus[B_DRY_R]
	var b_sn: PackedFloat32Array = _bus[B_SNARE]
	var b_bs: PackedFloat32Array = _bus[B_BASS]
	var b_ml: PackedFloat32Array = _bus[B_MUS_L]
	var b_mr: PackedFloat32Array = _bus[B_MUS_R]
	var b_mc: PackedFloat32Array = _bus[B_MUS_C]
	var pk: float = peak
	var clipped: int = clipped_samples
	var lim: float = _lim
	var lim_rel: float = 1.0 - exp(-1.0 / (0.12 * SR))
	const SIDE := 0.38  # opposite-channel bleed for the L/R buses (pan ~ +-0.45)
	for i in range(n):
		if i >= next_kick:
			duck = depth
			while kidx < _kicks.size() and int(_kicks[kidx]) - s0 <= i:
				kidx += 1
			next_kick = int(_kicks[kidx]) - s0 if kidx < _kicks.size() else 1 << 40
		var dg: float = 1.0 - duck
		duck *= kduck
		var ml: float = b_ml[i] * dg
		var mr: float = b_mr[i] * dg
		var mc: float = b_mc[i] * dg
		var sn: float = b_sn[i]
		var c: float = b_dc[i] + sn + b_bs[i] * dg + mc
		var pl: float = b_dl[i]
		var pr: float = b_dr[i]
		var send: float = (ml + mr + mc) * 0.3 + sn * 0.16 + (pl + pr) * 0.04
		var yl: float = dl[dpos]
		var yr: float = dr[dpos]
		lpl += (yr * fb - lpl) * damp
		lpr += (yl * fb - lpr) * damp
		dl[dpos] = send + lpl
		dr[dpos] = lpr
		dpos += 1
		if dpos >= dlen:
			dpos = 0
		var l: float = (c + ml + pl + (mr + pr) * SIDE + yl * wet) * m
		var r: float = (c + mr + pr + (ml + pl) * SIDE + yr * wet) * m
		var a_m: float = maxf(absf(l), absf(r))
		if a_m > pk:
			pk = a_m
		# peak limiter: instant attack, ~120 ms release (pre-limit peak is reported in `peak`)
		if a_m * lim > LIM_THR:
			lim = LIM_THR / a_m
			clipped += 1
		else:
			lim += (1.0 - lim) * lim_rel
		out[i] = Vector2(l * lim, r * lim)
	for k in range(kidx):
		_kicks.pop_front()
	_duck = duck
	_dpos = dpos
	_lp_l = lpl
	_lp_r = lpr
	peak = pk
	clipped_samples = clipped
	_lim = lim


## Offline: render n_bars from the current position (synchronous; used by tests and the bake tool).
func render_bars_offline(n_bars: int, slice: int = 2048) -> PackedVector2Array:
	var total: int = 0
	var b0: int = current_bar() if stream_pos > 0 else first_bar
	for b in range(b0, b0 + n_bars):
		total += int(round(float(_bar_info(b)["bar_sec"]) * SR))
	var out := PackedVector2Array()
	out.resize(total)
	var w := 0
	while w < total:
		var n: int = mini(slice, total - w)
		var chunk := render(n)
		for i in range(n):
			out[w + i] = chunk[i]
		w += n
	return out


func realtime_factor() -> float:
	if rendered_frames <= 0:
		return 0.0
	return (float(render_usec) / 1000000.0) / (float(rendered_frames) / SR)
