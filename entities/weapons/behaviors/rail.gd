extends RefCounted
## Rail behavior (worker C): Lorentz Lab Railgun "railGun_final_FINAL_v4.sv" (+ any generic rail def).
## Contract: entities/weapons/WEAPONS_CONTRACT.md §4. All numbers come from stats (data/weapons/defs/*.json).
##  - Charge weapon: the rig sends params.hold_sec (raw seconds held) and params.charge (0..1 of charge_sec).
##    A shot released before `charge_sec` (5% grace) is rejected and costs nothing.
##  - Pierces up to `pierce` targets (full damage each), range_m. Normal shots stop at the first wall.
##  - Overcharge: hold >= `overcharge_sec` -> damage x`overcharge_mult` AND the beam punches through up to
##    `wall_pierce_m` m of total wall thickness (a 0.5 m wall passes, a 0.6 m wall stops it).
##  - Senior "Merge Conflict": overrides overcharge_sec = 1.0.
##  - Grad "Thesis Defense": a kill refunds `kill_refund` round (at most one refund per shot).

const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
const FX := preload("res://entities/weapons/fx/WeaponFX.gd")

const COL_BEAM := Color(0.96, 0.97, 1.0)
const COL_ION := Color(0.49, 0.98, 1.0)
const COL_STICKY := Color(1.0, 0.93, 0.35)
const CHARGE_GRACE := 0.95


static func _dtype(stats: Dictionary) -> StringName:
	var t: String = String(stats.get("damage_type", "railgun"))
	return StringName(t if t != "" else "railgun")


static func _range(stats: Dictionary) -> float:
	var r: float = BC.sf(stats, "range_m", 0.0)
	return r if r > 0.0 else 220.0


## Hold seconds from the release params. Host-sanitized values win (B-rig: host_hold_sec / host_charge are clamped
## to what the host measured since the owner's trigger-down notice); the client's hold_sec / charge are only used
## for host-local fires where the rig set no host_* value. With nothing at all, assume a full charge.
static func hold_seconds(stats: Dictionary, params: Dictionary) -> float:
	var cs: float = maxf(0.0, BC.sf(stats, "charge_sec", 0.0))
	for k: String in ["host_hold_sec", "hold_sec"]:
		var hv: Variant = params.get(k, null)
		if hv is float or hv is int:
			return maxf(0.0, float(hv)) if is_finite(float(hv)) else 0.0
		var ck: String = "host_charge" if k == "host_hold_sec" else "charge"
		var cv: Variant = params.get(ck, null)
		if cv is float or cv is int:
			return (clampf(float(cv), 0.0, 1.0) if is_finite(float(cv)) else 0.0) * cs
	return cs


static func is_overcharged(stats: Dictionary, params: Dictionary) -> bool:
	return hold_seconds(stats, params) + 1e-4 >= BC.eff_pf(stats, "overcharge_sec", 1.5)


# =============================================================================== server

static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	if not origin.is_finite() or not dir.is_finite() or dir.length_squared() < 1e-8:
		return {"ok": false}
	var cs: float = maxf(0.0, BC.sf(stats, "charge_sec", 0.0))
	var hold: float = hold_seconds(stats, params)
	if cs > 0.0 and hold + 1e-4 < cs * CHARGE_GRACE:
		return {"ok": false, "reason": "undercharged", "hold": hold}
	var d: Vector3 = dir.normalized()
	var over: bool = is_overcharged(stats, params)
	var dmg: float = BC.sf(stats, "damage", 0.0)
	if over:
		dmg *= BC.pf(stats, "overcharge_mult", 1.8)
	var dtype: StringName = _dtype(stats)
	var range_m: float = _range(stats)
	var max_targets: int = maxi(1, BC.pi_(stats, "pierce", 3))
	var wall_m: float = BC.pf(stats, "wall_pierce_m", 0.5) if over else 0.0
	var hits: Array = BC.pierce(ctx, origin, d, range_m, max_targets, wall_m)
	var end: Vector3 = BC.pierce_end(ctx, hits, origin, d, range_m)

	var fx: Dictionary = {"ok": true, "origin": origin, "dir": d, "overcharge": over, "hold": hold}
	var impacts: Array = []
	var dealt_total: float = 0.0
	var kills: int = 0
	var targets_hit: int = 0
	for hv: Variant in hits:
		if not (hv is Dictionary):
			continue
		var h: Dictionary = hv
		var pos: Vector3 = h.get("position", end)
		var normal: Vector3 = h.get("normal", -d)
		var t: Node = h.get("target", null) as Node
		if t == null or not is_instance_valid(t) or BC.is_dead(t):
			impacts.append(BC.impact_rec(pos, normal, "world"))
			continue
		var wp: bool = bool(h.get("weakpoint", false))
		var opts: Dictionary = {}
		if h.get("wp_area", null) != null:
			opts["wp_area"] = h["wp_area"]
		var res: Dictionary = BC.deal(ctx, t, dmg, dtype, pos, wp, opts)
		targets_hit += 1
		dealt_total += float(res.get("dealt", 0.0))
		if bool(res.get("killed", false)):
			kills += 1
		impacts.append(BC.impact_rec(pos, normal, BC.hit_kind(t, wp)))
	fx["end"] = end
	fx["targets"] = targets_hit
	if not impacts.is_empty():
		fx["impacts"] = impacts
	if dealt_total > 0.0:
		fx["dealt"] = dealt_total
	if kills > 0:
		fx["kill"] = true
		fx["kills"] = kills
		if BC.has_perk(stats, "grad"):
			var refund: int = maxi(0, int(BC.perk_pf(stats, "grad", "kill_refund", 1.0)))
			if refund > 0:
				fx["ammo"] = BC.sf(stats, "ammo_per_shot", 1.0) - float(refund)
				fx["refund"] = refund
				fx["refund_reason"] = "thesis_defense"
	return fx


