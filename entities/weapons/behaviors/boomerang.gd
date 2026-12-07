extends RefCounted
## boomerang.gd: behavior for the Unfinished-P Boomerang (weapon #12, kind "boomerang", fire_mode "throw").
## Owner: weapons worker E. Contract: entities/weapons/WEAPONS_CONTRACT.md §4. Static functions only.
##
## Throw: spawns a host-simulated BoomerangProjectile (out `damage` 70 / back `params.back_damage` 70, 25 m arc,
## up to `params.max_hits_each_way` 4 robots per leg, each robot at most once per leg). It returns to the thrower's
## CURRENT position and is auto-caught on arrival -> `params.cooldown` (1.2 s) before the next throw.
## Can't throw while the boomerang is in flight.
##
## PERFECT CATCH (precise definition):
##   The catch window is `params.catch_window` (0.25 s) CENTRED on the arrival moment: press fire no earlier than
##   0.125 s before arrival and no later than 0.125 s after it. A fire request that reaches the host while the primary
##   boomerang is returning (or with params.catch = true) is a catch attempt:
##     * still flying: perfect if the host-estimated time-to-arrival (eta) <= half window + allowance;
##     * already auto-caught: perfect if (now - arrival) <= half window + allowance.
##   allowance = LATENCY_ALLOWANCE (0.06 s) for remote clients only; 0 for the host's own player / offline.
##   Perfect -> the boomerang is caught instantly, the cooldown is skipped and it is re-thrown at once with
##   +`params.catch_bonus` (+50%) damage on both legs ("CAUGHT IT!" / "FINISHED!" pops for the shooter).
##   Outside the window -> rejected ({ok:false}, nothing spent); the boomerang keeps flying and auto-catches (no bonus).
## Grad perk "Finished P": every throw splits into `params.grad_split` (3) boomerangs, SPLIT_SPREAD_DEG apart.
##   The centre one is the "primary" (catch target, in-flight gate); the side ones auto-catch silently.

const PROJ_PATH := "res://entities/weapons/world/BoomerangProjectile.gd"
const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const KIND := &"boomerang"
const LATENCY_ALLOWANCE := 0.06
const SPLIT_SPREAD_DEG := 13.0
const GOLD := Color(1.0, 0.8, 0.28)
const SHELL := preload("res://entities/weapons/world/MortarShell.gd")


static func _p(stats: Dictionary, key: String, fallback: float) -> float:
	var params: Variant = stats.get("params", {})
	if params is Dictionary and (params as Dictionary).has(key):
		return float(params[key])
	return fallback


static func _state(entry: Dictionary) -> Dictionary:
	if not entry.has("state") or not (entry["state"] is Dictionary):
		entry["state"] = {}
	return entry["state"]


## Host clock for the flight / catch window. Single time source, shared with BoomerangProjectile:
##   1. ctx meta "clock" (Callable -> float sec): injected live source (tests, or a rig-wide match clock);
##   2. ctx.now (WeaponContext snapshot taken for this request; same domain as Time ticks);
##   3. Time.get_ticks_msec() / 1000 (the domain WeaponContext.make uses for ctx.now).
## The projectile outlives its request ctx, so it uses live_clock(ctx) (1 or 3), never a stale ctx.now.
static func _now(ctx = null) -> float:
	var c := live_clock_callable(ctx)
	if c.is_valid():
		return float(c.call())
	if ctx != null and ctx is Object:
		var n: Variant = (ctx as Object).get("now")
		if (n is float or n is int) and float(n) > 0.0:
			return float(n)
	return Time.get_ticks_msec() / 1000.0


static func live_clock_callable(ctx) -> Callable:
	if ctx != null and ctx is Object and (ctx as Object).has_meta(&"clock"):
		var c: Variant = (ctx as Object).get_meta(&"clock")
		if c is Callable and (c as Callable).is_valid():
			return c
	return Callable()


static func live_clock(ctx) -> float:
	var c := live_clock_callable(ctx)
	if c.is_valid():
		return float(c.call())
	return Time.get_ticks_msec() / 1000.0


static func range_of(stats: Dictionary) -> float:
	var r := _p(stats, "range_m", 0.0)
	var top := float(stats.get("range_m", 0.0))
	# compute_stats scales the top-level range_m (Long Bore mod) while the senior perk Scope Creep overrides
	# params.range_m (25 -> 35): take the larger of the two.
	var best := maxf(r, top)
	return best if best > 0.0 else 25.0


