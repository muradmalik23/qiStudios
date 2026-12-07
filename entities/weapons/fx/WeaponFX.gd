extends RefCounted
## WeaponFX: static, headless-safe, self-cleaning world VFX library for weapons (owner: worker G).
## Signatures of the lead's stub are frozen; extra helpers are appended at the bottom.
## Usage: const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
##
## Design rules
## - Every function returns the created root Node3D, or null when the parent is null / not in the tree,
##   the inputs are degenerate, a cap is hit (lights) or FX are disabled via set_enabled(false).
## - Every root is an FxNode (FxNode.gd): it animates its children and queue_free()s itself after `life`.
##   Global caps: 260 transient FX (oldest evicted), 48 decals (oldest evicted), 14 flash lights (skipped).
## - World FX roots are top_level (stay where they were spawned, even under moving parents), render on
##   layer 1, cast no shadows, and use a handful of SHARED cached ShaderMaterials (colours / fades are
##   per-instance shader uniforms, so no material is ever created per shot or per frame).
## - HEADLESS POLICY: we still create the same (cheap) nodes headless. The dummy renderer makes them
##   cost only node overhead, the caps bound it, and tests can prove nodes self-free. A dedicated
##   server that wants zero FX calls WeaponFX.set_enabled(false).

const FxNode := preload("res://entities/weapons/fx/FxNode.gd")
const SquirrelFollowers := preload("res://entities/weapons/fx/SquirrelFollowers.gd")
const SHADER_DIR := "res://entities/weapons/fx/shaders/"
const DEFS_DIR := "res://data/weapons/defs/"
const WORLD_LAYER: int = 1
const VIEWMODEL_LAYER: int = 1 << 19

const COL_GOLD := Color(1.0, 0.76, 0.18)
const COL_BLACK := Color(0.05, 0.05, 0.06)

static var _enabled: bool = true
static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}
static var _ramps: Dictionary = {}
static var _defs: Dictionary = {}
static var _font: Font = null
static var _rng: RandomNumberGenerator = null


static func world_parent(from_node: Node) -> Node:
	if from_node == null or not is_instance_valid(from_node) or not from_node.is_inside_tree():
		return null
	var tree: SceneTree = from_node.get_tree()
	var scene: Node = tree.current_scene if tree.current_scene != null else tree.root
	var holder: Node = scene.get_node_or_null(^"WeaponFX")
	if holder == null:
		holder = Node3D.new()
		holder.name = "WeaponFX"
		scene.add_child(holder)
	return holder


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


# =================================================================================================
# Lines
# =================================================================================================
## Fast streak: a bright bolt runs from `from` to `to` during the first ~60 % of life and leaves a
## faint, quickly fading trail of the whole path. width = world half-width of the hot core (m).
static func tracer(parent: Node, from: Vector3, to: Vector3, color: Color, width: float = 0.02, life: float = 0.08) -> Node3D:
	if not _ok(parent):
		return null
	var length: float = from.distance_to(to)
	if length < 0.02 or not _finite(from) or not _finite(to):
		return null
	life = maxf(life, 0.03)
	var fx: FxNode = _fx(life)
	fx.transform = Transform3D(_basis_z(to - from), from)
	var mi: MeshInstance3D = _mi(fx, _beam_mesh(), _mat(&"beam"), length + 2.0)
	var seg: float = clampf(7.0 / length, 0.18, 1.0)
	_sp(mi, {"tint": color, "width": maxf(width, 0.004) * 1.8, "intensity": 3.2, "taper": 0.35, "core": 0.3,
		"seg_len": seg, "trail": 0.0, "min_ang": 0.0019, "head": 0.0})
	fx.add_param(mi, &"head", 0.0, 1.0 + seg, 0.0, 0.7, 0.6)
	fx.add_param(mi, &"trail", 0.22, 0.0, 0.0, 1.0, 1.6)
	fx.add_param(mi, &"fade", 1.0, 0.0, 0.45, 1.0)
	# Hot travelling tip.
	var tip: MeshInstance3D = _mi(fx, _quad_mesh(), _mat(&"glow"), 1.0)
	tip.scale = Vector3.ONE * maxf(width * 9.0, 0.12) * clampf(length / 12.0, 1.0, 2.5)
	_sp(tip, {"tint": color, "intensity": 2.0, "shape": 0.0})
	fx.add_track(tip, &"position", Vector3.ZERO, Vector3(0, 0, 1), 0.0, 0.7, 0.6)
	fx.add_param(tip, &"fade", 1.0, 0.0, 0.5, 0.75)
	_parent(parent, fx)
	return fx


## Jagged animated lightning (regenerated every ~35 ms) with a white core, coloured halo, 1-2 forks
## and a contact flare at `to`. Tesla calls this every tick; overlapping arcs read as a live beam.
static func beam_arc(parent: Node, from: Vector3, to: Vector3, color: Color, jag: float = 0.25, life: float = 0.1, width: float = 0.03) -> Node3D:
	if not _ok(parent):
		return null
	var length: float = from.distance_to(to)
	if length < 0.02 or not _finite(from) or not _finite(to):
		return null
	life = maxf(life, 0.03)
	var fx: FxNode = _fx(life)
	fx.transform = Transform3D(Basis.IDENTITY, from)
	_add_arc(fx, Vector3.ZERO, to - from, color, jag, maxf(width, 0.005), 2 if length > 1.5 else 0, length)
	var flare: MeshInstance3D = _mi(fx, _quad_mesh(), _mat(&"glow"), 1.0)
	flare.position = to - from
	flare.scale = Vector3.ONE * clampf(width * 14.0, 0.25, 0.8)
	_sp(flare, {"tint": color, "intensity": 2.2, "shape": 1.0, "spin": _r().randf() * TAU})
	fx.add_param(flare, &"fade", 1.0, 0.0, 0.3, 1.0)
	_parent(parent, fx)
	return fx


# =================================================================================================
# Impacts, rings, bursts
# =================================================================================================
## kind: spark (kinetic copper sparks) | plasma (gold splash) | cryo (ice shards + frost fog) |
## emp (blue crackle) | thermite (embers + smoke) | rail (white ion flash) | dust (sonic / blunt).
static func impact(parent: Node, pos: Vector3, normal: Vector3, color: Color, kind: StringName = &"spark", scale: float = 1.0) -> Node3D:
	if not _ok(parent) or not _finite(pos):
		return null
	var n: Vector3 = normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	scale = clampf(scale, 0.1, 6.0)
	var fx: FxNode = _fx(1.0)
	fx.transform = Transform3D(_basis_y(n), pos + n * 0.02)
	var life: float = 0.4
	match kind:
		&"plasma":
			life = 0.6
			_flash_sprite(fx, color, 0.9 * scale, 0.0, 0.0, 0.3, 2.6)
			_flash_sprite(fx, color, 0.55 * scale, 1.0, 0.0, 0.16, 2.0)
			_ring_child(fx, color, 0.75 * scale, 0.0, 0.5, 0.18, 2.2)
			_glow_particles(fx, color, int(10 * scale), 2.0, 5.5, 0.45, 0.05 * scale, 0.11 * scale, Vector3(0, -7, 0), 65.0, 0.0)
			_spark_particles(fx, color, int(6 * scale), 3.0, 8.0, 0.25, 0.10 * scale, 0.18 * scale, 70.0)
		&"cryo":
			life = 0.9
			_flash_sprite(fx, color, 0.6 * scale, 1.0, 0.0, 0.12, 2.2)
			_ring_child(fx, color.lerp(Color.WHITE, 0.4), 0.6 * scale, 0.0, 0.6, 0.12, 1.6, 10.0)
			_shard_particles(fx, color, int(9 * scale), 0.7 * scale)
			_smoke_child(fx, color.lerp(Color(0.92, 0.97, 1.0), 0.75), 0.45 * scale, 0.9, Vector3(0, 0.15, 0), 0.55, 0.15)
		&"emp", &"tesla":
			life = 0.45
			_flash_sprite(fx, color, 0.7 * scale, 1.0, 0.0, 0.12, 2.4)
			_ring_child(fx, color, 0.8 * scale, 0.0, 0.45, 0.14, 2.4, 12.0)
			var rng: RandomNumberGenerator = _r()
			for i: int in range(3):
				var d: Vector3 = Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 1.0), rng.randf_range(-1, 1)).normalized()
				var arc_root: Node3D = _child_group(fx, 0.25 + 0.1 * float(i), 0.0, 1.0)
				_add_arc(arc_root, Vector3.ZERO, d * rng.randf_range(0.35, 0.7) * scale, color, 0.45, 0.012 * scale, 0, 1.0)
			_spark_particles(fx, color, int(8 * scale), 2.0, 6.0, 0.25, 0.08 * scale, 0.14 * scale, 85.0)
		&"thermite", &"fire":
			life = 1.4
			_flash_sprite(fx, color, 0.8 * scale, 2.0, 0.0, 0.22, 2.4)
			_ember_particles(fx, color, int(16 * scale), scale)
			_smoke_child(fx, Color(0.16, 0.14, 0.13), 0.55 * scale, 1.4, Vector3(0, 0.9 * scale, 0), 0.6, 0.0)
		&"rail":
			life = 0.7
			_flash_sprite(fx, color.lerp(Color.WHITE, 0.5), 1.1 * scale, 1.0, 0.0, 0.18, 3.0)
			_flash_sprite(fx, color, 0.7 * scale, 0.0, 0.0, 0.35, 2.0)
			_ring_child(fx, color, 1.0 * scale, 0.0, 0.5, 0.1, 2.6)
			_spark_particles(fx, color.lerp(Color.WHITE, 0.3), int(22 * scale), 6.0, 16.0, 0.35, 0.18 * scale, 0.35 * scale, 75.0)
		&"dust", &"sonic", &"blunt":
			life = 1.0
			_flash_sprite(fx, color, 0.45 * scale, 0.0, 0.0, 0.1, 1.4)
			_smoke_child(fx, Color(0.55, 0.5, 0.42), 0.6 * scale, 1.0, Vector3(0, 0.3, 0), 0.6, 0.0)
			_spark_particles(fx, Color(1.0, 0.8, 0.5), int(6 * scale), 2.0, 6.0, 0.25, 0.07 * scale, 0.12 * scale, 80.0)
		_:  # spark / kinetic
			life = 0.6
			_flash_sprite(fx, color, 0.5 * scale, 1.0, 0.0, 0.07, 2.6)
			_flash_sprite(fx, color, 0.3 * scale, 0.0, 0.0, 0.14, 2.0)
			_spark_particles(fx, color, int(14 * scale), 4.0, 11.0, 0.32, 0.12 * scale, 0.26 * scale, 68.0)
			_smoke_child(fx, Color(0.42, 0.40, 0.38), 0.28 * scale, 0.6, Vector3(0, 0.25, 0), 0.4, 0.0)
	fx.life = life
	_light_child(fx, color, 2.2 * clampf(scale, 0.5, 2.5), 3.5 * clampf(scale, 0.5, 3.0), 0.1)
	_parent(parent, fx)
	return fx


