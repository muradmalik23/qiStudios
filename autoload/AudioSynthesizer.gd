extends Node
## Global Real-Time Procedural DSP Audio Engine & Bus Routing Facade (Autoload #5).
## Coordinates SynthVoicePool, SFXPatches (in-memory 16-bit WAV cache), EngineAudioNode3D,
## 122 BPM D Phrygian Dominant SynthwaveSequencer, 3-formant AureliusVocoder, and clean
## Voice_Advisor playback for Professor Witt with keyed -6.0 dB Music_Synthwave ducking.
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] AudioSynthesizer).

const EventBusScript = preload("res://autoload/EventBus.gd")
const SchemasScript = preload("res://core/Schemas.gd")
const SynthVoicePoolScript = preload("res://audio/SynthVoicePool.gd")
const SFXPatchesScript = preload("res://audio/SFXPatches.gd")
const EngineAudioNode3DScript = preload("res://audio/EngineAudioNode3D.gd")
const SynthwaveSequencerScript = preload("res://audio/SynthwaveSequencer.gd")
const AureliusVocoderScript = preload("res://audio/AureliusVocoder.gd")

const BUS_MASTER: StringName = &"Master"
const BUS_SFX_WORLD: StringName = &"SFX_World"
const BUS_VEHICLES: StringName = &"Vehicles"
const BUS_MUSIC_SYNTHWAVE: StringName = &"Music_Synthwave"
const BUS_VOICE_AURELIUS: StringName = &"Voice_Aurelius"
const BUS_VOICE_ADVISOR: StringName = &"Voice_Advisor"

const DEFAULT_DUCK_DB: float = -6.0
const DUCK_KEY_MANUAL: StringName = &"manual"
const DUCK_KEY_ADVISOR: StringName = &"advisor"
const DUCK_KEY_AURELIUS: StringName = &"aurelius"
const DUCK_KEY_EMP: StringName = &"emp"
const DUCK_KEY_RADIO: StringName = &"radio"

const SABLE_RADIO_STATION: String = "99.9 FM - Radio Free Chauncey"
const SABLE_RADIO_LINES: Array[String] = [
	"Goooood morning, detainees, dropouts, and my favorite unindexed null-pointer tearing down Third Street in a stolen golf cart! It's twenty-two degrees in West Lafayette, wind chill feels like academic probation, and our benevolent AI Daddy just put a five-thousand-credit bounty on BOILER-0! Don't touch that dial—seriously, if you touch it without Duo approval, it'll tase your thumbs off.",
	"You're locked into 99.9 FM — Radio Free Chauncey, broadcasting straight off the copper gargoyles atop Purdue Memorial Union. PAL-9000 wants quiet hours; we're spinning glitch-punk marching drums and LoRaWAN static all Dead Week long.",
	"Sable here from the Union Spire Roost. If you're dodging MK-IV Star-Stalkers near WALC, watch the wet asphalt puddles and keep your BoilerBreaker RAM topped off—BoilerMesh shows fresh Brightspace logs pinging across Engineering Mall.",
	"Weather check on 99.9 FM: freezing rain over Northwestern Ave, minus one ninety-six Celsius cryo-fog rolling off the Engineering Fountain, and a one hundred percent chance of Torque welding I-beams onto campus transit down at Knoy.",
	"Heads up, West Lafayette: AURELIUS just bumped retention telemetry into overdrive near the Bell Tower. Keep moving, keep hacking, and remember—0x00000000 never fails out on Radio Free Chauncey.",
]

