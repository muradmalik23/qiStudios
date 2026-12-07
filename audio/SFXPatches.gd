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
	# --- BOILER DOWN weapons (wpn_<weapon>_<event>) ---
	&"wpn_zucrow_carbine_fire": 0.32,
	&"wpn_zucrow_carbine_reload": 0.85,
	&"wpn_zucrow_carbine_equip": 0.5,
	&"wpn_zucrow_carbine_empty": 0.2,
	&"wpn_coil_nailer_2k1_fire": 0.3,
	&"wpn_coil_nailer_2k1_alt_fire": 0.55,
	&"wpn_coil_nailer_2k1_reload": 0.9,
	&"wpn_coil_nailer_2k1_equip": 0.5,
	&"wpn_coil_nailer_2k1_empty": 0.2,
	&"wpn_cryo_scatter_12_fire": 0.6,
	&"wpn_cryo_scatter_12_reload": 0.95,
	&"wpn_cryo_scatter_12_equip": 0.5,
	&"wpn_cryo_scatter_12_empty": 0.2,
	&"wpn_tesla_arc_rifle_fire": 0.4,
	&"wpn_tesla_arc_rifle_charge": 0.9,
	&"wpn_tesla_arc_rifle_equip": 0.55,
	&"wpn_tesla_arc_rifle_empty": 0.3,
	&"wpn_slide_rule_sidearm_fire": 0.22,
	&"wpn_slide_rule_sidearm_reload": 0.8,
	&"wpn_slide_rule_sidearm_equip": 0.45,
	&"wpn_slide_rule_sidearm_empty": 0.18,
	&"wpn_grade_curve_revolver_fire": 0.8,
	&"wpn_grade_curve_revolver_reload": 1.05,
	&"wpn_grade_curve_revolver_equip": 0.5,
	&"wpn_grade_curve_revolver_empty": 0.2,
	&"wpn_train_whistle_cannon_fire": 1.0,
	&"wpn_train_whistle_cannon_fire_full": 1.7,
	&"wpn_train_whistle_cannon_charge": 0.7,
	&"wpn_train_whistle_cannon_reload": 1.0,
	&"wpn_train_whistle_cannon_equip": 0.6,
	&"wpn_train_whistle_cannon_empty": 0.25,
	&"wpn_lorentz_railgun_fire": 0.9,
	&"wpn_lorentz_railgun_charge": 0.65,
	&"wpn_lorentz_railgun_reload": 0.95,
	&"wpn_lorentz_railgun_equip": 0.55,
	&"wpn_lorentz_railgun_empty": 0.25,
	&"wpn_tailgate_grill_fire": 0.6,
	&"wpn_tailgate_grill_reload": 1.0,
	&"wpn_tailgate_grill_equip": 0.6,
	&"wpn_tailgate_grill_empty": 0.3,
	&"wpn_drum_mortar_fire": 0.8,
	&"wpn_drum_mortar_impact": 1.3,
	&"wpn_drum_mortar_reload": 1.0,
	&"wpn_drum_mortar_equip": 0.6,
	&"wpn_drum_mortar_empty": 0.22,
	&"wpn_boilermaker_sledge_fire": 0.7,
	&"wpn_boilermaker_sledge_charge": 0.85,
	&"wpn_boilermaker_sledge_impact": 1.3,
	&"wpn_boilermaker_sledge_equip": 0.55,
	&"wpn_unfinished_p_boomerang_fire": 0.85,
	&"wpn_unfinished_p_boomerang_impact": 0.35,
	&"wpn_unfinished_p_boomerang_catch": 0.35,
	&"wpn_unfinished_p_boomerang_equip": 0.45,
	&"wpn_pete_bot_drone_fire": 0.14,
	&"wpn_pete_bot_drone_equip": 0.8,
	&"wpn_textbook_grenade_fire": 0.4,
	&"wpn_textbook_grenade_impact": 0.9,
	&"wpn_bluelight_emp_fire": 0.4,
	&"wpn_bluelight_emp_impact": 1.0,
	&"wpn_detour_wall_fire": 1.0,
	&"wpn_generic_reload": 0.85,
	&"wpn_generic_equip": 0.5,
	&"wpn_generic_empty": 0.2,
	# --- BOILER DOWN UI / pickups / revive / combat / match ---
	&"ui_hover": 0.06,
	&"ui_confirm": 0.25,
	&"ui_back": 0.2,
	&"ui_buy": 0.5,
	&"ui_deny": 0.3,
	&"ui_ready": 0.5,
	&"pickup_bb": 0.4,
	&"pickup_ammo": 0.35,
	&"pickup_health": 0.6,
	&"revive_tick": 0.14,
	&"revive_done": 0.9,
	&"player_downed_sting": 1.4,
	&"enemy_hit_hull": 0.16,
	&"enemy_hit_shield": 0.22,
	&"shield_break": 0.7,
	&"explosion_small": 1.0,
	&"explosion_large": 2.0,
	&"capture_tick": 0.16,
	&"capture_complete": 1.4,
	&"boss_roar_generic": 1.9,
	&"pa_chime": 1.6,
	&"bell_toll": 3.2,
	# cross-team request patches (audio, 2026-12-07)
	&"wpn_hit_world": 0.12,
	&"wpn_kill_confirm": 0.35,
	&"wpn_gadget_throw": 0.3,
	&"wpn_gadget_denied": 0.25,
	&"wpn_explosion": 1.3,
	&"wpn_carbine_tail": 0.5,
	&"wpn_carbine_ping": 0.3,
	&"wpn_nailer_chain": 0.15,
	&"wpn_cryo_pump": 0.35,
	&"wpn_cryo_shatter": 0.6,
	&"wpn_tesla_loop": 1.0,
	&"wpn_tesla_stun": 0.5,
	&"wpn_revolver_curve": 0.7,
	&"wpn_revolver_stamp": 0.25,
	&"wpn_revolver_spin": 0.45,
	&"wpn_sonic_drone_crash": 0.7,
	&"wpn_sonic_charge_regen": 0.3,
	&"wpn_rail_overcharge": 0.5,
	&"wpn_rail_sticky": 0.18,
	&"wpn_grill_loop": 1.0,
	&"wpn_grill_ignite": 0.45,
	&"wpn_grill_sizzle": 0.35,
	&"wpn_grill_briquette": 0.3,
	&"wpn_grill_sputter": 0.55,
	&"mortar_whistle": 1.5,
	&"wpn_drum_boom": 1.3,
	&"wpn_sledge_rivet": 0.4,
	&"wpn_boomerang_whistle": 1.0,
	&"wpn_boomerang_catch_perfect": 0.4,
	&"wpn_petebot_deploy": 0.8,
	&"wpn_petebot_taunt": 0.8,
	&"wpn_petebot_hammer": 0.5,
	&"wpn_petebot_destroyed": 0.9,
	&"wpn_petebot_ready": 0.35,
	&"wpn_textbook_bounce": 0.18,
	&"wpn_textbook_pages": 1.2,
	&"wpn_emp_beep": 0.6,
	&"wpn_emp_strobe": 0.4,
	&"wpn_detour_thunk": 0.7,
	&"wpn_detour_blink": 0.1,
	&"wpn_detour_hit": 0.18,
	&"wpn_detour_stun": 0.5,
	&"wpn_detour_collapse": 0.9,
	&"wpn_sliderule_refund": 0.25,
	&"enemy_shoot": 0.3,
	&"enemy_laser_charge": 1.0,
	&"hound_pounce": 0.45,
	&"shield_up": 0.6,
	&"dozer_charge": 1.2,
	&"leafblower_loop": 1.5,
	&"minigun": 0.6,
	&"sniper_charge": 1.2,
	&"boss_slam": 1.3,
	&"boss_alarm": 1.6,
	&"wipe_sting": 2.2,
	&"vehicle_horn": 0.6,
	&"vehicle_brake_screech": 1.0,
	&"vehicle_skid": 0.8,
	&"vehicle_impact": 0.7,
	&"bus_door_open": 1.0,
	&"bus_door_close": 0.9,
	&"bus_kneel_hiss": 1.4,
	&"delivery_bot_chirp": 0.4,
	&"vehicle_hazard_tick": 0.1,
	&"ui_toast": 0.35,
	&"ui_tab": 0.1,
	&"cine_grate_clang": 1.3,
	&"cine_radio_static": 1.5,
	&"cine_carillon": 3.2,
	&"train_whistle_steam": 2.1,
	&"train_bell": 1.7,
	&"train_chuff": 0.5,
}

static var _wav_cache: Dictionary = {}


static func normalize_patch_id(patch_id: StringName) -> StringName:
	if PATCH_ALIASES.has(patch_id):
		return PATCH_ALIASES[patch_id]
	if is_boiler_patch(patch_id):
		return patch_id
	var lowered := StringName(String(patch_id).strip_edges().to_lower())
	if PATCH_ALIASES.has(lowered):
		return PATCH_ALIASES[lowered]
	if is_boiler_patch(lowered):
		return lowered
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
	_mutex.lock()
	_variant_cache.clear()
	_target_loudness.clear()
	_bake_usec.clear()
	_mutex.unlock()


## Backward compatible: returns variant 0 of the patch (legacy patches keep their exact legacy
## synthesis; variant 0 only gets the shared -1 dBFS ceiling / soft-knee limiter).
static func get_wav_stream(patch_id: StringName) -> AudioStreamWAV:
	var streams: Array[AudioStreamWAV] = get_variant_streams(patch_id, 1)
	var wav: AudioStreamWAV = streams[0]
	_wav_cache[_cache_key(patch_id)] = wav
	return wav


static func bake_all_wavs() -> Dictionary:
	# Legacy boot bake: only the 30 legacy canonical patches, variant 0 (BOILER patches bake lazily).
	var out: Dictionary = {}
	for patch_id: StringName in get_all_canonical_patch_ids():
		if not _wav_cache.has(patch_id):
			_wav_cache[patch_id] = get_wav_stream(patch_id)
		out[patch_id] = _wav_cache[patch_id]
	return out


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
	if is_boiler_patch(canonical):
		# BOILER patches: variant 0, mastered (frame_count > 0 renders into a buffer of that size).
		var lr: Array = _render_boiler_lr(canonical, 0, frame_count)
		_master_variant(canonical, 0, lr[0], lr[1], false)
		return _lr_to_frames(lr[0], lr[1])
	var n: int = frame_count
	if n < 0:
		var dur: float = float(NATURAL_DURATIONS_SEC.get(canonical, 0.16))
		n = maxi(2048, int(round(dur * SAMPLE_RATE_F)))
	n = clampi(n, 1, MAX_FRAME_COUNT)
	var seed_str: String = String(canonical) if canonical != &"" else String(patch_id)
	var seed_val: int = (absi(hash(seed_str)) & 0x3fffffff) | 1
	return _generate_legacy_pcm(canonical, n, seed_val)


## Legacy synthesis core (unchanged DSP). `canonical` == &"" renders the fallback pulse.
static func _generate_legacy_pcm(canonical: StringName, n: int, seed_val: int) -> PackedVector2Array:
	n = clampi(n, 1, MAX_FRAME_COUNT)
	var out := PackedVector2Array()
	out.resize(n)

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
	# Canonical Boilermaker Special 140 dB 4-chime railroad horn (docs/03 Â§4.1):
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



# ==============================================================================
# BOILER DOWN variant engine (audio/AUDIO_TEAM_CONTRACT.md, SFX role)
# ------------------------------------------------------------------------------
# Every patch bakes 4-6 seeded variants. Variant k derives its own RNG seed and a set of
# musical/timbral offsets (base pitch +-3..7 %, decay +-15 %, filter brightness, noise colour,
# transient length). BOILER patches are layered recipes (transient + body + tail) rendered by
# small DSP primitives; legacy patches get variants through re-seeded legacy synthesis plus
# resample-pitch, tilt EQ, envelope reshape and transient scaling. All variants are mastered
# identically: DC block, raised-cosine fades, loudness match to variant 0 (max 50 ms RMS),
# soft-knee limiter with a hard ceiling below -1 dBFS.
# ==============================================================================

const CEILING_LINEAR: float = 0.8912509  # -1 dBFS
const LIMITER_KNEE: float = 0.70
const MAX_VARIANTS: int = 8
const FALLBACK_KEY: StringName = &"__fallback__"
const LOUD_BLOCK: int = 1102  # 25 ms; loudness = max RMS over 2 adjacent blocks (50 ms)

const VAR_PITCH: Array[float] = [0.0, 0.045, -0.04, 0.065, -0.058, 0.034]
const VAR_DECAY: Array[float] = [1.0, 0.86, 1.13, 0.92, 1.15, 0.88]
const VAR_BRIGHT: Array[float] = [1.0, 1.22, 0.82, 0.9, 1.3, 0.78]
const VAR_COLOR: Array[float] = [0.0, 0.4, -0.35, -0.55, 0.25, 0.6]
const VAR_TRANS: Array[float] = [1.0, 0.72, 1.3, 1.15, 0.85, 1.4]

const BOILER_WEAPON_IDS: Array[StringName] = [
	&"zucrow_carbine", &"coil_nailer_2k1", &"cryo_scatter_12", &"tesla_arc_rifle",
	&"slide_rule_sidearm", &"grade_curve_revolver", &"train_whistle_cannon", &"lorentz_railgun",
	&"tailgate_grill", &"drum_mortar", &"boilermaker_sledge", &"unfinished_p_boomerang",
	&"pete_bot_drone", &"textbook_grenade", &"bluelight_emp", &"detour_wall",
]

const BOILER_PATCH_IDS: Array[StringName] = [
	&"wpn_zucrow_carbine_fire", &"wpn_zucrow_carbine_reload", &"wpn_zucrow_carbine_equip", &"wpn_zucrow_carbine_empty",
	&"wpn_coil_nailer_2k1_fire", &"wpn_coil_nailer_2k1_alt_fire", &"wpn_coil_nailer_2k1_reload",
	&"wpn_coil_nailer_2k1_equip", &"wpn_coil_nailer_2k1_empty",
	&"wpn_cryo_scatter_12_fire", &"wpn_cryo_scatter_12_reload", &"wpn_cryo_scatter_12_equip", &"wpn_cryo_scatter_12_empty",
	&"wpn_tesla_arc_rifle_fire", &"wpn_tesla_arc_rifle_charge", &"wpn_tesla_arc_rifle_equip", &"wpn_tesla_arc_rifle_empty",
	&"wpn_slide_rule_sidearm_fire", &"wpn_slide_rule_sidearm_reload", &"wpn_slide_rule_sidearm_equip",
	&"wpn_slide_rule_sidearm_empty",
	&"wpn_grade_curve_revolver_fire", &"wpn_grade_curve_revolver_reload", &"wpn_grade_curve_revolver_equip",
	&"wpn_grade_curve_revolver_empty",
	&"wpn_train_whistle_cannon_fire", &"wpn_train_whistle_cannon_fire_full", &"wpn_train_whistle_cannon_charge",
	&"wpn_train_whistle_cannon_reload", &"wpn_train_whistle_cannon_equip", &"wpn_train_whistle_cannon_empty",
	&"wpn_lorentz_railgun_fire", &"wpn_lorentz_railgun_charge", &"wpn_lorentz_railgun_reload",
	&"wpn_lorentz_railgun_equip", &"wpn_lorentz_railgun_empty",
	&"wpn_tailgate_grill_fire", &"wpn_tailgate_grill_reload", &"wpn_tailgate_grill_equip", &"wpn_tailgate_grill_empty",
	&"wpn_drum_mortar_fire", &"wpn_drum_mortar_impact", &"wpn_drum_mortar_reload", &"wpn_drum_mortar_equip",
	&"wpn_drum_mortar_empty",
	&"wpn_boilermaker_sledge_fire", &"wpn_boilermaker_sledge_charge", &"wpn_boilermaker_sledge_impact",
	&"wpn_boilermaker_sledge_equip",
	&"wpn_unfinished_p_boomerang_fire", &"wpn_unfinished_p_boomerang_impact", &"wpn_unfinished_p_boomerang_catch",
	&"wpn_unfinished_p_boomerang_equip",
	&"wpn_pete_bot_drone_fire", &"wpn_pete_bot_drone_equip",
	&"wpn_textbook_grenade_fire", &"wpn_textbook_grenade_impact",
	&"wpn_bluelight_emp_fire", &"wpn_bluelight_emp_impact",
	&"wpn_detour_wall_fire",
	&"wpn_generic_reload", &"wpn_generic_equip", &"wpn_generic_empty",
	&"ui_hover", &"ui_confirm", &"ui_back", &"ui_buy", &"ui_deny", &"ui_ready",
	&"pickup_bb", &"pickup_ammo", &"pickup_health",
	&"revive_tick", &"revive_done", &"player_downed_sting",
	&"enemy_hit_hull", &"enemy_hit_shield", &"shield_break",
	&"explosion_small", &"explosion_large",
	&"capture_tick", &"capture_complete",
	&"boss_roar_generic", &"pa_chime", &"bell_toll",
	# cross-team request patches (audio, 2026-12-07)
	&"wpn_hit_world", &"wpn_kill_confirm", &"wpn_gadget_throw", &"wpn_gadget_denied", &"wpn_explosion",
	&"wpn_carbine_tail", &"wpn_carbine_ping", &"wpn_nailer_chain", &"wpn_cryo_pump", &"wpn_cryo_shatter",
	&"wpn_tesla_loop", &"wpn_tesla_stun", &"wpn_revolver_curve", &"wpn_revolver_stamp", &"wpn_revolver_spin",
	&"wpn_sonic_drone_crash", &"wpn_sonic_charge_regen", &"wpn_rail_overcharge", &"wpn_rail_sticky",
	&"wpn_grill_loop", &"wpn_grill_ignite", &"wpn_grill_sizzle", &"wpn_grill_briquette", &"wpn_grill_sputter",
	&"mortar_whistle", &"wpn_drum_boom", &"wpn_sledge_rivet", &"wpn_boomerang_whistle",
	&"wpn_boomerang_catch_perfect", &"wpn_petebot_deploy", &"wpn_petebot_taunt", &"wpn_petebot_hammer",
	&"wpn_petebot_destroyed", &"wpn_petebot_ready", &"wpn_textbook_bounce", &"wpn_textbook_pages",
	&"wpn_emp_beep", &"wpn_emp_strobe", &"wpn_detour_thunk", &"wpn_detour_blink", &"wpn_detour_hit",
	&"wpn_detour_stun", &"wpn_detour_collapse", &"wpn_sliderule_refund", &"enemy_shoot", &"enemy_laser_charge",
	&"hound_pounce", &"shield_up", &"dozer_charge", &"leafblower_loop", &"minigun", &"sniper_charge",
	&"boss_slam", &"boss_alarm", &"wipe_sting", &"vehicle_horn", &"vehicle_brake_screech", &"vehicle_skid",
	&"vehicle_impact", &"bus_door_open", &"bus_door_close", &"bus_kneel_hiss", &"delivery_bot_chirp",
	&"vehicle_hazard_tick", &"ui_toast", &"ui_tab", &"cine_grate_clang", &"cine_radio_static", &"cine_carillon",
	&"train_whistle_steam", &"train_bell", &"train_chuff",
]

## Foley flavour per weapon for the shared reload / equip / empty recipes.
## style: mag | coil | pump | revolver | steam | cell | fuel | shell | none
## metal: click brightness multiplier, mass: body weight (lower thumps), energy: power-up whine,
## hiss: gas/LN2/steam hiss amount, dry: plastic/wood instead of steel, zap: electric crackle.
const WEAPON_FOLEY: Dictionary = {
	&"generic": {"style": "mag", "metal": 1.0, "mass": 1.0, "energy": 0.0},
	&"zucrow_carbine": {"style": "mag", "metal": 1.0, "mass": 1.0, "energy": 0.8},
	&"coil_nailer_2k1": {"style": "coil", "metal": 1.15, "mass": 0.9, "energy": 0.35},
	&"cryo_scatter_12": {"style": "pump", "metal": 0.85, "mass": 1.2, "energy": 0.0, "hiss": 0.7},
	&"tesla_arc_rifle": {"style": "cell", "metal": 1.0, "mass": 1.1, "energy": 1.0, "zap": 1.0},
	&"slide_rule_sidearm": {"style": "mag", "metal": 0.75, "mass": 0.7, "energy": 0.0, "dry": 1.0},
	&"grade_curve_revolver": {"style": "revolver", "metal": 0.9, "mass": 1.0, "energy": 0.0},
	&"train_whistle_cannon": {"style": "steam", "metal": 0.7, "mass": 1.6, "energy": 0.0, "hiss": 1.0},
	&"lorentz_railgun": {"style": "cell", "metal": 1.1, "mass": 1.4, "energy": 1.0},
	&"tailgate_grill": {"style": "fuel", "metal": 0.8, "mass": 1.3, "energy": 0.0, "hiss": 0.8},
	&"drum_mortar": {"style": "shell", "metal": 0.6, "mass": 1.6, "energy": 0.0},
	&"boilermaker_sledge": {"style": "none", "metal": 0.7, "mass": 1.8, "energy": 0.0},
	&"unfinished_p_boomerang": {"style": "none", "metal": 0.5, "mass": 0.8, "energy": 0.0},
	&"pete_bot_drone": {"style": "none", "metal": 1.2, "mass": 0.6, "energy": 0.6},
	&"textbook_grenade": {"style": "none", "metal": 0.6, "mass": 0.7, "energy": 0.0, "dry": 1.0},
	&"bluelight_emp": {"style": "none", "metal": 1.0, "mass": 0.7, "energy": 0.5},
	&"detour_wall": {"style": "none", "metal": 0.5, "mass": 1.2, "energy": 0.0, "dry": 1.0},
}

