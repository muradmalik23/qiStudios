extends Node3D
## BoomerangProjectile: the Unfinished-P Boomerang in flight (weapon #12). Owner: weapons worker E.
##
## Host: authoritative flight + hits. Clients: cosmetic replica (same path algorithm, driven by the spawn payload
## and the owner's replicated position; host "hit" / "catch" / "despawn" events are reliable).
##
## Flight path (25 m arc, documented):
##   OUT  (duration range/speed): pos = A + F*range*sin(pi/2*s) + R*lat*s^2   (leaves along the aim ray, decelerates
##        into the apex, drifts sideways into a curve; lat = LATERAL_FRAC * range). A wall on the way out turns it back.
##   BACK quadratic Bezier from the apex P0 to the thrower's CURRENT hand position B(t), control point
##        C = P0 + (B - P0)*0.4 + R*lat*1.2 (bows out: the whole flight traces a "P" loop), recomputed every step so it
##        homes on a moving thrower. Speed ramps 0.4x -> 1.25x speed. Walls are ignored on the way back.
##   Arrival: within ARRIVE_DIST of the hand, or Bezier parameter >= 1. Safety: MAX_LIFE_SEC.
## Hits: every robot max once per leg, at most `max_hits` per leg; out = dmg_out, back = dmg_back.

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const SHELL := preload("res://entities/weapons/world/MortarShell.gd")  # shared static target helpers
const WORLD_MODELS_PATH := "res://entities/weapons/viewmodels/WorldModels.gd"
const KIND := &"boomerang"
const BEHAVIOR := &"boomerang"

const L_WORLD := 1
const L_VEHICLES := 4
const L_ENEMIES := 8
const L_PROPS := 16
const WALL_MASK := L_WORLD | L_VEHICLES | L_PROPS

const LATERAL_FRAC := 0.32  # sideways banana bow at the apex = 0.32 * range (8 m at 25 m); back leg bows 1.2x that
const ARRIVE_DIST := 0.9
const HIT_RADIUS := 0.6
const MAX_LIFE_SEC := 8.0
const MODEL_SCALE := 2.0  # gameplay readability (the P is 0.36 m tall at 1x)
const SPIN_RATE := 15.0  # rad/s (~2.4 rev/s: fast enough to read as spinning, slow enough to read as a P)
const BANK_DEG := 50.0
const TRAIL_LIFE := 0.28  # s: short fading ribbon
const WHISTLE_EVERY := 0.42
const STATE_HZ := 10.0
const TRAIL_GOLD := Color(1.0, 0.72, 0.18)

enum Phase { OUT, BACK, DONE }

# --- injected ---
var rig: Node = null
var ctx: Variant = null
var owner_node: Node3D = null
var entry: Dictionary = {}  # host: the owner's loadout entry (by reference); flight flags live in entry.state
var peer_id: int = 1
var uid: int = 0
var replica: bool = false
var weapon_id: StringName = &"unfinished_p_boomerang"
var primary: bool = true
var split_index: int = 0

var origin: Vector3 = Vector3.ZERO
var fwd: Vector3 = Vector3.FORWARD
var range_m: float = 25.0
var speed: float = 24.0
var dmg_out: float = 70.0
var dmg_back: float = 70.0
var dmg_type: StringName = &"kinetic"
var max_hits: int = 4
var cooldown: float = 1.2
var bonus: bool = false
var lat_sign: float = 1.0
var color: Color = Color(1.0, 0.76, 0.18)
## Host time source (boomerang.gd live_clock_callable(ctx)); invalid -> Time ticks (same domain as ctx.now).
var clock: Callable = Callable()

