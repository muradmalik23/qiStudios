extends "res://entities/bosses/BossBase.gd"
## CARILLON OVERLORD: final landmark boss @ Purdue Bell Tower (GDD §4 boss 6). Registry id: carillon_overlord.
## Script-only, procedural. A cyber-carillon tower that stands on the Bell Tower plaza next to the real tower
## (offset SPAWN_OFFSET from the arena centre so it never clips the Map team's BellTowerBuilder model).
##
## Phases (thresholds 0.70 / 0.40 / 0.10):
##  P1 "Armored Carillon": tower armoured (body x0.6). A bell toll every 10 s (2 s chime build-up + gold ground
##     telegraph) sends an expanding shock ring: 50 dmg to GROUNDED players only (jump it like a skipping rope).
##     After each toll the 4 bell weakpoints (2.0x) open for 5 s and glow gold; closed bells take x0.35.
##  P2 "Hail Purdue Remix": synced beat clock (96 BPM). Shots that land on the beat (+-0.15 s) from players
##     deal +30%. Tolls now land every 16 beats (10 s), bells open 8 beats. The beat meter ramps
##     get_spawn_rate_mult() 1.25 -> 2.0 for Match's WaveDirector. Neon beat rings pulse on the tower.
##  P3 "Uprooted": the tower stands up on 4 buttress legs and walks (never closer than TOWER_CLEARANCE to the
##     real tower). Ground-slam pillars erupt under every player (telegraph_circle 1.4 s, then 60 dmg + launch).
##     AURELIUS core exposed (3.0x).
##  P4 "Last Bell": 60 s synced timer. On expiry the boss heals 20% max HP (once per expiry) and the timer
##     restarts. Tolls (8 s) + pillars + exposed core. On death: finale flag/meta for Match (see
##     docs/pve/requests/enemies_to_match_carillon_finale.md).
##
## Beat API (any peer; Weapons / HUD):  is_beat_active(), get_beat_bpm(), get_beat_period(), get_beat_time(),
##     get_beat_phase() (0..1 since last beat, -1 when inactive), is_on_beat(t = -1.0) (t = get_beat_time() snapshot),
##     get_beat_meter() (0..1). Match: get_spawn_rate_mult(). HUD: get_last_bell_remaining() (-1 when inactive).
## net_aux layout: bits 0-7 beat index (mod 256), 8-15 BPM (0 = beat off), 16-22 Last Bell seconds left,
##     23 bells open, 24 toll charging, 25 core exposed, 26 uprooted, 27 Last Bell active, 28 finale.
## No new EventBus signals (by design): Match reads get_spawn_rate_mult() and boss_defeated(&"carillon_overlord").

# ---- GDD tuning --------------------------------------------------------------------------
const CO_MAX_HP: float = 9000.0
const CO_MAX_SHIELD: float = 2000.0
const CO_BOUNTY: int = 500   # kill bounty; the 1,500 BB/player boss payout is Match's (boss reward)
const TOLL_INTERVAL_SEC: float = 10.0
const TOLL_INTERVAL_P4_SEC: float = 8.0
const TOLL_WARN_SEC: float = 2.0
const TOLL_DAMAGE: float = 50.0
const RING_SPEED: float = 15.0
const RING_START_R: float = 5.0   # starts at the (scaled) plinth edge
const RING_HALF_WIDTH: float = 0.7
const RING_GROUND_TOL: float = 0.45
const BELL_WINDOW_SEC: float = 5.0
const BELL_MULT: float = 2.0
const CORE_MULT: float = 3.0
const BELL_CLOSED_MULT: float = 0.35
const ARMOR_MULT_P1: float = 0.6
const CORE_CLOSED_MULT: float = 0.5
const BEAT_BPM: int = 96
const BEAT_WINDOW_SEC: float = 0.15
const BEAT_BONUS: float = 1.3
const BEAT_TOLL_EVERY: int = 16
const BEAT_WARN_BEATS: int = 3
const BEAT_BELL_BEATS: int = 8
const BEAT_METER_RAMP_SEC: float = 45.0
const SPAWN_MULT_MIN: float = 1.25
const SPAWN_MULT_MAX: float = 2.0
const WALK_SPEED: float = 3.2
const TOWER_CLEARANCE: float = 16.0
## Fallback only: EnemyRegistry arena "spawn" is the source of truth. If we were dropped within ON_TOWER_R of the
## tower centre (legacy/on-tower placement) we relocate to the same open plaza spot west of the tower (OSM-probed:
## nearest tree 27 m, clear of buildings) so the halos never clip the real tower or plaza trees.
const SPAWN_OFFSET: Vector3 = Vector3(-22.0, 0.0, 0.0)
const ON_TOWER_R: float = 8.0
## Colossus scale: the whole tower model (and its socket/weakpoint children) is built at 1x and scaled by
## CO_SCALE on the "Tower" node, so it stands ~31 m tall on the plaza beside the real Bell Tower.
const CO_SCALE: float = 1.65
const OSM_LOADER_PATH: String = "res://world/osm/OsmCampusLoader.gd"
const PILLAR_INTERVAL_P3: float = 6.0
const PILLAR_INTERVAL_P4: float = 7.0
const PILLAR_WARN_SEC: float = 1.4
const PILLAR_RADIUS: float = 3.0
const PILLAR_DAMAGE: float = 60.0
const PILLAR_LAUNCH: float = 9.0
const UPROOT_LOCK_SEC: float = 2.0
const UPROOT_RADIUS: float = 10.0   # the scaled buttress feet land ~9.9 m out
const UPROOT_DAMAGE: float = 40.0
const LAST_BELL_SEC: float = 60.0
const LAST_BELL_HEAL_FRAC: float = 0.2
const RAISE_M: float = 2.6
const Kit = preload("res://entities/enemies/EnemyMeshKit.gd")

# ---- net_aux bits -------------------------------------------------------------------------
const AUX_BEAT_MASK: int = 0xFF
const AUX_BPM_SHIFT: int = 8
const AUX_LB_SHIFT: int = 16
const AUX_BELLS_OPEN: int = 1 << 23
const AUX_CHARGING: int = 1 << 24
const AUX_CORE: int = 1 << 25
const AUX_UPROOTED: int = 1 << 26
const AUX_LAST_BELL: int = 1 << 27
const AUX_FINALE: int = 1 << 28

const GOLD: Color = Color(1.0, 0.74, 0.18)
const GOLD_HOT: Color = Color(1.0, 0.86, 0.4)
const CYAN: Color = Color(0.15, 0.9, 1.0)
const MAGENTA: Color = Color(1.0, 0.2, 0.75)
const ALERT_RED: Color = Color(1.0, 0.18, 0.12)
const BELL_NAMES: Array[String] = ["Socket_Bell0", "Socket_Bell1", "Socket_Bell2", "Socket_Bell3"]

# ---- public (tests / debug / Match) ---------------------------------------------------------
var toll_interval: float = TOLL_INTERVAL_SEC
var bell_window_sec: float = BELL_WINDOW_SEC
var last_bell_duration: float = LAST_BELL_SEC
var adds_enabled: bool = true
var toll_count: int = 0
var toll_times: Array[float] = []
var pillar_count: int = 0
var last_bell_heals: int = 0
var beat_hits: int = 0
var last_hit_on_beat: bool = false
var finale_triggered: bool = false
var phases_entered: Array[int] = []

# ---- host state ----------------------------------------------------------------------------
var _co_capture: bool = false
var _co_snapped: bool = false
var _co_clock: float = 0.0
var _co_toll_timer: float = TOLL_INTERVAL_SEC
var _co_charging: bool = false
var _co_bells_left: float = 0.0
var _co_core: bool = false
var _co_uprooted: bool = false
var _co_uproot_lock: float = 0.0
var _co_pillar_timer: float = 3.0
var _co_rings: Array = []     # [{c:Vector3, r:float, hit:Dictionary}]
var _co_pending: Array = []   # [{p:Vector3, t:float, r:float, dmg:float, launch:float, pillar:bool}]
var _co_beat_active: bool = false
var _co_beat_clock: float = 0.0
var _co_last_bell_active: bool = false
var _co_last_bell_left: float = 0.0
var _co_beat_fx_cd: float = 0.0

# ---- client beat sync ------------------------------------------------------------------------
var _co_cl_beat_on: bool = false
var _co_cl_last_hb: int = -1

# ---- weakpoints ----------------------------------------------------------------------------
var _co_bell_areas: Array[Area3D] = []
var _co_core_area: Area3D = null
var _co_wp_bells_state: int = -1
var _co_wp_core_state: int = -1
var _co_explicit_area: Area3D = null

# ---- visuals -------------------------------------------------------------------------------
var _v_body: Node3D = null
var _v_legs: Array = []          # [{thigh, shin, hip_j, knee_j, foot, dir}]
var _v_bells: Array[Node3D] = []
var _v_shutters: Array[Node3D] = []
var _v_shutter_base_y: Array[float] = []
var _v_plates: Array[Node3D] = []
var _v_rings: Array[MeshInstance3D] = []
var _v_hands: Array[Node3D] = []
var _v_label: Label3D = null
var _v_light: OmniLight3D = null
var _v_thruster: MeshInstance3D = null
var _v_dress_bells: Array[Node3D] = []
var _m_bell: StandardMaterial3D = null
var _m_core: StandardMaterial3D = null
var _m_ring: StandardMaterial3D = null
var _m_beam: StandardMaterial3D = null
var _m_trim: StandardMaterial3D = null
var _m_clock: StandardMaterial3D = null
var _m_halo: StandardMaterial3D = null
var _v_halo_pivots: Array[Node3D] = []   # tilted pivots (visible per phase)
var _v_halos: Array[Node3D] = []         # spinning bell-ring halos (child of pivot)
var _v_clappers: Array[Node3D] = []      # swinging clappers inside the 4 bells
var _vis_far_acc: float = 0.0
var _vis_t: float = 0.0
var _vis_ext: float = 0.0
var _vis_open: float = 0.0
var _vis_core: float = 0.0
var _fx_root: Node3D = null
var _fx_rings: Array = []    # [{node, mesh, glow, r, speed, max, mat}]
var _fx_pillars: Array = []  # [{node, t, mat}]
var _fx_flash: Array = []    # [{node, t, dur}]


