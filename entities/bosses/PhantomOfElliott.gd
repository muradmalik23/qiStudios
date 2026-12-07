extends "res://entities/bosses/BossBase.gd"
## PHANTOM OF ELLIOTT: Elliott Hall of Music (GDD §4 boss 4). 5,000 HP / 1,500 shield.
## A gothic pipe-organ mech with a porcelain half-skull mask that glows magenta. Tonight only.
##
##  P1 (100-66%) "Overture": sound-bar shells (telegraphed lobs) + SIMON SAYS floor tiles.
##      The 8x8 stage grid flashes 4 rhythm beats of 4 tiles, goes dark (memory), then the verdict:
##      anyone standing on a tile that was NOT in the pattern takes 40 sonic damage.
##      Pattern = deterministic shuffle of a 16-bit seed synced in net_aux, so every peer sees the same tiles.
##  P2 (66-33%) "Resonance": the boss is immune behind a resonance shield unless DETUNED.
##      Shoot all 4 tuning forks around the hall (120 HP hitboxes) within 8 s of each other -> 10 s detune window.
##      Struck forks re-tune themselves after 8 s. Fork lights: amber idle, cyan armed, green struck, magenta strobe detuned.
##  P3 (33-0%) "Encore": 2 TA-Bots (x GDD §8 BOSS_ADDS) every 30 s + the SONIC WAVE: a telegraphed (1.5 s, arena-wide
##      magenta circle) expanding 1.2 m wall of sound. Jump it, or COUNTER: any player who hit the Phantom with
##      &"sonic" damage in the last 4 s is resonance-shielded and the wave passes harmlessly (GDD: "Sonic Cannon shields it").
##      Choice: BLOCK (not bonus damage).
##
## net_aux bitfield (host -> clients):
##   bits 0-15 simon seed | 16-18 simon beat (1..4) | 19-20 simon mode (0 idle, 1 show, 2 memory, 3 verdict)
##   bits 21-24 struck-fork mask | bit 25 detuned | bit 26 sonic wave travelling

const MAGENTA := Color(1.0, 0.12, 0.72)
const CYAN := Color(0.1, 0.92, 1.0)
const GOLD := Color(1.0, 0.72, 0.25)
const VIOLET := Color(0.62, 0.25, 1.0)

# --- Simon Says tiles
const GRID_N: int = 8
const TILE_SIZE: float = 6.0
const SIMON_BEATS: int = 4
const TILES_PER_BEAT: int = 4
const BEAT_SEC: float = 0.7
const MEMORY_SEC: float = 1.6
const VERDICT_HOLD_SEC: float = 1.1
const SIMON_CYCLE_SEC: float = 14.0
const TILE_DMG: float = 40.0
const SIMON_MODE_IDLE: int = 0
const SIMON_MODE_SHOW: int = 1
const SIMON_MODE_MEMORY: int = 2
const SIMON_MODE_VERDICT: int = 3

# --- Sound bars (projectiles)
const BAR_DMG: float = 22.0
const BAR_GRAVITY: float = 18.0
const BAR_RADIUS: float = 2.6

# --- Tuning forks / resonance shield
const FORK_COUNT: int = 4
const FORK_HP: float = 120.0
const FORK_WINDOW_SEC: float = 8.0
const DETUNE_SEC: float = 10.0

# --- Encore
const ADDS_INTERVAL_SEC: float = 30.0
const ADDS_BASE: int = 2
const WAVE_DMG: float = 45.0
const WAVE_SPEED: float = 14.0
const WAVE_START_R: float = 3.2   # just outside the cloak hem
const WAVE_BAND: float = 3.0
const WAVE_TELE_SEC: float = 1.5
const WAVE_COOLDOWN_SEC: float = 9.0
const WAVE_JUMP_CLEAR: float = 1.4
const WAVE_HEIGHT: float = 1.2
const SONIC_GUARD_SEC: float = 4.0

const WEAKPOINT_MULT: float = 2.5

# --- net_aux layout
const AUX_SEED_SHIFT: int = 0
const AUX_SEED_BITS: int = 16
const AUX_STEP_SHIFT: int = 16
const AUX_STEP_BITS: int = 3
const AUX_MODE_SHIFT: int = 19
const AUX_MODE_BITS: int = 2
const AUX_FORK_SHIFT: int = 21
const AUX_FORK_BITS: int = 4
const AUX_DETUNED: int = 1 << 25
const AUX_WAVE: int = 1 << 26


## Shootable tuning fork: a small hitbox body that routes damage into the boss script (host decides).
class TuningFork extends StaticBody3D:
	var boss: Node = null
	var index: int = 0

	func apply_damage(amount: float, arg2: Variant = Vector3.ZERO, arg3: Variant = null, arg4: Variant = &"kinetic", _is_weakpoint: bool = false) -> float:
		if boss == null or not is_instance_valid(boss):
			return 0.0
		var dmg_type: StringName = &"kinetic"
		if arg2 is StringName or arg2 is String:
			dmg_type = StringName(arg2)
		elif arg4 is StringName or arg4 is String:
			dmg_type = StringName(arg4)
		var src: Node = null
		if arg3 is Node and is_instance_valid(arg3):
			src = arg3 as Node
		return float(boss.call(&"_on_fork_damaged", index, amount, dmg_type, src))

	func is_alive() -> bool:
		return boss != null and is_instance_valid(boss) and not bool(boss.get(&"is_dead"))


## Test hook: false disables movement + autonomous attacks (bars / Simon / wave). Phases, forks, adds still run.
var combat_ai_enabled: bool = true
## Diagnostics (host): read by tests.
var phase_log: Array[int] = []
var adds_waves: int = 0
var last_adds_count: int = 0
var wave_hits: int = 0
var wave_blocks: int = 0
var tile_hits: int = 0

# host state
var _simon_token: int = 0
var _fork_hp: Array[float] = [FORK_HP, FORK_HP, FORK_HP, FORK_HP]
var _fork_time: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _detuned_until: float = -1.0
var _sonic_guard: Dictionary = {}
var _wave_pending: bool = false
var _wave_active: bool = false
var _wave_t0: float = 0.0
var _wave_center: Vector3 = Vector3.ZERO
var _wave_hit: Dictionary = {}

# visuals (local on every peer)
var _ph_mask_mat: StandardMaterial3D = null
var _ph_pipe_mat_a: StandardMaterial3D = null
var _ph_pipe_mat_b: StandardMaterial3D = null
var _ph_arm_l: Node3D = null
var _ph_arm_r: Node3D = null
var _ph_bubble: MeshInstance3D = null
var _ph_bubble_mat: StandardMaterial3D = null
var _ph_mask_light: OmniLight3D = null
var _ph_float: Node3D = null
var _ph_cloak_outer: ShaderMaterial = null
var _ph_tiles: Array[MeshInstance3D] = []
var _ph_tile_key: int = -1
var _ph_pattern_cache: Dictionary = {}
var _ph_tile_mats: Dictionary = {}
var _ph_forks: Array[Node3D] = []
var _ph_fork_mats: Array[StandardMaterial3D] = []
var _ph_fork_lights: Array[OmniLight3D] = []
var _ph_marquee: Label3D = null
var _ph_spots: Array[Node3D] = []
var _ph_rings: Array = []     # [[Node3D, t0, speed, StandardMaterial3D], ...]
var _ph_flashes: Array = []   # [[Node3D, t0, life, radius, StandardMaterial3D], ...]


func _init() -> void:
	super._init()
	enemy_type = &"phantom_elliott"
	enemy_display_name = "PHANTOM OF ELLIOTT"
	boss_display_name = "PHANTOM OF ELLIOTT"
	max_hp = 5000.0
	max_shield = 1500.0
	bounty_credits = 1500
	phase_thresholds = [0.66, 0.33]
	taunt_pool = &"boss_phantom"
	move_speed = 2.4
	preferred_range = 16.0
	detection_range = 70.0
	default_weakpoint_multiplier = WEAKPOINT_MULT
	arena_neon_color = MAGENTA
	arena_accent_color = CYAN
	death_despawn_delay_sec = 2.5


func _ready() -> void:
	super._ready()


# =====================================================================================
# net_aux helpers
# =====================================================================================

func _aux_get(shift: int, width: int) -> int:
	return (net_aux >> shift) & ((1 << width) - 1)


func _aux_set(shift: int, width: int, value: int) -> void:
	var m: int = ((1 << width) - 1) << shift
	net_aux = (net_aux & ~m) | ((value << shift) & m)


func _aux_flag(bit: int, on: bool) -> void:
	net_aux = (net_aux | bit) if on else (net_aux & ~bit)


func simon_mode() -> int:
	return _aux_get(AUX_MODE_SHIFT, AUX_MODE_BITS)


func simon_seed() -> int:
	return _aux_get(AUX_SEED_SHIFT, AUX_SEED_BITS)


func simon_step() -> int:
	return _aux_get(AUX_STEP_SHIFT, AUX_STEP_BITS)


func fork_mask() -> int:
	return _aux_get(AUX_FORK_SHIFT, AUX_FORK_BITS)


func is_detuned() -> bool:
	return (net_aux & AUX_DETUNED) != 0


func is_wave_active() -> bool:
	return (net_aux & AUX_WAVE) != 0


## P2 resonance shield: immune unless detuned.
func resonance_shield_up() -> bool:
	return net_phase == 2 and not is_dead and not is_detuned()


# =====================================================================================
# Simon Says (pattern is pure function of the synced seed)
# =====================================================================================

