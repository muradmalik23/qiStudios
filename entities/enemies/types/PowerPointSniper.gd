extends "res://entities/enemies/EnemyBase.gd"
## PowerPoint Sniper (registry id `sniper`), GDD §3: 120 HP / 40 shield, stationary rooftop/ledge marksman.
## Attack: 1.7 s red laser-pointer telegraph (tracks the target for 1.1 s, then LOCKS + flashes white for the final 0.6 s), then a
## 70 dmg hitscan along the locked line (sidestep during the lock to dodge).
## 3 consecutive hits on the same player -> "Death by PowerPoint": player.apply_screen_effect(&"powerpoint_blur", 3.0).
## Weakpoint: projector lens, 2.5x, emissive. Optic Blind / EMP / stagger cancel the charge.
## Script-only (EnemyRegistry .new()s it); procedural mesh + collision. Host-authoritative; clients render the
## laser from net_aux:
##   bits 0-1   laser state (0 off, 1 tracking, 2 locked)
##   bits 2-11  head pitch (-90..+90 deg, 10 bit)
##   bits 12-21 laser length * 4 (m, 10 bit, max ~255 m)
##   bits 22-23 holo slide index

const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")

const CHARGE_SEC: float = 1.7  # 1.1 s tracking + 0.6 s frozen lock (fairness pass: reactable)
const LOCK_SEC: float = 0.6
const SHOT_DAMAGE: float = 70.0
const COOLDOWN_SEC: float = 1.6
const ACQUIRE_DELAY_SEC: float = 0.4
const ATTACK_RANGE_M: float = 75.0
const TRACK_RATE: float = 10.0
const LOST_TARGET_GRACE_SEC: float = 0.5
const BLUR_HITS: int = 3
const BLUR_SEC: float = 3.0
const BLUR_EFFECT: StringName = &"powerpoint_blur"
const ROBOT_HIT_RADIUS_M: float = 0.7
const OVERSHOOT_M: float = 3.0

const S_IDLE: int = 0
const S_TRACK: int = 1
const S_LOCK: int = 2
const S_COOLDOWN: int = 3

const COL_LASER := Color(1.0, 0.08, 0.06)
const COL_LASER_ALLY := Color(1.0, 0.76, 0.28)
const COL_SHELL := Color(0.8, 0.79, 0.74)
const COL_DARK := Color(0.07, 0.07, 0.09)
const COL_STEEL := Color(0.5, 0.52, 0.57)
const COL_LENS := Color(0.55, 0.85, 1.0)
const COL_SLIDE := Color(0.35, 0.65, 1.0)
const COL_ORANGE := Color(1.0, 0.45, 0.12)

const SLIDE_TEXTS: Array[String] = [
	"AGENDA\n1. LOCATE STUDENT\n2. LASER POINT\n3. NEXT SLIDE",
	"SLIDE 2 OF 147\n(WE WILL GET\nTHROUGH ALL OF THEM)",
	"ANY QUESTIONS?\n\n(NO.)",
	"DEATH BY\nPOWERPOINT\nQ.E.D.",
]

# --- host state
var _state: int = S_IDLE
var _state_t: float = 0.0
var _target: Node3D = null
var _aim: Vector3 = Vector3.ZERO
var _lost_t: float = 0.0
var _pitch: float = 0.0
var _laser_len: float = 0.0
var _slide_idx: int = 0
var _hits: Dictionary = {}
var _showcase: bool = false

## Host counters (tests / debugging)
var shots_fired: int = 0
var shots_hit: int = 0
var blurs_applied: int = 0
var charges_started: int = 0
var charges_cancelled: int = 0

# --- decoded replicated state (all peers)
var _v_state: int = 0
var _v_pitch: float = 0.0
var _v_len: float = 0.0
var _v_slide: int = 0

# --- visual parts
var _head: Node3D = null
var _laser: Node3D = null
var _laser_dot: MeshInstance3D = null
var _lens_mat: StandardMaterial3D = null
var _status_mat: StandardMaterial3D = null
var _button_mat: StandardMaterial3D = null
var _slide_label: Label3D = null
var _title_label: Label3D = null
var _slide_root: Node3D = null
var _clicker_arm: Node3D = null
var _lens_light: OmniLight3D = null
var _vis_t: float = 0.0
var _laser_t: float = 0.0
var _applied_slide: int = -1
var _click_t: float = 0.0


func _init() -> void:
	super._init()
	enemy_type = &"sniper"
	registry_id = &"sniper"
	enemy_display_name = "PowerPoint Sniper"
	max_hp = 120.0
	max_shield = 40.0
	bounty_credits = 40
	taunt_pool = &"robot_sniper"
	taunt_cooldown_sec = 12.0
	move_speed = 0.0
	preferred_range = 50.0
	detection_range = 75.0
	leash_radius = 90.0
	default_weakpoint_multiplier = 2.5
	use_gravity = true
	can_be_staggered = true


func _ready() -> void:
	_build_collision()
	visual_root = _build_sniper_visual()
	add_child(visual_root)
	super._ready()
	_decode_aux()
	_animate(0.0)


func _setup_archetype_visual_and_weakpoints() -> void:
	if _weakpoint_areas.is_empty():
		register_weakpoint_area(&"Socket_Lens", 0.2, default_weakpoint_multiplier, "Weakpoint_Lens")


func knockback_scale() -> float:
	return 0.15


func _should_run_ground_patrol() -> bool:
	return false


func _tick_objective_walk(_dt: float) -> bool:
	return false


# ==============================================================================
# Host simulation
# ==============================================================================

