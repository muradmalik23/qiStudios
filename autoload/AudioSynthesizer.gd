extends Node
## AudioSynthesizer: low-level procedural audio BACKEND + legacy-API compatibility shim (autoload).
##
## BOILER DOWN audio contract (audio/AUDIO_TEAM_CONTRACT.md, docs/pve/ARCHITECTURE.md §5):
##   * The ONLY sound API is /root/AudioDirector. This autoload no longer owns music, never
##     autostarts anything and never ducks the Music bus (the Music bus sidechain does that).
##   * Legacy public methods (play_sfx, play_sfx_3d, play_aurelius_broadcast, play_pa_broadcast,
##     set_music_intensity, set_heat_intensity, trigger_train_horn, ...) are kept so existing callers
##     in other teams' files keep working, but they FORWARD to AudioDirector when it exists. Only when
##     the director is absent (or when the director itself calls back into us) do they fall back to the
##     local SynthVoicePool / AureliusVocoder backend.
##   * EventBus: the gameplay-duplicate handlers (weapon_fired, weapon_switched, player_damaged,
##     hack_mode_toggled, audio_log_collected, enemy_eliminated, heat_level_changed, boss_health_changed,
##     advisor_message, mission_*, ending_triggered, vehicle_telemetry_updated) are GONE. Only signals that
##     no gameplay script voices itself and that the director's EventRouter does not handle stay connected
##     (see LEGACY_SIGNALS). Each forwards exactly once.
##   * Nothing is created or played in _ready: the voice pool, vocoder and advisor player are created lazily
##     on first local (fallback) use. Zero idle CPU (no _process unless an advisor clip is logically playing).
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] AudioSynthesizer).

const SynthVoicePoolScript = preload("res://audio/SynthVoicePool.gd")
## Loaded lazily (not preloaded) so a broken/in-progress SFXPatches.gd can never stop this autoload from
## compiling; every use goes through the _sfx_* wrappers with has_method guards.
const SFX_PATCHES_PATH: String = "res://audio/SFXPatches.gd"
const EngineAudioNode3DScript = preload("res://audio/EngineAudioNode3D.gd")
const AureliusVocoderScript = preload("res://audio/AureliusVocoder.gd")
## Legacy sequencer is loaded lazily and ONLY for offline preview buffers (never added to the tree).
const SYNTHWAVE_SEQUENCER_PATH: String = "res://audio/SynthwaveSequencer.gd"

const DIRECTOR_PATH: NodePath = ^"/root/AudioDirector"

const BUS_MASTER: StringName = &"Master"
const BUS_SFX_WORLD: StringName = &"SFX_World"
const BUS_VEHICLES: StringName = &"Vehicles"
const BUS_MUSIC: StringName = &"Music"
const BUS_VOICE_PA: StringName = &"Voice_PA"
const BUS_VOICE_ADVISOR: StringName = &"Voice_Advisor"
## Legacy bus names (compat buses still exist in default_bus_layout.tres; prefer the new ones).
const BUS_MUSIC_SYNTHWAVE: StringName = &"Music_Synthwave"
const BUS_VOICE_AURELIUS: StringName = &"Voice_Aurelius"
const LEGACY_BUS_MAP: Dictionary = {
	&"Music_Synthwave": &"Music",
	&"Voice_Aurelius": &"Voice_PA",
}

## Voice category / priority used when forwarding AURELIUS / PA broadcasts to AudioDirector.
const BROADCAST_CATEGORY: StringName = &"announcer"
const BROADCAST_PRIORITY: int = 80
const BROADCAST_TTL_SEC: float = 6.0
## Echo guard: identical broadcast text re-arriving within this window is ignored (covers a director /
## VoiceManager that re-emits EventBus.aurelius_broadcast for HUD banners).
const BROADCAST_ECHO_WINDOW_MS: int = 1500

## EventBus signals AudioSynthesizer still listens to, and why (each forwards ONE sound):
##  aurelius_broadcast  - PA voice single path (CircuitWorkbench, KnoyGarageBay, PanopticonEye, OsmStreetLife
##                        emit it without playing audio). Voiced via AudioDirector.play_voice('announcer').
##  emp_detonated       - WeaponRig / ProjectileManager emit it INSTEAD of playing (emit-else-play pattern).
##  hack_executed       - CyberDeckAbility emits it INSTEAD of playing.
##  quickhack_selected  - GameState/CyberDeck emit only.
##  vehicle_entered/exited - VehicleController emits only.
##  advisor_dismissed   - stops the local advisor clip (no sound).
const LEGACY_SIGNALS: Array[StringName] = [
	&"aurelius_broadcast",
	&"emp_detonated",
	&"hack_executed",
	&"quickhack_selected",
	&"vehicle_entered",
	&"vehicle_exited",
	&"advisor_dismissed",
]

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

