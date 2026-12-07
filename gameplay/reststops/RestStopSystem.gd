extends Node3D
## RestStopSystem — World/Systems/RestStops (CONTRACT §2/§4). Registry of RestStop nodes, RPC hub for
## rest-stop state, interactions, pizza slices, announcements, teammate respawns. Host-authoritative:
## all mutations run on the server; clients call client_* helpers which rpc_id(1, request_*).
## Children (created by gameplay/mounts/reststop_mount.gd): ShopService, PerkService, HungerDirector,
## CityBus, Stops/<stop_id>, Callboxes/RS_Callbox_NN.

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")

signal stop_state_changed(stop_id: StringName, state: StringName)
signal raid_started(stop_id: StringName, pos: Vector3, budget: int)
signal raid_ended(stop_id: StringName, defended: bool)
signal capture_wave_requested(stop_id: StringName, pos: Vector3, duration: float, budget: int)
signal stop_captured(stop_id: StringName)
signal team_payout(reason: StringName, amount: int)

const RESPAWN_COST: int = 750
const CAPTURE_PAYOUT: int = 300
const RAID_DEFENDED_PAYOUT: int = 200
const DAY_LENGTH_SEC: float = 600.0
const RESPAWN_PAYER_RADIUS: float = 25.0
const BATCH_INTERVAL: float = 0.25          # progress/hunger/raid timer batch sync (4 Hz, unreliable)
const SNAPSHOT_RETRY_SEC: float = 1.0       # clients re-request the join snapshot until it arrives
const POI_JSON: String = "res://data/purdue/poi.json"
const TRAFFIC_EXCLUSION_RADIUS: float = 28.0

## Static Resource caches in scripts we instance (storefront kits, CityBus visual mesh kit, shop UI).
## Static Resource refs released after the rendering/text servers shut down crash at exit
## (0xC0000005), so we drop them from our _exit_tree. [script path, static var name]
const STATIC_CACHES: Array = [
	["res://gameplay/reststops/storefronts/BrandFront.gd", "_prims"],
	["res://gameplay/reststops/storefronts/BrandFront.gd", "_font_cache"],
	["res://gameplay/reststops/storefronts/DiningCourtFront.gd", "_fonts"],
	["res://gameplay/reststops/storefronts/DiningCourtFront.gd", "_vc_mats"],
	["res://gameplay/reststops/storefronts/DiningCourtFront.gd", "_unit_box"],
	["res://gameplay/reststops/storefronts/HfsRetailFront.gd", "_mesh_cache"],
	["res://gameplay/reststops/storefronts/HfsRetailFront.gd", "_font_cache"],
	["res://gameplay/reststops/storefronts/StorefrontKit.gd", "_mat_cache"],
	["res://entities/vehicles/traffic/TrafficMeshKit.gd", "_near_mat"],
	["res://entities/vehicles/traffic/TrafficMeshKit.gd", "_far_mat"],
	["res://entities/vehicles/traffic/TrafficMeshKit.gd", "_glass_mat"],
	["res://entities/vehicles/traffic/TrafficMeshKit.gd", "_mesh_cache"],
	["res://ui/shop/ShopStyle.gd", "_fonts"],
	["res://ui/shop/ShopData.gd", "_cache"],
]

var world: Node = null
var elapsed: float = 0.0             # host match clock used for the fallback day index
var force_day: int = -1              # debug/tests: >= 0 overrides the in-game day index
var pay_team_rewards: bool = true    # set false if Match pays rest-stop rewards itself
var _stop_data: Dictionary = {}      # id(String) -> stops.json entry
var _order: Array = []               # ids in creation order
var _wtc: Node = null
var _wtc_searched: bool = false
var _snapshot_done: bool = false
var _snap_acc: float = 0.75
var _batch_acc: float = 0.0
var _dirty: Dictionary = {}          # sid -> true (progress batch pending)
var _spawn_xf: Variant = null        # cached fallback spawn Transform3D