static var _variant_cache: Dictionary = {}     # cache key -> Array of AudioStreamWAV (index = variant)
static var _target_loudness: Dictionary = {}   # cache key -> float (variant-0 loudness after mastering gain)
static var _bake_usec: Dictionary = {}         # cache key -> int (cumulative bake microseconds)
static var _boiler_lookup: Dictionary = {}
static var _mutex: Mutex = Mutex.new()
static var _initialized: bool = false
static var _sin_tbl: PackedFloat32Array = PackedFloat32Array()
static var _prewarm_ids: Array = []
static var _prewarm_task: int = -1
const SIN_TBL_N: int = 8192
const SIN_TBL_MASK: int = 8191


class SfxVariant:
	extends RefCounted
	var id: StringName = &""
	var k: int = 0
	var pitch: float = 1.0
	var decay: float = 1.0
	var bright: float = 1.0
	var color: float = 0.0
	var trans: float = 1.0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()

	func r(a: float, b: float) -> float:
		return rng.randf_range(a, b)

	func next_seed() -> int:
		return (int(rng.randi()) & 0x3fffffff) | 1


# ------------------------------------------------------------------------------
# Public API (contract)
# ------------------------------------------------------------------------------

static func is_boiler_patch(canonical: StringName) -> bool:
	_ensure_init()
	return _boiler_lookup.has(canonical)


static func has_patch(patch_id: StringName) -> bool:
	return normalize_patch_id(patch_id) != &""


## All canonical patch ids: 30 legacy + every BOILER patch.
static func get_all_patch_ids() -> Array[StringName]:
	var out: Array[StringName] = get_all_canonical_patch_ids()
	for id: StringName in BOILER_PATCH_IDS:
		out.append(id)
	return out


static func get_weapon_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(BOILER_WEAPON_IDS)
	return out


## Recommended variant count: 6 for rapid-fire / high-frequency cues, 4 for long or UI cues, else 5.
static func get_variant_count_default(patch_id: StringName) -> int:
	var c: StringName = normalize_patch_id(patch_id)
	if c == &"":
		return 5
	var s: String = String(c)
	var dur: float = float(NATURAL_DURATIONS_SEC.get(c, 0.3))
	if dur >= 1.2 or s.begins_with("ui_"):
		return 4
	if s.ends_with("_fire") or s.begins_with("enemy_hit_") or s == "revive_tick" or s == "capture_tick":
		return 6
	if c in [&"coil_nailer_2k1", &"zucrow_carbine", &"cryo_scatter_12", &"footstep", &"weakpoint_crit",
			&"enemy_death", &"sfx_player_damaged"]:
		return 6
	return 5


## Returns `count` baked variants (count <= 0 -> get_variant_count_default). Variant k is the
## same AudioStreamWAV object for every call (cached); asking for more variants bakes only the
## missing ones. Unknown ids return variants of the legacy fallback pulse.
static func get_variant_streams(patch_id: StringName, count: int = 5) -> Array[AudioStreamWAV]:
	_ensure_init()
	var key: StringName = _cache_key(patch_id)
	var c: int = count if count > 0 else get_variant_count_default(patch_id)
	c = clampi(c, 1, MAX_VARIANTS)
	_mutex.lock()
	var arr: Array = (_variant_cache.get(key, []) as Array).duplicate()
	var target: float = float(_target_loudness.get(key, -1.0))
	_mutex.unlock()
	if arr.size() < c:
		# Render outside the lock (pure compute) so worker-thread prewarm and the main thread can overlap.
		var t_start: int = Time.get_ticks_usec()
		if target < 0.0 and not arr.is_empty():
			target = _variant0_target(key)
		for k: int in range(arr.size(), c):
			var res: Array = _bake_variant(key, k, target)
			arr.append(res[0])
			target = float(res[1])
		var dt: int = Time.get_ticks_usec() - t_start
		_mutex.lock()
		var existing: Array = _variant_cache.get(key, [])
		if existing.size() < arr.size():
			# Keep already-published objects stable; append only the newly baked tail.
			for k: int in range(existing.size(), arr.size()):
				existing.append(arr[k])
			_variant_cache[key] = existing
		_target_loudness[key] = target
		_bake_usec[key] = int(_bake_usec.get(key, 0)) + dt
		arr = existing.duplicate()
		_mutex.unlock()
	var out: Array[AudioStreamWAV] = []
	for k: int in range(c):
		out.append(arr[k] as AudioStreamWAV)
	return out


## Mastered float PCM of one variant (not cached). Handy for analysis/tests.
static func get_variant_pcm(patch_id: StringName, variant: int) -> PackedVector2Array:
	_ensure_init()
	var key: StringName = _cache_key(patch_id)
	var k: int = maxi(variant, 0)
	_mutex.lock()
	var target: float = float(_target_loudness.get(key, -1.0))
	_mutex.unlock()
	if k > 0 and target < 0.0:
		target = _variant0_target(key)
	var lr: Array = _render_variant_lr(key, k)
	var gt: Vector2 = _master_gain(key, k, lr[0], lr[1], target)
	_apply_gain_limit(lr[0], lr[1], gt.x)
	return _lr_to_frames(lr[0], lr[1])


## {per_patch_ms: {id: float}, total_ms: float, patches: int, variants: int}
static func get_bake_stats() -> Dictionary:
	var per: Dictionary = {}
	var total: float = 0.0
	var variants: int = 0
	_mutex.lock()
	for key: Variant in _bake_usec.keys():
		var ms: float = float(_bake_usec[key]) / 1000.0
		per[key] = ms
		total += ms
	for key: Variant in _variant_cache.keys():
		variants += (_variant_cache[key] as Array).size()
	_mutex.unlock()
	return {"per_patch_ms": per, "total_ms": total, "patches": per.size(), "variants": variants}


## Optional: bake variants for `ids` (default: every patch, default counts) on the WorkerThreadPool
## so the first play of a sound never pays the bake cost on the main thread. Safe to call while
## the game keeps calling get_variant_streams (shared caches are mutex-protected). Returns false
## when a previous prewarm is still running. threaded=false bakes synchronously.
static func prewarm_async(ids: Array = [], threaded: bool = true) -> bool:
	_ensure_init()
	var list: Array = ids.duplicate() if not ids.is_empty() else Array(get_all_patch_ids())
	if not threaded:
		for id: Variant in list:
			get_variant_streams(StringName(id), get_variant_count_default(StringName(id)))
		return true
	if _prewarm_task >= 0:
		if not WorkerThreadPool.is_group_task_completed(_prewarm_task):
			return false
		WorkerThreadPool.wait_for_group_task_completion(_prewarm_task)
		_prewarm_task = -1
	_prewarm_ids = list
	_prewarm_task = WorkerThreadPool.add_group_task(Callable(SFXPatches, "_prewarm_item"), list.size(), -1, false,
		"SFXPatches prewarm")
	return true


## True when no threaded prewarm is pending. Call wait=true to block until it finishes.
static func is_prewarm_done(wait: bool = false) -> bool:
	if _prewarm_task < 0:
		return true
	if wait or WorkerThreadPool.is_group_task_completed(_prewarm_task):
		WorkerThreadPool.wait_for_group_task_completion(_prewarm_task)
		_prewarm_task = -1
		return true
	return false


static func _prewarm_item(i: int) -> void:
	var id: StringName = StringName(_prewarm_ids[i])
	get_variant_streams(id, get_variant_count_default(id))


## Integration: cached variants only. Never bakes, so it is cheap and safe on the main thread.
## May return fewer than `count` streams (or none) while a bake is still pending.
static func peek_variant_streams(patch_id: StringName, count: int = 5) -> Array:
	_ensure_init()
	var key: StringName = _cache_key(patch_id)
	var c: int = clampi(count if count > 0 else get_variant_count_default(patch_id), 1, MAX_VARIANTS)
	_mutex.lock()
	var arr: Array = _variant_cache.get(key, [])
	var out: Array = arr.slice(0, mini(c, arr.size()))
	_mutex.unlock()
	return out


## Integration: bakes `count` variants of one patch on the WorkerThreadPool (one task per patch so a
## caller can prioritise and cap concurrency). Returns the WorkerThreadPool task id, which the caller
## must eventually pass to WorkerThreadPool.wait_for_task_completion(), or -1 when already cached.
static func bake_async(patch_id: StringName, count: int = 5) -> int:
	var c: int = clampi(count if count > 0 else get_variant_count_default(patch_id), 1, MAX_VARIANTS)
	if peek_variant_streams(patch_id, c).size() >= c:
		return -1
	return WorkerThreadPool.add_task(Callable(SFXPatches, "_bake_task").bind(patch_id, c), false, "SFXPatches bake")


static func _bake_task(patch_id: StringName, count: int) -> void:
	get_variant_streams(patch_id, count)


## Natural (un-pitched) length of a patch in seconds, without baking. 0.3 when unknown.
static func get_natural_duration_sec(patch_id: StringName) -> float:
	var c: StringName = normalize_patch_id(patch_id)
	return float(NATURAL_DURATIONS_SEC.get(c, 0.3))


# ------------------------------------------------------------------------------
# Baking / mastering
# ------------------------------------------------------------------------------

static func _cache_key(patch_id: StringName) -> StringName:
	var canonical: StringName = normalize_patch_id(patch_id)
	return canonical if canonical != &"" else FALLBACK_KEY


static func _bake_variant(key: StringName, k: int, target: float) -> Array:
	var lr: Array = _render_variant_lr(key, k)
	var gt: Vector2 = _master_gain(key, k, lr[0], lr[1], target)
	return [_lr_to_wav(lr[0], lr[1], gt.x), gt.y]


## Loudness target derived from variant 0 (re-rendered; used only when the cache lost it).
static func _variant0_target(key: StringName) -> float:
	var lr0: Array = _render_variant_lr(key, 0)
	return _master_gain(key, 0, lr0[0], lr0[1], -1.0).y


static func _ensure_init() -> void:
	if _initialized:
		return
	_mutex.lock()
	if not _initialized:
		for id: StringName in BOILER_PATCH_IDS:
			_boiler_lookup[id] = true
		var tbl := PackedFloat32Array()
		tbl.resize(SIN_TBL_N)
		for i: int in range(SIN_TBL_N):
			tbl[i] = sin(TAU * float(i) / float(SIN_TBL_N))
		_sin_tbl = tbl
		_initialized = true
	_mutex.unlock()


static func _render_variant_lr(key: StringName, k: int) -> Array:
	if is_boiler_patch(key):
		return _render_boiler_lr(key, k, -1)
	return _render_legacy_lr(key, k)


static func _make_variant(key: StringName, k: int) -> SfxVariant:
	var v := SfxVariant.new()
	v.id = key
	v.k = k
	var base: int = absi(hash(String(key))) & 0x3fffffff
	v.rng.seed = base * 7919 + (k + 1) * 104729 + 17
	if k <= 0:
		return v
	if k < 6:
		# Rotate the non-pitch tables per patch so parameter combinations differ between patches.
		var jd: int = ((k - 1 + (base % 5)) % 5) + 1
		var jb: int = ((k - 1 + ((base / 5) % 5)) % 5) + 1
		var jc: int = ((k - 1 + ((base / 25) % 5)) % 5) + 1
		var jt: int = ((k - 1 + ((base / 125) % 5)) % 5) + 1
		v.pitch = 1.0 + VAR_PITCH[k] + v.r(-0.004, 0.004)
		v.decay = clampf(VAR_DECAY[jd] * (1.0 + v.r(-0.02, 0.02)), 0.85, 1.15)
		v.bright = VAR_BRIGHT[jb] * (1.0 + v.r(-0.04, 0.04))
		v.color = clampf(VAR_COLOR[jc] + v.r(-0.1, 0.1), -1.0, 1.0)
		v.trans = VAR_TRANS[jt] * (1.0 + v.r(-0.05, 0.05))
	else:
		var sgn: float = 1.0 if v.rng.randf() < 0.5 else -1.0
		v.pitch = 1.0 + sgn * v.r(0.03, 0.07)
		v.decay = v.r(0.85, 1.15)
		v.bright = v.r(0.78, 1.3)
		v.color = v.r(-0.6, 0.6)
		v.trans = v.r(0.72, 1.4)
	return v


static func _patch_level(key: StringName) -> float:
	var s: String = String(key)
	if s.begins_with("ui_"):
		return 0.5
	if s.begins_with("pickup_") or s == "revive_tick" or s == "capture_tick":
		return 0.66
	if s.ends_with("_reload") or s.ends_with("_equip") or s.ends_with("_empty") or s.ends_with("_catch"):
		return 0.7
	if s.begins_with("enemy_hit_"):
		return 0.8
	return 1.0


static func _render_boiler_lr(key: StringName, k: int, frame_count: int) -> Array:
	var v: SfxVariant = _make_variant(key, k)
	var dur: float = float(NATURAL_DURATIONS_SEC.get(key, 0.3))
	var n: int = frame_count
	if n <= 0:
		n = int(dur * SAMPLE_RATE_F * clampf(v.decay, 0.9, 1.15))
	n = clampi(n, 64, MAX_FRAME_COUNT)
	var L := PackedFloat32Array()
	var R := PackedFloat32Array()
	L.resize(n)
	R.resize(n)
	L.fill(0.0)
	R.fill(0.0)
	_dispatch_boiler(key, L, R, v)
	_condition_lr(L, R, dur)
	return [L, R]


static func _render_legacy_lr(key: StringName, k: int) -> Array:
	var canonical: StringName = key if key != FALLBACK_KEY else &""
	var dur: float = float(NATURAL_DURATIONS_SEC.get(canonical, 0.16))
	var n_nat: int = maxi(2048, int(round(dur * SAMPLE_RATE_F)))
	var seed_val: int = (absi(hash(String(key))) & 0x3fffffff) | 1
	var L := PackedFloat32Array()
	var R := PackedFloat32Array()
	if k <= 0:
		var pcm0: PackedVector2Array = _generate_legacy_pcm(canonical, n_nat, seed_val)
		L.resize(pcm0.size())
		R.resize(pcm0.size())
		for i: int in range(pcm0.size()):
			L[i] = pcm0[i].x
			R[i] = pcm0[i].y
		_condition_lr(L, R, dur)
		return [L, R]
	var v: SfxVariant = _make_variant(key, k)
	var ratio: float = v.pitch
	var n_out: int = int(float(n_nat) * clampf(v.decay, 0.9, 1.15))
	var n_src: int = int(ceil(float(n_out) * ratio)) + 2
	var seed2: int = ((seed_val ^ ((k * 0x5bd1e995) & 0x3fffffff)) & 0x3fffffff) | 1
	var pcm: PackedVector2Array = _generate_legacy_pcm(canonical, n_src, seed2)
	n_src = pcm.size()
	L.resize(n_out)
	R.resize(n_out)
	var tilt: float = clampf((v.bright - 1.0) * 1.6 + v.color * 0.3, -0.7, 0.8)
	var env_k: float = (1.0 - v.decay) * 2.4
	var tr_g: float = pow(v.trans, 0.8)
	var a_lp: float = 1.0 - exp(-TAU * 1500.0 * INV_SR)
	var lpl: float = 0.0
	var lpr: float = 0.0
	var dur_out: float = maxf(float(n_out) * INV_SR, 0.001)
	for j: int in range(n_out):
		var pos: float = float(j) * ratio
		var i0: int = mini(int(pos), n_src - 2)
		var fr: float = pos - float(i0)
		var a: Vector2 = pcm[i0]
		var b: Vector2 = pcm[i0 + 1]
		var sx: float = a.x + (b.x - a.x) * fr
		var sy: float = a.y + (b.y - a.y) * fr
		lpl += a_lp * (sx - lpl)
		lpr += a_lp * (sy - lpr)
		var tt: float = float(j) * INV_SR
		var e: float = exp(-env_k * tt / dur_out)
		if tt < 0.03:
			var tw: float = 1.0 if tt < 0.012 else 0.5 + 0.5 * cos(PI * (tt - 0.012) / 0.018)
			e *= 1.0 + (tr_g - 1.0) * tw
		L[j] = (sx + tilt * (sx - lpl)) * e
		R[j] = (sy + tilt * (sy - lpr)) * e
	_condition_lr(L, R, dur)
	return [L, R]


## DC block (~10 Hz), raised-cosine fade-in (32 samples) and fade-out (8 % of duration, 6-200 ms).
static func _condition_lr(L: PackedFloat32Array, R: PackedFloat32Array, dur: float) -> void:
	var n: int = L.size()
	if n < 8:
		L.fill(0.0)
		R.fill(0.0)
		return
	var x1l: float = 0.0
	var y1l: float = 0.0
	var x1r: float = 0.0
	var y1r: float = 0.0
	var rc: float = 0.99858
	for i: int in range(n):
		var xl: float = L[i]
		var xr: float = R[i]
		if not is_finite(xl):
			xl = 0.0
		if not is_finite(xr):
			xr = 0.0
		var yl: float = xl - x1l + rc * y1l
		var yr: float = xr - x1r + rc * y1r
		x1l = xl
		x1r = xr
		y1l = yl
		y1r = yr
		L[i] = yl
		R[i] = yr
	var fin: int = mini(32, n >> 2)
	for i: int in range(fin):
		var w: float = 0.5 - 0.5 * cos(PI * float(i) / float(fin))
		L[i] *= w
		R[i] *= w
	var fout: int = mini(int(clampf(dur * 0.08, 0.006, 0.2) * SAMPLE_RATE_F), n >> 2)
	fout = maxi(fout, 2)
	for j: int in range(fout):
		var i: int = n - fout + j
		var w2: float = 0.5 + 0.5 * cos(PI * float(j + 1) / float(fout))
		L[i] *= w2
		R[i] *= w2
	L[n - 1] = 0.0
	R[n - 1] = 0.0


## Vector2(peak, loudness) where loudness = max RMS over 50 ms windows (both channels).
static func _measure_lr(L: PackedFloat32Array, R: PackedFloat32Array) -> Vector2:
	var n: int = L.size()
	var peak: float = 0.0
	var best: float = 0.0
	var prev_e: float = 0.0
	var blk_e: float = 0.0
	var blk_n: int = 0
	for i: int in range(n):
		var l: float = L[i]
		var r: float = R[i]
		var al: float = absf(l)
		var ar: float = absf(r)
		if al > peak:
			peak = al
		if ar > peak:
			peak = ar
		blk_e += (l * l + r * r) * 0.5
		blk_n += 1
		if blk_n == LOUD_BLOCK:
			var w: float = (blk_e + prev_e) / float(LOUD_BLOCK * 2)
			if w > best:
				best = w
			prev_e = blk_e
			blk_e = 0.0
			blk_n = 0
	if blk_n > 0 or best == 0.0:
		var denom: float = float(blk_n + (LOUD_BLOCK if prev_e > 0.0 else 0))
		if denom > 0.0:
			var w_last: float = (blk_e + prev_e) / denom
			if w_last > best:
				best = w_last
	return Vector2(peak, sqrt(best))


## Returns Vector2(gain, loudness_target). Variant 0 is scaled so its peak sits at
## CEILING * patch level and defines the target; every other variant is gain-matched to that target
## (max 50 ms RMS), never pushing peaks more than ~4 dB into the soft-knee limiter.
static func _master_gain(key: StringName, k: int, L: PackedFloat32Array, R: PackedFloat32Array, target: float) -> Vector2:
	var m: Vector2 = _measure_lr(L, R)
	if m.x < 1e-7:
		return Vector2(1.0, target)
	if k <= 0 or target < 0.0:
		var g0: float = CEILING_LINEAR * _patch_level(key) / m.x
		var t0: float = m.y * g0
		if k <= 0 or target < 0.0:
			target = t0
		if k <= 0:
			return Vector2(g0, target)
	var g: float = target / maxf(m.y, 1e-7)
	if m.x * g > CEILING_LINEAR * 1.6:
		g = CEILING_LINEAR * 1.6 / m.x
	return Vector2(g, target)


