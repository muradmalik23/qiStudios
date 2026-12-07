extends SceneTree
## Cinematics: 2-process LAN test of IntroSync. Launched in pairs by tests/pve/cinematics/run_all.ps1
## (host first, then client), each with its own log:
##   godot --headless --audio-driver Dummy --path . -s res://tests/pve/cinematics/test_intro_lan.gd -- --role=host --port=24577 --scenario=vote
##   godot --headless --audio-driver Dummy --path . -s res://tests/pve/cinematics/test_intro_lan.gd -- --role=client --port=24577 --scenario=vote
## Scenarios:
##   vote         host-broadcast start (prepare + scheduled start), ACK, synced vote 1/2, majority skip at 2/2.
##                Host asserts |start delta| < START_TOL_SEC and the common shot-change delta (client reports via RPC).
##   pending_skip both vote during the lead window (start_delay 3 s): intro never starts, both finish skipped,
##                prepared stage discarded.
##   natural_end  stub director, host intro 6 s, client 30 s: client must end UNSKIPPED via the host's end RPC
##                within END_TOL_SEC of the host.
## Run without --role it prints an INFO line and exits 0 (it needs a partner process).

const MOUNT_PATH := "res://gameplay/mounts/cinematic_mount.gd"
const DIRECTOR_PATH := "res://world/CutsceneDirector.gd"
const INTRO_ID := &"intro_boiler_down"
const TIMEOUT_SEC := 40.0
const START_TOL_SEC := 0.25
const SHOT_TOL_SEC := 0.25
const END_TOL_SEC := 0.5

const FAKE_DIRECTOR_SRC := """
extends Node
signal cutscene_started(cutscene_id: StringName)
signal cutscene_finished(cutscene_id: StringName, was_skipped: bool)
var playing := false
var cur: StringName = &\"\"
var t := 0.0
var dur := 60.0
var prepares := 0
var discards := 0
func prepare(_id: StringName, _ctx := {}) -> void:
	prepares += 1
func discard_prepared() -> void:
	discards += 1
func play_cutscene(id: StringName, ctx := {}) -> bool:
	playing = true
	cur = id
	t = float(ctx.get(\"start_offset_sec\", 0.0))
	cutscene_started.emit(id)
	return true
func skip_cutscene() -> void:
	if playing:
		playing = false
		cutscene_finished.emit(cur, true)
func is_playing() -> bool:
	return playing
func get_current_shot_index() -> int:
	return int(t / 2.0) if playing else -1
func get_total_duration(_id := &\"\") -> float:
	return dur
func _process(d: float) -> void:
	if playing:
		t += d
		if t >= dur:
			playing = false
			cutscene_finished.emit(cur, false)
"""

const FAKE_MATCH_SRC := """
extends Node
var calls: Array = []
func intro_finished() -> void:
	calls.append(\"intro_finished\")
	print(\"LAN_MATCH_HOOK intro_finished\")
"""

## RPC probe at <world>/LanProbe (same path on both peers): client -> host timing reports.
const PROBE_SRC := """
extends Node
var starts: Array = []
var shots: Dictionary = {}
var ends: Array = []
@rpc(\"any_peer\", \"call_remote\", \"reliable\")
func report_start(t: float) -> void:
	starts.append(t)
@rpc(\"any_peer\", \"call_remote\", \"reliable\")
func report_shot(idx: int, t: float) -> void:
	if not shots.has(idx):
		shots[idx] = t
@rpc(\"any_peer\", \"call_remote\", \"reliable\")
func report_end(t: float, skipped: bool) -> void:
	ends.append([t, skipped])
"""

