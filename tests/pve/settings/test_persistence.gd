extends "res://tests/pve/settings/helpers/settings_test_base.gd"
## Settings persistence: defaults, round trip, fresh-instance reload, validation,
## migration v0/v1, corrupt-file recovery, debounce + atomic save.
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/settings/test_persistence.gd


func _init() -> void:
	test_name = "persistence"


func run_tests() -> void:
	await _test_defaults_created()
	await _test_round_trip_and_fresh_instance()
	_test_validation_file()
	_test_validation_api()
	_test_migration_v0()
	_test_migration_v1()
	_test_corrupt()
	_test_orphan_bindings()
	_test_dict_to_event_garbage()
	await _test_debounce()


func _schema() -> Dictionary:
	return S.get(&"SCHEMA")


func _test_defaults_created() -> void:
	var p: String = temp_path("defaults")
	var report: Dictionary = use_temp_config("defaults")
	check(bool(report.get("created", false)), "missing file -> report.created")
	check(FileAccess.file_exists(p), "missing file -> defaults written to disk")
	var cfg := read_cfg(p)
	check(cfg != null, "created file parses")
	if cfg == null:
		return
	check_eq(int(cfg.get_value("meta", "version", -1)), int(S.get(&"SCHEMA_VERSION")), "created file meta/version")
	var bad: Array = []
	var schema: Dictionary = _schema()
	for s: String in schema.keys():
		for k: String in (schema[s] as Dictionary).keys():
			var def: Variant = S.call(&"get_default", s, k)
			if S.call(&"get_value", s, k) != def:
				bad.append("%s/%s live" % [s, k])
			if not cfg.has_section_key(s, k) or cfg.get_value(s, k) != def:
				bad.append("%s/%s file" % [s, k])
	check(bad.is_empty(), "every schema key == default in memory and on disk %s" % (str(bad) if not bad.is_empty() else ""))


func _pick_rebind_action() -> StringName:
	var acts: Array = S.call(&"get_rebindable_actions")
	for a: Variant in acts:
		var s := String(a)
		if not s.begins_with("vehicle_") and S.call(&"get_action_context", a) == &"foot":
			return a
	return acts[0] if not acts.is_empty() else &""


const CROSSHAIR_SET: Dictionary = {
	"style": "dot", "color": "ff00ff", "size": 12.0, "gap": 6.0, "thickness": 3.0,
	"outline": false, "outline_thickness": 2.0, "opacity": 0.75, "center_dot": true,
}


func _apply_sample_values() -> Dictionary:
	## Returns expected {"s/k": value} after setting.
	var exp: Dictionary = {
		"audio/master": 0.7, "audio/music": 0.33, "audio/sfx": 0.5, "audio/music_enabled": false,
		"audio/mute_unfocused": true, "audio/voice_chatter": "rare",
		"video/window_mode": "windowed", "video/resolution": "1920x1080", "video/vsync": "off",
		"video/fps_cap": 144, "video/fov": 100.0, "video/render_scale": 0.75, "video/upscaler": "fsr1",
		"video/brightness": 1.2, "video/preset": "high",
		"controls/sens": 2.25, "controls/ads_sens": 0.5, "controls/invert_y": true, "controls/stick_deadzone": 0.3,
		"gameplay/hud_scale": 1.25, "gameplay/damage_numbers": false, "gameplay/show_fps": true,
		"accessibility/colorblind": "deutan", "accessibility/colorblind_strength": 0.5,
		"accessibility/subtitle_size": "large", "accessibility/reduce_shake": true,
		"network/player_name": "Tester", "network/last_ip": "10.0.0.5",
	}
	for path: String in exp.keys():
		var parts: PackedStringArray = path.split("/")
		S.call(&"set_value", parts[0], parts[1], exp[path])
	S.call(&"set_value", "gameplay", "crosshair", CROSSHAIR_SET.duplicate())
	S.call(&"set_subvalue", "gameplay", "crosshair", "gap", 7.5)
	var ch: Dictionary = CROSSHAIR_SET.duplicate()
	ch["gap"] = 7.5
	exp["gameplay/crosshair"] = ch
	return exp


