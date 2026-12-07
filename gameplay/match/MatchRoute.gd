extends RefCounted
## Pure, deterministic route builder (no class_name; preload this file).
##
##   MatchRoute.build(mode, seed, defs := {}) -> Dictionary
##     {mode, seed, sectors:Array[StringName], mid_boss:StringName, mid_boss_2:StringName, final_boss:StringName,
##      steps:Array[{kind:&"sector"|&"boss", id:StringName, index:int, final:bool, arena:Vector3}]}
##
## Rules (GDD §5 + team brief):
##   short = 2 sectors + final union_mainframe
##   full  = 3 sectors, mid-boss after sector 2, final carillon_overlord
##   dead  = 4 sectors, mid-boss after sector 2, 2nd mid-boss after sector 3, final carillon_overlord
##   pool S1,S3,S4,S5,S6,S7; at least one of S4/S5; S6 never first; nearest-neighbour order from the hub.
##   mid-boss = a boss bordering the visited route (preferring the sectors before it), else seeded random.
## `defs` (optional) lets SectorDefs override centres / boss ids / arenas:
##   {sectors:{id:{center:Vector3, boss_ids:Array}}, bosses:{boss_id:{arena:Vector3, name:String}}}

const POOL: Array[StringName] = [&"S1", &"S3", &"S4", &"S5", &"S6", &"S7"]
const RES_HALLS: Array[StringName] = [&"S4", &"S5"]
const NEVER_FIRST: StringName = &"S6"
const HUB: Vector3 = Vector3(0.0, 0.0, 10.0)

## Approximate sector centres in the repo frame (Bell Tower origin, +X east, -Z north), from real lat/lon.
const SECTOR_CENTERS: Dictionary = {
	&"S1": Vector3(-10.0, 0.0, -290.0),   # Engineering Mall (Fountain .. Armstrong)
	&"S2": Vector3(0.0, 0.0, 10.0),       # Academic Core (hub)
	&"S3": Vector3(260.0, 0.0, 280.0),    # PMU / State St
	&"S4": Vector3(-500.0, 0.0, -400.0),  # Ford / Wiley / Tark / Cary
	&"S5": Vector3(-820.0, 0.0, 230.0),   # Earhart / Hillenbrand / Meredith / Harrison / Shreve
	&"S6": Vector3(-290.0, 0.0, -760.0),  # Ross-Ade / Mackey
	&"S7": Vector3(-520.0, 0.0, 30.0),    # Windsor / Honors / Shealy / Duhme
}

const SECTOR_NAMES: Dictionary = {
	&"S1": "Engineering Mall", &"S2": "Academic Core", &"S3": "Union & State St",
	&"S4": "North Res Halls", &"S5": "Southwest Res Halls", &"S6": "Athletics District", &"S7": "West Quad",
}

## Sector -> bordering landmark bosses.
const SECTOR_BOSSES: Dictionary = {
	&"S1": [&"hydra_pump", &"apollo_mech"],
	&"S2": [&"phantom_elliott", &"carillon_overlord"],
	&"S3": [&"union_mainframe"],
	&"S4": [],
	&"S5": [],
	&"S6": [&"gridiron_juggernaut"],
	&"S7": [&"phantom_elliott"],
}

const MID_BOSS_FALLBACK: Array[StringName] = [&"hydra_pump", &"apollo_mech", &"gridiron_juggernaut", &"phantom_elliott"]
const MID_BOSS_ALLOWED: Array[StringName] = [&"hydra_pump", &"apollo_mech", &"gridiron_juggernaut", &"phantom_elliott", &"union_mainframe"]

const BOSS_ARENAS: Dictionary = {
	&"hydra_pump": Vector3(30.0, 0.0, -148.0),          # Engineering Fountain
	&"apollo_mech": Vector3(-70.0, 0.0, -413.0),        # Armstrong Hall
	&"gridiron_juggernaut": Vector3(-366.0, 0.0, -806.0),  # Ross-Ade
	&"phantom_elliott": Vector3(-79.0, 0.0, -58.0),     # Elliott Hall
	&"union_mainframe": Vector3(260.0, 0.0, 286.0),     # PMU
	&"carillon_overlord": Vector3(0.0, 0.0, 0.0),       # Bell Tower
}

const BOSS_NAMES: Dictionary = {
	&"hydra_pump": "Hydra Pump", &"apollo_mech": "Apollo Mech", &"gridiron_juggernaut": "Gridiron Juggernaut",
	&"phantom_elliott": "Phantom of Elliott", &"union_mainframe": "Union Mainframe", &"carillon_overlord": "Carillon Overlord",
}

const MODE_SECTORS: Dictionary = {&"short": 2, &"full": 3, &"dead": 4}


static func normalize_mode(mode: Variant) -> StringName:
	var m: StringName = StringName(str(mode).to_lower())
	if MODE_SECTORS.has(m):
		return m
	match String(m):
		"short_shift", "shortshift":
			return &"short"
		"full_semester", "semester":
			return &"full"
		"dead_week", "deadweek", "hard":
			return &"dead"
	return &"full"


