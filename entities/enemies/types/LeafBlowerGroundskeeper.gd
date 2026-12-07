extends "res://entities/enemies/EnemyBase.gd"
## LEAF-BLOWER GROUNDSKEEPER (registry id `groundskeeper`): area denial / control. GDD §3 #8.
## - 180 HP / 60 shield, 6 m/s.
## - "West Lafayette Wind": 0.7 s spin-up (nozzle glow + cone outline), then a 12 m wind cone that shoves
##   players ~8 m (push_player) and makes them "drift" for 3 s; also blows away grenades / briquettes.
## - Wind streaks + leaves + a translucent cone are visible on every peer (driven by net_aux + net_fx).
## - Weakpoint: backpack fuel tank (2.0x, glowing red). Look: lawn-care bot, hi-vis vest, ear defenders.
## Script-only enemy: visuals + collision are built procedurally before super._ready().

const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")

const GK_HP: float = 180.0
const GK_SHIELD: float = 60.0
const GK_SPEED: float = 6.0
const FUEL_WEAKPOINT_MULT: float = 2.0

const GUST_RANGE: float = 12.0
const GUST_HALF_ANGLE_DEG: float = 32.0
const GUST_SPINUP_SEC: float = 0.7
const GUST_DURATION_SEC: float = 1.3
const GUST_COOLDOWN_SEC: float = 5.0
## Horizontal impulse tuned so a walking player slides ~8 m (player friction ~ 4 m/s^2 -> v = sqrt(2*a*d)).
const GUST_PUSH_IMPULSE: float = 13.0
const GUST_PUSH_UP: float = 2.5
const GUST_PUSH_DISTANCE_M: float = 8.0
const DRIFT_SEC: float = 3.0
const GUST_GRENADE_IMPULSE: float = 9.0
const GUST_CHIP_DAMAGE: float = 6.0

const AUX_SPINUP: int = 1
const AUX_GUST: int = 2

const COL_GREEN := Color(0.12, 0.36, 0.20)
const COL_VEST := Color(0.85, 1.0, 0.10)
const COL_ORANGE := Color(1.0, 0.45, 0.05)
const COL_DARK := Color(0.10, 0.10, 0.12)
const COL_STEEL := Color(0.4, 0.42, 0.45)
const COL_WIND := Color(0.55, 1.0, 0.95)
const COL_FUEL := Color(1.0, 0.12, 0.08)

enum Mode { MOVE, SPINUP, GUST }

var _mode: int = Mode.MOVE
var _mode_timer: float = 0.0
var _gust_cd: float = 1.5
var _gust_dir: Vector3 = Vector3.FORWARD
var _gust_hit_ids: Dictionary = {}
var _gust_candidates: Array = []   # cached at gust start, refreshed every 0.2 s
var _gust_scan_t: float = 0.0
var _strafe_sign: float = 1.0
var _strafe_timer: float = 0.0
var _showcase: bool = false

var _nozzle: Node3D = null
var _streaks: CPUParticles3D = null
var _leaves: CPUParticles3D = null
var _nozzle_mat: StandardMaterial3D = null
var _fuel_mat: StandardMaterial3D = null
var _fan: Node3D = null
var _legs: Array[Node3D] = []
var _anim_t: float = 0.0


func _init() -> void:
	super._init()
	enemy_type = &"groundskeeper"
	enemy_display_name = "Leaf-Blower Groundskeeper"
	max_hp = GK_HP
	max_shield = GK_SHIELD
	move_speed = GK_SPEED
	preferred_range = 7.0
	bounty_credits = 30
	default_weakpoint_multiplier = FUEL_WEAKPOINT_MULT
	taunt_pool = &"robot_groundskeeper"


func _ready() -> void:
	if get_node_or_null("BodyCollisionShape") == null:
		var cs := CollisionShape3D.new()
		cs.name = "BodyCollisionShape"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.45
		cap.height = 1.9
		cs.shape = cap
		cs.position = Vector3(0.0, 0.95, 0.0)
		add_child(cs)
	if visual_root == null:
		visual_root = _build_visual()
	super._ready()


func _death_scrap_color() -> Color:
	return COL_VEST


# ==============================================================================
# Host AI
# ==============================================================================

func _ai_tick(delta: float, target: Node3D) -> void:
	_gust_cd = maxf(0.0, _gust_cd - delta)
	_mode_timer -= delta
	match _mode:
		Mode.SPINUP:
			velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
			# Aim is frozen at spin-up start so the cone matches the drawn telegraph (dodgeable).
			if _mode_timer <= 0.0:
				_begin_gust()
		Mode.GUST:
			velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
			_gust_scan_t -= delta
			if _gust_scan_t <= 0.0:
				_refresh_gust_candidates()
			_apply_gust_tick()
			if _mode_timer <= 0.0:
				_set_mode(Mode.MOVE)
				_gust_cd = GUST_COOLDOWN_SEC
		_:
			_tick_move(delta, target)
	_animate(delta)


