extends SceneTree
## Weapon orientation: aiming level (idle and while firing), every weapon points forward
## (weapon -Z · character forward > 0.8; for guns also grip->muzzle · forward > 0.8), on the Anvil body (v0)
## and a mannequin fallback variant (v1). Aim pitch is visually clamped to about ±60°, and aim
## up / down tilt the barrel the right way with the stock kept near the shoulder.

const OC := preload("res://entities/characters/OperatorCharacter.gd")
const VF := preload("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
const DT := 1.0 / 60.0

const WEAPONS := [&"zucrow_carbine", &"coil_nailer_2k1", &"cryo_scatter_12", &"tesla_arc_rifle",
	&"slide_rule_sidearm", &"grade_curve_revolver", &"train_whistle_cannon", &"lorentz_railgun",
	&"tailgate_grill", &"drum_mortar", &"boilermaker_sledge", &"unfinished_p_boomerang",
	&"pete_bot_drone", &"textbook_grenade", &"bluelight_emp", &"detour_wall"]
const GUN_CLASSES := [&"rifle", &"heavy", &"pistol"]

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		print("FAIL: ", what)
		_fails += 1


func _settle(c: Node3D, n: int) -> void:
	for i in n:
		c.advance(DT)


func _fwd_dots(c: Node3D, model: Node3D) -> Vector2:
	var fwd: Vector3 = -c.global_transform.basis.z.normalized()
	var wf: Vector3 = -model.global_transform.basis.z.normalized()
	var md := 2.0
	var cls: StringName = c.get_weapon_class()
	if GUN_CLASSES.has(cls):
		var grip: Vector3 = c.get_grip_target_world(true)
		var mz: Vector3 = c.get_muzzle_world_position()
		if grip.is_finite() and mz.is_finite() and grip.distance_to(mz) > 0.05:
			md = (mz - grip).normalized().dot(fwd)
	return Vector2(wf.dot(fwd), md)


func _initialize() -> void:
	await process_frame
	for variant in [0, 1]:
		var c: Node3D = OC.new()
		root.add_child(c)
		c.rotation.y = 0.7   # non-trivial facing so a world-space bug cannot hide
		c.set_auto_advance(false)
		c.build(variant, OC.PALETTE[variant])
		for w: StringName in WEAPONS:
			var model: Node3D = VF.build_world_model(w)
			c.set_weapon_model(model, w)
			c.set_motion(Vector3.ZERO, true, false, false, false)
			c.set_aim(0.0, 0.0)
			_settle(c, 40)
			var d := _fwd_dots(c, model)
			var cls: StringName = c.get_weapon_class()
			_check(d.x > 0.8, "v%d %s (%s) level: weapon -Z . forward = %.2f" % [variant, w, cls, d.x])
			if d.y <= 1.0:
				_check(d.y > 0.8, "v%d %s level: grip->muzzle . forward = %.2f" % [variant, w, d.y])
			if GUN_CLASSES.has(cls):
				c.play_fire(1.0)
				_settle(c, 3)
				var df := _fwd_dots(c, model)
				_check(df.x > 0.8, "v%d %s mid-recoil: weapon -Z . forward = %.2f" % [variant, w, df.x])
				_settle(c, 30)
		# Pitch: up/down tilt the right way, visual clamp ~60°, stock stays near the shoulder.
		for w: StringName in [&"zucrow_carbine", &"slide_rule_sidearm"]:
			var model: Node3D = VF.build_world_model(w)
			c.set_weapon_model(model, w)
			for pt: float in [1.4, -1.4]:
				c.set_aim(pt, 0.0)
				_settle(c, 40)
				var wf: Vector3 = -model.global_transform.basis.z.normalized()
				var elev := rad_to_deg(asin(clampf(wf.y, -1.0, 1.0)))
				var ok := elev * signf(pt) > 40.0 and absf(elev) < 66.0
				_check(ok, "v%d %s aim %+.1f rad: barrel elevation %.0f deg (expect 40..66, sign of aim)" % [variant, w, pt, elev])
				if w == &"zucrow_carbine":
					# Weapon origin (grip) must stay at chest height-ish: never down at the crotch.
					var grip_h: float = (c.global_transform.affine_inverse() * c.get_grip_target_world(true)).y
					_check(grip_h > 1.0, "v%d rifle aim %+.1f: grip height %.2f m (> 1.0, not at the hips)" % [variant, pt, grip_h])
			c.set_aim(0.0, 0.0)
		c.queue_free()
		await process_frame
	quit(1 if _fails > 0 else 0)
