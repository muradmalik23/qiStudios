extends RefCounted
## Projectile behavior (worker C): 2k1 Coil-Nailer "The C-Minus" (+ any generic travelling-projectile def).
## Contract: entities/weapons/WEAPONS_CONTRACT.md §4. All numbers come from stats (data/weapons/defs/*.json).
##
## Primary (semi): a real travelling nail (muzzle_speed m/s, range_m). Net model:
##  - HOST: an invisible + silent ProjectileManager projectile carries the damage. Its `on_hit` callback routes the hit
##    through ctx.deal_damage (single damage_dealt, procs, kill feed). No PM in the world -> instant ctx.raycast fallback.
##  - EVERY PEER: a cosmetic PM copy (no damage, no side effects) draws the copper nail; the shooter spawns it in
##    predict(), other peers in play_fx(). Impacts stick a nail decal in the wall for `nail_stick_sec` (+copper sparks).
##  - frozen_mult (3x vs brittle) is applied by EnemyBase's kinetic shatter. We never multiply it again.
##
## Alt "Arc-Pin" (fire_secondary): an instant arc that spends `alt_cost` nails and deals `alt_damage` EMP to the target
## plus a `alt_stun` s EMP stun. It then chains to `alt_chains` MORE targets (def note: chains = targets after the first)
## within `alt_chain_radius` m of the pin. A wet target / rain adds `alt_wet_bonus_chains` (def param, default 0: GDD says 3 chains and the campus defaults to light rain). Cooldown `alt_cooldown` s.
##  - Senior "Lab Partner": overrides alt_chains = 4.
##  - Grad "Kirchhoff's Law": an Arc-Pin kill refunds `kill_refund` nails and resets the cooldown.

const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
const FX := preload("res://entities/weapons/fx/WeaponFX.gd")

const ID_NAILER := &"coil_nailer_2k1"
const COL_COPPER := Color(0.91, 0.51, 0.23)
const COL_COPPER_HOT := Color(1.0, 0.85, 0.63)
const COL_ARC := Color(0.55, 0.85, 1.0)
const DEFAULT_SPEED := 180.0
const WET_BONUS_CHAINS_DEFAULT := 0


static func _dtype(stats: Dictionary) -> StringName:
	var t: String = String(stats.get("damage_type", "kinetic"))
	return StringName(t if t != "" else "kinetic")


static func _range(stats: Dictionary) -> float:
	var r: float = BC.sf(stats, "range_m", 0.0)
	return r if r > 0.0 else 70.0


static func _speed(stats: Dictionary) -> float:
	var s: float = BC.sf(stats, "muzzle_speed", 0.0)
	return s if s > 0.0 else DEFAULT_SPEED


static func _col(stats: Dictionary) -> Color:
	return BC.color(stats, "color", COL_COPPER)


