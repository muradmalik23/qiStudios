extends RefCounted
## cone.gd: Train-Whistle Sonic Cannon, weapon #7. Owner: weapons worker D.
## fire_mode "charge": the rig fires on release with params.charge (0..1 of charge_sec 0.6) and params.held_sec.
## Host-authoritative blast: every robot in an 18 m / 40 deg cone (line of sight) takes 160 sonic damage and a 12 m
## knockback. A FULL charge plays the Boilermaker Special whistle, staggers anything under 1,000 HP, hits shields x2
## (opts.shield_mult, lead ruling #1) and makes drones in the cone crash (apply_emp -> PanopticonDrone EMP crash).
## Grad "Freight Priority": the blast becomes a narrow 30 m line.
## Ammo: entry.charges (3, rarity-scaled), each regenerates in charge_regen_sec 4 s by pulling 1 from entry.reserve (15).
##
## fx payload: {ok, ammo:0, o, d, full:bool, line:bool, range:float, half:float, ch:float, pts:PackedVector3Array,
##   stag:PackedVector3Array, crash:PackedVector3Array}

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")

const PARTIAL_MIN_MULT: float = 0.6     # an un-charged tap still honks: 60% damage/knockback, no specials
const FULL_EPS: float = 0.999
const LINE_HALF_WIDTH: float = 1.6      # Freight Priority line radius (m)
const DRONE_CRASH_SEC: float = 2.5
const DEF_COLOR := Color(1.0, 0.78, 0.25)
const DEF_COLOR2 := Color(0.85, 0.92, 1.0)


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


static func is_line_mode(stats: Dictionary) -> bool:
	if has_perk(stats, &"freight_priority"):
		return true
	var p: Dictionary = _params(stats)
	return bool(p.get("line_mode", false))


static func line_half_width(stats: Dictionary) -> float:
	var p: Dictionary = _params(stats)
	return 0.5 * _f(p, "line_width_m", _f(p, "grad_line_width_m", LINE_HALF_WIDTH * 2.0))


static func charges_max(stats: Dictionary) -> float:
	for k in ["charges_max", "max_charges"]:
		if stats.has(k) and (stats[k] is float or stats[k] is int) and float(stats[k]) > 0.0:
			return float(stats[k])
	return _f(_params(stats), "charges", 3.0)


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
	if not st.has("cone_init"):
		st["cone_init"] = true
		if not entry.has("charges") or float(entry.get("charges", 0.0)) <= 0.0:
			entry["charges"] = charges_max(stats)
		if not entry.has("reserve"):
			entry["reserve"] = float(stats.get("reserve", 15))
	return st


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


static func is_drone(t: Node) -> bool:
	if t == null:
		return false
	if t.is_in_group(&"drones") or t.is_in_group(&"flying") or t.is_in_group(&"drone"):
		return true
	if "is_flying" in t and bool(t.get("is_flying")):
		return true
	if "hover_altitude_nominal" in t:   # PanopticonDrone
		return true
	var s: Script = t.get_script() as Script
	return s != null and s.resource_path.get_file().to_lower().contains("drone")


static func _max_hp(t: Node) -> float:
	for k in ["max_hp", "max_health"]:
		if k in t:
			var v: Variant = t.get(k)
			if v is float or v is int:
				return float(v)
	if "hp" in t:
		return float(t.get("hp"))
	return 0.0


## Robots hit by this blast (cone, or the Freight Priority line). Exposed for tests.
static func gather_targets(ctx, origin: Vector3, dir: Vector3, stats: Dictionary) -> Array:
	var p: Dictionary = _params(stats)
	var out: Array = []
	if ctx == null:
		return out
	if is_line_mode(stats):
		var line_r: float = _f(p, "grad_line_range", 30.0)
		var hw: float = line_half_width(stats)
		if not ctx.has_method(&"targets_in_radius"):
			return out
		var cands: Array = ctx.targets_in_radius(origin + dir * line_r * 0.5, line_r * 0.5 + hw + 1.0, {"los": true})
		for c in cands:
			if not _alive(c):
				continue
			var rel: Vector3 = aim_point(c) - origin
			var along: float = rel.dot(dir)
			if along < 0.0 or along > line_r:
				continue
			var perp: float = (rel - dir * along).length()
			# Allow for body width: a robot whose centre is just outside still gets clipped by the line.
			if perp <= hw + 0.45:
				out.append(c)
		return out
	var range_m: float = float(stats.get("range_m", 18.0))
	var half: float = _f(p, "cone_deg", 40.0) * 0.5
	if ctx.has_method(&"targets_in_cone"):
		for c in ctx.targets_in_cone(origin, dir, range_m, half, {"los": true}):
			if _alive(c):
				out.append(c)
	return out


