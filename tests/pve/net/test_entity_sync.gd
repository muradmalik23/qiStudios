extends SceneTree
## Unit tests for net/NetEntitySync.gd (offline; multi-peer is covered by tools/run_lan_test.ps1).
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/net/test_entity_sync.gd

const NetEntitySync := preload("res://net/NetEntitySync.gd")

var _fails: int = 0
var _passes: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_interp()
	_test_make_synchronizer()
	await _test_attach_offline()
	await _test_scene_authored()
	await _test_remote_side_simulated()
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)


func _test_interp() -> void:
	var ip := NetEntitySync.Interp.new()
	var empty: Dictionary = ip.sample(0)
	_check(not bool(empty.ok), "interp: empty buffer -> ok=false")

	ip.push(1000, Vector3(0, 0, 0), 0.0)
	var one: Dictionary = ip.sample(5000)
	_check(bool(one.ok) and (one.pos as Vector3).is_equal_approx(Vector3.ZERO), "interp: single sample returned")

	ip.push(1100, Vector3(2, 0, 0), 1.0)
	var mid: Dictionary = ip.sample(1050)
	_check((mid.pos as Vector3).is_equal_approx(Vector3(1, 0, 0)), "interp: midpoint lerp pos (got %s)" % [mid.pos])
	_check(is_equal_approx(float(mid.yaw), 0.5), "interp: midpoint yaw (got %s)" % [mid.yaw])

	var before: Dictionary = ip.sample(900)
	_check((before.pos as Vector3).is_equal_approx(Vector3.ZERO), "interp: render time before buffer clamps to first")

	# Extrapolation: velocity 2 m / 100 ms; 50 ms late -> +1 m; 1000 ms late -> capped at 150 ms -> +3 m.
	var ex: Dictionary = ip.sample(1150)
	_check((ex.pos as Vector3).is_equal_approx(Vector3(3, 0, 0)), "interp: extrapolate 50 ms (got %s)" % [ex.pos])
	var ex_cap: Dictionary = ip.sample(2100)
	_check((ex_cap.pos as Vector3).is_equal_approx(Vector3(5, 0, 0)), "interp: extrapolation capped at 150 ms (got %s)" % [ex_cap.pos])

	# Yaw wrap across +-PI: 3.0 -> -3.0 is a 0.283 rad step through PI, not a 6 rad spin.
	var yw := NetEntitySync.Interp.new()
	yw.push(0, Vector3.ZERO, 3.0)
	yw.push(100, Vector3.ZERO, -3.0)
	var ym: float = float(yw.sample(50).yaw)
	_check(absf(angle_difference(ym, PI)) < 0.01, "interp: yaw wraps across PI (got %.4f)" % ym)
	var yex: float = float(yw.sample(250).yaw)
	_check(yex >= -PI and yex <= PI, "interp: extrapolated yaw stays wrapped (got %.4f)" % yex)

	# Snap: teleport > 8 m clears history -> no sliding.
	var sn := NetEntitySync.Interp.new()
	sn.push(0, Vector3.ZERO, 0.0)
	sn.push(100, Vector3(1, 0, 0), 0.0)
	sn.push(200, Vector3(50, 0, 0), 0.0)
	var s1: Dictionary = sn.sample(150)
	_check((s1.pos as Vector3).is_equal_approx(Vector3(50, 0, 0)), "interp: teleport >8 m snaps (got %s)" % [s1.pos])
	_check(sn.size() == 1, "interp: teleport cleared history (size %d)" % sn.size())

	# Out-of-order / duplicate / capacity.
	var oo := NetEntitySync.Interp.new()
	oo.push(100, Vector3(1, 0, 0), 0.0)
	oo.push(50, Vector3(9, 0, 0), 0.0)
	_check(oo.size() == 1, "interp: older sample dropped")
	oo.push(100, Vector3(2, 0, 0), 0.0)
	_check(oo.size() == 1 and (oo.sample(100).pos as Vector3).is_equal_approx(Vector3(2, 0, 0)), "interp: equal timestamp replaces")
	for i in 100:
		oo.push(200 + i * 10, Vector3(float(i) * 0.1, 0, 0), 0.0)
	_check(oo.size() == oo.capacity, "interp: buffer capped at %d (size %d)" % [oo.capacity, oo.size()])