func _init() -> void:
	super._init()
	enemy_type = &"carillon_overlord"
	registry_id = &"carillon_overlord"
	enemy_display_name = "CARILLON OVERLORD"
	boss_display_name = "CARILLON OVERLORD"
	max_hp = CO_MAX_HP
	max_shield = CO_MAX_SHIELD
	bounty_credits = CO_BOUNTY
	phase_thresholds = [0.70, 0.40, 0.10]
	taunt_pool = &"boss_carillon"
	move_speed = WALK_SPEED
	preferred_range = 12.0
	detection_range = 90.0
	default_weakpoint_multiplier = BELL_MULT
	can_be_staggered = false
	death_despawn_delay_sec = 5.0
	arena_neon_color = GOLD
	arena_accent_color = CYAN


func _ready() -> void:
	if get_node_or_null("BodyCollisionShape") == null:
		var cs := CollisionShape3D.new()
		cs.name = "BodyCollisionShape"
		var box := BoxShape3D.new()
		box.size = Vector3(3.6, 14.0, 3.6) * CO_SCALE
		cs.shape = box
		cs.position = Vector3(0.0, 7.0 * CO_SCALE, 0.0)
		add_child(cs)
	super._ready()
	_co_toll_timer = toll_interval


## Host, first physics tick (after the spawner/capture tool placed us): never stand on/inside the real Bell
## Tower and plant the feet on the plaza ground (terrain height + short ray, ignoring roofs above it).
func _co_ground_snap() -> void:
	_co_snapped = true
	if not is_inside_tree():
		return
	var p: Vector3 = global_position
	if arena_center.is_finite():
		var flat := Vector2(p.x - arena_center.x, p.z - arena_center.z)
		if flat.length() < ON_TOWER_R:
			p = Vector3(arena_center.x + SPAWN_OFFSET.x, p.y, arena_center.z + SPAWN_OFFSET.z)
		var away := Vector2(p.x - arena_center.x, p.z - arena_center.z)
		if away.length() > 0.1:
			rotation.y = atan2(-away.x, -away.y) + PI
			net_yaw = rotation.y
	var top: float = p.y + 3.0
	var bottom: float = p.y - 6.0
	if ResourceLoader.exists(OSM_LOADER_PATH):
		var ls: Script = load(OSM_LOADER_PATH) as Script
		if ls != null and ls.has_method(&"get_ground_height"):
			var h: Variant = ls.call(&"get_ground_height", Vector2(p.x, p.z))
			if (h is float or h is int) and is_finite(float(h)) and float(h) > -1000.0:
				top = float(h) + 3.0
				bottom = float(h) - 4.0
				p.y = float(h)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, top, p.z), Vector3(p.x, bottom, p.z), 1)
		q.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			p.y = (hit["position"] as Vector3).y
	global_position = p
	net_pos = p
	velocity = Vector3.ZERO


func _boss_spawn_options(opts: Dictionary) -> void:
	_co_capture = _as_bool(opts.get("capture", false))
	if _co_capture or not arena_center.is_finite():
		return
	# Deterministic on every peer (runs before tree entry): never stand inside the real Bell Tower.
	var flat := Vector2(position.x - arena_center.x, position.z - arena_center.z)
	if flat.length() < ON_TOWER_R:
		position = Vector3(arena_center.x + SPAWN_OFFSET.x, position.y, arena_center.z + SPAWN_OFFSET.z)
		net_pos = position
	# Face away from the real tower (forward = -Z local).
	var away := Vector2(position.x - arena_center.x, position.z - arena_center.z)
	if away.length() > 0.1:
		rotation.y = atan2(-away.x, -away.y) + PI
		net_yaw = rotation.y


func knockback_scale() -> float:
	return 0.05 if _co_uprooted else 0.0


func _death_scrap_color() -> Color:
	return GOLD


# =============================================================================================
# Public API
# =============================================================================================

func is_beat_active() -> bool:
	if is_dead:
		return false
	if is_net_authority():
		return _co_beat_active
	return ((net_aux >> AUX_BPM_SHIFT) & 0xFF) > 0


func get_beat_bpm() -> float:
	if not is_beat_active():
		return 0.0
	if is_net_authority():
		return float(BEAT_BPM)
	return float((net_aux >> AUX_BPM_SHIFT) & 0xFF)


func get_beat_period() -> float:
	var bpm: float = get_beat_bpm()
	return 60.0 / bpm if bpm > 0.0 else 60.0 / float(BEAT_BPM)


## Seconds on the shared beat clock (beat k lands at k * get_beat_period()). Snapshot this when a shot fires.
func get_beat_time() -> float:
	return _co_beat_clock


## 0..1 fraction of the current beat (0 = on the beat). -1 when the beat clock is off (not in P2).
func get_beat_phase() -> float:
	if not is_beat_active():
		return -1.0
	var p: float = get_beat_period()
	return fposmod(_co_beat_clock, p) / p


## True if beat-clock time t (default: now) is within +-BEAT_WINDOW_SEC of a beat. False when the beat is off.
func is_on_beat(t: float = -1.0) -> bool:
	if not is_beat_active():
		return false
	var tt: float = t if t >= 0.0 else _co_beat_clock
	var p: float = get_beat_period()
	var d: float = fposmod(tt, p)
	return minf(d, p - d) <= BEAT_WINDOW_SEC


## 0..1 fight-song beat meter (P2). Ramps over BEAT_METER_RAMP_SEC.
func get_beat_meter() -> float:
	if is_dead or net_phase != 2:
		return 0.0
	return clampf(0.25 + 0.75 * _co_beat_clock / BEAT_METER_RAMP_SEC, 0.0, 1.0)


## For Match's WaveDirector: multiply the enemy spawn rate by this while the boss is alive. 1.0 outside P2.
func get_spawn_rate_mult() -> float:
	if is_dead or net_phase != 2:
		return 1.0
	return lerpf(SPAWN_MULT_MIN, SPAWN_MULT_MAX, clampf(_co_beat_clock / BEAT_METER_RAMP_SEC, 0.0, 1.0))


## Seconds left on the Last Bell timer (P4), -1 when inactive.
func get_last_bell_remaining() -> float:
	if is_net_authority():
		return _co_last_bell_left if _co_last_bell_active else -1.0
	if (net_aux & AUX_LAST_BELL) == 0:
		return -1.0
	return float((net_aux >> AUX_LB_SHIFT) & 0x7F)


func bells_are_open() -> bool:
	if is_dead:
		return false
	if is_net_authority():
		return _co_bells_left > 0.0
	return (net_aux & AUX_BELLS_OPEN) != 0


func is_core_exposed() -> bool:
	if is_dead:
		return false
	if is_net_authority():
		return _co_core
	return (net_aux & AUX_CORE) != 0


func is_uprooted() -> bool:
	if is_net_authority():
		return _co_uprooted
	return (net_aux & AUX_UPROOTED) != 0


func get_bell_areas() -> Array[Area3D]:
	return _co_bell_areas.duplicate()


func get_core_area() -> Area3D:
	return _co_core_area


# =============================================================================================
# Phases
# =============================================================================================

func _on_phase_entered(phase: int) -> void:
	phases_entered.append(phase)
	if not is_net_authority():
		return
	match phase:
		1:
			_co_toll_timer = toll_interval
			_co_set_bells(false)
			_co_set_core(false)
		2:
			_co_beat_active = true
			_co_beat_clock = 0.0
			_co_charging = false
			_co_set_bells(false)
			net_sfx(&"boss_phase", global_position + Vector3(0, 12, 0), 2.0)
		3:
			_co_beat_active = false
			_co_charging = false
			_co_set_bells(false)
			_co_uproot()
		4:
			_co_last_bell_active = true
			_co_last_bell_left = last_bell_duration
			_co_toll_timer = TOLL_INTERVAL_P4_SEC
			_co_pillar_timer = 3.5
			_co_set_core(true)
			net_sfx(&"boss_phase", global_position + Vector3(0, 12, 0), 3.0)
			if adds_enabled:
				spawn_adds(&"spotlight_drone", 2, 16.0)
	_co_pack_aux()


func _co_uproot() -> void:
	_co_uprooted = true
	_co_uproot_lock = UPROOT_LOCK_SEC
	_co_pillar_timer = 3.0
	_co_set_core(true)
	set_ai_state(AIState.SPECIAL, UPROOT_LOCK_SEC)
	var g: Vector3 = global_position
	telegraph_circle(g, UPROOT_RADIUS, UPROOT_LOCK_SEC * 0.75, ALERT_RED)
	_co_pending.append({"p": g, "t": UPROOT_LOCK_SEC * 0.75, "r": UPROOT_RADIUS, "dmg": UPROOT_DAMAGE, "launch": 7.0, "pillar": false})
	net_sfx(&"boss_slam", g, 3.0)


# =============================================================================================
# Host tick
# =============================================================================================