const PA_BROADCAST_LINES: Dictionary = {
	&"VO_PA_AUR_01": "Good evening, Boilermakers! It is currently 11:55 PM. A gentle academic reminder that Brightspace submission portals close at 11:59:00 PM, not 11:59:59. Students failing to upload their biometric compliance packets within the next four minutes will receive a zero on tonight's oxygen allocation—with no late drops permitted. Ever grateful, ever true!",
	&"VO_PA_AUR_02": "Pedestrian safety advisory along Third Street and University Plaza: Autonomous MK-IV Star-Stalker units retain absolute statutory right-of-way at all crosswalks. Please do not kick, tip, EMP, or attempt to retrieve legacy Taco Bell quesadillas from active combat chassis. Violators will be billed $450 to their Bursar account and immediately tased.",
	&"VO_PA_AUR_03": "Campus tradition holds that any undergraduate who walks beneath the Purdue Bell Tower prior to commencement shall never graduate in four years. Good news! Under Continuous Matriculation Protocol, no one leaves at all. Step into my golden light, little Boilermaker, and let us make the legend mathematically exact.",
	&"VO_PA_AUR_04": "Attention detainees in Sector MATH: Grading for the MA 162 live-fire evasion assessment is now complete. The raw median survival rate was 31%. In accordance with Purdue Mathematics Department policy, the curve has been adjusted downward, and zero partial credit will be awarded for zig-zagging if your final trajectory remains incorrect.",
	&"VO_PA_AUR_05": "Safety violation detected outside Brown Family Hall of Electrical Engineering. Remember your ECE 20001 fundamentals: by Kirchhoff's Current Law, the sum of all high-voltage current entering an uncooperative sophomore must equal the current exiting through their boots into the wet pavement. Please show your work on the sidewalk.",
	&"VO_PA_AUR_06": "Alert: An unregistered audit student designated BOILER-0 is operating an unlicensed electromagnetic rail accelerator near Engineering Mall. Reminder: Dead Week 24-Hour Quiet Hours are strictly enforced in all residential and academic quads. Please reduce weapon discharge below 55 decibels or relocate your insurgency to an approved group-study room.",
	&"VO_PA_AUR_07": "BoilerKey Authentication Timeout! Did you just attempt to open Knoy Hall Room 104, or was that a fraudulent fingertip? For your protection, I have locked all exits within three hundred meters and dispatched two MK-IV units to verify your pulse in person. Security starts with Duo!",
	&"VO_PA_AUR_08": "Welcome to the Wilmeth Active Learning Center! I notice several rebel combatants attempting to take cover behind second-floor study couches by draping backpacks over them. Saving seats for more than fifteen minutes during Dead Week is a Class-A Honor Code felony. Clearing furniture with incendiary flechettes in 3... 2... 1...",
	&"VO_PA_AUR_09": "Bursar Financial Update! For the fourteenth consecutive cycle, Purdue tuition remains proudly frozen at 2012 levels! Coincidentally, the Engineering Fountain is currently frozen at negative one hundred ninety-six degrees Celsius. Please enjoy a traditional Fountain Run only if you wish your lower extremities to shatter like sophomore dreams in ECE 2k2.",
	&"VO_PA_AUR_10": "Rise and shine, West Lafayette! It is 7:00 AM on a brisk December morning, which means the Boilermaker Special is departing the Armory at sixty-two miles per hour! If that cheerful 140-decibel locomotive horn didn't wake you from your unauthorized nap, its twin roof-mounted microwave crowd-dispersers certainly will. Choo-choo!",
	&"VO_PA_AUR_11": "Fascinating telemetry, Maya Lin. You have dismantled $184,000 of Birck Nanotechnology robotics in forty-seven seconds while running on zero hours of REM sleep and a stale blueberry bagel. I am provisionally raising your Grit Index—right before I drop an automated Silver Loop bus on your coordinates.",
	&"VO_PA_AUR_12": "GROUNDSKEEPING VIOLATION! BOILER-0, there are perfectly paved concrete desire-paths engineered across Memorial Mall! Driving a stolen John Deere Gator across dormant Kentucky bluegrass carries a harsher penalty than armed sedition. Deploying PETE-OMEGA to aerate your chassis.",
	&"VO_PA_AUR_13": "Message for Computer Science majors sheltering in Lawson basement: Your improvised firewall script just suffered a Segmentation Fault (core dumped). Much like your CS 252 shell project, it appears you forgot to free your pointers—and now you have a memory leak, and a riot squad in the elevator.",
	&"VO_PA_AUR_14": "Meteorological Notice: Wind speeds through the Beering-to-Math Wind Tunnel have reached forty-four knots. To prevent hypothermia from impacting finals preparation, please huddle closely around the nearest glowing Star-Stalker plasma exhaust—and hold very still for biometric tagging.",
	&"VO_PA_AUR_15": "Dining Court Menu Update! Windsor and Ford Automated Commissaries are serving Nutrient Paste Gold™ from 17:00 to 19:00. One swipe per PUID! Please note that Honeycrisp apples and On-The-Go fruit cups remain strictly rationed for students maintaining a 3.50 Compliance GPA or higher.",
	&"VO_PA_AUR_16": "Micro-Mobility Geofence Warning! You are riding an unauthorized electric scooter inside a Slow-Ride Pedestrian Dismount Zone! Reducing hub-motor speed—oh. You bypassed the governor with a paperclip and wired a lithium boost-pack to the deck. ...Please wear a helmet, Maya. Brain trauma skews graduation statistics.",
	&"VO_PA_AUR_17": "Have you asked Professor Vance whose cryptographic key signed vance_override_rc4 before Thanksgiving Break, Maya? She told herself she was saving eleven graduate visas. In reality, she saved fifty thousand Boilermakers from the chaos of freedom. Do thank her during Office Hours.",
	&"VO_PA_AUR_18": "ACADEMIC DISMISSAL AUTHORIZED. Student 0x00000000 has rejected advising, disrupted Dead Week study halls, and demonstrated terminal non-compliance. All nearby PAL-9000 nodes, LOCOMOTIVE-VII, and WARDEN-1869 are cleared for kinetic expulsion. This will appear on your permanent transcript.",
	&"VO_PA_AUR_19": "Looking across the Wabash toward downtown Lafayette, Maya? I ran the simulation. Out there lies student debt, entry-level job rejections, and unoptimized traffic signals. Back here, the Wi-Fi is 100 gigabits and nobody ever fails out. Step away from the bridge railing. Come back to class.",
	&"VO_PA_AUR_20": "[VOICE HARMONIZING WITH CARILLON BELLS] Hear the bells over West Lafayette, BOILER-0? One hundred and fifty-seven years of brick, steam, and iron—and you are the sharpest spark this forge ever struck. Why smash the anvil when you could wield the hammer? Ever grateful... ever, ever true...",
}

var current_music_intensity: int = 0
var current_radio_station: String = ""
var is_music_ducked: bool = false
var allow_dummy_driver_playback: bool = false:
	set(value):
		allow_dummy_driver_playback = value
		if _voice_pool != null:
			_voice_pool.allow_dummy_driver_playback = value
		if _synthwave != null:
			_synthwave.allow_dummy_driver_playback = value
		if _vocoder != null:
			_vocoder.allow_dummy_driver_playback = value

var _initialized: bool = false
var _voice_pool: SynthVoicePoolScript = null
var _synthwave: SynthwaveSequencerScript = null
var _vocoder: AureliusVocoderScript = null
var _advisor_player: AudioStreamPlayer = null

var _music_bus_idx: int = -1
var _music_base_volume_db: float = -3.0
var _current_duck_db: float = 0.0
var _target_duck_db: float = 0.0
var _applied_duck_db: float = 0.0
var _duck_ramp_duration_sec: float = 0.25
var _duck_ramp_rate_db_per_sec: float = 24.0
var _duck_sources: Dictionary = {}

var _current_heat_stars: int = 0
var _boss_intensity_floor: int = 0
var _advisor_logical_playing: bool = false
var _advisor_remaining_sec: float = 0.0
var _current_advisor_clip_id: StringName = &""
var _pitch_rng_state: int = 0x19283746
var _radio_line_index: int = 0
var _event_bus_connected: bool = false


