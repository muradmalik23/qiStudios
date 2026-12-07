extends Node3D
## KnoyGarageBay — repurposed (BOILER DOWN PvE) as the "Knoy Armor & Heavy Ammo Bay".
## Interact at the kiosk (KioskInteractArea, PhysicsLayers.INTERACT_HACK / group "interactable"):
## free shield top-up to max + full ammo refill, 60 s cooldown per player. Host-authoritative
## (clients rpc_id(1, ...)). Standalone-placeable; old vehicle-spawn / repair / story / CampusDirector
## code removed (foundation_to_reststops_deleted_refs.md). Uses the .tscn's baseline meshes.

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")

const DEFAULT_COOLDOWN_SEC: float = 60.0
const USE_RADIUS_M: float = 6.0
const COLOR_READY: Color = Color(1.0, 0.72, 0.11)
const COLOR_COOLDOWN: Color = Color(0.45, 0.45, 0.5)

signal resupplied(peer_id: int, shield_added: float, ammo: bool)

@export var bay_id: StringName = &"knoy_bay_00"
@export var cooldown_sec: float = DEFAULT_COOLDOWN_SEC

var _clock: float = 0.0
var _ready_at: Dictionary = {}          # peer -> clock (host)
var _local_cd_until_ms: int = 0         # predicted cooldown for the local prompt
var _client_req_ms: int = 0
var _label: Label3D = null
var _label_until_ms: int = 0
var _screen_mat: StandardMaterial3D = null
var _pad_mat: StandardMaterial3D = null
var _t: float = 0.0

@onready var _kiosk_area: Area3D = get_node_or_null("KioskInteractArea") as Area3D
@onready var _bay_area: Area3D = get_node_or_null("BayTriggerArea") as Area3D
@onready var _screen: MeshInstance3D = get_node_or_null("VisualRoot/KioskHoloScreen") as MeshInstance3D
@onready var _pad: MeshInstance3D = get_node_or_null("VisualRoot/RepairPadHoloMesh") as MeshInstance3D
@onready var _shutter: MeshInstance3D = get_node_or_null("VisualRoot/RollingShutterMesh") as MeshInstance3D


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"resupply_bay")
	if _kiosk_area != null:
		_kiosk_area.collision_layer = 128
		if not _kiosk_area.is_in_group(&"interactable"):
			_kiosk_area.add_to_group(&"interactable")
	if _bay_area != null:
		# The bay trigger is decorative now; keep it out of the interact ray.
		_bay_area.collision_layer = 0
		if _bay_area.is_in_group(&"interactable"):
			_bay_area.remove_from_group(&"interactable")
	if _shutter != null:
		_shutter.visible = false   # bay is open for business
	_screen_mat = _emissive_override(_screen, COLOR_READY)
	_pad_mat = _emissive_override(_pad, Color(0.2, 0.85, 1.0))
	_label = Label3D.new()
	_label.name = "BayLabel"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 48
	_label.pixel_size = 0.008
	_label.outline_size = 12
	_label.text = "ARMOR & HEAVY AMMO\nFREE RESUPPLY"
	_label.modulate = COLOR_READY
	var sock: Node3D = get_node_or_null("Socket_Kiosk") as Node3D
	_label.position = (sock.position if sock != null else Vector3.ZERO) + Vector3(0, 2.8, 0)
	add_child(_label)


func _emissive_override(mi: MeshInstance3D, c: Color) -> StandardMaterial3D:
	if mi == null:
		return null
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 2.0
	mi.material_override = m
	return m


func _process(delta: float) -> void:
	_clock += delta
	_t += delta
	if _pad_mat != null:
		_pad_mat.emission_energy_multiplier = 1.4 + 0.8 * absf(sin(_t * 2.0))
	var cd: bool = Time.get_ticks_msec() < _local_cd_until_ms
	if _screen_mat != null:
		var c: Color = COLOR_COOLDOWN if cd else COLOR_READY
		_screen_mat.albedo_color = c
		_screen_mat.emission = c
	if _label != null and Time.get_ticks_msec() >= _label_until_ms:
		_label.text = "ARMOR & HEAVY AMMO\n" + ("RESTOCKING %ds" % int(ceil((_local_cd_until_ms - Time.get_ticks_msec()) / 1000.0)) if cd else "FREE RESUPPLY")
		_label.modulate = COLOR_COOLDOWN if cd else COLOR_READY


