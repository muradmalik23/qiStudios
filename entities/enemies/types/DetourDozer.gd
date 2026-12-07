extends "res://entities/enemies/EnemyBase.gd"
## DETOUR DOZER (registry id `detour_dozer`): construction-bulldozer tank. GDD §3 #7.
## - 900 HP, 4 m/s. Front blade blocks 90% of damage coming from the front arc.
## - Bull charge: 1.2 s engine rev + horn + orange lane telegraph, then a 20 m charge (90 dmg + knockback).
##   Bonks into walls and stalls (stagger) -> free hits on the engine.
## - Drops orange construction barrels (local static obstacles on every peer, 20 s, capped).
## - Weakpoint: rear engine (3.0x, glowing). Roof: neon "DETOUR" arrow sign.
## Script-only enemy: visuals + collision are built procedurally before super._ready().

const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")

# ---- GDD stats / tuning
const DOZER_HP: float = 900.0
const DOZER_SPEED: float = 4.0
const TURN_SPEED: float = 2.4
const FRONT_BLOCK_FRACTION: float = 0.9          # blade eats 90%
const FRONT_ARC_DOT: float = 0.5                 # +-60 deg counts as "front"
const ENGINE_WEAKPOINT_MULT: float = 3.0

const CHARGE_DISTANCE: float = 20.0
const CHARGE_SPEED: float = 16.0
const CHARGE_DAMAGE: float = 90.0
const CHARGE_KNOCKBACK: float = 15.0
const CHARGE_KNOCK_UP: float = 5.0
const CHARGE_TELEGRAPH_SEC: float = 1.2
const CHARGE_COOLDOWN_SEC: float = 6.5
const CHARGE_MIN_RANGE: float = 5.0
const CHARGE_RECOVER_SEC: float = 1.1
const WALL_BONK_STAGGER_SEC: float = 1.6
const CHARGE_HIT_HALF_WIDTH: float = 2.0
const CHARGE_HIT_FRONT: float = 3.8

const BARREL_LIFE_SEC: float = 20.0
const BARREL_MAX_ALIVE: int = 6
const BARREL_DROP_INTERVAL_SEC: float = 8.0

const AUX_REVVING: int = 1
const AUX_CHARGING: int = 2

const COL_YELLOW := Color(0.96, 0.70, 0.08)
const COL_DARK := Color(0.10, 0.10, 0.12)
const COL_STEEL := Color(0.32, 0.33, 0.36)
const COL_ORANGE := Color(1.0, 0.42, 0.04)
const COL_AMBER := Color(1.0, 0.68, 0.10)
const COL_CYAN := Color(0.15, 0.95, 1.0)
const COL_ENGINE := Color(1.0, 0.28, 0.06)

enum Mode { DRIVE, REV, CHARGE, RECOVER }

var _mode: int = Mode.DRIVE
var _mode_timer: float = 0.0
var _charge_cd: float = 2.0
var _charge_dir: Vector3 = Vector3.FORWARD
var _charge_start: Vector3 = Vector3.ZERO
var _charge_hit_ids: Dictionary = {}
var _charge_candidates: Array = []   # cached at charge start (no per-frame group scans)
var _barrel_cd: float = 4.0
var _barrel_times: Array[float] = []
var _barrel_seq: int = 0
var _local_barrels: Array[Node3D] = []
var _showcase: bool = false

# visuals
var _engine_mat: StandardMaterial3D = null
var _beacon_mat: StandardMaterial3D = null
var _sign_mat: StandardMaterial3D = null
var _blade_root: Node3D = null
var _body_root: Node3D = null
var _wheels: Array[Node3D] = []
var _exhaust: Array[CPUParticles3D] = []
var _anim_t: float = 0.0


func _init() -> void:
	super._init()
	enemy_type = &"detour_dozer"
	enemy_display_name = "Detour Dozer"
	max_hp = DOZER_HP
	max_shield = 0.0
	move_speed = DOZER_SPEED
	preferred_range = 3.0
	bounty_credits = 90
	default_weakpoint_multiplier = ENGINE_WEAKPOINT_MULT
	taunt_pool = &"robot_dozer"
	death_despawn_delay_sec = 1.8


func _ready() -> void:
	# Build collision + visual first so EnemyBase adopts them (no fallback box/capsule).
	if get_node_or_null("BodyCollisionShape") == null:
		var cs := CollisionShape3D.new()
		cs.name = "BodyCollisionShape"
		var box := BoxShape3D.new()
		box.size = Vector3(2.9, 1.9, 4.6)
		cs.shape = box
		cs.position = Vector3(0.0, 1.0, -0.1)
		add_child(cs)
	if visual_root == null:
		visual_root = _build_dozer_visual()
	super._ready()


func knockback_scale() -> float:
	return 0.2


func _death_scrap_color() -> Color:
	return COL_ORANGE


# ==============================================================================
# Damage: frontal blade
# ==============================================================================

func _apply_damage_impl(amount: float, hit_pos: Vector3, source: Node, damage_type: StringName, is_weakpoint: bool) -> float:
	if is_net_authority() and not is_dead and not is_weakpoint and is_finite(amount) and amount > 0.0:
		if is_hit_from_front(hit_pos, source):
			amount *= (1.0 - FRONT_BLOCK_FRACTION)
			if is_inside_tree():
				net_fx(&"blade_clang", hit_pos if hit_pos.is_finite() else global_position + Vector3.UP)
	return super._apply_damage_impl(amount, hit_pos, source, damage_type, is_weakpoint)


## True if the hit comes from the blade arc. Uses the hit point when it is clearly off-center,
## otherwise the attacker position.
func is_hit_from_front(hit_pos: Vector3, source: Node) -> bool:
	if not is_inside_tree():
		return false
	var my: Vector3 = global_position
	var origin: Vector3 = Vector3.INF
	if hit_pos.is_finite():
		var d := Vector2(hit_pos.x - my.x, hit_pos.z - my.z)
		if d.length() > 0.6:
			origin = hit_pos
	if not origin.is_finite() and source != null and is_instance_valid(source) and source is Node3D:
		origin = (source as Node3D).global_position
	if not origin.is_finite():
		return false
	var to := Vector3(origin.x - my.x, 0.0, origin.z - my.z)
	if to.length_squared() < 0.04:
		return false
	return to.normalized().dot(_forward()) >= FRONT_ARC_DOT


func _forward() -> Vector3:
	var f: Vector3 = -global_basis.z if is_inside_tree() else -basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD


# ==============================================================================
# Host AI
# ==============================================================================

func _ai_tick(delta: float, target: Node3D) -> void:
	_charge_cd = maxf(0.0, _charge_cd - delta)
	_barrel_cd = maxf(0.0, _barrel_cd - delta)
	_mode_timer -= delta
	match _mode:
		Mode.REV:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			if _mode_timer <= 0.0:
				_begin_charge()
		Mode.CHARGE:
			_tick_charge(delta)
		Mode.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			if _mode_timer <= 0.0:
				_set_mode(Mode.DRIVE)
		_:
			_tick_drive(delta, target)
	_animate(delta)


