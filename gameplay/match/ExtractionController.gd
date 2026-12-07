extends Node
## Extraction on the Boilermaker Special after the final boss (no class_name; preload this file).
## setup(world, match_node, hub_pos); start(); host_tick(delta, players)
## signal extraction_complete(boarded_peers:Array)
## Flow: ARRIVING (the Special drives ~120 m along the service road west of the Bell Tower into the
## plaza over 15 s while Hail Purdue plays) -> BOARDING (6 m zone at the cab; completes when every
## alive player is aboard, or 75 s after arrival with >=1 aboard; with 0 aboard it extends 45 s and
## then completes anyway) -> DEPARTING (the train pulls away) -> DONE.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")
const BoilermakerSpecial := preload("res://gameplay/match/BoilermakerSpecial.gd")
const SECTOR_DEFS_PATH: String = "res://gameplay/match/SectorDefs.gd"

signal extraction_complete(boarded_peers: Array)
signal train_arrived()

enum XState { IDLE, ARRIVING, BOARDING, DEPARTING, DONE }

const DEFAULT_HUB := Vector3(0.0, 0.0, 10.0)
const ARRIVE_SEC: float = 15.0
const BOARD_RADIUS: float = 6.0
const BOARD_TIMEOUT_SEC: float = 75.0
const BOARD_EXTENSION_SEC: float = 45.0
const DEPART_SEC: float = 10.0
const DEPART_RUN_M: float = 70.0
## Real OSM service road west/north-west of the Bell Tower (world/osm/purdue_osm_1to1.json roads),
## relative to the default hub (0,0,10). The last point leaves the road onto the plaza.
const ROAD_APPROACH_XZ: Array = [
	Vector2(-89.5, -4.0), Vector2(-67.0, -24.0), Vector2(-41.0, -47.0), Vector2(-34.0, -52.0),
	Vector2(-28.0, -47.0), Vector2(-24.0, -39.0), Vector2(-23.0, -29.0), Vector2(-25.0, -25.0),
	Vector2(-19.0, -16.0), Vector2(-14.0, -8.0),
]

var world: Node = null
var match_node: Node = null
var hub_pos: Vector3 = DEFAULT_HUB
var train: BoilermakerSpecial = null
var xstate: int = XState.IDLE
var timer: float = 0.0                       ## seconds in the current state
var board_deadline: float = BOARD_TIMEOUT_SEC
var boarded: Dictionary = {}                 ## peer_id -> true (sticky once aboard)
var alive_total: int = 0
var approach_len: float = 0.0
var completed_peers: Array = []
var respawned_peers: Array = []
var music_used: StringName = &""             ## which AudioDirector id start() managed to request


func setup(p_world: Node, p_match: Node, p_hub: Vector3 = Vector3.ZERO) -> void:
	world = p_world
	match_node = p_match
	hub_pos = p_hub if p_hub != Vector3.ZERO else _resolve_hub()
	name = "Extraction"
	_build_train()


func _resolve_hub() -> Vector3:
	var c: Dictionary = _sector_def_consts()
	var h: Variant = c.get("HUB", null)
	if h is Vector3:
		return h
	if h is Dictionary and (h as Dictionary).get("pos") is Vector3:
		return (h as Dictionary)["pos"]
	return DEFAULT_HUB


func _sector_def_consts() -> Dictionary:
	if not ResourceLoader.exists(SECTOR_DEFS_PATH):
		return {}
	var scr: Variant = load(SECTOR_DEFS_PATH)
	if scr is Script:
		return (scr as Script).get_script_constant_map()
	return {}


## Approach (+ a straight departure run) as one path; arrival distance = approach_len.
func build_path() -> Array:
	var pts: Array = []
	var c: Dictionary = _sector_def_consts()
	var custom: Variant = c.get("EXTRACT_PATH", null)
	if custom is Array and (custom as Array).size() >= 2:
		for p: Variant in custom:
			var v: Variant = BoilermakerSpecial._to_v3(p)
			if v is Vector3:
				pts.append(v)
	if pts.size() < 2:
		var off: Vector3 = hub_pos - DEFAULT_HUB
		if Vector2(off.x, off.z).length() <= 40.0:
			for q: Vector2 in ROAD_APPROACH_XZ:
				pts.append(Vector3(q.x + off.x, hub_pos.y, q.y + off.z))
		else:
			var end: Vector3 = hub_pos + Vector3(-14.0, 0.0, -18.0)
			pts = [end + Vector3(-120.0, 0.0, 0.0), end]
	var len_m: float = 0.0
	for i in range(1, pts.size()):
		len_m += Vector2(pts[i].x, pts[i].z).distance_to(Vector2(pts[i - 1].x, pts[i - 1].z))
	var last: Vector3 = pts[pts.size() - 1]
	var dir: Vector3 = last - pts[pts.size() - 2]
	dir.y = 0.0
	dir = dir.normalized()
	pts.append(last + dir * DEPART_RUN_M)
	return pts