## Deterministic: SIMON_BEATS arrays of TILES_PER_BEAT unique tile indices (row-major, GRID_N x GRID_N).
static func simon_pattern(seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = (seed_value & 0xFFFF) * 7919 + 17
	var idx: Array[int] = []
	for i in GRID_N * GRID_N:
		idx.append(i)
	for i in range(idx.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: int = idx[i]
		idx[i] = idx[j]
		idx[j] = t
	var out: Array = []
	for b in SIMON_BEATS:
		var beat := PackedInt32Array()
		for k in TILES_PER_BEAT:
			beat.append(idx[b * TILES_PER_BEAT + k])
		out.append(beat)
	return out


static func simon_safe_tiles(seed_value: int) -> PackedInt32Array:
	var safe := PackedInt32Array()
	for beat: PackedInt32Array in simon_pattern(seed_value):
		safe.append_array(beat)
	return safe


func _pattern_cached(seed_value: int) -> Array:
	if not _ph_pattern_cache.has(seed_value):
		if _ph_pattern_cache.size() > 16:
			_ph_pattern_cache.clear()
		_ph_pattern_cache[seed_value] = simon_pattern(seed_value)
	return _ph_pattern_cache[seed_value]


func _grid_origin() -> Vector3:
	return arena_center if arena_center.is_finite() else global_position


## Tile index under a world position (-1 when off the stage grid).
func tile_index_at(world_pos: Vector3) -> int:
	var local: Vector3 = world_pos - _grid_origin()
	var half: float = float(GRID_N) * TILE_SIZE * 0.5
	var ix: int = int(floor((local.x + half) / TILE_SIZE))
	var iz: int = int(floor((local.z + half) / TILE_SIZE))
	if ix < 0 or iz < 0 or ix >= GRID_N or iz >= GRID_N:
		return -1
	return iz * GRID_N + ix


func tile_center(index: int) -> Vector3:
	var half: float = float(GRID_N) * TILE_SIZE * 0.5
	var ix: int = index % GRID_N
	var iz: int = index / GRID_N
	return _grid_origin() + Vector3(-half + (float(ix) + 0.5) * TILE_SIZE, 0.0, -half + (float(iz) + 0.5) * TILE_SIZE)


## Host: begin a Simon Says round. seed_value < 0 picks a random 16-bit seed.
func start_simon(seed_value: int = -1) -> void:
	if not is_net_authority() or is_dead:
		return
	if seed_value < 0:
		seed_value = randi_range(1, 0xFFFF)
	_simon_token += 1
	var token: int = _simon_token
	_aux_set(AUX_SEED_SHIFT, AUX_SEED_BITS, seed_value & 0xFFFF)
	_aux_set(AUX_STEP_SHIFT, AUX_STEP_BITS, 1)
	_aux_set(AUX_MODE_SHIFT, AUX_MODE_BITS, SIMON_MODE_SHOW)
	net_sfx(&"boss_phase", _grid_origin())
	net_sfx(&"carillon_bell", _grid_origin(), -4.0)
	try_taunt(&"attack", 0.6)
	for k in range(1, SIMON_BEATS):
		after(BEAT_SEC * float(k), _simon_beat.bind(token, k + 1))
	var t_mem: float = BEAT_SEC * float(SIMON_BEATS)
	after(t_mem, _simon_memory.bind(token))
	after(t_mem + MEMORY_SEC, _simon_verdict.bind(token))
	after(t_mem + MEMORY_SEC + VERDICT_HOLD_SEC, _simon_end.bind(token))


func _simon_live(token: int) -> bool:
	return token == _simon_token and net_phase == 1 and not is_dead


func _simon_beat(token: int, beat: int) -> void:
	if not _simon_live(token):
		return
	_aux_set(AUX_STEP_SHIFT, AUX_STEP_BITS, beat)
	net_sfx(&"carillon_bell", _grid_origin(), -4.0)


func _simon_memory(token: int) -> void:
	if not _simon_live(token):
		return
	_aux_set(AUX_MODE_SHIFT, AUX_MODE_BITS, SIMON_MODE_MEMORY)
	net_sfx(&"enemy_laser_charge", global_position)


func _simon_verdict(token: int) -> void:
	if not _simon_live(token):
		return
	_aux_set(AUX_MODE_SHIFT, AUX_MODE_BITS, SIMON_MODE_VERDICT)
	judge_tiles()
	net_sfx(&"boss_slam", _grid_origin())


func _simon_end(token: int) -> void:
	if token != _simon_token:
		return
	_aux_set(AUX_MODE_SHIFT, AUX_MODE_BITS, SIMON_MODE_IDLE)
	_aux_set(AUX_STEP_SHIFT, AUX_STEP_BITS, 0)


func _simon_cancel() -> void:
	_simon_token += 1
	_aux_set(AUX_MODE_SHIFT, AUX_MODE_BITS, SIMON_MODE_IDLE)
	_aux_set(AUX_STEP_SHIFT, AUX_STEP_BITS, 0)


## Host: the verdict. Every player on the stage grid but NOT on a pattern tile takes TILE_DMG sonic. Returns hits.
func judge_tiles() -> int:
	if not is_net_authority() or is_dead:
		return 0
	var safe: PackedInt32Array = simon_safe_tiles(simon_seed())
	var hits: int = 0
	var gy: float = _grid_origin().y
	for p: Node3D in get_target_players():
		if p == null or not is_instance_valid(p):
			continue
		var pp: Vector3 = p.global_position
		if pp.y - gy > 2.5:
			continue  # mid-air over the stage: the Phantom only judges feet on the floor
		var idx: int = tile_index_at(pp)
		if idx < 0 or safe.has(idx):
			continue
		damage_player(p, TILE_DMG, &"sonic", pp + Vector3.UP)
		net_fx(&"phantom_flash", tile_center(idx) + Vector3(0.0, 0.1, 0.0), Vector3.ZERO, TILE_SIZE * 0.5, &"red")
		hits += 1
	tile_hits += hits
	if hits > 0:
		try_taunt(&"kill", 0.5)
	return hits


# =====================================================================================
# Tuning forks / resonance shield (host)
# =====================================================================================

func get_fork(index: int) -> Node3D:
	if index < 0 or index >= _ph_forks.size():
		return null
	return _ph_forks[index]


## Called by TuningFork.apply_damage (host-only effect). Returns damage absorbed by the fork.
func _on_fork_damaged(index: int, amount: float, _dmg_type: StringName, _source: Node) -> float:
	if not is_net_authority() or is_dead or index < 0 or index >= FORK_COUNT:
		return 0.0
	if net_phase != 2 or is_detuned() or not is_finite(amount) or amount <= 0.0:
		return 0.0
	_prune_forks()
	if ((fork_mask() >> index) & 1) == 1:
		return 0.0
	var dealt: float = minf(amount, _fork_hp[index])
	_fork_hp[index] -= dealt
	if _fork_hp[index] <= 0.0:
		_strike_fork(index)
	return dealt


func _strike_fork(index: int) -> void:
	_fork_time[index] = _boss_time
	_aux_set(AUX_FORK_SHIFT, AUX_FORK_BITS, fork_mask() | (1 << index))
	var fp: Vector3 = _fork_world_pos(index)
	net_fx(&"phantom_flash", fp + Vector3(0.0, 5.3, 0.0), Vector3.ZERO, 2.0, &"green")
	net_sfx(&"carillon_bell", fp, 2.0)
	if fork_mask() == (1 << FORK_COUNT) - 1:
		_detune()


func _prune_forks() -> void:
	var m: int = fork_mask()
	if m == 0:
		return
	for i in FORK_COUNT:
		if ((m >> i) & 1) == 1 and _boss_time - _fork_time[i] > FORK_WINDOW_SEC:
			m &= ~(1 << i)
			_fork_hp[i] = FORK_HP
			net_fx(&"phantom_flash", _fork_world_pos(i) + Vector3(0.0, 5.3, 0.0), Vector3.ZERO, 1.2, &"cyan")
	_aux_set(AUX_FORK_SHIFT, AUX_FORK_BITS, m)


func _reset_forks() -> void:
	for i in FORK_COUNT:
		_fork_hp[i] = FORK_HP
		_fork_time[i] = 0.0
	_aux_set(AUX_FORK_SHIFT, AUX_FORK_BITS, 0)


func _detune() -> void:
	_detuned_until = _boss_time + DETUNE_SEC
	_aux_flag(AUX_DETUNED, true)
	net_fx_reliable(&"phantom_flash", global_position + Vector3(0.0, PH_BODY_CENTER_Y, 0.0), Vector3.ZERO, 7.0, &"magenta")
	net_sfx(&"shield_break", global_position, 3.0)
	try_taunt(&"hurt", 1.0)


func _retune() -> void:
	_detuned_until = -1.0
	_aux_flag(AUX_DETUNED, false)
	_reset_forks()
	if net_phase == 2:
		net_fx(&"phantom_flash", global_position + Vector3(0.0, PH_BODY_CENTER_Y, 0.0), Vector3.ZERO, 6.0, &"violet")
		net_sfx(&"shield_up", global_position)


func _tick_forks_host() -> void:
	if is_detuned():
		if _boss_time >= _detuned_until:
			_retune()
	elif net_phase == 2:
		_prune_forks()


func _fork_world_pos(index: int) -> Vector3:
	var f: Node3D = get_fork(index)
	if f != null and f.is_inside_tree():
		return f.global_position
	var a: float = TAU * (float(index) + 0.5) / float(FORK_COUNT)
	return _grid_origin() + Vector3(cos(a), 0.0, sin(a)) * arena_radius * 0.72


func is_sonic_guarded(p: Node) -> bool:
	if p == null or not is_instance_valid(p):
		return false
	return float(_sonic_guard.get(p.get_instance_id(), -1.0)) >= _boss_time


## Map a damage source (player, weapon rig, projectile...) to the player node that earned the sonic guard.
## Order: player in source chain -> shooter / owner_player / meta owner -> peer id (owner_peer or
## multiplayer authority) -> nearest player within 3 m of the hit point. Null when nobody qualifies.
func _resolve_guard_player(source: Node, hit_pos: Vector3) -> Node:
	var players: Array = get_target_players()
	var n: Node = source
	var guard: int = 0
	while n != null and is_instance_valid(n) and guard < 12:
		if n.is_in_group(&"player"):
			return n
		var next: Node = null
		for key: String in ["shooter", "owner_player"]:
			if key in n:
				var v: Variant = n.get(key)
				if v is Node and is_instance_valid(v):
					next = v as Node
					break
		if next == null and n.has_meta(&"owner"):
			var mv: Variant = n.get_meta(&"owner")
			if mv is Node and is_instance_valid(mv):
				next = mv as Node
		n = next if next != null else n.get_parent()
		guard += 1
	var peer: int = 0
	if source != null and is_instance_valid(source):
		peer = resolve_killer_peer(source)
		if peer <= 0:
			var auth: int = source.get_multiplayer_authority()
			peer = auth if auth > 1 else 0   # default authority (1 = host) says nothing about who fired
	if peer > 0:
		for p: Variant in players:
			if p is Node and is_instance_valid(p):
				var pn: Node = p as Node
				var pid: int = int(pn.get("peer_id")) if "peer_id" in pn else String(pn.name).to_int()
				if pid == peer:
					return pn
	var best: Node = null
	var best_d: float = 3.0
	if is_finite(hit_pos.x) and is_finite(hit_pos.y) and is_finite(hit_pos.z):
		for p: Variant in players:
			if p is Node3D and is_instance_valid(p):
				var d: float = (p as Node3D).global_position.distance_to(hit_pos)
				if d <= best_d:
					best_d = d
					best = p as Node
	return best


func _apply_damage_impl(amount: float, hit_pos: Vector3, source: Node, damage_type: StringName, is_weakpoint: bool) -> float:
	if is_net_authority() and not is_dead:
		if damage_type == &"sonic":
			var guard_p: Node = _resolve_guard_player(source, hit_pos)
			if guard_p != null:
				_sonic_guard[guard_p.get_instance_id()] = _boss_time + SONIC_GUARD_SEC
		if resonance_shield_up():
			_pending_weakpoint_area = null
			if cooldown_ready(&"ping"):
				start_cooldown(&"ping", 0.3)
				net_fx(&"phantom_flash", hit_pos, Vector3.ZERO, 1.0, &"violet")
			return 0.0
	return super(amount, hit_pos, source, damage_type, is_weakpoint)


# =====================================================================================
# Encore: adds + sonic wave (host)
# =====================================================================================

func encore_wave() -> int:
	if not is_net_authority() or is_dead:
		return 0
	adds_waves += 1
	var spawned: Array = spawn_adds(&"ta_bot", ADDS_BASE, minf(arena_radius * 0.55, 16.0))
	last_adds_count = spawned.size()
	net_fx(&"phantom_flash", global_position + Vector3(0.0, PH_PIPE_TOP_Y, 0.0), Vector3.ZERO, 4.0, &"gold")
	net_sfx(&"boss_phase", global_position)
	try_taunt(&"attack", 1.0)
	return last_adds_count


func start_sonic_wave() -> void:
	if not is_net_authority() or is_dead or _wave_active or _wave_pending:
		return
	_wave_pending = true
	set_ai_state(AIState.TELEGRAPH, WAVE_TELE_SEC + 0.3)
	telegraph_circle(global_position, arena_radius + 2.0, WAVE_TELE_SEC, MAGENTA)
	net_fx(&"phantom_flash", global_position + Vector3(0.0, PH_FLOAT_Y + PH_MASK_Y, -1.5).rotated(Vector3.UP, rotation.y), Vector3.ZERO, 2.5, &"magenta")
	net_sfx(&"enemy_laser_charge", global_position, 3.0)
	try_taunt(&"attack", 0.6)
	after(WAVE_TELE_SEC, release_sonic_wave)


func release_sonic_wave() -> void:
	if not is_net_authority() or is_dead:
		return
	_wave_pending = false
	_wave_active = true
	_wave_t0 = _boss_time
	_wave_center = global_position
	_wave_hit.clear()
	_aux_flag(AUX_WAVE, true)
	net_fx_reliable(&"phantom_wave", _wave_center, Vector3.ZERO, WAVE_SPEED)
	net_sfx(&"boss_slam", _wave_center, 4.0)


func _tick_wave_host() -> void:
	if not _wave_active:
		return
	var r: float = WAVE_START_R + (_boss_time - _wave_t0) * WAVE_SPEED
	for p: Node3D in get_target_players():
		if p == null or not is_instance_valid(p):
			continue
		var id: int = p.get_instance_id()
		if _wave_hit.has(id):
			continue
		var pp: Vector3 = p.global_position
		var flat := Vector3(pp.x - _wave_center.x, 0.0, pp.z - _wave_center.z)
		var d: float = flat.length()
		if d > r or d < r - WAVE_BAND:
			continue
		_wave_hit[id] = true
		if is_sonic_guarded(p):
			wave_blocks += 1
			net_fx(&"phantom_flash", pp + Vector3.UP, Vector3.ZERO, 1.6, &"cyan")
			continue
		if pp.y - _wave_center.y > WAVE_JUMP_CLEAR:
			continue  # jumped the wall of sound
		damage_player(p, WAVE_DMG, &"sonic", pp + Vector3.UP)
		var dir: Vector3 = flat / d if d > 0.01 else Vector3.FORWARD
		push_player(p, dir * 7.0 + Vector3.UP * 2.0)
		wave_hits += 1
	if r >= arena_radius + 2.0:
		_wave_active = false
		_aux_flag(AUX_WAVE, false)


# =====================================================================================
# Phases
# =====================================================================================

func _on_phase_entered(phase: int) -> void:
	phase_log.append(phase)
	match phase:
		1:
			_set_marquee("TONIGHT: THE PHANTOM")
		2:
			_set_marquee("DETUNE THE FORKS!")
		3:
			_set_marquee("ENCORE! ENCORE!")
	if not is_net_authority():
		return
	match phase:
		1:
			start_cooldown(&"simon", 4.0)
			start_cooldown(&"bars", 2.5)
		2:
			_simon_cancel()
			_reset_forks()
			_aux_flag(AUX_DETUNED, false)
			start_cooldown(&"bars", 2.0)
			net_fx_reliable(&"phantom_flash", global_position + Vector3(0.0, PH_BODY_CENTER_Y, 0.0), Vector3.ZERO, 7.0, &"violet")
			net_sfx(&"shield_up", global_position, 3.0)
		3:
			_simon_cancel()
			_detuned_until = -1.0
			_aux_flag(AUX_DETUNED, false)
			_reset_forks()
			start_cooldown(&"wave", 4.0)
			start_cooldown(&"bars", 3.0)
			encore_wave()
			start_cooldown(&"encore_adds", ADDS_INTERVAL_SEC)


# =====================================================================================
# Host AI
# =====================================================================================

func _boss_tick(delta: float, target: Node3D) -> void:
	_tick_forks_host()
	_tick_wave_host()
	if net_phase >= 3 and cooldown_ready(&"encore_adds"):
		encore_wave()
		start_cooldown(&"encore_adds", ADDS_INTERVAL_SEC)
	if not combat_ai_enabled or target == null or not is_instance_valid(target):
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
		return
	_move_tick(delta, target)
	if net_phase == 1 and simon_mode() == SIMON_MODE_IDLE and cooldown_ready(&"simon"):
		start_cooldown(&"simon", SIMON_CYCLE_SEC)
		start_simon()
	if net_phase >= 3 and cooldown_ready(&"wave") and not _wave_active and not _wave_pending:
		start_cooldown(&"wave", WAVE_COOLDOWN_SEC)
		start_sonic_wave()
	if cooldown_ready(&"bars") and ai_state != AIState.TELEGRAPH:
		start_cooldown(&"bars", [3.4, 4.0, 3.0][clampi(net_phase - 1, 0, 2)])
		_fire_sound_bars(target)


func _move_tick(delta: float, target: Node3D) -> void:
	var tp: Vector3 = target.global_position
	safe_look_at_horizontal(tp, delta, 1.4)
	var my: Vector3 = global_position
	var want := Vector3.ZERO
	var c: Vector3 = _grid_origin()
	var from_c := Vector3(my.x - c.x, 0.0, my.z - c.z)
	if ai_state == AIState.TELEGRAPH:
		want = Vector3.ZERO
	elif from_c.length() > 10.0:
		want = -from_c.normalized()   # the organ never leaves its stage
	else:
		var to := Vector3(tp.x - my.x, 0.0, tp.z - my.z)
		if to.length() > preferred_range:
			want = to.normalized()
	var spd: float = get_effective_move_speed()
	velocity.x = move_toward(velocity.x, want.x * spd, 6.0 * delta)
	velocity.z = move_toward(velocity.z, want.z * spd, 6.0 * delta)


func _fire_sound_bars(target: Node3D) -> void:
	var from: Vector3 = get_muzzle_position()
	var tp: Vector3 = target.global_position
	var n: int = 3 if net_phase < 3 else 4
	for i in n:
		var off := Vector3.ZERO if i == 0 else Vector3(randf_range(-4.5, 4.5), 0.0, randf_range(-4.5, 4.5))
		var t: float = 1.25 + 0.12 * float(i)
		var v: Vector3 = EnemyProjectilesScript.ballistic_velocity(from, tp + off, BAR_GRAVITY, t)
		fire_projectile(from, v, BAR_DMG, {
			"gravity": BAR_GRAVITY, "radius": BAR_RADIUS, "telegraph": true, "kind": &"shell",
			"color": MAGENTA, "size": 1.8, "dmg_type": &"sonic", "life": 4.0, "falloff_min": 0.4,
		})
	net_sfx(&"mortar_launch", from)
	try_taunt(&"attack", 0.25)


func _boss_on_death(_was_weakpoint_kill: bool, _source: Node) -> void:
	_wave_active = false
	_wave_pending = false
	_simon_token += 1
	net_aux = 0


func knockback_scale() -> float:
	return 0.05


func _death_scrap_color() -> Color:
	return MAGENTA


# =====================================================================================
# FX (all peers)
# =====================================================================================

func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"phantom_wave":
			_spawn_wave_ring(a, f)
		&"phantom_flash":
			_spawn_flash(a, _fx_color(s), f)
		_:
			super._play_fx(kind, a, b, f, s)


func _fx_color(s: StringName) -> Color:
	match s:
		&"red":
			return Color(1.0, 0.12, 0.15)
		&"green":
			return Color(0.3, 1.0, 0.5)
		&"cyan":
			return CYAN
		&"violet":
			return VIOLET
		&"gold":
			return GOLD
	return MAGENTA


func _fx_parent() -> Node:
	if _arena_root != null and is_instance_valid(_arena_root):
		return _arena_root
	return self


func _spawn_wave_ring(center: Vector3, speed: float) -> void:
	var root := Node3D.new()
	root.name = "SonicWave"
	root.top_level = true
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.45)
	mat.emission_enabled = true
	mat.emission = MAGENTA
	mat.emission_energy_multiplier = 3.0
	var wall := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = WAVE_HEIGHT
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 64
	cm.rings = 1
	wall.mesh = cm
	wall.position.y = WAVE_HEIGHT * 0.5
	wall.material_override = mat
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(wall)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.97
	tm.outer_radius = 1.0
	tm.rings = 64
	tm.ring_segments = 4
	rim.mesh = tm
	rim.position.y = WAVE_HEIGHT
	rim.material_override = EnemyFX.neon_material(Color(1.0, 0.6, 0.95), 6.0)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(rim)
	_fx_parent().add_child(root)
	root.global_position = center + Vector3(0.0, 0.05, 0.0)
	root.scale = Vector3(WAVE_START_R, 1.0, WAVE_START_R)
	_ph_rings.append([root, _boss_time, speed, mat])


func _spawn_flash(pos: Vector3, color: Color, radius: float) -> void:
	var root := Node3D.new()
	root.name = "PhantomFlash"
	root.top_level = true
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.6)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.0
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.82
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 6
	mi.mesh = tm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	sm.radial_segments = 12
	sm.rings = 6
	core.mesh = sm
	core.material_override = mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	_fx_parent().add_child(root)
	root.global_position = pos
	root.scale = Vector3.ONE * maxf(0.2, radius * 0.3)
	_ph_flashes.append([root, _boss_time, 0.55, maxf(0.5, radius), mat])


