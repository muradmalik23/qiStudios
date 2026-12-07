extends Node3D
## MortarShell: the World's Largest Drum Mortar shell (weapon #10). Owner: weapons worker E.
##
## Host: simulated authoritatively (gravity arc, ray-swept collision vs world / enemies / hatch weakpoints).
## Clients: a cosmetic replica built by `lob.gd.replicate()` (same deterministic arc from the spawn payload),
## frozen + exploded when the host's reliable "boom" event arrives.
##
## Damage model (documented, GDD §1 #10):
##  * AoE: flat `damage` (180 Common) to every robot whose position is within `aoe_radius` (5 m) of the
##    impact point. NO falloff on purpose: the GDD number is "180 in 5 m", and the drum is a heavy with 16 shells.
##  * Direct hit on a Hot-Box hatch weakpoint (open hatch Area3D): the hatch target takes the shell as a
##    weakpoint hit instead of the AoE hit. EnemyBase applies the hatch's own 2.5x multiplier, so we never
##    multiply it ourselves (only a target without weakpoint support gets `hatch_mult` from us).
##  * Every shell reveals robots within `reveal_radius` (20 m) for `reveal_sec` (4 s): ctx.reveal + an
##    on-every-peer WeaponFX.reveal_marker.
##  * Small outward knockback (non-bosses decide via apply_knockback).
## Ground: impact comes from physics (WORLD_STATIC raycasts), never from y = 0.

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const KIND := &"mortar_shell"
const BEHAVIOR := &"lob"
const WORLD_MODELS_PATH := "res://entities/weapons/viewmodels/WorldModels.gd"

# Collision layer bits (core/PhysicsLayers.gd, inlined to avoid a class_name dependency).
const L_WORLD := 1
const L_VEHICLES := 4
const L_ENEMIES := 8
const L_PROPS := 16
const HIT_MASK := L_WORLD | L_VEHICLES | L_ENEMIES | L_PROPS

const MAX_LIFE_SEC := 9.0
const MODEL_SCALE := 1.9  # a mini drum you can read at 40 m

# --- injected (ctx.spawn_world gives rig / ctx; setup(init) gives the rest) ---
var rig: Node = null
var ctx: Variant = null
var owner_node: Node3D = null
var peer_id: int = 1
var uid: int = 0
var replica: bool = false
var weapon_id: StringName = &"drum_mortar"

var vel: Vector3 = Vector3.ZERO
var gravity: float = 14.0
var damage: float = 180.0
var dmg_type: StringName = &"thermite"
var aoe_radius: float = 5.0
var reveal_radius: float = 20.0
var reveal_sec: float = 4.0
var hatch_mult: float = 2.5
var color: Color = Color(1.0, 0.76, 0.18)
var color2: Color = Color(0.06, 0.05, 0.05)
var perks: Array = []
## Senior perk Big Ten Encore: this shell is the finale (damage/radius already scaled by lob.gd).
var finale: bool = false
## Grad perk World's LARGEST: a second blast `echo_delay` s later at the same spot for `echo_mult` x damage.
var echo_mult: float = 0.0
var echo_delay: float = 0.4
var echo_result: Dictionary = {}  # host: what the echo blast did (tests read this)

var age: float = 0.0
var exploded: bool = false
var result: Dictionary = {}  # host: what the explosion did (tests read this)
var _model: Node3D = null
var _spin: float = 0.0
var _trail_accum: float = 0.0
var _exclude: Array[RID] = []
var _ray_q: PhysicsRayQueryParameters3D = null