## Legacy-observable state (kept for API compatibility).
var current_music_intensity: int = 0
var current_radio_station: String = ""
## Always false now: programmatic ducking was removed (Music bus sidechain compressor ducks instead).
var is_music_ducked: bool = false
## When false, legacy calls never forward and always use the local backend (debug / isolated tests).
var forward_to_director: bool = true
var allow_dummy_driver_playback: bool = false:
	set(value):
		allow_dummy_driver_playback = value
		if _voice_pool != null:
			_voice_pool.allow_dummy_driver_playback = value
		if _vocoder != null:
			_vocoder.allow_dummy_driver_playback = value

var _initialized: bool = false
var _voice_pool: SynthVoicePoolScript = null
var _vocoder: AureliusVocoderScript = null
var _advisor_player: AudioStreamPlayer = null

var _current_heat_stars: int = 0
var _advisor_logical_playing: bool = false
var _advisor_remaining_sec: float = 0.0
var _current_advisor_clip_id: StringName = &""
var _radio_line_index: int = 0
var _event_bus_connected: bool = false
## >0 while we are inside a call into AudioDirector; re-entrant calls (the director calling back into the
## legacy API) then go to the local backend instead of looping, and EventBus echoes are ignored.
var _forward_depth: int = 0
var _last_broadcast_text_hash: int = 0
var _last_broadcast_ms: int = -100000
var _stats: Dictionary = {
	"forwarded_sfx": 0,
	"forwarded_voice": 0,
	"forwarded_music": 0,
	"local_sfx": 0,
	"local_voice": 0,
	"ignored_echo": 0,
}


func _ready() -> void:
	# Nothing is created or played here (contract: "Nothing plays in _ready"; no music autostart).
	set_process(false)
	_connect_event_bus()
	_initialized = true


func _enter_tree() -> void:
	if _initialized:
		_connect_event_bus()


func _exit_tree() -> void:
	_disconnect_event_bus()
	stop_advisor_voice()
	if is_instance_valid(_advisor_player):
		_advisor_player.stream = null
	if is_instance_valid(_vocoder):
		_vocoder.stop()
	if is_instance_valid(_voice_pool):
		_voice_pool.stop_all()
	_sfx_reap_bakes(true)


func _process(delta: float) -> void:
	if not _advisor_logical_playing:
		set_process(false)
		return
	var dt: float = clampf(delta, 0.001, 0.1) if is_finite(delta) else 0.016
	_advisor_remaining_sec -= dt
	if _advisor_remaining_sec <= 0.0:
		var native_playing: bool = _advisor_player != null and _advisor_player.playing
		if not native_playing:
			_advisor_logical_playing = false
			_current_advisor_clip_id = &""
			set_process(false)


func is_initialized() -> bool:
	return _initialized


# ==============================================================================
# Legacy SFX API (forwards to AudioDirector.play_sfx)
# ==============================================================================

## Dual-compatibility SFX trigger supporting BOTH legacy signatures:
## - Wave 1: play_sfx(patch_id, volume_db = 0.0, pitch_scale = 1.0)
## - M3 Cross-Contract: play_sfx(patch_id, world_pos: Vector3, gain_db = 0.0)  (Vector3.ZERO = 2D)
## Forwards to AudioDirector.play_sfx(id, pos_or_null, opts) exactly once when the director exists.
func play_sfx(
	patch_id: StringName,
	pos_or_volume_db: Variant = 0.0,
	gain_or_pitch: Variant = null,
	pitch_scale: float = 1.0
) -> void:
	var world_pos: Variant = null
	var vol_db: float = 0.0
	var pitch: float = pitch_scale
	if pos_or_volume_db is Vector3:
		var v: Vector3 = pos_or_volume_db as Vector3
		if v != Vector3.ZERO and v.is_finite():
			world_pos = v
		if gain_or_pitch is float or gain_or_pitch is int:
			vol_db = float(gain_or_pitch)
	else:
		if pos_or_volume_db is float or pos_or_volume_db is int:
			vol_db = float(pos_or_volume_db)
		if gain_or_pitch is float or gain_or_pitch is int:
			pitch = float(gain_or_pitch)
	_route_sfx(patch_id, world_pos, vol_db, pitch, -1.0)


