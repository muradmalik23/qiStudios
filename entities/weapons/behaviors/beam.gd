extends RefCounted
## beam.gd: Tesla-Coil Arc Rifle ("Tesla Coil-umbus"), weapon #4. Owner: weapons worker D.
## fire_mode "hold": the rig calls predict() + request_fire() once per tick at params.tick_hz (20 Hz).
## Host-authoritative: server_fire() drains the battery (entry.energy), zaps the primary target, chains
## lightning to nearby robots at chain_falloff, and stuns a target held for stun_hold_sec.
## Every number is read from the def (data/weapons/defs/tesla_arc_rifle.json); the fallbacks below only
## mirror GDD §1 so the weapon still works if a key is missing.
##
## fx payload (plain types): {ok, ammo:0, o:Vector3, end:Vector3, hit:bool, segs:PackedVector3Array (from,to pairs
##   for every chain link), pts:PackedVector3Array (every zapped body), stun:Vector3 or null, e:float, wet:bool}

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")

const WET_THRESHOLD: float = 0.8        # actual downpour only; the 0.65 light-rain default is NOT "wet"
const HOLD_GAP_SEC: float = 0.25        # a gap in ticks longer than this resets the stun hold timer
const ASSIST_DEG: float = 5.0           # beam "sticks" to robots this close to the crosshair
const SFX_INTERVAL: float = 0.125       # continuous weapons play their loop at <= 8 Hz
const DEF_COLOR := Color(0.62, 0.38, 1.0)
const DEF_COLOR2 := Color(0.85, 0.95, 1.0)


# ------------------------------------------------------------------ params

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


static func battery_max(stats: Dictionary) -> float:
	if stats.has("energy_max") and (stats["energy_max"] is float or stats["energy_max"] is int) and float(stats["energy_max"]) > 0.0:
		return float(stats["energy_max"])
	return _f(_params(stats), "battery", 100.0)


static func _now(ctx: Variant) -> float:
	if ctx != null and ("now" in ctx):
		var v: Variant = ctx.get("now")
		if v is float or v is int:
			return float(v)
	return Time.get_ticks_msec() / 1000.0


static func _color(stats: Dictionary, key: String, def: Color) -> Color:
	var s: Variant = stats.get(key, "")
	if s is Color:
		return s
	if s is String and not (s as String).is_empty():
		return Color.from_string(s, def)
	return def


static func _ensure_init(entry: Dictionary, stats: Dictionary) -> Dictionary:
	if not entry.has("state") or not (entry["state"] is Dictionary):
		entry["state"] = {}
	var st: Dictionary = entry["state"]
	if not st.has("beam_init"):
		st["beam_init"] = true
		if not entry.has("energy") or float(entry.get("energy", 0.0)) <= 0.0:
			entry["energy"] = battery_max(stats)
	return st


# ------------------------------------------------------------------ wetness (legacy rain hook)

static var _rain_shader_ms: int = -1
static var _rain_shader_val: float = 0.0


static func rain_wetness() -> float:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var gs: Node = (ml as SceneTree).root.get_node_or_null(^"GameState")
		if gs != null and ("rain_wetness" in gs):
			var v: Variant = gs.get("rain_wetness")
			if (v is float or v is int) and is_finite(float(v)):
				return clampf(float(v), 0.0, 1.0)
	if ProjectSettings.has_setting("shader_globals/global_rain_wetness") and DisplayServer.get_name() != "headless":
		# global_shader_parameter_get syncs with the render thread: sample at most once per second.
		var now_ms: int = Time.get_ticks_msec()
		if now_ms - _rain_shader_ms >= 1000 or _rain_shader_ms < 0:
			_rain_shader_ms = now_ms
			var raw: Variant = RenderingServer.global_shader_parameter_get(&"global_rain_wetness")
			_rain_shader_val = clampf(float(raw), 0.0, 1.0) if ((raw is float) and is_finite(raw)) else 0.0
		return _rain_shader_val
	return 0.0


