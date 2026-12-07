class_name SynthwaveSequencer
extends Node
## Real-time 44.1 kHz 122 BPM 3-layer adaptive D Phrygian Dominant synthwave soundtrack.
## Owns a child AudioStreamPlayer routed to bus &"Music_Synthwave" with AudioStreamGenerator.
## Dynamically scales intensity across Wanted Heat 0★–5★ (and high-speed driving) with smooth
## gain crossfading, plus exact post-clipper ducking attenuation for advisor/AURELIUS/EMP cues.

const SAMPLE_RATE: float = 44100.0
const INV_SR: float = 1.0 / 44100.0
const BUFFER_LENGTH_SEC: float = 0.20
const MAX_PUSH_FRAMES_PER_TICK: int = 4096
const MAX_BUFFER_FRAMES: int = 262144
const BUS_MUSIC: StringName = &"Music_Synthwave"

const BPM: float = 122.0
const SAMPLES_PER_16TH: float = 44100.0 * 60.0 / (122.0 * 4.0)
const TOTAL_STEPS: int = 32

# D Phrygian Dominant scale (D, Eb, F#, G, A, Bb, C):
# Bassline (32 steps, 2 bars)
const BASS_SEQ: Array[float] = [
	73.416, 73.416, 146.832, 73.416, 77.782, 77.782, 155.563, 77.782,
	73.416, 73.416, 92.499, 73.416, 110.000, 110.000, 97.999, 77.782,
	73.416, 73.416, 146.832, 73.416, 116.541, 116.541, 110.000, 97.999,
	92.499, 92.499, 130.813, 116.541, 110.000, 92.499, 77.782, 73.416,
]

# Layer 1 driving 16th-note D Phrygian Dominant arpeggiator (active right on step 0!)
const ARP_SEQ: Array[float] = [
	369.994, 293.665, 440.000, 311.127, 391.995, 466.164, 440.000, 369.994,
	293.665, 311.127, 369.994, 440.000, 523.251, 466.164, 440.000, 369.994,
	587.330, 440.000, 369.994, 311.127, 293.665, 369.994, 440.000, 466.164,
	523.251, 440.000, 391.995, 369.994, 311.127, 369.994, 440.000, 293.665,
]

# Layer 2 aggressive sawtooth lead (active right on step 0!)
const LEAD_SEQ: Array[float] = [
	587.330, 622.254, 739.989, 622.254, 587.330, 523.251, 466.164, 440.000,
	739.989, 739.989, 622.254, 587.330, 466.164, 440.000, 369.994, 311.127,
	587.330, 739.989, 880.000, 739.989, 622.254, 587.330, 466.164, 523.251,
	587.330, 622.254, 739.989, 880.000, 739.989, 622.254, 587.330, 440.000,
]

# Layer 0 Purdue Bell Tower FM carillon motif (D5, A4, F#4, Eb5)
const BELL_SEQ: Array[float] = [
	587.330, 440.000, 369.994, 622.254,
]

var allow_dummy_driver_playback: bool = false
var auto_connect_event_bus: bool = true
var bpm: float = BPM
var active_layer: int:
	get:
		return get_active_layer()
	set(value):
		set_heat_layer(value)
var current_layer: int:
	get:
		return get_active_layer()
	set(value):
		set_heat_layer(value)
var heat_layer: int:
	get:
		return get_active_layer()
	set(value):
		set_heat_layer(value)
var active_layers: Array[int]:
	get:
		return get_active_layers()

var _player: AudioStreamPlayer = null
var _playing_logical: bool = false
var _event_bus_connected: bool = false
var _heat_stars: int = 0
var _driving_speed_mps: float = 0.0
var _duck_db: float = 0.0
var _duck_target_linear: float = 1.0
var _duck_current_linear: float = 1.0

# Live continuous synthesis state
var _sample_clock: int = 0
var _g1_smooth: float = 0.0
var _g2_smooth: float = 0.0
var _phi_bass: float = 0.0
var _phi_sub: float = 0.0
var _phi_pad_0: float = 0.0
var _phi_pad_1: float = 0.0
var _phi_pad_2: float = 0.0
var _phi_pad_3: float = 0.0
var _phi_pad_4: float = 0.0
var _phi_arp: float = 0.0
var _phi_lead: float = 0.0
var _phi_lead_det: float = 0.0
var _phi_kick: float = 0.0
var _phi_lfo: float = 0.0
var _lp_bass: float = 0.0
var _lp_pad_l: float = 0.0
var _lp_pad_r: float = 0.0
var _lp_arp: float = 0.0
var _hp_hat_prev: float = 0.0
var _rng_state: int = 0x2468ace1