## In-place mastering used by generate_patch_pcm (no cache side effects).
static func _master_variant(key: StringName, k: int, L: PackedFloat32Array, R: PackedFloat32Array, _store: bool) -> void:
	var gt: Vector2 = _master_gain(key, k, L, R, -1.0 if k <= 0 else _variant0_target(key))
	_apply_gain_limit(L, R, gt.x)


static func _apply_gain_limit(L: PackedFloat32Array, R: PackedFloat32Array, g: float) -> void:
	var knee: float = LIMITER_KNEE
	var span: float = CEILING_LINEAR - LIMITER_KNEE - 0.002
	for i: int in range(L.size()):
		var xl: float = L[i] * g
		var xr: float = R[i] * g
		var al: float = absf(xl)
		var ar: float = absf(xr)
		if al > knee:
			xl = signf(xl) * (knee + span * tanh((al - knee) / span))
		if ar > knee:
			xr = signf(xr) * (knee + span * tanh((ar - knee) / span))
		if not is_finite(xl):
			xl = 0.0
		if not is_finite(xr):
			xr = 0.0
		L[i] = xl
		R[i] = xr


static func _lr_to_frames(L: PackedFloat32Array, R: PackedFloat32Array) -> PackedVector2Array:
	var n: int = L.size()
	var out := PackedVector2Array()
	out.resize(n)
	for i: int in range(n):
		out[i] = Vector2(L[i], R[i])
	return out


## 16-bit stereo WAV with gain + the soft-knee limiter fused in (one pass); each frame is packed as
## one little-endian int32 (L low word, R high word).
static func _lr_to_wav(L: PackedFloat32Array, R: PackedFloat32Array, g: float = 1.0) -> AudioStreamWAV:
	var n: int = L.size()
	var ints := PackedInt32Array()
	ints.resize(n)
	var knee: float = LIMITER_KNEE
	var span: float = CEILING_LINEAR - LIMITER_KNEE - 0.002
	var inv_span: float = 1.0 / span
	for i: int in range(n):
		var xl: float = L[i] * g
		var xr: float = R[i] * g
		if xl > knee:
			xl = knee + span * tanh((xl - knee) * inv_span)
		elif xl < -knee:
			xl = -knee - span * tanh((-xl - knee) * inv_span)
		if xr > knee:
			xr = knee + span * tanh((xr - knee) * inv_span)
		elif xr < -knee:
			xr = -knee - span * tanh((-xr - knee) * inv_span)
		var fl: float = xl * 32767.0
		var fr: float = xr * 32767.0
		var l16: int = int(fl + 0.5) if fl >= 0.0 else int(fl - 0.5)
		var r16: int = int(fr + 0.5) if fr >= 0.0 else int(fr - 0.5)
		var w: int = (l16 & 0xFFFF) | ((r16 & 0xFFFF) << 16)
		if w >= 0x80000000:
			w -= 0x100000000
		ints[i] = w
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = SAMPLE_RATE
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = ints.to_byte_array()
	return wav


static func _saturate(L: PackedFloat32Array, R: PackedFloat32Array, drive: float) -> void:
	var peak: float = 0.0
	for i: int in range(L.size()):
		peak = maxf(peak, maxf(absf(L[i]), absf(R[i])))
	if peak < 1e-7:
		return
	var pre: float = drive / peak
	var post: float = 1.0 / tanh(drive)
	for i: int in range(L.size()):
		L[i] = tanh(L[i] * pre) * post
		R[i] = tanh(R[i] * pre) * post



# ------------------------------------------------------------------------------
# DSP primitives (all add into L/R in place; parameters are Dictionaries)
# ------------------------------------------------------------------------------
# Common keys: t0 (start s), a (amp), att (linear attack s), hold (s), dec (exp decay tau s),
# dur (max layer length s), pan (-1..1), k ("d" decay-scaled [default], "t" transient-scaled,
# "f" fixed). Every layer ends with a 4 ms linear release so nothing is truncated with a click.

static func _pf(p: Dictionary, key: String, def: float) -> float:
	return float(p[key]) if p.has(key) else def


static func _pan_gains(pan: float) -> Vector2:
	var ang: float = (clampf(pan, -1.0, 1.0) + 1.0) * PI * 0.25
	return Vector2(cos(ang), sin(ang)) * 1.4142136


static func _dscale(v: SfxVariant, p: Dictionary) -> float:
	var kind: String = String(p.get("k", "d"))
	if kind == "t":
		return v.trans
	if kind == "f":
		return 1.0
	return v.decay


## Oscillator layer. Keys: f, f1, sw (exponential glide tau toward f1; works up or down),
## h2/h3/h4 (harmonic amps, scaled by sqrt(bright)), fmr/fmi/fmt (FM ratio, index, index tau),
## am_f/am_d (tremolo), vib_f/vib_d (vibrato, fraction), det (cents L/R detune), np (no pitch var).
static func _tone(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, p: Dictionary) -> void:
	var n: int = L.size()
	var pm: float = 1.0 if bool(p.get("np", false)) else v.pitch
	var fbase: float = _pf(p, "f", 440.0)
	var f0: float = fbase * pm
	var f1: float = _pf(p, "f1", fbase) * pm
	var sw: float = maxf(_pf(p, "sw", 0.05), 0.0005)
	var a: float = _pf(p, "a", 0.5)
	var ds: float = _dscale(v, p)
	var att: float = maxf(_pf(p, "att", 0.002), 0.0002)
	var hold: float = maxf(_pf(p, "hold", 0.0), 0.0) * ds
	var dec: float = maxf(_pf(p, "dec", 0.2) * ds, 0.001)
	var i0: int = int(maxf(_pf(p, "t0", 0.0), 0.0) * SAMPLE_RATE_F)
	if i0 >= n - 8:
		return
	var life: float = att + hold + dec * 6.9  # layer cut at -60 dB (4 ms release ramp hides the cut)
	var dur: float = _pf(p, "dur", -1.0)
	if dur > 0.0:
		life = minf(life, dur)
	var span: int = mini(n - i0, int(life * SAMPLE_RATE_F))
	if span < 8:
		return
	var fmax: float = maxf(f0, f1)
	var sb: float = sqrt(maxf(v.bright, 0.05))
	var nyq: float = 0.45 * SAMPLE_RATE_F
	var h2: float = _pf(p, "h2", 0.0) * sb if fmax * 2.0 < nyq else 0.0
	var h3: float = _pf(p, "h3", 0.0) * sb if fmax * 3.0 < nyq else 0.0
	var h4: float = _pf(p, "h4", 0.0) * sb if fmax * 4.0 < nyq else 0.0
	var has_h: bool = h2 != 0.0 or h3 != 0.0 or h4 != 0.0
	var fmr: float = _pf(p, "fmr", 1.0)
	var idx: float = _pf(p, "fmi", 0.0) * sb
	var cfm: float = exp(-INV_SR / maxf(_pf(p, "fmt", 10.0) * ds, 0.0005))
	var am_d: float = clampf(_pf(p, "am_d", 0.0), 0.0, 1.0)
	var am_inc: float = TAU * _pf(p, "am_f", 0.0) * INV_SR
	var vib_d: float = _pf(p, "vib_d", 0.0)
	var vib_inc: float = TAU * _pf(p, "vib_f", 0.0) * INV_SR
	var det: float = _pf(p, "det", 0.0)
	var stereo_det: bool = absf(det) > 0.01
	var dl: float = pow(2.0, -det / 2400.0)
	var dr: float = pow(2.0, det / 2400.0)
	var g: Vector2 = _pan_gains(_pf(p, "pan", 0.0)) * a
	var csw: float = exp(-INV_SR / sw)
	var fdiff: float = f0 - f1
	var att_n: int = maxi(1, int(att * SAMPLE_RATE_F))
	var hold_end: int = att_n + int(hold * SAMPLE_RATE_F)
	var cdec: float = exp(-INV_SR / dec)
	var rel_n: int = maxi(1, mini(int(0.004 * SAMPLE_RATE_F), span >> 1))
	var rel_start: int = span - rel_n
	var ed: float = 1.0
	# Phases are kept in sine-table units (cycles * SIN_TBL_N); harmonics index the same table at 2x/3x/4x.
	var tbl: PackedFloat32Array = _sin_tbl
	var tn: float = float(SIN_TBL_N)
	var k_inc: float = tn * INV_SR
	var fm_k: float = tn / TAU
	var vib_tinc: float = vib_inc * fm_k
	var am_tinc: float = am_inc * fm_k
	var g_l: float = g.x
	var g_r: float = g.y
	var inv_att: float = 1.0 / float(att_n)
	var inv_rel: float = 1.0 / float(rel_n)
	var phl: float = 0.0
	var phr: float = 0.0
	var mph: float = 0.0
	var amph: float = 0.0
	var vph: float = 0.0
	for j: int in range(span):
		var f: float = f1 + fdiff
		fdiff *= csw
		if vib_d != 0.0:
			f *= 1.0 + vib_d * tbl[int(vph) & SIN_TBL_MASK]
			vph += vib_tinc
		var inc: float = f * k_inc
		var fm: float = 0.0
		if idx > 0.0001:
			fm = idx * fm_k * tbl[int(mph) & SIN_TBL_MASK]
			mph += inc * fmr
			idx *= cfm
		var ip: int = int(phl + fm)
		var s: float = tbl[ip & SIN_TBL_MASK]
		if has_h:
			s += h2 * tbl[(ip * 2) & SIN_TBL_MASK] + h3 * tbl[(ip * 3) & SIN_TBL_MASK] + h4 * tbl[(ip * 4) & SIN_TBL_MASK]
		phl += inc * dl
		var sr: float = s
		if stereo_det:
			var ipr: int = int(phr + fm)
			sr = tbl[ipr & SIN_TBL_MASK]
			if has_h:
				sr += h2 * tbl[(ipr * 2) & SIN_TBL_MASK] + h3 * tbl[(ipr * 3) & SIN_TBL_MASK] + h4 * tbl[(ipr * 4) & SIN_TBL_MASK]
			phr += inc * dr
		var env: float
		if j < att_n:
			env = float(j) * inv_att
		elif j < hold_end:
			env = 1.0
		else:
			ed *= cdec
			env = ed
		if j > rel_start:
			env *= float(span - j) * inv_rel
		if am_d > 0.0:
			env *= 1.0 - am_d * (0.5 + 0.5 * tbl[int(amph) & SIN_TBL_MASK])
			amph += am_tinc
		var ii: int = i0 + j
		L[ii] += s * env * g_l
		R[ii] += sr * env * g_r


## Filtered noise layer. Keys: m (raw|lp|bp|hp, TPT state-variable filter), fc, fc1, fsw (cutoff
## glide tau), q, w (stereo decorrelation 0..1), ca (variant noise-colour amount, default 1),
## nb (cutoff ignores variant brightness), am_f/am_d.
static func _noise(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, p: Dictionary) -> void:
	var n: int = L.size()
	var a: float = _pf(p, "a", 0.5)
	var ds: float = _dscale(v, p)
	var att: float = maxf(_pf(p, "att", 0.001), 0.0002)
	var hold: float = maxf(_pf(p, "hold", 0.0), 0.0) * ds
	var dec: float = maxf(_pf(p, "dec", 0.1) * ds, 0.0005)
	var i0: int = int(maxf(_pf(p, "t0", 0.0), 0.0) * SAMPLE_RATE_F)
	if i0 >= n - 8:
		return
	var life: float = att + hold + dec * 6.9  # layer cut at -60 dB (4 ms release ramp hides the cut)
	var dur: float = _pf(p, "dur", -1.0)
	if dur > 0.0:
		life = minf(life, dur)
	var span: int = mini(n - i0, int(life * SAMPLE_RATE_F))
	if span < 8:
		return
	var mode_s: String = String(p.get("m", "lp"))
	var mode_i: int = 1
	if mode_s == "raw":
		mode_i = 0
	elif mode_s == "bp":
		mode_i = 2
	elif mode_s == "hp":
		mode_i = 3
	var bm: float = 1.0 if bool(p.get("nb", false)) else v.bright
	var fcb: float = _pf(p, "fc", 1000.0)
	var fc0: float = fcb * bm
	var fc1: float = _pf(p, "fc1", fcb) * bm
	var cf: float = exp(-INV_SR / maxf(_pf(p, "fsw", 0.05) * ds, 0.0005))
	var fdiff: float = fc0 - fc1
	var kq: float = 1.0 / maxf(_pf(p, "q", 0.707), 0.3)
	var w: float = clampf(_pf(p, "w", 0.0), 0.0, 1.0)
	var wl: float = 1.0 - w
	var ca: float = clampf(_pf(p, "ca", 1.0) * v.color, -0.95, 1.5)
	var am_d: float = clampf(_pf(p, "am_d", 0.0), 0.0, 1.0)
	var am_inc: float = TAU * _pf(p, "am_f", 0.0) * INV_SR
	var g: Vector2 = _pan_gains(_pf(p, "pan", 0.0)) * a
	var att_n: int = maxi(1, int(att * SAMPLE_RATE_F))
	var hold_end: int = att_n + int(hold * SAMPLE_RATE_F)
	var cdec: float = exp(-INV_SR / dec)
	var rel_n: int = maxi(1, mini(int(0.004 * SAMPLE_RATE_F), span >> 1))
	var rel_start: int = span - rel_n
	var ed: float = 1.0
	var amph: float = 0.0
	var s1: int = v.next_seed()
	var s2: int = v.next_seed()
	var a1: float = 0.0
	var a2: float = 0.0
	var a3: float = 0.0
	var ic1l: float = 0.0
	var ic2l: float = 0.0
	var ic1r: float = 0.0
	var ic2r: float = 0.0
	var cl: float = 0.0
	var cr: float = 0.0
	var inv_n: float = 1.0 / 1073741824.0
	var fmaxc: float = 0.45 * SAMPLE_RATE_F
	for j: int in range(span):
		if (j & 15) == 0 and mode_i > 0:
			var fc: float = clampf(fc1 + fdiff, 20.0, fmaxc)
			var gg: float = tan(PI * fc * INV_SR)
			a1 = 1.0 / (1.0 + gg * (gg + kq))
			a2 = gg * a1
			a3 = gg * a2
		fdiff *= cf
		s1 = (s1 * 1103515245 + 12345) & 0x7fffffff
		var xl: float = float(s1) * inv_n - 1.0
		var xr: float = xl
		if w > 0.0:
			s2 = (s2 * 1103515245 + 12345) & 0x7fffffff
			xr = xl * wl + (float(s2) * inv_n - 1.0) * w
		if ca != 0.0:
			cl += 0.12 * (xl - cl)
			cr += 0.12 * (xr - cr)
			if ca > 0.0:
				xl += ca * (xl - cl)
				xr += ca * (xr - cr)
			else:
				xl = xl * (1.0 + ca) - ca * cl * 2.6
				xr = xr * (1.0 + ca) - ca * cr * 2.6
		var yl: float = xl
		var yr: float = xr
		if mode_i > 0:
			var v3: float = xl - ic2l
			var v1: float = a1 * ic1l + a2 * v3
			var v2: float = ic2l + a2 * ic1l + a3 * v3
			ic1l = 2.0 * v1 - ic1l
			ic2l = 2.0 * v2 - ic2l
			if mode_i == 1:
				yl = v2
			elif mode_i == 2:
				yl = v1 * kq
			else:
				yl = xl - kq * v1 - v2
			if w > 0.0:
				var v3r: float = xr - ic2r
				var v1r: float = a1 * ic1r + a2 * v3r
				var v2r: float = ic2r + a2 * ic1r + a3 * v3r
				ic1r = 2.0 * v1r - ic1r
				ic2r = 2.0 * v2r - ic2r
				if mode_i == 1:
					yr = v2r
				elif mode_i == 2:
					yr = v1r * kq
				else:
					yr = xr - kq * v1r - v2r
			else:
				yr = yl
		var env: float
		if j < att_n:
			env = float(j) / float(att_n)
		elif j < hold_end:
			env = 1.0
		else:
			ed *= cdec
			env = ed
		if j > rel_start:
			env *= float(span - j) / float(rel_n)
		if am_d > 0.0:
			env *= 1.0 - am_d * (0.5 + 0.5 * sin(amph))
			amph += am_inc
		var ii: int = i0 + j
		L[ii] += yl * env * g.x
		R[ii] += yr * env * g.y


## Bank of damped resonators (struck metal / glass / wood / bells).
## parts: [[freq, amp, tau], ...]; spr: stereo spread; ij: per-variant inharmonic jitter.
static func _modal(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, p: Dictionary) -> void:
	var n: int = L.size()
	var i0: int = int(maxf(_pf(p, "t0", 0.0), 0.0) * SAMPLE_RATE_F)
	if i0 >= n - 8:
		return
	var a: float = _pf(p, "a", 0.5)
	var spr: float = _pf(p, "spr", 0.2)
	var ij: float = _pf(p, "ij", 0.01)
	var ds: float = _dscale(v, p)
	var pm: float = 1.0 if bool(p.get("np", false)) else v.pitch
	var bl: float = maxf(v.bright, 0.05)
	var parts: Array = p.get("parts", [])
	for pi: int in range(parts.size()):
		var pt: Array = parts[pi]
		var f: float = float(pt[0]) * pm * (1.0 + v.r(-ij, ij))
		if f >= 0.45 * SAMPLE_RATE_F or f < 20.0:
			continue
		var oct: float = clampf(log(f / 1000.0) / log(2.0), -2.0, 3.0)
		var amp: float = float(pt[1]) * a * pow(bl, oct * 0.35)
		var tau: float = maxf(float(pt[2]) * ds, 0.002)
		var span: int = mini(n - i0, int(tau * 9.2 * SAMPLE_RATE_F))
		if span < 4:
			continue
		var side: float = 1.0 if (pi & 1) == 0 else -1.0
		var g: Vector2 = _pan_gains(spr * side * v.r(0.4, 1.0)) * amp
		var wv: float = TAU * f * INV_SR
		var r: float = exp(-INV_SR / tau)
		var c1: float = 2.0 * r * cos(wv)
		var c2: float = r * r
		var y2: float = 0.0
		var y1: float = r * sin(wv)
		var rel_n: int = maxi(1, mini(int(0.004 * SAMPLE_RATE_F), span >> 1))
		var rel_start: int = span - rel_n
		for j: int in range(1, span):
			var e: float = 1.0
			if j > rel_start:
				e = float(span - j) / float(rel_n)
			var ii: int = i0 + j
			L[ii] += y1 * g.x * e
			R[ii] += y1 * g.y * e
			var y0: float = c1 * y1 - c2 * y2
			y2 = y1
			y1 = y0


## Random filtered micro-bursts (electric arcs, ice crackle, paper flutter, debris, ratchets).
## Keys: rate -> rate1 (bursts/s, linear over the layer), bt (burst tau, scaled by transient),
## fc, q, m (filter), w (random pan spread per burst), plus the common envelope keys.
static func _crackle(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, p: Dictionary) -> void:
	var n: int = L.size()
	var i0: int = int(maxf(_pf(p, "t0", 0.0), 0.0) * SAMPLE_RATE_F)
	if i0 >= n - 8:
		return
	var ds: float = _dscale(v, p)
	var span: int = mini(n - i0, int(maxf(_pf(p, "dur", 0.3), 0.005) * ds * SAMPLE_RATE_F))
	if span < 8:
		return
	var a: float = _pf(p, "a", 0.4)
	var rate0: float = _pf(p, "rate", 60.0)
	var rate1: float = _pf(p, "rate1", rate0)
	var att: float = maxf(_pf(p, "att", 0.001), 0.0002)
	var hold: float = maxf(_pf(p, "hold", 0.0), 0.0) * ds
	var dec: float = maxf(_pf(p, "dec", 10.0) * ds, 0.001)
	var bt: float = maxf(_pf(p, "bt", 0.003) * v.trans, 0.0003)
	var fc: float = clampf(_pf(p, "fc", 3000.0) * v.bright, 40.0, 0.45 * SAMPLE_RATE_F)
	var kq: float = 1.0 / maxf(_pf(p, "q", 1.0), 0.3)
	var mode_s: String = String(p.get("m", "bp"))
	var w: float = clampf(_pf(p, "w", 0.6), 0.0, 1.0)
	var gg: float = tan(PI * fc * INV_SR)
	var a1: float = 1.0 / (1.0 + gg * (gg + kq))
	var a2: float = gg * a1
	var a3: float = gg * a2
	var ic1: float = 0.0
	var ic2: float = 0.0
	var cb: float = exp(-INV_SR / bt)
	var att_n: int = maxi(1, int(att * SAMPLE_RATE_F))
	var hold_end: int = att_n + int(hold * SAMPLE_RATE_F)
	var cdec: float = exp(-INV_SR / dec)
	var rel_n: int = maxi(1, mini(int(0.006 * SAMPLE_RATE_F), span >> 1))
	var rel_start: int = span - rel_n
	var ed: float = 1.0
	var s1: int = v.next_seed()
	var s2: int = v.next_seed()
	var inv_n: float = 1.0 / 1073741824.0
	var inv_31: float = 1.0 / 2147483648.0
	var bamp: float = 0.0
	var gl: float = a
	var gr: float = a
	var inv_span: float = 1.0 / float(span)
	for j: int in range(span):
		var rate: float = rate0 + (rate1 - rate0) * float(j) * inv_span
		s2 = (s2 * 1103515245 + 12345) & 0x7fffffff
		if float(s2) * inv_31 < rate * INV_SR:
			s2 = (s2 * 1103515245 + 12345) & 0x7fffffff
			bamp = 0.35 + 0.65 * float(s2) * inv_31
			s2 = (s2 * 1103515245 + 12345) & 0x7fffffff
			var pg: Vector2 = _pan_gains(w * (float(s2) * inv_31 * 2.0 - 1.0)) * a
			gl = pg.x
			gr = pg.y
		s1 = (s1 * 1103515245 + 12345) & 0x7fffffff
		var x: float = float(s1) * inv_n - 1.0
		var v3: float = x - ic2
		var v1: float = a1 * ic1 + a2 * v3
		var v2: float = ic2 + a2 * ic1 + a3 * v3
		ic1 = 2.0 * v1 - ic1
		ic2 = 2.0 * v2 - ic2
		var y: float
		if mode_s == "lp":
			y = v2
		elif mode_s == "hp":
			y = x - kq * v1 - v2
		else:
			y = v1 * kq
		var env: float
		if j < att_n:
			env = float(j) / float(att_n)
		elif j < hold_end:
			env = 1.0
		else:
			ed *= cdec
			env = ed
		if j > rel_start:
			env *= float(span - j) / float(rel_n)
		var s: float = y * bamp * env
		bamp *= cb
		var ii: int = i0 + j
		L[ii] += s * gl
		R[ii] += s * gr