static func find(tree_or_node: Variant) -> Node:
	var tree: SceneTree = null
	if tree_or_node is SceneTree:
		tree = tree_or_node
	elif tree_or_node is Node and (tree_or_node as Node).is_inside_tree():
		tree = (tree_or_node as Node).get_tree()
	if tree == null:
		return null
	var arr: Array = tree.get_nodes_in_group(&"rest_stop_system")
	if not arr.is_empty():
		return arr[0]
	var cs: Node = tree.current_scene
	if cs != null:
		var n: Node = cs.get_node_or_null("Systems/RestStops")
		if n != null:
			return n
	return null


func _ready() -> void:
	add_to_group(&"rest_stop_system")
	if multiplayer != null and not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)


func _exit_tree() -> void:
	if multiplayer != null and multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.disconnect(_on_connected_to_server)
	clear_static_caches()


func _on_connected_to_server() -> void:
	_snapshot_done = false
	_snap_acc = 0.0
	_request_snapshot()


func _physics_process(delta: float) -> void:
	if _is_host():
		elapsed += delta
		_batch_acc += delta
		if _batch_acc >= BATCH_INTERVAL:
			_batch_acc = 0.0
			flush_progress_batch()
	elif not _snapshot_done:
		_snap_acc += delta
		if _snap_acc >= SNAPSHOT_RETRY_SEC:
			_snap_acc = 0.0
			_request_snapshot()


## Deferred once after mount (instance-bound, so it never runs on a freed system).
func run_post_mount() -> void:
	if not is_inside_tree():
		return
	var tm: Node = get_node_or_null("/root/TrafficManager")
	if tm == null and world != null:
		tm = world.find_child("TrafficManager", true, false)
	if tm != null and tm.has_method(&"add_exclusion"):
		for s: Node in get_stops():
			var c: Vector3 = (s as Node3D).global_position if s is Node3D else Vector3.ZERO
			if s.has_method(&"get_safe_center"):
				c = s.call(&"get_safe_center")
			tm.call(&"add_exclusion", c, TRAFFIC_EXCLUSION_RADIUS)
	RestStopGeo.clear_caches(true)   # #25: drop the OSM building list once stops are placed


static func clear_static_caches() -> void:
	RestStopGeo.clear_caches(true)
	if RestStopGeo.bisect("nostaticclear"):
		return
	for e: Array in STATIC_CACHES:
		var path: String = e[0]
		if not ResourceLoader.has_cached(path):
			continue
		var scr: Script = load(path) as Script
		if scr == null:
			continue
		var nm: StringName = StringName(e[1])
		# NOTE: get_script_property_list() does NOT list static vars; Script.get() does return them.
		var v: Variant = scr.get(nm)
		if v is Dictionary:
			(v as Dictionary).clear()
		elif v is Array:
			(v as Array).clear()
		elif v is Object:
			scr.set(nm, null)


# ------------------------------------------------------------------------------------------------
# Registry
# ------------------------------------------------------------------------------------------------
func register_stop(stop: Node) -> void:
	var sid: String = str(stop.get("stop_id"))
	if not _order.has(sid):
		_order.append(sid)
	var d: Variant = stop.get("data")
	_stop_data[sid] = d if d is Dictionary else {}


func stops_root() -> Node:
	return get_node_or_null("Stops")


func get_stop(stop_id: Variant) -> Node:
	var root: Node = stops_root()
	if root == null:
		return null
	return root.get_node_or_null(NodePath(str(stop_id)))


func get_stops() -> Array:
	var out: Array = []
	var root: Node = stops_root()
	if root == null:
		return out
	for c: Node in root.get_children():
		if "stop_id" in c:
			out.append(c)
	return out


func get_stop_data(stop_id: Variant) -> Dictionary:
	var sid: String = str(stop_id)
	if _stop_data.has(sid):
		return _stop_data[sid]
	var s: Node = get_stop(sid)
	if s != null and s.get("data") is Dictionary:
		return s.get("data")
	return {}


func get_open_stops() -> Array:
	var out: Array = []
	for s: Node in get_stops():
		if StringName(s.get("state")) == &"open":
			out.append(s)
	return out


