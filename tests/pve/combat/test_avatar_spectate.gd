extends SceneTree
## Headless test: PlayerAvatar poses/vitals + SpectateCamera target selection/cycling.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/combat/test_avatar_spectate.gd

const AvatarScript := preload("res://gameplay/revive/PlayerAvatar.gd")
const SpectateScript := preload("res://gameplay/revive/SpectateCamera.gd")

var _fails := 0
var _passes := 0
var _dummy_script: GDScript


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _make_player(parent: Node, n: String, life: int, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.set_script(_dummy_script)
	p.name = n
	p.set("display_name", "Name_" + n)
	p.set("life_state", life)
	p.set("net_yaw", 0.3)
	parent.add_child(p)
	p.global_position = pos
	p.add_to_group(&"player")
	return p


func _run() -> void:
	_dummy_script = GDScript.new()
	_dummy_script.source_code = "extends Node3D\nvar life_state := 0\nvar display_name := \"\"\nvar net_yaw := 0.0\n"
	var err := _dummy_script.reload()
	_check(err == OK, "runtime dummy player script compiles")

	var world := Node3D.new()
	world.name = "TestWorld"
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	cs.shape = box
	floor_body.add_child(cs)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	# a wall behind player B to exercise the spring arm
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wcs := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(10, 6, 0.5)
	wcs.shape = wbox
	wall.add_child(wcs)
	wall.position = Vector3(5, 3, 1.5)
	world.add_child(wall)

	# ---------------- avatar ----------------
	var avatars: Array = []
	for i in 5:
		var av: Node3D = AvatarScript.new()
		world.add_child(av)
		av.position = Vector3(i * 1.5, 0, -10)
		av.call("setup", "P%d" % i, AvatarScript.palette_color(i))
		avatars.append(av)
	_check(avatars[0].get_child_count() >= 2, "avatar builds body + nameplate")
	var colors := {}
	for i in 5:
		colors[AvatarScript.palette_color(i).to_html()] = true
	_check(colors.size() == 5, "palette has 5 distinct colors")
	_check(AvatarScript.palette_color(0).is_equal_approx(Color("#CFB991")), "palette 0 is Purdue old gold")
	_check(AvatarScript.palette_color(7).is_equal_approx(AvatarScript.palette_color(2)), "palette wraps")
	var av0: Node3D = avatars[0]
	for f in 120:
		av0.call("set_pose", 0, 6.5, false, 0.2, 1.0 / 60.0)
		av0.call("set_vitals", 0.8, 0.5, 0.0, 0.0)
		avatars[1].call("set_pose", 0, 2.0, true, -0.3, 1.0 / 60.0)
		avatars[2].call("set_pose", 1, 1.0, false, 0.0, 1.0 / 60.0)
		avatars[2].call("set_vitals", 0.0, 0.0, 23.4, 0.4)
		avatars[3].call("set_pose", 2, 0.0, false, 0.0, 1.0 / 60.0)
		avatars[3].call("set_vitals", 0.0, 0.0, 0.0, 0.0)
		await process_frame
	var hips: Node3D = av0.get_node("Body/Hips")
	_check(hips != null and hips.position.y > 0.7, "alive avatar standing (hips %.2f)" % hips.position.y)
	var hips_c: Node3D = avatars[1].get_node("Body/Hips")
	_check(hips_c.position.y < 0.7, "crouching avatar lowered (hips %.2f)" % hips_c.position.y)
	var hips_d: Node3D = avatars[2].get_node("Body/Hips")
	_check(hips_d.position.y < 0.35, "downed avatar on the ground (hips %.2f)" % hips_d.position.y)
	var status: Label3D = avatars[2].get_node("Nameplate/Status")
	_check(status.visible and status.text == "DOWNED  24s", "downed nameplate text '%s'" % status.text)
	var rev: Label3D = avatars[2].get_node("Nameplate/Bars/Revive")
	_check(rev.visible and rev.text == "REVIVING 40%", "revive progress text '%s'" % rev.text)
	_check(avatars[3].get_node("Body").visible == false, "dead avatar hidden after delay")
	_check(avatars[3].get_node("Nameplate").visible == false, "dead nameplate hidden after delay")
	avatars[3].call("set_pose", 0, 0.0, false, 0.0, 1.0 / 60.0)
	_check(avatars[3].get_node("Body").visible, "respawned avatar visible again")
	avatars[4].call("set_local", true)
	_check(avatars[4].get_node("Nameplate").visible == false, "local avatar hides nameplate")
	var mi := avatars[4].get_node("Body/Hips").get_child(0) as MeshInstance3D
	_check(mi != null and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "local avatar meshes shadow-only")
	var bad_layer := false
	for n in avatars[0].find_children("*", "VisualInstance3D", true, false):
		if (n as VisualInstance3D).layers != 1:
			bad_layer = true
	_check(not bad_layer, "avatar visuals only on render layer 1")
	_check(avatars[0].find_children("*", "CollisionObject3D", true, false).is_empty(), "avatar has no collision bodies")

	# ---------------- third-person weapon ----------------
	var wav: Node3D = avatars[1]
	var socket: Node3D = wav.get_node("Body/Hips/Torso/Aim/HandR")
	var builtin: Node3D = wav.get_node("Body/Hips/Torso/Aim/Rifle")
	_check(socket != null and builtin.visible, "hand socket exists, built-in rifle shown by default")
	if ResourceLoader.exists("res://entities/weapons/viewmodels/ViewmodelFactory.gd"):
		wav.call("set_weapon", &"zucrow_carbine", 0)
		var hm: Node = socket.get_node_or_null("HandModel")
		_check(hm is Node3D, "set_weapon builds world model under the hand socket")
		_check(not builtin.visible, "built-in rifle hidden while a world model is held")
		wav.call("set_weapon", &"zucrow_carbine", 0)
		_check(socket.get_node_or_null("HandModel") == hm, "set_weapon same id is idempotent")
		wav.call("set_weapon", &"slide_rule_sidearm", 0)
		var hm2: Node = socket.get_node_or_null("HandModel")
		_check(hm2 != null and hm2 != hm and socket.get_child_count() == 1, "set_weapon swap replaces the model")
		wav.call("set_local", true)
		_check(not (hm2 as Node3D).visible, "hand model hidden for local player")
		wav.call("set_local", false)
		_check((hm2 as Node3D).visible, "hand model visible for remote player")
		var bad_wl := false
		for n in hm2.find_children("*", "VisualInstance3D", true, false):
			if (n as VisualInstance3D).layers != 1:
				bad_wl = true
		_check(not bad_wl, "world model on render layer 1")
	else:
		print("SKIP: ViewmodelFactory.gd not present")
	wav.call("set_weapon", &"", 0)
	_check(socket.get_child_count() == 0 and builtin.visible, "set_weapon(&\"\") clears model, falls back to built-in rifle")
	wav.call("set_weapon", &"no_such_weapon_xyz", 0)
	_check(builtin.visible != (socket.get_child_count() == 1), "unknown weapon id: exactly one weapon in hand (factory placeholder or built-in)")
	wav.call("set_weapon", &"", 0)

	# ---------------- spectate ----------------
	var owner_p := _make_player(world, "1", 2, Vector3(0, 0, 0))
	var b := _make_player(world, "2", 0, Vector3(5, 0, 0))
	var c := _make_player(world, "3", 1, Vector3(-5, 0, 0))
	var d := _make_player(world, "4", 0, Vector3(0, 0, 8))
	var cam: Camera3D = SpectateScript.new()
	owner_p.add_child(cam)
	var changes := [0]
	cam.connect("target_changed", func(_t: Node3D) -> void: changes[0] += 1)
	await process_frame
	await physics_frame
	cam.call("start", owner_p)
	_check(cam.current, "spectate camera is current after start")
	var t0: Node3D = cam.call("get_target")
	_check(t0 == b, "start picks first alive target (got %s)" % (t0.name if t0 else "null"))
	_check(cam.call("get_target_name") == "Name_2", "target name '%s'" % cam.call("get_target_name"))
	_check(changes[0] >= 1, "target_changed emitted")
	var seen := {}
	for i in 6:
		cam.call("cycle", 1)
		var tt: Node3D = cam.call("get_target")
		seen[tt.name] = true
		_check(tt != owner_p, "cycle +1 step %d skips owner (%s)" % [i, tt.name])
	_check(seen.size() == 3, "cycle visits all 3 teammates (%s)" % str(seen.keys()))
	cam.call("cycle", 1)
	var before: Node3D = cam.call("get_target")
	cam.call("cycle", -1)
	cam.call("cycle", 1)
	_check(cam.call("get_target") == before, "cycle -1 then +1 returns to the same target")

	# run the chase for a bit; camera must stay in front of the wall
	while cam.call("get_target") != b:
		cam.call("cycle", 1)
	for f in 30:
		await process_frame
	_check(cam.global_position.z < 1.5, "spring arm keeps camera off the wall side (z=%.2f)" % cam.global_position.z)
	_check(cam.global_position.distance_to(b.global_position) < 5.0, "camera chases target (dist %.2f)" % cam.global_position.distance_to(b.global_position))

	# freed target -> auto-advance to an alive one
	cam.call("cycle", 0)
	while cam.call("get_target") != c:
		cam.call("cycle", 1)
	c.queue_free()
	await process_frame
	await process_frame
	var t1: Node3D = cam.call("get_target")
	_check(t1 != null and is_instance_valid(t1) and t1 != owner_p and int(t1.get("life_state")) == 0, "freed target auto-advances to alive (%s)" % (t1.name if t1 else "null"))

	# target dies -> advance to the other alive
	var cur: Node3D = cam.call("get_target")
	cur.set("life_state", 2)
	await process_frame
	await process_frame
	var t2: Node3D = cam.call("get_target")
	_check(t2 != null and t2 != cur and t2 != owner_p, "dead target auto-advances (%s)" % (t2.name if t2 else "null"))

	# nobody left -> orbit owner, no errors
	t2.set("life_state", 2)
	for f in 10:
		await process_frame
	_check(cam.call("get_target") == null, "no teammates -> null target (orbit owner)")
	_check(cam.call("get_target_name") == "", "empty target name when orbiting")
	_check(cam.global_position.y > owner_p.global_position.y + 1.0, "orbit cam is above owner")

	# plain Node3D without vars is handled (treated alive)
	var plain := Node3D.new()
	plain.name = "9"
	world.add_child(plain)
	plain.add_to_group(&"player")
	await process_frame
	_check(cam.call("get_target") == plain, "plain Node3D player (no vars) becomes target")
	_check(cam.call("get_target_name") == "9", "plain node falls back to node name")

	cam.call("stop")
	_check(not cam.current, "stop clears current")

	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
