extends SceneTree
## Headless test: EnemyBase._repath_toward gets ground units around a wall between them and the target
## (generic ground chaser via the automatic re-path, and the Detour Dozer via its own drive) within a time limit.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_repath.gd

const U = preload("res://tests/pve/enemies/eb_test_util.gd")

var _fails: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## Returns seconds taken to get past the wall and within reach_m of the player, or -1 on timeout.
func _trial(svc: Node, player: Node3D, type_id: StringName, limit_s: float, reach_m: float) -> float:
	var e: Node = svc.call(&"spawn_enemy", type_id, Vector3(0.0, 0.5, -20.0), {"force": true})
	if e == null:
		print("NOTE: spawn failed for ", type_id)
		return -2.0
	var u: Node3D = e as Node3D
	await _frames(2)
	if e.has_method(&"alert_to"):
		e.call(&"alert_to", player.global_position)
	var hz: int = Engine.physics_ticks_per_second
	# Units stop at their preferred range; "reached" = past the wall and within that range (+2 m).
	reach_m = maxf(reach_m, float(e.get(&"preferred_range")) + 2.0)
	var t: float = 0.0
	var best: float = INF
	var result: float = -1.0
	while t < limit_s:
		await physics_frame
		t += 1.0 / float(hz)
		if not is_instance_valid(u):
			break
		var d: float = Vector2(u.global_position.x, u.global_position.z).distance_to(Vector2(player.global_position.x, player.global_position.z))
		best = minf(best, d)
		if u.global_position.z > -9.0 and d < reach_m:
			result = t
			break
	print("REPATH %s: %s (closest %.1f m, final pos %s)" % [type_id, ("reached in %.1fs" % result) if result >= 0.0 else "TIMEOUT", best, str(u.global_position) if is_instance_valid(u) else "freed"])
	if is_instance_valid(e):
		e.queue_free()
	await _frames(10)
	return result


func _run() -> void:
	var world: Node3D = U.make_world(root)
	var player := U.FakePlayer.new()
	player.name = "7"
	world.add_child(player)
	player.global_position = Vector3(0, 0, 0)
	U.add_wall(world, Vector3(0.0, 2.0, -10.0), Vector3(16.0, 4.0, 1.0))
	var svc: Node = U.mount(world)
	await _frames(3)
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return
	var extra: PackedStringArray = OS.get_cmdline_user_args()
	if not extra.is_empty():   # diagnostics: -- type1 type2 ...
		for tid: String in extra:
			await _trial(svc, player, StringName(tid), 20.0, 6.0)
		_finish()
		return
	# Delivery Bot = the Panopticon drone's reinforcement unit (generic ground chaser + automatic re-path).
	var t_bot: float = await _trial(svc, player, &"delivery_bot", 15.0, 6.0)
	_check(t_bot >= 0.0, "drone reinforcement (delivery_bot) gets around a 16 m wall within 15 s")
	var t_gk: float = await _trial(svc, player, &"groundskeeper", 20.0, 8.0)
	_check(t_gk >= 0.0, "generic ground robot (groundskeeper) gets around a 16 m wall within 20 s")
	var t_dozer: float = await _trial(svc, player, &"detour_dozer", 25.0, 8.0)
	_check(t_dozer >= 0.0, "Detour Dozer drives around a 16 m wall within 25 s")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