func _animate_fx() -> void:
	var i: int = _ph_rings.size() - 1
	while i >= 0:
		var e: Array = _ph_rings[i]
		var n: Node3D = e[0]
		if n == null or not is_instance_valid(n):
			_ph_rings.remove_at(i)
			i -= 1
			continue
		var r: float = WAVE_START_R + (_boss_time - float(e[1])) * float(e[2])
		var max_r: float = arena_radius + 2.0
		if r >= max_r:
			n.queue_free()
			_ph_rings.remove_at(i)
		else:
			n.scale = Vector3(r, 1.0, r)
			var m: StandardMaterial3D = e[3]
			m.albedo_color.a = 0.5 * (1.0 - 0.6 * r / max_r)
		i -= 1
	var j: int = _ph_flashes.size() - 1
	while j >= 0:
		var e2: Array = _ph_flashes[j]
		var n2: Node3D = e2[0]
		var k: float = (_boss_time - float(e2[1])) / float(e2[2])
		if n2 == null or not is_instance_valid(n2) or k >= 1.0:
			if n2 != null and is_instance_valid(n2):
				n2.queue_free()
			_ph_flashes.remove_at(j)
		else:
			n2.scale = Vector3.ONE * float(e2[3]) * (0.3 + 0.7 * k)
			var m2: StandardMaterial3D = e2[4]
			m2.albedo_color.a = 0.65 * (1.0 - k)
		j -= 1