func play_sfx_3d(
	patch_id: StringName,
	world_pos: Vector3,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0
) -> void:
	var pos: Variant = null
	if world_pos != Vector3.ZERO and world_pos.is_finite():
		pos = world_pos
	var max_dist: float = -1.0
	if _sfx_normalize(patch_id) == &"train_horn":
		max_dist = 220.0
	_route_sfx(patch_id, pos, volume_db, pitch_scale, max_dist)


func trigger_train_horn(world_pos: Vector3 = Vector3.ZERO) -> void:
	if world_pos == Vector3.ZERO or not world_pos.is_finite():
		_route_sfx(&"train_horn", null, -1.5, 1.0, -1.0)
	else:
		_route_sfx(&"train_horn", world_pos, -1.0, 1.0, 240.0)


# ==============================================================================
# Legacy voice / PA API (forwards to AudioDirector.play_voice, category 'announcer')
# ==============================================================================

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
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"aurelius_broadcast"):
		# HUD banners listen to this signal. When we are connected, our handler is the single voice path.
		bus.emit_signal(&"aurelius_broadcast", speaker, resolved_text, priority, duration_sec)
		if _is_connected_to(bus, &"aurelius_broadcast"):
			return
	_voice_broadcast(speaker, resolved_text, priority, duration_sec)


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


## Low-level backend primitive: renders AURELIUS vocoder speech LOCALLY on Voice_PA (no forwarding, so the
## director's VoiceManager may use it as a renderer without looping). Gameplay should use
## AudioDirector.play_voice / announce instead.
func play_aurelius_vocoder(text: String, duration_sec: float = 4.0) -> void:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return
	var safe_dur: float = clampf(duration_sec, 0.25, 30.0) if is_finite(duration_sec) else 4.0
	var pool: SynthVoicePoolScript = _ensure_voice_pool()
	if pool != null:
		var chime_wav: AudioStreamWAV = _sfx_wav(&"sfx_brightspace_chime")
		if chime_wav != null:
			pool.play_2d(chime_wav, _voice_pa_bus(), -4.0, 1.0, 4)
	var voc: AureliusVocoderScript = _ensure_vocoder()
	if voc != null:
		voc.speak(trimmed, safe_dur)
	_stats["local_voice"] = int(_stats["local_voice"]) + 1


## Dual-compatibility Witt/advisor clip playback on Voice_Advisor (local; the director has no stream API).
## - Wave 1: play_advisor_voice(stream, volume_db = 0.0) -> bool
## - M3 Cross-Contract: play_advisor_voice(stream, clip_id = &"") -> bool
## No programmatic music ducking any more (Music bus sidechain handles it).
func play_advisor_voice(
	stream: AudioStream,
	volume_db_or_clip_id: Variant = 0.0,
	volume_db: float = 0.0
) -> bool:
	if stream == null:
		return false
	var player: AudioStreamPlayer = _ensure_advisor_player()
	if player == null:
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
	player.bus = _resolve_bus(BUS_VOICE_ADVISOR)
	player.stream = stream
	player.volume_db = safe_vol
	_current_advisor_clip_id = clip_id

	var dur_sec: float = stream.get_length()
	if not is_finite(dur_sec) or dur_sec <= 0.05:
		dur_sec = 8.0
	_advisor_logical_playing = true
	_advisor_remaining_sec = dur_sec + 0.15
	set_process(true)

	if _should_call_native_play() and player.is_inside_tree():
		player.play()
	_stats["local_voice"] = int(_stats["local_voice"]) + 1
	return true


func stop_advisor_voice() -> void:
	if _advisor_player != null and is_instance_valid(_advisor_player) and _advisor_player.playing:
		_advisor_player.stop()
	_advisor_logical_playing = false
	_advisor_remaining_sec = 0.0
	_current_advisor_clip_id = &""


# ==============================================================================
# Legacy music API (forwards to AudioDirector; there is NO local music any more)
# ==============================================================================

## Legacy layer scale 0..5 -> AudioDirector.set_music_intensity(layer / 5.0). Never starts music.
func set_music_intensity(layer: int) -> void:
	current_music_intensity = clampi(layer, 0, 5)
	_forward_music_intensity(float(current_music_intensity) / 5.0)