func get_captured_stops() -> Array:
	var out: Array = []
	for s: Node in get_stops():
		if s.has_method(&"is_captured") and bool(s.call(&"is_captured")):
			out.append(s)
	return out


func nearest_open_stop(pos: Vector3) -> Node:
	return _nearest(get_open_stops(), pos)


func nearest_stop(pos: Vector3) -> Node:
	return _nearest(get_stops(), pos)


func _nearest(arr: Array, pos: Vector3, exclude: Node = null) -> Node:
	var best: Node = null
	var bd: float = INF
	for s: Node in arr:
		if s == exclude or not (s is Node3D):
			continue
		var d: float = (s as Node3D).global_position.distance_squared_to(pos)
		if d < bd:
			bd = d
			best = s
	return best


## Nearest other open stop (CityBus default destination).
func next_open_stop(from_stop: Node) -> Node:
	var pos: Vector3 = (from_stop as Node3D).global_position if from_stop is Node3D else Vector3.ZERO
	return _nearest(get_open_stops(), pos, from_stop)


## True when at least one stop is captured (its respawn kiosk is a valid respawn point).
func has_respawn_point() -> bool:
	return not get_captured_stops().is_empty()


## Nearest captured stop's respawn transform (Match uses this on wipe / respawn). When nothing is
## captured, falls back to the Bell Tower spawn from data/purdue/poi.json "spawn" (grounded).
func get_respawn_transform(pos_hint: Vector3 = Vector3.ZERO) -> Transform3D:
	var s: Node = _nearest(get_captured_stops(), pos_hint)
	if s != null and s.has_method(&"get_respawn_transform"):
		return s.call(&"get_respawn_transform")
	return get_fallback_spawn_transform()


func get_fallback_spawn_transform() -> Transform3D:
	if _spawn_xf is Transform3D:
		return _spawn_xf
	var pos: Vector3 = Vector3(0, 0, 10)
	var yaw: float = 0.0
	if FileAccess.file_exists(POI_JSON):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(POI_JSON))
		if j is Dictionary and (j as Dictionary).get("spawn") is Dictionary:
			var sp: Dictionary = j["spawn"]
			var p: Variant = sp.get("pos")
			if p is Array and (p as Array).size() >= 3:
				pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
			yaw = float(sp.get("yaw_deg", 0.0))
	pos.y = RestStopGeo.ground_y(world if world != null else self, Vector2(pos.x, pos.z)) + 0.1
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), pos)
	_spawn_xf = xf
	return xf


func is_point_safe(pos: Vector3) -> bool:
	for s: Node in get_stops():
		if s.has_method(&"is_point_safe") and bool(s.call(&"is_point_safe", pos)):
			return true
	return false


func get_player_node(peer_id: int) -> Node:
	if world != null:
		var n: Node = world.get_node_or_null("Players/%d" % peer_id)
		if n != null:
			return n
	return RestStopGeo.find_player(self, peer_id)


func local_peer_id() -> int:
	return RestStopGeo.local_peer_id(self)


# ------------------------------------------------------------------------------------------------
# Day / Sunday (Chick-fil-A)
# ------------------------------------------------------------------------------------------------
func get_day_index() -> int:
	if force_day >= 0:
		return force_day
	var m: Node = get_node_or_null("/root/Match")
	if m != null:
		if m.has_method(&"get_day_index"):
			return int(m.call(&"get_day_index"))
		if "day_index" in m:
			return int(m.get("day_index"))
	var w: Node = _weather_time()
	if w != null:
		if w.has_method(&"get_day_index"):
			return int(w.call(&"get_day_index"))
		if "day_index" in w:
			return int(w.get("day_index"))
	return int(elapsed / DAY_LENGTH_SEC)


func _weather_time() -> Node:
	if _wtc != null and is_instance_valid(_wtc):
		return _wtc
	if _wtc_searched:
		return null
	_wtc_searched = true
	var g: Array = get_tree().get_nodes_in_group(&"weather_time") if is_inside_tree() else []
	if not g.is_empty():
		_wtc = g[0]
	elif world != null:
		_wtc = world.find_child("WeatherTimeController", true, false)
	return _wtc


