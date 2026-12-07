extends SceneTree
## Weapons worker F — Pete-Bot teardown safety (regression for "PeteBotDrone.gd:501 send_net on a freed object").
## Spawns a drone through a REAL WeaponRig, then tears the owner/rig/drone down in hostile orders.
## Pass = all asserts true AND the log contains no "SCRIPT ERROR" (runner greps it).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w13_teardown.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const BEH_PATH := "res://entities/weapons/behaviors/deploy_drone.gd"


func _initialize() -> void:
	_run.call_deferred()


func _spawn(B: Script) -> Dictionary:
	B.call(&"reset_state")
	var w: Dictionary = H.build(self, {"rig": true})
	await H.await_physics(self, 2)
	var r: Dictionary = H.server_fire_behavior(w, &"pete_bot_drone", Vector3.FORWARD)
	var d: Node3D = B.call(&"get_slot_drone", 1)
	return {"w": w, "drone": d, "ok": bool((r["fx"] as Dictionary).get("ok", false))}


func _run() -> void:
	var B: Script = load(BEH_PATH)

	# A) owner player (with its rig) and the drone queue_free'd in the same frame.
	var s: Dictionary = await _spawn(B)
	H.ok(s["ok"] and s["drone"] != null, "A: drone deployed via real rig")
	var w: Dictionary = s["w"]
	if s["drone"] != null:
		(w["player"] as Node).queue_free()
		(s["drone"] as Node).queue_free()
	await H.await_physics(self, 4)
	H.ok(not is_instance_valid(s["drone"]), "A: drone gone after same-frame free")
	(w["root"] as Node).queue_free()
	await H.await_physics(self, 2)

	# B) owner+rig freed synchronously, then the drone is expired explicitly (send_net with freed rig).
	s = await _spawn(B)
	w = s["w"]
	var d: Node = s["drone"]
	H.ok(d != null, "B: drone deployed")
	if d != null:
		(w["player"] as Node).free()
		H.ok(not is_instance_valid(w["rig"]), "B: rig is freed")
		d.call(&"expire", &"test_teardown")
		H.ok(bool(d.get("dead")), "B: expire() completed with freed rig")
	await H.await_physics(self, 4)
	H.ok(not is_instance_valid(d), "B: drone freed itself")
	(w["root"] as Node).queue_free()
	await H.await_physics(self, 2)

	# C) owner+rig freed; the drone's own physics tick notices (owner_gone) and tears down.
	s = await _spawn(B)
	w = s["w"]
	d = s["drone"]
	H.ok(d != null, "C: drone deployed")
	if d != null:
		(w["player"] as Node).free()
	await H.await_physics(self, 6)
	H.ok(not is_instance_valid(d), "C: drone self-expired on owner_gone")
	H.ok((B.call(&"get_slot_drones", 1) as Array).filter(func(x): return is_instance_valid(x)).is_empty(), "C: behavior has no live slot drones")
	(w["root"] as Node).queue_free()
	await H.await_physics(self, 2)

	# D) drone freed first, owner later; behavior queries must not touch the freed drone.
	s = await _spawn(B)
	w = s["w"]
	d = s["drone"]
	if d != null:
		d.free()
	var after: Variant = B.call(&"get_slot_drone", 1)
	H.ok(after == null or is_instance_valid(after), "D: get_slot_drone safe after drone freed")
	(w["player"] as Node).queue_free()
	await H.await_physics(self, 3)
	(w["root"] as Node).queue_free()
	await H.await_physics(self, 2)
	H.done(self)
