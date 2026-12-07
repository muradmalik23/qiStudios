extends RefCounted
## Procedural voice presets that are not built into VoiceManager (audio-owned data, no class_name).
## VoiceManager.speaker_voice_params() consults params_for() first; an empty Dictionary means
## "not a preset voice, use the built-in ranges".
##
## Civilians: pools use voice "civilian"; each speaker id is pinned to one of civ_a / civ_b / civ_c
## by a stable hash, so a given civilian always sounds the same and a crowd sounds mixed. Pools may
## also name civ_a / civ_b / civ_c directly.

const CIVILIAN_VARIANTS: Array[StringName] = [&"civ_a", &"civ_b", &"civ_c"]

## f0 range in Hz and formant-scale range; the speaker hash picks a point inside each.
const PRESETS: Dictionary = {
	&"civ_a": {"f0": Vector2(92.0, 122.0), "formant": Vector2(0.86, 0.95)},    # low, older, chesty
	&"civ_b": {"f0": Vector2(195.0, 250.0), "formant": Vector2(1.08, 1.19)},   # high, bright
	&"civ_c": {"f0": Vector2(132.0, 172.0), "formant": Vector2(0.97, 1.06)},   # mid, student
}

const ALL_VOICES: Array[StringName] = [&"civilian", &"civ_a", &"civ_b", &"civ_c"]


static func is_preset_voice(voice: StringName) -> bool:
	return ALL_VOICES.has(voice)


## Which civ_* variant a speaker gets for voice "civilian" (stable per speaker id).
static func civilian_variant(speaker: StringName) -> StringName:
	return CIVILIAN_VARIANTS[_stable_hash(str(speaker) + "#civ") % CIVILIAN_VARIANTS.size()]


## {"f0": float, "formant": float, "preset": StringName} or {} when voice is not a preset voice.
static func params_for(speaker: StringName, voice: StringName) -> Dictionary:
	if not is_preset_voice(voice):
		return {}
	var preset: StringName = civilian_variant(speaker) if voice == &"civilian" else voice
	var p: Dictionary = PRESETS[preset]
	var h := _stable_hash(str(speaker) + "#voice")
	var t := float(h % 1000) / 999.0
	var u := float((h >> 10) % 1000) / 999.0
	var f0r: Vector2 = p["f0"]
	var fr: Vector2 = p["formant"]
	return {"f0": lerpf(f0r.x, f0r.y, t), "formant": lerpf(fr.x, fr.y, u), "preset": preset}


## Well-mixed non-negative 28-bit hash (String.hash() of near-identical ids clusters modulo small n).
static func _stable_hash(s: String) -> int:
	return s.md5_text().substr(0, 7).hex_to_int()
