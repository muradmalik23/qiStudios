extends RefCounted
## Deterministic Monte Carlo of BOILER DOWN per-player earnings (Full Semester / Short Shift / Dead Week, 1–5 players).
## Used by tests/pve/match/test_economy_sim.gd and to (re)tune Economy.PAYOUTS / KILL_BB_MULT.
## The model and its assumptions are documented in gameplay/match/ECONOMY_TUNING.md.
##
## Usage:
##   var sim = EconomySim.new()
##   var res := sim.run_mode(&"full", 3, 200)          # {checkpoints:{sector_a:{p10,p50,p90},...}, ...}
##   print(sim.format_table([&"full"], 200))
##
## Every match is simulated once into a per-player list of "segments" holding COUNTS (kills per type/weakpoint,
## assists per type, team payouts received, personal pickups). evaluate() turns counts into BB with the exact
## Economy rounding, so any payout table can be scored without re-simulating.

const Economy := preload("res://gameplay/match/Economy.gd")
const Scaling := preload("res://gameplay/match/Scaling.gd")

const TYPES: Array[StringName] = [
	&"scooter", &"delivery_bot", &"spotlight_drone", &"groundskeeper", &"ta_bot",
	&"sniper", &"boiler_hound", &"sentry", &"hotbox_mortar", &"detour_dozer",
]
const POINTS: Array[int] = [1, 2, 3, 4, 5, 5, 6, 6, 8, 10]   # GDD §3 point costs
## Spawn-count composition (share of enemies), early match → late match (lerped over 35 min).
const COMP_EARLY: Array[float] = [36.0, 28.0, 12.0, 8.0, 4.0, 3.0, 5.0, 2.0, 1.0, 1.0]
const COMP_LATE: Array[float] = [24.0, 22.0, 12.0, 8.0, 6.0, 6.0, 9.0, 4.0, 5.0, 4.0]
const COMP_LATE_MIN: float = 35.0

const PAYOUT_KEYS: Array[StringName] = [
	&"objective", &"sector", &"rest_stop", &"raid", &"boss", &"final_boss", &"no_down", &"squirrel_core",
]

## Match plans. kind: intro|sector|breather|mid|final. ckpt = checkpoint recorded after the segment.
const MODES: Dictionary = {
	&"full": [
		{&"kind": &"intro", &"min": 1.5},
		{&"kind": &"sector", &"min": 7.5, &"ckpt": &"sector_a"},
		{&"kind": &"breather", &"min": 1.5},
		{&"kind": &"sector", &"min": 7.5, &"ckpt": &"pre_mid"},
		{&"kind": &"mid", &"min": 4.0, &"ckpt": &"after_mid"},
		{&"kind": &"sector", &"min": 6.0, &"ckpt": &"pre_final"},
		{&"kind": &"final", &"min": 7.0, &"ckpt": &"total"},
	],
	&"short": [
		{&"kind": &"intro", &"min": 1.5},
		{&"kind": &"sector", &"min": 7.5, &"ckpt": &"sector_a"},
		{&"kind": &"breather", &"min": 1.5},
		{&"kind": &"sector", &"min": 7.0, &"ckpt": &"pre_final"},
		{&"kind": &"final", &"min": 4.5, &"ckpt": &"total"},
	],
	&"dead": [
		{&"kind": &"intro", &"min": 1.5},
		{&"kind": &"sector", &"min": 7.5, &"ckpt": &"sector_a"},
		{&"kind": &"breather", &"min": 1.5},
		{&"kind": &"sector", &"min": 7.5, &"ckpt": &"pre_mid"},
		{&"kind": &"mid", &"min": 4.0, &"ckpt": &"after_mid"},
		{&"kind": &"breather", &"min": 1.0},
		{&"kind": &"sector", &"min": 7.5},
		{&"kind": &"breather", &"min": 1.0},
		{&"kind": &"sector", &"min": 7.5, &"ckpt": &"pre_final"},
		{&"kind": &"final", &"min": 7.0, &"ckpt": &"total"},
	],
}
const CHECKPOINT_ORDER: Array[StringName] = [&"sector_a", &"pre_mid", &"after_mid", &"pre_final", &"total"]