static func sector_count(mode: StringName) -> int:
	return int(MODE_SECTORS.get(normalize_mode(mode), 3))


static func has_mid_boss(mode: StringName) -> bool:
	return normalize_mode(mode) != &"short"


static func has_second_mid_boss(mode: StringName) -> bool:
	return normalize_mode(mode) == &"dead"


static func final_boss_for(mode: StringName) -> StringName:
	return &"union_mainframe" if normalize_mode(mode) == &"short" else &"carillon_overlord"


static func center_of(id: StringName, defs: Dictionary = {}) -> Vector3:
	var sd: Dictionary = defs.get("sectors", {})
	if sd.has(id):
		var c: Variant = (sd[id] as Dictionary).get("center", null)
		if c is Vector3:
			return c
		if c is Vector2:
			return Vector3((c as Vector2).x, 0.0, (c as Vector2).y)
	return SECTOR_CENTERS.get(id, HUB)


static func bosses_of(id: StringName, defs: Dictionary = {}) -> Array:
	var sd: Dictionary = defs.get("sectors", {})
	if sd.has(id) and (sd[id] as Dictionary).has("boss_ids"):
		var out: Array = []
		for b: Variant in (sd[id] as Dictionary)["boss_ids"]:
			out.append(StringName(str(b)))
		return out
	return (SECTOR_BOSSES.get(id, []) as Array).duplicate()


static func arena_of(boss_id: StringName, defs: Dictionary = {}) -> Vector3:
	var bd: Dictionary = defs.get("bosses", {})
	if bd.has(boss_id):
		var a: Variant = (bd[boss_id] as Dictionary).get("arena", null)
		if a is Vector3:
			return a
		if a is Vector2:
			return Vector3((a as Vector2).x, 0.0, (a as Vector2).y)
	return BOSS_ARENAS.get(boss_id, HUB)


static func boss_name(boss_id: StringName, defs: Dictionary = {}) -> String:
	var bd: Dictionary = defs.get("bosses", {})
	if bd.has(boss_id) and (bd[boss_id] as Dictionary).has("name"):
		return str((bd[boss_id] as Dictionary)["name"])
	return str(BOSS_NAMES.get(boss_id, String(boss_id).capitalize()))


static func sector_name(id: StringName) -> String:
	return str(SECTOR_NAMES.get(id, String(id)))


