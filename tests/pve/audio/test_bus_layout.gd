extends SceneTree
## BUS: verifies default_bus_layout.tres: bus tree, sends, effects, exactly one sidechain duck,
## brickwall limiter on Master. Checks both the layout active at startup (project.godot points at it)
## and an explicit AudioServer.set_bus_layout(load(...)).
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_bus_layout.gd

const LAYOUT_PATH := "res://default_bus_layout.tres"

## bus name -> expected send (parent)
const EXPECTED := {
	&"Master": &"",
	&"Music": &"Master",
	&"SFX": &"Master",
	&"SFX_World": &"SFX",
	&"Weapons": &"SFX",
	&"Vehicles": &"SFX",
	&"Voice": &"Master",
	&"Voice_Advisor": &"Voice",
	&"Voice_PA": &"Voice",
	&"Voice_Barks": &"Voice",
	&"UI": &"Master",
	&"Ambient": &"Master",
	&"Music_Synthwave": &"Music",
	&"Voice_Aurelius": &"Voice",
}

var _fails: int = 0
var _passes: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("--- startup layout (project default) ---")
	_verify("startup")
	var layout: Resource = load(LAYOUT_PATH)
	_check(layout != null and layout is AudioBusLayout, "layout loads as AudioBusLayout")
	if layout is AudioBusLayout:
		AudioServer.set_bus_layout(layout)
		print("--- explicit set_bus_layout ---")
		_verify("explicit")
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)


func _find_effects(bus_name: StringName, cls: String) -> Array:
	var out: Array = []
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return out
	for i in AudioServer.get_bus_effect_count(idx):
		var fx := AudioServer.get_bus_effect(idx, i)
		if fx != null and fx.is_class(cls):
			out.append(fx)
	return out


