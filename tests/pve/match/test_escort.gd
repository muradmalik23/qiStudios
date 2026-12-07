extends SceneTree
## Escort objective + Boilermaker Special tests. Run:
## Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_escort.gd

const EscortObj := preload("res://gameplay/match/objectives/EscortTrainObjective.gd")
const Special := preload("res://gameplay/match/BoilermakerSpecial.gd")

var _fails: int = 0
var _passes: int = 0


class FakePlayer extends Node3D:
	var peer_id: int = 1
	var life_state: int = 0
	func _ready() -> void:
		add_to_group(&"player")
	func respawn_at(x: Transform3D) -> void:
		global_transform = x
		life_state = 0


class FakeEnemy extends Node3D:
	var is_dead: bool = false
	func _ready() -> void:
		add_to_group(&"enemies")
	func is_alive() -> bool:
		return not is_dead


class FakeWD extends Node:
	var squads: Array = []
	var despawned: Array = []
	func spawn_squad(comp: Dictionary, near: Vector3, opts: Dictionary = {}) -> Array:
		squads.append({"comp": comp, "near": near, "opts": opts})
		return []
	func despawn_tag(tag: StringName) -> void:
		despawned.append(tag)


class FakeMatch extends Node:
	var wave_director: Object = null
	var world: Node3D = null
	var lines: Array = []
	func announce(id: StringName, text: String) -> void:
		lines.append([id, text])


func _initialize() -> void:
	_run.call_deferred()


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _make_obj(fm: FakeMatch, path: Array) -> Node:
	var o: Node = EscortObj.new()
	o.setup(&"S3_escort", &"escort_train", &"S3", path[0], {"label": "Stop the Train", "path": path})
	o.match_node = fm
	root.add_child(o)
	return o


func _player(peer: int, pos: Vector3) -> FakePlayer:
	var p := FakePlayer.new()
	p.peer_id = peer
	p.name = str(peer)
	root.add_child(p)
	p.global_position = pos
	return p


func _tick(o: Node, secs: float, players: Array, follow: Array = [], offs: Vector3 = Vector3(3, 0, 0)) -> void:
	var dt: float = 0.1
	var n: int = int(round(secs / dt))
	for i in range(n):
		for p: Node3D in follow:
			p.global_position = o.train.get_center() + offs
		o.host_tick(dt, players)