# ------------------------------------------------------------------------------------------------
# Interaction contract
# ------------------------------------------------------------------------------------------------
func interact(actor: Variant = null) -> bool:
	var a: Node = actor as Node
	var peer: int = RestStopGeo.peer_of(a) if a != null else RestStopGeo.local_peer_id(self)
	if _is_host():
		var res: Dictionary = host_use(peer)
		_on_result(res)
		return bool(res.get("ok", false))
	if Time.get_ticks_msec() < _local_cd_until_ms:
		# #14: answer locally while restocking instead of spamming the host.
		_on_result({"ok": false, "text": get_interaction_prompt(), "cd": float(_local_cd_until_ms - Time.get_ticks_msec()) / 1000.0})
		return false
	if Time.get_ticks_msec() - _client_req_ms < 400:
		return true
	_client_req_ms = Time.get_ticks_msec()
	if _net_ok():
		rpc_id(1, &"_rpc_use")
	return true


func interact_hold(actor: Node, _delta: float) -> void:
	if not can_interact(actor):
		return
	if Time.get_ticks_msec() - _client_req_ms > 600:
		interact(actor)


func can_interact(_actor: Variant = null) -> bool:
	if _is_host():
		var a: Node = _actor as Node
		var peer: int = RestStopGeo.peer_of(a) if a != null else RestStopGeo.local_peer_id(self)
		return cooldown_left(peer) <= 0.0
	return Time.get_ticks_msec() >= _local_cd_until_ms


func get_interaction_prompt() -> String:
	var left: int = int(ceil((_local_cd_until_ms - Time.get_ticks_msec()) / 1000.0))
	if left > 0:
		return "Armor & Heavy Ammo Bay — restocking (%ds)" % left
	return "Free resupply: shields + ammo"


## Host: top up shield to max + refill ammo. Returns {ok, text, cd}.
func host_use(peer: int) -> Dictionary:
	var p: Node = RestStopGeo.find_player(self, peer)
	if p == null:
		return {"ok": false, "text": "No customer.", "cd": 0.0}
	if not RestStopGeo.is_alive(p):
		return {"ok": false, "text": "Resupply is for the living.", "cd": 0.0}
	if p is Node3D and (p as Node3D).global_position.distance_to(_kiosk_pos()) > USE_RADIUS_M:
		return {"ok": false, "text": "Step up to the kiosk.", "cd": 0.0}
	var ready_at: float = float(_ready_at.get(peer, 0.0))
	if _clock < ready_at:
		return {"ok": false, "text": "Restocking (%ds)." % int(ceil(ready_at - _clock)), "cd": ready_at - _clock}
	var added: float = 0.0
	if "shield" in p and "max_shield" in p:
		added = maxf(0.0, float(p.get("max_shield")) - float(p.get("shield")))
		if added > 0.0:
			RestStopGeo.shield_player(p, added)
	var ammo: bool = RestStopGeo.refill_ammo(p)
	_ready_at[peer] = _clock + cooldown_sec
	resupplied.emit(peer, added, ammo)
	RestStopGeo.play_sfx(self, &"resupply", _kiosk_pos())
	return {"ok": true, "text": "Shields topped off. Ammo restocked.", "cd": cooldown_sec}


func cooldown_left(peer: int) -> float:
	return maxf(0.0, float(_ready_at.get(peer, 0.0)) - _clock)


func debug_advance(sec: float) -> void:
	_clock += sec


@rpc("any_peer", "call_remote", "reliable")
func _rpc_use() -> void:
	if not _is_host():
		return
	var peer: int = multiplayer.get_remote_sender_id()
	var res: Dictionary = host_use(peer)
	rpc_id(peer, &"_rpc_result", bool(res.get("ok", false)), str(res.get("text", "")), float(res.get("cd", 0.0)))


@rpc("authority", "call_remote", "reliable")
func _rpc_result(ok: bool, text: String, cd: float) -> void:
	_on_result({"ok": ok, "text": text, "cd": cd})


func _on_result(res: Dictionary) -> void:
	var cd: float = float(res.get("cd", 0.0))
	if cd > 0.0:
		_local_cd_until_ms = Time.get_ticks_msec() + int(cd * 1000.0)
	if _label != null:
		_label.text = str(res.get("text", ""))
		_label.modulate = Color(1, 1, 1)
		_label_until_ms = Time.get_ticks_msec() + 2500


func _kiosk_pos() -> Vector3:
	var sock: Node3D = get_node_or_null("Socket_Kiosk") as Node3D
	if sock != null and sock.is_inside_tree():
		return sock.global_position
	return global_position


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
