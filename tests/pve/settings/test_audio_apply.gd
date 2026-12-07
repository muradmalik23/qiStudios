extends "res://tests/pve/settings/helpers/settings_test_base.gd"
## Settings -> AudioServer: per-bus volume, mute at 0, master, missing-bus guard,
## mute-when-unfocused via focus notifications.
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/settings/test_audio_apply.gd

const KEYS: Array = ["master", "music", "sfx", "voice", "ui", "ambient"]


func _init() -> void:
	test_name = "audio_apply"


func _db(bus_name: String) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus_name))


func _muted(bus_name: String) -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index(bus_name))


## Real focus changes are propagated to EVERY node (Settings and the Audio team's BusController
## both track focus), so simulate them the same way.
func _focus(focused: bool) -> void:
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN if focused else Node.NOTIFICATION_APPLICATION_FOCUS_OUT)


func run_tests() -> void:
	var added: Array[String] = ensure_buses()
	use_temp_config("main")
	S.call(&"apply_all")
	var map: Dictionary = S.get(&"AUDIO_BUS_KEYS")
	check(map is Dictionary and map.size() == 6, "AUDIO_BUS_KEYS readable via Object.get (AudioTab._preview relies on it)")

	# Every bus follows its key.
	var vals: Dictionary = {"master": 0.9, "music": 0.25, "sfx": 0.5, "voice": 0.75, "ui": 0.4, "ambient": 0.6}
	for k: String in KEYS:
		S.call(&"set_value", "audio", k, vals[k])
		var bus: String = String(map[StringName(k)])
		check_near(_db(bus), linear_to_db(float(vals[k])), 0.01, "audio/%s %.2f -> %s bus dB" % [k, vals[k], bus])
		check(not _muted(bus), "%s bus not muted at %.2f" % [bus, vals[k]])
	check_near(_db("Music"), linear_to_db(0.25), 0.01, "music 0.25 -> %.2f dB" % linear_to_db(0.25))

	# 0 -> muted (and floor dB).
	for k2: String in KEYS:
		var bus2: String = String(map[StringName(k2)])
		S.call(&"set_value", "audio", k2, 0.0)
		check(_muted(bus2), "audio/%s 0 -> %s muted" % [k2, bus2])
		check(_db(bus2) <= -79.0, "audio/%s 0 -> %s at floor dB (%.1f)" % [k2, bus2, _db(bus2)])
		S.call(&"set_value", "audio", k2, vals[k2])
		check(not _muted(bus2), "audio/%s back to %.2f -> unmuted" % [k2, vals[k2]])

	# Live preview path (persist=false) still applies immediately.
	S.call(&"set_value", "audio", "sfx", 0.2, false)
	check_near(_db("SFX"), linear_to_db(0.2), 0.01, "persist=false preview applies to bus immediately")
	S.call(&"set_value", "audio", "sfx", 0.2, true)

	# Missing bus: temporarily rename Ambient.
	var amb_idx: int = AudioServer.get_bus_index("Ambient")
	AudioServer.set_bus_name(amb_idx, "Ambient_renamed_by_test")
	check_eq(int(S.call(&"get_bus_index", &"ambient")), -1, "renamed bus -> get_bus_index -1")
	var ok: bool = S.call(&"set_value", "audio", "ambient", 0.3)
	check(ok, "set_value on missing bus stores value without crashing")
	check_eq(S.call(&"get_value", "audio", "ambient"), 0.3, "missing-bus value still stored")
	S.call(&"apply_all")
	S.call(&"apply_audio")
	check(true, "apply_all/apply_audio with a missing bus did not crash")
	AudioServer.set_bus_name(amb_idx, "Ambient")
	S.call(&"apply_audio")
	check_near(_db("Ambient"), linear_to_db(0.3), 0.01, "apply_audio after bus (re)appears applies stored value")

	# mute_unfocused
	S.call(&"set_value", "audio", "mute_unfocused", false)
	_focus(false)
	check(not _muted("Master"), "focus out with mute_unfocused=false -> Master audible")
	_focus(true)
	S.call(&"set_value", "audio", "mute_unfocused", true)
	_focus(false)
	check(_muted("Master"), "focus out with mute_unfocused=true -> Master muted")
	S.call(&"set_value", "audio", "master", 0.5)
	check(_muted("Master"), "changing master volume while unfocused keeps Master muted")
	_focus(true)
	check(not _muted("Master"), "focus in -> Master unmuted")
	check_near(_db("Master"), linear_to_db(0.5), 0.01, "focus in restores master volume")
	_focus(false)
	S.call(&"set_value", "audio", "mute_unfocused", false)
	check(not _muted("Master"), "disabling mute_unfocused while unfocused unmutes immediately")
	_focus(true)
	# Master at 0 stays muted after focus in.
	S.call(&"set_value", "audio", "mute_unfocused", true)
	S.call(&"set_value", "audio", "master", 0.0)
	_focus(false)
	_focus(true)
	check(_muted("Master"), "master 0 stays muted after focus round-trip")

	# reset_section audio restores defaults on buses.
	S.call(&"reset_section", "audio")
	check_near(_db("Music"), linear_to_db(float(S.call(&"get_default", "audio", "music"))), 0.01, "reset_section(audio) re-applies default music dB")
	check(not _muted("Master"), "reset_section(audio) unmutes master")

	# Sub-buses owned by the Audio team must not be touched by Settings.
	var sub: int = AudioServer.get_bus_index("Weapons")
	if sub >= 0:
		var before: float = AudioServer.get_bus_volume_db(sub)
		S.call(&"apply_all")
		check_near(AudioServer.get_bus_volume_db(sub), before, 0.001, "apply_all leaves Audio-team sub-bus 'Weapons' untouched")
	remove_buses(added)
