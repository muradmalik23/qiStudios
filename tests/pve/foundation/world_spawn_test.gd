extends SceneTree
## Foundation world smoke test: containers, spawn points, mounts.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/foundation/world_spawn_test.gd
## Prints PASS/FAIL lines; exit code 0 = all passed.

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const CONTAINERS := ["Players", "Enemies", "Pickups", "Vehicles", "NPCs", "Systems", "SpawnPoints"]

var _fails: int = 0


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ps: PackedScene = load(WORLD_SCENE) as PackedScene
	_check(ps != null, "world scene loads")
	if ps == null:
		quit(1)
		return
	var world: Node3D = ps.instantiate() as Node3D
	root.add_child(world)
	for _i: int in range(240):
		await process_frame
		if bool(world.get("mounts_complete")) and world.get_node_or_null("Players") != null \
				and world.get_node("Players").get_child_count() > 0:
			break
	for c: String in CONTAINERS:
		var n: Node = world.get_node_or_null(c)
		_check(n != null and n.get_parent() == world, "container %s is a direct child" % c)
	_check(bool(world.get("mounts_complete")), "mounts_complete")
	var pts: Array = world.call("get_player_spawn_points")
	_check(pts.size() == 5, "5 spawn points (got %d)" % pts.size())
	var markers: Array = []
	for m: Node in get_nodes_in_group(&"player_spawn"):
		if world.is_ancestor_of(m):
			markers.append(m)
	_check(markers.size() == 5, "5 player_spawn markers (got %d)" % markers.size())
	var loader: GDScript = load("res://world/osm/OsmCampusLoader.gd") as GDScript
	for i: int in range(pts.size()):
		var t: Transform3D = pts[i]
		var fwd: Vector3 = -t.basis.z
		var to_tower: Vector3 = (Vector3.ZERO - t.origin) * Vector3(1, 0, 1)
		_check(fwd.normalized().dot(to_tower.normalized()) > 0.95, "spawn %d faces Bell Tower" % i)
		for j: int in range(i):
			var tj: Transform3D = pts[j]
			_check(t.origin.distance_to(tj.origin) >= 2.5, "spawn %d/%d >= 2.5 m apart" % [i, j])
		if loader != null:
			var inside: bool = bool(loader.call(&"is_point_inside_any_building", Vector2(t.origin.x, t.origin.z), 1.0))
			_check(not inside, "spawn %d not inside a building" % i)
	var players: Node = world.get_node_or_null("Players")
	var has_player: bool = false
	if players != null:
		for ch: Node in players.get_children():
			if ch.is_in_group(&"player"):
				has_player = true
	_check(has_player, "a player exists under Players")
	print("RESULT %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
