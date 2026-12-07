extends RefCounted
## Hitscan behavior (worker C): Zucrow Pulse Carbine, Slide-Rule Sidearm, Grade-Curve Revolver (+ any generic hitscan def).
## Contract: entities/weapons/WEAPONS_CONTRACT.md §4. All numbers come from stats (data/weapons/defs/*.json via weapon_db).
##  - carbine: plasma (EnemyBase applies 1.5x vs shield; we never pass a shield mult). Every `tracer_every`-th consecutive
##    shot of a burst is a gold tracer that reveals the enemy for `ping_sec` (ctx.reveal + fx.reveal so every peer draws it).
##    Senior "Office Hours": pinged enemies take +10% damage for the ping. Grad "Dean's List": every 5th kill heals the
##    most-hurt ally 25 HP (self when solo).
##  - slide-rule: weakpoint hit refunds `headshot_refund` rounds (fx.ammo = 1 - refund). Senior "Show Your Work": +10%
##    per consecutive headshot (max 3). Grad "Log-Log Scale": every 3rd consecutive headshot ricochets (10 m, full dmg).
##  - revolver: rotating cylinder counter in entry.state.chamber; chamber `curve_chamber` is "the curve": a guaranteed crit
##    x`curve_crit` (replaces the weakpoint multiplier, so it never stacks to 5x), red ink "A+" stamp, and a curve kill
##    refunds `curve_kill_refund`. Senior "Extra Credit": the curve pierces +1 target. Grad "Bell Curve": chambers 5 and 6.
##    Single-load reload (params.reload_mode/reload_per_round) is handled by the rig.

const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
const FX := preload("res://entities/weapons/fx/WeaponFX.gd")

const ID_CARBINE := &"zucrow_carbine"
const ID_SLIDE := &"slide_rule_sidearm"
const ID_REVOLVER := &"grade_curve_revolver"

const COL_CARBINE := Color(1.0, 0.78, 0.2)
const COL_CARBINE_TRACER := Color(1.0, 0.9, 0.35)
const COL_INK_RED := Color(0.92, 0.08, 0.1)
const COL_KINETIC := Color(1.0, 0.9, 0.6)
const COL_BRASS := Color(0.95, 0.8, 0.4)
const BURST_GAP_MIN_SEC := 0.25


static func _dtype(stats: Dictionary) -> StringName:
	var t: String = String(stats.get("damage_type", "kinetic"))
	return StringName(t if t != "" else "kinetic")


static func _fire_interval(stats: Dictionary) -> float:
	var fi: float = BC.sf(stats, "fire_interval", 0.0)
	if fi > 0.0:
		return fi
	var rpm: float = BC.sf(stats, "rpm", 600.0)
	return 60.0 / maxf(1.0, rpm)


static func _is_carbine(wid: StringName, stats: Dictionary) -> bool:
	return wid == ID_CARBINE or BC.param(stats, "tracer_every", null) != null


static func _is_slide(wid: StringName, stats: Dictionary) -> bool:
	return wid == ID_SLIDE or BC.param(stats, "headshot_refund", null) != null


static func _is_revolver(wid: StringName, stats: Dictionary) -> bool:
	return wid == ID_REVOLVER or BC.param(stats, "curve_chamber", null) != null


## Advances the carbine burst counter. Returns true when this shot is the free tracer.
static func _advance_burst(st: Dictionary, now: float, stats: Dictionary, key_prefix: String) -> bool:
	var every: int = maxi(1, BC.pi_(stats, "tracer_every", 12))
	var gap: float = maxf(BURST_GAP_MIN_SEC, _fire_interval(stats) * 2.5)
	var last_t: float = float(st.get(key_prefix + "last_t", -1000.0))
	var n: int = int(st.get(key_prefix + "burst", 0))
	if now - last_t > gap:
		n = 0
	n += 1
	st[key_prefix + "burst"] = n
	st[key_prefix + "last_t"] = now
	return n % every == 0


## Chambers that are curve shots (grad "Bell Curve" adds chamber 5).
static func _curve_chambers(stats: Dictionary) -> Array:
	var cyl: int = maxi(1, BC.pi_(stats, "curve_chamber", 6))
	var v: Variant = BC.perk_param(stats, "grad", "curve_chambers", null)
	if v is Array and not (v as Array).is_empty():
		var out: Array = []
		for c: Variant in v:
			out.append(int(c))
		return out
	return [cyl]