func setup(init: Dictionary) -> void:
	for k: String in init.keys():
		var v: Variant = init[k]
		match k:
			"rig": rig = v
			"ctx": ctx = v
			"owner", "owner_node": owner_node = v as Node3D
			"peer_id", "peer": peer_id = int(v)
			"uid": uid = int(v)
			"replica": replica = bool(v)
			"weapon_id": weapon_id = StringName(str(v))
			"origin", "o":
				if is_inside_tree():
					global_position = v
				else:
					position = v
			"velocity", "v": vel = v
			"gravity", "g": gravity = float(v)
			"damage": damage = float(v)
			"damage_type": dmg_type = StringName(str(v))
			"aoe_radius": aoe_radius = float(v)
			"reveal_radius": reveal_radius = float(v)
			"reveal_sec": reveal_sec = float(v)
			"hatch_mult": hatch_mult = float(v)
			"color": color = _col(v, color)
			"color2": color2 = _col(v, color2)
			"perks": perks = v if v is Array else []
			"finale": finale = bool(v)
			"echo_mult": echo_mult = float(v)
			"echo_delay": echo_delay = float(v)
			"age": age = float(v)
	if uid == 0:
		uid = randi() & 0x7fffffff
	name = "MortarShell_%d" % uid


static func _col(v: Variant, fallback: Color) -> Color:
	if v is Color:
		return v
	if v is String and String(v).length() > 0:
		return Color.from_string(String(v), fallback)
	return fallback


func _ready() -> void:
	if owner_node == null and has_meta(&"owner_player") and get_meta(&"owner_player") is Node3D:
		owner_node = get_meta(&"owner_player") as Node3D
	if owner_node == null and ctx != null and ctx is Object and (ctx as Object).get(&"owner") is Node3D:
		owner_node = (ctx as Object).get(&"owner") as Node3D
	if owner_node != null and owner_node is CollisionObject3D:
		_exclude.append((owner_node as CollisionObject3D).get_rid())
	if not replica and age > 0.0:
		# Fast-forward (spawn with latency compensation): advance along the arc without collision.
		var t := age
		age = 0.0
		_advance_free(t)
	_build_model()


func _build_model() -> void:
	if FX.is_headless():
		return
	var wm: Script = load(WORLD_MODELS_PATH) as Script
	if wm != null and wm.has_method(&"build_drum_shell"):
		_model = wm.call(&"build_drum_shell") as Node3D
	if _model == null:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.12
		cyl.bottom_radius = 0.12
		cyl.height = 0.15
		mi.mesh = cyl
		mi.rotation_degrees = Vector3(90, 0, 0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color2
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.4
		mi.material_override = mat
		_model = Node3D.new()
		_model.add_child(mi)
	_model.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model)
	# Hot gold glow so the shell reads against the sky.
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.6
	light.omni_range = 3.0
	add_child(light)
	_orient()


func _orient() -> void:
	if _model == null or vel.length_squared() < 0.0001 or not is_inside_tree():
		return
	var fwd := vel.normalized()
	var up := Vector3.UP if absf(fwd.y) < 0.98 else Vector3.RIGHT
	var b := Basis.looking_at(fwd, up)
	_model.global_basis = b * Basis(Vector3(0, 0, 1), _spin)
	_model.scale = Vector3.ONE * MODEL_SCALE


func _advance_free(t: float) -> void:
	var steps := maxi(1, int(ceil(t / 0.02)))
	var dt := t / float(steps)
	for i in steps:
		var nv := vel + Vector3.DOWN * gravity * dt
		position += (vel + nv) * 0.5 * dt
		vel = nv
		age += dt


func _physics_process(delta: float) -> void:
	if exploded:
		return
	step(delta)


## One simulation step. Public so tests can drive it deterministically.
func step(delta: float) -> void:
	if exploded:
		return
	age += delta
	var from := global_position if is_inside_tree() else position
	var nv := vel + Vector3.DOWN * gravity * delta
	var to := from + (vel + nv) * 0.5 * delta
	vel = nv
	var hit := _sweep(from, to)
	if not hit.is_empty():
		if replica:
			# Replica: park at the impact point and wait for the host's boom (reliable). Safety-free later.
			global_position = hit["position"]
			exploded = true
			get_tree().create_timer(1.5, false, true).timeout.connect(_safe_free)
			return
		global_position = hit["position"]
		explode(hit["position"], hit.get("normal", Vector3.UP), hit.get("collider"))
		return
	if is_inside_tree():
		global_position = to
	else:
		position = to
	_spin += delta * 9.0
	_orient()
	_trail(delta)
	if age >= MAX_LIFE_SEC:
		if replica:
			_safe_free()
		else:
			explode(global_position, Vector3.UP, null)


