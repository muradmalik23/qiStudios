class_name EngineAudioNode3D
extends Node3D
## Real-time 44.1 kHz procedural 3D vehicle engine, EV inverter, turbo blow-off,
## tire-skid bandpass resonator, and 140 dB Boilermaker Special B-Major-6 train horn.
## Owns a child AudioStreamPlayer3D routed to bus &"Vehicles" with AudioStreamGenerator.
##
## Skid Telemetry Convention (M3A <-> M3B):
##   update_telemetry(rpm_norm, throttle, skid, speed_mps) expects `skid` in [0.0, 1.0]
##   as normalized screech intensity (0.0 = full grip/quiet, 1.0 = max tire slip/screech),
##   i.e., `1.0 - wheel.get_skidinfo()` from Godot's VehicleWheel3D.

const SAMPLE_RATE: float = 44100.0
const INV_SR: float = 1.0 / 44100.0
const BUFFER_LENGTH_SEC: float = 0.20
const MAX_PUSH_FRAMES_PER_TICK: int = 4096
const MAX_BUFFER_FRAMES: int = 262144
const BUS_VEHICLES: StringName = &"Vehicles"

const PROFILE_LOCOMOTIVE_V8: StringName = &"locomotive_v8"
const PROFILE_PURSUIT_EV: StringName = &"pursuit_ev"
const PROFILE_UTILITY_TWIN: StringName = &"utility_twin"
const PROFILE_SCOOTER_EV: StringName = &"scooter_ev"

## Canonical Boilermaker Special 140 dB 4-chime railroad horn fundamentals (Hz, docs/03 §4.1):
## D#4 = 311.1, G4 = 392.0, A#4 = 466.2, D#5 = 622.3.
const TRAIN_HORN_FREQS: Array[float] = [311.1, 392.0, 466.2, 622.3]

var allow_dummy_driver_playback: bool = false

var _player: AudioStreamPlayer3D = null
var _profile_id: StringName = PROFILE_UTILITY_TWIN
var _has_train_horn: bool = false
var _engine_active: bool = false
var _live_gain_smooth: float = 0.0

# Telemetry state (sanitized)
var _rpm_norm: float = 0.15
var _throttle: float = 0.0
var _prev_throttle: float = 0.0
var _skid: float = 0.0
var _speed_mps: float = 0.0
var _boost: float = 0.0
var _bov_env: float = 0.0
var _horn_timer: float = 0.0
var _horn_is_train: bool = false

# Live streaming DSP state (phase-continuous across _process ticks)
var _phi_main: float = 0.0
var _phi_aux: float = 0.0
var _phi_ev2: float = 0.0
var _phi_ev2_r: float = 0.0
var _phi_turbo: float = 0.0
var _phi_skid_lfo: float = 0.0
var _phi_h0: float = 0.0
var _phi_h1: float = 0.0
var _phi_h2: float = 0.0
var _phi_h3: float = 0.0
var _phi_d0: float = 0.0
var _phi_d1: float = 0.0
var _phi_d2: float = 0.0
var _phi_d3: float = 0.0
var _lp_eng_l: float = 0.0
var _lp_eng_r: float = 0.0
var _lp_horn_l: float = 0.0
var _lp_horn_r: float = 0.0
var _skid_x1: float = 0.0
var _skid_x2: float = 0.0
var _skid_y1_a: float = 0.0
var _skid_y2_a: float = 0.0
var _skid_y1_b: float = 0.0
var _skid_y2_b: float = 0.0
var _dc_x1_l: float = 0.0
var _dc_y1_l: float = 0.0
var _dc_x1_r: float = 0.0
var _dc_y1_r: float = 0.0
var _rng_state: int = 0x13579bdf


func _enter_tree() -> void:
	if is_node_ready():
		_ensure_player()


func _ready() -> void:
	_ensure_player()
	if _engine_active and _should_call_native_play() and _player != null and _player.is_inside_tree():
		_start_live_playback_prefilled()


func _exit_tree() -> void:
	if _player != null:
		if _player.playing:
			_player.stop()
		_player.stream = null
	_live_gain_smooth = 0.0
	_horn_timer = 0.0
	_horn_is_train = _has_train_horn


func _process(delta: float) -> void:
	var dt: float = clampf(delta, 0.001, 0.1) if is_finite(delta) else 0.016
	if _horn_timer > 0.0:
		_horn_timer = maxf(0.0, _horn_timer - dt)
		if _horn_timer <= 0.0:
			_horn_is_train = _has_train_horn
	if _bov_env > 0.001:
		_bov_env *= exp(-dt * 4.2)
	else:
		_bov_env = 0.0

	var wants_audio: bool = _engine_active or _speed_mps >= 0.35 or _throttle >= 0.02 or _horn_timer > 0.0
	var target_gain: float = 1.0 if wants_audio else 0.0
	_live_gain_smooth = move_toward(_live_gain_smooth, target_gain, dt * 4.5)

	if _player == null or not _player.is_inside_tree():
		return
	if not wants_audio and _live_gain_smooth <= 0.001:
		if _player.playing:
			_player.stop()
		return
	if wants_audio and not _player.playing:
		if not _should_call_native_play():
			return
		_start_live_playback_prefilled()
		return
	if not _player.playing or not _player.has_stream_playback():
		return
	var pb := _player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var avail: int = mini(pb.get_frames_available(), MAX_PUSH_FRAMES_PER_TICK)
	if avail <= 0:
		return
	pb.push_buffer(_render_live_chunk(avail))