## Horizontal expanding shockwave ring centred on pos (sledge slam dust ring, drum boom, EMP strobe).
static func ring(parent: Node, pos: Vector3, radius: float, color: Color, life: float = 0.5, thickness: float = 0.2) -> Node3D:
	if not _ok(parent) or not _finite(pos) or radius <= 0.0:
		return null
	life = maxf(life, 0.05)
	var fx: FxNode = _fx(life)
	fx.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.06, 0))
	_ring_child(fx, color, radius, 0.0, 1.0, clampf(thickness / maxf(radius, 0.01), 0.02, 0.45), 2.4)
	_parent(parent, fx)
	return fx


## Radial one-shot of glowing motes.
static func burst(parent: Node, pos: Vector3, color: Color, count: int = 12, speed: float = 6.0, life: float = 0.5, size: float = 0.06) -> Node3D:
	if not _ok(parent) or not _finite(pos) or count <= 0:
		return null
	life = maxf(life, 0.05)
	var fx: FxNode = _fx(life + 0.05)
	fx.transform = Transform3D(Basis.IDENTITY, pos)
	_flash_sprite(fx, color, size * 9.0, 0.0, 0.0, minf(0.12, life * 0.5), 2.0)
	var p: CPUParticles3D = _glow_particles(fx, color, count, speed * 0.45, speed, life, size * 0.8, size * 1.4, Vector3(0, -4, 0), 180.0, 0.0)
	if p != null:
		p.direction = Vector3.UP
	_parent(parent, fx)
	return fx


## Third-person / remote muzzle flash along dir (fins + star flare + short light).
static func muzzle_world(parent: Node, pos: Vector3, dir: Vector3, color: Color, scale: float = 1.0) -> Node3D:
	if not _ok(parent) or not _finite(pos):
		return null
	var d: Vector3 = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var rng: RandomNumberGenerator = _r()
	scale = clampf(scale, 0.1, 5.0)
	var fx: FxNode = _fx(0.07)
	fx.transform = Transform3D(_basis_z(-d).orthonormalized(), pos)
	var fl: MeshInstance3D = _mi(fx, _flash_mesh(), _mat(&"add"), 0.5)
	fl.rotation.z = rng.randf() * TAU
	var s: float = scale * rng.randf_range(0.9, 1.2) * 1.6
	fl.scale = Vector3(s, s, s * rng.randf_range(0.9, 1.4))
	_sp(fl, {"tint": color, "intensity": 2.6})
	fx.add_param(fl, &"fade", 1.0, 0.0, 0.2, 1.0)
	fx.add_track(fl, &"scale", fl.scale * 0.7, fl.scale * 1.15, 0.0, 0.4, 0.5)
	_flash_sprite(fx, color, 0.55 * scale, 1.0, -0.06 * scale, 1.0, 2.0)
	_light_child(fx, color, 2.5 * scale, 4.0 * scale, 1.0)
	_parent(parent, fx)
	return fx


## Sonic-cannon pressure wave: refractive translucent cone with travelling wavefronts and a front ring.
static func cone_ripple(parent: Node, origin: Vector3, dir: Vector3, range_m: float, half_angle_deg: float, color: Color, life: float = 0.35) -> Node3D:
	if not _ok(parent) or not _finite(origin) or range_m <= 0.05:
		return null
	var d: Vector3 = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	life = maxf(life, 0.08)
	var rad: float = tan(deg_to_rad(clampf(half_angle_deg, 1.0, 80.0))) * range_m
	var fx: FxNode = _fx(life)
	var b: Basis = _basis_z(-d).orthonormalized()
	fx.transform = Transform3D(Basis(b.x * rad, b.y * rad, b.z * range_m), origin)
	var cone: MeshInstance3D = _mi(fx, _cone_mesh(), _mat(&"ripple"), range_m + rad)
	_sp(cone, {"tint": color, "front": 0.0, "front_w": 0.09, "strength": 0.04, "glow": 0.55})
	fx.add_param(cone, &"front", 0.02, 1.15, 0.0, 1.0, 0.55)
	fx.add_param(cone, &"fade", 1.0, 0.0, 0.55, 1.0)
	# Wavefront disc travelling with the front.
	var pivot := Node3D.new()
	fx.add_child(pivot)
	var disc: MeshInstance3D = _mi(pivot, _plane_mesh(), _mat(&"ring"), 2.0)
	disc.rotation.x = PI * 0.5
	_sp(disc, {"tint": color, "intensity": 0.55, "radius_frac": 0.9, "band": 0.06, "fill": 0.0})
	fx.add_track(pivot, &"position", Vector3(0, 0, -0.03), Vector3(0, 0, -1.0), 0.0, 0.85, 0.55)
	fx.add_track(pivot, &"scale", Vector3.ONE * 0.03, Vector3.ONE, 0.0, 0.85, 0.55)
	fx.add_param(disc, &"fade", 1.0, 0.0, 0.25, 0.8)
	# Two trailing concentric rings lagging behind the wavefront.
	for k: int in range(2):
		var lag: float = 0.14 * float(k + 1)
		var pv := Node3D.new()
		fx.add_child(pv)
		var rd: MeshInstance3D = _mi(pv, _plane_mesh(), _mat(&"ring"), 2.0)
		rd.rotation.x = PI * 0.5
		_sp(rd, {"tint": color, "intensity": 0.4 - 0.12 * k, "radius_frac": 0.9, "band": 0.045, "fill": 0.0, "fade": 0.0})
		pv.scale = Vector3.ONE * 0.03
		fx.add_track(pv, &"position", Vector3(0, 0, -0.03), Vector3(0, 0, -0.85 + 0.15 * k), lag, minf(lag + 0.8, 1.0), 0.55)
		fx.add_track(pv, &"scale", Vector3.ONE * 0.03, Vector3.ONE * (0.85 - 0.15 * k), lag, minf(lag + 0.8, 1.0), 0.55)
		fx.add_param(rd, &"fade", 0.0, 1.0, lag, lag + 0.05)
		fx.add_param(rd, &"fade", 1.0, 0.0, lag + 0.25, 1.0)
	_parent(parent, fx)
	_cone_ground_kick(parent, origin, d, range_m, half_angle_deg, color)
	var puff: FxNode = _fx(0.25)
	puff.transform = Transform3D(Basis.IDENTITY, origin + d * 0.4)
	_flash_sprite(puff, color, 0.6, 0.0, 0.0, 1.0, 0.8)
	_parent(parent, puff)
	return fx


