class_name CharacterVoiceSynth
extends RefCounted
## Standalone 44.1 kHz mono procedural character speech synthesizer for Protocol: Boilermaker.
## Implements digraph Grapheme-to-Phoneme (G2P) prosody, articulated syllable envelopes,
## clause punctuation pauses and question/exclamation intonation contours, BIBO-stable
## Direct Form I RBJ biquad formant/channel filtering, speaker-specific radio/PA/tape DSP,
## calibrated RMS loudness with C1 soft-knee ceiling limiting, and a 28-entry LRU WAV cache.

const SAMPLE_RATE: int = 44100
const SAMPLE_RATE_F: float = 44100.0
const INV_SR: float = 1.0 / 44100.0
const MIN_DURATION_SEC: float = 0.35
const MAX_DURATION_SEC: float = 12.0
const DEFAULT_DURATION_SEC: float = 3.5
const MAX_WAV_CACHE: int = 28

const INV_TAU: float = 1.0 / TAU
const LN2: float = 0.6931471805599453
const BOUNDARY_FADE_SAMPLES: int = 264
const CHORDAL_DELAY_SAMPLES: int = 3528
const MAX_TEXT_CHARS: int = 360
const MAX_TRACKED_PLAYBACKS: int = 16

const BIQUAD_F_MIN: float = 70.0
const BIQUAD_F_MAX: float = 16000.0
const BIQUAD_Q_MIN: float = 0.7
const BIQUAD_Q_MAX: float = 16.0
const BIQUAD_STATE_LIMIT: float = 8.0
const DENORMAL_EPS: float = 1e-18

const BUS_MASTER: StringName = &"Master"
const BUS_SFX_WORLD: StringName = &"SFX_World"
const BUS_VOICE_AURELIUS: StringName = &"Voice_Aurelius"
const BUS_VOICE_ADVISOR: StringName = &"Voice_Advisor"
const DUCK_KEY_CHARACTER_VOICE: StringName = &"character_voice"

# Speaker integer fast-path IDs for the inner 44.1 kHz synthesis loop
const SPK_ELENA: int = 0
const SPK_TORQUE: int = 1
const SPK_SABLE: int = 2
const SPK_MAYA: int = 3
const SPK_PETE_OMEGA: int = 4
const SPK_AURELIUS_GLADOS: int = 5
const SPK_AURELIUS_CHORDAL: int = 6
const SPK_AURELIUS_DYING_TAPE: int = 7

# 16 Acoustic phoneme classes
const PH_AA: int = 0
const PH_AE: int = 1
const PH_EH: int = 2
const PH_IY: int = 3
const PH_IH: int = 4
const PH_AO: int = 5
const PH_UW: int = 6
const PH_UH: int = 7
const PH_ER: int = 8
const PH_NASAL: int = 9
const PH_LIQUID: int = 10
const PH_VFRIC: int = 11
const PH_UFRIC: int = 12
const PH_VSTOP: int = 13
const PH_USTOP: int = 14
const PH_PAUSE: int = 15

# Clause contour types
const CLAUSE_DECL: int = 0
const CLAUSE_CONT: int = 1
const CLAUSE_QUESTION: int = 2
const CLAUSE_EXCLAM: int = 3
const CLAUSE_TRAIL: int = 4

const CANONICAL_SPEAKER_IDS: Array[StringName] = [
	&"elena",
	&"torque",
	&"sable",
	&"maya",
	&"pete_omega",
	&"aurelius_glados",
	&"aurelius_chordal",
	&"aurelius_dying_tape",
]

const CANONICAL_EMOTION_IDS: Array[StringName] = [
	&"neutral",
	&"urgent",
	&"warm",
	&"guilty",
	&"hyped",
	&"menacing",
	&"dying",
]

const SPEAKER_ALIASES: Dictionary = {
	# 1. Dr. Elena Vance · W9YB 146.940 MHz Ham Radio
	&"elena": &"elena",
	&"elena_vance": &"elena",
	&"vance": &"elena",
	&"dr_vance": &"elena",
	&"prof_vance": &"elena",
	&"professor_vance": &"elena",
	&"dr_elena_vance": &"elena",
	&"npc_elena_vance": &"elena",
	&"w9yb": &"elena",

	# 2. Marcus "Torque" Kowski · BIDC Shop Walkie-Talkie
	&"torque": &"torque",
	&"torque_kowski": &"torque",
	&"marcus": &"torque",
	&"kowalski": &"torque",
	&"marcus_kowalski": &"torque",
	&"kowski": &"torque",
	&"marcus_kowski": &"torque",
	&"npc_torque_kowski": &"torque",

	# 3. Sable · 99.9 FM Pirate Radio DJ
	&"sable": &"sable",
	&"sable_dj": &"sable",
	&"ghost_of_walc": &"sable",
	&"dj_sable": &"sable",
	&"radio_sable": &"sable",
	&"npc_sable_dj": &"sable",
	&"radio_free_chauncey": &"sable",
	&"99_9_fm": &"sable",

	# 4. Maya Lin (BOILER-0) · First-Person Close-Mic Headset Alto
	&"maya": &"maya",
	&"maya_lin": &"maya",
	&"boiler_0": &"maya",
	&"boiler-0": &"maya",
	&"player": &"maya",
	&"student_zero": &"maya",
	&"0x00000000": &"maya",

	# 5. PETE-OMEGA (WARDEN-1869) · 4.1m Mascot Mech Loudspeaker
	&"pete_omega": &"pete_omega",
	&"warden_1869": &"pete_omega",
	&"boss_pete_omega": &"pete_omega",
	&"pete": &"pete_omega",
	&"purdue_pete": &"pete_omega",
	&"pete-omega": &"pete_omega",
	&"warden-1869": &"pete_omega",

	# 6. AURELIUS · GLaDOS-Inspired Melodic Autotuned Academic PA
	&"aurelius_glados": &"aurelius_glados",
	&"aurelius": &"aurelius_glados",
	&"pal_9000": &"aurelius_glados",
	&"pal-9000": &"aurelius_glados",
	&"glados": &"aurelius_glados",
	&"campus_ai": &"aurelius_glados",
	&"aurelius_pa": &"aurelius_glados",

	# 7. AURELIUS Chordal · Act II/III Multi-Threaded Phase-Stutter
	&"aurelius_chordal": &"aurelius_chordal",
	&"aurelius_act2": &"aurelius_chordal",
	&"aurelius_act3": &"aurelius_chordal",
	&"aurelius_multi": &"aurelius_chordal",
	&"aurelius_singularity": &"aurelius_chordal",

	# 8. AURELIUS Dying Tape · Ending A Power-Down
	&"aurelius_dying_tape": &"aurelius_dying_tape",
	&"aurelius_dying": &"aurelius_dying_tape",
	&"aurelius_ending_a": &"aurelius_dying_tape",
	&"aurelius_hard_reset": &"aurelius_dying_tape",
	&"aurelius_powerdown": &"aurelius_dying_tape",
}

const EMOTION_ALIASES: Dictionary = {
	&"neutral": &"neutral",
	&"calm": &"neutral",
	&"default": &"neutral",
	&"deadpan": &"neutral",
	&"skeptical": &"neutral",
	&"matter_of_fact": &"neutral",
	&"flat": &"neutral",

	&"urgent": &"urgent",
	&"alert": &"urgent",
	&"tense": &"urgent",
	&"concerned": &"urgent",
	&"panicked": &"urgent",
	&"serious": &"urgent",
	&"alarmed": &"urgent",
	&"determined": &"urgent",
	&"defiant": &"urgent",

	&"warm": &"warm",
	&"encouraging": &"warm",
	&"friendly": &"warm",
	&"hopeful": &"warm",
	&"relieved": &"warm",
	&"kind": &"warm",
	&"gentle": &"warm",
	&"wry": &"warm",

	&"guilty": &"guilty",
	&"remorseful": &"guilty",
	&"sad": &"guilty",
	&"confessional": &"guilty",
	&"somber": &"guilty",
	&"regretful": &"guilty",
	&"apologetic": &"guilty",
	&"grief": &"guilty",

	&"hyped": &"hyped",
	&"excited": &"hyped",
	&"energetic": &"hyped",
	&"manic": &"hyped",
	&"triumphant": &"hyped",
	&"cheerful": &"hyped",
	&"pumped": &"hyped",

	&"menacing": &"menacing",
	&"hostile": &"menacing",
	&"angry": &"menacing",
	&"threatening": &"menacing",
	&"dark": &"menacing",
	&"cold": &"menacing",
	&"ominous": &"menacing",

	&"dying": &"dying",
	&"powerdown": &"dying",
	&"power_down": &"dying",
	&"failing": &"dying",
	&"weak": &"dying",
	&"fading": &"dying",
	&"broken": &"dying",
}

# Unscaled adult reference formant frequencies & Qs for the 16 phoneme classes
const PH_F1_HZ: Array[float] = [
	730.0, 660.0, 530.0, 270.0, 390.0, 570.0, 300.0, 520.0,
	490.0, 280.0, 360.0, 380.0, 1650.0, 320.0, 950.0, 500.0,
]
const PH_F2_HZ: Array[float] = [
	1090.0, 1720.0, 1840.0, 2290.0, 1990.0, 840.0, 870.0, 1190.0,
	1350.0, 1200.0, 1450.0, 1650.0, 3600.0, 1550.0, 2250.0, 1400.0,
]
const PH_F3_HZ: Array[float] = [
	2440.0, 2410.0, 2480.0, 3010.0, 2550.0, 2410.0, 2240.0, 2390.0,
	1690.0, 2500.0, 2680.0, 2750.0, 5200.0, 2550.0, 3600.0, 2500.0,
]
const PH_Q1: Array[float] = [
	6.8, 6.8, 7.0, 7.5, 7.2, 7.0, 7.5, 6.8,
	6.8, 5.8, 6.2, 5.2, 4.2, 5.0, 4.8, 4.0,
]
const PH_Q2: Array[float] = [
	8.8, 9.2, 9.5, 10.8, 9.8, 8.8, 9.0, 8.8,
	8.5, 7.5, 8.0, 7.2, 5.5, 6.8, 6.8, 5.0,
]
const PH_Q3: Array[float] = [
	10.2, 10.2, 10.5, 11.5, 10.8, 10.2, 10.5, 10.0,
	9.2, 9.0, 9.5, 8.8, 6.5, 8.2, 8.0, 6.0,
]
const PH_VOICED: Array[float] = [
	1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00,
	1.00, 0.82, 0.88, 0.56, 0.05, 0.36, 0.04, 0.00,
]
const PH_NOISE: Array[float] = [
	0.03, 0.03, 0.03, 0.04, 0.03, 0.03, 0.03, 0.03,
	0.04, 0.05, 0.05, 0.42, 0.90, 0.54, 0.80, 0.00,
]
const PH_WEIGHT: Array[float] = [
	1.15, 1.12, 1.05, 1.18, 0.92, 1.15, 1.15, 0.95,
	1.08, 0.68, 0.66, 0.62, 0.65, 0.54, 0.54, 0.24,
]

# Quantized melodic pitch lattices for AURELIUS PA modes
const GLADOS_LATTICE_HZ: Array[float] = [146.83, 185.00, 220.00, 246.94, 293.66]
const CHORDAL_LATTICE_HZ: Array[float] = [146.83, 155.56, 174.61, 220.00, 233.08, 293.66]
const BRIGHTSPACE_LEAD_TONES_HZ: Array[float] = [587.33, 739.99, 880.00]

const DIGIT_WORDS: Array[String] = [
	"ZERO", "ONE", "TWO", "THREE", "FOUR",
	"FIVE", "SIX", "SEVEN", "EIGHT", "NINE",
]

static var _wav_cache: Dictionary = {}
static var _wav_lru_keys: Array[String] = []
static var _active_playbacks: Array[Dictionary] = []


# ==============================================================================
# Public Static Contract
# ==============================================================================

static func has_speaker(speaker_id: StringName) -> bool:
	return normalize_speaker_id(speaker_id) != &""


static func get_supported_speakers() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(CANONICAL_SPEAKER_IDS)
	return out


static func get_supported_emotions() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(CANONICAL_EMOTION_IDS)
	return out