const DEFAULT_PARAMS: Dictionary = {
	&"step_min": 0.5,
	&"turnover_min": Vector2(1.0, 1.5),        # alive budget is killed every 60–90 s (lead brief) ...
	&"kill_cap_pts": 24.0,                      # ... but one player kills at most ~24 pts/min (~8 enemies/min) at t=0
	&"gear_growth": 0.02,                       # +2%/min kill capacity from purchases (+70% by minute 35)
	&"team_skill_sigma": 0.15,                  # per-match team skill (normal, clamped 0.6–1.5)
	&"player_share": Vector2(0.7, 1.3),         # per-player kill-share weight within a team
	&"weakpoint_share": 0.25,
	&"assist_p": [0.0, 0.30, 0.26, 0.23, 0.20], # chance that a given teammate earns an assist on a kill
	&"rest_stop_p": [0.10, 0.80, 0.10],         # captures per sector: 0 / 1 / 2
	&"squirrel_obj_p": 1.0 / 9.0,               # ~1 squirrel objective per 3 sectors (3 objectives each)
	&"squirrel_cores": 6,
	&"raid_success": 0.70,
	&"no_down_p": [0.40, 0.30, 0.25, 0.20, 0.15],
	&"wipe_p_sector": [0.12, 0.07, 0.06, 0.06, 0.07],
	&"wipe_extra_min": 1.5,
	&"boss_wipe_p": [0.15, 0.10, 0.10, 0.10, 0.10],
	&"boss_retake_extra_min": 2.0,
	&"boss_add_pts": 14.0,                      # boss add points/min at 1 player, × Scaling boss_adds
	&"vending_lambda": 1.0,                     # vending machines broken per player per sector
	&"vending_bb": Vector2i(10, 40),
	&"spend_frac": 0.7,                         # share of the balance spent at each breather / before bosses
	&"time_jitter": 0.15,
}

var params: Dictionary = DEFAULT_PARAMS.duplicate(true)


# ================================================================ simulation

## Simulates one match. Returns {players, mode, minutes, failed, segments:[{ckpt, wiped, spend_after,
## per:[{kills:PackedInt32Array(20) idx=type*2+wp, assists:PackedInt32Array(10), pay:{key:count}, flat:int}]}]}.
func simulate_match(mode: StringName, players: int, seed: int) -> Dictionary:
	players = clampi(players, 1, 5)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([String(mode), players, seed, 7919])
	var plan: Array = MODES.get(mode, MODES[&"full"])
	var pi := players - 1
	var skill := clampf(1.0 + rng.randfn(0.0, float(params[&"team_skill_sigma"])), 0.6, 1.5)
	var share := PackedFloat32Array()
	var sv: Vector2 = params[&"player_share"]
	for i in players:
		share.append(rng.randf_range(sv.x, sv.y))
	var t := 0.0
	var sector_idx := 0
	var stops := 0
	var raid_clock := -1.0   # <0: raids not started
	var raid_interval := Scaling.get_value(&"raid_interval_sec", players) / 60.0
	var segments: Array = []
	var failed := false
	for seg_def in plan:
		var kind: StringName = seg_def[&"kind"]
		var seg := _new_segment(players, seg_def.get(&"ckpt", &""))
		var dur: float = float(seg_def[&"min"])
		if kind == &"sector" or kind == &"mid" or kind == &"final":
			dur *= 1.0 + rng.randf_range(-1.0, 1.0) * float(params[&"time_jitter"])
		if kind == &"sector":
			if sector_idx >= 1 and raid_clock < 0.0:
				raid_clock = 0.0
			if rng.randf() < float(params[&"wipe_p_sector"][pi]):
				seg[&"wiped"] = true
				dur += float(params[&"wipe_extra_min"])
			var turnover := rng.randf_range(params[&"turnover_min"].x, params[&"turnover_min"].y)
			_sim_kills(seg, rng, players, share, skill, t, dur, turnover, false)
			# Objectives (3 per sector, all needed for the capture).
			for o in 3:
				_pay_all(seg, &"objective")
				if rng.randf() < float(params[&"squirrel_obj_p"]):
					for c in int(params[&"squirrel_cores"]):
						var who := rng.randi_range(0, players - 1)
						_pay_one(seg, who, &"squirrel_core")
			_pay_all(seg, &"sector")
			var r := rng.randf()
			var rp: Array = params[&"rest_stop_p"]
			var caps := 0 if r < float(rp[0]) else (1 if r < float(rp[0]) + float(rp[1]) else 2)
			for c in caps:
				_pay_all(seg, &"rest_stop")
			stops += caps
			if rng.randf() < float(params[&"no_down_p"][pi]) and not seg[&"wiped"]:
				_pay_all(seg, &"no_down")
			for i in players:
				var n := _poisson(rng, float(params[&"vending_lambda"]))
				for k in n:
					seg[&"per"][i][&"flat"] += rng.randi_range(params[&"vending_bb"].x, params[&"vending_bb"].y)
			stops = _tick_raids(seg, rng, raid_clock, dur, raid_interval, stops)
			if raid_clock >= 0.0:
				raid_clock = fmod(raid_clock + dur, raid_interval)
			sector_idx += 1
			seg[&"spend_after"] = true
		elif kind == &"breather":
			stops = _tick_raids(seg, rng, raid_clock, dur, raid_interval, stops)
			if raid_clock >= 0.0:
				raid_clock = fmod(raid_clock + dur, raid_interval)
			seg[&"spend_after"] = true
		elif kind == &"mid" or kind == &"final":
			if rng.randf() < float(params[&"boss_wipe_p"][pi]):
				seg[&"wiped"] = true
				if mode == &"dead":
					failed = true
				else:
					dur += float(params[&"boss_retake_extra_min"])
			_sim_kills(seg, rng, players, share, skill, t, dur * (0.5 if failed else 1.0), 1.0, true)
			if not failed:
				_pay_all(seg, &"boss" if kind == &"mid" else &"final_boss")
			seg[&"spend_after"] = true
		t += dur
		segments.append(seg)
		if failed:
			break
	return {&"players": players, &"mode": mode, &"minutes": t, &"failed": failed, &"segments": segments}