func _enter_tree() -> void:
	if not is_node_ready():
		return
	_ensure_player()
	if auto_connect_event_bus:
		_connect_event_bus()


func _ready() -> void:
	# LEGACY (BOILER DOWN): music is owned by audio/music/MusicDirector.gd via AudioDirector.
	# This sequencer must NEVER autostart; callers that still want it must call start() explicitly.
	_ensure_player()
	if auto_connect_event_bus:
		_connect_event_bus()


func _exit_tree() -> void:
	_disconnect_event_bus()
	stop()
	if _player != null and is_instance_valid(_player):
		_player.stop()
		_park_generator(_player.stream)
		_player.stream = null


func _process(_delta: float) -> void:
	if not _playing_logical:
		return
	if _player == null or not _player.is_inside_tree() or not _player.playing or not _player.has_stream_playback():
		return
	var pb := _player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var avail: int = mini(pb.get_frames_available(), MAX_PUSH_FRAMES_PER_TICK)
	if avail <= 0:
		return
	pb.push_buffer(_render_live_chunk(avail))


func start() -> void:
	_ensure_player()
	_playing_logical = true
	if _should_call_native_play() and _player != null and _player.is_inside_tree() and not _player.playing:
		_player.play()
		if _player.has_stream_playback():
			var pb := _player.get_stream_playback() as AudioStreamGeneratorPlayback
			if pb != null:
				var avail: int = mini(pb.get_frames_available(), MAX_PUSH_FRAMES_PER_TICK)
				if avail > 0:
					pb.push_buffer(_render_live_chunk(avail))


func stop() -> void:
	_playing_logical = false
	if _player != null and _player.playing:
		_player.stop()


func is_playing() -> bool:
	if _should_call_native_play() and _player != null and _player.is_inside_tree():
		return _player.playing
	return _playing_logical


func set_heat_level(stars: int) -> void:
	_heat_stars = clampi(stars, 0, 5)


func set_heat_stars(stars: int) -> void:
	set_heat_level(stars)


func get_heat_level() -> int:
	return _heat_stars


func get_bpm() -> float:
	return bpm


func get_active_layer() -> int:
	var eff_stars: int = _get_effective_heat_stars()
	if eff_stars <= 0:
		return 0
	if eff_stars <= 2:
		return 1
	return 2


func get_heat_layer() -> int:
	return get_active_layer()


func get_intensity() -> int:
	return get_active_layer()


func get_layer() -> int:
	return get_active_layer()


func get_active_layers() -> Array[int]:
	var top: int = get_active_layer()
	var layers: Array[int] = [0]
	if top >= 1:
		layers.append(1)
	if top >= 2:
		layers.append(2)
	return layers


func get_active_layer_count() -> int:
	return get_active_layer() + 1


func set_heat_layer(layer: int) -> void:
	var clamped: int = clampi(layer, 0, 2)
	match clamped:
		0:
			_heat_stars = 0
		1:
			_heat_stars = 2
		_:
			_heat_stars = 5 if layer >= 3 else 4


func set_layer(layer: int) -> void:
	set_heat_layer(layer)


func set_intensity(layer: int) -> void:
	set_heat_layer(layer)


func get_effective_intensity() -> int:
	var eff_stars: int = _get_effective_heat_stars()
	if eff_stars <= 0:
		return 0
	if eff_stars <= 2:
		return 1
	if eff_stars <= 4:
		return 2
	return 3


func set_driving_speed_mps(speed_mps: float) -> void:
	_driving_speed_mps = clampf(speed_mps, 0.0, 120.0) if is_finite(speed_mps) else 0.0


func set_ducking(duck_db: float) -> void:
	var safe_db: float = clampf(duck_db, -60.0, 0.0) if is_finite(duck_db) else 0.0
	_duck_db = safe_db
	_duck_target_linear = db_to_linear(safe_db)


func get_ducking_db() -> float:
	return _duck_db