## GameState "is_raining" (property or method) if the project exposes it.
static func is_raining() -> bool:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var gs: Node = (ml as SceneTree).root.get_node_or_null(^"GameState")
		if gs != null:
			if gs.has_method(&"is_raining"):
				return bool(gs.call(&"is_raining"))
			if "is_raining" in gs:
				return bool(gs.get("is_raining"))
	return false


## Per-target wetness (lead ruling): a real downpour (rain_wetness >= 0.8 or GameState.is_raining) OR the
## robot itself is soaked: is_wet() method, meta "wet"/"is_wet", or a "wet" status (has_status / is_status_active).
static func is_wet(target: Node) -> bool:
	if rain_wetness() >= WET_THRESHOLD or is_raining():
		return true
	if target == null or not is_instance_valid(target):
		return false
	if target.has_method(&"is_wet") and bool(target.call(&"is_wet")):
		return true
	for k in [&"wet", &"is_wet"]:
		if target.has_meta(k) and bool(target.get_meta(k)):
			return true
	for m in [&"has_status", &"is_status_active"]:
		if target.has_method(m) and bool(target.call(m, &"wet")):
			return true
	return false
	if target.has_method(&"is_wet") and bool(target.call(&"is_wet")):
		return true
	if target.has_meta(&"is_wet") and bool(target.get_meta(&"is_wet")):
		return true
	return false


# ------------------------------------------------------------------ targeting helpers

static func aim_point(t: Node3D) -> Vector3:
	if t == null or not is_instance_valid(t):
		return Vector3.ZERO
	if t.has_method(&"get_aim_point"):
		var v: Variant = t.call(&"get_aim_point")
		if v is Vector3:
			return v
	return t.global_position + Vector3.UP * float(t.get_meta(&"aim_height", 0.8))


static func _alive(t: Variant) -> bool:
	if t == null or not is_instance_valid(t) or not (t is Node3D):
		return false
	if "is_dead" in t and bool(t.get("is_dead")):
		return false
	if t.has_method(&"is_alive"):
		return bool(t.call(&"is_alive"))
	return true


static func _pick_primary(ctx, origin: Vector3, dir: Vector3, range_m: float) -> Dictionary:
	var res: Dictionary = {"target": null, "pos": origin + dir * range_m, "hit": false}
	if ctx == null:
		return res
	if ctx.has_method(&"raycast"):
		var r: Dictionary = ctx.raycast(origin, dir, range_m)
		if bool(r.get("hit", false)):
			res["pos"] = r.get("position", res["pos"])
			res["hit"] = true
			var tg: Variant = r.get("target", null)
			if _alive(tg):
				res["target"] = tg
				return res
	# Aim assist: the arc jumps to a robot near the crosshair (it's lightning; it wants to find you).
	if ctx.has_method(&"targets_in_cone"):
		var cands: Array = ctx.targets_in_cone(origin, dir, range_m, ASSIST_DEG, {"los": true})
		var best: Node3D = null
		var best_dot: float = -2.0
		for c in cands:
			if not _alive(c):
				continue
			var to: Vector3 = aim_point(c) - origin
			if to.length() > range_m:
				continue
			var d: float = to.normalized().dot(dir)
			if d > best_dot:
				best_dot = d
				best = c
		if best != null:
			res["target"] = best
			res["pos"] = aim_point(best)
			res["hit"] = true
	return res


## Greedy chain: each hop jumps to the nearest un-zapped robot within chain_radius of the previous link.
static func find_chain(ctx, first: Node3D, count: int, radius: float) -> Array:
	var out: Array = []
	if ctx == null or first == null or count <= 0 or not ctx.has_method(&"targets_in_radius"):
		return out
	var hit_ids: Dictionary = {first.get_instance_id(): true}
	var cur: Node3D = first
	for i in range(count):
		var cands: Array = ctx.targets_in_radius(aim_point(cur), radius, {"los": true})
		var best: Node3D = null
		var best_d: float = INF
		for c in cands:
			if not _alive(c) or hit_ids.has(c.get_instance_id()):
				continue
			var d: float = aim_point(c).distance_to(aim_point(cur))
			if d <= radius and d < best_d:
				best_d = d
				best = c
		if best == null:
			break
		hit_ids[best.get_instance_id()] = true
		out.append(best)
		cur = best
	return out


