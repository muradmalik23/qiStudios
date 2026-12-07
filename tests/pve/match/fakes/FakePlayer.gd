extends Node3D
## Test-only player stand-in: group "player", peer_id, life_state, BB mirror, respawn_at, reset_sector_downs.

var peer_id: int = 1
var life_state: int = 0          # 0 alive, 1 downed, 2 dead
var boiler_bucks: int = 0
var player_name: String = ""
var respawns: Array = []         # [Transform3D]
var sector_down_resets: int = 0
var bb_events: int = 0


func _init(p_peer: int = 1) -> void:
	peer_id = p_peer
	name = str(p_peer)
	player_name = "Tester %d" % p_peer
	add_to_group(&"player")


func add_boiler_bucks(delta: int) -> void:
	boiler_bucks += delta
	bb_events += 1
	var bus: Node = Engine.get_main_loop().root.get_node_or_null(^"EventBus") if Engine.get_main_loop() is SceneTree else null
	if bus != null and bus.has_signal(&"currency_changed"):
		bus.emit_signal(&"currency_changed", peer_id, boiler_bucks)


func respawn_at(xf: Transform3D) -> void:
	respawns.append(xf)
	life_state = 0
	if is_inside_tree():
		global_transform = xf
	else:
		transform = xf


func reset_sector_downs() -> void:
	sector_down_resets += 1
