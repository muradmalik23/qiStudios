extends Node3D
## HealStation — per-stop heal kiosk (CONTRACT §4, GDD §2). Interactable (interact / interact_hold).
## Styles (stops.json heal.style): instant, fast, hot, slow_shield, group, slices, cleanse.
## Host-authoritative: host_use(peer_id) validates + applies; per-player heal cooldown (default 20 s) and a
## free full ammo refill every 90 s per player. Heal is disabled while the stop is raided/occupied/closed;
## the free ammo refill also works during raids.

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")
const RestStopInteractable := preload("res://gameplay/reststops/RestStopInteractable.gd")

const DEFAULT_HEAL_COOLDOWN: float = 20.0
const AMMO_COOLDOWN: float = 90.0
const SLICE_LIFETIME: float = 40.0
const SLICE_PICK_RADIUS: float = 1.4

const STYLE_DEFAULTS: Dictionary = {
	"instant": {"amount": 50.0},
	"fast": {"sec": 3.0},
	"hot": {"rate": 25.0, "sec": 5.0, "overheal": 25.0},
	"slow_shield": {"sec": 8.0},
	"group": {"radius": 15.0, "rate": 40.0, "sec": 5.0, "cooldown": 120.0},
	"slices": {"count": 4, "amount": 35.0, "cooldown": 45.0},
	"cleanse": {"amount": 60.0},
}

var stop: Node = null
var style: String = "instant"
var params: Dictionary = {}
var _clock: float = 0.0
var _heal_ready_at: Dictionary = {}   # peer -> clock time
var _ammo_ready_at: Dictionary = {}   # peer -> clock time
var _station_ready_at: float = 0.0    # group / slices station-wide cooldown
var _hots: Array = []                 # {peer, rate, shield_rate, left, overheal, cleanse}
var _slices: Array = []               # {id, pos:Vector3 (global), left}
var _slice_nodes: Dictionary = {}     # id -> Node3D (all peers)
var _slice_seq: int = 0
# client-side prediction of own cooldowns for prompts
var _local_heal_cd_until_ms: int = 0
var _local_ammo_cd_until_ms: int = 0
var _local_station_cd_until_ms: int = 0
var _label: Label3D = null
var _label_until_ms: int = 0


func configure(p_stop: Node, heal: Dictionary) -> void:
	stop = p_stop
	style = str(heal.get("style", "instant"))
	if not STYLE_DEFAULTS.has(style):
		style = "instant"
	params = (STYLE_DEFAULTS[style] as Dictionary).duplicate()
	# stops.json uses seconds / hps / cooldown_sec / amount:"full"; normalise to sec / rate / cooldown / float.
	const ALIASES: Dictionary = {"seconds": "sec", "hps": "rate", "cooldown_sec": "cooldown"}
	for k: Variant in heal.keys():
		var key: String = str(k)
		if key == "style" or key == "desc":
			continue
		key = str(ALIASES.get(key, key))
		var v: Variant = heal[k]
		if key == "amount" and v is String:
			if str(v) == "full":
				v = 9999.0
			elif str(v).is_valid_float():
				v = float(str(v))
			else:
				continue
		params[key] = v


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"heal_station")
	if stop == null:
		stop = get_parent()
	if get_node_or_null("InteractArea") == null:
		RestStopInteractable.make_area(self, Vector3(1.6, 2.2, 1.6), Vector3(0, 1.1, 0))
	_build_visual()


