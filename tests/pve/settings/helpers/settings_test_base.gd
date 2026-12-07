extends SceneTree
## Shared harness for tests/pve/settings/test_*.gd. Subclasses override `run_tests()` (may await).
## - Prints PASS:/FAIL:/INFO: lines, quits 0/1.
## - `use_temp_config(name)` points the live Settings autoload at a throwaway file so the
##   player's real user://settings.cfg is never touched; `_finish()` restores the real path,
##   reloads it and re-applies everything (audio buses, bindings, display) before quitting.

var S: Node = null
var test_name: String = "base"
var _passes: int = 0
var _fails: int = 0
var _orig_path: String = ""
var _orig_override: Object = null
var _temp_files: Array[String] = []
var _extra_nodes: Array[Node] = []
var _done: bool = false


func _initialize() -> void:
	_boot.call_deferred()


func _boot() -> void:
	# Let autoload _ready + Settings._apply_deferred_dependents run first.
	await process_frame
	await process_frame
	S = root.get_node_or_null(^"/root/Settings")
	if S == null:
		check(false, "Settings autoload present at /root/Settings")
		_finish()
		return
	_orig_path = String(S.get(&"config_path"))
	_orig_override = S.get(&"audio_director_override")
	info("%s: real config path %s" % [test_name, _orig_path])
	await run_tests()
	_finish()


## Override in tests.
func run_tests() -> void:
	pass


# ---------------------------------------------------------------------------
# Assertions
# ---------------------------------------------------------------------------

func check(cond: bool, msg: String) -> bool:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)
	return cond


func check_eq(actual: Variant, expected: Variant, msg: String) -> bool:
	var ok: bool
	if (actual is float or actual is int) and (expected is float or expected is int) and (actual is float or expected is float):
		ok = is_equal_approx(float(actual), float(expected))
	else:
		ok = typeof(actual) == typeof(expected) and actual == expected
	if not ok:
		return check(false, "%s (expected %s [%s], got %s [%s])" % [msg, str(expected), type_string(typeof(expected)), str(actual), type_string(typeof(actual))])
	return check(true, "%s (= %s)" % [msg, str(actual)])


func check_near(actual: float, expected: float, eps: float, msg: String) -> bool:
	return check(absf(actual - expected) <= eps, "%s (expected %.4f, got %.4f)" % [msg, expected, actual])


func info(msg: String) -> void:
	print("INFO: ", msg)


# ---------------------------------------------------------------------------
# Config sandbox
# ---------------------------------------------------------------------------

func temp_path(suffix: String) -> String:
	var p: String = "user://test_settings_%s_%s.cfg" % [test_name, suffix]
	if not _temp_files.has(p):
		_temp_files.append(p)
	return p


## Switches the live Settings to a fresh temp file (deleted first) and loads it (defaults).
func use_temp_config(suffix: String = "main") -> Dictionary:
	if S.call(&"has_unsaved_changes"):
		S.call(&"save_now")  # flush pending real-file save to the REAL path before switching
	var p: String = temp_path(suffix)
	delete_config_files(p)
	var report: Dictionary = S.call(&"load_settings", p)
	return report


func delete_config_files(p: String) -> void:
	for f: String in [p, p + ".tmp", p + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func read_cfg(p: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	var err: int = cfg.load(p)
	if err != OK:
		return null
	return cfg


func write_cfg(p: String, data: Dictionary) -> void:
	## data: {"section/key": value}
	delete_config_files(p)
	var cfg := ConfigFile.new()
	for path: String in data.keys():
		var parts: PackedStringArray = path.split("/")
		cfg.set_value(parts[0], parts[1], data[path])
	cfg.save(p)


func wait_frames(n: int) -> void:
	for i: int in n:
		await process_frame


func wait_seconds(t: float) -> void:
	await create_timer(t, true).timeout


func ensure_buses() -> Array[String]:
	## Adds missing Settings buses (Music/SFX/Voice/UI/Ambient). Returns names it added.
	var added: Array[String] = []
	for bus_name: String in ["Music", "SFX", "Voice", "UI", "Ambient"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
			added.append(bus_name)
	if not added.is_empty():
		info("added temporary buses %s (default_bus_layout lacks them)" % str(added))
	return added


func remove_buses(names: Array[String]) -> void:
	for i: int in range(AudioServer.bus_count - 1, 0, -1):
		if names.has(AudioServer.get_bus_name(i)):
			AudioServer.remove_bus(i)


func track_node(n: Node) -> void:
	_extra_nodes.append(n)


# ---------------------------------------------------------------------------
# Teardown
# ---------------------------------------------------------------------------

func _restore() -> void:
	if S == null or not is_instance_valid(S):
		return
	for n: Node in _extra_nodes:
		if is_instance_valid(n):
			n.free()
	_extra_nodes.clear()
	if S.call(&"is_menu_open"):
		var m: Variant = S.call(&"get_menu")
		if m is Node and is_instance_valid(m):
			(m as Node).free()
	S.set(&"audio_director_override", _orig_override)
	S.set(&"autosave", true)
	if S.call(&"has_unsaved_changes"):
		S.call(&"save_now")  # flush to the TEMP file, never the real one
	if not _orig_path.is_empty():
		S.call(&"load_settings", _orig_path)
		S.call(&"apply_all")
	for p: String in _temp_files:
		delete_config_files(p)


func _finish() -> void:
	if _done:
		return
	_done = true
	_restore()
	print("SUMMARY: %s %d passed, %d failed" % [test_name, _passes, _fails])
	quit(1 if _fails > 0 else 0)
