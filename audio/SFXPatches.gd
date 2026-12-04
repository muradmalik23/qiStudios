class_name SFXPatches
extends RefCounted
## Real-time 44.1 kHz stereo procedural DSP sound-effect synthesizer and WAV baker.
## Generates deterministic PCM buffers (PackedVector2Array) and in-memory 16-bit stereo
## AudioStreamWAV caches for all weapons, combat blasts, BoilerBreaker quickhacks,
## Boilermaker Special B-Major-6 train horn, and campus/HUD feedback cues.

const SAMPLE_RATE: int = 44100
const SAMPLE_RATE_F: float = 44100.0
const INV_SR: float = 1.0 / 44100.0
const MAX_FRAME_COUNT: int = 262144

## 13 Core Canonical Patch IDs (weapons, combat, cyberdeck, locomotion, train horn).
const CORE_PATCH_IDS: Array[StringName] = [
	&"coil_nailer_2k1",
	&"cryo_scatter_12",
	&"zucrow_carbine",
	&"lorentz_railgun",
	&"emp_blast",
	&"thermite_blast",
	&"hack_execute",
	&"hack_visor",
	&"hack_error",
	&"footstep",
	&"weakpoint_crit",
	&"enemy_death",
	&"train_horn",
]

## Rich campus, vehicle, mission, and HUD cue patches.
const CAMPUS_HUD_PATCH_IDS: Array[StringName] = [
	&"sfx_brightspace_chime",
	&"sfx_carillon_curse",
	&"sfx_carillon_bell",
	&"sfx_heat_escalate",
	&"sfx_vehicle_enter",
	&"sfx_vehicle_exit",
	&"sfx_weapon_switch",
	&"sfx_quickhack_select",
	&"sfx_mission_start",
	&"sfx_mission_complete",
	&"sfx_audio_log",
	&"sfx_player_damaged",
	&"sfx_player_damaged_emp",
	&"sfx_ui_click",
	&"sfx_siren_wail",
	&"sfx_callbox_wipe",
	&"sfx_pete_stomp",
]

const PATCH_ALIASES: Dictionary = {
	# Weapons (Schemas.gd sfx_patch_id + shorthand aliases)
	&"coil_nailer_2k1": &"coil_nailer_2k1",
	&"sfx_coil_nailer": &"coil_nailer_2k1",
	&"coil_nailer": &"coil_nailer_2k1",
	&"nailer": &"coil_nailer_2k1",
	&"gunshot": &"coil_nailer_2k1",
	&"sfx": &"coil_nailer_2k1",
	&"cryo_scatter_12": &"cryo_scatter_12",
	&"sfx_cryo_scatter": &"cryo_scatter_12",
	&"cryo_scatter": &"cryo_scatter_12",
	&"shotgun": &"cryo_scatter_12",
	&"zucrow_carbine": &"zucrow_carbine",
	&"sfx_zucrow_carbine": &"zucrow_carbine",
	&"zucrow": &"zucrow_carbine",
	&"plasma": &"zucrow_carbine",
	&"sfx_plasma_bolt": &"zucrow_carbine",
	&"lorentz_railgun": &"lorentz_railgun",
	&"sfx_lorentz_railgun": &"lorentz_railgun",
	&"railgun": &"lorentz_railgun",
	&"sfx_railgun_charge": &"lorentz_railgun",
	# Combat & blasts
	&"emp_blast": &"emp_blast",
	&"sfx_emp_blast": &"emp_blast",
	&"sfx_emp_detonation": &"emp_blast",
	&"grenade_emp": &"emp_blast",
	&"emp": &"emp_blast",
	&"thermite_blast": &"thermite_blast",
	&"sfx_thermite_blast": &"thermite_blast",
	&"sfx_explosion": &"thermite_blast",
	&"grenade_thermite": &"thermite_blast",
	&"explosion": &"thermite_blast",
	# Cyberdeck & quickhacks
	&"hack_execute": &"hack_execute",
	&"sfx_hack_execute": &"hack_execute",
	&"sfx_hack_short_circuit": &"hack_execute",
	&"sfx_hack_optic_blind": &"hack_execute",
	&"sfx_hack_iff_frenzy": &"hack_execute",
	&"sfx_hack_can_hijack": &"hack_execute",
	&"hack_short_circuit": &"hack_execute",
	&"hack_optic_blind": &"hack_execute",
	&"hack_iff_frenzy": &"hack_execute",
	&"hack_can_hijack": &"hack_execute",
	&"hack_visor": &"hack_visor",
	&"sfx_hack_visor": &"hack_visor",
	&"sfx_hack_visor_on": &"hack_visor",
	&"sfx_hack_visor_off": &"hack_visor",
	&"visor_toggle": &"hack_visor",
	&"hack_error": &"hack_error",
	&"sfx_hack_error": &"hack_error",
	&"ui_error": &"hack_error",
	&"empty_click": &"hack_error",
	# Locomotion, crit, enemy death, train horn
	&"footstep": &"footstep",
	&"sfx_footstep": &"footstep",
	&"step": &"footstep",
	&"weakpoint_crit": &"weakpoint_crit",
	&"sfx_weakpoint_crit": &"weakpoint_crit",
	&"crit_hit": &"weakpoint_crit",
	&"shatter": &"weakpoint_crit",
	&"enemy_death": &"enemy_death",
	&"sfx_enemy_death": &"enemy_death",
	&"sfx_enemy_eliminated": &"enemy_death",
	&"bot_destroy": &"enemy_death",
	&"train_horn": &"train_horn",
	&"sfx_train_horn": &"train_horn",
	&"boilermaker_horn": &"train_horn",
	&"horn": &"train_horn",
	# Campus & HUD cues
	&"sfx_brightspace_chime": &"sfx_brightspace_chime",
	&"brightspace_chime": &"sfx_brightspace_chime",
	&"sfx_brightspace_chime_dark": &"sfx_brightspace_chime",
	&"sfx_carillon_curse": &"sfx_carillon_curse",
	&"carillon_curse": &"sfx_carillon_curse",
	&"sfx_carillon_bell": &"sfx_carillon_bell",
	&"carillon_bell": &"sfx_carillon_bell",
	&"sfx_heat_escalate": &"sfx_heat_escalate",
	&"heat_escalate": &"sfx_heat_escalate",
	&"sfx_vehicle_enter": &"sfx_vehicle_enter",
	&"vehicle_enter": &"sfx_vehicle_enter",
	&"sfx_vehicle_exit": &"sfx_vehicle_exit",
	&"vehicle_exit": &"sfx_vehicle_exit",
	&"sfx_weapon_switch": &"sfx_weapon_switch",
	&"weapon_switch": &"sfx_weapon_switch",
	&"sfx_quickhack_select": &"sfx_quickhack_select",
	&"quickhack_select": &"sfx_quickhack_select",
	&"sfx_mission_start": &"sfx_mission_start",
	&"mission_start": &"sfx_mission_start",
	&"sfx_mission_complete": &"sfx_mission_complete",
	&"mission_complete": &"sfx_mission_complete",
	&"sfx_audio_log": &"sfx_audio_log",
	&"audio_log": &"sfx_audio_log",
	&"sfx_player_damaged": &"sfx_player_damaged",
	&"player_damaged": &"sfx_player_damaged",
	&"sfx_player_damaged_emp": &"sfx_player_damaged_emp",
	&"player_damaged_emp": &"sfx_player_damaged_emp",
	&"sfx_ui_click": &"sfx_ui_click",
	&"ui_click": &"sfx_ui_click",
	&"sfx_siren_wail": &"sfx_siren_wail",
	&"siren_wail": &"sfx_siren_wail",
	&"sfx_callbox_wipe": &"sfx_callbox_wipe",
	&"callbox_wipe": &"sfx_callbox_wipe",
	&"sfx_pete_stomp": &"sfx_pete_stomp",
	&"pete_stomp": &"sfx_pete_stomp",
	# Cross-M3 gameplay & vehicle cue aliases (zero fallback pulse)
	&"sfx_weapon_dry_fire": &"hack_error",
	&"sfx_weapon_reload": &"sfx_weapon_switch",
	&"sfx_coil_arc_pin": &"coil_nailer_2k1",
	&"sfx_grenade_throw": &"footstep",
	&"sfx_grenade_thermite": &"thermite_blast",
	&"sfx_player_slide": &"footstep",
	&"sfx_player_jump": &"footstep",
	&"sfx_player_mantle": &"footstep",
	&"sfx_scooter_hop": &"footstep",
	&"sfx_siren_toggle": &"sfx_siren_wail",
	&"sfx_vehicle_horn": &"train_horn",
	&"sfx_cowcatcher_ram": &"thermite_blast",
	&"sfx_vehicle_disabled": &"thermite_blast",
}