static func _click(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, t0: float, a: float, fc: float, tau: float) -> void:
	_noise(L, R, v, {"t0": t0, "a": a, "m": "bp", "fc": fc, "q": 1.2, "att": 0.0003, "dec": tau, "k": "t", "w": 0.2})
	_modal(L, R, v, {"t0": t0, "a": a * 0.35, "parts": [[fc * 0.62, 1.0, tau * 2.5], [fc * 1.37, 0.6, tau * 1.6]], "spr": 0.2, "k": "t"})


static func _thump(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, t0: float, a: float, f0: float, f1: float, dec: float) -> void:
	_tone(L, R, v, {"t0": t0, "a": a, "f": f0, "f1": f1, "sw": dec * 0.35, "att": 0.0015, "dec": dec, "h2": 0.25})
	_noise(L, R, v, {"t0": t0, "a": a * 0.3, "m": "lp", "fc": f0 * 4.0, "att": 0.0005, "dec": dec * 0.4, "k": "t"})


static func _whoosh(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, t0: float, dur: float, a: float, fc0: float, fc1: float) -> void:
	_noise(L, R, v, {"t0": t0, "a": a, "m": "bp", "fc": fc0, "fc1": fc1, "fsw": dur * 0.5, "q": 1.1,
		"att": dur * 0.45, "dec": dur * 0.3, "w": 0.6})


static func _beep(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, t0: float, f: float, hold: float, a: float) -> void:
	_tone(L, R, v, {"t0": t0, "a": a, "f": f, "att": 0.002, "hold": hold, "dec": 0.025, "h3": 0.18, "k": "f"})


static func _toot(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, t0: float, f: float, hold: float, dec: float, a: float) -> void:
	_tone(L, R, v, {"t0": t0, "a": a, "f": f, "att": 0.02, "hold": hold, "dec": dec, "h2": 0.14, "h3": 0.05,
		"vib_f": 5.5, "vib_d": 0.005, "k": "f"})
	_noise(L, R, v, {"t0": t0, "a": a * 0.45, "m": "bp", "fc": f * v.pitch, "q": 7.0, "nb": true, "att": 0.02,
		"hold": hold, "dec": dec, "w": 0.3, "k": "f"})
	_noise(L, R, v, {"t0": t0, "a": a * 0.08, "m": "hp", "fc": 3500.0, "att": 0.01, "hold": hold, "dec": dec * 0.7, "w": 0.7, "k": "f"})


# ------------------------------------------------------------------------------
# Recipes
# ------------------------------------------------------------------------------

