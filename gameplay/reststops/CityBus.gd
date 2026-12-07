extends Node
## CityBus — World/Systems/RestStops/CityBus (CONTRACT §4). Fast travel between OPEN rest stops for 100 BB.
## Client API: request_travel(from_stop, to_stop) → rpc_id(1, request_travel_rpc). Host validates (both stops
## open, rider alive and within 30 m of the origin stop, BB via RestStopSystem.host_spend → ShopService),
## then teleports the rider to the destination bus stop. Teleport uses player.teleport_to(xform) if present
## (NOT respawn_at, which would full-heal), else sets the transform on the host and tells the owning client.

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")

const FARE: int = 100
const BOARD_RADIUS: float = 30.0

signal travelled(peer_id: int, from_stop: StringName, to_stop: StringName)
signal travel_result(ok: bool, text: String)   # local client feedback

var system: Node = null
var board_radius: float = BOARD_RADIUS


func _ready() -> void:
	if system == null:
		system = get_parent()


## Client (or host-local) API used by ShopMenu's CITYBUS tab and the BusStop sign.
func request_travel(from_stop: Variant, to_stop: Variant) -> void:
	if _is_host():
		var res: Dictionary = host_travel(RestStopGeo.local_peer_id(self), from_stop, to_stop, true)
		_local_feedback(res)
		return
	if _net_ok():
		rpc_id(1, &"request_travel_rpc", str(from_stop), str(to_stop))


@rpc("any_peer", "call_remote", "reliable")
func request_travel_rpc(from_sid: String, to_sid: String) -> void:
	if not _is_host():
		return
	var peer: int = multiplayer.get_remote_sender_id()
	var res: Dictionary = host_travel(peer, from_sid, to_sid, true)
	rpc_id(peer, &"_client_travel_result", bool(res.get("ok", false)), str(res.get("text", "")))


@rpc("authority", "call_remote", "reliable")
func _client_travel_result(ok: bool, text: String) -> void:
	_local_feedback({"ok": ok, "text": text})


## Host: validate + charge + teleport. Returns {ok, text, reason}.
func host_travel(peer: int, from_stop: Variant, to_stop: Variant, charge: bool = true) -> Dictionary:
	if system == null:
		return _fail("No CityBus service.", "no_service")
	var a: Node = system.call(&"get_stop", from_stop)
	var b: Node = system.call(&"get_stop", to_stop)
	if a == null or b == null or a == b:
		return _fail("That route doesn't exist.", "invalid")
	if not bool(a.call(&"is_open")) or not bool(b.call(&"is_open")):
		return _fail("CityBus only stops at liberated rest stops.", "closed")
	var p: Node = system.call(&"get_player_node", peer)
	if p == null or not (p is Node3D):
		return _fail("No rider.", "invalid")
	if not RestStopGeo.is_alive(p):
		return _fail("The dead ride free. Just kidding, they don't ride.", "dead")
	if (p as Node3D).global_position.distance_to((a as Node3D).global_position) > board_radius:
		return _fail("Walk to the bus stop first.", "too_far")
	if charge and not bool(system.call(&"host_spend", peer, FARE, "citybus")):
		return _fail("Fare is %d BB. Exact change not required, money is." % FARE, "insufficient_funds")
	var xf: Transform3D = b.call(&"get_bus_transform")
	teleport_player(p, xf)
	travelled.emit(peer, StringName(str(from_stop)), StringName(str(to_stop)))
	return {"ok": true, "text": "Next stop: %s." % str(b.get("display_name")), "reason": ""}


func teleport_player(p: Node, xf: Transform3D) -> void:
	if p.has_method(&"teleport_to"):
		p.call(&"teleport_to", xf)
		return
	_apply_teleport(p, xf)
	var peer: int = RestStopGeo.peer_of(p)
	if _net_ok() and peer != RestStopGeo.local_peer_id(self) and peer > 0:
		rpc_id(peer, &"_client_teleport", xf)


static func _apply_teleport(p: Node, xf: Transform3D) -> void:
	if p is Node3D:
		(p as Node3D).global_transform = xf
	if "velocity" in p:
		p.set("velocity", Vector3.ZERO)
	if "net_pos" in p:
		p.set("net_pos", xf.origin)
	if "net_position" in p:
		p.set("net_position", xf.origin)


@rpc("authority", "call_remote", "reliable")
func _client_teleport(xf: Transform3D) -> void:
	var p: Node = RestStopGeo.local_player(self)
	if p == null:
		return
	if p.has_method(&"teleport_to"):
		p.call(&"teleport_to", xf)
	else:
		_apply_teleport(p, xf)


func _fail(text: String, reason: String) -> Dictionary:
	return {"ok": false, "text": text, "reason": reason}


func _local_feedback(res: Dictionary) -> void:
	travel_result.emit(bool(res.get("ok", false)), str(res.get("text", "")))
	RestStopGeo.play_sfx(self, &"citybus_depart" if bool(res.get("ok", false)) else &"ui_deny")


func _is_host() -> bool:
	if not is_inside_tree():
		return true
	return multiplayer.is_server()


func _net_ok() -> bool:
	if not is_inside_tree():
		return false
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	return mp.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
