extends SceneTree
## Audio P1 regression (review P1-1..P1-6 + P2 boss_health_changed): replays the real duplicate
## announcer patterns on the real AudioDirector/EventRouter/VoiceManager and asserts one voicing
## per event, the carillon boss theme, no boss-music restart after death, rest-stop music only for
## the local listener, and that the local player's gunfire is never rate-limited under a flood.
## Debug clock; user://settings.cfg is backed up and restored byte-for-byte.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_announcer_dedupe.gd

const DIRECTOR_PATH := "res://autoload/AudioDirector.gd"
const SETTINGS_FILE := "user://settings.cfg"
const T0_MS := 500000

var _fails: int = 0
var _passes: int = 0
var d: Node = null
var _own: bool = false
var bus: Node = null
var settings: Node = null
var sfx: Node = null
var voice: Node = null
var music: Node = null
var router: Node = null
var _settings_backup: PackedByteArray = PackedByteArray()
var _settings_existed: bool = false
var _orig_music_enabled: bool = true
var _ann: Array = []      # [line_id, text]
var _boss_lines: Array = []
var _stop_nodes: Array[Node] = []


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _emit(sig: StringName, args: Array) -> void:
	if bus != null and bus.has_signal(sig):
		bus.callv(&"emit_signal", [sig] + args)


func _on_line_started(line_id: StringName, category: StringName, text: String, _dur: float) -> void:
	if category == &"announcer":
		_ann.append([line_id, text])
		print("INFO:   announcer line %s: %s" % [line_id, text])
	elif category == &"boss":
		_boss_lines.append([line_id, text])


## Advances the debug clock in 250 ms steps (letting deferred calls run) so queued lines start.
func _drain(ms: int) -> void:
	var t: int = 0
	while t < ms:
		d.call(&"advance_debug_clock", 250)
		await process_frame
		t += 250


func _fresh_case(label: String) -> void:
	print("INFO: --- %s" % label)
	await _drain(25000)   # past every event window
	if voice.has_method(&"stop_all"):
		voice.call(&"stop_all")
	router.call(&"reset_match_state")
	await _drain(500)
	_ann.clear()
	_boss_lines.clear()


func _make_stop(stop_id: String, pos: Vector3) -> Node3D:
	var gs := GDScript.new()
	gs.source_code = "extends Node3D\nvar stop_id: StringName = &\"\"\n"
	gs.reload()
	var n: Node3D = gs.new()
	n.set(&"stop_id", StringName(stop_id))
	n.add_to_group(&"rest_stop")
	root.add_child(n)
	n.global_position = pos
	_stop_nodes.append(n)
	return n


func _music_state() -> StringName:
	return StringName(str(d.call(&"get_music_state")))


func _run() -> void:
	_settings_existed = FileAccess.file_exists(SETTINGS_FILE)
	if _settings_existed:
		_settings_backup = FileAccess.get_file_as_bytes(SETTINGS_FILE)
	d = root.get_node_or_null(^"AudioDirector")
	if d == null:
		d = (load(DIRECTOR_PATH) as GDScript).new()
		d.name = "AudioDirector"
		root.add_child(d)
		_own = true
	for i: int in range(3):
		await process_frame
	bus = root.get_node_or_null(^"EventBus")
	settings = root.get_node_or_null(^"Settings")
	sfx = d.get(&"sfx")
	voice = d.get(&"voice")
	music = d.get(&"music")
	router = d.get(&"router")
	_ok(bus != null and sfx != null and voice != null and music != null and router != null, "director modules + EventBus present")
	if bus == null or sfx == null or voice == null or music == null or router == null:
		await _finish()
		return
	_orig_music_enabled = bool(d.call(&"is_music_enabled"))
	d.call(&"set_seed", 77)
	d.call(&"set_debug_clock_ms", T0_MS)
	d.call(&"set_music_enabled", true)
	if voice.has_method(&"set_chatter"):
		voice.call(&"set_chatter", &"normal")
	sfx.set(&"listener_override", Vector3.ZERO)
	voice.set(&"listener_override", Vector3.ZERO)
	router.set(&"listener_override", Vector3.ZERO)
	voice.connect(&"line_started", _on_line_started)

	await _case_boss_spawn_dupes()
	await _case_boss_down_dupes()
	await _case_rest_stop_dupes()
	await _case_carillon_theme_and_late_hp()
	await _case_rest_stop_music_local_only()
	await _case_local_gunfire_flood()

	voice.disconnect(&"line_started", _on_line_started)
	await _finish()


