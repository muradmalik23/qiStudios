extends RefCounted
## Audio team mount (ARCHITECTURE §8). Runs on host AND clients after the match world is built.
## Everything here is local presentation (no RPCs, no authority checks needed):
##   1. starts the campus AmbientBeds (one persistent instance parked under /root/AudioDirector so the
##      baked streams survive between matches; falls back to a child of the world if there is no director),
##   2. hands the beds the world's WeatherTimeController as the in-game clock (bell tower on the hour),
##   3. stops the beds when the world leaves the tree,
##   4. sets music to `explore` unless the Match state says otherwise (intro/boss/results/failed are
##      owned by the director's EventRouter).

const AMBIENT_BEDS_PATH := "res://audio/director/AmbientBeds.gd"
const BEDS_NODE_NAME := "AmbientBeds"
## Positional engine loops for Life's ambient traffic + crowd murmur bed (child of the world, dies with it).
const TRAFFIC_AUDIO_PATH := "res://audio/TrafficAudio.gd"
const TRAFFIC_NODE_NAME := "TrafficAudio"
## Match states in which the mount must NOT touch the music (EventRouter drives these).
const HANDS_OFF_STATES: Array[StringName] = [&"intro", &"boss", &"results", &"failed"]
## Music states the mount must never downgrade to explore.
const HOT_MUSIC_STATES: Array[StringName] = [&"combat", &"boss"]


static func mount(world: Node3D) -> void:
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		push_warning("audio_mount: world not in tree; skipped")
		return
	var tree := world.get_tree()
	var director: Node = tree.root.get_node_or_null(^"AudioDirector")
	var beds := _get_or_create_beds(director, world)
	if beds != null:
		if beds.has_method(&"setup") and director != null:
			beds.call(&"setup", director)
		var clock := _find_time_source(world)
		if clock != null and beds.has_method(&"set_time_source"):
			beds.call(&"set_time_source", clock)
		if beds.has_method(&"set_zone"):
			beds.call(&"set_zone", &"campus")
		if beds.has_method(&"start"):
			beds.call(&"start")
		if beds.get_parent() != world and beds.has_method(&"stop"):
			var stop_cb := Callable(beds, &"stop")
			if not world.tree_exiting.is_connected(stop_cb):
				world.tree_exiting.connect(stop_cb, CONNECT_ONE_SHOT)
	_mount_traffic_audio(world)
	_apply_music(tree, director)


static func _get_or_create_beds(director: Node, world: Node3D) -> Node:
	if director != null and director.has_method(&"get_ambient_beds"):
		var b: Variant = director.call(&"get_ambient_beds")
		if b is Node and is_instance_valid(b):
			return b
	var parent: Node = director if director != null else world
	var existing := parent.get_node_or_null(NodePath(BEDS_NODE_NAME))
	if existing != null:
		return existing
	if not ResourceLoader.exists(AMBIENT_BEDS_PATH):
		push_warning("audio_mount: %s missing" % AMBIENT_BEDS_PATH)
		return null
	var scr: Script = load(AMBIENT_BEDS_PATH)
	if scr == null or not scr.can_instantiate():
		push_warning("audio_mount: AmbientBeds failed to compile")
		return null
	var beds: Node = scr.new()
	beds.name = BEDS_NODE_NAME
	parent.add_child(beds)
	return beds


## WeatherTimeController (or anything exposing get_time_of_day) near the top of the world.
static func _find_time_source(world: Node3D) -> Object:
	if "_weather_controller" in world:
		var w: Variant = world.get("_weather_controller")
		if w is Object and is_instance_valid(w) and (w as Object).has_method(&"get_time_of_day"):
			return w
	var queue: Array[Node] = [world]
	var depth := {world: 0}
	var visited := 0
	while not queue.is_empty() and visited < 2000:
		var n: Node = queue.pop_front()
		visited += 1
		if n != world and n.has_method(&"get_time_of_day"):
			return n
		var dn: int = depth[n]
		if dn >= 3:
			continue
		for c in n.get_children():
			depth[c] = dn + 1
			queue.append(c)
	return null


static func _apply_music(tree: SceneTree, director: Node) -> void:
	if director == null or not director.has_method(&"set_music_state"):
		return
	var match_node: Node = tree.root.get_node_or_null(^"Match")
	var st: StringName = &""
	if match_node != null:
		if match_node.has_method(&"get_state"):
			st = StringName(str(match_node.call(&"get_state")))
		elif "state" in match_node:
			st = StringName(str(match_node.get("state")))
	if st in HANDS_OFF_STATES:
		return
	if director.has_method(&"get_debug_snapshot"):
		var snap: Variant = director.call(&"get_debug_snapshot")
		if snap is Dictionary and (snap as Dictionary).get("music", null) is Dictionary:
			var cur := StringName(str((snap as Dictionary).music.get("state", "")))
			if cur in HOT_MUSIC_STATES:
				return
	director.call(&"set_music_state", &"explore")


## 5. TrafficAudio: engine loops for TrafficManager vehicles, bus door/kneel one-shots, crowd murmur.
static func _mount_traffic_audio(world: Node3D) -> Node:
	if OS.has_feature("dedicated_server"):
		return null
	var existing := world.get_node_or_null(NodePath(TRAFFIC_NODE_NAME))
	if existing != null:
		return existing
	if not ResourceLoader.exists(TRAFFIC_AUDIO_PATH):
		push_warning("audio_mount: %s missing" % TRAFFIC_AUDIO_PATH)
		return null
	var scr: Script = load(TRAFFIC_AUDIO_PATH)
	if scr == null or not scr.can_instantiate():
		push_warning("audio_mount: TrafficAudio failed to compile")
		return null
	var n: Node = scr.new()
	n.name = TRAFFIC_NODE_NAME
	world.add_child(n)
	return n