func is_sunday() -> bool:
	return posmod(get_day_index(), 7) == 6


# ------------------------------------------------------------------------------------------------
# State sync
# ------------------------------------------------------------------------------------------------
func host_broadcast_state(stop: Node) -> void:
	_dirty.erase(str(stop.get("stop_id")))
	if not _net_ok():
		return
	rpc(&"_sync_stop_state", str(stop.get("stop_id")), str(stop.get("state")), float(stop.get("capture_progress")),
			_extra_of(stop))


## Marks a stop's progress/hunger/raid timer dirty; flushed in one unreliable batch at 4 Hz.
func host_broadcast_progress(stop: Node) -> void:
	_dirty[str(stop.get("stop_id"))] = true


func flush_progress_batch() -> void:
	if _dirty.is_empty():
		return
	var batch: Array = []
	for sid: Variant in _dirty.keys():
		var s: Node = get_stop(sid)
		if s == null:
			continue
		batch.append([str(sid), float(s.get("capture_progress")), float(s.get("hunger")), float(s.get("raid_time_left"))])
	_dirty.clear()
	if batch.is_empty() or not _net_ok():
		return
	rpc(&"_sync_progress_batch", batch)


func _extra_of(stop: Node) -> Dictionary:
	return {"hunger": float(stop.get("hunger")), "recapture": bool(stop.get("recapture")),
			"raid_left": float(stop.get("raid_time_left")), "defend": float(stop.get("defend_duration"))}


@rpc("authority", "call_remote", "reliable")
func _sync_stop_state(sid: String, st: String, progress: float, extra: Dictionary) -> void:
	var stop: Node = get_stop(sid)
	if stop == null:
		return
	_apply_extra(stop, extra)
	stop.call(&"apply_state", StringName(st), progress, true)


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_progress_batch(batch: Array) -> void:
	for e: Variant in batch:
		if not (e is Array) or (e as Array).size() < 4:
			continue
		var stop: Node = get_stop(str(e[0]))
		if stop == null:
			continue
		stop.set("capture_progress", float(e[1]))
		stop.set("hunger", float(e[2]))
		stop.set("raid_time_left", float(e[3]))
		if stop.has_method(&"_refresh_visuals"):
			stop.call(&"_refresh_visuals")


func _apply_extra(stop: Node, extra: Dictionary) -> void:
	if extra.has("hunger"):
		stop.set("hunger", float(extra["hunger"]))
	if extra.has("recapture"):
		stop.set("recapture", bool(extra["recapture"]))
	if extra.has("raid_left"):
		stop.set("raid_time_left", float(extra["raid_left"]))
	if extra.has("defend"):
		stop.set("defend_duration", float(extra["defend"]))


func is_snapshot_done() -> bool:
	return _snapshot_done or _is_host()


func _request_snapshot() -> void:
	if _snapshot_done or _is_host() or not _net_ok():
		return
	rpc_id(1, &"request_snapshot")


## [[sid, state, progress, extra, heal_station_snapshot], ...]
func build_snapshot() -> Array:
	var arr: Array = []
	for s: Node in get_stops():
		var hs: Node = s.get_node_or_null("HealStation")
		var hsd: Dictionary = {}
		if hs != null and hs.has_method(&"get_snapshot"):
			hsd = hs.call(&"get_snapshot")
		arr.append([str(s.get("stop_id")), str(s.get("state")), float(s.get("capture_progress")), _extra_of(s), hsd])
	return arr


@rpc("any_peer", "call_remote", "reliable")
func request_snapshot() -> void:
	if not _is_host():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	rpc_id(sender, &"_apply_snapshot", build_snapshot(), elapsed)


@rpc("authority", "call_remote", "reliable")
func _apply_snapshot(arr: Array, host_elapsed: float) -> void:
	apply_snapshot(arr, host_elapsed)