# 1. boss_spawned x3 (EnemyBase._ready + BossEncounter + Match._emit_all) + Match/BossEncounter
#    announcer_line + a direct gameplay AudioDirector.announce for the same event -> 1 PA line.
func _case_boss_spawn_dupes() -> void:
	await _fresh_case("boss_spawned x3 + Match/BossEncounter announces")
	_emit(&"boss_spawned", [&"hydra_pump", "Hydra Pump"])
	_emit(&"boss_spawned", [&"hydra_pump", "Hydra Pump"])
	_emit(&"announcer_line", [&"ann_boss_engaged", "Boss engaged. Hydra Pump is on the field."])
	await process_frame
	_emit(&"boss_spawned", [&"hydra_pump", "Hydra Pump"])
	_emit(&"announcer_line", [&"announcer_07", "Attention. A hostile administrative unit has entered the quad."])
	var direct: String = str(d.call(&"announce", &"announcer_boss_spawn", {"boss": "Hydra Pump"}))
	await _drain(20000)
	_ok(_ann.size() == 1, "boss_spawned x3 + 2 announcer_line + direct announce -> exactly 1 announcer line (got %d)" % _ann.size())
	_ok(direct == "", "direct gameplay announce for an already-voiced boss spawn is coalesced (returned '')")
	_ok(_boss_lines.size() <= 1, "boss intro bark at most once (got %d)" % _boss_lines.size())
	_ok(_music_state() == &"boss", "boss music after spawn (got %s)" % _music_state())
	var rs: Dictionary = router.call(&"stats")
	_ok(int((rs["reactions"] as Dictionary).get("boss_spawn_deduped", 0)) >= 2, "router reports >= 2 deduped boss_spawned repeats")


# 2. boss down x2 (+ Match ann_boss_defeated) -> 1 line.
func _case_boss_down_dupes() -> void:
	await _fresh_case("boss down x2 + Match ann_boss_defeated")
	_emit(&"boss_spawned", [&"hydra_pump", "Hydra Pump"])
	await _drain(20000)
	_ann.clear()
	_emit(&"boss_defeated", [&"hydra_pump"])
	_emit(&"announcer_line", [&"ann_boss_defeated", "Boss defeated. Well done, students."])
	_emit(&"boss_defeated", [&"hydra_pump"])
	await _drain(20000)
	_ok(_ann.size() == 1, "boss_defeated x2 + ann_boss_defeated -> exactly 1 announcer line (got %d)" % _ann.size())
	_ok(_music_state() != &"boss", "music leaves boss after defeat (got %s)" % _music_state())


# 3. rest stop raided (router) + HungerDirector/RestStopSystem announces; captured x2 -> 1 each.
func _case_rest_stop_dupes() -> void:
	await _fresh_case("rest stop raid x2 / captured x2")
	_emit(&"rest_stop_state_changed", [&"stop_1", &"raided"])
	_emit(&"rest_stop_state_changed", [&"stop_1", &"raided"])
	_emit(&"announcer_line", [&"reststop_raid", "The Hunger is raiding the rest stop."])
	var direct: String = str(d.call(&"announce", &"reststop_raid", {}))
	await _drain(15000)
	_ok(_ann.size() == 1, "raid: router + announcer_line + direct announce -> exactly 1 announcer line (got %d)" % _ann.size())
	_ok(direct == "", "direct reststop_raid announce coalesced")
	await _drain(15000)
	_ann.clear()
	_emit(&"announcer_line", [&"ann_stop_captured_1", "Rest stop secured."])
	_emit(&"announcer_line", [&"reststop_captured", "Rest stop captured."])
	await _drain(15000)
	_ok(_ann.size() == 1, "captured: Match + RestStopSystem lines -> exactly 1 announcer line (got %d)" % _ann.size())


