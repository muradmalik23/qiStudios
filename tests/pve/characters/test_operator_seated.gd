extends SceneTree
## Seated profiles (PlayerAvatar semantics): hips at hip_h, helmet top under head_max (+0.06 slack,
## as tests/pve/combat/test_seated_pose.gd), feet on the floor; downed overrides seated.
## Checked on the authored operator (v0) and a mannequin-fallback variant.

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


func _initialize() -> void:
	await process_frame
	var profiles: Array = [&"upright", &"low", &"straddle",
		{"hip_h": 0.40, "recline": 0.2, "head_max": 1.2},
		{"hip_h": 0.55, "recline": 0.1, "head_max": 1.45, "arms": &"wheel"}]
	for variant in [0, 3]:
		var c: Node3D = OC.new()
		root.add_child(c)
		c.set_auto_advance(false)
		c.build(variant, OC.PALETTE[variant])
		c.set_weapon_model(VF.build_world_model(&"zucrow_carbine"), &"zucrow_carbine")
		for prof: Variant in profiles:
			var want: Dictionary = OC.resolve_seat_profile(prof)
			c.set_seated(true, prof)
			for i in 60:
				c.advance(DT)
			var hips: float = c.get_bone_position_local("DEF-hips").y
			var top: float = c.get_head_top_height()
			var fl: float = c.get_bone_position_local("DEF-foot.L").y
			var fr: float = c.get_bone_position_local("DEF-foot.R").y
			var tag := "v%d %s" % [variant, prof]
			_check(absf(hips - float(want["hip_h"])) <= 0.03, "%s hips %.3f ~ hip_h %.2f" % [tag, hips, want["hip_h"]])
			_check(top <= float(want["head_max"]) + 0.06, "%s helmet top %.3f <= head_max %.2f" % [tag, top, want["head_max"]])
			_check(absf(fl) <= 0.12 and absf(fr) <= 0.12, "%s feet on the floor (%.3f, %.3f)" % [tag, fl, fr])
		c.set_seated(true, &"upright")
		c.set_life(1)
		for i in 40:
			c.advance(DT)
		_check(c.get_mode() == OC.MODE_DOWNED, "v%d downed overrides seated" % variant)
		c.set_life(0)
		c.set_seated(false)
		for i in 40:
			c.advance(DT)
		_check(c.get_bone_position_local("DEF-hips").y > 0.8, "v%d stands back up after unseating" % variant)
		c.queue_free()
	await process_frame
	quit(1 if _fails > 0 else 0)
