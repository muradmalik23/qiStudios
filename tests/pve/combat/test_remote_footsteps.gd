extends "res://tests/pve/combat/combat_test_base.gd"
## Remote-player footsteps (audio_to_combat_remote_footsteps.md): PlayerAvatar plays sfx_player_footstep
## at each gait half-cycle only when enabled (remote copy) + grounded + moving; local player never.

const AvatarScript := preload("res://gameplay/revive/PlayerAvatar.gd")


func _sfx_requests(ad: Node) -> int:
	var c: Variant = ad.get("_counters")
	if c is Dictionary:
		return int((c as Dictionary).get("sfx_requests", 0))
	return -1


func _walk(av: Node, speed: float, seconds: float, life_state: int = ALIVE) -> void:
	var steps := int(seconds * 60.0)
	for i in steps:
		av.call(&"set_pose", life_state, speed, false, 0.0, 1.0 / 60.0)


func _run() -> void:
	var ad := root.get_node_or_null("AudioDirector")
	if not check(ad != null and _sfx_requests(ad) >= 0, "AudioDirector + sfx_requests counter available"):
		return
	var av: Node3D = AvatarScript.new()
	_world.add_child(av)
	await physics_frames(1)
	check(av.has_method(&"set_footstep_context"), "PlayerAvatar.set_footstep_context exists")

	# Disabled (default = local player) -> silent.
	var n0 := _sfx_requests(ad)
	_walk(av, 5.0, 2.0)
	check(_sfx_requests(ad) == n0, "no footsteps when disabled (local) (%d)" % (_sfx_requests(ad) - n0))

	# Remote, grounded, walking 5 m/s for 2 s: phase += 5*1.9*2 = 19 rad -> ~6 half-cycles.
	av.call(&"set_footstep_context", true, true)
	n0 = _sfx_requests(ad)
	_walk(av, 5.0, 2.0)
	var steps := _sfx_requests(ad) - n0
	check(steps >= 4 and steps <= 8, "remote grounded walk 2 s -> 4..8 footsteps (%d)" % steps)

	# Airborne -> silent.
	av.call(&"set_footstep_context", true, false)
	n0 = _sfx_requests(ad)
	_walk(av, 5.0, 2.0)
	check(_sfx_requests(ad) == n0, "no footsteps while airborne/sliding (%d)" % (_sfx_requests(ad) - n0))

	# Standing still / shuffling below 0.6 m/s -> silent.
	av.call(&"set_footstep_context", true, true)
	n0 = _sfx_requests(ad)
	_walk(av, 0.4, 3.0)
	check(_sfx_requests(ad) == n0, "no footsteps below 0.6 m/s (%d)" % (_sfx_requests(ad) - n0))

	# Downed crawl -> silent (crawl isn't a foot plant).
	n0 = _sfx_requests(ad)
	_walk(av, 1.5, 2.0, DOWNED)
	check(_sfx_requests(ad) == n0, "no footsteps while downed (%d)" % (_sfx_requests(ad) - n0))
	av.queue_free()

	# Controller integration: the offline local player's avatar must have footsteps disabled.
	var p: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	if p == null:
		return
	var pav: Variant = p.get("_avatar")
	if pav is Node and is_instance_valid(pav):
		await physics_frames(3)
		check(not bool((pav as Node).get("footsteps_enabled")), "local player's avatar footsteps disabled")
	else:
		info("local player has no _avatar instance (ok: nothing to play)")
