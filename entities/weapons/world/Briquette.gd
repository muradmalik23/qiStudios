extends Node3D
## Briquette.gd: a burning charcoal briquette dropped by the Tailgate Grill Flamethrower. Owner: weapons worker D.
## Host: deals dps (25) thermite to every robot within radius (~1.2 m) for life_sec (4 s), in 0.25 s ticks
## (16 ticks x 6.25 = exactly 100 per robot), via ctx.deal_damage (so EventBus.damage_dealt fires).
## Clients: a cosmetic replica (replica = true) spawned by stream.gd replicate(); it only glows and ages out.
## Visuals: WorldModels.build_briquette() lumps + flickering ember light + rising sparks + little flame licks.

const WORLD_MODELS_PATH := "res://entities/weapons/viewmodels/WorldModels.gd"
const TICK_SEC: float = 0.25

var rig: Node = null
var ctx = null
var replica: bool = false
var uid: int = 0
var owner_peer: int = 1
var weapon_id: StringName = &"tailgate_grill"
var spawn_pos: Vector3 = Vector3.INF
var dps: float = 25.0
var life_sec: float = 4.0
var radius: float = 1.2
var brat_damage: float = 0.0   # grad perk "Brat-Wurst Case": kill burst damage (0 = perk off)
var brat_radius: float = 3.0

var age: float = 0.0
var ticks_done: int = 0
var damage_done: float = 0.0
var _vis: Node3D = null
var _light: OmniLight3D = null
var _models: Array = []
var _dying: bool = false
var _wm: Script = null


func _ready() -> void:
	add_to_group(&"weapon_briquettes")
	if spawn_pos.is_finite():
		global_position = spawn_pos
	if not replica:
		if name.begins_with("@") or name == "Briquette" or name == "":
			name = "briquette_%d" % uid
		_replicate({"op": "spawn", "uid": uid, "spawn_pos": global_position, "life_sec": life_sec, "radius": radius})
	if DisplayServer.get_name() != "headless":
		_build_visuals()


func _physics_process(delta: float) -> void:
	step(delta)


## Deterministic step (tests call this directly).
func step(delta: float) -> void:
	if _dying:
		return
	age += maxf(delta, 0.0)
	if not replica:
		var due: int = mini(int(floor(age / TICK_SEC + 0.0001)), int(round(life_sec / TICK_SEC)))
		while ticks_done < due:
			ticks_done += 1
			_burn_tick()
	_animate(delta)
	if age >= life_sec - 0.0001:
		_expire()


func _burn_tick() -> void:
	if ctx == null:
		return
	var amount: float = dps * TICK_SEC
	var center: Vector3 = global_position
	var targets: Array = []
	if ctx.has_method(&"targets_in_radius"):
		targets = ctx.targets_in_radius(center, radius + 0.6, {})
	for t in targets:
		if t == null or not is_instance_valid(t) or not (t is Node3D):
			continue
		if "is_dead" in t and bool(t.get("is_dead")):
			continue
		# Measure on the ground plane to the robot's feet/centre: a briquette cooks what stands on it.
		var tp: Vector3 = (t as Node3D).global_position
		var flat := Vector2(tp.x - center.x, tp.z - center.z).length()
		if flat > radius or absf(tp.y - center.y) > 2.5:
			continue
		var res: Variant = ctx.deal_damage(t, amount, &"thermite", center + Vector3.UP * 0.3, false, {"dot": true, "source_kind": &"briquette"})
		if res is Dictionary:
			damage_done += float((res as Dictionary).get("dealt", amount))
			if brat_damage > 0.0 and bool((res as Dictionary).get("killed", false)):
				var S: Script = load("res://entities/weapons/behaviors/stream.gd") as Script
				S.call(&"brat_burst", ctx, tp + Vector3.UP * 0.8, brat_damage, brat_radius, t)
				if rig != null and is_instance_valid(rig) and rig.has_method(&"replicate_world_state"):
					rig.call(&"replicate_world_state", &"briquette", uid, {"op": "state", "uid": uid, "brat": tp + Vector3.UP * 0.8, "behavior": &"stream"}, &"stream")
				_brat_fx(tp + Vector3.UP * 0.8)


func apply_state(data: Dictionary) -> void:
	var b: Variant = data.get("brat", null)
	if b is Vector3:
		_brat_fx(b)


