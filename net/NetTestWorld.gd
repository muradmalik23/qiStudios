extends Node3D
## Lightweight match world for fast LAN tests (harness). Static, identical on every peer:
## 200x200 floor (StaticBody3D, collision layer 1), a DirectionalLight3D and Marker3D spawn
## points in group "player_spawn". Mounts net_mount.gd (if present) exactly like the real world.
## Use via `--match_scene=res://net/NetTestWorld.tscn`.

const NET_MOUNT := "res://gameplay/mounts/net_mount.gd"
const DEFAULT_PLAYER_SPAWN_POS := Vector3(0.0, 0.3, 0.0)


func _ready() -> void:
	print("NET_TESTWORLD ready peer=", multiplayer.get_unique_id(), " spawns=", get_player_spawn_points().size())
	if ResourceLoader.exists(NET_MOUNT):
		var scr: Variant = load(NET_MOUNT)
		if scr is Script:
			# static func mount(world: Node3D) — callable on the script resource.
			(scr as Script).call("mount", self)
		else:
			push_warning("NetTestWorld: failed to load " + NET_MOUNT)
	else:
		push_warning("NetTestWorld: " + NET_MOUNT + " not found; no players will spawn")


func get_player_spawn_points() -> Array:
	var pts: Array = []
	for m: Node in get_tree().get_nodes_in_group("player_spawn"):
		if m is Node3D and is_ancestor_of(m):
			pts.append((m as Node3D).global_transform)
	return pts
