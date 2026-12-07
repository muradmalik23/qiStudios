extends SceneTree
## Hand IK: palms within 3 cm of the weapon grip targets (rifle, shotgun, pistol, revolver, heavy)
## across idle / aim up / aim down / run / crouch-walk, and the reload hand path stays finite.

const OC := preload("res://entities/characters/OperatorCharacter.gd")
const VF := preload("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
const DT := 1.0 / 60.0
const TOL := 0.03

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		print("FAIL: ", what)
		_fails += 1


func _err(c: Node3D, right: bool) -> float:
	var t: Vector3 = c.get_grip_target_world(right)
	if t == Vector3.INF:
		return -1.0
	return (c.get_palm_world(right) - t).length()


func _initialize() -> void:
	await process_frame
	var c: Node3D = OC.new()
	root.add_child(c)
	c.set_auto_advance(false)
	c.build(0, OC.PALETTE[0])
	var weapons := [&"zucrow_carbine", &"cryo_scatter_12", &"tesla_arc_rifle", &"slide_rule_sidearm",
		&"grade_curve_revolver", &"lorentz_railgun"]
	var poses := [["idle", Vector3.ZERO, 0.0, false], ["aim_up", Vector3.ZERO, 1.0, false],
		["aim_down", Vector3.ZERO, -0.9, false], ["run", Vector3(0, 0, -6.2), 0.0, false],
		["crouch_walk", Vector3(0, 0, -3.6), 0.0, true]]
	for w: StringName in weapons:
		c.set_weapon_model(VF.build_world_model(w), w)
		var two := false
		for ps: Array in poses:
			c.set_motion(ps[1], true, false, ps[3], false)
			c.set_aim(ps[2], 0.0)
			var er := 0.0
			var el := 0.0
			for i in 45:
				c.advance(DT)
				if i >= 25:
					er = maxf(er, _err(c, true))
					el = maxf(el, _err(c, false))
			two = two or el >= 0.0
			_check(er >= 0.0 and er < TOL, "%s %s right palm on grip (%.3f m)" % [w, ps[0], er])
			if el >= 0.0:
				_check(el < TOL, "%s %s left palm on support (%.3f m)" % [w, ps[0], el])
		if w == &"zucrow_carbine" or w == &"slide_rule_sidearm":
			_check(two, "%s is held two-handed" % w)
		c.set_motion(Vector3.ZERO, true, false, false, false)
		c.set_aim(0.0, 0.0)
	# Reload path.
	c.set_weapon_model(VF.build_world_model(&"zucrow_carbine"), &"zucrow_carbine")
	for i in 40:
		c.advance(DT)
	c.play_reload(1.5)
	var maxd := 0.0
	var ok := true
	var start: Vector3 = c.get_palm_world(false)
	for i in 100:
		c.advance(DT)
		var p: Vector3 = c.get_palm_world(false)
		ok = ok and p.is_finite()
		maxd = maxf(maxd, p.distance_to(start))
	_check(ok and maxd > 0.15, "reload: left hand leaves the support grip (%.2f m) and stays finite" % maxd)
	c.queue_free()
	await process_frame
	quit(1 if _fails > 0 else 0)
