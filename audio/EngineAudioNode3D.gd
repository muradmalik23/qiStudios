class_name EngineAudioNode3D
extends Node3D
## Real-time 44.1 kHz procedural 3D vehicle multi-harmonic combustion, modern quiet EV
## wet-asphalt tire whoosh, stochastic stick-slip tire scrub, and 4-chime train horn DSP.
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

## Uneven crankshaft firing intervals (mean = 1.0):
## Cross-plane 90-degree V8 burble cadence & 270/450-degree V-Twin lope cadence.
const V8_INTERVALS: Array[float] = [1.00, 0.78, 1.18, 0.92, 1.06, 0.76, 1.22, 1.08]
const TWIN_INTERVALS: Array[float] = [0.74, 1.26, 0.77, 1.23]


class _DspState extends RefCounted:
	var rng_l: int = 0x13579bdf
	var rng_r: int = 0x6c8e9cf5
	# Paul-Kellet 7-term -3 dB/oct pink noise states (independent stereo L & R)
	var pk_l0: float = 0.0
	var pk_l1: float = 0.0
	var pk_l2: float = 0.0
	var pk_l3: float = 0.0
	var pk_l4: float = 0.0
	var pk_l5: float = 0.0
	var pk_l6: float = 0.0
	var pk_r0: float = 0.0
	var pk_r1: float = 0.0
	var pk_r2: float = 0.0
	var pk_r3: float = 0.0
	var pk_r4: float = 0.0
	var pk_r5: float = 0.0
	var pk_r6: float = 0.0
	# Combustion firing & crank phases
	var cyl_phase: float = 0.0
	var cyl_idx: int = 0
	var cyl_amp: float = 1.0
	var pop_env: float = 0.0
	var phi_bank: float = 0.0
	var phi_crank: float = 0.0
	# Cytomic ZDF SVF states: Muffler LP & Hollow Steel Tailpipe BP
	var muff_l_ic1: float = 0.0
	var muff_l_ic2: float = 0.0
	var muff_r_ic1: float = 0.0
	var muff_r_ic2: float = 0.0
	var pipe_l_ic1: float = 0.0
	var pipe_l_ic2: float = 0.0
	var pipe_r_ic1: float = 0.0
	var pipe_r_ic2: float = 0.0
	# Cushioned pink-noise intake spool (utility_twin only)
	var spool_l_ic1: float = 0.0
	var spool_l_ic2: float = 0.0
	var spool_r_ic1: float = 0.0
	var spool_r_ic2: float = 0.0
	var spool_silk_l: float = 0.0
	var spool_silk_r: float = 0.0
	# Tire cavity LP + pavement/wind whoosh BP + 1750 Hz silk damper
	var tire_l_ic1: float = 0.0
	var tire_l_ic2: float = 0.0
	var tire_r_ic1: float = 0.0
	var tire_r_ic2: float = 0.0
	var whoosh_l_ic1: float = 0.0
	var whoosh_l_ic2: float = 0.0
	var whoosh_r_ic1: float = 0.0
	var whoosh_r_ic2: float = 0.0
	var whoosh_silk_l: float = 0.0
	var whoosh_silk_r: float = 0.0
	var whoosh_silk2_l: float = 0.0
	var whoosh_silk2_r: float = 0.0
	# Warm low-passed EV inverter & 62 Hz standby sub-hum
	var phi_inv: float = 0.0
	var phi_sub: float = 0.0
	var inv_l_ic1: float = 0.0
	var inv_l_ic2: float = 0.0
	var inv_r_ic1: float = 0.0
	var inv_r_ic2: float = 0.0
	# Stochastic 24 Hz stick-slip modulator & Q=4.8 dual rubber formant SVFs
	var slip_lp_l: float = 0.0
	var slip_lp_r: float = 0.0
	var skid1_l_ic1: float = 0.0
	var skid1_l_ic2: float = 0.0
	var skid2_l_ic1: float = 0.0
	var skid2_l_ic2: float = 0.0
	var skid1_r_ic1: float = 0.0
	var skid1_r_ic2: float = 0.0
	var skid2_r_ic1: float = 0.0
	var skid2_r_ic2: float = 0.0
	var skid_silk_l: float = 0.0
	var skid_silk_r: float = 0.0
	# Horn phases & ZDF LP SVF states
	var phi_h0: float = 0.0
	var phi_h1: float = 0.0
	var phi_h2: float = 0.0
	var phi_h3: float = 0.0
	var phi_d0: float = 0.0
	var phi_d1: float = 0.0
	var phi_d2: float = 0.0
	var phi_d3: float = 0.0
	var horn_l_ic1: float = 0.0
	var horn_l_ic2: float = 0.0
	var horn_r_ic1: float = 0.0
	var horn_r_ic2: float = 0.0
	# Master DC blocker states
	var dc_x1_l: float = 0.0
	var dc_y1_l: float = 0.0
	var dc_x1_r: float = 0.0
	var dc_y1_r: float = 0.0


var allow_dummy_driver_playback: bool = false

var _player: AudioStreamPlayer3D = null
var _profile_id: StringName = PROFILE_UTILITY_TWIN
var _has_train_horn: bool = false
var _engine_active: bool = false
var _live_gain_smooth: float = 0.0
var _current_max_db: float = -10.0

# Telemetry state (sanitized)
var _rpm_norm: float = 0.15
var _throttle: float = 0.0
var _prev_throttle: float = 0.0
var _skid: float = 0.0
var _speed_mps: float = 0.0
var _boost: float = 0.0
var _horn_timer: float = 0.0
var _horn_is_train: bool = false

# Per-sample smoothed live flywheel & envelope states (zero chunk stair-stepping)
var _smooth_rpm: float = 0.15
var _smooth_thr: float = 0.0
var _smooth_spd: float = 0.0
var _smooth_skid: float = 0.0
var _burble_env: float = 0.0
var _smooth_gain: float = 0.0
var _horn_env: float = 0.0
var _rng_state: int = 0x13579bdf
var _dsp: _DspState = _DspState.new()


func _enter_tree() -> void:
	if is_node_ready():
		_ensure_player()


func _ready() -> void:
	_ensure_player()
	if _engine_active and _should_call_native_play() and is_instance_valid(_player) and _player.is_inside_tree():
		_start_live_playback_prefilled()


func _exit_tree() -> void:
	if is_instance_valid(_player):
		if _player.playing:
			_player.stop()
		_park_generator(_player.stream)
		_player.stream = null
	_live_gain_smooth = 0.0
	_smooth_gain = 0.0
	_horn_timer = 0.0
	_horn_env = 0.0
	_burble_env = 0.0
	_horn_is_train = _has_train_horn


func _process(delta: float) -> void:
	var dt: float = clampf(delta, 0.001, 0.1) if is_finite(delta) else 0.016
	if _horn_timer > 0.0:
		_horn_timer = maxf(0.0, _horn_timer - dt)
		if _horn_timer <= 0.0:
			_horn_is_train = _has_train_horn

	var base_db: float = _get_profile_base_max_db(_profile_id)
	var honking: bool = _horn_timer > 0.0 or _horn_env > 0.05
	var target_db: float = -3.5 if honking else base_db
	var db_rate: float = 48.0 if honking else 18.0
	_current_max_db = move_toward(_current_max_db, target_db, dt * db_rate)
	if is_instance_valid(_player):
		_player.max_db = _current_max_db

	var wants_audio: bool = _engine_active or _speed_mps >= 0.35 or _throttle >= 0.02 or _horn_timer > 0.0
	var target_gain: float = 1.0 if wants_audio else 0.0
	_live_gain_smooth = move_toward(_live_gain_smooth, target_gain, dt * 4.5)

	if not is_instance_valid(_player) or not _player.is_inside_tree():
		return
	if not wants_audio and _live_gain_smooth <= 0.001:
		_smooth_gain = 0.0
		_horn_env = 0.0
		_burble_env = 0.0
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
	var raw_pb: AudioStreamPlayback = _player.get_stream_playback()
	if not (is_instance_valid(raw_pb) and raw_pb is AudioStreamGeneratorPlayback):
		return
	var pb: AudioStreamGeneratorPlayback = raw_pb as AudioStreamGeneratorPlayback
	var avail: int = mini(pb.get_frames_available(), MAX_PUSH_FRAMES_PER_TICK)
	if avail <= 0:
		if _burble_env > 0.001:
			_burble_env *= exp(-dt * 4.5)
		else:
			_burble_env = 0.0
		return
	pb.push_buffer(_render_live_chunk(avail))


func set_engine_active(active: bool) -> void:
	_engine_active = active
	if _engine_active and is_inside_tree():
		_ensure_player()
		if _should_call_native_play() and is_instance_valid(_player) and _player.is_inside_tree() and not _player.playing:
			_start_live_playback_prefilled()


func is_engine_active() -> bool:
	return _engine_active


func _start_live_playback_prefilled() -> void:
	_ensure_player()
	if not is_instance_valid(_player) or not _player.is_inside_tree() or not _should_call_native_play():
		return
	if not _player.playing:
		_smooth_rpm = clampf(_rpm_norm, 0.0, 1.5)
		_smooth_thr = clampf(_throttle, 0.0, 1.0)
		_smooth_spd = clampf(_speed_mps, 0.0, 120.0)
		_smooth_skid = clampf(_skid, 0.0, 1.0)
		_smooth_gain = 0.0
		_player.play()
	if _player.has_stream_playback():
		var raw_pb: AudioStreamPlayback = _player.get_stream_playback()
		if is_instance_valid(raw_pb) and raw_pb is AudioStreamGeneratorPlayback:
			var pb: AudioStreamGeneratorPlayback = raw_pb as AudioStreamGeneratorPlayback
			var avail: int = mini(pb.get_frames_available(), MAX_PUSH_FRAMES_PER_TICK)
			if avail > 0:
				pb.push_buffer(_render_live_chunk(avail))