func apply_snapshot(arr: Array, host_elapsed: float) -> void:
	_snapshot_done = true
	elapsed = host_elapsed
	for e: Variant in arr:
		if not (e is Array) or (e as Array).size() < 4:
			continue
		var stop: Node = get_stop(str(e[0]))
		if stop == null:
			continue
		_apply_extra(stop, e[3])
		stop.call(&"apply_state", StringName(str(e[1])), float(e[2]), false)
		if (e as Array).size() >= 5 and e[4] is Dictionary:
			var hs: Node = stop.get_node_or_null("HealStation")
			if hs != null and hs.has_method(&"apply_snapshot"):
				hs.call(&"apply_snapshot", e[4])


## Called by RestStop.apply_state on every peer.
func _on_stop_state_applied(stop: Node, _old: StringName, new_state: StringName) -> void:
	var sid: StringName = StringName(str(stop.get("stop_id")))
	stop_state_changed.emit(sid, new_state)
	if not RestStopGeo.bisect("noemit"):
		RestStopGeo.emit_bus(self, &"rest_stop_state_changed", [sid, new_state])


## Host: a stop was captured (payout=false for 3 s recaptures).
func _on_stop_captured(stop: Node, payout: bool) -> void:
	var sid: StringName = StringName(str(stop.get("stop_id")))
	stop_captured.emit(sid)
	var hd: Node = get_node_or_null("HungerDirector")
	if hd != null and hd.has_method(&"reset_hunger"):
		hd.call(&"reset_hunger", sid)
	if payout:
		host_team_payout(CAPTURE_PAYOUT, &"rest_stop_captured", sid)


# ------------------------------------------------------------------------------------------------
# Economy helpers (ShopService is the BB authority; fallbacks keep tests/standalone working)
# ------------------------------------------------------------------------------------------------
func host_spend(peer_id: int, amount: int, reason: String = "") -> bool:
	if not _is_host():
		return false
	if amount <= 0:
		return true
	var shop: Node = get_node_or_null("ShopService")
	if shop != null and shop.has_method(&"host_spend"):
		return bool(shop.call(&"host_spend", peer_id, amount, reason))
	var m: Node = get_node_or_null("/root/Match")
	if m != null and m.has_method(&"try_spend_bb"):
		return bool(m.call(&"try_spend_bb", peer_id, amount, StringName(reason)))
	var p: Node = get_player_node(peer_id)
	if p == null or RestStopGeo.get_bb(p) < amount:
		return false
	RestStopGeo.add_bb(p, -amount)
	return true


func host_grant(peer_id: int, amount: int, reason: String = "") -> void:
	if not _is_host() or amount == 0:
		return
	var shop: Node = get_node_or_null("ShopService")
	if shop != null and shop.has_method(&"host_grant"):
		shop.call(&"host_grant", peer_id, amount, reason)
		return
	var p: Node = get_player_node(peer_id)
	if p != null:
		RestStopGeo.add_bb(p, amount)


## True when the Match autoload owns rest-stop payouts/announcer lines (match_to_reststops_sectors_raids.md:
## Match pays capture on stop_state_changed capturing→open and raid-defended on raid_ended).
func match_handles_economy() -> bool:
	var m: Node = get_node_or_null("/root/Match")
	return m != null and m.has_method(&"team_payout")


## Team reward (300 capture / 200 raid defended). Only paid by us when no Match economy exists
## (standalone / tests); otherwise just the signal fires.
func host_team_payout(amount: int, reason: StringName, stop_id: StringName = &"") -> void:
	if not _is_host():
		return
	team_payout.emit(reason, amount)
	var m: Node = get_node_or_null("/root/Match")
	if m != null and m.has_method(&"on_rest_stop_payout"):
		if bool(m.call(&"on_rest_stop_payout", reason, amount, stop_id)):
			return
	if not pay_team_rewards or match_handles_economy():
		return
	for p: Node in RestStopGeo.players(self):
		host_grant(RestStopGeo.peer_of(p), amount, str(reason))


# ------------------------------------------------------------------------------------------------
# Announcements
# ------------------------------------------------------------------------------------------------
const MATCH_OWNED_LINES: Array = [&"reststop_captured", &"reststop_raid_defended"]