## Charge 0..1 for this blast. A MISSING/garbage value is an un-charged tap (0), never a free full blast.
## Order: params.host_charge (rig, host-written) -> params.host_hold_sec / charge_sec (rig, host-measured)
## -> sanitized "charge" (host-local/tests; the rig clamps remote values).
static func host_charge(params: Dictionary, stats: Dictionary = {}) -> float:
	var v: Variant = params.get("host_charge", null)
	if (v is float or v is int) and is_finite(float(v)):
		return clampf(float(v), 0.0, 1.0)
	var h: Variant = params.get("host_hold_sec", null)
	if (h is float or h is int) and is_finite(float(h)):
		return clampf(float(h) / charge_sec(stats), 0.0, 1.0)
	var c: Variant = params.get("charge", null)
	if (c is float or c is int) and is_finite(float(c)):
		return clampf(float(c), 0.0, 1.0)
	return 0.0


static func charge_sec(stats: Dictionary) -> float:
	var s: Variant = stats.get("charge_sec", null)
	if (s is float or s is int) and float(s) > 0.0:
		return maxf(0.05, float(s))
	return maxf(0.05, _f(_params(stats), "charge_sec", 0.6))


static func can_fire(entry: Dictionary, stats: Dictionary) -> bool:
	_ensure_init(entry, stats)
	return float(entry.get("charges", 0.0)) >= 1.0


static func tick_entry(entry: Dictionary, stats: Dictionary, delta: float, firing: bool) -> void:
	var st: Dictionary = _ensure_init(entry, stats)
	var p: Dictionary = _params(stats)
	var mx: float = charges_max(stats)
	var ch: float = float(entry.get("charges", 0.0))
	if ch >= mx:
		entry["charges"] = mx
		st["regen"] = 0.0
		return
	var infinite: bool = bool(stats.get("infinite_reserve", false))
	if not infinite and float(entry.get("reserve", 0.0)) < 1.0:
		st["regen"] = 0.0
		return
	var per: float = maxf(0.05, _f(p, "charge_regen_sec", 4.0))
	var r: float = float(st.get("regen", 0.0)) + maxf(delta, 0.0)
	while r >= per and ch < mx and (infinite or float(entry.get("reserve", 0.0)) >= 1.0):
		r -= per
		ch += 1.0
		if not infinite:
			entry["reserve"] = float(entry.get("reserve", 0.0)) - 1.0
	entry["charges"] = ch
	st["regen"] = r if ch < mx else 0.0


static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	_ensure_init(entry, stats)
	if float(entry.get("charges", 0.0)) < 1.0:
		return {"ok": false}
	var p: Dictionary = _params(stats)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var charge: float = host_charge(params, stats)
	var full: bool = charge >= FULL_EPS
	var mult: float = 1.0 if full else lerpf(PARTIAL_MIN_MULT, 1.0, charge)
	entry["charges"] = float(entry["charges"]) - 1.0
	var line: bool = is_line_mode(stats)
	var dmg: float = float(stats.get("damage", 160.0)) * mult
	var dtype: StringName = StringName(str(stats.get("damage_type", "sonic")))
	var kb: float = _f(p, "knockback_m", 12.0) * mult
	var shield_mult: float = _f(p, "full_shield_mult", 2.0) if full else 1.0
	var stag_cap: float = _f(p, "stagger_hp_cap", 1000.0)
	var stag_sec: float = _f(p, "stagger_sec", 1.0)
	var fx: Dictionary = {"ok": true, "ammo": 0, "o": origin, "d": dir, "full": full, "line": line, "ch": charge,
		"range": _f(p, "grad_line_range", 30.0) if line else float(stats.get("range_m", 18.0)),
		"half": _f(p, "cone_deg", 40.0) * 0.5, "pts": PackedVector3Array(), "stag": PackedVector3Array(),
		"crash": PackedVector3Array()}
	var pts := PackedVector3Array()
	var stag := PackedVector3Array()
	var crash := PackedVector3Array()
	for t in gather_targets(ctx, origin, dir, stats):
		var tp: Vector3 = aim_point(t)
		var drone: bool = is_drone(t)
		var max_hp: float = _max_hp(t)
		ctx.deal_damage(t, dmg, dtype, tp, false, {"shield_mult": shield_mult})
		pts.append(tp)
		if not _alive(t):
			continue
		var push: Vector3 = tp - origin
		push.y = 0.0
		push = push.normalized() if push.length_squared() > 0.0001 else Vector3(dir.x, 0.0, dir.z).normalized()
		var kvec: Vector3 = push * kb + Vector3.UP * kb * 0.25
		var kb_ok: Variant = ctx.apply_status(t, &"knockback", {"vec": kvec, "distance": kb})
		if not (kb_ok is bool and kb_ok):
			_knockback_fallback(t, kvec)  # only when WeaponContext couldn't apply it (no double shove)
		if full:
			if max_hp < stag_cap:
				ctx.apply_status(t, &"stagger", {"sec": stag_sec, "bypass": true})
				stag.append(tp)
			if drone:
				# Drones in the cone crash: EMP drop (PanopticonDrone's EMP_CRASH state) + a crash status for others.
				ctx.apply_status(t, &"emp", {"sec": DRONE_CRASH_SEC, "damage": 0.0})
				crash.append(tp)
	fx["pts"] = pts
	fx["stag"] = stag
	fx["crash"] = crash
	return fx


