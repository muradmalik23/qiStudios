extends RefCounted
## Shared static helpers for worker C's behaviors (hitscan / projectile / pellets / rail).
## Owner: Weapons worker C. Usage: const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
## Everything is null-safe and headless-safe.

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const PhysicsLayersScript := preload("res://core/PhysicsLayers.gd")

const WET_WEATHER_TOKENS: Array[String] = ["rain", "storm", "thunder", "drizzle", "shower"]


# ------------------------------------------------------------------ stats / params

static func param(stats: Dictionary, key: String, default_value: Variant) -> Variant:
	var p: Variant = stats.get("params", {})
	if p is Dictionary and (p as Dictionary).has(key):
		var v: Variant = (p as Dictionary)[key]
		if v != null:
			return v
	return default_value


static func pf(stats: Dictionary, key: String, default_value: float) -> float:
	var v: Variant = param(stats, key, default_value)
	if v is float or v is int:
		return float(v)
	return default_value


static func pi_(stats: Dictionary, key: String, default_value: int) -> int:
	var v: Variant = param(stats, key, default_value)
	if v is float or v is int:
		return int(round(float(v)))
	return default_value


static func sf(stats: Dictionary, key: String, default_value: float) -> float:
	var v: Variant = stats.get(key, default_value)
	if v is float or v is int:
		var f: float = float(v)
		if is_finite(f):
			return f
	return default_value


static func weapon_id(stats: Dictionary, ctx: Variant = null) -> StringName:
	var id_v: Variant = stats.get("id", &"")
	if String(id_v) != "":
		return StringName(id_v)
	if ctx != null and "weapon_id" in ctx:
		return StringName(ctx.weapon_id)
	return &""


## True when the perk tier ("senior" / "grad") of this weapon is active (works with any perk id A picks).
static func has_perk(stats: Dictionary, tier_key: String) -> bool:
	var perks: Variant = stats.get("perks", {})
	var active: Variant = stats.get("active_perks", [])
	if not (perks is Dictionary) or not (active is Array):
		return false
	var entry: Variant = (perks as Dictionary).get(tier_key, {})
	if not (entry is Dictionary):
		return false
	var pid: String = String((entry as Dictionary).get("id", ""))
	if pid == "":
		return false
	for a: Variant in active:
		if String(a) == pid:
			return true
	return false


static func perk_dict(stats: Dictionary, tier_key: String) -> Dictionary:
	var perks: Variant = stats.get("perks", {})
	if perks is Dictionary:
		var e: Variant = (perks as Dictionary).get(tier_key, {})
		if e is Dictionary:
			return e
	return {}


## Perk param (from perks.<tier>.params) when that perk is active, else default_value.
static func perk_param(stats: Dictionary, tier_key: String, key: String, default_value: Variant) -> Variant:
	if not has_perk(stats, tier_key):
		return default_value
	var p: Variant = perk_dict(stats, tier_key).get("params", {})
	if p is Dictionary and (p as Dictionary).has(key) and (p as Dictionary)[key] != null:
		return (p as Dictionary)[key]
	return default_value


static func perk_pf(stats: Dictionary, tier_key: String, key: String, default_value: float) -> float:
	var v: Variant = perk_param(stats, tier_key, key, default_value)
	return float(v) if (v is float or v is int) else default_value


## Effective mechanic param: an active perk's `overrides[key]` (grad first, then senior) wins over params[key].
## Safe whether or not compute_stats already merged the override (it is an absolute value, never additive).
static func eff_pf(stats: Dictionary, key: String, default_value: float) -> float:
	for tier: String in ["grad", "senior"]:
		if has_perk(stats, tier):
			var o: Variant = perk_dict(stats, tier).get("overrides", {})
			if o is Dictionary and (o as Dictionary).has(key):
				var v: Variant = (o as Dictionary)[key]
				if v is float or v is int:
					return float(v)
	return pf(stats, key, default_value)


## "Office Hours" mark (carbine senior): +X% damage taken while marked. Stored as metas on the enemy.
static func mark_target(target: Node, mult: float, sec: float) -> void:
	if target == null or not is_instance_valid(target) or mult <= 1.0 or sec <= 0.0:
		return
	target.set_meta(&"pve_marked_until", Time.get_ticks_msec() + int(sec * 1000.0))
	target.set_meta(&"pve_marked_mult", mult)