func _test_round_trip_and_fresh_instance() -> void:
	var p: String = temp_path("roundtrip")
	use_temp_config("roundtrip")
	var exp: Dictionary = _apply_sample_values()
	# Live values
	var live_bad: Array = []
	for path: String in exp.keys():
		var parts: PackedStringArray = path.split("/")
		if S.call(&"get_value", parts[0], parts[1]) != exp[path]:
			live_bad.append("%s=%s" % [path, str(S.call(&"get_value", parts[0], parts[1]))])
	check(live_bad.is_empty(), "set_value stores every sample value %s" % (str(live_bad) if not live_bad.is_empty() else ""))
	# Binding
	var act: StringName = _pick_rebind_action()
	var bound_ok: bool = false
	if act != &"":
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_F9
		S.call(&"set_binding_slot", act, 1, ev, true)
		var slots: Array = S.call(&"get_binding_slots", act)
		bound_ok = slots[1] != null and S.call(&"events_match", slots[1], ev)
		check(bound_ok, "set_binding_slot(%s, 1, F9) applied to InputMap" % act)
	else:
		info("no rebindable actions; binding round trip skipped")
	var bindings_live: Dictionary = S.call(&"get_value", "controls", "bindings")
	if act != &"":
		check(bindings_live.has(String(act)), "controls/bindings override stored for %s" % act)
	var err: int = S.call(&"save_now")
	check_eq(err, OK, "save_now returns OK")
	check(not FileAccess.file_exists(p + ".tmp"), "atomic save leaves no .tmp file")
	var cfg := read_cfg(p)
	check(cfg != null, "saved file parses")
	if cfg != null:
		var file_bad: Array = []
		for path2: String in exp.keys():
			var parts2: PackedStringArray = path2.split("/")
			var v: Variant = cfg.get_value(parts2[0], parts2[1], null)
			if v != exp[path2]:
				file_bad.append("%s=%s" % [path2, str(v)])
		check(file_bad.is_empty(), "new ConfigFile sees every saved value %s" % (str(file_bad) if not file_bad.is_empty() else ""))
		if act != &"":
			var fb: Variant = cfg.get_value("controls", "bindings", {})
			check(fb is Dictionary and (fb as Dictionary).has(String(act)), "bindings dict persisted to file")
			if fb is Dictionary and (fb as Dictionary).has(String(act)):
				var ser: Array = (fb as Dictionary)[String(act)]
				check(ser.size() == 3 and ser[1] is Dictionary and int((ser[1] as Dictionary).get("code", 0)) == KEY_F9,
					"bindings slot 1 serialized as key F9 (%s)" % str(ser))
	# Fresh instance reads identical values.
	var scr: GDScript = load("res://autoload/Settings.gd")
	var inst: Node = scr.new()
	inst.set(&"config_path", p)  # BEFORE add_child: _ready loads config_path
	inst.name = "SettingsVerify"
	root.add_child(inst)
	track_node(inst)
	await process_frame
	var rep: Dictionary = inst.call(&"get_last_load_report")
	check(not bool(rep.get("created", true)) and not bool(rep.get("corrupt", true)), "fresh instance loaded existing file (report %s)" % str(rep))
	check((rep.get("fixed", []) as Array).is_empty(), "fresh instance: nothing needed fixing (%s)" % str(rep.get("fixed", [])))
	var diff: Array = []
	var schema: Dictionary = _schema()
	for s: String in schema.keys():
		for k: String in (schema[s] as Dictionary).keys():
			var a: Variant = S.call(&"get_value", s, k)
			var b: Variant = inst.call(&"get_value", s, k)
			if typeof(a) != typeof(b) or a != b:
				diff.append("%s/%s live=%s fresh=%s" % [s, k, str(a), str(b)])
	check(diff.is_empty(), "fresh Settings instance restores identical values for all keys %s" % (str(diff) if not diff.is_empty() else ""))
	var rep2: Dictionary = inst.call(&"load_settings", p)
	check(not bool(rep2.get("created", true)) and int(rep2.get("migrated_from", 0)) == -1, "explicit load_settings(path) on fresh instance: no create/migrate")
	inst.queue_free()
	_extra_nodes.erase(inst)
	await process_frame
	if act != &"":
		S.call(&"reset_bindings")
		var slots2: Array = S.call(&"get_binding_slots", act)
		var def_slots: Array = S.call(&"get_default_binding_slots", act)
		check(S.call(&"_slots_equal", slots2, def_slots), "reset_bindings restores defaults for %s" % act)
		check((S.call(&"get_value", "controls", "bindings") as Dictionary).is_empty(), "reset_bindings clears stored overrides")


