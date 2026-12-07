extends SceneTree
## ExtractionController tests. Run:
## Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_extraction.gd

const Extraction := preload("res://gameplay/match/ExtractionController.gd")

var _fails: int = 0
var _passes: int = 0


class FakePlayer extends Node3D:
	var peer_id: int = 1
	var life_state: int = 0
	var respawn_count: int = 0
	func respawn_at(x: Transform3D) -> void:
		global_transform = x
		life_state = 0
		respawn_count += 1


class FakeWD extends Node:
	var intensity: StringName = &""
	func set_intensity(m: StringName) -> void:
		intensity = m
	func set_focus(_p: Vector3, _r: float) -> void:
		pass


class FakeMatch extends Node:
	var wave_director: Object = null
	var lines: Array = []
	var players: Array = []
	func announce(id: StringName, text: String) -> void:
		lines.append([id, text])
	func get_player_nodes() -> Array:
		return players


func _initialize() -> void:
	_run.call_deferred()


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _player(peer: int, pos: Vector3, life: int = 0) -> FakePlayer:
	var p := FakePlayer.new()
	p.peer_id = peer
	p.life_state = life
	p.name = "P%d" % peer
	root.add_child(p)
	p.global_position = pos
	return p


func _setup(players: Array) -> Array:
	var fm := FakeMatch.new()
	var wd := FakeWD.new()
	fm.wave_director = wd
	fm.players = players
	root.add_child(fm)
	root.add_child(wd)
	var x: Node = Extraction.new()
	x.setup(null, fm, Vector3(0, 0, 10))
	root.add_child(x)
	var got: Array = []
	x.extraction_complete.connect(func(peers: Array) -> void: got.append(peers))
	return [x, fm, wd, got]


func _tick(x: Node, secs: float, players: Array) -> void:
	for i in range(int(round(secs / 0.1))):
		x.host_tick(0.1, players)


