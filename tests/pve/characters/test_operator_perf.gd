extends SceneTree
## CPU budget: average advance() cost per avatar with 1 / 5 / 20 avatars, near (full procedural)
## and far LOD (plain AnimationTree). Budget: <= 150 us per avatar near with 5 avatars.
## Measured with Time.get_ticks_usec around the whole advance loop (AnimationTree + procedural).

const OC := preload("res://entities/characters/OperatorCharacter.gd")
const VF := preload("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
const DT := 1.0 / 60.0
const BUDGET_US := 150.0

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		print("FAIL: ", what)
		_fails += 1


func _measure(n: int, far: bool) -> float:
	var ops: Array[Node3D] = []
	var wids := [&"zucrow_carbine", &"cryo_scatter_12", &"slide_rule_sidearm", &"tesla_arc_rifle", &"lorentz_railgun"]
	for i in n:
		var c: Node3D = OC.new()
		root.add_child(c)
		c.set_auto_advance(false)
		c.build(i % 5, OC.PALETTE[i % 5])
		c.set_weapon_model(VF.build_world_model(wids[i % 5]), wids[i % 5])
		c.set_far_lod(far)
		ops.append(c)
	var vels := [Vector3(0, 0, -6.2), Vector3(3, 0, -3), Vector3.ZERO, Vector3(0, 0, -10.4), Vector3(-6.2, 0, 0)]
	for i in n:
		ops[i].set_motion(vels[i % 5], true, i % 5 == 3, false, false)
		ops[i].set_aim(0.2 * (i % 3), 0.0)
	for f in 60:
		for c in ops:
			c.advance(DT)
	# Best-of-3 blocks of 120 frames to reject scheduler noise from other processes.
	var best := INF
	for block in 3:
		var t0 := Time.get_ticks_usec()
		for f in 120:
			if f % 20 == 0:
				for c in ops:
					c.play_fire(1.0)
			for c in ops:
				c.advance(DT)
		var us := float(Time.get_ticks_usec() - t0) / (120.0 * n)
		best = minf(best, us)
	for c in ops:
		c.queue_free()
	return best


func _initialize() -> void:
	await process_frame
	_measure(1, false)  # warm caches (library, calibration, first-call JIT-ish costs)
	var results := {}
	for n in [1, 5, 20]:
		for far in [false, true]:
			var us := _measure(n, far)
			results["%d_%s" % [n, "far" if far else "near"]] = us
			print("INFO: %2d avatars %s: %.1f us/avatar/frame" % [n, "far " if far else "near", us])
			await process_frame
	_check(float(results["5_near"]) <= BUDGET_US, "5 avatars near: %.1f us/avatar <= %d" % [results["5_near"], BUDGET_US])
	_check(float(results["5_far"]) < float(results["5_near"]), "far LOD is cheaper than near (%.1f < %.1f)" % [results["5_far"], results["5_near"]])
	await process_frame
	quit(1 if _fails > 0 else 0)
