extends SceneTree
## SYNTH: legacy AudioSynthesizer calls forward to /root/AudioDirector exactly once, and the EventBus signals
## whose handlers were removed (weapon_fired & co.) cause ZERO sound calls from AudioSynthesizer.
## The real AudioDirector (stub or CORE) is temporarily detached and replaced by a counting stub; it is
## restored before quitting. The real AudioSynthesizer autoload (already running) is the unit under test.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_synth_forwarding.gd

const STUB_SRC: String = """extends Node
var calls: Array = []
var reenter_target: Node = null

func _log(m: String, a: Array) -> void:
	calls.append({"m": m, "a": a})

func play_sfx(id, pos = null, opts = {}):
	_log("play_sfx", [id, pos, opts])
	if reenter_target != null:
		var t: Node = reenter_target
		reenter_target = null
		t.call(&"play_sfx", id, -1.0, 1.0)
	return 1

func play_ui(id):
	_log("play_ui", [id])

func play_weapon(weapon_id, event, pos = null, opts = {}):
	_log("play_weapon", [weapon_id, event, pos, opts])
	return 1

func play_voice(line_id, category = &"", priority = 50, ttl = 4.0, text = "", opts = {}):
	_log("play_voice", [line_id, category, priority, ttl, text, opts])
	return true

func announce(pool_id, priority = 60):
	_log("announce", [pool_id, priority])
	return true

func play_bark(speaker, event, pos = null, priority = 30):
	_log("play_bark", [speaker, event, pos, priority])
	return true

func set_music_intensity(x):
	_log("set_music_intensity", [x])

func set_music_state(state, force = false):
	_log("set_music_state", [state, force])

func play_stinger(id):
	_log("play_stinger", [id])

func stop_all_voices():
	_log("stop_all_voices", [])
"""

## Signals AudioSynthesizer must no longer react to (removed duplicate handlers).
const REMOVED_SIGNALS: Array[StringName] = [
	&"weapon_fired", &"weapon_switched", &"player_damaged", &"hack_mode_toggled", &"audio_log_collected",
	&"enemy_eliminated", &"enemy_killed", &"heat_level_changed", &"boss_health_changed", &"advisor_message",
	&"radio_tuned", &"player_hurt", &"damage_dealt",
]
## The only signals it may still be connected to.
const ALLOWED_SIGNALS: Array[StringName] = [
	&"aurelius_broadcast", &"emp_detonated", &"hack_executed", &"quickhack_selected",
	&"vehicle_entered", &"vehicle_exited", &"advisor_dismissed",
]

var _fails: int = 0
var _passes: int = 0
var _stub: Node = null
var _synth: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _calls() -> Array:
	return _stub.get(&"calls") as Array


func _reset() -> void:
	(_stub.get(&"calls") as Array).clear()


func _only_call(method: String, label: String) -> Dictionary:
	var c: Array = _calls()
	var ok: bool = c.size() == 1 and String((c[0] as Dictionary)["m"]) == method
	_check(ok, "%s -> exactly one %s (got %s)" % [label, method, str(c)])
	return (c[0] as Dictionary) if ok else {}


func _default_for(arg: Dictionary) -> Variant:
	match int(arg.get("type", TYPE_NIL)):
		TYPE_BOOL: return false
		TYPE_INT: return 1
		TYPE_FLOAT: return 1.0
		TYPE_STRING: return "test"
		TYPE_STRING_NAME: return &"test"
		TYPE_VECTOR2: return Vector2.ZERO
		TYPE_VECTOR3: return Vector3(1, 0, 1)
		TYPE_DICTIONARY: return {}
		TYPE_ARRAY: return []
		TYPE_COLOR: return Color.WHITE
		TYPE_OBJECT: return null
	return null


func _emit_generic(bus: Node, sig: StringName) -> bool:
	for info: Dictionary in bus.get_signal_list():
		if StringName(info["name"]) != sig:
			continue
		var args: Array = [sig]
		for a: Dictionary in (info["args"] as Array):
			args.append(_default_for(a))
		bus.callv(&"emit_signal", args)
		return true
	return false


