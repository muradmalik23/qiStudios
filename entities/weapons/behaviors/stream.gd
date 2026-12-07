extends RefCounted
## stream.gd: Tailgate Grill Flamethrower ("The Smokin' Boilermaker"), weapon #9. Owner: weapons worker D.
## fire_mode "hold": the rig calls predict() + request_fire() once per tick at params.tick_hz (15 Hz).
## Fuel = the normal mag (200, ammo_per_shot 1 per tick = 15/s); "refuel" = the normal reload (3.0 s).
## Host-authoritative: every robot in the flame (8 m, narrow cone, line of sight, stops at walls) takes 14 thermite
## per tick and loses its cryo stacks. Every briquette_every_ticks ticks a burning briquette drops where the flame
## lands (world/Briquette.gd: 25 DPS within ~1.2 m for 4 s) and the "cookout" smoke there is spawned or refreshed
## (world/CookoutSmoke.gd: allies inside regen 3 HP/s, non-stacking).
## World entities are host nodes; clients get cosmetic replicas through rig.replicate_world -> replicate() below.
##
## fx payload: {ok, o, d, end:Vector3, len:float, pts:PackedVector3Array, brq:Vector3 or null, cryo:int}

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const BRIQUETTE_PATH := "res://entities/weapons/world/Briquette.gd"
const SMOKE_PATH := "res://entities/weapons/world/CookoutSmoke.gd"

const FLAME_HALF_DEG: float = 11.0      # flame spreads a little: ~1.5 m wide at 8 m
const NEAR_RADIUS: float = 1.1          # point-blank: anything hugging the nozzle gets cooked too
const MAX_SMOKES_PER_OWNER: int = 3
const SFX_INTERVAL: float = 0.125       # <= 8 Hz loop retrigger
const DEF_COLOR := Color(1.0, 0.45, 0.08)
const DEF_COLOR2 := Color(0.32, 0.29, 0.27)


# Per-stats cache of the merged params (review: no dict duplicate every physics tick). Keyed by stats identity plus
# a cheap signature (params dict identity/size, active perk count) so recomputed stats get fresh params.
static var _pc_keys: Array = []
static var _pc_sigs: Array = []
static var _pc_vals: Array = []


static func _params_sig(stats: Dictionary) -> Array:
	var p: Variant = stats.get("params", null)
	var a: Variant = stats.get("active_perks", [])
	return [p.hash() if p is Dictionary else 0, (a as Array).size() if a is Array else 0]


static func _params(stats: Dictionary) -> Dictionary:
	var sig: Array = _params_sig(stats)
	for i in range(_pc_keys.size()):
		if is_same(_pc_keys[i], stats) and _pc_sigs[i] == sig:
			return _pc_vals[i]
	var out: Dictionary = _build_params(stats)
	_pc_keys.push_front(stats)
	_pc_sigs.push_front(sig)
	_pc_vals.push_front(out)
	if _pc_keys.size() > 8:
		_pc_keys.pop_back()
		_pc_sigs.pop_back()
		_pc_vals.pop_back()
	return out