func _test_validation_file() -> void:
	var p: String = temp_path("validate")
	write_cfg(p, {
		"meta/version": 2,
		"audio/music": 5.0,
		"audio/sfx": -3,
		"audio/voice": "0.25",
		"audio/music_enabled": "off",
		"audio/subtitles": 0,
		"video/fov": 500.0,
		"video/window_mode": "banana",
		"video/vsync": 42,
		"video/fps_cap": 100,
		"video/resolution": [1, 2],
		"controls/sens": "abc",
		"controls/invert_y": "yes",
		"gameplay/crosshair": {"style": "bogus", "size": 100.0, "color": "#ABCDEF", "extra": 1},
		"accessibility/colorblind": "TRITAN",
		"network/player_name": "[b]Evil[/b]   Name\twith a very long tail",
		"audio/future_key": 7,
		"modding/flag": "keep-me",
	})
	var report: Dictionary = S.call(&"load_settings", p)
	var g := func(s: String, k: String) -> Variant: return S.call(&"get_value", s, k)
	check_eq(g.call("audio", "music"), 1.0, "out-of-range float clamped to max")
	check_eq(g.call("audio", "sfx"), 0.0, "negative int for float key clamped to min (as float)")
	check_eq(g.call("audio", "voice"), 0.25, "numeric string coerced to float")
	check_eq(g.call("audio", "music_enabled"), false, "string 'off' coerced to bool false")
	check_eq(g.call("audio", "subtitles"), false, "int 0 coerced to bool false")
	check_eq(g.call("video", "fov"), 120.0, "fov 500 clamped to 120")
	check_eq(g.call("video", "window_mode"), "borderless", "bad enum -> default")
	check_eq(g.call("video", "vsync"), "on", "wrong type for enum -> default")
	check_eq(g.call("video", "fps_cap"), 90, "fps_cap 100 snapped to nearest option")
	check_eq(g.call("video", "resolution"), "native", "array for string key -> default")
	check_eq(g.call("controls", "sens"), 1.0, "non-numeric string for float -> default")
	check_eq(g.call("controls", "invert_y"), true, "string 'yes' -> true")
	check_eq(g.call("accessibility", "colorblind"), "none", "enum is case-sensitive: 'TRITAN' -> default")
	var ch: Dictionary = g.call("gameplay", "crosshair")
	check_eq(ch.get("style"), "cross", "crosshair bad style -> default")
	check_eq(ch.get("size"), 40.0, "crosshair size clamped")
	check_eq(ch.get("color"), "abcdef", "crosshair color normalised (# stripped, lowercase)")
	check_eq(ch.get("gap"), 4.0, "crosshair missing field filled from default")
	info("crosshair unknown nested field 'extra' kept=%s (top-level unknown keys are preserved; nested are dropped by design)" % str(ch.has("extra")))
	var nm: String = g.call("network", "player_name")
	check(nm.length() <= 16 and not nm.contains("[") and not nm.contains("\t") and not nm.contains("  "), "player_name sanitized ('%s')" % nm)
	check_eq(g.call("audio", "future_key"), 7, "unknown key in known section preserved in memory")
	check_eq(g.call("modding", "flag"), "keep-me", "unknown section preserved in memory")
	var fixed: Array = report.get("fixed", [])
	check(fixed.has("audio/music") and fixed.has("video/window_mode") and not fixed.has("audio/future_key"), "load report lists fixed keys (%d)" % fixed.size())
	var cfg := read_cfg(p)
	check(cfg != null, "file rewritten after fixes parses")
	if cfg != null:
		check_eq(cfg.get_value("audio", "music", null), 1.0, "rewritten file has clamped value")
		check_eq(cfg.get_value("audio", "future_key", null), 7, "unknown key survives rewrite")
		check_eq(cfg.get_value("modding", "flag", null), "keep-me", "unknown section survives rewrite")
		check(not cfg.has_section_key("video", "window_mode") or cfg.get_value("video", "window_mode") == "borderless", "rewritten file has default enum")


