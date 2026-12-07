extends SceneTree
## Match ↔ EnemyService prewarm hook (docs/pve/requests/enemies_to_match_prewarm_hook.md):
## the match-level prewarm fires once during the intro with no await, and each boss type is warmed once
## in the breather before its leg (or at leg start). A service without prewarm() is ignored.
##   Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_boss_prewarm.gd

const Kit := preload("res://tests/pve/match/fakes/MatchTestKit.gd")

var kit: Kit


class FakeService extends Node:
	var calls: Array = []

	func prewarm(camera: Camera3D = null, opts: Dictionary = {}) -> Dictionary:
		calls.append([camera, opts.duplicate(true)])
		await get_tree().process_frame  # coroutine like the real one; callers must not block on it
		return {"ok": true}


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	await process_frame
	kit = Kit.new(self)
	var m: Node = kit.setup(1, &"full", 4242, {})
	var svc := FakeService.new()
	svc.name = "FakeEnemyService"
	svc.add_to_group(&"enemy_service")
	kit.world.add_child(svc)
	kit.mount()
	kit.check(kit.state() == &"intro", "intro (got %s)" % kit.state())
	kit.run(0.5)
	var match_calls: int = 0
	for c: Array in svc.calls:
		if not (c[1] as Dictionary).has("types"):
			match_calls += 1
	kit.check(match_calls == 1, "match-level prewarm fired exactly once during the intro (got %d)" % match_calls)
	kit.check(kit.state() == &"intro", "intro not advanced by the prewarm")
	m.call(&"intro_finished")
	kit.run(0.3)
	kit.check(kit.state() != &"intro", "intro_finished still advances (state %s)" % kit.state())
	# Find the first boss leg and fake the breather before it.
	var steps: Array = (m.get(&"route") as Dictionary).get("steps", [])
	var bi: int = -1
	for i: int in steps.size():
		if steps[i] is Dictionary and str((steps[i] as Dictionary).get("kind", "")) == "boss":
			bi = i
			break
	kit.check(bi > 0, "route has a boss leg after a sector (index %d)" % bi)
	if bi > 0:
		var bid := StringName(str((steps[bi] as Dictionary).get("id", "")))
		var before: int = svc.calls.size()
		m.set(&"step_index", bi - 1)
		m.call(&"debug_force_state", &"sector", &"breather")
		m.call(&"step", 0.05)
		m.call(&"step", 0.05)
		var boss_calls: Array = []
		for j: int in range(before, svc.calls.size()):
			boss_calls.append(svc.calls[j])
		kit.check(boss_calls.size() == 1, "one boss warm in the breather before the boss leg (got %d)" % boss_calls.size())
		if boss_calls.size() >= 1:
			var o: Dictionary = boss_calls[0][1]
			kit.check(boss_calls[0][0] == null and o.get("types", []) == [bid] and float(o.get("settle_sec", -1.0)) == 0.0
				and o.get("wait_player", true) == false, "boss warm args types=[%s] settle 0 wait_player false (got %s)" % [bid, str(o)])
		m.set(&"step_index", bi)
		m.call(&"debug_force_state", &"boss", &"active")
		m.call(&"step", 0.05)
		kit.check(svc.calls.size() == before + 1, "boss leg start does not warm the same boss again")
	# A service lacking prewarm() must be harmless.
	svc.remove_from_group(&"enemy_service")
	var bare := Node.new()
	bare.add_to_group(&"enemy_service")
	kit.world.add_child(bare)
	m.set(&"_prewarm_bosses", {})
	m.call(&"step", 0.05)
	kit.check(true, "service without prewarm(): no error")
	await kit.teardown_world()
	print("test_boss_prewarm: %d checks passed, %d failed" % [kit.passes, kit.fails])
	if kit.fails == 0:
		print("PASS: test_boss_prewarm")
	Kit.join_audio_threads()
	for _i: int in 5:
		await process_frame
	quit.call_deferred(1 if kit.fails > 0 else 0)