func generate_pcm_buffer(frame_count: int = 2048, heat_stars: int = 2) -> PackedVector2Array:
	if frame_count <= 0:
		return PackedVector2Array()
	var n: int = clampi(frame_count, 1, MAX_BUFFER_FRAMES)
	var stars: int = clampi(heat_stars, 0, 5)
	var g1: float = _layer1_gain_for_stars(stars)
	var g2: float = _layer2_gain_for_stars(stars)
	var duck_lin: float = db_to_linear(_duck_db)

	var out := PackedVector2Array()
	out.resize(n)

	var phi_bass: float = 0.0
	var phi_sub: float = 0.0
	var phi_pad_0: float = 0.0
	var phi_pad_1: float = 0.0
	var phi_pad_2: float = 0.0
	var phi_pad_3: float = 0.0
	var phi_pad_4: float = 0.0
	var phi_arp: float = 0.0
	var phi_lead: float = 0.0
	var phi_lead_det: float = 0.0
	var phi_kick: float = 0.0
	var lp_bass: float = 0.0
	var lp_pad_l: float = 0.0
	var lp_pad_r: float = 0.0
	var lp_arp: float = 0.0
	var hp_hat_prev: float = 0.0
	var rng: int = 0x31415927
	var fade_in: int = mini(24, maxi(1, n >> 3))

	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var step_f: float = float(i) / SAMPLES_PER_16TH
		var step_idx: int = int(floor(step_f)) % TOTAL_STEPS
		var step_t: float = (step_f - floor(step_f)) * SAMPLES_PER_16TH * INV_SR

		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0

		# --- Layer 0 (0★–1★): Dark sub-bass + 5-voice detuned D Phrygian pad + FM Bell Tower carillon ---
		var f_bass: float = BASS_SEQ[step_idx]
		phi_bass = fmod(phi_bass + TAU * f_bass * INV_SR, TAU)
		phi_sub = fmod(phi_sub + TAU * (f_bass * 0.5) * INV_SR, TAU)
		var bass_saw: float = (phi_bass / PI) - 1.0
		lp_bass += 0.06 * (bass_saw - lp_bass)
		var bass_env: float = exp(-step_t / 0.14)
		var bass_clean: float = (lp_bass * 0.45 + sin(phi_bass) * 0.35 + sin(phi_sub) * 0.25) * bass_env * 0.42

		# 5-voice detuned stereo Super-Saw pad on D3 (146.83), F#3 (185.00), A3 (220.00)
		phi_pad_0 = fmod(phi_pad_0 + TAU * 146.832 * INV_SR, TAU)
		phi_pad_1 = fmod(phi_pad_1 + TAU * 147.850 * INV_SR, TAU)
		phi_pad_2 = fmod(phi_pad_2 + TAU * 145.820 * INV_SR, TAU)
		phi_pad_3 = fmod(phi_pad_3 + TAU * 184.997 * INV_SR, TAU)
		phi_pad_4 = fmod(phi_pad_4 + TAU * 220.000 * INV_SR, TAU)
		var pad_raw_l: float = ((phi_pad_0 / PI) - 1.0) * 0.28 + ((phi_pad_1 / PI) - 1.0) * 0.22 + ((phi_pad_3 / PI) - 1.0) * 0.25 + ((phi_pad_4 / PI) - 1.0) * 0.20
		var pad_raw_r: float = ((phi_pad_0 / PI) - 1.0) * 0.28 + ((phi_pad_2 / PI) - 1.0) * 0.22 + ((phi_pad_3 / PI) - 1.0) * 0.20 + ((phi_pad_4 / PI) - 1.0) * 0.25
		var lfo_cut: float = 340.0 + 260.0 * (0.5 + 0.5 * sin(TAU * 0.35 * t))
		var a_pad: float = clampf(TAU * lfo_cut * INV_SR, 0.02, 0.16)
		lp_pad_l += a_pad * (pad_raw_l - lp_pad_l)
		lp_pad_r += a_pad * (pad_raw_r - lp_pad_r)

		# Subtle FM Bell Tower carillon motif on steps 0, 8, 16, 24
		var bell_sig: float = 0.0
		var bell_local_t: float = fmod(float(i), SAMPLES_PER_16TH * 8.0) * INV_SR
		var bell_idx: int = (step_idx >> 3) % 4
		var f_bell: float = BELL_SEQ[bell_idx]
		bell_sig = sin(TAU * f_bell * bell_local_t + 0.65 * exp(-bell_local_t / 0.12) * sin(TAU * f_bell * 2.0 * bell_local_t)) * exp(-bell_local_t / 0.45) * 0.14

		var mix_l: float = bass_clean + lp_pad_l * 0.36 + bell_sig * 0.90
		var mix_r: float = bass_clean + lp_pad_r * 0.36 + bell_sig * 1.10

		# --- Layer 1 (2★–3★): Driving 16th D Phrygian Arp (step 0!) + Kick + 80s Gated Snare ---
		if g1 > 0.001:
			var f_arp: float = ARP_SEQ[step_idx]
			phi_arp = fmod(phi_arp + TAU * f_arp * INV_SR, TAU)
			var arp_saw: float = (phi_arp / PI) - 1.0
			lp_arp += 0.34 * (arp_saw - lp_arp)
			var arp_env: float = exp(-step_t / 0.075)
			var arp_sig: float = (lp_arp * 0.72 + sin(phi_arp * 2.0) * 0.32) * arp_env * 0.46

			var kick_sig: float = 0.0
			var is_kick_step: bool = (step_idx % 8 == 0) or (g2 > 0.5 and step_idx % 4 == 0)
			if is_kick_step:
				var f_kick: float = 46.0 + 108.0 * exp(-step_t / 0.018)
				phi_kick = fmod(phi_kick + TAU * f_kick * INV_SR, TAU)
				kick_sig = sin(phi_kick) * exp(-step_t / 0.085) * 0.56
			else:
				phi_kick = 0.0

			var snare_sig: float = 0.0
			if step_idx % 8 == 4 and step_t < 0.095:
				var sn_env: float = exp(-step_t / 0.065)
				snare_sig = (sin(TAU * 185.0 * step_t) * 0.45 + white * 0.65) * sn_env * 0.44

			mix_l += (arp_sig * 1.05 + kick_sig + snare_sig) * g1
			mix_r += (arp_sig * 0.92 + kick_sig + snare_sig * 0.94) * g1

		# --- Layer 2 (4★–5★): Aggressive Saw Lead (step 0!) + Bass Grit + Double-Time 16th Hi-Hats ---
		if g2 > 0.001:
			var vib: float = 1.0 + 0.008 * sin(TAU * 5.5 * t)
			var f_lead: float = LEAD_SEQ[step_idx] * vib
			phi_lead = fmod(phi_lead + TAU * f_lead * INV_SR, TAU)
			phi_lead_det = fmod(phi_lead_det + TAU * (f_lead * 1.007) * INV_SR, TAU)
			var lead_l: float = (((phi_lead / PI) - 1.0) * 0.60 + 0.40 * sin(phi_lead * 2.0)) * exp(-step_t / 0.13) * 0.42
			var lead_r: float = (((phi_lead_det / PI) - 1.0) * 0.60 + 0.40 * sin(phi_lead_det * 2.0)) * exp(-step_t / 0.13) * 0.42

			var grit: float = tanh(bass_saw * 3.4) * bass_env * 0.24

			# High-passed crisp double-time 16th hi-hat active on EVERY step including step 0!
			var hp_hat: float = white - hp_hat_prev
			hp_hat_prev = white * 0.85
			var hat_sub_t: float = fmod(step_t, SAMPLES_PER_16TH * INV_SR * 0.5)
			var hat_sig: float = hp_hat * exp(-hat_sub_t / 0.016) * 0.34

			mix_l += (lead_l + grit + hat_sig) * g2
			mix_r += (lead_r + grit - hat_sig * 0.92) * g2

		var env: float = float(i + 1) / float(fade_in) if i < fade_in else 1.0
		# Soft-clip FIRST, then apply exact ducking linear gain so -6 dB halves RMS accurately!
		var sl: float = clampf(tanh(mix_l * 1.08) * 0.90 * env * duck_lin, -0.96, 0.96)
		var sr: float = clampf(tanh(mix_r * 1.08) * 0.90 * env * duck_lin, -0.96, 0.96)
		out[i] = Vector2(sl if is_finite(sl) else 0.0, sr if is_finite(sr) else 0.0)

	return out


