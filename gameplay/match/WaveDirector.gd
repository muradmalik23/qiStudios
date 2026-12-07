extends Node
## WaveDirector (host only). Match creates it under World/Systems/Match/WaveDirector and calls host_tick(delta).
## Keeps the ALIVE enemy points near a budget that grows over the match (GDD §3/§8), spawns coherent squads
## out of sight near the players, and serves spawn_squad() for objectives, boss adds and raids.
## See gameplay/match/CONTRACT.md "WaveDirector API". No class_name; preload this file.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")
const Scaling := preload("res://gameplay/match/Scaling.gd")
const EnemyApiScript := preload("res://gameplay/match/EnemyApi.gd")
const RaidResponderScript := preload("res://gameplay/match/RaidResponder.gd")

signal enemy_spawned(node: Node, type: StringName)
signal squad_spawned(tag: StringName, nodes: Array)

# ---------------------------------------------------------------- tuning
const POINTS: Dictionary = {
	&"scooter": 1, &"delivery_bot": 2, &"spotlight_drone": 3, &"groundskeeper": 4, &"ta_bot": 5,
	&"sniper": 5, &"boiler_hound": 6, &"sentry": 6, &"hotbox_mortar": 8, &"detour_dozer": 10,
}
const BOSS_POINTS: int = 40
const TYPE_CAPS: Dictionary = {&"hotbox_mortar": 3, &"detour_dozer": 2, &"sniper": 3}
## Minute (since match begin) from which a type may appear in AMBIENT squads.
const TYPE_MIN_MINUTE: Dictionary = {
	&"detour_dozer": 4.0, &"hotbox_mortar": 4.0, &"sniper": 3.0, &"ta_bot": 2.0, &"boiler_hound": 2.0, &"sentry": 2.0,
	&"groundskeeper": 1.0,
}
const INTENSITY: Dictionary = {
	&"off": 0.0, &"breather": 0.1, &"sector": 1.0, &"boss": 0.45, &"extract": 1.3, &"raid": 0.6,
}
## Boss intensity by player count (1, 2, 3+): boss adds come from BossEncounter via spawn_squad.
const BOSS_INTENSITY: Array[float] = [0.2, 0.35, 0.45]
## Breather: nothing new for the first BREATHER_QUIET_SEC, then INTENSITY.breather.
const BREATHER_QUIET_SEC: float = 45.0
## Solo pacing (1 player): softer base budget, ambient cap ramp, later heavy gates.
const SOLO_BASE_BUDGET: float = 25.0
const SOLO_BUDGET_PER_MIN: float = 8.0
const SOLO_CAP_RAMP_START: float = 0.55
const SOLO_CAP_RAMP_SEC: float = 360.0
const SOLO_TYPE_MIN_MINUTE: Dictionary = {&"detour_dozer": 6.0, &"hotbox_mortar": 6.0}
## Objective (non-ambient) squad points weigh this much against the ambient budget.
const OBJECTIVE_LOAD_MULT: float = 1.5
## Coherent squad templates: type -> [min, max].
const SQUADS: Dictionary = {
	&"scooter_pack": {&"scooter": [6, 8]},
	&"delivery_pack": {&"delivery_bot": [3, 6]},
	&"drone_spot": {&"spotlight_drone": [1, 2], &"delivery_bot": [2, 3]},
	&"groundskeeper_crew": {&"groundskeeper": [1, 2], &"scooter": [2, 4]},
	&"ta_escort": {&"ta_bot": [1, 1], &"delivery_bot": [2, 4]},
	&"sniper_nest": {&"sniper": [1, 2], &"spotlight_drone": [0, 1]},
	&"hound_pack": {&"boiler_hound": [1, 2]},
	&"sentry_post": {&"sentry": [1, 1], &"delivery_bot": [1, 2]},
	&"mortar_battery": {&"hotbox_mortar": [1, 1], &"scooter": [3, 5]},
	&"dozer_push": {&"detour_dozer": [1, 1], &"groundskeeper": [0, 1]},
}
## Per-sector weights over SQUADS (unknown sector -> DEFAULT_THEME).
const THEMES: Dictionary = {
	&"S1": {&"drone_spot": 3.0, &"sniper_nest": 2.5, &"sentry_post": 2.0, &"ta_escort": 2.5, &"delivery_pack": 1.0, &"scooter_pack": 1.0},
	&"S2": {&"delivery_pack": 2.0, &"scooter_pack": 2.0, &"drone_spot": 1.5, &"ta_escort": 1.5, &"hound_pack": 1.5, &"sniper_nest": 1.0, &"groundskeeper_crew": 1.0, &"mortar_battery": 0.8, &"dozer_push": 0.8},
	&"S3": {&"dozer_push": 2.5, &"groundskeeper_crew": 3.0, &"scooter_pack": 3.0, &"delivery_pack": 1.0, &"mortar_battery": 0.5},
	&"S4": {&"delivery_pack": 3.5, &"scooter_pack": 3.0, &"hound_pack": 2.0, &"ta_escort": 0.8, &"drone_spot": 0.8},
	&"S5": {&"delivery_pack": 3.5, &"scooter_pack": 3.0, &"hound_pack": 2.0, &"ta_escort": 0.8, &"drone_spot": 0.8},
	&"S6": {&"hound_pack": 3.0, &"dozer_push": 2.5, &"mortar_battery": 2.5, &"scooter_pack": 1.5, &"delivery_pack": 1.0},
	&"S7": {&"delivery_pack": 2.0, &"drone_spot": 2.0, &"ta_escort": 1.5, &"sniper_nest": 1.5, &"groundskeeper_crew": 1.0, &"scooter_pack": 1.0},
}
const DEFAULT_THEME: Dictionary = {
	&"delivery_pack": 2.0, &"scooter_pack": 2.0, &"drone_spot": 1.2, &"groundskeeper_crew": 1.0, &"ta_escort": 1.0,
	&"sniper_nest": 0.8, &"hound_pack": 1.2, &"sentry_post": 0.5, &"mortar_battery": 0.7, &"dozer_push": 0.7,
}

const BASE_BUDGET: float = 40.0
const BUDGET_PER_MIN: float = 12.0
const TOPUP_MIN_SEC: float = 3.0
const TOPUP_MAX_SEC: float = 7.0
const FIRST_TOPUP_SEC: float = 3.0
const RAMP_SEC: float = 60.0
const RAMP_START: float = 0.25
const RING_MIN: float = 35.0
const RING_MAX: float = 75.0
const MIN_PLAYER_DIST: float = 25.0
const MAX_RAYS_PER_TICK: int = 24
const EYE_HEIGHT: float = 1.6
const SECTOR_SOFT_M: float = 30.0
const STUCK_DIST: float = 140.0
const STUCK_SEC: float = 20.0
const RESCALE_DELAY: float = 15.0
const AMBIENT_CAP_FRAC: float = 0.85
const GROUND_DY_MAX: float = 6.0
const GROUND_PROBE_SPAN: float = 80.0   # mandatory ground ray span; a miss = unstreamed chunk
const HINT_STREAM_M: float = 120.0      # spawn hints farther than this from every alive player are skipped
const MAP_HALF: float = 3000.0
const SQUAD_SCATTER_M: float = 2.5
const VIEW_CONE_DOT: float = 0.5
const VIEW_RANGE_NO_PHYSICS: float = 160.0
const RELAX_AFTER_TICKS: int = 8
const DROP_PENDING_TICKS: int = 40
const CACHE_TTL: float = 10.0
const CACHE_MAX: int = 12
const POLL_SEC: float = 0.5
const DMG_HALF_LIFE: float = 8.0
const SQUAD_CHUNK: int = 6

# ---------------------------------------------------------------- state
var world: Node3D = null
var match_node: Node = null
var api = EnemyApiScript.new()
var raid_responder: Node = null
var rng := RandomNumberGenerator.new()

var mode: StringName = &"off"
var sector_id: StringName = &""
var sector_poly: PackedVector2Array = PackedVector2Array()
var spawn_hints: Array = []            # Vector3/Vector2 world points
var focus_pos: Vector3 = Vector3.ZERO
var focus_radius: float = 0.0
var pressure: float = 1.0              # objective pressure multiplier (sector mode)