func set_engine_active(active: bool) -> void:
	_engine_active = active
	if _engine_active and _should_call_native_play() and _player != null and _player.is_inside_tree() and not _player.playing:
		_start_live_playback_prefilled()


func is_engine_active() -> bool:
	return _engine_active


func _start_live_playback_prefilled() -> void:
	_ensure_player()
	if _player == null or not _player.is_inside_tree() or not _should_call_native_play():
		return
	if not _player.playing:
		_player.play()
	if _player.has_stream_playback():
		var pb := _player.get_stream_playback() as AudioStreamGeneratorPlayback
		if pb != null:
			var avail: int = mini(pb.get_frames_available(), MAX_PUSH_FRAMES_PER_TICK)
			if avail > 0:
				pb.push_buffer(_render_live_chunk(avail))


func configure_profile(profile_id: StringName, has_train_horn: bool = false) -> void:
	_profile_id = normalize_profile_id(profile_id)
	# Locomotive V8 (Boilermaker Special) always equips the 140 dB 4-chime train horn by default.
	_has_train_horn = has_train_horn or (_profile_id == PROFILE_LOCOMOTIVE_V8)
	_horn_is_train = _has_train_horn


func get_profile_id() -> StringName:
	return _profile_id


func has_train_horn_equipped() -> bool:
	return _has_train_horn


func update_telemetry(rpm_norm: float, throttle: float, skid: float, speed_mps: float) -> void:
	var safe_rpm: float = clampf(rpm_norm, 0.0, 1.5) if is_finite(rpm_norm) else 0.0
	var safe_thr: float = clampf(throttle, 0.0, 1.0) if is_finite(throttle) else 0.0
	var safe_skid: float = clampf(skid, 0.0, 1.0) if is_finite(skid) else 0.0
	var safe_spd: float = clampf(speed_mps, 0.0, 120.0) if is_finite(speed_mps) else 0.0

	var dt_est: float = maxf(get_process_delta_time(), 0.008)
	var throttle_rate: float = (safe_thr - _prev_throttle) / dt_est
	if throttle_rate < -2.5 and _boost > 0.25:
		_bov_env = maxf(_bov_env, clampf(_boost, 0.35, 1.0))

	_prev_throttle = safe_thr
	_rpm_norm = safe_rpm
	_throttle = safe_thr
	_skid = safe_skid
	if safe_skid <= 0.05:
		_skid_x1 = 0.0
		_skid_x2 = 0.0
		_skid_y1_a = 0.0
		_skid_y2_a = 0.0
		_skid_y1_b = 0.0
		_skid_y2_b = 0.0
	_speed_mps = safe_spd
	var target_boost: float = clampf(safe_thr * safe_rpm, 0.0, 1.0)
	_boost = lerpf(_boost, target_boost, 0.25)


func trigger_horn(is_train_horn: bool = false) -> void:
	_horn_timer = 0.95
	_horn_is_train = is_train_horn or _has_train_horn


func stop_horn() -> void:
	_horn_timer = 0.0
	_horn_is_train = _has_train_horn


func is_horn_active() -> bool:
	return _horn_timer > 0.0


func generate_pcm_buffer(
	frame_count: int = 2048,
	rpm_norm: float = 0.5,
	horn_active: bool = false
) -> PackedVector2Array:
	return synthesize_profile_buffer(
		_profile_id,
		frame_count,
		rpm_norm,
		horn_active,
		_has_train_horn or _horn_is_train,
		_skid,
		_speed_mps
	)


func generate_skid_pcm_buffer(
	frame_count: int = 2048,
	skid: float = 0.85,
	speed_mps: float = 22.0
) -> PackedVector2Array:
	return synthesize_skid_buffer(frame_count, skid, speed_mps)


static func normalize_profile_id(profile_id: StringName) -> StringName:
	match profile_id:
		&"locomotive_v8", &"veh_boilermaker_special", &"engine_locomotive":
			return PROFILE_LOCOMOTIVE_V8
		&"pursuit_ev", &"veh_pupd_interceptor", &"engine_ev":
			return PROFILE_PURSUIT_EV
		&"utility_twin", &"veh_turbo_gator", &"engine_gator":
			return PROFILE_UTILITY_TWIN
		&"scooter_ev", &"veh_spin_scooter", &"hover_micro", &"electric_micro":
			return PROFILE_SCOOTER_EV
		_:
			return PROFILE_UTILITY_TWIN


