extends "res://gameplay/match/objectives/ObjectiveBase.gd"
## "Stop the Train": escort the Boilermaker Special down State St (type &"escort_train").
## params.path = Array of Vector3 (SectorDefs S3 escort_path, ~350-550 m). Anchor = path start.
## The train advances at 3.4 m/s while >=1 alive player is within 14 m and the robots near it
## (>=4 within 8 m) don't outnumber the escorts. At hp 0 it stalls until a player holds interact
## for 3 s at the cab (repairs to 50%). It never fails outright. Net state: distance, hp, stalled.

const BoilermakerSpecial := preload("res://gameplay/match/BoilermakerSpecial.gd")
const Scaling := preload("res://gameplay/match/Scaling.gd")

const TRAIN_SPEED: float = 3.4                  ## ~460 m path -> ~135 s pure rolling, ~2.5-3 min with stops
const ESCORT_RADIUS: float = 14.0
const THREAT_RADIUS: float = 8.0
const THREAT_MIN: int = 4
const REPAIR_HOLD_SEC: float = 3.0
const REPAIR_FRAC: float = 0.5
const REPAIR_RADIUS: float = 3.5
const REPAIR_DECAY: float = 0.5                 ## repair progress lost per second when nobody holds
const WAVE_PRESSURE: float = 1.3
const FOCUS_AHEAD_M: float = 40.0
const AMBUSH_AHEAD_M: float = 55.0
const AMBUSH_FIRST_SEC: float = 12.0
const AMBUSH_INTERVAL_SEC: float = 35.0
const BLOCK_LINE_COOLDOWN: float = 45.0
const TRAIN_MAX_HP: float = 1500.0
const DEFAULT_PATH_LEN: float = 420.0
const AMBUSH_TAG: StringName = &"escort_ambush"

var train: BoilermakerSpecial = null
var stalled: bool = false
var repair_progress: float = 0.0                ## 0..REPAIR_HOLD_SEC
var move_state: StringName = &"waiting"         ## moving|waiting|blocked|stalled|done
var escorts_near: int = 0
var enemies_near: int = 0
var ambushes_sent: int = 0

var _holders: Dictionary = {}                    ## peer_id -> true while holding interact
var _ambush_timer: float = AMBUSH_FIRST_SEC
var _block_line_cd: float = 0.0
var _announced_start: bool = false


func _build_visuals() -> void:
	train = BoilermakerSpecial.new()
	train.max_hp = TRAIN_MAX_HP
	train.hp = TRAIN_MAX_HP
	add_child(train)
	train.set_path(_resolve_path(), world)
	train.set_distance(0.0)
	if train.has_signal(&"stalled_out"):
		train.connect(&"stalled_out", _on_train_stalled)


func _resolve_path() -> Array:
	var out: Array = []
	var raw: Variant = params.get("path", params.get("escort_path", []))
	if raw is Array or raw is PackedVector3Array:
		for p: Variant in raw:
			var v: Variant = BoilermakerSpecial._to_v3(p)
			if v is Vector3:
				out.append(v)
	if out.size() < 2:
		# Fallback: a straight run starting at the anchor heading east (State St runs E-W).
		out = [anchor, anchor + Vector3(DEFAULT_PATH_LEN, 0.0, 0.0)]
	return out


func get_train() -> Node3D:
	return train


func get_path_length() -> float:
	return train.get_length() if train != null else 0.0


func get_distance() -> float:
	return train.distance_along if train != null else 0.0


# ---- host logic ---------------------------------------------------------------------------
func _on_activated() -> void:
	if is_host() and not _announced_start:
		_announced_start = true
		announce(&"train_escort_start", "The Boilermaker Special is rolling down State St. Keep it moving.")


