extends SceneTree
## BUS: BusController settings -> AudioServer. Standalone with a stub director + fake settings provider,
## plus the user://settings.cfg ConfigFile fallback, EventBus.settings_changed wiring, mute_unfocused.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_bus_settings.gd

const BusControllerScript := preload("res://audio/director/BusController.gd")
const TMP_CFG := "user://test_bus_settings_tmp.cfg"


class FakeSettings:
	extends RefCounted
	var data: Dictionary = {}
	func get_value(section: Variant, key: Variant, default: Variant = null) -> Variant:
		return data.get("%s/%s" % [section, key], default)


class StubVoiceManager:
	extends Node
	var chatter_calls: Array = []
	func set_chatter(mode: Variant) -> void:
		chatter_calls.append(str(mode))


class StubDirector:
	extends Node
	var music_calls: Array = []
	var vm: Node = null
	func set_music_enabled(on: bool) -> void:
		music_calls.append(on)
	func get_voice_manager() -> Object:
		return vm


class StubDirectorNoVM:
	extends Node
	var music_calls: Array = []
	func set_music_enabled(on: bool) -> void:
		music_calls.append(on)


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


func _db(bus: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))


func _muted(bus: StringName) -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index(bus))


func _db_ok(bus: StringName, lin: float) -> bool:
	return absf(_db(bus) - linear_to_db(lin)) < 0.01