func _run() -> void:
	# --- scenario 1: arrival, dead respawn, boarding counts, all-aboard completion
	var far := Vector3(200, 0, 200)
	var a := _player(1, far)
	var b := _player(2, far)
	var c := _player(3, far, 2)          # DEAD
	var ps: Array = [a, b, c]
	var s: Array = _setup(ps)
	var x: Node = s[0]
	var fm: FakeMatch = s[1]
	var wd: FakeWD = s[2]
	var got: Array = s[3]
	check(x.approach_len > 100.0 and x.approach_len < 140.0, "approach path ~120 m (%.1f m)" % x.approach_len)
	x.start()
	var zone: Vector3 = x.get_zone_center()
	check(c.life_state == 0 and c.respawn_count == 1 and c.global_position.distance_to(zone) < 4.0, "dead player respawned at the boarding zone")
	check(a.respawn_count == 0, "alive players are not respawned")
	check(wd.intensity == &"extract", "wave intensity extract")
	check(x.train.visible and x.train.state == &"arriving", "train visible and arriving")
	check(x.get_display_text().begins_with("Train inbound (Boilermaker Special, "), "arrival text: " + x.get_display_text())
	check(x.get_hud_title().length() <= 24, "arrival HUD title <= 24 chars: " + x.get_hud_title())
	_tick(x, 7.5, ps)
	check(x.xstate == x.XState.ARRIVING and x.train.distance_along > 0.5 * x.approach_len, "train is mid-approach at 7.5 s (d=%.1f)" % x.train.distance_along)
	c.global_position = far
	_tick(x, 7.6, ps)
	check(x.xstate == x.XState.BOARDING, "boarding after ~15 s")
	check(x.train.global_position.distance_to(x.train.sample_position(x.approach_len)) < 0.05, "train parked at the plaza")
	a.global_position = zone + Vector3(1, 0, 0)
	b.global_position = zone + Vector3(-2, 0, 1)
	_tick(x, 1.0, ps)
	check(x.boarded.size() == 2 and got.is_empty(), "2 of 3 aboard, not complete yet")
	var txt: String = x.get_display_text()
	check(txt.begins_with("Board the train (2/3 aboard, "), "boarding text: " + txt)
	check(x.get_hud_title() == "Board the train" and x.get_hud_title().length() <= 24, "boarding HUD title short: " + x.get_hud_title())
	# net round trip
	var x2: Node = Extraction.new()
	x2.setup(null, fm, Vector3(0, 0, 10))
	root.add_child(x2)
	x2.apply_net_state(x.get_net_state())
	check(x2.boarded.size() == 2 and x2.xstate == x.xstate and x2.train.global_position.distance_to(x.train.global_position) < 0.1, "net state round trip (boarded, state, train pos)")
	c.global_position = zone + Vector3(0, 0, 2)
	_tick(x, 0.2, ps)
	check(got.size() == 1 and got[0] == [1, 2, 3], "completes when all alive players are aboard: %s" % str(got))
	_tick(x, 11.0, ps)
	check(x.xstate == x.XState.DONE and got.size() == 1, "train departs and finishes; signal emitted once")

	# --- scenario 2: 1 aboard, stragglers -> completes at 75 s after arrival
	var d := _player(11, far)
	var e := _player(12, far)
	var ps2: Array = [d, e]
	var s2: Array = _setup(ps2)
	var y: Node = s2[0]
	var got2: Array = s2[3]
	y.start()
	_tick(y, 15.1, ps2)
	d.global_position = y.get_zone_center()
	_tick(y, 70.0, ps2)
	check(got2.is_empty(), "not complete at 70 s with a straggler")
	_tick(y, 5.5, ps2)
	check(got2.size() == 1 and got2[0] == [11], "completes 75 s after arrival with >=1 aboard: %s" % str(got2))

	# --- scenario 2b: downed player doesn't block 'all alive aboard'
	var f := _player(21, far)
	var g := _player(22, far, 1)        # DOWNED
	var ps3: Array = [f, g]
	var s3: Array = _setup(ps3)
	var z: Node = s3[0]
	var got3: Array = s3[3]
	z.start()
	_tick(z, 15.1, ps3)
	f.global_position = z.get_zone_center()
	_tick(z, 0.2, ps3)
	check(got3.size() == 1 and got3[0] == [21], "downed players don't block completion when every alive player is aboard")

	# --- scenario 3: nobody aboard -> extend 45 s -> completes anyway with []
	var h := _player(31, far)
	var ps4: Array = [h]
	var s4: Array = _setup(ps4)
	var w: Node = s4[0]
	var fm4: FakeMatch = s4[1]
	var got4: Array = s4[3]
	w.start()
	_tick(w, 15.1, ps4)
	_tick(w, 75.5, ps4)
	check(got4.is_empty() and w.board_deadline > 100.0, "0 aboard at 75 s -> extended")
	check(w.get_display_text().contains("last call"), "last-call text: " + w.get_display_text())
	check(fm4.lines.any(func(l: Array) -> bool: return String(l[0]) == "extract_last_call"), "last-call announcement")
	_tick(w, 45.5, ps4)
	check(got4.size() == 1 and (got4[0] as Array).is_empty(), "completes anyway after the extension with no one aboard")

	# --- scenario 4: a boarded peer leaves -> no longer aboard; remaining alive players decide completion
	var k1 := _player(41, far)
	var k2 := _player(42, far)
	var k3 := _player(43, far)
	var ps5: Array = [k1, k2, k3]
	var s5: Array = _setup(ps5)
	var v: Node = s5[0]
	var got5: Array = s5[3]
	v.start()
	_tick(v, 15.1, ps5)
	k1.global_position = v.get_zone_center()
	k2.global_position = v.get_zone_center() + Vector3(1, 0, 0)
	_tick(v, 0.2, ps5)
	check(v.boarded.size() == 2 and got5.is_empty(), "2 of 3 aboard before the disconnect")
	v.on_peer_left(42)
	check(not v.boarded.has(42) and v.boarded.size() == 1, "on_peer_left removes the peer from boarded")
	ps5.erase(k2)
	k2.queue_free()
	_tick(v, 0.2, ps5)
	check(got5.is_empty(), "remaining alive straggler (43) still blocks early completion")
	k3.global_position = v.get_zone_center() + Vector3(0, 0, 1)
	_tick(v, 0.2, ps5)
	check(got5.size() == 1 and got5[0] == [41, 43], "completes with the remaining players aboard: %s" % str(got5))
	# a leaver that Match forgot to report is pruned because it's no longer in the players list
	var m1 := _player(51, far)
	var m2 := _player(52, far)
	var ps6: Array = [m1, m2]
	var s6: Array = _setup(ps6)
	var u: Node = s6[0]
	var got6: Array = s6[3]
	u.start()
	_tick(u, 15.1, ps6)
	m2.global_position = u.get_zone_center()
	_tick(u, 0.2, ps6)
	ps6.erase(m2)
	_tick(u, 0.2, ps6)
	check(not u.boarded.has(52) and got6.is_empty(), "unreported leaver is pruned from boarded (no false completion)")

	print("extraction: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