func configure_profile(profile_id: StringName, has_train_horn: bool = false) -> void:
	_profile_id = normalize_profile_id(profile_id)
	# Locomotive V8 (Boilermaker Special) always equips the 140 dB 4-chime train horn by default.
	_has_train_horn = has_train_horn or (_profile_id == PROFILE_LOCOMOTIVE_V8)
	_horn_is_train = _has_train_horn
	if _horn_timer <= 0.0 and _horn_env <= 0.05:
		_current_max_db = _get_profile_base_max_db(_profile_id)
		if is_instance_valid(_player):
			_player.max_db = _current_max_db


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
	var is_ice: bool = (_profile_id == PROFILE_LOCOMOTIVE_V8 or _profile_id == PROFILE_UTILITY_TWIN)
	var peak_rpm_est: float = maxf(safe_rpm, _rpm_norm)
	if is_ice and throttle_rate < -2.0 and peak_rpm_est > 0.28:
		var lift_impulse: float = clampf((-throttle_rate - 2.0) * 0.20, 0.22, 0.85) * clampf(peak_rpm_est, 0.30, 1.0)
		_burble_env = clampf(_burble_env + lift_impulse, 0.0, 1.0)

	_prev_throttle = safe_thr
	_rpm_norm = safe_rpm
	_throttle = safe_thr
	_skid = safe_skid
	_speed_mps = safe_spd
	var target_boost: float = clampf(safe_thr * clampf(safe_rpm, 0.0, 1.0), 0.0, 1.0)
	_boost = lerpf(_boost, target_boost, 0.25)


func trigger_horn(is_train_horn: bool = false) -> void:
	_horn_timer = 0.95
	_horn_is_train = is_train_horn or _has_train_horn
	_current_max_db = move_toward(_current_max_db, -3.5, 3.0)
	if is_instance_valid(_player):
		_player.max_db = _current_max_db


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


static func _get_profile_base_max_db(prof: StringName) -> float:
	match prof:
		PROFILE_LOCOMOTIVE_V8:
			return -8.5
		PROFILE_UTILITY_TWIN:
			return -10.0
		PROFILE_PURSUIT_EV:
			return -13.5
		PROFILE_SCOOTER_EV:
			return -15.0
		_:
			return -10.0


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

	var st := _DspState.new()
	var seed_base: int = (absi(hash(String(prof))) & 0x3fffffff) | 1
	st.rng_l = seed_base
	st.rng_r = (seed_base ^ 0x2b992dd5) | 1

	var dummy_smooth := PackedFloat64Array([
		safe_rpm, safe_thr, safe_spd, safe_skid, 0.0, 1.0, 0.0
	])
	return _synthesize_core(
		st,
		prof,
		n,
		false,
		384,
		safe_rpm,
		safe_thr,
		safe_spd,
		safe_skid,
		1.0,
		1.0 if horn_active else 0.0,
		use_train,
		dummy_smooth
	)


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
	var skid_env: float = clampf((safe_skid - 0.03) / 0.97, 0.0, 1.0)

	var out := PackedVector2Array()
	out.resize(n)

	var rng_l: int = 0x51a7c3d1
	var rng_r: int = 0x2e6d95b7
	var pk_l0: float = 0.0
	var pk_l1: float = 0.0
	var pk_l2: float = 0.0
	var pk_l3: float = 0.0
	var pk_l4: float = 0.0
	var pk_l5: float = 0.0
	var pk_l6: float = 0.0
	var pk_r0: float = 0.0
	var pk_r1: float = 0.0
	var pk_r2: float = 0.0
	var pk_r3: float = 0.0
	var pk_r4: float = 0.0
	var pk_r5: float = 0.0
	var pk_r6: float = 0.0

	var slip_lp_l: float = 0.0
	var slip_lp_r: float = 0.0
	var s1_l_ic1: float = 0.0
	var s1_l_ic2: float = 0.0
	var s2_l_ic1: float = 0.0
	var s2_l_ic2: float = 0.0
	var s1_r_ic1: float = 0.0
	var s1_r_ic2: float = 0.0
	var s2_r_ic1: float = 0.0
	var s2_r_ic2: float = 0.0

	var s1_a1_l: float = 0.0
	var s1_a2_l: float = 0.0
	var s1_a3_l: float = 0.0
	var s2_a1_l: float = 0.0
	var s2_a2_l: float = 0.0
	var s2_a3_l: float = 0.0
	var s1_a1_r: float = 0.0
	var s1_a2_r: float = 0.0
	var s1_a3_r: float = 0.0
	var s2_a1_r: float = 0.0
	var s2_a2_r: float = 0.0
	var s2_a3_r: float = 0.0

	var dc_x1_l: float = 0.0
	var dc_y1_l: float = 0.0
	var dc_x1_r: float = 0.0
	var dc_y1_r: float = 0.0
	var sk_silk_l: float = 0.0
	var sk_silk_r: float = 0.0

	var a_slip: float = (TAU * 24.0 * INV_SR) / (1.0 + TAU * 24.0 * INV_SR)
	var a_sk_silk: float = (TAU * 2300.0 * INV_SR) / (1.0 + TAU * 2300.0 * INV_SR)
	var k_skid: float = 1.0 / 4.8
	var f1_base: float = lerpf(780.0, 1020.0, skid_env)
	var f2_base: float = lerpf(1480.0, 1820.0, skid_env)
	var fade_in: int = mini(32, maxi(1, n >> 3))
	var fade_out: int = mini(48, maxi(1, n >> 3))
	var warmup: int = 384

	for step_i: int in range(-warmup, n):
		rng_l = (rng_l * 1664525 + 1013904223) & 0x7fffffff
		var wl: float = float(rng_l) * (2.0 / 2147483647.0) - 1.0
		rng_r = (rng_r * 1664525 + 1013904223) & 0x7fffffff
		var wr: float = float(rng_r) * (2.0 / 2147483647.0) - 1.0

		pk_l0 = 0.99886 * pk_l0 + wl * 0.0555179
		pk_l1 = 0.99332 * pk_l1 + wl * 0.0750759
		pk_l2 = 0.96900 * pk_l2 + wl * 0.1538520
		pk_l3 = 0.86650 * pk_l3 + wl * 0.3104856
		pk_l4 = 0.55000 * pk_l4 + wl * 0.5329522
		pk_l5 = -0.7616 * pk_l5 - wl * 0.0168980
		var pink_l: float = (pk_l0 + pk_l1 + pk_l2 + pk_l3 + pk_l4 + pk_l5 + pk_l6 + wl * 0.5362) * 0.22
		pk_l6 = wl * 0.115926

		pk_r0 = 0.99886 * pk_r0 + wr * 0.0555179
		pk_r1 = 0.99332 * pk_r1 + wr * 0.0750759
		pk_r2 = 0.96900 * pk_r2 + wr * 0.1538520
		pk_r3 = 0.86650 * pk_r3 + wr * 0.3104856
		pk_r4 = 0.55000 * pk_r4 + wr * 0.5329522
		pk_r5 = -0.7616 * pk_r5 - wr * 0.0168980
		var pink_r: float = (pk_r0 + pk_r1 + pk_r2 + pk_r3 + pk_r4 + pk_r5 + pk_r6 + wr * 0.5362) * 0.22
		pk_r6 = wr * 0.115926

		slip_lp_l += a_slip * (wl - slip_lp_l)
		slip_lp_r += a_slip * (wr - slip_lp_r)
		var mod_l: float = clampf(slip_lp_l * 28.0, -1.0, 1.0)
		var mod_r: float = clampf(slip_lp_r * 28.0, -1.0, 1.0)

		if ((step_i + warmup) & 7) == 0:
			var g1l: float = tan(PI * clampf(f1_base * (1.0 + 0.08 * mod_l), 20.0, 16000.0) * INV_SR)
			s1_a1_l = 1.0 / (1.0 + g1l * (g1l + k_skid))
			s1_a2_l = g1l * s1_a1_l
			s1_a3_l = g1l * s1_a2_l

			var g2l: float = tan(PI * clampf(f2_base * (1.0 - 0.06 * mod_l), 20.0, 16000.0) * INV_SR)
			s2_a1_l = 1.0 / (1.0 + g2l * (g2l + k_skid))
			s2_a2_l = g2l * s2_a1_l
			s2_a3_l = g2l * s2_a2_l

			var g1r: float = tan(PI * clampf(f1_base * 1.03 * (1.0 + 0.08 * mod_r), 20.0, 16000.0) * INV_SR)
			s1_a1_r = 1.0 / (1.0 + g1r * (g1r + k_skid))
			s1_a2_r = g1r * s1_a1_r
			s1_a3_r = g1r * s1_a2_r

			var g2r: float = tan(PI * clampf(f2_base * 0.98 * (1.0 - 0.06 * mod_r), 20.0, 16000.0) * INV_SR)
			s2_a1_r = 1.0 / (1.0 + g2r * (g2r + k_skid))
			s2_a2_r = g2r * s2_a1_r
			s2_a3_r = g2r * s2_a2_r

		var in_l: float = pink_l * skid_env
		var v3_1l: float = in_l - s1_l_ic2
		var v1_1l: float = s1_a1_l * s1_l_ic1 + s1_a2_l * v3_1l
		var v2_1l: float = s1_l_ic2 + s1_a2_l * s1_l_ic1 + s1_a3_l * v3_1l
		s1_l_ic1 = 2.0 * v1_1l - s1_l_ic1
		s1_l_ic2 = 2.0 * v2_1l - s1_l_ic2

		var v3_2l: float = in_l - s2_l_ic2
		var v1_2l: float = s2_a1_l * s2_l_ic1 + s2_a2_l * v3_2l
		var v2_2l: float = s2_l_ic2 + s2_a2_l * s2_l_ic1 + s2_a3_l * v3_2l
		s2_l_ic1 = 2.0 * v1_2l - s2_l_ic1
		s2_l_ic2 = 2.0 * v2_2l - s2_l_ic2

		var in_r: float = pink_r * skid_env
		var v3_1r: float = in_r - s1_r_ic2
		var v1_1r: float = s1_a1_r * s1_r_ic1 + s1_a2_r * v3_1r
		var v2_1r: float = s1_r_ic2 + s1_a2_r * s1_r_ic1 + s1_a3_r * v3_1r
		s1_r_ic1 = 2.0 * v1_1r - s1_r_ic1
		s1_r_ic2 = 2.0 * v2_1r - s1_r_ic2

		var v3_2r: float = in_r - s2_r_ic2
		var v1_2r: float = s2_a1_r * s2_r_ic1 + s2_a2_r * v3_2r
		var v2_2r: float = s2_r_ic2 + s2_a2_r * s2_r_ic1 + s2_a3_r * v3_2r
		s2_r_ic1 = 2.0 * v1_2r - s2_r_ic1
		s2_r_ic2 = 2.0 * v2_2r - s2_r_ic2

		var am_l: float = clampf(0.72 + 0.36 * mod_l, 0.25, 1.15)
		var am_r: float = clampf(0.72 + 0.36 * mod_r, 0.25, 1.15)
		sk_silk_l += a_sk_silk * ((k_skid * v1_1l * 0.78 + k_skid * v1_2l * 0.58) - sk_silk_l)
		sk_silk_r += a_sk_silk * ((k_skid * v1_1r * 0.78 + k_skid * v1_2r * 0.58) - sk_silk_r)
		var raw_l: float = sk_silk_l * am_l * speed_gain * 5.2
		var raw_r: float = sk_silk_r * am_r * speed_gain * 5.2

		var dcl: float = raw_l - dc_x1_l + 0.995 * dc_y1_l
		var dcr: float = raw_r - dc_x1_r + 0.995 * dc_y1_r
		dc_x1_l = raw_l
		dc_y1_l = dcl
		dc_x1_r = raw_r
		dc_y1_r = dcr

		if step_i >= 0:
			var env: float = 1.0
			if step_i < fade_in:
				env *= float(step_i + 1) / float(fade_in)
			if step_i >= n - fade_out:
				env *= float(n - 1 - step_i) / float(fade_out)
			var fl: float = clampf(tanh(dcl * 1.05) * 0.90 * env, -0.96, 0.96)
			var fr: float = clampf(tanh(dcr * 1.05) * 0.90 * env, -0.96, 0.96)
			out[step_i] = Vector2(fl if is_finite(fl) else 0.0, fr if is_finite(fr) else 0.0)

	return out


