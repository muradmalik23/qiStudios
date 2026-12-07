extends "res://entities/enemies/EnemyBase.gd"
## BossBase: shared landmark-boss framework (GDD §4). Extend with
##   extends "res://entities/bosses/BossBase.gd"
## Provides:
##  - one-way HP-threshold phases: phase_thresholds (descending hp ratios) -> net_phase 1..N+1 (synced)
##      virtual _on_phase_entered(phase)  (host AND clients, once per phase; clients via synced net_phase)
##  - arena: arena_center / arena_radius (spawn opts), local cyberpunk dressing built on every peer:
##      _build_arena_dressing(root: Node3D)  virtual; default = neon ring + holo barrier posts
##      holo barrier ring (EnemyFX.make_holo_wall) shown while the fight is active (visual only)
##  - host scheduler:  after(sec, callable)  cancelled on death;  cooldown_ready(key) / start_cooldown(key, sec)
##  - adds: spawn_adds(type, base_count, radius)  -> EnemyService (count x GDD §8 BOSS_ADDS)
##  - boss bar: EventBus.boss_health_changed on every peer; boss_spawned / boss_defeated (registry id)
##  - debug_set_phase(n) for tests & screenshots
## Sub-bosses override _boss_tick(dt, target) (host) and _boss_visual_tick(dt) (all peers) instead of _ai_tick.

const EnemyFX = preload("res://entities/enemies/EnemyFX.gd")

## Descending hp ratios where phases change, e.g. [0.66, 0.33] -> 3 phases.
var phase_thresholds: Array[float] = [0.66, 0.33]
var arena_center: Vector3 = Vector3.INF
var arena_radius: float = 40.0
var arena_neon_color: Color = Color(1.0, 0.75, 0.15)   # Boilermaker gold
var arena_accent_color: Color = Color(0.1, 0.9, 1.0)   # cyber cyan
var holo_barrier_enabled: bool = true
## Seconds the fight has been active (host). Two-Minute-Warning style enrages read this.
var fight_time: float = 0.0
var fight_active: bool = false

var _arena_root: Node3D = null
var _holo_root: Node3D = null
var _phase_seen: int = 0
var _scheduled: Array = []   # [[time_left, Callable, run_while_stunned], ...]
var _cooldowns: Dictionary = {}
var _boss_time: float = 0.0


func _init() -> void:
	is_boss = true
	leash_radius = 0.0
	taunt_cooldown_sec = 12.0


func _ready() -> void:
	is_boss = true
	super._ready()
	if not arena_center.is_finite():
		arena_center = global_position
	_phase_seen = 0
	_build_arena()
	_apply_phase_visuals(maxi(1, net_phase))


func _apply_spawn_options(opts: Dictionary) -> void:
	var c: Variant = opts.get("arena_center", null)
	if c is Vector3 and (c as Vector3).is_finite():
		arena_center = c
	arena_radius = float(opts.get("arena_radius", arena_radius))
	_boss_spawn_options(opts)


## Virtual: extra spawn options.
@warning_ignore("unused_parameter")
func _boss_spawn_options(opts: Dictionary) -> void:
	pass


func _exit_tree() -> void:
	if _arena_root != null and is_instance_valid(_arena_root):
		_arena_root.queue_free()
	super._exit_tree()


# ---- phases -------------------------------------------------------------------------

func phase_count() -> int:
	return phase_thresholds.size() + 1


func _phase_for_ratio(r: float) -> int:
	var p: int = 1
	for t: float in phase_thresholds:
		if r <= t:
			p += 1
	return p


func _check_phase() -> void:
	if is_dead or max_hp <= 0.0:
		return
	var want: int = _phase_for_ratio(hp / max_hp)
	while net_phase < want:   # one-way: never decreases, never skips a phase entry
		net_phase += 1
		emit_boss_health(net_phase)
		_apply_phase_visuals(net_phase)
		try_taunt(&"phase", 1.0)