static func _advance_chamber(st: Dictionary, stats: Dictionary, key: String) -> Dictionary:
	var cyl: int = maxi(1, BC.pi_(stats, "curve_chamber", 6))
	var c: int = int(st.get(key, 0)) % cyl + 1   # 1..cyl
	st[key] = c
	return {"chamber": c, "curve": _curve_chambers(stats).has(c)}


# =============================================================================== server

static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	if not origin.is_finite() or not dir.is_finite() or dir.length_squared() < 1e-8:
		return {"ok": false}
	var wid: StringName = BC.weapon_id(stats, ctx)
	var st: Dictionary = BC.state(entry)
	var now: float = BC.ctx_now(ctx)
	var dtype: StringName = _dtype(stats)
	var range_m: float = BC.sf(stats, "range_m", 0.0)
	if range_m <= 0.0:
		range_m = 160.0
	var dmg: float = BC.sf(stats, "damage", 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = BC.shot_seed(origin, dir, params)
	var shot_dir: Vector3 = BC.spread_dir(dir, BC.effective_spread(stats, params), rng)
	var fx: Dictionary = {"ok": true, "origin": origin, "dir": shot_dir}

	var is_tracer: bool = false
	if _is_carbine(wid, stats):
		is_tracer = _advance_burst(st, now, stats, "")
		if is_tracer:
			fx["tracer"] = true
	var curve: bool = false
	if _is_revolver(wid, stats):
		var ch: Dictionary = _advance_chamber(st, stats, "chamber")
		curve = bool(ch["curve"])
		fx["chamber"] = int(ch["chamber"])
		if curve:
			fx["curve"] = true

	# Trace: a single ray, or a pierce trace for the Extra Credit curve shot.
	var hits: Array = []
	var extra_pierce: int = int(BC.perk_pf(stats, "senior", "curve_pierce", 0.0)) if curve else 0
	if extra_pierce > 0:
		hits = BC.pierce(ctx, origin, shot_dir, range_m, 1 + extra_pierce, 0.0)
	else:
		var h: Dictionary = BC.ray(ctx, origin, shot_dir, range_m)
		if bool(h.get("hit", false)):
			hits = [h]
	var end: Vector3 = origin + shot_dir * range_m
	if not hits.is_empty():
		end = (hits[hits.size() - 1] as Dictionary).get("position", end)

	var refund: int = 0
	var impacts: Array = []
	var dealt_total: float = 0.0
	var any_kill: bool = false
	var first_target_wp: int = -1   # -1 no target, 0 body, 1 weakpoint
	var first_target: Node = null
	var first_pos: Vector3 = end
	for hv: Variant in hits:
		var hit: Dictionary = hv
		var pos: Vector3 = hit.get("position", end)
		var normal: Vector3 = hit.get("normal", -shot_dir)
		var target: Node = hit.get("target", null) as Node
		if target == null or not is_instance_valid(target) or BC.is_dead(target):
			impacts.append(BC.impact_rec(pos, normal, "world"))
			continue
		var wp: bool = bool(hit.get("weakpoint", false))
		if first_target_wp < 0:
			first_target_wp = 1 if wp else 0
			first_target = target
			first_pos = pos
		var opts: Dictionary = {}
		if hit.get("wp_area", null) != null:
			opts["wp_area"] = hit["wp_area"]
		var amount: float = dmg
		var pass_wp: bool = wp
		if curve:
			amount = dmg * BC.pf(stats, "curve_crit", 2.5)
			pass_wp = false
			opts.erase("wp_area")
			opts["crit"] = true
			opts["no_crit"] = true   # the curve IS the crit: never also roll the random weapon crit on top
			opts["headshot"] = wp
		elif wp and _is_slide(wid, stats):
			amount *= 1.0 + _show_your_work_bonus(stats, st)
		impacts.append(BC.impact_rec(pos, normal, BC.hit_kind(target, wp or curve)))
		var res: Dictionary = BC.deal(ctx, target, amount, dtype, pos, pass_wp, opts)
		dealt_total += float(res.get("dealt", 0.0))
		var killed: bool = bool(res.get("killed", false))
		any_kill = any_kill or killed
		# --- carbine tracer ping (+ senior Office Hours mark)
		if is_tracer and not killed:
			_ping(ctx, stats, target, fx)
		# --- carbine grad: Dean's List
		if killed and _is_carbine(wid, stats) and BC.has_perk(stats, "grad"):
			_deans_list(ctx, stats, st, fx)
	if not impacts.is_empty():
		fx["impacts"] = impacts
	if dealt_total > 0.0:
		fx["dealt"] = dealt_total
	if any_kill:
		fx["kill"] = true

	# --- slide-rule: headshot refund + consecutive-headshot perks
	if _is_slide(wid, stats):
		var hs: bool = first_target_wp == 1
		if hs:
			refund += BC.pi_(stats, "headshot_refund", 1)
			fx["refund_reason"] = "headshot"
		var streak: int = int(st.get("hs_streak", 0)) + 1 if hs else 0
		st["hs_streak"] = streak
		if BC.has_perk(stats, "senior"):
			var mx: int = int(BC.perk_pf(stats, "senior", "max_stacks", 3.0))
			st["syw_stacks"] = mini(mx, int(st.get("syw_stacks", 0)) + 1) if hs else 0
			fx["stacks"] = int(st["syw_stacks"])
		if hs and BC.has_perk(stats, "grad"):
			var every: int = maxi(1, int(BC.perk_pf(stats, "grad", "every", 3.0)))
			if streak % every == 0:
				_ricochet(ctx, stats, first_target, first_pos, dmg, dtype, fx)
	# --- revolver: curve kill refund
	if curve and any_kill:
		refund += BC.pi_(stats, "curve_kill_refund", 2)
		fx["refund_reason"] = "curve_kill"
	fx["end"] = end
	if refund > 0:
		fx["ammo"] = 1 - refund
		fx["refund"] = refund
	return fx


## Show Your Work bonus for THIS headshot = stacks earned by previous consecutive headshots.
static func _show_your_work_bonus(stats: Dictionary, st: Dictionary) -> float:
	if not BC.has_perk(stats, "senior"):
		return 0.0
	return BC.perk_pf(stats, "senior", "stack_dmg", 0.10) * float(st.get("syw_stacks", 0))


static func _ping(ctx, stats: Dictionary, target: Node, fx: Dictionary) -> void:
	var ping: float = BC.pf(stats, "ping_sec", 5.0)
	if ctx != null and ctx.has_method(&"reveal") and target is Node3D:
		ctx.reveal(target as Node3D, ping)
	else:
		BC.status(ctx, target, &"reveal", {"sec": ping})
	var rec: Dictionary = {"path": BC.path_of(target), "sec": ping}
	if BC.has_perk(stats, "senior"):
		var mult: float = BC.perk_pf(stats, "senior", "marked_dmg_mult", 1.10)
		var msec: float = BC.perk_pf(stats, "senior", "marked_sec", ping)
		BC.mark_target(target, mult, msec)
		rec["marked"] = true
	var arr: Array = fx.get("reveal", [])
	arr.append(rec)
	fx["reveal"] = arr


static func _ricochet(ctx, stats: Dictionary, from_target: Node, from_pos: Vector3, dmg: float, dtype: StringName, fx: Dictionary) -> void:
	var radius: float = BC.perk_pf(stats, "grad", "ricochet_radius", 10.0)
	var near: Array = BC.near_targets(ctx, from_pos, radius, [from_target], 1)
	if near.is_empty():
		return
	var t: Node3D = near[0]
	var to: Vector3 = t.global_position + Vector3(0.0, 0.9, 0.0)
	if t.has_method(&"body_point"):
		to = t.call(&"body_point")
	var res: Dictionary = BC.deal(ctx, t, dmg, dtype, to, false, {})
	fx["ricochet"] = {"from": from_pos, "to": to}
	if bool(res.get("killed", false)):
		fx["kill"] = true


static func _deans_list(ctx, stats: Dictionary, st: Dictionary, fx: Dictionary) -> void:
	var per: int = maxi(1, int(BC.perk_pf(stats, "grad", "kills_per_heal", 5.0)))
	var amount: float = BC.perk_pf(stats, "grad", "ally_heal", 25.0)
	var kills: int = int(st.get("deans_kills", 0)) + 1
	st["deans_kills"] = kills
	if kills % per != 0:
		return
	var owner: Node = BC.ctx_owner(ctx)
	if owner == null or not owner.is_inside_tree():
		return
	var best: Node = null
	var best_missing: float = -1.0
	for p: Node in owner.get_tree().get_nodes_in_group(&"player"):
		if p == owner or not is_instance_valid(p):
			continue
		if p.has_method(&"is_alive") and not bool(p.call(&"is_alive")):
			continue
		var missing: float = 0.0
		if "max_hp" in p and "hp" in p:
			missing = float(p.get("max_hp")) - float(p.get("hp"))
		if missing > best_missing:
			best_missing = missing
			best = p
	if best == null:
		best = owner   # solo: the Dean's List still pays out
	if ctx != null and ctx.has_method(&"heal_player"):
		ctx.heal_player(best, amount)
	elif best.has_method(&"heal"):
		best.call(&"heal", amount)
	fx["heal"] = {"path": BC.path_of(best), "amount": amount}


# =============================================================================== client

static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	var wid: StringName = BC.weapon_id(stats)
	var rng := RandomNumberGenerator.new()
	rng.seed = BC.shot_seed(origin, dir, params)
	var shot_dir: Vector3 = BC.spread_dir(dir, BC.effective_spread(stats, params), rng)
	var range_m: float = BC.sf(stats, "range_m", 160.0)
	if range_m <= 0.0:
		range_m = 160.0
	var muzzle: Vector3 = BC.muzzle_pos(rig, origin)
	var r: Dictionary = BC.local_ray_end(rig, origin, shot_dir, range_m)
	var col: Color = _col(wid, stats)
	var st: Dictionary = BC.state(entry)
	var curve_pred: bool = false
	if _is_revolver(wid, stats):
		curve_pred = bool(_advance_chamber(st, stats, "pred_chamber")["curve"])
	_draw_shot(rig, wid, stats, muzzle, r["end"], col, curve_pred, true)
	if curve_pred:
		BC.sfx(rig, BC.sfx_id(stats, "curve_fire", "wpn_revolver_curve"), muzzle)
	else:
		BC.sfx_weapon(rig, wid, &"fire", muzzle)
	if wid == ID_CARBINE:
		BC.sfx(rig, BC.sfx_id(stats, "tail", "wpn_carbine_tail"), muzzle, {"volume_db": -6.0})


static func _col(wid: StringName, stats: Dictionary) -> Color:
	var fb: Color = COL_KINETIC
	if wid == ID_CARBINE:
		fb = COL_CARBINE
	elif wid == ID_SLIDE:
		fb = COL_BRASS
	return BC.color(stats, "color", fb)


static func _draw_shot(rig, wid: StringName, stats: Dictionary, from: Vector3, to: Vector3, col: Color,
		curve: bool, local: bool) -> void:
	var parent: Node = BC.fx_parent(rig)
	if parent == null:
		return
	var dir: Vector3 = (to - from).normalized() if to.distance_squared_to(from) > 1e-6 else Vector3.FORWARD
	if not local:
		FX.muzzle_world(parent, from, dir, col, 1.5 if wid == ID_REVOLVER else 1.0)
	match wid:
		ID_CARBINE:
			FX.tracer(parent, from, to, col, 0.022, 0.07)
		ID_REVOLVER:
			FX.tracer(parent, from, to, COL_INK_RED if curve else Color(1.0, 0.85, 0.7), 0.035 if curve else 0.02, 0.1)
			FX.light_flash(parent, from + dir * 0.3, COL_INK_RED if curve else Color(1.0, 0.75, 0.45), 6.0 if curve else 4.5, 6.0, 0.07)
		ID_SLIDE:
			FX.tracer(parent, from, to, COL_BRASS, 0.014, 0.05)
		_:
			FX.tracer(parent, from, to, col, 0.016, 0.06)


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if not bool(fx.get("ok", false)):
		return
	var wid: StringName = BC.weapon_id(stats)
	var origin: Vector3 = fx.get("origin", Vector3.ZERO)
	var end: Vector3 = fx.get("end", origin)
	var col: Color = _col(wid, stats)
	var curve: bool = bool(fx.get("curve", false))
	var tracer: bool = bool(fx.get("tracer", false))
	var parent: Node = BC.fx_parent(rig)
	if not is_shooter:
		_draw_shot(rig, wid, stats, origin, end, col, curve, false)
		if curve:
			BC.sfx(rig, BC.sfx_id(stats, "curve_fire", "wpn_revolver_curve"), origin)
		else:
			BC.sfx_weapon(rig, wid, &"fire", origin)
	# authoritative impacts on every peer
	var body_kind: StringName = &"plasma" if wid == ID_CARBINE else &"spark"
	BC.draw_impacts(rig, fx.get("impacts", []), col, &"spark", body_kind)
	if not (fx.get("impacts", []) as Array).is_empty():
		BC.sfx_weapon(rig, wid, &"impact", end)
	var start: Vector3 = BC.muzzle_pos(rig, origin) if is_shooter else origin
	if parent != null:
		if tracer:
			# the free 12th-shot tracer: thick gold streak, everyone sees it
			FX.tracer(parent, start, end, COL_CARBINE_TRACER, 0.05, 0.35)
			FX.ring(parent, end, 0.6, COL_CARBINE_TRACER, 0.4, 0.08)
		if curve:
			var n: Vector3 = Vector3.UP
			var imps: Array = fx.get("impacts", [])
			if not imps.is_empty() and imps[0] is Dictionary:
				n = (imps[0] as Dictionary).get("n", Vector3.UP)
				end = (imps[0] as Dictionary).get("p", end)
			FX.text_pop(parent, end + n * 0.3 + Vector3.UP * 0.35, "A+", COL_INK_RED, 0.9, 1.4)
			FX.decal_stick(parent, end, n, &"a_plus", 12.0)
			FX.burst(parent, end, COL_INK_RED, 14, 4.0, 0.45, 0.05)
		if fx.has("ricochet") and fx["ricochet"] is Dictionary:
			var rc: Dictionary = fx["ricochet"]
			FX.tracer(parent, rc.get("from", end), rc.get("to", end), COL_BRASS, 0.02, 0.18)
			FX.text_pop(parent, Vector3(rc.get("to", end)) + Vector3.UP * 0.6, "log(x)", COL_BRASS, 0.4, 1.0)
		if int(fx.get("refund", 0)) > 0:
			var label: String = "+%d" % int(fx["refund"])
			if String(fx.get("refund_reason", "")) == "curve_kill":
				label = "CURVED! +%d" % int(fx["refund"])
			if is_shooter:
				# stack above the big "A+" stamp instead of printing through it
				FX.text_pop(parent, end + Vector3.UP * (2.1 if curve else 0.9), label, COL_BRASS if wid == ID_SLIDE else COL_INK_RED, 0.35, 0.8)
	if curve:
		BC.sfx(rig, BC.sfx_id(stats, "stamp", "wpn_revolver_stamp"), end)
	if int(fx.get("refund", 0)) > 0 and is_shooter and wid == ID_SLIDE:
		BC.sfx(rig, BC.sfx_id(stats, "refund", "wpn_sliderule_refund"), start)
	for rv: Variant in fx.get("reveal", []):
		if rv is Dictionary:
			var t: Node = BC.node_from_path(rig, String((rv as Dictionary).get("path", "")))
			if t is Node3D and parent != null:
				FX.reveal_marker(parent, t as Node3D, float((rv as Dictionary).get("sec", 5.0)), COL_CARBINE_TRACER)
			BC.sfx(rig, BC.sfx_id(stats, "tracer_ping", "wpn_carbine_ping"), end)
	if fx.has("heal") and fx["heal"] is Dictionary and parent != null:
		var h: Node = BC.node_from_path(rig, String((fx["heal"] as Dictionary).get("path", "")))
		if h is Node3D:
			FX.text_pop(parent, (h as Node3D).global_position + Vector3.UP * 2.2,
				"+%d DEAN'S LIST" % int((fx["heal"] as Dictionary).get("amount", 25)), Color(1.0, 0.85, 0.3), 0.45, 1.6)
