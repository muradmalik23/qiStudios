extends "res://tests/pve/combat/combat_test_base.gd"
## Seated avatar pose (life_to_combat_vehicle_seats follow-up): PlayerAvatar.set_seated(bool, profile).
## Measures the real posed meshes: helmet top under head_max (Interceptor <= ~1.1 m), feet near the
## seat origin (cabin floor), hips at hip_h; and PlayerController picks the profile per vehicle spec.

const AvatarScript := preload("res://gameplay/revive/PlayerAvatar.gd")


func _pose(av: Node, frames: int, life_state: int = ALIVE, speed: float = 0.0) -> void:
	for i in frames:
		av.call(&"set_pose", life_state, speed, true, 0.0, 1.0 / 60.0)


func _max_mesh_y(n: Node) -> float:
	var best := -INF
	for c in n.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var ab: AABB = mi.global_transform * mi.get_aabb()
			best = maxf(best, ab.end.y)
		best = maxf(best, _max_mesh_y(c))
	return best


func _min_mesh_y(n: Node) -> float:
	var best := INF
	for c in n.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var ab: AABB = mi.global_transform * mi.get_aabb()
			best = minf(best, ab.position.y)
		best = minf(best, _min_mesh_y(c))
	return best


func _run() -> void:
	var av: Node3D = AvatarScript.new()
	_world.add_child(av)
	await physics_frames(1)
	if not check(av.has_method(&"set_seated"), "PlayerAvatar.set_seated exists"):
		return
	_pose(av, 90)
	var head: Node3D = av.get("_head")
	var hips: Node3D = av.get("_hips")
	var foot_l: Node3D = av.get("_foot_l")
	var stand_top := _max_mesh_y(head)
	info("standing/crouch-input helmet top %.2f m" % stand_top)

	var expect := {&"upright": 1.5, &"low": 1.10, &"straddle": 1.8}
	for preset: StringName in [&"upright", &"low", &"straddle"]:
		av.call(&"set_seated", true, preset)
		_pose(av, 120)
		var res: Dictionary = AvatarScript.resolve_seat_profile(preset)
		var top := _max_mesh_y(head)
		var feet := _min_mesh_y(foot_l)
		var hip_y := hips.global_position.y
		check(approx(hip_y, float(res["hip_h"]), 0.03), "%s: hips at %.2f m (want %.2f)" % [preset, hip_y, res["hip_h"]])
		check(top <= float(expect[preset]) + 0.06, "%s: helmet top %.2f m <= head_max %.2f (+0.06)" % [preset, top, expect[preset]])
		check(absf(feet) <= 0.12, "%s: feet at %.2f m (seat origin/cabin floor = 0)" % [preset, feet])
		check(float(res["knee"]) < 0.0 and float(res["thigh"]) > 1.0, "%s: thighs forward %.2f, knees bent %.2f" % [preset, res["thigh"], res["knee"]])
	# Interceptor clearance: well below the old crouch pose (~1.4 m).
	av.call(&"set_seated", true, &"low")
	_pose(av, 120)
	check(_max_mesh_y(head) <= 1.16, "low profile helmet clears ~1.1 m roof (%.2f)" % _max_mesh_y(head))
	# Dictionary override with a tighter roof: recline auto-increases to fit.
	var tight: Dictionary = AvatarScript.resolve_seat_profile({"preset": &"low", "head_max": 0.95})
	check(AvatarScript.seated_head_top(tight) <= 0.951, "head_max override reclines to fit (top %.2f, recline %.2f)" % [AvatarScript.seated_head_top(tight), tight["recline"]])
	# Unseat: back to the standing pose.
	av.call(&"set_seated", false)
	_pose(av, 120, ALIVE, 0.0)
	check(_max_mesh_y(head) > 1.3, "unseated: pose returns to standing/crouch (top %.2f)" % _max_mesh_y(head))
	# Seated is ignored while downed (life pose wins).
	av.call(&"set_seated", true, &"low")
	_pose(av, 120, DOWNED)
	check(hips.global_position.y < 0.3, "downed overrides seated (hips %.2f)" % hips.global_position.y)
	av.queue_free()

	# Controller: profile selection by vehicle spec + push to the avatar.
	var p: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	if p == null:
		return
	var gs := GDScript.new()
	gs.source_code = "extends Node3D\nvar vehicle_spec_id: StringName = &\"veh_pupd_interceptor\"\n"
	gs.reload()
	var veh: Node3D = Node3D.new()
	veh.set_script(gs)
	_world.add_child(veh)
	p.set("_active_vehicle", veh)
	p.set("_vehicle_seat_idx", 0)
	var prof: Variant = p.call("_avatar_seat_profile")
	check(prof is Dictionary and (prof as Dictionary).get("preset") == &"low" and (prof as Dictionary).get("arms") == &"wheel",
		"interceptor driver -> low preset, hands on wheel (%s)" % str(prof))
	veh.set("vehicle_spec_id", &"veh_spin_scooter")
	p.set("_vehicle_seat_idx", 0)
	prof = p.call("_avatar_seat_profile")
	check(prof is Dictionary and (prof as Dictionary).get("preset") == &"straddle", "scooter -> straddle (%s)" % str(prof))
	veh.set("vehicle_spec_id", &"veh_turbo_gator")
	p.set("_vehicle_seat_idx", 2)
	prof = p.call("_avatar_seat_profile")
	check(prof is Dictionary and (prof as Dictionary).get("preset") == &"upright" and (prof as Dictionary).get("arms") == &"weapon",
		"gator passenger -> upright, weapon pose (%s)" % str(prof))
	var pav: Variant = p.get("_avatar")
	if pav is Node and is_instance_valid(pav):
		p.set("_in_vehicle_seat", true)
		p.call("_update_avatar", 1.0 / 60.0)
		check(bool((pav as Node).get("seated")), "controller pushes seated=true to the avatar while in a seat")
		p.set("_in_vehicle_seat", false)
		p.set("_active_vehicle", null)
		p.set("_vehicle_seat_idx", -1)
		p.call("_update_avatar", 1.0 / 60.0)
		check(not bool((pav as Node).get("seated")), "controller clears seated on foot")
	else:
		p.set("_active_vehicle", null)
		p.set("_vehicle_seat_idx", -1)
		info("player has no _avatar instance")
	veh.queue_free()