func _new_segment(players: int, ckpt) -> Dictionary:
	var per: Array = []
	for i in players:
		var k := PackedInt32Array(); k.resize(TYPES.size() * 2); k.fill(0)
		var a := PackedInt32Array(); a.resize(TYPES.size()); a.fill(0)
		per.append({&"kills": k, &"assists": a, &"pay": {}, &"flat": 0})
	return {&"ckpt": StringName(ckpt), &"wiped": false, &"spend_after": false, &"per": per}


func _pay_all(seg: Dictionary, key: StringName) -> void:
	for i in (seg[&"per"] as Array).size():
		_pay_one(seg, i, key)


func _pay_one(seg: Dictionary, i: int, key: StringName) -> void:
	var pay: Dictionary = seg[&"per"][i][&"pay"]
	pay[key] = int(pay.get(key, 0)) + 1


## Raids from sector B on, one per Scaling raid interval while a sector/breather runs, 70% defended.
func _tick_raids(seg: Dictionary, rng: RandomNumberGenerator, clock: float, dur: float, interval: float, stops: int) -> int:
	if clock < 0.0:
		return stops
	var n := int(floor((clock + dur) / interval))
	for k in n:
		if stops <= 0:
			break
		if rng.randf() < float(params[&"raid_success"]):
			_pay_all(seg, &"raid")
		else:
			stops -= 1
	return stops


func _comp(tm: float) -> PackedFloat32Array:
	var f := clampf(tm / COMP_LATE_MIN, 0.0, 1.0)
	var out := PackedFloat32Array()
	var s := 0.0
	for i in TYPES.size():
		var w := lerpf(COMP_EARLY[i], COMP_LATE[i], f)
		out.append(w)
		s += w
	for i in out.size():
		out[i] /= s
	return out


static func _avg_points(comp: PackedFloat32Array) -> float:
	var s := 0.0
	for i in comp.size():
		s += comp[i] * float(POINTS[i])
	return s


