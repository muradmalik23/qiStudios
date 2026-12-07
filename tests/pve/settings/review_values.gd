extends "res://tests/pve/settings/helpers/settings_test_base.gd"
## Adversarial review: garbage values, corrupt file, runtime actions, music-off persistence.


func run_tests() -> void:
	test_name = "review_values"
	use_temp_config("vals")
	var added := ensure_buses()

	# ---- garbage values
	var k := InputEventKey.new()
	k.physical_keycode = KEY_K
	var kd: Dictionary = S.call("event_to_dict", k)
	info("event_to_dict(KEY_K) = %s" % str(kd))
	var bogus_mouse: Dictionary = {}
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	bogus_mouse = S.call("event_to_dict", mb)
	info("event_to_dict(LMB) = %s" % str(bogus_mouse))
	for key: Variant in bogus_mouse.keys():
		if typeof(bogus_mouse[key]) == TYPE_INT and int(bogus_mouse[key]) == MOUSE_BUTTON_LEFT:
			bogus_mouse[key] = 999
	var p: String = temp_path("garbage")
	write_cfg(p, {
		"audio/music_enabled": "nope",
		"audio/master_volume": 1e9,
		"audio/music_volume": -5,
		"video/fps_cap": "abc",
		"video/resolution": "99999x99999",
		"video/window_mode": 42,
		"video/fov": NAN,
		"gameplay/mouse_sensitivity": 1e9,
		"accessibility/crosshair_color": "zzz",
		"network/player_name": "[b]\u0001\u0007BOOM[/b]" + "x".repeat(300),
		"controls/bindings": {"jump": [bogus_mouse, {}], "zz_runtime": [kd, {}], "fire_primary": "garbage"},
		"bogus_section/bogus": 1,
	})
	var rep: Variant = S.call("load_settings", p)
	info("load report: %s" % str(rep))
	S.call("apply_all")
	await wait_frames(2)
	for path: String in ["audio/music_enabled", "audio/master_volume", "audio/music_volume", "video/fps_cap", "video/resolution", "video/window_mode", "video/fov", "gameplay/mouse_sensitivity", "accessibility/crosshair_color", "network/player_name"]:
		var parts := path.split("/")
		var v: Variant = S.call("get_value", parts[0], parts[1])
		info("after garbage load %s = %s [%s]" % [path, str(v).left(80), type_string(typeof(v))])
	var jump_ev: Array = InputMap.action_get_events(&"jump") if InputMap.has_action(&"jump") else []
	info("jump events after bogus mouse 999: %s" % str(jump_ev.map(func(e: InputEvent) -> String: return e.as_text() + "/" + e.get_class())))
	var has999: bool = false
	for e: InputEvent in jump_ev:
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index > 9:
			has999 = true
	check(not has999, "invalid mouse button index (999) rejected from bindings")

	# ---- runtime action
	check(not InputMap.has_action(&"zz_runtime"), "zz_runtime absent before add")
	InputMap.add_action(&"zz_runtime")
	var dk := InputEventKey.new()
	dk.physical_keycode = KEY_J
	InputMap.action_add_event(&"zz_runtime", dk)
	if S.has_method("refresh_action_defaults"):
		S.call("refresh_action_defaults")
	await wait_frames(1)
	var zz_ev: Array = InputMap.action_get_events(&"zz_runtime")
	info("zz_runtime events after runtime add: %s" % str(zz_ev.map(func(e: InputEvent) -> String: return e.as_text())))
	var got_k: bool = false
	for e2: InputEvent in zz_ev:
		if e2 is InputEventKey and (e2 as InputEventKey).physical_keycode == KEY_K:
			got_k = true
	check(got_k, "saved override for runtime-added action is applied")
	InputMap.erase_action(&"zz_runtime")
	# rebinding another action now drops zz_runtime from saved overrides?
	use_temp_config("vals2")
	write_cfg(temp_path("vals3"), {"controls/bindings": {"zz_runtime": [kd, {}]}})
	S.call("load_settings", temp_path("vals3"))
	S.call("apply_all")
	var nk := InputEventKey.new()
	nk.physical_keycode = KEY_F8
	S.call("set_binding_slot", &"jump", 1, nk, false)
	var b: Variant = S.call("get_value", "controls", "bindings")
	info("bindings after rebinding jump: keys=%s" % str((b as Dictionary).keys() if b is Dictionary else b))
	check(b is Dictionary and (b as Dictionary).has("zz_runtime"), "override for not-yet-registered action survives another rebind")

	# ---- corrupt syntax
	var cp: String = temp_path("corrupt")
	delete_config_files(cp)
	var f := FileAccess.open(cp, FileAccess.WRITE)
	f.store_string("[audio]\nmusic_enabled=false\nmaster_volume=0.3\n[video]\nfov=95 oops this is broken\n")
	f.close()
	var crep: Variant = S.call("load_settings", cp)
	info("corrupt load report: %s" % str(crep))
	info("music_enabled after corrupt load: %s ; .corrupt exists=%s" % [str(S.call("get_value", "audio", "music_enabled")), FileAccess.file_exists(cp + ".corrupt")])
	check(S.call("get_value", "audio", "music_enabled") == false, "one bad line does not discard the player's music OFF choice")

	# ---- music off persistence & bus
	var mp: String = temp_path("music")
	write_cfg(mp, {"audio/music_enabled": false})
	S.call("load_settings", mp)
	S.call("apply_all")
	if S.has_method("apply_audio"):
		S.call("apply_audio")
	await wait_frames(2)
	var mi: int = AudioServer.get_bus_index("Music")
	check(mi >= 0 and AudioServer.is_bus_mute(mi), "Music bus muted when music_enabled=false")
	var ad: Node = root.get_node_or_null(^"/root/AudioDirector")
	if ad != null and ad.has_method("is_music_enabled"):
		check(not bool(ad.call("is_music_enabled")), "AudioDirector reports music disabled")
	# Try reset audio section: does music come back on silently?
	if S.has_method("reset_section"):
		S.call("reset_section", "audio")
		await wait_frames(1)
		info("after reset_section(audio): music_enabled=%s bus_mute=%s" % [str(S.call("get_value", "audio", "music_enabled")), AudioServer.is_bus_mute(mi)])
	if not added.is_empty():
		remove_buses(added)
