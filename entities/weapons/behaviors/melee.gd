extends RefCounted
## melee.gd: behavior for the Boilermaker Sledge (weapon #11, kind "melee", fire_mode "melee_charge").
## Owner: weapons worker E. Contract: entities/weapons/WEAPONS_CONTRACT.md §4. Static functions only.
##
## Tap  = SWING: `damage` (95 kinetic Common) to up to MAX_SWING_TARGETS robots in a cone
##        (params.reach_m 2.6 m, SWING_HALF_ANGLE 35° = 70° arc), one swing per params.swing_sec (0.8 s).
## Hold >= params.slam_hold_sec (0.7 s), release = SLAM centred on the ground point under the player
##        (physics raycast vs WORLD_STATIC, never y = 0):
##          damage = params.slam_damage (220) for robots within SLAM_FULL_RADIUS (2.5 m, i.e. the sledge's reach),
##          then LINEAR FALLOFF to SLAM_EDGE_FRACTION (40% = 88) at params.slam_radius (6 m); nothing beyond.
##          Every robot in the 6 m shockwave is staggered params.slam_stagger (1.2 s) and knocked outward.
## BRITTLE: EnemyBase already multiplies kinetic damage x3 on a BRITTLE_FROZEN robot (and consumes the freeze).
##        We pass the plain number (95 / 220) so the total is x3, never x9.
## RIVET: a strike (swing or slam) that hits a frozen robot awards params.rivet_bb (+10 BB) per frozen robot,
##        checked BEFORE the damage call (the shatter consumes the freeze).
## Perks (active when listed in stats.active_perks):
##   senior strike_while_hot: params.slam_hold_sec 0.45 (def override, applied by compute_stats; is_slam reads it).
##   grad earn_your_rivets: params.rivet_bb 25 (def override) + heal the swinger perk.params.slam_kill_heal (10 HP)
##        per robot killed by a slam (ctx.heal_player).

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const SWING_HALF_ANGLE := 35.0
const MAX_SWING_TARGETS := 3
const SLAM_FULL_RADIUS := 2.5
const SLAM_EDGE_FRACTION := 0.4
const RATE_TOLERANCE := 0.15  # host accepts a swing up to 0.15 s early (latency / input buffer)
const FORGE := Color(1.0, 0.48, 0.12)
const DUST := Color(0.62, 0.55, 0.45, 0.85)
const L_WORLD := 1


static func _p(stats: Dictionary, key: String, fallback: float) -> float:
	var params: Variant = stats.get("params", {})
	if params is Dictionary and (params as Dictionary).has(key):
		return float(params[key])
	return fallback


static func _state(entry: Dictionary) -> Dictionary:
	if not entry.has("state") or not (entry["state"] is Dictionary):
		entry["state"] = {}
	return entry["state"]


static func _now(ctx) -> float:
	if ctx != null and ctx.get("now") != null:
		return float(ctx.get("now"))
	return Time.get_ticks_msec() / 1000.0


## True when the release counts as a charged slam. Derived ONLY from a hold duration (never from client
## "slam"/"charged"/"charge" flags): prefers the host-measured `host_hold_sec`, else the rig-sanitized `hold_sec`.
const HOST_HOLD_KEY := "host_hold_sec"

static func is_slam(stats: Dictionary, params: Dictionary) -> bool:
	var need := _p(stats, "slam_hold_sec", 0.7)
	var held := -1.0
	if params.has(HOST_HOLD_KEY):
		held = float(params[HOST_HOLD_KEY])
	elif params.has("hold_sec"):
		held = float(params["hold_sec"])
	if not is_finite(held):
		return false
	return clampf(held, 0.0, 30.0) >= need - 0.001


## Slam damage at horizontal distance `d` from the slam centre (documented falloff).
static func slam_damage_at(stats: Dictionary, d: float) -> float:
	var full := _p(stats, "slam_damage", 220.0)
	var radius := _p(stats, "slam_radius", 6.0)
	if d > radius:
		return 0.0
	if d <= SLAM_FULL_RADIUS:
		return full
	var t := clampf((d - SLAM_FULL_RADIUS) / maxf(0.001, radius - SLAM_FULL_RADIUS), 0.0, 1.0)
	return full * lerpf(1.0, SLAM_EDGE_FRACTION, t)