static func marked_mult(target: Node) -> float:
	if target == null or not is_instance_valid(target) or not target.has_meta(&"pve_marked_until"):
		return 1.0
	if Time.get_ticks_msec() >= int(target.get_meta(&"pve_marked_until", 0)):
		return 1.0
	return maxf(1.0, float(target.get_meta(&"pve_marked_mult", 1.0)))


## True when the WeaponContext applies the mark itself (B adds `const HANDLES_MARKED := true`), so C never doubles it.
static func ctx_handles_marked(ctx: Variant) -> bool:
	if ctx == null or not (ctx is Object):
		return false
	var s: Variant = (ctx as Object).get_script()
	if s is Script:
		return (s as Script).get_script_constant_map().has("HANDLES_MARKED")
	return false


static func color(stats: Dictionary, key: String, fallback: Color) -> Color:
	var v: Variant = stats.get(key, null)
	if v is Color:
		return v
	if v is String or v is StringName:
		var s: String = String(v)
		if s != "" and Color.html_is_valid(s):
			return Color.html(s)
	return fallback


static func state(entry: Dictionary) -> Dictionary:
	if not entry.has("state") or not (entry["state"] is Dictionary):
		entry["state"] = {}
	return entry["state"]


## Seed shared by predict() and server_fire(): both receive the identical origin/dir sent by the client,
## so pellet/spread patterns match on every peer without extra net traffic.
static func shot_seed(origin: Vector3, dir: Vector3, params: Dictionary) -> int:
	if params.has("seq"):
		return hash([int(params["seq"]), origin.snapped(Vector3.ONE * 0.01)])
	return hash([origin.snapped(Vector3.ONE * 0.001), dir.snapped(Vector3.ONE * 0.0001)])


static func spread_dir(dir: Vector3, spread_deg: float, rng: RandomNumberGenerator) -> Vector3:
	var d: Vector3 = dir.normalized() if dir.length_squared() > 1e-8 else Vector3.FORWARD
	if spread_deg <= 0.001:
		return d
	var up: Vector3 = Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var right: Vector3 = d.cross(up).normalized()
	var up2: Vector3 = right.cross(d).normalized()
	# uniform disc inside the cone
	var r: float = sqrt(rng.randf()) * tan(deg_to_rad(spread_deg))
	var a: float = rng.randf() * TAU
	return (d + right * cos(a) * r + up2 * sin(a) * r).normalized()


static func effective_spread(stats: Dictionary, params: Dictionary) -> float:
	var s: float = sf(stats, "spread_deg", 0.0)
	if bool(params.get("ads", false)):
		s *= sf(stats, "ads_spread_mult", 0.5)
	return maxf(0.0, s)


# ------------------------------------------------------------------ audio (AudioDirector only)

static func _audio_director(node: Node) -> Node:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree:
			return (ml as SceneTree).root.get_node_or_null(^"AudioDirector")
		return null
	return node.get_node_or_null(^"/root/AudioDirector")


static func sfx_weapon(rig: Node, wid: StringName, event: StringName, pos: Variant) -> void:
	if rig != null and is_instance_valid(rig) and rig.has_method(&"sfx_weapon"):
		rig.call(&"sfx_weapon", wid, event, pos)
		return
	var ad: Node = _audio_director(rig)
	if ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", wid, event, pos)


static func sfx(rig: Node, id: StringName, pos: Variant = null, opts: Dictionary = {}) -> void:
	if id == &"":
		return
	if rig != null and is_instance_valid(rig) and rig.has_method(&"sfx"):
		rig.call(&"sfx", id, pos, opts)
		return
	var ad: Node = _audio_director(rig)
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", id, pos, opts)


static func sfx_id(stats: Dictionary, key: String, fallback: String) -> StringName:
	var s: Variant = stats.get("sfx", {})
	if s is Dictionary and String((s as Dictionary).get(key, "")) != "":
		return StringName((s as Dictionary)[key])
	return StringName(fallback)


# ------------------------------------------------------------------ rig / world helpers

static func fx_parent(rig: Node) -> Node:
	return FX.world_parent(rig)


static func muzzle_pos(rig: Node, fallback: Vector3) -> Vector3:
	if rig != null and is_instance_valid(rig) and rig.has_method(&"get_muzzle_world_position"):
		var v: Variant = rig.call(&"get_muzzle_world_position")
		if v is Vector3 and (v as Vector3).is_finite() and (v as Vector3) != Vector3.ZERO:
			return v
	return fallback


