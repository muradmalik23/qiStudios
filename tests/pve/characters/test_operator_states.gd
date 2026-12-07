extends SceneTree
## OperatorCharacter states: every mode reachable, no NaN bone poses, feet on the ground in idle/walk,
## downed/crawl keeps the hips low and moves, death plays once and holds, directional locomotion.

const OC := preload("res://entities/characters/OperatorCharacter.gd")
const VF := preload("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
const DT := 1.0 / 60.0

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		print("FAIL: ", what)
		_fails += 1


func _run(c: Node3D, frames: int) -> void:
	for i in frames:
		c.advance(DT)


func _finite(c: Node3D) -> bool:
	var sk: Skeleton3D = c.get_skeleton()
	for i in sk.get_bone_count():
		var q := sk.get_bone_pose_rotation(i)
		var p := sk.get_bone_pose_position(i)
		if not (q.is_finite() and p.is_finite()) or absf(q.length() - 1.0) > 0.01:
			return false
	return true


func _foot_min(c: Node3D) -> float:
	return minf(c.get_bone_position_local("DEF-foot.L").y, c.get_bone_position_local("DEF-foot.R").y)


func _initialize() -> void:
	await process_frame
	for variant in [0, 2]:
		var c: Node3D = OC.new()
		root.add_child(c)
		c.set_auto_advance(false)
		c.build(variant, OC.PALETTE[variant])
		c.set_weapon_model(VF.build_world_model(&"zucrow_carbine"), &"zucrow_carbine")
		var tag := "v%d" % variant
		_run(c, 30)
		_check(c.get_mode() == OC.MODE_LOCO and _finite(c), "%s idle: loco mode, finite pose" % tag)
		var fm := _foot_min(c)
		_check(fm > 0.02 and fm < 0.16, "%s idle feet on the ground (ankle %.3f)" % [tag, fm])
		# Walk / run / sprint / crouch / strafe / backpedal: lowest foot over a cycle stays grounded.
		var cases := [["walk", Vector3(0, 0, -1.4), false, false], ["run", Vector3(0, 0, -6.2), false, false],
			["sprint", Vector3(0, 0, -10.4), true, false], ["crouch", Vector3(0, 0, -3.6), false, true],
			["strafe_r", Vector3(6.2, 0, 0), false, false], ["strafe_l", Vector3(-6.2, 0, 0), false, false],
			["backpedal", Vector3(0, 0, 6.2), false, false]]
		for cs: Array in cases:
			c.set_motion(cs[1], true, cs[2], cs[3], false)
			_run(c, 30)
			var lo := 9.0
			var ok := true
			for i in 60:
				c.advance(DT)
				lo = minf(lo, _foot_min(c))
				ok = ok and _finite(c)
			_check(ok and lo < 0.16, "%s %s: finite, a foot reaches the ground (min ankle %.3f)" % [tag, cs[0], lo])
		c.set_motion(Vector3.ZERO, false, false, false, false)
		_run(c, 20)
		_check(_finite(c), "%s airborne finite" % tag)
		c.set_motion(Vector3(0, 0, -14.5), true, false, true, true)
		_run(c, 30)
		_check(c.get_mode() == OC.MODE_SIT and c.get_bone_position_local("DEF-hips").y < 0.6, "%s slide lowers the hips (%.2f)" % [tag, c.get_bone_position_local("DEF-hips").y])
		c.set_motion(Vector3.ZERO, true, false, false, false)
		c.set_reviving(true)
		_run(c, 40)
		_check(c.get_mode() == OC.MODE_REVIVE and c.get_bone_position_local("DEF-hips").y < 0.75, "%s revive kneel (hips %.2f)" % [tag, c.get_bone_position_local("DEF-hips").y])
		c.set_reviving(false)
		c.set_seated(true, {"hip_h": 0.5, "arms": &"wheel"})
		_run(c, 30)
		_check(c.get_mode() == OC.MODE_DRIVE, "%s seated with arms=wheel -> drive" % tag)
		c.set_seated(false)
		# Downed + crawl (sidearm).
		c.set_weapon_model(VF.build_world_model(&"slide_rule_sidearm"), &"slide_rule_sidearm")
		c.set_life(1)
		_run(c, 40)
		var hy: float = c.get_bone_position_local("DEF-hips").y
		_check(c.get_mode() == OC.MODE_DOWNED and hy < 0.35 and _finite(c), "%s downed hips low (%.3f)" % [tag, hy])
		c.set_motion(Vector3(0, 0, -1.5), true, false, false, false)
		_run(c, 20)
		var hmax := 0.0
		var p0: Vector3 = c.get_bone_position_local("DEF-foot.L")
		var travel := 0.0
		for i in 60:
			c.advance(DT)
			hmax = maxf(hmax, c.get_bone_position_local("DEF-hips").y)
			var p1: Vector3 = c.get_bone_position_local("DEF-foot.L")
			travel += p1.distance_to(p0)
			p0 = p1
		_check(hmax < 0.4 and travel > 0.1, "%s crawl keeps hips low (max %.3f) and the legs move (%.2f m)" % [tag, hmax, travel])
		_check(c.get_muzzle_world_position().y < 1.2, "%s downed sidearm held low" % tag)
		# Death.
		c.set_motion(Vector3.ZERO, true, false, false, false)
		c.set_life(2)
		_run(c, 240)
		var h1: Vector3 = c.get_bone_position_local("DEF-head")
		_run(c, 120)
		var h2: Vector3 = c.get_bone_position_local("DEF-head")
		_check(c.get_mode() == OC.MODE_DEATH and h2.y < 0.45 and h1.distance_to(h2) < 0.01, "%s death plays once and holds (head %.2f, drift %.4f)" % [tag, h2.y, h1.distance_to(h2)])
		c.set_life(0)
		_run(c, 30)
		_check(c.get_mode() == OC.MODE_LOCO and _finite(c), "%s back to alive" % tag)
		c.queue_free()
	await process_frame
	quit(1 if _fails > 0 else 0)