func _apply_phase_visuals(phase: int) -> void:
	while _phase_seen < phase:
		_phase_seen += 1
		_on_phase_entered(_phase_seen)


## Virtual: called once per phase on host AND clients (phase 1 at spawn). Host: start phase mechanics.
@warning_ignore("unused_parameter")
func _on_phase_entered(phase: int) -> void:
	pass


## Host/test: force phase n (sets hp just under the threshold so the normal one-way path runs).
func debug_set_phase(n: int) -> void:
	n = clampi(n, 1, phase_count())
	if n > 1 and is_net_authority():
		var t: float = phase_thresholds[n - 2]
		hp = minf(hp, max_hp * t - 1.0)
		_check_phase()
	elif not is_net_authority():
		net_phase = n
		_apply_phase_visuals(n)


# ---- tick ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	var dt: float = minf(delta, 0.1) if is_finite(delta) else 0.0
	_boss_time += dt
	if not is_dead:
		_tick_scheduler(dt)
		if not is_scheduler_frozen():   # attack cooldowns pause during stuns too
			for k: Variant in _cooldowns.keys():
				_cooldowns[k] = float(_cooldowns[k]) - dt
		# fight clock runs on wall time once engaged (stuns / lost target must not pause enrage timers)
		if fight_active:
			fight_time += dt
	super._physics_process(delta)
	if not is_dead:
		_check_phase()
		_boss_visual_tick(dt)
		_update_holo(dt)


func _ai_tick(delta: float, target: Node3D) -> void:
	if target != null and arena_center.is_finite():
		fight_active = true
	_boss_tick(delta, target)


## Virtual (host): boss AI. Default: walk toward target, stop at preferred_range.
func _boss_tick(delta: float, target: Node3D) -> void:
	super._ai_tick(delta, target)


func _client_visual_tick(delta: float) -> void:
	_apply_phase_visuals(net_phase)
	_boss_time += delta
	_boss_visual_tick(delta)
	_update_holo(delta)


## Virtual (all peers): animation / glow / phase visuals from synced state.
@warning_ignore("unused_parameter")
func _boss_visual_tick(delta: float) -> void:
	pass


# ---- scheduler / cooldowns (host) ---------------------------------------------------

## Schedule fn after sec (host). While the boss is stunned (EMP / stagger / brittle freeze / STUNNED
## state) the scheduler freezes: entries keep their remaining time and resume after the stun. Entries
## scheduled DURING a stun (e.g. stun-recovery like Apollo's liftoff) or with run_while_stunned=true
## keep ticking so recovery logic still runs.
func after(sec: float, fn: Callable, run_while_stunned: bool = false) -> void:
	_scheduled.append([maxf(0.0, sec), fn, run_while_stunned or is_scheduler_frozen()])


## Host: true while attack/phase timers are paused (boss stunned).
func is_scheduler_frozen() -> bool:
	if is_dead:
		return false
	return is_emp_stunned() or is_staggered() or is_brittle_frozen() or ai_state == AIState.STUNNED


func _tick_scheduler(dt: float) -> void:
	if _scheduled.is_empty():
		return
	var frozen: bool = is_scheduler_frozen()
	var due: Array = []
	var i: int = _scheduled.size() - 1
	while i >= 0:
		if frozen and not (_scheduled[i].size() > 2 and bool(_scheduled[i][2])):
			i -= 1
			continue
		_scheduled[i][0] = float(_scheduled[i][0]) - dt
		if float(_scheduled[i][0]) <= 0.0:
			due.append(_scheduled[i][1])
			_scheduled.remove_at(i)
		i -= 1
	due.reverse()
	for fn: Callable in due:
		if fn.is_valid() and not is_dead:
			fn.call()


func cooldown_ready(key: StringName) -> bool:
	return float(_cooldowns.get(key, 0.0)) <= 0.0


func start_cooldown(key: StringName, sec: float) -> void:
	_cooldowns[key] = sec


