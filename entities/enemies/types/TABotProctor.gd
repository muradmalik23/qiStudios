extends "res://entities/enemies/EnemyBase.gd"
## TA-BOT PROCTOR (registry id `ta_bot`). GDD §3 #6: hovering teaching-assistant robot, support/shielder.
## 160/150 HP, 5 m/s, BB 45. Kill it first.
## - Shield bubble: 6 m dome; every 8 s allies inside get +100 shield (host; refreshes, does not stack past +100).
## - "Grading" beam: 1.2 s red-pen laser telegraph, then a hitscan that marks the player "graded"
##   (+20% damage taken for 6 s) via player.apply_status(&"graded", {mult=1.2, sec=6}) when available.
##   Every graded hit slams a red holo "F" stamp over the victim.
## - Weakpoint: red-pen antenna through the mortarboard (2.0x, emissive).
## Script-only (EnemyRegistry instances it with .new()); visuals + collision are procedural.

const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")

const HOVER_HEIGHT_M: float = 1.0
const BUBBLE_RADIUS_M: float = 6.0
const BUBBLE_CENTER_Y: float = 0.9
const PULSE_INTERVAL_SEC: float = 8.0
const PULSE_SHIELD: float = 100.0
const BEAM_RANGE_M: float = 32.0
const BEAM_CHARGE_SEC: float = 1.2
const BEAM_COOLDOWN_SEC: float = 7.0
const BEAM_DAMAGE: float = 6.0
const BEAM_AIM_TRACK_MPS: float = 6.0
const GRADED_MULT: float = 1.2
const GRADED_SEC: float = 6.0
const KEEP_AWAY_M: float = 10.0
const ENGAGE_M: float = 18.0
const ALLY_SCAN_M: float = 25.0
const ALLY_STICK_M: float = 3.0

## net_aux bits (synced; clients animate from these)
const AUX_BUBBLE: int = 1
const AUX_CHARGING: int = 2

const COL_HULL := Color(0.88, 0.88, 0.85)
const COL_DARK := Color(0.07, 0.07, 0.09)
const COL_GOLD := Color(1.0, 0.78, 0.3)
const COL_CYAN := Color(0.3, 0.85, 1.0)
const COL_RED := Color(1.0, 0.1, 0.08)
const COL_SCREEN := Color(0.25, 1.0, 0.55)

var _pulse_t: float = 2.0
var _beam_cd: float = 3.0
var _charging: bool = false
const BEAM_LOCK_SEC: float = 0.4
var _aim_locked: bool = false
var _charge_t: float = 0.0
var _aim_point: Vector3 = Vector3.ZERO
var _beam_target: Node3D = null
var _ground_y: float = NAN
var _ground_t: float = 0.0
var _anchor: Vector3 = Vector3.INF
var _anchor_t: float = 0.0
var _showcase: bool = false

## Host counters (tests / debugging)
var pulses_done: int = 0
var graded_hits: int = 0
var stamps_shown: int = 0

# Visual parts
var _body: Node3D = null
var _bubble: MeshInstance3D = null
var _bubble_mat: ShaderMaterial = null
var _pen_mat: StandardMaterial3D = null
var _pen_light: OmniLight3D = null
var _antenna_mat: StandardMaterial3D = null
var _tassel: Node3D = null
var _flame: MeshInstance3D = null
var _vis_t: float = 0.0
var _bubble_flash: float = 0.0


func _init() -> void:
	super._init()
	enemy_type = &"ta_bot"
	registry_id = &"ta_bot"
	enemy_display_name = "TA-Bot Proctor"
	max_hp = 160.0
	max_shield = 150.0
	move_speed = 5.0
	preferred_range = 14.0
	bounty_credits = 45
	default_weakpoint_multiplier = 2.0
	taunt_pool = &"robot_ta"
	taunt_cooldown_sec = 15.0
	use_gravity = false


func _ready() -> void:
	# Build visuals + collision BEFORE super._ready() so the base adopts them and registers
	# Socket_Weakpoint (red-pen antenna, 2.0x).
	_build_collision()
	visual_root = _build_ta_visual()
	add_child(visual_root)
	super._ready()


# ==============================================================================
# Host simulation
# ==============================================================================

func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	if not is_dead and is_finite(delta) and delta > 0.0 and is_inside_tree():
		_hover(minf(delta, 0.1))
	super._physics_process(delta)
	if is_dead or not is_finite(delta):
		return
	var dt: float = minf(delta, 0.1)
	var stunned: bool = is_emp_stunned() or is_staggered() or (is_brittle_frozen() and brittle_frozen_speed_scale <= 0.0)
	if stunned and _charging:
		_cancel_charge()
	if not stunned:
		_pulse_t -= dt
		if _pulse_t <= 0.0:
			_pulse_t = PULSE_INTERVAL_SEC
			_shield_pulse()
	_publish_aux(stunned)
	_animate(dt)


func _hover(dt: float) -> void:
	_ground_t -= dt
	if _ground_t <= 0.0 or is_nan(_ground_y):
		_ground_t = 0.12
		var gy: float = _probe_ground()
		if is_finite(gy):
			_ground_y = gy
	if is_nan(_ground_y):
		return
	var want: float = _ground_y + HOVER_HEIGHT_M
	velocity.y = clampf((want - global_position.y) * 4.0, -5.0, 5.0)


func _probe_ground() -> float:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return NAN
	var from: Vector3 = global_position + Vector3(0.0, 0.5, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -40.0, 0.0), PhysicsLayersScript.WORLD_STATIC, [get_rid()])
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	return (hit["position"] as Vector3).y