func _ensure_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = AudioStreamPlayer.new()
		_player.name = "SynthwaveStreamPlayer"
		_player.bus = BUS_MUSIC if AudioServer.get_bus_index(BUS_MUSIC) >= 0 else &"Master"
		add_child(_player)
	if _player.stream == null:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = SAMPLE_RATE
		gen.buffer_length = BUFFER_LENGTH_SEC
		_player.stream = gen


func _should_call_native_play() -> bool:
	return allow_dummy_driver_playback or AudioServer.get_driver_name() != "Dummy"


func _connect_event_bus() -> void:
	if _event_bus_connected or not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null or not bus.has_signal(&"heat_level_changed"):
		return
	if not bus.is_connected(&"heat_level_changed", _on_event_bus_heat_level_changed):
		bus.connect(&"heat_level_changed", _on_event_bus_heat_level_changed)
	_event_bus_connected = true


func _disconnect_event_bus() -> void:
	if not _event_bus_connected:
		return
	if is_inside_tree():
		var bus: Node = get_node_or_null("/root/EventBus")
		if bus != null and bus.has_signal(&"heat_level_changed"):
			if bus.is_connected(&"heat_level_changed", _on_event_bus_heat_level_changed):
				bus.disconnect(&"heat_level_changed", _on_event_bus_heat_level_changed)
	_event_bus_connected = false