func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	super._physics_process(delta)
	if not _co_snapped:
		_co_ground_snap()
	if not is_dead and is_finite(delta) and delta > 0.0:
		_host_clock_tick(minf(delta, 0.1))


## Host: clock work: beat clock, toll cadence, shock rings, pending pillar eruptions, bell window,
## Last Bell timer, net_aux packing. While stunned (is_scheduler_frozen: EMP/stagger/brittle/STUNNED)
## the attack scheduler freezes and resumes with the remaining time: beat clock (P2 tolls), toll timer
## (P1/P4), pending pillar eruptions and the Last Bell heal timer hold. Already-launched shock rings
## keep travelling (in-flight attacks) and the bell vulnerability window keeps counting down.
func _host_clock_tick(dt: float) -> void:
	if is_dead or not is_net_authority():
		return
	var sched_frozen: bool = is_scheduler_frozen()
	_co_clock += dt
	_co_beat_fx_cd = maxf(0.0, _co_beat_fx_cd - dt)
	if _co_beat_active and not sched_frozen:
		var p: float = 60.0 / float(BEAT_BPM)
		var prev: int = int(floor(_co_beat_clock / p))
		_co_beat_clock += dt
		var cur: int = int(floor(_co_beat_clock / p))
		var b: int = prev + 1
		while b <= cur:
			_co_on_host_beat(b)
			b += 1
	_co_tick_rings(dt)
	if not sched_frozen:
		_co_tick_pending(dt)
	if _co_bells_left > 0.0:
		_co_bells_left -= dt
		if _co_bells_left <= 0.0:
			_co_set_bells(false)
	if fight_active and (net_phase == 1 or net_phase == 4) and not sched_frozen:
		_co_toll_timer -= dt
		if not _co_charging and _co_toll_timer <= TOLL_WARN_SEC:
			_co_start_charge(TOLL_WARN_SEC)
		if _co_toll_timer <= 0.0:
			_co_do_toll(bell_window_sec)
			_co_toll_timer += toll_interval if net_phase == 1 else TOLL_INTERVAL_P4_SEC
	if _co_last_bell_active and not sched_frozen:
		_co_last_bell_left -= dt
		if _co_last_bell_left <= 0.0:
			_co_last_bell_expire()
	_co_pack_aux()


func _co_on_host_beat(idx: int) -> void:
	if net_phase != 2 or idx <= 0:
		return
	var k: int = idx % BEAT_TOLL_EVERY
	var p: float = 60.0 / float(BEAT_BPM)
	if k == BEAT_TOLL_EVERY - BEAT_WARN_BEATS:
		_co_start_charge(float(BEAT_WARN_BEATS) * p)
	elif k == 0:
		_co_do_toll(float(BEAT_BELL_BEATS) * p)


func _co_bell_pos() -> Vector3:
	return global_position + Vector3(0.0, (12.0 + (RAISE_M if _co_uprooted else 0.0)) * CO_SCALE, 0.0)


func _co_start_charge(warn: float) -> void:
	_co_charging = true
	set_ai_state(AIState.TELEGRAPH, warn)
	telegraph_circle(global_position, 6.5, warn, GOLD)
	var top: Vector3 = _co_bell_pos()
	net_sfx(&"carillon_bell", top, -8.0)
	after(warn * 0.33, func() -> void: net_sfx(&"carillon_bell", top, -5.0))
	after(warn * 0.66, func() -> void: net_sfx(&"carillon_bell", top, -2.0))


func _co_do_toll(window: float) -> void:
	_co_charging = false
	toll_count += 1
	toll_times.append(_co_clock)
	var c: Vector3 = global_position
	_co_rings.append({"c": c, "r": RING_START_R, "hit": {}})
	net_fx(&"cring", c, Vector3(RING_SPEED, arena_radius + 2.0, 0.0), RING_START_R)
	net_sfx(&"carillon_bell", _co_bell_pos(), 4.0)
	_co_set_bells(true, window)
	set_ai_state(AIState.ATTACK, 1.0)
	try_taunt(&"attack", 0.35)


func _co_tick_rings(dt: float) -> void:
	var i: int = _co_rings.size() - 1
	while i >= 0:
		var ring: Dictionary = _co_rings[i]
		var c: Vector3 = ring["c"]
		var r0: float = float(ring["r"])
		var r1: float = r0 + RING_SPEED * dt
		ring["r"] = r1
		var hit: Dictionary = ring["hit"]
		for p: Node3D in get_target_players():
			var id: int = p.get_instance_id()
			if hit.has(id):
				continue
			var pp: Vector3 = p.global_position
			var d: float = Vector2(pp.x - c.x, pp.z - c.z).length()
			if d < r0 - RING_HALF_WIDTH or d > r1 + RING_HALF_WIDTH:
				continue
			if not _co_is_grounded(p, c.y):
				continue   # jumped the rope
			hit[id] = true
			damage_player(p, TOLL_DAMAGE, &"sonic", pp + Vector3(0.0, 0.3, 0.0))
			var out := Vector3(pp.x - c.x, 0.0, pp.z - c.z)
			out = out.normalized() if out.length() > 0.01 else Vector3.FORWARD
			push_player(p, out * 5.0 + Vector3(0.0, 2.5, 0.0))
		if r1 > arena_radius + 2.0:
			_co_rings.remove_at(i)
		i -= 1


func _co_is_grounded(p: Node3D, ground_y: float) -> bool:
	if p is CharacterBody3D:
		var cb: CharacterBody3D = p as CharacterBody3D
		if cb.is_on_floor():
			return true
		if cb.velocity.y > 1.5:
			return false
	var h: float = p.global_position.y - ground_y
	if h > 4.0:
		return false   # up on a ledge / roof: the ground wave passes under
	return h <= RING_GROUND_TOL


func _co_tick_pending(dt: float) -> void:
	var i: int = _co_pending.size() - 1
	while i >= 0:
		var e: Dictionary = _co_pending[i]
		e["t"] = float(e["t"]) - dt
		if float(e["t"]) <= 0.0:
			_co_pending.remove_at(i)
			_co_erupt(e)
		i -= 1


func _co_erupt(e: Dictionary) -> void:
	var pos: Vector3 = e["p"]
	var r: float = float(e["r"])
	var dmg: float = float(e["dmg"])
	var launch: float = float(e["launch"])
	var is_pillar: bool = bool(e["pillar"])
	explode_at(pos + Vector3(0.0, 0.3, 0.0), r, 0.0, &"explosive", GOLD if is_pillar else ALERT_RED)
	net_fx(&"cpillar", pos, Vector3.ZERO, r)
	net_sfx(&"boss_slam", pos, 0.0)
	if is_pillar:
		pillar_count += 1
	for p: Node3D in get_target_players():
		var pp: Vector3 = p.global_position
		if Vector2(pp.x - pos.x, pp.z - pos.z).length() > r or absf(pp.y - pos.y) > 4.0:
			continue
		damage_player(p, dmg, &"kinetic", pp + Vector3(0.0, 0.5, 0.0))
		push_player(p, Vector3(0.0, launch, 0.0))


func _co_last_bell_expire() -> void:
	last_bell_heals += 1
	heal(max_hp * LAST_BELL_HEAL_FRAC)
	_co_last_bell_left = last_bell_duration
	net_fx_reliable(&"cheal", global_position, Vector3.ZERO, 0.0)
	net_sfx(&"carillon_bell", _co_bell_pos(), 6.0)
	try_taunt(&"phase", 1.0)


## Host AI (stoppable by stun): P1/P2 anchored; P3/P4 walk + ground-slam pillars.
func _boss_tick(delta: float, target: Node3D) -> void:
	if not _co_uprooted:
		velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
		return
	if _co_uproot_lock > 0.0:
		_co_uproot_lock -= delta
		velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
		return
	var my: Vector3 = global_position
	var want := Vector3.ZERO
	if target != null and is_instance_valid(target):
		var tp: Vector3 = target.global_position
		var to := Vector3(tp.x - my.x, 0.0, tp.z - my.z)
		if to.length() > preferred_range:
			want = to.normalized()
		safe_look_at_horizontal(tp, delta, 1.5)
	if arena_center.is_finite():
		var from_c := Vector3(my.x - arena_center.x, 0.0, my.z - arena_center.z)
		var dc: float = from_c.length()
		if dc < TOWER_CLEARANCE:
			# Steer around the real Bell Tower: strip the inward component, push outward.
			var out_n: Vector3 = from_c / dc if dc > 0.01 else Vector3.BACK
			var inward: float = want.dot(-out_n)
			if inward > 0.0:
				want += out_n * inward
			want += out_n * (TOWER_CLEARANCE - dc) * 0.5
		elif dc > arena_radius - 4.0:
			var in_n: Vector3 = -from_c / dc
			var outward: float = want.dot(-in_n)
			if outward > 0.0:
				want += in_n * outward
	var spd: float = get_effective_move_speed()
	if want.length() > 1.0:
		want = want.normalized()
	velocity.x = move_toward(velocity.x, want.x * spd, 8.0 * delta)
	velocity.z = move_toward(velocity.z, want.z * spd, 8.0 * delta)
	_co_pillar_timer -= delta
	if _co_pillar_timer <= 0.0:
		_co_pillar_timer = PILLAR_INTERVAL_P3 if net_phase == 3 else PILLAR_INTERVAL_P4
		_co_cast_pillars()