static func is_frozen(t: Node) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if t.has_method(&"is_brittle_frozen"):
		return bool(t.call(&"is_brittle_frozen"))
	if t.has_method(&"is_frozen"):
		return bool(t.call(&"is_frozen"))
	return bool(t.get_meta(&"pve_frozen", false))


static func can_fire(entry: Dictionary, stats: Dictionary) -> bool:
	return true


static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	var st := _state(entry)
	var now := _now(ctx)
	var swing_sec := _p(stats, "swing_sec", 0.8)
	if now + RATE_TOLERANCE < float(st.get("ready_t", -1.0)):
		return {"ok": false, "why": "rate"}
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var fx: Dictionary
	if is_slam(stats, params):
		fx = _do_slam(ctx, stats, origin, d)
	else:
		fx = _do_swing(ctx, stats, origin, d)
	st["ready_t"] = now + swing_sec
	st["last_mode"] = fx.get("mode", "swing")
	fx["ok"] = true
	fx["ammo"] = 0
	return fx


static func _do_swing(ctx, stats: Dictionary, origin: Vector3, dir: Vector3) -> Dictionary:
	var reach := _p(stats, "reach_m", 2.6)
	var dmg := float(stats.get("damage", 95.0))
	var dtype := StringName(str(stats.get("damage_type", "kinetic")))
	var targets := _targets_in_cone(ctx, origin, dir, reach, SWING_HALF_ANGLE)
	targets.sort_custom(func(a: Node, b: Node) -> bool:
		return (a as Node3D).global_position.distance_squared_to(origin) < (b as Node3D).global_position.distance_squared_to(origin))
	var hits: Array = []
	var rivets := 0
	var total := 0.0
	for t: Node in targets:
		if hits.size() >= MAX_SWING_TARGETS:
			break
		var frozen := is_frozen(t)
		var hp := _hit_point(t, origin)
		var r := _deal(ctx, t, dmg, dtype, hp)
		total += float(r.get("dealt", 0.0))
		if frozen:
			rivets += 1
		hits.append({"p": hp, "f": frozen, "k": bool(r.get("killed", false))})
		_status(ctx, t, &"knockback", {"vec": (Vector3(dir.x, 0.0, dir.z).normalized() * 2.5) + Vector3.UP * 0.5})
	_award_rivets(ctx, stats, rivets)
	return {"mode": "swing", "o": origin, "d": dir, "hits": hits, "rivet": rivets, "total": total}


static func _do_slam(ctx, stats: Dictionary, origin: Vector3, dir: Vector3) -> Dictionary:
	var radius := _p(stats, "slam_radius", 6.0)
	var stagger := _p(stats, "slam_stagger", 1.2)
	var dtype := StringName(str(stats.get("damage_type", "kinetic")))
	var center := ground_below(ctx, origin)
	var targets := _targets_in_radius(ctx, center, radius)
	var hits: Array = []
	var rivets := 0
	var total := 0.0
	for t: Node in targets:
		if t == null or not is_instance_valid(t) or not (t is Node3D):
			continue
		var tp := (t as Node3D).global_position
		var flat := Vector3(tp.x - center.x, 0.0, tp.z - center.z)
		var dmg := slam_damage_at(stats, flat.length())
		if dmg <= 0.0:
			continue
		var frozen := is_frozen(t)
		var hp := tp + Vector3(0, 0.8, 0)
		var r := _deal(ctx, t, dmg, dtype, hp)
		total += float(r.get("dealt", 0.0))
		if frozen:
			rivets += 1
		_status(ctx, t, &"stagger", {"sec": stagger})
		var away := flat.normalized() if flat.length() > 0.05 else Vector3(dir.x, 0, dir.z).normalized()
		_status(ctx, t, &"knockback", {"vec": away * 6.0 + Vector3.UP * 3.0})
		hits.append({"p": hp, "f": frozen, "k": bool(r.get("killed", false)), "dmg": dmg})
	_award_rivets(ctx, stats, rivets)
	var kills := 0
	for h: Dictionary in hits:
		if bool(h["k"]):
			kills += 1
	var healed := 0.0
	if kills > 0 and has_perk(stats, "earn_your_rivets"):
		healed = perk_param(stats, "earn_your_rivets", "slam_kill_heal", 10.0) * kills
		var owner: Variant = ctx.get("owner") if ctx != null else null
		if ctx != null and ctx.has_method(&"heal_player"):
			ctx.heal_player(owner, healed)
		elif owner is Object and (owner as Object).has_method(&"heal"):
			(owner as Object).call(&"heal", healed)
	return {"mode": "slam", "o": origin, "d": dir, "c": center, "r": radius, "hits": hits, "rivet": rivets, "total": total, "heal": healed}