## Legacy heat stars 0..5. Heat-driven music is gone; an explicit call only forwards an intensity hint.
func set_heat_intensity(stars: int) -> void:
	_current_heat_stars = clampi(stars, 0, 5)
	current_music_intensity = _current_heat_stars
	_forward_music_intensity(float(_current_heat_stars) / 5.0)


## Kept for API compatibility. Intentionally a no-op: the Music bus sidechain compressor does the ducking.
func duck_music(_duck_db: float = -6.0, _duration_sec: float = 0.25) -> void:
	pass


## Kept for API compatibility. Intentionally a no-op (see duck_music).
func unduck_music(_duration_sec: float = 0.4) -> void:
	pass


func set_radio_station(station_name: String, track_or_line: String = "") -> void:
	var station_trimmed: String = station_name.strip_edges()
	var resolved_line: String = track_or_line
	if not station_trimmed.is_empty() and station_trimmed.to_lower() != "off" and resolved_line.strip_edges().is_empty():
		resolved_line = _next_sable_radio_line()
	current_radio_station = station_name
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"radio_station_changed"):
		bus.emit_signal(&"radio_station_changed", station_name, resolved_line)


func tune_radio(station_name: String = SABLE_RADIO_STATION, track_or_line: String = "") -> void:
	var target_station: String = station_name.strip_edges()
	if target_station.is_empty():
		target_station = SABLE_RADIO_STATION
	set_radio_station(target_station, track_or_line)


# ==============================================================================
# Offline buffer generation (tests / previews; never touches the audio server)
# ==============================================================================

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
			return _sfx_pcm(source_kind, n)


func synthesize_preview_buffer(patch_id: StringName, frame_count: int = 2048) -> PackedVector2Array:
	return generate_test_buffer(patch_id, frame_count)


# ==============================================================================
# Telemetry & Diagnostics Getters
# ==============================================================================

func get_active_voice_count() -> int:
	return _voice_pool.get_active_voice_count() if _voice_pool != null else 0


func get_voice_steal_count() -> int:
	return _voice_pool.get_steal_count() if _voice_pool != null else 0


## Always 0.0: programmatic ducking was removed.
func get_music_duck_db() -> float:
	return 0.0


func get_music_bus_volume_db() -> float:
	var idx: int = AudioServer.get_bus_index(_resolve_bus(BUS_MUSIC))
	if idx >= 0:
		return AudioServer.get_bus_volume_db(idx)
	return 0.0


func get_vocoder_amplitude() -> float:
	return _vocoder.get_amplitude_envelope() if _vocoder != null else 0.0


func is_advisor_voice_playing() -> bool:
	if _advisor_player != null and is_instance_valid(_advisor_player) and _advisor_player.playing:
		return true
	return _advisor_logical_playing


func is_vocoder_speaking() -> bool:
	return _vocoder.is_speaking() if _vocoder != null else false


func get_advisor_bus_name() -> StringName:
	if _advisor_player != null:
		return _advisor_player.bus
	return _resolve_bus(BUS_VOICE_ADVISOR)


func get_registered_patch_ids() -> Array[StringName]:
	return _sfx_all_ids()


## Debug/test: counts of forwarded vs locally played legacy calls.
func get_forward_stats() -> Dictionary:
	return _stats.duplicate()


## Debug/test: EventBus signal names this autoload is currently connected to.
func get_connected_signal_names() -> Array[StringName]:
	var out: Array[StringName] = []
	var bus: Node = _event_bus()
	if bus == null:
		return out
	for sig: StringName in LEGACY_SIGNALS:
		if _is_connected_to(bus, sig):
			out.append(sig)
	return out


## Maps a legacy bus name to its BOILER DOWN replacement and falls back to Master when missing.
func resolve_bus_name(bus_name: StringName) -> StringName:
	return _resolve_bus(bus_name)


# ==============================================================================
# Internal: routing
# ==============================================================================

func _director() -> Node:
	if not forward_to_director or _forward_depth > 0 or not is_inside_tree():
		return null
	var d: Node = get_node_or_null(DIRECTOR_PATH)
	if d == null or d == self or not is_instance_valid(d):
		return null
	return d