var clock: float = 0.0                 # seconds since the match "began" (first non-off intensity)
var _clock_started: bool = false
var _match_time_override: float = -1.0
var _sector_time: float = 999.0
var _sector_total: float = 0.0         # cumulative seconds spent in sector mode (solo cap ramp)
var _mode_time: float = 0.0
# per-tick count cache (rebuilt lazily; invalidated on register/exit/despawn and each tick)
var _cache_ok: bool = false
var _c_alive: int = 0
var _c_amb_pts: int = 0
var _c_obj_pts: int = 0
var _c_types: Dictionary = {}
var _c_ext: int = 0

var _players_eff: int = 1
var _players_seen: int = -1
var _rescale_timer: float = -1.0

var _topup_timer: float = FIRST_TOPUP_SEC
var _pending: Dictionary = {}          # {comp, ticks}
var _tracked: Dictionary = {}          # instance_id -> {node, type, points, tag, t, far_t}
var _rays_left: int = MAX_RAYS_PER_TICK
var _rays_used_last: int = 0
var _rays_budgeted: bool = true
var _cache: Array = []                 # [{pos:Vector3, t:float}]
var _poll_t: float = 0.0
var _rs_cache: Node = null
var _rs_t: float = 999.0
var _dmg_recent: float = 0.0
var _player_hp: Dictionary = {}
var _threat: float = 0.0
var _largest_squad_pts: int = 0
var _despawning: Dictionary = {}       # instance ids we removed on purpose
var stats: Dictionary = {}
# ---- spread-out spawning (P0 hitch fix: enemies_to_match_queue_spawn.md)
# A: EnemyService.queue_spawn (budgeted per frame by the service), callbacks finish registration.
# B: no queue on the service (tests / fakes): ambient members go to _feed, FEED_PER_TICK per host_tick.
const FEED_PER_TICK: int = 3
var _epoch: int = 0                    # bumped on despawn_all / exit: late callbacks are discarded
var _inflight: Dictionary = {}         # ticket -> {type, tag, points, squad}
var _feed: Array = []                  # [{type, pos, tag, opts, squad, points}]
var _squads_q: Dictionary = {}         # squad id -> {tag, nodes, left, pts, on_result, closed}
var _squad_seq: int = 0
var last_queued_count: int = 0         # members of the last spawn_squad call that were queued (not in its return)
var last_queued_points: int = 0


func _init() -> void:
	rng.seed = 0x5EED
	_reset_stats()


func _reset_stats() -> void:
	stats = {
		spawned = 0, spawned_points = 0, killed = 0, despawned = 0, despawned_stuck = 0, refunded_points = 0,
		spawn_fail = 0, place_fail = 0, relaxed = 0, squads = 0, rescales = 0, fallback_anchor = 0,
		rej_dist = 0, rej_visible = 0, rej_safe = 0, rej_sector = 0, rej_offmap = 0, rej_ground = 0,
		rej_unstreamed = 0, removed_unkilled = 0, anchor_none = 0, hints_skipped = 0,
		queued = 0, queue_cancelled = 0, late_discarded = 0, feed_dropped = 0,
		cache_hits = 0,
	}


# ================================================================ contract API
func setup(world_: Node3D, match_node_: Node) -> void:
	world = world_
	match_node = match_node_
	if match_node != null:
		var s: Variant = match_node.get("match_seed")
		if s is int and int(s) != 0:
			rng.seed = int(s) ^ 0x5EED
	_players_seen = _count_players()
	_players_eff = _players_seen
	if raid_responder == null or not is_instance_valid(raid_responder):
		raid_responder = RaidResponderScript.new()
		raid_responder.name = "RaidResponder"
		add_child(raid_responder)
	raid_responder.call(&"setup", world, match_node, self)


func set_intensity(mode_: StringName) -> void:
	if not INTENSITY.has(mode_):
		push_warning("WaveDirector.set_intensity: unknown mode %s (treated as sector)" % mode_)
	if mode_ == mode:
		return
	var prev := mode
	mode = mode_
	_mode_time = 0.0
	if mode != &"off" and not _clock_started:
		_clock_started = true
	if mode == &"sector" and prev != &"sector":
		_sector_time = 0.0
		_topup_timer = minf(_topup_timer, FIRST_TOPUP_SEC)
	# a squad chosen under the previous mode's budget is stale
	_pending.clear()
	_cancel_pending(&"ambient")


func set_focus(pos: Vector3, radius: float) -> void:
	focus_pos = pos
	focus_radius = maxf(0.0, radius)


func set_sector(sector_id_: StringName, polygon: PackedVector2Array) -> void:
	sector_id = sector_id_
	sector_poly = polygon
	_cache.clear()
	_sector_time = 0.0
	spawn_hints = _load_sector_hints(sector_id)


func host_tick(delta: float) -> void:
	if not MatchUtil.is_server_now():
		return
	delta = clampf(delta, 0.0, 1.0)
	_cache_ok = false
	if _clock_started and _clock_running():
		clock += delta
	_mode_time += delta
	_sector_time += delta
	if mode == &"sector":
		_sector_total += delta
	_rs_t += delta
	_rays_used_last = MAX_RAYS_PER_TICK - _rays_left
	_rays_left = MAX_RAYS_PER_TICK
	_update_players(delta)
	_poll_t += delta
	if _poll_t >= POLL_SEC:
		_poll_tracked(_poll_t)
		_poll_t = 0.0
	_track_damage(delta)
	_drain_feed()
	_ambient(delta)
	if raid_responder != null and is_instance_valid(raid_responder):
		raid_responder.call(&"host_tick", delta)
	var target := _compute_threat()
	_threat = lerpf(_threat, target, clampf(delta * 1.5, 0.0, 1.0))


## comp {type:count}; opts {min_dist, max_dist, tag, target_pos, visible_ok, player_min_dist, boss, sync, on_result}
## min/max_dist are a ring around `near`. Respects the network cap and the type caps.
## When EnemyService offers queue_spawn (and opts.sync is not true) only the first member is spawned
## synchronously (returned); the rest are queued and spawn over the next frames. They are counted in
## last_queued_count / last_queued_points and reported via opts.on_result.call(node_or_null, type, points);
## squad_spawned(tag, all_nodes) fires once the last queued member has arrived.
func spawn_squad(comp: Dictionary, near: Vector3, opts := {}) -> Array:
	var out: Array = []
	last_queued_count = 0
	last_queued_points = 0
	if not MatchUtil.is_server_now():
		return out
	var tag := StringName(str(opts.get("tag", "squad")))
	var visible_ok := bool(opts.get("visible_ok", false))
	var rmin: float = maxf(0.0, float(opts.get("min_dist", 20.0)))
	var rmax: float = maxf(rmin + 5.0, float(opts.get("max_dist", 60.0)))
	var pmin: float = float(opts.get("player_min_dist", 12.0 if visible_ok else MIN_PLAYER_DIST))
	var use_q: bool = not bool(opts.get("sync", false)) and api.can_queue()
	var on_res: Callable = opts.get("on_result") if opts.get("on_result") is Callable else Callable()
	var units: Array = _expand_comp(comp)
	var sq := _squad_new(tag, on_res)
	var i := 0
	while i < units.size():
		var chunk: Array = units.slice(i, i + SQUAD_CHUNK)
		i += SQUAD_CHUNK
		var anchor: Vector3 = _find_anchor_staged(near, rmin, rmax, pmin, visible_ok)
		if not anchor.is_finite():
			continue  # no grounded point (unstreamed area): skip this chunk rather than drop robots into the void
		var idx := 0
		for t: StringName in chunk:
			if _net_alive_count() >= max_enemies():
				break
			var p: Variant = _member_pos(t, anchor, idx, pmin)
			idx += 1
			if p == null:
				continue
			if use_q and not out.is_empty():
				if _defer_member(t, p, tag, opts, sq):
					last_queued_count += 1
					last_queued_points += int(POINTS.get(t, BOSS_POINTS))
				continue
			var n := _spawn_one(t, p, tag, opts)
			if n != null:
				out.append(n)
				_squad_add_node(sq, n, t)
	_squad_close(sq)
	return out


