extends SceneTree
## Headless test for BossBase: one-way phases, phase callbacks, debug_set_phase, scheduler, arena dressing, boss signals.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_boss_base.gd

var _fails: int = 0


class StubBoss extends "res://entities/bosses/BossBase.gd":
	var entered: Array = []
	var fired: int = 0

	func _init() -> void:
		super._init()
		enemy_type = &"stub_boss"
		max_hp = 1000.0
		max_shield = 0.0
		phase_thresholds = [0.7, 0.4, 0.1]

	func _on_phase_entered(phase: int) -> void:
		entered.append(phase)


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


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var b := StubBoss.new()
	b.apply_spawn_data({"x": {"arena_center": Vector3(10, 0, 10), "arena_radius": 25.0}})
	world.add_child(b)
	b.global_position = Vector3(10, 0.5, 10)
	await _frames(2)
	_check(b.is_boss, "is_boss set")
	_check(b.phase_count() == 4, "phase_count = thresholds + 1")
	_check(b.entered == [1], "phase 1 entered once at spawn (%s)" % str(b.entered))
	_check(b.arena_center.is_equal_approx(Vector3(10, 0, 10)) and is_equal_approx(b.arena_radius, 25.0), "arena opts applied (%s r=%.1f)" % [str(b.arena_center), b.arena_radius])
	_check(b.get_node_or_null("BossArena") != null and b.get_node_or_null("BossArena/HoloBarrier") != null, "arena dressing + holo barrier built")
	_check(b.get_node_or_null("NetSync") is MultiplayerSynchronizer, "NetSync present on boss")

	# damage through thresholds; big hit skipping 2 phases must still enter each once
	var hp_total: float = b.hp
	b.apply_damage(hp_total * 0.35, Vector3.ZERO, null, &"kinetic", false)
	await _frames(1)
	_check(b.net_phase == 2 and b.entered == [1, 2], "35%% dmg -> phase 2 (%d %s)" % [b.net_phase, str(b.entered)])
	b.heal(hp_total)
	await _frames(1)
	_check(b.net_phase == 2, "healing never reverts phase")
	b.debug_set_phase(4)
	await _frames(1)
	_check(b.net_phase == 4 and b.entered == [1, 2, 3, 4], "debug_set_phase(4) walks 3 and 4 (%s)" % str(b.entered))
	_check(not b.is_dead, "debug_set_phase does not kill")

	# scheduler
	b.after(0.05, func() -> void: b.fired += 1)
	b.start_cooldown(&"slam", 0.05)
	_check(not b.cooldown_ready(&"slam"), "cooldown not ready right after start")
	await _frames(12)
	_check(b.fired == 1, "after() fires once (%d)" % b.fired)
	_check(b.cooldown_ready(&"slam"), "cooldown ready after expiry")

	# death clears scheduler
	b.after(0.05, func() -> void: b.fired += 100)
	b.apply_damage(999999.0, Vector3.ZERO, null, &"kinetic", false)
	await _frames(12)
	_check(b.is_dead and b.fired == 1, "death cancels scheduled callbacks")
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