## Host-side fallback, used only when ctx.apply_status(knockback) reports it could not apply the shove.
static func _knockback_fallback(t: Node, vec: Vector3) -> void:
	if t == null or not is_instance_valid(t) or t.has_method(&"apply_knockback"):
		return
	if t is CharacterBody3D:
		var cb := t as CharacterBody3D
		cb.velocity += vec


# ------------------------------------------------------------------ cosmetics

static func _sfx_id(stats: Dictionary, key: String, def: String) -> StringName:
	var s: Variant = stats.get("sfx", {})
	if s is Dictionary and str((s as Dictionary).get(key, "")) != "":
		return StringName(str((s as Dictionary)[key]))
	return StringName(def)


static func _muzzle(rig: Node, fallback: Vector3) -> Vector3:
	if rig != null and is_instance_valid(rig) and rig.has_method(&"get_muzzle_world_position"):
		var v: Variant = rig.call(&"get_muzzle_world_position")
		if v is Vector3 and v != Vector3.ZERO:
			return v
	return fallback


static func _blast_visual(rig: Node, stats: Dictionary, origin: Vector3, dir: Vector3, full: bool, line: bool, range_m: float, half: float) -> void:
	var parent: Node = FX.world_parent(rig)
	if parent == null:
		return
	var c1: Color = _color(stats, "color", DEF_COLOR)
	var c2: Color = _color(stats, "color2", DEF_COLOR2)
	if line:
		# Freight Priority: a constant-width 3 m pressure band down the track (matches the 3 m hit band),
		# with square frames marching along it.
		var hw: float = line_half_width(stats)
		_line_band(parent, origin, dir, range_m, hw * 2.0, c1, 0.4)
		var steps: int = 7
		for i in range(steps):
			var t: float = float(i + 1) / float(steps)
			_line_frame(parent, origin + dir * range_m * t, dir, hw, c1 if i % 2 == 0 else c2, 0.2 + 0.25 * t)
	else:
		FX.cone_ripple(parent, origin, dir, range_m, half, c1, 0.45 if full else 0.3)
		if full:
			FX.cone_ripple(parent, origin, dir, range_m * 0.7, half * 0.8, c2, 0.3)
	FX.ring(parent, origin + dir * 0.6, 0.5 if full else 0.3, c2, 0.25, 0.08)
	FX.light_flash(parent, origin + dir * 1.0, c1, 5.0 if full else 2.5, 8.0, 0.12)
	if full:
		FX.text_pop(parent, origin + dir * 2.5 + Vector3.UP * 1.1, "TOOT TOOT!", c1, 0.6, 0.9)


static func _band_mat(color: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	return m


static func _fade_free(mi: MeshInstance3D, mat: StandardMaterial3D, life: float) -> void:
	if not mi.is_inside_tree():
		mi.queue_free()
		return
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, maxf(0.05, life))
	tw.tween_callback(mi.queue_free)