func host_announce(line_id: StringName, text: String) -> void:
	var m: Node = get_node_or_null("/root/Match")
	if m != null and m.has_method(&"announce") and m.has_method(&"team_payout"):
		if line_id in MATCH_OWNED_LINES:
			return   # Match announces captures / defended raids itself (announce_event)
		m.call(&"announce", line_id, text)   # Match emits EventBus.announcer_line + relays to clients
		return
	_local_announce(str(line_id), text)
	if _net_ok():
		rpc(&"_client_announce", str(line_id), text)


@rpc("authority", "call_remote", "reliable")
func _client_announce(line_id: String, text: String) -> void:
	_local_announce(line_id, text)


func _local_announce(line_id: String, text: String) -> void:
	# AudioDirector.announce(pool_id, tags) -> String voices a pool line and emits EventBus.announcer_line itself;
	# only emit our own subtitle when it had nothing for this id.
	var spoken: String = ""
	var ad: Node = RestStopGeo.audio(self)
	if ad != null and ad.has_method(&"announce"):
		spoken = str(ad.call(&"announce", StringName(line_id), {"text": text, "source": "reststops"}))
	if spoken.is_empty():
		RestStopGeo.emit_bus(self, &"announcer_line", [StringName(line_id), text])
	print("[RestStops] ANNOUNCE ", line_id, ": ", text)


# ------------------------------------------------------------------------------------------------
# Interactions (client → host → client)
# ------------------------------------------------------------------------------------------------
func client_request_interact(stop_id: Variant, kind: Variant) -> void:
	if _is_host():
		var stop: Node = get_stop(stop_id)
		if stop != null:
			var res: Dictionary = stop.call(&"host_handle_interact", StringName(str(kind)), local_peer_id())
			stop.call(&"on_result", StringName(str(kind)), res)
		return
	if _net_ok():
		rpc_id(1, &"request_interact", str(stop_id), str(kind))


@rpc("any_peer", "call_remote", "reliable")
func request_interact(sid: String, kind: String) -> void:
	if not _is_host():
		return
	var peer: int = multiplayer.get_remote_sender_id()
	var stop: Node = get_stop(sid)
	if stop == null:
		return
	var res: Variant = stop.call(&"host_handle_interact", StringName(kind), peer)
	host_send_result(peer, StringName(sid), StringName(kind), res if res is Dictionary else {})


func host_send_result(peer: int, stop_id: Variant, kind: Variant, res: Dictionary) -> void:
	if peer == local_peer_id() or not _net_ok():
		var stop: Node = get_stop(stop_id)
		if stop != null:
			stop.call(&"on_result", StringName(str(kind)), res)
		return
	rpc_id(peer, &"_client_result", str(stop_id), str(kind), res)


@rpc("authority", "call_remote", "reliable")
func _client_result(sid: String, kind: String, res: Dictionary) -> void:
	var stop: Node = get_stop(sid)
	if stop != null:
		stop.call(&"on_result", StringName(kind), res)


func host_send_open_ui(peer: int, stop_id: Variant, kind: Variant) -> void:
	if peer == local_peer_id() or not _net_ok():
		_client_open_ui(str(stop_id), str(kind))
		return
	rpc_id(peer, &"_client_open_ui", str(stop_id), str(kind))


@rpc("authority", "call_remote", "reliable")
func _client_open_ui(sid: String, kind: String) -> void:
	var stop: Node = get_stop(sid)
	if stop != null:
		stop.call(&"local_open_ui", StringName(kind), RestStopGeo.local_player(self))


# ------------------------------------------------------------------------------------------------
# Pizza slices relay (HealStation 'slices' style)
# ------------------------------------------------------------------------------------------------
func broadcast_slice(stop_id: Variant, id: int, pos: Vector3, add: bool) -> void:
	if _net_ok() and _is_host():
		rpc(&"_client_slice", str(stop_id), id, pos, add)