func _tick_drive(delta: float, target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
		return
	var my: Vector3 = global_position
	var tp: Vector3 = target.global_position
	# Steer at a detour waypoint when walls block the direct line (EnemyBase navmesh / probe re-path).
	var wp: Vector3 = _repath_toward(tp, delta, target)
	safe_look_at_horizontal(wp, delta, TURN_SPEED)
	var flat := Vector3(tp.x - my.x, 0.0, tp.z - my.z)
	var dist: float = flat.length()
	var facing_dot: float = flat.normalized().dot(_forward()) if dist > 0.01 else 1.0
	var wflat := Vector3(wp.x - my.x, 0.0, wp.z - my.z)
	var steer_dot: float = wflat.normalized().dot(_forward()) if wflat.length() > 0.01 else facing_dot
	var spd: float = get_effective_move_speed() * clampf(0.35 + 0.65 * steer_dot, 0.2, 1.0)
	var fwd: Vector3 = _forward()
	if dist > preferred_range:
		velocity.x = move_toward(velocity.x, fwd.x * spd, 10.0 * delta)
		velocity.z = move_toward(velocity.z, fwd.z * spd, 10.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
	# Barrels while cruising.
	if _barrel_cd <= 0.0 and dist > 6.0:
		_barrel_cd = BARREL_DROP_INTERVAL_SEC
		drop_barrel(1)
	# Bull charge.
	if _charge_cd <= 0.0 and dist >= CHARGE_MIN_RANGE and dist <= CHARGE_DISTANCE and facing_dot > 0.9:
		if has_static_los_to_target(target):
			start_charge_telegraph(flat.normalized())


## Host: begin the 1.2 s rev telegraph toward dir (also used by debug_showcase).
func start_charge_telegraph(dir: Vector3, telegraph_sec: float = CHARGE_TELEGRAPH_SEC) -> void:
	if not is_net_authority() or is_dead:
		return
	var d := Vector3(dir.x, 0.0, dir.z)
	_charge_dir = d.normalized() if d.length_squared() > 1e-6 else _forward()
	_set_mode(Mode.REV, telegraph_sec)
	set_ai_state(AIState.TELEGRAPH)
	var from: Vector3 = global_position + Vector3(0.0, 0.15, 0.0)
	var right: Vector3 = _charge_dir.cross(Vector3.UP).normalized()
	telegraph_line(from, from + _charge_dir * CHARGE_DISTANCE, telegraph_sec, COL_ORANGE, 0.14)
	for side: float in [-1.0, 1.0]:
		var off: Vector3 = right * side * CHARGE_HIT_HALF_WIDTH
		telegraph_line(from + off, from + off + _charge_dir * CHARGE_DISTANCE, telegraph_sec, COL_AMBER, 0.08)
	net_fx_reliable(&"lane", global_position, _charge_dir, telegraph_sec)
	if _showcase:
		return  # capture harness: visuals only
	net_sfx(&"dozer_charge", global_position, 2.0)
	net_sfx(&"train_horn", global_position + Vector3.UP * 2.5, 0.0)
	try_taunt(&"attack", 0.6)


func _begin_charge() -> void:
	_set_mode(Mode.CHARGE, CHARGE_DISTANCE / CHARGE_SPEED + 0.4)
	set_ai_state(AIState.SPECIAL)
	_charge_start = global_position
	_charge_hit_ids.clear()
	_charge_candidates.clear()
	for p: Node3D in get_target_players():
		_charge_candidates.append(p)
	for n: Node in get_tree().get_nodes_in_group(&"robot_target"):
		_charge_candidates.append(n)
	for n2: Node in get_tree().get_nodes_in_group(&"player_faction_decoy"):
		_charge_candidates.append(n2)
	rotation.y = atan2(-_charge_dir.x, -_charge_dir.z)


func _tick_charge(delta: float) -> void:
	velocity.x = _charge_dir.x * CHARGE_SPEED
	velocity.z = _charge_dir.z * CHARGE_SPEED
	rotation.y = atan2(-_charge_dir.x, -_charge_dir.z)
	_check_charge_hits()
	var travelled: float = Vector2(global_position.x - _charge_start.x, global_position.z - _charge_start.z).length()
	var elapsed: float = CHARGE_DISTANCE / CHARGE_SPEED + 0.4 - _mode_timer
	if is_on_wall() and elapsed > 0.25 and _charge_hit_ids.is_empty():
		_end_charge(true)
	elif travelled >= CHARGE_DISTANCE or _mode_timer <= 0.0:
		_end_charge(false)


func _check_charge_hits() -> void:
	var my: Vector3 = global_position
	var fwd: Vector3 = _charge_dir
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	for cand: Variant in _charge_candidates:
		if not is_instance_valid(cand) or not (cand is Node3D):
			continue
		var v: Node3D = cand as Node3D
		var id: int = v.get_instance_id()
		if _charge_hit_ids.has(id):
			continue
		var rel: Vector3 = (v as Node3D).global_position - my
		var ahead: float = rel.dot(fwd)
		var side: float = absf(rel.dot(right))
		if ahead > -1.0 and ahead < CHARGE_HIT_FRONT and side < CHARGE_HIT_HALF_WIDTH and absf(rel.y) < 2.5:
			_charge_hit_ids[id] = true
			damage_player(v, CHARGE_DAMAGE, &"impact", (v as Node3D).global_position + Vector3.UP)
			push_player(v, fwd * CHARGE_KNOCKBACK + Vector3.UP * CHARGE_KNOCK_UP)
			net_fx(&"ram_hit", (v as Node3D).global_position + Vector3.UP, fwd)
			if v.is_in_group(&"player"):
				try_taunt(&"attack", 0.5)


func _end_charge(bonked: bool) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_charge_cd = CHARGE_COOLDOWN_SEC
	_set_mode(Mode.RECOVER, CHARGE_RECOVER_SEC)
	set_ai_state(AIState.ATTACK, CHARGE_RECOVER_SEC)
	if bonked:
		net_sfx(&"sfx_pete_stomp", global_position + _charge_dir * 2.4, 2.0)
		net_fx(&"ram_hit", global_position + _charge_dir * 2.4 + Vector3.UP, _charge_dir)
		apply_stagger(WALL_BONK_STAGGER_SEC, true)
	# Cover for the robot army: two barrels behind the dozer.
	drop_barrel(2)


func _set_mode(m: int, sec: float = 0.0) -> void:
	_mode = m
	_mode_timer = sec
	var aux: int = net_aux & ~(AUX_REVVING | AUX_CHARGING)
	if m == Mode.REV:
		aux |= AUX_REVVING
	elif m == Mode.CHARGE:
		aux |= AUX_CHARGING
	net_aux = aux


func _on_emp_stunned(_duration_sec: float, _source: Node) -> void:
	if _mode == Mode.REV or _mode == Mode.CHARGE:
		_set_mode(Mode.RECOVER, 0.5)


func _on_death(_was_weakpoint_kill: bool, _source: Node) -> void:
	_set_mode(Mode.DRIVE)


# ==============================================================================
# Barrels (host decides deterministic positions; every peer builds the same local obstacle)
# ==============================================================================

## Host: drop up to `count` barrels behind the dozer. Returns how many were dropped.
func drop_barrel(count: int = 1) -> int:
	if not is_net_authority() or not is_inside_tree():
		return 0
	var now: float = Time.get_ticks_msec() * 0.001
	var alive: Array[float] = []
	for t: float in _barrel_times:
		if now - t < BARREL_LIFE_SEC:
			alive.append(t)
	_barrel_times = alive
	var dropped: int = 0
	var back: Vector3 = -_forward()
	var right: Vector3 = _forward().cross(Vector3.UP).normalized()
	for i: int in count:
		if _barrel_times.size() >= BARREL_MAX_ALIVE:
			break
		_barrel_seq += 1
		var lateral: float = (1.1 if (_barrel_seq % 2) == 0 else -1.1) if count > 1 else 0.0
		var pos: Vector3 = global_position + back * 3.2 + right * lateral
		pos.y = global_position.y
		_barrel_times.append(now)
		net_fx_reliable(&"barrel", pos, back, BARREL_LIFE_SEC, StringName(str(_barrel_seq)))
		dropped += 1
	if dropped > 0 and not _showcase:
		net_sfx(&"sfx_pete_stomp", global_position + back * 3.0, -8.0)
	return dropped


func get_local_barrels() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for b: Variant in _local_barrels:
		if is_instance_valid(b):
			out.append(b as Node3D)
	_local_barrels = out
	return out.duplicate()


func _spawn_barrel_local(pos: Vector3, facing: Vector3, life: float) -> void:
	if not is_inside_tree():
		return
	var parent: Node = get_parent()
	if parent == null:
		parent = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var body := StaticBody3D.new()
	body.name = "DetourBarrel"
	body.collision_layer = PhysicsLayersScript.DYNAMIC_PROPS | PhysicsLayersScript.WORLD_STATIC
	body.collision_mask = 0
	body.add_to_group(&"detour_barrel")
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.36
	cyl.height = 1.05
	cs.shape = cyl
	cs.position = Vector3(0.0, 0.525, 0.0)
	body.add_child(cs)
	var orange: StandardMaterial3D = EnemyFXScript.hull_material(COL_ORANGE, 0.0, 0.55)
	var white: StandardMaterial3D = EnemyFXScript.hull_material(Color(0.95, 0.95, 0.95), 0.0, 0.3, Color(1, 1, 1), 0.6)
	var drum := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.30
	dm.bottom_radius = 0.36
	dm.height = 1.0
	dm.radial_segments = 14
	drum.mesh = dm
	drum.material_override = orange
	drum.position = Vector3(0.0, 0.52, 0.0)
	body.add_child(drum)
	for k: int in 2:
		var stripe := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		var y: float = 0.38 + 0.3 * float(k)
		var r: float = lerpf(0.365, 0.305, y / 1.0) + 0.012
		sm.top_radius = r
		sm.bottom_radius = r + 0.008
		sm.height = 0.1
		sm.radial_segments = 14
		stripe.mesh = sm
		stripe.material_override = white
		stripe.position = Vector3(0.0, y, 0.0)
		stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(stripe)
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.46
	bm.bottom_radius = 0.48
	bm.height = 0.07
	bm.radial_segments = 14
	base.mesh = bm
	base.material_override = EnemyFXScript.hull_material(COL_DARK, 0.1, 0.9)
	base.position = Vector3(0.0, 0.035, 0.0)
	body.add_child(base)
	var lamp := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.08
	lm.height = 0.16
	lm.radial_segments = 8
	lm.rings = 4
	lamp.mesh = lm
	lamp.material_override = EnemyFXScript.neon_material(COL_AMBER, 6.0)
	lamp.position = Vector3(0.0, 1.1, 0.0)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(lamp)
	parent.add_child(body)
	body.global_position = pos
	if facing.length_squared() > 1e-6:
		body.rotation.y = atan2(-facing.x, -facing.z)
	# Blink the amber lamp (cosmetic, local).
	var tw: Tween = lamp.create_tween().set_loops()
	tw.tween_property(lamp, "visible", false, 0.0).set_delay(0.45)
	tw.tween_property(lamp, "visible", true, 0.0).set_delay(0.45)
	# Thunk-down drop.
	drum.position.y = 1.6
	var tw2: Tween = drum.create_tween()
	tw2.tween_property(drum, "position:y", 0.52, 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	get_tree().create_timer(maxf(0.5, life), false).timeout.connect(body.queue_free)
	_local_barrels.append(body)


# ==============================================================================
# All-peer FX
# ==============================================================================

func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"barrel":
			_spawn_barrel_local(a, b, f)
		&"blade_clang":
			_spark_burst(a, Color(1.0, 0.85, 0.4), 0.35, 10)
		&"ram_hit":
			_spark_burst(a, COL_ORANGE, 0.6, 18)
		&"lane":
			_spawn_lane_local(a, b, f)
		_:
			super._play_fx(kind, a, b, f, s)


## Translucent "ROAD WORK" lane on the ground showing exactly where the charge goes.
func _spawn_lane_local(origin: Vector3, dir: Vector3, duration: float) -> void:
	if not is_inside_tree() or not origin.is_finite() or dir.length_squared() < 1e-6:
		return
	var host: Node = get_parent() if get_parent() != null else get_tree().root
	var lane := Node3D.new()
	lane.name = "DozerLane"
	host.add_child(lane)
	lane.global_position = origin + Vector3(0.0, 0.04, 0.0)
	lane.rotation.y = atan2(-dir.x, -dir.z)
	var fill := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(CHARGE_HIT_HALF_WIDTH * 2.0, 0.02, CHARGE_DISTANCE)
	fill.mesh = fm
	fill.position = Vector3(0.0, 0.0, -CHARGE_DISTANCE * 0.5)
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill.material_override = EnemyFXScript.neon_material(Color(1.0, 0.4, 0.05, 0.22), 1.6, true)
	lane.add_child(fill)
	# Chevrons pointing along the charge.
	var chev_mat: StandardMaterial3D = EnemyFXScript.neon_material(Color(1.0, 0.55, 0.1, 0.75), 3.5, true)
	var n: int = int(CHARGE_DISTANCE / 2.5)
	for i: int in n:
		for side: float in [-1.0, 1.0]:
			var c := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(1.3, 0.025, 0.22)
			c.mesh = cm
			c.material_override = chev_mat
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.position = Vector3(side * 0.55, 0.01, -1.6 - 2.5 * float(i) + 0.38)
			c.rotation.y = side * -0.6
			lane.add_child(c)
	get_tree().create_timer(maxf(0.1, duration) + 0.15, false).timeout.connect(lane.queue_free)


func _spark_burst(pos: Vector3, color: Color, spread: float, amount: int) -> void:
	if not is_inside_tree() or not pos.is_finite():
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.45
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3(0.0, -14.0, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = spread
	var m := BoxMesh.new()
	m.size = Vector3(0.04, 0.04, 0.16)
	m.material = EnemyFXScript.neon_material(color, 5.0)
	p.mesh = m
	p.local_coords = false
	var host: Node = get_parent() if get_parent() != null else get_tree().root
	host.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.2, false).timeout.connect(p.queue_free)


# ==============================================================================
# Animation (host from _ai_tick, clients from _client_visual_tick)
# ==============================================================================

func _client_visual_tick(delta: float) -> void:
	_animate(delta)


func _animate(delta: float) -> void:
	_anim_t += delta
	var revving: bool = (net_aux & AUX_REVVING) != 0
	var charging: bool = (net_aux & AUX_CHARGING) != 0
	var hot: bool = revving or charging
	var spd: float = Vector2(velocity.x, velocity.z).length()
	# Gameplay-readable state (always, every peer): blade lift telegraph + emissive state.
	if _blade_root != null:
		var target_y: float = 0.35 if revving else (0.0 if charging else 0.12)
		_blade_root.position.y = lerpf(_blade_root.position.y, target_y, clampf(delta * 8.0, 0.0, 1.0))
	if _engine_mat != null:
		var e: float = 3.0 + sin(_anim_t * 4.0) * 0.8
		if revving:
			e = 7.0 + sin(_anim_t * 40.0) * 2.0
		elif charging:
			e = 8.0
		_engine_mat.emission_energy_multiplier = e
	if _beacon_mat != null:
		var hz: float = 7.0 if hot else 2.0
		_beacon_mat.emission_energy_multiplier = 9.0 if fmod(_anim_t * hz, 1.0) < 0.5 else 0.6
	if _sign_mat != null:
		_sign_mat.emission_energy_multiplier = (5.5 if hot else 3.2) + (0.6 if fmod(_anim_t * 1.7, 1.0) < 0.08 else 0.0)
	for ex: CPUParticles3D in _exhaust:
		if is_instance_valid(ex):
			ex.emitting = hot or spd > 0.5 or _showcase
			ex.initial_velocity_max = 5.0 if hot else 2.2
	_dz_tread += delta * (spd + (5.0 if revving else 0.0))  # metres of belt travel
	# LOD: cosmetic motion only on screen and within 60 m (re-evaluated 4x/s; no allocations).
	_dz_lod_t -= delta
	if _dz_lod_t <= 0.0:
		_dz_lod_t = 0.25
		_dz_near = _dz_on_screen()
		if _dz_dmg_rig != null:
			KitScript.set_damage_level(_dz_dmg_rig, 2 if is_dead else KitScript.damage_level_for_ratio(get_hp_ratio()))
	if not _dz_near and not _showcase:
		return
	# Sprockets + scrolling tread belt (shader instance uniform -> shared material stays shared).
	var roll: float = _dz_tread / 0.4
	for w: Node3D in _wheels:
		if is_instance_valid(w):
			w.rotation.x = -roll
	if _dz_belt_mi != null:
		_dz_belt_mi.set_instance_shader_parameter(&"scroll", _dz_tread)
	# Engine rev shake / idle diesel shudder.
	if _body_root != null:
		if revving:
			_body_root.position = Vector3(sin(_anim_t * 61.0) * 0.025, 0.02 + absf(sin(_anim_t * 47.0)) * 0.03, 0.0)
			_body_root.rotation.x = -0.035
		elif charging:
			_body_root.position = Vector3(0.0, absf(sin(_anim_t * 30.0)) * 0.02, 0.0)
			_body_root.rotation.x = -0.06
		else:
			_body_root.position = Vector3(sin(_anim_t * 23.0) * 0.002, sin(_anim_t * 31.0) * 0.004 + absf(sin(_anim_t * 9.0)) * 0.008 * minf(1.0, spd), 0.0)
			_body_root.rotation.x = sin(_anim_t * 1.3) * 0.004
	# Roof sign rocks on its posts; leans back into the wind on a ram.
	if _dz_sign != null:
		_dz_sign.rotation.x = sin(_anim_t * 2.1) * 0.012 + (0.05 if charging else 0.0)
		_dz_sign.rotation.z = sin(_anim_t * 1.7 + 0.6) * 0.01


func _dz_on_screen() -> bool:
	if not is_inside_tree():
		return false
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return false
	var p: Vector3 = global_position + Vector3(0.0, 1.2, 0.0)
	return cam.global_position.distance_squared_to(p) < 3600.0 and cam.is_position_in_frustum(p)


# ==============================================================================
# Debug
# ==============================================================================

## Screenshot pose: blade raised, engine screaming, charge lane telegraphed, a couple of barrels down.
func debug_showcase() -> void:
	_showcase = true
	if not is_net_authority():
		return
	rotation.y = -PI * 0.5  # face +X so the lane runs across the studio floor
	start_charge_telegraph(_forward(), 30.0)
	_mode_timer = 30.0
	_barrel_times.clear()
	drop_barrel(2)
	for i: int in 12:
		_animate(0.05)


# ==============================================================================
# Procedural visual
# ==============================================================================

## AAA pass: EnemyMeshKit bevelled parts merged per material (one MeshInstance per material per
## moving part, ~25 total), PBR paint/metal, hazard + chevron decals, DETOUR LED signage, stencil
## serials, emissive eyes, shader-scrolled tread belts, cone-launcher racks, damage rig.

const KitScript = preload("res://entities/enemies/EnemyMeshKit.gd")
const DZ_SERIAL := "DD-66"
const DZ_BELT_SHADER := """
shader_type spatial;
instance uniform float scroll = 0.0;
varying vec3 lp;
void vertex() {
	lp = VERTEX;
}
void fragment() {
	float v = (lp.y > 0.42 ? lp.z : -lp.z) + scroll;
	float f = fract(v * 4.0);
	float cleat = smoothstep(0.04, 0.1, f) * (1.0 - smoothstep(0.4, 0.46, f));
	float pin = 1.0 - smoothstep(0.0, 0.05, abs(f - 0.72));
	ALBEDO = mix(vec3(0.028, 0.028, 0.03), vec3(0.16, 0.155, 0.15), cleat) + vec3(0.05) * pin;
	ROUGHNESS = mix(0.95, 0.5, cleat);
	METALLIC = cleat * 0.55;
}
"""

static var _dz_mesh_cache: Dictionary = {}

var _dz_belt_mi: MeshInstance3D = null
var _dz_sign: Node3D = null
var _dz_dmg_rig: Node3D = null
var _dz_lod_t: float = 0.0
var _dz_near: bool = false
var _dz_tread: float = 0.0


static func _dz_xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)), pos)