func _test_validation_api() -> void:
	use_temp_config("api")
	S.call(&"set_value", "audio", "master", 0.5)
	S.call(&"set_value", "audio", "master", NAN)
	var v: float = float(S.call(&"get_value", "audio", "master"))
	check(not is_nan(v) and is_equal_approx(v, 1.0), "set_value(NaN) rejected -> default (got %s)" % str(v))
	S.call(&"set_value", "audio", "master", 0.5)
	S.call(&"set_value", "audio", "master", INF)
	v = float(S.call(&"get_value", "audio", "master"))
	check(not is_inf(v), "set_value(INF) rejected (got %s)" % str(v))
	check(not is_nan(float(S.call(&"validate_value", "video", "fov", NAN))), "validate_value(fov, NaN) is finite")
	var changed: bool = S.call(&"set_value", "audio", "music", 0.6)
	check(not changed, "set_value with unchanged value returns false")
	var ch: Dictionary = S.call(&"get_value", "gameplay", "crosshair")
	check(not S.call(&"set_value", "gameplay", "crosshair", ch.duplicate(true)), "set_value with equal dict returns false (deep compare)")
	ch["size"] = 20.0
	check(S.call(&"set_value", "gameplay", "crosshair", ch), "set_value with changed dict returns true")
	# get_value must hand out copies.
	var copy: Dictionary = S.call(&"get_value", "gameplay", "crosshair")
	copy["size"] = 33.0
	check_eq((S.call(&"get_value", "gameplay", "crosshair") as Dictionary).get("size"), 20.0, "get_value returns a copy (mutation does not leak)")
	check(S.call(&"set_subvalue", "gameplay", "crosshair", "color", "#00FF00"), "set_subvalue color")
	check_eq((S.call(&"get_value", "gameplay", "crosshair") as Dictionary).get("color"), "00ff00", "set_subvalue validates nested field")
	check(not S.call(&"set_subvalue", "gameplay", "crosshair", "color", "not-a-color") or (S.call(&"get_value", "gameplay", "crosshair") as Dictionary).get("color") == "6cff5a",
		"invalid nested color -> field default")
	S.call(&"reset_section", "gameplay")
	check_eq(S.call(&"get_value", "gameplay", "crosshair"), S.call(&"get_default", "gameplay", "crosshair"), "reset_section restores nested dict default")


func _test_migration_v0() -> void:
	var p: String = temp_path("v0")
	write_cfg(p, {
		"audio/master_volume": 80,
		"audio/music_volume": 40,
		"video/fullscreen": true,
		"controls/mouse_sensitivity": 2.5,
	})
	var report: Dictionary = S.call(&"load_settings", p)
	check_eq(int(report.get("migrated_from", -1)), 0, "v0 file detected (migrated_from 0)")
	check_eq(S.call(&"get_value", "audio", "master"), 0.8, "v0 master_volume 80 -> master 0.8")
	check_eq(S.call(&"get_value", "audio", "music"), 0.4, "v0 music_volume 40 -> music 0.4")
	check_eq(S.call(&"get_value", "video", "window_mode"), "borderless", "v0 fullscreen=true -> borderless")
	check_eq(S.call(&"get_value", "controls", "sens"), 2.5, "v0 mouse_sensitivity -> sens 2.5")
	var cfg := read_cfg(p)
	check(cfg != null, "migrated file rewritten and parses")
	if cfg != null:
		check_eq(int(cfg.get_value("meta", "version", -1)), 2, "migrated file meta/version = 2")
		check(not cfg.has_section_key("audio", "master_volume") and not cfg.has_section_key("video", "fullscreen")
			and not cfg.has_section_key("controls", "mouse_sensitivity"), "legacy keys removed from rewritten file")
		check_eq(cfg.get_value("audio", "master", null), 0.8, "rewritten file holds migrated master")
	# fullscreen=false -> windowed
	write_cfg(p, {"video/fullscreen": false})
	S.call(&"load_settings", p)
	check_eq(S.call(&"get_value", "video", "window_mode"), "windowed", "v0 fullscreen=false -> windowed")


