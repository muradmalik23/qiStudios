extends RefCounted
## BOILER DOWN economy (Boiler Bucks, "BB"). Host-authoritative, pure logic, no scene dependencies.
## Owned by Match on the host (`Match.economy`). Match mirrors balances to player nodes and into net snapshots.
## Contract: gameplay/match/CONTRACT.md "Economy API". Tuning rationale: gameplay/match/ECONOMY_TUNING.md.
##
## Earnings vs. balance:
## - `earned_total` counts real income (kills, assists, payouts, pickups). It does NOT count the starting
##   wallet, late-join grants or Venmo transfers received; those are tracked separately.
## - `spent_total` counts try_spend() only. Wipe penalties go to `wipes_penalty`; Venmo out goes to `transfers_out`.

const Scaling := preload("res://gameplay/match/Scaling.gd")

signal balance_changed(peer: int, balance: int, delta: int, reason: StringName)

## Wallet every player starts with. GDD §6 does not specify one. 300 BB is enough for any single rest-stop
## perk (120–300) or ammo refill at the hub's starter shop, but not for a weapon (cheapest 600) or a mod (300+
## needs the first stop's bench anyway). Not counted as earnings.
const STARTING_BB: int = 300
const starting_bb: int = STARTING_BB

## Global multiplier applied to every kill/assist bounty on top of GDD §3 and Scaling bb_per_kill.
## GDD bounties at the kill rates the spawn director produces would on their own exceed the GDD earnings
## targets (see ECONOMY_TUNING.md). Tuned by EconomySim.gd.
const KILL_BB_MULT: float = 0.25

const WEAKPOINT_MULT: float = 1.25          # GDD §6: weakpoint kills +25%
const ASSIST_FRAC: float = 0.4              # GDD §3: assists get 40% of the base bounty
const ASSIST_MIN_FRAC: float = 0.10         # ≥10% of the target's tracked damage ...
const ASSIST_MIN_DMG: float = 25.0          # ... or ≥25 damage
const ASSIST_MATCH_RADIUS: float = 4.0      # kill pos ↔ last damage pos match radius (m)
const ASSIST_TTL_SEC: float = 10.0          # damage older than this is forgotten
const ASSIST_MAX_TRACKED: int = 768         # hard cap on tracked targets
const LATE_JOIN_FRAC: float = 0.8           # GDD §8: team average minus 20%
const WIPE_PENALTY_FRAC: float = 0.2        # GDD §7: −20% BB on a sector wipe
const VENMO_AMOUNTS: Array[int] = [100, 500]  # what the ping wheel offers (GDD §6); any amount ≤ balance is accepted
const LOG_MAX: int = 256

## Team payouts: every player receives the full amount (GDD §6, not split). Tuned values, see ECONOMY_TUNING.md.
## GDD values for reference: objective 250, sector 600, rest_stop 300, raid 200, boss 1500, no_down 250, squirrel 25.
const PAYOUTS: Dictionary = {
	&"objective": 200,      # GDD 250
	&"sector": 500,         # GDD 600
	&"rest_stop": 250,      # GDD 300
	&"raid": 100,           # GDD 200
	&"boss": 900,           # mid-boss, GDD 1,500 (§4/§6)
	&"final_boss": 0,       # final boss pays Credit Hours instead (Results/SaveManager), see FINAL_BOSS_CREDIT_HOURS
	&"no_down": 200,        # "No one went down" sector bonus, GDD 250
	&"squirrel_core": 25,   # personal pickup, per core (on_squirrel_core), GDD 25
}
## Suggested Credit Hours for beating the final boss (meta progression; GDD §6 says 100–250 per match). Not BB.
const FINAL_BOSS_CREDIT_HOURS: int = 100