## Grad "Finished P": number of boomerangs per throw (perk params.split, fallback params.grad_split).
static func split_count(stats: Dictionary) -> int:
	return maxi(1, int(perk_param(stats, "finished_p", "split", _p(stats, "grad_split", 3.0))))


static func split_spread(stats: Dictionary) -> float:
	return perk_param(stats, "finished_p", "split_spread_deg", SPLIT_SPREAD_DEG)


static func perk_param(stats: Dictionary, id: String, key: String, fallback: float) -> float:
	var perks: Variant = stats.get("perks", {})
	if perks is Dictionary:
		for tier: Variant in (perks as Dictionary).keys():
			var pd: Variant = perks[tier]
			if pd is Dictionary and str((pd as Dictionary).get("id", "")) == id:
				var pp: Variant = (pd as Dictionary).get("params", {})
				if pp is Dictionary and (pp as Dictionary).has(key):
					return float(pp[key])
	return fallback


static func has_grad_split(stats: Dictionary) -> bool:
	var perks: Variant = stats.get("perks", {})
	var active: Variant = stats.get("active_perks", [])
	if perks is Dictionary and (perks as Dictionary).get("grad", {}) is Dictionary:
		var gid := str(((perks as Dictionary).get("grad", {}) as Dictionary).get("id", ""))
		if gid != "" and active is Array:
			for a: Variant in active:
				if str(a) == gid:
					return true
	if active is Array:
		for a: Variant in active:
			if str(a).to_lower().contains("finished"):
				return true
	return false


static func half_window(stats: Dictionary) -> float:
	return _p(stats, "catch_window", 0.25) * 0.5


static func tick_entry(entry: Dictionary, stats: Dictionary, delta: float, firing: bool) -> void:
	var cd := float(entry.get("cooldown", 0.0))
	if cd > 0.0:
		entry["cooldown"] = maxf(0.0, cd - delta)


## Client + host gate. While the primary is flying, only the return leg lets a request through (catch attempt).
static func can_fire(entry: Dictionary, stats: Dictionary) -> bool:
	var st: Dictionary = entry.get("state", {}) if entry.get("state", {}) is Dictionary else {}
	if bool(st.get("in_flight", false)):
		return bool(st.get("returning", false))
	# Client-side prediction (local clock) until the host's flags arrive.
	if st.has("c_throw_ms"):
		var el := (Time.get_ticks_msec() - int(st["c_throw_ms"])) / 1000.0
		var t_out := float(st.get("c_out_sec", 1.0))
		if el < t_out * 2.6:
			return el >= t_out * 0.85
	return float(entry.get("cooldown", 0.0)) <= 0.0


