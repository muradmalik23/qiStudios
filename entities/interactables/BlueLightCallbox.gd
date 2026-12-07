extends Node3D
## BlueLightCallbox — repurposed (BOILER DOWN PvE) as a paid respawn beacon.
## Hold/press interact for a 2.5 s channel (cancels if the caller dies or walks > 4.5 m away); on completion
## the host respawns the first DEAD teammate next to the callbox for 750 BB, then the box recharges for 90 s.
## Standalone-placeable (instance the .tscn anywhere). Host-authoritative; clients rpc_id(1, ...).
## Old heat-wipe / quickhack / story behaviour removed.

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")
const RestStopSystemScript := preload("res://gameplay/reststops/RestStopSystem.gd")

const DEFAULT_COOLDOWN_SEC: float = 90.0
const DEFAULT_CHANNEL_DURATION_SEC: float = 2.5
const DEFAULT_RESPAWN_COST: int = 750
const CHANNEL_MAX_DISTANCE_M: float = 4.5

const COLOR_READY: Color = Color(0.10, 0.48, 1.0, 1.0)
const COLOR_CHANNEL: Color = Color(0.15, 0.88, 1.0, 1.0)
const COLOR_COOLDOWN: Color = Color(0.85, 0.46, 0.10, 1.0)
const COLOR_IDLE: Color = Color(0.06, 0.22, 0.45, 1.0)

signal channel_started(callbox_id: StringName, peer_id: int)
signal channel_canceled(callbox_id: StringName, reason: StringName)
signal respawn_completed(callbox_id: StringName, payer_peer: int, target_peer: int)

@export var callbox_id: StringName = &"callbox_00"
@export var cooldown_sec: float = DEFAULT_COOLDOWN_SEC
@export var channel_duration_sec: float = DEFAULT_CHANNEL_DURATION_SEC
@export var respawn_cost: int = DEFAULT_RESPAWN_COST

var cooldown_remaining: float = 0.0
var channel_progress: float = 0.0
var is_channeling: bool = false
var last_result_text: String = ""

var _channel_peer: int = 0
var _channel_elapsed: float = 0.0
var _dome_mat: StandardMaterial3D = null
var _panel_mat: StandardMaterial3D = null
var _sync_acc: float = 0.0
var _vis_acc: float = 0.0
var _strobe: float = 0.0
var _client_req_ms: int = 0
var _label: Label3D = null
var _label_until_ms: int = 0

@onready var _beacon_dome_mesh: MeshInstance3D = get_node_or_null("VisualRoot/BeaconDomeMesh") as MeshInstance3D
@onready var _panel_glow_mesh: MeshInstance3D = get_node_or_null("VisualRoot/PanelGlowMesh") as MeshInstance3D
@onready var _beacon_light: OmniLight3D = get_node_or_null("BeaconLight") as OmniLight3D
@onready var _interact_area: Area3D = get_node_or_null("InteractArea") as Area3D
@onready var _body_collider: StaticBody3D = get_node_or_null("BodyCollider") as StaticBody3D


func _ready() -> void:
	for grp: StringName in [&"interactable", &"blue_light_callboxes", &"callboxes"]:
		if not is_in_group(grp):
			add_to_group(grp)
	if is_in_group(&"hackable"):
		remove_from_group(&"hackable")
	if _interact_area != null:
		_interact_area.collision_layer = 128
		if not _interact_area.is_in_group(&"interactable"):
			_interact_area.add_to_group(&"interactable")
	if _body_collider != null:
		_body_collider.collision_layer = 1
		_body_collider.collision_mask = 0
	if _beacon_dome_mesh != null:
		_dome_mat = _dup_mat(_beacon_dome_mesh)
	if _panel_glow_mesh != null:
		_panel_mat = _dup_mat(_panel_glow_mesh)
	if _beacon_light != null:
		_beacon_light.shadow_enabled = false
	_label = Label3D.new()
	_label.name = "StatusLabel"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.pixel_size = 0.006
	_label.outline_size = 10
	_label.position = Vector3(0, 3.35, 0)
	_label.visible = false
	add_child(_label)
	_update_visuals(0.0)


func _dup_mat(mi: MeshInstance3D) -> StandardMaterial3D:
	var m: Material = mi.material_override
	var sm: StandardMaterial3D = (m.duplicate() as StandardMaterial3D) if m is StandardMaterial3D else StandardMaterial3D.new()
	sm.emission_enabled = true
	mi.material_override = sm
	return sm


func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	if _is_host():
		host_tick(delta)
	elif cooldown_remaining > 0.0:
		cooldown_remaining = maxf(0.0, cooldown_remaining - delta)   # between 2 Hz host syncs
	_vis_acc += delta
	if _vis_acc >= 0.1:
		_update_visuals(_vis_acc)
		_vis_acc = 0.0