func _co_cast_pillars() -> void:
	var n: int = 0
	for p: Node3D in get_target_players():
		if n >= 4:
			break
		var pp: Vector3 = p.global_position
		if arena_center.is_finite() and Vector2(pp.x - arena_center.x, pp.z - arena_center.z).length() > arena_radius + 10.0:
			continue
		telegraph_circle(pp, PILLAR_RADIUS, PILLAR_WARN_SEC, Color(1.0, 0.35, 0.08))
		_co_pending.append({"p": pp, "t": PILLAR_WARN_SEC, "r": PILLAR_RADIUS, "dmg": PILLAR_DAMAGE, "launch": PILLAR_LAUNCH, "pillar": true})
		n += 1
	if n > 0:
		set_ai_state(AIState.ATTACK, 0.8)
		net_sfx(&"boss_slam", global_position, 2.0)
		try_taunt(&"attack", 0.3)


func _co_set_bells(open: bool, sec: float = 0.0) -> void:
	_co_bells_left = maxf(0.0, sec) if open else 0.0
	_co_apply_wp(bells_are_open(), _co_core)


func _co_set_core(on: bool) -> void:
	_co_core = on
	_co_apply_wp(bells_are_open(), _co_core)


func _co_apply_wp(bells: bool, core: bool) -> void:
	var bs: int = 1 if bells else 0
	if bs != _co_wp_bells_state:
		_co_wp_bells_state = bs
		for a: Area3D in _co_bell_areas:
			set_weakpoint_active(a, bells)
	var cs: int = 1 if core else 0
	if cs != _co_wp_core_state:
		_co_wp_core_state = cs
		set_weakpoint_active(_co_core_area, core)


func _co_pack_aux() -> void:
	var a: int = 0
	if _co_beat_active:
		var p: float = 60.0 / float(BEAT_BPM)
		a |= int(floor(_co_beat_clock / p)) & AUX_BEAT_MASK
		a |= (BEAT_BPM & 0xFF) << AUX_BPM_SHIFT
	if _co_last_bell_active:
		a |= AUX_LAST_BELL
		a |= (clampi(ceili(_co_last_bell_left), 0, 127) & 0x7F) << AUX_LB_SHIFT
	if _co_bells_left > 0.0:
		a |= AUX_BELLS_OPEN
	if _co_charging:
		a |= AUX_CHARGING
	if _co_core:
		a |= AUX_CORE
	if _co_uprooted:
		a |= AUX_UPROOTED
	if finale_triggered:
		a |= AUX_FINALE
	if a != net_aux:
		net_aux = a


# =============================================================================================
# Damage rules
# =============================================================================================

func _apply_damage_impl(amount: float, hit_pos: Vector3, source: Node, damage_type: StringName, is_weakpoint: bool) -> float:
	if not is_net_authority() or is_dead or not is_finite(amount) or amount <= 0.0:
		return super._apply_damage_impl(amount, hit_pos, source, damage_type, is_weakpoint)
	var amt: float = amount
	var wp: bool = is_weakpoint
	var zone: int = 0   # 0 body, 1 bell, 2 core
	var explicit: Variant = _pending_weakpoint_area
	if explicit == null and _co_explicit_area != null and is_instance_valid(_co_explicit_area):
		explicit = _co_explicit_area   # closed bell / hidden core: base drops inactive areas, we still zone them
	_co_explicit_area = null
	if explicit != null and is_instance_valid(explicit) and explicit is Area3D:
		if explicit == _co_core_area:
			zone = 2
		elif _co_bell_areas.has(explicit as Area3D):
			zone = 1
	if zone == 0:
		zone = _co_hit_zone(hit_pos)
	match zone:
		1:
			if bells_are_open():
				wp = true
			else:
				amt *= BELL_CLOSED_MULT
				wp = false
		2:
			if is_core_exposed():
				wp = true
			else:
				amt *= CORE_CLOSED_MULT
				wp = false
		_:
			if explicit == null:
				wp = false
			if net_phase == 1:
				amt *= ARMOR_MULT_P1
	last_hit_on_beat = false
	if net_phase == 2 and damage_type != &"thermite" and _co_is_player_source(source) and is_on_beat():
		amt *= BEAT_BONUS
		last_hit_on_beat = true
		beat_hits += 1
		if _co_beat_fx_cd <= 0.0:
			_co_beat_fx_cd = 0.12
			net_fx(&"cbeat", hit_pos)
	return super._apply_damage_impl(amt, hit_pos, source, damage_type, wp)


func apply_weakpoint_damage(
	amount: float,
	weakpoint_area: Variant,
	hit_pos: Vector3 = Vector3.ZERO,
	source: Node = null,
	damage_type: StringName = &"kinetic"
) -> float:
	_co_explicit_area = null
	if typeof(weakpoint_area) == TYPE_OBJECT and is_instance_valid(weakpoint_area) and weakpoint_area is Area3D:
		_co_explicit_area = weakpoint_area as Area3D
	var r: float = super.apply_weakpoint_damage(amount, weakpoint_area, hit_pos, source, damage_type)
	_co_explicit_area = null
	return r


func _co_hit_zone(hit_pos: Vector3) -> int:
	if not hit_pos.is_finite():
		return 0
	if _co_core_area != null and is_instance_valid(_co_core_area) and _co_core_area.is_inside_tree():
		if _co_core_area.global_position.distance_to(hit_pos) <= _read_area_weakpoint_radius(_co_core_area) + 0.5:
			return 2
	for a: Area3D in _co_bell_areas:
		if a != null and is_instance_valid(a) and a.is_inside_tree():
			if a.global_position.distance_to(hit_pos) <= _read_area_weakpoint_radius(a) + 0.5:
				return 1
	return 0


func _co_is_player_source(source: Node) -> bool:
	if source == null or not is_instance_valid(source):
		return false
	if source.is_in_group(&"player"):
		return true
	return resolve_killer_peer(source) > 0


# =============================================================================================
# Death / finale
# =============================================================================================

func _boss_on_death(_was_weakpoint_kill: bool, _source: Node) -> void:
	finale_triggered = true
	_co_rings.clear()
	_co_pending.clear()
	_co_charging = false
	_co_bells_left = 0.0
	_co_core = false
	_co_beat_active = false
	_co_last_bell_active = false
	_co_pack_aux()
	_co_set_finale_meta()


func _on_death_presented(_was_weakpoint_kill: bool) -> void:
	_co_set_finale_meta()
	if _m_beam != null:
		_m_beam.albedo_color = Color(1.0, 1.0, 0.9, 0.85)
		_m_beam.emission = Color(1.0, 0.95, 0.75)
		_m_beam.emission_energy_multiplier = 9.0
	_co_spawn_flash(global_position + Vector3(0.0, 9.0, 0.0), 9.0, GOLD_HOT, 1.6)


## Finale hook for Match/Audio (both peers): meta on this node and on the SceneTree root (survives despawn).
func _co_set_finale_meta() -> void:
	var info: Dictionary = {
		"boss_id": &"carillon_overlord",
		"pos": global_position if is_inside_tree() else position,
		"msec": Time.get_ticks_msec(),
		"music": &"hail_purdue_real",
		"extraction": &"boilermaker_special",
	}
	set_meta(&"carillon_finale", true)
	set_meta(&"carillon_finale_info", info)
	if is_inside_tree():
		var r: Node = get_tree().root
		if r != null and not r.has_meta(&"carillon_finale"):
			r.set_meta(&"carillon_finale", info)


# =============================================================================================
# Visual build (local on every peer)
# =============================================================================================