func _build_train() -> void:
	if train != null:
		return
	train = BoilermakerSpecial.new()
	train.invulnerable = true
	add_child(train)
	var pts: Array = build_path()
	# approach length = the snapped length of the path without the appended departure run
	train.set_path(pts.slice(0, pts.size() - 1), world)
	approach_len = train.get_length()
	train.set_path(pts, world)
	train.set_distance(0.0)
	train.visible = false

func is_host() -> bool:
	return MatchUtil.is_server_now()


func get_zone_center() -> Vector3:
	if train == null:
		return hub_pos
	return train.sample_transform(approach_len) * BoilermakerSpecial.CAB_LOCAL


# ---- flow ---------------------------------------------------------------------------------
func start() -> void:
	if xstate != XState.IDLE:
		return
	_set_xstate(XState.ARRIVING)
	if not is_host():
		return
	MatchUtil.emit_bus(&"extraction_started", [])
	# "Hail Purdue": hail_purdue_real (to be registered by Audio; see
	# docs/pve/requests/match_to_audio_train_sfx.md), else the boss music state as a stand-in.
	music_used = BoilermakerSpecial.audio_request_music([&"hail_purdue_real", &"hail_purdue", &"boss"])
	var wd: Object = _wd()
	if wd != null:
		if wd.has_method(&"set_intensity"):
			wd.call(&"set_intensity", &"extract")
		if wd.has_method(&"set_focus"):
			wd.call(&"set_focus", get_zone_center(), 60.0)
	announce(&"extract_inbound", "Attention: an unauthorized locomotive is approaching the Bell Tower. Hail Purdue is not an approved song.")
	_respawn_dead(_players())


func _respawn_dead(players: Array) -> void:
	var zone: Vector3 = get_zone_center()
	var i: int = 0
	for p: Node in players:
		if p == null or not is_instance_valid(p):
			continue
		if MatchUtil.life_of(p) != 2:
			continue
		if not p.has_method(&"respawn_at"):
			continue
		var a: float = TAU * float(i) / 5.0
		var pos: Vector3 = zone + Vector3(cos(a) * 2.5, 0.0, sin(a) * 2.5)
		pos = MatchUtil.snap_to_ground(world, pos, 0.1)
		p.call(&"respawn_at", Transform3D(Basis(), pos))
		respawned_peers.append(MatchUtil.peer_of(p))
		i += 1


func host_tick(delta: float, players: Array) -> void:
	if xstate == XState.IDLE or xstate == XState.DONE:
		return
	timer += delta
	match xstate:
		XState.ARRIVING:
			var f: float = clampf(timer / ARRIVE_SEC, 0.0, 1.0)
			var ease_out: float = 1.0 - (1.0 - f) * (1.0 - f)
			train.speed = (approach_len / ARRIVE_SEC) * 2.0 * (1.0 - f)
			train.set_distance(approach_len * ease_out)
			if f >= 1.0:
				train.speed = 0.0
				_set_xstate(XState.BOARDING)
				announce(&"extract_boarding", "All aboard the Boilermaker Special! Next stop: anywhere but here.")
				train_arrived.emit()
		XState.BOARDING:
			_tick_boarding(players)
		XState.DEPARTING:
			var g: float = clampf(timer / DEPART_SEC, 0.0, 1.0)
			train.speed = (DEPART_RUN_M / DEPART_SEC) * 2.0 * g
			train.set_distance(approach_len + DEPART_RUN_M * g * g)
			if g >= 1.0:
				train.speed = 0.0
				_set_xstate(XState.DONE)