func _build_visual() -> void:
	if get_node_or_null("Kiosk") != null:
		return
	var root := Node3D.new()
	root.name = "Kiosk"
	add_child(root)
	var body_col := Color(0.92, 0.94, 0.96)
	var glow := Color(0.2, 1.0, 0.45)
	RestStopGeo.add_box(root, Vector3(0.8, 1.5, 0.5), Vector3(0, 0.75, 0), RestStopGeo.make_mat(body_col), "Body")
	var cross_mat := RestStopGeo.make_mat(glow, 2.5)
	RestStopGeo.add_box(root, Vector3(0.42, 0.12, 0.04), Vector3(0, 1.15, 0.27), cross_mat, "CrossH")
	RestStopGeo.add_box(root, Vector3(0.12, 0.42, 0.04), Vector3(0, 1.15, 0.27), cross_mat, "CrossV")
	RestStopGeo.add_box(root, Vector3(0.6, 0.05, 0.36), Vector3(0, 1.52, 0), cross_mat, "TopGlow")
	_label = Label3D.new()
	_label.name = "Status"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.006
	_label.font_size = 40
	_label.outline_size = 10
	_label.position = Vector3(0, 2.1, 0)
	_label.modulate = glow
	_label.text = ""
	add_child(_label)


func debug_advance(sec: float) -> void:
	_tick(sec)


func _physics_process(delta: float) -> void:
	_tick(delta)
	if _label != null and _label_until_ms > 0 and Time.get_ticks_msec() > _label_until_ms:
		_label.text = ""
		_label_until_ms = 0


func _tick(delta: float) -> void:
	_clock += delta
	if not multiplayer.is_server():
		return
	# Heal-over-time effects
	var keep: Array = []
	for h: Dictionary in _hots:
		var p: Node = RestStopGeo.find_player(self, int(h["peer"]))
		var step: float = minf(delta, float(h["left"]))
		if p != null and RestStopGeo.is_alive(p) and step > 0.0:
			RestStopGeo.heal_player(p, float(h["rate"]) * step, float(h["overheal"]))
			if float(h["shield_rate"]) > 0.0:
				RestStopGeo.shield_player(p, float(h["shield_rate"]) * step)
		h["left"] = float(h["left"]) - delta
		if float(h["left"]) > 0.0:
			keep.append(h)
	_hots = keep
	# Pizza slices
	if not _slices.is_empty():
		var remain: Array = []
		for s: Dictionary in _slices:
			s["left"] = float(s["left"]) - delta
			var taken: bool = false
			if float(s["left"]) > 0.0:
				for p2: Node in RestStopGeo.players(self):
					if not RestStopGeo.is_alive(p2):
						continue
					if (p2 as Node3D).global_position.distance_to(s["pos"]) <= SLICE_PICK_RADIUS \
							and RestStopGeo.get_hp(p2) < RestStopGeo.get_max_hp(p2):
						RestStopGeo.heal_player(p2, float(params.get("amount", 35.0)))
						taken = true
						break
			if taken or float(s["left"]) <= 0.0:
				_relay_remove_slice(int(s["id"]))
			else:
				remain.append(s)
		_slices = remain


func heal_allowed() -> bool:
	if stop == null:
		return true
	var st: StringName = stop.get("state") if "state" in stop else &"open"
	return st == &"open"


func ammo_allowed() -> bool:
	if stop == null:
		return true
	var st: StringName = stop.get("state") if "state" in stop else &"open"
	return st == &"open" or st == &"raided"


func heal_cooldown_sec() -> float:
	return float(params.get("cooldown", DEFAULT_HEAL_COOLDOWN)) if style not in ["group", "slices"] else DEFAULT_HEAL_COOLDOWN


func heal_cooldown_left(peer: int) -> float:
	if not _is_server():
		# Clients: host-synced time-left (rpc after every use + join snapshot); only our own peer is known.
		var now: int = Time.get_ticks_msec()
		var lt: float = float(_local_heal_cd_until_ms - now) / 1000.0 if peer == _my_peer() else 0.0
		if style in ["group", "slices"]:
			lt = maxf(lt, float(_local_station_cd_until_ms - now) / 1000.0)
		return maxf(0.0, lt)
	var t: float = float(_heal_ready_at.get(peer, 0.0)) - _clock
	if style in ["group", "slices"]:
		t = maxf(t, _station_ready_at - _clock)
	return maxf(0.0, t)