static func synthesize_profile_buffer(
	profile_id: StringName,
	frame_count: int = 2048,
	rpm_norm: float = 0.5,
	horn_active: bool = false,
	has_train_horn: bool = false,
	skid: float = 0.0,
	speed_mps: float = 15.0
) -> PackedVector2Array:
	if frame_count <= 0:
		return PackedVector2Array()
	var n: int = clampi(frame_count, 1, MAX_BUFFER_FRAMES)
	var prof: StringName = normalize_profile_id(profile_id)
	var safe_rpm: float = clampf(rpm_norm, 0.0, 1.5) if is_finite(rpm_norm) else 0.0
	var safe_thr: float = clampf(0.30 + 0.65 * safe_rpm, 0.15, 1.0)
	var safe_skid: float = clampf(skid, 0.0, 1.0) if is_finite(skid) else 0.0
	var safe_spd: float = clampf(speed_mps, 0.0, 120.0) if is_finite(speed_mps) else 15.0
	var use_train: bool = has_train_horn or (prof == PROFILE_LOCOMOTIVE_V8)

	var out := PackedVector2Array()
	out.resize(n)

	var phi_main: float = 0.0
	var phi_aux: float = 0.0
	var phi_turbo: float = 0.0
	var phi_h0: float = 0.0
	var phi_h1: float = 0.0
	var phi_h2: float = 0.0
	var phi_h3: float = 0.0
	var phi_d0: float = 0.0
	var phi_d1: float = 0.0
	var phi_d2: float = 0.0
	var phi_d3: float = 0.0
	var lp_eng_l: float = 0.0
	var lp_eng_r: float = 0.0
	var lp_horn_l: float = 0.0
	var lp_horn_r: float = 0.0
	var dc_x1_l: float = 0.0
	var dc_y1_l: float = 0.0
	var dc_x1_r: float = 0.0
	var dc_y1_r: float = 0.0
	var rng: int = (absi(hash(String(prof))) & 0x3fffffff) | 1

	# Dual RBJ bandpass coefficients for tire skid if active
	var f_skid1: float = clampf(1120.0 + 280.0 * safe_skid, 200.0, 12000.0)
	var f_skid2: float = clampf(2340.0 + 410.0 * safe_skid, 200.0, 15000.0)
	var q_skid: float = 12.0
	var w1: float = TAU * f_skid1 * INV_SR
	var al1: float = sin(w1) / (2.0 * q_skid)
	var ia1: float = 1.0 / (1.0 + al1)
	var b0_1: float = al1 * ia1
	var a1_1: float = (-2.0 * cos(w1)) * ia1
	var a2_1: float = (1.0 - al1) * ia1

	var w2: float = TAU * f_skid2 * INV_SR
	var al2: float = sin(w2) / (2.0 * q_skid)
	var ia2: float = 1.0 / (1.0 + al2)
	var b0_2: float = al2 * ia2
	var a1_2: float = (-2.0 * cos(w2)) * ia2
	var a2_2: float = (1.0 - al2) * ia2

	var sx1: float = 0.0
	var sx2: float = 0.0
	var sy1_a: float = 0.0
	var sy2_a: float = 0.0
	var sy1_b: float = 0.0
	var sy2_b: float = 0.0

	var a_horn_lp: float = clampf(TAU * 2400.0 * INV_SR / (1.0 + TAU * 2400.0 * INV_SR), 0.05, 0.55)
	var eng_duck: float = 0.22 if horn_active else 1.0
	var speed_gain: float = clampf(safe_spd / 8.0, 0.25, 1.0)
	var fade_in: int = mini(32, maxi(1, n >> 3))
	var fade_out: int = mini(48, maxi(1, n >> 3))

	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0

		var eng_l: float = 0.0
		var eng_r: float = 0.0

		if prof == PROFILE_LOCOMOTIVE_V8:
			var f0: float = lerpf(42.0, 220.0, clampf(safe_rpm, 0.0, 1.2))
			phi_main = fmod(phi_main + TAU * f0 * INV_SR, TAU)
			phi_aux = fmod(phi_aux + TAU * (f0 * 0.5) * INV_SR, TAU)
			phi_turbo = fmod(phi_turbo + TAU * (1400.0 + 3600.0 * safe_thr * clampf(safe_rpm, 0.0, 1.0)) * INV_SR, TAU)
			var raw: float = (
				0.48 * sin(phi_aux)
				- 0.62 * sin(phi_main)
				+ 0.36 * sin(phi_aux * 3.0)
				+ 0.24 * sin(phi_main * 2.0)
				+ 0.08 * white * safe_thr
			)
			var sat: float = tanh((1.3 + 2.6 * safe_thr) * raw)
			var fc_muff: float = lerpf(240.0, 980.0, clampf(safe_rpm, 0.0, 1.0))
			var a_m: float = clampf(TAU * fc_muff * INV_SR, 0.015, 0.42)
			lp_eng_l += a_m * (sat - lp_eng_l)
			lp_eng_r += a_m * ((sat * 0.96 + 0.08 * sin(phi_main + 0.4)) - lp_eng_r)
			var turbo: float = sin(phi_turbo) * 0.07 * safe_thr * clampf(safe_rpm, 0.0, 1.0)
			eng_l = lp_eng_l * 0.84 + turbo
			eng_r = lp_eng_r * 0.84 - turbo * 0.85
		elif prof == PROFILE_PURSUIT_EV:
			var f1: float = 360.0 + 2100.0 * clampf(safe_rpm, 0.0, 1.2)
			var f2: float = 1.98 * f1 + 65.0
			var f_pwm: float = 3200.0 + 2800.0 * clampf(safe_rpm, 0.0, 1.0)
			phi_main = fmod(phi_main + TAU * f1 * INV_SR, TAU)
			phi_aux = fmod(phi_aux + TAU * (75.0 + 180.0 * clampf(safe_rpm, 0.0, 1.0)) * INV_SR, TAU)
			phi_turbo = fmod(phi_turbo + TAU * f_pwm * INV_SR, TAU)
			var inv_l: float = 0.50 * sin(phi_main) + 0.24 * sin(TAU * f2 * t) + 0.14 * sin(phi_turbo)
			var inv_r: float = 0.50 * sin(phi_main + 0.25) + 0.24 * sin(TAU * (f2 + 4.0) * t) + 0.14 * sin(phi_turbo + 0.6)
			var hum: float = 0.26 * sin(phi_aux)
			eng_l = tanh((inv_l + hum) * (1.1 + 0.5 * safe_thr)) * 0.78
			eng_r = tanh((inv_r + hum) * (1.1 + 0.5 * safe_thr)) * 0.78
		elif prof == PROFILE_SCOOTER_EV:
			var f_hub: float = 340.0 + 1850.0 * clampf(safe_rpm, 0.0, 1.2)
			phi_main = fmod(phi_main + TAU * f_hub * INV_SR, TAU)
			phi_aux = fmod(phi_aux + TAU * (f_hub * 1.5) * INV_SR, TAU)
			var hub_l: float = 0.58 * sin(phi_main) + 0.28 * sin(phi_aux) + 0.14 * sin(phi_main * 2.0)
			var hub_r: float = 0.58 * sin(phi_main + 0.18) + 0.28 * sin(phi_aux - 0.22) + 0.14 * sin(phi_main * 2.0)
			eng_l = tanh(hub_l * 1.12) * 0.72
			eng_r = tanh(hub_r * 1.12) * 0.72
		else:
			# utility_twin (Turbo Gator 2-cyl V-twin + turbo whistle)
			var f_tw: float = lerpf(44.0, 145.0, clampf(safe_rpm, 0.0, 1.2))
			phi_main = fmod(phi_main + TAU * f_tw * INV_SR, TAU)
			phi_aux = fmod(phi_aux + TAU * (f_tw * 0.5) * INV_SR, TAU)
			phi_turbo = fmod(phi_turbo + TAU * (1650.0 + 4600.0 * safe_thr * clampf(safe_rpm, 0.0, 1.0)) * INV_SR, TAU)
			var raw_tw: float = (
				0.42 * sin(phi_aux)
				- 0.58 * sin(phi_main)
				+ 0.40 * sin(phi_main * 2.0 + 0.3)
				+ 0.28 * sin(phi_main * 3.0)
			)
			var sat_tw: float = tanh((1.4 + 2.4 * safe_thr) * raw_tw)
			var fc_tw: float = lerpf(380.0, 1750.0, clampf(safe_rpm, 0.0, 1.0))
			var a_tw: float = clampf(TAU * fc_tw * INV_SR, 0.02, 0.52)
			lp_eng_l += a_tw * (sat_tw - lp_eng_l)
			lp_eng_r += a_tw * ((sat_tw * 0.94 + 0.06 * white) - lp_eng_r)
			var tw_turbo: float = sin(phi_turbo) * 0.16 * safe_thr * clampf(safe_rpm, 0.0, 1.0)
			eng_l = lp_eng_l * 0.80 + tw_turbo
			eng_r = lp_eng_r * 0.80 - tw_turbo * 0.90

		var sl: float = eng_l * eng_duck
		var sr: float = eng_r * eng_duck

		# Tire-skid dual RBJ bandpass resonator
		if safe_skid > 0.05:
			var o1: float = b0_1 * white - b0_1 * sx2 - a1_1 * sy1_a - a2_1 * sy2_a
			var o2: float = b0_2 * white - b0_2 * sx2 - a1_2 * sy1_b - a2_2 * sy2_b
			if absf(o1) < 1e-18:
				o1 = 0.0
			if absf(o2) < 1e-18:
				o2 = 0.0
			o1 = clampf(o1, -6.0, 6.0)
			o2 = clampf(o2, -6.0, 6.0)
			sx2 = sx1
			sx1 = white
			sy2_a = sy1_a
			sy1_a = o1
			sy2_b = sy1_b
			sy1_b = o2
			var am_skid: float = 0.65 + 0.35 * sin(TAU * 38.0 * t)
			var skid_sig: float = (o1 * 0.72 + o2 * 0.58) * am_skid * safe_skid * speed_gain * 1.35
			sl += skid_sig
			sr += skid_sig * 0.92

		# Horn synthesis (140 dB 4-chime railroad train horn OR dual-tone automotive horn)
		if horn_active:
			if use_train:
				phi_h0 = fmod(phi_h0 + TAU * 311.1 * INV_SR, TAU)
				phi_h1 = fmod(phi_h1 + TAU * 392.0 * INV_SR, TAU)
				phi_h2 = fmod(phi_h2 + TAU * 466.2 * INV_SR, TAU)
				phi_h3 = fmod(phi_h3 + TAU * 622.3 * INV_SR, TAU)
				phi_d0 = fmod(phi_d0 + TAU * 311.6 * INV_SR, TAU)
				phi_d1 = fmod(phi_d1 + TAU * 391.5 * INV_SR, TAU)
				phi_d2 = fmod(phi_d2 + TAU * 466.8 * INV_SR, TAU)
				phi_d3 = fmod(phi_d3 + TAU * 621.7 * INV_SR, TAU)

				var c0: float = _brass_tone(phi_h0) * 0.84 + sin(phi_d0) * 0.16
				var c1: float = _brass_tone(phi_h1) * 0.84 + sin(phi_d1) * 0.16
				var c2: float = _brass_tone(phi_h2) * 0.84 + sin(phi_d2) * 0.16
				var c3: float = _brass_tone(phi_h3) * 0.84 + sin(phi_d3) * 0.16

				var hl: float = (c0 * 0.28 + c1 * 0.24 + c2 * 0.28 + c3 * 0.22) * 1.15
				var hr: float = (c0 * 0.23 + c1 * 0.29 + c2 * 0.22 + c3 * 0.29) * 1.15
				lp_horn_l += a_horn_lp * (hl - lp_horn_l)
				lp_horn_r += a_horn_lp * (hr - lp_horn_r)
				sl += tanh(lp_horn_l * 1.25) * 0.82
				sr += tanh(lp_horn_r * 1.25) * 0.82
			else:
				phi_h0 = fmod(phi_h0 + TAU * 349.23 * INV_SR, TAU)
				phi_h1 = fmod(phi_h1 + TAU * 440.00 * INV_SR, TAU)
				var car_h: float = (_brass_tone(phi_h0) * 0.52 + _brass_tone(phi_h1) * 0.48) * 0.72
				sl += car_h
				sr += car_h * 0.96

		var dcl: float = sl - dc_x1_l + 0.995 * dc_y1_l
		var dcr: float = sr - dc_x1_r + 0.995 * dc_y1_r
		if absf(dcl) < 1e-18:
			dcl = 0.0
		if absf(dcr) < 1e-18:
			dcr = 0.0
		dc_x1_l = sl
		dc_y1_l = dcl
		dc_x1_r = sr
		dc_y1_r = dcr
		sl = dcl
		sr = dcr

		var env: float = 1.0
		if i < fade_in:
			env *= float(i + 1) / float(fade_in)
		if i >= n - fade_out:
			env *= float(n - 1 - i) / float(fade_out)

		var fl: float = clampf(tanh(sl * 1.08) * 0.92 * env, -0.96, 0.96)
		var fr: float = clampf(tanh(sr * 1.08) * 0.92 * env, -0.96, 0.96)
		out[i] = Vector2(fl if is_finite(fl) else 0.0, fr if is_finite(fr) else 0.0)

	return out