func _route_sfx(patch_id: StringName, world_pos: Variant, vol_db: float, pitch: float, max_dist: float) -> void:
	if patch_id == &"":
		return
	var safe_vol: float = vol_db if is_finite(vol_db) else 0.0
	var safe_pitch: float = pitch if (is_finite(pitch) and pitch > 0.0) else 1.0
	var d: Node = _director()
	if d != null and d.has_method(&"play_sfx"):
		# opts only carries real overrides so the director's registry defaults (priority, jitter, volume)
		# stay authoritative for unspecified fields.
		var opts: Dictionary = {}
		if not is_zero_approx(safe_vol):
			opts["volume_db"] = safe_vol
		if not is_equal_approx(safe_pitch, 1.0):
			opts["pitch"] = safe_pitch
		var legacy_prio: int = _priority_for_patch(patch_id)
		if legacy_prio != 2:
			opts["priority"] = clampi(legacy_prio * 10, 0, 100)
		if max_dist > 0.0:
			opts["max_distance"] = max_dist
		_forward_depth += 1
		d.call(&"play_sfx", patch_id, world_pos, opts)
		_forward_depth -= 1
		_stats["forwarded_sfx"] = int(_stats["forwarded_sfx"]) + 1
		return
	_local_play_sfx(patch_id, world_pos, safe_vol, safe_pitch, max_dist)


func _local_play_sfx(patch_id: StringName, world_pos: Variant, vol_db: float, pitch: float, max_dist: float) -> void:
	var pool: SynthVoicePoolScript = _ensure_voice_pool()
	if pool == null:
		return
	var wav: AudioStreamWAV = _sfx_wav(patch_id)
	if wav == null:
		return
	var bus_name: StringName = _bus_for_patch(patch_id)
	var prio: int = _priority_for_patch(patch_id)
	if world_pos is Vector3:
		var dist: float = max_dist if max_dist > 0.0 else 140.0
		pool.play_3d(wav, world_pos as Vector3, bus_name, vol_db, pitch, prio, dist)
	else:
		pool.play_2d(wav, bus_name, vol_db, pitch, prio)
	_stats["local_sfx"] = int(_stats["local_sfx"]) + 1


func _forward_music_intensity(x: float) -> void:
	var d: Node = _director()
	if d == null or not d.has_method(&"set_music_intensity"):
		return  # No local music exists any more; nothing to fall back to.
	_forward_depth += 1
	d.call(&"set_music_intensity", clampf(x, 0.0, 1.0))
	_forward_depth -= 1
	_stats["forwarded_music"] = int(_stats["forwarded_music"]) + 1


func _voice_broadcast(speaker: String, line_text: String, priority: int, duration_sec: float) -> void:
	var text: String = line_text.strip_edges()
	if text.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	var h: int = text.hash()
	if h == _last_broadcast_text_hash and now - _last_broadcast_ms < BROADCAST_ECHO_WINDOW_MS:
		_stats["ignored_echo"] = int(_stats["ignored_echo"]) + 1
		return
	_last_broadcast_text_hash = h
	_last_broadcast_ms = now

	var d: Node = _director()
	if d != null and d.has_method(&"play_voice"):
		if not _is_robotic_pa_speaker(speaker):
			# Non-PA speakers (terminal/workbench toasts, NPC radio) never got synthetic speech: forward the
			# same short radio cue the local backend plays instead of voicing arbitrary text as the announcer.
			_route_sfx(&"sfx_audio_log", null, -6.0, 1.0, -1.0)
			return
		var line_id: StringName = _resolve_pa_broadcast_id(StringName(text))
		if line_id == &"":
			line_id = _pa_id_for_text(text)
		if line_id == &"":
			line_id = StringName("aurelius_%08x" % (h & 0x7fffffff))
		var prio: int = clampi(BROADCAST_PRIORITY + clampi(priority, 0, 4) * 2, 0, 100)
		var ttl: float = BROADCAST_TTL_SEC
		if is_finite(duration_sec) and duration_sec > 0.0:
			ttl = clampf(duration_sec, 4.0, 10.0)
		_forward_depth += 1
		if d.get_method_argument_count(&"play_voice") >= 6:
			d.call(&"play_voice", line_id, BROADCAST_CATEGORY, prio, ttl, text, {"speaker": &"aurelius"})
		else:
			d.call(&"play_voice", line_id, BROADCAST_CATEGORY, prio, ttl, text)
		_forward_depth -= 1
		_stats["forwarded_voice"] = int(_stats["forwarded_voice"]) + 1
		return
	_local_broadcast(speaker, text, duration_sec)