# --- sim state ---
var phase: int = Phase.OUT
var s: float = 0.0
var age: float = 0.0
var back_age: float = 0.0
var apex: Vector3 = Vector3.ZERO
var hits_out: Dictionary = {}  # instance_id -> true
var hits_back: Dictionary = {}
var hit_log: Array = []  # host: [{t, leg, dmg}] (tests)
var arrived_perfect: bool = false
var _right: Vector3 = Vector3.RIGHT
var _model: Node3D = null
var _spin_node: Node3D = null
var _whistle_t: float = 0.0
var _state_t: float = 0.0
var _trail: MeshInstance3D = null
var _trail_mesh: ImmediateMesh = null
var _trail_pts: Array = []  # [Vector3, age]
var _last_owner_hand: Vector3 = Vector3.ZERO
var _sphere: SphereShape3D = null
var _shape_q: PhysicsShapeQueryParameters3D = null


func setup(init: Dictionary) -> void:
	for k: String in init.keys():
		var v: Variant = init[k]
		match k:
			"rig": rig = v
			"ctx": ctx = v
			"owner", "owner_node": owner_node = v as Node3D
			"entry": entry = v if v is Dictionary else {}
			"peer_id", "peer": peer_id = int(v)
			"uid": uid = int(v)
			"replica": replica = bool(v)
			"weapon_id": weapon_id = StringName(str(v))
			"primary": primary = bool(v)
			"split_index": split_index = int(v)
			"origin", "o": origin = v
			"dir", "d": fwd = (v as Vector3).normalized() if (v is Vector3 and (v as Vector3).length_squared() > 0.0001) else Vector3.FORWARD
			"range_m": range_m = maxf(2.0, float(v))
			"speed": speed = maxf(1.0, float(v))
			"dmg_out": dmg_out = float(v)
			"dmg_back": dmg_back = float(v)
			"damage_type": dmg_type = StringName(str(v))
			"max_hits": max_hits = int(v)
			"cooldown": cooldown = float(v)
			"bonus": bonus = bool(v)
			"lat_sign": lat_sign = float(v)
			"color": color = SHELL._col(v, color)
			"clock":
				if v is Callable:
					clock = v
			"owner_path":
				pass
	if uid == 0:
		uid = randi() & 0x7fffffff
	name = "Boomerang_%d" % uid
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	_right = fwd.cross(Vector3.UP).normalized() if flat.length_squared() > 0.0001 else Vector3.RIGHT
	if is_inside_tree():
		global_position = origin
	else:
		position = origin
	_last_owner_hand = origin


func _ready() -> void:
	if owner_node == null and has_meta(&"owner_player") and get_meta(&"owner_player") is Node3D:
		owner_node = get_meta(&"owner_player") as Node3D
	if owner_node == null and ctx != null and ctx is Object and (ctx as Object).get("owner") is Node3D:
		owner_node = (ctx as Object).get("owner") as Node3D
	_sphere = SphereShape3D.new()
	_sphere.radius = HIT_RADIUS
	_build_visuals()
	if not replica:
		_mark_flags(true, false)


func _build_visuals() -> void:
	if FX.is_headless():
		return
	var wm: Script = load(WORLD_MODELS_PATH) as Script
	# Banked ~28 deg (like a real thrown boomerang) so the spinning letter reads from the side, not edge-on.
	var tilt := Node3D.new()
	tilt.name = "Tilt"
	tilt.rotation_degrees = Vector3(0, 0, BANK_DEG * (1.0 if lat_sign >= 0.0 else -1.0))
	add_child(tilt)
	_spin_node = Node3D.new()
	_spin_node.name = "Spin"
	tilt.add_child(_spin_node)
	if wm != null and wm.has_method(&"build_boomerang_p"):
		_model = wm.call(&"build_boomerang_p", 1.6 if bonus else 1.0) as Node3D
	if _model == null:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.22, 0.36, 0.05)
		mi.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.92, 0.9, 0.84)
		mi.material_override = m
		_model = Node3D.new()
		_model.add_child(mi)
	# Letter lies flat (rotate -90 about X), spins about Y.
	_model.rotation_degrees = Vector3(-90, 0, 0)
	_model.scale = Vector3.ONE * MODEL_SCALE
	_spin_node.add_child(_model)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.2 if not bonus else 2.4
	light.omni_range = 2.5
	add_child(light)
	# Gold ribbon trail (two crossed strips so it reads from any angle), world space.
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.name = "Trail"
	_trail.top_level = true
	_trail.mesh = _trail_mesh
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.vertex_color_use_as_albedo = true
	tm.albedo_color = Color(1, 1, 1, 1)
	_trail.material_override = tm
	add_child(_trail)
	_trail.global_transform = Transform3D.IDENTITY