func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	super._physics_process(delta)
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	if is_dead:
		if _state == S_TRACK or _state == S_LOCK:
			_state = S_IDLE
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		_state_t += dt
		var blocked: bool = (
			is_emp_stunned() or is_staggered() or is_detoured() or is_blinded()
			or (is_brittle_frozen() and brittle_frozen_speed_scale <= 0.0)
		)
		if blocked and (_state == S_TRACK or _state == S_LOCK):
			_cancel_charge()
		if _state == S_COOLDOWN and _state_t >= COOLDOWN_SEC:
			_set_state(S_IDLE)
		if _state == S_TRACK or _state == S_LOCK:
			_update_laser_geometry()
	_publish_aux()
	_decode_aux()
	_animate(dt)


func _ai_tick(dt: float, target: Node3D) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	match _state:
		S_IDLE:
			_pitch = move_toward(_pitch, 0.0, 0.6 * dt)
			if target != null and is_instance_valid(target) and has_current_target_los() and _state_t >= ACQUIRE_DELAY_SEC:
				var ap: Vector3 = _aim_point_of(target)
				safe_look_at_horizontal(ap, dt, 6.0)
				if global_position.distance_to(ap) <= ATTACK_RANGE_M:
					_start_charge(target)
		S_TRACK:
			if not _target_valid():
				_cancel_charge()
				return
			if has_static_los_to_target(_target):
				_lost_t = 0.0
				_aim = _aim.lerp(_aim_point_of(_target), clampf(TRACK_RATE * dt, 0.0, 1.0))
			else:
				_lost_t += dt
				if _lost_t > LOST_TARGET_GRACE_SEC:
					_cancel_charge()
					return
			_face_aim()
			if _state_t >= CHARGE_SEC - LOCK_SEC:
				_set_state(S_LOCK)
				_state_t = CHARGE_SEC - LOCK_SEC
				net_sfx(&"sniper_charge", get_muzzle_position(), 0.0)
		S_LOCK:
			_face_aim()
			if _state_t >= CHARGE_SEC:
				_fire()
		_:
			pass


func _target_valid() -> bool:
	if _target == null or not is_instance_valid(_target) or not _target.is_inside_tree():
		return false
	if _target.has_method(&"is_alive") and not _as_bool(_target.call(&"is_alive")):
		return false
	if "is_dead" in _target and _as_bool(_target.get(&"is_dead")):
		return false
	return true


func _start_charge(target: Node3D) -> void:
	_target = target
	_aim = _aim_point_of(target)
	_lost_t = 0.0
	charges_started += 1
	_set_state(S_TRACK)
	set_ai_state(AIState.TELEGRAPH, CHARGE_SEC + 0.2)
	net_sfx(&"enemy_laser_charge", get_muzzle_position(), -2.0)
	if not is_player_faction():
		try_taunt(&"attack", 0.35)
	_face_aim()
	_update_laser_geometry()


func _cancel_charge() -> void:
	charges_cancelled += 1
	_target = null
	_laser_len = 0.0
	_set_state(S_COOLDOWN)
	_state_t = COOLDOWN_SEC * 0.5
	set_ai_state(AIState.IDLE)


func _set_state(s: int) -> void:
	_state = s
	_state_t = 0.0


func _face_aim() -> void:
	if not is_inside_tree() or not _aim.is_finite():
		return
	var my: Vector3 = global_position
	var dx: float = _aim.x - my.x
	var dz: float = _aim.z - my.z
	if dx * dx + dz * dz > 1e-6:
		rotation.y = atan2(-dx, -dz)  # precise: the laser rides the body yaw + head pitch
	var pivot: Vector3 = _head_pivot_pos()
	var d: Vector3 = _aim - pivot
	var h: float = Vector2(d.x, d.z).length()
	_pitch = clampf(atan2(d.y, maxf(h, 0.01)), -1.5, 1.5)


func _update_laser_geometry() -> void:
	var from: Vector3 = get_muzzle_position()
	var to: Vector3 = _aim
	var end: Vector3 = _clip_world(from, to)
	_laser_len = clampf(from.distance_to(end), 0.0, 255.0)


func _fire() -> void:
	var from: Vector3 = get_muzzle_position()
	var dir: Vector3 = (_aim - from).normalized()
	if not dir.is_finite() or dir.length_squared() < 0.5:
		dir = -global_transform.basis.z
	var to: Vector3 = _aim + dir * OVERSHOOT_M
	shots_fired += 1
	var hacked: bool = is_player_faction()
	var col: Color = COL_LASER_ALLY if hacked else COL_LASER
	var tgt: Node3D = _target if _target_valid() else null
	if not hacked and (tgt == null or tgt.is_in_group(&"player")):
		var victim: Variant = fire_hitscan(from, to, SHOT_DAMAGE, {"color": col, "width": 0.09, "dmg_type": &"laser"})
		if victim is Node and is_instance_valid(victim):
			shots_hit += 1
			_register_hit(victim as Node)
			if tgt != null and victim != tgt:
				_register_miss(tgt)
		elif tgt != null:
			_register_miss(tgt)
	else:
		var end: Vector3 = _clip_world(from, to)
		if tgt != null:
			var ap: Vector3 = _aim_point_of(tgt)
			if _point_near_segment(ap, from, end, ROBOT_HIT_RADIUS_M):
				shots_hit += 1
				if "faction" in tgt:
					tgt.call(&"apply_damage", SHOT_DAMAGE, &"laser", self, ap)
				else:
					damage_player(tgt, SHOT_DAMAGE, &"laser", ap)
				end = ap
		telegraph_line(from, end, 0.18, col, 0.08)
	net_sfx(&"enemy_shoot", from, 3.0)
	net_fx(&"sniper_flash", from)
	_target = null
	_laser_len = 0.0
	_set_state(S_COOLDOWN)
	set_ai_state(AIState.ATTACK, 0.4)


