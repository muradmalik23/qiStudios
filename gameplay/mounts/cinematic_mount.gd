extends RefCounted
## Cinematics mount (ARCHITECTURE §8): wires the BOILER DOWN intro into the match scene.
## Called on host AND clients after the base world is built:  load(path).mount(world)
## Creates (or reuses) <world>/CutsceneDirector, <world>/CutsceneOverlay and <world>/IntroSync.
## IntroSync must have the same node path on every peer because it carries the intro RPCs.

const DIRECTOR_PATH: String = "res://world/CutsceneDirector.gd"
const OVERLAY_PATH: String = "res://ui/CutsceneOverlay.gd"
const INTRO_SYNC_PATH: String = "res://gameplay/cinematics/IntroSync.gd"


static func mount(world: Node3D) -> void:
	if world == null or not is_instance_valid(world):
		push_warning("cinematic_mount: no world")
		return
	if world.get_node_or_null("IntroSync") != null:
		return   # already mounted

	var director: Node = _find_or_create_director(world)
	var overlay: CanvasLayer = _find_or_create_overlay(world, director)

	var sync_script: Script = load(INTRO_SYNC_PATH) as Script
	if sync_script == null:
		push_warning("cinematic_mount: cannot load %s" % INTRO_SYNC_PATH)
		return
	var sync: Node = sync_script.new() as Node
	sync.name = "IntroSync"
	if sync.has_method(&"setup"):
		sync.call(&"setup", director, overlay)
	world.add_child(sync)


static func _find_or_create_director(world: Node3D) -> Node:
	var director: Node = world.get_node_or_null("CutsceneDirector")
	if director == null:
		director = world.find_child("CutsceneDirector", true, false)
	if director != null:
		return director
	var script: Script = load(DIRECTOR_PATH) as Script
	if script == null:
		push_warning("cinematic_mount: cannot load %s" % DIRECTOR_PATH)
		return null
	director = script.new() as Node
	if director == null:
		return null
	director.name = "CutsceneDirector"
	world.add_child(director)
	if director.has_method(&"setup"):
		director.call(&"setup", world, _find_local_player(world), null)
	return director


static func _find_or_create_overlay(world: Node3D, director: Node) -> CanvasLayer:
	var overlay: CanvasLayer = world.get_node_or_null("CutsceneOverlay") as CanvasLayer
	if overlay == null:
		var script: Script = load(OVERLAY_PATH) as Script
		if script == null:
			push_warning("cinematic_mount: cannot load %s" % OVERLAY_PATH)
			return null
		overlay = script.new() as CanvasLayer
		overlay.name = "CutsceneOverlay"
		world.add_child(overlay)
	if director != null and director.has_method(&"set_overlay"):
		director.call(&"set_overlay", overlay)
	return overlay


static func _find_local_player(world: Node3D) -> Node3D:
	if not world.is_inside_tree():
		return null
	var my_id := world.multiplayer.get_unique_id()
	for p in world.get_tree().get_nodes_in_group(&"player"):
		if p is Node3D:
			if p.has_method(&"is_local") and bool(p.call(&"is_local")):
				return p
			if String(p.name) == str(my_id):
				return p
	return null