const NATURAL_DURATIONS_SEC: Dictionary = {
	&"coil_nailer_2k1": 0.22,
	&"cryo_scatter_12": 0.42,
	&"zucrow_carbine": 0.20,
	&"lorentz_railgun": 0.68,
	&"emp_blast": 0.75,
	&"thermite_blast": 0.85,
	&"hack_execute": 0.28,
	&"hack_visor": 0.18,
	&"hack_error": 0.22,
	&"footstep": 0.11,
	&"weakpoint_crit": 0.30,
	&"enemy_death": 0.55,
	&"train_horn": 1.15,
	&"sfx_brightspace_chime": 0.48,
	&"sfx_carillon_curse": 0.95,
	&"sfx_carillon_bell": 0.90,
	&"sfx_heat_escalate": 0.36,
	&"sfx_vehicle_enter": 0.28,
	&"sfx_vehicle_exit": 0.25,
	&"sfx_weapon_switch": 0.16,
	&"sfx_quickhack_select": 0.12,
	&"sfx_mission_start": 0.65,
	&"sfx_mission_complete": 0.72,
	&"sfx_audio_log": 0.34,
	&"sfx_player_damaged": 0.24,
	&"sfx_player_damaged_emp": 0.32,
	&"sfx_ui_click": 0.08,
	&"sfx_siren_wail": 0.60,
	&"sfx_callbox_wipe": 0.52,
	&"sfx_pete_stomp": 0.58,
}

static var _wav_cache: Dictionary = {}


static func normalize_patch_id(patch_id: StringName) -> StringName:
	if PATCH_ALIASES.has(patch_id):
		return PATCH_ALIASES[patch_id]
	var lowered := StringName(String(patch_id).strip_edges().to_lower())
	if PATCH_ALIASES.has(lowered):
		return PATCH_ALIASES[lowered]
	return &""


static func get_core_patch_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(CORE_PATCH_IDS)
	return out


static func get_all_canonical_patch_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in CORE_PATCH_IDS:
		out.append(id)
	for id: StringName in CAMPUS_HUD_PATCH_IDS:
		out.append(id)
	return out


static func clear_cache() -> void:
	_wav_cache.clear()


static func get_wav_stream(patch_id: StringName) -> AudioStreamWAV:
	var canonical: StringName = normalize_patch_id(patch_id)
	var cache_key: StringName = canonical if canonical != &"" else &"__fallback__"
	if _wav_cache.has(cache_key):
		var cached: Variant = _wav_cache[cache_key]
		if is_instance_valid(cached) and cached is AudioStreamWAV:
			return cached as AudioStreamWAV
	var pcm: PackedVector2Array = generate_patch_pcm(cache_key, -1)
	var wav: AudioStreamWAV = to_wav_stream(pcm, SAMPLE_RATE)
	_wav_cache[cache_key] = wav
	return wav


static func bake_all_wavs() -> Dictionary:
	for patch_id: StringName in get_all_canonical_patch_ids():
		if not _wav_cache.has(patch_id):
			var pcm: PackedVector2Array = generate_patch_pcm(patch_id, -1)
			_wav_cache[patch_id] = to_wav_stream(pcm, SAMPLE_RATE)
	return _wav_cache.duplicate()


static func pcm_to_wav(frames: PackedVector2Array, sample_rate: int = SAMPLE_RATE) -> AudioStreamWAV:
	return to_wav_stream(frames, sample_rate)


static func to_wav_stream(frames: PackedVector2Array, sample_rate: int = SAMPLE_RATE) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = clampi(sample_rate, 8000, 96000)
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED

	var n: int = frames.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 4)
	for i: int in range(n):
		var frame: Vector2 = frames[i]
		var fl: float = frame.x if is_finite(frame.x) else 0.0
		var fr: float = frame.y if is_finite(frame.y) else 0.0
		var l16: int = clampi(int(round(clampf(fl, -1.0, 1.0) * 32767.0)), -32768, 32767)
		var r16: int = clampi(int(round(clampf(fr, -1.0, 1.0) * 32767.0)), -32768, 32767)
		var off: int = i * 4
		bytes.encode_s16(off, l16)
		bytes.encode_s16(off + 2, r16)

	wav.data = bytes
	return wav