## Transform that maps a +Y mesh of length |b-a| onto the segment a->b.
static func _dz_seg(a: Vector3, b: Vector3) -> Transform3D:
	var d: Vector3 = b - a
	var bas := Basis()
	if d.length_squared() > 1e-8:
		var n: Vector3 = d.normalized()
		if absf(n.dot(Vector3.UP)) < 0.9999:
			bas = Basis(Quaternion(Vector3.UP, n))
		elif n.y < 0.0:
			bas = Basis(Vector3.RIGHT, PI)
	return Transform3D(bas, (a + b) * 0.5)


static func _dz_quad(size: Vector2) -> QuadMesh:
	var key := "q|%.3f|%.3f" % [size.x, size.y]
	var q: QuadMesh = _dz_mesh_cache.get(key) as QuadMesh
	if q == null:
		q = QuadMesh.new()
		q.size = size
		_dz_mesh_cache[key] = q
	return q


## Tapered primitive (traffic cones). Only merged with other primitives (same vertex format).
static func _dz_taper(r_top: float, r_bot: float, h: float, segs: int) -> CylinderMesh:
	var key := "t|%.3f|%.3f|%.3f|%d" % [r_top, r_bot, h, segs]
	var c: CylinderMesh = _dz_mesh_cache.get(key) as CylinderMesh
	if c == null:
		c = CylinderMesh.new()
		c.top_radius = r_top
		c.bottom_radius = r_bot
		c.height = h
		c.radial_segments = segs
		c.rings = 1
		_dz_mesh_cache[key] = c
	return c


