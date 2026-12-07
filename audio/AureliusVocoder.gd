class_name AureliusVocoder
extends Node
## Real-time 44.1 kHz 3-formant parallel RBJ bandpass biquad robotic speech synthesizer
## for AURELIUS / PAL-9000 campus PA broadcasts. Owns a child AudioStreamPlayer routed
## to bus &"Voice_PA" (legacy fallback &"Voice_Aurelius") with AudioStreamGenerator.
## All biquad poles are guaranteed strictly inside the unit circle (BIBO-stable) with
## denormal flushing, state clamping, pre-emphasized glottal carrier, and 55 Hz ring mod.

signal speech_finished()

const SAMPLE_RATE: float = 44100.0
const INV_SR: float = 1.0 / 44100.0
const BUFFER_LENGTH_SEC: float = 0.20
const MAX_PUSH_FRAMES_PER_TICK: int = 4096
const MAX_BUFFER_FRAMES: int = 262144
const BUS_VOICE_AURELIUS: StringName = &"Voice_Aurelius"  # legacy compat bus
const BUS_VOICE_PA: StringName = &"Voice_PA"  # BOILER DOWN bus (preferred)
## Optional output bus override (e.g. VoiceManager). Empty = Voice_PA -> Voice_Aurelius -> Master.
var output_bus: StringName = &""

# Stepped cold robotic PAL-9000 carrier pitches: D2, E2, F#2, A2 (Hz)
const CARRIER_PITCHES: Array[float] = [73.42, 82.41, 92.50, 110.00]

# Phoneme class indices
const PH_A: int = 0
const PH_E: int = 1
const PH_I: int = 2
const PH_O: int = 3
const PH_U: int = 4
const PH_NASAL: int = 5
const PH_VFRIC: int = 6
const PH_UFRIC: int = 7
const PH_PLOSIVE: int = 8
const PH_PAUSE: int = 9

# Parallel 3-formant parameter tables (indexed by PH_*)
const F1_TABLE: Array[float] = [730.0, 530.0, 270.0, 570.0, 300.0, 350.0, 420.0, 1800.0, 950.0, 500.0]
const F2_TABLE: Array[float] = [1090.0, 1840.0, 2290.0, 840.0, 870.0, 1250.0, 1620.0, 3900.0, 2450.0, 1400.0]
const F3_TABLE: Array[float] = [2440.0, 2480.0, 3010.0, 2410.0, 2240.0, 2550.0, 2750.0, 5600.0, 3800.0, 2500.0]
const Q1_TABLE: Array[float] = [7.0, 7.0, 7.5, 7.0, 7.5, 6.0, 5.5, 4.0, 5.0, 4.0]
const Q2_TABLE: Array[float] = [9.0, 9.5, 11.0, 9.0, 9.0, 8.0, 7.5, 5.5, 7.0, 5.0]
const Q3_TABLE: Array[float] = [10.5, 10.5, 11.5, 10.5, 10.5, 9.5, 9.0, 6.5, 8.0, 6.0]
const VOICED_TABLE: Array[float] = [1.00, 1.00, 1.00, 1.00, 1.00, 0.78, 0.65, 0.08, 0.25, 0.0]
const NOISE_TABLE: Array[float] = [0.04, 0.04, 0.04, 0.04, 0.04, 0.08, 0.36, 0.88, 0.72, 0.0]

var allow_dummy_driver_playback: bool = false

var _player: AudioStreamPlayer = null
var _speaking: bool = false
var _speak_remaining_sec: float = 0.0
var _speak_total_samples: int = 0
var _speak_rendered_samples: int = 0
var _amplitude_envelope: float = 0.0