static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	var st := _state(entry)
	var now := _now(ctx)
	var hw := half_window(stats)
	var peer := int(ctx.get("peer_id")) if (ctx != null and ctx.get("peer_id") != null) else 1
	var allow := LATENCY_ALLOWANCE if peer != 1 else 0.0
	var node := find_primary(ctx, st)
	var perfect := false
	var catch_attempt := bool(params.get("catch", false))
	if node != null:
		# In flight: only a catch attempt on the return leg is acceptable.
		if not bool(st.get("returning", false)) and int(node.get(&"phase")) != 1:
			return {"ok": false, "why": "in_flight"}
		var eta := float(node.call(&"eta"))
		var fumbled := int(st.get("fumble_uid", 0)) == int(st.get("uid", -1))
		if eta <= hw + allow and not fumbled:
			perfect = true
			node.call(&"arrive", true)
		else:
			# Anti-spam: any out-of-window attempt fumbles this flight (it still auto-catches, no bonus).
			st["fumble_uid"] = int(st.get("uid", 0))
			return {"ok": false, "why": "early", "eta": eta}
	else:
		st["in_flight"] = false
		st["returning"] = false
		var since := now - float(st.get("arrive_t", -100.0))
		var fumbled2 := int(st.get("fumble_uid", 0)) == int(st.get("uid", -1))
		if since >= 0.0 and since <= hw + allow and not fumbled2 and float(st.get("arrive_t", -100.0)) > float(st.get("throw_t", -200.0)):
			perfect = true
			entry["cooldown"] = 0.0
		elif catch_attempt and since <= 0.6:
			return {"ok": false, "why": "late", "since": since}
		elif float(entry.get("cooldown", 0.0)) > 0.0:
			return {"ok": false, "why": "cooldown"}
	if dir.length_squared() < 0.0001:
		return {"ok": false}
	var d := dir.normalized()
	var mult := 1.0 + (_p(stats, "catch_bonus", 0.5) if perfect else 0.0)
	var uids: Array = []
	var dirs: Array = [d]
	var signs: Array = [1.0]
	if has_grad_split(stats):
		var n := split_count(stats)
		var spread := split_spread(stats)
		dirs = []
		signs = []
		for i in n:
			var k := i - (n - 1) * 0.5
			# primary (k == 0 for odd n) first
			dirs.append(d.rotated(Vector3.UP, deg_to_rad(spread * k)))
			signs.append(-1.0 if k < 0.0 else 1.0)
		# move the centre (primary) to the front
		var mid := int((n - 1) / 2)
		var cd: Vector3 = dirs[mid]
		var cs: float = signs[mid]
		dirs.remove_at(mid)
		signs.remove_at(mid)
		dirs.push_front(cd)
		signs.push_front(cs)
	for i in dirs.size():
		var init := {
			"uid": randi() & 0x7fffffff,
			"origin": origin,
			"dir": dirs[i],
			"range_m": range_of(stats),
			"speed": _p(stats, "speed", 24.0),
			"dmg_out": float(stats.get("damage", 70.0)) * mult,
			"dmg_back": _p(stats, "back_damage", 70.0) * mult,
			"damage_type": str(stats.get("damage_type", "kinetic")),
			"max_hits": int(_p(stats, "max_hits_each_way", 4)),
			"cooldown": _p(stats, "cooldown", 1.2),
			"bonus": perfect,
			"lat_sign": signs[i],
			"primary": i == 0,
			"split_index": i,
			"weapon_id": StringName(str(stats.get("id", "unfinished_p_boomerang"))),
			"color": SHELL._col(stats.get("color", ""), Color(0.93, 0.9, 0.84)),
			"peer_id": peer,
			"entry": entry,
			"clock": live_clock_callable(ctx),
			"owner_node": ctx.get("owner") if (ctx != null and ctx.get("owner") is Node3D) else null,
		}
		var node2 := _spawn(ctx, init)
		if node2 == null:
			if i == 0:
				return {"ok": false}
			continue
		uids.append(int(node2.get(&"uid")))
		var rig: Variant = ctx.get("rig") if ctx != null else null
		if rig != null and is_instance_valid(rig) and (rig as Object).has_method(&"replicate_world"):
			rig.call(&"replicate_world", KIND, node2.call(&"net_spawn_payload"), KIND)
	st["uid"] = uids[0]
	st["uids"] = uids
	st["in_flight"] = true
	st["returning"] = false
	st["throw_t"] = now
	st["perfect_used"] = false
	st["last_perfect"] = perfect
	if perfect:
		st["perfect_streak"] = int(st.get("perfect_streak", 0)) + 1
	else:
		st["perfect_streak"] = 0
	return {"ok": true, "ammo": 0, "o": origin, "d": d, "perfect": perfect, "mult": mult, "n": uids.size(),
		"streak": int(st.get("perfect_streak", 0))}


static func find_primary(ctx, st: Dictionary) -> Node:
	if not bool(st.get("in_flight", false)):
		return null
	var uid := int(st.get("uid", 0))
	if uid == 0:
		return null
	var candidates: Array = []
	if ctx != null and ctx.get("world") is Node:
		candidates.append(ctx.get("world"))
	if ctx != null and ctx.get("rig") is Node and (ctx.get("rig") as Node).is_inside_tree():
		candidates.append(FX.world_parent(ctx.get("rig")))
	for c: Variant in candidates:
		if c == null:
			continue
		var n := (c as Node).get_node_or_null(NodePath("Boomerang_%d" % uid))
		if n == null:
			n = (c as Node).find_child("Boomerang_%d" % uid, true, false)
		if n != null and is_instance_valid(n) and int(n.get(&"phase")) != 2:
			return n
	return null


static func _spawn(ctx, init: Dictionary) -> Node:
	if ctx != null and ctx.has_method(&"spawn_world"):
		var n: Variant = ctx.spawn_world(PROJ_PATH, init)
		if n is Node:
			var nn: Node = n
			if nn.has_method(&"setup") and int(nn.get(&"uid")) != int(init["uid"]):
				nn.call(&"setup", init)
			return nn
	var script: Script = load(PROJ_PATH) as Script
	if script == null:
		return null
	var b: Node3D = script.new()
	var full := init.duplicate()
	if ctx != null:
		full["ctx"] = ctx
		full["rig"] = ctx.get("rig")
	b.call(&"setup", full)
	var parent: Node = ctx.get("world") as Node if ctx != null else null
	if parent == null and ctx != null and ctx.get("rig") is Node:
		parent = FX.world_parent(ctx.get("rig"))
	if parent == null:
		return null
	parent.add_child(b)
	b.global_position = init["origin"]
	return b


