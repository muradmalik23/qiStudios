extends SceneTree
## Weapons worker F — smoke test of all 4 F gadgets through the REAL WeaponRig host pipeline (H.fire_at).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_f_rig_smoke.gd

const H := preload("res://tests/pve/weapons/_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _try(rig: Node, slot: StringName, id: StringName, target: Vector3) -> Dictionary:
	var gave: bool = bool(rig.call(&"give_weapon", slot, id, 0))
	H.ok(gave, "%s: give_weapon(%s)" % [id, slot])
	var fx: Dictionary = H.fire_at(rig, slot, target, {}, {"ignore_rate": true})
	H.ok(bool(fx.get("ok", false)), "%s: fired through rig host path (reason=%s)" % [id, str(fx.get("reason", ""))])
	return fx


func _run() -> void:
	var w: Dictionary = H.build(self, {"rig": true})
	await H.await_physics(self, 3)
	var rig: Node = w["rig"]
	H.ok(rig != null, "real WeaponRig built")
	if rig == null:
		H.done(self)
		return
	var fwd := Vector3(0, 1.2, -8)
	var e1: Dictionary = await _fire_and_wait(rig, &"gadget1", &"textbook_grenade", fwd)
	await _fire_and_wait(rig, &"gadget2", &"pete_bot_drone", fwd)
	H.ok(not get_nodes_in_group_safe(&"player_faction_decoy").is_empty(), "drone exists in world")
	await _fire_and_wait(rig, &"gadget1", &"bluelight_emp", fwd)
	await _fire_and_wait(rig, &"gadget2", &"detour_wall", fwd)
	H.ok(not get_nodes_in_group_safe(&"detour_wall").is_empty(), "detour wall exists in world")
	var view: Array = rig.call(&"get_loadout_view")
	for v in view:
		if str((v as Dictionary).get("slot", "")) in ["gadget1", "gadget2"]:
			print("INFO: view ", v)
	H.done(self)


func _fire_and_wait(rig: Node, slot: StringName, id: StringName, target: Vector3) -> Dictionary:
	var fx: Dictionary = _try(rig, slot, id, target)
	await H.await_physics(self, 3)
	return fx


func get_nodes_in_group_safe(g: StringName) -> Array:
	return root.get_tree().get_nodes_in_group(g)