## Expected per-player EARNINGS checkpoints (median, earned_total) the tuning targets. Mode keys match Match.mode.
## sector_a = end of sector A; pre_mid = when the mid-boss starts; total = end of match.
const TARGETS: Dictionary = {
	&"full": {&"sector_a": 1800, &"pre_mid": 4000, &"total_min": 6500, &"total_max": 7500},
}
const TARGET_TOLERANCE: float = 0.15
## Simulated p50 earned_total per player (EconomySim, 200 seeds) for the CURRENT tables, by mode → players.
## Regenerate with tests/pve/match/test_economy_sim.gd (it fails if these drift >3% from the sim).
const EXPECTED_CHECKPOINTS: Dictionary = {
	&"full": {
		1: {&"sector_a": 1898, &"pre_mid": 4032, &"total": 7453},
		2: {&"sector_a": 1838, &"pre_mid": 3868, &"total": 6993},
		3: {&"sector_a": 1858, &"pre_mid": 3925, &"total": 7054},
		4: {&"sector_a": 1822, &"pre_mid": 3855, &"total": 6927},
		5: {&"sector_a": 1780, &"pre_mid": 3748, &"total": 6763},
	},
	&"short": {
		1: {&"sector_a": 1938, &"pre_mid": 0, &"total": 4153},
		2: {&"sector_a": 1835, &"pre_mid": 0, &"total": 3892},
		3: {&"sector_a": 1860, &"pre_mid": 0, &"total": 3951},
		4: {&"sector_a": 1800, &"pre_mid": 0, &"total": 3874},
		5: {&"sector_a": 1774, &"pre_mid": 0, &"total": 3802},
	},
	&"dead": {
		1: {&"sector_a": 1951, &"pre_mid": 4067, &"total": 9983},
		2: {&"sector_a": 1849, &"pre_mid": 3892, &"total": 9494},
		3: {&"sector_a": 1863, &"pre_mid": 3923, &"total": 9457},
		4: {&"sector_a": 1825, &"pre_mid": 3887, &"total": 9341},
		5: {&"sector_a": 1769, &"pre_mid": 3773, &"total": 9146},
	},
}


## Expected median per-player earnings {sector_a, pre_mid, total} (pre_mid 0 for Short Shift).
## Falls back to the GDD targets if the simulated table has no entry.
static func expected_checkpoints(mode: StringName, players: int) -> Dictionary:
	var m: Dictionary = EXPECTED_CHECKPOINTS.get(mode, {})
	var row: Dictionary = m.get(clampi(players, 1, 5), {})
	if not row.is_empty():
		return row.duplicate()
	var t: Dictionary = TARGETS.get(&"full")
	return {&"sector_a": t[&"sector_a"], &"pre_mid": t[&"pre_mid"],
		&"total": (int(t[&"total_min"]) + int(t[&"total_max"])) / 2}

## GDD §3 kill bounties by canonical enemy type.
const BOUNTIES: Dictionary = {
	&"scooter": 4,
	&"delivery_bot": 10,
	&"spotlight_drone": 15,
	&"groundskeeper": 30,
	&"ta_bot": 45,
	&"sniper": 40,
	&"boiler_hound": 35,
	&"sentry": 50,
	&"hotbox_mortar": 75,
	&"detour_dozer": 90,
}
const TYPE_ALIASES: Dictionary = {
	&"enemy_star_stalker": &"delivery_bot",
	&"star_stalker": &"delivery_bot",
	&"starship_enforcer": &"delivery_bot",
	&"enemy_valkyrie_drone": &"spotlight_drone",
	&"valkyrie_drone": &"spotlight_drone",
	&"panopticon_drone": &"spotlight_drone",
	&"enemy_boiler_hound": &"boiler_hound",
	&"heavy_quad_mech": &"boiler_hound",
	&"enemy_hotbox_mortar": &"hotbox_mortar",
	&"hot_box_mortar": &"hotbox_mortar",
	&"scooter_swarmer": &"scooter",
	&"turnstile_sentry": &"sentry",
	&"powerpoint_sniper": &"sniper",
	&"leaf_blower": &"groundskeeper",
	&"dozer": &"detour_dozer",
}

## Reasons that move a balance up but are not "earnings".
const NON_EARNING_REASONS: Array[StringName] = [&"start", &"late_join", &"transfer_in", &"admin"]

var match_node: Node = null
## Set by Match if it wants a fixed player count for bounty scaling; 0 = ask match_node, then ledger size.
var player_count_override: int = 0

var _bal: Dictionary = {}      # peer:int -> int
var _stats: Dictionary = {}    # peer:int -> Dictionary
var _log: Array = []           # [{t, kind, ...}] capped at LOG_MAX
var _dmg: Dictionary = {}      # target key -> {pos:Vector3, t:float, total:float, by:{peer:float}}
var _clock: float = -1.0       # test override for the assist clock (seconds); <0 = real time
var _last_prune: float = -1000.0