func _run() -> void:
	# Let Settings' deferred apply_audio() run first so it can't overwrite us mid-test.
	for i in 3:
		await process_frame
	_check(AudioServer.get_bus_index(&"Music") >= 0, "layout has Music bus (prerequisite)")

	var director := StubDirector.new()
	director.name = "StubDirector"
	var vm := StubVoiceManager.new()
	director.vm = vm
	director.add_child(vm)
	var fake := FakeSettings.new()
	fake.data = {
		"audio/master": 0.8, "audio/music": 0.5, "audio/sfx": 0.9, "audio/voice": 1.0,
		"audio/ui": 0.3, "audio/ambient": 0.7, "audio/music_enabled": true,
		"audio/mute_unfocused": true, "audio/voice_chatter": "normal",
	}
	var bc: Node = BusControllerScript.new()
	bc.name = "BusController"
	bc.setup(director)
	bc.settings_provider = fake
	director.add_child(bc)
	root.add_child(director)
	await process_frame

	# 1) apply_from_settings -> db == linear_to_db
	bc.apply_from_settings()
	for pair in [[&"Master", 0.8], [&"Music", 0.5], [&"SFX", 0.9], [&"Voice", 1.0], [&"UI", 0.3], [&"Ambient", 0.7]]:
		_check(_db_ok(pair[0], pair[1]), "apply: %s db %.2f == linear_to_db(%.2f)=%.2f" % [pair[0], _db(pair[0]), pair[1], linear_to_db(pair[1])])
		_check(not _muted(pair[0]), "apply: %s unmuted" % pair[0])
	_check(director.music_calls.is_empty(), "apply at boot does NOT call set_music_enabled (director decides)")
	_check(vm.chatter_calls == ["normal"], "apply forwards voice_chatter to VoiceManager (got %s)" % [vm.chatter_calls])
	_check(is_equal_approx(bc.get_bus_linear(&"music"), 0.5) and is_equal_approx(bc.get_bus_linear(&"Music"), 0.5), "get_bus_linear by key and by name")

	# 2) settings_changed through EventBus
	var eb := root.get_node_or_null(^"EventBus")
	var have_eb := eb != null and eb.has_signal(&"settings_changed")
	_check(have_eb, "EventBus.settings_changed exists (autoload)")
	var emit := func(k: StringName, v: Variant) -> void:
		fake.data["audio/%s" % k] = v
		if have_eb:
			eb.emit_signal(&"settings_changed", &"audio", k, v)
		else:
			bc.on_settings_changed(&"audio", k, v)
	emit.call(&"sfx", 0.25)
	_check(_db_ok(&"SFX", 0.25), "settings_changed sfx=0.25 -> %.2f dB" % _db(&"SFX"))
	emit.call(&"voice", 0.6)
	_check(_db_ok(&"Voice", 0.6), "settings_changed voice=0.6 -> %.2f dB" % _db(&"Voice"))
	emit.call(&"ambient", 0.0)
	_check(_muted(&"Ambient") and _db(&"Ambient") <= -79.9, "ambient=0 -> muted, -80 dB")
	emit.call(&"ambient", 0.4)
	_check(not _muted(&"Ambient") and _db_ok(&"Ambient", 0.4), "ambient back to 0.4 -> unmuted")
	emit.call(&"master", 0.0)
	_check(_muted(&"Master"), "master=0 -> Master muted")
	emit.call(&"master", 1.0)
	_check(not _muted(&"Master") and _db_ok(&"Master", 1.0), "master=1 -> 0 dB unmuted")
	if have_eb:
		eb.emit_signal(&"settings_changed", &"video", &"sfx", 0.0)
		_check(not _muted(&"SFX"), "non-audio section ignored")

	# 3) music_enabled forwarded (deduped) + Music bus mute mirrors Settings
	emit.call(&"music_enabled", false)
	_check(director.music_calls == [false], "music_enabled=false forwarded once (got %s)" % [director.music_calls])
	_check(_muted(&"Music"), "music_enabled=false -> Music bus muted")
	emit.call(&"music_enabled", false)
	_check(director.music_calls == [false], "duplicate music_enabled=false not re-forwarded")
	emit.call(&"music", 0.9)
	_check(_muted(&"Music") and _db_ok(&"Music", 0.9), "music volume change while disabled keeps mute, updates db")
	emit.call(&"music_enabled", true)
	_check(director.music_calls == [false, true], "music_enabled=true forwarded (got %s)" % [director.music_calls])
	_check(not _muted(&"Music"), "music_enabled=true -> Music unmuted")

	# 4) voice_chatter forwarded
	emit.call(&"voice_chatter", "rare")
	_check(vm.chatter_calls.back() == "rare", "voice_chatter=rare forwarded to VoiceManager")

	# 5) user mute
	bc.set_bus_mute(&"UI", true)
	_check(_muted(&"UI"), "set_bus_mute(UI, true)")
	bc.set_bus_mute(&"ui", false)
	_check(not _muted(&"UI"), "set_bus_mute(ui key, false)")
	bc.set_bus_linear(&"Voice_PA", 0.5)
	_check(_db_ok(&"Voice_PA", 0.5), "set_bus_linear on a sub-bus by name")

	# 6) mute_unfocused via focus notifications
	bc.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_muted(&"Master") and bc.is_focus_muted(), "focus out + mute_unfocused -> Master muted")
	bc.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_check(not _muted(&"Master") and not bc.is_focus_muted(), "focus in -> Master unmuted")
	emit.call(&"mute_unfocused", false)
	bc.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not _muted(&"Master"), "focus out with mute_unfocused=false -> stays unmuted")
	bc.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)

	# 7) ConfigFile fallback (no Settings provider: controller not in tree, no override)
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", 0.5)
	cfg.set_value("audio", "music", 0.0)
	cfg.set_value("audio", "sfx", 0.35)
	cfg.set_value("audio", "music_enabled", true)
	_check(cfg.save(TMP_CFG) == OK, "wrote temp settings cfg")
	var bc2: Node = BusControllerScript.new()
	bc2.settings_path = TMP_CFG
	_check(is_equal_approx(float(bc2.get_setting(&"sfx", 1.0)), 0.35), "cfg fallback get_setting(sfx)")
	_check(is_equal_approx(float(bc2.get_setting(&"ui", null)), 0.8), "missing key -> contract default ui=0.8")
	_check(String(bc2.get_setting(&"voice_chatter", null)) == "normal", "missing key -> default voice_chatter")
	bc2.apply_from_settings()
	_check(_db_ok(&"Master", 0.5), "cfg fallback master=0.5 applied")
	_check(_db_ok(&"SFX", 0.35), "cfg fallback sfx=0.35 applied")
	_check(_muted(&"Music") and _db(&"Music") <= -79.9, "cfg fallback music=0 -> muted")
	_check(_db_ok(&"UI", 0.8) and _db_ok(&"Ambient", 0.7), "cfg fallback defaults for missing keys")
	bc2.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_CFG))

	# 8) director stub without get_voice_manager: falls back to child named VoiceManager
	var d2 := StubDirectorNoVM.new()
	var vm2 := StubVoiceManager.new()
	vm2.name = "VoiceManager"
	d2.add_child(vm2)
	var bc3: Node = BusControllerScript.new()
	bc3.setup(d2)
	bc3.on_settings_changed(&"audio", &"voice_chatter", "off")
	_check(vm2.chatter_calls == ["off"], "voice_chatter falls back to director child 'VoiceManager' (got %s)" % [vm2.chatter_calls])
	bc3.on_settings_changed(&"audio", &"music_enabled", false)
	_check(d2.music_calls == [false], "music_enabled forwarded to director without VoiceManager getter")
	bc3.free()
	d2.free()
	# restore Music for anyone running after us in the same process
	bc.on_settings_changed(&"audio", &"music_enabled", true)

	director.queue_free()
	await process_frame
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
