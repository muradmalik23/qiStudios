extends SceneTree
## Combat: real-world death test. Boots res://world/PurdueOneToOneWorld.tscn offline (as the game does),
## finds the spawned local player and reproduces the user bug path:
## "I just don't die, even when my health is zero" -> GameState.apply_player_damage until hp hits 0.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/combat/test_world_death.gd

const WORLD_SCENE: String = "res://world/PurdueOneToOneWorld.tscn"

var _fails: int = 0
var _passes: int = 0
var _wiped: int = 0
var _downed: int = 0
var _died: int = 0


func _check(ok: bool, label: String) -> void:
	if ok:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in range(n):
		await physics_frame


func _secs(s: float) -> void:
	var t: float = 0.0
	while t < s:
		await physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)


func _run() -> void:
	await _frames(2)
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null:
		if bus.has_signal(&"squad_wiped"):
			bus.connect(&"squad_wiped", func() -> void: _wiped += 1)
		if bus.has_signal(&"player_downed"):
			bus.connect(&"player_downed", func(_p: int) -> void: _downed += 1)
		if bus.has_signal(&"player_died"):
			bus.connect(&"player_died", func(_p: int) -> void: _died += 1)
	var ps: PackedScene = load(WORLD_SCENE) as PackedScene
	_check(ps != null, "world scene loads")
	if ps == null:
		_finish()
		return
	var world: Node = ps.instantiate()
	root.add_child(world)
	var player: Node = null
	for i: int in range(600):
		await physics_frame
		for n: Node in get_nodes_in_group(&"player"):
			if n.has_method(&"is_local") and bool(n.call(&"is_local")):
				player = n
				break
		if player != null:
			break
	_check(player != null, "local player spawned in real world")
	if player == null:
		_finish()
		return
	print("INFO: player node=", player.name, " path=", player.get_path(), " pos=", (player as Node3D).global_position)
	_check(player.get_node_or_null(^"Input") != null, "player has Input child")
	_check(player.get_node_or_null(^"StateSync") != null, "player has StateSync")
	var cam: Camera3D = player.get_node_or_null(^"HeadPivot/FirstPersonCamera3D") as Camera3D
	await _secs(1.0)
	var active_cam: Camera3D = root.get_viewport().get_camera_3d()
	print("INFO: active camera = ", active_cam.get_path() if active_cam != null else NodePath("<none>"))
	var cutscene_cam: bool = active_cam != null and active_cam != cam and not player.is_ancestor_of(active_cam)
	if cutscene_cam:
		print("INFO: a non-player camera is current (intro cinematic?) — FP current flag=", cam.current if cam != null else false)
	_check(cam != null and (cam.current or cutscene_cam), "local FP camera is current (or an intro cinematic camera owns the view)")
	_check(player.is_in_group(&"player_alive"), "player in group player_alive")
	await _secs(1.5)
	var p3: Node3D = player as Node3D
	var y0: float = p3.global_position.y
	_check(p3.global_position.y > -50.0, "player did not fall out of world (y=%.2f)" % y0)
	# Movement through Input (forward).
	var input: Node = player.get_node(^"Input")
	var start: Vector3 = p3.global_position
	input.call(&"debug_set", Vector2(0, -1), 0, 0.0)
	await _secs(1.0)
	input.call(&"debug_clear")
	var moved: float = Vector2(p3.global_position.x - start.x, p3.global_position.z - start.z).length()
	print("INFO: moved %.2f m in 1 s (forward input)" % moved)
	_check(moved > 2.0, "forward input moves the player (%.2f m)" % moved)

	# The user's path: GameState.apply_player_damage until health is zero.
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState present")
	var hits: int = 0
	while int(player.get("life_state")) == 0 and hits < 50:
		gs.call(&"apply_player_damage", 25.0, Vector3.ZERO, false)
		hits += 1
		await physics_frame
	print("INFO: hp=", player.get("hp"), " shield=", player.get("shield"), " life=", player.get("life_state"), " after ", hits, " hits")
	_check(int(player.get("life_state")) != 0, "hp 0 via GameState.apply_player_damage -> player is no longer ALIVE")
	_check(int(player.get("life_state")) == 1, "solo first down -> DOWNED (self-revive)")
	_check(_downed >= 1, "player_downed emitted")
	_check(not player.is_in_group(&"player_alive"), "downed player removed from player_alive")
	await _secs(5.5)
	_check(int(player.get("life_state")) == 0, "solo self-revive restored ALIVE after ~5 s")
	# Down twice more (sector downs 2, 3 -> DEAD).
	for k: int in range(2):
		await _secs(2.2)  # outlast revive invuln
		hits = 0
		while int(player.get("life_state")) == 0 and hits < 50:
			gs.call(&"apply_player_damage", 40.0, Vector3.ZERO, false)
			hits += 1
			await physics_frame
		print("INFO: down #", k + 2, " life=", player.get("life_state"))
		if int(player.get("life_state")) == 1:
			await _secs(5.5)
	await _secs(0.5)
	_check(int(player.get("life_state")) == 2, "third down in sector -> DEAD (life=%d)" % int(player.get("life_state")))
	_check(_died >= 1, "player_died emitted")
	_check(_wiped >= 1, "squad_wiped emitted (solo dead)")
	# Respawn path.
	var xf: Transform3D = Transform3D(Basis(), start + Vector3(0, 1, 0))
	player.call(&"respawn_at", xf)
	await _frames(3)
	_check(int(player.get("life_state")) == 0 and float(player.get("hp")) >= float(player.get("max_hp")) - 0.01, "respawn_at -> ALIVE full hp")
	_check(cam != null and cam.current, "FP camera current again after respawn")
	world.queue_free()
	await _frames(3)
	_finish()


func _finish() -> void:
	print("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