# Live streaming vocoder plan & filter states
var _live_tokens: PackedInt32Array = PackedInt32Array()
var _live_pitch_offset: int = 0
var _live_samples_per_token: float = 2800.0
var _live_phi_carrier: float = 0.0
var _live_phi_sub: float = 0.0
var _live_phi_ring: float = 0.0
var _live_prev_src: float = 0.0
var _live_hp_prev: float = 0.0
var _live_x1: float = 0.0
var _live_x2: float = 0.0
var _live_y1_1: float = 0.0
var _live_y2_1: float = 0.0
var _live_y1_2: float = 0.0
var _live_y2_2: float = 0.0
var _live_y1_3: float = 0.0
var _live_y2_3: float = 0.0
var _live_cur_f1: float = 530.0
var _live_cur_f2: float = 1840.0
var _live_cur_f3: float = 2480.0
var _live_cur_q1: float = 7.0
var _live_cur_q2: float = 9.5
var _live_cur_q3: float = 10.5
var _live_rng: int = 0x4a7b2c1d
var _live_delay_ring: PackedFloat32Array = PackedFloat32Array()
var _live_delay_pos: int = 0


func _enter_tree() -> void:
	if is_node_ready():
		_ensure_player()


func _ready() -> void:
	_ensure_player()
	_live_delay_ring.resize(18)
	_live_delay_ring.fill(0.0)


func _exit_tree() -> void:
	stop()
	if _player != null and is_instance_valid(_player):
		_player.stop()
		_park_generator(_player.stream)
		_player.stream = null


func _process(delta: float) -> void:
	if not _speaking:
		_amplitude_envelope = maxf(0.0, _amplitude_envelope - 0.15)
		return

	var dt: float = clampf(delta, 0.001, 0.1) if is_finite(delta) else 0.016
	_speak_remaining_sec -= dt

	if _player != null and _player.is_inside_tree() and _player.playing and _player.has_stream_playback():
		var pb := _player.get_stream_playback() as AudioStreamGeneratorPlayback
		if pb != null:
			var avail: int = mini(pb.get_frames_available(), MAX_PUSH_FRAMES_PER_TICK)
			if avail > 0:
				var chunk: PackedVector2Array = _render_live_chunk(avail)
				pb.push_buffer(chunk)
	else:
		# Dummy driver / headless wall-clock envelope update without allocating native playback
		var progress: float = 1.0 - clampf(_speak_remaining_sec / maxf(float(_speak_total_samples) * INV_SR, 0.25), 0.0, 1.0)
		var tok_idx: int = clampi(int(progress * float(_live_tokens.size())), 0, maxi(0, _live_tokens.size() - 1))
		var tok: int = _live_tokens[tok_idx] if not _live_tokens.is_empty() else PH_PAUSE
		_amplitude_envelope = 0.08 if tok == PH_PAUSE else (0.52 + 0.22 * absf(sin(progress * 28.0)))

	if _speak_remaining_sec <= 0.0:
		stop()
		speech_finished.emit()


func speak(text: String, duration_sec: float = 4.0) -> void:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		stop()
		return

	var safe_dur: float = clampf(duration_sec, 0.25, 30.0) if is_finite(duration_sec) else 4.0
	_live_tokens = _text_to_phonemes(trimmed)
	if _live_tokens.is_empty():
		stop()
		return

	var h: int = absi(hash(trimmed))
	_live_pitch_offset = h % CARRIER_PITCHES.size()
	_live_rng = (h & 0x3fffffff) | 1
	_speak_total_samples = maxi(2048, int(round(safe_dur * SAMPLE_RATE)))
	_speak_rendered_samples = 0
	_speak_remaining_sec = safe_dur
	_live_samples_per_token = maxf(640.0, float(_speak_total_samples) / float(maxi(1, _live_tokens.size())))

	_reset_live_dsp_state(_live_tokens[0])
	_speaking = true
	_amplitude_envelope = 0.5

	_ensure_player()
	if _should_call_native_play() and _player != null and _player.is_inside_tree():
		if not _player.playing:
			_player.play()
		if _player.has_stream_playback():
			var pb := _player.get_stream_playback() as AudioStreamGeneratorPlayback
			if pb != null:
				var prefill: int = mini(pb.get_frames_available(), MAX_PUSH_FRAMES_PER_TICK)
				if prefill > 0:
					pb.push_buffer(_render_live_chunk(prefill))