func _local_broadcast(speaker: String, line_text: String, duration_sec: float) -> void:
	if _is_robotic_pa_speaker(speaker):
		play_aurelius_vocoder(line_text, duration_sec)
	else:
		# Non-robot speakers: brief radio cue only (no fake TTS, no ducking).
		_local_play_sfx(&"sfx_audio_log", null, -6.0, 1.0, -1.0)


func _is_robotic_pa_speaker(speaker: String) -> bool:
	var spk_upper: String = speaker.strip_edges().to_upper()
	return (
		spk_upper.is_empty()
		or spk_upper.contains("AURELIUS")
		or spk_upper.contains("PAL")
		or spk_upper.contains("PETE")
		or spk_upper.contains("SYSTEM")
	)


# ==============================================================================
# Internal: lazy backend nodes
# ==============================================================================

func _ensure_voice_pool() -> SynthVoicePoolScript:
	if _voice_pool != null and is_instance_valid(_voice_pool):
		return _voice_pool
	_voice_pool = SynthVoicePoolScript.new()
	_voice_pool.name = "SynthVoicePool"
	_voice_pool.allow_dummy_driver_playback = allow_dummy_driver_playback
	add_child(_voice_pool)
	return _voice_pool


func _ensure_vocoder() -> AureliusVocoderScript:
	if _vocoder != null and is_instance_valid(_vocoder):
		return _vocoder
	_vocoder = AureliusVocoderScript.new()
	_vocoder.name = "AureliusVocoder"
	_vocoder.allow_dummy_driver_playback = allow_dummy_driver_playback
	add_child(_vocoder)
	return _vocoder


func _ensure_advisor_player() -> AudioStreamPlayer:
	if _advisor_player != null and is_instance_valid(_advisor_player):
		return _advisor_player
	_advisor_player = AudioStreamPlayer.new()
	_advisor_player.name = "AdvisorVoicePlayer"
	_advisor_player.bus = _resolve_bus(BUS_VOICE_ADVISOR)
	add_child(_advisor_player)
	_advisor_player.finished.connect(_on_advisor_player_finished)
	return _advisor_player


# ==============================================================================
# Internal: helpers
# ==============================================================================

func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	var node: Node = get_node_or_null(^"/root/EventBus")
	if is_instance_valid(node):
		return node
	return null


# --- SFXPatches (lazy, guarded) -----------------------------------------------------------------

var _sfx_script: GDScript = null
var _sfx_load_failed: bool = false
var _sfx_methods: Dictionary = {}


func _sfx() -> GDScript:
	if _sfx_script != null:
		return _sfx_script
	if _sfx_load_failed:
		return null
	if ResourceLoader.exists(SFX_PATCHES_PATH):
		_sfx_script = load(SFX_PATCHES_PATH) as GDScript
	if _sfx_script == null or not _sfx_script.can_instantiate():
		_sfx_script = null
		_sfx_load_failed = true
		push_warning("AudioSynthesizer: SFXPatches.gd unavailable; local SFX fallback disabled.")
		return null
	for m: Dictionary in _sfx_script.get_script_method_list():
		_sfx_methods[StringName(m.get("name", ""))] = true
	return _sfx_script


func _sfx_has(method: StringName) -> bool:
	return _sfx() != null and _sfx_methods.has(method)


func _sfx_normalize(patch_id: StringName) -> StringName:
	if _sfx_has(&"normalize_patch_id"):
		return StringName(_sfx_script.call(&"normalize_patch_id", patch_id))
	return patch_id


## Never bakes on the calling (main) thread: returns the cached variant 0 if SFXPatches already has it,
## otherwise queues an async bake (through the AudioDirector registry when present, else directly on the
## WorkerThreadPool) and returns null so the caller skips this one play. Sync only with --audio_sync_bake.
var _sfx_bake_tasks: Dictionary = {}   # patch -> WorkerThreadPool task id (direct path, no director)

func _sfx_wav(patch_id: StringName) -> AudioStreamWAV:
	if _sfx() == null:
		return null
	if _sfx_methods.has(&"peek_variant_streams"):
		var got: Variant = _sfx_script.call(&"peek_variant_streams", patch_id, 1)
		if got is Array and not (got as Array).is_empty() and (got as Array)[0] is AudioStreamWAV:
			return (got as Array)[0] as AudioStreamWAV
	elif _sfx_methods.has(&"get_wav_stream"):
		return _sfx_script.call(&"get_wav_stream", patch_id) as AudioStreamWAV   # old SFXPatches: no async API
	if _sfx_methods.has(&"get_wav_stream") and OS.get_cmdline_args().has("--audio_sync_bake"):
		return _sfx_script.call(&"get_wav_stream", patch_id) as AudioStreamWAV
	_sfx_request_bake(patch_id)
	return null