## One short flame burst along dir (call at the stream tick rate; overlapping bursts form the jet).
static func flame_jet(parent: Node, from: Vector3, dir: Vector3, length: float, color: Color, life: float = 0.12) -> Node3D:
	if not _ok(parent) or not _finite(from) or length <= 0.05:
		return null
	var d: Vector3 = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var rng: RandomNumberGenerator = _r()
	var plife: float = 0.36
	var emit: float = clampf(life, 0.03, 0.5)
	var fx: FxNode = _fx(emit + plife * 1.6 + 0.05)
	fx.transform = Transform3D(_basis_z(-d).orthonormalized(), from)
	var speed: float = length / plife
	# Continuous jet: dense, overlapping, velocity-stretched noisy billboards that grow along the length.
	var p: CPUParticles3D = CPUParticles3D.new()
	_prep_particles(p, _quad_mesh(), _mat(&"glow"), 30, plife)
	p.explosiveness = 0.0
	p.direction = Vector3(0, 0, -1)
	p.spread = 6.0
	p.initial_velocity_min = speed * 0.9
	p.initial_velocity_max = speed * 1.15
	p.gravity = Vector3(0, 3.0, 0)
	p.damping_min = 2.0
	p.damping_max = 5.0
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.22
	p.scale_amount_max = 0.36
	p.scale_amount_curve = _curve(&"flame_grow", [Vector2(0, 0.35), Vector2(0.35, 1.3), Vector2(1, 3.0)])
	p.color_ramp = _flame_ramp(color)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.04
	p.lifetime_randomness = 0.2
	_sp(p, {"tint": Color.WHITE, "intensity": 0.6, "shape": 2.0, "seed": rng.randf(), "hot": 0.12, "stretch": 1.8})
	fx.add_child(p)
	# Embers flung out of the jet.
	var e: CPUParticles3D = CPUParticles3D.new()
	_prep_particles(e, _quad_mesh(), _mat(&"glow"), 3, 0.7)
	e.explosiveness = 0.0
	e.direction = Vector3(0, 0, -1)
	e.spread = 14.0
	e.initial_velocity_min = speed * 0.5
	e.initial_velocity_max = speed * 0.9
	e.gravity = Vector3(0, 1.5, 0)
	e.damping_min = 2.0
	e.damping_max = 4.0
	e.scale_amount_min = 0.035
	e.scale_amount_max = 0.06
	e.lifetime_randomness = 0.4
	e.color_ramp = _ramp(&"ember")
	_sp(e, {"tint": color.lerp(Color(1, 0.85, 0.4), 0.5), "intensity": 3.0, "shape": 0.0, "hot": 0.4})
	fx.add_child(e)
	# Blue/white-hot nozzle core.
	var core: MeshInstance3D = _mi(fx, _beam_mesh(), _mat(&"beam"), 2.0)
	core.scale = Vector3(1, 1, minf(length * 0.12, 0.9))
	core.rotation = Vector3(PI, 0, 0)
	_sp(core, {"tint": Color(0.55, 0.75, 1.0), "width": 0.06, "intensity": 2.2, "taper": 0.5, "core": 0.5})
	fx.add_param(core, &"fade", 1.0, 0.0, 0.0, emit / fx.life + 0.05)
	_light_child(fx, color, 1.6, 5.0, (emit + 0.08) / fx.life, d * length * 0.4)
	_parent(parent, fx)
	if rng.randf() < 0.45:
		smoke_puff(parent, from + d * length * rng.randf_range(0.8, 1.05) + Vector3(0, 0.35, 0), Color(0.16, 0.14, 0.13), 0.8, 1.3)
	return fx

## Soft rolling smoke/fog puff made of 3-5 noisy billboards (alpha blended, soft against geometry).
static func smoke_puff(parent: Node, pos: Vector3, color: Color, radius: float = 1.0, life: float = 1.5) -> Node3D:
	if not _ok(parent) or not _finite(pos) or radius <= 0.0:
		return null
	life = maxf(life, 0.1)
	var fx: FxNode = _fx(life)
	fx.transform = Transform3D(Basis.IDENTITY, pos)
	var rng: RandomNumberGenerator = _r()
	var n: int = 3 if radius < 0.6 else 5
	for i: int in range(n):
		var off := Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.2, 0.3), rng.randf_range(-0.4, 0.4)) * radius
		_smoke_child(fx, color, radius * rng.randf_range(0.6, 0.9), 1.0, off + Vector3(0, radius * 0.45, 0), 0.65, 0.0, off)
	_parent(parent, fx)
	return fx


# =================================================================================================
# Text, confetti, markers, lights, decals
# =================================================================================================
## Punchy billboard text: scale-in overshoot, float up, fade. Drawn on top for readability.
static func text_pop(parent: Node, pos: Vector3, text: String, color: Color, size: float = 0.5, life: float = 1.0) -> Node3D:
	if not _ok(parent) or not _finite(pos) or text.is_empty():
		return null
	life = maxf(life, 0.2)
	size = clampf(size, 0.05, 5.0)
	var fx: FxNode = _fx(life)
	fx.transform = Transform3D(Basis.IDENTITY, pos)
	var lb := Label3D.new()
	lb.text = text
	lb.font = _get_font()
	lb.font_size = 96
	lb.outline_size = 22
	lb.pixel_size = size / 96.0 * 1.25
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.fixed_size = false
	lb.shaded = false
	lb.double_sided = true
	lb.modulate = Color(color.r * 1.25, color.g * 1.25, color.b * 1.25, 1.0)
	lb.outline_modulate = Color(0.04, 0.03, 0.03, 0.92)
	lb.render_priority = 20
	lb.outline_render_priority = 19
	lb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lb.layers = WORLD_LAYER
	fx.add_child(lb)
	var rng: RandomNumberGenerator = _r()
	var drift := Vector3(rng.randf_range(-0.15, 0.15), 0.0, rng.randf_range(-0.15, 0.15)) * size
	fx.add_track(lb, &"scale", Vector3.ONE * 0.15, Vector3.ONE * 1.3, 0.0, 0.1, 0.4)
	fx.add_track(lb, &"scale", Vector3.ONE * 1.3, Vector3.ONE, 0.1, 0.2, 1.0)
	fx.add_track(lb, &"scale", Vector3.ONE, Vector3.ONE * 0.85, 0.75, 1.0, 1.0)
	fx.add_track(lb, &"position", Vector3.ZERO, Vector3(0, 0.9 * size, 0) + drift, 0.0, 1.0, 0.5)
	fx.add_track(lb, &"modulate:a", 1.0, 0.0, 0.72, 1.0)
	fx.add_track(lb, &"outline_modulate:a", 0.92, 0.0, 0.72, 1.0)
	_parent(parent, fx)
	return fx


## Gold/black (default) confetti shower that flutters down.
static func confetti(parent: Node, pos: Vector3, colors: Array = [], count: int = 40) -> Node3D:
	if not _ok(parent) or not _finite(pos) or count <= 0:
		return null
	var cols: Array = []
	for c: Variant in colors:
		if c is Color:
			cols.append(c)
		elif c is String and Color.html_is_valid(c):
			cols.append(Color.html(c))
	if cols.is_empty():
		cols = [Color(0.855, 0.667, 0.0), COL_BLACK, Color(0.812, 0.725, 0.569), Color(1.0, 0.85, 0.3)]
	var plife: float = 2.4
	var fx: FxNode = _fx(plife + 0.1)
	fx.transform = Transform3D(Basis.IDENTITY, pos)
	var p := CPUParticles3D.new()
	_prep_particles(p, _confetti_mesh(), _confetti_mat(), clampi(count, 1, 200), plife)
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3(0, -6.0, 0)
	p.damping_min = 2.0
	p.damping_max = 3.5
	p.particle_flag_rotate_y = true
	p.angular_velocity_min = -720.0
	p.angular_velocity_max = 720.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.4
	p.lifetime_randomness = 0.3
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offs := PackedFloat32Array()
	var gc := PackedColorArray()
	for i: int in range(cols.size()):
		offs.append(float(i) / float(cols.size()))
		gc.append(cols[i])
	g.offsets = offs
	g.colors = gc
	p.color_initial_ramp = g
	p.scale_amount_curve = _curve(&"confetti_fade", [Vector2(0, 1), Vector2(0.8, 1), Vector2(1, 0)])
	fx.add_child(p)
	_parent(parent, fx)
	return fx