func stop() -> void:
	_speaking = false
	_speak_remaining_sec = 0.0
	_amplitude_envelope = 0.0
	if _player != null and _player.playing:
		_player.stop()


func is_speaking() -> bool:
	return _speaking


func get_amplitude_envelope() -> float:
	return _amplitude_envelope


func generate_pcm_buffer(text: String, frame_count: int = 4096) -> PackedVector2Array:
	if frame_count <= 0:
		return PackedVector2Array()
	var n: int = clampi(frame_count, 1, MAX_BUFFER_FRAMES)
	var out := PackedVector2Array()
	out.resize(n)

	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		out.fill(Vector2.ZERO)
		return out

	var tokens: PackedInt32Array = _text_to_phonemes(trimmed)
	if tokens.is_empty():
		out.fill(Vector2.ZERO)
		return out

	var h: int = absi(hash(trimmed))
	var pitch_offset: int = h % CARRIER_PITCHES.size()
	var rng: int = (h & 0x3fffffff) | 1
	var tok_count: int = tokens.size()

	# Compress stride on short buffers so up to 12 phonemes traverse the window.
	var effective_tokens: int = mini(tok_count, 12) if n <= 8192 else tok_count
	var samples_per_tok: float = maxf(256.0, float(n) / float(maxi(1, effective_tokens)))
	var inv_spt: float = 1.0 / samples_per_tok

	var first_tok: int = tokens[0]
	var cur_f1: float = F1_TABLE[first_tok]
	var cur_f2: float = F2_TABLE[first_tok]
	var cur_f3: float = F3_TABLE[first_tok]
	var cur_q1: float = Q1_TABLE[first_tok]
	var cur_q2: float = Q2_TABLE[first_tok]
	var cur_q3: float = Q3_TABLE[first_tok]

	# Biquad coefficients (updated every 32 samples at control rate)
	var b0_1: float = 0.0
	var a1_1: float = 0.0
	var a2_1: float = 0.0
	var b0_2: float = 0.0
	var a1_2: float = 0.0
	var a2_2: float = 0.0
	var b0_3: float = 0.0
	var a1_3: float = 0.0
	var a2_3: float = 0.0

	# Direct Form I scalar states (zero allocations in inner loop)
	var x1: float = 0.0
	var x2: float = 0.0
	var y1_1: float = 0.0
	var y2_1: float = 0.0
	var y1_2: float = 0.0
	var y2_2: float = 0.0
	var y1_3: float = 0.0
	var y2_3: float = 0.0

	var phi_c: float = 0.0
	var phi_sub: float = 0.0
	var ring_s: float = 0.0
	var ring_c: float = 1.0
	var ring_step_s: float = sin(TAU * 55.0 * INV_SR)
	var ring_step_c: float = cos(TAU * 55.0 * INV_SR)
	var prev_glottal: float = 0.0
	var prev_white: float = 0.0

	# 18-sample (0.41 ms) stereo micro-delay ring buffer for subtle PA spatial spread
	var d_ring := PackedFloat32Array()
	d_ring.resize(18)
	d_ring.fill(0.0)
	var d_pos: int = 0

	var voiced_g: float = VOICED_TABLE[first_tok]
	var noise_g: float = NOISE_TABLE[first_tok]
	var f_pitch: float = CARRIER_PITCHES[pitch_offset]
	var dphi_c: float = TAU * f_pitch * INV_SR
	var dphi_sub: float = dphi_c * 0.5
	var is_plosive: bool = (first_tok == PH_PLOSIVE)
	var tok_local_s: float = 0.0
	var fade_in: int = mini(32, maxi(1, n / 16))
	var fade_out: int = mini(64, maxi(1, n / 12))
	var fade_out_start: int = n - fade_out
	var inv_fade_in: float = 1.0 / float(fade_in)
	var inv_fade_out: float = 1.0 / float(fade_out)
	var inv_pi: float = 1.0 / PI
	var rng_scale: float = 2.0 / 2147483647.0

	for i: int in range(n):
		if (i & 31) == 0:
			var pos_tok: float = float(i) * inv_spt
			var t_idx: int = clampi(int(floor(pos_tok)), 0, tok_count - 1)
			tok_local_s = (pos_tok - floor(pos_tok)) * samples_per_tok * INV_SR
			var tok: int = tokens[t_idx]

			var tgt_f1: float = F1_TABLE[tok]
			var tgt_f2: float = F2_TABLE[tok]
			var tgt_f3: float = F3_TABLE[tok]
			var tgt_q1: float = Q1_TABLE[tok]
			var tgt_q2: float = Q2_TABLE[tok]
			var tgt_q3: float = Q3_TABLE[tok]

			if i == 0:
				cur_f1 = tgt_f1
				cur_f2 = tgt_f2
				cur_f3 = tgt_f3
				cur_q1 = tgt_q1
				cur_q2 = tgt_q2
				cur_q3 = tgt_q3
			else:
				cur_f1 += 0.32 * (tgt_f1 - cur_f1)
				cur_f2 += 0.32 * (tgt_f2 - cur_f2)
				cur_f3 += 0.32 * (tgt_f3 - cur_f3)
				cur_q1 += 0.32 * (tgt_q1 - cur_q1)
				cur_q2 += 0.32 * (tgt_q2 - cur_q2)
				cur_q3 += 0.32 * (tgt_q3 - cur_q3)

			voiced_g = VOICED_TABLE[tok]
			noise_g = NOISE_TABLE[tok]
			is_plosive = (tok == PH_PLOSIVE)

			# Deterministic stepped PAL-9000 carrier pitch with downward cadence at tail
			var p_step: int = (pitch_offset + (t_idx >> 1)) & 3
			f_pitch = CARRIER_PITCHES[p_step]
			if i > (n * 7) / 8:
				f_pitch = CARRIER_PITCHES[0]
			dphi_c = TAU * f_pitch * INV_SR
			dphi_sub = dphi_c * 0.5

			# Renormalize quadrature 55 Hz ring oscillator every 32 samples
			var r_inv: float = 1.0 / maxf(sqrt(ring_s * ring_s + ring_c * ring_c), 1e-6)
			ring_s *= r_inv
			ring_c *= r_inv

			# BIBO-stable constant-0-dB-peak RBJ bandpass coefficients (F1, F2, F3)
			var f1s: float = clampf(cur_f1, 80.0, 18522.0)
			var q1s: float = clampf(cur_q1, 1.0, 18.0)
			var w1: float = TAU * f1s * INV_SR
			var al1: float = sin(w1) / (2.0 * q1s)
			var ia1: float = 1.0 / (1.0 + al1)
			b0_1 = al1 * ia1
			a1_1 = (-2.0 * cos(w1)) * ia1
			a2_1 = (1.0 - al1) * ia1

			var f2s: float = clampf(cur_f2, 80.0, 18522.0)
			var q2s: float = clampf(cur_q2, 1.0, 18.0)
			var w2: float = TAU * f2s * INV_SR
			var al2: float = sin(w2) / (2.0 * q2s)
			var ia2: float = 1.0 / (1.0 + al2)
			b0_2 = al2 * ia2
			a1_2 = (-2.0 * cos(w2)) * ia2
			a2_2 = (1.0 - al2) * ia2

			var f3s: float = clampf(cur_f3, 80.0, 18522.0)
			var q3s: float = clampf(cur_q3, 1.0, 18.0)
			var w3: float = TAU * f3s * INV_SR
			var al3: float = sin(w3) / (2.0 * q3s)
			var ia3: float = 1.0 / (1.0 + al3)
			b0_3 = al3 * ia3
			a1_3 = (-2.0 * cos(w3)) * ia3
			a2_3 = (1.0 - al3) * ia3

			# Periodic denormal flush on biquad state registers
			if y1_1 < 1e-18 and y1_1 > -1e-18:
				y1_1 = 0.0
			if y1_2 < 1e-18 and y1_2 > -1e-18:
				y1_2 = 0.0
			if y1_3 < 1e-18 and y1_3 > -1e-18:
				y1_3 = 0.0

		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * rng_scale - 1.0
		var hp_noise: float = white - 0.86 * prev_white
		prev_white = white

		# Robotic glottal sawtooth + sub-octave pulse carrier with speech pre-emphasis (+6 dB/oct)
		phi_c += dphi_c
		if phi_c >= TAU:
			phi_c -= TAU
		phi_sub += dphi_sub
		if phi_sub >= TAU:
			phi_sub -= TAU

		var next_rs: float = ring_s * ring_step_c + ring_c * ring_step_s
		ring_c = ring_c * ring_step_c - ring_s * ring_step_s
		ring_s = next_rs

		var saw: float = phi_c * inv_pi - 1.0
		var sub_pulse: float = 1.0 if phi_sub < PI else -1.0
		var glottal_raw: float = saw * 0.72 + sub_pulse * 0.28
		var glottal_pre: float = glottal_raw - 0.85 * prev_glottal
		prev_glottal = glottal_raw

		# Plosive micro-gap (skipped at sample 0 so short buffers start with immediate energy)
		var plosive_gate: float = 0.06 if (is_plosive and i > 128 and tok_local_s < 0.012) else 1.0
		var src: float = (glottal_pre * voiced_g * 2.1 + hp_noise * noise_g * 0.85) * plosive_gate

		# 3-formant parallel RBJ bandpass biquads (Direct Form I, strictly state clamped)
		var o1: float = b0_1 * (src - x2) - a1_1 * y1_1 - a2_1 * y2_1
		if o1 > 8.0:
			o1 = 8.0
		elif o1 < -8.0:
			o1 = -8.0

		var o2: float = b0_2 * (src - x2) - a1_2 * y1_2 - a2_2 * y2_2
		if o2 > 8.0:
			o2 = 8.0
		elif o2 < -8.0:
			o2 = -8.0

		var o3: float = b0_3 * (src - x2) - a1_3 * y1_3 - a2_3 * y2_3
		if o3 > 8.0:
			o3 = 8.0
		elif o3 < -8.0:
			o3 = -8.0

		x2 = x1
		x1 = src
		y2_1 = y1_1
		y1_1 = o1
		y2_2 = y1_2
		y1_2 = o2
		y2_3 = y1_3
		y1_3 = o3

		# Parallel formant mix + subtle 55 Hz metallic ring modulation + unvoiced sibilance
		var mixed: float = (o1 + o2 * 0.90 + o3 * 0.58) * (0.88 + 0.12 * ring_s) + hp_noise * noise_g * 0.18 * plosive_gate
		var mono: float = tanh(mixed * 1.65) * 0.84

		var delayed: float = d_ring[d_pos]
		d_ring[d_pos] = mono
		d_pos += 1
		if d_pos >= 18:
			d_pos = 0

		var out_l: float = mono
		var out_r: float = delayed * 0.78 + mono * 0.22
		if i < fade_in:
			var fi: float = float(i + 1) * inv_fade_in
			out_l *= fi
			out_r *= fi
		if i >= fade_out_start:
			var fo: float = float(n - 1 - i) * inv_fade_out
			out_l *= fo
			out_r *= fo

		out[i] = Vector2(out_l, out_r)

	return out