# ---------------------------------------------------------------- setup

func setup(p_match_node: Node) -> void:
	match_node = p_match_node


func reset(peers: Array) -> void:
	_bal.clear()
	_stats.clear()
	_log.clear()
	_dmg.clear()
	for p in peers:
		var peer := int(p)
		if _bal.has(peer):
			continue
		_bal[peer] = 0
		_stats[peer] = _new_stats()
		_change(peer, STARTING_BB, &"start")


func has_peer(peer) -> bool:
	return _bal.has(int(peer))


func get_peers() -> Array:
	return _bal.keys()


## Removes a peer (disconnect). Their BB is forgotten; stats are kept for the Transcript.
func remove_peer(peer) -> void:
	_bal.erase(int(peer))


# ---------------------------------------------------------------- balances

func get_bb(peer) -> int:
	return int(_bal.get(int(peer), 0))


## Adds (or, with a negative amount, removes, clamped at 0) BB. Returns the new balance.
func add_bb(peer, amount, reason: StringName = &"") -> int:
	var p := int(peer)
	var a := int(amount)
	_ensure(p)
	if a == 0:
		return get_bb(p)
	if a < 0:
		a = -mini(-a, get_bb(p))
		if a == 0:
			return get_bb(p)
	_change(p, a, reason)
	return get_bb(p)


func try_spend(peer, amount, reason: StringName = &"") -> bool:
	var p := int(peer)
	var a := int(amount)
	if a < 0 or not _bal.has(p):
		return false
	if a == 0:
		return true
	if get_bb(p) < a:
		return false
	_stats[p][&"spent_total"] += a
	var spent_by: Dictionary = _stats[p][&"spent_by_reason"]
	var key: StringName = reason if reason != &"" else &"spend"
	spent_by[key] = int(spent_by.get(key, 0)) + a
	_change(p, -a, key if reason != &"" else &"spend", false)
	_push_log({&"kind": &"spend", &"peer": p, &"amount": a, &"reason": key})
	return true


## "Venmo" (GDD §6). The ping wheel offers 100/500 (VENMO_AMOUNTS) but any positive amount ≤ balance works.
func transfer(from_peer, to_peer, amount) -> bool:
	var f := int(from_peer)
	var t := int(to_peer)
	var a := int(amount)
	if f == t or a <= 0 or not _bal.has(f) or not _bal.has(t):
		return false
	if get_bb(f) < a:
		return false
	_stats[f][&"transfers_out"] += a
	_stats[t][&"transfers_in"] += a
	_change(f, -a, &"transfer_out", false)
	_change(t, a, &"transfer_in")
	_push_log({&"kind": &"transfer", &"from": f, &"to": t, &"amount": a})
	return true


## Pays every player the full PAYOUTS[key] (× mult). Returns the per-player amount (0 if unknown key).
func team_payout(key: StringName, mult: float = 1.0) -> int:
	var amount := roundi(float(PAYOUTS.get(key, 0)) * mult)
	if amount <= 0:
		return 0
	for p in _bal.keys():
		if key == &"objective":
			_stats[p][&"objectives"] += 1
		_change(p, amount, key)
	_push_log({&"kind": &"payout", &"key": key, &"amount": amount, &"players": _bal.size()})
	return amount


## Robo-squirrel core pickup: personal, PAYOUTS.squirrel_core each. Returns the amount paid.
func on_squirrel_core(peer, count: int = 1) -> int:
	var p := int(peer)
	if count <= 0:
		return 0
	_ensure(p)
	var amount := int(PAYOUTS.get(&"squirrel_core", 25)) * count
	_stats[p][&"squirrels"] += count
	_change(p, amount, &"squirrel")
	return amount


## −frac of every current balance (floored, never negative). GDD §7 team wipe.
func apply_wipe_penalty(frac: float = WIPE_PENALTY_FRAC) -> void:
	var f := clampf(frac, 0.0, 1.0)
	var total := 0
	for p in _bal.keys():
		var take := floori(float(get_bb(p)) * f)
		_stats[p][&"wipes"] += 1
		if take <= 0:
			continue
		_stats[p][&"wipes_penalty"] += take
		total += take
		_change(p, -take, &"wipe_penalty", false)
	_push_log({&"kind": &"wipe", &"frac": f, &"total": total})