## Flat glowing ribbon of constant width lying along the blast line (headless: no-op).
static func _line_band(parent: Node, origin: Vector3, dir: Vector3, length: float, width: float, color: Color, life: float) -> void:
	if parent == null or DisplayServer.get_name() == "headless":
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, 1.6, length)
	mi.mesh = bm
	var mat := _band_mat(color, 0.16)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var center: Vector3 = origin + dir.normalized() * length * 0.5
	mi.global_transform = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), center)
	_fade_free(mi, mat, life)


## Square frame (constant half-width) facing down the line.
static func _line_frame(parent: Node, pos: Vector3, dir: Vector3, hw: float, color: Color, life: float) -> void:
	if parent == null or DisplayServer.get_name() == "headless" or absf(dir.normalized().dot(Vector3.UP)) > 0.98:
		return
	var root := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	root.mesh = im
	var mat := _band_mat(color, 0.85)
	root.material_override = mat
	root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hh: float = 0.8
	var th: float = 0.07
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in [Rect2(-hw, hh - th, hw * 2.0, th), Rect2(-hw, -hh, hw * 2.0, th), Rect2(-hw, -hh, th, hh * 2.0), Rect2(hw - th, -hh, th, hh * 2.0)]:
		var a := Vector3(r.position.x, r.position.y, 0)
		var b := Vector3(r.end.x, r.position.y, 0)
		var cc := Vector3(r.end.x, r.end.y, 0)
		var d := Vector3(r.position.x, r.end.y, 0)
		for v in [a, b, cc, a, cc, d]:
			im.surface_add_vertex(v)
	im.surface_end()
	parent.add_child(root)
	root.global_transform = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), pos)
	_fade_free(root, mat, life)


static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	_ensure_init(entry, stats)
	if float(entry.get("charges", 0.0)) >= 1.0:
		entry["charges"] = float(entry["charges"]) - 1.0
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	var p: Dictionary = _params(stats)
	var full: bool = host_charge(params, stats) >= FULL_EPS
	var line: bool = is_line_mode(stats)
	var range_m: float = _f(p, "grad_line_range", 30.0) if line else float(stats.get("range_m", 18.0))
	var mz: Vector3 = _muzzle(rig, origin)
	_blast_visual(rig, stats, mz, dir.normalized(), full, line, range_m, _f(p, "cone_deg", 40.0) * 0.5)
	_play_sounds(rig, stats, mz, full)
	if rig.has_method(&"add_trauma"):
		rig.call(&"add_trauma", 0.55 if full else 0.3)


static func _play_sounds(rig: Node, stats: Dictionary, pos: Vector3, full: bool) -> void:
	var wid: StringName = StringName(str(stats.get("id", "train_whistle_cannon")))
	if rig.has_method(&"sfx_weapon"):
		rig.call(&"sfx_weapon", wid, &"fire", pos)   # bass rumble + train-horn chord
	if full and rig.has_method(&"sfx"):
		rig.call(&"sfx", _sfx_id(stats, "special", "wpn_sonic_whistle_full"), pos)   # Boilermaker Special whistle


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	var parent: Node = FX.world_parent(rig)
	var c1: Color = _color(stats, "color", DEF_COLOR)
	var c2: Color = _color(stats, "color2", DEF_COLOR2)
	var o: Vector3 = fx.get("o", Vector3.ZERO)
	var d: Vector3 = fx.get("d", Vector3.FORWARD)
	var full: bool = bool(fx.get("full", false))
	if not is_shooter:
		_blast_visual(rig, stats, o, d, full, bool(fx.get("line", false)), float(fx.get("range", 18.0)), float(fx.get("half", 20.0)))
		_play_sounds(rig, stats, o, full)
	var pts: Variant = fx.get("pts", PackedVector3Array())
	if pts is PackedVector3Array:
		for pt in (pts as PackedVector3Array):
			FX.impact(parent, pt, -d, c2, &"shock", 1.2 if full else 0.8)
	var stag: Variant = fx.get("stag", PackedVector3Array())
	if stag is PackedVector3Array:
		for pt in (stag as PackedVector3Array):
			FX.ring(parent, pt, 1.1, c1, 0.35, 0.1)
	var crash: Variant = fx.get("crash", PackedVector3Array())
	if crash is PackedVector3Array:
		for pt in (crash as PackedVector3Array):
			FX.burst(parent, pt, Color(0.5, 0.75, 1.0), 16, 5.0, 0.5, 0.05)
			FX.text_pop(parent, pt + Vector3.UP * 0.7, "DERAILED!", c1, 0.4, 0.9)
