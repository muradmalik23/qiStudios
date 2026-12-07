extends SceneTree
## Civilian voice presets: audio/director/VoicePresets.gd + civilians.json wiring.

const VP := preload("res://audio/director/VoicePresets.gd")
const VM := preload("res://audio/director/VoiceManager.gd")

var _passes := 0
var _fails := 0


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	# Non-preset voices are left to VoiceManager.
	_ok(VP.params_for(&"clerk_ford", &"clerk").is_empty(), "clerk is not a preset voice")
	_ok(VP.params_for(&"p1", &"player").is_empty(), "player is not a preset voice")
	# Determinism + all three variants used across a crowd.
	var seen := {}
	var f0s: Array[float] = []
	for i in 60:
		var spk := StringName("civ_%d" % i)
		var a: Dictionary = VP.params_for(spk, &"civilian")
		var b: Dictionary = VP.params_for(spk, &"civilian")
		_ok(a == b, "params stable for %s" % spk)
		seen[a["preset"]] = true
		f0s.append(float(a["f0"]))
		var pr: Dictionary = VP.PRESETS[a["preset"]]
		_ok(float(a["f0"]) >= (pr["f0"] as Vector2).x and float(a["f0"]) <= (pr["f0"] as Vector2).y, "f0 inside preset range")
		_ok(float(a["formant"]) >= (pr["formant"] as Vector2).x and float(a["formant"]) <= (pr["formant"] as Vector2).y, "formant inside preset range")
	_ok(seen.size() == 3, "crowd of 60 uses civ_a, civ_b and civ_c (got %s)" % [seen.keys()])
	f0s.sort()
	_ok(f0s[f0s.size() - 1] - f0s[0] > 100.0, "civilian crowd spans > 100 Hz of pitch")
	# Explicit variants.
	for v in VP.CIVILIAN_VARIANTS:
		_ok(VP.params_for(&"x", v)["preset"] == v, "explicit voice %s honoured" % v)
	# Renders a non-silent blip line for each variant.
	for v in VP.CIVILIAN_VARIANTS:
		var p: Dictionary = VP.params_for(&"civ_render", v)
		var pcm: PackedByteArray = VM.render_blips("Run! The robots are back!", float(p["f0"]), float(p["formant"]), 7)
		_ok(pcm.size() > 4000, "%s renders audio (%d bytes)" % [v, pcm.size()])
	# civilians.json points at the civilian preset.
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/audio/barks/civilians.json"))
	var pools: Array = (data as Dictionary).get("pools", []) if data is Dictionary else []
	_ok(pools.size() == 5, "civilians.json has 5 pools")
	for p in pools:
		_ok(VP.is_preset_voice(StringName(str((p as Dictionary).get("voice", "")))), "%s uses a civilian preset voice" % (p as Dictionary).get("id", "?"))
	print("%s: test_voice_presets (%d checks passed, %d failed)" % ["PASS" if _fails == 0 else "FAIL", _passes, _fails])
	quit(0 if _fails == 0 else 1)