static func has_perk(stats: Dictionary, id: String) -> bool:
	var active: Variant = stats.get("active_perks", [])
	if active is Array:
		for p: Variant in active:
			if str(p) == id:
				return true
	return false


static func perk_param(stats: Dictionary, id: String, key: String, fallback: float) -> float:
	var perks: Variant = stats.get("perks", {})
	if perks is Dictionary:
		for tier: Variant in (perks as Dictionary).keys():
			var pd: Variant = perks[tier]
			if pd is Dictionary and str((pd as Dictionary).get("id", "")) == id:
				var pp: Variant = (pd as Dictionary).get("params", {})
				if pp is Dictionary and (pp as Dictionary).has(key):
					return float(pp[key])
	return _p(stats, key, fallback)


static func _award_rivets(ctx, stats: Dictionary, rivets: int) -> void:
	if rivets <= 0:
		return
	var bb := int(round(_p(stats, "rivet_bb", 10.0))) * rivets
	if ctx != null and ctx.has_method(&"award_bb"):
		ctx.award_bb(bb, "rivet")
	elif ctx != null and ctx.get("owner") != null:
		var o: Object = ctx.get("owner")
		if o.has_method(&"add_boiler_bucks"):
			o.call(&"add_boiler_bucks", bb)


## Ground point under `from` (physics ray vs WORLD_STATIC, up to 6 m down). Falls back to the player's feet.
static func ground_below(ctx, from: Vector3) -> Vector3:
	var owner: Node3D = ctx.get("owner") as Node3D if ctx != null else null
	var start := owner.global_position + Vector3(0, 0.5, 0) if (owner != null and owner.is_inside_tree()) else from
	var space: PhysicsDirectSpaceState3D = null
	if ctx != null and ctx.get("space") is PhysicsDirectSpaceState3D:
		space = ctx.get("space")
	elif owner != null and owner.is_inside_tree():
		space = owner.get_world_3d().direct_space_state
	if space != null:
		var excl: Array[RID] = []
		if owner is CollisionObject3D:
			excl.append((owner as CollisionObject3D).get_rid())
		var q := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN * 6.5, L_WORLD, excl)
		var r := space.intersect_ray(q)
		if not r.is_empty():
			return r["position"]
	return owner.global_position if owner != null else from - Vector3(0, 1.6, 0)


static func _hit_point(t: Node, origin: Vector3) -> Vector3:
	if not (t is Node3D):
		return origin
	var c := (t as Node3D).global_position + Vector3(0, 1.0, 0)
	return origin + (c - origin).limit_length(maxf(0.0, origin.distance_to(c) - 0.35))


static func _deal(ctx, t: Node, amount: float, dtype: StringName, hit_pos: Vector3) -> Dictionary:
	if ctx != null and ctx.has_method(&"deal_damage"):
		var r: Variant = ctx.deal_damage(t, amount, dtype, hit_pos, false, {})
		return r if r is Dictionary else {}
	if t.has_method(&"apply_damage"):
		var src: Node = ctx.get("owner") if ctx != null else null
		var v: Variant = t.call(&"apply_damage", amount, hit_pos, src, dtype, false)
		return {"dealt": float(v) if (v is float or v is int) else amount}
	return {}