func _test_migration_v1() -> void:
	var p: String = temp_path("v1")
	write_cfg(p, {"meta/version": 1, "video/window_mode": "fullscreen", "video/vsync": true, "audio/music": 0.3})
	var report: Dictionary = S.call(&"load_settings", p)
	check_eq(int(report.get("migrated_from", -1)), 1, "v1 file detected")
	check_eq(S.call(&"get_value", "video", "window_mode"), "borderless", "v1 window_mode fullscreen -> borderless")
	check_eq(S.call(&"get_value", "video", "vsync"), "on", "v1 vsync true -> 'on'")
	check_eq(S.call(&"get_value", "audio", "music"), 0.3, "v1 untouched key kept")
	var cfg := read_cfg(p)
	check(cfg != null and int(cfg.get_value("meta", "version", -1)) == 2, "v1 file rewritten as version 2")
	write_cfg(p, {"meta/version": 1, "video/vsync": false})
	S.call(&"load_settings", p)
	check_eq(S.call(&"get_value", "video", "vsync"), "off", "v1 vsync false -> 'off'")


func _test_corrupt() -> void:
	var p: String = temp_path("corrupt")
	delete_config_files(p)
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_buffer(PackedByteArray([0, 255, 91, 91, 91, 61, 61, 10, 93, 93, 123, 0, 7, 200, 34, 34, 61]))
	f.store_string("\n[audio\nmusic = = = (((\n")
	f.close()
	var report: Dictionary = S.call(&"load_settings", p)
	check(bool(report.get("corrupt", false)), "garbage file reported corrupt")
	check(FileAccess.file_exists(p + ".corrupt"), ".corrupt backup exists")
	check_eq(S.call(&"get_value", "audio", "music"), S.call(&"get_default", "audio", "music"), "corrupt file -> defaults")
	var cfg := read_cfg(p)
	check(cfg != null and int(cfg.get_value("meta", "version", -1)) == 2, "fresh valid file written after corruption")
	# Second corruption replaces the old backup instead of failing.
	f = FileAccess.open(p, FileAccess.WRITE)
	f.store_string("[[[ nope")
	f.close()
	report = S.call(&"load_settings", p)
	check(bool(report.get("corrupt", false)) and FileAccess.file_exists(p + ".corrupt"), "repeat corruption: backup replaced")


func _test_debounce() -> void:
	var p: String = temp_path("debounce")
	use_temp_config("debounce")
	S.call(&"set_value", "audio", "ui", 0.42)
	check(S.call(&"has_unsaved_changes"), "set_value marks unsaved (debounced)")
	var cfg := read_cfg(p)
	check(cfg != null and not is_equal_approx(float(cfg.get_value("audio", "ui", 0.0)), 0.42), "not written synchronously (debounce)")
	await wait_seconds(0.6)
	cfg = read_cfg(p)
	check(cfg != null and is_equal_approx(float(cfg.get_value("audio", "ui", 0.0)), 0.42), "debounced save landed within 0.6 s")
	check(not S.call(&"has_unsaved_changes"), "no unsaved changes after debounce")
	check(not FileAccess.file_exists(p + ".tmp"), "no lingering .tmp after debounced save")
	# persist=false preview: not saved by itself...
	S.call(&"set_value", "audio", "ui", 0.11, false)
	await wait_seconds(0.6)
	cfg = read_cfg(p)
	check(cfg != null and is_equal_approx(float(cfg.get_value("audio", "ui", 0.0)), 0.42), "persist=false value not saved by debounce")
	check(S.call(&"has_unsaved_changes"), "persist=false leaves has_unsaved_changes true")
	# ...committing the same value persists it.
	S.call(&"set_value", "audio", "ui", 0.11, true)
	await wait_seconds(0.6)
	cfg = read_cfg(p)
	check(cfg != null and is_equal_approx(float(cfg.get_value("audio", "ui", 0.0)), 0.11), "commit of previewed value (same value, persist=true) saves")
	# Burst of changes -> one final value on disk.
	for i: int in 10:
		S.call(&"set_value", "audio", "ambient", 0.05 * float(i + 1))
	await wait_seconds(0.6)
	cfg = read_cfg(p)
	check(cfg != null and is_equal_approx(float(cfg.get_value("audio", "ambient", 0.0)), 0.5), "burst of set_value -> final value saved")