## Picks `n` distinct sectors from the pool with the seeded rng, guaranteeing at least one of S4/S5.
static func pick_sectors(n: int, rng: RandomNumberGenerator) -> Array:
	n = clampi(n, 1, POOL.size())
	var bag: Array = []
	for s: StringName in POOL:
		bag.append(s)
	# Fisher-Yates with the seeded rng (Array.shuffle uses the global rng, which is not deterministic).
	for i: int in range(bag.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = bag[i]
		bag[i] = bag[j]
		bag[j] = t
	var chosen: Array = bag.slice(0, n)
	var has_res: bool = false
	for s: Variant in chosen:
		if s in RES_HALLS:
			has_res = true
	if not has_res:
		var res: StringName = RES_HALLS[rng.randi_range(0, RES_HALLS.size() - 1)]
		chosen[rng.randi_range(0, chosen.size() - 1)] = res
	return chosen


## Greedy nearest-neighbour ordering starting at the hub. S6 is never first.
static func order_nearest(sectors: Array, defs: Dictionary = {}, start: Vector3 = HUB) -> Array:
	var left: Array = sectors.duplicate()
	var out: Array = []
	var cur: Vector3 = start
	while not left.is_empty():
		var best_i: int = -1
		var best_d: float = INF
		for i: int in left.size():
			var id: StringName = left[i]
			if out.is_empty() and id == NEVER_FIRST and left.size() > 1:
				continue
			var d: float = _flat_dist(cur, center_of(id, defs))
			# Ties broken by id for determinism.
			if d < best_d - 0.001 or (absf(d - best_d) <= 0.001 and best_i >= 0 and String(id) < String(left[best_i])):
				best_d = d
				best_i = i
		var pick: StringName = left[best_i]
		left.remove_at(best_i)
		out.append(pick)
		cur = center_of(pick, defs)
	return out


static func pick_mid_boss(ordered: Array, rng: RandomNumberGenerator, defs: Dictionary = {}, final_boss: StringName = &"carillon_overlord") -> StringName:
	# Prefer bosses bordering the sectors cleared before the mid-boss (first two), then the whole route.
	var tiers: Array = [ordered.slice(0, mini(2, ordered.size())), ordered]
	for tier: Array in tiers:
		var cands: Array = []
		for sid: Variant in tier:
			for b: Variant in bosses_of(StringName(str(sid)), defs):
				var bid := StringName(str(b))
				if bid in MID_BOSS_ALLOWED and bid != final_boss and not (bid in cands):
					cands.append(bid)
		if not cands.is_empty():
			cands.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
			return cands[rng.randi_range(0, cands.size() - 1)]
	return MID_BOSS_FALLBACK[rng.randi_range(0, MID_BOSS_FALLBACK.size() - 1)]


## Dead Week 2nd mid-boss: an unused boss bordering the first three sectors, then the whole route,
## else the unused allowed boss whose arena is closest to sector 3 (seeded among ties).
static func pick_second_mid_boss(ordered: Array, rng: RandomNumberGenerator, defs: Dictionary, used: Array) -> StringName:
	var tiers: Array = [ordered.slice(0, mini(3, ordered.size())), ordered]
	for tier: Array in tiers:
		var cands: Array = []
		for sid: Variant in tier:
			for b: Variant in bosses_of(StringName(str(sid)), defs):
				var bid := StringName(str(b))
				if bid in MID_BOSS_ALLOWED and not (bid in used) and not (bid in cands):
					cands.append(bid)
		if not cands.is_empty():
			cands.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
			return cands[rng.randi_range(0, cands.size() - 1)]
	var ref: Vector3 = center_of(StringName(str(ordered[mini(2, ordered.size() - 1)])), defs) if not ordered.is_empty() else HUB
	var best: StringName = &""
	var best_d: float = INF
	for bid: StringName in MID_BOSS_ALLOWED:
		if bid in used:
			continue
		var d: float = _flat_dist(ref, arena_of(bid, defs))
		if d < best_d - 0.001 or (absf(d - best_d) <= 0.001 and String(bid) < String(best)):
			best_d = d
			best = bid
	return best


static func build(mode: Variant, seed: int, defs: Dictionary = {}) -> Dictionary:
	var m: StringName = normalize_mode(mode)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(seed), "boiler_down_route"])
	var chosen: Array = pick_sectors(sector_count(m), rng)
	var ordered: Array = order_nearest(chosen, defs)
	var final_boss: StringName = final_boss_for(m)
	var mid: StringName = &""
	if has_mid_boss(m):
		mid = pick_mid_boss(ordered, rng, defs, final_boss)
	var mid2: StringName = &""
	if has_second_mid_boss(m):
		mid2 = pick_second_mid_boss(ordered, rng, defs, [mid, final_boss])
	var steps: Array = []
	for i: int in ordered.size():
		steps.append({"kind": &"sector", "id": ordered[i], "index": steps.size(), "final": false,
			"arena": center_of(ordered[i], defs)})
		if i == 1 and mid != &"":
			steps.append({"kind": &"boss", "id": mid, "index": steps.size(), "final": false, "arena": arena_of(mid, defs)})
		if i == 2 and mid2 != &"":
			steps.append({"kind": &"boss", "id": mid2, "index": steps.size(), "final": false, "arena": arena_of(mid2, defs)})
	steps.append({"kind": &"boss", "id": final_boss, "index": steps.size(), "final": true, "arena": arena_of(final_boss, defs)})
	return {"mode": m, "seed": int(seed), "sectors": ordered, "mid_boss": mid, "mid_boss_2": mid2, "final_boss": final_boss, "steps": steps}


## Validates a built route; returns [] if fine, else a list of human-readable problems.
static func validate(route: Dictionary) -> Array:
	var errs: Array = []
	var m: StringName = route.get("mode", &"full")
	var secs: Array = route.get("sectors", [])
	if secs.size() != sector_count(m):
		errs.append("sector count %d != %d" % [secs.size(), sector_count(m)])
	var seen: Dictionary = {}
	var has_res: bool = false
	for s: Variant in secs:
		if seen.has(s):
			errs.append("duplicate sector %s" % s)
		seen[s] = true
		if not (s in POOL):
			errs.append("sector %s not in pool" % s)
		if s in RES_HALLS:
			has_res = true
	if not has_res:
		errs.append("no res hall sector (S4/S5)")
	if not secs.is_empty() and secs[0] == NEVER_FIRST:
		errs.append("S6 is first")
	var steps: Array = route.get("steps", [])
	if steps.is_empty() or not bool((steps[steps.size() - 1] as Dictionary).get("final", false)):
		errs.append("last step is not the final boss")
	elif (steps[steps.size() - 1] as Dictionary).get("id") != final_boss_for(m):
		errs.append("wrong final boss")
	if has_mid_boss(m):
		if steps.size() < 3 or (steps[2] as Dictionary).get("kind") != &"boss":
			errs.append("mid-boss is not after sector 2")
		elif (steps[2] as Dictionary).get("id") == final_boss_for(m):
			errs.append("mid-boss equals final boss")
	if has_second_mid_boss(m):
		if steps.size() < 5 or (steps[4] as Dictionary).get("kind") != &"boss" or bool((steps[4] as Dictionary).get("final", false)):
			errs.append("2nd mid-boss is not after sector 3")
		elif (steps[4] as Dictionary).get("id") == final_boss_for(m) or (steps.size() >= 3 and (steps[4] as Dictionary).get("id") == (steps[2] as Dictionary).get("id")):
			errs.append("2nd mid-boss repeats another boss")
	return errs


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
