extends RefCounted
## Per-weapon hold data for operator bodies: weapon class, where the grip sits relative to the chest
## (aim frame, character space: -Z forward, +X right, +Y up, metres at Rig scale 1), the right/left
## wrist targets in weapon-local space and recoil scale. Uses Marker3D sockets when the world model
## has them ("Grip", "Foregrip"/"Support"), otherwise derives them from the model AABB + class table.
## Built only when the weapon changes (allocations allowed there).

const VF := preload("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
const Lib := preload("res://entities/characters/OperatorAnimLibrary.gd")
const Poser := preload("res://entities/characters/OperatorPoser.gd")

## Hand-local vector from the wrist (hand bone origin) to the palm contact point.
const PALM_R := Vector3(-0.022, 0.078, 0.0)
const PALM_L := Vector3(0.022, 0.078, 0.0)

const MELEE_ONE_HAND := [&"unfinished_p_boomerang"]


static func classify(weapon_id: StringName) -> StringName:
	if weapon_id == &"":
		return &"rifle"
	var slot := VF.slot_of(weapon_id)
	match slot:
		&"primary":
			return &"rifle"
		&"secondary":
			return &"pistol"
		&"heavy":
			return &"heavy"
		&"melee":
			return &"melee1h" if MELEE_ONE_HAND.has(weapon_id) else &"melee2h"
		&"gadget":
			return &"gadget"
	return &"rifle"


static func _marker(model: Node3D, names: Array) -> Node3D:
	for n: String in names:
		var m := model.find_child(n, true, false) as Node3D
		if m != null:
			return m
	return null


static func _local_xform(model: Node3D, n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != model:
		if cur is Node3D:
			x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x


static func _wrist(point: Vector3, rot: Quaternion, palm: Vector3) -> Transform3D:
	return Transform3D(Basis(rot), point - Basis(rot) * palm)


## Returns {cls, hold:Vector3, grip_r:Transform3D, grip_l:Transform3D, two_hand:bool,
##          palm_r:Vector3, palm_l:Vector3 (weapon-local palm targets), magwell:Vector3,
##          recoil:float, muzzle:Node3D, muzzle_local:Vector3, length:float}
static func build(model: Node3D, weapon_id: StringName) -> Dictionary:
	Lib.library()  # make sure calibration exists
	var cls := classify(weapon_id)
	var bb := VF.model_aabb(model) if model != null else AABB(Vector3(-0.05, -0.1, -0.5), Vector3(0.1, 0.2, 0.7))
	var front := minf(bb.position.z, -0.05)
	var back := maxf(bb.end.z, 0.0)
	var rh := Lib.grip_hand_r
	# Left hand under a handguard: palm up/in, fingers wrapping forward-right, thumb along the left side.
	var lh_fore := Poser.basis_from_xy(Vector3(0.22, 0.95, 0.12), Vector3(0.62, -0.12, -0.78))
	var p := {
		"cls": cls, "hold": Vector3(0.11, 0.10, -0.30), "two_hand": true, "recoil": 1.0,
		"palm_r": Vector3(0.0, -0.035, 0.012), "palm_l": Vector3(0.0, -0.03, -0.3),
		"magwell": Vector3(0.0, -0.10, -0.10), "length": bb.size.z,
	}
	var lrot := lh_fore
	match cls:
		&"rifle":
			var stock := clampf(back, 0.12, 0.32)
			p["hold"] = Vector3(0.115, 0.105, -0.035 - stock * 0.92)
			p["palm_l"] = Vector3(0.0, -0.035, clampf(front * 0.52, -0.36, -0.2))
			p["magwell"] = Vector3(0.0, -0.10, clampf(front * 0.22, -0.16, -0.06))
		&"heavy":
			var stock := clampf(back, 0.10, 0.30)
			p["hold"] = Vector3(0.14, 0.0, -0.06 - stock * 0.8)
			p["palm_l"] = Vector3(0.0, -0.05, clampf(front * 0.42, -0.36, -0.2))
			p["magwell"] = Vector3(0.0, -0.12, clampf(front * 0.2, -0.16, -0.06))
			p["recoil"] = 1.6
		&"pistol":
			p["hold"] = Vector3(0.035, 0.07, -0.40)
			p["recoil"] = 0.7
			p["magwell"] = Vector3(0.0, -0.13, 0.02)
		&"melee2h":
			p["hold"] = Vector3(0.16, -0.18, -0.24)
			p["palm_r"] = Vector3(0.0, -0.08, 0.0)
			p["palm_l"] = Vector3(0.0, -0.26, 0.0)
			p["recoil"] = 0.0
			lrot = Poser.basis_from_xy(Vector3(1, 0, 0.2), Vector3(0.1, -0.15, -0.98))
		&"melee1h", &"gadget":
			p["hold"] = Vector3(0.2, -0.22, -0.26)
			p["two_hand"] = false
			p["recoil"] = 0.0 if cls == &"melee1h" else 0.3
	if model != null:
		var g := _marker(model, ["Grip", "grip", "GripR"])
		if g != null:
			p["palm_r"] = _local_xform(model, g).origin
		var f := _marker(model, ["Foregrip", "foregrip", "Support", "GripL"])
		if f != null:
			p["palm_l"] = _local_xform(model, f).origin
			p["two_hand"] = true
	p["grip_r"] = _wrist(p["palm_r"], rh, PALM_R)
	if cls == &"pistol":
		var gr: Transform3D = p["grip_r"]
		p["grip_l"] = gr * Lib.support_rel
		p["palm_l"] = (gr * Lib.support_rel) * PALM_L
	else:
		p["grip_l"] = _wrist(p["palm_l"], lrot, PALM_L)
	var mz: Node3D = model.find_child("Muzzle", true, false) as Node3D if model != null else null
	p["muzzle"] = mz
	p["muzzle_local"] = _local_xform(model, mz).origin if mz != null else Vector3(0, 0.03, front)
	return p