## Billboard diamond above `target`, visible through walls, follows it, pulses, expires after sec.
## Re-revealing a target refreshes its existing marker instead of stacking a new one.
static func reveal_marker(parent: Node, target: Node3D, sec: float, color: Color) -> Node3D:
	if not _ok(parent) or target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return null
	sec = maxf(sec, 0.1)
	if target.has_meta(&"_wfx_marker"):
		var old: Variant = instance_from_id(int(target.get_meta(&"_wfx_marker")))
		if old != null and is_instance_valid(old) and not (old as Node).is_queued_for_deletion():
			(old as FxNode).restart(sec)
			return old as Node3D
	var h: float = 2.3
	if target.has_meta(&"reveal_height"):
		h = float(target.get_meta(&"reveal_height"))
	elif target.has_method(&"get_reveal_height"):
		h = float(target.call(&"get_reveal_height"))
	var fx: FxNode = _fx(sec)
	fx.follow_target = target
	fx.follow_id = target.get_instance_id()
	fx.follow_offset = Vector3(0, h, 0)
	fx.transform = Transform3D(Basis.IDENTITY, target.global_position + fx.follow_offset)
	var q: MeshInstance3D = _mi(fx, _quad_mesh(), _mat(&"marker"), 1.0)
	q.scale = Vector3.ONE * 0.5
	q.sorting_offset = 10.0
	_sp(q, {"tint": color, "fade": 0.0, "pulse": 0.0})
	fx.add_param(q, &"fade", 0.0, 1.0, 0.0, minf(0.15 / sec, 0.3), 0.5)
	fx.add_param(q, &"fade", 1.0, 0.0, maxf(1.0 - 0.4 / sec, 0.7), 1.0)
	fx.add_param(q, &"pulse", 0.0, 1.0, 0.0, 1.0, 1.0, maxf(sec / 0.8, 1.0))
	fx.add_track(q, &"scale", Vector3.ONE * 1.1, Vector3.ONE * 0.5, 0.0, minf(0.2 / sec, 0.3), 0.4)
	target.set_meta(&"_wfx_marker", fx.get_instance_id())
	_parent(parent, fx)
	return fx


## Short omni light pulse (shadowless). Returns null when the light cap is reached.
static func light_flash(parent: Node, pos: Vector3, color: Color, energy: float = 4.0, light_range: float = 6.0, life: float = 0.12) -> Node3D:
	if not _ok(parent) or not _finite(pos) or not FxNode.lights_available():
		return null
	life = maxf(life, 0.02)
	var fx: FxNode = _fx(life)
	fx.transform = Transform3D(Basis.IDENTITY, pos)
	fx.has_light = true
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = maxf(light_range, 0.5)
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	l.light_specular = 0.6
	l.layers = WORLD_LAYER
	fx.add_child(l)
	fx.add_track(l, &"light_energy", energy, 0.0, 0.0, 1.0, 2.0)
	_parent(parent, fx)
	return fx


## Things stuck on surfaces for `life` seconds: kind nail (copper nail), ink / a_plus (red "A+" stamp),
## sticky (yellow "DO NOT DELETE" note), scorch (dark burn mark).
static func decal_stick(parent: Node, pos: Vector3, normal: Vector3, kind: StringName = &"nail", life: float = 10.0) -> Node3D:
	if not _ok(parent) or not _finite(pos):
		return null
	var n: Vector3 = normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	life = maxf(life, 0.1)
	var rng: RandomNumberGenerator = _r()
	var fx: FxNode = _fx(life, &"decal")
	match kind:
		&"ink", &"a_plus", &"stamp":
			var b: Basis = _basis_z(n).orthonormalized().rotated(n, rng.randf_range(-0.35, 0.35))
			fx.transform = Transform3D(b, pos + n * 0.012)
			var lb := Label3D.new()
			lb.text = "A+"
			lb.font = _get_font()
			lb.font_size = 128
			lb.pixel_size = 0.0034
			lb.outline_size = 0
			lb.modulate = Color(0.86, 0.06, 0.1, 0.92)
			lb.shaded = false
			lb.double_sided = false
			lb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fx.add_child(lb)
			var ringq: MeshInstance3D = _mi(fx, _plane_mesh(), _ink_ring_mat(), 0.1)
			ringq.rotation.x = PI * 0.5
			ringq.scale = Vector3.ONE * 0.36
			ringq.position = Vector3(0, 0, -0.002)
			fx.add_track(lb, &"scale", Vector3.ONE * 1.6, Vector3.ONE, 0.0, minf(0.08 / life, 0.2), 0.4)
			fx.add_track(lb, &"modulate:a", 0.92, 0.0, 0.85, 1.0)
			fx.add_track(ringq, &"transparency", 0.0, 1.0, 0.85, 1.0)
		&"sticky":
			var b2: Basis = _basis_z(n).orthonormalized().rotated(n, rng.randf_range(-0.25, 0.25))
			fx.transform = Transform3D(b2, pos + n * 0.01)
			var note: MeshInstance3D = _mi(fx, _sticky_mesh(), _sticky_mat(), 0.1)
			note.layers = WORLD_LAYER
			var lb2 := Label3D.new()
			lb2.text = "DO NOT\nDELETE"
			lb2.font = _get_font()
			lb2.font_size = 48
			lb2.pixel_size = 0.001
			lb2.outline_size = 0
			lb2.modulate = Color(0.12, 0.1, 0.35)
			lb2.position = Vector3(0, 0, 0.003)
			lb2.shaded = false
			fx.add_child(lb2)
			fx.add_track(fx, &"scale", Vector3.ONE, Vector3.ONE * 0.01, 0.92, 1.0, 2.0)
		&"scorch":
			fx.transform = Transform3D(_basis_y(n).orthonormalized().rotated(n, rng.randf() * TAU), pos + n * 0.008)
			var sc: MeshInstance3D = _mi(fx, _plane_mesh(), _scorch_mat(), 0.1)
			sc.scale = Vector3.ONE * 0.35
			fx.add_track(sc, &"transparency", 0.0, 1.0, 0.7, 1.0)
		_:  # nail
			var tilt := Vector3(rng.randf_range(-0.25, 0.25), 0.0, rng.randf_range(-0.25, 0.25))
			var nb: Basis = _basis_y(n).orthonormalized()
			nb = nb * Basis.from_euler(tilt)
			fx.transform = Transform3D(nb, pos)
			var nail: MeshInstance3D = _mi(fx, _nail_mesh(), _nail_mat(), 0.1)
			nail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			var glint: MeshInstance3D = _mi(fx, _quad_mesh(), _mat(&"glow"), 0.1)
			glint.position = Vector3(0, 0.052, 0)
			glint.scale = Vector3.ONE * 0.11
			_sp(glint, {"tint": Color(1.0, 0.55, 0.2), "intensity": 1.6, "shape": 0.0})
			fx.add_param(glint, &"fade", 1.0, 0.0, 0.0, minf(1.2 / life, 0.4))
			fx.add_track(fx, &"scale", Vector3.ONE, Vector3.ONE * 0.01, 0.95, 1.0, 2.0)
	_parent(parent, fx)
	return fx


# =================================================================================================
# Presets (colours from data/weapons/defs/<id>.json, worker A; fallbacks below)
# =================================================================================================
const _FALLBACK := {
	&"zucrow_carbine": ["#ffc22e", "#141414", &"plasma", 1.0],
	&"coil_nailer_2k1": ["#ff8a3d", "#ffd2a0", &"spark", 0.9],
	&"cryo_scatter_12": ["#7fe8ff", "#ffffff", &"cryo", 1.0],
	&"tesla_arc_rifle": ["#a361ff", "#e6d4ff", &"emp", 1.0],
	&"slide_rule_sidearm": ["#ffcc70", "#fff2c8", &"spark", 0.8],
	&"grade_curve_revolver": ["#ffb050", "#d9141f", &"spark", 1.3],
	&"train_whistle_cannon": ["#f4e6c0", "#cfb991", &"dust", 1.6],
	&"lorentz_railgun": ["#d8f2ff", "#7fd0ff", &"rail", 1.4],
	&"tailgate_grill": ["#ff6a1a", "#ffd060", &"thermite", 1.0],
	&"drum_mortar": ["#ffb72e", "#141414", &"thermite", 2.2],
	&"boilermaker_sledge": ["#ff7a24", "#ffd28a", &"spark", 1.5],
	&"unfinished_p_boomerang": ["#ffd060", "#e6e0d0", &"spark", 1.0],
	&"pete_bot_drone": ["#ffc22e", "#141414", &"spark", 0.7],
	&"textbook_grenade": ["#ffffff", "#ffc22e", &"dust", 1.8],
	&"bluelight_emp": ["#3a7bff", "#bcd4ff", &"emp", 2.4],
	&"detour_wall": ["#ff6b0d", "#ffd27a", &"dust", 1.0],
}
const _KIND_BY_DAMAGE := {"kinetic": &"spark", "plasma": &"plasma", "cryo": &"cryo", "emp": &"emp",
	"thermite": &"thermite", "railgun": &"rail", "sonic": &"dust"}