func spawn_at(type: StringName, pos: Vector3, opts := {}) -> Node:
	if not MatchUtil.is_server_now():
		return null
	var force := bool(opts.get("force", false))
	if not force:
		if _net_alive_count() >= max_enemies():
			return null
		if TYPE_CAPS.has(type) and _ctype(type) >= int(TYPE_CAPS[type]):
			return null
	return _spawn_one(type, pos, StringName(str(opts.get("tag", "manual"))), opts)


func despawn_all(reason: StringName = &"") -> void:
	_cancel_pending(&"", true)
	for id: int in _tracked.keys():
		_despawn_entry(id, false)
	_tracked.clear()
	_cache_ok = false
	_pending.clear()
	if raid_responder != null and is_instance_valid(raid_responder):
		raid_responder.call(&"cancel_all", false)
	if reason != &"":
		_log("despawn_all reason=%s" % reason)


func despawn_tag(tag: StringName) -> void:
	_cancel_pending(tag)
	for id: int in _tracked.keys():
		var e: Dictionary = _tracked[id]
		if e.tag == tag:
			_despawn_entry(id, false)


## Members queued (service tickets + local feed) that have not spawned yet.
func queued_count() -> int:
	return _inflight.size() + _feed.size()


func _exit_tree() -> void:
	_cancel_pending(&"", true)


func alive_count() -> int:
	var c := 0
	for e: Dictionary in _tracked.values():
		if EnemyApiScript.is_alive(e.node):
			c += 1
	return c


func alive_points() -> int:
	var p := 0
	for e: Dictionary in _tracked.values():
		if EnemyApiScript.is_alive(e.node):
			p += int(e.points)
	return p


func get_threat_level() -> float:
	return clampf(_threat, 0.0, 1.0)


func budget_now() -> float:
	return budget_raw() * ramp_factor()


# ================================================================ extra public helpers
static func budget_formula(minutes_: float, players: int, mode_: StringName, pressure_: float = 1.0) -> float:
	var f: float = intensity_factor(mode_, players)
	if mode_ == &"sector":
		f *= clampf(pressure_, 0.25, 3.0)
	var m := maxf(0.0, minutes_)
	if players <= 1:
		return (SOLO_BASE_BUDGET + SOLO_BUDGET_PER_MIN * m) * Scaling.get_value(&"spawn_budget", 1) * f
	return (BASE_BUDGET + BUDGET_PER_MIN * m) * Scaling.get_value(&"spawn_budget", players) * f


## Intensity multiplier for a mode (boss scales with player count: 0.2 / 0.35 / 0.45).
static func intensity_factor(mode_: StringName, players: int) -> float:
	if mode_ == &"boss":
		return BOSS_INTENSITY[clampi(players, 1, 3) - 1]
	return float(INTENSITY.get(mode_, 1.0))


func budget_raw() -> float:
	if mode == &"breather" and _mode_time < BREATHER_QUIET_SEC:
		return 0.0
	return budget_formula(minutes(), _players_eff, mode, _pressure_now())


## The match clock (minutes) only runs in sector/boss/extract/raid, not during breather/off or a boss intro.
func _clock_running() -> bool:
	if mode == &"off" or mode == &"breather":
		return false
	if mode == &"boss" and match_node != null and is_instance_valid(match_node):
		for m: StringName in [&"is_boss_intro", &"is_boss_intro_active", &"in_boss_intro"]:
			if match_node.has_method(m):
				return not bool(match_node.call(m))
	return true


## Ambient unit cap: 85% of the network cap; solo ramps it 55% -> 100% over the first 6 sector-minutes.
func ambient_cap() -> int:
	var f := AMBIENT_CAP_FRAC
	if _players_eff <= 1:
		f *= lerpf(SOLO_CAP_RAMP_START, 1.0, clampf(_sector_total / SOLO_CAP_RAMP_SEC, 0.0, 1.0))
	return maxi(1, int(floor(float(max_enemies()) * f)))


## What the ambient budget sees as "used": ambient points + objective (non-ambient) points x1.5.
func ambient_load() -> float:
	_ensure_cache()
	return float(_c_amb_pts) + OBJECTIVE_LOAD_MULT * float(_c_obj_pts)


func _type_min_minute(t: StringName) -> float:
	if _players_eff <= 1 and SOLO_TYPE_MIN_MINUTE.has(t):
		return float(SOLO_TYPE_MIN_MINUTE[t])
	return float(TYPE_MIN_MINUTE.get(t, 0.0))


func ramp_factor() -> float:
	if mode == &"sector" and _sector_time < RAMP_SEC:
		return lerpf(RAMP_START, 1.0, clampf(_sector_time / RAMP_SEC, 0.0, 1.0))
	return 1.0


func minutes() -> float:
	if _match_time_override >= 0.0:
		return _match_time_override / 60.0
	return clock / 60.0


## Optional: Match can drive the clock (seconds since begin()).
func set_match_time(sec: float) -> void:
	_match_time_override = sec


func set_pressure(mult: float) -> void:
	pressure = clampf(mult, 0.25, 3.0)


func set_spawn_hints(points: Array) -> void:
	spawn_hints = points.duplicate()


func set_seed(s: int) -> void:
	rng.seed = s


func players_effective() -> int:
	return _players_eff


## Applies a pending player-count change now (tests / Match on late join after the delay).
func force_rescale() -> void:
	_players_seen = _count_players()
	_players_eff = _players_seen
	_rescale_timer = -1.0


func max_enemies() -> int:
	return int(Scaling.get_value(&"max_enemies", _players_eff))


func count_type(type: StringName) -> int:
	var c := 0
	for e: Dictionary in _tracked.values():
		if e.type == type and EnemyApiScript.is_alive(e.node):
			c += 1
	return c


func count_tag(tag: StringName) -> int:
	var c := 0
	for e: Dictionary in _tracked.values():
		if e.tag == tag and EnemyApiScript.is_alive(e.node):
			c += 1
	return c


func get_tracked_nodes(tag: StringName = &"") -> Array:
	var out: Array = []
	for e: Dictionary in _tracked.values():
		if (tag == &"" or e.tag == tag) and EnemyApiScript.is_alive(e.node):
			out.append(e.node)
	return out


func note_player_damage(amount: float) -> void:
	_dmg_recent += maxf(0.0, amount)


func largest_squad_points() -> int:
	return _largest_squad_pts


func get_debug_state() -> Dictionary:
	var by_type := {}
	var by_tag := {}
	for e: Dictionary in _tracked.values():
		if not EnemyApiScript.is_alive(e.node):
			continue
		by_type[e.type] = int(by_type.get(e.type, 0)) + 1
		by_tag[e.tag] = int(by_tag.get(e.tag, 0)) + 1
	return {
		mode = mode, sector = sector_id, players = _players_eff, players_seen = _players_seen,
		rescale_in = _rescale_timer, clock = clock, minutes = minutes(), pressure = _pressure_now(),
		budget = budget_now(), budget_raw = budget_raw(), ramp = ramp_factor(),
		alive_count = alive_count(), alive_points = alive_points(), net_alive = _net_alive_count(),
		ambient_cap = ambient_cap(), ambient_load = ambient_load(), sector_minutes = _sector_total / 60.0,
		clock_running = _clock_running(),
		net_cap = max_enemies(), by_type = by_type, by_tag = by_tag, threat = get_threat_level(),
		next_topup = _topup_timer, pending = not _pending.is_empty(), rays_last_tick = _rays_used_last,
		cache = _cache.size(), focus = focus_pos, focus_radius = focus_radius, hints = spawn_hints.size(),
		largest_squad_points = _largest_squad_pts, spawn_paths = api.path_counts.duplicate(),
		queued = queued_count(), queued_service = _inflight.size(), queued_feed = _feed.size(),
		open_squads = _squads_q.size(), epoch = _epoch,
		stats = stats.duplicate(),
	}