func _host_tick(delta: float, players: Array) -> void:
	if train == null:
		return
	_block_line_cd = maxf(0.0, _block_line_cd - delta)
	var cpos: Vector3 = train.get_center()
	escorts_near = players_within(players, cpos, ESCORT_RADIUS).size()
	enemies_near = _count_enemies_near(cpos, THREAT_RADIUS)

	if stalled or train.hp <= 0.0:
		stalled = true
		_tick_repair(delta, players)
		train.speed = 0.0
		_set_move_state(&"stalled")
	else:
		var blocked: bool = enemies_near >= THREAT_MIN and enemies_near > escorts_near
		if escorts_near <= 0:
			train.speed = 0.0
			_set_move_state(&"waiting")
		elif blocked:
			train.speed = 0.0
			_set_move_state(&"blocked")
			if _block_line_cd <= 0.0:
				_block_line_cd = BLOCK_LINE_COOLDOWN
				announce(&"announcer_10", "Train crossing alert. Even we have to wait.")
		else:
			train.speed = TRAIN_SPEED
			train.advance(TRAIN_SPEED * delta)
			_set_move_state(&"moving")
			_tick_ambush(delta, players)

	var len_m: float = train.get_length()
	set_progress(1.0 if len_m <= 0.01 else train.distance_along / len_m)


func _set_move_state(s: StringName) -> void:
	move_state = s
	if train != null:
		train.set_state(s)


func _tick_repair(delta: float, players: Array) -> void:
	var cab: Vector3 = train.get_cab_position()
	var repairing: bool = false
	for peer: Variant in _holders.keys():
		if not bool(_holders[peer]):
			_holders.erase(peer)
			continue
		var pn: Node = _player_by_peer(players, int(peer))
		if pn == null or not is_instance_valid(pn):
			# Missing player (left / not spawned): never counts as repairing.
			_holders.erase(peer)
			continue
		if MatchUtil.is_alive(pn) and MatchUtil.pos_of(pn).distance_to(cab) <= REPAIR_RADIUS + 2.5:
			repairing = true
			break
	if repairing:
		repair_progress += delta
		if repair_progress >= REPAIR_HOLD_SEC:
			_finish_repair()
	else:
		repair_progress = maxf(0.0, repair_progress - REPAIR_DECAY * delta)


func _finish_repair() -> void:
	repair_progress = 0.0
	stalled = false
	_holders.clear()
	train.repair_to(REPAIR_FRAC)
	_set_move_state(&"waiting")
	announce(&"train_repaired", "The Special is back on its wheels. Boiler pressure nominal. Ish.")


func _on_train_stalled() -> void:
	if not is_host() or not is_active():
		return
	stalled = true
	repair_progress = 0.0
	_set_move_state(&"stalled")
	announce(&"train_stalled", "The Boilermaker Special has stalled. Somebody fix it. Hold E at the cab.")


func _tick_ambush(delta: float, players: Array) -> void:
	_ambush_timer -= delta
	if _ambush_timer > 0.0:
		return
	_ambush_timer = AMBUSH_INTERVAL_SEC
	var wd: Object = get_wave_director()
	if wd == null or not wd.has_method(&"spawn_squad"):
		return
	var n: int = maxi(1, players.size())
	var budget: float = Scaling.get_value(&"spawn_budget", n)
	var comp: Dictionary = {
		&"scooter": maxi(1, int(round(2.0 * budget))),
		&"delivery_bot": int(round(1.0 * budget)),
	}
	if train.get_progress() > 0.4:
		comp[&"detour_dozer"] = 1                   # "ROAD CLOSED. ROAD CLOSED FOREVER."
	if train.get_progress() > 0.65:
		comp[&"boiler_hound"] = maxi(1, int(round(0.5 * budget)))
	var ahead: Vector3 = train.sample_position_ext(train.distance_along + AMBUSH_AHEAD_M)
	wd.call(&"spawn_squad", comp, ahead, {
		"min_dist": 0.0, "max_dist": 14.0, "tag": AMBUSH_TAG,
		"target_pos": train.get_center(), "visible_ok": true,
	})
	ambushes_sent += 1


func _count_enemies_near(center: Vector3, radius: float) -> int:
	if not is_inside_tree():
		return 0
	var r2: float = radius * radius
	var c: int = 0
	for e: Node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(e) or not (e is Node3D):
			continue
		var dead: Variant = e.get("is_dead")
		if dead is bool and bool(dead):
			continue
		if e.has_method(&"is_alive") and not bool(e.call(&"is_alive")):
			continue
		if (e as Node3D).global_position.distance_squared_to(center) <= r2:
			c += 1
	return c