static func _build_params(stats: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var p: Variant = stats.get("params", {})
	if p is Dictionary:
		out = (p as Dictionary).duplicate()
	var active: Variant = stats.get("active_perks", [])
	var perks: Variant = stats.get("perks", {})
	if active is Array and perks is Dictionary:
		for tier_key in ["senior", "grad"]:
			var perk: Variant = (perks as Dictionary).get(tier_key, null)
			if perk is Dictionary and (active as Array).has(StringName(str((perk as Dictionary).get("id", "")))):
				var pp: Variant = (perk as Dictionary).get("params", {})
				if pp is Dictionary:
					for k in (pp as Dictionary).keys():
						out[k] = (pp as Dictionary)[k]
	return out


static func _f(p: Dictionary, key: String, def: float) -> float:
	var v: Variant = p.get(key, def)
	if v is float or v is int:
		return float(v)
	return def


static func has_perk(stats: Dictionary, perk_id: StringName) -> bool:
	var active: Variant = stats.get("active_perks", [])
	return active is Array and ((active as Array).has(perk_id) or (active as Array).has(String(perk_id)))


## Grad "Brat-Wurst Case": a robot cooked to death by the grill (or its briquettes) bursts for thermite damage.
## Burst damage never triggers further bursts (no chain reactions across the whole lot).
static func brat_burst(ctx, pos: Vector3, damage: float, radius: float, exclude: Node = null) -> int:
	if ctx == null or not ctx.has_method(&"targets_in_radius") or damage <= 0.0:
		return 0
	var n: int = 0
	for t in ctx.targets_in_radius(pos, radius, {}):
		if t == exclude or not _alive(t):
			continue
		ctx.deal_damage(t, damage, &"thermite", aim_point(t), false, {"brat_burst": true})
		n += 1
	return n


static func _color(stats: Dictionary, key: String, def: Color) -> Color:
	var s: Variant = stats.get(key, "")
	if s is Color:
		return s
	if s is String and not (s as String).is_empty():
		return Color.from_string(s, def)
	return def


static func _alive(t: Variant) -> bool:
	if t == null or not is_instance_valid(t) or not (t is Node3D):
		return false
	if "is_dead" in t and bool(t.get("is_dead")):
		return false
	if t.has_method(&"is_alive"):
		return bool(t.call(&"is_alive"))
	return true


static func aim_point(t: Node3D) -> Vector3:
	if t.has_method(&"get_aim_point"):
		var v: Variant = t.call(&"get_aim_point")
		if v is Vector3:
			return v
	return t.global_position + Vector3.UP * float(t.get_meta(&"aim_height", 0.8))


static func _state(entry: Dictionary) -> Dictionary:
	if not entry.has("state") or not (entry["state"] is Dictionary):
		entry["state"] = {}
	return entry["state"]


## Flame reach for this tick: stops at the first wall (non-target collider).
static func flame_reach(ctx, origin: Vector3, dir: Vector3, range_m: float) -> Dictionary:
	var out: Dictionary = {"len": range_m, "end": origin + dir * range_m, "wall": false, "normal": Vector3.UP}
	if ctx != null and ctx.has_method(&"raycast"):
		var r: Dictionary = ctx.raycast(origin, dir, range_m)
		if bool(r.get("hit", false)) and r.get("target", null) == null:
			var pos: Vector3 = r.get("position", out["end"])
			out["len"] = origin.distance_to(pos)
			out["end"] = pos
			out["wall"] = true
			out["normal"] = r.get("normal", Vector3.UP)
	return out


static func gather_targets(ctx, origin: Vector3, dir: Vector3, reach: float) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	if ctx == null:
		return out
	if ctx.has_method(&"targets_in_cone"):
		for c in ctx.targets_in_cone(origin, dir, reach + 0.4, FLAME_HALF_DEG, {"los": true}):
			if _alive(c) and not seen.has(c.get_instance_id()):
				seen[c.get_instance_id()] = true
				out.append(c)
	if ctx.has_method(&"targets_in_radius"):
		for c in ctx.targets_in_radius(origin + dir * 0.6, NEAR_RADIUS, {"los": true}):
			if _alive(c) and not seen.has(c.get_instance_id()) and (aim_point(c) - origin).dot(dir) > -0.2:
				seen[c.get_instance_id()] = true
				out.append(c)
	if ctx.has_method(&"raycast"):
		var r: Dictionary = ctx.raycast(origin, dir, reach + 0.2)
		var t: Variant = r.get("target", null)
		if _alive(t) and not seen.has(t.get_instance_id()):
			out.append(t)
	return out


static func _ground_point(ctx, p: Vector3) -> Variant:
	if ctx == null or not ctx.has_method(&"raycast"):
		return p
	var r: Dictionary = ctx.raycast(p + Vector3.UP * 0.6, Vector3.DOWN, 8.0)
	if bool(r.get("hit", false)):
		return r.get("position", p)
	return null


static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	var st: Dictionary = _state(entry)
	var p: Dictionary = _params(stats)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var range_m: float = float(stats.get("range_m", 8.0))
	var dmg: float = float(stats.get("damage", 14.0))
	var dtype: StringName = StringName(str(stats.get("damage_type", "thermite")))
	var reach: Dictionary = flame_reach(ctx, origin, dir, range_m)
	var fx: Dictionary = {"ok": true, "o": origin, "d": dir, "end": reach["end"], "len": reach["len"],
		"pts": PackedVector3Array(), "brq": null, "cryo": 0}
	var pts := PackedVector3Array()
	var brat := PackedVector3Array()
	var brat_on: bool = has_perk(stats, &"brat_wurst_case")
	var cryo_cleared: int = 0
	for t in gather_targets(ctx, origin, dir, float(reach["len"])):
		var tp: Vector3 = aim_point(t)
		if "cryo_stacks" in t and float(t.get("cryo_stacks")) > 0.0:
			cryo_cleared += 1
		ctx.apply_status(t, &"clear_cryo", {})
		var res: Variant = ctx.deal_damage(t, dmg, dtype, tp, false, {})
		pts.append(tp)
		if brat_on and res is Dictionary and bool((res as Dictionary).get("killed", false)):
			brat_burst(ctx, tp, _f(p, "burst_damage", 40.0), _f(p, "burst_radius", 3.0), t)
			brat.append(tp)
	fx["pts"] = pts
	fx["brat"] = brat
	fx["cryo"] = cryo_cleared

	var n: int = int(st.get("grill_ticks", 0)) + 1
	st["grill_ticks"] = n
	var every: int = maxi(1, int(_f(p, "briquette_every_ticks", 5.0)))
	if n % every == 0:
		var land: Vector3 = (reach["end"] as Vector3) - dir * 0.35
		var g: Variant = _ground_point(ctx, land)
		if g is Vector3:
			var gp: Vector3 = (g as Vector3) + Vector3.UP * 0.06
			_spawn_briquette(ctx, stats, p, gp)
			_spawn_or_refresh_smoke(ctx, stats, p, gp)
			fx["brq"] = gp
	return fx


static func _peer(ctx) -> int:
	if ctx != null and ("peer_id" in ctx):
		return int(ctx.get("peer_id"))
	return 1


static func _uid(ctx) -> int:
	if ctx != null and ctx.has_method(&"uid"):
		return int(ctx.uid())
	return randi() & 0x3fffffff


static func _spawn(ctx, path: String, init: Dictionary) -> Node:
	if ctx == null:
		return null
	if ctx.has_method(&"spawn_world"):
		return ctx.spawn_world(path, init)
	# Fallback (no B helper): build it ourselves under ctx.world.
	var world: Variant = ctx.get("world") if ("world" in ctx) else null
	if not (world is Node):
		return null
	var n: Node = (load(path) as Script).new()
	for k in init.keys():
		n.set(k, init[k])
	n.set("ctx", ctx)
	if "rig" in ctx:
		n.set("rig", ctx.get("rig"))
	(world as Node).add_child(n)
	return n


static func _spawn_briquette(ctx, stats: Dictionary, p: Dictionary, pos: Vector3) -> Node:
	var brat_on: bool = has_perk(stats, &"brat_wurst_case")
	return _spawn(ctx, BRIQUETTE_PATH, {
		"spawn_pos": pos, "dps": _f(p, "briquette_dps", 25.0), "life_sec": _f(p, "briquette_sec", 4.0),
		"radius": _f(p, "briquette_radius", 1.2), "owner_peer": _peer(ctx), "uid": _uid(ctx),
		"brat_damage": _f(p, "burst_damage", 40.0) if brat_on else 0.0, "brat_radius": _f(p, "burst_radius", 3.0),
		"weapon_id": StringName(str(stats.get("id", "tailgate_grill")))})


static func _spawn_or_refresh_smoke(ctx, stats: Dictionary, p: Dictionary, pos: Vector3) -> Node:
	var radius: float = _f(p, "smoke_radius", 3.5)
	var sec: float = _f(p, "smoke_sec", 5.0)
	var heal: float = _f(p, "smoke_heal_per_sec", 3.0)
	if heal <= 0.0:
		return null
	var ml: MainLoop = Engine.get_main_loop()
	var mine: Array = []
	if ml is SceneTree:
		for s in (ml as SceneTree).get_nodes_in_group(&"cookout_smoke"):
			if is_instance_valid(s) and not bool(s.get("replica")) and int(s.get("owner_peer")) == _peer(ctx) and not s.is_queued_for_deletion():
				mine.append(s)
	var best: Node3D = null
	var best_d: float = INF
	for s in mine:
		var d: float = (s as Node3D).global_position.distance_to(pos)
		if d < best_d:
			best_d = d
			best = s
	if best != null and (best_d <= radius * 0.75 or mine.size() >= MAX_SMOKES_PER_OWNER):
		if best_d <= radius * 0.75:
			# Drift the cloud toward where the grill is working now.
			best.call(&"refresh", sec, best.global_position.lerp(pos, 0.35))
		else:
			best.call(&"refresh", sec, pos)
		return best
	return _spawn(ctx, SMOKE_PATH, {"spawn_pos": pos, "radius": radius, "life_sec": sec, "heal_per_sec": heal,
		"owner_peer": _peer(ctx), "uid": _uid(ctx)})


# ------------------------------------------------------------------ cosmetics

static func _muzzle(rig: Node, fallback: Vector3) -> Vector3:
	if rig != null and is_instance_valid(rig) and rig.has_method(&"get_muzzle_world_position"):
		var v: Variant = rig.call(&"get_muzzle_world_position")
		if v is Vector3 and v != Vector3.ZERO:
			return v
	return fallback


static func _sfx_loop(rig: Node, stats: Dictionary, pos: Vector3) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - float(rig.get_meta(&"grill_sfx_t", -10.0)) < SFX_INTERVAL:
		return
	rig.set_meta(&"grill_sfx_t", now)
	if rig.has_method(&"sfx_weapon"):
		rig.call(&"sfx_weapon", StringName(str(stats.get("id", "tailgate_grill"))), &"fire", pos)


static func _local_reach(rig: Node, origin: Vector3, dir: Vector3, range_m: float) -> float:
	if not (rig is Node3D):
		return range_m
	var w3d: World3D = (rig as Node3D).get_world_3d()
	if w3d == null:
		return range_m
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * range_m)
	var owner_node: Variant = rig.get(&"owner_player") if ("owner_player" in rig) else null
	if owner_node is CollisionObject3D:
		q.exclude = [(owner_node as CollisionObject3D).get_rid()]
	var hit: Dictionary = w3d.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return range_m
	return origin.distance_to(hit["position"])