static func muzzle_preset(weapon_id: StringName) -> Dictionary:
	var info: Dictionary = _preset_info(weapon_id)
	var style: StringName = &"star"
	match info["kind"]:
		&"emp":
			style = &"arc"
		&"dust":
			style = &"puff"
		&"thermite":
			style = &"fire"
	if weapon_id in [&"boilermaker_sledge", &"unfinished_p_boomerang", &"pete_bot_drone", &"textbook_grenade", &"bluelight_emp", &"detour_wall"]:
		style = &"none"
	return {"color": info["color"], "color2": info["color2"], "scale": float(info["scale"]), "style": style,
		"light": 2.5 * float(info["scale"])}


static func impact_preset(weapon_id: StringName) -> Dictionary:
	var info: Dictionary = _preset_info(weapon_id)
	return {"color": info["color"], "color2": info["color2"], "kind": info["kind"], "scale": float(info["scale"])}


# =================================================================================================
# Appended API (G)
# =================================================================================================
## Flash mesh for the first-person viewmodel: child of `parent` (the Muzzle marker), layer 20 only.
static func viewmodel_muzzle_flash(parent: Node3D, color: Color, scale: float = 1.0) -> Node3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree() or not _enabled:
		return null
	var rng: RandomNumberGenerator = _r()
	scale = clampf(scale, 0.1, 5.0)
	var fx: FxNode = _fx(0.055)
	fx.top_level = false
	fx.transform = Transform3D.IDENTITY
	var fl: MeshInstance3D = _mi(fx, _flash_mesh(), _mat(&"add"), 0.2)
	fl.rotation.z = rng.randf() * TAU
	var s: float = scale * rng.randf_range(0.85, 1.15)
	fl.scale = Vector3(s, s, s * rng.randf_range(0.85, 1.3))
	_sp(fl, {"tint": color, "intensity": 2.4})
	fx.add_param(fl, &"fade", 1.0, 0.0, 0.25, 1.0)
	var g: MeshInstance3D = _mi(fx, _quad_mesh(), _mat(&"glow"), 0.2)
	g.position = Vector3(0, 0, -0.03 * scale)
	g.scale = Vector3.ONE * 0.22 * scale
	_sp(g, {"tint": color, "intensity": 1.8, "shape": 1.0, "spin": rng.randf() * TAU})
	fx.add_param(g, &"fade", 1.0, 0.0, 0.0, 1.0)
	_stamp(fx, VIEWMODEL_LAYER)
	parent.add_child(fx)
	return fx


## Full-screen faint colour tint (Tesla ozone). Repeated calls refresh one overlay instead of stacking.
static func screen_tint(viewport_owner: Node, color: Color, sec: float = 0.25) -> Node:
	var holder: Node = world_parent(viewport_owner)
	if holder == null or not _enabled:
		return null
	sec = maxf(sec, 0.05)
	var a: float = clampf(color.a if color.a < 0.999 else 0.12, 0.0, 0.6)
	var existing: FxNode = holder.get_node_or_null(^"ScreenTint") as FxNode
	if existing != null and not existing.is_queued_for_deletion():
		var rect0: ColorRect = existing.get_node_or_null(^"Layer/Rect")
		if rect0 != null:
			existing.tracks.clear()
			existing.add_track(rect0, &"color", Color(color.r, color.g, color.b, maxf(rect0.color.a, a)), Color(color.r, color.g, color.b, 0.0), 0.35, 1.0)
		existing.restart(sec)
		return existing
	var fx: FxNode = _fx(sec)
	fx.name = "ScreenTint"
	var layer := CanvasLayer.new()
	layer.name = "Layer"
	layer.layer = 4
	var rect := ColorRect.new()
	rect.name = "Rect"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.color = Color(color.r, color.g, color.b, a)
	layer.add_child(rect)
	fx.add_child(layer)
	fx.add_track(rect, &"color", Color(color.r, color.g, color.b, 0.0), Color(color.r, color.g, color.b, a), 0.0, 0.15)
	fx.add_track(rect, &"color", Color(color.r, color.g, color.b, a), Color(color.r, color.g, color.b, 0.0), 0.35, 1.0)
	holder.add_child(fx)
	return fx


## Railgun ion trail: a straight white-hot beam that lingers and thins out (GDD: "lingering ion trail").
static func ion_trail(parent: Node, from: Vector3, to: Vector3, color: Color, life: float = 1.2, width: float = 0.05) -> Node3D:
	if not _ok(parent):
		return null
	var length: float = from.distance_to(to)
	if length < 0.02 or not _finite(from) or not _finite(to):
		return null
	life = maxf(life, 0.1)
	var fx: FxNode = _fx(life)
	fx.transform = Transform3D(_basis_z(to - from), from)
	var hot: MeshInstance3D = _mi(fx, _beam_mesh(), _mat(&"beam"), length + 2.0)
	_sp(hot, {"tint": color, "width": width * 2.5, "intensity": 3.5, "taper": 0.8, "core": 0.35, "min_ang": 0.0016})
	fx.add_param(hot, &"width", width * 2.5, width * 0.6, 0.0, 0.25, 0.5)
	fx.add_param(hot, &"fade", 1.0, 0.0, 0.0, 0.3, 2.0)
	var ion: MeshInstance3D = _mi(fx, _beam_mesh(), _mat(&"beam"), length + 2.0)
	_sp(ion, {"tint": color.lerp(Color(0.5, 0.8, 1.0), 0.4), "width": width * 1.6, "intensity": 1.1, "taper": 1.0, "core": 0.12, "min_ang": 0.0009})
	fx.add_param(ion, &"width", width * 1.2, width * 5.0, 0.0, 1.0, 0.6)
	fx.add_param(ion, &"fade", 1.0, 0.0, 0.1, 1.0, 1.4)
	# Small spiral of motes along the path (ionised dust).
	var rng: RandomNumberGenerator = _r()
	var steps: int = clampi(int(length / 1.5), 2, 24)
	for i: int in range(steps):
		var g: MeshInstance3D = _mi(fx, _quad_mesh(), _mat(&"glow"), 0.5)
		var ang: float = float(i) * 1.3
		g.position = Vector3(cos(ang) * 0.06, sin(ang) * 0.06, (float(i) + rng.randf()) / float(steps))
		g.scale = Vector3.ONE * rng.randf_range(0.06, 0.12)
		_sp(g, {"tint": color, "intensity": 1.4, "shape": 0.0})
		fx.add_param(g, &"fade", 1.0, 0.0, 0.0, rng.randf_range(0.4, 0.9))
	_parent(parent, fx)
	return fx


## Textbook "formula flurry": several ∫ ∂ Σ glyph pops scattered around pos plus white page bits.
static func formula_flurry(parent: Node, pos: Vector3, radius: float = 3.0, color: Color = Color(1, 1, 1)) -> Node3D:
	if not _ok(parent) or not _finite(pos):
		return null
	var glyphs: Array = ["∫", "∂", "Σ", "dx", "∇", "π", "e^x", "lim"]
	var rng: RandomNumberGenerator = _r()
	var root: Node3D = burst(parent, pos, color, 18, 7.0, 0.8, 0.05)
	for i: int in range(7):
		var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 1.2), rng.randf_range(-1, 1)) * radius * 0.45
		text_pop(parent, pos + off, glyphs[rng.randi() % glyphs.size()], color.lerp(COL_GOLD, rng.randf() * 0.5), rng.randf_range(0.35, 0.6), rng.randf_range(0.9, 1.4))
	confetti(parent, pos, [Color(0.95, 0.95, 0.92), Color(0.85, 0.85, 0.8), Color(0.98, 0.97, 0.9)], 30)
	return root


static func set_enabled(on: bool) -> void:
	_enabled = on


static func is_enabled() -> bool:
	return _enabled


## Diagnostics for tests / perf HUD.
static func stats() -> Dictionary:
	return {"live": FxNode.live_count(), "spawned": FxNode.total_spawned, "freed": FxNode.total_freed,
		"lights": FxNode.live_lights, "max_live": FxNode.MAX_LIVE}


static func clear_all() -> void:
	FxNode.clear_all()


## Squirrel's Foot mod cosmetic (effects.squirrel_followers): 1-2 tiny procedural squirrels hop around the
## target's feet in world space. Idempotent (one group per target; a second call only updates count).
## Local visual only, no collision. Freed by clear_squirrel_followers() or automatically when target leaves the tree.
static func squirrel_followers(target: Node3D, count: int = 2) -> Node3D:
	if not _ok(target):
		return null
	var existing: Node3D = _squirrels_of(target)
	if existing != null:
		existing.call(&"set_count", count)
		return existing
	var holder: Node = world_parent(target)
	if holder == null:
		return null
	var g: Node3D = SquirrelFollowers.new()
	holder.add_child(g)
	g.call(&"setup", target, count)
	target.set_meta(SquirrelFollowers.META_KEY, g.get_instance_id())
	return g