# 4/5. carillon theme before boss music; cleared on death; late boss_health_changed is ignored.
func _case_carillon_theme_and_late_hp() -> void:
	await _fresh_case("carillon boss theme + late boss_health_changed")
	d.call(&"set_music_state", &"explore")
	var req0: int = int((d.get(&"_counters") as Dictionary).get("boss_theme_requests", 0))
	_emit(&"boss_spawned", [&"carillon_overlord", "Carillon Overlord"])
	await _drain(1000)
	var req1: int = int((d.get(&"_counters") as Dictionary).get("boss_theme_requests", 0))
	_ok(req1 > req0, "set_boss_theme called for the carillon boss")
	_ok(StringName(str(d.call(&"get_boss_theme_request"))) == &"carillon_overlord", "boss theme request = carillon_overlord")
	var mt: Variant = music.get(&"_boss_theme")
	_ok(mt == null or StringName(str(mt)) == &"boss_carillon", "MusicDirector boss theme = boss_carillon (got %s)" % str(mt))
	_ok(_music_state() == &"boss", "boss music for carillon (got %s)" % _music_state())
	_emit(&"boss_health_changed", ["CARILLON OVERLORD", 9000.0, 10000.0, 0.0, 0.0, 0])
	_emit(&"boss_defeated", [&"carillon_overlord"])
	await _drain(2000)
	_ok(StringName(str(d.call(&"get_boss_theme_request"))) == &"", "boss theme cleared on death")
	var mt2: Variant = music.get(&"_boss_theme")
	_ok(mt2 == null or StringName(str(mt2)) != &"boss_carillon", "MusicDirector carillon theme cleared (got %s)" % str(mt2))
	var st_after: StringName = _music_state()
	_ok(st_after != &"boss", "music out of boss after the carillon dies (got %s)" % st_after)
	# Late HP packets (other peers / interpolation) for the dead boss.
	_emit(&"boss_health_changed", ["CARILLON OVERLORD", 5000.0, 10000.0, 0.0, 0.0, 1])
	_emit(&"boss_health_changed", ["Carillon Overlord", 4000.0, 10000.0, 0.0, 0.0, 1])
	await _drain(3000)
	_ok(_music_state() != &"boss", "late boss_health_changed after death keeps music out of boss (got %s)" % _music_state())
	_emit(&"boss_spawned", [&"carillon_overlord", "Carillon Overlord"])
	await _drain(1000)
	_ok(_music_state() != &"boss", "late boss_spawned repeat for the dead boss is ignored (got %s)" % _music_state())


# 6. a remote rest stop opening > 25 m away leaves the music alone; a near one switches it.
func _case_rest_stop_music_local_only() -> void:
	await _fresh_case("rest-stop music only for the local listener")
	_make_stop("stop_far", Vector3(100, 0, 0))
	_make_stop("stop_near", Vector3(10, 0, 0))
	await process_frame
	d.call(&"set_music_state", &"explore")
	await _drain(500)
	var before: StringName = _music_state()
	_emit(&"rest_stop_state_changed", [&"stop_far", &"open"])
	await _drain(2000)
	_ok(_music_state() == before and _music_state() != &"rest_stop", "remote stop opening 100 m away: music unchanged (%s -> %s)" % [before, _music_state()])
	_emit(&"rest_stop_state_changed", [&"stop_near", &"open"])
	await _drain(1000)
	_ok(_music_state() == &"rest_stop", "local stop opening 10 m away: rest_stop music (got %s)" % _music_state())
	# Walk away (> exit radius) -> back to explore.
	router.set(&"listener_override", Vector3(60, 0, 60))
	await _drain(1500)
	_ok(_music_state() != &"rest_stop", "walking away from the stop leaves rest_stop music (got %s)" % _music_state())
	router.set(&"listener_override", Vector3.ZERO)
	for n: Node in _stop_nodes:
		n.queue_free()
	_stop_nodes.clear()
	await process_frame


