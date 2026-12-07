extends "res://tests/pve/settings/helpers/settings_test_base.gd"
## Music on/off: Settings -> AudioDirector.set_music_enabled + Music bus mute, at runtime
## and at boot; re-entrancy safety; real /root/AudioDirector state when it exposes a getter.
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/settings/test_music_toggle.gd


class FakeDirector:
	extends RefCounted
	var calls: Array = []
	func set_music_enabled(on: bool) -> void:
		calls.append(on)


## Writes back to Settings (what a naive AudioDirector might do) — must not loop.
class WriteBackDirector:
	extends RefCounted
	var settings: Node
	var depth: int = 0
	var max_depth: int = 0
	var calls: int = 0
	func set_music_enabled(on: bool) -> void:
		calls += 1
		depth += 1
		max_depth = maxi(max_depth, depth)
		if depth < 6:
			settings.call(&"set_value", "audio", "music_enabled", on)
		depth -= 1


## Calls Settings.apply_audio() from inside set_music_enabled — recursion guard check.
class ReapplyDirector:
	extends RefCounted
	var settings: Node
	var depth: int = 0
	var max_depth: int = 0
	func set_music_enabled(_on: bool) -> void:
		depth += 1
		max_depth = maxi(max_depth, depth)
		if depth < 6:  # bail out ourselves so an unguarded Settings can't stack-overflow the test
			settings.call(&"apply_audio")
		depth -= 1


func _init() -> void:
	test_name = "music_toggle"


func _music_muted() -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index("Music"))