@rpc("authority", "call_remote", "reliable")
func _client_slice(sid: String, id: int, pos: Vector3, add: bool) -> void:
	var stop: Node = get_stop(sid)
	if stop == null:
		return
	var hs: Node = stop.get_node_or_null("HealStation")
	if hs == null:
		return
	if add and hs.has_method(&"client_add_slice"):
		hs.call(&"client_add_slice", id, pos)
	elif not add and hs.has_method(&"client_remove_slice"):
		hs.call(&"client_remove_slice", id)


# ------------------------------------------------------------------------------------------------
# Travel + respawn
# ------------------------------------------------------------------------------------------------
func client_request_travel(from_stop: Variant, to_stop: Variant) -> void:
	var bus: Node = get_node_or_null("CityBus")
	if bus != null and bus.has_method(&"request_travel"):
		bus.call(&"request_travel", from_stop, to_stop)


## Host: respawn a DEAD teammate at a captured stop for 750 BB (payer must be alive and within 25 m).
## Economy routes respawn_teammate purchases here. -> {ok, text, reason[, target]}
func host_respawn_teammate(payer: int, target: int, stop_id: Variant, charge: bool = true) -> Dictionary:
	if not _is_host():
		return {"ok": false, "text": "Host only.", "reason": "invalid"}
	var stop: Node = get_stop(stop_id)
	if stop == null or not (stop.has_method(&"is_captured") and bool(stop.call(&"is_captured"))):
		return {"ok": false, "text": "Liberate this stop first.", "reason": "closed"}
	var payer_node: Node = get_player_node(payer)
	if payer_node == null:
		return {"ok": false, "text": "Who's paying?", "reason": "invalid"}
	if not RestStopGeo.is_alive(payer_node):
		return {"ok": false, "text": "You're in no state to pay.", "reason": "dead"}
	if payer_node is Node3D and (stop as Node3D).global_position.distance_to((payer_node as Node3D).global_position) > RESPAWN_PAYER_RADIUS:
		return {"ok": false, "text": "Come to the counter to pay.", "reason": "too_far"}
	var xf: Transform3D = stop.call(&"get_respawn_transform")
	return host_respawn_at(payer, target, xf, RESPAWN_COST if charge else 0)


## Host: generic paid respawn (also used by Blue-Light callboxes).
func host_respawn_at(payer: int, target: int, xf: Transform3D, cost: int) -> Dictionary:
	var t: Node = get_player_node(target)
	if t == null:
		return {"ok": false, "text": "Can't find them.", "reason": "invalid"}
	if not RestStopGeo.is_dead(t):
		return {"ok": false, "text": "They're not dead. Yet.", "reason": "invalid"}
	if cost > 0 and not host_spend(payer, cost, "respawn_teammate"):
		return {"ok": false, "text": "Respawn costs %d BB." % cost, "reason": "insufficient_funds"}
	respawn_player(t, xf)
	var nm: String = str(t.get("display_name")) if "display_name" in t else "Teammate"
	return {"ok": true, "text": "%s is back. Tell them to say thanks." % nm, "target": target}


static func respawn_player(p: Node, xf: Transform3D) -> void:
	if p.has_method(&"respawn_at"):
		p.call(&"respawn_at", xf)
		return
	if p is Node3D:
		(p as Node3D).global_transform = xf
	if p.has_method(&"revive"):
		p.call(&"revive")
	if "life_state" in p:
		p.set("life_state", 0)
	if "hp" in p and "max_hp" in p:
		p.set("hp", p.get("max_hp"))


# ------------------------------------------------------------------------------------------------
# Net helpers
# ------------------------------------------------------------------------------------------------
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


# ------------------------------------------------------------------------------------------------
# Patio keep-out (reststops_to_world_patio_keepout.md) — static, data-only, safe to call before mount.
# ------------------------------------------------------------------------------------------------
const KEEPOUT_HALF_WIDTH: float = 11.0
const KEEPOUT_Z_MIN: float = -1.0
const KEEPOUT_Z_MAX: float = 15.0
const KEEPOUT_BUS_HALF: Vector2 = Vector2(4.0, 3.0)   # (along curb, across) around a road-snapped bus shelter
## Sign sight-line cone: local |x|<=6 m, z 0..30 m in front of the main sign / menu board. Covers street lamps,
## banner poles and trees on the street in front of the storefront (Chick-fil-A's lamp is the worst case).
const SIGN_KEEPOUT_HALF_WIDTH: float = 6.0
const SIGN_KEEPOUT_Z_MAX: float = 30.0