static func clear_squirrel_followers(target: Node3D) -> void:
	var g: Node3D = _squirrels_of(target)
	if g != null:
		g.queue_free()
	if target != null and is_instance_valid(target) and target.has_meta(SquirrelFollowers.META_KEY):
		target.remove_meta(SquirrelFollowers.META_KEY)


## One-call hook for the rig: pass the merged mod `effects` dict after apply_mod / unequip / loadout change.
## Spawns or clears every WeaponFX-owned mod cosmetic (currently: squirrel_followers).
static func sync_mod_effects(target: Node3D, effects: Dictionary) -> void:
	var n: int = int(effects.get("squirrel_followers", effects.get(&"squirrel_followers", 0)))
	if n > 0:
		squirrel_followers(target, clampi(n + 1, 1, 2))
	else:
		clear_squirrel_followers(target)


static func _squirrels_of(target: Node3D) -> Node3D:
	if target == null or not is_instance_valid(target) or not target.has_meta(SquirrelFollowers.META_KEY):
		return null
	var o: Variant = instance_from_id(int(target.get_meta(SquirrelFollowers.META_KEY)))
	if o == null or not is_instance_valid(o) or (o as Node).is_queued_for_deletion():
		return null
	return o as Node3D


# =================================================================================================
# Internals
# =================================================================================================
static func _ok(parent: Node) -> bool:
	return _enabled and parent != null and is_instance_valid(parent) and parent.is_inside_tree() and not parent.is_queued_for_deletion()