static func owner_of(rig: Node) -> Node:
	if rig == null or not is_instance_valid(rig):
		return null
	for key: String in ["owner_player", "_owner_player"]:
		if key in rig:
			var o: Variant = rig.get(key)
			if o is Node and is_instance_valid(o):
				return o
	return null


static func find_pm(from: Node) -> Node:
	if from == null or not is_instance_valid(from) or not from.is_inside_tree():
		return null
	return from.get_tree().get_first_node_in_group(&"projectile_manager")


static func node_from_path(from: Node, path: String) -> Node:
	if path == "" or from == null or not is_instance_valid(from) or not from.is_inside_tree():
		return null
	return from.get_tree().root.get_node_or_null(NodePath(path))


static func path_of(n: Node) -> String:
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return ""
	return str(n.get_path())


## Local (cosmetic) ray for predict(): world + enemies, excluding the shooter's bodies.
static func local_ray_end(rig: Node, origin: Vector3, dir: Vector3, range_m: float) -> Dictionary:
	var end: Vector3 = origin + dir * range_m
	var out: Dictionary = {"end": end, "hit": false, "normal": -dir}
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree() or not (rig is Node3D):
		return out
	var w: World3D = (rig as Node3D).get_world_3d()
	if w == null:
		return out
	var space: PhysicsDirectSpaceState3D = w.direct_space_state
	if space == null:
		return out
	var excl: Array[RID] = []
	var own: Node = owner_of(rig)
	if own is CollisionObject3D:
		excl.append((own as CollisionObject3D).get_rid())
	for _i: int in range(8):
		var q := PhysicsRayQueryParameters3D.create(origin, end, PhysicsLayersScript.MASK_PROJ_PLAYER, excl)
		q.collide_with_areas = false
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			break
		var col: Object = hit.get("collider")
		if col is Node and (col as Node).is_in_group(&"player"):
			excl.append(hit.get("rid", RID()))
			continue
		out["end"] = hit.get("position", end)
		out["normal"] = hit.get("normal", -dir)
		out["hit"] = true
		break
	return out


# ------------------------------------------------------------------ host-side combat glue (ctx wrappers)

static func ctx_owner(ctx: Variant) -> Node:
	if ctx != null and "owner" in ctx:
		var o: Variant = ctx.owner
		if o is Node and is_instance_valid(o):
			return o
	return null


static func ctx_now(ctx: Variant) -> float:
	if ctx != null and "now" in ctx:
		var n: Variant = ctx.now
		if n is float or n is int:
			return float(n)
	return Time.get_ticks_msec() / 1000.0


static func ray(ctx: Variant, origin: Vector3, dir: Vector3, range_m: float) -> Dictionary:
	if ctx != null and ctx.has_method(&"raycast"):
		var r: Variant = ctx.raycast(origin, dir, range_m)
		if r is Dictionary:
			return r
	return {"hit": false}


## Returns {dealt, killed}. Never double-applies plasma/brittle/weakpoint (EnemyBase does that).
static func deal(ctx: Variant, target: Node, amount: float, dmg_type: StringName, hit_pos: Vector3,
		weakpoint: bool = false, opts: Dictionary = {}) -> Dictionary:
	if target == null or not is_instance_valid(target) or amount <= 0.0:
		return {"dealt": 0.0, "killed": false}
	if not ctx_handles_marked(ctx):
		amount *= marked_mult(target)
	if ctx != null and ctx.has_method(&"deal_damage"):
		var r: Variant = ctx.deal_damage(target, amount, dmg_type, hit_pos, weakpoint, opts)
		if r is Dictionary:
			return r
	return {"dealt": 0.0, "killed": false}


## Aggregated hit (pellets): several deal(..., {"no_event": true}) calls on one target are reported to the
## context's damage_dealt pipeline ONCE. The context emits (bus + rig relay); the behavior never touches the bus.
## Prefers a public ctx.emit_damage_dealt, falls back to WeaponContext._emit_damage_dealt.
static func report_dealt(ctx: Variant, target: Node, dealt: float, crit: bool, pos: Vector3) -> void:
	if ctx == null or target == null or not is_instance_valid(target) or dealt <= 0.0:
		return
	if ctx.has_method(&"emit_damage_dealt"):
		ctx.call(&"emit_damage_dealt", target, dealt, crit, pos)
	elif ctx.has_method(&"_emit_damage_dealt"):
		ctx.call(&"_emit_damage_dealt", target, dealt, crit, pos)