# ================================================================ ambient top-up
func _ambient(delta: float) -> void:
	if mode == &"off":
		return
	if not _pending.is_empty():
		_try_place_pending()
		return
	_topup_timer -= delta
	if _topup_timer > 0.0:
		return
	_topup_timer = rng.randf_range(TOPUP_MIN_SEC, TOPUP_MAX_SEC)
	var budget := budget_now()
	var deficit := budget - ambient_load()
	var thresh := clampf(budget * 0.15, 2.0, 8.0)
	if deficit < thresh:
		return
	var room := ambient_cap() - _net_alive_count()
	if room <= 0:
		return
	var comp := choose_comp(int(floor(deficit)), room)
	if comp.is_empty():
		return
	_pending = {comp = comp, ticks = 0}
	_try_place_pending()


func _try_place_pending() -> void:
	var alive := _alive_players()
	if alive.is_empty():
		_pending.clear()
		return
	var relaxed: bool = int(_pending.ticks) >= RELAX_AFTER_TICKS
	var center: Vector3 = MatchUtil.pos_of(alive[rng.randi_range(0, alive.size() - 1)])
	var rmin := RING_MIN
	var rmax := RING_MAX
	if focus_radius > 0.0 and _near_any_player(focus_pos, 150.0) and rng.randf() < 0.5:
		center = focus_pos
		rmin = maxf(MIN_PLAYER_DIST, focus_radius + 10.0)
		rmax = rmin + 35.0
	_rays_budgeted = true
	var res: Dictionary = _find_anchor(center, rmin, rmax, MIN_PLAYER_DIST, false, relaxed, false, 10)
	if res.ok:
		var comp: Dictionary = _pending.comp
		_pending.clear()
		# The budget may have dropped (mode change / kills / ramp) since the squad was chosen:
		# re-fit it to the current deficit so placement never overshoots the budget.
		var deficit_now := budget_now() - ambient_load()
		var room_now := ambient_cap() - _net_alive_count()
		if float(_comp_points(comp)) > deficit_now or _comp_units(comp) > room_now:
			if deficit_now < clampf(budget_now() * 0.15, 2.0, 8.0) or room_now <= 0:
				return
			comp = choose_comp(int(floor(deficit_now)), room_now)
			if comp.is_empty():
				return
		# Members are spread over frames: EnemyService.queue_spawn when available, else the local
		# feed (FEED_PER_TICK per host_tick). Both are counted in the per-tick cache right away.
		var sq := _squad_new(&"ambient", Callable())
		var idx := 0
		for t: StringName in _expand_comp(comp):
			if _net_alive_count() >= max_enemies():
				break
			var p: Variant = _member_pos(t, res.pos, idx, MIN_PLAYER_DIST)
			idx += 1
			if p != null:
				_defer_member(t, p, &"ambient", {}, sq)
		if relaxed:
			stats.relaxed += 1
		_squad_close(sq)
	else:
		_pending.ticks = int(_pending.ticks) + 1
		if int(_pending.ticks) > DROP_PENDING_TICKS:
			_pending.clear()
			stats.place_fail += 1


## Picks a coherent squad that fits `max_points` and `max_units`, gated by minutes and type caps.
func choose_comp(max_points: int, max_units: int) -> Dictionary:
	if max_points <= 0 or max_units <= 0:
		return {}
	var theme: Dictionary = THEMES.get(sector_id, DEFAULT_THEME)
	var mins := minutes()
	var names: Array = []
	var weights: Array = []
	for sq: StringName in theme.keys():
		if not SQUADS.has(sq):
			continue
		if not _squad_allowed(SQUADS[sq], mins):
			continue
		names.append(sq)
		weights.append(float(theme[sq]))
	for _try in 6:
		if names.is_empty():
			break
		var k := _weighted_pick(weights)
		var comp := _roll_squad(SQUADS[names[k]], max_points, max_units)
		if not comp.is_empty():
			return comp
		names.remove_at(k)
		weights.remove_at(k)
	# fallback: fodder that fits
	var n := mini(mini(max_points, 8), max_units)
	if n >= 4 or max_points < 4:
		return {&"scooter": n} if n > 0 else {}
	return {&"delivery_bot": mini(max_points / 2, max_units)} if max_points >= 2 else {&"scooter": n}


func _squad_allowed(tpl: Dictionary, mins: float) -> bool:
	for t: StringName in tpl.keys():
		var r: Array = tpl[t]
		if int(r[0]) <= 0:
			continue
		if mins < _type_min_minute(t):
			return false
		if TYPE_CAPS.has(t) and _ctype(t) >= int(TYPE_CAPS[t]):
			return false
	return true


func _roll_squad(tpl: Dictionary, max_points: int, max_units: int) -> Dictionary:
	var mins := minutes()
	var comp := {}
	var mins_count := {}
	for t: StringName in tpl.keys():
		var r: Array = tpl[t]
		var lo := int(r[0])
		var hi := int(r[1])
		if mins < _type_min_minute(t):
			hi = 0
			lo = 0
		if TYPE_CAPS.has(t):
			var room := int(TYPE_CAPS[t]) - _ctype(t)
			hi = mini(hi, room)
			if lo > hi:
				return {}
		comp[t] = rng.randi_range(lo, maxi(lo, hi))
		mins_count[t] = lo
	# shrink toward the minimums until it fits
	var guard := 64
	while (_comp_points(comp) > max_points or _comp_units(comp) > max_units) and guard > 0:
		guard -= 1
		var shrunk := false
		# drop the cheapest optional unit first
		var best: StringName = &""
		for t: StringName in comp.keys():
			if int(comp[t]) > int(mins_count[t]):
				if best == &"" or int(POINTS.get(t, 1)) < int(POINTS.get(best, 1)):
					best = t
		if best != &"":
			comp[best] = int(comp[best]) - 1
			shrunk = true
		if not shrunk:
			return {}
	var clean := {}
	for t: StringName in comp.keys():
		if int(comp[t]) > 0:
			clean[t] = int(comp[t])
	return clean


static func _comp_points(comp: Dictionary) -> int:
	var p := 0
	for t: StringName in comp.keys():
		p += int(comp[t]) * int(POINTS.get(t, BOSS_POINTS))
	return p


static func _comp_units(comp: Dictionary) -> int:
	var u := 0
	for t: StringName in comp.keys():
		u += int(comp[t])
	return u


func _weighted_pick(weights: Array) -> int:
	var total := 0.0
	for w: float in weights:
		total += maxf(0.0, w)
	var r := rng.randf() * total
	for i in weights.size():
		r -= maxf(0.0, float(weights[i]))
		if r <= 0.0:
			return i
	return weights.size() - 1


## Expands {type:count} into a flat list, heaviest first, applying the type caps.
func _expand_comp(comp: Dictionary) -> Array:
	var types: Array = []
	for k: Variant in comp.keys():
		types.append(StringName(str(k)))
	types.sort_custom(func(a: StringName, b: StringName) -> bool:
		return int(POINTS.get(a, BOSS_POINTS)) > int(POINTS.get(b, BOSS_POINTS)))
	var out: Array = []
	for t: StringName in types:
		var n := int(comp.get(t, comp.get(String(t), 0)))
		if TYPE_CAPS.has(t):
			n = mini(n, maxi(0, int(TYPE_CAPS[t]) - _ctype(t)))
		for _i in maxi(0, n):
			out.append(t)
	return out


# ================================================================ spawning
func _spawn_member(type: StringName, anchor: Vector3, idx: int, tag: StringName, opts: Dictionary, pmin: float) -> Node:
	var p: Variant = _member_pos(type, anchor, idx, pmin)
	if p == null:
		return null
	return _spawn_one(type, p, tag, opts)