static func _finite(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


static func _r() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng


static func _fx(life: float, category: StringName = &"fx") -> FxNode:
	var fx: FxNode = FxNode.new()
	fx.name = "Fx"
	fx.life = life
	fx.category = category
	fx.top_level = true
	return fx


static func _parent(parent: Node, fx: Node3D) -> void:
	parent.add_child(fx)


static func _sp(gi: GeometryInstance3D, params: Dictionary) -> void:
	for k: Variant in params.keys():
		gi.set_instance_shader_parameter(StringName(k), params[k])


static func _stamp(n: Node, layer_mask: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = layer_mask
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in n.get_children():
		_stamp(c, layer_mask)


## Basis whose +Z column is `z` (unnormalized, so the node's local Z spans the segment) with unit X/Y.
static func _basis_z(z: Vector3) -> Basis:
	var zn: Vector3 = z.normalized()
	var up: Vector3 = Vector3.UP if absf(zn.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x: Vector3 = up.cross(zn).normalized()
	var y: Vector3 = zn.cross(x).normalized()
	return Basis(x, y, z)


## Orthonormal basis whose +Y is n.
static func _basis_y(n: Vector3) -> Basis:
	var y: Vector3 = n.normalized()
	var ref: Vector3 = Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x: Vector3 = ref.cross(y).normalized()
	var z: Vector3 = x.cross(y).normalized()
	return Basis(x, y, z)


static func _mi(fx: Node3D, mesh: Mesh, mat: Material, cull_margin: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.layers = WORLD_LAYER
	mi.extra_cull_margin = cull_margin
	fx.add_child(mi)
	return mi


static func _child_group(fx: Node3D, fade_t0: float, fade_t1: float, scale: float) -> Node3D:
	var g := Node3D.new()
	fx.add_child(g)
	return g


static func _add_arc(host: Node3D, a: Vector3, b: Vector3, color: Color, jag: float, width: float, branches: int, length: float) -> MeshInstance3D:
	var fx: Variant = host
	while fx != null and not ((fx as Node).get_script() == FxNode):
		fx = (fx as Node).get_parent()
	var mesh := ImmediateMesh.new()
	var mi: MeshInstance3D = _mi(host, mesh, _mat(&"beam"), length + 2.0)
	_sp(mi, {"tint": color, "width": width * 2.4, "intensity": 3.0, "taper": 1.0, "core": 0.22, "min_ang": 0.0008})
	var arc: Dictionary = {"mesh": mesh, "mat": _mat(&"beam"), "from": a, "to": b, "jag": jag, "interval": 0.035,
		"timer": 0.035, "branches": branches}
	if fx != null:
		fx.arcs.append(arc)
		fx.rebuild_arc(arc)
		fx.add_param(mi, &"fade", 1.0, 0.0, 0.55, 1.0)
	return mi


static func _flash_sprite(fx: FxNode, color: Color, size: float, shape: float, z_off: float, fade_t1: float, intensity: float) -> MeshInstance3D:
	if size <= 0.0:
		return null
	var g: MeshInstance3D = _mi(fx, _quad_mesh(), _mat(&"glow"), 0.5)
	g.position = Vector3(0, 0, z_off) if z_off != 0.0 else Vector3.ZERO
	g.scale = Vector3.ONE * size
	_sp(g, {"tint": color, "intensity": intensity, "shape": shape, "spin": _r().randf() * TAU, "seed": _r().randf()})
	fx.add_param(g, &"fade", 1.0, 0.0, 0.0, clampf(fade_t1, 0.02, 1.0), 1.6)
	fx.add_track(g, &"scale", Vector3.ONE * size * 0.6, Vector3.ONE * size * 1.15, 0.0, clampf(fade_t1, 0.02, 1.0), 0.4)
	return g


static func _ring_child(fx: FxNode, color: Color, radius: float, t0: float, t1: float, band: float, intensity: float, spokes: float = 0.0) -> MeshInstance3D:
	var r: MeshInstance3D = _mi(fx, _plane_mesh(), _mat(&"ring"), radius + 0.5)
	r.scale = Vector3.ONE * radius * 0.15
	_sp(r, {"tint": color, "intensity": intensity, "radius_frac": 0.85, "band": band, "fill": 0.1, "spokes": spokes})
	fx.add_track(r, &"scale", Vector3.ONE * radius * 0.15, Vector3.ONE * radius, t0, t1, 0.35)
	fx.add_param(r, &"band", band * 1.8, band * 0.6, t0, t1)
	fx.add_param(r, &"fade", 1.0, 0.0, lerpf(t0, t1, 0.25), t1, 1.0)
	return r


static func _smoke_child(fx: FxNode, color: Color, size: float, t1: float, rise: Vector3, density: float, glow: float, start: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var rng: RandomNumberGenerator = _r()
	var s: MeshInstance3D = _mi(fx, _quad_mesh(), _mat(&"smoke"), size * 3.0 + 1.0)
	s.position = start
	s.scale = Vector3.ONE * size * 0.5
	var sp: float = rng.randf() * TAU
	_sp(s, {"tint": color, "density": density, "seed": rng.randf(), "spin": sp, "glow": glow, "fade": 0.0})
	fx.add_param(s, &"fade", 0.0, 1.0, 0.0, 0.12 * t1, 0.5)
	fx.add_param(s, &"fade", 1.0, 0.0, 0.35 * t1, t1, 1.2)
	fx.add_param(s, &"spin", sp, sp + rng.randf_range(-0.8, 0.8), 0.0, 1.0)
	fx.add_track(s, &"scale", Vector3.ONE * size * 0.5, Vector3.ONE * size * 1.6, 0.0, t1, 0.4)
	fx.add_track(s, &"position", start, start + rise, 0.0, t1, 0.6)
	return s


static func _light_child(fx: FxNode, color: Color, energy: float, light_range: float, t1: float, offset: Vector3 = Vector3.ZERO) -> void:
	if not FxNode.lights_available() or fx.has_light:
		return
	fx.has_light = true
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.5
	l.shadow_enabled = false
	l.light_specular = 0.5
	l.position = offset
	fx.add_child(l)
	fx.add_track(l, &"light_energy", energy, 0.0, 0.0, clampf(t1, 0.02, 1.0), 2.0)


static func _prep_particles(p: CPUParticles3D, mesh: Mesh, mat: Material, amount: int, life: float) -> void:
	p.mesh = mesh
	p.material_override = mat
	p.amount = clampi(amount, 1, 160)
	p.lifetime = maxf(life, 0.05)
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	p.layers = WORLD_LAYER
	p.extra_cull_margin = 4.0
	p.emitting = true


static func _spark_particles(fx: Node3D, color: Color, count: int, vmin: float, vmax: float, life: float, smin: float, smax: float, spread: float) -> CPUParticles3D:
	if count <= 0:
		return null
	var p := CPUParticles3D.new()
	_prep_particles(p, _streak_mesh(), _mat(&"beam"), count, life)
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.gravity = Vector3(0, -16, 0)
	p.damping_min = 1.0
	p.damping_max = 4.0
	p.particle_flag_align_y = true
	p.scale_amount_min = smin
	p.scale_amount_max = smax
	p.lifetime_randomness = 0.4
	p.color_ramp = _ramp(&"spark")
	_sp(p, {"tint": color, "width": 0.07, "intensity": 3.0, "taper": 0.15, "core": 0.4, "min_ang": 0.0007})
	fx.add_child(p)
	return p


static func _glow_particles(fx: Node3D, color: Color, count: int, vmin: float, vmax: float, life: float, smin: float, smax: float, gravity: Vector3, spread: float, shape: float) -> CPUParticles3D:
	if count <= 0:
		return null
	var p := CPUParticles3D.new()
	_prep_particles(p, _quad_mesh(), _mat(&"glow"), count, life)
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.gravity = gravity
	p.damping_min = 1.0
	p.damping_max = 2.5
	p.scale_amount_min = smin
	p.scale_amount_max = smax
	p.lifetime_randomness = 0.35
	p.color_ramp = _ramp(&"fade")
	_sp(p, {"tint": color, "intensity": 2.4, "shape": shape})
	fx.add_child(p)
	return p


static func _ember_particles(fx: Node3D, color: Color, count: int, scale: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	_prep_particles(p, _quad_mesh(), _mat(&"glow"), count, 1.3)
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 1.5 * scale
	p.initial_velocity_max = 4.5 * scale
	p.gravity = Vector3(0, 1.2, 0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = 0.03 * scale
	p.scale_amount_max = 0.07 * scale
	p.lifetime_randomness = 0.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.2 * scale
	p.color_ramp = _ramp(&"ember")
	_sp(p, {"tint": color, "intensity": 3.0, "shape": 0.0, "hot": 0.3})
	fx.add_child(p)
	return p


static func _shard_particles(fx: Node3D, color: Color, count: int, scale: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	_prep_particles(p, _shard_mesh(), _ice_mat(), count, 0.8)
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -14, 0)
	p.damping_min = 0.5
	p.damping_max = 1.5
	p.particle_flag_rotate_y = true
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.6 * scale
	p.scale_amount_max = 1.4 * scale
	p.scale_amount_curve = _curve(&"shard", [Vector2(0, 1), Vector2(0.75, 1), Vector2(1, 0)])
	p.lifetime_randomness = 0.3
	p.color = color.lerp(Color.WHITE, 0.5)
	fx.add_child(p)
	return p


## Where the sonic cone's lower edge meets the floor: dust ring + kicked dust (physics ray, skipped if no world).
static func _cone_ground_kick(parent: Node, origin: Vector3, d: Vector3, range_m: float, half_angle_deg: float, color: Color) -> void:
	var n3: Node3D = parent as Node3D
	if n3 == null or not n3.is_inside_tree():
		return
	var w: World3D = n3.get_world_3d()
	if w == null:
		return
	var space: PhysicsDirectSpaceState3D = w.direct_space_state
	if space == null:
		return
	var down: Vector3 = Vector3.DOWN - d * d.dot(Vector3.DOWN)
	if down.length_squared() < 1e-4:
		return
	down = down.normalized()
	var a: float = deg_to_rad(clampf(half_angle_deg, 1.0, 80.0))
	var low: Vector3 = (d * cos(a) + down * sin(a)).normalized()
	var q := PhysicsRayQueryParameters3D.create(origin, origin + low * range_m)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return
	var nrm: Vector3 = hit.get("normal", Vector3.UP)
	if nrm.y < 0.6:
		return
	var hp: Vector3 = hit.get("position", origin)
	var dust: Color = color.lerp(Color(0.62, 0.55, 0.45), 0.6)
	ring(parent, hp + Vector3(0, 0.03, 0), clampf(origin.distance_to(hp) * 0.35, 1.2, 4.0), dust, 0.45, 0.35)
	impact(parent, hp, nrm, dust, &"dust", 1.3)
	var mid: Vector3 = origin + d * minf(range_m * 0.5, origin.distance_to(hp) * 1.3)
	var q2 := PhysicsRayQueryParameters3D.create(mid + Vector3(0, 0.5, 0), mid + Vector3(0, -4.0, 0))
	var hit2: Dictionary = space.intersect_ray(q2)
	if not hit2.is_empty():
		smoke_puff(parent, (hit2.get("position", mid) as Vector3) + Vector3(0, 0.25, 0), dust, 0.9, 0.9)


# --- cached resources -----------------------------------------------------------------------------
static func _mat(name: StringName) -> Material:
	if _mats.has(name):
		return _mats[name]
	var sm := ShaderMaterial.new()
	var sh: Shader = load(SHADER_DIR + "fx_%s.gdshader" % String(name)) as Shader
	sm.shader = sh
	match name:
		&"smoke":
			sm.render_priority = -1
		&"marker":
			sm.render_priority = 30
		&"ripple":
			sm.render_priority = -2
	_mats[name] = sm
	return sm


static func _ramp(name: StringName) -> Gradient:
	if _ramps.has(name):
		return _ramps[name]
	var g := Gradient.new()
	match name:
		&"spark":
			g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
			g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 0.85, 0.7, 0.85), Color(1, 0.4, 0.2, 0.0)])
		&"ember":
			g.offsets = PackedFloat32Array([0.0, 0.2, 0.7, 1.0])
			g.colors = PackedColorArray([Color(1, 1, 0.8, 1), Color(1, 0.8, 0.5, 1), Color(1, 0.45, 0.25, 0.7), Color(0.6, 0.2, 0.1, 0.0)])
		_:
			g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
			g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0)])
	_ramps[name] = g
	return g


static func _flame_ramp(color: Color) -> Gradient:
	var key: StringName = StringName("flame_" + color.to_html(false))
	if _ramps.has(key):
		return _ramps[key]
	var g := Gradient.new()
	var yel: Color = color.lerp(Color(1.0, 0.85, 0.3), 0.6)
	var deep: Color = Color(color.r * 0.8, color.g * 0.3, color.b * 0.1)
	g.offsets = PackedFloat32Array([0.0, 0.07, 0.2, 0.42, 0.68, 0.86, 1.0])
	g.colors = PackedColorArray([Color(0.55, 0.7, 1.0, 0.9), Color(1.0, 0.97, 0.88, 1.0), Color(yel, 1.0), Color(color, 0.95), Color(deep, 0.6), Color(0.18, 0.08, 0.04, 0.25), Color(0.04, 0.03, 0.02, 0.0)])
	_ramps[key] = g
	return g


static func _curve(name: StringName, pts: Array) -> Curve:
	var key: StringName = StringName("curve_" + String(name))
	if _ramps.has(key):
		return _ramps[key]
	var c := Curve.new()
	c.max_value = 4.0
	for p: Vector2 in pts:
		c.add_point(p)
	_ramps[key] = c
	return c


## Unit ribbon: centerline along local +Z from 0 to 1 (NORMAL = tangent).
static func _beam_mesh() -> Mesh:
	if _meshes.has(&"beam"):
		return _meshes[&"beam"]
	var m := _strip_mesh(Vector3.ZERO, Vector3(0, 0, 1), Vector3(0, 0, 1))
	_meshes[&"beam"] = m
	return m


## Streak for velocity-aligned particles: centerline along local Y from -1 (tail) to 0 (head).
static func _streak_mesh() -> Mesh:
	if _meshes.has(&"streak"):
		return _meshes[&"streak"]
	var m := _strip_mesh(Vector3(0, -1, 0), Vector3.ZERO, Vector3.UP)
	_meshes[&"streak"] = m
	return m


static func _strip_mesh(a: Vector3, b: Vector3, tangent: Vector3) -> ArrayMesh:
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([a, a, b, b])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([tangent, tangent, tangent, tangent])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)])
	arr[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-0.5, -1.5, -0.5), Vector3(1.0, 3.0, 2.0))
	return m


static func _quad_mesh() -> Mesh:
	if _meshes.has(&"quad"):
		return _meshes[&"quad"]
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_meshes[&"quad"] = q
	return q


static func _plane_mesh() -> Mesh:
	if _meshes.has(&"plane"):
		return _meshes[&"plane"]
	var p := PlaneMesh.new()
	p.size = Vector2(2, 2)
	_meshes[&"plane"] = p
	return p