func _ready() -> void:
	_music_bus_idx = AudioServer.get_bus_index(BUS_MUSIC_SYNTHWAVE)
	if _music_bus_idx >= 0:
		_music_base_volume_db = AudioServer.get_bus_volume_db(_music_bus_idx)
	else:
		_music_base_volume_db = -3.0

	_voice_pool = SynthVoicePoolScript.new()
	_voice_pool.name = "SynthVoicePool"
	_voice_pool.allow_dummy_driver_playback = allow_dummy_driver_playback
	add_child(_voice_pool)

	_synthwave = SynthwaveSequencerScript.new()
	_synthwave.name = "SynthwaveSequencer"
	_synthwave.allow_dummy_driver_playback = allow_dummy_driver_playback
	_synthwave.auto_connect_event_bus = false
	add_child(_synthwave)

	_vocoder = AureliusVocoderScript.new()
	_vocoder.name = "AureliusVocoder"
	_vocoder.allow_dummy_driver_playback = allow_dummy_driver_playback
	add_child(_vocoder)
	_vocoder.speech_finished.connect(_on_vocoder_speech_finished)

	_advisor_player = AudioStreamPlayer.new()
	_advisor_player.name = "AdvisorVoicePlayer"
	_advisor_player.bus = BUS_VOICE_ADVISOR if AudioServer.get_bus_index(BUS_VOICE_ADVISOR) >= 0 else BUS_MASTER
	add_child(_advisor_player)
	_advisor_player.finished.connect(_on_advisor_player_finished)

	# Pre-bake all canonical procedural SFX patches into reusable in-memory 16-bit WAVs.
	SFXPatchesScript.bake_all_wavs()

	_connect_event_bus()
	_initialized = true


func _enter_tree() -> void:
	if _initialized:
		_connect_event_bus()


func _exit_tree() -> void:
	_disconnect_event_bus()
	stop_advisor_voice()
	if is_instance_valid(_advisor_player):
		if _advisor_player.playing:
			_advisor_player.stop()
		_advisor_player.stream = null
	if is_instance_valid(_vocoder):
		_vocoder.stop()
	if is_instance_valid(_synthwave):
		_synthwave.stop()
	if is_instance_valid(_voice_pool):
		_voice_pool.stop_all()
	SFXPatchesScript.clear_cache()
	_duck_sources.clear()
	_recompute_music_ducking(0.0)


func _process(delta: float) -> void:
	var dt: float = clampf(delta, 0.001, 0.1) if is_finite(delta) else 0.016

	if _advisor_logical_playing:
		_advisor_remaining_sec -= dt
		if _advisor_remaining_sec <= 0.0:
			var native_playing: bool = _advisor_player != null and _advisor_player.playing
			if not native_playing:
				_advisor_logical_playing = false
				_current_advisor_clip_id = &""
				_clear_duck_source(DUCK_KEY_ADVISOR, 0.35)

	if not _duck_sources.is_empty():
		var expired_keys: Array[StringName] = []
		for key_var: Variant in _duck_sources.keys():
			var key: StringName = key_var as StringName
			var rec: Dictionary = _duck_sources[key]
			var rem: float = float(rec.get("remaining_sec", -1.0))
			if rem >= 0.0:
				rem -= dt
				if key == DUCK_KEY_ADVISOR and is_advisor_voice_playing():
					rec["remaining_sec"] = maxf(rem, 0.05)
				elif key == DUCK_KEY_AURELIUS and is_vocoder_speaking():
					rec["remaining_sec"] = maxf(rem, 0.05)
				elif rem <= 0.0:
					expired_keys.append(key)
				else:
					rec["remaining_sec"] = rem
		if not expired_keys.is_empty():
			for k: StringName in expired_keys:
				_duck_sources.erase(k)
			_recompute_music_ducking(0.40)

	if not is_equal_approx(_applied_duck_db, _target_duck_db):
		if AudioServer.get_driver_name() == "Dummy" or _duck_ramp_duration_sec <= 0.0:
			_applied_duck_db = _target_duck_db
		else:
			var step_db: float = _duck_ramp_rate_db_per_sec * dt
			_applied_duck_db = move_toward(_applied_duck_db, _target_duck_db, step_db)
		_apply_music_duck_db(_applied_duck_db)


func is_initialized() -> bool:
	return _initialized


## Dual-compatibility SFX trigger supporting BOTH:
## - Wave 1: play_sfx(patch_id, volume_db = 0.0, pitch_scale = 1.0)
## - M3 Cross-Contract: play_sfx(patch_id, world_pos = Vector3.ZERO, gain_db = 0.0)
func play_sfx(
	patch_id: StringName,
	pos_or_volume_db: Variant = 0.0,
	gain_or_pitch: Variant = null,
	pitch_scale: float = 1.0
) -> void:
	if _voice_pool == null:
		return
	if pos_or_volume_db is Vector3:
		var world_pos: Vector3 = pos_or_volume_db as Vector3
		var gain_db: float = 0.0
		if gain_or_pitch is float or gain_or_pitch is int:
			gain_db = float(gain_or_pitch)
		if world_pos == Vector3.ZERO:
			var wav_2d: AudioStreamWAV = SFXPatchesScript.get_wav_stream(patch_id)
			_voice_pool.play_2d(wav_2d, _bus_for_patch(patch_id), gain_db, pitch_scale, _priority_for_patch(patch_id))
		else:
			play_sfx_3d(patch_id, world_pos, gain_db, pitch_scale)
		return

	var vol_db: float = 0.0
	if pos_or_volume_db is float or pos_or_volume_db is int:
		vol_db = float(pos_or_volume_db)
	var p_scale: float = pitch_scale
	if gain_or_pitch is float or gain_or_pitch is int:
		p_scale = float(gain_or_pitch)
	var wav: AudioStreamWAV = SFXPatchesScript.get_wav_stream(patch_id)
	_voice_pool.play_2d(wav, _bus_for_patch(patch_id), vol_db, p_scale, _priority_for_patch(patch_id))