## Type-cap check + scatter around the anchor. Returns the spawn position or null (skip member).
func _member_pos(type: StringName, anchor: Vector3, idx: int, pmin: float) -> Variant:
	if TYPE_CAPS.has(type) and _ctype(type) >= int(TYPE_CAPS[type]):
		return null
	var pos := anchor
	if idx > 0:
		var ang := float(idx) * 2.39996
		var r := minf(SQUAD_SCATTER_M, 1.2 + 0.45 * sqrt(float(idx)))
		var xz := Vector2(anchor.x + cos(ang) * r, anchor.z + sin(ang) * r)
		if _min_player_dist_xz(xz) >= pmin:
			var gy: Variant = _ground_simple(xz, anchor.y)
			if gy != null and absf(float(gy) - anchor.y) <= 1.5:
				var cand := Vector3(xz.x, float(gy), xz.y)
				var sector_ok := _sector_out(xz) <= maxf(SECTOR_SOFT_M, _sector_out(Vector2(anchor.x, anchor.z)))
				if sector_ok and not _is_safe(cand):
					pos = cand
	if pos == anchor and idx > 0 and _is_safe(anchor):
		return null
	return pos


func _spawn_opts(tag: StringName, opts: Dictionary) -> Dictionary:
	var o := {tag = tag}
	if opts.get("target_pos") is Vector3:
		o["target_pos"] = opts["target_pos"]
	if opts.has("boss"):
		o["boss"] = bool(opts["boss"])
	return o


func _spawn_one(type: StringName, pos: Vector3, tag: StringName, opts: Dictionary) -> Node:
	var n: Node = api.spawn(type, pos, _spawn_opts(tag, opts), world, _players_eff)
	if n == null:
		stats.spawn_fail += 1
		return null
	_after_spawn(n, type, tag, opts.get("target_pos"))
	return n


func _after_spawn(n: Node, type: StringName, tag: StringName, tp: Variant) -> void:
	_register(n, type, tag)
	if tp is Vector3:
		_apply_target(n, tp)
	stats.spawned += 1
	stats.spawned_points += int(POINTS.get(type, BOSS_POINTS))
	enemy_spawned.emit(n, type)


# ---------------------------------------------------------------- deferred (spread) spawning
## Queues one member: EnemyService.queue_spawn ticket (A) or local feed entry (B). Counted in the cache now.
func _defer_member(type: StringName, pos: Vector3, tag: StringName, opts: Dictionary, sq: int) -> bool:
	var pts := int(POINTS.get(type, BOSS_POINTS))
	var entry := {type = type, tag = tag, points = pts, squad = sq}
	var cb := _on_queued_spawn.bind(_epoch, sq, type, tag, opts.get("target_pos"))
	var t: int = api.queue(type, pos, _spawn_opts(tag, opts), _players_eff, cb)
	if t >= 0:
		_inflight[t] = entry
	else:
		entry["pos"] = pos
		entry["opts"] = opts
		_feed.append(entry)
	if _squads_q.has(sq):
		_squads_q[sq].left = int(_squads_q[sq].left) + 1
	if _cache_ok:
		_cache_pending(entry, 1)
	stats.queued += 1
	return true


## EnemyService.queue_spawn callback: (node_or_null, ticket) + bound (epoch, squad, type, tag, target).
func _on_queued_spawn(n: Variant, ticket: int, ep: int, sq: int, type: StringName, tag: StringName, tp: Variant) -> void:
	if _inflight.has(ticket):
		if _cache_ok:
			_cache_pending(_inflight[ticket], -1)
		_inflight.erase(ticket)
	var node: Node = null
	if n != null and is_instance_valid(n) and n is Node:
		node = n
	if ep != _epoch or not is_inside_tree():
		# arrived after a reset/wipe/sector end: never let it live untracked
		if node != null:
			stats.late_discarded += 1
			api.despawn(node)
		return
	if node == null:
		stats.spawn_fail += 1
	else:
		_after_spawn(node, type, tag, tp)
	_squad_member_done(sq, node, type)


## Option B: place up to FEED_PER_TICK queued members per host_tick, re-checking caps and budget.
func _drain_feed() -> void:
	var done := 0
	while done < FEED_PER_TICK and not _feed.is_empty():
		var f: Dictionary = _feed.pop_front()
		if _cache_ok:
			_cache_pending(f, -1)
		done += 1
		var node: Node = null
		var ok := _net_alive_count() < max_enemies()
		if ok and TYPE_CAPS.has(f.type) and _ctype(f.type) >= int(TYPE_CAPS[f.type]):
			ok = false
		if ok and f.tag == &"ambient" and ambient_load() + float(f.points) > budget_now() + 0.001:
			ok = false
			stats.feed_dropped += 1
		if ok:
			node = _spawn_one(f.type, f.pos, f.tag, f.opts)
		_squad_member_done(int(f.squad), node, f.type)


## Cancels queued members (tag "" = all). bump_epoch: late callbacks from the service get discarded.
func _cancel_pending(tag: StringName, bump_epoch: bool = false) -> void:
	for t: int in _inflight.keys():
		var e: Dictionary = _inflight[t]
		if tag != &"" and e.tag != tag:
			continue
		api.cancel_queued(t)
		_inflight.erase(t)
		stats.queue_cancelled += 1
		if not bump_epoch:
			_squad_member_done(int(e.squad), null, e.type)
	var keep: Array = []
	for f: Dictionary in _feed:
		if tag != &"" and f.tag != tag:
			keep.append(f)
			continue
		stats.queue_cancelled += 1
		if not bump_epoch:
			_squad_member_done(int(f.squad), null, f.type)
	_feed = keep
	if bump_epoch:
		_epoch += 1
		_squads_q.clear()
	_cache_ok = false


func _cache_pending(e: Dictionary, sign_: int) -> void:
	_c_alive += sign_
	_c_types[e.type] = int(_c_types.get(e.type, 0)) + sign_
	if e.tag == &"ambient":
		_c_amb_pts += sign_ * int(e.points)
	else:
		_c_obj_pts += sign_ * int(e.points)


func _squad_new(tag: StringName, on_result: Callable) -> int:
	_squad_seq += 1
	_squads_q[_squad_seq] = {tag = tag, nodes = [], left = 0, pts = 0, on_result = on_result, closed = false}
	return _squad_seq


func _squad_add_node(sq: int, n: Node, type: StringName) -> void:
	if _squads_q.has(sq):
		var s: Dictionary = _squads_q[sq]
		(s.nodes as Array).append(n)
		s.pts = int(s.pts) + int(POINTS.get(type, BOSS_POINTS))


func _squad_member_done(sq: int, node: Node, type: StringName) -> void:
	if not _squads_q.has(sq):
		return
	var s: Dictionary = _squads_q[sq]
	s.left = int(s.left) - 1
	if node != null:
		_squad_add_node(sq, node, type)
	var cb: Callable = s.on_result
	if cb.is_valid():
		cb.call(node, type, int(POINTS.get(type, BOSS_POINTS)))
	_squad_maybe_close(sq)


func _squad_close(sq: int) -> void:
	if _squads_q.has(sq):
		_squads_q[sq].closed = true
		_squad_maybe_close(sq)


func _squad_maybe_close(sq: int) -> void:
	var s: Dictionary = _squads_q.get(sq, {})
	if s.is_empty() or not bool(s.closed) or int(s.left) > 0:
		return
	_squads_q.erase(sq)
	var nodes: Array = []
	for n: Variant in s.nodes:
		if is_instance_valid(n):
			nodes.append(n)
	if not nodes.is_empty():
		stats.squads += 1
		_largest_squad_pts = maxi(_largest_squad_pts, int(s.pts))
		squad_spawned.emit(s.tag, nodes)


func _register(n: Node, type: StringName, tag: StringName) -> void:
	var pts := int(POINTS.get(type, BOSS_POINTS))
	n.set_meta(&"wd_tag", tag)
	n.set_meta(&"wd_type", type)
	n.set_meta(&"wd_points", pts)
	n.add_to_group(&"match_enemy")
	var id := n.get_instance_id()
	_tracked[id] = {node = n, type = type, points = pts, tag = tag, t = clock, far_t = 0.0}
	if _cache_ok:
		_c_alive += 1
		_c_types[type] = int(_c_types.get(type, 0)) + 1
		if tag == &"ambient":
			_c_amb_pts += pts
		else:
			_c_obj_pts += pts
	if not n.tree_exited.is_connected(_on_enemy_exited):
		n.tree_exited.connect(_on_enemy_exited.bind(id), CONNECT_ONE_SHOT)