func _on_death(was_weakpoint_kill: bool, source: Node) -> void:
	_scheduled.clear()
	fight_active = false
	_boss_on_death(was_weakpoint_kill, source)


@warning_ignore("unused_parameter")
func _boss_on_death(was_weakpoint_kill: bool, source: Node) -> void:
	pass


# ---- adds ---------------------------------------------------------------------------

func get_enemy_service() -> Node:
	return get_tree().get_first_node_in_group(&"enemy_service") if is_inside_tree() else null


func spawn_adds(type_id: StringName, base_count: int, radius: float = 14.0, center: Vector3 = Vector3.INF) -> Array:
	if not is_net_authority():
		return []
	var svc: Node = get_enemy_service()
	if svc == null:
		return []
	var c: Vector3 = center if center.is_finite() else (arena_center if arena_center.is_finite() else global_position)
	return svc.call(&"spawn_adds", type_id, base_count, c, radius, {})


# ---- arena dressing (local on every peer) -------------------------------------------

func _build_arena() -> void:
	if _arena_root != null:
		return
	_arena_root = Node3D.new()
	_arena_root.name = "BossArena"
	_arena_root.top_level = true
	add_child(_arena_root)
	_arena_root.global_transform = Transform3D(Basis.IDENTITY, arena_center if arena_center.is_finite() else global_position)
	_build_arena_dressing(_arena_root)
	if holo_barrier_enabled:
		_holo_root = Node3D.new()
		_holo_root.name = "HoloBarrier"
		_arena_root.add_child(_holo_root)
		var segs: int = clampi(int(arena_radius * TAU / 9.0), 12, 36)
		for i in segs:
			var a: float = TAU * (float(i) + 0.5) / float(segs)
			var seg_len: float = arena_radius * TAU / float(segs) * 0.92
			var wall: Node3D = EnemyFX.make_holo_wall(seg_len, 4.0, arena_accent_color)
			wall.position = Vector3(cos(a) * arena_radius, 0.0, sin(a) * arena_radius)
			wall.rotation.y = -a + PI * 0.5
			_holo_root.add_child(wall)
		_holo_root.visible = false


## Virtual: add landmark-specific cyberpunk add-ons under root (positioned at arena_center, y = boss spawn y).
## Default: gold neon floor ring + 8 cyan pylons.
func _build_arena_dressing(root: Node3D) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = arena_radius - 0.25
	tm.outer_radius = arena_radius + 0.25
	tm.rings = 96
	ring.mesh = tm
	ring.scale = Vector3(1.0, 0.08, 1.0)
	ring.position.y = 0.05
	ring.material_override = EnemyFX.neon_material(arena_neon_color, 3.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	for i in 8:
		var a: float = TAU * float(i) / 8.0
		var pylon := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 5.0, 0.5)
		pylon.mesh = bm
		pylon.material_override = EnemyFX.hull_material(Color(0.08, 0.08, 0.1))
		pylon.position = Vector3(cos(a) * (arena_radius + 1.5), 2.5, sin(a) * (arena_radius + 1.5))
		root.add_child(pylon)
		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.12, 4.6, 0.56)
		strip.mesh = sm
		strip.material_override = EnemyFX.neon_material(arena_accent_color, 4.0)
		strip.position = pylon.position
		strip.rotation.y = -a
		root.add_child(strip)


func _update_holo(_dt: float) -> void:
	if _holo_root == null or not is_instance_valid(_holo_root):
		return
	var vis: bool = not is_dead and (fight_active or ai_state == AIState.CHASE or ai_state == AIState.ATTACK or ai_state == AIState.TELEGRAPH or ai_state == AIState.SPECIAL or ai_state == AIState.STUNNED or net_phase > 1)
	if _holo_root.visible != vis:
		_holo_root.visible = vis


func debug_showcase() -> void:
	fight_active = true
	if _holo_root != null:
		_holo_root.visible = true