func _brat_fx(pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var FXS: Script = load("res://entities/weapons/fx/WeaponFX.gd") as Script
	var parent: Node = FXS.call(&"world_parent", self)
	FXS.call(&"burst", parent, pos, Color(1.0, 0.5, 0.1), 28, 7.0, 0.6, 0.07)
	FXS.call(&"ring", parent, pos, brat_radius, Color(1.0, 0.45, 0.1), 0.45, 0.2)
	FXS.call(&"text_pop", parent, pos + Vector3.UP * 0.6, "WELL DONE!", Color(1.0, 0.6, 0.2), 0.45, 1.0)


func _expire() -> void:
	if _dying:
		return
	_dying = true
	if not replica:
		_replicate({"op": "despawn", "uid": uid})
	queue_free()


func despawn_fade() -> void:
	_dying = true
	queue_free()


## Hook for the Leaf-Blower Groundskeeper ("blows away briquettes"): host extinguishes it.
func extinguish() -> void:
	_expire()


func _replicate(data: Dictionary) -> void:
	if rig != null and is_instance_valid(rig) and rig.has_method(&"replicate_world"):
		rig.call(&"replicate_world", &"briquette", data, &"stream")


# ------------------------------------------------------------------ visuals

func _build_visuals() -> void:
	_vis = Node3D.new()
	_vis.name = "Vis"
	add_child(_vis)
	var wm: Script = load(WORLD_MODELS_PATH) as Script if ResourceLoader.exists(WORLD_MODELS_PATH) else null
	_wm = wm
	var rng := RandomNumberGenerator.new()
	rng.seed = uid * 7919 + 13
	for i in range(3):
		var m: Node3D = null
		if wm != null and wm.has_method(&"build_briquette"):
			m = wm.call(&"build_briquette", false)
		if m == null:
			m = _fallback_lump()
		var a: float = TAU * float(i) / 3.0 + rng.randf_range(-0.4, 0.4)
		m.position = Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.07, 0.16) + Vector3.UP * 0.02
		m.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0, TAU), rng.randf_range(-0.4, 0.4))
		m.scale = Vector3.ONE * rng.randf_range(1.3, 1.8)
		_vis.add_child(m)
		_models.append(m)
	if wm != null and wm.has_method(&"stamp_world"):
		wm.call(&"stamp_world", _vis)
	# Heat glow pool on the ground.
	var pool := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(radius * 1.6, radius * 1.6)
	qm.orientation = PlaneMesh.FACE_Y
	pool.mesh = qm
	pool.position = Vector3.UP * 0.015
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.albedo_texture = _radial_tex(Color(1.0, 0.42, 0.08, 0.55), Color(1.0, 0.2, 0.0, 0.0))
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	pool.material_override = pm
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.name = "HeatPool"
	_vis.add_child(pool)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.45, 0.12)
	_light.light_energy = 1.6
	_light.omni_range = 3.2
	_light.position = Vector3.UP * 0.35
	_light.shadow_enabled = false
	_vis.add_child(_light)
	_vis.add_child(_make_particles(true))
	_vis.add_child(_make_particles(false))


func _fallback_lump() -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.05, 0.09)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.06, 0.055, 0.05)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.38, 0.06)
	m.emission_energy_multiplier = 1.5
	mi.material_override = m
	mi.name = "Glow"
	root.add_child(mi)
	return root


static func _radial_tex(inner: Color, outer: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


func _make_particles(sparks: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Sparks" if sparks else "Flames"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.035, 0.035) if sparks else Vector2(0.22, 0.32)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _radial_tex(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	qm.material = m
	p.mesh = qm
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.16
	p.direction = Vector3.UP
	p.gravity = Vector3(0, 0.6, 0) if sparks else Vector3(0, 1.2, 0)
	var grad := Gradient.new()
	if sparks:
		p.amount = 14
		p.lifetime = 1.1
		p.spread = 35.0
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 1.6
		grad.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
		grad.set_color(1, Color(1.0, 0.25, 0.0, 0.0))
	else:
		p.amount = 10
		p.lifetime = 0.45
		p.spread = 12.0
		p.initial_velocity_min = 0.2
		p.initial_velocity_max = 0.5
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.2
		grad.set_color(0, Color(1.0, 0.62, 0.15, 0.9))
		grad.set_color(1, Color(0.9, 0.12, 0.0, 0.0))
	p.color_ramp = grad
	return p


func _animate(delta: float) -> void:
	if _vis == null:
		return
	var left: float = clampf((life_sec - age) / 1.0, 0.0, 1.0)   # last second: burn out
	if _light != null:
		_light.light_energy = (1.3 + 0.5 * sin(age * 23.0) + 0.3 * sin(age * 41.0)) * left
	if _wm != null and _wm.has_method(&"animate_prop"):
		for m in _models:
			_wm.call(&"animate_prop", m, age, delta)
	var flames: CPUParticles3D = _vis.get_node_or_null(^"Flames") as CPUParticles3D
	if flames != null:
		flames.emitting = left > 0.35
	var pool: MeshInstance3D = _vis.get_node_or_null(^"HeatPool") as MeshInstance3D
	if pool != null and pool.material_override is StandardMaterial3D:
		(pool.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, left)