func _apply_target(n: Node, tp: Vector3) -> void:
	n.set_meta(&"wd_target_pos", tp)
	for m: StringName in [&"set_move_target", &"alert_to"]:
		if n.has_method(m):
			n.call(m, tp)


func _on_enemy_exited(id: int) -> void:
	_cache_ok = false
	if _tracked.has(id):
		if not _despawning.has(id):
			_count_exit(_tracked[id])
		_tracked.erase(id)
	_despawning.erase(id)


## A tracked enemy left without us despawning it: killed (is_dead / hp <= 0) or removed unkilled
## (kill plane, foreign despawn). Either way its points are freed because the entry is erased.
func _count_exit(e: Dictionary) -> void:
	var n: Variant = e.get("node")
	var dead := false
	if n is Object and is_instance_valid(n):
		var o := n as Object
		var d: Variant = o.get(&"is_dead")
		if d is bool and bool(d):
			dead = true
		else:
			var hp: Variant = o.get(&"hp")
			if hp == null:
				hp = o.get(&"health")
			if (hp is float or hp is int) and float(hp) <= 0.0:
				dead = true
			elif o.has_meta(&"killed") and bool(o.get_meta(&"killed")):
				dead = true
	if dead:
		stats.killed += 1
	else:
		stats.removed_unkilled += 1


func _despawn_entry(id: int, refund: bool) -> void:
	if not _tracked.has(id):
		return
	var e: Dictionary = _tracked[id]
	_tracked.erase(id)
	_cache_ok = false
	if refund:
		stats.despawned_stuck += 1
		stats.refunded_points += int(e.points)
	stats.despawned += 1
	if is_instance_valid(e.node):
		_despawning[id] = true
		api.despawn(e.node)


func _poll_tracked(dt: float) -> void:
	var players := _all_players()
	for id: int in _tracked.keys():
		var e: Dictionary = _tracked[id]
		if not EnemyApiScript.is_alive(e.node):
			_tracked.erase(id)
			_cache_ok = false
			if not _despawning.has(id):
				_count_exit(e)
			_despawning[id] = true  # tree_exited may still fire later
			continue
		if e.tag != &"ambient" or players.is_empty():
			continue
		var p := MatchUtil.pos_of(e.node)
		var d := INF
		for pl: Node in players:
			d = minf(d, p.distance_to(MatchUtil.pos_of(pl)))
		if d > STUCK_DIST:
			e.far_t = float(e.far_t) + dt
			if float(e.far_t) >= STUCK_SEC:
				_despawn_entry(id, true)
		else:
			e.far_t = 0.0
	if _despawning.size() > 512:
		_despawning.clear()


func _net_alive_count() -> int:
	_ensure_cache()
	return _c_alive + _c_ext


func _ctype(type: StringName) -> int:
	_ensure_cache()
	return int(_c_types.get(type, 0))


## Rebuilds the per-tick counts: one pass over _tracked and one group scan for untracked enemies.
## Invalidated at the start of each host_tick and on exit/despawn; _register() updates it incrementally.
func _ensure_cache() -> void:
	if _cache_ok:
		return
	_c_alive = 0
	_c_amb_pts = 0
	_c_obj_pts = 0
	_c_types.clear()
	for e: Dictionary in _tracked.values():
		if not EnemyApiScript.is_alive(e.node):
			continue
		_c_alive += 1
		_c_types[e.type] = int(_c_types.get(e.type, 0)) + 1
		if e.tag == &"ambient":
			_c_amb_pts += int(e.points)
		else:
			_c_obj_pts += int(e.points)
	# queued members (service tickets + local feed) count as alive for budget / caps right away
	for q: Dictionary in _inflight.values():
		_cache_pending(q, 1)
	for f: Dictionary in _feed:
		_cache_pending(f, 1)
	_c_ext = 0
	# other systems' queued EnemyService spawns are enemies-to-be too
	_c_ext += maxi(0, api.pending_spawn_count() - _inflight.size())
	var tree := get_tree() if is_inside_tree() else null
	if tree != null:
		var seen := {}
		for g: StringName in [&"enemies", &"enemy"]:
			for n: Node in tree.get_nodes_in_group(g):
				var id := n.get_instance_id()
				if seen.has(id) or _tracked.has(id):
					continue
				seen[id] = true
				if EnemyApiScript.is_alive(n):
					_c_ext += 1
	_cache_ok = true


# ================================================================ spawn point search
## Staged search used by spawn_squad: strict -> relaxed visibility -> visible_ok -> ring fallback.
## Returns Vector3.INF when no candidate has ground under it (unstreamed terrain).
func _find_anchor_staged(near: Vector3, rmin: float, rmax: float, pmin: float, visible_ok: bool) -> Vector3:
	_rays_budgeted = false
	var stages: Array = [
		[pmin, visible_ok, false, false],
		[pmin, visible_ok, true, true],
		[minf(pmin, 15.0), true, true, true],
	]
	for s: Array in stages:
		var res := _find_anchor(near, rmin, rmax, float(s[0]), bool(s[1]), bool(s[2]), bool(s[3]), 12)
		if res.ok:
			_rays_budgeted = true
			return res.pos
	_rays_budgeted = true
	stats.fallback_anchor += 1
	# Ring fallback: still requires real ground under the point (never spawn over an unstreamed
	# chunk, robots would fall to the kill plane). Returns Vector3.INF when nothing has ground.
	# Ray budget is ignored here (<= 16 rays, rare path).
	_rays_budgeted = false
	var r := lerpf(rmin, rmax, 0.5)
	var res_pos := Vector3.INF
	for k in 16:
		var a := rng.randf() * TAU
		var xz := Vector2(near.x + cos(a) * r, near.z + sin(a) * r)
		r = lerpf(rmin, rmax * 1.5, rng.randf())
		if absf(xz.x) > MAP_HALF or absf(xz.y) > MAP_HALF:
			continue
		var g := _ground_probe(xz, near.y, GROUND_PROBE_SPAN * 0.5, GROUND_PROBE_SPAN * 0.5)
		if g.reason == &"unstreamed":
			stats.rej_unstreamed += 1
			continue
		if g.reason != &"ok":
			continue
		var cand := Vector3(xz.x, float(g.y), xz.y)
		if not _is_safe(cand):
			res_pos = cand
			break
	_rays_budgeted = true
	if res_pos == Vector3.INF:
		stats.anchor_none += 1
	return res_pos


## Returns {ok:bool, pos:Vector3}.
func _find_anchor(center: Vector3, rmin: float, rmax: float, pmin: float, visible_ok: bool,
		relaxed: bool, ignore_sector: bool, max_candidates: int) -> Dictionary:
	# 1) cached good points
	var now := clock
	var i := _cache.size() - 1
	while i >= 0:
		var c: Dictionary = _cache[i]
		if now - float(c.t) > CACHE_TTL:
			_cache.remove_at(i)
		i -= 1
	for k in range(_cache.size() - 1, -1, -1):
		var cp: Vector3 = _cache[k].pos
		var dc := Vector2(cp.x - center.x, cp.z - center.z).length()
		if dc < rmin or dc > rmax + 10.0:
			continue
		var r0 := _validate(Vector2(cp.x, cp.z), center.y, pmin, visible_ok, relaxed, ignore_sector)
		if r0.ok:
			_cache.remove_at(k)  # one squad per cached point
			stats.cache_hits += 1
			return r0
		if r0.reason == &"budget":
			return {ok = false, pos = Vector3.ZERO}
		_cache.remove_at(k)
	# 2) fresh candidates
	var found: Dictionary = {ok = false, pos = Vector3.ZERO}
	for _n in max_candidates:
		if _rays_budgeted and _rays_left <= 0:
			break
		var xz := _gen_candidate(center, rmin, rmax)
		var r := _validate(xz, center.y, pmin, visible_ok, relaxed, ignore_sector)
		if r.reason == &"budget":
			break
		if r.ok:
			if not found.ok:
				found = r
			else:
				_cache.append({pos = r.pos, t = clock})
				if _cache.size() > CACHE_MAX:
					_cache.pop_front()
				break
	return found