func _synth_connected_signals(bus: Node) -> Array[StringName]:
	var out: Array[StringName] = []
	for info: Dictionary in bus.get_signal_list():
		var sig := StringName(info["name"])
		for conn: Dictionary in bus.get_signal_connection_list(sig):
			var cb: Callable = conn["callable"]
			if cb.get_object() == _synth and not out.has(sig):
				out.append(sig)
	return out


func _run() -> void:
	# Let the real AudioDirector finish any deferred/awaited startup before we detach it.
	for i: int in 10:
		await process_frame
	_synth = root.get_node_or_null(^"AudioSynthesizer")
	var bus: Node = root.get_node_or_null(^"EventBus")
	_check(_synth != null, "AudioSynthesizer autoload present")
	_check(bus != null, "EventBus autoload present")
	if _synth == null or bus == null:
		quit(1)
		return

	# --- Connection audit on the real autoload ---------------------------------------------------
	var connected: Array[StringName] = _synth_connected_signals(bus)
	print("INFO: AudioSynthesizer EventBus connections: ", connected)
	for sig: StringName in REMOVED_SIGNALS:
		_check(not connected.has(sig), "autoload not connected to EventBus.%s" % sig)
	var unexpected: Array[StringName] = []
	for sig: StringName in connected:
		if not ALLOWED_SIGNALS.has(sig):
			unexpected.append(sig)
	_check(unexpected.is_empty(), "no connections outside the allowed legacy set %s" % str(unexpected))
	var reported: Array[StringName] = _synth.call(&"get_connected_signal_names")
	_check(not reported.has(&"weapon_fired"), "get_connected_signal_names() excludes weapon_fired %s" % str(reported))

	# --- Swap the director for a counting stub ------------------------------------------------------
	var real_dir: Node = root.get_node_or_null(^"AudioDirector")
	var real_idx: int = -1
	if real_dir != null:
		real_idx = real_dir.get_index()
		root.remove_child(real_dir)
	var gd := GDScript.new()
	gd.source_code = STUB_SRC
	var err: int = gd.reload()
	_check(err == OK, "stub director script compiles")
	_stub = Node.new()
	_stub.set_script(gd)
	_stub.name = "AudioDirector"
	root.add_child(_stub)
	_check(_synth.get_node_or_null(^"/root/AudioDirector") == _stub, "stub installed at /root/AudioDirector")
	_synth.set(&"forward_to_director", true)

	var stats0: Dictionary = _synth.call(&"get_forward_stats")

	# --- SFX forwarding --------------------------------------------------------------------------
	_reset()
	_synth.call(&"play_sfx", &"sfx_ui_click", -3.0, 1.1)
	var c: Dictionary = _only_call("play_sfx", "play_sfx(id, -3.0, 1.1)")
	if not c.is_empty():
		var a: Array = c["a"]
		var o: Dictionary = a[2]
		_check(a[0] == &"sfx_ui_click" and a[1] == null, "  id passed through, 2D => pos null")
		_check(is_equal_approx(float(o.get("volume_db", 0.0)), -3.0) and is_equal_approx(float(o.get("pitch", 0.0)), 1.1), "  opts volume_db=-3 pitch=1.1 %s" % str(o))
		_check(int(o.get("priority", -1)) == 10, "  non-default legacy priority forwarded x10 (ui_click=1 -> 10)")

	_reset()
	_synth.call(&"play_sfx", &"enemy_death", Vector3(1, 2, 3), -2.0)
	c = _only_call("play_sfx", "play_sfx(id, Vector3, -2.0)")
	if not c.is_empty():
		var a2: Array = c["a"]
		_check(a2[1] is Vector3 and (a2[1] as Vector3).is_equal_approx(Vector3(1, 2, 3)), "  world pos forwarded")
		_check(is_equal_approx(float((a2[2] as Dictionary).get("volume_db", 0.0)), -2.0) and not (a2[2] as Dictionary).has("pitch"), "  gain forwarded, no pitch override")

	_reset()
	_synth.call(&"play_sfx", &"sfx_some_default_patch")
	c = _only_call("play_sfx", "play_sfx(id) defaults")
	if not c.is_empty():
		_check((c["a"][2] as Dictionary).is_empty(), "  default call sends empty opts (registry defaults stay authoritative) %s" % str(c["a"][2]))

	_reset()
	_synth.call(&"play_sfx", &"sfx_ui_click", Vector3.ZERO, 0.0)
	c = _only_call("play_sfx", "play_sfx(id, Vector3.ZERO)")
	if not c.is_empty():
		_check(c["a"][1] == null, "  Vector3.ZERO maps to 2D (null pos)")

	_reset()
	_synth.call(&"play_sfx_3d", &"emp_blast", Vector3(4, 0, 4))
	c = _only_call("play_sfx", "play_sfx_3d")
	if not c.is_empty():
		_check(int((c["a"][2] as Dictionary).get("priority", -1)) == 100, "  emp_blast priority 100")

	_reset()
	_synth.call(&"trigger_train_horn")
	c = _only_call("play_sfx", "trigger_train_horn()")
	if not c.is_empty():
		_check(c["a"][0] == &"train_horn" and c["a"][1] == null, "  train_horn 2D")
	_reset()
	_synth.call(&"trigger_train_horn", Vector3(10, 0, 0))
	c = _only_call("play_sfx", "trigger_train_horn(pos)")
	if not c.is_empty():
		_check(is_equal_approx(float((c["a"][2] as Dictionary).get("max_distance", 0.0)), 240.0), "  horn max_distance 240")

	# --- Music forwarding ------------------------------------------------------------------------
	_reset()
	_synth.call(&"set_music_intensity", 5)
	c = _only_call("set_music_intensity", "set_music_intensity(5)")
	if not c.is_empty():
		_check(is_equal_approx(float(c["a"][0]), 1.0), "  5 -> 1.0")
	_reset()
	_synth.call(&"set_music_intensity", 2)
	c = _only_call("set_music_intensity", "set_music_intensity(2)")
	if not c.is_empty():
		_check(is_equal_approx(float(c["a"][0]), 0.4), "  2 -> 0.4")
	_reset()
	_synth.call(&"set_music_intensity", 99)
	c = _only_call("set_music_intensity", "set_music_intensity(99)")
	if not c.is_empty():
		_check(is_equal_approx(float(c["a"][0]), 1.0), "  clamped to 1.0")
	_reset()
	_synth.call(&"set_heat_intensity", 3)
	c = _only_call("set_music_intensity", "set_heat_intensity(3)")
	if not c.is_empty():
		_check(is_equal_approx(float(c["a"][0]), 0.6), "  3 stars -> 0.6")
	_reset()
	_synth.call(&"duck_music", -9.0, 0.2)
	_synth.call(&"unduck_music", 0.2)
	_check(_calls().is_empty() and is_zero_approx(float(_synth.call(&"get_music_duck_db"))), "duck/unduck are no-ops (no director call, duck db 0)")

	# --- Voice forwarding (single path through the aurelius_broadcast handler) ---------------------
	var pa_ids: Array = _synth.call(&"get_all_pa_broadcast_ids")
	_check(not pa_ids.is_empty(), "PA broadcast table available")
	if not pa_ids.is_empty():
		var pa_id: StringName = pa_ids[0]
		_reset()
		var ok: bool = _synth.call(&"play_pa_broadcast", pa_id)
		_check(ok, "play_pa_broadcast(%s) returns true" % pa_id)
		c = _only_call("play_voice", "play_pa_broadcast")
		if not c.is_empty():
			_check(c["a"][0] == pa_id and c["a"][1] == &"announcer", "  line id %s, category announcer (%s)" % [pa_id, str(c["a"])])
			_check(int(c["a"][2]) >= 80, "  announcer priority >= 80")

	_reset()
	_synth.call(&"play_aurelius_broadcast", "Synth test line one, please remain calm.")
	c = _only_call("play_voice", "play_aurelius_broadcast(text)")
	if not c.is_empty():
		_check(String(c["a"][0]).begins_with("aurelius_") and String(c["a"][4]) == "Synth test line one, please remain calm.", "  hashed line id + text")
	_reset()
	_synth.call(&"play_aurelius_broadcast", "Synth test line one, please remain calm.")
	_check(_calls().is_empty(), "identical broadcast within 1.5 s is coalesced (0 calls)")

	_reset()
	bus.emit_signal(&"aurelius_broadcast", "AURELIUS", "Synth test line two from another system.", 1, 5.0)
	c = _only_call("play_voice", "EventBus.aurelius_broadcast emitted by another system")
	if not c.is_empty():
		_check(c["a"].size() >= 6 and StringName((c["a"][5] as Dictionary).get("speaker", &"")) == &"aurelius", "  opts.speaker = aurelius when director accepts opts")

	_reset()
	bus.emit_signal(&"aurelius_broadcast", "FARADAY WORKBENCH", "Synth test toast, equipment confirmed.", 1, 4.0)
	c = _only_call("play_sfx", "non-PA speaker broadcast (toast) -> radio cue, not announcer voice")
	if not c.is_empty():
		_check(c["a"][0] == &"sfx_audio_log" and c["a"][1] == null, "  sfx_audio_log 2D cue")

	# --- Removed handlers: zero sound calls -------------------------------------------------------
	var stats_before: Dictionary = _synth.call(&"get_forward_stats")
	_reset()
	var emitted: Array[StringName] = []
	for sig: StringName in REMOVED_SIGNALS:
		if bus.has_signal(sig) and _emit_generic(bus, sig):
			emitted.append(sig)
	for i: int in 3:
		await process_frame
	print("INFO: emitted ", emitted)
	_check(emitted.has(&"weapon_fired"), "EventBus.weapon_fired exists and was emitted")
	var stats_after: Dictionary = _synth.call(&"get_forward_stats")
	_check(stats_after == stats_before, "removed signals: AudioSynthesizer stats unchanged %s -> %s" % [str(stats_before), str(stats_after)])
	_check(_calls().is_empty(), "removed signals: zero director calls in total (%s)" % str(_calls()))

	# --- Fallback when director absent / disabled ---------------------------------------------------
	_reset()
	var s1: Dictionary = _synth.call(&"get_forward_stats")
	_synth.set(&"forward_to_director", false)
	_synth.call(&"play_sfx", &"sfx_ui_click", -6.0, 1.0)
	_synth.set(&"forward_to_director", true)
	var s2: Dictionary = _synth.call(&"get_forward_stats")
	_check(_calls().is_empty(), "forward_to_director=false: director not called")
	_check(int(s2["local_sfx"]) == int(s1["local_sfx"]) + 1 and int(s2["forwarded_sfx"]) == int(s1["forwarded_sfx"]), "  local fallback used once")

	# --- Re-entrancy: director calling back into the legacy API must not loop ---------------------
	_reset()
	_stub.set(&"reenter_target", _synth)
	var s3: Dictionary = _synth.call(&"get_forward_stats")
	_synth.call(&"play_sfx", &"sfx_ui_click", -1.0, 1.0)
	var s4: Dictionary = _synth.call(&"get_forward_stats")
	_check(_calls().size() == 1, "re-entrant call from director is not forwarded again (calls=%d)" % _calls().size())
	_check(int(s4["local_sfx"]) == int(s3["local_sfx"]) + 1, "  re-entrant call rendered locally once")

	# --- Restore ----------------------------------------------------------------------------------
	root.remove_child(_stub)
	_stub.free()
	if real_dir != null:
		root.add_child(real_dir)
		if real_idx >= 0 and real_idx < root.get_child_count():
			root.move_child(real_dir, real_idx)
	_check(real_dir == null or root.get_node_or_null(^"AudioDirector") == real_dir, "real AudioDirector restored")

	var total: Dictionary = _synth.call(&"get_forward_stats")
	print("INFO: stats start ", stats0, " end ", total)
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