# --- Regression: saved overrides for not-yet-registered actions survive (lead fix) -------

func _key_codes(action: StringName) -> Array:
	var out: Array = []
	if not InputMap.has_action(action):
		return out
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k: InputEventKey = ev
			out.append(int(k.physical_keycode) if k.physical_keycode != KEY_NONE else int(k.keycode))
	return out


func _bindings_now() -> Dictionary:
	var b: Variant = S.call(&"get_value", "controls", "bindings", {})
	return b if b is Dictionary else {}


func _test_orphan_bindings() -> void:
	var late := &"zz_runtime"
	var orphan := &"zz_orphan2"
	if InputMap.has_action(late) or InputMap.has_action(orphan):
		check(false, "orphan test precondition: zz_runtime / zz_orphan2 not registered")
		return
	var p: String = temp_path("orphans")
	write_cfg(p, {
		"meta/version": 2,
		"controls/bindings": {
			"zz_runtime": [{"t": "key", "code": int(KEY_K)}, {}, {}],
			"zz_orphan2": [{"t": "key", "code": int(KEY_L)}, {}, {}],
		},
	})
	S.call(&"load_settings", p)
	S.call(&"apply_all")
	var b: Dictionary = _bindings_now()
	check(b.has("zz_runtime") and b.has("zz_orphan2"), "orphan overrides loaded from file (%s)" % str(b.keys()))

	var act: StringName = &"jump" if InputMap.has_action(&"jump") else _pick_rebind_action()
	if act == &"":
		check(false, "orphan test: no rebindable action")
		return
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F9
	S.call(&"set_binding_slot", act, 1, key)
	b = _bindings_now()
	check(b.has(String(act)), "set_binding_slot(%s) stored its override" % act)
	check(b.has("zz_runtime"), "set_binding_slot(%s) keeps orphan zz_runtime in controls/bindings" % act)
	check(b.has("zz_orphan2"), "set_binding_slot(%s) keeps orphan zz_orphan2 in controls/bindings" % act)
	S.call(&"save_now")
	var cfg := read_cfg(p)
	var fb: Variant = cfg.get_value("controls", "bindings", {}) if cfg != null else {}
	check(fb is Dictionary and (fb as Dictionary).has("zz_runtime"), "orphan zz_runtime persisted to disk after rebinding %s" % act)

	# Late registration: default J, saved override K wins.
	InputMap.add_action(late)
	var j := InputEventKey.new()
	j.physical_keycode = KEY_J
	InputMap.action_add_event(late, j)
	S.call(&"refresh_action_defaults")
	check(_key_codes(late) == [int(KEY_K)], "late-registered zz_runtime gets saved override K after refresh_action_defaults (events %s)" % str(_key_codes(late)))
	var defs: Array = S.call(&"get_default_binding_slots", late)
	check(defs.size() > 0 and defs[0] is InputEventKey and int((defs[0] as InputEventKey).physical_keycode) == int(KEY_J), "zz_runtime default snapshot is J (not the override)")

	# Single-action reset keeps orphans.
	S.call(&"reset_bindings", act)
	b = _bindings_now()
	check(not b.has(String(act)), "reset_bindings(%s) removes its override" % act)
	check(b.has("zz_orphan2"), "reset_bindings(single action) keeps orphan zz_orphan2")
	check(b.has("zz_runtime"), "reset_bindings(single action) keeps zz_runtime override")

	# Reset all drops orphans and resets the late action to its default.
	S.call(&"set_binding_slot", act, 1, key)
	S.call(&"reset_bindings")
	b = _bindings_now()
	check(not b.has("zz_orphan2"), "reset_bindings() (all) drops orphan zz_orphan2 (%s)" % str(b.keys()))
	check(not b.has("zz_runtime"), "reset_bindings() (all) clears zz_runtime override")
	check(not b.has(String(act)), "reset_bindings() (all) clears %s override" % act)
	check(_key_codes(late) == [int(KEY_J)], "reset_bindings() (all) restores zz_runtime default J (events %s)" % str(_key_codes(late)))
	S.call(&"save_now")
	cfg = read_cfg(p)
	fb = cfg.get_value("controls", "bindings", {}) if cfg != null else {}
	check(fb is Dictionary and not (fb as Dictionary).has("zz_orphan2"), "orphan gone from disk after reset all")

	# Cleanup the runtime action so later code / restore doesn't see it.
	InputMap.erase_action(late)
	var dflt: Variant = S.get(&"_default_bindings")
	if dflt is Dictionary:
		(dflt as Dictionary).erase(late)
	var ib: Variant = S.call(&"_input_bootstrap")
	if ib is GDScript and (ib as GDScript).get(&"user_bound_actions") is Dictionary:
		((ib as GDScript).get(&"user_bound_actions") as Dictionary).erase(late)


