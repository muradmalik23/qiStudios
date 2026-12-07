extends Node
## HungerDirector — World/Systems/RestStops/HungerDirector (CONTRACT §4). Host only.
## Each OPEN stop's hunger fills over 240 s (1–2 players), 210 s (3), 180 s (4–5). At 30 s left the PA warns;
## at full a 45 s raid starts (max 2 concurrent; others wait at full). Match/WaveDirector listens to
## RestStopSystem.raid_started and may end it early via host_end_raid(stop_id, defended). Fallback outcome
## when the timer runs out: defended if any alive player is within 20 m, else lost (stop → occupied,
## recapture = 3 s hack). Defended → stop open, hunger 0, +200 BB team payout.

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")

const RAID_DURATION: float = 45.0
const MAX_CONCURRENT_RAIDS: int = 2
const WARN_LEFT_SEC: float = 30.0
const DEFEND_RADIUS: float = 20.0
const RAID_BUDGETS: Array = [8, 14, 20, 26, 32]

var system: Node = null
var enabled: bool = true
var player_count_override: int = -1    # tests
var ignore_match_gate: bool = false    # tests / sandbox: skip Match.raids_allowed()
var _warned: Dictionary = {}           # stop_id -> true once the 30 s cue played
var _raids: Dictionary = {}            # stop_id -> {left:float, budget:int}
var _sync_acc: float = 0.0


func _ready() -> void:
	if system == null:
		system = get_parent()


func _physics_process(delta: float) -> void:
	if enabled and _is_host():
		_tick_acc += delta
		if _tick_acc >= 0.2:   # #30: 5 Hz is plenty for a 0..1 meter that fills over minutes
			host_tick(_tick_acc)
			_tick_acc = 0.0


var _tick_acc: float = 0.0


func fill_seconds(n_players: int = -1) -> float:
	var n: int = n_players if n_players > 0 else _player_count()
	if n >= 4:
		return 180.0
	if n == 3:
		return 210.0
	return 240.0


func _player_count() -> int:
	if player_count_override > 0:
		return player_count_override
	return maxi(1, RestStopGeo.player_count(self))


func active_raid_count() -> int:
	return _raids.size()


## Match.raids_allowed() gate (match_to_reststops_sectors_raids.md §3); true if Match lacks it.
func raids_allowed() -> bool:
	if ignore_match_gate:
		return true
	var m: Node = get_node_or_null("/root/Match") if is_inside_tree() else null
	if m != null and m.has_method(&"raids_allowed"):
		return bool(m.call(&"raids_allowed"))
	return true


func is_raiding(stop_id: Variant) -> bool:
	return _raids.has(StringName(str(stop_id)))


func get_raid_left(stop_id: Variant) -> float:
	var r: Variant = _raids.get(StringName(str(stop_id)))
	return float((r as Dictionary).get("left", 0.0)) if r is Dictionary else 0.0


func reset_hunger(stop_id: Variant) -> void:
	var sid: StringName = StringName(str(stop_id))
	_warned.erase(sid)
	var s: Node = _stop(sid)
	if s != null and not _raids.has(sid):
		s.set("hunger", 0.0)


func host_tick(delta: float) -> void:
	if system == null:
		return
	var rate: float = 1.0 / fill_seconds()
	var allowed: bool = raids_allowed()
	for s: Node in system.call(&"get_stops"):
		var sid: StringName = StringName(str(s.get("stop_id")))
		var st: StringName = StringName(s.get("state"))
		if _raids.has(sid):
			if st != &"raided":   # something else changed the state (e.g. Match) → drop the raid
				_raids.erase(sid)
				continue
			var r: Dictionary = _raids[sid]
			r["left"] = float(r["left"]) - delta
			s.set("raid_time_left", maxf(0.0, float(r["left"])))
			if float(r["left"]) <= 0.0:
				var defended: bool = not (s.call(&"players_within", DEFEND_RADIUS, true) as Array).is_empty()
				host_end_raid(sid, defended)
			continue
		if st != &"open":
			continue
		var h: float = minf(1.0, float(s.get("hunger")) + rate * delta)
		if not allowed:
			# Match forbids raids right now (intro/boss/extract/first sector/breather): hold below the warning.
			h = minf(h, maxf(0.0, 1.0 - (WARN_LEFT_SEC + 1.0) * rate))
		s.set("hunger", h)
		var left: float = (1.0 - h) / rate
		if left <= WARN_LEFT_SEC and not _warned.has(sid):
			_warned[sid] = true
			_announce(&"reststop_hunger_critical", "%s Hunger critical: raid inbound in 30 seconds." % str(s.get("display_name")))
		if h >= 1.0 and _raids.size() < MAX_CONCURRENT_RAIDS:
			host_start_raid(sid)


func host_start_raid(stop_id: Variant) -> bool:
	if not _is_host() or system == null:
		return false
	var sid: StringName = StringName(str(stop_id))
	var s: Node = _stop(sid)
	if s == null or _raids.has(sid) or _raids.size() >= MAX_CONCURRENT_RAIDS or not raids_allowed():
		return false
	if StringName(s.get("state")) != &"open":
		return false
	var n: int = _player_count()
	var budget: int = int(RAID_BUDGETS[clampi(n - 1, 0, RAID_BUDGETS.size() - 1)])
	_raids[sid] = {"left": RAID_DURATION, "budget": budget}
	s.set("hunger", 1.0)
	s.set("raid_time_left", RAID_DURATION)
	s.call(&"host_set_state", &"raided")
	_announce(&"reststop_raid", "%s is under raid! Defend the counter!" % str(s.get("display_name")))
	var pos: Vector3 = s.call(&"get_safe_center")
	if system.has_signal(&"raid_started"):
		system.emit_signal(&"raid_started", sid, pos, budget)
	return true


## Match/WaveDirector (or the timer fallback) ends a raid.
func host_end_raid(stop_id: Variant, defended: bool) -> void:
	if not _is_host():
		return
	var sid: StringName = StringName(str(stop_id))
	if not _raids.has(sid):
		return
	_raids.erase(sid)
	_warned.erase(sid)
	var s: Node = _stop(sid)
	if s != null:
		s.set("raid_time_left", 0.0)
		if defended:
			s.set("hunger", 0.0)
			_announce(&"reststop_raid_defended", "%s held. Lunch is saved." % str(s.get("display_name")))
			s.call(&"host_set_state", &"open")
			if system != null and system.has_method(&"host_team_payout"):
				system.call(&"host_team_payout", 200, &"rest_stop_raid_defended", sid)
		else:
			s.set("hunger", 0.0)
			s.call(&"host_lose")
	if system != null and system.has_signal(&"raid_ended"):
		system.emit_signal(&"raid_ended", sid, defended)


func _stop(sid: StringName) -> Node:
	return system.call(&"get_stop", sid) if system != null else null


func _announce(line_id: StringName, text: String) -> void:
	if system != null and system.has_method(&"host_announce"):
		system.call(&"host_announce", line_id, text)


func _is_host() -> bool:
	if not is_inside_tree():
		return true
	return multiplayer.is_server()