static func normalize_speaker_id(speaker_id: StringName) -> StringName:
	var raw_low: String = String(speaker_id).strip_edges().to_lower()
	if raw_low.is_empty():
		return &""

	var direct_key := StringName(raw_low)
	if SPEAKER_ALIASES.has(direct_key):
		return SPEAKER_ALIASES[direct_key] as StringName

	var sanitized: String = _sanitize_token_key(raw_low)
	if not sanitized.is_empty():
		var san_key := StringName(sanitized)
		if SPEAKER_ALIASES.has(san_key):
			return SPEAKER_ALIASES[san_key] as StringName

	# Ordered display-label substring fallback (named non-Aurelius characters before generic act/state tags)
	if raw_low.contains("elena") or raw_low.contains("vance") or raw_low.contains("w9yb"):
		return &"elena"
	if (
		raw_low.contains("torque")
		or raw_low.contains("kowski")
		or raw_low.contains("kowalski")
		or raw_low.contains("marcus")
	):
		return &"torque"
	if raw_low.contains("sable") or raw_low.contains("99.9") or raw_low.contains("chauncey"):
		return &"sable"
	if (
		raw_low.contains("maya")
		or raw_low.contains("boiler_0")
		or raw_low.contains("boiler-0")
		or raw_low.contains("0x00000000")
	):
		return &"maya"
	if raw_low.contains("pete") or raw_low.contains("warden"):
		return &"pete_omega"
	if (
		raw_low.contains("dying")
		or raw_low.contains("ending_a")
		or raw_low.contains("hard_reset")
		or raw_low.contains("powerdown")
	):
		return &"aurelius_dying_tape"
	if (
		raw_low.contains("chordal")
		or raw_low.contains("act2")
		or raw_low.contains("act3")
		or raw_low.contains("multi")
		or raw_low.contains("singularity")
	):
		return &"aurelius_chordal"
	if (
		raw_low.contains("aurelius")
		or raw_low.contains("pal_9000")
		or raw_low.contains("pal-9000")
		or raw_low.contains("glados")
	):
		return &"aurelius_glados"

	return &""


static func normalize_emotion(emotion: StringName) -> StringName:
	var raw_low: String = String(emotion).strip_edges().to_lower()
	if raw_low.is_empty():
		return &"neutral"
	var direct_key := StringName(raw_low)
	if EMOTION_ALIASES.has(direct_key):
		return EMOTION_ALIASES[direct_key] as StringName
	var sanitized: String = _sanitize_token_key(raw_low)
	if not sanitized.is_empty():
		var san_key := StringName(sanitized)
		if EMOTION_ALIASES.has(san_key):
			return EMOTION_ALIASES[san_key] as StringName
	return &"neutral"


static func get_recommended_bus(speaker_id: StringName) -> StringName:
	var canonical: StringName = normalize_speaker_id(speaker_id)
	var use_pa_bus: bool = (
		canonical == &"pete_omega"
		or canonical == &"aurelius_glados"
		or canonical == &"aurelius_chordal"
		or canonical == &"aurelius_dying_tape"
	)
	if use_pa_bus:
		if AudioServer.get_bus_index(BUS_VOICE_AURELIUS) >= 0:
			return BUS_VOICE_AURELIUS
		if AudioServer.get_bus_index(BUS_SFX_WORLD) >= 0:
			return BUS_SFX_WORLD
		return BUS_MASTER

	var advisor_busy: bool = _is_advisor_bus_busy(null)
	if not advisor_busy and AudioServer.get_bus_index(BUS_VOICE_ADVISOR) >= 0:
		return BUS_VOICE_ADVISOR
	if AudioServer.get_bus_index(BUS_SFX_WORLD) >= 0:
		return BUS_SFX_WORLD
	return BUS_MASTER


static func synthesize_pcm_mono(
	speaker_id: StringName,
	text: String,
	duration_sec: float = DEFAULT_DURATION_SEC,
	emotion: StringName = &"neutral"
) -> PackedFloat32Array:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		var silent_count: int = int(round(MIN_DURATION_SEC * SAMPLE_RATE_F))
		var silent := PackedFloat32Array()
		silent.resize(silent_count)
		silent.fill(0.0)
		return silent

	var safe_dur: float = _sanitize_duration_sec(duration_sec)
	var n: int = maxi(256, int(round(safe_dur * SAMPLE_RATE_F)))

	var canonical_spk: StringName = normalize_speaker_id(speaker_id)
	if canonical_spk == &"":
		canonical_spk = &"maya"
	var canonical_emo: StringName = normalize_emotion(emotion)

	return _render_utterance_mono(canonical_spk, trimmed, n, safe_dur, canonical_emo)


static func synthesize_line_wav(
	speaker_id: StringName,
	text: String,
	duration_sec: float = DEFAULT_DURATION_SEC,
	emotion: StringName = &"neutral"
) -> AudioStreamWAV:
	var trimmed: String = text.strip_edges()
	var safe_dur: float = MIN_DURATION_SEC if trimmed.is_empty() else _sanitize_duration_sec(duration_sec)
	safe_dur = clampf(snappedf(safe_dur, 0.01), MIN_DURATION_SEC, MAX_DURATION_SEC)
	var canonical_spk: StringName = normalize_speaker_id(speaker_id)
	if canonical_spk == &"":
		canonical_spk = &"maya"
	var canonical_emo: StringName = normalize_emotion(emotion)

	var cache_key: String = "%s|%s|%.2f|%s" % [
		String(canonical_spk),
		String(canonical_emo),
		safe_dur,
		trimmed,
	]

	if _wav_cache.has(cache_key):
		var cached_var: Variant = _wav_cache[cache_key]
		if is_instance_valid(cached_var) and cached_var is AudioStreamWAV:
			var hit_idx: int = _wav_lru_keys.find(cache_key)
			if hit_idx >= 0 and hit_idx != _wav_lru_keys.size() - 1:
				_wav_lru_keys.remove_at(hit_idx)
				_wav_lru_keys.append(cache_key)
			return cached_var as AudioStreamWAV
		_wav_cache.erase(cache_key)
		var stale_idx: int = _wav_lru_keys.find(cache_key)
		if stale_idx >= 0:
			_wav_lru_keys.remove_at(stale_idx)

	var pcm: PackedFloat32Array = synthesize_pcm_mono(canonical_spk, trimmed, safe_dur, canonical_emo)
	var sample_count: int = pcm.size()
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)
	for i: int in range(sample_count):
		var sc: float = clampf(pcm[i], -1.0, 1.0)
		var s16: int = clampi(int(round(sc * 32767.0)), -32768, 32767)
		bytes.encode_s16(i * 2, s16)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = bytes

	while _wav_lru_keys.size() >= MAX_WAV_CACHE:
		var evict_key: String = _wav_lru_keys[0]
		_wav_lru_keys.remove_at(0)
		_wav_cache.erase(evict_key)

	_wav_cache[cache_key] = wav
	_wav_lru_keys.append(cache_key)
	return wav


static func play_character_line(
	speaker_id: StringName,
	text: String,
	duration_sec: float = DEFAULT_DURATION_SEC,
	volume_db: float = -1.5,
	emotion: StringName = &"neutral",
	tree_or_context: Variant = null
) -> bool:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return false

	var audio_synth: Node = _resolve_audio_synthesizer(tree_or_context)
	if not is_instance_valid(audio_synth):
		return false

	var safe_dur: float = _sanitize_duration_sec(duration_sec)
	var safe_vol_db: float = clampf(volume_db, -40.0, 12.0) if is_finite(volume_db) else -1.5

	var pool_node: Node = null
	var pool_prop: Variant = audio_synth.get("_voice_pool")
	if typeof(pool_prop) == TYPE_OBJECT and is_instance_valid(pool_prop):
		if pool_prop is Node:
			pool_node = pool_prop as Node
	if not is_instance_valid(pool_node):
		pool_node = audio_synth.get_node_or_null("SynthVoicePool")
	if not is_instance_valid(pool_node) or not pool_node.has_method(&"play_2d"):
		return false

	_prune_active_playbacks()

	var wav: AudioStreamWAV = synthesize_line_wav(speaker_id, trimmed, safe_dur, emotion)
	if not is_instance_valid(wav):
		return false

	var bus_name: StringName = _resolve_bus_with_context(speaker_id, tree_or_context)
	var player_var: Variant = pool_node.call(&"play_2d", wav, bus_name, safe_vol_db, 1.0, 5)
	if typeof(player_var) != TYPE_OBJECT or not is_instance_valid(player_var):
		return false
	if not (player_var is AudioStreamPlayer):
		return false

	var player: AudioStreamPlayer = player_var as AudioStreamPlayer
	var now_ms: int = Time.get_ticks_msec()
	while _active_playbacks.size() >= MAX_TRACKED_PLAYBACKS:
		_active_playbacks.remove_at(0)
	_active_playbacks.append({
		"player": player,
		"stream_id": wav.get_instance_id(),
		"until_ms": now_ms + int(round(safe_dur * 1000.0)) + 250,
	})

	if audio_synth.has_method(&"_set_duck_source"):
		audio_synth.call(&"_set_duck_source", DUCK_KEY_CHARACTER_VOICE, -4.5, safe_dur + 0.20, 0.18)

	return true


static func stop_all_character_voices(tree_or_context: Variant = null) -> void:
	var audio_synth: Node = _resolve_audio_synthesizer(tree_or_context)
	var synth_pool_node: Node = null
	if is_instance_valid(audio_synth):
		var pool_prop: Variant = audio_synth.get("_voice_pool")
		if typeof(pool_prop) == TYPE_OBJECT and is_instance_valid(pool_prop):
			if pool_prop is Node:
				synth_pool_node = pool_prop as Node
		if not is_instance_valid(synth_pool_node):
			synth_pool_node = audio_synth.get_node_or_null("SynthVoicePool")

	for rec: Dictionary in _active_playbacks:
		var p_var: Variant = rec.get("player")
		var tracked_id: int = int(rec.get("stream_id", 0))
		if typeof(p_var) == TYPE_OBJECT and is_instance_valid(p_var):
			if p_var is AudioStreamPlayer:
				var asp: AudioStreamPlayer = p_var as AudioStreamPlayer
				var cur_stream: AudioStream = asp.stream
				if is_instance_valid(cur_stream) and cur_stream.get_instance_id() == tracked_id:
					if asp.playing:
						asp.stop()
					asp.stream = null
					var owner_pool: Node = asp.get_parent()
					if not is_instance_valid(owner_pool):
						owner_pool = synth_pool_node
					if is_instance_valid(owner_pool):
						var pool_2d_var: Variant = owner_pool.get("_pool_2d")
						if pool_2d_var is Array:
							var pool_2d_arr: Array = pool_2d_var
							for entry_var: Variant in pool_2d_arr:
								if entry_var is Dictionary:
									var entry_dict: Dictionary = entry_var
									if entry_dict.get("player") == asp:
										entry_dict["logical_active_until_ms"] = 0

	_active_playbacks.clear()
	if is_instance_valid(audio_synth) and audio_synth.has_method(&"_clear_duck_source"):
		audio_synth.call(&"_clear_duck_source", DUCK_KEY_CHARACTER_VOICE, 0.25)


static func clear_cache() -> void:
	_wav_cache.clear()
	_wav_lru_keys.clear()
	_prune_active_playbacks()


static func get_cache_size() -> int:
	return _wav_cache.size()


# ==============================================================================
# Thin Instance Wrappers (Non-Colliding Names on CharacterVoiceSynth.new())
# ==============================================================================

func speak(
	speaker_id: StringName,
	text: String,
	duration_sec: float = DEFAULT_DURATION_SEC,
	volume_db: float = -1.5,
	emotion: StringName = &"neutral",
	tree_or_context: Variant = null
) -> bool:
	return play_character_line(
		speaker_id, text, duration_sec, volume_db, emotion, tree_or_context
	)


func build_wav(
	speaker_id: StringName,
	text: String,
	duration_sec: float = DEFAULT_DURATION_SEC,
	emotion: StringName = &"neutral"
) -> AudioStreamWAV:
	return synthesize_line_wav(speaker_id, text, duration_sec, emotion)


func build_pcm_mono(
	speaker_id: StringName,
	text: String,
	duration_sec: float = DEFAULT_DURATION_SEC,
	emotion: StringName = &"neutral"
) -> PackedFloat32Array:
	return synthesize_pcm_mono(speaker_id, text, duration_sec, emotion)


func stop_voices(tree_or_context: Variant = null) -> void:
	stop_all_character_voices(tree_or_context)


# ==============================================================================
# SceneTree & Advisor Bus Helpers (Strict B36 Guard Hygiene)
# ==============================================================================

static func _resolve_scene_tree(tree_or_context: Variant = null) -> SceneTree:
	if typeof(tree_or_context) == TYPE_OBJECT and is_instance_valid(tree_or_context):
		if tree_or_context is SceneTree:
			return tree_or_context as SceneTree
		if tree_or_context is Node:
			var ctx_node: Node = tree_or_context as Node
			if ctx_node.is_inside_tree():
				return ctx_node.get_tree()
	var ml: MainLoop = Engine.get_main_loop()
	if is_instance_valid(ml) and ml is SceneTree:
		return ml as SceneTree
	return null