func ammo_cooldown_left(peer: int) -> float:
	if not _is_server():
		if peer != _my_peer():
			return 0.0
		return maxf(0.0, float(_local_ammo_cd_until_ms - Time.get_ticks_msec()) / 1000.0)
	return maxf(0.0, float(_ammo_ready_at.get(peer, 0.0)) - _clock)


func station_cooldown_left() -> float:
	if not _is_server():
		return maxf(0.0, float(_local_station_cd_until_ms - Time.get_ticks_msec()) / 1000.0)
	return maxf(0.0, _station_ready_at - _clock)


func _is_server() -> bool:
	return not is_inside_tree() or multiplayer.is_server()


func _my_peer() -> int:
	return multiplayer.get_unique_id() if is_inside_tree() else 1


func _net_ok() -> bool:
	if not is_inside_tree():
		return false
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	return mp.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Host: push the user's time-left cooldowns (clocks differ → relative seconds), and the station-wide
## cooldown to everyone for group/slices styles.
func _host_sync_cooldowns(peer: int) -> void:
	if not _net_ok() or not multiplayer.is_server():
		return
	if peer != multiplayer.get_unique_id() and peer in multiplayer.get_peers():
		rpc_id(peer, &"_rpc_cooldowns", heal_cooldown_left(peer), ammo_cooldown_left(peer))
	if style in ["group", "slices"]:
		rpc(&"_rpc_station_cd", station_cooldown_left())