func _sfx_request_bake(patch_id: StringName) -> void:
	var ad: Node = get_node_or_null(^"/root/AudioDirector") if is_inside_tree() else null
	var reg: Variant = ad.get(&"registry") if ad != null else null
	if reg is Object and (reg as Object).has_method(&"request_bake"):
		(reg as Object).call(&"request_bake", patch_id, 1, true)
		return
	_sfx_reap_bakes(false)
	if _sfx_bake_tasks.has(patch_id) or not _sfx_methods.has(&"bake_async"):
		return
	var tid: int = int(_sfx_script.call(&"bake_async", patch_id, 1))
	if tid >= 0:
		_sfx_bake_tasks[patch_id] = tid


func _sfx_reap_bakes(block: bool) -> void:
	for p: StringName in _sfx_bake_tasks.keys():
		var tid: int = int(_sfx_bake_tasks[p])
		if block or WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_sfx_bake_tasks.erase(p)


func _sfx_pcm(patch_id: StringName, frame_count: int) -> PackedVector2Array:
	if _sfx_has(&"generate_patch_pcm"):
		var v: Variant = _sfx_script.call(&"generate_patch_pcm", patch_id, frame_count)
		if v is PackedVector2Array:
			return v
	return PackedVector2Array()


func _sfx_all_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	if _sfx_has(&"get_all_canonical_patch_ids"):
		var v: Variant = _sfx_script.call(&"get_all_canonical_patch_ids")
		if v is Array:
			for id_var: Variant in (v as Array):
				out.append(StringName(str(id_var)))
	return out


func _should_call_native_play() -> bool:
	return allow_dummy_driver_playback or AudioServer.get_driver_name() != "Dummy"


func _resolve_bus(bus_name: StringName) -> StringName:
	var mapped: StringName = bus_name
	if LEGACY_BUS_MAP.has(bus_name):
		var preferred: StringName = LEGACY_BUS_MAP[bus_name]
		if AudioServer.get_bus_index(preferred) >= 0:
			mapped = preferred
	if mapped != &"" and AudioServer.get_bus_index(mapped) >= 0:
		return mapped
	if bus_name == &"Voice_PA" and AudioServer.get_bus_index(BUS_VOICE_AURELIUS) >= 0:
		return BUS_VOICE_AURELIUS
	return BUS_MASTER


func _voice_pa_bus() -> StringName:
	return _resolve_bus(BUS_VOICE_PA)


func _resolve_pa_broadcast_id(raw_id: StringName) -> StringName:
	if PA_BROADCAST_LINES.has(raw_id):
		return raw_id
	var s: String = String(raw_id).strip_edges()
	if s.length() > 24:
		return &""
	var upper := StringName(s.to_upper())
	if PA_BROADCAST_LINES.has(upper):
		return upper
	return &""


## Reverse lookup: full PA line text -> its VO_PA id (so play_pa_broadcast keeps a stable line id even
## though it travels through the aurelius_broadcast signal as text).
func _pa_id_for_text(text: String) -> StringName:
	for key_var: Variant in PA_BROADCAST_LINES.keys():
		if String(PA_BROADCAST_LINES[key_var]) == text:
			return key_var as StringName
	return &""


func _next_sable_radio_line() -> String:
	if SABLE_RADIO_LINES.is_empty():
		return "99.9 FM — Radio Free Chauncey live from the Union Spire."
	var line: String = SABLE_RADIO_LINES[_radio_line_index % SABLE_RADIO_LINES.size()]
	_radio_line_index = (_radio_line_index + 1) % SABLE_RADIO_LINES.size()
	return line


func _generate_synthwave_buffer(frame_count: int, stars: int) -> PackedVector2Array:
	# Offline only: the legacy sequencer is instantiated but never added to the tree, so its _ready()
	# (and any start()) never runs.
	var script: GDScript = load(SYNTHWAVE_SEQUENCER_PATH) as GDScript
	if script == null:
		return PackedVector2Array()
	var temp: Object = script.new()
	var buf := PackedVector2Array()
	if temp != null and temp.has_method(&"generate_pcm_buffer"):
		buf = temp.call(&"generate_pcm_buffer", frame_count, stars)
	if temp is Node:
		(temp as Node).free()
	return buf