static func _resolve_audio_synthesizer(tree_or_context: Variant = null) -> Node:
	if typeof(tree_or_context) == TYPE_OBJECT and is_instance_valid(tree_or_context) and tree_or_context is Node:
		var ctx_node: Node = tree_or_context as Node
		if ctx_node.get("_voice_pool") != null or is_instance_valid(ctx_node.get_node_or_null("SynthVoicePool")):
			return ctx_node
		var child_synth: Node = ctx_node.get_node_or_null("AudioSynthesizer")
		if is_instance_valid(child_synth):
			return child_synth
		if ctx_node.is_inside_tree():
			var abs_synth: Node = ctx_node.get_node_or_null("/root/AudioSynthesizer")
			if is_instance_valid(abs_synth):
				return abs_synth
	var tree: SceneTree = _resolve_scene_tree(tree_or_context)
	if is_instance_valid(tree):
		var root: Window = tree.root
		if is_instance_valid(root):
			var root_synth: Node = root.get_node_or_null("AudioSynthesizer")
			if is_instance_valid(root_synth):
				return root_synth
	return null


static func _is_advisor_bus_busy(tree_or_context: Variant = null) -> bool:
	var audio_synth: Node = _resolve_audio_synthesizer(tree_or_context)
	if is_instance_valid(audio_synth) and audio_synth.has_method(&"is_advisor_voice_playing"):
		if bool(audio_synth.call(&"is_advisor_voice_playing")):
			return true
	var tree: SceneTree = _resolve_scene_tree(tree_or_context)
	if not is_instance_valid(tree):
		return false
	var root: Window = tree.root
	if not is_instance_valid(root):
		return false
	var witt: Node = root.get_node_or_null("ProfessorWittAdvisor")
	if is_instance_valid(witt) and witt.has_method(&"is_cue_active"):
		if bool(witt.call(&"is_cue_active")):
			return true
	return false


static func _resolve_bus_with_context(speaker_id: StringName, tree_or_context: Variant = null) -> StringName:
	var canonical: StringName = normalize_speaker_id(speaker_id)
	var use_pa_bus: bool = (
		canonical == &"pete_omega"
		or canonical == &"aurelius_glados"
		or canonical == &"aurelius_chordal"
		or canonical == &"aurelius_dying_tape"
	)
	if use_pa_bus:
		if AudioServer.get_bus_index(BUS_VOICE_AURELIUS) >= 0:
			return BUS_VOICE_AURELIUS
		if AudioServer.get_bus_index(BUS_SFX_WORLD) >= 0:
			return BUS_SFX_WORLD
		return BUS_MASTER

	if not _is_advisor_bus_busy(tree_or_context) and AudioServer.get_bus_index(BUS_VOICE_ADVISOR) >= 0:
		return BUS_VOICE_ADVISOR
	if AudioServer.get_bus_index(BUS_SFX_WORLD) >= 0:
		return BUS_SFX_WORLD
	return BUS_MASTER


static func _prune_active_playbacks() -> void:
	if _active_playbacks.is_empty():
		return
	var now_ms: int = Time.get_ticks_msec()
	var kept: Array[Dictionary] = []
	for rec: Dictionary in _active_playbacks:
		var until_ms: int = int(rec.get("until_ms", 0))
		var p_var: Variant = rec.get("player")
		var tracked_id: int = int(rec.get("stream_id", 0))
		if now_ms < until_ms and typeof(p_var) == TYPE_OBJECT and is_instance_valid(p_var):
			if p_var is AudioStreamPlayer:
				var asp: AudioStreamPlayer = p_var as AudioStreamPlayer
				var cur_stream: AudioStream = asp.stream
				if is_instance_valid(cur_stream) and cur_stream.get_instance_id() == tracked_id:
					kept.append(rec)
	_active_playbacks = kept


static func _sanitize_duration_sec(duration_sec: float) -> float:
	if not is_finite(duration_sec):
		return DEFAULT_DURATION_SEC
	return clampf(duration_sec, MIN_DURATION_SEC, MAX_DURATION_SEC)


static func _sanitize_token_key(raw_low: String) -> String:
	var out: String = raw_low
	out = out.replace(".", "_")
	out = out.replace("\"", "_")
	out = out.replace("'", "_")
	out = out.replace("·", "_")
	out = out.replace("-", "_")
	out = out.replace("(", "_")
	out = out.replace(")", "_")
	out = out.replace("[", "_")
	out = out.replace("]", "_")
	out = out.replace(":", "_")
	out = out.replace(" ", "_")
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_prefix("_").trim_suffix("_")


# ==============================================================================
# Grapheme-to-Phoneme (G2P) & Clause Prosody Engine
# ==============================================================================

static func _preprocess_text(raw_text: String) -> String:
	var clipped: String = raw_text.strip_edges().left(MAX_TEXT_CHARS).to_upper()
	clipped = clipped.replace("...", "\u2026")
	clipped = clipped.replace("--", "\u2014")
	clipped = clipped.replace("—", "\u2014")
	clipped = clipped.replace("0X00000000", "ZERO X ZERO")

	# Strip long stage directions in brackets while keeping short key hints like [E] or [K]
	var unbracketed: String = ""
	var idx: int = 0
	var clen: int = clipped.length()
	while idx < clen:
		var ch: String = clipped.substr(idx, 1)
		if ch == "[":
			var close_idx: int = clipped.find("]", idx + 1)
			if close_idx > idx:
				var inner_len: int = close_idx - idx - 1
				if inner_len > 0 and inner_len <= 4:
					unbracketed += " " + clipped.substr(idx + 1, inner_len) + " "
				else:
					unbracketed += " "
				idx = close_idx + 1
				continue
		unbracketed += ch
		idx += 1

	# Expand decimal points between digits and up to 12 standalone digits into words
	var out: String = ""
	var ulen: int = unbracketed.length()
	var digit_expansions: int = 0
	for j: int in range(ulen):
		var c_code: int = unbracketed.unicode_at(j)
		if c_code >= 48 and c_code <= 57:
			if digit_expansions < 12:
				out += " " + DIGIT_WORDS[c_code - 48] + " "
				digit_expansions += 1
		elif c_code == 46 and j > 0 and j + 1 < ulen:
			var prev_c: int = unbracketed.unicode_at(j - 1)
			var next_c: int = unbracketed.unicode_at(j + 1)
			if prev_c >= 48 and prev_c <= 57 and next_c >= 48 and next_c <= 57:
				out += " POINT "
			else:
				out += "."
		else:
			out += unbracketed.substr(j, 1)

	return out


static func _append_word_phonemes(
	word: String,
	word_hash: int,
	tok_ph: PackedInt32Array,
	tok_weight: PackedFloat32Array,
	tok_f0_mult: PackedFloat32Array,
	tok_stress: PackedFloat32Array
) -> void:
	var wlen: int = word.length()
	if wlen == 0:
		return

	var start_tok_count: int = tok_ph.size()
	var vowel_positions: Array[int] = []
	var i: int = 0

	while i < wlen:
		var c1: String = word.substr(i, 1)
		var c2: String = word.substr(i, 2) if i + 1 < wlen else ""

		# Priority digraph scan
		if c2 == "EE" or c2 == "EA" or c2 == "IE":
			vowel_positions.append(tok_ph.size())
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_IY, PH_WEIGHT[PH_IY])
			i += 2
			continue
		if c2 == "OO" or c2 == "OU" or c2 == "EW":
			vowel_positions.append(tok_ph.size())
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_UW, PH_WEIGHT[PH_UW])
			i += 2
			continue
		if c2 == "OI" or c2 == "OY":
			vowel_positions.append(tok_ph.size())
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_AO, 0.72)
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_IY, 0.62)
			i += 2
			continue
		if c2 == "AY" or c2 == "AI" or c2 == "EY":
			vowel_positions.append(tok_ph.size())
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_EH, 0.68)
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_IY, 0.60)
			i += 2
			continue
		if c2 == "OW":
			vowel_positions.append(tok_ph.size())
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_AA, 0.68)
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_UW, 0.60)
			i += 2
			continue
		if c2 == "ER" or c2 == "IR" or c2 == "UR":
			vowel_positions.append(tok_ph.size())
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_ER, PH_WEIGHT[PH_ER])
			i += 2
			continue
		if c2 == "AR":
			vowel_positions.append(tok_ph.size())
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_AA, 0.72)
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_ER, 0.56)
			i += 2
			continue
		if c2 == "OR":
			vowel_positions.append(tok_ph.size())
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_AO, 0.72)
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_ER, 0.56)
			i += 2
			continue
		if c2 == "NG":
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_NASAL, PH_WEIGHT[PH_NASAL])
			i += 2
			continue
		if c2 == "SH" or c2 == "TH" or c2 == "PH":
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_UFRIC, PH_WEIGHT[PH_UFRIC])
			i += 2
			continue
		if c2 == "CH" or c2 == "CK":
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_USTOP, PH_WEIGHT[PH_USTOP])
			i += 2
			continue
		if c2 == "QU":
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_USTOP, 0.46)
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_UW, 0.56)
			i += 2
			continue

		# Collapse geminate double consonants (BELL, WATT, BOSS, PASS)
		if c2.length() == 2 and c1 == word.substr(i + 1, 1):
			if c1 != "A" and c1 != "E" and c1 != "I" and c1 != "O" and c1 != "U":
				i += 1
				continue

		# Single-letter fallback
		match c1:
			"A":
				var next_ch: String = word.substr(i + 1, 1) if i + 1 < wlen else ""
				var ph_a: int = PH_AA if (next_ch == "L" or next_ch == "W") else PH_AE
				vowel_positions.append(tok_ph.size())
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, ph_a, PH_WEIGHT[ph_a])
			"E":
				# Silent word-final 'E' when an earlier vowel was already emitted
				if i == wlen - 1 and wlen >= 3 and not vowel_positions.is_empty():
					pass
				else:
					vowel_positions.append(tok_ph.size())
					_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_EH, PH_WEIGHT[PH_EH])
			"I":
				vowel_positions.append(tok_ph.size())
				if wlen == 1:
					_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_AA, 0.66)
					_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_IY, 0.62)
				else:
					_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_IH, PH_WEIGHT[PH_IH])
			"O":
				vowel_positions.append(tok_ph.size())
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_AO, PH_WEIGHT[PH_AO])
			"U":
				vowel_positions.append(tok_ph.size())
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_UH, PH_WEIGHT[PH_UH])
			"Y":
				if i == wlen - 1 and vowel_positions.is_empty():
					vowel_positions.append(tok_ph.size())
					_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_IY, PH_WEIGHT[PH_IY])
				elif i > 0 and i == wlen - 1:
					vowel_positions.append(tok_ph.size())
					_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_IY, 0.88)
				else:
					_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_LIQUID, PH_WEIGHT[PH_LIQUID])
			"W":
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_UW, 0.62)
			"R":
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_ER, 0.72)
			"L":
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_LIQUID, PH_WEIGHT[PH_LIQUID])
			"M", "N":
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_NASAL, PH_WEIGHT[PH_NASAL])
			"V", "Z", "J":
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_VFRIC, PH_WEIGHT[PH_VFRIC])
			"S", "F", "H":
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_UFRIC, PH_WEIGHT[PH_UFRIC])
			"X":
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_USTOP, 0.40)
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_UFRIC, 0.48)
			"B", "D", "G":
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_VSTOP, PH_WEIGHT[PH_VSTOP])
			"P", "T", "K", "C", "Q":
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_USTOP, PH_WEIGHT[PH_USTOP])
			_:
				pass
		i += 1

	# Ensure vowelless abbreviations (e.g. "MHZ", "FM", "DR") include an articulated vowel nucleus
	if vowel_positions.is_empty() and tok_ph.size() > start_tok_count:
		vowel_positions.append(tok_ph.size())
		_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_EH, 0.85)

	# Assign primary lexical stress to one vowel nucleus in content words
	var vcount: int = vowel_positions.size()
	if vcount > 0:
		var stressed_slot: int = 0
		if vcount >= 3 and (word_hash & 3) == 1:
			stressed_slot = 1
		for vi: int in range(vcount):
			var tidx: int = vowel_positions[vi]
			var v_mult: float = 0.985
			var v_stress: float = 0.92
			if vi == stressed_slot and (wlen >= 3 or vcount >= 2):
				v_stress = 1.14
				v_mult = 1.045
			tok_stress[tidx] = v_stress
			tok_f0_mult[tidx] = v_mult
			# Propagate syllable pitch target to adjacent consonants in this syllable cluster
			var seg_from: int = start_tok_count if vi == 0 else (vowel_positions[vi - 1] + 1)
			var seg_to: int = tok_ph.size() if vi == vcount - 1 else vowel_positions[vi]
			for ci: int in range(seg_from, seg_to):
				tok_f0_mult[ci] = v_mult