static func _status(ctx, t: Node, status: StringName, p: Dictionary) -> void:
	if ctx != null and ctx.has_method(&"apply_status"):
		ctx.apply_status(t, status, p)
		return
	if status == &"stagger" and t.has_method(&"apply_stagger"):
		t.call(&"apply_stagger", float(p.get("sec", 1.0)))
	elif status == &"knockback" and t.has_method(&"apply_knockback"):
		t.call(&"apply_knockback", p.get("vec", Vector3.ZERO))


static func _targets_in_cone(ctx, origin: Vector3, dir: Vector3, range_m: float, half_deg: float) -> Array:
	if ctx != null and ctx.has_method(&"targets_in_cone"):
		var a: Variant = ctx.targets_in_cone(origin, dir, range_m, half_deg, {})
		return Array(a) if a is Array else []
	var out: Array = []
	var cos_lim := cos(deg_to_rad(half_deg))
	for n: Node in _enemy_nodes(ctx):
		var p := (n as Node3D).global_position
		# Test the robot's centre line (feet .. 1.8 m): nearest point to the swing origin.
		var c := Vector3(p.x, clampf(origin.y, p.y, p.y + 1.8), p.z)
		var v := c - origin
		var dist := v.length()
		if dist > range_m + 0.4:
			continue
		if dist < 0.6 or v.normalized().dot(dir) >= cos_lim:
			out.append(n)
	return out


static func _targets_in_radius(ctx, center: Vector3, radius: float) -> Array:
	if ctx != null and ctx.has_method(&"targets_in_radius"):
		var a: Variant = ctx.targets_in_radius(center, radius, {})
		return Array(a) if a is Array else []
	var out: Array = []
	for n: Node in _enemy_nodes(ctx):
		var p := (n as Node3D).global_position
		if Vector3(p.x - center.x, 0, p.z - center.z).length() <= radius and absf(p.y - center.y) <= 3.0:
			out.append(n)
	return out


static func _enemy_nodes(ctx) -> Array:
	var out: Array = []
	var owner: Node = ctx.get("owner") as Node if ctx != null else null
	if owner == null or not owner.is_inside_tree():
		return out
	for n: Node in owner.get_tree().get_nodes_in_group(&"enemies"):
		if n is Node3D and n.get(&"is_dead") != true:
			out.append(n)
	return out


# ----------------------------------------------------------------------------------------------- client side
static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	if rig == null or not (rig is Node) or not (rig as Node).is_inside_tree():
		return
	if is_slam(stats, params):
		_sfx(rig, _sfx_id(stats, "fire_alt", "wpn_sledge_slam"), origin)
		var owner: Node3D = (rig as Node).get(&"owner_player") as Node3D
		var center := _ground_from_node(rig, owner, origin)
		_slam_fx(rig, center, _p(stats, "slam_radius", 6.0))
		_trauma(rig, _trauma_amount(stats, 0.55))
	else:
		_sfx_weapon(rig, stats, &"fire", origin)
		_trauma(rig, _trauma_amount(stats, 0.55) * 0.25)


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if rig == null or not (rig is Node) or not (rig as Node).is_inside_tree():
		return
	var parent := FX.world_parent(rig)
	var mode := str(fx.get("mode", "swing"))
	if not is_shooter:
		if mode == "slam":
			_sfx(rig, _sfx_id(stats, "fire_alt", "wpn_sledge_slam"), fx.get("c", fx.get("o", Vector3.ZERO)))
			_slam_fx(rig, fx.get("c", Vector3.ZERO), float(fx.get("r", 6.0)))
		else:
			_sfx_weapon(rig, stats, &"fire", fx.get("o", Vector3.ZERO))
	var hits: Array = fx.get("hits", [])
	for h: Variant in hits:
		if not (h is Dictionary):
			continue
		var p: Vector3 = (h as Dictionary).get("p", Vector3.ZERO)
		var frozen := bool((h as Dictionary).get("f", false))
		_sfx_weapon(rig, stats, &"impact", p)
		FX.impact(parent, p, Vector3.UP, FORGE, &"spark", 1.3)
		FX.burst(parent, p, FORGE, 14, 5.5, 0.35, 0.05)
		if frozen:
			_sfx(rig, _sfx_id(stats, "rivet", "wpn_sledge_rivet"), p)
			FX.burst(parent, p, Color(0.75, 0.92, 1.0), 22, 7.0, 0.6, 0.07)
			if is_shooter:
				FX.text_pop(parent, p + Vector3(0, 0.9, 0), "+%d RIVET" % int(round(_p(stats, "rivet_bb", 10.0))), Color(1.0, 0.82, 0.25), 0.45, 1.1)
	if is_shooter and hits.size() > 0 and mode == "swing":
		_trauma(rig, _trauma_amount(stats, 0.55) * 0.35)