## Keep-out quads (world XZ) for every rest stop in data/reststops/stops.json: storefront patio
## (local x ±11 m, z −1..15 m off the entrance along facing_deg) plus, when the bus stop snaps to a road,
## a small quad around the shelter, plus the sign sight-line quad (local x ±6 m, z 0..30 m).
## Returns [{id:String, kind:"patio"|"sign"|"bus", polygon:PackedVector2Array}].
static func get_keepout_rects(include_bus: bool = true) -> Array:
	var out: Array = []
	if not FileAccess.file_exists("res://data/reststops/stops.json"):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/reststops/stops.json"))
	var arr: Variant = (parsed as Dictionary).get("stops", []) if parsed is Dictionary else parsed
	if not (arr is Array):
		return out
	for d: Variant in arr:
		if not (d is Dictionary):
			continue
		var ent: Variant = (d as Dictionary).get("entrance_xz", null)
		if not (ent is Array) or (ent as Array).size() < 2:
			continue
		var o := Vector2(float(ent[0]), float(ent[1]))
		var n: Vector2 = RestStopGeo.facing_deg_to_normal(float((d as Dictionary).get("facing_deg", 0.0)))
		var lat := Vector2(-n.y, n.x)
		var poly := PackedVector2Array([
			o + lat * -KEEPOUT_HALF_WIDTH + n * KEEPOUT_Z_MIN, o + lat * KEEPOUT_HALF_WIDTH + n * KEEPOUT_Z_MIN,
			o + lat * KEEPOUT_HALF_WIDTH + n * KEEPOUT_Z_MAX, o + lat * -KEEPOUT_HALF_WIDTH + n * KEEPOUT_Z_MAX])
		var sid: String = str((d as Dictionary).get("id", ""))
		out.append({"id": sid, "kind": "patio", "polygon": poly})
		out.append({"id": sid, "kind": "sign", "polygon": PackedVector2Array([
			o - lat * SIGN_KEEPOUT_HALF_WIDTH, o + lat * SIGN_KEEPOUT_HALF_WIDTH,
			o + lat * SIGN_KEEPOUT_HALF_WIDTH + n * SIGN_KEEPOUT_Z_MAX, o - lat * SIGN_KEEPOUT_HALF_WIDTH + n * SIGN_KEEPOUT_Z_MAX])})
		if include_bus:
			var bus: Dictionary = RestStopGeo.snap_bus(o, n, Vector2(7.0, 12.0))
			if bool(bus.get("on_road", false)):
				var bp: Vector2 = bus["pos"]
				var tr: Vector2 = bus["toward_road"]
				var along := Vector2(-tr.y, tr.x)
				var bpoly := PackedVector2Array([
					bp - along * KEEPOUT_BUS_HALF.x - tr * KEEPOUT_BUS_HALF.y, bp + along * KEEPOUT_BUS_HALF.x - tr * KEEPOUT_BUS_HALF.y,
					bp + along * KEEPOUT_BUS_HALF.x + tr * KEEPOUT_BUS_HALF.y, bp - along * KEEPOUT_BUS_HALF.x + tr * KEEPOUT_BUS_HALF.y])
				out.append({"id": sid, "kind": "bus", "polygon": bpoly})
	return out


## Convenience: true if world xz lies inside any keep-out quad from get_keepout_rects() (pass a cached list).
static func is_in_keepout(xz: Vector2, rects: Array) -> bool:
	for r: Variant in rects:
		if r is Dictionary and Geometry2D.is_point_in_polygon(xz, (r as Dictionary).get("polygon", PackedVector2Array())):
			return true
	return false