# ----------------------------------------------------------------------------------------------- client side
static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	var st := _state(entry)
	if bool(st.get("in_flight", false)) or (st.has("c_throw_ms") and not can_fire_fresh(st)):
		return  # catch attempt: the host decides; feedback arrives in play_fx
	st["c_throw_ms"] = Time.get_ticks_msec()
	st["c_out_sec"] = range_of(stats) / maxf(1.0, _p(stats, "speed", 24.0))
	_sfx_weapon(rig, stats, &"fire", origin)


static func can_fire_fresh(st: Dictionary) -> bool:
	var el := (Time.get_ticks_msec() - int(st.get("c_throw_ms", 0))) / 1000.0
	return el >= float(st.get("c_out_sec", 1.0)) * 2.6


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if rig == null or not (rig is Node) or not (rig as Node).is_inside_tree():
		return
	var o: Vector3 = fx.get("o", Vector3.ZERO)
	var perfect := bool(fx.get("perfect", false))
	if not is_shooter or perfect:
		_sfx_weapon(rig, stats, &"fire", o)
	if perfect:
		var proj: Script = load(PROJ_PATH) as Script
		if proj != null:
			proj.call(&"catch_fx", rig, o, true, is_shooter)
		if is_shooter:
			var streak := int(fx.get("streak", 1))
			if streak >= 3:
				var cam := (rig as Node).get_viewport().get_camera_3d()
				if cam != null:
					FX.text_pop(FX.world_parent(rig), cam.global_position - cam.global_basis.z * 2.4 + Vector3(0, 0.75, 0), "x%d COMBO" % streak, GOLD, 0.25, 0.9)


## Client replica handler (rig._world_fx / rig._world_state).
static func replicate(rig, kind: StringName, data: Dictionary) -> void:
	if kind != KIND or rig == null or not (rig is Node) or not (rig as Node).is_inside_tree():
		return
	var parent := FX.world_parent(rig)
	if parent == null:
		return
	var uid := int(data.get("uid", 0))
	var existing := parent.get_node_or_null(NodePath("Boomerang_%d" % uid))
	var ev := str(data.get("ev", "state"))
	if str(data.get("op", "")) == "state" or bool(data.get("state", false)):
		ev = "state"
	match ev:
		"spawn":
			if existing != null:
				return
			var script: Script = load(PROJ_PATH) as Script
			if script == null:
				return
			var b: Node3D = script.new()
			var init := data.duplicate()
			init["replica"] = true
			init["rig"] = rig
			init["owner"] = _find_player(rig, int(data.get("peer_id", 0)))
			b.call(&"setup", init)
			parent.add_child(b)
			b.global_position = data.get("o", Vector3.ZERO)
		"state":
			if existing != null:
				existing.call(&"apply_state", data)
		"hit":
			var proj: Script = load(PROJ_PATH) as Script
			if proj != null:
				proj.call(&"_hit_fx", parent, data.get("p", Vector3.ZERO))
		"wall":
			FX.impact(parent, data.get("p", Vector3.ZERO), data.get("n", Vector3.UP), Color(0.95, 0.93, 0.86), &"spark", 0.8)
		"catch", "despawn":
			if existing != null:
				var pos: Vector3 = (existing as Node3D).global_position
				existing.set(&"phase", 2)
				existing.queue_free()
				if not bool(data.get("perfect", false)):
					var proj2: Script = load(PROJ_PATH) as Script
					if proj2 != null:
						proj2.call(&"catch_fx", parent, pos, false, false)


static func _find_player(rig, peer: int) -> Node3D:
	var tree := (rig as Node).get_tree()
	for p: Node in tree.get_nodes_in_group(&"player"):
		if p.name == str(peer) or (p.get(&"peer_id") != null and int(p.get(&"peer_id")) == peer):
			return p as Node3D
	var op: Variant = (rig as Node).get(&"owner_player")
	return op as Node3D if op is Node3D else null


static func _sfx_weapon(rig, stats: Dictionary, event: StringName, pos: Vector3) -> void:
	if rig == null or not (rig is Node) or not (rig as Node).is_inside_tree():
		return
	var ad := (rig as Node).get_tree().root.get_node_or_null(^"AudioDirector")
	if ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", StringName(str(stats.get("id", "unfinished_p_boomerang"))), event, pos)