# ------------------------------------------------------------------ behavior API

static func can_fire(entry: Dictionary, stats: Dictionary) -> bool:
	_ensure_init(entry, stats)
	return float(entry.get("energy", 0.0)) > 0.0


static func tick_entry(entry: Dictionary, stats: Dictionary, delta: float, firing: bool) -> void:
	var st: Dictionary = _ensure_init(entry, stats)
	var p: Dictionary = _params(stats)
	var idle: float = float(st.get("idle", 999.0))
	idle = 0.0 if firing else idle + maxf(delta, 0.0)
	st["idle"] = idle
	var mx: float = battery_max(stats)
	if idle >= _f(p, "recharge_delay", 1.0):
		entry["energy"] = minf(mx, float(entry.get("energy", 0.0)) + _f(p, "recharge_per_sec", 25.0) * delta)
	if idle > HOLD_GAP_SEC:
		st["hold_t"] = 0.0


static func _drain(entry: Dictionary, stats: Dictionary, p: Dictionary) -> bool:
	var e: float = float(entry.get("energy", 0.0))
	if e <= 0.0:
		return false
	var hz: float = maxf(1.0, _f(p, "tick_hz", 20.0))
	entry["energy"] = maxf(0.0, e - _f(p, "drain_per_sec", 12.0) / hz)
	return true


static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	var st: Dictionary = _ensure_init(entry, stats)
	var p: Dictionary = _params(stats)
	if not _drain(entry, stats, p):
		return {"ok": false}
	st["idle"] = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var hz: float = maxf(1.0, _f(p, "tick_hz", 20.0))
	var range_m: float = float(stats.get("range_m", 15.0))
	var dmg: float = float(stats.get("damage", 9.0))
	var dtype: StringName = StringName(str(stats.get("damage_type", "emp")))
	var fx: Dictionary = {"ok": true, "ammo": 0, "o": origin, "end": origin + dir * range_m, "hit": false,
		"segs": PackedVector3Array(), "pts": PackedVector3Array(), "stun": null, "e": float(entry["energy"]), "wet": false}

	var prim: Dictionary = _pick_primary(ctx, origin, dir, range_m)
	fx["end"] = prim["pos"]
	fx["hit"] = bool(prim["hit"])
	var tgt: Node3D = prim["target"]
	var now: float = _now(ctx)
	if tgt == null:
		st["hold_t"] = 0.0
		st["hold_id"] = 0
		st["last_t"] = now
		return fx

	var hit_pos: Vector3 = prim["pos"]
	ctx.deal_damage(tgt, dmg, dtype, hit_pos, false, {})
	var pts := PackedVector3Array([hit_pos])

	# Hold-to-stun: 3 s of continuous beam on the same robot -> 0.75 s stun.
	var tid: int = tgt.get_instance_id()
	var gap: float = now - float(st.get("last_t", -100.0))
	if int(st.get("hold_id", 0)) == tid and gap <= HOLD_GAP_SEC:
		st["hold_t"] = float(st.get("hold_t", 0.0)) + 1.0 / hz
	else:
		st["hold_t"] = 1.0 / hz
	st["hold_id"] = tid
	st["last_t"] = now
	if float(st["hold_t"]) >= _f(p, "stun_hold_sec", 3.0) - 0.0001:
		if _alive(tgt):
			ctx.apply_status(tgt, &"emp", {"sec": _f(p, "stun_sec", 0.75), "damage": 0.0})
		fx["stun"] = hit_pos
		st["hold_t"] = 0.0

	# Chain lightning.
	var wet: bool = is_wet(tgt)
	fx["wet"] = wet
	var n: int = int(_f(p, "chains", 2.0)) + int(_f(p, "bonus_chains", _f(p, "chains_bonus", 0.0)))
	if wet:
		n += int(_f(p, "wet_bonus_chains", 2.0))
	var links: Array = find_chain(ctx, tgt, n, _f(p, "chain_radius", 6.0))
	var falloff: float = _f(p, "chain_falloff", 0.6)
	var segs := PackedVector3Array()
	var prev: Vector3 = hit_pos
	for c in links:
		var cp: Vector3 = aim_point(c)
		if _alive(c):
			ctx.deal_damage(c, dmg * falloff, dtype, cp, false, {"chain": true})
		segs.append(prev)
		segs.append(cp)
		pts.append(cp)
		prev = cp
	fx["segs"] = segs
	fx["pts"] = pts
	return fx