# ------------------------------------------------------------------------------------------------ path
func hand_pos() -> Vector3:
	if owner_node != null and is_instance_valid(owner_node) and owner_node.is_inside_tree():
		var p := owner_node.global_position + Vector3(0, 1.35, 0)
		if owner_node.has_method(&"get_aim_origin"):
			var ao: Variant = owner_node.call(&"get_aim_origin")
			if ao is Vector3:
				p = (ao as Vector3) + Vector3(0, -0.25, 0)
		_last_owner_hand = p
	return _last_owner_hand


func lateral() -> float:
	return range_m * LATERAL_FRAC * lat_sign


func out_pos(u: float) -> Vector3:
	return origin + fwd * range_m * sin(PI * 0.5 * u) + _right * lateral() * u * u


func back_pos(u: float, b: Vector3) -> Vector3:
	var c := apex + (b - apex) * 0.4 + _right * lateral() * 1.2
	var iu := 1.0 - u
	return apex * iu * iu + c * 2.0 * iu * u + b * u * u


## Seconds until arrival at the current speed (host catch-window check). INF on the out leg.
func eta() -> float:
	if phase == Phase.DONE:
		return 0.0
	if phase == Phase.OUT:
		return INF
	var b := hand_pos()
	var cur := global_position if is_inside_tree() else position
	var remain := maxf(0.0, cur.distance_to(b) - ARRIVE_DIST)
	return remain / maxf(0.1, _back_speed())


func _back_speed() -> float:
	return speed * lerpf(0.4, 1.25, clampf(back_age / 0.45, 0.0, 1.0))


func _physics_process(delta: float) -> void:
	if phase == Phase.DONE:
		return
	step(delta)
	_update_visuals(delta)


## One simulation step (public for deterministic tests).
func step(delta: float) -> void:
	if phase == Phase.DONE:
		return
	age += delta
	var cur := global_position if is_inside_tree() else position
	var nxt := cur
	if phase == Phase.OUT:
		var t_out := range_m / speed
		s = minf(1.0, s + delta / t_out)
		nxt = out_pos(s)
		if not replica:
			var wall := _ray(cur, nxt, WALL_MASK)
			if not wall.is_empty():
				nxt = (wall["position"] as Vector3) - (nxt - cur).normalized() * 0.2
				_set_pos(nxt)
				_on_wall(nxt, wall.get("normal", Vector3.UP))
				_begin_back(nxt)
				return
		_sweep_hits(cur, nxt)
		_set_pos(nxt)
		if s >= 1.0:
			_begin_back(nxt)
	elif phase == Phase.BACK:
		back_age += delta
		var b := hand_pos()
		var chord := maxf(1.0, apex.distance_to(b) * 1.15)
		s = minf(1.0, s + delta * _back_speed() / chord)
		nxt = back_pos(s, b)
		_sweep_hits(cur, nxt)
		_set_pos(nxt)
		if nxt.distance_to(b) <= ARRIVE_DIST or s >= 1.0:
			arrive(false)
			return
	if age >= MAX_LIFE_SEC and phase != Phase.DONE:
		arrive(false)
		return
	if not replica:
		_state_t += delta
		if _state_t >= 1.0 / STATE_HZ:
			_state_t = 0.0
			_send_state()


func _set_pos(p: Vector3) -> void:
	if is_inside_tree():
		global_position = p
	else:
		position = p


func _begin_back(at: Vector3) -> void:
	if phase != Phase.OUT:
		return
	phase = Phase.BACK
	apex = at
	s = 0.0
	back_age = 0.0
	if not replica:
		_mark_flags(true, true)


