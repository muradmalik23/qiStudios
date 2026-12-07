extends Node3D
## CookoutSmoke.gd: the "cookout" smoke cloud from the Tailgate Grill Flamethrower. Owner: weapons worker D.
## Host: every 0.25 s, players (allies, shooter included) inside `radius` (3.5 m) regen heal_per_sec (3 HP/s) via
## ctx.heal_player (fallback player.heal). Non-stacking: a player is "claimed" by one cloud at a time.
## The grill refreshes the nearest cloud while it keeps cooking (refresh()); it lingers life_sec (5 s) after.
## Clients: cosmetic replica (replica = true) via stream.gd replicate(); host pushes position/life with
## rig.replicate_world_state at most every 0.25 s when refreshed.

const TICK_SEC: float = 0.25

var rig: Node = null
var ctx = null
var replica: bool = false
var uid: int = 0
var owner_peer: int = 1
var spawn_pos: Vector3 = Vector3.INF
var radius: float = 3.5
var life_sec: float = 5.0
var heal_per_sec: float = 3.0

var age: float = 0.0
var left: float = 5.0
var healed_total: float = 0.0
var _acc: float = 0.0
var _dying: bool = false
var _vis: Node3D = null
var _puffs: CPUParticles3D = null
var _wisps: CPUParticles3D = null
var _target_pos: Vector3 = Vector3.INF
var _state_sent_at: float = -10.0


func _ready() -> void:
	add_to_group(&"cookout_smoke")
	if spawn_pos.is_finite():
		global_position = spawn_pos
	left = life_sec
	if not replica:
		if name.begins_with("@") or name == "CookoutSmoke" or name == "":
			name = "cookout_smoke_%d" % uid
		_replicate_fx({"op": "spawn", "uid": uid, "spawn_pos": global_position, "life_sec": life_sec, "radius": radius})
	if DisplayServer.get_name() != "headless":
		_build_visuals()


func _physics_process(delta: float) -> void:
	step(delta)


func _exit_tree() -> void:
	_release_claims()


## Deterministic step (tests call this directly).
func step(delta: float) -> void:
	if _dying:
		return
	delta = maxf(delta, 0.0)
	age += delta
	left -= delta
	if _target_pos.is_finite():
		global_position = global_position.lerp(_target_pos, clampf(delta * 2.0, 0.0, 1.0))
	if not replica:
		_acc += delta
		while _acc >= TICK_SEC - 0.00001:
			_acc -= TICK_SEC
			_heal_tick()
	_animate()
	if left <= 0.0:
		_expire()


func refresh(sec: float, new_pos: Vector3 = Vector3.INF) -> void:
	left = maxf(left, sec)
	life_sec = maxf(life_sec, sec)
	if new_pos.is_finite():
		_target_pos = new_pos
	if not replica:
		var now: float = Time.get_ticks_msec() / 1000.0
		if now - _state_sent_at >= 0.25:
			_state_sent_at = now
			if rig != null and is_instance_valid(rig) and rig.has_method(&"replicate_world_state"):
				rig.call(&"replicate_world_state", &"cookout_smoke", uid,
					{"op": "state", "uid": uid, "pos": _target_pos if _target_pos.is_finite() else global_position, "left": left}, &"stream")


func apply_state(data: Dictionary) -> void:
	var p: Variant = data.get("pos", null)
	if p is Vector3:
		_target_pos = p
	left = maxf(left, float(data.get("left", left)))


func covers(player: Node) -> bool:
	if _dying or not is_inside_tree() or not (player is Node3D) or not is_instance_valid(player):
		return false
	var pp: Vector3 = (player as Node3D).global_position
	var flat := Vector2(pp.x - global_position.x, pp.z - global_position.z).length()
	return flat <= radius and absf(pp.y - global_position.y) <= 3.0


func _players() -> Array:
	var out: Array = []
	if ctx != null and ctx.has_method(&"players_in_radius"):
		for p in ctx.players_in_radius(global_position, radius + 1.0):
			out.append(p)
	elif is_inside_tree():
		for p in get_tree().get_nodes_in_group(&"player"):
			out.append(p)
	return out


func _is_alive_player(p: Node) -> bool:
	if p.has_method(&"is_alive"):
		return bool(p.call(&"is_alive"))
	return true