static func _push_token(
	tok_ph: PackedInt32Array,
	tok_weight: PackedFloat32Array,
	tok_f0_mult: PackedFloat32Array,
	tok_stress: PackedFloat32Array,
	ph: int,
	weight: float
) -> void:
	tok_ph.append(ph)
	tok_weight.append(weight)
	tok_f0_mult.append(1.0)
	tok_stress.append(1.0)


static func _apply_clause_contour(
	clause_start: int,
	clause_end: int,
	clause_type: int,
	excursion_scale: float,
	tok_ph: PackedInt32Array,
	tok_f0_mult: PackedFloat32Array,
	tok_stress: PackedFloat32Array
) -> void:
	if clause_end <= clause_start:
		return
	var voiced_indices: Array[int] = []
	for idx: int in range(clause_start, clause_end):
		if tok_ph[idx] != PH_PAUSE:
			voiced_indices.append(idx)
	var vnum: int = voiced_indices.size()
	if vnum == 0:
		return

	var exc: float = clampf(excursion_scale, 0.35, 2.2)

	match clause_type:
		CLAUSE_QUESTION:
			for k: int in range(vnum):
				var t_idx: int = voiced_indices[k]
				var u: float = float(k) / float(maxi(1, vnum - 1))
				var base_curve: float = 1.0 - 0.04 * u
				var tail_pos: int = k - maxi(0, vnum - 4)
				if tail_pos >= 0:
					var rise_steps: int = mini(4, vnum)
					var ru: float = float(tail_pos + 1) / float(maxi(1, rise_steps))
					base_curve += (0.06 + 0.21 * ru * ru) * exc
				tok_f0_mult[t_idx] *= clampf(base_curve, 0.78, 1.42)
		CLAUSE_EXCLAM:
			for k: int in range(vnum):
				var t_idx: int = voiced_indices[k]
				var u: float = float(k) / float(maxi(1, vnum - 1))
				var arch: float = 1.0 + (0.14 * sin(PI * clampf(u * 1.15, 0.0, 1.0)) - 0.05 * u) * exc
				tok_f0_mult[t_idx] *= clampf(arch, 0.80, 1.40)
				if tok_stress[t_idx] > 1.0:
					tok_stress[t_idx] *= 1.10
					tok_f0_mult[t_idx] *= (1.0 + 0.05 * exc)
		CLAUSE_CONT:
			for k: int in range(vnum):
				var t_idx: int = voiced_indices[k]
				var u: float = float(k) / float(maxi(1, vnum - 1))
				var cont_curve: float = 1.0 + (0.02 - 0.05 * u) * exc
				if k >= vnum - 2:
					cont_curve += 0.055 * exc
				tok_f0_mult[t_idx] *= clampf(cont_curve, 0.82, 1.30)
		CLAUSE_TRAIL:
			for k: int in range(vnum):
				var t_idx: int = voiced_indices[k]
				var u: float = float(k) / float(maxi(1, vnum - 1))
				var sag: float = 1.0 - (0.11 * u * u) * exc
				tok_f0_mult[t_idx] *= clampf(sag, 0.76, 1.15)
		_:
			for k: int in range(vnum):
				var t_idx: int = voiced_indices[k]
				var u: float = float(k) / float(maxi(1, vnum - 1))
				var decl: float = 1.0 + (0.035 - 0.115 * u) * exc
				if k == vnum - 1:
					decl -= 0.035 * exc
				tok_f0_mult[t_idx] *= clampf(decl, 0.78, 1.25)


static func _build_prosody_plan(
	raw_text: String,
	total_samples: int,
	excursion_scale: float,
	tok_ph: PackedInt32Array,
	tok_u0: PackedFloat32Array,
	tok_u1: PackedFloat32Array,
	tok_f0_mult: PackedFloat32Array,
	tok_stress: PackedFloat32Array,
	emo_rate_mult: float = 1.0
) -> void:
	var norm_text: String = _preprocess_text(raw_text)
	var tok_weight := PackedFloat32Array()
	var safe_rate: float = clampf(emo_rate_mult, 0.55, 1.60)
	var pause_scale: float = clampf(1.0 / (safe_rate * safe_rate), 0.58, 1.45)

	var cur_word: String = ""
	var clause_start: int = 0
	var last_terminal_clause: int = CLAUSE_DECL
	var saw_question: bool = raw_text.contains("?")
	var saw_exclam: bool = raw_text.contains("!")

	var tlen: int = norm_text.length()
	for i: int in range(tlen):
		var ch: String = norm_text.substr(i, 1)
		var code: int = norm_text.unicode_at(i)
		var is_alpha: bool = (code >= 65 and code <= 90)
		if is_alpha:
			cur_word += ch
			continue
		if ch == "'" and not cur_word.is_empty() and i + 1 < tlen:
			var next_code: int = norm_text.unicode_at(i + 1)
			if next_code >= 65 and next_code <= 90:
				continue

		if not cur_word.is_empty():
			_append_word_phonemes(
				cur_word, absi(hash(cur_word)), tok_ph, tok_weight, tok_f0_mult, tok_stress
			)
			cur_word = ""

		var pause_w: float = 0.0
		var is_clause_break: bool = false
		var ctype: int = CLAUSE_DECL

		if ch == " " or ch == "\t" or ch == "\n" or ch == "\r":
			pause_w = 0.24
		elif ch == ",":
			pause_w = 0.88
			is_clause_break = true
			ctype = CLAUSE_CONT
		elif ch == ";" or ch == ":":
			pause_w = 1.15
			is_clause_break = true
			ctype = CLAUSE_DECL
		elif ch == "\u2014":
			pause_w = 1.08
			is_clause_break = true
			ctype = CLAUSE_CONT
		elif ch == ".":
			pause_w = 1.50
			is_clause_break = true
			ctype = CLAUSE_DECL
		elif ch == "?":
			pause_w = 1.45
			is_clause_break = true
			ctype = CLAUSE_QUESTION
		elif ch == "!":
			pause_w = 1.40
			is_clause_break = true
			ctype = CLAUSE_EXCLAM
		elif ch == "\u2026":
			pause_w = 1.85
			is_clause_break = true
			ctype = CLAUSE_TRAIL

		if pause_w > 0.0:
			pause_w *= pause_scale

		if is_clause_break:
			last_terminal_clause = ctype
			_apply_clause_contour(
				clause_start, tok_ph.size(), ctype, excursion_scale,
				tok_ph, tok_f0_mult, tok_stress
			)
			if not tok_ph.is_empty() and tok_ph[tok_ph.size() - 1] == PH_PAUSE:
				tok_weight[tok_weight.size() - 1] = maxf(tok_weight[tok_weight.size() - 1], pause_w)
			elif not tok_ph.is_empty():
				_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_PAUSE, pause_w)
			clause_start = tok_ph.size()
		elif pause_w > 0.0 and not tok_ph.is_empty() and tok_ph[tok_ph.size() - 1] != PH_PAUSE:
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_PAUSE, pause_w)

	if not cur_word.is_empty():
		_append_word_phonemes(
			cur_word, absi(hash(cur_word)), tok_ph, tok_weight, tok_f0_mult, tok_stress
		)

	if clause_start < tok_ph.size():
		_apply_clause_contour(
			clause_start, tok_ph.size(), CLAUSE_DECL, excursion_scale,
			tok_ph, tok_f0_mult, tok_stress
		)

	# Strip leading and trailing PH_PAUSE tokens so boundaries never waste speech budget
	while not tok_ph.is_empty() and tok_ph[0] == PH_PAUSE:
		tok_ph.remove_at(0)
		tok_weight.remove_at(0)
		tok_f0_mult.remove_at(0)
		tok_stress.remove_at(0)
	while not tok_ph.is_empty() and tok_ph[tok_ph.size() - 1] == PH_PAUSE:
		var last_i: int = tok_ph.size() - 1
		tok_ph.remove_at(last_i)
		tok_weight.remove_at(last_i)
		tok_f0_mult.remove_at(last_i)
		tok_stress.remove_at(last_i)

	# Guarantee vocalized syllables even on punctuation-only inputs like "..." or "?"
	var has_voiced_nucleus: bool = false
	for k: int in range(tok_ph.size()):
		if PH_VOICED[tok_ph[k]] >= 0.75:
			has_voiced_nucleus = true
			break

	if not has_voiced_nucleus:
		if tok_ph.is_empty():
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_UH, 1.0)
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_EH, 1.0)
		else:
			_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, PH_UH, 1.0)
		var fallback_clause: int = last_terminal_clause
		if saw_question:
			fallback_clause = CLAUSE_QUESTION
		elif saw_exclam:
			fallback_clause = CLAUSE_EXCLAM
		_apply_clause_contour(
			0, tok_ph.size(), fallback_clause, excursion_scale,
			tok_ph, tok_f0_mult, tok_stress
		)

	# If a single tiny word is stretched over a long duration (> 1.8 s), split into a natural
	# two-pulse syllable glide so single-letter inputs like "A" never drone flatly
	if tok_ph.size() == 1 and total_samples > 79380:
		var single_ph: int = tok_ph[0]
		var single_f0: float = tok_f0_mult[0]
		tok_weight[0] = 0.62
		_push_token(tok_ph, tok_weight, tok_f0_mult, tok_stress, single_ph, 0.48)
		tok_f0_mult[1] = single_f0 * 0.96
		tok_stress[1] = 0.90

	# Scale vowel sustain relative to consonants on slower emotional pacing
	if safe_rate < 0.999:
		var vowel_w_scale: float = clampf(pow(1.0 / safe_rate, 0.70), 1.0, 1.24)
		for k: int in range(tok_ph.size()):
			if tok_ph[k] <= PH_ER:
				tok_weight[k] *= vowel_w_scale

	# Enforce pause budget cap (<= 24% on neutral, adaptive on slow/fast pacing, <= 12% on ultra-short clips)
	var total_w: float = 0.0
	var pause_sum: float = 0.0
	var tcount: int = tok_ph.size()
	for k: int in range(tcount):
		total_w += tok_weight[k]
		if tok_ph[k] == PH_PAUSE:
			pause_sum += tok_weight[k]

	var max_pause_frac: float = 0.12
	if total_samples >= 22050:
		if is_equal_approx(safe_rate, 1.0):
			max_pause_frac = 0.24
		else:
			max_pause_frac = clampf(0.24 * clampf(1.0 / safe_rate, 0.72, 1.30), 0.17, 0.31)
	var non_pause_w: float = maxf(0.001, total_w - pause_sum)
	var max_allowed_pause: float = non_pause_w * (max_pause_frac / (1.0 - max_pause_frac))
	if pause_sum > max_allowed_pause and pause_sum > 0.0:
		var p_scale: float = max_allowed_pause / pause_sum
		total_w = 0.0
		for k: int in range(tcount):
			if tok_ph[k] == PH_PAUSE:
				tok_weight[k] *= p_scale
			total_w += tok_weight[k]

	# Populate normalized [u0, u1] timeline intervals
	tok_u0.resize(tcount)
	tok_u1.resize(tcount)
	var inv_total_w: float = 1.0 / maxf(0.0001, total_w)
	var accum: float = 0.0
	for k: int in range(tcount):
		tok_u0[k] = accum
		accum += tok_weight[k] * inv_total_w
		tok_u1[k] = 1.0 if k == tcount - 1 else minf(1.0, accum)

	# Accelerated emotion timeline compression (urgent/hyped finish articulating earlier + trailing breath pause)
	if safe_rate > 1.0 and total_samples >= 22050 and tcount > 0:
		var speech_end_u: float = clampf(1.0 / safe_rate, 0.78, 1.0)
		if speech_end_u < 0.999:
			for k: int in range(tcount):
				tok_u0[k] *= speech_end_u
				tok_u1[k] = speech_end_u if k == tcount - 1 else minf(speech_end_u, tok_u1[k] * speech_end_u)
			tok_ph.append(PH_PAUSE)
			tok_u0.append(speech_end_u)
			tok_u1.append(1.0)
			tok_f0_mult.append(tok_f0_mult[tcount - 1])
			tok_stress.append(0.0)


# ==============================================================================
# Core 44.1 kHz Mono Procedural Formant & Channel DSP Engine
# ==============================================================================