func _on_wall(p: Vector3, n: Vector3) -> void:
	var parent := FX.world_parent(self)
	FX.impact(parent, p, n, Color(0.95, 0.93, 0.86), &"spark", 0.8)
	SHELL._sfx(self, &"wpn_hit_body", p, {"pitch": 1.4})
	if not replica:
		_replicate({"ev": "wall", "p": p, "n": n})


# ------------------------------------------------------------------------------------------------ hits (host)
func _sweep_hits(from: Vector3, to: Vector3) -> void:
	if replica:
		return
	var leg := hits_out if phase == Phase.OUT else hits_back
	if leg.size() >= max_hits:
		return
	var dist := from.distance_to(to)
	var steps := maxi(1, int(ceil(dist / 0.3)))
	# Perf: the group fallback is prefiltered ONCE per frame to robots near this segment (distance squared),
	# and _overlap reuses one shape query instead of allocating per sub-step.
	var cands := _group_candidates(from, to)
	for i in steps:
		var p := from.lerp(to, float(i + 1) / float(steps))
		for t: Node in _overlap(p, cands):
			if leg.size() >= max_hits:
				return
			var id := t.get_instance_id()
			if leg.has(id):
				continue
			leg[id] = true
			_hit(t, p)


## Enemies whose capsule could touch the segment from..to this frame (bounding-sphere distance-squared test).
func _group_candidates(from: Vector3, to: Vector3) -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	var mid := (from + to) * 0.5
	var reach := from.distance_to(to) * 0.5 + HIT_RADIUS + 0.35 + 1.9
	var reach_sq := reach * reach
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		if not (n is Node3D) or n.get(&"is_dead") == true:
			continue
		if (n as Node3D).global_position.distance_squared_to(mid) <= reach_sq:
			out.append(n)
	return out


func _overlap(p: Vector3, cands: Array = []) -> Array:
	var out: Array = []
	var seen := {}
	if is_inside_tree() and _sphere != null:
		var space := get_world_3d().direct_space_state
		if _shape_q == null:
			_shape_q = PhysicsShapeQueryParameters3D.new()
			_shape_q.shape = _sphere
			_shape_q.collision_mask = L_ENEMIES
			_shape_q.collide_with_areas = false
			_shape_q.collide_with_bodies = true
			if owner_node is CollisionObject3D and is_instance_valid(owner_node):
				_shape_q.exclude = [(owner_node as CollisionObject3D).get_rid()]
		var q := _shape_q
		q.transform = Transform3D(Basis.IDENTITY, p)
		for r: Dictionary in space.intersect_shape(q, 16):
			var t := SHELL.resolve_target(r.get("collider"))
			if t != null and not seen.has(t.get_instance_id()) and t.get(&"is_dead") != true:
				seen[t.get_instance_id()] = true
				out.append(t)
		# Group fallback: robots without (or with tiny) collision shapes. Capsule feet+0.2 .. feet+1.8.
		var r2 := (HIT_RADIUS + 0.35) * (HIT_RADIUS + 0.35)
		for n: Node in cands:
			if n == null or not is_instance_valid(n) or seen.has(n.get_instance_id()) or n.get(&"is_dead") == true:
				continue
			var e := (n as Node3D).global_position
			var c := Vector3(e.x, clampf(p.y, e.y + 0.2, e.y + 1.8), e.z)
			if c.distance_squared_to(p) <= r2:
				seen[n.get_instance_id()] = true
				out.append(n)
	return out


func _hit(t: Node, p: Vector3) -> void:
	var dmg := dmg_out if phase == Phase.OUT else dmg_back
	var leg := "out" if phase == Phase.OUT else "back"
	var hp := (t as Node3D).global_position + Vector3(0, 1.0, 0) if t is Node3D else p
	var dealt := 0.0
	if ctx != null and ctx is Object and (ctx as Object).has_method(&"deal_damage"):
		var r: Variant = ctx.deal_damage(t, dmg, dmg_type, hp, false, {})
		dealt = float((r as Dictionary).get("dealt", 0.0)) if r is Dictionary else 0.0
	elif t.has_method(&"apply_damage"):
		var v: Variant = t.call(&"apply_damage", dmg, hp, owner_node, dmg_type, false)
		dealt = float(v) if (v is float or v is int) else dmg
	hit_log.append({"t": t, "leg": leg, "dmg": dmg, "dealt": dealt})
	_hit_fx(self, p)
	_replicate({"ev": "hit", "p": p})