## Late joiner gets the team-average balance minus 20% (GDD §8). Returns the grant.
## Call once for a NEW peer (it is added to the ledger). With nobody else present, the grant is STARTING_BB.
func late_join_grant(peer) -> int:
	var p := int(peer)
	var sum := 0
	var n := 0
	for q in _bal.keys():
		if q == p:
			continue
		sum += get_bb(q)
		n += 1
	var grant := STARTING_BB
	if n > 0:
		grant = roundi(float(sum) / float(n) * LATE_JOIN_FRAC)
	_ensure(p)
	if grant > 0:
		_change(p, grant, &"late_join")
	_push_log({&"kind": &"late_join", &"peer": p, &"amount": grant})
	return grant


func get_ledger() -> Dictionary:
	return _bal.duplicate()


func get_stats(peer) -> Dictionary:
	var p := int(peer)
	if not _stats.has(p):
		return {}
	var s: Dictionary = (_stats[p] as Dictionary).duplicate(true)
	s[&"balance"] = get_bb(p)
	s[&"damage_dealt"] = roundi(float(s[&"damage_dealt"]))
	return s


func get_all_stats() -> Dictionary:
	var out := {}
	for p in _stats.keys():
		out[p] = get_stats(p)
	return out


func get_log() -> Array:
	return _log.duplicate(true)


# ---------------------------------------------------------------- kills & assists

static func canonical_type(type) -> StringName:
	var t := StringName(str(type).to_lower())
	if BOUNTIES.has(t):
		return t
	if TYPE_ALIASES.has(t):
		return TYPE_ALIASES[t]
	var s := String(t)
	if s.begins_with("enemy_"):
		var rest := StringName(s.substr(6))
		if BOUNTIES.has(rest):
			return rest
		if TYPE_ALIASES.has(rest):
			return TYPE_ALIASES[rest]
	return t


## Boss ids. Bosses pay ONLY via team_payout(&"boss") / team_payout(&"final_boss"), never as kill bounties or assists
## (EnemyBase emits bounty_credits for bosses too, e.g. BossBase 25, PeteOmegaBoss 500; those are ignored).
const BOSS_TYPES: Array[StringName] = [
	&"hydra_pump", &"apollo_mech", &"gridiron_juggernaut", &"phantom_elliott",
	&"union_mainframe", &"carillon_overlord", &"boss_pete_omega",
]


## True for boss enemy types: listed BOSS_TYPES (also with an "enemy_" prefix) or any id starting with "boss_".
static func is_boss_type(type) -> bool:
	var s := str(type).to_lower()
	if s.begins_with("enemy_"):
		s = s.substr(6)
	return s.begins_with("boss_") or BOSS_TYPES.has(StringName(s))


## True if the dying object flags itself as a boss (`is_boss` property or meta).
static func is_boss_target(target) -> bool:
	if target == null or not (target is Object) or not is_instance_valid(target):
		return false
	var o: Object = target
	if o.has_meta(&"is_boss") and bool(o.get_meta(&"is_boss")):
		return true
	var v = o.get(&"is_boss")
	return v is bool and v


## Base bounty: the given bounty if > 0, else the GDD §3 table (0 for unknown types). Bosses are always 0.
static func base_bounty(type, given: int = 0) -> int:
	if is_boss_type(type):
		return 0
	if given > 0:
		return given
	return int(BOUNTIES.get(canonical_type(type), 0))


static func kill_reward(base: int, weakpoint: bool, players: int, kill_mult: float = KILL_BB_MULT) -> int:
	if base <= 0:
		return 0
	var v := float(base) * (WEAKPOINT_MULT if weakpoint else 1.0) * Scaling.get_value(&"bb_per_kill", players) * kill_mult
	return maxi(1, roundi(v))


static func assist_reward(base: int, players: int, kill_mult: float = KILL_BB_MULT) -> int:
	if base <= 0:
		return 0
	var v := float(base) * ASSIST_FRAC * Scaling.get_value(&"bb_per_kill", players) * kill_mult
	return maxi(1, roundi(v))