# ------------------------------------------------------------------ cosmetics

static func _muzzle(rig: Node, fallback: Vector3) -> Vector3:
	if rig != null and is_instance_valid(rig) and rig.has_method(&"get_muzzle_world_position"):
		var v: Variant = rig.call(&"get_muzzle_world_position")
		if v is Vector3 and v != Vector3.ZERO:
			return v
	return fallback


static func _sfx_loop(rig: Node, stats: Dictionary, pos: Vector3) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - float(rig.get_meta(&"tesla_sfx_t", -10.0)) < SFX_INTERVAL:
		return
	rig.set_meta(&"tesla_sfx_t", now)
	var wid: StringName = StringName(str(stats.get("id", "tesla_arc_rifle")))
	if rig.has_method(&"sfx_weapon"):
		rig.call(&"sfx_weapon", wid, &"fire", pos)


## Faint violet "ozone" wash over the shooter's screen while the beam runs (local shooter only, self-freeing).
static func ozone_tint(rig: Node, strength: float = 0.075) -> void:
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree() or FX.is_headless():
		return
	var layer: CanvasLayer = rig.get_node_or_null(^"TeslaOzoneTint") as CanvasLayer
	var rect: ColorRect
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "TeslaOzoneTint"
		layer.layer = 4
		rect = ColorRect.new()
		rect.name = "Rect"
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.color = Color(0.55, 0.42, 1.0, 0.0)
		var mat := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nuniform float k = 0.0;\nvoid fragment(){\n\tvec2 uv = SCREEN_UV - 0.5;\n\tfloat vig = smoothstep(0.15, 0.75, length(uv));\n\tfloat flick = 0.85 + 0.15 * sin(TIME * 377.0);\n\tCOLOR = vec4(0.58, 0.44, 1.0, k * (0.35 + 0.65 * vig) * flick);\n}\n"
		mat.shader = sh
		rect.material = mat
		layer.add_child(rect)
		rig.add_child(layer)
	else:
		rect = layer.get_node(^"Rect") as ColorRect
	var mat2: ShaderMaterial = rect.material as ShaderMaterial
	var prev: Variant = layer.get_meta(&"tw", null)
	if prev is Tween and (prev as Tween).is_valid():
		(prev as Tween).kill()
	mat2.set_shader_parameter(&"k", strength)
	var tw: Tween = layer.create_tween()
	tw.tween_interval(0.12)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(mat2):
			mat2.set_shader_parameter(&"k", v), strength, 0.0, 0.35)
	tw.tween_callback(layer.queue_free)
	layer.set_meta(&"tw", tw)


static func _draw_bolt(parent: Node, a: Vector3, b: Vector3, c1: Color, c2: Color, main: bool) -> void:
	# Thick jagged violet bolt + a thin white-hot core + one stray filament: reads as crackling, not as a laser.
	FX.beam_arc(parent, a, b, c1, 0.22 if main else 0.42, 0.09, 0.042 if main else 0.04)
	FX.beam_arc(parent, a, b, c2, 0.16, 0.06, 0.018)
	if randf() < 0.55:
		var mid: Vector3 = a.lerp(b, randf_range(0.3, 0.7))
		var off := Vector3(randf_range(-1, 1), randf_range(-0.6, 1), randf_range(-1, 1)).normalized() * randf_range(0.4, 1.1)
		FX.beam_arc(parent, mid, mid + off, c1, 0.3, 0.07, 0.015)