func _test_make_synchronizer() -> void:
	var root := Node3D.new()
	var sync: MultiplayerSynchronizer = NetEntitySync.make_synchronizer(root, [
		"NetEntitySync:net_pos",
		{"path": ":hp", "mode": "on_change", "spawn": true},
		{"path": ":seed", "mode": "never", "spawn": true},
		{"path": ":cosmetic", "mode": "always", "spawn": false},
		"bad_no_property",
	], 0.04)
	var cfg := sync.replication_config
	_check(cfg != null, "make_synchronizer: config exists")
	var props := cfg.get_properties()
	_check(props.size() == 4, "make_synchronizer: 4 props (invalid skipped) got %d" % props.size())
	_check(cfg.has_property(NodePath("NetEntitySync:net_pos")), "make_synchronizer: has NetEntitySync:net_pos")
	_check(cfg.property_get_replication_mode(NodePath("NetEntitySync:net_pos")) == SceneReplicationConfig.REPLICATION_MODE_ALWAYS, "make_synchronizer: string entry -> ALWAYS")
	_check(cfg.property_get_spawn(NodePath("NetEntitySync:net_pos")), "make_synchronizer: string entry spawn=true")
	_check(cfg.property_get_replication_mode(NodePath(":hp")) == SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE, "make_synchronizer: :hp ON_CHANGE")
	_check(cfg.property_get_replication_mode(NodePath(":seed")) == SceneReplicationConfig.REPLICATION_MODE_NEVER, "make_synchronizer: :seed NEVER")
	_check(not cfg.property_get_spawn(NodePath(":cosmetic")), "make_synchronizer: spawn=false honoured")
	_check(sync.root_path == NodePath(".."), "make_synchronizer: default root_path ..")
	_check(is_equal_approx(sync.replication_interval, 0.04) and is_equal_approx(sync.delta_interval, 0.04), "make_synchronizer: intervals set")
	_check(sync.name == &"Sync", "make_synchronizer: named Sync")
	sync.free()
	root.free()


func _test_attach_offline() -> void:
	_check(root.multiplayer.multiplayer_peer is OfflineMultiplayerPeer, "offline: default peer is OfflineMultiplayerPeer")
	_check(root.multiplayer.is_server(), "offline: is_server true")

	var target := Node3D.new()
	target.name = "Enemy_1"
	var script := GDScript.new()
	script.source_code = "extends Node3D\nvar hp: int = 100\n"
	script.reload()
	target.set_script(script)
	target.position = Vector3(3, 1, -7)
	target.rotation.y = 1.25
	var comp: Node = NetEntitySync.attach(target, [":hp"], 0.05, 100)
	_check(comp != null and comp.name == &"NetEntitySync", "attach: component named NetEntitySync")
	var sync := comp.get_node_or_null("Sync") as MultiplayerSynchronizer
	_check(sync != null, "attach: Sync exists before target enters tree")
	_check(sync != null and sync.root_path == NodePath("../.."), "attach: root_path ../..")
	if sync != null:
		var cfg := sync.replication_config
		_check(cfg.has_property(NodePath("NetEntitySync:net_pos")) and cfg.has_property(NodePath("NetEntitySync:net_yaw")), "attach: net_pos/net_yaw in config")
		_check(cfg.property_get_replication_mode(NodePath("NetEntitySync:net_yaw")) == SceneReplicationConfig.REPLICATION_MODE_ALWAYS, "attach: net_yaw ALWAYS")
		_check(cfg.has_property(NodePath(":hp")) and cfg.property_get_replication_mode(NodePath(":hp")) == SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE, "attach: :hp ON_CHANGE")
	_check(NetEntitySync.attach(target, [], 0.05, 100) == comp, "attach: idempotent")

	root.add_child(target)
	await physics_frame
	await physics_frame
	await process_frame

	if sync != null:
		var resolved: Node = sync.get_node_or_null(sync.root_path)
		_check(resolved == target, "attach: root_path resolves to target")
		_check(resolved != null and resolved.get_node_or_null(NodePath("NetEntitySync")) == comp, "attach: NetEntitySync:net_pos node part resolves from root")
		_check(sync.is_multiplayer_authority(), "attach: offline sync is authority")
	_check((comp.get("net_pos") as Vector3).is_equal_approx(Vector3(3, 1, -7)), "attach: net_pos copied (got %s)" % [comp.get("net_pos")])
	_check(is_equal_approx(float(comp.get("net_yaw")), 1.25), "attach: net_yaw copied (got %s)" % [comp.get("net_yaw")])

	target.position = Vector3(10, 0, 0)
	await physics_frame
	await physics_frame
	_check((comp.get("net_pos") as Vector3).is_equal_approx(Vector3(10, 0, 0)), "attach: net_pos follows target")
	_check(target.position.is_equal_approx(Vector3(10, 0, 0)), "attach: offline component does not move target")
	_check(comp.call("is_authority"), "attach: is_authority offline")
	_check(comp.interp.size() == 0, "attach: no interpolation samples offline")

	target.queue_free()
	await process_frame