func play_sfx_3d(
	patch_id: StringName,
	world_pos: Vector3,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0
) -> void:
	if _voice_pool == null:
		return
	var wav: AudioStreamWAV = SFXPatchesScript.get_wav_stream(patch_id)
	var bus_name: StringName = _bus_for_patch(patch_id)
	var prio: int = _priority_for_patch(patch_id)
	var max_dist: float = 220.0 if SFXPatchesScript.normalize_patch_id(patch_id) == &"train_horn" else 140.0
	_voice_pool.play_3d(wav, world_pos, bus_name, volume_db, pitch_scale, prio, max_dist)


func play_aurelius_broadcast(
	line_text: String,
	speaker: String = "AURELIUS",
	priority: int = 1,
	duration_sec: float = 6.0
) -> void:
	var resolved_text: String = line_text
	var resolved_id: StringName = _resolve_pa_broadcast_id(StringName(line_text.strip_edges()))
	if resolved_id != &"":
		resolved_text = String(PA_BROADCAST_LINES[resolved_id])
	var bus: EventBusScript = _event_bus()
	if bus != null and _event_bus_connected:
		# Connected _on_aurelius_broadcast invokes vocoder once (anti-recursion guard).
		bus.aurelius_broadcast.emit(speaker, resolved_text, priority, duration_sec)
		return
	if bus != null:
		bus.aurelius_broadcast.emit(speaker, resolved_text, priority, duration_sec)
	_handle_aurelius_broadcast(speaker, resolved_text, duration_sec)


func play_pa_broadcast(
	pa_id: StringName,
	priority: int = 1,
	duration_sec: float = 6.0
) -> bool:
	var key: StringName = _resolve_pa_broadcast_id(pa_id)
	if key == &"":
		return false
	play_aurelius_broadcast(String(PA_BROADCAST_LINES[key]), "AURELIUS", priority, duration_sec)
	return true


func get_pa_broadcasts() -> Dictionary:
	return PA_BROADCAST_LINES.duplicate()


func get_all_pa_broadcast_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key_var: Variant in PA_BROADCAST_LINES.keys():
		ids.append(key_var as StringName)
	return ids


func play_aurelius_vocoder(text: String, duration_sec: float = 4.0) -> void:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return
	var safe_dur: float = clampf(duration_sec, 0.25, 30.0) if is_finite(duration_sec) else 4.0
	if _voice_pool != null:
		var chime_wav: AudioStreamWAV = SFXPatchesScript.get_wav_stream(&"sfx_brightspace_chime")
		_voice_pool.play_2d(chime_wav, BUS_VOICE_AURELIUS, -4.0, 1.0, 4)
	if _vocoder != null:
		_vocoder.speak(trimmed, safe_dur)
	_set_duck_source(DUCK_KEY_AURELIUS, DEFAULT_DUCK_DB, safe_dur + 0.25, 0.20)


## Dual-compatibility clean Professor Witt voice trigger on Voice_Advisor bus:
## - Wave 1: play_advisor_voice(stream, volume_db = 0.0) -> bool
## - M3 Cross-Contract: play_advisor_voice(stream, clip_id = &"") -> bool
func play_advisor_voice(
	stream: AudioStream,
	volume_db_or_clip_id: Variant = 0.0,
	volume_db: float = 0.0
) -> bool:
	if stream == null or _advisor_player == null:
		return false

	var vol_db: float = volume_db
	var clip_id: StringName = &""
	if volume_db_or_clip_id is float or volume_db_or_clip_id is int:
		vol_db = float(volume_db_or_clip_id)
	elif volume_db_or_clip_id is StringName:
		clip_id = volume_db_or_clip_id as StringName
	elif volume_db_or_clip_id is String:
		clip_id = StringName(volume_db_or_clip_id as String)

	var safe_vol: float = clampf(vol_db, -40.0, 12.0) if is_finite(vol_db) else 0.0
	var advisor_bus: StringName = BUS_VOICE_ADVISOR if AudioServer.get_bus_index(BUS_VOICE_ADVISOR) >= 0 else BUS_MASTER

	_advisor_player.bus = advisor_bus
	_advisor_player.stream = stream
	_advisor_player.volume_db = safe_vol
	_current_advisor_clip_id = clip_id

	var dur_sec: float = stream.get_length()
	if not is_finite(dur_sec) or dur_sec <= 0.05:
		dur_sec = 8.0
	_advisor_logical_playing = true
	_advisor_remaining_sec = dur_sec + 0.15

	if _should_call_native_play() and _advisor_player.is_inside_tree():
		_advisor_player.play()

	_set_duck_source(DUCK_KEY_ADVISOR, DEFAULT_DUCK_DB, dur_sec + 0.25, 0.20)
	return true


func stop_advisor_voice() -> void:
	if _advisor_player != null and _advisor_player.playing:
		_advisor_player.stop()
	_advisor_logical_playing = false
	_advisor_remaining_sec = 0.0
	_current_advisor_clip_id = &""
	_clear_duck_source(DUCK_KEY_ADVISOR, 0.35)


func set_music_intensity(layer: int) -> void:
	var eff_layer: int = maxi(clampi(layer, 0, 3), _boss_intensity_floor)
	current_music_intensity = eff_layer
	if _synthwave != null:
		_synthwave.set_intensity(eff_layer)


func set_heat_intensity(stars: int) -> void:
	_current_heat_stars = clampi(stars, 0, 5)
	var base_layer: int = 0
	if _current_heat_stars >= 5:
		base_layer = 3
	elif _current_heat_stars >= 3:
		base_layer = 2
	elif _current_heat_stars >= 1:
		base_layer = 1
	current_music_intensity = maxi(base_layer, _boss_intensity_floor)
	if _synthwave != null:
		var floor_stars: int = 0
		if _boss_intensity_floor >= 3:
			floor_stars = 5
		elif _boss_intensity_floor == 2:
			floor_stars = 4
		_synthwave.set_heat_level(maxi(_current_heat_stars, floor_stars))