func _ensure_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = AudioStreamPlayer3D.new()
		_player.name = "EngineAudioStreamPlayer3D"
		_player.bus = BUS_VEHICLES if AudioServer.get_bus_index(BUS_VEHICLES) >= 0 else &"Master"
		_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_player.unit_size = 4.5
		_player.max_distance = 65.0
		_current_max_db = _get_profile_base_max_db(_profile_id)
		_player.max_db = _current_max_db
		add_child(_player)
	else:
		_player.unit_size = 4.5
		_player.max_distance = 65.0
	if _player.stream == null:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = SAMPLE_RATE
		gen.buffer_length = BUFFER_LENGTH_SEC
		_player.stream = gen


func _should_call_native_play() -> bool:
	return allow_dummy_driver_playback or AudioServer.get_driver_name() != "Dummy"


func _render_live_chunk(frame_count: int) -> PackedVector2Array:
	if frame_count <= 0:
		return PackedVector2Array()
	var n: int = clampi(frame_count, 1, MAX_BUFFER_FRAMES)
	var wants_audio: bool = _engine_active or _speed_mps >= 0.35 or _throttle >= 0.02 or _horn_timer > 0.0
	var tgt_gain: float = 1.0 if wants_audio else 0.0
	var tgt_horn: float = 1.0 if _horn_timer > 0.0 else 0.0
	var use_train: bool = _horn_is_train or _has_train_horn or (_profile_id == PROFILE_LOCOMOTIVE_V8)
	var tgt_rpm: float = clampf(_rpm_norm, 0.0, 1.5) if is_finite(_rpm_norm) else 0.0
	var tgt_thr: float = clampf(_throttle, 0.0, 1.0) if is_finite(_throttle) else 0.0
	var tgt_spd: float = clampf(_speed_mps, 0.0, 120.0) if is_finite(_speed_mps) else 0.0
	var tgt_skid: float = clampf(_skid, 0.0, 1.0) if is_finite(_skid) else 0.0

	var smooth_io := PackedFloat64Array([
		_smooth_rpm,
		_smooth_thr,
		_smooth_spd,
		_smooth_skid,
		_burble_env,
		_smooth_gain,
		_horn_env,
	])
	var out: PackedVector2Array = _synthesize_core(
		_dsp,
		_profile_id,
		n,
		true,
		0,
		tgt_rpm,
		tgt_thr,
		tgt_spd,
		tgt_skid,
		tgt_gain,
		tgt_horn,
		use_train,
		smooth_io
	)
	_smooth_rpm = float(smooth_io[0])
	_smooth_thr = float(smooth_io[1])
	_smooth_spd = float(smooth_io[2])
	_smooth_skid = float(smooth_io[3])
	_burble_env = float(smooth_io[4])
	_smooth_gain = float(smooth_io[5])
	_horn_env = float(smooth_io[6])
	_rng_state = _dsp.rng_l
	return out