func _ai_tick(dt: float, target: Node3D) -> void:
	_beam_cd = maxf(0.0, _beam_cd - dt)
	_anchor_t -= dt
	if _anchor_t <= 0.0:
		_anchor_t = 0.5
		_anchor = _ally_anchor()
	var my: Vector3 = global_position
	var spd: float = get_effective_move_speed()
	var move: Vector3 = Vector3.ZERO
	if _anchor.is_finite():
		var to_a: Vector3 = Vector3(_anchor.x - my.x, 0.0, _anchor.z - my.z)
		if to_a.length() > ALLY_STICK_M:
			move += to_a.normalized()
	if target == null or not is_instance_valid(target):
		if _charging:
			_cancel_charge()
		_apply_move(move, spd, dt)
		return
	var tp: Vector3 = target.global_position
	var flat_to: Vector3 = Vector3(tp.x - my.x, 0.0, tp.z - my.z)
	var dist: float = flat_to.length()
	var to_dir: Vector3 = flat_to / dist if dist > 0.01 else Vector3.FORWARD
	safe_look_at_horizontal(tp, dt, 5.0)
	if not _anchor.is_finite() and dist > ENGAGE_M:
		move += to_dir
	if dist < KEEP_AWAY_M:
		move -= to_dir * 1.3  # proctors keep their distance
	_apply_move(move, spd * (0.5 if _charging else 1.0), dt)

	if _charging:
		_charge_t += dt
		if _charge_t < BEAM_CHARGE_SEC - BEAM_LOCK_SEC:
			_aim_point = _aim_point.move_toward(_chest_of(target), BEAM_AIM_TRACK_MPS * dt)
		elif not _aim_locked:
			# Lock the aim for the last 0.4 s and redraw the telegraph exactly where the shot will go.
			_aim_locked = true
			telegraph_line(get_muzzle_position(), _aim_point, BEAM_LOCK_SEC + 0.05, COL_RED, 0.024)
		if target != _beam_target:
			_cancel_charge()
		elif _charge_t >= BEAM_CHARGE_SEC:
			_fire_beam()
	elif _beam_cd <= 0.0 and dist <= BEAM_RANGE_M and has_static_los_to_target(target):
		_start_charge(target)


func _apply_move(move: Vector3, spd: float, dt: float) -> void:
	var m: Vector3 = move
	m.y = 0.0
	if m.length_squared() > 0.0001:
		m = m.normalized() * spd
	velocity.x = move_toward(velocity.x, m.x, 10.0 * dt)
	velocity.z = move_toward(velocity.z, m.z, 10.0 * dt)


func _ally_anchor() -> Vector3:
	if not is_inside_tree():
		return Vector3.INF
	var my: Vector3 = global_position
	var sum: Vector3 = Vector3.ZERO
	var n: int = 0
	# CPU: shared EnemyBase spatial grid instead of an "enemies" group scan.
	for e: Node in eb_nearby_enemies(my, ALLY_SCAN_M, _ta_nb, self):
		if not _is_ally(e):
			continue
		var p: Vector3 = (e as Node3D).global_position
		if my.distance_to(p) <= ALLY_SCAN_M:
			sum += p
			n += 1
	return sum / float(n) if n > 0 else Vector3.INF


var _ta_nb: Array = []


func _is_ally(e: Node) -> bool:
	if e == self or e == null or not is_instance_valid(e) or not (e is Node3D):
		return false
	if "is_dead" in e and _as_bool(e.get("is_dead")):
		return false
	var f: Variant = e.get("faction") if "faction" in e else &"robot"
	return f == faction


func _chest_of(target: Node3D) -> Vector3:
	return target.global_position + Vector3(0.0, 1.1, 0.0)


func _start_charge(target: Node3D) -> void:
	_charging = true
	_charge_t = 0.0
	_beam_target = target
	_aim_point = _chest_of(target)
	set_ai_state(AIState.TELEGRAPH, BEAM_CHARGE_SEC + 0.2)
	_aim_locked = false
	var from: Vector3 = get_muzzle_position()
	telegraph_line(from, _aim_point, BEAM_CHARGE_SEC - BEAM_LOCK_SEC, COL_RED, 0.016)
	net_sfx(&"enemy_laser_charge", from, -3.0)
	try_taunt(&"attack", 0.45)


func _cancel_charge() -> void:
	_charging = false
	_charge_t = 0.0
	_beam_target = null
	_beam_cd = 1.5
	if ai_state == AIState.TELEGRAPH:
		set_ai_state(AIState.CHASE)


func _fire_beam() -> void:
	var from: Vector3 = get_muzzle_position()
	var dir: Vector3 = (_aim_point - from)
	var length: float = dir.length()
	_charging = false
	_charge_t = 0.0
	_beam_target = null
	_beam_cd = BEAM_COOLDOWN_SEC
	set_ai_state(AIState.ATTACK, 0.35)
	if length < 0.05:
		return
	dir /= length
	var to: Vector3 = from + dir * minf(BEAM_RANGE_M, length + 3.0)
	var hit: Node = fire_hitscan(from, to, BEAM_DAMAGE, {"color": COL_RED, "width": 0.07, "dmg_type": &"laser"})
	if hit == null or not is_instance_valid(hit):
		return
	_grade(hit)