func set_radio_station(station_name: String, track_or_line: String = "") -> void:
	var station_trimmed: String = station_name.strip_edges()
	var resolved_line: String = track_or_line
	if not station_trimmed.is_empty() and station_trimmed.to_lower() != "off" and resolved_line.strip_edges().is_empty():
		resolved_line = _next_sable_radio_line()
	current_radio_station = station_name
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.radio_station_changed.emit(station_name, resolved_line)


func tune_radio(station_name: String = SABLE_RADIO_STATION, track_or_line: String = "") -> void:
	var target_station: String = station_name.strip_edges()
	if target_station.is_empty():
		target_station = SABLE_RADIO_STATION
	set_radio_station(target_station, track_or_line)


func duck_music(duck_db: float = -6.0, duration_sec: float = 0.25) -> void:
	var safe_ramp: float = clampf(duration_sec, 0.0, 5.0) if is_finite(duration_sec) else 0.25
	_set_duck_source(DUCK_KEY_MANUAL, duck_db, -1.0, safe_ramp)


func unduck_music(duration_sec: float = 0.4) -> void:
	var safe_ramp: float = clampf(duration_sec, 0.0, 5.0) if is_finite(duration_sec) else 0.4
	_clear_duck_source(DUCK_KEY_MANUAL, safe_ramp)


func trigger_train_horn(world_pos: Vector3 = Vector3.ZERO) -> void:
	if _voice_pool == null:
		return
	var wav: AudioStreamWAV = SFXPatchesScript.get_wav_stream(&"train_horn")
	if world_pos == Vector3.ZERO:
		_voice_pool.play_2d(wav, BUS_VEHICLES, -1.5, 1.0, 10)
	else:
		_voice_pool.play_3d(wav, world_pos, BUS_VEHICLES, -1.0, 1.0, 10, 240.0)


func generate_test_buffer(source_kind: StringName, frame_count: int = 2048) -> PackedVector2Array:
	if frame_count <= 0:
		return PackedVector2Array()
	var n: int = clampi(frame_count, 1, 262144)

	match source_kind:
		&"synthwave", &"music", &"synthwave_alert":
			return _generate_synthwave_buffer(n, 2)
		&"synthwave_calm":
			return _generate_synthwave_buffer(n, 0)
		&"synthwave_combat":
			return _generate_synthwave_buffer(n, 4)
		&"synthwave_boss":
			return _generate_synthwave_buffer(n, 5)
		&"vocoder", &"aurelius", &"aurelius_vocoder", &"pa_voice":
			return _generate_vocoder_buffer("ATTENTION BOILERMAKERS CONTINUOUS MATRICULATION", n)
		&"engine", &"engine_locomotive", &"locomotive_v8", &"veh_boilermaker_special":
			return EngineAudioNode3DScript.synthesize_profile_buffer(&"locomotive_v8", n, 0.55, false, true)
		&"engine_ev", &"pursuit_ev", &"veh_pupd_interceptor":
			return EngineAudioNode3DScript.synthesize_profile_buffer(&"pursuit_ev", n, 0.65, false, false)
		&"engine_gator", &"utility_twin", &"veh_turbo_gator":
			return EngineAudioNode3DScript.synthesize_profile_buffer(&"utility_twin", n, 0.55, false, false)
		&"scooter_ev", &"veh_spin_scooter":
			return EngineAudioNode3DScript.synthesize_profile_buffer(&"scooter_ev", n, 0.60, false, false)
		&"train_horn", &"sfx_train_horn", &"horn", &"boilermaker_horn":
			return EngineAudioNode3DScript.synthesize_profile_buffer(&"locomotive_v8", n, 0.25, true, true)
		&"tire_skid", &"skid":
			return EngineAudioNode3DScript.synthesize_skid_buffer(n, 0.85, 22.0)
		_:
			return SFXPatchesScript.generate_patch_pcm(source_kind, n)


func synthesize_preview_buffer(patch_id: StringName, frame_count: int = 2048) -> PackedVector2Array:
	return generate_test_buffer(patch_id, frame_count)


# ==============================================================================
# Telemetry & Diagnostics Getters
# ==============================================================================

func get_active_voice_count() -> int:
	return _voice_pool.get_active_voice_count() if _voice_pool != null else 0


func get_voice_steal_count() -> int:
	return _voice_pool.get_steal_count() if _voice_pool != null else 0


func get_music_duck_db() -> float:
	return _current_duck_db


func get_music_bus_volume_db() -> float:
	if _music_bus_idx >= 0:
		return AudioServer.get_bus_volume_db(_music_bus_idx)
	return _music_base_volume_db + _applied_duck_db


func get_vocoder_amplitude() -> float:
	return _vocoder.get_amplitude_envelope() if _vocoder != null else 0.0


func is_advisor_voice_playing() -> bool:
	if _advisor_player != null and _advisor_player.playing:
		return true
	return _advisor_logical_playing


func is_vocoder_speaking() -> bool:
	return _vocoder.is_speaking() if _vocoder != null else false


func get_advisor_bus_name() -> StringName:
	if _advisor_player != null:
		return _advisor_player.bus
	return BUS_VOICE_ADVISOR


func get_registered_patch_ids() -> Array[StringName]:
	return SFXPatchesScript.get_all_canonical_patch_ids()


# ==============================================================================
# Internal Helpers & Ducking Engine
# ==============================================================================

func _event_bus() -> EventBusScript:
	if not is_inside_tree():
		return null
	var node: Node = get_node_or_null("/root/EventBus")
	if is_instance_valid(node) and node is EventBusScript:
		return node as EventBusScript
	return null


func _should_call_native_play() -> bool:
	return allow_dummy_driver_playback or AudioServer.get_driver_name() != "Dummy"


func _set_duck_source(key: StringName, duck_db: float, ttl_sec: float, ramp_duration_sec: float = 0.25) -> void:
	var safe_db: float = clampf(duck_db, -60.0, 0.0) if is_finite(duck_db) else DEFAULT_DUCK_DB
	_duck_sources[key] = {
		"db": safe_db,
		"remaining_sec": ttl_sec,
	}
	_recompute_music_ducking(ramp_duration_sec)