static func synthesize_skid_buffer(
	frame_count: int = 2048,
	skid: float = 0.85,
	speed_mps: float = 22.0
) -> PackedVector2Array:
	if frame_count <= 0:
		return PackedVector2Array()
	var n: int = clampi(frame_count, 1, MAX_BUFFER_FRAMES)
	var safe_skid: float = clampf(skid, 0.05, 1.0) if is_finite(skid) else 0.85
	var safe_spd: float = clampf(speed_mps, 1.0, 120.0) if is_finite(speed_mps) else 22.0
	var speed_gain: float = clampf(safe_spd / 12.0, 0.35, 1.0)

	var out := PackedVector2Array()
	out.resize(n)

	var f1: float = clampf(1120.0 + 280.0 * safe_skid, 200.0, 12000.0)
	var f2: float = clampf(2340.0 + 410.0 * safe_skid, 200.0, 15000.0)
	var q_val: float = 12.0
	var w1: float = TAU * f1 * INV_SR
	var al1: float = sin(w1) / (2.0 * q_val)
	var ia1: float = 1.0 / (1.0 + al1)
	var b0_1: float = al1 * ia1
	var a1_1: float = (-2.0 * cos(w1)) * ia1
	var a2_1: float = (1.0 - al1) * ia1

	var w2: float = TAU * f2 * INV_SR
	var al2: float = sin(w2) / (2.0 * q_val)
	var ia2: float = 1.0 / (1.0 + al2)
	var b0_2: float = al2 * ia2
	var a1_2: float = (-2.0 * cos(w2)) * ia2
	var a2_2: float = (1.0 - al2) * ia2

	var x1_l: float = 0.0
	var x2_l: float = 0.0
	var y1_a: float = 0.0
	var y2_a: float = 0.0
	var y1_b: float = 0.0
	var y2_b: float = 0.0
	var rng: int = 0x51a7c3d1
	var prev_l: float = 0.0

	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0

		var o1: float = b0_1 * white - b0_1 * x2_l - a1_1 * y1_a - a2_1 * y2_a
		var o2: float = b0_2 * white - b0_2 * x2_l - a1_2 * y1_b - a2_2 * y2_b
		if absf(o1) < 1e-18:
			o1 = 0.0
		if absf(o2) < 1e-18:
			o2 = 0.0
		o1 = clampf(o1, -6.0, 6.0)
		o2 = clampf(o2, -6.0, 6.0)
		x2_l = x1_l
		x1_l = white
		y2_a = y1_a
		y1_a = o1
		y2_b = y1_b
		y1_b = o2

		var am: float = 0.65 + 0.35 * sin(TAU * 38.0 * t)
		var raw: float = (o1 * 0.90 + o2 * 0.72) * am * safe_skid * speed_gain * 2.2
		var fl: float = clampf(tanh(raw) * 0.88, -0.96, 0.96)
		var fr: float = clampf(tanh(prev_l * 0.85 + raw * 0.15) * 0.88, -0.96, 0.96)
		prev_l = raw
		out[i] = Vector2(fl if is_finite(fl) else 0.0, fr if is_finite(fr) else 0.0)

	return out