func run_tests() -> void:
	var added: Array[String] = ensure_buses()
	use_temp_config("main")
	var fake := FakeDirector.new()
	S.set(&"audio_director_override", fake)
	S.call(&"set_value", "audio", "music", 0.6)
	S.call(&"set_value", "audio", "music_enabled", true)
	S.call(&"apply_all")
	check(not _music_muted(), "music enabled + volume 0.6 -> Music bus audible")

	fake.calls.clear()
	S.call(&"set_value", "audio", "music_enabled", false)
	check(not fake.calls.is_empty() and fake.calls.back() == false, "toggle off -> AudioDirector.set_music_enabled(false) (calls %s)" % str(fake.calls))
	check(_music_muted(), "toggle off -> Music bus muted")
	check_eq(S.call(&"get_value", "audio", "music"), 0.6, "toggle off keeps the music volume value")
	S.call(&"set_value", "audio", "music", 0.8)
	check(_music_muted(), "moving music slider while music disabled keeps bus muted")

	fake.calls.clear()
	S.call(&"set_value", "audio", "music_enabled", true)
	check(not fake.calls.is_empty() and fake.calls.back() == true, "toggle on -> set_music_enabled(true) (calls %s)" % str(fake.calls))
	check(not _music_muted(), "toggle on with volume > 0 -> Music bus unmuted")
	check_near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), linear_to_db(0.8), 0.01, "toggle on restores music dB")

	S.call(&"set_value", "audio", "music", 0.0)
	check(_music_muted(), "music enabled but volume 0 -> still muted")
	S.call(&"set_value", "audio", "music", 0.6)

	# Toggle persists.
	S.call(&"set_value", "audio", "music_enabled", false)
	S.call(&"save_now")
	var cfg := read_cfg(temp_path("main"))
	check(cfg != null and cfg.get_value("audio", "music_enabled", true) == false, "music_enabled=false persisted to disk")

	# Boot path: file says music off -> apply_all tells the director false (never true).
	var bp: String = temp_path("boot")
	write_cfg(bp, {"meta/version": 2, "audio/music_enabled": false, "audio/music": 0.7})
	S.call(&"load_settings", bp)
	fake.calls.clear()
	S.call(&"apply_all")
	check(fake.calls.has(false) and not fake.calls.has(true), "boot apply_all with music off -> director only told false (%s)" % str(fake.calls))
	check(_music_muted(), "boot with music off -> Music bus muted")

	# Fresh instance boot (exact _ready path) with the override set before entering the tree.
	var fake2 := FakeDirector.new()
	var scr: GDScript = load("res://autoload/Settings.gd")
	var inst: Node = scr.new()
	inst.set(&"config_path", bp)
	inst.set(&"audio_director_override", fake2)
	inst.name = "SettingsBootProbe"
	root.add_child(inst)
	track_node(inst)
	await process_frame
	await process_frame  # deferred dependents
	check(fake2.calls.has(false) and not fake2.calls.has(true), "fresh Settings _ready (+deferred) with music off -> director told false only (%s)" % str(fake2.calls))
	inst.queue_free()
	_extra_nodes.erase(inst)
	await process_frame
	S.call(&"load_settings", temp_path("main"))
	S.call(&"apply_all")

	# Regression (lead fix): "Reset Audio" restores volumes but never re-enables music.
	S.set(&"audio_director_override", fake)
	S.call(&"set_value", "audio", "music", 0.3)
	S.call(&"set_value", "audio", "master", 0.4)
	S.call(&"set_value", "audio", "music_enabled", false)
	fake.calls.clear()
	S.call(&"reset_section", "audio")
	check_eq(S.call(&"get_value", "audio", "music_enabled"), false, "reset_section(audio) keeps music_enabled=false")
	check(_music_muted(), "reset_section(audio) with music off -> Music bus stays muted")
	check(not fake.calls.has(true), "reset_section(audio) never tells director true (%s)" % str(fake.calls))
	check_eq(S.call(&"get_value", "audio", "music"), S.call(&"get_default", "audio", "music"), "reset_section(audio) restores music volume default")
	check_eq(S.call(&"get_value", "audio", "master"), S.call(&"get_default", "audio", "master"), "reset_section(audio) restores master default")
	S.call(&"save_now")
	var rc := read_cfg(temp_path("main"))
	check(rc != null and rc.get_value("audio", "music_enabled", true) == false, "music_enabled=false still on disk after reset_section(audio)")
	# Through the menu: Audio tab Reset (reset_current_tab) behaves the same.
	var menu: Control = S.call(&"open_menu", null)
	if menu != null:
		await wait_frames(2)
		menu.call(&"open_tab", &"audio")
		await process_frame
		fake.calls.clear()
		menu.call(&"reset_current_tab")
		check_eq(S.call(&"get_value", "audio", "music_enabled"), false, "menu Audio tab Reset keeps music_enabled=false")
		check(_music_muted() and not fake.calls.has(true), "menu Audio tab Reset keeps Music bus muted (calls %s)" % str(fake.calls))
		var at: Control = menu.call(&"get_tab_node", &"audio")
		if at != null and at.has_method(&"get_row"):
			var row: Dictionary = at.call(&"get_row", "music_enabled")
			if row.get("button") is BaseButton:
				check(not (row["button"] as BaseButton).button_pressed, "Audio tab Music toggle shows OFF after Reset")
		S.call(&"close_menu")
		await wait_frames(2)
	S.call(&"set_value", "audio", "music_enabled", true)
	S.call(&"set_value", "audio", "music", 0.6)

	# Re-entrancy: director that writes back to Settings.
	var wb := WriteBackDirector.new()
	wb.settings = S
	S.set(&"audio_director_override", wb)
	S.call(&"set_value", "audio", "music_enabled", true)
	S.call(&"set_value", "audio", "music_enabled", false)
	check(wb.max_depth <= 1, "director writing back to Settings does not recurse (max depth %d)" % wb.max_depth)
	check_eq(S.call(&"get_value", "audio", "music_enabled"), false, "write-back director leaves final value false")

	# Re-entrancy: director that calls Settings.apply_audio() from set_music_enabled.
	var ra := ReapplyDirector.new()
	ra.settings = S
	S.set(&"audio_director_override", ra)
	S.call(&"set_value", "audio", "music_enabled", true)
	if ra.max_depth <= 1:
		check(true, "director calling apply_audio() inside set_music_enabled does not recurse")
	else:
		check(false, "director calling Settings.apply_audio() inside set_music_enabled recurses (depth %d; real director would stack-overflow) - add a re-entrancy guard in _apply_music_enabled" % ra.max_depth)

	# Real AudioDirector.
	S.set(&"audio_director_override", null)
	var ad: Node = root.get_node_or_null(^"/root/AudioDirector")
	if ad == null:
		info("no /root/AudioDirector autoload in this run")
	else:
		check(ad.has_method(&"set_music_enabled"), "real AudioDirector has set_music_enabled")
		var getter: Callable = Callable()
		for m: StringName in [&"is_music_enabled", &"get_music_enabled"]:
			if ad.has_method(m):
				getter = Callable(ad, m)
				break
		var prop: StringName = &""
		if not getter.is_valid():
			for pn: StringName in [&"music_enabled", &"_music_enabled"]:
				if ad.get(pn) is bool:
					prop = pn
					break
		if not getter.is_valid() and prop == &"":
			info("real AudioDirector exposes no music-enabled getter (is_music_enabled()/music_enabled) - cannot verify its state; it is probably still the Foundation stub")
		else:
			var read := func() -> bool: return bool(getter.call()) if getter.is_valid() else bool(ad.get(prop))
			S.call(&"set_value", "audio", "music_enabled", false)
			check(read.call() == false, "real AudioDirector reports music disabled after toggle off")
			S.call(&"set_value", "audio", "music_enabled", true)
			check(read.call() == true, "real AudioDirector reports music enabled after toggle on")
	remove_buses(added)