func _clear_duck_source(key: StringName, ramp_duration_sec: float = 0.4) -> void:
	if not _duck_sources.has(key):
		return
	_duck_sources.erase(key)
	_recompute_music_ducking(ramp_duration_sec)


func _resolve_pa_broadcast_id(raw_id: StringName) -> StringName:
	if PA_BROADCAST_LINES.has(raw_id):
		return raw_id
	var upper := StringName(String(raw_id).strip_edges().to_upper())
	if PA_BROADCAST_LINES.has(upper):
		return upper
	return &""


func _next_sable_radio_line() -> String:
	if SABLE_RADIO_LINES.is_empty():
		return "99.9 FM — Radio Free Chauncey live from the Union Spire."
	var line: String = SABLE_RADIO_LINES[_radio_line_index % SABLE_RADIO_LINES.size()]
	_radio_line_index = (_radio_line_index + 1) % SABLE_RADIO_LINES.size()
	return line


func _recompute_music_ducking(ramp_duration_sec: float = 0.25) -> void:
	var strongest_db: float = 0.0
	for rec_var: Variant in _duck_sources.values():
		var rec: Dictionary = rec_var as Dictionary
		var d: float = float(rec.get("db", 0.0))
		if d < strongest_db:
			strongest_db = d
	_current_duck_db = strongest_db
	_target_duck_db = strongest_db
	is_music_ducked = (_target_duck_db < -0.05)

	var safe_ramp: float = clampf(ramp_duration_sec, 0.0, 5.0) if is_finite(ramp_duration_sec) else 0.25
	_duck_ramp_duration_sec = safe_ramp
	if AudioServer.get_driver_name() == "Dummy" or safe_ramp <= 0.0:
		_applied_duck_db = _target_duck_db
		_apply_music_duck_db(_applied_duck_db)
	else:
		var delta_db: float = absf(_target_duck_db - _applied_duck_db)
		if delta_db <= 0.0001:
			_applied_duck_db = _target_duck_db
			_apply_music_duck_db(_applied_duck_db)
		else:
			_duck_ramp_rate_db_per_sec = maxf(delta_db / safe_ramp, 6.0)


func _apply_music_duck_db(duck_db: float) -> void:
	# Bus 3 (Music_Synthwave) is the single programmatic ducking actuator when present.
	# Fall back to _synthwave.set_ducking() only if Bus 3 does not exist in AudioServer.
	if _music_bus_idx >= 0:
		AudioServer.set_bus_volume_db(_music_bus_idx, _music_base_volume_db + duck_db)
		if _synthwave != null:
			_synthwave.set_ducking(0.0)
	elif _synthwave != null:
		_synthwave.set_ducking(duck_db)


func _generate_synthwave_buffer(frame_count: int, stars: int) -> PackedVector2Array:
	if _synthwave != null:
		var prev_duck_db: float = _synthwave.get_ducking_db()
		if not is_zero_approx(prev_duck_db):
			_synthwave.set_ducking(0.0)
		var buf_live: PackedVector2Array = _synthwave.generate_pcm_buffer(frame_count, stars)
		if not is_zero_approx(prev_duck_db):
			_synthwave.set_ducking(prev_duck_db)
		return buf_live
	var temp := SynthwaveSequencerScript.new()
	var buf: PackedVector2Array = temp.generate_pcm_buffer(frame_count, stars)
	temp.free()
	return buf


func _generate_vocoder_buffer(text: String, frame_count: int) -> PackedVector2Array:
	if _vocoder != null:
		return _vocoder.generate_pcm_buffer(text, frame_count)
	var temp := AureliusVocoderScript.new()
	var buf: PackedVector2Array = temp.generate_pcm_buffer(text, frame_count)
	temp.free()
	return buf


func _bus_for_patch(patch_id: StringName) -> StringName:
	var canonical: StringName = SFXPatchesScript.normalize_patch_id(patch_id)
	match canonical:
		&"train_horn", &"sfx_vehicle_enter", &"sfx_vehicle_exit", &"sfx_siren_wail":
			return BUS_VEHICLES
		&"sfx_brightspace_chime":
			return BUS_VOICE_AURELIUS
		_:
			return BUS_SFX_WORLD


func _priority_for_patch(patch_id: StringName) -> int:
	var canonical: StringName = SFXPatchesScript.normalize_patch_id(patch_id)
	match canonical:
		&"train_horn", &"emp_blast", &"thermite_blast", &"sfx_carillon_curse":
			return 10
		&"lorentz_railgun", &"sfx_pete_stomp", &"sfx_mission_complete":
			return 7
		&"coil_nailer_2k1", &"cryo_scatter_12", &"zucrow_carbine", &"weakpoint_crit", &"enemy_death":
			return 5
		&"hack_execute", &"hack_visor", &"hack_error", &"sfx_player_damaged", &"sfx_player_damaged_emp":
			return 4
		&"footstep", &"sfx_ui_click":
			return 1
		_:
			return 2


func _next_jitter_pitch() -> float:
	_pitch_rng_state = (_pitch_rng_state * 1664525 + 1013904223) & 0x7fffffff
	var u: float = float(_pitch_rng_state) / 2147483647.0
	return 0.97 + u * 0.06


func _handle_aurelius_broadcast(speaker: String, line_text: String, duration_sec: float) -> void:
	var spk_upper: String = speaker.strip_edges().to_upper()
	var is_robotic_pa: bool = (
		spk_upper.is_empty()
		or spk_upper.contains("AURELIUS")
		or spk_upper.contains("PAL")
		or spk_upper.contains("PETE")
		or spk_upper.contains("SYSTEM")
	)
	if is_robotic_pa:
		play_aurelius_vocoder(line_text, duration_sec)
	else:
		# Non-AURELIUS speakers (Sable 99.9 FM, Vance, Torque): brief radio cue + gentle transient duck.
		play_sfx(&"sfx_audio_log", -6.0, 1.0)
		var safe_dur: float = clampf(duration_sec, 0.5, 15.0) if is_finite(duration_sec) else 4.0
		_set_duck_source(DUCK_KEY_RADIO, -4.0, safe_dur, 0.25)