var _fails: int = 0
var _passes: int = 0
var _role: String = ""
var _scenario: String = "vote"
var _port: int = 24577
var _sync: Node
var _fake_match: Node
var _probe: Node
var _mp: SceneMultiplayer
var _started_at: float = -1.0
var _ended_at: float = -1.0
var _votes_seen: Array = []
var _finished: Array = []
var _connected: bool = false
var _local_shots: Dictionary = {}


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: [%s/%s] %s" % [_role, _scenario, label])
	else:
		_fails += 1
		print("FAIL: [%s/%s] %s" % [_role, _scenario, label])


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--role="):
			_role = s.substr(7)
		elif s.begins_with("--port="):
			_port = int(s.substr(7))
		elif s.begins_with("--scenario="):
			_scenario = s.substr(11)
	_run.call_deferred()


func _make_script(src: String) -> GDScript:
	var g := GDScript.new()
	g.source_code = src
	g.reload()
	return g


func _connected_to_host() -> bool:
	return _mp != null and _mp.multiplayer_peer != null \
		and _mp.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _run() -> void:
	if _role != "host" and _role != "client":
		print("INFO: test_intro_lan needs --role=host|client (run via run_all.ps1); nothing to do")
		quit(0)
		return
	if not ["vote", "pending_skip", "natural_end"].has(_scenario):
		print("FAIL: unknown --scenario=%s" % _scenario)
		quit(1)
		return
	var world := Node3D.new()
	world.name = "LanWorld"
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.make_current()

	# Director: real one if it knows the intro (vote / pending_skip), stub otherwise and always for natural_end.
	var use_real := false
	if _scenario != "natural_end":
		var real_script: Script = load(DIRECTOR_PATH)
		if real_script != null:
			var probe_dir: Node = real_script.new()
			if probe_dir.has_method(&"get_shot_count"):
				use_real = int(probe_dir.call(&"get_shot_count", INTRO_ID)) > 0
			probe_dir.free()
	var stub: Node = null
	if not use_real:
		stub = _make_script(FAKE_DIRECTOR_SRC).new()
		stub.name = "CutsceneDirector"
		if _scenario == "natural_end":
			stub.set(&"dur", 6.0 if _role == "host" else 30.0)
		world.add_child(stub)
	print("INFO: [%s/%s] director = %s" % [_role, _scenario, "real CutsceneDirector" if use_real else "STUB"])

	_probe = _make_script(PROBE_SRC).new()
	_probe.name = "LanProbe"
	world.add_child(_probe)

	load(MOUNT_PATH).mount(world)
	_sync = world.get_node_or_null("IntroSync")
	if _sync == null:
		_check(false, "mount created IntroSync")
		quit(1)
		return
	_sync.auto_trigger = false
	_sync.poll_input = false
	_sync.settings_override = {"skip_intro": false, "match_skip_intro": false}
	if _scenario == "pending_skip":
		_sync.start_delay_sec = 3.0
	_fake_match = _make_script(FAKE_MATCH_SRC).new()
	world.add_child(_fake_match)
	_sync.match_override = _fake_match
	_sync.intro_started.connect(func(n: int, off: float) -> void:
		# Content-zero wall time: when intro time 0 happened locally (same machine -> comparable).
		_started_at = _sync.get_content_zero_unix()
		print("LAN_START role=%s players=%d offset=%.3f t=%.3f stats=%s" % [_role, n, off, _started_at, _sync.get_sync_stats()])
		if _role == "client" and _connected_to_host():
			_probe.rpc_id(1, &"report_start", _started_at))
	_sync.skip_votes_changed.connect(func(v: int, n: int) -> void:
		_votes_seen.append([v, n])
		print("LAN_VOTES role=%s %d/%d" % [_role, v, n]))
	_sync.intro_finished.connect(func(s: bool) -> void:
		_finished.append(s)
		_ended_at = Time.get_unix_time_from_system()
		print("LAN_FINISHED role=%s skipped=%s t=%.3f" % [_role, str(s), _ended_at])
		if _role == "client" and _connected_to_host():
			_probe.rpc_id(1, &"report_end", _ended_at, s))

	var peer := ENetMultiplayerPeer.new()
	var err: int
	if _role == "host":
		err = peer.create_server(_port, 4)
	else:
		err = peer.create_client("127.0.0.1", _port)
	_check(err == OK, "ENet %s on port %d (err %d)" % [_role, _port, err])
	if err != OK:
		quit(1)
		return
	# Dedicated SceneMultiplayer for /root/LanWorld so the real Net autoload's auth on root.multiplayer
	# does not interfere (NET_AUTH failed).
	_mp = SceneMultiplayer.new()
	set_multiplayer(_mp, world.get_path())
	_mp.multiplayer_peer = peer
	var net := root.get_node_or_null("Net")
	if net != null and &"players" in net and net.get(&"players") is Dictionary and (net.get(&"players") as Dictionary).size() > 0:
		_sync.player_count_override = 2
		print("INFO: [%s] Net.players non-empty; player_count_override=2" % _role)
	_mp.peer_connected.connect(func(id: int) -> void:
		_connected = true
		print("LAN_PEER_CONNECTED role=%s id=%d" % [_role, id]))

	var t0 := Time.get_ticks_msec()
	var elapsed := 0.0
	var host_started := false
	var client_voted := false
	var host_voted := false
	var saw_pending := false
	var last_shot := -1
	var dir: Node = world.get_node_or_null("CutsceneDirector")
	while elapsed < TIMEOUT_SEC:
		await process_frame
		elapsed = float(Time.get_ticks_msec() - t0) / 1000.0
		if _sync.is_pending():
			saw_pending = true
		# Content-level sync probe: wall time of each shot change (same content time on both peers).
		if dir != null and dir.has_method(&"get_current_shot_index") and _sync.is_playing():
			var si := int(dir.call(&"get_current_shot_index"))
			if si != last_shot:
				if last_shot >= 0 and si > last_shot:
					var ts := Time.get_unix_time_from_system()
					_local_shots[si] = ts
					print("LAN_SHOT role=%s idx=%d t=%.3f" % [_role, si, ts])
					if _role == "client" and _connected_to_host():
						_probe.rpc_id(1, &"report_shot", si, ts)
				last_shot = si
		if _role == "host":
			if _connected and not host_started:
				await create_timer(0.5).timeout
				host_started = true
				_sync.host_start_intro()
			match _scenario:
				"vote":
					if not host_voted and _sync.is_playing() and _sync.get_skip_votes() >= 1:
						await create_timer(0.5).timeout
						host_voted = true
						print("LAN_HOST_VOTE")
						_sync.cast_local_vote()
				"pending_skip":
					if not host_voted and _sync.is_pending() and _sync.get_skip_votes() >= 1:
						host_voted = true
						print("LAN_HOST_VOTE (pending)")
						_sync.cast_local_vote()
		else:
			match _scenario:
				"vote":
					var since := Time.get_unix_time_from_system() - _started_at
					if not client_voted and _started_at > 0.0 and since > 1.0 and (_local_shots.size() >= 2 or since > 8.0):
						client_voted = true
						print("LAN_CLIENT_VOTE")
						_sync.cast_local_vote()
				"pending_skip":
					if not client_voted and _sync.is_pending():
						client_voted = true
						print("LAN_CLIENT_VOTE (pending)")
						_sync.cast_local_vote()
		if not _finished.is_empty():
			break
	# Host: wait for the client's end report (natural_end / skip), then let reliable packets flush.
	var wait_t0 := Time.get_ticks_msec()
	while _role == "host" and (_probe.ends as Array).is_empty() and Time.get_ticks_msec() - wait_t0 < 3000:
		await process_frame
	for i in 30:
		await process_frame

	match _scenario:
		"vote":
			_check(_started_at > 0.0, "intro started from host broadcast")
			_check(_votes_seen.any(func(e: Array) -> bool: return e[0] == 1 and e[1] == 2), "saw synced vote count 1/2 (%s)" % [_votes_seen])
			_check(_finished == [true], "finished with was_skipped=true after 2/2 votes (%s)" % [_finished])
			if _role == "host":
				_check(_sync.get_sync_stats().get("acked", 0) == 1, "client ACKed the start (acked=%s)" % _sync.get_sync_stats().get("acked"))
				var starts: Array = _probe.starts
				if starts.is_empty():
					_check(false, "client reported its start time")
				else:
					var d := absf(float(starts[0]) - _started_at)
					print("LAN_START_DELTA ms=%d" % int(d * 1000.0))
					_check(d < START_TOL_SEC, "start delta host/client %.1f ms < %d ms" % [d * 1000.0, int(START_TOL_SEC * 1000)])
				var shots: Dictionary = _probe.shots
				var common := -1
				for k: Variant in shots.keys():
					if _local_shots.has(k) and (common < 0 or int(k) < common):
						common = int(k)
				if common >= 0:
					var sd := absf(float(shots[common]) - float(_local_shots[common]))
					print("LAN_SHOT_DELTA idx=%d ms=%d" % [common, int(sd * 1000.0)])
					_check(sd < SHOT_TOL_SEC, "shot %d change delta %.1f ms < %d ms" % [common, sd * 1000.0, int(SHOT_TOL_SEC * 1000)])
				else:
					print("INFO: [host/vote] no common shot change (host %s, client %s)" % [_local_shots.keys(), shots.keys()])
		"pending_skip":
			_check(saw_pending, "entered PENDING (lead window)")
			_check(_started_at < 0.0, "intro never started playback")
			_check(_votes_seen.any(func(e: Array) -> bool: return e[0] == 1 and e[1] == 2), "saw synced vote count 1/2 during PENDING (%s)" % [_votes_seen])
			_check(_finished == [true], "finished skipped during PENDING (%s)" % [_finished])
			if stub != null:
				_check(int(stub.get(&"prepares")) == 1 and int(stub.get(&"discards")) == 1, "prepared once and discarded once (prepares=%d discards=%d)" % [stub.get(&"prepares"), stub.get(&"discards")])
			elif dir != null and dir.has_method(&"discard_prepared"):
				_check(world.find_child("CutsceneStage", true, false) == null, "prepared CutsceneStage freed by discard_prepared()")
			else:
				print("INFO: [%s/pending_skip] real director has no discard_prepared(); stage leak not checked (CutsceneStage present=%s)" % [_role, world.find_child("CutsceneStage", true, false) != null])
		"natural_end":
			_check(_started_at > 0.0, "intro started from host broadcast")
			_check(_finished == [false], "finished UNSKIPPED (%s)" % [_finished])
			if _role == "client":
				var dur := _ended_at - _started_at
				_check(_started_at > 0.0 and dur > 4.0 and dur < 12.0, "client (30 s intro) ended with the host's 6 s intro (played %.2f s)" % dur)
				_check(stub != null and not bool(stub.get(&"playing")), "client director stopped")
			else:
				var ends: Array = _probe.ends
				if ends.is_empty():
					_check(false, "client reported its end")
				else:
					var ed := absf(float(ends[0][0]) - _ended_at)
					print("LAN_END_DELTA ms=%d" % int(ed * 1000.0))
					_check(ed < END_TOL_SEC, "client ended %.1f ms after host (< %d ms)" % [ed * 1000.0, int(END_TOL_SEC * 1000)])
					_check(ends[0][1] == false, "client end was unskipped")
	if _role == "host":
		_check((_fake_match.calls as Array) == ["intro_finished"], "host called Match.intro_finished() once (%s)" % [_fake_match.calls])
	else:
		_check((_fake_match.calls as Array).is_empty(), "client did NOT call Match hook")
	print("RESULT: [%s/%s] %d passed, %d failed" % [_role, _scenario, _passes, _fails])
	_mp.multiplayer_peer = null
	quit(0 if _fails == 0 else 1)