## ctx.raycast_pierce wrapper -> Array of hit dicts (targets in order, optional final blocking world hit with
## target == null). Falls back to a single ctx.raycast when raycast_pierce is missing.
static func pierce(ctx: Variant, origin: Vector3, dir: Vector3, range_m: float, max_targets: int, wall_m: float = 0.0) -> Array:
	if ctx != null and ctx.has_method(&"raycast_pierce"):
		var r: Variant = ctx.raycast_pierce(origin, dir, range_m, max_targets, wall_m)
		if r is Array:
			return r
	var one: Dictionary = ray(ctx, origin, dir, range_m)
	return [one] if bool(one.get("hit", false)) else []


## End point of the last pierce trace (ctx.last_pierce_end) or the range end.
static func pierce_end(ctx: Variant, hits: Array, origin: Vector3, dir: Vector3, range_m: float) -> Vector3:
	if ctx != null and "last_pierce_end" in ctx:
		var v: Variant = ctx.last_pierce_end
		if v is Vector3 and (v as Vector3) != Vector3.ZERO:
			return v
	if not hits.is_empty() and hits[hits.size() - 1] is Dictionary:
		return (hits[hits.size() - 1] as Dictionary).get("position", origin + dir * range_m)
	return origin + dir * range_m


## Nearest living enemies around `center` (ctx.targets_in_radius), excluding `exclude`.
static func near_targets(ctx: Variant, center: Vector3, radius: float, exclude: Array, max_n: int) -> Array:
	if ctx == null or not ctx.has_method(&"targets_in_radius"):
		return []
	var r: Variant = ctx.targets_in_radius(center, radius, {"exclude": exclude, "max": max_n})
	return r if r is Array else []


static func status(ctx: Variant, target: Node, id: StringName, p: Dictionary) -> void:
	if target == null or not is_instance_valid(target):
		return
	if ctx != null and ctx.has_method(&"apply_status"):
		ctx.apply_status(target, id, p)


static func is_dead(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return true
	if target.has_method(&"is_alive"):
		return not bool(target.call(&"is_alive"))
	if "is_dead" in target:
		return bool(target.get("is_dead"))
	return false


static func is_brittle(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target.has_method(&"is_brittle_frozen"):
		return bool(target.call(&"is_brittle_frozen"))
	return false


## Rain / storm weather or a wet target (legacy Arc-Pin hook).
static func is_wet(from: Node, target: Node = null) -> bool:
	if target != null and is_instance_valid(target):
		if target.has_method(&"is_wet") and bool(target.call(&"is_wet")):
			return true
		if target.has_meta(&"is_wet") and bool(target.get_meta(&"is_wet")):
			return true
	var gs: Node = null
	if from != null and is_instance_valid(from) and from.is_inside_tree():
		gs = from.get_node_or_null(^"/root/GameState")
	if gs != null:
		if "pve_force_wet" in gs:
			return bool(gs.get("pve_force_wet"))
		if "weather_state" in gs:
			var w: String = String(gs.get("weather_state")).to_lower()
			for tok: String in WET_WEATHER_TOKENS:
				if w.contains(tok):
					return true
	return false


static func hit_kind(target: Node, weakpoint: bool) -> String:
	if target == null:
		return "world"
	if weakpoint:
		return "crit"
	if "shield" in target:
		var s: Variant = target.get("shield")
		if (s is float or s is int) and float(s) > 0.0:
			return "shield"
	return "body"


## Plain-typed impact record for fx payloads.
static func impact_rec(pos: Vector3, normal: Vector3, kind: String) -> Dictionary:
	return {"p": pos, "n": normal, "k": kind}


static func draw_impacts(rig: Node, impacts: Array, col: Color, world_kind: StringName, body_kind: StringName) -> void:
	var parent: Node = fx_parent(rig)
	if parent == null:
		return
	for rec_v: Variant in impacts:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v
		var p: Vector3 = rec.get("p", Vector3.ZERO)
		var n: Vector3 = rec.get("n", Vector3.UP)
		var k: String = String(rec.get("k", "world"))
		match k:
			"crit":
				FX.impact(parent, p, n, Color(1.0, 0.85, 0.3), &"crit", 1.3)
			"shield":
				FX.impact(parent, p, n, Color(0.35, 0.75, 1.0), &"shield", 1.1)
			"body":
				FX.impact(parent, p, n, col, body_kind, 1.0)
			_:
				FX.impact(parent, p, n, col, world_kind, 0.9)