static func generate_patch_pcm(patch_id: StringName, frame_count: int = -1) -> PackedVector2Array:
	if frame_count == 0:
		return PackedVector2Array()
	var canonical: StringName = normalize_patch_id(patch_id)
	var n: int = frame_count
	if n < 0:
		var dur: float = float(NATURAL_DURATIONS_SEC.get(canonical, 0.16))
		n = maxi(2048, int(round(dur * SAMPLE_RATE_F)))
	n = clampi(n, 1, MAX_FRAME_COUNT)

	var out := PackedVector2Array()
	out.resize(n)

	var seed_str: String = String(canonical) if canonical != &"" else String(patch_id)
	var seed_val: int = (absi(hash(seed_str)) & 0x3fffffff) | 1
	var attack_samples: int = 16
	var drive: float = 1.15

	match canonical:
		&"coil_nailer_2k1":
			_synth_coil_nailer(out, n, seed_val)
			attack_samples = 10
			drive = 1.35
		&"cryo_scatter_12":
			_synth_cryo_scatter(out, n, seed_val)
			attack_samples = 12
			drive = 1.28
		&"zucrow_carbine":
			_synth_zucrow_carbine(out, n, seed_val)
			attack_samples = 12
			drive = 1.25
		&"lorentz_railgun":
			_synth_lorentz_railgun(out, n, seed_val)
			attack_samples = 18
			drive = 1.32
		&"emp_blast":
			_synth_emp_blast(out, n, seed_val)
			attack_samples = 24
			drive = 1.30
		&"thermite_blast":
			_synth_thermite_blast(out, n, seed_val)
			attack_samples = 18
			drive = 1.40
		&"hack_execute":
			_synth_hack_execute(out, n)
			attack_samples = 24
			drive = 1.10
		&"hack_visor":
			_synth_hack_visor(out, n)
			attack_samples = 32
			drive = 1.05
		&"hack_error":
			_synth_hack_error(out, n)
			attack_samples = 16
			drive = 1.20
		&"footstep":
			_synth_footstep(out, n, seed_val)
			attack_samples = 10
			drive = 1.25
		&"weakpoint_crit":
			_synth_weakpoint_crit(out, n)
			attack_samples = 14
			drive = 1.15
		&"enemy_death":
			_synth_enemy_death(out, n, seed_val)
			attack_samples = 16
			drive = 1.30
		&"train_horn":
			_synth_train_horn(out, n)
			attack_samples = 220
			drive = 1.15
		&"sfx_brightspace_chime":
			_synth_brightspace_chime(out, n)
			attack_samples = 24
			drive = 1.05
		&"sfx_carillon_curse":
			_synth_carillon_curse(out, n, seed_val)
			attack_samples = 20
			drive = 1.35
		&"sfx_carillon_bell":
			_synth_carillon_bell(out, n)
			attack_samples = 20
			drive = 1.10
		&"sfx_heat_escalate":
			_synth_heat_escalate(out, n)
			attack_samples = 28
			drive = 1.20
		&"sfx_vehicle_enter":
			_synth_vehicle_enter(out, n, seed_val)
			attack_samples = 12
			drive = 1.15
		&"sfx_vehicle_exit":
			_synth_vehicle_exit(out, n, seed_val)
			attack_samples = 12
			drive = 1.15
		&"sfx_weapon_switch":
			_synth_weapon_switch(out, n, seed_val)
			attack_samples = 10
			drive = 1.20
		&"sfx_quickhack_select":
			_synth_quickhack_select(out, n)
			attack_samples = 12
			drive = 1.10
		&"sfx_mission_start":
			_synth_mission_start(out, n)
			attack_samples = 64
			drive = 1.12
		&"sfx_mission_complete":
			_synth_mission_complete(out, n)
			attack_samples = 28
			drive = 1.10
		&"sfx_audio_log":
			_synth_audio_log(out, n)
			attack_samples = 18
			drive = 1.10
		&"sfx_player_damaged":
			_synth_player_damaged(out, n, seed_val)
			attack_samples = 10
			drive = 1.35
		&"sfx_player_damaged_emp":
			_synth_player_damaged_emp(out, n, seed_val)
			attack_samples = 12
			drive = 1.30
		&"sfx_ui_click":
			_synth_ui_click(out, n, seed_val)
			attack_samples = 8
			drive = 1.15
		&"sfx_siren_wail":
			_synth_siren_wail(out, n)
			attack_samples = 36
			drive = 1.12
		&"sfx_callbox_wipe":
			_synth_callbox_wipe(out, n)
			attack_samples = 24
			drive = 1.12
		&"sfx_pete_stomp":
			_synth_pete_stomp(out, n, seed_val)
			attack_samples = 12
			drive = 1.40
		_:
			_synth_fallback_pulse(out, n, seed_val)
			attack_samples = 14
			drive = 1.15

	_condition_buffer(out, n, attack_samples, drive)
	return out


static func _condition_buffer(
	buf: PackedVector2Array,
	n: int,
	attack_samples: int,
	drive: float
) -> void:
	if n <= 0:
		return
	var prev_xl: float = 0.0
	var prev_yl: float = 0.0
	var prev_xr: float = 0.0
	var prev_yr: float = 0.0
	var att: int = clampi(attack_samples, 1, maxi(1, n >> 3))
	var rel: int = clampi(mini(128, int(float(n) / 6.0)), 1, maxi(1, n >> 1))
	var rel_start: int = n - rel

	for i: int in range(n):
		var v: Vector2 = buf[i]
		var xl: float = v.x if is_finite(v.x) else 0.0
		var xr: float = v.y if is_finite(v.y) else 0.0

		# 1st-order DC blocker
		var yl: float = xl - prev_xl + 0.995 * prev_yl
		var yr: float = xr - prev_xr + 0.995 * prev_yr
		prev_xl = xl
		prev_yl = yl
		prev_xr = xr
		prev_yr = yr

		# Soft saturation + strict headroom cap (< 1.0)
		var sl: float = tanh(yl * drive) * 0.92
		var sr: float = tanh(yr * drive) * 0.92

		# De-click attack & release fade
		var env: float = 1.0
		if i < att:
			env *= float(i + 1) / float(att)
		if i >= rel_start:
			env *= float(n - 1 - i) / float(rel)
		sl = clampf(sl * env, -0.96, 0.96)
		sr = clampf(sr * env, -0.96, 0.96)
		if not is_finite(sl):
			sl = 0.0
		if not is_finite(sr):
			sr = 0.0
		buf[i] = Vector2(sl, sr)

	if n >= 32:
		var sum_l: float = 0.0
		var sum_r: float = 0.0
		var sum_w: float = 0.0
		for i: int in range(n):
			var w: float = 1.0
			if i < att:
				w *= float(i + 1) / float(att)
			if i >= rel_start:
				w *= float(n - 1 - i) / float(rel)
			sum_l += buf[i].x
			sum_r += buf[i].y
			sum_w += w
		if sum_w > 0.001:
			var mean_l: float = sum_l / float(n)
			var mean_r: float = sum_r / float(n)
			if absf(mean_l) > 0.005 or absf(mean_r) > 0.005:
				var corr_l: float = sum_l / sum_w
				var corr_r: float = sum_r / sum_w
				for i: int in range(n):
					var w: float = 1.0
					if i < att:
						w *= float(i + 1) / float(att)
					if i >= rel_start:
						w *= float(n - 1 - i) / float(rel)
					var cl: float = clampf(buf[i].x - corr_l * w, -0.96, 0.96)
					var cr: float = clampf(buf[i].y - corr_r * w, -0.96, 0.96)
					buf[i] = Vector2(cl, cr)


# ==============================================================================
# Core 13 Canonical Patch Synthesizers
# ==============================================================================