static func _synthesize_core(
	st: _DspState,
	prof: StringName,
	n: int,
	is_live: bool,
	warmup: int,
	tgt_rpm: float,
	tgt_thr: float,
	tgt_spd: float,
	tgt_skid: float,
	tgt_gain: float,
	tgt_horn: float,
	use_train: bool,
	smooth_io: PackedFloat64Array
) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)

	# Unpack persistent DSP state into local floats for fast VM execution
	var rng_l: int = st.rng_l
	var rng_r: int = st.rng_r
	var pk_l0: float = st.pk_l0
	var pk_l1: float = st.pk_l1
	var pk_l2: float = st.pk_l2
	var pk_l3: float = st.pk_l3
	var pk_l4: float = st.pk_l4
	var pk_l5: float = st.pk_l5
	var pk_l6: float = st.pk_l6
	var pk_r0: float = st.pk_r0
	var pk_r1: float = st.pk_r1
	var pk_r2: float = st.pk_r2
	var pk_r3: float = st.pk_r3
	var pk_r4: float = st.pk_r4
	var pk_r5: float = st.pk_r5
	var pk_r6: float = st.pk_r6

	var cyl_phase: float = st.cyl_phase
	var cyl_idx: int = st.cyl_idx
	var cyl_amp: float = st.cyl_amp
	var pop_env: float = st.pop_env
	var phi_bank: float = st.phi_bank
	var phi_crank: float = st.phi_crank

	var muff_l_ic1: float = st.muff_l_ic1
	var muff_l_ic2: float = st.muff_l_ic2
	var muff_r_ic1: float = st.muff_r_ic1
	var muff_r_ic2: float = st.muff_r_ic2
	var pipe_l_ic1: float = st.pipe_l_ic1
	var pipe_l_ic2: float = st.pipe_l_ic2
	var pipe_r_ic1: float = st.pipe_r_ic1
	var pipe_r_ic2: float = st.pipe_r_ic2

	var spool_l_ic1: float = st.spool_l_ic1
	var spool_l_ic2: float = st.spool_l_ic2
	var spool_r_ic1: float = st.spool_r_ic1
	var spool_r_ic2: float = st.spool_r_ic2
	var spool_silk_l: float = st.spool_silk_l
	var spool_silk_r: float = st.spool_silk_r

	var tire_l_ic1: float = st.tire_l_ic1
	var tire_l_ic2: float = st.tire_l_ic2
	var tire_r_ic1: float = st.tire_r_ic1
	var tire_r_ic2: float = st.tire_r_ic2
	var whoosh_l_ic1: float = st.whoosh_l_ic1
	var whoosh_l_ic2: float = st.whoosh_l_ic2
	var whoosh_r_ic1: float = st.whoosh_r_ic1
	var whoosh_r_ic2: float = st.whoosh_r_ic2
	var whoosh_silk_l: float = st.whoosh_silk_l
	var whoosh_silk_r: float = st.whoosh_silk_r
	var whoosh_silk2_l: float = st.whoosh_silk2_l
	var whoosh_silk2_r: float = st.whoosh_silk2_r

	var phi_inv: float = st.phi_inv
	var phi_sub: float = st.phi_sub
	var inv_l_ic1: float = st.inv_l_ic1
	var inv_l_ic2: float = st.inv_l_ic2
	var inv_r_ic1: float = st.inv_r_ic1
	var inv_r_ic2: float = st.inv_r_ic2

	var slip_lp_l: float = st.slip_lp_l
	var slip_lp_r: float = st.slip_lp_r
	var skid1_l_ic1: float = st.skid1_l_ic1
	var skid1_l_ic2: float = st.skid1_l_ic2
	var skid2_l_ic1: float = st.skid2_l_ic1
	var skid2_l_ic2: float = st.skid2_l_ic2
	var skid1_r_ic1: float = st.skid1_r_ic1
	var skid1_r_ic2: float = st.skid1_r_ic2
	var skid2_r_ic1: float = st.skid2_r_ic1
	var skid2_r_ic2: float = st.skid2_r_ic2
	var skid_silk_l: float = st.skid_silk_l
	var skid_silk_r: float = st.skid_silk_r

	var phi_h0: float = st.phi_h0
	var phi_h1: float = st.phi_h1
	var phi_h2: float = st.phi_h2
	var phi_h3: float = st.phi_h3
	var phi_d0: float = st.phi_d0
	var phi_d1: float = st.phi_d1
	var phi_d2: float = st.phi_d2
	var phi_d3: float = st.phi_d3
	var horn_l_ic1: float = st.horn_l_ic1
	var horn_l_ic2: float = st.horn_l_ic2
	var horn_r_ic1: float = st.horn_r_ic1
	var horn_r_ic2: float = st.horn_r_ic2

	var dc_x1_l: float = st.dc_x1_l
	var dc_y1_l: float = st.dc_y1_l
	var dc_x1_r: float = st.dc_x1_r
	var dc_y1_r: float = st.dc_y1_r

	# Smoothed live telemetry variables
	var s_rpm: float = float(smooth_io[0])
	var s_thr: float = float(smooth_io[1])
	var s_spd: float = float(smooth_io[2])
	var s_skid: float = float(smooth_io[3])
	var s_burble: float = float(smooth_io[4])
	var s_gain: float = float(smooth_io[5])
	var s_horn: float = float(smooth_io[6])

	# Per-sample slew constants
	var a_rpm: float = INV_SR / 0.018
	var a_thr: float = INV_SR / 0.014
	var a_spd: float = INV_SR / 0.020
	var a_skid: float = INV_SR / 0.016
	var a_gain: float = INV_SR / 0.018
	var d_burble: float = 1.0 - (INV_SR / 0.220)
	var a_horn_att: float = INV_SR / 0.022
	var a_horn_rel: float = INV_SR / 0.075
	if not is_live:
		var off_att_sec: float = minf(0.022, maxf(0.004, float(n) * INV_SR * 0.14))
		a_horn_att = INV_SR / off_att_sec

	var a_silk_1650: float = (TAU * 1650.0 * INV_SR) / (1.0 + TAU * 1650.0 * INV_SR)
	var a_silk_1750: float = (TAU * 1750.0 * INV_SR) / (1.0 + TAU * 1750.0 * INV_SR)
	var a_silk_2300: float = (TAU * 2300.0 * INV_SR) / (1.0 + TAU * 2300.0 * INV_SR)
	var a_slip_24: float = (TAU * 24.0 * INV_SR) / (1.0 + TAU * 24.0 * INV_SR)

	var is_v8: bool = (prof == PROFILE_LOCOMOTIVE_V8)
	var is_twin: bool = (prof == PROFILE_UTILITY_TWIN)
	var is_ice: bool = is_v8 or is_twin
	var is_pursuit_ev: bool = (prof == PROFILE_PURSUIT_EV)
	var is_scooter_ev: bool = (prof == PROFILE_SCOOTER_EV)

	# Block-cached Cytomic ZDF SVF coefficients (updated every 8 samples)
	var muff_a1: float = 0.0
	var muff_a2: float = 0.0
	var muff_a3: float = 0.0
	var pipe_a1_l: float = 0.0
	var pipe_a2_l: float = 0.0
	var pipe_a3_l: float = 0.0
	var pipe_a1_r: float = 0.0
	var pipe_a2_r: float = 0.0
	var pipe_a3_r: float = 0.0
	var pipe_k: float = 1.0 / (2.3 if is_v8 else 2.1)

	var spool_a1: float = 0.0
	var spool_a2: float = 0.0
	var spool_a3: float = 0.0
	var spool_k: float = 1.0 / 2.4

	var tire_a1_l: float = 0.0
	var tire_a2_l: float = 0.0
	var tire_a3_l: float = 0.0
	var tire_a1_r: float = 0.0
	var tire_a2_r: float = 0.0
	var tire_a3_r: float = 0.0

	var whoosh_a1_l: float = 0.0
	var whoosh_a2_l: float = 0.0
	var whoosh_a3_l: float = 0.0
	var whoosh_a1_r: float = 0.0
	var whoosh_a2_r: float = 0.0
	var whoosh_a3_r: float = 0.0
	var whoosh_k: float = 1.0 / 0.95

	var inv_a1: float = 0.0
	var inv_a2: float = 0.0
	var inv_a3: float = 0.0

	var sk1_a1_l: float = 0.0
	var sk1_a2_l: float = 0.0
	var sk1_a3_l: float = 0.0
	var sk2_a1_l: float = 0.0
	var sk2_a2_l: float = 0.0
	var sk2_a3_l: float = 0.0
	var sk1_a1_r: float = 0.0
	var sk1_a2_r: float = 0.0
	var sk1_a3_r: float = 0.0
	var sk2_a1_r: float = 0.0
	var sk2_a2_r: float = 0.0
	var sk2_a3_r: float = 0.0
	var skid_k: float = 1.0 / 4.8

	# Constant horn ZDF LP SVF coefficients (2150 Hz train, 1400 Hz scooter e-bell, 1600 Hz car dual-tone)
	var fc_horn_lp: float = 2150.0 if use_train else (1400.0 if is_scooter_ev else 1600.0)
	var g_horn: float = tan(PI * fc_horn_lp * INV_SR)
	var k_horn: float = 1.0 / 0.85
	var horn_a1: float = 1.0 / (1.0 + g_horn * (g_horn + k_horn))
	var horn_a2: float = g_horn * horn_a1
	var horn_a3: float = g_horn * horn_a2

	var fade_in: int = mini(32, maxi(1, n >> 3))
	var fade_out: int = mini(48, maxi(1, n >> 3))

	for step_i: int in range(-warmup, n):
		if is_live:
			s_rpm += (tgt_rpm - s_rpm) * a_rpm
			s_thr += (tgt_thr - s_thr) * a_thr
			s_spd += (tgt_spd - s_spd) * a_spd
			s_skid += (tgt_skid - s_skid) * a_skid
			s_gain += (tgt_gain - s_gain) * a_gain
			s_burble *= d_burble
			if s_burble < 1e-6:
				s_burble = 0.0
			var ah: float = a_horn_att if tgt_horn > s_horn else a_horn_rel
			s_horn += (tgt_horn - s_horn) * ah
			if s_horn < 1e-6 and tgt_horn <= 0.0:
				s_horn = 0.0
		elif step_i >= 0:
			var ah_off: float = a_horn_att if tgt_horn > s_horn else a_horn_rel
			s_horn += (tgt_horn - s_horn) * ah_off

		# Independent decorrelated stereo LCG white noise + Paul-Kellet -3 dB/oct pink noise
		rng_l = (rng_l * 1664525 + 1013904223) & 0x7fffffff
		var wl: float = float(rng_l) * (2.0 / 2147483647.0) - 1.0
		rng_r = (rng_r * 1664525 + 1013904223) & 0x7fffffff
		var wr: float = float(rng_r) * (2.0 / 2147483647.0) - 1.0

		pk_l0 = 0.99886 * pk_l0 + wl * 0.0555179
		pk_l1 = 0.99332 * pk_l1 + wl * 0.0750759
		pk_l2 = 0.96900 * pk_l2 + wl * 0.1538520
		pk_l3 = 0.86650 * pk_l3 + wl * 0.3104856
		pk_l4 = 0.55000 * pk_l4 + wl * 0.5329522
		pk_l5 = -0.7616 * pk_l5 - wl * 0.0168980
		var pink_l: float = (pk_l0 + pk_l1 + pk_l2 + pk_l3 + pk_l4 + pk_l5 + pk_l6 + wl * 0.5362) * 0.22
		pk_l6 = wl * 0.115926

		pk_r0 = 0.99886 * pk_r0 + wr * 0.0555179
		pk_r1 = 0.99332 * pk_r1 + wr * 0.0750759
		pk_r2 = 0.96900 * pk_r2 + wr * 0.1538520
		pk_r3 = 0.86650 * pk_r3 + wr * 0.3104856
		pk_r4 = 0.55000 * pk_r4 + wr * 0.5329522
		pk_r5 = -0.7616 * pk_r5 - wr * 0.0168980
		var pink_r: float = (pk_r0 + pk_r1 + pk_r2 + pk_r3 + pk_r4 + pk_r5 + pk_r6 + wr * 0.5362) * 0.22
		pk_r6 = wr * 0.115926

		slip_lp_l += a_slip_24 * (wl - slip_lp_l)
		slip_lp_r += a_slip_24 * (wr - slip_lp_r)
		var slip_mod_l: float = clampf(slip_lp_l * 28.0, -1.0, 1.0)
		var slip_mod_r: float = clampf(slip_lp_r * 28.0, -1.0, 1.0)

		var rpm_clamped: float = clampf(s_rpm, 0.0, 1.25)
		var rpm_01: float = clampf(s_rpm, 0.0, 1.0)
		var skid_env: float = clampf((s_skid - 0.03) / 0.97, 0.0, 1.0)

		# Update Cytomic ZDF 2-pole SVF coefficients every 8 samples
		if ((step_i + warmup) & 7) == 0:
			if is_ice:
				var muff_open: float = clampf(0.72 * rpm_clamped + 0.28 * s_thr, 0.0, 1.15)
				var fc_muff: float = lerpf(220.0, 1180.0, muff_open) if is_v8 else lerpf(280.0, 1500.0, muff_open)
				var g_m: float = tan(PI * clampf(fc_muff, 20.0, 16000.0) * INV_SR)
				var k_m: float = 1.0 / 0.95
				muff_a1 = 1.0 / (1.0 + g_m * (g_m + k_m))
				muff_a2 = g_m * muff_a1
				muff_a3 = g_m * muff_a2

				var fc_pipe: float = lerpf(170.0, 440.0, rpm_clamped) if is_v8 else lerpf(240.0, 640.0, rpm_clamped)
				var g_pl: float = tan(PI * clampf(fc_pipe * 0.98, 20.0, 16000.0) * INV_SR)
				pipe_a1_l = 1.0 / (1.0 + g_pl * (g_pl + pipe_k))
				pipe_a2_l = g_pl * pipe_a1_l
				pipe_a3_l = g_pl * pipe_a2_l
				var g_pr: float = tan(PI * clampf(fc_pipe * 1.03, 20.0, 16000.0) * INV_SR)
				pipe_a1_r = 1.0 / (1.0 + g_pr * (g_pr + pipe_k))
				pipe_a2_r = g_pr * pipe_a1_r
				pipe_a3_r = g_pr * pipe_a2_r

				if is_twin:
					var spool_amt: float = clampf(s_thr * rpm_01, 0.0, 1.0)
					var fc_sp: float = lerpf(460.0, 1360.0, spool_amt)
					var g_sp: float = tan(PI * clampf(fc_sp, 20.0, 16000.0) * INV_SR)
					spool_a1 = 1.0 / (1.0 + g_sp * (g_sp + spool_k))
					spool_a2 = g_sp * spool_a1
					spool_a3 = g_sp * spool_a2

				var fc_ice_tire: float = lerpf(160.0, 480.0, clampf(maxf(s_spd / 24.0, rpm_01 * 0.7), 0.0, 1.0))
				var g_tl: float = tan(PI * clampf(fc_ice_tire * 0.97, 20.0, 16000.0) * INV_SR)
				var k_t_ice: float = 1.0 / 0.90
				tire_a1_l = 1.0 / (1.0 + g_tl * (g_tl + k_t_ice))
				tire_a2_l = g_tl * tire_a1_l
				tire_a3_l = g_tl * tire_a2_l
				var g_tr: float = tan(PI * clampf(fc_ice_tire * 1.03, 20.0, 16000.0) * INV_SR)
				tire_a1_r = 1.0 / (1.0 + g_tr * (g_tr + k_t_ice))
				tire_a2_r = g_tr * tire_a1_r
				tire_a3_r = g_tr * tire_a2_r
			else:
				var ev_drive: float = (
					clampf(0.55 * (s_spd / 26.0) + 0.45 * rpm_clamped, 0.0, 1.2)
					if is_live
					else rpm_clamped
				)
				var fc_tire_ev: float = lerpf(135.0, 480.0, ev_drive) if is_pursuit_ev else lerpf(180.0, 540.0, ev_drive)
				var k_tire_ev: float = 1.0 / 1.30
				var g_etl: float = tan(PI * clampf(fc_tire_ev * 0.97, 20.0, 16000.0) * INV_SR)
				tire_a1_l = 1.0 / (1.0 + g_etl * (g_etl + k_tire_ev))
				tire_a2_l = g_etl * tire_a1_l
				tire_a3_l = g_etl * tire_a2_l
				var g_etr: float = tan(PI * clampf(fc_tire_ev * 1.03, 20.0, 16000.0) * INV_SR)
				tire_a1_r = 1.0 / (1.0 + g_etr * (g_etr + k_tire_ev))
				tire_a2_r = g_etr * tire_a1_r
				tire_a3_r = g_etr * tire_a2_r

				var fc_wh: float = lerpf(360.0, 1400.0, ev_drive) if is_pursuit_ev else lerpf(420.0, 1440.0, ev_drive)
				var g_wl: float = tan(PI * clampf(fc_wh * 0.96, 20.0, 16000.0) * INV_SR)
				whoosh_a1_l = 1.0 / (1.0 + g_wl * (g_wl + whoosh_k))
				whoosh_a2_l = g_wl * whoosh_a1_l
				whoosh_a3_l = g_wl * whoosh_a2_l
				var g_wr: float = tan(PI * clampf(fc_wh * 1.04, 20.0, 16000.0) * INV_SR)
				whoosh_a1_r = 1.0 / (1.0 + g_wr * (g_wr + whoosh_k))
				whoosh_a2_r = g_wr * whoosh_a1_r
				whoosh_a3_r = g_wr * whoosh_a2_r

				var f_inv_cur: float = lerpf(95.0, 440.0, ev_drive) if is_pursuit_ev else lerpf(110.0, 460.0, ev_drive)
				var fc_inv_lp: float = minf(650.0, f_inv_cur * 1.65)
				var g_inv: float = tan(PI * clampf(fc_inv_lp, 20.0, 650.0) * INV_SR)
				var k_inv: float = 1.0 / 0.80
				inv_a1 = 1.0 / (1.0 + g_inv * (g_inv + k_inv))
				inv_a2 = g_inv * inv_a1
				inv_a3 = g_inv * inv_a2

			# Stick-slip rubber formant SVF coefficients
			var f_s1: float = lerpf(780.0, 1020.0, skid_env)
			var f_s2: float = lerpf(1480.0, 1820.0, skid_env)
			var gs1l: float = tan(PI * clampf(f_s1 * (1.0 + 0.08 * slip_mod_l), 20.0, 16000.0) * INV_SR)
			sk1_a1_l = 1.0 / (1.0 + gs1l * (gs1l + skid_k))
			sk1_a2_l = gs1l * sk1_a1_l
			sk1_a3_l = gs1l * sk1_a2_l
			var gs2l: float = tan(PI * clampf(f_s2 * (1.0 - 0.06 * slip_mod_l), 20.0, 16000.0) * INV_SR)
			sk2_a1_l = 1.0 / (1.0 + gs2l * (gs2l + skid_k))
			sk2_a2_l = gs2l * sk2_a1_l
			sk2_a3_l = gs2l * sk2_a2_l

			var gs1r: float = tan(PI * clampf(f_s1 * 1.03 * (1.0 + 0.08 * slip_mod_r), 20.0, 16000.0) * INV_SR)
			sk1_a1_r = 1.0 / (1.0 + gs1r * (gs1r + skid_k))
			sk1_a2_r = gs1r * sk1_a1_r
			sk1_a3_r = gs1r * sk1_a2_r
			var gs2r: float = tan(PI * clampf(f_s2 * 0.98 * (1.0 - 0.06 * slip_mod_r), 20.0, 16000.0) * INV_SR)
			sk2_a1_r = 1.0 / (1.0 + gs2r * (gs2r + skid_k))
			sk2_a2_r = gs2r * sk2_a1_r
			sk2_a3_r = gs2r * sk2_a2_r

		var eng_l: float = 0.0
		var eng_r: float = 0.0

		if is_ice:
			# Multi-harmonic discrete cylinder blowdown + scavenging wave reflection
			var rpm_map: float = clampf((s_rpm - 0.10) / 0.90, -0.08, 1.25)
			var f_fire: float = (44.0 + 231.0 * rpm_map) if is_v8 else (32.0 + 133.0 * rpm_map)
			var cur_idx: int = (cyl_idx & 7) if is_v8 else (cyl_idx & 3)
			var interval: float = V8_INTERVALS[cur_idx] if is_v8 else TWIN_INTERVALS[cur_idx]
			cyl_phase += (f_fire * INV_SR) / interval
			if cyl_phase >= 1.0:
				cyl_phase -= floorf(cyl_phase)
				cyl_idx = ((cur_idx + 1) & 7) if is_v8 else ((cur_idx + 1) & 3)
				cyl_amp = 1.0 + 0.10 * wl
				var overrun: float = clampf(s_burble + clampf((s_rpm - 0.35) * (0.22 - s_thr) * 1.5, 0.0, 0.28), 0.0, 1.0)
				if overrun > 0.05 and absf(wr) > (0.68 - 0.36 * overrun):
					pop_env = (0.48 + 0.52 * absf(wl)) * overrun * (1.0 if wl >= 0.0 else -0.85)

			pop_env *= 0.992
			if absf(pop_env) < 1e-12:
				pop_env = 0.0

			phi_bank = fmod(phi_bank + TAU * (f_fire * 0.5) * INV_SR, TAU)
			phi_crank = fmod(phi_crank + TAU * (f_fire * 0.25) * INV_SR, TAU)

			# Zero-mean C0-continuous asymmetric exhaust blowdown lobe + scavenging reflection
			var w_lobe: float = lerpf(0.34, 0.24, s_thr)
			var u: float = cyl_phase
			var pulse: float = 0.0
			var blow_gate: float = 0.0
			if u < w_lobe:
				var p: float = u / w_lobe
				var sp: float = sin(PI * p)
				pulse = sp * (1.0 + 0.65 * (0.5 - p))
				blow_gate = sp
			else:
				var q_ph: float = (u - w_lobe) / (1.0 - w_lobe)
				pulse = -(w_lobe / (1.0 - w_lobe)) * sin(PI * q_ph) * (1.0 + 0.30 * (0.5 - q_ph))
			var port_ripple: float = 0.20 * sin(TAU * 2.0 * u) * (1.0 - u)
			var body_sub: float = (
				(0.24 * sin(phi_bank) + 0.14 * sin(phi_crank))
				if is_v8
				else (0.28 * sin(phi_bank) + 0.10 * sin(phi_crank))
			)
			var comb_tex_l: float = pink_l * (0.08 + 0.22 * s_thr) * (0.45 + 0.55 * blow_gate)
			var comb_tex_r: float = pink_r * (0.08 + 0.22 * s_thr) * (0.45 + 0.55 * blow_gate)
			var burble_sig: float = pop_env * (0.75 + 0.45 * pink_l)

			var raw_l: float = (pulse + port_ripple) * cyl_amp + body_sub + comb_tex_l + burble_sig
			var raw_r: float = (pulse * 0.97 + port_ripple * 1.04) * cyl_amp + body_sub * 0.96 + comb_tex_r + burble_sig * 0.92
			var drive_sat: float = 1.35 + 1.45 * s_thr
			var man_l: float = tanh(drive_sat * raw_l)
			var man_r: float = tanh(drive_sat * raw_r)

			# Dual-SVF Muffler (-12 dB/oct Cytomic ZDF LP)
			var v3_ml: float = man_l - muff_l_ic2
			var v1_ml: float = muff_a1 * muff_l_ic1 + muff_a2 * v3_ml
			var v2_ml: float = muff_l_ic2 + muff_a2 * muff_l_ic1 + muff_a3 * v3_ml
			muff_l_ic1 = 2.0 * v1_ml - muff_l_ic1
			muff_l_ic2 = 2.0 * v2_ml - muff_l_ic2

			var v3_mr: float = man_r - muff_r_ic2
			var v1_mr: float = muff_a1 * muff_r_ic1 + muff_a2 * v3_mr
			var v2_mr: float = muff_r_ic2 + muff_a2 * muff_r_ic1 + muff_a3 * v3_mr
			muff_r_ic1 = 2.0 * v1_mr - muff_r_ic1
			muff_r_ic2 = 2.0 * v2_mr - muff_r_ic2

			# Hollow Steel Tailpipe Formant (Cytomic ZDF BP)
			var v3_pl: float = man_l - pipe_l_ic2
			var v1_pl: float = pipe_a1_l * pipe_l_ic1 + pipe_a2_l * v3_pl
			var v2_pl: float = pipe_l_ic2 + pipe_a2_l * pipe_l_ic1 + pipe_a3_l * v3_pl
			pipe_l_ic1 = 2.0 * v1_pl - pipe_l_ic1
			pipe_l_ic2 = 2.0 * v2_pl - pipe_l_ic2

			var v3_pr: float = man_r - pipe_r_ic2
			var v1_pr: float = pipe_a1_r * pipe_r_ic1 + pipe_a2_r * v3_pr
			var v2_pr: float = pipe_r_ic2 + pipe_a2_r * pipe_r_ic1 + pipe_a3_r * v3_pr
			pipe_r_ic1 = 2.0 * v1_pr - pipe_r_ic1
			pipe_r_ic2 = 2.0 * v2_pr - pipe_r_ic2

			# Subtle grounded ICE tire roll
			var ice_roll_env: float = clampf(s_spd / 16.0, 0.0, 1.0)
			var v3_tl: float = (pink_l * ice_roll_env) - tire_l_ic2
			var v1_tl: float = tire_a1_l * tire_l_ic1 + tire_a2_l * v3_tl
			var v2_tl: float = tire_l_ic2 + tire_a2_l * tire_l_ic1 + tire_a3_l * v3_tl
			tire_l_ic1 = 2.0 * v1_tl - tire_l_ic1
			tire_l_ic2 = 2.0 * v2_tl - tire_l_ic2

			var v3_tr: float = (pink_r * ice_roll_env) - tire_r_ic2
			var v1_tr: float = tire_a1_r * tire_r_ic1 + tire_a2_r * v3_tr
			var v2_tr: float = tire_r_ic2 + tire_a2_r * tire_r_ic1 + tire_a3_r * v3_tr
			tire_r_ic1 = 2.0 * v1_tr - tire_r_ic1
			tire_r_ic2 = 2.0 * v2_tr - tire_r_ic2

			var ice_gain: float = 0.42 if is_v8 else 0.41
			eng_l = (v2_ml * 0.78 + (pipe_k * v1_pl) * 0.42) * ice_gain + v2_tl * 0.11
			eng_r = (v2_mr * 0.78 + (pipe_k * v1_pr) * 0.42) * ice_gain + v2_tr * 0.11

			# Cushioned pink-noise intake spool on utility_twin ONLY (zero pure sine whistle!)
			if is_twin:
				var spool_env: float = clampf(s_thr * rpm_01, 0.0, 1.0)
				var v3_sl: float = (pink_l * spool_env) - spool_l_ic2
				var v1_sl: float = spool_a1 * spool_l_ic1 + spool_a2 * v3_sl
				var v2_sl: float = spool_l_ic2 + spool_a2 * spool_l_ic1 + spool_a3 * v3_sl
				spool_l_ic1 = 2.0 * v1_sl - spool_l_ic1
				spool_l_ic2 = 2.0 * v2_sl - spool_l_ic2

				var v3_sr: float = (pink_r * spool_env) - spool_r_ic2
				var v1_sr: float = spool_a1 * spool_r_ic1 + spool_a2 * v3_sr
				var v2_sr: float = spool_r_ic2 + spool_a2 * spool_r_ic1 + spool_a3 * v3_sr
				spool_r_ic1 = 2.0 * v1_sr - spool_r_ic1
				spool_r_ic2 = 2.0 * v2_sr - spool_r_ic2

				spool_silk_l += a_silk_1650 * ((spool_k * v1_sl) - spool_silk_l)
				spool_silk_r += a_silk_1650 * ((spool_k * v1_sr) - spool_silk_r)
				eng_l += spool_silk_l * 0.14 * spool_env
				eng_r += spool_silk_r * 0.14 * spool_env

			if is_live:
				var live_ice_scale: float = clampf(0.32 + 0.68 * maxf(s_thr, s_spd / 16.0), 0.32, 1.0)
				eng_l *= live_ice_scale
				eng_r *= live_ice_scale
		else:
			# Modern Quiet EV (pursuit_ev & scooter_ev):
			# Primary (~88% moving energy): stereo wet-asphalt tire cavity roar + silk-damped pavement whoosh
			# Secondary (-19 dB below tire roll): warm <= 650 Hz low-passed inverter hum + 62 Hz standby sub-hum
			var ev_drive: float = (
				clampf(0.55 * (s_spd / 26.0) + 0.45 * rpm_clamped, 0.0, 1.2)
				if is_live
				else rpm_clamped
			)
			var move_env: float = (
				clampf(s_spd / 15.0 + 0.10 * s_thr * rpm_01, 0.0, 1.0)
				if is_live
				else clampf(
					maxf(s_spd / 16.0, (s_rpm - 0.16) / 0.50) * clampf((s_rpm - 0.08) / 0.18, 0.0, 1.0),
					0.0,
					1.0
				)
			)

			# Stereo tire cavity ZDF LP SVF
			var v3_tl: float = pink_l - tire_l_ic2
			var v1_tl: float = tire_a1_l * tire_l_ic1 + tire_a2_l * v3_tl
			var v2_tl: float = tire_l_ic2 + tire_a2_l * tire_l_ic1 + tire_a3_l * v3_tl
			tire_l_ic1 = 2.0 * v1_tl - tire_l_ic1
			tire_l_ic2 = 2.0 * v2_tl - tire_l_ic2

			var v3_tr: float = pink_r - tire_r_ic2
			var v1_tr: float = tire_a1_r * tire_r_ic1 + tire_a2_r * v3_tr
			var v2_tr: float = tire_r_ic2 + tire_a2_r * tire_r_ic1 + tire_a3_r * v3_tr
			tire_r_ic1 = 2.0 * v1_tr - tire_r_ic1
			tire_r_ic2 = 2.0 * v2_tr - tire_r_ic2

			# Silk-damped pavement/wind whoosh ZDF BP SVF -> 1750 Hz 1-pole silk damper
			var v3_wl: float = pink_l - whoosh_l_ic2
			var v1_wl: float = whoosh_a1_l * whoosh_l_ic1 + whoosh_a2_l * v3_wl
			var v2_wl: float = whoosh_l_ic2 + whoosh_a2_l * whoosh_l_ic1 + whoosh_a3_l * v3_wl
			whoosh_l_ic1 = 2.0 * v1_wl - whoosh_l_ic1
			whoosh_l_ic2 = 2.0 * v2_wl - whoosh_l_ic2

			var v3_wr: float = pink_r - whoosh_r_ic2
			var v1_wr: float = whoosh_a1_r * whoosh_r_ic1 + whoosh_a2_r * v3_wr
			var v2_wr: float = whoosh_r_ic2 + whoosh_a2_r * whoosh_r_ic1 + whoosh_a3_r * v3_wr
			whoosh_r_ic1 = 2.0 * v1_wr - whoosh_r_ic1
			whoosh_r_ic2 = 2.0 * v2_wr - whoosh_r_ic2

			whoosh_silk_l += a_silk_1750 * ((whoosh_k * v1_wl) - whoosh_silk_l)
			whoosh_silk_r += a_silk_1750 * ((whoosh_k * v1_wr) - whoosh_silk_r)
			whoosh_silk2_l += a_silk_1750 * (whoosh_silk_l - whoosh_silk2_l)
			whoosh_silk2_r += a_silk_1750 * (whoosh_silk_r - whoosh_silk2_r)

			var drv_01: float = clampf(ev_drive, 0.0, 1.0)
			var roar_w: float = 0.78 - 0.16 * drv_01
			var whoosh_w: float = 0.56 + 0.72 * drv_01
			var tire_gain: float = 1.76 if is_pursuit_ev else 1.54
			var tire_layer_l: float = (v2_tl * roar_w + whoosh_silk2_l * whoosh_w) * tire_gain * move_env
			var tire_layer_r: float = (v2_tr * roar_w + whoosh_silk2_r * whoosh_w) * tire_gain * move_env

			# Secondary Layer (-18..-20 dB below tire roll): <= 650 Hz low-passed warm inverter hum + 62 Hz sub-hum
			var f_inv: float = lerpf(95.0, 440.0, ev_drive) if is_pursuit_ev else lerpf(110.0, 460.0, ev_drive)
			phi_inv = fmod(phi_inv + TAU * f_inv * INV_SR, TAU)
			phi_sub = fmod(phi_sub + TAU * 62.0 * INV_SR, TAU)

			var inv_raw_l: float = 0.78 * sin(phi_inv) + 0.22 * sin(2.0 * phi_inv)
			var inv_raw_r: float = 0.78 * sin(phi_inv + 0.20) + 0.22 * sin(2.0 * phi_inv + 0.35)

			var v3_il: float = inv_raw_l - inv_l_ic2
			var v1_il: float = inv_a1 * inv_l_ic1 + inv_a2 * v3_il
			var v2_il: float = inv_l_ic2 + inv_a2 * inv_l_ic1 + inv_a3 * v3_il
			inv_l_ic1 = 2.0 * v1_il - inv_l_ic1
			inv_l_ic2 = 2.0 * v2_il - inv_l_ic2

			var v3_ir: float = inv_raw_r - inv_r_ic2
			var v1_ir: float = inv_a1 * inv_r_ic1 + inv_a2 * v3_ir
			var v2_ir: float = inv_r_ic2 + inv_a2 * inv_r_ic1 + inv_a3 * v3_ir
			inv_r_ic1 = 2.0 * v1_ir - inv_r_ic1
			inv_r_ic2 = 2.0 * v2_ir - inv_r_ic2

			var sub_amp: float = (0.035 if is_live else 0.075) * (1.0 - 0.78 * move_env)
			var inv_amp: float = 0.034 * (1.0 - 0.18 * move_env)
			var sub_sig: float = sin(phi_sub) * sub_amp

			eng_l = tire_layer_l + v2_il * inv_amp + sub_sig
			eng_r = tire_layer_r + v2_ir * inv_amp + sub_sig

		# Smooth horn ducking & live master gain envelope
		var eng_duck: float = lerpf(1.0, 0.25, s_horn) * s_gain
		var sl: float = eng_l * eng_duck
		var sr: float = eng_r * eng_duck

		# Stick-Slip Tire Scrub (never hard-zero states; decay naturally via skid_env)
		var skid_active: bool = (
			skid_env > 0.0
			or absf(skid1_l_ic1) > 1e-15
			or absf(skid1_l_ic2) > 1e-15
			or absf(skid2_l_ic1) > 1e-15
			or absf(skid1_r_ic1) > 1e-15
		)
		if skid_active:
			var in_sk_l: float = pink_l * skid_env
			var v3_s1l: float = in_sk_l - skid1_l_ic2
			var v1_s1l: float = sk1_a1_l * skid1_l_ic1 + sk1_a2_l * v3_s1l
			var v2_s1l: float = skid1_l_ic2 + sk1_a2_l * skid1_l_ic1 + sk1_a3_l * v3_s1l
			skid1_l_ic1 = 2.0 * v1_s1l - skid1_l_ic1
			skid1_l_ic2 = 2.0 * v2_s1l - skid1_l_ic2

			var v3_s2l: float = in_sk_l - skid2_l_ic2
			var v1_s2l: float = sk2_a1_l * skid2_l_ic1 + sk2_a2_l * v3_s2l
			var v2_s2l: float = skid2_l_ic2 + sk2_a2_l * skid2_l_ic1 + sk2_a3_l * v3_s2l
			skid2_l_ic1 = 2.0 * v1_s2l - skid2_l_ic1
			skid2_l_ic2 = 2.0 * v2_s2l - skid2_l_ic2

			var in_sk_r: float = pink_r * skid_env
			var v3_s1r: float = in_sk_r - skid1_r_ic2
			var v1_s1r: float = sk1_a1_r * skid1_r_ic1 + sk1_a2_r * v3_s1r
			var v2_s1r: float = skid1_r_ic2 + sk1_a2_r * skid1_r_ic1 + sk1_a3_r * v3_s1r
			skid1_r_ic1 = 2.0 * v1_s1r - skid1_r_ic1
			skid1_r_ic2 = 2.0 * v2_s1r - skid1_r_ic2

			var v3_s2r: float = in_sk_r - skid2_r_ic2
			var v1_s2r: float = sk2_a1_r * skid2_r_ic1 + sk2_a2_r * v3_s2r
			var v2_s2r: float = skid2_r_ic2 + sk2_a2_r * skid2_r_ic1 + sk2_a3_r * v3_s2r
			skid2_r_ic1 = 2.0 * v1_s2r - skid2_r_ic1
			skid2_r_ic2 = 2.0 * v2_s2r - skid2_r_ic2

			var spd_skid_gain: float = clampf(s_spd / 10.0, 0.25, 1.0)
			var am_sk_l: float = clampf(0.70 + 0.36 * slip_mod_l, 0.25, 1.15)
			var am_sk_r: float = clampf(0.70 + 0.36 * slip_mod_r, 0.25, 1.15)
			skid_silk_l += a_silk_2300 * ((skid_k * v1_s1l * 0.76 + skid_k * v1_s2l * 0.56) - skid_silk_l)
			skid_silk_r += a_silk_2300 * ((skid_k * v1_s1r * 0.76 + skid_k * v1_s2r * 0.56) - skid_silk_r)
			sl += skid_silk_l * am_sk_l * spd_skid_gain * 3.5 * s_gain
			sr += skid_silk_r * am_sk_r * spd_skid_gain * 3.5 * s_gain

		# Smooth Horn Envelope & Warm Low-Passed Horn Synthesis
		var horn_ringing: bool = (
			s_horn > 1e-5
			or absf(horn_l_ic1) > 1e-15
			or absf(horn_l_ic2) > 1e-15
			or absf(horn_r_ic1) > 1e-15
		)
		if horn_ringing:
			var hl_in: float = 0.0
			var hr_in: float = 0.0
			if s_horn > 1e-5:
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

					hl_in = ((c0 * 0.28 + c1 * 0.24 + c2 * 0.28 + c3 * 0.22) * 1.12 + pink_l * 0.025) * s_horn
					hr_in = ((c0 * 0.23 + c1 * 0.29 + c2 * 0.22 + c3 * 0.29) * 1.12 + pink_r * 0.025) * s_horn
				elif is_scooter_ev:
					phi_h0 = fmod(phi_h0 + TAU * 659.25 * INV_SR, TAU)
					phi_h1 = fmod(phi_h1 + TAU * 987.77 * INV_SR, TAU)
					phi_d0 = fmod(phi_d0 + TAU * 660.40 * INV_SR, TAU)
					var bell_l: float = 0.60 * sin(phi_h0) + 0.14 * sin(2.0 * phi_h0) + 0.28 * sin(phi_h1)
					var bell_r: float = 0.60 * sin(phi_d0) + 0.14 * sin(2.0 * phi_d0) + 0.28 * sin(phi_h1 + 0.25)
					hl_in = bell_l * 0.72 * s_horn
					hr_in = bell_r * 0.72 * s_horn
				else:
					phi_h0 = fmod(phi_h0 + TAU * 415.3 * INV_SR, TAU)
					phi_h1 = fmod(phi_h1 + TAU * 519.1 * INV_SR, TAU)
					phi_d0 = fmod(phi_d0 + TAU * 415.8 * INV_SR, TAU)
					phi_d1 = fmod(phi_d1 + TAU * 518.6 * INV_SR, TAU)
					hl_in = (_brass_tone(phi_h0) * 0.54 + _brass_tone(phi_h1) * 0.46) * 0.78 * s_horn
					hr_in = (_brass_tone(phi_d0) * 0.50 + _brass_tone(phi_d1) * 0.50) * 0.78 * s_horn

			var v3_hl: float = hl_in - horn_l_ic2
			var v1_hl: float = horn_a1 * horn_l_ic1 + horn_a2 * v3_hl
			var v2_hl: float = horn_l_ic2 + horn_a2 * horn_l_ic1 + horn_a3 * v3_hl
			horn_l_ic1 = 2.0 * v1_hl - horn_l_ic1
			horn_l_ic2 = 2.0 * v2_hl - horn_l_ic2

			var v3_hr: float = hr_in - horn_r_ic2
			var v1_hr: float = horn_a1 * horn_r_ic1 + horn_a2 * v3_hr
			var v2_hr: float = horn_r_ic2 + horn_a2 * horn_r_ic1 + horn_a3 * v3_hr
			horn_r_ic1 = 2.0 * v1_hr - horn_r_ic1
			horn_r_ic2 = 2.0 * v2_hr - horn_r_ic2

			var horn_post_gain: float = 0.80 if use_train else 0.72
			sl += tanh(v2_hl * 1.18) * horn_post_gain * s_gain
			sr += tanh(v2_hr * 1.18) * horn_post_gain * s_gain

		# Master DC blocker
		var dcl: float = sl - dc_x1_l + 0.995 * dc_y1_l
		var dcr: float = sr - dc_x1_r + 0.995 * dc_y1_r
		dc_x1_l = sl
		dc_y1_l = dcl
		dc_x1_r = sr
		dc_y1_r = dcr

		if step_i >= 0:
			var env: float = 1.0
			if not is_live:
				if step_i < fade_in:
					env *= float(step_i + 1) / float(fade_in)
				if step_i >= n - fade_out:
					env *= float(n - 1 - step_i) / float(fade_out)
			var fl: float = clampf(tanh(dcl * 1.06) * 0.92 * env, -0.96, 0.96)
			var fr: float = clampf(tanh(dcr * 1.06) * 0.92 * env, -0.96, 0.96)
			out[step_i] = Vector2(fl if is_finite(fl) else 0.0, fr if is_finite(fr) else 0.0)

	# Denormal flush (< 1e-18) & write back persistent state
	st.rng_l = rng_l
	st.rng_r = rng_r
	st.pk_l0 = 0.0 if absf(pk_l0) < 1e-18 else pk_l0
	st.pk_l1 = 0.0 if absf(pk_l1) < 1e-18 else pk_l1
	st.pk_l2 = 0.0 if absf(pk_l2) < 1e-18 else pk_l2
	st.pk_l3 = 0.0 if absf(pk_l3) < 1e-18 else pk_l3
	st.pk_l4 = 0.0 if absf(pk_l4) < 1e-18 else pk_l4
	st.pk_l5 = 0.0 if absf(pk_l5) < 1e-18 else pk_l5
	st.pk_l6 = 0.0 if absf(pk_l6) < 1e-18 else pk_l6
	st.pk_r0 = 0.0 if absf(pk_r0) < 1e-18 else pk_r0
	st.pk_r1 = 0.0 if absf(pk_r1) < 1e-18 else pk_r1
	st.pk_r2 = 0.0 if absf(pk_r2) < 1e-18 else pk_r2
	st.pk_r3 = 0.0 if absf(pk_r3) < 1e-18 else pk_r3
	st.pk_r4 = 0.0 if absf(pk_r4) < 1e-18 else pk_r4
	st.pk_r5 = 0.0 if absf(pk_r5) < 1e-18 else pk_r5
	st.pk_r6 = 0.0 if absf(pk_r6) < 1e-18 else pk_r6

	st.cyl_phase = cyl_phase
	st.cyl_idx = cyl_idx
	st.cyl_amp = cyl_amp
	st.pop_env = 0.0 if absf(pop_env) < 1e-18 else pop_env
	st.phi_bank = phi_bank
	st.phi_crank = phi_crank

	st.muff_l_ic1 = 0.0 if absf(muff_l_ic1) < 1e-18 else muff_l_ic1
	st.muff_l_ic2 = 0.0 if absf(muff_l_ic2) < 1e-18 else muff_l_ic2
	st.muff_r_ic1 = 0.0 if absf(muff_r_ic1) < 1e-18 else muff_r_ic1
	st.muff_r_ic2 = 0.0 if absf(muff_r_ic2) < 1e-18 else muff_r_ic2
	st.pipe_l_ic1 = 0.0 if absf(pipe_l_ic1) < 1e-18 else pipe_l_ic1
	st.pipe_l_ic2 = 0.0 if absf(pipe_l_ic2) < 1e-18 else pipe_l_ic2
	st.pipe_r_ic1 = 0.0 if absf(pipe_r_ic1) < 1e-18 else pipe_r_ic1
	st.pipe_r_ic2 = 0.0 if absf(pipe_r_ic2) < 1e-18 else pipe_r_ic2

	st.spool_l_ic1 = 0.0 if absf(spool_l_ic1) < 1e-18 else spool_l_ic1
	st.spool_l_ic2 = 0.0 if absf(spool_l_ic2) < 1e-18 else spool_l_ic2
	st.spool_r_ic1 = 0.0 if absf(spool_r_ic1) < 1e-18 else spool_r_ic1
	st.spool_r_ic2 = 0.0 if absf(spool_r_ic2) < 1e-18 else spool_r_ic2
	st.spool_silk_l = 0.0 if absf(spool_silk_l) < 1e-18 else spool_silk_l
	st.spool_silk_r = 0.0 if absf(spool_silk_r) < 1e-18 else spool_silk_r

	st.tire_l_ic1 = 0.0 if absf(tire_l_ic1) < 1e-18 else tire_l_ic1
	st.tire_l_ic2 = 0.0 if absf(tire_l_ic2) < 1e-18 else tire_l_ic2
	st.tire_r_ic1 = 0.0 if absf(tire_r_ic1) < 1e-18 else tire_r_ic1
	st.tire_r_ic2 = 0.0 if absf(tire_r_ic2) < 1e-18 else tire_r_ic2
	st.whoosh_l_ic1 = 0.0 if absf(whoosh_l_ic1) < 1e-18 else whoosh_l_ic1
	st.whoosh_l_ic2 = 0.0 if absf(whoosh_l_ic2) < 1e-18 else whoosh_l_ic2
	st.whoosh_r_ic1 = 0.0 if absf(whoosh_r_ic1) < 1e-18 else whoosh_r_ic1
	st.whoosh_r_ic2 = 0.0 if absf(whoosh_r_ic2) < 1e-18 else whoosh_r_ic2
	st.whoosh_silk_l = 0.0 if absf(whoosh_silk_l) < 1e-18 else whoosh_silk_l
	st.whoosh_silk_r = 0.0 if absf(whoosh_silk_r) < 1e-18 else whoosh_silk_r
	st.whoosh_silk2_l = 0.0 if absf(whoosh_silk2_l) < 1e-18 else whoosh_silk2_l
	st.whoosh_silk2_r = 0.0 if absf(whoosh_silk2_r) < 1e-18 else whoosh_silk2_r

	st.phi_inv = phi_inv
	st.phi_sub = phi_sub
	st.inv_l_ic1 = 0.0 if absf(inv_l_ic1) < 1e-18 else inv_l_ic1
	st.inv_l_ic2 = 0.0 if absf(inv_l_ic2) < 1e-18 else inv_l_ic2
	st.inv_r_ic1 = 0.0 if absf(inv_r_ic1) < 1e-18 else inv_r_ic1
	st.inv_r_ic2 = 0.0 if absf(inv_r_ic2) < 1e-18 else inv_r_ic2

	st.slip_lp_l = 0.0 if absf(slip_lp_l) < 1e-18 else slip_lp_l
	st.slip_lp_r = 0.0 if absf(slip_lp_r) < 1e-18 else slip_lp_r
	st.skid1_l_ic1 = 0.0 if absf(skid1_l_ic1) < 1e-18 else skid1_l_ic1
	st.skid1_l_ic2 = 0.0 if absf(skid1_l_ic2) < 1e-18 else skid1_l_ic2
	st.skid2_l_ic1 = 0.0 if absf(skid2_l_ic1) < 1e-18 else skid2_l_ic1
	st.skid2_l_ic2 = 0.0 if absf(skid2_l_ic2) < 1e-18 else skid2_l_ic2
	st.skid1_r_ic1 = 0.0 if absf(skid1_r_ic1) < 1e-18 else skid1_r_ic1
	st.skid1_r_ic2 = 0.0 if absf(skid1_r_ic2) < 1e-18 else skid1_r_ic2
	st.skid2_r_ic1 = 0.0 if absf(skid2_r_ic1) < 1e-18 else skid2_r_ic1
	st.skid2_r_ic2 = 0.0 if absf(skid2_r_ic2) < 1e-18 else skid2_r_ic2
	st.skid_silk_l = 0.0 if absf(skid_silk_l) < 1e-18 else skid_silk_l
	st.skid_silk_r = 0.0 if absf(skid_silk_r) < 1e-18 else skid_silk_r

	st.phi_h0 = phi_h0
	st.phi_h1 = phi_h1
	st.phi_h2 = phi_h2
	st.phi_h3 = phi_h3
	st.phi_d0 = phi_d0
	st.phi_d1 = phi_d1
	st.phi_d2 = phi_d2
	st.phi_d3 = phi_d3
	st.horn_l_ic1 = 0.0 if absf(horn_l_ic1) < 1e-18 else horn_l_ic1
	st.horn_l_ic2 = 0.0 if absf(horn_l_ic2) < 1e-18 else horn_l_ic2
	st.horn_r_ic1 = 0.0 if absf(horn_r_ic1) < 1e-18 else horn_r_ic1
	st.horn_r_ic2 = 0.0 if absf(horn_r_ic2) < 1e-18 else horn_r_ic2

	st.dc_x1_l = 0.0 if absf(dc_x1_l) < 1e-18 else dc_x1_l
	st.dc_y1_l = 0.0 if absf(dc_y1_l) < 1e-18 else dc_y1_l
	st.dc_x1_r = 0.0 if absf(dc_x1_r) < 1e-18 else dc_x1_r
	st.dc_y1_r = 0.0 if absf(dc_y1_r) < 1e-18 else dc_y1_r

	smooth_io[0] = s_rpm
	smooth_io[1] = s_thr
	smooth_io[2] = s_spd
	smooth_io[3] = s_skid
	smooth_io[4] = s_burble
	smooth_io[5] = s_gain
	smooth_io[6] = s_horn

	return out


static func _brass_tone(phase: float) -> float:
	var s: float = sin(phase)
	var c: float = cos(phase)
	var s2: float = 2.0 * s * c
	var s3: float = s * (4.0 * c * c - 1.0)
	var s4: float = 4.0 * s * c * (2.0 * c * c - 1.0)
	return 0.58 * s + 0.25 * s2 + 0.12 * s3 + 0.05 * s4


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