func _player_by_peer(players: Array, peer: int) -> Node:
	for p: Node in players:
		if p != null and is_instance_valid(p) and MatchUtil.peer_of(p) == peer:
			return p
	return null


# ---- interaction --------------------------------------------------------------------------
func get_interact_points() -> Array:
	if train == null or not stalled:
		return []
	return [{
		"sub_id": 0, "pos": train.get_cab_position(), "radius": REPAIR_RADIUS,
		"prompt": "Repair the Boilermaker Special", "hold": true,
	}]


func on_interact_hold(peer_id: int, sub_id: int, holding: bool) -> void:
	if sub_id != 0:
		return
	if holding:
		_holders[peer_id] = true
	else:
		_holders.erase(peer_id)


# ---- director hints -----------------------------------------------------------------------
func on_peer_left(peer_id: int) -> void:
	_holders.erase(peer_id)


func get_wave_pressure() -> float:
	return WAVE_PRESSURE


func get_spawn_focus() -> Vector3:
	if train == null:
		return anchor
	return train.sample_position_ext(train.distance_along + FOCUS_AHEAD_M)


func get_marker_points() -> Array:
	if train == null:
		return [anchor]
	var pts: PackedVector3Array = train.get_path_points()
	var end: Vector3 = pts[pts.size() - 1] if pts.size() > 0 else anchor
	return [train.get_center() + Vector3(0, 4.5, 0), end]


## HUD rule: the part before " (" is the HUD title (<= 24 chars; PveHUD strips a trailing "(...)");
## details go in the parentheses / get_hud_detail().
func get_hud_title() -> String:
	return "Train stalled!" if stalled else "Escort the Special"


func get_hud_detail() -> String:
	if stalled:
		var t: String = "hold E at the cab to repair"
		if repair_progress > 0.0:
			t += ", %d%%" % int(round(100.0 * repair_progress / REPAIR_HOLD_SEC))
		return t
	var t2: String = "%d%%" % int(floor(progress * 100.0))
	if obj_state == ObjState.ACTIVE:
		match move_state:
			&"waiting":
				t2 += ", stay close to it"
			&"blocked":
				t2 += ", clear the tracks!"
	return t2


func get_display_text() -> String:
	return "%s (%s)" % [get_hud_title(), get_hud_detail()]


# ---- lifecycle ----------------------------------------------------------------------------
func _on_completed() -> void:
	stalled = false
	_holders.clear()
	if train != null:
		train.speed = 0.0
		train.set_distance(train.get_length())
		train.set_state(&"done")
	move_state = &"done"
	if is_host():
		announce(&"train_escort_done", "The Boilermaker Special made it. State Street is ours. For now.")


func _on_reset() -> void:
	stalled = false
	repair_progress = 0.0
	_holders.clear()
	_ambush_timer = AMBUSH_FIRST_SEC
	if train != null:
		train.hp = train.max_hp
		train.speed = 0.0
		train.set_distance(0.0)
		train.set_state(&"waiting")
	move_state = &"waiting"


func _on_cleanup() -> void:
	_holders.clear()
	var wd: Object = get_wave_director()
	if wd != null and wd.has_method(&"despawn_tag"):
		wd.call(&"despawn_tag", AMBUSH_TAG)


func _get_extra_net_state() -> Dictionary:
	var d: Dictionary = {
		"td": train.distance_along if train != null else 0.0,
		"thp": train.hp if train != null else 0.0,
		"stl": stalled,
		"rp": repair_progress,
		"ms": String(move_state),
	}
	return d


func _apply_extra_net_state(d: Dictionary) -> void:
	stalled = bool(d.get("stl", stalled))
	repair_progress = float(d.get("rp", repair_progress))
	move_state = StringName(String(d.get("ms", String(move_state))))
	if train != null:
		train.apply_net_state({
			"d": float(d.get("td", train.distance_along)),
			"hp": float(d.get("thp", train.hp)),
			"st": String(move_state),
			"v": TRAIN_SPEED if move_state == &"moving" else 0.0,
		})