func _register_hit(victim: Node) -> void:
	var id: int = victim.get_instance_id()
	var n: int = int(_hits.get(id, 0)) + 1
	if n >= BLUR_HITS:
		n = 0
		if victim.has_method(&"apply_screen_effect"):
			victim.call(&"apply_screen_effect", BLUR_EFFECT, BLUR_SEC)
		blurs_applied += 1
		_slide_idx = (_slide_idx + 1) % SLIDE_TEXTS.size()
		var p: Vector3 = (victim as Node3D).global_position + Vector3(0.0, 1.6, 0.0) if victim is Node3D else global_position
		net_fx(&"powerpoint_blur", p)
		try_taunt(&"attack", 1.0)
	_hits[id] = n


func _register_miss(t: Node) -> void:
	if t != null and is_instance_valid(t):
		_hits.erase(t.get_instance_id())


## Consecutive-hit counter for a player (tests / HUD).
func get_consecutive_hits(p: Node) -> int:
	if p == null or not is_instance_valid(p):
		return 0
	return int(_hits.get(p.get_instance_id(), 0))


func get_laser_state() -> int:
	return _v_state


func _on_blinded(duration_sec: float, source: Node) -> void:
	super._on_blinded(duration_sec, source)
	if is_net_authority() and (_state == S_TRACK or _state == S_LOCK):
		_cancel_charge()


func _on_faction_changed() -> void:
	super._on_faction_changed()
	_hits.clear()
	if is_net_authority() and (_state == S_TRACK or _state == S_LOCK):
		_cancel_charge()


func _publish_aux() -> void:
	if _showcase:
		return
	var st: int = 0
	if not is_dead:
		if _state == S_TRACK:
			st = 1
		elif _state == S_LOCK:
			st = 2
	var pb: int = clampi(int(round((rad_to_deg(_pitch) + 90.0) / 180.0 * 1023.0)), 0, 1023)
	var lb: int = clampi(int(round(_laser_len * 4.0)), 0, 1023)
	net_aux = st | (pb << 2) | (lb << 12) | ((_slide_idx & 3) << 22)


func _decode_aux() -> void:
	var a: int = net_aux
	_v_state = a & 3
	_v_pitch = deg_to_rad(float((a >> 2) & 1023) / 1023.0 * 180.0 - 90.0)
	_v_len = float((a >> 12) & 1023) / 4.0
	_v_slide = (a >> 22) & 3


# ==============================================================================
# FX / death
# ==============================================================================

func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"sniper_flash":
			_click_t = 0.25
			_spawn_burst(a, COL_LASER, 14)
		&"powerpoint_blur":
			_spawn_burst(a, COL_SLIDE, 30)
		_:
			super._play_fx(kind, a, b, f, s)


func _spawn_burst(pos: Vector3, col: Color, count: int) -> void:
	if not is_inside_tree() or EnemyFXScript.is_headless():
		return
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	if host == null:
		return
	var burst: GeometryInstance3D = EnemyFXScript.make_spark_burst(count, col, 6.0)
	if burst == null:
		return
	host.add_child(burst)
	burst.global_position = pos
	get_tree().create_timer(2.0).timeout.connect(burst.queue_free)


func _on_death_presented(_was_weakpoint_kill: bool) -> void:
	if _laser != null:
		_laser.visible = false
	if _laser_dot != null:
		_laser_dot.visible = false
	if _slide_root != null:
		_slide_root.visible = false
	if _lens_mat != null:
		_lens_mat.emission_energy_multiplier = 0.3


func _death_scrap_color() -> Color:
	return COL_LENS


func _client_visual_tick(delta: float) -> void:
	_decode_aux()
	_animate(delta)


# ==============================================================================
# Helpers
# ==============================================================================

func _aim_point_of(t: Node3D) -> Vector3:
	var p: Vector3 = sanitize_vec3(t.global_position)
	if "faction" in t:
		if "use_gravity" in t and _as_bool(t.get(&"use_gravity")):
			return p + Vector3(0.0, 0.65, 0.0)
		return p
	if t is CharacterBody3D:
		return p + Vector3(0.0, 1.15, 0.0)
	return p + Vector3(0.0, 0.8, 0.0)


func _head_pivot_pos() -> Vector3:
	if _head != null and is_instance_valid(_head) and _head.is_inside_tree():
		return _head.global_position
	return global_position + Vector3(0.0, 1.78, 0.0)


func _clip_world(from: Vector3, to: Vector3) -> Vector3:
	if not is_inside_tree():
		return to
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return to
	var q := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayersScript.WORLD_STATIC, [get_rid()])
	q.collide_with_areas = false
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return to
	return hit.get("position", to)


static func _point_near_segment(p: Vector3, a: Vector3, b: Vector3, r: float) -> bool:
	var ab: Vector3 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq < 1e-6:
		return p.distance_to(a) <= r
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t) <= r


# ==============================================================================
# Visual animation (host + clients)
# ==============================================================================