func _trail(delta: float) -> void:
	if _model == null:
		return
	_trail_accum += delta
	if _trail_accum < 0.045:
		return
	_trail_accum = 0.0
	var parent := FX.world_parent(self)
	FX.burst(parent, global_position, color, 3, 0.8, 0.35, 0.05)
	if randf() < 0.35:
		FX.smoke_puff(parent, global_position, Color(0.35, 0.33, 0.3, 0.5), 0.25, 0.6)


func _sweep(from: Vector3, to: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	# Perf: one reusable ray query per shell; the exclude list is only copied when a pass-through is needed.
	if _ray_q == null:
		_ray_q = PhysicsRayQueryParameters3D.new()
	var q := _ray_q
	q.from = from
	q.to = to
	q.collision_mask = HIT_MASK if not replica else L_WORLD
	q.collide_with_areas = not replica
	q.collide_with_bodies = true
	q.exclude = _exclude
	var excl: Array[RID] = []
	for _i in 6:
		var r: Dictionary = space.intersect_ray(q)
		if r.is_empty():
			return {}
		var col: Object = r.get("collider")
		var pass_through := false
		if col is Area3D:
			# Only weakpoint areas stop the shell; trigger volumes are passed through.
			if (col as Area3D).has_meta(&"is_weakpoint") and _area_weakpoint_live(col as Area3D):
				return r
			pass_through = true
		elif col is Node and _is_player_node(col as Node):
			pass_through = true
		if not pass_through:
			return r
		if excl.is_empty():
			excl = _exclude.duplicate()
		excl.append(r["rid"])
		q.exclude = excl
	return {}


static func _area_weakpoint_live(a: Area3D) -> bool:
	return a.monitorable and a.collision_layer != 0


static func _is_player_node(n: Node) -> bool:
	var cur: Node = n
	for _i in 4:
		if cur == null:
			return false
		if cur.is_in_group(&"player"):
			return true
		cur = cur.get_parent()
	return false


## Resolve a collider (body / weakpoint area / child shape owner) to a damageable enemy node.
static func resolve_target(col: Object) -> Node:
	if col == null or not (col is Node):
		return null
	var n: Node = col as Node
	if n.has_meta(&"damage_owner"):
		var o: Variant = n.get_meta(&"damage_owner")
		if o is Node and is_instance_valid(o):
			return o
	var cur: Node = n
	for _i in 5:
		if cur == null:
			return null
		if cur.is_in_group(&"player"):
			return null
		if cur.has_method(&"apply_damage") and (cur.is_in_group(&"enemies") or cur.is_in_group(&"enemy") or cur is CharacterBody3D or cur is RigidBody3D):
			return cur
		cur = cur.get_parent()
	return null


static func _is_hatch(target: Node, area: Area3D) -> bool:
	if target == null or area == null:
		return false
	if target.has_method(&"get_hatch_weakpoint"):
		return target.call(&"get_hatch_weakpoint") == area
	var sock := str(area.get_meta(&"socket_name", "")) + area.name
	return sock.to_lower().contains("hatch")


func explode(pos: Vector3, normal: Vector3, collider: Variant) -> Dictionary:
	if exploded:
		return result
	exploded = true
	var direct: Node = null
	var direct_hatch: bool = false
	var hits: Array = []
	var area: Area3D = collider as Area3D if collider is Area3D else null
	if collider != null and collider is Object:
		direct = resolve_target(collider)
		if direct != null and area != null and _is_hatch(direct, area):
			direct_hatch = true

	# 1) Direct hatch hit -> weakpoint damage (EnemyBase applies the hatch's 2.5x).
	if direct_hatch:
		var dealt := _deal(direct, damage, area.global_position, true, area)
		hits.append({"t": direct, "dmg": damage, "dealt": dealt, "hatch": true})

	# 2) AoE: flat damage within aoe_radius.
	var targets := _targets_in_radius(pos, aoe_radius)
	if direct != null and not direct_hatch and not targets.has(direct):
		targets.append(direct)
	for t: Node in targets:
		if t == null or not is_instance_valid(t):
			continue
		if direct_hatch and t == direct:
			continue
		var tp: Vector3 = (t as Node3D).global_position + Vector3(0, 1.0, 0) if t is Node3D else pos
		var dealt := _deal(t, damage, tp, false, null)
		hits.append({"t": t, "dmg": damage, "dealt": dealt, "hatch": false})
		if t is Node3D:
			var away: Vector3 = (t as Node3D).global_position - pos
			away.y = 0.0
			var push := away.normalized() * 3.5 + Vector3.UP * 1.5 if away.length() > 0.05 else Vector3.UP * 2.0
			_status(t, &"knockback", {"vec": push})

	# 3) Reveal robots within reveal_radius for reveal_sec.
	var revealed: Array = []
	var reveal_paths: Array = []
	for t: Node in _targets_in_radius(pos, reveal_radius):
		if t == null or not is_instance_valid(t):
			continue
		if ctx != null and _has(ctx, "reveal"):
			ctx.reveal(t, reveal_sec)
		else:
			t.set_meta(&"pve_revealed_until", Time.get_ticks_msec() + int(reveal_sec * 1000.0))
		revealed.append(t)
		if t.is_inside_tree():
			reveal_paths.append(str(t.get_path()))

	result = {"pos": pos, "hits": hits, "revealed": revealed, "direct_hatch": direct_hatch, "finale": finale}
	var payload := {
		"ev": "boom", "uid": uid, "behavior": String(BEHAVIOR), "weapon_id": String(weapon_id),
		"p": pos, "n": normal, "r": aoe_radius, "c": color.to_html(), "c2": color2.to_html(),
		"reveal": reveal_paths, "reveal_sec": reveal_sec, "hatch": direct_hatch, "peer": peer_id,
		"finale": finale,
	}
	if rig != null and is_instance_valid(rig) and rig.has_method(&"replicate_world"):
		rig.call(&"replicate_world", KIND, payload, BEHAVIOR)
	play_boom(self, payload)
	if _model != null:
		_model.visible = false
	var linger := 0.3
	# Both timers use the same clock (pausable, physics-stepped) so the linger free can never race ahead of the echo.
	if echo_mult > 0.0:
		linger = echo_delay + 0.3
		if is_inside_tree():
			# Bound method (not a lambda capturing self): the connection drops cleanly if the shell is freed first.
			get_tree().create_timer(echo_delay, false, true).timeout.connect(echo_blast.bind(pos, normal))
	if is_inside_tree():
		get_tree().create_timer(linger, false, true).timeout.connect(_safe_free)
	return result


## Grad perk World's LARGEST: the second blast at the same spot, `echo_mult` x damage in the same radius.
## No second reveal / hatch bonus. Public so tests can call it directly.
func echo_blast(pos: Vector3, normal: Vector3 = Vector3.UP) -> Dictionary:
	if not echo_result.is_empty():
		return echo_result
	var dmg := damage * echo_mult
	var hits: Array = []
	for t: Node in _targets_in_radius(pos, aoe_radius):
		if t == null or not is_instance_valid(t):
			continue
		var tp: Vector3 = (t as Node3D).global_position + Vector3(0, 1.0, 0) if t is Node3D else pos
		hits.append({"t": t, "dmg": dmg, "dealt": _deal(t, dmg, tp, false, null)})
	echo_result = {"pos": pos, "hits": hits, "dmg": dmg}
	var payload := {
		"ev": "boom", "uid": uid, "behavior": String(BEHAVIOR), "weapon_id": String(weapon_id),
		"p": pos, "n": normal, "r": aoe_radius, "c": color.to_html(), "c2": color2.to_html(),
		"reveal": [], "reveal_sec": 0.0, "hatch": false, "peer": peer_id, "echo": true,
	}
	if rig != null and is_instance_valid(rig) and rig.has_method(&"replicate_world"):
		rig.call(&"replicate_world", KIND, payload, BEHAVIOR)
	play_boom(self, payload)
	return echo_result


func _safe_free() -> void:
	if is_instance_valid(self) and not is_queued_for_deletion():
		queue_free()


func _deal(t: Node, amount: float, hit_pos: Vector3, weakpoint: bool, area: Area3D) -> float:
	if ctx != null and _has(ctx, "deal_damage"):
		var opts := {}
		if area != null:
			opts["wp_area"] = area
		var r: Variant = ctx.deal_damage(t, amount, dmg_type, hit_pos, weakpoint, opts)
		return float((r as Dictionary).get("dealt", 0.0)) if r is Dictionary else 0.0
	# Fallback (no WeaponContext): straight to the enemy, same signatures as EnemyBase.
	if weakpoint and area != null:
		if t.has_method(&"apply_weakpoint_damage"):
			return float(t.call(&"apply_weakpoint_damage", amount, area, hit_pos, owner_node, dmg_type))
		amount *= hatch_mult
	if t.has_method(&"apply_damage"):
		var v: Variant = t.call(&"apply_damage", amount, hit_pos, owner_node, dmg_type, false)
		return float(v) if (v is float or v is int) else amount
	return 0.0


func _status(t: Node, status: StringName, p: Dictionary) -> void:
	if ctx != null and _has(ctx, "apply_status"):
		ctx.apply_status(t, status, p)
	elif status == &"knockback" and t.has_method(&"apply_knockback"):
		t.call(&"apply_knockback", p.get("vec", Vector3.ZERO))


func _targets_in_radius(center: Vector3, radius: float) -> Array:
	if ctx != null and _has(ctx, "targets_in_radius"):
		var arr: Variant = ctx.targets_in_radius(center, radius, {})
		return Array(arr) if arr is Array else []
	return targets_in_radius_fallback(self, center, radius)


## Group scan used when there is no WeaponContext (and by tests). Distance to the robot's origin
## or its chest point, whichever is closer.
static func targets_in_radius_fallback(from: Node, center: Vector3, radius: float) -> Array:
	var out: Array = []
	if from == null or not from.is_inside_tree():
		return out
	var seen := {}
	var reach_sq := (radius + 1.0) * (radius + 1.0)
	for g: StringName in [&"enemies", &"enemy"]:
		for n: Node in from.get_tree().get_nodes_in_group(g):
			if not (n is Node3D) or seen.has(n.get_instance_id()):
				continue
			var p := (n as Node3D).global_position
			if p.distance_squared_to(center) > reach_sq:
				continue
			if n.has_method(&"is_alive") and not bool(n.call(&"is_alive")):
				continue
			if n.get(&"is_dead") == true:
				continue
			var d := minf(p.distance_to(center), (p + Vector3(0, 1.0, 0)).distance_to(center))
			if d <= radius:
				seen[n.get_instance_id()] = true
				out.append(n)
	return out


static func _has(o: Variant, m: String) -> bool:
	return o != null and o is Object and (o as Object).has_method(StringName(m))


# ---------------------------------------------------------------------------------------------------
# Explosion presentation (all peers). Called on the host directly and on clients from the replica path.
# "BOOM-BOOM": two drum hits 0.18 s apart, a gold shockwave ring + confetti, then a second, wider ring.
# ---------------------------------------------------------------------------------------------------
static func play_boom(from: Node, d: Dictionary) -> void:
	if from == null or not is_instance_valid(from) or not from.is_inside_tree():
		return
	var parent := FX.world_parent(from)
	var pos: Vector3 = d.get("p", Vector3.ZERO)
	var nrm: Vector3 = d.get("n", Vector3.UP)
	var radius: float = float(d.get("r", 5.0))
	var c := _col(d.get("c", ""), Color(1.0, 0.76, 0.18))
	var c2 := _col(d.get("c2", ""), Color(0.06, 0.05, 0.05))
	var flame := Color(1.0, 0.45, 0.12)
	_sfx(from, &"wpn_drum_boom", pos, {"volume_db": 2.0})
	FX.light_flash(parent, pos + nrm * 0.8, flame, 9.0, radius * 3.0, 0.22)
	FX.impact(parent, pos, nrm, flame, &"thermite", radius / 2.5)
	FX.burst(parent, pos + nrm * 0.3, flame, 26, 9.0, 0.55, 0.12)
	FX.ring(parent, pos + nrm * 0.15, radius, c, 0.45, 0.35)
	FX.confetti(parent, pos + nrm * 0.6, [c, Color(1.0, 0.9, 0.55), c2, Color(1, 1, 1)], 70)
	FX.smoke_puff(parent, pos + nrm * 0.8, Color(0.22, 0.2, 0.18, 0.75), radius * 0.55, 2.2)
	FX.decal_stick(parent, pos, nrm, &"scorch", 12.0)
	if bool(d.get("hatch", false)):
		FX.text_pop(parent, pos + Vector3(0, 2.2, 0), "HATCH! x2.5", c, 0.6, 1.2)
	if bool(d.get("finale", false)):
		FX.text_pop(parent, pos + Vector3(0, 3.0, 0), "ENCORE!", Color(1.0, 0.84, 0.0), 0.8, 1.4)
	if bool(d.get("echo", false)):
		FX.text_pop(parent, pos + Vector3(0, 2.6, 0), "BOOM!", Color(1.0, 0.9, 0.55), 0.6, 0.9)
	_local_trauma(from, pos, 0.55, radius * 4.0)
	var tree := from.get_tree()
	var reveal: Array = d.get("reveal", [])
	var rsec: float = float(d.get("reveal_sec", 4.0))
	for p: Variant in reveal:
		var tn := tree.root.get_node_or_null(NodePath(str(p))) as Node3D
		if tn != null:
			FX.reveal_marker(parent, tn, rsec, c)
	# Second hit of the BOOM-BOOM. Capture the parent by instance id (a captured freed Object logs an engine error).
	var t := tree.create_timer(0.18)
	var parent_id := parent.get_instance_id() if parent != null else 0
	t.timeout.connect(func() -> void:
		var par := instance_from_id(parent_id) as Node
		if par == null or not is_instance_valid(par) or not par.is_inside_tree():
			return
		_sfx(par, &"wpn_drum_boom", pos, {"pitch": 0.82, "volume_db": 0.0})
		FX.ring(par, pos + nrm * 0.2, radius * 1.35, Color(1.0, 0.88, 0.5), 0.5, 0.22)
		FX.light_flash(par, pos + nrm, c, 5.0, radius * 2.0, 0.15)
		_local_trauma(par, pos, 0.3, radius * 3.0)
	)


static func _sfx(from: Node, id: StringName, pos: Variant = null, opts: Dictionary = {}) -> void:
	if from == null or not is_instance_valid(from) or not from.is_inside_tree():
		return
	var ad := from.get_tree().root.get_node_or_null(^"AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", id, pos, opts)


static func _local_trauma(from: Node, pos: Vector3, amount: float, max_dist: float) -> void:
	if from == null or not from.is_inside_tree():
		return
	var vp := from.get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null or not cam.has_method(&"add_trauma"):
		return
	var d := cam.global_position.distance_to(pos)
	if d >= max_dist:
		return
	cam.call(&"add_trauma", amount * (1.0 - d / max_dist))