# --- Regression: dict_to_event rejects garbage (lead fix) -----------------------------

func _test_dict_to_event_garbage() -> void:
	var bad: Array = [
		{"t": "mouse", "button": 999},
		{"t": "mouse", "button": 0},
		{"t": "mouse", "button": -3},
		{"t": "joy_button", "button": 999},
		{"t": "joy_button", "button": -1},
		{"t": "joy_axis", "axis": 999, "dir": 1},
		{"t": "joy_axis", "axis": -1, "dir": 1},
		{"t": "key", "code": 0x7FFFFFFF},
		{"t": "key", "code": 0x7FFFFFFE},
		{"t": "key", "code": 0x12345678},
		{"t": "key", "code": 0x01FFFFFF},
		{"t": "key", "code": 0},
		{"t": "key", "code": -5},
		{"t": "key", "code": 1099511627776},
		{"t": "key"},
		{"t": "bogus", "code": int(KEY_K)},
		{},
	]
	for d: Dictionary in bad:
		var ev: Variant = S.call(&"dict_to_event", d)
		check(ev == null, "dict_to_event rejects %s%s" % [str(d), "" if ev == null else " (got %s)" % str(ev)])
	var good: Array = [
		{"t": "key", "code": int(KEY_K)},
		{"t": "key", "code": int(KEY_F12)},
		{"t": "mouse", "button": int(MOUSE_BUTTON_LEFT)},
		{"t": "mouse", "button": int(MOUSE_BUTTON_XBUTTON2)},
		{"t": "joy_button", "button": int(JOY_BUTTON_Y)},
		{"t": "joy_axis", "axis": int(JOY_AXIS_TRIGGER_RIGHT), "dir": 1},
	]
	for d2: Dictionary in good:
		check(S.call(&"dict_to_event", d2) is InputEvent, "dict_to_event accepts %s" % str(d2))
	var masked: Variant = S.call(&"dict_to_event", {"t": "key", "code": int(KEY_K) | int(KEY_MASK_SHIFT)})
	check(masked == null, "dict_to_event rejects K|SHIFT modifier mask (event_to_dict never writes masks)")
	# Loading garbage through the validator: slot becomes {} (not a bogus event).
	var cleaned: Variant = S.call(&"validate_value", "controls", "bindings", {"jump": [{"t": "mouse", "button": 999}, {"t": "key", "code": 0x7FFFFFFF}, {"t": "joy_button", "button": 999}]})
	var ok: bool = cleaned is Dictionary and (cleaned as Dictionary).get("jump", []) == [{}, {}, {}]
	check(ok, "validate_value(bindings) turns garbage slots into {} (%s)" % str(cleaned))