func _ensure_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = AudioStreamPlayer.new()
		_player.name = "AureliusVocoderPlayer"
		_player.bus = _resolve_output_bus()
		add_child(_player)
	if _player.stream == null:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = SAMPLE_RATE
		gen.buffer_length = BUFFER_LENGTH_SEC
		_player.stream = gen


## BOILER DOWN bus layout: prefer Voice_PA, fall back to the legacy Voice_Aurelius compat bus, then Master.
## An explicit `output_bus` override (set before the first speak()) wins when that bus exists.
func _resolve_output_bus() -> StringName:
	if output_bus != &"" and AudioServer.get_bus_index(output_bus) >= 0:
		return output_bus
	if AudioServer.get_bus_index(BUS_VOICE_PA) >= 0:
		return BUS_VOICE_PA
	if AudioServer.get_bus_index(BUS_VOICE_AURELIUS) >= 0:
		return BUS_VOICE_AURELIUS
	return &"Master"


func _should_call_native_play() -> bool:
	return allow_dummy_driver_playback or AudioServer.get_driver_name() != "Dummy"


func _reset_live_dsp_state(first_tok: int) -> void:
	_live_phi_carrier = 0.0
	_live_phi_sub = 0.0
	_live_phi_ring = 0.0
	_live_prev_src = 0.0
	_live_hp_prev = 0.0
	_live_x1 = 0.0
	_live_x2 = 0.0
	_live_y1_1 = 0.0
	_live_y2_1 = 0.0
	_live_y1_2 = 0.0
	_live_y2_2 = 0.0
	_live_y1_3 = 0.0
	_live_y2_3 = 0.0
	_live_cur_f1 = F1_TABLE[first_tok]
	_live_cur_f2 = F2_TABLE[first_tok]
	_live_cur_f3 = F3_TABLE[first_tok]
	_live_cur_q1 = Q1_TABLE[first_tok]
	_live_cur_q2 = Q2_TABLE[first_tok]
	_live_cur_q3 = Q3_TABLE[first_tok]
	if _live_delay_ring.size() != 18:
		_live_delay_ring.resize(18)
	_live_delay_ring.fill(0.0)
	_live_delay_pos = 0