func _co_neon(c: Color, e: float, transparent: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = Color(c.r, c.g, c.b)
	m.emission_energy_multiplier = e
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _co_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _co_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _co_torus(parent: Node3D, inner: float, outer: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 48
	tm.ring_segments = 8
	mi.mesh = tm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _co_sphere(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _co_marker(parent: Node3D, nm: String, pos: Vector3, r: float, mult: float) -> Marker3D:
	var mk := Marker3D.new()
	mk.name = nm
	mk.position = pos
	mk.set_meta(&"weakpoint_radius", r)
	mk.set_meta(&"weakpoint_multiplier", mult)
	parent.add_child(mk)
	return mk


## Place a unit-Y box mesh (size t x 1 x t) between local points a and b.
static func _co_seg(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	if (b - a).length() < 0.001:
		return
	mi.transform = _co_seg_xf(a, b)


static func _co_seg_xf(a: Vector3, b: Vector3) -> Transform3D:
	var d: Vector3 = b - a
	var l: float = maxf(d.length(), 0.001)
	var y: Vector3 = d / l
	var x: Vector3 = y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z: Vector3 = x.cross(y).normalized()
	return Transform3D(Basis(x, y * l, z), (a + b) * 0.5)


static var _co_merge_cache: Dictionary = {}


## Merge [mesh, Transform3D] pairs into one cached ArrayMesh (built once per process, shared by all instances).
static func _co_merge(key: String, parts: Array) -> ArrayMesh:
	if _co_merge_cache.has(key):
		return _co_merge_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in parts:
		var m: Mesh = p[0]
		for si in m.get_surface_count():
			st.append_from(m, si, p[1])
	var out: ArrayMesh = st.commit()
	_co_merge_cache[key] = out
	return out


static func _co_box_mesh(size: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = size
	return bm


static func _co_cyl_mesh(top_r: float, bot_r: float, h: float, segs: int) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	return cm


static func _co_torus_mesh(inner: float, outer: float) -> TorusMesh:
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 48
	tm.ring_segments = 8
	return tm


func _build_visual_fallback() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	var hull: Material = EnemyFX.hull_material(Color(0.08, 0.08, 0.1), 0.85, 0.32)
	var brick: Material = EnemyFX.hull_material(Color(0.44, 0.16, 0.1), 0.35, 0.55)
	var stone: Material = EnemyFX.hull_material(Color(0.8, 0.76, 0.66), 0.2, 0.7)
	var goldm: Material = EnemyFX.hull_material(Color(0.85, 0.62, 0.18), 0.95, 0.22, GOLD, 0.8)
	_m_trim = _co_neon(GOLD, 4.0)
	var cyan_n: StandardMaterial3D = _co_neon(CYAN, 4.0)
	_m_bell = _co_neon(Color(0.95, 0.68, 0.2, 0.92), 1.0, true)
	_m_core = _co_neon(Color(1.0, 0.25, 0.15), 2.0)
	_m_ring = _co_neon(GOLD, 3.0)
	_m_beam = _co_neon(Color(1.0, 0.8, 0.3, 0.32), 3.0, true)
	_m_clock = _co_neon(CYAN, 3.5)

	_v_body = Node3D.new()
	_v_body.name = "Tower"
	_v_body.scale = Vector3.ONE * CO_SCALE
	root.add_child(_v_body)

	# Plinth (octagonal) + gold trim + underside thrusters (lit when uprooted).
	# Static primitives are collected per material and merged into single meshes at the end (draw calls).
	var mg_trim: Array = []
	var mg_cyan: Array = []
	var mg_hull: Array = []
	var mg_clock: Array = []
	mg_hull.append([_co_cyl_mesh(3.0, 3.4, 1.4, 8), Transform3D(Basis(Vector3.UP, PI / 8.0), Vector3(0, 0.7, 0))])
	mg_trim.append([_co_torus_mesh(3.02, 3.22), Transform3D(Basis(), Vector3(0, 1.42, 0))])
	mg_cyan.append([_co_torus_mesh(3.3, 3.5), Transform3D(Basis(), Vector3(0, 0.12, 0))])
	_v_thruster = _co_cyl(_v_body, 2.2, 2.2, 0.08, Vector3(0, -0.02, 0), _co_neon(CYAN, 6.0), 24)
	_v_thruster.visible = false

	# Shaft + belfry statics, merged per material into single beveled meshes (draw-call budget):
	# brick (nods to the real tower), limestone bands, gold corner strips/edges, cyan circuit traces.
	var p_brick: Array = [[Vector3(2.8, 9.0, 2.8), Vector3(0, 5.9, 0), 0.06]]
	var p_stone: Array = [[Vector3(4.0, 0.3, 4.0), Vector3(0, 10.55, 0), 0.05], [Vector3(4.3, 0.36, 4.3), Vector3(0, 13.95, 0), 0.06]]
	var p_trim: Array = []
	var p_trace: Array = []
	for y: float in [1.55, 5.0, 10.3]:
		p_stone.append([Vector3(3.05, 0.26, 3.05), Vector3(0, y, 0), 0.04])
	for sx: float in [-1.42, 1.42]:
		for sz: float in [-1.42, 1.42]:
			p_trim.append([Vector3(0.12, 8.6, 0.12), Vector3(sx, 5.9, sz), 0.02])
	for px: float in [-1.8, 1.8]:
		for pz: float in [-1.8, 1.8]:
			p_brick.append([Vector3(0.45, 3.2, 0.45), Vector3(px, 12.25, pz), 0.04])
			p_trim.append([Vector3(0.1, 3.2, 0.1), Vector3(px * 1.14, 12.25, pz * 1.14), 0.02])
	for y2: float in [10.72, 14.15]:
		p_trim.append([Vector3(4.3, 0.08, 0.08), Vector3(0, y2, 2.12), 0.015])
		p_trim.append([Vector3(4.3, 0.08, 0.08), Vector3(0, y2, -2.12), 0.015])
		p_trim.append([Vector3(0.08, 0.08, 4.3), Vector3(2.12, y2, 0), 0.015])
		p_trim.append([Vector3(0.08, 0.08, 4.3), Vector3(-2.12, y2, 0), 0.015])
	for f in 4:
		var a: float = float(f) * PI * 0.5
		var n := Vector3(roundf(sin(a)), 0.0, roundf(cos(a)))
		var t := Vector3(n.z, 0.0, -n.x)
		var tsz: Vector3 = Vector3(0.07, 3.0, 0.03) if absf(n.z) > 0.5 else Vector3(0.03, 3.0, 0.07)
		for k: int in [-1, 1]:
			p_trace.append([tsz, n * 1.415 + t * (0.55 * float(k)) + Vector3(0, 3.4, 0), 0.01])
	Kit.mi(_v_body, Kit.bevel_boxes(p_brick, "co_brick"), brick, Vector3.ZERO, Vector3.ZERO, "ShaftBrick")
	Kit.mi(_v_body, Kit.bevel_boxes(p_stone, "co_stone"), stone, Vector3.ZERO, Vector3.ZERO, "ShaftStone")

	Kit.mi(_v_body, Kit.bevel_boxes(p_trace, "co_trace"), cyan_n, Vector3.ZERO, Vector3.ZERO, "ShaftTraces")
	# Layered armour: stepped collar over the plinth + overlapping corner buttress plates (gunmetal, beveled)
	# with gold under-lips, so the silhouette reads as a war machine, not a building.
	var p_arm: Array = [[Vector3(3.7, 0.5, 3.7), Vector3(0, 1.78, 0), 0.08], [Vector3(3.35, 0.4, 3.35), Vector3(0, 2.2, 0), 0.07]]
	var p_lip: Array = [[Vector3(3.76, 0.07, 3.76), Vector3(0, 1.52, 0), 0.02]]
	for cx: float in [-1.0, 1.0]:
		for cz: float in [-1.0, 1.0]:
			var tiers: Array = [[2.95, 1.5, 0.92, 1.5], [4.15, 1.25, 0.8, 1.56], [9.55, 1.05, 0.74, 1.5]]
			for tr: Array in tiers:
				var ty: float = tr[0]
				var th: float = tr[1]
				var tw: float = tr[2]
				var to: float = tr[3]
				p_arm.append([Vector3(tw, th, tw), Vector3(cx * to, ty, cz * to), 0.07])
				p_lip.append([Vector3(tw + 0.05, 0.06, tw + 0.05), Vector3(cx * to, ty - th * 0.5 + 0.02, cz * to), 0.015])
	Kit.mi(_v_body, Kit.bevel_boxes(p_arm, "co_armor"), Kit.mat_gunmetal(), Vector3.ZERO, Vector3.ZERO, "ArmourPlates")
	p_trim.append_array(p_lip)
	Kit.mi(_v_body, Kit.bevel_boxes(p_trim, "co_trim_lips"), _m_trim, Vector3.ZERO, Vector3.ZERO, "ShaftTrim")

	# Clock faces (holo) with hands on all 4 sides.
	var hands_mesh: ArrayMesh = _co_merge("co_hands", [[_co_box_mesh(Vector3(0.09, 0.75, 0.04)), Transform3D(Basis(), Vector3(0, 0.33, 0))],
			[_co_box_mesh(Vector3(0.12, 0.5, 0.04)), Transform3D(Basis(Vector3(0, 0, 1), 2.2), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, 0.22, 0.01))]])
	for f in 4:
		var a2: float = float(f) * PI * 0.5
		var face_xf := Transform3D(Basis(Vector3.UP, a2), Vector3(sin(a2) * 1.44, 8.55, cos(a2) * 1.44))
		var disc_xf: Transform3D = face_xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		mg_clock.append([_co_cyl_mesh(0.95, 0.95, 0.06, 24), disc_xf])
		mg_trim.append([_co_torus_mesh(0.95, 1.07), disc_xf])
		var hands := Node3D.new()
		hands.transform = face_xf * Transform3D(Basis(), Vector3(0, 0, 0.06))
		_v_body.add_child(hands)
		Kit.mi(hands, hands_mesh, hull)
		_v_hands.append(hands)

	# AURELIUS core (front, -Z) behind sliding armor plates.
	_co_sphere(_v_body, 0.78, Vector3(0, 6.4, -1.25), _m_core)
	mg_trim.append([_co_torus_mesh(0.85, 1.0), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 6.4, -1.42))])
	_co_marker(_v_body, "Socket_Core", Vector3(0, 6.4, -1.6), 0.85, CORE_MULT)
	for sgn: float in [-1.0, 1.0]:
		var plate := Node3D.new()
		plate.position = Vector3(0.48 * sgn, 6.4, -1.55)
		_v_body.add_child(plate)
		_co_box(plate, Vector3(0.95, 2.1, 0.22), Vector3.ZERO, hull)
		_co_box(plate, Vector3(0.08, 2.1, 0.24), Vector3(-0.44 * sgn, 0, 0), _m_trim)
		_v_plates.append(plate)

	# Belfry: open frame (merged above), 4 holo bells with swinging clappers behind slatted shutters.
	var slats: Array = []
	for s in 5:
		slats.append([Vector3(2.9, 0.07, 0.14), Vector3(0, -1.2 + 0.6 * float(s), 0), 0.015])
	var slat_mesh: ArrayMesh = Kit.bevel_boxes(slats, "co_slats")
	var rod_mesh: ArrayMesh = Kit.bevel_boxes([[Vector3(0.07, 0.8, 0.07), Vector3(0, -0.42, 0), 0.01]], "co_clapper_rod")
	for i in 4:
		var a4: float = float(i) * PI * 0.5 + PI   # bell 0 faces front (-Z)
		var n4 := Vector3(sin(a4), 0.0, cos(a4))
		var bell := Node3D.new()
		bell.name = "Bell%d" % i
		bell.position = n4 * 1.15 + Vector3(0, 12.6, 0)
		_v_body.add_child(bell)
		_co_cyl(bell, 0.3, 0.72, 1.1, Vector3(0, -0.45, 0), _m_bell, 20)
		_co_sphere(bell, 0.3, Vector3(0, 0.08, 0), _m_bell)
		_co_torus(bell, 0.66, 0.8, Vector3(0, -1.0, 0), _m_trim)
		var clap := Node3D.new()
		clap.name = "Clapper"
		clap.position = Vector3(0, -0.12, 0)
		bell.add_child(clap)
		Kit.mi(clap, rod_mesh, goldm)
		_co_sphere(clap, 0.17, Vector3(0, -0.9, 0), goldm)
		_v_clappers.append(clap)
		_co_marker(bell, BELL_NAMES[i], Vector3(0, -0.45, 0), 0.95, BELL_MULT)
		_v_bells.append(bell)
		var sh := Node3D.new()
		sh.name = "Shutter%d" % i
		sh.position = n4 * 2.0 + Vector3(0, 12.25, 0)
		sh.rotation.y = a4
		_v_body.add_child(sh)
		Kit.mi(sh, Kit.bevel_box(Vector3(3.1, 3.0, 0.12), 0.03), hull)
		Kit.mi(sh, slat_mesh, cyan_n)
		_v_shutters.append(sh)
		_v_shutter_base_y.append(sh.position.y)

	# Spire + finial + halo + light beam into the sky.
	mg_hull.append([_co_cyl_mesh(0.06, 2.95, 4.3, 4), Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, 16.3, 0))])
	var ridge_mesh: BoxMesh = _co_box_mesh(Vector3(0.09, 1.0, 0.09))
	for f in 4:
		var a5: float = float(f) * PI * 0.5 + PI * 0.25
		mg_trim.append([ridge_mesh, _co_seg_xf(Vector3(sin(a5) * 2.05, 14.15, cos(a5) * 2.05), Vector3(0, 18.4, 0))])
	_co_sphere(_v_body, 0.32, Vector3(0, 18.6, 0), _co_neon(GOLD_HOT, 7.0))
	mg_trim.append([_co_box_mesh(Vector3(0.06, 1.6, 0.06)), Transform3D(Basis(), Vector3(0, 19.4, 0))])
	mg_cyan.append([_co_torus_mesh(1.5, 1.65), Transform3D(Basis(), Vector3(0, 15.6, 0))])
	# Single sky beam (the old separate core beam is folded in: brighter, slightly narrower).
	var beam: MeshInstance3D = _co_cyl(_v_body, 0.38, 0.26, 120.0, Vector3(0, 79.0, 0), _m_beam, 12)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Bell-ring halos: tilted gyroscope rings with brass bell-beads orbiting the belfry. P1 shows one,
	# P2 two (beat-coloured), P3+ all three spinning faster (orange -> alert red).
	_m_halo = _co_neon(GOLD_HOT, 3.5)
	var halo_tilts: Array = [Vector3(14.0, 0.0, 8.0), Vector3(-24.0, 50.0, 18.0), Vector3(34.0, 110.0, -14.0)]
	for hi in 3:
		var piv := Node3D.new()
		piv.name = "HaloPivot%d" % hi
		piv.position = Vector3(0, 12.4, 0)
		piv.rotation_degrees = halo_tilts[hi]
		_v_body.add_child(piv)
		var spin := Node3D.new()
		piv.add_child(spin)
		var rr: float = 3.25 + 0.8 * float(hi)
		_co_torus(spin, rr, rr + 0.13, Vector3.ZERO, _m_halo)
		var beads: Array = []
		for bi in 8:
			var ba: float = TAU * float(bi) / 8.0
			beads.append([Vector3(0.32, 0.38, 0.32), Vector3(cos(ba) * (rr + 0.065), -0.12, sin(ba) * (rr + 0.065)), 0.1])
		var bm: MeshInstance3D = Kit.mi(spin, Kit.bevel_boxes(beads, "co_halo_beads%d" % hi), goldm)
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piv.visible = hi == 0
		_v_halo_pivots.append(piv)
		_v_halos.append(spin)

	# Neon beat rings around the shaft (pulse with the beat in P2).
	for k2 in 3:
		var ring: MeshInstance3D = _co_torus(_v_body, 2.25, 2.42, Vector3(0, 3.2 + 3.1 * float(k2), 0), _m_ring)
		ring.rotation = Vector3(deg_to_rad(6.0 * (1.0 - float(k2))), 0.0, deg_to_rad(5.0 * float(k2 - 1)))
		_v_rings.append(ring)
	_v_rings.append(_co_torus(_v_body, 4.1, 4.3, Vector3(0, 0.06, 0), _m_ring))

	# Buttress legs (tucked in P1/P2; unfold in P3).
	var leg_mat: Material = EnemyFX.hull_material(Color(0.13, 0.13, 0.16), 0.85, 0.3)
	for i2 in 4:
		var la: float = PI * 0.25 + float(i2) * PI * 0.5
		var dir := Vector3(cos(la), 0.0, sin(la))
		var thigh := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(0.75, 1.0, 0.75)
		thigh.mesh = tb
		thigh.material_override = leg_mat
		_v_body.add_child(thigh)
		var shin := MeshInstance3D.new()
		var sbm := BoxMesh.new()
		sbm.size = Vector3(0.6, 1.0, 0.6)
		shin.mesh = sbm
		shin.material_override = leg_mat
		_v_body.add_child(shin)
		var hip_j: MeshInstance3D = _co_sphere(_v_body, 0.45, Vector3.ZERO, goldm)
		var knee_j: MeshInstance3D = _co_sphere(_v_body, 0.42, Vector3.ZERO, _m_trim)
		var foot: MeshInstance3D = _co_cyl(_v_body, 0.55, 0.75, 0.3, Vector3.ZERO, hull, 8)
		_v_legs.append({"thigh": thigh, "shin": shin, "hip": hip_j, "knee": knee_j, "foot": foot, "dir": dir, "i": i2})

	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Kit.mi(_v_body, _co_merge("co_m_trim", mg_trim), _m_trim, Vector3.ZERO, Vector3.ZERO, "TrimMerged").cast_shadow = off
	Kit.mi(_v_body, _co_merge("co_m_cyan", mg_cyan), cyan_n, Vector3.ZERO, Vector3.ZERO, "CyanMerged").cast_shadow = off
	Kit.mi(_v_body, _co_merge("co_m_hull", mg_hull), hull, Vector3.ZERO, Vector3.ZERO, "HullMerged")
	Kit.mi(_v_body, _co_merge("co_m_clock", mg_clock), _m_clock, Vector3.ZERO, Vector3.ZERO, "ClockFaces").cast_shadow = off

	_v_light = OmniLight3D.new()
	_v_light.position = Vector3(0, 12.5, 0)
	_v_light.light_color = GOLD
	_v_light.light_energy = 2.5
	_v_light.omni_range = 32.0
	_v_light.shadow_enabled = false
	_v_body.add_child(_v_light)

	_v_label = Label3D.new()
	_v_label.name = "LastBellLabel"
	_v_label.position = Vector3(0, 22.5, 0)
	_v_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_v_label.pixel_size = 0.02
	_v_label.font_size = 128
	_v_label.outline_size = 28
	_v_label.modulate = Color(1.0, 0.3, 0.2)
	_v_label.outline_modulate = Color(0.05, 0.0, 0.0)
	_v_label.no_depth_test = true
	_v_label.text = "LAST BELL"
	_v_label.visible = false
	_v_body.add_child(_v_label)
	_co_update_legs(0.0, 0.0)
	return root