## Assist tracking. `target` may be an Object (instance id is used) or an int/String id. `pos` = hit position.
func on_damage_dealt(peer, target, amount, crit = false, pos = Vector3.ZERO) -> void:
	var p := int(peer)
	var a := float(amount)
	if a <= 0.0 or p <= 0:
		return
	_ensure(p)
	_stats[p][&"damage_dealt"] += a
	var key = _target_key(target)
	if key == null:
		return
	var now := _now()
	_maybe_prune(now)
	var hit_pos: Vector3 = _as_pos(pos, target)
	var e: Dictionary = _dmg.get(key, {})
	if e.is_empty():
		if _dmg.size() >= ASSIST_MAX_TRACKED:
			_prune(now, true)
		e = {&"pos": hit_pos, &"t": now, &"total": 0.0, &"by": {}}
		_dmg[key] = e
	e[&"pos"] = hit_pos
	e[&"t"] = now
	e[&"total"] = float(e[&"total"]) + a
	var by: Dictionary = e[&"by"]
	by[p] = float(by.get(p, 0.0)) + a


## Kill bounty for the killer (+25% weakpoint, × Scaling bb_per_kill × KILL_BB_MULT) and 40% assists.
## `pos` may be a Vector3 or the dying Node3D. Optional `target` (Object or id) matches the assist track exactly;
## otherwise the nearest track within ASSIST_MATCH_RADIUS damaged in the last ASSIST_TTL_SEC is used.
func on_enemy_killed(type, killer_peer, pos, bounty = 0, weakpoint = false, target = null) -> void:
	var base := base_bounty(type, int(bounty))
	var players := _player_count()
	var killer := int(killer_peer)
	var kpos: Vector3 = _as_pos(pos, pos if pos is Object else target)
	if target == null and pos is Object:
		target = pos
	if is_boss_type(type) or is_boss_target(target):
		# Bosses pay only via team_payout: no kill bounty, no assists (the kill still counts in stats).
		if killer > 0:
			_ensure(killer)
			_stats[killer][&"kills"] += 1
		if target != null:
			var bk = _target_key(target)
			if bk != null:
				_dmg.erase(bk)
		return
	if killer > 0:
		_ensure(killer)
		_stats[killer][&"kills"] += 1
		if weakpoint:
			_stats[killer][&"weakpoint_kills"] += 1
		var reward := kill_reward(base, bool(weakpoint), players)
		if reward > 0:
			_change(killer, reward, &"kill")
	var key = _find_track(target, kpos, killer)
	if key == null:
		return
	var e: Dictionary = _dmg[key]
	_dmg.erase(key)
	var total: float = maxf(float(e[&"total"]), 0.001)
	var by: Dictionary = e[&"by"]
	var assist := assist_reward(base, players)
	for q in by.keys():
		var qi := int(q)
		if qi == killer or qi <= 0 or not _bal.has(qi):
			continue
		var d := float(by[q])
		if d >= ASSIST_MIN_DMG or d >= ASSIST_MIN_FRAC * total:
			_stats[qi][&"assists"] += 1
			if assist > 0:
				_change(qi, assist, &"assist")


## Test hook: drive the assist clock manually (seconds). Pass a negative value to go back to real time.
func set_clock(sec: float) -> void:
	_clock = sec


func tracked_target_count() -> int:
	return _dmg.size()


# ---------------------------------------------------------------- mirroring helpers (Match calls these)

## Writes `balance` to a player node per CONTRACT "Player API": add_boiler_bucks(delta) or set boiler_bucks.
static func mirror_to_player(player: Object, balance: int) -> void:
	if player == null or not is_instance_valid(player):
		return
	var cur = player.get(&"boiler_bucks")
	var current := int(cur) if cur != null else 0
	var delta := balance - current
	if delta == 0:
		return
	if player.has_method(&"add_boiler_bucks"):
		player.call(&"add_boiler_bucks", delta)
	else:
		player.set(&"boiler_bucks", balance)


## Mirrors every ledger entry onto the given player nodes (matched by `peer_id` or node name).
func mirror_all(players: Array) -> void:
	for n in players:
		if n == null or not is_instance_valid(n):
			continue
		var pid = n.get(&"peer_id")
		var peer := int(pid) if pid != null else (str(n.name).to_int() if n is Node else 0)
		if _bal.has(peer):
			mirror_to_player(n, get_bb(peer))