static func _shot_dir(stats: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = BC.shot_seed(origin, dir, params)
	return BC.spread_dir(dir, BC.effective_spread(stats, params), rng)


# =============================================================================== server: primary

static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	if not origin.is_finite() or not dir.is_finite() or dir.length_squared() < 1e-8:
		return {"ok": false}
	var shot_dir: Vector3 = _shot_dir(stats, origin, dir, params)
	var dmg: float = BC.sf(stats, "damage", 0.0)
	var dtype: StringName = _dtype(stats)
	var range_m: float = _range(stats)
	var speed: float = _speed(stats)
	var fx: Dictionary = {"ok": true, "origin": origin, "dir": shot_dir, "speed": speed}
	var owner: Node = BC.ctx_owner(ctx)
	var pm: Node = BC.find_pm(owner)
	if pm != null and pm.has_method(&"spawn_projectile") and not bool(params.get("instant", false)):
		# Host-authoritative travelling nail. Damage happens on impact through ctx (once).
		var on_hit := func(target: Node, hit_pos: Vector3, amount: float, info: Dictionary) -> void:
			var opts: Dictionary = {}
			if info.get("wp_area", null) != null:
				opts["wp_area"] = info["wp_area"]
			BC.deal(ctx, target, amount, dtype, hit_pos, bool(info.get("weakpoint", false)), opts)
		var extra: Dictionary = {
			"lifetime_sec": range_m / maxf(1.0, speed),
			"on_hit": on_hit,
			"invisible": true,
			"silent": true,
			"color": _col(stats),
		}
		var node: Variant = pm.call(&"spawn_projectile", origin, shot_dir, speed, dmg, owner, true, dtype, extra)
		if node != null:
			fx["projectile"] = true
			fx["end"] = origin + shot_dir * range_m
			return fx
	# Fallback: instant nail (no ProjectileManager in this world).
	var h: Dictionary = BC.ray(ctx, origin, shot_dir, range_m)
	var end: Vector3 = origin + shot_dir * range_m
	if bool(h.get("hit", false)):
		end = h.get("position", end)
		var normal: Vector3 = h.get("normal", -shot_dir)
		var target: Node = h.get("target", null) as Node
		if target != null and is_instance_valid(target) and not BC.is_dead(target):
			var wp: bool = bool(h.get("weakpoint", false))
			var opts: Dictionary = {}
			if h.get("wp_area", null) != null:
				opts["wp_area"] = h["wp_area"]
			var res: Dictionary = BC.deal(ctx, target, dmg, dtype, end, wp, opts)
			if float(res.get("dealt", 0.0)) > 0.0:
				fx["dealt"] = float(res["dealt"])
			if bool(res.get("killed", false)):
				fx["kill"] = true
			fx["impacts"] = [BC.impact_rec(end, normal, BC.hit_kind(target, wp))]
		else:
			fx["impacts"] = [BC.impact_rec(end, normal, "world")]
	fx["end"] = end
	return fx


# =============================================================================== server: Arc-Pin

static func _chain_count(ctx, stats: Dictionary, primary: Node) -> int:
	var n: int = int(round(BC.eff_pf(stats, "alt_chains", 3.0)))
	if BC.is_wet(BC.ctx_owner(ctx), primary):
		n += BC.pi_(stats, "alt_wet_bonus_chains", WET_BONUS_CHAINS_DEFAULT)
	return maxi(0, n)


static func alt_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	if not origin.is_finite() or not dir.is_finite() or dir.length_squared() < 1e-8:
		return {"ok": false}
	if BC.param(stats, "alt_damage", null) == null:
		return {"ok": false, "reason": "no_alt"}
	var st: Dictionary = BC.state(entry)
	var now: float = BC.ctx_now(ctx)
	if now + 1e-4 < float(st.get("alt_ready_t", -1000.0)):
		return {"ok": false, "reason": "cooldown"}
	var cost: int = maxi(0, BC.pi_(stats, "alt_cost", 2))
	if float(entry.get("mag", 0.0)) + 1e-4 < float(cost):
		return {"ok": false, "reason": "ammo"}
	var cooldown: float = BC.eff_pf(stats, "alt_cooldown", 0.45)
	st["alt_ready_t"] = now + cooldown

	var d: Vector3 = dir.normalized()
	var range_m: float = _range(stats)
	var alt_dmg: float = BC.pf(stats, "alt_damage", 45.0)
	var stun: float = BC.pf(stats, "alt_stun", 1.5)
	var radius: float = BC.pf(stats, "alt_chain_radius", 10.0)
	var fx: Dictionary = {"ok": true, "alt": true, "origin": origin, "dir": d, "ammo": cost}

	var h: Dictionary = BC.ray(ctx, origin, d, range_m)
	var end: Vector3 = origin + d * range_m
	var normal: Vector3 = -d
	var primary: Node = null
	var any_kill: bool = false
	var dealt_total: float = 0.0
	var links: Array = []
	if bool(h.get("hit", false)):
		end = h.get("position", end)
		normal = h.get("normal", -d)
		var t: Node = h.get("target", null) as Node
		if t != null and is_instance_valid(t) and not BC.is_dead(t):
			primary = t
			var opts: Dictionary = {}
			if h.get("wp_area", null) != null:
				opts["wp_area"] = h["wp_area"]
			var res: Dictionary = BC.deal(ctx, t, alt_dmg, &"emp", end, bool(h.get("weakpoint", false)), opts)
			dealt_total += float(res.get("dealt", 0.0))
			any_kill = any_kill or bool(res.get("killed", false))
			if not BC.is_dead(t):
				BC.status(ctx, t, &"emp", {"sec": stun, "damage": 0.0})
	# The pin conducts: chain from the impact point (even a pin in the wall zaps whoever stands next to it).
	var n_chain: int = _chain_count(ctx, stats, primary)
	var hit_pos_list: Array = [end]
	if n_chain > 0:
		var exclude: Array = [primary] if primary != null else []
		var near: Array = BC.near_targets(ctx, end, radius, exclude, n_chain)
		var prev: Vector3 = end
		for nv: Variant in near:
			var c: Node3D = nv as Node3D
			if c == null or not is_instance_valid(c) or BC.is_dead(c):
				continue
			var cp: Vector3 = c.global_position + Vector3(0.0, 0.9, 0.0)
			if c.has_method(&"body_point"):
				cp = c.call(&"body_point")
			var r2: Dictionary = BC.deal(ctx, c, alt_dmg, &"emp", cp, false, {})
			dealt_total += float(r2.get("dealt", 0.0))
			any_kill = any_kill or bool(r2.get("killed", false))
			if not BC.is_dead(c):
				BC.status(ctx, c, &"emp", {"sec": stun, "damage": 0.0})
			links.append({"from": prev, "to": cp})
			hit_pos_list.append(cp)
			prev = cp
	fx["end"] = end
	fx["normal"] = normal
	fx["hit_target"] = primary != null
	fx["chain"] = links
	fx["chain_count"] = links.size()
	if dealt_total > 0.0:
		fx["dealt"] = dealt_total
	if any_kill:
		fx["kill"] = true
		if BC.has_perk(stats, "grad"):
			var refund: int = int(BC.perk_pf(stats, "grad", "kill_refund", float(cost)))
			fx["ammo"] = cost - refund
			fx["refund"] = refund
			fx["refund_reason"] = "kirchhoff"
			if bool(BC.perk_param(stats, "grad", "reset_alt_cooldown", true)):
				st["alt_ready_t"] = now
				fx["cooldown_reset"] = true
	return fx


# =============================================================================== client

## Cosmetic nail on THIS peer (no damage, no side effects). Impacts stick a nail + copper sparks.
static func _spawn_cosmetic(rig, stats: Dictionary, from: Vector3, to_dir: Vector3) -> bool:
	var pm: Node = BC.find_pm(rig)
	if pm == null or not pm.has_method(&"spawn_projectile"):
		return false
	var stick: float = BC.pf(stats, "nail_stick_sec", 10.0)
	var impact_id: StringName = BC.sfx_id(stats, "impact", "wpn_nailer_impact")
	var col: Color = _col(stats)
	var rig_ref: WeakRef = weakref(rig) if rig != null else null
	var on_impact := func(pos: Vector3, normal: Vector3, target: Node, wp: bool) -> void:
		var r: Node = rig_ref.get_ref() as Node if rig_ref != null else null
		_nail_impact(r, pos, normal, target, wp, col, stick, impact_id)
	var owner: Node = BC.owner_of(rig)
	var extra: Dictionary = {
		"lifetime_sec": _range(stats) / maxf(1.0, _speed(stats)),
		"cosmetic": true,
		"silent": true,
		"on_impact": on_impact,
		"color": col,
		"scale": 0.8,
	}
	var node: Variant = pm.call(&"spawn_projectile", from, to_dir, _speed(stats), BC.sf(stats, "damage", 0.0),
		owner if owner != null else rig, true, _dtype(stats), extra)
	return node != null


static func _nail_impact(rig, pos: Vector3, normal: Vector3, target: Node, wp: bool, col: Color, stick: float,
		impact_id: StringName) -> void:
	var parent: Node = BC.fx_parent(rig)
	if parent == null:
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree:
			parent = (ml as SceneTree).current_scene
	if parent != null:
		if target == null:
			FX.decal_stick(parent, pos, normal, &"nail", stick)
			FX.burst(parent, pos, COL_COPPER_HOT, 10, 3.5, 0.28, 0.025)
		else:
			FX.impact(parent, pos, normal, Color(1.0, 0.85, 0.3) if wp else col, &"crit" if wp else &"spark", 1.0)
	BC.sfx(rig, impact_id, pos)


static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	var shot_dir: Vector3 = _shot_dir(stats, origin, dir, params)
	var muzzle: Vector3 = BC.muzzle_pos(rig, origin)
	var r: Dictionary = BC.local_ray_end(rig, origin, shot_dir, _range(stats))
	var aim_end: Vector3 = r["end"]
	var vis_dir: Vector3 = (aim_end - muzzle).normalized() if aim_end.distance_squared_to(muzzle) > 0.01 else shot_dir
	if not _spawn_cosmetic(rig, stats, muzzle, vis_dir):
		var parent: Node = BC.fx_parent(rig)
		if parent != null:
			FX.tracer(parent, muzzle, aim_end, _col(stats), 0.02, 0.08)
	BC.sfx_weapon(rig, BC.weapon_id(stats), &"fire", muzzle)


static func predict_alt(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	# Local-only feedback: arc to the aim point + the zap. Authoritative chains arrive via play_fx(fx.alt).
	var st: Dictionary = BC.state(entry)
	var now: float = Time.get_ticks_msec() / 1000.0
	if now + 1e-4 < float(st.get("pred_alt_ready_t", -1000.0)):
		return
	if float(entry.get("mag", 0.0)) + 1e-4 < float(BC.pi_(stats, "alt_cost", 2)):
		return
	st["pred_alt_ready_t"] = now + BC.eff_pf(stats, "alt_cooldown", 0.45)
	var muzzle: Vector3 = BC.muzzle_pos(rig, origin)
	var r: Dictionary = BC.local_ray_end(rig, origin, dir.normalized(), _range(stats))
	var parent: Node = BC.fx_parent(rig)
	if parent != null:
		FX.beam_arc(parent, muzzle, r["end"], COL_ARC, 0.35, 0.12, 0.03)
	BC.sfx(rig, BC.sfx_id(stats, "fire_alt", "wpn_nailer_arcpin"), muzzle)


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if not bool(fx.get("ok", false)):
		return
	if bool(fx.get("alt", false)):
		_play_alt(rig, stats, fx, is_shooter)
		return
	var origin: Vector3 = fx.get("origin", Vector3.ZERO)
	var d: Vector3 = fx.get("dir", Vector3.FORWARD)
	var col: Color = _col(stats)
	var parent: Node = BC.fx_parent(rig)
	if not is_shooter:
		var from: Vector3 = origin
		if rig != null and is_instance_valid(rig) and rig.has_method(&"get_remote_muzzle_position"):
			var v: Variant = rig.call(&"get_remote_muzzle_position", origin)
			if v is Vector3:
				from = v
		if parent != null:
			FX.muzzle_world(parent, from, d, col, 0.8)
		if bool(fx.get("projectile", false)):
			_spawn_cosmetic(rig, stats, from, d)
		elif parent != null:
			FX.tracer(parent, from, fx.get("end", from + d * 10.0), col, 0.02, 0.08)
		BC.sfx_weapon(rig, BC.weapon_id(stats), &"fire", from)
	# Instant-fallback impacts (the PM path draws its own impacts through the cosmetic copy).
	var imps: Array = fx.get("impacts", [])
	if not imps.is_empty():
		var stick: float = BC.pf(stats, "nail_stick_sec", 10.0)
		for rv: Variant in imps:
			if rv is Dictionary:
				var rec: Dictionary = rv
				var k: String = String(rec.get("k", "world"))
				_nail_impact(rig, rec.get("p", origin), rec.get("n", Vector3.UP), null if k == "world" else rig,
					k == "crit", col, stick, BC.sfx_id(stats, "impact", "wpn_nailer_impact"))


static func _play_alt(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	var origin: Vector3 = fx.get("origin", Vector3.ZERO)
	var end: Vector3 = fx.get("end", origin)
	var normal: Vector3 = fx.get("normal", Vector3.UP)
	var parent: Node = BC.fx_parent(rig)
	var start: Vector3 = BC.muzzle_pos(rig, origin) if is_shooter else origin
	if not is_shooter:
		BC.sfx(rig, BC.sfx_id(stats, "fire_alt", "wpn_nailer_arcpin"), start)
	if parent != null:
		if not is_shooter:
			FX.beam_arc(parent, start, end, COL_ARC, 0.35, 0.12, 0.03)
		FX.impact(parent, end, normal, COL_ARC, &"emp", 1.2)
		FX.light_flash(parent, end + normal * 0.2, COL_ARC, 5.0, 7.0, 0.12)
		if not bool(fx.get("hit_target", false)):
			FX.decal_stick(parent, end, normal, &"nail", BC.pf(stats, "nail_stick_sec", 10.0))
	var links: Array = fx.get("chain", [])
	for lv: Variant in links:
		if not (lv is Dictionary):
			continue
		var l: Dictionary = lv
		var a: Vector3 = l.get("from", end)
		var b: Vector3 = l.get("to", end)
		if parent != null:
			FX.beam_arc(parent, a, b, COL_ARC, 0.6, 0.22, 0.025)
			FX.impact(parent, b, (a - b).normalized(), COL_ARC, &"emp", 0.9)
		BC.sfx(rig, BC.sfx_id(stats, "chain_zap", "wpn_nailer_chain"), b, {"volume_db": -3.0})
	if parent != null and is_shooter:
		if links.size() >= 3:
			FX.text_pop(parent, end + Vector3.UP * 1.2, "SERIES CIRCUIT x%d" % (links.size() + 1), COL_ARC, 0.4, 1.0)
		if int(fx.get("refund", 0)) > 0:
			FX.text_pop(parent, end + Vector3.UP * 0.8, "KIRCHHOFF +%d" % int(fx["refund"]), COL_COPPER_HOT, 0.35, 0.9)