# 7. 5 remote shooters (20-60 m) at 50 shots/s each; local shot every 100 ms is never rate-limited.
func _case_local_gunfire_flood() -> void:
	await _fresh_case("local gunfire under a remote flood")
	var st0: Dictionary = (sfx.call(&"stats") as Dictionary) if sfx.has_method(&"stats") else {}
	var rl0: int = int(_dig(st0, "rate_limited"))
	var dists: Array[float] = [20.0, 30.0, 40.0, 50.0, 60.0]
	var remote_ok: Array[int] = [0, 0, 0, 0, 0]
	var local_tries: int = 0
	var local_ok: int = 0
	var t: int = 0
	while t < 2000:
		for i: int in dists.size():
			if bool(d.call(&"play_weapon", &"zucrow_carbine", &"fire", Vector3(dists[i], 0.0, float(i)), {})):
				remote_ok[i] += 1
		if t % 100 == 0:
			local_tries += 1
			if bool(d.call(&"play_weapon", &"zucrow_carbine", &"fire", Vector3(0.0, 0.0, 0.5), {})):
				local_ok += 1
		d.call(&"advance_debug_clock", 20)
		if t % 200 == 0:
			await process_frame
		t += 20
	var st1: Dictionary = (sfx.call(&"stats") as Dictionary) if sfx.has_method(&"stats") else {}
	var rl1: int = int(_dig(st1, "rate_limited"))
	print("INFO: local %d/%d, remote accepted by distance %s, rate_limited +%d" % [local_ok, local_tries, str(remote_ok), rl1 - rl0])
	_ok(rl1 - rl0 > 0, "remote flood is rate-limited (+%d)" % (rl1 - rl0))
	_ok(local_ok == local_tries, "local shots never rate-limited (%d/%d)" % [local_ok, local_tries])
	_ok(remote_ok[0] >= remote_ok[4], "nearest remote shooter keeps >= the farthest one (%d vs %d)" % [remote_ok[0], remote_ok[4]])
	# Explicit opts flag also works and gets the local priority.
	_ok(bool(d.call(&"play_weapon", &"zucrow_carbine", &"fire", Vector3(80, 0, 0), {"local": true})), "opts.local=true shot plays during the flood")


func _dig(st: Dictionary, key: String) -> int:
	if st.has(key):
		return int(st[key])
	for k: Variant in st.keys():
		if st[k] is Dictionary and (st[k] as Dictionary).has(key) and not (st[k] as Dictionary).has("id"):
			var v: Variant = (st[k] as Dictionary)[key]
			if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
				return int(v)
	return 0


func _finish() -> void:
	if d != null:
		if sfx != null:
			sfx.call(&"stop_all")
			sfx.set(&"listener_override", null)
		if voice != null:
			voice.set(&"listener_override", null)
			if voice.has_method(&"stop_all"):
				voice.call(&"stop_all")
		if router != null:
			router.set(&"listener_override", null)
			router.call(&"reset_match_state")
		d.call(&"set_debug_clock_ms", -1)
		d.call(&"set_music_enabled", _orig_music_enabled)
	if settings != null and settings.has_method(&"save_now"):
		settings.call(&"save_now")
	if _settings_existed:
		var f := FileAccess.open(SETTINGS_FILE, FileAccess.WRITE)
		if f != null:
			f.store_buffer(_settings_backup)
			f.close()
	elif FileAccess.file_exists(SETTINGS_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_FILE))
	var same: bool = (not _settings_existed and not FileAccess.file_exists(SETTINGS_FILE)) or (_settings_existed and FileAccess.get_file_as_bytes(SETTINGS_FILE) == _settings_backup)
	_ok(same, "user://settings.cfg restored")
	# The carillon boss theme pre-renders the Hail Purdue cue on a worker thread; join it before quit.
	if ResourceLoader.exists("res://audio/music/HailPurdueArrangement.gd"):
		var hp: GDScript = load("res://audio/music/HailPurdueArrangement.gd")
		if hp != null and bool(hp.call(&"is_rendering")):
			hp.call(&"get_stream_blocking")
	for i: int in range(2):
		await process_frame
	if _own and d != null:
		d.queue_free()
		await process_frame
	var tag: String = "PASS" if _fails == 0 else "FAIL"
	print("%s: test_announcer_dedupe (%d checks passed, %d failed)" % [tag, _passes, _fails])
	quit(0 if _fails == 0 else 1)