func _verify(tag: String) -> void:
	_check(AudioServer.bus_count == EXPECTED.size(), "%s: bus count %d == %d" % [tag, AudioServer.bus_count, EXPECTED.size()])
	_check(AudioServer.get_bus_name(0) == "Master", "%s: bus 0 is Master" % tag)
	for bus_name: StringName in EXPECTED.keys():
		var idx := AudioServer.get_bus_index(bus_name)
		_check(idx >= 0, "%s: bus %s exists" % [tag, bus_name])
		if idx <= 0:
			continue
		var send: StringName = AudioServer.get_bus_send(idx)
		_check(send == EXPECTED[bus_name], "%s: %s sends to %s (got %s)" % [tag, bus_name, EXPECTED[bus_name], send])
		# Godot only routes to earlier buses; also guarantees sidechain sources are processed first.
		var parent_idx := AudioServer.get_bus_index(send)
		_check(parent_idx >= 0 and parent_idx < idx, "%s: %s parent index %d < %d" % [tag, bus_name, parent_idx, idx])
		_check(not AudioServer.is_bus_mute(idx) and not AudioServer.is_bus_bypassing_effects(idx), "%s: %s not muted/bypassed by layout" % [tag, bus_name])

	# Exactly one sidechain compressor in the whole layout, on Music, keyed from Voice.
	var sidechains: Array = []
	for b in AudioServer.bus_count:
		for i in AudioServer.get_bus_effect_count(b):
			var fx := AudioServer.get_bus_effect(b, i)
			if fx is AudioEffectCompressor and String((fx as AudioEffectCompressor).sidechain) != "":
				sidechains.append([AudioServer.get_bus_name(b), fx])
	_check(sidechains.size() == 1, "%s: exactly one sidechain compressor (found %d)" % [tag, sidechains.size()])
	if sidechains.size() == 1:
		var c: AudioEffectCompressor = sidechains[0][1]
		_check(sidechains[0][0] == "Music", "%s: sidechain compressor lives on Music" % tag)
		_check(c.sidechain == &"Voice", "%s: sidechain key is Voice (got %s)" % [tag, c.sidechain])
		_check(is_equal_approx(c.threshold, -22.0), "%s: duck threshold -22 dB (got %.2f)" % [tag, c.threshold])
		_check(is_equal_approx(c.ratio, 4.0), "%s: duck ratio 4 (got %.2f)" % [tag, c.ratio])
		_check(is_equal_approx(c.release_ms, 350.0), "%s: duck release 350 ms (got %.1f)" % [tag, c.release_ms])
		# Godot caps attack_us at 2000 us (2 ms); the contract's 20 ms is not representable.
		_check(c.attack_us >= 1999.0, "%s: duck attack at Godot max 2000 us (got %.1f)" % [tag, c.attack_us])
	_check(_find_effects(&"Music", "AudioEffectCompressor").size() == 1, "%s: Music has exactly one compressor" % tag)
	_check(_find_effects(&"Music_Synthwave", "AudioEffectCompressor").is_empty(), "%s: legacy Music_Synthwave has no second duck" % tag)

	# Master: compressor then hard limiter as the LAST effect, ceiling ~ -0.3 dB.
	var midx := AudioServer.get_bus_index(&"Master")
	var mcount := AudioServer.get_bus_effect_count(midx)
	var lims := _find_effects(&"Master", "AudioEffectHardLimiter")
	_check(lims.size() == 1, "%s: Master has a HardLimiter" % tag)
	if lims.size() == 1:
		_check(absf((lims[0] as AudioEffectHardLimiter).ceiling_db + 0.3) < 0.01, "%s: Master ceiling -0.3 dB (got %.2f)" % [tag, (lims[0] as AudioEffectHardLimiter).ceiling_db])
		_check(AudioServer.get_bus_effect(midx, mcount - 1) == lims[0], "%s: limiter is the last effect on Master" % tag)
		_check(AudioServer.is_bus_effect_enabled(midx, mcount - 1), "%s: Master limiter enabled" % tag)
	var mcomp := _find_effects(&"Master", "AudioEffectCompressor")
	_check(mcomp.size() == 1 and (mcomp[0] as AudioEffectCompressor).ratio <= 2.5, "%s: Master has one gentle compressor" % tag)

	# SFX bus glue for 5 players firing.
	_check(_find_effects(&"SFX", "AudioEffectCompressor").size() == 1, "%s: SFX compressor" % tag)
	_check(_find_effects(&"SFX", "AudioEffectHardLimiter").size() == 1, "%s: SFX safety limiter" % tag)
	var rev := _find_effects(&"SFX_World", "AudioEffectReverb")
	_check(rev.size() == 1 and (rev[0] as AudioEffectReverb).wet <= 0.2, "%s: SFX_World modest reverb" % tag)
	_check(_find_effects(&"Vehicles", "AudioEffectLowShelfFilter").size() == 1 and _find_effects(&"Vehicles", "AudioEffectDistortion").size() == 1, "%s: Vehicles lowshelf + distortion" % tag)
	var vd := _find_effects(&"Vehicles", "AudioEffectDistortion")
	if vd.size() == 1:
		_check((vd[0] as AudioEffectDistortion).drive <= 0.15, "%s: Vehicles distortion subtle" % tag)
	# PA vocoder character.
	_check(_find_effects(&"Voice_PA", "AudioEffectBandPassFilter").size() == 1, "%s: Voice_PA bandpass" % tag)
	_check(_find_effects(&"Voice_PA", "AudioEffectDistortion").size() == 1, "%s: Voice_PA light distortion" % tag)
	_check(_find_effects(&"Voice_PA", "AudioEffectChorus").size() == 1, "%s: Voice_PA chorus" % tag)
	# UI must be dry.
	_check(AudioServer.get_bus_effect_count(AudioServer.get_bus_index(&"UI")) == 0, "%s: UI bus is dry" % tag)
	_check(_find_effects(&"UI", "AudioEffectReverb").is_empty() and _find_effects(&"Ambient", "AudioEffectReverb").is_empty(), "%s: no reverb on UI/Ambient" % tag)