func _animate(dt: float) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	var safe_dt: float = dt if is_finite(dt) else 0.0
	_vis_t += safe_dt
	var active: bool = _v_state != 0 and not is_dead
	if _head != null:
		if is_net_authority() and not _showcase:
			_head.rotation.x = _pitch
		else:
			_head.rotation.x = lerp_angle(_head.rotation.x, _v_pitch, clampf(14.0 * safe_dt, 0.0, 1.0)) if safe_dt > 0.0 else _v_pitch
	if _laser != null:
		_laser.visible = active and _v_len > 0.05
		if _laser.visible:
			_laser_t += safe_dt
			_laser.scale = Vector3(1.0, 1.0, maxf(0.05, _v_len))
			var locked: bool = _v_state == 2
			_step_pointer_laser(1.0 if locked else 0.35, _laser_t, _v_len)
			if not locked:
				_laser.visible = true
		else:
			_laser_t = 0.0
	if _laser_dot != null:
		_laser_dot.visible = active and _v_len > 0.05
		if _laser_dot.visible:
			_laser_dot.position = Vector3(0.0, 0.0, -_v_len)
			var ds: float = (1.6 if _v_state == 2 else 1.0) * (0.85 + 0.3 * absf(sin(_vis_t * 18.0)))
			_laser_dot.scale = Vector3(ds, ds, ds)
	if _lens_mat != null and not is_dead:
		var e: float = 3.5 + 1.0 * sin(_vis_t * 2.5)
		if _v_state == 1:
			e = 5.0 + 2.0 * absf(sin(_vis_t * 10.0))
		elif _v_state == 2:
			e = 9.0
		_lens_mat.emission_energy_multiplier = e
		var lc: Color = COL_LENS.lerp(COL_LASER, 0.65) if active else COL_LENS
		_lens_mat.albedo_color = lc
		_lens_mat.emission = lc
	if _lens_light != null:
		_lens_light.light_color = COL_LASER if active else COL_LENS
		_lens_light.light_energy = 1.6 if active else 0.6
	if _status_mat != null:
		_status_mat.emission_energy_multiplier = (2.0 + 3.0 * absf(sin(_vis_t * (16.0 if _v_state == 2 else 6.0)))) if active else 2.0
	# slide-clicker "click" when firing
	_click_t = maxf(0.0, _click_t - safe_dt)
	if _clicker_arm != null:
		_clicker_arm.rotation.x = deg_to_rad(-55.0 + (14.0 if _click_t > 0.0 else 0.0) + (6.0 if _v_state == 2 else 0.0))
	if _button_mat != null:
		_button_mat.emission_energy_multiplier = 8.0 if (_click_t > 0.0 or _v_state == 2) else 2.0
	if _slide_label != null and _applied_slide != _v_slide:
		_applied_slide = _v_slide
		_slide_label.text = SLIDE_TEXTS[clampi(_v_slide, 0, SLIDE_TEXTS.size() - 1)]
	if _slide_root != null:
		_slide_root.visible = not is_dead
		_slide_root.position.y = 2.55 + 0.04 * sin(_vis_t * 1.7)
	if _title_label != null:
		var k: float = 1.0 + (0.08 * absf(sin(_vis_t * 8.0)) if _v_state == 2 else 0.0)
		_title_label.scale = Vector3(k, k, k)
	_animate_detail(safe_dt)


## Hold the most characteristic state: laser LOCKED on a point in front (+Z, toward the capture camera side),
## projector lens blazing, "NEXT SLIDE" holo slide up.
func debug_showcase() -> void:
	_showcase = true
	rotation.y = PI
	if not is_inside_tree():
		return
	var aim: Vector3 = global_position + Vector3(2.6, 0.4, 14.0)
	var my: Vector3 = global_position
	rotation.y = atan2(-(aim.x - my.x), -(aim.z - my.z))
	var pivot: Vector3 = _head_pivot_pos()
	var d: Vector3 = aim - pivot
	var pitch: float = atan2(d.y, Vector2(d.x, d.z).length())
	var length: float = get_muzzle_position().distance_to(aim)
	var pb: int = clampi(int(round((rad_to_deg(pitch) + 90.0) / 180.0 * 1023.0)), 0, 1023)
	var lb: int = clampi(int(round(length * 4.0)), 0, 1023)
	net_aux = 2 | (pb << 2) | (lb << 12) | (0 << 22)
	_decode_aux()
	if _head != null:
		_head.rotation.x = _v_pitch
	_laser_t = 0.05  # in the "visible" half of the lock flash
	for i in 3:
		_animate(1.0 / 120.0)
	if _laser != null:
		_laser.visible = true


# ==============================================================================
# Procedural build
# ==============================================================================

func _build_collision() -> void:
	var cs := CollisionShape3D.new()
	cs.name = "BodyCollisionShape"
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.42
	cyl.height = 2.1
	cs.shape = cyl
	cs.position = Vector3(0.0, 1.05, 0.0)
	add_child(cs)


static func _glow_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


static func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, nm: String = "") -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if not nm.is_empty():
		m.name = nm
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	parent.add_child(m)
	return m


# ------------------------------------------------------------------------------
# R1 detail pass: kit bevel meshes merged per material (cached once per process),
# shared kit PBR materials, decals/stencils, kit sensor eyes, damage rig, long
# lens barrel, idle head scan. Per-instance mats ONLY for state-animated parts
# (lens, status, clicker button, laser).
# ------------------------------------------------------------------------------
const DetailKit = preload("res://entities/enemies/EnemyMeshKit.gd")
const LENS_Z := -0.645
const MUZZLE_Z := -0.69
static var _r1_cache: Dictionary = {}
var _damage_rig: Node3D = null
var _r1_phase: float = 0.0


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