# ------------------------------------------------------------------------------------------------
# Interaction contract (PlayerController: interact(actor), get_interaction_prompt(); optional hold)
# ------------------------------------------------------------------------------------------------
func interact(actor: Variant = null) -> bool:
	var a: Node = actor as Node
	var peer: int = RestStopGeo.peer_of(a) if a != null else RestStopGeo.local_peer_id(self)
	if _is_host():
		var res: Dictionary = host_begin(peer)
		_show_text(str(res.get("text", "")))
		return bool(res.get("ok", false))
	# Client: answer locally while recharging / busy instead of spamming the host (#13).
	if cooldown_remaining > 0.0:
		_show_text("Recharging (%ds)." % int(ceil(cooldown_remaining)))
		return false
	if is_channeling:
		return false
	if Time.get_ticks_msec() - _client_req_ms < 300:
		return true
	_client_req_ms = Time.get_ticks_msec()
	if _net_ok():
		rpc_id(1, &"_rpc_request_channel")
	return true


func interact_hold(actor: Node, _delta: float) -> void:
	if is_channeling or not can_interact(actor):
		return
	interact(actor)


func can_interact(_actor: Variant = null) -> bool:
	return cooldown_remaining <= 0.0 and not is_channeling


func get_interaction_prompt() -> String:
	if is_channeling:
		return "Blue-Light: calling dispatch… %d%%" % int(channel_progress * 100.0)
	if cooldown_remaining > 0.0:
		return "Blue-Light recharging (%ds)" % int(ceil(cooldown_remaining))
	var t: Node = _first_dead(0)
	if t == null:
		return "Blue-Light Callbox — respawns a fallen teammate (%d BB)" % respawn_cost
	return "Respawn %s (%d BB)" % [_name_of(t), respawn_cost]


func get_prompt_text() -> String:
	return get_interaction_prompt()


func get_cooldown_remaining() -> float:
	return cooldown_remaining


func is_on_cooldown() -> bool:
	return cooldown_remaining > 0.0


func get_channel_progress() -> float:
	return channel_progress


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_channel() -> void:
	if not _is_host():
		return
	var peer: int = multiplayer.get_remote_sender_id()
	var res: Dictionary = host_begin(peer)
	if _net_ok() and peer != RestStopGeo.local_peer_id(self):
		rpc_id(peer, &"_rpc_result", str(res.get("text", "")))


@rpc("authority", "call_remote", "reliable")
func _rpc_result(text: String) -> void:
	_show_text(text)


# ------------------------------------------------------------------------------------------------
# Host logic
# ------------------------------------------------------------------------------------------------
func host_begin(peer: int) -> Dictionary:
	if cooldown_remaining > 0.0:
		return {"ok": false, "text": "Recharging (%ds)." % int(ceil(cooldown_remaining))}
	if is_channeling:
		return {"ok": false, "text": "Line busy."}
	var payer: Node = _player(peer)
	if payer == null:
		return {"ok": false, "text": "Who's calling?", "reason": "invalid"}
	if not RestStopGeo.is_alive(payer):
		return {"ok": false, "text": "You can't dial from the afterlife."}
	if payer is Node3D and (payer as Node3D).global_position.distance_to(global_position) > CHANNEL_MAX_DISTANCE_M + 1.0:
		return {"ok": false, "text": "Get closer to the callbox."}
	if _first_dead(peer) == null:
		return {"ok": false, "text": "Nobody to respawn. Everyone's (mostly) fine."}
	if _balance(peer, payer) < respawn_cost:
		return {"ok": false, "text": "Respawn costs %d BB." % respawn_cost}
	is_channeling = true
	_channel_peer = peer
	_channel_elapsed = 0.0
	channel_progress = 0.0
	channel_started.emit(callbox_id, peer)
	RestStopGeo.play_sfx(self, &"callbox_channel", global_position)
	_broadcast()
	return {"ok": true, "text": "Calling dispatch…"}


func host_cancel(reason: StringName = &"cancelled") -> void:
	if not is_channeling:
		return
	is_channeling = false
	channel_progress = 0.0
	_channel_peer = 0
	channel_canceled.emit(callbox_id, reason)
	_broadcast()


func host_tick(delta: float) -> void:
	if cooldown_remaining > 0.0:
		cooldown_remaining = maxf(0.0, cooldown_remaining - delta)
	if is_channeling:
		var payer: Node = _player(_channel_peer)
		if payer == null:
			host_cancel(&"left")
			return
		if not RestStopGeo.is_alive(payer):
			host_cancel(&"dead")
			return
		if payer is Node3D and (payer as Node3D).global_position.distance_to(global_position) > CHANNEL_MAX_DISTANCE_M:
			host_cancel(&"out_of_range")
			return
		_channel_elapsed += delta
		channel_progress = clampf(_channel_elapsed / maxf(0.01, channel_duration_sec), 0.0, 1.0)
		if _channel_elapsed >= channel_duration_sec:
			_host_complete()
	_sync_acc += delta
	if _sync_acc >= 0.5:
		_sync_acc = 0.0
		if is_channeling or cooldown_remaining > 0.0:
			_broadcast()