## Local shooter: drain predictively (HUD), draw the main bolt from the real muzzle, hum, ozone tint.
static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	var st: Dictionary = _ensure_init(entry, stats)
	var p: Dictionary = _params(stats)
	if not _drain(entry, stats, p):
		return
	st["idle"] = 0.0
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	var range_m: float = float(stats.get("range_m", 15.0))
	var end: Vector3 = origin + dir.normalized() * range_m
	var w3d: World3D = rig.get_world_3d() if rig is Node3D else null
	if w3d != null:
		var q := PhysicsRayQueryParameters3D.create(origin, end)
		var owner_node: Variant = rig.get(&"owner_player") if ("owner_player" in rig) else null
		if owner_node is CollisionObject3D:
			q.exclude = [(owner_node as CollisionObject3D).get_rid()]
		var hit: Dictionary = w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			end = hit["position"]
	var parent: Node = FX.world_parent(rig)
	var c1: Color = _color(stats, "color", DEF_COLOR)
	var c2: Color = _color(stats, "color2", DEF_COLOR2)
	var mz: Vector3 = _muzzle(rig, origin)
	_draw_bolt(parent, mz, end, c1, c2, true)
	rig.set_meta(&"tesla_pred_end", end)
	_sfx_loop(rig, stats, mz)
	ozone_tint(rig)


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	var parent: Node = FX.world_parent(rig)
	var c1: Color = _color(stats, "color", DEF_COLOR)
	var c2: Color = _color(stats, "color2", DEF_COLOR2)
	var o: Vector3 = fx.get("o", Vector3.ZERO)
	var end: Vector3 = fx.get("end", o)
	if not is_shooter:
		var mz: Vector3 = o
		if rig.has_method(&"get_remote_muzzle_position"):
			var v: Variant = rig.call(&"get_remote_muzzle_position")
			if v is Vector3:
				mz = v
		_draw_bolt(parent, mz, end, c1, c2, true)
		_sfx_loop(rig, stats, mz)
	elif bool(fx.get("hit", false)):
		# Host-confirmed target can differ from the predicted ray (aim assist): bridge the gap.
		var pe: Variant = rig.get_meta(&"tesla_pred_end", end)
		if pe is Vector3 and (pe as Vector3).distance_to(end) > 0.75:
			_draw_bolt(parent, pe, end, c1, c2, false)
	var segs: Variant = fx.get("segs", PackedVector3Array())
	if segs is PackedVector3Array:
		var s: PackedVector3Array = segs
		for i in range(0, s.size() - 1, 2):
			_draw_bolt(parent, s[i], s[i + 1], c1, c2, false)
	if bool(fx.get("hit", false)):
		var pts: Variant = fx.get("pts", PackedVector3Array())
		if pts is PackedVector3Array:
			for pt in (pts as PackedVector3Array):
				if randf() < 0.3:
					FX.impact(parent, pt, Vector3.UP, c1, &"spark", 0.45)
		if randf() < 0.2:
			FX.light_flash(parent, end, c1, 2.0, 5.0, 0.06)
	var stun: Variant = fx.get("stun", null)
	if stun is Vector3:
		FX.ring(parent, stun, 1.4, c1, 0.4, 0.15)
		FX.burst(parent, stun, c2, 18, 7.0, 0.4, 0.05)
		FX.text_pop(parent, (stun as Vector3) + Vector3.UP * 0.8, "OHM-STRUCK!", c1, 0.45, 0.9)
		if rig.has_method(&"sfx"):
			rig.call(&"sfx", &"wpn_tesla_stun", stun)