@rpc("authority", "call_remote", "reliable")
func _rpc_cooldowns(heal_left: float, ammo_left: float) -> void:
	var now: int = Time.get_ticks_msec()
	_local_heal_cd_until_ms = now + int(heal_left * 1000.0)
	_local_ammo_cd_until_ms = now + int(ammo_left * 1000.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_station_cd(left: float) -> void:
	_local_station_cd_until_ms = Time.get_ticks_msec() + int(left * 1000.0)


## Join snapshot (#18): active pizza slices + station-wide cooldown (relative seconds).
func get_snapshot() -> Dictionary:
	var sl: Array = []
	for s: Dictionary in _slices:
		sl.append([int(s["id"]), s["pos"]])
	return {"slices": sl, "station_left": station_cooldown_left()}


func apply_snapshot(d: Dictionary) -> void:
	for e: Variant in d.get("slices", []):
		if e is Array and (e as Array).size() >= 2 and e[1] is Vector3:
			client_add_slice(int(e[0]), e[1])
	_local_station_cd_until_ms = Time.get_ticks_msec() + int(float(d.get("station_left", 0.0)) * 1000.0)


## Host only. Returns {ok, healed:bool, ammo:bool, text, heal_cd, ammo_cd}.
func host_use(peer: int) -> Dictionary:
	var res := {"ok": false, "healed": false, "ammo": false, "text": "", "heal_cd": 0.0, "ammo_cd": 0.0}
	if not multiplayer.is_server():
		res["text"] = "host only"
		return res
	var p: Node = RestStopGeo.find_player(self, peer)
	if p == null:
		res["text"] = "No player."
		return res
	if not RestStopGeo.is_alive(p):
		res["text"] = "Get revived first. We don't serve ghosts."
		return res
	var msgs: PackedStringArray = []
	# --- heal ---
	if not heal_allowed():
		var st: StringName = stop.get("state") if stop != null and "state" in stop else &""
		msgs.append("Heals offline during the raid!" if st == &"raided" else "Kitchen's closed.")
	elif heal_cooldown_left(peer) > 0.0:
		msgs.append("Heal ready in %ds" % ceili(heal_cooldown_left(peer)))
	else:
		_apply_heal(p, peer)
		res["healed"] = true
		msgs.append(_heal_text())
		_heal_ready_at[peer] = _clock + heal_cooldown_sec()
		if style == "group":
			_station_ready_at = _clock + float(params.get("cooldown", 120.0))
		elif style == "slices":
			_station_ready_at = _clock + float(params.get("cooldown", 45.0))
	# --- free ammo refill ---
	if ammo_allowed():
		if ammo_cooldown_left(peer) <= 0.0:
			if RestStopGeo.refill_ammo(p):
				res["ammo"] = true
				msgs.append("Free ammo refill!")
			_ammo_ready_at[peer] = _clock + AMMO_COOLDOWN
		else:
			msgs.append("Free ammo in %ds" % ceili(ammo_cooldown_left(peer)))
	res["ok"] = bool(res["healed"]) or bool(res["ammo"])
	res["text"] = " · ".join(msgs)
	res["heal_cd"] = heal_cooldown_left(peer)
	res["ammo_cd"] = ammo_cooldown_left(peer)
	if res["ok"]:
		RestStopGeo.play_sfx(self, &"heal_station_use", global_position)
	_host_sync_cooldowns(peer)
	return res


func _apply_heal(p: Node, peer: int) -> void:
	var max_hp: float = RestStopGeo.get_max_hp(p)
	match style:
		"instant":
			RestStopGeo.heal_player(p, float(params.get("amount", 50.0)))
		"fast":
			var sec: float = maxf(0.1, float(params.get("sec", 3.0)))
			_hots.append({"peer": peer, "rate": max_hp / sec, "shield_rate": 0.0, "left": sec, "overheal": 0.0})
		"hot":
			_hots.append({"peer": peer, "rate": float(params.get("rate", 25.0)), "shield_rate": 0.0,
				"left": float(params.get("sec", 5.0)), "overheal": float(params.get("overheal", 25.0))})
		"slow_shield":
			var sec2: float = maxf(0.1, float(params.get("sec", 8.0)))
			var max_sh: float = float(p.get("max_shield")) if "max_shield" in p else 100.0
			_hots.append({"peer": peer, "rate": max_hp / sec2, "shield_rate": max_sh / sec2, "left": sec2, "overheal": 0.0})
		"group":
			var radius: float = float(params.get("radius", 15.0))
			for q: Node in RestStopGeo.players(self):
				if RestStopGeo.is_alive(q) and (q as Node3D).global_position.distance_to(global_position) <= radius:
					_hots.append({"peer": RestStopGeo.peer_of(q), "rate": float(params.get("rate", 40.0)), "shield_rate": 0.0,
						"left": float(params.get("sec", 5.0)), "overheal": 0.0})
		"slices":
			_spawn_slices(int(params.get("count", 4)))
		"cleanse":
			RestStopGeo.heal_player(p, float(params.get("amount", 60.0)))
			_cleanse(p)


func _heal_text() -> String:
	match style:
		"instant": return "+%d HP" % int(params.get("amount", 50.0))
		"fast": return "Full heal in %.0fs" % float(params.get("sec", 3.0))
		"hot": return "%d HP/s + overheal" % int(params.get("rate", 25.0))
		"slow_shield": return "Slow heal + shields"
		"group": return "Group heal! Huddle up."
		"slices": return "Pizza's on the floor. Grab a slice!"
		"cleanse": return "+%d HP, status cleansed" % int(params.get("amount", 60.0))
	return "Healed"


func _cleanse(p: Node) -> void:
	for m: StringName in [&"cleanse_status", &"clear_status_effects", &"cleanse"]:
		if p.has_method(m):
			p.call(m)
			return
	if p.has_meta(&"status_effects"):
		p.set_meta(&"status_effects", {})


func _spawn_slices(count: int) -> void:
	var base: Transform3D = global_transform
	for i: int in range(count):
		var ang: float = TAU * float(i) / float(maxi(1, count))
		var local := Vector3(cos(ang) * 1.6, 0.15, 1.8 + sin(ang) * 1.2)
		_slice_seq += 1
		var pos: Vector3 = base * local
		_slices.append({"id": _slice_seq, "pos": pos, "left": SLICE_LIFETIME})
		_relay_add_slice(_slice_seq, pos)


func _relay_add_slice(id: int, pos: Vector3) -> void:
	client_add_slice(id, pos)
	var sys: Node = stop.get("system") if stop != null and "system" in stop else null
	if sys != null and sys.has_method(&"broadcast_slice"):
		sys.call(&"broadcast_slice", stop.get("stop_id"), id, pos, true)


func _relay_remove_slice(id: int) -> void:
	client_remove_slice(id)
	var sys: Node = stop.get("system") if stop != null and "system" in stop else null
	if sys != null and sys.has_method(&"broadcast_slice"):
		sys.call(&"broadcast_slice", stop.get("stop_id"), id, Vector3.ZERO, false)


## All peers: visual slice.
func client_add_slice(id: int, pos: Vector3) -> void:
	if _slice_nodes.has(id):
		return
	var n := Node3D.new()
	n.name = "Slice%d" % id
	add_child(n)
	n.global_position = pos
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.45, 0.06, 0.5)
	mi.mesh = pm
	mi.rotation_degrees = Vector3(90, 0, 0)
	mi.material_override = RestStopGeo.make_mat(Color(1.0, 0.75, 0.25), 0.8)
	n.add_child(mi)
	_slice_nodes[id] = n