# =====================================================================================
# Visual tick (all peers)
# =====================================================================================

func _boss_visual_tick(_delta: float) -> void:
	var t: float = _boss_time
	var tempo: float = [4.0, 5.0, 8.0][clampi(net_phase - 1, 0, 2)]
	var beat: float = maxf(0.0, sin(t * tempo))
	var charging: bool = ai_state == AIState.TELEGRAPH or simon_mode() == SIMON_MODE_SHOW or simon_mode() == SIMON_MODE_MEMORY
	_update_bubble(t)
	_update_tiles()
	_update_forks(t)
	_update_spots(t)
	_animate_fx()
	# Cosmetic body motion: skipped beyond 150 m from the camera (cloak sway itself is shader-driven).
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null and cam.global_position.distance_squared_to(global_position) > 22500.0:
		return
	if _ph_float != null:
		_ph_float.position.y = PH_FLOAT_Y + 0.2 * sin(t * 1.3)
		_ph_float.rotation.z = 0.03 * sin(t * 0.9)
	if _ph_cloak_outer != null:
		_ph_cloak_outer.set_shader_parameter(&"pulse", (1.0 if charging else 0.0) + 0.5 * beat)
	if _ph_mask_mat != null:
		_ph_mask_mat.emission_energy_multiplier = (2.2 if charging else 0.3) + 0.25 * beat
	if _ph_mask_light != null:
		_ph_mask_light.light_energy = (4.0 if charging else 1.0) + 0.6 * beat
	if _ph_pipe_mat_a != null:
		_ph_pipe_mat_a.emission_energy_multiplier = 2.0 + 3.0 * beat
	if _ph_pipe_mat_b != null:
		_ph_pipe_mat_b.emission_energy_multiplier = 2.0 + 3.0 * maxf(0.0, sin(t * tempo + PI))
	var sway: float = sin(t * tempo * 0.5) * (0.22 if net_phase >= 3 else 0.12)
	if _ph_arm_l != null:
		_ph_arm_l.rotation.x = 0.55 + sway
	if _ph_arm_r != null:
		_ph_arm_r.rotation.x = 0.55 - sway


func _update_bubble(t: float) -> void:
	if _ph_bubble == null:
		return
	if net_phase != 2 or is_dead:
		_ph_bubble.visible = false
		return
	if is_detuned():
		_ph_bubble.visible = fmod(t, 0.24) < 0.06
		if _ph_bubble_mat != null:
			_ph_bubble_mat.albedo_color = Color(MAGENTA.r, MAGENTA.g, MAGENTA.b, 0.08)
	else:
		_ph_bubble.visible = true
		if _ph_bubble_mat != null:
			_ph_bubble_mat.albedo_color = Color(VIOLET.r, VIOLET.g, VIOLET.b, 0.16 + 0.06 * sin(t * 5.0))


func _update_tiles() -> void:
	if _ph_tiles.is_empty():
		return
	var mode: int = simon_mode() if (net_phase == 1 and not is_dead) else SIMON_MODE_IDLE
	var key: int = (simon_seed() << 8) | (simon_step() << 4) | mode
	if key == _ph_tile_key:
		return
	_ph_tile_key = key
	var off: Material = _ph_tile_mats.get(&"off")
	for tile: MeshInstance3D in _ph_tiles:
		tile.material_override = off
	if mode == SIMON_MODE_IDLE or mode == SIMON_MODE_MEMORY:
		return
	var pattern: Array = _pattern_cached(simon_seed())
	if mode == SIMON_MODE_SHOW:
		var b: int = clampi(simon_step() - 1, 0, SIMON_BEATS - 1)
		for idx: int in (pattern[b] as PackedInt32Array):
			_ph_tiles[idx].material_override = _ph_tile_mats.get(&"beat")
	elif mode == SIMON_MODE_VERDICT:
		var safe := PackedInt32Array()
		for beat_arr: PackedInt32Array in pattern:
			safe.append_array(beat_arr)
		for i in _ph_tiles.size():
			_ph_tiles[i].material_override = _ph_tile_mats.get(&"safe") if safe.has(i) else _ph_tile_mats.get(&"danger")


func _update_forks(t: float) -> void:
	var m: int = fork_mask()
	var det: bool = is_detuned()
	for i in _ph_fork_mats.size():
		var mat: StandardMaterial3D = _ph_fork_mats[i]
		var c: Color
		var e: float
		if is_dead:
			c = Color(0.3, 0.3, 0.35)
			e = 0.2
		elif det:
			c = MAGENTA
			e = 2.0 + 5.0 * maxf(0.0, sin(t * 18.0 + float(i)))
		elif net_phase == 2 and ((m >> i) & 1) == 1:
			c = Color(0.35, 1.0, 0.5)
			e = 6.0
		elif net_phase == 2:
			c = CYAN
			e = 2.0 + 2.0 * maxf(0.0, sin(t * 4.0 + float(i) * 1.3))
		else:
			c = GOLD
			e = 0.7
		mat.albedo_color = c
		mat.emission = c
		mat.emission_energy_multiplier = e
		if i < _ph_fork_lights.size():
			_ph_fork_lights[i].light_color = c
			_ph_fork_lights[i].light_energy = e * 0.6


func _update_spots(t: float) -> void:
	for i in _ph_spots.size():
		var pivot: Node3D = _ph_spots[i]
		var base: Vector3 = pivot.get_meta(&"base_pos", pivot.position)
		var ang: float = t * (0.35 + 0.08 * float(i)) + float(i) * 1.7
		var aim := Vector3(cos(ang) * 9.0, 0.0, sin(ang) * 9.0)
		var dir: Vector3 = aim - base
		if dir.length_squared() > 0.01:
			pivot.transform = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), base)


func _set_marquee(text: String) -> void:
	if _ph_marquee != null and is_instance_valid(_ph_marquee):
		_ph_marquee.text = text


func _on_death_presented(_was_weakpoint_kill: bool) -> void:
	_set_marquee("BRAVO! FINAL CURTAIN")
	if _ph_bubble != null:
		_ph_bubble.visible = false
	for e: Array in _ph_rings:
		var n: Node3D = e[0]
		if n != null and is_instance_valid(n):
			n.queue_free()
	_ph_rings.clear()
	var off: Material = _ph_tile_mats.get(&"off")
	for tile: MeshInstance3D in _ph_tiles:
		tile.material_override = off
	_update_forks(_boss_time)


# =====================================================================================
# Debug hooks
# =====================================================================================

func debug_showcase() -> void:
	super.debug_showcase()
	if get_nearest_player() == null:
		rotation.y = PI   # capture camera sits on +Z; turn the console toward it
	match net_phase:
		1:
			_aux_set(AUX_SEED_SHIFT, AUX_SEED_BITS, 4242)
			_aux_set(AUX_STEP_SHIFT, AUX_STEP_BITS, 2)
			_aux_set(AUX_MODE_SHIFT, AUX_MODE_BITS, SIMON_MODE_SHOW)
			set_ai_state(AIState.TELEGRAPH, 3.0)
			telegraph_circle(global_position + Vector3(4.0, 0.0, 7.0), BAR_RADIUS, 3.0, MAGENTA)
		2:
			_aux_set(AUX_FORK_SHIFT, AUX_FORK_BITS, 0b0101)
		_:
			set_ai_state(AIState.TELEGRAPH, 3.0)
			_spawn_wave_ring(global_position, WAVE_SPEED)
			if not _ph_rings.is_empty():
				_ph_rings[_ph_rings.size() - 1][1] = _boss_time - 0.35
			_aux_flag(AUX_WAVE, true)
	_boss_visual_tick(0.0)


# =====================================================================================
# Procedural model: floating spectral pipe-organ phantom (front = -Z)
# =====================================================================================

func _ensure_body_collision_shape() -> void:
	for child: Node in get_children():
		if child is CollisionShape3D:
			return
	var cs := CollisionShape3D.new()
	cs.name = "BodyCollisionShape"
	var bs := BoxShape3D.new()
	bs.size = Vector3(4.2, 7.4, 3.4)   # floating cloak + pauldrons + mask (~0.3-7.7 m)
	cs.shape = bs
	cs.position = Vector3(0.0, 4.0, 0.1)
	add_child(cs)