func _on_event_bus_heat_level_changed(stars: int, _heat_score: float) -> void:
	set_heat_level(stars)


func _get_effective_heat_stars() -> int:
	var eff: int = _heat_stars
	if _driving_speed_mps >= 18.0 and eff < 2:
		eff = 2
	return eff


static func _layer1_gain_for_stars(stars: int) -> float:
	if stars <= 0:
		return 0.0
	if stars == 1:
		return 0.40
	return 1.0


static func _layer2_gain_for_stars(stars: int) -> float:
	if stars <= 2:
		return 0.0
	if stars == 3:
		return 0.42
	if stars == 4:
		return 0.85
	return 1.15


func _render_live_chunk(frame_count: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frame_count)
	var eff_stars: int = _get_effective_heat_stars()
	var g1_target: float = _layer1_gain_for_stars(eff_stars)
	var g2_target: float = _layer2_gain_for_stars(eff_stars)
	var smooth_alpha: float = 0.0005

	for i: int in range(frame_count):
		_g1_smooth += smooth_alpha * (g1_target - _g1_smooth)
		_g2_smooth += smooth_alpha * (g2_target - _g2_smooth)
		_duck_current_linear += 0.0008 * (_duck_target_linear - _duck_current_linear)

		var clk: int = _sample_clock
		_sample_clock += 1
		var step_f: float = float(clk) / SAMPLES_PER_16TH
		var step_idx: int = int(floor(step_f)) % TOTAL_STEPS
		var step_t: float = (step_f - floor(step_f)) * SAMPLES_PER_16TH * INV_SR
		_phi_lfo = fmod(_phi_lfo + TAU * 0.35 * INV_SR, TAU)

		_rng_state = (_rng_state * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(_rng_state) * (2.0 / 2147483647.0) - 1.0

		var f_bass: float = BASS_SEQ[step_idx]
		_phi_bass = fmod(_phi_bass + TAU * f_bass * INV_SR, TAU)
		_phi_sub = fmod(_phi_sub + TAU * (f_bass * 0.5) * INV_SR, TAU)
		var bass_saw: float = (_phi_bass / PI) - 1.0
		_lp_bass += 0.06 * (bass_saw - _lp_bass)
		var bass_env: float = exp(-step_t / 0.14)
		var bass_clean: float = (_lp_bass * 0.45 + sin(_phi_bass) * 0.35 + sin(_phi_sub) * 0.25) * bass_env * 0.42

		_phi_pad_0 = fmod(_phi_pad_0 + TAU * 146.832 * INV_SR, TAU)
		_phi_pad_1 = fmod(_phi_pad_1 + TAU * 147.850 * INV_SR, TAU)
		_phi_pad_2 = fmod(_phi_pad_2 + TAU * 145.820 * INV_SR, TAU)
		_phi_pad_3 = fmod(_phi_pad_3 + TAU * 184.997 * INV_SR, TAU)
		_phi_pad_4 = fmod(_phi_pad_4 + TAU * 220.000 * INV_SR, TAU)
		var pad_raw_l: float = ((_phi_pad_0 / PI) - 1.0) * 0.28 + ((_phi_pad_1 / PI) - 1.0) * 0.22 + ((_phi_pad_3 / PI) - 1.0) * 0.25 + ((_phi_pad_4 / PI) - 1.0) * 0.20
		var pad_raw_r: float = ((_phi_pad_0 / PI) - 1.0) * 0.28 + ((_phi_pad_2 / PI) - 1.0) * 0.22 + ((_phi_pad_3 / PI) - 1.0) * 0.20 + ((_phi_pad_4 / PI) - 1.0) * 0.25
		var a_pad: float = clampf(TAU * (340.0 + 260.0 * (0.5 + 0.5 * sin(_phi_lfo))) * INV_SR, 0.02, 0.16)
		_lp_pad_l += a_pad * (pad_raw_l - _lp_pad_l)
		_lp_pad_r += a_pad * (pad_raw_r - _lp_pad_r)

		var bell_local_t: float = fmod(float(clk), SAMPLES_PER_16TH * 8.0) * INV_SR
		var f_bell: float = BELL_SEQ[(step_idx >> 3) % 4]
		var bell_sig: float = sin(TAU * f_bell * bell_local_t + 0.65 * exp(-bell_local_t / 0.12) * sin(TAU * f_bell * 2.0 * bell_local_t)) * exp(-bell_local_t / 0.45) * 0.14

		var mix_l: float = bass_clean + _lp_pad_l * 0.36 + bell_sig * 0.90
		var mix_r: float = bass_clean + _lp_pad_r * 0.36 + bell_sig * 1.10

		if _g1_smooth > 0.001:
			var f_arp: float = ARP_SEQ[step_idx]
			_phi_arp = fmod(_phi_arp + TAU * f_arp * INV_SR, TAU)
			_lp_arp += 0.34 * (((_phi_arp / PI) - 1.0) - _lp_arp)
			var arp_sig: float = (_lp_arp * 0.72 + sin(_phi_arp * 2.0) * 0.32) * exp(-step_t / 0.075) * 0.46

			var kick_sig: float = 0.0
			if (step_idx % 8 == 0) or (_g2_smooth > 0.5 and step_idx % 4 == 0):
				var f_kick: float = 46.0 + 108.0 * exp(-step_t / 0.018)
				_phi_kick = fmod(_phi_kick + TAU * f_kick * INV_SR, TAU)
				kick_sig = sin(_phi_kick) * exp(-step_t / 0.085) * 0.56
			else:
				_phi_kick = 0.0

			var snare_sig: float = 0.0
			if step_idx % 8 == 4 and step_t < 0.095:
				snare_sig = (sin(TAU * 185.0 * step_t) * 0.45 + white * 0.65) * exp(-step_t / 0.065) * 0.44

			mix_l += (arp_sig * 1.05 + kick_sig + snare_sig) * _g1_smooth
			mix_r += (arp_sig * 0.92 + kick_sig + snare_sig * 0.94) * _g1_smooth

		if _g2_smooth > 0.001:
			var f_lead: float = LEAD_SEQ[step_idx] * (1.0 + 0.008 * sin(_phi_lfo * 16.0))
			_phi_lead = fmod(_phi_lead + TAU * f_lead * INV_SR, TAU)
			_phi_lead_det = fmod(_phi_lead_det + TAU * (f_lead * 1.007) * INV_SR, TAU)
			var lead_l: float = (((_phi_lead / PI) - 1.0) * 0.60 + 0.40 * sin(_phi_lead * 2.0)) * exp(-step_t / 0.13) * 0.42
			var lead_r: float = (((_phi_lead_det / PI) - 1.0) * 0.60 + 0.40 * sin(_phi_lead_det * 2.0)) * exp(-step_t / 0.13) * 0.42
			var grit: float = tanh(bass_saw * 3.4) * bass_env * 0.24
			var hp_hat: float = white - _hp_hat_prev
			_hp_hat_prev = white * 0.85
			var hat_sub_t: float = fmod(step_t, SAMPLES_PER_16TH * INV_SR * 0.5)
			var hat_sig: float = hp_hat * exp(-hat_sub_t / 0.016) * 0.34
			mix_l += (lead_l + grit + hat_sig) * _g2_smooth
			mix_r += (lead_r + grit - hat_sig * 0.92) * _g2_smooth

		var sl: float = clampf(tanh(mix_l * 1.08) * 0.90 * _duck_current_linear, -0.96, 0.96)
		var sr: float = clampf(tanh(mix_r * 1.08) * 0.90 * _duck_current_linear, -0.96, 0.96)
		out[i] = Vector2(sl if is_finite(sl) else 0.0, sr if is_finite(sr) else 0.0)

	return out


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