func _test_scene_authored() -> void:
	# Component placed directly (scene-authored): Sync gets built in _enter_tree.
	var target := Node3D.new()
	var comp: Node = NetEntitySync.new()
	comp.name = "NetEntitySync"
	target.add_child(comp)
	root.add_child(target)
	await physics_frame
	var sync := comp.get_node_or_null("Sync") as MultiplayerSynchronizer
	_check(sync != null and sync.get_node_or_null(sync.root_path) == target, "scene-authored: Sync built and resolves")
	target.queue_free()
	await process_frame


func _test_remote_side_simulated() -> void:
	# Simulate a client view in one process: give the entity a foreign authority (peer 2), so the
	# component is non-authoritative, then write net_pos like the synchronizer would.
	var target := Node3D.new()
	target.name = "Remote_1"
	var comp: Node = NetEntitySync.attach(target, [], 0.05, 100)
	target.set_multiplayer_authority(2)
	root.add_child(target)
	await process_frame
	_check(not bool(comp.call("is_authority")), "remote-sim: component non-authoritative")
	comp.set("net_pos", Vector3(4, 0, 0))
	comp.set("net_yaw", 0.5)
	await process_frame
	await process_frame
	_check(target.global_position.is_equal_approx(Vector3(4, 0, 0)), "remote-sim: first sample drives target (got %s)" % [target.global_position])
	_check(is_equal_approx(target.global_rotation.y, 0.5), "remote-sim: yaw driven (got %s)" % [target.global_rotation.y])
	# Move 2 m; the target should still be near the old pos right away (100 ms delay), then arrive.
	# Simulate the 20 Hz ALWAYS stream: (value, synchronized signal) every 50 ms.
	for i in 2:
		await create_timer(0.05).timeout
		comp.call("_on_synchronized")
	comp.set("net_pos", Vector3(6, 0, 0))
	comp.call("_on_synchronized")
	await process_frame
	var x_early: float = target.global_position.x
	_check(x_early < 5.5, "remote-sim: rendered behind latest sample (x=%.3f)" % x_early)
	var saw_between := false
	for i in 6:
		await create_timer(0.05).timeout
		comp.call("_on_synchronized")
		await process_frame
		var x: float = target.global_position.x
		if x > 4.05 and x < 5.95:
			saw_between = true
	_check(saw_between, "remote-sim: passed through intermediate positions (smooth)")
	_check(target.global_position.is_equal_approx(Vector3(6, 0, 0)), "remote-sim: converges to latest, no overshoot (got %s)" % [target.global_position])
	# Server-side copy must not run on remotes: moving target locally doesn't overwrite net_pos.
	comp.set("drive_transform", false)
	target.global_position = Vector3(-20, 0, 0)
	await physics_frame
	await physics_frame
	_check((comp.get("net_pos") as Vector3).is_equal_approx(Vector3(6, 0, 0)), "remote-sim: remote never writes net_pos")
	_check(target.global_position.is_equal_approx(Vector3(-20, 0, 0)), "remote-sim: drive_transform=false leaves target alone")
	# Authority handed back NON-recursively on the target after attach: component + Sync must follow.
	target.set_multiplayer_authority(1, false)
	await physics_frame
	await physics_frame
	var sync := comp.get_node("Sync") as MultiplayerSynchronizer
	_check(comp.get_multiplayer_authority() == 1 and sync.get_multiplayer_authority() == 1, "authority-mirror: component+Sync follow target (comp %d, sync %d)" % [comp.get_multiplayer_authority(), sync.get_multiplayer_authority()])
	_check(bool(comp.call("is_authority")), "authority-mirror: becomes authority")
	_check((comp.get("net_pos") as Vector3).is_equal_approx(Vector3(-20, 0, 0)), "authority-mirror: now writes net_pos from target")
	# And away again (non-recursive) -> stops writing.
	target.set_multiplayer_authority(3, false)
	await process_frame
	await physics_frame
	target.global_position = Vector3(99, 0, 0)
	await physics_frame
	await physics_frame
	_check(sync.get_multiplayer_authority() == 3 and not bool(comp.call("is_authority")), "authority-mirror: Sync follows to peer 3, non-authority")
	_check((comp.get("net_pos") as Vector3).is_equal_approx(Vector3(-20, 0, 0)), "authority-mirror: non-authority stops writing net_pos")
	target.queue_free()
	await process_frame