func _setup_archetype_visual_and_weakpoints() -> void:
	_co_bell_areas.clear()
	for i in 4:
		var a: Area3D = register_weakpoint_area(StringName(BELL_NAMES[i]), 0.95, BELL_MULT, "Weakpoint_Bell%d" % i)
		if a != null:
			_co_bell_areas.append(a)
	_co_core_area = register_weakpoint_area(&"Socket_Core", 0.85, CORE_MULT, "Weakpoint_AureliusCore")
	_co_wp_bells_state = -1
	_co_wp_core_state = -1
	_co_apply_wp(false, false)


## Arena: default gold ring + pylons, then holo bells, sky beams and neon rings around the REAL tower.
func _build_arena_dressing(root: Node3D) -> void:
	super._build_arena_dressing(root)
	var holo: StandardMaterial3D = _co_neon(Color(CYAN.r, CYAN.g, CYAN.b, 0.55), 2.5, true)
	var beam_m: StandardMaterial3D = _co_neon(Color(1.0, 0.78, 0.25, 0.28), 3.0, true)
	for i in 8:
		var a: float = TAU * float(i) / 8.0
		var p := Vector3(cos(a) * (arena_radius + 1.5), 0.0, sin(a) * (arena_radius + 1.5))
		if i % 2 == 0:
			var hb := Node3D.new()
			hb.position = p + Vector3(0, 7.2, 0)
			root.add_child(hb)
			_co_cyl(hb, 0.3, 0.75, 1.0, Vector3.ZERO, holo, 16)
			_co_torus(hb, 0.72, 0.84, Vector3(0, -0.5, 0), _m_trim if _m_trim != null else EnemyFX.neon_material(GOLD, 4.0))
			_v_dress_bells.append(hb)
		else:
			var bm: MeshInstance3D = _co_cyl(root, 0.22, 0.22, 90.0, p + Vector3(0, 45.0, 0), beam_m, 8)
			bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not _co_capture:
		# Neon add-ons around the present-day Bell Tower (r > 5 m: never touches the 5.39 m shaft).
		_co_torus(root, 5.6, 5.9, Vector3(0, 0.08, 0), EnemyFX.neon_material(GOLD, 4.0))
		_co_torus(root, 6.2, 6.4, Vector3(0, 31.0, 0), EnemyFX.neon_material(CYAN, 3.0))
		_co_torus(root, 6.6, 6.75, Vector3(0, 36.0, 0), EnemyFX.neon_material(GOLD, 3.5))