static func _flame_visual(rig: Node, stats: Dictionary, from: Vector3, dir: Vector3, length: float) -> void:
	var parent: Node = FX.world_parent(rig)
	if parent == null:
		return
	var c1: Color = _color(stats, "color", DEF_COLOR)
	var c2: Color = _color(stats, "color2", DEF_COLOR2)
	FX.flame_jet(parent, from, dir, length, c1, 0.14)
	if randf() < 0.45:
		FX.smoke_puff(parent, from + dir * length * randf_range(0.55, 1.0) + Vector3.UP * 0.4, c2, randf_range(0.5, 0.9), 1.4)
	if randf() < 0.3:
		FX.light_flash(parent, from + dir * length * 0.5, c1, 2.5, 6.0, 0.1)


static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	dir = dir.normalized()
	var reach: float = _local_reach(rig, origin, dir, float(stats.get("range_m", 8.0)))
	var mz: Vector3 = _muzzle(rig, origin)
	var endp: Vector3 = origin + dir * reach
	var fdir: Vector3 = (endp - mz).normalized() if endp.distance_to(mz) > 0.1 else dir
	_flame_visual(rig, stats, mz, fdir, mz.distance_to(endp))
	_sfx_loop(rig, stats, mz)


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	var parent: Node = FX.world_parent(rig)
	var c1: Color = _color(stats, "color", DEF_COLOR)
	var o: Vector3 = fx.get("o", Vector3.ZERO)
	var d: Vector3 = fx.get("d", Vector3.FORWARD)
	if not is_shooter:
		var mz: Vector3 = o
		if rig.has_method(&"get_remote_muzzle_position"):
			var v: Variant = rig.call(&"get_remote_muzzle_position")
			if v is Vector3:
				mz = v
		_flame_visual(rig, stats, mz, d, float(fx.get("len", 8.0)))
		_sfx_loop(rig, stats, mz)
	var pts: Variant = fx.get("pts", PackedVector3Array())
	if pts is PackedVector3Array:
		for pt in (pts as PackedVector3Array):
			if randf() < 0.4:
				FX.burst(parent, pt, c1, 6, 3.0, 0.35, 0.05)
	if int(fx.get("cryo", 0)) > 0:
		var p0: Variant = (pts as PackedVector3Array)[0] if (pts is PackedVector3Array and (pts as PackedVector3Array).size() > 0) else null
		if p0 is Vector3:
			FX.smoke_puff(parent, p0, Color(0.85, 0.9, 1.0, 0.8), 0.7, 0.8)   # sizzling steam: the frost cooks off


## Client-side cosmetic replicas of the host's briquettes / cookout smoke (rig._world_fx / _world_state).
static func replicate(rig, kind: StringName, data: Dictionary) -> void:
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	var parent: Node = FX.world_parent(rig)
	if parent == null:
		return
	var uid: int = int(data.get("uid", 0))
	var node_name: String = "%s_%d" % [String(kind), uid]
	var existing: Node = parent.get_node_or_null(NodePath(node_name))
	var op: String = str(data.get("op", "spawn"))
	if op == "despawn":
		if existing != null:
			if existing.has_method(&"despawn_fade"):
				existing.call(&"despawn_fade")
			else:
				existing.queue_free()
		return
	if op == "state":
		if existing != null and existing.has_method(&"apply_state"):
			existing.call(&"apply_state", data)
		return
	if existing != null:
		return
	var path: String = BRIQUETTE_PATH if kind == &"briquette" else (SMOKE_PATH if kind == &"cookout_smoke" else "")
	if path == "":
		return
	var n: Node = (load(path) as Script).new()
	n.set("replica", true)
	n.name = node_name
	for k in data.keys():
		if k != "op" and k != "kind":
			n.set(k, data[k])
	parent.add_child(n)
