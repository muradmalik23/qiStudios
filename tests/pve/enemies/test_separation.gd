extends SceneTree
## Headless test: host-side separation steering. 12 robots chasing one player must end up spread out
## (min pairwise distance above a threshold) and noticeably wider than the same swarm with separation off.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_separation.gd

const U = preload("res://tests/pve/enemies/eb_test_util.gd")
const TYPE: StringName = &"boiler_hound"
const COUNT: int = 12
const MIN_PAIR_M: float = 1.2

var _fails: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _secs(s: float) -> void:
	var n: int = int(ceil(s * float(Engine.physics_ticks_per_second)))
	for i in n:
		await physics_frame


func _spawn_swarm(svc: Node, sep_on: bool) -> Array:
	var out: Array = []
	seed(1234)
	for i in COUNT:
		var p := Vector3(randf_range(-1.2, 1.2), 0.5, -22.0 + randf_range(-1.2, 1.2))
		var e: Node = svc.call(&"spawn_enemy", TYPE, p, {"force": true})
		if e == null:
			continue
		if not sep_on:
			e.set(&"eb_sep_weight", 0.0)
		out.append(e)
	return out


func _stats(units: Array) -> Vector2:
	var min_pair: float = INF
	var nn_sum: float = 0.0
	var n: int = 0
	for i in units.size():
		var a: Node3D = units[i]
		if not is_instance_valid(a):
			continue
		var nn: float = INF
		for j in units.size():
			if i == j or not is_instance_valid(units[j]):
				continue
			var d: float = Vector2(a.global_position.x, a.global_position.z).distance_to(Vector2((units[j] as Node3D).global_position.x, (units[j] as Node3D).global_position.z))
			nn = minf(nn, d)
			if j > i:
				min_pair = minf(min_pair, d)
		if nn < INF:
			nn_sum += nn
			n += 1
	return Vector2(min_pair, nn_sum / maxf(1.0, float(n)))


func _run() -> void:
	var world: Node3D = U.make_world(root)
	var player := U.FakePlayer.new()
	player.name = "7"
	world.add_child(player)
	player.global_position = Vector3(0, 0, 0)
	var svc: Node = U.mount(world)
	await _secs(0.05)
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return

	var on_units: Array = _spawn_swarm(svc, true)
	_check(on_units.size() == COUNT, "spawned %d %s" % [on_units.size(), TYPE])
	await _secs(6.0)
	var s_on: Vector2 = _stats(on_units)
	var near_on: int = 0
	for u: Node3D in on_units:
		if is_instance_valid(u) and u.global_position.distance_to(player.global_position) < 14.0:
			near_on += 1
	print("SEP ON : min pair %.2f m, mean nearest-neighbour %.2f m, %d/%d within 14 m of player" % [s_on.x, s_on.y, near_on, COUNT])
	for u: Node in on_units:
		if is_instance_valid(u):
			u.queue_free()
	await _secs(0.2)

	var off_units: Array = _spawn_swarm(svc, false)
	await _secs(6.0)
	var s_off: Vector2 = _stats(off_units)
	print("SEP OFF: min pair %.2f m, mean nearest-neighbour %.2f m" % [s_off.x, s_off.y])

	_check(near_on >= COUNT - 2, "swarm still converges on the player with separation on")
	_check(s_on.x > MIN_PAIR_M, "min pairwise distance %.2f > %.1f m with separation" % [s_on.x, MIN_PAIR_M])
	_check(s_on.y > s_off.y * 1.15, "separation widens the swarm (NN %.2f vs %.2f off)" % [s_on.y, s_off.y])
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