func _ensure_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = AudioStreamPlayer3D.new()
		_player.name = "EngineAudioStreamPlayer3D"
		_player.bus = BUS_VEHICLES if AudioServer.get_bus_index(BUS_VEHICLES) >= 0 else &"Master"
		_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_player.unit_size = 6.0
		_player.max_distance = 65.0
		_player.max_db = -4.0
		add_child(_player)
	if _player.stream == null:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = SAMPLE_RATE
		gen.buffer_length = BUFFER_LENGTH_SEC
		_player.stream = gen


func _should_call_native_play() -> bool:
	return allow_dummy_driver_playback or AudioServer.get_driver_name() != "Dummy"


func _render_live_chunk(frame_count: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(frame_count)
	var horn_on: bool = _horn_timer > 0.0
	var use_train: bool = _horn_is_train or _has_train_horn
	var safe_rpm: float = clampf(_rpm_norm, 0.0, 1.5)
	var safe_thr: float = clampf(_throttle, 0.0, 1.0)
	var safe_skid: float = clampf(_skid, 0.0, 1.0)
	var speed_gain: float = clampf(_speed_mps / 10.0, 0.25, 1.0)
	var a_horn_lp: float = clampf(TAU * 2400.0 * INV_SR / (1.0 + TAU * 2400.0 * INV_SR), 0.05, 0.55)
	var idle_drive_scale: float = clampf(0.18 + 0.82 * maxf(safe_thr, _speed_mps / 20.0), 0.18, 1.0)
	var eng_duck: float = (0.25 if horn_on else 1.0) * idle_drive_scale * _live_gain_smooth

	var f_skid1: float = clampf(1120.0 + 280.0 * safe_skid, 200.0, 12000.0)
	var f_skid2: float = clampf(2340.0 + 410.0 * safe_skid, 200.0, 15000.0)
	var w1: float = TAU * f_skid1 * INV_SR
	var al1: float = sin(w1) / 24.0
	var ia1: float = 1.0 / (1.0 + al1)
	var b0_1: float = al1 * ia1
	var a1_1: float = (-2.0 * cos(w1)) * ia1
	var a2_1: float = (1.0 - al1) * ia1

	var w2: float = TAU * f_skid2 * INV_SR
	var al2: float = sin(w2) / 24.0
	var ia2: float = 1.0 / (1.0 + al2)
	var b0_2: float = al2 * ia2
	var a1_2: float = (-2.0 * cos(w2)) * ia2
	var a2_2: float = (1.0 - al2) * ia2

	if safe_skid <= 0.05:
		_skid_x1 = 0.0
		_skid_x2 = 0.0
		_skid_y1_a = 0.0
		_skid_y2_a = 0.0
		_skid_y1_b = 0.0
		_skid_y2_b = 0.0

	for i: int in range(frame_count):
		_rng_state = (_rng_state * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(_rng_state) * (2.0 / 2147483647.0) - 1.0
		var eng_l: float = 0.0
		var eng_r: float = 0.0

		if _profile_id == PROFILE_LOCOMOTIVE_V8:
			var f0: float = lerpf(42.0, 220.0, clampf(safe_rpm, 0.0, 1.2))
			_phi_main = fmod(_phi_main + TAU * f0 * INV_SR, TAU)
			_phi_aux = fmod(_phi_aux + TAU * (f0 * 0.5) * INV_SR, TAU)
			_phi_turbo = fmod(_phi_turbo + TAU * (1400.0 + 3600.0 * _boost) * INV_SR, TAU)
			var raw: float = 0.48 * sin(_phi_aux) - 0.62 * sin(_phi_main) + 0.36 * sin(_phi_aux * 3.0) + 0.24 * sin(_phi_main * 2.0)
			var sat: float = tanh((1.3 + 2.6 * safe_thr) * raw)
			var a_m: float = clampf(TAU * lerpf(240.0, 980.0, clampf(safe_rpm, 0.0, 1.0)) * INV_SR, 0.015, 0.42)
			_lp_eng_l += a_m * (sat - _lp_eng_l)
			_lp_eng_r += a_m * ((sat * 0.96 + 0.08 * sin(_phi_main + 0.4)) - _lp_eng_r)
			var turbo: float = sin(_phi_turbo) * 0.07 * _boost + white * _bov_env * 0.28
			eng_l = _lp_eng_l * 0.84 + turbo
			eng_r = _lp_eng_r * 0.84 - turbo * 0.85
		elif _profile_id == PROFILE_PURSUIT_EV:
			var f1: float = 360.0 + 2100.0 * clampf(safe_rpm, 0.0, 1.2)
			var f2: float = 1.98 * f1 + 65.0
			_phi_main = fmod(_phi_main + TAU * f1 * INV_SR, TAU)
			_phi_ev2 = fmod(_phi_ev2 + TAU * f2 * INV_SR, TAU)
			_phi_ev2_r = fmod(_phi_ev2_r + TAU * (f2 + 4.0) * INV_SR, TAU)
			_phi_aux = fmod(_phi_aux + TAU * (75.0 + 180.0 * clampf(safe_rpm, 0.0, 1.0)) * INV_SR, TAU)
			_phi_turbo = fmod(_phi_turbo + TAU * (3200.0 + 2800.0 * clampf(safe_rpm, 0.0, 1.0)) * INV_SR, TAU)
			var inv_l: float = 0.50 * sin(_phi_main) + 0.24 * sin(_phi_ev2) + 0.14 * sin(_phi_turbo)
			var inv_r: float = 0.50 * sin(_phi_main + 0.25) + 0.24 * sin(_phi_ev2_r) + 0.14 * sin(_phi_turbo + 0.6)
			var hum: float = 0.26 * sin(_phi_aux)
			eng_l = tanh((inv_l + hum) * (1.1 + 0.5 * safe_thr)) * 0.78
			eng_r = tanh((inv_r + hum) * (1.1 + 0.5 * safe_thr)) * 0.78
		elif _profile_id == PROFILE_SCOOTER_EV:
			var f_hub: float = 340.0 + 1850.0 * clampf(safe_rpm, 0.0, 1.2)
			_phi_main = fmod(_phi_main + TAU * f_hub * INV_SR, TAU)
			_phi_aux = fmod(_phi_aux + TAU * (f_hub * 1.5) * INV_SR, TAU)
			eng_l = tanh((0.58 * sin(_phi_main) + 0.28 * sin(_phi_aux)) * 1.12) * 0.72
			eng_r = tanh((0.58 * sin(_phi_main + 0.18) + 0.28 * sin(_phi_aux - 0.22)) * 1.12) * 0.72
		else:
			var f_tw: float = lerpf(44.0, 145.0, clampf(safe_rpm, 0.0, 1.2))
			_phi_main = fmod(_phi_main + TAU * f_tw * INV_SR, TAU)
			_phi_aux = fmod(_phi_aux + TAU * (f_tw * 0.5) * INV_SR, TAU)
			_phi_turbo = fmod(_phi_turbo + TAU * (1650.0 + 4600.0 * _boost) * INV_SR, TAU)
			var raw_tw: float = 0.42 * sin(_phi_aux) - 0.58 * sin(_phi_main) + 0.40 * sin(_phi_main * 2.0 + 0.3) + 0.28 * sin(_phi_main * 3.0)
			var sat_tw: float = tanh((1.4 + 2.4 * safe_thr) * raw_tw)
			var a_tw: float = clampf(TAU * lerpf(380.0, 1750.0, clampf(safe_rpm, 0.0, 1.0)) * INV_SR, 0.02, 0.52)
			_lp_eng_l += a_tw * (sat_tw - _lp_eng_l)
			_lp_eng_r += a_tw * ((sat_tw * 0.94 + 0.06 * white) - _lp_eng_r)
			var tw_t: float = sin(_phi_turbo) * 0.16 * _boost + white * _bov_env * 0.30
			eng_l = _lp_eng_l * 0.80 + tw_t
			eng_r = _lp_eng_r * 0.80 - tw_t * 0.90

		var sl: float = eng_l * eng_duck
		var sr: float = eng_r * eng_duck

		if safe_skid > 0.05:
			var o1: float = clampf(b0_1 * white - b0_1 * _skid_x2 - a1_1 * _skid_y1_a - a2_1 * _skid_y2_a, -6.0, 6.0)
			var o2: float = clampf(b0_2 * white - b0_2 * _skid_x2 - a1_2 * _skid_y1_b - a2_2 * _skid_y2_b, -6.0, 6.0)
			if absf(o1) < 1e-18:
				o1 = 0.0
			if absf(o2) < 1e-18:
				o2 = 0.0
			_skid_x2 = _skid_x1
			_skid_x1 = white
			_skid_y2_a = _skid_y1_a
			_skid_y1_a = o1
			_skid_y2_b = _skid_y1_b
			_skid_y1_b = o2
			_phi_skid_lfo = fmod(_phi_skid_lfo + TAU * 38.0 * INV_SR, TAU)
			var skid_sig: float = (o1 * 0.72 + o2 * 0.58) * (0.65 + 0.35 * sin(_phi_skid_lfo)) * safe_skid * speed_gain * 1.35
			sl += skid_sig
			sr += skid_sig * 0.92

		if horn_on:
			if use_train:
				_phi_h0 = fmod(_phi_h0 + TAU * 311.1 * INV_SR, TAU)
				_phi_h1 = fmod(_phi_h1 + TAU * 392.0 * INV_SR, TAU)
				_phi_h2 = fmod(_phi_h2 + TAU * 466.2 * INV_SR, TAU)
				_phi_h3 = fmod(_phi_h3 + TAU * 622.3 * INV_SR, TAU)
				_phi_d0 = fmod(_phi_d0 + TAU * 311.6 * INV_SR, TAU)
				_phi_d1 = fmod(_phi_d1 + TAU * 391.5 * INV_SR, TAU)
				_phi_d2 = fmod(_phi_d2 + TAU * 466.8 * INV_SR, TAU)
				_phi_d3 = fmod(_phi_d3 + TAU * 621.7 * INV_SR, TAU)
				var c0: float = _brass_tone(_phi_h0) * 0.84 + sin(_phi_d0) * 0.16
				var c1: float = _brass_tone(_phi_h1) * 0.84 + sin(_phi_d1) * 0.16
				var c2: float = _brass_tone(_phi_h2) * 0.84 + sin(_phi_d2) * 0.16
				var c3: float = _brass_tone(_phi_h3) * 0.84 + sin(_phi_d3) * 0.16
				_lp_horn_l += a_horn_lp * ((c0 * 0.28 + c1 * 0.24 + c2 * 0.28 + c3 * 0.22) * 1.15 - _lp_horn_l)
				_lp_horn_r += a_horn_lp * ((c0 * 0.23 + c1 * 0.29 + c2 * 0.22 + c3 * 0.29) * 1.15 - _lp_horn_r)
				sl += tanh(_lp_horn_l * 1.25) * 0.82
				sr += tanh(_lp_horn_r * 1.25) * 0.82
			else:
				_phi_h0 = fmod(_phi_h0 + TAU * 349.23 * INV_SR, TAU)
				_phi_h1 = fmod(_phi_h1 + TAU * 440.00 * INV_SR, TAU)
				var ch: float = (_brass_tone(_phi_h0) * 0.52 + _brass_tone(_phi_h1) * 0.48) * 0.72
				sl += ch
				sr += ch * 0.96

		var dcl: float = sl - _dc_x1_l + 0.995 * _dc_y1_l
		var dcr: float = sr - _dc_x1_r + 0.995 * _dc_y1_r
		if absf(dcl) < 1e-18:
			dcl = 0.0
		if absf(dcr) < 1e-18:
			dcr = 0.0
		_dc_x1_l = sl
		_dc_y1_l = dcl
		_dc_x1_r = sr
		_dc_y1_r = dcr
		sl = dcl
		sr = dcr

		var fl: float = clampf(tanh(sl * 1.08) * 0.92, -0.96, 0.96)
		var fr: float = clampf(tanh(sr * 1.08) * 0.92, -0.96, 0.96)
		out[i] = Vector2(fl if is_finite(fl) else 0.0, fr if is_finite(fr) else 0.0)

	return out


static func _brass_tone(phase: float) -> float:
	var s: float = sin(phase)
	var c: float = cos(phase)
	var s2: float = 2.0 * s * c
	var s3: float = s * (4.0 * c * c - 1.0)
	var s4: float = 4.0 * s * c * (2.0 * c * c - 1.0)
	return 0.58 * s + 0.25 * s2 + 0.12 * s3 + 0.05 * s4