## Host: mark the victim "graded" (+20% dmg taken, 6 s) if the player supports it; always stamp an F.
func _grade(victim: Node) -> void:
	if victim.has_method(&"apply_status"):
		victim.call(&"apply_status", &"graded", {"mult": GRADED_MULT, "sec": GRADED_SEC})
	graded_hits += 1
	var at: Vector3 = (victim as Node3D).global_position + Vector3(0.0, 2.3, 0.0) if victim is Node3D else global_position
	net_fx(&"ta_stamp", at, Vector3.ZERO, 1.6)
	try_taunt(&"attack", 0.5)


## Host: +100 shield to every ally inside the bubble (refresh up to base + 100; never stacks higher).
func _shield_pulse() -> int:
	if not is_inside_tree() or is_dead:
		return 0
	var c: Vector3 = global_position + Vector3(0.0, BUBBLE_CENTER_Y, 0.0)
	var n: int = 0
	for e: Node in frame_enemies(get_tree()):
		if not _is_ally(e) or not ("shield" in e) or not ("max_shield" in e):
			continue
		# No boss buffs (e.g. Phantom P3 adds) and no TA-on-TA shield stacking.
		if ("is_boss" in e and _as_bool(e.get("is_boss"))) or ("enemy_type" in e and e.get("enemy_type") == &"ta_bot"):
			continue
		var p: Vector3 = (e as Node3D).global_position
		if Vector2(p.x - c.x, p.z - c.z).length() > BUBBLE_RADIUS_M or absf(p.y - c.y) > BUBBLE_RADIUS_M:
			continue
		if not e.has_meta(&"ta_base_max_shield"):
			e.set_meta(&"ta_base_max_shield", float(e.get("max_shield")))
		var cap: float = float(e.get_meta(&"ta_base_max_shield")) + PULSE_SHIELD
		var new_max: float = maxf(float(e.get("max_shield")), cap)
		e.set("max_shield", new_max)
		e.set("shield", minf(float(e.get("shield")) + PULSE_SHIELD, cap))
		n += 1
	pulses_done += 1
	net_fx(&"ta_pulse", c, Vector3.ZERO, float(n))
	if n > 0:
		net_sfx(&"shield_up", c, -4.0)
	return n


func _publish_aux(stunned: bool) -> void:
	var a: int = 0
	if not stunned or _showcase:
		a |= AUX_BUBBLE
	if _charging or _showcase:
		a |= AUX_CHARGING
	net_aux = a


# ==============================================================================
# FX (all peers)
# ==============================================================================

func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"ta_stamp":
			_spawn_stamp(a, f)
		&"ta_pulse":
			_spawn_pulse_ring(a)
			_bubble_flash = 1.0
		_:
			super._play_fx(kind, a, b, f, s)


func _fx_host() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().current_scene if get_tree().current_scene != null else get_tree().root