func _tick_boarding(players: Array) -> void:
	var zone: Vector3 = get_zone_center()
	var r2: float = BOARD_RADIUS * BOARD_RADIUS
	alive_total = 0
	var all_alive_boarded: bool = true
	var seen: Dictionary = {}
	for p: Node in players:
		if p == null or not is_instance_valid(p):
			continue
		var peer: int = MatchUtil.peer_of(p)
		seen[peer] = true
		var alive: bool = MatchUtil.is_alive(p)
		if alive:
			alive_total += 1
			var pp: Vector3 = MatchUtil.pos_of(p)
			# planar + generous vertical tolerance (players may stand on the cab steps)
			if Vector2(pp.x - zone.x, pp.z - zone.z).length_squared() <= r2 and absf(pp.y - zone.y) <= 4.0:
				boarded[peer] = true
		if alive and not boarded.has(peer):
			all_alive_boarded = false
	# Peers that left the session no longer count as aboard (belt-and-braces for on_peer_left).
	for bp: Variant in boarded.keys():
		if not seen.has(bp):
			boarded.erase(bp)
	var n_boarded: int = boarded.size()
	if n_boarded >= 1 and all_alive_boarded:
		_complete()
		return
	if timer >= board_deadline:
		if n_boarded >= 1:
			_complete()
		elif board_deadline < BOARD_TIMEOUT_SEC + BOARD_EXTENSION_SEC - 0.001:
			board_deadline = BOARD_TIMEOUT_SEC + BOARD_EXTENSION_SEC
			announce(&"extract_last_call", "Last call for the Boilermaker Special. It will leave without you. It has before.")
		else:
			_complete()


func _complete() -> void:
	var peers: Array = boarded.keys()
	peers.sort()
	completed_peers = peers
	_set_xstate(XState.DEPARTING)
	MatchUtil.emit_bus(&"train_departed", [])
	extraction_complete.emit(peers)


func _set_xstate(s: int) -> void:
	xstate = s
	timer = 0.0
	if train == null:
		return
	train.visible = s != XState.IDLE
	match s:
		XState.ARRIVING:
			train.set_state(&"arriving")
		XState.BOARDING:
			train.set_state(&"boarding")
		XState.DEPARTING:
			train.set_state(&"departing")
		XState.DONE:
			train.set_state(&"done")


func is_complete() -> bool:
	return xstate == XState.DEPARTING or xstate == XState.DONE


## A peer disconnected: they are no longer aboard. Completion re-evaluates on the next host_tick
## against the remaining alive players.
func on_peer_left(peer_id: int) -> void:
	boarded.erase(peer_id)


# ---- presentation / net -------------------------------------------------------------------
## HUD rule: the part before " (" is the HUD title (<= 24 chars; PveHUD strips a trailing "(...)");
## details go in the parentheses / get_hud_detail() / the world label.
func get_hud_title() -> String:
	match xstate:
		XState.ARRIVING:
			return "Train inbound"
		XState.BOARDING:
			return "Board the train"
		XState.DEPARTING, XState.DONE:
			return "All aboard!"
	return ""


func get_hud_detail() -> String:
	match xstate:
		XState.ARRIVING:
			return "Boilermaker Special, %d s" % int(ceil(maxf(0.0, ARRIVE_SEC - timer)))
		XState.BOARDING:
			var left: int = int(ceil(maxf(0.0, board_deadline - timer)))
			var t: String = "%d/%d aboard, %d s" % [boarded.size(), maxi(alive_total, boarded.size()), left]
			if board_deadline > BOARD_TIMEOUT_SEC:
				t = "last call! " + t
			return t
		XState.DEPARTING, XState.DONE:
			return "next stop: your Transcript"
	return ""


func get_display_text() -> String:
	var title: String = get_hud_title()
	if title == "":
		return ""
	var d: String = get_hud_detail()
	return title if d == "" else "%s (%s)" % [title, d]


func get_marker_points() -> Array:
	return [get_zone_center()]


func get_net_state() -> Dictionary:
	var b: Array = boarded.keys()
	b.sort()
	return {
		"st": xstate, "t": timer, "dl": board_deadline, "b": b, "n": alive_total,
		"tr": train.get_net_state() if train != null else {},
	}


func apply_net_state(d: Dictionary) -> void:
	var ns: int = int(d.get("st", xstate))
	if ns != xstate:
		_set_xstate(ns)
	timer = float(d.get("t", timer))
	board_deadline = float(d.get("dl", board_deadline))
	alive_total = int(d.get("n", alive_total))
	boarded.clear()
	for p: Variant in d.get("b", []):
		boarded[int(p)] = true
	var tr: Variant = d.get("tr", {})
	if train != null and tr is Dictionary and not (tr as Dictionary).is_empty():
		train.apply_net_state(tr)


func announce(line_id: StringName, text: String) -> void:
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"announce"):
		match_node.call(&"announce", line_id, text)
	else:
		MatchUtil.emit_bus(&"announcer_line", [line_id, text])


func _wd() -> Object:
	if match_node == null or not is_instance_valid(match_node):
		return null
	var wd: Variant = match_node.get("wave_director")
	return wd if (wd is Object and is_instance_valid(wd)) else null


func _players() -> Array:
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"get_player_nodes"):
		var v: Variant = match_node.call(&"get_player_nodes")
		if v is Array:
			return v
	if is_inside_tree():
		return MatchUtil.get_players(get_tree())
	return []