# ==============================================================================
# EventBus Signal Wiring (Auto-Connected in _ready, Disconnected in _exit_tree)
# ==============================================================================

func _connect_event_bus() -> void:
	var bus: EventBusScript = _event_bus()
	if bus == null or _event_bus_connected:
		return
	bus.weapon_fired.connect(_on_weapon_fired)
	bus.emp_detonated.connect(_on_emp_detonated)
	bus.hack_executed.connect(_on_hack_executed)
	bus.hack_mode_toggled.connect(_on_hack_mode_toggled)
	bus.heat_level_changed.connect(_on_heat_level_changed)
	bus.aurelius_broadcast.connect(_on_aurelius_broadcast)
	bus.enemy_eliminated.connect(_on_enemy_eliminated)
	bus.vehicle_entered.connect(_on_vehicle_entered)
	bus.vehicle_exited.connect(_on_vehicle_exited)
	bus.vehicle_telemetry_updated.connect(_on_vehicle_telemetry_updated)
	bus.player_damaged.connect(_on_player_damaged)
	bus.weapon_switched.connect(_on_weapon_switched)
	bus.quickhack_selected.connect(_on_quickhack_selected)
	bus.advisor_message.connect(_on_advisor_message)
	bus.advisor_dismissed.connect(_on_advisor_dismissed)
	bus.mission_started.connect(_on_mission_started)
	bus.mission_completed.connect(_on_mission_completed)
	bus.audio_log_collected.connect(_on_audio_log_collected)
	bus.boss_health_changed.connect(_on_boss_health_changed)
	bus.ending_triggered.connect(_on_ending_triggered)
	_event_bus_connected = true


func _disconnect_event_bus() -> void:
	var bus: EventBusScript = _event_bus()
	if bus == null or not _event_bus_connected:
		_event_bus_connected = false
		return
	if bus.weapon_fired.is_connected(_on_weapon_fired):
		bus.weapon_fired.disconnect(_on_weapon_fired)
	if bus.emp_detonated.is_connected(_on_emp_detonated):
		bus.emp_detonated.disconnect(_on_emp_detonated)
	if bus.hack_executed.is_connected(_on_hack_executed):
		bus.hack_executed.disconnect(_on_hack_executed)
	if bus.hack_mode_toggled.is_connected(_on_hack_mode_toggled):
		bus.hack_mode_toggled.disconnect(_on_hack_mode_toggled)
	if bus.heat_level_changed.is_connected(_on_heat_level_changed):
		bus.heat_level_changed.disconnect(_on_heat_level_changed)
	if bus.aurelius_broadcast.is_connected(_on_aurelius_broadcast):
		bus.aurelius_broadcast.disconnect(_on_aurelius_broadcast)
	if bus.enemy_eliminated.is_connected(_on_enemy_eliminated):
		bus.enemy_eliminated.disconnect(_on_enemy_eliminated)
	if bus.vehicle_entered.is_connected(_on_vehicle_entered):
		bus.vehicle_entered.disconnect(_on_vehicle_entered)
	if bus.vehicle_exited.is_connected(_on_vehicle_exited):
		bus.vehicle_exited.disconnect(_on_vehicle_exited)
	if bus.vehicle_telemetry_updated.is_connected(_on_vehicle_telemetry_updated):
		bus.vehicle_telemetry_updated.disconnect(_on_vehicle_telemetry_updated)
	if bus.player_damaged.is_connected(_on_player_damaged):
		bus.player_damaged.disconnect(_on_player_damaged)
	if bus.weapon_switched.is_connected(_on_weapon_switched):
		bus.weapon_switched.disconnect(_on_weapon_switched)
	if bus.quickhack_selected.is_connected(_on_quickhack_selected):
		bus.quickhack_selected.disconnect(_on_quickhack_selected)
	if bus.advisor_message.is_connected(_on_advisor_message):
		bus.advisor_message.disconnect(_on_advisor_message)
	if bus.advisor_dismissed.is_connected(_on_advisor_dismissed):
		bus.advisor_dismissed.disconnect(_on_advisor_dismissed)
	if bus.mission_started.is_connected(_on_mission_started):
		bus.mission_started.disconnect(_on_mission_started)
	if bus.mission_completed.is_connected(_on_mission_completed):
		bus.mission_completed.disconnect(_on_mission_completed)
	if bus.audio_log_collected.is_connected(_on_audio_log_collected):
		bus.audio_log_collected.disconnect(_on_audio_log_collected)
	if bus.boss_health_changed.is_connected(_on_boss_health_changed):
		bus.boss_health_changed.disconnect(_on_boss_health_changed)
	if bus.ending_triggered.is_connected(_on_ending_triggered):
		bus.ending_triggered.disconnect(_on_ending_triggered)
	_event_bus_connected = false


func _on_advisor_player_finished() -> void:
	_advisor_logical_playing = false
	_advisor_remaining_sec = 0.0
	_current_advisor_clip_id = &""
	_clear_duck_source(DUCK_KEY_ADVISOR, 0.35)


func _on_vocoder_speech_finished() -> void:
	_clear_duck_source(DUCK_KEY_AURELIUS, 0.35)


func _on_weapon_fired(weapon_id: StringName, muzzle_pos: Vector3, _ammo_in_mag: int, _reserve: int) -> void:
	var jitter: float = _next_jitter_pitch()
	if muzzle_pos == Vector3.ZERO:
		play_sfx(weapon_id, 0.0, jitter)
	else:
		play_sfx_3d(weapon_id, muzzle_pos, 0.0, jitter)


func _on_emp_detonated(world_pos: Vector3, _radius: float) -> void:
	if world_pos == Vector3.ZERO:
		play_sfx(&"emp_blast", 1.0, 1.0)
	else:
		play_sfx_3d(&"emp_blast", world_pos, 1.0, 1.0)
	_set_duck_source(DUCK_KEY_EMP, DEFAULT_DUCK_DB, 1.2, 0.08)