static func _render_utterance_mono(
	canonical_spk: StringName,
	trimmed_text: String,
	n: int,
	safe_dur: float,
	canonical_emo: StringName
) -> PackedFloat32Array:
	# 1. Resolve integer speaker code & speaker acoustic parameters
	var spk_code: int = SPK_MAYA
	var f0_base: float = 188.0
	var f0_min: float = 172.0
	var f0_max: float = 216.0
	var formant_scale: float = 1.12
	var q_scale: float = 0.96
	var f0_excursion: float = 0.08
	var pitch_slew: float = 0.22
	var formant_slew: float = 0.32
	var vib_rate_hz: float = 4.8
	var vib_depth: float = 0.004
	var breath_base: float = 0.028
	var hpf_fc: float = 80.0
	var hpf_q: float = 0.71
	var lpf_fc: float = 7500.0
	var lpf_q: float = 0.74
	var voicing_body_mix: float = 0.24
	var preamp_drive: float = 1.18
	var speaker_target_rms: float = 0.168

	match canonical_spk:
		&"elena":
			spk_code = SPK_ELENA
			f0_base = 214.0
			f0_min = 192.0
			f0_max = 242.0
			formant_scale = 1.16
			q_scale = 0.95
			f0_excursion = 0.11
			pitch_slew = 0.24
			formant_slew = 0.34
			vib_rate_hz = 5.4
			vib_depth = 0.015
			breath_base = 0.060
			hpf_fc = 300.0
			hpf_q = 0.78
			lpf_fc = 3400.0
			lpf_q = 0.82
			voicing_body_mix = 0.22
			preamp_drive = 1.52
			speaker_target_rms = 0.175
		&"torque":
			spk_code = SPK_TORQUE
			f0_base = 115.0
			f0_min = 98.0
			f0_max = 136.0
			formant_scale = 0.87
			q_scale = 0.92
			f0_excursion = 0.12
			pitch_slew = 0.22
			formant_slew = 0.30
			vib_rate_hz = 4.6
			vib_depth = 0.007
			breath_base = 0.030
			hpf_fc = 350.0
			hpf_q = 0.85
			lpf_fc = 3100.0
			lpf_q = 0.90
			voicing_body_mix = 0.32
			preamp_drive = 2.25
			speaker_target_rms = 0.192
		&"sable":
			spk_code = SPK_SABLE
			f0_base = 254.0
			f0_min = 216.0
			f0_max = 288.0
			formant_scale = 1.21
			q_scale = 1.04
			f0_excursion = 0.19
			pitch_slew = 0.32
			formant_slew = 0.38
			vib_rate_hz = 5.8
			vib_depth = 0.012
			breath_base = 0.034
			hpf_fc = 95.0
			hpf_q = 0.72
			lpf_fc = 11500.0
			lpf_q = 0.75
			voicing_body_mix = 0.22
			preamp_drive = 1.35
			speaker_target_rms = 0.184
		&"maya":
			spk_code = SPK_MAYA
			f0_base = 188.0
			f0_min = 174.0
			f0_max = 212.0
			formant_scale = 1.12
			q_scale = 0.96
			f0_excursion = 0.075
			pitch_slew = 0.20
			formant_slew = 0.32
			vib_rate_hz = 4.8
			vib_depth = 0.004
			breath_base = 0.025
			hpf_fc = 80.0
			hpf_q = 0.71
			lpf_fc = 7500.0
			lpf_q = 0.74
			voicing_body_mix = 0.27
			preamp_drive = 1.18
			speaker_target_rms = 0.168
		&"pete_omega":
			spk_code = SPK_PETE_OMEGA
			f0_base = 62.0
			f0_min = 52.0
			f0_max = 74.0
			formant_scale = 0.76
			q_scale = 0.88
			f0_excursion = 0.08
			pitch_slew = 0.18
			formant_slew = 0.26
			vib_rate_hz = 3.2
			vib_depth = 0.008
			breath_base = 0.042
			hpf_fc = 210.0
			hpf_q = 0.85
			lpf_fc = 2850.0
			lpf_q = 0.95
			voicing_body_mix = 0.50
			preamp_drive = 2.85
			speaker_target_rms = 0.205
		&"aurelius_glados":
			spk_code = SPK_AURELIUS_GLADOS
			f0_base = 220.0
			f0_min = 140.0
			f0_max = 320.0
			formant_scale = 1.18
			q_scale = 1.28
			f0_excursion = 0.16
			pitch_slew = 1.0
			formant_slew = 0.48
			vib_rate_hz = 0.0
			vib_depth = 0.0
			breath_base = 0.014
			hpf_fc = 185.0
			hpf_q = 0.74
			lpf_fc = 9800.0
			lpf_q = 0.76
			voicing_body_mix = 0.28
			preamp_drive = 1.44
			speaker_target_rms = 0.176
		&"aurelius_chordal":
			spk_code = SPK_AURELIUS_CHORDAL
			f0_base = 174.61
			f0_min = 135.0
			f0_max = 310.0
			formant_scale = 1.18
			q_scale = 1.24
			f0_excursion = 0.15
			pitch_slew = 1.0
			formant_slew = 0.46
			vib_rate_hz = 0.0
			vib_depth = 0.0
			breath_base = 0.016
			hpf_fc = 95.0
			hpf_q = 0.72
			lpf_fc = 4800.0
			lpf_q = 0.76
			voicing_body_mix = 0.36
			preamp_drive = 1.46
			speaker_target_rms = 0.184
		&"aurelius_dying_tape":
			spk_code = SPK_AURELIUS_DYING_TAPE
			f0_base = 155.0
			f0_min = 38.0
			f0_max = 175.0
			formant_scale = 1.14
			q_scale = 1.02
			f0_excursion = 0.06
			pitch_slew = 0.24
			formant_slew = 0.24
			vib_rate_hz = 4.5
			vib_depth = 0.018
			breath_base = 0.048
			hpf_fc = 75.0
			hpf_q = 0.71
			lpf_fc = 3200.0
			lpf_q = 0.82
			voicing_body_mix = 0.42
			preamp_drive = 1.52
			speaker_target_rms = 0.162

	# 2. Resolve emotion modifiers
	var emo_f0_mult: float = 1.0
	var emo_exc_mult: float = 1.0
	var emo_vib_rate_mult: float = 1.0
	var emo_vib_depth_add: float = 0.0
	var emo_breath_add: float = 0.0
	var emo_env_sharpness: float = 1.0
	var emo_drive_mult: float = 1.0
	var emo_formant_mult: float = 1.0
	var emo_rms_mult: float = 1.0
	var emo_rate_mult: float = 1.00
	var is_dying_emotion: bool = false

	match canonical_emo:
		&"neutral":
			emo_rate_mult = 1.00
		&"urgent":
			emo_f0_mult = 1.085
			emo_exc_mult = 1.28
			emo_vib_rate_mult = 1.22
			emo_vib_depth_add = 0.005
			emo_breath_add = 0.038
			emo_env_sharpness = 1.32
			emo_drive_mult = 1.14
			emo_formant_mult = 1.025
			emo_rms_mult = 1.06
			emo_rate_mult = 1.18
		&"warm":
			emo_f0_mult = 0.975
			emo_exc_mult = 1.12
			emo_vib_rate_mult = 0.95
			emo_vib_depth_add = 0.004
			emo_breath_add = 0.042
			emo_env_sharpness = 0.82
			emo_drive_mult = 0.88
			emo_formant_mult = 0.985
			emo_rms_mult = 0.97
			emo_rate_mult = 0.94
		&"guilty":
			emo_f0_mult = 0.930
			emo_exc_mult = 0.68
			emo_vib_rate_mult = 1.15
			emo_vib_depth_add = 0.011
			emo_breath_add = 0.095
			emo_env_sharpness = 0.76
			emo_drive_mult = 0.86
			emo_formant_mult = 0.965
			emo_rms_mult = 0.91
			emo_rate_mult = 0.86
		&"hyped":
			emo_f0_mult = 1.140
			emo_exc_mult = 1.52
			emo_vib_rate_mult = 1.18
			emo_vib_depth_add = 0.006
			emo_breath_add = 0.020
			emo_env_sharpness = 1.40
			emo_drive_mult = 1.18
			emo_formant_mult = 1.040
			emo_rms_mult = 1.08
			emo_rate_mult = 1.24
		&"menacing":
			emo_f0_mult = 0.875
			emo_exc_mult = 0.78
			emo_vib_rate_mult = 0.78
			emo_vib_depth_add = 0.003
			emo_breath_add = 0.030
			emo_env_sharpness = 1.26
			emo_drive_mult = 1.34
			emo_formant_mult = 0.940
			emo_rms_mult = 1.08
			emo_rate_mult = 0.88
		&"dying":
			emo_f0_mult = 0.840
			emo_exc_mult = 0.55
			emo_vib_rate_mult = 0.58
			emo_vib_depth_add = 0.032
			emo_breath_add = 0.125
			emo_env_sharpness = 0.68
			emo_drive_mult = 1.08
			emo_formant_mult = 0.900
			emo_rms_mult = 0.90
			emo_rate_mult = 0.76
			is_dying_emotion = true

	var emo_droop_scale: float = 1.0
	if canonical_emo != &"neutral" and canonical_emo != &"dying":
		emo_droop_scale = lerpf(1.0, emo_f0_mult, 0.75)

	# 3. Build prosody & phoneme timeline + syllable grouping index
	var tok_ph := PackedInt32Array()
	var tok_u0 := PackedFloat32Array()
	var tok_u1 := PackedFloat32Array()
	var tok_f0_mult := PackedFloat32Array()
	var tok_stress := PackedFloat32Array()
	_build_prosody_plan(
		trimmed_text, n, (f0_excursion / 0.11) * emo_exc_mult,
		tok_ph, tok_u0, tok_u1, tok_f0_mult, tok_stress, emo_rate_mult
	)
	var num_tokens: int = tok_ph.size()
	var tok_syll_id := PackedInt32Array()
	tok_syll_id.resize(num_tokens)
	var cur_syll: int = 0
	var seen_vowel_in_syll: bool = false
	for si: int in range(num_tokens):
		var sph: int = tok_ph[si]
		if sph == PH_PAUSE:
			if seen_vowel_in_syll:
				cur_syll += 1
				seen_vowel_in_syll = false
			tok_syll_id[si] = cur_syll
		elif sph <= PH_ER:
			if seen_vowel_in_syll:
				cur_syll += 1
			seen_vowel_in_syll = true
			tok_syll_id[si] = cur_syll
		else:
			tok_syll_id[si] = cur_syll

	var text_hash: int = absi(hash(trimmed_text))
	var rng: int = ((text_hash ^ (spk_code * 2654435761)) & 0x3fffffff) | 1

	# 4. Precompute fixed channel RBJ biquad coefficients (HPF, LPF, and special taps)
	var hpf_w0: float = TAU * clampf(hpf_fc, BIQUAD_F_MIN, BIQUAD_F_MAX) * INV_SR
	var hpf_cw: float = cos(hpf_w0)
	var hpf_alpha: float = sin(hpf_w0) / (2.0 * clampf(hpf_q, BIQUAD_Q_MIN, BIQUAD_Q_MAX))
	var hpf_inv_a0: float = 1.0 / (1.0 + hpf_alpha)
	var hpf_b0: float = (1.0 + hpf_cw) * 0.5 * hpf_inv_a0
	var hpf_b1: float = -(1.0 + hpf_cw) * hpf_inv_a0
	var hpf_b2: float = hpf_b0
	var hpf_a1: float = (-2.0 * hpf_cw) * hpf_inv_a0
	var hpf_a2: float = (1.0 - hpf_alpha) * hpf_inv_a0

	var lpf_w0: float = TAU * clampf(lpf_fc, BIQUAD_F_MIN, BIQUAD_F_MAX) * INV_SR
	var lpf_cw: float = cos(lpf_w0)
	var lpf_alpha: float = sin(lpf_w0) / (2.0 * clampf(lpf_q, BIQUAD_Q_MIN, BIQUAD_Q_MAX))
	var lpf_inv_a0: float = 1.0 / (1.0 + lpf_alpha)
	var lpf_b1: float = (1.0 - lpf_cw) * lpf_inv_a0
	var lpf_b0: float = lpf_b1 * 0.5
	var lpf_b2: float = lpf_b0
	var lpf_a1: float = (-2.0 * lpf_cw) * lpf_inv_a0
	var lpf_a2: float = (1.0 - lpf_alpha) * lpf_inv_a0

	# Secondary parallel bandpass resonator: Sable 2.8 kHz presence, Elena 2.25 kHz VHF mic,
	# Aurelius GLaDOS 3.4 kHz crystalline PA sheen, OR Maya 180 Hz proximity warmth
	var aux_bp_fc: float = 180.0
	var aux_bp_q: float = 0.95
	if spk_code == SPK_SABLE:
		aux_bp_fc = 2800.0
		aux_bp_q = 1.75
	elif spk_code == SPK_ELENA:
		aux_bp_fc = 2250.0
		aux_bp_q = 1.60
	elif spk_code == SPK_AURELIUS_GLADOS:
		aux_bp_fc = 3150.0
		aux_bp_q = 1.65
	var aux_w0: float = TAU * aux_bp_fc * INV_SR
	var aux_alpha: float = sin(aux_w0) / (2.0 * aux_bp_q)
	var aux_inv_a0: float = 1.0 / (1.0 + aux_alpha)
	var aux_b0: float = aux_alpha * aux_inv_a0
	var aux_a1: float = (-2.0 * cos(aux_w0)) * aux_inv_a0
	var aux_a2: float = (1.0 - aux_alpha) * aux_inv_a0

	# Steam-vent 2400 Hz HPF coefficients for PETE-OMEGA phrase tail
	var stm_w0: float = TAU * 2400.0 * INV_SR
	var stm_cw: float = cos(stm_w0)
	var stm_alpha: float = sin(stm_w0) / (2.0 * 0.90)
	var stm_inv_a0: float = 1.0 / (1.0 + stm_alpha)
	var stm_b0: float = (1.0 + stm_cw) * 0.5 * stm_inv_a0
	var stm_b1: float = -(1.0 + stm_cw) * stm_inv_a0
	var stm_b2: float = stm_b0
	var stm_a1: float = (-2.0 * stm_cw) * stm_inv_a0
	var stm_a2: float = (1.0 - stm_alpha) * stm_inv_a0

	# Delay lines for Sable chorus, Aurelius GLaDOS PA comb, and Aurelius Chordal 0.08s twin
	var chorus_ring := PackedFloat32Array()
	var chorus_mask: int = 127
	if spk_code == SPK_SABLE:
		chorus_ring.resize(128)
		chorus_ring.fill(0.0)
	var chorus_pos: int = 0

	var pa_comb_ring := PackedFloat32Array()
	if spk_code == SPK_AURELIUS_GLADOS:
		pa_comb_ring.resize(18)
		pa_comb_ring.fill(0.0)
	var pa_comb_pos: int = 0

	var chord_delay_ring := PackedFloat32Array()
	if spk_code == SPK_AURELIUS_CHORDAL:
		chord_delay_ring.resize(CHORDAL_DELAY_SAMPLES)
		chord_delay_ring.fill(0.0)
	var chord_delay_pos: int = 0

	# Timing windows for Elena/Torque PTT clicks, Pete-Omega steam vent, and GLaDOS Brightspace lead-in
	var speech_end_u: float = (
		clampf(1.0 / emo_rate_mult, 0.78, 1.0)
		if (emo_rate_mult > 1.0 and n >= 22050)
		else 1.0
	)
	var speech_end_sample: int = (
		clampi(int(round(speech_end_u * float(n))) + 882, 512, n)
		if speech_end_u < 0.999
		else n
	)
	var ptt_in_start: int = 96
	var ptt_in_len: int = mini(617, maxi(120, int(safe_dur * 0.12 * SAMPLE_RATE_F)))
	var ptt_in_end: int = mini(n - 64, ptt_in_start + ptt_in_len)
	var ptt_out_len: int = mini(750, maxi(140, int(safe_dur * 0.13 * SAMPLE_RATE_F)))
	var ptt_out_end: int = maxi(0, mini(n - 120, speech_end_sample))
	var ptt_out_start: int = maxi(0, ptt_out_end - ptt_out_len)

	var steam_len: int = mini(5072, maxi(600, int(safe_dur * 0.22 * SAMPLE_RATE_F)))
	var steam_end: int = (
		maxi(0, mini(n - 180, speech_end_sample + (steam_len >> 1)))
		if speech_end_u < 0.999
		else maxi(0, n - 180)
	)
	var steam_start: int = maxi(0, steam_end - steam_len)

	var enable_glados_chime: bool = (spk_code == SPK_AURELIUS_GLADOS and n >= SAMPLE_RATE)
	var chime_start: int = 110
	var chime_tone_len: int = 661
	var chime_end: int = chime_start + chime_tone_len * 3

	# 5. Initialize scalar oscillator & filter state variables
	var init_ph: int = tok_ph[0]
	var base_fmt_scale: float = formant_scale * emo_formant_mult
	var cur_f1: float = clampf(PH_F1_HZ[init_ph] * base_fmt_scale, BIQUAD_F_MIN, BIQUAD_F_MAX)
	var cur_f2: float = clampf(PH_F2_HZ[init_ph] * base_fmt_scale, BIQUAD_F_MIN, BIQUAD_F_MAX)
	var cur_f3: float = clampf(PH_F3_HZ[init_ph] * base_fmt_scale, BIQUAD_F_MIN, BIQUAD_F_MAX)
	var cur_q1: float = clampf(PH_Q1[init_ph] * q_scale, BIQUAD_Q_MIN, BIQUAD_Q_MAX)
	var cur_q2: float = clampf(PH_Q2[init_ph] * q_scale, BIQUAD_Q_MIN, BIQUAD_Q_MAX)
	var cur_q3: float = clampf(PH_Q3[init_ph] * q_scale, BIQUAD_Q_MIN, BIQUAD_Q_MAX)

	var b0_1: float = 0.0
	var a1_1: float = 0.0
	var a2_1: float = 0.0
	var b0_2: float = 0.0
	var a1_2: float = 0.0
	var a2_2: float = 0.0
	var b0_3: float = 0.0
	var a1_3: float = 0.0
	var a2_3: float = 0.0

	var fx1: float = 0.0
	var fx2: float = 0.0
	var fy1_1: float = 0.0
	var fy2_1: float = 0.0
	var fy1_2: float = 0.0
	var fy2_2: float = 0.0
	var fy1_3: float = 0.0
	var fy2_3: float = 0.0

	# Secondary formant bank for aurelius_chordal harmonic twin
	var tx1: float = 0.0
	var tx2: float = 0.0
	var ty1_1: float = 0.0
	var ty2_1: float = 0.0
	var ty1_2: float = 0.0
	var ty2_2: float = 0.0
	var ty1_3: float = 0.0
	var ty2_3: float = 0.0

	var hx1: float = 0.0
	var hx2: float = 0.0
	var hy1: float = 0.0
	var hy2: float = 0.0

	var lx1: float = 0.0
	var lx2: float = 0.0
	var ly1: float = 0.0
	var ly2: float = 0.0

	var ax1: float = 0.0
	var ax2: float = 0.0
	var ay1: float = 0.0
	var ay2: float = 0.0

	var sx1: float = 0.0
	var sx2: float = 0.0
	var sy1: float = 0.0
	var sy2: float = 0.0

	var phi_c: float = 0.0
	var phi_fifth: float = 0.0
	var phi_rm75: float = 0.0
	var phi_vib: float = 0.0
	var phi_cho: float = 0.0
	var phi_chime: float = 0.0
	var phi_twin_lo: float = 0.0
	var phi_twin_hi: float = 0.0

	var prev_glottal: float = 0.0
	var prev_twin_glottal: float = 0.0
	var prev_noise: float = 0.0

	var cur_f0: float = f0_base * emo_f0_mult
	var f_inst: float = cur_f0
	var voiced_cur: float = PH_VOICED[init_ph]
	var noise_cur: float = PH_NOISE[init_ph]
	var syll_env: float = 0.0
	var syll_env_step: float = 0.0

	var eff_vib_rate: float = vib_rate_hz * emo_vib_rate_mult
	var eff_vib_depth: float = vib_depth + emo_vib_depth_add
	var eff_breath: float = clampf(breath_base + emo_breath_add, 0.0, 0.35)
	var eff_drive: float = preamp_drive * emo_drive_mult
	var att_u: float = clampf(0.18 / emo_env_sharpness, 0.08, 0.28)
	var slow_slur: float = clampf((1.0 - emo_rate_mult) / 0.26, 0.0, 1.0)
	var fast_crisp: float = clampf((emo_rate_mult - 1.0) / 0.24, 0.0, 1.0)
	var env_slew_rate: float = 0.03125 * clampf(emo_rate_mult, 1.0, 1.35)
	var pre_emph_coeff: float = 0.82
	if spk_code == SPK_TORQUE:
		pre_emph_coeff = 0.78
	elif spk_code == SPK_SABLE:
		pre_emph_coeff = 0.86
	elif spk_code == SPK_MAYA:
		pre_emph_coeff = 0.80

	var buf := PackedFloat32Array()
	buf.resize(n)
	var inv_n_minus_1: float = 1.0 / float(maxi(1, n - 1))
	var cur_tok_idx: int = 0

	# 6. Inner 44.1 kHz synthesis loop (32-sample control-rate update + scalar audio-rate step)
	for i: int in range(n):
		if (i & 31) == 0:
			var progress: float = float(i) * inv_n_minus_1
			while cur_tok_idx + 1 < num_tokens and progress >= tok_u1[cur_tok_idx]:
				cur_tok_idx += 1

			var ph: int = tok_ph[cur_tok_idx]
			var u0: float = tok_u0[cur_tok_idx]
			var span: float = maxf(0.00001, tok_u1[cur_tok_idx] - u0)
			var u_tok: float = clampf((progress - u0) / span, 0.0, 1.0)

			# Target syllable envelope (anti-drone articulated cadence + emotion rate coarticulation)
			var target_env: float = 0.0
			if ph <= PH_ER:
				var prev_ph: int = tok_ph[cur_tok_idx - 1] if cur_tok_idx > 0 else PH_PAUSE
				var next_ph: int = tok_ph[cur_tok_idx + 1] if cur_tok_idx + 1 < num_tokens else PH_PAUSE
				var glide_floor_in: float = lerpf(0.66, 0.94, slow_slur) - 0.22 * fast_crisp
				var glide_floor_out: float = lerpf(0.62, 0.92, slow_slur) - 0.22 * fast_crisp
				var floor_in: float = 0.12 if (
					prev_ph == PH_PAUSE or prev_ph == PH_USTOP or prev_ph == PH_VSTOP
				) else glide_floor_in
				var floor_out: float = 0.10 if (
					next_ph == PH_PAUSE or next_ph == PH_USTOP
				) else glide_floor_out
				if u_tok < att_u:
					target_env = lerpf(floor_in, 1.0, 0.5 - 0.5 * cos(PI * (u_tok / att_u)))
				elif u_tok > 0.72:
					target_env = lerpf(1.0, floor_out, 0.5 - 0.5 * cos(PI * ((u_tok - 0.72) / 0.28)))
				else:
					target_env = 1.0
				target_env *= tok_stress[cur_tok_idx]
			elif ph == PH_NASAL or ph == PH_LIQUID:
				target_env = lerpf(0.62, 0.88, slow_slur) + 0.14 * sin(PI * u_tok)
			elif ph == PH_VFRIC or ph == PH_UFRIC:
				target_env = 0.28 + 0.68 * sin(PI * u_tok)
			elif ph == PH_VSTOP or ph == PH_USTOP:
				if u_tok < 0.48 and i > 128:
					target_env = 0.24 if ph == PH_VSTOP else 0.05
				else:
					var bu: float = clampf((u_tok - 0.48) / 0.52, 0.0, 1.0)
					target_env = 0.38 + 0.82 * exp(-bu / 0.28)
			else:
				target_env = 0.0

			syll_env_step = (target_env - syll_env) * env_slew_rate
			voiced_cur = lerpf(voiced_cur, PH_VOICED[ph], 0.42)
			noise_cur = lerpf(noise_cur, clampf(PH_NOISE[ph] + eff_breath * PH_VOICED[ph], 0.0, 1.0), 0.42)

			# Target pitch & formant trajectory per speaker mode
			var dyn_fmt_scale: float = base_fmt_scale
			if spk_code == SPK_AURELIUS_DYING_TAPE:
				var f_droop: float = 155.0 * pow(42.0 / 155.0, progress) * emo_droop_scale
				var f_wow_rate: float = lerpf(4.5, 0.9, progress) * emo_vib_rate_mult
				var wow_d: float = lerpf(0.018, 0.095, progress) + emo_vib_depth_add
				eff_vib_rate = f_wow_rate
				f_inst = clampf(
					f_droop * tok_f0_mult[cur_tok_idx] * (1.0 + wow_d * sin(phi_vib) + 0.012 * sin(3.1 * phi_vib)),
					36.0, 225.0
				)
				dyn_fmt_scale = lerpf(1.14, 0.72, progress) * emo_formant_mult
				var fc_dark: float = clampf(3200.0 * pow(520.0 / 3200.0, progress), BIQUAD_F_MIN, BIQUAD_F_MAX)
				var dw0: float = TAU * fc_dark * INV_SR
				var dcw: float = cos(dw0)
				var dalpha: float = sin(dw0) / (2.0 * 0.82)
				var dinv_a0: float = 1.0 / (1.0 + dalpha)
				lpf_b1 = (1.0 - dcw) * dinv_a0
				lpf_b0 = lpf_b1 * 0.5
				lpf_b2 = lpf_b0
				lpf_a1 = (-2.0 * dcw) * dinv_a0
				lpf_a2 = (1.0 - dalpha) * dinv_a0
			elif spk_code == SPK_AURELIUS_GLADOS:
				var syll_id: int = tok_syll_id[cur_tok_idx]
				var tf_mult: float = tok_f0_mult[cur_tok_idx]
				var note_hz: float = 220.00
				if tf_mult >= 1.13:
					note_hz = 293.66
				elif tf_mult >= 1.04:
					note_hz = 246.94 if ((syll_id + text_hash) & 1) == 0 else 293.66
				elif tf_mult <= 0.91:
					note_hz = 146.83 if ((syll_id + text_hash) & 1) == 0 else 185.00
				else:
					var mid_pick: int = (syll_id * 3 + text_hash) % 3
					if mid_pick == 0:
						note_hz = 220.00
					elif mid_pick == 1:
						note_hz = 246.94
					else:
						note_hz = 185.00
				if is_equal_approx(emo_f0_mult, 1.0):
					f_inst = note_hz
				else:
					var shifted: float = note_hz * emo_f0_mult
					if is_dying_emotion:
						shifted *= lerpf(1.0, 0.78, progress * progress)
					var semis: float = round(12.0 * log(maxf(40.0, shifted) / 146.83) / LN2)
					f_inst = clampf(146.83 * pow(2.0, semis / 12.0), f0_min, f0_max)
			elif spk_code == SPK_AURELIUS_CHORDAL:
				var c_syll_id: int = tok_syll_id[cur_tok_idx]
				var cf_mult: float = tok_f0_mult[cur_tok_idx]
				var c_note: float = 174.61
				if cf_mult >= 1.12:
					c_note = 233.08
				elif cf_mult >= 1.04:
					c_note = 220.00 if ((c_syll_id + text_hash) & 1) == 0 else 174.61
				elif cf_mult <= 0.91:
					c_note = 146.83 if ((c_syll_id + text_hash) & 1) == 0 else 155.56
				else:
					var ch_idx: int = (c_syll_id * 3 + text_hash) % 4
					c_note = CHORDAL_LATTICE_HZ[ch_idx]
				var c_shifted: float = c_note * emo_f0_mult
				if is_dying_emotion:
					c_shifted *= lerpf(1.0, 0.78, progress * progress)
				var c_semis: float = round(12.0 * log(maxf(40.0, c_shifted) / 146.83) / LN2)
				f_inst = clampf(146.83 * pow(2.0, c_semis / 12.0), f0_min, f0_max)
			else:
				var target_f0: float = f0_base * emo_f0_mult * tok_f0_mult[cur_tok_idx]
				if spk_code == SPK_SABLE and tok_stress[cur_tok_idx] > 1.05:
					target_f0 *= 1.08
				if is_dying_emotion:
					target_f0 *= lerpf(1.0, 0.76, progress * progress)
				target_f0 = clampf(target_f0, f0_min * 0.82, f0_max * 1.18)
				cur_f0 = lerpf(cur_f0, target_f0, pitch_slew)
				f_inst = clampf(cur_f0 * (1.0 + eff_vib_depth * sin(phi_vib)), 38.0, 420.0)

			# Slew formant frequencies & update RBJ constant-0dB-peak bandpass coefficients
			var tf1: float = clampf(PH_F1_HZ[ph] * dyn_fmt_scale, BIQUAD_F_MIN, BIQUAD_F_MAX)
			var tf2: float = clampf(PH_F2_HZ[ph] * dyn_fmt_scale, BIQUAD_F_MIN, BIQUAD_F_MAX)
			var tf3: float = clampf(PH_F3_HZ[ph] * dyn_fmt_scale, BIQUAD_F_MIN, BIQUAD_F_MAX)
			var tq1: float = clampf(PH_Q1[ph] * q_scale, BIQUAD_Q_MIN, 15.5)
			var tq2: float = clampf(PH_Q2[ph] * q_scale, BIQUAD_Q_MIN, 15.5)
			var tq3: float = clampf(PH_Q3[ph] * q_scale, BIQUAD_Q_MIN, 15.5)

			cur_f1 = lerpf(cur_f1, tf1, formant_slew)
			cur_f2 = lerpf(cur_f2, tf2, formant_slew)
			cur_f3 = lerpf(cur_f3, tf3, formant_slew)
			cur_q1 = lerpf(cur_q1, tq1, formant_slew)
			cur_q2 = lerpf(cur_q2, tq2, formant_slew)
			cur_q3 = lerpf(cur_q3, tq3, formant_slew)

			var w1: float = TAU * cur_f1 * INV_SR
			var al1: float = sin(w1) / (2.0 * cur_q1)
			var ia1: float = 1.0 / (1.0 + al1)
			b0_1 = al1 * ia1
			a1_1 = (-2.0 * cos(w1)) * ia1
			a2_1 = (1.0 - al1) * ia1

			var w2: float = TAU * cur_f2 * INV_SR
			var al2: float = sin(w2) / (2.0 * cur_q2)
			var ia2: float = 1.0 / (1.0 + al2)
			b0_2 = al2 * ia2
			a1_2 = (-2.0 * cos(w2)) * ia2
			a2_2 = (1.0 - al2) * ia2

			var w3: float = TAU * cur_f3 * INV_SR
			var al3: float = sin(w3) / (2.0 * cur_q3)
			var ia3: float = 1.0 / (1.0 + al3)
			b0_3 = al3 * ia3
			a1_3 = (-2.0 * cos(w3)) * ia3
			a2_3 = (1.0 - al3) * ia3

		# Per-sample envelope & phase integration
		syll_env = maxf(0.0, syll_env + syll_env_step)
		phi_c += TAU * f_inst * INV_SR
		if phi_c >= TAU:
			phi_c -= TAU
		phi_vib += TAU * eff_vib_rate * INV_SR
		if phi_vib >= TAU:
			phi_vib -= TAU

		# Deterministic LCG white noise + 1-zero high-passed fricative/aspiration noise
		rng = (rng * 1103515245 + 12345) & 0x7fffffff
		var white: float = (float(rng) / 1073741823.5) - 1.0
		var hp_noise: float = white - 0.84 * prev_noise
		prev_noise = white

		# Glottal carrier waveform per speaker archetype
		var saw0: float = (phi_c * INV_TAU) * 2.0 - 1.0
		var sin0: float = sin(phi_c)
		var glottal_raw: float = 0.0

		if spk_code == SPK_TORQUE:
			glottal_raw = 0.50 * saw0 + 0.36 * sin0 + 0.54 * sin(2.0 * phi_c)
		elif spk_code == SPK_PETE_OMEGA:
			phi_fifth += TAU * (f_inst * 1.498) * INV_SR
			if phi_fifth >= TAU:
				phi_fifth -= TAU
			var pulse0: float = 1.0 if phi_c < 2.64 else -1.0
			var fifth_saw: float = (phi_fifth * INV_TAU) * 2.0 - 1.0
			glottal_raw = 0.54 * saw0 + 0.42 * pulse0 + 0.36 * fifth_saw
		elif spk_code == SPK_AURELIUS_GLADOS or spk_code == SPK_AURELIUS_CHORDAL:
			var crisp_pulse: float = 1.0 if phi_c < 1.92 else -1.0
			glottal_raw = 0.74 * saw0 + 0.26 * crisp_pulse
		elif spk_code == SPK_ELENA:
			var vib_flutter: float = 1.0 + 0.05 * sin(phi_vib)
			glottal_raw = (0.68 * saw0 + 0.32 * sin0) * vib_flutter
		else:
			glottal_raw = 0.64 * saw0 + 0.36 * sin0

		var glottal_pe: float = glottal_raw - pre_emph_coeff * prev_glottal
		prev_glottal = glottal_raw

		var src: float = glottal_pe * voiced_cur * syll_env + hp_noise * noise_cur * syll_env * 0.72

		# Parallel 3-formant Direct Form I biquad bank with BIBO state clamping & denormal flush
		var y1: float = b0_1 * (src - fx2) - a1_1 * fy1_1 - a2_1 * fy2_1
		if y1 > BIQUAD_STATE_LIMIT:
			y1 = BIQUAD_STATE_LIMIT
		elif y1 < -BIQUAD_STATE_LIMIT:
			y1 = -BIQUAD_STATE_LIMIT
		elif y1 < DENORMAL_EPS and y1 > -DENORMAL_EPS:
			y1 = 0.0

		var y2: float = b0_2 * (src - fx2) - a1_2 * fy1_2 - a2_2 * fy2_2
		if y2 > BIQUAD_STATE_LIMIT:
			y2 = BIQUAD_STATE_LIMIT
		elif y2 < -BIQUAD_STATE_LIMIT:
			y2 = -BIQUAD_STATE_LIMIT
		elif y2 < DENORMAL_EPS and y2 > -DENORMAL_EPS:
			y2 = 0.0

		var y3: float = b0_3 * (src - fx2) - a1_3 * fy1_3 - a2_3 * fy2_3
		if y3 > BIQUAD_STATE_LIMIT:
			y3 = BIQUAD_STATE_LIMIT
		elif y3 < -BIQUAD_STATE_LIMIT:
			y3 = -BIQUAD_STATE_LIMIT
		elif y3 < DENORMAL_EPS and y3 > -DENORMAL_EPS:
			y3 = 0.0

		fx2 = fx1
		fx1 = src
		fy2_1 = fy1_1
		fy1_1 = y1
		fy2_2 = fy1_2
		fy1_2 = y2
		fy2_3 = fy1_3
		fy1_3 = y3

		var vocal_tract: float = y1 * 1.00 + y2 * 0.76 + y3 * 0.46 + hp_noise * noise_cur * syll_env * 0.16

		# Speaker-specific pre-filter modulation / presence / proximity resonators
		if spk_code == SPK_PETE_OMEGA:
			phi_rm75 += TAU * 75.0 * INV_SR
			if phi_rm75 >= TAU:
				phi_rm75 -= TAU
			vocal_tract *= (0.66 + 0.34 * sin(phi_rm75))
		elif spk_code == SPK_SABLE:
			var pres_y: float = aux_b0 * (vocal_tract - ax2) - aux_a1 * ay1 - aux_a2 * ay2
			if pres_y > BIQUAD_STATE_LIMIT:
				pres_y = BIQUAD_STATE_LIMIT
			elif pres_y < -BIQUAD_STATE_LIMIT:
				pres_y = -BIQUAD_STATE_LIMIT
			elif pres_y < DENORMAL_EPS and pres_y > -DENORMAL_EPS:
				pres_y = 0.0
			ax2 = ax1
			ax1 = vocal_tract
			ay2 = ay1
			ay1 = pres_y
			vocal_tract += 0.78 * pres_y
		elif spk_code == SPK_ELENA:
			var vhf_y: float = aux_b0 * (vocal_tract - ax2) - aux_a1 * ay1 - aux_a2 * ay2
			if vhf_y > BIQUAD_STATE_LIMIT:
				vhf_y = BIQUAD_STATE_LIMIT
			elif vhf_y < -BIQUAD_STATE_LIMIT:
				vhf_y = -BIQUAD_STATE_LIMIT
			elif vhf_y < DENORMAL_EPS and vhf_y > -DENORMAL_EPS:
				vhf_y = 0.0
			ax2 = ax1
			ax1 = vocal_tract
			ay2 = ay1
			ay1 = vhf_y
			vocal_tract += 0.56 * vhf_y
		elif spk_code == SPK_AURELIUS_GLADOS:
			var gl_y: float = aux_b0 * (vocal_tract - ax2) - aux_a1 * ay1 - aux_a2 * ay2
			if gl_y > BIQUAD_STATE_LIMIT:
				gl_y = BIQUAD_STATE_LIMIT
			elif gl_y < -BIQUAD_STATE_LIMIT:
				gl_y = -BIQUAD_STATE_LIMIT
			elif gl_y < DENORMAL_EPS and gl_y > -DENORMAL_EPS:
				gl_y = 0.0
			ax2 = ax1
			ax1 = vocal_tract
			ay2 = ay1
			ay1 = gl_y
			vocal_tract += 0.68 * gl_y
		elif spk_code == SPK_MAYA:
			var prox_in: float = vocal_tract + 0.30 * sin0 * voiced_cur * syll_env
			var prox_y: float = aux_b0 * (prox_in - ax2) - aux_a1 * ay1 - aux_a2 * ay2
			if prox_y > BIQUAD_STATE_LIMIT:
				prox_y = BIQUAD_STATE_LIMIT
			elif prox_y < -BIQUAD_STATE_LIMIT:
				prox_y = -BIQUAD_STATE_LIMIT
			elif prox_y < DENORMAL_EPS and prox_y > -DENORMAL_EPS:
				prox_y = 0.0
			ax2 = ax1
			ax1 = prox_in
			ay2 = ay1
			ay1 = prox_y
			vocal_tract += 0.42 * prox_y
		elif spk_code == SPK_AURELIUS_CHORDAL:
			# Phrygian/minor harmonic twin voice filtered & delayed by 0.08s (3528 samples)
			phi_twin_lo += TAU * (f_inst * 0.7937005) * INV_SR
			if phi_twin_lo >= TAU:
				phi_twin_lo -= TAU
			phi_twin_hi += TAU * (f_inst * 1.1892071) * INV_SR
			if phi_twin_hi >= TAU:
				phi_twin_hi -= TAU
			var twin_saw_lo: float = (phi_twin_lo * INV_TAU) * 2.0 - 1.0
			var twin_saw_hi: float = (phi_twin_hi * INV_TAU) * 2.0 - 1.0
			var twin_raw: float = 0.52 * twin_saw_lo + 0.48 * twin_saw_hi
			var twin_pe: float = twin_raw - 0.82 * prev_twin_glottal
			prev_twin_glottal = twin_raw
			var src_twin: float = twin_pe * voiced_cur * syll_env + hp_noise * noise_cur * syll_env * 0.40

			var ty1: float = b0_1 * (src_twin - tx2) - a1_1 * ty1_1 - a2_1 * ty2_1
			if ty1 > BIQUAD_STATE_LIMIT:
				ty1 = BIQUAD_STATE_LIMIT
			elif ty1 < -BIQUAD_STATE_LIMIT:
				ty1 = -BIQUAD_STATE_LIMIT
			elif ty1 < DENORMAL_EPS and ty1 > -DENORMAL_EPS:
				ty1 = 0.0
			var ty2: float = b0_2 * (src_twin - tx2) - a1_2 * ty1_2 - a2_2 * ty2_2
			if ty2 > BIQUAD_STATE_LIMIT:
				ty2 = BIQUAD_STATE_LIMIT
			elif ty2 < -BIQUAD_STATE_LIMIT:
				ty2 = -BIQUAD_STATE_LIMIT
			elif ty2 < DENORMAL_EPS and ty2 > -DENORMAL_EPS:
				ty2 = 0.0
			var ty3: float = b0_3 * (src_twin - tx2) - a1_3 * ty1_3 - a2_3 * ty2_3
			if ty3 > BIQUAD_STATE_LIMIT:
				ty3 = BIQUAD_STATE_LIMIT
			elif ty3 < -BIQUAD_STATE_LIMIT:
				ty3 = -BIQUAD_STATE_LIMIT
			elif ty3 < DENORMAL_EPS and ty3 > -DENORMAL_EPS:
				ty3 = 0.0

			tx2 = tx1
			tx1 = src_twin
			ty2_1 = ty1_1
			ty1_1 = ty1
			ty2_2 = ty1_2
			ty1_2 = ty2
			ty2_3 = ty1_3
			ty1_3 = ty3

			var twin_mono: float = ty1 * 0.95 + ty2 * 0.74 + ty3 * 0.44
			var delayed_twin: float = chord_delay_ring[chord_delay_pos]
			chord_delay_ring[chord_delay_pos] = twin_mono
			chord_delay_pos += 1
			if chord_delay_pos >= CHORDAL_DELAY_SAMPLES:
				chord_delay_pos = 0
			vocal_tract = 0.74 * vocal_tract + 0.14 * twin_mono + 0.54 * delayed_twin

		# Soft preamp saturation + radio carrier noise floor (gated while PTT is keyed)
		var driven: float = tanh(vocal_tract * eff_drive)
		if spk_code == SPK_ELENA and i <= ptt_out_end:
			driven += white * 0.014
		elif spk_code == SPK_TORQUE and i <= ptt_out_end:
			driven += white * 0.011

		# Channel RBJ Highpass -> RBJ Lowpass + calibrated fundamental body
		var hp_out: float = hpf_b0 * driven + hpf_b1 * hx1 + hpf_b2 * hx2 - hpf_a1 * hy1 - hpf_a2 * hy2
		if hp_out > BIQUAD_STATE_LIMIT:
			hp_out = BIQUAD_STATE_LIMIT
		elif hp_out < -BIQUAD_STATE_LIMIT:
			hp_out = -BIQUAD_STATE_LIMIT
		elif hp_out < DENORMAL_EPS and hp_out > -DENORMAL_EPS:
			hp_out = 0.0
		hx2 = hx1
		hx1 = driven
		hy2 = hy1
		hy1 = hp_out

		var body_sig: float = sin0
		if spk_code == SPK_TORQUE:
			body_sig = 0.82 * sin0 + 0.18 * sin(2.0 * phi_c)
		var pre_lpf: float = hp_out + voicing_body_mix * body_sig * voiced_cur * syll_env

		var lp_out: float = lpf_b0 * pre_lpf + lpf_b1 * lx1 + lpf_b2 * lx2 - lpf_a1 * ly1 - lpf_a2 * ly2
		if lp_out > BIQUAD_STATE_LIMIT:
			lp_out = BIQUAD_STATE_LIMIT
		elif lp_out < -BIQUAD_STATE_LIMIT:
			lp_out = -BIQUAD_STATE_LIMIT
		elif lp_out < DENORMAL_EPS and lp_out > -DENORMAL_EPS:
			lp_out = 0.0
		lx2 = lx1
		lx1 = pre_lpf
		ly2 = ly1
		ly1 = lp_out

		var out_s: float = lp_out

		# Post-channel spatial/chorus/comb/PTT/steam/chime character overlays
		if spk_code == SPK_SABLE:
			chorus_ring[chorus_pos] = out_s
			phi_cho += TAU * 1.85 * INV_SR
			if phi_cho >= TAU:
				phi_cho -= TAU
			var d1: float = 52.0 + 18.0 * sin(phi_cho)
			var d2: float = 76.0 + 22.0 * cos(phi_cho * 1.13)

			var rp1: float = float(chorus_pos) - d1
			if rp1 < 0.0:
				rp1 += 128.0
			var r1_i0: int = int(rp1) & chorus_mask
			var r1_i1: int = (r1_i0 + 1) & chorus_mask
			var r1_f: float = rp1 - floor(rp1)
			var tap1: float = lerpf(chorus_ring[r1_i0], chorus_ring[r1_i1], r1_f)

			var rp2: float = float(chorus_pos) - d2
			if rp2 < 0.0:
				rp2 += 128.0
			var r2_i0: int = int(rp2) & chorus_mask
			var r2_i1: int = (r2_i0 + 1) & chorus_mask
			var r2_f: float = rp2 - floor(rp2)
			var tap2: float = lerpf(chorus_ring[r2_i0], chorus_ring[r2_i1], r2_f)

			chorus_pos = (chorus_pos + 1) & chorus_mask
			out_s = 0.76 * out_s + 0.22 * tap1 + 0.16 * tap2
		elif spk_code == SPK_AURELIUS_GLADOS:
			var delayed_pa: float = pa_comb_ring[pa_comb_pos]
			pa_comb_ring[pa_comb_pos] = out_s
			pa_comb_pos += 1
			if pa_comb_pos >= 18:
				pa_comb_pos = 0
			out_s = 0.85 * out_s + 0.15 * delayed_pa
			if enable_glados_chime and i >= chime_start and i < chime_end:
				var rel_i: int = i - chime_start
				var tone_idx: int = clampi(int(float(rel_i) / float(chime_tone_len)), 0, 2)
				var local_t: float = float(rel_i - tone_idx * chime_tone_len) * INV_SR
				phi_chime += TAU * BRIGHTSPACE_LEAD_TONES_HZ[tone_idx] * INV_SR
				if phi_chime >= TAU:
					phi_chime -= TAU
				var bell: float = sin(phi_chime + 0.45 * sin(2.0 * phi_chime)) * exp(-local_t / 0.011)
				out_s += 0.22 * bell
		elif spk_code == SPK_ELENA:
			if i >= ptt_in_start and i < ptt_in_end:
				var dt_in: float = float(i - ptt_in_start) * INV_SR
				var click_in: float = (
					0.42 * sin(TAU * 1480.0 * dt_in) * exp(-dt_in / 0.0028)
					+ 0.28 * sin(TAU * 2640.0 * dt_in) * exp(-dt_in / 0.0018)
					+ 0.48 * hp_noise * exp(-dt_in / 0.0042)
				)
				out_s += click_in * 0.55
			if i >= ptt_out_start and i < ptt_out_end:
				var dt_out: float = float(i - ptt_out_start) * INV_SR
				var click_out: float = (
					0.36 * hp_noise * exp(-dt_out / 0.0050)
					+ 0.24 * sin(TAU * 1180.0 * dt_out) * exp(-dt_out / 0.0030)
				)
				out_s += click_out * 0.55
		elif spk_code == SPK_TORQUE:
			if i >= ptt_in_start and i < ptt_in_end:
				var dt_tin: float = float(i - ptt_in_start) * INV_SR
				var pip_in: float = (
					0.40 * sin(TAU * 920.0 * dt_tin)
					+ 0.32 * sin(TAU * 1840.0 * dt_tin)
					+ 0.44 * hp_noise
				) * exp(-dt_tin / 0.0036)
				out_s += pip_in * 0.52
			if i >= ptt_out_start and i < ptt_out_end:
				var dt_tout: float = float(i - ptt_out_start) * INV_SR
				out_s += 0.42 * hp_noise * exp(-dt_tout / 0.0045) * 0.55
		elif spk_code == SPK_PETE_OMEGA:
			if i >= steam_start and i < steam_end:
				var dt_stm: float = float(i - steam_start) * INV_SR
				var stm_y: float = stm_b0 * white + stm_b1 * sx1 + stm_b2 * sx2 - stm_a1 * sy1 - stm_a2 * sy2
				if stm_y > BIQUAD_STATE_LIMIT:
					stm_y = BIQUAD_STATE_LIMIT
				elif stm_y < -BIQUAD_STATE_LIMIT:
					stm_y = -BIQUAD_STATE_LIMIT
				elif stm_y < DENORMAL_EPS and stm_y > -DENORMAL_EPS:
					stm_y = 0.0
				sx2 = sx1
				sx1 = white
				sy2 = sy1
				sy1 = stm_y
				var stm_onset: float = minf(1.0, dt_stm / 0.004)
				var stm_env: float = stm_onset * exp(-dt_stm / 0.042) * 0.52
				out_s += (stm_y + 0.14 * sin(TAU * 3620.0 * dt_stm)) * stm_env

		buf[i] = out_s

	# 7. Pass 1: 1st-order DC blocker (R = 0.996, ~28 Hz) + raw RMS measurement
	var dc_prev_x: float = 0.0
	var dc_prev_y: float = 0.0
	var sum_sq: float = 0.0
	for i: int in range(n):
		var rx: float = buf[i]
		var x_clean: float = rx if is_finite(rx) else 0.0
		var dy: float = x_clean - dc_prev_x + 0.996 * dc_prev_y
		if dy < DENORMAL_EPS and dy > -DENORMAL_EPS:
			dy = 0.0
		dc_prev_x = x_clean
		dc_prev_y = dy
		buf[i] = dy
		sum_sq += dy * dy

	# 8. Pass 2: Calibrated RMS gain + C1 soft-knee ceiling (<= 0.96) + 264-sample cosine fades
	var raw_rms: float = sqrt(sum_sq / float(maxi(1, n)))
	var desired_rms: float = clampf(speaker_target_rms * emo_rms_mult, 0.135, 0.220)
	var gain: float = clampf(desired_rms / raw_rms, 0.15, 24.0) if raw_rms > 1e-6 else 1.0

	var fade_len: int = mini(BOUNDARY_FADE_SAMPLES, maxi(4, n >> 3))
	var fade_out_start: int = n - fade_len
	var inv_fade: float = PI / float(maxi(1, fade_len))

	for i: int in range(n):
		var env_f: float = 1.0
		if i < fade_len:
			env_f *= 0.5 - 0.5 * cos(float(i) * inv_fade)
		if i >= fade_out_start:
			var rem: int = (n - 1) - i
			env_f *= 0.5 - 0.5 * cos(float(rem) * inv_fade)

		var scaled: float = buf[i] * gain
		var ax: float = absf(scaled)
		var limited: float = scaled
		if ax > 0.65:
			var soft_mag: float = 0.65 + 0.31 * tanh((ax - 0.65) / 0.31)
			limited = soft_mag if scaled >= 0.0 else -soft_mag
		buf[i] = clampf(limited * env_f, -0.96, 0.96)

	buf[0] = 0.0
	buf[n - 1] = 0.0
	return buf