func _generate_vocoder_buffer(text: String, frame_count: int) -> PackedVector2Array:
	if _vocoder != null and is_instance_valid(_vocoder):
		return _vocoder.generate_pcm_buffer(text, frame_count)
	var temp := AureliusVocoderScript.new()
	var buf: PackedVector2Array = temp.generate_pcm_buffer(text, frame_count)
	temp.free()
	return buf


func _bus_for_patch(patch_id: StringName) -> StringName:
	var canonical: StringName = _sfx_normalize(patch_id)
	match canonical:
		&"train_horn", &"sfx_vehicle_enter", &"sfx_vehicle_exit", &"sfx_siren_wail":
			return _resolve_bus(BUS_VEHICLES)
		&"sfx_brightspace_chime":
			return _voice_pa_bus()
		_:
			return _resolve_bus(BUS_SFX_WORLD)


## Legacy 0..10 priority table (used locally; forwarded x10 only when it differs from the default 2).
func _priority_for_patch(patch_id: StringName) -> int:
	var canonical: StringName = _sfx_normalize(patch_id)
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


# ==============================================================================
# EventBus wiring (minimal; see LEGACY_SIGNALS)
# ==============================================================================

func _signal_callable(sig: StringName) -> Callable:
	match sig:
		&"aurelius_broadcast":
			return _on_aurelius_broadcast
		&"emp_detonated":
			return _on_emp_detonated
		&"hack_executed":
			return _on_hack_executed
		&"quickhack_selected":
			return _on_quickhack_selected
		&"vehicle_entered":
			return _on_vehicle_entered
		&"vehicle_exited":
			return _on_vehicle_exited
		&"advisor_dismissed":
			return _on_advisor_dismissed
	return Callable()


func _is_connected_to(bus: Node, sig: StringName) -> bool:
	if bus == null or not bus.has_signal(sig):
		return false
	var cb: Callable = _signal_callable(sig)
	return cb.is_valid() and bus.is_connected(sig, cb)


func _connect_event_bus() -> void:
	var bus: Node = _event_bus()
	if bus == null:
		return
	for sig: StringName in LEGACY_SIGNALS:
		if not bus.has_signal(sig):
			continue
		var cb: Callable = _signal_callable(sig)
		if cb.is_valid() and not bus.is_connected(sig, cb):
			bus.connect(sig, cb)
	_event_bus_connected = true


func _disconnect_event_bus() -> void:
	var bus: Node = _event_bus()
	if bus != null:
		for sig: StringName in LEGACY_SIGNALS:
			if _is_connected_to(bus, sig):
				bus.disconnect(sig, _signal_callable(sig))
	_event_bus_connected = false


func _on_advisor_player_finished() -> void:
	_advisor_logical_playing = false
	_advisor_remaining_sec = 0.0
	_current_advisor_clip_id = &""


func _on_aurelius_broadcast(speaker: String, line_text: String, priority: int, duration_sec: float) -> void:
	if _forward_depth > 0:
		# Echo of a voice line we are forwarding right now (director re-emitting for HUD banners).
		_stats["ignored_echo"] = int(_stats["ignored_echo"]) + 1
		return
	_voice_broadcast(speaker, line_text, priority, duration_sec)


func _on_emp_detonated(world_pos: Vector3, _radius: float) -> void:
	play_sfx_3d(&"emp_blast", world_pos, 1.0, 1.0)


func _on_hack_executed(target_node: Node3D, hack_action: StringName) -> void:
	var patch: StringName = hack_action if _sfx_normalize(hack_action) != &"" else &"hack_execute"
	if target_node != null and is_instance_valid(target_node) and target_node.is_inside_tree():
		play_sfx_3d(patch, target_node.global_position, -1.0, 1.0)
	else:
		play_sfx(patch, -1.0, 1.0)


func _on_quickhack_selected(_hack_id: StringName, _ram_cost: float) -> void:
	play_sfx(&"sfx_quickhack_select", -5.0, 1.0)


func _on_vehicle_entered(_vehicle: Node3D, _vehicle_spec_id: StringName) -> void:
	play_sfx(&"sfx_vehicle_enter", -2.0, 1.0)


func _on_vehicle_exited(_vehicle: Node3D, exit_pos: Vector3) -> void:
	play_sfx_3d(&"sfx_vehicle_exit", exit_pos, -2.0, 1.0)


func _on_advisor_dismissed() -> void:
	stop_advisor_voice()
