extends RefCounted
## Match team mount (ARCHITECTURE §8). Runs on host AND clients after the match world is built:
##   load("res://gameplay/mounts/match_mount.gd").mount(world)
## Hands the world to the Match autoload, which creates World/Systems/Match (sectors, markers,
## objective interactor on every peer; WaveDirector/Economy on the host only) and starts the
## host-authoritative state machine. Safe to call twice (Match ignores a re-mount of the same world).

const MATCH_SCRIPT: String = "res://autoload/Match.gd"


static func mount(world: Node3D) -> void:
	if world == null or not is_instance_valid(world):
		push_warning("match_mount: no world")
		return
	var m: Node = null
	if world.is_inside_tree():
		m = world.get_tree().root.get_node_or_null(^"Match")
	else:
		var loop := Engine.get_main_loop()
		if loop is SceneTree:
			m = (loop as SceneTree).root.get_node_or_null(^"Match")
	if m == null:
		push_warning("match_mount: /root/Match autoload missing; match logic not mounted")
		return
	if not m.has_method(&"mount_world"):
		push_warning("match_mount: /root/Match has no mount_world()")
		return
	m.call(&"mount_world", world)