static func _hit_fx(from: Node, p: Vector3) -> void:
	var parent := FX.world_parent(from)
	FX.impact(parent, p, Vector3.UP, Color(1.0, 0.8, 0.3), &"spark", 1.0)
	FX.burst(parent, p, Color(0.96, 0.94, 0.88), 10, 5.0, 0.3, 0.05)
	SHELL._sfx(from, &"wpn_boomerang_hit", p)


# ------------------------------------------------------------------------------------------------ arrival
## Auto-catch (perfect=false) or the host-validated perfect catch (perfect=true). Frees the node.
func arrive(perfect: bool) -> void:
	if phase == Phase.DONE:
		return
	phase = Phase.DONE
	arrived_perfect = perfect
	if not replica:
		if primary:
			var st := _st()
			st["in_flight"] = false
			st["returning"] = false
			st["arrive_t"] = now_sec()
			if not perfect:
				entry["cooldown"] = cooldown
		_replicate({"ev": "catch", "perfect": perfect, "primary": primary})
		if not perfect:
			catch_fx(self, global_position if is_inside_tree() else position, false, false)
	if is_inside_tree():
		visible = false
		set_physics_process(false)
		get_tree().create_timer(0.05).timeout.connect(_safe_free)


func _safe_free() -> void:
	if is_instance_valid(self) and not is_queued_for_deletion():
		queue_free()


## Host clock (see boomerang.gd _now): injected Callable, else Time ticks (the ctx.now domain).
func now_sec() -> float:
	if clock.is_valid():
		return float(clock.call())
	return Time.get_ticks_msec() / 1000.0


func _st() -> Dictionary:
	if not entry.has("state") or not (entry["state"] is Dictionary):
		entry["state"] = {}
	return entry["state"]


func _mark_flags(in_flight: bool, returning: bool) -> void:
	if not primary:
		return
	var st := _st()
	st["in_flight"] = in_flight
	st["returning"] = returning
	st["uid"] = uid


static func catch_fx(from: Node, p: Vector3, perfect: bool, is_shooter: bool) -> void:
	if from == null or not from.is_inside_tree():
		return
	var parent := FX.world_parent(from)
	if perfect:
		SHELL._sfx(from, &"wpn_boomerang_catch_perfect", p)
		FX.burst(parent, p, Color(1.0, 0.82, 0.25), 24, 6.0, 0.4, 0.05)
		FX.light_flash(parent, p, Color(1.0, 0.82, 0.3), 3.0, 3.0, 0.12)
		if is_shooter:
			var cam := from.get_viewport().get_camera_3d() if from.get_viewport() != null else null
			var tp := p
			if cam != null:
				tp = cam.global_position - cam.global_basis.z * 2.2 + Vector3(0, 0.35, 0)
			FX.text_pop(parent, tp, "CAUGHT IT!" if randf() < 0.6 else "FINISHED!", Color(1.0, 0.82, 0.25), 0.35, 0.9)
	else:
		SHELL._sfx(from, &"wpn_boomerang_catch", p)


# ------------------------------------------------------------------------------------------------ net
func _replicate(d: Dictionary) -> void:
	if replica or rig == null or not is_instance_valid(rig):
		return
	d["uid"] = uid
	d["behavior"] = String(BEHAVIOR)
	d["weapon_id"] = String(weapon_id)
	if rig.has_method(&"replicate_world"):
		rig.call(&"replicate_world", KIND, d, BEHAVIOR)