static func _dz_belt_material() -> ShaderMaterial:
	var m: ShaderMaterial = _dz_mesh_cache.get("belt_mat") as ShaderMaterial
	if m == null:
		var sh := Shader.new()
		sh.code = DZ_BELT_SHADER
		m = ShaderMaterial.new()
		m.shader = sh
		_dz_mesh_cache["belt_mat"] = m
	return m


static func _dz_add(g: Dictionary, tag: String, mat: Material, mesh: Mesh, xf: Transform3D) -> void:
	if not g.has(tag):
		g[tag] = [mat, []]
	(g[tag][1] as Array).append([mesh, xf])


static func _dz_bx(g: Dictionary, tag: String, mat: Material, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, bevel: float = 0.03) -> void:
	_dz_add(g, tag, mat, KitScript.bevel_box(size, bevel), _dz_xf(pos, rot_deg))


static func _dz_cy(g: Dictionary, tag: String, mat: Material, r: float, h: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, segs: int = 16, bevel: float = 0.015) -> void:
	_dz_add(g, tag, mat, KitScript.bevel_cyl(r, h, segs, bevel), _dz_xf(pos, rot_deg))


static func _dz_sg(g: Dictionary, tag: String, mat: Material, a: Vector3, b: Vector3, r: float, segs: int = 12) -> void:
	_dz_add(g, tag, mat, KitScript.bevel_cyl(r, maxf(0.01, a.distance_to(b)), segs, r * 0.2), _dz_seg(a, b))