func _tick_move(delta: float, target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
		return
	var my: Vector3 = global_position
	var tp: Vector3 = target.global_position
	safe_look_at_horizontal(tp, delta, 7.0)
	var flat := Vector3(tp.x - my.x, 0.0, tp.z - my.z)
	var dist: float = flat.length()
	var dir: Vector3 = flat / dist if dist > 0.01 else _forward()
	var spd: float = get_effective_move_speed()
	var want: Vector3 = Vector3.ZERO
	if dist > preferred_range + 1.0:
		want = dir * spd
	elif dist < preferred_range - 2.5:
		want = -dir * spd * 0.6
	# Lawn-mower strafing: sweep side to side like it's doing stripes.
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(1.4, 2.6)
		_strafe_sign = -_strafe_sign
	want += dir.cross(Vector3.UP) * _strafe_sign * spd * 0.45
	velocity.x = move_toward(velocity.x, want.x, 22.0 * delta)
	velocity.z = move_toward(velocity.z, want.z, 22.0 * delta)
	if _gust_cd <= 0.0 and dist <= GUST_RANGE - 1.0 and dir.dot(_forward()) > 0.85 and has_static_los_to_target(target):
		start_gust_telegraph()


## Host: spin up the blower (telegraph), gust follows after GUST_SPINUP_SEC.
func start_gust_telegraph(spinup_sec: float = GUST_SPINUP_SEC) -> void:
	if not is_net_authority() or is_dead:
		return
	_gust_dir = _forward()
	_set_mode(Mode.SPINUP, spinup_sec)
	set_ai_state(AIState.TELEGRAPH)
	var from: Vector3 = global_position + Vector3(0.0, 0.15, 0.0)
	var half: float = deg_to_rad(GUST_HALF_ANGLE_DEG)
	for a: float in [-half, 0.0, half]:
		var d: Vector3 = _gust_dir.rotated(Vector3.UP, a)
		telegraph_line(from, from + d * GUST_RANGE, spinup_sec, COL_WIND, 0.06 if a != 0.0 else 0.1)
	net_sfx(&"leafblower_loop", global_position + Vector3.UP, -2.0)
	try_taunt(&"attack", 0.5)


func _begin_gust() -> void:
	_set_mode(Mode.GUST, GUST_DURATION_SEC)
	set_ai_state(AIState.SPECIAL)
	_gust_hit_ids.clear()
	_refresh_gust_candidates()
	var origin: Vector3 = _nozzle_world_pos()
	net_fx(&"gust", origin, _gust_dir, GUST_DURATION_SEC)
	net_sfx(&"leafblower_loop", origin, 3.0)
	_apply_gust_tick()


## Host: rebuild the cached victim / throwable list (group scans every 0.2 s, not per frame).
func _refresh_gust_candidates() -> void:
	_gust_scan_t = 0.2
	_gust_candidates.clear()
	if not is_inside_tree():
		return
	for p: Node3D in get_target_players():
		_gust_candidates.append(p)
	for n: Node in get_tree().get_nodes_in_group(&"robot_target"):
		_gust_candidates.append(n)
	for g_name: StringName in [&"grenade", &"briquette", &"player_grenade", &"throwable"]:
		for g: Node in get_tree().get_nodes_in_group(g_name):
			_gust_candidates.append(g)


func _is_gust_victim(n: Node) -> bool:
	return n.is_in_group(&"player") or n.is_in_group(&"player_alive") or n.is_in_group(&"robot_target")


func _apply_gust_tick() -> void:
	var my: Vector3 = global_position
	var cos_half: float = cos(deg_to_rad(GUST_HALF_ANGLE_DEG))
	for v: Variant in _gust_candidates:
		if not is_instance_valid(v) or not (v is Node3D):
			continue
		var n3: Node3D = v as Node3D
		var id: int = n3.get_instance_id()
		if _gust_hit_ids.has(id):
			continue
		if not is_in_gust_cone(n3.global_position, my, cos_half):
			continue
		if _is_gust_victim(n3):
			if not has_static_los_to_target(n3):
				continue  # walls block the wind
			_gust_hit_ids[id] = true
			push_player(n3, _gust_dir * GUST_PUSH_IMPULSE + Vector3.UP * GUST_PUSH_UP)
			if n3.has_method(&"apply_status"):
				n3.call(&"apply_status", &"drift", {"sec": DRIFT_SEC})
			damage_player(n3, GUST_CHIP_DAMAGE, &"kinetic", n3.global_position + Vector3.UP)
			if n3.is_in_group(&"player"):
				try_taunt(&"attack", 0.35)
		else:
			# Blow away grenades / briquettes / thrown stuff.
			_gust_hit_ids[id] = true
			var imp: Vector3 = _gust_dir * GUST_GRENADE_IMPULSE + Vector3.UP * 2.0
			if n3 is RigidBody3D:
				(n3 as RigidBody3D).apply_central_impulse(imp * (n3 as RigidBody3D).mass)
			elif n3.has_method(&"apply_knockback"):
				n3.call(&"apply_knockback", imp)
			elif "velocity" in n3 and n3.get("velocity") is Vector3:
				n3.set("velocity", (n3.get("velocity") as Vector3) + imp)


func is_in_gust_cone(pos: Vector3, from: Vector3 = Vector3.INF, cos_half: float = -2.0) -> bool:
	var o: Vector3 = from if from.is_finite() else global_position
	var c: float = cos_half if cos_half > -1.5 else cos(deg_to_rad(GUST_HALF_ANGLE_DEG))
	var rel := Vector3(pos.x - o.x, 0.0, pos.z - o.z)
	var d: float = rel.length()
	if d > GUST_RANGE or absf(pos.y - o.y) > 4.0:
		return false
	if d < 0.8:
		return true
	var aim: Vector3 = _gust_dir if _mode != Mode.MOVE else _forward()
	return (rel / d).dot(aim) >= c


func _set_mode(m: int, sec: float = 0.0) -> void:
	_mode = m
	_mode_timer = sec
	var aux: int = net_aux & ~(AUX_SPINUP | AUX_GUST)
	if m == Mode.SPINUP:
		aux |= AUX_SPINUP
	elif m == Mode.GUST:
		aux |= AUX_GUST
	net_aux = aux


func _forward() -> Vector3:
	var f: Vector3 = -global_basis.z if is_inside_tree() else -basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD


func _nozzle_world_pos() -> Vector3:
	if _nozzle != null and is_instance_valid(_nozzle) and _nozzle.is_inside_tree():
		return _nozzle.global_position
	return global_position + Vector3(0.0, 1.0, 0.0) + _forward() * 0.8


func _on_emp_stunned(_duration_sec: float, _source: Node) -> void:
	if _mode != Mode.MOVE:
		_set_mode(Mode.MOVE)
		_gust_cd = GUST_COOLDOWN_SEC * 0.5


func _on_death(_was_weakpoint_kill: bool, _source: Node) -> void:
	_set_mode(Mode.MOVE)


# ==============================================================================
# All-peer FX
# ==============================================================================

func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	if kind == &"gust":
		_spawn_gust_cone_local(a, b, f)
	else:
		super._play_fx(kind, a, b, f, s)


## Translucent wind cone + swirling ring bands (cosmetic, local).
func _spawn_gust_cone_local(origin: Vector3, dir: Vector3, duration: float) -> void:
	if not is_inside_tree() or not origin.is_finite() or dir.length_squared() < 1e-6:
		return
	var host: Node = get_parent() if get_parent() != null else get_tree().root
	var root := Node3D.new()
	root.name = "GustCone"
	host.add_child(root)
	root.global_position = origin
	var d: Vector3 = Vector3(dir.x, 0.0, dir.z).normalized()
	root.rotation.y = atan2(-d.x, -d.z)
	var far_r: float = tan(deg_to_rad(GUST_HALF_ANGLE_DEG)) * GUST_RANGE
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.18
	cm.bottom_radius = far_r
	cm.height = GUST_RANGE
	cm.radial_segments = 28
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	cone.mesh = cm
	cone.rotation.x = PI * 0.5  # cylinder +Y (narrow top) -> +Z, so the narrow end sits at the nozzle
	cone.position = Vector3(0.0, 0.0, -GUST_RANGE * 0.5)
	cone.scale = Vector3(1.0, 1.0, 0.45)  # flatten vertically (wind hugs the ground)
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cmat.albedo_color = Color(COL_WIND.r, COL_WIND.g, COL_WIND.b, 0.16)
	cmat.emission_enabled = true
	cmat.emission = COL_WIND
	cmat.emission_energy_multiplier = 1.2
	cmat.rim_enabled = true
	cone.material_override = cmat
	root.add_child(cone)
	# Moving ring bands that travel down the cone.
	var band_mat: StandardMaterial3D = EnemyFXScript.neon_material(Color(COL_WIND.r, COL_WIND.g, COL_WIND.b, 0.55), 3.0, true)
	for i: int in 4:
		var band := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.92
		tm.outer_radius = 1.0
		tm.rings = 28
		tm.ring_segments = 4
		band.mesh = tm
		band.material_override = band_mat
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		band.rotation.x = PI * 0.5
		root.add_child(band)
		var t0: float = float(i) / 4.0
		var tw: Tween = band.create_tween().set_loops(maxi(1, int(ceil(maxf(0.1, duration) / 0.6))))
		tw.tween_method(_band_step.bind(band, far_r, t0), 0.0, 1.0, 0.6)
	var fade: Tween = root.create_tween()
	fade.tween_interval(maxf(0.1, duration) * 0.7)
	fade.tween_property(cmat, "albedo_color:a", 0.0, maxf(0.1, duration) * 0.3)
	get_tree().create_timer(maxf(0.1, duration) + 0.1, false).timeout.connect(root.queue_free)


func _band_step(t: float, band: MeshInstance3D, far_r: float, t0: float) -> void:
	if not is_instance_valid(band):
		return
	var k: float = fmod(t + t0, 1.0)
	var r: float = lerpf(0.25, far_r, k)
	band.position = Vector3(0.0, 0.0, -GUST_RANGE * k)
	band.scale = Vector3(r, 1.0, r * 0.45)


# ==============================================================================
# Animation
# ==============================================================================

func _client_visual_tick(delta: float) -> void:
	_animate(delta)


func _animate(delta: float) -> void:
	_anim_t += delta
	var spin: bool = (net_aux & AUX_SPINUP) != 0
	var gust: bool = (net_aux & AUX_GUST) != 0 or _showcase
	var spd: float = Vector2(velocity.x, velocity.z).length()
	var walk_k: float = clampf(spd / GK_SPEED, 0.0, 1.0)
	if _fan != null:
		_fan.rotation.z += delta * (60.0 if gust else (30.0 if spin else 6.0))
	if _nozzle_mat != null:
		_nozzle_mat.emission_energy_multiplier = 8.0 if gust else (3.0 + 4.0 * absf(sin(_anim_t * 18.0)) if spin else 2.0)
	if _fuel_mat != null:
		_fuel_mat.emission_energy_multiplier = 3.0 + sin(_anim_t * 5.0) * 1.0
	if _streaks != null:
		_streaks.emitting = gust or spin
		_streaks.initial_velocity_min = 16.0 if gust else 5.0
		_streaks.initial_velocity_max = 22.0 if gust else 8.0
	if _leaves != null:
		_leaves.emitting = gust
	# LOD: cosmetic motion only when on screen and within 60 m (re-evaluated 4x/s; no allocations).
	_gk_lod_t -= delta
	if _gk_lod_t <= 0.0:
		_gk_lod_t = 0.25
		_gk_near = _gk_on_screen()
		if _gk_dmg_rig != null:
			KitScript.set_damage_level(_gk_dmg_rig, 2 if is_dead else KitScript.damage_level_for_ratio(get_hp_ratio()))
	if not _gk_near and not _showcase:
		if visual_root != null and not is_dead:
			visual_root.rotation.x = 0.12 if gust else 0.0
		return
	# Leg stride.
	var stride: float = sin(_anim_t * 10.0) * walk_k * 0.5
	for i: int in _legs.size():
		var leg: Node3D = _legs[i]
		if is_instance_valid(leg):
			leg.rotation.x = stride * (1.0 if i == 0 else -1.0)
	# Idle micro-motion: engine-idle breathing + step bob, turbine judder while spinning up.
	if _gk_torso != null and not is_dead:
		var judder: float = (sin(_anim_t * 57.0) * 0.006) if (spin or gust) else 0.0
		_gk_torso.position = Vector3(judder, sin(_anim_t * 2.3) * 0.012 + absf(sin(_anim_t * 10.0)) * 0.03 * walk_k, 0.0)
		_gk_torso.rotation.z = sin(_anim_t * 5.0) * 0.035 * walk_k + sin(_anim_t * 1.1) * 0.01
	if _gk_arm != null and not is_dead:
		var aim_k: float = 1.0 if (spin or gust) else 0.0
		_gk_arm.rotation.x = lerpf(sin(_anim_t * 1.4) * 0.05 - 0.04, 0.06, aim_k)
	if _gk_head != null and not is_dead:
		_gk_head.rotation.y = sin(_anim_t * 0.7) * 0.18 * (1.0 - walk_k)
	if visual_root != null and not is_dead:
		visual_root.rotation.x = 0.12 if gust else 0.0  # brace against the recoil


func _gk_on_screen() -> bool:
	if not is_inside_tree():
		return false
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return false
	var p: Vector3 = global_position + Vector3(0.0, 1.0, 0.0)
	return cam.global_position.distance_squared_to(p) < 3600.0 and cam.is_position_in_frustum(p)


# ==============================================================================
# Debug
# ==============================================================================

## Screenshot pose: blower at full gust, wind cone + streaks + leaves visible.
func debug_showcase() -> void:
	_showcase = true
	if not is_net_authority():
		return
	rotation.y = -PI * 0.5  # face +X so the gust cone reads against the floor
	_gust_dir = _forward()
	_set_mode(Mode.GUST, 30.0)
	set_ai_state(AIState.SPECIAL)
	net_fx(&"gust", _nozzle_world_pos(), _gust_dir, 30.0)
	for i: int in 6:
		_animate(0.05)


# ==============================================================================
# Procedural visual (front = -Z). AAA pass: EnemyMeshKit bevelled parts merged per material
# (one MeshInstance per material per moving part, ~21 total), PBR paint/metal presets,
# hazard / barcode / vent decals, stencil serials, emissive eyes, damage rig.
# ==============================================================================

const KitScript = preload("res://entities/enemies/EnemyMeshKit.gd")
const GK_SERIAL := "GK-08"

static var _gk_mesh_cache: Dictionary = {}
static var _gk_mat_cache: Dictionary = {}

var _gk_torso: Node3D = null
var _gk_arm: Node3D = null
var _gk_head: Node3D = null
var _gk_dmg_rig: Node3D = null
var _gk_lod_t: float = 0.0
var _gk_near: bool = false


static func _xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)), pos)


