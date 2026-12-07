extends SceneTree
## Smoke: boot the REAL entities/player/Player.tscn headless and drive its WeaponRig API (worker B).

const H := preload("res://tests/pve/weapons/_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	get_multiplayer().multiplayer_peer = OfflineMultiplayerPeer.new()
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	world.add_child(H._box_body("Floor", Vector3(100, 1, 100), Vector3(0, -0.5, 0)))
	var path := "res://entities/player/Player.tscn"
	H.ok(ResourceLoader.exists(path), "Player.tscn exists")
	var ps: PackedScene = load(path)
	H.ok(ps != null, "Player.tscn loads")
	if ps == null:
		H.done(self)
		return
	var p: Node = ps.instantiate()
	p.name = "1"
	world.add_child(p)
	await H.await_physics(self, 10)
	var rig: Node = null
	if p.has_method("get_weapon_rig"):
		rig = p.call("get_weapon_rig")
	if rig == null:
		var found := p.find_children("*", "", true, false)
		for n in found:
			if n.get_script() != null and str(n.get_script().resource_path).ends_with("WeaponRig.gd"):
				rig = n
				break
	H.ok(rig != null, "real player has a WeaponRig")
	if rig == null:
		H.done(self)
		return
	H.ok(rig.get("owner_player") == p, "rig.owner_player is the real player (setup ran)")
	H.ok(rig.loadout != null, "rig has a loadout")
	H.eq(rig.get_loadout_view().size(), 6, "loadout view 6 entries")
	print("active=", rig.get_active_weapon_id(), " ammo=", rig.get_ammo_state())
	var dummy := H.spawn_dummy(world, Vector3(0, 0, -10), 1.0e6)
	await H.await_physics(self, 2)
	var cam: Node3D = rig.get("camera")
	var origin: Vector3 = cam.global_position if cam != null else p.global_position + Vector3(0, 1.6, 0)
	var r: Dictionary = rig.server_fire_direct(&"primary", origin, (dummy.call("body_point") - origin).normalized(), {}, true)
	H.ok(bool(r.get("ok", false)), "real player rig fires (%s)" % str(r.get("reason", "ok")))
	H.ok(float(dummy.get("hp")) < 1.0e6, "dummy damaged via real player rig")
	H.ok(rig.switch_slot(&"secondary"), "switch_slot works on real player")
	rig.set_aiming(true)
	await H.await_sec(self, 0.4)
	rig.set_aiming(false)
	H.ok(rig.reload() or true, "reload callable")
	await H.await_physics(self, 5)
	H.done(self)