func _host_complete() -> void:
	var payer_peer: int = _channel_peer
	is_channeling = false
	channel_progress = 0.0
	_channel_peer = 0
	var target: Node = _first_dead(payer_peer)
	if target == null:
		last_result_text = "Nobody to respawn."
		_broadcast()
		return
	var xf := Transform3D(global_transform.basis.orthonormalized(), global_position + global_transform.basis.z.normalized() * 2.0 + Vector3(0, 0.1, 0))
	var res: Dictionary = {}
	var sys: Node = RestStopSystemScript.find(self)
	if sys != null and sys.has_method(&"host_respawn_at"):
		res = sys.call(&"host_respawn_at", payer_peer, RestStopGeo.peer_of(target), xf, respawn_cost)
	else:
		var payer: Node = _player(payer_peer)
		if payer != null and RestStopGeo.get_bb(payer) < respawn_cost:
			res = {"ok": false, "text": "Respawn costs %d BB." % respawn_cost}
		else:
			if payer != null:
				RestStopGeo.add_bb(payer, -respawn_cost)
			RestStopSystemScript.respawn_player(target, xf)
			res = {"ok": true, "text": "%s is back." % _name_of(target)}
	last_result_text = str(res.get("text", ""))
	if bool(res.get("ok", false)):
		cooldown_remaining = cooldown_sec
		respawn_completed.emit(callbox_id, payer_peer, RestStopGeo.peer_of(target))
		RestStopGeo.play_sfx(self, &"callbox_respawn", global_position)
	_show_text(last_result_text)
	if _net_ok():
		rpc(&"_rpc_result", last_result_text)
	_broadcast()


func _broadcast() -> void:
	if _net_ok() and _is_host():
		rpc(&"_rpc_sync", cooldown_remaining, channel_progress, is_channeling)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync(cd: float, prog: float, ch: bool) -> void:
	cooldown_remaining = cd
	channel_progress = prog
	is_channeling = ch


func _first_dead(exclude_peer: int) -> Node:
	for p: Node in RestStopGeo.players(self):
		if RestStopGeo.peer_of(p) != exclude_peer and RestStopGeo.is_dead(p):
			return p
	return null


func _player(peer: int) -> Node:
	return RestStopGeo.find_player(self, peer)


func _balance(peer: int, p: Node) -> int:
	var sys: Node = RestStopSystemScript.find(self)
	if sys != null:
		var shop: Node = sys.get_node_or_null("ShopService")
		if shop != null and shop.has_method(&"get_balance"):
			return int(shop.call(&"get_balance", peer))
	return RestStopGeo.get_bb(p)


func _name_of(p: Node) -> String:
	if "display_name" in p and str(p.get("display_name")) != "":
		return str(p.get("display_name"))
	return "teammate"


# ------------------------------------------------------------------------------------------------
# Visuals
# ------------------------------------------------------------------------------------------------
func _update_visuals(dt: float) -> void:
	_strobe += dt
	var c: Color = COLOR_READY
	var energy: float = 3.5
	if is_channeling:
		c = COLOR_CHANNEL
		energy = 4.0 + 3.0 * absf(sin(_strobe * 12.0))
	elif cooldown_remaining > 0.0:
		c = COLOR_COOLDOWN
		energy = 1.2
	else:
		energy = 3.0 + 1.2 * absf(sin(_strobe * 2.0))
	if _dome_mat != null:
		_dome_mat.albedo_color = c
		_dome_mat.emission = c
		_dome_mat.emission_energy_multiplier = energy
	if _panel_mat != null:
		_panel_mat.emission = c
	if _beacon_light != null:
		_beacon_light.light_color = c
		_beacon_light.light_energy = energy * 0.7
	if _label != null:
		if is_channeling:
			_label.visible = true
			_label.text = "CALLING %d%%" % int(channel_progress * 100.0)
			_label.modulate = COLOR_CHANNEL
		elif Time.get_ticks_msec() < _label_until_ms:
			_label.visible = true
		elif cooldown_remaining > 0.0:
			_label.visible = true
			_label.text = "RECHARGING %ds" % int(ceil(cooldown_remaining))
			_label.modulate = COLOR_COOLDOWN
		else:
			_label.visible = false


func _show_text(text: String) -> void:
	if text.is_empty() or _label == null:
		return
	_label.text = text
	_label.modulate = Color(1, 1, 1)
	_label.visible = true
	_label_until_ms = Time.get_ticks_msec() + 3000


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