func _gen_candidate(center: Vector3, rmin: float, rmax: float) -> Vector2:
	if not spawn_hints.is_empty() and rng.randf() < 0.3:
		for _t in 3:
			var h: Variant = spawn_hints[rng.randi_range(0, spawn_hints.size() - 1)]
			var hxz := Vector2(h.x, h.z) if h is Vector3 else (h as Vector2 if h is Vector2 else Vector2.INF)
			if hxz == Vector2.INF:
				continue
			var d := hxz.distance_to(Vector2(center.x, center.z))
			if d >= rmin and d <= rmax + 40.0:
				if not _hint_streamed(hxz):
					stats.hints_skipped += 1
					continue
				return hxz + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
	var a := rng.randf() * TAU
	var r := sqrt(lerpf(rmin * rmin, rmax * rmax, rng.randf()))
	return Vector2(center.x + cos(a) * r, center.z + sin(a) * r)


## Spawn hints are only used near a player (inside the streamed-in area).
func _hint_streamed(hxz: Vector2) -> bool:
	var lim := _hint_stream_radius()
	for p: Node in _alive_players():
		var pp := MatchUtil.pos_of(p)
		if hxz.distance_to(Vector2(pp.x, pp.z)) <= lim:
			return true
	return false


var _streamer_ref: WeakRef = null
var _streamer_look_t := -1.0e9

## min(HINT_STREAM_M, ChunkStreamer active radius) when a streamer is found (best effort, cached).
func _hint_stream_radius() -> float:
	var s: Object = _streamer_ref.get_ref() if _streamer_ref != null else null
	if s == null and _rs_t - _streamer_look_t > 10.0:
		_streamer_look_t = _rs_t
		if is_inside_tree():
			s = get_tree().get_first_node_in_group(&"chunk_streamer")
		if s == null and world != null and is_instance_valid(world):
			s = world.find_child("ChunkStreamer3D", true, false)
		_streamer_ref = weakref(s) if s != null else null
	if s != null:
		var ar: Variant = s.get(&"active_radius_m")
		if (ar is float or ar is int) and float(ar) > 20.0:
			return minf(HINT_STREAM_M, float(ar))
	return HINT_STREAM_M


## Returns {ok, pos, reason}. reason: ok|dist|sector|offmap|ground|safe|visible|budget
func _validate(xz: Vector2, ref_y: float, pmin: float, visible_ok: bool, relaxed: bool, ignore_sector: bool) -> Dictionary:
	var bad := {ok = false, pos = Vector3.ZERO, reason = &""}
	if absf(xz.x) > MAP_HALF or absf(xz.y) > MAP_HALF or not xz.is_finite():
		stats.rej_offmap += 1
		bad.reason = &"offmap"
		return bad
	if _min_player_dist_xz(xz) < pmin:
		stats.rej_dist += 1
		bad.reason = &"dist"
		return bad
	if not ignore_sector and sector_poly.size() >= 3 and not MatchUtil.point_in_polygon(xz, sector_poly):
		if _dist_to_poly(xz, sector_poly) > SECTOR_SOFT_M:
			stats.rej_sector += 1
			bad.reason = &"sector"
			return bad
	var g: Dictionary = _ground_checked(xz, ref_y)
	if g.reason != &"ok":
		bad.reason = g.reason
		if g.reason == &"offmap":
			stats.rej_offmap += 1
		elif g.reason == &"unstreamed":
			stats.rej_unstreamed += 1
		elif g.reason == &"ground":
			stats.rej_ground += 1
		return bad
	var pos := Vector3(xz.x, float(g.y), xz.y)
	if _is_safe(pos):
		stats.rej_safe += 1
		bad.reason = &"safe"
		return bad
	if not visible_ok:
		var v: StringName = _visibility(pos, relaxed)
		if v == &"budget":
			bad.reason = &"budget"
			return bad
		if v == &"visible":
			stats.rej_visible += 1
			bad.reason = &"visible"
			return bad
	return {ok = true, pos = pos, reason = &"ok"}


func _space() -> PhysicsDirectSpaceState3D:
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		return null
	var w3d := world.get_world_3d()
	return w3d.direct_space_state if w3d != null else null


func _has_terrain_api() -> bool:
	if world != null and is_instance_valid(world) and world.has_method(&"get_terrain_height"):
		return true
	return MatchUtil.get_autoload("Terrain") != null


func _ray(from: Vector3, to: Vector3, exclude: Array = []) -> Dictionary:
	var space := _space()
	if space == null:
		return {}
	_rays_left -= 1
	var q := PhysicsRayQueryParameters3D.create(from, to, MatchUtil.LAYER_WORLD_STATIC_MASK)
	if not exclude.is_empty():
		q.exclude = exclude
	return space.intersect_ray(q)


## Analytic ground height hint (no physics): EnemyService.ground_at -> world/Terrain height API.
## Returns null when nobody can tell. EnemyService.ground_at returns `pos` unchanged on a miss,
## so this is only a hint; the WORLD_STATIC ray below is the authority on "is there ground here".
func _ground_hint(xz: Vector2, ref_y: float) -> Variant:
	var svc: Node = api.find_spawn_api() if api != null else null
	if svc != null and is_instance_valid(svc) and svc.has_method(&"ground_at"):
		var g: Variant = svc.call(&"ground_at", Vector3(xz.x, ref_y, xz.y))
		if g is Vector3 and (g as Vector3).is_finite():
			return (g as Vector3).y
	if world != null and is_instance_valid(world):
		for m: StringName in [&"get_ground_height", &"get_terrain_height"]:
			if world.has_method(m):
				var h: Variant = world.call(m, xz)
				if (h is float or h is int) and is_finite(float(h)):
					return float(h)
	if _has_terrain_api():
		return MatchUtil.ground_y(world, xz, ref_y)
	return null


## Ground probe used by every spawn position. {reason: ok|unstreamed|ground|budget, y}
## With a physics space a WORLD_STATIC ray (80 m span around the hint/ref height) is mandatory:
## a miss means the chunk is not streamed in (robots would fall to the kill plane) -> reject.
func _ground_probe(xz: Vector2, ref_y: float, span_up: float, span_down: float) -> Dictionary:
	var hint: Variant = _ground_hint(xz, ref_y)
	if _space() == null:
		return {reason = &"ok", y = float(hint) if hint != null else MatchUtil.ground_y(world, xz, ref_y)}
	if _rays_budgeted and _rays_left <= 0:
		return {reason = &"budget", y = 0.0}
	var y0: float = float(hint) if hint != null else ref_y
	var hit := _ray(Vector3(xz.x, y0 + span_up, xz.y), Vector3(xz.x, y0 - span_down, xz.y))
	if hit.is_empty():
		return {reason = &"unstreamed", y = y0}
	var y: float = (hit.position as Vector3).y
	if hint != null and y > float(hint) + 3.0:
		return {reason = &"ground", y = y}  # roof / overhang above the terrain
	return {reason = &"ok", y = y}


## {reason: ok|unstreamed|ground|budget, y}
func _ground_checked(xz: Vector2, ref_y: float) -> Dictionary:
	var g := _ground_probe(xz, ref_y, GROUND_PROBE_SPAN * 0.5, GROUND_PROBE_SPAN * 0.5)
	if g.reason == &"ok" and absf(float(g.y) - ref_y) > GROUND_DY_MAX:
		return {reason = &"ground", y = g.y}  # rooftop / cliff relative to the players
	return g


func _ground_simple(xz: Vector2, ref_y: float) -> Variant:
	var g := _ground_probe(xz, ref_y, 4.0, 6.0)
	if g.reason != &"ok":
		return null
	return float(g.y)