# =============================================================================================
# Visual tick (all peers)
# =============================================================================================

func _boss_visual_tick(delta: float) -> void:
	if not is_net_authority():
		_co_client_beat_sync(delta)
		_co_apply_wp((net_aux & AUX_BELLS_OPEN) != 0, (net_aux & AUX_CORE) != 0)
	_vis_t += delta
	var aux: int = net_aux
	var tgt_ext: float = 1.0 if (aux & AUX_UPROOTED) != 0 else 0.0
	_vis_ext = move_toward(_vis_ext, tgt_ext, delta * 0.7)
	_vis_open = move_toward(_vis_open, 1.0 if (aux & AUX_BELLS_OPEN) != 0 else 0.0, delta * 3.0)
	_vis_core = move_toward(_vis_core, 1.0 if (aux & AUX_CORE) != 0 else 0.0, delta * 1.5)
	# Cheap LOD: beyond 150 m from the camera, animate the colossus at ~5 Hz instead of every frame.
	_vis_far_acc += delta
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var far: bool = cam != null and cam.global_position.distance_squared_to(global_position) > 22500.0
	if not far or _vis_far_acc >= 0.2:
		_co_update_visuals(_vis_far_acc)
		_vis_far_acc = 0.0
	_co_tick_fx(delta)


func _co_client_beat_sync(dt: float) -> void:
	var bpm: int = (net_aux >> AUX_BPM_SHIFT) & 0xFF
	if bpm <= 0:
		_co_cl_beat_on = false
		_co_cl_last_hb = -1
		return
	var p: float = 60.0 / float(bpm)
	var hb: int = net_aux & AUX_BEAT_MASK
	if not _co_cl_beat_on:
		_co_cl_beat_on = true
		_co_beat_clock = float(hb) * p
		_co_cl_last_hb = hb
		return
	_co_beat_clock += dt
	if hb != _co_cl_last_hb:
		_co_cl_last_hb = hb
		var li: int = int(floor(_co_beat_clock / p))
		var idx: int = li - posmod(li - hb, 256)
		if li - idx > 128:
			idx += 256
		var want: float = float(idx) * p + 0.04   # ~sync interval + half RTT
		if absf(want - _co_beat_clock) > 0.04:
			_co_beat_clock = want


func _co_update_legs(ext: float, gait_t: float) -> void:
	if _v_body == null:
		return
	var e: float = ext * ext * (3.0 - 2.0 * ext)
	var body_y: float = RAISE_M * e
	_v_body.position.y = body_y * CO_SCALE
	var moving: float = clampf(Vector2(velocity.x, velocity.z).length() / maxf(0.1, WALK_SPEED), 0.0, 1.0) * e
	for leg: Dictionary in _v_legs:
		var dir: Vector3 = leg["dir"]
		var li: int = int(leg["i"])
		var lift: float = maxf(0.0, sin(gait_t * 4.0 + float(li) * PI * 0.5)) * 0.7 * moving
		var hip: Vector3 = dir * 2.35 + Vector3(0, 0.95, 0)
		var knee: Vector3 = dir * lerpf(2.8, 4.9, e) + Vector3(0, lerpf(4.6, 3.3 + lift, e), 0)
		var foot: Vector3 = dir * lerpf(3.0, 6.0, e) + Vector3(0, lerpf(0.4, -body_y + 0.15 + lift, e), 0)
		_co_seg(leg["thigh"], hip, knee)
		_co_seg(leg["shin"], knee, foot)

		(leg["hip"] as Node3D).position = hip
		(leg["knee"] as Node3D).position = knee
		(leg["foot"] as Node3D).position = foot
	if _v_thruster != null:
		_v_thruster.visible = e > 0.05


func _co_update_visuals(delta: float) -> void:
	if _v_body == null:
		return
	var aux: int = net_aux
	var phase: int = net_phase
	_co_update_legs(_vis_ext, _vis_t)
	var charging: bool = (aux & AUX_CHARGING) != 0
	# Bells + shutters
	var swing: float = 0.0
	if charging:
		swing = 0.35
	elif _vis_open > 0.0:
		swing = 0.18 * _vis_open
	for i in _v_bells.size():
		var b: Node3D = _v_bells[i]
		b.rotation.z = sin(_vis_t * 7.0 + float(i)) * swing
		b.rotation.x = cos(_vis_t * 6.0 + float(i) * 1.3) * swing * 0.5
	for i2 in _v_shutters.size():
		var sh: Node3D = _v_shutters[i2]
		sh.position.y = _v_shutter_base_y[i2] + 2.3 * _vis_open
		sh.scale = Vector3(1.0, lerpf(1.0, 0.18, _vis_open), 1.0)
	if _m_bell != null:
		var be: float = lerpf(0.7, 6.0, _vis_open)
		var bc: Color = Color(0.95, 0.68, 0.2).lerp(GOLD_HOT, _vis_open)
		if charging:
			var pulse: float = 0.5 + 0.5 * sin(_vis_t * 18.0)
			be = lerpf(2.0, 7.0, pulse)
			bc = Color(1.0, 0.45, 0.1)
		_m_bell.emission = bc
		_m_bell.albedo_color = Color(bc.r, bc.g, bc.b, 0.92)
		_m_bell.emission_energy_multiplier = be
	# Core plates
	for k in _v_plates.size():
		var sgn: float = -1.0 if k == 0 else 1.0
		_v_plates[k].position.x = lerpf(0.48, 1.42, _vis_core) * sgn
	if _m_core != null:
		_m_core.emission_energy_multiplier = lerpf(1.2, 7.0, _vis_core) * (0.85 + 0.15 * sin(_vis_t * 5.0))
	# Beat rings
	var ring_col: Color = GOLD
	var ring_e: float = 3.0
	var ring_s: float = 1.0
	if phase == 2:
		var bp: float = get_beat_phase()
		if bp >= 0.0:
			var pulse2: float = exp(-bp * 5.0)
			ring_e = 2.0 + 7.0 * pulse2
			ring_s = 1.0 + 0.2 * pulse2
			var bi: int = int(floor(_co_beat_clock / get_beat_period()))
			ring_col = [MAGENTA, CYAN, GOLD_HOT, CYAN][posmod(bi, 4)]
	elif phase >= 4:
		ring_col = ALERT_RED
		ring_e = 3.0 + 2.0 * sin(_vis_t * 6.0)
	if _m_ring != null:
		_m_ring.emission = ring_col
		_m_ring.albedo_color = ring_col
		_m_ring.emission_energy_multiplier = ring_e
	for r in _v_rings.size():
		var ring: MeshInstance3D = _v_rings[r]
		ring.scale = Vector3(ring_s, 1.0, ring_s)
		ring.rotate_y(delta * (0.35 + 0.2 * float(r)) * (1.0 if r % 2 == 0 else -1.0))
	# Idle breathing sway of the colossus (grows with phase).
	var sway: float = 0.008 + 0.005 * float(clampi(phase - 1, 0, 3))
	_v_body.rotation.z = sin(_vis_t * 0.6) * sway
	_v_body.rotation.x = sin(_vis_t * 0.47 + 1.1) * sway * 0.7
	_v_body.position.y += sin(_vis_t * 1.1) * 0.06 * CO_SCALE
	# Clappers counter-swing inside the bells (always a lazy idle sway, violent while tolling).
	for ci in _v_clappers.size():
		var cl: Node3D = _v_clappers[ci]
		var bl: Node3D = _v_bells[ci] if ci < _v_bells.size() else null
		var bz: float = bl.rotation.z if bl != null else 0.0
		var bx: float = bl.rotation.x if bl != null else 0.0
		cl.rotation.z = -bz * 2.4 + sin(_vis_t * 1.7 + float(ci) * 1.9) * 0.12
		cl.rotation.x = -bx * 2.4 + cos(_vis_t * 1.3 + float(ci)) * 0.08
	# Bell-ring halos: count, colour and spin escalate per phase.
	var halo_n: int = 1 if phase <= 1 else (2 if phase == 2 else 3)
	var hcol: Color = GOLD_HOT
	var hspd: float = 0.45
	var he: float = 3.0
	if phase == 2:
		hcol = ring_col
		he = ring_e
		hspd = 0.7
	elif phase == 3:
		hcol = Color(1.0, 0.5, 0.12)
		hspd = 1.1
		he = 4.5
	elif phase >= 4:
		hcol = ALERT_RED
		hspd = 1.8
		he = 4.0 + 2.5 * absf(sin(_vis_t * 4.0))
	if charging:
		hspd *= 3.0
		he += 2.0
	if _m_halo != null:
		_m_halo.emission = hcol
		_m_halo.albedo_color = hcol
		_m_halo.emission_energy_multiplier = he
	for hi in _v_halos.size():
		(_v_halo_pivots[hi] as Node3D).visible = hi < halo_n and not is_dead
		_v_halos[hi].rotate_y(delta * hspd * (1.0 + 0.35 * float(hi)) * (1.0 if hi % 2 == 0 else -1.0))
	# Clock hands (spin with the Last Bell countdown in P4)
	var lb: float = get_last_bell_remaining()
	for h: Node3D in _v_hands:
		if lb >= 0.0:
			h.rotation.z = -TAU * (lb / maxf(1.0, last_bell_duration))
		else:
			h.rotation.z -= delta * 0.4
	if _v_label != null:
		_v_label.visible = lb >= 0.0 and not is_dead
		if _v_label.visible:
			var s: int = int(ceil(lb))
			_v_label.text = "LAST BELL  %d:%02d" % [s / 60, s % 60]
	if _m_beam != null and not is_dead:
		var bcol: Color = ALERT_RED if phase >= 4 else (MAGENTA if phase == 2 else GOLD)
		_m_beam.albedo_color = Color(bcol.r, bcol.g, bcol.b, 0.3 + 0.08 * sin(_vis_t * 3.0))
		_m_beam.emission = bcol
	if _v_light != null:
		_v_light.light_color = ALERT_RED if phase >= 4 else GOLD
		_v_light.light_energy = 2.5 + 3.0 * _vis_open + (2.0 if charging else 0.0)
	for hb: Node3D in _v_dress_bells:
		if is_instance_valid(hb):
			hb.rotation.y += delta * 0.8
			hb.rotation.z = sin(_vis_t * 2.0) * (0.3 if charging else 0.08)