## Red holographic "F" that slams down over the graded player, with a ring and a tiny "SEE ME".
func _spawn_stamp(pos: Vector3, hold_sec: float) -> void:
	var host: Node = _fx_host()
	if host == null:
		return
	stamps_shown += 1
	var root := Node3D.new()
	root.name = "VfxGradeStamp"
	host.add_child(root)
	root.global_position = pos
	var lbl := Label3D.new()
	lbl.text = "F"
	lbl.font_size = 220
	lbl.outline_size = 28
	lbl.pixel_size = 0.006
	lbl.modulate = Color(1.0, 0.12, 0.1, 0.95)
	lbl.outline_modulate = Color(0.35, 0.0, 0.0, 0.9)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.shaded = false
	root.add_child(lbl)
	var sub := Label3D.new()
	sub.text = "SEE ME"
	sub.font_size = 54
	sub.outline_size = 10
	sub.pixel_size = 0.004
	sub.position = Vector3(0.0, -0.55, 0.0)
	sub.modulate = Color(1.0, 0.3, 0.25, 0.95)
	sub.outline_modulate = Color(0.3, 0.0, 0.0, 0.9)
	sub.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sub.no_depth_test = true
	root.add_child(sub)
	var ring := MeshInstance3D.new()
	ring.name = "VfxStampRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.5
	tm.outer_radius = 0.58
	tm.rings = 32
	tm.ring_segments = 4
	ring.mesh = tm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.material_override = EnemyFXScript.neon_material(COL_RED, 4.0)
	ring.rotation.x = PI * 0.5
	root.add_child(ring)
	root.scale = Vector3.ONE * 2.6
	var tw: Tween = root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(0.2, hold_sec))
	tw.tween_property(lbl, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(sub, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(root, "scale", Vector3.ONE * 1.3, 0.35)
	tw.tween_callback(root.queue_free)


func _spawn_pulse_ring(center: Vector3) -> void:
	var host: Node = _fx_host()
	if host == null:
		return
	var ring := MeshInstance3D.new()
	ring.name = "VfxPulseRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.93
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 4
	ring.mesh = tm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.material_override = EnemyFXScript.neon_material(COL_CYAN, 4.0)
	host.add_child(ring)
	ring.global_position = center + Vector3(0.0, -0.6, 0.0)
	ring.scale = Vector3.ONE * 0.4
	var tw: Tween = ring.create_tween()
	tw.tween_property(ring, "scale", Vector3.ONE * BUBBLE_RADIUS_M, 0.45).set_ease(Tween.EASE_OUT)
	tw.tween_callback(ring.queue_free)


func _death_scrap_color() -> Color:
	return COL_GOLD


func _on_death_presented(_was_weakpoint_kill: bool) -> void:
	if _bubble != null and is_instance_valid(_bubble):
		_bubble.visible = false
	if _pen_light != null:
		_pen_light.light_energy = 0.0


# ==============================================================================
# Visual animation (host post-tick + clients)
# ==============================================================================

func _client_visual_tick(delta: float) -> void:
	_animate(delta)


func _animate(dt: float) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	_vis_t += dt
	var aux: int = net_aux
	var bubble_on: bool = (aux & AUX_BUBBLE) != 0
	var charging: bool = (aux & AUX_CHARGING) != 0
	if _body != null:
		_body.position.y = sin(_vis_t * 1.7) * 0.07
		_body.rotation.z = sin(_vis_t * 1.1) * 0.04
	if _tassel != null:
		_tassel.rotation.x = sin(_vis_t * 2.3) * 0.35 + clampf(Vector2(velocity.x, velocity.z).length() * 0.06, 0.0, 0.5)
		_tassel.rotation.z = sin(_vis_t * 1.7 + 0.8) * 0.2
	_bubble_flash = maxf(0.0, _bubble_flash - dt * 2.0)
	if _bubble != null:
		_bubble.visible = bubble_on and not is_dead
		_bubble.scale = Vector3.ONE * (1.0 + sin(_vis_t * 2.0) * 0.012 + _bubble_flash * 0.04)
	if _bubble_mat != null:
		_bubble_mat.set_shader_parameter(&"intensity", 0.45 + _bubble_flash * 1.2)
		_bubble_mat.set_shader_parameter(&"hit_flash", _bubble_flash * 0.25)
	var pulse: float = absf(sin(_vis_t * 18.0))
	if _pen_mat != null:
		_pen_mat.emission_energy_multiplier = (6.0 + pulse * 6.0) if charging else 2.5
	if _pen_light != null:
		_pen_light.light_energy = (1.4 + pulse * 0.9) if charging else 0.5
	if _antenna_mat != null:
		_antenna_mat.emission_energy_multiplier = 3.5 + sin(_vis_t * 4.0) * 1.0
	if _flame != null:
		_flame.scale = Vector3(1.0, 0.85 + absf(sin(_vis_t * 23.0)) * 0.3, 1.0)
	_animate_detail(dt, bubble_on)


## Hold the most characteristic state: bubble up, pen laser charging at a student, holo "F" stamp.
func debug_showcase() -> void:
	_showcase = true
	net_aux = AUX_BUBBLE | AUX_CHARGING
	_bubble_flash = 0.25
	for i in 6:
		_animate(1.0 / 60.0)
	if not is_inside_tree():
		return
	var from: Vector3 = get_muzzle_position()
	var aim: Vector3 = global_position + global_transform.basis * Vector3(-2.0, -0.4, -6.0)
	telegraph_line(from, aim, 60.0, COL_RED, 0.024)
	_spawn_stamp(aim + Vector3(0.0, 1.0, 0.0), 60.0)


# ==============================================================================
# Procedural build
# ==============================================================================

func _build_collision() -> void:
	var cs := CollisionShape3D.new()
	cs.name = "BodyCollisionShape"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.55
	cap.height = 1.9
	cs.shape = cap
	cs.position = Vector3(0.0, 1.05, 0.0)
	add_child(cs)


# ------------------------------------------------------------------------------
# R1 detail pass: kit bevel meshes merged per material (cached once per process),
# shared kit PBR materials, decals/stencils, kit eyes, damage rig, hex shield
# emitter, idle micro-motion. Per-instance mats ONLY for state-animated parts
# (pen tip, antenna tip, shield bubble).
# ------------------------------------------------------------------------------
const DetailKit = preload("res://entities/enemies/EnemyMeshKit.gd")
static var _r1_cache: Dictionary = {}
var _damage_rig: Node3D = null
var _hex_emitter: Node3D = null
var _holo: Node3D = null


static func _xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)), pos)


## Transform placing a +Y-aligned part centred between a and b.
static func _seg_xf(a: Vector3, b: Vector3) -> Transform3D:
	var d: Vector3 = b - a
	var bas := Basis()
	if d.length_squared() > 1e-8:
		var up: Vector3 = d.normalized()
		var axis: Vector3 = Vector3.UP.cross(up)
		if axis.length_squared() > 1e-8:
			bas = Basis(axis.normalized(), Vector3.UP.angle_to(up))
		elif up.y < 0.0:
			bas = Basis(Vector3.RIGHT, PI)
	return Transform3D(bas, (a + b) * 0.5)


static func _bp(size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, bevel: float = 0.02) -> Array:
	return [DetailKit.bevel_box(size, bevel), _xf(pos, rot_deg)]


static func _cp(r: float, h: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, segs: int = 14, bevel: float = 0.01) -> Array:
	return [DetailKit.bevel_cyl(r, h, segs, bevel), _xf(pos, rot_deg)]


static func _seg_box(a: Vector3, b: Vector3, w: float, d: float) -> Array:
	return [DetailKit.bevel_box(Vector3(w, a.distance_to(b) + w * 0.5, d), minf(w, d) * 0.25), _seg_xf(a, b)]


static func _cone(r_top: float, r_bot: float, h: float, segs: int = 12) -> CylinderMesh:
	var key := "cone|%.3f|%.3f|%.3f|%d" % [r_top, r_bot, h, segs]
	if _r1_cache.has(key):
		return _r1_cache[key]
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	_r1_cache[key] = c
	return c


static func _ball(r: float, segs: int = 12) -> SphereMesh:
	var key := "ball|%.3f|%d" % [r, segs]
	if _r1_cache.has(key):
		return _r1_cache[key]
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = maxi(4, segs / 2)
	_r1_cache[key] = s
	return s