static func _dz_dc(g: Dictionary, pattern: String, size: Vector2, xf: Transform3D) -> void:
	_dz_add(g, "decal_" + pattern, KitScript.mat_decal(pattern), _dz_quad(size), xf)


## Bake each group into ONE cached ArrayMesh (shared by every dozer) + one MeshInstance.
func _dz_flush(parent: Node3D, g: Dictionary, prefix: String) -> Dictionary:
	var out: Dictionary = {}
	for tag: String in g:
		var entry: Array = g[tag]
		var key: String = prefix + "|" + tag
		var mesh: ArrayMesh = _dz_mesh_cache.get(key) as ArrayMesh
		if mesh == null:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for p: Array in entry[1]:
				st.append_from(p[0] as Mesh, 0, p[1] as Transform3D)
			mesh = st.commit()
			_dz_mesh_cache[key] = mesh
		var mi := MeshInstance3D.new()
		mi.name = prefix + "_" + tag
		mi.mesh = mesh
		mi.material_override = entry[0] as Material
		if tag.begins_with("decal_") or tag.begins_with("glow"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		out[tag] = mi
	return out


func _dz_label(parent: Node3D, text: String, pos: Vector3, rot_deg: Vector3, font_px: int, px: float, col: Color, outline: Color) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = font_px
	lbl.outline_size = 14
	lbl.pixel_size = px
	lbl.modulate = col
	lbl.outline_modulate = outline
	lbl.shaded = false
	lbl.double_sided = false
	lbl.position = pos
	lbl.rotation_degrees = rot_deg
	lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(lbl)
	return lbl


func _build_dozer_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	_body_root = body
	_wheels.clear()
	_exhaust.clear()

	var orange: StandardMaterial3D = KitScript.mat_paint(Color(1.0, 0.4, 0.035), 0.4, 0.2, true)
	var gun: StandardMaterial3D = KitScript.mat_gunmetal()
	var steel: StandardMaterial3D = KitScript.mat_steel()
	var roller: StandardMaterial3D = KitScript.mat_metal(Color(0.38, 0.38, 0.4), 0.42)
	var visor: StandardMaterial3D = KitScript.mat_glass_visor(Color(0.03, 0.06, 0.08, 1.0), Color(0.0, 0.22, 0.26))
	var white_l: StandardMaterial3D = KitScript.mat_emissive(Color(1.0, 0.95, 0.82), 5.0)
	var neon_o: StandardMaterial3D = KitScript.mat_emissive(COL_ORANGE, 4.0)
	var cone_o: StandardMaterial3D = KitScript.mat_paint(Color(1.0, 0.33, 0.02), 0.55, 0.0)
	var cone_w: StandardMaterial3D = KitScript.mat_emissive(Color(0.95, 0.95, 0.9), 1.2)

	# --- Tracks (root, static): shader-scrolled rubber belts + gunmetal frames / road wheels.
	var tg: Dictionary = {}
	var belt: ShaderMaterial = _dz_belt_material()
	for side: float in [-1.0, 1.0]:
		var tx: float = side * 1.2
		_dz_bx(tg, "belt", belt, Vector3(0.6, 0.08, 3.5), Vector3(tx, 0.8, 0.0), Vector3.ZERO, 0.02)
		_dz_bx(tg, "belt", belt, Vector3(0.6, 0.08, 3.3), Vector3(tx, 0.04, 0.0), Vector3.ZERO, 0.02)
		for ez: float in [-1.75, 1.75]:
			_dz_cy(tg, "belt", belt, 0.4, 0.6, Vector3(tx, 0.42, ez), Vector3(0, 0, 90), 20, 0.03)
		_dz_bx(tg, "gun", gun, Vector3(0.5, 0.56, 3.3), Vector3(tx, 0.42, 0.0), Vector3.ZERO, 0.04)
		for rz: float in [-1.05, -0.35, 0.35, 1.05]:
			_dz_cy(tg, "gun", gun, 0.19, 0.1, Vector3(tx + side * 0.26, 0.24, rz), Vector3(0, 0, 90), 16, 0.02)
			_dz_cy(tg, "gun", gun, 0.07, 0.04, Vector3(tx + side * 0.32, 0.24, rz), Vector3(0, 0, 90), 10, 0.01)
		_dz_bx(tg, "gun", gun, Vector3(0.06, 0.12, 2.3), Vector3(tx + side * 0.29, 0.56, 0.0), Vector3.ZERO, 0.02)
	var tmis: Dictionary = _dz_flush(root, tg, "dz_track")
	_dz_belt_mi = tmis.get("belt") as MeshInstance3D

	# --- Drive sprockets / idlers: one axle pivot each (both sides share the X axis) -> 2 MIs.
	for az: float in [-1.75, 1.75]:
		var axle := Node3D.new()
		axle.name = "Axle"
		axle.position = Vector3(0.0, 0.42, az)
		root.add_child(axle)
		var wg: Dictionary = {}
		for side2: float in [-1.0, 1.0]:
			_dz_cy(wg, "roller", roller, 0.34, 0.06, Vector3(side2 * 1.53, 0, 0), Vector3(0, 0, 90), 20, 0.015)
			_dz_cy(wg, "roller", roller, 0.12, 0.1, Vector3(side2 * 1.57, 0, 0), Vector3(0, 0, 90), 12, 0.02)
			for k: int in 3:
				_dz_bx(wg, "roller", roller, Vector3(0.03, 0.56, 0.07), Vector3(side2 * 1.565, 0, 0), Vector3(60.0 * float(k), 0, 0), 0.01)
		_dz_flush(axle, wg, "dz_axle")
		_wheels.append(axle)

	# --- Body (shakes as one): hull, fenders, hood, cab, engine bay, racks, launcher pod.
	var g: Dictionary = {}
	_dz_bx(g, "orange", orange, Vector3(1.9, 0.85, 3.3), Vector3(0, 1.2, 0.15), Vector3.ZERO, 0.08)
	_dz_bx(g, "gun", gun, Vector3(1.96, 0.06, 3.36), Vector3(0, 1.63, 0.15), Vector3.ZERO, 0.02)
	for side3: float in [-1.0, 1.0]:
		var fx: float = side3 * 1.2
		_dz_bx(g, "orange", orange, Vector3(0.72, 0.07, 4.1), Vector3(fx, 0.93, 0.0), Vector3.ZERO, 0.025)
		_dz_bx(g, "orange", orange, Vector3(0.72, 0.06, 0.45), Vector3(fx, 0.86, -2.2), Vector3(-25, 0, 0), 0.02)
		_dz_bx(g, "orange", orange, Vector3(0.72, 0.06, 0.45), Vector3(fx, 0.86, 2.2), Vector3(25, 0, 0), 0.02)
		_dz_bx(g, "gun", gun, Vector3(0.74, 0.03, 0.06), Vector3(fx, 0.97, -2.02), Vector3.ZERO, 0.01)
		# Hazard stripes along the front hull flank.
		for hz: int in 3:
			_dz_dc(g, "hazard", Vector2(0.4, 0.16), _dz_xf(Vector3(side3 * 0.953, 1.47, -1.2 + 0.42 * float(hz)), Vector3(0, side3 * 90.0, 0)))
		# Engine-bay side vents.
		_dz_dc(g, "vent", Vector2(0.46, 0.4), _dz_xf(Vector3(side3 * 0.878, 1.35, 1.95), Vector3(0, side3 * 90.0, 0)))
		# Cab grab rail.
		_dz_sg(g, "steel", steel, Vector3(side3 * 0.8, 1.8, 1.05), Vector3(side3 * 0.8, 2.5, 1.05), 0.022, 8)
		# Cone rack on the fender: rails + uprights + 3 traffic cones.
		for rx: float in [-0.16, 0.16]:
			_dz_bx(g, "steel", steel, Vector3(0.035, 0.035, 1.4), Vector3(fx + rx, 1.12, 0.78), Vector3.ZERO, 0.008)
			for uz: float in [0.08, 0.78, 1.48]:
				_dz_bx(g, "steel", steel, Vector3(0.035, 0.2, 0.035), Vector3(fx + rx, 1.04, uz), Vector3.ZERO, 0.008)
		for cz: float in [0.31, 0.78, 1.25]:
			_dz_add(g, "cone_o", cone_o, _dz_taper(0.19, 0.19, 0.04, 4), _dz_xf(Vector3(fx, 0.985, cz), Vector3(0, 45, 0)))
			_dz_add(g, "cone_o", cone_o, _dz_taper(0.025, 0.13, 0.5, 14), _dz_xf(Vector3(fx, 1.255, cz)))
			_dz_add(g, "cone_w", cone_w, _dz_taper(0.073, 0.094, 0.1, 14), _dz_xf(Vector3(fx, 1.255, cz)))
	# Hood (slopes forward) + vent.
	_dz_bx(g, "orange", orange, Vector3(1.7, 0.34, 1.3), Vector3(0, 1.75, -0.85), Vector3(-6, 0, 0), 0.07)
	_dz_dc(g, "vent", Vector2(0.7, 0.5), _dz_xf(Vector3(0, 1.925, -0.868), Vector3(-96, 0, 0)))
	# Front: bumper, headlights, grille.
	_dz_bx(g, "gun", gun, Vector3(1.7, 0.2, 0.18), Vector3(0, 0.98, -1.58), Vector3.ZERO, 0.04)
	for side4: float in [-1.0, 1.0]:
		_dz_bx(g, "gun", gun, Vector3(0.34, 0.2, 0.06), Vector3(side4 * 0.62, 1.38, -1.52), Vector3.ZERO, 0.02)
		_dz_bx(g, "glow_white", white_l, Vector3(0.26, 0.12, 0.04), Vector3(side4 * 0.62, 1.38, -1.555), Vector3.ZERO, 0.01)
	_dz_dc(g, "vent", Vector2(0.56, 0.3), _dz_xf(Vector3(0, 1.3, -1.503), Vector3(0, 180, 0)))
	# Cab: shell, roof, wraparound visor, LED brow panel.
	_dz_bx(g, "orange", orange, Vector3(1.5, 1.0, 1.35), Vector3(0, 2.15, 0.45), Vector3.ZERO, 0.08)
	_dz_bx(g, "gun", gun, Vector3(1.62, 0.1, 1.5), Vector3(0, 2.69, 0.45), Vector3.ZERO, 0.03)
	_dz_bx(g, "visor", visor, Vector3(1.32, 0.3, 0.05), Vector3(0, 2.28, -0.235), Vector3.ZERO, 0.02)
	for side5: float in [-1.0, 1.0]:
		_dz_bx(g, "visor", visor, Vector3(0.05, 0.3, 0.95), Vector3(side5 * 0.755, 2.3, 0.45), Vector3.ZERO, 0.015)
		_dz_bx(g, "gun", gun, Vector3(0.36, 0.05, 0.06), Vector3(side5 * 0.33, 2.38, -0.27), Vector3(0, 0, side5 * 14.0), 0.01)  # angry brow
	_dz_bx(g, "gun", gun, Vector3(1.2, 0.17, 0.05), Vector3(0, 2.56, -0.24), Vector3.ZERO, 0.015)
	# Roof: amber light bar + rotating-beacon domes (flash via the per-unit _beacon_mat).
	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.albedo_color = COL_AMBER
	_beacon_mat.emission_enabled = true
	_beacon_mat.emission = COL_AMBER
	_beacon_mat.emission_energy_multiplier = 6.0
	_beacon_mat.roughness = 0.15
	_dz_bx(g, "gun", gun, Vector3(1.0, 0.05, 0.14), Vector3(0, 2.765, -0.16), Vector3.ZERO, 0.015)
	_dz_bx(g, "glow_beacon", _beacon_mat, Vector3(0.9, 0.07, 0.09), Vector3(0, 2.82, -0.16), Vector3.ZERO, 0.02)
	for side6: float in [-1.0, 1.0]:
		_dz_cy(g, "gun", gun, 0.13, 0.06, Vector3(side6 * 0.62, 2.77, 1.0), Vector3.ZERO, 16, 0.015)
		_dz_cy(g, "glow_beacon", _beacon_mat, 0.1, 0.17, Vector3(side6 * 0.62, 2.885, 1.0), Vector3.ZERO, 14, 0.04)
		for cb: int in 3:
			_dz_bx(g, "steel", steel, Vector3(0.015, 0.18, 0.015), Vector3(side6 * 0.62 + cos(TAU * float(cb) / 3.0) * 0.115, 2.885, 1.0 + sin(TAU * float(cb) / 3.0) * 0.115), Vector3.ZERO, 0.004)
	# Engine bay (rear weakpoint): orange housing, glowing core behind a grille, neon octagon.
	_dz_bx(g, "orange", orange, Vector3(1.75, 1.0, 0.7), Vector3(0, 1.32, 1.95), Vector3.ZERO, 0.07)
	_dz_bx(g, "gun", gun, Vector3(1.9, 0.32, 0.3), Vector3(0, 0.72, 2.25), Vector3.ZERO, 0.05)  # counterweight
	for hx: int in 4:
		_dz_dc(g, "hazard", Vector2(0.46, 0.22), _dz_xf(Vector3(-0.69 + 0.46 * float(hx), 0.72, 2.402)))
	_engine_mat = StandardMaterial3D.new()
	_engine_mat.albedo_color = COL_ENGINE
	_engine_mat.emission_enabled = true
	_engine_mat.emission = COL_ENGINE
	_engine_mat.emission_energy_multiplier = 3.0
	_engine_mat.metallic = 0.2
	_engine_mat.roughness = 0.3
	_dz_cy(g, "glow_engine", _engine_mat, 0.34, 0.12, Vector3(0, 1.25, 2.33), Vector3(90, 0, 0), 20, 0.02)
	for gi: int in 5:
		_dz_bx(g, "gun", gun, Vector3(0.8, 0.045, 0.05), Vector3(0, 1.0 + 0.125 * float(gi), 2.42), Vector3.ZERO, 0.01)
	for oi: int in 8:
		var a: float = TAU * float(oi) / 8.0
		_dz_bx(g, "glow_orange", neon_o, Vector3(0.34, 0.05, 0.04), Vector3(cos(a) * 0.43, 1.25 + sin(a) * 0.43, 2.36), Vector3(0, 0, rad_to_deg(a) + 90.0), 0.01)
	# Exhaust stacks.
	for side7: float in [-1.0, 1.0]:
		_dz_cy(g, "steel", steel, 0.085, 1.05, Vector3(side7 * 0.72, 2.33, 1.75), Vector3.ZERO, 14, 0.02)
		_dz_cy(g, "glow_orange", neon_o, 0.11, 0.05, Vector3(side7 * 0.72, 2.6, 1.75), Vector3.ZERO, 14, 0.01)
		_dz_bx(g, "gun", gun, Vector3(0.2, 0.03, 0.2), Vector3(side7 * 0.72, 2.88, 1.79), Vector3(-25, 0, 0), 0.01)
	# Cone-launcher pod on the engine deck: 3 tubes tilted up-and-back, cone noses loaded.
	var pc := Vector3(0, 2.02, 1.95)
	var pd := Vector3(0, sin(deg_to_rad(20.0)), cos(deg_to_rad(20.0)))
	for sz: float in [-0.2, 0.2]:
		_dz_bx(g, "gun", gun, Vector3(0.86, 0.26, 0.08), pc + pd * sz, Vector3(-20, 0, 0), 0.02)
	_dz_bx(g, "steel", steel, Vector3(0.12, 0.26, 0.3), Vector3(0, 1.88, 1.8), Vector3.ZERO, 0.02)  # mount
	for tx2: float in [-0.27, 0.0, 0.27]:
		var ta: Vector3 = pc + Vector3(tx2, 0, 0) - pd * 0.34
		var tb: Vector3 = pc + Vector3(tx2, 0, 0) + pd * 0.34
		_dz_sg(g, "gun", gun, ta, tb, 0.105, 14)
		_dz_sg(g, "steel", steel, tb - pd * 0.02, tb + pd * 0.03, 0.115, 14)
		_dz_add(g, "cone_o", cone_o, _dz_taper(0.015, 0.085, 0.25, 12), _dz_seg(tb - pd * 0.05, tb + pd * 0.2))
		_dz_add(g, "cone_w", cone_w, _dz_taper(0.048, 0.062, 0.05, 12), _dz_seg(tb + pd * 0.05, tb + pd * 0.1))
	_dz_flush(body, g, "dz_body")
	KitScript.add_eyes(body, [Vector3(-0.33, 2.28, -0.27), Vector3(0.33, 2.28, -0.27)], Color(1.0, 0.22, 0.06), 0.06, Vector3(0, 0, -1), true, false)

	# Stencils + front LED marquee.
	_dz_label(body, "DETOUR", Vector3(0, 2.56, -0.268), Vector3(0, 180, 0), 72, 0.0024, Color(1.0, 0.6, 0.12), Color(0.5, 0.1, 0.0))
	for side8: float in [-1.0, 1.0]:
		KitScript.decal_text(body, DZ_SERIAL, Vector3(side8 * 0.756, 1.95, 0.6), Vector3(0, side8 * 90.0, 0), 64, Color(0.08, 0.06, 0.05), 0.0026)
		KitScript.decal_text(body, "ROAD CREW", Vector3(side8 * 0.953, 1.25, -0.75), Vector3(0, side8 * 90.0, 0), 44, Color(0.1, 0.07, 0.05), 0.0026)
	KitScript.decal_text(body, "ROAD WORK AHEAD", Vector3(0, 1.7, 2.302), Vector3.ZERO, 34, KitScript.STENCIL_WHITE, 0.0026)

	var eye_socket := Marker3D.new()
	eye_socket.name = "Socket_Eye"
	eye_socket.position = Vector3(0.0, 2.3, -0.3)
	body.add_child(eye_socket)
	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.0, 1.2, -2.4)
	body.add_child(muzzle)
	var wp := Marker3D.new()
	wp.name = "Socket_Weakpoint"
	wp.position = Vector3(0.0, 1.25, 2.3)
	wp.set_meta(&"weakpoint_radius", 0.6)
	wp.set_meta(&"weakpoint_multiplier", ENGINE_WEAKPOINT_MULT)
	wp.set_meta(&"weakpoint_id", &"rear_engine")
	body.add_child(wp)

	# --- DETOUR roof sign: LED board (both faces), neon border + arrow, rocks on its posts.
	var sign_root := Node3D.new()
	sign_root.name = "DetourSign"
	sign_root.position = Vector3(0.0, 2.74, 0.45)
	body.add_child(sign_root)
	_dz_sign = sign_root
	_sign_mat = StandardMaterial3D.new()
	_sign_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sign_mat.albedo_color = COL_ORANGE
	_sign_mat.emission_enabled = true
	_sign_mat.emission = COL_ORANGE
	_sign_mat.emission_energy_multiplier = 3.2
	var sg: Dictionary = {}
	for pz: float in [-0.45, 0.45]:
		_dz_bx(sg, "gun", gun, Vector3(0.07, 0.55, 0.07), Vector3(0.0, 0.27, pz), Vector3.ZERO, 0.012)
	_dz_bx(sg, "gun", gun, Vector3(0.1, 0.92, 2.52), Vector3(0.0, 0.98, 0.0), Vector3.ZERO, 0.03)
	for bz: float in [-1.235, 1.235]:
		_dz_bx(sg, "glow_sign", _sign_mat, Vector3(0.14, 0.86, 0.05), Vector3(0.0, 0.98, bz), Vector3.ZERO, 0.01)
	for by: float in [0.53, 1.43]:
		_dz_bx(sg, "glow_sign", _sign_mat, Vector3(0.14, 0.05, 2.52), Vector3(0.0, by, 0.0), Vector3.ZERO, 0.01)
	_dz_bx(sg, "glow_sign", _sign_mat, Vector3(0.16, 0.14, 1.05), Vector3(0.0, 0.8, 0.025), Vector3.ZERO, 0.01)
	_dz_bx(sg, "glow_sign", _sign_mat, Vector3(0.16, 0.14, 0.42), Vector3(0.0, 0.8 + 0.141, -0.55 + 0.141), Vector3(-45, 0, 0), 0.01)
	_dz_bx(sg, "glow_sign", _sign_mat, Vector3(0.16, 0.14, 0.42), Vector3(0.0, 0.8 - 0.141, -0.55 + 0.141), Vector3(45, 0, 0), 0.01)
	_dz_flush(sign_root, sg, "dz_sign")
	for side9: float in [-1.0, 1.0]:
		_dz_label(sign_root, "DETOUR", Vector3(side9 * 0.07, 1.17, 0.0), Vector3(0, side9 * 90.0, 0), 120, 0.0042, Color(1.0, 0.62, 0.18), Color(0.6, 0.12, 0.0))

	# --- Blade (front, -Z) on outboard push arms + lift rams.
	var blade := Node3D.new()
	blade.name = "Blade"
	blade.position = Vector3(0.0, 0.12, 0.0)
	body.add_child(blade)
	_blade_root = blade
	var bg: Dictionary = {}
	for side10: float in [-1.0, 1.0]:
		_dz_sg(bg, "steel", steel, Vector3(side10 * 1.72, 0.42, -0.6), Vector3(side10 * 1.72, 0.52, -2.1), 0.08, 12)
		_dz_cy(bg, "steel", steel, 0.13, 0.12, Vector3(side10 * 1.72, 0.42, -0.6), Vector3(0, 0, 90), 14, 0.02)
		_dz_sg(bg, "steel", steel, Vector3(side10 * 0.55, 1.45, -1.45), Vector3(side10 * 0.55, 1.15, -1.75), 0.075, 12)  # ram sleeve
		_dz_sg(bg, "steel", steel, Vector3(side10 * 0.55, 1.2, -1.7), Vector3(side10 * 0.55, 0.85, -2.06), 0.042, 10)  # ram rod
		_dz_bx(bg, "orange", orange, Vector3(0.14, 1.25, 0.5), Vector3(side10 * 1.68, 0.65, -2.2), Vector3.ZERO, 0.03)
	var slabs: Array = [[0.25, 0.42, 0.35], [0.65, 0.4, 0.0], [1.05, 0.4, -0.35]]
	for si: int in slabs.size():
		var s: Array = slabs[si]
		var spos := Vector3(0.0, float(s[0]), -2.25 - float(s[2]) * 0.18)
		var sbas := Basis(Vector3.RIGHT, float(s[2]))
		_dz_add(bg, "orange", orange, KitScript.bevel_box(Vector3(3.3, float(s[1]), 0.14), 0.03), Transform3D(sbas, spos))
		var face: Vector3 = spos + sbas * Vector3(0.0, 0.0, -0.073)
		var fb: Basis = sbas * Basis(Vector3.UP, PI)
		if si == 0:
			for hi: int in 7:
				_dz_dc(bg, "hazard", Vector2(0.46, 0.36), Transform3D(fb, face + sbas * Vector3(-1.38 + 0.46 * float(hi), 0.0, 0.0)))
		elif si == 1:
			for ci: int in 6:
				var cxp: float = -1.25 + 0.5 * float(ci)
				var turn: float = -PI * 0.5  # all chevrons point one way (matches DETOUR sign arrow)
				_dz_dc(bg, "chevron", Vector2(0.38, 0.46), Transform3D(fb * Basis(Vector3.BACK, turn), face + sbas * Vector3(cxp, 0.0, 0.0)))
	_dz_bx(bg, "steel", steel, Vector3(3.35, 0.1, 0.2), Vector3(0.0, 0.06, -2.34), Vector3.ZERO, 0.02)  # cutting edge
	_dz_bx(bg, "glow_orange", neon_o, Vector3(3.3, 0.05, 0.05), Vector3(0.0, 1.26, -2.26), Vector3.ZERO, 0.01)
	_dz_flush(blade, bg, "dz_blade")

	# --- Damage rig (smoke / sparks from the engine bay).
	_dz_dmg_rig = KitScript.add_damage_rig(body, 1.9, 0.5)
	set_meta(&"rig_driven_locally", true)  # EnemyBase central rig drive skips this robot
	_dz_dmg_rig.position = Vector3(0.0, 1.9, 1.9)

	# --- Exhaust smoke (all peers; toggled in _animate).
	var smoke_mesh: SphereMesh = _dz_mesh_cache.get("smoke") as SphereMesh
	if smoke_mesh == null:
		smoke_mesh = SphereMesh.new()
		smoke_mesh.radius = 0.12
		smoke_mesh.height = 0.24
		smoke_mesh.radial_segments = 6
		smoke_mesh.rings = 3
		var smoke := StandardMaterial3D.new()
		smoke.albedo_color = Color(0.18, 0.18, 0.2, 0.55)
		smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke_mesh.material = smoke
		_dz_mesh_cache["smoke"] = smoke_mesh
	for side11: float in [-1.0, 1.0]:
		var ex := CPUParticles3D.new()
		ex.position = Vector3(side11 * 0.72, 2.9, 1.75)
		ex.amount = 14
		ex.lifetime = 0.9
		ex.direction = Vector3(0.0, 1.0, 0.25)
		ex.spread = 14.0
		ex.initial_velocity_min = 1.2
		ex.initial_velocity_max = 2.2
		ex.gravity = Vector3(0.0, 0.6, 0.0)
		ex.scale_amount_min = 0.6
		ex.scale_amount_max = 1.4
		ex.mesh = smoke_mesh
		ex.local_coords = false
		ex.emitting = false
		body.add_child(ex)
		_exhaust.append(ex)
	return root


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	return KitScript.mi(parent, KitScript.bevel_box(size, 0.02), mat, pos)


func _cyl(parent: Node3D, r_top: float, _r_bot: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	return KitScript.mi(parent, KitScript.bevel_cyl(r_top, h, 16, 0.01), mat, pos)
