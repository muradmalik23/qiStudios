extends SceneTree
## Headless smoke test for PveHUD: instantiates, feeds a full fake model, exercises every public API,
## checks all widgets mounted and nothing errors. Exit 0 = PASS.
## godot --headless --audio-driver Dummy --path . -s res://tests/pve/hud/test_hud_smoke.gd

var _fails := 0

func _ok(c: bool, msg: String) -> void:
	if c:
		print("PASS: " + msg)
	else:
		_fails += 1
		print("FAIL: " + msg)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ps: PackedScene = load("res://ui/hud/PveHUD.tscn")
	_ok(ps != null, "PveHUD.tscn loads")
	if ps == null:
		quit(1)
		return
	var hud = ps.instantiate()
	hud.set("preview_mode", true)
	root.add_child(hud)
	await process_frame
	_ok(hud.is_in_group("hud"), "HUD registers in group 'hud'")
	var expected := ["vitals", "ammo", "abilities", "bucks", "squad", "kill_feed", "toasts", "subtitles", "minimap", "objective",
		"compass", "boss_bar", "sector_capture", "crosshair", "hit_marker", "damage_numbers", "damage_arcs", "vignette", "prompt", "downed", "spectate"]
	var wd: Dictionary = hud.get("widgets")
	for k in expected:
		_ok(wd.has(k), "widget mounted: " + k)
	# full fake state via the preview harness seeding logic
	var prev_script = load("res://tests/pve/hud/HudPreview.gd")
	_ok(prev_script != null, "HudPreview.gd loads")
	var cam := Camera3D.new()
	root.add_child(cam)
	hud.call("set_state", {
		"hp": 40.0, "max_hp": 100.0, "shield": 30.0, "max_shield": 100.0, "shield_tier": 2, "life": 0, "bucks": 1200,
		"weapon": {"id": &"zucrow_carbine", "name": "Zucrow Pulse Carbine", "tier": 3, "mag": 12, "mag_size": 36, "reserve": 100},
		"slots": [{"slot": "primary", "name": "Zucrow", "tier": 3, "active": true, "key": "1"}],
		"abilities": [{"id": &"g", "name": "Grenade", "key": "G", "charges": 1, "max_charges": 3, "cooldown": 3.0, "cooldown_max": 10.0, "icon": "grenade"}],
		"squad": [{"peer_id": 2, "name": "Jess", "color": 1, "hp": 50.0, "max_hp": 100.0, "shield": 0.0, "max_shield": 100.0, "life": 1, "bleed_left": 10.0, "bleed_max": 35.0}],
		"player_pos": Vector3.ZERO, "player_yaw": 0.3, "camera": cam,
		"map": {"sectors": [], "rest_stops": [{"id": &"wiley", "name": "Wiley", "pos": Vector3(10, 0, 10), "state": &"open"}], "objectives": [], "pings": []},
		"objective": {"title": "TEST", "lines": [{"text": "line", "done": false, "progress": 0.5}]},
		"sector_capture": {"active": true, "name": "Node", "progress": 0.5, "state": &"contested"},
		"boss": {"active": true, "name": "BOSS", "hp": 50.0, "max_hp": 100.0, "shield": 10.0, "max_shield": 20.0, "phase": 1, "phases": 3},
		"spectate": {"active": false},
	})
	hud.call("show_prompt", "Hold to revive JESS", &"interact", 0.5)
	hud.call("hide_prompt")
	hud.call("show_prompt", "Open shop", &"interact")
	hud.call("toast", "hello", &"good")
	hud.call("announce", "SECTOR LIBERATED")
	hud.call("subtitle", "JESS", "hi")
	hud.call("hit_marker", true, true)
	hud.call("damage_number", Vector3(0, 0, -5), 42.0, true, false)
	hud.call("damage_from", Vector3(5, 0, 0), 20.0)
	hud.call("bucks_gain", 45, "kill")
	hud.call("kill_feed_push", {"killer": "Murad", "weapon": "Carbine", "victim": "Bot", "headshot": true, "local": true})
	for i in 20:
		await process_frame
	# downed + dead states
	hud.call("set_state", {"life": 1, "hp": 0.0, "bleed_left": 20.0, "revive_progress": 0.3})
	for i in 5:
		await process_frame
	hud.call("set_state", {"life": 2, "spectate": {"active": true, "target_name": "Jess", "target_color": 1}})
	for i in 5:
		await process_frame
	hud.call("apply_settings_override", {"hud_scale": 0.8, "colorblind": "deutan", "high_contrast": true})
	for i in 5:
		await process_frame
	var v: Control = wd.get("vitals")
	_ok(v != null and is_equal_approx(v.scale.x, 0.8), "hud_scale applies to widgets")
	# live mode: binding to a fake player node
	hud.set("preview_mode", false)
	var fake := Node3D.new()
	fake.name = "1"
	fake.set_meta("x", 1)
	fake.add_to_group("player")
	root.add_child(fake)
	hud.call("bind_player", fake)
	for i in 5:
		await process_frame
	_ok(hud.call("local_player") == fake, "bind_player binds local player")
	# mount script
	var mount = load("res://gameplay/mounts/hud_mount.gd")
	_ok(mount != null, "hud_mount.gd loads")
	hud.queue_free()
	await process_frame
	var world := Node3D.new()
	root.add_child(world)
	await process_frame
	mount.mount(world)
	await process_frame
	_ok(world.get_node_or_null("PveHUD") != null, "hud_mount mounts PveHUD under world")
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