## Merge the builder's [[mesh, Transform3D], ...] into ONE cached ArrayMesh (built once per process).
static func _merged(key: String, builder: Callable) -> ArrayMesh:
	if _r1_cache.has(key):
		return _r1_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in builder.call():
		var pm: Mesh = p[0]
		for si in pm.get_surface_count():
			# De-index first: mixing indexed primitives with the kit's flat meshes drops geometry.
			var flat := SurfaceTool.new()
			flat.create_from(pm, si)
			flat.deindex()
			st.append_from(flat.commit(), 0, p[1] as Transform3D)
	var m: ArrayMesh = st.commit()
	_r1_cache[key] = m
	return m


static func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, nm: String = "") -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if not nm.is_empty():
		m.name = nm
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	parent.add_child(m)
	return m


static func _glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


const ANT_POS := Vector3(-0.2, 1.86, 0.12)
const ANT_ROT := Vector3(0.18, 0.0, 0.22)
const BOARD_TILT := 4.6  # deg, rakish mortarboard
const ARM_SH := 0.52


static func _ant_xf(local: Transform3D) -> Transform3D:
	return Transform3D(Basis.from_euler(ANT_ROT), ANT_POS) * local


func _build_ta_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	_body = Node3D.new()
	_body.name = "Body"
	root.add_child(_body)

	var dark: StandardMaterial3D = DetailKit.mat_gunmetal()
	var hull: StandardMaterial3D = DetailKit.mat_paint(COL_HULL, 0.3, 0.1, true)  # exam-room white, clearcoat
	var red: StandardMaterial3D = DetailKit.mat_paint(Color(0.78, 0.06, 0.05), 0.28, 0.15, true)
	var gold_em: StandardMaterial3D = DetailKit.mat_emissive(COL_GOLD, 3.0)
	var cyan_em: StandardMaterial3D = DetailKit.mat_emissive(COL_CYAN, 4.5)

	# --- Gunmetal chassis: stepped thruster nacelle + 3 stabiliser fins, hex collar, neck,
	#     ear pods, mortarboard cap, shoulder joints, upper arms.
	_mi(_body, _merged("ta_dark", func() -> Array:
		var p: Array = [
			_cp(0.3, 0.12, Vector3(0.0, 0.25, 0.0), Vector3.ZERO, 20, 0.03),
			_cp(0.21, 0.14, Vector3(0.0, 0.12, 0.0), Vector3.ZERO, 18, 0.025),
			_cp(0.32, 0.07, Vector3(0.0, 1.2, 0.0), Vector3.ZERO, 6, 0.015),  # hex collar
			_cp(0.08, 0.2, Vector3(0.0, 1.27, 0.0), Vector3.ZERO, 12, 0.01),
			_bp(Vector3(0.07, 0.22, 0.22), Vector3(-0.31, 1.5, 0.0), Vector3.ZERO, 0.025),
			_bp(Vector3(0.07, 0.22, 0.22), Vector3(0.31, 1.5, 0.0), Vector3.ZERO, 0.025),
			_cp(0.012, 0.22, Vector3(0.33, 1.68, 0.05), Vector3(0.0, 0.0, -12.0), 6, 0.003),  # ear whip antenna
			_bp(Vector3(0.52, 0.13, 0.48), Vector3(0.0, 1.76, 0.0), Vector3.ZERO, 0.03),
			_bp(Vector3(0.86, 0.04, 0.86), Vector3(0.0, 1.84, 0.0), Vector3(0.0, 0.0, BOARD_TILT), 0.012),
		]
		for i in 3:
			var a: float = TAU * float(i) / 3.0 + PI / 3.0
			p.append(_bp(Vector3(0.04, 0.3, 0.2), Vector3(sin(a) * 0.29, 0.16, cos(a) * 0.29), Vector3(0.0, rad_to_deg(a), 0.0), 0.015))
		for sx: float in [-1.0, 1.0]:
			p.append(_bp(Vector3(0.17, 0.17, 0.17), Vector3(ARM_SH * sx, 1.02, 0.0), Vector3.ZERO, 0.05))
			p.append(_seg_box(Vector3(ARM_SH * sx, 1.0, 0.0), Vector3(0.6 * sx, 0.8, -0.2), 0.09, 0.1))
			p.append(_bp(Vector3(0.11, 0.11, 0.11), Vector3(0.6 * sx, 0.8, -0.2), Vector3.ZERO, 0.03))
			p.append(_bp(Vector3(0.1, 0.1, 0.12), Vector3(0.6 * sx, 0.85, -0.44), Vector3.ZERO, 0.03))  # hands
		return p), dark, Vector3.ZERO, Vector3.ZERO, "Chassis")

	# --- White clearcoat shell: drone torso (chest + yoke + skirt), pauldrons, head, forearms.
	_mi(_body, _merged("ta_hull", func() -> Array:
		var p: Array = [
			_bp(Vector3(0.78, 0.56, 0.56), Vector3(0.0, 0.86, 0.0), Vector3.ZERO, 0.12),
			_bp(Vector3(0.94, 0.15, 0.46), Vector3(0.0, 1.1, 0.0), Vector3.ZERO, 0.06),
			_bp(Vector3(0.58, 0.2, 0.46), Vector3(0.0, 0.47, 0.0), Vector3.ZERO, 0.07),
			_bp(Vector3(0.58, 0.4, 0.46), Vector3(0.0, 1.5, 0.0), Vector3.ZERO, 0.08),
		]
		for sx: float in [-1.0, 1.0]:
			p.append(_bp(Vector3(0.24, 0.1, 0.3), Vector3(ARM_SH * sx, 1.13, 0.0), Vector3(0.0, 0.0, -16.0 * sx), 0.04))
			p.append(_seg_box(Vector3(0.6 * sx, 0.8, -0.2), Vector3(0.6 * sx, 0.85, -0.42), 0.11, 0.12))
		return p), hull, Vector3.ZERO, Vector3.ZERO, "Shell")

	# --- Gold trim (emissive): belt, board edge + tassel cord, square proctor glasses, cap button.
	_mi(_body, _merged("ta_gold", func() -> Array:
		var p: Array = [
			_bp(Vector3(0.8, 0.05, 0.58), Vector3(0.0, 0.6, 0.0), Vector3.ZERO, 0.02),
			_bp(Vector3(0.875, 0.012, 0.875), Vector3(0.0, 1.818, 0.0), Vector3(0.0, 0.0, BOARD_TILT), 0.004),
			_bp(Vector3(0.42, 0.014, 0.014), Vector3(0.2, 1.878, 0.0), Vector3(0.0, 0.0, BOARD_TILT), 0.004),
			_bp(Vector3(0.06, 0.018, 0.02), Vector3(0.0, 1.535, -0.258), Vector3.ZERO, 0.005),
			_cp(0.04, 0.03, Vector3(0.0, 1.875, 0.0), Vector3.ZERO, 10, 0.008),
		]
		for ex: float in [-0.12, 0.12]:
			p.append(_bp(Vector3(0.19, 0.02, 0.02), Vector3(ex, 1.585, -0.258), Vector3.ZERO, 0.005))
			p.append(_bp(Vector3(0.19, 0.02, 0.02), Vector3(ex, 1.455, -0.258), Vector3.ZERO, 0.005))
			p.append(_bp(Vector3(0.02, 0.15, 0.02), Vector3(ex - 0.085, 1.52, -0.258), Vector3.ZERO, 0.005))
			p.append(_bp(Vector3(0.02, 0.15, 0.02), Vector3(ex + 0.085, 1.52, -0.258), Vector3.ZERO, 0.005))
		return p), gold_em, Vector3.ZERO, Vector3.ZERO, "GoldTrim")

	# --- Cyan glow: thruster ring + exhaust disc, flat mouth, chest side vents.
	_mi(_body, _merged("ta_cyan", func() -> Array:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.28
		ring.outer_radius = 0.335
		ring.rings = 24
		ring.ring_segments = 6
		var p: Array = [
			[ring, _xf(Vector3(0.0, 0.31, 0.0))],
			_cp(0.15, 0.02, Vector3(0.0, 0.045, 0.0), Vector3.ZERO, 16, 0.004),
			_bp(Vector3(0.16, 0.024, 0.02), Vector3(0.0, 1.4, -0.245), Vector3.ZERO, 0.006),
		]
		for sx: float in [-1.0, 1.0]:
			for k in 3:
				p.append(_bp(Vector3(0.012, 0.022, 0.3), Vector3(0.392 * sx, 0.8 + 0.07 * float(k), 0.0), Vector3.ZERO, 0.005))
		return p), cyan_em, Vector3.ZERO, Vector3.ZERO, "CyanGlow")
	_flame = _mi(_body, _cone(0.12, 0.02, 0.55, 12), EnemyFXScript.neon_material(Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.45), 3.0, true), Vector3(0.0, -0.27, 0.0), Vector3.ZERO, "VfxFlame")
	var thr_light := OmniLight3D.new()
	thr_light.light_color = COL_CYAN
	thr_light.omni_range = 2.6
	thr_light.light_energy = 1.8
	thr_light.shadow_enabled = false
	thr_light.position = Vector3(0.0, -0.3, 0.0)
	_body.add_child(thr_light)

	# --- Rotating HEX SHIELD EMITTER: steel hex ring with 3 prongs + glowing tips, under the skirt.
	_hex_emitter = Node3D.new()
	_hex_emitter.name = "HexEmitter"
	_hex_emitter.position = Vector3(0.0, 0.36, 0.0)
	_body.add_child(_hex_emitter)
	_mi(_hex_emitter, _merged("ta_emitter", func() -> Array:
		var p: Array = [_cp(0.36, 0.045, Vector3.ZERO, Vector3.ZERO, 6, 0.012)]
		for i in 3:
			var a: float = TAU * float(i) / 3.0
			p.append(_bp(Vector3(0.05, 0.05, 0.2), Vector3(sin(a) * 0.42, 0.0, cos(a) * 0.42), Vector3(0.0, rad_to_deg(a), 0.0), 0.012))
		return p), DetailKit.mat_steel(), Vector3.ZERO, Vector3.ZERO, "EmitterRing")
	_mi(_hex_emitter, _merged("ta_emitter_tips", func() -> Array:
		var p: Array = []
		for i in 3:
			var a: float = TAU * float(i) / 3.0
			p.append(_cp(0.04, 0.07, Vector3(sin(a) * 0.53, 0.0, cos(a) * 0.53), Vector3.ZERO, 6, 0.008))
		return p), cyan_em, Vector3.ZERO, Vector3.ZERO, "EmitterTips")

	# --- Red pens (hand LASER pen + antenna pen through the cap), one mesh.
	_mi(_body, _merged("ta_pens", func() -> Array: return [
		_cp(0.032, 0.42, Vector3(0.6, 0.85, -0.6), Vector3(90.0, 0.0, 0.0), 12, 0.006),
		[_cone(0.0, 0.032, 0.09, 12), _xf(Vector3(0.6, 0.85, -0.855), Vector3(-90.0, 0.0, 0.0))],
		[DetailKit.bevel_cyl(0.045, 0.5, 12, 0.008), _ant_xf(_xf(Vector3(0.0, 0.25, 0.0)))],
		[_cone(0.0, 0.045, 0.12, 12), _ant_xf(_xf(Vector3(0.0, 0.56, 0.0)))],
	]), red, Vector3.ZERO, Vector3.ZERO, "RedPens")
	# Steel: pen bands + pen clip, tablet clamp lives on the clipboard.
	_mi(_body, _merged("ta_steel", func() -> Array: return [
		[DetailKit.bevel_cyl(0.05, 0.05, 12, 0.008), _ant_xf(_xf(Vector3(0.0, 0.42, 0.0)))],
		[DetailKit.bevel_box(Vector3(0.015, 0.2, 0.03), 0.004), _ant_xf(_xf(Vector3(0.05, 0.36, 0.0)))],
		_cp(0.036, 0.05, Vector3(0.6, 0.85, -0.47), Vector3(90.0, 0.0, 0.0), 12, 0.006),
	]), DetailKit.mat_steel(), Vector3.ZERO, Vector3.ZERO, "Steel")
	_pen_mat = _glow_mat(COL_RED, 2.5)
	_mi(_body, _ball(0.04, 10), _pen_mat, Vector3(0.6, 0.85, -0.9), Vector3.ZERO, "PenTip")
	_pen_light = OmniLight3D.new()
	_pen_light.light_color = COL_RED
	_pen_light.omni_range = 1.8
	_pen_light.light_energy = 0.6
	_pen_light.shadow_enabled = false
	_pen_light.position = Vector3(0.6, 0.85, -0.95)
	_body.add_child(_pen_light)
	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.6, 0.85, -0.94)
	_body.add_child(muzzle)

	# --- Red-pen antenna WEAKPOINT (2.0x): node keeps the socket + glowing tip.
	var ant := Node3D.new()
	ant.name = "Antenna"
	ant.position = ANT_POS
	ant.rotation = ANT_ROT
	_body.add_child(ant)
	_antenna_mat = _glow_mat(COL_RED, 3.5)
	_mi(ant, _ball(0.075, 14), _antenna_mat, Vector3(0.0, 0.64, 0.0), Vector3.ZERO, "AntennaTip")
	var ant_light := OmniLight3D.new()
	ant_light.light_color = COL_RED
	ant_light.omni_range = 1.4
	ant_light.light_energy = 1.2
	ant_light.shadow_enabled = false
	ant_light.position = Vector3(0.0, 0.66, 0.0)
	ant.add_child(ant_light)
	var wp := Marker3D.new()
	wp.name = "Socket_Weakpoint"
	wp.position = Vector3(0.0, 0.45, 0.0)
	wp.set_meta(&"weakpoint_radius", 0.3)
	wp.set_meta(&"weakpoint_multiplier", 2.0)
	wp.set_meta(&"weakpoint_id", &"red_pen_antenna")
	ant.add_child(wp)

	# --- Face: glass visor band + kit eyes (unimpressed squint) behind the gold glasses.
	_mi(_body, DetailKit.bevel_box(Vector3(0.5, 0.27, 0.02), 0.008), DetailKit.mat_glass_visor(), Vector3(0.0, 1.51, -0.236), Vector3.ZERO, "Visor")
	var eyes: Array = DetailKit.add_eyes(_body, [Vector3(-0.12, 1.52, -0.25), Vector3(0.12, 1.52, -0.25)], COL_CYAN, 0.055, Vector3(0, 0, -1), false, false)
	for e: MeshInstance3D in eyes:
		e.scale = Vector3(1.0, 0.6, 0.55)

	# --- Mortarboard tassel (swings)
	_tassel = Node3D.new()
	_tassel.name = "Tassel"
	_tassel.position = Vector3(0.42, 1.895, 0.0)
	_body.add_child(_tassel)
	_mi(_tassel, _cone(0.035, 0.012, 0.28, 8), DetailKit.mat_emissive(COL_GOLD, 4.0), Vector3(0.0, -0.15, 0.0), Vector3.ZERO, "TasselMesh")

	# --- Left hand: clipboard-TABLET with a floating holo grade sheet.
	var clip := Node3D.new()
	clip.name = "Clipboard"
	clip.position = Vector3(-0.66, 0.92, -0.5)
	clip.rotation = Vector3(-0.3, 0.25, 0.0)
	_body.add_child(clip)
	_mi(clip, _merged("ta_tablet", func() -> Array: return [
		_bp(Vector3(0.42, 0.56, 0.035), Vector3.ZERO, Vector3.ZERO, 0.012),
		_bp(Vector3(0.18, 0.06, 0.045), Vector3(0.0, 0.28, -0.008), Vector3.ZERO, 0.012),
		_bp(Vector3(0.03, 0.14, 0.05), Vector3(0.0, -0.22, 0.03), Vector3.ZERO, 0.008),
	]), dark, Vector3.ZERO, Vector3.ZERO, "TabletFrame")
	_mi(clip, DetailKit.bevel_box(Vector3(0.36, 0.44, 0.006), 0.002), EnemyFXScript.neon_material(Color(0.03, 0.12, 0.07), 1.2), Vector3(0.0, -0.03, -0.019), Vector3.ZERO, "TabletScreen")
	_mi(clip, _merged("ta_lines", func() -> Array:
		var p: Array = []
		for li in 4:
			p.append(_bp(Vector3(0.24 - 0.04 * float(li % 2), 0.014, 0.004), Vector3(-0.03, 0.15 - 0.06 * float(li), 0.0), Vector3.ZERO, 0.001))
		return p), DetailKit.mat_emissive(COL_SCREEN, 3.0), Vector3(0.0, 0.0, -0.024), Vector3.ZERO, "TabletLines")
	var grade := Label3D.new()
	grade.text = "F"
	grade.font_size = 96
	grade.outline_size = 10
	grade.pixel_size = 0.0025
	grade.modulate = COL_RED
	grade.outline_modulate = Color(0.25, 0.0, 0.0)
	grade.shaded = false
	grade.position = Vector3(0.08, -0.13, -0.027)
	grade.rotation.y = PI
	clip.add_child(grade)
	_holo = EnemyFXScript.make_holo_panel(Vector2(0.46, 0.26), COL_CYAN)
	_holo.name = "HoloSheet"
	_holo.position = Vector3(0.0, 0.47, -0.06)
	_holo.rotation = Vector3(0.3, PI, 0.0)
	var holo_mi: MeshInstance3D = _holo.get_node_or_null(^"Panel") as MeshInstance3D
	if holo_mi != null:
		var hm: Material = _r1_cache.get("ta_holo_mat")
		if hm == null:
			hm = holo_mi.material_override
			_r1_cache["ta_holo_mat"] = hm
		holo_mi.material_override = hm  # one shared ShaderMaterial for every TA-bot
	clip.add_child(_holo)
	var hl := Label3D.new()
	hl.text = "QUIZ 7  //  0 / 100\nACADEMIC INTEGRITY: FLAGGED"
	hl.font_size = 32
	hl.pixel_size = 0.0012
	hl.modulate = Color(0.75, 0.97, 1.0)
	hl.outline_size = 0
	hl.shaded = false
	hl.double_sided = true
	hl.position = Vector3(0.0, 0.0, 0.004)
	_holo.add_child(hl)

	# --- Chest badge + decals / parody stencils
	var badge := Label3D.new()
	badge.text = "TA"
	badge.font_size = 64
	badge.outline_size = 8
	badge.pixel_size = 0.004
	badge.modulate = COL_GOLD
	badge.outline_modulate = Color(0.1, 0.06, 0.0)
	badge.shaded = false
	badge.position = Vector3(0.0, 0.9, -0.283)
	badge.rotation.y = PI
	_body.add_child(badge)
	DetailKit.decal(_body, "hazard", Vector2(0.5, 0.09), Vector3(0.0, 0.46, -0.233), Vector3(0.0, 180.0, 0.0))
	DetailKit.decal(_body, "barcode", Vector2(0.17, 0.07), Vector3(0.393, 1.02, 0.0), Vector3(0.0, 90.0, 0.0))
	DetailKit.decal(_body, "warning", Vector2(0.18, 0.18), Vector3(0.0, 0.9, 0.283), Vector3.ZERO)
	DetailKit.decal_text(_body, "BOILER U.\nPROCTOR DIV. 07", Vector3(-0.393, 1.0, 0.0), Vector3(0.0, -90.0, 0.0), 32, Color(0.08, 0.08, 0.1), 0.0017)
	DetailKit.decal_text(_body, "TA-07 // EXAM MODE", Vector3(0.0, 1.43, 0.233), Vector3.ZERO, 32, Color(0.08, 0.08, 0.1), 0.0014)

	# --- 6 m HEX shield bubble (visible while AUX_BUBBLE). Per-instance (hit flash).
	_bubble = EnemyFXScript.make_shield_bubble(BUBBLE_RADIUS_M, COL_CYAN)
	_bubble.name = "ShieldAura"
	_bubble.position = Vector3(0.0, BUBBLE_CENTER_Y, 0.0)
	_bubble_mat = EnemyFXScript.make_shield_hex_material(COL_CYAN)
	_bubble_mat.set_shader_parameter(&"hex_scale", 12.0)
	_bubble_mat.set_shader_parameter(&"intensity", 0.45)
	_bubble.material_override = _bubble_mat
	root.add_child(_bubble)

	_damage_rig = DetailKit.add_damage_rig(_body, 0.95, 0.3)

	var eye_sock := Marker3D.new()
	eye_sock.name = "Socket_Eye"
	eye_sock.position = Vector3(0.0, 1.52, -0.26)
	_body.add_child(eye_sock)
	return root


## Idle micro-motion (visual only; all peers). Cheap: no allocations; camera-distance gate every 12 frames.
var _r1_vis_tick: int = 0
var _r1_near: bool = true


func _r1_detail_visible() -> bool:
	_r1_vis_tick -= 1
	if _r1_vis_tick <= 0:
		_r1_vis_tick = 12
		var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
		_r1_near = cam == null or cam.global_position.distance_squared_to(global_position) < 1600.0  # 40 m
	return _r1_near


func _animate_detail(dt: float, bubble_on: bool) -> void:
	if not _showcase and not _r1_detail_visible():
		return
	if _hex_emitter != null:
		_hex_emitter.rotation.y = wrapf(_hex_emitter.rotation.y + dt * (4.0 if bubble_on else 0.9), 0.0, TAU)
	if _holo != null:
		_holo.position.y = 0.47 + sin(_vis_t * 2.6) * 0.015