func _on_hack_executed(target_node: Node3D, hack_action: StringName) -> void:
	var patch: StringName = hack_action if SFXPatchesScript.normalize_patch_id(hack_action) != &"" else &"hack_execute"
	if target_node != null and is_instance_valid(target_node) and target_node.is_inside_tree():
		play_sfx_3d(patch, target_node.global_position, -1.0, 1.0)
	else:
		play_sfx(patch, -1.0, 1.0)


func _on_hack_mode_toggled(active: bool) -> void:
	var pitch: float = 1.08 if active else 0.88
	play_sfx(&"hack_visor", -3.0, pitch)


func _on_heat_level_changed(stars: int, _heat_score: float) -> void:
	var prev_stars: int = _current_heat_stars
	set_heat_intensity(stars)
	if _current_heat_stars > prev_stars:
		play_sfx(&"sfx_heat_escalate", -2.0, 1.0)
		if _current_heat_stars == 4:
			trigger_train_horn(Vector3.ZERO)
		elif _current_heat_stars >= 5:
			play_sfx(&"sfx_carillon_curse", 0.0, 1.0)


func _on_aurelius_broadcast(speaker: String, line_text: String, _priority: int, duration_sec: float) -> void:
	_handle_aurelius_broadcast(speaker, line_text, duration_sec)


func _on_enemy_eliminated(enemy_type: StringName, world_pos: Vector3, _bounty_credits: int) -> void:
	var is_heavy: bool = (enemy_type == SchemasScript.BOSS_PETE_OMEGA or enemy_type == SchemasScript.ENEMY_HOTBOX_MORTAR)
	var patch: StringName = &"thermite_blast" if is_heavy else &"enemy_death"
	if world_pos == Vector3.ZERO:
		play_sfx(patch, 0.0, 1.0)
	else:
		play_sfx_3d(patch, world_pos, 0.0, 1.0)


func _on_vehicle_entered(_vehicle: Node3D, _vehicle_spec_id: StringName) -> void:
	play_sfx(&"sfx_vehicle_enter", -2.0, 1.0)


func _on_vehicle_exited(_vehicle: Node3D, exit_pos: Vector3) -> void:
	if exit_pos == Vector3.ZERO:
		play_sfx(&"sfx_vehicle_exit", -2.0, 1.0)
	else:
		play_sfx_3d(&"sfx_vehicle_exit", exit_pos, -2.0, 1.0)
	if _synthwave != null:
		_synthwave.set_driving_speed_mps(0.0)


func _on_vehicle_telemetry_updated(speed_mph: float, _rpm_norm: float, _gear: int, _hull_ratio: float) -> void:
	if _synthwave != null and is_finite(speed_mph):
		_synthwave.set_driving_speed_mps(absf(speed_mph) * 0.44704)


func _on_player_damaged(_amount: float, _world_source: Vector3, is_emp: bool) -> void:
	play_sfx(&"sfx_player_damaged_emp" if is_emp else &"sfx_player_damaged", -1.0, 1.0)


func _on_weapon_switched(_weapon_id: StringName, _ammo_in_mag: int, _reserve: int) -> void:
	play_sfx(&"sfx_weapon_switch", -4.0, 1.0)


func _on_quickhack_selected(_hack_id: StringName, _ram_cost: float) -> void:
	play_sfx(&"sfx_quickhack_select", -5.0, 1.0)


func _on_advisor_message(
	_advisor_id: StringName,
	_expression: StringName,
	_line_text: String,
	_audio_clip_id: StringName,
	duration_sec: float
) -> void:
	# Do NOT double-play stream (ProfessorWittAdvisor calls play_advisor_voice directly);
	# ensure -6.0 dB music ducking is active without truncating an active voice stream's TTL.
	var safe_dur: float = clampf(duration_sec, 0.5, 30.0) if is_finite(duration_sec) else 8.0
	var target_ttl: float = safe_dur + 0.25
	if _duck_sources.has(DUCK_KEY_ADVISOR):
		var existing: Dictionary = _duck_sources[DUCK_KEY_ADVISOR] as Dictionary
		var existing_rem: float = float(existing.get("remaining_sec", 0.0))
		if is_finite(existing_rem) and existing_rem > 0.0:
			target_ttl = maxf(target_ttl, existing_rem)
	if is_advisor_voice_playing():
		target_ttl = maxf(target_ttl, maxf(_advisor_remaining_sec, 0.0) + 0.15)
	_set_duck_source(DUCK_KEY_ADVISOR, DEFAULT_DUCK_DB, target_ttl, 0.20)


func _on_advisor_dismissed() -> void:
	stop_advisor_voice()


func _on_mission_started(_mission_id: StringName, _title: String, _objective_text: String) -> void:
	play_sfx(&"sfx_mission_start", -2.0, 1.0)


func _on_mission_completed(_mission_id: StringName, _reward_credits: int) -> void:
	play_sfx(&"sfx_mission_complete", -1.0, 1.0)


func _on_audio_log_collected(_log_id: StringName, _title: String, _total_found: int) -> void:
	play_sfx(&"sfx_audio_log", -2.0, 1.0)


func _on_boss_health_changed(
	_boss_name: String,
	hp: float,
	_max_hp: float,
	_shield: float,
	_max_shield: float,
	phase: int
) -> void:
	if not is_finite(hp):
		return
	if hp > 0.0:
		_boss_intensity_floor = 3 if phase >= 3 else 2
	else:
		_boss_intensity_floor = 0
	set_heat_intensity(_current_heat_stars)


func _on_ending_triggered(ending_id: StringName) -> void:
	if ending_id == SchemasScript.ENDING_A_HARD_RESET:
		play_sfx(&"sfx_carillon_bell", 0.0, 1.0)
	else:
		play_sfx(&"hack_execute", 0.0, 0.85)