func _sim_kills(seg: Dictionary, rng: RandomNumberGenerator, players: int, share: PackedFloat32Array,
		skill: float, t0: float, dur: float, turnover: float, boss: bool) -> void:
	var step: float = params[&"step_min"]
	var sb := Scaling.get_value(&"spawn_budget", players)
	var max_en := Scaling.get_value(&"max_enemies", players)
	var share_sum := 0.0
	for w in share:
		share_sum += w
	var wp_share: float = params[&"weakpoint_share"]
	var ap: float = float(params[&"assist_p"][players - 1])
	var per: Array = seg[&"per"]
	var done := 0.0
	var team_c := PackedFloat32Array(); team_c.resize(TYPES.size())
	while done < dur - 0.0001:
		var dt := minf(step, dur - done)
		var tm := t0 + done + dt * 0.5
		var comp := _comp(tm)
		var avg := _avg_points(comp)
		var cap := float(players) * float(params[&"kill_cap_pts"]) * (1.0 + float(params[&"gear_growth"]) * tm) * skill
		var rate := 0.0
		if boss:
			rate = minf(float(params[&"boss_add_pts"]) * Scaling.get_value(&"boss_adds", players), cap)
		else:
			var alive := minf((40.0 + 12.0 * tm) * sb, max_en * avg)
			rate = minf(alive / turnover, cap)
		var team_kills := rate * dt / avg
		# Per-player kills by type, then assists from teammates' kills.
		team_c.fill(0.0)
		var own: Array = []
		for i in players:
			var n_i := team_kills * share[i] / share_sum
			var row := PackedInt32Array(); row.resize(TYPES.size())
			var kills: PackedInt32Array = per[i][&"kills"]
			for ty in TYPES.size():
				var c := _sround(rng, n_i * comp[ty])
				row[ty] = c
				team_c[ty] += c
				if c > 0:
					var wp := mini(c, _sround(rng, float(c) * wp_share))
					kills[ty * 2 + 1] += wp
					kills[ty * 2] += c - wp
			per[i][&"kills"] = kills
			own.append(row)
		if players > 1:
			for j in players:
				var assists: PackedInt32Array = per[j][&"assists"]
				var row_j: PackedInt32Array = own[j]
				for ty in TYPES.size():
					var others := team_c[ty] - float(row_j[ty])
					if others > 0.0:
						assists[ty] += _sround(rng, others * ap)
				per[j][&"assists"] = assists
		done += dt


static func _sround(rng: RandomNumberGenerator, x: float) -> int:
	var f := floorf(x)
	return int(f) + (1 if rng.randf() < x - f else 0)


static func _poisson(rng: RandomNumberGenerator, lam: float) -> int:
	var l := exp(-lam)
	var k := 0
	var p := 1.0
	while true:
		p *= rng.randf()
		if p <= l:
			return k
		k += 1
	return k


# ================================================================ evaluation

## Turns a simulated match into BB per player with the given table (exact Economy rounding).
## Returns {per:[{ckpt:{name:earned}, earned, penalty, kills, kill_bb, final_balance}], failed, minutes}.
func evaluate(match: Dictionary, payouts: Dictionary = Economy.PAYOUTS, kill_mult: float = Economy.KILL_BB_MULT) -> Dictionary:
	var players: int = match[&"players"]
	var kr := PackedInt32Array()
	var ar := PackedInt32Array()
	for ty in TYPES.size():
		var base: int = Economy.BOUNTIES[TYPES[ty]]
		kr.append(Economy.kill_reward(base, false, players, kill_mult))
		kr.append(Economy.kill_reward(base, true, players, kill_mult))
		ar.append(Economy.assist_reward(base, players, kill_mult))
	var spend_frac: float = params[&"spend_frac"]
	var out: Array = []
	for i in players:
		var bal := Economy.STARTING_BB
		var earned := 0
		var penalty := 0
		var kills := 0
		var kill_bb := 0
		var ck := {}
		for seg in match[&"segments"]:
			var p: Dictionary = seg[&"per"][i]
			var e := int(p[&"flat"])
			var k: PackedInt32Array = p[&"kills"]
			var a: PackedInt32Array = p[&"assists"]
			var kb := 0
			for x in k.size():
				kb += k[x] * kr[x]
				kills += k[x]
			for x in a.size():
				kb += a[x] * ar[x]
			e += kb
			kill_bb += kb
			var pay: Dictionary = p[&"pay"]
			for key in pay.keys():
				e += int(pay[key]) * int(payouts.get(key, 0))
			if seg[&"wiped"]:
				var take := floori(float(bal + e / 2) * Economy.WIPE_PENALTY_FRAC)
				penalty += take
				bal -= take
			bal += e
			earned += e
			if seg[&"spend_after"]:
				bal -= floori(float(bal) * spend_frac)
			if seg[&"ckpt"] != &"":
				ck[seg[&"ckpt"]] = earned
		out.append({&"ckpt": ck, &"earned": earned, &"penalty": penalty, &"kills": kills,
			&"kill_bb": kill_bb, &"final_balance": bal})
	return {&"per": out, &"failed": match[&"failed"], &"minutes": match[&"minutes"]}