## &"hidden" | &"visible" | &"budget"
func _visibility(pos: Vector3, relaxed: bool) -> StringName:
	var players := _alive_players()
	var target := pos + Vector3(0.0, EYE_HEIGHT, 0.0)
	var space := _space()
	for p: Node in players:
		var eye := _eye_of(p)
		if space != null:
			if _rays_budgeted and _rays_left <= 0:
				return &"budget"
			var ex: Array = []
			if p is CollisionObject3D:
				ex.append((p as CollisionObject3D).get_rid())
			var hit := _ray(eye, target, ex)
			if hit.is_empty():
				if relaxed and eye.distance_to(target) >= 45.0 and not _in_view_cone(p, eye, target, 1.0e9):
					continue
				return &"visible"
		else:
			if _in_view_cone(p, eye, target, VIEW_RANGE_NO_PHYSICS):
				return &"visible"
	return &"hidden"


func _in_view_cone(p: Node, eye: Vector3, target: Vector3, max_range: float) -> bool:
	var to := target - eye
	var d := to.length()
	if d > max_range:
		return false
	if d < 0.01:
		return true
	var fwd := _forward_of(p)
	return fwd.dot(to / d) > VIEW_CONE_DOT


func _forward_of(p: Node) -> Vector3:
	if p is Node3D:
		var b: Basis = (p as Node3D).global_basis if (p as Node3D).is_inside_tree() else (p as Node3D).basis
		var f := -b.z
		f.y = 0.0
		if f.length() > 0.01:
			return f.normalized()
	var yaw: Variant = p.get("net_yaw")
	if yaw is float:
		return Vector3(-sin(float(yaw)), 0.0, -cos(float(yaw)))
	return Vector3.FORWARD


func _eye_of(p: Node) -> Vector3:
	if p.has_method(&"get_eye_position"):
		var e: Variant = p.call(&"get_eye_position")
		if e is Vector3:
			return e
	return MatchUtil.pos_of(p) + Vector3(0.0, EYE_HEIGHT, 0.0)


func _min_player_dist_xz(xz: Vector2) -> float:
	var d := INF
	for p: Node in _all_players():
		var pp := MatchUtil.pos_of(p)
		d = minf(d, xz.distance_to(Vector2(pp.x, pp.z)))
	return d


func _near_any_player(pos: Vector3, r: float) -> bool:
	for p: Node in _alive_players():
		if MatchUtil.pos_of(p).distance_to(pos) <= r:
			return true
	return false


## Metres outside the active sector polygon (0 when inside or when no polygon is set).
func _sector_out(xz: Vector2) -> float:
	if sector_poly.size() < 3 or Geometry2D.is_point_in_polygon(xz, sector_poly):
		return 0.0
	return _dist_to_poly(xz, sector_poly)


static func _dist_to_poly(xz: Vector2, poly: PackedVector2Array) -> float:
	var d := INF
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		d = minf(d, xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, a, b)))
	return d


func _is_safe(pos: Vector3) -> bool:
	var rs := get_rest_system()
	if rs != null:
		if rs.has_method(&"is_point_safe"):
			if bool(rs.call(&"is_point_safe", pos)):
				return true
		elif rs.has_method(&"get_stops"):
			for s: Variant in rs.call(&"get_stops"):
				if s is Node and is_instance_valid(s) and (s as Node).has_method(&"is_point_safe"):
					if bool((s as Node).call(&"is_point_safe", pos)):
						return true
	if is_inside_tree():
		for z: Node in get_tree().get_nodes_in_group(&"safe_zone"):
			if z.has_method(&"is_point_safe") and bool(z.call(&"is_point_safe", pos)):
				return true
	return false


## RestStopSystem: script static find(), then World/Systems/RestStops, then group "rest_stop_system". Cached 2 s.
func get_rest_system() -> Node:
	if _rs_cache != null and is_instance_valid(_rs_cache) and _rs_cache.is_inside_tree() and _rs_t < 2.0:
		return _rs_cache
	_rs_t = 0.0
	_rs_cache = find_rest_system(get_tree() if is_inside_tree() else null, world)
	return _rs_cache


static func find_rest_system(tree: SceneTree, world_: Node) -> Node:
	if world_ != null and is_instance_valid(world_):
		var n: Node = world_.get_node_or_null("Systems/RestStops")
		if n != null:
			return n
	if tree == null:
		return null
	var n2: Node = tree.root.get_node_or_null("World/Systems/RestStops")
	if n2 != null:
		return n2
	for g: Node in tree.get_nodes_in_group(&"rest_stop_system"):
		return g
	const RS_PATH := "res://gameplay/reststops/RestStopSystem.gd"
	if ResourceLoader.exists(RS_PATH):
		var s: Script = load(RS_PATH) as Script
		if s != null and s.can_instantiate():
			for m: Dictionary in s.get_script_method_list():
				if str(m.get("name", "")) == "find":
					var r: Variant = s.call(&"find", tree)
					if r is Node:
						return r as Node
					break
	return null


# ================================================================ players / threat
func _all_players() -> Array:
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"get_player_nodes"):
		var a: Variant = match_node.call(&"get_player_nodes")
		if a is Array and not (a as Array).is_empty():
			return a
	return MatchUtil.get_players(get_tree() if is_inside_tree() else null)


func _alive_players() -> Array:
	var out: Array = []
	for p: Node in _all_players():
		if MatchUtil.is_alive(p):
			out.append(p)
	return out


func _count_players() -> int:
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"player_count"):
		var c: Variant = match_node.call(&"player_count")
		if (c is int) and int(c) > 0:
			return clampi(int(c), 1, 5)
	return clampi(_all_players().size(), 1, 5)


func _update_players(delta: float) -> void:
	var n := _count_players()
	if _players_seen < 0:
		_players_seen = n
		_players_eff = n
	if n != _players_seen:
		_players_seen = n
		_rescale_timer = RESCALE_DELAY
		if n == _players_eff:
			_rescale_timer = -1.0
	if _rescale_timer >= 0.0:
		_rescale_timer -= delta
		if _rescale_timer <= 0.0:
			_rescale_timer = -1.0
			if _players_eff != _players_seen:
				_players_eff = _players_seen
				stats.rescales += 1
				_log("rescaled to %d players" % _players_eff)


func _pressure_now() -> float:
	var p := pressure
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"get_wave_pressure"):
		var v: Variant = match_node.call(&"get_wave_pressure")
		if v is float or v is int:
			p = float(v)
	return clampf(p, 0.25, 3.0)


func _track_damage(delta: float) -> void:
	_dmg_recent *= exp(-delta * 0.6931 / DMG_HALF_LIFE)
	for p: Node in _all_players():
		if not is_instance_valid(p):
			continue
		var hp: Variant = p.get("hp")
		if not (hp is float or hp is int):
			continue
		var id := p.get_instance_id()
		var prev: float = float(_player_hp.get(id, float(hp)))
		if float(hp) < prev:
			_dmg_recent += prev - float(hp)
		_player_hp[id] = float(hp)


func _compute_threat() -> float:
	var b := maxf(budget_now(), 20.0)
	_ensure_cache()
	var load_part := clampf(float(_c_amb_pts + _c_obj_pts) / b, 0.0, 1.0)
	var dmg_part := clampf(_dmg_recent / (60.0 * float(_players_eff)), 0.0, 1.0)
	return clampf(0.65 * load_part + 0.35 * dmg_part, 0.0, 1.0)


func _load_sector_hints(id: StringName) -> Array:
	var out: Array = []
	const SD_PATH := "res://gameplay/match/SectorDefs.gd"
	if id != &"" and ResourceLoader.exists(SD_PATH):
		var s: Script = load(SD_PATH) as Script
		if s != null and s.can_instantiate():
			var names := {}
			for m: Dictionary in s.get_script_method_list():
				names[str(m.get("name", ""))] = true
			for fn: String in ["get_def", "get_sector", "get_sector_def"]:
				if names.has(fn):
					var d: Variant = s.call(StringName(fn), id)
					if d is Dictionary and (d as Dictionary).get("spawn_hints") is Array:
						out = ((d as Dictionary).get("spawn_hints") as Array).duplicate()
					break
	if is_inside_tree():
		for n: Node in get_tree().get_nodes_in_group(&"enemy_spawn_hint"):
			if n is Node3D:
				out.append((n as Node3D).global_position)
	return out


func _log(msg: String) -> void:
	print("[WaveDirector] ", msg)