## Open cone: apex at origin, axis -Z, length 1, end radius 1. UV.y = 0 apex -> 1 end.
static func _cone_mesh() -> Mesh:
	if _meshes.has(&"cone"):
		return _meshes[&"cone"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg: int = 32
	var rings: int = 8
	for r: int in range(rings):
		var v0: float = float(r) / float(rings)
		var v1: float = float(r + 1) / float(rings)
		for s: int in range(seg):
			var a0: float = float(s) / float(seg) * TAU
			var a1: float = float(s + 1) / float(seg) * TAU
			var quad: Array = [[a0, v0], [a1, v0], [a1, v1], [a0, v1]]
			var verts: Array = []
			for q: Array in quad:
				var ang: float = q[0]
				var v: float = q[1]
				var pos := Vector3(cos(ang) * v, sin(ang) * v, -v)
				var nrm := Vector3(cos(ang), sin(ang), 1.0).normalized()
				verts.append([pos, nrm, Vector2(ang / TAU, v)])
			for idx: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(verts[idx][1])
				st.set_uv(verts[idx][2])
				st.add_vertex(verts[idx][0])
	var m: ArrayMesh = st.commit()
	_meshes[&"cone"] = m
	return m


## Muzzle flash: 3 long fins along -Z + a 4-point star near the muzzle; vertex alpha = heat.
static func _flash_mesh() -> Mesh:
	if _meshes.has(&"flash"):
		return _meshes[&"flash"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hot := Color(1, 1, 1, 1)
	var mid := Color(1, 1, 1, 0.45)
	var tip := Color(1, 1, 1, 0.0)
	var fin_len: float = 0.24
	for i: int in range(3):
		var ang: float = float(i) * (PI / 3.0)
		var axis := Vector3(cos(ang), sin(ang), 0.0) * 0.06
		var base := Vector3(0, 0, 0.01)
		var tp := Vector3(0, 0, -fin_len)
		var l := Vector3(0, 0, -0.06) - axis
		var r := Vector3(0, 0, -0.06) + axis
		for tri: Array in [[base, r, tp], [base, tp, l]]:
			for k: int in range(3):
				var p: Vector3 = tri[k]
				st.set_color(hot if p == base else (tip if p == tp else mid))
				st.set_normal(Vector3.BACK)
				st.add_vertex(p)
	for j: int in range(4):
		var a0: float = float(j) * (PI * 0.5) + PI * 0.25
		var c := Vector3(0, 0, -0.02)
		var spike := Vector3(cos(a0) * 0.1, sin(a0) * 0.1, -0.02)
		var sa := Vector3(cos(a0 - PI * 0.25) * 0.025, sin(a0 - PI * 0.25) * 0.025, -0.02)
		var sb := Vector3(cos(a0 + PI * 0.25) * 0.025, sin(a0 + PI * 0.25) * 0.025, -0.02)
		for tri2: Array in [[c, sa, spike], [c, spike, sb]]:
			for k2: int in range(3):
				var p2: Vector3 = tri2[k2]
				st.set_color(hot if p2 == c else (tip if p2 == spike else mid))
				st.set_normal(Vector3.BACK)
				st.add_vertex(p2)
	var m: ArrayMesh = st.commit()
	_meshes[&"flash"] = m
	return m


static func _shard_mesh() -> Mesh:
	if _meshes.has(&"shard"):
		return _meshes[&"shard"]
	var p := PrismMesh.new()
	p.size = Vector3(0.05, 0.13, 0.025)
	_meshes[&"shard"] = p
	return p


static func _nail_mesh() -> Mesh:
	if _meshes.has(&"nail"):
		return _meshes[&"nail"]
	var st := SurfaceTool.new()
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.008
	shaft.bottom_radius = 0.008
	shaft.height = 0.09
	shaft.radial_segments = 8
	shaft.rings = 1
	var head := CylinderMesh.new()
	head.top_radius = 0.022
	head.bottom_radius = 0.022
	head.height = 0.008
	head.radial_segments = 12
	head.rings = 1
	st.append_from(shaft, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.0, 0)))
	st.append_from(head, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.045, 0)))
	var m: ArrayMesh = st.commit()
	_meshes[&"nail"] = m
	return m


static func _sticky_mesh() -> Mesh:
	if _meshes.has(&"sticky"):
		return _meshes[&"sticky"]
	var q := QuadMesh.new()
	q.size = Vector2(0.2, 0.2)
	_meshes[&"sticky"] = q
	return q


static func _confetti_mesh() -> Mesh:
	if _meshes.has(&"confetti"):
		return _meshes[&"confetti"]
	var q := QuadMesh.new()
	q.size = Vector2(0.075, 0.04)
	_meshes[&"confetti"] = q
	return q


static func _std_cached(key: StringName) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	_mats[key] = m
	return m


static func _confetti_mat() -> Material:
	var fresh: bool = not _mats.has(&"std_confetti")
	var m: StandardMaterial3D = _std_cached(&"std_confetti")
	if fresh:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _ice_mat() -> Material:
	var fresh: bool = not _mats.has(&"std_ice")
	var m: StandardMaterial3D = _std_cached(&"std_ice")
	if fresh:
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(0.8, 0.95, 1.0, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.metallic = 0.2
		m.roughness = 0.08
		m.emission_enabled = true
		m.emission = Color(0.35, 0.8, 1.0)
		m.emission_energy_multiplier = 0.9
		m.rim_enabled = true
		m.rim = 0.8
	return m


static func _nail_mat() -> Material:
	var fresh: bool = not _mats.has(&"std_nail")
	var m: StandardMaterial3D = _std_cached(&"std_nail")
	if fresh:
		m.albedo_color = Color(0.72, 0.45, 0.25)
		m.metallic = 0.9
		m.roughness = 0.3
	return m


static func _sticky_mat() -> Material:
	var fresh: bool = not _mats.has(&"std_sticky")
	var m: StandardMaterial3D = _std_cached(&"std_sticky")
	if fresh:
		m.albedo_color = Color(1.0, 0.92, 0.35)
		m.roughness = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.emission_enabled = true
		m.emission = Color(0.3, 0.27, 0.08)
	return m


static func _ink_ring_mat() -> Material:
	if _mats.has(&"ink_ring"):
		return _mats[&"ink_ring"]
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;\nvoid fragment(){ vec2 d = UV*2.0-1.0; float r = length(d); float ring = (1.0-smoothstep(0.0,0.04,abs(r-0.86))) ; float ring2 = (1.0-smoothstep(0.0,0.02,abs(r-0.74))); ALBEDO = vec3(0.86,0.06,0.1); ALPHA = clamp(ring + ring2*0.8, 0.0, 1.0) * 0.9; }\n"
	sm.shader = sh
	_mats[&"ink_ring"] = sm
	return sm


static func _scorch_mat() -> Material:
	if _mats.has(&"scorch"):
		return _mats[&"scorch"]
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;\nvoid fragment(){ vec2 d = UV*2.0-1.0; float r = length(d); float n = fract(sin(dot(floor(UV*24.0), vec2(12.9898,78.233)))*43758.5453); ALBEDO = vec3(0.03,0.025,0.02); ALPHA = clamp((1.0 - smoothstep(0.3, 1.0, r + n*0.15)) * 0.85, 0.0, 1.0); }\n"
	sm.shader = sh
	_mats[&"scorch"] = sm
	return sm


static func _get_font() -> Font:
	if _font != null:
		return _font
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Impact", "Arial Black", "Segoe UI Black", "Segoe UI", "DejaVu Sans", "Noto Sans", "sans-serif"])
	f.font_weight = 900
	f.allow_system_fallback = true
	_font = f
	return _font


static func _preset_info(weapon_id: StringName) -> Dictionary:
	var fb: Array = _FALLBACK.get(weapon_id, ["#ffc22e", "#141414", &"spark", 1.0])
	var info: Dictionary = {"color": Color.html(fb[0]), "color2": Color.html(fb[1]), "kind": fb[2], "scale": fb[3]}
	var def: Dictionary = _load_def(weapon_id)
	if not def.is_empty():
		var c: Variant = def.get("color", "")
		if c is String and Color.html_is_valid(c):
			info["color"] = Color.html(c)
		var c2: Variant = def.get("color2", "")
		if c2 is String and Color.html_is_valid(c2):
			info["color2"] = Color.html(c2)
		var dt: String = str(def.get("damage_type", ""))
		if _KIND_BY_DAMAGE.has(dt) and not _FALLBACK.has(weapon_id):
			info["kind"] = _KIND_BY_DAMAGE[dt]
	return info


static func _load_def(weapon_id: StringName) -> Dictionary:
	if weapon_id == &"":
		return {}
	if _defs.has(weapon_id):
		return _defs[weapon_id]
	var out: Dictionary = {}
	var path: String = DEFS_DIR + String(weapon_id) + ".json"
	if FileAccess.file_exists(path):
		var txt: String = FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(txt)
		if parsed is Dictionary:
			out = parsed
	_defs[weapon_id] = out
	return out