static func _slam_fx(from: Node, center: Vector3, radius: float) -> void:
	var parent := FX.world_parent(from)
	if parent == null:
		return
	var up := Vector3.UP
	FX.light_flash(parent, center + up * 0.6, FORGE, 6.0, radius * 1.5, 0.16)
	FX.impact(parent, center, up, FORGE, &"dust", 2.0)
	FX.ring(parent, center + up * 0.08, radius, DUST, 0.55, 0.6)
	FX.ring(parent, center + up * 0.12, radius * 0.55, FORGE, 0.3, 0.25)
	FX.burst(parent, center + up * 0.2, DUST, 30, 6.5, 0.6, 0.1)
	FX.burst(parent, center + up * 0.3, FORGE, 18, 8.0, 0.35, 0.05)
	FX.smoke_puff(parent, center + up * 0.4, DUST, radius * 0.45, 1.4)
	FX.decal_stick(parent, center, up, &"scorch", 8.0)


static func _ground_from_node(rig, owner: Node3D, fallback: Vector3) -> Vector3:
	var start := owner.global_position + Vector3(0, 0.5, 0) if (owner != null and owner.is_inside_tree()) else fallback
	var space := (rig as Node3D).get_world_3d().direct_space_state if rig is Node3D else null
	if space != null:
		var excl: Array[RID] = []
		if owner is CollisionObject3D:
			excl.append((owner as CollisionObject3D).get_rid())
		var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN * 6.5, L_WORLD, excl))
		if not r.is_empty():
			return r["position"]
	return owner.global_position if owner != null else fallback - Vector3(0, 1.6, 0)


static func _trauma_amount(stats: Dictionary, fallback: float) -> float:
	var rc: Variant = stats.get("recoil", {})
	if rc is Dictionary and (rc as Dictionary).has("trauma"):
		return maxf(float(rc["trauma"]), 0.0) if float(rc["trauma"]) > 0.0 else fallback
	return fallback


static func _trauma(rig, amount: float) -> void:
	var vp := (rig as Node).get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null and cam.has_method(&"add_trauma"):
		cam.call(&"add_trauma", amount)


static func _sfx_id(stats: Dictionary, key: String, fallback: String) -> StringName:
	var s: Variant = stats.get("sfx", {})
	if s is Dictionary and str((s as Dictionary).get(key, "")) != "":
		return StringName(str(s[key]))
	return StringName(fallback)


static func _sfx_weapon(rig, stats: Dictionary, event: StringName, pos: Vector3) -> void:
	var ad := (rig as Node).get_tree().root.get_node_or_null(^"AudioDirector")
	if ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", StringName(str(stats.get("id", "boilermaker_sledge"))), event, pos)


static func _sfx(rig, id: StringName, pos: Variant = null, opts: Dictionary = {}) -> void:
	var ad := (rig as Node).get_tree().root.get_node_or_null(^"AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", id, pos, opts)