func _render_live_chunk(frame_count: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frame_count)
	var tok_count: int = _live_tokens.size()
	if tok_count <= 0:
		out.fill(Vector2.ZERO)
		return out

	var inv_spt: float = 1.0 / maxf(_live_samples_per_token, 256.0)
	var b0_1: float = 0.0
	var a1_1: float = 0.0
	var a2_1: float = 0.0
	var b0_2: float = 0.0
	var a1_2: float = 0.0
	var a2_2: float = 0.0
	var b0_3: float = 0.0
	var a1_3: float = 0.0
	var a2_3: float = 0.0
	var voiced_g: float = 1.0
	var noise_g: float = 0.04
	var f_pitch: float = CARRIER_PITCHES[_live_pitch_offset]
	var is_plosive: bool = false
	var tok_local_s: float = 0.0
	var rms_acc: float = 0.0

	for i: int in range(frame_count):
		var s_idx: int = _speak_rendered_samples
		_speak_rendered_samples += 1

		if (i & 31) == 0:
			var pos_tok: float = float(s_idx) * inv_spt
			var t_idx: int = clampi(int(floor(pos_tok)), 0, tok_count - 1)
			tok_local_s = (pos_tok - floor(pos_tok)) * _live_samples_per_token * INV_SR
			var tok: int = _live_tokens[t_idx]

			_live_cur_f1 += 0.32 * (F1_TABLE[tok] - _live_cur_f1)
			_live_cur_f2 += 0.32 * (F2_TABLE[tok] - _live_cur_f2)
			_live_cur_f3 += 0.32 * (F3_TABLE[tok] - _live_cur_f3)
			_live_cur_q1 += 0.32 * (Q1_TABLE[tok] - _live_cur_q1)
			_live_cur_q2 += 0.32 * (Q2_TABLE[tok] - _live_cur_q2)
			_live_cur_q3 += 0.32 * (Q3_TABLE[tok] - _live_cur_q3)
			voiced_g = VOICED_TABLE[tok]
			noise_g = NOISE_TABLE[tok]
			is_plosive = (tok == PH_PLOSIVE)
			f_pitch = CARRIER_PITCHES[(_live_pitch_offset + (t_idx / 2)) % CARRIER_PITCHES.size()]

			var w1: float = TAU * clampf(_live_cur_f1, 80.0, 18522.0) * INV_SR
			var al1: float = sin(w1) / (2.0 * clampf(_live_cur_q1, 1.0, 18.0))
			var ia1: float = 1.0 / (1.0 + al1)
			b0_1 = al1 * ia1
			a1_1 = (-2.0 * cos(w1)) * ia1
			a2_1 = (1.0 - al1) * ia1

			var w2: float = TAU * clampf(_live_cur_f2, 80.0, 18522.0) * INV_SR
			var al2: float = sin(w2) / (2.0 * clampf(_live_cur_q2, 1.0, 18.0))
			var ia2: float = 1.0 / (1.0 + al2)
			b0_2 = al2 * ia2
			a1_2 = (-2.0 * cos(w2)) * ia2
			a2_2 = (1.0 - al2) * ia2

			var w3: float = TAU * clampf(_live_cur_f3, 80.0, 18522.0) * INV_SR
			var al3: float = sin(w3) / (2.0 * clampf(_live_cur_q3, 1.0, 18.0))
			var ia3: float = 1.0 / (1.0 + al3)
			b0_3 = al3 * ia3
			a1_3 = (-2.0 * cos(w3)) * ia3
			a2_3 = (1.0 - al3) * ia3

		_live_rng = (_live_rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(_live_rng) * (2.0 / 2147483647.0) - 1.0
		var hp_noise: float = white - 0.86 * _live_hp_prev
		_live_hp_prev = white

		_live_phi_carrier += TAU * f_pitch * INV_SR
		if _live_phi_carrier >= TAU:
			_live_phi_carrier -= TAU
		_live_phi_sub += TAU * (f_pitch * 0.5) * INV_SR
		if _live_phi_sub >= TAU:
			_live_phi_sub -= TAU
		_live_phi_ring += TAU * 55.0 * INV_SR
		if _live_phi_ring >= TAU:
			_live_phi_ring -= TAU

		var glottal_raw: float = ((_live_phi_carrier / PI) - 1.0) * 0.72 + (1.0 if _live_phi_sub < PI else -1.0) * 0.28
		var glottal_pre: float = glottal_raw - 0.85 * _live_prev_src
		_live_prev_src = glottal_raw

		var p_gate: float = 0.06 if (is_plosive and s_idx > 128 and tok_local_s < 0.012) else 1.0
		var src: float = (glottal_pre * voiced_g * 2.1 + hp_noise * noise_g * 0.85) * p_gate

		var o1: float = clampf(b0_1 * src - b0_1 * _live_x2 - a1_1 * _live_y1_1 - a2_1 * _live_y2_1, -8.0, 8.0)
		var o2: float = clampf(b0_2 * src - b0_2 * _live_x2 - a1_2 * _live_y1_2 - a2_2 * _live_y2_2, -8.0, 8.0)
		var o3: float = clampf(b0_3 * src - b0_3 * _live_x2 - a1_3 * _live_y1_3 - a2_3 * _live_y2_3, -8.0, 8.0)
		if absf(o1) < 1e-18:
			o1 = 0.0
		if absf(o2) < 1e-18:
			o2 = 0.0
		if absf(o3) < 1e-18:
			o3 = 0.0

		_live_x2 = _live_x1
		_live_x1 = src
		_live_y2_1 = _live_y1_1
		_live_y1_1 = o1
		_live_y2_2 = _live_y1_2
		_live_y1_2 = o2
		_live_y2_3 = _live_y1_3
		_live_y1_3 = o3

		var mixed: float = (o1 + o2 * 0.90 + o3 * 0.58) * (0.88 + 0.12 * sin(_live_phi_ring)) + hp_noise * noise_g * 0.18 * p_gate
		var mono: float = clampf(tanh(mixed * 1.65) * 0.84, -0.96, 0.96)
		var delayed: float = _live_delay_ring[_live_delay_pos]
		_live_delay_ring[_live_delay_pos] = mono
		_live_delay_pos = (_live_delay_pos + 1) % 18

		rms_acc += mono * mono
		out[i] = Vector2(mono if is_finite(mono) else 0.0, (delayed * 0.78 + mono * 0.22) if is_finite(delayed) else 0.0)

	var chunk_rms: float = sqrt(rms_acc / float(maxi(1, frame_count)))
	_amplitude_envelope = lerpf(_amplitude_envelope, clampf(chunk_rms * 2.2, 0.0, 1.0), 0.45)
	return out


static func _text_to_phonemes(text: String) -> PackedInt32Array:
	var upper: String = text.strip_edges().to_upper()
	var n: int = upper.length()
	var tokens := PackedInt32Array()
	var i: int = 0
	var last_was_pause: bool = true

	while i < n:
		var ch: String = upper.substr(i, 1)
		var pair: String = upper.substr(i, 2) if i + 1 < n else ""
		var prev_ch: String = upper.substr(i - 1, 1) if i > 0 else ""
		var next2_ch: String = upper.substr(i + 2, 1) if i + 2 < n else ""
		if pair == "EE" and prev_ch != "E" and next2_ch != "E":
			tokens.append(PH_I)
			last_was_pause = false
			i += 2
			continue
		if pair == "OO" and prev_ch != "O" and next2_ch != "O":
			tokens.append(PH_U)
			last_was_pause = false
			i += 2
			continue
		if pair == "SH" or pair == "TH":
			tokens.append(PH_UFRIC)
			last_was_pause = false
			i += 2
			continue
		if pair == "CH":
			tokens.append(PH_PLOSIVE)
			last_was_pause = false
			i += 2
			continue

		match ch:
			"A":
				tokens.append(PH_A)
				last_was_pause = false
			"E":
				tokens.append(PH_E)
				last_was_pause = false
			"I", "Y":
				tokens.append(PH_I)
				last_was_pause = false
			"O":
				tokens.append(PH_O)
				last_was_pause = false
			"U", "W":
				tokens.append(PH_U)
				last_was_pause = false
			"M", "N", "L", "R":
				tokens.append(PH_NASAL)
				last_was_pause = false
			"V", "Z", "J", "G", "B", "D":
				tokens.append(PH_VFRIC)
				last_was_pause = false
			"S", "F", "H", "X":
				tokens.append(PH_UFRIC)
				last_was_pause = false
			"P", "T", "K", "C", "Q":
				tokens.append(PH_PLOSIVE)
				last_was_pause = false
			" ", ",", ".", "!", "?", ";", ":", "-", "\t", "\n":
				if not last_was_pause:
					tokens.append(PH_PAUSE)
					last_was_pause = true
			_:
				# Digits or symbols -> deterministic formant cadence
				var code: int = ch.unicode_at(0)
				tokens.append(code % 5)
				last_was_pause = false
		i += 1

	# Strip trailing pause and ensure at least one voiced phoneme for non-empty input
	while tokens.size() > 0 and tokens[tokens.size() - 1] == PH_PAUSE:
		tokens.resize(tokens.size() - 1)
	if tokens.is_empty() and not upper.is_empty():
		tokens.append(PH_E)
	return tokens


## Exit-crash guard (see MusicDirector._graveyard): AudioStreamGeneratorPlayback keeps a raw pointer to its
## AudioStreamGenerator and the audio thread reads it during the stop fade-out, so a stopped generator is
## parked here ~0.5 s instead of being freed together with the player / stream = null.
static var _parked_generators: Array = []


static func _park_generator(s: AudioStream) -> void:
	var now := Time.get_ticks_msec()
	var i := 0
	while i < _parked_generators.size():
		if now >= int(_parked_generators[i][1]):
			_parked_generators.remove_at(i)
		else:
			i += 1
	if s is AudioStreamGenerator:
		_parked_generators.append([s, now + 500])