func client_remove_slice(id: int) -> void:
	var n: Node = _slice_nodes.get(id, null)
	if n != null and is_instance_valid(n):
		n.queue_free()
	_slice_nodes.erase(id)


func get_slice_count() -> int:
	return _slices.size()


# ------------------------------------------------------------------------------------------------
# Interaction
# ------------------------------------------------------------------------------------------------
func interact(actor: Node = null) -> void:
	if stop != null and stop.has_method(&"on_part_interact"):
		stop.call(&"on_part_interact", &"heal", actor)
	elif multiplayer.is_server():
		show_result(host_use(RestStopGeo.peer_of(actor)))


func interact_hold(actor: Node, delta: float) -> void:
	if not has_meta(&"_held_ms") or Time.get_ticks_msec() - int(get_meta(&"_held_ms")) > 400:
		interact(actor)
	set_meta(&"_held_ms", Time.get_ticks_msec())


## Local (any peer): show result text above the kiosk + remember own cooldowns for the prompt.
func show_result(res: Dictionary) -> void:
	var now: int = Time.get_ticks_msec()
	# Gate refusals (too_far / dead / invalid) carry no cooldown keys: keep the predicted cooldowns.
	if res.has("heal_cd"):
		_local_heal_cd_until_ms = now + int(float(res.get("heal_cd", 0.0)) * 1000.0)
	if res.has("ammo_cd"):
		_local_ammo_cd_until_ms = now + int(float(res.get("ammo_cd", 0.0)) * 1000.0)
	if _label != null:
		_label.text = str(res.get("text", ""))
		_label_until_ms = now + 2500


func get_interaction_prompt() -> String:
	if stop != null and "state" in stop:
		var st: StringName = stop.get("state")
		if st == &"occupied" or st == &"capturing":
			return "Heal station offline (capture the stop)"
		if st == &"closed":
			return "Closed today"
	var me: int = _my_peer()
	var hl: int = ceili(heal_cooldown_left(me))
	var al: int = ceili(ammo_cooldown_left(me))
	var heal_part: String = "Heal (%s)" % _style_name() if hl <= 0 else "Heal in %ds" % hl
	if stop != null and "state" in stop and stop.get("state") == &"raided":
		heal_part = "Heal offline (raid!)"
	var ammo_part: String = "free ammo" if al <= 0 else "ammo in %ds" % al
	return "%s + %s" % [heal_part, ammo_part]


func _style_name() -> String:
	match style:
		"instant": return "+%d HP" % int(params.get("amount", 50.0))
		"fast": return "full in %.0fs" % float(params.get("sec", 3.0))
		"hot": return "heal-over-time"
		"slow_shield": return "HP + shields"
		"group": return "group heal"
		"slices": return "pizza drop"
		"cleanse": return "heal + cleanse"
	return style