static func percentile(values: Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var v := values.duplicate()
	v.sort()
	var pos := clampf(q, 0.0, 1.0) * float(v.size() - 1)
	var lo := int(floor(pos))
	var hi := mini(lo + 1, v.size() - 1)
	return lerpf(float(v[lo]), float(v[hi]), pos - float(lo))


## Simulates `seeds` matches and summarises per-player samples (every player of every match is one sample).
## Checkpoint percentiles only include runs that reached the checkpoint.
func run_mode(mode: StringName, players: int, seeds: int, payouts: Dictionary = Economy.PAYOUTS,
		kill_mult: float = Economy.KILL_BB_MULT, base_seed: int = 1) -> Dictionary:
	var samples := {}
	for c in CHECKPOINT_ORDER:
		samples[c] = []
	var kill_share: Array = []
	var penalties: Array = []
	var kills: Array = []
	var minutes: Array = []
	var fails := 0
	for s in seeds:
		var m := simulate_match(mode, players, base_seed + s)
		var ev := evaluate(m, payouts, kill_mult)
		if ev[&"failed"]:
			fails += 1
		minutes.append(ev[&"minutes"])
		for p in ev[&"per"]:
			for c in (p[&"ckpt"] as Dictionary).keys():
				samples[c].append(p[&"ckpt"][c])
			if not ev[&"failed"]:
				kill_share.append(float(p[&"kill_bb"]) / maxf(1.0, float(p[&"earned"])))
				penalties.append(p[&"penalty"])
				kills.append(p[&"kills"])
	var cps := {}
	for c in CHECKPOINT_ORDER:
		var arr: Array = samples[c]
		if arr.is_empty():
			continue
		cps[c] = {&"p10": percentile(arr, 0.1), &"p50": percentile(arr, 0.5), &"p90": percentile(arr, 0.9), &"n": arr.size()}
	return {
		&"mode": mode, &"players": players, &"seeds": seeds, &"checkpoints": cps,
		&"kill_share_p50": percentile(kill_share, 0.5), &"penalty_p50": percentile(penalties, 0.5),
		&"penalty_p90": percentile(penalties, 0.9), &"kills_p50": percentile(kills, 0.5),
		&"minutes_p50": percentile(minutes, 0.5), &"fail_rate": float(fails) / float(maxi(1, seeds)),
	}


## Markdown table: rows = mode × players, columns = checkpoint p10/p50/p90.
func format_table(modes: Array, seeds: int, payouts: Dictionary = Economy.PAYOUTS, kill_mult: float = Economy.KILL_BB_MULT) -> String:
	var lines: PackedStringArray = []
	lines.append("| Mode | P | Sector A p10/p50/p90 | Pre-mid p10/p50/p90 | After mid p50 | Pre-final p50 | Total p10/p50/p90 | Kill share | Kills p50 | Wipe loss p50/p90 | Min p50 | Fail |")
	lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|")
	for mode in modes:
		for pl in range(1, 6):
			var r := run_mode(mode, pl, seeds, payouts, kill_mult)
			var c: Dictionary = r[&"checkpoints"]
			lines.append("| %s | %d | %s | %s | %s | %s | %s | %d%% | %d | %d/%d | %.1f | %d%% |" % [
				mode, pl, _tri(c, &"sector_a"), _tri(c, &"pre_mid"), _one(c, &"after_mid"), _one(c, &"pre_final"),
				_tri(c, &"total"), roundi(r[&"kill_share_p50"] * 100.0), roundi(r[&"kills_p50"]),
				roundi(r[&"penalty_p50"]), roundi(r[&"penalty_p90"]), r[&"minutes_p50"], roundi(r[&"fail_rate"] * 100.0)])
	return "\n".join(lines)


static func _tri(c: Dictionary, k: StringName) -> String:
	if not c.has(k):
		return "-"
	return "%d / %d / %d" % [roundi(c[k][&"p10"]), roundi(c[k][&"p50"]), roundi(c[k][&"p90"])]


static func _one(c: Dictionary, k: StringName) -> String:
	if not c.has(k):
		return "-"
	return "%d" % roundi(c[k][&"p50"])


# ================================================================ tuning

## Coarse grid search on MEAN earnings (linear in the payout values) for Full Semester, 1–5 players.
## Payout groups: s scales objective/sector/rest_stop/no_down (GDD ratios), r scales raid, plus mid-boss M,
## final boss F and kill multiplier k. Returns the best candidates (unrounded). Verify medians with run_mode().
func tune(seeds: int = 60, top: int = 5, opts: Dictionary = {}) -> Array:
	var gdd := {&"objective": 250.0, &"sector": 600.0, &"rest_stop": 300.0, &"no_down": 250.0, &"raid": 200.0}
	var targets := [1800.0, 4000.0, 7000.0]
	var ckeys: Array[StringName] = [&"sector_a", &"pre_mid", &"total"]
	# means[pl][ck] = {kb1: kill BB at k=1 (exact rounding at k=1 is not linear, so we sample k), counts}
	var means := []
	var ks: Array[float] = []
	for i in range(4, 21):
		ks.append(float(i) * 0.05)
	if opts.has(&"k"):
		ks.assign(opts[&"k"])
	var mids: Array = opts.get(&"mid", [1500.0, 1250.0, 1000.0])
	var fins: Array = opts.get(&"fin", [0.0, 250.0, 500.0])
	for pl in range(1, 6):
		var acc := {}
		var n := 0
		var matches: Array = []
		for s in seeds:
			matches.append(simulate_match(&"full", pl, 1000 + s))
		# Per checkpoint, mean count per payout key + mean flat; mean kill BB per k value (exact rounding).
		for c in ckeys:
			acc[c] = {&"cnt": {}, &"flat": 0.0, &"kb": []}
			(acc[c][&"kb"] as Array).resize(ks.size()); (acc[c][&"kb"] as Array).fill(0.0)
		var zero := {}
		for k in PAYOUT_KEYS:
			zero[k] = 0
		for m in matches:
			if m[&"failed"]:
				continue
			for ki in ks.size():
				var ev := evaluate(m, zero, ks[ki])
				for p in ev[&"per"]:
					for c in ckeys:
						acc[c][&"kb"][ki] += float(p[&"ckpt"].get(c, 0))
			# Counts (kill_mult irrelevant here).
			for i in pl:
				n += 1
				var cum_cnt := {}
				var cum_flat := 0.0
				for seg in m[&"segments"]:
					var pp: Dictionary = seg[&"per"][i]
					for key in (pp[&"pay"] as Dictionary).keys():
						cum_cnt[key] = int(cum_cnt.get(key, 0)) + int(pp[&"pay"][key])
					cum_flat += float(pp[&"flat"])
					if seg[&"ckpt"] in ckeys:
						var a: Dictionary = acc[seg[&"ckpt"]]
						for key in cum_cnt.keys():
							a[&"cnt"][key] = float(a[&"cnt"].get(key, 0.0)) + float(cum_cnt[key])
						a[&"flat"] += cum_flat
		# kill BB above includes flat (vending/squirrels at zero payouts? squirrel is a payout key -> 0); flat included.
		for c in ckeys:
			var a: Dictionary = acc[c]
			for key in a[&"cnt"].keys():
				a[&"cnt"][key] /= float(n)
			a[&"flat"] /= float(n)
			for ki in ks.size():
				a[&"kb"][ki] /= float(n)
		means.append(acc)
	var results: Array = []
	for ki in ks.size():
		var k := ks[ki]
		for si in range(4, 25):
			var s := float(si) * 0.05
			for ri in range(2, 7):
				var r := float(ri) * 0.25
				for mid in mids:
					for fin in fins:
						var pay := {
							&"objective": gdd[&"objective"] * s, &"sector": gdd[&"sector"] * s,
							&"rest_stop": gdd[&"rest_stop"] * s, &"no_down": gdd[&"no_down"] * s,
							&"raid": gdd[&"raid"] * r, &"boss": mid, &"final_boss": fin,
							&"squirrel_core": float(Economy.PAYOUTS[&"squirrel_core"]),
						}
						var err := 0.0
						var worst := 0.0
						for pl in 5:
							for ci in 3:
								var a: Dictionary = means[pl][ckeys[ci]]
								# kb already contains flat (vending) because evaluate adds flat.
								var v: float = a[&"kb"][ki]
								for key in a[&"cnt"].keys():
									v += float(a[&"cnt"][key]) * float(pay.get(key, 0.0))
								var rel: float = v / targets[ci] - 1.0
								err += rel * rel
								worst = maxf(worst, absf(rel))
						var reg := 0.02 * ((1.0 - s) * (1.0 - s) + 0.5 * (1.0 - r) * (1.0 - r) + pow((1500.0 - mid) / 1500.0, 2.0)) \
							+ 0.01 * (1.0 - k) * (1.0 - k)
						results.append({&"err": err + reg, &"worst": worst, &"k": k, &"s": s, &"r": r, &"mid": mid, &"final": fin})
	results.sort_custom(func(x, y): return x[&"err"] < y[&"err"])
	return results.slice(0, top)