static func _seg_cyl(a: Vector3, b: Vector3, r: float, segs: int = 10) -> Array:
	return [DetailKit.bevel_cyl(r, a.distance_to(b), segs, r * 0.25), _seg_xf(a, b)]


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


## Tripod geometry: [top, knee, foot] per leg.
static func _legs(hub_y: float) -> Array:
	var out: Array = []
	for i in 3:
		var ang: float = TAU * float(i) / 3.0 + PI / 6.0
		var foot := Vector3(cos(ang) * 0.62, 0.03, sin(ang) * 0.62)
		var top := Vector3(cos(ang) * 0.08, hub_y - 0.02, sin(ang) * 0.08)
		out.append([top, top.lerp(foot, 0.45), foot])
	return out


func _build_sniper_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	_r1_phase = float(get_instance_id() % 997) * 0.37
	var shell: StandardMaterial3D = DetailKit.mat_paint(COL_SHELL, 0.28, 0.2, true)  # AV-cart beige, clearcoat
	var dark: StandardMaterial3D = DetailKit.mat_gunmetal()
	var steel: StandardMaterial3D = DetailKit.mat_steel()
	var accent: StandardMaterial3D = DetailKit.mat_emissive(COL_ORANGE, 2.5)
	_status_mat = _glow_mat(COL_LASER, 2.0)
	_lens_mat = _glow_mat(COL_LENS, 4.0)
	_button_mat = _glow_mat(COL_LASER, 2.0)
	var hub_y: float = 1.0
	var legs: Array = _legs(hub_y)

	# --- Gunmetal: hub, upper legs + knee blocks, shoulders, neck yoke, backpack, idle arm
	_mi(root, _merged("sn_dark", func() -> Array:
		var p: Array = [
			_cp(0.11, 0.14, Vector3(0.0, hub_y, 0.0), Vector3.ZERO, 16, 0.02),
			_bp(Vector3(0.46, 0.09, 0.2), Vector3(0.0, hub_y + 0.44, 0.0), Vector3.ZERO, 0.03),
			_bp(Vector3(0.16, 0.06, 0.13), Vector3(0.0, hub_y + 0.6, 0.0), Vector3.ZERO, 0.02),
			_bp(Vector3(0.2, 0.22, 0.08), Vector3(0.0, hub_y + 0.24, 0.13), Vector3.ZERO, 0.025),
			_seg_box(Vector3(-0.23, hub_y + 0.42, 0.0), Vector3(-0.27, hub_y + 0.1, -0.06), 0.06, 0.065),
			_bp(Vector3(0.07, 0.09, 0.07), Vector3(-0.27, hub_y + 0.07, -0.06), Vector3.ZERO, 0.02),
		]
		for l: Array in legs:
			p.append(_seg_box(l[0], l[1], 0.065, 0.07))
			p.append([DetailKit.bevel_box(Vector3(0.09, 0.09, 0.09), 0.025), Transform3D(Basis(), l[1])])
		return p), dark, Vector3.ZERO, Vector3.ZERO, "TripodDark")
	# --- Steel: lower legs, braces, centre column, neck
	_mi(root, _merged("sn_steel", func() -> Array:
		var p: Array = [
			_cp(0.035, 0.5, Vector3(0.0, 0.8, 0.0), Vector3.ZERO, 10, 0.006),
			_cp(0.045, 0.2, Vector3(0.0, hub_y + 0.58, 0.0), Vector3.ZERO, 12, 0.008),
		]
		for l: Array in legs:
			p.append(_seg_cyl(l[1], l[2], 0.024))
			p.append(_seg_cyl(l[1], Vector3(0.0, 0.55, 0.0), 0.011, 6))
		return p), steel, Vector3.ZERO, Vector3.ZERO, "TripodSteel")
	_mi(root, _merged("sn_feet", func() -> Array:
		var p: Array = []
		for l: Array in legs:
			p.append(_cp(0.05, 0.05, l[2], Vector3.ZERO, 10, 0.012))
		return p), DetailKit.mat_rubber(), Vector3.ZERO, Vector3.ZERO, "Feet")
	# --- Slim shell torso + shoulder caps
	_mi(root, _merged("sn_shell", func() -> Array: return [
		_bp(Vector3(0.26, 0.36, 0.2), Vector3(0.0, hub_y + 0.24, 0.0), Vector3.ZERO, 0.06),
		_bp(Vector3(0.11, 0.06, 0.22), Vector3(-0.2, hub_y + 0.5, 0.0), Vector3(0.0, 0.0, 10.0), 0.025),
		_bp(Vector3(0.11, 0.06, 0.22), Vector3(0.2, hub_y + 0.5, 0.0), Vector3(0.0, 0.0, -10.0), 0.025),
	]), shell, Vector3.ZERO, Vector3.ZERO, "Torso")
	# --- Status glows (pulse while aiming): knee rings + chest strip
	_mi(root, _merged("sn_status", func() -> Array:
		var p: Array = [_bp(Vector3(0.27, 0.025, 0.21), Vector3(0.0, hub_y + 0.32, 0.0), Vector3.ZERO, 0.006)]
		for l: Array in legs:
			p.append(_cp(0.052, 0.03, l[1], Vector3.ZERO, 10, 0.006))
		return p), _status_mat, Vector3.ZERO, Vector3.ZERO, "StatusGlow")

	# --- Slide-clicker arm (right)
	_clicker_arm = Node3D.new()
	_clicker_arm.name = "ClickerArm"
	_clicker_arm.position = Vector3(0.24, hub_y + 0.42, 0.0)
	root.add_child(_clicker_arm)
	var clicker := Node3D.new()
	clicker.name = "SlideClicker"
	clicker.position = Vector3(0.0, -0.38, 0.0)
	_clicker_arm.add_child(clicker)
	_mi(_clicker_arm, _merged("sn_clicker", func() -> Array: return [
		_cp(0.03, 0.34, Vector3(0.0, -0.17, 0.0), Vector3.ZERO, 10, 0.006),
		_bp(Vector3(0.065, 0.17, 0.045), Vector3(0.0, -0.38, 0.0), Vector3.ZERO, 0.018),
	]), dark, Vector3.ZERO, Vector3.ZERO, "ClickerBody")
	var btn: SphereMesh = _r1_cache.get("sn_btn")
	if btn == null:
		btn = SphereMesh.new()
		btn.radius = 0.018
		btn.height = 0.036
		_r1_cache["sn_btn"] = btn
	_mi(clicker, btn, _button_mat, Vector3(0.0, -0.03, -0.024), Vector3.ZERO, "ClickerButton")
	_mi(clicker, DetailKit.bevel_box(Vector3(0.03, 0.02, 0.012), 0.004), DetailKit.mat_emissive(Color(0.3, 1.0, 0.4), 3.0), Vector3(0.0, 0.045, -0.024), Vector3.ZERO, "ClickerLed")

	# --- Projector head (pitches about X): slim body + LONG lens barrel on the centre line (-Z)
	_head = Node3D.new()
	_head.name = "ProjectorHead"
	_head.position = Vector3(0.0, hub_y + 0.78, 0.0)
	root.add_child(_head)
	_mi(_head, _merged("sn_head_shell", func() -> Array: return [
		_bp(Vector3(0.44, 0.22, 0.42), Vector3(0.0, 0.0, 0.04), Vector3.ZERO, 0.05),
		_bp(Vector3(0.05, 0.035, 0.3), Vector3(0.0, 0.12, 0.08), Vector3.ZERO, 0.012),
	]), shell, Vector3.ZERO, Vector3.ZERO, "ProjectorBody")
	_mi(_head, _merged("sn_head_dark", func() -> Array: return [
		_bp(Vector3(0.45, 0.04, 0.43), Vector3(0.0, -0.11, 0.04), Vector3.ZERO, 0.012),
		_cp(0.1, 0.44, Vector3(0.0, 0.0, -0.39), Vector3(90.0, 0.0, 0.0), 20, 0.015),     # long barrel
		_cp(0.125, 0.07, Vector3(0.0, 0.0, -0.6), Vector3(90.0, 0.0, 0.0), 20, 0.012),    # lens hood
		_bp(Vector3(0.26, 0.012, 0.22), Vector3(0.0, 0.118, -0.5), Vector3(-4.0, 0.0, 0.0), 0.004),  # sun visor
		_bp(Vector3(0.3, 0.025, 0.025), Vector3(0.0, 0.18, 0.12), Vector3.ZERO, 0.008),  # carry handle bar
		_bp(Vector3(0.18, 0.14, 0.04), Vector3(0.0, -0.01, 0.27), Vector3.ZERO, 0.015),  # rear fan housing
	]), dark, Vector3.ZERO, Vector3.ZERO, "ProjectorDark")
	_mi(_head, _merged("sn_head_steel", func() -> Array: return [
		_cp(0.108, 0.025, Vector3(0.0, 0.0, -0.27), Vector3(90.0, 0.0, 0.0), 20, 0.005),
		_cp(0.108, 0.025, Vector3(0.0, 0.0, -0.48), Vector3(90.0, 0.0, 0.0), 20, 0.005),
		_cp(0.012, 0.07, Vector3(-0.15, 0.145, 0.12), Vector3.ZERO, 6, 0.003),
		_cp(0.012, 0.07, Vector3(0.15, 0.145, 0.12), Vector3.ZERO, 6, 0.003),
	]), steel, Vector3.ZERO, Vector3.ZERO, "FocusRings")
	_mi(_head, _merged("sn_head_accent", func() -> Array: return [
		_cp(0.07, 0.012, Vector3(0.0, -0.01, 0.292), Vector3(90.0, 0.0, 0.0), 14, 0.003),  # rear fan glow
		_cp(0.102, 0.02, Vector3(0.0, 0.0, -0.375), Vector3(90.0, 0.0, 0.0), 20, 0.004),   # barrel band
		_bp(Vector3(0.445, 0.02, 0.012), Vector3(0.0, 0.06, -0.172), Vector3.ZERO, 0.004),  # brow stripe
	]), accent, Vector3.ZERO, Vector3.ZERO, "AccentGlow")
	_mi(_head, DetailKit.bevel_box(Vector3(0.12, 0.025, 0.012), 0.004), _status_mat, Vector3(-0.14, 0.05, 0.256), Vector3.ZERO, "RearStatus")
	var lens: SphereMesh = _r1_cache.get("sn_lens")
	if lens == null:
		lens = SphereMesh.new()
		lens.radius = 0.095
		lens.height = 0.06
		lens.radial_segments = 20
		lens.rings = 8
		_r1_cache["sn_lens"] = lens
	_mi(_head, lens, _lens_mat, Vector3(0.0, 0.0, LENS_Z), Vector3.ZERO, "Lens")
	# twin rangefinder sensors either side of the barrel root
	DetailKit.add_eyes(_head, [Vector3(-0.15, 0.02, -0.176), Vector3(0.15, 0.02, -0.176)], COL_LASER, 0.022, Vector3(0, 0, -1), false, false)
	var lens_sock := Marker3D.new()
	lens_sock.name = "Socket_Lens"
	lens_sock.position = Vector3(0.0, 0.0, LENS_Z - 0.01)
	_head.add_child(lens_sock)
	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.0, 0.0, MUZZLE_Z)
	_head.add_child(muzzle)
	var eye := Marker3D.new()
	eye.name = "Socket_Eye"
	eye.position = Vector3(0.0, 0.0, MUZZLE_Z + 0.01)
	_head.add_child(eye)
	if not EnemyFXScript.is_headless():
		_lens_light = OmniLight3D.new()
		_lens_light.light_color = COL_LENS
		_lens_light.light_energy = 0.6
		_lens_light.omni_range = 1.8
		_lens_light.shadow_enabled = false
		_lens_light.position = Vector3(0.0, 0.0, MUZZLE_Z - 0.15)
		_head.add_child(_lens_light)
	# decals / stencils
	DetailKit.decal(_head, "vent", Vector2(0.3, 0.12), Vector3(0.222, 0.0, 0.05), Vector3(0.0, 90.0, 0.0))
	DetailKit.decal(_head, "vent", Vector2(0.3, 0.12), Vector3(-0.222, 0.0, 0.05), Vector3(0.0, -90.0, 0.0))
	DetailKit.decal_text(_head, "LUMEN-X 4000", Vector3(0.0, 0.0, 0.252), Vector3.ZERO, 32, Color(0.08, 0.08, 0.1), 0.0013)
	DetailKit.decal_text(root, "PRJ-147\nWL CAMPUS AV DEPT", Vector3(0.0, hub_y + 0.2, -0.101), Vector3(0.0, 180.0, 0.0), 32, Color(0.08, 0.08, 0.1), 0.0014)

	# laser (unit length along -Z, scaled by synced length) + impact dot. Own thin build (core 0.015 m,
	# halo radius <= 0.06 m that fades over the last 3 m) so it never blinds the victim.
	_laser = _build_pointer_laser()
	_laser.name = "PointerLaser"
	_laser.position = Vector3(0.0, 0.0, MUZZLE_Z)
	_laser.visible = false
	_head.add_child(_laser)
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.04
	dot_mesh.height = 0.08
	_laser_dot = MeshInstance3D.new()
	_laser_dot.name = "LaserDot"
	_laser_dot.mesh = dot_mesh
	_laser_dot.material_override = _glow_mat(Color(1.0, 0.25, 0.2), 10.0)
	_laser_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser_dot.visible = false
	# dot lives in head space (the laser node is z-scaled by the synced length)
	var dot_anchor := Node3D.new()
	dot_anchor.name = "LaserDotAnchor"
	dot_anchor.position = Vector3(0.0, 0.0, MUZZLE_Z)
	_head.add_child(dot_anchor)
	dot_anchor.add_child(_laser_dot)

	# --- holo slide "NEXT SLIDE" (faces the front / victim, -Z)
	_slide_root = Node3D.new()
	_slide_root.name = "HoloSlide"
	_slide_root.position = Vector3(0.0, 2.55, 0.0)
	_slide_root.rotation.y = PI
	root.add_child(_slide_root)
	var panel: Node3D = EnemyFXScript.make_holo_panel(Vector2(1.1, 0.62), COL_SLIDE)
	var pmi: MeshInstance3D = panel.get_node_or_null(^"Panel") as MeshInstance3D
	if pmi != null:
		var pm: Material = _r1_cache.get("sn_panel_mat")
		if pm == null:
			pm = pmi.material_override
			_r1_cache["sn_panel_mat"] = pm
		pmi.material_override = pm  # one shared ShaderMaterial for every sniper
	_slide_root.add_child(panel)
	_title_label = EnemyFXScript.make_neon_sign("NEXT SLIDE", Color(1.0, 0.95, 0.85), 0.16, false)
	_title_label.position = Vector3(0.0, 0.44, 0.01)
	_slide_root.add_child(_title_label)
	_slide_label = EnemyFXScript.make_neon_sign(SLIDE_TEXTS[0], COL_SLIDE.lerp(Color.WHITE, 0.5), 0.06, false)
	_slide_label.position = Vector3(0.0, 0.0, 0.02)
	_slide_root.add_child(_slide_label)
	# back side of the slide (readable from behind too)
	var back: Label3D = EnemyFXScript.make_neon_sign("NEXT SLIDE", COL_SLIDE, 0.12, false)
	back.position = Vector3(0.0, 0.44, -0.01)
	back.rotation.y = PI
	back.double_sided = false
	_title_label.double_sided = false
	_slide_label.double_sided = false
	_slide_root.add_child(back)
	# projector beam cone from the head up to the slide (subtle; shared mesh + material)
	var beam_mat: StandardMaterial3D = _r1_cache.get("sn_beam_mat")
	var cone: CylinderMesh = _r1_cache.get("sn_beam")
	if beam_mat == null or cone == null:
		beam_mat = _glow_mat(Color(COL_SLIDE.r, COL_SLIDE.g, COL_SLIDE.b, 0.12), 1.2)
		beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cone = CylinderMesh.new()
		cone.top_radius = 0.42
		cone.bottom_radius = 0.03
		cone.height = 0.5
		cone.radial_segments = 4
		cone.cap_top = false
		cone.cap_bottom = false
		_r1_cache["sn_beam_mat"] = beam_mat
		_r1_cache["sn_beam"] = cone
	var cone_mi := _mi(root, cone, beam_mat, Vector3(0.0, hub_y + 1.1, 0.0), Vector3(0.0, 45.0, 0.0), "SlideBeam")
	cone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_damage_rig = DetailKit.add_damage_rig(root, hub_y + 0.3, 0.2)
	return root


