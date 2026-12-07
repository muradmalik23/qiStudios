extends RefCounted
## Pellets behavior (worker C): Cryo-12 LN2 Scattergun "The Ice Cream Maker" (+ any generic pellet def).
## Contract: entities/weapons/WEAPONS_CONTRACT.md §4. All numbers come from stats (data/weapons/defs/*.json).
##  - `pellets` seeded rays (shot_seed: predict and server draw the same pattern), `damage` per pellet, range_m, spread.
##  - Damage is summed per (target, weakpoint) and dealt once per group (EnemyBase applies the weakpoint mult),
##    with no_event; the context then reports ONE damage_dealt per enemy per shot (BC.report_dealt).
##  - Each pellet that connects adds `cryo_per_pellet` cryo stacks (EnemyBase goes BRITTLE at `brittle_stacks`).
##    Damage is dealt BEFORE the stacks, and cryo damage never shatters (EnemyBase's 3x shatter is for kinetic hits).
##  - Senior "Brain Freeze": weakpoint pellets add `weakpoint_cryo_per_pellet` stacks each.
##  - Grad "Ice Cream Social": killing an enemy that was BRITTLE releases a `nova_radius` m frost nova that adds
##    `nova_stacks` to every enemy in range.

const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
const FX := preload("res://entities/weapons/fx/WeaponFX.gd")

const COL_FROST := Color(0.75, 0.94, 1.0)
const COL_FROST_DEEP := Color(0.35, 0.78, 0.98)
const COL_FOG := Color(0.92, 0.97, 1.0, 0.55)
const PUMP_DELAY_SEC := 0.32


static func _dtype(stats: Dictionary) -> StringName:
	var t: String = String(stats.get("damage_type", "kinetic"))
	return StringName(t if t != "" else "kinetic")


static func _range(stats: Dictionary) -> float:
	var r: float = BC.sf(stats, "range_m", 0.0)
	return r if r > 0.0 else 24.0


static func _count(stats: Dictionary) -> int:
	return maxi(1, int(BC.sf(stats, "pellets", 8.0)))


static func _is_cryo(stats: Dictionary) -> bool:
	return _dtype(stats) == &"cryo" or BC.param(stats, "cryo_per_pellet", null) != null


static func _col(stats: Dictionary) -> Color:
	return BC.color(stats, "color", COL_FROST)