func _send_state() -> void:
	if rig == null or not is_instance_valid(rig):
		return
	var d := {"ev": "state", "uid": uid, "p": global_position if is_inside_tree() else position,
		"ph": phase, "s": s, "behavior": String(BEHAVIOR), "weapon_id": String(weapon_id)}
	if rig.has_method(&"replicate_world_state"):
		rig.call(&"replicate_world_state", KIND, uid, d, BEHAVIOR)
	elif rig.has_method(&"replicate_state"):
		rig.call(&"replicate_state", KIND, uid, d)


## Replica: soft correction toward the host's reported position/phase.
func apply_state(d: Dictionary) -> void:
	if not replica:
		return
	var ph := int(d.get("ph", phase))
	var hp: Vector3 = d.get("p", position)
	if ph == Phase.BACK and phase == Phase.OUT:
		_begin_back(hp)
	if is_inside_tree():
		var cur := global_position
		if cur.distance_to(hp) > 4.0:
			global_position = hp
		else:
			global_position = cur.lerp(hp, 0.35)


func net_spawn_payload() -> Dictionary:
	return {"ev": "spawn", "uid": uid, "o": origin, "d": fwd, "range_m": range_m, "speed": speed,
		"lat_sign": lat_sign, "bonus": bonus, "primary": primary, "split_index": split_index,
		"color": color.to_html(), "peer_id": peer_id, "behavior": String(BEHAVIOR), "weapon_id": String(weapon_id)}


# ------------------------------------------------------------------------------------------------ visuals
func _update_visuals(delta: float) -> void:
	if _spin_node != null:
		_spin_node.rotate_y(SPIN_RATE * delta * (1.0 if lat_sign >= 0.0 else -1.0))
	_whistle_t -= delta
	if _whistle_t <= 0.0 and _model != null:
		_whistle_t = WHISTLE_EVERY
		SHELL._sfx(self, &"wpn_boomerang_whistle", global_position, {"pitch": 1.15 if bonus else 1.0})
	if _trail_mesh == null:
		return
	for pt: Array in _trail_pts:
		pt[1] += delta
	_trail_pts.push_front([global_position, 0.0])
	while _trail_pts.size() > 2 and float(_trail_pts[-1][1]) > TRAIL_LIFE:
		_trail_pts.pop_back()
	_draw_trail()


func _draw_trail() -> void:
	_trail_mesh.clear_surfaces()
	if _trail_pts.size() < 2:
		return
	# The letter is limestone white (def color); the TRAIL is the gold ribbon (GDD "gold trail").
	var c := TRAIL_GOLD if not bonus else Color(1.0, 0.9, 0.4)
	for axis_i in 2:
		_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in _trail_pts.size():
			var p: Vector3 = _trail_pts[i][0]
			var a: float = 1.0 - clampf(float(_trail_pts[i][1]) / TRAIL_LIFE, 0.0, 1.0)
			a = a * a  # fast taper: bright at the boomerang, fading quickly behind it
			var nxt: Vector3 = _trail_pts[mini(i + 1, _trail_pts.size() - 1)][0]
			var prv: Vector3 = _trail_pts[maxi(i - 1, 0)][0]
			var tan := (prv - nxt)
			if tan.length_squared() < 0.000001:
				tan = Vector3.FORWARD
			tan = tan.normalized()
			var side := tan.cross(Vector3.UP) if axis_i == 0 else Vector3.UP.cross(tan).cross(tan)
			if side.length_squared() < 0.000001:
				side = Vector3.RIGHT
			side = side.normalized() * ((0.075 if not bonus else 0.1) * a + 0.008)
			_trail_mesh.surface_set_color(Color(c.r, c.g, c.b, a * 0.7))
			_trail_mesh.surface_add_vertex(p + side)
			_trail_mesh.surface_set_color(Color(c.r, c.g, c.b, a * 0.7))
			_trail_mesh.surface_add_vertex(p - side)
		_trail_mesh.surface_end()


func _ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	if not is_inside_tree() or from.is_equal_approx(to):
		return {}
	var excl: Array[RID] = []
	if owner_node is CollisionObject3D:
		excl.append((owner_node as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, excl)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty() and r.get("collider") is Node and SHELL._is_player_node(r["collider"]):
		return {}
	return r