## Idle micro-motion (visual only; all peers): head scans the room while idle, clicker fidgets.
## Cheap: no allocations; camera-distance gate every 12 frames. Head yaw snaps to 0 whenever aiming
## so the laser stays on the synced line.
var _r1_vis_tick: int = 0
var _r1_near: bool = true


func _r1_detail_visible() -> bool:
	_r1_vis_tick -= 1
	if _r1_vis_tick <= 0:
		_r1_vis_tick = 12
		var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
		_r1_near = cam == null or cam.global_position.distance_squared_to(global_position) < 1600.0  # 40 m
	return _r1_near


func _animate_detail(dt: float) -> void:
	if _head == null:
		return
	if _v_state != 0 or is_dead or _showcase:
		_head.rotation.y = 0.0
		return
	if not _r1_detail_visible():
		return
	var want: float = sin(_vis_t * 0.55 + _r1_phase) * 0.4 + sin(_vis_t * 1.7 + _r1_phase * 2.0) * 0.06
	_head.rotation.y = lerpf(_head.rotation.y, want, clampf(dt * 4.0, 0.0, 1.0))
	if _clicker_arm != null:
		_clicker_arm.rotation.z = sin(_vis_t * 2.3 + _r1_phase) * 0.06


const LASER_CORE_W: float = 0.015
const LASER_HALO_W: float = 0.09  # radius 0.045 m; pulse peaks at x1.3 -> 0.0585 m (<= 0.06)
const LASER_FADE_M: float = 3.0
const LASER_HALO_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 col : source_color = vec4(1.0, 0.1, 0.06, 0.3);
uniform float energy = 2.0;
uniform float fade_frac = 0.1;
varying float t;
void vertex() {
	t = 0.5 - VERTEX.z;
}
void fragment() {
	float f = 1.0 - smoothstep(1.0 - clamp(fade_frac, 0.0, 1.0), 1.0, t);
	ALBEDO = col.rgb * energy;
	ALPHA = col.a * f;
}
"""

var _laser_halo_mat: ShaderMaterial = null
var _laser_core_mat: StandardMaterial3D = null


## Thin pointer laser: unit length along -Z (root is z-scaled by the beam length).
func _build_pointer_laser() -> Node3D:
	var root := Node3D.new()
	var core := MeshInstance3D.new()
	core.name = "Core"
	var cm := BoxMesh.new()
	cm.size = Vector3(LASER_CORE_W, LASER_CORE_W, 1.0)
	core.mesh = cm
	core.position = Vector3(0.0, 0.0, -0.5)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.material_override = _glow_mat(Color(1.0, 0.55, 0.5), 6.0)
	_laser_core_mat = core.material_override as StandardMaterial3D
	root.add_child(core)
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	var hm := BoxMesh.new()
	hm.size = Vector3(LASER_HALO_W, LASER_HALO_W, 1.0)
	halo.mesh = hm
	halo.position = Vector3(0.0, 0.0, -0.5)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = LASER_HALO_SHADER
	_laser_halo_mat = ShaderMaterial.new()
	_laser_halo_mat.shader = sh
	_laser_halo_mat.set_shader_parameter(&"col", Color(COL_LASER.r, COL_LASER.g, COL_LASER.b, 0.3))
	halo.material_override = _laser_halo_mat
	root.add_child(halo)
	return root


## Pulse the thin laser (k: 0.35 tracking .. 1.0 locked) and keep the halo fade at the last 3 m.
func _step_pointer_laser(k: float, t: float, length_m: float) -> void:
	if _laser == null:
		return
	var pulse: float = 0.5 + 0.5 * sin(t * lerpf(8.0, 30.0, clampf(k, 0.0, 1.0)))
	var core: Node3D = _laser.get_node_or_null(^"Core") as Node3D
	if core != null:
		var cw: float = 0.85 + 0.3 * k * pulse
		core.scale = Vector3(cw, cw, 1.0)
	var halo: Node3D = _laser.get_node_or_null(^"Halo") as Node3D
	if halo != null:
		var hw: float = 0.8 + 0.5 * k * pulse
		halo.scale = Vector3(hw, hw, 1.0)
	if _laser_halo_mat != null:
		_laser_halo_mat.set_shader_parameter(&"fade_frac", clampf(LASER_FADE_M / maxf(0.1, length_m), 0.0, 1.0))
		_laser_halo_mat.set_shader_parameter(&"energy", 1.4 + 1.2 * k)
	# Locked (final 0.6 s): strobe white/brighter so the "dodge now" window reads instantly.
	var locked: bool = k >= 0.99
	var strobe: float = (0.5 + 0.5 * sin(t * 40.0)) if locked else 0.0
	if _laser_core_mat != null:
		var cc: Color = Color(1.0, 0.55, 0.5).lerp(Color(1.0, 1.0, 1.0), 0.55 + 0.45 * strobe) if locked else Color(1.0, 0.55, 0.5)
		_laser_core_mat.albedo_color = cc
		_laser_core_mat.emission = cc
		_laser_core_mat.emission_energy_multiplier = (9.0 + 5.0 * strobe) if locked else 6.0
	if _laser_halo_mat != null:
		var hc: Color = COL_LASER.lerp(Color(1.0, 0.9, 0.9), 0.5 * strobe) if locked else COL_LASER
		_laser_halo_mat.set_shader_parameter(&"col", Color(hc.r, hc.g, hc.b, 0.38 if locked else 0.3))