# =============================================================================== client

static func _draw_beam(rig, stats: Dictionary, from: Vector3, to: Vector3, over: bool, local: bool) -> void:
	var parent: Node = BC.fx_parent(rig)
	if parent == null:
		return
	var d: Vector3 = (to - from).normalized() if to.distance_squared_to(from) > 1e-6 else Vector3.FORWARD
	var beam_col: Color = BC.color(stats, "color", COL_BEAM)
	var ion_col: Color = BC.color(stats, "color2", COL_ION)
	if not local:
		FX.muzzle_world(parent, from, d, ion_col, 2.0)
	# white-hot core + the lingering ion trail
	FX.tracer(parent, from, to, beam_col, 0.09 if over else 0.06, 0.12)
	FX.tracer(parent, from, to, ion_col, 0.16 if over else 0.11, 1.6 if over else 1.1)
	FX.light_flash(parent, from + d * 0.5, ion_col, 9.0 if over else 6.0, 9.0, 0.12)
	if over:
		FX.beam_arc(parent, from, to, ion_col, 0.25, 0.35, 0.02)


static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	var cs: float = maxf(0.0, BC.sf(stats, "charge_sec", 0.0))
	if cs > 0.0 and hold_seconds(stats, params) + 1e-4 < cs * CHARGE_GRACE:
		return
	var over: bool = is_overcharged(stats, params)
	var muzzle: Vector3 = BC.muzzle_pos(rig, origin)
	var r: Dictionary = BC.local_ray_end(rig, origin, dir.normalized(), _range(stats))
	_draw_beam(rig, stats, muzzle, r["end"], over, true)
	BC.sfx_weapon(rig, BC.weapon_id(stats), &"fire", muzzle)
	if over:
		BC.sfx(rig, BC.sfx_id(stats, "overcharge", "wpn_rail_overcharge"), muzzle)


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if not bool(fx.get("ok", false)):
		return
	var origin: Vector3 = fx.get("origin", Vector3.ZERO)
	var end: Vector3 = fx.get("end", origin)
	var over: bool = bool(fx.get("overcharge", false))
	var parent: Node = BC.fx_parent(rig)
	if not is_shooter:
		var from: Vector3 = origin
		if rig != null and is_instance_valid(rig) and rig.has_method(&"get_remote_muzzle_position"):
			var v: Variant = rig.call(&"get_remote_muzzle_position", origin)
			if v is Vector3:
				from = v
		_draw_beam(rig, stats, from, end, over, false)
		BC.sfx_weapon(rig, BC.weapon_id(stats), &"fire", from)
		if over:
			BC.sfx(rig, BC.sfx_id(stats, "overcharge", "wpn_rail_overcharge"), from)
	elif parent != null:
		# The shooter predicted to the local aim point; redraw the authoritative ion trail to the real end
		# (a pierce can travel well past the first target). When it pierced, the local predict stopped at the first
		# body, so the full-strength lingering ion trail must come from here or the pierce reads as a stop.
		var pierced: bool = int(fx.get("targets", 0)) >= 2
		FX.tracer(parent, BC.muzzle_pos(rig, origin), end, BC.color(stats, "color2", COL_ION),
				(0.16 if over else 0.11) if pierced else 0.05, (1.6 if over else 1.1) if pierced else 0.5)
	var imps: Array = fx.get("impacts", [])
	BC.draw_impacts(rig, imps, BC.color(stats, "color2", COL_ION), &"rail", &"rail")
	if not imps.is_empty():
		BC.sfx_weapon(rig, BC.weapon_id(stats), &"impact", (imps[0] as Dictionary).get("p", end))
	if parent == null:
		return
	# The signature gag: a "DO NOT DELETE" sticky note where the beam ends.
	var last_n: Vector3 = Vector3.UP
	var last_p: Vector3 = end
	if not imps.is_empty():
		var lr: Dictionary = imps[imps.size() - 1]
		last_n = lr.get("n", Vector3.UP)
		last_p = lr.get("p", end)
		if String(lr.get("k", "world")) == "world":
			FX.decal_stick(parent, last_p, last_n, &"sticky", 14.0)
	FX.text_pop(parent, last_p + last_n * 0.25 + Vector3.UP * 0.4, "DO NOT DELETE", COL_STICKY, 0.4, 1.6)
	BC.sfx(rig, BC.sfx_id(stats, "sticky_note", "wpn_rail_sticky"), last_p, {"volume_db": -4.0})
	if int(fx.get("targets", 0)) >= 2 and is_shooter:
		FX.text_pop(parent, last_p + Vector3.UP * 1.0, "git push --force x%d" % int(fx["targets"]), COL_ION, 0.35, 1.2)
	if int(fx.get("refund", 0)) > 0 and is_shooter:
		FX.text_pop(parent, last_p + Vector3.UP * 1.5, "DEFENDED +%d" % int(fx["refund"]), COL_STICKY, 0.4, 1.2)