func _setup_archetype_visual_and_weakpoints() -> void:
	if _weakpoint_areas.is_empty():
		register_weakpoint_area(&"Socket_Weakpoint", PH_WEAKPOINT_R, WEAKPOINT_MULT, "Weakpoint_Mask")


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs: int = 12, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _sphere(parent: Node3D, r: float, pos: Vector3, mat: Material, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 20
	sm.rings = 10
	mi.mesh = sm
	mi.position = pos
	mi.scale = scl
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _neon(parent: Node3D, size: Vector3, pos: Vector3, color: Color, energy: float = 4.0, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi: MeshInstance3D = _box(parent, size, pos, EnemyFX.neon_material(color, energy), rot)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _torus(parent: Node3D, inner: float, outer: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 32
	tm.ring_segments = 8
	mi.mesh = tm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## ---- AAA silhouette pass: ~8.5 m floating spectral pipe-organ phantom (front = -Z) ----
## Layout: a floating body (pivot _ph_float, hem ~0.3 m off the ground) wears layered, tattered holo-cloaks.
## The cloaks are shell meshes with a cached ShaderMaterial: vertex sway, pleats, hem tatters and a fresnel edge.
## The front opens on layered lacquer and gold armour plates with neon ribs. A porcelain opera mask with slit
## eyes sits at ~6.8 m. A fan of organ pipes rises from the spine like wings (rings pulse with the music).
## Conductor arms in tattered sleeves; holo-notes and sheet music drift around it. ~40 MeshInstances.

const PH_FLOAT_Y: float = 0.6
const PH_MASK_Y: float = 6.15        # local to _ph_float
const PH_BODY_CENTER_Y: float = 4.2  # world-ish (root) centre of the silhouette
const PH_PIPE_TOP_Y: float = 8.3     # world-ish height of the sound-bar muzzle (pipe crown)
const PH_WEAKPOINT_R: float = 1.1
const PhKit := preload("res://entities/enemies/EnemyMeshKit.gd")

static var _ph_cache: Dictionary = {}

const PH_CLOAK_SHADER := """shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec4 base_col : source_color = vec4(0.045, 0.02, 0.07, 1.0);
uniform vec4 edge_col : source_color = vec4(1.0, 0.12, 0.72, 1.0);
uniform vec4 hem_col : source_color = vec4(0.1, 0.92, 1.0, 1.0);
uniform float energy = 2.2;
uniform float pulse = 0.0;
uniform float sway = 0.22;
uniform float speed = 1.1;
uniform float tatter = 0.2;
uniform float strips = 26.0;
uniform float seed_v = 0.0;
float h1(float n) { return fract(sin(n * 12.9898 + seed_v * 78.233) * 43758.5453); }
void vertex() {
	float w = UV.y * UV.y;
	float a = UV.x * 6.2831853;
	VERTEX.x += sin(TIME * speed + a * 3.0 + VERTEX.y * 0.8) * sway * w;
	VERTEX.z += cos(TIME * speed * 0.83 + a * 2.0 + VERTEX.y * 0.6) * sway * w;
	VERTEX.y += sin(TIME * speed * 1.7 + a * 7.0) * sway * 0.25 * w;
}
void fragment() {
	float sid = floor(UV.x * strips);
	float lx = fract(UV.x * strips);
	float mid = 1.0 - abs(lx - 0.5) * 2.0;
	float lim = 1.0 - tatter * (0.2 + 0.8 * h1(sid)) - tatter * 0.6 * (1.0 - mid);
	if (UV.y > lim) { discard; }
	if (lx < 0.05 && UV.y > lim - tatter * (1.0 + 2.5 * h1(sid + 31.0))) { discard; }
	float g = smoothstep(lim - 0.07, lim, UV.y);
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.5);
	float scan = step(0.5, fract(UV.y * 70.0 - TIME * 0.7));
	float fold = 0.55 + 0.45 * sin(UV.x * strips * 6.2831853);
	ALBEDO = base_col.rgb * fold;
	ROUGHNESS = 0.62;
	METALLIC = 0.1;
	SPECULAR = 0.35;
	EMISSION = edge_col.rgb * (fres * (0.75 + 0.2 * scan) + 0.006) * energy * (1.0 + pulse) + hem_col.rgb * g * energy * 1.1;
}
"""

const PH_VEIL_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 color : source_color = vec4(0.62, 0.25, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float sway = 0.35;
uniform float speed = 0.9;
void vertex() {
	float w = UV.y * UV.y;
	float a = UV.x * 6.2831853;
	VERTEX.x += sin(TIME * speed + a * 3.0 + VERTEX.y * 0.7) * sway * w;
	VERTEX.z += cos(TIME * speed * 0.77 + a * 2.0) * sway * w;
}
void fragment() {
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	float fade = smoothstep(0.0, 0.18, UV.y) * (1.0 - smoothstep(0.65, 1.0, UV.y));
	float streak = 0.55 + 0.45 * sin(UV.x * 40.0 + TIME * 1.5 + UV.y * 6.0);
	float scan = 0.75 + 0.25 * step(0.5, fract(UV.y * 45.0 - TIME * 1.2));
	float a = (fres * 0.85 + 0.05) * fade * streak * scan * intensity;
	ALBEDO = color.rgb * a * 2.0;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""


static func _ph_shader(id: String, code: String) -> Shader:
	var key := "shader|" + id
	if _ph_cache.has(key):
		return _ph_cache[key]
	var sh := Shader.new()
	sh.code = code
	_ph_cache[key] = sh
	return sh


## Open (or closed if gap_deg == 0) surface of revolution. prof = [(y, r), ...] from top to hem.
## UV.x runs around the arc, UV.y = 0 at the top to 1 at the hem (drives shader sway and tatter). Pleats deepen toward the hem.
static func _ph_shell(key: String, prof: PackedVector2Array, segs: int, gap_deg: float, pleat: float = 0.06, depth_z: float = 0.85) -> ArrayMesh:
	var k := "shell|" + key
	if _ph_cache.has(k):
		return _ph_cache[k]
	var pts := PackedVector2Array()
	for i in prof.size() - 1:
		for s in 3:
			pts.append(prof[i].lerp(prof[i + 1], float(s) / 3.0))
	pts.append(prof[prof.size() - 1])
	var lens := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		lens.append(lens[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total: float = maxf(lens[lens.size() - 1], 0.001)
	var g: float = deg_to_rad(gap_deg) * 0.5
	var a0: float = PI + g
	var a1: float = 3.0 * PI - g
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = segs + 1
	for i in pts.size():
		var v: float = lens[i] / total
		for j in cols:
			var u: float = float(j) / float(segs)
			var a: float = lerpf(a0, a1, u)
			var r: float = pts[i].y * (1.0 + pleat * v * sin(a * 13.0))
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(sin(a) * r, pts[i].x, cos(a) * r * depth_z))
	for i in pts.size() - 1:
		for j in segs:
			var i0: int = i * cols + j
			var i1: int = i0 + 1
			var i2: int = i0 + cols
			var i3: int = i2 + 1
			st.add_index(i0)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i3)
	st.generate_normals()
	var m := st.commit()
	_ph_cache[k] = m
	return m


## Merge [[Mesh, Transform3D], ...] (same primitive kind) into one draw call.
static func _ph_merge(key: String, items: Array) -> ArrayMesh:
	var k := "merge|" + key
	if _ph_cache.has(k):
		return _ph_cache[k]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for it: Array in items:
		st.append_from(it[0] as Mesh, 0, it[1] as Transform3D)
	var m := st.commit()
	_ph_cache[k] = m
	return m


static func _ph_torus_mesh(inner: float, outer: float) -> TorusMesh:
	var k := "torus|%.3f|%.3f" % [inner, outer]
	if _ph_cache.has(k):
		return _ph_cache[k]
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 20
	tm.ring_segments = 8
	_ph_cache[k] = tm
	return tm


static func _ph_capsule(r: float, h: float) -> CapsuleMesh:
	var k := "cap|%.3f|%.3f" % [r, h]
	if _ph_cache.has(k):
		return _ph_cache[k]
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 12
	c.rings = 4
	_ph_cache[k] = c
	return c


## 32x32 glyph sprites: 0 = eighth note, 1 = sheet-music page.
static func _ph_glyph(kind: int) -> Texture2D:
	var k := "glyph|%d" % kind
	if _ph_cache.has(k):
		return _ph_cache[k]
	var n: int = 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for y in n:
		for x in n:
			var a: float = 0.0
			if kind == 0:
				var dx: float = (float(x) - 11.0) / 6.5
				var dy: float = (float(y) - 23.0) / 4.6
				var rx: float = dx * 0.94 + dy * 0.34
				var ry: float = -dx * 0.34 + dy * 0.94
				if rx * rx + ry * ry <= 1.0:
					a = 1.0
				if x >= 16 and x <= 18 and y >= 4 and y <= 23:
					a = 1.0
				var fy: float = 4.0 + (float(x) - 18.0) * 1.1
				if x >= 18 and x <= 26 and float(y) >= fy and float(y) <= fy + 3.0:
					a = 1.0
			else:
				if x >= 5 and x <= 26 and y >= 2 and y <= 29:
					a = 0.35
					if y >= 7 and y <= 25 and (y - 7) % 4 == 0 and x >= 7 and x <= 24:
						a = 1.0
					if (x == 11 and y >= 9 and y <= 15) or (x == 19 and y >= 13 and y <= 19):
						a = 1.0
					var d1 := Vector2(float(x) - 9.5, float(y) - 15.5)
					var d2 := Vector2(float(x) - 17.5, float(y) - 19.5)
					if d1.length() < 1.8 or d2.length() < 1.8:
						a = 1.0
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var tex := ImageTexture.create_from_image(img)
	_ph_cache[k] = tex
	return tex


func _ph_cloak_mat(base: Color, edge: Color, hem: Color, tatter: float, sway: float, strips: float, sd: float, energy: float = 2.2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _ph_shader("cloak", PH_CLOAK_SHADER)
	m.set_shader_parameter(&"base_col", base)
	m.set_shader_parameter(&"edge_col", edge)
	m.set_shader_parameter(&"hem_col", hem)
	m.set_shader_parameter(&"tatter", tatter)
	m.set_shader_parameter(&"sway", sway)
	m.set_shader_parameter(&"strips", strips)
	m.set_shader_parameter(&"seed_v", sd)
	m.set_shader_parameter(&"energy", energy)
	return m


func _ph_veil_mat(color: Color, intensity: float, sway: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _ph_shader("veil", PH_VEIL_SHADER)
	m.set_shader_parameter(&"color", color)
	m.set_shader_parameter(&"intensity", intensity)
	m.set_shader_parameter(&"sway", sway)
	return m


func _ph_add_glyph_particles(parent: Node3D, pname: String, kind: int, amount: int, size: float, colors: PackedColorArray) -> void:
	if EnemyFX.is_headless():
		return
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 5.0
	pm.emission_ring_radius = 3.6
	pm.emission_ring_inner_radius = 2.2
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.7
	pm.gravity = Vector3(0.0, 0.25, 0.0)
	pm.tangential_accel_min = 0.25
	pm.tangential_accel_max = 0.6
	pm.angle_min = -25.0
	pm.angle_max = 25.0
	pm.scale_min = 0.75
	pm.scale_max = 1.25
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 0.8, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var gi := Gradient.new()
	var offs := PackedFloat32Array()
	for i in colors.size():
		offs.append(float(i) / maxf(1.0, float(colors.size() - 1)))
	gi.offsets = offs
	gi.colors = colors
	gi.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var git := GradientTexture1D.new()
	git.gradient = gi
	git.use_hdr = true
	pm.color_initial_ramp = git
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _ph_glyph(kind)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	var p: GeometryInstance3D = EnemyFX.make_particles(pname, amount, 4.5, pm, quad, 9.0, 0.0)
	p.set(&"one_shot", false)
	p.set(&"local_coords", true)
	p.set(&"emitting", true)
	p.position = Vector3(0.0, 3.6, 0.0)
	parent.add_child(p)


func _build_visual_fallback() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	var lacquer: Material = PhKit.mat_paint(Color(0.07, 0.045, 0.09), 0.32, 0.45, true)
	var plate: Material = PhKit.mat_metal(Color(0.16, 0.13, 0.2), 0.3)
	var gold: Material = PhKit.mat_metal(Color(0.95, 0.7, 0.3), 0.22)
	var brass: Material = PhKit.mat_brass()
	var gunmetal: Material = PhKit.mat_gunmetal()
	var groove: Material = PhKit.mat_groove()
	_ph_pipe_mat_a = EnemyFX.neon_material(MAGENTA, 4.0).duplicate() as StandardMaterial3D
	_ph_pipe_mat_b = EnemyFX.neon_material(CYAN, 4.0).duplicate() as StandardMaterial3D

	var body := Node3D.new()
	body.name = "Float"
	body.position = Vector3(0.0, PH_FLOAT_Y, 0.0)
	root.add_child(body)
	_ph_float = body

	# --- layered tattered cloaks (shader sway; outer + capelet share the pulse)
	_ph_cloak_outer = _ph_cloak_mat(Color(0.03, 0.012, 0.05), MAGENTA, CYAN, 0.2, 0.26, 26.0, 1.0, 1.1)
	var mantle_mat: ShaderMaterial = _ph_cloak_mat(Color(0.02, 0.014, 0.035), CYAN, MAGENTA, 0.32, 0.12, 14.0, 7.0, 1.0)
	var inner_mat: ShaderMaterial = _ph_cloak_mat(Color(0.06, 0.015, 0.09), VIOLET, VIOLET, 0.26, 0.2, 20.0, 3.0, 0.7)
	var hood_mat: ShaderMaterial = _ph_cloak_mat(Color(0.015, 0.01, 0.025), MAGENTA, VIOLET, 0.0, 0.0, 12.0, 5.0, 0.7)
	var veil_mat: ShaderMaterial = _ph_veil_mat(VIOLET, 0.32, 0.4)
	var tail_mat: ShaderMaterial = _ph_veil_mat(MAGENTA, 0.6, 0.15)
	var outer := PhKit.mi(body, _ph_shell("outer", PackedVector2Array([
			Vector2(5.45, 1.25), Vector2(4.6, 1.65), Vector2(3.2, 2.05), Vector2(1.6, 2.5), Vector2(0.2, 2.9), Vector2(-0.45, 3.05)]),
			40, 70.0, 0.07), _ph_cloak_outer, Vector3.ZERO, Vector3.ZERO, "CloakOuter")
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	PhKit.mi(body, _ph_shell("inner", PackedVector2Array([
			Vector2(5.0, 1.05), Vector2(3.4, 1.5), Vector2(1.6, 1.85), Vector2(0.3, 2.15)]),
			32, 105.0, 0.05), inner_mat, Vector3.ZERO, Vector3.ZERO, "CloakInner")
	var mantle := PhKit.mi(body, _ph_shell("mantle", PackedVector2Array([
			Vector2(5.85, 0.75), Vector2(5.55, 1.55), Vector2(4.9, 2.05), Vector2(4.1, 2.3)]),
			36, 46.0, 0.09, 0.9), mantle_mat, Vector3.ZERO, Vector3.ZERO, "Capelet")
	mantle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PhKit.mi(body, _ph_shell("hood", PackedVector2Array([
			Vector2(7.35, 0.04), Vector2(7.15, 0.55), Vector2(6.75, 0.95), Vector2(6.1, 1.12), Vector2(5.5, 1.05)]),
			24, 92.0, 0.0, 1.05), hood_mat, Vector3(0.0, 0.0, 0.1), Vector3.ZERO, "Hood")
	var veil := PhKit.mi(body, _ph_shell("veil", PackedVector2Array([
			Vector2(6.9, 1.2), Vector2(5.0, 2.2), Vector2(2.4, 2.9), Vector2(-0.3, 3.5)]),
			28, 40.0, 0.0), veil_mat, Vector3.ZERO, Vector3.ZERO, "SpectralVeil")
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tail := PhKit.mi(body, _ph_shell("tail", PackedVector2Array([
			Vector2(3.0, 0.65), Vector2(1.8, 0.55), Vector2(0.6, 0.3), Vector2(-0.6, 0.04)]),
			16, 0.0, 0.0, 0.7), tail_mat, Vector3(0.0, 0.0, -0.45), Vector3.ZERO, "SpectralTail")
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- armour under the cloak (front opening): layered lacquer plates, gold edges, neon ribs
	var plates: Array = []
	var trims: Array = []
	var ribs: Array = []
	for k in 6:
		var y: float = 5.0 - 0.46 * float(k)
		var w: float = 1.62 - 0.14 * float(k)
		var z: float = -0.95 + 0.07 * float(k)
		plates.append([Vector3(w, 0.42, 0.42), Vector3(0.0, y, z), 0.06])
		trims.append([Vector3(w + 0.06, 0.06, 0.1), Vector3(0.0, y + 0.2, z - 0.17), 0.02])
		if k < 5:
			ribs.append([Vector3(w * 0.8, 0.035, 0.05), Vector3(0.0, y - 0.24, z - 0.12), 0.01])
	trims.append([Vector3(0.12, 2.6, 0.12), Vector3(0.0, 3.9, -1.2), 0.03])   # sternum keel
	PhKit.mi(body, PhKit.bevel_boxes(plates, "ph_plates"), plate, Vector3.ZERO, Vector3.ZERO, "ChestPlates")
	PhKit.mi(body, PhKit.bevel_boxes(trims, "ph_trims"), gold, Vector3.ZERO, Vector3.ZERO, "ChestTrim")
	var rib_mi := PhKit.mi(body, PhKit.bevel_boxes(ribs, "ph_ribs"), _ph_pipe_mat_b, Vector3.ZERO, Vector3.ZERO, "ChestRibs")
	rib_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PhKit.mi(body, PhKit.trim_box(Vector3(1.9, 0.5, 0.75), 0.1, lacquer, gold, 2, 0, 0.05), null, Vector3(0.0, 5.55, -0.75), Vector3.ZERO, "Gorget")
	for sx: float in [-1.0, 1.0]:
		var pl: Array = []
		var pt: Array = []
		for k in 3:
			var off := Vector3(sx * (0.12 * float(k)), -0.3 * float(k), 0.0)
			pl.append([Vector3(1.3 - 0.12 * float(k), 0.28, 1.5 - 0.15 * float(k)), off, 0.08])
			pt.append([Vector3(1.32 - 0.12 * float(k), 0.06, 1.54 - 0.15 * float(k)), off + Vector3(0.0, -0.13, 0.0), 0.02])
		var pos := Vector3(sx * 1.45, 5.6, -0.15)
		var rot := Vector3(0.0, 0.0, -sx * 24.0)
		PhKit.mi(body, PhKit.bevel_boxes(pl, "ph_pauldron%d" % int(sx)), lacquer, pos, rot, "Pauldron")
		PhKit.mi(body, PhKit.bevel_boxes(pt, "ph_pauldront%d" % int(sx)), gold, pos, rot, "PauldronTrim")
	PhKit.mi(body, PhKit.trim_box(Vector3(2.0, 1.5, 0.55), 0.12, lacquer, gold, 3, 1, 0.05), null, Vector3(0.0, 4.95, 1.05), Vector3.ZERO, "WindChest")

	# --- organ-pipe spine + wings (one brass draw call, two pulsing ring draw calls)
	var pipes: Array = []
	var rings_a: Array = []
	var rings_b: Array = []
	var ring_mesh: TorusMesh = _ph_torus_mesh(0.17, 0.27)
	for sx2: float in [-1.0, 1.0]:
		for i in 7:
			var tilt: float = deg_to_rad(10.0 + 9.0 * float(i))
			var length: float = 3.3 - 0.28 * float(i)
			var r: float = 0.17 - 0.012 * float(i)
			var base := Vector3(sx2 * (0.32 + 0.21 * float(i)), 4.55 + 0.08 * float(i), 1.1 + 0.06 * float(i))
			var dir := Vector3(sx2 * sin(tilt), cos(tilt), 0.22 * sin(tilt)).normalized()
			var bas := Basis(Quaternion(Vector3.UP, dir))
			pipes.append([PhKit.bevel_cyl(r, length, 12, 0.02), Transform3D(bas, base + dir * (length * 0.5))])
			var rs: float = r / 0.22
			var ring_t := Transform3D(bas * Basis.from_scale(Vector3(rs, 1.0, rs)), base + dir * (length - 0.06))
			if i % 2 == 0:
				rings_a.append([ring_mesh, ring_t])
			else:
				rings_b.append([ring_mesh, ring_t])
	for c in 3:
		var cx: float = (float(c) - 1.0) * 0.36
		var clen: float = 2.5 if c == 1 else 2.0
		var cbase := Vector3(cx, 5.6, 1.05)
		pipes.append([PhKit.bevel_cyl(0.16, clen, 12, 0.02), Transform3D(Basis(), cbase + Vector3.UP * clen * 0.5)])
		rings_a.append([ring_mesh, Transform3D(Basis.from_scale(Vector3(0.73, 1.0, 0.73)), cbase + Vector3.UP * (clen - 0.06))])
	PhKit.mi(body, _ph_merge("ph_pipes", pipes), brass, Vector3.ZERO, Vector3.ZERO, "OrganPipes")
	var ra := PhKit.mi(body, _ph_merge("ph_rings_a", rings_a), _ph_pipe_mat_a, Vector3.ZERO, Vector3.ZERO, "PipeRingsA")
	var rb := PhKit.mi(body, _ph_merge("ph_rings_b", rings_b), _ph_pipe_mat_b, Vector3.ZERO, Vector3.ZERO, "PipeRingsB")
	ra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- porcelain opera mask, slit eyes, gold filigree and halo
	_ph_mask_mat = StandardMaterial3D.new()
	_ph_mask_mat.albedo_color = Color(0.95, 0.92, 0.9)
	_ph_mask_mat.roughness = 0.16
	_ph_mask_mat.metallic = 0.05
	_ph_mask_mat.clearcoat_enabled = true
	_ph_mask_mat.emission_enabled = true
	_ph_mask_mat.emission = Color(1.0, 0.75, 0.95)
	_ph_mask_mat.emission_energy_multiplier = 0.3
	_ph_mask_mat.rim_enabled = true
	_ph_mask_mat.rim = 0.8
	_sphere(body, 0.78, Vector3(0.0, PH_MASK_Y, -0.95), _ph_mask_mat, Vector3(0.9, 1.22, 0.5))
	var slit: Material = EnemyFX.neon_material(MAGENTA, 8.0)
	_box(body, Vector3(0.36, 0.09, 0.08), Vector3(-0.27, PH_MASK_Y + 0.2, -1.33), slit, Vector3(0.0, 0.0, -0.3))
	_box(body, Vector3(0.36, 0.09, 0.08), Vector3(0.27, PH_MASK_Y + 0.2, -1.33), slit, Vector3(0.0, 0.0, 0.3))
	_box(body, Vector3(0.42, 0.05, 0.06), Vector3(0.0, PH_MASK_Y - 0.4, -1.3), slit)
	var fil := _torus(body, 0.86, 0.93, Vector3(0.0, PH_MASK_Y, -0.98), gold, Vector3(PI * 0.5, 0.0, 0.0))
	fil.scale = Vector3(0.9, 1.0, 1.22)
	PhKit.mi(body, PhKit.bevel_boxes([
			[Vector3(0.9, 0.1, 0.12), Vector3(0.0, 0.0, 0.0), 0.03],
			[Vector3(0.1, 0.5, 0.1), Vector3(0.0, 0.28, 0.02), 0.03],
			[Vector3(0.5, 0.08, 0.1), Vector3(-0.42, 0.12, 0.04), 0.02],
			[Vector3(0.5, 0.08, 0.1), Vector3(0.42, 0.12, 0.04), 0.02]], "ph_brow"),
			gold, Vector3(0.0, PH_MASK_Y + 0.5, -1.18), Vector3.ZERO, "BrowCrest")
	var halo := _torus(body, 1.45, 1.56, Vector3(0.0, PH_MASK_Y + 0.15, 0.25), _ph_pipe_mat_a, Vector3(PI * 0.5, 0.0, 0.0))
	halo.name = "Halo"
	_ph_mask_light = OmniLight3D.new()
	_ph_mask_light.light_color = MAGENTA
	_ph_mask_light.light_energy = 1.0
	_ph_mask_light.omni_range = 7.0
	_ph_mask_light.position = Vector3(0.0, PH_MASK_Y, -2.2)
	body.add_child(_ph_mask_light)

	# --- conductor arms in tattered sleeves (pivots keep the _ph_arm_l/_r sway)
	var sleeve_mesh: ArrayMesh = _ph_shell("sleeve", PackedVector2Array([
			Vector2(0.25, 0.42), Vector2(-0.9, 0.55), Vector2(-2.0, 0.78)]), 14, 0.0, 0.08)
	var hand_mesh: ArrayMesh = PhKit.bevel_boxes([
			[Vector3(0.5, 0.16, 0.5), Vector3.ZERO, 0.05],
			[Vector3(0.07, 0.07, 0.75), Vector3(-0.18, -0.05, -0.55), 0.02],
			[Vector3(0.07, 0.07, 0.85), Vector3(-0.06, -0.05, -0.6), 0.02],
			[Vector3(0.07, 0.07, 0.85), Vector3(0.06, -0.05, -0.6), 0.02],
			[Vector3(0.07, 0.07, 0.75), Vector3(0.18, -0.05, -0.55), 0.02]], "ph_hand")
	for sx4: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "ArmL" if sx4 < 0.0 else "ArmR"
		pivot.position = Vector3(sx4 * 1.75, 5.2, -0.35)
		pivot.rotation = Vector3(0.55, 0.0, sx4 * 0.32)
		body.add_child(pivot)
		PhKit.mi(pivot, sleeve_mesh, _ph_cloak_outer, Vector3.ZERO, Vector3.ZERO, "Sleeve")
		PhKit.mi(pivot, _ph_capsule(0.24, 2.0), gunmetal, Vector3(0.0, -1.0, 0.0))
		_sphere(pivot, 0.27, Vector3(0.0, -2.0, 0.0), brass)
		PhKit.mi(pivot, _ph_capsule(0.19, 1.7), plate, Vector3(0.0, -2.8, 0.0))
		PhKit.mi(pivot, hand_mesh, gold, Vector3(0.0, -3.6, -0.05), Vector3(20.0, 0.0, 0.0), "Hand")
		if sx4 > 0.0:
			var baton := PhKit.cyl(pivot, 0.035, 1.6, EnemyFX.neon_material(CYAN, 6.0), Vector3(0.0, -3.7, -0.9), Vector3(-70.0, 0.0, 0.0), 8, 0.0)
			baton.name = "Baton"
			baton.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_ph_arm_r = pivot
		else:
			_ph_arm_l = pivot

	# --- holo-notes + sheet music drifting around the phantom (render peers only)
	_ph_add_glyph_particles(body, "HoloNotes", 0, 22, 0.55, PackedColorArray([Color(3.0, 0.4, 2.2), Color(0.4, 2.8, 3.0), Color(3.0, 2.2, 0.8)]))
	_ph_add_glyph_particles(body, "SheetMusic", 1, 10, 0.75, PackedColorArray([Color(1.6, 1.5, 1.8), Color(1.2, 0.8, 2.0)]))

	# --- ground glow under the floating hem
	var ground := _torus(root, 2.5, 2.75, Vector3(0.0, 0.06, 0.0), EnemyFX.neon_material(MAGENTA, 3.0))
	ground.name = "GroundRing"
	var under := OmniLight3D.new()
	under.light_color = MAGENTA
	under.light_energy = 2.0
	under.omni_range = 7.0
	under.position = Vector3(0.0, 1.0, -1.0)
	root.add_child(under)

	# resonance shield (P2)
	_ph_bubble = EnemyFX.make_shield_bubble(5.2, VIOLET)
	_ph_bubble.name = "ResonanceShield"
	_ph_bubble.position = Vector3(0.0, PH_BODY_CENTER_Y, 0.0)
	_ph_bubble.scale = Vector3(1.0, 0.95, 0.8)
	_ph_bubble.visible = false
	_ph_bubble_mat = _ph_bubble.material_override as StandardMaterial3D
	root.add_child(_ph_bubble)

	# sockets (root space; the 0.2 m bob stays inside the weakpoint radius)
	var wp := Marker3D.new()
	wp.name = "Socket_Weakpoint"
	wp.position = Vector3(0.0, PH_FLOAT_Y + PH_MASK_Y, -1.15)
	wp.set_meta(&"weakpoint_radius", PH_WEAKPOINT_R)
	wp.set_meta(&"weakpoint_multiplier", WEAKPOINT_MULT)
	wp.set_meta(&"weakpoint_id", &"porcelain_mask")
	root.add_child(wp)
	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.0, PH_PIPE_TOP_Y, 1.1)
	root.add_child(muzzle)
	var eye := Marker3D.new()
	eye.name = "Socket_Eye"
	eye.position = Vector3(0.0, PH_FLOAT_Y + PH_MASK_Y + 0.2, -1.4)
	root.add_child(eye)
	return root


# =====================================================================================
# Arena dressing: Elliott Hall of Music, cyberpunk opening night (local, visual + fork hitboxes)
# =====================================================================================

func _build_arena_dressing(root: Node3D) -> void:
	super._build_arena_dressing(root)
	_build_simon_grid(root)
	_build_forks(root)
	_build_organ_banks(root)
	_build_marquee(root)
	_build_spotlights(root)


func _build_simon_grid(root: Node3D) -> void:
	_ph_tile_mats = {
		&"off": EnemyFX.neon_material(Color(0.55, 0.2, 1.0, 0.07), 0.6, true),
		&"beat": EnemyFX.neon_material(Color(0.1, 0.95, 1.0, 0.85), 4.5, true),
		&"safe": EnemyFX.neon_material(Color(0.25, 1.0, 0.6, 0.75), 3.0, true),
		&"danger": EnemyFX.neon_material(Color(1.0, 0.08, 0.15, 0.8), 4.0, true),
	}
	var grid := Node3D.new()
	grid.name = "SimonGrid"
	root.add_child(grid)
	var pm := PlaneMesh.new()
	pm.size = Vector2(TILE_SIZE - 0.3, TILE_SIZE - 0.3)
	var half: float = float(GRID_N) * TILE_SIZE * 0.5
	_ph_tiles.clear()
	for iz in GRID_N:
		for ix in GRID_N:
			var mi := MeshInstance3D.new()
			mi.mesh = pm
			mi.position = Vector3(-half + (float(ix) + 0.5) * TILE_SIZE, 0.04, -half + (float(iz) + 0.5) * TILE_SIZE)
			mi.material_override = _ph_tile_mats[&"off"]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			grid.add_child(mi)
			_ph_tiles.append(mi)
	for k in GRID_N + 1:   # grid lines
		var o: float = -half + float(k) * TILE_SIZE
		_neon(grid, Vector3(half * 2.0, 0.02, 0.06), Vector3(0.0, 0.05, o), MAGENTA if (k == 0 or k == GRID_N) else Color(0.45, 0.15, 0.8), 2.0)
		_neon(grid, Vector3(0.06, 0.02, half * 2.0), Vector3(o, 0.05, 0.0), MAGENTA if (k == 0 or k == GRID_N) else Color(0.45, 0.15, 0.8), 2.0)


func _build_forks(root: Node3D) -> void:
	_ph_forks.clear()
	_ph_fork_mats.clear()
	_ph_fork_lights.clear()
	var steel: Material = EnemyFX.hull_material(Color(0.7, 0.72, 0.78), 1.0, 0.18)
	var base_mat: Material = EnemyFX.hull_material(Color(0.08, 0.07, 0.1), 0.5, 0.4)
	for i in FORK_COUNT:
		var a: float = TAU * (float(i) + 0.5) / float(FORK_COUNT)
		var fork := TuningFork.new()
		fork.name = "TuningFork%d" % i
		fork.boss = self
		fork.index = i
		fork.collision_layer = PhysicsLayersScript.ENEMIES_NPCS
		fork.collision_mask = 0
		fork.set_meta(&"damage_owner", fork)
		fork.add_to_group(&"boss_part")
		fork.position = Vector3(cos(a), 0.0, sin(a)) * arena_radius * 0.72
		root.add_child(fork)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.6, 5.6, 1.0)
		cs.shape = bs
		cs.position = Vector3(0.0, 2.8, 0.0)
		fork.add_child(cs)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = GOLD
		mat.emission_enabled = true
		mat.emission = GOLD
		mat.emission_energy_multiplier = 0.7
		_ph_fork_mats.append(mat)
		_cyl(fork, 0.75, 0.9, 0.9, Vector3(0.0, 0.45, 0.0), base_mat, 8)
		_torus(fork, 0.95, 1.08, Vector3(0.0, 0.05, 0.0), mat)
		_cyl(fork, 0.12, 0.12, 1.5, Vector3(0.0, 1.65, 0.0), steel, 10)
		_box(fork, Vector3(1.25, 0.25, 0.28), Vector3(0.0, 2.45, 0.0), steel)
		for sx: float in [-1.0, 1.0]:
			_box(fork, Vector3(0.24, 2.6, 0.24), Vector3(sx * 0.5, 3.8, 0.0), steel)
			_box(fork, Vector3(0.05, 2.4, 0.26), Vector3(sx * 0.5, 3.8, 0.0), mat)
		_sphere(fork, 0.36, Vector3(0.0, 5.3, 0.0), mat)
		var lt := OmniLight3D.new()
		lt.light_color = GOLD
		lt.light_energy = 0.5
		lt.omni_range = 6.0
		lt.position = Vector3(0.0, 5.3, 0.0)
		fork.add_child(lt)
		_ph_fork_lights.append(lt)
		_ph_forks.append(fork)


func _build_organ_banks(root: Node3D) -> void:
	var base_mat: Material = EnemyFX.hull_material(Color(0.06, 0.05, 0.08), 0.6, 0.35)
	var angles: Array[float] = [-PI * 0.5, -PI * 0.5 - 0.75, -PI * 0.5 + 0.75, PI, 0.0]
	for bi in angles.size():
		var a: float = angles[bi]
		var dir := Vector3(cos(a), 0.0, sin(a))
		var bank := Node3D.new()
		bank.name = "NeonOrganBank%d" % bi
		bank.position = dir * (arena_radius + 3.0)
		bank.rotation.y = atan2(dir.x, dir.z)
		root.add_child(bank)
		_box(bank, Vector3(6.0, 1.4, 2.2), Vector3(0.0, 0.7, 0.0), base_mat)
		_neon(bank, Vector3(6.0, 0.08, 0.08), Vector3(0.0, 1.42, -1.1), MAGENTA, 4.0)
		# Pipes merged per colour + one cap mesh (4 draw calls per bank instead of 19).
		var tube_m: Array = []
		var tube_c: Array = []
		var caps: Array = []
		var cap_mesh: ArrayMesh = PhKit.bevel_cyl(0.32, 0.3, 12, 0.03)
		for k in 9:
			var u: float = float(k - 4) / 4.0
			var h: float = 13.0 - absf(u) * 7.0
			var tm: ArrayMesh = PhKit.bevel_cyl(0.24, h, 12, 0.0)
			var it: Array = [tm, Transform3D(Basis.IDENTITY, Vector3(u * 2.6, 1.4 + h * 0.5, 0.0))]
			if k % 2 == 0:
				tube_m.append(it)
			else:
				tube_c.append(it)
			caps.append([cap_mesh, Transform3D(Basis.IDENTITY, Vector3(u * 2.6, 1.4 + h + 0.15, 0.0))])
		var tmi := PhKit.mi(bank, _ph_merge("ph_bank_m", tube_m), EnemyFX.neon_material(MAGENTA, 3.5), Vector3.ZERO, Vector3.ZERO, "PipesM")
		var tci := PhKit.mi(bank, _ph_merge("ph_bank_c", tube_c), EnemyFX.neon_material(CYAN, 3.5), Vector3.ZERO, Vector3.ZERO, "PipesC")
		tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		PhKit.mi(bank, _ph_merge("ph_bank_caps", caps), base_mat, Vector3.ZERO, Vector3.ZERO, "PipeCaps")


func _build_marquee(root: Node3D) -> void:
	var m := Node3D.new()
	m.name = "HoloMarquee"
	m.position = Vector3(0.0, 18.5, -arena_radius * 0.6)
	root.add_child(m)
	var frame_mat: Material = EnemyFX.hull_material(Color(0.05, 0.03, 0.07), 0.6, 0.3)
	_box(m, Vector3(20.0, 3.6, 0.3), Vector3(0.0, 0.0, -0.2), frame_mat)
	_neon(m, Vector3(20.4, 0.12, 0.12), Vector3(0.0, 1.85, 0.0), MAGENTA, 5.0)
	_neon(m, Vector3(20.4, 0.12, 0.12), Vector3(0.0, -1.85, 0.0), MAGENTA, 5.0)
	_neon(m, Vector3(0.12, 3.8, 0.12), Vector3(-10.2, 0.0, 0.0), MAGENTA, 5.0)
	_neon(m, Vector3(0.12, 3.8, 0.12), Vector3(10.2, 0.0, 0.0), MAGENTA, 5.0)
	var bulb: Material = EnemyFX.neon_material(Color(1.0, 0.85, 0.55), 5.0)
	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.09
	bulb_mesh.height = 0.18
	bulb_mesh.radial_segments = 8
	bulb_mesh.rings = 4
	var bulbs: Array = []
	for k in 26:
		var bx: float = -9.75 + 0.78 * float(k)
		bulbs.append([bulb_mesh, Transform3D(Basis.IDENTITY, Vector3(bx, 1.6, 0.12))])
		bulbs.append([bulb_mesh, Transform3D(Basis.IDENTITY, Vector3(bx, -1.6, 0.12))])
	var bmi := PhKit.mi(m, _ph_merge("ph_marquee_bulbs", bulbs), bulb, Vector3.ZERO, Vector3.ZERO, "MarqueeBulbs")
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ph_marquee = Label3D.new()
	_ph_marquee.name = "MarqueeText"
	_ph_marquee.text = "TONIGHT: THE PHANTOM"
	_ph_marquee.font_size = 128
	_ph_marquee.pixel_size = 0.0115
	_ph_marquee.modulate = Color(1.0, 0.35, 0.85)
	_ph_marquee.outline_modulate = Color(0.1, 0.02, 0.15)
	_ph_marquee.outline_size = 18
	_ph_marquee.shaded = false
	_ph_marquee.double_sided = true
	_ph_marquee.position = Vector3(0.0, 0.25, 0.1)
	m.add_child(_ph_marquee)
	var sub := Label3D.new()
	sub.text = "ELLIOTT HALL OF MUSIC  //  6,000 SEATS  //  ONE NIGHT ONLY"
	sub.font_size = 48
	sub.pixel_size = 0.0115
	sub.modulate = CYAN
	sub.outline_size = 8
	sub.outline_modulate = Color(0.0, 0.05, 0.1)
	sub.shaded = false
	sub.double_sided = true
	sub.position = Vector3(0.0, -1.05, 0.1)
	m.add_child(sub)
	for sx: float in [-1.0, 1.0]:
		_box(m, Vector3(0.35, 18.5, 0.35), Vector3(sx * 8.5, -11.05, -0.2), frame_mat)
		_neon(m, Vector3(0.06, 18.1, 0.06), Vector3(sx * 8.5, -11.05, 0.0), CYAN, 3.0)


func _build_spotlights(root: Node3D) -> void:
	_ph_spots.clear()
	var beam_warm: Material = EnemyFX.neon_material(Color(1.0, 0.9, 0.7, 0.025), 0.8, true)
	var beam_mag: Material = EnemyFX.neon_material(Color(1.0, 0.2, 0.8, 0.025), 0.8, true)
	var housing: Material = EnemyFX.hull_material(Color(0.1, 0.1, 0.12), 0.8, 0.3)
	for i in 4:
		var a: float = TAU * float(i) / 4.0 + PI * 0.25
		var base := Vector3(cos(a), 0.0, sin(a)) * (arena_radius + 1.0) + Vector3(0.0, 15.0, 0.0)
		var pivot := Node3D.new()
		pivot.name = "Spotlight%d" % i
		pivot.set_meta(&"base_pos", base)
		root.add_child(pivot)
		pivot.transform = Transform3D(Basis.looking_at((-base).normalized(), Vector3.UP), base)
		var warm: bool = i % 2 == 0
		var sl := SpotLight3D.new()
		sl.light_color = Color(1.0, 0.92, 0.75) if warm else Color(1.0, 0.3, 0.85)
		sl.light_energy = 6.0
		sl.spot_range = 48.0
		sl.spot_angle = 14.0
		sl.shadow_enabled = false
		pivot.add_child(sl)
		_cyl(pivot, 0.5, 0.6, 0.9, Vector3(0.0, 0.0, 0.3), housing, 12, Vector3(PI * 0.5, 0.0, 0.0))
		var length: float = 30.0
		var cone: MeshInstance3D = _cyl(pivot, 3.0, 0.35, length, Vector3(0.0, 0.0, -length * 0.5), beam_warm if warm else beam_mag, 16, Vector3(-PI * 0.5, 0.0, 0.0))
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ph_spots.append(pivot)


func _exit_tree() -> void:
	for e: Array in _ph_flashes:
		var n: Node3D = e[0]
		if n != null and is_instance_valid(n):
			n.queue_free()
	_ph_flashes.clear()
	_ph_rings.clear()
	super._exit_tree()