## Transform that maps a +Y cylinder of length |b-a| onto the segment a->b.
static func _seg_xf(a: Vector3, b: Vector3) -> Transform3D:
	var d: Vector3 = b - a
	var bas := Basis()
	if d.length_squared() > 1e-8:
		var n: Vector3 = d.normalized()
		if absf(n.dot(Vector3.UP)) < 0.9999:
			bas = Basis(Quaternion(Vector3.UP, n))
		elif n.y < 0.0:
			bas = Basis(Vector3.RIGHT, PI)
	return Transform3D(bas, (a + b) * 0.5)


static func _gk_quad(size: Vector2) -> QuadMesh:
	var key := "q|%.3f|%.3f" % [size.x, size.y]
	var q: QuadMesh = _gk_mesh_cache.get(key) as QuadMesh
	if q == null:
		q = QuadMesh.new()
		q.size = size
		_gk_mesh_cache[key] = q
	return q


static func _gk_vest_mat() -> StandardMaterial3D:
	var m: StandardMaterial3D = _gk_mat_cache.get("vest") as StandardMaterial3D
	if m == null:
		m = (KitScript.mat_paint(COL_VEST, 0.72, 0.0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.emission_enabled = true
		m.emission = COL_VEST
		m.emission_energy_multiplier = 0.22
		_gk_mat_cache["vest"] = m
	return m


## Collect a part into a per-material merge group.
static func _gk_add(g: Dictionary, tag: String, mat: Material, mesh: Mesh, xf: Transform3D) -> void:
	if not g.has(tag):
		g[tag] = [mat, []]
	(g[tag][1] as Array).append([mesh, xf])


static func _gk_bx(g: Dictionary, tag: String, mat: Material, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, bevel: float = 0.025) -> void:
	_gk_add(g, tag, mat, KitScript.bevel_box(size, bevel), _xf(pos, rot_deg))


static func _gk_cy(g: Dictionary, tag: String, mat: Material, r: float, h: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, segs: int = 16, bevel: float = 0.012) -> void:
	_gk_add(g, tag, mat, KitScript.bevel_cyl(r, h, segs, bevel), _xf(pos, rot_deg))


static func _gk_sg(g: Dictionary, tag: String, mat: Material, a: Vector3, b: Vector3, r: float, segs: int = 12) -> void:
	_gk_add(g, tag, mat, KitScript.bevel_cyl(r, maxf(0.01, a.distance_to(b)), segs, r * 0.2), _seg_xf(a, b))


static func _gk_dc(g: Dictionary, pattern: String, size: Vector2, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	_gk_add(g, "decal_" + pattern, KitScript.mat_decal(pattern), _gk_quad(size), _xf(pos, rot_deg))


## Bake each group into ONE cached ArrayMesh (shared by every groundskeeper) + one MeshInstance.
func _gk_flush(parent: Node3D, g: Dictionary, prefix: String) -> void:
	for tag: String in g:
		var entry: Array = g[tag]
		var key: String = prefix + "|" + tag
		var mesh: ArrayMesh = _gk_mesh_cache.get(key) as ArrayMesh
		if mesh == null:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for p: Array in entry[1]:
				st.append_from(p[0] as Mesh, 0, p[1] as Transform3D)
			mesh = st.commit()
			_gk_mesh_cache[key] = mesh
		var mi := MeshInstance3D.new()
		mi.name = prefix + "_" + tag
		mi.mesh = mesh
		mi.material_override = entry[0] as Material
		if tag.begins_with("decal_") or tag.begins_with("glow"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


func _build_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	var green: StandardMaterial3D = KitScript.mat_paint(COL_GREEN, 0.48, 0.3, true)
	var vest: StandardMaterial3D = _gk_vest_mat()
	var orange: StandardMaterial3D = KitScript.mat_paint(COL_ORANGE, 0.4, 0.15, true)
	var gun: StandardMaterial3D = KitScript.mat_gunmetal()
	var steel: StandardMaterial3D = KitScript.mat_steel()
	var rubber: StandardMaterial3D = KitScript.mat_rubber()
	var reflect: StandardMaterial3D = KitScript.mat_emissive(Color(0.9, 0.95, 1.0), 1.5)
	var cyan: StandardMaterial3D = KitScript.mat_emissive(Color(0.2, 1.0, 0.9), 3.5)
	var visor: StandardMaterial3D = KitScript.mat_glass_visor(Color(0.04, 0.07, 0.09, 1.0), Color(0.25, 0.18, 0.02))

	# --- Legs (hip pivots): piston thighs, knee drums, orange shin guards + steel-toe boots.
	for side: float in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.name = "Hip" + ("L" if side < 0.0 else "R")
		hip.position = Vector3(side * 0.19, 0.9, 0.0)
		root.add_child(hip)
		var lg: Dictionary = {}
		_gk_cy(lg, "gun", gun, 0.1, 0.16, Vector3.ZERO, Vector3(0, 0, 90))  # hip drum
		_gk_sg(lg, "gun", gun, Vector3(0, -0.04, 0), Vector3(0, -0.4, 0.0), 0.075)
		_gk_cy(lg, "gun", gun, 0.085, 0.2, Vector3(0, -0.42, 0), Vector3(0, 0, 90))  # knee drum
		_gk_sg(lg, "gun", gun, Vector3(0, -0.44, 0.02), Vector3(0, -0.76, 0.02), 0.06)
		_gk_cy(lg, "gun", gun, 0.05, 0.18, Vector3(0, -0.78, 0.0), Vector3(0, 0, 90))  # ankle
		_gk_bx(lg, "orange", orange, Vector3(0.17, 0.32, 0.07), Vector3(0, -0.6, -0.075), Vector3(-4, 0, 0), 0.025)
		_gk_bx(lg, "orange", orange, Vector3(0.12, 0.1, 0.06), Vector3(0, -0.4, -0.1), Vector3.ZERO, 0.02)  # knee pad
		_gk_bx(lg, "orange", orange, Vector3(0.24, 0.13, 0.36), Vector3(0, -0.83, -0.05), Vector3.ZERO, 0.04)
		_gk_bx(lg, "orange", orange, Vector3(0.22, 0.05, 0.12), Vector3(0, -0.76, -0.17), Vector3(-18, 0, 0), 0.015)
		_gk_bx(lg, "gun", gun, Vector3(0.25, 0.04, 0.38), Vector3(0, -0.88, -0.05), Vector3.ZERO, 0.012)  # tread sole
		_gk_bx(lg, "steel", steel, Vector3(0.2, 0.06, 0.05), Vector3(0, -0.84, -0.235), Vector3.ZERO, 0.02)
		_gk_flush(hip, lg, "gk_leg")
		_legs.append(hip)

	# --- Torso pivot (bobs / judders); everything above the hips lives here.
	var torso := Node3D.new()
	torso.name = "Torso"
	root.add_child(torso)
	_gk_torso = torso
	var g: Dictionary = {}
	# Pelvis + tool belt.
	_gk_bx(g, "gun", gun, Vector3(0.56, 0.22, 0.34), Vector3(0, 0.98, 0), Vector3.ZERO, 0.05)
	_gk_bx(g, "rubber", rubber, Vector3(0.66, 0.07, 0.42), Vector3(0, 1.08, 0), Vector3.ZERO, 0.02)
	for bx: float in [-0.26, 0.26]:
		_gk_bx(g, "orange", orange, Vector3(0.12, 0.12, 0.08), Vector3(bx, 1.03, -0.21), Vector3.ZERO, 0.02)
	_gk_bx(g, "orange", orange, Vector3(0.08, 0.14, 0.14), Vector3(0.33, 1.02, 0.0), Vector3.ZERO, 0.02)
	_gk_bx(g, "steel", steel, Vector3(0.1, 0.06, 0.02), Vector3(0, 1.08, -0.215), Vector3.ZERO, 0.008)  # buckle
	# Barrel chest + shoulder yoke (stocky silhouette).
	_gk_bx(g, "green", green, Vector3(0.72, 0.66, 0.44), Vector3(0, 1.4, 0), Vector3.ZERO, 0.07)
	_gk_bx(g, "green", green, Vector3(0.9, 0.16, 0.46), Vector3(0, 1.67, 0), Vector3.ZERO, 0.05)
	_gk_bx(g, "vest", vest, Vector3(0.78, 0.46, 0.5), Vector3(0, 1.31, 0.0), Vector3.ZERO, 0.06)
	for sy: float in [1.22, 1.4]:
		_gk_bx(g, "glow_reflect", reflect, Vector3(0.8, 0.045, 0.52), Vector3(0, sy, 0), Vector3.ZERO, 0.01)
	for sx: float in [-0.18, 0.18]:
		_gk_bx(g, "glow_reflect", reflect, Vector3(0.06, 0.46, 0.02), Vector3(sx, 1.31, -0.255), Vector3.ZERO, 0.006)
	# Chest vent + panel seams.
	_gk_dc(g, "vent", Vector2(0.2, 0.09), Vector3(0.0, 1.6, -0.232), Vector3(0, 180, 0))
	_gk_dc(g, "hazard", Vector2(0.44, 0.07), Vector3(0, 0.98, -0.172), Vector3(0, 180, 0))
	_gk_dc(g, "barcode", Vector2(0.14, 0.09), Vector3(-0.392, 1.52, 0.05), Vector3(0, -90, 0))
	_gk_dc(g, "barcode", Vector2(0.14, 0.09), Vector3(0.392, 1.52, 0.05), Vector3(0, 90, 0))
	# Shoulders: steel drums + green pads.
	for s3: float in [-1.0, 1.0]:
		_gk_cy(g, "steel", steel, 0.11, 0.14, Vector3(s3 * 0.47, 1.6, 0), Vector3(0, 0, 90))
		_gk_bx(g, "green", green, Vector3(0.24, 0.08, 0.32), Vector3(s3 * 0.48, 1.73, 0), Vector3(0, 0, -s3 * 16.0), 0.03)
		_gk_bx(g, "orange", orange, Vector3(0.245, 0.02, 0.06), Vector3(s3 * 0.48, 1.775, -0.1), Vector3(0, 0, -s3 * 16.0), 0.006)
	# Left arm: relaxed, rake-claw hand.
	_gk_sg(g, "gun", gun, Vector3(-0.5, 1.58, 0), Vector3(-0.54, 1.24, -0.04), 0.06)
	_gk_cy(g, "gun", gun, 0.07, 0.14, Vector3(-0.54, 1.23, -0.04), Vector3(0, 0, 90))
	_gk_bx(g, "green", green, Vector3(0.13, 0.3, 0.14), Vector3(-0.53, 1.06, -0.12), Vector3(-25, 0, 0), 0.03)
	_gk_bx(g, "orange", orange, Vector3(0.13, 0.12, 0.13), Vector3(-0.52, 0.9, -0.2), Vector3.ZERO, 0.03)
	for fi: int in 3:
		_gk_bx(g, "steel", steel, Vector3(0.025, 0.1, 0.025), Vector3(-0.56 + 0.04 * float(fi), 0.81, -0.24), Vector3(-15, 0, 0), 0.008)
	# Neck.
	_gk_cy(g, "gun", gun, 0.09, 0.14, Vector3(0, 1.79, 0))

	# --- Head pivot: helmet shell, wraparound visor, amber eyes, ball cap, ear defenders.
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.93, 0)
	torso.add_child(head)
	_gk_head = head
	var hg: Dictionary = {}
	_gk_bx(hg, "green", green, Vector3(0.38, 0.3, 0.34), Vector3.ZERO, Vector3.ZERO, 0.07)
	_gk_bx(hg, "visor", visor, Vector3(0.33, 0.11, 0.04), Vector3(0, 0.01, -0.165), Vector3.ZERO, 0.02)
	_gk_bx(hg, "gun", gun, Vector3(0.2, 0.07, 0.03), Vector3(0, -0.095, -0.165), Vector3.ZERO, 0.01)  # jaw grille
	_gk_cy(hg, "orange", orange, 0.205, 0.1, Vector3(0, 0.17, 0.0), Vector3.ZERO, 20, 0.03)
	_gk_bx(hg, "orange", orange, Vector3(0.34, 0.025, 0.17), Vector3(0, 0.135, -0.22), Vector3(-6, 0, 0), 0.01)
	_gk_cy(hg, "gun", gun, 0.025, 0.02, Vector3(0, 0.23, 0.0))  # cap button
	for s2: float in [-1.0, 1.0]:
		_gk_cy(hg, "orange", orange, 0.11, 0.1, Vector3(s2 * 0.23, 0.0, 0), Vector3(0, 0, 90), 18, 0.025)
		_gk_cy(hg, "glow_cyan", cyan, 0.055, 0.02, Vector3(s2 * 0.285, 0.0, 0), Vector3(0, 0, 90), 14, 0.004)
		_gk_bx(hg, "gun", gun, Vector3(0.035, 0.24, 0.05), Vector3(s2 * 0.25, 0.13, 0), Vector3(0, 0, -s2 * 10.0), 0.01)
	_gk_bx(hg, "gun", gun, Vector3(0.44, 0.035, 0.05), Vector3(0, 0.245, 0), Vector3.ZERO, 0.012)
	_gk_sg(hg, "steel", steel, Vector3(0.14, 0.2, 0.08), Vector3(0.17, 0.5, 0.12), 0.012, 6)  # antenna
	_gk_cy(hg, "glow_cyan", cyan, 0.022, 0.04, Vector3(0.17, 0.51, 0.12), Vector3.ZERO, 8, 0.006)
	_gk_dc(hg, "vent", Vector2(0.18, 0.05), Vector3(0, -0.095, -0.182), Vector3(0, 180, 0))
	_gk_flush(head, hg, "gk_head")
	KitScript.add_eyes(head, [Vector3(-0.075, 0.012, -0.19), Vector3(0.075, 0.012, -0.19)], Color(1.0, 0.72, 0.12), 0.034, Vector3(0, 0, -1), true, false)
	var eye := Marker3D.new()
	eye.name = "Socket_Eye"
	eye.position = Vector3(0.0, 0.01, -0.2)
	head.add_child(eye)

	# --- Backpack leaf-blower turbine (round housing = silhouette from behind)
	_gk_bx(g, "gun", gun, Vector3(0.05, 0.86, 0.06), Vector3(-0.3, 1.4, 0.26), Vector3.ZERO, 0.015)
	_gk_bx(g, "gun", gun, Vector3(0.05, 0.86, 0.06), Vector3(0.3, 1.4, 0.26), Vector3.ZERO, 0.015)
	for cy2: float in [1.06, 1.76]:
		_gk_bx(g, "gun", gun, Vector3(0.64, 0.05, 0.06), Vector3(0, cy2, 0.26), Vector3.ZERO, 0.015)
	_gk_cy(g, "orange", orange, 0.42, 0.3, Vector3(0, 1.46, 0.45), Vector3(90, 0, 0), 28, 0.05)
	_gk_cy(g, "gun", gun, 0.375, 0.04, Vector3(0, 1.46, 0.6), Vector3(90, 0, 0), 28, 0.008)  # inner duct
	_gk_cy(g, "gun", gun, 0.44, 0.06, Vector3(0, 1.46, 0.31), Vector3(90, 0, 0), 28, 0.02)  # mount flange
	for gi: int in 4:
		_gk_bx(g, "steel", steel, Vector3(0.8, 0.025, 0.02), Vector3(0, 1.46, 0.665), Vector3(0, 0, 45.0 * float(gi)), 0.006)  # guard spokes
	_gk_cy(g, "steel", steel, 0.08, 0.06, Vector3(0, 1.46, 0.665), Vector3(90, 0, 0), 14, 0.015)
	_gk_dc(g, "warning", Vector2(0.15, 0.15), Vector3(0.0, 1.81, 0.48), Vector3(-90, 0, 0))
	_gk_dc(g, "hazard", Vector2(0.4, 0.06), Vector3(0, 1.17, 0.452), Vector3.ZERO)
	# Engine block + pull-start + exhaust.
	_gk_bx(g, "gun", gun, Vector3(0.46, 0.22, 0.26), Vector3(0, 1.0, 0.36), Vector3.ZERO, 0.04)
	_gk_dc(g, "vent", Vector2(0.3, 0.12), Vector3(0, 1.0, 0.492), Vector3.ZERO)
	_gk_bx(g, "orange", orange, Vector3(0.1, 0.04, 0.04), Vector3(0.3, 1.12, 0.5), Vector3.ZERO, 0.012)
	_gk_sg(g, "steel", steel, Vector3(-0.3, 1.66, 0.42), Vector3(-0.32, 1.98, 0.38), 0.035, 10)
	_gk_cy(g, "gun", gun, 0.045, 0.05, Vector3(-0.32, 2.0, 0.38), Vector3(-10, 0, 0), 10, 0.01)
	# Flexible ribbed hose: turbine outlet -> under the arm.
	var hp0 := Vector3(0.36, 1.18, 0.42)
	var hp1 := Vector3(0.56, 1.02, 0.24)
	var hp2 := Vector3(0.56, 1.04, 0.0)
	_gk_sg(g, "rubber", rubber, hp0, hp1, 0.065)
	_gk_sg(g, "rubber", rubber, hp1, hp2, 0.065)
	for ri: int in 5:
		var t: float = float(ri + 1) / 6.0
		var rp: Vector3 = hp0.lerp(hp1, t) if t < 0.5 else hp1.lerp(hp2, (t - 0.5) * 2.0)
		var dir: Vector3 = (hp1 - hp0) if t < 0.5 else (hp2 - hp1)
		_gk_add(g, "gun", gun, KitScript.bevel_cyl(0.078, 0.03, 12, 0.008), _seg_xf(rp - dir.normalized() * 0.015, rp + dir.normalized() * 0.015))
	_gk_flush(torso, g, "gk_body")
	# Turbine fan (spins): 5 pitched blades + hub, emissive guard ring.
	_fan = Node3D.new()
	_fan.name = "Fan"
	_fan.position = Vector3(0, 1.46, 0.635)
	torso.add_child(_fan)
	var fg: Dictionary = {}
	for bi: int in 5:
		var a: float = TAU * float(bi) / 5.0
		var bas := Basis(Vector3.BACK, a) * Basis(Vector3.UP, deg_to_rad(28.0))
		_gk_add(fg, "steel", steel, KitScript.bevel_box(Vector3(0.11, 0.3, 0.012), 0.004), Transform3D(bas, Vector3(-sin(a), cos(a), 0.0) * 0.2))
	_gk_cy(fg, "steel", steel, 0.07, 0.05, Vector3.ZERO, Vector3(90, 0, 0), 12, 0.015)
	_gk_flush(_fan, fg, "gk_fan")
	var neon_ring := MeshInstance3D.new()
	neon_ring.name = "TurbineRing"
	var tmr: TorusMesh = _gk_mesh_cache.get("ring") as TorusMesh
	if tmr == null:
		tmr = TorusMesh.new()
		tmr.inner_radius = 0.39
		tmr.outer_radius = 0.43
		tmr.rings = 28
		tmr.ring_segments = 6
		_gk_mesh_cache["ring"] = tmr
	neon_ring.mesh = tmr
	neon_ring.material_override = cyan
	neon_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	neon_ring.rotation.x = PI * 0.5
	neon_ring.position = Vector3(0, 1.46, 0.6)
	torso.add_child(neon_ring)
	# Fuel tank (weakpoint, pulsing red) slung under the turbine.
	_fuel_mat = StandardMaterial3D.new()
	_fuel_mat.albedo_color = COL_FUEL
	_fuel_mat.emission_enabled = true
	_fuel_mat.emission = COL_FUEL
	_fuel_mat.emission_energy_multiplier = 3.0
	_fuel_mat.roughness = 0.2
	_fuel_mat.metallic = 0.3
	_fuel_mat.clearcoat_enabled = true
	KitScript.mi(torso, KitScript.bevel_cyl(0.13, 0.46, 18, 0.04), _fuel_mat, Vector3(0, 0.96, 0.56), Vector3(0, 0, 90), "FuelTank")
	var wp := Marker3D.new()
	wp.name = "Socket_Weakpoint"
	wp.position = Vector3(0.0, 0.96, 0.56)
	wp.set_meta(&"weakpoint_radius", 0.26)
	wp.set_meta(&"weakpoint_multiplier", FUEL_WEAKPOINT_MULT)
	wp.set_meta(&"weakpoint_id", &"fuel_tank")
	torso.add_child(wp)
	# Stencils.
	KitScript.decal_text(torso, GK_SERIAL, Vector3(-0.2, 1.55, -0.256), Vector3(0, 180, 0), 40, KitScript.STENCIL_WHITE, 0.0022)
	KitScript.decal_text(torso, "GROUNDS CREW", Vector3(0.0, 1.31, -0.256), Vector3(0, 180, 0), 30, Color(0.08, 0.1, 0.05), 0.0022)
	KitScript.decal_text(torso, "LEAF-MAX 9000", Vector3(0.425, 1.46, 0.46), Vector3(0, 90, 0), 28, Color(0.1, 0.05, 0.02), 0.0022)

	# --- Right "hose nozzle arm": mechanical arm gripping the long blower tube (sways / braces).
	var arm := Node3D.new()
	arm.name = "NozzleArm"
	arm.position = Vector3(0.47, 1.58, 0.0)
	torso.add_child(arm)
	_gk_arm = arm
	var ag: Dictionary = {}
	var elbow := Vector3(0.06, -0.3, -0.1)
	var wrist := Vector3(0.05, -0.44, -0.42)
	_gk_sg(ag, "gun", gun, Vector3.ZERO, elbow, 0.06)
	_gk_cy(ag, "gun", gun, 0.07, 0.15, elbow, Vector3(0, 0, 90))
	_gk_add(ag, "green", green, KitScript.bevel_box(Vector3(0.14, 0.14, 0.3), 0.03), Transform3D(Basis(Quaternion(Vector3.FORWARD, (wrist - elbow).normalized())), (elbow + wrist) * 0.5))
	_gk_bx(ag, "orange", orange, Vector3(0.14, 0.13, 0.14), wrist + Vector3(0, -0.02, -0.04), Vector3.ZERO, 0.03)
	# Blower tube: rear coupling -> nozzle, ribbed, with flared steel tip.
	var t0 := Vector3(0.09, -0.54, 0.0)
	var t1 := Vector3(0.02, -0.5, -1.0)
	_gk_sg(ag, "orange", orange, t0, t1, 0.062, 14)
	for k: int in 6:
		var rp2: Vector3 = t0.lerp(t1, 0.08 + 0.15 * float(k))
		var dd: Vector3 = (t1 - t0).normalized()
		_gk_add(ag, "gun", gun, KitScript.bevel_cyl(0.074, 0.028, 14, 0.008), _seg_xf(rp2 - dd * 0.014, rp2 + dd * 0.014))
	_gk_add(ag, "steel", steel, KitScript.bevel_cyl(0.082, 0.12, 14, 0.02), _seg_xf(t1 + Vector3(0, 0, 0.1), t1 - Vector3(0, 0, 0.02)))
	_gk_add(ag, "gun", gun, KitScript.bevel_box(Vector3(0.05, 0.12, 0.08), 0.015), _xf(Vector3(0.06, -0.44, -0.38)))  # trigger grip
	_gk_dc(ag, "hazard", Vector2(0.13, 0.05), Vector3(0.02, -0.435, -0.78), Vector3(-90, 0, 0))
	_gk_flush(arm, ag, "gk_arm")
	_nozzle = Node3D.new()
	_nozzle.name = "Nozzle"
	_nozzle.position = t1
	arm.add_child(_nozzle)
	_nozzle_mat = StandardMaterial3D.new()
	_nozzle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_nozzle_mat.albedo_color = Color(0.4, 1.0, 0.95)
	_nozzle_mat.emission_enabled = true
	_nozzle_mat.emission = Color(0.4, 1.0, 0.95)
	_nozzle_mat.emission_energy_multiplier = 2.0
	var tip: MeshInstance3D = KitScript.mi(_nozzle, KitScript.bevel_cyl(0.066, 0.04, 14, 0.008), _nozzle_mat, Vector3(0.0, 0.0, -0.035), Vector3(90, 0, 0), "NozzleGlow")
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	_nozzle.add_child(muzzle)

	# --- Damage rig (smoke from the turbine when hurt, sparks when critical)
	_gk_dmg_rig = KitScript.add_damage_rig(torso, 1.5, 0.3)
	set_meta(&"rig_driven_locally", true)  # EnemyBase central rig drive skips this robot
	_gk_dmg_rig.position = Vector3(0, 1.55, 0.4)

	# --- Wind particles (all peers; toggled by synced net_aux)
	_streaks = CPUParticles3D.new()
	_streaks.name = "WindStreaks"
	_streaks.amount = 70
	_streaks.lifetime = 0.6
	_streaks.direction = Vector3(0.0, 0.0, -1.0)
	_streaks.spread = GUST_HALF_ANGLE_DEG * 0.9
	_streaks.flatness = 0.55
	_streaks.initial_velocity_min = 16.0
	_streaks.initial_velocity_max = 22.0
	_streaks.gravity = Vector3.ZERO
	_streaks.damping_min = 4.0
	_streaks.damping_max = 8.0
	_streaks.particle_flag_align_y = true
	var sm := BoxMesh.new()
	sm.size = Vector3(0.025, 0.9, 0.025)
	sm.material = EnemyFXScript.neon_material(Color(0.7, 1.0, 0.97, 0.7), 2.5, true)
	_streaks.mesh = sm
	_streaks.local_coords = false
	_streaks.emitting = false
	_nozzle.add_child(_streaks)
	_leaves = CPUParticles3D.new()
	_leaves.name = "Leaves"
	_leaves.amount = 40
	_leaves.lifetime = 1.1
	_leaves.direction = Vector3(0.0, 0.15, -1.0)
	_leaves.spread = GUST_HALF_ANGLE_DEG
	_leaves.initial_velocity_min = 7.0
	_leaves.initial_velocity_max = 12.0
	_leaves.gravity = Vector3(0.0, -2.0, 0.0)
	_leaves.angular_velocity_min = -540.0
	_leaves.angular_velocity_max = 540.0
	_leaves.scale_amount_min = 0.7
	_leaves.scale_amount_max = 1.3
	_leaves.color_initial_ramp = _leaf_ramp()
	var lm := QuadMesh.new()
	lm.size = Vector2(0.12, 0.08)
	var lmat := StandardMaterial3D.new()
	lmat.vertex_color_use_as_albedo = true
	lmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	lm.material = lmat
	_leaves.mesh = lm
	_leaves.local_coords = false
	_leaves.emitting = false
	_nozzle.add_child(_leaves)
	return root


func _leaf_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(0.95, 0.55, 0.1))
	g.set_color(1, Color(0.85, 0.2, 0.05))
	g.add_point(0.5, Color(0.9, 0.8, 0.15))
	return g