static func _dispatch_boiler(id: StringName, L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	var s: String = String(id)
	match s:
		"wpn_zucrow_carbine_fire":
			_r_carbine_fire(L, R, v)
		"wpn_coil_nailer_2k1_fire":
			_r_nailer_fire(L, R, v)
		"wpn_coil_nailer_2k1_alt_fire":
			_r_nailer_alt(L, R, v)
		"wpn_cryo_scatter_12_fire":
			_r_cryo_fire(L, R, v)
		"wpn_tesla_arc_rifle_fire":
			_r_tesla_fire(L, R, v)
		"wpn_tesla_arc_rifle_charge":
			_r_tesla_charge(L, R, v)
		"wpn_slide_rule_sidearm_fire":
			_r_slide_rule_fire(L, R, v)
		"wpn_grade_curve_revolver_fire":
			_r_revolver_fire(L, R, v)
		"wpn_train_whistle_cannon_fire":
			_r_whistle_fire(L, R, v, 1.0)
		"wpn_train_whistle_cannon_fire_full":
			_r_whistle_fire_full(L, R, v)
		"wpn_train_whistle_cannon_charge":
			_r_whistle_charge(L, R, v)
		"wpn_lorentz_railgun_fire":
			_r_railgun_fire(L, R, v)
		"wpn_lorentz_railgun_charge":
			_r_railgun_charge(L, R, v)
		"wpn_tailgate_grill_fire":
			_r_grill_fire(L, R, v)
		"wpn_drum_mortar_fire":
			_r_mortar_fire(L, R, v)
		"wpn_drum_mortar_impact":
			_r_mortar_impact(L, R, v)
		"wpn_boilermaker_sledge_fire":
			_r_sledge_fire(L, R, v)
		"wpn_boilermaker_sledge_charge":
			_r_sledge_charge(L, R, v)
		"wpn_boilermaker_sledge_impact":
			_r_sledge_impact(L, R, v)
		"wpn_unfinished_p_boomerang_fire":
			_r_boomerang_fire(L, R, v)
		"wpn_unfinished_p_boomerang_impact":
			_r_boomerang_impact(L, R, v)
		"wpn_unfinished_p_boomerang_catch":
			_r_boomerang_catch(L, R, v)
		"wpn_pete_bot_drone_fire":
			_r_pete_fire(L, R, v)
		"wpn_pete_bot_drone_equip":
			_r_pete_equip(L, R, v)
		"wpn_textbook_grenade_fire":
			_r_textbook_fire(L, R, v)
		"wpn_textbook_grenade_impact":
			_r_textbook_impact(L, R, v)
		"wpn_bluelight_emp_fire":
			_r_emp_fire(L, R, v)
		"wpn_bluelight_emp_impact":
			_r_emp_impact(L, R, v)
		"wpn_detour_wall_fire":
			_r_detour_wall(L, R, v)
		"ui_hover":
			_r_ui_hover(L, R, v)
		"ui_confirm":
			_r_ui_confirm(L, R, v)
		"ui_back":
			_r_ui_back(L, R, v)
		"ui_buy":
			_r_ui_buy(L, R, v)
		"ui_deny":
			_r_ui_deny(L, R, v)
		"ui_ready":
			_r_ui_ready(L, R, v)
		"pickup_bb":
			_r_pickup_bb(L, R, v)
		"pickup_ammo":
			_r_pickup_ammo(L, R, v)
		"pickup_health":
			_r_pickup_health(L, R, v)
		"revive_tick":
			_r_revive_tick(L, R, v)
		"revive_done":
			_r_revive_done(L, R, v)
		"player_downed_sting":
			_r_downed_sting(L, R, v)
		"enemy_hit_hull":
			_r_hit_hull(L, R, v)
		"enemy_hit_shield":
			_r_hit_shield(L, R, v)
		"shield_break":
			_r_shield_break(L, R, v)
		"explosion_small":
			_r_explosion(L, R, v, 0.6)
		"explosion_large":
			_r_explosion(L, R, v, 1.25)
		"capture_tick":
			_r_capture_tick(L, R, v)
		"capture_complete":
			_r_capture_complete(L, R, v)
		"boss_roar_generic":
			_r_boss_roar(L, R, v)
		"pa_chime":
			_r_pa_chime(L, R, v)
		"bell_toll":
			_r_bell_toll(L, R, v)
		"wpn_hit_world":
			_r2_wpn_hit_world(L, R, v)
		"wpn_kill_confirm":
			_r2_wpn_kill_confirm(L, R, v)
		"wpn_gadget_throw":
			_r2_wpn_gadget_throw(L, R, v)
		"wpn_gadget_denied":
			_r2_wpn_gadget_denied(L, R, v)
		"wpn_explosion":
			_r2_wpn_explosion(L, R, v)
		"wpn_carbine_tail":
			_r2_wpn_carbine_tail(L, R, v)
		"wpn_carbine_ping":
			_r2_wpn_carbine_ping(L, R, v)
		"wpn_nailer_chain":
			_r2_wpn_nailer_chain(L, R, v)
		"wpn_cryo_pump":
			_r2_wpn_cryo_pump(L, R, v)
		"wpn_cryo_shatter":
			_r2_wpn_cryo_shatter(L, R, v)
		"wpn_tesla_loop":
			_r2_wpn_tesla_loop(L, R, v)
		"wpn_tesla_stun":
			_r2_wpn_tesla_stun(L, R, v)
		"wpn_revolver_curve":
			_r2_wpn_revolver_curve(L, R, v)
		"wpn_revolver_stamp":
			_r2_wpn_revolver_stamp(L, R, v)
		"wpn_revolver_spin":
			_r2_wpn_revolver_spin(L, R, v)
		"wpn_sonic_drone_crash":
			_r2_wpn_sonic_drone_crash(L, R, v)
		"wpn_sonic_charge_regen":
			_r2_wpn_sonic_charge_regen(L, R, v)
		"wpn_rail_overcharge":
			_r2_wpn_rail_overcharge(L, R, v)
		"wpn_rail_sticky":
			_r2_wpn_rail_sticky(L, R, v)
		"wpn_grill_loop":
			_r2_wpn_grill_loop(L, R, v)
		"wpn_grill_ignite":
			_r2_wpn_grill_ignite(L, R, v)
		"wpn_grill_sizzle":
			_r2_wpn_grill_sizzle(L, R, v)
		"wpn_grill_briquette":
			_r2_wpn_grill_briquette(L, R, v)
		"wpn_grill_sputter":
			_r2_wpn_grill_sputter(L, R, v)
		"mortar_whistle":
			_r2_mortar_whistle(L, R, v)
		"wpn_drum_boom":
			_r2_wpn_drum_boom(L, R, v)
		"wpn_sledge_rivet":
			_r2_wpn_sledge_rivet(L, R, v)
		"wpn_boomerang_whistle":
			_r2_wpn_boomerang_whistle(L, R, v)
		"wpn_boomerang_catch_perfect":
			_r2_wpn_boomerang_catch_perfect(L, R, v)
		"wpn_petebot_deploy":
			_r2_wpn_petebot_deploy(L, R, v)
		"wpn_petebot_taunt":
			_r2_wpn_petebot_taunt(L, R, v)
		"wpn_petebot_hammer":
			_r2_wpn_petebot_hammer(L, R, v)
		"wpn_petebot_destroyed":
			_r2_wpn_petebot_destroyed(L, R, v)
		"wpn_petebot_ready":
			_r2_wpn_petebot_ready(L, R, v)
		"wpn_textbook_bounce":
			_r2_wpn_textbook_bounce(L, R, v)
		"wpn_textbook_pages":
			_r2_wpn_textbook_pages(L, R, v)
		"wpn_emp_beep":
			_r2_wpn_emp_beep(L, R, v)
		"wpn_emp_strobe":
			_r2_wpn_emp_strobe(L, R, v)
		"wpn_detour_thunk":
			_r2_wpn_detour_thunk(L, R, v)
		"wpn_detour_blink":
			_r2_wpn_detour_blink(L, R, v)
		"wpn_detour_hit":
			_r2_wpn_detour_hit(L, R, v)
		"wpn_detour_stun":
			_r2_wpn_detour_stun(L, R, v)
		"wpn_detour_collapse":
			_r2_wpn_detour_collapse(L, R, v)
		"wpn_sliderule_refund":
			_r2_wpn_sliderule_refund(L, R, v)
		"enemy_shoot":
			_r2_enemy_shoot(L, R, v)
		"enemy_laser_charge":
			_r2_enemy_laser_charge(L, R, v)
		"hound_pounce":
			_r2_hound_pounce(L, R, v)
		"shield_up":
			_r2_shield_up(L, R, v)
		"dozer_charge":
			_r2_dozer_charge(L, R, v)
		"leafblower_loop":
			_r2_leafblower_loop(L, R, v)
		"minigun":
			_r2_minigun(L, R, v)
		"sniper_charge":
			_r2_sniper_charge(L, R, v)
		"boss_slam":
			_r2_boss_slam(L, R, v)
		"boss_alarm":
			_r2_boss_alarm(L, R, v)
		"wipe_sting":
			_r2_wipe_sting(L, R, v)
		"vehicle_horn":
			_r2_vehicle_horn(L, R, v)
		"vehicle_brake_screech":
			_r2_vehicle_brake_screech(L, R, v)
		"vehicle_skid":
			_r2_vehicle_skid(L, R, v)
		"vehicle_impact":
			_r2_vehicle_impact(L, R, v)
		"bus_door_open":
			_r2_bus_door_open(L, R, v)
		"bus_door_close":
			_r2_bus_door_close(L, R, v)
		"bus_kneel_hiss":
			_r2_bus_kneel_hiss(L, R, v)
		"delivery_bot_chirp":
			_r2_delivery_bot_chirp(L, R, v)
		"vehicle_hazard_tick":
			_r2_vehicle_hazard_tick(L, R, v)
		"ui_toast":
			_r2_ui_toast(L, R, v)
		"ui_tab":
			_r2_ui_tab(L, R, v)
		"cine_grate_clang":
			_r2_cine_grate_clang(L, R, v)
		"cine_radio_static":
			_r2_cine_radio_static(L, R, v)
		"cine_carillon":
			_r2_cine_carillon(L, R, v)
		"train_whistle_steam":
			_r2_train_whistle_steam(L, R, v)
		"train_bell":
			_r2_train_bell(L, R, v)
		"train_chuff":
			_r2_train_chuff(L, R, v)
		_:
			_r_foley_or_fallback(s, L, R, v)


static func _r_foley_or_fallback(s: String, L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	var dur: float = float(L.size()) * INV_SR
	for suffix: String in ["_reload", "_equip", "_empty"]:
		if s.begins_with("wpn_") and s.ends_with(suffix):
			var wkey: StringName = StringName(s.substr(4, s.length() - 4 - suffix.length()))
			var fol: Dictionary = WEAPON_FOLEY.get(wkey, WEAPON_FOLEY[&"generic"])
			if suffix == "_reload":
				_r_reload(L, R, v, fol, dur)
			elif suffix == "_equip":
				_r_equip(L, R, v, fol, dur)
			else:
				_r_empty(L, R, v, fol, dur)
			return
	# Generic blip.
	_tone(L, R, v, {"a": 0.5, "f": 880.0, "att": 0.002, "dec": 0.06, "h2": 0.2})


# --- Weapons -------------------------------------------------------------------

static func _r_carbine_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Punchy synth thump: pitched kick + FM zap + crack + short room tail.
	_tone(L, R, v, {"a": 0.9, "f": 185.0, "f1": 52.0, "sw": 0.022, "att": 0.001, "dec": 0.075, "h2": 0.3, "h3": 0.08})
	_tone(L, R, v, {"a": 0.32, "f": 1500.0, "f1": 280.0, "sw": 0.028, "att": 0.0008, "dec": 0.045,
		"fmr": 1.5, "fmi": 3.0, "fmt": 0.03, "det": 9.0})
	_noise(L, R, v, {"a": 0.55, "m": "hp", "fc": 2600.0, "att": 0.0004, "dec": 0.011, "k": "t", "w": 0.3})
	_noise(L, R, v, {"a": 0.4, "m": "bp", "fc": 950.0, "fc1": 280.0, "fsw": 0.05, "q": 0.8, "dec": 0.055, "w": 0.4})
	_noise(L, R, v, {"a": 0.11, "m": "lp", "fc": 650.0, "att": 0.012, "dec": 0.12, "w": 0.85})


static func _r_nailer_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Sharp TCHK + copper ping.
	_click(L, R, v, 0.0, 0.75, 4200.0, 0.005)
	_noise(L, R, v, {"a": 0.5, "m": "hp", "fc": 5200.0, "att": 0.0003, "dec": 0.007, "k": "t", "w": 0.3})
	_thump(L, R, v, 0.0, 0.5, 230.0, 95.0, 0.03)
	_click(L, R, v, 0.018 * v.trans, 0.35, 2600.0, 0.004)
	_modal(L, R, v, {"t0": 0.006, "a": 0.4, "spr": 0.3, "ij": 0.012,
		"parts": [[2960.0, 0.9, 0.09], [4430.0, 0.55, 0.06], [6120.0, 0.35, 0.04], [1480.0, 0.25, 0.11]]})


static func _r_nailer_alt(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Arc burst: crackle + FM zap + 120 Hz buzz + thump.
	_crackle(L, R, v, {"a": 0.55, "dur": 0.45, "rate": 140.0, "rate1": 35.0, "fc": 3600.0, "q": 1.4, "bt": 0.0025,
		"dec": 0.22, "w": 0.8})
	_tone(L, R, v, {"a": 0.22, "f": 120.0, "np": true, "att": 0.004, "hold": 0.08, "dec": 0.12,
		"h2": 0.7, "h3": 0.55, "h4": 0.4, "am_f": 30.0, "am_d": 0.4})
	_tone(L, R, v, {"a": 0.32, "f": 2500.0, "f1": 520.0, "sw": 0.05, "dec": 0.08, "fmr": 2.2, "fmi": 4.0, "fmt": 0.05,
		"det": 12.0})
	_thump(L, R, v, 0.0, 0.55, 170.0, 60.0, 0.06)
	_noise(L, R, v, {"a": 0.45, "m": "hp", "fc": 3000.0, "dec": 0.008, "k": "t"})


static func _r_cryo_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Shotgun boom + LN2 hiss + ice crack.
	_thump(L, R, v, 0.0, 0.85, 140.0, 44.0, 0.11)
	_noise(L, R, v, {"a": 0.6, "m": "bp", "fc": 1300.0, "fc1": 380.0, "fsw": 0.06, "q": 0.7, "dec": 0.07, "w": 0.5})
	_noise(L, R, v, {"a": 0.5, "m": "hp", "fc": 2500.0, "dec": 0.009, "k": "t"})
	_noise(L, R, v, {"a": 0.34, "m": "hp", "fc": 6200.0, "fc1": 4200.0, "fsw": 0.25, "att": 0.012, "hold": 0.06,
		"dec": 0.2, "w": 0.9})
	_crackle(L, R, v, {"t0": 0.045, "a": 0.38, "dur": 0.45, "rate": 70.0, "rate1": 12.0, "fc": 5200.0, "q": 2.5,
		"bt": 0.004, "dec": 0.25, "w": 0.9})
	_modal(L, R, v, {"t0": 0.055, "a": 0.22, "spr": 0.6, "ij": 0.03,
		"parts": [[3150.0, 1.0, 0.11], [4720.0, 0.7, 0.08], [7350.0, 0.4, 0.05]]})


static func _r_tesla_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Crackle + 60 Hz hum + zap.
	_tone(L, R, v, {"a": 0.3, "f": 60.0, "np": true, "att": 0.008, "hold": 0.16, "dec": 0.12,
		"h2": 0.65, "h3": 0.5, "h4": 0.35})
	_crackle(L, R, v, {"a": 0.6, "dur": 0.36, "rate": 420.0, "rate1": 70.0, "fc": 3100.0, "q": 1.1, "bt": 0.0018,
		"dec": 0.16, "w": 0.9})
	_tone(L, R, v, {"a": 0.38, "f": 3300.0, "f1": 480.0, "sw": 0.045, "att": 0.0006, "dec": 0.07,
		"fmr": 2.3, "fmi": 5.0, "fmt": 0.06, "det": 15.0})
	_noise(L, R, v, {"a": 0.55, "m": "hp", "fc": 3200.0, "dec": 0.006, "k": "t", "w": 0.4})


static func _r_tesla_charge(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.28, "f": 60.0, "np": true, "att": 0.55, "hold": 0.25, "dec": 0.08,
		"h2": 0.6, "h3": 0.45, "h4": 0.3})
	_tone(L, R, v, {"a": 0.22, "f": 300.0, "f1": 1900.0, "sw": 0.35, "att": 0.5, "hold": 0.28, "dec": 0.06,
		"h2": 0.25, "vib_f": 9.0, "vib_d": 0.01, "det": 10.0})
	_crackle(L, R, v, {"a": 0.4, "dur": 0.86, "rate": 15.0, "rate1": 260.0, "fc": 3400.0, "q": 1.2, "bt": 0.0016,
		"att": 0.5, "w": 0.9})


static func _r_slide_rule_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Dry clack (wood/plastic): click + short modal + small thump, almost no tail.
	_click(L, R, v, 0.0, 0.8, 2200.0, 0.004)
	_noise(L, R, v, {"a": 0.45, "m": "bp", "fc": 1800.0, "q": 2.0, "dec": 0.014, "k": "t"})
	_modal(L, R, v, {"a": 0.35, "spr": 0.25, "ij": 0.02,
		"parts": [[860.0, 1.0, 0.028], [1990.0, 0.8, 0.018], [3410.0, 0.5, 0.011]]})
	_thump(L, R, v, 0.0, 0.5, 135.0, 70.0, 0.035)
	_noise(L, R, v, {"a": 0.09, "m": "lp", "fc": 900.0, "att": 0.004, "dec": 0.04, "w": 0.6})


static func _r_revolver_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Heavy boom + crack + two slapbacks + rumble.
	_tone(L, R, v, {"a": 1.0, "f": 125.0, "f1": 38.0, "sw": 0.05, "att": 0.001, "dec": 0.16, "h2": 0.25, "h3": 0.08})
	_noise(L, R, v, {"a": 0.9, "m": "hp", "fc": 2000.0, "dec": 0.01, "k": "t", "w": 0.3})
	_noise(L, R, v, {"a": 0.7, "m": "lp", "fc": 1600.0, "fc1": 300.0, "fsw": 0.1, "dec": 0.09, "w": 0.4})
	var sb1: float = 0.11 + v.r(-0.012, 0.012)
	_noise(L, R, v, {"t0": sb1, "a": 0.22, "m": "bp", "fc": 720.0, "q": 0.9, "att": 0.003, "dec": 0.06, "w": 0.9})
	_noise(L, R, v, {"t0": sb1 * 2.1, "a": 0.12, "m": "bp", "fc": 560.0, "q": 0.9, "att": 0.004, "dec": 0.08, "w": 0.9})
	_noise(L, R, v, {"a": 0.3, "m": "lp", "fc": 220.0, "att": 0.02, "dec": 0.28, "w": 0.7})


static func _r_whistle_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, scale: float) -> void:
	# Train-horn B-major-ish chord (B3 D#4 F#4 G#4) + bass rumble + steam.
	var notes: Array[float] = [246.94, 311.13, 369.99, 415.30]
	var pans: Array[float] = [-0.4, 0.3, -0.15, 0.45]
	for i: int in range(notes.size()):
		_tone(L, R, v, {"a": 0.17 * scale, "f": notes[i], "att": 0.025, "hold": 0.24, "dec": 0.28,
			"h2": 0.55, "h3": 0.38, "h4": 0.22, "det": 7.0, "pan": pans[i], "vib_f": 4.8, "vib_d": 0.002})
	_thump(L, R, v, 0.0, 0.8 * scale, 75.0, 34.0, 0.32)
	_noise(L, R, v, {"a": 0.45 * scale, "m": "lp", "fc": 180.0, "att": 0.01, "dec": 0.38, "w": 0.6})
	_noise(L, R, v, {"a": 0.4 * scale, "m": "bp", "fc": 620.0, "q": 0.8, "dec": 0.06, "k": "t"})
	_noise(L, R, v, {"a": 0.15 * scale, "m": "hp", "fc": 3500.0, "att": 0.02, "dec": 0.24, "w": 0.9})


static func _r_whistle_fire_full(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Full charge: cannon blast followed by a three-note whistle motif (F5 A5 C6).
	_r_whistle_fire(L, R, v, 0.85)
	_toot(L, R, v, 0.12, 698.46, 0.12, 0.05, 0.2)
	_toot(L, R, v, 0.30, 880.0, 0.12, 0.05, 0.2)
	_toot(L, R, v, 0.48, 1046.5, 0.5, 0.22, 0.22)


static func _r_whistle_charge(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_noise(L, R, v, {"a": 0.42, "m": "bp", "fc": 800.0, "fc1": 3600.0, "fsw": 0.3, "q": 2.0, "att": 0.5, "hold": 0.08,
		"dec": 0.08, "w": 0.6, "am_f": 12.0, "am_d": 0.35})
	_tone(L, R, v, {"a": 0.16, "f": 200.0, "f1": 720.0, "sw": 0.32, "att": 0.48, "hold": 0.08, "dec": 0.07,
		"h2": 0.4, "h3": 0.2})
	_click(L, R, v, 0.0, 0.35, 1600.0, 0.004)


static func _r_railgun_charge(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Capacitor whine 500 -> 5.4 kHz.
	_tone(L, R, v, {"a": 0.3, "f": 500.0, "f1": 5600.0, "sw": 0.28, "att": 0.45, "hold": 0.1, "dec": 0.05,
		"h2": 0.18, "vib_f": 23.0, "vib_d": 0.003, "det": 6.0})
	_tone(L, R, v, {"a": 0.14, "f": 120.0, "np": true, "att": 0.3, "hold": 0.25, "dec": 0.05, "h2": 0.4, "h3": 0.3})
	_crackle(L, R, v, {"a": 0.2, "dur": 0.62, "rate": 8.0, "rate1": 220.0, "fc": 4200.0, "q": 1.5, "bt": 0.0015,
		"att": 0.4, "w": 0.8})
	_click(L, R, v, 0.0, 0.3, 3000.0, 0.003)


static func _r_railgun_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Supersonic crack + sub + ion ring + crackle trail.
	_noise(L, R, v, {"a": 1.0, "m": "hp", "fc": 2600.0, "dec": 0.008, "k": "t", "w": 0.3})
	_click(L, R, v, 0.0, 0.6, 5000.0, 0.003)
	_tone(L, R, v, {"a": 0.9, "f": 95.0, "f1": 30.0, "sw": 0.08, "att": 0.001, "dec": 0.2, "h2": 0.2})
	_modal(L, R, v, {"t0": 0.004, "a": 0.32, "spr": 0.5, "ij": 0.008,
		"parts": [[1933.0, 1.0, 0.24], [3110.0, 0.75, 0.17], [4870.0, 0.35, 0.1]]})
	_tone(L, R, v, {"a": 0.3, "f": 4200.0, "f1": 800.0, "sw": 0.06, "dec": 0.09, "fmr": 1.7, "fmi": 3.0, "fmt": 0.05,
		"det": 12.0})
	_crackle(L, R, v, {"t0": 0.04, "a": 0.3, "dur": 0.7, "rate": 160.0, "rate1": 8.0, "fc": 4600.0, "q": 1.4,
		"bt": 0.002, "dec": 0.3, "w": 0.9})
	_noise(L, R, v, {"a": 0.3, "m": "bp", "fc": 2600.0, "fc1": 600.0, "fsw": 0.15, "q": 0.9, "att": 0.005, "dec": 0.22,
		"w": 0.8})


static func _r_grill_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Flame roar + sizzle + fat pops + ignition whoosh.
	_click(L, R, v, 0.0, 0.4, 2400.0, 0.004)
	_noise(L, R, v, {"a": 0.6, "m": "lp", "fc": 700.0, "att": 0.03, "hold": 0.24, "dec": 0.14, "w": 0.6,
		"am_f": 23.0, "am_d": 0.4})
	_noise(L, R, v, {"a": 0.34, "m": "hp", "fc": 4600.0, "att": 0.02, "hold": 0.3, "dec": 0.14, "w": 0.9})
	_crackle(L, R, v, {"a": 0.42, "dur": 0.55, "rate": 32.0, "rate1": 18.0, "fc": 2500.0, "q": 2.0, "bt": 0.003,
		"dec": 0.3, "w": 0.9})
	_whoosh(L, R, v, 0.0, 0.25, 0.35, 400.0, 1600.0)


static func _r_mortar_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# BOOM-BOOM (drum hit then tube launch).
	_tone(L, R, v, {"a": 1.0, "f": 95.0, "f1": 40.0, "sw": 0.04, "att": 0.0015, "dec": 0.14, "h2": 0.3})
	_noise(L, R, v, {"a": 0.5, "m": "bp", "fc": 260.0, "q": 1.2, "dec": 0.05, "w": 0.3})
	_click(L, R, v, 0.0, 0.35, 1200.0, 0.005)
	var t2: float = 0.17 + v.r(-0.012, 0.012)
	_tone(L, R, v, {"t0": t2, "a": 0.85, "f": 82.0, "f1": 36.0, "sw": 0.05, "att": 0.0015, "dec": 0.18, "h2": 0.3})
	_noise(L, R, v, {"t0": t2, "a": 0.45, "m": "bp", "fc": 220.0, "q": 1.0, "dec": 0.06, "w": 0.3})
	_tone(L, R, v, {"t0": t2, "a": 0.28, "f": 310.0, "f1": 120.0, "sw": 0.02, "dec": 0.03})
	_noise(L, R, v, {"t0": t2, "a": 0.25, "m": "lp", "fc": 200.0, "att": 0.01, "dec": 0.28, "w": 0.7})


static func _r_mortar_impact(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_r_explosion(L, R, v, 0.85)
	_tone(L, R, v, {"a": 0.4, "f": 70.0, "f1": 33.0, "sw": 0.06, "dec": 0.25, "h2": 0.3})


static func _r_sledge_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Anvil strike.
	_click(L, R, v, 0.0, 0.8, 3500.0, 0.004)
	_modal(L, R, v, {"a": 0.45, "spr": 0.4, "ij": 0.012,
		"parts": [[1180.0, 1.0, 0.22], [2440.0, 0.8, 0.16], [3920.0, 0.55, 0.12], [5530.0, 0.4, 0.08],
			[7100.0, 0.22, 0.06], [620.0, 0.4, 0.15]]})
	_thump(L, R, v, 0.0, 0.6, 150.0, 60.0, 0.06)
	_noise(L, R, v, {"a": 0.3, "m": "bp", "fc": 2500.0, "q": 0.9, "dec": 0.02, "k": "t"})


static func _r_sledge_charge(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_noise(L, R, v, {"a": 0.4, "m": "bp", "fc": 300.0, "fc1": 1300.0, "fsw": 0.35, "q": 1.5, "att": 0.6, "dec": 0.12,
		"w": 0.6})
	_tone(L, R, v, {"a": 0.24, "f": 80.0, "f1": 170.0, "sw": 0.4, "att": 0.6, "hold": 0.05, "dec": 0.1,
		"h2": 0.6, "h3": 0.4, "am_f": 9.0, "am_d": 0.25})
	_crackle(L, R, v, {"a": 0.32, "dur": 0.8, "rate": 14.0, "rate1": 42.0, "fc": 2100.0, "q": 4.0, "bt": 0.003,
		"att": 0.2, "w": 0.3})


static func _r_sledge_impact(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Ground slam.
	_tone(L, R, v, {"a": 1.0, "f": 72.0, "f1": 28.0, "sw": 0.07, "att": 0.0015, "dec": 0.3, "h2": 0.3})
	_noise(L, R, v, {"a": 0.8, "m": "lp", "fc": 850.0, "fc1": 150.0, "fsw": 0.12, "dec": 0.2, "w": 0.5})
	_noise(L, R, v, {"a": 0.6, "m": "hp", "fc": 2200.0, "dec": 0.01, "k": "t"})
	_modal(L, R, v, {"a": 0.2, "spr": 0.4, "parts": [[1180.0, 1.0, 0.18], [2440.0, 0.6, 0.12], [620.0, 0.5, 0.15]]})
	_crackle(L, R, v, {"t0": 0.05, "a": 0.3, "dur": 0.9, "rate": 60.0, "rate1": 4.0, "fc": 1800.0, "q": 1.2,
		"bt": 0.004, "dec": 0.35, "w": 0.9})
	_saturate(L, R, 1.4)


static func _r_boomerang_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Spinning whistle with an 11 Hz rotation flutter, slight doppler fall.
	_tone(L, R, v, {"a": 0.24, "f": 1500.0, "f1": 1300.0, "sw": 0.6, "att": 0.08, "hold": 0.4, "dec": 0.18,
		"am_f": 11.0, "am_d": 0.7, "vib_f": 11.0, "vib_d": 0.02, "h2": 0.1})
	_noise(L, R, v, {"a": 0.3, "m": "bp", "fc": 1450.0, "fc1": 1250.0, "fsw": 0.6, "q": 6.0, "att": 0.08, "hold": 0.4,
		"dec": 0.18, "am_f": 11.0, "am_d": 0.8, "w": 0.5})
	_whoosh(L, R, v, 0.0, 0.2, 0.35, 500.0, 1800.0)


static func _r_boomerang_impact(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_click(L, R, v, 0.0, 0.8, 1500.0, 0.005)
	_thump(L, R, v, 0.0, 0.6, 210.0, 90.0, 0.04)
	_modal(L, R, v, {"a": 0.25, "spr": 0.3, "parts": [[540.0, 1.0, 0.05], [1320.0, 0.7, 0.03], [2210.0, 0.4, 0.02]]})
	_noise(L, R, v, {"a": 0.4, "m": "bp", "fc": 1200.0, "q": 0.8, "dec": 0.03, "w": 0.4})


static func _r_boomerang_catch(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_whoosh(L, R, v, 0.0, 0.06, 0.2, 900.0, 2200.0)
	_noise(L, R, v, {"t0": 0.05, "a": 0.7, "m": "bp", "fc": 1800.0, "q": 0.9, "att": 0.0005, "dec": 0.012, "k": "t",
		"w": 0.3})
	_thump(L, R, v, 0.05, 0.35, 165.0, 100.0, 0.03)
	_modal(L, R, v, {"t0": 0.05, "a": 0.12, "parts": [[640.0, 1.0, 0.04], [1530.0, 0.6, 0.025]]})


static func _r_pete_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Little turret blip.
	_tone(L, R, v, {"a": 0.38, "f": 1760.0, "f1": 1980.0, "sw": 0.02, "att": 0.001, "hold": 0.018, "dec": 0.028,
		"h3": 0.33})
	_tone(L, R, v, {"a": 0.3, "f": 2600.0, "f1": 900.0, "sw": 0.015, "att": 0.0008, "dec": 0.025})
	_click(L, R, v, 0.0, 0.3, 6000.0, 0.002)


static func _r_pete_equip(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Deploy: rotor spin-up + motor whirr + boop-beep.
	_noise(L, R, v, {"a": 0.3, "m": "bp", "fc": 900.0, "q": 3.0, "att": 0.25, "hold": 0.25, "dec": 0.12,
		"am_f": 38.0, "am_d": 0.8, "w": 0.4})
	_tone(L, R, v, {"a": 0.12, "f": 180.0, "f1": 430.0, "sw": 0.2, "att": 0.2, "hold": 0.25, "dec": 0.1,
		"h2": 0.4, "h3": 0.3})
	_beep(L, R, v, 0.5, 880.0, 0.05, 0.24)
	_beep(L, R, v, 0.6, 1318.5, 0.06, 0.24)


static func _r_textbook_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Throw: whoosh + page flutter + flip click.
	_whoosh(L, R, v, 0.0, 0.18, 0.3, 400.0, 1500.0)
	_crackle(L, R, v, {"a": 0.25, "dur": 0.35, "rate": 120.0, "rate1": 60.0, "fc": 3000.0, "q": 0.8, "bt": 0.004,
		"att": 0.03, "dec": 0.15, "w": 0.7})
	_click(L, R, v, 0.0, 0.35, 1900.0, 0.004)


static func _r_textbook_impact(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Book slam + paper flurry.
	_thump(L, R, v, 0.0, 0.9, 110.0, 45.0, 0.12)
	_noise(L, R, v, {"a": 0.6, "m": "lp", "fc": 1200.0, "dec": 0.05, "w": 0.4})
	_crackle(L, R, v, {"t0": 0.02, "a": 0.45, "dur": 0.8, "rate": 420.0, "rate1": 30.0, "fc": 3500.0, "q": 0.7,
		"bt": 0.006, "dec": 0.3, "w": 0.95})
	_noise(L, R, v, {"a": 0.2, "m": "hp", "fc": 3000.0, "att": 0.02, "dec": 0.3, "w": 0.9, "am_f": 17.0, "am_d": 0.5})
	_noise(L, R, v, {"a": 0.4, "m": "hp", "fc": 2000.0, "dec": 0.01, "k": "t"})


static func _r_emp_fire(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Toss + accelerating arming beeps.
	_whoosh(L, R, v, 0.0, 0.14, 0.25, 600.0, 1800.0)
	_click(L, R, v, 0.0, 0.4, 3200.0, 0.003)
	_beep(L, R, v, 0.05, 2093.0, 0.035, 0.25)
	_beep(L, R, v, 0.19, 2093.0, 0.03, 0.25)
	_beep(L, R, v, 0.29, 2349.3, 0.03, 0.27)


static func _r_emp_impact(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Strobe zap: 14 Hz strobe AM over a falling FM sweep, crackle, thump, hum.
	_tone(L, R, v, {"a": 0.45, "f": 3000.0, "f1": 150.0, "sw": 0.12, "att": 0.001, "dec": 0.25,
		"fmr": 1.41, "fmi": 6.0, "fmt": 0.15, "am_f": 14.0, "am_d": 0.8, "det": 14.0})
	_crackle(L, R, v, {"a": 0.4, "dur": 0.8, "rate": 300.0, "rate1": 20.0, "fc": 3300.0, "q": 1.2, "bt": 0.002,
		"dec": 0.3, "w": 0.9})
	_thump(L, R, v, 0.0, 0.7, 90.0, 35.0, 0.12)
	_noise(L, R, v, {"a": 0.4, "m": "bp", "fc": 1500.0, "fc1": 300.0, "fsw": 0.15, "q": 0.9, "dec": 0.2, "w": 0.6,
		"am_f": 14.0, "am_d": 0.7})
	_tone(L, R, v, {"a": 0.15, "f": 120.0, "np": true, "att": 0.01, "dec": 0.35, "h2": 0.5, "h3": 0.4,
		"am_f": 14.0, "am_d": 0.9})


static func _r_detour_wall(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Three plastic barrel thunks + two amber beeps.
	for i: int in range(3):
		var t: float = float(i) * 0.11 + v.r(-0.008, 0.008)
		_thump(L, R, v, t, 0.6, 180.0 - float(i) * 12.0, 100.0, 0.04)
		_click(L, R, v, t, 0.35, 900.0, 0.006)
		_modal(L, R, v, {"t0": t, "a": 0.18, "spr": 0.4, "parts": [[420.0, 1.0, 0.04], [1010.0, 0.6, 0.03]]})
	_beep(L, R, v, 0.36, 1046.5, 0.08, 0.3)
	_beep(L, R, v, 0.62, 1046.5, 0.08, 0.3)


static func _r_explosion(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, size: float) -> void:
	_tone(L, R, v, {"a": 1.0, "f": 95.0 / sqrt(size), "f1": 30.0, "sw": 0.06 * size, "att": 0.002,
		"dec": 0.25 * size, "h2": 0.25})
	_noise(L, R, v, {"a": 0.8, "m": "hp", "fc": 1800.0, "dec": 0.012, "k": "t", "w": 0.3})
	_noise(L, R, v, {"a": 0.9, "m": "lp", "fc": 2600.0, "fc1": 200.0, "fsw": 0.15 * size, "att": 0.002,
		"dec": 0.24 * size, "w": 0.5})
	_noise(L, R, v, {"a": 0.5, "m": "lp", "fc": 120.0, "att": 0.02, "dec": 0.55 * size, "w": 0.7})
	_crackle(L, R, v, {"t0": 0.08, "a": 0.25, "dur": 0.8 * size, "rate": 80.0, "rate1": 3.0, "fc": 2200.0, "q": 1.0,
		"bt": 0.005, "dec": 0.35 * size, "w": 0.95})
	_saturate(L, R, 1.6)


# --- Foley (shared reload / equip / empty with per-weapon flavour) ---------------

static func _r_reload(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, f: Dictionary, dur: float) -> void:
	var ts: float = dur / 0.95
	var metal: float = float(f.get("metal", 1.0))
	var mass: float = float(f.get("mass", 1.0))
	var energy: float = float(f.get("energy", 0.0))
	var hiss: float = float(f.get("hiss", 0.0))
	var style: String = String(f.get("style", "mag"))
	var mfc: float = 2600.0 * metal
	if float(f.get("dry", 0.0)) > 0.5:
		mfc = 1700.0
	match style:
		"coil":
			_click(L, R, v, 0.05 * ts, 0.5, mfc, 0.004)
			_thump(L, R, v, 0.4 * ts, 0.45, 210.0 / mass, 110.0 / mass, 0.03)
			_click(L, R, v, 0.4 * ts, 0.6, mfc * 1.1, 0.004)
			_tone(L, R, v, {"t0": 0.55 * ts, "a": 0.25 * energy + 0.08, "f": 400.0, "f1": 2400.0, "sw": 0.08,
				"att": 0.05, "hold": 0.05, "dec": 0.05, "h2": 0.2})
			_click(L, R, v, 0.78 * ts, 0.7, mfc * 1.2, 0.004)
		"pump":
			for i: int in range(3):
				var t: float = (0.08 + float(i) * 0.17) * ts
				_click(L, R, v, t, 0.45, 1500.0 * metal, 0.005)
				_thump(L, R, v, t, 0.3, 250.0, 150.0, 0.025)
			_whoosh(L, R, v, 0.66 * ts, 0.06, 0.25, 1500.0, 900.0)
			_click(L, R, v, 0.7 * ts, 0.75, mfc, 0.005)
			_click(L, R, v, 0.8 * ts, 0.8, mfc * 0.85, 0.005)
			_thump(L, R, v, 0.8 * ts, 0.4, 180.0 / mass, 90.0, 0.04)
		"revolver":
			_click(L, R, v, 0.05 * ts, 0.5, mfc, 0.004)
			_crackle(L, R, v, {"t0": 0.15 * ts, "a": 0.3, "dur": 0.15, "rate": 60.0, "fc": 3800.0, "q": 3.0, "bt": 0.004,
				"w": 0.5})
			_modal(L, R, v, {"t0": 0.18 * ts, "a": 0.12, "spr": 0.6, "parts": [[3400.0, 1.0, 0.05], [5100.0, 0.6, 0.03]]})
			_thump(L, R, v, 0.55 * ts, 0.35, 230.0, 140.0, 0.03)
			_click(L, R, v, 0.55 * ts, 0.6, mfc * 1.1, 0.004)
			_crackle(L, R, v, {"t0": 0.68 * ts, "a": 0.35, "dur": 0.18, "rate": 45.0, "fc": 3000.0, "q": 4.0,
				"bt": 0.002, "w": 0.2})
			_click(L, R, v, 0.9 * ts, 0.75, mfc * 1.2, 0.004)
		"steam":
			_click(L, R, v, 0.05 * ts, 0.5, mfc, 0.005)
			_noise(L, R, v, {"t0": 0.1 * ts, "a": 0.4 * maxf(hiss, 0.4), "m": "hp", "fc": 2500.0, "att": 0.02,
				"hold": 0.22, "dec": 0.18, "w": 0.9})
			_thump(L, R, v, 0.55 * ts, 0.7, 95.0, 45.0, 0.08)
			_click(L, R, v, 0.55 * ts, 0.45, mfc * 0.8, 0.006)
			_click(L, R, v, 0.8 * ts, 0.6, mfc, 0.005)
		"cell":
			_click(L, R, v, 0.05 * ts, 0.5, mfc, 0.004)
			_noise(L, R, v, {"t0": 0.06 * ts, "a": 0.3, "m": "bp", "fc": 3000.0, "q": 0.8, "att": 0.003, "dec": 0.08,
				"w": 0.6})
			_thump(L, R, v, 0.42 * ts, 0.5, 200.0 / mass, 100.0 / mass, 0.035)
			_click(L, R, v, 0.42 * ts, 0.6, mfc, 0.004)
			_tone(L, R, v, {"t0": 0.55 * ts, "a": 0.28 * energy + 0.05, "f": 300.0, "f1": 3000.0, "sw": 0.1,
				"att": 0.08, "hold": 0.08, "dec": 0.06, "h2": 0.2, "det": 8.0})
			if float(f.get("zap", 0.0)) > 0.0:
				_crackle(L, R, v, {"t0": 0.6 * ts, "a": 0.25, "dur": 0.2, "rate": 200.0, "fc": 3500.0, "bt": 0.0015})
			_beep(L, R, v, 0.84 * ts, 1760.0, 0.03, 0.18)
		"fuel":
			_crackle(L, R, v, {"t0": 0.05 * ts, "a": 0.35, "dur": 0.25, "rate": 30.0, "fc": 2400.0, "q": 4.0,
				"bt": 0.003, "w": 0.2})
			_thump(L, R, v, 0.45 * ts, 0.6, 120.0 / mass, 70.0, 0.06)
			_click(L, R, v, 0.45 * ts, 0.4, mfc * 0.8, 0.006)
			_noise(L, R, v, {"t0": 0.55 * ts, "a": 0.3 * maxf(hiss, 0.4), "m": "hp", "fc": 3000.0, "att": 0.01,
				"hold": 0.08, "dec": 0.08, "w": 0.8})
			_click(L, R, v, 0.8 * ts, 0.55, 4200.0, 0.003)
			_crackle(L, R, v, {"t0": 0.8 * ts, "a": 0.25, "dur": 0.08, "rate": 200.0, "fc": 3500.0, "bt": 0.001})
		"shell":
			_noise(L, R, v, {"t0": 0.05 * ts, "a": 0.25, "m": "bp", "fc": 900.0, "q": 0.9, "att": 0.15, "dec": 0.08,
				"w": 0.5})
			_thump(L, R, v, 0.5 * ts, 0.75, 110.0, 50.0, 0.09)
			_modal(L, R, v, {"t0": 0.52 * ts, "a": 0.15, "spr": 0.4, "parts": [[880.0, 1.0, 0.08], [2230.0, 0.5, 0.05]]})
			_click(L, R, v, 0.8 * ts, 0.6, mfc, 0.005)
		_:
			# mag (default)
			_click(L, R, v, 0.05 * ts, 0.5, mfc * 0.7, 0.004)
			_whoosh(L, R, v, 0.1 * ts, 0.08, 0.18, 1200.0, 700.0)
			_thump(L, R, v, 0.45 * ts, 0.5, 200.0 / mass, 105.0 / mass, 0.035)
			_click(L, R, v, 0.45 * ts, 0.7, mfc, 0.004)
			_click(L, R, v, 0.68 * ts, 0.8, mfc * 1.25, 0.004)
			_click(L, R, v, 0.73 * ts, 0.7, mfc * 1.05, 0.004)
			_noise(L, R, v, {"t0": 0.68 * ts, "a": 0.2, "m": "bp", "fc": 2000.0, "q": 1.0, "dec": 0.03})
			if energy > 0.0:
				_tone(L, R, v, {"t0": 0.76 * ts, "a": 0.16 * energy, "f": 700.0, "f1": 2200.0, "sw": 0.05,
					"att": 0.02, "dec": 0.05})


static func _r_equip(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, f: Dictionary, dur: float) -> void:
	var ts: float = dur / 0.5
	var metal: float = float(f.get("metal", 1.0))
	var mass: float = float(f.get("mass", 1.0))
	var energy: float = float(f.get("energy", 0.0))
	var hiss: float = float(f.get("hiss", 0.0))
	var style: String = String(f.get("style", "mag"))
	var dry: bool = float(f.get("dry", 0.0)) > 0.5
	_noise(L, R, v, {"a": 0.28, "m": "bp", "fc": 1200.0, "q": 0.7, "att": 0.05, "dec": 0.07, "w": 0.7})
	if style == "none" and mass < 1.0 and energy == 0.0:
		_whoosh(L, R, v, 0.02, 0.14, 0.3, 500.0, 1700.0)
	var tc: float = 0.18 * ts
	if dry:
		_click(L, R, v, tc, 0.7, 1500.0, 0.005)
		_modal(L, R, v, {"t0": tc, "a": 0.2, "parts": [[760.0, 1.0, 0.03], [1830.0, 0.6, 0.02]]})
	else:
		_click(L, R, v, tc, 0.7, 2600.0 * metal, 0.004)
	_thump(L, R, v, tc, 0.5, 200.0 / mass, 110.0 / mass, 0.04)
	if style == "none" and mass >= 1.5:
		_modal(L, R, v, {"t0": tc, "a": 0.2, "spr": 0.4, "parts": [[420.0, 1.0, 0.12], [1130.0, 0.6, 0.08], [2210.0, 0.3, 0.05]]})
	elif style == "mag" or style == "revolver" or style == "pump" or style == "coil" or style == "shell":
		_click(L, R, v, tc + 0.07 * ts, 0.5, 3000.0 * metal, 0.004)
	if energy > 0.0:
		_tone(L, R, v, {"t0": tc + 0.03, "a": 0.25 * energy, "f": 600.0, "f1": 2600.0, "sw": 0.08, "att": 0.03,
			"hold": 0.03, "dec": 0.08, "h2": 0.15, "det": 8.0})
	if hiss > 0.0:
		_noise(L, R, v, {"t0": tc + 0.02, "a": 0.3 * hiss, "m": "hp", "fc": 3000.0, "att": 0.01, "dec": 0.13, "w": 0.8})
	if style == "fuel":
		_click(L, R, v, 0.3 * ts, 0.4, 4200.0, 0.003)
		_crackle(L, R, v, {"t0": 0.3 * ts, "a": 0.25, "dur": 0.1, "rate": 150.0, "fc": 3500.0, "bt": 0.0015})
	if float(f.get("zap", 0.0)) > 0.0:
		_crackle(L, R, v, {"t0": tc + 0.05, "a": 0.25, "dur": 0.15, "rate": 220.0, "fc": 3400.0, "bt": 0.0015})


static func _r_empty(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant, f: Dictionary, dur: float) -> void:
	var metal: float = float(f.get("metal", 1.0))
	var energy: float = float(f.get("energy", 0.0))
	var hiss: float = float(f.get("hiss", 0.0))
	var style: String = String(f.get("style", "mag"))
	var fc: float = 3000.0 * metal
	if float(f.get("dry", 0.0)) > 0.5:
		fc = 1900.0
	_click(L, R, v, 0.0, 0.8, fc, 0.004)
	_modal(L, R, v, {"a": 0.12, "spr": 0.3, "parts": [[2100.0, 1.0, 0.04], [3300.0, 0.6, 0.025]]})
	_tone(L, R, v, {"a": 0.25, "f": 300.0, "f1": 180.0, "sw": 0.01, "dec": 0.015, "k": "t"})
	if energy > 0.0:
		_tone(L, R, v, {"t0": 0.02, "a": 0.3 * energy, "f": 1600.0, "f1": 300.0, "sw": 0.04, "dec": 0.06, "det": 8.0})
	if style == "revolver":
		_click(L, R, v, 0.09, 0.6, fc * 0.9, 0.004)
	elif style == "fuel":
		_crackle(L, R, v, {"t0": 0.03, "a": 0.35, "dur": 0.2, "rate": 60.0, "fc": 800.0, "q": 1.0, "bt": 0.006,
			"dec": 0.1, "w": 0.5})
		_noise(L, R, v, {"t0": 0.03, "a": 0.15 * maxf(hiss, 0.3), "m": "hp", "fc": 3000.0, "att": 0.01, "dec": 0.06})
	elif style == "steam":
		_noise(L, R, v, {"t0": 0.04, "a": 0.35, "m": "bp", "fc": 1500.0, "q": 0.8, "att": 0.01, "dec": 0.08, "w": 0.6})


# --- UI / pickups / revive -------------------------------------------------------

static func _r_ui_hover(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.4, "f": 2400.0, "att": 0.001, "dec": 0.012, "h2": 0.1})
	_click(L, R, v, 0.0, 0.15, 5000.0, 0.003)


static func _r_ui_confirm(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.35, "f": 1046.5, "att": 0.002, "hold": 0.03, "dec": 0.05, "h2": 0.2})
	_tone(L, R, v, {"t0": 0.06, "a": 0.35, "f": 1568.0, "att": 0.002, "hold": 0.03, "dec": 0.08, "h2": 0.2})
	_click(L, R, v, 0.0, 0.2, 4000.0, 0.003)


static func _r_ui_back(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.35, "f": 1318.5, "att": 0.002, "hold": 0.025, "dec": 0.04, "h2": 0.2})
	_tone(L, R, v, {"t0": 0.05, "a": 0.35, "f": 880.0, "att": 0.002, "hold": 0.025, "dec": 0.06, "h2": 0.2})
	_click(L, R, v, 0.0, 0.2, 3000.0, 0.003)


static func _r_ui_buy(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Coin: inharmonic f, 2.76f, 5.4f partials, two strikes + register click.
	for hit: Array in [[0.0, 2093.0], [0.07, 2637.0]]:
		var fq: float = float(hit[1])
		_modal(L, R, v, {"t0": float(hit[0]), "a": 0.4, "spr": 0.3, "ij": 0.008,
			"parts": [[fq, 1.0, 0.25], [fq * 2.76, 0.6, 0.15], [fq * 5.4, 0.35, 0.08]]})
	_crackle(L, R, v, {"t0": 0.02, "a": 0.15, "dur": 0.12, "rate": 80.0, "fc": 6000.0, "q": 3.0, "bt": 0.003})
	_click(L, R, v, 0.0, 0.3, 2400.0, 0.004)


static func _r_ui_deny(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.3, "f": 220.0, "att": 0.003, "hold": 0.08, "dec": 0.03, "h2": 0.5, "h3": 0.5, "h4": 0.3})
	_tone(L, R, v, {"t0": 0.12, "a": 0.3, "f": 185.0, "att": 0.003, "hold": 0.1, "dec": 0.04, "h2": 0.5, "h3": 0.5,
		"h4": 0.3})


static func _r_ui_ready(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	var notes: Array[float] = [1046.5, 1318.5, 1568.0]
	for i: int in range(3):
		var last: bool = i == 2
		_tone(L, R, v, {"t0": float(i) * 0.07, "a": 0.3, "f": notes[i], "att": 0.003, "hold": 0.03,
			"dec": 0.2 if last else 0.06, "h2": 0.2, "pan": -0.2 + 0.2 * float(i)})
	_tone(L, R, v, {"a": 0.12, "f": 523.25, "att": 0.05, "hold": 0.1, "dec": 0.15, "h2": 0.3, "det": 8.0})


static func _r_pickup_bb(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_modal(L, R, v, {"a": 0.35, "spr": 0.3, "parts": [[1975.5, 1.0, 0.12], [1975.5 * 2.76, 0.4, 0.06]]})
	_modal(L, R, v, {"t0": 0.05, "a": 0.4, "spr": 0.3, "parts": [[2637.0, 1.0, 0.16], [2637.0 * 2.76, 0.4, 0.07]]})
	_noise(L, R, v, {"a": 0.1, "m": "hp", "fc": 7000.0, "att": 0.005, "dec": 0.1, "w": 0.9})


static func _r_pickup_ammo(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_click(L, R, v, 0.0, 0.6, 3000.0, 0.004)
	_click(L, R, v, 0.05 + v.r(-0.006, 0.006), 0.5, 2500.0, 0.004)
	_click(L, R, v, 0.09 + v.r(-0.006, 0.006), 0.55, 3400.0, 0.004)
	_thump(L, R, v, 0.0, 0.4, 220.0, 140.0, 0.03)
	_modal(L, R, v, {"t0": 0.05, "a": 0.1, "spr": 0.5, "parts": [[3800.0, 1.0, 0.05], [5600.0, 0.5, 0.03]]})


static func _r_pickup_health(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	var notes: Array[float] = [523.25, 659.25, 783.99]
	for i: int in range(3):
		_tone(L, R, v, {"t0": float(i) * 0.06, "a": 0.25, "f": notes[i], "att": 0.02, "hold": 0.05, "dec": 0.2,
			"h2": 0.2, "det": 6.0})
	_noise(L, R, v, {"a": 0.1, "m": "bp", "fc": 800.0, "fc1": 3000.0, "fsw": 0.15, "q": 1.5, "att": 0.1, "dec": 0.15,
		"w": 0.8})


static func _r_revive_tick(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.4, "f": 1318.5, "att": 0.002, "hold": 0.01, "dec": 0.03, "h2": 0.15})
	_click(L, R, v, 0.0, 0.2, 3500.0, 0.003)


static func _r_revive_done(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	var pans: Array[float] = [-0.3, 0.3, -0.15, 0.15]
	for i: int in range(4):
		_tone(L, R, v, {"t0": float(i) * 0.03, "a": 0.18, "f": notes[i], "att": 0.04, "hold": 0.15, "dec": 0.28,
			"h2": 0.2, "det": 5.0, "pan": pans[i]})
	_tone(L, R, v, {"a": 0.15, "f": 261.63, "att": 0.06, "hold": 0.1, "dec": 0.3, "h2": 0.3})
	_crackle(L, R, v, {"t0": 0.05, "a": 0.08, "dur": 0.5, "rate": 40.0, "fc": 7000.0, "q": 3.0, "bt": 0.006, "dec": 0.25})


static func _r_downed_sting(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.25, "f": 440.0, "f1": 220.0, "sw": 0.6, "att": 0.01, "hold": 0.3, "dec": 0.45,
		"h2": 0.5, "h3": 0.3, "vib_f": 5.5, "vib_d": 0.01, "pan": -0.25})
	_tone(L, R, v, {"a": 0.2, "f": 466.16, "f1": 233.08, "sw": 0.6, "att": 0.01, "hold": 0.3, "dec": 0.45,
		"h2": 0.5, "h3": 0.3, "det": 10.0, "pan": 0.25})
	_thump(L, R, v, 0.0, 0.6, 80.0, 35.0, 0.3)
	_noise(L, R, v, {"a": 0.2, "m": "lp", "fc": 300.0, "att": 0.01, "dec": 0.45, "w": 0.7})


# --- Combat feedback / match ------------------------------------------------------

static func _r_hit_hull(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_click(L, R, v, 0.0, 0.7, 3200.0, 0.004)
	_modal(L, R, v, {"a": 0.3, "spr": 0.3, "ij": 0.02,
		"parts": [[1650.0, 1.0, 0.04], [2870.0, 0.7, 0.03], [4410.0, 0.4, 0.02]]})
	_thump(L, R, v, 0.0, 0.4, 260.0, 150.0, 0.02)
	_noise(L, R, v, {"a": 0.3, "m": "bp", "fc": 2000.0, "dec": 0.01, "k": "t"})


static func _r_hit_shield(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.35, "f": 1800.0, "f1": 900.0, "sw": 0.04, "dec": 0.05, "fmr": 1.5, "fmi": 2.0, "fmt": 0.04})
	_noise(L, R, v, {"a": 0.35, "m": "hp", "fc": 5000.0, "dec": 0.03, "w": 0.5})
	_tone(L, R, v, {"a": 0.15, "f": 3600.0, "dec": 0.04, "det": 10.0})
	_crackle(L, R, v, {"a": 0.2, "dur": 0.12, "rate": 200.0, "fc": 4000.0, "bt": 0.0015})


static func _r_shield_break(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_crackle(L, R, v, {"a": 0.5, "dur": 0.6, "rate": 600.0, "rate1": 20.0, "fc": 5000.0, "q": 2.0, "bt": 0.005,
		"dec": 0.25, "w": 0.95})
	_modal(L, R, v, {"a": 0.25, "spr": 0.7, "ij": 0.03,
		"parts": [[2400.0, 1.0, 0.15], [3700.0, 0.7, 0.11], [5200.0, 0.5, 0.08], [6900.0, 0.3, 0.06]]})
	_tone(L, R, v, {"a": 0.35, "f": 2400.0, "f1": 200.0, "sw": 0.08, "dec": 0.2, "fmr": 1.3, "fmi": 4.0, "fmt": 0.1,
		"det": 12.0})
	_thump(L, R, v, 0.0, 0.6, 120.0, 50.0, 0.08)
	_noise(L, R, v, {"a": 0.3, "m": "hp", "fc": 3500.0, "dec": 0.15, "w": 0.8})


static func _r_capture_tick(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.35, "f": 987.77, "att": 0.002, "hold": 0.01, "dec": 0.04, "h2": 0.35})
	_click(L, R, v, 0.0, 0.2, 2500.0, 0.003)


static func _r_capture_complete(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	var notes: Array[float] = [392.0, 523.25, 659.25, 783.99]
	for i: int in range(4):
		var last: bool = i == 3
		_tone(L, R, v, {"t0": float(i) * 0.09, "a": 0.22, "f": notes[i], "att": 0.01, "hold": 0.5 if last else 0.06,
			"dec": 0.4 if last else 0.12, "h2": 0.5, "h3": 0.3, "det": 6.0, "pan": -0.3 + 0.2 * float(i)})
	_thump(L, R, v, 0.27, 0.5, 90.0, 40.0, 0.2)
	_noise(L, R, v, {"t0": 0.27, "a": 0.15, "m": "hp", "fc": 6000.0, "att": 0.003, "dec": 0.5, "w": 0.9})


static func _r_boss_roar(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.4, "f": 72.0, "f1": 54.0, "sw": 1.0, "att": 0.15, "hold": 0.8, "dec": 0.4,
		"h2": 0.9, "h3": 0.8, "h4": 0.7, "vib_f": 7.0, "vib_d": 0.03, "am_f": 27.0, "am_d": 0.3, "det": 15.0})
	_noise(L, R, v, {"a": 0.4, "m": "bp", "fc": 600.0, "fc1": 450.0, "fsw": 1.0, "q": 2.5, "att": 0.15, "hold": 0.8,
		"dec": 0.4, "w": 0.4, "am_f": 31.0, "am_d": 0.4})
	_noise(L, R, v, {"a": 0.25, "m": "bp", "fc": 1200.0, "fc1": 900.0, "fsw": 1.0, "q": 3.0, "att": 0.15, "hold": 0.8,
		"dec": 0.4, "w": 0.5})
	_noise(L, R, v, {"a": 0.12, "m": "hp", "fc": 2500.0, "att": 0.1, "hold": 0.7, "dec": 0.4, "w": 0.8})
	_thump(L, R, v, 0.0, 0.5, 60.0, 30.0, 0.4)
	_saturate(L, R, 1.8)


static func _r_pa_chime(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Three-tone PA chime E5 / C5 / G4.
	var notes: Array[float] = [659.25, 523.25, 392.0]
	for i: int in range(3):
		var fq: float = notes[i]
		var t: float = float(i) * 0.38
		_modal(L, R, v, {"t0": t, "a": 0.35, "spr": 0.2, "ij": 0.004,
			"parts": [[fq, 1.0, 0.6], [fq * 2.0, 0.35, 0.35], [fq * 3.0, 0.15, 0.2], [fq * 4.2, 0.08, 0.12]]})
		_tone(L, R, v, {"t0": t, "a": 0.12, "f": fq, "att": 0.008, "dec": 0.5, "det": 4.0})


static func _r_bell_toll(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Big bell, G3 strike tone with classic hum/prime/tierce/quint/nominal partial ratios.
	var f0: float = 196.0
	var ratios: Array[float] = [0.5, 1.0, 1.19, 1.5, 2.0, 2.52, 3.0, 4.07, 5.2]
	var amps: Array[float] = [0.25, 0.4, 0.3, 0.15, 0.25, 0.12, 0.1, 0.06, 0.04]
	var taus: Array[float] = [1.4, 1.2, 0.9, 0.8, 0.7, 0.5, 0.4, 0.3, 0.2]
	var parts: Array = []
	for i: int in range(ratios.size()):
		parts.append([f0 * ratios[i], amps[i], taus[i]])
	_modal(L, R, v, {"a": 0.6, "spr": 0.35, "ij": 0.003, "parts": parts})
	_click(L, R, v, 0.0, 0.4, 1500.0, 0.005)


# --- Cross-team request patches (audio, 2026-12-07) ---------------------------
# weapons_to_audio_sfx / enemies / life / match / frontend / cinematics requests.

static func _r2_wpn_hit_world(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Bullet into concrete/metal: tick + dust puff + tiny ping.
	_click(L, R, v, 0.0, 0.7, 3200.0 * v.r(0.85, 1.2), 0.004)
	_noise(L, R, v, {"a": 0.4, "m": "bp", "fc": 1400.0, "q": 0.9, "dec": 0.025, "w": 0.5})
	_modal(L, R, v, {"t0": 0.002, "a": 0.18, "spr": 0.4, "ij": 0.05,
		"parts": [[2400.0, 1.0, 0.02], [3900.0, 0.6, 0.012]]})


static func _r2_wpn_kill_confirm(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Steam-valve toot over a soft thud.
	_thump(L, R, v, 0.0, 0.45, 120.0, 60.0, 0.06)
	_toot(L, R, v, 0.015, 784.0, 0.06, 0.08, 0.3)
	_toot(L, R, v, 0.015, 1175.0, 0.05, 0.07, 0.16)
	_noise(L, R, v, {"t0": 0.01, "a": 0.12, "m": "hp", "fc": 4200.0, "att": 0.01, "dec": 0.08, "w": 0.7})


static func _r2_wpn_gadget_throw(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_whoosh(L, R, v, 0.0, 0.22, 0.6, 500.0, 2200.0)
	_click(L, R, v, 0.0, 0.25, 1800.0, 0.006)


static func _r2_wpn_gadget_denied(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.45, "f": 196.0, "att": 0.003, "hold": 0.07, "dec": 0.04, "h2": 0.4, "h3": 0.35, "am_f": 40.0, "am_d": 0.3})
	_tone(L, R, v, {"t0": 0.09, "a": 0.4, "f": 165.0, "att": 0.003, "hold": 0.06, "dec": 0.04, "h2": 0.4, "h3": 0.35})


static func _r2_wpn_explosion(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_r_explosion(L, R, v, 0.85)


static func _r2_wpn_carbine_tail(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Burst tail: low room rumble + decaying slapback.
	_noise(L, R, v, {"a": 0.4, "m": "lp", "fc": 700.0, "fc1": 260.0, "fsw": 0.15, "att": 0.01, "dec": 0.12, "w": 0.9})
	_noise(L, R, v, {"t0": 0.09 * v.r(0.9, 1.1), "a": 0.18, "m": "bp", "fc": 620.0, "q": 0.9, "att": 0.004, "dec": 0.07, "w": 0.9})
	_tone(L, R, v, {"a": 0.25, "f": 90.0, "f1": 45.0, "sw": 0.1, "att": 0.005, "dec": 0.12})


static func _r2_wpn_carbine_ping(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Mag-empty ping.
	_modal(L, R, v, {"a": 0.5, "spr": 0.3, "ij": 0.01,
		"parts": [[2093.0, 1.0, 0.07], [4186.0, 0.4, 0.04], [5600.0, 0.25, 0.03]]})
	_click(L, R, v, 0.0, 0.3, 3000.0, 0.003)


static func _r2_wpn_nailer_chain(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_crackle(L, R, v, {"a": 0.5, "dur": 0.12, "rate": 300.0, "rate1": 80.0, "fc": 4200.0, "q": 1.5, "bt": 0.0015, "dec": 0.04, "w": 0.8})
	_tone(L, R, v, {"a": 0.25, "f": 2800.0, "f1": 900.0, "sw": 0.03, "dec": 0.03, "fmr": 2.1, "fmi": 3.0, "fmt": 0.02})


static func _r2_wpn_cryo_pump(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Pump-action: back clack, LN2 vent, forward clack.
	_click(L, R, v, 0.0, 0.6, 1500.0, 0.008)
	_noise(L, R, v, {"t0": 0.03, "a": 0.25, "m": "hp", "fc": 5200.0, "att": 0.01, "dec": 0.06, "w": 0.9})
	_click(L, R, v, 0.16 * v.r(0.9, 1.1), 0.7, 1200.0, 0.01)
	_thump(L, R, v, 0.16, 0.3, 180.0, 90.0, 0.03)


static func _r2_wpn_cryo_shatter(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_noise(L, R, v, {"a": 0.55, "m": "hp", "fc": 3500.0, "dec": 0.02, "k": "t", "w": 0.5})
	_crackle(L, R, v, {"a": 0.45, "dur": 0.5, "rate": 220.0, "rate1": 15.0, "fc": 6000.0, "q": 2.0, "bt": 0.003, "dec": 0.15, "w": 1.0})
	_modal(L, R, v, {"a": 0.3, "spr": 0.7, "ij": 0.04,
		"parts": [[3300.0, 1.0, 0.09], [4950.0, 0.7, 0.07], [7100.0, 0.5, 0.05], [2150.0, 0.4, 0.1]]})


static func _r2_wpn_tesla_loop(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Sustained arc beam (retrigger to loop; stop_sfx to end).
	_tone(L, R, v, {"a": 0.3, "f": 60.0, "np": true, "att": 0.03, "hold": 0.8, "dec": 0.03, "h2": 0.6, "h3": 0.5, "h4": 0.35, "am_f": 8.0, "am_d": 0.2})
	_crackle(L, R, v, {"a": 0.5, "dur": 0.98, "rate": 260.0, "fc": 3200.0, "q": 1.1, "bt": 0.0018, "att": 0.02, "dec": 10.0, "w": 0.9})
	_noise(L, R, v, {"a": 0.12, "m": "bp", "fc": 2400.0, "q": 3.0, "att": 0.03, "hold": 0.8, "dec": 0.03, "am_f": 23.0, "am_d": 0.5, "w": 0.6})


static func _r2_wpn_tesla_stun(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.4, "f": 1800.0, "f1": 220.0, "sw": 0.12, "dec": 0.15, "fmr": 3.1, "fmi": 6.0, "fmt": 0.1, "det": 20.0})
	_crackle(L, R, v, {"a": 0.5, "dur": 0.45, "rate": 500.0, "rate1": 40.0, "fc": 2800.0, "q": 1.0, "bt": 0.002, "dec": 0.15, "w": 0.9})
	_tone(L, R, v, {"a": 0.2, "f": 120.0, "np": true, "att": 0.004, "hold": 0.1, "dec": 0.1, "h2": 0.7, "h3": 0.5})


static func _r2_wpn_revolver_curve(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Grade-curve round: boom plus a rising "curve" whine.
	_r_revolver_fire(L, R, v)
	_tone(L, R, v, {"t0": 0.03, "a": 0.2, "f": 400.0, "f1": 1600.0, "sw": 0.15, "att": 0.02, "hold": 0.15, "dec": 0.1, "h2": 0.3, "vib_f": 7.0, "vib_d": 0.01})


static func _r2_wpn_revolver_stamp(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Rubber-stamp "graded" kachunk.
	_thump(L, R, v, 0.0, 0.7, 160.0, 70.0, 0.05)
	_click(L, R, v, 0.0, 0.5, 900.0, 0.012)
	_noise(L, R, v, {"a": 0.25, "m": "bp", "fc": 600.0, "q": 1.2, "dec": 0.03, "w": 0.3})
	_beep(L, R, v, 0.05, 1320.0, 0.04, 0.12)


static func _r2_wpn_revolver_spin(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Cylinder ratchet spin.
	_crackle(L, R, v, {"a": 0.55, "dur": 0.4, "rate": 45.0, "rate1": 18.0, "fc": 2600.0, "q": 3.0, "bt": 0.003, "dec": 0.25, "w": 0.3})
	_whoosh(L, R, v, 0.0, 0.3, 0.12, 900.0, 1800.0)


static func _r2_wpn_sonic_drone_crash(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.3, "f": 900.0, "f1": 120.0, "sw": 0.15, "att": 0.002, "dec": 0.2, "h2": 0.3, "fmr": 1.5, "fmi": 2.0})
	_thump(L, R, v, 0.12, 0.6, 140.0, 50.0, 0.1)
	_crackle(L, R, v, {"t0": 0.12, "a": 0.45, "dur": 0.5, "rate": 120.0, "rate1": 10.0, "fc": 2500.0, "q": 1.2, "bt": 0.004, "dec": 0.15, "w": 1.0})
	_noise(L, R, v, {"t0": 0.12, "a": 0.35, "m": "bp", "fc": 900.0, "q": 0.8, "dec": 0.1, "w": 0.7})


static func _r2_wpn_sonic_charge_regen(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_noise(L, R, v, {"a": 0.25, "m": "bp", "fc": 1200.0, "fc1": 3000.0, "fsw": 0.1, "q": 2.5, "att": 0.05, "dec": 0.08, "w": 0.6})
	_beep(L, R, v, 0.12, 1568.0, 0.05, 0.25)


static func _r2_wpn_rail_overcharge(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Capacitor overload warble.
	_tone(L, R, v, {"a": 0.35, "f": 4200.0, "att": 0.005, "hold": 0.3, "dec": 0.06, "vib_f": 18.0, "vib_d": 0.04, "det": 25.0})
	_tone(L, R, v, {"a": 0.2, "f": 2100.0, "att": 0.005, "hold": 0.3, "dec": 0.06, "am_f": 12.0, "am_d": 0.7})
	_crackle(L, R, v, {"a": 0.3, "dur": 0.45, "rate": 120.0, "fc": 4500.0, "q": 1.5, "bt": 0.0015, "w": 0.9})


static func _r2_wpn_rail_sticky(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Magnetic slug sticking: clank + mag hum blip.
	_click(L, R, v, 0.0, 0.7, 2200.0, 0.006)
	_modal(L, R, v, {"a": 0.25, "spr": 0.2, "ij": 0.03, "parts": [[1250.0, 1.0, 0.03], [2700.0, 0.5, 0.02]]})
	_tone(L, R, v, {"a": 0.15, "f": 120.0, "np": true, "att": 0.004, "hold": 0.05, "dec": 0.03, "h2": 0.5, "h3": 0.4})


static func _r2_wpn_grill_loop(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Flamethrower roar sustain (retrigger to loop).
	_noise(L, R, v, {"a": 0.55, "m": "lp", "fc": 900.0, "att": 0.03, "hold": 0.85, "dec": 0.03, "am_f": 9.0, "am_d": 0.2, "w": 0.8})
	_noise(L, R, v, {"a": 0.25, "m": "bp", "fc": 2400.0, "q": 0.8, "att": 0.03, "hold": 0.85, "dec": 0.03, "am_f": 14.0, "am_d": 0.35, "w": 0.9})
	_crackle(L, R, v, {"a": 0.2, "dur": 0.98, "rate": 40.0, "fc": 3500.0, "q": 1.0, "bt": 0.003, "w": 1.0})


static func _r2_wpn_grill_ignite(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_click(L, R, v, 0.0, 0.5, 3500.0, 0.003)
	_noise(L, R, v, {"t0": 0.02, "a": 0.55, "m": "lp", "fc": 300.0, "fc1": 1500.0, "fsw": 0.06, "att": 0.03, "dec": 0.12, "w": 0.8})
	_thump(L, R, v, 0.02, 0.35, 90.0, 50.0, 0.1)


static func _r2_wpn_grill_sizzle(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_crackle(L, R, v, {"a": 0.4, "dur": 0.32, "rate": 300.0, "rate1": 60.0, "fc": 5200.0, "q": 1.4, "bt": 0.0012, "dec": 0.12, "w": 1.0})
	_noise(L, R, v, {"a": 0.2, "m": "hp", "fc": 4500.0, "att": 0.01, "dec": 0.08, "w": 0.9})


static func _r2_wpn_grill_briquette(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Charcoal briquette tossed: dull clunk + ember crackle.
	_thump(L, R, v, 0.0, 0.45, 220.0, 110.0, 0.03)
	_noise(L, R, v, {"a": 0.3, "m": "bp", "fc": 800.0, "q": 1.5, "dec": 0.02, "k": "t"})
	_crackle(L, R, v, {"t0": 0.03, "a": 0.25, "dur": 0.25, "rate": 90.0, "rate1": 20.0, "fc": 3800.0, "q": 1.2, "bt": 0.002, "dec": 0.1, "w": 0.8})


static func _r2_wpn_grill_sputter(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Out of propane: irregular sputtering puffs.
	var t: float = 0.0
	for i: int in range(5):
		_noise(L, R, v, {"t0": t, "a": 0.45 * (1.0 - 0.15 * float(i)), "m": "lp", "fc": 700.0, "att": 0.005, "dec": 0.03, "w": 0.7})
		t += v.r(0.06, 0.1)
	_click(L, R, v, t, 0.3, 1600.0, 0.006)


static func _r2_mortar_whistle(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Falling-shell whistle: descending sine + air noise, cut before impact.
	_tone(L, R, v, {"a": 0.4, "f": 2300.0, "f1": 700.0, "sw": 0.9, "att": 0.2, "hold": 1.0, "dec": 0.05, "dur": 1.45, "vib_f": 6.0, "vib_d": 0.006})
	_noise(L, R, v, {"a": 0.15, "m": "bp", "fc": 2000.0, "fc1": 700.0, "fsw": 0.9, "q": 4.0, "att": 0.25, "hold": 0.95, "dec": 0.05, "w": 0.4})


static func _r2_wpn_drum_boom(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Drum-mortar shell: explosion plus a big bass-drum hit.
	_r_explosion(L, R, v, 0.8)
	_tone(L, R, v, {"a": 0.5, "f": 110.0, "f1": 48.0, "sw": 0.06, "att": 0.001, "dec": 0.2, "h2": 0.2})


static func _r2_wpn_sledge_rivet(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Rivet driven: two hammer taps + ringing steel.
	_click(L, R, v, 0.0, 0.7, 2500.0, 0.004)
	_click(L, R, v, 0.07 * v.r(0.85, 1.15), 0.8, 2700.0, 0.004)
	_modal(L, R, v, {"t0": 0.07, "a": 0.35, "spr": 0.3, "ij": 0.02,
		"parts": [[1830.0, 1.0, 0.12], [2960.0, 0.6, 0.08], [4410.0, 0.4, 0.05]]})


static func _r2_wpn_boomerang_whistle(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Spinning "P" whoosh pulses.
	_noise(L, R, v, {"a": 0.4, "m": "bp", "fc": 1400.0, "q": 2.5, "att": 0.08, "hold": 0.75, "dec": 0.06, "am_f": 11.0 * v.r(0.9, 1.1), "am_d": 0.85, "w": 0.5})
	_tone(L, R, v, {"a": 0.08, "f": 1400.0, "att": 0.08, "hold": 0.75, "dec": 0.06, "vib_f": 11.0, "vib_d": 0.03})


static func _r2_wpn_boomerang_catch_perfect(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_click(L, R, v, 0.0, 0.5, 1500.0, 0.008)
	_beep(L, R, v, 0.02, 1047.0, 0.04, 0.25)
	_beep(L, R, v, 0.09, 1568.0, 0.08, 0.25)
	_noise(L, R, v, {"t0": 0.09, "a": 0.08, "m": "hp", "fc": 6000.0, "att": 0.01, "dec": 0.1, "w": 0.8})


static func _r2_wpn_petebot_deploy(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Unfold servos + boot chirp.
	_tone(L, R, v, {"a": 0.25, "f": 300.0, "f1": 650.0, "sw": 0.2, "att": 0.02, "hold": 0.3, "dec": 0.05, "h2": 0.4, "h3": 0.3, "am_f": 60.0, "am_d": 0.3})
	_click(L, R, v, 0.0, 0.4, 1400.0, 0.008)
	_click(L, R, v, 0.38, 0.5, 1700.0, 0.008)
	_beep(L, R, v, 0.48, 1319.0, 0.05, 0.2)
	_beep(L, R, v, 0.58, 1760.0, 0.08, 0.2)


static func _r2_wpn_petebot_taunt(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Robo raspberry: buzzy FM warble.
	_tone(L, R, v, {"a": 0.4, "f": 220.0, "f1": 150.0, "sw": 0.4, "att": 0.02, "hold": 0.45, "dec": 0.1, "h2": 0.6, "h3": 0.5, "fmr": 0.5, "fmi": 1.5, "vib_f": 14.0, "vib_d": 0.05})
	_beep(L, R, v, 0.0, 880.0, 0.06, 0.15)


static func _r2_wpn_petebot_hammer(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_whoosh(L, R, v, 0.0, 0.12, 0.3, 600.0, 1600.0)
	_thump(L, R, v, 0.12, 0.8, 150.0, 55.0, 0.08)
	_modal(L, R, v, {"t0": 0.12, "a": 0.3, "spr": 0.3, "ij": 0.02, "parts": [[620.0, 1.0, 0.09], [1490.0, 0.5, 0.06]]})


static func _r2_wpn_petebot_destroyed(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Power-down whine + pop + debris.
	_tone(L, R, v, {"a": 0.3, "f": 1200.0, "f1": 90.0, "sw": 0.25, "att": 0.005, "hold": 0.2, "dec": 0.15, "h2": 0.3})
	_thump(L, R, v, 0.25, 0.6, 160.0, 50.0, 0.1)
	_crackle(L, R, v, {"t0": 0.25, "a": 0.4, "dur": 0.55, "rate": 90.0, "rate1": 8.0, "fc": 2400.0, "q": 1.2, "bt": 0.004, "dec": 0.2, "w": 1.0})


static func _r2_wpn_petebot_ready(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_beep(L, R, v, 0.0, 1175.0, 0.04, 0.3)
	_beep(L, R, v, 0.07, 1568.0, 0.04, 0.3)
	_beep(L, R, v, 0.14, 2349.0, 0.06, 0.25)


static func _r2_wpn_textbook_bounce(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Hardcover book bounce: papery slap.
	_noise(L, R, v, {"a": 0.55, "m": "bp", "fc": 1100.0 * v.r(0.85, 1.15), "q": 1.0, "dec": 0.02, "k": "t", "w": 0.3})
	_thump(L, R, v, 0.0, 0.4, 180.0, 100.0, 0.025)


static func _r2_wpn_textbook_pages(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Flying pages flutter.
	_crackle(L, R, v, {"a": 0.4, "dur": 1.15, "rate": 160.0, "rate1": 20.0, "fc": 3000.0, "q": 0.8, "bt": 0.006, "att": 0.02, "dec": 0.5, "w": 1.0})
	_noise(L, R, v, {"a": 0.12, "m": "bp", "fc": 2000.0, "q": 0.7, "att": 0.05, "dec": 0.35, "w": 1.0})


static func _r2_wpn_emp_beep(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Arming beeps, accelerating.
	var t: float = 0.0
	var gap: float = 0.18
	for _i: int in range(4):
		_beep(L, R, v, t, 2093.0, 0.03, 0.35)
		t += gap
		gap *= 0.7


static func _r2_wpn_emp_strobe(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.3, "f": 880.0, "att": 0.003, "hold": 0.3, "dec": 0.05, "h3": 0.3, "am_f": 16.0, "am_d": 0.9})
	_noise(L, R, v, {"a": 0.12, "m": "hp", "fc": 3000.0, "att": 0.003, "hold": 0.3, "dec": 0.05, "am_f": 16.0, "am_d": 0.9, "w": 0.5})


static func _r2_wpn_detour_thunk(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Detour barrier slams down.
	_thump(L, R, v, 0.0, 0.9, 110.0, 40.0, 0.12)
	_click(L, R, v, 0.0, 0.5, 900.0, 0.015)
	_modal(L, R, v, {"a": 0.25, "spr": 0.4, "ij": 0.03, "parts": [[340.0, 1.0, 0.12], [820.0, 0.6, 0.08], [1370.0, 0.3, 0.05]]})
	_noise(L, R, v, {"a": 0.2, "m": "lp", "fc": 500.0, "att": 0.01, "dec": 0.15, "w": 0.8})


static func _r2_wpn_detour_blink(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_beep(L, R, v, 0.0, 1760.0 * v.r(0.97, 1.03), 0.015, 0.25)
	_click(L, R, v, 0.0, 0.15, 4000.0, 0.002)


static func _r2_wpn_detour_hit(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Plastic barrier struck.
	_noise(L, R, v, {"a": 0.5, "m": "bp", "fc": 900.0, "q": 1.4, "dec": 0.03, "k": "t", "w": 0.3})
	_modal(L, R, v, {"a": 0.25, "spr": 0.3, "ij": 0.05, "parts": [[480.0, 1.0, 0.04], [1130.0, 0.5, 0.025]]})


static func _r2_wpn_detour_stun(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_thump(L, R, v, 0.0, 0.5, 140.0, 60.0, 0.06)
	_tone(L, R, v, {"a": 0.3, "f": 1200.0, "f1": 500.0, "sw": 0.15, "att": 0.005, "hold": 0.15, "dec": 0.1, "vib_f": 9.0, "vib_d": 0.05})
	_crackle(L, R, v, {"a": 0.25, "dur": 0.4, "rate": 120.0, "fc": 3000.0, "q": 1.2, "bt": 0.002, "dec": 0.12, "w": 0.8})


static func _r2_wpn_detour_collapse(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Barrier topples and clatters.
	_thump(L, R, v, 0.0, 0.6, 130.0, 50.0, 0.08)
	for i: int in range(4):
		_click(L, R, v, 0.1 + 0.12 * float(i) * v.r(0.8, 1.2), 0.45 - 0.08 * float(i), 800.0 + 300.0 * float(i), 0.012)
	_noise(L, R, v, {"a": 0.2, "m": "lp", "fc": 600.0, "att": 0.02, "dec": 0.2, "w": 0.9})


static func _r2_wpn_sliderule_refund(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Ammo refund: wooden slide + coin-ish ding.
	_click(L, R, v, 0.0, 0.4, 1900.0, 0.005)
	_modal(L, R, v, {"t0": 0.03, "a": 0.35, "spr": 0.3, "ij": 0.01, "parts": [[2637.0, 1.0, 0.06], [3951.0, 0.5, 0.04]]})


static func _r2_enemy_shoot(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Robot blaster pew.
	_tone(L, R, v, {"a": 0.5, "f": 1700.0, "f1": 380.0, "sw": 0.05, "att": 0.001, "dec": 0.07, "h2": 0.3, "fmr": 1.5, "fmi": 2.0, "fmt": 0.04, "det": 8.0})
	_noise(L, R, v, {"a": 0.35, "m": "hp", "fc": 2500.0, "dec": 0.01, "k": "t", "w": 0.3})
	_thump(L, R, v, 0.0, 0.35, 160.0, 70.0, 0.04)


static func _r2_enemy_laser_charge(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.35, "f": 250.0, "f1": 2400.0, "sw": 0.45, "att": 0.7, "hold": 0.2, "dec": 0.04, "h2": 0.3, "vib_f": 12.0, "vib_d": 0.015})
	_noise(L, R, v, {"a": 0.15, "m": "bp", "fc": 600.0, "fc1": 4000.0, "fsw": 0.4, "q": 3.0, "att": 0.7, "hold": 0.2, "dec": 0.04, "w": 0.5})


static func _r2_hound_pounce(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Servo leap + metal snarl.
	_whoosh(L, R, v, 0.0, 0.25, 0.4, 400.0, 1800.0)
	_tone(L, R, v, {"a": 0.35, "f": 140.0, "f1": 90.0, "sw": 0.2, "att": 0.02, "hold": 0.12, "dec": 0.1, "h2": 0.7, "h3": 0.6, "h4": 0.4, "fmr": 0.5, "fmi": 3.0, "am_f": 30.0, "am_d": 0.4})
	_click(L, R, v, 0.3, 0.5, 1400.0, 0.01)


static func _r2_shield_up(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Energy shield raising: rising shimmer.
	_tone(L, R, v, {"a": 0.3, "f": 300.0, "f1": 900.0, "sw": 0.2, "att": 0.1, "hold": 0.2, "dec": 0.15, "h2": 0.4, "det": 18.0})
	_tone(L, R, v, {"a": 0.15, "f": 1800.0, "f1": 2700.0, "sw": 0.2, "att": 0.15, "hold": 0.15, "dec": 0.15, "am_f": 20.0, "am_d": 0.5})
	_noise(L, R, v, {"a": 0.12, "m": "hp", "fc": 4000.0, "att": 0.1, "dec": 0.2, "w": 0.9})


static func _r2_dozer_charge(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Diesel rev + treads.
	_tone(L, R, v, {"a": 0.5, "f": 45.0, "f1": 85.0, "sw": 0.4, "att": 0.08, "hold": 0.8, "dec": 0.15, "h2": 0.8, "h3": 0.6, "h4": 0.5, "am_f": 22.0, "am_d": 0.5})
	_crackle(L, R, v, {"a": 0.3, "dur": 1.15, "rate": 25.0, "rate1": 45.0, "fc": 1200.0, "q": 2.0, "bt": 0.006, "att": 0.05, "w": 0.6})
	_noise(L, R, v, {"a": 0.2, "m": "lp", "fc": 400.0, "att": 0.1, "hold": 0.8, "dec": 0.15, "w": 0.8})


static func _r2_leafblower_loop(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Two-stroke whine + air rush (retrigger to loop).
	_tone(L, R, v, {"a": 0.25, "f": 140.0, "att": 0.05, "hold": 1.3, "dec": 0.05, "h2": 0.7, "h3": 0.6, "h4": 0.5, "am_f": 70.0, "am_d": 0.3, "vib_f": 3.0, "vib_d": 0.02})
	_noise(L, R, v, {"a": 0.45, "m": "bp", "fc": 1800.0, "q": 0.7, "att": 0.05, "hold": 1.3, "dec": 0.05, "am_f": 5.0, "am_d": 0.15, "w": 0.8})


static func _r2_minigun(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Rapid burst of ~12 shots.
	var t: float = 0.0
	for i: int in range(12):
		_tone(L, R, v, {"t0": t, "a": 0.45, "f": 150.0, "f1": 60.0, "sw": 0.01, "att": 0.001, "dec": 0.02, "h2": 0.3})
		_noise(L, R, v, {"t0": t, "a": 0.35, "m": "bp", "fc": 1800.0 * v.r(0.9, 1.1), "q": 0.9, "dec": 0.012, "w": 0.4})
		t += 0.042
	_noise(L, R, v, {"a": 0.15, "m": "lp", "fc": 600.0, "att": 0.02, "hold": 0.45, "dec": 0.06, "w": 0.9})


static func _r2_sniper_charge(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Lock-on: accelerating pips over a rising tone.
	_tone(L, R, v, {"a": 0.15, "f": 600.0, "f1": 1600.0, "sw": 0.5, "att": 0.9, "hold": 0.2, "dec": 0.05})
	var t: float = 0.0
	var gap: float = 0.25
	while t < 1.05:
		_beep(L, R, v, t, 2637.0, 0.02, 0.3)
		t += gap
		gap = maxf(gap * 0.72, 0.05)


static func _r2_boss_slam(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 1.0, "f": 80.0, "f1": 30.0, "sw": 0.1, "att": 0.001, "dec": 0.3, "h2": 0.3})
	_noise(L, R, v, {"a": 0.7, "m": "lp", "fc": 1200.0, "fc1": 200.0, "fsw": 0.15, "dec": 0.15, "w": 0.6})
	_crackle(L, R, v, {"t0": 0.03, "a": 0.35, "dur": 1.0, "rate": 80.0, "rate1": 5.0, "fc": 1500.0, "q": 1.0, "bt": 0.006, "dec": 0.3, "w": 1.0})
	_modal(L, R, v, {"a": 0.2, "spr": 0.5, "ij": 0.03, "parts": [[210.0, 1.0, 0.2], [530.0, 0.5, 0.12]]})


static func _r2_boss_alarm(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Klaxon: two-tone whoops.
	for i: int in range(3):
		var t: float = 0.5 * float(i)
		_tone(L, R, v, {"t0": t, "a": 0.4, "f": 440.0, "f1": 660.0, "sw": 0.12, "att": 0.02, "hold": 0.3, "dec": 0.05, "h2": 0.5, "h3": 0.4, "h4": 0.3})


static func _r2_wipe_sting(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Squad-wipe: descending minor chord + low boom.
	_thump(L, R, v, 0.0, 0.6, 70.0, 35.0, 0.4)
	var notes: Array[float] = [440.0, 349.23, 293.66, 220.0]
	for i: int in range(notes.size()):
		_tone(L, R, v, {"t0": 0.18 * float(i), "a": 0.22, "f": notes[i], "att": 0.02, "hold": 0.25, "dec": 0.35 + 0.15 * float(i), "h2": 0.4, "h3": 0.2, "det": 6.0, "vib_f": 5.0, "vib_d": 0.004})
	_noise(L, R, v, {"a": 0.12, "m": "lp", "fc": 300.0, "att": 0.05, "dec": 0.5, "w": 0.9})


static func _r2_vehicle_horn(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Car horn: two detuned square-ish tones.
	_tone(L, R, v, {"a": 0.3, "f": 415.0, "att": 0.01, "hold": 0.4, "dec": 0.05, "h2": 0.3, "h3": 0.45, "h4": 0.15, "det": 6.0})
	_tone(L, R, v, {"a": 0.3, "f": 523.0, "att": 0.01, "hold": 0.4, "dec": 0.05, "h2": 0.3, "h3": 0.45, "h4": 0.15, "det": -6.0})


static func _r2_vehicle_brake_screech(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_tone(L, R, v, {"a": 0.3, "f": 2400.0, "f1": 1900.0, "sw": 0.6, "att": 0.03, "hold": 0.6, "dec": 0.12, "vib_f": 23.0, "vib_d": 0.02, "det": 20.0})
	_noise(L, R, v, {"a": 0.3, "m": "bp", "fc": 2600.0, "q": 3.0, "att": 0.03, "hold": 0.6, "dec": 0.12, "w": 0.6})


static func _r2_vehicle_skid(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_noise(L, R, v, {"a": 0.45, "m": "bp", "fc": 1300.0, "fc1": 900.0, "fsw": 0.4, "q": 1.5, "att": 0.03, "hold": 0.4, "dec": 0.12, "am_f": 17.0, "am_d": 0.3, "w": 0.7})
	_tone(L, R, v, {"a": 0.12, "f": 1100.0, "f1": 850.0, "sw": 0.4, "att": 0.05, "hold": 0.35, "dec": 0.12, "vib_f": 15.0, "vib_d": 0.03})


static func _r2_vehicle_impact(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Crunch: body thud + sheet metal + glass tinkle.
	_thump(L, R, v, 0.0, 0.9, 120.0, 45.0, 0.1)
	_noise(L, R, v, {"a": 0.5, "m": "bp", "fc": 1200.0, "q": 0.8, "dec": 0.08, "w": 0.6})
	_modal(L, R, v, {"a": 0.25, "spr": 0.5, "ij": 0.05, "parts": [[410.0, 1.0, 0.1], [930.0, 0.7, 0.07], [1710.0, 0.4, 0.05]]})
	_crackle(L, R, v, {"t0": 0.03, "a": 0.25, "dur": 0.5, "rate": 120.0, "rate1": 10.0, "fc": 5500.0, "q": 2.0, "bt": 0.003, "dec": 0.15, "w": 1.0})


static func _r2_bus_door_open(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Air valve psssh + folding door rattle.
	_noise(L, R, v, {"a": 0.45, "m": "hp", "fc": 3000.0, "att": 0.01, "hold": 0.15, "dec": 0.15, "w": 0.8})
	_crackle(L, R, v, {"t0": 0.15, "a": 0.3, "dur": 0.6, "rate": 30.0, "fc": 1500.0, "q": 2.0, "bt": 0.006, "dec": 0.3, "w": 0.4})
	_click(L, R, v, 0.75, 0.5, 900.0, 0.02)


static func _r2_bus_door_close(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_noise(L, R, v, {"a": 0.35, "m": "hp", "fc": 2800.0, "att": 0.01, "hold": 0.1, "dec": 0.12, "w": 0.8})
	_crackle(L, R, v, {"t0": 0.1, "a": 0.25, "dur": 0.45, "rate": 30.0, "fc": 1500.0, "q": 2.0, "bt": 0.006, "w": 0.4})
	_thump(L, R, v, 0.55, 0.7, 140.0, 60.0, 0.07)
	_click(L, R, v, 0.55, 0.4, 1100.0, 0.015)


static func _r2_bus_kneel_hiss(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_noise(L, R, v, {"a": 0.5, "m": "bp", "fc": 3500.0, "fc1": 2000.0, "fsw": 0.6, "q": 0.8, "att": 0.02, "hold": 0.8, "dec": 0.15, "w": 0.9})
	_thump(L, R, v, 1.05, 0.4, 90.0, 50.0, 0.08)


static func _r2_delivery_bot_chirp(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Cute two-note chirp (pitch varies per variant via v.pitch).
	_tone(L, R, v, {"a": 0.35, "f": 1500.0, "f1": 2300.0, "sw": 0.03, "att": 0.004, "hold": 0.05, "dec": 0.03, "h2": 0.15})
	_tone(L, R, v, {"t0": 0.11, "a": 0.35, "f": 2100.0, "f1": 2900.0, "sw": 0.04, "att": 0.004, "hold": 0.06, "dec": 0.04, "h2": 0.15})


static func _r2_vehicle_hazard_tick(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Relay click of hazard lights.
	_click(L, R, v, 0.0, 0.6, 2000.0 * v.r(0.9, 1.1), 0.006)
	_thump(L, R, v, 0.0, 0.2, 400.0, 250.0, 0.01)


static func _r2_ui_toast(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_beep(L, R, v, 0.0, 1318.5, 0.03, 0.3)
	_tone(L, R, v, {"t0": 0.06, "a": 0.3, "f": 1975.5, "att": 0.003, "hold": 0.02, "dec": 0.08, "h2": 0.1})


static func _r2_ui_tab(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	_click(L, R, v, 0.0, 0.5, 2600.0, 0.004)
	_tone(L, R, v, {"a": 0.2, "f": 1760.0, "att": 0.001, "dec": 0.02})


static func _r2_cine_grate_clang(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Heavy steel grate slam with long ring.
	_thump(L, R, v, 0.0, 0.8, 100.0, 40.0, 0.12)
	_noise(L, R, v, {"a": 0.4, "m": "bp", "fc": 1500.0, "q": 0.9, "dec": 0.03, "k": "t", "w": 0.5})
	_modal(L, R, v, {"a": 0.4, "spr": 0.6, "ij": 0.02,
		"parts": [[187.0, 0.8, 0.5], [523.0, 1.0, 0.35], [1112.0, 0.7, 0.25], [1877.0, 0.5, 0.15], [2950.0, 0.3, 0.1]]})


static func _r2_cine_radio_static(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Radio squelch + band-limited static.
	_click(L, R, v, 0.0, 0.4, 2500.0, 0.004)
	_noise(L, R, v, {"a": 0.4, "m": "bp", "fc": 1800.0, "q": 0.6, "att": 0.02, "hold": 1.1, "dec": 0.08, "am_f": 7.0 * v.r(0.7, 1.3), "am_d": 0.4, "w": 0.3})
	_crackle(L, R, v, {"a": 0.25, "dur": 1.4, "rate": 60.0, "fc": 3000.0, "q": 1.5, "bt": 0.002, "att": 0.02, "w": 0.3})
	_tone(L, R, v, {"t0": 1.25, "a": 0.15, "f": 1000.0, "att": 0.005, "hold": 0.08, "dec": 0.03})


static func _r2_cine_carillon(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Generic carillon phrase (4 bells, G major descent) - not the fight song.
	var notes: Array[float] = [783.99, 659.25, 587.33, 392.0]
	for i: int in range(notes.size()):
		var f: float = notes[i]
		_modal(L, R, v, {"t0": 0.42 * float(i), "a": 0.3, "spr": 0.4, "ij": 0.004,
			"parts": [[f, 1.0, 0.9], [f * 2.0, 0.5, 0.6], [f * 2.4, 0.35, 0.45], [f * 3.0, 0.25, 0.3], [f * 0.5, 0.4, 1.1]]})
		_click(L, R, v, 0.42 * float(i), 0.15, f * 4.0, 0.004)


static func _r2_train_whistle_steam(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Boilermaker Special two-tone steam whistle: reedy major-third chord + breathy steam + valve hiss.
	_noise(L, R, v, {"a": 0.25, "m": "hp", "fc": 3500.0, "att": 0.005, "hold": 0.05, "dec": 0.12, "w": 0.7})
	_tone(L, R, v, {"t0": 0.04, "a": 0.28, "f": 370.0, "att": 0.09, "hold": 1.35, "dec": 0.45, "h2": 0.35, "h3": 0.25, "h4": 0.1, "vib_f": 5.5, "vib_d": 0.006, "det": 4.0})
	_tone(L, R, v, {"t0": 0.06, "a": 0.25, "f": 466.0, "att": 0.1, "hold": 1.3, "dec": 0.45, "h2": 0.3, "h3": 0.2, "h4": 0.08, "vib_f": 5.0, "vib_d": 0.006, "det": -4.0})
	_noise(L, R, v, {"t0": 0.04, "a": 0.18, "m": "bp", "fc": 2100.0, "q": 1.4, "att": 0.09, "hold": 1.3, "dec": 0.45, "w": 0.8})


static func _r2_train_bell(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# Locomotive bell, clang-clang: two clapper strikes on a bronze bell.
	for t0: float in [0.0, 0.55]:
		_click(L, R, v, t0, 0.35, 2600.0, 0.004)
		_modal(L, R, v, {"t0": t0, "a": 0.4, "spr": 0.4, "ij": 0.01,
			"parts": [[540.0, 1.0, 0.9], [1290.0, 0.6, 0.6], [2010.0, 0.4, 0.4], [2870.0, 0.25, 0.25]]})


static func _r2_train_chuff(L: PackedFloat32Array, R: PackedFloat32Array, v: SfxVariant) -> void:
	# One steam-exhaust chuff (repeat at a speed-dependent rate for a running locomotive).
	_thump(L, R, v, 0.0, 0.5, 80.0, 50.0, 0.12)
	_noise(L, R, v, {"a": 0.5, "m": "bp", "fc": 650.0, "fc1": 420.0, "fsw": 0.25, "q": 0.9, "att": 0.006, "hold": 0.05, "dec": 0.22, "w": 0.6})
	_noise(L, R, v, {"t0": 0.03, "a": 0.2, "m": "hp", "fc": 3000.0, "att": 0.01, "dec": 0.3, "w": 0.8})