func _run() -> void:
	var fm := FakeMatch.new()
	var wd := FakeWD.new()
	fm.wave_director = wd
	root.add_child(fm)
	root.add_child(wd)
	# an L-shaped path (~460 m): 300 m east then 160 m north, like a State St run with a turn
	var path: Array = [Vector3(0, 0, 0), Vector3(300, 0, 0), Vector3(300, 0, -160)]
	var o: Node = _make_obj(fm, path)
	o.activate()
	var train: Node3D = o.train
	check(train != null and train.is_in_group(&"escort_target"), "train exists and is in group escort_target")
	check(not train.is_in_group(&"player") and not train.is_in_group(&"player_alive"), "train is not in player groups")
	check(absf(o.get_path_length() - 460.0) < 0.5, "path length ~460 m (got %.2f)" % o.get_path_length())
	var body: Node = train.get_hit_body()
	check(body != null and body is AnimatableBody3D and int(body.collision_layer) == (0x04 | 0x10), "hit body on VEHICLES|DYNAMIC_PROPS")

	# 1) no escort -> no movement
	var far := _player(1, Vector3(0, 0, 100))
	_tick(o, 5.0, [far])
	check(o.get_distance() < 0.001, "train waits when no player is within 14 m (d=%.3f)" % o.get_distance())
	check(o.get_display_text().begins_with("Escort the Special (0%"), "display text: " + o.get_display_text())
	check(o.get_hud_title().length() <= 24, "escort HUD title <= 24 chars: " + o.get_hud_title())

	# 2) escorted -> advances at 3.4 m/s
	_tick(o, 5.0, [far], [far])
	check(absf(o.get_distance() - 17.0) < 0.3, "escorted train advances 3.4 m/s (d=%.2f after 5 s)" % o.get_distance())
	check(o.move_state == &"moving", "move state moving")

	# 3) outnumbered by enemies (>=4 within 8 m) -> stops; 3 robots don't block; equal numbers -> moves
	var enemies: Array = []
	for i in range(3):
		var e := FakeEnemy.new()
		root.add_child(e)
		enemies.append(e)
	var d0: float = o.get_distance()
	for i in range(10):
		for k in range(enemies.size()):
			(enemies[k] as Node3D).global_position = o.train.get_center() + Vector3(-2.0 + k * 2.0, 0, 3)
		far.global_position = o.train.get_center() + Vector3(3, 0, 0)
		o.host_tick(0.1, [far])
	check(o.get_distance() - d0 > 3.0 and o.move_state == &"moving", "3 robots vs 1 escort -> below threshold, train keeps moving")
	var e4 := FakeEnemy.new()
	root.add_child(e4)
	enemies.append(e4)
	d0 = o.get_distance()
	for i in range(30):
		for k in range(enemies.size()):
			(enemies[k] as Node3D).global_position = o.train.get_center() + Vector3(-3.0 + k * 2.0, 0, 3)
		far.global_position = o.train.get_center() + Vector3(3, 0, 0)
		o.host_tick(0.1, [far])
	check(absf(o.get_distance() - d0) < 0.001 and o.move_state == &"blocked", "4 robots vs 1 escort -> train stops (blocked)")
	check(fm.lines.any(func(l: Array) -> bool: return String(l[1]) == "Train crossing alert. Even we have to wait."), "announcer line 10 on block")
	var p2 := _player(2, Vector3.ZERO)
	var p3 := _player(3, Vector3.ZERO)
	var p4 := _player(4, Vector3.ZERO)
	var ps: Array = [far, p2, p3, p4]
	d0 = o.get_distance()
	for i in range(20):
		for k in range(enemies.size()):
			(enemies[k] as Node3D).global_position = o.train.get_center() + Vector3(-3.0 + k * 2.0, 0, 3)
		for k in range(ps.size()):
			(ps[k] as Node3D).global_position = o.train.get_center() + Vector3(4, 0, k)
		o.host_tick(0.1, ps)
	check(o.get_distance() - d0 > 5.0, "4 robots vs 4 escorts -> not outnumbered, train moves (+%.2f m)" % (o.get_distance() - d0))
	for e: Node in enemies:
		e.queue_free()
	await process_frame

	# 4) friendly fire ignored; robot damage stalls at hp 0
	var hp0: float = train.hp
	body.apply_damage(500.0, &"kinetic", far, Vector3.ZERO)
	check(is_equal_approx(train.hp, hp0), "player damage ignored (no friendly fire)")
	var robot := FakeEnemy.new()
	root.add_child(robot)
	body.apply_damage(400.0, &"kinetic", robot, Vector3.ZERO)
	check(is_equal_approx(train.hp, hp0 - 400.0), "robot damage via hit body reduces hp")
	train.apply_damage(99999.0, &"explosive", robot, Vector3.ZERO)
	check(train.hp <= 0.0 and o.stalled, "train stalls at hp 0")
	d0 = o.get_distance()
	_tick(o, 3.0, ps, ps)
	check(absf(o.get_distance() - d0) < 0.001, "stalled train does not move even when escorted")
	check(o.get_display_text().begins_with("Train stalled! (hold E at the cab"), "stalled text: " + o.get_display_text())
	var ips: Array = o.get_interact_points()
	check(ips.size() == 1 and bool(ips[0]["hold"]) and (ips[0]["pos"] as Vector3).distance_to(train.get_cab_position()) < 0.01, "interact point at the cab while stalled")
	check(o.get_net_state().get("stl", false) == true, "net state carries stalled")

	# 5a) a hold from a peer with no player node never repairs, and gets dropped
	o.on_interact_hold(99, 0, true)
	for i in range(40):
		o.host_tick(0.1, ps)
	check(o.stalled and o.repair_progress < 0.001 and not o._holders.has(99), "missing player's hold does not repair (dropped from holders)")
	# on_peer_left drops a live hold
	o.on_interact_hold(3, 0, true)
	o.on_peer_left(3)
	check(not o._holders.has(3), "on_peer_left drops the peer's hold")

	# 5) repair by holding interact for 3 s
	for p: Node3D in ps:
		p.global_position = train.get_cab_position() + Vector3(1, 0, 0)
	o.on_interact_hold(2, 0, true)
	for i in range(15):
		o.host_tick(0.1, ps)
	check(o.stalled, "still stalled after 1.5 s of holding")
	o.on_interact_hold(2, 0, false)
	for i in range(10):
		o.host_tick(0.1, ps)
	check(o.stalled and o.repair_progress < 1.5, "repair progress decays when released")
	o.on_interact_hold(2, 0, true)
	for i in range(40):
		o.host_tick(0.1, ps)
	check(not o.stalled and is_equal_approx(train.hp, train.max_hp * 0.5), "held 3 s -> repaired to 50%% (hp=%.0f)" % train.hp)
	check(o.get_interact_points().is_empty(), "no interact point after repair")
	o.on_interact_hold(2, 0, false)

	# 6) ambush squads requested ahead of the train (first after 12 s of movement)
	_tick(o, 6.0, ps, ps)
	check(wd.squads.size() >= 1, "ambush squad requested via wave_director.spawn_squad (%d)" % wd.squads.size())
	if wd.squads.size() > 0:
		var sq: Dictionary = wd.squads[0]
		check(String(sq["opts"].get("tag", "")) == "escort_ambush", "ambush tagged escort_ambush")
	check(is_equal_approx(o.get_wave_pressure(), 1.3), "wave pressure 1.3")
	var focus: Vector3 = o.get_spawn_focus()
	check(absf(focus.distance_to(train.sample_position(o.get_distance() + 40.0))) < 0.01, "spawn focus 40 m ahead along the path")

	# 7) net round trip into a second instance -> same transform within 0.1 m
	_tick(o, 2.0, ps, ps)
	var o2: Node = _make_obj(fm, path)
	o2.apply_net_state(o.get_net_state())
	var t1: Transform3D = o.train.global_transform
	var t2: Transform3D = o2.train.global_transform
	check(t1.origin.distance_to(t2.origin) < 0.1, "net round trip position within 0.1 m (%.4f)" % t1.origin.distance_to(t2.origin))
	check((t1.basis.z - t2.basis.z).length() < 0.01, "net round trip heading matches")
	check(is_equal_approx(o2.train.hp, o.train.hp) and o2.stalled == o.stalled, "net round trip hp/stalled match")
	# corner heading: past the turn the train faces north (-Z)
	o.train.set_distance(320.0)
	var fwd: Vector3 = -o.train.global_transform.basis.z
	check(fwd.dot(Vector3(0, 0, -1)) > 0.95, "after the corner the train heads north (fwd=%s)" % str(fwd))

	# 8) completion at the end of the path
	o.train.set_distance(o.get_path_length() - 2.0)
	_tick(o, 2.0, ps, ps)
	check(o.is_complete() and is_equal_approx(o.progress, 1.0), "objective completes at the end of the path")
	check(o.train.state == &"done", "train state done after completion")

	# 9) reset on wipe (fresh instance)
	var o3: Node = _make_obj(fm, path)
	o3.activate()
	_tick(o3, 4.0, [p2], [p2])
	o3.reset_progress()
	check(o3.get_distance() < 0.001 and is_equal_approx(o3.progress, 0.0), "reset_progress returns the train to the start")

	print("escort: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