# ---------------------------------------------------------------- internals

func _new_stats() -> Dictionary:
	return {
		&"earned_total": 0, &"spent_total": 0, &"by_reason": {}, &"spent_by_reason": {},
		&"kills": 0, &"weakpoint_kills": 0, &"assists": 0, &"objectives": 0,
		&"damage_dealt": 0.0, &"squirrels": 0, &"transfers_in": 0, &"transfers_out": 0,
		&"wipes": 0, &"wipes_penalty": 0, &"late_join": 0,
	}


func _ensure(peer: int) -> void:
	if not _bal.has(peer):
		_bal[peer] = 0
	if not _stats.has(peer):
		_stats[peer] = _new_stats()


## Applies delta, records income stats (for positive deltas when `income`), emits balance_changed.
func _change(peer: int, delta: int, reason: StringName, income: bool = true) -> void:
	_ensure(peer)
	var nb := maxi(0, int(_bal[peer]) + delta)
	var real := nb - int(_bal[peer])
	_bal[peer] = nb
	if income and real > 0:
		var s: Dictionary = _stats[peer]
		var br: Dictionary = s[&"by_reason"]
		br[reason] = int(br.get(reason, 0)) + real
		if reason == &"late_join":
			s[&"late_join"] += real
		if not (reason in NON_EARNING_REASONS):
			s[&"earned_total"] += real
	balance_changed.emit(peer, nb, real, reason)


func _player_count() -> int:
	if player_count_override > 0:
		return player_count_override
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"player_count"):
		var n := int(match_node.call(&"player_count"))
		if n > 0:
			return n
	return maxi(1, _bal.size())


func _now() -> float:
	if _clock >= 0.0:
		return _clock
	return float(Time.get_ticks_msec()) / 1000.0


func _push_log(entry: Dictionary) -> void:
	entry[&"t"] = _now()
	_log.append(entry)
	if _log.size() > LOG_MAX:
		_log.pop_front()


func _target_key(target):
	if target == null:
		return null
	if target is Object:
		if not is_instance_valid(target):
			return null
		return (target as Object).get_instance_id()
	if target is int:
		return target
	if target is String or target is StringName:
		return StringName(target)
	return null


func _as_pos(pos, obj) -> Vector3:
	if pos is Vector3:
		return pos
	if pos is Vector2:
		return Vector3(pos.x, 0.0, pos.y)
	if obj is Node3D and is_instance_valid(obj):
		return (obj as Node3D).global_position if (obj as Node3D).is_inside_tree() else (obj as Node3D).position
	return Vector3.ZERO


func _find_track(target, kpos: Vector3, killer: int):
	var now := _now()
	var key = _target_key(target)
	if key != null and _dmg.has(key):
		return key
	var best = null
	var best_score := INF
	for k in _dmg.keys():
		var e: Dictionary = _dmg[k]
		if now - float(e[&"t"]) > ASSIST_TTL_SEC:
			continue
		var d := (e[&"pos"] as Vector3).distance_to(kpos)
		if d > ASSIST_MATCH_RADIUS:
			continue
		# Prefer targets the killer actually damaged, then the nearest.
		var score := d + (0.0 if (e[&"by"] as Dictionary).has(killer) else ASSIST_MATCH_RADIUS + 1.0)
		if score < best_score:
			best_score = score
			best = k
	return best


func _maybe_prune(now: float) -> void:
	if now - _last_prune >= 1.0 or now < _last_prune:
		_prune(now, false)


func _prune(now: float, force_cap: bool) -> void:
	_last_prune = now
	for k in _dmg.keys():
		if now - float((_dmg[k] as Dictionary)[&"t"]) > ASSIST_TTL_SEC:
			_dmg.erase(k)
	if force_cap and _dmg.size() >= ASSIST_MAX_TRACKED:
		# Drop the oldest quarter.
		var arr: Array = []
		for k in _dmg.keys():
			arr.append([float((_dmg[k] as Dictionary)[&"t"]), k])
		arr.sort_custom(func(a, b): return a[0] < b[0])
		for i in range(arr.size() / 4 + 1):
			_dmg.erase(arr[i][1])