## Deterministic pellet directions for this shot (identical on shooter + host).
static func pellet_dirs(stats: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = BC.shot_seed(origin, dir, params)
	var spread: float = BC.effective_spread(stats, params)
	var out: Array = []
	var n: int = _count(stats)
	for i: int in range(n):
		# pellet 0 flies dead-centre so a careful shot always lands something
		out.append(dir.normalized() if i == 0 else BC.spread_dir(dir, spread, rng))
	return out


# =============================================================================== server

static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	if not origin.is_finite() or not dir.is_finite() or dir.length_squared() < 1e-8:
		return {"ok": false}
	var dmg: float = BC.sf(stats, "damage", 0.0)
	var dtype: StringName = _dtype(stats)
	var range_m: float = _range(stats)
	var cryo: bool = _is_cryo(stats)
	var per_pellet: float = BC.pf(stats, "cryo_per_pellet", 1.0) if cryo else 0.0
	var wp_per_pellet: float = per_pellet
	if cryo and BC.has_perk(stats, "senior"):
		wp_per_pellet = BC.perk_pf(stats, "senior", "weakpoint_cryo_per_pellet", per_pellet)

	var groups: Dictionary = {}   # "iid:wp" -> {target, wp, count, pos, wp_area}
	var order: Array = []
	var ends: Array = []
	var impacts: Array = []
	for dv: Variant in pellet_dirs(stats, origin, dir, params):
		var pd: Vector3 = dv
		var h: Dictionary = BC.ray(ctx, origin, pd, range_m)
		var end: Vector3 = origin + pd * range_m
		if bool(h.get("hit", false)):
			end = h.get("position", end)
			var normal: Vector3 = h.get("normal", -pd)
			var t: Node = h.get("target", null) as Node
			if t != null and is_instance_valid(t) and not BC.is_dead(t):
				var wp: bool = bool(h.get("weakpoint", false))
				var key: String = "%d:%d" % [t.get_instance_id(), 1 if wp else 0]
				if not groups.has(key):
					groups[key] = {"target": t, "wp": wp, "count": 0, "pos": end, "wp_area": h.get("wp_area", null)}
					order.append(key)
				groups[key]["count"] = int(groups[key]["count"]) + 1
				impacts.append(BC.impact_rec(end, normal, BC.hit_kind(t, wp)))
			else:
				impacts.append(BC.impact_rec(end, normal, "world"))
		ends.append(end)

	# Brittle snapshot BEFORE any damage (Ice Cream Social needs "was brittle when it died").
	var was_brittle: Dictionary = {}
	var stacks_for: Dictionary = {}   # iid -> stacks
	for key: String in order:
		var g: Dictionary = groups[key]
		var t: Node = g["target"]
		var iid: int = t.get_instance_id()
		was_brittle[iid] = BC.is_brittle(t)
		var per: float = wp_per_pellet if bool(g["wp"]) else per_pellet
		stacks_for[iid] = float(stacks_for.get(iid, 0.0)) + per * float(int(g["count"]))

	var fx: Dictionary = {"ok": true, "origin": origin, "dir": dir.normalized(), "ends": ends}
	var dealt_total: float = 0.0
	var kills: Array = []
	var hits: int = 0
	# One damage_dealt per enemy per shot: body + weakpoint groups are dealt silently, then reported once.
	var agg: Dictionary = {}   # iid -> {target, dealt, crit, pos}
	var agg_order: Array = []
	for key: String in order:
		var g: Dictionary = groups[key]
		var t: Node = g["target"]
		if not is_instance_valid(t) or BC.is_dead(t):
			continue
		var cnt: int = int(g["count"])
		hits += cnt
		var opts: Dictionary = {"no_event": true}
		if g.get("wp_area", null) != null:
			opts["wp_area"] = g["wp_area"]
		var res: Dictionary = BC.deal(ctx, t, dmg * float(cnt), dtype, g["pos"], bool(g["wp"]), opts)
		var d_now: float = float(res.get("dealt", 0.0))
		dealt_total += d_now
		var iid_a: int = t.get_instance_id()
		if not agg.has(iid_a):
			agg[iid_a] = {"target": t, "dealt": 0.0, "crit": false, "pos": g["pos"]}
			agg_order.append(iid_a)
		var a: Dictionary = agg[iid_a]
		a["dealt"] = float(a["dealt"]) + d_now
		if bool(res.get("crit", false)) or bool(g["wp"]):
			a["crit"] = true
			a["pos"] = g["pos"]
		if bool(res.get("killed", false)) and not kills.has(t):
			kills.append(t)
	for iv: Variant in agg_order:
		var a2: Dictionary = agg[iv]
		BC.report_dealt(ctx, a2["target"] as Node, float(a2["dealt"]), bool(a2["crit"]), a2["pos"])
	var stacked: Array = []
	if cryo:
		for key: String in order:
			var t2: Node = (groups[key] as Dictionary)["target"]
			var iid2: int = t2.get_instance_id()
			if not stacks_for.has(iid2) or not is_instance_valid(t2) or BC.is_dead(t2):
				continue
			var s: float = float(stacks_for[iid2])
			stacks_for.erase(iid2)
			if s > 0.0:
				BC.status(ctx, t2, &"cryo", {"stacks": s})
				stacked.append({"path": BC.path_of(t2), "stacks": s, "brittle": BC.is_brittle(t2)})
	fx["hits"] = hits
	if not impacts.is_empty():
		fx["impacts"] = impacts
	if not stacked.is_empty():
		fx["stacked"] = stacked
	if dealt_total > 0.0:
		fx["dealt"] = dealt_total
	if not kills.is_empty():
		fx["kill"] = true
	# --- grad: Ice Cream Social frost nova on a brittle kill
	if cryo and BC.has_perk(stats, "grad"):
		var novas: Array = []
		var r: float = BC.perk_pf(stats, "grad", "nova_radius", 4.0)
		var ns: float = BC.perk_pf(stats, "grad", "nova_stacks", 1.0)
		for kv: Variant in kills:
			var k: Node = kv
			if not bool(was_brittle.get(k.get_instance_id(), false)):
				continue
			var center: Vector3 = (k as Node3D).global_position + Vector3(0.0, 0.9, 0.0) if k is Node3D else origin
			var caught: Array = BC.near_targets(ctx, center, r, kills, 64)
			for cv: Variant in caught:
				var c: Node = cv
				if is_instance_valid(c) and not BC.is_dead(c):
					BC.status(ctx, c, &"cryo", {"stacks": ns})
			novas.append({"p": center, "r": r, "n": caught.size()})
		if not novas.is_empty():
			fx["nova"] = novas
	return fx


# =============================================================================== client

static func _draw_pellets(rig, stats: Dictionary, from: Vector3, ends: Array, local: bool, d: Vector3) -> void:
	var parent: Node = BC.fx_parent(rig)
	if parent == null:
		return
	var col: Color = _col(stats)
	for ev: Variant in ends:
		if ev is Vector3:
			FX.tracer(parent, from, ev as Vector3, col, 0.012, 0.06)
	# LN2 fog: a white puff + a frosty spray at the muzzle (everyone sees the fog bank)
	FX.smoke_puff(parent, from + d * 0.35, COL_FOG, 0.55, 0.9)
	FX.burst(parent, from + d * 0.2, Color(1, 1, 1), 16, 5.5, 0.25, 0.03)
	if not local:
		FX.muzzle_world(parent, from, d, COL_FROST_DEEP, 1.3)


static func _schedule_pump(rig, stats: Dictionary, pos: Vector3) -> void:
	var id: StringName = BC.sfx_id(stats, "pump", "")
	if id == &"" or rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	var rig_ref: WeakRef = weakref(rig)
	var t: SceneTreeTimer = (rig as Node).get_tree().create_timer(PUMP_DELAY_SEC)
	t.timeout.connect(func() -> void:
		var r: Node = rig_ref.get_ref() as Node
		if r != null:
			BC.sfx(r, id, pos)
	)


static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	var muzzle: Vector3 = BC.muzzle_pos(rig, origin)
	var ends: Array = []
	for dv: Variant in pellet_dirs(stats, origin, dir, params):
		ends.append(BC.local_ray_end(rig, origin, dv as Vector3, _range(stats))["end"])
	_draw_pellets(rig, stats, muzzle, ends, true, dir.normalized())
	BC.sfx_weapon(rig, BC.weapon_id(stats), &"fire", muzzle)
	_schedule_pump(rig, stats, muzzle)


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if not bool(fx.get("ok", false)):
		return
	var origin: Vector3 = fx.get("origin", Vector3.ZERO)
	var d: Vector3 = fx.get("dir", Vector3.FORWARD)
	var parent: Node = BC.fx_parent(rig)
	if not is_shooter:
		var from: Vector3 = origin
		if rig != null and is_instance_valid(rig) and rig.has_method(&"get_remote_muzzle_position"):
			var v: Variant = rig.call(&"get_remote_muzzle_position", origin)
			if v is Vector3:
				from = v
		_draw_pellets(rig, stats, from, fx.get("ends", []), false, d)
		BC.sfx_weapon(rig, BC.weapon_id(stats), &"fire", from)
		_schedule_pump(rig, stats, from)
	var imps: Array = fx.get("impacts", [])
	BC.draw_impacts(rig, imps, _col(stats), &"cryo", &"cryo")
	if not imps.is_empty():
		BC.sfx_weapon(rig, BC.weapon_id(stats), &"impact", (imps[0] as Dictionary).get("p", origin))
	var any_brittle: bool = false
	for sv: Variant in fx.get("stacked", []):
		if sv is Dictionary and bool((sv as Dictionary).get("brittle", false)):
			any_brittle = true
			var t: Node = BC.node_from_path(rig, String((sv as Dictionary).get("path", "")))
			if t is Node3D and parent != null:
				FX.ring(parent, (t as Node3D).global_position + Vector3(0, 0.1, 0), 1.2, COL_FROST_DEEP, 0.35, 0.06)
	if any_brittle and is_shooter and parent != null and not imps.is_empty():
		FX.text_pop(parent, Vector3((imps[0] as Dictionary).get("p", origin)) + Vector3.UP * 0.8, "BRITTLE", COL_FROST, 0.4, 0.9)
	for nv: Variant in fx.get("nova", []):
		if not (nv is Dictionary):
			continue
		var p: Vector3 = (nv as Dictionary).get("p", origin)
		var r: float = float((nv as Dictionary).get("r", 4.0))
		if parent != null:
			FX.ring(parent, p, r, COL_FROST, 0.5, 0.12)
			FX.burst(parent, p, COL_FROST, 40, r * 2.0, 0.6, 0.05)
			FX.smoke_puff(parent, p, COL_FOG, r * 0.6, 1.2)
			FX.light_flash(parent, p, COL_FROST_DEEP, 5.0, r * 2.0, 0.25)
			if is_shooter:
				FX.text_pop(parent, p + Vector3.UP * 1.4, "ICE CREAM SOCIAL!", COL_FROST, 0.45, 1.3)
		BC.sfx(rig, BC.sfx_id(stats, "shatter", "wpn_cryo_shatter"), p)