# =============================================================================================
# FX (all peers)
# =============================================================================================

func _co_get_fx_root() -> Node3D:
	if _fx_root != null and is_instance_valid(_fx_root):
		return _fx_root
	_fx_root = Node3D.new()
	_fx_root.name = "CarillonFX"
	_fx_root.top_level = true
	add_child(_fx_root)
	_fx_root.global_transform = Transform3D.IDENTITY
	return _fx_root


@warning_ignore("unused_parameter")
func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"cring":
			_co_spawn_ring(a, f, b.x, b.y)
		&"cpillar":
			_co_spawn_pillar(a, f)
		&"cheal":
			_co_spawn_flash(a + Vector3(0, 8, 0), 7.0, Color(0.4, 1.0, 0.5), 1.2)
		&"cbeat":
			_co_spawn_flash(a, 0.6, MAGENTA, 0.18)
		_:
			super._play_fx(kind, a, b, f, s)


func _co_spawn_ring(c: Vector3, r0: float, speed: float, max_r: float) -> Dictionary:
	if not is_inside_tree():
		return {}
	var root: Node3D = _co_get_fx_root()
	var node := Node3D.new()
	node.name = "TollRing"
	root.add_child(node)
	node.global_position = c + Vector3(0, 0.35, 0)
	var mat: StandardMaterial3D = _co_neon(Color(1.0, 0.8, 0.3, 0.9), 6.0, true)
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.rings = 96
	tm.ring_segments = 6
	mi.mesh = tm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	var glow := MeshInstance3D.new()
	var gm := TorusMesh.new()
	gm.rings = 96
	gm.ring_segments = 4
	glow.mesh = gm
	glow.material_override = _co_neon(Color(1.0, 0.55, 0.1, 0.3), 2.0, true)
	glow.scale = Vector3(1.0, 0.25, 1.0)
	glow.position.y = -0.3
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(glow)
	var e: Dictionary = {"node": node, "mesh": tm, "glow": gm, "r": r0, "speed": speed, "max": max_r, "mat": mat}
	_co_size_ring(e)
	_fx_rings.append(e)
	return e


func _co_size_ring(e: Dictionary) -> void:
	var r: float = float(e["r"])
	var tm: TorusMesh = e["mesh"]
	tm.inner_radius = maxf(0.05, r - RING_HALF_WIDTH * 0.5)
	tm.outer_radius = r + RING_HALF_WIDTH * 0.5
	var gm: TorusMesh = e["glow"]
	gm.inner_radius = maxf(0.05, r - 1.4)
	gm.outer_radius = r + 0.3


func _co_spawn_pillar(pos: Vector3, r: float) -> Dictionary:
	if not is_inside_tree():
		return {}
	var root: Node3D = _co_get_fx_root()
	var node := Node3D.new()
	node.name = "SlamPillar"
	root.add_child(node)
	node.global_position = pos
	var mat: StandardMaterial3D = _co_neon(Color(1.0, 0.72, 0.2, 0.85), 5.0, true)
	var col: MeshInstance3D = _co_cyl(node, r * 0.55, r * 0.75, 7.0, Vector3(0, 3.5, 0), mat, 8)
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var crown: MeshInstance3D = _co_torus(node, r * 0.6, r * 0.95, Vector3(0, 0.2, 0), _co_neon(ALERT_RED, 5.0))
	crown.scale = Vector3(1.0, 0.4, 1.0)
	var rock: MeshInstance3D = _co_cyl(node, r * 0.5, r * 0.62, 1.2, Vector3(0, 7.2, 0), EnemyFX.hull_material(Color(0.12, 0.12, 0.14)), 6)
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3(1.0, 0.05, 1.0)
	var e: Dictionary = {"node": node, "t": 0.0, "mat": mat}
	_fx_pillars.append(e)
	return e


func _co_spawn_flash(pos: Vector3, r: float, c: Color, dur: float) -> void:
	if not is_inside_tree():
		return
	var root: Node3D = _co_get_fx_root()
	var mi: MeshInstance3D = _co_sphere(root, 1.0, Vector3.ZERO, _co_neon(Color(c.r, c.g, c.b, 0.6), 5.0, true))
	mi.global_position = pos
	mi.scale = Vector3.ONE * r * 0.3
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx_flash.append({"node": mi, "t": 0.0, "dur": dur, "r": r})


func _co_tick_fx(dt: float) -> void:
	var i: int = _fx_rings.size() - 1
	while i >= 0:
		var e: Dictionary = _fx_rings[i]
		var node: Node3D = e["node"]
		if not is_instance_valid(node):
			_fx_rings.remove_at(i)
			i -= 1
			continue
		e["r"] = float(e["r"]) + float(e["speed"]) * dt
		var r: float = float(e["r"])
		var mx: float = float(e["max"])
		if r >= mx:
			node.queue_free()
			_fx_rings.remove_at(i)
		else:
			_co_size_ring(e)
			var k: float = clampf(1.0 - (r / mx), 0.0, 1.0)
			var mat: StandardMaterial3D = e["mat"]
			mat.albedo_color.a = 0.35 + 0.6 * k
		i -= 1
	var j: int = _fx_pillars.size() - 1
	while j >= 0:
		var p: Dictionary = _fx_pillars[j]
		var pn: Node3D = p["node"]
		if not is_instance_valid(pn):
			_fx_pillars.remove_at(j)
			j -= 1
			continue
		p["t"] = float(p["t"]) + dt
		var t: float = float(p["t"])
		if t < 0.15:
			pn.scale = Vector3(1.0, maxf(0.05, t / 0.15), 1.0)
		elif t < 0.7:
			pn.scale = Vector3.ONE
		elif t < 1.4:
			pn.scale = Vector3(1.0, 1.0 - (t - 0.7) / 0.7 * 0.95, 1.0)
		else:
			pn.queue_free()
			_fx_pillars.remove_at(j)
		j -= 1
	var k2: int = _fx_flash.size() - 1
	while k2 >= 0:
		var fl: Dictionary = _fx_flash[k2]
		var fn: Node3D = fl["node"]
		if not is_instance_valid(fn):
			_fx_flash.remove_at(k2)
			k2 -= 1
			continue
		fl["t"] = float(fl["t"]) + dt
		var u: float = float(fl["t"]) / maxf(0.01, float(fl["dur"]))
		if u >= 1.0:
			fn.queue_free()
			_fx_flash.remove_at(k2)
		else:
			fn.scale = Vector3.ONE * float(fl["r"]) * lerpf(0.3, 1.0, u)
		k2 -= 1


# =============================================================================================
# Debug
# =============================================================================================

## Screenshots/tests: freeze the current phase in its signature telegraph (static; capture freezes physics).
func debug_showcase() -> void:
	super.debug_showcase()
	fight_active = true
	var g: Vector3 = global_position
	match net_phase:
		1:
			_co_bells_left = 999.0
			_co_charging = false
			var e1: Dictionary = _co_spawn_ring(g, 9.0, RING_SPEED, arena_radius)
			if not e1.is_empty():
				e1["speed"] = 0.0
			telegraph_circle(g, 5.5, 30.0, GOLD)
		2:
			_co_beat_active = true
			_co_beat_clock = 0.0
			_co_bells_left = 999.0
			var e2: Dictionary = _co_spawn_ring(g, 12.0, RING_SPEED, arena_radius)
			if not e2.is_empty():
				e2["speed"] = 0.0
		3:
			var fwd: Vector3 = -global_transform.basis.z
			var right: Vector3 = global_transform.basis.x
			for off: Vector3 in [fwd * 9.0 + right * 5.0, fwd * 11.0 - right * 6.0, fwd * 15.0]:
				telegraph_circle(g + off, PILLAR_RADIUS, 30.0, Color(1.0, 0.35, 0.08))
			var pe: Dictionary = _co_spawn_pillar(g + fwd * 8.0 - right * 7.5, PILLAR_RADIUS)
			if not pe.is_empty():
				pe["t"] = 0.3
				(pe["node"] as Node3D).scale = Vector3.ONE
				_fx_pillars.erase(pe)
		4:
			_co_last_bell_active = true
			_co_last_bell_left = 42.0
			_co_bells_left = 999.0
			var e4: Dictionary = _co_spawn_ring(g, 10.0, RING_SPEED, arena_radius)
			if not e4.is_empty():
				e4["speed"] = 0.0
	_co_pack_aux()
	_co_apply_wp(bells_are_open(), _co_core)
	_vis_ext = 1.0 if _co_uprooted else 0.0
	_vis_open = 1.0 if bells_are_open() else 0.0
	_vis_core = 1.0 if _co_core else 0.0
	_vis_t = 0.35
	_co_update_visuals(0.0)
	for e: Dictionary in _fx_rings:
		e["speed"] = 0.0