static func _synth_coil_nailer(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi_punch: float = 0.0
	var phi_crack: float = 0.0
	var phi_c: float = 0.0
	var phi_m: float = 0.0
	var bp_lp: float = 0.0
	var bp_hp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white_r: float = float(rng) * (2.0 / 2147483647.0) - 1.0

		var f_punch: float = 58.0 + 132.0 * exp(-t / 0.018)
		phi_punch += TAU * f_punch * INV_SR
		var punch: float = sin(phi_punch) * exp(-t / 0.032) * 0.85

		var f_crack: float = 340.0 + 840.0 * exp(-t / 0.005)
		phi_crack += TAU * f_crack * INV_SR
		var crack: float = sin(phi_crack) * exp(-t / 0.009) * 0.65

		var f_arc: float = 2100.0 * exp(-t / 0.065) + 420.0
		phi_c += TAU * f_arc * INV_SR
		phi_m += TAU * (f_arc * 3.1) * INV_SR
		var fm_idx: float = 3.0 * exp(-t / 0.025)
		var arc: float = sin(phi_c + fm_idx * sin(phi_m)) * exp(-t / 0.045) * 0.55

		bp_lp += 0.42 * (white - bp_lp)
		bp_hp += 0.14 * (bp_lp - bp_hp)
		var click: float = (bp_lp - bp_hp) * exp(-t / 0.014) * 0.90
		var click_r: float = (white_r * 0.55 + (bp_lp - bp_hp) * 0.45) * exp(-t / 0.014) * 0.80

		out[i] = Vector2(punch + crack + arc * 0.9 + click, punch + crack + arc * 1.05 + click_r)


static func _synth_cryo_scatter(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng_l: int = seed_val
	var rng_r: int = (seed_val * 2654435761) & 0x7fffffff
	var phi_boom: float = 0.0
	var lp_l: float = 0.0
	var lp_r: float = 0.0
	var hp_l: float = 0.0
	var hp_r: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng_l = (rng_l * 1664525 + 1013904223) & 0x7fffffff
		var nl: float = float(rng_l) * (2.0 / 2147483647.0) - 1.0
		rng_r = (rng_r * 1664525 + 1013904223) & 0x7fffffff
		var nr: float = float(rng_r) * (2.0 / 2147483647.0) - 1.0

		var f_boom: float = 40.0 + 125.0 * exp(-t / 0.032)
		phi_boom += TAU * f_boom * INV_SR
		var boom: float = sin(phi_boom) * exp(-t / 0.075) * 0.95

		var alpha_lp: float = clampf(0.18 + 0.55 * exp(-t / 0.14), 0.12, 0.78)
		lp_l += alpha_lp * (nl - lp_l)
		lp_r += alpha_lp * (nr - lp_r)
		hp_l += 0.16 * (lp_l - hp_l)
		hp_r += 0.16 * (lp_r - hp_r)
		var hiss_env: float = exp(-t / 0.19) * 0.85
		var hiss_l: float = (lp_l - hp_l) * hiss_env
		var hiss_r: float = (lp_r - hp_r) * hiss_env

		var ice_env: float = exp(-t / 0.11) * 0.34
		var ice_l: float = (sin(TAU * 3180.0 * t) + 0.65 * sin(TAU * 4620.0 * t)) * ice_env
		var ice_r: float = (sin(TAU * 3210.0 * t) + 0.65 * sin(TAU * 6140.0 * t)) * ice_env

		out[i] = Vector2(boom + hiss_l + ice_l, boom + hiss_r + ice_r)


static func _synth_zucrow_carbine(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi_c: float = 0.0
	var phi_m: float = 0.0
	var phi_tap: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var noise: float = float(rng) * (2.0 / 2147483647.0) - 1.0

		var fc: float = 920.0 * exp(-t / 0.085) + 140.0
		var fm: float = 2.41 * fc
		var idx: float = 4.5 * exp(-t / 0.05)
		phi_c += TAU * fc * INV_SR
		phi_m += TAU * fm * INV_SR
		var env: float = exp(-t / 0.11)
		var plasma_l: float = sin(phi_c + idx * sin(phi_m)) * env * 0.85
		var plasma_r: float = sin(phi_c * 1.003 + idx * sin(phi_m + 0.35)) * env * 0.85

		phi_tap += TAU * (880.0 * exp(-t / 0.008) + 160.0) * INV_SR
		var tap: float = (sin(phi_tap) * 0.45 + noise * 0.35) * exp(-t / 0.012)
		out[i] = Vector2(plasma_l + tap, plasma_r + tap)


static func _synth_lorentz_railgun(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi_whine: float = 0.0
	var phi_sub: float = 0.0
	var phi_ring1_l: float = 0.0
	var phi_ring1_r: float = 0.0
	var phi_ring2: float = 0.0
	var boom_time: float = 0.022
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var noise: float = float(rng) * (2.0 / 2147483647.0) - 1.0

		var sl: float = 0.0
		var sr: float = 0.0
		if t < boom_time:
			var u: float = t / boom_time
			var f_w: float = 400.0 + 3800.0 * u * u
			phi_whine += TAU * f_w * INV_SR
			var w_sig: float = (sin(phi_whine) + 0.35 * sin(2.0 * phi_whine)) * (0.28 + 0.52 * u)
			sl = w_sig
			sr = w_sig * 0.96
		else:
			var tb: float = t - boom_time
			var f_sub: float = 30.0 + 115.0 * exp(-tb / 0.14)
			phi_sub += TAU * f_sub * INV_SR
			var sub: float = sin(phi_sub) * exp(-tb / 0.24) * 1.05

			phi_ring1_l += TAU * 1933.0 * INV_SR
			phi_ring1_r += TAU * 1947.0 * INV_SR
			phi_ring2 += TAU * 3110.0 * INV_SR
			var ring_env: float = exp(-tb / 0.22) * 0.42
			var shock: float = noise * exp(-tb / 0.032) * 0.75

			sl = sub + (sin(phi_ring1_l) + 0.55 * sin(phi_ring2)) * ring_env + shock
			sr = sub + (sin(phi_ring1_r) + 0.55 * sin(phi_ring2 + 0.6)) * ring_env - shock * 0.7

		out[i] = Vector2(sl, sr)


static func _synth_emp_blast(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi_sweep: float = 0.0
	var phi_sub: float = 0.0
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0

		var f_sweep: float = 38.0 + 2362.0 * exp(-t / 0.065)
		phi_sweep += TAU * f_sweep * INV_SR
		var ring_mod: float = 0.60 + 0.40 * sin(TAU * 60.0 * t)
		var sweep: float = sin(phi_sweep) * ring_mod * exp(-t / 0.24) * 0.85

		var f_sub: float = 26.0 + 69.0 * exp(-t / 0.08)
		phi_sub += TAU * f_sub * INV_SR
		var sub: float = sin(phi_sub) * exp(-t / 0.34) * 0.78

		lp += 0.28 * (white - lp)
		var arc: float = (white - lp) * ring_mod * exp(-t / 0.16) * 0.65
		out[i] = Vector2(sweep + sub + arc, sweep * 0.94 + sub - arc)


static func _synth_thermite_blast(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi_sub: float = 0.0
	var brown: float = 0.0
	var rumble_lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var spark_u: float = float(rng) / 2147483647.0

		var f_sub: float = 26.0 + 78.0 * exp(-t / 0.09)
		phi_sub += TAU * f_sub * INV_SR
		var sub: float = 0.95 * exp(-t / 0.55) * sin(phi_sub)

		brown = clampf(brown * 0.985 + white * 0.16, -1.5, 1.5)
		var fc_lp: float = 85.0 + 1515.0 * exp(-t / 0.18)
		var a_lp: float = clampf(TAU * fc_lp * INV_SR, 0.01, 0.55)
		rumble_lp += a_lp * (brown - rumble_lp)
		var rumble: float = rumble_lp * exp(-t / 0.42) * 1.15

		var hiss: float = white * exp(-t / 0.22) * 0.42
		var crackle: float = (1.0 if spark_u > 0.985 else 0.0) * white * exp(-t / 0.38) * 0.95
		out[i] = Vector2(sub + rumble + hiss + crackle, sub + rumble * 0.96 - hiss * 0.8 + crackle * 0.7)


static func _synth_hack_execute(out: PackedVector2Array, n: int) -> void:
	var notes: PackedFloat32Array = PackedFloat32Array([587.33, 880.0, 1174.66])
	var phi_c: float = 0.0
	var phi_m: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var step_idx: int = clampi(int(t / 0.022), 0, 2)
		var step_t: float = t - float(step_idx) * 0.022
		var f: float = notes[step_idx]
		phi_c += TAU * f * INV_SR
		phi_m += TAU * (f * 2.0) * INV_SR
		var env: float = exp(-step_t / 0.075) * exp(-t / 0.18)
		var sig: float = sin(phi_c + 1.4 * exp(-step_t / 0.03) * sin(phi_m)) * env * 0.85
		var pan: float = 0.5 + 0.35 * sin(float(step_idx) * 1.8)
		out[i] = Vector2(sig * (1.0 - pan * 0.35), sig * (0.65 + pan * 0.35))


static func _synth_hack_visor(out: PackedVector2Array, n: int) -> void:
	var phi: float = 0.0
	var phi_hi: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var u: float = clampf(t / 0.14, 0.0, 1.0)
		var f: float = lerpf(320.0, 1480.0, u * u)
		phi += TAU * f * INV_SR
		phi_hi += TAU * 2960.0 * INV_SR
		var env: float = exp(-t / 0.095)
		var tri: float = (2.0 / PI) * asin(sin(phi))
		var body: float = (0.65 * sin(phi) + 0.35 * tri) * env * 0.80
		var glass: float = sin(phi_hi) * exp(-t / 0.055) * 0.28
		out[i] = Vector2(body + glass, body * 0.95 - glass * 0.85)


static func _synth_hack_error(out: PackedVector2Array, n: int) -> void:
	var phi1: float = 0.0
	var phi2: float = 0.0
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var gate: float = 0.0
		if t < 0.070:
			gate = 1.0
		elif t >= 0.095 and t < 0.185:
			gate = 0.92
		phi1 += TAU * 311.13 * INV_SR
		phi2 += TAU * 220.0 * INV_SR
		var raw: float = (
			0.55 * (sin(phi1) + 0.33 * sin(3.0 * phi1) + 0.20 * sin(5.0 * phi1))
			+ 0.50 * (sin(phi2) + 0.33 * sin(3.0 * phi2))
		)
		lp += 0.24 * (raw - lp)
		var sig: float = lp * gate * 0.88
		out[i] = Vector2(sig, sig * 0.94)


static func _synth_footstep(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi: float = 0.0
	var lp: float = 0.0
	var hp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0

		var f: float = 52.0 + 73.0 * exp(-t / 0.022)
		phi += TAU * f * INV_SR
		var thud: float = sin(phi) * exp(-t / 0.026) * 0.92

		lp += 0.32 * (white - lp)
		hp += 0.12 * (lp - hp)
		var splash: float = (lp - hp) * exp(-t / 0.032) * 0.65
		out[i] = Vector2(thud + splash, thud + splash * 0.88)


static func _synth_weakpoint_crit(out: PackedVector2Array, n: int) -> void:
	var phi_imp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		phi_imp += TAU * (320.0 * exp(-t / 0.014) + 110.0) * INV_SR
		var imp: float = sin(phi_imp) * exp(-t / 0.022) * 0.60
		var env: float = exp(-t / 0.12)
		var fm: float = 1.6 * exp(-t / 0.04) * sin(TAU * 5280.0 * t)
		var chime_l: float = (sin(TAU * 1760.0 * t + fm) + 0.55 * sin(TAU * 2637.0 * t) + 0.35 * sin(TAU * 3520.0 * t)) * env * 0.55
		var chime_r: float = (sin(TAU * 1766.0 * t + fm) + 0.55 * sin(TAU * 2644.0 * t) + 0.35 * sin(TAU * 3512.0 * t)) * env * 0.55
		out[i] = Vector2(imp + chime_l, imp + chime_r)


static func _synth_enemy_death(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi_servo: float = 0.0
	var phi_pop: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0

		var f_servo: float = 110.0 + 990.0 * exp(-t / 0.15)
		phi_servo += TAU * f_servo * INV_SR
		var servo: float = (sin(phi_servo) + 0.4 * sin(2.0 * phi_servo)) * exp(-t / 0.24) * 0.62

		var f_pop: float = 34.0 + 81.0 * exp(-t / 0.04)
		phi_pop += TAU * f_pop * INV_SR
		var pop: float = sin(phi_pop) * exp(-t / 0.11) * 0.78

		var spark_gate: float = 1.0 if fmod(t * 28.0, 1.0) < 0.25 else 0.12
		var spark: float = white * spark_gate * exp(-t / 0.28) * 0.45
		out[i] = Vector2(servo + pop + spark, servo * 0.92 + pop - spark * 0.8)


static func _synth_train_horn(out: PackedVector2Array, n: int) -> void:
	# Canonical Boilermaker Special 140 dB 4-chime railroad horn (docs/03 §4.1):
	# D#4 = 311.1 Hz, G4 = 392.0 Hz, A#4 = 466.2 Hz, D#5 = 622.3 Hz.
	var f0: float = 311.1
	var f1: float = 392.0
	var f2: float = 466.2
	var f3: float = 622.3
	var p0: float = 0.0
	var p1: float = 0.0
	var p2: float = 0.0
	var p3: float = 0.0
	var d0: float = 0.0
	var d1: float = 0.0
	var d2: float = 0.0
	var d3: float = 0.0
	var lp_l: float = 0.0
	var lp_r: float = 0.0
	var a_lp: float = clampf(TAU * 2400.0 * INV_SR / (1.0 + TAU * 2400.0 * INV_SR), 0.05, 0.60)
	var total_t: float = float(n) * INV_SR

	for i: int in range(n):
		var t: float = float(i) * INV_SR
		p0 += TAU * f0 * INV_SR
		p1 += TAU * f1 * INV_SR
		p2 += TAU * f2 * INV_SR
		p3 += TAU * f3 * INV_SR
		d0 += TAU * (f0 + 0.65) * INV_SR
		d1 += TAU * (f1 - 0.75) * INV_SR
		d2 += TAU * (f2 + 0.85) * INV_SR
		d3 += TAU * (f3 - 0.60) * INV_SR

		var c0: float = _brass_harmonic(p0) * 0.78 + sin(d0) * 0.22
		var c1: float = _brass_harmonic(p1) * 0.78 + sin(d1) * 0.22
		var c2: float = _brass_harmonic(p2) * 0.78 + sin(d2) * 0.22
		var c3: float = _brass_harmonic(p3) * 0.78 + sin(d3) * 0.22

		var raw_l: float = (c0 * 0.32 + c1 * 0.23 + c2 * 0.30 + c3 * 0.20) * 0.92
		var raw_r: float = (c0 * 0.22 + c1 * 0.31 + c2 * 0.21 + c3 * 0.31) * 0.92
		lp_l += a_lp * (raw_l - lp_l)
		lp_r += a_lp * (raw_r - lp_r)

		var onset: float = clampf(t / 0.012, 0.0, 1.0)
		var tail: float = clampf((total_t - t) / 0.09, 0.0, 1.0)
		var env: float = onset * tail
		out[i] = Vector2(lp_l * env, lp_r * env)


static func _brass_harmonic(phase: float) -> float:
	var s: float = sin(phase)
	var c: float = cos(phase)
	var s2: float = 2.0 * s * c
	var s3: float = s * (4.0 * c * c - 1.0)
	var s4: float = 4.0 * s * c * (2.0 * c * c - 1.0)
	return 0.58 * s + 0.25 * s2 + 0.12 * s3 + 0.05 * s4


# ==============================================================================
# Campus, Vehicle, Mission & HUD Patch Synthesizers
# ==============================================================================

static func _synth_brightspace_chime(out: PackedVector2Array, n: int) -> void:
	# Signature 3-note Brightspace PA chime: G4 (392.0) -> B4 (493.88) -> D5 (587.33).
	var notes: PackedFloat32Array = PackedFloat32Array([392.0, 493.88, 587.33])
	var step_sec: float = 0.095 if n > 8192 else 0.015
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var sl: float = 0.0
		var sr: float = 0.0
		for k: int in range(3):
			var dt: float = t - float(k) * step_sec
			if dt >= 0.0:
				var f: float = notes[k]
				var env: float = exp(-dt / 0.16)
				var fm: float = 0.85 * exp(-dt / 0.04) * sin(TAU * f * 3.0 * dt)
				var tone: float = sin(TAU * f * dt + fm) * env * 0.55
				sl += tone * (1.0 - float(k) * 0.12)
				sr += tone * (0.76 + float(k) * 0.12)
		out[i] = Vector2(sl, sr)


static func _synth_carillon_curse(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi_sub: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0

		phi_sub += TAU * (73.42 * exp(-t / 0.60) + 36.71) * INV_SR
		var sub: float = sin(phi_sub) * exp(-t / 0.48) * 0.65
		var bell_env: float = exp(-t / 0.42)
		var fm: float = 2.8 * exp(-t / 0.15) * sin(TAU * 415.30 * t)
		var cl: float = (sin(TAU * 146.83 * t + fm) + 0.62 * sin(TAU * 207.65 * t) + 0.40 * sin(TAU * 311.13 * t)) * bell_env * 0.52
		var cr: float = (sin(TAU * 147.60 * t + fm) + 0.62 * sin(TAU * 208.90 * t) + 0.40 * sin(TAU * 310.10 * t)) * bell_env * 0.52
		var clang: float = white * exp(-t / 0.018) * 0.50
		out[i] = Vector2(sub + cl + clang, sub + cr - clang * 0.8)


static func _synth_carillon_bell(out: PackedVector2Array, n: int) -> void:
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var env: float = exp(-t / 0.45)
		var fm: float = 1.4 * exp(-t / 0.12) * sin(TAU * 587.33 * t)
		var bl: float = (sin(TAU * 293.66 * t + fm) + 0.48 * sin(TAU * 440.0 * t) + 0.30 * sin(TAU * 739.99 * t) + 0.18 * sin(TAU * 1174.66 * t)) * env * 0.58
		var br: float = (sin(TAU * 294.20 * t + fm) + 0.48 * sin(TAU * 439.2 * t) + 0.30 * sin(TAU * 741.10 * t) + 0.18 * sin(TAU * 1172.0 * t)) * env * 0.58
		out[i] = Vector2(bl, br)


static func _synth_heat_escalate(out: PackedVector2Array, n: int) -> void:
	var phi1: float = 0.0
	var phi2: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var u: float = clampf(t / 0.28, 0.0, 1.0)
		var f1: float = lerpf(440.0, 622.25, u)
		var f2: float = lerpf(554.37, 739.99, u)
		phi1 += TAU * f1 * INV_SR
		phi2 += TAU * f2 * INV_SR
		var pulse: float = 0.72 + 0.28 * sin(TAU * 18.0 * t)
		var env: float = exp(-t / 0.22) * pulse
		var s1: float = (sin(phi1) + 0.35 * sin(2.0 * phi1)) * env * 0.55
		var s2: float = (sin(phi2) + 0.35 * sin(2.0 * phi2)) * env * 0.55
		out[i] = Vector2(s1 + s2 * 0.6, s2 + s1 * 0.6)


static func _synth_vehicle_enter(out: PackedVector2Array, n: int, seed_val: int) -> void:
	# Stage 1 (0..22 ms): crisp metallic exterior door handle/latch click (bandpassed noise + damped pawl/pin, LP < 2.2 kHz).
	# Stage 2 (24 ms+, or 8 ms+ on short preview buffers): heavy 62 -> 36 Hz cabin closure thud + damped panel + weatherstrip seal.
	var rng_l: int = seed_val
	var rng_r: int = (seed_val * 2654435761) & 0x7fffffff
	var t_thud: float = 0.024 if n > 2400 else 0.008
	var t_detent: float = 0.009 if n > 2400 else 0.003

	var phi_pawl: float = 0.0
	var phi_pin: float = 0.0
	var phi_det: float = 0.0
	var bp_lp1800: float = 0.0
	var bp_lp700: float = 0.0
	var latch_lp_l: float = 0.0
	var latch_lp_r: float = 0.0

	var phi_thud: float = 0.0
	var phi_body_l: float = 0.0
	var phi_body_r: float = 0.0
	var body_lp_l: float = 0.0
	var body_lp_r: float = 0.0
	var seal_lp_l: float = 0.0
	var seal_lp_r: float = 0.0

	var a_lp1800: float = clampf(TAU * 1800.0 * INV_SR / (1.0 + TAU * 1800.0 * INV_SR), 0.02, 0.45)
	var a_lp700: float = clampf(TAU * 700.0 * INV_SR / (1.0 + TAU * 700.0 * INV_SR), 0.01, 0.30)
	var a_latch_lp: float = clampf(TAU * 2150.0 * INV_SR / (1.0 + TAU * 2150.0 * INV_SR), 0.05, 0.45)
	var a_body_lp: float = clampf(TAU * 420.0 * INV_SR / (1.0 + TAU * 420.0 * INV_SR), 0.01, 0.25)
	var a_seal_lp: float = clampf(TAU * 240.0 * INV_SR / (1.0 + TAU * 240.0 * INV_SR), 0.005, 0.15)

	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng_l = (rng_l * 1664525 + 1013904223) & 0x7fffffff
		var nl: float = float(rng_l) * (2.0 / 2147483647.0) - 1.0
		rng_r = (rng_r * 1664525 + 1013904223) & 0x7fffffff
		var nr: float = float(rng_r) * (2.0 / 2147483647.0) - 1.0

		bp_lp1800 += a_lp1800 * (nl - bp_lp1800)
		bp_lp700 += a_lp700 * (nl - bp_lp700)
		var bp_burst: float = (bp_lp1800 - bp_lp700) * exp(-t / 0.006) * 0.95

		var f_pawl: float = 240.0 + 150.0 * exp(-t / 0.0045)
		phi_pawl += TAU * f_pawl * INV_SR
		phi_pin += TAU * 1120.0 * INV_SR
		var pawl_snap: float = sin(phi_pawl) * exp(-t / 0.0072) * 0.52
		var pin_snap: float = sin(phi_pin) * exp(-t / 0.0050) * 0.22

		var det_snap: float = 0.0
		if t >= t_detent:
			var td: float = t - t_detent
			phi_det += TAU * (260.0 + 110.0 * exp(-td / 0.0035)) * INV_SR
			det_snap = (sin(phi_det) * 0.30 + (bp_lp1800 - bp_lp700) * 0.45) * exp(-td / 0.0042)

		var latch_raw_l: float = bp_burst + pawl_snap + pin_snap + det_snap
		var latch_raw_r: float = bp_burst * 0.86 + pawl_snap * 0.92 - pin_snap * 0.65 + det_snap * 0.90
		latch_lp_l += a_latch_lp * (latch_raw_l - latch_lp_l)
		latch_lp_r += a_latch_lp * (latch_raw_r - latch_lp_r)

		var sl: float = latch_lp_l
		var sr: float = latch_lp_r

		if t >= t_thud:
			var dt: float = t - t_thud
			var onset: float = 0.5 - 0.5 * cos(PI * clampf(dt / 0.0024, 0.0, 1.0))

			var f_thud: float = 36.0 + 26.0 * exp(-dt / 0.042)
			phi_thud += TAU * f_thud * INV_SR
			var thud: float = sin(phi_thud) * exp(-dt / 0.085) * 0.88 * onset

			var f_body: float = 112.0 + 48.0 * exp(-dt / 0.022)
			phi_body_l += TAU * f_body * INV_SR
			phi_body_r += TAU * (f_body * 1.008) * INV_SR
			var body_raw_l: float = (sin(phi_body_l) + 0.20 * sin(2.0 * phi_body_l)) * exp(-dt / 0.045) * 0.38 * onset
			var body_raw_r: float = (sin(phi_body_r) + 0.20 * sin(2.0 * phi_body_r + 0.25)) * exp(-dt / 0.045) * 0.38 * onset
			body_lp_l += a_body_lp * (body_raw_l - body_lp_l)
			body_lp_r += a_body_lp * (body_raw_r - body_lp_r)

			seal_lp_l += a_seal_lp * (nl - seal_lp_l)
			seal_lp_r += a_seal_lp * (nr - seal_lp_r)
			var seal_env: float = exp(-dt / 0.032) * 0.30 * onset
			var seal_l: float = seal_lp_l * 2.2 * seal_env
			var seal_r: float = seal_lp_r * 2.2 * seal_env

			sl += thud + body_lp_l + seal_l
			sr += thud * 0.98 + body_lp_r * 0.96 + seal_r

		out[i] = Vector2(sl, sr)


static func _synth_vehicle_exit(out: PackedVector2Array, n: int, seed_val: int) -> void:
	# Stage 1 (0..20 ms): crisp interior latch release + dual-pawl metallic click (t=0 pawl + t=10ms striker, LP < 2.1 kHz).
	# Stage 2 (22 ms+, or 7 ms+ on short preview buffers): heavy 62 -> 36 Hz exterior door-shut thud + 128 Hz door-skin + air puff.
	var rng_l: int = seed_val
	var rng_r: int = (seed_val * 2246822519) & 0x7fffffff
	var t_striker: float = 0.010 if n > 2400 else 0.0035
	var t_thud: float = 0.022 if n > 2400 else 0.007

	var phi_c1a: float = 0.0
	var phi_c1b: float = 0.0
	var phi_c2a: float = 0.0
	var phi_c2b: float = 0.0
	var bp_lp1750: float = 0.0
	var bp_lp650: float = 0.0
	var click_lp_l: float = 0.0
	var click_lp_r: float = 0.0

	var phi_thud: float = 0.0
	var phi_skin_l: float = 0.0
	var phi_skin_r: float = 0.0
	var skin_lp_l: float = 0.0
	var skin_lp_r: float = 0.0
	var puff_lp_l: float = 0.0
	var puff_lp_r: float = 0.0

	var a_lp1750: float = clampf(TAU * 1750.0 * INV_SR / (1.0 + TAU * 1750.0 * INV_SR), 0.02, 0.45)
	var a_lp650: float = clampf(TAU * 650.0 * INV_SR / (1.0 + TAU * 650.0 * INV_SR), 0.01, 0.30)
	var a_click_lp: float = clampf(TAU * 2050.0 * INV_SR / (1.0 + TAU * 2050.0 * INV_SR), 0.05, 0.45)
	var a_skin_lp: float = clampf(TAU * 480.0 * INV_SR / (1.0 + TAU * 480.0 * INV_SR), 0.01, 0.28)
	var a_puff_lp: float = clampf(TAU * 280.0 * INV_SR / (1.0 + TAU * 280.0 * INV_SR), 0.005, 0.16)

	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng_l = (rng_l * 1664525 + 1013904223) & 0x7fffffff
		var nl: float = float(rng_l) * (2.0 / 2147483647.0) - 1.0
		rng_r = (rng_r * 1664525 + 1013904223) & 0x7fffffff
		var nr: float = float(rng_r) * (2.0 / 2147483647.0) - 1.0

		bp_lp1750 += a_lp1750 * (nl - bp_lp1750)
		bp_lp650 += a_lp650 * (nl - bp_lp650)
		var bp_sig: float = bp_lp1750 - bp_lp650

		phi_c1a += TAU * 340.0 * INV_SR
		phi_c1b += TAU * 980.0 * INV_SR
		var pawl1: float = (
			0.48 * sin(phi_c1a) * exp(-t / 0.0052)
			+ 0.24 * sin(phi_c1b) * exp(-t / 0.0036)
			+ bp_sig * exp(-t / 0.0045) * 0.85
		)

		var pawl2: float = 0.0
		if t >= t_striker:
			var ts: float = t - t_striker
			phi_c2a += TAU * 315.0 * INV_SR
			phi_c2b += TAU * 940.0 * INV_SR
			pawl2 = (
				0.44 * sin(phi_c2a) * exp(-ts / 0.0048)
				+ 0.26 * sin(phi_c2b) * exp(-ts / 0.0034)
				+ bp_sig * exp(-ts / 0.0042) * 0.78
			)

		var click_raw_l: float = pawl1 + pawl2 * 0.92
		var click_raw_r: float = pawl1 * 0.90 + pawl2
		click_lp_l += a_click_lp * (click_raw_l - click_lp_l)
		click_lp_r += a_click_lp * (click_raw_r - click_lp_r)

		var sl: float = click_lp_l
		var sr: float = click_lp_r

		if t >= t_thud:
			var dt: float = t - t_thud
			var onset: float = 0.5 - 0.5 * cos(PI * clampf(dt / 0.0022, 0.0, 1.0))

			var f_thud: float = 36.0 + 26.0 * exp(-dt / 0.036)
			phi_thud += TAU * f_thud * INV_SR
			var thud: float = sin(phi_thud) * exp(-dt / 0.072) * 0.84 * onset

			var f_skin: float = 128.0 + 34.0 * exp(-dt / 0.016)
			phi_skin_l += TAU * f_skin * INV_SR
			phi_skin_r += TAU * (f_skin * 1.006) * INV_SR
			var skin_raw_l: float = (sin(phi_skin_l) + 0.16 * sin(2.0 * phi_skin_l)) * exp(-dt / 0.038) * 0.34 * onset
			var skin_raw_r: float = (sin(phi_skin_r) + 0.16 * sin(2.0 * phi_skin_r + 0.2)) * exp(-dt / 0.038) * 0.34 * onset
			skin_lp_l += a_skin_lp * (skin_raw_l - skin_lp_l)
			skin_lp_r += a_skin_lp * (skin_raw_r - skin_lp_r)

			puff_lp_l += a_puff_lp * (nl - puff_lp_l)
			puff_lp_r += a_puff_lp * (nr - puff_lp_r)
			var puff_env: float = exp(-dt / 0.026) * 0.28 * onset
			var puff_l: float = puff_lp_l * 2.1 * puff_env
			var puff_r: float = puff_lp_r * 2.1 * puff_env

			sl += thud + skin_lp_l + puff_l
			sr += thud * 0.97 + skin_lp_r * 0.95 + puff_r

		out[i] = Vector2(sl, sr)


static func _synth_weapon_switch(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0
		lp += 0.35 * (white - lp)
		var hp: float = white - lp
		var rack1: float = (hp * 0.65 + sin(TAU * 1450.0 * t) * 0.45) * exp(-t / 0.016)
		var rack2: float = 0.0
		if t >= 0.025:
			var t2: float = t - 0.025
			rack2 = (hp * 0.55 + sin(TAU * 2120.0 * t2) * 0.55) * exp(-t2 / 0.022)
		var sig: float = (rack1 + rack2) * 0.85
		out[i] = Vector2(sig, sig * 0.92)


static func _synth_quickhack_select(out: PackedVector2Array, n: int) -> void:
	var phi: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var f: float = 1320.0 + 440.0 * clampf(t / 0.04, 0.0, 1.0)
		phi += TAU * f * INV_SR
		var env: float = exp(-t / 0.036)
		var sig: float = sin(phi + 0.9 * sin(phi * 2.0)) * env * 0.78
		out[i] = Vector2(sig, sig * 0.94)


static func _synth_mission_start(out: PackedVector2Array, n: int) -> void:
	var lp_l: float = 0.0
	var lp_r: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var env: float = clampf(t / 0.025, 0.0, 1.0) * exp(-t / 0.35)
		var raw_l: float = (
			sin(TAU * 146.83 * t)
			+ 0.70 * sin(TAU * 185.00 * t)
			+ 0.65 * sin(TAU * 220.00 * t)
			+ 0.50 * sin(TAU * 293.66 * t)
		) * 0.42
		var raw_r: float = (
			sin(TAU * 147.20 * t)
			+ 0.70 * sin(TAU * 184.50 * t)
			+ 0.65 * sin(TAU * 220.60 * t)
			+ 0.50 * sin(TAU * 293.10 * t)
		) * 0.42
		var alpha: float = clampf(0.08 + 0.32 * clampf(t / 0.15, 0.0, 1.0), 0.05, 0.45)
		lp_l += alpha * (raw_l - lp_l)
		lp_r += alpha * (raw_r - lp_r)
		out[i] = Vector2(lp_l * env * 1.4, lp_r * env * 1.4)


static func _synth_mission_complete(out: PackedVector2Array, n: int) -> void:
	var notes: PackedFloat32Array = PackedFloat32Array([293.66, 369.99, 440.00, 587.33])
	var step_sec: float = 0.085 if n > 8192 else 0.010
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var sl: float = 0.0
		var sr: float = 0.0
		for k: int in range(4):
			var dt: float = t - float(k) * step_sec
			if dt >= 0.0:
				var f: float = notes[k]
				var env: float = exp(-dt / 0.24)
				var s: float = (sin(TAU * f * dt) + 0.35 * sin(TAU * f * 2.0 * dt)) * env * 0.42
				sl += s * (1.0 - float(k) * 0.08)
				sr += s * (0.76 + float(k) * 0.08)
		out[i] = Vector2(sl, sr)


static func _synth_audio_log(out: PackedVector2Array, n: int) -> void:
	var freqs: PackedFloat32Array = PackedFloat32Array([980.0, 1960.0, 1470.0, 2450.0])
	var phi: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var idx: int = int(t / 0.014) % 4
		phi += TAU * freqs[idx] * INV_SR
		var env: float = exp(-t / 0.16)
		var sig: float = sin(phi) * env * 0.72
		out[i] = Vector2(sig, sig * 0.96)


static func _synth_player_damaged(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0
		phi += TAU * (38.0 + 67.0 * exp(-t / 0.035)) * INV_SR
		var thud: float = sin(phi) * exp(-t / 0.075) * 0.95
		var crunch: float = white * exp(-t / 0.025) * 0.55
		var ring: float = sin(TAU * 2100.0 * t) * exp(-t / 0.11) * 0.18
		out[i] = Vector2(thud + crunch + ring, thud + crunch * 0.85 - ring)


static func _synth_player_damaged_emp(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0
		phi += TAU * (320.0 + 1160.0 * exp(-t / 0.05)) * INV_SR
		var am: float = 0.5 + 0.5 * sin(TAU * 60.0 * t)
		var zap: float = (sin(phi) * 0.70 + white * 0.55) * am * exp(-t / 0.14) * 0.92
		out[i] = Vector2(zap, -zap * 0.88)


static func _synth_ui_click(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0
		phi += TAU * (620.0 + 1230.0 * exp(-t / 0.004)) * INV_SR
		var sig: float = (sin(phi) * 0.80 + white * 0.30) * exp(-t / 0.011)
		out[i] = Vector2(sig, sig)


static func _synth_siren_wail(out: PackedVector2Array, n: int) -> void:
	# Authentic low-passed police cruiser electronic yelp sweep (~560 -> 1180 Hz at ~3.8 Hz rate).
	# Warm compression-driver horn timbre routed through a Cytomic ZDF 2-pole SVF lowpass at 1650 Hz (Q = 0.85).
	var phi_l: float = 0.0
	var phi_r: float = 0.0
	var ic1_l: float = 0.0
	var ic2_l: float = 0.0
	var ic1_r: float = 0.0
	var ic2_r: float = 0.0

	var g: float = tan(PI * 1650.0 * INV_SR)
	var k: float = 1.0 / 0.85
	var a1: float = 1.0 / (1.0 + g * (g + k))
	var a2: float = g * a1
	var a3: float = g * a2

	var total_t: float = maxf(float(n) * INV_SR, INV_SR)
	var onset_sec: float = minf(0.014, total_t * 0.20)
	var rel_sec: float = minf(0.065, total_t * 0.25)
	var norm_asin: float = 1.0 / asin(0.96)
	var pitch_ratio: float = 1180.0 / 560.0

	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var lfo_phase: float = TAU * 3.8 * t - 1.15
		var shaped_tri: float = asin(0.96 * sin(lfo_phase)) * norm_asin
		var u: float = clampf(0.5 + 0.5 * shaped_tri, 0.0, 1.0)
		var f_base: float = 560.0 * pow(pitch_ratio, u)
		var doppler: float = 1.0 + 0.0032 * cos(TAU * 3.8 * t)

		phi_l += TAU * f_base * INV_SR
		phi_r += TAU * (f_base * doppler) * INV_SR

		var raw_l: float = 0.72 * sin(phi_l) + 0.18 * sin(2.0 * phi_l) + 0.14 * sin(3.0 * phi_l)
		var raw_r: float = 0.72 * sin(phi_r + 0.18) + 0.18 * sin(2.0 * phi_r + 0.36) + 0.14 * sin(3.0 * phi_r + 0.54)

		var v3_l: float = raw_l - ic2_l
		var v1_l: float = a1 * ic1_l + a2 * v3_l
		var lp_l: float = ic2_l + a2 * ic1_l + a3 * v3_l
		ic1_l = 2.0 * v1_l - ic1_l
		ic2_l = 2.0 * lp_l - ic2_l

		var v3_r: float = raw_r - ic2_r
		var v1_r: float = a1 * ic1_r + a2 * v3_r
		var lp_r: float = ic2_r + a2 * ic1_r + a3 * v3_r
		ic1_r = 2.0 * v1_r - ic1_r
		ic2_r = 2.0 * lp_r - ic2_r

		var onset: float = 0.5 - 0.5 * cos(PI * clampf(t / maxf(onset_sec, 0.0005), 0.0, 1.0))
		var tail: float = 0.5 - 0.5 * cos(PI * clampf((total_t - t) / maxf(rel_sec, 0.0005), 0.0, 1.0))
		var env: float = onset * tail * exp(-t / 0.78)
		var pan: float = 0.05 * sin(TAU * 3.8 * t)
		out[i] = Vector2(lp_l * env * (0.90 - pan), lp_r * env * (0.88 + pan))


static func _synth_callbox_wipe(out: PackedVector2Array, n: int) -> void:
	var phi: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		var f: float = 440.0 + 1320.0 * sin(clampf(t / 0.24, 0.0, 1.0) * PI)
		phi += TAU * f * INV_SR
		var env: float = exp(-t / 0.26)
		var chime: float = sin(TAU * 880.0 * t) * 0.35
		var sig: float = (sin(phi) * 0.65 + chime) * env * 0.85
		out[i] = Vector2(sig, sig * 0.95)


static func _synth_pete_stomp(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi_sub: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0
		phi_sub += TAU * (24.0 + 48.0 * exp(-t / 0.055)) * INV_SR
		var sub: float = sin(phi_sub) * exp(-t / 0.28) * 1.05
		var anvil: float = (sin(TAU * 520.0 * t) + 0.6 * sin(TAU * 890.0 * t)) * exp(-t / 0.09) * 0.42
		var dust: float = white * exp(-t / 0.045) * 0.45
		out[i] = Vector2(sub + anvil + dust, sub + anvil * 0.92 - dust * 0.75)


static func _synth_fallback_pulse(out: PackedVector2Array, n: int, seed_val: int) -> void:
	var rng: int = seed_val
	var phi: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * INV_SR
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white: float = float(rng) * (2.0 / 2147483647.0) - 1.0
		phi += TAU * (210.0 + 270.0 * exp(-t / 0.018)) * INV_SR
		var sig: float = (sin(phi) * 0.78 + white * 0.22) * exp(-t / 0.045)
		out[i] = Vector2(sig, sig * 0.96)