func _heal_tick() -> void:
	var amount: float = heal_per_sec * TICK_SEC
	if amount <= 0.0:
		return
	var my_id: int = get_instance_id()
	for p in _players():
		if p == null or not is_instance_valid(p):
			continue
		if not covers(p):
			if int(p.get_meta(&"pve_cookout_claim", 0)) == my_id:
				p.remove_meta(&"pve_cookout_claim")
			continue
		if not _is_alive_player(p):
			continue
		var claim: int = int(p.get_meta(&"pve_cookout_claim", 0))
		if claim != 0 and claim != my_id:
			var other: Object = instance_from_id(claim)
			if other != null and is_instance_valid(other) and other.has_method(&"covers") and other.call(&"covers", p):
				continue   # already healing in another cloud: no stacking
		p.set_meta(&"pve_cookout_claim", my_id)
		var before: float = float(p.get("hp")) if ("hp" in p) else 0.0
		if ctx != null and ctx.has_method(&"heal_player"):
			ctx.heal_player(p, amount)
		elif p.has_method(&"heal"):
			p.call(&"heal", amount)
		var after: float = float(p.get("hp")) if ("hp" in p) else before + amount
		healed_total += maxf(0.0, after - before)


func _release_claims() -> void:
	if not is_inside_tree():
		return
	var my_id: int = get_instance_id()
	for p in get_tree().get_nodes_in_group(&"player"):
		if is_instance_valid(p) and int(p.get_meta(&"pve_cookout_claim", 0)) == my_id:
			p.remove_meta(&"pve_cookout_claim")


func _expire() -> void:
	if _dying:
		return
	_dying = true
	_release_claims()
	if not replica:
		_replicate_fx({"op": "despawn", "uid": uid})
	despawn_fade()


func despawn_fade() -> void:
	_dying = true
	if _puffs == null or not is_inside_tree():
		queue_free()
		return
	_puffs.emitting = false
	if _wisps != null:
		_wisps.emitting = false
	get_tree().create_timer(2.6).timeout.connect(queue_free)


func _replicate_fx(data: Dictionary) -> void:
	if rig != null and is_instance_valid(rig) and rig.has_method(&"replicate_world"):
		rig.call(&"replicate_world", &"cookout_smoke", data, &"stream")


# ------------------------------------------------------------------ visuals

static func _soft_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


func _smoke_particles(n: String, amount: int, size: float, life: float, col0: Color, col1: Color, vel: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = n
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_tex()
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.6
	qm.material = m
	p.mesh = qm
	p.amount = amount
	p.lifetime = life
	p.preprocess = life * 0.5
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius * 0.7
	p.direction = Vector3.UP
	p.spread = 25.0
	p.gravity = Vector3(0.25, 0.35, 0.1)   # gentle drift: the West Lafayette breeze
	p.initial_velocity_min = vel * 0.5
	p.initial_velocity_max = vel
	p.angular_velocity_min = -25.0
	p.angular_velocity_max = 25.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.5))
	sc.add_point(Vector2(1.0, 1.4))
	p.scale_amount_curve = sc
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	grad.colors = PackedColorArray([Color(col0, 0.0), col0, Color(col1, 0.0)])
	p.color_ramp = grad
	return p


func _build_visuals() -> void:
	_vis = Node3D.new()
	_vis.name = "Vis"
	add_child(_vis)
	# Warm, hazy BBQ smoke: brown-grey body with a faint golden underglow from the coals.
	_puffs = _smoke_particles("Puffs", 26, 1.9, 3.2, Color(0.46, 0.41, 0.37, 0.55), Color(0.62, 0.6, 0.58, 0.0), 0.5)
	_puffs.position = Vector3.UP * 0.5
	_vis.add_child(_puffs)
	_wisps = _smoke_particles("Wisps", 14, 0.9, 2.2, Color(0.8, 0.62, 0.4, 0.4), Color(0.7, 0.7, 0.7, 0.0), 0.9)
	_wisps.position = Vector3.UP * 0.25
	_vis.add_child(_wisps)
	var l := OmniLight3D.new()
	l.name = "Glow"
	l.light_color = Color(1.0, 0.55, 0.25)
	l.light_energy = 0.5
	l.omni_range = radius * 1.2
	l.position = Vector3.UP * 0.6
	_vis.add_child(l)


func _animate() -> void:
	if _vis == null:
		return
	var g: OmniLight3D = _vis.get_node_or_null(^"Glow") as OmniLight3D
	if g != null:
		g.light_energy = 0.45 * clampf(left, 0.0, 1.0) * (0.85 + 0.15 * sin(age * 9.0))
